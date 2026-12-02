extends NpcState
## 保安查看：快步走到可疑的位置（听到声音的地方 / 看见人的地方），到了原地转一圈张望，没发现什么就回去巡逻。
## 查看途中又听到更响的声音、或看见玩家：更新目标（看见玩家时一直盯着他最新的位置）。
## 追人、抓人（AI-08）之后接：现在看见玩家只是一直跟过去查看。

const LOOK_TIME := 3.5

var target := Vector3.ZERO
var reason := ""
var _looking := 0.0
var _done := false


func enter(msg: Dictionary = {}) -> void:
	target = msg.get("pos", npc.global_position)
	reason = msg.get("reason", "")
	_looking = 0.0
	_done = false
	senses.heard.connect(_on_heard)
	npc.move_to(target, true)


func exit() -> void:
	senses.heard.disconnect(_on_heard)


func update(delta: float) -> void:
	if not senses.visible_players.is_empty():
		var p := senses.visible_players[0]
		if p.global_position.distance_to(target) > 0.8:
			target = p.global_position
			reason = "看见人"
			npc.move_to(target, true)
		_looking = 0.0
		return
	if npc.is_moving():
		return
	# 到了：原地转一圈
	_looking += delta
	var a := _looking / LOOK_TIME * TAU
	npc.face(npc.global_position + Vector3(sin(a), 0, cos(a)) * 3.0)
	if _looking >= LOOK_TIME:
		_done = true


func check_transition() -> StringName:
	return &"Patrol" if _done else &""


func _on_heard(pos: Vector3, strength: float, _source: Node) -> void:
	var last: float = senses.last_heard.get("strength", 0.0)
	if strength >= last * 0.8 or pos.distance_to(target) < 4.0:
		target = pos
		reason = "听到声音（强度 %.2f）" % strength
		_looking = 0.0
		npc.move_to(target, true)


func debug_text() -> String:
	return "查看：%s" % reason
