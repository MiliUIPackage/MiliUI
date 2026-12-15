-- 第二輪審查（R2）的回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review2_test.lua
-- 每一段對應二審報告的一筆（編號寫在段落標題：N＝修正差異複核、數字＝整體走查），bug 類都是「修之前會紅」的情境；
-- 另有第二輪新功能（最近移除、成功回饋、追蹤模式）與二審指出的測試缺口（共用設定檔第二次登入、
-- 戰鬥中點一下放失敗、零 flyout 不包而第一次建立才包）。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review2_test")
local check, eq = T.check, T.eq

local function World(setup)
    local g = G.New()
    if setup then setup(g) end
    local ns = g.Boot()
    return g, ns, g.W, g.root, ns.profile
end

local function Reload(g, setup)
    local db = g.env.MiliUI_Flyouts_DB
    local g2 = G.New()
    if setup then setup(g2) end
    g2.env.MiliUI_Flyouts_DB = db
    local ns2 = g2.Boot()
    return g2, ns2
end

local function Printed(g, pattern)
    for _, line in ipairs(g.env.__printed or {}) do
        if line:find(pattern, 1, true) then return true end
    end
    return false
end

local function Calls(W, method)
    local n = 0
    for _, c in ipairs(W.calls) do if c.method == method then n = n + 1 end end
    return n
end

local function Counter(ns, event)
    local c = { n = 0 }
    ns.RegisterCallback(event, "r2-" .. event .. tostring(c), function() c.n = c.n + 1 end)
    return c
end

------------------------------------------------------------
-- N1：被動在別處找到時不清掉主列格號（格號搬到每角色的使用記錄後仍成立；決策 J-2）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    local fly = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 101 })
    fly.slot = 13                                 -- 角色 A 放在主列第 2 頁
    g.F[1] = fly
    ns.Layout.All("t"); g.RunTimers()
    eq("N1：B 第一次登入掛在自己的列上", root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("N1：第一次登入不改格號", g.Use(fly).slot, 13)
    for k in pairs(ns.Layout.rt.hostOf) do ns.Layout.rt.hostOf[k] = nil end   -- 重載：執行期記憶清掉、chars.hosts 留著
    ns.Layout.All("reload"); g.RunTimers()
    eq("N1：第二次登入照記憶找到同一顆", root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("N1：第二次登入也不改格號", g.Use(fly).slot, 13)
    -- 真的搬了（記得的那顆不放著它了、另一顆有）才算搬
    g.bar[61] = nil; g.bar[63] = { "spell", 100 }
    ns.Layout.All("moved"); g.RunTimers()
    eq("N1：真的搬到別顆：跟過去", root.attrs.host1, "MultiBarBottomLeftButton3")
    eq("N1：真的搬了才清格號", g.Use(fly).slot, nil)
end

------------------------------------------------------------
-- N2：戰鬥中拿起宿主技能、「點一下放下」到有 flyout 的宿主放不上去（按下被吃掉）：記號留著，之後放到別處照樣跟
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 101 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.buttons.MultiBarBottomLeftButton1.OnDragStart = function() g.bar[61] = nil; W.cursor = { "spell", 1, "spell", 100, 100 } end
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnDragStart")
    eq("N2：拿在手上", root.attrs["st-carry"], 1)
    -- 點一下放到 B（有 flyout）：遊戲在按下那一下放，按下被殼吃掉 ⇒ 沒放上去、游標上還拿著
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("N2：B 沒被換掉", g.bar[62][2], 200)
    eq("N2：記號留著（可疑，不清）", root.attrs["st-carry"], 1)
    -- 改拖到沒有 flyout 的 C
    g.bar[65] = { "spell", 100 }; W.cursor = nil
    W:Drag(g.buttons.MultiBarBottomLeftButton5, "OnReceiveDrag")
    eq("N2：戰鬥中就跟到 C", root.attrs.host1, "MultiBarBottomLeftButton5")
    eq("N2：跟上之後記號與可疑都清掉", (root.attrs["st-carry"] or "") .. (root.attrs["st-sus"] and "s" or ""), "")
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("N2：脫戰後還在 C", root.attrs.host1, "MultiBarBottomLeftButton5")
end

------------------------------------------------------------
-- N3：戰鬥中 /reload 的延後期間，/mfly profile、/mfly、/mfly undo 不報錯、說明原因
------------------------------------------------------------
do
    local g = G.New(); g.bar[61] = { "spell", 100 }
    g.SetCombat(true)
    local ns = g.Boot()
    check("N3：延後中還沒啟動", not ns.started)
    for _, m in ipairs({ "profile", "", "undo", "trace", "food" }) do
        local ok, err = pcall(g.env.SlashCmdList.MILIUIFLYOUTS, m)
        check("N3：/mfly " .. m .. " 不報錯", ok, err)
    end
    check("N3：聊天說明戰鬥結束後才啟動", Printed(g, "戰鬥結束後啟動"))
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    check("N3：脫戰後啟動", ns.started)
end

------------------------------------------------------------
-- N4：宿主是滑鼠指向巨集，戰鬥中只換了圖示（身分沒變）：脫戰不整套重排
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "Heal", 134400, "#showtooltip\n/cast [@mouseover] Flash Heal" }
        g.bar[61] = { "macro", 2061, "spell", text = "Heal" }
    end)
    g.F[1] = ns.Model.New({ kind = "macro", id = "Heal", text = g.macros[1][3] }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    eq("N4：巨集宿主掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
    local laid = Counter(ns, "Laid")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.bar[61] = { "macro", 139, "spell", text = "Heal" }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("N4：只換圖示：脫戰不整套重排", laid.n, 0)
    -- 真的換了（巨集名稱不同）才算
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.bar[61] = { "spell", 555 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    check("N4：真的換了：脫戰整套結算", laid.n >= 1)
end

------------------------------------------------------------
-- N6：「點外面就關閉」遇到禁用框不報錯（當成外面）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("N6：開著", root.attrs.open, 1)
    g.focus = setmetatable({}, { __index = function(_, k)
        if k == "IsForbidden" then return function() return true end end
        return function() error("存取禁用物件") end
    end })
    local ok, err = pcall(ns.Layout.OnClickOutside)
    check("N6：禁用框不報錯", ok, err)
    eq("N6：當成外面：關掉", root.attrs.open, nil)
    g.focus = nil
end

------------------------------------------------------------
-- 1-2：自動彈出列空了，點宿主／按它的鍵不開空框，說明「背包裡沒有」
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[61] = { "macro", 1 }
        g.keys["MULTIACTIONBAR1BUTTON1"] = { "F" }
    end)
    g.F[1] = { auto = "food", main = { kind = "macro", id = "食物", text = "#mfly:food" }, entries = {} }
    ns.Layout.All("t"); g.RunTimers()
    eq("1-2：空的自動彈出列也掛著", root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("1-2：一顆都沒有", root.attrs.count1, 0)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("1-2：點了不開", root.attrs.open, nil)
    W:Press("F", true); W:Press("F", false)
    eq("1-2：按鍵也不開", root.attrs.open, nil)
    eq("1-2：按住狀態沒殘留", root.attrs["st-held"], nil)
    check("1-2：拒收原因是 empty", W.calls[#W.calls].method == "OnRefused" or Calls(W, "OnRefused") > 0)
    -- 背包有了 → 照常開
    g.F[1].entries = { { kind = "item", id = 117 } }
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("1-2：有東西就開", root.attrs.open, 1)
end

------------------------------------------------------------
-- 1-4：切設定檔只整套重排一次。彈出列不在設定檔裡（決策 J-1／J-9），自動彈出列的內容不必隨設定檔重算
------------------------------------------------------------
do
    local g, ns = World()
    local order = {}
    local oldRefresh, oldAll = ns.Auto.Refresh, ns.Layout.All
    ns.Auto.Refresh = function() order[#order + 1] = "auto" end
    ns.Layout.All = function(r) order[#order + 1] = "layout:" .. tostring(r); return true end
    ns.Fire("ProfileChanged", "use")
    ns.Auto.Refresh, ns.Layout.All = oldRefresh, oldAll
    eq("1-4：只整套重排一次、不重算自動內容", table.concat(order, ","), "layout:profile")
end

------------------------------------------------------------
-- 1-6：列上有自動彈出列的巨集、目前設定檔沒有這筆記錄：自動補上（不是按了沒反應的死按鈕）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[61] = { "macro", 1 }
    end)
    eq("1-6：這個角色沒在用也補上了", #g.F, 1)
    eq("1-6：補的是食物", g.F[1] and g.F[1].auto, "food")
    eq("1-6：掛上那顆巨集", root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("1-6：沒有多建巨集", #g.macros, 1)
end

------------------------------------------------------------
-- 1-7：grip 那一邊緊貼別的按鈕時縮進宿主裡（不伸出去吃上一條列的點擊）
------------------------------------------------------------
do
    local L = dofile and nil
    local g, ns, W, root, p = World(function(g) g.bar[1] = { "spell", 100 }; g.bar[61] = { "spell", 200 } end)
    -- 純函式：上下兩條列間距 5（< 45×0.15）→ 下面那顆的上邊、上面那顆的下邊都算緊貼；左右也貼
    local rects = { A = { 100, 60, 45, 45 }, B = { 100, 110, 45, 45 }, C = { 300, 60, 45, 45 } }
    local t = ns.Layout.TightSides(rects)
    check("1-7：下面那顆的上邊緊貼", (t.A or ""):find(";TOP;", 1, true) ~= nil, t.A)
    check("1-7：上面那顆的下邊緊貼", (t.B or ""):find(";BOTTOM;", 1, true) ~= nil, t.B)
    eq("1-7：遠的那顆沒有緊貼", t.C, nil)
    -- 整合：主列（y=60）上面 50 有另一條列（y=110）→ ActionButton1 的上邊縮進
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    g.Use(g.F[1]).slot = 1
    g.F[1].shape = { side = "TOP", run = "TOP", mid = false }
    ns.Layout.All("t")
    check("1-7：發佈了緊貼的邊", (root.attrs["gt-ActionButton1"] or ""):find(";TOP;", 1, true) ~= nil, root.attrs["gt-ActionButton1"])
    local grip = ns.Frames.Get(1).grip
    local pt = grip.points[1]
    check("1-7：grip 往宿主裡縮（中心往下）", pt and pt[3] == "TOP" and (pt[5] or 0) < 0, pt and tostring(pt[5]))
    check("1-7：縮進時 grip 變窄", grip.height and grip.height < 45 * 0.3 - 0.01, grip.height)
    local tuck
    for _, c in ipairs(W.calls) do if c.method == "OnPlaced" then tuck = c.args[5] end end
    check("1-7：片段把縮進量告訴插件（箭頭照畫在邊上）", tuck and tuck > 0, tuck)
end

------------------------------------------------------------
-- 1-11：自動彈出列的宿主巨集不收進別的彈出列；1-17：寵物技能有自己的拒收句
------------------------------------------------------------
do
    local g, ns = World()
    local fly = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    eq("1-11：自動宿主巨集＝autohost", ns.Drop.Verdict(fly, { kind = "macro", id = "食物", text = "#mfly:food" }), "autohost")
    eq("1-11：建新的也不收", ns.Drop.Verdict(nil, { kind = "macro", id = "食物", text = "#mfly:food" }, { kind = "spell", id = 1 }), "autohost")
    eq("1-11：一般巨集照收", ns.Drop.Verdict(fly, { kind = "macro", id = "x", text = "/cast y" }), "add")
    g.cursor = { "spell", 1, "pet", 99, 99 }
    local e, why = ns.Actions.FromCursor()
    eq("1-17：寵物技能拒收原因", why, "pet")
    check("1-17：拒收句不是「可以放技能…」那句", not ns.Actions.RejectText("pet"):find("Flyouts take", 1, true))
end

------------------------------------------------------------
-- 1-13：快速鍵位綁定模式中，滑鼠點選單圖示不施放
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    ns.Root.Set("binding", true)
    local n0 = #W.actions
    local E2 = W.frames.MiliUIFlyoutsEntry1_2
    W:Click(E2, "LeftButton", true); W:Click(E2, "LeftButton", false)
    eq("1-13：綁定模式左鍵不施放", #W.actions, n0)
    ns.Root.Set("binding", nil)
    W:Click(E2, "LeftButton", true); W:Click(E2, "LeftButton", false)
    eq("1-13：離開模式照常施放", #W.actions, n0 + 1)
end

------------------------------------------------------------
-- 1-14：戰鬥中打開的選單，脫戰後「點外面就關閉」照樣生效
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("1-14：戰鬥中開著", root.attrs.open, 1)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    g.focus = g.env.UIParent
    g.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    eq("1-14：脫戰後點外面就關", root.attrs.open, nil)
    g.focus = nil
end

------------------------------------------------------------
-- 1-18：有選單開著時，游標拿著東西滑到別顆按鈕照樣出現「+」
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 }; g.bar[63] = { "spell", 300 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("1-18：A 開著", root.attrs.open, 1)
    g.cursor = { "spell", 1, "spell", 777, 777 }; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.focus = g.buttons.MultiBarBottomLeftButton3
    g.Linger(0.3)
    check("1-18：B 旁邊出現「+」", ns.Drop.plate ~= nil and ns.Drop.plate.shown)
    g.focus = nil; g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end

------------------------------------------------------------
-- 2-1：一個 flyout 出錯不拖垮整套佈置：別的照樣掛上、最後的綁定一定跑、錯誤有回報
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 }
        g.keys["MULTIACTIONBAR1BUTTON2"] = { "G" }
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "item", id = 666 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
    local orig = ns.Actions.Attributes
    ns.Actions.Attributes = function(e) if e.id == 666 then error("壞掉的一筆") end return orig(e) end
    local e0 = #ns.errors
    ns.Layout.All("t")
    ns.Actions.Attributes = orig
    eq("2-1：壞的那個不掛", ns.Layout.rt.why[1], "error")
    eq("2-1：別的照樣掛上", root.attrs.host2, "MultiBarBottomLeftButton2")
    check("2-1：最後的綁定有跑", W:BindingsOf(root):find("G>MiliUIFlyoutsGrip2:G", 1, true) ~= nil, W:BindingsOf(root))
    check("2-1：錯誤有回報", #ns.errors > e0)
    ns.Layout.All("again")
    eq("2-1：好了就恢復", root.attrs.host1, "MultiBarBottomLeftButton1")
end

------------------------------------------------------------
-- R1-3 的缺口：零 flyout 不包、第一次（從「+」格）建立才包
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.RunTimers()
    check("R1-3：零 flyout 不包、不掛驅動器", not ns.Layout.Wrapped() and ns.Pager.frame == nil)
    g.cursor = { "spell", 1, "spell", 133, 133 }; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.focus = g.buttons.MultiBarBottomLeftButton1; g.Linger(0.3)
    ns.Drop.CommitPlate(); g.Fire("CURSOR_CHANGED"); g.RunTimers(); g.focus = nil
    check("R1-3：第一次建立就包上、掛驅動器", ns.Layout.Wrapped() and ns.Pager.frame ~= nil)
    eq("R1-3：掛在放的那一顆", root.attrs.host1, "MultiBarBottomLeftButton1")
    -- R2-2：成功回饋（宿主閃一下）＋第一次建立在聊天教下一步（只一次）
    eq("R2-2：新建：宿主閃一下", ns.Feedback.played.host, 1)
    check("R2-2：第一次建立教下一步", Printed(g, "再按 1、2、3"))
    check("R2-2：教過記在帳號層", ns.db.taught == true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("R1-3：點宿主開選單", root.attrs.open, 1)
    -- 開著的選單、加到尾端：閃剛放進去的那一顆
    g.cursor = { "spell", 1, "spell", 134, 134 }; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    ns.Drop.CommitMenu(1, "tail", 0); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-2：加入：閃那一顆", ns.Feedback.played.entry, 1)
    -- 戰鬥中丟到開著的選單尾端（片段路徑）：也閃
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    if root.attrs.open ~= 1 then W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false) end
    eq("R2-2：戰鬥中選單開著", root.attrs.open, 1)
    g.cursor = { "spell", 1, "spell", 135, 135 }
    W:Drag(ns.Frames.Get(1).tail, "OnReceiveDrag")
    eq("R2-2：戰鬥中加入也閃", ns.Feedback.played.entry, 2)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
end

------------------------------------------------------------
-- R2-1：最近移除
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    local fly = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Model.Add(fly, { kind = "spell", id = 134 })
    fly.entries[2].key = "Q"
    fly.name = "火"
    g.F[1] = fly
    ns.Layout.All("t"); g.RunTimers()
    -- 新手的動作：把別的技能放到宿主上（原生替換）、換下來的那個右鍵丟掉
    g.bar[61] = { "spell", 999 }; g.cursor = { "spell", 1, "spell", 100, 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-1：這個角色不再用它", #g.F, 0)
    check("R2-1：清單裡還在（決策 J-2）", ns.store:Get(fly.id) == fly)
    eq("R2-1：進了最近移除", #g.Recent(), 1)
    check("R2-1：聊天說了怎麼還原", Printed(g, "/mfly undo"))
    local saved = g.Recent()[1].fly
    check("R2-1：存的是完整的（名稱、三顆、自己的鍵）", saved.name == "火" and #saved.entries == 3 and saved.entries[2].key == "Q")
    -- 放回列上：自動接回（一次）
    g.Advance(60)
    g.bar[63] = { "spell", 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 63); g.RunTimers()
    eq("R2-1：放回列上就接回", #g.F, 1)
    eq("R2-1：接回後掛在放的那顆", root.attrs.host1, "MultiBarBottomLeftButton3")
    eq("R2-1：最近拿掉的清掉那筆", #g.Recent(), 0)
    check("R2-1：接回時聊天說明怎麼真的拿掉", Printed(g, "再把它從快捷列拿掉一次"))
    -- 再丟一次：這筆不再自動接回（真的不要了，不陰魂不散）
    g.bar[63] = nil; g.cursor = { "spell", 1, "spell", 100, 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 63); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-1：第二次丟掉也進清單", #g.Recent(), 1)
    check("R2-1：第二次記成 again", g.Recent()[1].again == true)
    g.bar[64] = { "spell", 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 64); g.RunTimers()
    eq("R2-1：第二次丟掉的不再自動接回", #g.F, 0)
    -- /mfly undo：任何時候都能手動還原
    g.env.SlashCmdList.MILIUIFLYOUTS("undo"); g.RunTimers()
    eq("R2-1：/mfly undo 還原", #g.F, 1)
    eq("R2-1：還原後掛在列上那顆", root.attrs.host1, "MultiBarBottomLeftButton4")
    check("R2-1：還原的保留了自己的鍵", g.F[1].entries[2].key == "Q")
    g.env.__printed = {}
    g.env.SlashCmdList.MILIUIFLYOUTS("undo")
    check("R2-1：沒東西可還原時說一聲", Printed(g, "沒有可以還原"))
end

-- R2-1：自動接回沒有時限（決策 M-7，原本 10 分鐘）；技能不在列上時，還原把它放到游標上
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    g.bar[61] = nil; g.cursor = { "spell", 1, "spell", 100, 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-1 不限時：丟掉", #g.Recent(), 1)
    g.Advance(3 * 24 * 3600)
    g.bar[62] = { "spell", 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 62); g.RunTimers()
    eq("R2-1 不限時：三天後放回照樣接回", #g.F, 1)
    -- 接回後再丟一次＝不再自動接回，之後只能手動還原
    g.bar[62] = nil; g.cursor = { "spell", 1, "spell", 100, 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 62); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-1 不限時：第二次丟掉", #g.F, 0)
    ns.Layout.All("t")
    check("R2-1 還原：設定頁的還原鈕（Trash.Restore）", ns.Trash.Restore(1))
    eq("R2-1 還原：這個角色又在用", #g.F, 1)
    eq("R2-1 還原：技能不在列上 ⇒ 拿到游標上", g.cursor and g.cursor[4], 100)
    -- 放上去就掛（失聯的規則）
    g.bar[66] = { "spell", 100 }; g.cursor = nil
    g.Fire("ACTIONBAR_SLOT_CHANGED", 66); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("R2-1 還原：放到列上就掛", root.attrs.host1, "MultiBarBottomLeftButton6")
end

-- R2-1：戰鬥中拖到只剩一顆解散：脫戰讀回時進清單；存檔清洗收得下
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    W:Drag(W.frames.MiliUIFlyoutsEntry1_2, "OnDragStart")
    eq("R2-1 戰鬥：解散", root.attrs.gone1, true)
    eq("R2-1 戰鬥：戰鬥中還沒進清單", #g.Recent(), 0)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("R2-1 戰鬥：脫戰讀回時進清單", #g.Recent(), 1)
    eq("R2-1 戰鬥：存的是解散前的兩顆", #g.Recent()[1].fly.entries, 2)
    eq("R2-1 戰鬥：原因", g.Recent()[1].why, "dissolved")
    -- 解散的不自動接回（技能一直在列上），只能手動
    eq("R2-1 戰鬥：解散的不自動接回", #g.F, 0)
    -- 清單上限與清洗（最近拿掉的存在每角色；決策 J-2）
    local st = ns.store
    for i = 1, 12 do
        local f2 = st:Create(ns.Model.New({ kind = "spell", id = 500 + i }, { kind = "spell", id = 600 + i }))
        st:Drop(f2, "discard", 1)
    end
    eq("R2-1 清洗：最多 RECENT_MAX 筆", #g.Recent(), ns.Store.RECENT_MAX)
    local rec = st:Char().recent
    rec[#rec + 1] = { id = 99999, t = 1, why = "discard" }      -- 指著不存在的：載入時丟
    rec[#rec + 1] = { id = rec[1].id, t = 1, why = "???" }       -- 原因不認得：丟
    local g2, ns2 = Reload(g, function(g2) g2.bar[61] = { "spell", 100 } end)
    eq("R2-1 重載：清單撐過重載、壞的丟掉", #g2.Recent(), ns.Store.RECENT_MAX)
end

------------------------------------------------------------
-- 引擎假設（2）：受限版給無子類型巨集的編號不是巨集編號時，巨集彈出列不被當成換掉而卸下
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "M", 1, "/cast X" }
        g.bar[1] = { "macro", 1 }
    end)
    g.F[1] = ns.Model.New({ kind = "macro", id = "M", text = "/cast X" }, { kind = "spell", id = 133 })
    g.Use(g.F[1]).slot = 1
    ns.Layout.All("t")
    eq("假設2：掛上", root.attrs.host1, "ActionButton1")
    -- 受限環境對巨集給的是別的數（例如它施放的法術編號）
    local orig = W.api.GetActionInfo
    W.api.GetActionInfo = function(slot)
        local k, id, sub = orig(slot)
        if k == "macro" then return k, 98765 end
        return k, id, sub
    end
    W:SetState(ns.Pager.frame, "page", "1")
    eq("假設2：換頁子程序不卸", root.attrs.host1, "ActionButton1")
    g.SetCombat(true)
    g.cursor = { "spell", 1, "spell", 4, 4 }
    W:Drag(g.buttons.ActionButton1, "OnReceiveDrag")
    eq("假設2：戰鬥中 settle 也不卸", root.attrs.host1, "ActionButton1")
    g.cursor = nil
    g.SetCombat(false)
    W.api.GetActionInfo = orig
end

------------------------------------------------------------
-- 引擎假設（1）：按鍵的放開沒送到（按住的記號卡住）時，再按一次宿主鍵或 ESC 一定關得掉、鍵不失效
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.keys["MULTIACTIONBAR1BUTTON1"] = { "F" }
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Press("F", true)                      -- 按下：開＋按住；放開送丟了
    eq("假設1：開著、按住中", root.attrs.open .. ":" .. tostring(root.attrs["st-held"]), "1:1")
    W:Press("2", true); W:Press("2", false)
    eq("假設1：按住卡住時挑選鍵照樣施放", #W.actions >= 1, true)
    W:Press("F", true)
    eq("假設1：再按一次宿主鍵就關", root.attrs.open, nil)
    eq("假設1：卡住的按住記號跟著清掉", root.attrs["st-held"], nil)
    W:Press("F", false)
    W:Press("F", true)                      -- 再開一次、放開又丟了，改用 ESC
    W:Press("ESCAPE", true); W:Press("ESCAPE", false)
    eq("假設1：ESC 也關得掉", root.attrs.open, nil)
    check("假設1：宿主鍵還綁著", W:BindingsOf(root):find("F>MiliUIFlyoutsGrip1:F", 1, true) ~= nil)
end

------------------------------------------------------------
-- 引擎假設（3）：「點一下放下」時遊戲先送點擊、後送放下（順序跟假設相反）：狀態不卡、下一次正常點擊不被吃
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.cursor = { "spell", 1, "spell", 4, 4 }
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnReceiveDrag")      -- 放下（記 st-setdown），之後沒有點擊
    g.cursor = nil
    eq("假設3：記號殘留", root.attrs["st-setdown"], "MultiBarBottomLeftButton1")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("假設3：殘留的記號不吃下一次正常點擊（按下先清掉）", root.attrs.open, 1)
end

------------------------------------------------------------
-- R2-4：追蹤模式——關著時片段一次都不回報；開著記下事件與兩邊看到的身分；記錄不含角色名
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("R2-4：關著：片段一次都沒回報", Calls(W, "OnTrace"), 0)
    g.env.SlashCmdList.MILIUIFLYOUTS("trace")
    check("R2-4：/mfly trace 打開", ns.Trace.on and root.attrs.trace == true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    W:Press("ESCAPE", true)
    local text = table.concat(ns.Trace.Lines(), "\n")
    if os.getenv("R2DEBUG") then print(text) end
    check("R2-4：記下宿主點擊與兩邊的身分", text:find("host MultiBarBottomLeftButton1 LeftButton up slot=61 snippet=spell:100 plugin=spell:100", 1, true) ~= nil, text)
    check("R2-4：記下開合", text:find("-> shut 1", 1, true) ~= nil or text:find("-> open 1", 1, true) ~= nil)
    check("R2-4：記下綁定摘要", text:find("bind: hostKeys=", 1, true) ~= nil)
    check("R2-4：不含角色名", not text:find("Tester", 1, true))
    check("R2-4：開關跨重載保留", ns.db.trace == true)
    g.env.SlashCmdList.MILIUIFLYOUTS("trace")
    check("R2-4：再打一次就關", not ns.Trace.on and root.attrs.trace == nil)
    local n0 = Calls(W, "OnTrace")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("R2-4：關掉之後片段不再回報", Calls(W, "OnTrace"), n0)
    local ok, err = pcall(ns.Trace.Lines)
    check("R2-4：關掉後記錄還在、讀得出來", ok and #ns.Trace.Lines() > 3, err)
end

------------------------------------------------------------
-- 2-2：每次佈置的固定成本——同一批綁定指令只查一次、外觀只在切設定檔時整套重塗
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    local calls = 0
    local orig = g.env.GetBindingKey
    g.env.GetBindingKey = function(...) calls = calls + 1; return orig(...) end
    local applied = 0
    local origApply = ns.Skin.ApplyAll
    ns.Skin.ApplyAll = function() applied = applied + 1 end
    ns.Layout.All("t2")
    ns.Skin.ApplyAll = origApply
    g.env.GetBindingKey = orig
    local buttons = 0
    ns.Bars.Each(function() buttons = buttons + 1 end)
    eq("2-2：每顆按鈕兩個綁定指令各查一次", calls, buttons * 2)
    eq("2-2：一般佈置不整套重塗外觀", applied, 0)
end

T.done()
