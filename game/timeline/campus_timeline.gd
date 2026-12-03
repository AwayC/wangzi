class_name CampusTimeline
extends Node
## 一天的时间轴（TL-01）+ 定时事件（TL-02）。GameLevel 加载时生成（节点名 Timeline），配置 data/defs/timeline/demo.tres（TimelineDef）。
##
## 校园钟点是游戏时间的函数：开局（start）以来的 GameClock 秒数，按各阶段的时长换算成 17:05 → 06:00 的钟点。
## 联机时 GameClock 由房主同步，所以两端算出来的钟点一样；事件两端各自按钟点触发（光照这种本机画面两端都做，
## 改世界状态的事在接事件的地方判断房主）。跳钟点（控制台 time、启动参数 --clock）只有房主能做，跳过的偏移广播给客户端。
##
##   timeline.minute()        校园分钟数（从开场那天 0 点起，过了午夜继续往上加，06:00 = 1800）
##   timeline.clock_text()    "22:13"
##   timeline.segment()       当前阶段（TimelineSegment，label 是"晚自习"这类显示名）
##   timeline.phase_now()     现在该是哪个光照时段（按表里已经过去的最后一个光照事件）
##   timeline.jump_to(分钟)   往后跳（房主），中间的事件按顺序补触发
## 信号：event_fired(事件, 晚了多少校园分钟)（跳钟点补触发的事件 late > 0）、segment_changed、ended；同时发 Events.timeline_event(id)。

signal event_fired(event: TimelineEvent, late_minutes: float)
signal segment_changed(segment: TimelineSegment)
signal ended

const DEF_PATH := "res://data/defs/timeline/demo.tres"

var def: TimelineDef
var started := false
var is_ended := false

var _origin := 0.0
## 跳钟点累计的游戏秒（房主改，广播给客户端）
var _offset := 0.0
var _events: Array[TimelineEvent] = []
var _next := 0
var _segment := -1


static func of(level: Node) -> CampusTimeline:
	return level.get_node_or_null(^"Timeline") as CampusTimeline


func build(timeline_def: TimelineDef = null) -> void:
	name = "Timeline"
	def = timeline_def if timeline_def != null else load(DEF_PATH) as TimelineDef
	_events = def.sorted_events()
	# 时钟一走就检查（不等下一帧 _process，GameClock.step 快进时事件立刻按顺序触发）
	GameClock.ticked.connect(_on_ticked)
	if not Console.has_command("time"):
		Console.register("time", _cmd_time, "time [HH:MM]  查看校园钟点，或往后跳到某个钟点（房主）")


func _exit_tree() -> void:
	if GameClock.ticked.is_connected(_on_ticked):
		GameClock.ticked.disconnect(_on_ticked)
	if Console.has_command("time"):
		Console.unregister("time")


## 开局：从这一刻起走钟点（联机时两端都在开局 RPC 里调，GameClock 刚归零）
func start() -> void:
	started = true
	is_ended = false
	_origin = GameClock.elapsed
	_offset = 0.0
	_next = 0
	_segment = -1
	var at := DebugArgs.get_str("clock", "")
	if at != "" and (not Net.is_online() or Net.is_host()):
		jump_to(def.minute_of(at))
	_update()


## 开局以来的游戏秒
func seconds() -> float:
	return GameClock.elapsed - _origin + _offset if started else 0.0


func minute() -> float:
	return def.minute_at(seconds())


func clock_text() -> String:
	return TimelineDef.format(minute())


func segment() -> TimelineSegment:
	return def.segments[def.segment_index(minute())]


## 现在该是哪个光照时段：钟点已经过去的最后一个光照事件（开场前 / 没有时是白天）
func phase_now() -> StringName:
	var p := &"day"
	var now := minute()
	for e in _events:
		if def.minute_of(e.time) > now:
			break
		if e.phase != &"":
			p = e.phase
	return p


## 某个校园分钟数还要多少真实秒才到（光照过渡用；时间倍率为 0 时返回 0）
func real_seconds_until(m: float) -> float:
	var scale := GameClock.time_scale
	if scale <= 0.0 or GameClock.paused:
		return 0.0
	return maxf(def.seconds_at(m) - seconds(), 0.0) / scale


## 往后跳到某个钟点（只有房主 / 单机能跳；只能往后），返回是否跳了
func jump_to(m: float) -> bool:
	if Net.is_online() and not Net.is_host():
		return false
	var now := minute()
	if m <= now or m < 0.0:
		return false
	_offset += def.seconds_at(minf(m, def.end_minute())) - seconds()
	if Net.is_online():
		_rpc_offset.rpc(_offset)
	_update()
	return true


@rpc("authority", "call_remote", "reliable")
func _rpc_offset(v: float) -> void:
	_offset = v
	_update()


func _on_ticked(_dt: float) -> void:
	if started:
		_update()


func _update() -> void:
	var now := minute()
	var si := def.segment_index(now)
	if si != _segment:
		_segment = si
		segment_changed.emit(def.segments[si])
	while _next < _events.size():
		var e := _events[_next]
		var at := def.minute_of(e.time)
		if at > now:
			break
		_next += 1
		event_fired.emit(e, now - at)
		Events.timeline_event.emit(e.id)
	if not is_ended and now >= def.end_minute():
		is_ended = true
		ended.emit()


func _cmd_time(a: PackedStringArray) -> String:
	if a.is_empty():
		return "%s（%s），已走 %.0f / %.0f 游戏秒" % [clock_text(), segment().label, seconds(), def.total_seconds()]
	var m := def.minute_of(a[0])
	if m < 0.0:
		return "用法：time HH:MM"
	if Net.is_online() and not Net.is_host():
		return "只有房主能跳钟点"
	if not jump_to(m):
		return "只能往后跳（现在 %s）" % clock_text()
	return "跳到 %s（%s）" % [clock_text(), segment().label]
