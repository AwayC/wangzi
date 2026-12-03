extends Node3D
## 小卖部的交互由房主处理，商品和柜门状态同步给所有玩家。

const REACH := 2.1
const TARGET_LAYER := 1 << 19
const FREEZER_LEFT := &"freezer_left"
const FREEZER_RIGHT := &"freezer_right"

@onready var _furniture: Node3D = $"../Furniture"
@onready var _cooler: StaticBody3D = _furniture.get_node("DrinkCooler")
@onready var _freezer: StaticBody3D = _furniture.get_node("WindowFreezer")
var _targets: Dictionary = {}
var _opened: Dictionary = {}
var _motions: Dictionary = {}
var _door: Node3D
var _lids: Dictionary[StringName, Node3D]
var _lid_closed: Dictionary[StringName, Vector3]
var _focus_id := &""


func _ready() -> void:
	add_to_group(&"shop_interactions")
	_door = Node3D.new()
	_door.position = Vector3(-0.39, 0, 0.306)
	_cooler.add_child(_door)
	for part in ["Glass", "Handle"]:
		_cooler.get_node(part).reparent(_door)
	_add_target(&"cooler", _door, _cooler, Vector3(0.39, 1, 0), Vector3(0.81, 1.44, 0.09))

	_lids = {FREEZER_LEFT: _freezer.get_node("SlidingLid0"),
		FREEZER_RIGHT: _freezer.get_node("SlidingLid1")}
	for id in _lids:
		var lid := _lids[id]
		_lid_closed[id] = lid.position
		_add_target(id, lid, _freezer, Vector3.ZERO, Vector3(0.97, 0.08, 0.68))

	for fixture in _furniture.get_children():
		if not fixture is StaticBody3D:
			continue
		for product in fixture.find_children("*", "Node3D", true, false):
			if product.has_meta(&"product_id"):
				_add_product(product, fixture)


func _add_product(product: Node3D, fixture: StaticBody3D) -> void:
	var id := StringName("%s/%s" % [fixture.name, product.name])
	var bounds: AABB = product.get_meta(&"product_bounds")
	_add_target(id, product, fixture, bounds.get_center(), bounds.size.max(Vector3.ONE * 0.018))


func _add_target(id: StringName, node: Node3D, fixture: StaticBody3D, center: Vector3,
		size: Vector3) -> void:
	var area := Area3D.new()
	area.collision_layer = TARGET_LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = false
	area.set_meta(&"target_id", id)
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape_node.shape = box
	shape_node.position = center
	area.add_child(shape_node)
	node.add_child(area)
	_targets[id] = {"node": node, "fixture": fixture}


func update_focus(player: PlayerController) -> bool:
	_focus_id = _target_at(player, player.interaction_origin(), player.interaction_direction())
	return _focus_id != &""


## 描边描当前对准的商品 / 柜门（准星描边用）
func highlight_target() -> Node:
	return _targets[_focus_id].node if _targets.has(_focus_id) else null


func interact_prompt(_player: PlayerController) -> String:
	if not _targets.has(_focus_id):
		return ""
	if _focus_id == &"cooler" or _lids.has(_focus_id):
		var cabinet := "饮料柜" if _focus_id == &"cooler" else "冰柜"
		return ("关闭" if _opened.get(_focus_id, false) else "打开") + cabinet
	var target: Dictionary = _targets[_focus_id]
	var cabinet := _product_cabinet(target)
	if cabinet != &"" and not _opened.get(cabinet, false):
		return "先打开饮料柜" if cabinet == &"cooler" else "先打开冰柜"
	return "拾取 %s" % target.node.get_meta(&"product_name", "商品")


func interact(player: PlayerController) -> void:
	var origin := player.interaction_origin()
	var direction := player.interaction_direction()
	if multiplayer.is_server():
		_interact(player, origin, direction)
	else:
		_request_interaction.rpc_id(1, origin, direction)


@rpc("any_peer", "call_remote", "reliable")
func _request_interaction(origin: Vector3, direction: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var level := get_parent().get_parent().get_parent() as GameLevel
	var player := level.players.get_node_or_null("P%d" % multiplayer.get_remote_sender_id()) as PlayerController
	if player != null:
		_interact(player, origin, direction)


func _target_at(player: PlayerController, origin: Vector3, direction: Vector3) -> StringName:
	if not origin.is_finite() or not direction.is_finite():
		return &""
	if origin.distance_to(player.global_position + Vector3.UP) > 0.9:
		return &""
	if origin.distance_squared_to(_cooler.global_position) > 144.0:
		return &""
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction.normalized() * REACH)
	ray.collide_with_bodies = false
	ray.collide_with_areas = true
	ray.collision_mask = TARGET_LAYER
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return &""
	var id: StringName = hit.collider.get_meta(&"target_id", &"")
	if not _targets.has(id):
		return &""
	var target: Dictionary = _targets[id]
	ray.to = hit.position
	ray.collide_with_bodies = true
	ray.collide_with_areas = false
	ray.collision_mask = player.collision_mask
	ray.exclude = [player.get_rid(), target.fixture.get_rid()]
	if not space.intersect_ray(ray).is_empty():
		return &""
	return id


func _interact(player: PlayerController, origin: Vector3, direction: Vector3) -> void:
	var id := _target_at(player, origin, direction)
	if id == &"":
		return
	if id == &"cooler":
		_broadcast_open(id, not _opened.get(id, false))
		return
	if _lids.has(id):
		var other := FREEZER_RIGHT if id == FREEZER_LEFT else FREEZER_LEFT
		if _opened.get(other, false):
			_broadcast_open(other, false)
		elif not _motions.has(other) or not _motions[other].is_running():
			_broadcast_open(id, not _opened.get(id, false))
		return
	var cabinet := _product_cabinet(_targets[id])
	if cabinet != &"" and (not _opened.get(cabinet, false) or _motions[cabinet].is_running()):
		return
	if Net.is_online():
		_take_product.rpc(id, player.peer_id)
	else:
		_take_product(id, player.peer_id)


func _product_cabinet(target: Dictionary) -> StringName:
	if target.fixture == _cooler:
		return &"cooler"
	if target.fixture == _freezer:
		return FREEZER_LEFT if target.node.position.x < 0.0 else FREEZER_RIGHT
	return &""


func _broadcast_open(id: StringName, open: bool) -> void:
	if Net.is_online():
		_set_open.rpc(id, open)
	else:
		_set_open(id, open)


@rpc("authority", "call_local", "reliable")
func _set_open(cabinet: StringName, open: bool) -> void:
	_opened[cabinet] = open
	if _motions.has(cabinet):
		_motions[cabinet].kill()
	var motion := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motions[cabinet] = motion
	if cabinet == &"cooler":
		motion.tween_property(_door, "rotation:y", -1.75 if open else 0.0, 0.24)
	else:
		var direction := 1.0 if cabinet == FREEZER_LEFT else -1.0
		var offset := Vector3(direction * 1.01, 0.04, 0.0) if open else Vector3.ZERO
		motion.tween_property(_lids[cabinet], "position", _lid_closed[cabinet] + offset, 0.24)


@rpc("authority", "call_local", "reliable")
func _take_product(id: StringName, peer: int) -> void:
	var target: Dictionary = _targets.get(id, {})
	if target.is_empty():
		return
	_targets.erase(id)
	var product: Node3D = target.node
	var kind: StringName = product.get_meta(&"product_id")
	var display: String = product.get_meta(&"product_name", "商品")
	product.hide()
	product.queue_free()
	var level := get_parent().get_parent().get_parent() as GameLevel
	if level == null:
		return
	var player := level.players.get_node_or_null("P%d" % peer) as PlayerController
	if player != null:
		player.record_pickup(kind, display)
