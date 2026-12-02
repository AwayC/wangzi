class_name LimbFollowModifier
extends SkeletonModifier3D
## 让挂在 Root 下的手 / 脚骨骼跟随前臂 / 小腿（原工程靠 IK 驱动，Godot 里没有那套 IK）。
## 动画对手 / 脚骨骼的旋转仍然生效，当作手腕 / 脚踝的弯曲叠加上去。
## 跟随关系见 follow（学生默认 StudentRig.LIMB_FOLLOW）。

## 被驱动骨骼 → 跟随的骨骼（实际骨骼名；不同骨架见 CharacterRig.limb_follow）
var follow: Dictionary = StudentRig.LIMB_FOLLOW

var _links: Array = []  # [bone, follow, rest_offset: Transform3D, rest_basis_inv: Basis]


func _ready() -> void:
	_cache()


func _cache() -> void:
	_links.clear()
	var sk := get_skeleton()
	if sk == null:
		return
	for bone_name in follow:
		var b := sk.find_bone(bone_name)
		var f := sk.find_bone(follow[bone_name])
		if b < 0 or f < 0:
			continue
		var offset := sk.get_bone_global_rest(f).affine_inverse() * sk.get_bone_global_rest(b)
		_links.append([b, f, offset, sk.get_bone_rest(b).basis.inverse()])


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _links.is_empty():
		_cache()
	for link in _links:
		var b: int = link[0]
		var bend: Basis = link[3] * Basis(sk.get_bone_pose_rotation(b))
		var g: Transform3D = sk.get_bone_global_pose(link[1]) * link[2] * Transform3D(bend, Vector3.ZERO)
		sk.set_bone_global_pose(b, g)
