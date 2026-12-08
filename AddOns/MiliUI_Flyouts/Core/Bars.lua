------------------------------------------------------------
-- 宿主名單與快捷列的事實
--
-- 只支援暴雪內建的八條快捷列（使用者拍板 U4、決策 D5）：明確名單＋存在性檢查，
-- 不走訪所有框架找按鈕、不掃上千個鍵組合 —— 那是同類做法最大的兩個成本。
--
-- ⚠ 對暴雪按鈕**只讀不寫**：不寫欄位、不 SetAttribute、不用 P.Size／P.Point
--   （.claude/notes/wow-121-addon-code-in-secure-stack.md 入口 5）。
-- ⚠ 戰鬥中不讀宿主（12.2 的 DenyTaintedAccessInCombatLockdown 可能拒絕）：
--   會讀按鈕的函式在戰鬥中回 nil，呼叫端改用片段經 CallMethod 傳來的資料。
--
-- 公開函式（DESIGN.md §3.5 有同一份摘要）
--   Bars.LIST                        { { prefix, command, paged? }, … } 八條列
--   Bars.N                           每條 12 顆
--   Bars.Each(fn)                    fn(button, name, bar, index)；只走訪存在的按鈕
--   Bars.Info(name) → bar, index     名字不在名單上回 nil
--   Bars.IsPaged(name) → bool        主快捷列（會換頁的那 12 顆）
--   Bars.Slot(button) → slot|nil     按鈕目前對應的動作格（戰鬥中 nil）
--   Bars.AbsoluteSlot(page, index)   (page-1)*12 + index（測試用：片段的 page 子程序照抄同一條算式）
--   Bars.SplitSlot(slot) → page, index
--   Bars.PageFor(s) → page           純函式：s = { vehicle, override, temp, bonus, page }（各自是 index 或 nil）
--        順序：載具列 → 覆蓋列 → 暫時變形列 → 額外列（只在第 1 頁）→ 一般頁碼（片段裡照抄同一套）
--   Bars.CurrentPage() → page        用遊戲 API 組 s 再 PageFor
--   Bars.HostKeys(name) → { 鍵… }    宿主的快捷鍵（GetBindingKey(指令) ＋ CLICK 名字:LeftButton），已正規化、去重
--   Bars.KeysOf(…) → { 鍵… }         同上，但吃呼叫端已經拿到的 GetBindingKey 原始回傳（佈置時同一批指令不查兩遍）
--   Bars.Classify(neighbors) → vertical|nil   純函式：neighbors = { { dx, dy, shown }, … }（相對宿主中心，近的排前面）
--   Bars.IsVertical(button) → bool   直列？（鄰居全藏著就用藏著的；都沒有看父框長寬）
--   Bars.Center(button) → x, y, w, h 宿主中心與尺寸，UIParent 座標；秘密或拿不到回 nil
--   Bars.Locked() → bool             遊戲的「鎖定快捷列」
--   Bars.PickupModifier() → "SHIFT"|…   鎖定時拖圖示要按的修飾鍵
------------------------------------------------------------
local _, ns = ...

local Bars = {}
ns.Bars = Bars

local Secret = ns.Secret
local PlainNum, SafeCall = Secret.PlainNumber, Secret.SafeCall
local type, ipairs, select, abs, floor = type, ipairs, select, math.abs, math.floor
local match, sub = string.match, string.sub

Bars.N = 12

-- 名字與綁定指令出自暴雪 Blizzard_ActionBar/Shared/MultiActionBars.xml 的 commandNamePrefix
-- （⚠ 右邊那條是 3、左邊那條是 4，不是照畫面順序）
Bars.LIST = {
    { prefix = "ActionButton",             command = "ACTIONBUTTON", paged = true },
    { prefix = "MultiBarBottomLeftButton",  command = "MULTIACTIONBAR1BUTTON" },
    { prefix = "MultiBarBottomRightButton", command = "MULTIACTIONBAR2BUTTON" },
    { prefix = "MultiBarRightButton",       command = "MULTIACTIONBAR3BUTTON" },
    { prefix = "MultiBarLeftButton",        command = "MULTIACTIONBAR4BUTTON" },
    { prefix = "MultiBar5Button",           command = "MULTIACTIONBAR5BUTTON" },
    { prefix = "MultiBar6Button",           command = "MULTIACTIONBAR6BUTTON" },
    { prefix = "MultiBar7Button",           command = "MULTIACTIONBAR7BUTTON" },
}

function Bars.Info(name)
    if type(name) ~= "string" then return end
    for _, bar in ipairs(Bars.LIST) do
        local p = bar.prefix
        if sub(name, 1, #p) == p then
            local idx = tonumber(match(sub(name, #p + 1), "^(%d+)$"))
            if idx and idx >= 1 and idx <= Bars.N then return bar, idx end
        end
    end
end

function Bars.IsPaged(name)
    local bar = Bars.Info(name)
    return bar ~= nil and bar.paged == true
end

function Bars.Each(fn)
    for _, bar in ipairs(Bars.LIST) do
        for i = 1, Bars.N do
            local name = bar.prefix .. i
            local b = _G[name]
            if b then fn(b, name, bar, i) end
        end
    end
end

function Bars.Slot(button)
    if InCombatLockdown() or not button then return end
    local slot
    if type(button.CalculateAction) == "function" then
        slot = SafeCall(button.CalculateAction, button)
    end
    return PlainNum(slot) or PlainNum(button.action)
end

function Bars.AbsoluteSlot(page, index)
    return (page - 1) * Bars.N + index
end

function Bars.SplitSlot(slot)
    local page = floor((slot - 1) / Bars.N) + 1
    return page, slot - (page - 1) * Bars.N
end

function Bars.PageFor(s)
    if s.vehicle then return s.vehicle end
    if s.override then return s.override end
    if s.temp then return s.temp end
    if s.bonus and (s.page or 1) == 1 then return s.bonus end
    return s.page or 1
end

function Bars.CurrentPage()
    local AB = C_ActionBar
    if type(AB) ~= "table" then return 1 end
    local function q(has, idx)
        if type(AB[has]) == "function" and SafeCall(AB[has]) == true and type(AB[idx]) == "function" then
            return PlainNum((SafeCall(AB[idx])))
        end
    end
    local bonus
    if type(AB.HasBonusActionBar) == "function" and SafeCall(AB.HasBonusActionBar) == true then
        local offset = PlainNum((SafeCall(AB.GetBonusBarOffset)))
        if offset and offset > 0 then bonus = PlainNum((SafeCall(AB.GetBonusBarIndex))) end
    end
    return Bars.PageFor({
        vehicle  = q("HasVehicleActionBar", "GetVehicleBarIndex"),
        override = q("HasOverrideActionBar", "GetOverrideBarIndex"),
        temp     = q("HasTempShapeshiftActionBar", "GetTempShapeshiftBarIndex"),
        bonus    = bonus,
        page     = type(AB.GetActionBarPage) == "function" and PlainNum((SafeCall(AB.GetActionBarPage))) or 1,
    })
end

------------------------------------------------------------
-- 宿主的鍵：只問我們關心的那幾個指令，不建整張綁定對照表
------------------------------------------------------------
function Bars.KeysOf(...)
    local out, seen = {}, {}
    for i = 1, select("#", ...) do
        local k = ns.Keys.Normalize(Secret.PlainText((select(i, ...))))
        if k and not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
    return out
end

function Bars.HostKeys(name)
    local bar, idx = Bars.Info(name)
    local out, seen = {}, {}
    local function add(...)
        for i = 1, select("#", ...) do
            local k = ns.Keys.Normalize(Secret.PlainText((select(i, ...))))
            if k and not seen[k] then seen[k] = true; out[#out + 1] = k end
        end
    end
    if not GetBindingKey then return out end
    if bar then add(GetBindingKey(bar.command .. idx)) end
    if type(name) == "string" then add(GetBindingKey("CLICK " .. name .. ":LeftButton")) end
    return out
end

------------------------------------------------------------
-- 列方向
------------------------------------------------------------
function Bars.Classify(neighbors)
    local pick
    for _, n in ipairs(neighbors) do
        if n.shown then pick = n; break end
    end
    pick = pick or neighbors[1]
    if not pick then return nil end
    return abs(pick.dy) > abs(pick.dx)
end

local function Plain4(a, b, c, d)
    return PlainNum(a), PlainNum(b), PlainNum(c), PlainNum(d)
end

function Bars.Center(button)
    if InCombatLockdown() or not button or not UIParent then return end
    local x, y = Plain4(button:GetCenter())
    local w, h = PlainNum(button:GetWidth()), PlainNum(button:GetHeight())
    local es, us = PlainNum(button:GetEffectiveScale()), PlainNum(UIParent:GetEffectiveScale())
    if not (x and y and w and h and es and us) or us == 0 then return end
    local k = es / us
    return x * k, y * k, w * k, h * k
end

function Bars.IsVertical(button)
    local name = button and Secret.PlainText(button:GetName())
    local bar, idx = Bars.Info(name)
    local hx, hy = Bars.Center(button)
    -- 由近到遠找鄰居，第一顆看得到的就決定（同 Classify 的規則）：不必把整條列的 22 個鄰居都量一遍（審查 2-2）
    if bar and hx then
        local first
        for d = 1, Bars.N - 1 do
            for k = 1, 2 do
                local j = (k == 1) and idx - d or idx + d
                local nb = j >= 1 and j <= Bars.N and _G[bar.prefix .. j]
                if nb then
                    local x, y = Bars.Center(nb)
                    if x then
                        local n = { dx = x - hx, dy = y - hy, shown = nb:IsVisible() and true or false }
                        if n.shown then return Bars.Classify({ n }) end
                        first = first or n
                    end
                end
            end
        end
        if first then return Bars.Classify({ first }) end
    end
    local parent = button and button:GetParent()
    if parent then
        local w, h = PlainNum(parent:GetWidth()), PlainNum(parent:GetHeight())
        if w and h then return h > w end
    end
    return false
end

------------------------------------------------------------
-- 鎖定快捷列
------------------------------------------------------------
function Bars.Locked()
    if C_CVar and type(C_CVar.GetCVarBool) == "function" then
        local v = SafeCall(C_CVar.GetCVarBool, "lockActionBars")
        if v ~= nil then return v == true end
    end
    if GetCVarBool then return GetCVarBool("lockActionBars") == true end
    return false
end

function Bars.PickupModifier()
    local m = GetModifiedClick and SafeCall(GetModifiedClick, "PICKUPACTION")
    return Secret.PlainText(m) or "SHIFT"
end
