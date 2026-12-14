"""把 muf_dump.lua 的輸出畫成「樣式 × 單位」的對照圖（淺色、暗色背景各一張，上下接在一起）。

    python3 muf_render.py dump.json <插件的 Media 資料夾> out.png [--castbar] [--casting]

畫的全是 dump 裡的實際數字：框架矩形（白色虛線）、條、頭像（圓形／圓相）、墨跡、文字（含 box 底板）、
有開的光環列（照 growth 釘在正確的角、先直後橫的直排照直的畫；顆數 ＝ 實際上限：增益／減益 min(每排, 上限)、
重要減益／減傷 num；重要減益照 centerOn 往左推；顏色 減益紫、增益綠、重要減益紅、減傷藍）、玩家框掛在下方的魔力小條／資源條。
形狀樣式（Core/Shapes.lua）：條與頭像的斜切／膠囊（填充一律垂直切口）、襯底邊框、柔和陰影（同一張 shape-shadow-soft.png 三段拼）、
白圈、框的裝飾（frame.decor；unit 色＝血條色）、斜切底板（＋強調色斜條）。斜率與陰影常數從 dump 的 shapes 拿（Core/Shapes.lua）。
第二批（像素、新粗獷）：分格條（節距 W ÷ (n − 1/8)、格距＝節距 ÷ 8，同 Core/Shapes.lua 的 SegPitch）、底板（HUD 皮與像素面板，
像素面板與頭像的像素框照 Core/Shapes.lua 的 PixelFrame 拼）、粗外框（outline）與硬陰影（外輪廓往右下偏 shadowOffset）、
頭像的圖內縮（露出底色）、新粗獷底板（boxStyle brutal／brutalDark：白／黑底、粗框、硬陰影）、像素愛心（decor 的 tex heart）。
第三批（霓虹、紋章）：霓虹面板（panelStyle neon：兩個角切角的深色內填、掃描線、血條色外框、框外光暈在外框斜邊的延長線上切齊）、
血條尾端亮點（spark）、盾形頭像（shape-shield.png 拉到頭像矩形）、外框色（outlineColor：表＝那個色、unit＝血條色）、
緞帶底板（boxStyle ribbon：燕尾兩端、血條色上疊黑 0.45、外框左右外擴 t(√(1＋0.8²)＋0.8)）、菱形（decor 的 tex diamond）。
第四批（朱印、水彩）：毛筆條（shape brush：craft-brush.png／鏡像 craft-brush-r.png 拉到條的矩形，沒有襯底）、
印章頭像框（ring seal：craft-seal.png 上朱色，邊長 ＝ 頭像 ÷ (inner ＋ SEAL_OVERLAP)）、宣紙名條（boxStyle paper：craft-paper.png
保留紙色，內距左 ＝ boxPad ＋ boxPadL、右 ＝ boxPadR）、水彩暈染（墨跡的 color unit ＝ 血條色，不透明度 0.92 × alphaScale）。
第五批（鬥陣特攻）：斜格條（shape pips：照條的寬高比挑 shape-pips-*.png 拉到條的矩形，同 Core/Shapes.lua 的 PipsFile；
沒有粗外框時硬陰影照斜格切）、填充前緣切斜（edgeCut：填充的切口照 K 斜成「/」）、空格上緣亮線（pipRim：條頂 1 畫布像素白線、
跟著斜格切，畫在填充底下）、硬陰影的透明度（shadowAlpha，條與頭像）、等級小籤（boxStyle chip：近白的「/」底）、
框的裝飾的 alpha 與 hairline（1 畫布像素高的細線）、斜切頭像的描邊色照 outlineColor。
justifyV BOTTOM 的字照基線擺：基線 ＝ 文字框下緣 − 0.2 × 字級（同 Core/Styles/Ow.lua 的 Ow.DESC 那個模型），字號不同的兩串才看得出有沒有對齊。
第七批（鬥陣特攻 2 第三版）：六角＋3D＋popout 的頭像畫模型框（灰塊＋黃框線、頭冒出六角頂）；模型框寬 ＝ 頭像寬 × HEX_MODEL_W
（第五版 0.7、2026-12-02 起 1）、下角藏在環帶外側 1/4（同 Core/Shapes.lua 的 HexModelBox）；環只有頂上的「∧」畫在模型灰塊底下、其餘畫在上面（同 Elements/Portrait.lua）；
底色 bgColor "unit" 畫血條色 × bgAlpha；
--castbar 的斜切施法條（castbar.shape slant）畫成「/」平行四邊形的外框。
第六批（鬥陣特攻第二版）：六角頭像（shape hex：shape-hex.png 拉到頭像矩形）、六角框（ring hex：portrait-hexring.png 上血條色、
尺寸同 Core/Shapes.lua 的 HexRingSize）＋框外柔光（portrait-hexglow.png 血條色 alpha 0.55，畫在層級 1）、等級小牌（boxStyle badge：
深色底＋淺色 1px 邊）、名牌（chip 照 boxPadL／boxPadR 讓字）、能量條前緣亮點（mpbar.spark：填充前緣一團能量色柔光＋白芯）。
條的 bgLevel 寫 false（樣式拿掉獨立底色框）＝ 跟條同層。
文字照條目自己的 color 上色、flags 是空字串就不描邊。clip 開著的文字（過長直接裁掉）超出文字框的部分裁掉、不畫刪節號。
紫色外圈＝驅散光暈／滑鼠框會框住的範圍，**是遊戲裡 Core/UnitFrame.lua 的 BodyBounds 算出來的**（dump 的 bodies）。
玩家框會分四列：只有能量條／＋魔力小條（元素薩）／＋資源條（增強薩）／三條都有。
--castbar：施法條的範圍畫成黃色虛線（看它唱法時蓋住哪一段）。
--casting：施法條畫成**施法中**的樣子（套用彈窗的「施法條」選項驗收用）：底色＋填充 60%（透明度照 barAlpha）、形狀照 castbar.shape
（矩形／斜切／膠囊／分格／毛筆，同條的遮罩畫法）、襯底與硬陰影／柔和陰影（同條）、圖示（方的黑框；圓的白圈）、法術名與秒數；
施法條開關關著（隊伍預設關）照樣畫、外面描一圈紅虛線。另外把小圖示畫出來（團標 R、隊長 L、狀態 S、PvP P、職責 r、觀察鈕 I、
快樂度 h：開著實心、關著虛線框），關著的光環列（減益、重要減益、減傷…）也畫成半透明＋虛線框——看讓位用。
"""
import json
import sys

SHOW_OFF = "--off" in sys.argv        # 預設關的文字也畫（青色）

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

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


def text_of(pattern, unit, name=None):
    """把標籤換成假資料；狀態文字（gray_if…）活著時不顯示。name：這一格的假名字（隊伍畫面每格不同，見 muf_scene.py）"""
    if "gray_if" in pattern:
        return None
    name = name or NAMES.get(unit, unit)
    s = pattern.replace("[difficulty:level][difficulty:classification] [name]", "90 " + name)
    s = s.replace("[difficulty:level][difficulty:classification]", "90")
    for k in ("[name]", "[firstname]", "[fullname]", "[surname]"):
        s = s.replace(k, name)
    s = s.replace("[perchp]", "72").replace("[curhp]", "143萬").replace("[maxhp]", "198萬").replace("[level]", "90")
    s = s.replace("[curpp]", "8萬").replace("[perpp]", "80")
    while "[" in s and "]" in s:
        a, b = s.index("["), s.index("]")
        s = s[:a] + s[b + 1:]
    s = s.replace("||", "|").strip()
    return s or None


def draw_text(canvas, x, y, w, h, s, size, jh, jv, color=(255, 255, 255), box=False, outline=True, clip=False):
    """clip（Elements/Texts.lua 的 entry.clip）：字照原字級畫、超出文字框的部分裁掉，不加刪節號。
    沒開的照舊（出圖不模擬引擎的截斷，字會凸出文字框）"""
    if clip:
        layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        draw_text(layer, x, y, w, h, s, size, jh, jv, color, box, outline, False)
        keep = Image.new("L", canvas.size, 0)
        ImageDraw.Draw(keep).rectangle([int(round(x)), int(round(y)), int(round(x + w)) - 1, int(round(y + h)) - 1], fill=255)
        layer.putalpha(ImageChops.multiply(layer.getchannel("A"), keep))
        canvas.alpha_composite(layer)
        return
    d = ImageDraw.Draw(canvas)
    if box:
        d.rectangle([x, y, x + w - 1, y + h - 1], fill=(0, 0, 0, 160), outline=(0, 0, 0, 255))
    f = font(size)
    bb = d.textbbox((0, 0), s, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    X = {"LEFT": x, "RIGHT": x + w - tw, "CENTER": x + (w - tw) / 2}.get(jh or "LEFT", x)
    if jv == "BOTTOM":
        # 照基線擺（基線 ＝ 文字框下緣 − DESC × 字級）：字號不同的兩串（大數字＋小「%」）下緣才會對在同一條線上
        bl = y + h - DESC * size * Z
        if outline:
            for ox, oy in ((1, 1), (1, 0), (0, 1), (-1, 0), (0, -1)):
                d.text((X + ox - bb[0], bl + oy), s, font=f, fill=(0, 0, 0, 230), anchor="ls")
        d.text((X - bb[0], bl), s, font=f, fill=tuple(color) + (255,), anchor="ls")
        return
    Y = {"TOP": y}.get(jv, y + (h - th) / 2)
    if outline:
        for ox, oy in ((1, 1), (1, 0), (0, 1), (-1, 0), (0, -1)):
            d.text((X + ox - bb[0], Y + oy - bb[1]), s, font=f, fill=(0, 0, 0, 230))
    d.text((X - bb[0], Y - bb[1]), s, font=f, fill=tuple(color) + (255,))


def rgb_of(c, default=(255, 255, 255)):
    """MUF 的顏色表 {r,g,b}（0..1）→ 0..255"""
    if not isinstance(c, dict):
        return default
    return tuple(int(round(255 * c.get(k, 1))) for k in ("r", "g", "b"))


# ── 形狀樣式（Core/Shapes.lua 的端蓋遮罩、襯底、陰影）──────────────────────────────
SHAPES_DEFAULT = {"k": 0.36, "pad": 0.5, "dy": -2, "alpha": 0.5, "stripe": 4, "segden": 8, "hard": 3,
                  "pixfill": {"r": 0.14, "g": 0.12, "b": 0.20},
                  "forkk": 0.4, "neonfill": {"r": 0.03, "g": 0.04, "b": 0.09}, "neonscan": 0.06,
                  "neonglow": 4, "neonglowa": 0.55, "sealinner": 0.7574, "sealover": 0.09,
                  "pips": [5.00, 5.50, 6.05, 6.66, 7.32, 8.05, 8.86, 9.74, 10.72, 11.79, 12.97, 14.27],
                  # 六角框（Core/Shapes.lua 的 HEX_*）：內六角 ÷ 外六角、柔光每邊 ÷ 外框高、環的內緣壓進頭像多少、柔光 alpha
                  "hexinner": 1 - 2 * 0.07 / (3 ** 0.5 / 2), "hexpad": 0.1, "hexover": 0.5, "hexglowa": 0.55,
                  # 第五版：環的粗細 ÷ 外框高、3D 模型框寬 ÷ 頭像寬、環的前後切線（外框高的比例）
                  "hexring": 0.07, "hexmodelw": 1, "hexback": 0.25}
PIPS = SHAPES_DEFAULT["pips"]          # frame() 開頭照 dump 的 shapes.pips 換掉（同 Core/Shapes.lua 的 Shapes.PIPS）
DESC = 0.2                              # justifyV BOTTOM：基線 ＝ 文字框下緣 − DESC × 字級


def pips_file(w, h):
    """同 Core/Shapes.lua 的 PipsFile：照寬高比挑最接近的那張（比 log 差）"""
    a = (w / h) if (w > 0 and h > 0) else 10
    best = min(PIPS, key=lambda x: abs(np.log(a / x)))
    return f"shape-pips-{int(round(best * 100)):04d}.png"
SS = 4                                  # 形狀邊緣的超取樣倍率


def shape_mask(x1, y1, x2, y2, shape, flip, k, cut=None, cut_left=False, n=None, den=8, forkk=0.4, cut_k=0):
    """畫布像素座標的矩形（y1 在上）→ (L 遮罩, 左上整數原點)。
    shape：slant「/」（flip ＝「\」，端蓋寬 ＝ k × 高）｜pill（圓頭半徑 ＝ 高 ÷ 2）｜brush（毛筆的整張遮罩，flip ＝ 鏡像那張）｜
           segments（n 格：節距 p ＝ 寬 ÷ (n − 1/den)、每個節距右端 p ÷ den 挖空）｜其他＝矩形。
    pips：斜格（照寬高比挑的 shape-pips-*.png 拉到矩形，同 Core/Shapes.lua 的 PipsFile）。
    cut：填充的垂直切口（畫布 x）；cut_left＝切口左邊才保留（反向填充用不到，留著）；
    cut_k：切口斜成「/」（前緣切斜 edgeCut：條頂在 cut、往下每一列往左 cut_k）"""
    ox, oy = int(np.floor(x1)), int(np.floor(y1))
    W = max(1, int(np.ceil(x2)) - ox)
    H = max(1, int(np.ceil(y2)) - oy)
    im = Image.new("L", (W * SS, H * SS), 0)
    d = ImageDraw.Draw(im)
    a, b, c, e = (x1 - ox) * SS, (y1 - oy) * SS, (x2 - ox) * SS, (y2 - oy) * SS
    h = e - b
    if shape == "slant":
        cw = k * h
        pts = [(a, b), (c - cw, b), (c, e), (a + cw, e)] if flip else [(a + cw, b), (c, b), (c - cw, e), (a, e)]
        d.polygon(pts, fill=255)
    elif shape == "pill":
        d.rounded_rectangle([a, b, c, e], radius=min(h, c - a) / 2, fill=255)
    elif shape == "fork":
        # 燕尾：兩端從端點往內切 V 字缺口（缺口頂點在端蓋內側邊的中點，端蓋寬 ＝ forkk × 高）
        cw, ym = forkk * h, (b + e) / 2
        d.polygon([(a, b), (c, b), (c - cw, ym), (c, e), (a, e), (a + cw, ym)], fill=255)
    elif shape in ("shield", "hex"):
        # 盾形／六角：同一張 shape-shield.png／shape-hex.png 拉到矩形（遊戲裡是整張遮罩 SetAllPoints）
        sw, shh = max(1, int(round(c - a))), max(1, int(round(e - b)))
        src = "shape-hex.png" if shape == "hex" else "shape-shield.png"
        im.paste(tex(src).getchannel("A").resize((sw, shh), Image.LANCZOS), (int(round(a)), int(round(b))))
    elif shape == "brush":
        # 毛筆（朱印的條）：同一張 craft-brush.png 拉到矩形，鏡像用預先翻好的 craft-brush-r.png（同 Core/Shapes.lua 的 WHOLE_FILE）
        sw, shh = max(1, int(round(c - a))), max(1, int(round(e - b)))
        src = "craft-brush-r.png" if flip else "craft-brush.png"
        im.paste(tex(src).getchannel("A").resize((sw, shh), Image.LANCZOS), (int(round(a)), int(round(b))))
    elif shape == "pips":
        sw, shh = max(1, int(round(c - a))), max(1, int(round(e - b)))
        im.paste(tex(pips_file(c - a, e - b)).getchannel("A").resize((sw, shh), Image.LANCZOS), (int(round(a)), int(round(b))))
    elif shape == "segments" and n and int(n) >= 1:
        d.rectangle([a, b, c, e], fill=255)
        n = int(n)
        p = (c - a) / (n - 1 / den)
        for i in range(1, n):
            gx = a + i * p - p / den
            d.rectangle([gx, 0, gx + p / den, H * SS], fill=0)
    else:
        d.rectangle([a, b, c, e], fill=255)
    if cut is not None:
        cx = (cut - ox) * SS
        if cut_k:
            # 「/」：條頂 y＝b 在 cx、每往下一列往左 cut_k ⇒ 那條線右邊清掉
            xt = cx + cut_k * b
            xb = cx - cut_k * (H * SS - b)
            d.polygon([(xt, 0), (W * SS + 1, 0), (W * SS + 1, H * SS), (xb, H * SS)], fill=0)
        elif cut_left:
            d.rectangle([0, 0, cx, H * SS], fill=0)
        else:
            d.rectangle([cx, 0, W * SS, H * SS], fill=0)
    return im.resize((W, H), Image.BOX), (ox, oy)


def comp(canvas, layer, ox, oy):
    """alpha_composite，但原點可以是負的（超出畫布的部分裁掉）"""
    if ox < 0:
        layer, ox = layer.crop((-ox, 0, layer.width, layer.height)), 0
    if oy < 0:
        layer, oy = layer.crop((0, -oy, layer.width, layer.height)), 0
    if layer.width > 0 and layer.height > 0:
        canvas.alpha_composite(layer, (ox, oy))


def paint_mask(canvas, mask_org, rgb, alpha=255):
    mask, (ox, oy) = mask_org
    layer = Image.new("RGBA", mask.size, tuple(rgb) + (255,))
    layer.putalpha(mask.point(lambda v: v * alpha // 255))
    comp(canvas, layer, ox, oy)


def fill_rect(canvas, P, x, y, w, h, rgba):
    """版面座標的矩形（x, y ＝ 左上、y 往上為正；w, h ＞ 0）半透明疊上去"""
    if w <= 0 or h <= 0:
        return
    X1, Y1 = P(x, y)
    X2, Y2 = P(x + w, y - h)
    X1, Y1, X2, Y2 = int(round(X1)), int(round(Y1)), int(round(X2)), int(round(Y2))
    if X2 <= X1 or Y2 <= Y1:
        return
    comp(canvas, Image.new("RGBA", (X2 - X1, Y2 - Y1), tuple(rgba)), X1, Y1)


def pixel_frame(canvas, P, x, y, w, h, p, out, fill=None):
    """Core/Shapes.lua 的 PixelFrame：外輪廓 ＝ (x, y, w, h) 每邊外擴 out；缺角黑框四條、內填、上左亮下右暗的斜面"""
    X0, Y0, W, H = x - out, y + out, w + 2 * out, h + 2 * out
    R = lambda l, t, r, b, c: fill_rect(canvas, P, X0 + l, Y0 - t, r - l, b - t, c)
    if fill:
        R(p, p, W - p, H - p, fill)
    R(p, p, W - p, 2 * p, (255, 255, 255, int(255 * 0.27)))        # 上（亮）
    R(p, 2 * p, 2 * p, H - 2 * p, (255, 255, 255, int(255 * 0.27)))  # 左（亮）
    R(p, H - 2 * p, W - p, H - p, (0, 0, 0, int(255 * 0.35)))       # 下（暗）
    R(W - 2 * p, 2 * p, W - p, H - 2 * p, (0, 0, 0, int(255 * 0.35)))  # 右（暗）
    for l, t, r, b in ((p, 0, W - p, p), (p, H - p, W - p, H), (0, p, p, H - p), (W - p, p, W, H - p)):
        R(l, t, r, b, (0, 0, 0, 255))


def chamfer_poly(x1, y1, x2, y2, c, corners):
    """畫布座標的矩形（y1 在上），corners 那幾個角（tl／tr／bl／br）切掉 c 的 45° 三角 → 多邊形頂點"""
    pts = []
    for k, (px, py), (dx1, dy1), (dx2, dy2) in (
            ("tl", (x1, y1), (0, c), (c, 0)), ("tr", (x2, y1), (-c, 0), (0, c)),
            ("br", (x2, y2), (0, -c), (-c, 0)), ("bl", (x1, y2), (c, 0), (0, -c))):
        if k in corners and c > 0:
            pts += [(px + dx1, py + dy1), (px + dx2, py + dy2)]
        else:
            pts.append((px, py))
    return pts


def neon_panel(canvas, P, w, h, f, col, sh):
    """Core/Shapes.lua 的 NeonPanel：面板 P ＝ 框架矩形，兩個角切 c；外框（血條色）每邊外擴 t、切角 c ＋ (2 − √2)t（只畫那一圈）；
    光暈：外框外面一圈寬 g、alpha 0.55，內緣最濃往外淡（glow-edge.png 的剖面 ≈ 1 − smoothstep），在外框斜邊的延長線上切齊；
    內填深色 alpha ＝ panelAlpha、掃描線每 4 個畫布像素一條白 0.06（出圖把畫布像素當實體像素）"""
    c, t, g = f.get("panelChamfer", 6), 1.0, sh["neonglow"]
    corners = ("tr", "bl") if f.get("panelFlip") else ("tl", "br")
    cu = c + (2 - 2 ** 0.5) * t
    X1, Y1 = P(0, 0)
    X2, Y2 = P(w, -h)
    # 光暈（先畫、在最底下）：外輪廓 U 的矩形外面 g 以內
    pad = int((t + g) * Z) + 2
    ox, oy = int(X1) - pad, int(Y1) - pad
    W, H = int(X2) + pad - ox, int(Y2) + pad - oy
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32) + 0.5
    xx, yy = xx + ox, yy + oy
    ux1, uy1, ux2, uy2 = X1 - t * Z, Y1 - t * Z, X2 + t * Z, Y2 + t * Z
    dx = np.maximum(np.maximum(ux1 - xx, xx - ux2), 0)
    dy = np.maximum(np.maximum(uy1 - yy, yy - uy2), 0)
    dist = np.sqrt(dx * dx + dy * dy) / (g * Z)
    u = np.clip(dist, 0, 1)
    a = np.where((dist > 0) & (dist < 1), 1 - (3 * u * u - 2 * u ** 3), 0) * sh["neonglowa"]
    # 切角：光暈留「離那個角 x ＋ y ≥ c_u − 2t」那一側（座標相對面板的角、往內為正）
    for k in corners:
        lx = (xx - X1) if k in ("tl", "bl") else (X2 - xx)
        ly = (yy - Y1) if k in ("tl", "tr") else (Y2 - yy)
        a = np.where(lx + ly < (cu - 2 * t) * Z, 0, a)
    layer = Image.new("RGBA", (W, H), tuple(col) + (0,))
    layer.putalpha(Image.fromarray((a * 255).astype(np.uint8)))
    comp(canvas, layer, ox, oy)
    # 外框：U（切 c_u）減掉 P（切 c）
    ring = Image.new("L", (W, H), 0)
    dr = ImageDraw.Draw(ring)
    dr.polygon([(px - ox, py - oy) for px, py in chamfer_poly(ux1, uy1, ux2, uy2, cu * Z, corners)], fill=255)
    dr.polygon([(px - ox, py - oy) for px, py in chamfer_poly(X1, Y1, X2, Y2, c * Z, corners)], fill=0)
    paint_mask(canvas, (ring, (ox, oy)), col)
    # 內填＋掃描線
    inner = Image.new("L", (W, H), 0)
    ImageDraw.Draw(inner).polygon([(px - ox, py - oy) for px, py in chamfer_poly(X1, Y1, X2, Y2, c * Z, corners)], fill=255)
    paint_mask(canvas, (inner, (ox, oy)), rgb_of(sh["neonfill"]), int(255 * f.get("panelAlpha", 0.8)))
    scan = np.zeros((H, W), np.uint8)
    rows = (np.arange(H) + oy - int(Y1)) % 4 == 0
    scan[rows, :] = 255
    scan = np.minimum(scan, np.asarray(inner))
    paint_mask(canvas, (Image.fromarray(scan), (ox, oy)), (255, 255, 255), int(255 * sh["neonscan"]))


def soft_shadow(canvas, P, x, y, w, h, sh):
    """柔和陰影：同 Core/Shapes.lua 的 ShadowPieces（三段拼，段高 h(1＋2·PAD)、左右段寬＝段高 ÷ 2）"""
    ph = h * (1 + 2 * sh["pad"])
    pw = ph / 2
    top = sh["pad"] * h + sh["dy"]
    cl, cr = h / 2, w - h / 2
    if cr < cl:
        cl = cr = w / 2
    pieces = [(cl - pw, pw, 0, .5), (cr, pw, .5, 1)]
    if cr - cl > 0:
        pieces.append((cl, cr - cl, .5, .5))
    src = tex("shape-shadow-soft.png")
    for px, pwid, l, r in pieces:
        X, Y = P(x + px, y + top)
        Wp, Hp = max(1, int(round(pwid * Z))), max(1, int(round(ph * Z)))
        if l == r:
            col = src.crop((63, 0, 65, src.height)).resize((Wp, Hp), Image.BILINEAR)
        else:
            col = src.crop((int(l * src.width), 0, int(r * src.width), src.height)).resize((Wp, Hp), Image.LANCZOS)
        comp(canvas, tint(col, (0, 0, 0), sh["alpha"]), int(round(X)), int(round(Y)))


def dashed_rect(d, x1, y1, x2, y2, col):
    for i in range(int(x1), int(x2), 8):
        d.line([i, y1, min(i + 4, x2), y1], fill=col)
        d.line([i, y2, min(i + 4, x2), y2], fill=col)
    for i in range(int(y1), int(y2), 8):
        d.line([x1, i, x1, min(i + 4, y2)], fill=col)
        d.line([x2, i, x2, min(i + 4, y2)], fill=col)


# 光環列的顏色：減益紫、增益綠、重要減益紅、減傷藍
AURA_COL = {"debuffs": (120, 40, 160), "buffs": (60, 170, 80), "important": (205, 45, 40), "defensives": (60, 110, 225)}
AURA_ROW = {"important", "defensives"}     # 一排式（同 Core/DB.lua 的 ns.AURA_ROW）：顆數 ＝ num


def aura_cells(a, name):
    """第一排每一顆的矩形 (x, 頂 y, w, h)（框座標、往上為正），同 Elements/Auras.lua 的 AnchorContainer：
    growth 第一個字母 L／R ＝ 先橫（前兩字是水平方向、後兩字是垂直），T／B ＝ 先直（前兩字是垂直方向、後兩字是水平）；
    x 是起點那一側的邊（往左長 ＝ 右緣）、y 是起點那一側的邊（往上長 ＝ 底）。
    centerOn（重要減益）：x 是前 n 顆的中點 ⇒ 起點往左推 (n·w ＋ (n−1)·sp) ÷ 2（只對往右長的橫排，同 AuraRecords.CenterShift）。
    顆數：一排式（重要減益、減傷）＝ num；增益／減益 ＝ min(每排, 上限)"""
    g = a.get("growth", "LRBT")
    w, h, sp = a.get("w", 20), a.get("h", 20), a.get("spacing", 1)
    if name in AURA_ROW:
        n = int(a.get("num", 1))
    else:
        n = int(min(a.get("perRow", 8), a.get("maxCount", 8)))
    vertical = g[0] in "TB"
    hdir, vdir = (g[2:], g[:2]) if vertical else (g[:2], g[2:])
    left = hdir == "RL"
    up = vdir == "BT"
    x0 = a["x"]
    c = int(a.get("centerOn") or 0)
    if c > 0 and not left and not vertical:
        x0 -= (c * w + (c - 1) * sp) / 2
    out = []
    for i in range(n):
        if vertical:
            x = x0 - w if left else x0
            y = a["y"] + (i + 1) * h + i * sp if up else a["y"] - i * (h + sp)
        else:
            x = x0 - (i + 1) * w - i * sp if left else x0 + i * (w + sp)
            y = a["y"] + h if up else a["y"]
        out.append((x, y, w, h))
    return out


def aura_row(d, P, a, name="debuffs", ghost=False, canvas=None):
    """光環列（第一排、實際顆數上限）。關著的列只有 ghost（--casting）時畫：半透明（疊在底下的東西上）＋虛線框"""
    if not a or not a.get("w"):
        return
    on = a.get("enabled") is not False and a.get("enabled") is not None
    if not on and not ghost:
        return
    col = AURA_COL.get(name, (120, 40, 160))
    for x, y, w, h in aura_cells(a, name):
        X, Y = P(x, y)
        box = [X, Y, X + w * Z - 1, Y + h * Z - 1]
        if on:
            d.rectangle(box, fill=col + (255,), outline=(0, 0, 0, 255))
        else:
            if canvas is not None:
                # 半透明要真的疊上去：在 RGBA 畫布上直接畫是「取代」不是混色
                patch = Image.new("RGBA", (int(box[2] - box[0] + 1), int(box[3] - box[1] + 1)), col + (90,))
                canvas.alpha_composite(patch, (int(box[0]), int(box[1])))
            dashed_rect(d, *box, col + (255,))


CAST_COL = {"player": (240, 190, 60), "pet": (240, 190, 60), "party": (240, 190, 60)}   # 施法中的填充（出圖用的假色）
ICON_COL = {"raidtarget": (250, 210, 60), "leader": (230, 160, 40), "status": (90, 200, 120), "pvp": (220, 60, 60),
            "role": (90, 150, 240), "inspect": (200, 200, 210), "happiness": (120, 220, 120),
            "readycheck": (80, 230, 80)}
ICON_TAG = {"raidtarget": "R", "leader": "L", "status": "S", "pvp": "P", "role": "r", "inspect": "I", "happiness": "h",
            "readycheck": "RC"}


def frame(canvas, ox, oy, r, case="none", castbar=False, casting=False):
    """ox, oy：框 TOPLEFT 在畫布上的像素位置。座標 y 往下為負（同 MUF 元件座標）"""
    P = lambda x, y: (ox + x * Z, oy - y * Z)
    f, unit = r["frame"], r["unit"]
    d = ImageDraw.Draw(canvas)
    # 1. 墨跡（最底層）。color：accent ＝ 朱色、unit ＝ 血條色（水彩）、其餘墨色；不透明度 0.92 × alphaScale（水彩 0.78）
    hcol = HP_COL.get(unit, HOSTILE)
    ink = r.get("ink")
    if ink:
        for lay in ink["layers"]:
            im = tex(lay["file"]).resize((max(1, int(ink["w"] * Z)), max(1, int(ink["h"] * Z))), Image.LANCZOS)
            if ink.get("flip"):
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            x, y = P(ink["left"], ink["top"])
            c = lay.get("color")
            rgb = ACCENT if c == "accent" else (hcol if c == "unit" else INK)
            comp(canvas, tint(im, rgb, 0.92 * (ink.get("alphaScale") or 1)), int(x), int(y))
    sh = dict(SHAPES_DEFAULT, **{k: v for k, v in (r.get("shapes") or {}).items() if v is not None})
    global PIPS
    PIPS = sh["pips"]
    # 1b. 底板（frame.panel，Core/UnitFrame.lua 的 ns.ApplyPanel）：HUD 皮＝半透明黑＋1px 職業色邊；像素＝PixelFrame
    if f.get("panel"):
        a = f.get("panelAlpha", 0.6)
        if f.get("panelStyle") == "neon":
            neon_panel(canvas, P, f["w"], f["h"], f, hcol, sh)
        elif f.get("panelStyle") == "pixel":
            pixel_frame(canvas, P, 0, 0, f["w"], f["h"], f.get("panelPixel", 2), 0,
                        rgb_of(sh["pixfill"]) + (int(255 * a),))
        else:
            fill_rect(canvas, P, 0, 0, f["w"], f["h"], (0, 0, 0, int(255 * a)))
            x1, y1 = P(0, 0); x2, y2 = P(f["w"], -f["h"])
            d.rectangle([x1, y1, x2 - 1, y2 - 1], outline=HP_COL["player"] + (255,), width=1)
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
    K = sh["k"]
    DEN = sh["segden"]
    FK = sh["forkk"]

    def ocol(e, default=(0, 0, 0)):
        """外框色（outlineColor）：表 ＝ 那個色、"unit" ＝ 血條色、沒有 ＝ default"""
        c = e.get("outlineColor")
        if c == "unit":
            return hcol
        return rgb_of(c, default) if isinstance(c, dict) else default
    shaped = lambda e: e.get("shape") in ("slant", "pill", "segments", "brush", "pips")
    capped = lambda e: e.get("shape") in ("slant", "pill")
    # 內容鋪滿矩形、不畫 1px 邊的條：有形狀，或開了粗外框（Core/Shapes.lua 的 OwnsBorder）
    owns = lambda e: shaped(e) or (e.get("outline") or 0) > 0

    def bar_bg(e):
        x1, y1 = P(e["x1"], e["y1"]); x2, y2 = P(e["x2"], e["y2"])
        if owns(e):
            m = shape_mask(x1, y1, x2, y2, e.get("shape"), e.get("shapeFlip"), K, n=e.get("segments"), den=DEN)
            paint_mask(canvas, m, (12, 12, 14))
            rim = e.get("pipRim") or 0
            if rim > 0:
                # 空格上緣亮線（Elements/Health.lua 的 pipRim）：條頂 1 畫布像素、跟著同一張形狀遮罩切；填充等一下蓋在上面
                top = np.zeros(np.asarray(m[0]).shape, np.uint8)
                top[max(0, int(round(y1)) - m[1][1]), :] = 255
                paint_mask(canvas, (Image.fromarray(np.minimum(top, np.asarray(m[0]))), m[1]), (255, 255, 255),
                           int(255 * min(1, rim)))
            return
        d.rectangle([x1, y1, x2 - 1, y2 - 1], fill=(12, 12, 14, 255))

    def bar_fill(e, col, frac, segs=0):
        x1, y1 = P(e["x1"], e["y1"]); x2, y2 = P(e["x2"], e["y2"])
        if owns(e):
            # 形狀的條：內容鋪滿矩形（沒有內縮），填充的右端是垂直切口；邊框是底下的襯底（bar_under）
            # 斜的前緣（edgeCut，只對斜格生效，同 Elements/Health.lua）：StatusBar 讓出 c ＝ K × 高、前緣外補楔形
            # ⇒ 斜邊頂端在 起點 ＋ c ＋ 值 × (寬 − c)、底端往回 c（值 0／1 剛好疊在條兩端的斜邊上）
            if e.get("edgeCut") and e.get("shape") == "pips":
                c = K * (y2 - y1)
                cut = x1 + c + (x2 - x1 - c) * frac
            else:
                cut = x1 + (x2 - x1) * frac
            paint_mask(canvas, shape_mask(x1, y1, x2, y2, e.get("shape"), e.get("shapeFlip"), K,
                                          cut=cut, n=e.get("segments"), den=DEN,
                                          cut_k=K if (e.get("edgeCut") and e.get("shape") == "pips") else 0), col)
            return
        d.rectangle([x1 + Z, y1 + Z, x1 + (x2 - x1) * frac - 1, y2 - 1 - Z], fill=tuple(col) + (255,))
        for k in range(1, segs):
            xx = x1 + (x2 - x1) * k / segs
            d.line([xx, y1, xx, y2], fill=(0, 0, 0, 255), width=Z)
        d.rectangle([x1, y1, x2 - 1, y2 - 1], outline=(0, 0, 0, 255), width=1)

    def spark(e):
        """尾端亮點（Elements/Health.lua）：填充遠端 1 單位白線、外面 3 單位柔光（白 0.5）、填充上緣 1 像素白 0.45"""
        x1, y1 = P(e["x1"], e["y1"]); x2, y2 = P(e["x2"], e["y2"])
        ins = 0 if owns(e) else Z                  # 矩形條的內容內縮 1px 邊
        fx = x1 + (x2 - x1) * e["frac"]
        top, bot = y1 + ins, y2 - ins
        gw = 3 * Z
        prof = (1 - np.abs(np.linspace(-1, 1, int(gw))) ** 2) * 0.5 * 255
        glow = Image.new("RGBA", (int(gw), max(1, int(bot - top))), (255, 255, 255, 0))
        glow.putalpha(Image.fromarray(np.tile(prof.astype(np.uint8), (glow.height, 1))))
        comp(canvas, glow, int(fx - Z / 2 - gw / 2), int(top))
        d.rectangle([fx - Z, top, fx - 1, bot - 1], fill=(255, 255, 255, 255))
        comp(canvas, Image.new("RGBA", (max(1, int(fx - x1 - ins)), 1), (255, 255, 255, int(255 * 0.45))),
             int(x1 + ins), int(top))

    def bar(e, col, frac, segs=0):
        bar_bg(e)
        bar_fill(e, col, frac, segs)

    def backing(e, x, y, w, h, shape, t):
        """襯底（外擴 t）與硬陰影（襯底的外輪廓往右下偏 shadowOffset），同 Core/Shapes.lua 的 Backing。
        shape：條／頭像的形狀（端蓋斜邊的斜率 k：斜切 K、燕尾 2·forkk；襯底左右外擴 t(√(1＋k²)＋k)，斜邊才跟上下邊一樣粗）。
        襯底色＝外框色（outlineColor），沒有就黑"""
        cap = "slant" if shape == "pips" else (shape if shape in ("slant", "pill", "fork", "shield") else "rect")
        kk = K if cap == "slant" else (2 * FK if cap == "fork" else 0)
        ex = t * ((1 + kk * kk) ** 0.5 + kk)
        if e.get("shadow") == "hard":
            dd = e.get("shadowOffset", sh["hard"])
            x1, y1 = P(x - ex + dd, y + t - dd); x2, y2 = P(x + w + ex + dd, y - h - t - dd)
            hs = shape if (shape in ("segments", "pips") and t <= 0) else cap
            paint_mask(canvas, shape_mask(x1, y1, x2, y2, hs, e.get("shapeFlip"), K, n=e.get("segments"), den=DEN),
                       (0, 0, 0), int(255 * max(0, min(1, e.get("shadowAlpha", 1)))))
        if t > 0:
            x1, y1 = P(x - ex, y + t); x2, y2 = P(x + w + ex, y - h - t)
            paint_mask(canvas, shape_mask(x1, y1, x2, y2, cap, e.get("shapeFlip"), K, forkk=FK), ocol(e))

    def bar_under(e):
        """柔和陰影／硬陰影＋襯底（遊戲畫在條最底下那層 − 1 的子框，Core/Shapes.lua 的 ApplyBar）。
        襯底：粗外框 outline；沒有的話端蓋形狀外擴 P.Pixel(1)（dump 裡＝1）；分格與矩形不畫"""
        x, y, w, h = e["x"], e["y"], e["w"], e["h"]
        if e.get("shadow") == "soft":
            soft_shadow(canvas, P, x, y, w, h, sh)
        t = e.get("outline") or 0
        if t <= 0 and capped(e) and e.get("border", True) is not False:
            t = 1
        backing(e, x, y, w, h, e.get("shape"), t)

    def hex_ring_size(p, sh):
        """Core/Shapes.lua 的 HexRingSize：頭像矩形 → 環的外六角、柔光"""
        c30 = 3 ** 0.5 / 2
        rw = max(0, p["w"] - 2 * sh["hexover"]) / sh["hexinner"]
        rh = max(0, p["h"] - 2 * sh["hexover"] / c30) / sh["hexinner"]
        pad = sh["hexpad"] * rh
        return rw, rh, rw + 2 * pad, rh + 2 * pad

    def popout(p):
        return p.get("shape") == "hex" and p.get("mode") == "3d" and (p.get("popout") or 0) > 0

    def hex_model_box(p):
        """Core/Shapes.lua 的 HexModelBox（預設寬 HEX_MODEL_W）：模型框半寬 a、下緣離頭像矩形頂多遠（下角藏在環帶外側 1/4）"""
        c30 = 3 ** 0.5 / 2
        rw, rh = hex_ring_size(p, sh)[:2]
        a = sh["hexmodelw"] * p["w"] / 2
        if rw <= 0 or rh <= 0:
            return a, 0.75 * p["h"]
        dd = rh * (1 - sh["hexring"] / (4 * c30)) - a * rh / (2 * rw)
        return a, dd - (rh - p["h"]) / 2

    def hex_ring(p, part):
        """六角框：環的外六角 ＝ (頭像 − 2·重疊量) ÷ 內外比，中心對齊（同 Core/Shapes.lua 的 HexRingSize）；上血條色（ringColor unit）。
        part：all 整圈、back 頂上的「∧」（texcoord 0..hexback）、front 其餘（同 Elements/Portrait.lua 的前後兩段）"""
        rw, rh = hex_ring_size(p, sh)[:2]
        cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
        im = tex("portrait-hexring.png").resize((max(1, int(round(rw * Z))), max(1, int(round(rh * Z)))), Image.LANCZOS)
        arr = np.asarray(im).astype(np.float32)
        col = np.array(ring_rgb(p), np.float32) / 255
        arr[..., :3] = arr[..., :3] * col
        cut = int(round(arr.shape[0] * sh["hexback"]))
        if part == "back":
            arr[cut:, :, 3] = 0
        elif part == "front":
            arr[:cut, :, 3] = 0
        X, Y = P(cx - rw / 2, cy + rh / 2)
        comp(canvas, Image.fromarray(arr.astype(np.uint8), "RGBA"), int(round(X)), int(round(Y)))

    def hex_plate(p):
        """V 形底板（Elements/Portrait.lua：頭頂凸出時在前框那一層、環的底下）：portrait-hexplate.png 拉到環的矩形、不上色"""
        rw, rh = hex_ring_size(p, sh)[:2]
        cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
        im = tex("portrait-hexplate.png").resize((max(1, int(round(rw * Z))), max(1, int(round(rh * Z)))), Image.LANCZOS)
        X, Y = P(cx - rw / 2, cy + rh / 2)
        comp(canvas, im, int(round(X)), int(round(Y)))

    def ring_rgb(p):
        c = p.get("ringColor")
        if c == "unit":
            return hcol
        return rgb_of(c, (255, 255, 255)) if isinstance(c, dict) else (255, 255, 255)

    def hex_glow(p):
        """六角框外的柔光（Elements/Portrait.lua：頭像的子框、層級 1）：血條色、alpha 0.55"""
        _, _, gw, gh = hex_ring_size(p, sh)
        cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
        im = tex("portrait-hexglow.png").resize((max(1, int(round(gw * Z))), max(1, int(round(gh * Z)))), Image.LANCZOS)
        X, Y = P(cx - gw / 2, cy + gh / 2)
        comp(canvas, tint(im, ring_rgb(p), sh["hexglowa"]), int(round(X)), int(round(Y)))

    def power_spark(e, col, frac):
        """能量條前緣亮點（Elements/Power.lua 的 spark）：shape-shadow-soft.png 縮成 條高 × 3 ＋ 4 見方、能量色 0.85；
        白芯同一張圖 3 × 2、白 0.95，中心都在填充的前緣（出圖照從左往右填）"""
        fx = e["x"] + e["w"] * frac
        cy = e["y"] - e["h"] / 2
        gs = e["h"] * 3 + 4
        for size, rgb, a in (((gs, gs), col, 0.85), ((3, 2), (255, 255, 255), 0.95)):
            im = tex("shape-shadow-soft.png").resize((max(1, int(round(size[0] * Z))), max(1, int(round(size[1] * Z)))),
                                                     Image.LANCZOS)
            X, Y = P(fx - size[0] / 2, cy + size[1] / 2)
            comp(canvas, tint(im, rgb, a), int(round(X)), int(round(Y)))

    def portrait(p):
        x, y, w, h = p["x"], p["y"], p["w"], p["h"]
        x1, y1 = P(x, y); x2, y2 = P(x + w, y - h)
        if p.get("shadow") == "soft":
            soft_shadow(canvas, P, x, y, w, h, sh)
        # 粗外框與硬陰影（新粗獷）：方形＝矩形、圓形＝膠囊（寬＝高就是圓）、斜切照斜切（Elements/Portrait.lua）
        po = p.get("outline") or 0
        if po > 0 or p.get("shadow") == "hard":
            pshape = {"slant": "slant", "circle": "pill", "shield": "shield"}.get(p.get("shape"), "rect")
            # 斜切／盾形頭像開了描邊（border）而沒有粗外框：襯底外擴 1（遊戲裡是 Media.BorderInset），影子照它偏
            pt = po if po > 0 else (1 if (p.get("shape") in ("slant", "shield") and p.get("border")) else 0)
            backing(p, x, y, w, h, pshape, pt)
        if p.get("shape") == "circle":
            if p.get("ring") == "white":
                rw = p.get("ringWidth", 2)
                X1, Y1 = P(x - rw, y + rw); X2, Y2 = P(x + w + rw, y - h - rw)
                d.ellipse([X1, Y1, X2, Y2], fill=(255, 255, 255, 255))
            d.ellipse([x1, y1, x2, y2], fill=(70, 66, 80, 255))
            d.ellipse([x1 + (x2 - x1) * .3, y1 + (y2 - y1) * .18, x2 - (x2 - x1) * .3, y1 + (y2 - y1) * .6], fill=(150, 140, 160, 255))
        elif p.get("shape") in ("shield", "hex"):
            # 盾形（紋章）、六角（鬥陣特攻）：底色＋臉都裁在同一張整張遮罩裡
            m, org = shape_mask(x1, y1, x2, y2, p.get("shape"), None, K)
            if p.get("shape") == "hex" and p.get("bgColor") == "unit":
                # 單位色底（第五版）：血條色 × bgAlpha（Elements/Portrait.lua 登記 portraitBg）
                paint_mask(canvas, (m, org), hcol, int(255 * (p.get("bgAlpha") if p.get("bgAlpha") is not None else 0.25)))
            else:
                paint_mask(canvas, (m, org), rgb_of(p.get("bg"), (70, 66, 80)) if p.get("shape") == "hex" else (70, 66, 80))
            pop = p.get("popout") or 0
            if popout(p):
                # 頭頂凸出（Elements/Portrait.lua）：3D 模型框 ＝ 頭像中心左右各 a（頭像寬 × HEX_MODEL_W ÷ 2）、上緣往上 popout、
                # 下緣 ＝ HexModelBox（兩個下角藏在環帶外側 1/4）。
                # 模型畫成灰塊（半透明，看得到它佔到哪），上面一顆亮一點的頭（在框的上半，冒出六角頂），不裁遮罩（遊戲裡也沒有）。
                # 環頂上的「∧」在模型底下（頭像框自己的 OVERLAY）⇒ 先畫，灰塊蓋在上面；其餘在模型之上（下面 ring 那一段才畫）
                if p.get("ring") == "hex":
                    hex_ring(p, "back")
                ma, mbot = hex_model_box(p)
                MX1, MY1 = P(x + w / 2 - ma, y + pop); MX2, MY2 = P(x + w / 2 + ma, y - mbot)
                lay = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
                dl = ImageDraw.Draw(lay)
                dl.rectangle([MX1, MY1, MX2, MY2], fill=(120, 112, 132, 150), outline=(255, 220, 60, 200))
                hw_ = (MX2 - MX1) * .3
                cxm = (MX1 + MX2) / 2
                dl.ellipse([cxm - hw_, MY1 + 1 * Z, cxm + hw_, MY1 + (MY2 - MY1) * .55], fill=(170, 160, 180, 255))
                canvas.alpha_composite(lay)
            else:
                face = Image.new("L", m.size, 0)
                ImageDraw.Draw(face).ellipse([x1 - org[0] + (x2 - x1) * .25, y1 - org[1] + (y2 - y1) * .15,
                                              x2 - org[0] - (x2 - x1) * .25, y1 - org[1] + (y2 - y1) * .55], fill=255)
                paint_mask(canvas, (ImageChops.multiply(face, m), org), (150, 140, 160))
        elif p.get("shape") == "slant":
            flip = p.get("shapeFlip")
            if p.get("border"):
                X1, Y1 = P(x - 1, y + 1); X2, Y2 = P(x + w + 1, y - h - 1)
                paint_mask(canvas, shape_mask(X1, Y1, X2, Y2, "slant", flip, K), ocol(p),
                           int(255 * (p["outlineColor"].get("a", 1) if isinstance(p.get("outlineColor"), dict) else 1)))
            m, org = shape_mask(x1, y1, x2, y2, "slant", flip, K)
            paint_mask(canvas, (m, org), (70, 66, 80))
            # 臉：一顆亮一點的橢圓，一樣裁在斜切裡
            face = Image.new("L", m.size, 0)
            fx1, fy1 = x1 - org[0] + (x2 - x1) * .3, y1 - org[1] + (y2 - y1) * .18
            fx2, fy2 = x2 - org[0] - (x2 - x1) * .3, y1 - org[1] + (y2 - y1) * .6
            ImageDraw.Draw(face).ellipse([fx1, fy1, fx2, fy2], fill=255)
            paint_mask(canvas, (ImageChops.multiply(face, m), org), (150, 140, 160))
        else:
            # 方形頭像畫成半透明（經典的 3D 模型墊在條底下，條的填充要看得到）。
            # 圖內縮（新粗獷）：底色鋪滿、模型往內縮 ⇒ 露出一圈底色
            ins = p.get("inset") or 0
            if ins > 0:
                d.rectangle([x1, y1, x2, y2], fill=rgb_of(p.get("bg"), (40, 40, 40)) + (255,))
                d.rectangle([x1 + ins * Z, y1 + ins * Z, x2 - ins * Z, y2 - ins * Z], fill=(70, 66, 80, 255))
            else:
                d.rectangle([x1, y1, x2, y2], fill=(70, 66, 80, 200),
                            outline=(0, 0, 0, 255) if (p.get("border") and po <= 0) else None)
        if p.get("ring") == "hex":
            # 頭頂凸出時「∧」已經畫在模型底下（見上面），這裡先畫 V 形底板（蓋住模型的長方形下緣）再畫其餘；2D 畫整圈
            if popout(p):
                hex_plate(p)
            hex_ring(p, "front" if popout(p) else "all")
        if p.get("ring") == "pixel":
            rw = p.get("ringWidth", 2)
            pixel_frame(canvas, P, x, y, w, h, rw, rw)
        if p.get("ring") == "seal":
            # 印章（朱印）：頭像短邊 ÷ (inner ＋ SEAL_OVERLAP) 見方、中心對齊頭像、上朱色（Elements/Portrait.lua）
            side = min(p["w"], p["h"]) / (sh["sealinner"] + sh["sealover"])
            cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
            im = tex("craft-seal.png").resize((max(1, int(round(side * Z))),) * 2, Image.LANCZOS)
            X, Y = P(cx - side / 2, cy + side / 2)
            comp(canvas, tint(im, ACCENT), int(round(X)), int(round(Y)))
        if p.get("ring") == "enso":
            R = min(p["w"], p["h"]) / 2
            half = R / 0.70
            cx, cy = p["x"] + p["w"] / 2, p["y"] - p["h"] / 2
            im = tex("ink-enso.png").resize((int(2 * half * Z), int(2 * half * Z)), Image.LANCZOS)
            if p.get("ringFlip"):
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
            X, Y = P(cx - half, cy + half)
            canvas.alpha_composite(tint(im, INK), (int(X), int(Y)))

    def decor(dc):
        """框的裝飾（frame.decor）：color unit ＝ 血條色、accent ＝ 自己的職業色（出圖用玩家的色）、表 ＝ 那個色"""
        c = dc.get("color")
        alpha = 1.0
        if c == "unit":
            rgb = hcol
        elif isinstance(c, dict):
            rgb = tuple(int(255 * c.get(k, 1)) for k in ("r", "g", "b"))
            alpha = c.get("a", 1)
        else:
            rgb = HP_COL["player"]
        x1, y1 = P(dc["x"], dc["y"]); x2, y2 = P(dc["x"] + dc["w"], dc["y"] - dc["h"])
        if dc.get("hairline"):
            # 1 實體像素的細線（Core/Shapes.lua 的 ApplyDecor）：出圖畫 1 畫布像素、不套形狀
            comp(canvas, Image.new("RGBA", (max(1, int(round(x2 - x1))), 1), tuple(rgb) + (int(255 * alpha),)),
                 int(round(x1)), int(round(y1)))
            return
        if dc.get("tex") in ("heart", "diamond"):
            # 像素愛心／紋章的菱形：同一張 shape-heart.png／shape-diamond.png（白色剪影），上色後拉到矩形
            src = "shape-heart.png" if dc.get("tex") == "heart" else "shape-diamond.png"
            im = tex(src).resize((max(1, int(round(x2 - x1))), max(1, int(round(y2 - y1)))), Image.LANCZOS)
            comp(canvas, tint(im, rgb, alpha), int(round(x1)), int(round(y1)))
            return
        paint_mask(canvas, shape_mask(x1, y1, x2, y2, dc.get("shape"), dc.get("flip"), K), rgb, int(255 * alpha))

    # 條的遮罩方向同 Core/Shapes.lua 的 BarFlip：毛筆的起筆一律在填充的起點（從右往左填才用鏡像），其餘照 shapeFlip
    bar_flip = lambda e: (e.get("fillDirection") == "rtl") if e.get("shape") == "brush" else e.get("shapeFlip")
    rect = lambda e: {"x1": e["x"], "y1": e["y"], "x2": e["x"] + e["w"], "y2": e["y"] - e["h"],
                      "shape": e.get("shape"), "shapeFlip": bar_flip(e),
                      "segments": e.get("segments"), "outline": e.get("outline"),
                      "pipRim": e.get("pipRim"), "edgeCut": e.get("edgeCut")}
    under = lambda e: owns(e) or e.get("shadow") in ("soft", "hard")
    mp, hp, p = r.get("mpbar"), r["hpbar"], r.get("portrait")
    layers = []                                   # (層級, 先後, 畫法)

    def bg_level(e, default):
        """底色的層級：bgLevel 沒設或寫 false（樣式拿掉獨立底色框）＝ 跟條同層"""
        v = e.get("bgLevel")
        return e.get("level", default) if v is None or v is False else v
    under_level = lambda e: max(0, min(e.get("level", 0), bg_level(e, 0)) - 1)
    if mp and mp.get("enabled", True) is not False:
        layers.append((mp.get("level", 0), 0, lambda: bar(rect(mp), (40, 110, 230), 0.8)))
        if mp.get("spark"):
            layers.append((mp.get("level", 0) + 2, 0, lambda: power_spark(mp, (40, 110, 230), 0.8)))
        if under(mp):
            layers.append((under_level(mp), -1, lambda: bar_under(mp)))
    if p and p.get("enabled", True) is not False:
        layers.append((p.get("level", 3), 1, lambda: portrait(p)))
        if p.get("ring") == "hex":
            layers.append((1, -3, lambda: hex_glow(p)))
    for dc in f.get("decor") or []:
        layers.append((dc.get("level", 2), -2, lambda dc=dc: decor(dc)))
    layers.append((bg_level(hp, 4), 0, lambda: bar_bg(rect(hp))))
    layers.append((hp.get("level", 4), 2, lambda: bar_fill(rect(hp), hcol, 0.72)))
    if hp.get("spark"):
        layers.append((hp.get("level", 4), 3, lambda: spark(dict(rect(hp), frac=0.72))))
    if under(hp):
        layers.append((under_level(hp), -1, lambda: bar_under(hp)))
    for _, _, fn in sorted(layers, key=lambda t: (t[0], t[1])):
        fn()
    below = r.get("below") or {}
    if case in ("mana", "both") and below.get("manabar"):
        # 魔力小條：雙胞胎照抄能量條的形狀、外框、陰影（Core/UnitFrame.lua 的 ManaBarLayout），同條的畫法
        mb = below["manabar"]
        if "x" in mb:
            if under(mb):
                bar_under(mb)
            bar(rect(mb), (60, 120, 255), 0.55)
        else:
            bar(mb, (60, 120, 255), 0.55)
    cpb = below.get("classpower_both") if case == "both" else below.get("classpower")
    if case in ("cp", "both") and (cpb or below.get("classpower")):
        bar(cpb or below["classpower"], (240, 160, 40), 0.6, segs=5)
    # 5. 文字（框層文字是框座標；條的文字相對條的 TOPLEFT）
    def slant_box(t, x, y):
        """斜切底板（Elements/Texts.lua 的 boxStyle slant）：斜切黑底、斜條那一側（鏡像時右）一條強調色斜條，不畫邊框。
        回傳字的左右內距（版面單位）"""
        w, h, flip = t["w"], t["h"], t.get("boxFlip")
        cw = K * h
        x2, y2 = x + w * Z, y + h * Z
        paint_mask(canvas, shape_mask(x, y, x2, y2, "slant", flip, K), (0, 0, 0), int(255 * (t.get("boxAlpha") or 0.68)))
        sw = (cw + sh["stripe"]) * Z
        sx1, sx2 = (x2 - sw, x2) if flip else (x, x + sw)
        paint_mask(canvas, shape_mask(sx1, y, sx2, y2, "slant", flip, K), HP_COL["player"] if t.get("boxAccent") else (0, 0, 0))
        base = t.get("boxPad", 3)
        side = base + t.get("boxPadL", 0) + cw
        return (base, side) if flip else (side, base)

    def brutal_box(t, x, y):
        """新粗獷底板（Elements/Texts.lua 的 boxStyle brutal／brutalDark）：硬陰影（外輪廓往右下 3）、粗黑框（boxOutline，
        預設 1.5）、白／黑底。回傳字的左右內距（版面單位）"""
        o, dd = t.get("boxOutline", 1.5), 3
        w, h = t["w"], t["h"]
        d.rectangle([x + (dd - o) * Z, y + (dd - o) * Z, x + (w + o + dd) * Z, y + (h + o + dd) * Z], fill=(0, 0, 0, 255))
        d.rectangle([x - o * Z, y - o * Z, x + (w + o) * Z, y + (h + o) * Z], fill=(0, 0, 0, 255))
        v = 0 if t.get("boxStyle") == "brutalDark" else 255
        d.rectangle([x, y, x + w * Z, y + h * Z], fill=(v, v, v, int(255 * (t.get("boxAlpha") or 1))))
        pad = t.get("boxPad", 3)
        return pad, pad

    def ribbon_box(t, x, y):
        """緞帶底板（Elements/Texts.lua 的 boxStyle ribbon）：燕尾外框（外擴 boxOutline，左右 t(√(1＋0.8²)＋0.8)）、
        血條色的燕尾底、疊黑 0.45。回傳字的左右內距（版面單位：內距 3 ＋ 端蓋寬）"""
        o = t.get("boxOutline", 0.9)
        w, h = t["w"], t["h"]
        kk = 2 * FK
        ex = o * ((1 + kk * kk) ** 0.5 + kk)
        if o > 0:
            paint_mask(canvas, shape_mask(x - ex * Z, y - o * Z, x + (w + ex) * Z, y + (h + o) * Z, "fork", None, K, forkk=FK),
                       ocol(t, (0, 0, 0)))
        m = shape_mask(x, y, x + w * Z, y + h * Z, "fork", None, K, forkk=FK)
        paint_mask(canvas, m, hcol)
        paint_mask(canvas, m, (0, 0, 0), int(255 * 0.45))
        pad = t.get("boxPad", 3) + FK * h
        return pad, pad

    def chip_box(t, x, y):
        """小籤（Elements/Texts.lua 的 boxStyle chip）：近白的「/」底（斜切端蓋）、不畫邊框。回傳字的左右內距（版面單位）"""
        w, h = t["w"], t["h"]
        paint_mask(canvas, shape_mask(x, y, x + w * Z, y + h * Z, "slant", t.get("boxFlip"), K), (245, 245, 242),
                   int(255 * (t.get("boxAlpha") or 1)))
        pad = t.get("boxPad", 3)
        return pad + t.get("boxPadL", 0), t.get("boxPadR", pad)

    def badge_box(t, x, y):
        """小牌（Elements/Texts.lua 的 boxStyle badge）：深色底 (0.16, 0.18, 0.24)＋淺色 1px 邊 (0.86, 0.88, 0.92)、矩形"""
        w, h = t["w"], t["h"]
        d.rectangle([x, y, x + w * Z - 1, y + h * Z - 1], fill=(41, 46, 61, int(255 * (t.get("boxAlpha") or 1))),
                    outline=(219, 224, 235, 255), width=1)
        pad = t.get("boxPad", 3)
        return pad, pad

    def paper_box(t, x, y):
        """宣紙名條（Elements/Texts.lua 的 boxStyle paper）：craft-paper.png 拉到底板矩形、保留紙色，沒有邊框。
        回傳字的左右內距（版面單位）：左 ＝ boxPad ＋ boxPadL、右 ＝ boxPadR（沒給 ＝ boxPad）"""
        w, h = t["w"], t["h"]
        im = tex("craft-paper.png").resize((max(1, int(round(w * Z))), max(1, int(round(h * Z)))), Image.LANCZOS)
        comp(canvas, im, int(round(x)), int(round(y)))
        pad = t.get("boxPad", 3)
        return pad + t.get("boxPadL", 0), t.get("boxPadR", pad)

    def texts(lst, bx, by):
        for t in lst or []:
            s = text_of(t.get("pattern", ""), unit, r.get("fakeName"))
            off = t.get("enabled", True) is False
            if s and off and SHOW_OFF:
                # --off：預設關的文字也畫出來（青色），看「打勾之後」會落在哪、撞不撞名字
                x, y = P(bx + t["x"], by + t["y"])
                draw_text(canvas, x, y, t["w"] * Z, t["h"] * Z, s, t.get("size") or 12, t.get("justifyH"),
                          t.get("justifyV"), (90, 230, 255), False, outline=t.get("flags", "OUTLINE") != "")
            if s and not off:
                x, y = P(bx + t["x"], by + t["y"])
                w, box = t["w"], t.get("box")
                if box and t.get("boxStyle") == "slant":
                    pl, pr = slant_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                elif box and t.get("boxStyle") in ("brutal", "brutalDark"):
                    pl, pr = brutal_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                elif box and t.get("boxStyle") == "ribbon":
                    pl, pr = ribbon_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                elif box and t.get("boxStyle") == "badge":
                    pl, pr = badge_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                elif box and t.get("boxStyle") == "chip":
                    pl, pr = chip_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                elif box and t.get("boxStyle") == "paper":
                    pl, pr = paper_box(t, x, y)
                    x, w, box = x + pl * Z, w - pl - pr, False
                draw_text(canvas, x, y, w * Z, t["h"] * Z, s, t.get("size") or 12, t.get("justifyH"),
                          t.get("justifyV"), rgb_of(t.get("color")), box, outline=t.get("flags", "OUTLINE") != "",
                          clip=bool(t.get("clip")))
    texts(r.get("texts"), 0, 0)
    texts(hp.get("texts"), hp["x"], hp["y"])

    def cast_bar(cb):
        """--casting：施法條施法中（Elements/Castbar.lua：覆蓋層，壓在文字之上）"""
        x, y, w, h = cb["x"], cb["y"], cb["w"], cb["h"]
        if under(cb):
            bar_under(cb)
        X1, Y1 = P(x, y); X2, Y2 = P(x + w, y - h)
        shape = cb.get("shape") if shaped(cb) else None
        flip = bar_flip(cb)
        paint_mask(canvas, shape_mask(X1, Y1, X2, Y2, shape, flip, K, n=cb.get("segments"), den=DEN), (0, 0, 0), 215)
        a = max(0.0, min(1.0, cb.get("barAlpha", 1) if cb.get("barAlpha") is not None else 1))
        paint_mask(canvas, shape_mask(X1, Y1, X2, Y2, shape, flip, K, cut=X1 + (X2 - X1) * 0.6, n=cb.get("segments"), den=DEN),
                   CAST_COL.get(unit, (255, 140, 40)), int(255 * a))
        if not owns(cb) and cb.get("border", True) is not False:
            d.rectangle([X1, Y1, X2 - 1, Y2 - 1], outline=(0, 0, 0, 255), width=1)
        ic = cb.get("icon") or {}
        if ic.get("w"):
            IX1, IY1 = P(x + ic["x"], y + ic["y"]); IX2, IY2 = P(x + ic["x"] + ic["w"], y + ic["y"] - ic["h"])
            rw = (ic.get("ringWidth") or 1) * Z
            if ic.get("shape") == "circle":
                d.ellipse([IX1, IY1, IX2 - 1, IY2 - 1], fill=(255, 255, 255, 255))
                d.ellipse([IX1 + rw, IY1 + rw, IX2 - 1 - rw, IY2 - 1 - rw], fill=(120, 60, 200, 255))
            else:
                d.rectangle([IX1, IY1, IX2 - 1, IY2 - 1], fill=(0, 0, 0, 255))
                d.rectangle([IX1 + 1, IY1 + 1, IX2 - 2, IY2 - 2], fill=(120, 60, 200, 255))
            d.ellipse([IX1 + (IX2 - IX1) * .3, IY1 + (IY2 - IY1) * .25, IX2 - (IX2 - IX1) * .3, IY2 - (IY2 - IY1) * .3],
                      fill=(255, 210, 120, 255))
        for key, s_ in (("spell", "暗影箭"), ("time", "1.2/2.5")):
            t = cb.get(key) or {}
            if t.get("w"):
                tx, ty = P(x + t.get("x", 0), y + t.get("y", 0))
                draw_text(canvas, tx, ty, t["w"] * Z, t.get("h", h) * Z, s_, t.get("size") or 11, t.get("justifyH"),
                          t.get("justifyV") or "MIDDLE", (255, 255, 255), False, outline=True)
        if cb.get("enabled") is False:
            dashed_rect(d, X1 - 2, Y1 - 2, X2 + 2, Y2 + 2, (255, 70, 70, 230))

    def small_icons():
        """--casting：小圖示（開著實心、關著虛線框）與觀察鈕"""
        items = dict(r.get("icons") or {})
        if r.get("inspect"):
            items["inspect"] = r["inspect"]
        for name, e in items.items():
            if not isinstance(e, dict) or not e.get("w"):
                continue
            X1, Y1 = P(e["x"], e["y"]); X2, Y2 = P(e["x"] + e["w"], e["y"] - e.get("h", e["w"]))
            col = ICON_COL.get(name, (255, 255, 255))
            # 就位確認只在確認的那十幾秒出現、蓋在框正中間：一律畫虛線框，不遮住底下的版面
            if e.get("enabled", True) is False or name == "readycheck":
                dashed_rect(d, X1, Y1, X2, Y2, col + (230,))
            else:
                d.rectangle([X1, Y1, X2 - 1, Y2 - 1], fill=col + (235,), outline=(0, 0, 0, 255))
            draw_text(canvas, X1, Y1, X2 - X1, Y2 - Y1, ICON_TAG.get(name, "?"), 7, "CENTER", "MIDDLE", (0, 0, 0), False,
                      outline=False)

    if casting:
        cbr = r.get("castbar")
        if cbr and cbr.get("w"):
            cast_bar(cbr)
    # 6. 光環列（有開的）
    # 重要減益／減傷（只有隊伍框有）預設不一定開：--casting 時關著的也畫（半透明＋虛線），看擺在哪、撞不撞
    for name in ("debuffs", "buffs", "important", "defensives"):
        aura_row(d, P, r.get(name), name, ghost=casting, canvas=canvas)
    if casting:
        small_icons()
    # 7. 施法條範圍、框架矩形
    cb = r.get("castbar")
    if castbar and cb and cb.get("w"):
        x1, y1 = P(cb["x"], cb["y"]); x2, y2 = P(cb["x"] + cb["w"], cb["y"] - cb["h"])
        if cb.get("shape") == "slant":
            # 斜切施法條（Styles.SlantCastbar）：畫成「/」平行四邊形的外框（斜率同條）
            cwid = K * (y2 - y1)
            pts = [(x1 + cwid, y1), (x2, y1), (x2 - cwid, y2), (x1, y2), (x1 + cwid, y1)]
            d.line(pts, fill=(255, 220, 60, 220), width=1)
        else:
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


def grid(recs, castbar, casting=False):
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
                    frame(c, int(Z * (lab + j * cw + 60)), int(Z * (y + 50)), r, case, castbar, casting)
            y += rh[(u, case)]
        yield c


def main():
    global MEDIA
    dump, MEDIA, out = sys.argv[1], sys.argv[2], sys.argv[3]
    imgs = list(grid(json.load(open(dump)), "--castbar" in sys.argv, "--casting" in sys.argv))
    img = Image.new("RGB", (imgs[0].width, imgs[0].height * 2))
    img.paste(imgs[0], (0, 0))
    img.paste(imgs[1], (0, imgs[0].height))
    img.save(out)
    print(out, img.size)


if __name__ == "__main__":
    main()
