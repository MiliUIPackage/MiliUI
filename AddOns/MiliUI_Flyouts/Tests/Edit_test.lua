-- A3 編輯體驗的純函式（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Edit_test.lua
-- 落點判定（Gap.Hit：有沒有空位、尾端）、遲滯（Gap.Dwell）、重排結果（Gap.Order／Move.Result）、拖出判斷、
-- 「+」格的位置與換邊（Drop.PlateAt）、收不收（Drop.Verdict）、轉向的形狀選擇與遲滯（Turn.Step）、
-- 提示行的組合與錨點（Tooltip）、快速鍵位綁定的鍵名組合與快照還原（KeybindMode）、宿主顯示哪一顆（HostOverlay.Pick）。
-- 這幾支模組不是★純邏輯檔（會建框），所以照 TOC 載入（Tests/game.lua），只呼叫它們的純函式。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Edit_test")
local check, eq = T.check, T.eq

local g0 = G.New()
local ns = g0.Boot()
local Gap, Drop, Move, Turn, Tooltip, KM, HO = ns.Gap, ns.Drop, ns.Move, ns.Turn, ns.Tooltip, ns.KeybindMode, ns.HostOverlay
eq("載入沒有錯誤", #ns.errors, 0, ns.errors[1])

local function list(t) return table.concat(t, ",") end

------------------------------------------------------------
-- Gap：幾何與落點（橫排往右：第 k 格在 x = (k-1)*34）
------------------------------------------------------------
local g = { c1x = 0, c1y = 0, rx = 1, ry = 0, icon = 30, step = 34, pad = 3, straight = false, side = "TOP", edge = 0 }
do
    local x, y = Gap.Cell(g, 3)
    eq("Cell x", x, 68); eq("Cell y", y, 0)
    local l, b, r, t = Gap.Rect(g, 3)
    eq("Rect l", l, -18); eq("Rect r", r, 86); eq("Rect b", b, -18); eq("Rect t", t, 18)
    -- 往外的形狀：框貼回宿主邊（壓進去 overlap）
    local gs = { c1x = 0, c1y = 42, rx = 0, ry = 1, icon = 30, step = 34, pad = 3, straight = true, side = "TOP", edge = 20.5 }
    local _, bb = Gap.Rect(gs, 2)
    eq("往外的形狀貼回宿主邊", bb, 20.5)
end

do  -- 沒有空位
    local w, i = Gap.Hit(g, 3, nil, 0, 0)
    check("正中＝取代第 1 顆", w == "center" and i == 1, w)
    w, i = Gap.Hit(g, 3, nil, -14, 0)
    check("外側 10%＝插在前面", w == "between" and i == 1, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, nil, 14, 0)
    check("另一側 10%＝插在後面", w == "between" and i == 2)
    -- I-4：以前兩端各 25% 都算之間；現在圖示 20% 處（-15＋6）是正中
    w, i = Gap.Hit(g, 3, nil, -9, 0)
    check("I-4：圖示 20% 處＝取代", w == "center" and i == 1, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, nil, 9, 0)
    check("I-4：圖示 80% 處＝取代", w == "center" and i == 1, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, nil, 17, 0)
    check("圖示之間的縫＝之間", w == "between" and i == 2)
    w, i = Gap.Hit(g, 3, nil, 102, 0)
    check("尾端「+」", w == "tail" and i == 4, tostring(w) .. tostring(i))
    eq("選單外＝nil", (Gap.Hit(g, 3, nil, 300, 0)), nil)
    eq("上下超出＝nil", (Gap.Hit(g, 3, nil, 0, 30)), nil)
end

do  -- 空位在第 2 格：畫面是 圖1 空 圖2 圖3 「+」
    local w, i = Gap.Hit(g, 3, 2, 34, 0)
    check("游標在空位上＝留在原地", w == "between" and i == 2)
    w, i = Gap.Hit(g, 3, 2, 68, 0)
    check("畫面第 3 格正中＝第 2 顆", w == "center" and i == 2, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, 68 - 14, 0)
    check("貼著空位那側＝留在原地（不來回跳）", w == "between" and i == 2)
    -- I-4：空位兩側的「留在原地」跟新比例一致：鄰居靠空位那 10% 內留、過了就是取代
    w, i = Gap.Hit(g, 3, 2, 68 - 15 + 2.9, 0)
    check("I-4：鄰居靠空位 10% 內＝留在原地", w == "between" and i == 2, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, 68 - 15 + 3.5, 0)
    check("I-4：過了 10%＝取代鄰居", w == "center" and i == 2, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, 34 - 15 - 1, 0)
    check("I-4：空位前面那道縫＝留在原地", w == "between" and i == 2, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, 34 + 15 + 1, 0)
    check("I-4：空位後面那道縫＝留在原地", w == "between" and i == 2, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, 68 + 14, 0)
    check("第 2 顆後側＝空位移到 3", w == "between" and i == 3, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 2, -14, 0)
    check("空位前面的照舊", w == "between" and i == 1)
    w, i = Gap.Hit(g, 3, 2, 136, 0)
    check("尾端「+」往後挪一格", w == "tail" and i == 4, tostring(w) .. tostring(i))
    w, i = Gap.Hit(g, 3, 4, 102 + 14, 0)
    check("空位在最後：最後一顆後側留在原地", w == "between" and i == 4, tostring(w) .. tostring(i))
end

do  -- 直排往下
    local gv = { c1x = 0, c1y = 0, rx = 0, ry = -1, icon = 30, step = 34, pad = 3, straight = false, side = "RIGHT", edge = 0 }
    local w, i = Gap.Hit(gv, 2, nil, 0, -34)
    check("直排：第 2 顆正中", w == "center" and i == 2)
    w, i = Gap.Hit(gv, 2, nil, 0, -34 - 14)
    check("直排：往下那側＝插在後面", w == "between" and i == 3)
end

do  -- Dwell：停留夠久才承認
    local st = {}
    local w = Gap.Dwell(st, "between", 2, 0, 0.1)
    eq("剛到：還不承認", w, nil)
    w = Gap.Dwell(st, "between", 2, 0.05, 0.1)
    eq("還沒滿", w, nil)
    local wi
    w, wi = Gap.Dwell(st, "between", 2, 0.11, 0.1)
    check("停滿了", w == "between" and wi == 2)
    w, wi = Gap.Dwell(st, "center", 1, 0.12, 0.1)
    check("換了落點：先維持舊的", w == "between" and wi == 2)
    w, wi = Gap.Dwell(st, "center", 1, 0.25, 0.1)
    check("新的停滿", w == "center" and wi == 1)
    w, wi = Gap.Dwell(st, "between", 3, 0.26, 0)
    check("delay 0 立刻", w == "between" and wi == 3)
end

eq("Order 沒有拿走", list(Gap.Order(3)), "1,2,3")
eq("Order 拿走第 2 顆", list(Gap.Order(4, 2, nil)), "1,3,4")
eq("Order 拿走第 2 顆放到最後", list(Gap.Order(4, 2, 4)), "1,3,4,2")
eq("Order 放到最前", list(Gap.Order(4, 2, 1)), "2,1,3,4")
eq("Order 空位超出夾住", list(Gap.Order(3, 1, 9)), "2,3,1")

------------------------------------------------------------
-- Move
------------------------------------------------------------
eq("Result 插到最後", list(Move.Result(4, 2, 4)), "1,3,4,2")
eq("Result 放回原位＝不變", list(Move.Result(4, 2, 2)), "1,2,3,4")
eq("Result 互換（目標在後面）", list(Move.Result(4, 2, nil, 3)), "1,4,3,2")
eq("Result 互換（目標在前面）", list(Move.Result(4, 3, nil, 1)), "3,2,1,4")
check("Outside 在框內", not Move.Outside(g, 3, 130, 0, 15))
check("Outside 右邊超出", Move.Outside(g, 3, 140, 0, 15))
check("Outside 上面超出", Move.Outside(g, 3, 0, 40, 15))
check("Outside 沒有座標不算", not Move.Outside(g, 3, nil, nil, 15))

------------------------------------------------------------
-- Drop
------------------------------------------------------------
do
    local base = function(id) return id == 99 and 98 or id end
    local main, e = { kind = "spell", id = 100 }, { kind = "spell", id = 133 }
    eq("Verdict 新建", Drop.Verdict(nil, e, main), "new")
    eq("Verdict 跟 main 一樣", Drop.Verdict(nil, main, main), "same")
    eq("Verdict 格子是空的", Drop.Verdict(nil, e, nil), "invalid")
    eq("Verdict 游標壞的", Drop.Verdict(nil, { kind = "spell" }, main), "invalid")
    local fly = ns.Model.New(main, e)
    eq("Verdict 加在最後", Drop.Verdict(fly, { kind = "item", id = 5 }, main), "add")
    eq("Verdict 重複", Drop.Verdict(fly, { kind = "spell", id = 133 }, main), "dupe")
    eq("Verdict 基礎法術也算重複", Drop.Verdict({ main = main, entries = { main, { kind = "spell", id = 98 } } }, { kind = "spell", id = 99 }, main, base), "dupe")
    fly.auto = "food"
    eq("Verdict 自動", Drop.Verdict(fly, { kind = "item", id = 5 }, main), "auto")
    fly.auto = nil
    for id = 1, 10 do ns.Model.Add(fly, { kind = "item", id = id }) end
    eq("Verdict 滿了", Drop.Verdict(fly, { kind = "item", id = 50 }, main), "full")
    table.remove(fly.entries, 1)                        -- main 不在了：Add 會先補回，所以 11 顆也算滿
    eq("Verdict main 要補回的也佔一格", Drop.Verdict(fly, { kind = "item", id = 50 }, main), "full")
end

do
    local cx, cy, side = Drop.PlateAt(500, 60, 45, 45, "TOP", false, 1920, 1080)
    check("「+」貼在上方、跟按鈕一樣大的一格", cx == 500 and cy == 60 + 45 + 2 and side == "TOP", cy)
    cx, cy = Drop.PlateAt(500, 60, 45, 45, "TOP", true, 1920, 1080)
    eq("已有 flyout：讓開 grip 露在外面的那截", cy, 60 + 45 + 2 + 45 * 0.15)
    cx, cy, side = Drop.PlateAt(500, 30, 45, 45, "BOTTOM", false, 1920, 1080)
    check("出界就換到對面", side == "TOP" and cy == 30 + 47, side)
    cx, cy, side = Drop.PlateAt(1900, 500, 45, 45, "RIGHT", false, 1920, 1080)
    check("右邊出界換左邊", side == "LEFT" and cx == 1900 - 47)
    cx, cy, side = Drop.PlateAt(500, 500, 45, 45, "nonsense", false, 1920, 1080)
    eq("壞的方向退回上方", side, "TOP")
    check("聯集：兩格之間", Drop.InUnion(0, 0, 10, 10, 20, 0, 10, 10, 10, 0, 2))
    check("聯集：外面", not Drop.InUnion(0, 0, 10, 10, 20, 0, 10, 10, 10, 8, 2))
    local w, i = Drop.FromSnippet("before", 2)
    check("片段 before", w == "between" and i == 2)
    w, i = Drop.FromSnippet("after", 2)
    check("片段 after", w == "between" and i == 3)
    w, i = Drop.FromSnippet("center", 3)
    check("片段 center", w == "center" and i == 3)
    eq("片段 tail", (Drop.FromSnippet("tail", 0)), "tail")
end

------------------------------------------------------------
-- Turn：明顯更近＋停留才換（地雷 47）
------------------------------------------------------------
do
    local st = { cur = "TOP" }
    eq("同一個不換", Turn.Step(st, "TOP", 10, 100, 0), nil)
    eq("不夠近不換", Turn.Step(st, "LEFT", 70, 100, 0), nil)
    eq("夠近：先記著", Turn.Step(st, "LEFT", 50, 100, 0), nil)
    eq("停留不夠", Turn.Step(st, "LEFT", 50, 100, 0.05), nil)
    eq("停滿換掉", Turn.Step(st, "LEFT", 50, 100, 0.09), "LEFT")
    eq("換了之後 cur 跟著變", st.cur, "LEFT")
    eq("候選換人：重新計時", Turn.Step(st, "BOTTOM", 10, 100, 1), nil)
    eq("中途又換回別的", Turn.Step(st, "RIGHT", 10, 100, 1.05), nil)
    eq("RIGHT 自己重新計時", Turn.Step(st, "RIGHT", 10, 100, 1.1), nil)
    eq("RIGHT 停滿", Turn.Step(st, "RIGHT", 10, 100, 1.14), "RIGHT")
    eq("沒有候選", Turn.Step(st, nil, nil, 100, 2), nil)
    local s2 = { cur = nil }
    Turn.Step(s2, "TOP", 5, nil, 0)
    eq("沒有目前距離：照樣要停留", Turn.Step(s2, "TOP", 5, nil, 0.1), "TOP")
end

------------------------------------------------------------
-- Tooltip
------------------------------------------------------------
do
    local L = ns.L
    local h = Tooltip.Hints({ auto = true })
    check("自動：只說會自己填", #h == 1 and h[1] == L["This flyout fills itself."])
    h = Tooltip.Hints({ locked = true, mod = "Shift" })
    check("鎖定：帶修飾鍵", #h == 1 and h[1]:find("Shift", 1, true) ~= nil, h[1])
    h = Tooltip.Hints({ locked = false, mod = "Shift" })
    eq("沒鎖：直接拖", h[1], L["Drag to move it. Drag it off the menu to remove it."])
    h = Tooltip.Hints({ last = true })
    check("倒數第二顆：多一行說明", #h == 2 and h[2] == L["Removing this one ends the flyout."])
    eq("宿主提示行：脫戰兩行", #Tooltip.HostHints(false), 2)
    eq("宿主提示行：戰鬥中不提右鍵", #Tooltip.HostHints(true), 1)
    eq("錨點：往上開的橫排放上面", Tooltip.Anchor("TOP", "RIGHT", false), "ANCHOR_TOP")
    eq("錨點：往下開的橫排放下面", Tooltip.Anchor("BOTTOM", "LEFT", true), "ANCHOR_BOTTOM")
    eq("錨點：往右直直開出去的放上面", Tooltip.Anchor("RIGHT", "RIGHT", false), "ANCHOR_TOP")
    eq("錨點：直排在左半放右邊", Tooltip.Anchor("TOP", "TOP", false), "ANCHOR_RIGHT")
    eq("錨點：直排在右半放左邊", Tooltip.Anchor("LEFT", "BOTTOM", true), "ANCHOR_LEFT")
end

------------------------------------------------------------
-- KeybindMode
------------------------------------------------------------
do
    eq("帶 Shift", KM.Compose("A", false, false, true, false), "SHIFT-A")
    eq("修飾鍵照固定順序", KM.Compose("3", true, true, true, false), "ALT-CTRL-SHIFT-3")
    eq("Backspace＝還原", KM.Compose("BACKSPACE"), "clear")
    eq("Delete＝還原", KM.Compose("DELETE"), "clear")
    eq("Ctrl-Backspace 是一般的鍵", KM.Compose("BACKSPACE", false, true), "CTRL-BACKSPACE")
    eq("單獨修飾鍵不算", KM.Compose("LSHIFT", false, false, true), nil)
    eq("ESC 留給遊戲取消", KM.Compose("ESCAPE"), nil)
    eq("左鍵不算", KM.Compose("LeftButton"), nil)
    eq("右鍵不算", KM.Compose("RightButton"), nil)
    eq("側鍵", KM.Compose("Button4"), "BUTTON4")
    eq("中鍵帶 Alt", KM.Compose("MiddleButton", true), "ALT-BUTTON3")
    eq("滾輪", KM.Compose("MOUSEWHEELUP"), "MOUSEWHEELUP")
    eq("空的", KM.Compose(""), nil)
    local fly = { entries = { { kind = "spell", id = 1 }, { kind = "spell", id = 2, key = "Q" } } }
    local snap = {}
    check("第一次快照", KM.Snapshot(snap, fly))
    fly.entries[1].key = "E"
    fly.entries[2].key = nil
    check("同一個不重拍（保留最早的）", not KM.Snapshot(snap, fly))
    eq("還原了一個", KM.Restore(snap), 1)
    check("鍵回到快照", fly.entries[1].key == nil and fly.entries[2].key == "Q")
end

------------------------------------------------------------
-- HostOverlay.Pick
------------------------------------------------------------
do
    local last = { kind = "spell", id = 1 }
    eq("空了最優先", HO.Pick({ empty = 1, pending = last, showLast = true, last = last, lastIn = true }), "empty")
    eq("戰鬥中選的那顆", HO.Pick({ pending = last, icon = 5 }), "entry")
    eq("上次用的", HO.Pick({ showLast = true, last = last, lastIn = true, icon = 5 }), "last")
    eq("上次那顆不在選單裡：退回自訂圖", HO.Pick({ showLast = true, last = last, lastIn = false, icon = 5 }), "custom")
    eq("上次那顆不在：沒有自訂圖就原本的", HO.Pick({ showLast = true, last = last, lastIn = false }), nil)
    eq("這個 flyout 指定上次用的", HO.Pick({ mode = "last", showLast = false, last = last, lastIn = true }), "last")
    eq("還沒用過", HO.Pick({ showLast = true }), nil)
    eq("自訂圖", HO.Pick({ icon = 136243 }), "custom")
    eq("什麼都沒有", HO.Pick({}), nil)
end

T.done()
