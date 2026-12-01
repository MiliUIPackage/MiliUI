"""照實際的畫面位置與錨定，把一款樣式的玩家＋寵物、目標＋目標的目標（dump 裡有的單位都擺）放在同一張畫面上。

    python3 muf_scene.py dump.json <插件的 Media 資料夾> out.png [mana|cp|both] [--casting]

每款樣式一張（out_<樣式>.png）。位置：沒錨定的照 frame.point／relPoint／x／y（相對畫面中心），
錨定的照 frame.anchor 貼在宿主上（同 Core/UnitFrame.lua）。看的是「框跟框之間」：圓相、名牌這類凸出框外的
東西會不會撞到隔壁的框、墨跡拖到哪裡、目標的目標與寵物有沒有讓開。玩家框的資源組合預設 mana（元素薩）。
--casting：施法條畫成施法中、小圖示畫出來（同 muf_render.py 的 --casting），看浮空的施法條跟隔壁的框、寵物的目標有沒有撞。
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


def main():
    dump, mr.MEDIA, out = sys.argv[1], sys.argv[2], sys.argv[3]
    rest = [a for a in sys.argv[4:] if not a.startswith("--")]
    case = rest[0] if rest else "mana"
    casting = "--casting" in sys.argv
    recs = json.load(open(dump))
    for style in dict.fromkeys(r["style"] for r in recs):
        by = {r["unit"]: r for r in recs if r["style"] == style}
        rect = {}

        def place(u):
            if u in rect:
                return rect[u]
            f = by[u]["frame"]
            w, h = f["w"], f["h"]
            a = by[u].get("anchor")
            if a and a.get("on") and a.get("to") in by:
                hl, hb, hw, hh = place(a["to"])
                px = hl + hw * FX[a["relPoint"]] + a.get("x", 0)
                py = hb + hh * FY[a["relPoint"]] + a.get("y", 0)
                rect[u] = (px - w * FX[a["point"]], py - h * FY[a["point"]], w, h)
            else:
                pt = f.get("point", "CENTER")
                rect[u] = (f["x"] - w * FX[pt], f["y"] - h * FY[pt], w, h)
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
        ImageDraw.Draw(canvas).text((20, 20), style, font=mr.font(14), fill=(255, 255, 255, 255))
        path = out.replace(".png", f"_{style}.png")
        canvas.convert("RGB").save(path)
        print(path, {u: tuple(round(v) for v in r) for u, r in rect.items()})


if __name__ == "__main__":
    main()
