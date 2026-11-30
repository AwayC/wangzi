class_name Toggleable
extends Node3D
## 可开 / 关的世界物件基类（门、抽屉……），房主权威：
##   本机交互 interact(player) → 客户端 rpc 请求房主 → 房主按 can_open(角色) 判定 → 广播给两端 → 各端 _apply_state 播放动画。
## 子类覆盖：can_open(role)、interact_prompt(player)、_apply_state(open, animate)。
## 交互约定（PL-02）：放进 interactable 组，玩家准星对准它（或它下面的碰撞体 / Area）时调用。
## 两端的节点路径必须一致（按同样的顺序、同样的名字生成），RPC 才能对上。

signal opened_changed(is_open: bool)

var is_open := false


## 能否打开（房主判定用）。关上默认谁都可以。
func can_open(_role: int) -> bool:
	return true


func interact_prompt(_player: Node) -> String:
	return "关" if is_open else "开"


func interact(player: Node) -> void:
	var want := not is_open
	var role := int(player.get("role"))
	if want and not can_open(role):
		UI.toast(interact_prompt(player))
		return
	if not Net.is_online() or Net.is_host():
		_apply_request(want, role)
	else:
		_rpc_request.rpc_id(1, want)


## 房主端直接设置（不检查锁），并广播
func set_open(open: bool) -> void:
	if Net.is_online() and not Net.is_host():
		return
	_broadcast(open)


## 不播动画直接设成某个状态（生成时设初始状态用，两端各自调用，不广播）
func set_initial(open: bool) -> void:
	is_open = open
	_apply_state(open, false)


@rpc("any_peer", "reliable")
func _rpc_request(want: bool) -> void:
	if not Net.is_host():
		return
	_apply_request(want, Net.role_of(multiplayer.get_remote_sender_id()))


func _apply_request(want: bool, role: int) -> void:
	if want == is_open:
		return
	if want and not can_open(role):
		return
	_broadcast(want)


func _broadcast(open: bool) -> void:
	if Net.is_online():
		_rpc_set_open.rpc(open)
	else:
		_set_open_local(open)


@rpc("authority", "call_local", "reliable")
func _rpc_set_open(open: bool) -> void:
	_set_open_local(open)


func _set_open_local(open: bool) -> void:
	if open == is_open:
		return
	is_open = open
	_apply_state(open, true)
	opened_changed.emit(open)


## 子类实现：把外观 / 碰撞摆到开或关的状态
func _apply_state(_open: bool, _animate: bool) -> void:
	pass
