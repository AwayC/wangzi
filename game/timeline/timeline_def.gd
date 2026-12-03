class_name TimelineDef
extends Def
## 一天的时间轴配置（TL-01 / TL-02，放 data/defs/timeline/<id>.tres）：阶段（各段校园时间用多少游戏时间走完）+ 定时事件表。
## 钟点都写 "HH:MM"；早于开场钟点（segments[0].start）的算第二天。数值待 DS-03 定稿，先按关卡文档的作息填。

@export var segments: Array[TimelineSegment] = []
## 结束钟点（最后一个阶段走到这里，TL-06）
@export var end := "06:00"
@export var events: Array[TimelineEvent] = []


## "HH:MM" → 从开场那天 0 点起的分钟数（早于开场的加一天）
func minute_of(text: String) -> float:
	var m := parse(text)
	if m < 0.0:
		return -1.0
	if not segments.is_empty() and m < parse(segments[0].start):
		m += 1440.0
	return m


func start_minute() -> float:
	return minute_of(segments[0].start) if not segments.is_empty() else 0.0


func end_minute() -> float:
	return minute_of(end)


## 第 i 段的 [开始分钟, 结束分钟]
func segment_span(i: int) -> Vector2:
	var a := minute_of(segments[i].start)
	var b := minute_of(segments[i + 1].start) if i + 1 < segments.size() else end_minute()
	return Vector2(a, b)


## 整天用多少游戏秒
func total_seconds() -> float:
	var s := 0.0
	for seg in segments:
		s += seg.real_minutes * 60.0
	return s


## 游戏秒（从开场算）→ 校园分钟
func minute_at(seconds: float) -> float:
	var t := maxf(seconds, 0.0)
	for i in segments.size():
		var span := segment_span(i)
		var len_s := segments[i].real_minutes * 60.0
		if t < len_s or i == segments.size() - 1:
			return minf(span.x + (span.y - span.x) * clampf(t / len_s, 0.0, 1.0), span.y)
		t -= len_s
	return start_minute()


## 校园分钟 → 游戏秒（从开场算）
func seconds_at(minute: float) -> float:
	var s := 0.0
	for i in segments.size():
		var span := segment_span(i)
		var len_s := segments[i].real_minutes * 60.0
		if minute <= span.y or i == segments.size() - 1:
			return s + len_s * clampf((minute - span.x) / (span.y - span.x), 0.0, 1.0)
		s += len_s
	return s


## 某个校园分钟所在的阶段下标
func segment_index(minute: float) -> int:
	for i in segments.size():
		if minute < segment_span(i).y:
			return i
	return segments.size() - 1


## 事件按钟点排好（同一钟点保持表里的顺序）
func sorted_events() -> Array[TimelineEvent]:
	var out: Array[TimelineEvent] = events.duplicate()
	var order := {}
	for i in out.size():
		order[out[i]] = i
	out.sort_custom(func(a: TimelineEvent, b: TimelineEvent):
		var ma := minute_of(a.time)
		var mb := minute_of(b.time)
		return ma < mb if ma != mb else order[a] < order[b])
	return out


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if segments.is_empty():
		errs.append("没有阶段")
		return errs
	var last := -1.0
	for s in segments:
		var m := minute_of(s.start)
		if m < 0.0:
			errs.append("阶段 %s 的钟点写错了：%s" % [s.id, s.start])
		elif m <= last:
			errs.append("阶段 %s 的开始钟点没有按顺序" % s.id)
		if s.real_minutes <= 0.0:
			errs.append("阶段 %s 的时长要大于 0" % s.id)
		last = m
	if minute_of(end) <= last:
		errs.append("结束钟点 %s 要在最后一个阶段之后" % end)
	var ids := {}
	for e in events:
		if e.id == &"":
			errs.append("有事件没写 id")
		elif ids.has(e.id):
			errs.append("事件 id 重复：%s" % e.id)
		ids[e.id] = true
		var m := minute_of(e.time)
		if m < 0.0 or m < start_minute() or m > end_minute():
			errs.append("事件 %s 的钟点 %s 不在开场到结束之间" % [e.id, e.time])
		if e.phase != &"" and not [&"day", &"dusk", &"night"].has(e.phase):
			errs.append("事件 %s 的光照时段只能是 day / dusk / night" % e.id)
	return errs


## "HH:MM" → 当天分钟数（写错返回 -1）
static func parse(text: String) -> float:
	var p := text.strip_edges().split(":")
	if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int():
		return -1.0
	var h := int(p[0])
	var mi := int(p[1])
	if h < 0 or h > 23 or mi < 0 or mi > 59:
		return -1.0
	return h * 60.0 + mi


## 分钟数（可以超过一天）→ "HH:MM"
static func format(minute: float) -> String:
	var m := int(floor(minute)) % 1440
	return "%02d:%02d" % [m / 60, m % 60]
