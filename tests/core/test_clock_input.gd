extends TestCase
## 游戏时钟（FW-03）、输入服务（FW-05）。


func before_each() -> void:
	await App.wait_ready()
	GameClock.reset()
	GameClock.paused = false
	GameClock.time_scale = 1.0


func after_each() -> void:
	GameClock.reset()
	GameClock.paused = false
	GameClock.time_scale = 1.0
	for r in Controls.block_reasons():
		Controls.unblock(r)
	Controls.want_capture(false)


func test_clock_scale_and_pause() -> void:
	GameClock.time_scale = 4.0
	GameClock.advance(0.5)
	near(GameClock.elapsed, 2.0, 0.0001, "倍率 4 时 0.5 真实秒 = 2 游戏秒")
	GameClock.paused = true
	GameClock.advance(10.0)
	near(GameClock.elapsed, 2.0, 0.0001, "暂停时不走时")
	GameClock.paused = false
	GameClock.time_scale = 0.0
	GameClock.advance(10.0)
	near(GameClock.elapsed, 2.0, 0.0001, "倍率 0 时不走时")


func test_clock_timers() -> void:
	var log: Array = []
	GameClock.after(1.0, func(): log.append("a"))
	var b := GameClock.after(2.0, func(): log.append("b"))
	GameClock.after(3.0, func(): log.append("c"))
	GameClock.cancel(b)
	GameClock.step(5.0)
	eq(log, ["a", "c"], "一次跨过多个触发点时按时间先后触发，被取消的不触发")
	eq(GameClock.timer_count(), 0, "一次性计时器触发后移除")

	var ticks := [0]
	var id := GameClock.every(1.0, func():
		ticks[0] += 1
		return ticks[0] < 3)
	GameClock.step(2.5)
	eq(ticks[0], 2, "周期计时器：2.5 秒触发 2 次")
	GameClock.step(10.0)
	eq(ticks[0], 3, "回调返回 false 后停止")
	check(not GameClock.is_active(id), "停止后不再活跃")


func test_clock_wait_and_sync() -> void:
	var done := [false]
	var waiter := func():
		await GameClock.wait(2.0)
		done[0] = true
	waiter.call()
	GameClock.step(1.0)
	check(not done[0], "没到时间不会继续")
	GameClock.sync_to(2.5)
	check(done[0], "sync_to 对齐到房主时间时触发等待")
	near(GameClock.elapsed, 2.5, 0.0001, "sync_to 设置时间")
	GameClock.sync_to(1.0)
	near(GameClock.elapsed, 2.5, 0.0001, "sync_to 不回退")


func test_input_actions_registered() -> void:
	for a in InputBindings.DEFAULTS:
		check(InputMap.has_action(a), "默认动作已注册：%s" % a)
	var evs := InputMap.action_get_events(&"move_forward")
	check(evs.any(func(e): return e is InputEventKey and e.physical_keycode == KEY_W), "move_forward 绑定 W")


func test_input_block_and_capture() -> void:
	var changes: Array = []
	var cb := func(b): changes.append(b)
	Controls.blocked_changed.connect(cb)
	Controls.want_capture(true)
	eq(Controls.applied_mouse_mode, Input.MOUSE_MODE_CAPTURED, "需要捕获且没被屏蔽时捕获鼠标")
	Controls.block(&"menu")
	Controls.block(&"computer")
	eq(Controls.applied_mouse_mode, Input.MOUSE_MODE_VISIBLE, "被屏蔽时释放鼠标")
	eq(Controls.move_vector(), Vector2.ZERO, "被屏蔽时没有移动输入")
	Controls.unblock(&"menu")
	check(Controls.is_blocked(), "还有一个来源时仍然屏蔽")
	Controls.unblock(&"computer")
	eq(Controls.applied_mouse_mode, Input.MOUSE_MODE_CAPTURED, "全部解除后恢复捕获")
	eq(changes, [true, false], "屏蔽状态只在首次屏蔽和全部解除时通知")
	Controls.blocked_changed.disconnect(cb)


func test_input_device_detection() -> void:
	Controls.note_event(InputEventKey.new())
	eq(Controls.device, Controls.Device.KEYBOARD_MOUSE, "按键 → 键鼠")
	var small := InputEventJoypadMotion.new()
	small.axis_value = 0.1
	Controls.note_event(small)
	eq(Controls.device, Controls.Device.KEYBOARD_MOUSE, "摇杆小幅漂移不切换")
	Controls.note_event(InputEventJoypadButton.new())
	eq(Controls.device, Controls.Device.GAMEPAD, "手柄按键 → 手柄")
	Controls.note_event(InputEventMouseMotion.new())
	eq(Controls.device, Controls.Device.KEYBOARD_MOUSE, "鼠标移动 → 键鼠")
