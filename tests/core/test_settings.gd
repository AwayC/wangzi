extends TestCase
## 玩家设置：默认值和校正、存盘 / 读盘、画质档位、改键互换、Settings 服务生效（音量、帧率、抗锯齿、渲染精度、按键）、
## 玩家相机跟着设置变。存盘用临时文件，测完把服务、视口、总线、按键都恢复原样。

const TMP := "user://test_settings.cfg"

var _saved := {}


func before_each() -> void:
	await App.wait_ready()
	var vp := tree.root
	_saved = {
		"path": Settings.path, "current": Settings.current,
		"msaa": vp.msaa_3d, "ssaa": vp.screen_space_aa, "taa": vp.use_taa,
		"scale_mode": vp.scaling_3d_mode, "scale": vp.scaling_3d_scale, "atlas": vp.positional_shadow_atlas_size,
		"fps": Engine.max_fps,
		"buses": {},
	}
	for b in [&"Master", &"Music", &"SFX", &"Voice", &"UI"]:
		_saved["buses"][b] = Audio.get_bus_volume(b)
	Settings.path = TMP
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func after_each() -> void:
	Settings.path = _saved["path"]
	Settings.current = _saved["current"]
	InputBindings.apply_primary(Settings.current.bindings)
	var vp := tree.root
	vp.msaa_3d = _saved["msaa"]
	vp.screen_space_aa = _saved["ssaa"]
	vp.use_taa = _saved["taa"]
	vp.scaling_3d_mode = _saved["scale_mode"]
	vp.scaling_3d_scale = _saved["scale"]
	vp.positional_shadow_atlas_size = _saved["atlas"]
	Engine.max_fps = _saved["fps"]
	RenderingServer.directional_shadow_atlas_set_size(
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096), true)
	for b in _saved["buses"]:
		Audio.set_bus_volume(b, _saved["buses"][b])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_defaults_and_sanitize() -> void:
	var s := GameSettings.new()
	for k in GameSettings.DEFAULTS:
		eq(s.get_value(k), GameSettings.DEFAULTS[k], "新建的设置全是默认值：%s" % k)
	eq(s.set_value("audio/music", 2.0), 1.0, "音量超过 1 截到 1")
	eq(s.set_value("controls/fov", 10), 60.0, "FOV 低于 60 截到 60（整数也转成小数）")
	near(s.set_value("controls/mouse_sensitivity", 1.234), 1.2, 0.001, "灵敏度按步长 0.1 取整")
	eq(s.set_value("display/max_fps", 77), 0, "帧率上限不在选项里 → 默认（不限制）")
	eq(s.set_value("display/max_fps", 144), 144, "144 在选项里")
	eq(s.set_value("display/resolution", "123x45"), "1600x900", "没有的分辨率 → 默认")
	eq(s.set_value("display/window_mode", 9), 2, "显示模式下标越界截到最后一个")
	eq(s.set_value("display/vsync", 0), false, "开关接受 0 / 1")
	eq(s.set_value("display/vsync", "yes"), true, "开关给了字符串 → 默认值")
	eq(s.set_value("nope/key", 1), null, "不认识的键忽略")
	check(not s.values.has("nope/key"), "不认识的键不写进去")
	eq(GameSettings.format_value("audio/sfx", 0.8), "80", "音量显示成 0~100")
	eq(GameSettings.format_value("display/max_fps", 0), "不限制", "帧率 0 显示不限制")
	eq(GameSettings.format_value("display/aa", 2), "SMAA", "抗锯齿下标 → 名字")
	# 设置界面的每一行都要有默认值、范围或选项
	for row in GameSettings.ROWS:
		var key: String = row[1]
		check(GameSettings.DEFAULTS.has(key), "ROWS 里的 %s 有默认值" % key)
		if row[3] == "slider":
			check(GameSettings.RANGES.has(key), "滑条 %s 有范围" % key)
		elif row[3] in ["seg", "step"]:
			check(GameSettings.OPTIONS.has(key), "选项行 %s 有选项表" % key)


func test_save_load_roundtrip() -> void:
	var s := GameSettings.new()
	eq(s.load_from(TMP), ERR_FILE_NOT_FOUND, "没有文件时报 ERR_FILE_NOT_FOUND")
	check(s.equals(GameSettings.new()), "没有文件时保持默认")
	s.set_value("audio/master", 0.35)
	s.set_value("display/resolution", "1920x1080")
	s.set_value("controls/invert_y", true)
	s.set_value("controls/fov", 90)
	s.set_binding(&"interact", {"key": KEY_F})
	eq(s.save_to(TMP), OK, "存盘成功")
	var t := GameSettings.new()
	eq(t.load_from(TMP), OK, "读盘成功")
	check(t.equals(s), "读回来和存进去的一样")
	eq(t.binding(&"interact"), {"key": KEY_F}, "改过的键读回来")
	# 手改坏的文件：值类型不对、越界、不认识的动作 → 校正 / 忽略
	var cf := ConfigFile.new()
	cf.load(TMP)
	cf.set_value("controls", "fov", "很大")
	cf.set_value("audio", "music", 7.0)
	cf.set_value("bindings", "fly", {"key": KEY_Q})
	cf.set_value("bindings", "jump", {"what": 1})
	cf.save(TMP)
	var u := GameSettings.new()
	u.load_from(TMP)
	eq(u.get_value("controls/fov"), 75.0, "FOV 写成字符串 → 默认")
	eq(u.get_value("audio/music"), 1.0, "音量 7 → 1")
	check(not u.bindings.has(&"fly"), "不认识的动作不读")
	check(not u.bindings.has(&"jump"), "坏的事件描述不读")
	eq(u.get_value("audio/master"), 0.35, "其余好的值照常读")


func test_quality_presets() -> void:
	var s := GameSettings.new()
	s.apply_quality(0)
	eq(s.get_value("display/quality"), 0, "选低画质")
	eq(s.get_value("display/shadows"), 0, "低画质：阴影低")
	eq(s.get_value("display/aa"), 1, "低画质：FXAA")
	eq(s.get_value("display/render_scale"), 0.75, "低画质：渲染精度 75%")
	s.set_value("display/shadows", 2)
	s.refresh_quality()
	eq(s.get_value("display/quality"), GameSettings.QUALITY_CUSTOM, "单独改阴影后变成自定义")
	s.set_value("display/shadows", 0)
	s.refresh_quality()
	eq(s.get_value("display/quality"), 0, "改回去又对上低画质")


func test_rebind_swap() -> void:
	var s := GameSettings.new()
	eq(s.binding(&"jump"), {"key": KEY_SPACE}, "跳跃默认空格")
	var swapped := s.set_binding(&"jump", {"key": KEY_E})
	eq(swapped, &"interact", "E 原来是交互的键，两个互换")
	eq(s.binding(&"jump"), {"key": KEY_E}, "跳跃改成 E")
	eq(s.binding(&"interact"), {"key": KEY_SPACE}, "交互换成空格")
	s.set_binding(&"jump", {"key": KEY_SPACE})
	eq(s.binding(&"interact"), {"key": KEY_E}, "再换回来")
	check(s.bindings.is_empty(), "和默认一样的不存")
	s.set_binding(&"interact", {"mouse": MOUSE_BUTTON_RIGHT})
	eq(InputBindings.desc_text(s.binding(&"interact")), "鼠标右键", "鼠标键也能绑")
	eq(InputBindings.desc_text({"key": KEY_SPACE}), "空格", "空格显示中文")


func test_service_apply_and_commit() -> void:
	var fired := []
	var on_changed := func(st): fired.append(st)
	Settings.changed.connect(on_changed)
	var s := GameSettings.new()
	s.set_value("audio/music", 0.5)
	s.set_value("audio/sfx", 0.25)
	s.set_value("display/max_fps", 60)
	s.set_value("display/aa", 4)
	s.set_value("display/render_scale", 0.75)
	s.set_binding(&"interact", {"key": KEY_F})
	eq(Settings.commit(s), OK, "commit 存盘成功")
	Settings.changed.disconnect(on_changed)
	eq(fired.size(), 1, "生效后发一次 changed")
	near(Audio.get_bus_volume(&"Music"), 0.5, 0.01, "音乐总线音量")
	near(Audio.get_bus_volume(&"Voice"), 0.25, 0.01, "语音总线跟着音效")
	eq(Engine.max_fps, 60, "帧率上限")
	var vp := tree.root
	eq(vp.msaa_3d, Viewport.MSAA_4X, "MSAA 4x")
	eq(vp.screen_space_aa, Viewport.SCREEN_SPACE_AA_DISABLED, "MSAA 时关掉屏幕空间抗锯齿")
	near(vp.scaling_3d_scale, 0.75, 0.001, "渲染精度 75%")
	eq(vp.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR, "低于 100% 用 FSR 放大")
	var keys := []
	var others := 0
	for ev in InputMap.action_get_events(&"interact"):
		if ev is InputEventKey:
			keys.append((ev as InputEventKey).physical_keycode)
		else:
			others += 1
	eq(keys, [KEY_F], "交互的键盘键换成 F（E 不再触发）")
	check(others >= 2, "交互的鼠标左键、手柄 A 保留")
	eq(InputBindings.primary_text(&"interact"), "F", "交互提示的键帽显示 F")
	check(FileAccess.file_exists(TMP), "写进设置文件")
	var back := GameSettings.new()
	back.load_from(TMP)
	check(back.equals(Settings.current), "文件里的就是当前生效的")
	check(Settings.current != s, "服务里存的是副本，外面再改不影响")
	eq(Settings.restore_defaults(), OK, "恢复默认")
	eq(InputBindings.primary_text(&"interact"), "E", "恢复默认后交互回到 E")
	near(Audio.get_bus_volume(&"Music"), 0.7, 0.01, "恢复默认音乐音量")


func test_player_camera_follows_settings() -> void:
	var p := PlayerController.new()
	add_node(p)
	await wait_frames(2)
	var cam: Camera3D = p._camera
	near(cam.fov, Settings.fov(), 0.01, "本机玩家相机 FOV 按设置")
	var s := GameSettings.new()
	s.set_value("controls/fov", 95)
	s.set_value("controls/invert_y", true)
	Settings.commit(s)
	near(cam.fov, 95.0, 0.01, "改设置后 FOV 立即生效")
	eq(p._pitch_sign(), -1.0, "Y 轴反转后上下视角反过来")
