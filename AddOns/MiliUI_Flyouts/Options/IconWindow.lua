------------------------------------------------------------
-- 圖示視窗（對照表 §7）：宿主右鍵（脫戰）開；名稱、宿主圖示的來源、圖片、提示、開啟方向、各顆圖示的鍵
--
-- ⚠ 自己的框：**不用暴雪的圖示選擇範本、不叫它任何處理器、不用 StaticPopup**（決策 D10；地雷 51：同類做法用了
--   範本的顯示／隱藏處理器，之後戰鬥中從列上拖技能被擋並點名插件）。
-- ⚠ 圖示清單也不借暴雪的 IconDataProviderMixin（決策 R1-4）：它的 Init／Release 會改暴雪檔案層的區域變數
--   （引用計數與共用圖示表），從插件呼叫＝那兩個變數之後是我們寫的值，巨集視窗開圖示選擇器時讀到它們（審查 secure H3）。
--   改成直接叫底下那四支 C API 填自己的表（GetLooseMacroIcons／GetLooseMacroItemIcons／GetMacroIcons／GetMacroItemIcons），
--   法術書的圖照暴雪那支 mixin 的覆寫自己掃。
-- 圖示表與名稱索引留到失效為止（決策 H-5；原本關窗就丟，每次開窗都重掃上萬筆）：法術書變動、巨集變動、切設定檔
--   （名稱索引另外看背包變動）時記「過期」，下一次開窗才重建——開著的期間不換表。第一次建分幀做：法術書當場、
--   四支 C API 一幀一支，格子邊建邊補。
--   記憶體：圖示表是上萬個數字的陣列（約 0.5 MB），建的時候去重用的雜湊表（約 1 MB）建完就丟；名稱索引幾百筆。
--   不用弱引用：GC 隨時可能收掉，等於又回到每次重建；也不只留索引：格子要的就是那張陣列本身。
-- 搜尋：數字＝法術／物品編號；文字＝這個 flyout 各顆、法術書、背包裡的名稱，再加圖示檔名（檔名只有舊式的字串圖示有，
--   近幾版多半是 fileID，所以名稱才是主要的找法）。找不到時格子中間寫「找不到符合的圖示」。
--   圖片格是捲動重用的固定一組按鈕（幾千張圖只建一屏的按鈕）。
--
-- 確定才套用、取消全部還原（含鍵）：視窗裡的改動全部寫在 draft，不碰存檔；按「確定」才 IconWindow.Commit 一次寫回
--   （★純函式，Tests/Options_test.lua）。所以取消／ESC／關窗＝什麼都沒發生，不需要快照還原。
--
-- 宿主圖示的來源（DESIGN §4）
--   default  原本的（宿主自己的動作）
--   last     上次用的（hostIcon="last"）
--   entry    選單裡某一顆：**真的把那一格換成它**（HostOverlay.UseEntry；原本的記在 first）
--   custom   自訂圖片（hostIcon="custom"；同時 showLast=false，不然全域「顯示上次用的」會蓋過它）
--   「還原預設圖示」＝HostOverlay.RestoreFirst（把 first 放回格子、清自訂圖與覆寫）
-- 自訂自動 flyout 從設定頁開（OpenMix）：只有名稱與圖片（巨集一起改名換圖）。
--
-- 公開
--   IconWindow.Open(f) / IconWindow.OpenMix(code) / IconWindow.Close()
--   ★IconWindow.Draft(fly, vis?) → d；★IconWindow.Commit(fly, d) → ops = { useEntry = i?, layout = bool, restore = bool }
--   ★IconWindow.Match(icon, query) → bool（圖示檔名比對）
--   IconWindow.LoadIcons() → 張數（測試用：當場建完；開窗時是分幀建）
------------------------------------------------------------
local _, ns = ...

local IconWindow = {}
ns.IconWindow = IconWindow

local L = ns.L
local Model = ns.Model
local type, pairs, ipairs, tostring, tonumber = type, pairs, ipairs, tostring, tonumber

------------------------------------------------------------
-- ★純函式：草稿與寫回
------------------------------------------------------------
local function Clean(s, max)
    return ns.DB.CleanText(s, max)
end

function IconWindow.Draft(fly, vis)
    local d = {
        name = fly.name or "", tipMode = fly.tipMode, tip = fly.tip or "",
        icon = fly.icon, keys = {}, shape = fly.shape and { side = fly.shape.side, run = fly.shape.run, mid = fly.shape.mid } or nil,
        vis = vis,
    }
    if fly.hostIcon == "last" or fly.showLast == true then d.source = "last"
    elseif fly.hostIcon == "custom" and fly.icon then d.source = "custom"
    else d.source = "default" end
    for i, e in ipairs(fly.entries) do d.keys[i] = e.key or false end
    return d
end

-- 草稿裡同一個鍵只給一顆（跟 Model.SetKey 同一條規矩：給新的、舊的讓出）
function IconWindow.SetDraftKey(d, orig, key)
    if key then
        for i, k in pairs(d.keys) do if k == key and i ~= orig then d.keys[i] = false end end
    end
    d.keys[orig] = key or false
end

function IconWindow.Commit(fly, d)
    local ops = { layout = false, restore = d.restore and true or false }
    fly.name = Clean(d.name, ns.DB.NAME_MAX)
    fly.tipMode = ns.DB.TIP_MODES[d.tipMode] and d.tipMode or nil
    fly.tip = Clean(d.tip, ns.DB.TIP_MAX)
    if d.source == "last" then
        fly.hostIcon, fly.showLast = "last", nil
    elseif d.source == "custom" and d.icon then
        fly.icon, fly.hostIcon, fly.showLast = d.icon, "custom", false
    elseif d.source == "entry" and d.entry then
        ops.useEntry = d.entry
    elseif not ops.restore then
        -- 原本的：拿掉自訂圖與覆寫（真的換過格子的 hostIcon="entry" 留著，「還原預設圖示」才換回去）
        if fly.hostIcon ~= "entry" then fly.hostIcon = nil end
        fly.icon, fly.showLast = nil, nil
    end
    local oldShape = fly.shape and ns.Shape.Id(fly.shape) or nil
    local newShape = d.shape and ns.Shape.Valid(d.shape) and ns.Shape.Id(d.shape) or nil
    if oldShape ~= newShape then
        fly.shape = newShape and ns.Shape.FromId(newShape) or nil
        ops.layout = true
    end
    if not fly.auto then
        for i, e in ipairs(fly.entries) do
            local want = d.keys[i] or nil
            if (e.key or nil) ~= want then
                Model.SetKey(fly, i, want)
                ops.layout = true
            end
        end
    end
    return ops
end

function IconWindow.Match(icon, query)
    if query == "" then return true end
    if type(icon) == "string" then return icon:lower():find(query, 1, true) ~= nil end
    return tostring(icon) == query
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
local W, P
local win, draft, target
local COLS, ROWS, CELL, GAP = 9, 6, 34, 4
local all, shown = {}, {}
local names                 -- 名稱搜尋的索引 { { 小寫名稱, 圖示 }… }：第一次打字才建，留到過期
local cells = {}
local LAST_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local CHECK_TEX = "Interface\\AddOns\\MiliUI_Flyouts\\Libs\\MiliUIWidgets\\Media\\check-outline.tga"
local TOP = 24              -- 標題放進標題列之後，內容整片往上挪的量

local function Tex(icon)
    if type(icon) == "string" and not icon:find("\\", 1, true) then return "Interface\\Icons\\" .. icon end
    return icon
end

------------------------------------------------------------
-- 圖示表：第一次開窗才建，留到過期（自己的表，不碰暴雪的共用圖示表）
------------------------------------------------------------
local Safe, PlainText, IsSecret = ns.Secret.SafeCall, ns.Secret.PlainText, ns.Secret.IsSecret

local function Plain(icon)
    if icon == nil or IsSecret(icon) then return nil end
    return icon
end

-- 法術書（含 flyout 裡學會的）：同暴雪 Mainline 的 IconDataProvider 覆寫那一套，只是填我們自己的表
local function EachBookSpell(fn)
    local SB = C_SpellBook
    if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemType) then return end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    for line = 1, Safe(SB.GetNumSpellBookSkillLines) or 0 do
        local info = Safe(SB.GetSpellBookSkillLineInfo, line)
        if type(info) == "table" then
            for i = 1, info.numSpellBookItems or 0 do
                local index = (info.itemIndexOffset or 0) + i
                local kind, id = Safe(SB.GetSpellBookItemType, index, bank)
                if kind ~= "FUTURESPELL" then
                    local tex = SB.GetSpellBookItemTexture and Plain(Safe(SB.GetSpellBookItemTexture, index, bank))
                    local name = SB.GetSpellBookItemName and PlainText((Safe(SB.GetSpellBookItemName, index, bank)))
                    if tex then fn(tex, name) end
                end
                if kind == "FLYOUT" and GetFlyoutInfo and GetFlyoutSlotInfo then
                    local _, _, slots, known = Safe(GetFlyoutInfo, id)
                    if known and slots then
                        for k = 1, slots do
                            local sp, _, slotKnown = Safe(GetFlyoutSlotInfo, id, k)
                            if slotKnown and sp then
                                local tex = C_Spell and C_Spell.GetSpellTexture and Plain(Safe(C_Spell.GetSpellTexture, sp))
                                local name = C_Spell and C_Spell.GetSpellName and PlainText((Safe(C_Spell.GetSpellName, sp)))
                                if tex then fn(tex, name) end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function BaseTexture(v)
    if type(v) == "number" then return v end
    local n = tonumber(v)
    if n then return n end
    if type(v) == "string" and v ~= "" then return "INTERFACE\\ICONS\\" .. v end
end

-- 建表的進度：step 0＝沒建；1＝問號＋法術書建好；2..5＝四支 C API 各一步；done＝建完。gen 換了＝過期重來
local build = { step = 0, done = false, gen = 0, seen = nil }
local stale = { icons = false, names = false }

local function Add(icon)
    local seen = build.seen
    if icon ~= nil and not seen[icon] then seen[icon] = true; all[#all + 1] = icon end
end

-- 一步：回傳建完沒
local function Step()
    if build.done then return true end
    if build.step == 0 then
        all = {}
        build.seen = {}
        Add(QUESTION)
        EachBookSpell(function(tex) Add(tex) end)
        build.step = 1
        return false
    end
    local fn = ({ GetLooseMacroIcons, GetLooseMacroItemIcons, GetMacroIcons, GetMacroItemIcons })[build.step]
    if type(fn) == "function" then
        local t = {}
        pcall(fn, t)
        for _, v in ipairs(t) do Add(BaseTexture(v)) end
    end
    build.step = build.step + 1
    if build.step > 4 then
        build.done, build.seen = true, nil
        IconWindow.WatchStale(true)
    end
    return build.done
end

function IconWindow.LoadIcons()
    while not Step() do end
    return #all
end

-- 過期：只記旗標（開著的期間不換表），下一次開窗才重建
local function ApplyStale()
    if stale.icons then
        stale.icons = false
        build.gen = build.gen + 1
        build.step, build.done, build.seen = 0, false, nil
        all = {}
        names = nil
    end
    if stale.names then stale.names = false; names = nil end
end

local staleEv
function IconWindow.WatchStale(on)
    if not staleEv then
        staleEv = CreateFrame("Frame")
        staleEv:SetScript("OnEvent", function(self, event)
            if event == "BAG_UPDATE_DELAYED" then stale.names = true else stale.icons = true end
            -- 記一次就夠：過期之後到重建前不必再聽
            if stale.icons then self:UnregisterAllEvents() else self:UnregisterEvent("BAG_UPDATE_DELAYED") end
        end)
    end
    for _, e in ipairs({ "SPELLS_CHANGED", "UPDATE_MACROS", "BAG_UPDATE_DELAYED" }) do
        if on then pcall(staleEv.RegisterEvent, staleEv, e) else pcall(staleEv.UnregisterEvent, staleEv, e) end
    end
end

-- （純函式的離線測試只載入這支、沒有廣播系統：有才掛）
if ns.RegisterCallback then
    ns.RegisterCallback("ProfileChanged", "IconWindow", function() stale.icons = true end)
end

-- 名稱索引：法術書＋背包（第一次用名稱搜尋時才建，同一次開窗重用）
local function NameIndex()
    if names then return names end
    names = {}
    if staleEv and build.done then pcall(staleEv.RegisterEvent, staleEv, "BAG_UPDATE_DELAYED") end
    local seen = {}
    local function add(name, icon)
        if type(name) == "string" and name ~= "" and icon ~= nil and not seen[name] then
            seen[name] = true
            names[#names + 1] = { name:lower(), icon }
        end
    end
    EachBookSpell(function(tex, name) add(name, tex) end)
    local CC = C_Container
    if CC and CC.GetContainerNumSlots and CC.GetContainerItemID and C_Item and C_Item.GetItemNameByID then
        for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
            for slot = 1, ns.Secret.PlainNumber(Safe(CC.GetContainerNumSlots, bag)) or 0 do
                local id = ns.Secret.PlainNumber(Safe(CC.GetContainerItemID, bag, slot))
                if id then
                    add(PlainText((Safe(C_Item.GetItemNameByID, id))), C_Item.GetItemIconByID and Plain(Safe(C_Item.GetItemIconByID, id)))
                end
            end
        end
    end
    return names
end

local function Filter(query)
    query = (query or ""):lower():match("^%s*(.-)%s*$")
    -- 空查詢：格子直接用整張表，不複製（效能審查 L10）
    if query == "" then shown = all; return end
    shown = {}
    local seen = {}
    local function add(icon)
        if icon ~= nil and not seen[icon] then seen[icon] = true; shown[#shown + 1] = icon end
    end
    -- 數字：當成法術編號與物品編號，那兩張圖排最前面
    local id = tonumber(query)
    if id then
        add(C_Spell and C_Spell.GetSpellTexture and Plain(Safe(C_Spell.GetSpellTexture, id)))
        add(C_Item and C_Item.GetItemIconByID and Plain(Safe(C_Item.GetItemIconByID, id)))
    end
    -- 名稱：這個 flyout 各顆 → 法術書與背包
    if target and target.fly then
        for _, e in ipairs(target.fly.entries) do
            local name = PlainText(ns.Actions.Name(e))
            if name and name:lower():find(query, 1, true) then add(ns.Actions.Icon(e)) end
        end
    end
    if not id then
        for _, it in ipairs(NameIndex()) do
            if it[1]:find(query, 1, true) then add(it[2]) end
        end
    end
    -- 檔名（舊式的字串圖示）
    for _, icon in ipairs(all) do
        if type(icon) == "string" and IconWindow.Match(icon, query) then add(icon) end
    end
end

local function SelectedIcon()
    return draft and draft.source == "custom" and draft.icon or nil
end

-- 選中的狀態：職業色邊＋右上角的勾（顏色以外的第二個訊號，技能 miliui-menu-design）
local function SetSelected(b, on)
    if on then b:SetBackdropBorderColor(W.Accent(1)) else b:SetBackdropBorderColor(0, 0, 0, 1) end
    if b.check then b.check:SetShown(on and true or false) end
end

local function AddCheck(b)
    local t = b:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetTexture(CHECK_TEX)
    t:SetSize(12, 12)
    t:SetPoint("TOPRIGHT", 2, 2)
    t:SetVertexColor(W.Accent(1))
    t:Hide()
    b.check = t
end

-- 圖示貼在 1px 邊框內：內縮跟邊框同一個 P.Pixel（UI 縮放 0.64 之類時不多出半像素的縫，審查 外觀 7）
local function InsetIcon(b)
    local px = P.Pixel(1, b)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", px, -px)
    b.icon:SetPoint("BOTTOMRIGHT", -px, px)
end

local function PaintCell(c, icon)
    c.icon:SetTexture(Tex(icon))
    c.value = icon
    local sel = SelectedIcon()
    SetSelected(c, sel ~= nil and sel == icon)
end

local function UpdateGrid()
    local scroll = win.scroll
    local rowH = CELL + GAP
    local total = math.ceil(#shown / COLS)
    scroll.child:SetHeight(math.max(1, total * rowH))
    local first = math.floor((scroll:GetVerticalScroll() or 0) / rowH)
    for r = 0, ROWS do
        for c = 1, COLS do
            local cell = cells[r * COLS + c]
            local idx = (first + r) * COLS + c
            local icon = shown[idx]
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", scroll.child, "TOPLEFT", (c - 1) * rowH, -(first + r) * rowH)
            if icon then PaintCell(cell, icon); cell:Show() else cell:Hide() end
        end
    end
    win.empty:SetShown(#shown == 0)
end

local Repaint

-- 上方那排：「上次用的」＋選單裡每一顆
local function PaintSources()
    local fly = target and target.fly
    local srcs = win.sources
    for _, b in ipairs(srcs) do b:Hide() end
    if not fly or target.mix then return end
    local list = { { kind = "last", icon = LAST_ICON } }
    -- 自動 flyout：宿主是它自己的巨集，不能把格子換成某一顆（內容會換），上方那排只有「上次用的」
    for i, orig in ipairs(fly.auto and {} or draft.vis or {}) do
        local e = fly.entries[orig]
        if e then list[#list + 1] = { kind = "entry", i = i, icon = ns.Actions.Icon(e), e = e } end
    end
    for k, item in ipairs(list) do
        local b = srcs[k]
        b.item = item
        b.icon:SetTexture(Tex(item.icon))
        local on = (item.kind == "last" and draft.source == "last") or (item.kind == "entry" and draft.source == "entry" and draft.entry == item.i)
        SetSelected(b, on)
        b:Show()
    end
end

local function Shapes()
    local items = { { text = L["Automatic"], value = "auto" } }
    local fly, f = target.fly, target.f
    local host = f and ns.Root.Get("host" .. f)
    local b = host and _G[host]
    local x, y, w, h = ns.Bars.Center(b)
    local autoId = host and ns.Root.Get("way-" .. host)
    local n = ns.Root.Get("count" .. f) or #fly.entries
    local size = ns.profile and ns.profile.size or 1
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local SIDE = { TOP = L["Above"], BOTTOM = L["Below"], LEFT = L["Left"], RIGHT = L["Right"] }
    local TOWARD = { TOP = L["upward"], BOTTOM = L["downward"], LEFT = L["to the left"], RIGHT = L["to the right"] }
    for _, s in ipairs(ns.Shape.LIST) do
        local id = ns.Shape.Id(s)
        local text
        if s.mid then text = L["%s, centered"]:format(SIDE[s.side])
        elseif s.run == s.side then text = L["%s, straight out"]:format(SIDE[s.side])
        else text = L["%s, %s"]:format(SIDE[s.side], TOWARD[s.run]) end
        local fits = true
        if x and w then
            local m = ns.Shape.Metrics(w, size)
            fits = ns.Shape.Fits(ns.Shape.Layout(s, math.max(n, 1), m, w, h), x, y, sw, sh)
        end
        if id == autoId then text = text .. "  " .. L["(default)"] end
        if not fits then text = "|cff707070" .. text .. "|r" end
        items[#items + 1] = { text = text, value = id, off = not fits }
    end
    return items
end

local function PaintKeys()
    local fly, f = target.fly, target.f
    local rows = win.keyRows
    for _, r in ipairs(rows) do r:Hide() end
    if target.mix or not fly then return end
    local peace = not InCombatLockdown()
    for i, orig in ipairs(draft.vis or {}) do
        local r = rows[i]
        local e = fly.entries[orig]
        if r and e then
            r.icon:SetTexture(ns.Actions.Icon(e))
            local own = draft.keys[orig] or nil
            local slot = ns.Root.Get("ek" .. f .. "_" .. i)
            if fly.auto then own = nil end
            r.btn:SetText(own and ns.Options.KeyText(own) or ("|cff999999" .. ns.Options.KeyText(slot) .. "|r"))
            r.btn:SetEnabled(peace and not fly.auto)
            r.btn:SetScript("OnClick", function(_, button)
                if button == "RightButton" then IconWindow.SetDraftKey(draft, orig, nil); PaintKeys(); return end
                r.btn:SetText("|cffffe00a" .. L["Press a key"] .. "|r")
                ns.Options.CaptureKey(nil, function(key)
                    IconWindow.SetDraftKey(draft, orig, key ~= "clear" and key or nil)
                end, PaintKeys)
            end)
            r.btn.tipText = own and L["This icon's own key. Right-click to go back to the default."] or L["Default pick key. Click to give this icon its own key."]
            r:Show()
        end
    end
end

function Repaint()
    if not (win and draft) then return end
    local fly, mix = target.fly, target.mix
    if win.bar and win.bar.title then win.bar.title:SetText(mix and L["Name and icon"] or L["Button: name, icon and tooltip"]) end
    win.name:SetText(draft.name or "")
    PaintSources()
    UpdateGrid()
    local adv = not mix
    for _, o in ipairs(win.advanced) do o:SetShown(adv) end
    if adv then
        win.tipDD:SetSelectedValue(draft.tipMode or "spell")
        win.tipText:SetShown(draft.tipMode == "text")
        win.tipText:SetText(draft.tip or "")
        win.shapeDD:SetItems(Shapes())
        win.shapeDD:SetSelectedValue(draft.shape and ns.Shape.Id(draft.shape) or "auto")
        win.shapeWarn:SetShown(draft.shapeWarn and true or false)
        win.keysNote:SetText(fly.auto and L["Automatic flyouts use the default pick keys."] or L["Left-click a key to give this icon its own key, right-click to go back to the default."])
        PaintKeys()
    else
        -- 自訂組合（從「自動」頁開）：只有名稱與圖片，右欄的提示輸入框、方向的紅字、鍵的列一個都不留（審查 外觀 二-1）
        win.tipText:Hide()
        win.shapeWarn:Hide()
        for _, r in ipairs(win.keyRows) do r:Hide() end
    end
    win.restore:SetShown(not mix)
    if ns.SyncBox then ns.SyncBox.Paint(win, not mix and fly or nil, draft) end
    win.ok:SetEnabled(not InCombatLockdown())
end

local function Build()
    W, P = ns.W, ns.P
    local f = W.CreateFrame("MiliUIFlyouts_IconWindow", UIParent, 720, 470 - TOP)
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(120)
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetBackdropBorderColor(W.Accent(0.8))
    f:SetPoint("CENTER")
    W.CloseOnEscape(f)
    -- 標題放進標題列（套組其他視窗的樣子）；標題列寬度照建立時的字算，所以用比較長的那一句建
    f.bar = W.CreateTitleBar(f, L["Button: name, icon and tooltip"], nil)
    -- 右上角紅色關閉鈕（同共用骨架：貼圖不用「×」字，中文字型可能沒這個字形）
    local close = W.CreateButton(f, "", "red", 20, 20)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
    close:SetFrameLevel(f:GetFrameLevel() + 20)
    local x = close:CreateTexture(nil, "OVERLAY")
    x:SetTexture("Interface\\Buttons\\UI-StopButton")
    x:SetSize(12, 12)
    x:SetPoint("CENTER")
    x:SetVertexColor(1, 0.85, 0.85)
    close:SetScript("OnClick", function() IconWindow.Close() end)

    -- 左欄：名稱、來源、搜尋、圖片格
    local lx = 16
    local label = W.CreateGroupLabel(f, L["Name"])
    label:SetPoint("TOPLEFT", lx, -60 + TOP)
    f.name = W.CreateEditBox(f, 200, 22)
    f.name:SetPoint("TOPLEFT", lx, -76 + TOP)
    f.name:SetMaxLetters(ns.DB.NAME_MAX)
    f.name:SetScript("OnTextChanged", function(self) if draft then draft.name = self:GetText() end end)
    f.name:SetScript("OnEnterPressed", function() IconWindow.Accept() end)
    f.name:SetScript("OnEscapePressed", function() IconWindow.Close() end)
    -- 說明字限在左欄裡換行（右欄從 x=400 開始；歐語那句一行會壓過去，審查 外觀 二-5）
    local NOTE_W = 400 - (lx + 200 + 8) - 12
    local nameNote = f:CreateFontString(nil, "OVERLAY")
    nameNote:SetFontObject(W.fontSmall)
    nameNote:SetPoint("TOPLEFT", f.name, "TOPRIGHT", 8, 0)
    nameNote:SetWidth(NOTE_W)
    nameNote:SetJustifyH("LEFT")
    nameNote:SetText(L["Shown on the button. Up to 16 characters."])

    local src = W.CreateGroupLabel(f, L["Button icon"])
    src:SetPoint("TOPLEFT", lx, -108 + TOP)
    f.sources = {}
    for k = 1, Model.MAX + 1 do
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(26, 26)
        W.Stylize(b, { 0, 0, 0, 1 })
        b.icon = P.NoSnap(b:CreateTexture(nil, "ARTWORK"))
        InsetIcon(b)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        AddCheck(b)
        b:SetPoint("TOPLEFT", lx + (k - 1) * 28, -124 + TOP)
        b:SetScript("OnClick", function(self)
            local it = self.item
            if it.kind == "last" then draft.source = "last" else draft.source, draft.entry = "entry", it.i end
            Repaint()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self.item.kind == "last" then
                ns.TipText(GameTooltip, L["The last one used"], 1, 1, 1)
                GameTooltip:AddLine(L["The button shows whichever one you used last."], 0.8, 0.8, 0.8, true)
            else
                ns.Actions.Tooltip(GameTooltip, self.item.e)
                GameTooltip:AddLine(L["Put this one on the button itself."], 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        f.sources[k] = b
    end

    local search = W.CreateEditBox(f, 200, 22)
    search:SetPoint("TOPLEFT", lx, -162 + TOP)
    search:SetMaxLetters(40)
    local hint = search:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(W.fontSmall)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(L["Search: spell or item name, or ID"])
    local searchQueued = false
    search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if searchQueued then return end
        searchQueued = true
        C_Timer.After(0.25, function()
            searchQueued = false
            Filter(search:GetText())
            win.scroll:SetVerticalScroll(0)
            UpdateGrid()
        end)
    end)
    f.search = search
    local gridNote = f:CreateFontString(nil, "OVERLAY")
    gridNote:SetFontObject(W.fontSmall)
    gridNote:SetPoint("TOPLEFT", search, "TOPRIGHT", 8, 0)
    gridNote:SetWidth(NOTE_W)
    gridNote:SetJustifyH("LEFT")
    gridNote:SetText(L["Click an icon to show it on the button."])

    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", lx, -192 + TOP)
    holder:SetSize(COLS * (CELL + GAP) + 22, ROWS * (CELL + GAP))
    local scroll = W.CreateScrollFrame(holder)
    scroll:SetScript("OnVerticalScroll", function() UpdateGrid() end)
    f.scroll = scroll
    -- 找不到：格子中間一行灰字（不然只是一片空白，看不出是沒結果還是還沒載入）
    f.empty = holder:CreateFontString(nil, "OVERLAY")
    f.empty:SetFontObject(W.fontNormal)
    f.empty:SetTextColor(0.6, 0.6, 0.6)
    f.empty:SetPoint("CENTER", holder, "CENTER", -11, 0)
    f.empty:SetText(L["No icons match."])
    f.empty:Hide()
    for r = 0, ROWS do
        for c = 1, COLS do
            local cell = CreateFrame("Button", nil, scroll.child, "BackdropTemplate")
            cell:SetSize(CELL, CELL)
            W.Stylize(cell, { 0, 0, 0, 1 })
            cell.icon = P.NoSnap(cell:CreateTexture(nil, "ARTWORK"))
            InsetIcon(cell)
            cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            AddCheck(cell)
            local hl = cell:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(cell.icon)
            hl:SetColorTexture(1, 1, 1, 0.18)
            cell:SetScript("OnClick", function(self)
                draft.source, draft.icon = "custom", self.value
                Repaint()
            end)
            cells[r * COLS + c] = cell
        end
    end

    -- 右欄：提示、方向、鍵（自訂自動 flyout 沒有這些）
    local rx = 400
    f.advanced = {}
    local function adv(o) f.advanced[#f.advanced + 1] = o; return o end
    adv(W.CreateGroupLabel(f, L["Tooltip"])):SetPoint("TOPLEFT", rx, -60 + TOP)
    f.tipDD = adv(W.CreateDropdown(f, 300, {
        { text = L["The spell or item itself"], value = "spell" },
        { text = L["Only the name"], value = "name" },
        { text = L["Name and my own text"], value = "text" },
    }, function(v)
        draft.tipMode = (v ~= "spell") and v or nil
        Repaint()
    end))
    f.tipDD:SetPoint("TOPLEFT", rx, -76 + TOP)
    -- 自訂文字：顯示與否由 Repaint 決定（提示選「名稱＋自訂文字」才出現），不放進 advanced 讓它被一起打開
    f.tipText = W.CreateEditBox(f, 300, 22)
    f.tipText:SetPoint("TOPLEFT", rx, -102 + TOP)
    f.tipText:Hide()
    f.tipText:SetMaxLetters(ns.DB.TIP_MAX)
    f.tipText:SetScript("OnTextChanged", function(self) if draft then draft.tip = self:GetText() end end)
    f.tipText:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    adv(W.CreateGroupLabel(f, L["Opens toward"])):SetPoint("TOPLEFT", rx, -134 + TOP)
    f.shapeDD = adv(W.CreateDropdown(f, 300, {}, function(v)
        local items = Shapes()
        for _, it in ipairs(items) do
            -- 會出界的：不收，並在下拉旁邊說為什麼（共用下拉沒有「停用的選項」，審查 外觀 二-15）
            if it.value == v and it.off then draft.shapeWarn = true; Repaint(); return end
        end
        draft.shapeWarn = nil
        draft.shape = (v ~= "auto") and ns.Shape.FromId(v) or nil
        Repaint()
    end))
    f.shapeDD:SetPoint("TOPLEFT", rx, -150 + TOP)
    f.shapeWarn = f:CreateFontString(nil, "OVERLAY")
    f.shapeWarn:SetFontObject(W.fontSmall)
    f.shapeWarn:SetTextColor(1, 0.3, 0.3)
    f.shapeWarn:SetPoint("LEFT", f.shapeDD, "RIGHT", 6, 0)
    f.shapeWarn:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    f.shapeWarn:SetJustifyH("LEFT")
    f.shapeWarn:SetText(L["That direction would run off the screen."])
    f.shapeWarn:Hide()
    local shapeNote = adv(f:CreateFontString(nil, "OVERLAY"))
    shapeNote:SetFontObject(W.fontSmall)
    shapeNote:SetPoint("TOPLEFT", rx, -176 + TOP)
    shapeNote:SetWidth(300)
    shapeNote:SetJustifyH("LEFT")
    shapeNote:SetText(L["Greyed-out directions would run off the screen. You can also drag the handle at the far end of the open menu."])

    adv(W.CreateGroupLabel(f, L["Keys"])):SetPoint("TOPLEFT", rx, -210 + TOP)
    f.keysNote = adv(f:CreateFontString(nil, "OVERLAY"))
    f.keysNote:SetFontObject(W.fontSmall)
    f.keysNote:SetPoint("TOPLEFT", rx, -226 + TOP)
    f.keysNote:SetWidth(300)
    f.keysNote:SetJustifyH("LEFT")
    f.keyRows = {}
    for i = 1, Model.MAX do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(146, 24)
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        r:SetPoint("TOPLEFT", rx + col * 152, -252 + TOP - row * 26)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.btn = W.CreateButton(r, "", "normal", 118, 22)
        r.btn:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.btn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            ns.TipText(GameTooltip, self.tipText or "", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r.btn:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        r:Hide()
        f.keyRows[i] = r
    end

    -- 底下：還原、確定、取消
    f.restore = W.CreateButton(f, L["Restore the default icon"], "normal", 160, 24)
    W.FitButton(f.restore, 160, 24)
    f.restore:SetPoint("BOTTOMLEFT", 16, 14)
    f.restore:SetScript("OnClick", function()
        draft.restore, draft.source, draft.icon, draft.entry = true, "default", nil, nil
        Repaint()
    end)
    f.cancel = W.CreateButton(f, L["Cancel"], "normal", 110, 24)
    f.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
    f.cancel:SetScript("OnClick", function() IconWindow.Close() end)
    f.ok = W.CreateButton(f, L["Okay"], "primary", 110, 24)
    f.ok:SetPoint("RIGHT", f.cancel, "LEFT", -8, 0)
    f.ok:SetScript("OnClick", function() IconWindow.Accept() end)
    if ns.SyncBox then ns.SyncBox.Build(f, f.restore) end      -- 同步／獨立那一列（Options/SyncBox.lua，決策 J-14）

    f:SetScript("OnHide", function()
        ns.Options.CancelCapture()
        -- 圖示表留著（決策 H-5）；只放掉這次的搜尋結果
        shown = all
        draft, target = nil, nil
        if ns.Layout.SyncHold then ns.Layout.SyncHold() end   -- 自動收起：圖示視窗開著時暫停（決策 G-6）
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function() if draft then Repaint() end end)
    return f
end

local function Show(t)
    if not win then win = Build() end
    if win:IsShown() then win:Hide() end
    target = t
    if t.mix then
        local m
        for _, x in ipairs(ns.Auto.Mixes()) do if x.id == t.mix then m = x end end
        -- 名稱留空＝用成分組出來的預設名稱
        draft = { name = m and m.name or "", icon = ns.Auto.Icon(t.mix), source = "custom", keys = {} }
    else
        draft = IconWindow.Draft(t.fly, ns.Layout.rt.vis[t.f])
    end
    -- 圖示表：過期就重來；還沒建完的第一步當場做（法術書，幾十張），其餘一幀一支 C API，格子邊建邊補（決策 H-5）
    ApplyStale()
    if not build.done then
        if build.step == 0 then Step() end
        local gen = build.gen
        local function More()
            if build.gen ~= gen or build.done then return end
            Step()
            if win:IsShown() then
                local q = win.search:GetText() or ""
                if q ~= "" then Filter(q) else shown = all end
                UpdateGrid()
            end
            if not build.done then C_Timer.After(0, More) end
        end
        C_Timer.After(0, More)
    end
    win.search:SetText("")
    Filter("")
    win:Show()
    win:Raise()
    win.scroll:SetVerticalScroll(0)
    Repaint()
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end
end

function IconWindow.Open(f)
    if ns.dormant or InCombatLockdown() then return end
    local fly = ns.Layout.rt.fly[f]
    if not fly then return end
    Show({ f = f, fly = fly })
end

function IconWindow.OpenMix(code)
    if InCombatLockdown() then return end
    Show({ mix = code })
end

function IconWindow.Close()
    if win then win:Hide() end
end

function IconWindow.Frame() return win end      -- 測試用

function IconWindow.Accept()
    if not (draft and target) or InCombatLockdown() then return end
    local d, t = draft, target
    if t.mix then
        local icon = d.icon
        ns.Auto.SetLook(t.mix, d.name, icon)
        IconWindow.Close()
        ns.Fire("OptionsLaid")
        return
    end
    -- 開著的期間重排過（刪了別的彈出列、編號位移）：照 flyout 表找回現在的編號；真的不在了才放棄（審查 1-16）
    local fly = t.fly
    local f = ns.Layout.IndexOf(fly)
    if not f then
        IconWindow.Close()
        ns.Warn(L["That flyout is gone, so the changes weren't saved."])
        return
    end
    if d.restore then ns.HostOverlay.RestoreFirst(f) end
    local ops
    IconWindow.Close()
    if d.restore then f = ns.Layout.IndexOf(fly) or f end
    ns.Layout.Edit(fly, function() ops = IconWindow.Commit(fly, d) end, { reason = "icon" })
    if ops and ops.useEntry then ns.HostOverlay.UseEntry(f, ops.useEntry) end
    if ops and not ops.layout then ns.HostOverlay.Paint(f) end
end

-- 宿主右鍵（片段 OnHostMenu）：脫戰開視窗；戰鬥中不開（DESIGN §6.1）
ns.OnStart("ui", function()
    ns.Root.On("OnHostMenu", function(f)
        -- 戰鬥中不開（圖示視窗會改 secure 狀態），但要說一聲，不是點了沒反應（審查 1-9）
        if InCombatLockdown() then ns.Warn(L["Can't change settings during combat"]); return end
        -- 回呼跑在片段中途：延一幀再開（離開暴雪的點擊派送）
        ns.Layout.Later(IconWindow.Open, f)
    end)
end)
