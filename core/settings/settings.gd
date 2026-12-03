extends Node
## 设置服务（autoload "Settings"）：启动时读 user://settings.cfg 并生效；设置界面改完调 commit 保存。
##
##   Settings.current                     当前生效的设置（GameSettings，别直接改它）
##   var s := Settings.current.duplicate_settings(); s.set_value(...); Settings.commit(s)   改设置 → 生效 → 存盘
##   Settings.changed.connect(...)        设置生效后（玩家改灵敏度 / FOV、关卡改夜间亮度在这里跟着变）
##   Settings.mouse_sensitivity() / invert_y() / fov() / night_brightness()
##
## 生效范围（apply）：窗口模式 / 大小、垂直同步、帧率上限、阴影、抗锯齿、渲染精度（根视口）、各总线音量、改键。
## 工具 / 测试脚本（--script）不读文件，保持默认值；headless 或命令行指定了窗口位置 / 大小（tools/dual.sh）时不改窗口。

const SERVICE_DEPS: Array[StringName] = [&"Audio", &"Controls"]

## 阴影档位：[方向光阴影图尺寸, 点光 / 聚光阴影图尺寸, 软阴影质量]
const SHADOW_LEVELS := [
	[1024, 2048, RenderingServer.SHADOW_QUALITY_HARD],
	[2048, 4096, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW],
	[4096, 4096, RenderingServer.SHADOW_QUALITY_SOFT_LOW],
]
## 命令行里出现这些参数时不改窗口（双开联机把窗口排在左右两边）
const WINDOW_ARGS := ["--resolution", "--position", "--fullscreen", "--windowed", "--maximized"]

signal changed(settings: GameSettings)

var current := GameSettings.new()
var path := GameSettings.PATH


func setup() -> void:
	if App.is_tool_run():
		return
	var err := current.load_from(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		Log.warn("Settings", "读取设置失败（%s），用默认值" % error_string(err))
	apply(current)


## 保存并生效。返回存盘结果。
func commit(s: GameSettings) -> Error:
	current = s.duplicate_settings()
	apply(current)
	var err := current.save_to(path)
	if err != OK:
		Log.warn("Settings", "保存设置失败：%s" % error_string(err))
	return err


## 恢复默认（生效并存盘）
func restore_defaults() -> Error:
	return commit(GameSettings.new())


func apply(s: GameSettings) -> void:
	_apply_window(s)
	_apply_render(s)
	_apply_audio(s)
	InputBindings.apply_primary(s.bindings)
	changed.emit(s)


func mouse_sensitivity() -> float:
	return float(current.get_value("controls/mouse_sensitivity"))


func invert_y() -> bool:
	return bool(current.get_value("controls/invert_y"))


func fov() -> float:
	return float(current.get_value("controls/fov"))


func night_brightness() -> float:
	return float(current.get_value("display/night_brightness"))


## 能不能改窗口（headless、命令行指定了窗口参数时不能）
func can_change_window() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	for a in OS.get_cmdline_args():
		for w in WINDOW_ARGS:
			if a == w or a.begins_with(w + "="):
				return false
	return true


func _apply_window(s: GameSettings) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if s.get_value("display/vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(s.get_value("display/max_fps"))
	if not can_change_window():
		return
	var mode: int = s.get_value("display/window_mode")
	var want: Window.Mode = [
		Window.MODE_WINDOWED,
		Window.MODE_FULLSCREEN,
		Window.MODE_EXCLUSIVE_FULLSCREEN,
	][mode]
	var win := get_window()
	if win.mode != want:
		win.mode = want
	if want == Window.MODE_WINDOWED:
		var p := String(s.get_value("display/resolution")).split("x")
		var size := Vector2i(int(p[0]), int(p[1]))
		var screen := DisplayServer.screen_get_usable_rect(win.current_screen).size
		size = size.min(screen)
		if win.size != size:
			win.size = size
			win.move_to_center()


func _apply_render(s: GameSettings) -> void:
	Engine.max_fps = int(s.get_value("display/max_fps"))
	var vp := get_viewport()
	var aa: int = s.get_value("display/aa")
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED,
		Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_DISABLED][aa]
	vp.screen_space_aa = [Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA,
		Viewport.SCREEN_SPACE_AA_SMAA, Viewport.SCREEN_SPACE_AA_DISABLED,
		Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED][aa]
	vp.use_taa = aa == 5
	var scale := float(s.get_value("display/render_scale"))
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	var sh: Array = SHADOW_LEVELS[int(s.get_value("display/shadows"))]
	RenderingServer.directional_shadow_atlas_set_size(sh[0], true)
	vp.positional_shadow_atlas_size = sh[1]
	RenderingServer.directional_soft_shadow_filter_set_quality(sh[2])
	RenderingServer.positional_soft_shadow_filter_set_quality(sh[2])


func _apply_audio(s: GameSettings) -> void:
	Audio.set_bus_volume(&"Master", float(s.get_value("audio/master")))
	Audio.set_bus_volume(&"Music", float(s.get_value("audio/music")))
	Audio.set_bus_volume(&"SFX", float(s.get_value("audio/sfx")))
	Audio.set_bus_volume(&"Voice", float(s.get_value("audio/sfx")))
	Audio.set_bus_volume(&"UI", float(s.get_value("audio/ui")))
