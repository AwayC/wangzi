class_name TitleBackdrop
extends Node3D
## 标题界面的动态背景：校园实景 + 主角和路人的小动作，几个镜头轮流播放（卡通的圆形收缩转场），
## 每个镜头里机位缓慢漂移、跟着鼠标轻微视差。
## 由 Flow 打开主菜单时作为当前场景（scenes/menu/title_backdrop.tscn），UI 面板叠在上面。
## 镜头、机位、光照时段、角色走位都写在下面的 SHOTS 表里。
## 评审截图 / 录帧：$G --path . --script res://tools/preview_title.gd -- --out=/绝对路径/out.png [--shot=astronomy] [--t=6]

const CAMPUS := "scenes/levels/campus"
const SURROUNDINGS := "scenes/levels/surroundings"
const AREAS := ["scenes/levels/demo/areas/astronomy"]
const LOOKS := "data/defs/student_looks/"
const IRIS_SHADER := "res://game/menu/iris.gdshader"
const IRIS_LAYER := 6  # 在夜间调色（5）之上、UI 之下
const IRIS_COLOR := Color(0.106, 0.086, 0.251)

## 换了镜头（转场遮住画面的那一刻）；标题界面的钟点牌跟着换
signal shot_changed(index: int)

## 镜头表。每项：
##   id；clock / caption 标题界面右上角钟点牌显示的钟点和阶段名；phase 光照时段（day / dusk / night）；brightness 夜间亮度（0.5~1.6）；secs 播多久
##   cam / at / fov 机位、看向的点、视野；drift 漂移幅度（米，机位本地 x/y/z）
##   hide 这个镜头里藏起来的节点（相对背景根节点的路径，末尾可带 * 匹配同名前缀），换到别的镜头时再显示
##   lights 这个镜头额外补的灯：[{pos, color, energy, range}]（只在这个镜头亮，背景专用，不影响关卡）
##   actors 角色：见 BackdropActor.setup
const SHOTS := [
	# 黄昏 17:05 放学：操场南边往北看萃华楼和天文台圆顶，两个主角站在镜头前右侧（菜单在左边）
	{"id": &"playground", "clock": "17:05", "caption": "放学了", "phase": &"dusk", "brightness": 1.0, "secs": 13.0,
		"cam": [36.0, 1.5, 79.0], "at": [12.0, 6.5, 34.0], "fov": 55.0, "drift": [0.9, 0.18, 0.4],
		"actors": [
			{"name": "Prince", "look": "boy_glasses", "path": [[35.1, 0.0, 73.4]], "face": [36.6, 0.0, 79.0],
				"acts": [[&"wave", 6.0, 1.2]]},
			{"name": "Xiaochilao", "look": "boy_spiky", "path": [[36.3, 0.0, 72.0]], "face": [37.5, 0.0, 79.0],
				"acts": [[&"jump", 5.0, 2.6], [&"wave", 7.0, 4.4]]},
			{"name": "Runner", "look": "girl_bun", "speed": 3.4, "wait": 0.8,
				"path": [[8.0, 0.0, 51.5], [40.0, 0.0, 51.5]]},
			{"name": "Walker", "look": "girl_bob", "speed": 1.15, "wait": 3.0, "offset": 5.0,
				"path": [[12.0, 0.0, 63.0], [22.0, 0.0, 59.0], [27.0, 0.0, 61.5]]},
			{"name": "Guard", "rig": &"guard", "speed": 1.3, "wait": 4.0, "offset": 9.0,
				"path": [[6.0, 0.0, 48.8], [30.0, 0.0, 48.8]]},
		]},
	# 夜里的天文社：玻璃幕墙外是夜空和城市灯光；小赤佬趴在窗边的望远镜上，王子坐在电脑前（屏幕光照着脸）。
	{"id": &"astronomy", "clock": "23:30", "caption": "熄灯后", "phase": &"night", "brightness": 1.6, "secs": 13.0,
		"cam": [15.2, 1.5, 29.3], "at": [10.3, 1.15, 33.9], "fov": 66.0, "drift": [0.2, 0.05, 0.1],
		"lights": [
			{"pos": [9.27, 1.45, 30.0], "color": [0.55, 0.75, 1.0], "energy": 0.9, "range": 2.6},
			{"pos": [11.6, 2.2, 33.2], "color": [0.62, 0.7, 1.0], "energy": 0.7, "range": 4.5},
		],
		"actors": [
			{"name": "Prince", "look": "boy_glasses", "path": [[9.27, 0.437, 30.41]], "face": [9.27, 0.437, 29.0],
				"sit": true, "typing": true},
			{"name": "Xiaochilao", "look": "boy_spiky", "path": [[11.85, 0.25, 33.85]], "face": [11.55, 0.25, 34.7],
				"acts": [[&"interact", 4.5, 3.0]]},
		]},
]

## 从第几个镜头开始；cycle = false 时停在这个镜头（截图用）
@export var start_shot := 0
@export var cycle := true
## 鼠标视差（度）
@export var parallax_deg := 1.6
## 是否生成角色（试机位时可以关掉）
@export var with_actors := true
## 漂移周期（秒）
@export var drift_period := 26.0

var camera: Camera3D
var lighting: CampusLighting
var shot := -1
## 每个镜头的节点组（角色、补光挂在下面，不在播的镜头隐藏、停掉）
var groups: Array[Node3D] = []

var _t := 0.0
var _shot_t := 0.0
var _parallax := Vector2.ZERO
var _base: Transform3D
var _drift := Vector3.ZERO
var _iris: ShaderMaterial
var _iris_rect: ColorRect
var _switching := false


func _ready() -> void:
	for address in [CAMPUS, SURROUNDINGS] + AREAS:
		var n := Assets.instantiate(address)
		if n != null:
			add_child(n)
	# 地图上的区域名、监控编号是给评审看的，背景里不要
	for l in find_children("*", "Label3D", true, false):
		(l as Label3D).visible = false
	lighting = CampusLighting.new()
	add_child(lighting)
	lighting.build(self)
	lighting.auto = false
	camera = Camera3D.new()
	camera.name = "Camera"
	add_child(camera)
	camera.current = true
	for i in SHOTS.size():
		groups.append(_build_shot(i))
	_build_iris()
	show_shot(clampi(start_shot, 0, SHOTS.size() - 1))


func _process(delta: float) -> void:
	_t += delta
	_shot_t += delta
	if cycle and not _switching and SHOTS.size() > 1 and _shot_t >= float(SHOTS[shot].get("secs", 12.0)):
		_switch_to((shot + 1) % SHOTS.size())
	var vp := get_viewport()
	var want := Vector2.ZERO
	if vp != null and DisplayServer.get_name() != "headless":
		var size := vp.get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			want = ((vp.get_mouse_position() / size - Vector2(0.5, 0.5)) * 2.0).clamp(Vector2(-1, -1), Vector2(1, 1))
	_parallax = _parallax.lerp(want, clampf(delta * 2.0, 0.0, 1.0))
	_update_camera()


## 立刻切到某个镜头（不播转场）
func show_shot(i: int) -> void:
	shot = i
	_shot_t = 0.0
	var s: Dictionary = SHOTS[i]
	for k in SHOTS.size():
		for n in _hidden_nodes(k):
			n.visible = true
	for n in _hidden_nodes(i):
		n.visible = false
	for k in groups.size():
		groups[k].visible = k == i
		groups[k].process_mode = Node.PROCESS_MODE_INHERIT if k == i else Node.PROCESS_MODE_DISABLED
	lighting.set_night_brightness(float(s.get("brightness", 1.0)))
	lighting.set_phase(s.get("phase", &"dusk"))
	camera.fov = float(s.get("fov", 55.0))
	camera.look_at_from_position(_vec(s["cam"]), _vec(s["at"]), Vector3.UP)
	_base = camera.global_transform
	_drift = _vec(s.get("drift", [0.5, 0.1, 0.2]))
	_update_camera()
	shot_changed.emit(i)


func _hidden_nodes(i: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for pattern: String in SHOTS[i].get("hide", []):
		if pattern.ends_with("*"):
			var parent := get_node_or_null(pattern.get_base_dir())
			if parent != null:
				for c in parent.get_children():
					if c is Node3D and String(c.name).begins_with(pattern.get_file().trim_suffix("*")):
						out.append(c)
		else:
			var n := get_node_or_null(pattern) as Node3D
			if n != null:
				out.append(n)
	return out


## 当前镜头的配置（SHOTS 里的一项）
func shot_info() -> Dictionary:
	return SHOTS[shot] if shot >= 0 else {}


func shot_id() -> StringName:
	return SHOTS[shot]["id"] if shot >= 0 else &""


func shot_index(id: StringName) -> int:
	for i in SHOTS.size():
		if SHOTS[i]["id"] == id:
			return i
	return -1


## 跳到当前镜头里的某个时刻（截图用）：角色按这个时刻摆好
func advance(seconds: float) -> void:
	_t += seconds
	_shot_t += seconds
	for a in groups[shot].get_children():
		if a is BackdropActor:
			a.advance(seconds)
	_update_camera()


func _update_camera() -> void:
	var w := TAU / maxf(drift_period, 1.0)
	var off := Vector3(sin(_t * w) * _drift.x, sin(_t * w * 1.7) * _drift.y, sin(_t * w * 0.6) * _drift.z)
	var t := _base
	t.origin += _base.basis * off
	t.basis = t.basis * Basis.from_euler(Vector3(deg_to_rad(-_parallax.y * parallax_deg), deg_to_rad(-_parallax.x * parallax_deg), 0.0))
	camera.global_transform = t


## 圆形收缩转场：圈收到中间（全遮住）→ 换镜头 → 圈张开
func _switch_to(i: int) -> void:
	_switching = true
	var tw := create_tween()
	tw.tween_method(_set_iris, 1.25, 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(show_shot.bind(i))
	tw.tween_interval(0.25)
	tw.tween_method(_set_iris, 0.0, 1.25, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _switching = false)


func _set_iris(r: float) -> void:
	_iris.set_shader_parameter(&"radius", r)
	_iris_rect.visible = r < 1.2


func _build_iris() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Iris"
	layer.layer = IRIS_LAYER
	add_child(layer)
	_iris = ShaderMaterial.new()
	_iris.shader = load(IRIS_SHADER)
	_iris.set_shader_parameter(&"color", IRIS_COLOR)
	_iris_rect = ColorRect.new()
	_iris_rect.material = _iris
	_iris_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_iris_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_iris_rect)
	_set_iris(1.25)


func _build_shot(i: int) -> Node3D:
	var s: Dictionary = SHOTS[i]
	var g := Node3D.new()
	g.name = "Shot_%s" % s["id"]
	add_child(g)
	for d in s.get("lights", []):
		var l := OmniLight3D.new()
		l.position = _vec(d["pos"])
		var c: Array = d.get("color", [1, 1, 1])
		l.light_color = Color(c[0], c[1], c[2])
		l.light_energy = d.get("energy", 1.0)
		l.omni_range = d.get("range", 3.0)
		l.shadow_enabled = false
		g.add_child(l)
	if with_actors:
		for d in s.get("actors", []):
			var a := BackdropActor.new()
			a.name = d["name"]
			g.add_child(a)
			a.setup(d)
	return g


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## 背景里的一个角色：沿路线走（或站着、坐着做动作）。不碰物理、不联机，只摆模型。
## 配置项：look 外观（学生）或 rig（guard / teacher）；path 路线点（只有一个点 = 原地）；speed 速度；
## loop 走完回到起点继续（否则往返）；wait 每到一个路线点停几秒；face 原地时面朝的点；
## acts 原地定时做的动作 [动作, 间隔秒, 首次延迟秒]（wave / interact / jump）；
## sit 坐着（path 的 y 按椅面高度减坐姿高度给）、typing 打字；crouch 蹲着；offset 开局在路线上的进度（秒）
class BackdropActor:
	extends Node3D

	var model: StudentModel
	var path: Array[Vector3] = []
	var speed := 0.0
	var loop := false
	var wait := 0.0
	var face := Vector3.INF
	var acts: Array = []  # [[动作, 间隔, 剩余秒数], ...]
	var crouch := false
	var sit := false

	var _seg := 0
	var _dir := 1
	var _seg_t := 0.0
	var _wait_left := 0.0
	var _air := -1.0  # 起跳后经过的秒数（< 0 = 在地上）

	func setup(d: Dictionary) -> void:
		model = StudentModel.new()
		model.name = "Model"
		model.rig_id = d.get("rig", &"student")
		if d.has("look"):
			model.look = Assets.load(TitleBackdrop.LOOKS + String(d["look"])) as StudentLook
		add_child(model)
		for p in d["path"]:
			path.append(Vector3(p[0], p[1], p[2]))
		speed = d.get("speed", 0.0)
		loop = d.get("loop", false)
		wait = d.get("wait", 0.0)
		crouch = d.get("crouch", false)
		sit = d.get("sit", false)
		model.typing = d.get("typing", false)
		for a in d.get("acts", []):
			acts.append([a[0], a[1], a[2]])
		position = path[0]
		if d.has("face"):
			face = TitleBackdrop._vec(d["face"])
			_face_toward(face)
		if d.has("offset"):
			advance(d["offset"])

	func _process(delta: float) -> void:
		advance(delta)

	func advance(delta: float) -> void:
		if model == null:
			return
		if sit:
			model.stance = StudentModel.Stance.SIT
		else:
			model.stance = StudentModel.Stance.CROUCH if crouch else StudentModel.Stance.STAND
		if path.size() < 2 or speed <= 0.0:
			model.speed = 0.0
			for a in acts:
				a[2] -= delta
				if a[2] <= 0.0:
					a[2] += a[1]
					if a[0] == &"jump":
						_jump()
					else:
						model.play_action(a[0])
			_update_jump(delta)
			return
		var left := delta
		while left > 0.0:
			if _wait_left > 0.0:
				var w := minf(_wait_left, left)
				_wait_left -= w
				left -= w
				model.speed = 0.0
				continue
			var a := path[_seg]
			var b := path[_next()]
			var remain := a.distance_to(b) - _seg_t
			var step := speed * left
			if step < remain:
				_seg_t += step
				left = 0.0
			else:
				left -= remain / speed
				_seg = _next()
				_seg_t = 0.0
				if not loop and (_seg == 0 or _seg == path.size() - 1):
					_dir = -_dir
				if wait > 0.0:
					_wait_left = wait
			var p0 := path[_seg]
			var p1 := path[_next()]
			position = p0.lerp(p1, _seg_t / maxf(p0.distance_to(p1), 0.001))
			_face_toward(p1)
			model.speed = speed if _wait_left <= 0.0 else 0.0

	## 原地蹦一下：模型播起跳 / 下落，位置按抛物线抬起
	func _jump() -> void:
		if _air >= 0.0:
			return
		_air = 0.0
		model.jump()

	func _update_jump(delta: float) -> void:
		if _air < 0.0:
			return
		_air += delta
		var k := _air / 0.62
		if k >= 1.0:
			_air = -1.0
			model.position.y = 0.0
			model.stance = StudentModel.Stance.STAND
			return
		model.position.y = 4.0 * 0.55 * k * (1.0 - k)
		model.stance = StudentModel.Stance.AIR if k > 0.35 else StudentModel.Stance.STAND

	func _next() -> int:
		if loop:
			return (_seg + 1) % path.size()
		return clampi(_seg + _dir, 0, path.size() - 1)

	func _face_toward(p: Vector3) -> void:
		var d := p - position
		d.y = 0.0
		if d.length_squared() > 0.0001:
			rotation.y = atan2(-d.x, -d.z)
