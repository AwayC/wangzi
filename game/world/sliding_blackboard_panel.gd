extends Toggleable
## 单块推拉绿板。交互和联机状态沿用 Toggleable。

@export var closed_x: float

@onready var _open_x := position.x

var _motion: Tween


func _ready() -> void:
	set_initial(true)


func interact_prompt(_player: Node) -> String:
	return "合上绿板" if is_open else "推开绿板"


func _apply_state(open: bool, animate: bool) -> void:
	if _motion != null:
		_motion.kill()
	var destination := _open_x if open else closed_x
	if not animate:
		position.x = destination
		return
	var duration := maxf(0.06, 0.55 * absf(position.x - destination) / absf(_open_x - closed_x))
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(self, "position:x", destination, duration)
