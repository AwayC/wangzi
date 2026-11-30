class_name SpawnPoint
extends Marker3D
## 玩家出生点。放在分区场景的 Markers 下，朝向 = 出生时面朝的方向（-Z）。

## 哪个角色在这里出生：1 王子，2 小赤佬（对应 Net.Role）
@export_enum("任意:0", "王子:1", "小赤佬:2") var role := 0
