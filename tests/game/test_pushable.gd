extends TestCase
## 天文社电脑桌：站在某一边抓住 → 人挪到这条边正中、面朝桌子、推的姿势 → 只能往前慢慢推 → 放开；
## 换一边再推；椅子和座位跟着走；开局没有 WiFi 信号，推到门口满格；推不进墙、推不过关着的门；椅子那边不能推。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"


func _setup_level() -> Array:
	var level := _no_npc((load(LEVEL) as PackedScene).instantiate())
	for i in 4:
		await tree.physics_frame
	var p := level.players.get_node_or_null(^"P1") as PlayerController
	var desk: Pushable = null
	for d in level.pushables:
		if d.prop.name == &"ComputerDesk":
			desk = d
	return [level, p, desk]


## 把玩家放到 at（不动家具），等两帧
func _place(p: PlayerController, at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	for i in 2:
		await tree.physics_frame


## 按住 move 推 frames 帧，直到 done(桌子位置) 为真；返回期间最大水平速度
func _push(p: PlayerController, desk: Pushable, move: Vector2, frames: int, done := Callable()) -> float:
	var top := 0.0
	p.scripted_move = move
	for f in frames:
		await tree.physics_frame
		top = maxf(top, Vector2(p.velocity.x, p.velocity.z).length())
		if done.is_valid() and done.call(desk.prop.global_position):
			break
	p.scripted_move = Vector2.ZERO
	for i in 30:
		await tree.physics_frame
	return top


## 站到桌子 dir 那一边（桌子坐标系外 1 m 左右）抓住
func _grab_from(p: PlayerController, desk: Pushable, world_dir: Vector3) -> void:
	await _place(p, desk.prop.global_position + world_dir * 1.1 + Vector3.UP * 0.02)
	desk.interact(p)


func test_push_desk_to_door_for_wifi() -> void:
	var r: Array = await _setup_level()
	var level: GameLevel = r[0]
	var p: PlayerController = r[1]
	var desk: Pushable = r[2]
	check(desk != null, "天文社电脑桌能推")
	if p == null or desk == null:
		return
	var chair := desk.riders[0] if desk.riders.size() > 0 else null
	check(chair != null and chair.name == &"ComputerChair", "椅子跟着桌子一起推")
	var start := desk.prop.global_position
	var chair_off: Vector3 = chair.global_position - start
	eq(WifiSignal.bars(desk.wifi_strength()), 0, "开局电脑桌在屋里西北侧，没有 WiFi 信号")

	# 椅子那边（南边）站不下人，不能推
	await _place(p, start + Vector3(0, 0.02, 1.4))
	eq(desk.interact_prompt(p), "", "椅子那边不提示")
	check(not desk.interact_available(p), "椅子那边不能推")

	# 西边：提示 → 抓住后人挪到西边正中、面朝东，换成推的姿势
	await _place(p, start + Vector3(-1.1, 0.02, 0.25))
	eq(desk.interact_prompt(p), "推电脑桌", "西边提示推电脑桌")
	desk.interact(p)
	check(p.pushing == desk and desk.pusher == p.peer_id, "抓住桌子")
	check(absf(p.global_position.z - start.z) < 0.02, "人挪到西边正中（z=%.2f）" % p.global_position.z)
	check(absf(wrapf(p.rotation.y + PI / 2.0, -PI, PI)) < 0.01, "人面朝桌子（东，yaw = -90°）")
	await tree.physics_frame
	eq(p.model.stance, StudentModel.Stance.PUSH, "推的姿势")
	check(p.push_prompt_text().contains("无信号"), "推的时候左下角显示 WiFi 信号：%s" % p.push_prompt_text())

	# 往后、往旁边都推不动；转鼠标身体不转
	var yaw := p.rotation.y
	p._look(1.0, 0.0)
	eq(p.rotation.y, yaw, "推的时候转鼠标身体不转（只转头）")
	var before := desk.prop.global_position
	await _push(p, desk, Vector2(0, 1), 40)
	await _push(p, desk, Vector2(1, 0), 40)
	check(desk.prop.global_position.distance_to(before) < 0.01, "推的时候不能后退、横移")

	# 往前（东）推：速度慢
	var top: float = await _push(p, desk, Vector2(0, -1), 600, func(at: Vector3): return at.x >= 13.9)
	check(desk.prop.global_position.x >= 13.85, "往东推到 x≈13.9（x=%.2f）" % desk.prop.global_position.x)
	check(top <= Pushable.PUSH_SPEED + 0.01 and top > 0.3, "推得慢（最大 %.2f m/s）" % top)
	check(absf(desk.prop.global_position.z - start.z) < 0.01, "只沿面朝方向移动")
	desk.release(p)
	check(p.pushing == null and desk.pusher == 0, "放开桌子")
	await tree.physics_frame
	check(p.model.stance != StudentModel.Stance.PUSH, "放开后不再是推的姿势")

	# 换到北边往南推到门口那一排
	await _grab_from(p, desk, Vector3(0, 0, -1))
	check(p.pushing == desk and absf(wrapf(p.rotation.y - PI, -PI, PI)) < 0.01, "从北边抓住、面朝南")
	await _push(p, desk, Vector2(0, -1), 400, func(at: Vector3): return at.z >= 31.0)
	desk.release(p)

	# 再从西边往东推到门口：被关着的门挡住
	await _grab_from(p, desk, Vector3(-1, 0, 0))
	await _push(p, desk, Vector2(0, -1), 500)
	var at := desk.prop.global_position
	check(at.x + 0.65 < 15.8 and at.x > 14.6, "推到门口，停在关着的门前（x=%.2f）" % at.x)
	check(p.global_position.x < at.x, "人还在桌子西边，没有穿过桌子")
	eq(WifiSignal.bars(desk.wifi_strength()), 3, "推到门口 WiFi 满格")
	check((chair.global_position - at).distance_to(chair_off) < 0.01, "椅子跟着桌子走")
	var seat := level.get_node(^"Seating").get_children().filter(func(s): return s.prop == chair)
	check(seat.size() == 1 and Vector2(seat[0].global_position.x - chair.global_position.x, seat[0].global_position.z - chair.global_position.z).length() < 0.05, "椅子的座位跟着走")
	desk.release(p)
	check(desk.prop.get_meta(&"being_pushed", true) == false, "放开后椅子能坐")


## 测玩家机制时不要 NPC（保安会走过来挡路）
func _no_npc(n: Node) -> GameLevel:
	(n as GameLevel).spawn_npcs = false
	return add_node(n) as GameLevel
