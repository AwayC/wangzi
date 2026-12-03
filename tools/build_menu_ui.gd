extends SceneTree
## 生成卡通菜单的主题和四个面板场景（标题界面、开始游戏、设置、测试）：
##   ui/theme/cartoon_theme.tres（每次都重新生成）
##   ui/panels/menu/title_menu.tscn / lobby_panel.tscn / settings_panel.tscn / dev_panel.tscn（已存在的不覆盖，加 -- --force 覆盖）
##   Godot --headless --path . --script res://tools/build_menu_ui.gd [-- --force]
## 布局按 1920×1080 设计（项目的基准分辨率，stretch = canvas_items），对应网页效果图（1280×720）放大 1.5 倍。
## 面板里随设置项 / 入口变化的行由面板脚本运行时生成，这里只搭固定的骨架和 %唯一名称 节点。
## 注意：面板脚本引用了 autoload，构建放在 call_deferred 里。

const THEME_PATH := "res://ui/theme/cartoon_theme.tres"
const MENU_DIR := "res://ui/panels/menu/"
const FONT_PATH := "res://assets/library/fonts/fzjt_cu_yuan.ttf"
const CJK_FONTS := ["PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC",
	"Source Han Sans SC", "WenQuanYi Micro Hei"]

const INK := Candy.INK
const CREAM := Candy.CREAM

var force := false
var written := 0
var skipped := 0
var theme: Theme


func _init() -> void:
	force = OS.get_cmdline_user_args().has("--force")
	_build.call_deferred()


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(MENU_DIR)
	theme = _theme()
	var err := ResourceSaver.save(theme, THEME_PATH)
	if err != OK:
		push_error("保存主题失败: %s" % error_string(err))
	theme = load(THEME_PATH)
	_save_scene(_title_menu(), MENU_DIR + "title_menu.tscn")
	_save_scene(_lobby(), MENU_DIR + "lobby_panel.tscn")
	_save_scene(_settings(), MENU_DIR + "settings_panel.tscn")
	_save_scene(_dev(), MENU_DIR + "dev_panel.tscn")
	print("build_menu_ui: 主题已更新；面板写入 %d 个，跳过已存在 %d 个%s" % [written, skipped, "" if force else "（加 -- --force 覆盖）"])
	quit()


func _save_scene(root: Node, path: String) -> void:
	if FileAccess.file_exists(path) and not force:
		skipped += 1
		root.free()
		return
	_own(root, root)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	var err := ResourceSaver.save(ps, path)
	if err == OK:
		written += 1
	else:
		push_error("保存失败 %s: %s" % [path, error_string(err)])


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		# 运行时由 Candy 工厂生成的按钮里也有子节点，一起保存
		_own(c, owner_node)


# ================= 主题 =================

func _sb(bg: Color, radius := 36, border := 7, shadow := 0, border_color := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border_color
	s.set_border_width_all(border)
	s.border_width_bottom = border + shadow
	s.anti_aliasing = true
	s.corner_detail = 10
	return s


func _margins(s: StyleBox, h: float, v: float, bottom := -1.0) -> StyleBox:
	s.content_margin_left = h
	s.content_margin_right = h
	s.content_margin_top = v
	s.content_margin_bottom = v if bottom < 0.0 else bottom
	return s


func _candy(t: Theme, type: StringName, bg: Color, radius := 33, border := 7, shadow := 12) -> void:
	t.set_type_variation(type, &"Button")
	var normal := _margins(_sb(bg, radius, border, shadow), 30, border, border + shadow)
	var hover := _margins(_sb(bg.lightened(0.14), radius, border, shadow), 30, border, border + shadow)
	# 按下：底部阴影变薄、整块往下沉（上边缩进），文字跟着往下挪
	var sink := shadow - 3
	var pressed := _margins(_sb(bg.darkened(0.06), radius, border, 3), 30, border + sink * 2, border + 3)
	pressed.expand_margin_top = -sink
	var disabled := _margins(_sb(Candy.OFF, radius, border, shadow, INK.lerp(Candy.OFF, 0.45)), 30, border, border + shadow)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(5)
	focus.set_corner_radius_all(radius + 8)
	focus.set_expand_margin_all(8)
	focus.anti_aliasing = true
	t.set_stylebox(&"normal", type, normal)
	t.set_stylebox(&"hover", type, hover)
	t.set_stylebox(&"pressed", type, pressed)
	t.set_stylebox(&"hover_pressed", type, pressed)
	t.set_stylebox(&"disabled", type, disabled)
	t.set_stylebox(&"focus", type, focus)
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		t.set_color(c, type, INK)
	t.set_color(&"font_disabled_color", type, Color(INK, 0.45))
	t.set_color(&"icon_normal_color", type, INK)


func _label(t: Theme, type: StringName, size: int, color := INK, outline := 0, shadow := 0) -> void:
	t.set_type_variation(type, &"Label")
	t.set_font_size(&"font_size", type, size)
	t.set_color(&"font_color", type, color)
	if outline > 0:
		t.set_color(&"font_outline_color", type, INK)
		t.set_constant(&"outline_size", type, outline)
	if shadow > 0:
		t.set_color(&"font_shadow_color", type, INK)
		t.set_constant(&"shadow_offset_x", type, 0)
		t.set_constant(&"shadow_offset_y", type, shadow)
		t.set_constant(&"shadow_outline_size", type, outline)


func _panel(t: Theme, type: StringName, s: StyleBox) -> void:
	t.set_type_variation(type, &"PanelContainer")
	t.set_stylebox(&"panel", type, s)


func _theme() -> Theme:
	var t := Theme.new()
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(CJK_FONTS)
	sys.font_weight = 700
	var font := FontVariation.new()
	font.base_font = load(FONT_PATH)
	font.fallbacks = [sys]
	t.default_font = font
	t.default_font_size = 30
	# 默认文字
	t.set_color(&"font_color", &"Label", INK)
	_label(t, &"Title", 174, Candy.YELLOW, 26, 15)
	_label(t, &"PageTitle", 90, Candy.YELLOW, 18, 10)
	_label(t, &"Head", 60)
	_label(t, &"Strong", 30)
	_label(t, &"Body", 26)
	_label(t, &"Muted", 23, Candy.MUTED)
	_label(t, &"Cream", 26, CREAM)
	_label(t, &"Warn", 24, Candy.WARN)
	_label(t, &"Code", 20, Color("C9F3E3"))
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Menlo", "SF Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	mono.fallbacks = [sys]
	t.set_font(&"font", &"Code", mono)
	# 按钮
	t.set_font_size(&"font_size", &"Button", 36)
	_candy(t, &"CandyYellow", Candy.YELLOW)
	_candy(t, &"CandyMint", Candy.MINT)
	_candy(t, &"CandySky", Candy.SKY)
	_candy(t, &"CandyCoral", Candy.CORAL)
	_candy(t, &"CandyPink", Candy.PINK)
	_candy(t, &"CandyWhite", Color.WHITE)
	_candy(t, &"CandyLilac", Candy.LILAC)
	_candy(t, &"Chipbtn", Candy.MINT, 18, 5, 5)
	t.set_font_size(&"font_size", &"Chipbtn", 23)
	for s in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var sb: StyleBox = t.get_stylebox(s, &"Chipbtn")
		sb.content_margin_left = 18
		sb.content_margin_right = 18
	# 键帽（按下 = 正在等新按键）
	_candy(t, &"Keycap", Color.WHITE, 15, 5, 6)
	t.set_font_size(&"font_size", &"Keycap", 30)
	t.set_stylebox(&"pressed", &"Keycap", _margins(_sb(Candy.YELLOW, 15, 5, 6), 15, 5, 11))
	t.set_stylebox(&"hover_pressed", &"Keycap", t.get_stylebox(&"pressed", &"Keycap"))
	for s in [&"normal", &"hover", &"disabled"]:
		t.get_stylebox(s, &"Keycap").content_margin_left = 15
		t.get_stylebox(s, &"Keycap").content_margin_right = 15
	# 分段选择的一格（toggle）
	t.set_type_variation(&"Seg", &"Button")
	var seg_off := _margins(_sb(Color(1, 1, 1, 0), 18, 0), 12, 6)
	var seg_hover := _margins(_sb(Color(INK, 0.08), 18, 0), 12, 6)
	var seg_on := _margins(_sb(Candy.YELLOW, 18, 5), 12, 6)
	t.set_stylebox(&"normal", &"Seg", seg_off)
	t.set_stylebox(&"hover", &"Seg", seg_hover)
	t.set_stylebox(&"pressed", &"Seg", seg_on)
	t.set_stylebox(&"hover_pressed", &"Seg", seg_on)
	t.set_stylebox(&"disabled", &"Seg", seg_off)
	t.set_stylebox(&"focus", &"Seg", t.get_stylebox(&"focus", &"CandyWhite"))
	t.set_font_size(&"font_size", &"Seg", 25)
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		t.set_color(c, &"Seg", INK)
	# 设置分页（toggle；选中的和下面的卡片连成一体）
	t.set_type_variation(&"Tab", &"Button")
	var tab := _sb(Candy.LILAC, 33, 7)
	tab.corner_radius_bottom_left = 0
	tab.corner_radius_bottom_right = 0
	tab.border_width_bottom = 0
	_margins(tab, 39, 8)
	var tab_hover := tab.duplicate() as StyleBoxFlat
	tab_hover.bg_color = Candy.LILAC.lightened(0.15)
	var tab_on := tab.duplicate() as StyleBoxFlat
	tab_on.bg_color = CREAM
	tab_on.expand_margin_bottom = 9
	t.set_stylebox(&"normal", &"Tab", tab)
	t.set_stylebox(&"hover", &"Tab", tab_hover)
	t.set_stylebox(&"pressed", &"Tab", tab_on)
	t.set_stylebox(&"hover_pressed", &"Tab", tab_on)
	t.set_stylebox(&"focus", &"Tab", StyleBoxEmpty.new())
	t.set_font_size(&"font_size", &"Tab", 42)
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		t.set_color(c, &"Tab", INK)
	# 面板
	_panel(t, &"Card", _margins(_sb(CREAM, 48, 7, 15), 36, 30, 45))
	_panel(t, &"CardFlat", _margins(_sb(CREAM, 48, 7, 15), 0, 0, 0))
	_panel(t, &"Well", _margins(_sb(Color.WHITE, 27, 6), 24, 6))
	_panel(t, &"Chip", _margins(_sb(CREAM, 30, 6, 6), 24, 8, 14))
	_panel(t, &"ChipMint", _margins(_sb(Candy.MINT, 30, 6, 6), 24, 8, 14))
	_panel(t, &"ChipYellow", _margins(_sb(Candy.YELLOW, 30, 6, 6), 24, 8, 14))
	_panel(t, &"InkChip", _margins(_sb(INK, 30, 0), 20, 6))
	_panel(t, &"InkBar", _margins(_sb(INK, 45, 0), 33, 18))
	_panel(t, &"Tip", _margins(_sb(Color("FFF0F6"), 24, 4), 22, 16))
	var foot := _sb(Color(0, 0, 0, 0), 0, 0)
	foot.border_width_top = 6
	foot.border_color = Color(INK, 0.35)
	_panel(t, &"Footer", _margins(foot, 54, 18))
	for pair in [[&"HeadYellow", Candy.YELLOW], [&"HeadCoral", Candy.CORAL]]:
		var h := _sb(pair[1], 41, 0)
		h.border_width_bottom = 7
		h.corner_radius_bottom_left = 0
		h.corner_radius_bottom_right = 0
		_panel(t, pair[0], _margins(h, 42, 18, 25))
	# 输入框（放在 Well 里，自身不画框）
	var le := _margins(StyleBoxEmpty.new(), 12, 4)
	t.set_stylebox(&"normal", &"LineEdit", le)
	t.set_stylebox(&"focus", &"LineEdit", StyleBoxEmpty.new())
	t.set_stylebox(&"read_only", &"LineEdit", le)
	t.set_font_size(&"font_size", &"LineEdit", 39)
	t.set_color(&"font_color", &"LineEdit", INK)
	t.set_color(&"font_uneditable_color", &"LineEdit", Color(INK, 0.5))
	t.set_color(&"font_placeholder_color", &"LineEdit", Color(INK, 0.35))
	t.set_color(&"caret_color", &"LineEdit", INK)
	t.set_color(&"selection_color", &"LineEdit", Color(Candy.MINT, 0.6))
	t.set_constant(&"caret_width", &"LineEdit", 3)
	# 提示气泡
	t.set_stylebox(&"panel", &"TooltipPanel", _margins(_sb(CREAM, 14, 4), 14, 8))
	t.set_color(&"font_color", &"TooltipLabel", INK)
	t.set_font_size(&"font_size", &"TooltipLabel", 22)
	return t


# ================= 场景工具 =================

func _root(script_name: String, node_name: String) -> Control:
	var root := Control.new()
	root.name = node_name
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme
	root.set_script(load(MENU_DIR + script_name))
	var tr := UITransition.new()
	tr.name = "UITransition"
	tr.kind = UITransition.Kind.FADE
	tr.show_time = 0.22
	root.add_child(tr)
	return root


func _u(n: Node, unique_name: String) -> Node:
	n.name = unique_name
	n.unique_name_in_owner = true
	return n


func _at(c: Control, pos: Vector2, size := Vector2.ZERO) -> Control:
	c.position = pos
	if size != Vector2.ZERO:
		c.size = size
	return c


func _dim(root: Control) -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(Candy.NAVY, 0.86)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	# 几颗星星点缀
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var stars := Control.new()
	stars.name = "Stars"
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(stars)
	for i in 9:
		var s := CandyIcon.new()
		s.name = "Star%d" % i
		s.kind = &"star"
		var d := rng.randf_range(16, 34)
		s.size = Vector2(d, d)
		s.position = Vector2(rng.randf_range(560, 1880), rng.randf_range(20, 150))
		s.modulate = Color(1, 1, 1, rng.randf_range(0.5, 0.9))
		stars.add_child(s)


func _label_node(text: String, variation: StringName, font_size := 0) -> Label:
	return Candy.label(text, variation, font_size)


func _back_button() -> Button:
	var b := Candy.icon_button(&"back", "返回", &"sky", 36, Vector2(186, 90))
	return _u(b, "BackBtn")


func _top_bar(root: Control, title: String, title_color := Color.TRANSPARENT) -> HBoxContainer:
	var top := HBoxContainer.new()
	top.name = "Top"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 72
	top.offset_right = -72
	top.offset_top = 48
	top.offset_bottom = 150
	top.add_theme_constant_override(&"separation", 36)
	root.add_child(top)
	var back := _back_button()
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(back)
	var t := _label_node(title, &"PageTitle")
	t.name = "Title"
	if title_color.a > 0.0:
		t.add_theme_color_override(&"font_color", title_color)
	top.add_child(t)
	return top


# ================= 标题界面 =================

func _title_menu() -> Control:
	var root := _root("title_menu.gd", "TitleMenu")
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 左侧压暗一点，按钮和标题在亮的操场画面上也看得清
	var shade := TextureRect.new()
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 1100
	var grad := Gradient.new()
	grad.set_color(0, Color(Candy.INK, 0.42))
	grad.set_color(1, Color(Candy.INK, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(shade)
	# 标题
	var logo: Control = _u(_at(Control.new(), Vector2(96, 54), Vector2(980, 420)), "Logo")
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.pivot_offset = Vector2(290, 250)
	root.add_child(logo)
	var badge := Candy.chip("双人合作闯关", &"ChipMint", 27)
	badge.name = "Badge"
	_at(badge, Vector2(0, 0))
	badge.rotation_degrees = -2.0
	logo.add_child(badge)
	var title := _label_node("王子历险记", &"Title")
	title.name = "TitleText"
	_at(title, Vector2(-6, 52))
	logo.add_child(title)
	var sub := Candy.chip("Demo · 天文社一夜", &"Chip", 42)
	sub.name = "Subtitle"
	_at(sub, Vector2(300, 292))
	sub.rotation_degrees = 3.0
	logo.add_child(sub)
	# 钟点牌（跟着背景镜头换）
	var clock: PanelContainer = _u(Candy.panel(&"Chip"), "Clock")
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	clock.offset_left = -300
	clock.offset_right = -60
	clock.offset_top = 54
	clock.rotation_degrees = 2.0
	root.add_child(clock)
	var crow := HBoxContainer.new()
	crow.name = "Row"
	crow.add_theme_constant_override(&"separation", 16)
	clock.add_child(crow)
	var cic := CandyIcon.new()
	cic.name = "Icon"
	cic.kind = &"clock"
	cic.fill = Candy.YELLOW
	cic.custom_minimum_size = Vector2(69, 69)
	cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(cic)
	var ccol := VBoxContainer.new()
	ccol.name = "Col"
	ccol.add_theme_constant_override(&"separation", -6)
	crow.add_child(ccol)
	ccol.add_child(_u(_label_node("17:05", &"Strong", 51), "ClockTime"))
	ccol.add_child(_u(_label_node("放学了", &"Strong", 21), "ClockCaption"))
	# 菜单按钮（手动摆位置，悬停时往右挪一点）
	var nav := Control.new()
	nav.name = "Nav"
	_at(nav, Vector2(96, 507), Vector2(560, 520))
	root.add_child(nav)
	var specs := [
		["StartBtn", &"play", "开始游戏", &"yellow", 63, 0, 132],
		["DevBtn", &"flask", "测试", &"mint", 45, 156, 96],
		["SettingsBtn", &"gear", "设置", &"sky", 45, 276, 96],
		["QuitBtn", &"exit", "退出", &"coral", 45, 396, 96],
	]
	for s in specs:
		var b := Candy.icon_button(s[1], s[2], s[3], s[4], Vector2(558, s[6]), false)
		_u(b, s[0])
		_at(b, Vector2(0, s[5]), Vector2(558, s[6]))
		(b.get_node("Row") as HBoxContainer).offset_left = 40
		(b.get_node("Row") as HBoxContainer).add_theme_constant_override(&"separation", 22)
		nav.add_child(b)
		if s[0] == "DevBtn":
			var row: HBoxContainer = b.get_node("Row")
			row.add_child(Candy.spacer())
			var tag := Candy.chip("开发用", &"Chip", 22)
			tag.name = "Tag"
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(tag)
	# 底部
	var ver: PanelContainer = Candy.chip("v0.1 · demo 内部测试版", &"InkChip", 21, &"Cream")
	ver.name = "Version"
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_left = 96
	ver.offset_top = -78
	ver.offset_bottom = -33
	_u(ver.get_node("Text"), "VersionText")
	root.add_child(ver)
	var hints := Candy.panel(&"InkChip")
	hints.name = "Hints"
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints.offset_left = -360
	hints.offset_right = -54
	hints.offset_top = -84
	hints.offset_bottom = -33
	root.add_child(hints)
	var hrow := HBoxContainer.new()
	hrow.name = "Row"
	hrow.add_theme_constant_override(&"separation", 12)
	hints.add_child(hrow)
	for pair in [["Enter", "确认"], ["Esc", "返回"]]:
		var k := Candy.chip(pair[0], &"Chip", 20)
		k.name = "Key" + pair[0]
		hrow.add_child(k)
		hrow.add_child(_label_node(pair[1], &"Cream", 22))
	return root


# ================= 开始游戏（建房 / 加入） =================

func _lobby() -> Control:
	var root := _root("lobby_panel.gd", "LobbyPanel")
	_dim(root)
	var top := _top_bar(root, "开始游戏")
	top.add_child(Candy.spacer())
	var steps := Candy.panel(&"Chip")
	steps.name = "Steps"
	steps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(steps)
	var srow := HBoxContainer.new()
	srow.name = "Row"
	srow.add_theme_constant_override(&"separation", 12)
	steps.add_child(srow)
	for pair in [["1", Candy.YELLOW, "一人建房"], ["2", Candy.CORAL, "另一人加入"]]:
		var n := Candy.label(pair[0], &"Strong", 21)
		n.name = "Num" + pair[0]
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.custom_minimum_size = Vector2(39, 39)
		var st := Candy.box(pair[1], 20, 4)
		n.add_theme_stylebox_override(&"normal", st)
		srow.add_child(n)
		srow.add_child(_label_node(pair[2], &"Strong", 25))
	# 两张卡片
	var cards := HBoxContainer.new()
	cards.name = "Cards"
	cards.set_anchors_preset(Control.PRESET_TOP_WIDE)
	cards.offset_left = 120
	cards.offset_right = -120
	cards.offset_top = 210
	cards.add_theme_constant_override(&"separation", 90)
	root.add_child(cards)
	cards.add_child(_lobby_card("HostCard", &"HeadYellow", &"prince", "建房", "你是 王子 · 玩家 1",
		"在本机开一个房间，把地址告诉伙伴。局域网里两台电脑都能连。", true))
	cards.add_child(_lobby_card("JoinCard", &"HeadCoral", &"kid", "加入", "你是 小赤佬 · 玩家 2",
		"填上房主给你的地址。本机双开就用 127.0.0.1。", false))
	# 底栏
	var bar := Candy.panel(&"InkBar")
	bar.name = "Bar"
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 120
	bar.offset_right = -120
	bar.offset_top = -228
	bar.offset_bottom = -60
	root.add_child(bar)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override(&"separation", 27)
	bar.add_child(row)
	for pair in [["Seat1", "王子"], ["Seat2", "小赤佬"]]:
		var seat: PanelContainer = _u(Candy.panel(&"Chip"), pair[0])
		seat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(seat)
		var sr := HBoxContainer.new()
		sr.name = "Row"
		sr.add_theme_constant_override(&"separation", 14)
		seat.add_child(sr)
		sr.add_child(_u(_label_node(pair[1], &"Strong", 36), pair[0] + "Name"))
		var state := Candy.chip("空位", &"Chip", 21)
		_u(state, pair[0] + "State")
		state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.add_child(state)
	var status: Label = _u(_label_node("两人联机：一台建房（王子），另一台填地址加入（小赤佬）", &"Cream", 25), "Status")
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(status)
	var leave: Button = _u(Candy.button("离开房间", &"white", 25, Vector2(0, 84)), "LeaveBtn")
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(leave)
	var start: Button = _u(Candy.icon_button(&"play", "开始", &"yellow", 54, Vector2(240, 114)), "StartBtn")
	start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(start)
	return root


func _lobby_card(node_name: String, head: StringName, avatar: StringName, title: String, who: String,
		desc: String, host: bool) -> Control:
	var card := Candy.panel(&"CardFlat")
	card.name = node_name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.name = "Col"
	col.add_theme_constant_override(&"separation", 0)
	card.add_child(col)
	var hp := Candy.panel(head)
	hp.name = "Head"
	col.add_child(hp)
	var hr := HBoxContainer.new()
	hr.name = "Row"
	hr.add_theme_constant_override(&"separation", 24)
	hp.add_child(hr)
	var av := CandyIcon.new()
	av.name = "Avatar"
	av.kind = avatar
	av.custom_minimum_size = Vector2(102, 102)
	hr.add_child(av)
	var tc := VBoxContainer.new()
	tc.name = "Text"
	tc.add_theme_constant_override(&"separation", 0)
	tc.alignment = BoxContainer.ALIGNMENT_CENTER
	hr.add_child(tc)
	tc.add_child(_label_node(title, &"Head"))
	tc.add_child(_label_node(who, &"Strong", 24))
	var body := MarginContainer.new()
	body.name = "Body"
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 42)
	body.add_theme_constant_override(&"margin_top", 33)
	body.add_theme_constant_override(&"margin_bottom", 42)
	col.add_child(body)
	var bc := VBoxContainer.new()
	bc.name = "Col"
	bc.add_theme_constant_override(&"separation", 24)
	body.add_child(bc)
	var d := _label_node(desc, &"Body")
	d.name = "Desc"
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(0, 78)
	bc.add_child(d)
	var well := Candy.panel(&"Well")
	well.name = "Well"
	well.custom_minimum_size = Vector2(0, 84)
	bc.add_child(well)
	var wr := HBoxContainer.new()
	wr.name = "Row"
	wr.add_theme_constant_override(&"separation", 18)
	well.add_child(wr)
	wr.add_child(_label_node("房间地址" if host else "房主地址", &"Muted"))
	if host:
		var addr: Label = _u(_label_node("本机 · 端口 7777", &"Strong", 39), "HostAddress")
		addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		addr.clip_text = true
		wr.add_child(addr)
		var copy: Button = _u(Candy.button("复制", &"mint"), "CopyBtn")
		copy.theme_type_variation = &"Chipbtn"
		copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wr.add_child(copy)
	else:
		var le: LineEdit = _u(LineEdit.new(), "Address")
		le.text = "127.0.0.1"
		le.placeholder_text = "例如 192.168.1.8"
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wr.add_child(le)
	var btn: Button = _u(Candy.button("建房" if host else "加入", &"yellow" if host else &"coral", 48,
		Vector2(0, 105)), "HostBtn" if host else "JoinBtn")
	bc.add_child(btn)
	return card


# ================= 设置 =================

func _settings() -> Control:
	var root := _root("settings_panel.gd", "SettingsPanel")
	_dim(root)
	var head := HBoxContainer.new()
	head.name = "Head"
	_at(head, Vector2(90, 33))
	head.add_theme_constant_override(&"separation", 18)
	root.add_child(head)
	var gear := CandyIcon.new()
	gear.name = "Gear"
	gear.kind = &"gear"
	gear.fill = Candy.SKY
	gear.custom_minimum_size = Vector2(84, 84)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(gear)
	var title := _label_node("设置", &"PageTitle", 84)
	title.name = "Title"
	head.add_child(title)
	# 卡片
	var card := Candy.panel(&"CardFlat")
	card.name = "Card"
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 90
	card.offset_right = -90
	card.offset_top = 168
	card.offset_bottom = -54
	root.add_child(card)
	var col := VBoxContainer.new()
	col.name = "Col"
	col.add_theme_constant_override(&"separation", 0)
	card.add_child(col)
	var body := MarginContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 60)
	body.add_theme_constant_override(&"margin_top", 45)
	body.add_theme_constant_override(&"margin_bottom", 24)
	col.add_child(body)
	var pages := Control.new()
	pages.name = "Pages"
	body.add_child(pages)
	var disp: GridContainer = _u(GridContainer.new(), "DisplayPage")
	disp.columns = 2
	disp.add_theme_constant_override(&"h_separation", 78)
	disp.add_theme_constant_override(&"v_separation", 21)
	disp.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.add_child(disp)
	var audio_margin := MarginContainer.new()
	_u(audio_margin, "AudioPage")
	audio_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	audio_margin.add_theme_constant_override(&"margin_left", 60)
	audio_margin.add_theme_constant_override(&"margin_right", 60)
	audio_margin.add_theme_constant_override(&"margin_top", 12)
	pages.add_child(audio_margin)
	var audio: VBoxContainer = _u(VBoxContainer.new(), "AudioRows")
	audio.add_theme_constant_override(&"separation", 33)
	audio_margin.add_child(audio)
	var ctrl: HBoxContainer = _u(HBoxContainer.new(), "ControlsPage")
	ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	ctrl.add_theme_constant_override(&"separation", 78)
	pages.add_child(ctrl)
	var left: VBoxContainer = _u(VBoxContainer.new(), "ControlsLeft")
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 21)
	ctrl.add_child(left)
	var keys: GridContainer = _u(GridContainer.new(), "KeyGrid")
	keys.columns = 2
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_theme_constant_override(&"h_separation", 21)
	keys.add_theme_constant_override(&"v_separation", 15)
	ctrl.add_child(keys)
	# 底栏
	var foot := Candy.panel(&"Footer")
	foot.name = "Footer"
	col.add_child(foot)
	var fr := HBoxContainer.new()
	fr.name = "Row"
	fr.add_theme_constant_override(&"separation", 24)
	fr.custom_minimum_size = Vector2(0, 108)
	foot.add_child(fr)
	var reset: Button = _u(Candy.icon_button(&"reset", "恢复默认", &"white", 27, Vector2(0, 84)), "ResetBtn")
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.custom_minimum_size.x = 240
	fr.add_child(reset)
	var saved: PanelContainer = _u(Candy.chip("已保存，下次启动也生效", &"ChipMint", 25), "SavedChip")
	saved.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	saved.rotation_degrees = -3.0
	fr.add_child(saved)
	var dirty: Label = _u(_label_node("有改动还没应用", &"Warn"), "DirtyLabel")
	fr.add_child(dirty)
	fr.add_child(Candy.spacer())
	var back: Button = _u(Candy.button("返回", &"sky", 42, Vector2(186, 90)), "BackBtn")
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.add_child(back)
	var apply: Button = _u(Candy.button("应用", &"yellow", 42, Vector2(210, 90)), "ApplyBtn")
	apply.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.add_child(apply)
	# 分页按钮（放在卡片后面，画在卡片上面，选中的一页和卡片连在一起）
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	_at(tabs, Vector2(450, 75))
	tabs.add_theme_constant_override(&"separation", 18)
	root.add_child(tabs)
	var group := ButtonGroup.new()
	for pair in [["TabDisplay", "画面"], ["TabAudio", "声音"], ["TabControls", "操作"]]:
		var b: Button = _u(Button.new(), pair[0])
		b.text = pair[1]
		b.theme_type_variation = &"Tab"
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 93)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.set_meta(&"ui_no_bounce", true)
		tabs.add_child(b)
	return root


# ================= 测试（开发入口） =================

func _dev() -> Control:
	var root := _root("dev_panel.gd", "DevPanel")
	_dim(root)
	var top := _top_bar(root, "测试", Candy.MINT)
	var tag := Candy.chip("开发用入口 · 正式版隐藏", &"Chip", 24)
	tag.name = "Tag"
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.rotation_degrees = -2.0
	top.add_child(tag)
	var grid: GridContainer = _u(GridContainer.new(), "Entries")
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 36)
	grid.add_theme_constant_override(&"v_separation", 48)
	_at(grid, Vector2(90, 216), Vector2(1140, 760))
	root.add_child(grid)
	var opts := Candy.panel(&"Card")
	opts.name = "Options"
	opts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	opts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	opts.offset_left = -636
	opts.offset_right = -90
	opts.offset_top = 204
	opts.offset_bottom = 999
	root.add_child(opts)
	var col := VBoxContainer.new()
	col.name = "Col"
	col.add_theme_constant_override(&"separation", 24)
	opts.add_child(col)
	var th := HBoxContainer.new()
	th.name = "Head"
	th.add_theme_constant_override(&"separation", 15)
	col.add_child(th)
	th.add_child(_label_node("开局选项", &"Head", 45))
	th.add_child(_label_node("只对单人进入生效", &"Muted", 21))
	for pair in [["NoNpc", "不生成 NPC"], ["DebugDraw", "调试绘制（F3）"]]:
		var r := HBoxContainer.new()
		r.name = pair[0] + "Row"
		col.add_child(r)
		var l := _label_node(pair[1], &"Strong", 27)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		r.add_child(_u(CandySwitch.new(), pair[0]))
	col.add_child(_label_node("开局钟点", &"Strong", 27))
	var clocks: HFlowContainer = _u(HFlowContainer.new(), "Clocks")
	clocks.add_theme_constant_override(&"h_separation", 12)
	clocks.add_theme_constant_override(&"v_separation", 12)
	col.add_child(clocks)
	col.add_child(_label_node("光照", &"Strong", 27))
	var phases: GridContainer = _u(GridContainer.new(), "Phases")
	phases.columns = 4
	phases.add_theme_constant_override(&"h_separation", 12)
	col.add_child(phases)
	var sp := Control.new()
	sp.name = "Spacer"
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(sp)
	var args := Candy.panel(&"InkChip")
	args.name = "Args"
	col.add_child(args)
	var al: Label = _u(_label_node("等同启动参数：（无）", &"Code"), "ArgsLine")
	al.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	al.custom_minimum_size = Vector2(440, 0)
	args.add_child(al)
	return root
