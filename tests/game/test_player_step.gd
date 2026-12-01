extends TestCase
## 玩家自动迈台阶：低于 step_height 的台阶直接走上去，高的挡住。

func _world(step_h: float) -> Node3D:
	var root := Node3D.new()
	var body := StaticBody3D.new()
	for spec in [[Vector3(0, -0.1, 0), Vector3(20, 0.2, 20)], [Vector3(0, step_h / 2.0, -3.0), Vector3(4, step_h, 4)]]:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = spec[1]
		cs.shape = b
		cs.position = spec[0]
		body.add_child(cs)
	root.add_child(body)
	return root


func _walk(step_h: float) -> PlayerController:
	add_node(_world(step_h))
	var p := PlayerController.new()
	p.position = Vector3(0, 0.05, 0)  # 台阶前沿在 z = -1
	add_node(p)
	await tree.physics_frame
	p.scripted_move = Vector2(0, -1)
	for i in 90:
		await tree.physics_frame
	p.scripted_move = Vector2.ZERO
	Controls.want_capture(false)
	return p


func test_low_step_climbed() -> void:
	var p := await _walk(0.25)
	check(p.position.z < -1.5, "0.25 m 的台阶走上去了（z=%.2f）" % p.position.z)
	near(p.position.y, 0.25, 0.03, "站在台阶上")


func test_high_step_blocks() -> void:
	var p := await _walk(0.5)
	check(p.position.z > -1.0, "0.5 m 的高台挡住（z=%.2f）" % p.position.z)
	near(p.position.y, 0.0, 0.03, "还在地面上")
