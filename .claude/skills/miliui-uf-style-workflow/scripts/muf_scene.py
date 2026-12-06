"""照實際的畫面位置與錨定，把一款樣式的玩家＋寵物、目標＋目標的目標（dump 裡有的單位都擺）放在同一張畫面上。

    python3 muf_scene.py dump.json <插件的 Media 資料夾> out.png [mana|cp|both] [--casting]

每款樣式一張（out_<樣式>.png）。位置：沒錨定的照 frame.point／relPoint／x／y（相對畫面中心），
錨定的照 frame.anchor 貼在宿主上（同 Core/UnitFrame.lua）。看的是「框跟框之間」：圓相、名牌這類凸出框外的
東西會不會撞到隔壁的框、墨跡拖到哪裡、目標的目標與寵物有沒有讓開。玩家框的資源組合預設 mana（元素薩）。
--casting：施法條畫成施法中、小圖示畫出來（同 muf_render.py 的 --casting），看浮空的施法條跟隔壁的框、寵物的目標有沒有撞。
隊伍（dump 裡有 party）：拆成每一格（四格；frame.includeSelf 開 ⇒ 五格、selfFirst 開時自己在第 1 格，標「自己」），
照 growth／hSpacing（橫排）或自動步距 stackStep／spacing（直排）排開，同 Core/UnitFrame.lua 的 ApplyFramePosition；
隊伍的目標每一格貼它那一格（錨定時；第 n 格貼第 n 格，自己的目標條貼自己那格），不錨定照它自己的 growth 疊。
每一格的名字不一樣（PARTY_NAMES／TARGET_NAMES：六個中文字、超長、永恆版的名＋姓），看名字欄放不放得下、clip 有沒有裁乾淨。
直排的場景：muf_dump.lua 帶環境變數 MUF_PARTY_VERTICAL=1（隊伍改直排＋自動步距、隊伍的目標啟用）。
"""
import json
import os
import sys

from PIL import ImageDraw

sys.dont_write_bytecode = True       # 匯入 muf_render 時不要在技能資料夾留 __pycache__
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import muf_render as mr  # noqa: E402

FX = {"LEFT": 0, "RIGHT": 1, "CENTER": .5, "TOP": .5, "BOTTOM": .5,
      "TOPLEFT": 0, "TOPRIGHT": 1, "BOTTOMLEFT": 0, "BOTTOMRIGHT": 1}
FY = {"TOP": 1, "BOTTOM": 0, "CENTER": .5, "LEFT": .5, "RIGHT": .5,
      "TOPLEFT": 1, "TOPRIGHT": 1, "BOTTOMLEFT": 0, "BOTTOMRIGHT": 0}


# 隊伍畫面每一格的假名字：第 1 格六個中文字（團隊風格的名字欄要剛好放得下）、第 2 格超長（要被裁掉、不能有「…」）、
# 最後一格是永恆版的「名 姓」（[name] 照設定接上姓氏）
PARTY_NAMES = ["米利的好隊友", "這是一個超級無敵長的隊友名字", "坦克", "補師小明", "米利 范德瓦爾"]
TARGET_NAMES = ["六字的目標名", "一個名字非常非常長的首領目標", "小怪", "訓練假人", "目標"]


def cells_of(by):
    """隊伍與隊伍的目標拆成每一格：party1..partyN、partytarget1..partytargetN（其餘單位照原樣）"""
    cells = {u: r for u, r in by.items() if u not in ("party", "partytarget")}
    if "party" in by:
        f = by["party"]["frame"]
        inc = bool(f.get("includeSelf"))
        n = 5 if inc else 4
        me = (1 if f.get("selfFirst", True) is not False else n) if inc else None
        for key in ("party", "partytarget"):
            if key in by:
                names = PARTY_NAMES if key == "party" else TARGET_NAMES
                for i in range(1, n + 1):
                    cells[f"{key}{i}"] = dict(by[key], cell=i, me=(i == me), fakeName=names[(i - 1) % len(names)])
    return cells


def stack_offset(r, i):
    """第 i 格（從 1 起）相對第 1 格的位移（同 ns.ApplyFramePosition）"""
    if i <= 1:
        return 0, 0
    f = r["frame"]
    g = f.get("growth", "DOWN")
    n = i - 1
    if g in ("RIGHT", "LEFT"):
        step = f["w"] + f.get("hSpacing", 10)
        return (n if g == "RIGHT" else -n) * step, 0
    step = r.get("stackStep") if f.get("autoSpacing") and r.get("stackStep") else f.get("spacing", 47)
    return 0, (n if g == "UP" else -n) * step


def main():
    dump, mr.MEDIA, out = sys.argv[1], sys.argv[2], sys.argv[3]
    rest = [a for a in sys.argv[4:] if not a.startswith("--")]
    case = rest[0] if rest else "mana"
    casting = "--casting" in sys.argv
    recs = json.load(open(dump))
    for style in dict.fromkeys(r["style"] for r in recs):
        by = cells_of({r["unit"]: r for r in recs if r["style"] == style})
        rect = {}

        def place(u):
            if u in rect:
                return rect[u]
            f = by[u]["frame"]
            w, h = f["w"], f["h"]
            a = by[u].get("anchor")
            cell = by[u].get("cell")
            to = a and a.get("to")
            if to and cell and f"{to}{cell}" in by:
                to = f"{to}{cell}"                       # 多格對多格：第 n 格貼第 n 格
            if a and a.get("on") and to in by:
                hl, hb, hw, hh = place(to)
                px = hl + hw * FX[a["relPoint"]] + a.get("x", 0)
                py = hb + hh * FY[a["relPoint"]] + a.get("y", 0)
                rect[u] = (px - w * FX[a["point"]], py - h * FY[a["point"]], w, h)
            else:
                pt = f.get("point", "CENTER")
                dx, dy = stack_offset(by[u], cell or 1)
                rect[u] = (f["x"] - w * FX[pt] + dx, f["y"] - h * FY[pt] + dy, w, h)
            return rect[u]

        for u in by:
            place(u)
        left = min(l for l, b, w, h in rect.values()) - 140
        right = max(l + w for l, b, w, h in rect.values()) + 140
        top = max(b + h for l, b, w, h in rect.values()) + 120
        bottom = min(b for l, b, w, h in rect.values()) - 120
        Z = mr.Z
        canvas = mr.background(int((right - left) * Z), int((top - bottom) * Z), False)
        for u, (l, b, w, h) in rect.items():
            mr.frame(canvas, int((l - left) * Z), int((top - (b + h)) * Z), by[u], case if u == "player" else "none",
                     False, casting)
            if by[u].get("me") and not u.startswith("partytarget"):
                ImageDraw.Draw(canvas).text((int((l - left) * Z), int((top - (b + h)) * Z) - 40 * Z), "自己",
                                            font=mr.font(10), fill=(255, 255, 255, 255))
        ImageDraw.Draw(canvas).text((20, 20), style, font=mr.font(14), fill=(255, 255, 255, 255))
        path = out.replace(".png", f"_{style}.png")
        canvas.convert("RGB").save(path)
        print(path, {u: tuple(round(v) for v in r) for u, r in rect.items()})


if __name__ == "__main__":
    main()
