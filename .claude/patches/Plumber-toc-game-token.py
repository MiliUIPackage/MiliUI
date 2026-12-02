#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Plumber：TOC 裡的 `[Game]` 檔名變數拆成兩行明寫 —— 上游更新後重新套用。

用法（在 Interface/ 底下跑）：

    python3 .claude/patches/Plumber-toc-game-token.py            # 套用
    python3 .claude/patches/Plumber-toc-game-token.py --check    # 只檢查

修什麼：12.1.7 起插件 TOC 的 `[Game]`／`[Family]` 不再展開，帶這個變數的那一行整行跳過、
不報錯 ⇒ `Modules\\GameTooltipExtension_[Game].xml` 靜默不載入。拆成 `_Standard.xml`
（正式服）與 `_Camelot.xml`（永恆）兩行、各自帶 `AllowLoadGameType`，新舊客戶端都載得到。

冪等：已經套過就什麼都不做。上游自己拆了（沒有 `[Game]` 也沒有我們那兩行）就印出來略過。
守門：`.claude/scripts/check_forks.py` 的 Plumber 那筆。
"""
import io
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TARGET = os.path.join(REPO, "AddOns", "Plumber", "Plumber.toc")

OLD = "Modules\\GameTooltipExtension_[Game].xml [AllowLoadGameType standard, camelot]"
NEW = (
    "# fix from MiliUI: 12.1.7 起 [Game] 不再展開、整行跳過，拆成兩行明寫\n"
    "Modules\\GameTooltipExtension_Standard.xml [AllowLoadGameType standard]\n"
    "Modules\\GameTooltipExtension_Camelot.xml [AllowLoadGameType camelot]"
)


def main():
    check = "--check" in sys.argv
    if not os.path.isfile(TARGET):
        print("找不到 %s（Plumber 不在套組裡？）" % TARGET)
        return 1
    src = io.open(TARGET, encoding="utf-8", newline="").read()
    if "GameTooltipExtension_Standard.xml [AllowLoadGameType standard]" in src:
        print("Plumber.toc：已套用（或上游已自行拆開）。")
        return 0
    if src.count(OLD) != 1:
        print("Plumber.toc：找不到 GameTooltipExtension_[Game].xml 那一行（出現 %d 次），上游改了這段，請人工確認。"
              % src.count(OLD))
        return 1
    if check:
        print("Plumber.toc：修補不在，跑這支腳本重套。")
        return 1
    eol = "\r\n" if "\r\n" in src else "\n"
    io.open(TARGET, "w", encoding="utf-8", newline="").write(src.replace(OLD, NEW.replace("\n", eol)))
    print("Plumber.toc：已把 [Game] 那一行拆成 Standard／Camelot 兩行。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
