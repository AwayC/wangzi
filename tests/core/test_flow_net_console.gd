extends TestCase
## 场景流程（FW-01）、联机服务的离线行为、调试控制台（FW-16）。联机本身由 tools/net_smoke.sh 测。


func before_each() -> void:
	await App.wait_ready()


func after_each() -> void:
	SceneFlow.clear_current()
	GameClock.reset()
	GameClock.time_scale = 1.0
	GameClock.paused = false
	Console.set_open(false)


func _packed(root_name: String) -> PackedScene:
	var n := Node3D.new()
	n.name = root_name
	var ps := PackedScene.new()
	ps.pack(n)
	n.free()
	return ps


func test_scene_flow_switch() -> void:
	var changed: Array = []
	var cb := func(a): changed.append(a)
	Events.scene_changed.connect(cb)
	var ok := await SceneFlow.change_to_packed(_packed("Level"), {"loading": false})
	check(ok, "切换成功")
	var first := tree.current_scene
	check(first != null and first.name == "Level", "新场景设为 current_scene")
	ok = await SceneFlow.change_to_packed(_packed("Level"), {"loading": false})
	var second := tree.current_scene
	check(ok and second != first, "再切一次换成新的实例")
	eq(String(second.name), "Level", "旧场景先移出，同名新场景不会被改名（联机节点路径要一致）")
	check(first.is_queued_for_deletion() or not is_instance_valid(first), "旧场景被释放")
	eq(changed.size(), 2, "每次切换发 scene_changed")
	Events.scene_changed.disconnect(cb)


func test_scene_flow_failure_keeps_old() -> void:
	await SceneFlow.change_to_packed(_packed("Keep"), {"loading": false})
	var keep := tree.current_scene
	var ok := await SceneFlow.change_to("scenes/does_not_exist", {"loading": false})
	check(not ok, "地址不存在时返回 false")
	check(tree.current_scene == keep, "失败时保留旧场景")
	check(not SceneFlow.busy, "失败后可以再次切换")


func test_net_offline() -> void:
	Net.leave()
	check(not Net.is_online() and not Net.is_host(), "没建房时离线")
	eq(Net.local_role(), Net.Role.NONE, "离线时没有角色")
	eq(Net.role_name(Net.Role.PRINCE), "王子", "玩家 1 是王子")
	eq(Net.role_name(Net.Role.XIAOCHILAO), "小赤佬", "玩家 2 是小赤佬")
	Net.report_scene_ready("x")  # 离线时不报错


func test_console_commands() -> void:
	eq(Console.execute("scale 8"), "时间倍率 = 8.00", "scale 命令")
	eq(GameClock.time_scale, 8.0, "scale 生效")
	Console.execute("pause")
	check(GameClock.paused, "pause 停表")
	GameClock.reset()
	Console.execute("skip 30")
	near(GameClock.elapsed, 30.0, 0.001, "skip 停表时也能快进")
	check(Console.execute("nope").contains("没有命令"), "未知命令提示")
	Console.register("echo", func(a): return " ".join(a), "echo <文字>")
	eq(Console.execute("echo 你好 世界"), "你好 世界", "注册的命令收到参数")
	check(Console.execute("help").contains("echo <文字>"), "help 列出注册的命令")
	Console.unregister("echo")
	Console.set_open(true)
	check(Controls.is_blocked(), "打开控制台时屏蔽玩家输入")
	Console.set_open(false)
	check(not Controls.is_blocked(), "关闭后恢复")
