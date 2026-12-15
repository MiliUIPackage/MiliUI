#!/usr/bin/env python3
"""第三方插件的本地修補有沒有被上游更新洗掉。

    python3 .claude/scripts/check_forks.py

`AddOns/` 裡的第三方插件是上游原封不動的副本，但有一批帶著不回上游的修改
（見 `.claude/notes/project-local-addon-forks.md` 那張表）。`update: <插件>` 整包覆蓋
時這些修改會被洗掉，而且**不報錯**，只是某個修好的問題悄悄回來。這支腳本把表上每筆
修補的「辨識法」寫成宣告式清單，洗掉就失敗。

每一筆：插件資料夾、檔案（相對於該資料夾）、必須出現的字串或 regex、一句說明。

- 檔案不存在（插件不在套組裡，例如 AztarecHelper）→ 印「不在套組裡，略過」，不算失敗。
- `pending=True` → 已知退化、還沒重套：印警告但不擋。重套之後把 `pending` 拿掉，
  這筆就開始守門。

⚠ 新增修補時，筆記那張表與這裡要同時加一筆；辨識字串優先用註解裡的 `fix from MiliUI`
／`MiliUI` 標記，沒有標記的才用程式碼本身的特徵。
"""

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ADDONS = os.path.join(REPO, "AddOns")


def P(addon, file, needle, note, regex=False, pending=False):
    return {
        "addon": addon,
        "file": file,
        "needle": needle,
        "note": note,
        "regex": regex,
        "pending": pending,
    }


PATCHES = [
    # ── TinyInspect-Remake：12.1 secret guard ───────────────────────────
    P("TinyInspect-Remake", "InspectCore.lua", "fix from MiliUI", "SafeUnitGUID／血量新鮮度檢查"),
    P("TinyInspect-Remake", "InspectCore.lua", "SafeUnitGUID", "SafeUnitGUID 函式本體"),
    P("TinyInspect-Remake", "ItemLevel.lua", "fix from MiliUI", "IsInspectFrameData"),
    P("TinyInspect-Remake", "InspectUnit.lua", "fix from MiliUI", "IsInspectFrameData"),

    # ── Chattynator ─────────────────────────────────────────────────────
    P("Chattynator", "Core/Config.lua", r"SHOW_LEVEL\s*=.*default\s*=\s*false.*MiliUI",
      "SHOW_LEVEL 預設 false", regex=True),

    # ── Platynator ──────────────────────────────────────────────────────
    P("Platynator", "Core/Initialize.lua", "MiliUI_PlatynatorProfile", "讀 MiliUI 內建 profile 並自動切換"),
    P("Platynator", "Display/Auras/AurasNext.lua", "MiliUI: lazy aura groups", "光環群組延遲登記"),
    P("Platynator", "Display/Initialize.lua", "miliPoolSlot", "光環群組延遲登記（名條池格號）"),

    # ── AppearanceTooltip：秘密值修補（中文化刻意不標，不守）────────────
    P("AppearanceTooltip", "addon.lua", "fix from MiliUI", "GetCenter guard／秘密錨點下不顯示預覽"),
    P("AppearanceTooltip", "addon.lua", "issecretframe", "issecretframe helper"),

    # ── TeleportMenu ────────────────────────────────────────────────────
    P("TeleportMenu", "TeleportMenu.lua", 'GameMenuFrame:HookScript("OnShow"',
      "從選單圖示開選單也要出現傳送按鈕"),

    # ── YUI_AuctionHelper：TOC 兩行被洗掉不會報錯，只是又變回登入就載入 ──
    #   重套跑 .claude/patches/YUI_AuctionHelper-load-on-demand.py。
    P("YUI_AuctionHelper", "YUI_AuctionHelper.toc", r"^## LoadOnDemand:\s*1\s*$",
      "TOC 晚載入", regex=True),
    P("YUI_AuctionHelper", "YUI_AuctionHelper.toc", r"^## LoadWith:\s*Blizzard_AuctionHouseUI\s*$",
      "TOC 晚載入（拍賣場開啟時載入）", regex=True),
    #   TOC 結尾的 MiliUI 區塊（同 key 後面那行生效，上游原始行留著）。洗掉不報錯：標題掉回沒有標籤的
    #   「購物助手 · 言工坊」，說明掉回上游的「輸入 /yui2 開啟設定」—— /yui2 是它的元件實驗室，
    #   /yah 在這個單體版是空指令（沒帶 YUI.Settings），設定只有拍賣場購物面板上的齒輪開得到。
    P("YUI_AuctionHelper", "YUI_AuctionHelper.toc", r"^## Title-zhTW:\s*\|cff[0-9A-Fa-f]{6}\[拍賣\]\|r",
      "TOC 標題 [拍賣] 標籤", regex=True),
    P("YUI_AuctionHelper", "YUI_AuctionHelper.toc", r"^## Notes-zhTW:.*購物面板點齒輪",
      "TOC 說明講對設定在哪（購物面板的齒輪，不是 /yui2／/yah）", regex=True),

    # ── !BugGrabber／BugSack：TOC 加 16001，永恆（WoW Forever）不勾「載入過期插件」也載得起來 ──
    #   洗掉不報錯，症狀是永恆上 Lua 錯誤完全看不到（遊戲預設 scriptErrors 關）。
    #   兩支本來就支援經典服，程式不用改；重套就是把 `, 16001` 補回 Interface 行尾。
    P("!BugGrabber", "!BugGrabber.toc", r"^## Interface:.*\b16001\b", "TOC 加 16001（永恆）", regex=True),
    P("BugSack", "BugSack.toc", r"^## Interface:.*\b16001\b", "TOC 加 16001（永恆）", regex=True),
    #   永恆沒有 CharacterFrameTabTemplate（角色面板被 Camelot 版整檔取代），開錯誤視窗會報
    #   「Couldn't find inherited node」→ 分頁改用父模板。上游新版（TOC 自帶 16001 那版起）本來就用
    #   PanelTabButtonTemplate，所以這條守的字串對「我們的修補」與「上游新版」都成立。
    P("BugSack", "sack.lua", "PanelTabButtonTemplate", "永恆的分頁模板（CharacterFrameTabTemplate 不存在）"),

    # ── MRT：12.1 光環秘密值閘 ──────────────────────────────────────────
    #   2026-10-18 重套（只剩 CheckPotionsOnPull；UpdateData 上游 5335 已自帶外層閘）。
    #   重套腳本：python3 .claude/patches/MRT-RaidCheck-secret-gate.py
    P("MRT", "RaidCheck.lua", "fix from MiliUI", "CheckPotionsOnPull 光環秘密值閘（呼叫之前）"),

    # ── 12.1.7：MRT 戰利品記錄的欄位改名 ──────────────────────────────
    #   重套腳本：python3 .claude/patches/MRT-LootHistory-lootListKey.py
    P("MRT", "LootHistory.lua", "dropInfo.lootListKey", "12.1.7 lootListID→lootListKey（rollID 不撞號）"),

    # ── 12.1.7：Plumber TOC 的 [Game] 檔名變數 ────────────────────────
    #   重套腳本：python3 .claude/patches/Plumber-toc-game-token.py
    P("Plumber", "Plumber.toc", "GameTooltipExtension_Standard.xml [AllowLoadGameType standard]",
      "12.1.7 起 [Game] 整行跳過，拆成 Standard／Camelot 兩行"),

    # ── ChatThrottleLib：每一份都要改，誰先載入誰贏 ─────────────────────
    P("Cell", "Libs/AceComm-3.0/ChatThrottleLib.lua", "SafeStrLen", "密語秘密字串不炸統計掛勾"),
    P("BugSack", "Libs/AceComm-3.0/ChatThrottleLib.lua", "SafeStrLen", "密語秘密字串不炸統計掛勾"),
    #   MDT 帶的是 CTL v32：上游自己在兩支 Hook 開頭加了 issecretvalue 早退，效果等同
    #   SafeStrLen（統計少記一筆而已），所以不重套、改守上游那一行（2026-10-18 核對）。
    #   ⚠ v32 > v31，載入時會贏過 Cell／BugSack 那兩份 —— 它才是實際在跑的那份。
    P("MythicDungeonTools", "libs/AceComm-3.0/ChatThrottleLib.lua",
      "issecretvalue(text) or issecretvalue(destination)", "密語秘密字串不炸統計掛勾（上游 v32 自帶）"),

    # ── HandyNotes_Valdrakken：補上漏掉的兩個 local ─────────────────────
    P("HandyNotes_Valdrakken", "core/handler.lua", r"^\s*local profile = self\.db\.profile\s*$",
      "OnInitialize 的 local profile", regex=True),
    P("HandyNotes_Valdrakken", "core/handler.lua", r"^\s*local global = self\.db\.global\s*$",
      "OnInitialize 的 local global", regex=True),

    # ── HandyNotes 三支：core/util.lua 的 C_Calendar secret guard（三份副本）──
    #   Midnight 的 core 較新、上游已內含，沒有 MiliUI 標記，所以認守衛本身
    P("HandyNotes_Midnight", "core/util.lua", r"issecretvalue\(eventID\)",
      "C_Calendar secret guard（上游已內含）", regex=True),
    P("HandyNotes_TheWarWithin", "core/util.lua", r"issecretvalue\(eventID\)",
      "C_Calendar secret guard", regex=True),
    P("HandyNotes_TheWarWithin", "core/util.lua", "fix from MiliUI", "NameResolver leftText secret guard 回填"),
    P("HandyNotes_Dragonflight", "core/util.lua", r"issecretvalue\(eventID\)",
      "C_Calendar secret guard", regex=True),
    P("HandyNotes_Dragonflight", "core/util.lua", "fix from MiliUI", "NameResolver leftText secret guard 回填"),

    # ── TrueStatValues：整包 zhTW 中文化（重套：python3 .claude/patches/TrueStatValues-zhTW.py）──
    P("TrueStatValues", "Locales.lua", "fix from MiliUI", "語系表（上游沒有語系檔，整支是我們加的）"),
    P("TrueStatValues", "TrueStatValues.toc", r"^Locales\.lua\s*$", "TOC 載入 Locales.lua", regex=True),
    P("TrueStatValues", "Core.lua", "fix from MiliUI", "設定面板字串改走 L"),
    P("TrueStatValues", "Tooltips.lua", "fix from MiliUI", "提示字串改走 L、zhTW 黑名單、物品句型 pattern"),

    # ── KeystoneLoot：露出私有命名空間給 MiliUI/Enhance/KeystoneLoot_GearStats.lua 與 _SpecSwitcher.lua ──
    #   洗掉不報錯，症狀是視窗右上角的「裝備屬性計算」按鈕與外側的專精切換列不見。
    #   重套：python3 .claude/patches/KeystoneLoot-expose-namespace.py
    P("KeystoneLoot", "modules/api.lua", r"^_G\.KeystoneLootNS\s*=\s*KeystoneLoot;\s*$",
      "露出命名空間（裝備屬性計算要用 Upgrade:BuildItemLink 與軌道資料、專精切換要用 DB）", regex=True),

    # ── BuffReminders：主框架預設位置 y = 200 → 450 ─────────────────────
    #   洗掉不報錯，症狀是沒拖過框的玩家，增益提醒回到畫面中間偏上 200。
    #   重套：python3 .claude/patches/BuffReminders-main-position.py
    P("BuffReminders", "Data/Defaults.lua", "fix from MiliUI: 主框架預設位置", "主框架預設位置 y = 450"),

    # ── AztarecHelper：不在套組裡，檔案不存在會自動略過（補丁腳本留在 .claude/patches）──
    P("AztarecHelper", "Core.lua", "fix from MiliUI", "整包 zhTW 中文化"),
]

# 不守的：Cell（我們自己就是上游）、BuffReminders 的登入 external buffs 提示（2026-09-06 已洗掉，
# 要不要補回由使用者決定；主框架預設位置那筆有守）、DiGuaTimelineAudioHelper（已改走 MiliUI/Enhance）。


def read(path):
    with open(path, encoding="utf-8-sig", errors="replace") as fh:
        return fh.read()


def found(text, p):
    if p["regex"]:
        return re.search(p["needle"], text, re.M) is not None
    return p["needle"] in text


def main():
    ok = skipped = pending_n = 0
    failed = []
    print("第三方插件的本地修補（%d 筆）" % len(PATCHES))
    for p in PATCHES:
        path = os.path.join(ADDONS, p["addon"], p["file"])
        label = "%s/%s" % (p["addon"], p["file"])
        if not os.path.isfile(path):
            if os.path.isdir(os.path.join(ADDONS, p["addon"])):
                # 插件在、檔案不在：上游改名或刪檔，修補跟著沒了，不能當成略過
                print("  %s  %s  檔案不見了（%s）" % ("警告" if p["pending"] else "失敗", label, p["note"]))
                if p["pending"]:
                    pending_n += 1
                else:
                    failed.append(label)
            else:
                print("  略過  %s  不在套組裡，略過" % label)
                skipped += 1
            continue
        if found(read(path), p):
            print("  ok    %s  %s" % (label, p["note"]))
            ok += 1
        elif p["pending"]:
            print("  警告  %s  已知退化（pending），待重套：%s" % (label, p["note"]))
            pending_n += 1
        else:
            print("  失敗  %s  找不到 %r —— 修補被洗掉了？%s" % (label, p["needle"], p["note"]))
            failed.append(label)

    print()
    print("通過 %d、略過 %d、待重套（pending）%d、失敗 %d" % (ok, skipped, pending_n, len(failed)))
    if failed:
        print("修補被洗掉了。重套後再提交；若是刻意放棄，從 check_forks.py 與筆記那張表同時拿掉。")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
