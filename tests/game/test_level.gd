extends TestCase
## demo 关卡分区（LV-01）：分区场景齐全、出生点、校园底图不和分区重复摆家具。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
const AREAS_CFG := "res://data/map/level_areas.json"


func _area_ids() -> Array:
	var cfg = JSON.parse_string(FileAccess.get_file_as_string(AREAS_CFG))
	return cfg.areas.map(func(a): return String(a.id))


func test_area_scenes_match_config() -> void:
	for id in _area_ids():
		var path := "res://scenes/levels/demo/areas/%s.tscn" % id
		check(ResourceLoader.exists(path), "分区场景存在：%s" % path)
		if not ResourceLoader.exists(path):
			continue
		var root := (load(path) as PackedScene).instantiate()
		check(root is LevelArea, "%s 的根节点是 LevelArea" % id)
		eq(String(root.get("area_id")), id, "%s 的 area_id 和文件名一致" % id)
		eq((root as Node3D).transform, Transform3D.IDENTITY, "%s 的根节点留在原点（内容用世界坐标）" % id)
		root.free()


func test_level_has_areas_and_spawns() -> void:
	var level := (load(LEVEL) as PackedScene).instantiate() as GameLevel
	var ids := []
	for a in level.areas():
		ids.append(a.area_id)
	ids.sort()
	var want := _area_ids()
	want.sort()
	eq(ids, want, "demo_level 里实例化了 level_areas.json 列出的全部分区")
	for role in [Net.Role.PRINCE, Net.Role.XIAOCHILAO]:
		check(level.spawn_point(role) != null, "有角色 %d 的出生点" % role)
	var door_markers := level.get_node(^"Campus/Doors").get_children()
	check(not door_markers.any(func(marker): return marker.get_meta("type", "") == "shop_inner"),
		"小卖部两间之间保留门洞，但不生成门扇")
	level.free()


func test_campus_skips_area_rooms() -> void:
	var campus := (load("res://scenes/levels/campus.tscn") as PackedScene).instantiate()
	var furniture := campus.get_node_or_null(^"Furniture")
	check(furniture != null, "校园底图有家具分组")
	if furniture != null:
		for n in ["cuihua_1F_astronomy", "north_1F_canteen"]:
			check(furniture.get_node_or_null(NodePath(n)) == null, "底图里不再摆 %s 的家具（交给分区场景）" % n)
		# 高三楼 1F 有两间教室，本班那间交给分区，底图只剩另一间
		var n_cls := furniture.get_children().filter(func(c): return String(c.name).begins_with("gaosan_1F_classroom")).size()
		eq(n_cls, 1, "高三楼 1F 底图只剩一间教室有家具")
	campus.free()


func test_library_bench_seating() -> void:
	var level := add_node((load(LEVEL) as PackedScene).instantiate()) as GameLevel
	for i in 4:
		await tree.physics_frame
	var p := level.players.get_node_or_null(^"P1") as PlayerController
	check(p != null, "关卡生成了可以使用座位的玩家")
	if p == null:
		return
	var plot := level.get_node(^"Campus/Plots/library")
	var terrain := plot.get_node(^"library") as MeshInstance3D
	var imported := (load(plot.scene_file_path) as PackedScene).instantiate()
	var imported_terrain := imported.get_node(^"library") as MeshInstance3D
	check(terrain.mesh.get_faces() == imported_terrain.mesh.get_faces(), "关卡使用当前图书馆网格，旧长椅没有留在底图里")
	imported.free()
	var benches := level.find_children("CampusBenchLibrary*", "MeshInstance3D", true, false)
	eq(benches.size(), 2, "图书馆花坛外缘的两把长椅独立导出")
	if benches.is_empty():
		return
	for bench: Node3D in benches:
		check((-bench.global_basis.z).is_equal_approx(Vector3.BACK), "座面朝向南侧广场，椅身平行花坛")
	var first_bench := benches[0] as Node3D
	var nearby := level.get_node(^"Seating").get_children().filter(func(seat):
		return seat.global_position.distance_to(first_bench.global_position) < 0.7)
	eq(nearby.size(), 2, "一把长椅有两个独立坐席")
	if nearby.is_empty():
		return
	var seat := nearby[0] as Seating.Seat
	p.global_position = seat.to_global(Vector3(0, 0.05, 0.85))
	seat.interact(p)
	check(p.is_sitting() and seat.occupant == p.peer_id, "坐姿和占座同时生效")
	check(p.global_basis.z.is_equal_approx(seat.global_basis.z), "人物面朝长椅正面")
	p.stand_up()
	check(not p.is_sitting() and seat.occupant == 0, "起身后座位立即释放")


## 主场景必须是空壳：关卡由 Flow 在服务就绪后打开。直接把关卡放进主场景，关卡会在资源清单、按键表还没准备好时加载，启动全报错
func test_main_scene_is_empty_shell() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	eq(main.get_child_count(), 0, "scenes/main.tscn 不放任何子节点（关卡用 --level= 或主菜单进入）")
	main.free()


## 道具的碰撞不能矮到玩家会自动迈上去（step_height 0.32 m）：踩到杂物上容易在墙边、家具缝里卡住。
## 故意让人站上去的（讲台地台、地砖）列在白名单里
const STEP_ON_OK := ["podium_platform", "floor_tile_4m"]

func test_props_not_low_enough_to_step_on() -> void:
	var step: float = load("res://data/defs/player_tuning/default.tres").step_height
	for dir in ["res://assets/props/", "res://assets/env/teaching/"]:
		for path in _glbs(dir):
			if STEP_ON_OK.has(path.get_file().get_basename()):
				continue
			var root := (load(path) as PackedScene).instantiate()
			for cs in root.find_children("*", "CollisionShape3D", true, false):
				var aabb: AABB = cs.shape.get_debug_mesh().get_aabb()
				var h: float = (_rel(root, cs) * aabb).end.y
				check(h <= 0.05 or h > step + 0.03, "%s 的碰撞高 %.2f m，玩家会迈上去" % [path.get_file(), h])
			root.free()


func _rel(root: Node, n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _glbs(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".glb"):
			out.append(dir + f)
	for sub in d.get_directories():
		out.append_array(_glbs(dir + sub + "/"))
	return out
