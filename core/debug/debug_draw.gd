extends Node
## 调试绘制（autoload "DebugDraw"，FW-15）：运行时画线、圆、球、扇形（视锥）、3D 文字、屏幕文字。
##
##   DebugDraw.line(a, b, Color.RED)                 只画一帧
##   DebugDraw.sector(eye, forward, 45.0, 12.0, Color.YELLOW, 0.5)   水平扇形，保留 0.5 秒
##   DebugDraw.text_3d(pos, "Patrol")
##   DebugDraw.screen("ai", "保安：查看中")         屏幕左上角按 key 常驻一行，screen("ai", "") 清掉
##
## F3（动作 debug_draw）开关显示，启动参数 --debug-draw 默认打开。
## 发行版（非 debug 构建）里 enabled 为 false，所有调用直接返回。
## duration = 0 表示只画当前帧；DebugDraw 的 process_priority 很大，在其他节点之后统一重建网格。

const SERVICE_DEPS: Array[StringName] = [&"Controls"]

var enabled := OS.is_debug_build()
var shown := false

var _shapes: Array[Dictionary] = []  # {lines: PackedVector3Array, color, until_ms}
var _texts: Array[Dictionary] = []   # {pos, text, color, until_ms}
var _screen := {}                     # key -> text
var _mesh_instance: MeshInstance3D
var _mesh: ImmediateMesh
var _labels: Array[Label3D] = []
var _screen_label: Label


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100000
	shown = DebugArgs.has("debug-draw")
	_mesh = ImmediateMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Lines"
	_mesh_instance.mesh = _mesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_screen_label = Label.new()
	_screen_label.position = Vector2(12, 12)
	_screen_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_screen_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_screen_label)


func is_active() -> bool:
	return enabled and shown


func set_shown(on: bool) -> void:
	shown = on
	if not is_active():
		_clear()


func line(a: Vector3, b: Vector3, color := Color.RED, duration := 0.0) -> void:
	if is_active():
		_add_lines(PackedVector3Array([a, b]), color, duration)


func circle(center: Vector3, radius: float, color := Color.YELLOW, duration := 0.0, normal := Vector3.UP, segments := 24) -> void:
	if not is_active():
		return
	var basis := _basis_for(normal)
	var pts := PackedVector3Array()
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		pts.append(center + basis * Vector3(cos(a0), 0, sin(a0)) * radius)
		pts.append(center + basis * Vector3(cos(a1), 0, sin(a1)) * radius)
	_add_lines(pts, color, duration)


func sphere(center: Vector3, radius: float, color := Color.CYAN, duration := 0.0) -> void:
	circle(center, radius, color, duration, Vector3.UP)
	circle(center, radius, color, duration, Vector3.RIGHT)
	circle(center, radius, color, duration, Vector3.FORWARD)


## 水平扇形：从 origin 沿 forward（只取水平分量）左右各展开 half_angle_deg 度，半径 radius。
func sector(origin: Vector3, forward: Vector3, half_angle_deg: float, radius: float, color := Color.ORANGE, duration := 0.0, segments := 16) -> void:
	if not is_active():
		return
	var f := Vector3(forward.x, 0, forward.z)
	if f.length_squared() < 0.0001:
		f = Vector3.FORWARD
	f = f.normalized()
	var half := deg_to_rad(half_angle_deg)
	var pts := PackedVector3Array()
	var prev := Vector3.ZERO
	for i in segments + 1:
		var ang := -half + 2.0 * half * i / segments
		var p := origin + f.rotated(Vector3.UP, ang) * radius
		if i == 0 or i == segments:
			pts.append(origin)
			pts.append(p)
		if i > 0:
			pts.append(prev)
			pts.append(p)
		prev = p
	_add_lines(pts, color, duration)


func text_3d(pos: Vector3, text: String, color := Color.WHITE, duration := 0.0) -> void:
	if is_active():
		_texts.append({"pos": pos, "text": text, "color": color, "until": _until(duration)})


func screen(key: String, text: String) -> void:
	if not enabled:
		return
	if text == "":
		_screen.erase(key)
	else:
		_screen[key] = text


func shape_count() -> int:
	return _shapes.size()


func text_count() -> int:
	return _texts.size()


func _input(event: InputEvent) -> void:
	if enabled and event.is_action_pressed(&"debug_draw"):
		set_shown(not shown)


func _process(_delta: float) -> void:
	if not enabled:
		return
	_rebuild()
	var now := Time.get_ticks_msec()
	_shapes = _shapes.filter(func(s): return s["until"] > now)
	_texts = _texts.filter(func(t): return t["until"] > now)  # 只画一帧的 until = -1，重建后即去掉


func _rebuild() -> void:
	_mesh.clear_surfaces()
	var total := 0
	for s in _shapes:
		total += (s["lines"] as PackedVector3Array).size()
	if total > 0:
		_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for s in _shapes:
			for p in s["lines"]:
				_mesh.surface_set_color(s["color"])
				_mesh.surface_add_vertex(p)
		_mesh.surface_end()
	while _labels.size() < _texts.size():
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0015
		add_child(l)
		_labels.append(l)
	for i in _labels.size():
		var l := _labels[i]
		l.visible = i < _texts.size()
		if l.visible:
			l.position = _texts[i]["pos"]
			l.text = _texts[i]["text"]
			l.modulate = _texts[i]["color"]
	var lines := PackedStringArray()
	var keys := _screen.keys()
	keys.sort()
	for k in keys:
		lines.append(_screen[k])
	_screen_label.text = "\n".join(lines) if shown else ""


func _add_lines(pts: PackedVector3Array, color: Color, duration: float) -> void:
	_shapes.append({"lines": pts, "color": color, "until": _until(duration)})


## duration <= 0 → -1：只参与本帧重建，重建后立刻去掉
func _until(duration: float) -> int:
	return -1 if duration <= 0.0 else Time.get_ticks_msec() + int(duration * 1000.0)


func _clear() -> void:
	_shapes.clear()
	_texts.clear()
	if _mesh != null:
		_mesh.clear_surfaces()
	for l in _labels:
		l.visible = false
	if _screen_label != null:
		_screen_label.text = ""


static func _basis_for(normal: Vector3) -> Basis:
	var n := normal.normalized()
	if n.is_equal_approx(Vector3.UP):
		return Basis.IDENTITY
	var x := Vector3.UP.cross(n).normalized() if absf(n.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var z := x.cross(n).normalized()
	return Basis(x, n, z)
