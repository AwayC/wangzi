class_name DoorBuilder
extends RefCounted
## 按门位标记生成可开关的门（Door）。
##
## 门位标记：doors 组里的 Marker3D（校园底图 campus.tscn 的 Doors 下，由 tools/build_campus.gd 按
## data/map/campus_doors.json 生成；分区场景里也可以自己放），meta：type / facing / lock，可选 open_angle 限位角度。
## 标记位置在门洞中心的地面、墙体中线上。
## 标记里没有门洞尺寸，这里往门洞两侧和上方打射线量出来：两侧打到墙 = 门洞宽，上方打到过梁 = 门洞高。
## 量不出来（两侧有一边没墙，说明是敞开通道）或尺寸不像门的，不做门。
## 两端（联机）按同样的标记顺序、同样的几何算出同样的结果，节点名一致，RPC 能对上。

## 不做成平开门的类型：卷帘门另做（IA-05）；小机房门在建模里就是一扇关死的铁门（带碰撞，留给撬锁玩法 LV-08）；corridor_exit 是没有门的走廊出口（只做标记）
const SKIP_TYPES := ["chain_shutter", "small_lab", "corridor_exit"]
const FACING := {"south": Vector3(0, 0, 1), "north": Vector3(0, 0, -1), "east": Vector3(1, 0, 0), "west": Vector3(-1, 0, 0)}
const PROBE_Y := 1.0
const PROBE_RANGE := 2.2
const MIN_W := 0.6
const MAX_W := 3.2
const MIN_H := 1.8


## 在 parent 下生成全部门，返回生成的门。调用前场景里的碰撞体要已经进入物理空间（等一个物理帧）。
static func build_all(parent: Node3D) -> Array[Door]:
	var space := parent.get_world_3d().direct_space_state
	var markers: Array = parent.get_tree().get_nodes_in_group("doors").filter(func(n): return n is Node3D and parent.is_ancestor_of(n))
	markers.sort_custom(func(a, b): return String(parent.get_path_to(a)) < String(parent.get_path_to(b)))
	var plans: Array = []
	for m in markers:
		var plan := probe(space, m as Node3D)
		if not plan.is_empty():
			plans.append(plan)
	var root := Node3D.new()
	root.name = "Doors"
	parent.add_child(root)
	var out: Array[Door] = []
	for i in plans.size():
		var p: Dictionary = plans[i]
		var d := Door.new()
		d.name = "Door%03d" % i
		d.door_type = p.type
		d.lock = p.lock
		d.facing = p.facing
		d.width = p.width
		d.height = p.height
		d.open_angle_limit = p.open_angle_limit
		root.add_child(d)
		d.build(p.center, p.along)
		out.append(d)
	Log.info("Door", "生成门 %d 扇（门位标记 %d 个）" % [out.size(), markers.size()])
	return out


## 量门洞；不该做门时返回空字典。skip：跳过的门位类型（导航烘焙要量卷帘门，传别的表）
static func probe(space: PhysicsDirectSpaceState3D, m: Node3D, skip: Array = SKIP_TYPES, max_w := MAX_W) -> Dictionary:
	var type := String(m.get_meta("type", ""))
	if skip.has(type):
		return {}
	var facing: Vector3 = FACING.get(String(m.get_meta("facing", "south")), Vector3(0, 0, 1))
	var along := Vector3(facing.z, 0, -facing.x).normalized()
	var base := m.global_position
	var o := base + Vector3.UP * PROBE_Y
	var dp := _ray(space, o, o + along * PROBE_RANGE)
	var dn := _ray(space, o, o - along * PROBE_RANGE)
	if dp < 0.0 or dn < 0.0:
		return {}
	var width := dp + dn
	var center := base + along * ((dp - dn) / 2.0)
	var up := _ray(space, center + Vector3.UP * 0.3, center + Vector3.UP * 4.5)
	if up < 0.0:
		return {}
	var height := up + 0.3
	if width < MIN_W or width > max_w or height < MIN_H:
		return {}
	return {"type": type, "lock": String(m.get_meta("lock", "")), "facing": facing, "along": along,
		"center": center, "width": width, "height": minf(height, 2.6),
		"open_angle_limit": float(m.get_meta("open_angle", 180.0))}


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var r := space.intersect_ray(q)
	return -1.0 if r.is_empty() else from.distance_to(r.position)
