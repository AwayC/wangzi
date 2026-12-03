@tool
class_name CandySwitch
extends Button
## 卡通开关（胶囊底 + 圆钮，开的时候底色变薄荷绿、圆钮滑到右边）。就是 toggle_mode 的 Button：
## 读 button_pressed、听 toggled；不触发信号地设置用 set_on(on)。

const INK := Color("1B1640")
const KNOB := Color("FFF6E0")

@export var on_color := Color("5FD3A8"):
	set(v):
		on_color = v
		queue_redraw()
@export var off_color := Color("C9C5E8"):
	set(v):
		off_color = v
		queue_redraw()

var _t := 0.0  # 圆钮位置 0（关）~ 1（开）
var _tw: Tween


func _init() -> void:
	toggle_mode = true
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(138, 76)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggled.connect(_on_toggled)


func _ready() -> void:
	_t = 1.0 if button_pressed else 0.0


func set_on(on: bool) -> void:
	set_pressed_no_signal(on)
	_t = 1.0 if on else 0.0
	queue_redraw()


func _on_toggled(on: bool) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	if not is_inside_tree():
		_t = 1.0 if on else 0.0
		return
	_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tw.tween_method(func(v: float): _t = v; queue_redraw(), _t, 1.0 if on else 0.0, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var shadow := 6.0
	var r := Rect2(Vector2.ZERO, Vector2(size.x, size.y - shadow))
	var h := r.size.y
	var bg := StyleBoxFlat.new()
	bg.bg_color = off_color.lerp(on_color, clampf(_t, 0.0, 1.0))
	bg.border_color = INK
	bg.set_border_width_all(6)
	bg.set_corner_radius_all(int(h * 0.5))
	bg.shadow_color = INK
	bg.shadow_offset = Vector2(0, shadow)
	bg.shadow_size = 0
	bg.anti_aliasing = true
	bg.corner_detail = 12
	# 硬阴影：先画一层深色、往下挪
	var sh := bg.duplicate() as StyleBoxFlat
	sh.bg_color = INK
	draw_style_box(sh, Rect2(r.position + Vector2(0, shadow), r.size))
	draw_style_box(bg, r)
	var kr := h * 0.5 - 12.0
	var x0 := 6.0 + 6.0 + kr
	var x1 := r.size.x - 12.0 - kr
	var c := Vector2(lerpf(x0, x1, _t), h * 0.5)
	draw_circle(c, kr + 6.0, INK, true, -1.0, true)
	draw_circle(c, kr, KNOB, true, -1.0, true)
	if has_focus():
		var f := StyleBoxFlat.new()
		f.draw_center = false
		f.border_color = Color.WHITE
		f.set_border_width_all(4)
		f.set_corner_radius_all(int(h * 0.5) + 8)
		f.anti_aliasing = true
		draw_style_box(f, r.grow(8))
