"""MiliUI_UnitFrames 形狀樣式的遮罩與小圖（Media/shape-*.png）。全部是幾何、沒有亂數，跑幾次都一樣。

    python3 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py
    python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/shape-*.png --apply

端蓋遮罩（slant-end／pill-end）的用法：掛在條（或頭像、文字底板）的**一端**，大小＝端蓋的寬 × 條高，
SetTexture(檔, "CLAMPTOWHITE", "CLAMPTOWHITE") ⇒ 遮罩範圍外一律保留。兩端各掛一張（另一端用 SetTexCoord 翻），
兩張遮罩取交集就是整條的形狀 —— 條多長斜角／圓頭都不會被拉變形（一整張遮罩拉伸的話會）。
"""
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", "AddOns", "MiliUI_UnitFrames", "Media"))
SS = 8      # 超取樣倍率（邊緣抗鋸齒）


def save_alpha(a, name, size):
    """a：0..1 的覆蓋率（超取樣尺寸）→ 縮到 size、白色剪影＋alpha"""
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L").resize(size, Image.BOX)
    out = Image.new("RGBA", size, (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, name))
    print(name, size)


def slant_end():
    """「/」平行四邊形的**左端**：左上那個三角形透明。寬＝k·h（斜邊在端蓋裡從左下走到右上）。
    右端＝SetTexCoord(1, 0, 1, 0)（轉 180°）；鏡像的「\\」：左端 (0, 1, 1, 0)、右端 (1, 0, 0, 1)"""
    W, H = 64, 128
    y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
    keep = x / W >= 1 - y / H            # 斜邊右下方保留
    save_alpha(keep.astype(np.float32), "shape-slant-end.png", (W, H))


def pill_end():
    """膠囊的**左端**：半圓。寬＝h/2（半徑），圓心在端蓋右緣中點。右端＝SetTexCoord(1, 0, 0, 1)"""
    W, H = 64, 128
    y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
    keep = (x - W) ** 2 + (y - H / 2) ** 2 <= (H / 2) ** 2
    keep |= x >= W
    save_alpha(keep.astype(np.float32), "shape-pill-end.png", (W, H))


def segmask(den):
    """分格的 REPEAT 遮罩（同 MiliUI_CooldownManager 的 segmask）：左邊不透明、右端 1/den 透明。
    遮罩寬＝一格的節距（格寬＋格距），SetTexture(檔, "REPEAT", "CLAMPTOWHITE") 往右重複 ⇒ 每個節距挖掉同一截"""
    W, H = 256, 8
    a = np.ones((H, W), np.float32)
    a[:, int(round(W * (1 - 1 / den))):] = 0
    im = Image.fromarray((a * 255).astype(np.uint8), "L")
    out = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, f"shape-segmask-{den}.png"))
    print(f"shape-segmask-{den}.png", (W, H))


HEART = [".XX.XX.",
         "XXXXXXX",
         "XXXXXXX",
         ".XXXXX.",
         "..XXX..",
         "...X..."]


def heart():
    """像素愛心（白色剪影，遊戲裡上色）。每格放大 8 倍、最近點縮放：雙線性取樣下邊緣只糊半格"""
    n = 8
    a = np.zeros((len(HEART) * n, len(HEART[0]) * n), np.float32)
    for j, row in enumerate(HEART):
        for i, ch in enumerate(row):
            if ch == "X":
                a[j * n:(j + 1) * n, i * n:(i + 1) * n] = 1
    pad = np.zeros((a.shape[0] + 2 * n, a.shape[1] + 2 * n), np.float32)   # 四周留一格透明（邊緣取樣不拉線）
    pad[n:-n, n:-n] = a
    im = Image.fromarray((pad * 255).astype(np.uint8), "L")
    out = Image.new("RGBA", im.size, (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, "shape-heart.png"))
    print("shape-heart.png", im.size)


def soft_shadow():
    """柔和陰影（膠囊條、圓頭像底下）：黑色、模糊的**正圓**。圖的四邊各留 PAD 給模糊。
    遊戲裡三段拼：左半（tc 0..0.5）、中段（tc 0.5 那一欄拉伸）、右半（0.5..1），每段高＝元件高 × (1 ＋ 2·PAD)，
    左右兩段寬各＝那個高的一半 ⇒ 條多長圓頭都不變形；圓頭像就只用左右兩半（中段寬 0）。
    PAD 要跟 Core/Shapes.lua 的 SHADOW_PAD 同一個數"""
    from PIL import ImageDraw, ImageFilter
    W, H, PAD = 128, 128, 0.5
    big = Image.new("L", (W * 4, H * 4), 0)
    ih = H * 4 / (1 + 2 * PAD)
    pad = ih * PAD
    ImageDraw.Draw(big).rounded_rectangle([pad, pad, W * 4 - pad, H * 4 - pad], radius=ih / 2, fill=255)
    big = big.filter(ImageFilter.GaussianBlur(ih * 0.28))
    im = big.resize((W, H), Image.LANCZOS)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, "shape-shadow-soft.png"))
    print("shape-shadow-soft.png", (W, H), "PAD", PAD)


def flipped_variants():
    """預先翻好的端蓋。2026-12-01 實機：端蓋遮罩用 SetTexCoord 翻轉（右端、鏡像）完全沒有作用，只有不翻的左端蓋生效
    ⇒ 每個方向各存一張、遮罩一律用 (0, 1, 0, 1)。
      slant-end      「/」左端（原圖）     slant-end-r    「/」右端（轉 180°）
      slant-end-ml   「\」左端（上下翻）   slant-end-mr   「\」右端（左右翻）
      pill-end       左端（原圖）          pill-end-r     右端（左右翻）"""
    for src, outs in (("shape-slant-end.png", (("shape-slant-end-r.png", Image.ROTATE_180),
                                                ("shape-slant-end-ml.png", Image.FLIP_TOP_BOTTOM),
                                                ("shape-slant-end-mr.png", Image.FLIP_LEFT_RIGHT))),
                      ("shape-pill-end.png", (("shape-pill-end-r.png", Image.FLIP_LEFT_RIGHT),))):
        im = Image.open(os.path.join(OUT, src)).convert("RGBA")
        for name, op in outs:
            im.transpose(op).save(os.path.join(OUT, name))
            print(name, im.size)


def batch2():
    """第二批（霓虹、紋章）。全部預先翻好、遮罩座標不翻（MaskTexture 的 SetTexCoord 翻轉無效）。
      chamfer-tl／-br   切角：c × c 的角落遮罩，左上／右下那個三角透明（範圍外 CLAMPTOWHITE 保留）
      chamfer-tr／-bl   鏡像的框（頭像在右）用：右上／左下
      scanline          掃描線平鋪磚 4 × 4：第一列白、其餘透明（REPEAT 平鋪）
      shield            盾形頭像遮罩（整張拉到頭像矩形；頭像比例固定 0.8，不變形）
      fork-end／-r      燕尾緞帶的左端／右端：從端點往內切一個 V 字缺口（端蓋寬＝高 × 0.4）
      diamond           菱形（條兩端的金飾，白色剪影上色）"""
    W = 64
    y, x = (np.mgrid[0:W * SS, 0:W * SS] + 0.5) / SS
    tl = (x + y >= W).astype(np.float32)                       # 左上三角透明
    save_alpha(tl, "shape-chamfer-tl.png", (W, W))
    save_alpha(tl[::-1, ::-1].copy(), "shape-chamfer-br.png", (W, W))   # 轉 180°：右下三角透明
    save_alpha(tl[:, ::-1].copy(), "shape-chamfer-tr.png", (W, W))      # 左右翻：右上（鏡像的框）
    save_alpha(tl[::-1, :].copy(), "shape-chamfer-bl.png", (W, W))      # 上下翻：左下（鏡像的框）
    tile = np.zeros((4, 4), np.float32)
    tile[0] = 1
    im = Image.fromarray((tile * 255).astype(np.uint8), "L")
    out = Image.new("RGBA", (4, 4), (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, "shape-scanline.png"))
    print("shape-scanline.png", (4, 4))
    # 盾：上半直邊、下半兩段圓弧收成尖（寬 128、高 160）
    SW, SH = 128, 160
    y, x = (np.mgrid[0:SH * SS, 0:SW * SS] + 0.5) / SS
    u = x / SW
    v = y / SH
    top = v <= 0.55
    # 下半：|u − 0.5| ≤ 0.5·cos(...)，從 v 0.55 收到 1 的尖
    t = np.clip((v - 0.55) / 0.45, 0, 1)
    half = 0.5 * np.sqrt(np.clip(1 - t ** 1.6, 0, 1))
    bottom = (v > 0.55) & (np.abs(u - 0.5) <= half)
    save_alpha((top | bottom).astype(np.float32), "shape-shield.png", (SW, SH))
    # 燕尾：端蓋 cw × h、cw ＝ 0.4h ⇒ 圖 52 × 128；V 字缺口頂點在 (cw, h/2)
    FW, FH = 52, 128
    y, x = (np.mgrid[0:FH * SS, 0:FW * SS] + 0.5) / SS
    keep = x >= FW * np.abs(y - FH / 2) / (FH / 2) * -1 + FW   # 右邊保留；左邊 V 形缺口透明
    keep = x >= FW * (1 - np.abs(y - FH / 2) / (FH / 2))
    save_alpha(keep.astype(np.float32), "shape-fork-end.png", (FW, FH))
    save_alpha(keep[:, ::-1].copy().astype(np.float32), "shape-fork-end-r.png", (FW, FH))
    # 菱形
    DW = 64
    y, x = (np.mgrid[0:DW * SS, 0:DW * SS] + 0.5) / SS
    dia = (np.abs(x - DW / 2) + np.abs(y - DW / 2) <= DW / 2 - 1).astype(np.float32)
    save_alpha(dia, "shape-diamond.png", (DW, DW))


# 斜格（鬥陣特攻的血條，Core/Shapes.lua 的 shape "pips"）：
# ⚠ 斜率 PIPS_K ＝ Core/Shapes.lua 的 SLANT_K；寬高比清單 PIPS_ASPECTS ＝ Core/Shapes.lua 的 Shapes.PIPS（同一組數字，
#   檔名 shape-pips-<寬高比 × 100 四位數>.png），改一邊另一邊要跟著改
PIPS_K = 0.36
PIPS_N = 10
PIPS_GAP = 0.14              # 格距 ＝ 0.14 × 圖高（條高 14 ⇒ 1.96）
PIPS_ASPECTS = [5.00, 5.50, 6.05, 6.66, 7.32, 8.05, 8.86, 9.74, 10.72, 11.79, 12.97, 14.27]   # 5.00 起每次 ×1.1


def pips():
    """斜格的整張遮罩：10 格「/」平行四邊形，兩端斜切（第一格的左下角在圖的左下角、最後一格的右上角在圖的右上角）。
    寬 512、高 round(512 ÷ 寬高比)；遊戲裡 SetAllPoints 拉到條的矩形（PlaceWhole），所以**條的寬高比要跟圖一樣**斜率才是 K
    ⇒ 預先產一組寬高比，執行時照條的 w ÷ h 挑最接近的（Shapes.PipsFile，比 log 差；差 ±5% 以內斜率誤差 ≤ 0.02）。
    不用 REPEAT 分格＋兩端端蓋：那要一張貼圖掛三張遮罩（實機只驗過兩張），填充還要再掛一張前緣遮罩（edgeCut）。
    幾何（圖片像素，寬 W、高 H）：可見寬 B ＝ W − K·H、格距 g ＝ 0.14·H、節距 p ＝ (B ＋ g) ÷ 10；
    第 i 格（0..9）底邊 x ∈ [i·p, i·p ＋ p − g]，頂邊整個往右 K·H（列 y 往下為正時，那一列往右 K·(H − y)）"""
    W = 512
    for a in PIPS_ASPECTS:
        H = int(round(W / a))
        y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
        B = W - PIPS_K * H
        g = PIPS_GAP * H
        p = (B + g) / PIPS_N
        xs = x - PIPS_K * (H - y)            # 把那一列拉回底邊的座標（斜邊變直）
        i = np.floor(xs / p)
        keep = (xs >= 0) & (xs <= B) & (xs - i * p <= p - g)
        save_alpha(keep.astype(np.float32), f"shape-pips-{int(round(a * 100)):04d}.png", (W, H))


# 六角頭像（鬥陣特攻，Core/Shapes.lua 的 shape "hex" 與頭像的 ring "hex"）：尖頂、左右兩邊垂直的正六角形，寬 ＝ 高 × cos30°。
# ⚠ 下面三個比例跟 Core/Shapes.lua 綁同一組數字，改一邊另一邊要跟著改：
#   HEX_RING        環的垂直粗細 ÷ 外框高（Shapes.HEX_RING）
#   HEX_RING_INNER  內六角 ÷ 外六角 ＝ 1 − 2 × HEX_RING ÷ cos30°（Shapes.HEX_RING_INNER，Lua 那邊用同一條式子算）
#   HEX_GLOW_PAD    柔光每邊凸出外框多少 ÷ 外框高（Shapes.HEX_GLOW_PAD）：柔光圖 ＝ 外框每邊加這麼多的畫布
HEX_C30 = np.cos(np.radians(30))
HEX_RING = 0.07
HEX_RING_INNER = 1 - 2 * HEX_RING / HEX_C30
HEX_GLOW_PAD = 0.1
# 環的明暗（以環的粗細 d 計、從外緣往內量）：外圈細線 0..0.25d 亮 1.0 → 暗縫 0.25d..0.43d 亮 0.08 →
# 粗環 0.43d..d 上緣亮 1.0、往下漸到下緣 0.7。灰階 × 頂點色（單位色）＝ 有明暗的職業色框
HEX_LINE, HEX_GAP, HEX_DARK, HEX_LOW = 0.25, 0.43, 0.08, 0.7


def _hex_dist(x, y):
    """座標以外框高 ＝ 1 計（外框寬 cos30°，中心 (cos30°/2, 0.5)）。回傳「六角距離」：等值線是同心的正六角，
    ≤ 邊心距 a（＝ cos30° ÷ 2）就在六角裡；a − 這個值 ＝ 點到最近那條邊的垂直距離（在裡面時）"""
    dx = x - HEX_C30 / 2
    dy = y - 0.5
    s = np.sin(np.radians(60))
    return np.maximum(np.abs(dx), np.maximum(np.abs(dx * 0.5 + dy * s), np.abs(dx * 0.5 - dy * s)))


def _save_gray_alpha(gray, alpha, name, size):
    """灰階＋alpha（超取樣尺寸）→ 縮到 size。顏色照覆蓋率加權平均（邊緣不會被外面的 0 拉暗）"""
    a = Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8), "L").resize(size, Image.BOX)
    ga = Image.fromarray((np.clip(gray * alpha, 0, 1) * 255).astype(np.uint8), "L").resize(size, Image.BOX)
    an = np.asarray(a, np.float32)
    g = np.where(an > 0, np.asarray(ga, np.float32) / np.maximum(an, 1) * 255, 255)
    g = np.clip(g, 0, 255).astype(np.uint8)
    out = Image.merge("RGBA", [Image.fromarray(g, "L")] * 3 + [a])
    out.save(os.path.join(OUT, name))
    print(name, size)


def hex_shapes():
    """shape-hex.png：六角頭像的整張遮罩（白色剪影，頂點與左右邊剛好貼圖邊；遊戲裡拉到頭像矩形，比例由樣式給 cos30°）。
    portrait-hexring.png：頭像外面的六角環（灰階＋alpha，外六角貼圖邊、內六角 ＝ HEX_RING_INNER 倍、同心）。
    portrait-hexglow.png：六角柔光（白色、alpha 從外框邊緣 1 往外淡到 0，HEX_GLOW_PAD 處歸零；等值線用到六角的歐氏距離 ⇒ 角是圓的）"""
    # 遮罩 128 × 148（148 ÷ 128 ≈ 1 ÷ cos30°；圖拉到頭像矩形，比例差一點點只影響取樣密度）
    W, H = 128, 148
    y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
    u, v = x / W * HEX_C30, y / H
    save_alpha((_hex_dist(u, v) <= HEX_C30 / 2).astype(np.float32), "shape-hex.png", (W, H))
    # 環 256 × 296（環只有外框寬的 8%，細線與暗縫要夠多像素）
    W, H = 256, 296
    y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
    u, v = x / W * HEX_C30, y / H
    t = HEX_C30 / 2 - _hex_dist(u, v)              # 離外緣的垂直距離（裡面為正）
    d = HEX_RING
    ring = (t >= 0) & (t <= d)
    f = t / d
    gray = np.where(f < HEX_LINE, 1.0, np.where(f < HEX_GAP, HEX_DARK, 1.0 - (1.0 - HEX_LOW) * v))
    _save_gray_alpha(gray.astype(np.float32), ring.astype(np.float32), "portrait-hexring.png", (W, H))
    # 柔光 128 × 144：畫布 ＝ 外框每邊加 HEX_GLOW_PAD（寬 cos30° ＋ 0.2、高 1.2）
    m = HEX_GLOW_PAD
    GW, GH = 128, int(round(128 * (1 + 2 * m) / (HEX_C30 + 2 * m)))
    y, x = (np.mgrid[0:GH * SS, 0:GW * SS] + 0.5) / SS
    u = x / GW * (HEX_C30 + 2 * m) - m
    v = y / GH * (1 + 2 * m) - m
    inside = _hex_dist(u, v) <= HEX_C30 / 2
    # 到六角邊的歐氏距離（六條邊各算點到線段的距離取最小）
    cx = HEX_C30 / 2
    pts = [(cx, 0), (HEX_C30, 0.25), (HEX_C30, 0.75), (cx, 1), (0, 0.75), (0, 0.25)]
    dist = np.full(u.shape, np.inf, np.float32)
    for i in range(6):
        (ax, ay), (bx, by) = pts[i], pts[(i + 1) % 6]
        ex, ey = bx - ax, by - ay
        tt = np.clip(((u - ax) * ex + (v - ay) * ey) / (ex * ex + ey * ey), 0, 1)
        dist = np.minimum(dist, np.hypot(u - (ax + tt * ex), v - (ay + tt * ey)))
    s = np.clip(dist / m, 0, 1)
    glow = np.where(inside, 1.0, 1 - (3 * s * s - 2 * s ** 3))
    save_alpha(glow.astype(np.float32), "portrait-hexglow.png", (GW, GH))


# V 形底板（鬥陣特攻六角頭像的 3D 模式）：跟 Core/Shapes.lua 的 HEX_MODEL_W、HEX_PLATE_TOP 綁在一起。
#   模型框是長方形（PlayerModel 不能掛遮罩），下緣那一刀照 Shapes.HexModelBox 落在外框高 ≈ 0.813：
#     模型半寬 a ＝ HEX_MODEL_W × 內六角寬 ÷ 2 ＝ 0.7 × (cos30° × HEX_RING_INNER) ÷ 2 ≈ 0.254（外框高 ＝ 1）
#     下緣 ＝ 1 − HEX_RING ÷ (2 cos30°) − a ÷ (2 cos30°) ≈ 0.813
#   底板 ＝ 內六角裡、V 線以下的區域；V 線跟六角下緣平行（斜率 tan30°），中心在 HEX_PLATE_TOP（比模型下緣高 0.02）
#   ⇒ 模型下緣整條（含兩個直角）都在底板裡，看到的切線是一條跟六角下緣平行的 V（參考 OwD／Quafe UI 的做法：前面蓋一塊 V 形的板）
#   ⚠ 2026-12-02 起 Core/Shapes.lua 的 HEX_MODEL_W 改成 1、下緣改成「下角藏在環帶外側 1/4」⇒ 下緣 ≈ 0.766，比 V 線中心高；
#     正中間露出來的那一小段由等級牌蓋住（Core/Styles/Ow.lua 的 OwHex.Core），底板這張圖沒重產。下面這個 0.7 只是當初定 HEX_PLATE_TOP 的依據
HEX_MODEL_W = 0.7
HEX_PLATE_TOP = 0.793


def hex_plate():
    """portrait-hexplate.png：跟 portrait-hexring.png 同一張畫布（外六角貼圖邊），灰階＋alpha：上緣一道亮線、往下由亮漸暗"""
    W, H = 256, 296
    y, x = (np.mgrid[0:H * SS, 0:W * SS] + 0.5) / SS
    u, v = x / W * HEX_C30, y / H
    t = HEX_C30 / 2 - _hex_dist(u, v)              # 離外緣的垂直距離（裡面為正）
    vline = HEX_PLATE_TOP - np.tan(np.radians(30)) * np.abs(u - HEX_C30 / 2)
    plate = (t >= HEX_RING * 0.5) & (v >= vline)   # 外緣壓進環帶一半（環在上面，不露縫）
    # 上緣亮線（V 線往下 0.012）＋ 板面從 0.92 漸到 0.72
    edge = (v - vline) < 0.012
    gray = np.where(edge, 1.0, 0.92 - 0.2 * np.clip((v - HEX_PLATE_TOP + 0.1) / 0.3, 0, 1))
    _save_gray_alpha(gray.astype(np.float32), plate.astype(np.float32), "portrait-hexplate.png", (W, H))


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["pips"]:
        # 只產斜格那一組（既有的圖被 shrink 過，全部重產會整批變動）
        pips()
        sys.exit(0)
    if sys.argv[1:] == ["hexplate"]:
        # 只產 V 形底板（同上）
        hex_plate()
        sys.exit(0)
    if sys.argv[1:] == ["hex"]:
        # 只產六角那三張（同上）
        hex_shapes()
        sys.exit(0)
    batch2()
    slant_end()
    pill_end()
    flipped_variants()
    segmask(8)
    heart()
    soft_shadow()
    pips()
    hex_shapes()
