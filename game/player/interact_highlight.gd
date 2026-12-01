class_name InteractHighlight
extends Node
## 准星对准的可交互物描边（只在本机显示）。
##
## 做法（模板缓冲描边 + 平滑法线外壳，Godot 4.5+ 常用写法）：
## 1. 原网格挂 material_overlay：全透明，只把物体看得见的像素写进模板缓冲（值 1）。
## 2. 原网格下加一个子网格，用"平滑法线副本"（同一位置的顶点法线取平均，按 Mesh 缓存）和 interact_outline.gdshader：
##    顶点在屏幕空间沿法线往外推固定像素，只画模板里没有物体的地方，就是轮廓外一圈描边。
##    和主画面同一遍渲染，镜头动时不会错位闪烁；宽度按像素算，远近一样粗；平滑法线让方盒子转角不断线。
## 嵌在框里的东西（门扇、隔间门）外壳会被门框挡住，这类可交互物实现 highlight_xray() 返回 true，
## 模板写整个剪影、外壳不做深度测试；其他的照常做深度测试，免得透过桌面描出抽屉箱体。
## 描哪些网格：可交互物实现 highlight_target() -> Node 时描它返回的节点（抽屉描抽屉，座位描椅子），
## 否则描可交互物自己；都取节点本身和它下面全部可见的 MeshInstance3D。

const COLOR_READY := Color(1.0, 0.86, 0.3)
const COLOR_BLOCKED := Color(0.85, 0.87, 0.9)
## 描边宽度（1080p 下的像素）
const WIDTH := 4.0
const STENCIL_REF := 1
const SHELL_NAME := &"_OutlineShell"

const OUTLINE_SHADER := preload("res://game/player/interact_outline.gdshader")
const OUTLINE_XRAY_SHADER := preload("res://game/player/interact_outline_xray.gdshader")

var _target: Node = null
var _available := true
var _xray := false
var _pairs: Array = []  # [原网格, 外壳网格]

static var _smooth_cache := {}  # Mesh 实例 id → 平滑法线副本
static var _mats := {}


func _init() -> void:
	name = "InteractHighlight"


func _exit_tree() -> void:
	clear()


## 换描边对象；target 为 null 时清掉。available = false 时用灰色（锁着、有人坐等）
func set_target(target: Node, available := true) -> void:
	if target == _target and available == _available:
		return
	if target != _target:
		clear()
	_target = target
	_available = available
	if target == null:
		return
	if not _pairs.is_empty():  # 只换颜色
		for p in _pairs:
			if is_instance_valid(p[1]):
				(p[1] as MeshInstance3D).material_override = _shell_material(available, _xray)
		return
	var root: Node = target.call(&"highlight_target") if target.has_method(&"highlight_target") else target
	if root == null:
		return
	_xray = target.has_method(&"highlight_xray") and bool(target.call(&"highlight_xray"))
	var list: Array = [root] + root.find_children("*", "MeshInstance3D", true, false)
	for n in list:
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or mi.name == SHELL_NAME or not mi.is_visible_in_tree() or mi.material_overlay != null:
			continue
		var shell := MeshInstance3D.new()
		shell.name = SHELL_NAME
		shell.mesh = smooth_mesh(mi.mesh)
		shell.material_override = _shell_material(available, _xray)
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.layers = mi.layers
		shell.extra_cull_margin = 0.5
		mi.add_child(shell)
		mi.material_overlay = _stencil_material(_xray)
		_pairs.append([mi, shell])


func clear() -> void:
	for p in _pairs:
		if is_instance_valid(p[0]):
			(p[0] as MeshInstance3D).material_overlay = null
		if is_instance_valid(p[1]):
			p[1].queue_free()
	_pairs.clear()
	_target = null


func target() -> Node:
	return _target


## 当前描边的网格（测试用）
func outlined_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for p in _pairs:
		out.append(p[0])
	return out


func color() -> Color:
	return COLOR_READY if _available else COLOR_BLOCKED


## 平滑法线副本：顶点、索引不变，同一位置（1 mm 内）的顶点法线取平均。按 Mesh 缓存
static func smooth_mesh(src: Mesh) -> ArrayMesh:
	var key := src.get_instance_id()
	if _smooth_cache.has(key):
		return _smooth_cache[key]
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arrays := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if normals.size() != verts.size():
			continue
		var sums := {}
		for i in verts.size():
			var k := Vector3i((verts[i] * 1000.0).round())
			sums[k] = sums.get(k, Vector3.ZERO) + normals[i]
		var smooth := PackedVector3Array()
		smooth.resize(verts.size())
		for i in verts.size():
			var s: Vector3 = sums[Vector3i((verts[i] * 1000.0).round())]
			smooth[i] = s.normalized() if s.length_squared() > 1e-8 else normals[i]
		var slim := []
		slim.resize(Mesh.ARRAY_MAX)
		slim[Mesh.ARRAY_VERTEX] = verts
		slim[Mesh.ARRAY_NORMAL] = smooth
		slim[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(src.surface_get_primitive_type(si) if src is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES, slim)
	_smooth_cache[key] = out
	return out


## 写模板：全透明。xray 时不做深度测试（整个剪影都写，门框后面的门扇边缘也算物体）
static func _stencil_material(xray: bool) -> StandardMaterial3D:
	var key := ["stencil", xray]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0)
	m.no_depth_test = xray
	m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	m.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
	m.stencil_reference = STENCIL_REF
	_mats[key] = m
	return m


static func _shell_material(available: bool, xray: bool) -> ShaderMaterial:
	var key := ["shell", available, xray]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = OUTLINE_XRAY_SHADER if xray else OUTLINE_SHADER
	m.set_shader_parameter(&"color", COLOR_READY if available else COLOR_BLOCKED)
	m.set_shader_parameter(&"width", WIDTH)
	m.render_priority = 1  # 在写模板的那层（透明队列，优先级 0）之后画
	_mats[key] = m
	return m
