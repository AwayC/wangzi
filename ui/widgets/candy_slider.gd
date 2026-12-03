@tool
class_name CandySlider
extends HSlider
## 卡通滑条：白底粗描边的轨道，左边一段填上颜色（fill_color），圆钮带描边。
## 用法和 HSlider 一样（min_value / max_value / step / value、value_changed）。
## 自带的轨道和圆钮贴图换成透明的（保留拖动的命中范围），外观全在 _draw 里画。

const INK := Color("1B1640")
const KNOB := 46

@export var fill_color := Color("FFCF3F"):
	set(v):
		fill_color = v
		queue_redraw()

static var _blank: ImageTexture


func _init() -> void:
	custom_minimum_size = Vector2(240, 56)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _blank == null:
		_blank = ImageTexture.create_from_image(Image.create(KNOB, KNOB, false, Image.FORMAT_RGBA8))
	var empty := StyleBoxEmpty.new()
	empty.content_margin_top = 0
	for s in [&"slider", &"grabber_area", &"grabber_area_highlight"]:
		add_theme_stylebox_override(s, empty)
	for i in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		add_theme_icon_override(i, _blank)
	value_changed.connect(func(_v): queue_redraw())


func _draw() -> void:
	var cy := size.y * 0.5
	var ratio := 0.0 if is_equal_approx(max_value, min_value) else (value - min_value) / (max_value - min_value)
	var x := KNOB * 0.5 + ratio * (size.x - KNOB)
	var track := Rect2(0, cy - 14, size.x, 28)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color.WHITE
	bg.border_color = INK
	bg.set_border_width_all(5)
	bg.set_corner_radius_all(14)
	bg.anti_aliasing = true
	draw_style_box(bg, track)
	if x > 6.0:
		var f := StyleBoxFlat.new()
		f.bg_color = fill_color
		f.border_color = INK
		f.set_border_width_all(5)
		f.set_corner_radius_all(14)
		f.anti_aliasing = true
		draw_style_box(f, Rect2(0, cy - 14, maxf(x, 28.0), 28))
	var hot := has_focus() or get_global_rect().has_point(get_global_mouse_position())
	var r := KNOB * 0.5 - 2.0
	draw_circle(Vector2(x, cy + 4), r, INK, true, -1.0, true)  # 硬阴影
	draw_circle(Vector2(x, cy), r, INK, true, -1.0, true)
	draw_circle(Vector2(x, cy), r - 6.0, Color("FFF6E0") if not hot else Color.WHITE, true, -1.0, true)
	if hot:
		draw_circle(Vector2(x, cy), r - 13.0, fill_color, true, -1.0, true)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_MOUSE_ENTER, NOTIFICATION_MOUSE_EXIT, NOTIFICATION_FOCUS_ENTER, NOTIFICATION_FOCUS_EXIT]:
		queue_redraw()
