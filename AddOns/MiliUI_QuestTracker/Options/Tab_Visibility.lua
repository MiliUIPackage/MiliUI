------------------------------------------------------------
-- 「自動摺疊」分頁
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local tab, scroll, refreshers

local function RefreshAll()
    if not refreshers then return end
    for _, fn in ipairs(refreshers) do fn() end
end

local function Apply()
    ns.Fire("Apply")
end

local function BuildControls()
    return {
        { type = "header", label = L["Fold the list automatically"] },
        { type = "text",   label = L["These only fold the list while the situation lasts — it comes back on its own afterwards. Folding it yourself from the title bar is remembered across reloads instead."] },
        { type = "toggle", key = "raidBoss",     label = L["During raid boss fights"] },
        { type = "toggle", key = "raid",         label = L["Anywhere inside a raid"] },
        { type = "toggle", key = "dungeon",      label = L["Inside dungeons"] },
        { type = "toggle", key = "delve",        label = L["Inside delves"] },
        { type = "toggle", key = "arena",        label = L["In arenas"] },
        { type = "toggle", key = "battleground", label = L["In battlegrounds"] },
        { type = "toggle", key = "combat",       label = L["Whenever you are in combat"] },
        { type = "toggle", key = "mythicPlus",   label = L["During a Mythic+ run"] },
        { type = "toggle", key = "vehicle",      label = L["While controlling a vehicle"] },
        { type = "text",   label = L["Only vehicles that replace your action bar count — sitting on someone's passenger seat does not."] },

        { type = "header", label = L["While folded"] },
        { type = "toggle", key = "keepScenario", label = L["Keep event progress"] },
        { type = "text",   label = L["Dungeon bosses, delves and outdoor events stay right where Blizzard draws them instead of folding with the list — only quests, campaigns, achievements and the like fold away. During a Mythic+ run with the timer panel on, the whole list still folds."] },
        { type = "text",   label = L["Clicking the title bar during an automatic fold only peeks: opening it and folding it again are never saved. Once the situation ends the list goes back to how you had it, and the next time it starts the list folds again."] },
        { type = "text",   label = L["One limitation worth knowing: if Edit Mode has the tracker anchored to an action bar, the game marks it protected and refuses to let addons re-parent it mid-combat. It still fades out, but a fold that landed before the fight cannot be opened again until combat ends."] },
    }
end

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["Folding"])
    local ctx = ns.Controls.MakeCtx(function() return ns.db.visibility end, Apply)
    local controls = BuildControls()
    -- 永恆版沒有傳奇鑰石與探究：那兩條永遠不會成立，不列（DB 值不動）
    if ns.IS_FOREVER then
        for i = #controls, 1, -1 do
            local key = controls[i].key
            if key == "mythicPlus" or key == "delve" then tremove(controls, i) end
        end
    end
    local _
    _, refreshers = ns.Options.BuildScrollBody(scroll, controls, ctx)
end

ns.RegisterCallback("ShowOptionsTab", "visibilityTab", function(id)
    if id ~= "visibility" then
        if tab then tab:Hide() end
        return
    end
    Init()
    RefreshAll()
    tab:Show()
end)

ns.RegisterCallback("SettingsChanged", "visibilityTab", function()
    if tab and tab:IsShown() then RefreshAll() end
end)
