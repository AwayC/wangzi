extends TestCase
## 门（IA-03）与交互（PL-02）：量门洞、开关、碰撞、天文社钥匙规则。

## 一段东西向的墙（z = 0，厚 0.24），中间留 1 m 宽、2.2 m 高的门洞；走廊在南（+z）
func _make_world(type := "classroom", lock := "") -> Node3D:
	var root := Node3D.new()
	var floor_body := StaticBody3D.new()
	_box(floor_body, Vector3(0, -0.1, 0), Vector3(20, 0.2, 20))
	_box(floor_body, Vector3(-2.75, 1.5, 0), Vector3(4.5, 3.0, 0.24))   # 门洞西边的墙：x -5 .. -0.5
	_box(floor_body, Vector3(2.75, 1.5, 0), Vector3(4.5, 3.0, 0.24))    # 东边：x 0.5 .. 5
	_box(floor_body, Vector3(0, 2.6, 0), Vector3(1.0, 0.8, 0.24))       # 过梁：y 2.2 .. 3.0
	root.add_child(floor_body)
	var m := Marker3D.new()
	m.position = Vector3(0.1, 0, 0)  # 标记稍微偏离门洞中心，量出来应该被纠正
	m.set_meta("type", type)
	m.set_meta("facing", "south")
	m.set_meta("lock", lock)
	m.add_to_group("doors")
	root.add_child(m)
	return root


func _box(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	body.add_child(cs)


func _walk(p: PlayerController, frames: int) -> void:
	p.scripted_move = Vector2(0, -1)
	for i in frames:
		await tree.physics_frame
	p.scripted_move = Vector2.ZERO


func test_probe_and_toggle_blocks_player() -> void:
	var world := _make_world("office")
	add_node(world)
	await tree.physics_frame
	var doors := DoorBuilder.build_all(world)
	eq(doors.size(), 1, "生成一扇门")
	var d := doors[0]
	near(d.width, 1.0, 0.02, "量出门洞宽 1 m")
	near(d.height, 2.2, 0.02, "量出门洞高 2.2 m")
	near(d.position.x, 0.0, 0.02, "门放在门洞中心（纠正了标记的偏移）")
	check(not d.is_open, "办公室门开局关着")
	# 玩家从走廊（南）往北走，关着的门挡住
	var p := PlayerController.new()
	p.position = Vector3(0, 0.05, 1.5)
	add_node(p)
	await tree.physics_frame
	await _walk(p, 60)
	check(p.position.z > 0.1, "关着的门挡住玩家（z=%.2f）" % p.position.z)
	eq(d.interact_prompt(p), "开门", "提示开门")
	d.interact(p)
	check(d.is_open, "交互后打开")
	for i in 30:
		await tree.physics_frame
	await _walk(p, 90)
	check(p.position.z < -0.8, "开着能走过去（z=%.2f）" % p.position.z)
	eq(d.interact_prompt(p), "关门", "开着时提示关门")
	# 开着时门洞是空的：准星对着门洞也能对准门（感应区）
	p.position = Vector3(0, 0.05, 1.5)
	p.rotation.y = 0.0
	for i in 3:
		await tree.physics_frame
	p._update_focus()
	check(p.focus == d, "门开着时对着门洞也能对准这扇门")
	Controls.want_capture(false)


func test_astronomy_key() -> void:
	var world := _make_world("astronomy", "key_astronomy")
	add_node(world)
	await tree.physics_frame
	var d := DoorBuilder.build_all(world)[0]
	check(not d.can_open(Net.Role.PRINCE), "王子打不开天文社门")
	check(d.can_open(Net.Role.XIAOCHILAO), "小赤佬能打开")
	d._apply_request(true, Net.Role.PRINCE)
	check(not d.is_open, "王子请求开门被拒")
	d._apply_request(true, Net.Role.XIAOCHILAO)
	check(d.is_open, "小赤佬请求开门成功")
	d._apply_request(false, Net.Role.PRINCE)
	check(not d.is_open, "关门谁都可以")
	d.set_locked(true)
	check(not d.can_open(Net.Role.XIAOCHILAO), "上锁后小赤佬也打不开（宵禁等）")


func test_skip_open_passage() -> void:
	var root := Node3D.new()
	var m := Marker3D.new()
	m.set_meta("type", "classroom")
	m.set_meta("facing", "south")
	m.add_to_group("doors")
	root.add_child(m)
	add_node(root)
	await tree.physics_frame
	eq(DoorBuilder.build_all(root).size(), 0, "两侧没有墙（敞开通道）不做门")
