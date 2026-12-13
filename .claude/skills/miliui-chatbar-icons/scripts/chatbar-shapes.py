#!/usr/bin/env python3
"""MiliUI_ChatBar 樣式用的形狀貼圖（斜切塊、六角、光暈）。

    cd AddOns/MiliUI_ChatBar/Media && python3 ../../../.claude/skills/miliui-chatbar-icons/scripts/chatbar-shapes.py

全部是灰階白圖，遊戲裡用 SetVertexColor 上色。幾何常數要跟 Styles.lua 對齊：
    SLANT   斜率（上緣往右推的量 ÷ 高度）
    GLOW_*  光暈貼圖往外留的邊、左右端片的寬度（都是 ÷ 形狀高度）
    HEX_*   六角光暈往外留的邊
"""
import math
from PIL import Image, ImageDraw, ImageFilter

SS = 8            # 超取樣倍數
H = 64            # 形狀高度（px）

SLANT = 0.32
GLOW_PAD = 0.5    # 光暈貼圖上下左右各多留的邊 ÷ 高度
GLOW_IN = 0.72    # 端片往形狀裡面吃進去的量 ÷ 高度（斜邊 0.32 ＋ 模糊收斂 0.40）
GLOW_SIGMA = 0.12 # 模糊半徑 ÷ 高度
HEX_PAD = 0.25    # 六角光暈四周多留的邊 ÷ 六角高度
HEX_SIGMA = 0.07


def save(img, name):
    """一律存 8-bit RGBA：灰階 PNG 遊戲載不載得動沒驗過（見 wow-png-shrink 技能）。"""
    img.convert("RGBA").save(name, optimize=True)


def shade_column(h):
    """直向的亮度曲線：頂端一道高光，往下壓暗（乘上按鈕色之後就是緞面感）。"""
    col = []
    for y in range(h):
        t = y / (h - 1)
        if t < 0.10:
            v = 1.0
        else:
            v = 0.95 - 0.25 * ((t - 0.10) / 0.90)
        col.append(int(round(v * 255)))
    return col


def shaded(mask):
    """mask（L）→ 帶直向亮度的白圖（LA）。"""
    w, h = mask.size
    col = shade_column(h)
    lum = Image.new("L", (w, h))
    px = lum.load()
    for y in range(h):
        for x in range(w):
            px[x, y] = col[y]
    return Image.merge("LA", (lum, mask))


def slant_caps():
    """左端蓋（直角在右下的三角）與右端蓋（直角在左上）。寬度在遊戲裡拉成 高度 × SLANT。"""
    w = 32
    big = Image.new("L", (w * SS, H * SS), 0)
    ImageDraw.Draw(big).polygon([(0, H * SS), (w * SS, 0), (w * SS, H * SS)], fill=255)
    left = big.resize((w, H), Image.LANCZOS)
    save(shaded(left), "shape-slant-l.png")

    big = Image.new("L", (w * SS, H * SS), 0)
    ImageDraw.Draw(big).polygon([(0, 0), (w * SS, 0), (0, H * SS)], fill=255)
    right = big.resize((w, H), Image.LANCZOS)
    save(shaded(right), "shape-slant-r.png")

    save(shaded(Image.new("L", (8, H), 255)), "shape-slant-m.png")


def slant_glow():
    """斜切塊的光暈：左端片＋中段一條（右端片＝左端片上下左右都翻，形狀是點對稱的）。"""
    pad = int(H * GLOW_PAD)
    length = H * 8
    canvas = Image.new("L", (length + pad * 2, H + pad * 2), 0)
    dx = H * SLANT
    ImageDraw.Draw(canvas).polygon(
        [(pad + dx, pad), (pad + length + dx, pad), (pad + length, pad + H), (pad, pad + H)], fill=255)
    canvas = canvas.filter(ImageFilter.GaussianBlur(H * GLOW_SIGMA))
    lw = pad + int(round(H * GLOW_IN))
    left = canvas.crop((0, 0, lw, H + pad * 2))
    white = Image.new("L", left.size, 255)
    save(Image.merge("LA", (white, left)), "shape-slant-glow-l.png")
    cx = canvas.size[0] // 2
    mid = canvas.crop((cx, 0, cx + 8, H + pad * 2))
    save(Image.merge("LA", (Image.new("L", mid.size, 255), mid)), "shape-slant-glow-m.png")
    print("slant glow piece:", left.size, "mid:", mid.size)


def hex_points(cx, cy, r):
    return [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in range(-90, 270, 60)]


def hexes():
    """尖頂六角：寬 ÷ 高 ＝ √3/2。畫布就是外接矩形，遊戲裡照這個比例擺。"""
    hh = 128
    hw = int(round(hh * math.sqrt(3) / 2))   # 111
    big = Image.new("L", (hw * SS, hh * SS), 0)
    ImageDraw.Draw(big).polygon(hex_points(hw * SS / 2, hh * SS / 2, hh * SS / 2), fill=255)
    mask = big.resize((hw, hh), Image.LANCZOS)
    save(shaded(mask), "shape-hex.png")

    pad = int(hh * HEX_PAD)
    canvas = Image.new("L", (hw + pad * 2, hh + pad * 2), 0)
    ImageDraw.Draw(canvas).polygon(hex_points(pad + hw / 2, pad + hh / 2, hh / 2), fill=255)
    canvas = canvas.filter(ImageFilter.GaussianBlur(hh * HEX_SIGMA))
    save(Image.merge("LA", (Image.new("L", canvas.size, 255), canvas)), "shape-hex-glow.png")
    print("hex:", mask.size, "glow:", canvas.size)


if __name__ == "__main__":
    slant_caps()
    slant_glow()
    hexes()
