extends TestCase
## 时间轴（TL-01 / TL-02）：钟点换算、按表触发事件、跳钟点补触发、光照跟时间轴、卷帘门到点降下 / 天亮升起、HUD 钟点。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"


func test_def_math() -> void:
	var d := load(CampusTimeline.DEF_PATH) as TimelineDef
	check(d != null, "时间轴配置能加载")
	if d == null:
		return
	eq(d.validate().size(), 0, "配置校验通过 %s" % [d.validate()])
	eq(d.start_minute(), 17 * 60.0 + 5.0, "17:05 开场")
	eq(d.end_minute(), 24 * 60.0 + 360.0, "06:00 是第二天（过了午夜接着加）")
	eq(d.minute_of("05:30"), 24 * 60.0 + 330.0, "早于开场的钟点算第二天")
	eq(d.minute_at(0.0), d.start_minute(), "开局是 17:05")
	var study := d.minute_of("18:30")
	var first := d.segments[0].real_minutes * 60.0
	check(absf(d.seconds_at(study) - first) < 0.01, "放学这一段走完正好到 18:30")
	check(absf(d.minute_at(first + d.segments[1].real_minutes * 30.0) - (study + 105.0)) < 0.01, "晚自习走一半是 20:15")
	for m in [1030.0, 1200.0, 1400.0, 1500.0, 1790.0]:
		check(absf(d.minute_at(d.seconds_at(m)) - m) < 0.01, "钟点和游戏秒能来回换算（%s）" % TimelineDef.format(m))
	eq(d.minute_at(d.total_seconds() + 999.0), d.end_minute(), "走完停在 06:00")
	eq(TimelineDef.format(d.end_minute()), "06:00", "钟点格式")
	eq(TimelineDef.parse("25:00"), -1.0, "写错的钟点")
	# 坏配置能被校验出来
	var bad := d.duplicate() as TimelineDef
	var e := TimelineEvent.new()
	e.id = &"bad"
	e.time = "07:00"
	bad.events = [e]
	check(bad.validate().size() > 0, "事件钟点不在开场到结束之间要报错")


func test_level_timeline() -> void:
	var level := (load(LEVEL) as PackedScene).instantiate() as GameLevel
	level.spawn_npcs = false
	add_node(level)
	for i in 30:
		await tree.physics_frame
	var tl := level.timeline
	check(tl != null and tl.started, "关卡生成了时间轴并开始走")
	if tl == null:
		return
	eq(tl.clock_text(), "17:05", "开局 17:05")
	eq(tl.segment().label, "放学", "放学阶段")
	eq(level.clock_hud.time_text(), "17:05", "右上角显示钟点")
	var fired: Array[StringName] = []
	var on_event := func(id: StringName): fired.append(id)
	Events.timeline_event.connect(on_event)
	var lt := level.lighting
	# 正常走：放学这段走完 → 18:30，天黑、晚自习
	GameClock.step(tl.def.segments[0].real_minutes * 60.0)
	await tree.process_frame
	eq(tl.clock_text(), "18:30", "放学这段走完是 18:30")
	eq(tl.segment().label, "晚自习", "进入晚自习")
	check(fired.has(&"sunset") and fired.has(&"nightfall") and fired.has(&"evening_study"), "途中的事件都触发了 %s" % [fired])
	check(fired.find(&"sunset") < fired.find(&"nightfall"), "按钟点顺序触发")
	eq(lt.phase, &"night", "天黑了，光照切到夜里")
	eq(tl.phase_now(), &"night", "时间轴算出该是夜里")
	# 卷帘门：门位 lock 分 22 点（宿舍）和 23 点（教学楼）两批
	var nav := level.navigation
	var by_lock := {}
	for m in nav.shutters:
		by_lock.get_or_add(String((m as Node).get_meta("lock", "")), []).append(m)
	check(by_lock.has("curfew_22") and by_lock.has("curfew_23"), "卷帘门有 22 点、23 点两批")
	check(not nav.is_shutter_down(by_lock["curfew_23"][0]), "晚自习时卷帘门升着")
	# 跳钟点（控制台）：中间事件补触发
	Console.execute("time 22:00")
	await tree.process_frame
	eq(tl.clock_text(), "22:00", "跳到 22:00")
	check(fired.has(&"lights_out") and fired.has(&"content_update"), "22:00 熄灯、动漫更新")
	check(nav.is_shutter_down(by_lock["curfew_22"][0]), "22:00 宿舍楼卷帘门降下")
	check(not nav.is_shutter_down(by_lock["curfew_23"][0]), "教学楼卷帘门还没降")
	Console.execute("time 23:10")
	await tree.process_frame
	check(by_lock["curfew_23"].all(func(m): return nav.is_shutter_down(m)), "23:00 教学楼卷帘门全部降下")
	check(not tl.jump_to(tl.def.minute_of("20:00")), "不能往回跳")
	# 手动切光照后不跟时间轴，phase auto 恢复
	Console.execute("phase day")
	check(not lt.auto and lt.phase == &"day", "手动切到白天")
	Console.execute("time 05:40")
	await tree.process_frame
	eq(lt.phase, &"day", "手动切过，天亮事件不改光照")
	check(by_lock["curfew_23"].all(func(m): return not nav.is_shutter_down(m)) and not nav.is_shutter_down(by_lock["curfew_22"][0]),
		"05:30 天亮卷帘门全部升起")
	Console.execute("phase auto")
	eq(lt.phase, &"dusk", "回到跟时间轴：05:40 是天亮时的晨光")
	# 走到底
	var ended := [false]
	tl.ended.connect(func(): ended[0] = true)
	GameClock.step(tl.def.total_seconds())
	await tree.process_frame
	eq(tl.clock_text(), "06:00", "停在 06:00")
	check(ended[0] and tl.is_ended, "06:00 时间轴结束")
	eq(lt.phase, &"day", "天亮了")
	# 开场 17:05 的 school_out 在连信号之前就触发了
	check(fired.has(&"morning_study") and fired.size() == tl.def.events.size() - 1, "事件表全部触发一次（%d 个）" % fired.size())
	Events.timeline_event.disconnect(on_event)
