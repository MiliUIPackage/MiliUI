------------------------------------------------------------
-- 選單內的「讓位」：開著的選單裡留一格空位（插入預覽、拖曳重排），其餘圖示滑開讓位
--
-- Drop（游標上有東西滑進開著的選單）與 Move（拖選單裡的圖示）共用這一套：
--   幾何   跟片段 place 同一套數字（選單自己的單位：圖示 30、間距 4…，宿主中心為原點），Shape.Layout 已證明逐格一致
--   落點   Gap.Hit：在「目前畫出來的樣子」（含空位、含尾端「+」）上判斷，空位跟著游標走、不會在兩格之間來回跳
--   動畫   每幀把 entry／tail 往目標位置靠（指數趨近），選單底跟著伸縮；**只在這段期間有 OnUpdate**（DESIGN §7）
--
-- ⚠ 只在脫戰：會 SetPoint 保護框（entry、tail、menu）。結束時 Root.Sub("place") 讓片段把一切排回原位，
--   PLAYER_REGEN_DISABLED（鎖定前最後窗口）同步收掉（ns.Fire("CombatStarting")）。
-- ⚠ Gap.End 會叫 Root.Sub：在片段回呼（CallMethod 接收者）裡要用 deferred＝true（延一幀）。
--
-- 公開函式
--   Gap.M                                 選單單位的基準尺寸（＝Shape.M 的數字，Shape.Metrics 的形狀）
--   Gap.Geom(f) → g|nil                   脫戰讀 root 屬性組出幾何（形狀、宿主尺寸、顆數）
--   ★純函式（Tests/Edit_test.lua）：
--   Gap.Cell(g, k) → x, y                 畫面上第 k 格（可以超過 n：空位、尾端「+」）的中心
--   Gap.Rect(g, count) → l, b, r, t       count 格時選單框（往外的形狀照樣貼回宿主邊）
--   Gap.Hit(g, n, gap, x, y) → where, i   n＝畫出來的圖示顆數（不含空位）；gap＝目前空位（nil＝沒有）
--        where："between"（空位該在第 i 格，1..n+1）|"center"（第 i 顆的正中）|"tail"（尾端「+」）| nil
--   Gap.Dwell(st, where, i, now, delay) → where, i     停留 delay 秒才承認新的落點（遲滯，不沿路亂跳）
--   Gap.Order(n, skip, gap) → { 顯示順序 }            把第 skip 顆拿走、空位在 gap 時，畫面上第 j 格是原本第幾顆
--   遊戲端：
--   Gap.Begin(f, opts) → sess|nil         opts = { skip = i（拖著的那顆，畫成透明）, update = fn(sess, now), onDrop = fn(f) }
--   Gap.Target(sess, gap, hi, icon?, alpha?)   空位、取代／互換目標、空位上的預覽圖
--   Gap.Mouse(sess) → x, y                游標在宿主中心座標（選單單位）
--   Gap.CellOnScreen(sess, k) → x, y      第 k 格中心的 UIParent 座標（落位動畫用）
--   Gap.End(restore, deferred)            收掉；restore＝叫片段 place 排回原位
--   Gap.sess                              目前的那一段（nil＝沒有）
--   Gap.Step(elapsed)                     走一幀（測試用；遊戲裡是 OnUpdate）
------------------------------------------------------------
local _, ns = ...

local Gap = {}
ns.Gap = Gap

local Shape, Root, Frames, Skin = ns.Shape, ns.Root, ns.Frames, ns.Skin
local exp, max, min = math.exp, math.max, math.min

Gap.M = { icon = Shape.M.ICON, gap = Shape.M.GAP, lead = Shape.M.LEAD, pad = Shape.M.PAD, overlap = Shape.M.OVERLAP }

-- 動畫速度：每秒趨近的比例（18 ≈ 0.12 秒走完九成，跟落位動畫同一個手感）
local SPEED = 18

------------------------------------------------------------
-- 幾何（★純函式的部分只吃 g 這張表）
------------------------------------------------------------
function Gap.Geom(f)
    local name = Root.Get("host" .. f)
    if not name then return nil end
    local sid = Root.Get("shape" .. f) or Root.Get("way-" .. name) or "TOP"
    local s = Shape.FromId(sid)
    if not s then return nil end
    local size = Root.Get("size") or 1
    local bw = Root.Get("bw-" .. name) or Shape.M.BASE
    local bh = Root.Get("bh-" .. name) or bw
    local scale = bw / Shape.M.BASE * size
    if scale <= 0 then scale = 1 end
    local hw, hh = bw / scale, bh / scale
    local n = Root.Get("count" .. f) or 0
    local lay = Shape.Layout(s, max(n, 1), Gap.M, hw, hh, false)
    local c1 = lay.cells[1]
    return {
        f = f, host = name, shape = s, n = n, scale = scale, hw = hw, hh = hh,
        c1x = c1.x, c1y = c1.y, rx = lay.run.x, ry = lay.run.y,
        icon = lay.icon, step = lay.step, pad = lay.pad,
        straight = (s.side == s.run), side = s.side,
        edge = ((Shape.DIR[s.side].x ~= 0) and hw / 2 or hh / 2) - Gap.M.overlap,
    }
end

function Gap.Cell(g, k)
    local a = (k - 1) * g.step
    return g.c1x + g.rx * a, g.c1y + g.ry * a
end

function Gap.Rect(g, count)
    if count < 1 then count = 1 end
    local hi = g.icon / 2 + g.pad
    local x1, y1 = Gap.Cell(g, 1)
    local x2, y2 = Gap.Cell(g, count)
    local l, r = min(x1, x2) - hi, max(x1, x2) + hi
    local b, t = min(y1, y2) - hi, max(y1, y2) + hi
    if g.straight then
        local d = Shape.DIR[g.side]
        if d.x > 0 then l = min(l, g.edge) elseif d.x < 0 then r = max(r, -g.edge)
        elseif d.y > 0 then b = min(b, g.edge) else t = max(t, -g.edge) end
    end
    return l, b, r, t
end

-- 給 Shape.HitTest 的假版面：畫出來的 nd 格＋尾端「+」
local hitLay = { cells = { {} }, run = {}, rect = {} }

function Gap.Hit(g, n, gap, x, y)
    local nd = n + (gap and 1 or 0)
    local l, b, r, t = Gap.Rect(g, nd + 1)
    local lay = hitLay
    lay.cells[1].x, lay.cells[1].y = g.c1x, g.c1y
    lay.run.x, lay.run.y = g.rx, g.ry
    lay.rect.l, lay.rect.b, lay.rect.r, lay.rect.t = l, b, r, t
    lay.icon, lay.step, lay.n, lay.tail = g.icon, g.step, nd, true
    local where, d = Shape.HitTest(lay, x, y)
    if not where then return nil end
    if where == "tail" then return "tail", n + 1 end
    if not gap then return where, d end
    if where == "center" then
        if d == gap then return "between", gap end
        return "center", (d < gap) and d or d - 1
    end
    -- 「插在畫面第 d 格之前」：貼著空位的兩側都算留在原地
    if d == gap or d == gap + 1 then return "between", gap end
    if d < gap then return "between", d end
    return "between", d - 1
end

function Gap.Dwell(st, where, i, now, delay)
    if where ~= st.pw or i ~= st.pi then
        st.pw, st.pi, st.since = where, i, now
    end
    if (st.w ~= where or st.i ~= i) and now - (st.since or now) >= (delay or 0) then
        st.w, st.i = where, i
    end
    return st.w, st.i
end

function Gap.Order(n, skip, gap)
    local out = {}
    for i = 1, n do
        if i ~= skip then out[#out + 1] = i end
    end
    if skip and gap then
        if gap > #out + 1 then gap = #out + 1 end
        if gap < 1 then gap = 1 end
        table.insert(out, gap, skip)
    end
    return out
end

------------------------------------------------------------
-- 遊戲端：一段讓位（同時間最多一段）
------------------------------------------------------------
local driver = CreateFrame("Frame")
local phantom          -- 空位上的預覽格（游標那顆的圖、或互換目標的殘影）；也接住放在空位上的放下
local sess

local function Phantom(set)
    if not phantom then
        phantom = Skin.Cell(UIParent)
        phantom:EnableMouse(true)
        phantom:Hide()
        local function drop()
            local s = Gap.sess
            if s and s.onDrop and ns.Actions.CursorKind() then s.onDrop(s.f) end
        end
        phantom:SetScript("OnReceiveDrag", drop)
        phantom:SetScript("OnMouseUp", drop)
    end
    local art = Frames.Art(set.menu)
    if phantom:GetParent() ~= art then phantom:SetParent(art) end
    phantom:SetSize(Gap.M.icon, Gap.M.icon)
    phantom:SetFrameLevel(set.menu:GetFrameLevel() + 1)
    return phantom
end

local function Apply(s, k)
    local set, g = s.set, s.g
    local nd = s.n + (s.gap and 1 or 0)
    -- 選單框
    local l, b, r, t = Gap.Rect(g, nd)
    local R = s.rect
    R[1] = R[1] + (l - R[1]) * k; R[2] = R[2] + (b - R[2]) * k
    R[3] = R[3] + (r - R[3]) * k; R[4] = R[4] + (t - R[4]) * k
    local menu, host = set.menu, _G[g.host]
    if not host then return end
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", host, "CENTER", R[1], R[2])
    menu:SetWidth(R[3] - R[1])
    menu:SetHeight(R[4] - R[2])
    -- 圖示：畫面第 j 格是原本第 order[j] 顆；空位之後的往後挪一格
    local order = s.order
    for j = 1, #order do
        local i = order[j]
        local d = (s.gap and j >= s.gap) and j + 1 or j
        local tx, ty = Gap.Cell(g, d)
        local p = s.pos[i]
        if not p then p = { tx, ty }; s.pos[i] = p end
        p[1] = p[1] + (tx - p[1]) * k
        p[2] = p[2] + (ty - p[2]) * k
        local e = set.entries[i]
        e:ClearAllPoints()
        e:SetPoint("CENTER", menu, "BOTTOMLEFT", p[1] - R[1], p[2] - R[2])
    end
    if s.skip then
        local e = set.entries[s.skip]
        local tx, ty = Gap.Cell(g, s.skip)
        e:ClearAllPoints()
        e:SetPoint("CENTER", menu, "BOTTOMLEFT", tx - R[1], ty - R[2])
    end
    -- 尾端「+」
    local tx, ty = Gap.Cell(g, nd + 1)
    local p = s.pos.tail
    p[1] = p[1] + (tx - p[1]) * k
    p[2] = p[2] + (ty - p[2]) * k
    set.tail:ClearAllPoints()
    set.tail:SetPoint("CENTER", menu, "BOTTOMLEFT", p[1] - R[1], p[2] - R[2])
    -- 空位上的預覽
    if s.gap and s.icon then
        local ph = Phantom(set)
        local gx, gy = Gap.Cell(g, s.gap)
        ph:ClearAllPoints()
        ph:SetPoint("CENTER", menu, "BOTTOMLEFT", gx - R[1], gy - R[2])
        if ph.mfShown ~= s.icon or ph.mfAlpha ~= s.alpha then
            ph.mfShown, ph.mfAlpha = s.icon, s.alpha
            Skin.PaintCell(ph, ph, "icon", s.icon, s.alpha)
        end
        ph:Show()
    elseif phantom then
        phantom:Hide()
    end
end

local function OnUpdate(_, elapsed)
    local s = sess
    if not s or InCombatLockdown() then driver:SetScript("OnUpdate", nil); return end
    local now = GetTime()
    if s.update then
        s.update(s, now)
        if sess ~= s then return end      -- update 裡收掉了
    end
    Apply(s, 1 - exp(-SPEED * (elapsed or 0)))
end

-- 一幀（離線測試直接叫；遊戲裡由 driver 的 OnUpdate 叫）
function Gap.Step(elapsed) OnUpdate(nil, elapsed) end

function Gap.Begin(f, opts)
    if InCombatLockdown() then return nil end
    Gap.End(false)
    local set = Frames.Get(f)
    local g = Gap.Geom(f)
    if not (set and g and _G[g.host]) then return nil end
    opts = opts or {}
    local l, b, r, t = Gap.Rect(g, g.n)
    local s = {
        f = f, set = set, g = g, skip = opts.skip, n = g.n - (opts.skip and 1 or 0),
        update = opts.update, onDrop = opts.onDrop,
        pos = { tail = { Gap.Cell(g, g.n + 1) } }, rect = { l, b, r, t },
    }
    for i = 1, g.n do s.pos[i] = { Gap.Cell(g, i) } end
    s.order = Gap.Order(g.n, s.skip, nil)
    if s.skip then set.entries[s.skip]:SetAlpha(0) end
    sess = s
    Gap.sess = s
    driver:SetScript("OnUpdate", OnUpdate)
    return s
end

function Gap.Target(s, gap, hi, icon, alpha)
    if not s or s ~= sess then return end
    if s.skip and not gap then gap = s.skip end           -- 拖著的那顆永遠要有個空位
    s.gap = gap
    s.icon, s.alpha = icon, alpha
    if s.hi ~= hi then
        local set = s.set
        if s.hi then Skin.Mark(set.entries[s.order[s.hi] or s.hi], false) end
        s.hi = hi
        if hi then Skin.Mark(set.entries[s.order[hi] or hi], true) end
    end
end

-- 游標在宿主中心座標（選單單位）。選單的左下角就是目前的 rect 左下角
function Gap.Mouse(s)
    local menu = s.set.menu
    local cx, cy = GetCursorPosition()
    local es = menu:GetEffectiveScale()
    local left, bottom = menu:GetLeft(), menu:GetBottom()
    if not (cx and es and es > 0 and left and bottom) then return nil end
    return cx / es - left + s.rect[1], cy / es - bottom + s.rect[2]
end

function Gap.CellOnScreen(s, k)
    local menu = s.set.menu
    local x, y = Gap.Cell(s.g, k)
    local left, bottom = menu:GetLeft(), menu:GetBottom()
    if not (left and bottom) then return nil end
    local f = menu:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (left + x - s.rect[1]) * f, (bottom + y - s.rect[2]) * f
end

function Gap.End(restore, deferred)
    local s = sess
    if not s then return end
    sess = nil
    Gap.sess = nil
    driver:SetScript("OnUpdate", nil)
    if phantom then phantom:Hide() end
    local set = s.set
    if s.hi then Skin.Mark(set.entries[s.order[s.hi] or s.hi], false) end
    if s.skip then set.entries[s.skip]:SetAlpha(1) end
    if not restore then return end
    local function place()
        if not InCombatLockdown() and Root.Get("host" .. s.f) then Root.Sub("place", s.f) end
    end
    if deferred then ns.Layout.Later(place) else place() end
end

-- 鎖定前最後窗口：同步排回原位（之後就動不了保護框了）
ns.RegisterCallback("CombatStarting", "Gap", function() Gap.End(true) end)
