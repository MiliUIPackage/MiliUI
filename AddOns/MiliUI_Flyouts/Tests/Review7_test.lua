-- 彈出列搬出設定檔的獨立審查（DECISIONS K 節）回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review7_test.lua
-- 每段對應一條 K-<n>；情境照審查的重現步驟整理（兩個角色同一份存檔輪流登入）
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review7_test")
local check, eq = T.check, T.eq

local GUID = { A = "Player-1-0000AAAA", B = "Player-1-0000BBBB" }

local function Login(who, db, setup)
    local g = G.New()
    if who == "B" then g.SetChar(GUID.B, "Alt", "WARRIOR") end
    if db then g.env.MiliUI_Flyouts_DB = db end
    g.warned = {}
    g.env.UIErrorsFrame = { AddMessage = function(_, text) g.warned[#g.warned + 1] = text end }
    if setup then setup(g) end
    local ns = g.Boot()
    g.RunTimers()
    return g, ns
end
local function DB(g) return g.env.MiliUI_Flyouts_DB end
local function Count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function Discard(g, slot, id)
    g.bar[slot] = nil; g.cursor = { "spell", 1, "spell", id, id }
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end
local function DropCursor(g)
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end
local function RowOf(rows, fly)
    for _, r in ipairs(rows) do if r.fly == fly or r.id == (fly and fly.id) then return r end end
end
-- A 建一個彈出列（main＝id）；回傳 A 的世界與那一份
local function MakeA(id, setup)
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", id }; if setup then setup(g) end end)
    g.F[1] = ns.Model.New({ kind = "spell", id = id }, { kind = "spell", id = id + 33 })
    ns.Layout.All("t"); g.RunTimers()
    return g, ns, g.F[1]
end

------------------------------------------------------------
-- K-1：從最近拿掉的放回、拿在游標上沒放成：最近拿掉的那筆（含格號）原樣留著
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[3] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local fly = g.F[1]
    eq("K-1：掛在主列第 3 格", g.Use(fly).slot, 3)
    Discard(g, 3, 100)
    eq("K-1：拿掉後在最近拿掉的", #g.Recent(), 1)
    check("K-1：頁面放到快捷列 → 游標上", ns.Library.Place(fly) and g.cursor and g.cursor[4] == 100)
    check("K-1：拿在游標上：最近拿掉的那筆還在", ns.store:RecentOf(fly) ~= nil)
    DropCursor(g)
    eq("K-1：沒放成：沒在用", #g.F, 0)
    eq("K-1：沒放成：最近拿掉的那筆原樣", #g.Recent(), 1)
    eq("K-1：沒放成：格號也還在", g.Recent()[1].slot, 3)
    -- /mfly undo 同一條
    g.env.SlashCmdList.MILIUIFLYOUTS("undo"); g.RunTimers()
    DropCursor(g)
    eq("K-1：undo 沒放成：最近拿掉的那筆還在", #g.Recent(), 1)
    -- 放成：才清
    ns.Library.Place(fly)
    g.bar[64] = { "spell", 100 }; g.cursor = nil
    g.Fire("ACTIONBAR_SLOT_CHANGED", 64); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    eq("K-1：放成：在用", #g.F, 1)
    eq("K-1：放成：最近拿掉的清掉", #g.Recent(), 0)
    eq("K-1：放成：pend 清掉", ns.store:Pending(fly), nil)
    -- 拿不起來（主動作拿不到游標上）那條退路也原樣
    Discard(g, 64, 100)
    local pick = ns.Actions.Pickup
    ns.Actions.Pickup = function() return false end
    eq("K-1：拿不起來：Place 失敗", ns.Library.Place(fly), false)
    ns.Actions.Pickup = pick
    eq("K-1：拿不起來：沒在用", #g.F, 0)
    eq("K-1：拿不起來：最近拿掉的那筆原樣", #g.Recent(), 1)
end

-- K-1b／K-8：別的角色建、我同步用過又拿掉的那份：頁面與 undo 都接回同一個 id、不問；沒放成也留在我的頁面
do
    local g, ns, src = MakeA(100)
    local g2, ns2 = Login("B", DB(g), function(g2) g2.bar[61] = { "spell", 100 } end)
    ns2.Library.Place(src); ns2.Library.Choose("sync")
    eq("K-8：B 同步中", g2.F[1] and g2.F[1].id, src.id)
    Discard(g2, 61, 100)
    g2.env.SlashCmdList.MILIUIFLYOUTS("undo"); g2.RunTimers()
    DropCursor(g2)
    check("K-1b：undo 沒放成：那份還在 B 的頁面上", RowOf(ns2.Library.Rows(), src) ~= nil)
    local n0 = Count(ns2.db.flyouts)
    check("K-8：頁面放到快捷列", ns2.Library.Place(src))
    eq("K-8：沒有多複製一份", Count(ns2.db.flyouts), n0)
    g2.bar[62] = { "spell", 100 }; g2.cursor = nil
    g2.Fire("ACTIONBAR_SLOT_CHANGED", 62); g2.Fire("CURSOR_CHANGED"); g2.Advance(1)
    eq("K-8：接回同一個 id", g2.F[1] and g2.F[1].id, src.id)
    eq("K-8：不問同步", ns2.Library.prompt, nil)
end

------------------------------------------------------------
-- K-2：游標上拿著頁面拉出來的那份時：同步、刪除、改成獨立、複製都反灰／拒絕；拿在手上的記錄不會卡住
------------------------------------------------------------
do
    local g, ns, src = MakeA(100)
    local g2, ns2 = Login("B", DB(g))
    ns2.Library.Place(src)
    local copy = g2.F[1]
    eq("K-2：游標上", g2.cursor and g2.cursor[4], 100)
    local r = RowOf(ns2.Library.Rows(), copy)
    check("K-2：列標成在游標上", r and r.onCursor)
    eq("K-2：不給跟來源同步", r.canSync, false)
    eq("K-2：不給改成獨立", r.canDetach, false)
    eq("K-2：不給複製／刪除", r.canEdit, false)
    eq("K-2：不給再放一次", r.canPlace, false)
    eq("K-2：SyncWith 拒絕", ns2.Library.SyncWith(copy, src, true), false)
    eq("K-2：Delete 拒絕", ns2.Library.Delete(copy), false)
    eq("K-2：Copy 拒絕", ns2.Library.Copy(copy), nil)
    eq("K-2：右鍵視窗那一列也不給（SyncInfo）", ns2.Library.SyncInfo(copy).canSync, false)
    -- 資料層被直接改掉（模擬漏網的路徑）：下一次佈置把拿在手上的記錄清掉、為那次複製的那份收掉
    ns2.store:SyncWith(copy, src)
    ns2.Layout.All("t")
    eq("K-2：拿在手上的記錄清掉", next(ns2.Follow.carry), nil)
    eq("K-2：沒人用的 temp 複本刪掉", ns2.store:Get(copy.id), nil)
    local n = 0
    local orig = ns2.Layout.All
    ns2.Layout.All = function(...) n = n + 1; return orig(...) end
    g2.bar[70] = { "spell", 999 }; g2.Fire("ACTIONBAR_SLOT_CHANGED", 70); g2.RunTimers()
    g2.Fire("CURSOR_CHANGED"); g2.RunTimers()
    ns2.Layout.All = orig
    eq("K-2：之後無關的動作格／游標事件不再整套重排", n, 0)
end

------------------------------------------------------------
-- K-3：拉別的角色的自動彈出列：照 Auto 自己的路徑（在用的 → 自己的 → 才建），不會兩份同時在用
------------------------------------------------------------
do
    local function Macros(g, acc, char)
        g.env.MAX_ACCOUNT_MACROS, g.env.MAX_CHARACTER_MACROS = 120, 30
        g.macros = {}
        for i, m in ipairs(acc) do g.macros[i] = m end
        for i, m in ipairs(char or {}) do g.macros[120 + i] = m end
        g.env.GetNumMacros = function() return #acc, #(char or {}) end
        g.env.PickupMacro = function(i) g.cursor = { "macro", i } end
    end
    -- A 的食物：用 A 的角色專用巨集
    local g, ns = Login("A", nil, function(g) Macros(g, {}, { { "A的食物", 1, "#mfly:food" } }); g.bar[61] = { "macro", 121 } end)
    local aFood = g.F[1]
    eq("K-3：A 的食物", aFood and aFood.auto, "food")
    -- (a) B 已經在用自己的食物：A 那列不給放
    local g2, ns2 = Login("B", DB(g), function(g2) Macros(g2, { { "食物", 1, "#mfly:food" } }); g2.bar[62] = { "macro", 1 } end)
    local bFood = g2.F[1]
    eq("K-3a：B 自己的食物", bFood and bFood.owner, GUID.B)
    local r = RowOf(ns2.Library.Rows(GUID.A), aFood)
    eq("K-3a：已經在用這一種：不給放", r.canPlace, false)
    check("K-3a：理由", r.placeWhy == ns2.L["You're already using this kind."], r.placeWhy)
    eq("K-3a：Place 拒絕", ns2.Library.Place(aFood), false)
    -- (b) B 的那份沒在用：拉 A 的＝接回 B 自己那份，不多一份
    g2.bar[62] = nil; g2.cursor = { "macro", 1 }
    g2.Fire("ACTIONBAR_SLOT_CHANGED", 62); g2.Fire("CURSOR_CHANGED"); g2.RunTimers()
    DropCursor(g2)
    eq("K-3b：B 不再用食物", #g2.F, 0)
    local n0 = Count(ns2.db.flyouts)
    check("K-3b/c：A 那列可以放（A 的角色專用巨集不影響）", RowOf(ns2.Library.Rows(GUID.A), aFood).canPlace)
    check("K-3b/c：Place 成功（拿的是 B 自己的巨集）", ns2.Library.Place(aFood) and g2.cursor and g2.cursor[1] == "macro" and g2.cursor[2] == 1)
    eq("K-3b：沒有多一份", Count(ns2.db.flyouts), n0)
    local foods = 0
    for _, f in ipairs(g2.F) do if f.auto == "food" then foods = foods + 1 end end
    eq("K-3b：只用一份食物", foods, 1)
    eq("K-3b：用的是 B 自己那份", g2.F[1] and g2.F[1].id, bFood.id)
    eq("K-3：自動的不問同步", ns2.Library.prompt, nil)
end

------------------------------------------------------------
-- K-4：拿在游標上時重載：temp 複本退掉（不留成「在用」、之後技能出現也不會自己掛上去）
------------------------------------------------------------
do
    local g, ns, src = MakeA(100)
    local g2, ns2 = Login("B", DB(g))
    local n0 = Count(ns2.db.flyouts)
    ns2.Library.Place(src)
    eq("K-4：游標上", g2.cursor and g2.cursor[4], 100)
    local g3, ns3 = Login("B", DB(g2), function(g3) g3.bar[65] = { "spell", 100 } end)
    eq("K-4：重載後沒在用", #g3.F, 0)
    eq("K-4：沒有自己掛上去", g3.root.attrs.host1, nil)
    eq("K-4：temp 複本刪掉", Count(ns3.db.flyouts), n0)
    eq("K-4：沒有錯誤", #ns3.errors, 0, ns3.errors[1])
end

-- K-4b：自己的（fresh，非 temp）拿在游標上時重載：不再用、最近拿掉的那筆原樣
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local fly = g.F[1]
    Discard(g, 61, 100)
    ns.Library.Place(fly)
    local g2 = Login("A", DB(g))
    eq("K-4b：重載後沒在用", #g2.F, 0)
    eq("K-4b：最近拿掉的那筆還在", #g2.Recent(), 1)
end

------------------------------------------------------------
-- K-5：坐騎「還沒收集」：第 11 個回傳值拿得到
------------------------------------------------------------
do
    local g, ns = Login("A")
    g.env.C_MountJournal.GetMountInfoByID = function(id)
        return "馬", 5000 + id, 1, false, true, 0, false, false, nil, false, id == 7   -- 11：isCollected
    end
    local have = ns.store:New(ns.Model.New({ kind = "mount", id = 7 }, { kind = "spell", id = 1 }))
    local lack = ns.store:New(ns.Model.New({ kind = "mount", id = 8 }, { kind = "spell", id = 1 }))
    eq("K-5：收集了：可以", (ns.Library.CanUse(have)), true)
    eq("K-5：沒收集：不行", (ns.Library.CanUse(lack)), false)
    check("K-5：理由", select(2, ns.Library.CanUse(lack)) == ns.L["This character hasn't collected this mount."])
end

------------------------------------------------------------
-- K-7：已經有一份同 main 的在用（自己的獨立複本、或自己建的）：別人那份不給放
------------------------------------------------------------
do
    local g, ns, src = MakeA(100)
    local g2, ns2 = Login("B", DB(g), function(g2) g2.bar[61] = { "spell", 100 } end)
    ns2.Library.Place(src); ns2.Library.Choose("separate")
    eq("K-7：B 有獨立的一份", g2.F[1] and g2.F[1].src, src.id)
    local r = RowOf(ns2.Library.Rows(GUID.A), src)
    eq("K-7：A 那份不給放", r.canPlace, false)
    check("K-7：理由", r.placeWhy == ns2.L["You already have a flyout on this spell in use."], r.placeWhy)
    eq("K-7：Place 拒絕", ns2.Library.Place(src), false)
    eq("K-7：沒有兩份同 main", #g2.F, 1)
end

------------------------------------------------------------
-- K-10：小框擺位避開看得到的動作按鈕
------------------------------------------------------------
do
    local g, ns = Login("A")
    local Spot = ns.Library.PromptSpot
    local _, _, side = Spot(500, 60, 45, 45, 200, 60, 1920, 1080, {})
    eq("K-10：沒有鄰居：上方", side, "TOP")
    -- 上方有一排按鈕
    local _, _, s2 = Spot(500, 60, 45, 45, 200, 60, 1920, 1080, { { 500, 110, 45, 45 } })
    check("K-10：上方會蓋到：換一側", s2 ~= "TOP", s2)
    -- 貼著畫面底：下方出界，不選它
    local _, cy3, s3 = Spot(500, 30, 45, 45, 200, 60, 1920, 1080, { { 500, 80, 45, 45 }, { 600, 30, 45, 45 } })
    check("K-10：下方出界、上方右方蓋到 → 左方", s3 == "LEFT", s3)
    check("K-10：在畫面內", cy3 - 30 >= 0)
    -- 四邊都會蓋到：留第一個在畫面內的
    local _, _, s4 = Spot(500, 500, 45, 45, 50, 40, 1920, 1080,
        { { 500, 550, 45, 45 }, { 500, 450, 45, 45 }, { 560, 500, 45, 45 }, { 440, 500, 45, 45 } })
    eq("K-10：都會蓋到：預設側", s4, "TOP")
end

------------------------------------------------------------
-- K-12：對外 API 的 synced 走快取，資料變了跟著變
------------------------------------------------------------
do
    local g, ns, src = MakeA(100)
    eq("K-12：沒人同步", g.env.MiliUIFlyoutsAPI.FlyoutOf("MultiBarBottomLeftButton1").synced, false)
    local g2, ns2 = Login("B", DB(g), function(g2) g2.bar[61] = { "spell", 100 } end)
    ns2.Library.Place(src); ns2.Library.Choose("sync")
    local info = g2.env.MiliUIFlyoutsAPI.FlyoutOf("MultiBarBottomLeftButton1")
    eq("K-12：同步中", info and info.synced, true)
    eq("K-12：id", info and info.id, src.id)
    ns2.Library.Detach(g2.F[1])
    eq("K-12：改成獨立後跟著變", g2.env.MiliUIFlyoutsAPI.FlyoutOf("MultiBarBottomLeftButton1").synced, false)
end

------------------------------------------------------------
-- K-13：連拉兩個：第二個因為游標上已經有東西而不動，紅字講真正的原因；第一個照常
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.Layout.All("t"); g.RunTimers()
    local a, b = g.F[1], g.F[2]
    local g2, ns2 = Login("B", DB(g))
    local n0 = Count(ns2.db.flyouts)
    check("K-13：第一個到游標上", ns2.Library.Place(a))
    eq("K-13：第二個不動", ns2.Library.Place(b), false)
    eq("K-13：講真正的原因", g2.warned[#g2.warned], ns2.L["Your cursor is already holding something. Put it on a bar or clear it first."])
    eq("K-13：只多第一個的複本", Count(ns2.db.flyouts), n0 + 1)
    g2.bar[64] = { "spell", 100 }; g2.cursor = nil
    g2.Fire("ACTIONBAR_SLOT_CHANGED", 64); g2.Fire("CURSOR_CHANGED"); g2.Advance(1)
    eq("K-13：第一個接上", g2.root.attrs.host1, "MultiBarBottomLeftButton4")
    eq("K-13：拿在手上的記錄清乾淨", next(ns2.Follow.carry), nil)
end

T.done()
