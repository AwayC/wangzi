extends UIPanel
## 标题界面（叠在动态背景 TitleBackdrop 上）：开始游戏 / 测试 / 设置 / 退出。
## 场景由 tools/build_menu_ui.gd 生成。"测试"只在调试版本（编辑器运行、debug 导出）里显示。
## 右上角钟点牌跟着背景镜头换（TitleBackdrop.shot_changed，钟点写在它的 SHOTS 表里）。

const PANEL := {"address": "ui/menu/title_menu", "layer": UILayer.NORMAL, "cache": true}
const LobbyPanel = preload("res://ui/panels/menu/lobby_panel.gd")
const SettingsPanel = preload("res://ui/panels/menu/settings_panel.gd")
const DevPanel = preload("res://ui/panels/menu/dev_panel.gd")
const HOVER_SHIFT := 15.0

@onready var _logo: Control = %Logo
@onready var _start_btn: Button = %StartBtn
@onready var _dev_btn: Button = %DevBtn
@onready var _settings_btn: Button = %SettingsBtn
@onready var _quit_btn: Button = %QuitBtn
@onready var _clock: Control = %Clock
@onready var _clock_time: Label = %ClockTime
@onready var _clock_caption: Label = %ClockCaption
@onready var _version: Label = %VersionText

var _backdrop: Node
var _t := 0.0
var _rest := {}  # 按钮 → 原始 x


func _on_create() -> void:
	_start_btn.pressed.connect(func(): UI.open(LobbyPanel, {"level": Flow.menu_level()}))
	_dev_btn.pressed.connect(func(): UI.open(DevPanel))
	_settings_btn.pressed.connect(func(): UI.open(SettingsPanel))
	_quit_btn.pressed.connect(func(): get_tree().quit())
	_dev_btn.visible = OS.is_debug_build()
	if not _dev_btn.visible:  # 没有"测试"时下面两个按钮往上补位
		_settings_btn.position.y -= 120.0
		_quit_btn.position.y -= 120.0
	for b: Button in [_start_btn, _dev_btn, _settings_btn, _quit_btn]:
		_rest[b] = b.position.x
		b.mouse_entered.connect(_hover.bind(b, true))
		b.mouse_exited.connect(_hover.bind(b, false))
		b.focus_entered.connect(_hover.bind(b, true))
		b.focus_exited.connect(_hover.bind(b, false))
	var ver := str(ProjectSettings.get_setting("application/config/version", ""))
	_version.text = "v%s · demo 内部测试版" % (ver if ver != "" else "0.1")


func _on_open(_args: Variant) -> void:
	Controls.want_capture(false)
	_bind_backdrop()
	_start_btn.grab_focus.call_deferred()


func _on_close() -> void:
	if _backdrop != null and is_instance_valid(_backdrop) and _backdrop.shot_changed.is_connected(_on_shot):
		_backdrop.shot_changed.disconnect(_on_shot)
	_backdrop = null


func _bind_backdrop() -> void:
	var cur := get_tree().current_scene
	if cur is TitleBackdrop:
		_backdrop = cur
		if not _backdrop.shot_changed.is_connected(_on_shot):
			_backdrop.shot_changed.connect(_on_shot)
		_on_shot(_backdrop.shot)
	_clock.visible = _backdrop != null


func _on_shot(_i: int) -> void:
	if _backdrop == null or not is_instance_valid(_backdrop):
		return
	var info: Dictionary = _backdrop.shot_info()
	_clock_time.text = str(info.get("clock", "17:05"))
	_clock_caption.text = str(info.get("caption", ""))
	# 换牌子时弹一下
	_clock.pivot_offset = _clock.size * 0.5
	_clock.scale = Vector2(0.86, 0.86)
	create_tween().tween_property(_clock, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if not is_open:
		return
	_t += delta
	# 标题轻轻摇摆、钟点里的冒号闪烁
	_logo.rotation = deg_to_rad(-1.2 + sin(_t * TAU / 4.0) * 0.75)
	_logo.scale = Vector2.ONE * (1.0 + maxf(0.0, sin(_t * TAU / 4.0)) * 0.012)
	var txt := _clock_time.text
	if txt.length() == 5:
		var colon := ":" if fmod(_t, 1.6) < 0.8 else " "
		_clock_time.text = txt.substr(0, 2) + colon + txt.substr(3)


func _hover(b: Button, on: bool) -> void:
	if not _rest.has(b):
		return
	var tw := b.create_tween().set_parallel(true)
	tw.tween_property(b, "position:x", _rest[b] + (HOVER_SHIFT if on else 0.0), 0.12).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(b, "rotation", deg_to_rad(-1.0) if on else 0.0, 0.12)
