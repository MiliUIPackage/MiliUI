"""改完樣式之後，確認**原有**樣式的版面沒被動到：拿 base（預設 master）的程式與現在的程式各跑一次
muf_dump.lua，逐筆比對 Styles.Build 的輸出。

    python3 regress.py [--base master] [--ignore 鍵,鍵…] [--styles a,b…]

--styles 不給 ＝ base 的 Styles.LIST 裡全部的樣式（新加的樣式 base 沒有，自然不比）。
--ignore：這次刻意新增的預設鍵（例如 ink,inkAlpha,shape,ring），比對前從兩邊拿掉。
墨跡幾何（ink）、光暈範圍（bodies、below）與形狀常數（shapes）一律不比：它們是新功能的輸出，不是「原有版面」。
印出 "changed: none" 才算過；有差異會列出 (樣式, 單位) 與第一個不同的路徑。
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = subprocess.check_output(["git", "-C", HERE, "rev-parse", "--show-toplevel"], text=True).strip()
ADDON = "AddOns/MiliUI_UnitFrames"
# 樣式拆成 Core/Styles.lua ＋ Core/Styles/*.lua（照 TOC 的順序）；base 還沒拆的話後面幾支不存在、自動跳過
FILES = ["Core/Media.lua", "Core/DB.lua", "Core/Styles.lua",
         "Core/Styles/Basic.lua", "Core/Styles/Layout.lua", "Core/Styles/Ink.lua", "Core/Styles/Shape.lua", "Core/Styles/Craft.lua", "Core/Styles/Ow.lua", "Core/Styles/Raid.lua", "Core/Styles/Assemble.lua",
         "Core/UnitFrame.lua", "Core/Ink.lua", "Core/Shapes.lua", "Elements/Texts.lua"]
UNITS = "player,target,targettarget,targettargettarget,focus,focustarget,pet,pettarget,party,partytarget,boss,bosstarget"
SKIP = {"ink", "bodies", "below", "shapes"}


def dump(root, styles):
    out = subprocess.run(["lua", os.path.join(HERE, "muf_dump.lua"), root, styles, UNITS],
                         capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


def strip(x, ignore):
    if isinstance(x, dict):
        return {k: strip(v, ignore) for k, v in x.items() if k not in ignore}
    if isinstance(x, list):
        return [strip(v, ignore) for v in x]
    return x


def first_diff(a, b, path=""):
    if type(a) is not type(b):
        return path or "/"
    if isinstance(a, dict):
        for k in sorted(set(a) | set(b)):
            if k not in a or k not in b:
                return f"{path}/{k}"
            d = first_diff(a[k], b[k], f"{path}/{k}")
            if d:
                return d
        return None
    if isinstance(a, list):
        if len(a) != len(b):
            return f"{path}[len]"
        for i, (x, y) in enumerate(zip(a, b)):
            d = first_diff(x, y, f"{path}[{i}]")
            if d:
                return d
        return None
    return None if a == b else path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="master")
    ap.add_argument("--ignore", default="")
    ap.add_argument("--styles", default="")
    a = ap.parse_args()
    ignore = SKIP | {k for k in a.ignore.split(",") if k}
    with tempfile.TemporaryDirectory() as tmp:
        for f in FILES:
            try:
                src = subprocess.check_output(["git", "-C", ROOT, "show", f"{a.base}:{ADDON}/{f}"],
                                              stderr=subprocess.DEVNULL)
            except subprocess.CalledProcessError:
                continue                      # base 還沒有這支檔
            os.makedirs(os.path.dirname(os.path.join(tmp, f)), exist_ok=True)
            open(os.path.join(tmp, f), "wb").write(src)
        styles = a.styles
        if not styles:
            base_styles = open(os.path.join(tmp, "Core/Styles.lua"), encoding="utf-8").read()
            lst = base_styles[base_styles.index("Styles.LIST"):]
            lst = lst[:lst.index("\n}\n")]
            styles = ",".join(re.findall(r'id\s*=\s*"(\w+)"', lst))
        old = dump(tmp, styles)
        new = dump(os.path.join(ROOT, ADDON), styles)
    print(f"base {a.base}：{len(old)} 筆；現在：{len(new)} 筆（{styles.count(',') + 1} 款 × 12 個單位）")
    changed = []
    for r1, r2 in zip(old, new):
        d = first_diff(strip(r1, ignore), strip(r2, ignore))
        if d:
            changed.append((r1["style"], r1["unit"], d))
    if len(old) != len(new):
        print("筆數不同：有樣式在現在的程式裡建不出來了")
    print("changed:", "none" if not changed else "")
    for s, u, d in changed[:40]:
        print(f"  {s} / {u}：{d}")
    sys.exit(1 if changed or len(old) != len(new) else 0)


if __name__ == "__main__":
    main()
