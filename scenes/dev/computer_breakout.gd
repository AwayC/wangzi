extends Control

const FIELD := Rect2(32, 55, 576, 280)
const BRICK_SIZE := Vector2(62, 16)
const BRICK_COLORS := [
	Color("#ff7c85"), Color("#ffb36b"), Color("#ffe084"),
	Color("#8bd6a2"), Color("#70c9ef"),
]
const BALL_RADIUS := 5.0
const BALL_SPEED := 300.0
const PADDLE_SPEED := 420.0

var score := 0
var lives := 3
var bricks: Array[Rect2] = []
var brick_colors: Array[Color] = []
var paddle := Rect2(278, 306, 84, 10)
var ball := Vector2.ZERO
var velocity := Vector2.ZERO


func _ready() -> void:
	reset_game()


func reset_game() -> void:
	score = 0
	lives = 3
	bricks.clear()
	brick_colors.clear()
	for row in BRICK_COLORS.size():
		for column in 8:
			bricks.append(Rect2(Vector2(54 + column * 67, 78 + row * 21), BRICK_SIZE))
			brick_colors.append(BRICK_COLORS[row])
	reset_serve()


func reset_serve() -> void:
	paddle.position.x = (FIELD.size.x - paddle.size.x) / 2.0 + FIELD.position.x
	velocity = Vector2.ZERO
	park_ball()


func park_ball() -> void:
	ball = Vector2(paddle.get_center().x, paddle.position.y - BALL_RADIUS)


func serve_or_restart() -> void:
	if lives == 0 or bricks.is_empty():
		reset_game()
	elif velocity == Vector2.ZERO:
		velocity = Vector2(0.42, -1.0).normalized() * BALL_SPEED
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree() or lives == 0 or bricks.is_empty():
		return

	var direction := Input.get_axis("ui_left", "ui_right")
	paddle.position.x = clampf(paddle.position.x + direction * PADDLE_SPEED * delta,
		FIELD.position.x, FIELD.end.x - paddle.size.x)
	if velocity == Vector2.ZERO:
		park_ball()
	else:
		# Small steps keep the ball from crossing a thin brick or paddle in one tick.
		var steps := maxi(1, ceili(BALL_SPEED * delta / BALL_RADIUS))
		for step in steps:
			move_ball(delta / steps)
			if velocity == Vector2.ZERO or bricks.is_empty():
				break
	queue_redraw()


func move_ball(delta: float) -> void:
	var previous := ball
	ball += velocity * delta
	if ball.x < FIELD.position.x + BALL_RADIUS or ball.x > FIELD.end.x - BALL_RADIUS:
		ball.x = clampf(ball.x, FIELD.position.x + BALL_RADIUS, FIELD.end.x - BALL_RADIUS)
		velocity.x = -velocity.x
	if ball.y < FIELD.position.y + BALL_RADIUS:
		ball.y = FIELD.position.y + BALL_RADIUS
		velocity.y = absf(velocity.y)

	var paddle_top := paddle.position.y - BALL_RADIUS
	if velocity.y > 0.0 and previous.y <= paddle_top and ball.y >= paddle_top:
		var hit_x := lerpf(previous.x, ball.x, (paddle_top - previous.y) / (ball.y - previous.y))
		if hit_x >= paddle.position.x - BALL_RADIUS and hit_x <= paddle.end.x + BALL_RADIUS:
			var offset := clampf((hit_x - paddle.get_center().x) / (paddle.size.x / 2.0), -1.0, 1.0)
			ball = Vector2(hit_x, paddle_top)
			velocity = Vector2(0.85 * offset, -1.0).normalized() * BALL_SPEED

	for index in bricks.size():
		var hitbox := bricks[index].grow(BALL_RADIUS)
		if hitbox.has_point(ball):
			if previous.y < hitbox.position.y or previous.y >= hitbox.end.y:
				velocity.y = -velocity.y
			else:
				velocity.x = -velocity.x
			ball = previous
			bricks.remove_at(index)
			brick_colors.remove_at(index)
			score += 10
			break

	if ball.y - BALL_RADIUS > FIELD.end.y:
		lives -= 1
		reset_serve()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101a2c"))
	draw_rect(FIELD, Color("#25344c"))
	draw_rect(FIELD, Color("#647e9c"), false, 2.0)
	for index in bricks.size():
		draw_rect(bricks[index], brick_colors[index])
		draw_line(bricks[index].position, Vector2(bricks[index].end.x, bricks[index].position.y),
			Color.WHITE, 1.0)
	draw_rect(paddle, Color("#dbeaff"))
	draw_circle(ball, BALL_RADIUS, Color("#fff0aa"))

	var font := get_theme_default_font()
	draw_string(font, Vector2(32, 36), "打砖块     得分 %03d     剩余 %d" % [score, lives],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	var hint := ""
	if bricks.is_empty():
		hint = "全部清除！按空格重开"
	elif lives == 0:
		hint = "球用完了。按空格重开"
	elif velocity == Vector2.ZERO:
		hint = "按空格发球"
	if not hint.is_empty():
		draw_string(font, Vector2(32, 251), hint, HORIZONTAL_ALIGNMENT_CENTER, 576, 22, Color.WHITE)
