extends Node
## 音频服务（autoload "Audio"，FW-09 / FW-10）。
##
##   Audio.play_2d("sfx/ui/click")                            界面音效（UI 总线）
##   Audio.play_3d("sfx/door_open", pos)                      3D 音效（SFX 总线）
##   Audio.play_3d("sfx/anime_voice", pos, {"loudness": 18.0, "source": pc})   同时发出噪声事件
##   Audio.noise(pos, 6.0, self)                              只发噪声、不播声音（如脚步的听觉判定）
##   Audio.play_music("music/menu", 1.0) / stop_music(1.0)    BGM 淡入淡出
##   Audio.set_bus_volume(&"SFX", 0.8)                        0~1 线性音量
##
## 声音参数可以传地址（走 Assets）或直接传 AudioStream。播放器池化，播完自动回收；
## 跟随（follow）的节点被删除时，声音也一起删除。
## 联机：声音每台机器各自播放；噪声事件只在房主端有用（AI 在房主端），由调用方保证在房主端调用 noise。

const SERVICE_DEPS: Array[StringName] = [&"Assets", &"Events"]

const BUSES: Array[StringName] = [&"Music", &"SFX", &"Voice", &"UI"]
const MAX_PLAYERS := 32

var _free_2d: Array[AudioStreamPlayer] = []
var _free_3d: Array[AudioStreamPlayer3D] = []
var _all: Array[Node] = []  # 创建过的全部播放器（跟随节点被删时会一起被删，这里自动剔除）
var _music: AudioStreamPlayer
var _music_tween: Tween


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, &"Master")
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.bus = &"Music"
	add_child(_music)


func play_2d(sound: Variant, bus: StringName = &"UI", volume_db := 0.0) -> AudioStreamPlayer:
	var stream := _stream(sound)
	if stream == null:
		return null
	var p: AudioStreamPlayer = _free_2d.pop_back() if not _free_2d.is_empty() else _new_2d()
	if p == null:
		return null
	p.stream = stream
	p.bus = bus
	p.volume_db = volume_db
	p.play()
	return p


## opts: volume_db、bus（默认 SFX）、max_distance、unit_size、follow（跟随的 Node3D）、loudness（>0 时同时发噪声）、source
func play_3d(sound: Variant, position: Vector3, opts: Dictionary = {}) -> AudioStreamPlayer3D:
	var loudness: float = opts.get("loudness", 0.0)
	if loudness > 0.0:
		noise(position, loudness, opts.get("source"))
	var stream := _stream(sound)
	if stream == null:
		return null
	var p: AudioStreamPlayer3D = _free_3d.pop_back() if not _free_3d.is_empty() else _new_3d()
	if p == null:
		return null
	p.stream = stream
	p.bus = opts.get("bus", &"SFX")
	p.volume_db = opts.get("volume_db", 0.0)
	p.max_distance = opts.get("max_distance", 0.0)
	p.unit_size = opts.get("unit_size", 10.0)
	var follow: Node3D = opts.get("follow")
	if p.get_parent() != self:
		p.reparent(self, false)
	if follow != null and is_instance_valid(follow):
		p.reparent(follow, false)
		p.position = Vector3.ZERO
	else:
		p.global_position = position
	p.play()
	return p


func noise(position: Vector3, loudness: float, source: Node = null) -> void:
	if loudness > 0.0:
		Events.noise_made.emit(position, loudness, source)


func play_music(sound: Variant, fade := 1.0) -> void:
	var stream := _stream(sound)
	if stream == null:
		return
	if _music.stream == stream and _music.playing:
		return
	_kill_tween()
	_music.stream = stream
	_music.volume_db = -60.0 if fade > 0.0 else 0.0
	_music.play()
	if fade > 0.0:
		_music_tween = create_tween()
		_music_tween.tween_property(_music, "volume_db", 0.0, fade)


func stop_music(fade := 1.0) -> void:
	_kill_tween()
	if fade <= 0.0 or not _music.playing:
		_music.stop()
		return
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -60.0, fade)
	_music_tween.tween_callback(_music.stop)


func set_bus_volume(bus: StringName, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		Log.warn("Audio", "没有总线 %s" % bus)
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(clampf(linear, 0.0, 1.0)))
	AudioServer.set_bus_mute(i, linear <= 0.0)


func get_bus_volume(bus: StringName) -> float:
	var i := AudioServer.get_bus_index(bus)
	if i < 0 or AudioServer.is_bus_mute(i):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(i))


func busy_count() -> int:
	_prune()
	return _all.size() - idle_count()


func idle_count() -> int:
	return _free_2d.size() + _free_3d.size()


func _stream(sound: Variant) -> AudioStream:
	if sound is AudioStream:
		return sound
	if sound is String or sound is StringName:
		var res := Assets.load(String(sound))
		if res is AudioStream:
			return res
		Log.error("Audio", "%s 不是音频资源" % sound)
	return null


func _prune() -> void:
	_all = _all.filter(func(n): return is_instance_valid(n))


func _new_2d() -> AudioStreamPlayer:
	_prune()
	if _all.size() >= MAX_PLAYERS:
		Log.warn("Audio", "同时播放的音效超过 %d 个，丢弃" % MAX_PLAYERS)
		return null
	var p := AudioStreamPlayer.new()
	add_child(p)
	_all.append(p)
	p.finished.connect(_on_finished_2d.bind(p))
	return p


func _new_3d() -> AudioStreamPlayer3D:
	_prune()
	if _all.size() >= MAX_PLAYERS:
		Log.warn("Audio", "同时播放的音效超过 %d 个，丢弃" % MAX_PLAYERS)
		return null
	var p := AudioStreamPlayer3D.new()
	add_child(p)
	_all.append(p)
	p.finished.connect(_on_finished_3d.bind(p))
	return p


## 主动停止并回收（例如关掉电脑时停掉动漫声音）
func stop(p: Node) -> void:
	if p is AudioStreamPlayer and (p as AudioStreamPlayer).playing:
		(p as AudioStreamPlayer).stop()
		_on_finished_2d(p)
	elif p is AudioStreamPlayer3D and (p as AudioStreamPlayer3D).playing:
		(p as AudioStreamPlayer3D).stop()
		_on_finished_3d(p)


func _on_finished_2d(p: AudioStreamPlayer) -> void:
	p.stream = null
	if not _free_2d.has(p):
		_free_2d.append(p)


func _on_finished_3d(p: AudioStreamPlayer3D) -> void:
	p.stream = null
	if p.get_parent() != self:
		_return_home.call_deferred(p)
	if not _free_3d.has(p):
		_free_3d.append(p)


## 播完的跟随型 3D 播放器挂回服务节点下（如果在此之前又被拿去播放，就不动它）。
func _return_home(p: AudioStreamPlayer3D) -> void:
	if is_instance_valid(p) and not p.playing and p.get_parent() != self:
		p.reparent(self, false)


func _kill_tween() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = null
