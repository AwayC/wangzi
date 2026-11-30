extends UIPanel
## 主菜单（临时版，正式界面见任务 UI-01 / UI-02）：本机建房、按地址加入、两人到齐后开始。

const PANEL := {"address": "ui/menu/main_menu", "layer": UILayer.NORMAL, "cache": true}

@onready var _status: Label = %Status
@onready var _address: LineEdit = %Address
@onready var _host_btn: Button = %HostBtn
@onready var _join_btn: Button = %JoinBtn
@onready var _start_btn: Button = %StartBtn
@onready var _leave_btn: Button = %LeaveBtn
@onready var _quit_btn: Button = %QuitBtn

## 开始后要进入的场景（Flow 打开菜单时传入）
var level_address := ""


func _on_create() -> void:
	_host_btn.pressed.connect(func(): Net.host(Net.DEFAULT_PORT); _refresh())
	_join_btn.pressed.connect(func():
		Net.join(_address.text.strip_edges(), Net.DEFAULT_PORT)
		_status.text = "正在连接 %s……" % _address.text)
	_start_btn.pressed.connect(func(): Net.start_scene(level_address))
	_leave_btn.pressed.connect(func(): Net.leave(); _refresh())
	_quit_btn.pressed.connect(func(): get_tree().quit())


func _on_open(args: Variant) -> void:
	var a: Dictionary = args if args is Dictionary else {}
	level_address = a.get("level", level_address)
	for s in [Net.hosted, Net.joined, Net.join_failed, Net.peer_joined, Net.peer_left, Net.session_ended]:
		s.connect(_on_net_changed)
	_refresh()


func _on_close() -> void:
	for s in [Net.hosted, Net.joined, Net.join_failed, Net.peer_joined, Net.peer_left, Net.session_ended]:
		if s.is_connected(_on_net_changed):
			s.disconnect(_on_net_changed)


func _on_net_changed(_a = null, _b = null) -> void:
	_refresh()


func _refresh() -> void:
	var online := Net.is_online()
	_host_btn.disabled = online
	_join_btn.disabled = online
	_address.editable = not online
	_leave_btn.visible = online
	_start_btn.visible = Net.is_host()
	_start_btn.disabled = not Net.is_full()
	if not online:
		_status.text = "两人联机：一台建房（王子），另一台填地址加入（小赤佬）"
	elif Net.is_host():
		_status.text = "已建房（端口 %d），你是王子。%s" % [Net.port, "玩家 2 已加入，可以开始" if Net.is_full() else "等待玩家 2 加入……"]
	else:
		_status.text = "已加入房间，你是%s。等待房主开始……" % Net.role_name(Net.local_role())
