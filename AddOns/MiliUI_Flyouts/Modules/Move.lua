------------------------------------------------------------
-- 選單內拖曳（脫戰）：重排、互換、拖出移除（對照表 §2.4、§2.6）
--
--   拖一顆圖示：它浮起來跟著游標（略縮小、在最上層），其餘圖示滑開讓位（Gap）
--     停在兩顆之間 → 空位移過去；放開＝插在那裡
--     停在某顆正中 → 那顆亮起、空位上出現它的半透明殘影；放開＝兩顆互換
--     放開時浮起的圖示滑進落點（0.12 秒），然後才寫存檔、重新佈置（畫面不跳）
--   拖出選單範圍 → 從選單拿掉、變成真的拿在遊戲游標上（可以直接放到別的快捷列格；之後由 Drop 接手，
--     拖回同一個選單＝照落點加回去）；只剩一顆就整個解散
--   「鎖定快捷列」開著時要按住遊戲的「拿起動作」修飾鍵（預設 Shift）才拖得動；自動 flyout 不能拖
--
-- 戰鬥中由片段做（Snippets_Edit 的 dragout／drop），這裡只管脫戰：片段的 ENTRY_DRAG_PRE 在脫戰時
-- CallMethod("OnDragRequest") 通知，延一幀開始（接收者裡不能同步動屬性）。放開滑鼠聽 GLOBAL_MOUSE_UP
-- （不掛我們 secure 框的 OnMouseUp：排在 secure 點擊前面的插件 Lua 會染髒那次點擊）。
-- 每幀只在拖曳期間（Gap 的 OnUpdate）；PLAYER_REGEN_DISABLED 同步取消（排回原位）。
--
-- 公開函式
--   ★純函式（Tests/Edit_test.lua）：
--   Move.Result(n, from, gap, hi) → { 新的顯示順序 }   from＝拖的那顆；hi＝互換目標（畫面上其餘圖示的第幾顆）
--   Move.Outside(g, n, x, y, margin) → bool            游標是不是已經離開選單（含空位與尾端，再寬 margin）
--   遊戲端：
--   Move.Start(f, i)        開始拖第 i 顆（脫戰、選單開著）
--   Move.Cancel()           取消（排回原位）
--   Move.Active() → bool
--   Move.LAND / GAP_DWELL / CENTER_DWELL
------------------------------------------------------------
local _, ns = ...

local Move = {}
ns.Move = Move

local A, Model, Bars = ns.Actions, ns.Model, ns.Bars
local Root, Frames, Layout, Skin, Gap = ns.Root, ns.Frames, ns.Layout, ns.Skin, ns.Gap

Move.LAND = 0.12           -- 落位動畫
Move.GAP_DWELL = 0.12      -- 停在兩顆之間多久空位才移過去
Move.CENTER_DWELL = 0.2    -- 停在正中多久才算「互換」
Move.SHRINK = 0.9          -- 浮起的圖示略縮小（看得到底下讓位的空格）

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function Move.Result(n, from, gap, hi)
    local out = {}
    for i = 1, n do out[i] = i end
    if hi then
        -- hi 是「其餘圖示」裡的第幾顆 → 原本的位置
        local j = (hi >= from) and hi + 1 or hi
        if out[j] then out[from], out[j] = out[j], out[from] end
        return out
    end
    return Gap.Order(n, from, gap or from)
end

function Move.Outside(g, n, x, y, margin)
    if not x then return false end
    local l, b, r, t = Gap.Rect(g, n + 1)
    margin = margin or 0
    return x < l - margin or x > r + margin or y < b - margin or y > t + margin
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
local mv          -- { f, from, fly, entry, sess, dw, gap, hi, land }
local ghost
local ev = CreateFrame("Frame")

local function Ghost()
    if ghost then return ghost end
    ghost = Skin.Cell(UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:EnableMouse(false)
    ghost:Hide()
    return ghost
end

local CursorXY = ns.CursorXY

local function Stop()
    ev:UnregisterEvent("GLOBAL_MOUSE_UP")
    if ghost then ghost:Hide() end
    mv = nil
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end   -- 自動收起：拖曳中暫停（決策 G-6）
end

function Move.Active() return mv ~= nil end

function Move.Cancel(deferred)
    if not mv then return end
    Gap.End(true, deferred)
    Stop()
end

-- 寫存檔：新的顯示順序 → 存檔順序（「隱藏沒有的」藏著的那幾顆放回原位：Layout.Merge）
local function Commit(m)
    local fly = Layout.rt.fly[m.f]
    Gap.End(false)
    Stop()
    if not fly then return end
    local vis = Layout.rt.vis[m.f] or {}
    -- 沒換順序也重排一次：讓位動畫把框挪過，要排回片段算的位置
    Layout.Edit(fly, function()
        local order = Move.Result(m.n, m.from, m.gap, m.hi)
        local changed = false
        local newVis = {}
        for k, j in ipairs(order) do
            if j ~= k then changed = true end
            newVis[k] = fly.entries[vis[j]]
        end
        if changed then fly.entries = Layout.Merge(fly.entries, vis, newVis) end
    end, { reason = "move" })
end

local function DragOut(m)
    local fly = Layout.rt.fly[m.f]
    Gap.End(true)
    Stop()
    if not fly or InCombatLockdown() then return end
    local orig = (Layout.rt.vis[m.f] or {})[m.from]
    if not orig then return end
    local p = ns.profile
    local hide = (p and p.hideLacking) or fly.auto ~= nil
    -- 拖到只剩一顆就解散：彈出列的內容留在拿掉這一顆之前的樣子、這個角色不再用它（放回時兩顆都在；
    -- 別的角色跟它同步的照樣在用，決策 J-8）
    Layout.Edit(fly, function()
        local wouldGo = Model.WouldDissolve(fly, orig, A.Have, hide)
        local removed = wouldGo and Model.Copy(fly.entries[orig]) or Model.Remove(fly, orig, A.Have, hide)
        if not removed then return false end
        A.Pickup(removed)
        if wouldGo then Layout.Delete(fly, "dissolved") end
    end, { reason = "dissolved" })
end

local function Update(s, now)
    local m = mv
    if not m or m.sess ~= s then return end
    local g = s.g
    -- 浮起的圖示跟著游標；落位中則滑向落點
    local gh = ghost
    if m.land then
        local t = (now - m.land.t0) / Move.LAND
        if t >= 1 then Commit(m); return end
        local k = 1 - (1 - t) * (1 - t)
        gh:ClearAllPoints()
        gh:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            m.land.x0 + (m.land.x1 - m.land.x0) * k, m.land.y0 + (m.land.y1 - m.land.y0) * k)
        return
    end
    local cx, cy = CursorXY()
    if cx then
        gh:ClearAllPoints()
        gh:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    end
    local x, y = Gap.Mouse(s)
    if not x then return end
    if Move.Outside(g, s.n + 1, x, y, g.icon * 0.5) then DragOut(m); return end
    local where, i = Gap.Hit(g, s.n, m.gap, x, y)
    if not where then return end
    local w, wi = Gap.Dwell(m.dw, where, i, now, where == "center" and Move.CENTER_DWELL or Move.GAP_DWELL)
    if w == "between" then
        m.gap, m.hi = wi, nil
    elseif w == "tail" then
        m.gap, m.hi = s.n + 1, nil
    elseif w == "center" then
        m.hi = wi
    end
    local icon
    if m.hi then
        -- 互換的預覽：空位上放目標那顆的半透明殘影（放開後它會到這裡）
        local tgt = s.set.entries[s.order[m.hi]]
        icon = tgt and tgt.mfEntry and A.Icon(tgt.mfEntry)
    end
    Gap.Target(s, m.gap, m.hi, icon, 0.5)
end

local function Land()
    local m = mv
    if not (m and m.sess and Gap.sess == m.sess) or m.land then return end
    local s = m.sess
    -- 落點：互換＝目標原本的格；插入＝空位
    local k = m.gap or m.from
    if m.hi then
        local others = Gap.Order(s.g.n, m.from, nil)
        local j = others[m.hi]
        k = j or k
    end
    local x1, y1 = Gap.CellOnScreen(s, k)
    local x0, y0 = CursorXY()
    if not (x1 and x0) then Commit(m); return end
    m.land = { t0 = GetTime(), x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
    ev:UnregisterEvent("GLOBAL_MOUSE_UP")
end

ev:SetScript("OnEvent", function(_, event)
    if event == "GLOBAL_MOUSE_UP" then Land() end
end)

-- 鎖定快捷列沒按修飾鍵：說一次（同一次選單開著只說一次；提示行同一句，審查 1-10）
local warnedLocked

function Move.Start(f, i)
    if InCombatLockdown() or mv then return end
    if Root.Get("open") ~= f or Root.Get("auto" .. f) then return end
    -- 鎖定快捷列：要按著「拿起動作」的修飾鍵（片段在戰鬥中照同一條規則，屬性 barslocked）
    if Bars.Locked() and not (IsModifiedClick and IsModifiedClick("PICKUPACTION")) then
        if warnedLocked ~= f then
            warnedLocked = f
            local mod = Bars.PickupModifier()
            local t = _G[(mod or "SHIFT") .. "_KEY_TEXT"]
            ns.Warn(ns.L["%s-drag to move it. Drag it off the menu to remove it."]:format(type(t) == "string" and t or mod))
        end
        return
    end
    local set = Frames.Get(f)
    local n = Root.Get("count" .. f) or 0
    local e = set and set.entries[i]
    if not (e and i <= n and e.mfEntry) then return end
    if ns.Drop and ns.Drop.Active() then return end
    local s = Gap.Begin(f, { skip = i, update = Update })
    if not s then return end
    mv = { f = f, from = i, n = n, sess = s, dw = {}, gap = i }
    Gap.Target(s, i, nil)
    local gh = Ghost()
    local size = Gap.M.icon * set.menu:GetEffectiveScale() / UIParent:GetEffectiveScale() * Move.SHRINK
    gh:SetSize(size, size)
    gh.mfPx = nil
    Skin.PaintCell(gh, gh, "icon", A.Icon(e.mfEntry), 0.95)
    local cx, cy = CursorXY()
    gh:ClearAllPoints()
    gh:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx or 0, cy or 0)
    gh:Show()
    if GameTooltip:IsOwned(e) then GameTooltip:Hide() end
    ev:RegisterEvent("GLOBAL_MOUSE_UP")
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end
end

-- 鎖定前最後窗口：同步取消（Gap 自己也會在 CombatStarting 排回原位）
ns.RegisterCallback("CombatStarting", "Move", function()
    if mv then Gap.End(true); Stop() end
end)

ns.OnStart("ui", function()
    Root.On("OnDragRequest", function(f, i) Layout.Later(Move.Start, f, i) end)
    -- 拖到一半選單被關掉（按了宿主的鍵、ESC）：取消。片段回呼裡不能同步叫 Root.Sub ⇒ 延一幀
    Root.On("OnShut", function(f)
        if warnedLocked == f then warnedLocked = nil end
        if mv and mv.f == f then Move.Cancel(true) end
    end)
end)
