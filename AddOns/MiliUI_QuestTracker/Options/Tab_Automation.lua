------------------------------------------------------------
-- 「自動化」分頁：自動接／交任務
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

------------------------------------------------------------
-- 「先等一下再接」的 NPC 名單：一列一筆（名稱＋ID），右邊編輯／移除；
-- 清單底下兩顆：加入當前目標、輸入 ID 新增
--
-- ⚠ 列會回收再用，所以 OnClick 一律讀 row.npcID，不要把 id 抓進 closure ——
--   捲幾次之後那個 closure 會指到別筆（共用層 README 特別點名的坑）。
-- 增刪一律走 ns.AutoQuest.AddNPC／RemoveNPC：那兩支負責維護 dismissedNPCs
-- （玩家移除過的內建名單不會被併回來；自己加回來就解除）。
------------------------------------------------------------
local npcPopup

-- 新增與編輯共用一個彈窗。oldID 是 nil ＝ 新增
local function OpenNPCPopup(oldID)
    local AQ = ns.AutoQuest
    if not npcPopup then
        npcPopup = ns.W.CreateInputPopup(ns.Options.panel, 340, L["Add an NPC"], {
            { key = "id", label = L["NPC ID"], maxLetters = 10,
              hint = L["The number in the NPC's Wowhead address (npc=12345)."] },
            { key = "name", label = L["Name (optional)"], maxLetters = 60 },
        })
    end
    local saved = oldID and ns.db.automation.slowNPCs[oldID]
    npcPopup:Open({
        id = oldID or "",
        -- 內建名單沒有備註名稱：帶入查到的名字當起點，玩家不改就照存
        name = oldID and (type(saved) == "string" and saved or AQ.NPCName(oldID)) or "",
    }, function(v)
        local id = tonumber(v.id)
        if not (id and id > 0 and id % 1 == 0) then
            ns.Print("|cffff9900" .. L["That is not a valid NPC ID."] .. "|r")
            return false
        end
        -- 改了 ID ＝ 舊的那筆不要了（內建的也一樣，所以走 RemoveNPC 記進 dismissed）
        if oldID and oldID ~= id then AQ.RemoveNPC(oldID) end
        AQ.AddNPC(id, v.name)
        ns.Fire("SettingsChanged")
    end, oldID and L["Edit the NPC"] or L["Add an NPC"])
end

local function AddTarget()
    local AQ = ns.AutoQuest
    local id = AQ.NPCIDFromUnit("target")
    if not id then
        ns.Print("|cffff9900" .. L["Target the quest giver first."] .. "|r")
        return
    end
    local name = UnitName("target")
    if type(name) ~= "string" or name == "" or ns.Secret.IsSecret(name) then name = nil end
    if ns.db.automation.slowNPCs[id] then
        ns.Print(L["%s (%d) is already on the list."]:format(name or "NPC", id))
        return
    end
    AQ.AddNPC(id, name)
    ns.Print(L["Added %s (%d) to the list."]:format(name or "NPC", id))
    ns.Fire("SettingsChanged")
end

local LIST_H, BTN_H, GAP = 120, 22, 8

local function BuildNPCList(parent, x, y, width, ctx)
    local W = ns.W
    local list = W.CreateRowList(parent, width - 24, LIST_H, 22, function(row)
        row.del = W.CreateButton(row, L["Remove"], "red", 56, 18)
        row.del:SetPoint("RIGHT", -4, 0)
        row.del:SetScript("OnClick", function(self)
            local id = self:GetParent().npcID
            if not id then return end
            ns.AutoQuest.RemoveNPC(id)
            ns.Fire("SettingsChanged")
        end)

        row.edit = W.CreateButton(row, L["Edit"], "normal", 56, 18)
        row.edit:SetPoint("RIGHT", row.del, "LEFT", -4, 0)
        row.edit:SetScript("OnClick", function(self)
            local id = self:GetParent().npcID
            if id then OpenNPCPopup(id) end
        end)

        row.label = row:CreateFontString(nil, "OVERLAY")
        row.label:SetFontObject(W.fontNormal)
        row.label:SetPoint("LEFT", 4, 0)
        row.label:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
    end)
    list:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 12, y)

    -- 開關型以外、一個區塊最多一顆 primary：最常用的「加入當前目標」拿走
    local addTarget = W.CreateButton(parent, L["Add current target"], "primary", 150, BTN_H)
    addTarget:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -GAP)
    addTarget:SetScript("OnClick", AddTarget)

    local addByID = W.CreateButton(parent, L["Add by ID"], "normal", 110, BTN_H)
    addByID:SetPoint("LEFT", addTarget, "RIGHT", 6, 0)
    addByID:SetScript("OnClick", function() OpenNPCPopup(nil) end)

    local function Refresh()
        local db = ns.db.automation.slowNPCs
        local ids = {}
        for id in pairs(db) do ids[#ids + 1] = id end
        table.sort(ids)
        list:Update(ids, function(row, id)
            row.npcID = id
            -- 列會回收：空清單那一輪把兩顆鈕藏起來了，這裡要記得開回來
            row.del:Show()
            row.edit:Show()
            -- 有備註用備註；內建的那幾筆跟客戶端問名字，問不到就只印編號
            local name = ns.AutoQuest.NPCName(id)
            if name then
                row.label:SetText(("%s  |cff808080%d|r"):format(name, id))
            else
                row.label:SetText(tostring(id))
            end
        end)
        if #ids == 0 then
            list:Update({ 0 }, function(row)
                row.npcID = nil
                row.label:SetText("|cff808080" .. L["Nothing yet — every quest is accepted instantly."] .. "|r")
                row.del:Hide()
                row.edit:Hide()
            end)
        end
    end
    Refresh()
    return LIST_H + GAP + BTN_H + 12, Refresh
end

local function BuildControls()
    local controls = {}

    -- 讓路說明排在最上面（Leatrix 開著哪一項，我們那一項就不動手）。內容是登入當下讀到的 Leatrix SavedVariables ——
    -- 他的執行期設定是檔案內的 local，外面看不到，所以玩家在遊戲中改了要等
    -- 下次 /reload 這行才會消失。文案要自己講出這件事，不然看起來像壞掉
    local conflict = ns.AutoQuest.LeatrixConflict()
    if conflict then
        controls[#controls + 1] = { type = "header", label = L["Another addon is doing this too"] }
        controls[#controls + 1] = { type = "text",
            label = L["When you logged in, Leatrix Plus had its own quest automation switched on, so the matching switches below stand aside and leave those quests to it. Two addons answering the same NPC means duplicate calls and the odd stray error. To use the ones here instead, turn Leatrix Plus's \"Automate quests\" off and reload."] }
    end

    controls[#controls + 1] = { type = "header", label = L["Turning quests in"] }
    controls[#controls + 1] = { type = "toggle", key = "autoTurnIn", label = L["Turn quests in automatically"] }
    controls[#controls + 1] = { type = "text",
        label = L["Picks the finished quest out of the dialogue, presses Continue, and takes the reward. Quests that let you choose between rewards are always left for you."] }
    controls[#controls + 1] = { type = "toggle", key = "skipCostQuests", label = L["Never hand over gold, currency or reagents"] }
    controls[#controls + 1] = { type = "text",
        label = L["Some quests take money or materials when you hand them in. That cannot be undone, so those are always left for you to confirm."] }

    controls[#controls + 1] = { type = "header", label = L["Picking quests up"] }
    controls[#controls + 1] = { type = "toggle", key = "autoAccept", label = L["Accept quests automatically"] }
    controls[#controls + 1] = { type = "toggle", key = "preventMulti", label = L["Skip when the NPC offers several quests"] }
    controls[#controls + 1] = { type = "text",
        label = L["With several quests on offer there is no right guess, so nothing is picked and the list stays open."] }

    controls[#controls + 1] = { type = "header", label = L["Both"] }
    controls[#controls + 1] = { type = "toggle", key = "shiftSkip", label = L["Hold Shift to pause"] }
    controls[#controls + 1] = { type = "text",
        label = L["Dialogue windows with a coloured or bracketed option — skip-ahead prompts, faction choices — are always left alone."] }

    ------------------------------------------------------------
    -- 先等一下再接的 NPC
    --
    -- 文案要先解釋「為什麼會有這張名單」，玩家才知道什麼樣的 NPC 該加進來。
    ------------------------------------------------------------
    controls[#controls + 1] = { type = "header", label = L["Quest givers that need a moment"] }
    controls[#controls + 1] = { type = "text",
        label = L["A few quests — weekly ones especially — refuse to be accepted the instant their window opens: the window flashes and nothing happens. Quests are accepted immediately by default; the ones offered by the NPCs listed below get a short wait first."] }
    controls[#controls + 1] = { type = "text",
        label = L["The list is shared by every character on the account. New built-in entries arrive with updates; the ones you remove stay removed."] }

    controls[#controls + 1] = { type = "slider", key = "acceptWait", label = L["Wait first"],
        min = ns.AutoQuest.MIN_WAIT, max = ns.AutoQuest.MAX_WAIT, step = 0.1 }
    controls[#controls + 1] = { type = "text",
        label = L["Seconds, and only for the NPCs listed below — everything else is still accepted the moment it appears. If a quest from a listed NPC fails even after waiting, this goes up by 0.1 on its own."] }

    controls[#controls + 1] = { type = "custom", label = L["NPC list"], h = 162,
        build = BuildNPCList }

    controls[#controls + 1] = { type = "button", label = "", text = L["Clear the list"],
        color = "red", confirm = L["Remove every NPC from the list? Built-in entries will not come back on their own."],
        onClick = function()
            -- 逐筆走 RemoveNPC（記成「不要」），理由同單筆移除
            local ids = {}
            for npcID in pairs(ns.db.automation.slowNPCs) do ids[#ids + 1] = npcID end
            for _, npcID in ipairs(ids) do ns.AutoQuest.RemoveNPC(npcID) end
            ns.Fire("SettingsChanged")
        end }

    controls[#controls + 1] = { type = "header", label = L["Switches on the title bar"] }
    controls[#controls + 1] = { type = "toggle", key = "showTurnInToggle", label = L["Show the auto turn-in switch"] }
    controls[#controls + 1] = { type = "toggle", key = "showAcceptToggle", label = L["Show the auto accept switch"] }

    return controls
end

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["Automation"])
    local ctx = ns.Controls.MakeCtx(function() return ns.db.automation end, Apply)
    local _
    _, refreshers = ns.Options.BuildScrollBody(scroll, BuildControls(), ctx)
end

ns.RegisterCallback("ShowOptionsTab", "automationTab", function(id)
    if id ~= "automation" then
        if tab then tab:Hide() end
        return
    end
    Init()
    RefreshAll()
    tab:Show()
end)

ns.RegisterCallback("SettingsChanged", "automationTab", function()
    if tab and tab:IsShown() then RefreshAll() end
end)
