------------------------------------------------------------
-- 對外入口：/mbt 指令、插件選單按鈕
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local S = ns.Secret

function ns.OpenOptions(tabId)
    ns.Options.Open(tabId)
end

-- 插件選單（小地圖旁的收納選單）
function _G.MiliUIBossTimeline_OnAddonCompartmentClick()
    ns.OpenOptions()
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。
-- 直接往全域表塞而不是呼叫 MiliUI 的函式：兩邊沒有相依宣告，載入順序不保證，
-- 而且玩家可能只裝這支、根本沒有 MiliUI 套組。接口說明見 MiliUI/Menu.lua。
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "bosstimeline",
    text    = L["MiliUI Boss Timeline"],
    icon    = "Interface\\Icons\\Spell_Holy_BorrowedTime",
    order   = 66,
    OnClick = function() ns.OpenOptions() end,
}

------------------------------------------------------------
-- /mbt check：時間軸上現在有什麼、各是誰加的
-- ⚠ 暴雪首領事件的名稱是秘密值，一個都不印（只印條數）
------------------------------------------------------------
local function Report()
    ns.Print("v" .. ns.VERSION)
    -- 存檔診斷（DB.Init 記的）：回報「重載後設定都重置」時先看這一行
    local sc = ns.saveCheck
    if sc and not sc.fromDisk then
        print("  " .. L["Save file: nothing was read this session (first use, or the file wasn't written or couldn't be read)."])
    elseif sc and sc.savedAt then
        print("  " .. L["Save file: read from disk, last written %s (%s ago)."]:format(
            date("%Y-%m-%d %H:%M:%S", sc.savedAt), SecondsToTime(math.max(1, time() - sc.savedAt))))
    elseif sc then
        print("  " .. L["Save file: read from disk (written by an older version, no time recorded)."])
    end
    local counts = { blizzard = 0, mine = 0, other = 0, editmode = 0 }
    for id, rec in ns.Events.Iterate() do
        counts[rec.kind] = (counts[rec.kind] or 0) + 1
        if rec.kind == "blizzard" and rec.ident then
            print(("  #%d  %s  %s  (%s)"):format(id, L["Blizzard"], rec.ident.name, rec.ident.source))
        elseif rec.kind == "other" or rec.kind == "mine" then
            local rem = S.PlainNumber(S.SafeCall(C_EncounterTimeline.GetEventTimeRemaining, id))
            local who = rec.kind == "mine" and L["My custom timeline"] or ns.Owners.Label(rec.owner)
            print(("  #%d  %s  %s  %s"):format(id, who, S.PlainText(rec.name) or "?",
                rem and ("%.1fs"):format(rem) or "-"))
        end
    end
    print(("  %s %d   %s %d   %s %d"):format(L["Blizzard"], counts.blizzard,
        L["Mine"], counts.mine, L["Other addons"], counts.other))
    print("  " .. L["Hiding Blizzard's timeline:"] .. " " .. (ns.BlizzardView.IsHiding() and L["yes"] or L["no"])
        .. "   DBM: " .. (ns.Identify.DBMHooked() and L["yes"] or L["no"])
        .. "   MRT: " .. (ns.MRTData.Available() and L["yes"] or L["no"]))

    -- 外部來源：目前場景、這裡每一格的設定與實際使用的來源、各來源裝了沒、轉接器掛上沒、幾筆（幾筆被合併掉）、藏原條
    local SRC = ns.Sources
    print("  " .. L["Where you are: %s"]:format(SRC.SceneLabel()))
    for _, cell in ipairs(SRC.SceneCells()) do
        print("  " .. L["%s — setting: %s. %s"]:format(SRC.CellLabel(cell),
            SRC.PickLabel(SRC.Pick(cell)), SRC.Describe(cell)))
    end
    SRC.Evaluate(ns.Screen.Filter)
    local total, merged = {}, {}
    for _, rec in SRC.Iterate() do
        total[rec.source] = (total[rec.source] or 0) + 1
        if rec.alive and not rec.drawn then merged[rec.source] = (merged[rec.source] or 0) + 1 end
    end
    for _, src in ipairs(SRC.ORDER) do
        local installed, active, here = SRC.Status(src)
        print("  " .. L["%s — used here: %s, installed: %s, hooked: %s, entries: %d (merged: %d)"]:format(
            SRC.LABEL[src], here and L["yes"] or L["no"], installed and L["yes"] or L["no"],
            active and L["yes"] or L["no"], total[src] or 0, merged[src] or 0))
    end
    for _, src in ipairs(SRC.HIDE_ORDER) do
        local on, state = SRC.HideStatus(src)
        print("  " .. L["Hide %s's bars: option %s, hidden now: %s"]:format(
            SRC.LABEL[src], on and L["on"] or L["off"], SRC.HideStateLabel(state)))
    end
    print("  " .. L["Spell names for other addons: %s"]:format(
        ns.db.display.originalNames == true and L["on"] or L["off"]))

    if ns.errors and #ns.errors > 0 then
        print("  " .. L["Errors:"])
        for i, err in ipairs(ns.errors) do
            print(("   %d. %s"):format(i, err))
        end
    end
end

SLASH_MILIUIBT1 = "/mbt"
SLASH_MILIUIBT2 = "/bosstimeline"
SlashCmdList.MILIUIBT = function(msg)
    msg = strtrim(strlower(msg or ""))
    if msg == "reset" then
        ns.DB.ResetAll()
    elseif msg == "check" then
        Report()
    elseif msg == "stop" then
        ns.Scheduler.Stop()
    elseif msg == "minimap" then
        ns.Minimap.SetShown(not (ns.db.minimap and ns.db.minimap.show))
        ns.Print(ns.db.minimap.show and L["Minimap button shown."] or L["Minimap button hidden. Type /mbt minimap to bring it back."])
    elseif msg == "ej" or msg:match("^ej%s") then
        ns.JournalReport.Open(strtrim(msg:sub(3)))
    else
        ns.OpenOptions()
    end
end
