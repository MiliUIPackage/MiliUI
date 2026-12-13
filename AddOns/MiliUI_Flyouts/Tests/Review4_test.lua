-- 1.3.0 對照（同類插件的三個修正）的回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review4_test.lua
-- 每一段對應 DECISIONS 的 G-<n>；bug 類都是「修之前會紅」的情境。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review4_test")
local check, eq = T.check, T.eq

-- 巨集 API（建、改、刪、拿起）照 Auto_test 的最小版
local function Macros(g)
    local env = g.env
    env.MAX_CHARACTER_MACROS = 30
    env.CreateMacro = function(name, icon, body)
        g.macros[#g.macros + 1] = { name, icon, body }
        return #g.macros
    end
    env.EditMacro = function(i, name, icon, body)
        local m = g.macros[i]
        if name then m[1] = name end
        if icon then m[2] = icon end
        if body then m[3] = body end
    end
    env.PickupMacro = function(i) g.cursor = { "macro", i } end
end

local function World(setup)
    local g = G.New()
    Macros(g)
    if setup then setup(g) end
    local ns = g.Boot()
    g.RunTimers()
    return g, ns, g.W, g.root, ns.profile
end

local function Slot(g, slot, action)
    g.bar[slot] = action
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.RunTimers()
end

------------------------------------------------------------
-- G-1：別的角色建的自動彈出列巨集（帳號共用），這個角色第一次把它放上列
------------------------------------------------------------
-- a. 一個彈出列都沒有（不包按鈕、Follow 早退）：從巨集視窗拖到列上 → 要補記錄、掛上
do
    local g, ns, W, root, p = World(function(g) g.macros[1] = { "食物", 1, "#mfly:food" } end)
    eq("G-1a：登入時沒有任何彈出列", #g.F, 0)
    Slot(g, 61, { "macro", 1 })
    eq("G-1a：放上列就補記錄", #g.F, 1)
    eq("G-1a：補的是食物", g.F[1] and g.F[1].auto, "food")
    eq("G-1a：掛上那一顆", root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("G-1a：沒有多建巨集", #g.macros, 1)
    eq("G-1a：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- b. 已經有別的彈出列：放到一格「不是宿主、不是失聯的」格子上 → 也要補
do
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[62] = { "spell", 100 }
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    Slot(g, 61, { "macro", 1 })
    eq("G-1b：有別的彈出列時也補", #g.F, 2)
    local auto
    for f, fly in ipairs(g.F) do if fly.auto == "food" then auto = f end end
    check("G-1b：食物那筆掛上", auto and root.attrs["host" .. auto] == "MultiBarBottomLeftButton1")
end

-- c. 巨集清單比登入佈置晚到（列上已經有那顆，但 PLAYER_LOGIN 時問不到內文）：UPDATE_MACROS 後補
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "macro", 1 } end)
    eq("G-1c：登入時巨集還沒到：沒補", #g.F, 0)
    g.macros[1] = { "食物", 1, "#mfly:food" }
    g.Fire("UPDATE_MACROS"); g.RunTimers()
    eq("G-1c：巨集到了就補", #g.F, 1)
    eq("G-1c：掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
end

-- d. 列上是別的角色的角色專用巨集編號（這個角色沒有那支）：不出錯、不補
do
    local g, ns, W, root, p = World(function(g) g.macros[1] = { "Mine", 1, "/cast X" } end)
    Slot(g, 61, { "macro", 121 })
    eq("G-1d：找不到的巨集：不補", #g.F, 0)
    eq("G-1d：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- e. 這個角色的記錄指著一支已經不在的巨集（例：別的角色的角色專用巨集；決策 J-5 之後只剩手改存檔會這樣）（這裡沒有）：/mfly food 建一支、記錄跟著換
do
    local g, ns, W, root, p = World()
    g.F[1] = { auto = "food", main = { kind = "macro", id = "別人的食物", text = "#mfly:food" }, entries = {} }
    ns.Layout.All("t"); g.RunTimers()
    check("G-1e：拿得起來", ns.Auto.Pickup("food"))
    g.RunTimers()
    eq("G-1e：建了一支", #g.macros, 1)
    eq("G-1e：沒有重複記錄", #g.F, 1)
    eq("G-1e：記錄指向新的巨集", g.F[1].main.id, g.macros[1][1])
    eq("G-1e：巨集在游標上", g.cursor and g.cursor[1], "macro")
    Slot(g, 61, { "macro", 1 }); g.cursor = nil
    eq("G-1e：放上列就掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
end

-- f. 一個 #mfly 巨集都沒有的人：動作格事件仍然一行就回（不掃、不排佈置）
do
    local g, ns, W, root, p = World()
    local n = 0
    local all = ns.Layout.All
    ns.Layout.All = function(...) n = n + 1; return all(...) end
    Slot(g, 61, { "spell", 5 })
    ns.Layout.All = all
    eq("G-1f：沒有彈出列也沒有待認領的：不排佈置", n, 0)
end

------------------------------------------------------------
-- G-2：登入時自動彈出列內容不足或空
------------------------------------------------------------
local function Bags(g, st)
    local env = g.env
    env.C_Container = {
        GetContainerNumSlots = function(b) if b ~= 0 or not st.ready then return 0 end return 20 end,
        GetContainerItemID = function(b, s) return b == 0 and st.bag[s] or nil end,
    }
    env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
    env.C_Item.GetItemInfoInstant = function(id)
        local it = st.items[id]
        if it and not st.unknown[id] then return id, "", "", "", 0, it.class, it.sub end
    end
    env.C_Item.GetItemInfo = function(id)
        local it = st.items[id]
        if not it or st.pending[id] then return nil end
        return "item" .. id, "link", 1, it.ilvl, it.req
    end
    env.C_Item.IsItemDataCachedByID = function(id) return not st.pending[id] end
    env.C_Item.RequestLoadItemDataByID = function(id) st.requested[id] = true end
    env.C_Item.GetItemSpell = function(id)
        local it = st.items[id]
        if it and not st.pending[id] then return "spell" .. it.spell, it.spell end
    end
    env.C_Item.GetItemCount = function() return 1 end
    env.C_Spell.GetSpellName = function(id) if st.spellData then return "spell" .. id end end
    env.C_Spell.GetSpellTexture = function(id) if st.spellData then return 1000 + id end end
    env.UnitLevel = function() return 80 end
end

local function Items()
    return {
        [1001] = { class = 0, sub = 5, ilvl = 10, req = 1, spell = 430 },   -- 飲料
        [1002] = { class = 0, sub = 5, ilvl = 20, req = 1, spell = 433 },   -- 食物
        [1003] = { class = 0, sub = 5, ilvl = 30, req = 1, spell = 433 },   -- 食物
    }
end

local function Ids(list)
    local out = {}
    for i, e in ipairs(list or {}) do out[i] = tostring(e.id) end
    return table.concat(out, ",")
end

-- a. PLAYER_LOGIN 當下背包還沒載入（行囊 0 格）：不能把上次的內容洗成空；進入世界再算
do
    local st = { ready = false, bag = { 1001, 1002, 1003 }, items = Items(), pending = {}, unknown = {}, requested = {}, spellData = true }
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[61] = { "macro", 1 }
        Bags(g, st)
    end)
    local fly = g.F[1]
    check("G-2a：列上的食物巨集補了記錄", fly and fly.auto == "food")
    fly.entries = { { kind = "item", id = 1002 } }       -- 上次存的
    ns.Auto.Refresh("login"); g.RunTimers()
    eq("G-2a：背包還沒載入：留著上次的內容", Ids(fly.entries), "1002")
    check("G-2a：也不畫成「背包裡沒有」", not (ns.HostOverlay.Parts[1] and ns.HostOverlay.Parts[1].empty))
    st.ready = true
    g.Fire("PLAYER_ENTERING_WORLD"); g.RunTimers()
    eq("G-2a：進入世界後算出完整內容", Ids(fly.entries), "1003,1002")
    eq("G-2a：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- b. 物品資料還沒到（GetItemInfo 有值、但資料沒快取好）：欠帳、ITEM_DATA_LOAD_RESULT 到了補上；
--    BAG_UPDATE_DELAYED 不會再來（登入時早就發過了）
do
    local st = { ready = true, bag = { 1002, 1003 }, items = Items(), pending = { [1003] = true }, unknown = {}, requested = {}, spellData = true }
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[61] = { "macro", 1 }
        Bags(g, st)
    end)
    local fly = g.F[1]
    ns.Auto.Refresh("login"); g.RunTimers()
    check("G-2b：請伺服器送資料", st.requested[1003] == true)
    local listening = false
    for _, f in ipairs(g.anon) do if f.events and f.events.ITEM_DATA_LOAD_RESULT then listening = true end end
    check("G-2b：欠帳時聽 ITEM_DATA_LOAD_RESULT", listening)
    st.pending[1003] = nil
    g.Fire("ITEM_DATA_LOAD_RESULT", 1003, true); g.RunTimers()
    eq("G-2b：資料到了就補上（不必等背包變動）", Ids(fly.entries), "1003,1002")
    listening = false
    for _, f in ipairs(g.anon) do if f.events and f.events.ITEM_DATA_LOAD_RESULT then listening = true end end
    check("G-2b：欠帳清空就不聽", not listening)
end

-- c. 「喝水」法術資料還沒到時分出來的食物／飲料不進快取：之後要分得對（修之前飲料會一直被當成食物到重載）
do
    local st = { ready = true, bag = { 1001, 1002 }, items = Items(), pending = {}, unknown = {}, requested = {}, spellData = false }
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "飲料", 1, "#mfly:drink" }
        g.bar[61] = { "macro", 1 }
        Bags(g, st)
    end)
    local fly = g.F[1]
    ns.Auto.Refresh("login"); g.RunTimers()
    eq("G-2c：分不出來時飲料還沒進來", Ids(fly.entries), "")
    st.spellData = true
    g.Fire("GET_ITEM_INFO_RECEIVED", 1001); g.RunTimers()
    eq("G-2c：法術資料到了：飲料分對", Ids(fly.entries), "1001")
end

-- d. 連分類都問不到的物品（客戶端還不認得）：不能被快取成「不是消耗品」
do
    local st = { ready = true, bag = { 1002 }, items = Items(), pending = {}, unknown = { [1002] = true }, requested = {}, spellData = true }
    local g, ns, W, root, p = World(function(g)
        g.macros[1] = { "食物", 1, "#mfly:food" }
        g.bar[61] = { "macro", 1 }
        Bags(g, st)
    end)
    local fly = g.F[1]
    ns.Auto.Refresh("login"); g.RunTimers()
    eq("G-2d：問不到分類：先沒有", Ids(fly.entries), "")
    st.unknown[1002] = nil
    g.Fire("ITEM_DATA_LOAD_RESULT", 1002, true); g.RunTimers()
    eq("G-2d：之後問得到就列進來", Ids(fly.entries), "1002")
end

------------------------------------------------------------
-- G-2（法師）：候選編號執行期驗證
------------------------------------------------------------
do
    local g, ns = World()
    ns.playerClass = "MAGE"
    local fly = {
        [1] = nil,                                          -- 1 驗不過（這個版本沒有）
        [8] = { n = 2, known = true, slots = { { 3561, true }, { 3565, false } } },
        [11] = { n = 0, known = false, slots = {} },        -- 有這個編號但沒有格子：不算
    }
    g.env.GetFlyoutInfo = function(id) local f = fly[id]; if f then return "x", "", f.n, f.known end end
    g.env.GetFlyoutSlotInfo = function(id, i) local s = fly[id].slots[i]; return s[1], s[1], s[2] end
    g.env.IsSpellKnown = function() return false end
    eq("G-2m：只用驗得過的那組", Ids(ns.Auto.Content("teleport")), "3561")
    eq("G-2m：傳送門一組都驗不過：空", Ids(ns.Auto.Content("portal")), "")
    local noted = false
    for _, d in ipairs(ns.db.diag or {}) do if d.line:find("no mage flyout", 1, true) then noted = true end end
    check("G-2m：驗不過記進診斷", noted)
end

------------------------------------------------------------
-- G-3：「按鈕顯示上次用的」疊圖期間，原生冷卻框的 bling（結束閃的星星）關掉，拿掉疊圖照原值還原；失控冷卻也藏
------------------------------------------------------------
do
    local function Cd(bling)
        local c = { alpha = 1, bling = bling, blingSets = 0 }
        function c:SetAlpha(a) self.alpha = a end
        function c:GetDrawBling() return self.bling end
        function c:SetDrawBling(v) self.bling = v; self.blingSets = self.blingSets + 1 end
        return c
    end
    local cd, charge, loc
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        local b = g.buttons.MultiBarBottomLeftButton1
        cd, charge, loc = Cd(false), Cd(true), Cd(false)
        b.cooldown, b.chargeCooldown, b.lossOfControlCooldown = cd, charge, loc
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local fly = g.F[1]
    g.Use(fly).last = { kind = "spell", id = 133 }
    p.showLast = true
    ns.HostOverlay.Paint(1)
    eq("G-3：疊上上次用的", ns.HostOverlay.Shown(1), "last")
    eq("G-3：充能冷卻的 bling 關掉", charge.bling, false)
    eq("G-3：冷卻的 bling 維持關", cd.bling, false)
    eq("G-3：充能冷卻透明", charge.alpha, 0)
    eq("G-3：失控冷卻也藏", loc.alpha, 0)
    p.showLast = false
    ns.HostOverlay.Paint(1)
    eq("G-3：拿掉疊圖：沒有疊圖", ns.HostOverlay.Shown(1), nil)
    eq("G-3：充能冷卻的 bling 照原值還原（開）", charge.bling, true)
    eq("G-3：冷卻的 bling 照原值還原（關）", cd.bling, false)
    eq("G-3：失控冷卻還原", loc.alpha, 1)
    eq("G-3：充能冷卻還原", charge.alpha, 1)
    -- 戰鬥中照樣能疊、能還原（只對脫戰記下的 region 呼叫方法，不讀宿主）
    g.SetCombat(true)
    p.showLast = true
    ns.HostOverlay.Paint(1)
    eq("G-3：戰鬥中疊圖也關 bling", charge.bling, false)
    p.showLast = false
    ns.HostOverlay.Paint(1)
    eq("G-3：戰鬥中拿掉也還原", charge.bling, true)
    g.SetCombat(false)
    eq("G-3：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- L-4（1.8.2 對照）：彈出列拿掉後編號補位，同一顆按鈕換一組零件來疊——原生冷卻／名稱不能被前一組放回來，
-- 沒有彈出列的按鈕要還原
------------------------------------------------------------
do
    local function Region()
        local c = { alpha = 1, bling = false }
        function c:SetAlpha(a) self.alpha = a end
        function c:GetDrawBling() return self.bling end
        function c:SetDrawBling(v) self.bling = v end
        return c
    end
    local x, y = {}, {}
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.bar[62] = { "spell", 200 }
        for i, t in ipairs({ x, y }) do
            local b = g.buttons["MultiBarBottomLeftButton" .. i]
            t.cd, t.charge, t.name = Region(), Region(), Region()
            b.cooldown, b.chargeCooldown, b.Name = t.cd, t.charge, t.name
        end
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 118 })
    g.F[1].name, g.F[2].name = "One", "Two"
    ns.Layout.All("t"); g.RunTimers()
    g.Use(g.F[1]).last = { kind = "spell", id = 133 }
    g.Use(g.F[2]).last = { kind = "spell", id = 118 }
    p.showLast = true
    ns.HostOverlay.PaintAll()
    local P1, P2 = ns.HostOverlay.Parts[1], ns.HostOverlay.Parts[2]
    local X, Y = "MultiBarBottomLeftButton1", "MultiBarBottomLeftButton2"
    check("L-4：前提：兩顆各自疊著", P1.host == X and P2.host == Y and x.cd.alpha == 0 and y.cd.alpha == 0 and y.name.alpha == 0)
    -- 第一個不再用：第二個補成 1 號（Parts 照編號），它的按鈕 Y 上原本是 2 號那組零件在疊
    local second = g.F[2]
    ns.Layout.Delete(g.F[1]); ns.Layout.All("t"); g.RunTimers()
    check("L-4：補位後 1 號掛在 Y", g.F[1] == second and P1.host == Y and P2.host == nil)
    eq("L-4：Y 的原生冷卻還是藏著", y.cd.alpha, 0)
    eq("L-4：Y 的充能冷卻也是", y.charge.alpha, 0)
    eq("L-4：Y 的原生名稱也是", y.name.alpha, 0)
    eq("L-4：X 沒有彈出列了：原生冷卻還原", x.cd.alpha, 1)
    eq("L-4：X 的名稱還原", x.name.alpha, 1)
    -- 最後一個也拿掉：Y 還原
    ns.Layout.Delete(g.F[1]); ns.Layout.All("t"); g.RunTimers()
    eq("L-4：全部拿掉，Y 的冷卻還原", y.cd.alpha, 1)
    eq("L-4：Y 的名稱還原", y.name.alpha, 1)
    eq("L-4：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

T.done()
