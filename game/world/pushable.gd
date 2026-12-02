class_name Pushable
extends Node3D
## 带轮子能推的家具（天文社电脑桌，见关卡文档 4.6）。
##
## 家具根节点上 meta "pushable" = true 的就能推；meta "push_with"（NodePath 数组，相对家具根节点）是一起移动的东西（如配套的椅子）。
## 关卡加载时 build_all 给每件生成一个控制节点（关卡的 Pushables 下，两端路径一致）。
## 玩法：站在家具某一边、准星对准它，提示"推电脑桌"；按 E 抓住：人挪到这条边的正中、面朝家具，切换成推的姿势（StudentModel.Stance.PUSH）；
## 之后只能往面朝的方向推（只认 W，不能后退、横移、转身，鼠标只转头），速度很慢、起步要慢慢加速；
## 被墙、别的家具、另一名玩家挡住时人也走不动；再按 E 放开。站不下人的那一边（如椅子那边）不能推。
## 椅子上有人坐着时不能推，正在推的家具不能坐。
## 联机：谁在推由房主决定（同一时间只有一个人推）；推的人本机移动家具，并把位置发给对方；放开时房主广播最终位置。
## 家具带 meta "wifi" = true 时，推的时候左下角提示显示这里的学校 WiFi 信号（WifiSignal）。

const META := &"pushable"
const META_WITH := &"push_with"
## 推的速度（米/秒）和起步加速度（米/秒²）：家具重，起步慢
const PUSH_SPEED := 0.7
const PUSH_ACCEL := 1.2
## 停下的减速度：松开 W 很快停住
const PUSH_BRAKE := 4.0
## 抓住时人离家具边缘的距离（人的中心到边，两手正好按在边上）
const STANDOFF := 0.45
const REACH := 2.4
## 发给对方的频率（次 / 秒）
const SEND_RATE := 20.0

## 被推的家具根节点
var prop: Node3D
## 一起移动的节点（椅子等）
var riders: Array[Node3D] = []
## 正在推的玩家 peer id，0 = 没人推
var pusher := 0

var _rider_local: Array[Transform3D] = []
var _bodies: Array[PhysicsBody3D] = []
var _seating: Seating
var _players: Node3D
var _level: Node
var _grab := Vector3.ZERO
var _send_left := 0.0
var _remote_target := Vector3.INF
## 家具碰撞盒（家具本地，水平方向）的中心和半尺寸
var _box_center := Vector3.ZERO
var _box_half := Vector2(0.5, 0.5)


## 描边描整件家具
func highlight_target() -> Node:
	return prop


func interact_available(player: Node) -> bool:
	return pusher == 0 and not _occupied() and _side_free(player)


func interact_prompt(player: Node) -> String:
	if not _in_reach(player):
		return ""
	if pusher != 0:
		return "有人在推"
	if _occupied():
		return "有人坐着"
	if not _side_free(player):
		return ""  # 站不下人的那一边（椅子那边）不提示
	return "推%s" % _display_name()


## 玩家站在家具哪一边：返回这条边朝外的法线（世界，水平单位向量）
func side_normal(player: Node) -> Vector3:
	var p := prop.global_transform.affine_inverse() * (player.global_position as Vector3) - _box_center
	var dx := absf(p.x) - _box_half.x
	var dz := absf(p.z) - _box_half.y
	var n := Vector3(signf(p.x), 0, 0) if dx > dz else Vector3(0, 0, signf(p.z))
	if n == Vector3.ZERO:
		n = Vector3(0, 0, 1)
	var w := prop.global_basis * n
	w.y = 0.0
	return w.normalized()


## 抓住这一边时人站的位置（地面高度用人现在的）和朝向（面朝家具）
func grab_transform(player: Node) -> Transform3D:
	var n := side_normal(player)
	var nl := prop.global_basis.inverse() * n
	var half := _box_half.x if absf(nl.x) > absf(nl.z) else _box_half.y
	var c := prop.global_transform * _box_center
	var at := c + n * (half + STANDOFF)
	at.y = (player.global_position as Vector3).y
	return Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), at)


## 这一边站得下人（椅子那边站不下）
func _side_free(player: Node) -> bool:
	return player.can_stand_at(grab_transform(player).origin)


## 推的时候左下角的提示
func push_prompt(_player: Node) -> String:
	var t := "放开%s" % _display_name()
	if prop.get_meta(&"wifi", false):
		t += "　·　WiFi %s" % WifiSignal.describe(wifi_strength())
	return t


## 家具（电脑）所在位置的学校 WiFi 信号 0~1
func wifi_strength() -> float:
	return WifiSignal.strength(_level, prop.global_position)


func _display_name() -> String:
	return String(prop.get_meta(&"push_name", "桌子"))


func interact(player: Node) -> void:
	_request(player, true)


## 放开（推的人按 E）
func release(player: Node) -> void:
	_request(player, false)


func _request(player: Node, grab: bool) -> void:
	if not Net.is_online() or Net.is_host():
		_handle(player, grab, prop.global_position)
	else:
		_rpc_request.rpc_id(1, grab, prop.global_position)


@rpc("any_peer", "reliable")
func _rpc_request(grab: bool, at: Vector3) -> void:
	if not Net.is_host():
		return
	var player := _players.get_node_or_null("P%d" % multiplayer.get_remote_sender_id())
	if player != null:
		_handle(player, grab, at)


## 房主判定：抓住要没人推、椅子上没人、够得着；放开只有推的人能放（at = 推的人那边的最终位置）
func _handle(player: Node, grab: bool, at: Vector3) -> void:
	var peer: int = player.peer_id
	if grab:
		if pusher != 0 or _occupied() or not _in_reach(player) or player.is_sitting():
			return
		_publish(peer, prop.global_position)
	elif pusher == peer:
		_publish(0, at)


func _publish(peer: int, at: Vector3) -> void:
	if Net.is_online():
		_rpc_set_pusher.rpc(peer, at)
	else:
		_rpc_set_pusher(peer, at)


@rpc("authority", "call_local", "reliable")
func _rpc_set_pusher(peer: int, at: Vector3) -> void:
	var old := _player(pusher)
	if old != null:
		_set_exceptions(old, false)
		if old.get(&"pushing") == self:
			old.stop_pushing()
	_move_to(at)
	_remote_target = Vector3.INF
	pusher = peer
	prop.set_meta(&"being_pushed", peer != 0)
	for r in riders:
		r.set_meta(&"being_pushed", peer != 0)
	var p := _player(peer)
	if p != null:
		_set_exceptions(p, true)
		if p.is_local():
			var xf := grab_transform(p)
			p.start_pushing(self, xf)
			_grab = prop.global_position - xf.origin
			_grab.y = 0.0


## 推的人本机每个物理帧调用（玩家移动之后）：家具跟到"人 + 抓住时的相对位置"，被挡住就把人退回去
func follow(player: CharacterBody3D, delta: float) -> void:
	var want := player.global_position + _grab
	var motion := want - prop.global_position
	motion.y = 0.0
	if motion.length() < 0.0005:
		return
	# 只往前推：被挡住就停住（不沿墙滑），人退回到推不动的地方
	var moved := _sweep(Vector3.ZERO, motion)
	_move_to(prop.global_position + moved)
	var back := motion - moved
	if back.length() > 0.0005:
		player.move_and_collide(-back)
	_send_left -= delta
	if Net.is_online() and _send_left <= 0.0:
		_send_left = 1.0 / SEND_RATE
		_rpc_pose.rpc(prop.global_position)


## 家具和椅子一起从当前位置 + from 平移 motion，返回能走多远（取被挡得最早的那个）
func _sweep(from: Vector3, motion: Vector3) -> Vector3:
	var dir := motion.normalized()
	var best := motion.length()
	for b in _bodies:
		var col := KinematicCollision3D.new()
		if b.test_move(b.global_transform.translated(from), motion, col, 0.001):
			# 贴着墙时 test_move 会先把碰撞体推出来，这段位移也算在 travel 里、方向可能朝后或朝侧面；
			# 只认沿推动方向的分量，否则每帧都会往墙里多挤一点
			var along := maxf(col.get_travel().dot(dir), 0.0)
			best = minf(best, along)
	return dir * best


@rpc("any_peer", "unreliable_ordered")
func _rpc_pose(at: Vector3) -> void:
	if multiplayer.get_remote_sender_id() != pusher or pusher == 0:
		return
	_remote_target = at


func _physics_process(delta: float) -> void:
	if _remote_target.is_finite():
		var p := prop.global_position.lerp(_remote_target, clampf(15.0 * delta, 0.0, 1.0))
		_move_to(p)


func _move_to(at: Vector3) -> void:
	prop.global_position = at
	for i in riders.size():
		riders[i].global_transform = prop.global_transform * _rider_local[i]
	if _seating != null:
		for r in riders:
			_seating.follow_prop(r)
		_seating.follow_prop(prop)


## 推的人和家具、椅子之间不碰撞（人贴着桌子站，桌子跟着人走）
func _set_exceptions(player: Node, on: bool) -> void:
	var pb := player as PhysicsBody3D
	for b in _bodies:
		if on:
			b.add_collision_exception_with(pb)
			pb.add_collision_exception_with(b)
		else:
			b.remove_collision_exception_with(pb)
			pb.remove_collision_exception_with(b)


func _occupied() -> bool:
	if _seating == null:
		return false
	for r in riders:
		if _seating.prop_occupied(r):
			return true
	return _seating.prop_occupied(prop)


func _in_reach(player: Node) -> bool:
	var pp: Vector3 = player.global_position
	var d := Vector2(pp.x - prop.global_position.x, pp.z - prop.global_position.z).length()
	return d <= REACH and absf(pp.y - prop.global_position.y) <= 0.75


func _player(peer: int) -> PlayerController:
	if peer == 0 or _players == null:
		return null
	return _players.get_node_or_null("P%d" % peer) as PlayerController


func _release_peer(peer: int) -> void:
	if Net.is_host() and peer == pusher:
		_publish(0, prop.global_position)


func setup(p_prop: Node3D, level: Node, seating: Seating, players: Node3D) -> void:
	prop = p_prop
	_level = level
	_seating = seating
	_players = players
	for path in prop.get_meta(META_WITH, []):
		var r := prop.get_node_or_null(path) as Node3D
		if r != null:
			riders.append(r)
			_rider_local.append(prop.global_transform.affine_inverse() * r.global_transform)
	_measure_box()
	for n in [prop] + riders:
		for b in (n as Node).find_children("*", "PhysicsBody3D", true, false):
			_bodies.append(b as PhysicsBody3D)
			(b as PhysicsBody3D).collision_mask |= Door.COLLISION_LAYER  # 推的时候门扇也挡
	# 家具自己的几块碰撞体之间不互相挡
	for a in _bodies:
		for b in _bodies:
			if a != b:
				a.add_collision_exception_with(b)
	# 准星对准家具（不是椅子：椅子是座位）时交互
	for b in prop.find_children("*", "PhysicsBody3D", true, false):
		b.set_meta(&"interact_target", self)
	add_to_group(&"interactable", true)
	multiplayer.peer_disconnected.connect(_release_peer)


## 家具自己的碰撞盒（不含椅子）在家具本地空间的水平范围
func _measure_box() -> void:
	var box := AABB()
	var first := true
	var inv := prop.global_transform.affine_inverse()
	for cs in prop.find_children("*", "CollisionShape3D", true, false):
		var shape := (cs as CollisionShape3D).shape
		if shape == null:
			continue
		var b: AABB = (inv * (cs as Node3D).global_transform) * shape.get_debug_mesh().get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		_box_center = box.get_center()
		_box_center.y = 0.0
		_box_half = Vector2(box.size.x, box.size.z) / 2.0


## 找出 level 下全部能推的家具并生成控制节点
static func build_all(level: Node3D, seating: Seating, players: Node3D) -> Array[Pushable]:
	var found: Array[Node3D] = []
	for n in level.find_children("*", "Node3D", true, false):
		if n.get_meta(META, false):
			found.append(n)
	found.sort_custom(func(a, b): return String(level.get_path_to(a)) < String(level.get_path_to(b)))
	var root := Node3D.new()
	root.name = "Pushables"
	level.add_child(root)
	var out: Array[Pushable] = []
	for i in found.size():
		var p := Pushable.new()
		p.name = "Pushable%d" % i
		root.add_child(p)
		p.setup(found[i], level, seating, players)
		out.append(p)
	Log.info("Pushable", "能推的家具 %d 件" % out.size())
	return out
