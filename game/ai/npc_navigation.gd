class_name NpcNavigation
extends Node3D
## 校园导航（AI-01）：烘焙好的导航网格（tools/build_navmesh.gd → data/map/campus_navmesh.tres）+ 每扇门一条导航连接。
##
## 烘焙时门洞都塞了挡板，门两侧是分开的网格；这里在每个门洞放一条双向的 NavigationLink3D 把两边接起来。
## 门能不能过用导航层（navigation_layers）区分，NPC 的 NavigationAgent3D 按身份设层：
##   LAYER_WALK  普通地面（所有 NPC）
##   LAYER_DOOR  没上锁的门（关着也行，NPC 走到门口自己开）——所有 NPC
##   LAYER_KEY   上锁的门（天文社钥匙门、宵禁锁门）——只有保安（有全校钥匙）
## 锁死的门（小机房）、降下的卷帘门：连接关掉，谁都过不去。
## 门的锁状态会变（宵禁），每秒按门的当前状态刷新一次连接的层。
## 地图格子大小：导航网格按 CELL_SIZE 烘焙，运行时把导航地图设成同样的格子。

const MESH_PATH := "res://data/map/campus_navmesh.tres"
const CELL_SIZE := 0.1
const CELL_HEIGHT := 0.1
const AGENT_RADIUS := 0.3
const AGENT_HEIGHT := 1.75
## 能直接迈上去的高差（和玩家 step_height 0.32 差不多）
const AGENT_CLIMB := 0.35
const AGENT_SLOPE := 45.0

const LAYER_WALK := 1
const LAYER_DOOR := 2
const LAYER_KEY := 4
## 导航连接端点离门洞中心（墙中线）多远：挡板半厚 0.25 + 人半径 0.3 之外
const LINK_REACH := 0.75
## 烘焙时量门洞跳过的类型：小机房门建模里就是关死的铁门；走廊出口没门，网格本来就连着
const BAKE_SKIP := ["small_lab", "corridor_exit"]

## 门 → 它的导航连接
var links := {}
## 卷帘门（没有 Door 节点，只有门位标记）→ 导航连接；卷帘门降下后（IA-05）调 set_shutter_down 关掉
var shutters := {}
var region: NavigationRegion3D
var _doors: Array = []
var _refresh := 0.0


## 烘焙用的导航网格参数（烘焙工具和测试共用）
static func make_navmesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.cell_size = CELL_SIZE
	nm.cell_height = CELL_HEIGHT
	nm.agent_radius = AGENT_RADIUS
	nm.agent_height = AGENT_HEIGHT
	nm.agent_max_climb = AGENT_CLIMB
	nm.agent_max_slope = AGENT_SLOPE
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.region_min_size = 1.0
	return nm


## 烘焙时要挡住的门洞（门 + 卷帘门）；不挡返回空
static func doorway(space: PhysicsDirectSpaceState3D, marker: Node3D) -> Dictionary:
	return DoorBuilder.probe(space, marker, BAKE_SKIP, 6.0)


## 在关卡里放导航网格和门的连接；doors 是 DoorBuilder 生成的门
func build(level: Node3D, doors: Array) -> void:
	name = "Navigation"
	var map := level.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, CELL_HEIGHT)
	region = NavigationRegion3D.new()
	region.name = "Campus"
	region.navigation_layers = LAYER_WALK
	if ResourceLoader.exists(MESH_PATH):
		region.navigation_mesh = load(MESH_PATH)
	else:
		push_warning("NpcNavigation: 没有导航网格 %s，先跑 tools/build_navmesh.gd" % MESH_PATH)
	add_child(region)
	_doors = doors
	for d in doors:
		var link := NavigationLink3D.new()
		link.name = "Link_" + String((d as Node).name)
		link.bidirectional = true
		var door := d as Door
		var f: Vector3 = door.facing
		link.start_position = f * LINK_REACH
		link.end_position = -f * LINK_REACH
		add_child(link)
		link.global_position = door.global_position + Vector3.UP * 0.05
		links[door] = link
	_add_shutter_links(level)
	_refresh_links()
	Log.info("Navigation", "导航网格 %s，门连接 %d 条，卷帘门连接 %d 条" % [
		"已加载" if region.navigation_mesh != null else "缺失", links.size(), shutters.size()])


## 卷帘门：烘焙时门洞也堵上了（降下后要切断通行），这里加连接；升着时谁都能过
func _add_shutter_links(level: Node3D) -> void:
	var space := level.get_world_3d().direct_space_state
	var markers: Array = level.get_tree().get_nodes_in_group(&"doors").filter(
		func(m): return m is Node3D and level.is_ancestor_of(m) and String(m.get_meta("type", "")) == "chain_shutter")
	markers.sort_custom(func(a, b): return String(level.get_path_to(a)) < String(level.get_path_to(b)))
	for m in markers:
		var plan := doorway(space, m as Node3D)
		if plan.is_empty():
			continue
		var link := NavigationLink3D.new()
		link.name = "Shutter_" + String((m as Node).name)
		link.bidirectional = true
		var f: Vector3 = plan.facing
		link.start_position = f * LINK_REACH
		link.end_position = -f * LINK_REACH
		link.navigation_layers = LAYER_DOOR
		add_child(link)
		link.global_position = (plan.center as Vector3) + Vector3.UP * 0.05
		shutters[m] = link


## 卷帘门降下 / 升起（IA-05 调）：降下时这条路谁都过不去
func set_shutter_down(marker: Node3D, down: bool) -> void:
	if shutters.has(marker):
		(shutters[marker] as NavigationLink3D).enabled = not down


## 按门位 lock（"curfew_22" / "curfew_23"）一起降下 / 升起（时间轴调），返回动了几道
func set_shutters(lock: String, down: bool) -> int:
	var n := 0
	for m in shutters:
		if is_instance_valid(m) and String((m as Node).get_meta("lock", "")) == lock:
			set_shutter_down(m, down)
			n += 1
	return n


func is_shutter_down(marker: Node3D) -> bool:
	return shutters.has(marker) and not (shutters[marker] as NavigationLink3D).enabled


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 1.0
		_refresh_links()


func _refresh_links() -> void:
	for door: Door in links:
		var link: NavigationLink3D = links[door]
		var layers := door_layers(door)
		link.enabled = layers != 0
		if layers != 0:
			link.navigation_layers = layers


## 这扇门放在哪个导航层（0 = 谁都过不去）
static func door_layers(door: Door) -> int:
	if door.lock == "key_small_lab":
		return 0
	if door.locked or door.lock == "key_astronomy":
		return LAYER_KEY
	return LAYER_DOOR


## 关卡里的导航（GameLevel 生成），找不到返回 null
static func of(level: Node) -> NpcNavigation:
	return level.get_node_or_null(^"Navigation") as NpcNavigation
