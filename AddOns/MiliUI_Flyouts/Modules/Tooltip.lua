------------------------------------------------------------
-- 提示（對照表 §5「提示」三列）
--
--   圖示   滑到選單裡的圖示：各種類對應的原生提示（Actions.Tooltip：法術含等級副標、玩具、坐騎、寵物、套裝、
--          巨集＝它代表的法術或物品）＋底部灰字提示行（可關：帳號層 db.hints）。
--          游標上有東西、正在拖圖示／預覽／轉向時不出（擋路又沒用）；快速鍵位綁定模式換成「按一個鍵」的說明。
--   宿主   接在遊戲的動作提示之後：依 fly.tipMode 改寫（"name" 只顯示名稱／"text" 名稱＋自訂文字／nil 技能本身，
--          宿主疊著「上次用的」時換成那一顆的提示），底部加灰字提示行。
--
-- ⚠ 宿主提示的掛法（決策 A3-6）：只有一個 `hooksecurefunc(GameTooltip, "SetAction")` 後掛勾。
--   * 暴雪自己的快捷列提示走 SetAction（ActionBarActionButtonMixin:SetTooltip，UpdateTooltip 每 0.2 秒重跑同一條），
--     後掛勾跑在原函式之後、自己的不安全執行裡，不會把 taint 帶回暴雪的呼叫端（.claude/notes/project-miliui-tooltip.md 的接觸面規矩）。
--   * 不掛 TooltipDataProcessor 的 post-call：那條在 ProcessInfo 中途（行還沒排版完、別家的行還沒加），
--     要「整份改寫」就得在中途 ClearLines，跟套組的提示插件搶同一個時間點。
--   * 不寫暴雪按鈕或提示框的欄位、不 SetScript；判斷「這是不是我們的宿主」只比對 GetOwner() 跟我們記下的框（不讀宿主）。
--   * 套組的提示插件若把提示畫成自己的面板：它在下一幀對帳時會把我們加的行收進「其他」區（不會掉）。
--
-- 公開函式
--   ★純函式（Tests/Edit_test.lua）：
--   Tooltip.Hints(o) → { 行… }       o = { auto, locked, mod（顯示用的修飾鍵名）, last（拿掉會解散）}
--   Tooltip.HostHints(combat) → { 行… }
--   Tooltip.Anchor(side, run, rightHalf) → "ANCHOR_*"
--   遊戲端：
--   Tooltip.Entry(e)        顯示第 e 顆的提示（OnEnter 叫；KeybindMode 換說明時也叫）
--   Tooltip.Host(tip, f)    改寫宿主提示（SetAction 後掛勾叫）
------------------------------------------------------------
local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local A, Root, Layout = ns.Actions, ns.Root, ns.Layout
local L = ns.L
local GREY = 0.6

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function Tooltip.Hints(o)
    local out = {}
    if o.auto then
        out[1] = L["This flyout fills itself."]
        return out
    end
    if o.locked and o.mod then
        out[1] = L["%s-drag to move it. Drag it off the menu to remove it."]:format(o.mod)
    else
        out[1] = L["Drag to move it. Drag it off the menu to remove it."]
    end
    if o.last then out[#out + 1] = L["Removing this one ends the flyout."] end
    return out
end

function Tooltip.HostHints(combat)
    local out = {}
    if not combat then out[1] = L["Right-click: icon, name and tooltip."] end
    out[#out + 1] = L["Hints can be turned off in /mfly."]
    return out
end

-- 提示放在不擋住其他圖示的那一側：橫排放上下（選單在宿主下方就往下），直排放左右（螢幕右半往左）
function Tooltip.Anchor(side, run, rightHalf)
    if run == "LEFT" or run == "RIGHT" then
        return side == "BOTTOM" and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
    end
    return rightHalf and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

------------------------------------------------------------
-- 遊戲端：圖示
------------------------------------------------------------
local function Busy()
    return A.CursorKind() ~= nil
        or (ns.Move and ns.Move.Active()) or (ns.Drop and ns.Drop.Active()) or (ns.Turn and ns.Turn.Active())
end

local function ModName(mod)
    local t = _G[(mod or "SHIFT") .. "_KEY_TEXT"]
    return type(t) == "string" and t or mod
end

local function AddGrey(tip, lines)
    for i = 1, #lines do tip:AddLine(lines[i], GREY, GREY, GREY, true) end
end

function Tooltip.Entry(e)
    if not (e and e:IsVisible() and e.mfEntry) then return end
    if ns.KeybindMode and ns.KeybindMode.Active() then
        ns.KeybindMode.EntryTip(e)
        return
    end
    if Busy() then return end
    local f, i = e:GetAttribute("fly"), e:GetAttribute("idx")
    local x = e:GetCenter()
    local es, us = e:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local right = x and es and us and us > 0 and (x * es / us) > UIParent:GetWidth() / 2
    GameTooltip:SetOwner(e, Tooltip.Anchor(Root.Get("side" .. f), Root.Get("run" .. f), right))
    A.Tooltip(GameTooltip, e.mfEntry)
    if ns.db and ns.db.hints then
        local n = Root.Get("count" .. f) or 0
        AddGrey(GameTooltip, Tooltip.Hints({
            auto = Root.Get("auto" .. f) and true or false,
            -- 蓄力法術（喚能師）按下就開始施放，要按住拿起修飾鍵才拖得動（決策 R1-6）：提示照「鎖定快捷列」那句寫
            locked = (Root.Get("barslocked") or e:GetAttribute("pressAndHoldAction")) and true or false,
            mod = ModName(ns.Bars.PickupModifier()),
            last = n <= 2 and i ~= nil,
        }))
    end
    GameTooltip:Show()
end

local function Leave(e)
    if GameTooltip:IsOwned(e) then GameTooltip:Hide() end
end

------------------------------------------------------------
-- 遊戲端：宿主
------------------------------------------------------------
local hostFrame = {}       -- [暴雪按鈕] = f（OnHome／OnUnhome 維護；只比對，不讀它）

local function SafeAdd(tip, text, r, g, b, wrap)
    if text == nil then return end
    pcall(tip.AddLine, tip, text, r, g, b, wrap)
end

function Tooltip.Host(tip, f)
    local fly = Layout.rt.fly[f]
    if not fly then return end
    local label = type(fly.name) == "string" and fly.name ~= "" and fly.name or nil
    local mode = fly.tipMode
    if mode == "name" then
        if not label then tip:Hide(); return end
        tip:ClearLines()
        SafeAdd(tip, label, 1, 1, 1)
    elseif mode == "text" then
        tip:ClearLines()
        SafeAdd(tip, label or A.Name(fly.main), 1, 1, 1)
        if type(fly.tip) == "string" and fly.tip ~= "" then SafeAdd(tip, fly.tip, 1, 0.82, 0, true) end
    else
        -- ⚠ 不寫成 `HostOverlay and HostOverlay.Shown(f)`：and 會把第二個回傳值截掉（.claude/notes/wow-lua-and-or-pitfalls.md）
        local kind, what
        if ns.HostOverlay then kind, what = ns.HostOverlay.Shown(f) end
        if (kind == "last" or kind == "entry") and type(what) == "table" then A.Tooltip(tip, what) end
    end
    -- 自動 flyout 空了：宿主那支巨集本身什麼都不做，講明為什麼是灰的
    if fly.auto and ns.HostOverlay and ns.HostOverlay.Shown(f) == "empty" and ns.Auto then
        if mode ~= "name" and mode ~= "text" then
            tip:ClearLines()
            SafeAdd(tip, label or ns.Auto.Name(fly.auto), 1, 1, 1)
        end
        SafeAdd(tip, ns.Auto.EmptyText(fly.auto), 1, 0.4, 0.4, true)
    end
    if ns.db and ns.db.hints then AddGrey(tip, Tooltip.HostHints(InCombatLockdown())) end
    tip:Show()
end

local hooked = false
local function HookHost()
    if hooked or not (GameTooltip and hooksecurefunc) then return end
    hooked = true
    hooksecurefunc(GameTooltip, "SetAction", function(tip)
        if ns.dormant then return end
        local f = hostFrame[tip:GetOwner()]
        -- 宿主上的疊圖蓋住了它自己的滑過亮：暴雪的按鈕滑過時叫 SetAction，這裡順手點亮我們的（先點亮，
        -- Tooltip.Host 若把提示框藏起來，OnHide 會再熄掉）
        if ns.HostOverlay and ns.HostOverlay.SetHover then ns.HostOverlay.SetHover(f) end
        if f then
            local ok, err = pcall(Tooltip.Host, tip, f)
            if not ok and ns.DEBUG then ns.Debug("host tooltip: " .. tostring(err)) end
        end
    end)
    if GameTooltip.HookScript then
        GameTooltip:HookScript("OnHide", function()
            if ns.HostOverlay and ns.HostOverlay.SetHover then ns.HostOverlay.SetHover(nil) end
        end)
    end
end

------------------------------------------------------------
-- 掛
------------------------------------------------------------
ns.RegisterCallback("FramesCreated", "Tooltip", function(_, set)
    for i = 1, ns.Model.MAX do
        local e = set.entries[i]
        e:HookScript("OnEnter", Tooltip.Entry)
        e:HookScript("OnLeave", Leave)
    end
end)

ns.OnStart("ui", function()
    HookHost()
    Root.On("OnHome", function(f, name)
        local b = name and _G[name]
        if not b then return end
        for frame, g in pairs(hostFrame) do
            if g == f then hostFrame[frame] = nil end
        end
        hostFrame[b] = f
    end)
    Root.On("OnUnhome", function(f, name)
        local b = name and _G[name]
        if b and hostFrame[b] == f then hostFrame[b] = nil end
    end)
    -- 已經掛上的（ui 階段比第一次佈置晚）
    for f, name in pairs(Layout.rt.host) do
        local b = _G[name]
        if b then hostFrame[b] = f end
    end
end)
