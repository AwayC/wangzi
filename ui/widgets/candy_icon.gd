@tool
class_name CandyIcon
extends Control
## 卡通菜单用的小图标（粗描边、圆头线），按 24×24 的网格画、缩放到控件大小。不用贴图，改颜色、大小都不糊。
## kind：play 开始、flask 测试、gear 设置、exit 退出、clock 钟、back 返回、prince 王子头像、kid 小赤佬头像、
##       speaker 总音量、music 音乐、sfx 音效、bell 界面音、reset 恢复默认、bulb 提示、copy 复制、star 星星

@export var kind := &"play":
	set(v):
		kind = v
		queue_redraw()
@export var ink := Color("1B1640"):
	set(v):
		ink = v
		queue_redraw()
@export var fill := Color.WHITE:
	set(v):
		fill = v
		queue_redraw()

var _k := 1.0
var _o := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _k


func _line(pts: Array, w := 2.6, color := Color.TRANSPARENT) -> void:
	var c := ink if color.a == 0.0 else color
	var arr := PackedVector2Array()
	for q in pts:
		arr.append(_p(q[0], q[1]))
	draw_polyline(arr, c, w * _k, true)
	# 圆头
	for q in [arr[0], arr[arr.size() - 1]]:
		draw_circle(q, w * _k * 0.5, c, true, -1.0, true)


func _shape(pts: Array, bg: Color, w := 2.4) -> void:
	var arr := PackedVector2Array()
	for q in pts:
		arr.append(_p(q[0], q[1]))
	draw_colored_polygon(arr, bg)
	var closed := arr.duplicate()
	closed.append(arr[0])
	draw_polyline(closed, ink, w * _k, true)


func _dot(x: float, y: float, r: float, bg: Color, w := 2.2) -> void:
	if w > 0.0:
		draw_circle(_p(x, y), (r + w * 0.5) * _k, ink, true, -1.0, true)
	draw_circle(_p(x, y), maxf(r - w * 0.5, 0.0) * _k, bg, true, -1.0, true)


func _arc(x: float, y: float, r: float, a0: float, a1: float, w := 2.6) -> void:
	draw_arc(_p(x, y), r * _k, deg_to_rad(a0), deg_to_rad(a1), 24, ink, w * _k, true)


func _draw() -> void:
	_k = minf(size.x, size.y) / 24.0
	_o = (size - Vector2(24, 24) * _k) * 0.5
	match kind:
		&"play":
			_shape([[7, 4.5], [19, 12], [7, 19.5]], fill, 2.6)
		&"flask":
			_line([[9, 3], [9, 9], [4, 19], [5.4, 21], [18.6, 21], [20, 19], [15, 9], [15, 3]])
			_line([[7.5, 3], [16.5, 3]])
			_line([[6.5, 15], [17.5, 15]])
		&"gear":
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				_line([[12 + d.x * 6.5, 12 + d.y * 6.5], [12 + d.x * 9.3, 12 + d.y * 9.3]], 2.8)
			_dot(12, 12, 6.2, fill, 2.6)
			_dot(12, 12, 2.4, ink, 0.0)
		&"exit":
			_line([[14, 4], [6, 4], [4, 6], [4, 18], [6, 20], [14, 20]])
			_line([[10, 12], [21, 12]])
			_line([[17, 8], [21, 12], [17, 16]])
		&"clock":
			_dot(12, 12, 10, fill, 2.2)
			_line([[12, 12], [12, 6.5]], 2.4)
			_line([[12, 12], [15.5, 13.5]], 2.4)
			_dot(12, 12, 1.4, ink, 0.0)
		&"back":
			_line([[19, 12], [6, 12]], 3.0)
			_line([[11, 6.5], [5.5, 12], [11, 17.5]], 3.0)
		&"prince":
			_face(Color("FFD9B8"))
			# 王冠
			_shape([[6.5, 6.5], [7.5, 1.8], [10, 4.4], [12, 1.2], [14, 4.4], [16.5, 1.8], [17.5, 6.5]], Color("FFCF3F"), 1.8)
			# 眼镜
			draw_arc(_p(9.2, 13), 2.3 * _k, 0, TAU, 20, ink, 1.6 * _k, true)
			draw_arc(_p(14.8, 13), 2.3 * _k, 0, TAU, 20, ink, 1.6 * _k, true)
			_line([[11.5, 13], [12.5, 13]], 1.4)
			_line([[10.5, 18], [12, 18.8], [13.5, 18]], 1.6)
		&"kid":
			_face(Color("FFD9B8"))
			# 刺头
			_shape([[5.2, 10], [5, 5.5], [7.5, 6.5], [8, 2.5], [10.8, 5.2], [12.5, 1.5], [14, 5.2], [17, 3], [16.8, 6.5],
				[19.2, 6], [18.8, 10], [15, 8.2], [9, 8.2]], Color("3A2E2A"), 1.6)
			_dot(9.3, 13.2, 1.1, ink, 0.0)
			_dot(14.7, 13.2, 1.1, ink, 0.0)
			_line([[9.5, 17.2], [12, 18.8], [14.8, 16.6]], 1.6)
		&"speaker":
			_shape([[4, 9], [8, 9], [13, 5], [13, 19], [8, 15], [4, 15]], fill, 2.2)
			_arc(13, 12, 4.5, -45, 45, 2.2)
			_arc(13, 12, 8.0, -45, 45, 2.2)
		&"music":
			_line([[9, 18], [9, 5], [19, 3], [19, 16]], 2.4)
			_dot(7, 18, 2.6, fill, 2.2)
			_dot(17, 16, 2.6, fill, 2.2)
		&"sfx":
			var pts := []
			for i in 16:
				var a := TAU * i / 16.0 - PI * 0.5
				var r := 10.0 if i % 2 == 0 else 5.0
				pts.append([12 + cos(a) * r, 12 + sin(a) * r])
			_shape(pts, fill, 2.0)
		&"bell":
			_shape([[6, 17], [7, 10], [9, 6], [12, 5], [15, 6], [17, 10], [18, 17]], fill, 2.2)
			_line([[4.5, 17], [19.5, 17]], 2.4)
			_dot(12, 19.5, 1.8, ink, 0.0)
		&"reset":
			_arc(12, 12, 7.5, -150, 160, 2.6)
			_line([[3.5, 4.5], [5.5, 8.4], [9.5, 6.8]], 2.6)
		&"bulb":
			_dot(12, 10, 6.5, Color("FFCF3F"), 2.2)
			_line([[9.5, 17.5], [14.5, 17.5]], 2.2)
			_line([[10.5, 20.5], [13.5, 20.5]], 2.2)
		&"copy":
			_shape([[8, 8], [19, 8], [19, 20], [8, 20]], fill, 2.2)
			_line([[5, 15], [5, 4], [15, 4]], 2.2)
		&"star":
			var sp := []
			for i in 10:
				var a := TAU * i / 10.0 - PI * 0.5
				var r := 10.0 if i % 2 == 0 else 4.4
				sp.append([12 + cos(a) * r, 12.6 + sin(a) * r])
			_shape(sp, Color("FFCF3F"), 2.0)


func _face(skin: Color) -> void:
	_dot(12, 13.5, 8.2, skin, 2.2)
	draw_circle(_p(7.6, 16.2), 1.3 * _k, Color(1.0, 0.55, 0.55, 0.6), true, -1.0, true)
	draw_circle(_p(16.4, 16.2), 1.3 * _k, Color(1.0, 0.55, 0.55, 0.6), true, -1.0, true)
