class_name StudentModel
extends Node3D
## 学生角色的外观与动画（玩家和学生 NPC 共用）。只管"看起来怎样"，不管移动和碰撞。
##
##   var m := StudentModel.new()
##   m.look = preload("res://data/defs/student_looks/boy_glasses.tres")
##   add_child(m)
##   m.speed = 2.0                     水平速度（米/秒），驱动 待机 → 走 → 跑 的混合
##   m.stance = StudentModel.Stance.CROUCH
##   m.play_action(&"wave")           上半身动作（interact / wave），腿照常走
##   m.jump()                          起跳动作，之后 stance = AIR 播下落
##
## 动画由 tools/build_student_anims.gd 生成（地址 StudentRig.ANIM_LIBRARY_ADDRESS），
## 节点结构：StudentModel → Rig（glb 实例，转 180° 面朝 -Z）+ AnimationPlayer + AnimationTree；
## 骨架上挂 LimbFollowModifier（手脚跟随）和 FaceModifier（睁眼、眨眼）。

enum Stance { STAND, CROUCH, SIT, AIR }

## 上半身动作（play_action 可用的名字）
const ACTIONS: Array[StringName] = [&"interact", &"wave"]
## 动画原速下对应的模型空间移动速度（米/秒），用来让脚步和移动速度对上。由 build_student_anims 打印的估算值。
const ANIM_SPEED := {&"walk": 1.05, &"run": 2.4, &"crouch_walk": 0.55}
## 上半身骨骼（动作只覆盖这些，腿保持当前的走 / 蹲 / 坐）
const UPPER_BODY := ["spine2", "neck", "head", "upper_arm", "forearm", "shouzhang2", "shizhi1", "shizhi2",
	"zhongzhi1", "zhongzhi2", "xiaozhi1", "xiaozhi2", "muzhi"]

@export var look: StudentLook:
	set(v):
		look = v
		if _rig != null and v != null:
			StudentRig.apply_look(_rig, v)
## 整体缩放：模型原始身高约 1.17 米（Q 版大头），1.4 倍后约 1.64 米
@export var model_scale := 1.4:
	set(v):
		model_scale = v
		scale = Vector3.ONE * v
## 走 / 跑的世界速度（米/秒），决定混合位置；玩家控制器会按自己的配置设置
@export var walk_speed := 2.2
@export var run_speed := 4.5

var speed := 0.0
var stance := Stance.STAND
## 坐着时是否在打字（用电脑）
var typing := false
## 视线相对身体朝向的角度（弧度）：yaw 正值往左看，pitch 正值抬头；由 HeadLookModifier 转脖子和头（有限位）
var look_yaw := 0.0
var look_pitch := 0.0

var _rig: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _tree: AnimationTree
var _face: FaceModifier
var _head_look: HeadLookModifier
var _fp_meshes: Array[MeshInstance3D] = []  # 第一人称用的去头网格
var _first_person := false
var _current_action := &""


func _ready() -> void:
	scale = Vector3.ONE * model_scale
	_rig = _load_rig()
	_rig.name = "Rig"
	_rig.basis = StudentRig.ROOT_FLIP
	add_child(_rig)
	_skeleton = StudentRig.skeleton_of(_rig)
	if look != null:
		StudentRig.apply_look(_rig, look)
	else:
		StudentRig.fix_hair(_rig)
	_skeleton.add_child(LimbFollowModifier.new())
	_head_look = HeadLookModifier.new()
	_skeleton.add_child(_head_look)
	_face = FaceModifier.new()
	_skeleton.add_child(_face)
	for mi in _rig.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).extra_cull_margin = 1.0  # 蒙皮动画会让包围盒不准，放宽一点免得被误剔除
	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	add_child(_player)
	_player.root_node = _player.get_path_to(_rig)
	_player.add_animation_library(&"", _load_library())
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.root_node = _tree.get_path_to(_rig)
	_tree.tree_root = _build_tree()
	_tree.active = true


func _process(_delta: float) -> void:
	if _head_look != null:
		_head_look.yaw = look_yaw
		_head_look.pitch = look_pitch
	if _tree == null or not _tree.active:
		return
	var s := speed / model_scale  # 世界速度 → 模型空间速度
	var walk := walk_speed / model_scale
	var run := run_speed / model_scale
	var pos := s / walk if s <= walk else 1.0 + (s - walk) / maxf(run - walk, 0.01)
	pos = clampf(pos, 0.0, 2.0)
	var nominal: float = lerpf(ANIM_SPEED[&"walk"], ANIM_SPEED[&"run"], clampf(pos - 1.0, 0.0, 1.0))
	_tree.set(&"parameters/loco/blend_position", pos)
	_tree.set(&"parameters/loco_scale/scale", clampf(s / nominal, 0.8, 1.8) if pos > 1.0 else clampf(s / ANIM_SPEED[&"walk"], 0.8, 1.6))
	var cpos := clampf(s / ANIM_SPEED[&"crouch_walk"], 0.0, 1.0)
	_tree.set(&"parameters/crouch/blend_position", cpos)
	_tree.set(&"parameters/crouch_scale/scale", clampf(s / ANIM_SPEED[&"crouch_walk"], 1.0, 2.0))
	_tree.set(&"parameters/sit/blend_position", 1.0 if typing else 0.0)
	var names := ["stand", "crouch", "sit", "air"]
	var want: String = names[stance]
	if _tree.get(&"parameters/stance/current_state") != want:
		_tree.set(&"parameters/stance/transition_request", want)


## 播放上半身动作（interact / wave）；正在播的会被打断
func play_action(action: StringName) -> void:
	if not ACTIONS.has(action) or _tree == null:
		return
	var node := (_tree.tree_root as AnimationNodeBlendTree).get_node(&"action_anim") as AnimationNodeAnimation
	node.animation = action
	_current_action = action
	_tree.set(&"parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func is_action_playing() -> bool:
	return _tree != null and bool(_tree.get(&"parameters/action/active"))


## 起跳动作（之后由调用方把 stance 设为 AIR 播下落）
func jump() -> void:
	if _tree != null:
		_tree.set(&"parameters/jump/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## 第一人称（本机玩家自己看自己）：身体照常显示，只去掉头。
## 做法：把身体网格里蒙皮到头部骨骼（head 及其子骨骼：眼睛、眼皮）的三角形删掉，生成一份"去头"网格来显示；
## 原网格改成只投影子，所以影子上头还在。头发挂在 head 上，同样只投影子。
## （试过把 head 骨骼缩到 0：领口会露出嘴巴内部拉成的黑色漏斗；相机放进头里：能看到眼球、眼镜的背面。）
func set_first_person(on: bool) -> void:
	if _skeleton == null or on == _first_person:
		return
	_first_person = on
	if on and _fp_meshes.is_empty():
		_build_first_person_meshes()
	var shadow_only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var normal := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for fp in _fp_meshes:
		var src: MeshInstance3D = fp.get_meta("source")
		fp.visible = on and src.visible
		src.cast_shadow = shadow_only if on else normal
	var hair := _skeleton.get_node_or_null(^"HairAttach")
	if hair != null:
		for mi in hair.get_children():
			(mi as GeometryInstance3D).cast_shadow = shadow_only if on else normal


func is_first_person() -> bool:
	return _first_person


func _build_first_person_meshes() -> void:
	var head_bones := {}
	var head := _skeleton.find_bone("head")
	for i in _skeleton.get_bone_count():
		var b := i
		while b >= 0:
			if b == head:
				head_bones[i] = true
				break
			b = _skeleton.get_bone_parent(b)
	for mi in _skeleton.get_children():
		if not (mi is MeshInstance3D) or not String(mi.name).begins_with("Body"):
			continue
		var src := mi as MeshInstance3D
		var fp := MeshInstance3D.new()
		fp.name = String(src.name) + "_FP"
		fp.mesh = _strip_triangles(src, head_bones)
		fp.skin = src.skin
		fp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fp.extra_cull_margin = src.extra_cull_margin
		fp.set_meta("source", src)
		_skeleton.add_child(fp)
		fp.skeleton = fp.get_path_to(_skeleton)
		_fp_meshes.append(fp)


## 复制网格，删掉主要蒙皮在 drop_bones（骨架骨骼下标集合）上的三角形
func _strip_triangles(src: MeshInstance3D, drop_bones: Dictionary) -> ArrayMesh:
	var mesh := src.mesh
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var per := bones.size() / verts.size()
		# 每个顶点在要删骨骼上的权重
		var dropped := PackedByteArray()
		dropped.resize(verts.size())
		for v in verts.size():
			var w := 0.0
			for k in per:
				var bind: int = bones[v * per + k]
				var bone := src.skin.get_bind_bone(bind)
				if bone < 0:
					bone = _skeleton.find_bone(src.skin.get_bind_name(bind))
				if drop_bones.has(bone):
					w += weights[v * per + k]
			dropped[v] = 1 if w > 0.5 else 0
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if dropped[idx[t]] == 0 and dropped[idx[t + 1]] == 0 and dropped[idx[t + 2]] == 0:
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		arrays[Mesh.ARRAY_INDEX] = keep
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		out.surface_set_material(si, mesh.surface_get_material(si))
	return out


## 头骨骼（动画后、未经修改器）在指定节点本地空间里的位置，第一人称相机跟随用
func head_position_in(space: Node3D) -> Vector3:
	var b := _skeleton.find_bone("head")
	return space.to_local(_skeleton.global_transform * _skeleton.get_bone_global_pose(b).origin)


func set_eyes_closed(closed: bool) -> void:
	if _face != null:
		_face.eyes_closed = closed


## 关掉状态树，直接把某个动画停在某一时刻（截图 / 评审用）
func pose_static(anim: StringName, time: float) -> void:
	_tree.active = false
	_player.play(anim)
	_player.seek(time, true)
	_player.pause()


func skeleton() -> Skeleton3D:
	return _skeleton


func animation_names() -> PackedStringArray:
	return _player.get_animation_list() if _player != null else PackedStringArray()


# 通过节点路径取 Assets 服务，而不是直接写 autoload 名：这样工具脚本（extends SceneTree）也能引用 StudentModel
func _load_rig() -> Node3D:
	return get_node(^"/root/Assets").instantiate(StudentRig.MODEL_ADDRESS) as Node3D


func _load_library() -> AnimationLibrary:
	return get_node(^"/root/Assets").load(StudentRig.ANIM_LIBRARY_ADDRESS) as AnimationLibrary


func _build_tree() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()

	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 2.0
	loco.add_blend_point(_anim(&"idle"), 0.0, -1, &"idle")
	loco.add_blend_point(_anim(&"walk"), 1.0, -1, &"walk")
	loco.add_blend_point(_anim(&"run"), 2.0, -1, &"run")
	bt.add_node(&"loco", loco)
	bt.add_node(&"loco_scale", AnimationNodeTimeScale.new())
	bt.connect_node(&"loco_scale", 0, &"loco")

	var crouch := AnimationNodeBlendSpace1D.new()
	crouch.min_space = 0.0
	crouch.max_space = 1.0
	crouch.add_blend_point(_anim(&"crouch_idle"), 0.0, -1, &"crouch_idle")
	crouch.add_blend_point(_anim(&"crouch_walk"), 1.0, -1, &"crouch_walk")
	bt.add_node(&"crouch", crouch)
	bt.add_node(&"crouch_scale", AnimationNodeTimeScale.new())
	bt.connect_node(&"crouch_scale", 0, &"crouch")

	var sit := AnimationNodeBlendSpace1D.new()
	sit.min_space = 0.0
	sit.max_space = 1.0
	sit.add_blend_point(_anim(&"sit_idle"), 0.0, -1, &"sit_idle")
	sit.add_blend_point(_anim(&"sit_type"), 1.0, -1, &"sit_type")
	sit.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_DISCRETE_CARRY
	bt.add_node(&"sit", sit)

	bt.add_node(&"air", _anim(&"fall"))

	var stance := AnimationNodeTransition.new()
	stance.xfade_time = 0.22
	for i in 4:
		stance.add_input(["stand", "crouch", "sit", "air"][i])
	bt.add_node(&"stance", stance)
	bt.connect_node(&"stance", 0, &"loco_scale")
	bt.connect_node(&"stance", 1, &"crouch_scale")
	bt.connect_node(&"stance", 2, &"sit")
	bt.connect_node(&"stance", 3, &"air")

	var jump := AnimationNodeOneShot.new()
	jump.fadein_time = 0.06
	jump.fadeout_time = 0.15
	bt.add_node(&"jump", jump)
	bt.add_node(&"jump_anim", _anim(&"jump"))
	bt.connect_node(&"jump", 0, &"stance")
	bt.connect_node(&"jump", 1, &"jump_anim")

	var action := AnimationNodeOneShot.new()
	action.fadein_time = 0.18
	action.fadeout_time = 0.25
	action.filter_enabled = true
	for i in _skeleton.get_bone_count():
		var bn := _skeleton.get_bone_name(i)
		var base := bn.get_slice(".", 0)
		if UPPER_BODY.has(base) or bn == "spine1":
			action.set_filter_path(NodePath("%s:%s" % [StudentRig.SKELETON_PATH, bn]), true)
	bt.add_node(&"action", action)
	bt.add_node(&"action_anim", _anim(&"interact"))
	bt.connect_node(&"action", 0, &"jump")
	bt.connect_node(&"action", 1, &"action_anim")

	bt.connect_node(&"output", 0, &"action")
	return bt


static func _anim(anim_name: StringName) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = anim_name
	return a
