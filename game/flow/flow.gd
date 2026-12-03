extends Node
## 业务流程入口（autoload "Flow"，FW-02）：App 在服务全部就绪后调用 boot()（工具 / 测试脚本不调用）。
##
## 启动参数（`--` 之后）：
##   --host                     直接建房，玩家 2 加入后自动开始
##   --join[=地址]              直接加入（默认 127.0.0.1）
##   --port=7777                端口
##   --level=场景地址           开始后进入的场景（--host / --join 默认联机沙盒；标题界面"开始游戏"默认 demo 关卡）
##   --exit-after=秒            到时自动退出（冒烟测试用）
## 不带参数时进标题界面：动态背景（scenes/menu/title_backdrop）+ 标题菜单（ui/panels/menu/title_menu）。
## 本机双开见 tools/dual.sh。

const SERVICE_DEPS: Array[StringName] = [&"SceneFlow", &"Net", &"UI", &"Controls"]
const TitleMenu = preload("res://ui/panels/menu/title_menu.gd")
const LobbyPanel = preload("res://ui/panels/menu/lobby_panel.gd")
const TITLE_SCENE := "scenes/menu/title_backdrop"
const DEFAULT_LEVEL := "scenes/dev/net_sandbox"
const DEMO_LEVEL := "scenes/levels/demo/demo_level"
## 测试入口里单人进入时可以带的选项（和启动参数同名）
const SOLO_OPTIONS := ["no-npc", "debug-draw", "clock", "phase"]

## 正在从菜单进入关卡（关掉大厅界面时不要离开房间）
var entering_game := false
## 当前是从测试入口打开的预览场景（Esc 回标题界面）
var in_preview := false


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


## --host / --join 直连时进的场景
func level_address() -> String:
	return DebugArgs.get_str("level", DEFAULT_LEVEL)


## 标题界面"开始游戏"进的场景
func menu_level() -> String:
	return DebugArgs.get_str("level", DEMO_LEVEL)


## 回到标题界面（动态背景没在跑就先切过去）
func open_menu() -> void:
	in_preview = false
	UI.close_layer(UILayer.NORMAL)
	Controls.want_capture(false)
	Controls.unblock(&"menu")
	if SceneFlow.current_address != TITLE_SCENE:
		if not await SceneFlow.change_to(TITLE_SCENE, {"title": "王子历险记"}):
			Log.warn("Flow", "标题背景加载失败，只显示菜单")
	UI.open(TitleMenu)


## 单人进入某个关卡（测试入口用）；opts 的键是启动参数名，如 {"no-npc": true, "clock": "22:00"}
func enter_solo(address: String, opts: Dictionary = {}) -> bool:
	for k in SOLO_OPTIONS:
		DebugArgs.set_value(k, opts.get(k))
	DebugDraw.set_shown(opts.has("debug-draw"))
	UI.close_layer(UILayer.NORMAL)
	if not await SceneFlow.change_to(address, {"title": "进入游戏"}):
		UI.toast("进入失败：%s" % address)
		open_menu()
		return false
	return true


## 打开一个只用来看的场景（教室套件、外景预览）；Esc 回标题界面
func enter_preview(address: String) -> bool:
	UI.close_layer(UILayer.NORMAL)
	if not await SceneFlow.change_to(address, {"title": "打开预览"}):
		UI.toast("打开失败：%s" % address)
		open_menu()
		return false
	in_preview = true
	UI.toast("按 Esc 回标题界面")
	return true


func _unhandled_input(event: InputEvent) -> void:
	if in_preview and event.is_action_pressed(&"menu"):
		get_viewport().set_input_as_handled()
		open_menu()


func _on_scene_requested(address: String) -> void:
	in_preview = false
	entering_game = true
	UI.close_layer(UILayer.NORMAL)
	entering_game = false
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
