extends Node3D

const WALK_SPEED := 1.8
const LOOK_SENSITIVITY := 0.0025
const INTERACTION_DISTANCE := 1.85
const AISLE_MIN := Vector2(-0.60, 1.38)
const AISLE_MAX := Vector2(2.85, 3.05)
const WALK_HINT := "WASD 移动 · 点击画面后用鼠标转向"
const SEAT_HINT := "点击显示器上的图标 · Tab 返回桌面 · Esc 起身"

@onready var display := $Display
@onready var terminal := $Display/Picture/Terminal
@onready var camera: Camera3D = $Camera3D
@onready var hint: Label = $Overlay/Hint

var screen_center: Vector3
var screen_front: Vector3
var screen_right: Vector3
var active_screen: MeshInstance3D
var standing_transform: Transform3D
var seated_transform: Transform3D
var camera_transition: Tween
var seated := false
var mouse_was_captured := false
var station_ready := false


func _ready() -> void:
	var station := $Cafe.find_child("机位 01", true, false)
	var screen := station.find_child("GameScreen", true, false) as MeshInstance3D if station else null
	if screen == null:
		push_error("The cafe model is missing station 01's GameScreen mesh.")
		return

	display.screen = screen
	display.bind_screen()
	active_screen = screen
	get_window().focus_exited.connect(clear_terminal_pointer)
	screen_center = screen.to_global(screen.get_aabb().get_center())
	screen_front = screen.global_basis.z.normalized()
	screen_right = screen.global_basis.x.normalized()

	var seated_eye := screen_center + screen_front * 0.88 + screen_right * 0.09 + Vector3.UP * 0.04
	seated_transform = Transform3D(Basis.IDENTITY, seated_eye).looking_at(screen_center)
	var standing_eye := screen_center + screen_front * 2.70 + Vector3.UP * 0.50
	camera.look_at_from_position(standing_eye, screen_center)
	station_ready = true
	update_walk_hint()


func _physics_process(delta: float) -> void:
	if not station_ready or seated or is_transitioning() or not get_window().has_focus():
		return

	var movement := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	).limit_length()
	if movement != Vector2.ZERO:
		var right := camera.global_basis.x
		var back := right.cross(Vector3.UP)
		var displacement := (right * movement.x + back * movement.y) * WALK_SPEED * delta
		var proposed := camera.global_position + displacement - screen_center
		var aisle_position := Vector2(proposed.dot(screen_right), proposed.dot(screen_front))
		aisle_position = aisle_position.clamp(AISLE_MIN, AISLE_MAX)
		camera.global_position = screen_center + screen_right * aisle_position.x + \
			screen_front * aisle_position.y + Vector3.UP * 0.50
	update_walk_hint()


func _input(event: InputEvent) -> void:
	if not station_ready:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if seated and event.keycode == KEY_ESCAPE:
			leave_seat()
			get_viewport().set_input_as_handled()
			return
		if not seated and event.physical_keycode == KEY_E and not is_transitioning() and can_sit():
			take_seat()
			get_viewport().set_input_as_handled()
			return
		if not seated and event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
			return

	if seated:
		if event is InputEventKey and terminal.handle_key(event):
			get_viewport().set_input_as_handled()
		elif event is InputEventMouse and not is_transitioning():
			var point := terminal_point(event.position)
			terminal.handle_mouse(event, point)
			get_viewport().set_input_as_handled()
		return
	if is_transitioning():
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera.rotation.y -= event.relative.x * LOOK_SENSITIVITY
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * LOOK_SENSITIVITY, -1.3, 1.3)
		get_viewport().set_input_as_handled()


func can_sit() -> bool:
	var offset := camera.global_position - screen_center
	return offset.dot(screen_front) <= INTERACTION_DISTANCE and absf(offset.dot(screen_right)) <= 0.60


func terminal_point(window_point: Vector2) -> Vector2:
	var bounds := active_screen.get_aabb()
	var local_transform := active_screen.global_transform.affine_inverse()
	var ray_origin := local_transform * camera.project_ray_origin(window_point)
	var ray_direction := local_transform.basis * camera.project_ray_normal(window_point)
	var plane := Plane(Vector3.BACK, bounds.get_center().z)
	var hit: Variant = plane.intersects_ray(ray_origin, ray_direction)
	if hit == null:
		return Vector2(-1, -1)
	var local_hit: Vector3 = hit
	var uv := Vector2(
		(local_hit.x - bounds.position.x) / bounds.size.x,
		(bounds.end.y - local_hit.y) / bounds.size.y
	)
	return uv * Vector2(display.picture.size)


func clear_terminal_pointer() -> void:
	if seated:
		if terminal.block_world.visible:
			terminal.block_world.pause_input()
		else:
			terminal.handle_pointer(Vector2(-1, -1), MOUSE_BUTTON_RIGHT, false)


func take_seat() -> void:
	standing_transform = camera.global_transform
	mouse_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	seated = true
	terminal.process_mode = Node.PROCESS_MODE_INHERIT
	terminal.show_desktop()
	hint.text = SEAT_HINT
	move_camera(seated_transform)


func leave_seat() -> void:
	seated = false
	terminal.show_desktop()
	terminal.process_mode = Node.PROCESS_MODE_DISABLED
	move_camera(standing_transform)
	if mouse_was_captured and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	update_walk_hint()


func move_camera(target: Transform3D) -> void:
	if is_transitioning():
		camera_transition.kill()
	camera_transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camera_transition.tween_property(camera, "global_transform", target, 0.35)


func is_transitioning() -> bool:
	return camera_transition != null and camera_transition.is_running()


func update_walk_hint() -> void:
	hint.text = "按 E 使用 01 号电脑" if can_sit() else WALK_HINT
