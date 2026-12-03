class_name InputBindings
extends RefCounted
## 默认输入动作表 + 注册工具。Controls 启动时调用 register_defaults()。
## project.godot 里已经定义的同名动作不会被覆盖。改键（设置界面）只换 REBINDABLE 里动作的第一个键盘 / 鼠标键，
## 手柄键不动；改过的按键由 Settings 服务存到 user://settings.cfg、启动时用 apply_primary 套上。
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

## 设置界面里能改键的动作和显示名（按这个顺序列出）
const REBINDABLE := [
	[&"move_forward", "前进"],
	[&"move_back", "后退"],
	[&"move_left", "向左"],
	[&"move_right", "向右"],
	[&"sprint", "奔跑"],
	[&"crouch", "蹲下"],
	[&"jump", "跳跃"],
	[&"interact", "交互"],
	[&"toggle_view", "切换视角"],
	[&"emote_wave", "挥手"],
]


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


static func rebindable_actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for r in REBINDABLE:
		out.append(r[0])
	return out


static func is_rebindable(action: StringName) -> bool:
	return rebindable_actions().has(action)


static func action_label(action: StringName) -> String:
	for r in REBINDABLE:
		if r[0] == action:
			return r[1]
	return String(action)


## 默认表里第一个键盘 / 鼠标键（改键替换的就是它）
static func default_primary(action: StringName) -> Dictionary:
	for desc: Dictionary in DEFAULTS.get(action, []):
		if desc.has("key") or desc.has("mouse"):
			return desc
	return {}


static func same_desc(a: Dictionary, b: Dictionary) -> bool:
	if a.has("key") and b.has("key"):
		return int(a["key"]) == int(b["key"])
	if a.has("mouse") and b.has("mouse"):
		return int(a["mouse"]) == int(b["mouse"])
	return a.is_empty() and b.is_empty()


## 把可改键动作恢复成默认表，再把 overrides（动作 → 事件描述）里的换成新的主按键。
## 其余事件（手柄、第二个键如 Ctrl 蹲）保留。
static func apply_primary(overrides: Dictionary) -> void:
	for action in rebindable_actions():
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		var events: Array = DEFAULTS.get(action, []).duplicate()
		if overrides.has(action):
			var def := default_primary(action)
			var i := events.find(def)
			if i >= 0:
				events[i] = overrides[action]
			else:
				events.push_front(overrides[action])
		register(action, events)


## 事件描述 / 输入事件 → 显示文字（键帽上的字）
static func desc_text(desc: Dictionary) -> String:
	if desc.has("key"):
		var code: int = desc["key"]
		match code:
			KEY_SPACE: return "空格"
			KEY_SHIFT: return "Shift"
			KEY_CTRL: return "Ctrl"
			KEY_ALT: return "Alt"
			KEY_TAB: return "Tab"
			KEY_ENTER: return "回车"
			KEY_BACKSPACE: return "退格"
			KEY_CAPSLOCK: return "大写"
			KEY_UP: return "↑"
			KEY_DOWN: return "↓"
			KEY_LEFT: return "←"
			KEY_RIGHT: return "→"
		return OS.get_keycode_string(code)
	if desc.has("mouse"):
		match int(desc["mouse"]):
			MOUSE_BUTTON_LEFT: return "鼠标左键"
			MOUSE_BUTTON_RIGHT: return "鼠标右键"
			MOUSE_BUTTON_MIDDLE: return "鼠标中键"
			MOUSE_BUTTON_XBUTTON1: return "鼠标侧键1"
			MOUSE_BUTTON_XBUTTON2: return "鼠标侧键2"
		return "鼠标%d" % int(desc["mouse"])
	return "—"


## 输入事件 → 事件描述（改键时捕获按键用；不支持的返回空字典）
static func event_desc(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return {"key": int(code)} if code != KEY_NONE else {}
	if ev is InputEventMouseButton:
		var b := (ev as InputEventMouseButton).button_index
		if b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return {}
		return {"mouse": int(b)}
	return {}


## 动作当前的主按键文字（交互提示的键帽等用）
static func primary_text(action: StringName) -> String:
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			var d := event_desc(ev)
			if not d.is_empty():
				return desc_text(d)
	return desc_text(default_primary(action))
