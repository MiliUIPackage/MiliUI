#!/usr/bin/env python3
"""MiliUI_ChatBar 功能按鈕（骰／開怪倒數／重置副本）的卡通圖示。

每顆兩張圖，遊戲裡疊著畫：
  fn-<名>-tint.png  染色層：主體白、暗面 SHADE 灰。SetVertexColor 乘上按鈕色。
  fn-<名>-ink.png   固定層：墨色外框與細節（點數、錶面、指針），不染。

在 AddOns/MiliUI_ChatBar/Media/ 底下跑（相對檔名輸出）。需要 Pillow。
"""
from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 512            # 作畫解析度
OUT = 64           # 輸出邊長（畫面上約 13～30px，留 2 倍）
INK = (24, 20, 28)
IVORY = (245, 242, 235)
SHADE = 184        # 暗面＝按鈕色 × 0.72
OUTLINE = 34       # 外框粗細（作畫座標）


def mask():
    return Image.new("L", (S, S), 0)


def dilate(m, r):
    return m.filter(ImageFilter.MaxFilter(r * 2 + 1))


def shift(m, dx, dy):
    return ImageChops.offset(m, dx, dy)


def build(body, detail_alpha=None, detail_rgb=None, angle=0, scale=1.0, dy=0):
    """body：主體遮罩。detail_*：固定層上、主體範圍內的細節。回傳 (tint, ink)。

    scale／dy：轉完之後整顆縮放、上下挪（作畫座標）。三顆的主體底緣要落在差不多的高度
    （畫布的 88～91%），遊戲裡才會一起貼著色條、不會有哪一顆壓到條上。"""
    outline = dilate(body, OUTLINE)
    # 暗面：主體減掉往左上挪一點的自己，剩右下一道月牙
    lit = ImageChops.multiply(body, shift(body, -22, -30))
    # 染色層鋪滿整個剪影（外框底下也有），固定層蓋上去就不會有接縫
    tint_l = Image.composite(Image.new("L", (S, S), 255), Image.new("L", (S, S), SHADE), lit)
    ink_a = ImageChops.subtract(outline, body)
    ink_rgb = Image.new("RGB", (S, S), INK)   # 透明處也填墨色，縮圖時邊緣才不會滲白
    if detail_alpha is not None:
        ink_a = ImageChops.lighter(ink_a, detail_alpha)
        if detail_rgb is not None:
            ink_rgb = detail_rgb

    def fin(im, bg=0):
        if angle:
            im = im.rotate(angle, resample=Image.BICUBIC)
        if scale != 1.0 or dy:
            n = round(S * scale)
            canvas = Image.new(im.mode, (S, S), bg)
            canvas.paste(im.resize((n, n), Image.LANCZOS), ((S - n) // 2, (S - n) // 2 + dy))
            im = canvas
        return im.resize((OUT, OUT), Image.LANCZOS)

    tint = Image.merge("RGBA", [fin(tint_l)] * 3 + [fin(outline)])
    r, g, b = fin(ink_rgb, INK).split()
    ink = Image.merge("RGBA", [r, g, b, fin(ink_a)])
    return tint, ink


def roll():
    body = mask()
    ImageDraw.Draw(body).rounded_rectangle((96, 96, 416, 416), 64, fill=255)
    det = mask()
    d = ImageDraw.Draw(det)
    for x, y in ((172, 172), (328, 172), (250, 250), (172, 328), (328, 328)):
        d.ellipse((x - 40, y - 40, x + 40, y + 40), fill=255)
    return build(body, det, angle=12)


def pull():
    body = mask()
    d = ImageDraw.Draw(body)
    d.ellipse((92, 132, 420, 460), fill=255)                 # 錶殼
    d.rounded_rectangle((224, 58, 288, 150), 14, fill=255)   # 頂鈕
    det = mask()
    d = ImageDraw.Draw(det)
    d.ellipse((140, 180, 372, 412), fill=255)                # 錶面（含一圈墨框）
    rgb = Image.new("RGB", (S, S), INK)
    d = ImageDraw.Draw(rgb)
    d.ellipse((164, 204, 348, 388), fill=IVORY)
    d.line((256, 296, 256, 226), fill=INK, width=30)         # 分針
    d.line((256, 296, 312, 328), fill=INK, width=30)         # 時針
    d.ellipse((238, 278, 274, 314), fill=INK)
    # 錶殼加頂鈕比另外兩顆高，原尺寸底緣會到畫布的 96%，在遊戲裡壓到色條上 ⇒ 縮一點、往上提
    return build(body, det, rgb, angle=-10, scale=0.93, dy=-9)


def reset():
    body = mask()
    d = ImageDraw.Draw(body)
    d.arc((104, 112, 408, 416), -50, 205, fill=255, width=84)
    # 箭頭：接在弧的起點（右上），順時針方向往回指
    d.polygon([(250, 40), (250, 250), (118, 150)], fill=255)
    # 原尺寸箭頭的外框頂到畫布上緣被切掉一點 ⇒ 縮一點、往下放
    return build(body, scale=0.94, dy=6)


if __name__ == "__main__":
    for name, fn in (("roll", roll), ("pull", pull), ("reset", reset)):
        tint, ink = fn()
        tint.save(f"fn-{name}-tint.png", optimize=True)
        ink.save(f"fn-{name}-ink.png", optimize=True)
        print(name, "ok")
