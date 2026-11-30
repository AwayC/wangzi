class_name PlayerTuning
extends Def
## 玩家控制参数（PL-01"参数进配置"）。放 res://data/defs/player_tuning/<id>.tres，默认用 default。

@export_group("移动")
## 走路速度（米/秒）
@export var walk_speed := 2.2
## 跑步速度（按住冲刺键）
@export var run_speed := 4.5
## 蹲行速度
@export var crouch_speed := 1.2
## 地面加速度（米/秒²），越大起步 / 停下越干脆
@export var acceleration := 16.0
## 空中操控比例（0~1）
@export_range(0.0, 1.0) var air_control := 0.3
## 重力加速度
@export var gravity := 12.0
## 能直接迈上去的最大台阶高度（米）
@export var step_height := 0.32

@export_group("动作")
## 能否蹲下（待定设计 DS-06）
@export var can_crouch := true
## 蹲下是按一下切换（true）还是按住（false）
@export var crouch_toggle := false
## 能否跳（待定设计 DS-06）
@export var can_jump := true
## 起跳速度（米/秒）
@export var jump_velocity := 4.2

@export_group("碰撞体与视角高度")
@export var capsule_radius := 0.28
@export var stand_height := 1.6
@export var crouch_height := 1.05
## 站立时第一人称相机高度（米）
@export var eye_height := 1.38
## 蹲下时第一人称相机高度
@export var crouch_eye_height := 0.95
## 坐下时第一人称相机高度
@export var sit_eye_height := 1.05
## 蹲起 / 坐下时相机高度变化的速度（米/秒）
@export var eye_lerp_speed := 4.0

@export_group("视角")
## 鼠标灵敏度（弧度 / 像素）
@export var mouse_sensitivity := 0.0025
## 手柄右摇杆转视角速度（弧度 / 秒）
@export var pad_look_speed := 2.5
## 俯仰角范围（度）
@export var pitch_limit := 85.0
## 第一人称相机相对头骨骼往前挪的距离（米）：大约在原来脸的位置，低头时脖子断面在相机后面
@export var first_person_forward := 0.18
## 低头到底时相机再往前挪的距离（米），免得看到自己的脖子
@export var first_person_look_down_forward := 0.1
## 第一人称视野（度）
@export var fov := 75.0
## 开局是否第三人称（V 键切换）
@export var third_person := false
## 第三人称相机距离（米）
@export var third_person_distance := 2.8
## 第三人称时角色转向移动方向的速度
@export var turn_speed := 10.0

@export_group("外观")
## 学生模型缩放（原始身高约 1.17 米）
@export var model_scale := 1.4


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if walk_speed <= 0.0 or run_speed < walk_speed:
		errs.append("%s：要求 0 < walk_speed <= run_speed" % id)
	if crouch_height >= stand_height:
		errs.append("%s：crouch_height 要小于 stand_height" % id)
	return errs
