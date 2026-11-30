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
