extends UIPanel
## 测试（开发用入口，正式版隐藏）：直接进各个开发 / 评审场景。
## 关卡类入口可以"单人进入"（带右边的开局选项：不生成 NPC、调试绘制、开局钟点、光照，等同对应的启动参数）
## 或"联机进入"（打开开始游戏界面，开始后进这个场景）；预览类入口只看场景，Esc 回标题界面。
## 入口表在 ENTRIES 里，场景由 tools/build_menu_ui.gd 生成。

const PANEL := {"address": "ui/menu/dev_panel", "layer": UILayer.NORMAL, "cache": true}
const LobbyPanel = preload("res://ui/panels/menu/lobby_panel.gd")

## 入口：badge 角标字、title、address 场景地址、desc 说明、color 颜色、level 是否是可玩的关卡（单人 / 联机）
const ENTRIES := [
	{"badge": "天", "title": "demo 关卡 · 天文社一夜", "address": "scenes/levels/demo/demo_level",
		"desc": "完整校园：时间轴、昼夜光照、门锁、保安巡逻。", "color": &"yellow", "level": true},
	{"badge": "沙", "title": "联机沙盒", "address": "scenes/dev/net_sandbox",
		"desc": "一块空地 + 一盏灯 + 学生动画展示，测联机同步。", "color": &"mint", "level": true},
	{"badge": "教", "title": "教室套件预览", "address": "scenes/dev/kit_classroom",
		"desc": "Blender 生成的教室样例套件，看模型和材质。", "color": &"sky", "level": false},
	{"badge": "街", "title": "外景预览", "address": "scenes/dev/surroundings_preview",
		"desc": "围墙外的马路、商铺、居民楼和夜里的灯。", "color": &"pink", "level": false},
]
const CLOCKS := ["", "19:00", "22:00", "23:30", "05:30"]
const PHASES := [["", "自动"], ["day", "白天"], ["dusk", "黄昏"], ["night", "夜晚"]]

@onready var _back_btn: Button = %BackBtn
@onready var _entries: GridContainer = %Entries
@onready var _no_npc: CandySwitch = %NoNpc
@onready var _draw: CandySwitch = %DebugDraw
@onready var _clocks: HFlowContainer = %Clocks
@onready var _phases: GridContainer = %Phases
@onready var _args_line: Label = %ArgsLine

var clock := ""
var phase := ""
var _clock_btns := {}
var _phase_btns := {}


func _on_create() -> void:
	_back_btn.pressed.connect(close)
	for e in ENTRIES:
		_entries.add_child(_entry_card(e))
	var cg := ButtonGroup.new()
	for c in CLOCKS:
		var b := _option_button("默认" if c == "" else c, cg)
		b.pressed.connect(func(): clock = c; _sync())
		_clocks.add_child(b)
		_clock_btns[c] = b
	var pg := ButtonGroup.new()
	for p in PHASES:
		var b := _option_button(p[1], pg)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): phase = p[0]; _sync())
		_phases.add_child(b)
		_phase_btns[p[0]] = b
	_no_npc.toggled.connect(func(_on): _sync())
	_draw.toggled.connect(func(_on): _sync())
	PressBounce.attach_to_buttons(self)


func _on_open(_args: Variant) -> void:
	# 选项初始值跟着当前启动参数走
	_no_npc.set_on(DebugArgs.has("no-npc"))
	_draw.set_on(DebugDraw.shown)
	clock = DebugArgs.get_str("clock", "")
	if not CLOCKS.has(clock):
		clock = ""
	phase = DebugArgs.get_str("phase", "")
	_sync()
	_back_btn.grab_focus.call_deferred()


## 单人进入时传给 Flow.enter_solo 的选项（键就是启动参数名）
func options() -> Dictionary:
	var o := {}
	if _no_npc.button_pressed:
		o["no-npc"] = true
	if _draw.button_pressed:
		o["debug-draw"] = true
	if clock != "":
		o["clock"] = clock
	if phase != "":
		o["phase"] = phase
	return o


func _sync() -> void:
	for c in _clock_btns:
		(_clock_btns[c] as Button).set_pressed_no_signal(c == clock)
	for p in _phase_btns:
		(_phase_btns[p] as Button).set_pressed_no_signal(p == phase)
	var parts := []
	var o := options()
	for k in o:
		parts.append("--%s" % k if o[k] is bool else "--%s=%s" % [k, o[k]])
	_args_line.text = "等同启动参数：" + (" ".join(parts) if not parts.is_empty() else "（无）")


func _option_button(text: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"Keycap"
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = Vector2(0, 63)
	b.add_theme_font_size_override(&"font_size", 27)
	return b


func _entry_card(e: Dictionary) -> Control:
	var color := Candy.color_of(e["color"])
	var card := PanelContainer.new()
	card.name = String(e["address"]).get_file()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size = Vector2(552, 360)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 12)
	card.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 18)
	col.add_child(head)
	var badge := Candy.label(e["badge"], &"Strong", 36)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(72, 72)
	badge.add_theme_stylebox_override(&"normal", Candy.box(color, 24, 6))
	head.add_child(badge)
	var title := Candy.label(e["title"], &"Strong", 39)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var path := Candy.label(e["address"], &"Code")
	var ps := Candy.box(Candy.INK, 12, 0)
	ps.content_margin_left = 12
	ps.content_margin_right = 12
	ps.content_margin_top = 3
	ps.content_margin_bottom = 3
	path.add_theme_stylebox_override(&"normal", ps)
	path.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(path)
	var desc := Candy.label(e["desc"], &"Body", 24)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	col.add_child(desc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 15)
	col.add_child(row)
	var address: String = e["address"]
	var primary := Candy.button("单人进入" if e["level"] else "打开预览", e["color"], 33, Vector2(0, 81))
	primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.pressed.connect(func():
		if e["level"]:
			Flow.enter_solo(address, options())
		else:
			Flow.enter_preview(address))
	row.add_child(primary)
	if e["level"]:
		var online := Candy.button("联机进入", &"white", 33, Vector2(0, 81))
		online.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		online.pressed.connect(func(): UI.open(LobbyPanel, {"level": address}))
		row.add_child(online)
	return card
