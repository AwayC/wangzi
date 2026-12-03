class_name InteractPrompt
extends Control
## 准星和交互提示（HUD）。
##
## 准星：平时是一个小白点；对准可交互物时外面套一圈暖黄色圆环（弹出动画）。
## 提示：准星右侧一个半透明胶囊，里面是按键键帽 + 动作文字，如 [E] 开门；
## 不能操作的提示（锁着、有人坐着）不显示键帽，文字变灰，圆环也变灰。
## show_prompt(文字, 能否操作, corner)；文字为空时隐藏。
## corner = true：不是对准某个东西的提示（如坐着时的"起身"），放在屏幕左下角，准星不套圆环。

const ACCENT := Color(1.0, 0.86, 0.3)
const MUTED := Color(0.78, 0.8, 0.84)
const ACTION := &"interact"  # 键帽显示这个动作当前的主按键（可在设置里改）
const CORNER_MARGIN := 32.0

var _text := ""
var _available := true
var _corner := false
var _focus := 0.0         # 圆环展开程度 0~1
var _focus_target := 0.0
var _pill: PanelContainer
var _keycap: PanelContainer
var _label: Label
var _tween: Tween


func _init() -> void:
	name = "InteractPrompt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_theme_stylebox_override(&"panel", _box(Color(0.07, 0.08, 0.11, 0.62), 18, 6, 14))
	add_child(_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_child(row)
	_keycap = PanelContainer.new()
	var cap := _box(Color(0.96, 0.95, 0.92), 6, 1, 8)
	cap.border_width_bottom = 3  # 键帽底边加深，看起来像实体按键
	cap.border_color = Color(0.62, 0.6, 0.55)
	_keycap.add_theme_stylebox_override(&"panel", cap)
	_keycap.custom_minimum_size = Vector2(32, 32)
	var key := Label.new()
	key.text = InputBindings.primary_text(ACTION)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key.add_theme_font_size_override(&"font_size", 19)
	key.add_theme_color_override(&"font_color", Color(0.12, 0.13, 0.16))
	_keycap.add_child(key)
	row.add_child(_keycap)
	_label = Label.new()
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", 23)
	_label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.5))
	_label.add_theme_constant_override(&"shadow_offset_y", 1)
	row.add_child(_label)
	_pill.modulate.a = 0.0
	_pill.visible = false


## 当前显示的提示文字（测试用）
func text() -> String:
	return _text


func is_available() -> bool:
	return _available


func is_corner() -> bool:
	return _corner


func show_prompt(text: String, available := true, corner := false) -> void:
	if text == _text and available == _available and corner == _corner:
		return
	var was_shown := _text != "" and corner == _corner
	_text = text
	_available = available
	_corner = corner
	_focus_target = 1.0 if text != "" and not corner else 0.0
	if text == "":
		_fade(false)
		return
	_label.text = text
	_label.add_theme_color_override(&"font_color", Color.WHITE if available else MUTED)
	_keycap.visible = available
	queue_redraw()
	if not was_shown:
		_fade(true)


func _fade(on: bool) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if on:
		_pill.visible = true
		_pill.modulate.a = 0.0
		_pill.reset_size()
		var to := _pill_pos()
		_pill.position = to + Vector2(-8.0, 0.0)
		_tween.tween_property(_pill, "modulate:a", 1.0, 0.12)
		_tween.tween_property(_pill, "position", to, 0.16)
	else:
		_tween.tween_property(_pill, "modulate:a", 0.0, 0.1)
		_tween.chain().tween_callback(func(): _pill.visible = _text != "")


## 胶囊位置：对准提示在准星右侧、垂直居中；角落提示在左下角
func _pill_pos() -> Vector2:
	if _corner:
		return Vector2(CORNER_MARGIN, size.y - CORNER_MARGIN - _pill.size.y)
	return Vector2(size.x / 2.0 + 26.0, size.y / 2.0 - _pill.size.y / 2.0)


func _process(delta: float) -> void:
	var prev := _focus
	_focus = move_toward(_focus, _focus_target, delta * 8.0)
	# 胶囊跟着窗口大小走
	_pill.reset_size()
	if _tween == null or not _tween.is_running():
		_pill.position = _pill_pos()
	if _focus != prev:
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var col := ACCENT if _available else MUTED
	# 圆环：弹出时稍微放大再回落（ease out back）
	if _focus > 0.0:
		var e := _ease_out_back(_focus)
		draw_arc(c, 10.0 * e, 0.0, TAU, 40, Color(col, 0.95 * _focus), 2.0, true)
	# 中心点：对准时变成主题色
	var dot := Color.WHITE.lerp(col, _focus)
	draw_circle(c, 3.2, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_circle(c, 2.2, Color(dot, 0.9), true, -1.0, true)


static func _ease_out_back(t: float) -> float:
	var k := 1.70158
	return 1.0 + (k + 1.0) * pow(t - 1.0, 3.0) + k * pow(t - 1.0, 2.0)


static func _box(bg: Color, radius: int, pad_v: int, pad_h: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.anti_aliasing = true
	return s
