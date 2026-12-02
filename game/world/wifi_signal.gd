class_name WifiSignal
extends RefCounted
## 学校 WiFi 信号（天文社电脑用，见关卡文档 4.6）。
##
## WiFi 是学校的，信号从屋外（门外走廊）来，天文社屋里没有路由器；只有门口附近信号好，越往屋里越差。
## 信号源是分区场景里的 WifiSource 标记（markers 组里名为 WifiSource 的 Marker3D，放在门外），meta：
##   good_radius  这个距离以内信号满格
##   max_radius   超过这个距离没有信号，中间线性变弱
## PC-02 用法：WifiSignal.strength(level, 电脑位置) 得到 0~1，bars() 换算成 0~3 格；满格才能正常下载。

const SOURCE_NAME := &"WifiSource"


## 关卡里的全部 WiFi 信号源
static func sources(level: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in level.find_children(SOURCE_NAME + "*", "Marker3D", true, false):
		out.append(n as Node3D)
	return out


## 某个位置的信号强度 0~1（取最强的信号源；只看水平距离）
static func strength(level: Node, at: Vector3) -> float:
	var best := 0.0
	for s in sources(level):
		best = maxf(best, strength_from(s, at))
	return best


static func strength_from(source: Node3D, at: Vector3) -> float:
	var good := float(source.get_meta("good_radius", 2.6))
	var far := float(source.get_meta("max_radius", 5.5))
	var p := source.global_position
	var d := Vector2(at.x - p.x, at.z - p.z).length()
	if d <= good:
		return 1.0
	return clampf(1.0 - (d - good) / maxf(far - good, 0.01), 0.0, 1.0)


## 信号格数 0~3：满格（3）只在 good_radius 以内
static func bars(s: float) -> int:
	if s >= 0.999:
		return 3
	if s >= 0.5:
		return 2
	if s > 0.0:
		return 1
	return 0


static func describe(s: float) -> String:
	return ["无信号", "信号弱", "信号一般", "信号满格"][bars(s)]
