class_name GameLevel
extends Node3D
## 关卡根节点（LV-01）：校园底图 Campus + 各分区场景 Areas/*，并在出生点生成两名玩家；按门位标记生成可开关的门（Doors/*），给家具里的抽屉、厕所隔间门等模型自带的活动部件生成交互（Drawers/*、HingedParts/*），给带轮子的家具生成推的交互（Pushables/*）。
##
## 联机流程同联机沙盒：房主通过 Net.start_scene 拉起，两端就绪后由房主在各自角色的出生点生成玩家；
## 单机直接打开时只生成王子。分区场景的约定见 LevelArea。
## 运行：tools/dual.sh --level=scenes/levels/demo/demo_level

signal players_spawned

## 生成 NPC（保安、班主任）；测试玩家机制时关掉，免得 AI 走过来挡路。启动参数 --no-npc 也会关掉
var spawn_npcs := true

var players: Node3D
var doors: Array[Door] = []
var drawers: Array[Drawer] = []
var hinged: Array[HingedPart] = []
var pushables: Array[Pushable] = []
## 昼夜光照（白天 / 傍晚 / 夜里，夜灯、调色），见 CampusLighting
var lighting: CampusLighting
## 一天的时间轴（校园钟点、定时事件），见 CampusTimeline
var timeline: CampusTimeline
var clock_hud: ClockHud
var navigation: NpcNavigation
var npc_director: NpcDirector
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
	pushables = Pushable.build_all(self, seating, players)
	# 昼夜光照：要在门之后（安全出口灯按门洞挂）、NPC 之前（AI 视觉用它的亮度）
	lighting = CampusLighting.new()
	add_child(lighting)
	lighting.build(self)
	lighting.set_night_brightness(Settings.night_brightness())  # 设置界面的"夜间亮度"
	Settings.changed.connect(_on_settings_changed)
	# AI：导航网格 + 门的导航连接，再生成 NPC（两端一样，状态机只在房主端跑）
	navigation = NpcNavigation.new()
	add_child(navigation)
	navigation.build(self, doors)
	npc_director = NpcDirector.new()
	add_child(npc_director)
	if spawn_npcs and not DebugArgs.has("no-npc"):
		npc_director.build(self, players)
	# 时间轴：到点切光照、降 / 升卷帘门、弹提示；联机时开局 RPC 里两端一起开始走
	timeline = CampusTimeline.new()
	add_child(timeline)
	timeline.build()
	timeline.event_fired.connect(_on_timeline_event)
	lighting.timeline_phase = timeline.phase_now
	_build_clock_hud()
	if Net.is_online():
		if Net.is_host():
			Net.scene_all_ready.connect(_on_all_ready)
		Net.report_scene_ready(address())
	else:
		players.add_child(_spawn_player({"peer": 1, "role": Net.Role.PRINCE}))
		timeline.start()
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
	timeline.start()
	players_spawned.emit()
	if DebugArgs.has("smoke"):
		_smoke_doors()


## 联机冒烟（tools/net_smoke.sh 第二阶段）：王子开天文社门应被拒，小赤佬开天文社门、一间办公室门和一个抽屉应成功，
## 小赤佬推天文社电脑桌往东 1 m 再放开，两端状态一致；保安在巡逻、客户端看到他在动（位置同步）
func _smoke_doors() -> void:
	var me: PlayerController = null
	for p in players.get_children():
		if (p as PlayerController).is_local():
			me = p
	var astro := _first_door("astronomy")
	var office := _first_door("office")
	var desk: Pushable = pushables[0] if not pushables.is_empty() else null
	var desk_x := desk.prop.global_position.x if desk != null else 0.0
	if Net.is_host():
		GameClock.after(0.5, func(): astro.interact(me))
	else:
		GameClock.after(1.2, func():
			astro.interact(me)
			office.interact(me)
			drawers[0].interact(me)
			# 推桌子：先站到桌子西边（位置同步给房主），再请求抓住、往东推 1 m、放开
			if desk != null:
				me.global_position = desk.prop.global_position + Vector3(-1.05, 0.02, 0))
		if desk != null:
			GameClock.after(1.6, func(): desk.interact(me))
			GameClock.after(2.0, func():
				for i in 10:
					me.global_position.x += 0.1
					desk.follow(me, 0.05))
			GameClock.after(2.4, func(): desk.release(me))
	GameClock.after(3.0, func():
		var pushed := desk != null and desk.pusher == 0 and absf(desk.prop.global_position.x - desk_x - 1.0) < 0.05
		# 保安只在房主端算：客户端的保安离开了出生点 = 位置同步过来了
		var guard := npc_director.find("Guard") if npc_director != null else null
		var guard_moved := guard != null and guard.global_position.distance_to(guard.get_meta(&"spawn", guard.global_position)) > 0.5
		print("SMOKE_DOORS role=%s doors=%d drawers=%d astronomy=%s office=%s drawer=%s desk=%s guard=%s" % [
			Net.role_name(Net.local_role()), doors.size(), drawers.size(), astro.is_open, office.is_open, drawers[0].is_open, pushed, guard_moved]))


## 时间轴事件：光照、卷帘门两端各自做（导航只有房主在用，客户端做了也无妨），提示两端都弹；
## 跳钟点补触发的事件（late > 0）光照按剩下的过渡时间切，过时太久的提示不弹
func _on_settings_changed(_s: GameSettings) -> void:
	if lighting != null:
		lighting.set_night_brightness(Settings.night_brightness())


func _on_timeline_event(e: TimelineEvent, late: float) -> void:
	if e.phase != &"" and lighting != null:
		var fade_end := timeline.def.minute_of(e.time) + e.fade_minutes
		lighting.follow_timeline(e.phase, timeline.real_seconds_until(fade_end))
	for lock in e.locks():
		var n := navigation.set_shutters(lock, not e.shutter_open) if navigation != null else 0
		Log.info("Timeline", "%s 卷帘门 %s：%d 道" % [TimelineDef.format(timeline.minute()), "升起" if e.shutter_open else "降下", n])
	if e.notice != "" and late < 1.0:
		UI.toast("%s  %s" % [e.time, e.notice])


func _build_clock_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	layer.layer = 10
	add_child(layer)
	clock_hud = ClockHud.new()
	clock_hud.timeline = timeline
	layer.add_child(clock_hud)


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
