class_name InputBindings
extends RefCounted
## 默认输入动作表 + 注册工具。Controls 启动时调用 register_defaults()。
## project.godot 里已经定义的同名动作不会被覆盖；改键（FW-06）以后在这之上叠加。
##
## 表项格式：动作名 → [事件描述, ...]
##   {"key": KEY_W}                      物理键位
##   {"mouse": MOUSE_BUTTON_LEFT}        鼠标键
##   {"joy_button": JOY_BUTTON_A}        手柄键
##   {"joy_axis": JOY_AXIS_LEFT_Y, "dir": -1.0}   手柄轴（dir 为方向）
## 只放 demo 已确定会用到的动作；蹲 / 跳是否保留随待定设计 DS-06 定（PlayerTuning 里可关）。

const DEADZONE := 0.25

const DEFAULTS := {
	&"move_forward": [{"key": KEY_W}, {"joy_axis": JOY_AXIS_LEFT_Y, "dir": -1.0}],
	&"move_back": [{"key": KEY_S}, {"joy_axis": JOY_AXIS_LEFT_Y, "dir": 1.0}],
	&"move_left": [{"key": KEY_A}, {"joy_axis": JOY_AXIS_LEFT_X, "dir": -1.0}],
	&"move_right": [{"key": KEY_D}, {"joy_axis": JOY_AXIS_LEFT_X, "dir": 1.0}],
	&"look_left": [{"joy_axis": JOY_AXIS_RIGHT_X, "dir": -1.0}],
	&"look_right": [{"joy_axis": JOY_AXIS_RIGHT_X, "dir": 1.0}],
	&"look_up": [{"joy_axis": JOY_AXIS_RIGHT_Y, "dir": -1.0}],
	&"look_down": [{"joy_axis": JOY_AXIS_RIGHT_Y, "dir": 1.0}],
	&"sprint": [{"key": KEY_SHIFT}, {"joy_button": JOY_BUTTON_LEFT_STICK}],
	&"crouch": [{"key": KEY_C}, {"key": KEY_CTRL}, {"joy_button": JOY_BUTTON_B}],
	&"jump": [{"key": KEY_SPACE}, {"joy_button": JOY_BUTTON_Y}],
	&"toggle_view": [{"key": KEY_V}, {"joy_button": JOY_BUTTON_BACK}],
	&"emote_wave": [{"key": KEY_G}, {"joy_button": JOY_BUTTON_DPAD_UP}],
	&"interact": [{"key": KEY_E}, {"mouse": MOUSE_BUTTON_LEFT}, {"joy_button": JOY_BUTTON_A}],
	&"menu": [{"key": KEY_ESCAPE}, {"joy_button": JOY_BUTTON_START}],
	&"debug_console": [{"key": KEY_QUOTELEFT}],
	&"debug_draw": [{"key": KEY_F3}],
}


static func register_defaults() -> void:
	for action in DEFAULTS:
		if not InputMap.has_action(action):
			register(action, DEFAULTS[action])


## 注册（或追加）一个动作。
static func register(action: StringName, events: Array, deadzone := DEADZONE) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)
	for desc in events:
		var ev := make_event(desc)
		if ev != null:
			InputMap.action_add_event(action, ev)


static func make_event(desc: Dictionary) -> InputEvent:
	if desc.has("key"):
		var k := InputEventKey.new()
		k.physical_keycode = desc["key"]
		return k
	if desc.has("mouse"):
		var m := InputEventMouseButton.new()
		m.button_index = desc["mouse"]
		return m
	if desc.has("joy_button"):
		var b := InputEventJoypadButton.new()
		b.button_index = desc["joy_button"]
		return b
	if desc.has("joy_axis"):
		var a := InputEventJoypadMotion.new()
		a.axis = desc["joy_axis"]
		a.axis_value = desc.get("dir", 1.0)
		return a
	push_error("InputBindings: 无法识别的事件描述 %s" % [desc])
	return null
