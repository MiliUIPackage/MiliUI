-- Modules/Layout.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Layout_test.lua
-- 前半：純函式（動作格身分、層級、隱藏的放回原位、身分 → entry）。
-- 後半：整合（Tests/game.lua）—— 照 TOC 載入真的模組跑在受限環境 harness 上，送 PLAYER_LOGIN，
--       驗 Layout 發佈的屬性跟片段讀的對得上：掛上、綁鍵、選單層級、戰鬥中加入後脫戰讀回存檔、解散刪除、
--       脫戰拖宿主到別格跟過去、丟掉刪除、換頁睡著。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Layout_test")
local check, eq = T.check, T.eq

------------------------------------------------------------
-- 純函式
------------------------------------------------------------
local g0 = G.New()
local ns0 = g0.Boot()
local Layout = ns0.Layout

eq("LeadOf 法術", Layout.LeadOf("spell", 133), "spell:133")
eq("LeadOf 巨集沒有子類型：巨集編號（穩定）", Layout.LeadOf("macro", 118), "macro:118")
eq("LeadOf 巨集帶法術子類型：只認種類（編號會隨條件變）", Layout.LeadOf("macro", 133, "spell"), "macro")
eq("LeadOf 插件側拿得到坐騎編號也只認種類（受限版只給種類，審查 B1）", Layout.LeadOf("summonmount", 50), "summonmount")
eq("LeadOf 戰寵", Layout.LeadOf("summonpet", "BattlePet-0-1"), "summonpet")
eq("LeadOf 套裝", Layout.LeadOf("equipmentset", "Tank"), "equipmentset")
eq("LeadOf 一鍵輔助（受限版給的是目前建議的法術）", Layout.LeadOf("spell", 1229376, "assistedcombat"), "assistedcombat")
eq("LeadOf 外觀照給編號（safe 種類）", Layout.LeadOf("outfit", 3), "outfit:3")
eq("LeadOf 只有種類（受限環境的坐騎）", Layout.LeadOf("summonmount", nil), "summonmount")
eq("LeadOf 空格", Layout.LeadOf(nil), nil)
eq("LeadFromEntry 坐騎", Layout.LeadFromEntry({ kind = "mount", id = 5 }), "summonmount")
eq("LeadFromEntry 寵物", Layout.LeadFromEntry({ kind = "battlepet", id = "BattlePet-0-1" }), "summonpet")
eq("LeadFromEntry 物品", Layout.LeadFromEntry({ kind = "item", id = 5512 }), "item:5512")
eq("LeadFromEntry 巨集", Layout.LeadFromEntry({ kind = "macro", id = "x", text = "" }), "macro")
eq("MenuLevel 至少蓋過文字層", Layout.MenuLevel({ 3, 4 }), 520)
eq("MenuLevel 取最高", Layout.MenuLevel({ 3, 700, 4 }), 720)
eq("KeyList", Layout.KeyList({ "1", "SHIFT-2" }), ";1;SHIFT-2;")
eq("KeyList 空", Layout.KeyList({}), nil)
do
    local full = { "a", "b", "c", "d", "e" }
    local vis = { 1, 3, 5 }                       -- b、d 藏著
    local m = Layout.Merge(full, vis, { "a", "x", "c", "e" })
    eq("Merge 藏著的放回原位", table.concat(m, ""), "abxdce")
    m = Layout.Merge(full, vis, { "e" })
    eq("Merge 前面少了：夾在尾端", table.concat(m, ""), "ebd")
    m = Layout.Merge({ "a", "b" }, { 1, 2 }, { "b", "a" })
    eq("Merge 沒有藏的＝新清單", table.concat(m, ""), "ba")
end
do
    local mi = function(i) if i == 7 then return "Heal", "/cast Renew" end end
    local e = Layout.FromIdent("spell:133")
    check("FromIdent 法術", e and e.kind == "spell" and e.id == 133)
    e = Layout.FromIdent("macro:7", mi)
    check("FromIdent 巨集照編號找回名稱與內文", e and e.id == "Heal" and e.text == "/cast Renew")
    eq("FromIdent 巨集不在了", Layout.FromIdent("macro:8", mi), nil)
    e = Layout.FromIdent("equipmentset:Tank")
    check("FromIdent 套裝", e and e.id == "Tank")
    eq("FromIdent 壞字串", Layout.FromIdent("macro#abc", mi), nil)
end
eq("載入與啟動沒有錯誤", #ns0.errors, 0, ns0.errors[1])

------------------------------------------------------------
-- 整合：建立、掛上、綁鍵
------------------------------------------------------------
local g = G.New()
g.bar[61] = { "spell", 100 }
g.bar[62] = { "spell", 200 }
g.keys["MULTIACTIONBAR1BUTTON1"] = { "F" }
local ns = g.Boot()
local root, W = g.root, g.W
check("root 建好", root ~= nil)
check("子程序裝上", type(root.attrs["sub-place"]) == "string")
eq("沒有 flyout 時不建框", ns.Frames.count, 0)
check("沒有 flyout：動作按鈕一顆都不包、不掛換頁驅動器（決策 R1-3）", ns.Root.wraps["ActionButton1:OnClick"] == nil and not ns.Layout.Wrapped() and ns.Pager.frame == nil)

local p = ns.profile
p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
ns.Model.Add(p.flyouts[1], { kind = "item", id = 5512 })
ns.Layout.All("test")
check("第一個 flyout：宿主都包上了", ns.Root.wraps["ActionButton1:OnClick"] == true and ns.Root.wraps["MultiBarBottomLeftButton12:OnReceiveDrag"] == true)
check("第一個 flyout：換頁驅動器掛上", ns.Pager.frame ~= nil and ns.Pager.frame.driver ~= nil)
eq("建了一組框", ns.Frames.count, 1)
eq("掛到放著 main 的那顆", root.attrs.host1, "MultiBarBottomLeftButton1")
eq("rt.host", ns.Layout.rt.host[1], "MultiBarBottomLeftButton1")
eq("lead 從動作格讀", root.attrs.lead1, "spell:100")
eq("數量", root.attrs.count1, 3)
eq("宿主的鍵", root.attrs["bkeys-MultiBarBottomLeftButton1"], ";F;")
eq("平時綁定：F → grip", W:BindingsOf(root), "F>MiliUIFlyoutsGrip1:F")
eq("自動方向（下半部往上開）", root.attrs["way-MultiBarBottomLeftButton1"], "TOP")
eq("按鈕寬（UIParent 單位）", root.attrs["bw-MultiBarBottomLeftButton1"], 45)
eq("選單層級蓋過文字層", root.attrs.mlevel, 520)
eq("entry 身分", W.frames.MiliUIFlyoutsEntry1_3.attrs.ident, "item:5512")
eq("entry 施放屬性", W.frames.MiliUIFlyoutsEntry1_3.attrs.item, "item:5512")
eq("holds", root.attrs.holds1, ";spell:100;spell:133;item:5512;")
eq("挑選鍵計畫", root.attrs.pkn1, 3)
-- 開合（點宿主）
local host = g.buttons.MultiBarBottomLeftButton1
W:Click(host, "LeftButton", true)
W:Click(host, "LeftButton", false)
check("點宿主開", W.frames.MiliUIFlyoutsMenu1.shown)
check("Display 收到開啟（射程輪詢掛上）", #g.tickers > 0)
W:Press("2", true); W:Press("2", false)
check("按 2 施放並關閉", not W.frames.MiliUIFlyoutsMenu1.shown and W.actions[#W.actions].spell == 133)
eq("上次用的記進角色資料", ns.Profiles.mgr:Char().last[ns.Model.FlyKey(p.flyouts[1])].id, 133)

------------------------------------------------------------
-- 戰鬥中加入 → 脫戰讀回存檔
------------------------------------------------------------
g.SetCombat(true)
g.Fire("PLAYER_REGEN_DISABLED")
W.cursor = { "spell", 1, "spell", 2061, 2061 }
W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
eq("戰鬥中加入", root.attrs.count1, 4)
eq("存檔還沒動（等脫戰）", #p.flyouts[1].entries, 3)
check("記成待讀回", ns.Layout.rt.dirty[1])
local v0 = #W.violations
W:Drag(W.frames.MiliUIFlyoutsEntry1_2, "OnDragStart")
eq("戰鬥中拖出", root.attrs.count1, 3)
eq("插件側零違規", #W.violations, v0)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
g.RunTimers()
local ids = {}
for _, e in ipairs(p.flyouts[1].entries) do ids[#ids + 1] = e.kind .. e.id end
eq("脫戰讀回存檔", table.concat(ids, ","), "spell100,item5512,spell2061")
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])

------------------------------------------------------------
-- 戰鬥中拖到解散 → 脫戰從存檔刪掉
------------------------------------------------------------
p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
ns.Layout.All("test")
eq("第二個掛上", root.attrs.host2, "MultiBarBottomLeftButton2")
g.SetCombat(true)
W:Drag(W.frames.MiliUIFlyoutsEntry2_2, "OnDragStart")
eq("解散", root.attrs.gone2, true)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
g.RunTimers()
eq("脫戰後存檔刪掉", #p.flyouts, 1)
eq("第二組框清空", root.attrs.count2, 0)
eq("第二組不掛", root.attrs.host2, nil)

------------------------------------------------------------
-- 脫戰：把宿主拖到別格（Follow 跟過去）、丟掉（刪除）
------------------------------------------------------------
g.cursor = { "spell", 1, "spell", 100, 100 }   -- 拿起
g.bar[61] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 61)
g.RunTimers()
eq("拿在手上：卸下", root.attrs.host1, nil)
check("記成拿在手上", next(ns.Follow.carry) ~= nil)
g.bar[64] = { "spell", 100 }                   -- 放到 MultiBarBottomLeftButton4
g.cursor = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 64)
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("跟過去", root.attrs.host1, "MultiBarBottomLeftButton4")
check("不再拿在手上", next(ns.Follow.carry) == nil)
-- 放到主快捷列：記下絕對格號
g.cursor = { "spell", 1, "spell", 100, 100 }
g.bar[64] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 64)
g.RunTimers()
g.bar[3] = { "spell", 100 }
g.cursor = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 3)
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("放到主快捷列", root.attrs.host1, "ActionButton3")
eq("記下格號", p.flyouts[1].slot, 3)
eq("page 對照", root.attrs["page-3"], 1)
-- 換頁：睡著（片段），脫戰佈置也維持睡著
g.SetPage(2)
W:SetState(ns.Pager.frame, "page", "2")
eq("換頁睡著", root.attrs.host1, nil)
ns.Layout.All("test")
eq("脫戰佈置：別頁的仍睡著", ns.Layout.rt.why[1], "asleep")
eq("沒有被刪", #p.flyouts, 1)
g.SetPage(1)
W:SetState(ns.Pager.frame, "page", "1")
eq("換回來掛上", root.attrs.host1, "ActionButton3")
-- 丟掉
g.cursor = { "spell", 1, "spell", 100, 100 }
g.bar[3] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 3)
g.RunTimers()
g.cursor = nil
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("丟掉＝刪除（地雷 13）", #p.flyouts, 0)
eq("框清空", root.attrs.count1, 0)
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])

------------------------------------------------------------
-- 失聯（換天賦，main 從列上消失、不是拿在手上）→ 資料留著；回來就掛回去
------------------------------------------------------------
g.bar[65] = { "spell", 300 }
p.flyouts[1] = ns.Model.New({ kind = "spell", id = 300 }, { kind = "spell", id = 301 })
ns.Layout.All("test")
eq("掛上", root.attrs.host1, "MultiBarBottomLeftButton5")
g.bar[65] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 65)
g.RunTimers()
eq("失聯：卸下", root.attrs.host1, nil)
eq("失聯：原因", ns.Layout.rt.why[1], "lost")
eq("失聯：資料留著", #p.flyouts, 1)
g.bar[66] = { "spell", 300 }
g.Fire("ACTIONBAR_SLOT_CHANGED", 66)
g.RunTimers()
eq("回來就掛回去", root.attrs.host1, "MultiBarBottomLeftButton6")
-- 滑鼠指向巨集那種無關的格子變動不觸發整理（地雷 49）
local n0 = 0
local orig = ns.Layout.All
ns.Layout.All = function(...) n0 = n0 + 1; return orig(...) end
g.bar[70] = { "macro", 3, "spell" }
g.Fire("ACTIONBAR_SLOT_CHANGED", 70)
g.RunTimers()
eq("無關的格子變動不整理", n0, 0)
ns.Layout.All = orig

------------------------------------------------------------
-- 點選單外面就關閉（脫戰）
------------------------------------------------------------
local host6 = g.buttons.MultiBarBottomLeftButton6
W:Click(host6, "LeftButton", false)
check("開著", W.frames.MiliUIFlyoutsMenu1.shown)
local listener
for _, f in ipairs(g.anon) do if f.events and f.events.GLOBAL_MOUSE_DOWN then listener = f end end
check("開著時才聽全域滑鼠", listener ~= nil)
W.frames.MiliUIFlyoutsMenu1.mouseOver = true
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_DOWN")
check("點在選單上不關", W.frames.MiliUIFlyoutsMenu1.shown)
W.frames.MiliUIFlyoutsMenu1.mouseOver = false
listener.scripts.OnEvent(listener, "GLOBAL_MOUSE_DOWN")
check("點外面關閉", not W.frames.MiliUIFlyoutsMenu1.shown)
check("關了就不聽", not listener.events.GLOBAL_MOUSE_DOWN)
------------------------------------------------------------
-- 游標上有東西（脫戰）：carrying 旗標 → 點宿主交還給遊戲；進戰清掉
------------------------------------------------------------
g.cursor = { "item", 5512 }
g.Fire("CURSOR_CHANGED")
eq("游標事件當下不寫屬性（可能在暴雪的流程裡）", root.attrs.carrying, nil)
g.RunTimers()
eq("下一幀：carrying", root.attrs.carrying, true)
local c0 = g.casts or 0
W:Click(host6, "LeftButton", false)
check("carrying：點宿主不開選單、交還給遊戲", not W.frames.MiliUIFlyoutsMenu1.shown and (g.casts or 0) == c0 + 1)
g.Fire("PLAYER_REGEN_DISABLED")
eq("進戰前清掉 carrying", root.attrs.carrying, nil)
g.cursor = nil
g.Fire("CURSOR_CHANGED")
g.RunTimers()

------------------------------------------------------------
-- 綁定事件：自己的覆蓋綁定觸發的不重排（地雷 25／26 的迴圈）；宿主的鍵真的改了才重排
------------------------------------------------------------
local runs = 0
local orig2 = ns.Layout.All
ns.Layout.All = function(...) runs = runs + 1; return orig2(...) end
W:Click(host6, "LeftButton", false)
g.Fire("UPDATE_BINDINGS")
g.RunTimers()
eq("開合重綁觸發的事件不重排", runs, 0)
g.keys["MULTIACTIONBAR1BUTTON6"] = { "G" }
g.Fire("UPDATE_BINDINGS")
g.RunTimers()
eq("宿主的鍵改了才重排", runs, 1)
eq("新的鍵發佈", root.attrs["bkeys-MultiBarBottomLeftButton6"], ";G;")
check("新的鍵綁到 grip", W:BindingsOf(root):find("G>MiliUIFlyoutsGrip1:G", 1, true) ~= nil)
ns.Layout.All = orig2

------------------------------------------------------------
-- 戰鬥閘：戰鬥中的佈置記 pending、零違規；脫戰結算一次
------------------------------------------------------------
g.SetCombat(true)
local v1 = #W.violations
local ok = ns.Layout.All("settings")
check("戰鬥中佈置回 false", not ok)
eq("記成 pending", ns.Root.Pending()[1], "layout")
eq("戰鬥中插件側沒碰保護框", #W.violations, v1)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
eq("脫戰結算掉 pending", #ns.Root.Pending(), 0)
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])
eq("沒有 soft error", #W.softErrors, 0, W.softErrors[1])

T.done()
