class_name ExitSign
extends Node3D
## "安全出口"绿色指示灯（CampusLighting 挂在楼门、走廊出口、楼梯口卷帘门的门楣上），一直亮着；夜里另开一盏很弱的绿光，
## 照出门口一小片（走廊里少数几处能看清路的地方，也是被看见的地方）。正面朝本地 +Z。

const SIZE := Vector3(0.36, 0.14, 0.03)
const GREEN := Color(0.1, 0.85, 0.38)
const REACH := 1.6
const FONT := "library/fonts/fzjt_cu_yuan"


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = SIZE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GREEN
	mat.emission_enabled = true
	mat.emission = GREEN
	mat.emission_energy_multiplier = 1.6
	box.material = mat
	var body := MeshInstance3D.new()
	body.name = "Box"
	body.mesh = box
	body.position.z = SIZE.z / 2.0
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	var label := Label3D.new()
	label.name = "Text"
	label.text = "安全出口"
	label.font = Assets.load(FONT) as Font
	label.font_size = 64
	label.pixel_size = 0.0011
	label.outline_size = 0
	label.modulate = Color(1, 1, 1)
	label.shaded = false
	label.double_sided = false
	label.position.z = SIZE.z + 0.002
	add_child(label)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = GREEN
	light.light_energy = 0.2
	light.omni_range = REACH
	light.omni_attenuation = 1.4
	light.light_volumetric_fog_energy = 0.6
	light.light_specular = 0.1
	light.position = Vector3(0, -0.5, 0.3)
	light.visible = false
	light.add_to_group(CampusLighting.NIGHT_GROUP)
	add_child(light)
	add_to_group(CampusLighting.LIGHT_GROUP)


func brightness_at(pos: Vector3) -> float:
	var d := pos.distance_to(global_position + global_basis.z * 0.3 + Vector3.DOWN * 1.6)
	return 0.3 * clampf(1.0 - d / REACH, 0.0, 1.0)
