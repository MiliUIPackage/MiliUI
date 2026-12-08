-- 自動 flyout 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Auto_test.lua
-- 一、Core/AutoRules.lua（★純邏輯，純 Lua 環境）：分類、排序、輪流分配、預設名稱（含 UTF-8 截斷）、巨集識別行、
--     巨集改內文的比對（地雷 2）、法師兩組的順序
-- 二、Modules/Auto.lua（照 TOC 跑在受限環境 harness 上）：建宿主巨集＋記錄、背包重整、空了的灰圖、
--     巨集改名跟著走、一般巨集改內文跟著走、巨集欄滿了、自訂組合建立／重複／上限／刪除、指令代號
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Auto_test")
local check, eq = T.check, T.eq

------------------------------------------------------------
-- 一、純邏輯
------------------------------------------------------------
local R = Env.Load(Env.Pure(), { "Core/AutoRules.lua" }).AutoRules

-- 分類
eq("非消耗品", R.Classify({ classID = 2, subClassID = 1 }), nil)
eq("藥水", R.Classify({ classID = 0, subClassID = 1 }), "potion")
eq("藥劑", R.Classify({ classID = 0, subClassID = 2 }), "elixir")
eq("精煉藥劑", R.Classify({ classID = 0, subClassID = 3 }), "flask")
eq("卷軸（舊子分類）", R.Classify({ classID = 0, subClassID = 4 }), "scroll")
eq("繃帶", R.Classify({ classID = 0, subClassID = 7 }), "bandage")
eq("食物", R.Classify({ classID = 0, subClassID = 5, drink = false }), "food")
eq("飲料", R.Classify({ classID = 0, subClassID = 5, drink = true }), "drink")
eq("其他：有使用效果", R.Classify({ classID = 0, subClassID = 8, hasUse = true }), "c8")
eq("其他：沒有使用效果不收", R.Classify({ classID = 0, subClassID = 8, hasUse = false }), nil)
eq("不在名單的子分類", R.Classify({ classID = 0, subClassID = 42, hasUse = true }), nil)
check("壞資料不炸", R.Classify(nil) == nil and R.Classify("x") == nil)

-- 等級
check("需求等級剛好", R.Fits({ reqLevel = 80 }, 80))
check("需求等級太高", not R.Fits({ reqLevel = 81 }, 80))
check("沒有等級資料當可用", R.Fits({}, 10))

-- 排序：物品等級 → 需求等級 → 編號
local list = {
    { id = 1, ilvl = 10, reqLevel = 5 }, { id = 2, ilvl = 20, reqLevel = 1 },
    { id = 3, ilvl = 20, reqLevel = 9 }, { id = 4, ilvl = 20, reqLevel = 9 },
}
table.sort(list, R.Less)
local order = {}
for i, it in ipairs(list) do order[i] = it.id end
eq("排序", table.concat(order, ","), "4,3,2,1")

-- 輪流分配：每輪每種各一張，再照勾選順序排在一起
local function items(prefix, n)
    local t = {}
    for i = 1, n do t[i] = { id = prefix + i, kind = "item" } end
    return t
end
local dealt = R.Deal({ "food", "drink", "potion" }, { food = items(100, 10), drink = items(200, 2), potion = items(300, 10) }, 12)
local got = {}
for i, it in ipairs(dealt) do got[i] = it.id end
eq("分配：飲料只有兩張，其餘兩種平分剩下的", table.concat(got, ","),
    "101,102,103,104,105,201,202,301,302,303,304,305")
eq("分配最多 12", #dealt, 12)
dealt = R.Deal({ "food", "drink" }, { food = items(100, 1) }, 12)
eq("沒有的成分跳過", #dealt, 1)
dealt = R.Deal({ "potion", "c8" }, { potion = { { id = 5, kind = "item" } }, c8 = { { id = 5, kind = "item" }, { id = 6, kind = "item" } } }, 12)
eq("兩種成分都收到同一樣：只留一次", #dealt, 2)
dealt = R.Deal({ "portal", "food" }, { portal = { { id = 7, kind = "spell" } }, food = { { id = 7, kind = "item" } } }, 12)
eq("法術與物品同編號不算重複", #dealt, 2)

-- 預設名稱
eq("一種", R.DefaultName({ "Food" }), "Food")
eq("兩種放得下", R.DefaultName({ "Food", "Drink" }), "Food/Drink")
eq("兩種太長", R.DefaultName({ "Flasks & Phials", "Potions" }), "Flasks & Phia +1")
eq("三種", R.DefaultName({ "食物", "飲料", "藥水" }), "食物 +2")
eq("中文兩種", R.DefaultName({ "食物", "飲料" }), "食物/飲料")
eq("上限 16 字（中文算一字）", R.Utf8Len(R.DefaultName({ "一二三四五六七八九十一二三四五六七八" })), 16)
local cut = R.DefaultName({ "一二三四五六七八九十一二三四五六七八", "乙" })
eq("切的時候不切壞 UTF-8", R.Utf8Len(cut), 16)
check("截斷後仍是合法 UTF-8", cut:find("[\192-\255]$") == nil and cut:sub(-3) == " +1")
eq("Utf8Sub 中英混合", R.Utf8Sub("ab中文cd", 3), "ab中")
eq("Utf8Sub 不夠長原樣", R.Utf8Sub("ab", 5), "ab")
eq("空清單", R.DefaultName({}), "")

-- 成分集合
eq("集合身分與順序無關", R.MixKey({ "drink", "food" }), R.MixKey({ "food", "drink" }))
check("代號判斷", R.IsMix("mix3") and not R.IsMix("food") and R.IsBuiltin("teleport") and R.IsMage("portal") and R.IsPart("c10"))

-- 巨集識別行
eq("內文", R.Body("food"), "#mfly:food")
eq("認回", R.Parse("#mfly:food"), "food")
eq("後面有空白", R.Parse("#mfly:mix3  "), "mix3")
eq("玩家在後面加了幾行也認得", R.Parse("#mfly:potion\n/say hi"), "potion")
eq("不是第一行不算", R.Parse("/say hi\n#mfly:potion"), nil)
eq("別的內文", R.Parse("#showtooltip\n/cast X"), nil)
eq("nil", R.Parse(nil), nil)

-- 巨集名稱
eq("沒人用", R.MacroName("Food", {}), "Food")
eq("被佔用接 2", R.MacroName("Food", { Food = true }), "Food 2")
eq("再接 3", R.MacroName("Food", { Food = true, ["Food 2"] = true }), "Food 3")
eq("長名字截了再接", R.Utf8Len(R.MacroName("一二三四五六七八九十一二三四五六", { ["一二三四五六七八九十一二三四五六"] = true })), 16)

-- 巨集改了內文（地雷 2）
local before = R.Bodies({ { name = "A", body = "x" }, { name = "B", body = "1" }, { name = "B", body = "2" }, { name = " ", body = "s" } })
local after = R.Bodies({ { name = "A", body = "y" }, { name = "B", body = "1" }, { name = "B", body = "3" }, { name = " ", body = "s" } })
local edits = R.MacroEdits(before, after)
eq("兩支改了內文", #edits, 2)
check("A：x → y", edits[1].name == "A" and edits[1].old == "x" and edits[1].new == "y")
check("同名的 B 只有一支改了：認得出來", edits[2].name == "B" and edits[2].old == "2" and edits[2].new == "3")
edits = R.MacroEdits(R.Bodies({ { name = "C", body = "1" }, { name = "C", body = "2" } }),
    R.Bodies({ { name = "C", body = "3" }, { name = "C", body = "4" } }))
eq("同名的兩支一起改：分不出來就不動", #edits, 0)
edits = R.MacroEdits(R.Bodies({ { name = "D", body = "1" } }), R.Bodies({}))
eq("刪掉不是改內文", #edits, 0)

-- 法師兩組：自己陣營那組（known）在前、只列學會的、去重
local spells = R.SpellOrder({
    { known = false, slots = { { spellID = 1, known = false }, { spellID = 2, known = true } } },
    { known = true, slots = { { spellID = 3, known = true }, { spellID = 2, known = true }, { spellID = 4, known = false } } },
})
eq("法師順序", table.concat(spells, ","), "3,2")

------------------------------------------------------------
-- 二、遊戲端（受限環境 harness）
------------------------------------------------------------
local G = dofile(here .. "/game.lua")
local g = G.New()
local env = g.env
-- 背包：bag 0 有三樣
local bag = { 1001, 1002, 1003 }
local ITEMS = {
    [1001] = { class = 0, sub = 5, ilvl = 10, req = 1, spell = 430 },      -- 飲料（使用法術＝喝水）
    [1002] = { class = 0, sub = 5, ilvl = 20, req = 1, spell = 433 },      -- 食物
    [1003] = { class = 0, sub = 1, ilvl = 30, req = 99, spell = 500 },     -- 藥水（等級太高）
    [1004] = { class = 0, sub = 1, ilvl = 31, req = 1, spell = 501 },      -- 藥水
}
local pending = {}       -- 資料還沒到的物品
env.C_Container = {
    -- 行囊永遠有格子（遊戲：至少 16 格）；0 格只在登入當下背包還沒載入時出現（1.3.0 對照 G-2，Review4_test）
    GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerItemID = function(b, s) return b == 0 and bag[s] or nil end,
}
env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
env.C_Item.GetItemInfoInstant = function(id) local it = ITEMS[id]; if it then return id, "", "", "", 0, it.class, it.sub end end
env.C_Item.GetItemInfo = function(id)
    local it = ITEMS[id]
    if not it or pending[id] then return nil end
    return "item" .. id, "link", 1, it.ilvl, it.req
end
env.C_Item.GetItemSpell = function(id) local it = ITEMS[id]; if it then return "spell" .. it.spell, it.spell end end
env.C_Item.GetItemCount = function(id) for _, b in ipairs(bag) do if b == id then return 1 end end return 0 end
env.C_Spell.GetSpellName = function(id) return "spell" .. id end
env.UnitLevel = function() return 80 end
env.MAX_CHARACTER_MACROS = 30
local maxAcc = 120
env.GetNumMacros = function() return #g.macros, 0 end
env.CreateMacro = function(name, icon, body)
    if #g.macros >= maxAcc then error("full") end
    g.macros[#g.macros + 1] = { name, icon, body }
    return #g.macros
end
env.EditMacro = function(i, name, icon, body)
    local m = g.macros[i]
    if name then m[1] = name end
    if icon then m[2] = icon end
    if body then m[3] = body end
end
env.DeleteMacro = function(i) table.remove(g.macros, i) end
env.PickupMacro = function(i) g.cursor = { "macro", i } end

g.macros[1] = { "Mine", 1, "/cast X" }
local ns = g.Boot()
local Auto, p = ns.Auto, ns.profile
eq("啟動沒有錯誤", #ns.errors, 0, ns.errors[1])
check("沒有自動 flyout 時不聽背包事件", not (function()
    for _, f in ipairs(g.anon) do if f.events and f.events.BAG_UPDATE_DELAYED and f.scripts.OnEvent and f.scripts.OnEvent ~= nil and f.events.SPELLS_CHANGED == nil and f.events.PLAYER_LEVEL_UP then return true end end
end)())

-- 拿到游標：建巨集＋記錄
check("拿起飲料", Auto.Pickup("drink"))
g.RunTimers()
eq("建了一支巨集", #g.macros, 2)
eq("巨集名稱＝種類名", g.macros[2][1], "飲料")
eq("巨集內文是識別行", g.macros[2][3], "#mfly:drink")
eq("巨集拿到游標上", g.cursor and g.cursor[1], "macro")
eq("記錄建好", #p.flyouts, 1)
local fly = p.flyouts[1]
eq("記錄的代號", fly.auto, "drink")
check("main 是那支巨集", fly.main.kind == "macro" and fly.main.id == "飲料" and fly.main.text == "#mfly:drink")
eq("內容：只有飲料", #fly.entries, 1)
eq("飲料是 1001", fly.entries[1].id, 1001)
local listening = false
for _, f in ipairs(g.anon) do if f.events and f.events.BAG_UPDATE_DELAYED and f.events.PLAYER_LEVEL_UP then listening = true end end
check("有自動 flyout 才聽背包與升級", listening)

-- 第二次拿：不重建巨集
Auto.Pickup("drink")
g.RunTimers()
eq("同一種不重建巨集", #g.macros, 2)
eq("同一種不重建記錄", #p.flyouts, 1)

-- 藥水：等級太高的排除、物品等級高的在前
bag[#bag + 1] = 1004
Auto.Pickup("potion")
g.RunTimers()
local pot = p.flyouts[2]
eq("藥水只有能用的那一個", #pot.entries, 1)
eq("藥水是 1004", pot.entries[1].id, 1004)

-- 背包變了：重整
bag = { 1002, 1003 }
Auto.Refresh("test")
g.RunTimers()
eq("飲料吃完：清單空了", #fly.entries, 0)
eq("藥水也沒了", #pot.entries, 0)

-- 戰鬥中變了：記待辦，脫戰才改
bag = { 1001, 1002 }
g.SetCombat(true)
Auto.Refresh("combat")
eq("戰鬥中不改選單", #fly.entries, 0)
local pend = table.concat(ns.Root.Pending(), ",")
check("記成待辦", pend:find("auto", 1, true) ~= nil, pend)
g.SetCombat(false)
g.Fire("PLAYER_REGEN_ENABLED")
g.RunTimers()
eq("脫戰補上", #fly.entries, 1)

-- 資料還沒到：欠帳、到了再重整
ITEMS[1005] = { class = 0, sub = 5, ilvl = 50, req = 1, spell = 430 }
pending[1005] = true
bag[#bag + 1] = 1005
Auto.Refresh("debt")
g.RunTimers()
eq("資料沒到先不列", #fly.entries, 1)
local debtListen = false
for _, f in ipairs(g.anon) do if f.events and f.events.GET_ITEM_INFO_RECEIVED then debtListen = true end end
check("有欠帳才聽物品資料事件", debtListen)
pending[1005] = nil
g.Fire("GET_ITEM_INFO_RECEIVED", 1005)
g.RunTimers()
eq("資料到了：列進來", #fly.entries, 2)
eq("物品等級高的在前", fly.entries[1].id, 1005)

-- 巨集被改名：記錄跟著走
g.macros[2][1] = "My drinks"
g.Fire("UPDATE_MACROS")
g.RunTimers()
eq("main 跟著巨集改名", fly.main.id, "My drinks")

-- 一般巨集改內文（地雷 2）：手動 flyout 裡的那支跟著換
p.flyouts[#p.flyouts + 1] = { main = { kind = "spell", id = 100 }, entries = {
    { kind = "spell", id = 100 }, { kind = "macro", id = "Mine", text = "/cast X" } } }
g.macros[1][3] = "/cast Y"
g.Fire("UPDATE_MACROS")
g.RunTimers()
eq("巨集內文跟著換", p.flyouts[#p.flyouts].entries[2].text, "/cast Y")

-- 巨集欄滿了
env.MAX_ACCOUNT_MACROS, env.MAX_CHARACTER_MACROS = #g.macros, 0
local warned = 0
local warn = ns.Warn
ns.Warn = function() warned = warned + 1 end
local before = #g.macros
check("滿了：拿不到", not Auto.Pickup("food"))
eq("滿了：沒建", #g.macros, before)
check("滿了：有說", warned > 0)
ns.Warn = warn
env.MAX_ACCOUNT_MACROS, env.MAX_CHARACTER_MACROS = 120, 30

-- 自訂組合
local code = Auto.CreateMix({ "food", "drink" })
eq("組合代號", code, "mix1")
local again, why = Auto.CreateMix({ "drink", "food" })
check("勾一樣的不重建", again == "mix1" and why == "exists")
eq("預設名稱", Auto.Name("mix1"), "食物/飲料")
check("壞成分不收", select(2, Auto.CreateMix({ "nope" })) == "empty")
for i = 2, 7 do Auto.CreateMix({ "c" .. ({ 0, 6, 8, 9, 10, 11 })[i - 1] }) end
eq("最多 7 個", #ns.db.mixes.list, 7)
check("第 8 個被拒", select(2, Auto.CreateMix({ "potion", "food" })) == "max")
check("拿起組合", Auto.Pickup("mix1"))
g.RunTimers()
local mixFly
for _, f in ipairs(p.flyouts) do if f.auto == "mix1" then mixFly = f end end
check("組合的記錄", mixFly ~= nil)
eq("組合內容：食物＋飲料", mixFly and #mixFly.entries, 3)
check("改名換圖：巨集一起改", Auto.SetLook("mix1", "Snacks", "INV_X"))
local idx = Auto.MacroOf("mix1")
eq("巨集改名", g.macros[idx][1], "Snacks")
eq("巨集換圖", g.macros[idx][2], "INV_X")
g.RunTimers()
eq("記錄的 main 跟著巨集", mixFly.main.id, "Snacks")
check("刪除組合", Auto.DeleteMix("mix1"))
g.RunTimers()
eq("巨集一起刪", Auto.MacroOf("mix1"), nil)
local still = false
for _, f in ipairs(p.flyouts) do if f.auto == "mix1" then still = true end end
check("記錄一起刪", not still)

-- 指令代號
eq("英文代號", Auto.FromSlash("food"), "food")
eq("複數也行", Auto.FromSlash("potions"), "potion")
eq("語系名", Auto.FromSlash("飲料"), "drink")
eq("不認得", Auto.FromSlash("xyz"), nil)
check("法師種類只給法師", Auto.Available("portal") == (ns.playerClass == "MAGE") and Auto.Available("food"))

-- 空了：宿主疊灰圖
bag = {}
Auto.Refresh("empty")
g.RunTimers()
local f1
for f = 1, ns.Layout.rt.nfly do if ns.Layout.rt.fly[f] == fly then f1 = f end end
check("空了：灰圖", f1 and ns.HostOverlay.Parts[f1] and ns.HostOverlay.Parts[f1].empty ~= nil)
eq("最後沒有錯誤", #ns.errors, 0, ns.errors[1])

T.done()
