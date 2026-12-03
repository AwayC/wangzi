extends UIPanel
## 开始游戏：两人联机房间。左卡片建房（王子），右卡片按地址加入（小赤佬）；底栏是两个座位、状态和"开始"。
## 两人到齐后房主按"开始"，Net.start_scene 让两端一起进关卡（关卡地址由打开时的参数 level 给，默认 demo 关卡）。
## 返回 / Esc 关掉这个界面时离开房间（Flow 正在进关卡时除外）。
## 场景由 tools/build_menu_ui.gd 生成。

const PANEL := {"address": "ui/menu/lobby_panel", "layer": UILayer.NORMAL, "cache": true}

@onready var _back_btn: Button = %BackBtn
@onready var _host_btn: Button = %HostBtn
@onready var _join_btn: Button = %JoinBtn
@onready var _copy_btn: Button = %CopyBtn
@onready var _address: LineEdit = %Address
@onready var _host_address: Label = %HostAddress
@onready var _seat1: PanelContainer = %Seat1
@onready var _seat2: PanelContainer = %Seat2
@onready var _seat1_state: PanelContainer = %Seat1State
@onready var _seat2_state: PanelContainer = %Seat2State
@onready var _status: Label = %Status
@onready var _leave_btn: Button = %LeaveBtn
@onready var _start_btn: Button = %StartBtn

## 开始后进入的场景地址
var level_address := ""
var _connecting := false
var _t := 0.0


func _on_create() -> void:
	_back_btn.pressed.connect(close)
	_host_btn.pressed.connect(_host)
	_join_btn.pressed.connect(_join)
	_address.text_submitted.connect(func(_s): _join())
	_copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(_lan_address())
		UI.toast("地址已复制：%s" % _lan_address()))
	_leave_btn.pressed.connect(func(): Net.leave(); _connecting = false; _refresh())
	_start_btn.pressed.connect(func():
		if Net.is_host() and Net.is_full():
			Net.start_scene(level_address))


func _on_open(args: Variant) -> void:
	var a: Dictionary = args if args is Dictionary else {}
	level_address = a.get("level", level_address if level_address != "" else "scenes/levels/demo/demo_level")
	for s in _net_signals():
		if not s.is_connected(_on_net_changed):
			s.connect(_on_net_changed)
	Net.join_failed.connect(_on_join_failed)
	_refresh()
	_host_btn.grab_focus.call_deferred()


func _on_close() -> void:
	for s in _net_signals():
		if s.is_connected(_on_net_changed):
			s.disconnect(_on_net_changed)
	if Net.join_failed.is_connected(_on_join_failed):
		Net.join_failed.disconnect(_on_join_failed)
	_connecting = false
	if Net.is_online() and not Flow.entering_game:
		Net.leave()


func _net_signals() -> Array[Signal]:
	return [Net.hosted, Net.joined, Net.peer_joined, Net.peer_left, Net.session_ended]


func _host() -> void:
	if Net.host(Net.DEFAULT_PORT) != OK:
		UI.toast("建房失败：端口 %d 被占用？" % Net.DEFAULT_PORT)
	_refresh()


func _join() -> void:
	if Net.is_online():
		return
	var addr := _address.text.strip_edges()
	if addr == "":
		addr = "127.0.0.1"
	if Net.join(addr, Net.DEFAULT_PORT) == OK:
		_connecting = true
	else:
		UI.toast("地址不对：%s" % addr)
	_refresh()


func _on_join_failed() -> void:
	_connecting = false
	_refresh()


func _on_net_changed(_a = null, _b = null) -> void:
	_connecting = false if Net.is_online() and Net.peer_count() > 0 else _connecting
	_refresh()


## 本机的局域网地址（给伙伴填）；找不到就是 127.0.0.1
static func _lan_address() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			return ip
	return "127.0.0.1"


func _refresh() -> void:
	var online := Net.is_online()
	var host := Net.is_host()
	var full := online and Net.is_full()
	_host_btn.disabled = online or _connecting
	_join_btn.disabled = online or _connecting
	_address.editable = not online and not _connecting
	_host_btn.text = "等伙伴加入……" if host and not full else ("已建房" if host else "建房")
	_join_btn.text = "连接中……" if _connecting and not online else ("已加入" if online and not host else "加入")
	_host_address.text = "%s : %d" % [_lan_address(), Net.port if host else Net.DEFAULT_PORT]
	_leave_btn.visible = online or _connecting
	_start_btn.visible = not online or host
	_start_btn.disabled = not (host and full)
	_seat(_seat1, _seat1_state, online, Candy.YELLOW, "已就位" if online else "空位")
	var p2 := full
	_seat(_seat2, _seat2_state, p2, Candy.CORAL, "已就位" if p2 else ("等待中" if host else "空位"))
	if _connecting and not online:
		_status.text = "正在连接 %s……" % _address.text.strip_edges()
	elif not online:
		_status.text = "两人联机：一台建房（王子），另一台填地址加入（小赤佬）"
	elif host:
		_status.text = "已建房，你是王子。" + ("小赤佬到了，按「开始」出发！" if full else "把上面的地址告诉伙伴，等他加入……")
	else:
		_status.text = "已加入房间，你是%s。等房主按开始……" % Net.role_name(Net.local_role())


func _seat(seat: PanelContainer, state: PanelContainer, filled: bool, color: Color, text: String) -> void:
	seat.add_theme_stylebox_override(&"panel", _seat_box(color if filled else Color(Candy.CREAM, 0.08), filled))
	var name_label: Label = seat.get_node("Row").get_child(0)
	name_label.add_theme_color_override(&"font_color", Candy.INK if filled else Candy.CREAM)
	(state.get_node("Text") as Label).text = text


func _seat_box(bg: Color, filled: bool) -> StyleBoxFlat:
	var s := Candy.box(bg, 30, 6, 0, Candy.CREAM if not filled else Candy.INK)
	s.content_margin_left = 27
	s.content_margin_right = 27
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	if not filled:
		s.border_color = Color(Candy.CREAM, 0.6)
	return s


func _process(delta: float) -> void:
	if not is_open:
		return
	_t += delta
	# 等人的座位牌一闪一闪
	var waiting := Net.is_host() and not Net.is_full()
	_seat2_state.modulate.a = (0.55 + 0.45 * absf(sin(_t * 3.0))) if waiting else 1.0
