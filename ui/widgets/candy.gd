class_name Candy
extends RefCounted
## 卡通菜单风格（标题界面、开始游戏、设置、测试）的调色板和小控件工厂。
## 主题 ui/theme/cartoon_theme.tres 由 tools/build_menu_ui.gd 生成，里面的类型变体：
##   按钮  CandyYellow / CandyMint / CandySky / CandyCoral / CandyPink / CandyWhite / CandyLilac（粗描边 + 底部硬阴影，按下会"沉"下去）
##         Seg（分段选择里的一格）、Tab（设置分页）、Keycap（改键键帽）、Chipbtn（小号描边按钮）
##   面板  Card（奶油色大卡片）、CardFlat（同上，无内边距）、Well（白底描边框）、Chip / ChipMint / ChipYellow（小牌子）、
##         InkChip（深色胶囊）、InkBar（深色底栏）、Tip（提示框）、HeadYellow / HeadCoral（卡片头）
##   文字  Title（大标题）、PageTitle（页面标题）、Head（卡片标题）、Strong、Body、Muted、Cream、Code
## 面板里运行时生成的行（设置项、改键、测试入口）用这里的工厂函数，样式全部走主题。

const THEME_PATH := "res://ui/theme/cartoon_theme.tres"

const INK := Color("1B1640")
const CREAM := Color("FFF6E0")
const YELLOW := Color("FFCF3F")
const MINT := Color("5FD3A8")
const SKY := Color("6EC3FF")
const CORAL := Color("FF8E80")
const PINK := Color("FF9EC7")
const LILAC := Color("9B97E6")
const OFF := Color("C9C5E8")
const MUTED := Color("5B5580")
const NAVY := Color("262B66")
const WARN := Color("7A2F25")
const WHITE := Color("FFFFFF")

## 按钮颜色名 → 类型变体
const BUTTONS := {
	&"yellow": &"CandyYellow", &"mint": &"CandyMint", &"sky": &"CandySky", &"coral": &"CandyCoral",
	&"pink": &"CandyPink", &"white": &"CandyWhite", &"lilac": &"CandyLilac",
}


static func color_of(name: StringName) -> Color:
	match name:
		&"yellow": return YELLOW
		&"mint": return MINT
		&"sky": return SKY
		&"coral": return CORAL
		&"pink": return PINK
		&"lilac": return LILAC
	return WHITE


static func label(text: String, variation := &"Body", font_size := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font_size > 0:
		l.add_theme_font_size_override(&"font_size", font_size)
	return l


static func button(text: String, color := &"white", font_size := 0, min_size := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = BUTTONS.get(color, &"CandyWhite")
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	if font_size > 0:
		b.add_theme_font_size_override(&"font_size", font_size)
	return b


## 图标 + 文字的按钮（文字靠左或居中），图标是 CandyIcon
static func icon_button(icon: StringName, text: String, color := &"white", font_size := 0,
		min_size := Vector2.ZERO, center := true) -> Button:
	var b := button("", color, 0, min_size)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER if center else BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override(&"separation", 12)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 24
	row.offset_right = -24
	row.offset_bottom = -12  # 底部是硬阴影
	b.add_child(row)
	var ic := CandyIcon.new()
	ic.name = "Icon"
	ic.kind = icon
	var s := float(font_size if font_size > 0 else 30) * 1.1
	ic.custom_minimum_size = Vector2(s, s)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := label(text, &"Strong", font_size)
	l.name = "Text"
	row.add_child(l)
	return b


static func panel(variation: StringName) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p


## 小牌子：底色 + 一行字
static func chip(text: String, variation := &"Chip", font_size := 0, label_variation := &"Strong") -> PanelContainer:
	var p := panel(variation)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, label_variation, font_size)
	l.name = "Text"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## 圆角块的样式（运行时换色用：座位、入口卡片顶上的胶带等）
static func box(bg: Color, radius := 24, border := 6, shadow := 0, border_color := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border_color
	s.set_border_width_all(border)
	s.border_width_bottom = border + shadow
	s.anti_aliasing = true
	s.corner_detail = 10
	return s
