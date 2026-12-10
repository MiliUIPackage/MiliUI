-- 彈出列搬出設定檔（決策 J 節）的整合測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Library_test.lua
-- 同一份存檔、兩個角色輪流登入（A＝Mili 法師、B＝Alt 戰士）：只出現在放過的角色、拉出來（獨立／同步／放下後的小框）、
-- 一邊改另一邊登入看、改成獨立、改回同步（確認框兩個分支）、刪除、主列格號互不影響、切設定檔彈出列不變、
-- 舊存檔載入後乾淨、自動彈出列的角色專用巨集、頁面的列資料與反灰條件
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Library_test")
local check, eq = T.check, T.eq

local GUID = { A = "Player-1-0000AAAA", B = "Player-1-0000BBBB" }

-- who 這個角色帶著 db 登入（db nil＝全新存檔）
local function Login(who, db, setup)
    local g = G.New()
    if who == "B" then g.SetChar(GUID.B, "Alt", "WARRIOR") end
    if db then g.env.MiliUI_Flyouts_DB = db end
    if setup then setup(g) end
    local ns = g.Boot()
    g.RunTimers()
    return g, ns
end

local function DB(g) return g.env.MiliUI_Flyouts_DB end

local function Discard(g, slot, id)
    g.bar[slot] = nil; g.cursor = { "spell", 1, "spell", id, id }
    g.Fire("ACTIONBAR_SLOT_CHANGED", slot); g.Fire("CURSOR_CHANGED"); g.RunTimers()
    g.cursor = nil; g.Fire("CURSOR_CHANGED"); g.RunTimers()
end

local function RowOf(rows, fly)
    for _, r in ipairs(rows) do if r.fly == fly then return r end end
end

------------------------------------------------------------
-- 1. A 建一個；B 登入：只出現在放過的角色（列上有同樣的技能也不長出來）
------------------------------------------------------------
local gA, nsA = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
gA.F[1] = nsA.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
nsA.Layout.All("t"); gA.RunTimers()
local flyA = gA.F[1]
eq("A：掛上", gA.root.attrs.host1, "MultiBarBottomLeftButton1")
eq("A：擁有者是 A", flyA.owner, GUID.A)

local gB, nsB = Login("B", DB(gA), function(g) g.bar[61] = { "spell", 100 } end)
eq("B：列上有同樣的技能也不長出 A 的彈出列（決策 J-1 第 3 點）", #gB.F, 0)
eq("B：沒有掛任何東西", gB.root.attrs.host1, nil)
local chars = nsB.Library.Chars()
eq("B 的角色清單：第一列是自己", chars[1].me, true)
eq("B 的角色清單：A 也在", chars[2] and chars[2].key, GUID.A)
eq("A 的彈出列數量", chars[2] and chars[2].count, 1)
local rowsA = nsB.Library.Rows(GUID.A)
eq("B 看 A 的清單：一列", #rowsA, 1)
eq("狀態是別的角色的", rowsA[1].state, "other")
eq("獨立（沒有人同步）", rowsA[1].synced, false)
check("能放到列上", rowsA[1].canPlace, rowsA[1].placeWhy)

------------------------------------------------------------
-- 2. 拉出來（技能已經在看得到的按鈕上：直接接上）→ 小框 → 不選 8 秒＝獨立
------------------------------------------------------------
check("Place", nsB.Library.Place(rowsA[1].fly))
eq("B 開始用一個", #gB.F, 1)
local mine = gB.F[1]
check("照「獨立」先接上：是複本", mine ~= rowsA[1].fly and mine.src == rowsA[1].fly.id)
eq("接上那顆", gB.root.attrs.host1, "MultiBarBottomLeftButton1")
check("小框出現", nsB.Library.prompt ~= nil and nsB.Library.prompt.fly == mine)
eq("小框知道掛在哪顆", nsB.Library.prompt.host, "MultiBarBottomLeftButton1")
gB.Advance(nsB.Library.PROMPT_SECS - 1)
check("還沒到時間", nsB.Library.prompt ~= nil)
gB.Advance(2)
eq("8 秒沒選：收掉", nsB.Library.prompt, nil)
eq("＝獨立：B 還是用複本", gB.F[1], mine)
eq("A 那份沒人跟它同步", #nsB.store:Users(flyA.id), 1)

------------------------------------------------------------
-- 3. 事後切換：改回跟來源同步（內容一樣不必確認）、改成獨立
------------------------------------------------------------
local row = RowOf(nsB.Library.Rows(), mine)
check("獨立而且有來源：給「跟 X 同步」", row.canSync)
eq("沒有改成獨立的按鈕", row.canDetach, false)
eq("來源的使用者", row.srcUsers and row.srcUsers[1], GUID.A)
check("內容一樣：直接同步", nsB.Library.AskSync(mine))
eq("B 現在跟 A 用同一份", gB.F[1].id, flyA.id)
check("B 原本那份留在清單", nsB.store:Get(mine.id) ~= nil)
eq("掛在哪沒變", gB.root.attrs.host1, "MultiBarBottomLeftButton1")
row = RowOf(nsB.Library.Rows(), gB.F[1])
check("同步中：鏈結（synced）", row.synced)
eq("跟誰同步", row.others[1], GUID.A)
check("同步中：給「改成獨立」", row.canDetach)
eq("同步中不給「跟來源同步」", row.canSync, false)
local text = nsB.Library.NameList(row.others)
check("名單帶角色名（不帶伺服器）", text:find("Mili", 1, true) ~= nil and not text:find("Shadowmoon", 1, true))

-- B 改內容（同步中）→ A 登入看到新內容
gB.F[1].name = "B改的"
nsB.Model.Add(gB.F[1], { kind = "spell", id = 155 })
local gA2, nsA2 = Login("A", DB(gB), function(g) g.bar[61] = { "spell", 100 } end)
eq("A 登入：同一份、新名字", gA2.F[1].name, "B改的")
eq("A 登入：新加的那顆也在", #gA2.F[1].entries, 3)
eq("A 照樣掛著", gA2.root.attrs.host1, "MultiBarBottomLeftButton1")

-- 回到 B：改成獨立（自己得一份，A 不受影響）
gB, nsB = Login("B", DB(gA2), function(g) g.bar[61] = { "spell", 100 } end)
local shared = gB.F[1]
check("改成獨立", nsB.Library.Detach(shared))
local own = gB.F[1]
check("B 用自己的複本", own ~= shared and own.src == shared.id)
eq("A 那份只剩 A", table.concat(nsB.store:Users(shared.id), ","), GUID.A)
eq("仍掛著", gB.root.attrs.host1, "MultiBarBottomLeftButton1")

-- 改回同步：內容不一樣 → 先確認（取消＝不動；確定＝以對方為準）
own.name = "只有B有"
local asked
nsB.Confirm = { Show = function(spec) asked = spec end }
eq("內容不一樣：先問", select(2, nsB.Library.AskSync(own)), "asked")
check("確認框講清楚以對方為準、我原本那份留著", asked and asked.note and asked.note:find("清單", 1, true) ~= nil, asked and asked.note)
eq("還沒確定：沒動", gB.F[1], own)
if asked.onCancel then asked.onCancel() end
eq("取消：沒動", gB.F[1], own)
asked.onAccept()
eq("確定：改用 A 那份", gB.F[1], shared)
check("我原本那份留在清單裡（沒人用）", nsB.store:Get(own.id) ~= nil and #nsB.store:Users(own.id) == 0)
eq("沒在用的列在頁面下面", RowOf(nsB.Library.Rows(), own).state, "idle")

------------------------------------------------------------
-- 4. 主列格號互不影響：A 放主列第 3 格、B 放主列第 2 頁第 3 格（同一份同步中）
------------------------------------------------------------
nsB.store:UseOf(shared).slot = 15
local gA3, nsA3 = Login("A", DB(gB), function(g) g.bar[61] = { "spell", 100 } end)
-- A 把技能從多列搬到主列第 3 格（Follow 跟過去、記上格號）
gA3.bar[61] = nil; gA3.bar[3] = { "spell", 100 }
gA3.Fire("ACTIONBAR_SLOT_CHANGED", 61); gA3.Fire("ACTIONBAR_SLOT_CHANGED", 3); gA3.RunTimers()
eq("A 的格號", nsA3.store:UseOf(gA3.F[1]).slot, 3)
eq("B 的格號沒被蓋", nsA3.store:UseOf(gA3.F[1], GUID.B).slot, 15)

------------------------------------------------------------
-- 5. 切設定檔：彈出列不變
------------------------------------------------------------
check("切到職業設定檔", nsA3.Profiles.Do("Use", "Mage"))
gA3.RunTimers()
eq("切設定檔後還在用同一個", gA3.F[1] and gA3.F[1].id, shared.id)
eq("照樣掛著", gA3.root.attrs.host3 or gA3.root.attrs.host1, "ActionButton3")
nsA3.Profiles.Do("Reset")
eq("重置設定檔不動彈出列", #gA3.F, 1)

------------------------------------------------------------
-- 6. 刪除：確認框列出還在同步的角色；刪了之後 B 登入時那筆使用記錄已經清掉
------------------------------------------------------------
local t1, note = nsA3.Library.DeleteText(gA3.F[1])
check("確認框主句", t1:find("B改的", 1, true) ~= nil, t1)
check("有人同步：列出名單、說明他們那邊也會消失", note and note:find("Alt", 1, true) ~= nil, note)
check("刪除", nsA3.Library.Delete(gA3.F[1]))
eq("A 不再有", #gA3.F, 0)
eq("A 的按鈕卸下", gA3.root.attrs.host3, nil)
local gB2, nsB2 = Login("B", DB(gA3), function(g) g.bar[61] = { "spell", 100 } end)
eq("B 登入：使用記錄清掉", #gB2.F, 0)
eq("B 登入：沒有錯誤", #nsB2.errors, 0, nsB2.errors[1])
check("B 自己的那份還在清單（沒人用）", nsB2.store:Get(own.id) ~= nil)

------------------------------------------------------------
-- 7. 放下後的小框：選「同步」、以及進戰鬥立刻收掉
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local src = g.F[1]
    local g2, ns2 = Login("B", DB(g), function(g2) g2.bar[61] = { "spell", 100 } end)
    ns2.Library.Place(src)
    local copy = g2.F[1]
    check("選同步", ns2.Library.Choose("sync"))
    eq("改成用 A 那份", g2.F[1].id, src.id)
    eq("為了先接上複製的那份收掉（沒人用）", ns2.store:Get(copy.id), nil)
    eq("小框收掉", ns2.Library.prompt, nil)
    check("仍掛著", g2.root.attrs.host1 == "MultiBarBottomLeftButton1")

    -- 進戰鬥：小框立刻收掉（＝獨立）
    ns2.Library.Detach(g2.F[1])
    local other = ns2.store:Create(ns2.Model.New({ kind = "spell", id = 300 }, { kind = "spell", id = 301 }))
    ns2.store:Drop(other)
    other.owner = GUID.A
    g2.bar[62] = { "spell", 300 }
    ns2.Library.Place(other)
    check("小框出現", ns2.Library.prompt ~= nil)
    g2.SetCombat(true); g2.Fire("PLAYER_REGEN_DISABLED")
    eq("進戰鬥：收掉", ns2.Library.prompt, nil)
    local placed
    for _, f in ipairs(g2.F) do if f.src == other.id then placed = f end end
    check("留下的是獨立的複本", placed ~= nil)
    -- 戰鬥中：操作反灰、Place 拒絕
    local r = RowOf(ns2.Library.Rows(GUID.A), other)
    eq("戰鬥中不能放到列上", r and r.canPlace, false)
    eq("戰鬥中 Place 拒絕", ns2.Library.Place(other), false)
    eq("戰鬥中 Detach 拒絕", ns2.Library.Detach(g2.F[1]), false)
    eq("戰鬥中 Delete 拒絕", ns2.Library.Delete(g2.F[1]), false)
    g2.SetCombat(false); g2.Fire("PLAYER_REGEN_ENABLED"); g2.RunTimers()
end

------------------------------------------------------------
-- 8. 拉出來、技能不在列上：拿到游標上；放到按鈕＝接上；沒放成＝當作沒發生（複本收掉）
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    local src = g.F[1]
    local g2, ns2 = Login("B", DB(g))
    local n0 = 0
    for _ in pairs(ns2.db.flyouts) do n0 = n0 + 1 end
    check("Place", ns2.Library.Place(src))
    eq("拿到游標上", g2.cursor and g2.cursor[4], 100)
    eq("還沒放：沒有小框", ns2.Library.prompt, nil)
    -- 放到按鈕
    g2.bar[64] = { "spell", 100 }; g2.cursor = nil
    g2.Fire("ACTIONBAR_SLOT_CHANGED", 64); g2.Fire("CURSOR_CHANGED"); g2.Advance(1)      -- 不跑到小框逾時
    eq("放到按鈕就接上", g2.root.attrs.host1, "MultiBarBottomLeftButton4")
    check("放成了才問", ns2.Library.prompt ~= nil)
    ns2.Library.Choose("separate")
    eq("選獨立：收掉", ns2.Library.prompt, nil)
    -- 再拉一次另一個：沒放成（右鍵丟掉游標）
    local other = ns2.store:New(ns2.Model.New({ kind = "spell", id = 500 }, { kind = "spell", id = 501 }))
    other.owner = GUID.A
    local before = 0
    for _ in pairs(ns2.db.flyouts) do before = before + 1 end
    check("Place 第二個", ns2.Library.Place(other))
    g2.cursor = nil; g2.Fire("CURSOR_CHANGED"); g2.RunTimers()
    local after = 0
    for _ in pairs(ns2.db.flyouts) do after = after + 1 end
    eq("沒放成：B 沒有多用一個", #g2.F, 1)
    eq("沒放成：為它複製的那份也收掉", after, before)
    eq("沒有聊天說「拿掉了」", #ns2.store:Recent(), 0)
end

------------------------------------------------------------
-- 9. 這個角色用不了它的主動作：整列反灰並說明
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 } end)
    g.env.IsPlayerSpell = function(id) return id == 100 end
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    local other = ns.store:New(ns.Model.New({ kind = "spell", id = 777 }, { kind = "spell", id = 778 }))
    local mac = ns.store:New(ns.Model.New({ kind = "macro", id = "別人的", text = "/cast X" }, { kind = "spell", id = 133 }))
    ns.Layout.All("t"); g.RunTimers()
    local rows = ns.Library.Rows()
    eq("自己的技能：可以", RowOf(rows, g.F[1]) and RowOf(rows, g.F[1]).canUse, true)
    local r = RowOf(rows, other)
    eq("不會的技能：不行", r.canUse, false)
    eq("不會的技能：不能放", r.canPlace, false)
    check("說明原因", type(r.placeWhy) == "string" and r.placeWhy ~= "")
    eq("沒有的巨集：不行", RowOf(rows, mac).canUse, false)
    eq("Place 拒絕", ns.Library.Place(other), false)
    eq("掛在列上的：不給放", RowOf(ns.Library.Rows(), g.F[1]).canPlace, false)
end

------------------------------------------------------------
-- 10. 頁面的排列：這個角色＝在用的在前、沒在用的在後，最近拿掉的排在沒在用那群最上面
------------------------------------------------------------
do
    local g, ns = Login("A", nil, function(g) g.bar[61] = { "spell", 100 }; g.bar[62] = { "spell", 200 } end)
    local old = ns.store:Create(ns.Model.New({ kind = "spell", id = 900 }, { kind = "spell", id = 901 }))
    ns.store:Drop(old)
    g.F[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    g.F[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.Layout.All("t"); g.RunTimers()
    local b = g.F[2]
    Discard(g, 62, 200)
    local rows = ns.Library.Rows()
    eq("第一列：在用（掛在列上）", rows[1].state, "on")
    eq("第二列：最近拿掉的（沒在用那群的最上面）", rows[2].fly, b)
    eq("最近拿掉的狀態", rows[2].state, "idle")
    check("最近拿掉的帶時間", rows[2].recent ~= nil)
    eq("第三列：其餘沒在用的", rows[3].fly, old)
    -- 一般頁的入口（/mfly undo）照樣能用
    g.env.SlashCmdList.MILIUIFLYOUTS("undo"); g.RunTimers()
    eq("undo：放回列上", #g.F, 2)
end

------------------------------------------------------------
-- 11. 舊存檔（彈出列在設定檔裡）載入：舊欄位丟掉、不報錯、沒有東西在用
------------------------------------------------------------
do
    local old = {
        dbVersion = 1,
        profiles = { ["Mili - Shadowmoon"] = { size = 1.5,
            flyouts = { { main = { kind = "spell", id = 100 }, entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 133 } }, slot = 3 } },
            trash = { { fly = { main = { kind = "spell", id = 5 } }, t = 1, why = "discard" } } } },
        chars = { [GUID.A] = { profile = "Mili - Shadowmoon", name = "Mili - Shadowmoon",
            hosts = { ["spell:100"] = { "ActionButton3" } }, last = { ["spell:100"] = { kind = "spell", id = 133 } },
            laid = { ActionButton3 = { way = "TOP", scale = 1 } } } },
    }
    local g, ns = Login("A", old, function(g) g.bar[61] = { "spell", 100 } end)
    eq("舊存檔：沒有錯誤", #ns.errors, 0, ns.errors[1])
    eq("舊的設定檔裡的 flyouts 丟掉", ns.db.profiles["Mili - Shadowmoon"].flyouts, nil)
    eq("舊的設定檔裡的 trash 丟掉", ns.db.profiles["Mili - Shadowmoon"].trash, nil)
    eq("舊的 hosts 丟掉", ns.db.chars[GUID.A].hosts, nil)
    eq("舊的 last 丟掉", ns.db.chars[GUID.A].last, nil)
    eq("沒有東西在用（使用者會重新擺）", #g.F, 0)
    eq("設定留著", ns.profile.size, 1.5)
    eq("DB_VERSION 沒動（決策 J-7）", ns.db.dbVersion, 1)
end

------------------------------------------------------------
-- 12. 自動彈出列：角色專用巨集不會被別的角色後來建的帳號巨集搶走（G-1 留下的邊角，決策 J-5）
------------------------------------------------------------
do
    local function Macros(g, acc, char)
        g.env.MAX_ACCOUNT_MACROS, g.env.MAX_CHARACTER_MACROS = 120, 30
        g.macros = {}
        for i, m in ipairs(acc) do g.macros[i] = m end
        for i, m in ipairs(char) do g.macros[120 + i] = m end
        g.env.GetNumMacros = function() return #acc, #char end
        g.env.PickupMacro = function(i) g.cursor = { "macro", i } end
    end
    -- A：一般巨集滿了的時代建了角色專用的「食物」放在列上
    local g, ns = Login("A", nil, function(g)
        Macros(g, {}, { { "我的食物", 1, "#mfly:food" } })
        g.bar[61] = { "macro", 121 }
    end)
    eq("A：認回列上的角色專用巨集", g.F[1] and g.F[1].auto, "food")
    eq("A：記錄指著角色專用那支", g.F[1].main.id, "我的食物")
    eq("A：掛上", g.root.attrs.host1, "MultiBarBottomLeftButton1")
    local recA = g.F[1]
    -- B 後來建了帳號巨集「食物」並用它（B 自己的一份，不是同一筆）
    local g2, ns2 = Login("B", DB(g), function(g2)
        Macros(g2, { { "食物", 1, "#mfly:food" } }, {})
        g2.bar[61] = { "macro", 1 }
    end)
    eq("B：自己的一份", g2.F[1] and g2.F[1].owner, GUID.B)
    check("B：不是 A 那一筆", g2.F[1] and g2.F[1].id ~= recA.id)
    -- A 再登入：帳號巨集在前面，但 A 的記錄照樣指著自己列上那支
    local g3, ns3 = Login("A", DB(g2), function(g3)
        Macros(g3, { { "食物", 1, "#mfly:food" } }, { { "我的食物", 1, "#mfly:food" } })
        g3.bar[61] = { "macro", 121 }
    end)
    eq("A：記錄沒被改指帳號那支", g3.F[1] and g3.F[1].main.id, "我的食物")
    eq("A：仍然掛著（不是失聯）", g3.root.attrs.host1, "MultiBarBottomLeftButton1")
    eq("A：只用一份", #g3.F, 1)
    -- 自動彈出列不能同步：別的角色拉 A 的那份＝獨立、不問
    local rows = ns2.Library.Rows(GUID.A)
    eq("同步按鈕不給（自動）", rows[1] and rows[1].canSync, nil)
    -- 從看得到的列丟掉之後、只剩藏起來的列上有它：不再被認回（F3-7a／Z2，決策 J-5）
    g3.bar[62] = { "macro", 121 }
    g3.buttons.MultiBarBottomLeftButton2.shown = false
    g3.bar[61] = nil; g3.cursor = { "macro", 121 }
    g3.Fire("ACTIONBAR_SLOT_CHANGED", 61); g3.Fire("CURSOR_CHANGED"); g3.RunTimers()
    g3.cursor = nil; g3.Fire("CURSOR_CHANGED"); g3.RunTimers()
    ns3.Layout.All("t"); g3.RunTimers()
    eq("只在藏起來的列上：不認回", #g3.F, 0)
    -- 再放回看得到的列：接回 A 自己原本那一份（不是新建）
    g3.bar[63] = { "macro", 121 }
    g3.Fire("ACTIONBAR_SLOT_CHANGED", 63); g3.RunTimers()
    eq("放回看得到的列：接回", #g3.F, 1)
    eq("接回的是原本那一份", g3.F[1] and g3.F[1].id, recA.id)
end

T.done()
