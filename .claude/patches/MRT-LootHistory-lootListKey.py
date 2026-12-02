#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""MRT：LootHistory.lua 的 `lootListID` → `lootListKey` —— 上游更新後重新套用。

用法（在 Interface/ 底下跑）：

    python3 .claude/patches/MRT-LootHistory-lootListKey.py            # 套用
    python3 .claude/patches/MRT-LootHistory-lootListKey.py --check    # 只檢查

修什麼：12.1.7 把 `C_LootHistory` 掉落資料的欄位 `lootListID` 改名成 `lootListKey`。
MRT 用它組每件掉落的 rollID（`首領-難度-lootListID`），讀到 nil 就全部變成 `…-0`
⇒ 同一隻首領的掉落互相蓋掉，戰利品記錄只剩一件。改成兩個欄位都認。

冪等：已經套過就什麼都不做。上游自己改用 lootListKey 就略過。
守門：`.claude/scripts/check_forks.py` 的 MRT LootHistory 那筆。
"""
import io
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TARGET = os.path.join(REPO, "AddOns", "MRT", "LootHistory.lua")

OLD = "\t\tlocal lootListID = dropInfo.lootListID\n"
NEW = ("\t\t-- fix from MiliUI: 12.1.7 把 lootListID 改名成 lootListKey，兩個都認\n"
       "\t\tlocal lootListID = dropInfo.lootListKey or dropInfo.lootListID\n")


def main():
    check = "--check" in sys.argv
    if not os.path.isfile(TARGET):
        print("找不到 %s（MRT 不在套組裡？）" % TARGET)
        return 1
    src = io.open(TARGET, encoding="utf-8", newline="").read()
    if "dropInfo.lootListKey" in src:
        print("MRT/LootHistory.lua：已套用（或上游已自行改用 lootListKey）。")
        return 0
    old = OLD if OLD in src else OLD.replace("\n", "\r\n")
    if src.count(old) != 1:
        print("MRT/LootHistory.lua：找不到 `local lootListID = dropInfo.lootListID`（出現 %d 次），上游改了這段，請人工處理。"
              % src.count(old))
        return 1
    if check:
        print("MRT/LootHistory.lua：修補不在，跑這支腳本重套。")
        return 1
    new = NEW if old == OLD else NEW.replace("\n", "\r\n")
    io.open(TARGET, "w", encoding="utf-8", newline="").write(src.replace(old, new))
    print("MRT/LootHistory.lua：已改成 lootListKey／lootListID 都認。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
