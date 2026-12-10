-- 1.4／1.5 對照（同類插件更新說明）找出的 bug 批：回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review5_test.lua
-- 每一段對應 DECISIONS 的 H-<n>；都是「修之前會紅」的情境（底座補的假 API 見 game.lua 檔頭）。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review5_test")
local check, eq = T.check, T.eq

local function World(setup)
    local g = G.New()
    if setup then setup(g) end
    local ns = g.Boot()
    g.RunTimers()
    return g, ns, g.W, g.root, ns.profile
end

local function DiagHas(ns, text)
    for _, d in ipairs(ns.db.diag or {}) do
        if tostring(d.line):find(text, 1, true) then return true end
    end
    return false
end

-- 開著的選單裡第 i 格的事件框（Display 的高頻事件框：開著時才有 SPELL_UPDATE_COOLDOWN）
local function DisplayEv(g)
    for _, f in ipairs(g.anon) do
        if f.events and f.events.SPELL_UPDATE_COOLDOWN then return f end
    end
end

local BASE, OVER = 85948, 458128          -- 「會變成另一個法術」：基礎 → 覆蓋

------------------------------------------------------------
-- H-1：滑過套裝報錯（GameTooltip:SetEquipmentSet 收編號，我們傳名稱；錯誤在 securecall 裡，pcall 攔不到）
------------------------------------------------------------
do
    local g, ns = World(function(g) g.sets.Tank = 7 end)
    local A, tip = ns.Actions, g.tip
    local owner = {}
    tip:SetOwner(owner)
    local ok = A.Tooltip(tip, { kind = "equipmentset", id = "Tank" })
    check("H-1：套裝提示畫得出來", ok)
    eq("H-1：沒有交給錯誤處理器的錯誤（修之前：名稱傳進收編號的 API）", g.tipErrors, 0)
    eq("H-1：用編號叫 SetEquipmentSet", tip.lines[1], "set:7")
    -- 套裝被刪或改名：不叫存取器、寫名稱＋灰字說明
    g.tipCalls = {}
    tip:SetOwner(owner)
    ok = A.Tooltip(tip, { kind = "equipmentset", id = "Gone" })
    check("H-1：找不到的套裝也有提示", ok)
    eq("H-1：找不到的套裝不叫 SetEquipmentSet", #g.tipCalls, 0)
    eq("H-1：第一行是名稱", tip.lines[1], "Gone")
    check("H-1：第二行說明找不到", type(tip.lines[2]) == "string" and tip.lines[2] ~= "")
    eq("H-1：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-6：提示函式的參數位置與退路（「另外發現」1、2）
------------------------------------------------------------
do
    local g, ns = World()
    local A, tip = ns.Actions, g.tip
    local owner = {}
    tip:SetOwner(owner)
    A.Tooltip(tip, { kind = "spell", id = 133 })
    local args = tip.spellArgs or {}
    eq("H-6：SetSpellByID 第三個參數＝顯示副標", args[3], true)
    check("H-6：第四個參數（dontOverride）不擋覆蓋", args[4] ~= true)
    -- 存取器拿不到資料：回 false、提示框被藏起來（擁有者清掉）——修之前當成功，玩家看到空白
    g.tipNoData.SetSpellByID = true
    tip:SetOwner(owner)
    local ok = A.Tooltip(tip, { kind = "spell", id = 133 })
    check("H-6：沒資料時退到名稱", ok and tip.lines[1] == "spell133", tip.lines[1])
    eq("H-6：提示框接回原本的擁有者", tip.owner, owner)
    check("H-6：記進診斷", DiagHas(ns, "SetSpellByID"))
    -- 巨集代表的法術拿不到資料：同樣退到名稱
    g.macros[1] = { "Boom", 1, "/cast Fireball" }
    ns.env = g.env
    g.env.GetMacroSpell = function(i) if i == 1 then return 133 end end
    ns.Actions.InvalidateMacros()
    tip:SetOwner(owner)
    ok = A.Tooltip(tip, { kind = "macro", id = "Boom", text = "/cast Fireball" })
    check("H-6：巨集退到名稱", ok and tip.lines[1] == "Boom", tip.lines[1])
    eq("H-6：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-2：會變成另一個法術的技能（存基礎、施放基礎、顯示目前的覆蓋）
------------------------------------------------------------
-- a. 脫戰收進來：游標給的是覆蓋（第四個值）＋基礎（第五個值）→ 存基礎；動作格回報覆蓋 → 也換回基礎
do
    local g, ns = World(function(g) g.override[BASE] = OVER end)
    local A = ns.Actions
    g.cursor = { "spell", 1, "spell", OVER, BASE }
    local e = A.FromCursor()
    eq("H-2a：游標上的覆蓋存成基礎", e and e.id, BASE)
    g.cursor = nil
    g.bar[70] = { "spell", OVER }
    e = A.FromAction(70)
    eq("H-2a：動作格的覆蓋存成基礎", e and e.id, BASE)
    eq("H-2a：施放屬性用基礎（CastSpellByID 會施放目前的覆蓋）", A.Attributes({ kind = "spell", id = BASE }).spell, BASE)
    eq("H-2a：代表的法術＝目前的覆蓋（冷卻、可用、射程、數量跟它）", A.SpellOf({ kind = "spell", id = BASE }), OVER)
    eq("H-2a：圖示跟目前的覆蓋", A.Icon({ kind = "spell", id = BASE }), 1000 + OVER)
    g.override[BASE] = nil
    eq("H-2a：覆蓋結束後圖示回來", A.Icon({ kind = "spell", id = BASE }), 1000 + BASE)
end

-- b. 既有存檔裡是覆蓋後的編號：佈置時冪等校正成基礎（不寫遷移表），這個角色的「上次用的」跟著搬
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = { main = { kind = "spell", id = 100 }, entries = { { kind = "spell", id = 100 }, { kind = "spell", id = OVER, key = "Q" } } }
    -- 法術資料還沒到（FindBaseSpellByID 給原值）：不動
    ns.Layout.All("t")
    eq("H-2b：拿不到基礎法術時不改", p.flyouts[1].entries[2].id, OVER)
    g.override[BASE] = OVER
    ns.Layout.All("t")
    eq("H-2b：拿得到時換成基礎", p.flyouts[1].entries[2].id, BASE)
    eq("H-2b：鍵留著", p.flyouts[1].entries[2].key, "Q")
    ns.Layout.All("t")
    eq("H-2b：再跑一次不變（冪等）", p.flyouts[1].entries[2].id, BASE)
    eq("H-2b：選單那一格施放基礎", ns.Frames.Entry(1, 2).attrs.spell, BASE)
    eq("H-2b：別名＝目前的覆蓋（戰鬥中拖進覆蓋也認得是同一顆）", ns.Frames.Entry(1, 2).attrs.alias, "spell:" .. OVER)
    -- main 本身是覆蓋：FlyKey 變了，這個角色的「上次用的」跟著搬
    p.flyouts[2] = { main = { kind = "spell", id = OVER }, entries = { { kind = "spell", id = OVER }, { kind = "spell", id = 133 } } }
    local char = ns.Layout.CharRecord()
    char.last = char.last or {}
    char.last["spell:" .. OVER] = { kind = "spell", id = 133 }
    ns.Layout.All("t")
    eq("H-2b：main 換成基礎", p.flyouts[2].main.id, BASE)
    check("H-2b：上次用的跟著新的 FlyKey", char.last["spell:" .. BASE] ~= nil and char.last["spell:" .. OVER] == nil)
    -- 載入清洗（DB.CleanFly）也走同一套
    local fly = ns.DB.CleanFly({ main = { kind = "spell", id = 100 }, entries = { { kind = "spell", id = 100 }, { kind = "spell", id = OVER } } })
    eq("H-2b：清洗時換成基礎", fly and fly.entries[2].id, BASE)
    -- 基礎與覆蓋兩顆都在：去重
    fly = ns.DB.CleanFly({ main = { kind = "spell", id = 100 }, entries = { { kind = "spell", id = 100 }, { kind = "spell", id = BASE }, { kind = "spell", id = OVER } } })
    eq("H-2b：校正後重複的去掉", fly and #fly.entries, 2)
    eq("H-2b：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- c. 戰鬥中由片段收進來：存基礎、施放基礎，脫戰讀回存檔的是基礎
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.override[BASE] = OVER
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.cursor = { "spell", 1, "spell", OVER, BASE }
    W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    local e3 = ns.Frames.Entry(1, 3)
    eq("H-2c：戰鬥中收進來的施放基礎", e3.attrs.spell, BASE)
    eq("H-2c：身分是基礎", e3.attrs.ident, "spell:" .. BASE)
    eq("H-2c：覆蓋當別名", e3.attrs.alias, "spell:" .. OVER)
    -- 再拖一次基礎那顆（游標沒有第五個值）：認得是重複
    g.cursor = { "spell", 1, "spell", BASE }
    W:Drag(W.frames.MiliUIFlyoutsGrip1, "OnReceiveDrag")
    eq("H-2c：基礎那顆算重複", root.attrs.count1, 3)
    g.cursor = nil
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("H-2c：脫戰讀回存的是基礎", p.flyouts[1].entries[3] and p.flyouts[1].entries[3].id, BASE)
    eq("H-2c：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- d. 主快捷列的按鈕是會變身的法術：戰鬥中才第一次變身，換頁回來仍要掛得上（「另外發現」第 4 項）
do
    local g, ns, W, root, p = World(function(g) g.bar[3] = { "spell", BASE } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = BASE }, { kind = "spell", id = 133 })
    p.flyouts[1].slot = 3
    ns.Layout.All("t")
    eq("H-2d：掛在主列第 3 顆", root.attrs.host1, "ActionButton3")
    eq("H-2d：脫戰確認過那一格放的就是 main", root.attrs.anyspell1, true)
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.override[BASE] = OVER
    g.bar[3] = { "spell", OVER }               -- 動作格回報目前的覆蓋
    g.SetPage(2); W:SetState(ns.Pager.frame, "page", "2")
    eq("H-2d：換頁睡著", root.attrs.host1, nil)
    g.SetPage(1); W:SetState(ns.Pager.frame, "page", "1")
    eq("H-2d：換回來，變身後照樣掛上", root.attrs.host1, "ActionButton3")
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    -- 脫戰：動作格事件（變身會發）→ 重新佈置，別名換成「基礎＋目前的覆蓋」
    g.Fire("ACTIONBAR_SLOT_CHANGED", 3); g.RunTimers()
    eq("H-2d：脫戰後發佈的別名有基礎與覆蓋", root.attrs.leads1, ";spell:" .. BASE .. ";spell:" .. OVER .. ";")
    eq("H-2d：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- e. 戰鬥中把變身中的按鈕拖到別顆：放下的格子回報覆蓋，要認得是它（片段 settle 的 st-cid）
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", BASE } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = BASE }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    eq("H-2e：掛上", root.attrs.host1, "MultiBarBottomLeftButton1")
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    g.override[BASE] = OVER
    g.bar[61] = { "spell", OVER }
    g.buttons.MultiBarBottomLeftButton1.OnDragStart = function() g.bar[61] = nil; g.cursor = { "spell", 1, "spell", OVER, BASE } end
    W:Drag(g.buttons.MultiBarBottomLeftButton1, "OnDragStart")
    eq("H-2e：拿起來＝卸下", root.attrs.host1, nil)
    g.bar[62] = { "spell", OVER }; g.cursor = nil
    W:Drag(g.buttons.MultiBarBottomLeftButton2, "OnReceiveDrag")
    eq("H-2e：放到別顆（格子回報覆蓋）照樣跟過去", root.attrs.host1, "MultiBarBottomLeftButton2")
    eq("H-2e：記號用完清掉", root.attrs["st-cid"], nil)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("H-2e：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- f. 選單開著時變身：聽 SPELL_UPDATE_ICON，當下重畫圖示；關了就不聽（「另外發現」第 3 項）
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = BASE })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("H-2f：開著", root.attrs.open, 1)
    local ev = DisplayEv(g)
    check("H-2f：開著時聽 SPELL_UPDATE_ICON", ev and ev.events.SPELL_UPDATE_ICON)
    local seen = {}
    local Icon = ns.Actions.Icon
    ns.Actions.Icon = function(e, sp) seen[#seen + 1] = sp; return Icon(e, sp) end
    g.override[BASE] = OVER
    g.Fire("SPELL_UPDATE_ICON", BASE); g.RunTimers()
    local hit = false
    for _, sp in ipairs(seen) do if sp == OVER then hit = true end end
    check("H-2f：變身當下用覆蓋重畫圖示", hit)
    ns.Actions.Icon = Icon
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    check("H-2f：關了不聽", not (ev and ev.events.SPELL_UPDATE_ICON))
    eq("H-2f：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-3：坐騎（日誌的 SummonByID；隨機最愛不經 /run）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.mounts[50] = { "Swift Horse", 23229, 132261 }
    end)
    local A = ns.Actions
    local a = A.Attributes({ kind = "mount", id = 50 })
    eq("H-3：坐騎走自訂動作型別", a and a.type, A.MOUNT_TYPE)
    eq("H-3：坐騎編號放屬性", a and a.mountid, 50)
    a = A.Attributes({ kind = "mount", id = A.RANDOM_MOUNT })
    check("H-3：隨機最愛不用 /run", a and a.macrotext == nil and a.type == A.MOUNT_TYPE)
    g.cursor = { "mount", A.RANDOM_MOUNT }
    check("H-3：隨機最愛收得進來", A.FromCursor() ~= nil)
    g.cursor = nil
    p.flyouts[1] = { main = { kind = "spell", id = 100 },
        entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 133 }, { kind = "mount", id = 50 }, { kind = "mount", id = A.RANDOM_MOUNT } } }
    ns.Layout.All("t")
    local e3, e4 = ns.Frames.Entry(1, 3), ns.Frames.Entry(1, 4)
    eq("H-3：entry 上有點擊處理器（暴雪 PerformAction 用 rawget 找）", e3[A.MOUNT_TYPE], A.SummonMount)
    check("H-3：有點擊處理器", type(A.SummonMount) == "function")
    if A.SummonMount then A.SummonMount(e3); A.SummonMount(e4) end
    eq("H-3：叫日誌召喚那隻", g.summoned[1], 50)
    eq("H-3：隨機最愛＝SummonByID(0)", g.summoned[2], 0)
    -- 戰鬥中拖走前面那顆：坐騎往前搬一格，坐騎編號跟著搬（片段 copy 照 ENTRY_ATTRS）
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    W:Drag(ns.Frames.Entry(1, 2), "OnDragStart")
    local e2 = ns.Frames.Entry(1, 2)
    eq("H-3：搬格子後型別跟著", e2.attrs.type, A.MOUNT_TYPE)
    eq("H-3：搬格子後坐騎編號跟著", e2.attrs.mountid, 50)
    g.cursor = nil
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("H-3：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-4：登入後馬上打開——背包沒載入、物品資料晚到
------------------------------------------------------------
-- a. 背包還沒載入（行囊 0 格）：「隱藏用完的物品」不能把東西藏掉
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.bagSlots = 0
        g.bag[1001] = 0
        g.bag[1002] = 0
    end)
    p.hideLacking = true
    p.flyouts[1] = { main = { kind = "spell", id = 100 },
        entries = { { kind = "spell", id = 100 }, { kind = "item", id = 1001 }, { kind = "item", id = 1002 } } }
    ns.Layout.All("t")
    eq("H-4a：背包沒載入：一顆都不藏", root.attrs.count1, 3)
    check("H-4a：不知道＝不是沒有", ns.Actions.Have({ kind = "item", id = 1001 }) == nil)
    -- 背包載入了：照實際數量藏
    g.bagSlots = 16
    g.bag[1001] = 2
    g.Fire("BAG_UPDATE_DELAYED"); g.RunTimers()
    eq("H-4a：載入後照數量藏", root.attrs.count1, 2)
    eq("H-4a：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

-- b. 選單開著時物品資料才到：請一次、聽到貨事件、到了重畫、到齊就取消
do
    local g, ns, W, root, p = World(function(g)
        g.bar[61] = { "spell", 100 }
        g.bag[1003] = 5
        g.uncached[1003] = true
    end)
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "item", id = 1003 })
    ns.Layout.All("t")
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    local ev = DisplayEv(g)
    eq("H-4b：請伺服器送資料", g.requested[1003], 1)
    check("H-4b：開著而且有沒到的：聽到貨事件", ev and ev.events.GET_ITEM_INFO_RECEIVED and ev.events.ITEM_DATA_LOAD_RESULT)
    local counted = 0
    local Count = ns.Actions.Count
    ns.Actions.Count = function(e, sp) if e.id == 1003 then counted = counted + 1 end return Count(e, sp) end
    g.uncached[1003] = nil
    g.Fire("ITEM_DATA_LOAD_RESULT", 1003, true); g.RunTimers()
    check("H-4b：到了就重畫那顆（修之前要等下一個冷卻事件）", counted > 0)
    check("H-4b：到齊就不聽", not ev.events.GET_ITEM_INFO_RECEIVED and not ev.events.ITEM_DATA_LOAD_RESULT)
    ns.Actions.Count = Count
    eq("H-4b：同一個只請一次", g.requested[1003], 1)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("H-4b：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-7：套裝改名或刪除後那一顆（灰掉、提示說明、聽 EQUIPMENT_SETS_CHANGED）
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 }; g.sets.Tank = 7 end)
    local A = ns.Actions
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    local setEv
    for _, f in ipairs(g.anon) do if f.events and f.events.EQUIPMENT_SETS_CHANGED then setEv = f end end
    check("H-7：沒有套裝時不聽", setEv == nil)
    p.flyouts[1].entries[3] = { kind = "equipmentset", id = "Tank" }
    ns.Layout.All("t")
    for _, f in ipairs(g.anon) do if f.events and f.events.EQUIPMENT_SETS_CHANGED then setEv = f end end
    check("H-7：有套裝才聽", setEv ~= nil)
    local Gone = A.Gone or function() return nil end      -- 修之前沒有這支（測試照樣跑完、照樣紅）
    check("H-7：套裝在：不算不見", Gone({ kind = "equipmentset", id = "Tank" }) == false)
    g.sets.Tank = nil
    check("H-7：刪掉了：不見", Gone({ kind = "equipmentset", id = "Tank" }) == true)
    eq("H-7：不可用", (A.Usable({ kind = "equipmentset", id = "Tank" })), false)
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    local e3 = ns.Frames.Entry(1, 3)
    g.Fire("EQUIPMENT_SETS_CHANGED"); g.RunTimers()
    eq("H-7：開著的選單裡灰掉", e3.mfHave, false)
    eq("H-7：資料沒被刪", p.flyouts[1].entries[3].id, "Tank")
    g.sets.Tank = 8                                 -- 同名重建
    g.Fire("EQUIPMENT_SETS_CHANGED"); g.RunTimers()
    eq("H-7：回來了就恢復", e3.mfHave, true)
    eq("H-7：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-9：正中放開一律＝取代（決策 A3-5）：停留還沒亮起「取代」就放開，不能變成插入
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[61] = { "spell", 100 } end)
    p.flyouts[1] = { main = { kind = "spell", id = 100 },
        entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 200 }, { kind = "spell", id = 300 } } }
    ns.Layout.All("t")
    local Gap, Drop = ns.Gap, ns.Drop
    W:Click(g.buttons.MultiBarBottomLeftButton1, "LeftButton", false)
    local set = ns.Frames.Get(1)
    g.cursor = { "spell", 1, "spell", 7000, 7000 }
    g.Fire("CURSOR_CHANGED"); g.RunTimers()
    set.menu.mouseOver = true
    g.RunTickers()
    local s = Gap.sess
    check("H-9：開始讓位", s ~= nil)
    set.menu.mouseOver = false
    local origMouse = Gap.Mouse
    local gx, gy = Gap.Cell(s.g, 2)
    Gap.Mouse = function() return gx, gy - 14 end      -- 先停在第 2 顆靠宿主那側：空位打開
    g.now = 1; Gap.Step(0.016)
    g.now = 1.2; Gap.Step(0.016)
    eq("H-9：空位在第 2 格", s.gap, 2)
    -- 滑到第 3 顆（畫面上第 4 格，空位佔了一格）的正中，不等停留就放開
    local cx, cy = Gap.Cell(s.g, 4)
    Gap.Mouse = function() return cx, cy end
    g.now = 1.21; Gap.Step(0.016)
    Drop.CommitMenu(1)
    g.RunTimers()
    Gap.Mouse = origMouse
    local ids = {}
    for _, e in ipairs(p.flyouts[1].entries) do ids[#ids + 1] = tostring(e.id) end
    eq("H-9：正中放開＝取代第 3 顆（修之前：插在空位）", table.concat(ids, ","), "100,200,7000")
    check("H-9：被取代的回到游標", g.cursor and g.cursor[4] == 300)
    g.cursor = nil
    eq("H-9：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- H-5：右鍵視窗（圖示視窗）每次開都重掃上萬筆圖示
------------------------------------------------------------
do
    local g = G.New()
    g.bar[61] = { "spell", 100 }
    local env = g.env
    local ns = g.Boot()
    ns.profile.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t")
    g.RunTimers()
    -- 設定介面要的萬用假框（同 OptionsSmoke_test 的做法，精簡版）
    local NUM = { GetScale = 1, GetEffectiveScale = 1, GetFrameLevel = 5, GetVerticalScroll = 0, GetNumPoints = 0,
        GetValue = 0, GetNumLetters = 0, GetMaxLetters = 0 }
    local Mock
    Mock = function()
        local state = { text = "" }
        return setmetatable({}, { __index = function(self, k)
            if type(k) ~= "string" then return nil end
            if NUM[k] then return function() return NUM[k] end end
            if k == "ScrollBar" then local sb = Mock(); rawset(self, k, sb); return sb end
            if k:match("^Get.*Width$") or k:match("^Get.*Height$") or k == "GetLeft" or k == "GetTop" or k == "GetRight" or k == "GetBottom" then
                return function() return 10 end
            end
            if k == "GetText" then return function() return state.text end end
            if k == "SetText" then return function(_, t) state.text = t end end
            if k == "IsShown" or k == "IsVisible" then return function() return state.shown == true end end
            if k == "Show" then return function() state.shown = true end end
            if k == "Hide" then return function()
                state.shown = false
                local sc = rawget(self, "__scripts"); if sc and sc.OnHide then sc.OnHide(self) end
            end end
            if k == "SetShown" then return function(_, on) state.shown = on and true or false end end
            if k == "SetScript" or k == "HookScript" then return function(_, name, fn)
                local sc = rawget(self, "__scripts") or {}
                rawset(self, "__scripts", sc)
                sc[name] = fn
            end end
            if k:match("^Is") or k:match("^Has") or k:match("^Can") then return function() return false end end
            if k:match("^Get") then return function() return nil end end
            if k:match("^%u") then return function() return Mock() end end
            return nil
        end })
    end
    env.CreateFrame = function() return Mock() end
    env.CreateFont = function() return Mock() end
    env.UISpecialFrames = {}
    env.GetScreenWidth = function() return 1920 end
    env.GetScreenHeight = function() return 1080 end
    env.Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end, OpenToCategory = function() end }
    env.GameFontNormal, env.GameFontHighlight, env.GameFontNormalSmall = Mock(), Mock(), Mock()
    env.STANDARD_TEXT_FONT = "font"
    env.GetCVar = function() return nil end
    env.C_AddOns.GetAddOnMetadata = function() return "1.0.0" end
    local calls = 0
    env.GetLooseMacroIcons = function(t) t[#t + 1] = 11 end
    env.GetLooseMacroItemIcons = function(t) t[#t + 1] = 12 end
    env.GetMacroIcons = function(t) calls = calls + 1; for i = 1, 50 do t[#t + 1] = 100 + i end end
    env.GetMacroItemIcons = function(t) t[#t + 1] = 13 end
    env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
    local UI = {
        "Libs/MiliUIWidgets/Env.lua", "Libs/MiliUIWidgets/Widgets.lua", "Libs/MiliUIWidgets/ContextMenu.lua",
        "Libs/MiliUIWidgets/Controls.lua", "Libs/MiliUIWidgets/Window.lua", "Libs/MiliUIWidgets/BlizzOptions.lua",
    }
    for line in io.lines(Env.ROOT .. "/MiliUI_Flyouts.toc") do
        if line:match("^Options\\") then UI[#UI + 1] = (line:gsub("\\", "/")) end
    end
    local ok, err = pcall(Env.Load, env, UI, ns)
    check("H-5：設定介面載入", ok, err)
    if ok then
        local IW = ns.IconWindow
        IW.Open(1)
        eq("H-5：開窗當下不叫那四支大清單（分幀建，不卡一幀）", calls, 0)
        g.RunTimers()
        eq("H-5：之後幾幀建完", calls, 1)
        eq("H-5：清單齊了（問號＋四支去重）", IW.LoadIcons(), 1 + 1 + 1 + 50 + 1)
        IW.Close()
        IW.Open(1)
        g.RunTimers()
        eq("H-5：再開不重掃（修之前：關窗就丟、每次開都重來）", calls, 1)
        IW.Close()
        ns.Fire("ProfileChanged", "test")
        IW.Open(1)
        g.RunTimers()
        eq("H-5：切設定檔後過期、下次開才重建", calls, 2)
        IW.Close()
        eq("H-5：沒有錯誤", #ns.errors, 0, ns.errors[1])
    end
end

T.done()
