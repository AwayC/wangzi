class_name NpcPerception
extends Node
## NPC 的感知（AI-02），只在房主端工作。
##
## 视觉：每 SCAN_INTERVAL 秒检查一次所有玩家：在视锥（fov）里、距离在视距内、从眼睛到玩家身上几个点有一条没被挡住 → 看见。
##   视距按玩家所在处的亮度在 sight_range（亮处）和 sight_range_dark（暗处）之间取；亮度由 light_at 回调给出
##   （0 = 全黑 ~ 1 = 亮；灯光系统 IA-04 / IA-06 接上之前默认都是亮的）。保安打着手电时，暗处视距按 flashlight_range 算。
##   蹲着的玩家视距再乘 CROUCH_FACTOR。
## 听觉：接 Events.noise_made。强度 = NoiseRule.strength(响度, 距离) × hearing；中间每隔一堵墙再乘 WALL_FACTOR。
##   强度 > 0 就发 heard。
## 信号：saw(玩家) 第一次看见、lost(玩家) 看不见了、heard(位置, 强度, 声源)。
## 状态：visible_players 当前看得见的玩家；last_heard 最近一次听到的 {pos, strength, time}。

signal saw(player: Node3D)
signal lost(player: Node3D)
signal heard(position: Vector3, strength: float, source: Node)

const SCAN_INTERVAL := 0.15
const CROUCH_FACTOR := 0.6
## 每隔一堵墙，听到的强度乘这个
const WALL_FACTOR := 0.45
## 视线、声音被什么挡：墙、家具 + 门扇
const SIGHT_MASK := 1 | Door.COLLISION_LAYER

## 视锥全角（度）
@export var fov := 110.0
@export var sight_range := 14.0
@export var sight_range_dark := 4.0
## 打手电时暗处的视距（0 = 没有手电）
@export var flashlight_range := 0.0
## 听力倍率
@export var hearing := 1.0

## 位置 → 亮度 0~1；没设时默认亮
var light_at: Callable
var visible_players: Array[Node3D] = []
var last_heard := {}
var enabled := true

var npc: Npc
var _players: Node
var _scan := 0.0


func setup(owner_npc: Npc, players: Node) -> void:
	npc = owner_npc
	_players = players
	Events.noise_made.connect(_on_noise)


func _exit_tree() -> void:
	if Events.noise_made.is_connected(_on_noise):
		Events.noise_made.disconnect(_on_noise)


func _physics_process(delta: float) -> void:
	if npc == null or not enabled or not npc.is_authority():
		return
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = SCAN_INTERVAL
	var now: Array[Node3D] = []
	if _players != null:
		for p in _players.get_children():
			if p is Node3D and can_see(p as Node3D):
				now.append(p as Node3D)
	for p in now:
		if not visible_players.has(p):
			saw.emit(p)
	for p in visible_players:
		if not now.has(p) and is_instance_valid(p):
			lost.emit(p)
	visible_players = now


## 现在能不能看见 target（视锥、视距、遮挡）
func can_see(target: Node3D) -> bool:
	var eye := npc.eye_position()
	var tp := target.global_position
	var to := tp + Vector3.UP * 1.0 - eye
	var dist := Vector2(to.x, to.z).length()
	var reach := effective_range(target)
	if dist > reach:
		return false
	var flat := Vector3(to.x, 0, to.z).normalized()
	var fwd := npc.forward()
	fwd.y = 0.0
	if dist > 0.6 and rad_to_deg(fwd.normalized().angle_to(flat)) > fov / 2.0:
		return false
	# 遮挡：看头、胸、腰三个点，有一个没挡住就算看见
	var space := npc.get_world_3d().direct_space_state
	var exclude: Array[RID] = [npc.get_rid()]
	if target is CollisionObject3D:
		exclude.append((target as CollisionObject3D).get_rid())
	var crouch: bool = target.has_method(&"is_crouching") and target.is_crouching()
	var heights := [0.5, 0.9] if crouch else [0.6, 1.1, 1.5]
	for h in heights:
		var q := PhysicsRayQueryParameters3D.create(eye, tp + Vector3.UP * h)
		q.exclude = exclude
		q.collision_mask = SIGHT_MASK
		if space.intersect_ray(q).is_empty():
			return true
	return false


## 看 target 的视距：亮处 sight_range，暗处 sight_range_dark（打手电且在手电光锥里时 flashlight_range），蹲着再打折
func effective_range(target: Node3D) -> float:
	var light := 1.0
	if light_at.is_valid():
		light = clampf(float(light_at.call(target.global_position)), 0.0, 1.0)
	var dark := sight_range_dark
	if flashlight_range > 0.0:
		dark = maxf(dark, flashlight_range)
	var r := lerpf(dark, sight_range, light)
	if target.has_method(&"is_crouching") and target.is_crouching():
		r *= CROUCH_FACTOR
	return r


## 在 pos 处的声音（响度 loudness 米）传到这里的强度：距离衰减 × 每堵墙的衰减
func hear_strength(pos: Vector3, loudness: float) -> float:
	var ear := npc.eye_position()
	var s := NoiseRule.strength(loudness, ear.distance_to(pos)) * hearing
	if s <= 0.0:
		return 0.0
	return s * pow(WALL_FACTOR, _walls_between(pos + Vector3.UP * 0.5, ear))


func _on_noise(pos: Vector3, loudness: float, source: Node) -> void:
	if npc == null or not enabled or not npc.is_authority():
		return
	var s := hear_strength(pos, loudness)
	if s <= 0.01:
		return
	last_heard = {"pos": pos, "strength": s, "time": Time.get_ticks_msec() / 1000.0, "source": source}
	heard.emit(pos, s, source)


## 两点之间隔了几堵墙（射线来回打，数穿过的碰撞面；最多数 4 堵）
func _walls_between(a: Vector3, b: Vector3) -> int:
	var space := npc.get_world_3d().direct_space_state
	var n := 0
	var from := a
	var exclude: Array[RID] = [npc.get_rid()]
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(from, b)
		q.exclude = exclude
		q.collision_mask = SIGHT_MASK
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		n += 1
		exclude.append(hit.rid)
		from = hit.position
	return n
