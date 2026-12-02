class_name Seating
extends Node3D
## 从关卡中实际使用的家具模型生成座位。房主负责占座和起身位置，同一座位只能坐一个人。
## 马桶（素材库厕所隔间 ce_suo_*.glb）也是座位：提示"上厕所"，坐上去播坐马桶的动作（StudentModel.Stance.TOILET），
## 起身提示"冲水"，起身时两端各自播冲水效果和音效（ToiletFlush）。

## 马桶座位：隔间本地 (0.25, 0, 0)（碗的中后部）、人朝隔间本地 -X（朝门）；座圈高 0.53 m，屁股陷进去一点按 0.47 算
## （玩家原点因此在地面上方 0.20 m，和 build_student_anims.gd 的 TOILET_ROOT_LIFT 一致）
const TOILET_SEAT_AT := Vector3(0.25, 0, 0)
const TOILET_SURFACE := 0.47

const REACH := 2.4

class Seat extends Area3D:
	var seating: Seating
	var index: int
	var occupant := 0
	var surface_height: float
	var prop: Node3D
	## 座位相对家具的变换（家具被推走时座位跟着走，见 follow_prop）
	var local_xf: Transform3D
	## 座位种类：&"" 普通座位，&"toilet" 马桶
	var kind := &""

	## 坐上去后的姿势
	func sit_stance() -> int:
		return StudentModel.Stance.TOILET if kind == &"toilet" else StudentModel.Stance.SIT

	## 坐着时左下角的起身提示
	func leave_prompt() -> String:
		return "冲水" if kind == &"toilet" else "起身"

	## 描边描整件家具
	func highlight_target() -> Node:
		return prop

	func interact_available(_player: PlayerController) -> bool:
		return occupant == 0

	func interact_prompt(player: PlayerController) -> String:
		if not seating._in_reach(player, self) or prop.get_meta(&"being_pushed", false):
			return ""
		if kind == &"toilet":
			return "有人在用" if occupant != 0 else "上厕所"
		return "有人坐着" if occupant != 0 else "坐下"

	func interact(player: PlayerController) -> void:
		seating.interact(player, index)


var _players: Node3D
var _seats: Array[Seat] = []
var _occupied: Dictionary[int, Seat] = {}
var _entered_from: Dictionary[int, Vector3] = {}


func build(level: Node3D, players: Node3D) -> void:
	_players = players
	multiplayer.peer_disconnected.connect(_release_peer)
	var furniture := level.find_children("*", "Node3D", true, false)
	furniture.sort_custom(func(a, b): return String(level.get_path_to(a)) < String(level.get_path_to(b)))
	for prop: Node3D in furniture:
		match prop.scene_file_path.get_file():
			"chair_student.glb":
				_add_seat(prop, Vector3(0, 0, -0.01), 0.457, 0.0, Vector3(0.43, 0.86, 0.43))
			"reading_sofa.glb":
				for x in [-0.35, 0.35]:
					_add_seat(prop, Vector3(x, 0, -0.015), 0.39, 0.0, Vector3(0.73, 0.83, 0.78))
			"ce_suo_left.glb", "ce_suo_mid.glb", "ce_suo_right.glb":
				var seat := _add_seat(prop, TOILET_SEAT_AT, TOILET_SURFACE, PI / 2.0, Vector3(0.54, 0.95, 0.72))
				seat.kind = &"toilet"
				ToiletFlush.of(prop)
			"canteen_table.glb":
				for z in [-0.61, 0.61]:
					for x in [-0.4, 0.4]:
						_add_seat(prop, Vector3(x, 0, z), 0.46, PI if z < 0 else 0.0, Vector3(0.8, 0.78, 0.39))
		if prop.name.begins_with("CampusBench") and prop is MeshInstance3D:
			_add_bench_collision(prop)
			for x in [-0.45, 0.45]:
				_add_seat(prop, Vector3(x, 0, 0), 0.48, 0.0, Vector3(0.90, 0.91, 0.53))
	Log.info("Seating", "生成座位 %d 个" % _seats.size())


func _add_seat(prop: Node3D, at: Vector3, height: float, yaw: float, size: Vector3) -> Seat:
	var seat := Seat.new()
	seat.index = _seats.size()
	seat.name = "Seat%03d" % seat.index
	seat.seating = self
	seat.surface_height = height
	seat.prop = prop
	seat.monitoring = false
	seat.monitorable = false
	seat.collision_mask = 0
	seat.add_to_group(&"interactable")
	seat.add_child(_box_shape(size, Vector3.UP * size.y * 0.5))
	add_child(seat)
	seat.global_transform = Transform3D(prop.global_basis.orthonormalized() * Basis(Vector3.UP, yaw), prop.to_global(at))
	seat.local_xf = prop.global_transform.affine_inverse() * seat.global_transform
	_seats.append(seat)
	return seat


## 家具被移动后（Pushable）把它上面的座位挪过去
func follow_prop(prop: Node3D) -> void:
	for seat in _seats:
		if seat.prop == prop:
			seat.global_transform = prop.global_transform * seat.local_xf


## 这件家具上有没有人坐着
func prop_occupied(prop: Node3D) -> bool:
	for seat in _seats:
		if seat.prop == prop and seat.occupant != 0:
			return true
	return false


func _add_bench_collision(prop: Node3D) -> void:
	var body := StaticBody3D.new()
	body.add_child(_box_shape(Vector3(1.8, 0.48, 0.48), Vector3(0, 0.24, 0)))
	body.add_child(_box_shape(Vector3(1.8, 0.39, 0.06), Vector3(0, 0.685, 0.22)))
	prop.add_child(body)


func _box_shape(size: Vector3, center: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = center
	return node


func interact(player: PlayerController, index: int) -> void:
	if Net.is_online() and not Net.is_host():
		_request.rpc_id(1, index)
	else:
		_handle_request(player, index)


@rpc("any_peer", "reliable")
func _request(index: int) -> void:
	if Net.is_host():
		var player := _player(multiplayer.get_remote_sender_id())
		if player != null:
			_handle_request(player, index)


func _handle_request(player: PlayerController, index: int) -> void:
	if index < 0 or index >= _seats.size():
		return
	var seat := _seats[index]
	var peer := player.peer_id
	if seat.occupant == peer:
		var exit := _standing_position(player, seat)
		if exit.is_finite():
			_publish(peer, -1, exit)
		return
	if seat.occupant != 0 or _occupied.has(peer) or player.is_sitting():
		return
	if not _in_reach(player, seat):
		return
	_entered_from[peer] = player.global_position
	_publish(peer, index, Vector3.ZERO)


func _in_reach(player: PlayerController, seat: Seat) -> bool:
	return player.global_position.distance_to(seat.global_position) <= REACH \
		and absf(player.global_position.y - seat.global_position.y) <= 0.75


func _standing_position(player: PlayerController, seat: Seat) -> Vector3:
	var space := get_world_3d().direct_space_state
	var at := seat.global_position
	var candidates: Array[Vector3] = [_entered_from[player.peer_id]]
	for dist in [0.8, 1.25, 1.7]:
		for direction in [Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK]:
			candidates.append(seat.to_global(direction * dist))
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, player.collision_mask, [player.get_rid()])
	for candidate in candidates:
		var ground := Vector3(candidate.x, at.y, candidate.z)
		ray.from = ground + Vector3.UP * 0.32
		ray.to = ground - Vector3.UP * 0.28
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.7:
			continue
		var exit: Vector3 = hit.position + Vector3.UP * 0.02
		if not player.can_stand_at(exit):
			continue
		# 从椅背和桌面上方检查，避免起身落到隔墙另一侧。
		ray.from = at + Vector3.UP
		ray.to = exit + Vector3.UP
		if space.intersect_ray(ray).is_empty():
			return exit
	return Vector3.INF


func _player(peer: int) -> PlayerController:
	return _players.get_node_or_null("P%d" % peer) as PlayerController


func _publish(peer: int, index: int, exit: Vector3) -> void:
	if Net.is_online():
		_apply.rpc(peer, index, exit)
	else:
		_apply(peer, index, exit)


@rpc("authority", "call_local", "reliable")
func _apply(peer: int, index: int, exit: Vector3) -> void:
	var player := _player(peer)
	if index >= 0:
		var seat := _seats[index]
		seat.occupant = peer
		_occupied[peer] = seat
		if player != null:
			player.sit_on_furniture(seat, seat.surface_height)
	elif _occupied.has(peer):
		if _occupied[peer].kind == &"toilet":
			var flush := ToiletFlush.of(_occupied[peer].prop)
			if flush != null:
				flush.flush()
		_occupied[peer].occupant = 0
		_occupied.erase(peer)
		_entered_from.erase(peer)
		if player != null:
			player.leave_furniture_seat(exit)


func _release_peer(peer: int) -> void:
	if Net.is_host() and _occupied.has(peer):
		_publish(peer, -1, _entered_from[peer])
