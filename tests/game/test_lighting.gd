extends TestCase
## 昼夜光照（TL-05 画面部分）：白天 / 夜里切换、过渡，夜灯（保安手电、屏幕光、安全出口灯）开关，给 AI 视觉的亮度。

const LEVEL := "res://scenes/levels/demo/demo_level.tscn"
## 天文社电脑桌前（坐的人那边）、萃华楼 1F 走廊中段（没灯的地方）
const AT_SCREEN := Vector3(9.27, 0.9, 30.6)
const DARK_CORRIDOR := Vector3(17.1, 0.9, 33.0)


func _level() -> GameLevel:
	var level := add_node((load(LEVEL) as PackedScene).instantiate()) as GameLevel
	for i in 30:
		await tree.physics_frame
	return level


func test_day_night_switch() -> void:
	var level: GameLevel = await _level()
	var lt := level.lighting
	check(lt != null and lt.env != null and lt.sun != null, "关卡生成了昼夜光照")
	if lt == null or lt.env == null:
		return
	eq(lt.phase, &"day", "默认白天")
	check(lt.screens.size() >= 1, "天文社电脑桌有屏幕光")
	check(lt.exit_signs.size() >= 4, "楼门、楼梯口挂了安全出口灯（%d 个）" % lt.exit_signs.size())
	var g := level.npc_director.find("Guard")
	var beam := g.model.find_child("Beam", true, false) as FlashlightBeam if g != null else null
	check(beam != null, "保安手电有光束")
	# 白天：没雾、夜灯关着、到处都算亮处
	check(not lt.env.volumetric_fog_enabled, "白天没有体积雾")
	check(beam != null and not beam.visible, "白天手电不开")
	check(not lt.screens[0].light.visible, "白天屏幕不打光")
	eq(lt.light_at(DARK_CORRIDOR), 1.0, "白天走廊算亮处")
	# 环境资源是复制的：改光照不影响校园场景本身
	var campus_env := (load("res://scenes/levels/campus.tscn") as PackedScene).instantiate()
	var we := campus_env.find_child("WorldEnvironment", true, false) as WorldEnvironment
	check(we.environment != lt.env, "光照改的是复制出来的环境")
	campus_env.free()

	lt.set_phase(&"night")
	eq(lt.night, 1.0, "切到夜里")
	check(lt.env.volumetric_fog_enabled and lt.env.glow_enabled, "夜里打开体积雾、泛光")
	check(lt.sun.light_energy < 0.5, "太阳换成很暗的月光（%.2f）" % lt.sun.light_energy)
	check(lt.env.ambient_light_energy < 0.2, "环境光压暗")
	check(beam != null and beam.visible, "夜里保安打开手电")
	check(lt.screens[0].light.visible, "夜里屏幕照亮周围")
	check(lt.exit_signs[0].find_child("Light", false, false).visible, "夜里安全出口灯打光")
	var dark := lt.light_at(DARK_CORRIDOR)
	var lit := lt.light_at(AT_SCREEN)
	check(dark < 0.15, "夜里没灯的走廊是暗处（%.2f）" % dark)
	check(lit > 0.5, "屏幕前是亮处（%.2f）" % lit)
	# 手电光束朝前下方照（跟身体朝向走，不跟手腕晃）
	if beam != null:
		for i in 3:
			await tree.process_frame
		var dir := -beam.global_basis.z
		var fwd := -g.model.global_basis.z
		check(dir.y < -0.1 and Vector2(dir.x, dir.z).normalized().dot(Vector2(fwd.x, fwd.z).normalized()) > 0.95,
			"手电照前下方（%s）" % dir)
	# AI 视觉接上了亮度：暗处视距变短
	if g != null:
		var p := level.players.get_node_or_null(^"P1") as PlayerController
		if p != null:
			p.global_position = DARK_CORRIDOR + Vector3.DOWN * 0.6
			check(g.senses.effective_range(p) < g.senses.sight_range, "夜里暗处保安视距变短（%.1f m）" % g.senses.effective_range(p))

	# 平滑过渡回白天
	lt.set_phase(&"day", 1.0)
	await tree.create_timer(0.5).timeout
	check(lt.night > 0.05 and lt.night < 0.95, "过渡中途（night=%.2f）" % lt.night)
	await tree.create_timer(0.7).timeout
	eq(lt.night, 0.0, "过渡完回到白天")
	check(beam != null and not beam.visible, "天亮手电关掉")


func test_console_and_brightness() -> void:
	var level: GameLevel = await _level()
	var lt := level.lighting
	if lt == null or lt.env == null:
		return
	Console.execute("phase night")
	eq(lt.phase, &"night", "控制台 phase night")
	var before := lt.env.ambient_light_energy
	Console.execute("brightness 1.5")
	check(lt.env.ambient_light_energy > before, "调高夜间亮度，环境光变亮")
	lt.set_night_brightness(9.0)
	eq(lt.night_brightness, 1.6, "夜间亮度有上限")
	lt.screens[0].powered = false
	check(not lt.screens[0].light.visible and lt.light_at(AT_SCREEN) < 0.15, "电脑关机：屏幕不亮，桌前变暗")
	Console.execute("phase dusk")
	eq(lt.phase, &"dusk", "控制台 phase dusk")
