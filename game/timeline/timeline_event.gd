class_name TimelineEvent
extends Resource
## 定时事件（TimelineDef.events 的一项，TL-02）：到 time 钟点时触发一次。
## 触发时：发 Events.timeline_event(id)（点名、软件更新等系统按 id 接）；notice 不为空时弹提示；
## 下面几个字段是关卡直接处理的动作（GameLevel 接线）：
##   phase          切昼夜光照（day / dusk / night），fade_minutes 是过渡用的校园分钟数
##   shutter_locks  卷帘门（门位 lock，如 "curfew_23"，多个用逗号隔开）降下；shutter_open 勾上则是升起

@export var id: StringName = &""
## 钟点 "HH:MM"（早于开场钟点的算第二天）
@export var time := "18:30"
## 弹出的提示（空 = 不提示）
@export var notice := ""
@export_group("光照")
## 切到哪个时段（空 = 不改光照）
@export var phase: StringName = &""
## 光照过渡用多少校园分钟
@export var fade_minutes := 0.0
@export_group("卷帘门")
## 哪些卷帘门（门位 lock，逗号隔开；空 = 不动卷帘门）
@export var shutter_locks := ""
## 勾上 = 升起，不勾 = 降下
@export var shutter_open := false


func locks() -> PackedStringArray:
	var out := PackedStringArray()
	for s in shutter_locks.split(",", false):
		out.append(s.strip_edges())
	return out
