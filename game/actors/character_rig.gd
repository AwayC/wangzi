class_name CharacterRig
extends RefCounted
## 角色骨架规格：学生、班主任、保安共用一套动画姿势（tools/build_student_anims.gd 里按"标准骨骼名"描述），
## 每种骨架各烘一份动画库。StudentModel 按 rig_id 取规格来加载模型、动画和手脚跟随。
##
## 标准骨骼名 = 学生骨架的名字（gupen、upper_arm.L、shouzhang2.L ……）；别的骨架名字不同的写进 bone_map（标准名 → 实际名）。
## 模型都来自素材库 assets/library/（Unity 导出，本身不带动画），朝向和学生一样：glb 里面朝 +Z、左手在 +X，转 180° 后面朝 -Z。
##
##   student  学生（玩家、AI 学生）：library/models/unit/player/model_student，身高约 1.17 m × 1.4
##   teacher  班主任：library/models/unit/teacher2/teacher2（女老师，右手拿教鞭），身高约 2.0 m × 0.87 ≈ 1.75 m
##   guard    保安：library/models/unit/teacher/teacher1（男老师）换成保安制服配色（贴图由 tools/make_guard_texture.py 生成），
##            加大檐帽、红袖章、腰间钥匙串、手电筒（GuardOutfit）

const IDS: Array[StringName] = [&"student", &"teacher", &"guard"]

var id := &"student"
## Assets 地址（不带扩展名）
var model_address := ""
## glb 实例根到 Skeleton3D 的路径
var skeleton_path := ""
## 动画库：Assets 地址和保存路径（build_student_anims.gd 写入）
var anim_library_address := ""
var anim_library_path := ""
## 默认整体缩放
var model_scale := 1.0
## 标准骨骼名 → 实际骨骼名（同名的不用写）
var bone_map: Dictionary = {}
## 手 / 脚跟随（实际骨骼名）：被驱动骨骼 → 跟随的骨骼
var limb_follow: Dictionary = {}
## 动作（interact / wave）覆盖的上半身骨骼的"基础名"（去掉 .L / .R），实际名
var upper_body: Array = []
## 成年人（老师、保安）：跑步用正常摆臂的跑，不用学生那套手往后甩、仰头的跑
var adult := false
## 右手拿着的东西：&"" 空手、&"stick" 教鞭、&"flashlight" 手电筒。
## 拿着东西时右手握拳，走跑时右臂收着、小幅摆动，东西顺着前臂朝前下方（见 build_student_anims.gd 的 _hold_right）；挥手换左手
var hold_right := &""
## 拿着的东西在静止姿势下（模型空间）朝哪：握在拳里、垂直于前臂朝前（教鞭的骨骼 stick1~3 就是这样摆的；手电筒按这个方向挂）。
## 烘动画时按前臂的朝向反算手腕，让东西始终指向想要的方向
var hold_axis := Vector3(0, 0, -1)


static func get_rig(rig_id: StringName) -> CharacterRig:
	var r := CharacterRig.new()
	r.id = rig_id
	match rig_id:
		&"teacher":
			r.model_address = "library/models/unit/teacher2/teacher2"
			r.skeleton_path = "Teacher2/Teacher02/Skeleton3D"
			r.model_scale = 0.87
			r.adult = true
			r.hold_right = &"stick"
			r.bone_map = {&"gupen": &"Gupen", &"shouzhang2.L": &"hand.L", &"shouzhang2.R": &"hand.R"}
			r.limb_follow = {&"hand.L": &"forearm.L", &"hand.R": &"forearm.R", &"handIK.L": &"forearm.L", &"handIK.R": &"forearm.R",
				&"foot.L": &"shin.L", &"foot.R": &"shin.R", &"footIk.L": &"shin.L", &"footIk.R": &"shin.R"}
			r.upper_body = ["spine2", "neck", "head", "upper_arm", "forearm", "hand", "grab", "stick1", "stick2", "stick3",
				"shizhi1", "shizhi2", "zhongzhi1", "zhongzhi2", "xiaozhi1", "xiaozhi2", "muzhi"]
		&"guard":
			r.model_address = "library/models/unit/teacher/teacher1"
			r.skeleton_path = "Teacher1/Teacher01/Skeleton3D"
			r.model_scale = 0.88
			r.adult = true
			r.hold_right = &"flashlight"
			r.limb_follow = {&"shouzhang2.L": &"forearm.L", &"shouzhang2.R": &"forearm.R", &"handIK.L": &"forearm.L",
				&"handIK.R": &"forearm.R", &"foot.L": &"shin.L", &"foot.R": &"shin.R", &"ik.L": &"shin.L", &"ik.R": &"shin.R"}
		_:
			r.id = &"student"
			r.model_address = StudentRig.MODEL_ADDRESS
			r.skeleton_path = StudentRig.SKELETON_PATH
			r.model_scale = 1.4
			r.limb_follow = StudentRig.LIMB_FOLLOW
	if r.upper_body.is_empty():
		r.upper_body = ["spine2", "neck", "head", "upper_arm", "forearm", "shouzhang2", "handGrab", "shizhi1", "shizhi2",
			"zhongzhi1", "zhongzhi2", "xiaozhi1", "xiaozhi2", "muzhi"]
	if r.id == &"student":
		r.anim_library_address = StudentRig.ANIM_LIBRARY_ADDRESS
		r.anim_library_path = StudentRig.ANIM_LIBRARY_PATH
	else:
		r.anim_library_address = "characters/%s/%s_anims" % [r.id, r.id]
		r.anim_library_path = "res://assets/characters/%s/%s_anims.tres" % [r.id, r.id]
	return r


## 标准骨骼名 → 实际骨骼名
func bone(standard: StringName) -> StringName:
	return bone_map.get(standard, standard)


func skeleton_of(rig: Node) -> Skeleton3D:
	return rig.get_node_or_null(skeleton_path) as Skeleton3D


## 骨架空间 → 模型空间（glb 里的缩放、Z 轴向上换算，再转 180° 面朝 -Z）
func skeleton_to_model(rig: Node3D) -> Transform3D:
	var sk := skeleton_of(rig)
	var xf := Transform3D.IDENTITY
	var n: Node = sk
	while n != rig:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return Transform3D(StudentRig.ROOT_FLIP, Vector3.ZERO) * xf


## 静止姿势下胯（gupen）离地高度（模型空间，米）：走跑动画的步幅按它和学生的比例换算
func hip_height(rig: Node3D) -> float:
	var sk := skeleton_of(rig)
	var m := skeleton_to_model(rig)
	var hip := m * sk.get_bone_global_rest(sk.find_bone(bone(&"gupen"))).origin
	var foot := m * sk.get_bone_global_rest(sk.find_bone(bone(&"foot.L"))).origin
	return hip.y - foot.y
