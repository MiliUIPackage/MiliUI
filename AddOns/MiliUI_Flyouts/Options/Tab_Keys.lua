------------------------------------------------------------
-- 「按鍵」分頁：12 個格位鍵＋每個掛在列上的 flyout 展開成各顆圖示自己的鍵（對照表 §8.2、DESIGN §6.2）
--
-- 格位鍵存設定檔（profile.spotKeys），**不寫遊戲綁定**（決策 D4）：只在選單開著時以優先覆蓋綁定存在，
-- 平常的 1／2／3 完全不受影響——所以不必像同類做法那樣提醒「這個鍵原本綁著什麼」。
--
-- 按鍵擷取（Options.CaptureKey，圖示視窗也用）：照 MiliUI_Focus 的 BuildHotkeyRow ——
--   一個蓋滿畫面的專用覆蓋層 Show／Hide，**不在按鈕上開關 EnableKeyboard／SetPropagateKeyboardInput**
--   （.claude/notes/wow-keyboard-capture-blocks-bindings.md：任何一個吃鍵盤又不轉發的框顯示著，全遊戲快捷鍵都會失效；
--   擷取狀態卡住的症狀是「ESC 關不掉視窗」）。隱藏普通框永遠合法，所以卡不住。
--   可設：鍵盤鍵＋修飾鍵、滑鼠第 3 鍵以上、滾輪；單獨的修飾鍵不算；ESC／滑鼠左右鍵＝取消；Backspace／Delete＝還原；
--   進戰鬥（PLAYER_REGEN_DISABLED）同步取消。判斷在 Keys.Capture（★純函式，Keys_test）。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options
local Keys, Model = ns.Keys, ns.Model

------------------------------------------------------------
-- 擷取覆蓋層（全插件一個）
------------------------------------------------------------
local capture, onDone, onEnd

local function StopCapture()
    if capture and capture:IsShown() then capture:Hide() end
end

local function Finish(result)
    local cb, endCb = onDone, onEnd
    onDone, onEnd = nil, nil
    StopCapture()
    if result ~= "cancel" and cb then xpcall(cb, ns.ReportError, result) end
    if endCb then xpcall(endCb, ns.ReportError) end
end

local function Feed(input)
    local r = Keys.Capture(input, IsAltKeyDown(), IsControlKeyDown(), IsShiftKeyDown(), IsMetaKeyDown and IsMetaKeyDown())
    if r == nil then return end
    Finish(r)
end

local function EnsureCapture()
    if capture then return capture end
    capture = CreateFrame("Frame", nil, UIParent)
    capture:SetFrameStrata("FULLSCREEN_DIALOG")
    capture:SetFrameLevel(400)
    capture:SetAllPoints(UIParent)
    capture:EnableMouse(true)
    capture:EnableMouseWheel(true)
    capture:EnableKeyboard(true)
    capture:Hide()
    local dim = capture:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.25)
    local hint = capture:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(W.fontTitle)
    hint:SetPoint("TOP", 0, -120)
    hint:SetTextColor(1, 0.88, 0.04)
    capture.hint = hint
    capture:SetScript("OnShow", function(self)
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
    end)
    capture:SetScript("OnKeyDown", function(_, key) Feed(key) end)
    capture:SetScript("OnMouseDown", function(_, button) Feed(button) end)
    capture:SetScript("OnMouseWheel", function(_, delta) Feed(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    -- 進戰鬥：同步收掉（戰鬥中還原不了轉發設定，先把框藏起來；隱藏永遠合法）
    capture:RegisterEvent("PLAYER_REGEN_DISABLED")
    capture:SetScript("OnEvent", function() Finish("cancel") end)
    capture:SetScript("OnHide", function() if onDone then Finish("cancel") end end)
    return capture
end

-- prompt：覆蓋層上那一句；done(key|"clear")；ended()：不論結果都叫（重畫按鈕）
function Options.CaptureKey(prompt, done, ended)
    if InCombatLockdown() then ns.Print(L["Can't change settings during combat"]); return false end
    if onDone then Finish("cancel") end
    EnsureCapture()
    onDone, onEnd = done, ended
    capture.hint:SetText((prompt and (prompt .. "\n") or "") .. L["Press a key, mouse button or wheel. Esc cancels, Backspace resets."])
    capture:Show()
    return true
end

function Options.CancelCapture()
    if onDone then Finish("cancel") else StopCapture() end
end

-- 測試用（擷取中的狀態）
function Options.Capturing()
    return capture ~= nil and capture:IsShown()
end

------------------------------------------------------------
-- 鍵的顯示
------------------------------------------------------------
local function KeyText(key)
    return ns.Display.KeyText(key)
end
Options.KeyText = KeyText

------------------------------------------------------------
-- 分頁（手刻版面：flyout 與圖示的數量會變，表單引擎的固定列不合用）
------------------------------------------------------------
local tab, scroll, content
local rows, groups = {}, {}
local ROW_H, GROUP_H = 26, 30
local LABEL_W = ns.WidgetsEnv.LABEL_W or 148

local function Spot(i)
    local sk = ns.profile and ns.profile.spotKeys
    return sk and sk[i] or nil
end

local function SetSpot(i, key)
    local p = ns.profile
    if not p or InCombatLockdown() then return end
    p.spotKeys = p.spotKeys or {}
    for j = 1, Model.MAX do p.spotKeys[j] = p.spotKeys[j] or false end
    p.spotKeys[i] = key or false
    -- 同一個鍵不給兩格：別格明設的同一個鍵讓出來（那格退回預設）
    if key then
        for j = 1, Model.MAX do
            if j ~= i and p.spotKeys[j] == key then p.spotKeys[j] = false end
        end
    end
    local any = false
    for j = 1, Model.MAX do
        if p.spotKeys[j] == false then p.spotKeys[j] = nil end
        if p.spotKeys[j] then any = true end
    end
    if not any then p.spotKeys = nil end
    ns.Layout.All("keys")
end

local function SetOwn(fly, orig, key)
    ns.Layout.Edit(fly, function() Model.SetKey(fly, orig, key) end, { reason = "keys" })
end

local Refresh

local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, content)
    r:SetHeight(ROW_H)
    -- 圖示放最左、名稱欄比標準標籤欄寬 40（長的法術／物品名常被截斷）；被截斷時滑過那一欄顯示全名（審查 外觀 二-12）
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.label = r:CreateFontString(nil, "OVERLAY")
    r.label:SetFontObject(W.fontNormal)
    r.label:SetJustifyH("LEFT")
    r.label:SetWordWrap(false)
    r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.label:SetWidth(LABEL_W + 40 - 30)
    local hit = CreateFrame("Frame", nil, r)
    hit:SetAllPoints(r.label)
    hit:SetScript("OnEnter", function(self)
        if not (r.label.IsTruncated and r.label:IsTruncated()) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        ns.TipText(GameTooltip, r.label:GetText(), 1, 1, 1)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    r.btn = W.CreateButton(r, "", "normal", 170, 22)
    r.btn:SetPoint("LEFT", r, "LEFT", LABEL_W + 52, 0)
    r.btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.reset = W.CreateButton(r, "", "normal", 90, 22)
    r.reset:SetPoint("LEFT", r.btn, "RIGHT", 6, 0)
    r.note = r:CreateFontString(nil, "OVERLAY")
    r.note:SetFontObject(W.fontSmall)
    r.note:SetPoint("LEFT", r.reset, "RIGHT", 8, 0)
    r.note:SetPoint("RIGHT", r, "RIGHT", -6, 0)
    r.note:SetJustifyH("LEFT")
    r.note:SetWordWrap(false)
    rows[i] = r
    return r
end

local function Group(i)
    local g = groups[i]
    if g then return g end
    g = CreateFrame("Frame", nil, content)
    g:SetHeight(GROUP_H)
    g.title = W.CreateGroupLabel(g, "")
    g.title:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 8, 4)
    groups[i] = g
    return g
end

local function Paragraph(key)
    local fs = content[key]
    if fs then return fs end
    fs = content:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontSmall)
    fs:SetJustifyH("LEFT")
    fs:SetWidth(Options.FORM_W - 40)
    content[key] = fs
    return fs
end

-- 一列鍵：current＝目前（自己的／明設的）；shown＝顯示的鍵（沒有自己的就是格位鍵）；
-- set(key|nil)；resetText；fallback＝灰字說明
local function FillRow(r, label, icon, current, shown, set, resetText, fallback, locked)
    r.label:SetText(label)
    if icon then r.icon:SetTexture(icon); r.icon:Show() else r.icon:Hide() end
    local peace = not InCombatLockdown()
    local text
    if current then text = KeyText(current)
    elseif shown then text = "|cff999999" .. KeyText(shown) .. "|r"
    else text = "|cff808080" .. L["None"] .. "|r" end
    r.btn:SetText(text)
    r.btn:SetEnabled(peace and not locked)
    r.reset:SetText(resetText)
    W.FitButton(r.reset, 90, 22)
    r.reset:SetEnabled(peace and not locked and current ~= nil)
    r.note:SetText(fallback or "")
    r.btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then set(nil); return end
        r.btn:SetText("|cffffe00a" .. L["Press a key"] .. "|r")
        Options.CaptureKey(label, function(key)
            if key == "clear" then set(nil) else set(key) end
        end, function() Refresh() end)
    end)
    r.reset:SetScript("OnClick", function() set(nil) end)
end

function Refresh()
    if not (tab and tab:IsShown()) then return end
    local p = ns.profile
    if not p then return end
    local y, nr, ng = -4, 0, 0
    local function place(frame, h)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        frame:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
        frame:Show()
        y = y - h
    end
    local function text(key, s)
        local fs = Paragraph(key)
        fs:SetText(s)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", 20, y - 2)
        fs:Show()
        y = y - fs:GetStringHeight() - 10
    end

    -- 格位鍵
    ng = ng + 1
    local g = Group(ng)
    g.title:SetText(L["Pick keys"])
    place(g, GROUP_H)
    text("p1", L["While a menu is open, these keys pick the 1st, 2nd, 3rd... icon. They only exist while the menu is open, so your action bar keys are never taken. Right-click a key to put the default back."])
    for i = 1, Model.MAX do
        nr = nr + 1
        local r = Row(nr)
        FillRow(r, L["Icon %d"]:format(i), nil, Spot(i), Keys.DEFAULT[i],
            function(key) SetSpot(i, key) end, L["Default"], nil)
        place(r, ROW_H)
    end

    -- 每個 flyout（沒掛著的也列：德魯伊人形時的貓形態那頁、換專精暫時失聯的，鍵照樣能先設好；審查 1-12）
    y = y - 8
    local rt = ns.Layout.rt
    local any = false
    for f = 1, rt.nfly do
        local fly = rt.fly[f]
        local host = ns.Root.Get("host" .. f)
        if fly then
            any = true
            ng = ng + 1
            g = Group(ng)
            local title = (type(fly.name) == "string" and fly.name) or (fly.auto and ns.Auto.Name(fly.auto)) or ns.Actions.Name(fly.main) or "?"
            local ok = pcall(g.title.SetText, g.title, title)
            if not ok then g.title:SetText("?") end
            if not host then
                local why = rt.why[f]
                local note = (why == "asleep") and L["(on another action bar page)"] or L["(not on your action bars)"]
                g.title:SetText((g.title:GetText() or "?") .. "  |cff999999" .. note .. "|r")
            end
            place(g, GROUP_H)
            local vis = rt.vis[f] or {}
            for i, orig in ipairs(vis) do
                local e = fly.entries[orig]
                if e then
                    nr = nr + 1
                    local r = Row(nr)
                    local shown = ns.Root.Get("ek" .. f .. "_" .. i)
                    local name = ns.Actions.Name(e)
                    local label = (type(name) == "string" and not ns.Secret.IsSecret(name)) and name or L["Icon %d"]:format(i)
                    FillRow(r, label, ns.Actions.Icon(e), not fly.auto and e.key or nil, shown,
                        function(key) SetOwn(fly, orig, key) end, L["Clear"],
                        (not fly.auto and not e.key) and L["Uses the default key"] or (fly.auto and L["Fixed order"] or nil),
                        fly.auto ~= nil)
                    place(r, ROW_H)
                end
            end
        end
    end
    if not any then text("p2", L["Your flyouts are listed here, one row per icon, so each icon can have its own key."]) end
    if content.p2 and any then content.p2:Hide() end
    for i = nr + 1, #rows do rows[i]:Hide() end
    for i = ng + 1, #groups do groups[i]:Hide() end
    content:SetHeight(-y + 10)
    scroll:SetContentHeight(-y + 10)
end

local function Init()
    if tab then return end
    tab, scroll = Options.MakeFormTab(L["Keys"])
    content = CreateFrame("Frame", nil, scroll.child)
    content:SetPoint("TOPLEFT")
    content:SetSize(Options.FORM_W, 1)
    Options.Refreshers({ function() Refresh() end })
end

ns.RegisterCallback("ShowOptionsTab", "keysTab", function(id)
    if id ~= "keys" then
        if tab then tab:Hide() end
        StopCapture()
        return
    end
    Init()
    tab:Show()
    Refresh()
end)
ns.RegisterCallback("OptionsHidden", "keysTab", function() StopCapture() end)
ns.RegisterCallback("OptionsLaid", "keysTab", function() Refresh() end)
