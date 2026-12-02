class_name CampusLighting
extends Node
## 校园昼夜光照（TL-05 的画面部分）：白天 / 傍晚 / 夜里三套光照，切换时平滑过渡。GameLevel 加载时生成（节点名 Lighting）。
##
## 改的东西（都在运行时改，campus.tscn 是生成的、不动它；环境资源先复制一份，不影响别的场景实例）：
##   太阳 Sun          白天暖白 → 傍晚低角度橙光 → 夜里冷蓝月光（同一盏方向光，角度、颜色、强度插值）
##   天空、环境光      夜里天空压暗，环境光从"天空"换成很弱的蓝色环境光（night_brightness 调它，保证暗处看得清轮廓）
##   体积雾            夜里一层很淡的雾：手电、屏幕、窗外月光照出光柱（光柱先于人出现，是保安的预警）
##   自动曝光          夜里打开（CameraAttributesPractical）：盯着屏幕再看暗处要缓一会儿，从暗处看亮处先过曝
##   泛光              夜里打开：屏幕、安全出口灯、手电正对时会晕开
##   调色（night_grade.gdshader，全屏，在 HUD 下面）：暗部去饱和、偏蓝，暗处加胶片颗粒，轻微暗角
##   夜灯              NIGHT_GROUP 组里的节点：Light3D 夜里才显示，有 set_night(on) 的调它（保安手电光束、屏幕光、出口灯的光）
## 色调映射沿用校园场景的 Filmic（试过 AgX：夜里高光好一些，但白天画面发灰，没换）。
##
## 夜里的光源：
##   ScreenGlow  有屏幕的家具（SCREENS 表）挂一块发光屏 + 一盏朝前的灯，内容在变所以亮度、颜色会轻微闪；电脑（PC-02）关机时设 powered = false
##   ExitSign    楼门、走廊出口、楼梯口卷帘门的门楣上挂"安全出口"绿灯（两面）
## light_at(位置) 给 AI 视觉用（0 全黑 ~ 1 亮）：白天 1，夜里按附近光源（LIGHT_GROUP 组里实现 brightness_at 的节点）算。
## 天文社的灯、教室灯（IA-04 / IA-06）做好后加进 LIGHT_GROUP 就会被 AI 算进去。
##
## 切换：set_phase(&"day" | &"dusk" | &"night", 过渡秒数)。时间轴（TL-01 / TL-05）接上之前默认白天；
## 启动参数 --phase=night 直接进夜里，控制台 `phase night [秒]`、`brightness 1.2`。
## 联机：光照是本机画面，两端各自按时间轴调 set_phase（时间轴本身由房主同步），这里不做同步。

signal phase_changed(phase: StringName)

const PHASES: Array[StringName] = [&"day", &"dusk", &"night"]
const NIGHT_GROUP := &"night_lights"
const LIGHT_GROUP := &"light_sources"
const GRADE_SHADER := "res://game/world/night_grade.gdshader"
## 调色层：在 HUD（10）下面
const GRADE_LAYER := 5
## 有屏幕的家具：模型路径 → [屏幕中心（模型本地）, 屏幕尺寸]；屏幕朝模型本地 +Z（坐的人那边）
const SCREENS := {
	"res://assets/props/astronomy/astro_computer_desk.glb": [Vector3(0.0, 1.07, -0.157), Vector2(0.55, 0.31)],
}
## 挂安全出口灯的门位类型
const EXIT_TYPES := ["building_entrance", "corridor_exit", "chain_shutter", "canteen_entrance"]

## 夜间亮度（设置项，0.5 ~ 1.6）：只调夜里的环境光
var night_brightness := 1.0
var phase := &"day"
## 0 白天 ~ 1 夜里（过渡中是中间值）；夜灯、调色、light_at 都按它
var night := 0.0

var env: Environment
var sun: DirectionalLight3D
var screens: Array[ScreenGlow] = []
var exit_signs: Array[ExitSign] = []

var _sky: ProceduralSkyMaterial
var _cam_attr: CameraAttributesPractical
var _grade: ShaderMaterial
var _grade_rect: ColorRect
var _day_q := Quaternion.IDENTITY
var _cur := {}
var _from := {}
var _to := {}
var _blend_t := 0.0
var _blend_len := 0.0
var _lights_on := false
var _light_check := 0.0


static func of(level: Node) -> CampusLighting:
	return level.get_node_or_null(^"Lighting") as CampusLighting


func build(level: Node3D) -> void:
	name = "Lighting"
	var we := level.find_children("*", "WorldEnvironment", true, false)
	sun = _find_sun(level)
	if we.is_empty() or sun == null:
		push_warning("CampusLighting: 关卡里没有 WorldEnvironment 或 Sun，不做昼夜光照")
		return
	var world_env := we[0] as WorldEnvironment
	env = (world_env.environment as Environment).duplicate(true)
	if env.sky != null:
		env.sky = env.sky.duplicate(true)
		_sky = env.sky.sky_material as ProceduralSkyMaterial
	world_env.environment = env
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# 体积雾：光柱要明显，往前散射多一些；雾只在夜里有密度
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_sky_affect = 0.25
	env.volumetric_fog_ambient_inject = 0.0
	env.glow_hdr_threshold = 0.9
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_cam_attr = CameraAttributesPractical.new()
	_cam_attr.auto_exposure_enabled = false
	_cam_attr.auto_exposure_speed = 0.6
	_cam_attr.auto_exposure_scale = 0.3
	_cam_attr.auto_exposure_min_sensitivity = 45.0
	_cam_attr.auto_exposure_max_sensitivity = 100.0
	world_env.camera_attributes = _cam_attr
	_day_q = sun.quaternion
	sun.shadow_enabled = true
	_build_grade()
	_build_screens(level)
	_build_exit_signs(level)
	var start := StringName(DebugArgs.get_str("phase", "day"))
	set_phase(start if PHASES.has(start) else &"day")
	if not Console.has_command("phase"):
		Console.register("phase", _cmd_phase, "phase day|dusk|night [过渡秒数]  切换昼夜光照")
		Console.register("brightness", _cmd_brightness, "brightness <0.5~1.6>  夜间亮度")
	Log.info("Lighting", "昼夜光照：%s，屏幕光 %d 个，安全出口灯 %d 个" % [phase, screens.size(), exit_signs.size()])


func _exit_tree() -> void:
	if Console.has_command("phase"):
		Console.unregister("phase")
		Console.unregister("brightness")


## 切到某个时段；seconds > 0 时平滑过渡
func set_phase(p: StringName, seconds := 0.0) -> void:
	if not PHASES.has(p) or env == null:
		return
	phase = p
	_to = _params(p)
	if seconds <= 0.0 or _cur.is_empty():
		_blend_len = 0.0
		_apply(_to)
	else:
		_from = _cur.duplicate()
		_blend_t = 0.0
		_blend_len = seconds
	phase_changed.emit(p)


func set_night_brightness(v: float) -> void:
	night_brightness = clampf(v, 0.5, 1.6)
	if env != null and _blend_len <= 0.0:
		_apply(_params(phase))


func is_night() -> bool:
	return night > 0.5


## 位置处的亮度（0 全黑 ~ 1 亮），给 AI 视觉（NpcPerception.light_at）
func light_at(pos: Vector3) -> float:
	var best := 0.0
	for n in get_tree().get_nodes_in_group(LIGHT_GROUP):
		if n.has_method(&"brightness_at"):
			best = maxf(best, float(n.brightness_at(pos)))
	return clampf(lerpf(1.0, best, night), 0.0, 1.0)


func _process(delta: float) -> void:
	if env == null:
		return
	if _blend_len > 0.0:
		_blend_t = minf(_blend_t + delta, _blend_len)
		var k := smoothstep(0.0, 1.0, _blend_t / _blend_len)
		_apply(_mix(_from, _to, k))
		if _blend_t >= _blend_len:
			_blend_len = 0.0
	# 后来加进来的夜灯（保安是在光照之后生成的）也要按当前时段开关
	_light_check -= delta
	if _light_check <= 0.0:
		_light_check = 0.5
		_sync_night_lights(true)


# ---------------------------------------------------------------- 三个时段的参数

func _params(p: StringName) -> Dictionary:
	match p:
		&"dusk":
			return {
				"sun_color": Color(1.0, 0.6, 0.36), "sun_energy": 0.95, "sun_q": _sun_dir(9.0, 25.0),
				"sky_top": Color(0.24, 0.27, 0.5), "sky_horizon": Color(0.98, 0.58, 0.38),
				"ground_bottom": Color(0.2, 0.17, 0.2), "ground_horizon": Color(0.85, 0.52, 0.4), "sky_energy": 0.9,
				"ambient_energy": 0.55, "ambient_sky": 1.0, "ambient_color": Color(0.5, 0.42, 0.5),
				"fog_density": 0.004, "fog_albedo": Color(1.0, 0.8, 0.7), "glow": 0.5, "exposure": 1.0, "night": 0.0,
			}
		&"night":
			return {
				"sun_color": Color(0.55, 0.66, 1.0), "sun_energy": 0.16, "sun_q": _sun_dir(38.0, -35.0),
				"sky_top": Color(0.006, 0.01, 0.03), "sky_horizon": Color(0.035, 0.05, 0.1),
				"ground_bottom": Color(0.005, 0.006, 0.01), "ground_horizon": Color(0.03, 0.04, 0.075), "sky_energy": 1.0,
				"ambient_energy": 0.05 * night_brightness, "ambient_sky": 0.0, "ambient_color": Color(0.32, 0.4, 0.62),
				"fog_density": 0.01, "fog_albedo": Color(0.7, 0.76, 0.9), "glow": 1.0, "exposure": 1.0, "night": 1.0,
			}
	return {
		"sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 1.4, "sun_q": _day_q,
		"sky_top": Color(0.42, 0.6, 0.86), "sky_horizon": Color(0.8, 0.86, 0.92),
		"ground_bottom": Color(0.55, 0.58, 0.6), "ground_horizon": Color(0.8, 0.86, 0.92), "sky_energy": 1.0,
		"ambient_energy": 0.9, "ambient_sky": 1.0, "ambient_color": Color(0.5, 0.5, 0.5),
		"fog_density": 0.0, "fog_albedo": Color(1, 1, 1), "glow": 0.0, "exposure": 1.0, "night": 0.0,
	}


## 方向光朝向：仰角 elev_deg（光从多高照下来），方位在白天太阳的基础上转 turn_deg
func _sun_dir(elev_deg: float, turn_deg: float) -> Quaternion:
	var d := -(Basis(_day_q).z)
	var h := Vector2(d.x, d.z).normalized().rotated(deg_to_rad(turn_deg))
	var e := deg_to_rad(elev_deg)
	var dir := Vector3(h.x * cos(e), -sin(e), h.y * cos(e))
	return Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in b:
		var va = a.get(key, b[key])
		var vb = b[key]
		if vb is Quaternion:
			out[key] = (va as Quaternion).slerp(vb, k)
		elif vb is Color:
			out[key] = (va as Color).lerp(vb, k)
		else:
			out[key] = lerpf(float(va), float(vb), k)
	return out


func _apply(v: Dictionary) -> void:
	_cur = v
	sun.light_color = v.sun_color
	sun.light_energy = v.sun_energy
	sun.quaternion = v.sun_q
	if _sky != null:
		_sky.sky_top_color = v.sky_top
		_sky.sky_horizon_color = v.sky_horizon
		_sky.ground_bottom_color = v.ground_bottom
		_sky.ground_horizon_color = v.ground_horizon
		_sky.sky_energy_multiplier = v.sky_energy
	env.ambient_light_energy = v.ambient_energy
	env.ambient_light_sky_contribution = v.ambient_sky
	env.ambient_light_color = v.ambient_color
	env.volumetric_fog_enabled = float(v.fog_density) > 0.0005
	env.volumetric_fog_density = v.fog_density
	env.volumetric_fog_albedo = v.fog_albedo
	env.glow_enabled = float(v.glow) > 0.01
	env.glow_intensity = 0.7 * float(v.glow)
	env.tonemap_exposure = v.exposure
	night = v.night
	_cam_attr.auto_exposure_enabled = night > 0.5
	if _grade != null:
		_grade.set_shader_parameter(&"amount", night)
		_grade_rect.visible = night > 0.01
	_sync_night_lights(false)


func _sync_night_lights(only_new: bool) -> void:
	var on := is_night()
	if only_new and on == _lights_on:
		# 只补后来加进组、状态还不对的
		for n in get_tree().get_nodes_in_group(NIGHT_GROUP):
			if n is Light3D and (n as Light3D).visible != on:
				(n as Light3D).visible = on
		return
	_lights_on = on
	for n in get_tree().get_nodes_in_group(NIGHT_GROUP):
		if n.has_method(&"set_night"):
			n.set_night(on)
		elif n is Light3D:
			(n as Light3D).visible = on


# ---------------------------------------------------------------- 生成

static func _find_sun(level: Node) -> DirectionalLight3D:
	for n in level.find_children("Sun", "DirectionalLight3D", true, false):
		return n as DirectionalLight3D
	for n in level.find_children("*", "DirectionalLight3D", true, false):
		return n as DirectionalLight3D
	return null


func _build_grade() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Grade"
	layer.layer = GRADE_LAYER
	add_child(layer)
	_grade_rect = ColorRect.new()
	_grade_rect.name = "NightGrade"
	_grade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade = ShaderMaterial.new()
	_grade.shader = load(GRADE_SHADER)
	_grade_rect.material = _grade
	_grade_rect.visible = false
	layer.add_child(_grade_rect)


func _build_screens(level: Node3D) -> void:
	var props: Array = level.find_children("*", "Node3D", true, false).filter(
		func(n): return SCREENS.has((n as Node).scene_file_path))
	props.sort_custom(func(a, b): return String(level.get_path_to(a)) < String(level.get_path_to(b)))
	for p in props:
		var spec: Array = SCREENS[(p as Node).scene_file_path]
		var g := ScreenGlow.new()
		g.name = "ScreenGlow"
		g.size = spec[1]
		(p as Node3D).add_child(g)
		g.position = spec[0]
		screens.append(g)


func _build_exit_signs(level: Node3D) -> void:
	var space := level.get_world_3d().direct_space_state
	var markers: Array = level.get_tree().get_nodes_in_group(&"doors").filter(
		func(m): return m is Node3D and level.is_ancestor_of(m) and EXIT_TYPES.has(String(m.get_meta("type", ""))))
	markers.sort_custom(func(a, b): return String(level.get_path_to(a)) < String(level.get_path_to(b)))
	var root := Node3D.new()
	root.name = "ExitSigns"
	add_child(root)
	for m in markers:
		var plan := DoorBuilder.probe(space, m as Node3D, [], 6.0)
		if plan.is_empty():
			continue
		var f: Vector3 = plan.facing
		var top: Vector3 = (plan.center as Vector3) + Vector3.UP * (float(plan.height) + 0.16)
		# 门楣两面各挂一块：从外面往墙打射线找墙面
		for s in [1.0, -1.0]:
			var n: Vector3 = f * s
			var q := PhysicsRayQueryParameters3D.create(top + n * 0.8, top - n * 0.1)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.normal as Vector3).dot(n) < 0.8:
				continue
			var es := ExitSign.new()
			es.name = "Exit%d" % exit_signs.size()
			root.add_child(es)
			es.global_position = (hit.position as Vector3) + n * 0.02
			es.look_at(es.global_position - n, Vector3.UP)
			exit_signs.append(es)


# ---------------------------------------------------------------- 控制台

func _cmd_phase(a: PackedStringArray) -> String:
	if a.is_empty():
		return "当前 %s（night=%.2f）" % [phase, night]
	var p := StringName(a[0])
	if not PHASES.has(p):
		return "phase day|dusk|night [秒]"
	set_phase(p, float(a[1]) if a.size() > 1 else 0.0)
	return "切到 %s" % p


func _cmd_brightness(a: PackedStringArray) -> String:
	if not a.is_empty():
		set_night_brightness(float(a[0]))
	return "夜间亮度 %.2f" % night_brightness
