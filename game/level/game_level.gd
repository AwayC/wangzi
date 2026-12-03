class_name GameLevel
extends Node3D
## 关卡根节点（LV-01）：校园底图 Campus + 各分区场景 Areas/*，并在出生点生成两名玩家；按门位标记生成可开关的门（Doors/*），给家具里的抽屉、厕所隔间门等模型自带的活动部件生成交互（Drawers/*、HingedParts/*）。
##
## 联机流程同联机沙盒：房主通过 Net.start_scene 拉起，两端就绪后由房主在各自角色的出生点生成玩家；
## 单机直接打开时只生成王子。分区场景的约定见 LevelArea。
## 运行：tools/dual.sh --level=scenes/levels/demo/demo_level

signal players_spawned

var players: Node3D
var doors: Array[Door] = []
var drawers: Array[Drawer] = []
var hinged: Array[HingedPart] = []
var _spawner: MultiplayerSpawner
var _hint: Label


func _ready() -> void:
	players = Node3D.new()
	players.name = "Players"
	add_child(players)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(players)
	_spawner.spawn_function = _spawn_player
	_build_hint()
	if DebugArgs.has("direct-level") and address() == DebugArgs.get_str("level"):
		# 直接启动的关卡等房主发出开始信号，再参与联机就绪握手。
		await Net.scene_requested
	# 门：等碰撞体进入物理空间后按门位标记量门洞、生成（两端各自生成，结果一致）
	await get_tree().physics_frame
	doors = DoorBuilder.build_all(self)
	drawers = Drawer.build_all(self)
	hinged = HingedPart.build_all(self)
	var seating := Seating.new()
	seating.name = "Seating"
	add_child(seating)
	seating.build(self, players)
	if Net.is_online():
		if Net.is_host():
			Net.scene_all_ready.connect(_on_all_ready)
		Net.report_scene_ready(address())
	else:
		players.add_child(_spawn_player({"peer": 1, "role": Net.Role.PRINCE}))
		players_spawned.emit()


func _exit_tree() -> void:
	if Net.scene_all_ready.is_connected(_on_all_ready):
		Net.scene_all_ready.disconnect(_on_all_ready)
	Controls.want_capture(false)
	Controls.unblock(&"menu")


## 场景地址（和 SceneFlow / Net.start_scene 用的一致）
func address() -> String:
	return scene_file_path.trim_prefix("res://").trim_suffix(".tscn")


func areas() -> Array[LevelArea]:
	var out: Array[LevelArea] = []
	for n in find_children("*", "LevelArea", true, false):
		out.append(n as LevelArea)
	return out


func area(id: String) -> LevelArea:
	for a in areas():
		if a.area_id == id:
			return a
	return null


## 某个角色的出生点：优先找指定角色的，其次找"任意"的
func spawn_point(role: int) -> SpawnPoint:
	var any: SpawnPoint = null
	for a in areas():
		for sp in a.spawn_points():
			if sp.role == role:
				return sp
			if sp.role == 0 and any == null:
				any = sp
	return any


func _on_all_ready(key: String) -> void:
	if key != address():
		return
	GameClock.reset()
	for id in Net.players:
		_spawner.spawn({"peer": id, "role": Net.players[id]})
	_rpc_begin.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_begin() -> void:
	if not Net.is_host():
		GameClock.reset()
	players_spawned.emit()
	if DebugArgs.has("smoke"):
		_smoke_doors()


## 联机冒烟（tools/net_smoke.sh 第二阶段）：王子开天文社门应被拒，小赤佬开天文社门、一间办公室门和一个抽屉应成功，两端状态一致
func _smoke_doors() -> void:
	var me: PlayerController = null
	for p in players.get_children():
		if (p as PlayerController).is_local():
			me = p
	var astro := _first_door("astronomy")
	var office := _first_door("office")
	if Net.is_host():
		GameClock.after(0.5, func(): astro.interact(me))
	else:
		GameClock.after(1.2, func():
			astro.interact(me)
			office.interact(me)
			drawers[0].interact(me))
	GameClock.after(3.0, func():
		print("SMOKE_DOORS role=%s doors=%d drawers=%d astronomy=%s office=%s drawer=%s" % [
			Net.role_name(Net.local_role()), doors.size(), drawers.size(), astro.is_open, office.is_open, drawers[0].is_open]))


func _first_door(type: String) -> Door:
	for d in doors:
		if d.door_type == type:
			return d
	return null


func _spawn_player(data: Dictionary) -> Node:
	var p := PlayerController.new()
	p.name = "P%d" % data["peer"]
	p.peer_id = data["peer"]
	p.role = data["role"]
	var sp := spawn_point(data["role"])
	if sp != null:
		p.position = sp.global_position + Vector3.UP * 0.05
		p.rotation.y = sp.global_rotation.y
	else:
		push_warning("GameLevel: 没有角色 %d 的出生点，放在原点" % data["role"])
		p.position = Vector3(0, 1, 0)
	return p


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu"):
		if Controls.is_blocked():
			Controls.unblock(&"menu")
		else:
			Controls.block(&"menu")
		_hint.visible = Controls.is_blocked()


func _build_hint() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hint = Label.new()
	_hint.position = Vector2(16, 16)
	_hint.text = "鼠标已释放，再按 Esc 回到游戏"
	_hint.visible = false
	layer.add_child(_hint)
