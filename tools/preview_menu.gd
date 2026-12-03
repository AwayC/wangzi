extends SceneTree
## 标题界面和菜单的评审截图（动态背景 + 面板，和游戏里一样走 Flow.open_menu）。需要图形环境，不能加 --headless。
## 用法: $G --path . --resolution 1600x900 --script res://tools/preview_menu.gd -- --out=/绝对路径/目录 [--shots=title,lobby,...] [--bg=playground|astronomy]
##   可拍：title 标题界面、lobby 开始游戏、settings 设置·画面、audio 设置·声音、controls 设置·操作、dev 测试
## 每张存成 <目录>/menu_<名字>.png。

const ALL := ["title", "lobby", "settings", "audio", "controls", "dev"]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := DebugArgs.parse(OS.get_cmdline_user_args())
	if not args.has("out"):
		push_error("用法: -- --out=<目录> [--shots=title,lobby,settings,audio,controls,dev] [--bg=playground]")
		quit(2)
		return
	var out: String = args["out"]
	DirAccess.make_dir_recursive_absolute(out)
	var shots: PackedStringArray = String(args.get("shots", ",".join(ALL))).split(",")
	await root.get_node("App").wait_ready()
	var flow := root.get_node("Flow")
	var ui := root.get_node("UI")
	await flow.open_menu()
	var bd = current_scene
	if bd != null and bd.has_method("show_shot"):
		bd.cycle = false
		var i: int = bd.shot_index(StringName(args.get("bg", "playground")))
		bd.show_shot(maxi(i, 0))
	await _frames(90)  # 等自动曝光稳定
	for name in shots:
		var panel = null
		match name:
			"title":
				pass
			"lobby":
				panel = ui.open(load("res://ui/panels/menu/lobby_panel.gd"), {"level": "scenes/levels/demo/demo_level"})
			"settings", "audio", "controls":
				panel = ui.open(load("res://ui/panels/menu/settings_panel.gd"))
				panel.show_page(["settings", "audio", "controls"].find(name))
			"dev":
				panel = ui.open(load("res://ui/panels/menu/dev_panel.gd"))
			_:
				push_error("没有 %s" % name)
				continue
		await create_timer(0.8).timeout  # 等面板淡入动画放完
		await _frames(5)
		await RenderingServer.frame_post_draw
		var path := out.path_join("menu_%s.png" % name)
		var err := root.get_texture().get_image().save_png(path)
		print("RESULT ", "OK " if err == OK else "ERR ", path)
		if panel != null:
			panel.close()
			await create_timer(0.3).timeout
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
