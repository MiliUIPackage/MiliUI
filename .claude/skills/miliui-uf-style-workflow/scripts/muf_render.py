"""把 muf_dump.lua 的輸出畫成「樣式 × 單位」的對照圖（淺色、暗色背景各一張，上下接在一起）。

    python3 muf_render.py dump.json <插件的 Media 資料夾> out.png [--castbar]

畫的全是 dump 裡的實際數字：框架矩形（白色虛線）、條、頭像（圓形／圓相）、墨跡、文字（含 box 底板）、
有開的光環列（照 growth 釘在正確的角）、玩家框掛在下方的魔力小條／資源條。
紫色外圈＝驅散光暈／滑鼠框會框住的範圍，**是遊戲裡 Core/UnitFrame.lua 的 BodyBounds 算出來的**（dump 的 bodies）。
玩家框會分四列：只有能量條／＋魔力小條（元素薩）／＋資源條（增強薩）／三條都有。
--castbar：施法條的範圍畫成黃色虛線（看它唱法時蓋住哪一段）。
"""
import json
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

Z = 2                                   # 畫布放大倍率（1 UI 單位 = 2 像素）
FONT = "/System/Library/Fonts/STHeiti Medium.ttc"
INK = (14, 14, 16)
ACCENT = (184, 38, 30)
HP_COL = {"player": (63, 199, 235), "pet": (90, 180, 90), "party": (245, 140, 186)}
HOSTILE = (199, 31, 26)
GLOW = (170, 90, 255)
NAMES = {"player": "米利", "target": "目標名稱", "focus": "專注目標", "pet": "寵物", "party": "隊友",
         "boss": "首領", "targettarget": "目標的目標", "focustarget": "專注的目標", "pettarget": "寵物的目標",
         "partytarget": "隊友的目標", "bosstarget": "首領的目標", "targettargettarget": "目目目"}
CASES = [("none", "只有能量條"), ("mana", "＋魔力小條（元素薩）"), ("cp", "＋資源條（增強薩）"), ("both", "三條都有")]

_tex = {}
MEDIA = "."


def tex(path):
    name = path.replace("\\", "/").split("/")[-1]
    if "." not in name:
        name += ".png"
    if name not in _tex:
        _tex[name] = Image.open(f"{MEDIA}/{name}").convert("RGBA")
    return _tex[name]


def tint(img, rgb, a=1.0):
    out = Image.new("RGBA", img.size, tuple(rgb) + (255,))
    out.putalpha(img.getchannel("A").point(lambda v: int(v * a)))
    return out


def font(size):
    return ImageFont.truetype(FONT, max(6, int(round(size * Z))))


def text_of(pattern, unit):
    """把標籤換成假資料；狀態文字（gray_if…）活著時不顯示"""
    if "gray_if" in pattern:
        return None
    name = NAMES.get(unit, unit)
    s = pattern.replace("[difficulty:level][difficulty:classification] [name]", "90 " + name)
    s = s.replace("[difficulty:level][difficulty:classification]", "90")
    for k in ("[name]", "[firstname]", "[fullname]", "[surname]"):
        s = s.replace(k, name)
    s = s.replace("[perchp]", "72").replace("[curhp]", "143萬").replace("[level]", "90")
    s = s.replace("[curpp]", "8萬").replace("[perpp]", "80")
    while "[" in s and "]" in s:
        a, b = s.index("["), s.index("]")
        s = s[:a] + s[b + 1:]
    s = s.replace("||", "|").strip()
    return s or None


def draw_text(canvas, x, y, w, h, s, size, jh, jv, color=(255, 255, 255), box=False):
    d = ImageDraw.Draw(canvas)
    if box:
        d.rectangle([x, y, x + w - 1, y + h - 1], fill=(0, 0, 0, 160), outline=(0, 0, 0, 255))
    f = font(size)
    bb = d.textbbox((0, 0), s, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    X = {"LEFT": x, "RIGHT": x + w - tw, "CENTER": x + (w - tw) / 2}.get(jh or "LEFT", x)
    Y = {"TOP": y, "BOTTOM": y + h - th}.get(jv, y + (h - th) / 2)
    for ox, oy in ((1, 1), (1, 0), (0, 1), (-1, 0), (0, -1)):
        d.text((X + ox - bb[0], Y + oy - bb[1]), s, font=f, fill=(0, 0, 0, 230))
    d.text((X - bb[0], Y - bb[1]), s, font=f, fill=tuple(color) + (255,))


def dashed_rect(d, x1, y1, x2, y2, col):
    for i in range(int(x1), int(x2), 8):
        d.line([i, y1, min(i + 4, x2), y1], fill=col)
        d.line([i, y2, min(i + 4, x2), y2], fill=col)
    for i in range(int(y1), int(y2), 8):
        d.line([x1, i, x1, min(i + 4, y2)], fill=col)
        d.line([x2, i, x2, min(i + 4, y2)], fill=col)


def aura_row(d, P, a):
    """光環列：growth 前兩個字母是水平方向、後兩個是垂直；x/y 釘的是起點那個角（同 Elements/Auras.lua）"""
    if not (a and a.get("enabled")):
        return
    g = a.get("growth", "LRBT")
    w, h, sp = a.get("w", 20), a.get("h", 20), a.get("spacing", 1)
    n = int(min(a.get("perRow", 8), 6))
    for i in range(n):
        x = a["x"] + i * (w + sp) if g[:2] == "LR" else a["x"] - (i + 1) * w - i * sp
        y = a["y"] + h if g[2:] == "BT" else a["y"]
        X, Y = P(x, y)
        d.rectangle([X, Y, X + w * Z, Y + h * Z], fill=(120, 40, 160, 255), outline=(0, 0, 0, 255))


def frame(canvas, ox, oy, r, case="none", castbar=False):
    """ox, oy：框 TOPLEFT 在畫布上的像素位置。座標 y 往下為負（同 MUF 元件座標）"""
    P = lambda x, y: (ox + x * Z, oy - y * Z)
    f, unit = r["frame"], r["unit"]
    d = ImageDraw.Draw(canvas)
    # 1. 墨跡（最底層）
    ink = r.get("ink")
    if ink:
        for lay in ink["layers"]:
            im = tex(lay["file"]).resize((max(1, int(ink["w"] * Z)), max(1, int(ink["h"] * Z))), Image.LANCZOS)
            if ink.get("flip"):
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            x, y = P(ink["left"], ink["top"])
            canvas.alpha_composite(tint(im, ACCENT if lay.get("color") == "accent" else INK, 0.92), (int(x), int(y)))
    # 2. 光暈範圍（遊戲的 BodyBounds）
    body = (r.get("bodies") or {}).get(case)
    if body:
        gl = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        x1, y1 = P(body["l"], body["t"]); x2, y2 = P(body["r"], body["b"])
        ImageDraw.Draw(gl).rectangle([x1 - 5 * Z, y1 - 5 * Z, x2 + 5 * Z, y2 + 5 * Z], fill=GLOW + (150,))
        gl = gl.filter(ImageFilter.GaussianBlur(3 * Z))
        hole = Image.new("L", canvas.size, 255)
        ImageDraw.Draw(hole).rectangle([x1, y1, x2, y2], fill=0)
        gl.putalpha(Image.fromarray(np.minimum(np.asarray(gl.getchannel("A")), np.asarray(hole))))
        canvas.alpha_composite(gl)
    # 3～4. 條與頭像：照元件層級由下往上疊（同遊戲；經典的頭像夾在血條底（bgLevel 2）與填充（4）之間）
    def bar_bg(e):
        x1, y1 = P(e["x1"], e["y1"]); x2, y2 = P(e["x2"], e["y2"])
        d.rectangle([x1, y1, x2 - 1, y2 - 1], fill=(12, 12, 14, 255))

    def bar_fill(e, col, frac, segs=0):
        x1, y1 = P(e["x1"], e["y1"]); x2, y2 = P(e["x2"], e["y2"])
        d.rectangle([x1 + Z, y1 + Z, x1 + (x2 - x1) * frac - 1, y2 - 1 - Z], fill=tuple(col) + (255,))
        for k in range(1, segs):
            xx = x1 + (x2 - x1) * k / segs
            d.line([xx, y1, xx, y2], fill=(0, 0, 0, 255), width=Z)
        d.rectangle([x1, y1, x2 - 1, y2 - 1], outline=(0, 0, 0, 255), width=1)

    def bar(e, col, frac, segs=0):
        bar_bg(e)
        bar_fill(e, col, frac, segs)

    def portrait(p):
        x1, y1 = P(p["x"], p["y"]); x2, y2 = P(p["x"] + p["w"], p["y"] - p["h"])
        if p.get("shape") == "circle":
            d.ellipse([x1, y1, x2, y2], fill=(70, 66, 80, 255))
            d.ellipse([x1 + (x2 - x1) * .3, y1 + (y2 - y1) * .18, x2 - (x2 - x1) * .3, y1 + (y2 - y1) * .6], fill=(150, 140, 160, 255))
        else:
            # 方形頭像畫成半透明（經典的 3D 模型墊在條底下，條的填充要看得到）
            d.rectangle([x1, y1, x2, y2], fill=(70, 66, 80, 200), outline=(0, 0, 0, 255) if p.get("border") else None)
        if p.get("ring") == "enso":
            R = min(p["w"], p["h"]) / 2
            half = R / 0.70
            cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
            im = tex("ink-enso.png").resize((int(2 * half * Z), int(2 * half * Z)), Image.LANCZOS)
            if p.get("ringFlip"):
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            X, Y = P(cx - half, cy + half)
            canvas.alpha_composite(tint(im, INK), (int(X), int(Y)))

    rect = lambda e: {"x1": e["x"], "y1": e["y"], "x2": e["x"] + e["w"], "y2": e["y"] - e["h"]}
    mp, hp, p = r.get("mpbar"), r["hpbar"], r.get("portrait")
    layers = []                                   # (層級, 先後, 畫法)
    if mp and mp.get("enabled", True) is not False:
        layers.append((mp.get("level", 0), 0, lambda: bar(rect(mp), (40, 110, 230), 0.8)))
    if p and p.get("enabled", True) is not False:
        layers.append((p.get("level", 3), 1, lambda: portrait(p)))
    hcol = HP_COL.get(unit, HOSTILE)
    layers.append((hp.get("bgLevel", hp.get("level", 4)), 0, lambda: bar_bg(rect(hp))))
    layers.append((hp.get("level", 4), 2, lambda: bar_fill(rect(hp), hcol, 0.72)))
    for _, _, fn in sorted(layers, key=lambda t: (t[0], t[1])):
        fn()
    below = r.get("below") or {}
    if case in ("mana", "both") and below.get("manabar"):
        bar(below["manabar"], (60, 120, 255), 0.55)
    if case in ("cp", "both") and below.get("classpower"):
        bar(below["classpower"], (240, 160, 40), 0.6, segs=5)
    # 5. 文字（框層文字是框座標；條的文字相對條的 TOPLEFT）
    def texts(lst, bx, by):
        for t in lst or []:
            s = text_of(t.get("pattern", ""), unit)
            if s and t.get("enabled", True) is not False:
                x, y = P(bx + t["x"], by + t["y"])
                draw_text(canvas, x, y, t["w"] * Z, t["h"] * Z, s, t.get("size") or 12, t.get("justifyH"),
                          t.get("justifyV"), (217, 217, 217) if t.get("color") else (255, 255, 255), t.get("box"))
    texts(r.get("texts"), 0, 0)
    texts(hp.get("texts"), hp["x"], hp["y"])
    # 6. 光環列（有開的）
    aura_row(d, P, r.get("debuffs"))
    aura_row(d, P, r.get("buffs"))
    # 7. 施法條範圍、框架矩形
    cb = r.get("castbar")
    if castbar and cb and cb.get("w"):
        x1, y1 = P(cb["x"], cb["y"]); x2, y2 = P(cb["x"] + cb["w"], cb["y"] - cb["h"])
        dashed_rect(d, x1, y1, x2, y2, (255, 220, 60, 220))
    x1, y1 = P(0, 0); x2, y2 = P(f["w"], -f["h"])
    dashed_rect(d, x1, y1, x2, y2, (255, 255, 255, 80))


def background(w, h, dark):
    r = np.random.default_rng(3)
    n = r.standard_normal((h // 8 + 2, w // 8 + 2))
    im = Image.fromarray(((n - n.min()) / (n.max() - n.min()) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(14)), np.float32) / 255
    base, var = (np.array([38, 40, 48]), np.array([30, 26, 34])) if dark else (np.array([150, 124, 162]), np.array([40, 30, 36]))
    return Image.fromarray(np.clip(base + (a[..., None] - 0.5) * var * 2, 0, 255).astype(np.uint8)).convert("RGBA")


def rows_of(recs):
    """單位列；玩家框拆成四種資源組合"""
    rows = []
    for u in dict.fromkeys(r["unit"] for r in recs):
        if u == "player":
            rows += [(u, c, f"player {label}") for c, label in CASES]
        else:
            rows.append((u, "none", u))
    return rows


def grid(recs, castbar):
    styles = list(dict.fromkeys(r["style"] for r in recs))
    rows = rows_of(recs)
    cw, lab = 340, 120
    rh = {}
    for u, c, _ in rows:
        h = max(r["frame"]["h"] for r in recs if r["unit"] == u)
        rh[(u, c)] = h + (110 if u == "player" else 90)
    W = int(Z * (lab + cw * len(styles)))
    H = int(Z * (40 + sum(rh.values())))
    for dark in (False, True):
        c = background(W, H, dark)
        d = ImageDraw.Draw(c)
        for j, s in enumerate(styles):
            d.text((Z * (lab + j * cw + 50), Z * 10), s, font=font(14), fill=(255, 255, 255, 255))
        y = 40
        for u, case, label in rows:
            d.text((Z * 6, Z * (y + 24)), label, font=font(9), fill=(235, 235, 235, 255))
            for j, s in enumerate(styles):
                r = next((x for x in recs if x["style"] == s and x["unit"] == u), None)
                if r:
                    frame(c, int(Z * (lab + j * cw + 60)), int(Z * (y + 50)), r, case, castbar)
            y += rh[(u, case)]
        yield c


def main():
    global MEDIA
    dump, MEDIA, out = sys.argv[1], sys.argv[2], sys.argv[3]
    imgs = list(grid(json.load(open(dump)), "--castbar" in sys.argv))
    img = Image.new("RGB", (imgs[0].width, imgs[0].height * 2))
    img.paste(imgs[0], (0, 0))
    img.paste(imgs[1], (0, imgs[0].height))
    img.save(out)
    print(out, img.size)


if __name__ == "__main__":
    main()
