------------------------------------------------------------
-- 對外入口：/mquest 指令、插件選單按鈕、米利UI選單那一筆
------------------------------------------------------------
local _, ns = ...

local L = ns.L

function ns.OpenOptions(tabId)
    ns.Options.Open(tabId)
end

-- 插件選單（小地圖旁的收納選單）
function _G.MiliUIQuestTracker_OnAddonCompartmentClick()
    ns.OpenOptions()
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。
-- 直接往全域表塞而不是呼叫 MiliUI 的函式：兩邊沒有相依宣告，載入順序不保證，
-- 而且玩家可能只裝這支、根本沒有 MiliUI 套組。接口說明見 MiliUI/Menu.lua。
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "questtracker",
    text    = L["MiliUI Quest Tracker"],
    icon    = "Interface\\Icons\\INV_Misc_Book_09",
    order   = 85,
    OnClick = function() ns.OpenOptions() end,
}

SLASH_MILIUIQUEST1 = "/mquest"
SLASH_MILIUIQUEST2 = "/miliuiquest"
SlashCmdList.MILIUIQUEST = function(msg)
    msg = strtrim(strlower(msg or ""))

    if msg == "fold" or msg == "toggle" then
        ns.Visibility.ToggleManualFold()

    elseif msg == "reset" then
        ns.DB.ResetAll()
        ns.Print(L["Restored the default settings."])

    elseif msg == "trace" then
        ns.AutoQuest.trace = not ns.AutoQuest.trace
        ns.AutoQuest.SetMessageCapture(ns.AutoQuest.trace)
        ns.Print(ns.AutoQuest.trace
            and "|cff88ccff" .. L["Quest automation trace ON — reproduce the problem, then paste the lines here."] .. "|r"
            or L["Quest automation trace off."])

    elseif msg:match("^slow") then
        -- 「先等一下再接」的 NPC 名單（設定頁「自動化」分頁管的那張）
        local db = ns.db.automation.slowNPCs
        if msg:match("clear") then
            -- 逐筆記成「不要」再清空，否則下次登入內建名單會把它們併回來
            local ids = {}
            for npcID in pairs(db) do ids[#ids + 1] = npcID end
            for _, npcID in ipairs(ids) do ns.AutoQuest.RemoveNPC(npcID) end
            ns.Fire("SettingsChanged")
            ns.Print(L["Cleared the delayed-accept NPC list."])
        else
            local ids = {}
            for id in pairs(db) do ids[#ids + 1] = id end
            table.sort(ids)
            -- 秒數是共用的，印一次就好，不要逐筆列
            ns.Print(L["NPCs whose quests wait %.2fs before accepting: %s"]:format(
                ns.AutoQuest.Wait(),
                #ids > 0 and table.concat(ids, ", ") or "—"))
        end

    elseif msg:match("^delay") then
        -- 診斷用：把接受任務前的等待拉長，就能在插件動手之前自己手動點一次。
        -- session 內有效、不存檔
        local secs = tonumber(msg:match("^delay%s+([%d%.]+)$"))
        if secs and secs >= 0 and secs <= 10 then
            -- 這個值平常是自己學出來的；手動設是給「想直接跳到某個值」用的。
            -- 存檔（不再是 session 內有效）—— 它現在跟學到的是同一個值
            ns.db.automation.acceptWait = secs
            ns.Print(L["Wait before accepting set to %.2fs."]:format(ns.AutoQuest.Wait()))
        else
            ns.Print(L["Usage: /mquest delay <seconds 0-10>"]
                .. "  (" .. ("%.2f"):format(ns.AutoQuest.Wait()) .. ")")
        end

    elseif msg:match("^debug") then
        -- 完整報告開在可以整段複製的視窗裡；聊天視窗只留判定那一句。
        -- `/mquest debug chat` 全部印進聊天視窗（視窗開不了的時候用）
        local lines, _, verdict = ns.Diag.Report()
        local conflict = ns.AutoQuest.LeatrixConflict()
        if conflict then
            lines[#lines + 1] = ("  Leatrix Plus: accept=%s turnIn=%s"):format(
                tostring(conflict.accept), tostring(conflict.turnIn))
        end
        ns.Print(verdict)
        if msg:match("chat") or not ns.Diag.ShowWindow(lines) then
            for _, line in ipairs(lines) do print(line) end
        else
            ns.Print(L["Diagnostic report is open — copy the whole window and paste it to the author."])
        end

    else
        ns.OpenOptions()
    end
end

------------------------------------------------------------
-- 任務自動化的對外 API（給 MiliUI_QoL 的「便利功能」設定用）
--
-- 本體有一份基本型的自動交接任務（2026-10 起在 MiliUI_QoL/Modules/Quest_Automation.lua）。
-- 這支有載入的時候本體那份整個不註冊事件，本體設定頁的兩個開關改成讀寫
-- 這裡的 ns.db.automation——兩邊看到的是同一份設定，由這支來做。
-- ⚠ 本體拿「這張表在不在」判斷要不要讓位：改名或拿掉就會變成兩邊各接一次。
--
-- ns.db 要等 PLAYER_LOGIN 才有（Core/Init.lua），之前讀到的是 nil。
-- 寫完要 Fire Apply：標題列上的兩顆開關靠它重畫。
------------------------------------------------------------
local function Automation() return ns.db and ns.db.automation end

local function SetAutomation(key, v)
    local au = Automation()
    if not au then return end
    au[key] = v and true or false
    ns.Fire("Apply")
    ns.Fire("SettingsChanged")
end

MiliUI_QuestAutomation = {
    IsReady       = function() return Automation() ~= nil end,
    IsAutoTurnIn  = function() local au = Automation(); return au and au.autoTurnIn and true or false end,
    SetAutoTurnIn = function(v) SetAutomation("autoTurnIn", v) end,
    IsAutoAccept  = function() local au = Automation(); return au and au.autoAccept and true or false end,
    SetAutoAccept = function(v) SetAutomation("autoAccept", v) end,
    OpenSettings  = function() ns.OpenOptions("automation") end,
}
