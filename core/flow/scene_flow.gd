extends Node
## 场景流程（autoload "SceneFlow"，FW-01）：切换主场景。
##
##   await SceneFlow.change_to("scenes/levels/campus", {"group": "data/load_groups/level_campus", "title": "进入校园"})
##   await SceneFlow.change_to_packed(packed_scene)          测试 / 运行时生成的场景
##
## 流程：打开 Loading → 加载组（显示进度）→ 加载并实例化场景 → 换掉旧场景 → 关 Loading → 发 Events.scene_changed。
## 任何一步失败：保留旧场景、释放这次的加载组、关 Loading，返回 false。
## 新场景挂到 root 下并设为 current_scene；旧场景先移出再释放，所以新旧场景根节点同名也不会改名
## （联机时两端的节点路径必须一致）。

const SERVICE_DEPS: Array[StringName] = [&"Assets", &"UI", &"Events"]
const LoadingPanel = preload("res://ui/panels/common/loading_panel.gd")

signal changing(address: String)

var current_address := ""
var busy := false

var _group := ""


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func change_to(address: String, opts: Dictionary = {}) -> bool:
	return await _change(address, null, opts)


func change_to_packed(scene: PackedScene, opts: Dictionary = {}) -> bool:
	return await _change("", scene, opts)


func _change(address: String, packed: PackedScene, opts: Dictionary) -> bool:
	if busy:
		Log.warn("SceneFlow", "上一次切换还没完成，忽略切换到 %s" % address)
		return false
	busy = true
	changing.emit(address)
	var show_loading: bool = opts.get("loading", true)
	var loading: UIPanel = UI.open(LoadingPanel, {"title": opts.get("title", "加载中……")}) if show_loading else null
	var group: String = opts.get("group", "")
	if group != "":
		var on_progress := func(g: String, p: float):
			if g == group and loading != null and loading.has_method("set_progress"):
				loading.set_progress(p * 0.9)
		Assets.group_progress.connect(on_progress)
		var lg := await Assets.load_group(group)
		Assets.group_progress.disconnect(on_progress)
		if lg == null:
			return _fail(loading, group, "加载组 %s 加载失败" % group)
	if packed == null:
		var res := Assets.load(address)
		if not res is PackedScene:
			return _fail(loading, group, "%s 不是场景" % address)
		packed = res
	var inst := packed.instantiate()
	if inst == null:
		return _fail(loading, group, "场景 %s 实例化失败" % address)
	var tree := get_tree()
	var old := tree.current_scene
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()
	tree.root.add_child(inst)
	tree.current_scene = inst
	if _group != "" and _group != group:
		Assets.release(_group)
	_group = group
	current_address = address
	if loading != null:
		loading.set_progress(1.0)
		loading.close()
	busy = false
	Log.info("SceneFlow", "进入场景 %s" % (address if address != "" else inst.name))
	Events.scene_changed.emit(address)
	return true


## 卸载当前场景（退回主菜单前、测试清理用）。
func clear_current() -> void:
	var tree := get_tree()
	var old := tree.current_scene
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()
		tree.current_scene = null
	if _group != "":
		Assets.release(_group)
		_group = ""
	current_address = ""


func _fail(loading: UIPanel, group: String, msg: String) -> bool:
	Log.error("SceneFlow", msg + "，保留当前场景")
	if group != "" and group != _group:
		Assets.release(group)
	if loading != null:
		loading.close()
	busy = false
	return false
