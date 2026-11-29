class_name Registry
extends RefCounted
## 配置表（FW-11）：一组 Def，按 id 查询。
##
##   var items := Registry.from_dir("res://data/defs/items")
##   var bread: ItemDef = items.find(&"bread")
##   items.fallback = items.find(&"unknown")    找不到时返回它（并警告一次）
##   var errors := items.validate()             空 id、重复 id、条目自己的校验
##
## 约定：一个目录一种配置；id 留空时用文件名；同一目录里 id 不能重复。
## tools/validate_assets.gd 会校验 res://data/defs/ 下的全部目录。

const DEFS_ROOT := "res://data/defs"

var name := ""
var fallback: Def = null

var _defs := {}  # StringName -> Def
var _errors := PackedStringArray()
var _warned := {}


static func from_dir(dir_path: String) -> Registry:
	var r := Registry.new()
	r.name = dir_path
	for path in _find_tres(dir_path):
		var res := ResourceLoader.load(path)
		if res is Def:
			r.add(res, path)
		else:
			r._errors.append("%s 不是 Def 配置" % path)
	return r


func add(def: Def, source := "") -> void:
	if def.id == &"" and source != "":
		def.id = StringName(source.get_file().get_basename())
	if def.id == &"":
		_errors.append("%s 的 id 为空" % (source if source != "" else str(def)))
		return
	if _defs.has(def.id):
		_errors.append("%s 里 id 重复：%s（%s）" % [name, def.id, source])
		return
	_defs[def.id] = def


func has(id: StringName) -> bool:
	return _defs.has(id)


func find(id: StringName) -> Def:
	if _defs.has(id):
		return _defs[id]
	if not _warned.has(id):
		_warned[id] = true
		Log.warn("Registry", "%s 里没有 %s，%s" % [name, id, "用回退项" if fallback != null else "返回 null"])
	return fallback


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in _defs:
		out.append(k)
	out.sort_custom(func(a, b): return String(a) < String(b))
	return out


func all() -> Array[Def]:
	var out: Array[Def] = []
	for id in ids():
		out.append(_defs[id])
	return out


func size() -> int:
	return _defs.size()


func validate() -> PackedStringArray:
	var out := _errors.duplicate()
	for id in ids():
		for e in (_defs[id] as Def).validate():
			out.append("%s/%s：%s" % [name, id, e])
	return out


## 校验 DEFS_ROOT 下每个子目录（一个目录一种配置）。
static func validate_all(root := DEFS_ROOT) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	for sub in dir.get_directories():
		out.append_array(from_dir(root.path_join(sub)).validate())
	return out


static func _find_tres(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for sub in dir.get_directories():
		out.append_array(_find_tres(dir_path.path_join(sub)))
	for f in dir.get_files():
		if f.ends_with(".tres"):
			out.append(dir_path.path_join(f))
	out.sort()
	return out
