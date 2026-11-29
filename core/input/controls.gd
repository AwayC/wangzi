extends Node
## 输入服务（autoload "Controls"）：注册默认输入动作、管鼠标捕获、屏蔽玩家输入、识别当前设备。
##
##   Controls.want_capture(true)          第一人称玩法需要捕获鼠标
##   Controls.block(&"menu") / unblock    打开菜单、电脑界面、控制台时屏蔽玩家输入并释放鼠标
##   Controls.move_vector()               移动输入（被屏蔽时为零）
##   Controls.pressed(&"interact")        动作是否按住（被屏蔽时为 false）
##   Controls.device / device_changed     当前设备（键鼠 / 手柄）
##
## 联机时世界不暂停：打开本地菜单只屏蔽本机输入（对应任务 FW-04）。

const SERVICE_DEPS: Array[StringName] = []

enum Device { KEYBOARD_MOUSE, GAMEPAD }

signal device_changed(device: Device)
signal blocked_changed(blocked: bool)

var device := Device.KEYBOARD_MOUSE
var capture_wanted := false
## 实际应用的鼠标模式（headless 下不真正设置，测试读这个）
var applied_mouse_mode := Input.MOUSE_MODE_VISIBLE

var _blocks := {}  # StringName -> true


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	InputBindings.register_defaults()


func want_capture(on: bool) -> void:
	capture_wanted = on
	_apply_mouse()


func block(reason: StringName) -> void:
	var was := is_blocked()
	_blocks[reason] = true
	if not was:
		_apply_mouse()
		blocked_changed.emit(true)


func unblock(reason: StringName) -> void:
	if not _blocks.erase(reason):
		return
	if not is_blocked():
		_apply_mouse()
		blocked_changed.emit(false)


func is_blocked() -> bool:
	return not _blocks.is_empty()


func block_reasons() -> Array:
	return _blocks.keys()


func should_capture() -> bool:
	return capture_wanted and not is_blocked()


func move_vector() -> Vector2:
	if is_blocked():
		return Vector2.ZERO
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


## 手柄右摇杆视角输入（鼠标视角由玩家控制器自己读 InputEventMouseMotion）
func look_vector() -> Vector2:
	if is_blocked():
		return Vector2.ZERO
	return Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")


func pressed(action: StringName) -> bool:
	return not is_blocked() and Input.is_action_pressed(action)


func just_pressed(action: StringName) -> bool:
	return not is_blocked() and Input.is_action_just_pressed(action)


func _apply_mouse() -> void:
	applied_mouse_mode = Input.MOUSE_MODE_CAPTURED if should_capture() else Input.MOUSE_MODE_VISIBLE
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = applied_mouse_mode


func _input(event: InputEvent) -> void:
	note_event(event)


## 根据输入事件更新当前设备（测试也可以直接调）。
func note_event(event: InputEvent) -> void:
	var d := device
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		d = Device.KEYBOARD_MOUSE
	elif event is InputEventJoypadButton:
		d = Device.GAMEPAD
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > InputBindings.DEADZONE:
		d = Device.GAMEPAD
	if d != device:
		device = d
		device_changed.emit(d)
