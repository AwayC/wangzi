extends TestCase
## 抽屉：从家具模型里找出抽屉子物体、拉开 / 关上、准星对准。

func test_office_desk_drawers() -> void:
	var root := Node3D.new()
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(10, 0.2, 10)
	cs.shape = b
	cs.position.y = -0.1
	floor_body.add_child(cs)
	root.add_child(floor_body)
	var desk := Assets.instantiate("props/office/office_desk") as Node3D
	root.add_child(desk)
	add_node(root)
	await tree.physics_frame
	var drawers := Drawer.build_all(root)
	eq(drawers.size(), 3, "办公桌有 3 个抽屉")
	var top: Drawer = null
	for d in drawers:
		if String(d.target.name).ends_with("drawer1"):
			top = d
	check(top != null, "找到最上面的抽屉 drawer1")
	check(top.target.position.y + top.target.get_aabb().end.y < 0.73, "最上面的抽屉顶边在桌面底（0.73 m）以下，不穿模")
	var z0 := top.target.position.z
	var p := PlayerController.new()
	# 人坐在桌子本地 +Z 一侧；站在抽屉前面，低头看最上面的抽屉
	p.position = Vector3(0.48, 0.05, 1.1)
	add_node(p)
	p.get_node(^"Head").rotation.x = -1.0
	for i in 4:
		await tree.physics_frame
	p._update_focus()
	check(p.focus is Drawer, "准星对准抽屉（%s）" % p.focus)
	eq(top.interact_prompt(p), "拉开抽屉", "提示拉开抽屉")
	top.interact(p)
	for i in 30:
		await tree.physics_frame
	check(top.is_open, "交互后拉开")
	check(top.target.position.z - z0 > 0.3, "抽屉往外（本地 +Z）拉出了 %.2f m" % (top.target.position.z - z0))
	top.interact(p)
	for i in 30:
		await tree.physics_frame
	near(top.target.position.z, z0, 0.001, "关上后回到原位")
	Controls.want_capture(false)
