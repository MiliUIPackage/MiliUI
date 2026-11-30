"""水墨樣式的貼圖：Gemini 原圖（source/）→ MiliUI_UnitFrames/Media/ink-*.png，並印出 Core/Media.lua 的 M.INK。

跑法（在 Interface 根目錄）：
    python3 .claude/skills/miliui-ink-textures/scripts/build.py
    python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/ink-*.png --apply

輸出都是「白色剪影＋alpha」：RGB 全白、墨的濃淡只在 alpha。遊戲裡 SetVertexColor 上墨色／朱色。
錨點（ANCHORS）用**原圖像素座標**寫，裁切之後換算成 0..1 印出來；換原圖就是改這張表。
"""
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "source")
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "AddOns", "MiliUI_UnitFrames", "Media")

# 白點／黑點：紙白（≥248）全透明、墨黑（≤12）全不透明，中間線性 ⇒ 淡墨保留成半透明
WHITE, BLACK = 248.0, 12.0
MARGIN = 16          # 裁切時四周留的原圖像素（貼圖邊緣一定要是透明的，不然雙線性取樣會拉出直線）
SPLASH_W = 1024      # 墨跡貼圖寬：大框上約畫 350 寬，高 UI 縮放再翻倍也夠
ENSO_SIZE = 256      # 圓相：大框上約 65 見方

# 墨跡的三個錨點（原圖像素）：
#   head  頭像中心落在哪個 x（墨團／起筆）；end  血條遠端落在哪個 x（之後是拖出去的筆尾）
#   mid   名字那一行頂 ～ 能量條底，那一帶的中線落在哪個 y
#   k     垂直拉伸（貼圖原比例畫上去主幹太細，蓋不住名字＋兩條；GW2UI 也是壓扁畫的）
# 數字是 2026-12-01 照三種框大小畫草稿對出來的（主幹要蓋住名字＋兩條、筆尾要拖出血條右端）
ANCHORS = {
    "splash": dict(src="splash.jpg", head=470, end=1200, mid=480, k=1.15),
    "wash":   dict(src="wash.jpg",   head=250, end=1380, mid=455, k=1.15),
}
STROKE = dict(src="strokes.jpg", row=4, head=165, end=1405, k=1.7)   # 收尾樣本第 5 筆（由上往下第 5 列）
ENSO = dict(src="enso.jpg", cx=1008, cy=1004, half=870)              # 內緣擬合的圓心（量法見 measure_enso）


def alpha(name):
    L = np.asarray(Image.open(os.path.join(SRC, name)).convert("L"), np.float32)
    return np.clip((WHITE - L) / (WHITE - BLACK), 0, 1)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(a, name, size):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "L").resize(size, Image.LANCZOS)
    arr = np.asarray(im)
    edge = max(arr[[0, -1]].max(), arr[:, [0, -1]].max())
    assert edge < 8, f"{name}: 墨碰到貼圖邊緣（{edge}），遊戲裡會被切成一條直線"
    out = Image.new("RGBA", size, (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(OUT, name))
    return size


def bbox(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def crop_padded(a, x0, y0, x1, y1):
    """越界的部分補透明（裁切框可能超出原圖）"""
    p = MARGIN + 2
    big = np.pad(a, p)
    return big[y0 + p: y1 + p, x0 + p: x1 + p]


def splash(key, d, a=None):
    a = alpha(d["src"]) if a is None else a
    x0, y0, x1, y1 = bbox(a)
    x0, y0, x1, y1 = x0 - MARGIN, y0 - MARGIN, x1 + MARGIN, y1 + MARGIN
    c = crop_padded(a, x0, y0, x1, y1)
    h, w = c.shape
    size = (SPLASH_W, max(8, round(SPLASH_W * h / w)))
    return c, size, dict(hx=(d["head"] - x0) / w, ex=(d["end"] - x0) / w, my=(d["mid"] - y0) / h,
                         aspect=size[1] / size[0], k=d["k"])


def stroke():
    a = alpha(STROKE["src"])
    rows = np.nonzero(a.max(1) > 0.03)[0]
    bands, start = [], rows[0]
    for p, q in zip(rows[:-1], rows[1:]):
        if q - p > 20:
            bands.append((start, p + 1))
            start = q
    bands.append((start, rows[-1] + 1))
    y0, y1 = bands[STROKE["row"]]
    band = np.zeros_like(a)
    band[y0:y1] = a[y0:y1]
    # 主幹中線：起筆到筆尾之間每一欄的濃墨重心
    seg = band[:, STROKE["head"]:STROKE["end"]]
    mid = float((seg.sum(1) * np.arange(a.shape[0])).sum() / seg.sum())
    return splash("stroke", dict(STROKE, mid=mid), band)


def measure_enso(a):
    """內緣：從圓心往外第一個 alpha>0.5 的點，取 90 百分位當半徑（頭像要蓋到這裡才不會露縫）"""
    cx, cy = ENSO["cx"], ENSO["cy"]
    h, w = a.shape
    rs = np.arange(50, 1000)
    inner, outer = [], []
    for th in np.linspace(0, 2 * np.pi, 360, endpoint=False):
        px = np.clip((cx + np.cos(th) * rs).astype(int), 0, w - 1)
        py = np.clip((cy + np.sin(th) * rs).astype(int), 0, h - 1)
        hit = np.nonzero(a[py, px] > 0.5)[0]
        if len(hit):
            inner.append(rs[hit[0]])
            outer.append(rs[hit[-1]])
    return float(np.percentile(inner, 90)), float(np.percentile(outer, 99))


def main():
    os.makedirs(OUT, exist_ok=True)
    meta = {}

    c, size, m = splash("splash", ANCHORS["splash"])
    save(c, "ink-splash.png", size)
    meta["splash"] = dict(m, files=["ink-splash.png"])

    a = alpha(ANCHORS["wash"]["src"])
    c, size, m = splash("wash", ANCHORS["wash"], a)
    save(c, "ink-wash.png", size)
    # 朱墨用同一張拆兩層：底層整張（淡墨的部分上朱色）、上層只留濃墨（上墨色）。
    # 兩層都上墨色時 1-(1-a)(1-a·k) 跟原圖只差在濃墨區（本來就接近全黑），看不出來
    save(c * smoothstep(0.45, 0.8, c), "ink-wash-core.png", size)
    meta["wash"] = dict(m, files=["ink-wash.png"])
    meta["zhu"] = dict(m, files=["ink-wash.png", "ink-wash-core.png"])

    c, size, m = stroke()
    save(c, "ink-stroke.png", size)
    meta["stroke"] = dict(m, files=["ink-stroke.png"])

    a = alpha(ENSO["src"])
    inner, outer = measure_enso(a)
    half = ENSO["half"]
    sq = crop_padded(a, ENSO["cx"] - half, ENSO["cy"] - half, ENSO["cx"] + half, ENSO["cy"] + half)
    save(sq, "ink-enso.png", (ENSO_SIZE, ENSO_SIZE))
    enso = dict(inner=inner / half, outer=outer / half)

    # 印給 Core/Media.lua 貼的表（數字四位小數，夠了）
    print("-- 由 .claude/skills/miliui-ink-textures/scripts/build.py 產生；重產貼圖後整段照貼")
    print("M.INK = {")
    for key in ("splash", "wash", "zhu", "stroke"):
        d = meta[key]
        files = ", ".join(f'MEDIA_PATH .. "{f}"' for f in d["files"])
        print(f'    {key:<6} = {{ files = {{ {files} }},')
        print(f'               hx = {d["hx"]:.4f}, ex = {d["ex"]:.4f}, my = {d["my"]:.4f}, '
              f'aspect = {d["aspect"]:.4f}, k = {d["k"]} }},')
    print("}")
    print(f'M.INK_ENSO = {{ file = MEDIA_PATH .. "ink-enso.png", inner = {enso["inner"]:.4f}, outer = {enso["outer"]:.4f} }}')


if __name__ == "__main__":
    sys.exit(main())
