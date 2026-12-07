#!/usr/bin/env python3
"""自製插件的 Lua 靜態檢查：語法 ＋ 「該是 local 卻寫成全域」＋ upvalue 上限。

    python3 .claude/scripts/check_lua.py

`luac -p` 只驗語法，抓不到未宣告的全域。第二道檢查把每個檔編成位元組碼、掃它對
`_ENV` 的**寫入**（`SETTABUP`），扣掉白名單之後剩下的幾乎一定是漏了 `local`
——那種錯誤是靜默的，會到遊戲裡才變成一個指不到成因的崩潰。

第三道檢查抓「某支函式的 upvalue 超過 Lua 的 60 上限」——那在遊戲裡只跳一行
LUA_WARNING，很容易被忽略，而且踩到的那天多半跟當下改的東西沒關係。

原理與兩次實際抓到的東西見 .claude/notes/wow-luac-global-scan.md。

⚠ 只掃自製插件（MiliUI 與 MiliUI_*）本體，不含 Libs/：vendor 進來的函式庫有自己的
   慣例（LibStub 就是刻意寫全域），拿同一把尺量只會製造雜訊。
   例外是**本體的 `AddOns/MiliUI/Libs/`**：那是我們自己寫的共用層 source（MiliUIWidgets 與
   單檔 vendor 的唯一來源），一定要掃 —— 只掃這一份，消費端的複製品是逐字同步的，不重掃。
   第三方的東西若混進那個資料夾，靠 OWN_LIB_ENTRIES 擋掉（只認我們自己的名字）。

第四項只是預警、不讓檢查失敗：單一函式 upvalue ≥ UPVALUE_WARN 時印出位置，
讓人在撞上 60 之前就看到（踩到那天多半跟當下改的東西沒關係）。
"""

import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ADDONS = os.path.join(REPO, "AddOns")

# 刻意寫出去的全域。新增一筆之前先想清楚：這裡放寬一格，就少一道保護。
ALLOWED_GLOBAL_WRITES = {
    # 套組本體與各插件的 SavedVariables（TOC 有宣告）
    "MiliUI_DB", "MiliUI_CharDB", "MiliUI_CastBarEnhanceDB",
    "MiliUI_AuraEnhance_DB", "MiliUI_AuraEnhanceDB",
    "MiliUI_BloodlustMusic_DB", "MiliUI_BossTimeline_DB", "MiliUI_BurstPotionHelperDB",
    "MiliUI_CharacterNotes_DB", "MiliUI_ChatBar_DB",
    "MiliUI_CooldownManager_DB",
    "MiliUI_CrusadingStrikes_DB",
    "MiliUI_DamageMeters_DB", "MiliUI_Flyouts_DB", "MiliUI_Focus_DB",
    "MiliUI_InfoBar_DB",
    "MiliUI_Merchant_DB",
    "MiliUI_Minimap_DB",
    "MiliUI_MythicPlus_DB",
    "MiliUI_QuestTracker_DB",
    "MiliUI_QoL_DB",
    "MiliUI_ShoppingList_DB", "MiliUI_ShoppingList_CharDB",
    "MiliUI_Skin_DB",
    "MiliUI_Tooltip_DB", "MiliUI_UnitFrames_DB",
    "AGSCDB",
    # 內建預設值資料（Config/ 底下那幾支就是一整包全域表）
    "MiliUI_PlatynatorProfile", "MiliUI_CooldownManager_Profile",
    # 對外 API 與跨插件註冊表
    "MiliUI", "MiliUI_MenuEntries", "MiliUI_Snap",
    "MiliUI_Stats",                   # 角色屬性計算層（Libs/MiliUIStats，vendor；全域先到先贏）
    "MiliUI_InfoBarPlugins",          # 資訊列的外部方塊註冊表（MiliUI_InfoBar/Core/Plugins.lua）
    "MiliUI_OpenUnitFrameSettings", "MiliUIUF_OnAddonCompartmentClick",
    "MiliUI_UnitFrames",              # 單位框架的公開 API（Api.lua：HidesPlayerCastBar），冷卻管理器的施法條會問
    "MiliUICDM_OnAddonCompartmentClick",
    "MiliUIMerchant_OnAddonCompartmentClick",
    "MiliUIMythicPlus", "MiliUIMythicPlus_OnAddonCompartmentClick",
    "MiliUISkin", "MiliUISkin_OnAddonCompartmentClick",
    "MiliUITip_API",                  # MiliUI_Tooltip 的公開接管介面（Api.lua），MiliUI_Skin 的 ThirdParty/ 會叫它
    "MiliUISkin_API",                 # MiliUI_Skin 的對外皮膚 handle（Core/External.lua），背包插件的 MiliUI 皮會叫它
    "MiliUICrafterTableCellRewardsMixin",
    "MiliUIQoL", "MiliUIQoL_OnAddonCompartmentClick",   # MiliUI_QoL 的命名空間與收納選單入口
    "MiliUI_LootToast",               # MiliUI_QoL 戰利品通知過濾的對外開關（Modules/LootToast.lua）
    "MiliUI_EditDialogDock",          # 編輯模式設定視窗外緣的面板堆疊（QoL BarFade／Skin BagsBar 各一份，先到先贏）
    # 各 Enhance 模組的對外開關（設定面板要叫得到）
    "MiliUI_AHFilter", "MiliUI_BagsBar", "MiliUI_BaganatorKeystone",
    "MiliUI_BonusRollFilter",
    "MiliUI_BonusRollConfirm",
    "MiliUI_CVarEnforce", "MiliUI_CastBarEnhance", "MiliUI_CastBarPixelFont",
    "MiliUI_ChattynatorButtons", "MiliUI_ChattynatorTabs", "MiliUI_ChattynatorURLs",
    "MiliUI_DelveMarkButton", "MiliUI_KeystoneDebug", "MiliUI_LegacyAddons",
    "MiliUI_MerchantAutomation",
    "MiliUI_QuestBasic",
    "MiliUI_QuestAutomation",
    "MiliUI_WorldMapCoords",
    "MiliUI_RaiderIOUnitMenu",
    # 刻意寫回暴雪／第三方的全域（都有掛勾理由，見各檔註解）
    "ChatEdit_CustomTabPressed",      # 暴雪留的官方覆寫點，有串回原本的
    "SetDesaturation", "AnimateTexCoords", "GetItemInfo",   # Fix/DeprecatedGlobals.lua 的相容層
    "GetSpecialization", "GetSpecializationInfo", "GetActiveSpecGroup",            # 同上，永恆版沒載
    "GetNumSpecializationsForClassID", "GetSpecializationMasterySpells", "GetTalentInfo",  # Blizzard_DeprecatedSpecialization
    "GetInspectSpec",                 # Fix/TinyInspectRemake_InspectSpec.lua：換掉 TinyInspect 的全域 API（認 GUID 判斷自己）
    "BugSackDB", "PLATYNATOR_CONFIG",   # 預設值匯入的目標
    # MiliUI_Merchant 刻意寫的**唯一**一個暴雪全域：商人視窗一頁幾格。暴雪的
    # MerchantFrame_Update 整條重畫迴圈都照這個數字跑，所以要讓它多畫幾格，
    # 除了改這個沒有第二條路（自己畫格子會讓所有照
    # `_G["MerchantItem"..i]` 裝飾商品格的插件全部失效）。
    "MERCHANT_ITEMS_PER_PAGE",
    # Clique 的點擊施法註冊表：規格就是「自己的框往這張全域表塞」，Clique 沒載入時
    # 也要建得起來（`ClickCastFrames = ClickCastFrames or {}`）
    "ClickCastFrames",
}

SLASH_RE = re.compile(r"^SLASH_[A-Z0-9_]+\d$")


# 本體 Libs/ 底下哪些是我們自己寫的（共用層 source）。只認這些名字：
# MiliUI 開頭的資料夾（MiliUIWidgets、MiliUIGlow…）與下面列的單檔。
# 之後若有第三方函式庫放進本體 Libs/，它不會符合這條規則，自動不掃。
OWN_LIB_FILES = {"Callbacks.lua"}


def own_lib_entry(name):
    return name.startswith("MiliUI") or name in OWN_LIB_FILES


def lua_files():
    for addon in sorted(os.listdir(ADDONS)):
        if addon != "MiliUI" and not addon.startswith("MiliUI_"):
            continue
        root = os.path.join(ADDONS, addon)
        if not os.path.isdir(root):
            continue
        own_libs = os.path.join(ADDONS, "MiliUI", "Libs")
        for dirpath, dirnames, filenames in os.walk(root):
            if dirpath == own_libs:
                # 本體的共用層 source：只走我們自己的那幾項
                dirnames[:] = [d for d in dirnames if own_lib_entry(d)]
                filenames = [f for f in filenames if own_lib_entry(f)]
            else:
                # 其餘的 Libs/ 一律不掃；只有本體根目錄那個 Libs/ 要走進去（上一條接手）
                keep_libs = addon == "MiliUI" and dirpath == root
                dirnames[:] = [d for d in dirnames if d != "Libs" or keep_libs]
            for name in sorted(filenames):
                if name.endswith(".lua"):
                    yield os.path.join(dirpath, name)


def global_writes(path):
    out = subprocess.run(["luac", "-l", "-p", path],
                         capture_output=True, text=True).stdout
    return set(re.findall(r'SETTABUP.*_ENV "([^"]+)"', out))


# Lua 一個函式最多 60 個 upvalue。超過在遊戲裡只跳一行 LUA_WARNING
# （「function at line N has more than 60 upvalues」），很容易被忽略，
# 而且是「檔案越長越容易踩、踩到那天跟當下改的東西沒關係」的那種。
#
# 常見成因：檔案層一路加 local，而某支大函式（通常是 Init）把它們全捕捉進去。
# 修法是把同一組的 local 收進一張表——一張表只吃一格。
UPVALUE_LIMIT = 60
# 預警線：到這裡就印出來，但不讓檢查失敗（離上限只剩幾格，下一個 local 就可能撞上）
UPVALUE_WARN = 55

FUNC_RE = re.compile(r"^function <([^:]+):(\d+),\d+>", re.M)
UPVAL_RE = re.compile(r"(\d+) upvalues")


def upvalue_counts(path, threshold):
    """回傳 upvalue 數 ≥ threshold 的函式：[(行號, 個數)]"""
    out = subprocess.run(["luac", "-l", "-l", "-p", path],
                         capture_output=True, text=True).stdout
    hits = []
    lines = out.splitlines()
    for i, line in enumerate(lines):
        m = FUNC_RE.match(line)
        if not m or i + 1 >= len(lines):
            continue
        n = UPVAL_RE.search(lines[i + 1])
        if n and int(n.group(1)) >= threshold:
            hits.append((int(m.group(2)), int(n.group(1))))
    return hits


def main():
    if subprocess.run(["luac", "-v"], capture_output=True).returncode != 0:
        print("找不到 luac —— 這台機器沒裝 Lua，跳過檢查")
        return 1

    syntax, leaks, upvals, near = [], [], [], []
    count = 0
    for path in lua_files():
        count += 1
        rel = os.path.relpath(path, REPO)
        proc = subprocess.run(["luac", "-p", path], capture_output=True, text=True)
        if proc.returncode != 0:
            syntax.append((rel, proc.stderr.strip()))
            continue
        for name in sorted(global_writes(path)):
            if name in ALLOWED_GLOBAL_WRITES or SLASH_RE.match(name):
                continue
            leaks.append((rel, name))
        for line, n in upvalue_counts(path, UPVALUE_WARN):
            (upvals if n > UPVALUE_LIMIT else near).append((rel, line, n))

    print(f"掃了 {count} 個 .lua（自製插件本體，Libs/ 只含本體的共用層 source）")

    if syntax:
        print(f"\n語法錯誤 {len(syntax)}：")
        for rel, err in syntax:
            print(f"  {rel}\n      {err}")
    else:
        print("語法：全過")

    if leaks:
        print(f"\n可疑的全域寫入 {len(leaks)}（多半是漏了 local）：")
        for rel, name in leaks:
            print(f"  {rel}  →  {name}")
        print("\n確定是刻意的就把名字加進本檔的 ALLOWED_GLOBAL_WRITES。")
    else:
        print("全域寫入：沒有名單外的")

    if upvals:
        print(f"\nupvalue 超過 {UPVALUE_LIMIT} 的函式 {len(upvals)}：")
        for rel, line, n in upvals:
            print(f"  {rel}:{line}  →  {n} 個")
        print("把同一組的 file-scope local 收進一張表，一張表只吃一格。")
    else:
        print(f"upvalue：沒有超過 {UPVALUE_LIMIT} 的函式")

    # 預警：不算失敗，只是讓人早點看到
    if near:
        print(f"\n⚠ 預警（不算失敗）：upvalue ≥ {UPVALUE_WARN} 的函式 {len(near)}，離上限 {UPVALUE_LIMIT} 不遠：")
        for rel, line, n in near:
            print(f"  {rel}:{line}  →  {n} 個")

    # luac -l 會在工作目錄留下 luac.out（.gitignore 擋著，但不要留垃圾）
    for junk in (os.path.join(os.getcwd(), "luac.out"), os.path.join(REPO, "luac.out")):
        if os.path.exists(junk):
            os.remove(junk)

    return 1 if (syntax or leaks or upvals) else 0


if __name__ == "__main__":
    sys.exit(main())
