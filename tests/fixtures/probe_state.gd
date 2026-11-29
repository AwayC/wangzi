extends State
## 测试用状态：记录进入 / 退出，可指定下一个状态。

var log: Array = []
var last_msg: Dictionary = {}
var goto: StringName = &""


func enter(msg: Dictionary = {}) -> void:
	log.append("enter")
	last_msg = msg


func exit() -> void:
	log.append("exit")


func check_transition() -> StringName:
	return goto
