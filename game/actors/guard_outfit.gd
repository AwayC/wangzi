class_name GuardOutfit
extends RefCounted
## 保安造型（CharacterRig guard）：素材库男老师 teacher1 换上保安制服贴图（tools/make_guard_texture.py 生成：藏青制服、黑鞋、八字胡），
## 再挂上配件（都是程序拼的简单几何体，挂在对应骨骼上跟着动）：
##   大檐帽（藏青帽顶、黑帽檐、金色帽徽）→ head
##   红袖章（两道黄边）→ 左上臂
##   钥匙串（腰间右侧，走路时叮当响的那串）→ spine1
##   手电筒（右手握着，灯头朝前；夜里打开光束 Beam）→ 右手
## 配件位置按"模型空间"（StudentModel 本地、未缩放，面朝 -Z、左手在 -X；teacher1 静止姿势下头骨在 y=1.62、头顶约 2.0）给出，
## 挂上时按骨骼静止姿势换算成骨骼本地变换。

const TEXTURE := "characters/guard/guard_albedo"

const NAVY := Color(0.17, 0.22, 0.34)
const BLACK := Color(0.06, 0.06, 0.07)
const GOLD := Color(0.93, 0.74, 0.25)
const RED := Color(0.78, 0.09, 0.11)
const YELLOW := Color(0.98, 0.83, 0.2)
const STEEL := Color(0.72, 0.74, 0.77)
## 手电光束（夜里才开）
const BEAM_ENERGY := 5.0
const BEAM_RANGE := 13.0


static func apply(model: Node3D, rig: Node3D, sk: Skeleton3D) -> void:
	_retexture(rig)
	# 大檐帽
	var cap := _attach(model, sk, &"head", "Cap")
	_part(cap, _cyl(0.205, 0.188, 0.12, NAVY), Vector3(0, 2.0, 0.01))
	_part(cap, _cyl(0.19, 0.19, 0.04, BLACK), Vector3(0, 1.955, 0.01))
	var brim := _part(cap, _cyl(0.15, 0.15, 0.014, BLACK, 0.25), Vector3(0, 1.935, -0.2))
	brim.scale = Vector3(1.0, 1.0, 0.62)
	brim.rotation_degrees.x = -14.0  # 帽檐前端往下压
	var badge := _part(cap, _cyl(0.032, 0.032, 0.012, GOLD, 0.2, 0.7), Vector3(0, 2.0, -0.187))
	badge.rotation_degrees.x = 90.0
	# 红袖章（左上臂；T 字姿势下上臂沿模型 -X 伸出，套筒的轴转到 X 方向）
	var arm := _attach(model, sk, &"upper_arm.L", "Armband")
	for k in [[0.068, 0.07, RED, -0.32], [0.07, 0.012, YELLOW, -0.355], [0.07, 0.012, YELLOW, -0.285]]:
		var ring := _part(arm, _cyl(k[0], k[0], k[1], k[2]), Vector3(k[3], 1.41, 0.0))
		ring.rotation_degrees.z = 90.0
	# 钥匙串（腰间右侧 = 模型 +X）
	var keys := _attach(model, sk, &"spine1", "Keys")
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.022
	ring_mesh.outer_radius = 0.03
	ring_mesh.material = _mat(STEEL, 0.3, 0.8)
	var key_ring := _part(keys, ring_mesh, Vector3(0.24, 0.9, -0.12))
	key_ring.rotation_degrees.z = 90.0
	for i in 3:
		var key := BoxMesh.new()
		key.size = Vector3(0.008, 0.07, 0.02)
		key.material = _mat(STEEL if i != 1 else GOLD, 0.3, 0.8)
		var k := _part(keys, key, Vector3(0.245 - i * 0.012, 0.855, -0.13 - i * 0.006))
		k.rotation_degrees.z = -14.0 + i * 14.0
	# 手电筒（右手 = 模型 +X）：握在拳里，筒身垂直于前臂、灯头朝前（静止姿势下沿 -Z，和教鞭一样，见 CharacterRig.hold_axis）；
	# 动画里手腕按前臂朝向反算，灯始终照前方偏下的地面（build_student_anims.gd 的 _hold_right）
	var hand := _attach(model, sk, &"shouzhang2.R", "Flashlight")
	var body := _part(hand, _cyl(0.024, 0.022, 0.2, BLACK, 0.4), Vector3(0.75, 1.40, -0.04))
	body.rotation_degrees.x = 90.0
	var head := _part(hand, _cyl(0.034, 0.026, 0.05, BLACK, 0.4), Vector3(0.75, 1.40, -0.165))
	head.rotation_degrees.x = 90.0
	var lens_mat := _mat(Color(1.0, 0.97, 0.85), 0.1)
	lens_mat.emission_enabled = true
	lens_mat.emission = Color(1.0, 0.95, 0.8)
	lens_mat.emission_energy_multiplier = 0.6
	var lens_mesh := _cyl(0.03, 0.03, 0.004, Color.WHITE)
	lens_mesh.material = lens_mat
	var lens := _part(hand, lens_mesh, Vector3(0.75, 1.40, -0.192))
	lens.rotation_degrees.x = 90.0
	# 光束：夜里才开（CampusLighting.NIGHT_GROUP）；体积雾里照出光柱，拐角那边先看到光再看到人
	var beam := FlashlightBeam.new()
	beam.name = "Beam"
	beam.lens = lens
	beam.body = model
	beam.light_color = Color(1.0, 0.94, 0.8)
	beam.light_energy = BEAM_ENERGY
	beam.spot_range = BEAM_RANGE
	beam.spot_angle = 16.0
	beam.spot_angle_attenuation = 0.9
	beam.spot_attenuation = 0.8
	beam.light_volumetric_fog_energy = 2.2
	beam.shadow_enabled = true
	beam.shadow_bias = 0.04
	beam.visible = false
	beam.add_to_group(CampusLighting.NIGHT_GROUP)
	hand.add_child(beam)


## 身体和手的材质换成保安贴图
static func _retexture(rig: Node3D) -> void:
	var tex := (rig.get_node(^"/root/Assets") as Node).call(&"load", TEXTURE) as Texture2D
	if tex == null:
		return
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var dup := src.duplicate() as BaseMaterial3D
			dup.albedo_texture = tex
			m.set_surface_override_material(i, dup)


## 在骨骼上挂一个节点；返回的节点的本地空间 = 模型空间（静止姿势下），配件按模型空间坐标摆放
static func _attach(model: Node3D, sk: Skeleton3D, standard_bone: StringName, n_name: String) -> Node3D:
	var b := sk.find_bone(standard_bone)
	var attach := BoneAttachment3D.new()
	attach.name = n_name + "Attach"
	attach.bone_name = String(standard_bone)
	sk.add_child(attach)
	# 骨骼静止姿势在模型空间里的变换（模型空间 = model 的本地空间）
	var bone_rest_model := model.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(b)
	var holder := Node3D.new()
	holder.name = n_name
	attach.add_child(holder)
	holder.transform = bone_rest_model.affine_inverse()
	return holder


static func _part(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


static func _cyl(top: float, bottom: float, h: float, color: Color, rough := 0.7, metal := 0.0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 20
	m.rings = 1
	m.material = _mat(color, rough, metal)
	return m


static func _mat(color: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m
