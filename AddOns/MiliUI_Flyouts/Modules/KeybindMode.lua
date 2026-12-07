------------------------------------------------------------
-- 暴雪「快速鍵位綁定模式」整合（對照表 §8.3、地雷 28／29／30）
--
--   模式開著、脫戰：
--     滑到宿主 → 它的選單自動打開（才滑得到裡面的圖示）
--     滑到圖示上按一個鍵 → 設成這顆自己的鍵（帶當下的修飾鍵）；Backspace／Delete＝還原成格位鍵
--     滑鼠側鍵、中鍵直接按在圖示上也算；滾輪：模式期間圖示暫時接滾輪
--     左右鍵以外的滑鼠鍵按在宿主上 → 交還給遊戲（那是在設宿主自己的鍵；片段看 binding 屬性）
--   模式的「取消」→ 這次在模式裡改過的鍵全部還原（第一次改某個 flyout 前先快照）；「確定」保留
--   進戰鬥或模式關閉時解除
--
-- 怎麼收到按鍵（決策 A3-7）：模式期間鍵盤在暴雪的 QuickKeybindFrame 手上（DIALOG strata、吃鍵盤、不轉發），
-- 而它的 OnKeyDown 在滑鼠不在快捷列按鈕上時什麼都不綁（KeybindListener 沒在聽 → ProcessInput 直接回 false）。
-- 所以只要在它的 OnKeyDown **後面** HookScript 一個，滑鼠在我們的圖示上就把那個鍵記成這顆的鍵：
--   * 不自己開鍵盤擷取（不 EnableKeyboard、不碰 SetPropagateKeyboardInput；.claude/notes/wow-keyboard-capture-blocks-bindings.md）
--   * 不寫暴雪框的欄位；取消用 hooksecurefunc(QuickKeybindFrame, "CancelBinding")（取消鈕與 ESC 都走它）
--   * 模式開關聽 EventRegistry 的 QuickKeybindFrame.QuickKeybindModeEnabled／Disabled
-- 宿主「滑過就開」靠模式期間 0.1 秒的 Metro 問 IsMouseOver（不掛暴雪按鈕的 OnEnter）。
--
-- 公開函式
--   ★純函式（Tests/Edit_test.lua）：
--   KeybindMode.Compose(input, alt, ctrl, shift, meta) → 鍵名 | "clear" | nil
--   KeybindMode.Snapshot(snap, fly)         第一次改這個 flyout 前記下每顆的鍵
--   KeybindMode.Restore(snap) → n           還原（回傳還原了幾個 flyout）
--   遊戲端：
--   KeybindMode.Active() → bool；KeybindMode.EntryTip(e)；KeybindMode.Key(input)
------------------------------------------------------------
local _, ns = ...

local KeybindMode = {}
ns.KeybindMode = KeybindMode

local Keys, Model, Root, Frames, Layout = ns.Keys, ns.Model, ns.Root, ns.Frames, ns.Layout
local L = ns.L

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
local MOUSE = { MiddleButton = "BUTTON3", LeftButton = false, RightButton = false }

function KeybindMode.Compose(input, alt, ctrl, shift, meta)
    if type(input) ~= "string" or input == "" then return nil end
    if input == "ESCAPE" then return nil end           -- 遊戲自己拿去取消模式
    local base = input
    if MOUSE[input] ~= nil then
        base = MOUSE[input]
        if not base then return nil end
    else
        local n = input:match("^Button(%d+)$")
        if n then base = "BUTTON" .. n end
    end
    if (base == "BACKSPACE" or base == "DELETE") and not (alt or ctrl or shift or meta) then return "clear" end
    local prefix = (alt and "ALT-" or "") .. (ctrl and "CTRL-" or "") .. (shift and "SHIFT-" or "") .. (meta and "META-" or "")
    return Keys.Normalize(prefix .. base)
end

function KeybindMode.Snapshot(snap, fly)
    if snap[fly] then return false end
    local rec = { entries = {}, keys = {} }
    for i, e in ipairs(fly.entries) do
        rec.entries[i] = e
        rec.keys[i] = e.key or false
    end
    snap[fly] = rec
    return true
end

function KeybindMode.Restore(snap)
    local n = 0
    for _, rec in pairs(snap) do
        for i, e in ipairs(rec.entries) do
            e.key = rec.keys[i] or nil
        end
        n = n + 1
    end
    return n
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
local on, cancelled = false, false
local snap = {}
local hovered
local poll = ns.Metro.New(0.1, ns.ReportError)
local ev = CreateFrame("Frame")

function KeybindMode.Active() return on and not InCombatLockdown() end

local function EntryOf(e)
    local f, i = e:GetAttribute("fly"), e:GetAttribute("idx")
    local rt = Layout.rt
    local fly = f and rt.fly[f]
    local orig = fly and (rt.vis[f] or {})[i]
    return f, fly, orig
end

function KeybindMode.EntryTip(e)
    hovered = e
    local f, fly, orig = EntryOf(e)
    if not (fly and orig) then return end
    local entry = fly.entries[orig]
    GameTooltip:SetOwner(e, "ANCHOR_RIGHT")
    local name = ns.Actions.Name(entry)
    if name == nil or not pcall(GameTooltip.SetText, GameTooltip, name, 1, 1, 1) then GameTooltip:SetText(" ") end
    local key = Root.Get("ek" .. f .. "_" .. (e:GetAttribute("idx") or 0))
    if key then
        local text = ns.Display.KeyText(key)
        if entry.key then
            GameTooltip:AddLine(L["Own key: %s"]:format(text), 0.4, 1, 0.4)
        else
            GameTooltip:AddLine(L["Slot key: %s"]:format(text), 0.8, 0.8, 0.8)
        end
    end
    if fly.auto then
        GameTooltip:AddLine(L["Keys in this flyout follow the slot."], 1, 0.82, 0, true)
    else
        GameTooltip:AddLine(L["Press a key to give this icon its own key."], 1, 0.82, 0, true)
        GameTooltip:AddLine(L["Backspace or Delete goes back to the slot key."], 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function Assign(e, key)
    local f, fly, orig = EntryOf(e)
    if not (fly and orig) or fly.auto then return end
    if (fly.entries[orig].key or nil) == key then return end
    KeybindMode.Snapshot(snap, fly)
    Model.SetKey(fly, orig, key)
    Layout.One(f)
    if GameTooltip:IsOwned(e) then KeybindMode.EntryTip(e) end
end

function KeybindMode.Key(input)
    if not on or InCombatLockdown() then return end
    local e = hovered
    if not (e and e:IsVisible() and e:IsMouseOver()) then return end
    local key = KeybindMode.Compose(input, IsAltKeyDown and IsAltKeyDown(), IsControlKeyDown and IsControlKeyDown(),
        IsShiftKeyDown and IsShiftKeyDown(), IsMetaKeyDown and IsMetaKeyDown())
    if not key then return end
    Assign(e, key ~= "clear" and key or nil)
end

-- 滑過宿主就開它的選單（模式期間才有這個輪詢）
local function Tick()
    if not on or InCombatLockdown() then return end
    local rt = Layout.rt
    local open = Root.Get("open")
    for f = 1, rt.nfly do
        local name = rt.host[f]
        local b = name and _G[name]
        if b and f ~= open and b:IsMouseOver() then
            Root.Sub("show", f)
            return
        end
    end
end

local function Wheel(self, delta)
    if on and self:IsMouseOver() then
        hovered = self
        KeybindMode.Key(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end
end

local function SetWheel(enable)
    if InCombatLockdown() then return end
    for f = 1, Frames.count do
        local set = Frames.Get(f)
        if set then
            for i = 1, Model.MAX do
                local e = set.entries[i]
                e:EnableMouseWheel(enable)
                e:SetScript("OnMouseWheel", enable and Wheel or nil)
            end
        end
    end
end

local function Start()
    if InCombatLockdown() then return end
    poll.Add("keybind", 0.1, Tick)
    ev:RegisterEvent("GLOBAL_MOUSE_DOWN")
    Root.Set("binding", true)
    SetWheel(true)
end

local function Stop()
    poll.Remove("keybind")
    ev:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    hovered = nil
    if not InCombatLockdown() then
        Root.Set("binding", nil)
        SetWheel(false)
    end
end

local hooked = false
local function Hook()
    local q = QuickKeybindFrame
    if hooked or not q then return end
    hooked = true
    q:HookScript("OnKeyDown", function(_, key) KeybindMode.Key(key) end)
    if q.CancelBinding then hooksecurefunc(q, "CancelBinding", function() cancelled = true end) end
end

local function OnEnabled()
    on, cancelled = true, false
    wipe(snap)
    Hook()
    Start()
end

local function OnDisabled()
    on = false
    Stop()
    if cancelled and next(snap) then
        KeybindMode.Restore(snap)
        if not InCombatLockdown() then Layout.All("keybind") else Root.Guard("layout", function() Layout.All("keybind") end) end
    end
    wipe(snap)
end

ev:SetScript("OnEvent", function(_, event, button)
    if event == "GLOBAL_MOUSE_DOWN" then KeybindMode.Key(button) end
end)

ns.RegisterCallback("FramesCreated", "KeybindMode", function(_, set)
    for i = 1, Model.MAX do
        set.entries[i]:HookScript("OnLeave", function(self) if hovered == self then hovered = nil end end)
    end
    if on then SetWheel(true) end
end)

-- 進戰鬥：滾輪接手要在鎖定前收掉（之後動不了保護框）；模式本身是暴雪的，戰鬥後還開著就接回來
ns.RegisterCallback("CombatStarting", "KeybindMode", function() if on then Stop() end end)
ns.RegisterCallback("CombatEnded", "KeybindMode", function() if on then Start() end end)

ns.OnStart("ui", function()
    if not (EventRegistry and EventRegistry.RegisterCallback) then return end
    EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled", OnEnabled, KeybindMode)
    EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled", OnDisabled, KeybindMode)
end)
