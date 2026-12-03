"""保安贴图：把素材库男老师（teacher1）的贴图换成保安制服配色，再加一撇小胡子。
用法：python3 -I tools/make_guard_texture.py
输出 assets/characters/guard/guard_albedo.png（之后跑 Godot --import 和 build_manifest.gd）。
贴图是平涂色块，按颜色替换：衬衫薄荷绿 → 藏青、裤子灰 → 深藏青、领口扣子灰蓝 → 近黑、鞋棕 → 黑。
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "assets/library/textures/unit/teacher/materials/tex_teacher01.png")
OUT = os.path.join(ROOT, "assets/characters/guard/guard_albedo.png")

# 原色 → 新色（容差内的像素整体平移到新色，保留原来的细微明暗差）
SWAPS = [
    ((192, 224, 209), (46, 60, 92)),   # 衬衫
    ((99, 97, 94), (30, 36, 54)),      # 裤子
    ((88, 103, 110), (18, 20, 26)),    # 领口、扣子、口袋笔
    ((86, 68, 57), (24, 24, 27)),      # 鞋
]
TOL = 22


def main() -> None:
    im = Image.open(SRC).convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            for src, dst in SWAPS:
                if abs(r - src[0]) + abs(g - src[1]) + abs(b - src[2]) <= TOL:
                    px[x, y] = (
                        max(0, min(255, dst[0] + r - src[0])),
                        max(0, min(255, dst[1] + g - src[1])),
                        max(0, min(255, dst[2] + b - src[2])),
                        a,
                    )
                    break
    # 小胡子：嘴（锯齿线，约 y=408）上方一撇浓密的八字胡（2048 贴图坐标）
    d = ImageDraw.Draw(im)
    brown = (40, 29, 20, 255)
    cx, top = 573, 368
    d.polygon([
        (cx, top + 10), (cx - 30, top), (cx - 62, top + 4), (cx - 86, top + 18), (cx - 96, top + 34),
        (cx - 70, top + 30), (cx - 40, top + 34), (cx - 12, top + 30), (cx, top + 24),
        (cx + 12, top + 30), (cx + 40, top + 34), (cx + 70, top + 30), (cx + 96, top + 34),
        (cx + 86, top + 18), (cx + 62, top + 4), (cx + 30, top),
    ], fill=brown)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    im.save(OUT)
    print("RESULT OK", OUT)


if __name__ == "__main__":
    main()
