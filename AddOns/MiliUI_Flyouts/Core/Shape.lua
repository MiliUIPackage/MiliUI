------------------------------------------------------------
-- ★純邏輯：選單的形狀與幾何
--
-- ⚠⚠ 這支**不得呼叫任何 WoW API**（Tests/Shape_test.lua 直接載入）。
--   宿主的位置、螢幕尺寸、游標座標都由呼叫端量好傳進來（量的時候注意秘密值，見 Bars.lua）。
--
-- 座標系：**以宿主中心為原點**、x 往右、y 往上，單位＝呼叫端給的單位（通常是選單框的父層單位）。
-- 只有 Fits／Nearest／Auto 收「螢幕座標」（左下角為原點），在參數名上標明。
--
-- 形狀 shape = { side, run, mid }
--   side  選單貼宿主的哪一邊："TOP"|"BOTTOM"|"LEFT"|"RIGHT"
--   run   圖示往哪個方向排（第 1 格 → 第 n 格）
--   mid   沿著邊且以宿主為中心
-- 16 種＝每邊 4 種：直直往外（run＝side）、沿邊往兩個方向之一（從宿主的一角起算）、沿邊置中。
-- 置中的 run 固定：橫排往右、直排往下（1 2 3 照閱讀順序）。
--
-- 公開函式（簽章定案；DESIGN.md §3.3 有同一份摘要）
--   Shape.DIR                         { TOP={x=0,y=1}, … }
--   Shape.LIST                        16 種，依邊分組（每組：往外、沿邊 A、沿邊 B、置中）
--   Shape.M                           基準尺寸（宿主寬 45 時）：ICON GAP LEAD PAD OVERLAP BASE
--   Shape.Valid(s) → bool
--   Shape.Equal(a, b) → bool
--   Shape.Id(s) → "TOP" | "TOP>RIGHT" | "TOP=MID"          存檔／下拉選單用的字串
--   Shape.FromId(id) → shape|nil
--   Shape.Index(s) → 1..16|nil                             在 LIST 裡的位置（測試用）
--   Shape.Straight(side) → shape
--   Shape.Auto(vertical, hostX, hostY, screenW, screenH) → shape
--        螢幕座標。橫列：上半部往下開、下半部往上開；直列：右半往左、左半往右
--   Shape.Resolve(s, auto) → shape                         s 沒有（nil）就用 auto（測試用；片段 place 照同一條規則）
--   Shape.Normalize(s, auto) → s|nil                       「直直往外＋等於自動方向」清成 nil（繼續跟著列走）
--   Shape.Metrics(hostW, size) → m                         m = { icon, gap, lead, pad, overlap }
--        100% 時圖示＝宿主寬 × 30/45，跟遊戲內建 flyout 同比例，而且跟著按鈕尺寸走
--   Shape.Layout(s, n, m, hostW, hostH, tail?) → lay
--        lay.cells[k] = { x, y }（k = 1..n，tail 時 n+1 是尾端「+」格）
--        lay.rect = { l, b, r, t }（選單框，含 pad；往外的形狀會一路貼回宿主邊並重疊 overlap）
--        lay.n, lay.count, lay.icon, lay.step, lay.run（單位向量）, lay.tail（bool）
--   Shape.EndPoint(lay) → x, y                               選單遠端外緣的中點（轉向握把放這、找最近形狀量這）
--   Shape.Fits(lay, hostX, hostY, screenW, screenH) → bool   螢幕座標；整個選單框都在螢幕內才算
--   Shape.Dist2(ax, ay, bx, by) → number
--   Shape.SWITCH_RATIO = 0.6
--   Shape.ShouldSwitch(curD2, newD2) → bool                新的要「明顯更近」才換（距離平方 < 目前 × 0.6）
--   Shape.Nearest(n, m, hostW, hostH, hostX, hostY, px, py, screenW, screenH, tail?) → shape|nil, d2
--        螢幕座標。16 種裡「不出界」且遠端離游標最近的；全部出界回 nil
--   Shape.HitTest(lay, x, y) → where, index
--        宿主座標。where = "between"（插在 index 之前；index 可以是 n+1＝最後）
--                        | "center"（正中＝取代第 index 顆）| "tail"（尾端「+」格，index＝n+1）| nil（不在選單上）
--        規則：圖示間的空隙＋每顆圖示沿排列方向兩端各 Shape.EDGE（圖示的 10%）算「之間」，中間 80% 算「正中」
--        （決策 I-4；原本是兩端各 25%）。頭尾照舊：第一顆之前、最後一顆之後也是「之間」
--   Shape.EDGE = 0.1                 「之間」在圖示兩端各佔多少（圖示寬的比例）。戰鬥中的落點（Snippets_Edit 的 ENTRY_DROP_PRE）
--                                     在載入時拿同一個數字組進片段字串，兩邊不會各算各的
------------------------------------------------------------
local _, ns = ...

local Shape = {}
ns.Shape = Shape

local type, ipairs, floor, min, max = type, ipairs, math.floor, math.min, math.max

Shape.DIR = {
    TOP    = { x = 0,  y = 1 },
    BOTTOM = { x = 0,  y = -1 },
    LEFT   = { x = -1, y = 0 },
    RIGHT  = { x = 1,  y = 0 },
}
local DIR = Shape.DIR

-- 沿邊的兩個方向（第一個也是置中形狀用的 run）
local ALONG = {
    TOP = { "RIGHT", "LEFT" }, BOTTOM = { "RIGHT", "LEFT" },
    LEFT = { "BOTTOM", "TOP" }, RIGHT = { "BOTTOM", "TOP" },
}

Shape.LIST = {}
for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local a = ALONG[side]
    local list = Shape.LIST
    list[#list + 1] = { side = side, run = side, mid = false }
    list[#list + 1] = { side = side, run = a[1], mid = false }
    list[#list + 1] = { side = side, run = a[2], mid = false }
    list[#list + 1] = { side = side, run = a[1], mid = true }
end

-- 基準尺寸：宿主寬 BASE 時的數字。全部跟著 hostW / BASE × size 等比縮放
Shape.M = { ICON = 30, GAP = 4, LEAD = 5, PAD = 3, OVERLAP = 2, BASE = 45 }

-- 「之間」的容差：圖示寬的 10%（圖示 30 → 兩端各 3 單位，加上縫 4 單位＝兩顆之間一共 10 單位寬）。
-- 只認縫的話 4 單位太難瞄（決策 I-4）；改這個數字＝滑鼠與戰鬥中的落點一起變
Shape.EDGE = 0.1

local function perpendicular(a, b)
    return (DIR[a].x == 0) ~= (DIR[b].x == 0)
end

function Shape.Valid(s)
    if type(s) ~= "table" or not DIR[s.side] or not DIR[s.run] then return false end
    if s.mid then
        return s.run == ALONG[s.side][1]
    end
    return s.run == s.side or perpendicular(s.side, s.run)
end

function Shape.Equal(a, b)
    return a.side == b.side and a.run == b.run and (a.mid and true or false) == (b.mid and true or false)
end

function Shape.Id(s)
    if s.mid then return s.side .. "=MID" end
    if s.run == s.side then return s.side end
    return s.side .. ">" .. s.run
end

function Shape.FromId(id)
    if type(id) ~= "string" then return end
    for _, s in ipairs(Shape.LIST) do
        if Shape.Id(s) == id then return { side = s.side, run = s.run, mid = s.mid } end
    end
end

function Shape.Index(s)
    for i, t in ipairs(Shape.LIST) do
        if Shape.Equal(s, t) then return i end
    end
end

function Shape.Straight(side)
    return { side = side, run = side, mid = false }
end

function Shape.Auto(vertical, hostX, hostY, screenW, screenH)
    if vertical then
        return Shape.Straight(hostX > screenW / 2 and "LEFT" or "RIGHT")
    end
    return Shape.Straight(hostY > screenH / 2 and "BOTTOM" or "TOP")
end

function Shape.Resolve(s, auto)
    if Shape.Valid(s) then return s end
    return auto
end

function Shape.Normalize(s, auto)
    if not Shape.Valid(s) then return nil end
    if auto and Shape.Equal(s, auto) and s.run == s.side then return nil end
    return { side = s.side, run = s.run, mid = s.mid and true or false }
end

function Shape.Metrics(hostW, size)
    local M = Shape.M
    local k = (hostW / M.BASE) * (size or 1)
    return {
        icon = M.ICON * k, gap = M.GAP * k, lead = M.LEAD * k,
        pad = M.PAD * k, overlap = M.OVERLAP * k,
    }
end

-- 宿主沿某方向的半長
local function half(dir, hostW, hostH)
    return (dir.x ~= 0) and hostW / 2 or hostH / 2
end

function Shape.Layout(s, n, m, hostW, hostH, tail)
    local d, r = DIR[s.side], DIR[s.run]
    local count = n + (tail and 1 or 0)
    local icon, step = m.icon, m.icon + m.gap
    local cells = {}
    local hd = half(d, hostW, hostH)
    local straight = (s.run == s.side)
    -- 第 k 格沿 r 方向的位置（往外：從宿主邊起算；沿邊：從角起算；置中：整條置中）
    local first
    if straight then
        first = hd + m.lead + icon / 2
    elseif s.mid then
        local total = count * icon + (count - 1) * m.gap
        first = -total / 2 + icon / 2
    else
        first = -half(r, hostW, hostH) + icon / 2
    end
    local normal = straight and 0 or (hd + m.lead + icon / 2)
    for k = 1, count do
        local a = first + (k - 1) * step
        cells[k] = { x = d.x * normal + r.x * a, y = d.y * normal + r.y * a }
    end
    -- 選單框：所有格的外接矩形 + pad
    local l, b, rr, t = math.huge, math.huge, -math.huge, -math.huge
    local hi = icon / 2 + m.pad
    for k = 1, count do
        local c = cells[k]
        l, rr = min(l, c.x - hi), max(rr, c.x + hi)
        b, t = min(b, c.y - hi), max(t, c.y + hi)
    end
    if straight then
        -- 往外的形狀貼回宿主邊（再壓進去 overlap），選單看起來是從按鈕長出來的
        local edge = hd - m.overlap
        if d.x > 0 then l = min(l, edge) elseif d.x < 0 then rr = max(rr, -edge)
        elseif d.y > 0 then b = min(b, edge) else t = max(t, -edge) end
    end
    return {
        shape = s, n = n, count = count, tail = tail and true or false,
        icon = icon, step = step, pad = m.pad, run = r,
        cells = cells, rect = { l = l, b = b, r = rr, t = t },
    }
end

function Shape.EndPoint(lay)
    local c, r = lay.cells[lay.count], lay.run
    local o = lay.icon / 2 + lay.pad
    return c.x + r.x * o, c.y + r.y * o
end

function Shape.Fits(lay, hostX, hostY, screenW, screenH)
    local R, e = lay.rect, 0.5
    return hostX + R.l >= -e and hostY + R.b >= -e
       and hostX + R.r <= screenW + e and hostY + R.t <= screenH + e
end

function Shape.Dist2(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

Shape.SWITCH_RATIO = 0.6

function Shape.ShouldSwitch(curD2, newD2)
    if curD2 == nil then return true end
    return newD2 < curD2 * Shape.SWITCH_RATIO
end

function Shape.Nearest(n, m, hostW, hostH, hostX, hostY, px, py, screenW, screenH, tail)
    local best, bestD2
    for _, s in ipairs(Shape.LIST) do
        local lay = Shape.Layout(s, n, m, hostW, hostH, tail)
        if Shape.Fits(lay, hostX, hostY, screenW, screenH) then
            local ex, ey = Shape.EndPoint(lay)
            local d2 = Shape.Dist2(hostX + ex, hostY + ey, px, py)
            if not bestD2 or d2 < bestD2 then best, bestD2 = s, d2 end
        end
    end
    if not best then return nil end
    return { side = best.side, run = best.run, mid = best.mid }, bestD2
end

function Shape.HitTest(lay, x, y)
    local R = lay.rect
    if x < R.l or x > R.r or y < R.b or y > R.t then return nil end
    local r, c1 = lay.run, lay.cells[1]
    -- 沿排列方向、從第 1 格起點邊量的距離
    local s = (x - c1.x) * r.x + (y - c1.y) * r.y + lay.icon / 2
    if s < 0 then return "between", 1 end
    local k = floor(s / lay.step) + 1
    local within = s - (k - 1) * lay.step
    if k > lay.n then
        if lay.tail and k == lay.n + 1 and within <= lay.icon then return "tail", lay.n + 1 end
        return "between", lay.n + 1
    end
    if within > lay.icon then return "between", k + 1 end
    local f = within / lay.icon
    if f < Shape.EDGE then return "between", k end
    if f > 1 - Shape.EDGE then return "between", k + 1 end
    return "center", k
end
