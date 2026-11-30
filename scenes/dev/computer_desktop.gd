extends Control

const APP_NAMES := ["打砖块", "像素靶场", "作业.doc", "方块世界"]
const TILE_SIZE := Vector2(134, 130)

@onready var homework: Control = $Homework
@onready var breakout := $Breakout
@onready var robot_range := $RobotRange
@onready var block_world := $BlockWorld

var desktop_open := true
var selected_program := 0
var hovered_program := -1


func show_desktop() -> void:
	desktop_open = true
	hovered_program = -1
	block_world.close_game()
	block_world.hide()
	breakout.hide()
	homework.hide()
	robot_range.close_game()
	robot_range.hide()
	queue_redraw()


func open_program(index: int) -> void:
	selected_program = index
	desktop_open = false
	breakout.visible = index == 0
	robot_range.visible = index == 1
	homework.visible = index == 2
	block_world.visible = index == 3
	if block_world.visible:
		block_world.open_game()
	if robot_range.visible:
		robot_range.open_game()
	queue_redraw()


func handle_key(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false
	if desktop_open:
		match event.keycode:
			KEY_LEFT, KEY_UP:
				selected_program = posmod(selected_program - 1, APP_NAMES.size())
			KEY_RIGHT, KEY_DOWN:
				selected_program = posmod(selected_program + 1, APP_NAMES.size())
			KEY_ENTER, KEY_KP_ENTER:
				open_program(selected_program)
			_:
				return false
		queue_redraw()
		return true

	if event.keycode == KEY_TAB:
		show_desktop()
		return true
	if breakout.visible and event.keycode == KEY_SPACE:
		breakout.serve_or_restart()
		return true
	if robot_range.visible and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		robot_range.start_if_idle()
		return true
	return block_world.visible and block_world.handle_key(event)


func handle_mouse(event: InputEventMouse, point: Vector2) -> void:
	if block_world.visible:
		block_world.handle_mouse(event, Rect2(Vector2.ZERO, Vector2(640, 360)).has_point(point))
	elif event is InputEventMouseButton:
		handle_pointer(point, event.button_index, event.pressed)
	else:
		handle_pointer(point)


func handle_pointer(point: Vector2, button: int = 0, pressed: bool = false) -> void:
	if robot_range.visible:
		robot_range.handle_pointer(point, button, pressed)
		return
	if not desktop_open:
		return

	hovered_program = -1
	for index in APP_NAMES.size():
		if tile_rect(index).has_point(point):
			hovered_program = index
			break
	if hovered_program >= 0 and button == MOUSE_BUTTON_LEFT and pressed:
		open_program(hovered_program)
	queue_redraw()


func tile_rect(index: int) -> Rect2:
	return Rect2(Vector2(22 + 154 * index, 105), TILE_SIZE)


func _draw() -> void:
	if not desktop_open:
		return
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 640, 360), Color("#245453"))
	for y in range(64, 316, 8):
		draw_line(Vector2(0, y), Vector2(640, y), Color("#285857"))
	draw_rect(Rect2(0, 0, 640, 62), Color("#173637"))
	draw_rect(Rect2(0, 62, 640, 2), Color("#8fada0"))
	draw_string(font, Vector2(28, 41), "飞宇网吧", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("#fff0cb"))
	draw_string(font, Vector2(492, 39), "电脑 01", HORIZONTAL_ALIGNMENT_RIGHT, 120, 19, Color("#b4cdc1"))

	for index in APP_NAMES.size():
		var tile := tile_rect(index)
		draw_rect(Rect2(tile.position + Vector2(4, 4), tile.size), Color("#183d3c"))
		var highlighted := index == selected_program or index == hovered_program
		draw_rect(tile, Color("#315f5b") if highlighted else Color("#274d4c"))
		draw_rect(tile, Color("#f6cf86") if highlighted else Color("#678c81"), false, 2)
		draw_app_icon(index, tile.position + Vector2(TILE_SIZE.x / 2.0, 53))
		draw_string(font, tile.position + Vector2(0, 110), APP_NAMES[index],
			HORIZONTAL_ALIGNMENT_CENTER, TILE_SIZE.x, 22, Color("#f7ead2"))

	draw_rect(Rect2(0, 316, 640, 44), Color("#c6c4ae"))
	draw_rect(Rect2(0, 316, 640, 2), Color("#f1edce"))
	draw_string(font, Vector2(25, 344), "单击打开   ·   方向键选择 / 回车打开   ·   Esc 起身",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#233d3c"))


func draw_app_icon(index: int, center: Vector2) -> void:
	draw_set_transform(center - Vector2(32, 32))
	match index:
		0:
			draw_rect(Rect2(0, 4, 64, 55), Color("#172d3b"))
			for row in 3:
				for column in 3:
					draw_rect(Rect2(5 + column * 19, 10 + row * 9, 16, 6),
						[Color("#ee8a72"), Color("#ebbc6c"), Color("#81c9ac")][row])
			draw_rect(Rect2(36, 39, 6, 6), Color("#fff1bd"))
			draw_rect(Rect2(19, 49, 27, 5), Color("#b4d7d1"))
		1:
			draw_rect(Rect2(10, 10, 44, 43), Color("#1b3035"))
			draw_rect(Rect2(29, 1, 6, 12), Color("#ecae65"))
			draw_rect(Rect2(17, 15, 30, 23), Color("#de9b55"))
			draw_rect(Rect2(21, 21, 22, 9), Color("#25333f"))
			draw_rect(Rect2(24, 23, 5, 4), Color("#98eee0"))
			draw_rect(Rect2(35, 23, 5, 4), Color("#98eee0"))
			draw_rect(Rect2(20, 42, 24, 11), Color("#a96a4b"))
			draw_rect(Rect2(17, 53, 30, 6), Color("#eec078"))
		2:
			draw_colored_polygon(PackedVector2Array([
				Vector2(12, 1), Vector2(41, 1), Vector2(53, 13), Vector2(53, 59), Vector2(12, 59),
			]), Color("#f1e7c9"))
			draw_rect(Rect2(41, 1, 12, 12), Color("#7f9d98"))
			for y in [22, 30, 38, 46]:
				draw_rect(Rect2(20, y, 24 if y < 46 else 16, 3), Color("#567c79"))
		3:
			draw_colored_polygon(PackedVector2Array([Vector2(5, 19), Vector2(32, 6), Vector2(59, 19), Vector2(32, 33)]), Color("#8abb62"))
			draw_colored_polygon(PackedVector2Array([Vector2(5, 19), Vector2(32, 33), Vector2(32, 61), Vector2(5, 47)]), Color("#ae7b51"))
			draw_colored_polygon(PackedVector2Array([Vector2(32, 33), Vector2(59, 19), Vector2(59, 47), Vector2(32, 61)]), Color("#775238"))
	draw_set_transform(Vector2.ZERO)
