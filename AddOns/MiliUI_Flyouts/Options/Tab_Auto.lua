------------------------------------------------------------
-- 「自動」分頁：內建種類一排（拖到快捷列、或點一下拿到游標上）＋自訂組合（對照表 §6.4）
--
-- 拿到游標＝Auto.Pickup：第一次用才建宿主巨集與 flyout 記錄（巨集欄滿了會明講）。
-- 自訂組合：勾成分（勾的順序就是選單裡的順序，旁邊寫出來）→ 建立；下方一排是已建的：
--   點／拖圖示＝拿到游標、「名稱與圖示」＝圖示視窗只改名稱與圖片（巨集一起改）、「刪除」＝確認後連巨集一起刪。
-- 巨集的建立／改名／刪除戰鬥中會被擋：整頁反灰。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options
local R = ns.AutoRules

local tab, content
local builtin, partBoxes, mixRows = {}, {}, {}
local picked = {}
local orderText, createBtn, mixNote, orderY
local ICON = 36
local BUILTIN_STEP = ICON + 20      -- 內建那一排：每顆底下有名稱，間距放寬（審查 外觀 二-9）

local function Tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    ns.TipText(GameTooltip, ns.Auto.Name(self.code), 1, 1, 1)
    GameTooltip:AddLine(L["Drag it to an action bar, or click to put it on your cursor."], 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L["It fills itself with what you have."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end

local function IconButton(parent)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(ICON, ICON)
    W.Stylize(b, { 0, 0, 0, 1 })
    -- 圖示貼在 1px 邊框內：內縮跟邊框同一個 P.Pixel（審查 外觀 7）
    local px = ns.P.Pixel(1, b)
    b.icon = ns.P.NoSnap(b:CreateTexture(nil, "ARTWORK"))
    b.icon:SetPoint("TOPLEFT", px, -px)
    b.icon:SetPoint("BOTTOMRIGHT", -px, px)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b.icon)
    hl:SetColorTexture(1, 1, 1, 0.18)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function(self) ns.Auto.Pickup(self.code) end)
    b:SetScript("OnDragStart", function(self) ns.Auto.Pickup(self.code) end)
    b:SetScript("OnEnter", Tip)
    b:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    return b
end

local function Text(y, s, font)
    local fs = content:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font or W.fontSmall)
    fs:SetJustifyH("LEFT")
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    fs:SetWidth(Options.FORM_W - 40)
    fs:SetText(s)
    return fs, y - fs:GetStringHeight() - 10
end

local function OrderLine()
    local names = {}
    for i, p in ipairs(picked) do names[i] = ns.Auto.PartName(p) end
    if #names == 0 then return L["Tick one or more kinds. The order you tick them is the order in the menu."] end
    return L["Order: %s"]:format(table.concat(names, ", "))
end

local Refresh

local function OpenEdit(code)
    if ns.IconWindow then ns.IconWindow.OpenMix(code) end
end

local function Remove(code)
    ns.Confirm.Show({
        text = L["Delete \"%s\"?"]:format(ns.Auto.Name(code)),
        note = L["Its macro is deleted too, and the button disappears from your action bars."],
        warn = L["This can't be undone."],
        accept = L["Delete"], danger = true,
        onAccept = function() ns.Auto.DeleteMix(code); Refresh() end,
    })
end

local function MixRow(i)
    local r = mixRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, content)
    r:SetSize(Options.FORM_W - 32, ICON + 4)
    r.btn = IconButton(r)
    r.btn:SetPoint("LEFT", 0, 0)
    r.name = r:CreateFontString(nil, "OVERLAY")
    r.name:SetFontObject(W.fontNormal)
    r.name:SetPoint("LEFT", r.btn, "RIGHT", 8, 6)
    r.name:SetJustifyH("LEFT")
    r.parts = r:CreateFontString(nil, "OVERLAY")
    r.parts:SetFontObject(W.fontSmall)
    r.parts:SetPoint("LEFT", r.btn, "RIGHT", 8, -8)
    r.parts:SetJustifyH("LEFT")
    r.parts:SetWidth(300)
    r.parts:SetWordWrap(false)
    r.del = W.CreateButton(r, L["Delete"], "normal", 80, 22)
    W.FitButton(r.del, 80, 22)
    r.del:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.edit = W.CreateButton(r, L["Name and icon"], "normal", 110, 22)
    W.FitButton(r.edit, 110, 22)
    r.edit:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
    mixRows[i] = r
    return r
end

function Refresh()
    if not (tab and tab:IsShown()) then return end
    local peace = not InCombatLockdown()
    for _, b in ipairs(builtin) do
        b.icon:SetTexture(ns.Auto.Texture(b.code))
        b:SetEnabled(peace)
        b.icon:SetDesaturated(not peace)
    end
    for _, cb in ipairs(partBoxes) do
        cb:SetChecked(false)
        for _, p in ipairs(picked) do if p == cb.part then cb:SetChecked(true) end end
        cb:SetEnabled(peace)
    end
    orderText:SetText(OrderLine())
    local list = ns.Auto.Mixes()
    createBtn:SetEnabled(peace and #picked > 0 and #list < R.MAX_MIXES)
    mixNote:SetText(#list >= R.MAX_MIXES and L["You have 7 custom flyouts, the most there can be. Delete one to make another."]
        or L["Up to 7. Each one uses a general macro slot for its button."])
    -- 「順序：…」那行的高度照實際的字（勾越多越長、歐語會換行）：建立鈕、說明、已建的清單都接在它下面
    -- （原本在空字串時量高度，字一出現就跟建立鈕疊在一起，審查 外觀 二-2）
    local y = orderY - math.max(orderText:GetStringHeight(), 14) - 8
    createBtn:ClearAllPoints()
    createBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    y = y - 34
    mixNote:ClearAllPoints()
    mixNote:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    y = y - math.max(mixNote:GetStringHeight(), 12) - 14
    for i, m in ipairs(list) do
        local r = MixRow(i)
        r.btn.code = m.id
        r.btn.icon:SetTexture(ns.Auto.Texture(m.id))
        r.btn:SetEnabled(peace)
        r.name:SetText(ns.Auto.Name(m.id))
        local names = {}
        for j, p in ipairs(m.parts) do names[j] = ns.Auto.PartName(p) end
        r.parts:SetText(table.concat(names, ", "))
        r.edit:SetEnabled(peace)
        r.edit:SetScript("OnClick", function() OpenEdit(m.id) end)
        r.del:SetEnabled(peace)
        r.del:SetScript("OnClick", function() Remove(m.id) end)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
        r:Show()
        y = y - ICON - 10
    end
    for i = #list + 1, #mixRows do mixRows[i]:Hide() end
    content:SetHeight(-y + 10)
    content.scroll:SetContentHeight(-y + 10)
end

local function Init()
    if tab then return end
    local scroll
    tab, scroll = Options.MakeFormTab(L["Automatic"])
    content = CreateFrame("Frame", nil, scroll.child)
    content:SetPoint("TOPLEFT")
    content:SetSize(Options.FORM_W, 1)
    content.scroll = scroll
    local y = -6
    local title = W.CreateGroupLabel(content, L["Ready-made"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 26
    local x = 16
    for _, code in ipairs(R.BUILTIN) do
        if ns.Auto.Available(code) then
            local b = IconButton(content)
            b.code = code
            b:SetPoint("TOPLEFT", content, "TOPLEFT", x + (BUILTIN_STEP - ICON) / 2, y)
            -- 名稱寫在圖示底下（藥水、藥劑、精煉藥劑的圖很像，只有圖要一顆一顆滑過去才知道）
            local name = content:CreateFontString(nil, "OVERLAY")
            name:SetFontObject(W.fontSmall)
            name:SetPoint("TOP", b, "BOTTOM", 0, -3)
            name:SetWidth(BUILTIN_STEP - 2)
            name:SetWordWrap(false)
            name:SetJustifyH("CENTER")
            name:SetText(ns.Auto.Name(code))
            x = x + BUILTIN_STEP
            builtin[#builtin + 1] = b
        end
    end
    y = y - ICON - 22
    local _
    _, y = Text(y, L["Each icon is a flyout that fills itself: drag it to an action bar (or click it, then click a button). It lists what's in your bags, best first, and updates as you loot and use things. Chat command: /mfly food, drink, potions, elixirs, flasks, scrolls, bandages, portals, teleports."])
    _, y = Text(y, L["It needs one general macro slot for its button. When you have none of the items, the button shows a greyed-out icon."])

    y = y - 6
    title = W.CreateGroupLabel(content, L["Make your own"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 26
    local boxes = {}
    for _, part in ipairs(ns.Auto.PARTS()) do
        local cb = W.CreateCheckButton(content, ns.Auto.PartName(part), function(on)
            for i = #picked, 1, -1 do if picked[i] == part then table.remove(picked, i) end end
            if on then picked[#picked + 1] = part end
            Refresh()
        end)
        cb.part = part
        boxes[#boxes + 1] = cb
        partBoxes[#partBoxes + 1] = cb
    end
    -- 一排放不下就換排（歐語名稱長）
    local col, rowY, colW = 0, y, 150
    local perRow = math.max(1, math.floor((Options.FORM_W - 40) / colW))
    for i, cb in ipairs(boxes) do
        cb:SetPoint("TOPLEFT", content, "TOPLEFT", 16 + col * colW, rowY)
        if cb.SetLabelMaxWidth then cb:SetLabelMaxWidth(colW - 30) end
        col = col + 1
        if col >= perRow and i < #boxes then col = 0; rowY = rowY - 26 end
    end
    y = rowY - 30
    orderY = y
    orderText = Text(y, "", W.fontNormal)
    createBtn = W.CreateButton(content, L["Create"], "primary", 120, 24)
    W.FitButton(createBtn, 120, 24)
    createBtn:SetScript("OnClick", function()
        local code, err = ns.Auto.CreateMix(picked)
        if err == "exists" then ns.Print(L["You already have a custom flyout with exactly these kinds."]) end
        if code and err ~= "exists" then wipe(picked) end
        Refresh()
    end)
    mixNote = Text(y, "")
    Options.Refreshers({ Refresh })
end

ns.RegisterCallback("ShowOptionsTab", "autoTab", function(id)
    if id ~= "auto" then if tab then tab:Hide() end return end
    Init()
    tab:Show()
    Refresh()
end)
