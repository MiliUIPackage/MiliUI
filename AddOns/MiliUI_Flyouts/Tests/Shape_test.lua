-- Core/Shape.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Shape_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Shape_test")
local check, eq, near = T.check, T.eq, T.near

local ns = Env.Load(Env.Pure(), { "Core/Shape.lua" })
local S = ns.Shape

-- 固定的整數尺寸，座標好手算：宿主 45×45、圖示 30、間距 4、離宿主 5、pad 3、重疊 2
local m = { icon = 30, gap = 4, lead = 5, pad = 3, overlap = 2 }
local function sh(side, run, mid) return { side = side, run = run or side, mid = mid or false } end
local function cell(lay, k) local c = lay.cells[k]; return c.x, c.y end

------------------------------------------------------------
-- 16 種形狀
------------------------------------------------------------
eq("16 種", #S.LIST, 16)
local ids = {}
for i, s in ipairs(S.LIST) do
    check("LIST[" .. i .. "] 合法", S.Valid(s))
    local id = S.Id(s)
    check("Id 不重複 " .. id, not ids[id]); ids[id] = true
    local back = S.FromId(id)
    check("FromId 來回 " .. id, back and S.Equal(back, s))
    eq("Index " .. id, S.Index(s), i)
end
eq("Id 往外", S.Id(sh("TOP")), "TOP")
eq("Id 沿邊", S.Id(sh("TOP", "LEFT")), "TOP>LEFT")
eq("Id 置中", S.Id(sh("LEFT", "BOTTOM", true)), "LEFT=MID")
eq("FromId 壞的", S.FromId("TOP>BOTTOM"), nil)
eq("FromId 非字串", S.FromId(3), nil)
check("反方向不合法", not S.Valid(sh("TOP", "BOTTOM")))
check("置中 run 不對不合法", not S.Valid(sh("TOP", "LEFT", true)))
check("缺欄位不合法", not S.Valid({ side = "TOP" }))
check("非表不合法", not S.Valid("TOP"))
check("Equal 把 nil mid 當 false", S.Equal({ side = "TOP", run = "TOP" }, sh("TOP")))

------------------------------------------------------------
-- Metrics
------------------------------------------------------------
near("100% 圖示＝宿主 2/3", S.Metrics(45, 1).icon, 30)
near("宿主變小跟著縮", S.Metrics(36, 1.5).icon, 36)
near("150%＝跟宿主一樣大", S.Metrics(45, 1.5).icon, 45)
near("間距也縮放", S.Metrics(90, 1).gap, 8)

------------------------------------------------------------
-- 每格座標（以宿主中心為原點）
------------------------------------------------------------
local L1 = S.Layout(sh("TOP"), 3, m, 45, 45)
local x, y = cell(L1, 1); near("往上 1 x", x, 0); near("往上 1 y", y, 42.5)
x, y = cell(L1, 3); near("往上 3 y", y, 110.5)
near("往上 rect 下緣貼回宿主並重疊", L1.rect.b, 20.5)
near("往上 rect 上緣", L1.rect.t, 128.5)
near("往上 rect 左", L1.rect.l, -18)
eq("沒有尾格", L1.count, 3)

local L2 = S.Layout(sh("RIGHT"), 2, m, 45, 45)
x, y = cell(L2, 2); near("往右 2 x", x, 76.5); near("往右 2 y", y, 0)
near("往右 rect 左緣貼回宿主", L2.rect.l, 20.5)

local L2b = S.Layout(sh("BOTTOM"), 1, m, 45, 45)
x, y = cell(L2b, 1); near("往下 1 y", y, -42.5)
near("往下 rect 上緣貼回宿主", L2b.rect.t, -20.5)
local L2c = S.Layout(sh("LEFT"), 1, m, 45, 45)
near("往左 rect 右緣貼回宿主", L2c.rect.r, -20.5)

local L3 = S.Layout(sh("TOP", "RIGHT"), 3, m, 45, 45)
x, y = cell(L3, 1); near("沿上邊往右 1 x（從左角起）", x, -7.5); near("沿上邊往右 1 y", y, 42.5)
x = cell(L3, 3); near("沿上邊往右 3 x", x, 60.5)
near("沿邊 rect 不貼回宿主", L3.rect.b, 24.5)

local L4 = S.Layout(sh("TOP", "LEFT"), 3, m, 45, 45)
x = cell(L4, 1); near("沿上邊往左 1 x（從右角起）", x, 7.5)
x = cell(L4, 3); near("沿上邊往左 3 x", x, -60.5)

local L5 = S.Layout(sh("LEFT", "BOTTOM"), 2, m, 45, 45)
x, y = cell(L5, 1); near("沿左邊往下 1 x", x, -42.5); near("沿左邊往下 1 y", y, 7.5)
x, y = cell(L5, 2); near("沿左邊往下 2 y", y, -26.5)

local L6 = S.Layout(sh("BOTTOM", "RIGHT", true), 3, m, 45, 45)
x, y = cell(L6, 1); near("下方置中 1 x", x, -34); near("下方置中 1 y", y, -42.5)
x = cell(L6, 2); near("下方置中 2 x", x, 0)
x = cell(L6, 3); near("下方置中 3 x", x, 34)

local L7 = S.Layout(sh("RIGHT", "BOTTOM", true), 2, m, 45, 45)
x, y = cell(L7, 1); near("右方置中 1 y（往下排）", y, 17); near("右方置中 1 x", x, 42.5)

-- 尾端「+」格：第 n+1 格，置中形狀連它一起置中
local L8 = S.Layout(sh("TOP"), 2, m, 45, 45, true)
eq("尾格算進 count", L8.count, 3)
x, y = cell(L8, 3); near("尾格位置", y, 110.5)
local L9 = S.Layout(sh("BOTTOM", "RIGHT", true), 2, m, 45, 45, true)
x = cell(L9, 1); near("置中含尾格", x, -34)

-- 非正方形宿主（直的按鈕）
local L10 = S.Layout(sh("RIGHT", "TOP"), 1, m, 20, 60)
x, y = cell(L10, 1); near("窄宿主沿右邊往上 x", x, 10 + 5 + 15); near("窄宿主沿右邊往上 y（從下角起）", y, -30 + 15)

------------------------------------------------------------
-- 遠端與出界
------------------------------------------------------------
local ex, ey = S.EndPoint(L1)
near("遠端 x", ex, 0); near("遠端 y", ey, 128.5)
check("螢幕中間放得下", S.Fits(L1, 500, 400, 1024, 768))
check("貼近上緣放不下", not S.Fits(L1, 500, 700, 1024, 768))
check("剛好貼齊算放得下", S.Fits(L1, 500, 768 - 128.5, 1024, 768))
check("往下開在底部放不下", not S.Fits(S.Layout(sh("BOTTOM"), 3, m, 45, 45), 500, 50, 1024, 768))
check("左緣", not S.Fits(S.Layout(sh("LEFT"), 1, m, 45, 45), 30, 400, 1024, 768))

------------------------------------------------------------
-- 自動方向
------------------------------------------------------------
eq("橫列在上半往下", S.Id(S.Auto(false, 500, 700, 1024, 768)), "BOTTOM")
eq("橫列在下半往上", S.Id(S.Auto(false, 500, 50, 1024, 768)), "TOP")
eq("直列在右半往左", S.Id(S.Auto(true, 1000, 400, 1024, 768)), "LEFT")
eq("直列在左半往右", S.Id(S.Auto(true, 20, 400, 1024, 768)), "RIGHT")
eq("Resolve 沒指定用自動", S.Id(S.Resolve(nil, sh("TOP"))), "TOP")
eq("Resolve 有指定用指定", S.Id(S.Resolve(sh("LEFT", "TOP"), sh("TOP"))), "LEFT>TOP")
eq("Normalize 等於自動往外＝清掉", S.Normalize(sh("TOP"), sh("TOP")), nil)
eq("Normalize 往外但不等於自動＝保留", S.Id(S.Normalize(sh("LEFT"), sh("TOP"))), "LEFT")
eq("Normalize 沿邊保留", S.Id(S.Normalize(sh("TOP", "RIGHT"), sh("TOP"))), "TOP>RIGHT")
eq("Normalize 壞的", S.Normalize(sh("TOP", "BOTTOM"), sh("TOP")), nil)

------------------------------------------------------------
-- 最接近游標的合法形狀、明顯更近才換
------------------------------------------------------------
local best, d2 = S.Nearest(3, m, 45, 45, 500, 400, 1000, 400, 1024, 768)
eq("游標在右邊＝往右", best and S.Id(best), "RIGHT")
near("距離平方", d2, (1000 - (500 + 128.5)) ^ 2)
best = S.Nearest(3, m, 45, 45, 500, 400, 500, 0, 1024, 768)
eq("游標在下面＝往下", best and S.Id(best), "BOTTOM")
best = S.Nearest(3, m, 45, 45, 950, 400, 1024, 400, 1024, 768)
check("右邊放不下就不選往右", best and best.side ~= "RIGHT" and S.Fits(S.Layout(best, 3, m, 45, 45), 950, 400, 1024, 768))
best = S.Nearest(3, m, 45, 45, 500, 400, 500, 400, 30, 30)
eq("哪裡都放不下回 nil", best, nil)
check("ShouldSwitch 明顯更近", S.ShouldSwitch(100, 59))
check("ShouldSwitch 只近一點不換", not S.ShouldSwitch(100, 60))
check("ShouldSwitch 還沒有目前的", S.ShouldSwitch(nil, 5))
near("Dist2", S.Dist2(0, 0, 3, 4), 25)

------------------------------------------------------------
-- 落點命中：兩端各 Shape.EDGE（10%）＝之間、中間 80%＝正中（決策 I-4；以前是兩端各 25%）
------------------------------------------------------------
local function hit(lay, hx, hy) local w, i = S.HitTest(lay, hx, hy); return tostring(w) .. ":" .. tostring(i) end
eq("EDGE 是 10%", S.EDGE, 0.1)
-- 第 1 格 y 從 27.5 到 57.5
eq("第 1 格靠宿主那 10% 內", hit(L1, 0, 30), "between:1")
eq("第 1 格正中", hit(L1, 0, 42.5), "center:1")
eq("第 1 格中間一半的邊緣內", hit(L1, 0, 27.5 + 30 * 0.26), "center:1")
eq("I-4：以前算「之間」的 20% 處現在是正中", hit(L1, 0, 27.5 + 30 * 0.2), "center:1")
eq("I-4：遠端 80% 處也是正中", hit(L1, 0, 27.5 + 30 * 0.8), "center:1")
eq("I-4：剛過 10% 是正中", hit(L1, 0, 27.5 + 30 * 0.11), "center:1")
eq("I-4：10% 以內是之間", hit(L1, 0, 27.5 + 30 * 0.09), "between:1")
eq("I-4：遠端 10% 以內是之間（插在後面）", hit(L1, 0, 27.5 + 30 * 0.91), "between:2")
eq("第 1 格遠端 10%", hit(L1, 0, 55), "between:2")
do  -- 兩顆之間的「之間」區一共 10 單位寬：第 1 格最後 3＋縫 4＋第 2 格最前 3
    local from, to
    for y10 = 400, 800 do
        local y = y10 / 10
        if hit(L1, 0, y) == "between:2" then from = from or y; to = y end
    end
    near("I-4：兩顆之間的「之間」區寬 10 單位", to - from, 10, 0.25)   -- 取樣間隔 0.1，兩端各差一格
end
eq("兩格之間的空隙", hit(L1, 0, 59.5), "between:2")
eq("宿主與第 1 格之間（重疊區）", hit(L1, 0, 24), "between:1")
eq("第 3 格正中", hit(L1, 0, 110.5), "center:3")
eq("最後一格之後的 pad", hit(L1, 0, 128), "between:4")
eq("框外（上）", hit(L1, 0, 129), "nil:nil")
eq("框外（右）", hit(L1, 19, 42.5), "nil:nil")
eq("框外（宿主本身）", hit(L1, 0, 0), "nil:nil")
eq("尾端「+」格", hit(L8, 0, 110.5), "tail:3")
eq("尾格前的空隙仍是之間", hit(L8, 0, 93.5), "between:3")
-- 沿邊往左：排列方向是 -x
eq("沿邊往左第 2 格正中", hit(L4, -26.5, 42.5), "center:2")
eq("沿邊往左第 2 格靠第 1 格那側", hit(L4, -26.5 + 13, 42.5), "between:2")
eq("沿邊往左第 2 格遠側", hit(L4, -26.5 - 13, 42.5), "between:3")
-- 置中往右
eq("置中第 3 格", hit(L6, 34, -42.5), "center:3")
-- 直的選單：往下排的第 2 格
eq("沿左邊往下第 2 格", hit(L5, -42.5, -26.5), "center:2")

T.done()
