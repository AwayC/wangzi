extends Node
## 业务流程入口（autoload "Flow"，FW-02）：App 在服务全部就绪后调用 boot()（工具 / 测试脚本不调用）。
##
## 启动参数（`--` 之后）：
##   --host                     直接建房，玩家 2 加入后自动开始
##   --join[=地址]              直接加入（默认 127.0.0.1）
##   --port=7777                端口
##   --level=scenes/dev/net_sandbox   开始后进入的场景（默认联机沙盒）
##   --exit-after=秒            到时自动退出（冒烟测试用）
## 不带参数时打开主菜单。本机双开见 tools/dual.sh。

const SERVICE_DEPS: Array[StringName] = [&"SceneFlow", &"Net", &"UI", &"Controls"]
const MainMenu = preload("res://ui/panels/menu/main_menu.gd")
const DEFAULT_LEVEL := "scenes/dev/net_sandbox"


func setup() -> void:
	Net.scene_requested.connect(_on_scene_requested)
	Net.session_ended.connect(_on_session_ended)
	Net.join_failed.connect(func(): UI.toast("连接失败"))


func boot() -> void:
	var exit_after := DebugArgs.get_float("exit-after", 0.0)
	if exit_after > 0.0:
		get_tree().create_timer(exit_after).timeout.connect(get_tree().quit)
	var port := DebugArgs.get_int("port", Net.DEFAULT_PORT)
	if DebugArgs.has("host"):
		Net.room_full.connect(func(): Net.start_scene(level_address()), CONNECT_ONE_SHOT)
		if Net.host(port) != OK:
			get_tree().quit(1)
	elif DebugArgs.has("join"):
		var addr := DebugArgs.get_str("join", "127.0.0.1")
		if Net.join(addr, port) != OK:
			get_tree().quit(1)
	else:
		open_menu()


func level_address() -> String:
	return DebugArgs.get_str("level", DEFAULT_LEVEL)


func open_menu() -> void:
	UI.open(MainMenu, {"level": level_address()})


func _on_scene_requested(address: String) -> void:
	UI.close_type(MainMenu)
	var current := get_tree().current_scene
	if DebugArgs.has("direct-level") and current is GameLevel and current.address() == address:
		return
	if not await SceneFlow.change_to(address, {"title": "进入游戏"}):
		Net.leave()
		open_menu()


func _on_session_ended(reason: String) -> void:
	SceneFlow.clear_current()
	Controls.want_capture(false)
	open_menu()
	UI.toast(reason)
