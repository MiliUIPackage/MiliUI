------------------------------------------------------------
-- 圖示視窗（對照表 §7）：宿主右鍵（脫戰）開；名稱、宿主圖示的來源、圖片、提示、開啟方向、各顆圖示的鍵
--
-- ⚠ 自己的框：**不用暴雪的圖示選擇範本、不叫它任何處理器、不用 StaticPopup**（決策 D10；地雷 51：同類做法用了
--   範本的顯示／隱藏處理器，之後戰鬥中從列上拖技能被擋並點名插件）。圖示清單借暴雪的 IconDataProviderMixin 當
--   **資料來源**（純工具 mixin，不碰任何框；跟巨集視窗共用同一份圖示表，關窗 Release 釋放）。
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
local W
local win, draft, target
local COLS, ROWS, CELL, GAP = 9, 6, 34, 4
local provider
local all, shown = {}, {}
local cells = {}
local LAST_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local function Tex(icon)
    if type(icon) == "string" and not icon:find("\\", 1, true) then return "Interface\\Icons\\" .. icon end
    return icon
end

-- 圖示表：第一次開窗才建，關窗釋放（暴雪的圖示表是共用的、有引用計數）
local function LoadIcons()
    if provider or not (IconDataProviderMixin and CreateAndInitFromMixin) then return end
    local extra = IconDataProviderExtraType and IconDataProviderExtraType.Spellbook
    local ok, p = pcall(CreateAndInitFromMixin, IconDataProviderMixin, extra)
    if not ok or not p then return end
    provider = p
    wipe(all)
    local n = p:GetNumIcons() or 0
    for i = 1, n do
        local icon = p:GetIconByIndex(i)
        if icon then all[#all + 1] = icon end
    end
end

local function ReleaseIcons()
    if provider then pcall(provider.Release, provider) end
    provider = nil
    wipe(all)
    wipe(shown)
end

local function Filter(query)
    wipe(shown)
    query = (query or ""):lower():match("^%s*(.-)%s*$")
    -- 數字：當成法術編號與物品編號，那兩張圖排最前面
    local id = tonumber(query)
    if id then
        local sp = C_Spell and C_Spell.GetSpellTexture and ns.Secret.SafeCall(C_Spell.GetSpellTexture, id)
        local it = C_Item and C_Item.GetItemIconByID and ns.Secret.SafeCall(C_Item.GetItemIconByID, id)
        if sp and not ns.Secret.IsSecret(sp) then shown[#shown + 1] = sp end
        if it and not ns.Secret.IsSecret(it) and it ~= sp then shown[#shown + 1] = it end
    end
    -- 這個 flyout 裡各顆的名稱對得上：那顆的圖
    if target and target.fly and query ~= "" then
        for _, e in ipairs(target.fly.entries) do
            local name = ns.Secret.PlainText(ns.Actions.Name(e))
            if name and name:lower():find(query, 1, true) then shown[#shown + 1] = ns.Actions.Icon(e) end
        end
    end
    for _, icon in ipairs(all) do
        if IconWindow.Match(icon, query) then shown[#shown + 1] = icon end
    end
end

local function SelectedIcon()
    return draft and draft.source == "custom" and draft.icon or nil
end

local function PaintCell(c, icon)
    c.icon:SetTexture(Tex(icon))
    c.value = icon
    local sel = SelectedIcon()
    -- 選中的那張：邊換成職業色（只換明暗與邊，技能 miliui-color-states）
    if sel ~= nil and sel == icon then c:SetBackdropBorderColor(W.Accent(1)) else c:SetBackdropBorderColor(0, 0, 0, 1) end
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
        if on then b:SetBackdropBorderColor(W.Accent(1)) else b:SetBackdropBorderColor(0, 0, 0, 1) end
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
            r.btn.tipText = own and L["This icon's own key. Right-click to go back to the slot key."] or L["Slot key. Click to give this icon its own key."]
            r:Show()
        end
    end
end

function Repaint()
    if not (win and draft) then return end
    local fly, mix = target.fly, target.mix
    win.title:SetText(mix and L["Name and icon"] or L["Button: name, icon and tooltip"])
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
        win.keysNote:SetText(fly.auto and L["Keys in this flyout follow the slot."] or L["Left-click a key to set this icon's own key, right-click to go back to the slot key."])
        PaintKeys()
    end
    win.restore:SetShown(not mix)
    win.ok:SetEnabled(not InCombatLockdown())
end

local function Build()
    W = ns.W
    local f = W.CreateFrame("MiliUIFlyouts_IconWindow", UIParent, 720, 470)
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(120)
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetBackdropBorderColor(W.Accent(0.8))
    f:SetPoint("CENTER")
    W.CloseOnEscape(f)
    W.CreateTitleBar(f, "", nil)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFontObject(W.fontTitle)
    f.title:SetPoint("TOPLEFT", 16, -34)

    -- 左欄：名稱、來源、搜尋、圖片格
    local lx = 16
    local label = W.CreateGroupLabel(f, L["Name"])
    label:SetPoint("TOPLEFT", lx, -60)
    f.name = W.CreateEditBox(f, 200, 22)
    f.name:SetPoint("TOPLEFT", lx, -76)
    f.name:SetMaxLetters(ns.DB.NAME_MAX)
    f.name:SetScript("OnTextChanged", function(self) if draft then draft.name = self:GetText() end end)
    f.name:SetScript("OnEnterPressed", function() IconWindow.Accept() end)
    f.name:SetScript("OnEscapePressed", function() IconWindow.Close() end)
    local nameNote = f:CreateFontString(nil, "OVERLAY")
    nameNote:SetFontObject(W.fontSmall)
    nameNote:SetPoint("LEFT", f.name, "RIGHT", 8, 0)
    nameNote:SetText(L["Shown on the button. Up to 16 characters."])

    local src = W.CreateGroupLabel(f, L["Button icon"])
    src:SetPoint("TOPLEFT", lx, -108)
    f.sources = {}
    for k = 1, Model.MAX + 1 do
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(26, 26)
        W.Stylize(b, { 0, 0, 0, 1 })
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetPoint("TOPLEFT", lx + (k - 1) * 28, -124)
        b:SetScript("OnClick", function(self)
            local it = self.item
            if it.kind == "last" then draft.source = "last" else draft.source, draft.entry = "entry", it.i end
            Repaint()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if self.item.kind == "last" then
                GameTooltip:SetText(L["The last one used"], 1, 1, 1)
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
    search:SetPoint("TOPLEFT", lx, -162)
    search:SetMaxLetters(40)
    local hint = search:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(W.fontSmall)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(L["Search icons"])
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
    gridNote:SetPoint("LEFT", search, "RIGHT", 8, 0)
    gridNote:SetText(L["Click a picture to lay it over the button."])

    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", lx, -192)
    holder:SetSize(COLS * (CELL + GAP) + 22, ROWS * (CELL + GAP))
    local scroll = W.CreateScrollFrame(holder)
    scroll:SetScript("OnVerticalScroll", function() UpdateGrid() end)
    f.scroll = scroll
    for r = 0, ROWS do
        for c = 1, COLS do
            local cell = CreateFrame("Button", nil, scroll.child, "BackdropTemplate")
            cell:SetSize(CELL, CELL)
            W.Stylize(cell, { 0, 0, 0, 1 })
            cell.icon = cell:CreateTexture(nil, "ARTWORK")
            cell.icon:SetPoint("TOPLEFT", 1, -1)
            cell.icon:SetPoint("BOTTOMRIGHT", -1, 1)
            cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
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
    adv(W.CreateGroupLabel(f, L["Tooltip"])):SetPoint("TOPLEFT", rx, -60)
    f.tipDD = adv(W.CreateDropdown(f, 300, {
        { text = L["The spell or item itself"], value = "spell" },
        { text = L["Only the name"], value = "name" },
        { text = L["Name and my own text"], value = "text" },
    }, function(v)
        draft.tipMode = (v ~= "spell") and v or nil
        Repaint()
    end))
    f.tipDD:SetPoint("TOPLEFT", rx, -76)
    f.tipText = W.CreateEditBox(f, 300, 22)
    f.tipText:SetPoint("TOPLEFT", rx, -102)
    f.tipText:SetMaxLetters(ns.DB.TIP_MAX)
    f.tipText:SetScript("OnTextChanged", function(self) if draft then draft.tip = self:GetText() end end)
    f.tipText:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    adv(W.CreateGroupLabel(f, L["Opens toward"])):SetPoint("TOPLEFT", rx, -134)
    f.shapeDD = adv(W.CreateDropdown(f, 300, {}, function(v)
        local items = Shapes()
        for _, it in ipairs(items) do
            if it.value == v and it.off then Repaint(); return end   -- 會出界的：不收
        end
        draft.shape = (v ~= "auto") and ns.Shape.FromId(v) or nil
        Repaint()
    end))
    f.shapeDD:SetPoint("TOPLEFT", rx, -150)
    local shapeNote = adv(f:CreateFontString(nil, "OVERLAY"))
    shapeNote:SetFontObject(W.fontSmall)
    shapeNote:SetPoint("TOPLEFT", rx, -176)
    shapeNote:SetWidth(300)
    shapeNote:SetJustifyH("LEFT")
    shapeNote:SetText(L["Greyed-out directions would run off the screen. You can also drag the handle at the far end of the open menu."])

    adv(W.CreateGroupLabel(f, L["Keys"])):SetPoint("TOPLEFT", rx, -210)
    f.keysNote = adv(f:CreateFontString(nil, "OVERLAY"))
    f.keysNote:SetFontObject(W.fontSmall)
    f.keysNote:SetPoint("TOPLEFT", rx, -226)
    f.keysNote:SetWidth(300)
    f.keysNote:SetJustifyH("LEFT")
    f.keyRows = {}
    for i = 1, Model.MAX do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(146, 24)
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        r:SetPoint("TOPLEFT", rx + col * 152, -252 - row * 26)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.btn = W.CreateButton(r, "", "normal", 118, 22)
        r.btn:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.btn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tipText or "", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        r.btn:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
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

    f:SetScript("OnHide", function()
        ns.Options.CancelCapture()
        ReleaseIcons()
        draft, target = nil, nil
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
    LoadIcons()
    win.search:SetText("")
    Filter("")
    win:Show()
    win:Raise()
    win.scroll:SetVerticalScroll(0)
    Repaint()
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
    local fly, f = t.fly, t.f
    if ns.Layout.rt.fly[f] ~= fly then IconWindow.Close(); return end   -- 開著的期間重排過
    if d.restore then ns.HostOverlay.RestoreFirst(f) end
    local ops = IconWindow.Commit(fly, d)
    IconWindow.Close()
    if ops.useEntry then ns.HostOverlay.UseEntry(f, ops.useEntry) end
    if ops.layout then ns.Layout.One(f) else ns.HostOverlay.Paint(f) end
end

-- 宿主右鍵（片段 OnHostMenu）：脫戰開視窗；戰鬥中不開（DESIGN §6.1）
ns.OnStart("ui", function()
    ns.Root.On("OnHostMenu", function(f)
        if InCombatLockdown() then return end
        -- 回呼跑在片段中途：延一幀再開（離開暴雪的點擊派送）
        ns.Layout.Later(IconWindow.Open, f)
    end)
end)
