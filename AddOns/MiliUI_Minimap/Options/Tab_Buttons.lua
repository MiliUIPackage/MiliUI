------------------------------------------------------------
-- 「插件按鈕」分頁
--
--   收納插件按鈕（總開關）＋說明
--   整理插件按鈕
--     ┌─方位圖─┐   固定顯示 3                    點一下收回袋子
--     │   上   │   [Auctionator] [Baganator] [Postal]
--     │左 ▢ 右│   收在收納袋 9                  點一下改成固定顯示
--     │   下   │   [BigWigs] [BugSack] [Details] …
--     └────────┘   說明（收納袋開著時可以拖）  [恢復字母順序]
--   收納袋外觀（表單引擎）
--
-- 2026-12-14 從「一張勾選清單＋常駐排位置下拉」改成這樣（使用者：勾選不直覺）：
--   * 兩區取代勾選欄：按鈕在哪一區＝它現在在哪，點一下換區。玩家不用把「打勾」
--     翻譯成「會出現在地圖旁」。
--   * 方位用點的：地圖四邊哪一邊亮著，固定的按鈕就排在那裡。以前那句
--     「釘選按鈕到社交列下方」要玩家先知道社交列是什麼，還得把字面上的方位對到畫面上。
--   * 晶片的順序就是實際的順序（玩家在收納袋裡拖出來的），兩邊看到的一樣。
--   * 主要的入口其實是收納袋本身（拖曳，見 Map/Buttons.lua）；這頁是「一次看全部」
--     的地方 —— 插件自己藏起來的釘選按鈕只在這裡找得到。
--
-- 版面：整頁一條捲軸（MakeFormTab）。中間的方位圖與兩區是自己畫的，上下的設定走表單引擎；
-- 兩區的高度隨按鈕數量變，所以底下那塊錨在兩區下面、跟著走。
-- 以前兩層捲軸（清單自己捲）的理由不在了：晶片是換排排版，不會長成二三十列。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W
local P = ns.P

local FORM_W = ns.Options.FORM_W

local tab, scroll, top, section, bottom
local topH, bottomH = 0, 0
local refreshers = {}
local diagram, caption, shelves, helpText, resetBtn
local Refresh             -- 前置宣告：晶片的 OnClick 要叫

-- 版面數字
local X0      = 10          -- 跟表單引擎的小節標題同一條左緣（它的 x0 4 ＋ 6）
local HEAD_Y  = -34         -- 小節標題底下（表單引擎的 HEADER_GAP 10 ＋ HEADER_H 24）
local Z, G, M, BAR = 20, 4, 80, 6     -- 方位圖：四邊的厚度、間隙、地圖邊長、社交列厚度
local DIA_W   = Z + G + M + G + Z
local LEFT_W  = 150
local SHELF_X = X0 + LEFT_W + 18
local SHELF_W = FORM_W - SHELF_X - 6
local CHIP_H, CHIP_GAP, BOX_PAD = 22, 4, 6
local MINI    = 14          -- 方位圖上固定按鈕的縮圖邊長
local SIDES   = { "top", "bottom", "left", "right" }

local function RefreshAll()
    for _, fn in ipairs(refreshers) do fn() end
end

local TOP_CONTROLS = {
    { type = "toggle", key = "buttonBag", label = L["Collect addon buttons"] },
    { type = "text",   label = L["Third-party minimap buttons are moved into a bag that opens from the grid slot in the social bar. Turning this off only hides the bag — buttons already collected stay collected until you /reload."] },
}

local BOTTOM_CONTROLS = {
    { type = "header", label = L["Bag appearance"] },
    { type = "slider", key = "btnSize",    label = L["Button size"], min = 16, max = 40, step = 1 },
    { type = "slider", key = "btnGap",     label = L["Spacing"], min = 0, max = 10, step = 1 },
    { type = "slider", key = "btnColumns", label = L["Columns in the bag"], min = 2, max = 12, step = 1 },
    { type = "toggle", key = "btnAccentIcon", label = L["Bag icon uses your class colour"] },
}

------------------------------------------------------------
-- 方位圖：一塊小地圖、底下一條社交列，四邊各一塊可以點的區域
--
-- 選中的那一邊職業色、裡面畫固定按鈕的縮圖（照實際順序，最多五顆）；
-- 其他三邊暗灰框，滑過亮一階。狀態只換明暗（miliui-color-states）。
------------------------------------------------------------
local function PaintZone(z)
    local r, g, b = W.Accent()
    if z.selected then
        z:SetBackdropColor(r, g, b, 0.25)
        z:SetBackdropBorderColor(r, g, b, 1)
    elseif z:IsMouseOver() then
        z:SetBackdropColor(1, 1, 1, 0.12)
        z:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    else
        z:SetBackdropColor(1, 1, 1, 0.03)
        z:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    end
end

local function BuildDiagram(parent)
    local d = CreateFrame("Frame", nil, parent)
    d:SetSize(DIA_W, 1)

    d.map = CreateFrame("Frame", nil, d, "BackdropTemplate")
    d.map:SetSize(M, M)
    d.map:SetPoint("TOPLEFT", d, "TOPLEFT", Z + G, -(Z + G))
    W.Stylize(d.map, { 0.16, 0.22, 0.18, 1 }, { W.Accent() })

    d.bar = CreateFrame("Frame", nil, d, "BackdropTemplate")
    d.bar:SetSize(M, BAR)
    d.bar:SetPoint("TOPLEFT", d.map, "BOTTOMLEFT", 0, -2)
    W.Stylize(d.bar, { 0, 0, 0, 1 }, { W.Accent() })

    d.zones = {}
    for _, side in ipairs(SIDES) do
        local z = CreateFrame("Button", nil, d, "BackdropTemplate")
        z.side = side
        W.Stylize(z, { 1, 1, 1, 0.03 }, { 0.3, 0.3, 0.3, 1 })
        z:SetScript("OnClick", function(self)
            local db = ns.DB.Get()
            if db.pinSide == self.side then return end
            db.pinSide = self.side
            ns.Fire("ConfigChanged")
        end)
        z:SetScript("OnEnter", PaintZone)
        z:SetScript("OnLeave", PaintZone)
        d.zones[side] = z
    end
    d.zones.top:SetSize(M, Z)
    d.zones.top:SetPoint("BOTTOMLEFT", d.map, "TOPLEFT", 0, G)
    d.zones.left:SetSize(Z, M)
    d.zones.left:SetPoint("TOPRIGHT", d.map, "TOPLEFT", -G, 0)
    d.zones.right:SetSize(Z, M)
    d.zones.right:SetPoint("TOPLEFT", d.map, "TOPRIGHT", G, 0)
    d.zones.bottom:SetSize(M, Z)        -- 錨點看有沒有社交列，RefreshDiagram 裡定

    -- 縮圖要畫在四邊那幾塊的底色**上面**：貼圖畫在自己的框那一層，掛在 d 上會被
    -- 子框（四邊）蓋住，所以另外一層蓋在最上面、不吃滑鼠
    d.top = CreateFrame("Frame", nil, d)
    d.top:SetAllPoints(d)
    d.top:SetFrameLevel(d:GetFrameLevel() + 5)
    d.minis = {}
    for i = 1, 5 do
        local m = d.top:CreateTexture(nil, "OVERLAY")
        m:SetSize(MINI, MINI)
        m:Hide()
        d.minis[i] = m
    end
    return d
end

local function RefreshDiagram(pinList)
    local d = diagram
    local db = ns.DB.Get()
    local side = db.pinSide
    if not d.zones[side] then side = "bottom" end

    local r, g, b = W.Accent()
    d.map:SetBackdropBorderColor(r, g, b, 1)
    d.bar:SetBackdropBorderColor(r, g, b, 1)
    -- 常駐排在下方時接在社交列底下（跟實際版面一樣，見 Map/Buttons.lua 的 Layout）
    local hasBar = db.infoBar and true or false
    d.bar:SetShown(hasBar)
    local zb = d.zones.bottom
    zb:ClearAllPoints()
    zb:SetPoint("TOPLEFT", hasBar and d.bar or d.map, "BOTTOMLEFT", 0, -G)
    d:SetHeight(Z + G + M + (hasBar and (2 + BAR) or 0) + G + Z)

    for _, s in ipairs(SIDES) do
        local z = d.zones[s]
        z.selected = (s == side)
        PaintZone(z)
    end

    local z = d.zones[side]
    local horizontal = (side == "top" or side == "bottom")
    local n = math.min(#pinList, #d.minis)
    local span = n * MINI + math.max(0, n - 1) * 2
    for i, m in ipairs(d.minis) do
        if i <= n and ns.Buttons.CopyIcon(m, pinList[i]) then
            local off = -span / 2 + (i - 1) * (MINI + 2) + MINI / 2
            m:ClearAllPoints()
            if horizontal then
                m:SetPoint("CENTER", z, "CENTER", off, 0)
            else
                m:SetPoint("CENTER", z, "CENTER", 0, -off)
            end
            m:Show()
        else
            m:Hide()
        end
    end
end

------------------------------------------------------------
-- 兩區：一區一個框，裡面是一排排的晶片（圖示＋名字），點一下換到另一區
--
-- 固定顯示那區的晶片用 primary（職業色）、收納袋那區用 normal：開關型的按鈕
-- 開＝primary（project-miliui-button-variants），一眼看得出哪一區是「開著」的。
------------------------------------------------------------
local function NewChip(shelf)
    local b = W.CreateButton(shelf.inner, "", shelf.pinned and "primary" or "normal", 60, CHIP_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", b, "LEFT", 3, 0)
    local fs = b:GetFontString()
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", b, "LEFT", 3 + 16 + 5, 0)
    -- ⚠ 只讀 self.btnName，不要把按鈕抓進 closure：晶片是回收再利用的
    b:SetScript("OnClick", function(self)
        if not self.btnName then return end
        ns.Buttons.SetPinned(self.btnName, not ns.Buttons.GetPinned(self.btnName))
        ns.Safe(Refresh)
    end)
    return b
end

local function BuildShelf(parent, pinned, titleKey, hintKey, emptyKey)
    local s = { pinned = pinned, chips = {}, title = L[titleKey] }
    s.head = parent:CreateFontString(nil, "OVERLAY")
    s.head:SetFontObject(W.fontNormal)
    s.hint = parent:CreateFontString(nil, "OVERLAY")
    s.hint:SetFontObject(W.fontSmall)
    s.hint:SetText(L[hintKey])
    s.box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    s.box:SetWidth(SHELF_W)
    W.Stylize(s.box, { 0.06, 0.06, 0.06, 1 }, { 0.2, 0.2, 0.2, 1 })
    s.inner = CreateFrame("Frame", nil, s.box)
    s.inner:SetPoint("TOPLEFT", s.box, "TOPLEFT", BOX_PAD, -BOX_PAD)
    s.inner:SetSize(SHELF_W - BOX_PAD * 2, 1)
    s.empty = s.inner:CreateFontString(nil, "OVERLAY")
    s.empty:SetFontObject(W.fontSmall)
    s.empty:SetPoint("TOPLEFT", s.inner, "TOPLEFT", 2, -4)
    s.empty:SetWidth(SHELF_W - BOX_PAD * 2 - 4)
    s.empty:SetJustifyH("LEFT")
    s.empty:SetText(L[emptyKey])
    return s
end

-- 排一區（標題列＋框），回傳框底的 y
local function PlaceShelf(s, list, y)
    s.head:ClearAllPoints()
    s.head:SetPoint("TOPLEFT", section, "TOPLEFT", SHELF_X, y)
    s.head:SetFormattedText("%s  |c%s%d|r", s.title, ns.Style.AccentHex(), #list)
    s.hint:ClearAllPoints()
    s.hint:SetPoint("TOPRIGHT", section, "TOPLEFT", SHELF_X + SHELF_W, y - 2)
    s.hint:SetShown(#list > 0)

    for i, btn in ipairs(list) do
        local chip = s.chips[i]
        if not chip then
            chip = NewChip(s)
            s.chips[i] = chip
        end
        chip.btnName = btn:GetName()
        chip:SetText(ns.Buttons.Label(btn))
        chip.icon:SetShown(ns.Buttons.CopyIcon(chip.icon, btn))
        chip:SetWidth(math.ceil(chip:GetFontString():GetStringWidth()) + 3 + 16 + 5 + 8)
        chip:Show()
    end
    for i = #list + 1, #s.chips do s.chips[i]:Hide() end

    local rowH = P.Scale(CHIP_H)
    local h
    if #list == 0 then
        s.empty:Show()
        h = math.max(rowH, s.empty:GetStringHeight() + 8)
    else
        s.empty:Hide()
        local _, flowH = W.FlowLayout(s.inner, s.chips, SHELF_W - BOX_PAD * 2, CHIP_GAP, CHIP_GAP, rowH)
        h = flowH
    end
    local boxY = y - 20
    s.box:ClearAllPoints()
    s.box:SetPoint("TOPLEFT", section, "TOPLEFT", SHELF_X, boxY)
    s.box:SetHeight(h + BOX_PAD * 2)
    return boxY - (h + BOX_PAD * 2)
end

------------------------------------------------------------
-- 整塊重畫：兩區的成員、方位圖、說明與按鈕的位置，最後把整頁的捲動高度對一次帳
------------------------------------------------------------
function Refresh()
    if not section then return end
    -- 收納袋那區只列**現在顯示中**的按鈕；固定顯示那區連藏著的都列（藏著也要能收回）。
    -- 有些插件（KeystoneLoot）自己建一顆鈕、又向 LibDBIcon 註冊一顆，發現有 LibDBIcon 就把
    -- 自己那顆藏掉 —— 兩顆標籤一模一樣，全列出來玩家分不出點哪一顆才有用。
    local pinList, bagList = {}, {}
    for _, btn in ipairs(ns.Buttons.List()) do
        if ns.Buttons.GetPinned(btn:GetName()) then
            pinList[#pinList + 1] = btn
        elseif btn:IsShown() then
            bagList[#bagList + 1] = btn
        end
    end

    RefreshDiagram(pinList)

    -- 收納袋那區空著有兩種意思：全部都釘出去了，或根本還沒收到任何按鈕
    -- （需要時才載入的插件要開過一次才會註冊圖示）。後者講成「全部都固定顯示了」會騙人。
    shelves.bag.empty:SetText(#pinList == 0
        and L["No addon buttons found yet. Addons that load on demand only register theirs once you open them."]
        or L["Every button is shown by the map."])

    local y = PlaceShelf(shelves.pin, pinList, HEAD_Y - 2) - 12
    y = PlaceShelf(shelves.bag, bagList, y) - 10
    helpText:ClearAllPoints()
    helpText:SetPoint("TOPLEFT", section, "TOPLEFT", SHELF_X, y)
    y = y - helpText:GetStringHeight() - 8
    resetBtn:ClearAllPoints()
    resetBtn:SetPoint("TOPLEFT", section, "TOPLEFT", SHELF_X, y)
    resetBtn:SetEnabled(ns.Buttons.HasCustomOrder())
    y = y - resetBtn:GetHeight()

    local leftBottom = HEAD_Y - 4 - diagram:GetHeight() - 8 - caption:GetStringHeight()
    local h = -math.min(y, leftBottom) + 6
    section:SetHeight(h)
    scroll:SetContentHeight(topH + h + bottomH + 20)
end

local function BuildSection(parent)
    local head = W.CreateGroupLabel(parent, L["Organize addon buttons"])
    head:SetPoint("TOPLEFT", parent, "TOPLEFT", X0, -16)

    diagram = BuildDiagram(parent)
    diagram:SetPoint("TOPLEFT", parent, "TOPLEFT", X0 + (LEFT_W - DIA_W) / 2, HEAD_Y - 4)

    caption = parent:CreateFontString(nil, "OVERLAY")
    caption:SetFontObject(W.fontSmall)
    caption:SetPoint("TOP", diagram, "BOTTOM", 0, -8)
    caption:SetWidth(LEFT_W)
    caption:SetJustifyH("CENTER")
    caption:SetText(L["Click a side of the map: the buttons you keep shown line up there."])

    shelves = {
        pin = BuildShelf(parent, true,  "Shown by the map", "Click to put it back in the bag",
                         "Nothing is shown yet. Click a button below and it stays by the map."),
        bag = BuildShelf(parent, false, "In the bag",       "Click to keep it shown",
                         "Every button is shown by the map."),
    }

    helpText = parent:CreateFontString(nil, "OVERLAY")
    helpText:SetFontObject(W.fontSmall)
    helpText:SetWidth(SHELF_W)
    helpText:SetJustifyH("LEFT")
    helpText:SetText(L["While the bag is open, drag an icon to reorder it, or drag it onto the strip by the map to keep it shown."])

    resetBtn = W.CreateButton(parent, L["Restore A–Z order"], "normal", 120, 22)
    W.FitButton(resetBtn, 120, 22)
    resetBtn:SetScript("OnClick", function() ns.Buttons.ResetOrder() end)
end

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["Addon buttons"])
    local ctx = ns.Options.MakeCtx()
    local root = scroll.child

    local r1, r2
    top = CreateFrame("Frame", nil, root)
    top:SetPoint("TOPLEFT", root, "TOPLEFT")
    topH, r1 = ns.Controls.Build(top, TOP_CONTROLS, ctx, 4, -4, FORM_W)
    topH = topH + 4                 -- Build 回的高度不含起點的那 4
    top:SetSize(FORM_W, topH)

    section = CreateFrame("Frame", nil, root)
    section:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    section:SetSize(FORM_W, 1)
    BuildSection(section)

    bottom = CreateFrame("Frame", nil, root)
    bottom:SetPoint("TOPLEFT", section, "BOTTOMLEFT")
    bottomH, r2 = ns.Controls.Build(bottom, BOTTOM_CONTROLS, ctx, 4, 0, FORM_W)
    bottom:SetSize(FORM_W, bottomH)

    for _, fn in ipairs(r1) do refreshers[#refreshers + 1] = fn end
    for _, fn in ipairs(r2) do refreshers[#refreshers + 1] = fn end
end

ns.RegisterCallback("ShowOptionsTab", "buttonsTab", function(id)
    if id ~= "buttons" then
        if tab then tab:Hide() end
        return
    end
    Init()
    RefreshAll()
    ns.Safe(Refresh)
    tab:Show()
end)

-- 分頁開著的時候，這幾件事都會讓兩區或方位圖變：方位／社交列開關（ConfigChanged）、
-- 掃到新按鈕或順序變了（ButtonsChanged：LoadOnDemand 的插件會在設定開著時才註冊圖示）、
-- 插件開關自己的圖示（BagCountChanged）、職業色換了（AccentChanged）
local function RefreshIfShown()
    if tab and tab:IsShown() then ns.Safe(Refresh) end
end
ns.RegisterCallback("ConfigChanged",   "buttonsTab", RefreshIfShown)
ns.RegisterCallback("ButtonsChanged",  "buttonsTab", RefreshIfShown)
ns.RegisterCallback("BagCountChanged", "buttonsTab", RefreshIfShown)
ns.RegisterCallback("AccentChanged",   "buttonsTab", RefreshIfShown)
