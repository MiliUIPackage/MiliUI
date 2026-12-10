------------------------------------------------------------
-- 對外入口：/mqol 指令、米利UI選單項目、插件收納選單
-- 開設定一律走 ns.Host.Open（有本體就開本體的「便利功能」分頁，否則開自己的視窗）
------------------------------------------------------------
local _, ns = ...
local L = ns.L

function ns.OpenOptions()
    ns.Host.Open()
end

-- 插件選單（小地圖旁的收納選單）
function _G.MiliUIQoL_OnAddonCompartmentClick()
    ns.OpenOptions()
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。直接往全域表塞：
-- 玩家可能只裝這支、沒有本體。接口說明見 MiliUI/Menu.lua。
-- 本體的快速設定也靠同一個 key（Roster.lua 的 menuKey = "qol"）開設定。
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "qol",
    text    = ns.TITLE,
    icon    = "Interface\\Icons\\INV_Misc_Gear_01",
    order   = 55,
    OnClick = function() ns.OpenOptions() end,
}

SLASH_MILIUIQOL1 = "/mqol"
SLASH_MILIUIQOL2 = "/miliuiqol"
SlashCmdList.MILIUIQOL = function(msg)
    msg = strtrim(strlower(msg or ""))
    if msg == "reset" then
        ns.DB.ResetAll()
    elseif msg == "migrate" then
        -- 補搬：第一次啟動時剛好沒開 MiliUI，或印記蓋了之後才加進遷移清單的設定。
        -- 會覆蓋現有設定，所以只在明確下指令時跑。
        local ok, moved, fromSkin = ns.DB.RunMigration()
        if ok then
            ns.Print(L["Moved %d settings from the MiliUI pack%s. Reloading the UI."]:format(moved,
                fromSkin and L[", plus the character sheet settings from MiliUI Skin"] or ""))
            C_Timer.After(1, ReloadUI)
        else
            ns.Print(L["No settings to move (neither the MiliUI pack nor MiliUI Skin has saved any related settings)."])
        end
    elseif msg == "debug loot" then
        ns.LootToast.Debug()
    elseif msg == "debug" then
        ns.Print("v" .. ns.VERSION .. "  migration=" .. tostring(ns.db and ns.db.miliuiMigration)
            .. "  skinExtras=" .. tostring(ns.db and ns.db.skinExtrasMigration)
            .. "  host=" .. tostring(ns.Host.Mode()) .. "  legacyCore=" .. tostring(ns.legacyCore))
        -- 角色面板的自建功能：建了哪些、哪些暴雪物件找不到（暴雪改版改名的線索）
        if ns.CharSheet then
            local built = {}
            for k, v in pairs(ns.CharSheet.built) do
                built[#built + 1] = tostring(type(k) == "string" and k or "hud/gear") .. "=" .. tostring(v)
            end
            table.sort(built)
            print("  " .. L["Character sheet: %s"]:format(#built > 0 and table.concat(built, " ") or L["not built yet"])
                .. (#ns.CharSheet.missing > 0 and ("  " .. L["Not found: %s"]:format(table.concat(ns.CharSheet.missing, L[", "]))) or ""))
        end
        local eventLine = ns.HideExternalEventButton and ns.HideExternalEventButton.DebugLine()
        if eventLine then print("  " .. eventLine) end
        if #ns.errors == 0 then
            print(L["  No errors recorded"])
        else
            for i, err in ipairs(ns.errors) do
                print(("  %d. %s"):format(i, err))
            end
        end
        print("  |cff808080" .. L["/mqol debug loot: loot toast filter status and the last 10 entries"] .. "|r")
    else
        ns.OpenOptions()
    end
end
