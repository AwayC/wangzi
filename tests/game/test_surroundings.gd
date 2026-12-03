extends TestCase
## 校园外景（Surroundings，scenes/levels/surroundings.tscn）：全在围墙外、只有校门外的挡墙有碰撞、MultiMesh 数据完整、夜里亮灯。

const SCENE := "res://scenes/levels/surroundings.tscn"
const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
## 校园占地：L 形（西北角缺一块，缺角里是街角小游园），两个矩形；围墙在边上、墙厚 0.5 m，判断时缩进一点
const CAMPUS: Array[Rect2] = [Rect2(0, 10, 174, 78), Rect2(48, 0, 126, 10)]
## 校门外的沥青路（校园 extras 模块自带碰撞，挡墙围着它）
const APRON := Rect2(44, 88, 66, 16)


func test_all_outside_campus_without_collision() -> void:
	var s := add_node((load(SCENE) as PackedScene).instantiate()) as Surroundings
	await tree.process_frame
	check(s != null, "外景场景根节点挂了 Surroundings")
	if s == null:
		return
	# 楼房（含远处素材库城市楼）的占地都不压进校园
	var n_geo := 0
	var inside: Array[String] = []
	for root_name in ["Buildings", "Skyline"]:
		for gi in s.get_node(root_name).find_children("*", "GeometryInstance3D", true, false):
			var bb: AABB = (gi as GeometryInstance3D).global_transform * (gi as GeometryInstance3D).get_aabb()
			n_geo += 1
			if _in_campus(Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z)):
				inside.append(String(s.get_path_to(gi)))
	check(n_geo > 50, "外景有楼（%d 个网格）" % n_geo)
	check(inside.is_empty(), "楼都在校园外（压进校园的：%s）" % [inside.slice(0, 5)])
	# 行道树、路灯、亮窗：MultiMesh 实例数据存在 meta 里，数量对得上，包围盒不为空，实例都在校园外
	var n_mm := 0
	var bad: Array[String] = []
	for mmi in s.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := (mmi as MultiMeshInstance3D).multimesh
		var buf: PackedFloat32Array = mmi.get_meta(&"buffer", PackedFloat32Array())
		var stride := 12 + (4 if mm.use_colors else 0)
		n_mm += 1
		if buf.size() != mm.instance_count * stride or mm.custom_aabb.size == Vector3.ZERO:
			bad.append(String(mmi.name))
			continue
		for i in mm.instance_count:
			var o := Vector2(buf[i * stride + 3], buf[i * stride + 11])
			if _in_campus(Rect2(o, Vector2.ZERO)):
				bad.append("%s#%d" % [mmi.name, i])
				break
	check(n_mm > 20, "行道树、路灯、亮窗拆成了 MultiMesh（%d 个）" % n_mm)
	check(bad.is_empty(), "MultiMesh 数据完整、实例都在校园外（有问题的：%s）" % [bad.slice(0, 5)])
	# 碰撞：只有 Barriers 一个静态体，挡墙都贴着校门外沥青路的外沿
	var bodies := s.find_children("*", "CollisionObject3D", true, false)
	eq(bodies.size(), 1, "外景只有一个碰撞体（挡墙）")
	var walls := s.get_node(^"Barriers").get_children()
	check(walls.size() >= 3, "校门外沥青路三面有挡墙")
	for w in walls:
		var shape := (w as CollisionShape3D).shape as BoxShape3D
		var p := (w as Node3D).global_position
		var r := Rect2(p.x - shape.size.x / 2, p.z - shape.size.z / 2, shape.size.x, shape.size.z)
		check(r.grow(0.05).intersects(APRON) and not r.grow(-0.05).intersects(APRON.grow(-0.05)),
			"挡墙 %s 贴着沥青路外沿、不占路面" % w.name)


static func _in_campus(r: Rect2) -> bool:
	for c in CAMPUS:
		var inner := c.grow(-0.3)
		if r.size == Vector2.ZERO:
			if inner.has_point(r.position):
				return true
		elif r.intersects(inner):
			return true
	return false


func test_night_lights_and_shadows() -> void:
	var level := add_node((load(LEVEL) as PackedScene).instantiate()) as GameLevel
	for i in 30:
		await tree.physics_frame
	var s := level.get_node_or_null(^"Surroundings") as Surroundings
	check(s != null, "demo 关卡实例化了外景")
	if s == null or level.lighting == null or level.lighting.env == null:
		return
	check(s.is_in_group(CampusLighting.NIGHT_GROUP), "外景在夜灯组里")
	check(not s.is_night(), "白天不亮灯")
	# 只有第一排沿街楼投影，远处的楼关掉投影
	var far := s.get_node(^"Buildings").get_children().filter(func(n): return n.get_meta(&"no_shadow", false))
	var near := s.get_node(^"Buildings").get_children().filter(func(n): return not n.get_meta(&"no_shadow", false))
	check(not far.is_empty() and not near.is_empty(), "有投影和不投影的楼（%d / %d）" % [near.size(), far.size()])
	if not far.is_empty():
		var gi := (far[0] as Node).find_children("*", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
		eq(gi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "远处的楼不投影")
	level.lighting.set_phase(&"night")
	check(s.is_night() and s.night_root.visible, "夜里外景亮灯")
	var lights := s.get_node(^"Night/StreetLights").get_children()
	check(lights.size() >= 10, "校园附近的路灯有聚光灯（%d 盏）" % lights.size())
	check(lights.all(func(l): return l is SpotLight3D and not (l as SpotLight3D).shadow_enabled), "路灯聚光灯不开阴影")
	check(s.get_node(^"Night/Windows").get_child_count() > 0, "居民楼有亮着的窗户")
	level.lighting.set_phase(&"day")
	check(not s.is_night(), "天亮关灯")
