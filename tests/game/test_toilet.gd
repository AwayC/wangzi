extends TestCase
## 上厕所：隔间马桶提示"上厕所" → 坐上去（马桶姿势）→ 左下角"冲水" → 起身时冲水（水面旋涡、内壁水流、冲水音效）。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"


func test_use_toilet_and_flush() -> void:
	var level := _no_npc((load(LEVEL) as PackedScene).instantiate())
	for i in 4:
		await tree.physics_frame
	var p := level.players.get_node_or_null(^"P1") as PlayerController
	var seat: Seating.Seat = null
	for s in level.get_node(^"Seating").get_children():
		if s.kind == &"toilet" and String(level.get_path_to(s.prop)).contains("Areas/Toilet"):
			seat = s
			break
	check(seat != null, "高三楼 1F 卫生间的马桶能坐")
	if p == null or seat == null:
		return
	var stall := seat.prop
	var flush := ToiletFlush.of(stall)
	check(flush != null, "隔间有冲水效果")
	var water := stall.find_child("Water Surface", true, false) as MeshInstance3D
	check(water.material_override is ShaderMaterial, "马桶里的水换成了水的着色器")
	check(not (stall.find_child("Inner Wall Flow", true, false) as Node3D).visible, "平时不显示内壁水流")

	# 站在马桶前（隔间里、朝马桶）
	p.global_position = seat.global_position - seat.global_basis.z * 0.55 + Vector3.UP * 0.02
	p.velocity = Vector3.ZERO
	await tree.physics_frame
	eq(seat.interact_prompt(p), "上厕所", "对准马桶提示上厕所")
	seat.interact(p)
	for i in 3:
		await tree.physics_frame
	check(p.is_sitting(), "坐上马桶")
	eq(p.model.stance, StudentModel.Stance.TOILET, "马桶姿势")
	eq(p.prompt_text(), "冲水", "左下角提示冲水")
	eq(seat.interact_prompt(p), "有人在用", "有人时提示有人在用")

	# 起身 = 冲水
	var before := _playing_flush()
	p.stand_up()
	for i in 3:
		await tree.physics_frame
	check(not p.is_sitting(), "起身")
	check(flush.is_flushing(), "起身时冲水")
	check(_playing_flush() > before, "播放冲水音效")
	for i in 60:
		await tree.process_frame
	check((stall.find_child("Inner Wall Flow", true, false) as Node3D).visible, "冲水时内壁有水流")


## 正在播冲水声的 3D 音源数量
func _playing_flush() -> int:
	var n := 0
	for a in tree.root.get_node(^"Audio").find_children("*", "AudioStreamPlayer3D", true, false):
		var pl := a as AudioStreamPlayer3D
		if pl.playing and pl.stream != null and pl.stream.resource_path.contains("toilet_flush"):
			n += 1
	return n


## 测玩家机制时不要 NPC（保安会走过来挡路）
func _no_npc(n: Node) -> GameLevel:
	(n as GameLevel).spawn_npcs = false
	return add_node(n) as GameLevel
