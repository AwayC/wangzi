class_name StepUp
extends RefCounted
## 自动迈台阶（玩家 PlayerController 和 NPC 共用）：在地面上往前走被挡住（前面不是平地）时，看前方一个身位处抬高 step_height
## 后往下能不能落到一块平地上，能的话把人抬到那个高度、照常往前走（台基、室外台阶、门槛这类没做斜坡碰撞的小高差都不用跳）。
## 注意：台阶棱碰到胶囊体圆弧形的底部时接触法线是斜的，所以不能用"碰到的面陡不陡"来区分台阶和坡道；
## 改用落脚点是否平整来区分：楼梯斜坡、普通坡道的落脚点是斜的，交给 move_and_slide。
## 在 move_and_slide 之前调用；返回这一帧抬高了多少（0 = 没迈），调用方可以用它让镜头慢慢跟上。


static func try(body: CharacterBody3D, step_height: float, radius: float, delta: float) -> float:
	if not body.is_on_floor() or body.velocity.y > 0.0:
		return 0.0
	var hv := Vector3(body.velocity.x, 0, body.velocity.z)
	if hv.length() < 0.1:
		return 0.0
	var xf := body.global_transform
	var dir := hv.normalized()
	var motion := dir * hv.length() * delta
	# 从离地 5 cm 处往前探：前面没东西，或者碰到的是平地，就不用迈
	var lift := Vector3.UP * 0.05
	if body.test_move(xf, lift):
		return 0.0
	var hit := KinematicCollision3D.new()
	if not body.test_move(xf.translated(lift), dir * maxf(motion.length(), 0.05), hit):
		return 0.0
	if hit.get_normal().y > 0.95:
		return 0.0
	# 头顶要有空间，抬高后往前一个身位要没东西挡
	var up := Vector3.UP * step_height
	if body.test_move(xf, up):
		return 0.0
	var raised := xf.translated(up)
	var reach := dir * radius
	if body.test_move(raised, reach):
		return 0.0  # 抬高了还是撞墙：不是台阶
	# 从前方一个身位往下落：要落到一块平地上
	var down := KinematicCollision3D.new()
	if not body.test_move(raised.translated(reach), -up, down):
		return 0.0  # 前面悬空
	if down.get_normal().y < 0.95:
		return 0.0  # 斜坡（楼梯斜坡碰撞等），交给 move_and_slide
	var rise: float = step_height - down.get_travel().length()
	if rise < 0.02:
		return 0.0
	# 抬到台阶高度，并按这一帧本来的速度往前走一点
	var lifted := xf.translated(Vector3.UP * (rise + 0.01))
	if body.test_move(lifted, motion):
		return 0.0
	body.global_position = lifted.origin + motion
	body.velocity.y = 0.0
	return rise
