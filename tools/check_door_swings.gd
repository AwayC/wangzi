extends SceneTree
## 在实际 Demo 关卡里检查门扇和把手的完整摆动范围。
## 用法: Godot --headless --path . --script res://tools/check_door_swings.gd

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
const SAMPLES := 180
var _moving_bodies: Array[RID] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await root.get_node("App").wait_ready()
	var level := (load(LEVEL) as PackedScene).instantiate() as Node3D
	root.add_child(level)
	await create_timer(0.3).timeout
	var doors: Array = level.get("doors")
	var hinged: Array = level.get("hinged")
	for door in doors:
		for leaf in door.get("_leaves"):
			_moving_bodies.append(leaf[0].get_child(0).get_rid())
	for part in hinged:
		for child in part.target.get_children():
			if child is AnimatableBody3D:
				_moving_bodies.append(child.get_rid())
	for player in level.get_node(^"Players").get_children():
		_moving_bodies.append(player.get_rid())

	var space := level.get_world_3d().direct_space_state
	var fails := 0
	for door in doors:
		var obstacles := {}
		for leaf in door.get("_leaves"):
			var pivot: Node3D = leaf[0]
			var body: AnimatableBody3D = pivot.get_child(0)
			var boxes := _boxes(body, true)
			var base := Transform3D(Basis.IDENTITY, pivot.global_position)
			_sweep(space, obstacles, base, Basis.IDENTITY, leaf[1], leaf[2], boxes)
		if not obstacles.is_empty():
			print("ERR 门 %s %s %s %s" % [door.name, door.door_type, door.position, obstacles])
			fails += 1
	for part in hinged:
		var obstacles := {}
		var target: Node3D = part.target
		var boxes: Array = []
		for child in target.get_children():
			if child is AnimatableBody3D:
				boxes.append_array(_boxes(child, false))
		var base: Transform3D = target.get_parent().global_transform * Transform3D(Basis.IDENTITY, target.position)
		_sweep(space, obstacles, base, Basis.from_scale(target.scale), part.closed_yaw, part.open_yaw, boxes)
		if not obstacles.is_empty():
			print("ERR 合页 %s %s" % [level.get_path_to(target), obstacles])
			fails += 1
	var skipped: Array = load("res://game/world/door_builder.gd").SKIP_TYPES
	var expected := get_nodes_in_group("doors").filter(func(marker):
		return level.is_ancestor_of(marker) and not skipped.has(marker.get_meta("type", ""))).size()
	if doors.size() != expected or hinged.is_empty():
		push_error("门加载不全：平开门 %d/%d，合页门 %d" % [doors.size(), expected, hinged.size()])
		fails += 1
	print("RESULT doors=%d hinged=%d failed=%d" % [doors.size(), hinged.size(), fails])
	quit(1 if fails > 0 else 0)


func _boxes(body: AnimatableBody3D, include_handles: bool) -> Array:
	var out: Array = []
	for child in body.get_children():
		if child is CollisionShape3D:
			out.append([child.shape, body.transform * child.transform])
		elif include_handles and child is MeshInstance3D and child.mesh is BoxMesh and child.mesh.size.y < 0.1:
			var shape := BoxShape3D.new()
			shape.size = child.mesh.size
			out.append([shape, body.transform * child.transform])
	return out


func _sweep(space: PhysicsDirectSpaceState3D, obstacles: Dictionary, base: Transform3D, scale_basis: Basis,
		from_angle: float, to_angle: float, boxes: Array) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.exclude = _moving_bodies
	for i in SAMPLES + 1:
		var angle := lerpf(from_angle, to_angle, float(i) / SAMPLES)
		var pose := base * Transform3D(Basis(Vector3.UP, angle) * scale_basis, Vector3.ZERO)
		for box in boxes:
			query.shape = box[0]
			query.transform = pose * box[1]
			for hit in space.intersect_shape(query, 32):
				var path := str(hit.collider.get_path())
				if not obstacles.has(path):
					obstacles[path] = snappedf(rad_to_deg(absf(angle - from_angle)), 0.1)
