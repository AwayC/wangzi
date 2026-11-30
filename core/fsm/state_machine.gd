class_name StateMachine
extends Node
## 节点式状态机（FW-14）：子节点是 State，节点名就是状态名。
##
##   Guard (CharacterBody3D)
##     StateMachine (initial_state = "Patrol")
##       Patrol (extends State)
##       Investigate (extends State)
##
## 每帧：当前状态 update() → check_transition()；物理帧：physics_update()。
## 切换顺序：旧状态 exit() → 新状态 enter(msg) → 发 state_changed。
## 联机时状态机只在房主端运行（客户端只同步表现）。

signal state_changed(from: StringName, to: StringName)

@export var initial_state: StringName = &""
## 关掉后不再驱动 update / physics_update（例如客户端上的 AI）
@export var running := true

var current: State
var _states := {}  # StringName -> State
var _history: Array[StringName] = []


func _ready() -> void:
	for c in get_children():
		if c is State:
			_states[StringName(c.name)] = c
			(c as State).machine = self
	if _states.is_empty():
		return
	var first: StringName = initial_state if initial_state != &"" else StringName(get_child(0).name)
	transition_to(first)


func transition_to(state_name: StringName, msg: Dictionary = {}) -> void:
	if not _states.has(state_name):
		Log.error("StateMachine", "%s 没有状态 %s（已有：%s）" % [get_path(), state_name, _states.keys()])
		return
	var from: StringName = current_name()
	if current != null:
		current.exit()
	current = _states[state_name]
	_history.append(state_name)
	if _history.size() > 16:
		_history.pop_front()
	current.enter(msg)
	state_changed.emit(from, state_name)


func current_name() -> StringName:
	return StringName(current.name) if current != null else &""


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


## 最近的状态记录（调试显示用）
func history() -> Array[StringName]:
	return _history.duplicate()


func debug_text() -> String:
	var prev := _history.slice(maxi(0, _history.size() - 4), maxi(0, _history.size() - 1))
	return "%s（之前：%s）" % [current_name(), " → ".join(prev.map(func(s): return str(s)))]


func _process(delta: float) -> void:
	if not running or current == null:
		return
	current.update(delta)
	var next := current.check_transition()
	if next != &"" and next != current_name():
		transition_to(next)


func _physics_process(delta: float) -> void:
	if running and current != null:
		current.physics_update(delta)
