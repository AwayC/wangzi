extends Control

const FIELD := Rect2(20, 53, 600, 248)
const ROUND_TIME := 45.0
const WARNING_TIME := 0.46
const BAYS := [Rect2(55, 111, 140, 119), Rect2(250, 94, 140, 119), Rect2(445, 111, 140, 119)]
const ACTION_BUTTON := Rect2(233, 222, 174, 42)
const SCOPE_SHADER := preload("res://scenes/dev/computer_range_scope.gdshader")


class Target:
	var bay: int
	var age := 0.0
	var exposure: float
	var direction: float

	func _init(bay_index: int, visible_time: float, travel_direction: float) -> void:
		bay = bay_index
		exposure = visible_time
		direction = travel_direction

	func body() -> Rect2:
		var progress := clampf((age - WARNING_TIME) / exposure, 0.0, 1.0)
		var center: Vector2 = BAYS[bay].get_center()
		center.x += roundf(lerpf(-46.0, 46.0, progress) * direction)
		center.y += 18.0
		return Rect2(center - Vector2(22, 28), Vector2(44, 56))

	func contains(point: Vector2) -> bool:
		var local := point - body().position
		return (Rect2(16, 0, 12, 4).has_point(local)
			or Rect2(19, 4, 6, 6).has_point(local)
			or Rect2(2, 9, 40, 28).has_point(local)
			or Rect2(9, 35, 26, 16).has_point(local)
			or Rect2(0, 41, 44, 8).has_point(local)
			or Rect2(5, 50, 34, 6).has_point(local))


enum RoundState { READY, RUNNING, RESULTS }

var state := RoundState.READY
var scope := ColorRect.new()
var aim := Vector2(-1, -1)
var scope_held := false
var remaining := ROUND_TIME
var spawn_delay := 0.0
var targets: Array[Target] = []
var last_bay := -1
var score := 0
var shots := 0
var hits := 0
var combo := 0
var best_combo := 0
var impact := Vector2.ZERO
var impact_time := 0.0
var impact_points := 0


func _ready() -> void:
	scope.position = FIELD.position
	scope.size = FIELD.size
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lens_material := ShaderMaterial.new()
	lens_material.shader = SCOPE_SHADER
	scope.material = lens_material
	scope.hide()
	add_child(scope)


func open_game() -> void:
	close_game()
	state = RoundState.READY
	queue_redraw()


func close_game() -> void:
	state = RoundState.READY
	targets.clear()
	scope_held = false
	scope.hide()
	aim = Vector2(-1, -1)


func start_round() -> void:
	state = RoundState.RUNNING
	remaining = ROUND_TIME
	spawn_delay = 0.28
	targets.clear()
	last_bay = -1
	score = 0
	shots = 0
	hits = 0
	combo = 0
	best_combo = 0
	impact_time = 0.0
	queue_redraw()


func start_if_idle() -> void:
	if state != RoundState.RUNNING:
		start_round()


func handle_pointer(point: Vector2, button: int, pressed: bool) -> void:
	aim = point
	if button == MOUSE_BUTTON_RIGHT:
		scope_held = pressed and state == RoundState.RUNNING and FIELD.has_point(aim)
	update_lens()
	if button == MOUSE_BUTTON_LEFT and pressed:
		if state == RoundState.RUNNING and FIELD.has_point(aim):
			shoot()
		elif state != RoundState.RUNNING and ACTION_BUTTON.has_point(aim):
			start_round()
	queue_redraw()


func update_lens() -> void:
	scope.visible = state == RoundState.RUNNING and scope_held and FIELD.has_point(aim)
	if scope.visible:
		scope.material.set_shader_parameter("aim_uv", (aim - FIELD.position) / FIELD.size)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or state != RoundState.RUNNING:
		return
	remaining = maxf(0.0, remaining - delta)
	if remaining == 0.0:
		state = RoundState.RESULTS
		targets.clear()
		scope_held = false
		update_lens()
		queue_redraw()
		return

	impact_time = maxf(0.0, impact_time - delta)
	for index in range(targets.size() - 1, -1, -1):
		var target := targets[index]
		target.age += delta
		if target.age >= WARNING_TIME + target.exposure:
			targets.remove_at(index)

	spawn_delay -= delta
	if spawn_delay <= 0.0 and targets.size() < (1 if remaining > 23.0 else 2):
		spawn_target()
		spawn_delay = randf_range(0.68, 0.96) if remaining > 23.0 else randf_range(0.55, 0.82)
	queue_redraw()


func spawn_target() -> void:
	var free_bays: Array[int] = []
	for index in BAYS.size():
		if index != last_bay:
			free_bays.append(index)
	for target in targets:
		free_bays.erase(target.bay)
	last_bay = free_bays.pick_random()
	var exposure := lerpf(0.80, 1.52, remaining / ROUND_TIME)
	targets.append(Target.new(last_bay, exposure, [-1.0, 1.0].pick_random()))


func shoot() -> void:
	shots += 1
	impact = aim
	impact_time = 0.28
	impact_points = 0
	for target in targets:
		if target.age < WARNING_TIME or not target.contains(aim):
			continue
		hits += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		impact_points = 100 + mini(combo - 1, 5) * 20
		score += impact_points
		targets.erase(target)
		return
	combo = 0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101f24"))
	draw_workshop()
	for target in targets:
		if target.age < WARNING_TIME:
			var bay: Rect2 = BAYS[target.bay]
			draw_rect(Rect2(bay.get_center().x - 12, bay.position.y - 18, 24, 11),
				Color("#ffd287") if int(target.age * 13.0) % 2 == 0 else Color("#bc7445"))
		else:
			draw_robot(target.body().position, target.bay)
	if state == RoundState.RUNNING and impact_time > 0.0:
		var flash := Color("#ffe39e") if impact_points > 0 else Color("#88acaf")
		draw_arc(impact, 7.0 + (0.28 - impact_time) * 42.0, 0, TAU, 12, flash, 2)
		if impact_points > 0:
			write(impact + Vector2(-27, -14), "+%d" % impact_points, 15, flash)
	draw_rect(Rect2(0, 0, 640, 53), Color("#101f24"))
	draw_rect(Rect2(0, 301, 640, 59), Color("#101f24"))
	draw_rect(Rect2(0, 49, 640, 2), Color("#56766c"))
	write(Vector2(20, 34), "像素靶场", 25, Color("#ffe8b1"))
	write(Vector2(236, 33), "得分 %04d     连击 %d     %02d 秒" % [
		score if state != RoundState.READY else 0,
		combo if state != RoundState.READY else 0, ceili(remaining) if state != RoundState.READY else 45,
	], 19)
	write(Vector2(20, 333), "右键按住开镜    左键命中    Tab 返回桌面", 17)
	if state != RoundState.RUNNING:
		draw_round_card()


func draw_workshop() -> void:
	draw_rect(FIELD, Color("#3b504f"))
	draw_rect(Rect2(20, 253, 600, 48), Color("#283c3e"))
	draw_rect(Rect2(20, 255, 600, 3), Color("#65706a"))
	for y in range(67, 250, 16):
		draw_rect(Rect2(20, y, 600, 2), Color("#34494a"))
	for bay in BAYS:
		draw_rect(bay.grow(6), Color("#7d8271"))
		draw_rect(bay, Color("#182a31"))
		draw_rect(Rect2(bay.position + Vector2(0, 89), Vector2(bay.size.x, 30)), Color("#263a41"))
		draw_rect(Rect2(bay.position.x, bay.position.y - 4, bay.size.x, 8), Color("#596c67"))
		draw_rect(Rect2(bay.position.x, bay.end.y - 3, bay.size.x, 7), Color("#a89871"))
		draw_rect(Rect2(bay.get_center().x - 12, bay.position.y - 18, 24, 11), Color("#293a3c"))
		for offset in range(8, 133, 20):
			draw_rect(Rect2(bay.position.x + offset, bay.end.y + 23, 12, 3), Color("#a19a71"))
	for x in [28, 210, 404, 595]:
		draw_rect(Rect2(x, 67, 14, 184), Color("#304144"))
		draw_rect(Rect2(x, 67, 3, 184), Color("#708276"))
	for x in range(32, 610, 38):
		draw_rect(Rect2(x, 280, 20, 3), Color("#7d785e"))


func draw_robot(origin: Vector2, bay: int) -> void:
	var paint: Color = [Color("#dd985c"), Color("#82bdab"), Color("#c98375")][bay]
	draw_set_transform(origin)
	draw_rect(Rect2(19, 0, 6, 10), paint)
	draw_rect(Rect2(16, 0, 12, 4), Color("#ffe3ac"))
	draw_rect(Rect2(2, 9, 40, 28), paint)
	draw_rect(Rect2(7, 14, 30, 16), Color("#152930"))
	draw_rect(Rect2(11, 18, 7, 6), Color("#baf1d9"))
	draw_rect(Rect2(26, 18, 7, 6), Color("#baf1d9"))
	draw_rect(Rect2(0, 41, 44, 8), paint)
	draw_rect(Rect2(9, 35, 26, 16), paint)
	draw_rect(Rect2(5, 50, 34, 6), Color("#96a9a0"))
	draw_set_transform(Vector2.ZERO)


func draw_round_card() -> void:
	var card := Rect2(126, 89, 388, 192)
	draw_rect(card, Color("#182b2f"))
	draw_rect(card, Color("#9eae94"), false, 2)
	if state == RoundState.READY:
		write(Vector2(154, 135), "维修车间", 28, Color("#ffe8b1"))
		write(Vector2(154, 170), "指示灯闪烁后，机器人会短暂露面。", 18)
		write(Vector2(154, 198), "45 秒内击中尽量多的机器人。", 18)
	else:
		var accuracy := roundi(float(hits) / maxi(1, shots) * 100.0)
		write(Vector2(154, 135), "本局结束   %04d 分" % score, 28, Color("#ffe8b1"))
		write(Vector2(154, 177), "命中 %d/%d    命中率 %d%%    最高连击 %d" % [
			hits, shots, accuracy, best_combo,
		], 17)
	draw_rect(ACTION_BUTTON, Color("#b0804d") if ACTION_BUTTON.has_point(aim) else Color("#896744"))
	draw_rect(ACTION_BUTTON, Color("#ebc88b"), false, 2)
	var label := "开始挑战" if state == RoundState.READY else "再玩一局"
	draw_string(get_theme_default_font(), ACTION_BUTTON.position + Vector2(0, 28),
		label, HORIZONTAL_ALIGNMENT_CENTER, ACTION_BUTTON.size.x, 20, Color("#fff0ce"))


func write(position_on_screen: Vector2, label: String, font_size: int, ink := Color("#cae0d4")) -> void:
	draw_string(get_theme_default_font(), position_on_screen, label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
