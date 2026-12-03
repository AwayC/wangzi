extends SceneTree
## 生成角色骨骼动画库（素材库模型本身不带动画）：学生 res://assets/characters/student/student_anims.tres，
## 班主任 / 保安 res://assets/characters/<id>/<id>_anims.tres（骨架规格见 game/actors/character_rig.gd）。
## 用法: $G --headless --path . --script res://tools/build_student_anims.gd [-- student teacher guard]（不写 = 全部）
## 同一套姿势函数按"标准骨骼名"描述，对每种骨架各烘一份（骨骼本地旋转按各自的静止姿势换算）。
##
## 每个动画是一个"姿势函数" t∈[0,1] → 姿势，按 30 帧采样成关键帧（循环动画首尾自然衔接）。
## 姿势用模型空间描述（+Y 上、角色面朝 -Z、角色左手在 -X，见 StudentRig），旋转是相对静止姿势
## （T 字姿势）的增量，子骨骼的增量在"父骨骼还处于静止姿势时"的模型空间里描述：
##   大腿 / 上臂绕 X 正转 = 往前摆；小腿绕 X 负转 = 屈膝；脊柱 / 头绕 X 负转 = 前倾 / 低头；
##   左上臂绕 Z 正转、右上臂绕 Z 负转 = 手臂放下；左前臂绕 Y 负转、右前臂绕 Y 正转 = 屈肘向前。
## ground = true 时自动上下调整胯部，让较低的那只脚踩在地面上。
## 手 / 脚骨骼跟随前臂 / 小腿由运行时 LimbFollowModifier 完成，这里的手 / 脚旋转只表示手腕 / 脚踝弯曲。

const FPS := 30.0
const L := -1
const R := 1

## 动画名 → [时长秒, 是否循环]
const ANIMS := {
	"idle": [3.2, true],
	"walk": [0.8, true],
	"run": [0.6, true],
	"crouch_idle": [2.4, true],
	"crouch_walk": [1.1, true],
	"jump": [0.3, false],
	"fall": [1.0, true],
	"sit_idle": [3.6, true],
	"sit_type": [0.9, true],
	"interact": [0.9, false],
	"wave": [1.8, false],
	"push_idle": [2.4, true],
	"push_walk": [1.3, true],
	"toilet_sit": [1.1, false],
	"toilet_use": [3.6, true],
}

## 马桶：坐上去时屁股陷进座圈一点，玩家原点在地面上方 TOILET_ROOT_LIFT 米（见 Seating 的马桶座位）；
## 坐下动画从"站在地上"开始，所以开头要把整个人往下放这么多（模型空间 = 世界 / 1.4）
const TOILET_ROOT_LIFT := 0.20

const FINGERS := ["shizhi1", "shizhi2", "zhongzhi1", "zhongzhi2", "xiaozhi1", "xiaozhi2"]

var _rig: Node3D
var _spec: CharacterRig
var _canon := {}                    # 骨骼下标 → 标准骨骼名
var _sk: Skeleton3D
var _m: Transform3D          # 骨架空间 → 模型空间
var _mb: Basis               # 同上，只含旋转
var _mb_inv: Basis
var _bones: Array[StringName] = []  # 参与动画的骨骼
var _order: Array[int] = []         # 正运动学顺序（父骨骼在前；手脚排在跟随骨骼后）
var _eff_parent := {}               # 骨骼 → 实际父骨骼（手脚 → 前臂 / 小腿）
var _p_rest := {}                   # 骨骼 → 模型空间静止位置
var _foot_rest_min := 0.0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var ids: Array = []
	for a in OS.get_cmdline_user_args():
		if CharacterRig.IDS.has(StringName(a)):
			ids.append(StringName(a))
	if ids.is_empty():
		ids = CharacterRig.IDS.duplicate()
	var ok := true
	for rig_id in ids:
		ok = _build(CharacterRig.get_rig(rig_id)) and ok
	quit(0 if ok else 1)


func _build(spec: CharacterRig) -> bool:
	_spec = spec
	_bones.clear()
	_order.clear()
	_eff_parent.clear()
	_p_rest.clear()
	_canon.clear()
	var ps: PackedScene = load("res://assets/%s.glb" % spec.model_address)
	_rig = ps.instantiate()
	get_root().add_child(_rig)
	_sk = spec.skeleton_of(_rig)
	_m = spec.skeleton_to_model(_rig)
	_mb = _m.basis.orthonormalized()
	_mb_inv = _mb.inverse()
	_prepare()
	var lib := AnimationLibrary.new()
	for anim_name in ANIMS:
		lib.add_animation(anim_name, _bake(anim_name))
	DirAccess.make_dir_recursive_absolute(spec.anim_library_path.get_base_dir())
	var err := ResourceSaver.save(lib, spec.anim_library_path)
	print("RESULT ", "OK " if err == OK else "ERR %d " % err, spec.anim_library_path, " anims=", lib.get_animation_list().size())
	_rig.free()
	return err == OK


## 某个动画在 u 时刻的姿势：成年人有自己版本的（_pose_<名>_adult）就用那个；右手拿着东西时，
## 交互 / 挥手换成左手做（整个姿势左右镜像），再把右臂换成拿东西的姿势（_hold_right）
func _pose(anim_name: String, u: float) -> Dictionary:
	var fn := "_pose_%s_adult" % anim_name
	var pose: Dictionary = call(fn, u) if _spec.adult and has_method(fn) else call("_pose_" + anim_name, u)
	if _spec.hold_right != &"":
		if anim_name in ["interact", "wave"]:
			pose["rot"] = _mirror(pose["rot"])
		_hold_right(pose["rot"], anim_name, u)
	return pose


## 姿势左右镜像：.L / .R 互换，旋转按 YZ 平面镜像（M·R·M，M = X 取反）
static func _mirror(rot: Dictionary) -> Dictionary:
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	var out := {}
	for k in rot:
		var n := String(k)
		if n.ends_with(".L"):
			n = n.trim_suffix(".L") + ".R"
		elif n.ends_with(".R"):
			n = n.trim_suffix(".R") + ".L"
		out[StringName(n)] = m * (rot[k] as Basis) * m
	return out


## 右手拿着东西（教鞭、手电筒）：像真人那样握在拳里，东西从拳头的虎口（拇指）一侧伸出去（CharacterRig.hold_axis）。
## 手腕不翻转：手臂垂着时拇指朝前（静止姿势就是这个朝向），只往拇指一侧翘 WRIST_TILT（桡偏），让东西的尖头往下压一点。
## 东西的朝向由手臂姿势决定（CARRY 表），跟着手一起摆：
##   教鞭：手臂自然垂在身侧、肘微屈，教鞭尖朝前下方；跑的时候手臂也基本垂着、摆幅小（屈肘的话教鞭会竖起来戳到脸）；
##   手电：拿手电的手臂端着不动（走、跑都不摆，灯才稳），垂着稍往前、肘微屈，锤式握法，灯头朝前偏下；另一只手照常摆臂。
## 坐、推、马桶这些不改手臂。所有动画右手都握拳。
## 手腕往拇指一侧翘的角度（度）：绕手掌法线（静止姿势下手心朝下 = 绕 Y）转，尖头往前臂方向偏
const WRIST_TILT := {"stick": 30.0, "flashlight": 25.0}
## [上臂放下, 前后摆中值, 摆幅, 屈肘, 往前摆时多屈的肘]；摆动跟原来右臂同相（和左腿同步）
const CARRY := {
	"stick": {
		"idle": [86.0, 4.0, 1.5, 10.0, 0.0],
		"walk": [86.0, 4.0, 12.0, 12.0, 8.0],
		"run": [84.0, 0.0, 14.0, 16.0, 6.0],
		"crouch_idle": [76.0, 18.0, 0.0, 20.0, 0.0],
		"crouch_walk": [76.0, 18.0, 6.0, 20.0, 0.0],
		"jump": [72.0, 12.0, 0.0, 20.0, 0.0],
		"fall": [62.0, 12.0, 0.0, 20.0, 0.0],
		"interact": [86.0, 4.0, 0.0, 10.0, 0.0],
		"wave": [86.0, 4.0, 0.0, 10.0, 0.0],
	},
	"flashlight": {
		"idle": [84.0, 8.0, 0.0, 20.0, 0.0],
		"walk": [84.0, 10.0, 0.0, 20.0, 0.0],
		"run": [82.0, 12.0, 0.0, 24.0, 0.0],
		"crouch_idle": [72.0, 24.0, 0.0, 30.0, 0.0],
		"crouch_walk": [72.0, 24.0, 0.0, 30.0, 0.0],
		"jump": [70.0, 18.0, 0.0, 30.0, 0.0],
		"fall": [60.0, 18.0, 0.0, 30.0, 0.0],
		"interact": [84.0, 8.0, 0.0, 20.0, 0.0],
		"wave": [84.0, 8.0, 0.0, 20.0, 0.0],
	},
}


func _hold_right(rot: Dictionary, anim_name: String, u: float) -> void:
	var hold := String(_spec.hold_right)
	var table: Dictionary = CARRY.get(hold, {})
	if table.has(anim_name):
		var s := _sn(u)
		var c: Array = table[anim_name]
		_arm(rot, R, c[0], c[1] + c[2] * s, c[3] + c[4] * maxf(0.0, s), 80.0)
		# 往拇指一侧翘：拿着的东西（静止时朝 -Z）往前臂方向（右臂 +X）偏
		rot[&"shouzhang2.R"] = Basis(Vector3.UP, -deg_to_rad(float(WRIST_TILT.get(hold, 0.0))))
	else:
		for fb in FINGERS:
			rot[StringName("%s.R" % fb)] = _rz(-R * 80.0)


## 标准骨骼名 → 本骨架的骨骼下标
func _b(standard: String) -> int:
	return _sk.find_bone(_spec.bone(StringName(standard)))


func _prepare() -> void:
	var names := ["gupen", "spine1", "spine2", "neck", "head", "toe.L", "toe.R"]
	for s in ["L", "R"]:
		for b in ["upper_arm", "forearm", "shouzhang2", "thigh", "shin", "foot", "muzhi"]:
			names.append("%s.%s" % [b, s])
		for b in FINGERS:
			names.append("%s.%s" % [b, s])
	for n in names:
		assert(_b(n) >= 0, "%s 缺骨骼 %s" % [_spec.id, n])
		_bones.append(StringName(n))
		_canon[_b(n)] = StringName(n)
	for i in _sk.get_bone_count():
		var bn := _sk.get_bone_name(i)
		if not _canon.has(i):
			_canon[i] = StringName(bn)
		_p_rest[i] = _m * _sk.get_bone_global_rest(i).origin
		_eff_parent[i] = _sk.get_bone_parent(i)
		if _spec.limb_follow.has(StringName(bn)):
			_eff_parent[i] = _sk.find_bone(_spec.limb_follow[StringName(bn)])
	# 按实际父子关系排序
	var done := {}
	while _order.size() < _sk.get_bone_count():
		for i in _sk.get_bone_count():
			if done.has(i):
				continue
			var p: int = _eff_parent[i]
			if p < 0 or done.has(p):
				_order.append(i)
				done[i] = true
	_foot_rest_min = _foot_min(_fk({}, Vector3.ZERO))


## 正运动学：返回 骨骼 → [模型空间累计旋转, 位置]
func _fk(rots: Dictionary, hips: Vector3) -> Dictionary:
	var out := {}
	var gupen := _b("gupen")
	for i in _order:
		var r: Basis = rots.get(_canon[i], Basis.IDENTITY)
		var p: int = _eff_parent[i]
		if p < 0:
			out[i] = [r, _p_rest[i]]
		else:
			var pr: Basis = out[p][0]
			out[i] = [pr * r, out[p][1] + pr * (_p_rest[i] - _p_rest[p])]
		if i == gupen:
			out[i][1] += hips
	return out


func _foot_min(fk: Dictionary) -> float:
	var y := INF
	for n in ["foot.L", "foot.R", "toe.L", "toe.R"]:
		y = minf(y, fk[_b(n)][1].y)
	return y


func _bake(anim_name: String) -> Animation:
	var info: Array = ANIMS[anim_name]
	var length: float = info[0]
	var loop: bool = info[1]
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var base := NodePath(_spec.skeleton_path)
	var tracks := {}
	for b in _bones:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("%s:%s" % [base, _spec.bone(b)]))
		tracks[b] = t
	var pos_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos_track, NodePath("%s:gupen" % base))
	var frames := int(round(length * FPS))
	var gupen := _b("gupen")
	for f in frames + 1:
		var u := float(f) / frames
		var pose: Dictionary = _pose(anim_name, u)
		var rots: Dictionary = pose.get("rot", {})
		var hips: Vector3 = pose.get("hips", Vector3.ZERO)
		var fk := _fk(rots, hips)
		# 脚踝：flat 表示脚底保持水平（抵消小腿的累计旋转），再叠加 ankle 角度
		for s in ["L", "R"]:
			var shin_total: Basis = fk[_b("shin." + s)][0]
			var ankle: Basis = rots.get(StringName("foot." + s), Basis.IDENTITY)
			if pose.get("flat", true):
				rots[StringName("foot." + s)] = shin_total.inverse() * ankle
		# 手心朝下：手掌沿前臂方向，手心法线尽量朝 -Y（打字、按桌面），再叠加原来的手腕动作
		for side in pose.get("palm_down", []):
			var sn := "L" if side == L else "R"
			var fa: Basis = fk[_b("forearm." + sn)][0]
			var rest_dir := Vector3(side, 0, 0)
			var d := (fa * rest_dir).normalized()
			# 手掌往正前方收一半（前臂是斜着往外的，手腕内扣才像放在键盘上）
			d = d.lerp(Vector3(0.0, d.y, -1.0).normalized(), 0.5).normalized()
			var n := (Vector3.DOWN - d * d.dot(Vector3.DOWN)).normalized()
			var from := Basis(rest_dir, Vector3.DOWN, rest_dir.cross(Vector3.DOWN))
			var to := Basis(d, n, d.cross(n))
			var hand := StringName("shouzhang2." + sn)
			rots[hand] = fa.inverse() * (to * from.inverse()) * rots.get(hand, Basis.IDENTITY)
		if pose.get("ground", true):
			hips.y += _foot_rest_min - _foot_min(_fk(rots, hips))
		hips.y += pose.get("lift", 0.0)
		var time := u * length
		for b in _bones:
			var i := _b(b)
			anim.rotation_track_insert_key(tracks[b], time, _to_local(i, rots.get(b, Basis.IDENTITY)))
		var rest_pos := _sk.get_bone_rest(gupen).origin
		anim.position_track_insert_key(pos_track, time, rest_pos + _m.basis.inverse() * hips)
	return anim


## 模型空间增量旋转 → 骨骼本地 pose 旋转
func _to_local(bone: int, r_model: Basis) -> Quaternion:
	var g := _sk.get_bone_global_rest(bone).basis.orthonormalized()
	var r_skel := _mb_inv * r_model * _mb
	var delta := g.inverse() * r_skel * g
	var rest := _sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	return (rest * delta.get_rotation_quaternion()).normalized()


# ---------------------------------------------------------------- 姿势工具

static func _rx(d: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(d))


static func _ry(d: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(d))


static func _rz(d: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(d))


static func _sn(u: float, k := 1.0, phase := 0.0) -> float:
	return sin(TAU * (u * k + phase))


static func _cs(u: float, k := 1.0, phase := 0.0) -> float:
	return cos(TAU * (u * k + phase))


## side: L / R；down: 手臂放下的角度（90 = 贴身，负数 = 抬过肩）；swing: 前后摆（正 = 往前）；
## elbow: 屈肘（正 = 前臂往前）；curl: 手指弯曲
static func _arm(rot: Dictionary, side: int, down: float, swing: float, elbow: float, curl := 25.0, out := 0.0) -> void:
	var s := "L" if side == L else "R"
	rot[StringName("upper_arm." + s)] = _rx(swing) * _ry(-side * out) * _rz(-side * down)
	rot[StringName("forearm." + s)] = _ry(side * elbow)
	for fb in FINGERS:
		rot[StringName("%s.%s" % [fb, s])] = _rz(-side * curl)


## swing: 大腿前后摆（正 = 往前）；knee: 屈膝；spread: 两腿分开
static func _leg(rot: Dictionary, side: int, swing: float, knee: float, spread := 3.0, ankle := 0.0) -> void:
	var s := "L" if side == L else "R"
	rot[StringName("thigh." + s)] = _rx(swing) * _rz(side * spread)
	rot[StringName("shin." + s)] = _rx(-knee)
	rot[StringName("foot." + s)] = _rx(ankle)


static func _torso(rot: Dictionary, lean: float, twist := 0.0, side := 0.0, head_pitch := 0.0, head_yaw := 0.0) -> void:
	rot[&"spine1"] = _rx(-lean * 0.5) * _ry(twist * 0.5) * _rz(side * 0.5)
	rot[&"spine2"] = _rx(-lean * 0.5) * _ry(twist * 0.5) * _rz(side * 0.5)
	# 头部抵消躯干前倾，保持视线大致水平，再叠加 head_pitch（正 = 抬头）
	rot[&"neck"] = _rx(lean * 0.4 + head_pitch * 0.4) * _ry(-twist * 0.4 + head_yaw * 0.4)
	rot[&"head"] = _rx(lean * 0.5 + head_pitch * 0.6) * _ry(-twist * 0.4 + head_yaw * 0.6)


# ---------------------------------------------------------------- 各动画姿势

func _pose_idle(u: float) -> Dictionary:
	var rot := {}
	var b := _sn(u)
	_torso(rot, 2.0 + b, 0.0, 0.0, -2.0 + b, 6.0 * _sn(u, 1.0, 0.1))
	rot[&"spine2"] = rot[&"spine2"] * _rx(-1.2 * b)
	_arm(rot, L, 74.0 + 2.0 * b, 4.0, 14.0)
	_arm(rot, R, 74.0 + 2.0 * b, 4.0, 14.0)
	_leg(rot, L, 0.0, 2.0, 4.0)
	_leg(rot, R, 0.0, 2.0, 4.0)
	return {"rot": rot, "hips": Vector3(0.0, 0.0, 0.0)}


func _pose_walk(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	_torso(rot, 5.0, 6.0 * s, 2.5 * s, 0.0, 0.0)
	_arm(rot, L, 76.0, -26.0 * s, 14.0 + 14.0 * maxf(0.0, -s))
	_arm(rot, R, 76.0, 26.0 * s, 14.0 + 14.0 * maxf(0.0, s))
	_leg(rot, L, 30.0 * s, 6.0 + 50.0 * maxf(0.0, _cs(u, 1.0, -0.05)), 2.0, 12.0 * maxf(0.0, -s))
	_leg(rot, R, -30.0 * s, 6.0 + 50.0 * maxf(0.0, -_cs(u, 1.0, -0.05)), 2.0, 12.0 * maxf(0.0, s))
	return {"rot": rot, "hips": Vector3(2.0 * s * 0.004, 0, 0)}


## 跑：手臂向上向后扬（往身后甩起来，随步子小幅上下扑），头仰天
func _pose_run(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	var flap := _sn(u, 2.0)  # 一步扑一下
	_torso(rot, 10.0, 6.0 * s, 0.0, 36.0 + 4.0 * flap, 0.0)
	_arm(rot, L, 62.0 + 6.0 * flap, -112.0 - 10.0 * s, 12.0, 15.0)
	_arm(rot, R, 62.0 + 6.0 * flap, -112.0 + 10.0 * s, 12.0, 15.0)
	_leg(rot, L, 10.0 + 42.0 * s, 25.0 + 75.0 * maxf(0.0, _cs(u, 1.0, -0.08)), 2.0, 18.0 * maxf(0.0, -s))
	_leg(rot, R, 10.0 - 42.0 * s, 25.0 + 75.0 * maxf(0.0, -_cs(u, 1.0, -0.08)), 2.0, 18.0 * maxf(0.0, s))
	return {"rot": rot, "lift": 0.035 * absf(_cs(u, 2.0, 0.08))}


func _pose_crouch_idle(u: float) -> Dictionary:
	var rot := {}
	var b := _sn(u)
	_torso(rot, 28.0 + b, 0.0, 0.0, 14.0, 10.0 * _sn(u, 1.0, 0.2))
	_arm(rot, L, 66.0, 22.0, 45.0 + 3.0 * b, 35.0)
	_arm(rot, R, 66.0, 22.0, 45.0 + 3.0 * b, 35.0)
	_leg(rot, L, 62.0, 100.0, 8.0)
	_leg(rot, R, 62.0, 100.0, 8.0)
	return {"rot": rot}


func _pose_crouch_walk(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	_torso(rot, 28.0, 5.0 * s, 2.0 * s, 14.0, 0.0)
	_arm(rot, L, 66.0, 22.0 - 10.0 * s, 45.0, 35.0)
	_arm(rot, R, 66.0, 22.0 + 10.0 * s, 45.0, 35.0)
	_leg(rot, L, 58.0 + 22.0 * s, 95.0 + 18.0 * maxf(0.0, _cs(u)), 7.0)
	_leg(rot, R, 58.0 - 22.0 * s, 95.0 + 18.0 * maxf(0.0, -_cs(u)), 7.0)
	return {"rot": rot}


func _pose_jump(u: float) -> Dictionary:
	var rot := {}
	var e := smoothstep(0.0, 1.0, u)
	_torso(rot, lerpf(10.0, 4.0, e), 0.0, 0.0, 0.0, 0.0)
	_arm(rot, L, lerpf(70.0, 30.0, e), lerpf(-20.0, 25.0, e), 30.0, 30.0, 10.0)
	_arm(rot, R, lerpf(70.0, 30.0, e), lerpf(-20.0, 25.0, e), 30.0, 30.0, 10.0)
	_leg(rot, L, lerpf(25.0, 55.0, e), lerpf(45.0, 80.0, e), 5.0)
	_leg(rot, R, lerpf(25.0, 15.0, e), lerpf(45.0, 40.0, e), 5.0)
	return {"rot": rot, "ground": false, "hips": Vector3(0, lerpf(-0.06, 0.0, e), 0)}


func _pose_fall(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	_torso(rot, 4.0, 0.0, 0.0, 0.0, 0.0)
	_arm(rot, L, 30.0 + 6.0 * s, 20.0, 30.0, 30.0, 10.0)
	_arm(rot, R, 30.0 - 6.0 * s, 20.0, 30.0, 30.0, 10.0)
	_leg(rot, L, 45.0 + 5.0 * s, 70.0, 5.0)
	_leg(rot, R, 18.0 - 5.0 * s, 40.0, 5.0)
	return {"rot": rot, "ground": false}


func _pose_sit_idle(u: float) -> Dictionary:
	var rot := {}
	var b := _sn(u)
	_torso(rot, 6.0 + b, 0.0, 0.0, -3.0, 8.0 * _sn(u, 1.0, 0.3))
	_arm(rot, L, 74.0, 38.0, 55.0 + 2.0 * b, 30.0)
	_arm(rot, R, 74.0, 38.0, 55.0 + 2.0 * b, 30.0)
	_leg(rot, L, 90.0, 90.0, 6.0)
	_leg(rot, R, 90.0, 90.0, 6.0)
	return {"rot": rot}


func _pose_sit_type(u: float) -> Dictionary:
	var rot := {}
	_torso(rot, 12.0, 0.0, 0.0, -8.0, 0.0)
	_arm(rot, L, 72.0, 58.0, 62.0, 25.0 + 15.0 * maxf(0.0, _sn(u, 2.0)))
	_arm(rot, R, 72.0, 58.0, 62.0, 25.0 + 15.0 * maxf(0.0, _sn(u, 3.0, 0.3)))
	# 手腕上下点动（手心朝下后绕手掌左右轴转 = 上下点）
	rot[&"shouzhang2.L"] = _ry(6.0 * _sn(u, 2.0))
	rot[&"shouzhang2.R"] = _ry(-6.0 * _sn(u, 3.0, 0.3))
	_leg(rot, L, 90.0, 90.0, 6.0)
	_leg(rot, R, 90.0, 90.0, 6.0)
	return {"rot": rot, "palm_down": [L, R]}


func _pose_interact(u: float) -> Dictionary:
	var rot := {}
	var e := sin(PI * u)
	e = e * e
	_torso(rot, 2.0 + 10.0 * e, -8.0 * e, 0.0, -10.0 * e, 0.0)
	_arm(rot, L, 74.0, 4.0, 14.0)
	_arm(rot, R, lerpf(74.0, 80.0, e), lerpf(4.0, 80.0, e), lerpf(14.0, 8.0, e), lerpf(25.0, 5.0, e))
	_leg(rot, L, 0.0, 2.0, 4.0)
	_leg(rot, R, 0.0, 2.0, 4.0)
	return {"rot": rot}


func _pose_wave(u: float) -> Dictionary:
	var rot := {}
	var e := smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.8, 1.0, u))
	_torso(rot, 2.0, 0.0, -3.0 * e, 3.0 * e, 0.0)
	_arm(rot, L, 74.0, 4.0, 14.0)
	_arm(rot, R, lerpf(74.0, -15.0, e), lerpf(4.0, 15.0, e), 14.0 * (1.0 - e), lerpf(25.0, 0.0, e))
	rot[&"forearm.R"] = rot[&"forearm.R"] * _rz(e * (75.0 + 22.0 * _sn(u, 3.0)))
	_leg(rot, L, 0.0, 2.0, 4.0)
	_leg(rot, R, 0.0, 2.0, 4.0)
	return {"rot": rot}


## 推桌子（站着）：身体前倾，两手往前伸、按在桌沿上（桌面约到腰），前后脚分开站稳
func _pose_push_idle(u: float) -> Dictionary:
	var rot := {}
	var b := _sn(u)
	_torso(rot, 34.0 + b, 0.0, 0.0, 6.0, 4.0 * _sn(u, 1.0, 0.2))
	_arm(rot, L, 80.0, 76.0 + 1.5 * b, 12.0, 8.0, 6.0)
	_arm(rot, R, 80.0, 76.0 + 1.5 * b, 12.0, 8.0, 6.0)
	_leg(rot, L, 22.0, 20.0, 4.0)
	_leg(rot, R, -26.0, 4.0, 4.0, 14.0)
	return {"rot": rot}


## 推桌子往前走：前倾更多、手撑着不动，步子慢而沉（一步一顿），身体随步子轻微起伏
func _pose_push_walk(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	var c := _cs(u, 2.0)
	_torso(rot, 38.0 + 2.0 * c, 3.0 * s, 1.5 * s, 6.0, 0.0)
	_arm(rot, L, 80.0, 78.0 - 3.0 * s, 12.0 + 6.0 * maxf(0.0, s), 8.0, 6.0)
	_arm(rot, R, 80.0, 78.0 + 3.0 * s, 12.0 + 6.0 * maxf(0.0, -s), 8.0, 6.0)
	_leg(rot, L, -8.0 + 28.0 * s, 10.0 + 46.0 * maxf(0.0, _cs(u, 1.0, -0.05)), 3.0, 14.0 * maxf(0.0, -s))
	_leg(rot, R, -8.0 - 28.0 * s, 10.0 + 46.0 * maxf(0.0, -_cs(u, 1.0, -0.05)), 3.0, 14.0 * maxf(0.0, s))
	return {"rot": rot}


## 某个姿势"脚踩在原点平面上"时 hips.y 要加多少（和 _bake 里 ground 的算法一样）
func _ground_of(rots: Dictionary) -> float:
	return _foot_rest_min - _foot_min(_fk(rots, Vector3.ZERO))


## 坐在马桶上的姿势参数（t = 0~1 的用力程度、u 用来做小动作）
func _toilet_rot(lean: float, strain: float, tap: float) -> Dictionary:
	var rot := {}
	# 身体前倾、手肘撑在膝盖上、两手托着下巴（"思考者"），用力时缩起来、低头
	_torso(rot, lean + 6.0 * strain, 0.0, 0.0, -6.0 - 14.0 * strain, 0.0)
	_arm(rot, L, 64.0 - 4.0 * strain, 46.0 + 4.0 * strain, 122.0 + 6.0 * strain, 40.0 + 20.0 * strain, -6.0)
	_arm(rot, R, 64.0 - 4.0 * strain, 46.0 + 4.0 * strain, 122.0 + 6.0 * strain, 40.0 + 20.0 * strain, -6.0)
	# 腿：膝盖分开、小腿往下垂（Q 版腿短，马桶高，脚尖够不着地）；用力时脚尖踮起
	_leg(rot, L, 78.0, 72.0, 11.0, -10.0 * strain)
	_leg(rot, R, 78.0, 72.0 + 10.0 * tap, 11.0, -10.0 * strain + 14.0 * tap)
	return rot


## 坐上马桶（一次性）：先往后探身、两手扶着膝盖往下坐，屁股往后挪到座圈上，最后变成托下巴的坐姿
func _pose_toilet_sit(u: float) -> Dictionary:
	var e := smoothstep(0.0, 1.0, u)
	var bend := sin(PI * minf(u * 1.15, 1.0))  # 下坐过程中先弯腰
	var rot := {}
	var end := _toilet_rot(24.0, 0.0, 0.0)
	_torso(rot, lerpf(3.0, 24.0, e) + 18.0 * bend, 0.0, 0.0, lerpf(0.0, -6.0, e) - 18.0 * bend, 0.0)
	# 手：先往前下伸着平衡（扶膝），最后收到下巴
	var ee := smoothstep(0.55, 1.0, u)
	_arm(rot, L, lerpf(74.0, 64.0, ee), lerpf(4.0, 46.0, e), lerpf(14.0, 122.0, ee), lerpf(25.0, 40.0, ee), lerpf(4.0, -6.0, e))
	_arm(rot, R, lerpf(74.0, 64.0, ee), lerpf(4.0, 46.0, e), lerpf(14.0, 122.0, ee), lerpf(25.0, 40.0, ee), lerpf(4.0, -6.0, e))
	_leg(rot, L, lerpf(0.0, 78.0, e), lerpf(2.0, 72.0, e) + 20.0 * bend, lerpf(4.0, 11.0, e))
	_leg(rot, R, lerpf(0.0, 78.0, e), lerpf(2.0, 72.0, e) + 20.0 * bend, lerpf(4.0, 11.0, e))
	# 高度：开头脚踩地面（比玩家原点低 TOILET_ROOT_LIFT），最后和坐姿一样高；屁股从座圈前面往后挪
	var start_y := _ground_of(rot) - TOILET_ROOT_LIFT / _spec.model_scale
	var end_y := _ground_of(_pose_sit_idle(0.0)["rot"])
	var y := lerpf(start_y, end_y, smoothstep(0.1, 0.85, u))
	var z := lerpf(-0.12, 0.0, smoothstep(0.15, 0.9, u))
	return {"rot": rot, "ground": false, "hips": Vector3(0, y, z)}


## 上厕所（循环）：托着下巴坐着，中间用力一下（缩身、低头、脚尖踮起），之后一只脚无聊地点地
func _pose_toilet_use(u: float) -> Dictionary:
	var strain := smoothstep(0.30, 0.42, u) * (1.0 - smoothstep(0.58, 0.70, u))
	var shiver := strain * 0.6 * _sn(u, 22.0)
	var tap := maxf(0.0, _sn(u, 6.0)) * smoothstep(0.75, 0.8, u) * (1.0 - smoothstep(0.95, 1.0, u))
	var rot := _toilet_rot(24.0 + 1.5 * _sn(u) + shiver, strain, tap)
	var y := _ground_of(_pose_sit_idle(0.0)["rot"]) - 0.006 * strain
	return {"rot": rot, "ground": false, "hips": Vector3(0, y, 0)}


## 成年人跑步（老师、保安）：正常摆臂（前臂弯成直角前后摆，和腿反向），身体稍前倾，头平视
func _pose_run_adult(u: float) -> Dictionary:
	var rot := {}
	var s := _sn(u)
	_torso(rot, 9.0, 8.0 * s, 0.0, 0.0, 0.0)
	_arm(rot, L, 74.0, -44.0 * s, 85.0 + 12.0 * maxf(0.0, -s), 30.0)
	_arm(rot, R, 74.0, 44.0 * s, 85.0 + 12.0 * maxf(0.0, s), 30.0)
	_leg(rot, L, 10.0 + 40.0 * s, 20.0 + 80.0 * maxf(0.0, _cs(u, 1.0, -0.08)), 2.0, 16.0 * maxf(0.0, -s))
	_leg(rot, R, 10.0 - 40.0 * s, 20.0 + 80.0 * maxf(0.0, -_cs(u, 1.0, -0.08)), 2.0, 16.0 * maxf(0.0, s))
	return {"rot": rot, "lift": 0.03 * absf(_cs(u, 2.0, 0.08))}
