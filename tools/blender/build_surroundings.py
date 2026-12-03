"""校园围墙外的外景：地面与路网、居民楼、沿街商住楼、点式高层、路灯、行道树（原创参数化造型，材质沿用校园贴图库）。

用法（在项目根目录）:
  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/build_surroundings.py -- [资源名 ...]
不写资源名 = 全部重建。资源名：ground res_a res_b res_c tower_a tower_b shops_a shops_b shops_c shops_d street_lamp street_tree_a street_tree_b
输出到 assets/env/surroundings/<资源名>.gltf（贴图引用 assets/env/campus/textures/，不重复打包），
同时把每个模型的尺寸、窗户位置（夜里随机亮灯用）、路灯灯头、高楼航空障碍灯写进 data/map/surroundings_models.json。
之后：$G --headless --path . --import → $G --headless --path . --script res://tools/build_surroundings.gd → 重建清单。

布局（路网、地块）读 data/map/campus_surroundings.json。
模型坐标：游戏坐标（米，x 东、z 南、y 上），原点在占地中心的地面上；正面（商铺门面、居民楼阳台面）朝 -z，
和项目约定一致（Blender +Y = Godot -Z），摆放时由 Godot 转到朝向街道。
外景都在围墙外、玩家去不了，所以不建碰撞。
"""
import json
import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import campus_arch as A  # noqa: E402
import mc_lib as L  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
CFG_PATH = os.path.join(ROOT, 'data', 'map', 'campus_surroundings.json')
META_PATH = os.path.join(ROOT, 'data', 'map', 'surroundings_models.json')
OUT_DIR = os.path.join(ROOT, 'assets', 'env', 'surroundings')

# 外景用到的材质（贴图都来自校园贴图库，颜色乘数会生成 textures/tinted/ 下的染色副本）
_EXTRA = {
    'tile_beige': ('facade_tile', 2.0, (1.0, 0.9, 0.76), 0.7, 0, 'solid'),
    'tile_pink': ('facade_tile', 2.0, (1.0, 0.85, 0.82), 0.7, 0, 'solid'),
    'tile_gray': ('facade_tile', 2.0, (0.84, 0.86, 0.88), 0.7, 0, 'solid'),
    'tile_white': ('facade_tile', 2.0, (1.0, 1.0, 1.0), 0.7, 0, 'solid'),
    'tile_yellow': ('facade_tile', 2.0, (1.0, 0.93, 0.68), 0.7, 0, 'solid'),
    'plinth': ('stone_wall', 3.0, (0.78, 0.72, 0.66), 0.9, 0, 'solid'),
    'band_white': ('plaster', 4.0, (1.06, 1.06, 1.04), 0.85, 0, 'solid'),
    'band_gray': ('plaster', 4.0, (0.62, 0.64, 0.68), 0.85, 0, 'solid'),
    'band_red': ('plaster', 4.0, (0.82, 0.4, 0.34), 0.85, 0, 'solid'),
    'band_blue': ('plaster', 4.0, (0.5, 0.62, 0.78), 0.85, 0, 'solid'),
    'win_dark': (None, 1, (0.17, 0.21, 0.27), 0.12, 0.35, 'solid'),
    'cage': ('metal', 2.0, (0.62, 0.64, 0.66), 0.45, 0.6, 'solid'),
    'ac_white': (None, 1, (0.9, 0.9, 0.87), 0.6, 0, 'solid'),
    'tank_blue': (None, 1, (0.26, 0.46, 0.74), 0.5, 0.2, 'solid'),
    'solar': (None, 1, (0.1, 0.12, 0.17), 0.2, 0.5, 'solid'),
    'roof_red': ('roof_tile', 2.0, (1.3, 0.72, 0.6), 0.8, 0, 'solid'),
    'walk': ('paving', 2.0, (1.02, 0.97, 0.9), 0.85, 0, 'solid'),
    'curb': ('concrete', 2.0, (1.05, 1.05, 1.05), 0.9, 0, 'solid'),
    'ground_far': ('concrete', 6.0, (0.8, 0.8, 0.78), 0.95, 0, 'solid'),
    'lane_white': (None, 1, (0.9, 0.9, 0.88), 0.8, 0, 'solid'),
    'lane_yellow': (None, 1, (0.93, 0.74, 0.22), 0.8, 0, 'solid'),
    'pole': ('metal', 2.0, (0.62, 0.64, 0.68), 0.4, 0.6, 'solid'),
    'lamp_lens': (None, 1, (0.93, 0.93, 0.86), 0.3, 0, 'solid'),
    'soil_dark': ('soil', 2.0, (0.8, 0.75, 0.7), 1.0, 0, 'solid'),
    'sign_red': (None, 1, (0.74, 0.13, 0.11), 0.55, 0, 'solid'),
    'sign_blue': (None, 1, (0.13, 0.32, 0.68), 0.55, 0, 'solid'),
    'sign_green': (None, 1, (0.1, 0.48, 0.3), 0.55, 0, 'solid'),
    'sign_yellow': (None, 1, (0.95, 0.76, 0.18), 0.55, 0, 'solid'),
    'sign_orange': (None, 1, (0.93, 0.48, 0.13), 0.55, 0, 'solid'),
    'sign_white': (None, 1, (0.94, 0.94, 0.92), 0.55, 0, 'solid'),
    'sign_dark': (None, 1, (0.16, 0.17, 0.2), 0.55, 0, 'solid'),
    'txt_white': (None, 1, (1.0, 1.0, 1.0), 0.5, 0, 'solid'),
    'txt_yellow': (None, 1, (1.0, 0.88, 0.3), 0.5, 0, 'solid'),
    'txt_red': (None, 1, (0.78, 0.1, 0.1), 0.5, 0, 'solid'),
    'txt_dark': (None, 1, (0.14, 0.14, 0.16), 0.5, 0, 'solid'),
}
L._MDEF.update(_EXTRA)

M = L.mat
box = A.box

MODELS = {}
META = {}


def model(fn):
    MODELS[fn.__name__] = fn
    return fn


# ================================================================ 立面构件（facade 抽象：法线沿 z 或 x）

class Face:
    """一面外墙：axis='z' 时墙面平行于 x 轴、法线朝 sign*z；axis='x' 时墙面平行于 z 轴、法线朝 sign*x。
    u 沿墙面水平方向，d 沿法线（0 = 墙面，正值往外）。"""

    def __init__(self, axis, plane, sign):
        self.axis, self.plane, self.sign = axis, plane, sign

    def box(self, acc, u0, u1, y0, y1, d0, d1, m, skip=()):
        a, b = self.plane + self.sign * d0, self.plane + self.sign * d1
        lo, hi = min(a, b), max(a, b)
        if self.axis == 'z':
            box(acc, u0, y0, lo, u1, y1, hi, M(m), skip)
        else:
            box(acc, lo, y0, u0, hi, y1, u1, M(m), skip)

    def quad(self, acc, u0, u1, y0, y1, d, m):
        """朝外的单面片。"""
        p = self.plane + self.sign * d
        if self.axis == 'z':
            pts = [(u0, y0, p), (u1, y0, p), (u1, y1, p), (u0, y1, p)]
            if self.sign < 0:
                pts.reverse()
        else:
            pts = [(p, y0, u0), (p, y1, u0), (p, y1, u1), (p, y0, u1)]
            if self.sign < 0:
                pts.reverse()
        A.poly(acc, pts, M(m))

    def point(self, u, y, d):
        p = self.plane + self.sign * d
        return (u, y, p) if self.axis == 'z' else (p, y, u)

    def normal(self):
        return (0, self.sign) if self.axis == 'z' else (self.sign, 0)


def _win(acc, wins, f, u, y0, w, h, cage=False, kind='res', frame='frame'):
    """窗：白色窗框（凸出墙面 4 cm）+ 深色玻璃 + 窗台；cage = 不锈钢防盗窗笼。窗户中心记进 wins（夜里亮灯用）。"""
    f.box(acc, u - w / 2 - 0.07, u + w / 2 + 0.07, y0 - 0.07, y0 + h + 0.07, 0.0, 0.04, frame, skip=('-y',))
    f.quad(acc, u - w / 2, u + w / 2, y0, y0 + h, 0.05, 'win_dark')
    f.box(acc, u - w / 2 - 0.12, u + w / 2 + 0.12, y0 - 0.12, y0 - 0.04, 0.0, 0.12, 'band_white')
    # 中梃
    f.box(acc, u - 0.025, u + 0.025, y0, y0 + h, 0.04, 0.07, frame)
    if cage:
        dep = 0.28
        f.box(acc, u - w / 2 - 0.08, u + w / 2 + 0.08, y0 - 0.1, y0 - 0.06, 0.04, dep, 'cage')
        f.box(acc, u - w / 2 - 0.08, u + w / 2 + 0.08, y0 + h + 0.06, y0 + h + 0.1, 0.04, dep, 'cage')
        n = max(3, int(w / 0.22))
        for k in range(n + 1):
            uu = u - w / 2 - 0.06 + (w + 0.12) * k / n
            f.box(acc, uu - 0.012, uu + 0.012, y0 - 0.06, y0 + h + 0.06, dep - 0.025, dep, 'cage', skip=('-y', '+y'))
        for side in (-1, 1):
            uu = u + side * (w / 2 + 0.06)
            f.box(acc, uu - 0.012, uu + 0.012, y0 - 0.06, y0 + h + 0.06, 0.04, dep, 'cage', skip=('-y', '+y'))
    nx, nz = f.normal()
    c = f.point(u, y0 + h / 2, 0.06)
    wins.append([round(c[0], 3), round(c[1], 3), round(c[2], 3), nx, nz, round(w, 2), round(h, 2), kind])


def _ac(acc, f, u, y):
    """空调外机：挂在墙上的白盒子 + 托架。"""
    f.box(acc, u - 0.42, u + 0.42, y, y + 0.56, 0.06, 0.36, 'ac_white')
    f.quad(acc, u - 0.08, u + 0.32, y + 0.08, y + 0.48, 0.361, 'sign_dark')
    f.box(acc, u - 0.4, u + 0.4, y - 0.05, y, 0.0, 0.4, 'cage')


def _balcony(acc, wins, f, u0, u1, y, fh, p, rail='band_white', glass_rail=False):
    """封闭阳台（下半实心栏板、上半玻璃窗）；glass_rail = 开敞阳台、玻璃栏杆。"""
    f.box(acc, u0, u1, y - 0.14, y + 0.02, 0.0, p, rail)                                  # 楼板
    if glass_rail:
        f.box(acc, u0, u1, y + 0.02, y + 1.05, p - 0.06, p, 'win_dark', skip=('-y',))
        f.box(acc, u0, u1, y + 1.0, y + 1.08, p - 0.08, p + 0.02, 'frame')
        f.quad(acc, u0 + 0.3, u1 - 0.3, y + 0.15, y + fh - 0.35, 0.05, 'win_dark')
        nx, nz = f.normal()
        c = f.point((u0 + u1) / 2, y + fh / 2 - 0.1, 0.06)
        wins.append([round(c[0], 3), round(c[1], 3), round(c[2], 3), nx, nz, round(u1 - u0 - 0.6, 2), round(fh - 0.5, 2), 'res'])
        return
    f.box(acc, u0, u1, y + 0.02, y + 0.95, p - 0.12, p, rail, skip=('-y',))                   # 栏板
    for uu, s in ((u0, 1), (u1, -1)):
        lo, hi = (uu, uu + 0.12) if s > 0 else (uu - 0.12, uu)
        f.box(acc, lo, hi, y + 0.02, y + 0.95, 0.0, p - 0.12, rail, skip=('-y',))
    gy0, gy1 = y + 0.95, y + fh - 0.3
    f.quad(acc, u0 + 0.05, u1 - 0.05, gy0, gy1, p - 0.06, 'win_dark')
    n = max(2, int((u1 - u0) / 1.2))
    for k in range(n + 1):
        uu = u0 + 0.05 + (u1 - u0 - 0.1) * k / n
        f.box(acc, uu - 0.03, uu + 0.03, gy0, gy1, p - 0.08, p - 0.03, 'frame', skip=('-y', '+y'))
    f.box(acc, u0, u1, gy1, y + fh - 0.14, p - 0.1, p, rail)
    nx, nz = f.normal()
    c = f.point((u0 + u1) / 2, (gy0 + gy1) / 2, p - 0.05)
    wins.append([round(c[0], 3), round(c[1], 3), round(c[2], 3), nx, nz, round(u1 - u0 - 0.2, 2), round(gy1 - gy0, 2), 'res'])


def _solar(acc, x, z, y):
    """屋顶太阳能热水器：斜放的深色集热管面板 + 白色水箱 + 支架，面板朝正面（-z，摆放后朝南）。"""
    w, d, hgt = 1.9, 1.3, 1.0
    A.poly(acc, [(x - w / 2, y + 0.2, z - d / 2), (x - w / 2, y + hgt, z + d / 2), (x + w / 2, y + hgt, z + d / 2), (x + w / 2, y + 0.2, z - d / 2)], M('solar'))
    box(acc, x - w / 2 - 0.05, y + hgt - 0.05, z + d / 2 - 0.02, x + w / 2 + 0.05, y + hgt + 0.32, z + d / 2 + 0.4, M('ac_white'))
    for sx in (-1, 1):
        box(acc, x + sx * (w / 2) - 0.03, y, z + d / 2 + 0.24, x + sx * (w / 2) + 0.03, y + hgt, z + d / 2 + 0.3, M('cage'))
        box(acc, x + sx * (w / 2) - 0.03, y, z - d / 2, x + sx * (w / 2) + 0.03, y + 0.2, z - d / 2 + 0.06, M('cage'))


def _tank(acc, x, z, y, r=0.7, h=1.4):
    for sx in (-1, 1):
        box(acc, x + sx * r * 0.6 - 0.05, y, z - r, x + sx * r * 0.6 + 0.05, y + 0.4, z + r, M('cage'))
    A.cyl(acc, x, z, r, y + 0.4, y + 0.4 + h, M('tank_blue'), seg=12)


def _parapet(acc, x0, z0, x1, z1, y, h=0.9, t=0.22, m='band_white'):
    box(acc, x0 - 0.05, y, z0 - 0.05, x1 + 0.05, y + h, z0 + t, M(m))
    box(acc, x0 - 0.05, y, z1 - t, x1 + 0.05, y + h, z1 + 0.05, M(m))
    box(acc, x0 - 0.05, y, z0 + t, x0 + t, y + h, z1 - t, M(m))
    box(acc, x1 - t, y, z0 + t, x1 + 0.05, y + h, z1 - t, M(m))


# ================================================================ 居民楼

def _residential(acc, wins, L_, D, floors, fh, units, wall, band, roof='flat', glass_rail=False, seed=0, plinth_h=0.9):
    """多层住宅：一梯两户 × units 个单元。正面（-z）是南向阳台，背面（+z）是楼梯间、厨卫小窗和单元门。"""
    rng = random.Random(seed)
    x0, x1, z0, z1 = -L_ / 2, L_ / 2, -D / 2, D / 2
    H = floors * fh + plinth_h
    box(acc, x0, 0, z0, x1, plinth_h, z1, M('plinth'))
    box(acc, x0, plinth_h, z0, x1, H, z1, M(wall), skip=('-y',))
    front, back = Face('z', z0, -1), Face('z', z1, 1)
    west, east = Face('x', x0, -1), Face('x', x1, 1)
    uw = L_ / units
    for k in range(1, floors + 1):  # 楼层腰线
        y = plinth_h + k * fh
        for f in (front, back):
            f.box(acc, x0 - 0.04, x1 + 0.04, y - 0.1, y + 0.02, 0.0, 0.06, band)
    for ui in range(units):
        ux0 = x0 + ui * uw
        cx = ux0 + uw / 2
        for fl in range(floors):
            y = plinth_h + fl * fh
            # 正面：两户各一个阳台 + 一扇卧室窗
            for side in (-1, 1):
                bc = cx + side * uw * 0.27
                bw = uw * 0.26
                _balcony(acc, wins, front, bc - bw / 2, bc + bw / 2, y, fh, 1.25, rail=band, glass_rail=glass_rail)
                _win(acc, wins, front, cx + side * uw * 0.06, y + 0.95, 1.2, 1.45, cage=fl < 2)
                if rng.random() < 0.7:
                    _ac(acc, front, cx + side * uw * 0.45, y + 0.35)
            # 背面：厨房、卫生间小窗（低层带防盗窗）
            for side in (-1, 1):
                _win(acc, wins, back, cx + side * uw * 0.2, y + 1.0, 1.2, 1.3, cage=fl < 3)
                _win(acc, wins, back, cx + side * uw * 0.38, y + 1.3, 0.7, 0.9, cage=fl < 3)
                if rng.random() < 0.5:
                    _ac(acc, back, cx + side * uw * 0.29, y + 0.3)
        # 楼梯间：竖向凸出 + 半层错开的窗
        back.box(acc, cx - 1.4, cx + 1.4, plinth_h, H + 0.6, 0.0, 0.35, wall)
        for fl in range(floors):
            y = plinth_h + fl * fh + fh * 0.5
            _win(acc, wins, Face('z', z1 + 0.35, 1), cx, y + 0.35, 1.0, 1.1, kind='stair')
        # 单元门 + 雨棚
        sf = Face('z', z1 + 0.35, 1)
        sf.quad(acc, cx - 0.75, cx + 0.75, 0.0, 2.3, 0.02, 'sign_dark')
        sf.box(acc, cx - 1.3, cx + 1.3, 2.5, 2.65, 0.0, 1.2, 'band_gray')
        sf.box(acc, cx - 0.5, cx + 0.5, 2.7, 3.0, 0.0, 0.04, 'sign_red')
    # 山墙小窗
    for f, u in ((west, 0.0), (east, 0.0)):
        for fl in range(floors):
            y = plinth_h + fl * fh
            _win(acc, wins, f, u - D * 0.22, y + 1.0, 0.9, 1.3)
    # 屋顶
    if roof == 'flat':
        box(acc, x0 + 0.2, H - 0.02, z0 + 0.2, x1 - 0.2, H + 0.02, z1 - 0.2, M('roof'), skip=('-y',))
        _parapet(acc, x0, z0, x1, z1, H, 0.9, m=band)
        for ui in range(units):
            cx = x0 + ui * uw + uw / 2
            box(acc, cx - 1.6, H, z1 - 3.2, cx + 1.6, H + 2.6, z1 + 0.35, M(wall))  # 楼梯出屋面
            box(acc, cx - 1.75, H + 2.6, z1 - 3.35, cx + 1.75, H + 2.75, z1 + 0.5, M(band))
            _tank(acc, cx, z1 - 1.6, H + 2.75, 0.6, 1.2)
            for k in range(rng.randint(2, 4)):
                sx = x0 + ui * uw + 1.6 + k * 2.4
                if abs(sx - cx) < 2.4:
                    continue
                _solar(acc, sx, z0 + 2.6 + (k % 2) * 2.2, H + 0.02)
    else:
        rh = D * 0.32
        e = 0.6  # 出檐
        ya = H + 0.1
        pts_n = [(x0 - e, ya, z0 - e), (x1 + e, ya, z0 - e), (x1 + e, ya + rh, 0.0), (x0 - e, ya + rh, 0.0)]
        pts_s = [(x0 - e, ya + rh, 0.0), (x1 + e, ya + rh, 0.0), (x1 + e, ya, z1 + e), (x0 - e, ya, z1 + e)]
        A.poly2(acc, pts_n, M('roof_red'), d=0.12)
        A.poly2(acc, pts_s, M('roof_red'), d=0.12)
        for xx in (x0, x1):
            A.poly2(acc, [(xx, H, z0), (xx, H, z1), (xx, ya + rh - 0.1, 0.0)], M(wall), d=0.01)
        box(acc, x0 - e, ya + rh - 0.05, -0.18, x1 + e, ya + rh + 0.18, 0.18, M('roof_red'))
        box(acc, x0, H - 0.25, z0 - 0.3, x1, H + 0.1, z1 + 0.3, M(band))
    return H


@model
def res_a(acc, wins, meta):
    """6 层砖混住宅（三个单元、米黄面砖、平屋顶上太阳能热水器和水箱）。"""
    meta['height'] = _residential(acc, wins, 48.0, 11.0, 6, 2.9, 3, 'tile_beige', 'band_white', seed=11)


@model
def res_b(acc, wins, meta):
    """7 层老小区（两个单元、粉白面砖、红瓦坡屋顶）。"""
    meta['height'] = _residential(acc, wins, 36.0, 12.0, 7, 2.9, 2, 'tile_pink', 'band_white', roof='pitched', seed=12)


@model
def res_c(acc, wins, meta):
    """11 层小高层（灰白面砖、开敞玻璃栏杆阳台、电梯机房）。"""
    h = _residential(acc, wins, 30.0, 14.0, 11, 3.0, 2, 'tile_gray', 'band_blue', glass_rail=True, seed=13, plinth_h=1.2)
    # 屋顶构架
    box(acc, -15.0, h + 0.9, -7.1, 15.0, h + 1.3, -6.7, M('band_blue'))
    for x in (-15.0, -5.0, 5.0, 15.0):
        box(acc, x - 0.2, h + 0.9, -7.1, x + 0.2, h + 3.2, -6.7, M('band_blue'))
    box(acc, -15.2, h + 3.0, -7.2, 15.2, h + 3.4, -6.6, M('band_white'))
    meta['height'] = h + 4.4


@model
def tower_a(acc, wins, meta):
    """26 层点式高层（中景、远景用）：白色面砖、红色竖向色带，顶部构架，屋顶航空障碍灯。"""
    _tower(acc, wins, meta, 22.0, 20.0, 26, 'tile_white', 'band_red', 5)


@model
def tower_b(acc, wins, meta):
    """18 层板式高层（中景、远景用）：米黄面砖、灰色竖向色带。"""
    _tower(acc, wins, meta, 30.0, 15.0, 18, 'tile_beige', 'band_gray', 7)


def _tower(acc, wins, meta, W, D, floors, wall, accent, n_win):
    fh, base = 3.0, 4.5
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    H = base + floors * fh
    box(acc, x0 - 1.5, 0, z0 - 1.5, x1 + 1.5, base, z1 + 1.5, M('tile_gray'))
    box(acc, x0, base, z0, x1, H, z1, M(wall), skip=('-y',))
    faces = [(Face('z', z0, -1), x0, x1), (Face('z', z1, 1), x0, x1), (Face('x', x0, -1), z0, z1), (Face('x', x1, 1), z0, z1)]
    for f, a, b in faces:
        f.quad(acc, a + 0.3, b - 0.3, 0.4, base - 0.6, 1.52, 'win_dark')
        span = b - a
        n = n_win if f.axis == 'z' else max(3, int(n_win * D / W))
        for fl in range(floors):
            y = base + fl * fh
            f.box(acc, a - 0.03, b + 0.03, y - 0.06, y + 0.06, 0.0, 0.05, 'band_gray')
            for k in range(n):
                u = a + span * (k + 0.5) / n
                ww = min(2.4, span / n - 1.4)
                f.quad(acc, u - ww / 2, u + ww / 2, y + 0.8, y + 2.4, 0.03, 'win_dark')
                nx, nz = f.normal()
                c = f.point(u, y + 1.6, 0.04)
                wins.append([round(c[0], 3), round(c[1], 3), round(c[2], 3), nx, nz, round(ww, 2), 1.6, 'res'])
        # 竖向色带
        for u in (a + span * (n // 2) / n, a + span * (n // 2 + 1) / n):
            f.box(acc, u - 0.35, u + 0.35, base, H + 1.0, 0.0, 0.3, accent if f.axis == 'z' else 'band_gray')
    box(acc, x0 + 0.2, H, z0 + 0.2, x1 - 0.2, H + 0.02, z1 - 0.2, M('roof'))
    _parapet(acc, x0, z0, x1, z1, H, 1.2, m='band_white')
    box(acc, -4, H, -3.5, 4, H + 4.5, 3.5, M(wall))
    for f_x in (x0, x1):
        box(acc, f_x - 0.25, H, z0, f_x + 0.25, H + 6.0, z0 + 0.5, M('band_gray'))
        box(acc, f_x - 0.25, H, z1 - 0.5, f_x + 0.25, H + 6.0, z1, M('band_gray'))
    box(acc, x0 - 0.25, H + 5.6, z0, x1 + 0.25, H + 6.0, z0 + 0.5, M('band_gray'))
    box(acc, x0 - 0.25, H + 5.6, z1 - 0.5, x1 + 0.25, H + 6.0, z1, M('band_gray'))
    meta['height'] = H + 6.0
    meta['beacons'] = [[x0 + 0.2, H + 6.15, z0 + 0.25], [x1 - 0.2, H + 6.15, z1 - 0.25], [0.0, H + 4.65, 0.0]]


# ================================================================ 沿街商住楼

SHOPS = {
    'shops_a': {'L': 40.0, 'D': 12.0, 'floors': 2, 'wall': 'tile_beige', 'band': 'band_red',
                'names': [('文具店', 'sign_red', 'txt_yellow', True), ('早餐', 'sign_orange', 'txt_white', False),
                          ('打印复印', 'sign_blue', 'txt_white', True), ('便利店', 'sign_green', 'txt_white', True),
                          ('兰州拉面', 'sign_white', 'txt_red', False), ('水果店', 'sign_yellow', 'txt_red', False)]},
    'shops_b': {'L': 32.0, 'D': 10.0, 'floors': 1, 'wall': 'tile_white', 'band': 'band_gray',
                'names': [('奶茶', 'sign_dark', 'txt_yellow', True), ('网吧', 'sign_blue', 'txt_white', True),
                          ('麻辣烫', 'sign_red', 'txt_white', False), ('书店', 'sign_green', 'txt_white', False),
                          ('理发店', 'sign_white', 'txt_dark', False)]},
    'shops_c': {'L': 36.0, 'D': 12.0, 'floors': 2, 'wall': 'tile_yellow', 'band': 'band_white',
                'names': [('药店', 'sign_green', 'txt_white', True), ('包子铺', 'sign_orange', 'txt_white', False),
                          ('眼镜店', 'sign_blue', 'txt_white', False), ('快递驿站', 'sign_yellow', 'txt_dark', False),
                          ('炸鸡汉堡', 'sign_red', 'txt_yellow', True)],
                'billboard': '学海书城'},
    'shops_d': {'L': 16.0, 'D': 10.0, 'floors': 1, 'wall': 'tile_pink', 'band': 'band_white',
                'names': [('烧烤', 'sign_red', 'txt_yellow', False), ('超市', 'sign_green', 'txt_white', True),
                          ('维修', 'sign_blue', 'txt_white', False)]},
}


def _text(coll, s, pos, size, mat_key):
    """招牌字：平面字形（不挤出、曲线精度低），朝 -z。A.text_mesh 的挤出字一个汉字上千个面，外景用不起。"""
    if not os.path.exists(A.FONT):
        return
    cu = bpy.data.curves.new('txt', 'FONT')
    cu.font = bpy.data.fonts.load(A.FONT, check_existing=True)
    cu.body = s
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.resolution_u = 2
    ob = bpy.data.objects.new('txt_' + s, cu)
    coll.objects.link(ob)
    ob.location = A.P(*pos)
    ob.rotation_euler = (math.pi / 2, 0, math.pi)
    ob.data.materials.append(M(mat_key))
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob)
    mo = bpy.data.objects.new('sign_' + s, me)
    mo.matrix_world = ob.matrix_world
    coll.objects.link(mo)
    bpy.data.objects.remove(ob)


def _shops(acc, wins, coll, spec, seed):
    """底层一排小店（门头招牌、玻璃门面或卷帘门），上面是住户（带防盗窗、空调外机），正面朝 -z。"""
    rng = random.Random(seed)
    L_, D, floors = spec['L'], spec['D'], spec['floors']
    names = spec['names']
    gh, fh = 4.2, 3.0
    x0, x1, z0, z1 = -L_ / 2, L_ / 2, -D / 2, D / 2
    H = gh + floors * fh
    box(acc, x0, 0, z0, x1, gh, z1, M('tile_gray'))
    box(acc, x0, gh, z0, x1, H, z1, M(spec['wall']), skip=('-y',))
    front, back = Face('z', z0, -1), Face('z', z1, 1)
    bays = len(names)
    bw = L_ / bays
    for i, (name, sign_m, txt_m, open_) in enumerate(names):
        u0, u1 = x0 + i * bw, x0 + (i + 1) * bw
        cu = (u0 + u1) / 2
        front.box(acc, u0, u0 + 0.35, 0, gh, 0.0, 0.08, 'plinth')  # 壁柱
        if open_:
            front.quad(acc, u0 + 0.5, u1 - 0.15, 0.25, 3.0, 0.04, 'win_dark')
            front.box(acc, u0 + 0.45, u1 - 0.1, 3.0, 3.1, 0.0, 0.08, 'frame')
            for uu in (u0 + 0.5 + (u1 - u0 - 0.65) * t for t in (0.0, 0.33, 0.66, 1.0)):
                front.box(acc, uu - 0.04, uu + 0.04, 0.25, 3.0, 0.0, 0.07, 'frame')
            nx, nz = front.normal()
            c = front.point(cu + 0.17, 1.62, 0.06)
            wins.append([round(c[0], 3), round(c[1], 3), round(c[2], 3), nx, nz, round(u1 - u0 - 0.7, 2), 2.7, 'shop'])
        else:
            front.quad(acc, u0 + 0.5, u1 - 0.15, 0.0, 3.0, 0.03, 'shutter')
            front.box(acc, u0 + 0.4, u1 - 0.05, 3.0, 3.25, 0.0, 0.3, 'metal_dark')
        # 门头招牌
        front.box(acc, u0 + 0.38, u1 + (0.0 if i == bays - 1 else -0.02), 3.25, 4.15, 0.0, 0.3, sign_m)
        _text(coll, name, front.point(cu + 0.17, 3.7, 0.31), 0.7, txt_m)
        if rng.random() < 0.4 and not open_:
            front.box(acc, u0 + 0.5, u1 - 0.15, 3.05, 3.12, 0.0, 1.1, 'awning')
    front.box(acc, x1 - 0.35, x1, 0, gh, 0.0, 0.08, 'plinth')
    front.box(acc, x0 - 0.05, x1 + 0.05, gh - 0.05, gh + 0.15, 0.0, 0.45, spec['band'])
    nwin = int(L_ / 3.4)
    for fl in range(floors):
        y = gh + fl * fh
        for k in range(nwin):
            u = x0 + L_ * (k + 0.5) / nwin
            _win(acc, wins, front, u, y + 0.9, 1.4, 1.5, cage=True)
            if rng.random() < 0.45:
                _ac(acc, front, u + 1.35, y + 0.25)
            _win(acc, wins, back, u, y + 0.9, 1.2, 1.4, cage=fl == 0)
        front.box(acc, x0 - 0.03, x1 + 0.03, y + fh - 0.1, y + fh + 0.02, 0.0, 0.06, spec['band'])
    for k in range(int(L_ / 6)):
        back.quad(acc, x0 + 1 + k * 6, x0 + 3 + k * 6, 0.0, 2.4, 0.03, 'shutter')
    box(acc, x0 + 0.2, H - 0.02, z0 + 0.2, x1 - 0.2, H + 0.02, z1 - 0.2, M('roof'), skip=('-y',))
    _parapet(acc, x0, z0, x1, z1, H, 0.8, m=spec['band'])
    for k in range(rng.randint(2, 3)):
        _tank(acc, x0 + 4 + k * 9.5, z1 - 2.0, H, 0.55, 1.1)
    top = H + 0.8
    if spec.get('billboard'):
        bb = spec['billboard']
        bw2 = len(bb) * 2.2 + 2
        for sx in (-bw2 / 2 + 1, bw2 / 2 - 1):
            box(acc, sx - 0.1, H, -1.0, sx + 0.1, H + 5.6, -0.8, M('cage'))
        box(acc, -bw2 / 2, H + 2.6, -1.2, bw2 / 2, H + 5.6, -1.0, M('sign_red'))
        _text(coll, bb, (0.0, H + 4.1, -1.22), 2.0, 'txt_white')
        top = H + 5.6
    return top


def _shops_model(name):
    def fn(acc, wins, meta):
        meta['height'] = _shops(acc, wins, bpy.context.scene.collection, SHOPS[name], seed=sum(map(ord, name)))
    fn.__name__ = name
    fn.__doc__ = '沿街商住楼：%s' % '、'.join(n[0] for n in SHOPS[name]['names'])
    return fn


for _n in SHOPS:
    MODELS[_n] = _shops_model(_n)


# ================================================================ 路灯、行道树

@model
def street_lamp(acc, wins, meta):
    """单臂路灯：灯杆在原点，灯臂朝 +x 伸出 2.2 m，灯头底面是灯罩（夜里 Godot 在这里加发光面和聚光灯）。"""
    box(acc, -0.22, 0, -0.22, 0.22, 0.5, 0.22, M('concrete'))
    A.cyl(acc, 0, 0, 0.11, 0.5, 4.0, M('pole'), seg=10, cap_bot=False)
    A.cyl(acc, 0, 0, 0.08, 4.0, 8.3, M('pole'), seg=10, cap_bot=False)
    box(acc, -0.06, 8.05, -0.05, 1.7, 8.16, 0.05, M('pole'))
    A.obox(acc, 0.6, 0.0, 1.3, 0.06, 7.6, 7.66, 0.0, M('pole'))
    box(acc, 1.3, 7.93, -0.2, 2.35, 8.2, 0.2, M('pole'))
    A.poly(acc, [(1.36, 7.92, -0.16), (2.3, 7.92, -0.16), (2.3, 7.92, 0.16), (1.36, 7.92, 0.16)], M('lamp_lens'))
    meta['height'] = 8.3
    meta['head'] = [1.83, 7.9, 0.0]
    meta['head_size'] = [0.94, 0.32]


def _street_tree(acc, seed, species, scale):
    for x0, z0, x1, z1 in ((-0.7, -0.7, 0.7, -0.6), (-0.7, 0.6, 0.7, 0.7), (-0.7, -0.6, -0.6, 0.6), (0.6, -0.6, 0.7, 0.6)):
        box(acc, x0, 0, z0, x1, 0.08, z1, M('curb'))
    box(acc, -0.6, 0, -0.6, 0.6, 0.04, 0.6, M('soil_dark'), skip=('-y',))
    A.add_tree(acc, None, 0.0, 0.0, 0.0, scale=scale, seed=seed, species=species)


@model
def street_tree_a(acc, wins, meta):
    """行道树（圆冠，香樟一类），带树池。"""
    _street_tree(acc, 41, 'oak', 0.95)
    meta['height'] = 7.5


@model
def street_tree_b(acc, wins, meta):
    """行道树（浅色叶，悬铃木一类），带树池。"""
    _street_tree(acc, 52, 'birch', 0.9)
    meta['height'] = 7.2


# ================================================================ 地面与路网

def _sub(r, c):
    """矩形 r 减去矩形 c，返回剩下的矩形列表。"""
    x0, z0, x1, z1 = r
    cx0, cz0, cx1, cz1 = c
    if cx0 >= x1 or cx1 <= x0 or cz0 >= z1 or cz1 <= z0:
        return [r]
    out = []
    if cz0 > z0:
        out.append((x0, z0, x1, cz0))
    if cz1 < z1:
        out.append((x0, cz1, x1, z1))
    mz0, mz1 = max(z0, cz0), min(z1, cz1)
    if cx0 > x0:
        out.append((x0, mz0, cx0, mz1))
    if cx1 < x1:
        out.append((cx1, mz0, x1, mz1))
    return [o for o in out if o[2] - o[0] > 0.01 and o[3] - o[1] > 0.01]


def _sub_all(rects, cutters):
    for c in cutters:
        nxt = []
        for r in rects:
            nxt += _sub(r, c)
        rects = nxt
    return rects


def _rect(axis, a, b, c0, c1):
    return (a, c0, b, c1) if axis == 'x' else (c0, a, c1, b)


def _intervals_minus(a, b, cuts):
    segs = [(a, b)]
    for c0, c1 in cuts:
        nxt = []
        for s0, s1 in segs:
            if c1 <= s0 or c0 >= s1:
                nxt.append((s0, s1))
                continue
            if c0 > s0:
                nxt.append((s0, c0))
            if c1 < s1:
                nxt.append((c1, s1))
        segs = nxt
    return [s for s in segs if s[1] - s[0] > 0.5]


def _strip(acc, axis, a, b, c0, c1, y, m):
    """路面标线：贴在路面上方的单面片。"""
    x0, z0, x1, z1 = _rect(axis, a, b, c0, c1)
    A.poly(acc, [(x0, y, z0), (x0, y, z1), (x1, y, z1), (x1, y, z0)], M(m))


@model
def ground(acc, wins, meta):
    """整片外景地面：远处铺地、市政道路（沥青、标线、斑马线）、人行道（带路缘石）、绿化带、街角小游园。"""
    cfg = CFG
    gx0, gz0, gx1, gz1 = cfg['ground']['box']
    gy, ry, wh = cfg['ground']['y'], cfg['road_y'], cfg['walk_h']
    cut = [tuple(c) for c in cfg['campus_cut']]
    A.poly(acc, [(gx0, gy, gz0), (gx0, gy, gz1), (gx1, gy, gz1), (gx1, gy, gz0)], M('ground_far'))
    roads = cfg['roads']
    # 车行道：先铺的优先，后面的减去前面的
    carr = []
    for r in roads:
        rect = _rect(r['axis'], r['from'], r['to'], r['c'][0], r['c'][1])
        for piece in _sub_all([rect], carr + cut):
            box(acc, piece[0], gy - 0.02, piece[1], piece[2], ry, piece[3], M('asphalt'), skip=('-y',))
        carr.append(rect)
    # 人行道
    walks = []
    for r in roads:
        for w0, w1 in r.get('walk', []):
            rect = _rect(r['axis'], r['from'], r['to'], w0, w1)
            for piece in _sub_all([rect], carr + cut + walks):
                x0, z0, x1, z1 = piece
                box(acc, x0, gy - 0.02, z0, x1, wh, z1, M('curb'), skip=('-y', '+y'))
                A.poly(acc, [(x0, wh, z0), (x0, wh, z1), (x1, wh, z1), (x1, wh, z0)], M('walk'))
            walks.append(rect)
    # 绿化带、小游园
    for lot in cfg.get('lots', []):
        mk = 'grass' if lot['mat'] in ('grass', 'park') else lot['mat']
        for piece in _sub_all([tuple(lot['box'])], carr + walks):
            x0, z0, x1, z1 = piece
            box(acc, x0, gy - 0.02, z0, x1, wh - 0.02, z1, M('curb'), skip=('-y', '+y'))
            A.poly(acc, [(x0, wh - 0.02, z0), (x0, wh - 0.02, z1), (x1, wh - 0.02, z1), (x1, wh - 0.02, z0)], M(mk))
    park = cfg.get('park')
    if park:
        px0, pz0, px1, pz1 = park['box']
        # 园路（比草地高 3 cm）
        for x0, z0, x1, z1 in ((px0, pz0 + 4.2, px1, pz0 + 5.8), (px0 + 20.5, pz0, px0 + 22.0, pz1 - 0.3)):
            box(acc, x0, wh - 0.02, z0, x1, wh + 0.01, z1, M('walk'), skip=('-y',))
        for bx in (px0 + 10, px0 + 31):
            box(acc, bx - 0.9, wh, pz0 + 3.5, bx + 0.9, wh + 0.45, pz0 + 3.95, M('wood'))
    # 标线：在和别的车行道相交的地方、斑马线上断开
    my = ry + 0.012
    crossings = cfg.get('crossings', [])
    for r in roads:
        ax, c0, c1 = r['axis'], r['c'][0], r['c'][1]
        cuts = []
        for o in roads:
            if o is r or o['axis'] == ax:
                continue
            if o['from'] <= c0 and o['to'] >= c1:
                cuts.append((o['c'][0] - 1.5, o['c'][1] + 1.5))
            elif o['from'] <= c1 and o['to'] >= c0:  # 支路接到这条路上（T 字路口）
                cuts.append((o['c'][0] - 1.0, o['c'][1] + 1.0))
        for cr in crossings:
            if cr['axis'] == ax and abs(cr['c'][0] - c0) < 0.1:
                cuts.append((cr['at'][0] - 0.6, cr['at'][1] + 0.6))
        segs = _intervals_minus(r['from'], r['to'], cuts)
        mid = (c0 + c1) / 2
        lanes = r.get('lanes', 2)
        for s0, s1 in segs:
            if lanes == 1:
                t = s0 + 1.0
                while t + 3.0 < s1:
                    _strip(acc, ax, t, t + 3.0, mid - 0.075, mid + 0.075, my, 'lane_white')
                    t += 7.0
                continue
            for off in (-0.2, 0.2):
                _strip(acc, ax, s0, s1, mid + off - 0.075, mid + off + 0.075, my, 'lane_yellow')
            for e in (c0 + 0.45, c1 - 0.45):
                _strip(acc, ax, s0, s1, e - 0.075, e + 0.075, my, 'lane_white')
            for lane in (c0 + (mid - c0) / 2, mid + (c1 - mid) / 2):
                t = s0 + 1.0
                while t + 2.0 < s1:
                    _strip(acc, ax, t, t + 2.0, lane - 0.075, lane + 0.075, my, 'lane_white')
                    t += 6.0
    for cr in crossings:
        # axis 是道路走向；斑马线横跨道路（c 范围），宽度方向是 at
        a0, a1 = cr['at']
        c0, c1 = cr['c']
        t = c0 + 0.5
        while t + 0.5 <= c1 - 0.3:
            _strip(acc, cr['axis'], a0, a1, t, t + 0.5, my, 'lane_white')
            t += 1.0
    meta['height'] = 0.0


# ================================================================ 主流程

def _join_texts(main):
    texts = [o for o in bpy.context.scene.collection.objects if o.name.startswith('sign_') and o.type == 'MESH']
    if not texts or main is None:
        return
    bpy.ops.object.select_all(action='DESELECT')
    for o in texts:
        o.select_set(True)
    main.select_set(True)
    bpy.context.view_layer.objects.active = main
    bpy.ops.object.join()


def _bbox(acc):
    xs = [v[0] for v in acc.verts]
    ys = [v[1] for v in acc.verts]  # Blender 坐标：y = -游戏 z，z = 游戏 y - GROUND_Y
    zs = [v[2] for v in acc.verts]
    return [round(min(xs), 2), round(min(zs), 2), round(-max(ys), 2),
            round(max(xs), 2), round(max(zs), 2), round(-min(ys), 2)]


CFG = {}


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    only = [a for a in argv if a in MODELS]
    for a in argv:
        if a not in MODELS:
            print('没有这个资源: %s（可选：%s）' % (a, ' '.join(MODELS)))
            sys.exit(1)
    CFG.update(json.load(open(CFG_PATH, encoding='utf-8')))
    meta_all = json.load(open(META_PATH, encoding='utf-8')) if (only and os.path.exists(META_PATH)) else {}
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, fn in MODELS.items():
        if only and name not in only:
            continue
        L.reset_scene()
        acc = L.MeshAcc()
        wins, meta = [], {}
        fn(acc, wins, meta)
        bb = _bbox(acc)
        ob = acc.build(name, bpy.context.scene.collection)
        _join_texts(ob)
        L.export_gltf(os.path.join(OUT_DIR, name + '.gltf'))
        meta['doc'] = (fn.__doc__ or '').strip()
        meta['height'] = round(meta.get('height', 0.0), 2)
        meta['aabb'] = bb
        if wins:
            meta['windows'] = wins
        meta_all[name] = meta
        print('OK %-14s %7d 面  窗 %4d  aabb %s' % (name, L.tri_count(), len(wins), bb))
    with open(META_PATH, 'w', encoding='utf-8') as fp:
        fp.write('{\n')
        keys = sorted(meta_all)
        for i, k in enumerate(keys):
            fp.write(' %s: %s%s\n' % (json.dumps(k), json.dumps(meta_all[k], ensure_ascii=False), ',' if i < len(keys) - 1 else ''))
        fp.write('}\n')


if __name__ == '__main__':
    main()
