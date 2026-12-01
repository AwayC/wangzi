"""按商品参考重绘无真实商标的包装图集。用带 Pillow 的 Python 运行。

用法：python make_shop_labels.py <输出目录> <支持中文的字体文件>
"""

import math
import sys
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFont

from shop_catalog import BACK, FRONT, LID, PRODUCTS, SWATCH_Y, SWATCHES


def illustration(draw, center, kind, product, ink, paper, scale=1.0):
    cx, cy = center

    def points(box):
        return tuple(round(n * scale + (cx if i % 2 == 0 else cy)) for i, n in enumerate(box))

    def ellipse(box, color):
        draw.ellipse(points(box), fill=color)

    def rounded(box, radius, color):
        draw.rounded_rectangle(points(box), radius * scale, fill=color)

    def line(box, color, width):
        draw.line(points(box), fill=color, width=max(1, round(width * scale)), joint="curve")

    def polygon(box, color):
        draw.polygon(points(box), fill=color)

    if kind == "water":
        polygon((-72, 39, -25, -37, -5, -12, 18, -49, 73, 39), ink)
        polygon((-36, -19, -25, -37, -14, -23, -25, -22), paper)
        polygon((2, -21, 18, -49, 40, -15, 19, -24), paper)
        for y in (24, 38, 52):
            line((-70, y, -37, y-4, -5, y, 26, y+4, 68, y), paper, 4)
    elif kind in ("tea", "soda"):
        ellipse((-52, -47, 50, 52), ink)
        if product.endswith("peach"):
            ellipse((-44, -35, 42, 47), "#f39885")
            line((2, -32, -7, 0, 5, 40), "#b75762", 4)
        elif product.endswith("cola"):
            for x, y, r in ((-22, -17, 9), (8, 15, 13), (20, -23, 6), (-22, 24, 6)):
                ellipse((x-r, y-r, x+r, y+r), paper)
        else:
            ellipse((-44, -38, 43, 43), paper)
            ellipse((-37, -31, 35, 36), "#f4bc51" if kind == "tea" else "#8cbb60")
            for i in range(8):
                a = i * math.pi / 4
                line((0, 2, 36*math.cos(a), 2+34*math.sin(a)), paper, 3)
        polygon((22, -34, 54, -61, 72, -46, 41, -28), "#527553")
    elif kind in ("chips", "rice", "biscuit"):
        for x, y in ((-29, 15), (27, 17), (0, -19)):
            color = "#79504b" if kind == "biscuit" else "#e4ad59"
            ellipse((x-36, y-25, x+36, y+25), ink)
            ellipse((x-34, y-26, x+34, y+20), color)
            for dx, dy in ((-18, 3), (-9, -11), (3, 8), (13, -9), (22, 1)):
                ellipse((x+dx-2, y+dy-2, x+dx+2, y+dy+2), paper)
    elif kind in ("latiao", "sausage"):
        for x, y in ((-45, 18), (-19, 4), (9, -8)):
            rounded((x, y, x+88, y+20), 8, ink if kind == "sausage" else "#d47146")
            line((x+9, y+5, x+74, y+5), paper, 2)
        line((37, -22, 48, -42, 61, -41), "#4d7857", 5)
    elif kind == "noodles":
        ellipse((-72, -30, 72, 36), "#9f694c")
        ellipse((-67, -26, 67, 31), "#d99050")
        for y in (-13, -4, 5, 14):
            line((-47, y, -26, y-5, -8, y+3, 15, y-4, 39, y, 53, y-3), "#ffdc8e", 4)
        for x, y in ((-30, -10), (19, 12), (39, -8)):
            rounded((x-8, y-5, x+8, y+6), 3, "#688357")
        polygon((-63, 19, 64, 19, 39, 56, -38, 56), ink)
        line((-61, 24, 61, 24), paper, 3)
        line((27, -9, 65, -53), ink, 5)
        line((35, -5, 78, -51), ink, 5)
    elif kind == "icecream":
        rounded((-9, 6, 9, 59), 6, "#dab079")
        rounded((-34, -47, 34, 24), 18, ink)
        rounded((-29, -43, 29, 11), 14, "#7c5546" if product.endswith("cocoa") else "#ee9db1")
        line((-22, -16, 0, -23, 22, -16), paper, 4)
    elif kind == "milk":
        polygon((-53, 29, -29, 12, -13, 20, 3, -46, 20, 14, 51, 0, 61, 25, 26, 47, -28, 44), "#fff9ec")
        for x, y, r in ((-35, -22, 7), (42, -27, 5), (58, -12, 4)):
            ellipse((x-r, y-r, x+r, y+r), "#fff9ec")


def make_atlas(product, index, font_file, output):
    name, kind, brand, title, size, base, light, _ = product
    ink = "#252b32"
    albedo = Image.new("RGB", (512, 512), base)
    draw = ImageDraw.Draw(albedo)

    def text(x, y, value, px, color=ink, anchor="mm"):
        draw.text((x, y), value, font=ImageFont.truetype(font_file, px), fill=color, anchor=anchor)

    x0, y0, x1, y1 = FRONT
    draw.rectangle((x0-5, y0-5, x1+5, y1+5), fill=light)
    if index % 2 == 0:
        draw.rounded_rectangle((93, 39, 229, 80), radius=19, fill=base)
        text(161, 59, brand, 26, "#ffffff")
        draw.polygon(((x0-5, 260), (x1+5, 229), (x1+5, y1+5), (x0-5, y1+5)), fill=base)
        text(161, 119, title, min(44, 208 // len(title)))
        illustration(draw, (161, 211), kind, name, ink, light, 0.83)
        text(161, 302, size, 22, "#ffffff")
    else:
        draw.rectangle((x0-5, y0-5, x1+5, 109), fill=base)
        draw.ellipse((101, 131, 221, 251), fill=base)
        text(161, 60, brand, 32, "#ffffff")
        illustration(draw, (161, 185), kind, name, ink, light, 0.66)
        text(161, 274, title, min(42, 210 // len(title)))
        text(161, 312, size, 20)

    # 细长物件的字标与包装只占正面中部，保证缩小后可读。
    if kind in ("pen", "eraser", "sausage"):
        draw.rectangle((x0-5, y0-5, x1+5, y1+5), fill=base)
        draw.rounded_rectangle((30, 97, 292, 260), radius=24, fill=light)
        text(161, 141, brand, 45)
        text(161, 211, size if kind == "pen" else title, min(49, 240 // max(1, len(title))))

    draw.rectangle((329, 7, 504, 349), fill=light)
    text(415, 55, brand, 27)
    text(415, 93, title, min(21, 144 // len(title)))
    text(415, 126, size, 18)
    for y, width in ((169, 114), (181, 130), (193, 87), (214, 124), (226, 108)):
        draw.line((351, y, 351+width, y), fill=base, width=2)
    x = 369
    for stripe in (2, 4, 1, 3, 3, 2, 1, 5, 2, 1, 4, 3, 2, 4, 1):
        draw.rectangle((x, 264, x+stripe, 296), fill=ink)
        x += stripe + 2

    lx, ly, rx, ry = LID
    draw.rectangle((lx-6, ly-6, rx+6, ry+6), fill=light)
    draw.ellipse((lx+3, ly+3, rx-3, ry-3), fill=base)
    text(85, 392, brand, 16, "#ffffff")
    illustration(draw, (85, 430), kind, name, ink, light, 0.52)
    text(85, 475, title, min(16, 102 // len(title)), "#ffffff")

    plastic = "#a6cbd8" if kind == "water" else "#bf8e61"
    liquid = "#a9d8e0" if kind == "water" else ("#ad6338" if name.endswith("lemon") else "#a06548")
    colors = (base, light, base, plastic, liquid, "#b9c1c6", "#404047", "#f1eee5")
    ao = Image.new("RGB", (512, 512), "#ffffff")
    ao_draw = ImageDraw.Draw(ao)
    for i, color in enumerate(colors):
        x = 193 + 41 * i
        draw.rectangle((x-14, SWATCH_Y-14, x+14, SWATCH_Y+14), fill=ImageColor.getrgb(color))
        if SWATCHES[i] in ("dark", "liquid"):
            ao_draw.rectangle((x-14, SWATCH_Y-14, x+14, SWATCH_Y+14), fill="#e0e0e0")
    for left, top, right, bottom in (FRONT, BACK):
        for distance in range(12):
            strength = 218 + distance * 3
            ao_draw.line((left, top+distance, right, top+distance), fill=(strength,)*3)
            ao_draw.line((left, bottom-distance, right, bottom-distance), fill=(strength,)*3)

    albedo.save(output / f"{name}_albedo.png")
    ao.save(output / f"{name}_ao.png")


if __name__ == "__main__":
    output = Path(sys.argv[1])
    output.mkdir(parents=True, exist_ok=True)
    for index, product in enumerate(PRODUCTS):
        make_atlas(product, index, sys.argv[2], output)
