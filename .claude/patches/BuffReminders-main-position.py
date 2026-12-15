#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""BuffReminders：主框架的預設位置 y = 200 → 450 —— 上游更新後重新套用。

用法（在 Interface/ 底下跑）：

    python3 .claude/patches/BuffReminders-main-position.py            # 套用
    python3 .claude/patches/BuffReminders-main-position.py --check    # 只檢查

修什麼：上游把主框架（categorySettings.main）預設擺在畫面中心往上 200，套組預設改成往上 450。
只動預設值：玩家拖過的位置存在自己的存檔裡，不受影響；設定頁的「重置位置」讀的也是同一份預設
（BR.defaults.categorySettings），不用另外改。

預設值的位置換過：2026-07-07 那次更新之前在 `Display/BuffReminders.lua` 的 `local defaults`，
之後在 `Data/Defaults.lua` 的 `BR.defaults`。腳本只認現在這個檔；上游再搬家就印出來人工處理。

洗掉的症狀：不報錯，新玩家（沒拖過框）的增益提醒回到畫面中間偏上 200 的位置。

冪等：已經套過就什麼都不做。找不到錨點代表上游改了 categorySettings.main 那段，印出來人工處理。
守門：`.claude/scripts/check_forks.py` 的 BuffReminders 那筆。
"""
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TARGET = os.path.join(REPO, "AddOns", "BuffReminders", "Data", "Defaults.lua")
SHOW = "BuffReminders/Data/Defaults.lua"

MARK = "fix from MiliUI: 主框架預設位置"
# `categorySettings = {` 底下第一個 `main = {` 的 position 那行；縮排照原檔抓。
ANCHOR = re.compile(
    r'(categorySettings\s*=\s*\{\s*\r?\n\s*main\s*=\s*\{\s*\r?\n)'
    r'([ \t]*)position = \{ point = "CENTER", x = 0, y = 200 \},(\r?\n)'
)


def main():
    check = "--check" in sys.argv
    if not os.path.isfile(TARGET):
        print("找不到 %s（BuffReminders 不在套組裡，或上游把預設值搬家了）" % TARGET)
        return 1
    src = io.open(TARGET, encoding="utf-8", newline="").read()
    if MARK in src:
        print("%s：已套用。" % SHOW)
        return 0
    hits = ANCHOR.findall(src)
    if len(hits) != 1:
        print("%s：找不到 categorySettings.main 的 `y = 200` 錨點（出現 %d 次），"
              "上游改了這段，請人工處理。" % (SHOW, len(hits)))
        return 1
    if check:
        print("%s：修補不在，跑這支腳本重套。" % SHOW)
        return 1

    def repl(m):
        head, indent, eol = m.group(1), m.group(2), m.group(3)
        return (head
                + indent + "-- " + MARK + "（上游是 y = 200）" + eol
                + indent + 'position = { point = "CENTER", x = 0, y = 450 },' + eol)

    io.open(TARGET, "w", encoding="utf-8", newline="").write(ANCHOR.sub(repl, src, count=1))
    print("%s：已重套主框架預設位置 y = 450。" % SHOW)
    return 0


if __name__ == "__main__":
    sys.exit(main())
