class_name HeadLookModifier
extends SkeletonModifier3D
## 转头：在动画姿势上把脖子和头转向视线方向（坐着身体不能转时，靠转头看两边；站着时抬头、低头）。
## yaw / pitch 是相对于身体朝向的视线角度（弧度，模型本地空间：yaw 绕 +Y，正值往左；pitch 绕 +X，正值抬头），
## 由 StudentModel.look_yaw / look_pitch 设置。超出限位的部分截掉；脖子分一部分，其余给头。

## 左右转头的最大角度（度）
@export var max_yaw_deg := 75.0
## 抬头 / 低头的最大角度（度）
@export var max_pitch_deg := 40.0
## 脖子分担的比例（其余由头骨骼转）
@export var neck_share := 0.4
## 转头跟随速度（越大越快）
@export var follow_speed := 14.0

var yaw := 0.0
var pitch := 0.0

var _neck := -1
var _head := -1
var _cur := Vector2.ZERO  # 平滑后的 (yaw, pitch)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _head < 0:
		_neck = sk.find_bone("neck")
		_head = sk.find_bone("head")
		if _head < 0:
			return
	var want := Vector2(clampf(yaw, -deg_to_rad(max_yaw_deg), deg_to_rad(max_yaw_deg)),
		clampf(pitch, -deg_to_rad(max_pitch_deg), deg_to_rad(max_pitch_deg)))
	_cur = _cur.lerp(want, clampf(follow_speed * delta, 0.0, 1.0))
	if _cur.length_squared() < 1e-6:
		return
	# 模型本地空间 → 骨架空间的旋转（骨架挂在翻转、缩放过的 Rig 下）
	var model := sk.get_parent()
	while model != null and not (model is StudentModel):
		model = model.get_parent()
	if model == null:
		return
	var to_sk := ((model as Node3D).global_basis.inverse() * sk.global_basis).orthonormalized()
	# 先读出动画姿势（改了脖子以后再读头，引擎可能已经把脖子的旋转算进去）
	var hg := sk.get_bone_global_pose(_head)
	var head_new := Transform3D(_rot(to_sk, _cur) * hg.basis, hg.origin)
	if _neck >= 0 and sk.get_bone_parent(_head) == _neck:
		var ng := sk.get_bone_global_pose(_neck)
		var neck_new := Transform3D(_rot(to_sk, _cur * neck_share) * ng.basis, ng.origin)
		head_new.origin = neck_new * sk.get_bone_pose(_head).origin
		_set_rotation(sk, _neck, neck_new, _parent_global(sk, _neck))
		_set_rotation(sk, _head, head_new, neck_new)
	else:
		_set_rotation(sk, _head, head_new, _parent_global(sk, _head))


## 视线角度 (yaw, pitch) 在骨架空间里的旋转
static func _rot(to_sk: Basis, a: Vector2) -> Basis:
	var r_model := Basis.from_euler(Vector3(a.y, a.x, 0.0))
	return (to_sk.inverse() * r_model * to_sk).orthonormalized()


static func _parent_global(sk: Skeleton3D, bone: int) -> Transform3D:
	var parent := sk.get_bone_parent(bone)
	return Transform3D() if parent < 0 else sk.get_bone_global_pose(parent)


## 让骨骼的全局旋转变成 g（父骨骼全局姿势为 parent_global），位置不动
static func _set_rotation(sk: Skeleton3D, bone: int, g: Transform3D, parent_global: Transform3D) -> void:
	var local := parent_global.affine_inverse() * g
	sk.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
