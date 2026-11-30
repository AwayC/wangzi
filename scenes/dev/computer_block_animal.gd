extends CharacterBody3D

enum Species { COW, SHEEP, CHICKEN }

const ROAM_RADIUS := 6.0

static var materials: Dictionary[Color, StandardMaterial3D] = {}

var speed: float
var ground_mask: int
var home: Vector3
var model: Node3D
var legs: Array[Node3D] = []
var turn_timer: float
var walking := false
var target_yaw: float
var gait_phase := 0.0
var random := RandomNumberGenerator.new()


func setup(species: Species, spawn: Vector3, floor_layer: int) -> void:
	position = spawn
	home = spawn
	ground_mask = floor_layer
	random.seed = hash(spawn)
	turn_timer = random.randf_range(0.8, 2.0)
	target_yaw = PI
	model = Node3D.new()
	model.rotation.y = target_yaw
	add_child(model)

	match species:
		Species.COW:
			speed = 1.05
			add_collider(0.38, 1.27)
			build_cow()
		Species.SHEEP:
			speed = 1.2
			add_collider(0.32, 0.96)
			build_sheep()
		Species.CHICKEN:
			speed = 1.5
			add_collider(0.18, 0.58)
			build_chicken()


func _physics_process(delta: float) -> void:
	turn_timer -= delta
	if turn_timer <= 0.0:
		choose_next_action()

	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, minf(1.0, delta * 7.0))
	var direction := -model.basis.z
	var can_walk := walking and is_on_floor() and has_ground_ahead(direction)
	velocity.x = direction.x * speed if can_walk else 0.0
	velocity.z = direction.z * speed if can_walk else 0.0
	velocity.y = -0.4 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()

	if walking and is_on_floor() and (not can_walk or is_on_wall()):
		walking = false
		turn_timer = minf(turn_timer, 0.45)
	var frame_motion := get_position_delta()
	var moving := Vector2(frame_motion.x, frame_motion.z).length_squared() > 0.00001
	if moving:
		gait_phase += delta * speed * 8.0
	for index in legs.size():
		var swing := sin(gait_phase + (index % 2) * PI) * 0.45 if moving else 0.0
		legs[index].rotation.x = lerpf(legs[index].rotation.x, swing, minf(1.0, delta * 12.0))


func choose_next_action() -> void:
	walking = not walking
	if not walking:
		turn_timer = random.randf_range(0.75, 2.5)
		return

	turn_timer = random.randf_range(1.0, 2.8)
	var to_home := home - position
	if Vector2(to_home.x, to_home.z).length_squared() > ROAM_RADIUS * ROAM_RADIUS:
		target_yaw = atan2(-to_home.x, -to_home.z) + random.randf_range(-0.35, 0.35)
	else:
		target_yaw += random.randf_range(-PI, PI)


func has_ground_ahead(direction: Vector3) -> bool:
	var ahead := global_position + direction * 0.65
	var query := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.1, ahead + Vector3.DOWN * 0.5, ground_mask)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func add_collider(radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = height * 0.5
	add_child(collider)


func build_cow() -> void:
	var hide_color := Color("#805849")
	var patch := Color("#f1e6d2")
	var hoof := Color("#483433")
	box(model, Vector3(0, 0.77, 0.1), Vector3(0.71, 0.56, 1.08), hide_color)
	box(model, Vector3(0.04, 0.85, 0.21), Vector3(0.65, 0.42, 0.64), patch)
	box(model, Vector3(-0.35, 0.73, 0.27), Vector3(0.04, 0.32, 0.45), patch)
	box(model, Vector3(0, 1.00, -0.55), Vector3(0.52, 0.44, 0.47), hide_color)
	box(model, Vector3(0, 0.88, -0.79), Vector3(0.45, 0.21, 0.15), Color("#dca295"))
	for side in [-1.0, 1.0]:
		box(model, Vector3(side * 0.31, 1.11, -0.49), Vector3(0.17, 0.11, 0.17), hide_color)
		box(model, Vector3(side * 0.17, 1.26, -0.53), Vector3(0.085, 0.15, 0.09), patch)
		box(model, Vector3(side * 0.17, 1.07, -0.79), Vector3(0.065, 0.075, 0.025), hoof)
	add_four_legs(0.23, 0.5, 0.28, 0.43, 0.16, hoof)


func build_sheep() -> void:
	var wool := Color("#f6efdc")
	var face := Color("#635755")
	box(model, Vector3(0, 0.65, 0.08), Vector3(0.63, 0.53, 0.88), wool)
	box(model, Vector3(0, 0.89, 0.10), Vector3(0.49, 0.14, 0.72), Color("#e5d7bd"))
	box(model, Vector3(0, 0.74, -0.48), Vector3(0.38, 0.36, 0.33), face)
	box(model, Vector3(0, 0.93, -0.47), Vector3(0.42, 0.16, 0.34), wool)
	for side in [-1.0, 1.0]:
		box(model, Vector3(side * 0.23, 0.80, -0.45), Vector3(0.12, 0.12, 0.19), face)
		box(model, Vector3(side * 0.10, 0.78, -0.653), Vector3(0.06, 0.06, 0.035), Color("#281f25"))
	add_four_legs(0.19, 0.42, 0.22, 0.34, 0.13, face)


func build_chicken() -> void:
	var feathers := Color("#fff1d6")
	var wing := Color("#e4d8bd")
	var feet := Color("#cf8739")
	var comb := Color("#d44f3c")
	box(model, Vector3(0, 0.31, 0.03), Vector3(0.37, 0.31, 0.44), feathers)
	box(model, Vector3(0, 0.45, 0.24), Vector3(0.19, 0.22, 0.17), feathers)
	box(model, Vector3(0, 0.49, -0.19), Vector3(0.25, 0.29, 0.25), feathers)
	box(model, Vector3(0, 0.47, -0.345), Vector3(0.12, 0.075, 0.12), Color("#eea23d"))
	box(model, Vector3(0, 0.65, -0.18), Vector3(0.07, 0.11, 0.17), comb)
	box(model, Vector3(0, 0.40, -0.31), Vector3(0.07, 0.09, 0.04), comb)
	for side in [-1.0, 1.0]:
		box(model, Vector3(side * 0.18, 0.33, 0.05), Vector3(0.08, 0.17, 0.30), wing)
		box(model, Vector3(side * 0.095, 0.54, -0.32), Vector3(0.04, 0.045, 0.025), Color("#292124"))
		add_leg(Vector3(side * 0.085, 0.19, 0.02), Vector3(0.06, 0.19, 0.08), feet)


func add_four_legs(width: float, height: float, front: float, back: float, thickness: float, color: Color) -> void:
	var size := Vector3(thickness, height, thickness)
	add_leg(Vector3(-width, height, -front), size, color)
	add_leg(Vector3(width, height, -front), size, color)
	add_leg(Vector3(width, height, back), size, color)
	add_leg(Vector3(-width, height, back), size, color)


func add_leg(offset: Vector3, size: Vector3, color: Color) -> void:
	var pivot := Node3D.new()
	pivot.position = offset
	model.add_child(pivot)
	legs.append(pivot)
	box(pivot, Vector3.DOWN * size.y * 0.5, size, color)


func box(parent: Node3D, offset: Vector3, size: Vector3, color: Color) -> void:
	if not materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		materials[color] = material
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = materials[color]
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = offset
	parent.add_child(part)
