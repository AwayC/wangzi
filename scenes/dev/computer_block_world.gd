extends Control

const BlockAnimal := preload("res://scenes/dev/computer_block_animal.gd")

const BLOCK_NAMES := ["草方块", "泥土", "石头", "木板"]
const BLOCK_COLORS := [Color("#77aa50"), Color("#956345"), Color("#879196"), Color("#c3975f")]
const HALF_SIZE := 32
const WORLD_WIDTH := HALF_SIZE * 2
const BEDROCK_Y := -17
const BUILD_CEILING := 24
const COLUMN_HEIGHT := BUILD_CEILING - BEDROCK_Y
const SPAWN := Vector3i(0, 0, 6)
const CLEARING_TREES := [Vector2i(5, -5), Vector2i(8, 4), Vector2i(-4, 1)]
const EMPTY := GridMap.INVALID_CELL_ITEM
const GRASS := 0
const DIRT := 1
const STONE := 2
const TRUNK := 4
const LEAVES := 5
const BEDROCK := 6
const TERRAIN_LAYER := 1
const PLAYER_LAYER := 2
const ANIMAL_LAYER := 4
const ANIMAL_SPAWN_EDGES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const ANIMAL_EDGE_START := 19
const ANIMAL_SPAWN_CLEARANCE := 16
const ANIMAL_SPACING := 5
const BLOCK_NEIGHBORS := [
	Vector3i.LEFT, Vector3i.RIGHT, Vector3i.DOWN, Vector3i.UP, Vector3i.FORWARD, Vector3i.BACK,
]

var world_view: SubViewport
var terrain: GridMap
var animals: Node3D
var placement_shape := BoxShape3D.new()
# Store the entire terrain here. GridMap only needs meshes and colliders for exposed blocks.
var blocks := PackedByteArray()
var player: CharacterBody3D
var camera: Camera3D
var selected_block := 0
var active := false
var jump_requested := false
var pending_edit := 0


func open_game() -> void:
	if world_view == null:
		build_world()
	active = true
	animals.process_mode = Node.PROCESS_MODE_INHERIT
	world_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_redraw()


func close_game() -> void:
	if not active:
		return
	active = false
	pause_input()
	animals.process_mode = Node.PROCESS_MODE_DISABLED
	world_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _exit_tree() -> void:
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func pause_input() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	jump_requested = false
	pending_edit = 0
	queue_redraw()


func handle_mouse(event: InputEventMouse, over_screen: bool) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if over_screen and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			queue_redraw()
		return
	if event is InputEventMouseMotion:
		player.rotate_y(-event.relative.x * 0.003)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.003, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				pending_edit = -1
			MOUSE_BUTTON_RIGHT:
				pending_edit = 1


func handle_key(event: InputEventKey) -> bool:
	if event.keycode >= KEY_1 and event.keycode <= KEY_4:
		selected_block = event.keycode - KEY_1
		queue_redraw()
		return true
	if event.physical_keycode == KEY_SPACE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		jump_requested = true
		return true
	return false


func build_world() -> void:
	world_view = SubViewport.new()
	world_view.size = Vector2i(640, 360)
	world_view.own_world_3d = true
	world_view.handle_input_locally = false
	add_child(world_view)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#94bdd1")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e4eef7")
	environment.ambient_light_energy = 0.68
	var scenery := WorldEnvironment.new()
	scenery.environment = environment
	world_view.add_child(scenery)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 0.95
	world_view.add_child(sun)

	terrain = GridMap.new()
	terrain.cell_size = Vector3.ONE
	terrain.collision_layer = TERRAIN_LAYER
	terrain.mesh_library = make_blocks()
	world_view.add_child(terrain)
	generate_terrain()

	player = CharacterBody3D.new()
	player.collision_layer = PLAYER_LAYER
	player.collision_mask = TERRAIN_LAYER | ANIMAL_LAYER
	var collider := CollisionShape3D.new()
	var body := BoxShape3D.new()
	body.size = Vector3(0.56, 1.72, 0.56)
	collider.shape = body
	collider.position.y = body.size.y / 2.0
	player.add_child(collider)
	camera = Camera3D.new()
	camera.position.y = 1.55
	camera.fov = 78
	camera.far = 106.0
	camera.rotation.x = -0.13
	player.add_child(camera)
	world_view.add_child(player)
	camera.make_current()
	reset_player()
	placement_shape.size = Vector3.ONE * 0.98
	spawn_animals()


func spawn_animals() -> void:
	animals = Node3D.new()
	animals.name = "Animals"
	world_view.add_child(animals)
	var extra_chicken_edge: Vector2i = ANIMAL_SPAWN_EDGES.pick_random()
	var occupied_columns: Array[Vector2i] = []
	for edge: Vector2i in ANIMAL_SPAWN_EDGES:
		var sites := find_animal_spawn_sites(edge)
		sites.shuffle()
		var herd: Array[BlockAnimal.Species] = [
			BlockAnimal.Species.SHEEP,
			BlockAnimal.Species.CHICKEN,
			BlockAnimal.Species.CHICKEN if edge == extra_chicken_edge else BlockAnimal.Species.COW,
		]
		for species in herd:
			while not sites.is_empty():
				var floor_cell: Vector3i = sites.pop_back()
				var column := Vector2i(floor_cell.x, floor_cell.z)
				if occupied_columns.any(func(other: Vector2i) -> bool:
					return column.distance_squared_to(other) < ANIMAL_SPACING * ANIMAL_SPACING
				):
					continue
				var animal := BlockAnimal.new()
				animal.name = BlockAnimal.Species.keys()[species].capitalize()
				animal.collision_layer = ANIMAL_LAYER
				animal.collision_mask = TERRAIN_LAYER | PLAYER_LAYER | ANIMAL_LAYER
				var spawn_position := Vector3(floor_cell) + Vector3(0.5, 1.03, 0.5)
				animal.setup(species, spawn_position, TERRAIN_LAYER)
				animals.add_child(animal, true)
				occupied_columns.append(column)
				break


func find_animal_spawn_sites(edge: Vector2i) -> Array[Vector3i]:
	var sites: Array[Vector3i] = []
	var across := Vector2i(-edge.y, edge.x)
	var player_spawn := Vector2i(SPAWN.x, SPAWN.z)
	for depth in range(ANIMAL_EDGE_START, HALF_SIZE - 3):
		# Give each side a separate sector, with the diagonal assigned to just one side.
		for offset in range(-depth, depth):
			var column := edge * depth + across * offset
			if column.distance_squared_to(player_spawn) < ANIMAL_SPAWN_CLEARANCE * ANIMAL_SPAWN_CLEARANCE:
				continue
			for y in range(BUILD_CEILING - 1, BEDROCK_Y, -1):
				var cell := Vector3i(column.x, y, column.y)
				var block := get_block(cell)
				if block == EMPTY:
					continue
				if block == GRASS and has_room_to_roam(cell):
					sites.append(cell)
				break
	return sites


func has_room_to_roam(floor_cell: Vector3i) -> bool:
	var exits := 0
	for direction: Vector3i in BLOCK_NEIGHBORS:
		if direction.y != 0:
			continue
		var neighbor := floor_cell + direction
		if get_block(neighbor) == GRASS and get_block(neighbor + Vector3i.UP) == EMPTY \
			and get_block(neighbor + Vector3i.UP * 2) == EMPTY:
			exits += 1
	return exits >= 2


func generate_terrain() -> void:
	blocks.resize(WORLD_WIDTH * WORLD_WIDTH * COLUMN_HEIGHT)
	var relief := FastNoiseLite.new()
	relief.seed = 4571
	relief.frequency = 0.09
	var trees := RandomNumberGenerator.new()
	trees.seed = 6517
	var tree_bases: Array[Vector3i] = []

	for x in range(-HALF_SIZE, HALF_SIZE):
		for z in range(-HALF_SIZE, HALF_SIZE):
			var point := Vector2(x, z)
			var ridge := maxf(0.0, 11.0 - point.distance_to(Vector2(21, -16)) * 0.52)
			var hill := maxf(0.0, 7.0 - point.distance_to(Vector2(-22, 18)) * 0.44)
			var ravine_distance := absf(x + 16.0 + sin(z * 0.16) * 4.0)
			var ravine := maxf(0.0, 8.0 - ravine_distance * 1.8)
			var clearing := smoothstep(6.0, 13.0, point.distance_to(Vector2(SPAWN.x, SPAWN.z)))
			var height := roundi((ridge + hill - ravine + relief.get_noise_2d(x, z) * 3.0) * clearing)
			fill_column(x, z, height, ravine >= 3.0)

			var can_grow_tree := clearing >= 0.9 and ravine < 1.0 \
				and absi(x) < HALF_SIZE - 1 and absi(z) < HALF_SIZE - 1
			var near_spawn := Vector2i(x, z) in CLEARING_TREES
			if near_spawn or (can_grow_tree and trees.randf() < 0.014):
				tree_bases.append(Vector3i(x, height + 1, z))

	for base in tree_bases:
		grow_tree(base)

	for x in range(-HALF_SIZE, HALF_SIZE):
		for z in range(-HALF_SIZE, HALF_SIZE):
			for y in range(BEDROCK_Y, BUILD_CEILING):
				var cell := Vector3i(x, y, z)
				var block := get_block(cell)
				if block != EMPTY:
					refresh_surface(cell, block)


func fill_column(x: int, z: int, height: int, exposed_rock: bool) -> void:
	var base := block_index(Vector3i(x, BEDROCK_Y, z))
	blocks[base] = BEDROCK + 1
	for y in range(BEDROCK_Y + 1, height + 1):
		var block := STONE
		if not exposed_rock:
			if y == height:
				block = GRASS
			elif y >= height - 3:
				block = DIRT
		blocks[base + y - BEDROCK_Y] = block + 1


func grow_tree(base: Vector3i) -> void:
	for y in 3:
		var trunk := base + Vector3i(0, y, 0)
		if get_block(trunk) == EMPTY or get_block(trunk) == LEAVES:
			blocks[block_index(trunk)] = TRUNK + 1
	for x in range(-1, 2):
		for z in range(-1, 2):
			var leaf := base + Vector3i(x, 3, z)
			if get_block(leaf) == EMPTY:
				blocks[block_index(leaf)] = LEAVES + 1
	var top := base + Vector3i(0, 4, 0)
	if get_block(top) == EMPTY:
		blocks[block_index(top)] = LEAVES + 1


func is_world_cell(cell: Vector3i) -> bool:
	return cell.x >= -HALF_SIZE and cell.x < HALF_SIZE and cell.z >= -HALF_SIZE \
		and cell.z < HALF_SIZE and cell.y >= BEDROCK_Y and cell.y < BUILD_CEILING


func block_index(cell: Vector3i) -> int:
	return ((cell.x + HALF_SIZE) * WORLD_WIDTH + cell.z + HALF_SIZE) * COLUMN_HEIGHT + cell.y - BEDROCK_Y


func get_block(cell: Vector3i) -> int:
	if not is_world_cell(cell):
		return EMPTY
	return blocks[block_index(cell)] - 1


func refresh_surface(cell: Vector3i, block: int) -> void:
	var visible_block := EMPTY
	if block != EMPTY:
		for offset: Vector3i in BLOCK_NEIGHBORS:
			var neighbor := cell + offset
			if neighbor.y >= BEDROCK_Y and get_block(neighbor) == EMPTY:
				visible_block = block
				break
	if terrain.get_cell_item(cell) != visible_block:
		terrain.set_cell_item(cell, visible_block)


func update_block(cell: Vector3i, block: int) -> void:
	blocks[block_index(cell)] = block + 1
	refresh_surface(cell, block)
	for offset: Vector3i in BLOCK_NEIGHBORS:
		var neighbor := cell + offset
		if is_world_cell(neighbor):
			refresh_surface(neighbor, get_block(neighbor))


func make_blocks() -> MeshLibrary:
	var library := MeshLibrary.new()
	var colors := BLOCK_COLORS + [Color("#775436"), Color("#4b8446"), Color("#424b53")]
	for index in colors.size():
		var block := BoxMesh.new()
		var material := StandardMaterial3D.new()
		material.albedo_color = colors[index]
		block.material = material
		var collider := BoxShape3D.new()
		collider.size = Vector3.ONE
		library.create_item(index)
		library.set_item_mesh(index, block)
		library.set_item_shapes(index, [collider, Transform3D.IDENTITY])
	return library


func reset_player() -> void:
	for y in range(BUILD_CEILING - 1, BEDROCK_Y - 1, -1):
		if get_block(Vector3i(SPAWN.x, y, SPAWN.z)) != EMPTY:
			player.position = Vector3(SPAWN.x + 0.5, y + 1.05, SPAWN.z + 0.5)
			break
	player.velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not get_window().has_focus():
		return
	var movement := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		0,
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	).limit_length()
	var direction := player.basis * movement
	player.velocity.x = direction.x * 4.5
	player.velocity.z = direction.z * 4.5
	if player.is_on_floor():
		player.velocity.y = 6.0 if jump_requested else 0.0
	else:
		player.velocity.y -= 18.0 * delta
	jump_requested = false
	player.move_and_slide()
	if player.position.y < BEDROCK_Y - 5.0:
		reset_player()
	if pending_edit != 0:
		edit_block(pending_edit > 0)
		pending_edit = 0


func edit_block(place: bool) -> void:
	var origin := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * 6.0, TERRAIN_LAYER)
	var space := player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return

	var point: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var cell := terrain.local_to_map(point + normal * (0.01 if place else -0.01))
	if not is_world_cell(cell) or cell.y == BEDROCK_Y:
		return

	if place:
		var body_bounds := AABB(player.position - Vector3(0.28, 0, 0.28), Vector3(0.56, 1.72, 0.56))
		if get_block(cell) != EMPTY or body_bounds.intersects(AABB(Vector3(cell), Vector3.ONE)):
			return
		var occupancy := PhysicsShapeQueryParameters3D.new()
		occupancy.shape = placement_shape
		occupancy.transform.origin = terrain.map_to_local(cell)
		occupancy.collision_mask = ANIMAL_LAYER
		if space.intersect_shape(occupancy, 1).is_empty():
			update_block(cell, selected_block)
	elif get_block(cell) != EMPTY:
		update_block(cell, EMPTY)


func _draw() -> void:
	if world_view == null:
		return
	draw_texture_rect(world_view.get_texture(), Rect2(0, 0, 640, 360), false)
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 640, 30), Color("#16272bdf"))
	draw_string(font, Vector2(12, 21), "WASD 移动 · 空格跳跃 · 左挖右放 · Tab 返回 · Esc 起身", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_line(Vector2(313, 180), Vector2(327, 180), Color.WHITE, 2)
	draw_line(Vector2(320, 173), Vector2(320, 187), Color.WHITE, 2)

	for index in BLOCK_NAMES.size():
		var slot := Rect2(145 + index * 88, 318, 82, 32)
		draw_rect(slot, Color("#16272bea"))
		draw_rect(Rect2(slot.position + Vector2(7, 8), Vector2(16, 16)), BLOCK_COLORS[index])
		draw_rect(slot, Color("#ffda94") if index == selected_block else Color("#8ba19b"), false, 2)
		draw_string(font, slot.position + Vector2(28, 22), "%d %s" % [index + 1, BLOCK_NAMES[index]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		draw_rect(Rect2(224, 202, 192, 34), Color("#16272bea"))
		draw_string(font, Vector2(224, 225), "点击屏幕继续", HORIZONTAL_ALIGNMENT_CENTER, 192, 18, Color.WHITE)
