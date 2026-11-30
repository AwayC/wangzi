extends TestCase
## 状态机（FW-14）、调试绘制（FW-15）。

const ProbeState = preload("res://tests/fixtures/probe_state.gd")


func _make_machine(initial: StringName) -> StateMachine:
	var m := StateMachine.new()
	m.initial_state = initial
	for n in [&"Idle", &"Walk", &"Run"]:
		var s := ProbeState.new()
		s.name = n
		m.add_child(s)
	return m


func test_fsm_initial_and_transition() -> void:
	var m := _make_machine(&"Walk")
	var changes: Array = []
	m.state_changed.connect(func(f, t): changes.append([f, t]))
	add_node(m)
	eq(m.current_name(), &"Walk", "进树后进入 initial_state")
	m.transition_to(&"Run", {"speed": 5})
	var walk: ProbeState = m.get_node("Walk")
	var run: ProbeState = m.get_node("Run")
	eq(walk.log, ["enter", "exit"], "旧状态先 exit")
	eq(run.last_msg, {"speed": 5}, "新状态 enter 收到 msg")
	eq(changes, [[&"", &"Walk"], [&"Walk", &"Run"]], "state_changed 带上来源和目标（进入初始状态时来源为空）")
	m.transition_to(&"Fly")
	eq(m.current_name(), &"Run", "不存在的状态不切换")


func test_fsm_check_transition_and_running() -> void:
	var m := _make_machine(&"")
	add_node(m)
	eq(m.current_name(), &"Idle", "没设 initial_state 时进入第一个子状态")
	var idle: ProbeState = m.get_node("Idle")
	idle.goto = &"Walk"
	m._process(0.016)
	eq(m.current_name(), &"Walk", "check_transition 返回目标后切换")
	var walk: ProbeState = m.get_node("Walk")
	m.running = false
	walk.goto = &"Run"
	m._process(0.016)
	eq(m.current_name(), &"Walk", "running = false 时不驱动")
	check(m.debug_text().begins_with("Walk"), "调试文字以当前状态开头：%s" % m.debug_text())


func test_debug_draw_lifetime() -> void:
	await App.wait_ready()
	var was := DebugDraw.shown
	DebugDraw.set_shown(false)
	DebugDraw.line(Vector3.ZERO, Vector3.ONE)
	eq(DebugDraw.shape_count(), 0, "关闭显示时调用直接忽略")
	DebugDraw.set_shown(true)
	DebugDraw.line(Vector3.ZERO, Vector3.ONE)
	DebugDraw.sector(Vector3.ZERO, Vector3.FORWARD, 45.0, 10.0, Color.YELLOW, 5.0)
	DebugDraw.text_3d(Vector3.UP, "Patrol")
	eq(DebugDraw.shape_count(), 2, "打开后记录图形")
	await wait_frames(2)
	eq(DebugDraw.shape_count(), 1, "只画一帧的线重建后去掉，带时长的扇形保留")
	eq(DebugDraw.text_count(), 0, "只画一帧的文字去掉")
	DebugDraw.set_shown(false)
	eq(DebugDraw.shape_count(), 0, "关闭显示时清空")
	DebugDraw.set_shown(was)
