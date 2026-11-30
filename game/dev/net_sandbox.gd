extends Node3D
## 联机沙盒（原型 PT-01）：两名玩家在一块空地上走动，一盏灯验证房主权威的状态同步。
## 由房主通过 Net.start_scene 拉起；单机直接打开时只生成一个本地玩家。
## 冒烟测试（--smoke）：两端都就绪后房主自动开灯，3 秒后各自打印一行 SMOKE 结果。

const ADDRESS := "scenes/dev/net_sandbox"
const PlayerScript = preload("res://game/dev/sandbox_player.gd")
const LampScript = preload("res://game/dev/sandbox_lamp.gd")

var _players: Node3D
var _spawner: MultiplayerSpawner
var _hint: Label


func _ready() -> void:
	_build_world()
	_players = Node3D.new()
	_players.name = "Players"
	add_child(_players)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_players)
	_spawner.spawn_function = _spawn_player
	var lamp := LampScript.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0, 0, -4)
	add_child(lamp)
	_build_hint()
	if Net.is_online():
		if Net.is_host():
			Net.scene_all_ready.connect(_on_all_ready)
		Net.report_scene_ready(ADDRESS)
	else:
		_players.add_child(_spawn_player({"peer": 1, "role": Net.Role.PRINCE}))


func _exit_tree() -> void:
	if Net.scene_all_ready.is_connected(_on_all_ready):
		Net.scene_all_ready.disconnect(_on_all_ready)
	Controls.want_capture(false)
	Controls.unblock(&"menu")


func _on_all_ready(key: String) -> void:
	if key != ADDRESS:
		return
	GameClock.reset()
	for id in Net.players:
		_spawner.spawn({"peer": id, "role": Net.players[id]})
	if DebugArgs.has("smoke"):
		GameClock.after(1.0, func(): $Lamp.request_toggle())
	_rpc_begin.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_begin() -> void:
	if not Net.is_host():
		GameClock.reset()
	if DebugArgs.has("smoke"):
		GameClock.after(3.0, _report_smoke)


func _spawn_player(data: Dictionary) -> Node:
	var p := PlayerScript.new()
	p.name = "P%d" % data["peer"]
	p.peer_id = data["peer"]
	p.role = data["role"]
	p.position = Vector3(-1.5 if data["role"] == Net.Role.PRINCE else 1.5, 0.05, 0)
	return p


func _report_smoke() -> void:
	var other := ""
	for p in _players.get_children():
		if not p.is_local():
			other = "%.2f,%.2f" % [p.position.x, p.position.z]
	print("SMOKE role=%s players=%d lamp=%s other_pos=%s clock=%.1f" % [
		Net.role_name(Net.local_role()), _players.get_child_count(), $Lamp.lit, other, GameClock.elapsed])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu"):
		if Controls.is_blocked():
			Controls.unblock(&"menu")
		else:
			Controls.block(&"menu")
		_hint.visible = Controls.is_blocked()


func _build_world() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 0.2, 30)
	shape.shape = box
	shape.position.y = -0.1
	ground.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	mesh.position.y = -0.1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.5, 0.45)
	mesh.material_override = mat
	ground.add_child(mesh)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.6
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.14, 0.2)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.5, 0.6)
	env.environment = e
	add_child(env)


func _build_hint() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var tip := Label.new()
	tip.position = Vector2(16, 16)
	tip.text = "联机沙盒  WASD 移动 · Shift 跑 · E 开关灯 · Esc 释放鼠标"
	layer.add_child(tip)
	_hint = Label.new()
	_hint.position = Vector2(16, 48)
	_hint.text = "鼠标已释放，再按 Esc 回到游戏"
	_hint.visible = false
	layer.add_child(_hint)
