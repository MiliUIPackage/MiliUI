-- 同類插件 1.8.2→1.9.1 對照（DECISIONS M 節）的回歸測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review8_test.lua
-- M-5 刪掉自動彈出列時列上的巨集一併拿下（不然下一次佈置又認回一份新的）
-- M-6 「你的彈出列」頁這個角色的列圖示跟快捷列上的疊圖同一套（顯示上次用的、自訂圖）
-- M-7 自動接回沒有時限；快取跟著設定檔、清單變動清掉
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review8_test")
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
local function Macros(g, acc, char)
    g.env.MAX_ACCOUNT_MACROS, g.env.MAX_CHARACTER_MACROS = 120, 30
    g.macros = {}
    for i, m in ipairs(acc) do g.macros[i] = m end
    for i, m in ipairs(char or {}) do g.macros[120 + i] = m end
    g.env.GetNumMacros = function() return #acc, #(char or {}) end
    g.env.PickupMacro = function(i) g.cursor = { "macro", i } end
end
local function RowOf(rows, fly)
    for _, r in ipairs(rows) do if r.fly == fly then return r end end
end
local function Discard(g, slot, id)
    g.bar[slot] = nil; g.cursor = { "spell", 1, "spell", id, id }
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end
-- 動作格變了之後遊戲會發的事件（插件自己拿下巨集之後也一樣會收到）
local function SlotsChanged(g, slots)
    for _, s in ipairs(slots) do g.Fire("ACTIONBAR_SLOT_CHANGED", s) end
    g.Fire("CURSOR_CHANGED"); g.RunTimers()
end

------------------------------------------------------------
-- M-5：自動彈出列的巨集在看得到的列、藏起來的列、主列別頁都有 → 刪掉之後全部拿下，不再長回來
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g)
        Macros(g, { { "食物", 1, "#mfly:food" } }, { { "我的食物", 1, "#mfly:food" } })
        g.bar[61] = { "macro", 1 }        -- 看得到的列
        g.bar[62] = { "macro", 121 }      -- 同一個代號的角色專用巨集，在藏起來的那顆
        g.bar[14] = { "macro", 1 }        -- 主列第 2 頁（目前在第 1 頁）
        g.bar[63] = { "spell", 100 }      -- 不相干的
    end)
    g.buttons.MultiBarBottomLeftButton2.shown = false
    ns.Layout.All("t"); g.RunTimers()
    local fly = g.F[1]
    eq("M-5：認回列上的食物巨集", fly and fly.auto, "food")
    local slots = ns.Auto.MacroSlots("food")
    eq("M-5：三格放著 #mfly:food（含藏起來的、別頁）", table.concat(slots, ","), "14,61,62")
    local _, note = ns.Library.DeleteText(fly)
    local MACRO_NOTE = ns.L["Its macro comes off your action bars too."]
    check("M-5：確認框說巨集會一起拿下", note and note:find(MACRO_NOTE, 1, true))

    -- 游標上有東西：拒絕、什麼都不動
    g.cursor = { "item", 5 }
    eq("M-5：游標有東西 → 不刪", ns.Library.Delete(fly), false)
    eq("M-5：游標有東西 → 說原因", g.warned[#g.warned], ns.L["Your cursor is already holding something. Put it on a bar or clear it first."])
    eq("M-5：游標有東西 → 還在用", #g.F, 1)
    eq("M-5：游標有東西 → 列沒動", g.bar[61] and g.bar[61][1], "macro")
    eq("M-5：游標上的東西還在", g.cursor and g.cursor[1], "item")
    g.cursor = nil

    check("M-5：刪除", ns.Library.Delete(fly))
    eq("M-5：看得到的那格拿下", g.bar[61], nil)
    eq("M-5：藏起來的那格拿下", g.bar[62], nil)
    eq("M-5：別頁那格拿下", g.bar[14], nil)
    eq("M-5：不相干的沒動", g.bar[63] and g.bar[63][2], 100)
    eq("M-5：游標清空", g.cursor, nil)
    SlotsChanged(g, { 14, 61, 62 })
    ns.Layout.All("t"); g.RunTimers()
    eq("M-5：沒有長回來（1.9.0-F1）", #g.F, 0)
    eq("M-5：清單裡沒有任何食物", Count(ns.store.sv.flyouts), 0)
    eq("M-5：巨集本身還在巨集清單裡", g.macros[1] and g.macros[1][1], "食物")
    -- 之後玩家自己再把巨集放上列：照舊認回（放上去＝要它）
    g.bar[64] = { "macro", 1 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 64); g.RunTimers()
    eq("M-5：再放上列 → 照舊認回", g.F[1] and g.F[1].auto, "food")
end

------------------------------------------------------------
-- M-5：一般彈出列不動列（技能留在按鈕上）；確認框沒有巨集那一句
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local _, note = ns.Library.DeleteText(g.F[1])
    eq("M-5 一般：確認框沒有巨集那一句", note, nil)
    check("M-5 一般：刪除", ns.Library.Delete(g.F[1]))
    eq("M-5 一般：技能留在按鈕上", g.bar[61] and g.bar[61][2], 100)
    g.bar[61] = nil; g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.RunTimers()
    g.bar[61] = { "spell", 100 }; g.Fire("ACTIONBAR_SLOT_CHANGED", 61); g.RunTimers()
    eq("M-5 一般：同技能放回同一格也不回來", #g.F, 0)
end

------------------------------------------------------------
-- M-5：別的角色那一份（不是我的）＝不動我的列；我自己還有同一種在用＝那支巨集是它的宿主，不動
------------------------------------------------------------
do
    -- B 先建一份自己的食物
    local gB, nsB = Login("B", nil, function(g)
        Macros(g, { { "食物", 1, "#mfly:food" } })
        g.bar[61] = { "macro", 1 }
    end)
    local flyB = gB.F[1]
    eq("M-5 他人：B 的食物", flyB and flyB.owner, GUID.B)
    -- A 登入，列上也有那支巨集（A 自己的一份）
    local g, ns = Login("A", DB(gB), function(g)
        Macros(g, { { "食物", 1, "#mfly:food" } })
        g.bar[61] = { "macro", 1 }
    end)
    local flyA = g.F[1]
    eq("M-5 他人：A 自己的一份", flyA and flyA.owner, GUID.A)
    local other = ns.store:Get(flyB.id)
    local _, note = ns.Library.DeleteText(other)
    local MACRO_NOTE = ns.L["Its macro comes off your action bars too."]
    check("M-5 他人：刪 B 那份的確認框沒有巨集那一句", not (note or ""):find(MACRO_NOTE, 1, true))
    check("M-5 他人：刪 B 那份", ns.Library.Delete(other))
    eq("M-5 他人：A 的列沒動", g.bar[61] and g.bar[61][1], "macro")
    eq("M-5 他人：A 那份照用", g.F[1], flyA)
    -- A 另外留著一份沒在用的舊食物（例：之前拿掉過）：刪它不能拿掉 A 在用那份的宿主
    local old = ns.store:New({ auto = "food", main = { kind = "macro", id = "食物", text = "#mfly:food" }, entries = {} })
    eq("M-5 同種：舊的那份是 A 的、沒在用", old.owner == GUID.A and ns.store:UseOf(old) == nil, true)
    local _, note2 = ns.Library.DeleteText(old)
    check("M-5 同種：確認框沒有巨集那一句", not (note2 or ""):find(MACRO_NOTE, 1, true))
    check("M-5 同種：刪舊的那份", ns.Library.Delete(old))
    eq("M-5 同種：在用那份的巨集沒被拿下", g.bar[61] and g.bar[61][1], "macro")
    eq("M-5 同種：在用那份照用", g.F[1], flyA)
end

------------------------------------------------------------
-- M-6：頁面上這個角色的列圖示＝快捷列上宿主畫的那張
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local fly = g.F[1]
    local A = ns.Actions
    local function Icon() return RowOf(ns.Library.Rows(), fly).icon end
    local main, entry = A.Icon({ kind = "spell", id = 100 }), A.Icon({ kind = "spell", id = 133 })
    eq("M-6：預設畫主技能", Icon(), main)
    g.Use(fly).last = { kind = "spell", id = 133 }
    ns.profile.showLast = false
    eq("M-6：沒開顯示上次用的 → 主技能", Icon(), main)
    ns.profile.showLast = true
    eq("M-6：開了顯示上次用的 → 上次那顆（跟快捷列一樣）", Icon(), entry)
    local kind, what = ns.HostOverlay.Want(fly)
    eq("M-6：跟宿主疊圖同一張", Icon(), ns.HostOverlay.Texture(kind, what))
    fly.showLast = false
    eq("M-6：這個彈出列自己關掉 → 主技能", Icon(), main)
    fly.showLast = nil
    fly.icon, fly.hostIcon, fly.showLast = 4242, "custom", false
    eq("M-6：自訂圖", Icon(), 4242)
    fly.icon, fly.hostIcon, fly.showLast = nil, nil, nil
    -- 上次用的已經不在選單裡：快捷列畫回主技能，頁面也是
    g.Use(fly).last = { kind = "spell", id = 999 }
    eq("M-6：上次那顆不在選單裡 → 主技能", Icon(), main)
    -- 沒在用的（拿掉了）：畫主技能，不看上次用的
    g.Use(fly).last = { kind = "spell", id = 133 }
    Discard(g, 61, 100)
    eq("M-6：拿掉了", #g.F, 0)
    -- 開著「顯示上次用的」拖起來的是畫面上那顆，它變成新的主技能（HostOverlay 的地雷 17）⇒ 比現在的 main
    eq("M-6：沒在用 → 主技能", Icon(), A.Icon(fly.main))
end

------------------------------------------------------------
-- M-7：自動接回沒有時限；提示不再說 10 分鐘；開關切換、切設定檔都會讓快取重算
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    g.env.__printed = {}
    Discard(g, 61, 100)
    local said = table.concat(g.env.__printed or {}, "\n")
    local want = ns.L["Took the flyout on %s (%d icons) off your bars. Put the spell back on a bar to bring it back, or type /mfly undo."]
    check("M-7：聊天說放回就會回來（不提時限）", said:find(want:format(ns.Trash.Label(ns.store:Get(1)), 2), 1, true), said)
    eq("M-7：沒有 WINDOW 常數", ns.Trash.WINDOW, nil)
    -- 開關關掉 → 快取沒有它；切設定檔回到開著的 → 快取重算
    ns.profile.autoBack = false
    ns.Trash.Invalidate()
    eq("M-7：關掉時不在快取", Count(ns.Trash.ReturnKeys()), 0)
    ns.profile.autoBack = nil
    ns.Fire("ProfileChanged", "test")
    eq("M-7：切設定檔後快取重算", Count(ns.Trash.ReturnKeys()), 1)
    g.Advance(30 * 24 * 3600)
    g.bar[65] = { "spell", 100 }
    g.Fire("ACTIONBAR_SLOT_CHANGED", 65); g.RunTimers()
    eq("M-7：一個月後放回照樣接回", #g.F, 1)
    eq("M-7：掛在放的那一格", g.root.attrs.host1, "MultiBarBottomLeftButton5")
    -- 頁面放回（LibraryChanged）之後快取不留舊的
    Discard(g, 65, 100)
    eq("M-7：第二次拿掉", #g.F, 0)
    eq("M-7：第二次拿掉的不在快取（again）", Count(ns.Trash.ReturnKeys()), 0)
end

T.done()
