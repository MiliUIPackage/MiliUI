-- A3 編輯體驗的整合情境（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/EditFlow_test.lua
-- 照 TOC 載入真的模組跑在受限環境 harness 上（Tests/game.lua），驗：
--   「+」格：脫戰新建、加在最後、重複／一樣／滿了被拒
--   開著的選單：片段算的落點（插在前面、正中取代＋舊的回游標、尾端「+」）、讓位預覽的空位插入
--   拖曳：拖出＝移除並拿到游標上、拖到尾端＝移到最後、停在正中＝互換、只剩一顆＝解散、進戰同步取消
--   戰鬥中尾端加入 → 脫戰寫回存檔
--   快速鍵位綁定模式：滑過宿主開、按鍵設成自己的鍵、取消還原
--   宿主：提示改寫、名稱蓋掉原生（SetAlpha 可還原）、上次用的、拿起時游標換成畫面上那顆（地雷 17）、換成選單裡某一顆／還原
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("EditFlow_test")
local check, eq = T.check, T.eq

local g = G.New()
g.bar[61] = { "spell", 100 }
g.bar[62] = { "spell", 200 }
g.bar[63] = { "spell", 300 }
-- 宿主原生的名稱字（HostOverlay 只 SetAlpha）
local nameRegion = { alpha = 1 }
function nameRegion:SetAlpha(a) self.alpha = a end
function nameRegion:GetFont() return "font", 10, "OUTLINE" end
g.buttons.MultiBarBottomLeftButton1.Name = nameRegion
local ns = g.Boot()
local W, root = g.W, g.root
local p = ns.profile
local Drop, Move, Gap = ns.Drop, ns.Move, ns.Gap
local B1, B2 = g.buttons.MultiBarBottomLeftButton1, g.buttons.MultiBarBottomLeftButton2

local function ids(fly)
    local out = {}
    for _, e in ipairs(fly.entries) do out[#out + 1] = tostring(e.id) end
    return table.concat(out, ",")
end
local function Cursor(id)
    g.cursor = id and { "spell", 1, "spell", id, id } or nil
    W.cursor = g.cursor
    g.Fire("CURSOR_CHANGED")
    g.RunTimers()
end

eq("啟動沒有錯誤", #ns.errors, 0, ns.errors[1])
eq("脫戰拖放交給插件（plugindrag）", root.attrs.plugindrag, true)
check("Layout 的最小版已拿掉（A4）", ns.Layout.DropFromCursor == nil and ns.Layout.TakeOut == nil)

------------------------------------------------------------
-- 「+」格：新建
------------------------------------------------------------
local tick0 = #g.tickers
Cursor(133)
check("游標有東西才有輪詢", #g.tickers > tick0)
g.focus = B1
g.RunTickers()
check("剛滑到按鈕上：「+」格還沒出現（停 0.15 秒才出，決策 R1-2）", not (Drop.plate and Drop.plate.shown))
g.Linger()
local plate = Drop.plate
check("「+」格出現", plate and plate.shown)
eq("跟快捷鍵一樣大", plate.width, 45)
check("同 strata、level 跟選單一樣", plate.strata == "MEDIUM" and plate.level == 520, plate.level)
check("預覽中（圖示不出提示）", Drop.Active())
Drop.CommitPlate()
g.RunTimers()
eq("新建了一個", #p.flyouts, 1)
local fly = p.flyouts[1]
eq("內容＝〔原動作, 新的〕", ids(fly), "100,133")
eq("游標清掉", g.cursor, nil)
eq("掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
check("「+」格收起", not plate.shown)
Cursor(nil)
check("游標空了：沒有預覽", not Drop.Active())

------------------------------------------------------------
-- 「+」格：加在最後／被拒
------------------------------------------------------------
Cursor(2061)
g.Linger()
check("已有 flyout：仍有「+」", plate.shown)
Drop.CommitPlate()
g.RunTimers()
eq("加在最後", ids(fly), "100,133,2061")
Cursor(133)
g.Linger()
Drop.CommitPlate()
eq("重複：不收", ids(fly), "100,133,2061")
check("重複：游標還在", g.cursor ~= nil)
Cursor(200)
g.focus = B2
g.Linger()
check("沒 flyout 的按鈕放它自己：不建", plate.shown)
Drop.CommitPlate()
eq("一樣的不建", #p.flyouts, 1)
eq("放它自己＝只清游標（審查 邏輯 低-8）", g.cursor, nil)
g.focus = nil
Cursor(nil)

------------------------------------------------------------
-- 開著的選單：片段算的落點
------------------------------------------------------------
W:Click(B1, "LeftButton", false)
eq("選單開著", root.attrs.open, 1)
local set = ns.Frames.Get(1)
Cursor(4000)
W.mouse[set.entries[2]] = { 0.5, 0.05 }         -- 往上開的直排：靠宿主那側的 10% 內＝插在前面（決策 I-4）
W:Drag(set.entries[2], "OnReceiveDrag")
g.RunTimers()
eq("插在第 2 顆前面", ids(fly), "100,4000,133,2061")
eq("游標清掉", g.cursor, nil)
eq("放開那一下會被吃掉", root.attrs["st-setdown"], "MiliUIFlyoutsEntry1_2")
eq("選單仍開著", root.attrs.open, 1)
Cursor(5000)
W.mouse[set.entries[3]] = { 0.5, 0.5 }
W:Drag(set.entries[3], "OnReceiveDrag")
g.RunTimers()
eq("正中＝取代", ids(fly), "100,4000,5000,2061")
check("舊的回到游標", g.cursor and g.cursor[4] == 133)
Cursor(6000)
W:Drag(set.tail, "OnReceiveDrag")
g.RunTimers()
eq("尾端「+」＝加在最後", ids(fly), "100,4000,5000,2061,6000")
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])

------------------------------------------------------------
-- 讓位預覽：游標滑進選單 → 空位跟著走 → 放下插在空位
------------------------------------------------------------
Cursor(7000)
set.menu.mouseOver = true
g.RunTickers()
local s = Gap.sess
check("滑進選單開始讓位", s ~= nil)
set.menu.mouseOver = false
local origMouse = Gap.Mouse
local gx, gy = Gap.Cell(s.g, 2)
Gap.Mouse = function() return gx, gy - 14 end      -- 第 2 顆靠宿主那側（往上開：y 小的那側）
g.now = 1; Gap.Step(0.016)
g.now = 1.2; Gap.Step(0.016)
eq("空位出現在第 2 格", s.gap, 2)
Drop.CommitMenu(1)
g.RunTimers()
eq("放下插在空位", ids(fly), "100,7000,4000,5000,2061,6000")
check("讓位收掉", Gap.sess == nil)
Gap.Mouse = origMouse
Cursor(nil)

------------------------------------------------------------
-- 拖曳：拖出移除、移到最後、互換
------------------------------------------------------------
local function DragStart(i)
    W:Drag(set.entries[i], "OnDragStart")
    g.RunTimers()
end
DragStart(3)
check("開始拖", Move.Active())
eq("拖著的那顆透明", set.entries[3].alpha, 0)
Gap.Mouse = function() return 999, 999 end
Gap.Step(0.016)
Gap.Mouse = origMouse
g.RunTimers()
check("拖出：結束", not Move.Active())
eq("拖出＝移除", ids(fly), "100,7000,5000,2061,6000")
check("拿到游標上", g.cursor and g.cursor[4] == 4000)
eq("透明還原", set.entries[3].alpha, 1)
Cursor(nil)

DragStart(1)
s = Gap.sess
gx, gy = Gap.Cell(s.g, s.n + 2)                   -- 畫面上的尾端「+」
Gap.Mouse = function() return gx, gy end
g.now = 2; Gap.Step(0.016)
g.now = 2.3; Gap.Step(0.016)
g.Fire("GLOBAL_MOUSE_UP")
g.now = 2.5; if Gap.sess then Gap.Step(0.016) end
g.RunTimers()
Gap.Mouse = origMouse
eq("拖到尾端＝移到最後", ids(fly), "7000,5000,2061,6000,100")
check("拖曳結束", not Move.Active())

DragStart(1)
s = Gap.sess
gx, gy = Gap.Cell(s.g, 3)                         -- 空位在第 1 格：畫面第 3 格＝其餘的第 2 顆＝原本第 3 顆
Gap.Mouse = function() return gx, gy end
g.now = 3; Gap.Step(0.016)
g.now = 3.3; Gap.Step(0.016)
check("停在正中：標記目標", s.hi == 2)
g.Fire("GLOBAL_MOUSE_UP")
g.now = 3.5; if Gap.sess then Gap.Step(0.016) end
g.RunTimers()
Gap.Mouse = origMouse
eq("停在正中＝互換", ids(fly), "2061,5000,7000,6000,100")

-- 進戰：拖到一半同步取消（鎖定前最後窗口），插件側零違規
DragStart(2)
check("又開始拖", Move.Active())
local v0 = #W.violations
g.Fire("PLAYER_REGEN_DISABLED")
check("進戰同步取消", not Move.Active() and Gap.sess == nil)
g.SetCombat(true)
eq("插件側零違規", #W.violations, v0)

------------------------------------------------------------
-- 戰鬥中尾端加入 → 脫戰寫回
------------------------------------------------------------
if root.attrs.open ~= 1 then W:Click(B1, "LeftButton", false) end
W.cursor = { "spell", 1, "spell", 8000, 8000 }
W:Drag(set.tail, "OnReceiveDrag")
eq("戰鬥中片段加入", root.attrs.count1, 6)
eq("插件側仍零違規", #W.violations, v0)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
g.RunTimers()
eq("脫戰寫回", ids(fly), "2061,5000,7000,6000,100,8000")
W.cursor = nil

------------------------------------------------------------
-- 只剩一顆＝解散
------------------------------------------------------------
p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
ns.Layout.All("test")
g.RunTimers()
W:Click(B2, "LeftButton", false)
eq("第二個開著", root.attrs.open, 2)
local set2 = ns.Frames.Get(2)
W:Drag(set2.entries[2], "OnDragStart")
g.RunTimers()
Gap.Mouse = function() return 999, 999 end
Gap.Step(0.016)
Gap.Mouse = origMouse
g.RunTimers()
eq("解散：整個刪掉", #p.flyouts, 1)
check("拿到游標上", g.cursor and g.cursor[4] == 201)
Cursor(nil)
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])

------------------------------------------------------------
-- 快速鍵位綁定模式
------------------------------------------------------------
local Q = W:Frame("QuickKeybindFrame", { protected = false })
local cancels = 0
rawset(Q, "CancelBinding", function() cancels = cancels + 1 end)
g.env.QuickKeybindFrame = Q
ns.Layout.Shut()
g.env.EventRegistry:TriggerEvent("QuickKeybindFrame.QuickKeybindModeEnabled")
eq("模式開著：binding 屬性", root.attrs.binding, true)
check("圖示接滾輪", set.entries[1].wheel == true)
B1.mouseOver = true
g.RunTickers()
eq("滑過宿主就開", root.attrs.open, 1)
B1.mouseOver = false
local e2 = set.entries[2]
e2.mouseOver = true
g.Hook(e2, "OnEnter")
check("提示換成綁鍵說明", g.tip.owner == e2)
g.shift = true
g.Hook(Q, "OnKeyDown", "F")
g.shift = false
g.RunTimers()
local orig2 = ns.Layout.rt.vis[1][2]
eq("設成這顆自己的鍵", fly.entries[orig2].key, "SHIFT-F")
eq("片段的鍵跟著換", root.attrs.ek1_2, "SHIFT-F")
g.Hook(Q, "OnKeyDown", "LSHIFT")
eq("單獨修飾鍵不動", fly.entries[orig2].key, "SHIFT-F")
Q:CancelBinding()
g.env.EventRegistry:TriggerEvent("QuickKeybindFrame.QuickKeybindModeDisabled")
g.RunTimers()
eq("取消＝還原", fly.entries[orig2].key, nil)
eq("binding 屬性收掉", root.attrs.binding, nil)
check("滾輪交還", set.entries[1].wheel == false)
g.env.EventRegistry:TriggerEvent("QuickKeybindFrame.QuickKeybindModeEnabled")
g.Hook(e2, "OnEnter")
g.Hook(Q, "OnKeyDown", "Button4")
g.env.EventRegistry:TriggerEvent("QuickKeybindFrame.QuickKeybindModeDisabled")
g.RunTimers()
eq("確定＝保留（側鍵）", fly.entries[orig2].key, "BUTTON4")
e2.mouseOver = false

------------------------------------------------------------
-- 宿主：名稱、提示、上次用的
------------------------------------------------------------
fly.name = "Boom"
ns.HostOverlay.Paint(1)
eq("名稱蓋掉原生的（透明）", nameRegion.alpha, 0)
fly.tipMode = "name"
g.tip:SetOwner(B1)
g.tip:SetAction(61)
eq("提示：只顯示名稱", g.tip.lines[1], "Boom")
eq("提示：底部兩行灰字", #g.tip.lines, 3)
fly.tipMode = nil
fly.name = nil
ns.HostOverlay.Paint(1)
eq("名稱拿掉：原生的還原", nameRegion.alpha, 1)
-- 上次用的
if root.attrs.open ~= 1 then W:Click(B1, "LeftButton", false) end
W:Press("3", true); W:Press("3", false)          -- 第 2 顆有自己的鍵（BUTTON4），「2」沒有綁；挑第 3 顆
local last = ns.Profiles.mgr:Char().last[ns.Model.FlyKey(fly)]
check("記下上次用的", last ~= nil)
p.showLast = true
ns.HostOverlay.PaintAll()
eq("宿主顯示上次用的", (ns.HostOverlay.Shown(1)), "last")
g.tip:SetOwner(B1)
g.tip:SetAction(61)
eq("提示換成那一顆的", g.tip.lines[1], "spell:" .. last.id)

------------------------------------------------------------
-- 地雷 17：拿起「顯示上次用的」宿主 → 游標換成畫面上那顆、變成新的 main
------------------------------------------------------------
Cursor(nil)
local mainId = fly.main.id
g.cursor = { "spell", 1, "spell", mainId, mainId } -- 拿起宿主：游標上是 main
g.bar[61] = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 61)
g.RunTimers()
check("拿在手上", next(ns.Follow.carry) ~= nil)
check("游標換成上次用的那顆", g.cursor and g.cursor[4] == last.id, g.cursor and g.cursor[4])
eq("它變成新的 main", fly.main.id, last.id)
g.bar[64] = { "spell", last.id }
g.cursor = nil
g.Fire("ACTIONBAR_SLOT_CHANGED", 64)
g.Fire("CURSOR_CHANGED")
g.RunTimers()
eq("放下：跟過去", root.attrs.host1, "MultiBarBottomLeftButton4")
p.showLast = false

------------------------------------------------------------
-- 宿主換成選單裡某一顆（真的換格）／還原
------------------------------------------------------------
local before = fly.main.id
local vis = ns.Layout.rt.vis[1]
local pick = (fly.entries[vis[2]].id == before) and 3 or 2
local want = fly.entries[vis[pick]].id
check("換成選單裡另一顆", ns.HostOverlay.UseEntry(1, pick))
g.RunTimers()
eq("格子真的換了", g.bar[64][2], want)
eq("main 換人", fly.main.id, want)
eq("記下原本的", fly.first.id, before)
eq("游標沒留東西", g.cursor, nil)
eq("還掛在同一顆", root.attrs.host1, "MultiBarBottomLeftButton4")
check("還原", ns.HostOverlay.RestoreFirst(1))
g.RunTimers()
eq("格子放回原本的", g.bar[64][2], before)
eq("main 還原", fly.main.id, before)
eq("first 清掉", fly.first, nil)
eq("沒有錯誤", #ns.errors, 0, ns.errors[1])
eq("沒有 soft error", #W.softErrors, 0, W.softErrors[1])

T.done()
