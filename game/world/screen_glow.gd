class_name ScreenGlow
extends Node3D
## 显示器亮着的屏幕（夜里的主要光源，FX-02）：一块发光屏 + 一盏朝前的灯，挂在家具模型的屏幕位置（CampusLighting.SCREENS），跟着家具一起推。
## 屏幕朝本地 +Z。放着动漫 / 游戏，所以亮度、颜色隔一会儿换一下，再叠一点闪烁；灯光、屏幕颜色一起变。
## 电脑（PC-02）关机时设 powered = false；白天灯关着（屏幕照样亮，只是不打光）。
## brightness_at(位置) 给 CampusLighting.light_at：屏幕前 REACH 米内算亮处（被屏幕照亮的人更容易被看见）。

## 屏幕能照亮多远（米），也是 AI 视觉算"亮处"的范围
const REACH := 3.0
const LIGHT_ENERGY := 3.0
## 换画面的间隔（秒）
const SHOT_MIN := 1.2
const SHOT_MAX := 4.0
## 画面的颜色（动漫画面：偏蓝的夜景、暖色室内、亮的白天场景……）
const PALETTE := [Color(0.55, 0.72, 1.0), Color(1.0, 0.82, 0.62), Color(0.78, 0.95, 1.0), Color(0.9, 0.7, 1.0), Color(0.7, 1.0, 0.8)]

var size := Vector2(0.55, 0.31)
var powered := true:
	set(v):
		powered = v
		_refresh()

var light: SpotLight3D
var _mat: StandardMaterial3D
var _quad: MeshInstance3D
var _night := false
var _color := Color(0.7, 0.8, 1.0)
var _target := Color(0.7, 0.8, 1.0)
var _level := 1.0
var _target_level := 1.0
var _shot := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = hash(String(get_path()))
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.0, 0.0, 0.0)
	_mat.roughness = 0.25
	_mat.emission_enabled = true
	var q := QuadMesh.new()
	q.size = size
	q.material = _mat
	_quad = MeshInstance3D.new()
	_quad.name = "Screen"
	_quad.mesh = q
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)
	light = SpotLight3D.new()
	light.name = "Light"
	light.rotation_degrees.y = 180.0  # 灯默认照 -Z，转过来照屏幕前面
	light.position = Vector3(0, 0, 0.03)
	light.spot_range = REACH
	light.spot_angle = 72.0
	light.spot_angle_attenuation = 0.6
	light.spot_attenuation = 1.2
	light.light_energy = LIGHT_ENERGY
	light.light_specular = 0.2
	light.light_volumetric_fog_energy = 1.2
	light.shadow_enabled = true
	light.shadow_bias = 0.05
	add_child(light)
	add_to_group(CampusLighting.NIGHT_GROUP)
	add_to_group(CampusLighting.LIGHT_GROUP)
	_refresh()


func set_night(on: bool) -> void:
	_night = on
	_refresh()


func is_lit() -> bool:
	return powered and _night


func brightness_at(pos: Vector3) -> float:
	if not is_lit():
		return 0.0
	var to := pos - global_position
	var d := to.length()
	if d > REACH:
		return 0.0
	# 屏幕背后照不到
	if to.dot(global_basis.z) < 0.0:
		return 0.0
	return 0.85 * (1.0 - d / REACH)


func _refresh() -> void:
	if _mat == null:
		return
	_quad.visible = powered
	light.visible = powered and _night
	set_process(powered)


func _process(delta: float) -> void:
	_shot -= delta
	if _shot <= 0.0:
		_shot = _rng.randf_range(SHOT_MIN, SHOT_MAX)
		_target = PALETTE[_rng.randi() % PALETTE.size()]
		_target_level = _rng.randf_range(0.6, 1.0)
	var k := clampf(delta * 6.0, 0.0, 1.0)
	_color = _color.lerp(_target, k)
	_level = lerpf(_level, _target_level, k)
	# 画面里的小变化（人物动、镜头动）
	var flicker := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.011) * sin(Time.get_ticks_msec() * 0.0037)
	var e := _level * flicker
	_mat.emission = _color
	_mat.emission_energy_multiplier = 1.4 * e
	light.light_color = _color
	light.light_energy = LIGHT_ENERGY * e
