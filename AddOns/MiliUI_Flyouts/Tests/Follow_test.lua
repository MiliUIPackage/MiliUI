-- Modules/Follow.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Follow_test.lua
-- 純函式：宿主挑選（同技能兩顆、藏著的列）、放下後的判定（搬家／留下／丟掉）。
-- 整合（Tests/game.lua）：同技能兩顆只掛一顆、拿起時記下的按鈕放下時優先排除（地雷 14）、
-- 藏著的按鈕不能讓 flyout 留下（地雷 15）、戰鬥中被拿起來的脫戰時收尾。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Follow_test")
local check, eq = T.check, T.eq

local g0 = G.New()
local Follow = g0.Boot().Follow

local function C(name, shown) return { name = name, shown = shown ~= false } end

------------------------------------------------------------
-- Pick
------------------------------------------------------------
local cands = { C("A1"), C("A2"), C("B1", false) }
eq("沒有候選", Follow.Pick(nil), nil)
eq("目前的宿主看得到就不動", Follow.Pick(cands, "A2").name, "A2")
eq("目前的宿主不在名單：第一顆看得到的", Follow.Pick(cands, "X").name, "A1")
eq("排除名單裡的往後挑", Follow.Pick(cands, nil, { A1 = true }).name, "A2")
eq("全被排除：看得到的也行", Follow.Pick(cands, nil, { A1 = true, A2 = true }).name, "A1")
eq("被別的 flyout 佔的跳過", Follow.Pick(cands, nil, nil, { A1 = {} }).name, "A2")
eq("目前的宿主藏著、有別顆看得到：換過去", Follow.Pick({ C("H", false), C("V") }, "H").name, "V")
eq("只有藏著的目前宿主：原地等", Follow.Pick({ C("H", false) }, "H").name, "H")
eq("只有藏著的別顆：也掛（整條列藏著）", Follow.Pick({ C("H", false) }, nil).name, "H")
eq("全被佔", Follow.Pick({ C("A1") }, nil, nil, { A1 = {} }), nil)
eq("被佔的是自己目前的宿主不算", Follow.Pick({ C("A1") }, "A1", nil, { A1 = {} }).name, "A1")

------------------------------------------------------------
-- AfterDrop
------------------------------------------------------------
eq("放到新的看得到的按鈕", Follow.AfterDrop({ C("Old"), C("New") }, { Old = true }).name, "New")
eq("沒放到新的、還有別顆看得到的：留下", Follow.AfterDrop({ C("Old") }, { Old = true }).name, "Old")
eq("只有藏著的按鈕放著：丟掉（地雷 15）", Follow.AfterDrop({ C("Hid", false) }, {}), nil)
eq("宿主那條列本來就藏著：藏著的也算", Follow.AfterDrop({ C("Hid", false) }, {}, true).name, "Hid")
eq("哪裡都沒有：丟掉", Follow.AfterDrop(nil, {}), nil)
eq("被別的佔了也不算", Follow.AfterDrop({ C("New") }, {}, false, { New = {} }), nil)

check("丟棄判定晚於動作格整理（搬家先到）", Follow.DISCARD_DELAY > Follow.SLOT_DELAY)

------------------------------------------------------------
-- 整合：同技能兩顆
------------------------------------------------------------
local g = G.New()
g.bar[61] = { "spell", 100 }
g.bar[63] = { "spell", 100 }      -- 另一顆也放著同一個技能
local ns = g.Boot()
local root = g.root
local p = ns.profile
g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
ns.Layout.All("test")
eq("同技能兩顆只掛一顆（第一顆）", root.attrs.host1, "MultiBarBottomLeftButton1")
eq("另一顆沒掛", root.attrs["host-MultiBarBottomLeftButton3"], nil)
-- 拿起宿主：記下另一顆（3）；放到 5 → 掛 5，不跳到 3（地雷 14）
g.cursor = { "spell", 1, "spell", 100, 100 }
g.bar[61] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 61)
g.RunTimers()
eq("拿在手上", root.attrs.host1, nil)
g.bar[65] = { "spell", 100 }
g.cursor = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 65)
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("放到新按鈕，不跳到本來就有的那顆", root.attrs.host1, "MultiBarBottomLeftButton5")
-- 再拿起、丟掉：3 還看得到放著同技能 → 留下掛 3
g.cursor = { "spell", 1, "spell", 100, 100 }
g.bar[65] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 65)
g.RunTimers()
g.cursor = nil
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("丟掉但別顆看得到放著同技能：留下", root.attrs.host1, "MultiBarBottomLeftButton3")
eq("沒被刪", #g.F, 1)
-- 3 那顆藏起來（整條列藏著）再拿起丟掉：宿主列本來就藏著 → 藏著的也算 —— 這裡只剩它自己被拿走，沒有別顆 ⇒ 刪除
g.cursor = { "spell", 1, "spell", 100, 100 }
g.bar[63] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 63)
g.RunTimers()
g.bar[67] = { "spell", 100 }
g.buttons.MultiBarBottomLeftButton7.shown = false
g.cursor = nil
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("只有藏著的按鈕放著：這個角色不再用", #g.F, 0)
eq("記進最近拿掉的（決策 R2-1、J-2）", #g.Recent(), 1)
eq("清單裡還在（決策 J-2）", ns.store:Get(g.Recent()[1].id) ~= nil, true)
-- 那顆列又顯示出來＝技能「再出現在列上」，會自動接回；這支測試只看判定本身，自動接回在 Review2_test
p.autoBack = false
g.buttons.MultiBarBottomLeftButton7.shown = true

------------------------------------------------------------
-- 整合：戰鬥中拿起、丟掉 → 脫戰時判定
------------------------------------------------------------
g.bar[68] = { "spell", 400 }
g.F[1] = ns.Model.New({ kind = "spell", id = 400 }, { kind = "spell", id = 401 })
ns.Layout.All("test")
eq("掛上", root.attrs.host1, "MultiBarBottomLeftButton8")
g.SetCombat(true)
local b8 = g.buttons.MultiBarBottomLeftButton8
b8.OnDragStart = function() g.bar[68] = nil end
g.W:Drag(b8, "OnDragStart")
eq("戰鬥中拿起：片段卸下", root.attrs.host1, nil)
check("Follow 記下拿在手上（戰鬥）", ns.Follow.carry[g.F[1]] and ns.Follow.carry[g.F[1]].combat)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
g.RunTimers()
eq("脫戰：哪裡都沒有 ⇒ 丟掉刪除", #g.F, 0)
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])

T.done()
