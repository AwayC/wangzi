extends Node3D
## 联机沙盒里的灯：演示"房主权威"的世界状态。
## 任何一端按 E → 客户端向房主发请求 → 房主改状态 → 广播给两端。

var lit := false

var _light: OmniLight3D
var _bulb_mat: StandardMaterial3D
var _label: Label3D


func _ready() -> void:
	var post := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05
	cyl.bottom_radius = 0.08
	cyl.height = 1.6
	post.mesh = cyl
	post.position.y = 0.8
	add_child(post)
	var bulb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18
	sph.height = 0.36
	bulb.mesh = sph
	bulb.position.y = 1.75
	_bulb_mat = StandardMaterial3D.new()
	bulb.material_override = _bulb_mat
	add_child(bulb)
	_light = OmniLight3D.new()
	_light.position.y = 1.75
	_light.omni_range = 8.0
	_light.light_color = Color(1.0, 0.9, 0.6)
	add_child(_light)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.2
	_label.font_size = 40
	add_child(_label)
	_apply(lit)


func request_toggle() -> void:
	if not Net.is_online() or Net.is_host():
		_toggle()
	else:
		_rpc_request_toggle.rpc_id(1)


@rpc("any_peer", "reliable")
func _rpc_request_toggle() -> void:
	if Net.is_host():
		_toggle()


func _toggle() -> void:
	_apply(not lit)
	if Net.is_online():
		_rpc_set_lit.rpc(lit)


@rpc("authority", "reliable")
func _rpc_set_lit(v: bool) -> void:
	_apply(v)


func _apply(v: bool) -> void:
	lit = v
	_light.visible = v
	_bulb_mat.emission_enabled = v
	_bulb_mat.emission = Color(1.0, 0.9, 0.6)
	_bulb_mat.albedo_color = Color(1.0, 0.95, 0.7) if v else Color(0.3, 0.3, 0.3)
	_label.text = "灯：%s（按 E 开关）" % ("开" if v else "关")
