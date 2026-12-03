extends SceneTree
## 标题界面动态背景（TitleBackdrop）的评审截图 / 录帧。需要图形环境，不能加 --headless。
## 用法: $G --path . [--fixed-fps 15] --script res://tools/preview_title.gd -- --out=/绝对路径/out.png [参数]
##   --shot=playground|astronomy   拍哪个镜头（默认第一个），镜头不轮换
##   --t=6 或 --t=2,4,6           镜头开始后第几秒（多个时刻时文件名加 _<秒>；默认 6）
##   --anim=8                      连续播放 8 秒、逐帧存 <out>_000.png……（每秒 15 帧，要同时给 Godot 加 --fixed-fps 15）；
##                                 加 --cycle 时按正常流程轮换镜头（含转场）
##   --size=1600x900               画面尺寸
##   --cam=x,y,z --at=x,y,z        临时换机位试构图；--no-actors 不生成角色
## 注意：工具脚本在 _init 阶段不能引用会用到 autoload 的类，所以这里不写 TitleBackdrop 类型。


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := {}
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--"):
			var eq := s.find("=")
			if eq < 0:
				args[s.substr(2)] = true
			else:
				args[s.substr(2, eq - 2)] = s.substr(eq + 1)
	if not args.has("out"):
		push_error("用法: -- --out=<out.png> [--shot=id] [--t=秒,...] [--anim=秒] [--size=WxH] [--cam=x,y,z --at=x,y,z] [--no-actors]")
		quit(2)
		return
	await get_root().get_node("App").wait_ready()
	var size: PackedStringArray = String(args.get("size", "1600x900")).split("x")
	var vp := SubViewport.new()
	vp.size = Vector2i(int(size[0]), int(size[1]))
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var bd = (load("res://scenes/menu/title_backdrop.tscn") as PackedScene).instantiate()
	bd.with_actors = not args.has("no-actors")
	bd.cycle = args.has("cycle")
	vp.add_child(bd)
	if args.has("shot"):
		var i: int = bd.shot_index(StringName(args["shot"]))
		if i < 0:
			push_error("没有镜头 %s" % args["shot"])
			quit(1)
			return
		bd.show_shot(i)
	if args.has("cam") and args.has("at"):
		bd.camera.look_at_from_position(_vec(args["cam"]), _vec(args["at"]), Vector3.UP)
		bd._base = bd.camera.global_transform
	var out: String = args["out"]
	for i in 20:
		await process_frame
	if args.has("anim"):
		var frames := int(float(args["anim"]) * 15.0)
		for n in frames:
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(out.get_basename() + "_%03d.png" % n)
			await process_frame
		print("RESULT OK %d 帧" % frames)
		quit()
		return
	bd.set_process(false)  # 机位固定在基准位置，时刻由 advance 推进
	var times: PackedStringArray = String(args.get("t", "6")).split(",")
	var done := 0.0
	for ts in times:
		var t := float(ts)
		bd.advance(t - done)
		done = t
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := out if times.size() == 1 else out.get_basename() + "_%s.png" % ts
		var err := vp.get_texture().get_image().save_png(path)
		print("RESULT ", "OK " if err == OK else "ERR ", path)
	quit()


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))
