class_name NoiseRule
extends RefCounted
## 噪声规则（FW-10）：响度 = 能被听到的最远距离（米）。
## 听到的强度从声源处的 1 线性衰减到最远距离处的 0；墙体遮挡等由 AI 听觉（AI-02）再乘系数。
## 各行为的响度数值放配置表，不写死在代码里。


## 在 distance 米外听到的强度（0~1，0 表示听不到）。
static func strength(loudness: float, distance: float) -> float:
	if loudness <= 0.0:
		return 0.0
	return clampf(1.0 - distance / loudness, 0.0, 1.0)


static func can_hear(loudness: float, from: Vector3, listener: Vector3) -> bool:
	return strength(loudness, from.distance_to(listener)) > 0.0
