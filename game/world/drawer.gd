class_name Drawer
extends Toggleable
## 可拉开的抽屉（办公桌三个、讲台背面一个……），房主权威（见 Toggleable）。
##
## 家具模型里名字带 "_drawer" 的子物体就是抽屉（Blender 里做成独立子物体，枢轴在面板中心，
## 朝 Blender -Y、也就是 Godot 本地 +Z 拉出，见 tools/blender/build_classroom_kit.py）。
## 关卡加载时 build_all 找出全部抽屉，各生成一个 Drawer 控制节点（放在关卡的 Drawers 下，两端路径一致）；
## 抽屉面板前面挂一个感应区，准星对准它就能交互（感应区通过 meta "interact_target" 指回 Drawer）。
## 以后课桌翻找（IA-01）可以在 opened_changed 里放 / 取东西。

const SLIDE_TIME := 0.25
const MARKER := "_drawer"

## 被移动的抽屉节点
var target: Node3D
var closed_pos := Vector3.ZERO
## 拉开时相对关着的位移（父节点本地空间）
var pull := Vector3.ZERO

var _tween: Tween


func interact_prompt(_player: Node) -> String:
	return "关上抽屉" if is_open else "拉开抽屉"


func _apply_state(open: bool, animate: bool) -> void:
	if target == null:
		return
	var to := closed_pos + (pull if open else Vector3.ZERO)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animate:
		target.position = to
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(target, "position", to, SLIDE_TIME)


## 描边描抽屉面板
func highlight_target() -> Node:
	return target


func setup(t: MeshInstance3D) -> void:
	target = t
	closed_pos = t.position
	var box := t.get_aabb()
	# 拉出抽屉深度减 15 cm（留一截在柜里），最多 42 cm
	pull = Vector3(0, 0, clampf(box.size.z - 0.15, 0.12, 0.42))
	var area := Area3D.new()
	area.name = "DrawerHandle"
	area.monitoring = false
	area.set_meta("interact_target", self)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(box.size.x, box.size.y, 0.08)
	cs.shape = shape
	cs.position = Vector3(box.position.x + box.size.x / 2.0, box.position.y + box.size.y / 2.0, box.end.z + 0.01)
	area.add_child(cs)
	t.add_child(area)
	set_initial(false)
	add_to_group("interactable", true)


## 找出 parent 下全部抽屉并生成控制节点
static func build_all(parent: Node3D) -> Array[Drawer]:
	var found: Array = parent.find_children("*" + MARKER + "*", "MeshInstance3D", true, false)
	found.sort_custom(func(a, b): return String(parent.get_path_to(a)) < String(parent.get_path_to(b)))
	var root := Node3D.new()
	root.name = "Drawers"
	parent.add_child(root)
	var out: Array[Drawer] = []
	for i in found.size():
		var d := Drawer.new()
		d.name = "Drawer%04d" % i
		root.add_child(d)
		d.setup(found[i] as MeshInstance3D)
		out.append(d)
	Log.info("Drawer", "生成抽屉 %d 个" % out.size())
	return out
