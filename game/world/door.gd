class_name Door
extends Toggleable
## 可开关的门（IA-03）：门扇绕合页转动，带随门移动的碰撞；房主权威，联机两端同步。
##
## 由 DoorBuilder 按校园底图里的门位标记（doors 组，meta：type / facing / lock）生成：
## 关卡加载时往门洞两侧、上方打射线测出门洞宽高，宽门洞做成双开门。门朝房间里开（facing 的反方向）。
##
## 交互（PL-02 约定）：interact_prompt(player) 返回准星提示文字，interact(player) 执行。
## 锁：
##   key_astronomy   只有小赤佬能开（钥匙不能给别人）；关门谁都可以
##   key_small_lab   锁着（撬锁玩法见 LV-08）
##   curfew_22 / 23  宵禁：由时间系统到点调用 set_locked(true)（TL-04）
## 其他系统可以用 set_locked() / set_open() 改状态（只在房主端调用，会广播）。开关与联机逻辑在基类 Toggleable。

const OPEN_ANGLE := 95.0
## 门扇的碰撞层（第 2 层）：玩家、推的家具、NPC 的视线会被门挡，NPC 走路的身体不撞门扇
## （导航网格不知道门扇开着时停在哪，NPC 过门时会被开着的门扇卡住；关着的门 NPC 会先开门再过）
const COLLISION_LAYER := 2
const SWING_TIME := 0.35
const LEAF_THICK := 0.045
## 开局开着的门（其余关着）
const DEFAULT_OPEN := ["classroom", "toilet", "toilet_narrow", "canteen_entrance", "building_entrance", "shop",
	"round_hall", "stair_room", "study_room", "dorm"]
## 萃华楼错半层厕所开到 160°，留出 1.1 m 走道，门扇也能避开内侧墙角。
const OPEN_ANGLE_BY_TYPE := {"toilet_narrow": 160.0}
## 按类型把合页往房间里挪（米）：合页在墙中线上转不到 180°（会转进墙里），挪到墙的内表面
const HINGE_INSET_BY_TYPE := {"toilet_narrow": 0.11}
## 门扇样式：类型 → 样式
const STYLE := {
	"building_entrance": "glass", "canteen_entrance": "glass", "round_hall": "glass", "shop": "glass",
	"toilet": "panel", "toilet_narrow": "panel", "dorm": "panel", "duty_room": "panel", "monitor_room": "panel", "guard_room": "panel",
}

var door_type := ""
var lock := ""
## 走廊一侧的朝向（门朝反方向开）
var facing := Vector3.BACK
var width := 1.0
var height := 2.1
## 门位可指定比默认值更小的限位角度，给临近的墙角留出空间。
var open_angle_limit := 180.0
var locked := false

var _leaves: Array = []  # [pivot: Node3D, closed_yaw, open_yaw]
var _tween: Tween


## 能否打开（房主判定时用）：锁 + 角色
func can_open(role: int) -> bool:
	if locked:
		return false
	match lock:
		"key_astronomy":
			return role == Net.Role.XIAOCHILAO
		"key_small_lab":
			return false
	return true


func interact_prompt(player: Node) -> String:
	if is_open:
		return "关门"
	if can_open(int(player.get("role"))):
		return "开门"
	if lock == "key_astronomy" and not locked:
		return "锁着（钥匙在小赤佬那）"
	return "锁着"


## 门扇嵌在门框里，描边要画在门框上面
func highlight_xray() -> bool:
	return true


## 提示能否操作（锁着时提示变灰、描边变灰）
func interact_available(player: Node) -> bool:
	return is_open or can_open(int(player.get("role")))


func set_locked(v: bool) -> void:
	locked = v


func _apply_state(open: bool, animate: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animate:
		for l in _leaves:
			(l[0] as Node3D).rotation.y = l[2] if open else l[1]
		return
	_tween = create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for l in _leaves:
		_tween.tween_property(l[0], "rotation:y", l[2] if open else l[1], SWING_TIME)


# ---------------------------------------------------------------- 构建

## 按测得的门洞生成门扇。center：门洞中心（地面高度、墙体中线上）；along：沿墙方向的单位向量
func build(center: Vector3, along: Vector3) -> void:
	position = center
	var double := width > 1.5
	var n := 2 if double else 1
	var leaf_w := (width - 0.13) / n  # 两侧门框各 6 cm
	var hinges := [-1.0] if not double else [-1.0, 1.0]
	for side in hinges:
		var hinge_off: Vector3 = along * (side * (width / 2.0 - 0.065)) - facing * float(HINGE_INSET_BY_TYPE.get(door_type, 0.0))
		var dir: Vector3 = -along * side  # 门扇从合页伸向门洞中间
		var closed_yaw := atan2(-dir.z, dir.x)
		var angle := deg_to_rad(minf(open_angle_limit, float(OPEN_ANGLE_BY_TYPE.get(door_type, OPEN_ANGLE))))
		# 往房间那一侧（-facing）开：先用 90° 判断转向，再按实际角度转
		var open_yaw := closed_yaw + angle
		var test := Vector3(cos(closed_yaw + PI / 2.0), 0, -sin(closed_yaw + PI / 2.0))
		if test.dot(-facing) < 0.0:
			open_yaw = closed_yaw - angle
		var pivot := Node3D.new()
		pivot.name = "Leaf%d" % (_leaves.size() + 1)
		pivot.position = hinge_off
		pivot.rotation.y = closed_yaw
		add_child(pivot)
		_build_leaf(pivot, leaf_w - (0.005 if double else 0.0), height - 0.07, side)
		_leaves.append([pivot, closed_yaw, open_yaw])
	# 门洞感应区（不挡人）：门开着时门洞是空的，准星对着门洞也能关门
	var area := Area3D.new()
	area.name = "Doorway"
	area.monitoring = false
	var acs := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(width, height, 0.3)
	acs.shape = abox
	acs.position = Vector3(0, height / 2.0, 0)
	acs.rotation.y = atan2(-along.z, along.x)
	area.add_child(acs)
	add_child(area)
	set_initial(DEFAULT_OPEN.has(door_type) and lock == "")
	add_to_group("interactable", true)
	add_to_group("doors_live", true)


## 门扇：沿 pivot 本地 +X 伸出，高 h
func _build_leaf(pivot: Node3D, w: float, h: float, side: float) -> void:
	var body := AnimatableBody3D.new()
	# 门扇是跟着父节点（合页）转的；sync_to_physics 打开时物理体只跟随自己的变换，父节点转动不会同步到物理空间
	body.sync_to_physics = false
	body.collision_layer = COLLISION_LAYER
	body.collision_mask = 1
	body.position = Vector3(w / 2.0, h / 2.0 + 0.01, 0)
	pivot.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, h, LEAF_THICK + 0.01)
	cs.shape = box
	body.add_child(cs)
	var style: String = STYLE.get(door_type, "wood")
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, LEAF_THICK)
	mesh.mesh = bm
	mesh.material_override = _material(style)
	body.add_child(mesh)
	if style == "wood":
		# 观察小窗（教室后门那种）
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(w * 0.36, 0.5, LEAF_THICK + 0.006)
		win.mesh = wm
		win.material_override = _material("window")
		win.position = Vector3(w * 0.08, 0.35, 0)
		body.add_child(win)
	# 把手（两面各一个）
	for zs in [-1.0, 1.0]:
		var handle := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.12, 0.025, 0.025)
		handle.mesh = hm
		handle.material_override = _material("metal")
		handle.position = Vector3(w / 2.0 - 0.1, -h / 2.0 + 1.0, zs * (LEAF_THICK / 2.0 + 0.03))
		body.add_child(handle)


static var _mats := {}


static func _material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"wood":
			m.albedo_texture = Assets.load("env/campus/textures/wood") as Texture2D
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(0.6, 0.6, 0.6)
			m.albedo_color = Color(0.78, 0.55, 0.36)
			m.roughness = 0.75
		"panel":
			m.albedo_color = Color(0.72, 0.78, 0.84)
			m.roughness = 0.5
		"glass":
			m.albedo_color = Color(0.55, 0.75, 0.85, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.2
		"window":
			m.albedo_color = Color(0.7, 0.85, 0.95, 0.45)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
		"metal":
			m.albedo_color = Color(0.75, 0.76, 0.78)
			m.metallic = 0.8
			m.roughness = 0.35
	_mats[kind] = m
	return m
