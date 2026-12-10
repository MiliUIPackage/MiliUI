-- 第三輪收尾（R3）的回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review3_test.lua
-- 每一段對應 DECISIONS 的 F3-<n>；bug 類都是「修之前會紅」的情境。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review3_test")
local check, eq = T.check, T.eq

local function World(setup)
    local g = G.New()
    if setup then setup(g) end
    local ns = g.Boot()
    return g, ns, g.W, g.root, ns.profile
end

local function Printed(g, pattern)
    for _, line in ipairs(g.env.__printed or {}) do
        if line:find(pattern, 1, true) then return true end
    end
    return false
end

-- 把放在某格的技能拿起來丟掉（原生替換：格子變別的或清空、游標上是它，然後游標清空）
local function Discard(g, slot, id, replace)
    g.bar[slot] = replace; g.cursor = { "spell", 1, "spell", id, id }
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end

local function Put(g, slot, id)
    g.bar[slot] = { "spell", id }
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.RunTimers()
end

------------------------------------------------------------
-- F3-1：接回之後放到主快捷列（記上格號、FlyKey 變了）再丟掉：仍要記成 again，不能無限自動接回
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    Discard(g, 61, 100)
    eq("F3-1：丟掉", #g.Recent(), 1)
    Put(g, 3, 100)                                   -- 放回主快捷列第 3 格
    eq("F3-1：放回主列就接回", #g.F, 1)
    eq("F3-1：接回後記上主列格號", g.Use(g.F[1]).slot, 3)
    Discard(g, 3, 100)
    eq("F3-1：第二次丟掉進清單", #g.Recent(), 1)
    check("F3-1：第二次記成 again（主列格號改了 FlyKey 也認得）", g.Recent()[1] and g.Recent()[1].again == true)
    Put(g, 5, 100)
    eq("F3-1：第二次丟掉的不再自動接回", #g.F, 0)
end

------------------------------------------------------------
-- F3-3：成功回饋播到一半框變不可見（遊戲停掉動畫）：那層膜要藏起來，不能以 alpha 1 卡著等下次出現
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    -- harness 沒有動畫：補一個最小的（Play／Stop／IsPlaying＋OnFinished／OnStop），行為照遊戲
    local F = getmetatable(W:Frame(nil, { protected = false })).__index
    local groups = {}
    F.CreateAnimationGroup = function(frame)
        local ag = { playing = false, scripts = {} }
        function ag:CreateAnimation() return setmetatable({}, { __index = function() return function() end end }) end
        function ag:SetScript(k, fn) self.scripts[k] = fn end
        function ag:Play() self.playing = true end
        function ag:IsPlaying() return self.playing end
        function ag:Stop() if self.playing then self.playing = false; if self.scripts.OnStop then self.scripts.OnStop(self) end end end
        function ag:Finish() self.playing = false; if self.scripts.OnFinished then self.scripts.OnFinished(self) end end
        groups[#groups + 1] = { ag = ag, frame = frame }
        return ag
    end
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    ns.Feedback.Entry(1, 2)
    local rec = groups[#groups]
    check("F3-3：有動畫的那層膜建好了", rec ~= nil)
    if rec then
        check("F3-3：播放中顯示", rec.frame.shown == true and rec.ag.playing)
        rec.ag:Stop()                                       -- 選單關掉：遊戲停掉動畫
        check("F3-3：被停掉也藏起來", rec.frame.shown == false)
        ns.Feedback.Entry(1, 2)
        check("F3-3：再播一次照樣顯示（先停再顯示，不被 OnStop 藏掉）", rec.frame.shown == true and rec.ag.playing)
        rec.ag:Finish()
        check("F3-3：播完藏起來", rec.frame.shown == false)
        ns.Feedback.Entry(1, 2)
        local onHide = rec.frame.scripts and rec.frame.scripts.OnHide
        check("F3-3：框變不可見時自己停動畫", onHide ~= nil)
        if onHide then onHide(rec.frame) end
        check("F3-3：OnHide 之後膜藏起來、動畫停", rec.frame.shown == false and not rec.ag.playing)
    end
    F.CreateAnimationGroup = nil
end

------------------------------------------------------------
-- F3-2：st-sus 屬於「這一次拿在手上」：換成拿另一個（放到別的宿主上、把它的技能換到手上）時要清掉，
-- 不能讓上一個的「已經饒過一次」算到新拿起的那個頭上
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 }; g.bar[63] = { "spell", 300 }
    end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 101 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 201 })
    g.F[3] = ns.Model.New({ kind = "spell", id = 300 }, { kind = "spell", id = 301 })
    ns.Layout.All("t")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.buttons.MultiBarBottomLeftButton1.OnDragStart = function() g.bar[61] = nil; W.cursor = { "spell", 1, "spell", 100, 100 } end
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnDragStart")
    eq("F3-2：拿著 A", root.attrs["st-carry"], 1)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    check("F3-2：B 上點一下沒放上去：可疑", root.attrs["st-sus"] == true and root.attrs["st-carry"] == 1)
    -- 拖到 C 的宿主上：A 掛到 C、C 的技能換到手上（拿著的變成 C）
    g.bar[63] = { "spell", 100 }; W.cursor = { "spell", 1, "spell", 300, 300 }
    W:Drag(g.buttons.MultiBarBottomLeftButton3, "OnReceiveDrag")
    eq("F3-2：A 掛到 C 的位置", root.attrs.host1, "MultiBarBottomLeftButton3")
    eq("F3-2：手上換成 C", root.attrs["st-carry"], 3)
    eq("F3-2：換拿別的：可疑清掉", root.attrs["st-sus"], nil)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("F3-2：C 也有一次饒過（記號還在）", root.attrs["st-carry"], 3)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
end

------------------------------------------------------------
-- F3-4：一般彈出列的東西全用完、又開著「隱藏用完的物品」（一顆都看不到）：點了不開空框，紅字說「背包裡沒有」，
-- 不是講「彈出列可以放技能、物品…」那句不相干的拒收說明
------------------------------------------------------------
do
    local warned = {}
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "item", 117 }; g.bag[117] = 0; g.bag[118] = 0
        g.env.UIErrorsFrame = { AddMessage = function(_, text) warned[#warned + 1] = text end }
    end)
    p.hideLacking = true
    g.F[1] = ns.Model.New({ kind = "item", id = 117 }, { kind = "item", id = 118 })
    ns.Layout.All("t"); g.RunTimers()
    eq("F3-4：一顆都看不到", root.attrs.count1, 0)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", true)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    g.RunTimers()
    eq("F3-4：不開空框", root.attrs.open, nil)
    eq("F3-4：紅字說背包裡沒有", warned[#warned], "背包裡沒有。")
end

------------------------------------------------------------
-- F3-5：還原主快捷列別頁的彈出列（技能還在原本那一格，只是現在不在那一頁／變形中）：照那一格掛回（睡著），
-- 不把技能拿到游標上
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[13] = { "spell", 100 } end)
    local fly = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    -- 拿掉時的主列格號記在最近拿掉的那一筆（決策 J-2：use 拿掉了，格號跟著那筆走）
    ns.store:New(fly)
    ns.store:Char().recent = { { id = fly.id, t = g.env.time(), why = "dissolved", slot = 13 } }
    ns.Layout.All("t"); g.RunTimers()
    check("F3-5：還原", ns.Trash.Restore(1))
    eq("F3-5：主列格號留著（那一格還是它）", g.F[1] and g.Use(g.F[1]).slot, 13)
    eq("F3-5：在別頁＝睡著", ns.Layout.rt.why[1], "asleep")
    eq("F3-5：不拿到游標上", g.cursor, nil)
    -- 那一格已經不是它了：照舊清掉格號、照現在在哪認
    local fly2 = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.store:New(fly2)
    ns.store:Char().recent = { { id = fly2.id, t = g.env.time(), why = "dissolved", slot = 14 } }
    g.bar[63] = { "spell", 200 }
    check("F3-5：還原第二個", ns.Trash.Restore(1))
    eq("F3-5：那一格不是它：格號清掉", g.F[2] and g.Use(g.F[2]).slot, nil)
    eq("F3-5：掛在它現在的那顆", root.attrs.host2, "MultiBarBottomLeftButton3")
end

------------------------------------------------------------
-- 實機 2026-12-09：新建的選單沒套外觀，要去改一次外觀才好。
-- 原因：上色跟「建零件」擠在同一個 FramesCreated 廣播，而廣播順序不保證——外觀先跑時圖示還不存在。
-- 契約：FramesCreated 只建零件；上色一律等 FramesBuilt（在 FramesCreated 之後才發）。
-- 廣播順序在離線環境裡碰巧是對的，動態測不出來，所以盯原始碼與實際的發送順序。
------------------------------------------------------------
do
    local function Read(rel)
        local fh = assert(io.open(Env.ROOT .. "/" .. rel, "r"))
        local text = fh:read("a"); fh:close()
        return text
    end
    local skin = Read("Modules/Skin.lua")
    local created = skin:match('RegisterCallback%("FramesCreated", "Skin",(.-)\n')
    check("外觀：FramesCreated 那段有登記", created ~= nil)
    check("外觀：FramesCreated 那段不上色", created ~= nil and not created:find("Apply", 1, true))
    check("外觀：上色登記在 FramesBuilt", skin:find('RegisterCallback("FramesBuilt", "Skin"', 1, true) ~= nil)

    local g, ns = World(function(g) g.bar[61] = { "spell", 100 } end)
    local order, fire = {}, ns.Fire
    ns.Fire = function(event, ...)
        if event == "FramesCreated" or event == "FramesBuilt" then order[#order + 1] = event end
        return fire(event, ...)
    end
    local n = ns.Frames.count
    ns.Frames.Ensure(n + 1)
    ns.Fire = fire
    eq("外觀：建框時先發 FramesCreated", order[1], "FramesCreated")
    eq("外觀：再發 FramesBuilt", order[2], "FramesBuilt")
end

T.done()
