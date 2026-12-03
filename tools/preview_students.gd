extends SceneTree
## 学生外观 / 动画评审截图：每行一个动画，每列一种外观（或同一动画的不同时刻）。需要图形环境，不能加 --headless。
## 用法: $G --path . --script res://tools/preview_students.gd -- <out.png 绝对路径> [动画,动画,...] [外观,外观,...] [时刻比例,...] [front|side|back] [转头 yaw:pitch 度,...]
## 转头（HeadLookModifier）：每列一个，yaw 正值往角色左边看，pitch 正值抬头，例 0:0,60:0,-60:-20
## 例:   ... -- /tmp/a.png idle,walk,run boy_glasses,girl_bob 0.25 side


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await root.get_node("App").wait_ready()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var anims: PackedStringArray = (a[1] if a.size() > 1 else "idle").split(",")
	var looks: PackedStringArray = (a[2] if a.size() > 2 else "boy_glasses,boy_spiky,girl_bob,girl_bun").split(",")
	var times: PackedStringArray = (a[3] if a.size() > 3 else "0.25").split(",")
	var view := a[4] if a.size() > 4 else "front"
	var heads: PackedStringArray = (a[5] if a.size() > 5 else "0:0").split(",")
	var cols := maxi(maxi(looks.size(), times.size()), heads.size())
	var vp := SubViewport.new()
	vp.size = Vector2i(int(1.6 * cols * 190), 380 * anims.size())
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.68, 0.74)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.78)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	vp.add_child(sun)
	var spacing := 1.6
	var yaw: float = {"front": 0.0, "side": -90.0, "back": 180.0}.get(view, 0.0)
	var models := []
	for r in anims.size():
		for c in cols:
			var m := StudentModel.new()
			var look_id: String = looks[mini(c, looks.size() - 1)]
			if CharacterRig.IDS.has(StringName(look_id)) and look_id != "student":
				m.rig_id = StringName(look_id)  # 外观写 teacher / guard = 班主任 / 保安骨架
			else:
				m.look = load("res://data/defs/student_looks/%s.tres" % look_id)
			m.position = Vector3((c - (cols - 1) / 2.0) * spacing, -r * 2.0, 0)
			m.rotation_degrees.y = yaw + 180.0  # 面朝相机
			var hp: PackedStringArray = heads[mini(c, heads.size() - 1)].split(":")
			m.look_yaw = deg_to_rad(float(hp[0]))
			m.look_pitch = deg_to_rad(float(hp[1]) if hp.size() > 1 else 0.0)
			vp.add_child(m)
			models.append([m, anims[r], float(times[mini(c, times.size() - 1)])])
	await process_frame
	for it in models:
		var m: StudentModel = it[0]
		var anim_len := m._player.get_animation(it[1]).length
		m.pose_static(it[1], it[2] * anim_len)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.0 * anims.size()
	cam.position = Vector3(0, 1.0 - (anims.size() - 1) * 1.0, 10.0)
	cam.current = true
	for i in 8:
		await RenderingServer.frame_post_draw
	var err := vp.get_texture().get_image().save_png(out)
	print("RESULT ", "OK " if err == OK else "ERR ", out)
	quit(0 if err == OK else 1)
