extends SceneTree
## 生成天文社分区场景 scenes/levels/demo/areas/astronomy.tscn（LV-02）。会覆盖整个文件：手改过就改这里的布局表再重新生成。
## 用法: $G --headless --path . --script res://tools/build_astronomy_area.gd
## 布局按 docs/levels/img/astronomy_plan_blank.png 的标注（房间网格：左上角 = 世界 (6.6, 28.0)，x 向东、z 向南，单位米）。
## 道具模型由 tools/blender/build_astronomy_props.py 生成。
##
## 玩法要点：
## - 电脑桌带轮子（Pushable），开局在房间西北侧（离门远）；电脑连学校的 WiFi，信号从门外走廊来（WifiSource 标记），
##   要把桌子推到门口才满格。
## - 电闸在门北侧墙上（进门一眼看到），灯开关在西北角（北墙靠玻璃幕墙那头，不显眼）。

const OUT := "res://scenes/levels/demo/areas/astronomy.tscn"
const ORIGIN := Vector3(6.6, 0.25, 28.0)  # 房间网格 (0, 0) 的世界坐标（地面高度 0.25）
const CEIL_Y := 3.43
const NORTH_WALL_Z := 28.1    # 北墙内表面
const EAST_WALL_X := 15.69    # 东墙内表面
const DOOR := Vector2(15.8, 31.15)  # 门（campus.tscn 的门位标记，东墙）

const P := "res://assets/props/astronomy/"
const CHAIR := "res://assets/props/classroom/chair_student.glb"
const LIGHT := "res://assets/props/classroom/ceiling_light.glb"

## 圆塔（玻璃幕墙）圆心和窗台内表面半径
const TOWER_C := Vector2(12.0, 30.2)
const SILL_R := 5.24
## 贴着玻璃的道具：世界 x, z, 朝向（度）, 碰撞盒尺寸 (宽, 深)、碰撞盒中心在模型本地 (x, z) 的偏移
## 碰撞盒和 tools/blender/build_astronomy_props.py 里的 K.collider 一致（Blender y → Godot -z）
const GLASS_PROPS := [
	[10.55, 34.55, 172.0, Vector2(1.10, 0.50), Vector2(0.02, -0.02)],  # 纸箱
	[11.6, 34.55, 200.0, Vector2(0.62, 0.62), Vector2(0.0, 0.0)],      # 望远镜
	[12.95, 34.72, 184.0, Vector2(1.40, 0.62), Vector2(0.02, 0.0)],    # 部件堆
]

var _root: Node3D
var _packed := {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_root = Node3D.new()
	_root.name = "Astronomy"
	_root.set_script(load("res://game/level/level_area.gd"))
	_root.set("area_id", "astronomy")
	_root.set("label", "天文社（萃华楼 1F 圆塔南半）")
	var furniture := _group("Furniture")
	var inter := _group("Interactables")
	var markers := _group("Markers")
	var lights := _group("Lights")

	# 长展柜：北墙一排 5 个单元（网格 x 3.3 ~ 8.8），正面朝南
	for i in 5:
		var key := "display_cabinet_a" if i % 2 == 0 else "display_cabinet_b"
		_place(furniture, P + key + ".glb", "DisplayCabinet%d" % (i + 1), Vector3(_gx(3.85 + 1.1 * i), 0, NORTH_WALL_Z + 0.23), 180)

	# 电脑桌（带轮子，开局离门远）+ 椅子：人坐南侧面朝北
	var desk := _place(furniture, P + "astro_computer_desk.glb", "ComputerDesk", _g(2.67, 1.86), 0)
	_place(furniture, CHAIR, "ComputerChair", _g(2.67, 2.42), 0)
	# 能推（Pushable），椅子跟着一起走；推的时候提示显示 WiFi 信号
	desk.set_meta(&"pushable", true)
	desk.set_meta(&"push_name", "电脑桌")
	desk.set_meta(&"push_with", [NodePath("../ComputerChair")])
	desk.set_meta(&"wifi", true)

	# 移动白板：网格 x≈1.25，南北向，板面朝东
	_place(furniture, P + "whiteboard_mobile.glb", "Whiteboard", _g(1.25, 3.43), -90)

	# 大方桌 + 8 把椅子
	var tc := _g(4.68, 4.49)
	_place(furniture, P + "meeting_table.glb", "MeetingTable", tc, 0)
	var n := 0
	for dx in [-1.0, 0.0, 1.0]:
		n += 1
		_place(furniture, CHAIR, "TableChair%d" % n, tc + Vector3(dx, 0, -1.1), 180)
		n += 1
		_place(furniture, CHAIR, "TableChair%d" % n, tc + Vector3(dx, 0, 1.1), 0)
	_place(furniture, CHAIR, "TableChair7", tc + Vector3(-2.1, 0, 0), -90)
	_place(furniture, CHAIR, "TableChair8", tc + Vector3(2.1, 0, 0), 90)

	# 玻璃幕墙边：纸箱、望远镜、拆下的部件（西 → 东）
	_place(furniture, P + "cardboard_boxes.glb", "CardboardBoxes", Vector3(10.55, ORIGIN.y, 34.55), 172)
	_place(furniture, P + "telescope_refractor.glb", "Telescope", Vector3(11.6, ORIGIN.y, 34.55), 200)
	_place(furniture, P + "telescope_parts.glb", "TelescopeParts", Vector3(12.95, ORIGIN.y, 34.72), 184)
	_glass_fill(furniture, GLASS_PROPS)

	# 电闸（门北侧东墙，进门一眼看到）、灯开关（西北角北墙，不显眼）
	_place(inter, P + "breaker_box.glb", "Breaker", Vector3(EAST_WALL_X, ORIGIN.y + 1.55, 30.15), 90)
	_place(inter, P + "light_switch.glb", "LightSwitch", Vector3(7.55, ORIGIN.y + 1.30, NORTH_WALL_Z), 180)

	# 学校 WiFi 信号源：在门外走廊（屋里没有路由器），只有门口附近信号满格，越往里越弱（WifiSignal 读这个标记）
	var wifi := Marker3D.new()
	wifi.position = Vector3(DOOR.x + 1.1, ORIGIN.y + 2.4, DOOR.y)
	wifi.set_meta("good_radius", 2.6)
	wifi.set_meta("max_radius", 5.5)
	_add(markers, wifi, "WifiSource")

	# 吸顶日光灯（模型；灯光与开关逻辑见 IA-04）
	var k := 0
	for p in [Vector2(2.3, 2.2), Vector2(5.8, 2.2), Vector2(2.3, 5.2), Vector2(5.8, 5.2)]:
		k += 1
		var l := _place(lights, LIGHT, "CeilingLight%d" % k, Vector3(_gx(p.x), CEIL_Y, ORIGIN.z + p.y), 90)
		l.position.y = CEIL_Y

	var ps := PackedScene.new()
	var err := ps.pack(_root)
	if err == OK:
		err = ResourceSaver.save(ps, OUT)
	print("RESULT ", "OK " if err == OK else "ERR %d " % err, OUT)
	_root.free()
	quit(0 if err == OK else 1)


func _gx(x: float) -> float:
	return ORIGIN.x + x


## 房间网格坐标 → 世界坐标（地面）
func _g(x: float, z: float) -> Vector3:
	return Vector3(ORIGIN.x + x, ORIGIN.y, ORIGIN.z + z)


func _group(n_name: String) -> Node3D:
	var g := Node3D.new()
	_add(_root, g, n_name)
	return g


func _add(parent: Node, n: Node, n_name: String) -> void:
	n.name = n_name
	parent.add_child(n)
	n.owner = _root


## 道具（方盒碰撞）和弧形玻璃之间的缝宽窄不一，窄处比玩家胶囊（直径 0.56）还窄，
## 跳上去会卡在道具边和窗台边之间悬空下不来。这里沿圆弧每隔一小段角度，
## 从道具背面到窗台补一根看不见的高碰撞柱，把道具之间、道具和玻璃之间的缝都填死。
func _glass_fill(parent: Node, props: Array) -> void:
	var body := StaticBody3D.new()
	_add(parent, body, "GlassGapFill")
	var rects := []
	var a_min := INF
	var a_max := -INF
	for p in props:
		var yaw := deg_to_rad(float(p[2]))
		var c := Vector2(p[0], p[1]) + _rot(p[4], yaw)
		rects.append([c, yaw, (p[3] as Vector2) / 2.0])
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner: Vector2 = c + _rot(Vector2(sx, sz) * (p[3] as Vector2) / 2.0, yaw) - TOWER_C
				var ang := atan2(corner.y, corner.x)
				a_min = minf(a_min, ang)
				a_max = maxf(a_max, ang)
	var step := 0.035
	var n := int(ceil((a_max - a_min) / step))
	# 每个角度：射线从圆心往外，离开最外一个道具盒的距离
	var exits := []
	for i in n + 1:
		exits.append(_ray_exit(a_min + i * step, rects))
	# 没打到道具的角度（道具之间的缝）用两侧较近的那个，把缝也填上
	for i in exits.size():
		if exits[i] < 0.0:
			var l := -1.0
			var r := -1.0
			for j in range(i - 1, -1, -1):
				if exits[j] >= 0.0:
					l = exits[j]
					break
			for j in range(i + 1, exits.size()):
				if exits[j] >= 0.0:
					r = exits[j]
					break
			exits[i] = minf(l if l >= 0.0 else r, r if r >= 0.0 else l)
	for i in exits.size():
		var r0: float = exits[i] - 0.05
		var r1 := SILL_R + 0.08
		if r1 - r0 < 0.05:
			continue
		var ang := a_min + i * step
		var dir := Vector2(cos(ang), sin(ang))
		var mid := TOWER_C + dir * (r0 + r1) / 2.0
		var shape := BoxShape3D.new()
		shape.size = Vector3(r1 - r0, 2.6, step * r1 + 0.04)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = Vector3(mid.x, ORIGIN.y + 1.3, mid.y)
		# 盒子本地 +x 指向径向
		cs.rotation.y = -ang
		_add(body, cs, "Fill%d" % i)


## 模型本地 (x, z) 绕 y 轴转 yaw 后的世界 (x, z)
static func _rot(v: Vector2, yaw: float) -> Vector2:
	return Vector2(v.x * cos(yaw) + v.y * sin(yaw), -v.x * sin(yaw) + v.y * cos(yaw))


## 从塔心沿角度 ang 的射线离开这些矩形的最远距离，打不到返回 -1
func _ray_exit(ang: float, rects: Array) -> float:
	var best := -1.0
	var d := Vector2(cos(ang), sin(ang))
	for r in rects:
		var c: Vector2 = r[0]
		var yaw: float = r[1]
		var h: Vector2 = r[2]
		# 射线变换到矩形本地
		var o := _rot(TOWER_C - c, -yaw)
		var ld := _rot(d, -yaw)
		var t0 := -INF
		var t1 := INF
		var hit := true
		for k in 2:
			var oo := o.x if k == 0 else o.y
			var dd := ld.x if k == 0 else ld.y
			var hh := h.x if k == 0 else h.y
			if absf(dd) < 1e-6:
				if absf(oo) > hh:
					hit = false
				continue
			var ta := (-hh - oo) / dd
			var tb := (hh - oo) / dd
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
		if hit and t0 <= t1 and t1 > 0.0:
			best = maxf(best, t1)
	return best


func _place(parent: Node, path: String, n_name: String, pos: Vector3, yaw_deg: float) -> Node3D:
	if not _packed.has(path):
		_packed[path] = load(path)
	var n: Node3D = (_packed[path] as PackedScene).instantiate()
	n.position = Vector3(pos.x, pos.y if pos.y != 0.0 else ORIGIN.y, pos.z)
	n.rotation_degrees.y = yaw_deg
	_add(parent, n, n_name)
	return n
