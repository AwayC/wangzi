class_name GameSettings
extends RefCounted
## 玩家设置的数据（画面 / 声音 / 操作 / 改键）：默认值、取值范围、读写 user://settings.cfg。
## 这里只管数据，不管生效；生效由 Settings 服务（core/settings/settings.gd）做。
##
##   var s := GameSettings.new()          全是默认值
##   s.load_from(GameSettings.PATH)       读文件（没有文件就保持默认）
##   s.set_value("audio/music", 0.5)      写入时按 RANGES / OPTIONS 校正
##   s.set_binding(&"interact", {"key": KEY_F})   改键（和别的动作冲突时互换）
##   s.save_to(GameSettings.PATH)
##
## 设置界面（ui/panels/menu/settings_panel）按 ROWS 生成控件，新增设置项：DEFAULTS 加默认值、
## RANGES 或 OPTIONS 加范围、ROWS 加一行，再在 Settings._apply_* 里让它生效。

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"display/window_mode": 0,
	"display/resolution": "1600x900",
	"display/vsync": true,
	"display/max_fps": 0,
	"display/quality": 2,
	"display/shadows": 2,
	"display/aa": 2,
	"display/render_scale": 1.0,
	"display/night_brightness": 1.0,
	"audio/master": 0.8,
	"audio/music": 0.7,
	"audio/sfx": 1.0,
	"audio/ui": 0.9,
	"controls/mouse_sensitivity": 1.0,
	"controls/invert_y": false,
	"controls/fov": 75.0,
}

## 连续值的范围：[最小, 最大, 步长]
const RANGES := {
	"display/render_scale": [0.5, 1.0, 0.05],
	"display/night_brightness": [0.5, 1.6, 0.05],
	"audio/master": [0.0, 1.0, 0.05],
	"audio/music": [0.0, 1.0, 0.05],
	"audio/sfx": [0.0, 1.0, 0.05],
	"audio/ui": [0.0, 1.0, 0.05],
	"controls/mouse_sensitivity": [0.1, 3.0, 0.1],
	"controls/fov": [60.0, 100.0, 1.0],
}

## 选项：值 → 显示文字（值是下标或具体取值）
const WINDOW_MODES := ["窗口", "全屏", "独占全屏"]
const RESOLUTIONS := ["1280x720", "1600x900", "1920x1080", "2560x1440"]
const MAX_FPS := [0, 30, 60, 120, 144, 240]
const QUALITY := ["低", "中", "高", "自定义"]
const SHADOWS := ["低", "中", "高"]
const AA := ["关闭", "FXAA", "SMAA", "MSAA 2x", "MSAA 4x", "TAA"]
const OPTIONS := {
	"display/window_mode": WINDOW_MODES,
	"display/resolution": RESOLUTIONS,
	"display/max_fps": MAX_FPS,
	"display/quality": QUALITY,
	"display/shadows": SHADOWS,
	"display/aa": AA,
}
## 画质档位（低 / 中 / 高）对应的各项；改了其中任何一项档位就变成"自定义"
const QUALITY_CUSTOM := 3
const PRESETS := [
	{"display/shadows": 0, "display/aa": 1, "display/render_scale": 0.75},
	{"display/shadows": 1, "display/aa": 2, "display/render_scale": 0.9},
	{"display/shadows": 2, "display/aa": 2, "display/render_scale": 1.0},
]

## 设置界面的行：[分页, 键, 名字, 控件]；控件：seg 分段按钮 / step 左右切换 / toggle 开关 / slider 滑条
## slider 的显示格式见 format_value
const ROWS := [
	["display", "display/window_mode", "显示模式", "seg"],
	["display", "display/quality", "画质档位", "seg"],
	["display", "display/resolution", "窗口大小", "step"],
	["display", "display/shadows", "阴影", "seg"],
	["display", "display/vsync", "垂直同步", "toggle"],
	["display", "display/aa", "抗锯齿", "step"],
	["display", "display/max_fps", "帧率上限", "step"],
	["display", "display/render_scale", "渲染精度", "slider"],
	["display", "display/night_brightness", "夜间亮度", "slider"],
	["audio", "audio/master", "总音量", "slider"],
	["audio", "audio/music", "音乐", "slider"],
	["audio", "audio/sfx", "音效", "slider"],
	["audio", "audio/ui", "界面音", "slider"],
	["controls", "controls/mouse_sensitivity", "鼠标灵敏度", "slider"],
	["controls", "controls/fov", "视野 FOV", "slider"],
	["controls", "controls/invert_y", "Y 轴反转", "toggle"],
]

var values := {}
## 改过的按键：动作 → 事件描述（InputBindings.make_event 的格式，只放键盘 / 鼠标）。没改过的不存
var bindings := {}


func _init() -> void:
	reset()


func reset() -> void:
	values = DEFAULTS.duplicate()
	bindings = {}


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


## 写入一项（按类型、范围、选项校正）；返回实际写入的值。未知的键忽略。
func set_value(key: String, v: Variant) -> Variant:
	if not DEFAULTS.has(key):
		return null
	values[key] = sanitize(key, v)
	return values[key]


static func sanitize(key: String, v: Variant) -> Variant:
	var def: Variant = DEFAULTS[key]
	match typeof(def):
		TYPE_BOOL:
			return bool(v) if (v is bool or v is int or v is float) else def
		TYPE_FLOAT:
			if not (v is float or v is int):
				return def
			var r: Array = RANGES.get(key, [])
			var f := float(v)
			if r.size() == 3:
				f = clampf(snappedf(f, r[2]), r[0], r[1])
			return f
		TYPE_INT:
			if not (v is float or v is int):
				return def
			var opts: Array = OPTIONS.get(key, [])
			if key == "display/max_fps":
				return int(v) if opts.has(int(v)) else def
			return clampi(int(v), 0, opts.size() - 1) if not opts.is_empty() else int(v)
		TYPE_STRING:
			var s := str(v)
			var opts2: Array = OPTIONS.get(key, [])
			return s if opts2.is_empty() or opts2.has(s) else def
	return def


## 选画质档位：低 / 中 / 高 把阴影、抗锯齿、渲染精度一起改掉
func apply_quality(q: int) -> void:
	set_value("display/quality", q)
	if q >= 0 and q < PRESETS.size():
		for k in PRESETS[q]:
			values[k] = PRESETS[q][k]


## 单独改了阴影 / 抗锯齿 / 渲染精度之后，档位对不上任何预设就算"自定义"
func refresh_quality() -> void:
	for q in PRESETS.size():
		var hit := true
		for k in PRESETS[q]:
			if not is_equal_approx(float(get_value(k)), float(PRESETS[q][k])):
				hit = false
				break
		if hit:
			values["display/quality"] = q
			return
	values["display/quality"] = QUALITY_CUSTOM


## 某个动作当前的主按键（改过的，否则默认的）
func binding(action: StringName) -> Dictionary:
	return bindings.get(action, InputBindings.default_primary(action))


## 改键；新按键已经是别的可改动作的主按键时，两个互换。返回被互换的动作（没有就是 &""）
func set_binding(action: StringName, desc: Dictionary) -> StringName:
	var old := binding(action)
	var swapped := &""
	for other in InputBindings.rebindable_actions():
		if other != action and InputBindings.same_desc(binding(other), desc):
			_store_binding(other, old)
			swapped = other
	_store_binding(action, desc)
	return swapped


func _store_binding(action: StringName, desc: Dictionary) -> void:
	if InputBindings.same_desc(desc, InputBindings.default_primary(action)):
		bindings.erase(action)
	else:
		bindings[action] = desc.duplicate()


func duplicate_settings() -> GameSettings:
	var s := GameSettings.new()
	s.values = values.duplicate(true)
	s.bindings = bindings.duplicate(true)
	return s


func equals(other: GameSettings) -> bool:
	if other == null:
		return false
	for k in DEFAULTS:
		var a: Variant = get_value(k)
		var b: Variant = other.get_value(k)
		if a is float or b is float:
			if not is_equal_approx(float(a), float(b)):
				return false
		elif a != b:
			return false
	if bindings.size() != other.bindings.size():
		return false
	for k in bindings:
		if not other.bindings.has(k) or not InputBindings.same_desc(bindings[k], other.bindings[k]):
			return false
	return true


func save_to(path: String) -> Error:
	var cf := ConfigFile.new()
	for k: String in DEFAULTS:
		cf.set_value(k.get_slice("/", 0), k.get_slice("/", 1), get_value(k))
	for action in bindings:
		cf.set_value("bindings", String(action), bindings[action])
	return cf.save(path)


## 读文件：没有文件返回 ERR_FILE_NOT_FOUND 并保持默认；文件里不认识或越界的值按默认 / 范围校正
func load_from(path: String) -> Error:
	reset()
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var cf := ConfigFile.new()
	var err := cf.load(path)
	if err != OK:
		return err
	for k: String in DEFAULTS:
		var sec := k.get_slice("/", 0)
		var name := k.get_slice("/", 1)
		if cf.has_section_key(sec, name):
			set_value(k, cf.get_value(sec, name))
	if cf.has_section("bindings"):
		for action in cf.get_section_keys("bindings"):
			var desc: Variant = cf.get_value("bindings", action)
			if InputBindings.is_rebindable(StringName(action)) and desc is Dictionary and InputBindings.make_event(desc) != null:
				_store_binding(StringName(action), desc)
	return OK


## 显示用的文字
static func format_value(key: String, v: Variant) -> String:
	match key:
		"display/render_scale":
			return "%d%%" % roundi(float(v) * 100.0)
		"display/night_brightness", "controls/mouse_sensitivity":
			return "%.1f×" % float(v)
		"controls/fov":
			return "%d°" % roundi(float(v))
		"display/max_fps":
			return "不限制" if int(v) == 0 else "%d 帧" % int(v)
		"display/resolution":
			return str(v).replace("x", " × ")
		"display/vsync", "controls/invert_y":
			return "开" if bool(v) else "关"
	if key.begins_with("audio/"):
		return "%d" % roundi(float(v) * 100.0)
	var opts: Array = OPTIONS.get(key, [])
	if v is int and v >= 0 and v < opts.size():
		return str(opts[v])
	return str(v)


## 选项类设置（seg / step）的所有取值
static func option_values(key: String) -> Array:
	var opts: Array = OPTIONS.get(key, [])
	if key == "display/max_fps" or key == "display/resolution":
		return opts.duplicate()
	return range(opts.size())
