"""安全出口指示牌贴图（原创绘制，按国内常见灯箱样式：绿底、白框、"<"形粗箭头、白门里走出来的绿色小人、黑体"安全出口"、宽体"EXIT"）。

版面按常见灯箱的比例量好写成表（单位：牌子 414 × 177）：箭头朝左的一张是 箭头 | 门和人 | 文字，朝右的图形左右镜像（文字不镜像）。
人是实心绿色、整个在白门里：圆头和身体分开，身体是前倾的豆形，前手往前平伸、后手往后下摆，前腿抬起小腿竖直、后腿往后斜蹬。
门在下面靠前的墙角切一个斜角（门开着的样子），门底边压在白框上。

输出 assets/props/signs/exit_sign_left.png（箭头朝左）
     assets/props/signs/exit_sign_right.png（箭头朝右）
     assets/props/signs/exit_sign_none.png（不带箭头，挂在门正上方：门和人 | 文字）
贴图宽高比和 ExitSign 面板一致。
用法: python3 -I tools/make_exit_sign_texture.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/props/signs"
FALLBACK_FONT = ROOT / "assets/library/fonts/fzjt_cu_yuan.ttf"
# 有系统黑体 / 粗体无衬线就用（灯箱上的字是黑体），没有就退回素材库的粗圆
CN_FONTS = [("/System/Library/Fonts/STHeiti Medium.ttc", 1)]
EN_FONTS = [("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 0), ("/System/Library/Fonts/Helvetica.ttc", 1)]

# 版面单位：牌子 414 × 177
UW, UH = 414.0, 177.0
H = 800
W = round(H * UW / UH)
GREEN = (0, 146, 69)
WHITE = (255, 255, 255)
SS = 2  # 先画两倍大再缩小，边缘平滑

# ---- 版面（箭头朝左那张）----
BORDER = (13, 14, 401, 162)  # 白框外沿 x0, y0, x1, y1
BORDER_T = 7
ARROW = [(46, 87.5), (72, 63), (100, 63), (82, 80), (138, 80), (138, 95), (82, 95), (100, 112), (72, 112)]
DOOR = [(159, 27), (240, 27), (240, 158), (167, 158), (159, 146)]
# 人（往左走）：头、身体轮廓、四肢（折线 + 粗细）
HEAD = (191.5, 48.2, 7.8)
TORSO = [(187, 66), (190, 62.5), (195, 60.5), (202, 60.5), (208, 62.5), (214, 69), (218, 80), (219.5, 92), (217, 100),
         (210, 104), (200, 105), (195, 99), (190, 89), (187, 78), (186.5, 70)]
LIMBS = [
    ([(188, 67), (178, 82), (161, 84.5)], 7.0),  # 前手：往下再往前平伸
    ([(206, 64), (220, 71.5), (232, 88)], 6.6),  # 后手：往后下摆
    ([(202, 104), (190.5, 113), (190.5, 141.5)], 9.8),  # 前腿：大腿往前下，小腿竖直
    ([(204, 104), (208.5, 112), (226.5, 139.5)], 9.8),  # 后腿：往后斜蹬
]
# 文字：每个字的框（字形墨迹贴满框）
CN_BOXES = [(258, 50, 284, 99), (291, 50, 318, 99), (326, 50, 350, 99), (361, 50, 381, 99)]
EN_BOXES = [(259, 112, 284, 127), (295, 112, 325, 127), (336, 112, 343, 127), (351, 112, 381, 127)]
TEXT_X = (258, 381)
# 不带箭头的那张：门和人往左挪到箭头的位置，文字放大铺到右边
NONE_PICT_DX = -95
NONE_TEXT_X = (178, 381)
NONE_TEXT_SY = 1.15


def _font(cands, size: int) -> ImageFont.FreeTypeFont:
    for path, index in cands:
        if Path(path).exists():
            return ImageFont.truetype(path, size, index=index)
    return ImageFont.truetype(str(FALLBACK_FONT), size)


class Canvas:
    def __init__(self, mirror: bool) -> None:
        self.k = H * SS / UH
        self.mirror = mirror
        self.img = Image.new("RGB", (W * SS, H * SS), GREEN)
        self.d = ImageDraw.Draw(self.img)

    def p(self, x: float, y: float, dx: float = 0.0) -> tuple[float, float]:
        x += dx
        if self.mirror:
            x = UW - x
        return (x * self.k, y * self.k)

    def rect(self, x0, y0, x1, y1) -> None:
        a, b = self.p(x0, y0), self.p(x1, y1)
        self.d.rectangle([min(a[0], b[0]), a[1], max(a[0], b[0]), b[1]], fill=WHITE)

    def poly(self, pts, color, dx: float = 0.0) -> None:
        self.d.polygon([self.p(x, y, dx) for x, y in pts], fill=color)

    def limb(self, pts, width: float, color, dx: float = 0.0) -> None:
        q = [self.p(x, y, dx) for x, y in pts]
        wpx = width * self.k
        self.d.line(q, fill=color, width=round(wpx), joint="curve")
        r = wpx / 2
        for x, y in q:
            self.d.ellipse([x - r, y - r, x + r, y + r], fill=color)

    def glyph(self, ch: str, fonts, box, bold: float) -> None:
        """一个字按墨迹贴满 box（box 是不镜像的最终位置）"""
        f = _font(fonts, 400)
        stroke = round(400 * bold)
        l, t, r, b = f.getbbox(ch, stroke_width=stroke)
        g = Image.new("L", (r - l + 8, b - t + 8), 0)
        ImageDraw.Draw(g).text((4 - l, 4 - t), ch, font=f, fill=255, stroke_width=stroke, stroke_fill=255)
        g = g.crop(g.getbbox())
        x0, y0, x1, y1 = (round(v * self.k) for v in box)
        g = g.resize((x1 - x0, y1 - y0), Image.LANCZOS)
        self.img.paste(WHITE, (x0, y0), g)

    def text(self, x_range, sy: float = 1.0) -> None:
        """"安全出口 / EXIT"铺到 x_range（单位坐标，按朝左那张的位置；镜像时整块搬到对称位置，字序不变）"""
        a, b = x_range
        if self.mirror:
            a, b = UW - b, UW - a
        sx = (b - a) / (TEXT_X[1] - TEXT_X[0])
        cy = (CN_BOXES[0][1] + EN_BOXES[0][3]) / 2

        def fit(bx):
            return (a + (bx[0] - TEXT_X[0]) * sx, cy + (bx[1] - cy) * sy, a + (bx[2] - TEXT_X[0]) * sx, cy + (bx[3] - cy) * sy)
        for ch, bx in zip("安全出口", CN_BOXES):
            self.glyph(ch, CN_FONTS, fit(bx), 0.03)
        for ch, bx in zip("EXIT", EN_BOXES):
            self.glyph(ch, EN_FONTS, fit(bx), 0.0)


def _pictogram(c: Canvas, dx: float = 0.0) -> None:
    c.poly(DOOR, WHITE, dx)
    hx, hy, hr = HEAD
    x, y = c.p(hx, hy, dx)
    r = hr * c.k
    c.d.ellipse([x - r, y - r, x + r, y + r], fill=GREEN)
    c.poly(TORSO, GREEN, dx)
    for pts, width in LIMBS:
        c.limb(pts, width, GREEN, dx)


def make(facing: int) -> Image.Image:
    c = Canvas(mirror=facing > 0)
    x0, y0, x1, y1 = BORDER
    t = BORDER_T
    for r in [(x0, y0, x1, y0 + t), (x0, y1 - t, x1, y1), (x0, y0, x0 + t, y1), (x1 - t, y0, x1, y1)]:
        c.rect(*r)
    if facing == 0:
        _pictogram(c, NONE_PICT_DX)
        c.text(NONE_TEXT_X, NONE_TEXT_SY)
    else:
        c.poly(ARROW, WHITE)
        _pictogram(c)
        c.text(TEXT_X)
    return c.img.resize((W, H), Image.LANCZOS)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    make(-1).save(OUT / "exit_sign_left.png")
    make(1).save(OUT / "exit_sign_right.png")
    make(0).save(OUT / "exit_sign_none.png")
    print("OK", OUT, W, H)


if __name__ == "__main__":
    main()
