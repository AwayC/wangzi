class_name Def
extends Resource
## 配置表条目基类（FW-11）。每种配置继承它，放在 res://data/defs/<种类>/<id>.tres。
##
##   class_name ItemDef extends Def
##   @export var price := 0
##
## id 留空时用文件名。数值一律写在这些 .tres 里，代码里不写死。

@export var id: StringName = &""


## 本条目自己的校验，返回错误描述（空数组表示没问题）。子类按需覆盖。
func validate() -> PackedStringArray:
	return PackedStringArray()
