------------------------------------------------------------
-- 轉向握把（對照表 §4.3、地雷 47）：選單遠端外面一顆小握把，按住拖＝換成離游標最近、整條不出界的形狀
--
--   出現：脫戰、選單開著、滑鼠在選單／宿主／握把附近（離開後多留 0.4 秒）、游標上沒東西、沒在拖圖示、
--         不在快速鍵位綁定模式
--   拖曳：16 種形狀各自「遠端外緣」離游標多遠（Shape.Nearest，出界的不算）；新的要「明顯更近」
--         （距離平方 < 目前 × 0.6，Shape.ShouldSwitch）而且停留 0.08 秒才換——不沿路每個形狀都跳一遍。
--         拖的過程只改 shape<f> 屬性＋片段 place（即時重排）；放開才寫存檔（選回「直直往外＋自動方向」清成 nil）
--   戰鬥：握把收起、拖到一半的取消（排回原本的形狀；PLAYER_REGEN_DISABLED 同步做）
--
-- 握把是普通框，掛在選單的美術層底下（跟著選單縮放與顯示；不吃保護）。它自己的 OnMouseDown／OnMouseUp
-- 沒有 secure 點擊可染髒。存在與否靠 0.1 秒的 Metro，**只在選單開著時**；拖曳中每幀（OnUpdate 只在拖的期間）。
--
-- 公開函式
--   ★純函式（Tests/Edit_test.lua）：
--   Turn.Step(st, candId, candD2, curD2, now, hold?) → 要換成的形狀 id | nil   （st＝{ cur, pend, since }）
--   Turn.HOLD = 0.08、Turn.LINGER = 0.4
--   遊戲端：
--   Turn.Cancel()；Turn.Active() → bool（拖曳中）；Turn.IsMouseOver() → bool（「點選單外面就關閉」排除握把用）
------------------------------------------------------------
local _, ns = ...

local Turn = {}
ns.Turn = Turn

local Shape, Root, Frames, Layout, Skin, Bars = ns.Shape, ns.Root, ns.Frames, ns.Layout, ns.Skin, ns.Bars
local P = ns.P

Turn.HOLD = 0.08
Turn.LINGER = 0.4
local SIZE = 16            -- 握把邊長（選單單位：圖示 30）

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function Turn.Step(st, candId, candD2, curD2, now, hold)
    hold = hold or Turn.HOLD
    if not candId or candId == st.cur then st.pend = nil; return nil end
    if not Shape.ShouldSwitch(curD2, candD2) then st.pend = nil; return nil end
    if st.pend ~= candId then
        st.pend, st.since = candId, now
        return nil
    end
    if now - st.since >= hold then
        st.cur, st.pend = candId, nil
        return candId
    end
    return nil
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
local handle
local openF
local near = 0             -- 最後一次在附近的時間
local drag                 -- { f, st, orig, host }
local poll = ns.Metro.New(0.1, ns.ReportError)

local CursorXY = ns.CursorXY

local function Paint(hot)
    if not handle then return end
    local skin, r, g, b = Skin.Colors()
    local px = P.Pixel(1, handle)
    if handle.mfPx ~= px then
        handle.mfPx = px
        for i, t in ipairs(handle.edge) do
            t:ClearAllPoints()
            if i == 1 then t:SetPoint("TOPLEFT"); t:SetPoint("TOPRIGHT"); t:SetHeight(px)
            elseif i == 2 then t:SetPoint("BOTTOMLEFT"); t:SetPoint("BOTTOMRIGHT"); t:SetHeight(px)
            elseif i == 3 then t:SetPoint("TOPLEFT"); t:SetPoint("BOTTOMLEFT"); t:SetWidth(px)
            else t:SetPoint("TOPRIGHT"); t:SetPoint("BOTTOMRIGHT"); t:SetWidth(px) end
        end
    end
    local bg = hot and Skin.PALETTE.cellHot or Skin.PALETTE.cell
    local er, eg, eb, ea = 0, 0, 0, 1
    if skin == "class" then er, eg, eb, ea = r, g, b, hot and 1 or 0.55 end
    if skin == "blizzard" then
        -- 原生外觀：跟選單底一樣只鋪半透明黑、不畫邊（審查 外觀 10）；滑過亮一階
        handle.bg:SetVertexColor(hot and 0.15 or 0, hot and 0.15 or 0, hot and 0.15 or 0, 0.55)
        ea = 0
    else
        handle.bg:SetVertexColor(bg, bg, bg, 0.9)
    end
    for _, t in ipairs(handle.edge) do t:SetVertexColor(er, eg, eb, ea) end
    -- 三條短線（≡）＝「這裡可以抓著拖」；線粗是圖記（P.Scale），閒置 0.75、滑過／拖著 1
    local th = P.Scale(1.5)
    for k, l in ipairs(handle.grips) do
        local y = (k - 2) * 4
        l:SetStartPoint("CENTER", handle, -4, y); l:SetEndPoint("CENTER", handle, 4, y)
        l:SetThickness(th)
        l:SetColorTexture(1, 1, 1, hot and 1 or 0.75)
    end
end

local function Place(f)
    local g = ns.Gap.Geom(f)
    local set = Frames.Get(f)
    if not (g and set) then return false end
    local lay = Shape.Layout(g.shape, math.max(g.n, 1), ns.Gap.M, g.hw, g.hh, false)
    local ex, ey = Shape.EndPoint(lay)
    local off = SIZE / 2 + 2
    local l, b = ns.Gap.Rect(g, g.n)
    local art = Frames.Art(set.menu)
    if handle:GetParent() ~= art then handle:SetParent(art) end
    handle:SetFrameLevel(set.menu:GetFrameLevel() + 30)
    handle:ClearAllPoints()
    handle:SetPoint("CENTER", set.menu, "BOTTOMLEFT", ex + lay.run.x * off - l, ey + lay.run.y * off - b)
    return true
end

local function Blocked()
    return InCombatLockdown() or ns.Actions.CursorKind() ~= nil
        or (ns.Move and ns.Move.Active()) or (ns.Drop and ns.Drop.Active())
        or (ns.KeybindMode and ns.KeybindMode.Active())
end

local function Show(f)
    if not handle or Blocked() then return end
    if not handle:IsShown() and Place(f) then
        handle.mfPx = nil
        Paint(handle:IsMouseOver())
        handle:Show()
        -- 淡入 0.1 秒（滑鼠靠近才出現，硬切像閃一下；審查 3-5）。藏的時候已經多留了 LINGER，直接藏
        if handle.mfFadeIn then handle.mfFadeIn:Stop(); handle.mfFadeIn:Play() end
    end
end

local function Hide()
    if handle and not drag then handle:Hide() end
end

function Turn.IsMouseOver()
    return handle ~= nil and handle:IsShown() and handle:IsMouseOver() or false
end

local function Tick()
    local f = openF
    if not f or drag then return end
    local set = Frames.Get(f)
    if not set or Blocked() then Hide(); return end
    local host = Layout.rt.host[f] and _G[Layout.rt.host[f]]
    local now = GetTime()
    if set.menu:IsMouseOver() or set.grip:IsMouseOver() or (host and host:IsMouseOver())
        or (handle and handle:IsShown() and handle:IsMouseOver()) then
        near = now
    end
    if now - near <= Turn.LINGER then Show(f) else Hide() end
end

------------------------------------------------------------
-- 拖曳
------------------------------------------------------------
local function DragUpdate()
    local d = drag
    if not d or InCombatLockdown() then return end
    local host = _G[d.host]
    local hx, hy, hw, hh = Bars.Center(host)
    local px, py = CursorXY()
    if not (hx and px) then return end
    local n = Root.Get("count" .. d.f) or 1
    local m = Shape.Metrics(hw, Root.Get("size") or 1)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local cand, d2 = Shape.Nearest(n, m, hw, hh, hx, hy, px, py, sw, sh, false)
    local cur = Shape.FromId(d.st.cur)
    local curD2
    if cur then
        local ex, ey = Shape.EndPoint(Shape.Layout(cur, n, m, hw, hh, false))
        curD2 = Shape.Dist2(hx + ex, hy + ey, px, py)
    end
    local id = Turn.Step(d.st, cand and Shape.Id(cand), d2, curD2, GetTime())
    if id then
        Root.Set("shape" .. d.f, id)
        Root.Sub("place", d.f)
        Place(d.f)
    end
end

local function Finish(save)
    local d = drag
    if not d then return end
    drag = nil
    handle:SetScript("OnUpdate", nil)
    Paint(handle:IsMouseOver())
    if InCombatLockdown() then return end
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end
    local fly = Layout.rt.fly[d.f]
    if save and fly then
        local auto = Shape.FromId(Root.Get("way-" .. d.host))
        Layout.Edit(fly, function() fly.shape = Shape.Normalize(Shape.FromId(d.st.cur), auto) end, { reason = "turn" })
    else
        Root.Set("shape" .. d.f, d.orig)
        if Root.Get("host" .. d.f) then Root.Sub("place", d.f) end
    end
    Place(d.f)
end

function Turn.Active() return drag ~= nil end
function Turn.Cancel() Finish(false) end

local function Begin()
    local f = openF
    if not f or drag or Blocked() then return end
    local name = Root.Get("host" .. f)
    if not name then return end
    local orig = Root.Get("shape" .. f)
    drag = { f = f, host = name, orig = orig, st = { cur = orig or Root.Get("way-" .. name) } }
    Paint(true)
    handle:SetScript("OnUpdate", DragUpdate)
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end
end

local function Build()
    if handle then return end
    handle = CreateFrame("Frame", nil, UIParent)
    handle:SetSize(SIZE, SIZE)
    handle:EnableMouse(true)
    handle:Hide()
    handle.bg = P.NoSnap(handle:CreateTexture(nil, "BACKGROUND"))
    handle.bg:SetAllPoints(handle)
    handle.bg:SetTexture(ns.Media.WHITE8X8)
    handle.edge = {}
    for i = 1, 4 do
        local t = P.NoSnap(handle:CreateTexture(nil, "BORDER"))
        t:SetTexture(ns.Media.WHITE8X8)
        handle.edge[i] = t
    end
    handle.grips = { handle:CreateLine(nil, "OVERLAY"), handle:CreateLine(nil, "OVERLAY"), handle:CreateLine(nil, "OVERLAY") }
    -- 滑在小把手上、拖著它：自動收起暫停（小把手在選單外面，不算「在選單上」；決策 G-6）
    handle:SetScript("OnEnter", function(self)
        Paint(true)
        if ns.Layout.SyncHold then ns.Layout.SyncHold() end
        if ns.db and ns.db.hints then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            ns.TipText(GameTooltip, ns.L["Drag to change which way the menu opens."], 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    handle:SetScript("OnLeave", function(self)
        if not drag then Paint(false) end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if ns.Layout.SyncHold then ns.Layout.SyncHold() end
    end)
    handle:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            Begin()
        end
    end)
    handle:SetScript("OnMouseUp", function() Finish(true) end)
    local ag = handle.CreateAnimationGroup and handle:CreateAnimationGroup()
    local a = ag and ag:CreateAnimation("Alpha")
    if a then
        a:SetFromAlpha(0)
        a:SetToAlpha(1)
        a:SetDuration(0.1)
        handle.mfFadeIn = ag
    end
end

local function OnOpen(f)
    if InCombatLockdown() then return end
    Build()
    openF = f
    near = GetTime()
    poll.Add("turn", 0.1, Tick)
end

local function OnShut(f)
    if openF ~= f then return end
    openF = nil
    poll.Remove("turn")
    if drag then
        -- 片段回呼裡不能同步叫 Root.Sub：放到下一幀收尾
        Layout.Later(function() Finish(false) end)
    end
    if handle then handle:Hide() end
    if ns.Layout.SyncHold then ns.Layout.SyncHold() end
end

ns.RegisterCallback("CombatStarting", "Turn", function()
    if drag then
        local d = drag
        drag = nil
        handle:SetScript("OnUpdate", nil)
        Root.Set("shape" .. d.f, d.orig)
        if Root.Get("host" .. d.f) then Root.Sub("place", d.f) end
    end
    if handle then handle:Hide() end
    poll.Remove("turn")
end)

-- 握把顯示中切外觀：跟著重塗（審查 3-8）
ns.RegisterCallback("SkinChanged", "Turn", function()
    if handle and handle:IsShown() then Paint(drag ~= nil or handle:IsMouseOver()) end
end)

ns.RegisterCallback("CombatEnded", "Turn", function()
    local f = Root.Get("open")
    if f then OnOpen(f) end
end)

ns.OnStart("ui", function()
    Root.On("OnOpen", OnOpen)
    Root.On("OnShut", OnShut)
    -- 換了顆數／形狀（加入、移除、Layout.One）：握把跟著選單遠端走
    Root.On("OnPlaced", function(f)
        if handle and handle:IsShown() and f == openF and not drag then Layout.Later(function() if openF == f then Place(f) end end) end
    end)
end)
