extends UIPanel
## 设置界面：画面 / 声音 / 操作三页。改的是一份副本，按"应用"才生效并存盘（Settings.commit）；
## "恢复默认"把副本换回默认值（也要按"应用"）；有没应用的改动时按"返回" / Esc 先提示一次，再按一次才放弃。
## 行按 GameSettings.ROWS 生成（新增设置项不用改这里，除非要新的控件类型）；改键行按 InputBindings.REBINDABLE 生成：
## 点键帽后按一个新键（或鼠标键），Esc 取消；新键已被别的动作占用时两个互换。
## 场景由 tools/build_menu_ui.gd 生成。

const PANEL := {"address": "ui/menu/settings_panel", "layer": UILayer.NORMAL, "cache": true}
const PAGES := [&"display", &"audio", &"controls"]
const AUDIO_ICONS := {"audio/master": [&"speaker", &"yellow"], "audio/music": [&"music", &"pink"],
	"audio/sfx": [&"sfx", &"mint"], "audio/ui": [&"bell", &"sky"]}
const SLIDER_COLORS := {"controls/mouse_sensitivity": &"pink", "controls/fov": &"mint",
	"display/render_scale": &"sky", "display/night_brightness": &"lilac"}

@onready var _tabs: Array[Button] = [%TabDisplay, %TabAudio, %TabControls]
@onready var _pages: Array[Control] = [%DisplayPage, %AudioPage, %ControlsPage]
@onready var _display: GridContainer = %DisplayPage
@onready var _audio: VBoxContainer = %AudioRows
@onready var _controls_left: VBoxContainer = %ControlsLeft
@onready var _keys: GridContainer = %KeyGrid
@onready var _reset_btn: Button = %ResetBtn
@onready var _back_btn: Button = %BackBtn
@onready var _apply_btn: Button = %ApplyBtn
@onready var _saved: Control = %SavedChip
@onready var _dirty: Label = %DirtyLabel

## 正在编辑的副本
var edit: GameSettings
var _rows := {}      # 设置键 → {"kind", "widgets"...}
var _keycaps := {}   # 动作 → Button
var _listening := &""
var _warned := false
var _page := 0


func _on_create() -> void:
	edit = Settings.current.duplicate_settings()
	for row in GameSettings.ROWS:
		_build_row(row[0], row[1], row[2], row[3])
	_build_tip()
	for pair in InputBindings.REBINDABLE:
		_build_key(pair[0], pair[1])
	for i in _tabs.size():
		_tabs[i].pressed.connect(show_page.bind(i))
	_reset_btn.pressed.connect(func():
		edit = GameSettings.new()
		_stop_listening()
		_sync()
		UI.toast("已恢复默认，按「应用」生效"))
	_apply_btn.pressed.connect(apply)
	_back_btn.pressed.connect(_on_back)
	PressBounce.attach_to_buttons(self)


func _on_open(_args: Variant) -> void:
	edit = Settings.current.duplicate_settings()
	_warned = false
	_saved.visible = false
	_stop_listening()
	show_page(_page)
	_sync()


func _on_close() -> void:
	_stop_listening()


func show_page(i: int) -> void:
	_page = clampi(i, 0, PAGES.size() - 1)
	for k in _pages.size():
		_pages[k].visible = k == _page
		_tabs[k].set_pressed_no_signal(k == _page)
	_tabs[_page].grab_focus.call_deferred()


func is_dirty() -> bool:
	return not edit.equals(Settings.current)


## 应用：生效 + 存盘
func apply() -> void:
	_stop_listening()
	var err := Settings.commit(edit)
	edit = Settings.current.duplicate_settings()
	_warned = false
	_sync()
	if err == OK:
		_saved.visible = true
		_saved.pivot_offset = _saved.size * 0.5
		_saved.scale = Vector2(0.6, 0.6)
		create_tween().tween_property(_saved, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		UI.toast("保存失败：%s" % error_string(err))


func _on_back() -> void:
	if _listening != &"":
		_stop_listening()
		return
	if is_dirty() and not _warned:
		_warned = true
		_dirty.text = "还没应用！再按一次「返回」就放弃改动"
		return
	close()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back()


# ---------------- 改键 ----------------

func _input(event: InputEvent) -> void:
	if not is_open or _listening == &"":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE or (event as InputEventKey).keycode == KEY_ESCAPE:
			_stop_listening()
			return
		_rebind(InputBindings.event_desc(event))
	elif event is InputEventMouseButton and event.pressed:
		var d := InputBindings.event_desc(event)
		if d.is_empty():
			return
		get_viewport().set_input_as_handled()
		_rebind(d)


func _rebind(desc: Dictionary) -> void:
	if desc.is_empty():
		return
	var action := _listening
	_stop_listening()
	var swapped := edit.set_binding(action, desc)
	if swapped != &"":
		UI.toast("「%s」和「%s」的按键互换了" % [InputBindings.action_label(action), InputBindings.action_label(swapped)])
	_sync()


func _start_listening(action: StringName) -> void:
	_stop_listening()
	_listening = action
	var cap: Button = _keycaps[action]
	cap.set_pressed_no_signal(true)
	cap.text = "按新键…"


func _stop_listening() -> void:
	if _listening != &"" and _keycaps.has(_listening):
		(_keycaps[_listening] as Button).set_pressed_no_signal(false)
	_listening = &""
	if edit != null:
		for a in _keycaps:
			(_keycaps[a] as Button).text = InputBindings.desc_text(edit.binding(a))


# ---------------- 生成行 ----------------

func _build_row(page: String, key: String, title: String, kind: String) -> void:
	if page == "audio" and kind == "slider":
		_build_volume(key, title)
		return
	var row := HBoxContainer.new()
	row.name = key.replace("/", "_")
	row.custom_minimum_size = Vector2(0, 93)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 24)
	var name_label := Candy.label(title, &"Strong")
	name_label.custom_minimum_size = Vector2(198, 0)
	row.add_child(name_label)
	var info := {"kind": kind, "row": row}
	match kind:
		"seg":
			var well := Candy.panel(&"Well")
			well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var segs := HBoxContainer.new()
			segs.add_theme_constant_override(&"separation", 6)
			well.add_child(segs)
			var group := ButtonGroup.new()
			var buttons := []
			for v in GameSettings.option_values(key):
				var b := Button.new()
				b.theme_type_variation = &"Seg"
				b.toggle_mode = true
				b.button_group = group
				b.text = GameSettings.format_value(key, v)
				b.custom_minimum_size = Vector2(0, 60)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(_on_pick.bind(key, v))
				segs.add_child(b)
				buttons.append([v, b])
			row.add_child(well)
			info["buttons"] = buttons
		"step":
			var prev := Candy.button("‹", &"sky", 39, Vector2(72, 75))
			var next := Candy.button("›", &"sky", 39, Vector2(72, 75))
			var well := Candy.panel(&"Well")
			well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			well.custom_minimum_size = Vector2(0, 72)
			well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var value := Candy.label("", &"Strong", 34)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			well.add_child(value)
			prev.pressed.connect(_on_step.bind(key, -1))
			next.pressed.connect(_on_step.bind(key, 1))
			prev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(prev)
			row.add_child(well)
			row.add_child(next)
			info["value"] = value
			info["prev"] = prev
			info["next"] = next
		"toggle":
			var sw := CandySwitch.new()
			sw.toggled.connect(func(on: bool): _set_value(key, on))
			row.add_child(sw)
			var txt := Candy.label("", &"Strong", 26)
			row.add_child(txt)
			info["switch"] = sw
			info["value"] = txt
		"slider":
			var r: Array = GameSettings.RANGES[key]
			var sl := CandySlider.new()
			sl.min_value = r[0]
			sl.max_value = r[1]
			sl.step = r[2]
			sl.fill_color = Candy.color_of(SLIDER_COLORS.get(key, &"yellow"))
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.value_changed.connect(func(v: float): _set_value(key, v))
			row.add_child(sl)
			var txt := Candy.label("", &"Strong", 34)
			txt.custom_minimum_size = Vector2(108, 0)
			txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(txt)
			info["slider"] = sl
			info["value"] = txt
	_rows[key] = info
	match page:
		"display":
			_display.add_child(row)
		"controls":
			_controls_left.add_child(row)
		_:
			_audio.add_child(row)


func _build_volume(key: String, title: String) -> void:
	var spec: Array = AUDIO_ICONS.get(key, [&"speaker", &"yellow"])
	var color := Candy.color_of(spec[1])
	var card := PanelContainer.new()
	card.name = key.replace("/", "_")
	var sb := Candy.box(Color.WHITE, 36, 6, 8)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 12
	sb.content_margin_bottom = 18
	card.add_theme_stylebox_override(&"panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 30)
	row.custom_minimum_size = Vector2(0, 96)
	card.add_child(row)
	var badge := PanelContainer.new()
	var bs := Candy.box(color, 38, 6)
	bs.set_content_margin_all(12)
	badge.add_theme_stylebox_override(&"panel", bs)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic := CandyIcon.new()
	ic.kind = spec[0]
	ic.custom_minimum_size = Vector2(51, 51)
	badge.add_child(ic)
	row.add_child(badge)
	var name_label := Candy.label(title, &"Strong", 33)
	name_label.custom_minimum_size = Vector2(180, 0)
	row.add_child(name_label)
	var r: Array = GameSettings.RANGES[key]
	var sl := CandySlider.new()
	sl.min_value = r[0]
	sl.max_value = r[1]
	sl.step = r[2]
	sl.fill_color = color
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float): _set_value(key, v))
	row.add_child(sl)
	var chip := PanelContainer.new()
	var cs := Candy.box(color, 30, 5)
	cs.content_margin_top = 4
	cs.content_margin_bottom = 4
	chip.add_theme_stylebox_override(&"panel", cs)
	chip.custom_minimum_size = Vector2(123, 0)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var txt := Candy.label("", &"Strong", 33)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(txt)
	row.add_child(chip)
	_rows[key] = {"kind": "slider", "row": card, "slider": sl, "value": txt}
	_audio.add_child(card)


func _build_tip() -> void:
	var tip := Candy.panel(&"Tip")
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 15)
	tip.add_child(r)
	var ic := CandyIcon.new()
	ic.kind = &"bulb"
	ic.custom_minimum_size = Vector2(45, 45)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(ic)
	var l := Candy.label("点右边的键帽，再按一个新按键就能改键；Esc 取消。手柄按键不受影响。", &"Body", 23)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	_controls_left.add_child(tip)


func _build_key(action: StringName, title: String) -> void:
	var cell := PanelContainer.new()
	cell.name = String(action)
	var sb := Candy.box(Color.WHITE, 24, 5)
	sb.content_margin_left = 21
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	cell.add_theme_stylebox_override(&"panel", sb)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := HBoxContainer.new()
	r.custom_minimum_size = Vector2(0, 66)
	cell.add_child(r)
	var l := Candy.label(title, &"Strong", 26)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	var cap := Button.new()
	cap.theme_type_variation = &"Keycap"
	cap.toggle_mode = true
	cap.custom_minimum_size = Vector2(84, 60)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.tooltip_text = "点一下再按新按键"
	cap.pressed.connect(func():
		if _listening == action:
			_stop_listening()
		else:
			_start_listening(action))
	r.add_child(cap)
	_keycaps[action] = cap
	_keys.add_child(cell)


# ---------------- 改值、同步 ----------------

func _on_pick(key: String, v: Variant) -> void:
	if key == "display/quality":
		edit.apply_quality(int(v))
	else:
		_set_value(key, v)
		return
	_after_change()


func _on_step(key: String, dir: int) -> void:
	var vals := GameSettings.option_values(key)
	var i := vals.find(edit.get_value(key))
	i = clampi((i if i >= 0 else 0) + dir, 0, vals.size() - 1)
	_set_value(key, vals[i])


func _set_value(key: String, v: Variant) -> void:
	edit.set_value(key, v)
	if key in ["display/shadows", "display/aa", "display/render_scale"]:
		edit.refresh_quality()
	_after_change()


func _after_change() -> void:
	_warned = false
	_saved.visible = false
	_sync()


## 把副本的值显示到控件上（不触发控件信号）
func _sync() -> void:
	for key in _rows:
		var info: Dictionary = _rows[key]
		var v: Variant = edit.get_value(key)
		match info["kind"]:
			"seg":
				for pair in info["buttons"]:
					(pair[1] as Button).set_pressed_no_signal(pair[0] == v)
			"step":
				(info["value"] as Label).text = GameSettings.format_value(key, v)
				var vals := GameSettings.option_values(key)
				var i := vals.find(v)
				(info["prev"] as Button).disabled = i <= 0
				(info["next"] as Button).disabled = i < 0 or i >= vals.size() - 1
			"toggle":
				(info["switch"] as CandySwitch).set_on(bool(v))
				(info["value"] as Label).text = GameSettings.format_value(key, v)
			"slider":
				(info["slider"] as CandySlider).set_value_no_signal(float(v))
				(info["slider"] as CandySlider).queue_redraw()
				(info["value"] as Label).text = GameSettings.format_value(key, v)
	# 全屏时窗口大小没意义
	if _rows.has("display/resolution"):
		var windowed := int(edit.get_value("display/window_mode")) == 0
		var res: Dictionary = _rows["display/resolution"]
		(res["row"] as Control).modulate.a = 1.0 if windowed else 0.45
		if not windowed:
			(res["prev"] as Button).disabled = true
			(res["next"] as Button).disabled = true
	if _listening == &"":
		_stop_listening()
	var dirty := is_dirty()
	_dirty.visible = dirty
	if not _warned:
		_dirty.text = "有改动还没应用"
	_apply_btn.disabled = not dirty
