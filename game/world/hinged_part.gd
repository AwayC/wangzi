class_name HingedPart
extends Toggleable
## 模型里自带、绕合页转动的部件（目前是素材库厕所隔间的门），房主权威（见 Toggleable）。
##
## 关卡加载时 build_all 按 KNOWN 表找出这些部件（按节点名和父节点名认），各生成一个控制节点（关卡的 HingedParts 下，两端路径一致）：
## 部件本身加随它转动的碰撞（准星打到它也能交互），关着时所在的位置（门洞）再放一个不动的感应区，
## 准星对准门扇或门洞都能开关：人在隔间里对着门洞关，出来后门开着挡在门洞前，对着门扇关。默认关着。
## 隔间门向外开（向里开的话人站进隔间就在门扫过的范围里，关不上），只开到刚够人进出的角度 48°：
## 门宽约 1 m 而卫生间走道只有 0.72~0.76 m，开到 48° 门外端刚好停在走道里不顶到对面墙；人从门外端一侧斜着进，
## 门外端到门框的距离约 0.8 m（玩家身宽 0.56 m）。素材模型里摆的是开到 90°。门开着会占住走道，用完要关上。

const SWING_TIME := 0.3

## 已知的合页部件：[节点名, 父节点名, 关着时的 rotation.y（度）, 开着时的 rotation.y（度）, 提示用的名字]
const KNOWN := [
	["pCylinder2", "GeJianxiugai", 0.0, 48.0, "隔间门"],
]

var target: Node3D
var closed_yaw := 0.0
var open_yaw := 0.0
var label := "门"

var _tween: Tween


func interact_prompt(_player: Node) -> String:
	return ("关" if is_open else "开") + label


func _apply_state(open: bool, animate: bool) -> void:
	if target == null:
		return
	var to := open_yaw if open else closed_yaw
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animate:
		target.rotation.y = to
		return
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(target, "rotation:y", to, SWING_TIME)


func highlight_xray() -> bool:
	return true


## 描边描部件本身（如隔间门扇）
func highlight_target() -> Node:
	return target


func setup(t: Node3D, spec: Array) -> void:
	target = t
	closed_yaw = deg_to_rad(spec[2])
	open_yaw = deg_to_rad(spec[3])
	label = spec[4]
	var box := (t as MeshInstance3D).get_aabb() if t is MeshInstance3D else AABB(Vector3(-0.05, -0.5, -0.5), Vector3(0.1, 1, 1))
	var center := box.position + box.size / 2.0
	# 随部件转动的碰撞（关着时挡人）
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false  # 跟着父节点转，见 Door
	body.set_meta("interact_target", self)  # 准星打到门扇本身也算对准（门开着时门扇挡在门洞前面）
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(box.size.x, 0.04), box.size.y, box.size.z)
	cs.shape = shape
	cs.position = center
	body.add_child(cs)
	t.add_child(body)
	# 感应区：放在关着时的位置（门洞），不跟着转；比门厚一些，从隔间里外都能对准
	target.rotation.y = closed_yaw
	var area := Area3D.new()
	area.monitoring = false
	area.set_meta("interact_target", self)
	var acs := CollisionShape3D.new()
	var ashape := BoxShape3D.new()
	var sc := t.transform.basis.get_scale()
	ashape.size = Vector3(maxf(box.size.x, 0.04) * sc.x + 0.3, box.size.y * sc.y, box.size.z * sc.z)
	acs.shape = ashape
	acs.position = t.transform * center
	acs.basis = t.transform.basis.orthonormalized()
	area.add_child(acs)
	t.get_parent().add_child(area)
	set_initial(false)
	add_to_group("interactable", true)


static func build_all(parent: Node3D) -> Array[HingedPart]:
	var found: Array = []
	for spec in KNOWN:
		for n in parent.find_children(spec[0], "Node3D", true, false):
			if n.get_parent() != null and n.get_parent().name == spec[1]:
				found.append([n, spec])
	found.sort_custom(func(a, b): return String(parent.get_path_to(a[0])) < String(parent.get_path_to(b[0])))
	var root := Node3D.new()
	root.name = "HingedParts"
	parent.add_child(root)
	var out: Array[HingedPart] = []
	for i in found.size():
		var h := HingedPart.new()
		h.name = "Hinged%03d" % i
		root.add_child(h)
		h.setup(found[i][0], found[i][1])
		out.append(h)
	Log.info("HingedPart", "生成合页部件 %d 个" % out.size())
	return out
