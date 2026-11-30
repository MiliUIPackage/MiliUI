#!/usr/bin/env python3
"""把 MiliUIWidgets 共用層（以及單檔 vendor：MiliUIGlow、MiliUISnap、MiliUIStats、MiliUIDB、MiliUIEditMode、MiliUIMinimapButton、MiliUIMedia、Callbacks）從本體同步到各消費插件。

    python3 .claude/scripts/sync-widgets.py           同步，並列出改了哪幾份
    python3 .claude/scripts/sync-widgets.py --check   只檢查有沒有漂移（有就回傳 1）

MiliUIWidgets 是 **vendor 包，不是 LibStub 函式庫**：每個插件各帶一份、各跑各的，
所以單獨發佈時玩家只會下載到一個資料夾。代價是同一份程式碼躺在每一支消費插件裡
（有幾支以 `ls -d AddOns/*/Libs/MiliUIWidgets` 為準）——
這支腳本就是用來讓那個代價變成零的：原始碼的唯一來源是
`AddOns/MiliUI/Libs/MiliUIWidgets/`，改那裡再跑這支。

⚠ `Env.lua` **每個插件都不一樣**（宿主接點），永遠不同步。
⚠ 沒有那個檔案的插件不會被塞進去 —— 只更新它已經帶著的那幾支。
   要讓某支插件開始用新模組，先手動複製一次（或在下面的 SEED 加一筆）。
   例外是 ASSETS（Media/ 的貼圖）：不用排 TOC，所以一律補齊。
"""

import filecmp
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ADDONS = os.path.join(REPO, "AddOns")
SRC = os.path.join(ADDONS, "MiliUI", "Libs", "MiliUIWidgets")

# 逐字複製的檔案。Env.lua 不在裡面 —— 那是宿主接點。
VERBATIM = [
    "Secret.lua",
    "Errors.lua",
    "Metro.lua",
    "PixelPerfect.lua",
    "Widgets.lua",
    "ContextMenu.lua",
    "Controls.lua",
    "Window.lua",
    "AnchorPicker.lua",
    "BlizzOptions.lua",
    "README.md",
]

NEVER = {"Env.lua"}

# 資產檔（Media/ 底下）。跟 Lua 模組不同：**沒有也會塞進去** —— 貼圖不用排 TOC，
# 而 Widgets.lua 一載入就照「<插件>\Libs\MiliUIWidgets\Media\…」取用，缺了是靜默的空白。
ASSETS = [
    os.path.join("Media", "check-outline.tga"),
]

# 單檔 vendor：本體 Libs 底下的 source → 消費端相對插件根目錄的路徑。
# 本體只放 source 不載入（見各自的 README）。消費端沒有那個檔就不塞。
VENDOR_FILES = [
    (os.path.join("MiliUIGlow", "MiliUIGlow.lua"), os.path.join("Libs", "MiliUIGlow", "MiliUIGlow.lua")),
    (os.path.join("MiliUISnap", "MiliUISnap.lua"), os.path.join("Libs", "MiliUISnap.lua")),
    (os.path.join("MiliUIStats", "MiliUIStats.lua"), os.path.join("Libs", "MiliUIStats.lua")),
    # SavedVariables 的預設值合併與遷移鏈（純函式，無全域；離線測試在 source 旁的 Tests/）
    (os.path.join("MiliUIDB", "MiliUIDB.lua"), os.path.join("Libs", "MiliUIDB.lua")),
    # 自訂框在暴雪編輯模式裡可拖曳（選取框、三重訊號、手動拖曳、格線吸附、戰鬥閘）
    (os.path.join("MiliUIEditMode", "MiliUIEditMode.lua"), os.path.join("Libs", "MiliUIEditMode.lua")),
    # 小地圖按鈕（31×31、圓框、沿邊緣拖曳存角度；收納袋認 btn.miliuiMinimapButton）
    (os.path.join("MiliUIMinimapButton", "MiliUIMinimapButton.lua"), os.path.join("Libs", "MiliUIMinimapButton.lua")),
    # 套組自製材質的名冊（登記名、各語系顯示名、下拉順序）；有材質下拉的插件都帶
    (os.path.join("MiliUIMedia", "MiliUIMedia.lua"), os.path.join("Libs", "MiliUIMedia.lua")),
    # 極簡 callback 表；本體自己也載入這份。Fire 裡的 `ns.prof and ns.prof.on` 是 Minimap
    # 的剖析計數接點，其他插件沒有 ns.prof 時恆為 false。
    ("Callbacks.lua", os.path.join("Libs", "Callbacks.lua")),
]


# 有 Libs/MiliUIWidgets 就算消費端，不看前綴：私人插件（FeiMiao_RaidCommander，不進版控、
# 只在本體 checkout）也帶這份，以前限 MiliUI 前綴害它一路漂移
def consumers():
    for name in sorted(os.listdir(ADDONS)):
        if name == "MiliUI":
            continue
        d = os.path.join(ADDONS, name, "Libs", "MiliUIWidgets")
        if os.path.isdir(d):
            yield name, d


def main():
    check = "--check" in sys.argv
    if not os.path.isdir(SRC):
        print(f"找不到共用層原始碼：{SRC}")
        return 1

    drift, missing, extra = [], [], []

    for addon, dest in consumers():
        have = {f for f in os.listdir(dest) if f.endswith((".lua", ".md"))}
        for name in VERBATIM:
            src = os.path.join(SRC, name)
            dst = os.path.join(dest, name)
            if not os.path.exists(src):
                continue
            if not os.path.exists(dst):
                # 這支插件還沒帶這個模組 —— 不主動塞，只報告
                missing.append(f"{addon}/{name}")
                continue
            if not filecmp.cmp(src, dst, shallow=False):
                drift.append(f"{addon}/{name}")
                if not check:
                    shutil.copy2(src, dst)
        for name in sorted(have - set(VERBATIM) - NEVER):
            extra.append(f"{addon}/{name}")
        for rel in ASSETS:
            src = os.path.join(SRC, rel)
            dst = os.path.join(dest, rel)
            if os.path.exists(dst) and filecmp.cmp(src, dst, shallow=False):
                continue
            drift.append(f"{addon}/{rel}")
            if not check:
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(src, dst)
        media = os.path.join(dest, "Media")
        if os.path.isdir(media):
            for name in sorted(os.listdir(media)):
                if os.path.join("Media", name) not in ASSETS and not name.startswith("."):
                    extra.append(f"{addon}/Media/{name}")

    # 單檔 vendor：掃所有插件（Cell 也帶 MiliUIGlow，不限 MiliUI 前綴）
    for src_rel, dst_rel in VENDOR_FILES:
        src = os.path.join(ADDONS, "MiliUI", "Libs", src_rel)
        if not os.path.exists(src):
            continue
        for name in sorted(os.listdir(ADDONS)):
            if name == "MiliUI":
                continue
            dst = os.path.join(ADDONS, name, dst_rel)
            if os.path.exists(dst) and not filecmp.cmp(src, dst, shallow=False):
                drift.append(f"{name}/{dst_rel}")
                if not check:
                    shutil.copy2(src, dst)

    if drift:
        print(("落後" if check else "已更新") + f" {len(drift)} 份：")
        for x in drift:
            print(f"  {x}")
    if missing:
        print(f"\n沒帶這些模組的插件（要用就手動複製一次，之後這支腳本才管得到）：")
        for x in missing:
            print(f"  {x}")
    if extra:
        print(f"\n⚠ 消費端有、來源沒有的檔案（改錯地方了？）：")
        for x in extra:
            print(f"  {x}")

    if not drift and not extra:
        print("共用層一致。" + (f"（{len(missing)} 個模組尚未鋪到所有插件）" if missing else ""))

    if check:
        return 1 if (drift or extra) else 0
    return 1 if extra else 0


if __name__ == "__main__":
    sys.exit(main())
