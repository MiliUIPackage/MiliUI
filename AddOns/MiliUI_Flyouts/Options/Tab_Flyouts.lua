------------------------------------------------------------
-- 「你的彈出列」分頁（決策 J-13）：左欄角色、右欄那個角色的彈出列
--
-- 左欄：第一列固定是「這個角色」，其下是存檔裡有彈出列的其他角色（名字帶職業色、附數量），點選切換。
-- 右欄：一列一個彈出列——圖示、名稱、顆數、狀態（「獨立」或鏈結記號＋「與 X、Y 同步」；人多截斷，完整名單在提示），
--   「這個角色」另外標出掛在列上／不在快捷列上／沒在用（沒在用的在下面、最近從列上拿掉的排在那群最上面）。
--   每列：拖曳或「放到列上」（把主動作拿到游標上，放到按鈕後接上）、同步切換、複製一份、刪除。
--   這個角色用不了主動作時整列反灰、提示說原因；戰鬥中操作反灰（開著不報錯）。
-- 底下：「技能放回快捷列時自動接回」（設定檔的 autoBack，原本在一般頁的最近移除那一節）。
-- 資料與操作全在 Modules/Library.lua；這裡只畫。資料變動（LibraryChanged、Laid）時頁面開著就重畫。
-- 列池在第一次建頁時預建（脫戰才多建；戰鬥中超過的先不畫，脫戰重畫）
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options
local Library = ns.Library

local tab, charList, flyList, autoBack, emptyText
local sel                 -- 左欄選中的角色鍵（nil＝這個角色）
local CHAR_W, CHAR_ROW = 168, 26
local FLY_ROW = 48
local POOL = 24           -- 預建的列數
local LINK = "|TInterface\\Buttons\\UI-RefreshButton:12:12|t "

local Refresh

local function Tip(self)
    local r = self.data
    if not r then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    ns.TipText(GameTooltip, r.label, 1, 1, 1)
    if r.synced then
        GameTooltip:AddLine(LINK .. L["Synced with %s"]:format((Library.NameList(r.others, 99))), 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine(L["Separate"], 0.8, 0.8, 0.8)
    end
    if r.canPlace then
        GameTooltip:AddLine(L["Drag it to an action bar, or click Put on bars."], 0.6, 0.6, 0.6, true)
    elseif r.placeWhy then
        GameTooltip:AddLine(r.placeWhy, 1, 0.35, 0.35, true)
    end
    GameTooltip:Show()
end
local function Untip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end

------------------------------------------------------------
-- 右欄的一列
------------------------------------------------------------
local function Button(row, text, w, kind)
    local b = W.CreateButton(row, text, kind or "normal", w, 20)
    W.FitButton(b, w, 20)
    b:HookScript("OnEnter", function(self)
        if not self.tipText then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        ns.TipText(GameTooltip, self.tipText, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", Untip)
    return b
end

local function BuildFlyRow(row)
    -- 圖示＋名稱是拖曳區（也收提示）
    local grab = CreateFrame("Button", nil, row)
    grab:SetPoint("TOPLEFT", 2, -2)
    grab:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -214, 2)
    grab:RegisterForDrag("LeftButton")
    grab:SetScript("OnDragStart", function(self) if self.data and self.data.canPlace then Library.Place(self.data.fly) end end)
    grab:SetScript("OnEnter", Tip)
    grab:SetScript("OnLeave", Untip)
    local hl = grab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    row.grab = grab
    row.iconBox = CreateFrame("Frame", nil, grab, "BackdropTemplate")
    row.iconBox:SetSize(36, 36)
    row.iconBox:SetPoint("LEFT", 2, 0)
    W.Stylize(row.iconBox, { 0, 0, 0, 1 })
    -- 圖示貼在 1px 邊框內：內縮在顯示時換算（UpdateFlyRow；1px 規則：縮放／解析度變了要跟著重算，決策 K-11）
    row.icon = ns.P.NoSnap(row.iconBox:CreateTexture(nil, "ARTWORK"))
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = grab:CreateFontString(nil, "OVERLAY")
    row.name:SetFontObject(W.fontNormal)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetPoint("TOPLEFT", row.iconBox, "TOPRIGHT", 8, -2)
    row.name:SetPoint("RIGHT", grab, "RIGHT", -4, 0)
    row.status = grab:CreateFontString(nil, "OVERLAY")
    row.status:SetFontObject(W.fontSmall)
    row.status:SetJustifyH("LEFT")
    row.status:SetWordWrap(false)
    row.status:SetPoint("BOTTOMLEFT", row.iconBox, "BOTTOMRIGHT", 8, 2)
    row.status:SetPoint("RIGHT", grab, "RIGHT", -4, 0)
    -- 右邊兩排按鈕：放到列上／同步切換；複製一份／刪除
    row.place = Button(row, L["Put on bars"], 100, "primary")
    row.place:SetPoint("TOPRIGHT", row, "TOPRIGHT", -108, -3)
    row.sync = Button(row, L["Make separate"], 100)
    row.sync:SetPoint("TOPRIGHT", row, "TOPRIGHT", -2, -3)
    row.copy = Button(row, L["Copy"], 100)
    row.copy:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -108, 3)
    row.del = Button(row, L["Delete"], 100)
    row.del:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 3)
end

local STATE = { on = "On your bars", off = "Not on your bars", idle = "Not in use" }

local function StatusText(r)
    local sync
    if r.synced then
        local names = Library.NameList(r.others, 2)
        sync = LINK .. L["Synced with %s"]:format(names)
    elseif r.canSync then
        -- 獨立而且有來源：按鈕只寫「同步」，跟誰同步寫在這裡（決策 K-6）
        sync = "|cff999999" .. L["Separate (copied from %s)"]:format((Library.NameList(r.srcUsers or {}, 2))) .. "|r"
    else
        sync = "|cff999999" .. L["Separate"] .. "|r"
    end
    if r.onCursor then return "|cffffd200" .. L["On your cursor"] .. "|r  ·  " .. sync end
    if r.state == "other" then return sync end
    local st = L[STATE[r.state]]
    if r.state == "on" then st = "|cffffffff" .. st .. "|r" else st = "|cff999999" .. st .. "|r" end
    return st .. "  ·  " .. sync
end

local function DeleteFly(fly)
    local text, note, warn = Library.DeleteText(fly)
    ns.Confirm.Show({ text = text, note = note, warn = warn, accept = L["Delete"], danger = true,
        onAccept = function() Library.Delete(fly) end })
end

local function UpdateFlyRow(row, r)
    local peace = not InCombatLockdown()
    local px = ns.P.Pixel(1, row.iconBox)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", px, -px)
    row.icon:SetPoint("BOTTOMRIGHT", -px, px)
    row.grab.data = r
    row.icon:SetTexture(r.icon or ns.Media.QUESTION)
    row.icon:SetDesaturated(not r.canUse)
    row.icon:SetAlpha(r.canUse and 1 or 0.5)
    row.name:SetText(L["%s (%d icons)"]:format(r.label, r.count))
    row.name:SetTextColor(r.canUse and 1 or 0.55, r.canUse and 1 or 0.55, r.canUse and 1 or 0.55)
    row.status:SetText(StatusText(r))
    row.place:SetEnabled(r.canPlace and true or false)
    row.place.tipText = not r.canPlace and r.placeWhy or nil
    row.place:SetScript("OnClick", function() Library.Place(r.fly) end)
    -- 同步切換：同步中＝改成獨立；獨立而且有來源＝跟來源同步；獨立沒有來源＝不給
    -- 按鈕字固定（「改成獨立」／「同步」），寬度每次重設：列被回收時不會留著上一筆撐寬的寬度蓋到「放到快捷列」（決策 K-6）
    if r.canDetach then
        row.sync:SetText(L["Make separate"])
        row.sync.tipText = L["This character gets its own copy. The others keep theirs."]
        row.sync:SetScript("OnClick", function() Library.Detach(r.fly) end)
        row.sync:Show()
    elseif r.canSync then
        row.sync:SetText(L["Sync"])
        row.sync.tipText = L["Use the same flyout as %s again: changes on one character show up on the other."]:format((Library.NameList(r.srcUsers or {}, 99)))
        row.sync:SetScript("OnClick", function() Library.AskSync(r.fly) end)
        row.sync:Show()
    else
        row.sync:Hide()
    end
    row.sync:SetWidth(100)
    if row.sync:IsShown() then W.FitButton(row.sync, 100, 20) end
    row.sync:SetEnabled(peace)
    row.copy.tipText = L["Make a separate copy in your list. It isn't put on your bars."]
    row.copy:SetEnabled(peace and r.canEdit)
    row.copy:SetScript("OnClick", function() Library.Copy(r.fly) end)
    row.del:SetEnabled(peace and r.canEdit)
    row.del:SetScript("OnClick", function() DeleteFly(r.fly) end)
end

------------------------------------------------------------
-- 左欄的一列
------------------------------------------------------------
local function BuildCharRow(row)
    local b = CreateFrame("Button", nil, row)
    b:SetAllPoints()
    row.sel = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(W.Accent(0.25))
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    row.text = b:CreateFontString(nil, "OVERLAY")
    row.text:SetFontObject(W.fontNormal)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.text:SetPoint("LEFT", 6, 0)
    row.text:SetPoint("RIGHT", -30, 0)
    row.count = b:CreateFontString(nil, "OVERLAY")
    row.count:SetFontObject(W.fontSmall)
    row.count:SetTextColor(0.6, 0.6, 0.6)
    row.count:SetPoint("RIGHT", -6, 0)
    row.btn = b
end

local function UpdateCharRow(row, c)
    row.text:SetText(c.me and L["This character"] or c.name)
    row.count:SetText(tostring(c.count))
    local on = (sel == nil and c.me) or sel == c.key
    row.sel:SetShown(on)
    row.btn:SetScript("OnClick", function()
        sel = (not c.me) and c.key or nil
        Refresh()
    end)
end

------------------------------------------------------------
function Refresh()
    if not (tab and tab:IsShown()) or not ns.store then return end
    local chars = Library.Chars()
    -- 選中的角色已經沒有彈出列了（被刪光）：回到這個角色
    if sel then
        local found = false
        for _, c in ipairs(chars) do if c.key == sel then found = true end end
        if not found then sel = nil end
    end
    charList:Update(chars, UpdateCharRow)
    local rows = Library.Rows(sel)
    -- 戰鬥中不多建列（列池脫戰預建；超過的脫戰重畫時補上）
    if InCombatLockdown() and #rows > #flyList.rows then
        local cut = {}
        for i = 1, #flyList.rows do cut[i] = rows[i] end
        rows = cut
    end
    flyList:Update(rows, UpdateFlyRow)
    emptyText:SetShown(#rows == 0)
    emptyText:SetText(sel and L["That character has no flyouts."] or L["No flyouts yet. Drag a spell or item onto the + beside an action button to make one."])
    autoBack:SetChecked(not (ns.profile and ns.profile.autoBack == false))
end

local function Init()
    if tab then return end
    tab = Options.NewTabFrame()
    local title = W.CreateSectionTitle(tab, L["Your flyouts"], Options.PANEL_W - 32)
    title:SetPoint("TOPLEFT", 16, -14)
    local note = tab:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetTextColor(0.7, 0.7, 0.7)
    note:SetJustifyH("LEFT")
    note:SetPoint("TOPLEFT", 16, -42)
    note:SetWidth(Options.PANEL_W - 40)
    note:SetText(L["Every flyout on your account. Drag one to an action bar to use it on this character. Taking another character's asks whether to keep a separate copy or sync with theirs."])
    local top = -42 - math.max(note:GetStringHeight(), 12) - 10
    local bottom = 58
    local h = 500 + top - bottom
    charList = W.CreateRowList(tab, CHAR_W, h, CHAR_ROW, BuildCharRow)
    charList:SetPoint("TOPLEFT", 16, top)
    local flyW = Options.PANEL_W - 16 - CHAR_W - 12 - 16
    flyList = W.CreateRowList(tab, flyW, h, FLY_ROW, BuildFlyRow)
    flyList:SetPoint("TOPLEFT", 16 + CHAR_W + 12, top)
    emptyText = tab:CreateFontString(nil, "OVERLAY")
    emptyText:SetFontObject(W.fontNormal)
    emptyText:SetTextColor(0.6, 0.6, 0.6)
    emptyText:SetPoint("TOPLEFT", flyList, "TOPLEFT", 8, -12)
    emptyText:SetWidth(flyW - 40)
    emptyText:SetJustifyH("LEFT")
    -- 列池預建（戰鬥中第一次打開就先只建這些）
    local dummy = {}
    for i = 1, POOL do dummy[i] = i end
    flyList:Update(dummy)
    flyList:Update({})
    autoBack = W.CreateCheckButton(tab, L["Bring it back when its spell returns"], function(on)
        if not ns.profile then return end
        ns.profile.autoBack = on and true or false
        if ns.Trash then ns.Trash.Invalidate() end
    end)
    autoBack:SetPoint("BOTTOMLEFT", 16, 34)
    local abNote = tab:CreateFontString(nil, "OVERLAY")
    abNote:SetFontObject(W.fontSmall)
    abNote:SetTextColor(0.6, 0.6, 0.6)
    abNote:SetJustifyH("LEFT")
    abNote:SetPoint("TOPLEFT", autoBack, "BOTTOMLEFT", 0, -4)
    abNote:SetWidth(Options.PANEL_W - 40)
    abNote:SetText(L["Put the spell back on a bar within 10 minutes and its flyout comes back by itself, once."])
    Options.Refreshers({ Refresh })
end

ns.RegisterCallback("ShowOptionsTab", "flyoutsTab", function(id)
    if id ~= "flyouts" then if tab then tab:Hide() end return end
    Init()
    tab:Show()
    Refresh()
end)
local function Soon() if tab and tab:IsShown() then Refresh() end end
ns.RegisterCallback("LibraryChanged", "flyoutsTab", Soon)
ns.RegisterCallback("OptionsLaid", "flyoutsTab", Soon)
