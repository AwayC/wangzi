@tool
class_name Surroundings
extends Node3D
## 校园围墙外的外景（马路、沿街商铺、居民楼、远处高楼、路灯、行道树）。
## 场景 scenes/levels/surroundings.tscn 由 tools/build_surroundings.gd 按 data/map/campus_surroundings.json 生成，demo 关卡实例化它；
## 模型由 tools/blender/build_surroundings.py 建（远处天际线另用素材库 assets/library/models/content/building/ 的低多边形城市楼）。
##
## 外景全在围墙外、玩家去不了：不建碰撞，只有校门外沥青路外沿的挡墙（Barriers）。
## 性能：楼房按原样实例化（导入时自动生成 LOD），只有第一排沿街楼投影（其余的节点带 meta no_shadow，这里关掉投影）；
## 行道树、路灯、夜里的亮窗按 64 m 一格拆成 MultiMesh（好做视锥剔除），远处的格子不投影、超出 visibility_range 不画。
## MultiMesh 的实例数据存在节点 meta "buffer" 里（生成工具在 --headless 下存不住缓冲区），加载时填进去；
## 脚本是 @tool，编辑器里打开也能看到树和路灯。
##
## 夜里：加进 CampusLighting.NIGHT_GROUP，CampusLighting 切时段时调 set_night(on)，显示 Night 节点（零星亮着的窗户、
## 24 小时小店的门面、路灯灯罩发光面、校园附近路灯的聚光灯、高楼屋顶的航空障碍灯，障碍灯慢闪）。

const BEACON_PERIOD := 1.6

var night_root: Node3D
var _beacons: Node3D
var _t := 0.0


func _ready() -> void:
	_fill_multimeshes()
	if Engine.is_editor_hint():
		set_process(false)
		return
	add_to_group(CampusLighting.NIGHT_GROUP)
	night_root = get_node_or_null(^"Night") as Node3D
	_beacons = get_node_or_null(^"Night/Beacons") as Node3D
	for n in find_children("*", "Node3D", true, true):
		if n.get_meta(&"no_shadow", false):
			for gi in (n as Node).find_children("*", "GeometryInstance3D", true, false):
				(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_night(false)


## CampusLighting 调：on = 夜里
func set_night(on: bool) -> void:
	if night_root != null:
		night_root.visible = on
	set_process(on and _beacons != null)


func is_night() -> bool:
	return night_root != null and night_root.visible


func _process(delta: float) -> void:
	_t = fmod(_t + delta, BEACON_PERIOD)
	_beacons.visible = _t < BEACON_PERIOD * 0.45


func _fill_multimeshes() -> void:
	for n in find_children("*", "MultiMeshInstance3D", true, true):
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh == null or not mmi.has_meta(&"buffer"):
			continue
		# 场景里只存了 instance_count，缓冲区是全 0 的（大小已经对了，所以不能按大小判断填没填过），直接整块写入
		mmi.multimesh.buffer = mmi.get_meta(&"buffer")
