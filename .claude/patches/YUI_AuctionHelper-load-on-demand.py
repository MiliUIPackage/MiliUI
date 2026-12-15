#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""YUI_AuctionHelper：TOC 加兩行改成隨拍賣場載入 —— 上游更新後重新套用。

用法（在 Interface/ 底下跑）：

    python3 .claude/patches/YUI_AuctionHelper-load-on-demand.py            # 套用
    python3 .claude/patches/YUI_AuctionHelper-load-on-demand.py --check    # 只檢查

修什麼：這支插件登入就要解析約 6 MB Lua（yah-138），絕大部分是它內嵌的整套 YUI 框架，功能只有
拍賣場旁的購物面板。TOC 加 `LoadOnDemand: 1`＋`LoadWith: Blizzard_AuctionHouseUI`，第一次開
拍賣場才載入。正式服與永恆共用同一份 TOC，兩邊都有 Blizzard_AuctionHouseUI 可以掛。

洗掉的症狀：不報錯，只是又變回登入就載入。

配套是 `AddOns/MiliUI/Fix/YUI_AuctionHelper_LoadOnDemand.lua`（晚載入時把它等不到的 PLAYER_LOGIN／
PLAYER_ENTERING_WORLD 重播一次）。那支靠內嵌核心的幾個介面（下面的 CONTRACT）；介面不在了還照樣
套 TOC，插件會整支靜靜不動，比登入就載入更糟 ⇒ 這裡先查契約，不符就不動檔案、交給人。
契約齊全只代表名字還在，上游大改核心時（X-YUI-EmbeddedCoreVersion 跳號）仍要把那支重看一遍。

冪等：已經套過就什麼都不做；只缺一行就只補那一行。
守門：`.claude/scripts/check_forks.py` 的 YUI_AuctionHelper 那幾筆。
"""
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ADDON = os.path.join(REPO, "AddOns", "YUI_AuctionHelper")
TARGET = os.path.join(ADDON, "YUI_AuctionHelper.toc")
SHOW = "YUI_AuctionHelper.toc"
FIX = "AddOns/MiliUI/Fix/YUI_AuctionHelper_LoadOnDemand.lua"

MARK = "# fix from MiliUI: 隨拍賣場載入，配套 MiliUI/Fix/YUI_AuctionHelper_LoadOnDemand.lua"
LINES = [
    (re.compile(r"^## LoadOnDemand:[ \t]*1[ \t]*\r?$", re.M), "## LoadOnDemand: 1"),
    (re.compile(r"^## LoadWith:[ \t]*Blizzard_AuctionHouseUI[ \t]*\r?$", re.M),
     "## LoadWith: Blizzard_AuctionHouseUI"),
]
# 插在這一行後面；找不到前一個就用下一個
ANCHORS = [re.compile(r"^## OptionalDeps:[^\n]*\n", re.M), re.compile(r"^## Interface:[^\n]*\n", re.M)]

CONTRACT = [
    ("CoreEmbed/Core/Event.lua", "function Event:_Dispatch(event, source, sourceKey, ...)"),
    ("CoreEmbed/Core/Event.lua", "function Event:Once(event, handler, owner, options)"),
    ("CoreEmbed/Core/Lifecycle.lua", "function Lifecycle:IsReady(stage)"),
    ("CoreEmbed/Core/Lifecycle.lua", 'YUI.Event:On("PLAYER_LOGIN"'),
    ("CoreEmbed/Core/Lifecycle.lua", 'self:MarkReady("YUI_LOGIN_READY")'),
    ("CoreEmbed/Core/Module.lua", 'YUI.Event:Once("YUI_LOGIN_READY", "InitializeAll"'),
    ("CoreEmbed/YUI.lua", 'YUI.Lifecycle:MarkReady("YUI_DB_READY")'),
]


def read(path):
    with io.open(path, encoding="utf-8", newline="") as f:
        return f.read()


def broken_contract():
    out = []
    for rel, needle in CONTRACT:
        path = os.path.join(ADDON, *rel.split("/"))
        if not os.path.isfile(path) or needle not in read(path):
            out.append("%s：%s" % (rel, needle))
    return out


def main():
    check = "--check" in sys.argv
    if not os.path.isfile(TARGET):
        print("找不到 %s（YUI_AuctionHelper 不在套組裡？）" % TARGET)
        return 1

    broken = broken_contract()
    if broken:
        print("%s：內嵌核心改了，%s 靠的介面找不到，請人工重看那支再決定要不要晚載入：" % (SHOW, FIX))
        for b in broken:
            print("  - " + b)
        return 1

    src = read(TARGET)
    missing = [line for pat, line in LINES if not pat.search(src)]
    if not missing:
        print("%s：已套用。" % SHOW)
        return 0
    if check:
        print("%s：修補不在（缺 %s），跑這支腳本重套。" % (SHOW, "、".join(missing)))
        return 1

    anchor = next((m for m in (a.search(src) for a in ANCHORS) if m), None)
    if not anchor:
        print("%s：找不到 ## OptionalDeps／## Interface 那一行，請人工處理。" % SHOW)
        return 1
    eol = "\r\n" if "\r\n" in src else "\n"
    block = ([] if MARK in src else [MARK]) + missing
    at = anchor.end()
    with io.open(TARGET, "w", encoding="utf-8", newline="") as f:
        f.write(src[:at] + "".join(line + eol for line in block) + src[at:])
    print("%s：已補回 %s。" % (SHOW, "、".join(missing)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
