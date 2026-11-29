extends Node
## 游戏时钟（autoload "GameClock"）：可缩放、可暂停的游戏时间 + 计时器。
##
##   GameClock.elapsed                       开局以来的游戏秒数（受倍率与暂停影响）
##   GameClock.time_scale = 2.0              时间倍率；调试参数 --time-scale=40 设初值
##   await GameClock.wait(3.0)               等 3 个游戏秒
##   var id := GameClock.after(5.0, cb)      5 秒后调用一次 cb
##   var id := GameClock.every(1.0, cb)      每 1 秒调用一次 cb（cb 返回 false 时停止）
##   GameClock.cancel(id)
##
## 时钟自己决定是否走时（paused 标志），不受 SceneTree.paused 影响，暂停由 Pause 服务统一控制。
## 校园钟点（17:05 → 06:00）属于业务层，由业务把 elapsed 换算成钟点。
## 联机时由房主走时，客户端用 sync_to() 对齐。

const SERVICE_DEPS: Array[StringName] = []

signal ticked(delta: float)

var elapsed := 0.0
var time_scale := 1.0
var paused := false

var _next_id := 1
var _timers := {}  # id -> {"at": float, "interval": float, "cb": Callable, "signal": ClockWait}


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	time_scale = maxf(DebugArgs.get_float("time-scale", 1.0), 0.0)


func _process(delta: float) -> void:
	advance(delta)


## 推进时间（真实秒 × 倍率）。正常由 _process 调用；测试里可以直接调。
func advance(real_delta: float) -> void:
	if paused or time_scale <= 0.0:
		return
	step(real_delta * time_scale)


## 直接推进 dt 个游戏秒（不再乘倍率），并触发到期的计时器。
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	elapsed += dt
	_fire_due()
	ticked.emit(dt)


## 联机：客户端把时间对齐到房主的 elapsed（只会往前走，不回退已触发的计时器）。
func sync_to(t: float) -> void:
	if t > elapsed:
		step(t - elapsed)


## 新开一局：时间归零、清空计时器。
func reset() -> void:
	elapsed = 0.0
	for id in _timers.keys():
		_release(id)
	_timers.clear()


func wait(seconds: float) -> Signal:
	var w := ClockWait.new()
	_add(seconds, 0.0, Callable(), w)
	return w.done


func after(seconds: float, cb: Callable) -> int:
	return _add(seconds, 0.0, cb, null)


func every(interval: float, cb: Callable) -> int:
	if interval <= 0.0:
		Log.error("GameClock", "every 的间隔必须大于 0")
		return 0
	return _add(interval, interval, cb, null)


func cancel(id: int) -> void:
	_timers.erase(id)


func is_active(id: int) -> bool:
	return _timers.has(id)


func timer_count() -> int:
	return _timers.size()


func _add(delay: float, interval: float, cb: Callable, w: ClockWait) -> int:
	var id := _next_id
	_next_id += 1
	_timers[id] = {"at": elapsed + maxf(delay, 0.0), "interval": interval, "cb": cb, "wait": w}
	if delay <= 0.0:
		_fire_due.call_deferred()
	return id


func _fire_due() -> void:
	# 一次推进可能跨过多个触发点：按触发时间先后依次处理，周期计时器可能连续触发多次。
	while true:
		var best := 0
		var best_at := INF
		for id in _timers:
			var at: float = _timers[id]["at"]
			if at <= elapsed and at < best_at:
				best_at = at
				best = id
		if best == 0:
			return
		var t: Dictionary = _timers[best]
		if t["interval"] > 0.0:
			t["at"] += t["interval"]
			var cb: Callable = t["cb"]
			if cb.is_valid() and cb.call() == false:
				_timers.erase(best)
		else:
			_timers.erase(best)
			var cb: Callable = t["cb"]
			if cb.is_valid():
				cb.call()
			if t["wait"] != null:
				(t["wait"] as ClockWait).done.emit()


func _release(id: int) -> void:
	var w = _timers[id]["wait"]
	if w != null:
		(w as ClockWait).done.emit()


class ClockWait:
	extends RefCounted
	signal done
