class_name StudentLook
extends Def
## 学生外观：素材库学生模型里身体 / 衣服 / 头发三组网格各选一款（1~4）。
## 配置放 res://data/defs/student_looks/<id>.tres。

## 显示名（调试、选角用）
@export var display_name := ""
## 身体（含脸、手、鞋）：1 丸子头女生脸、2 眼镜男生、3 短发女生脸、4 龅牙男生
@export_range(1, 4) var body := 1
## 衣服：1 / 3 拉链校服外套，2 / 4 敞开外套露白 T 恤
@export_range(1, 4) var cloth := 1
## 头发：1 丸子头、2 齐刘海短发、3 紫色波波头、4 黑色短碎发
@export_range(1, 4) var hair := 1


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	for v in [body, cloth, hair]:
		if v < 1 or v > StudentRig.VARIANTS:
			errs.append("%s：身体 / 衣服 / 头发编号要在 1~%d 之间" % [id, StudentRig.VARIANTS])
			break
	return errs
