-- 第一輪審查（R1）的回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review1_test.lua
-- 每一段對應審查報告的一筆（編號寫在段落標題），都是「修之前會紅」的情境；底座照遊戲補過的地方
-- （計時器照延遲、背包與玩具、游標形狀、CallMethod 重入、蓄力法術的放開）在這裡也各有一段驗它本身。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review1_test")
local check, eq = T.check, T.eq

local function dump(list)
    local t = {}
    for _, e in ipairs(list) do t[#t + 1] = e.kind .. ":" .. tostring(e.id) .. (e.key and ("[" .. e.key .. "]") or "") end
    return table.concat(t, ",")
end

local function World(setup)
    local g = G.New()
    if setup then setup(g) end
    local ns = g.Boot()
    return g, ns, g.W, g.root, ns.profile
end

-- 帶著存檔「重載」：新的世界、同一份 SavedVariables
local function Reload(g, setup)
    local db = g.env.MiliUI_Flyouts_DB
    local g2 = G.New()
    if setup then setup(g2) end
    g2.env.MiliUI_Flyouts_DB = db
    local ns2 = g2.Boot()
    return g2, ns2
end

local function Cursor(g, id)
    g.cursor = id and { "spell", 1, "spell", id, id } or nil
    g.Fire("CURSOR_CHANGED")
    g.RunTimers()
end

local function Counter(ns, event)
    local c = { n = 0 }
    ns.RegisterCallback(event, "r1-" .. event .. tostring(c), function() c.n = c.n + 1 end)
    return c
end

------------------------------------------------------------
-- 底座：計時器照延遲排（審查 邏輯 四之二 1）
------------------------------------------------------------
do
    local g = World()
    local order = {}
    g.env.C_Timer.After(0.2, function() order[#order + 1] = "a" end)
    g.env.C_Timer.After(0.1, function() order[#order + 1] = "b" end)
    g.env.C_Timer.After(0, function() order[#order + 1] = "c" end)
    g.Advance(0.15)
    eq("底座：推進 0.15 秒只跑到期的、照到期時間", table.concat(order, ""), "cb")
    g.RunTimers()
    eq("底座：RunTimers 跑完剩下的", table.concat(order, ""), "cba")
end

------------------------------------------------------------
-- 底座：CallMethod 接收者裡同步 Execute 是錯誤（審查 邏輯 四之二 4）
------------------------------------------------------------
do
    local g, ns, W = World(function(g) g.bar[61] = { "spell", 100 } end)
    ns.profile.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    ns.Root.On("OnOpen", function() ns.Root.Sub("place", 1) end)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    -- 錯誤從接收者丟出、被 Root.Dispatch 的 xpcall 收進 ns.errors（遊戲裡是錯誤框）
    check("底座：接收者同步 Root.Sub 被抓到", #W.reentry >= 1 and #ns.errors >= 1, W.reentry[1])
end

------------------------------------------------------------
-- secure B1：坐騎當 main 放在主快捷列上，掛著不會被換頁子程序卸下
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[1] = { "summonmount", 50 }    -- 插件側看得到編號；受限版只給種類（harness 照暴雪過濾）
    end)
    p.flyouts[1] = ns.Model.New({ kind = "mount", id = 50 }, { kind = "spell", id = 133 })
    p.flyouts[1].slot = 1
    ns.Layout.All("t")
    eq("B1：lead 照受限版的規則只認種類", root.attrs.lead1, "summonmount")
    eq("B1：主快捷列上的坐騎 flyout 掛著（沒被 page 卸下）", root.attrs.host1, "ActionButton1")
    W:SetState(ns.Pager.frame, "page", "1")
    eq("B1：換頁子程序再跑一次也還掛著", root.attrs.host1, "ActionButton1")
    -- 戰鬥中在這顆上拖放別的東西：settle 認得它還是 main，不當成被拖走
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", 999, 999 }
    W:Drag(g.buttons.ActionButton1, "OnReceiveDrag")
    eq("B1：戰鬥中 settle 不誤判", root.attrs.host1, "ActionButton1")
    g.cursor = nil
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()

    -- 兩邊同一套規則：每一種動作格，片段的 ident ＝ 插件側的 LeadOf（插件側拿不受限的 GetActionInfo）
    W.assistedSpell = 4242
    local cases = {
        { "spell", 133 }, { "spell", 9999, "assistedcombat" }, { "macro", 5 }, { "macro", 133, "spell" },
        { "summonmount", 50 }, { "summonpet", "BattlePet-0-1" }, { "equipmentset", "Tank" }, { "outfit", 3 },
        { "item", 5512 }, { "flyout", 1 }, { "companion", 7 },
    }
    for i, c in ipairs(cases) do
        g.bar[30] = c
        local snip = W:Exec(root, root, W:Handle(root), "self", "return owner:RunAttribute('sub-ident', 30)")
        local plugin = ns.Layout.LeadOf(g.env.GetActionInfo(30))
        eq("B1：片段與插件同一套身分規則 #" .. i .. " " .. c[1], snip, plugin)
    end
    g.bar[30] = nil
end

------------------------------------------------------------
-- secure H1／決策 R1-5：寵物對戰期間不綁宿主的鍵、不開選單
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[1] = { "spell", 100 }
        g.keys["ACTIONBUTTON1"] = { "1" }
    end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    p.flyouts[1].slot = 1
    ns.Layout.All("t")
    eq("H1：平時 1 綁到 grip", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1")
    W:Click(g.buttons.ActionButton1, "LeftButton", false)
    eq("H1：選單開著", root.attrs.open, 1)
    check("H1：驅動器追寵物對戰", ns.Pager.frame.driver and ns.Pager.frame.driver[2]:find("[petbattle]", 1, true) == 1)
    g.SetCombat(true)
    g.petbattle = true
    W:SetState(ns.Pager.frame, "page", "pb")
    eq("H1：進寵物對戰：開著的關掉", root.attrs.open, nil)
    eq("H1：一個鍵都不綁（1–6 讓給寵物技能）", W:BindingsOf(root), "")
    W:Press("1", true)
    eq("H1：按 1 不開選單", root.attrs.open, nil)
    g.petbattle = false
    W:SetState(ns.Pager.frame, "page", "1")
    eq("H1：對戰結束：綁回來", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1")
    g.SetCombat(false)
end

------------------------------------------------------------
-- secure H1（附帶）：載具／覆蓋列時，被藏起來的不分頁列上的宿主不綁鍵（不開一個錨在藏起來的按鈕上的選單）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[1] = { "spell", 100 }; g.bar[61] = { "spell", 200 }
        g.keys["ACTIONBUTTON1"] = { "1" }; g.keys["MULTIACTIONBAR1BUTTON1"] = { "F" }
    end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    p.flyouts[1].slot = 1
    p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.Layout.All("t")
    eq("H1 附帶：平時兩個宿主鍵", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1 F>MiliUIFlyoutsGrip2:F")
    g.SetCombat(true)
    W.api.HasOverrideActionBar = function() return true end
    W.api.GetOverrideBarIndex = function() return 1 end
    g.buttons.MultiBarBottomLeftButton1.shown = false        -- 覆蓋列出來、多的列藏了
    W:SetState(ns.Pager.frame, "page", "o")
    eq("H1 附帶：藏起來的列上的宿主不綁；主列照綁", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1")
    W.api.HasOverrideActionBar = function() return false end
    g.buttons.MultiBarBottomLeftButton1.shown = true
    W:SetState(ns.Pager.frame, "page", "1")
    eq("H1 附帶：覆蓋列收掉就綁回來", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1 F>MiliUIFlyoutsGrip2:F")
    g.SetCombat(false)
end

------------------------------------------------------------
-- secure H2：「點外面就關閉」不把握把、尾端「+」、讓位空位當成外面
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    local set = ns.Frames.Get(1)
    eq("H2：開著", root.attrs.open, 1)
    g.focus = set.tail
    ns.Layout.OnClickOutside()
    eq("H2：點尾端「+」（選單矩形外）不關", root.attrs.open, 1)
    local child = g.env.CreateFrame("Frame", nil, ns.Frames.Art(set.menu))   -- 握把／讓位空位都掛在選單美術層底下
    g.focus = child
    ns.Layout.OnClickOutside()
    eq("H2：點選單美術層底下的框（握把、空位）不關", root.attrs.open, 1)
    g.focus = g.env.UIParent
    ns.Layout.OnClickOutside()
    eq("H2：點別處就關", root.attrs.open, nil)
    g.focus = nil
end

------------------------------------------------------------
-- 邏輯 高-1／secure M2：戰鬥中排著的整套佈置不會被單一 flyout 的蓋掉；隱藏沒有的物品＋戰鬥中背包變動
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.bag[5512] = 1
    p.hideLacking = true
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "item", id = 5512 })
    ns.Model.Add(p.flyouts[1], { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", 2061, 2061 }
    W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    g.cursor = nil
    eq("高-1：戰鬥中加入", root.attrs.count1, 4)
    g.bag[5512] = 0
    g.Fire("BAG_UPDATE_DELAYED"); g.RunTimers()
    ns.Layout.One(1)
    eq("高-1：戰鬥中排著的只有一條整套", table.concat(ns.Root.Pending(), ","), "layout")
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("高-1：脫戰存檔有戰鬥中加的那顆", dump(p.flyouts[1].entries), "spell:100,item:5512,spell:133,spell:2061")
    eq("高-1：讀回之後不再是 dirty", ns.Layout.rt.dirty[1], nil)
    eq("高-1：沒有的物品藏起來（看得到 3 顆）", root.attrs.count1, 3)
end

------------------------------------------------------------
-- 邏輯 高-2／決策 R1-1：同一個技能放兩顆按鈕：建在玩家放的那顆、重載不跳顆、兩個 flyout 不互換
------------------------------------------------------------
do
    local function setup(g) g.bar[61] = { "spell", 100 }; g.bar[63] = { "spell", 100 } end
    local g, ns, W, root, p = World(setup)
    Cursor(g, 133)
    g.focus = g.buttons.MultiBarBottomLeftButton3
    g.Linger()
    check("高-2：「+」出現在 3 號旁", ns.Drop.plate and ns.Drop.plate.shown)
    ns.Drop.CommitPlate(); g.RunTimers()
    eq("高-2：建在玩家放的 3 號", root.attrs.host1, "MultiBarBottomLeftButton3")
    g.focus = nil
    Cursor(g, 144)
    g.focus = g.buttons.MultiBarBottomLeftButton1
    g.Linger()
    ns.Drop.CommitPlate(); g.RunTimers()
    g.focus = nil
    eq("高-2：第二個建在 1 號", root.attrs.host2, "MultiBarBottomLeftButton1")
    local g2, ns2 = Reload(g, setup)
    eq("高-2：重載後第一個還在 3 號", g2.root.attrs.host1, "MultiBarBottomLeftButton3")
    eq("高-2：重載後第二個還在 1 號（內容沒互換）", g2.root.attrs.host2, "MultiBarBottomLeftButton1")
    eq("高-2：內容對得上", ns2.profile.flyouts[1].entries[2].id, 133)
end

------------------------------------------------------------
-- 邏輯 高-3：戰鬥中互換／取代／拖出再放回，鍵跟著圖示走
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Model.Add(p.flyouts[1], { kind = "spell", id = 134 })
    p.flyouts[1].entries[2].key = "Q"
    p.flyouts[1].entries[3].key = "E"
    ns.Layout.All("t")
    local E2 = W.frames.MiliUIFlyoutsEntry1_2
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    W:Drag(E2, "OnDragStart")
    eq("高-3：拖出的放上游標（遊戲的形狀）", g.cursor and g.cursor[4], 133)
    W.mouse[E2] = { 0.5, 0.5 }
    W:Drag(E2, "OnReceiveDrag")      -- 拖出後原樣放回第 2 格（現在是 134）的正中＝互換
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("高-3：互換後兩顆各帶自己的鍵", dump(p.flyouts[1].entries), "spell:100,spell:134[E],spell:133[Q]")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", 999, 999 }
    W.mouse[E2] = { 0.5, 0.5 }
    W:Drag(E2, "OnReceiveDrag")
    g.cursor = nil
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("高-3：取代＝新的接手那一格的鍵（同脫戰）", dump(p.flyouts[1].entries), "spell:100,spell:999[E],spell:133[Q]")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    local E3 = W.frames.MiliUIFlyoutsEntry1_3
    W:Drag(E3, "OnDragStart")
    W.mouse[W.frames.MiliUIFlyoutsEntry1_1] = { 0.5, 0.95 }
    W:Drag(W.frames.MiliUIFlyoutsEntry1_1, "OnReceiveDrag")   -- 放回同一個選單、兩顆之間
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    check("高-3：拖出再放回之間：帶回自己的鍵", dump(p.flyouts[1].entries):find("spell:133[Q]", 1, true) ~= nil, dump(p.flyouts[1].entries))
end

------------------------------------------------------------
-- 邏輯 中-1：戰鬥中拿起宿主技能丟到地上，之後點別的宿主不會先施放它的技能
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 101 })
    p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.buttons.MultiBarBottomLeftButton1.OnDragStart = function() g.bar[61] = nil; g.cursor = { "spell", 1, "spell", 100, 100 } end
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnDragStart")
    eq("中-1：拿在手上", root.attrs["st-carry"], 1)
    g.cursor = nil                               -- 丟到地上：沒有任何框收到事件
    local f0 = g.fired or 0
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("中-1：B 的技能沒被施放（按下吃掉、放開不施放）", (g.fired or 0) - f0, 0)
    -- R2（審查 N2）：被吃掉按下的那一次只標「可疑」，第二次沒變動的放開才清（丟到地上最多多吃一次按下）
    eq("中-1：第一次只標可疑、記號還在", root.attrs["st-carry"], 1)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("中-1：B 的技能還是沒被施放", (g.fired or 0) - f0, 0)
    eq("中-1：自我修復：記號清掉", root.attrs["st-carry"], nil)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("中-1：再點就開", root.attrs.open, 2)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
end

------------------------------------------------------------
-- 邏輯 中-2／secure M1／決策 R1-6：蓄力法術用滑鼠點：按下施放、放開走「放開」；拖要按修飾鍵
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.env.C_Spell.IsPressHoldReleaseSpell = function(id) return id == 357208 end
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 357208 })
    ns.Layout.All("t")
    local e2 = W.frames.MiliUIFlyoutsEntry1_2
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    local n0 = #W.actions
    W:Click(e2, "LeftButton", true)
    check("中-2：按下就開始施放", #W.actions == n0 + 1 and W.actions[#W.actions].down == true and not W.actions[#W.actions].release)
    W:Click(e2, "LeftButton", false)
    check("中-2：放開交給按鈕（放開蓄力）", #W.actions == n0 + 2 and W.actions[#W.actions].release == true)
    eq("中-2：放開後選單關上", root.attrs.open, nil)
    -- 拖：沒按修飾鍵拖不動；按著修飾鍵的點擊不施放
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    g.SetCombat(true)
    W:Drag(e2, "OnDragStart")
    eq("中-2：沒按修飾鍵拖不動", root.attrs.count1, 2)
    g.mods = { PICKUPACTION = true }
    n0 = #W.actions
    W:Click(e2, "LeftButton", true); W:Click(e2, "LeftButton", false)
    eq("中-2：按著拿起修飾鍵的點擊不施放", #W.actions, n0)
    g.mods = nil
    g.SetCombat(false)
end

------------------------------------------------------------
-- 邏輯 中-3：隱藏沒有的物品開著，戰鬥中加入以「12 減掉藏著的」為上限，脫戰不丟東西
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.bag[9001], g.bag[9002] = 0, 0
    p.hideLacking = true
    local fly = ns.Model.New({ kind = "spell", id = 100 }, { kind = "item", id = 9001 })
    ns.Model.Add(fly, { kind = "item", id = 9002 })
    for i = 1, 8 do ns.Model.Add(fly, { kind = "spell", id = 200 + i }) end
    p.flyouts[1] = fly
    ns.Layout.All("t")
    eq("中-3：存檔 11 顆、看得到 9 顆", root.attrs.count1, 9)
    eq("中-3：上限＝12 減藏著的 2", root.attrs.cap1, 10)
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", 301, 301 }; W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    g.cursor = { "spell", 1, "spell", 302, 302 }; W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    g.cursor = nil
    eq("中-3：第二顆被拒（滿了）", root.attrs.count1, 10)
    check("中-3：Drop 也判斷滿了", ns.Drop.IsFull(1))
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("中-3：脫戰存檔 12 顆、加進去的那顆在", #p.flyouts[1].entries, 12)
    check("中-3：301 在存檔裡", dump(p.flyouts[1].entries):find("spell:301", 1, true) ~= nil)
end

------------------------------------------------------------
-- 邏輯 中-4／決策 R1-7：戰鬥中的變動撐過登出與重載
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", 2061, 2061 }
    W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    g.cursor = nil
    g.Fire("PLAYER_LOGOUT")
    eq("中-4：登出時（還在戰鬥中）讀回存檔", dump(p.flyouts[1].entries), "spell:100,spell:133,spell:2061")
end

------------------------------------------------------------
-- 底座：玩具與背包的路徑真的跑得到（審查 邏輯 四之二 3）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.toys[5000] = true
    g.bag[5000] = 0
    g.bag[6000] = 0
    p.hideLacking = true
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "item", id = 5000 })
    ns.Model.Add(p.flyouts[1], { kind = "item", id = 6000 })
    ns.Layout.All("t")
    eq("玩具：背包裡沒有也不藏（玩具在玩具箱）", root.attrs.count1, 2)
    eq("玩具：施放屬性是 toy", W.frames.MiliUIFlyoutsEntry1_2.attrs.type, "toy")
    check("玩具：拿起走玩具箱", ns.Actions.Pickup({ kind = "item", id = 5000 }) and g.pickedToy == 5000)
end

------------------------------------------------------------
-- 邏輯 低-2：Model.Add 在 main 不在清單時：位置與失敗時不動清單
------------------------------------------------------------
do
    local g, ns = World()
    local M = ns.Model
    local fly = { main = { kind = "spell", id = 1 }, entries = { { kind = "spell", id = 2 }, { kind = "spell", id = 3 } } }
    M.Add(fly, { kind = "spell", id = 9 }, 2)
    eq("低-2：補回 main 後仍插在 2、3 之間", dump(fly.entries), "spell:1,spell:2,spell:9,spell:3")
    fly = { main = { kind = "spell", id = 1 }, entries = {} }
    for i = 2, 13 do fly.entries[#fly.entries + 1] = { kind = "spell", id = i } end
    local ok, err = M.Add(fly, { kind = "spell", id = 99 })
    check("低-2：滿了（把要補的 main 算進去）", not ok and err == "full")
    eq("低-2：失敗時清單原封不動", #fly.entries == 12 and fly.entries[12].id, 13)
    fly = { main = { kind = "spell", id = 1 }, entries = { { kind = "spell", id = 2 } } }
    ok, err = M.Add(fly, { kind = "spell", id = 1 })
    check("低-2：加 main 自己＝重複", not ok and err == "dupe")
    -- 低-6：手改壞的存檔有洞
    fly = { main = { kind = "spell", id = 1 }, entries = { [1] = { kind = "spell", id = 1 }, [3] = { kind = "spell", id = 3 } } }
    check("低-6：entries 有洞也收得到洞後面的", M.Normalize(fly) and #fly.entries == 2 and fly.entries[2].id == 3)
end

------------------------------------------------------------
-- 邏輯 低-6：chars 子表被手改壞，登入不報錯
------------------------------------------------------------
do
    local g = G.New()
    g.bar[1] = { "spell", 100 }
    g.env.MiliUI_Flyouts_DB = { chars = { ["Player-1-0000AAAA"] = { laid = { ActionButton1 = 5 }, last = { x = 3 }, hosts = 7 } } }
    local ns = g.Boot()
    eq("低-6：壞掉的 chars 子表不讓登入出錯", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- 邏輯 低-3：上次用的（lastid）照 chars.last 換算，編號位移後不殘留
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    W:Press("2", true); W:Press("2", false)
    eq("低-3：用過就記", root.attrs.lastid1, "spell:133")
    table.remove(p.flyouts, 1)
    ns.Layout.All("t")
    eq("低-3：刪掉第一個之後新的第一個不帶舊的 lastid", root.attrs.lastid1, nil)
    g.RunTimers()
end

------------------------------------------------------------
-- 邏輯 低-4：戰鬥中搬到主快捷列、脫戰時在別頁 → 睡著（不是失聯）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.buttons.MultiBarBottomLeftButton1.OnDragStart = function() g.bar[61] = nil; g.cursor = { "spell", 1, "spell", 100, 100 } end
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnDragStart")
    g.bar[5] = { "spell", 100 }; g.cursor = nil
    W:Drag(g.buttons.ActionButton5, "OnReceiveDrag")
    eq("低-4：戰鬥中掛到 ActionButton5", root.attrs.host1, "ActionButton5")
    g.SetPage(2)
    W:SetState(ns.Pager.frame, "page", "2")
    eq("低-4：換頁睡著", root.attrs.host1, nil)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("低-4：脫戰讀回格號", p.flyouts[1].slot, 5)
    eq("低-4：脫戰時在別頁＝睡著", ns.Layout.rt.why[1], "asleep")
    g.SetPage(1)
    W:SetState(ns.Pager.frame, "page", "1")
    eq("低-4：回到第 1 頁就醒", root.attrs.host1, "ActionButton5")
end

------------------------------------------------------------
-- 邏輯 低-5：共用設定檔、這個角色沒記過它在哪：被動找到別處不改存檔的格號
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[3] = { "spell", 999 }; g.bar[62] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    p.flyouts[1].slot = 3
    ns.Layout.All("t")
    eq("低-5：掛到這個角色放著它的按鈕", root.attrs.host1, "MultiBarBottomLeftButton2")
    eq("低-5：共用存檔的格號不動", p.flyouts[1].slot, 3)
end

------------------------------------------------------------
-- secure M4：游標拿著東西時按挑選鍵＝照常施放，不換掉那一格
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    Cursor(g, 777)
    eq("M4：carrying", root.attrs.carrying, true)
    local n0, c0 = #W.actions, #W.calls
    W:Press("2", true); W:Press("2", false)
    eq("M4：按 2 照常施放", #W.actions, n0 + 1)
    local placed = false
    for i = c0 + 1, #W.calls do if W.calls[i].method == "OnEntryPlace" then placed = true end end
    check("M4：沒有走「點一下取代」", not placed)
    eq("M4：內容沒換", dump(p.flyouts[1].entries), "spell:100,spell:133")
    Cursor(g, nil)
end

------------------------------------------------------------
-- secure L2：滑鼠指向施法：既非增益也非傷害不改目標；L3：自動補的修飾鍵版本不做自我施法
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.keys["MULTIACTIONBAR1BUTTON1"] = { "SHIFT-Q" }
    end)
    W.api.UnitExists = function(u) return u == "mouseover" end
    W.api.PlayerCanAttack = function() return true end
    W.api.PlayerCanAssist = function() return true end
    W.api.IsSpellHarmful = function(id) return id == 133 end
    g.env.C_Spell.IsSpellHarmful = function(id) return id == 133 end
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    root.attrs.mousecast = true
    W:Press("SHIFT-Q", true)
    eq("L3：按住 SHIFT-Q 開", root.attrs.open, 1)
    W:Press("SHIFT-1", true)
    local a = W.actions[#W.actions]
    check("L3：SHIFT-1（自動補的）不做自我施法判斷", a and a.selfcast == false, a and tostring(a.selfcast))
    check("L2：自我增益（兩種都不是）不對游標下", a and a.unit == nil, a and tostring(a.unit))
    W:Press("SHIFT-1", false)
    W:Press("SHIFT-2", true)
    a = W.actions[#W.actions]
    check("L2：傷害法術對游標下", a and a.unit == "mouseover")
    W:Press("SHIFT-2", false)
    W:Press("SHIFT-Q", false)
end

------------------------------------------------------------
-- 效能 M5／決策 R1-3：沒有 flyout 時 UPDATE_BINDINGS 不排工作；M1：戰鬥中也不排
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    local t0 = #g.timers
    g.Fire("UPDATE_BINDINGS")
    eq("M1：零 flyout 收到 UPDATE_BINDINGS 不排計時器", #g.timers, t0)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.RunTimers()
    g.SetCombat(true)
    t0 = #g.timers
    g.Fire("UPDATE_BINDINGS")
    eq("M1：戰鬥中不排", #g.timers, t0)
    -- M3：戰鬥中什麼都沒發生（只是開合）→ 脫戰不整套重排
    local laid = Counter(ns, "Laid")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("M3：沒事發生的戰鬥，脫戰不重排", laid.n, 0)
    -- M4：再整套佈置一次、什麼都沒變：不重掛（OnHome 不再扇出）
    local homes = 0
    ns.Root.On("OnHome", function() homes = homes + 1 end)
    ns.Layout.All("again")
    eq("M4：沒變就不重掛", homes, 0)
    p.flyouts[1].entries[2].key = "Q"
    ns.Layout.All("again")
    eq("M4：變了才重掛", homes, 1)
end

------------------------------------------------------------
-- 效能 H2：宿主是會換圖示的巨集（滑鼠指向），動作格事件只在身分真的換了才整理
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "Heal", 134, "#showtooltip\n/cast [@mouseover] X" }
        g.bar[61] = { "macro", 1001, "spell", text = "Heal" }
    end)
    p.flyouts[1] = ns.Model.New({ kind = "macro", id = "Heal", text = "#showtooltip\n/cast [@mouseover] X" }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    eq("H2：巨集宿主掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
    g.RunTimers()
    local laid = Counter(ns, "Laid")
    g.bar[61] = { "macro", 1002, "spell", text = "Heal" }     -- 滑過另一個單位：施放的法術換了、巨集還是同一支
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.RunTimers()
    eq("H2：同一支巨集換圖示不重排", laid.n, 0)
    g.bar[61] = { "spell", 555 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.RunTimers()
    check("H2：真的換了東西才整理", laid.n >= 1)
end

------------------------------------------------------------
-- 效能 H1：巨集查詢走快取（不是每次掃整張巨集表）
------------------------------------------------------------
do
    local g, ns = World()
    for i = 1, 40 do g.macros[i] = { "m" .. i, 1, "/say " .. i } end
    local calls = 0
    local orig = g.env.GetMacroInfo
    g.env.GetMacroInfo = function(i) calls = calls + 1; return orig(i) end
    local A = ns.Actions
    A.InvalidateMacros()
    eq("H1：找得到", A.MacroIndex({ kind = "macro", id = "m7", text = "/say 7" }), 7)
    local c1 = calls
    for _ = 1, 20 do A.MacroIndex({ kind = "macro", id = "m30", text = "/say 30" }) end
    eq("H1：之後查表不再掃", calls, c1)
    g.macros[41] = { "m41", 1, "/say 41" }
    eq("H1：巨集數量變了自己重建", A.MacroIndex({ kind = "macro", id = "m41", text = "/say 41" }), 41)
end

------------------------------------------------------------
-- 效能 L5：Root.Sub 每次都 Execute 同一條字串
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    local bodies = {}
    local exec = root.Execute
    root.Execute = function(self, body) bodies[body] = true; return exec(self, body) end
    ns.Root.Sub("place", 1)
    ns.Root.Sub("keys", 1)
    ns.Root.Sub("unhome", 1, "reset")
    local n = 0
    for _ in pairs(bodies) do n = n + 1 end
    eq("L5：三種呼叫同一條字串", n, 1)
    root.Execute = exec
end

------------------------------------------------------------
-- secure L1：WrapScript 沒真的包上（script 沒換）就記失敗
------------------------------------------------------------
do
    local g, ns, W, root = World()
    local wrap = root.WrapScript
    root.WrapScript = function() end
    local b = W:Frame("TestBtn", { button = true })
    check("L1：沒包上記失敗", ns.Root.Wrap(b, "OnClick", "return", nil) == false and ns.Root.wraps["TestBtn:OnClick"] == false)
    root.WrapScript = wrap
    check("L1：包上了記成功", ns.Root.Wrap(b, "OnClick", "return", nil) == true)
end

------------------------------------------------------------
-- secure M3：戰鬥中 /reload：啟動序延到脫戰
------------------------------------------------------------
do
    local g = G.New()
    g.bar[61] = { "spell", 100 }
    g.SetCombat(true)
    local ns = g.Boot()
    check("M3：戰鬥中登入：先不啟動", not ns.started and g.W.frames.MiliUIFlyoutsRoot == nil)
    g.SetCombat(false)
    g.Fire("PLAYER_REGEN_ENABLED")
    check("M3：脫戰才啟動、root 建好", ns.started and g.W.frames.MiliUIFlyoutsRoot ~= nil)
    check("M3：子程序裝上", type(g.W.frames.MiliUIFlyoutsRoot.attrs["sub-place"]) == "string")
    eq("M3：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- 邏輯 低-8：「+」格放它自己＝只清游標；R1-2：「+」格避開別的按鈕
------------------------------------------------------------
do
    local g, ns = World()
    local D = ns.Drop
    -- 底部那條往上開，上面正好疊著另一條列同一個位置的按鈕 → 換到下面
    local rects = { { 100, 150, 45, 45 } }
    local cx, cy, side = D.PlateAvoid(100, 100, 45, 45, "TOP", false, 1920, 1080, rects)
    eq("R1-2：預設那側會蓋住別的按鈕：換到對側", side, "BOTTOM")
    check("R1-2：換過去的位置不重疊", not D.Overlaps(cx, cy, 45, 45, rects))
    rects[2] = { 100, 50, 45, 45 }
    cx, cy, side = D.PlateAvoid(100, 100, 45, 45, "TOP", false, 1920, 1080, rects)
    eq("R1-2：兩側都蓋住：留在預設側", side, "TOP")
    _, _, side = D.PlateAvoid(100, 100, 45, 45, "TOP", false, 1920, 1080, { { 147, 100, 45, 45 } })
    eq("R1-2：剛好貼齊的鄰居不算蓋住", side, "TOP")
end

T.done()
