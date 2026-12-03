class_name TimelineSegment
extends Resource
## 时间轴的一个阶段（TimelineDef.segments 的一项）：从 start 开始，到下一个阶段的 start（最后一个到 TimelineDef.end）结束。
## 这一段校园时间用 real_minutes 分钟的游戏时间走完（GameClock 的秒，受 --time-scale 影响），各段可以快慢不同。

@export var id: StringName = &""
## 显示名（HUD 上钟点下面那行）
@export var label := ""
## 开始钟点 "HH:MM"
@export var start := "17:05"
## 这一段用多少分钟游戏时间走完（DS-03 定）
@export var real_minutes := 5.0
