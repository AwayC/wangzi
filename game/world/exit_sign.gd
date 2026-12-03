@tool
class_name ExitSign
extends Node3D
## "安全出口"指示牌（场景 assets/props/signs/exit_sign.tscn）：白色灯箱 Shell + 绿底发光面板 Face + 夜里才亮的绿光 Light，
## 都是场景里真实保存的节点（贴图由 tools/make_exit_sign_texture.py 画）。
##
## 摆放：在编辑器里打开 demo 关卡 scenes/levels/demo/demo_level.tscn，出口牌都在 ExitSigns 节点下面，直接拖动、复制（Ctrl+D）、删除；
## 新加一块就把 exit_sign.tscn 拖到 ExitSigns 下面。面板正面朝本地 +Z（背面贴墙）。
## 检查器里 arrow 切箭头方向（不带箭头 / 朝左 / 朝右），low 勾上表示贴在下面墙角的低位指示牌（夜里灯照它前面的地）。
## CampusLighting 加载关卡时收集所有 ExitSign，夜里打开它们的灯。

enum Arrow { NONE, LEFT, RIGHT }

## 灯箱外形（宽、高、厚），场景里 Shell / Face 的尺寸按这个做；正面面板每边小 6 mm，宽高比和贴图一致（414:177）
const SIZE := Vector3(0.349, 0.156, 0.035)
const REACH := 1.6
## 游戏里所有出口牌都在这个组里（CampusLighting 收集）
const GROUP := &"exit_signs"

@export var arrow := Arrow.NONE:
	set(v):
		arrow = v
		_refresh()
## 贴在下面墙角的低位指示牌（灯照在它前面的地上；门楣上的灯往下挪，免得只照亮天花板）
@export var low := false:
	set(v):
		low = v
		_refresh()
@export_group("面板材质")
@export var none_material: Material:
	set(v):
		none_material = v
		_refresh()
@export var left_material: Material:
	set(v):
		left_material = v
		_refresh()
@export var right_material: Material:
	set(v):
		right_material = v
		_refresh()


func _ready() -> void:
	_refresh()
	if Engine.is_editor_hint():
		return
	add_to_group(CampusLighting.LIGHT_GROUP)
	add_to_group(GROUP)


func face_material() -> Material:
	match arrow:
		Arrow.LEFT:
			return left_material
		Arrow.RIGHT:
			return right_material
	return none_material


func _refresh() -> void:
	if not is_node_ready():
		return
	var face := get_node_or_null(^"Face") as MeshInstance3D
	if face != null:
		face.material_override = face_material()
	var light := get_node_or_null(^"Light") as OmniLight3D
	if light != null:
		light.light_energy = 0.06 if low else 0.2
		light.omni_range = 1.1 if low else REACH
		light.light_volumetric_fog_energy = 0.15 if low else 0.6
		light.position = Vector3(0, 0.0, 0.3) if low else Vector3(0, -0.5, 0.3)


func brightness_at(pos: Vector3) -> float:
	var ref := global_position + global_basis.z * 0.4 + Vector3.UP * 0.5 if low else global_position + global_basis.z * 0.3 + Vector3.DOWN * 1.6
	var d := pos.distance_to(ref)
	return 0.3 * clampf(1.0 - d / REACH, 0.0, 1.0)
