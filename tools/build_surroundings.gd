extends SceneTree
## 拼装校园外景场景 scenes/levels/surroundings.tscn（demo 关卡实例化它），并生成评审场景 scenes/dev/surroundings_preview.tscn
##（校园底图 + 外景，没有关卡脚本，给 tools/screenshot_scene.gd 用校园里的评审机位截图）。
## 布局读 data/map/campus_surroundings.json，模型尺寸和窗户位置读 data/map/surroundings_models.json
##（两者和 assets/env/surroundings/*.gltf 都由 tools/blender/build_surroundings.py 生成）。
## 用法: $G --headless --path . --script res://tools/build_surroundings.gd
##
## 生成的节点：
##   Ground      地面与路网（一个模型）
##   Buildings   沿街商住楼、居民楼、中景高层（按 rows / singles 摆放；非第一排带 meta no_shadow，运行时关投影）
##   Skyline     远处的素材库城市楼（按目标高度缩放）
##   Trees / Lamps  行道树、路灯：按 64 m 一格的 MultiMesh
##   Barriers    校门外沥青路外沿的挡墙（外景唯一的碰撞）
##   Night       夜里才显示（Surroundings.set_night）：亮窗、路灯发光面、路灯聚光灯、航空障碍灯

const CFG := "res://data/map/campus_surroundings.json"
const META := "res://data/map/surroundings_models.json"
const OUT := "res://scenes/levels/surroundings.tscn"
const PREVIEW := "res://scenes/dev/surroundings_preview.tscn"
const CAMPUS := "res://scenes/levels/campus.tscn"
const MOD_DIR := "res://assets/env/surroundings/"
const SCRIPT := "res://game/world/surroundings.gd"
const CELL := 64.0
## 离校园（外包框）这么近的格子里的树才投影
const SHADOW_NEAR := 30.0
const CAMPUS_BOX := Rect2(0, 0, 174, 88)
const FACE_ROT := {"north": 0.0, "south": 180.0, "east": -90.0, "west": 90.0}
## 树、路灯的可见距离（米）
const PROP_RANGE := 460.0

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform float energy = 1.45;

void fragment() {
	// 窗帘、灯罩的明暗：上亮下暗一点，边上收一圈
	vec2 e = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.08, min(e.x, e.y));
	ALBEDO = COLOR.rgb * energy * mix(0.72, 1.0, 1.0 - UV.y) * mix(0.55, 1.0, edge);
}
"""

## 亮窗颜色：暖黄（灯泡）、白（日光灯）、蓝白（电视、电脑），权重
const WIN_COLORS := [[Color(1.0, 0.74, 0.42), 6], [Color(0.98, 0.95, 0.86), 3], [Color(0.62, 0.74, 1.0), 2]]

var _cfg: Dictionary
var _meta: Dictionary
var _scene: Node3D
var _packed := {}
var _mesh_cache := {}
var _glow_mat: ShaderMaterial
var _win_cells := {}
var _shop_cells := {}
var _n_buildings := 0
var _n_lit := 0
var _n_windows := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_cfg = JSON.parse_string(FileAccess.get_file_as_string(CFG))
	_meta = JSON.parse_string(FileAccess.get_file_as_string(META))
	if _cfg == null or _meta == null:
		push_error("读不到 %s 或 %s（先跑 tools/blender/build_surroundings.py）" % [CFG, META])
		quit(1)
		return
	var sh := Shader.new()
	sh.code = GLOW_SHADER
	_glow_mat = ShaderMaterial.new()
	_glow_mat.shader = sh

	_scene = Node3D.new()
	_scene.name = "Surroundings"
	_scene.set_script(load(SCRIPT))
	_scene.set_meta("source", CFG)

	var ground := _instance(_scene, "ground", "Ground")
	ground.position.y = 0.0
	ground.set_meta("no_shadow", true)
	var buildings := _group(_scene, "Buildings")
	var night := _group(_scene, "Night")
	night.visible = false
	_rows(buildings)
	_singles(buildings)
	var skyline := _group(_scene, "Skyline")
	var beacons: Array = []
	_library(skyline, beacons)
	for b in buildings.get_children():
		var m: Dictionary = _meta.get(String(b.get_meta("model", "")), {})
		for p in m.get("beacons", []):
			beacons.append((b as Node3D).transform * Vector3(p[0], p[1], p[2]))
	_trees(_group(_scene, "Trees"))
	_lamps(_group(_scene, "Lamps"), night)
	_night_windows(night)
	_night_beacons(night, beacons)
	_barriers()

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := _save(_scene, OUT)
	_scene.free()
	if err == OK:
		err = _save_preview()
	print("楼 %d 栋，窗 %d 扇（夜里亮 %d），行道树 %d 棵，路灯 %d 盏（聚光灯 %d）" % [
		_n_buildings, _n_windows, _n_lit, _count("trees"), _count("lamps"), _count("lights")])
	print("RESULT ", "OK " if err == OK else "ERR %d " % err, OUT)
	quit(0 if err == OK else 1)


var _counts := {}


func _count(k: String, add := 0) -> int:
	_counts[k] = int(_counts.get(k, 0)) + add
	return _counts[k]


func _save(root: Node, path: String) -> int:
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err == OK:
		err = ResourceSaver.save(ps, path)
	return err


## 评审场景：校园底图 + 外景（不挂关卡脚本，可以直接截图）
func _save_preview() -> int:
	var root := Node3D.new()
	root.name = "SurroundingsPreview"
	for p in [CAMPUS, OUT]:
		var n: Node = (load(p) as PackedScene).instantiate()
		root.add_child(n, true)
		n.owner = root
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW.get_base_dir()))
	var err := _save(root, PREVIEW)
	root.free()
	return err


# ---------------------------------------------------------------- 节点工具

func _add(parent: Node, n: Node, n_name: String) -> Node:
	n.name = n_name
	parent.add_child(n, true)
	n.owner = _scene
	return n


func _group(parent: Node, n_name: String) -> Node3D:
	return _add(parent, Node3D.new(), n_name)


func _instance(parent: Node, model: String, n_name: String) -> Node3D:
	if not _packed.has(model):
		_packed[model] = load(MOD_DIR + model + ".gltf")
	var n: Node3D = (_packed[model] as PackedScene).instantiate()
	n.set_meta("model", model)
	_add(parent, n, n_name)
	return n


## 模型里的第一个网格（MultiMesh 用）
func _mesh_of(path: String) -> Mesh:
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var inst: Node = (load(path) as PackedScene).instantiate()
	var mis := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (mis[0] as MeshInstance3D).mesh if not mis.is_empty() else null
	inst.free()
	_mesh_cache[path] = mesh
	return mesh


static func _cell_key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func _near_campus(key: Vector2i) -> bool:
	var r := Rect2(key.x * CELL, key.y * CELL, CELL, CELL)
	return r.intersects(CAMPUS_BOX.grow(SHADOW_NEAR))


## 一组变换做成 MultiMeshInstance3D；colors 不为空时用实例颜色。
## 实例数据不能直接写进 MultiMesh：--headless 下渲染服务器是空实现，MultiMesh 的缓冲区存不住，保存出来是空的。
## 所以按 MultiMesh.buffer 的格式（每个实例 3×4 变换行优先 + 颜色）存在节点 meta "buffer" 里，Surroundings 加载时填进去。
func _multimesh(parent: Node, n_name: String, mesh: Mesh, xfs: Array, colors: Array = [], material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var buf := PackedFloat32Array()
	for i in xfs.size():
		var t: Transform3D = xfs[i]
		var bs := t.basis
		buf.append_array([bs.x.x, bs.y.x, bs.z.x, t.origin.x, bs.x.y, bs.y.y, bs.z.y, t.origin.y, bs.x.z, bs.y.z, bs.z.z, t.origin.z])
		if mm.use_colors:
			var c: Color = colors[i]
			buf.append_array([c.r, c.g, c.b, c.a])
	# 用 buffer 填数据时 MultiMesh 不会重算包围盒（会是空的、整个被剔除掉），这里算好存成 custom_aabb
	var mesh_bb := mesh.get_aabb()
	var bb := AABB()
	for i in xfs.size():
		var one: AABB = (xfs[i] as Transform3D) * mesh_bb
		bb = one if i == 0 else bb.merge(one)
	mm.custom_aabb = bb
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.set_meta("buffer", buf)
	if material != null:
		mmi.material_override = material
	_add(parent, mmi, n_name)
	return mmi


# ---------------------------------------------------------------- 楼房

## 模型在 rot_deg 朝向下的占地（世界坐标相对位置）：Rect2(x, z, 宽, 深)
func _footprint(model: String, rot_deg: float) -> Rect2:
	var bb: Array = _meta[model].aabb
	var basis := Basis(Vector3.UP, deg_to_rad(rot_deg))
	var r := Rect2()
	var first := true
	for x in [bb[0], bb[3]]:
		for z in [bb[2], bb[5]]:
			var p := basis * Vector3(x, 0, z)
			if first:
				r = Rect2(p.x, p.z, 0, 0)
				first = false
			else:
				r = r.expand(Vector2(p.x, p.z))
	return r


func _hits_skip(skips: Array, lo: float, hi: float) -> float:
	for s in skips:
		if hi > float(s[0]) and lo < float(s[1]):
			return float(s[1])
	return NAN


func _rows(parent: Node3D) -> void:
	var ri := 0
	for r in _cfg.rows:
		if not r.has("models"):
			continue
		var models: Array = r.models
		var rng := RandomNumberGenerator.new()
		rng.seed = int(r.get("seed", ri))
		var rot: float = FACE_ROT[r.face]
		var along_x: bool = r.axis == "x"
		var gap := float(r.get("gap", 6))
		var cur := float(r.from)
		var k := rng.randi_range(0, models.size() - 1)
		var fill: Array = r.get("fill", [])
		var guard := 0
		while guard < 400:
			guard += 1
			# 按顺序轮到的模型放不下（碰到 skip 或超出 to）时，依次试别的模型和 fill 里的短楼
			var model := ""
			var fp := Rect2()
			var next_cur := INF
			var picked := -1
			var cands: Array = []
			for j in models.size():
				cands.append(models[(k + j) % models.size()])
			cands += fill
			for ci in cands.size():
				var cand: String = cands[ci]
				var cfp := _footprint(cand, rot)
				var clen := cfp.size.x if along_x else cfp.size.y
				if cur + clen > float(r.to):
					continue
				var skip_to := _hits_skip(r.get("skip", []), cur, cur + clen)
				if is_nan(skip_to):
					model = cand
					fp = cfp
					picked = ci
					break
				next_cur = minf(next_cur, skip_to)
			if model == "":
				if next_cur == INF:
					break
				cur = next_cur
				continue
			var length := fp.size.x if along_x else fp.size.y
			var hi := cur + length
			# 垂直方向：front 对齐正面外沿，否则按 line 居中（居民楼前后错开一点）
			var perp: float
			var fp_lo := fp.position.y if along_x else fp.position.x
			var fp_hi := fp_lo + (fp.size.y if along_x else fp.size.x)
			if r.has("front"):
				var face_neg: bool = r.face in ["north", "west"]
				perp = float(r.front) - (fp_lo if face_neg else fp_hi)
			else:
				perp = float(r.line) - (fp_lo + fp_hi) / 2.0 + rng.randf_range(-1.5, 1.5)
			var a := cur - (fp.position.x if along_x else fp.position.y)
			var pos := Vector3(a, float(_cfg.ground.y), perp) if along_x else Vector3(perp, float(_cfg.ground.y), a)
			_building(parent, model, pos, rot, bool(r.get("shadow", false)), "R%d_%s" % [ri, model])
			cur = hi + gap + (0.0 if r.has("front") else rng.randf_range(0.0, 3.0))
			if picked < models.size():
				k += picked + 1
		ri += 1


func _singles(parent: Node3D) -> void:
	for s in _cfg.get("singles", []):
		_building(parent, s[0], Vector3(s[1], float(_cfg.ground.y), s[2]), float(s[3]), false, "S_" + String(s[0]))


func _building(parent: Node3D, model: String, pos: Vector3, rot: float, shadow: bool, n_name: String) -> void:
	var n := _instance(parent, model, n_name)
	n.position = pos
	n.rotation_degrees.y = rot
	if not shadow:
		n.set_meta("no_shadow", true)
	_n_buildings += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s_%d_%d" % [n.name, int(pos.x), int(pos.z)]) + int(_cfg.windows.seed)
	var lit := float(_cfg.windows.lit_ratio)
	for w in _meta[model].get("windows", []):
		_n_windows += 1
		var kind: String = w[7]
		var ratio := float(_cfg.windows.shop_lit) if kind == "shop" else (lit * 0.5 if kind == "stair" else lit)
		if rng.randf() >= ratio:
			continue
		var xf := n.transform
		var c := xf * Vector3(w[0], w[1], w[2])
		var nrm := (xf.basis * Vector3(w[3], 0, w[4])).normalized()
		var col: Color = Color(1.0, 0.97, 0.9) * 1.25 if kind == "shop" else _pick_color(rng)
		_add_window(c, nrm, Vector2(w[5], w[6]), col, kind == "shop")


func _pick_color(rng: RandomNumberGenerator) -> Color:
	var total := 0
	for e in WIN_COLORS:
		total += int(e[1])
	var t := rng.randi_range(0, total - 1)
	for e in WIN_COLORS:
		t -= int(e[1])
		if t < 0:
			return (e[0] as Color) * rng.randf_range(0.55, 1.05)
	return WIN_COLORS[0][0]


func _add_window(c: Vector3, nrm: Vector3, size: Vector2, col: Color, shop: bool) -> void:
	var right := Vector3.UP.cross(nrm).normalized()
	var basis := Basis(right * size.x, Vector3.UP * size.y, nrm)
	var cells := _shop_cells if shop else _win_cells
	var key := _cell_key(c)
	if not cells.has(key):
		cells[key] = [[], []]
	cells[key][0].append(Transform3D(basis, c))
	cells[key][1].append(col)
	_n_lit += 1


## 远处的素材库城市楼：按目标高度等比缩放、底面中心放到指定位置
func _library(parent: Node3D, beacons: Array) -> void:
	var lib: Dictionary = _cfg.get("library", {})
	var specs: Dictionary = lib.get("models", {})
	var i := 0
	for p in lib.get("place", []):
		var spec: Dictionary = specs[p[0]]
		var ps := load(spec.path) as PackedScene
		var inst: Node3D = ps.instantiate()
		var bb := _aabb_of(inst, Transform3D.IDENTITY)
		var s := float(spec.height) / bb.size.y
		var holder := Node3D.new()
		_add(parent, holder, "%s_%d" % [p[0], i])
		holder.position = Vector3(p[1], float(_cfg.ground.y), p[2])
		holder.rotation_degrees.y = float(p[3])
		holder.set_meta("no_shadow", true)
		holder.set_meta("model", p[0])
		inst.scale = Vector3.ONE * s
		var ctr := bb.get_center()
		inst.position = Vector3(-ctr.x * s, -bb.position.y * s, -ctr.z * s)
		_add(holder, inst, "Model")
		_n_buildings += 1
		var top := holder.transform * Vector3(0, float(spec.height) + 0.4, 0)
		if float(spec.height) > 100.0:
			beacons.append(top)
		i += 1


func _aabb_of(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var has := false
	var me := xf * ((n as Node3D).transform if n is Node3D else Transform3D.IDENTITY)
	if n is VisualInstance3D:
		out = me * (n as VisualInstance3D).get_aabb()
		has = true
	for c in n.get_children():
		var b := _aabb_of(c, me)
		if b.size == Vector3.ZERO:
			continue
		out = b if not has else out.merge(b)
		has = true
	return out


# ---------------------------------------------------------------- 行道树、路灯

## 沿一条线每隔 step 取点（避开 skip 区间）
func _line_points(line: Dictionary, step: float, y: float) -> Array:
	var out := []
	var t := float(line.from)
	while t <= float(line.to):
		var ok := true
		for s in line.get("skip", []):
			if t > float(s[0]) and t < float(s[1]):
				ok = false
				break
		if ok:
			out.append(Vector3(t, y, float(line.at)) if line.axis == "x" else Vector3(float(line.at), y, t))
		t += step
	return out


func _trees(parent: Node3D) -> void:
	var cfg: Dictionary = _cfg.trees
	var wh := float(_cfg.walk_h)
	var meshes := [_mesh_of(MOD_DIR + "street_tree_a.gltf"), _mesh_of(MOD_DIR + "street_tree_b.gltf")]
	var cells := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var pts: Array = []
	for line in cfg.lines:
		pts += _line_points(line, float(cfg.step), wh)
	var park: Dictionary = _cfg.get("park", {})
	for t in park.get("trees", []):
		pts.append(Vector3(t[0], wh - 0.02, t[1]))
	for p in pts:
		var v := rng.randi_range(0, 1)
		var key := [v, _cell_key(p)]
		if not cells.has(key):
			cells[key] = []
		var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.88, 1.12))
		cells[key].append(Transform3D(basis, p))
		_count("trees", 1)
	for key in cells:
		var mmi := _multimesh(parent, "Trees_%s_%d_%d" % ["ab"[key[0]], key[1].x, key[1].y], meshes[key[0]], cells[key])
		mmi.visibility_range_end = PROP_RANGE
		if not _near_campus(key[1]):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _lamps(parent: Node3D, night: Node3D) -> void:
	var cfg: Dictionary = _cfg.lamps
	var wh := float(_cfg.walk_h)
	var lb: Array = cfg.light_box
	var light_rect := Rect2(lb[0], lb[1], lb[2] - lb[0], lb[3] - lb[1])
	var lm: Dictionary = _meta.street_lamp
	var head := Vector3(lm.head[0], lm.head[1], lm.head[2])
	var head_size := Vector2(lm.head_size[0], lm.head_size[1])
	var mesh := _mesh_of(MOD_DIR + "street_lamp.gltf")
	var cells := {}
	var glow_cells := {}
	var lights := _group(night, "StreetLights")
	var glow_root := _group(night, "LampGlow")
	var quad := QuadMesh.new()
	for line in cfg.lines:
		var arm := float(line.arm)
		# 灯臂朝向（模型里朝 +x）→ 世界方向
		var dir := Vector3(0, 0, arm) if line.axis == "x" else Vector3(arm, 0, 0)
		var yaw := atan2(-dir.z, dir.x)
		var basis := Basis(Vector3.UP, yaw)
		for p in _line_points(line, float(cfg.step), wh):
			var key := _cell_key(p)
			if not cells.has(key):
				cells[key] = []
				glow_cells[key] = [[], []]
			cells[key].append(Transform3D(basis, p))
			var hp: Vector3 = p + basis * head
			var gb := basis * Basis(Vector3.RIGHT, deg_to_rad(90)) * Basis.from_scale(Vector3(head_size.x, head_size.y, 1))
			glow_cells[key][0].append(Transform3D(gb, hp + Vector3.DOWN * 0.03))
			glow_cells[key][1].append(Color(1.0, 0.86, 0.62) * 1.8)
			_count("lamps", 1)
			if light_rect.has_point(Vector2(p.x, p.z)):
				var sl := SpotLight3D.new()
				sl.position = hp + Vector3.DOWN * 0.1
				sl.rotation_degrees = Vector3(-90, 0, 0)
				sl.light_color = Color(1.0, 0.8, 0.55)
				sl.light_energy = 4.0
				sl.spot_range = 17.0
				sl.spot_angle = 62.0
				sl.spot_attenuation = 0.9
				sl.spot_angle_attenuation = 1.6
				sl.shadow_enabled = false
				sl.light_volumetric_fog_energy = 0.5
				sl.distance_fade_enabled = true
				sl.distance_fade_begin = 140.0
				sl.distance_fade_length = 30.0
				_add(lights, sl, "Light")
				_count("lights", 1)
	for key in cells:
		var mmi := _multimesh(parent, "Lamps_%d_%d" % [key.x, key.y], mesh, cells[key])
		mmi.visibility_range_end = PROP_RANGE
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var g := _multimesh(glow_root, "Glow_%d_%d" % [key.x, key.y], quad, glow_cells[key][0], glow_cells[key][1], _glow_mat)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- 夜里

func _night_windows(night: Node3D) -> void:
	var quad := QuadMesh.new()
	for pair in [["Windows", _win_cells], ["ShopFronts", _shop_cells]]:
		var root := _group(night, pair[0])
		var cells: Dictionary = pair[1]
		for key in cells:
			var mmi := _multimesh(root, "W_%d_%d" % [key.x, key.y], quad, cells[key][0], cells[key][1], _glow_mat)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _night_beacons(night: Node3D, pts: Array) -> void:
	if pts.is_empty():
		return
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	sphere.radial_segments = 8
	sphere.rings = 4
	var xfs := []
	var cols := []
	for p in pts:
		xfs.append(Transform3D(Basis(), p))
		cols.append(Color(1.0, 0.12, 0.08) * 2.0)
	var mmi := _multimesh(night, "Beacons", sphere, xfs, cols, _glow_mat)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- 挡墙

func _barriers() -> void:
	var body := StaticBody3D.new()
	_add(_scene, body, "Barriers")
	var i := 0
	for b in _cfg.get("barriers", []):
		var r: Array = b.box
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(float(r[2]) - float(r[0]), 4.5, float(r[3]) - float(r[1]))
		cs.shape = shape
		cs.position = Vector3((float(r[0]) + float(r[2])) / 2.0, 1.75, (float(r[1]) + float(r[3])) / 2.0)
		_add(body, cs, "Wall%d" % i)
		i += 1
