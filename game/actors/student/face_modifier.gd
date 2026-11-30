class_name FaceModifier
extends SkeletonModifier3D
## 眼皮：模型静止姿势下眼睛是闭着的，这里把眼皮打开，并随机眨眼。
## eyes_closed = true 时闭眼（睡着演出用）。

## 上眼皮（yanpi1）睁眼时绕本地 X 轴转的角度（度）
@export var upper_open_deg := 55.0
## 下眼皮（yanpi2）睁眼时绕本地 X 轴转的角度（度）
@export var lower_open_deg := -12.0
## 眨眼间隔（秒）范围
@export var blink_interval := Vector2(2.0, 5.0)
## 一次眨眼的时长（秒）
@export var blink_time := 0.16
@export var eyes_closed := false

var _bones: Array = []  # [index, rest_rotation: Quaternion, open_deg]
var _timer := 0.0
var _blink := -1.0  # 眨眼进度 0~1，< 0 表示没在眨
var _open := 1.0


func _ready() -> void:
	_timer = randf_range(blink_interval.x, blink_interval.y)


func _cache() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for side in ["L", "R"]:
		for pair in [["yanpi1.", upper_open_deg], ["yanpi2.", lower_open_deg]]:
			var b := sk.find_bone(pair[0] + side)
			if b >= 0:
				_bones.append([b, sk.get_bone_rest(b).basis.get_rotation_quaternion(), pair[1]])


## 当前睁眼程度 0（闭）~ 1（睁）
func openness() -> float:
	return _open


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		_cache()
	_timer -= delta
	if _timer <= 0.0 and _blink < 0.0:
		_blink = 0.0
		_timer = randf_range(blink_interval.x, blink_interval.y)
	var target := 0.0 if eyes_closed else 1.0
	if _blink >= 0.0:
		_blink += delta / blink_time
		target *= absf(_blink * 2.0 - 1.0) if _blink < 1.0 else 1.0
		if _blink >= 1.0:
			_blink = -1.0
	_open = move_toward(_open, target, delta * 14.0) if _blink < 0.0 else target
	for b in _bones:
		var rot: Quaternion = b[1] * Quaternion(Vector3.RIGHT, deg_to_rad(b[2]) * _open)
		sk.set_bone_pose_rotation(b[0], rot)
