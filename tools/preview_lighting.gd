extends SceneTree
## 昼夜光照评审截图：打开 demo 关卡，切到指定时段，从几个固定机位各拍一张（需要图形环境，不能加 --headless）。
## 用法: $G --path . --script res://tools/preview_lighting.gd -- <输出目录绝对路径> [时段 day|dusk|night，默认 night] [机位名,逗号分隔]
## 机位：astro 天文社电脑桌、corridor 萃华楼 1F 走廊（保安打着手电走过来）、exit 走廊南头楼梯口、stair 正对楼梯口卷帘门、sign_close 楼梯口出口牌近景、outside 萃华楼东口外、classroom 本班教室；
## 外景：gate_out 校门里往南、playground_out 操场往西南、north_out 宿舍后巷往北、high_out 高处往东南、overview 校园全景（同 OverviewCamera 机位）
## 输出 <目录>/<时段>_<机位>.png

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
## 机位：相机位置、看向的点；guard：把保安摆在哪、面朝哪个点（停下状态机）
const SHOTS := {
	"astro": {"cam": Vector3(11.2, 1.55, 32.6), "at": Vector3(9.2, 0.95, 29.9)},
	"corridor": {"cam": Vector3(17.15, 1.6, 36.2), "at": Vector3(17.1, 1.0, 27.0),
		"guard": Vector3(17.1, 0.25, 31.0), "guard_look": Vector3(17.1, 0.25, 37.0)},
	"exit": {"cam": Vector3(17.0, 1.6, 30.0), "at": Vector3(17.0, 1.8, 23.0)},
	"sign_close": {"cam": Vector3(17.0, 0.8, 22.0), "at": Vector3(16.0, 0.6, 20.9)},
	"stair": {"cam": Vector3(18.2, 1.6, 25.6), "at": Vector3(15.8, 1.6, 22.8)},
	"outside": {"cam": Vector3(47.0, 2.2, 44.0), "at": Vector3(38.0, 1.8, 34.0)},
	"classroom": {"cam": Vector3(121.0, 1.7, 61.5), "at": Vector3(128.0, 1.0, 57.2)},
	# 往围墙外看（外景，见 Surroundings）：校门里往南、操场往西南、宿舍后巷往北、高处往东南
	"gate_out": {"cam": Vector3(77.0, 1.7, 80.0), "at": Vector3(77.0, 6.0, 140.0)},
	"playground_out": {"cam": Vector3(32.0, 1.7, 72.0), "at": Vector3(-40.0, 9.0, 112.0)},
	"north_out": {"cam": Vector3(133.0, 1.7, 3.4), "at": Vector3(105.0, 10.0, -60.0)},
	"high_out": {"cam": Vector3(150.0, 16.0, 72.0), "at": Vector3(230.0, 4.0, 130.0)},
	"overview": {"cam": Vector3(172.0, 74.0, 132.0), "at": Vector3(86.0, 4.0, 44.0)},
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		push_error("用法: -- <out_dir> [day|dusk|night] [机位,...]")
		quit(2)
		return
	var out_dir := a[0]
	var phase := StringName(a[1]) if a.size() > 1 else &"night"
	var names: Array = Array(a[2].split(",")) if a.size() > 2 else SHOTS.keys()
	DirAccess.make_dir_recursive_absolute(out_dir)
	await get_root().get_node("App").wait_ready()
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var level = (load(LEVEL) as PackedScene).instantiate()
	vp.add_child(level)
	for i in 30:
		await physics_frame
	var lighting = level.lighting
	lighting.set_phase(phase)
	var cam := Camera3D.new()
	cam.fov = 70.0
	vp.add_child(cam)
	for n in names:
		if not SHOTS.has(n):
			push_warning("没有机位 " + n)
			continue
		var s: Dictionary = SHOTS[n]
		var g = level.npc_director.find("Guard")
		if g != null:
			g.brain.running = false
			g.stop()
			if s.has("guard"):
				g.global_position = s.guard
				g.look_at(Vector3(s.guard_look.x, g.global_position.y, s.guard_look.z), Vector3.UP)
				g.face(s.guard_look)
			else:
				g.global_position = Vector3(17.2, 0.25, 26.0)
				g.face(Vector3(17.2, 0.25, 36.0))
		cam.global_position = s.cam
		cam.look_at(s.at, Vector3.UP)
		cam.current = true
		# 自动曝光要缓一会儿
		for i in 90:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := out_dir.path_join("%s_%s.png" % [phase, n])
		vp.get_texture().get_image().save_png(path)
		print("RESULT OK ", path)
	quit(0)
