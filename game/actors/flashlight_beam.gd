class_name FlashlightBeam
extends SpotLight3D
## 保安手电的光束：位置跟着手里的灯头，方向按身体朝前、往下压 PITCH 度（人拿手电照的是自己要走的路，
## 不跟着手腕、摆臂晃，光柱才稳；手电模型本身还是跟着手）。top_level，不受骨架缩放影响，照射距离就是米。
## 夜里才开（CampusLighting.NIGHT_GROUP）。

const PITCH := 14.0

## 灯头（手电模型上的镜片）
var lens: Node3D
## 朝向参考（StudentModel，面朝 -Z）
var body: Node3D


func _ready() -> void:
	top_level = true


func _process(_delta: float) -> void:
	if not visible or lens == null or body == null:
		return
	var fwd := -body.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	var dir := fwd.rotated(fwd.cross(Vector3.UP).normalized(), -deg_to_rad(PITCH))
	global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), lens.global_position)
