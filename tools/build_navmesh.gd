extends SceneTree
## 烘焙校园导航网格（AI-01）→ res://data/map/campus_navmesh.tres。校园、分区场景改了之后要重跑。
## 用法: $G --headless --path . --script res://tools/build_navmesh.gd
##
## 来源：demo 关卡的校园底图 + 各分区场景里的静态碰撞体（墙、楼梯斜坡、家具……）。
## 门洞：烘焙时每个门位（DoorBuilder 能量出门洞的，加上卷帘门）都临时塞一块挡板，所以门两侧是分开的两块网格；
## 运行时由 NpcNavigation 在每扇门上放一条导航连接（NavigationLink3D），门能不能过由连接的开关和导航层决定。
## 敞开的走廊出口（corridor_exit）不挡。

const OUT := "res://data/map/campus_navmesh.tres"
const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
## 门洞挡板厚度（墙厚约 0.24）
const BLOCK_THICK := 0.5

var _root: Node3D
## NpcNavigation 用到 autoload（Log），工具脚本 _init 阶段不能直接引用，运行时再加载
var _nav: GDScript


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_nav = load("res://game/ai/npc_navigation.gd")
	# 只要校园和分区（不走 GameLevel 的 _ready：不生成门扇、玩家）
	var level: Node3D = (load(LEVEL) as PackedScene).instantiate()
	_root = Node3D.new()
	_root.name = "NavBake"
	get_root().add_child(_root)
	for c in level.get_children():
		level.remove_child(c)
		_root.add_child(c)
	level.free()
	for i in 3:
		await physics_frame
	var blockers := _block_doorways()
	await physics_frame
	var nm: NavigationMesh = _nav.make_navmesh()
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, _root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var ms := Time.get_ticks_msec() - t0
	var err := ResourceSaver.save(nm, OUT)
	print("RESULT %s %s polygons=%d vertices=%d doorways=%d bake=%.1fs" % [
		"OK" if err == OK else "ERR %d" % err, OUT, nm.get_polygon_count(), nm.get_vertices().size(), blockers, ms / 1000.0])
	quit(0 if err == OK else 1)


## 在每个门洞塞挡板，返回挡了几个
func _block_doorways() -> int:
	var space := _root.get_world_3d().direct_space_state
	var body := StaticBody3D.new()
	body.name = "DoorwayBlockers"
	_root.add_child(body)
	var n := 0
	for m in get_nodes_in_group(&"doors"):
		if not (m is Node3D) or not _root.is_ancestor_of(m):
			continue
		var plan: Dictionary = _nav.doorway(space, m as Node3D)
		if plan.is_empty():
			continue
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(plan.width + 0.1, 2.4, BLOCK_THICK)
		cs.shape = box
		var along: Vector3 = plan.along
		cs.transform = Transform3D(Basis(Vector3.UP, atan2(-along.z, along.x)), plan.center + Vector3.UP * 1.2)
		body.add_child(cs)
		n += 1
	return n
