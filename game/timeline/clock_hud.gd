class_name ClockHud
extends Control
## 右上角的校园钟点（UI-03 HUD 的钟点部分，正式 HUD 做好后挪过去）：大字 "22:13"，下面一行阶段名"熄灯后"。
## GameLevel 生成，放在 HUD 层（CanvasLayer 10，夜间调色层下面是 5）。

var timeline: CampusTimeline

var _time: Label
var _segment: Label


func _ready() -> void:
	name = "ClockHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.55)
	box.set_corner_radius_all(10)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 6
	box.content_margin_bottom = 8
	panel.add_theme_stylebox_override(&"panel", box)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", -2)
	panel.add_child(v)
	_time = Label.new()
	_time.add_theme_font_size_override(&"font_size", 34)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_time)
	_segment = Label.new()
	_segment.add_theme_font_size_override(&"font_size", 15)
	_segment.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.7))
	_segment.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_segment)
	# 贴右上角，往左下长
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -20
	panel.offset_top = 18
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func _refresh() -> void:
	if timeline == null or timeline.def == null or _time == null:
		return
	_time.text = timeline.clock_text()
	_segment.text = timeline.segment().label


func time_text() -> String:
	return _time.text if _time != null else ""
