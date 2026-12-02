class_name NpcDirector
extends Node3D
## 生成和管理关卡里的 NPC（AI-01 ~ 09 的入口），GameLevel 加载时创建（节点名 NPCs，两端路径一致）。
##
## NPC 表：data/map/npcs.json，每项 {id, kind, at:[x,y,z], yaw, route:[[x,y,z]...]}。
##   kind：guard 保安（巡逻 → 听到 / 看见 → 查看）、teacher 班主任（先站着；点名 AI-05 等时间轴 TL-02）。
## 两端按表里的顺序生成同名的 NPC；状态机只在房主端跑（客户端 StateMachine.running = false），位置等由 Npc 自己同步。
## 调试（AI-09）：DebugDraw 打开时（F3 / --debug-draw）画每个 NPC 的视锥、最近听到的声音、寻路路线和当前状态。

const TABLE := "res://data/map/npcs.json"
const GUARD_STATES := {
	"Patrol": "res://game/ai/guard/guard_patrol.gd",
	"Investigate": "res://game/ai/guard/guard_investigate.gd",
}

var npcs: Array[Npc] = []


func build(level: Node3D, players: Node3D) -> void:
	name = "NPCs"
	var table: Array = []
	if FileAccess.file_exists(TABLE):
		table = JSON.parse_string(FileAccess.get_file_as_string(TABLE)).get("npcs", [])
	for e in table:
		var route: Array = []
		for p in e.get("route", []):
			route.append(_v(p))
		spawn(String(e.id), StringName(e.kind), _v(e.at), float(e.get("yaw", 0.0)), players, route)
	Log.info("NPC", "生成 NPC %d 个" % npcs.size())


## 生成一个 NPC（名字两端要一致）；route：巡逻路线（状态机进入第一个状态前就要设好）
func spawn(id: String, kind: StringName, at: Vector3, yaw_deg: float, players: Node3D, route: Array = []) -> Npc:
	var npc := Npc.new()
	npc.set_meta(&"route", route)
	npc.name = id
	npc.kind = kind
	npc.position = at
	npc.rotation_degrees.y = yaw_deg
	npc.set_meta(&"spawn", at)
	var senses := NpcPerception.new()
	senses.name = "Senses"
	var brain := StateMachine.new()
	brain.name = "Brain"
	brain.running = npc.is_authority()
	match kind:
		&"guard":
			senses.flashlight_range = 10.0
			for s in GUARD_STATES:
				var st: State = load(GUARD_STATES[s]).new()
				st.name = s
				brain.add_child(st)
			brain.initial_state = &"Patrol"
		_:
			senses.fov = 120.0
			var idle := NpcState.new()
			idle.name = "Idle"
			brain.add_child(idle)
	var lighting := CampusLighting.of(get_parent()) if get_parent() != null else null
	if lighting != null:
		senses.light_at = lighting.light_at
	npc.senses = senses
	npc.brain = brain
	npc.add_child(senses)
	add_child(npc)
	senses.setup(npc, players)
	# 状态机最后加：进入第一个状态时 NPC 的模型、导航都已就绪
	npc.add_child(brain)
	npcs.append(npc)
	return npc


func find(id: String) -> Npc:
	return get_node_or_null(NodePath(id)) as Npc


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# ---------------------------------------------------------------- 调试显示（AI-09）

func _process(_delta: float) -> void:
	if not DebugDraw.is_active():
		return
	for npc in npcs:
		var s := npc.senses
		var o := npc.global_position + Vector3.UP * 0.05
		var col := Color(1.0, 0.25, 0.2) if not s.visible_players.is_empty() else Color(1.0, 0.75, 0.2)
		var reach := lerpf(maxf(s.sight_range_dark, s.flashlight_range), s.sight_range, 1.0)
		DebugDraw.sector(o, npc.forward(), s.fov / 2.0, reach, col)
		if s.flashlight_range > 0.0:
			DebugDraw.sector(o, npc.forward(), s.fov / 2.0, s.sight_range_dark, Color(0.4, 0.5, 1.0))
		if not s.last_heard.is_empty() and Time.get_ticks_msec() / 1000.0 - float(s.last_heard.time) < 4.0:
			DebugDraw.circle(s.last_heard.pos, 0.6 + float(s.last_heard.strength), Color(0.3, 0.9, 1.0))
			DebugDraw.line(npc.eye_position(), s.last_heard.pos, Color(0.3, 0.9, 1.0))
		if npc.is_moving():
			var path := npc.agent.get_current_navigation_path()
			for k in path.size() - 1:
				DebugDraw.line(path[k] + Vector3.UP * 0.1, path[k + 1] + Vector3.UP * 0.1, Color(0.4, 1.0, 0.4))
		var st := npc.brain.current as NpcState
		DebugDraw.text_3d(npc.global_position + Vector3.UP * 2.1, "%s  %s" % [npc.name, st.debug_text() if st != null else "-"])
