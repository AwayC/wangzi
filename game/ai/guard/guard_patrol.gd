extends NpcState
## 保安巡逻：沿路线点依次走，到一个点停一会儿、左右张望，再走下一个；走到头原路返回（往返）。
## 听到声音 → Investigate（过去查看）。看见玩家 → Investigate（先过去查看；追人 AI-08 之后接）。
## 路线：Npc 的 meta "route"（世界坐标数组，NpcDirector 从 data/map/npc_routes.json 读）。

const PAUSE := 1.6

var _route: Array = []
var _i := 0
var _dir := 1
var _pause := 0.0
var _go := &""
var _msg := {}


func enter(_m: Dictionary = {}) -> void:
	_route = npc.get_meta(&"route", [])
	_go = &""
	senses.heard.connect(_on_heard)
	senses.saw.connect(_on_saw)
	if _route.is_empty():
		npc.stop()
		return
	# 从最近的路线点接着走
	var best := INF
	for k in _route.size():
		var d: float = npc.global_position.distance_to(_route[k])
		if d < best:
			best = d
			_i = k
	_pause = 0.0
	npc.move_to(_route[_i])


func exit() -> void:
	senses.heard.disconnect(_on_heard)
	senses.saw.disconnect(_on_saw)


func update(delta: float) -> void:
	if _route.is_empty() or npc.is_moving():
		return
	if _pause <= 0.0:
		_pause = PAUSE
	_pause -= delta
	# 停下时左右看看
	var side := npc.global_basis.x * sin(_pause * 2.5) * 2.0
	npc.face(npc.global_position + npc.forward() * 3.0 + side)
	if _pause <= 0.0:
		_advance()
		npc.move_to(_route[_i])


func _advance() -> void:
	if _route.size() < 2:
		return
	if _i + _dir < 0 or _i + _dir >= _route.size():
		_dir = -_dir
	_i += _dir


func check_transition() -> StringName:
	if _go != &"":
		machine.transition_to(_go, _msg)
	return &""


func _on_heard(pos: Vector3, strength: float, _source: Node) -> void:
	_go = &"Investigate"
	_msg = {"pos": pos, "reason": "听到声音（强度 %.2f）" % strength}


func _on_saw(player: Node3D) -> void:
	_go = &"Investigate"
	_msg = {"pos": player.global_position, "reason": "看见人"}


func debug_text() -> String:
	return "巡逻 %d/%d" % [_i + 1, _route.size()] if not _route.is_empty() else "巡逻（没有路线）"
