extends CharacterBody3D
## 联机沙盒里的临时玩家（只为验证联机，正式的第一人称控制见任务 PL-01）。
## 移动由各自的机器计算（本机权威），位置通过 MultiplayerSynchronizer 同步给对方；
## 世界状态（灯）走房主权威，见 sandbox_lamp.gd。

const SPEED := 4.0
const SPRINT_SPEED := 7.0
const MOUSE_SENS := 0.0025
const PAD_LOOK_SPEED := 2.5
const GRAVITY := 9.8

var peer_id := 1
var role := 0

var _head: Node3D
var _camera: Camera3D
var _label: Label3D
var _body: MeshInstance3D


func _init() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.65
	shape.shape = capsule
	shape.position.y = 0.825
	add_child(shape)
	_body = MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.65
	_body.mesh = mesh
	_body.position.y = 0.825
	add_child(_body)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position.y = 1.5
	add_child(_head)
	_camera = Camera3D.new()
	_camera.fov = 75.0
	_head.add_child(_camera)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.0
	_label.font_size = 48
	add_child(_label)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for path in [NodePath(".:position"), NodePath(".:rotation"), NodePath("Head:rotation")]:
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)


func _enter_tree() -> void:
	set_multiplayer_authority(peer_id)


func _ready() -> void:
	_label.text = Net.role_name(role) + ("（你）" if is_local() else "")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.35, 0.3) if role == Net.Role.PRINCE else Color(0.3, 0.55, 0.95)
	_body.material_override = mat
	if is_local():
		_camera.current = true
		_body.visible = false
		Controls.want_capture(true)


func is_local() -> bool:
	return not Net.is_online() or peer_id == Net.local_id()


func _unhandled_input(event: InputEvent) -> void:
	if not is_local():
		return
	if event is InputEventMouseMotion and Controls.should_capture():
		var m := event as InputEventMouseMotion
		_look(-m.relative.x * MOUSE_SENS, -m.relative.y * MOUSE_SENS)
	elif event is InputEventMouseButton and event.pressed and not Controls.is_blocked():
		Controls.want_capture(true)


func _look(yaw: float, pitch: float) -> void:
	rotate_y(yaw)
	_head.rotation.x = clampf(_head.rotation.x + pitch, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	if not is_local():
		return
	var pad := Controls.look_vector()
	if pad != Vector2.ZERO:
		_look(-pad.x * PAD_LOOK_SPEED * delta, -pad.y * PAD_LOOK_SPEED * delta)
	var input := Controls.move_vector()
	if DebugArgs.has("smoke") and role == Net.Role.XIAOCHILAO and GameClock.elapsed < 1.5:
		input = Vector2(0, -1)  # 冒烟测试：小赤佬自动往前走一段
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := SPRINT_SPEED if Controls.pressed(&"sprint") else SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if Controls.just_pressed(&"interact"):
		var lamp := get_tree().current_scene.get_node_or_null("Lamp")
		if lamp != null and lamp.global_position.distance_to(global_position) < 3.0:
			lamp.request_toggle()
