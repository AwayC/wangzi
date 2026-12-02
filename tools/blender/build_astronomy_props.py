"""天文社道具（LV-02）：原创造型，布局见 docs/levels/img/astronomy_plan_blank.png。

用法（在项目根目录）:
  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
      --python tools/blender/build_astronomy_props.py -- [资源名 ...]
不写资源名 = 全部重建。输出到 assets/props/astronomy/，之后要 --import 和重建清单。
朝向：正面朝 +Y（Blender）= 导出后朝 -Z（Godot）；枢轴在地面中心（挂墙的在背面中心）。
"""
import math
import os
import random
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit_lib as K
from mathutils import Vector  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'props', 'astronomy')
TMP = tempfile.mkdtemp(prefix='wangzi_bake_')

ASSETS = {}


def asset(res=1024, ao=0.4):
    def deco(fn):
        ASSETS[fn.__name__] = (fn, res, ao)
        return fn
    return deco


def _caster(b, x, y):
    """万向轮：轮叉 + 黑轮，轮底在 z=0。"""
    b.box((0.04, 0.04, 0.012), (x, y, 0.085), 'steel_dark', 0.002)
    b.box((0.012, 0.035, 0.05), (x - 0.012, y, 0.055), 'steel_dark', 0.002)
    b.cyl(0.028, (x - 0.008, y, 0.028), (x + 0.008, y, 0.028), 'rubber', 12)


# ================================================================ 长展柜

def _cabinet_shell(b, w=1.10, d=0.45, h=1.95, base=0.80):
    """下半木柜（两扇柜门）+ 上半玻璃展示格（木框、背板、一层木隔板）。返回 (内宽, 层板高度列表)。"""
    t = 0.025
    for sx in (-1, 1):
        b.box((t, d, h), (sx * (w / 2 - t / 2), 0, h / 2), 'wood_dark', 0.004)
    b.box((w, d, t), (0, 0, h - t / 2), 'wood_dark', 0.004)       # 顶
    b.box((w - 2 * t, 0.012, h - 0.06), (0, -d / 2 + 0.006, h / 2 + 0.03), 'wood_dark', 0.002)  # 背板
    b.box((w - 2 * t, d - 0.02, 0.06), (0, 0.01, 0.03), 'wood_dark', 0.003)  # 踢脚
    # 下柜：两扇门 + 拉手
    b.box((w - 2 * t, d - 0.02, t), (0, 0.01, base), 'wood_dark', 0.003)
    for sx in (-1, 1):
        b.box((w / 2 - t - 0.004, 0.018, base - 0.08), (sx * (w / 4 - t / 2 + 0.001), d / 2 - 0.009, 0.06 + (base - 0.08) / 2), 'wood_desk', 0.004)
        b.box((0.012, 0.02, 0.12), (sx * 0.04, d / 2 + 0.01, base - 0.15), 'alu', 0.003)
    # 上格背板贴深蓝绒布
    b.box((w - 2 * t - 0.01, 0.004, h - base - 0.06), (0, -d / 2 + 0.014, (base + h - t) / 2), 'night_navy', 0)
    shelf = base + (h - base) * 0.5
    b.box((w - 2 * t, d - 0.05, 0.018), (0, -0.01, shelf), 'wood_desk', 0.003)
    return w - 2 * t, [base + t / 2, shelf + 0.009]


def _cabinet_glass(name, w=1.10, d=0.45, h=1.95, base=0.80):
    g = K.Part(name + '_glass', bake=False)
    g.box((w - 0.06, 0.006, h - base - 0.06), (0, d / 2 - 0.012, (base + h) / 2), 'glass_clear', 0)
    return g


def _trophy(b, x, y, z, s=1.0):
    b.box((0.08 * s, 0.08 * s, 0.04 * s), (x, y, z + 0.02 * s), 'wood_dark', 0.004)
    b.cyl(0.012 * s, (x, y, z + 0.04 * s), (x, y, z + 0.11 * s), 'gold', 8)
    b.cyl(0.02 * s, (x, y, z + 0.11 * s), (x, y, z + 0.20 * s), 'gold', 12, r2=0.045 * s)
    for sx in (-1, 1):
        b.tube([(x + sx * 0.035 * s, y, z + 0.18 * s), (x + sx * 0.06 * s, y, z + 0.17 * s), (x + sx * 0.035 * s, y, z + 0.13 * s)], 0.004 * s, 'gold', 0.01)


def _certificate(b, x, y, z, w=0.30, h=0.22, tilt=0.18):
    """立着的奖状相框（略向后靠）。"""
    b.box((w, 0.015, h), (x, y, z + h / 2), 'red_frame', 0.003, rot=(-tilt, 0, 0))
    b.box((w - 0.04, 0.004, h - 0.04), (x, y + 0.009, z + h / 2 + 0.002), 'paper', 0, rot=(-tilt, 0, 0))
    b.box((w * 0.5, 0.002, 0.012), (x, y + 0.012, z + h * 0.68), 'marker_red', 0, rot=(-tilt, 0, 0))
    b.box((0.03, 0.002, 0.03), (x + w * 0.28, y + 0.012, z + h * 0.25), 'gold', 0, rot=(-tilt, 0, 0))


def _mini_telescope(b, x, y, z):
    for a in (0, 2.1, 4.2):
        b.cyl(0.004, (x, y, z + 0.16), (x + 0.07 * math.cos(a), y + 0.07 * math.sin(a), z), 'steel_dark', 6)
    b.cyl(0.018, (x - 0.10, y, z + 0.15), (x + 0.12, y, z + 0.22), 'telescope_white', 10)
    b.cyl(0.02, (x + 0.12, y, z + 0.22), (x + 0.15, y, z + 0.23), 'black', 10)


def _rock(b, x, y, z, r):
    b.sphere(r, (x, y, z + r * 0.8), 'rock', 8)
    b.box((r * 2.6, r * 2.0, 0.015), (x, y, z + 0.0075), 'wood_dark', 0.003)


def _planet_stand(b, x, y, z, r, mat, ring=False):
    b.cyl(0.03, (x, y, z), (x, y, z + 0.015), 'black', 12)
    b.cyl(0.004, (x, y, z + 0.015), (x, y, z + 0.06), 'brass', 6)
    b.sphere(r, (x, y, z + 0.06 + r), mat, 14)
    if ring:
        b.cyl(r * 1.9, (x, y, z + 0.06 + r - 0.002), (x, y, z + 0.06 + r + 0.002), 'planet_tan', 20)


def _globe(b, x, y, z, r=0.10):
    b.cyl(0.06, (x, y, z), (x, y, z + 0.02), 'wood_dark', 14)
    b.cyl(0.006, (x, y, z + 0.02), (x, y, z + 0.08), 'brass', 6)
    b.sphere(r, (x, y, z + 0.08 + r), 'night_navy', 16)
    b.tube([(x, y - r - 0.015, z + 0.08 + r * 0.2), (x, y, z + 0.08 + 2 * r + 0.015), (x, y + r + 0.015, z + 0.08 + r * 1.8)], 0.004, 'brass', 0.06)


@asset()
def display_cabinet_a():
    """长展柜单元 A（1.1 × 0.45 × 1.95，靠墙并排摆）：上格奖杯、奖状，下层望远镜小模型、陨石标本。"""
    b = K.Part('display_cabinet_a')
    iw, levels = _cabinet_shell(b)
    z0, z1 = levels[0] + 0.01, levels[1] + 0.01
    _trophy(b, -0.36, 0.02, z1, 1.2)
    _trophy(b, -0.15, -0.05, z1, 0.9)
    _certificate(b, 0.12, -0.10, z1)
    _trophy(b, 0.38, 0.0, z1, 1.0)
    _mini_telescope(b, -0.22, 0.0, z0)
    _rock(b, 0.18, 0.02, z0, 0.045)
    _rock(b, 0.36, -0.02, z0, 0.03)
    return [b, _cabinet_glass('display_cabinet_a'), K.collider('display_cabinet_a', (1.10, 0.45, 1.95), (0, 0, 0.975))]


@asset()
def display_cabinet_b():
    """长展柜单元 B：上格行星模型一排（带土星环），下层天球仪、一排天文书。"""
    b = K.Part('display_cabinet_b')
    iw, levels = _cabinet_shell(b)
    z0, z1 = levels[0] + 0.01, levels[1] + 0.01
    for k, (r, mat, ring) in enumerate(((0.06, 'sun_orange', False), (0.03, 'planet_red', False), (0.04, 'planet_blue', False),
                                        (0.05, 'planet_tan', True), (0.035, 'planet_blue', False))):
        _planet_stand(b, -0.40 + k * 0.20, 0.0, z1, r, mat, ring)
    _globe(b, -0.25, 0.0, z0)
    random.seed(7)
    x = 0.02
    while x < 0.46:
        w = random.uniform(0.025, 0.045)
        hh = random.uniform(0.22, 0.30)
        b.box((w, 0.20, hh), (x + w / 2, -0.06, z0 + hh / 2), random.choice(['book_blue', 'night_navy', 'book_white', 'book_red']), 0)
        x += w + 0.003
    return [b, _cabinet_glass('display_cabinet_b'), K.collider('display_cabinet_b', (1.10, 0.45, 1.95), (0, 0, 0.975))]


# ================================================================ 电脑桌（带轮子，可推）

@asset()
def astro_computer_desk():
    """天文社电脑桌：1.3 × 0.65，四个万向轮（可推着走），一台显示器 + 主机（挂在桌下托架上）+ 键鼠 + 两个小音箱
    （没有耳机，见关卡文档 4.6）；主机后面插着 USB 无线网卡（带天线）——用来连学校的 WiFi（信号从门外走廊来），要推到门口信号才好。人坐在 -Y 一侧。"""
    b = K.Part('astro_computer_desk')
    top = 0.75
    b.box((1.30, 0.65, 0.028), (0, 0, top - 0.014), 'wood_desk', 0.005)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((0.035, 0.035, top - 0.13), (sx * 0.60, sy * 0.28, 0.10 + (top - 0.13) / 2), 'steel_light', 0.004)
            _caster(b, sx * 0.60, sy * 0.28)
        b.box((0.03, 0.56, 0.03), (sx * 0.60, 0, 0.14), 'steel_light', 0.004)
    b.box((1.18, 0.03, 0.03), (0, 0.28, 0.14), 'steel_light', 0.004)
    b.box((1.18, 0.012, 0.25), (0, 0.30, top - 0.17), 'steel_light', 0.002)  # 挡板
    # 主机托架 + 主机
    b.box((0.26, 0.50, 0.012), (0.42, 0.02, 0.17), 'steel_dark', 0.002)
    b.box((0.20, 0.44, 0.42), (0.42, 0.02, 0.386), 'black', 0.008)
    b.box((0.012, 0.004, 0.012), (0.42, -0.202, 0.55), 'marker_blue', 0)  # 电源灯
    # USB 无线网卡：插在主机背面，天线竖起来
    b.box((0.03, 0.05, 0.015), (0.46, 0.265, 0.45), 'black', 0.002)
    b.cyl(0.005, (0.46, 0.29, 0.45), (0.46, 0.30, 0.62), 'black', 8)
    b.cyl(0.007, (0.46, 0.30, 0.62), (0.46, 0.30, 0.66), 'black', 8)
    # 显示器
    b.box((0.22, 0.17, 0.012), (0, 0.17, top + 0.006), 'black', 0.003)
    b.box((0.04, 0.03, 0.20), (0, 0.20, top + 0.10), 'black', 0.004)
    b.box((0.58, 0.035, 0.34), (0, 0.18, top + 0.32), 'black', 0.008)
    b.box((0.55, 0.004, 0.31), (0, 0.161, top + 0.32), 'screen', 0)
    # 键鼠
    b.box((0.44, 0.14, 0.018), (-0.02, -0.15, top + 0.009), 'black', 0.003)
    b.box((0.06, 0.10, 0.025), (0.30, -0.15, top + 0.012), 'black', 0.008)
    # 小音箱（放声音会被听到）
    for sx in (-1, 1):
        b.box((0.09, 0.09, 0.16), (sx * 0.45, 0.16, top + 0.08), 'beige_plastic', 0.008)
        b.cyl(0.03, (sx * 0.45, 0.113, top + 0.10), (sx * 0.45, 0.112, top + 0.10), 'grill', 12)
    # 马克杯
    b.cyl(0.04, (-0.42, -0.05, top), (-0.42, -0.05, top + 0.10), 'white_plastic', 12)
    return [b, K.collider('astro_computer_desk', (1.30, 0.65, top), (0, 0, top / 2))]


# ================================================================ 移动白板

@asset(res=1024, ao=0.25)
def whiteboard_mobile():
    """移动白板 2.4 × 1.2（板面中心高 1.35），两侧立柱 + 带轮 H 形底脚、笔槽。
    板面画着猎户座连线、太阳系轨道示意和几行观测记录。"""
    b = K.Part('whiteboard_mobile')
    W, H, zc = 2.40, 1.20, 1.35
    b.box((W, 0.025, H), (0, 0, zc), 'whiteboard', 0.003)
    for sz in (-1, 1):
        b.box((W + 0.03, 0.035, 0.03), (0, 0, zc + sz * (H / 2 + 0.015)), 'alu', 0.004)
    for sx in (-1, 1):
        b.box((0.03, 0.035, H + 0.06), (sx * (W / 2 + 0.015), 0, zc), 'alu', 0.004)
        # 立柱 + 底脚
        b.box((0.04, 0.04, zc + H / 2 + 0.05), (sx * (W / 2 + 0.06), 0, (zc + H / 2 + 0.05) / 2 + 0.06), 'alu', 0.004)
        b.box((0.05, 0.60, 0.04), (sx * (W / 2 + 0.06), 0, 0.09), 'alu', 0.004)
        for sy in (-1, 1):
            _caster(b, sx * (W / 2 + 0.06), sy * 0.27)
    b.box((W * 0.8, 0.07, 0.02), (0, 0.045, zc - H / 2 - 0.01), 'alu', 0.003)  # 笔槽
    for k, m in enumerate(('marker_blue', 'marker_red', 'marker_black')):
        b.cyl(0.008, (-0.3 + k * 0.15, 0.05, zc - H / 2 + 0.008), (-0.18 + k * 0.15, 0.05, zc - H / 2 + 0.008), m, 8)
    y = 0.0145  # 笔迹在板面前 1.5 mm

    def stroke(p0, p1, mat, w=0.008):
        p0, p1 = Vector((p0[0], y, p0[1])), Vector((p1[0], y, p1[1]))
        d = p1 - p0
        ang = math.atan2(d.z, d.x)
        b.box((d.length + w, 0.002, w), ((p0 + p1) / 2), mat, 0, rot=(0, -ang, 0))

    # 猎户座（左半）
    ox, oz = -0.75, zc + 0.05
    stars = [(-0.18, 0.38), (0.16, 0.34), (-0.06, 0.02), (0.0, 0.0), (0.06, -0.02), (-0.20, -0.36), (0.20, -0.32)]
    for a, c in ((0, 2), (1, 4), (2, 3), (3, 4), (2, 5), (4, 6)):
        stroke((ox + stars[a][0], oz + stars[a][1]), (ox + stars[c][0], oz + stars[c][1]), 'marker_blue', 0.006)
    for sx, sz in stars:
        b.box((0.03, 0.003, 0.03), (ox + sx, y + 0.001, oz + sz), 'marker_blue', 0, rot=(0, math.radians(45), 0))
    # 太阳系轨道（右半）：太阳 + 三圈椭圆 + 行星点
    cx, cz = 0.45, zc + 0.05
    b.box((0.05, 0.003, 0.05), (cx, y + 0.001, cz), 'marker_red', 0, rot=(0, math.radians(45), 0))
    for k, (rx, rz) in enumerate(((0.16, 0.08), (0.30, 0.15), (0.46, 0.24))):
        n = 28
        pts = [(cx + rx * math.cos(2 * math.pi * i / n), cz + rz * math.sin(2 * math.pi * i / n)) for i in range(n + 1)]
        for i in range(n):
            stroke(pts[i], pts[i + 1], 'marker_black', 0.005)
        a = 0.6 + k * 1.7
        b.box((0.035, 0.003, 0.035), (cx + rx * math.cos(a), y + 0.001, cz + rz * math.sin(a)), 'marker_red', 0)
    # 几行"字"
    random.seed(3)
    for row in range(4):
        x = -1.05
        zz = zc - 0.36 - row * 0.06
        while x < 0.9:
            w = random.uniform(0.04, 0.16)
            stroke((x, zz), (x + w, zz), 'marker_black', 0.006)
            x += w + random.uniform(0.03, 0.06)
    return [b, K.collider('whiteboard_mobile', (W + 0.18, 0.60, zc + H / 2 + 0.05), (0, 0, (zc + H / 2 + 0.05) / 2))]


# ================================================================ 大方桌

def _orrery(b, x, y, z):
    """桌上的小太阳系仪：木底座、铜立柱、太阳 + 三根铜臂各挑一颗行星。"""
    b.cyl(0.11, (x, y, z), (x, y, z + 0.03), 'wood_dark', 20)
    b.cyl(0.008, (x, y, z + 0.03), (x, y, z + 0.22), 'brass', 8)
    b.sphere(0.045, (x, y, z + 0.26), 'sun_orange', 16)
    for k, (r, h, mat, a) in enumerate(((0.10, 0.20, 'planet_red', 0.3), (0.16, 0.18, 'planet_blue', 2.4), (0.23, 0.16, 'planet_tan', 4.4))):
        px, py = x + r * math.cos(a), y + r * math.sin(a)
        b.tube([(x, y, z + h), (px, py, z + h), (px, py, z + h + 0.03)], 0.003, 'brass', 0.01)
        b.sphere(0.018 + 0.006 * k, (px, py, z + h + 0.03 + 0.02), mat, 12)


@asset(res=1024, ao=0.45)
def meeting_table():
    """社团大方桌 3.6 × 1.6（桌面高 0.76）：深色木桌面、四条方腿 + 牙板。
    桌上摊着一张星图、一个活动星图盘、小太阳系仪、几本笔记和杯子。长边沿 X。"""
    b = K.Part('meeting_table')
    L, W, top = 3.60, 1.60, 0.76
    b.box((L, W, 0.04), (0, 0, top - 0.02), 'wood_dark', 0.008)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((0.07, 0.07, top - 0.04), (sx * (L / 2 - 0.12), sy * (W / 2 - 0.12), (top - 0.04) / 2), 'wood_dark', 0.006)
        b.box((0.03, W - 0.30, 0.10), (sx * (L / 2 - 0.12), 0, top - 0.09), 'wood_dark', 0.004)
    for sy in (-1, 1):
        b.box((L - 0.30, 0.03, 0.10), (0, sy * (W / 2 - 0.12), top - 0.09), 'wood_dark', 0.004)
    # 星图
    b.box((0.90, 0.62, 0.003), (-0.55, 0.05, top + 0.0015), 'night_navy', 0)
    random.seed(5)
    for _ in range(40):
        s = random.uniform(0.006, 0.014)
        b.box((s, s, 0.002), (-0.55 + random.uniform(-0.42, 0.42), 0.05 + random.uniform(-0.28, 0.28), top + 0.004), 'star_yellow', 0)
    # 活动星图盘
    b.cyl(0.16, (0.55, -0.35, top), (0.55, -0.35, top + 0.006), 'night_navy', 24)
    b.cyl(0.17, (0.55, -0.35, top), (0.55, -0.35, top + 0.003), 'paper', 24)
    _orrery(b, 0.35, 0.30, top)
    # 笔记、杯子
    for k, col in enumerate(('book_white', 'book_blue', 'book_white')):
        b.box((0.21, 0.29, 0.012), (1.25 + k * 0.01, 0.20, top + 0.006 + k * 0.012), col, 0.002, rot=(0, 0, 0.2))
    b.box((0.21, 0.29, 0.006), (-1.35, -0.40, top + 0.003), 'paper', 0.001, rot=(0, 0, -0.3))
    for (x, yy) in ((1.10, -0.45), (-1.40, 0.45)):
        b.cyl(0.04, (x, yy, top), (x, yy, top + 0.10), 'white_plastic', 12)
    return [b, K.collider('meeting_table', (L, W, top), (0, 0, top / 2))]


# ================================================================ 望远镜、纸箱、部件

def _refractor(b, x, y, alt=math.radians(35), az=0.0, scale=1.0):
    """三脚架折射望远镜：脚架顶在 1.05 m，镜筒朝 +Y 仰起 alt。"""
    s = scale
    apex = Vector((x, y, 1.05 * s))
    for k in range(3):
        a = az + math.pi / 2 + k * 2 * math.pi / 3
        foot = Vector((x + 0.42 * s * math.cos(a), y + 0.42 * s * math.sin(a), 0))
        b.cyl(0.016 * s, apex, foot, 'steel_dark', 8)
        b.cyl(0.02 * s, foot, foot + Vector((0, 0, 0.02)), 'rubber', 8)
        mid = apex.lerp(foot, 0.55)
        b.cyl(0.006 * s, mid, Vector((x, y, mid.z)), 'alu', 6)
    b.cyl(0.09 * s, (x, y, 0.47 * s), (x, y, 0.49 * s), 'alu', 3)   # 三角托盘
    b.cyl(0.05 * s, apex, apex + Vector((0, 0, 0.05 * s)), 'steel_dark', 12)
    head = apex + Vector((0, 0, 0.10 * s))
    b.box((0.10 * s, 0.10 * s, 0.10 * s), head, 'telescope_white', 0.01)
    # 赤纬轴 + 配重
    b.cyl(0.008 * s, head, head + Vector((-0.28 * s, 0, -0.12 * s)), 'silver', 8)
    b.cyl(0.04 * s, head + Vector((-0.22 * s, 0, -0.095 * s)), head + Vector((-0.27 * s, 0, -0.115 * s)), 'steel_dark', 14)
    # 镜筒
    d = Vector((0, math.cos(alt), math.sin(alt)))
    c = head + Vector((0.08 * s, 0, 0.06 * s))
    p0, p1 = c - d * 0.45 * s, c + d * 0.55 * s
    b.cyl(0.06 * s, p0, p1, 'telescope_white', 16)
    b.cyl(0.068 * s, p1 - d * 0.18 * s, p1 + d * 0.02 * s, 'black', 16)   # 遮光罩
    b.cyl(0.03 * s, p0 - d * 0.10 * s, p0, 'black', 12)                   # 调焦座
    ep = p0 - d * 0.10 * s
    b.cyl(0.018 * s, ep, ep + Vector((0, 0, 0.08 * s)), 'black', 10)        # 天顶镜 + 目镜
    b.cyl(0.015 * s, c + d * 0.1 * s + Vector((0, 0, 0.08 * s)), c + d * 0.3 * s + Vector((0, 0, 0.08 * s)), 'black', 10)  # 寻星镜
    b.cyl(0.004 * s, c + d * 0.2 * s + Vector((0, 0, 0.06 * s)), c + d * 0.2 * s + Vector((0, 0, 0.075 * s)), 'black', 6)


@asset(res=1024, ao=0.35)
def telescope_refractor():
    """折射望远镜（三脚架 + 赤道仪 + 白色镜筒），镜筒朝正面（+Y）仰 35°，对着窗外。"""
    b = K.Part('telescope_refractor')
    _refractor(b, 0, 0)
    return [b, K.collider('telescope_refractor', (0.62, 0.62, 1.15), (0, 0, 0.575))]


def _carton(b, size, loc, rot=0.0, open_top=False):
    sx, sy, sz = size
    x, y, z = loc
    if not open_top:
        b.box(size, (x, y, z + sz / 2), 'cardboard', 0.004, rot=(0, 0, rot))
        b.box((0.05, sy + 0.004, 0.002), (x, y, z + sz + 0.001), 'tape', 0, rot=(0, 0, rot))
        return
    t = 0.008
    c, s_ = math.cos(rot), math.sin(rot)

    def at(dx, dy):
        return (x + dx * c - dy * s_, y + dx * s_ + dy * c)
    b.box((sx, sy, t), (x, y, z + t / 2), 'cardboard', 0.002, rot=(0, 0, rot))
    for side in (-1, 1):
        px, py = at(side * (sx / 2 - t / 2), 0)
        b.box((t, sy, sz), (px, py, z + sz / 2), 'cardboard', 0.002, rot=(0, 0, rot))
        px, py = at(0, side * (sy / 2 - t / 2))
        b.box((sx, t, sz), (px, py, z + sz / 2), 'cardboard', 0.002, rot=(0, 0, rot))
        # 翻开的盖子
        px, py = at(0, side * (sy / 2 + sy * 0.22))
        b.box((sx * 0.98, sy * 0.45, t), (px, py, z + sz - 0.02), 'cardboard', 0.002, rot=(side * 0.35, 0, rot))


@asset(res=1024, ao=0.35)
def cardboard_boxes():
    """一堆纸箱：大箱上叠一个小箱（封着胶带），旁边一个敞口箱露出泡沫和目镜盒。约 1.1 × 0.6。"""
    b = K.Part('cardboard_boxes')
    _carton(b, (0.60, 0.45, 0.45), (-0.22, 0, 0))
    _carton(b, (0.42, 0.34, 0.28), (-0.20, 0.01, 0.45), rot=0.25)
    _carton(b, (0.42, 0.36, 0.30), (0.33, 0.04, 0), open_top=True)
    b.box((0.38, 0.32, 0.18), (0.33, 0.04, 0.10), 'foam', 0.004)
    for k in range(4):
        b.cyl(0.018, (0.22 + k * 0.07, 0.0, 0.19), (0.22 + k * 0.07, 0.0, 0.24), 'black', 10)
        b.cyl(0.012, (0.22 + k * 0.07, 0.0, 0.24), (0.22 + k * 0.07, 0.0, 0.25), 'silver', 10)
    return [b, K.collider('cardboard_boxes', (1.10, 0.50, 0.75), (0.02, 0.02, 0.375))]


@asset(res=1024, ao=0.35)
def telescope_parts():
    """拆下来的部件：地上躺着一根反射镜筒（带两端盖）、折起来的三脚架、一个赤道仪头和目镜箱。约 1.3 × 0.6。"""
    b = K.Part('telescope_parts')
    # 反射镜筒（横躺，沿 X）+ 两个木楔
    b.cyl(0.11, (-0.60, 0.05, 0.12), (0.45, 0.05, 0.12), 'telescope_white', 20)
    b.cyl(0.115, (-0.62, 0.05, 0.12), (-0.58, 0.05, 0.12), 'black', 20)
    b.cyl(0.115, (0.43, 0.05, 0.12), (0.47, 0.05, 0.12), 'black', 20)
    b.cyl(0.03, (0.20, 0.05 + 0.11, 0.17), (0.20, 0.05 + 0.13, 0.20), 'black', 10)  # 调焦座
    for x in (-0.35, 0.20):
        b.box((0.08, 0.22, 0.04), (x, 0.05, 0.02), 'wood_dark', 0.004)
    # 折起的三脚架（横躺）
    for k in range(3):
        b.cyl(0.015, (-0.55, -0.20 + k * 0.025, 0.02 + (k % 2) * 0.02), (0.50, -0.21 + k * 0.025, 0.02 + (k % 2) * 0.02), 'steel_dark', 8)
    b.box((0.08, 0.10, 0.06), (-0.58, -0.18, 0.04), 'steel_dark', 0.006)
    # 赤道仪头 + 配重
    b.box((0.14, 0.12, 0.14), (0.60, -0.15, 0.07), 'telescope_white', 0.01)
    b.cyl(0.045, (0.60, 0.0, 0.045), (0.60, 0.08, 0.045), 'steel_dark', 14)
    # 目镜箱（铝箱）
    b.box((0.30, 0.22, 0.10), (0.62, 0.22, 0.05), 'alu', 0.008)
    b.box((0.08, 0.02, 0.015), (0.62, 0.335, 0.08), 'black', 0.003)
    # 碰撞做高（0.55 m）：比玩家自动迈台阶的高度（0.32 m）高，人不会踩到部件上面去、在玻璃幕墙边卡住
    return [b, K.collider('telescope_parts', (1.40, 0.62, 0.55), (0.02, 0.0, 0.275))]


# ================================================================ 电闸、灯开关（挂墙，枢轴在背面中心）

@asset(res=512, ao=0.08)
def breaker_box():
    """电闸箱：灰铁箱 0.36 × 0.46 × 0.12，正面贴黄色闪电警示，下方一排小空开。
    总闸手柄是单独子物体 breaker_box_lever（枢轴在手柄转轴，绕 X 转；模型里手柄朝上 = 合闸）。"""
    b = K.Part('breaker_box')
    b.box((0.36, 0.12, 0.46), (0, 0.06, 0), 'electric_gray', 0.008)
    b.box((0.32, 0.006, 0.40), (0, 0.123, 0), 'electric_gray', 0.003)
    b.box((0.06, 0.003, 0.06), (0, 0.127, 0.15), 'warning_yellow', 0, rot=(0, math.radians(45), 0))
    b.box((0.012, 0.004, 0.035), (0, 0.129, 0.15), 'black', 0, rot=(0, 0.35, 0))
    for k in range(6):
        b.box((0.03, 0.02, 0.06), (-0.10 + k * 0.04, 0.135, -0.12), 'white_plastic', 0.003)
        b.box((0.012, 0.012, 0.02), (-0.10 + k * 0.04, 0.148, -0.115), 'black', 0.002)
    b.box((0.12, 0.03, 0.08), (0, 0.14, 0.02), 'black', 0.006)   # 总闸座
    lever = K.Part('breaker_box_lever', origin=(0, 0.15, 0.02), parent=b)
    lever.box((0.025, 0.025, 0.12), (0, 0.155, 0.08), 'marker_red', 0.006)
    lever.box((0.06, 0.03, 0.03), (0, 0.16, 0.14), 'marker_red', 0.008)
    return [b, lever]


@asset(res=256, ao=0.03)
def light_switch():
    """墙壁灯开关：86 型面板，翘板是单独子物体 light_switch_rocker（枢轴在中心，绕 X 转）。"""
    b = K.Part('light_switch')
    b.box((0.086, 0.010, 0.086), (0, 0.005, 0), 'white_plastic', 0.004)
    r = K.Part('light_switch_rocker', origin=(0, 0.012, 0), parent=b)
    r.box((0.05, 0.008, 0.05), (0, 0.014, 0), 'beige_plastic', 0.003, rot=(math.radians(6), 0, 0))
    return [b, r]


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    names = argv or list(ASSETS)
    os.makedirs(OUT, exist_ok=True)
    for n in names:
        fn, res, ao = ASSETS[n]
        K.reset_scene()
        parts = fn()
        out = os.path.join(OUT, n + '.glb')
        tris = K.finish(n, parts, out, res=res, ao_dist=ao, tmp_dir=TMP)
        print('KIT %-22s %6d tris  %d²  -> %s' % (n, tris, res, os.path.relpath(out, ROOT)), flush=True)
    print('KIT DONE', len(names))


main()
