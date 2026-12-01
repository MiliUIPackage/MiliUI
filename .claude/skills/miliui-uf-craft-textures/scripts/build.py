"""朱印、水彩兩款樣式的手作感貼圖：Gemini 原圖（source/）→ MiliUI_UnitFrames/Media/craft-*.png，印出 Lua 要用的數字。

    python3 .claude/skills/miliui-uf-craft-textures/scripts/build.py
    python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/craft-*.png --apply

- craft-seal.png        印章框（白色剪影＋alpha，遊戲裡上朱色）。原圖紅印白底 ⇒ 用綠色通道轉 alpha（白 255 → 0、印泥約 38 → 1），
                        印泥裡的白色斑點自然變成透明缺口。正方形、印章置中。
- craft-paper.png       宣紙名條（**保留紙的顏色**，不上色）。原圖黑底 ⇒ 亮度轉 alpha，RGB 除以 alpha 把黑底的預乘拿掉，
                        撕邊的纖維才不會帶黑邊。
- craft-watercolor.png  水彩暈染（白色剪影，遊戲裡上血條的填充色）。原圖白底黑水彩 ⇒ 亮度轉 alpha，積色的深邊保留成較不透明。
- craft-watercolor-small.png  小一號（3:1），給「某某的目標」這種沒有圓形頭像的小框。
- craft-brush.png       毛筆條的整張遮罩（朱印樣式的血條、能量條；Core/Shapes.lua 的 WHOLE_FILE.brush）＋
  craft-brush-r.png     它的左右鏡像（**預先翻好**：MaskTexture 的 SetTexCoord 翻轉實機無效；從右往左填的條用這張，起筆永遠在填充的起點，見 Core/Shapes.lua 的 BarFlip）。
                        ⚠ **從 Media/ink-stroke.png 衍生**（技能 miliui-ink-textures 的「一筆」那張白色剪影），不是 source/ 的原圖：
                        那邊重產過 ink-stroke.png，這支要再跑一次。做法見 brush()。

印出來的那一段整段貼回 AddOns/MiliUI_UnitFrames/Core/Media.lua 的「朱印、水彩」那一節（M.INK 之後）。
"""
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "source")
OUT = os.path.abspath(os.path.join(HERE, "..", "..", "..", "..", "AddOns", "MiliUI_UnitFrames", "Media"))
MARGIN = 12
# 貼圖寬一律 256（使用者 2026-12-01 指定：250KB 太大）。畫面上名條約 160 寬、水彩約 280 寬：
# 1080p 跟 1024 寬的原尺寸比 PSNR 39～43dB（看不出來）；4K 放大兩倍時水彩最差 37dB，積色深邊略柔，仍然是水彩
WIDTH = 256
# 印章的淡印泥補多少不透明度（綠色通道轉出的 alpha 再乘這個數、夾到 1）。
# 遊戲裡印章是白色剪影乘朱色：印泥薄的地方只能變**透明**、不能變**淡**——紙上淡粉紅的那幾塊，疊在深色框底上
# 變成暗紅近黑、像燒焦。2026-12-01 換斑駁版原圖時三款並排看過：1.0 照原圖（濃淡全保留，深底上髒）、
# 1.4（淡處補一點，濃淡還看得出來）、2.0（幾乎實心，只剩缺口與白點）；採 1.4。白點／缺口本來就接近 0，乘完還是透明。
SEAL_GAIN = 1.4

# 水彩暈染怎麼貼到框上（Core/Ink.lua 的 Geometry，錨點語意同 miliui-ink-textures 的 M.INK）。
# **設計值、不是量的**：水彩沒有起筆與筆尾，錨點是照「暈染要包住頭像、主體蓋住名字＋兩條、尾巴淡出血條遠端外」對出來的
# （2026-12-01 計畫的數字，離線出圖看過）。
#   大張（有圓形頭像：玩家／目標／專注／寵物／隊伍／首領）：頭像中心在 hx、血條遠端在 ex，
#     玩家大框（頭像中心 22.5 → 血條遠端 214）⇒ 寬 191.5 ÷ (0.80 − 0.14) ≈ 290、高 290 × aspect × k ≈ 80
#   小張（「某某的目標」，沒有圓形頭像）：貼圖左緣 ＝ 條左緣往左 bleed，ex 對條的右端（左緣 ＋ ex·寬 ＝ 條右端 ⇒
#     寬 ＝ (條寬 ＋ bleed) ÷ ex）；這條路 hx 消掉了，給 0（起筆就是貼圖左緣）。
#     flip：原圖的淡尾在**左**、右端是收圓的實心 ⇒ 整張翻過來貼，才是「頭實、尾淡出」跟大張同一個方向（錨點量的是翻過來之後的圖）。
#     2026-12-01 出圖對過三組（計畫原本的 ex 0.86、k 1.0、不翻 ⇒ 暈染幾乎整塊藏在條後面，只在條的右端冒出一團實心色塊）：
#     ex 0.80（條右端之後留兩成淡出的尾巴）、bleed 8（實心的頭包住條的左端）、k 1.3（名字行頂與能量條底外各多 ≈ 10）
# alphaScale：墨跡不透明度 inkAlpha（預設 0.92）再乘這個 ⇒ 0.72，草稿的濃度；玩家拉滑桿照樣有效
WATER = {"hx": 0.14, "ex": 0.80, "my": 0.50, "k": 0.79, "alpha": 0.78}
WATER_SMALL = {"hx": 0, "ex": 0.80, "my": 0.50, "k": 1.3, "bleed": 8}

# 毛筆條：ink-stroke.png（1024 × 76）的筆畫從 x 7 起，濃墨主幹到 x ≈ 671 為止（對比拉高後，每一欄在筆畫上下緣之間
# 不透明的比例取 15 欄平均 ≥ 0.85；之後是飛白的毛刷絲）。條的濃墨要佔 ≥ 85% 寬（殘血 90% 時填充的右端還在濃墨的尾段、
# 看得出是滿的一大段）⇒ 右端截在 BRUSH_CUT：(671 − 7) ÷ (770 − 7) ≈ 87%，最後 13% 是飛白，
# 其中最後 BRUSH_FADE 原圖像素水平淡出（截斷處不留一刀切的直邊）。對比：v > 90 → 255、其餘 × 2.8（同草稿，飛白的絲變實一點）
BRUSH_CUT = 770
BRUSH_FADE = 40
BRUSH_FIT = (40, 680)       # 量主幹斜率的那一段（原圖 x：起筆圓頭之後到濃墨尾端）
BRUSH_H = 32                # 輸出 256 × 32（執行期拉到條的矩形；高 12 的條在 1080p 是 2.7 倍取樣）
BRUSH_PAD = 2               # 四邊留透明（遮罩範圍外是 CLAMPTOBLACKADDITIVE，邊上不透明會被雙線性拉出直邊）


def rgb(name):
    return np.asarray(Image.open(os.path.join(SRC, name)).convert("RGB"), np.float32)


def bbox(a, thr=0.02):
    ys, xs = np.nonzero(a > thr)
    return xs.min() - MARGIN, ys.min() - MARGIN, xs.max() + MARGIN + 1, ys.max() + MARGIN + 1


def crop(arr, box):
    x0, y0, x1, y1 = box
    pad = MARGIN + 2
    big = np.pad(arr, ((pad, pad), (pad, pad)) + (((0, 0),) if arr.ndim == 3 else ()))
    return big[y0 + pad:y1 + pad, x0 + pad:x1 + pad]


def save(rgb_arr, a, name, width):
    h, w = a.shape
    size = (width, max(8, round(width * h / w)))
    al = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L").resize(size, Image.LANCZOS)
    col = Image.fromarray(np.clip(rgb_arr, 0, 255).astype(np.uint8), "RGB").resize(size, Image.LANCZOS)
    out = col.convert("RGBA")
    out.putalpha(al)
    arr = np.asarray(al)
    edge = max(arr[[0, -1]].max(), arr[:, [0, -1]].max())
    assert edge < 8, f"{name}: 碰到貼圖邊緣（{edge}）"
    out.save(os.path.join(OUT, name))
    return size


def white(shape):
    return np.full(shape + (3,), 255.0)


def brush():
    """毛筆條遮罩：ink-stroke.png 的 alpha → 對比拉高 → 裁到筆畫上下緣、左端從起筆起、右端截在飛白前段＋水平淡出
    → 縮到 (256 − 2·PAD) × (BRUSH_H − 2·PAD) → 四邊補 PAD 透明 → 存一張、再存一張左右翻的。回傳濃墨主幹佔的寬度比例"""
    a = np.asarray(Image.open(os.path.join(OUT, "ink-stroke.png")).convert("RGBA").getchannel("A"), np.float32)
    # 對比：v > 90 → 255、其餘 × 2.8（0..255）。在原尺寸做，縮圖時 LANCZOS 自己帶出抗鋸齒
    a = np.where(a > 90, 255.0, np.minimum(a * 2.8, 255.0))
    # 扶正：原圖這一筆往右上斜（主幹的中線每往右 100 像素升 ≈ 1.1，下緣升得多、上緣幾乎平），整筆照原樣拉到條的矩形的話，
    # 斜掉的那幾像素都變成條上下的空白，高 12 的條主幹只剩 ≈ 65%。⇒ 量主幹中線的斜率（BRUSH_FIT 那一段，每 4 欄取一次
    # 不透明區的上下緣中點、線性擬合），每一欄往下挪回去（起筆那一欄不動、小數像素線性內插），再裁上下緣 ⇒ 主幹 ≈ 75%。
    # 筆畫本身的粗細與毛邊不動（只是整欄平移）
    fx = [x for x in range(BRUSH_FIT[0], BRUSH_FIT[1], 4) if (a[:, x] > 127).any()]
    cy = [(np.nonzero(a[:, x] > 127)[0].min() + np.nonzero(a[:, x] > 127)[0].max()) / 2 for x in fx]
    slope = np.polyfit(fx, cy, 1)[0]
    rows = np.arange(a.shape[0], dtype=np.float32)
    x_start = np.nonzero((a > 5).any(0))[0].min()
    for x in range(a.shape[1]):
        a[:, x] = np.interp(rows + slope * (x - x_start), rows, a[:, x], left=0, right=0)
    ys, xs = np.nonzero(a > 5)
    x0, y0, y1 = xs.min(), ys.min(), ys.max() + 1        # 左端從起筆起、上下到筆畫的邊
    x1 = BRUSH_CUT
    a = a[y0:y1, x0:x1].copy()
    # 濃墨主幹到哪一欄（原尺寸、淡出之前量）：每一欄在筆畫上下緣之間 > 0.5 的比例，取 15 欄的滑動平均
    # （對比拉高之後主幹上緣有幾根翹起的毛，單欄量會忽高忽低），從筆畫四分之一處往右、第一個掉到 0.85 以下的地方
    fill = np.zeros(a.shape[1])
    for x in range(a.shape[1]):
        on = np.nonzero(a[:, x] > 127)[0]
        if len(on):
            fill[x] = (a[on.min():on.max() + 1, x] > 127).mean()
    fill = np.convolve(fill, np.ones(15) / 15, "same")
    dense = a.shape[1] // 4
    while dense < a.shape[1] and fill[dense] >= 0.85:
        dense += 1
    # 截斷處水平淡出（線性，最後 BRUSH_FADE 欄 1 → 0）
    a[:, -BRUSH_FADE:] *= np.linspace(1, 0, BRUSH_FADE)[None, :]
    inner = (WIDTH - 2 * BRUSH_PAD, BRUSH_H - 2 * BRUSH_PAD)
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "L").resize(inner, Image.LANCZOS)
    m = Image.new("L", (WIDTH, BRUSH_H), 0)
    m.paste(im, (BRUSH_PAD, BRUSH_PAD))
    arr = np.asarray(m)
    edge = max(arr[[0, -1]].max(), arr[:, [0, -1]].max())
    assert edge < 8, f"craft-brush.png: 碰到貼圖邊緣（{edge}）"
    # 白色剪影（遮罩只看 alpha；RGB 給白，跟其他 shape-*.png 一樣）
    out = Image.new("RGBA", m.size, (255, 255, 255, 255))
    out.putalpha(m)
    out.save(os.path.join(OUT, "craft-brush.png"))
    out.transpose(Image.FLIP_LEFT_RIGHT).save(os.path.join(OUT, "craft-brush-r.png"))
    ratio = dense / a.shape[1]
    assert ratio >= 0.85, f"craft-brush.png: 濃墨主幹只佔 {ratio:.0%}（要 ≥ 85%，BRUSH_CUT 往左移）"
    return ratio


def main():
    # 印章：綠色通道 → alpha，補成正方形（印章置中）
    s = rgb("seal-frame.jpg")
    a = np.clip((250 - s[..., 1]) / (250 - 45) * SEAL_GAIN, 0, 1)
    x0, y0, x1, y1 = bbox(a)
    side = max(x1 - x0, y1 - y0)
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    box = (cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)
    a = crop(a, box)
    h, w = a.shape
    mid = a[h // 2]
    col = a[:, w // 2]
    il = w // 2 - np.argmax(mid[:w // 2][::-1] > 0.5)
    ir = w // 2 + np.argmax(mid[w // 2:] > 0.5)
    it = h // 2 - np.argmax(col[:h // 2][::-1] > 0.5)
    ib = h // 2 + np.argmax(col[h // 2:] > 0.5)
    save(white(a.shape), a, "craft-seal.png", WIDTH)
    inner = ((ir - il) / w + (ib - it) / h) / 2

    # 宣紙：黑底亮度 → alpha，去預乘
    p = rgb("xuan-paper.jpg")
    L = p.mean(2)
    a = np.clip((L - 10) / (190 - 10), 0, 1)
    rgbp = p / np.maximum(a[..., None], 1e-3)
    box = bbox(a)
    psize = save(crop(rgbp, box), crop(a, box), "craft-paper.png", WIDTH)

    # 水彩：白底亮度 → alpha
    sizes = {}
    for src, name in (("watercolor.jpg", "craft-watercolor.png"), ("watercolor-small.jpg", "craft-watercolor-small.png")):
        L = rgb(src).mean(2)
        lo = np.percentile(L, 0.2)
        a = np.clip((248 - L) / (248 - lo), 0, 1)
        box = bbox(a)
        sizes[name] = save(white(crop(a, box).shape), crop(a, box), name, WIDTH)

    dense = brush()

    big, small = sizes["craft-watercolor.png"], sizes["craft-watercolor-small.png"]
    W, S = WATER, WATER_SMALL
    print("-- 由 .claude/skills/miliui-uf-craft-textures/scripts/build.py 產生；重產貼圖後整段照貼")
    print(f'M.CRAFT_SEAL = {{ file = MEDIA_PATH .. "craft-seal.png", inner = {inner:.4f} }}   -- inner：開口寬 ÷ 整張寬')
    print(f'M.CRAFT_PAPER = {{ file = MEDIA_PATH .. "craft-paper.png", aspect = {psize[1] / psize[0]:.4f} }}')
    print(f'-- 毛筆條的整張遮罩：[鏡像] ＝ 檔（true ＝ 預先翻好的那張）。濃墨主幹佔寬 {dense:.0%}')
    print('M.CRAFT_BRUSH = { [false] = MEDIA_PATH .. "craft-brush.png", [true] = MEDIA_PATH .. "craft-brush-r.png" }')
    print("-- 水彩暈染（frame.ink = \"watercolor\"）：color \"unit\" ＝ 跟著血條填充色；small ＝ 沒有圓形頭像時換用的小張")
    print('M.INK.watercolor = { files = { MEDIA_PATH .. "craft-watercolor.png" }, color = "unit", '
          f'alphaScale = {W["alpha"]},')
    print(f'                    hx = {W["hx"]}, ex = {W["ex"]}, my = {W["my"]}, aspect = {big[1] / big[0]:.4f}, k = {W["k"]},')
    print(f'                    small = {{ file = MEDIA_PATH .. "craft-watercolor-small.png",')
    print(f'                              hx = {S["hx"]}, ex = {S["ex"]}, my = {S["my"]}, '
          f'aspect = {small[1] / small[0]:.4f}, k = {S["k"]}, bleed = {S["bleed"]}, flip = true }} }}')


if __name__ == "__main__":
    main()
