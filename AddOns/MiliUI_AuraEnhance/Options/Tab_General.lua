------------------------------------------------------------
-- 「一般」分頁：隱藏增益框／減益框
--
-- 這兩顆勾選不存我們的 DB：讀寫都是暴雪編輯模式各自那個框的「顯示」設定
-- （Modules/Visibility.lua）。沒勾＝我們不去動它，暴雪預設是總是顯示。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local tab, scroll, refreshers

local function RefreshAll()
    if not refreshers then return end
    for _, fn in ipairs(refreshers) do fn() end
end

local VIS_FAIL = {
    combat  = L["Can't change settings during combat"],
    editing = L["Close Edit Mode first, then try again."],
    preset  = L["Blizzard's preset layouts can't be changed. Save a copy of the layout in Edit Mode first."],
    missing = L["This game version has no visibility setting for that frame."],
}

local CONTROLS = {
    { type = "header", label = L["Hide frames"] },
    { type = "toggle", key = "buffs",   label = L["Hide buffs"] },
    { type = "toggle", key = "debuffs", label = L["Hide debuffs"] },
    { type = "text",   label = L["These two switches change Blizzard's own Edit Mode visibility setting for each frame, so the game itself hides it. Unchecking sets the frame back to always shown."] },
}

local ctx = {
    get = function(spec) return ns.Visibility.IsHidden(spec.key) end,
    set = function(spec, v)
        local ok, why = ns.Visibility.SetHidden(spec.key, v)
        if not ok then
            local msg = VIS_FAIL[why] or VIS_FAIL.missing
            -- 找不到設定時附上卡在哪一步，回報問題才有線索
            if why == "missing" then msg = msg .. " (" .. tostring(ns.Visibility.stage) .. ")" end
            ns.Print(msg)
        else
            -- 暴雪重讀版面要一點時間；過一下還沒照做就問要不要重載
            local which = spec.key
            C_Timer.After(0.5, function()
                if not InCombatLockdown() and not ns.Visibility.Applied(which) then
                    ns.Options.AskReload()
                end
                RefreshAll()
            end)
        end
        -- 改不了的時候把勾選彈回實際的值（這一幀控件自己還在處理點擊）
        C_Timer.After(0, RefreshAll)
    end,
    apply = function() end,
}

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["General"])
    local _
    _, refreshers = ns.Options.BuildScrollBody(scroll, CONTROLS, ctx)
end

ns.RegisterCallback("ShowOptionsTab", "generalTab", function(id)
    if id ~= "general" then
        if tab then tab:Hide() end
        return
    end
    Init()
    RefreshAll()
    tab:Show()
end)

-- 玩家可能在編輯模式改了顯示設定：每次設定變動也重讀
ns.RegisterCallback("SettingsChanged", "generalTab", function()
    if tab and tab:IsShown() then RefreshAll() end
end)
