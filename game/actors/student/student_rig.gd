class_name StudentRig
extends RefCounted
## 学生骨架的共用常量与换算（运行时 StudentModel 和动画生成工具 tools/build_student_anims.gd 共用）。
##
## 模型来自素材库 library/models/unit/player/model_student.glb（Unity 导出，63 根骨骼，本身不带动画）：
##   - 4 套身体 Body1~4（脸、鞋不同，和 Hand1~4 一一对应）、4 套衣服 Cloth1~4、4 款头发 Hair1~4，按 StudentLook 组合显示。
##   - 头发是"无权重的蒙皮网格"，Godot 导入后丢了节点变换，会掉到脖子后面：这里改成挂到 head 骨骼上（见 fix_hair）。
##   - 手（shouzhang2.*）和脚（foot.* / ik.*）挂在 Root 下，原工程靠 IK 驱动；这里由 LimbFollowModifier 让它们跟随前臂 / 小腿。
##   - 眼皮 yanpi1 / yanpi2 在静止姿势下是闭着的，由 FaceModifier 打开并眨眼。
##
## "模型空间"：StudentModel 节点的本地空间，单位米（未乘 model_scale），+Y 向上、角色面朝 -Z、角色左手在 -X。
## 动画生成工具用模型空间描述姿势，再用这里的换算转成骨骼本地旋转。

const MODEL_ADDRESS := "library/models/unit/player/model_student"
const ANIM_LIBRARY_ADDRESS := "characters/student/student_anims"
const ANIM_LIBRARY_PATH := "res://assets/characters/student/student_anims.tres"

## glb 里 Skeleton3D 相对实例根的路径
const SKELETON_PATH := "Model_Student/role00/Role00/Skeleton3D"
const PARTS := ["Body", "Hand", "Cloth", "Hair"]
const VARIANTS := 4

## 头发网格在 glTF 里的节点旋转（相对 role00，缩放 100）。Hair1/2 和 Hair3/4 的网格朝向不同。
const HAIR_ROTATION := {
	"Hair1": Quaternion(0.0, -0.7071067811865475, -0.7071067811865475, 0.0),
	"Hair2": Quaternion(0.0, -0.7071067811865475, -0.7071067811865475, 0.0),
	"Hair3": Quaternion(0.0, -1.0, 8.146034247147299e-08, 0.0),
	"Hair4": Quaternion(0.0, -1.0, 8.146034247147299e-08, 0.0),
}
const HAIR_SCALE := 100.0

## 手 / 脚跟随哪根骨骼：被驱动骨骼 → 跟随的父骨骼
const LIMB_FOLLOW := {
	&"shouzhang2.L": &"forearm.L",
	&"shouzhang2.R": &"forearm.R",
	&"armIK.L": &"forearm.L",
	&"armIK.R": &"forearm.R",
	&"foot.L": &"shin.L",
	&"foot.R": &"shin.R",
	&"ik.L": &"shin.L",
	&"ik.R": &"shin.R",
}

## glb 实例根到模型空间：转 180°，让角色面朝 -Z（Godot 的前方）
const ROOT_FLIP := Basis(Vector3.UP, PI)


static func skeleton_of(rig: Node) -> Skeleton3D:
	return rig.get_node_or_null(SKELETON_PATH) as Skeleton3D


## 骨架空间 → 模型空间的变换（含 glb 里 80 倍缩放和 Z 轴向上的换算）
static func skeleton_to_model(rig: Node3D) -> Transform3D:
	var sk := skeleton_of(rig)
	var xf := Transform3D.IDENTITY
	var n: Node = sk
	while n != rig:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return Transform3D(ROOT_FLIP, Vector3.ZERO) * xf


## 按外观显示对应网格，并修好头发
static func apply_look(rig: Node3D, look: StudentLook) -> void:
	var sk := skeleton_of(rig)
	fix_hair(rig)
	var want := {
		"Body": look.body, "Hand": look.body, "Cloth": look.cloth, "Hair": look.hair,
	}
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var nm: String = mi.name
		for part in PARTS:
			if nm.begins_with(part) and nm.length() == part.length() + 1:
				mi.visible = int(nm.substr(part.length())) == want[part]
	if sk != null:
		sk.reset_bone_poses()


## 头发改挂到 head 骨骼上（重复调用无副作用）
static func fix_hair(rig: Node3D) -> void:
	var sk := skeleton_of(rig)
	if sk == null or sk.has_node("HairAttach"):
		return
	var head := sk.find_bone("head")
	var attach := BoneAttachment3D.new()
	attach.name = "HairAttach"
	attach.bone_name = "head"
	sk.add_child(attach)
	# 头发在 glTF 里挂在 role00 下（Role00 的父节点）；换算到 head 骨骼的本地空间
	var role_xf := (sk.get_parent() as Node3D).transform  # Role00：80 倍缩放 + Z 轴向上
	var to_head := (role_xf * sk.get_bone_global_rest(head)).affine_inverse()
	for nm in HAIR_ROTATION:
		var mi := sk.get_node_or_null(nm) as MeshInstance3D
		if mi == null:
			continue
		var node_xf := Transform3D(Basis(HAIR_ROTATION[nm]).scaled(Vector3.ONE * HAIR_SCALE), Vector3.ZERO)
		mi.skin = null
		mi.skeleton = NodePath()
		sk.remove_child(mi)
		attach.add_child(mi)
		mi.transform = to_head * node_xf
