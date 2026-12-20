------------------------------------------------------------
-- Core/LayoutScrub.lua 的離線測試（不進 TOC）
--
--   lua  AddOns/MiliUI_CooldownManager/Tests/LayoutScrub_test.lua
--
-- 覆蓋：Scrub 只動錨在我們容器上的那幾筆（第一點／只有第二點）、目前版面用容器位置、別的版面擺中央；
-- Run：沒有髒資料不存檔、有髒資料存一次並請暴雪重讀、戰鬥中與編輯模式開著不做。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."

local passed, failed = 0, 0
local function eq(name, got, want)
    if got == want then passed = passed + 1 else
        failed = failed + 1
        print("FAIL  " .. name .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end

local combat, editing, saved, activated = false, false, 0, nil
local stored
local function Anchor(rel, point) return { point = point or "TOPLEFT", relativeTo = rel, relativePoint = point or "TOPLEFT", offsetX = 5, offsetY = -7 } end
local function Fresh(dirty)
    return {
        activeLayout = 3,                -- 兩個預設版面 ＋ 第一個存檔版面
        layouts = {
            { layoutName = "A", systems = {
                { system = 1, anchorInfo = Anchor(dirty and "MiliUICDM_Bar_essential" or "UIParent"),
                  anchorInfo2 = dirty and Anchor("MiliUICDM_Bar_essential", "BOTTOMRIGHT") or nil },
                { system = 2, anchorInfo = Anchor("UIParent"), anchorInfo2 = dirty and Anchor("MiliUICDM_Bar_buffs") or nil },
                { system = 3, anchorInfo = Anchor("PlayerFrame"), isInDefaultPosition = true },
            } },
            { layoutName = "B", systems = {
                { system = 1, anchorInfo = Anchor(dirty and "MiliUICDM_Bar_utility" or "UIParent") },
            } },
        },
    }
end

_G.InCombatLockdown = function() return combat end
_G.EditModeManagerFrame = { IsShown = function() return editing end }
_G.EditModePresetLayoutManager = { GetCopyOfPresetLayouts = function() return { { layoutName = "P1", systems = {} }, { layoutName = "P2", systems = {} } } end }
_G.C_EditMode = {
    GetLayouts = function() return stored end,
    SaveLayouts = function(info) saved = saved + 1; stored = info end,
    SetActiveLayout = function(i) activated = i end,
}
_G.C_Timer = { After = function() end }
_G.UIParent = { GetEffectiveScale = function() return 1 end, GetHeight = function() return 768 end }
_G.MiliUICDM_Bar_essential = {
    GetLeft = function() return 100 end, GetTop = function() return 700 end,
    GetSize = function() return 200, 40 end, GetEffectiveScale = function() return 1 end,
}

local ns = { IsSecret = function() return false end, RegisterCallback = function() end }
assert(loadfile(here .. "/../Core/LayoutScrub.lua"))("MiliUI_CooldownManager", ns)
local S = ns.LayoutScrub

-- 乾淨的版面：不存檔
stored = Fresh(false)
eq("乾淨：回 0", (S.Run()), 0)
eq("乾淨：沒存檔", saved, 0)

-- 髒的
stored = Fresh(true)
eq("髒：清三個系統", (S.Run()), 3)
eq("髒：存一次", saved, 1)
eq("髒：請暴雪重讀目前版面", activated, 3)
local A, B = stored.layouts[3], stored.layouts[4]
eq("預設版面接在前面", stored.layouts[1].layoutName, "P1")
eq("第一點改錨 UIParent", A.systems[1].anchorInfo.relativeTo, "UIParent")
eq("目前版面用容器位置 x", A.systems[1].anchorInfo.offsetX, 100)
eq("目前版面用容器位置 y", A.systems[1].anchorInfo.offsetY, -68)
eq("第二點拿掉", A.systems[1].anchorInfo2, nil)
eq("只有第二點髒：第一點不動", A.systems[2].anchorInfo.offsetX, 5)
eq("只有第二點髒：第二點拿掉", A.systems[2].anchorInfo2, nil)
eq("別人的錨點不動", A.systems[3].anchorInfo.relativeTo, "PlayerFrame")
eq("別人的預設位置旗標不動", A.systems[3].isInDefaultPosition, true)
eq("別的版面擺中央", B.systems[1].anchorInfo.point, "CENTER")
eq("別的版面位移歸零", B.systems[1].anchorInfo.offsetX, 0)
eq("清過之後再跑：回 0", (S.Run()), 0)
eq("清過之後再跑：沒再存", saved, 1)

-- 不能做的時機
stored = Fresh(true); combat = true
local n, why = S.Run()
eq("戰鬥中不做", why, "combat"); combat = false
editing = true
n, why = S.Run()
eq("編輯模式開著不做", why, "editing"); editing = false
eq("兩次都沒存", saved, 1)

print(("LayoutScrub_test: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
