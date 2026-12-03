extends TestCase
## 标题界面和菜单：标题按钮打开各界面；设置界面改值 → 应用 → 生效存盘、有改动时返回要按两次、改键；
## 测试入口的开局选项；开始游戏界面建房 / 关掉时离开房间。存盘用临时文件。

const TitleMenu = preload("res://ui/panels/menu/title_menu.gd")
const SettingsPanel = preload("res://ui/panels/menu/settings_panel.gd")
const DevPanel = preload("res://ui/panels/menu/dev_panel.gd")
const LobbyPanel = preload("res://ui/panels/menu/lobby_panel.gd")
const TMP := "user://test_menu_settings.cfg"

var _path := ""
var _current: GameSettings


func before_each() -> void:
	await App.wait_ready()
	_path = Settings.path
	_current = Settings.current
	Settings.path = TMP


func after_each() -> void:
	UI.close_all()
	Net.leave()
	await tree.create_timer(0.3).timeout
	Settings.path = _path
	Settings.current = _current
	Settings.apply(_current)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	DebugArgs.override(DebugArgs.parse(OS.get_cmdline_user_args()))


func test_title_buttons_open_panels() -> void:
	var t = UI.open(TitleMenu)
	check(t != null and t.is_open, "标题界面打开")
	check(not t.get_node("%Clock").visible, "没有动态背景时不显示钟点牌")
	eq(t.get_node("%DevBtn").visible, OS.is_debug_build(), "测试按钮只在调试版本显示")
	(t.get_node("%SettingsBtn") as Button).pressed.emit()
	check(UI.is_open(SettingsPanel), "点设置打开设置界面")
	check(not t.visible, "设置界面盖住标题界面")
	UI.back()
	await tree.create_timer(0.3).timeout
	check(not UI.is_open(SettingsPanel) and t.visible, "返回后回到标题界面")
	(t.get_node("%DevBtn") as Button).pressed.emit()
	check(UI.is_open(DevPanel), "点测试打开测试入口")
	UI.back()
	(t.get_node("%StartBtn") as Button).pressed.emit()
	check(UI.is_open(LobbyPanel), "点开始游戏打开联机界面")
	eq(UI.get_panel(LobbyPanel).level_address, Flow.menu_level(), "开始后进 demo 关卡（或 --level）")


func test_settings_panel_apply_and_back() -> void:
	var p = UI.open(SettingsPanel)
	check(p.edit.equals(Settings.current), "打开时副本等于当前设置")
	eq(p.get_node("%KeyGrid").get_child_count(), InputBindings.REBINDABLE.size(), "每个可改键的动作一行")
	var music: CandySlider = p._rows["audio/music"]["slider"]
	music.value = 0.3
	check(p.is_dirty(), "拖滑条后有未应用的改动")
	check(p.get_node("%DirtyLabel").visible, "显示「有改动还没应用」")
	near(float(Settings.current.get_value("audio/music")), 0.7, 0.001, "没按应用之前不生效")
	# 选低画质：阴影 / 抗锯齿 / 渲染精度一起变
	p._on_pick("display/quality", 0)
	eq(p.edit.get_value("display/shadows"), 0, "选低画质后阴影变低")
	(p.get_node("%ApplyBtn") as Button).pressed.emit()
	near(float(Settings.current.get_value("audio/music")), 0.3, 0.001, "应用后生效")
	near(Audio.get_bus_volume(&"Music"), 0.3, 0.01, "音乐总线跟着变")
	check(FileAccess.file_exists(TMP), "应用时存盘")
	check(not p.is_dirty() and p.get_node("%SavedChip").visible, "应用后没有改动、显示已保存")
	# 有改动时返回：第一次只提示，第二次才关
	p._on_pick("display/window_mode", 1)
	(p.get_node("%BackBtn") as Button).pressed.emit()
	check(p.is_open, "有改动时第一次返回不关")
	(p.get_node("%BackBtn") as Button).pressed.emit()
	check(not p.is_open, "再按一次放弃改动并关闭")
	eq(Settings.current.get_value("display/window_mode"), 0, "放弃的改动没生效")


func test_settings_panel_rebind() -> void:
	var p = UI.open(SettingsPanel)
	var cap: Button = p._keycaps[&"jump"]
	eq(cap.text, "空格", "跳跃键帽显示空格")
	cap.pressed.emit()
	eq(p._listening, &"jump", "点键帽后等新按键")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	ev.pressed = true
	p._input(ev)
	eq(p._listening, &"", "按键后不再等")
	eq(p.edit.binding(&"jump"), {"key": KEY_J}, "跳跃改成 J")
	eq(cap.text, "J", "键帽显示新键")
	# 换成已占用的键：互换
	p._keycaps[&"interact"].pressed.emit()
	var ev2 := InputEventKey.new()
	ev2.physical_keycode = KEY_J
	ev2.pressed = true
	p._input(ev2)
	eq(p.edit.binding(&"interact"), {"key": KEY_J}, "交互改成 J")
	eq(p.edit.binding(&"jump"), {"key": KEY_E}, "跳跃换成交互原来的 E")
	# Esc 取消
	p._keycaps[&"crouch"].pressed.emit()
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	p._input(esc)
	eq(p.edit.binding(&"crouch"), {"key": KEY_C}, "Esc 取消改键")
	(p.get_node("%ResetBtn") as Button).pressed.emit()
	check(p.edit.bindings.is_empty(), "恢复默认清掉改键")


func test_dev_panel_options() -> void:
	DebugArgs.override({})
	var p = UI.open(DevPanel)
	eq(p.get_node("%Entries").get_child_count(), DevPanel.ENTRIES.size(), "每个入口一张卡片")
	eq(p.options(), {}, "默认没有开局选项")
	(p.get_node("%NoNpc") as CandySwitch).button_pressed = true
	p._clock_btns["22:00"].pressed.emit()
	p._phase_btns["night"].pressed.emit()
	eq(p.options(), {"no-npc": true, "clock": "22:00", "phase": "night"}, "开局选项")
	eq(p.get_node("%ArgsLine").text, "等同启动参数：--no-npc --clock=22:00 --phase=night", "显示等同的启动参数")
	for e in DevPanel.ENTRIES:
		check(Assets.has(e["address"]), "入口场景存在：%s" % e["address"])
	DebugArgs.set_value("clock", "22:00")
	eq(DebugArgs.get_str("clock"), "22:00", "DebugArgs.set_value 写入")
	DebugArgs.set_value("clock", null)
	check(not DebugArgs.has("clock"), "传 null 删掉")


func test_lobby_host_and_leave() -> void:
	var p = UI.open(LobbyPanel, {"level": "scenes/dev/net_sandbox"})
	check(p.get_node("%StartBtn").disabled, "没建房时开始按钮不可用")
	(p.get_node("%HostBtn") as Button).pressed.emit()
	check(Net.is_host(), "点建房后成为房主")
	check(p.get_node("%HostBtn").disabled and p.get_node("%JoinBtn").disabled, "建房后两个按钮都不可用")
	check(p.get_node("%StartBtn").disabled, "只有一个人时还不能开始")
	check(p.get_node("%LeaveBtn").visible, "显示离开房间")
	p.close()
	check(not Net.is_online(), "关掉联机界面时离开房间")
