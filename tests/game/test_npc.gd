extends TestCase
## AI（AI-01 导航、AI-02 感知、保安巡逻 / 查看）：在 demo 关卡里跑。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
const NPCS := "res://data/map/npcs.json"


func _level() -> GameLevel:
	var level := add_node((load(LEVEL) as PackedScene).instantiate()) as GameLevel
	for i in 30:
		await tree.physics_frame
	return level


func _path(level: GameLevel, a: Vector3, b: Vector3, layers: int) -> PackedVector3Array:
	var map := level.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, a), NavigationServer3D.map_get_closest_point(map, b), true, layers)


func _reaches(path: PackedVector3Array, b: Vector3) -> bool:
	return path.size() > 0 and Vector2(path[path.size() - 1].x - b.x, path[path.size() - 1].z - b.z).length() < 0.6


func test_navmesh_routes_and_door_layers() -> void:
	var level: GameLevel = await _level()
	check(level.navigation != null and level.navigation.region.navigation_mesh != null, "关卡加载了导航网格")
	eq(level.navigation.links.size(), level.doors.size(), "每扇门一条导航连接")
	var map := level.get_world_3d().navigation_map
	# npcs.json 里的出生点、路线点都在导航网格上，相邻路线点走得通
	var table: Array = JSON.parse_string(FileAccess.get_file_as_string(NPCS)).npcs
	for e in table:
		var at := Vector3(e.at[0], e.at[1], e.at[2])
		var snap := NavigationServer3D.map_get_closest_point(map, at)
		check(Vector2(snap.x - at.x, snap.z - at.z).length() < 0.3, "%s 的出生点在导航网格上" % e.id)
		var route: Array = e.get("route", [])
		for k in route.size() - 1:
			var a := Vector3(route[k][0], route[k][1], route[k][2])
			var b := Vector3(route[k + 1][0], route[k + 1][1], route[k + 1][2])
			check(_reaches(_path(level, a, b, Npc.layers_for(StringName(e.kind))), b), "%s 路线第 %d → %d 点走得通" % [e.id, k + 1, k + 2])
	# 天文社是钥匙门：保安（有钥匙）进得去，班主任 / 学生进不去
	var outside := Vector3(17.0, 0.25, 31.15)
	var inside := Vector3(13.5, 0.25, 31.0)
	check(_reaches(_path(level, outside, inside, Npc.layers_for(&"guard")), inside), "保安能进天文社（钥匙门）")
	check(not _reaches(_path(level, outside, inside, Npc.layers_for(&"teacher")), inside), "班主任进不了天文社")


func test_guard_patrols_and_investigates_noise() -> void:
	var level: GameLevel = await _level()
	var g := level.npc_director.find("Guard")
	check(g != null and g.model.rig.id == &"guard", "生成了保安（保安骨架）")
	var t := level.npc_director.find("HeadTeacher")
	check(t != null and t.model.rig.id == &"teacher", "生成了班主任（老师骨架）")
	if g == null:
		return
	var start := g.global_position
	for i in 120:
		await tree.physics_frame
	check(g.global_position.distance_to(start) > 1.0, "保安在巡逻（2 秒走了 %.1f m）" % g.global_position.distance_to(start))
	eq(g.brain.current_name(), &"Patrol", "巡逻状态")
	# 天文社屋里一声响（隔着墙）：听到了、强度比没隔墙小，过去查看
	var noise := Vector3(14.0, 0.25, 33.0)
	var near := g.senses.hear_strength(noise, 12.0)
	var open := NoiseRule.strength(12.0, g.eye_position().distance_to(noise))
	check(near > 0.0 and near < open, "隔墙听到的声音变小（%.2f < %.2f）" % [near, open])
	Audio.noise(noise, 12.0, null)
	await tree.physics_frame
	await tree.process_frame
	eq(g.brain.current_name(), &"Investigate", "听到声音去查看")
	var closest := INF
	var back := false
	for i in 60 * 10:
		await tree.physics_frame
		closest = minf(closest, g.global_position.distance_to(noise))
		if closest < 2.0 and g.brain.current_name() == &"Patrol":
			back = true
			break
	check(closest < 1.5, "走到发出声音的地方（最近 %.1f m）" % closest)
	check(back, "查看完回去巡逻")


func test_guard_sight() -> void:
	var level: GameLevel = await _level()
	var g := level.npc_director.find("Guard")
	var p := level.players.get_node_or_null(^"P1") as PlayerController
	if g == null or p == null:
		return
	g.brain.running = false
	g.stop()
	g.global_position = Vector3(17.1, 0.25, 33.0)
	g.rotation.y = 0.0  # 面朝 -Z（走廊北边）
	await tree.physics_frame
	p.global_position = Vector3(17.1, 0.27, 29.0)
	await tree.physics_frame
	check(g.senses.can_see(p), "走廊里 4 m 外正前方的玩家看得见")
	g.rotation.y = PI
	await tree.physics_frame
	check(not g.senses.can_see(p), "背对着看不见")
	g.rotation.y = 0.0
	p.global_position = Vector3(12.0, 0.27, 30.5)  # 天文社屋里（隔着墙）
	await tree.physics_frame
	check(not g.senses.can_see(p), "隔着墙看不见")
	# 暗处视距变短：12 m 外，亮处看得见，全黑看不见（保安有手电：手电光锥里 10 m）
	p.global_position = Vector3(17.2, 0.27, 26.0)
	g.global_position = Vector3(17.1, 0.25, 36.5)
	await tree.physics_frame
	check(g.senses.can_see(p), "亮处 10 m 外看得见")
	g.senses.light_at = func(_pos): return 0.0
	g.senses.flashlight_range = 0.0
	check(not g.senses.can_see(p), "全黑、没手电时 10 m 外看不见")


## 让 NPC 走到 to（关掉它的状态机，最多 seconds 秒），返回最后离目标多远
func _walk(npc: Npc, to: Vector3, seconds := 30.0) -> float:
	npc.brain.running = false
	npc.move_to(to)
	for i in int(seconds * 60):
		await tree.physics_frame
		if not npc.is_moving():
			break
	return Vector2(npc.global_position.x - to.x, npc.global_position.z - to.z).length()


func test_npc_steps_doors_and_stairs() -> void:
	var level: GameLevel = await _level()
	var g := level.npc_director.find("Guard")
	var t := level.npc_director.find("HeadTeacher")
	if g == null or t == null:
		return
	# 从萃华楼东口外面走上台阶进楼
	g.global_position = Vector3(39.8, 0.05, 36.5)
	await tree.physics_frame
	var d: float = await _walk(g, Vector3(17.2, 0.25, 26.0), 40.0)
	check(d < 0.6, "保安从东口外走上台阶进楼，到了走廊北端（差 %.2f m）" % d)
	# 门卫室：门关着，门口是 0.47 m 的高坎（没做台阶）——开门、顺着门的导航连接跨进去
	var gr: Door = null
	for door in level.doors:
		if door.door_type == "guard_room":
			gr = door
	if gr != null:
		gr.set_open(false)
		g.global_position = gr.global_position + gr.facing * 1.5 + Vector3(0, -0.45, 0)
		await tree.physics_frame
		d = await _walk(g, gr.global_position - gr.facing * 1.2, 15.0)
		check(gr.is_open, "保安走到门卫室门口自己开门")
		check(d < 0.6, "跨过门口高坎进了门卫室（差 %.2f m）" % d)
	# 上楼：经过 1F 楼梯口卷帘门（升着）走楼梯到 2F
	var map := level.get_world_3d().navigation_map
	var up := NavigationServer3D.map_get_closest_point(map, Vector3(17.2, 3.65, 30.0))
	check(up.y > 3.0, "萃华楼 2F 走廊在导航网格上（y=%.2f）" % up.y)
	g.global_position = Vector3(17.2, 0.3, 26.0)
	await tree.physics_frame
	d = await _walk(g, up, 60.0)
	check(d < 0.8 and g.global_position.y > 3.0, "保安走楼梯上到 2F（差 %.2f m，y=%.2f）" % [d, g.global_position.y])
	# 班主任下讲台、再走回讲台（0.2 m 的台阶）。王子出生在教室过道里，课桌排布下班主任要绕过去，先把人挪开免得挡路
	var p1 := level.players.get_node_or_null(^"P1") as Node3D
	if p1 != null:
		p1.global_position = Vector3(17.2, 0.3, 40.0)
	var podium := t.global_position
	d = await _walk(t, podium + Vector3(-3.0, -0.2, 0.0), 15.0)
	check(d < 0.6 and t.global_position.y < 0.35, "班主任走下讲台（差 %.2f m）" % d)
	d = await _walk(t, podium, 15.0)
	check(d < 0.6 and t.global_position.y > 0.4, "班主任走回讲台上（差 %.2f m，y=%.2f）" % [d, t.global_position.y])
