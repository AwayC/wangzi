extends Node
## 联机服务（autoload "Net"）：两人房间、角色分配、场景就绪同步、时钟同步。
##
##   Net.host(7777)                     建房（房主 = 玩家 1 = 王子）
##   Net.join("127.0.0.1", 7777)        加入（客户端 = 玩家 2 = 小赤佬）
##   Net.leave()
##   Net.is_host() / Net.is_online() / Net.local_role() / Net.role_of(peer_id) / Net.peer_count()
##   Net.start_scene("scenes/dev/net_sandbox")   房主调用：两端一起切到这个场景
##   Net.report_scene_ready()           场景 _ready 里调用；两端都就绪后房主收到 scene_all_ready
##
## 传输现在用 ENet（本机 / 局域网直连），够本机双开和局域网测试用；正式的线上方式见待定设计 DS-01，
## 到时候只换这里创建 peer 的部分。
## 写法约定：世界状态（门、灯、AI、可疑值、时间）只在房主端计算；客户端发请求（rpc_id(1, ...)），房主改完再广播。

const SERVICE_DEPS: Array[StringName] = [&"Events", &"GameClock"]

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 2
const CLOCK_SYNC_INTERVAL := 1.0

enum Role { NONE, PRINCE, XIAOCHILAO }

signal hosted
signal joined
signal join_failed
signal peer_joined(peer_id: int, role: Role)
signal peer_left(peer_id: int)
signal session_ended(reason: String)
signal room_full
signal scene_all_ready(key: String)
## 房主要求切换场景（两端都会收到）
signal scene_requested(address: String)

var port := DEFAULT_PORT
## peer_id -> Role（两端都维护）
var players := {}

var _ready_peers := {}  # key -> {peer_id: true}（只在房主端）
var _sync_left := 0.0


func setup() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mp := multiplayer
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected)
	mp.connection_failed.connect(_on_connection_failed)
	mp.server_disconnected.connect(_on_server_disconnected)


func host(p_port := DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p_port, MAX_PLAYERS - 1)
	if err != OK:
		Log.error("Net", "建房失败（端口 %d）：%s" % [p_port, error_string(err)])
		return err
	port = p_port
	multiplayer.multiplayer_peer = peer
	players = {1: Role.PRINCE}
	Log.info("Net", "已建房，端口 %d，等待玩家 2" % p_port)
	hosted.emit()
	return OK


func join(address := "127.0.0.1", p_port := DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, p_port)
	if err != OK:
		Log.error("Net", "加入失败（%s:%d）：%s" % [address, p_port, error_string(err)])
		return err
	port = p_port
	multiplayer.multiplayer_peer = peer
	Log.info("Net", "正在连接 %s:%d" % [address, p_port])
	return OK


func leave() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer:
		peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	_ready_peers.clear()


func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func local_id() -> int:
	return multiplayer.get_unique_id()


func local_role() -> Role:
	return players.get(local_id(), Role.NONE)


func role_of(peer_id: int) -> Role:
	return players.get(peer_id, Role.NONE)


func peer_count() -> int:
	return players.size()


func is_full() -> bool:
	return players.size() >= MAX_PLAYERS


static func role_name(r: Role) -> String:
	match r:
		Role.PRINCE: return "王子"
		Role.XIAOCHILAO: return "小赤佬"
	return "未分配"


# ---------------- 场景切换与就绪 ----------------

## 房主调用：让两端一起切到某个场景（实际切换由业务流程 Flow 监听 scene_requested 完成）。
func start_scene(address: String) -> void:
	if not is_host():
		Log.warn("Net", "只有房主能切换场景")
		return
	_ready_peers.erase(address)
	_rpc_start_scene.rpc(address)


@rpc("authority", "call_local", "reliable")
func _rpc_start_scene(address: String) -> void:
	scene_requested.emit(address)


## 场景加载完、节点都建好后调用（key 一般用场景地址）。
func report_scene_ready(key: String) -> void:
	if not is_online():
		return
	if is_host():
		_mark_ready(key, 1)
	else:
		_rpc_scene_ready.rpc_id(1, key)


@rpc("any_peer", "reliable")
func _rpc_scene_ready(key: String) -> void:
	if is_host():
		_mark_ready(key, multiplayer.get_remote_sender_id())


func _mark_ready(key: String, peer_id: int) -> void:
	if not _ready_peers.has(key):
		_ready_peers[key] = {}
	_ready_peers[key][peer_id] = true
	if _ready_peers[key].size() >= players.size():
		Log.info("Net", "两端场景都已就绪：%s" % key)
		scene_all_ready.emit(key)


# ---------------- 时钟同步 ----------------

func _process(delta: float) -> void:
	if not is_host() or players.size() < 2:
		return
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_left = CLOCK_SYNC_INTERVAL
		_rpc_clock.rpc(GameClock.elapsed)


@rpc("authority", "unreliable_ordered")
func _rpc_clock(t: float) -> void:
	GameClock.sync_to(t)


# ---------------- 连接事件 ----------------

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	if players.size() >= MAX_PLAYERS:
		Log.warn("Net", "房间已满，拒绝 %d" % id)
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
		return
	players[id] = Role.XIAOCHILAO
	_rpc_players.rpc(players)
	Log.info("Net", "玩家 %d 加入（%s）" % [id, role_name(Role.XIAOCHILAO)])
	peer_joined.emit(id, Role.XIAOCHILAO)
	if is_full():
		room_full.emit()


func _on_peer_disconnected(id: int) -> void:
	if not players.has(id):
		return
	players.erase(id)
	Log.info("Net", "玩家 %d 离开" % id)
	peer_left.emit(id)
	if multiplayer.is_server():
		_rpc_players.rpc(players)


@rpc("authority", "reliable")
func _rpc_players(p: Dictionary) -> void:
	var before := players.duplicate()
	players = {}
	for k in p:
		players[int(k)] = p[k]
	for id in players:
		if not before.has(id) and id != local_id():
			peer_joined.emit(id, players[id])
	if not before.has(local_id()) and players.has(local_id()):
		Log.info("Net", "已加入房间，角色：%s" % role_name(local_role()))
		joined.emit()


func _on_connected() -> void:
	Log.debug("Net", "已连上房主，等待分配角色")


func _on_connection_failed() -> void:
	Log.warn("Net", "连接失败")
	leave()
	join_failed.emit()


func _on_server_disconnected() -> void:
	Log.warn("Net", "与房主断开")
	leave()
	session_ended.emit("与房主断开")
