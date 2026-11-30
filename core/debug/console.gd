extends Node
## 调试控制台（autoload "Console"，FW-16）：按 `（动作 debug_console）打开，输入命令回车执行。
##
##   Console.register("sus", func(args): ..., "sus <玩家> <值>  设置可疑值")
##   Console.execute("scale 10")      代码里直接执行（测试用），返回输出文字
##
## 内置命令：help、clock、scale、pause、resume、skip、draw、net、clear、quit。
## 跳钟点、改可疑值、传送、开关监控 / AI 等命令由对应系统自己注册（TL-01、SV-01、PL-01、SV-03 …）。
## 联机：命令只在本机执行；改世界状态的命令要由注册方转给房主处理。
## 发行版（非 debug 构建）里不可用。

const SERVICE_DEPS: Array[StringName] = [&"Controls", &"GameClock", &"DebugDraw", &"Net"]
const MAX_LINES := 14

var enabled := OS.is_debug_build()
var is_open := false

var _commands := {}  # name -> {"cb": Callable, "help": String}
var _lines: PackedStringArray = []
var _history: PackedStringArray = []
var _history_pos := 0
var _root: Control
var _output: Label
var _line_edit: LineEdit


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_builtins()
	_build_ui()


func register(cmd: String, cb: Callable, help := "") -> void:
	_commands[cmd] = {"cb": cb, "help": help if help != "" else cmd}


func unregister(cmd: String) -> void:
	_commands.erase(cmd)


func has_command(cmd: String) -> bool:
	return _commands.has(cmd)


## 执行一行命令，返回输出（同时写进控制台）。回调接收参数数组，返回要显示的文字（可为空）。
func execute(line: String) -> String:
	var parts := line.strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	var cmd := parts[0]
	var args := parts.slice(1)
	var out := ""
	if not _commands.has(cmd):
		out = "没有命令 %s（输入 help 查看全部）" % cmd
	else:
		var r = (_commands[cmd]["cb"] as Callable).call(args)
		out = "" if r == null else str(r)
	_print("> " + line)
	if out != "":
		_print(out)
	return out


func toggle() -> void:
	set_open(not is_open)


func set_open(on: bool) -> void:
	if not enabled or on == is_open:
		return
	is_open = on
	_root.visible = on
	if on:
		Controls.block(&"console")
		_line_edit.grab_focus.call_deferred()
	else:
		Controls.unblock(&"console")
		_line_edit.release_focus()


func output_lines() -> PackedStringArray:
	return _lines.duplicate()


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event.is_action_pressed(&"debug_console"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).keycode
		if k == KEY_UP or k == KEY_DOWN:
			_browse_history(-1 if k == KEY_UP else 1)
			get_viewport().set_input_as_handled()


func _on_submit(text: String) -> void:
	_line_edit.clear()
	if text.strip_edges() == "":
		return
	_history.append(text)
	_history_pos = _history.size()
	execute(text)


func _browse_history(step: int) -> void:
	if _history.is_empty():
		return
	_history_pos = clampi(_history_pos + step, 0, _history.size())
	_line_edit.text = _history[_history_pos] if _history_pos < _history.size() else ""
	_line_edit.caret_column = _line_edit.text.length()


func _print(s: String) -> void:
	for l in s.split("\n"):
		_lines.append(l)
	while _lines.size() > 200:
		_lines.remove_at(0)
	if _output != null:
		_output.text = "\n".join(_lines.slice(maxi(0, _lines.size() - MAX_LINES)))


func _register_builtins() -> void:
	register("help", _cmd_help, "help  列出全部命令")
	register("clock", _cmd_clock, "clock  查看游戏时间")
	register("scale", _cmd_scale, "scale <倍率>  设置时间倍率")
	register("pause", _cmd_pause, "pause  停表（只停游戏时间，不停世界）")
	register("resume", _cmd_resume, "resume  继续走时")
	register("skip", _cmd_skip, "skip <秒>  快进游戏时间（触发途中的计时器）")
	register("draw", _cmd_draw, "draw  开关调试绘制")
	register("net", _cmd_net, "net  查看联机状态")
	register("clear", _cmd_clear, "clear  清屏")
	register("quit", _cmd_quit, "quit  退出游戏")


func _cmd_help(_a: PackedStringArray) -> String:
	var names := _commands.keys()
	names.sort()
	var out := PackedStringArray()
	for n in names:
		out.append(_commands[n]["help"])
	return "\n".join(out)


func _cmd_clock(_a: PackedStringArray) -> String:
	return "游戏时间 %.1f 秒，倍率 %.2f%s" % [GameClock.elapsed, GameClock.time_scale, "，已停表" if GameClock.paused else ""]


func _cmd_scale(a: PackedStringArray) -> String:
	if a.is_empty() or not a[0].is_valid_float():
		return "用法：scale <倍率>"
	GameClock.time_scale = maxf(float(a[0]), 0.0)
	return "时间倍率 = %.2f" % GameClock.time_scale


func _cmd_pause(_a: PackedStringArray) -> String:
	GameClock.paused = true
	return "已停表"


func _cmd_resume(_a: PackedStringArray) -> String:
	GameClock.paused = false
	return "继续走时"


func _cmd_skip(a: PackedStringArray) -> String:
	if a.is_empty() or not a[0].is_valid_float():
		return "用法：skip <秒>"
	GameClock.step(float(a[0]))
	return "快进 %s 秒，现在 %.1f" % [a[0], GameClock.elapsed]


func _cmd_draw(_a: PackedStringArray) -> String:
	DebugDraw.set_shown(not DebugDraw.shown)
	return "调试绘制：%s" % ("开" if DebugDraw.shown else "关")


func _cmd_net(_a: PackedStringArray) -> String:
	if not Net.is_online():
		return "未联机"
	var ps := PackedStringArray()
	for id in Net.players:
		ps.append("%d=%s" % [id, Net.role_name(Net.players[id])])
	return "%s，本机 %d（%s），玩家：%s" % ["房主" if Net.is_host() else "客户端", Net.local_id(),
		Net.role_name(Net.local_role()), ", ".join(ps)]


func _cmd_clear(_a: PackedStringArray) -> String:
	_lines.clear()
	_print("")
	return ""


func _cmd_quit(_a: PackedStringArray) -> String:
	get_tree().quit()
	return ""


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 110
	add_child(layer)
	_root = PanelContainer.new()
	_root.anchor_right = 1.0
	_root.offset_bottom = 420
	_root.visible = false
	layer.add_child(_root)
	var vbox := VBoxContainer.new()
	_root.add_child(vbox)
	_output = Label.new()
	_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	vbox.add_child(_output)
	_line_edit = LineEdit.new()
	_line_edit.placeholder_text = "输入命令，help 查看全部"
	_line_edit.text_submitted.connect(_on_submit)
	vbox.add_child(_line_edit)
