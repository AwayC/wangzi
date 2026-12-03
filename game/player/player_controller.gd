class_name PlayerController
extends CharacterBody3D
## 玩家控制（PL-01）：第一人称为主（V 键切第三人称），走 / 跑 / 蹲 / 跳，外观用素材库学生模型（StudentModel）。
##
## 联机：移动在各自机器上算（本机权威），位置、朝向和动画状态通过 MultiplayerSynchronizer 同步给对方，
## 对方那边的同一个节点只把同步来的状态喂给模型。世界状态（门、灯）仍走房主权威，交互结果由各系统处理，
## 交互（PL-02）：准星（相机正前方）对准 interactable 组的节点时显示它的提示，按交互键调用它的 interact(玩家)；
## 可交互物实现 interact_prompt(player) -> String 和 interact(player)，结果由它自己按房主权威处理（例：Door）。
## 不管有没有对准东西，按交互键都会播放伸手动作并发 interacted 信号。
##
##   var p := PlayerController.new()
##   p.peer_id = id; p.role = Net.Role.PRINCE
##   players.add_child(p)
##   p.interacted.connect(...)
##   p.sit_down(true) / p.stand_up()      坐下用电脑（PC-01）时调用

signal interacted

## 角色 → 外观 id（data/defs/student_looks/）
const ROLE_LOOKS := {
	Net.Role.PRINCE: &"boy_glasses",
	Net.Role.XIAOCHILAO: &"boy_spiky",
}
const LOOKS_DIR := "res://data/defs/student_looks"
const TUNING_PATH := "res://data/defs/player_tuning/default.tres"

@export var tuning: PlayerTuning
## 不填时按角色选（ROLE_LOOKS）
@export var look: StudentLook

var peer_id := 1
var role := Net.Role.PRINCE
## 脚本化移动输入（冒烟测试、过场用），非零时代替玩家输入
var scripted_move := Vector2.ZERO

# ---- 同步给对方的状态（MultiplayerSynchronizer 每帧发送）
var net_speed := 0.0
var net_stance := StudentModel.Stance.STAND
var net_typing := false
var net_model_yaw := 0.0
var net_action := 0  # 每播一次动作 +1，对方看到变化就播放同一个动作
var net_action_name := &""

var third_person := false
var model: StudentModel
var picked_up_items: Dictionary[StringName, int] = {}

var _head: Node3D
var _arm: SpringArm3D
var _camera: Camera3D
var _eye_probe := PhysicsShapeQueryParameters3D.new()
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _label: Label3D
var _crouching := false
var _sitting := false
var _furniture_seat: Node3D
## 坐着时的姿势（椅子 SIT、马桶 TOILET）
var _seat_stance := StudentModel.Stance.SIT
var _eye := 0.0
## 迈台阶后镜头的高度偏移（瞬间迈上去，镜头慢慢跟上，不突跳）
var _step_smooth := 0.0
var _seen_action := 0
## 当前准星对准的可交互物（只在本机玩家上有值）
var focus: Node = null
## 正在推的家具（Pushable，只在本机玩家上有值）
var pushing: Pushable = null
var _hud_prompt: InteractPrompt
var _highlight: InteractHighlight

const INTERACT_RANGE := 2.4


func _init() -> void:
	collision_mask = 1 | Door.COLLISION_LAYER  # 墙、家具 + 门扇
	_shape = CollisionShape3D.new()
	_shape.name = "Shape"
	_capsule = CapsuleShape3D.new()
	_shape.shape = _capsule
	add_child(_shape)
	_head = Node3D.new()
	_head.name = "Head"
	add_child(_head)
	_arm = SpringArm3D.new()
	_arm.name = "Arm"
	_arm.margin = 0.15
	_head.add_child(_arm)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_arm.add_child(_camera)
	model = StudentModel.new()
	model.name = "Model"
	add_child(model)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.outline_size = 8
	add_child(_label)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for path in [^".:position", ^".:rotation", ^"Head:rotation", ^".:net_speed", ^".:net_stance",
			^".:net_typing", ^".:net_model_yaw", ^".:net_action", ^".:net_action_name"]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)


func _enter_tree() -> void:
	set_multiplayer_authority(peer_id)


func _ready() -> void:
	if tuning == null:
		tuning = load(TUNING_PATH)
	if look == null:
		look = Registry.from_dir(LOOKS_DIR).find(ROLE_LOOKS.get(role, &"boy_glasses"))
	model.model_scale = tuning.model_scale
	model.walk_speed = tuning.walk_speed
	model.run_speed = tuning.run_speed
	model.look = look
	_camera.fov = tuning.fov
	_arm.add_excluded_object(get_rid())
	var eye_shape := SphereShape3D.new()
	eye_shape.radius = 0.10
	_eye_probe.shape = eye_shape
	_eye_probe.exclude = [get_rid()]
	_eye = tuning.eye_height
	_apply_capsule(tuning.stand_height)
	_label.position.y = tuning.stand_height + 0.35
	_label.text = Net.role_name(role) + ("（你）" if is_local() else "")
	_label.visible = not is_local()
	third_person = tuning.third_person
	if is_local():
		_camera.current = true
		Controls.want_capture(true)
		_build_hud()
		# 视野、灵敏度、Y 轴反转按玩家设置（设置界面改完立即生效）
		_on_settings_changed(Settings.current)
		Settings.changed.connect(_on_settings_changed)
	_apply_view()


func _on_settings_changed(_s: GameSettings) -> void:
	_camera.fov = Settings.fov()


func is_local() -> bool:
	return not Net.is_online() or peer_id == Net.local_id()


func is_crouching() -> bool:
	return _crouching


func is_sitting() -> bool:
	return _sitting


func interaction_origin() -> Vector3:
	return _head.global_position


func interaction_direction() -> Vector3:
	return -_camera.global_basis.z


func record_pickup(kind: StringName, display: String) -> void:
	picked_up_items[kind] = picked_up_items.get(kind, 0) + 1
	if is_local():
		UI.toast("拾取了 %s" % display)


## 坐下（用电脑等）：停止移动，typing 为 true 时播打字动作
func sit_down(typing := false) -> void:
	_sitting = true
	_seat_stance = StudentModel.Stance.SIT
	_crouching = false
	net_typing = typing
	velocity = Vector3.ZERO
	_apply_capsule(tuning.stand_height)


func stand_up() -> void:
	if _furniture_seat != null:
		_furniture_seat.interact(self)
		return
	_sitting = false
	net_typing = false
	_fold_head_yaw()


## 开始推家具（Pushable 抓住时调用）：人挪到 at（家具某条边的正中，面朝家具），换成推的姿势；
## 之后身体朝向锁定（鼠标只转头），只能往前慢慢推，不能跑、跳、蹲
func start_pushing(p: Pushable, at: Transform3D) -> void:
	pushing = p
	if _crouching:
		_crouching = false
		_apply_capsule(tuning.stand_height)
	# 身体转过去，视线方向不变（转头角度记在头上，超过 75° 的部分才跟着转）
	var view_yaw := rotation.y + _head.rotation.y
	global_position = at.origin
	rotation.y = at.basis.get_euler().y
	var side := deg_to_rad(75.0)
	_head.rotation.y = clampf(wrapf(view_yaw - rotation.y, -PI, PI), -side, side)
	velocity = Vector3.ZERO


func stop_pushing() -> void:
	pushing = null
	_fold_head_yaw()


## 坐着时转头的角度并回身体朝向，起身时视角不跳
func _fold_head_yaw() -> void:
	rotate_y(_head.rotation.y)
	_head.rotation.y = 0.0


func sit_on_furniture(seat: Node3D, surface_height: float) -> void:
	_furniture_seat = seat
	sit_down()
	# 默认模型的坐姿在角色原点上方约 27 cm 接触椅面。
	var pose_height := 0.27 * tuning.model_scale / 1.4
	global_position = seat.global_position + Vector3.UP * (surface_height - pose_height)
	global_rotation = Vector3(0, seat.global_rotation.y, 0)
	_head.rotation = Vector3.ZERO
	_step_smooth = 0.0
	_apply_capsule(tuning.crouch_height)
	net_speed = 0.0
	net_model_yaw = 0.0
	model.rotation.y = 0.0
	if seat.has_method(&"sit_stance"):
		_seat_stance = seat.sit_stance()
	net_stance = _seat_stance
	focus = null


func leave_furniture_seat(at: Vector3) -> void:
	_furniture_seat = null
	stand_up()
	global_position = at
	velocity = Vector3.ZERO
	_apply_capsule(tuning.stand_height)
	net_stance = StudentModel.Stance.STAND


func set_third_person(on: bool) -> void:
	third_person = on
	_apply_view()


## 播放上半身动作并同步给对方（interact / wave）
func play_action(action: StringName) -> void:
	model.play_action(action)
	net_action_name = action
	net_action += 1
	_seen_action = net_action


func _apply_view() -> void:
	var fp := is_local() and not third_person
	_arm.spring_length = 0.0 if fp else tuning.third_person_distance
	_arm.position = Vector3.ZERO if fp else Vector3(0.35, 0.1, 0)
	# 第一人称：头部缩掉免得穿模，相机位置每帧跟着头走（见 _update_camera_anchor）
	if not fp:
		_head.position.x = 0.0
		_head.position.z = 0.0
	model.set_first_person(fp)


func _apply_capsule(height: float) -> void:
	_capsule.radius = tuning.capsule_radius
	_capsule.height = height
	_shape.position.y = height * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if not is_local():
		return
	if event is InputEventMouseMotion and Controls.should_capture():
		var m := event as InputEventMouseMotion
		var k := tuning.mouse_sensitivity * Settings.mouse_sensitivity()
		_look(-m.relative.x * k, -m.relative.y * k * _pitch_sign())
	elif event is InputEventMouseButton and event.pressed and not Controls.is_blocked():
		Controls.want_capture(true)


## 设置里勾了 Y 轴反转时上下视角反过来
func _pitch_sign() -> float:
	return -1.0 if Settings.invert_y() else 1.0


func _look(yaw: float, pitch: float) -> void:
	# 坐着、推家具时身体不转，只转头（模型上由 HeadLookModifier 转脖子和头）
	if not _sitting and pushing == null:
		rotate_y(yaw)
	else:
		var side := deg_to_rad(75.0)
		_head.rotation.y = clampf(_head.rotation.y + yaw, -side, side)
	var lim := deg_to_rad(tuning.pitch_limit)
	_head.rotation.x = clampf(_head.rotation.x + pitch, -lim, lim)
	if not third_person:
		net_model_yaw = 0.0


func _physics_process(delta: float) -> void:
	if is_local():
		_local_update(delta)
	_drive_model(delta)


func _local_update(delta: float) -> void:
	var pad := Controls.look_vector()
	if pad != Vector2.ZERO:
		_look(-pad.x * tuning.pad_look_speed * delta, -pad.y * tuning.pad_look_speed * delta * _pitch_sign())
	if Controls.just_pressed(&"toggle_view"):
		set_third_person(not third_person)

	var input := scripted_move if scripted_move != Vector2.ZERO else Controls.move_vector()
	var was_seated := _furniture_seat != null
	if _sitting:
		input = Vector2.ZERO
		if Controls.just_pressed(&"jump") or Controls.just_pressed(&"crouch") \
				or (was_seated and Controls.just_pressed(&"interact")):
			stand_up()
	if pushing == null:
		_update_crouch()
	else:
		input = Vector2(0.0, minf(input.y, 0.0))  # 推的时候只能往前

	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target_speed := tuning.walk_speed
	if _crouching:
		target_speed = tuning.crouch_speed
	elif Controls.pressed(&"sprint") and pushing == null:
		target_speed = tuning.run_speed
	var hv := Vector3(velocity.x, 0, velocity.z)
	var accel := tuning.acceleration * (1.0 if is_on_floor() else tuning.air_control)
	if pushing != null:
		target_speed = Pushable.PUSH_SPEED
		accel = Pushable.PUSH_ACCEL if dir.length() > 0.01 else Pushable.PUSH_BRAKE
	hv = hv.move_toward(dir * target_speed, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = 0.0
		if tuning.can_jump and not _crouching and not _sitting and not was_seated and pushing == null and Controls.just_pressed(&"jump"):
			velocity.y = tuning.jump_velocity
			model.jump()
	else:
		velocity.y -= tuning.gravity * delta
	if _furniture_seat == null:
		if pushing == null:
			_try_step_up(delta)
		move_and_slide()
		if pushing != null:
			pushing.follow(self, delta)
	else:
		velocity = Vector3.ZERO

	if pushing != null:
		# 推家具时不对准别的东西；"放开"提示放左下角
		focus = null
		if _highlight != null:
			_highlight.set_target(null)
		_show_interact_prompt(pushing.push_prompt(self), true, true)
		if Controls.just_pressed(&"interact"):
			pushing.release(self)
	elif not _sitting:
		_update_focus()
		if not was_seated and Controls.just_pressed(&"interact"):
			play_action(&"interact")
			if focus != null:
				focus.interact(self)
			interacted.emit()
		elif Controls.just_pressed(&"emote_wave"):
			play_action(&"wave")
	else:
		if _highlight != null:
			_highlight.set_target(null)
		# 坐着时的"起身"不是对准某个东西，放左下角，不挡画面中间
		var leave := ""
		if _furniture_seat != null:
			leave = _furniture_seat.leave_prompt() if _furniture_seat.has_method(&"leave_prompt") else "起身"
		_show_interact_prompt(leave, true, true)

	# 第三人称：模型转向移动方向；第一人称：模型始终朝前
	if third_person and not _sitting and pushing == null and hv.length() > 0.3:
		var local_dir := transform.basis.inverse() * hv
		var want := atan2(-local_dir.x, -local_dir.z)
		net_model_yaw = lerp_angle(net_model_yaw, want, clampf(tuning.turn_speed * delta, 0.0, 1.0))
	elif not third_person or pushing != null:
		net_model_yaw = 0.0

	net_speed = 0.0 if _sitting else hv.length()
	if _sitting:
		net_stance = _seat_stance
	elif pushing != null:
		net_stance = StudentModel.Stance.PUSH
	elif not is_on_floor():
		net_stance = StudentModel.Stance.AIR
	elif _crouching:
		net_stance = StudentModel.Stance.CROUCH
	else:
		net_stance = StudentModel.Stance.STAND

	var eye_target := tuning.eye_height
	if _sitting:
		eye_target = tuning.sit_eye_height
	elif _crouching:
		eye_target = tuning.crouch_eye_height
	_eye = move_toward(_eye, eye_target, tuning.eye_lerp_speed * delta)
	_step_smooth = move_toward(_step_smooth, 0.0, delta * 2.5)
	_head.position.y = _eye + _step_smooth
	_update_camera_anchor(delta)


## 自动迈台阶（逻辑在 StepUp，NPC 共用）；迈上去后镜头慢慢跟上
func _try_step_up(delta: float) -> void:
	_step_smooth -= StepUp.try(self, tuning.step_height, tuning.capsule_radius, delta)


## 第一人称相机水平位置：跟着头骨骼（跑步前倾、蹲下前倾时一起往前），再往脸前挪一点；
## 低头越多挪得越多，保证看到的是胸口、手和腿，而不是自己的脖子。高度仍用配置里的眼高，免得晃。
func _update_camera_anchor(delta: float) -> void:
	if third_person:
		return
	var h := model.head_position_in(self)
	var look_down := clampf(-_head.rotation.x / deg_to_rad(70.0), 0.0, 1.0)
	var fwd := tuning.first_person_forward + tuning.first_person_look_down_forward * look_down
	var target := Vector2(h.x, h.z - fwd)
	var cur := Vector2(_head.position.x, _head.position.z)
	cur = cur.lerp(target, clampf(12.0 * delta, 0.0, 1.0))
	# 角色能靠到墙面，低头时前探的镜头仍要留在碰撞外面。
	_eye_probe.collision_mask = collision_mask
	_eye_probe.transform = Transform3D(Basis.IDENTITY, to_global(Vector3(0.0, _head.position.y, 0.0)))
	_eye_probe.motion = global_basis * Vector3(cur.x, 0.0, cur.y)
	cur *= get_world_3d().direct_space_state.cast_motion(_eye_probe)[0]
	_head.position.x = cur.x
	_head.position.z = cur.y


## 准星射线：从眼睛沿相机朝向打出去，找 interactable 组的节点（碰撞体或它的上几级父节点）
func _update_focus() -> void:
	var from := interaction_origin()
	var dir := interaction_direction()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (INTERACT_RANGE + (tuning.third_person_distance if third_person else 0.0)))
	q.exclude = [get_rid()]
	q.collision_mask = collision_mask
	q.collide_with_areas = true  # 门洞感应区等
	q.hit_from_inside = true  # 贴着门站时相机可能已经在感应区里面
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var found: Node = null
	if not hit.is_empty():
		var n: Node = hit.collider
		for i in 5:
			if n == null:
				break
			if n.has_meta("interact_target"):  # 感应区指回它的主人（如抽屉）
				found = n.get_meta("interact_target")
				break
			if n.is_in_group("interactable") and n.has_method("interact"):
				found = n
				break
			n = n.get_parent()
		if found != null and from.distance_to(hit.position) > INTERACT_RANGE + (tuning.third_person_distance if third_person else 0.0):
			found = null
	if found == null:
		for shop in get_tree().get_nodes_in_group(&"shop_interactions"):
			if shop.update_focus(self):
				found = shop
				break
	focus = found
	var text := "" if focus == null else String(focus.interact_prompt(self))
	var available := text != "" and (not focus.has_method(&"interact_available") or bool(focus.interact_available(self)))
	_show_interact_prompt(text, available)
	if _highlight != null:
		_highlight.set_target(focus if text != "" and not Controls.is_blocked() else null, available)


func _show_interact_prompt(message: String, available := true, corner := false) -> void:
	if _hud_prompt != null:
		_hud_prompt.show_prompt("" if Controls.is_blocked() else message, available, corner)


## 推家具时左下角的提示文字（测试用）
func push_prompt_text() -> String:
	return pushing.push_prompt(self) if pushing != null else ""


## 当前准星提示文字（测试用）
func prompt_text() -> String:
	return _hud_prompt.text() if _hud_prompt != null else ""


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	_hud_prompt = InteractPrompt.new()
	layer.add_child(_hud_prompt)
	_highlight = InteractHighlight.new()
	add_child(_highlight)


func _update_crouch() -> void:
	if not tuning.can_crouch or _sitting:
		return
	var want := _crouching
	if tuning.crouch_toggle:
		if Controls.just_pressed(&"crouch"):
			want = not _crouching
	else:
		want = Controls.pressed(&"crouch")
	if want == _crouching:
		return
	if not want and not can_stand_at(global_position):
		return
	_crouching = want
	_apply_capsule(tuning.crouch_height if _crouching else tuning.stand_height)


## 指定位置有没有空间站起来（起身和结束蹲伏共用）。
func can_stand_at(at: Vector3) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = tuning.capsule_radius * 0.9
	cap.height = tuning.stand_height
	params.shape = cap
	params.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (tuning.stand_height * 0.5 + 0.05))
	params.exclude = [get_rid()]
	params.collision_mask = collision_mask
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func _drive_model(delta: float) -> void:
	model.speed = net_speed
	model.stance = net_stance
	model.typing = net_typing
	model.rotation.y = lerp_angle(model.rotation.y, net_model_yaw, clampf(20.0 * delta, 0.0, 1.0))
	# 头看向视线方向（相对模型朝向）；第三人称镜头转到背后时（相差过大）不硬扭头，回正
	var rel := wrapf(_head.rotation.y - model.rotation.y, -PI, PI)
	var fade := clampf((deg_to_rad(120.0) - absf(rel)) / deg_to_rad(30.0), 0.0, 1.0)
	model.look_yaw = rel * fade
	model.look_pitch = _head.rotation.x
	if not is_local() and net_action != _seen_action:
		_seen_action = net_action
		model.play_action(net_action_name)
