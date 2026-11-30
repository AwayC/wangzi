@tool
class_name LevelArea
extends Node3D
## 关卡分区场景的根节点（scenes/levels/demo/areas/<id>.tscn）。每个分区由一个人负责编辑，互不冲突。
##
## 约定：
##   - 根节点留在原点，内容直接用校园世界坐标摆放（和 campus.tscn 对齐）。
##   - 子分组：Furniture（家具摆设）、Interactables（可交互物）、Markers（出生点、AI 点位等）、Lights（灯）。
##   - 单独打开这个场景编辑时，会自动把校园底图显示出来做参照（不保存进文件，见 preview_campus）。
## 分区清单与负责人见 data/map/level_areas.json。

const CAMPUS_PATH := "res://scenes/levels/campus.tscn"

## 分区 id（和文件名、level_areas.json 一致）
@export var area_id := ""
## 显示名
@export var label := ""
## 单独编辑本场景时显示校园底图做参照
@export var preview_campus := true:
	set(v):
		preview_campus = v
		if is_inside_tree():
			_update_preview()

var _preview: Node = null


func _ready() -> void:
	_update_preview()


func _update_preview() -> void:
	if not Engine.is_editor_hint():
		return
	var editing_alone := get_tree().edited_scene_root == self
	if preview_campus and editing_alone and _preview == null:
		var ps := load(CAMPUS_PATH) as PackedScene
		if ps != null:
			_preview = ps.instantiate()
			_preview.name = "_CampusPreview"
			add_child(_preview, false, Node.INTERNAL_MODE_FRONT)  # 不设 owner：不会存进分区场景
	elif (not preview_campus or not editing_alone) and _preview != null:
		_preview.queue_free()
		_preview = null


## 本分区里的出生点
func spawn_points() -> Array[SpawnPoint]:
	var out: Array[SpawnPoint] = []
	for n in find_children("*", "SpawnPoint", true, false):
		out.append(n as SpawnPoint)
	return out
