extends TestCase
## 配置表（FW-11）、音频服务（FW-09）、噪声事件桥（FW-10）。


func before_each() -> void:
	await App.wait_ready()


func test_registry_from_dir() -> void:
	var r := Registry.from_dir("res://tests/fixtures/defs/good")
	eq(r.size(), 2, "目录里两个配置")
	eq(r.ids(), [&"bread", &"noodle"] as Array[StringName], "id 留空时用文件名，按名字排序")
	check(r.find(&"bread") is Def, "按 id 查到")
	eq(r.validate().size(), 0, "正常目录没有校验错误")


func test_registry_errors_and_fallback() -> void:
	var bad := Registry.from_dir("res://tests/fixtures/defs/bad")
	var errs := bad.validate()
	check(errs.size() == 1 and errs[0].contains("重复"), "重复 id 报错：%s" % [errs])
	var r := Registry.new()
	var empty := Def.new()
	r.add(empty)
	check(r.validate().size() == 1, "代码里加入的空 id 条目报错")
	var unknown := Def.new()
	unknown.id = &"unknown"
	r.add(unknown)
	check(r.find(&"nope") == null, "没设回退项时找不到返回 null")
	r.fallback = unknown
	check(r.find(&"nope") == unknown, "设了回退项时返回回退项")


func test_noise_strength() -> void:
	near(NoiseRule.strength(10.0, 0.0), 1.0, 0.0001, "声源处强度 1")
	near(NoiseRule.strength(10.0, 5.0), 0.5, 0.0001, "一半距离强度 0.5")
	near(NoiseRule.strength(10.0, 12.0), 0.0, 0.0001, "超出最远距离听不到")
	check(not NoiseRule.can_hear(0.0, Vector3.ZERO, Vector3.ZERO), "响度 0 听不到")


func test_audio_noise_and_pool() -> void:
	var heard: Array = []
	var cb := func(pos, loud, src): heard.append([pos, loud, src])
	Events.noise_made.connect(cb)
	var src := add_node(Node3D.new())
	var wav := AudioStreamWAV.new()
	wav.data = PackedByteArray()
	wav.data.resize(800)
	var p := Audio.play_3d(wav, Vector3(1, 0, 2), {"loudness": 12.0, "source": src})
	eq(heard.size(), 1, "带 loudness 的 3D 音效同时发噪声")
	if heard.size() == 1:
		eq(heard[0][0], Vector3(1, 0, 2), "噪声位置")
		eq(heard[0][1], 12.0, "噪声响度")
		check(heard[0][2] == src, "噪声来源")
	Audio.noise(Vector3.ZERO, 3.0)
	eq(heard.size(), 2, "只发噪声不播放")
	Audio.noise(Vector3.ZERO, 0.0)
	eq(heard.size(), 2, "响度 0 不发噪声")
	Events.noise_made.disconnect(cb)
	check(p != null and Audio.busy_count() >= 1, "播放器在播")
	var idle_before := Audio.idle_count()
	Audio.stop(p)
	eq(Audio.idle_count(), idle_before + 1, "停止后回到空闲池")


func test_audio_buses() -> void:
	for b in Audio.BUSES:
		check(AudioServer.get_bus_index(b) >= 0, "总线存在：%s" % b)
	Audio.set_bus_volume(&"SFX", 0.5)
	near(Audio.get_bus_volume(&"SFX"), 0.5, 0.01, "设置线性音量")
	Audio.set_bus_volume(&"SFX", 0.0)
	eq(Audio.get_bus_volume(&"SFX"), 0.0, "音量 0 时静音")
	Audio.set_bus_volume(&"SFX", 1.0)
