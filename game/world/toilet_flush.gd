class_name ToiletFlush
extends Node3D
## 马桶冲水效果（素材库厕所隔间 ce_suo_*.glb）：按钮按下、水面旋涡下陷、内壁水流、水花、水位降了再回升，加冲水音效。
##
## 模型里 matong 下自带 FlushWater 组（Water Surface 水面、Inner Wall Flow 内壁水流、Fine Water Droplets 水花位置），
## 原本都是不透明白色；prepare 把它们换成水的着色器（平时是静水，内壁水流隐藏）。
## 用法：ToiletFlush.of(隔间).flush()；上完厕所起身时由 Seating 在两端各自调用（冲水是外观效果，不需要再同步）。
## 冲水声同时发噪声事件（Audio.play_3d 的 loudness），保安以后能听到。

const SOUND := "audio/sfx/toilet_flush"
## 冲水声能被听到的距离（米）
const LOUDNESS := 9.0
const DURATION := 3.4
const WATER_SHADER := preload("res://game/world/toilet_flush_water.gdshader")
const WALL_SHADER := preload("res://game/world/toilet_flush_wall.gdshader")

var _surface: MeshInstance3D
var _wall: MeshInstance3D
var _button: MeshInstance3D
var _drops: CPUParticles3D
var _water_mat: ShaderMaterial
var _wall_mat: ShaderMaterial
var _surface_y := 0.0
var _button_y := 0.0
var _spin := 0.0
var _t := -1.0  # 冲水进行到第几秒，-1 = 没在冲


## 取 / 建隔间上的冲水控制节点；不是马桶隔间返回 null
static func of(stall: Node3D) -> ToiletFlush:
	var f := stall.get_node_or_null(^"ToiletFlush") as ToiletFlush
	if f != null:
		return f
	if stall.find_child("FlushWater", true, false) == null:
		return null
	f = ToiletFlush.new()
	f.name = "ToiletFlush"
	stall.add_child(f)
	f._prepare(stall)
	return f


func is_flushing() -> bool:
	return _t >= 0.0


func flush() -> void:
	if _surface == null:
		return
	_t = 0.0
	_spin = 0.0
	if _wall != null:
		_wall.visible = true
	set_process(true)
	var at: Vector3 = _surface.global_position if _surface != null else global_position
	get_node(^"/root/Audio").play_3d(SOUND, at, {"loudness": LOUDNESS, "source": get_parent(), "unit_size": 3.0})


func _prepare(stall: Node3D) -> void:
	_surface = stall.find_child("Water Surface", true, false) as MeshInstance3D
	_wall = stall.find_child("Inner Wall Flow", true, false) as MeshInstance3D
	_button = stall.find_child("matong1_pCylinder1", true, false) as MeshInstance3D
	if _surface != null:
		var box := _surface.get_aabb()
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = WATER_SHADER
		_water_mat.set_shader_parameter(&"center", box.get_center())
		_water_mat.set_shader_parameter(&"radius", maxf(box.size.x, box.size.z) * 0.5)
		_surface.material_override = _water_mat
		_surface_y = _surface.position.y
	if _wall != null:
		_wall_mat = ShaderMaterial.new()
		_wall_mat.shader = WALL_SHADER
		_wall_mat.set_shader_parameter(&"center", _wall.get_aabb().get_center())
		_wall.material_override = _wall_mat
		_wall.visible = false
	if _button != null:
		_button_y = _button.position.y
	var spot := stall.find_child("Fine Water Droplets", true, false) as Node3D
	_drops = _make_drops()
	(spot if spot != null else self).add_child(_drops)
	set_process(false)


func _make_drops() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Splash"
	p.emitting = false
	p.one_shot = true
	p.amount = 36
	p.lifetime = 0.7
	p.explosiveness = 0.25
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.06
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var m := SphereMesh.new()
	m.radius = 0.006
	m.height = 0.012
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.94, 1.0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	m.material = mat
	p.mesh = m
	return p


func _process(delta: float) -> void:
	if _t < 0.0:
		set_process(false)
		return
	_t += delta
	var t := _t
	# 旋涡强度：0.1~0.5 s 起旋，1.8 s 后慢慢平静
	var swirl := smoothstep(0.1, 0.5, t) * (1.0 - smoothstep(1.8, 3.0, t))
	# 内壁水流：比旋涡早停
	var flow := smoothstep(0.05, 0.35, t) * (1.0 - smoothstep(1.4, 2.2, t))
	# 水位：冲走时降下去，之后回水
	var level := -0.03 * smoothstep(0.4, 1.4, t) * (1.0 - smoothstep(1.9, 3.2, t))
	_spin += delta * (1.5 + 11.0 * swirl)
	if _water_mat != null:
		_water_mat.set_shader_parameter(&"swirl", swirl)
		_water_mat.set_shader_parameter(&"spin", _spin)
		_surface.position.y = _surface_y + level
	if _wall_mat != null:
		_wall_mat.set_shader_parameter(&"flow", flow)
		_wall_mat.set_shader_parameter(&"spin", _spin)
	# 按钮：按下 8 mm，0.25 s 后弹回
	if _button != null:
		_button.position.y = _button_y - 0.008 * (1.0 - smoothstep(0.15, 0.3, t))
	if t >= 0.25 and t - delta < 0.25 and _drops != null:
		_drops.restart()
	if t >= DURATION:
		_t = -1.0
		if _wall != null:
			_wall.visible = false
		if _surface != null:
			_surface.position.y = _surface_y
		set_process(false)
