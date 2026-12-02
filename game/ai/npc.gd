class_name Npc
extends CharacterBody3D
## AI 角色（保安、班主任、AI 学生）的身体：外观（StudentModel，按 rig_id 选骨架）、导航移动、过门、联机同步。
## 行为由子节点 StateMachine（Brain）里的 NpcState 决定，感知由 NpcPerception（Senses）提供。
##
## 联机：房主权威。两端按同样的顺序、同样的名字生成同样的 NPC（NpcDirector），只有房主跑状态机和移动，
## 位置、朝向、速度、姿势通过 MultiplayerSynchronizer 同步给客户端，客户端只把同步来的状态喂给模型。
##
##   npc.move_to(目标, run)   走 / 跑到目标（导航网格寻路，路上关着的门自己开）
##   npc.stop()
##   npc.face(点)             原地转向某点
##   signal arrived           到达目标
## 过门：寻路路线经过门的导航连接时（NavigationAgent3D.link_reached），门关着就先开门（房主端 Door.set_open），
## 等门开了再走过去。能不能走这扇门由导航层决定（见 NpcNavigation）。

signal arrived

## 角色种类：&"guard" 保安、&"teacher" 班主任、&"student" AI 学生
@export var kind := &"guard"
@export var walk_speed := 1.4
@export var run_speed := 3.6
@export var turn_speed := 8.0
## 能直接迈上去的台阶高度（和导航网格的 agent_max_climb 一致）
const STEP_HEIGHT := 0.35
## 往前看多远有没有关着的门
const DOOR_LOOK := 1.1

var model: StudentModel
var agent: NavigationAgent3D
var brain: StateMachine
var senses: NpcPerception

# ---- 同步给客户端的状态
var net_speed := 0.0
var net_stance := StudentModel.Stance.STAND

var _moving := false
var _run := false
var _target := Vector3.ZERO
## 卡住检测：一段时间内几乎没挪动
var _stuck_t := 0.0
var _stuck_from := Vector3.ZERO
var _repaths := 0
var _wait_path := 0.0
var _face_target := Vector3.INF
var _door_wait: Door = null
var _door_wait_left := 0.0
## 正在穿过门的导航连接：从入口直线走到出口（门槛、门洞里的小高差不靠物理碰撞），INF = 没在穿
var _link_from := Vector3.INF
var _link_to := Vector3.INF
var _gravity := 12.0


func _init() -> void:
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)


func _ready() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = NpcNavigation.AGENT_RADIUS
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	model = StudentModel.new()
	model.name = "Model"
	model.rig_id = &"student" if kind == &"student" else kind
	add_child(model)
	agent = NavigationAgent3D.new()
	agent.name = "Agent"
	agent.radius = NpcNavigation.AGENT_RADIUS
	agent.height = NpcNavigation.AGENT_HEIGHT
	# 拐角点要真的走到才算过（太大会跳过拐角、直线切过墙角卡住，例如穿过卷帘门后接楼梯口）
	agent.path_desired_distance = 0.25
	# 导航网格烘出来比地面高约 0.2 m（格子高度取整），路线点按这个往下挪，"走到了"才按脚下算
	agent.path_height_offset = 0.2
	agent.target_desired_distance = 0.35
	agent.path_max_distance = 2.0
	agent.navigation_layers = layers_for(kind)
	add_child(agent)
	agent.link_reached.connect(_on_link_reached)
	agent.navigation_finished.connect(_on_navigation_finished)
	_setup_sync()


## 这种 NPC 能走哪些导航层：保安有全校钥匙，能过上锁的门
static func layers_for(npc_kind: StringName) -> int:
	var l := NpcNavigation.LAYER_WALK | NpcNavigation.LAYER_DOOR
	if npc_kind == &"guard":
		l |= NpcNavigation.LAYER_KEY
	return l


## 本机是不是负责算这个 NPC（单机或房主）
func is_authority() -> bool:
	return not Net.is_online() or Net.is_host()


func move_to(target: Vector3, run := false) -> void:
	_target = target
	agent.target_position = target
	_moving = true
	_run = run
	_face_target = Vector3.INF
	_stuck_t = 0.0
	_stuck_from = global_position
	_repaths = 0


func stop() -> void:
	_moving = false
	velocity.x = 0.0
	velocity.z = 0.0


func is_moving() -> bool:
	return _moving


## 原地转向某点（停着时生效）
func face(point: Vector3) -> void:
	_face_target = point


## 眼睛位置（感知用）
func eye_position() -> Vector3:
	return global_position + Vector3.UP * 1.6


func forward() -> Vector3:
	return -global_basis.z


func _physics_process(delta: float) -> void:
	if not is_authority():
		_drive_model()
		return
	var hv := Vector3.ZERO
	if _door_wait != null:
		# 等门开到能过人
		_door_wait_left -= delta
		if _door_wait.is_open and _door_wait_left <= 0.0:
			_door_wait = null
	elif _link_to.is_finite():
		_cross_link(delta)
		_drive_model()
		return
	elif _moving:
		# get_next_path_position 才会真正去算路径（NavigationAgent3D 是用到时才算）
		var next := agent.get_next_path_position()
		if agent.get_current_navigation_path().is_empty():
			# 目标就在脚下（路径是空的）：直接算到了
			if Vector2(global_position.x - _target.x, global_position.z - _target.z).length() < 0.5:
				_finish()
				return
			# 导航地图还没同步好（刚加载）或目标暂时不可达：隔一会儿重新请求
			_wait_path += delta
			if _wait_path > 0.5:
				_wait_path = 0.0
				agent.target_position = _target
		elif agent.is_navigation_finished():
			_finish()
		else:
			_check_stuck(delta)
			var to := next - global_position
			to.y = 0.0
			if to.length() > 0.01:
				hv = to.normalized() * (run_speed if _run else walk_speed)
				_turn_towards(global_position + to, delta)
				if _open_door_ahead(to.normalized()):
					hv = Vector3.ZERO
	elif _face_target.is_finite():
		_turn_towards(_face_target, delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= _gravity * delta
	# 台阶、门槛：和玩家一样自动迈上去（导航网格允许 0.35 m 高差）
	if hv != Vector3.ZERO and is_on_floor():
		velocity.y = 0.0
		StepUp.try(self, STEP_HEIGHT, NpcNavigation.AGENT_RADIUS, delta)
		velocity.y = -0.1
	move_and_slide()
	net_speed = Vector2(velocity.x, velocity.z).length()
	net_stance = StudentModel.Stance.STAND if is_on_floor() or net_speed > 0.1 else StudentModel.Stance.AIR
	_drive_model()


func _finish() -> void:
	_moving = false
	arrived.emit()


## 1.5 秒挪不到 0.25 m 算卡住：先重新寻路，重试两次还卡着、或者离目标不到 1.2 m，就当到了
func _check_stuck(delta: float) -> void:
	_stuck_t += delta
	if _stuck_t < 1.5:
		return
	var moved := Vector2(global_position.x - _stuck_from.x, global_position.z - _stuck_from.z).length()
	_stuck_t = 0.0
	_stuck_from = global_position
	if moved >= 0.25:
		return
	_repaths += 1
	if _repaths > 2 or global_position.distance_to(_target) < 1.2:
		_finish()
	else:
		agent.target_position = _target


func _turn_towards(point: Vector3, delta: float) -> void:
	var d := point - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	var want := atan2(-d.x, -d.z)
	rotation.y = lerp_angle(rotation.y, want, clampf(turn_speed * delta, 0.0, 1.0))


func _drive_model() -> void:
	if model == null:
		return
	model.speed = net_speed
	model.stance = net_stance


## 往前走 DOOR_LOOK 米内有关着的门扇：能开（导航层允许）就开门并停下等门开好，返回 true；
## 开不了的门（没钥匙）也停下（寻路本来不会经过它，多半是被推开的门挡住了路线）
func _open_door_ahead(dir: Vector3) -> bool:
	var from := global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * DOOR_LOOK)
	q.collision_mask = Door.COLLISION_LAYER
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var n: Node = hit.collider
	while n != null and not (n is Door):
		n = n.get_parent()
	var door := n as Door
	if door == null or door.is_open:
		return false
	if NpcNavigation.door_layers(door) & agent.navigation_layers != 0:
		door.set_open(true)
		_door_wait = door
		_door_wait_left = Door.SWING_TIME + 0.1
	return true


## 寻路走到门的导航连接：门关着就开门，等门开了再过
func _on_link_reached(details: Dictionary) -> void:
	if not _moving:
		return
	var link := details.get("owner") as NavigationLink3D
	if link == null:
		return
	# 穿过连接：入口 → 出口（看离哪头近决定方向）
	var a := link.to_global(link.start_position)
	var b := link.to_global(link.end_position)
	var near_a := global_position.distance_to(a) <= global_position.distance_to(b)
	_link_from = a if near_a else b
	_link_to = b if near_a else a
	var nav := NpcNavigation.of(get_parent().get_parent()) if get_parent() != null else null
	if nav == null:
		return
	for door: Door in nav.links:
		if nav.links[door] == link:
			if not door.is_open:
				door.set_open(true)
				_door_wait = door
				_door_wait_left = Door.SWING_TIME + 0.1
			return


## 穿门：水平方向直线走向出口，高度按走过的比例从入口插值到出口（门槛、台阶不靠碰撞），到了接着按路线走
func _cross_link(delta: float) -> void:
	var to := _link_to - global_position
	var flat := Vector3(to.x, 0, to.z)
	var speed := run_speed if _run else walk_speed
	var total := Vector2(_link_to.x - _link_from.x, _link_to.z - _link_from.z).length()
	if flat.length() <= speed * delta + 0.02:
		global_position = _link_to + Vector3.UP * 0.02
		_link_from = Vector3.INF
		_link_to = Vector3.INF
		velocity = Vector3.ZERO
		_stuck_t = 0.0
		_stuck_from = global_position
		return
	var step := flat.normalized() * speed * delta
	var p := global_position + step
	var done := 1.0 - Vector2(_link_to.x - p.x, _link_to.z - p.z).length() / maxf(total, 0.01)
	p.y = lerpf(_link_from.y, _link_to.y, clampf(done, 0.0, 1.0)) + 0.02
	global_position = p
	_turn_towards(global_position + flat, delta)
	velocity = step / delta
	net_speed = speed
	net_stance = StudentModel.Stance.STAND


func _on_navigation_finished() -> void:
	pass


func _setup_sync() -> void:
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for path in [^".:position", ^".:rotation", ^".:net_speed", ^".:net_stance"]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	sync.root_path = ^".."
	add_child(sync)
	sync.set_multiplayer_authority(1)
