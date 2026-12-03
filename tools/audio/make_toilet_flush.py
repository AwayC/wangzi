"""合成马桶冲水音效 assets/audio/sfx/toilet_flush.wav（3.4 s，44.1 kHz 单声道 16 位）。
用法：python3 -I tools/audio/make_toilet_flush.py
时间线和 game/world/toilet_flush.gd 的画面对上：0 s 按钮咔哒；0.1~0.5 s 水冲下来（哗）；
0.5~1.8 s 旋涡咕噜（低频起伏的水声，中心频率往下滑）；1.8 s 左右"咕咚"一声抽干；之后水箱回水的细嘶声慢慢变小。
"""
import os
import wave

import numpy as np

SR = 44100
DUR = 3.4
rng = np.random.default_rng(7)
n = int(SR * DUR)
t = np.arange(n) / SR


def smooth(x0, x1, x):
    k = np.clip((x - x0) / (x1 - x0), 0.0, 1.0)
    return k * k * (3 - 2 * k)


def bandpass(x, f_center, q):
    """二阶带通（逐样本，中心频率可以随时间变）"""
    fc = np.broadcast_to(np.asarray(f_center, dtype=float), x.shape)
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i in range(len(x)):
        w0 = 2 * np.pi * fc[i] / SR
        alpha = np.sin(w0) / (2 * q)
        b0, b2 = alpha, -alpha
        a0, a1, a2 = 1 + alpha, -2 * np.cos(w0), 1 - alpha
        yi = (b0 * x[i] + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1 = x1, x[i]
        y2, y1 = y1, yi
        y[i] = yi
    return y


def lowpass(x, fc):
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


noise = rng.standard_normal(n)

# 1. 按钮咔哒：短促的高频脉冲 + 一点塑料的共振
click = np.zeros(n)
k = int(0.035 * SR)
click[:k] = rng.standard_normal(k) * np.exp(-np.arange(k) / (0.004 * SR))
click = bandpass(click, 2400.0, 3.0) * 2.2

# 2. 冲下来的哗哗声：宽带水声，0.1 s 起、0.35 s 最响，1.6 s 后减弱
rush_env = smooth(0.08, 0.35, t) * (1 - 0.55 * smooth(0.6, 1.6, t)) * (1 - smooth(1.6, 2.4, t))
rush = (bandpass(noise, 900.0, 0.7) * 0.9 + lowpass(noise, 3500.0) * 0.35) * rush_env

# 3. 旋涡咕噜：中心频率从 650 Hz 滑到 260 Hz，7~11 Hz 的起伏（一股一股往下灌）
fc = 650.0 - 390.0 * smooth(0.5, 1.9, t)
gurgle_mod = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(7.0 + 4.0 * smooth(0.5, 1.8, t)) / SR) ** 2
gurgle_env = smooth(0.35, 0.7, t) * (1 - smooth(1.7, 2.15, t))
gurgle = bandpass(noise, fc, 4.0) * gurgle_mod * gurgle_env * 1.6

# 4. 抽干时"咕咚"：1.85 s 左右一个低频下滑的气泡音
glug = np.zeros(n)
s0 = int(1.85 * SR)
gl = int(0.22 * SR)
tt = np.arange(gl) / SR
f = 220.0 * np.exp(-tt * 4.0)
glug[s0:s0 + gl] = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.07) * 0.9

# 5. 水箱回水：细细的嘶声（高一点的带通），2.0 s 起，慢慢变小
refill_env = smooth(1.9, 2.3, t) * (1 - smooth(2.6, 3.4, t)) * 0.5
refill = bandpass(noise, 2800.0, 1.5) * refill_env

mix = click + rush + gurgle + glug + refill
# 尾巴淡出，整体归一化到 -3 dBFS
mix *= 1 - smooth(DUR - 0.25, DUR, t)
mix /= np.max(np.abs(mix)) / 0.7
pcm = (mix * 32767).astype(np.int16)

out = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx", "toilet_flush.wav")
out = os.path.normpath(out)
with wave.open(out, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print("RESULT OK", out, "%.1f s" % DUR)
