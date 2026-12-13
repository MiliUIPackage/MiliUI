------------------------------------------------------------
-- 不顯示的飾品：名單視窗（條頁「圖示」節那顆按鈕開的彈窗，Options/Specs.lua 的 HiddenItems.ButtonRow）
--
-- 名單在 profile.hiddenItems（Core/DB_Custom.lua 的 DB.IsItemHidden／SetItemHidden／HiddenItemList）：裝備欄的冷卻格與
-- 飾品欄增益現在裝的東西在名單上就不顯示（Core/Catalog.lua 的 SlotListed）。平常從單一格的小窗勾「不顯示這件」就好
-- （Options/SpellPopover_Tabs.lua 的 Pop.BuildTrinketRow）；這裡是整份名單：移除、補物品 ID、把現在裝著的飾品加進去
-- （不必先把那一件裝回去才取消得掉）。
--
-- 一列一件：圖示＋名字＋物品 ID＋移除。版面照 Options/HealthThresholds.lua（獨立彈窗的理由同那支：筆數可增減）。
-- 物品名字還沒到（C_Item.GetItemNameByID 回 nil）先寫「物品 <ID>」並要一次資料，GET_ITEM_INFO_RECEIVED 到了重畫
-- （只在彈窗開著時聽）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W

ns.HiddenItems = {}
local HI = ns.HiddenItems

local POPUP_W, POPUP_H = 420, 400
local LIST_W, LIST_H   = 388, 200
local ROW_H            = 26
local TRINKET_SLOTS    = { 13, 14 }

local popup, list, idBox, emptyText, onChanged
local equipBtns = {}

local function Plain(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- 物品名字（明文）；還沒載入 ⇒ 「物品 <ID>」，順手要一次資料
function HI.NameOf(itemID)
    local I = C_Item
    local name
    if I and I.GetItemNameByID then
        local ok, n = pcall(I.GetItemNameByID, itemID)
        name = ok and Plain(n) or nil
    end
    if type(name) == "string" and name ~= "" then return name end
    if I and I.RequestLoadItemDataByID then pcall(I.RequestLoadItemDataByID, itemID) end
    return L["Item %d"]:format(itemID)
end

local function IconOf(itemID)
    local I = C_Item
    if not (I and I.GetItemIconByID) then return nil end
    local ok, tex = pcall(I.GetItemIconByID, itemID)
    return ok and Plain(tex) or nil
end

-- 這個數字是不是真的物品（讀不到 API 就放行）
local function ValidItem(itemID)
    local I = C_Item
    if not (I and I.GetItemInfoInstant) then return true end
    local ok, id = pcall(I.GetItemInfoInstant, itemID)
    return ok and Plain(id) ~= nil
end

function HI.Count()
    return #ns.DB.HiddenItemList()
end

local Refresh   -- 前向宣告

local function Apply()
    ns.Options.ApplyEngine("membership")
    -- 單一格的小窗開著時，它那一列的勾選跟著名單走
    local Pop = ns.SpellPopover
    if Pop and Pop.cur and Pop.Refresh then Pop.Refresh() end
    if onChanged then onChanged() end
end

local function SetHidden(itemID, on)
    if ns.DB.SetItemHidden(itemID, on) then Apply() end
    Refresh()
end

------------------------------------------------------------
-- 一列：圖示 ＋ 名字 ＋ 物品 ID ＋ 移除
-- ⚠ 列會回收再用：handler 讀 row.itemID（更新時才填），不把物品抓進 closure
------------------------------------------------------------
local function BuildRow(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 8, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.del = W.CreateButton(row, "X", "red", 20, 18)
    row.del:SetPoint("RIGHT", -8, 0)
    row.del:SetScript("OnClick", function()
        if row.itemID then SetHidden(row.itemID, false) end
    end)

    row.id = row:CreateFontString(nil, "OVERLAY")
    row.id:SetFontObject(W.fontSmall)
    row.id:SetTextColor(0.6, 0.6, 0.6)
    row.id:SetPoint("RIGHT", row.del, "LEFT", -10, 0)

    row.name = row:CreateFontString(nil, "OVERLAY")
    row.name:SetFontObject(W.fontNormal)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.id, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    -- 滑過看物品提示（確認是不是要的那一件）
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function UpdateRow(row, itemID)
    row.itemID = itemID
    row.icon:SetTexture(IconOf(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.name:SetText(HI.NameOf(itemID))
    row.id:SetText(tostring(itemID))
end

Refresh = function()
    if not (popup and popup:IsShown()) then return end
    local items = ns.DB.HiddenItemList()
    list:Update(items, UpdateRow)
    emptyText:SetShown(#items == 0)
    -- 現在裝著的飾品：一格一顆鈕（寫物品名）；空格、已經在名單上的停用
    for i, slot in ipairs(TRINKET_SLOTS) do
        local btn = equipBtns[i]
        local itemID = ns.Catalog.SlotItemID(slot)
        btn.itemID = itemID
        btn:SetText(itemID and HI.NameOf(itemID) or L["Nothing equipped in this slot"])
        btn:SetEnabled(itemID ~= nil and not ns.DB.IsItemHidden(itemID))
    end
end

local function AddFromBox()
    local itemID = tonumber(idBox:GetText() or "")
    if not itemID or itemID <= 0 or itemID ~= math.floor(itemID) or not ValidItem(itemID) then
        idBox:SetBackdropBorderColor(1, 0.3, 0.3, 1)            -- 不是物品：框變紅，內容留著讓玩家改
        return
    end
    idBox:SetText("")
    idBox:ClearFocus()
    SetHidden(itemID, true)
end

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local function CreatePopup()
    if popup then return end
    local parent = ns.Options and ns.Options.panel
    if not parent then return end

    popup = W.CreateFrame(nil, parent, POPUP_W, POPUP_H)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(410)
    popup:SetBackdropBorderColor(W.Accent(1))
    popup:SetPoint("CENTER")
    popup:Hide()

    local mask = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    mask:SetAllPoints(parent)
    mask:SetFrameStrata("FULLSCREEN_DIALOG")
    mask:SetFrameLevel(400)
    mask:EnableMouse(true)
    mask:SetBackdrop({ bgFile = "Interface\\BUTTONS\\WHITE8X8" })
    mask:SetBackdropColor(0.15, 0.15, 0.15, 0.7)
    mask:Hide()
    -- W.CreateFrame 掛的 1px 外框重算被這個 SetScript 蓋掉，自己補叫
    popup:SetScript("OnShow", function(self)
        W.RefreshEdge(self)
        mask:Show()
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    end)
    popup:SetScript("OnHide", function(self)
        mask:Hide()
        self:UnregisterAllEvents()
    end)
    popup:SetScript("OnEvent", function() Refresh() end)

    popup.title = popup:CreateFontString(nil, "OVERLAY")
    popup.title:SetFontObject(W.fontTitle)
    popup.title:SetPoint("TOP", 0, -12)
    popup.title:SetText(L["Hidden trinkets"])

    local hint = popup:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(W.fontSmall)
    hint:SetPoint("TOPLEFT", 16, -34)
    hint:SetPoint("RIGHT", popup, "RIGHT", -16, 0)
    hint:SetJustifyH("LEFT")
    hint:SetSpacing(2)
    hint:SetText(L["Equipment slot icons don't show while one of these items is equipped. The list is shared by every character on this profile."])

    list = W.CreateRowList(popup, LIST_W, LIST_H, ROW_H, BuildRow)
    list:SetPoint("TOPLEFT", 16, -72)

    emptyText = popup:CreateFontString(nil, "OVERLAY")
    emptyText:SetFontObject(W.fontSmall)
    emptyText:SetTextColor(0.6, 0.6, 0.6)
    emptyText:SetPoint("TOP", list, "TOP", 0, -16)
    emptyText:SetText(L["No items yet."])

    -- 現在裝著的飾品（兩格各一顆鈕，點了加進名單）
    local eqLabel = popup:CreateFontString(nil, "OVERLAY")
    eqLabel:SetFontObject(W.fontNormal)
    eqLabel:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -12)
    eqLabel:SetText(L["Add an equipped trinket"])
    local half = (LIST_W - 8) / 2
    for i in ipairs(TRINKET_SLOTS) do
        local btn = W.CreateButton(popup, "", "normal", half, 22)
        btn:SetPoint("TOPLEFT", eqLabel, "BOTTOMLEFT", (i - 1) * (half + 8), -6)
        btn:SetScript("OnClick", function(self)
            if self.itemID then SetHidden(self.itemID, true) end
        end)
        equipBtns[i] = btn
    end

    -- 物品 ID
    local idLabel = popup:CreateFontString(nil, "OVERLAY")
    idLabel:SetFontObject(W.fontNormal)
    idLabel:SetPoint("BOTTOMLEFT", 16, 16)
    idLabel:SetText(L["Item ID"])
    idBox = W.CreateEditBox(popup, 90, 22)
    idBox:SetNumeric(true)
    idBox:SetMaxLetters(8)
    idBox:SetPoint("LEFT", idLabel, "RIGHT", 8, 0)
    idBox:SetScript("OnEnterPressed", AddFromBox)
    local add = W.CreateButton(popup, L["Add"], "normal", 60, 22)
    W.FitButton(add, 60, 22)
    add:SetPoint("LEFT", idBox, "RIGHT", 6, 0)
    add:SetScript("OnClick", AddFromBox)

    local close = W.CreateButton(popup, L["Okay"], "primary", 100, 22)
    close:SetPoint("BOTTOMRIGHT", -16, 12)
    close:SetScript("OnClick", function() popup:Hide() end)
end

-- changedCallback：名單增刪時叫（條頁那顆按鈕的筆數跟著換）
function HI.Open(changedCallback)
    onChanged = changedCallback
    CreatePopup()
    if not popup then return end
    popup:Show()
    Refresh()
end

function HI.Close()
    if popup then popup:Hide() end
end

-- 條頁「圖示」節那一列：按鈕寫著目前筆數，點開是名單
function HI.ButtonRow(section)
    return { type = "custom", label = "", h = 30, noReset = true, section = section, build = function(parent, x, y)
        local btn = W.CreateButton(parent, L["Hidden trinkets"], "normal", 160, 22)
        btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
        local function UpdateText()
            btn:SetText(("%s  (%d)"):format(L["Hidden trinkets"], HI.Count()))
            W.FitButton(btn, 160, 22)
        end
        btn:SetScript("OnClick", function() HI.Open(UpdateText) end)
        UpdateText()
        return 30, UpdateText
    end }
end
