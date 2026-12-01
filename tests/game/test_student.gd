extends TestCase
## 学生模型（外观、骨骼动画、手脚跟随）与玩家控制器（PL-01）。

const ANIMS := ["idle", "walk", "run", "crouch_idle", "crouch_walk", "jump", "fall", "sit_idle", "sit_type", "interact", "wave"]


func _floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 0.2, 40)
	shape.shape = box
	shape.position.y = -0.1
	body.add_child(shape)
	return body


func test_looks_registry() -> void:
	var looks := Registry.from_dir(PlayerController.LOOKS_DIR)
	eq(looks.validate(), PackedStringArray(), "外观配置没有错误")
	check(looks.ids().size() >= 4, "至少 4 种学生外观")
	for id in PlayerController.ROLE_LOOKS.values():
		check(looks.has(id), "角色外观存在：%s" % id)


func test_model_look_and_anims() -> void:
	var m := StudentModel.new()
	m.look = load("res://data/defs/student_looks/girl_bob.tres")
	add_node(m)
	var names := m.animation_names()
	for a in ANIMS:
		check(names.has(a), "动画库里有 %s" % a)
	var sk := m.skeleton()
	var visible := []
	for mi in sk.find_children("*", "MeshInstance3D", true, false):
		if mi.visible:
			visible.append(String(mi.name))
	visible.sort()
	eq(visible, ["Body3", "Cloth1", "Hair3", "Hand3"], "按外观只显示一套身体 / 衣服 / 头发 / 手")
	var hair := sk.get_node_or_null(^"HairAttach/Hair3") as MeshInstance3D
	check(hair != null and hair.skin == null, "头发改挂到 head 骨骼上")


func test_limbs_follow_forearm() -> void:
	var m := StudentModel.new()
	add_node(m)
	m.pose_static(&"walk", 0.2)
	var sk := m.skeleton()
	var limb := sk.find_children("*", "LimbFollowModifier", false, false)[0] as LimbFollowModifier
	# 修改器的结果只在修改阶段内有效（之后骨骼姿势会还原），所以在 modification_processed 里取
	var errs := {}
	var probe := func():
		for s in ["L", "R"]:
			for pair in [["forearm.", "shouzhang2."], ["shin.", "foot."]]:
				var f := sk.find_bone(pair[0] + s)
				var b := sk.find_bone(pair[1] + s)
				var off := sk.get_bone_global_rest(f).affine_inverse() * sk.get_bone_global_rest(b)
				errs[pair[1] + s] = sk.get_bone_global_pose(b).origin.distance_to((sk.get_bone_global_pose(f) * off).origin)
	limb.modification_processed.connect(probe)
	await wait_frames(3)
	limb.modification_processed.disconnect(probe)
	eq(errs.size(), 4, "修改器跑过")
	for k in errs:
		check(errs[k] < 0.0005, "%s 跟着前臂 / 小腿走（偏差 %.5f）" % [k, errs[k]])
	var fa := sk.find_bone("forearm.L")
	check(not sk.get_bone_pose_rotation(fa).is_equal_approx(sk.get_bone_rest(fa).basis.get_rotation_quaternion()),
		"walk 动画让前臂离开静止姿势")


func test_controller_move_and_crouch() -> void:
	add_node(_floor())
	var p := PlayerController.new()
	p.position = Vector3(0, 0.05, 0)
	add_node(p)
	await wait_frames(3)
	var h0 := (p.get_node(^"Shape").shape as CapsuleShape3D).height
	p.scripted_move = Vector2(0, -1)
	for i in 30:
		await tree.physics_frame
	p.scripted_move = Vector2.ZERO
	check(p.position.z < -0.5, "往前走向 -Z（z=%.2f）" % p.position.z)
	check(p.net_speed > 1.0, "同步给模型的速度大于零")
	Input.action_press(&"crouch")
	for i in 3:
		await tree.physics_frame
	check(p.is_crouching(), "按住蹲下键进入蹲姿")
	check((p.get_node(^"Shape").shape as CapsuleShape3D).height < h0, "蹲下时碰撞体变矮")
	eq(p.net_stance, StudentModel.Stance.CROUCH, "模型姿态同步为蹲")
	Input.action_release(&"crouch")
	for i in 3:
		await tree.physics_frame
	check(not p.is_crouching(), "松开后站起来")
	p.sit_down(true)
	await tree.physics_frame
	eq(p.net_stance, StudentModel.Stance.SIT, "坐下")
	p.stand_up()
	Controls.want_capture(false)


func test_first_person_headless_body() -> void:
	var m := StudentModel.new()
	m.look = load("res://data/defs/student_looks/boy_glasses.tres")
	add_node(m)
	m.set_first_person(true)
	var sk := m.skeleton()
	var src := sk.get_node(^"Body2") as MeshInstance3D
	var fp := sk.get_node_or_null(^"Body2_FP") as MeshInstance3D
	check(fp != null and fp.visible, "第一人称时显示去头的身体网格")
	if fp != null:
		var n_src := (src.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		var n_fp := (fp.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		check(n_fp < n_src and n_fp > n_src / 10, "去掉了头部三角形（Q 版大头占大半面数），身体还在（%d / %d）" % [n_fp, n_src])
	eq(src.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "原网格只投影子（影子上有头）")
	m.set_first_person(false)
	check(fp == null or not fp.visible, "切回第三人称隐藏去头网格")
	eq(src.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "切回后原网格正常显示")


func test_head_look_turns_head() -> void:
	var m := StudentModel.new()
	add_node(m)
	m.pose_static(&"sit_idle", 0.0)
	var sk := m.skeleton()
	var hl := sk.find_children("*", "HeadLookModifier", false, false)[0] as HeadLookModifier
	hl.follow_speed = 1000.0
	var head := sk.find_bone("head")
	var to_model := (m.global_basis.inverse() * sk.global_basis).orthonormalized()
	var got := {}
	var probe := func():
		# 头骨骼相对动画姿势转了多少，换到模型空间
		got["basis"] = sk.get_bone_global_pose(head).basis.orthonormalized()
	hl.modification_processed.connect(probe)
	await wait_frames(3)
	var base: Basis = got["basis"]
	m.look_yaw = deg_to_rad(60.0)
	await wait_frames(4)
	var turned: Basis = got["basis"]
	m.look_yaw = deg_to_rad(150.0)
	m.look_pitch = deg_to_rad(-80.0)
	await wait_frames(4)
	var clamped: Basis = got["basis"]
	hl.modification_processed.disconnect(probe)
	var delta := to_model * (turned * base.inverse()) * to_model.inverse()
	var fwd := delta * Vector3.FORWARD
	near(rad_to_deg(atan2(-fwd.x, -fwd.z)), 60.0, 1.0, "look_yaw 60° 时头相对身体往左转 60°")
	var d2 := to_model * (clamped * base.inverse()) * to_model.inverse()
	var f2 := d2 * Vector3.FORWARD
	near(rad_to_deg(atan2(-f2.x, -f2.z)), hl.max_yaw_deg, 2.0, "转头角度有限位")
	near(rad_to_deg(asin(f2.y)), -hl.max_pitch_deg, 2.0, "低头角度有限位")


func test_seated_look_turns_head_not_body() -> void:
	add_node(_floor())
	var p := PlayerController.new()
	p.position = Vector3(0, 0.05, 0)
	add_node(p)
	await wait_frames(3)
	var yaw0 := p.rotation.y
	p.sit_down(false)
	p.call("_look", deg_to_rad(50.0), 0.0)
	near(p.rotation.y, yaw0, 0.001, "坐着时身体不转")
	near((p.get_node(^"Head") as Node3D).rotation.y, deg_to_rad(50.0), 0.001, "坐着时视线转到头上")
	await tree.physics_frame
	await tree.physics_frame
	near(p.model.look_yaw, deg_to_rad(50.0), 0.05, "模型跟着转头")
	p.stand_up()
	near(p.rotation.y, yaw0 + deg_to_rad(50.0), 0.001, "起身时身体转到视线方向，视角不跳")
	near((p.get_node(^"Head") as Node3D).rotation.y, 0.0, 0.001, "起身后头回正")
	Controls.want_capture(false)
