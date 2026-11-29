class_name State
extends Node
## 状态机里的一个状态。作为 StateMachine 的子节点，节点名就是状态名。
## 覆盖需要的方法；要切换时调用 machine.transition_to(&"别的状态")，
## 或者在 check_transition() 里返回目标状态名（每帧检查，返回 &"" 表示不切换）。

var machine: StateMachine


func enter(_msg: Dictionary = {}) -> void:
	pass


func exit() -> void:
	pass


func update(_delta: float) -> void:
	pass


func physics_update(_delta: float) -> void:
	pass


func check_transition() -> StringName:
	return &""
