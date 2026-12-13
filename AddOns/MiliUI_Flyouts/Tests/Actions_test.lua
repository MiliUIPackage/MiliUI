-- Core/Actions.lua 與 Core/Bars.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Actions_test.lua
-- 遊戲 API 全是假的：這裡測的是「讀到什麼就產出什麼」「秘密值當讀不到」「屬性怎麼組」，
-- 不是 API 本身的行為（那要實機，見 DESIGN.md §11）。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Actions_test")
local check, eq = T.check, T.eq
local SECRET = Env.SECRET

local env = Env.WoW()
env._G = env     -- Secret.lua 讀的是 _G.issecretvalue：指回這個環境，秘密值才判得出來
local cursor, actions = nil, {}
local macros = {
    [1] = { "Heal", 1, "/cast Flash Heal" },
    [2] = { "Heal", 2, "/cast Renew" },
    [3] = { " ", 3, "/cast [@focus] Polymorph" },
    [121] = { "Solo", 4, "/use Hearthstone" },
}
env.GetCursorInfo = function() if cursor then return table.unpack(cursor) end end
env.GetActionInfo = function(slot) local a = actions[slot]; if a then return table.unpack(a) end end
env.GetMacroInfo = function(i) local m = macros[i]; if m then return m[1], m[2], m[3] end end
env.GetNumMacros = function() return 3, 1 end
env.MAX_ACCOUNT_MACROS = 120
env.GetMacroSpell = function(i) if i == 3 then return 118 end end
env.GetMacroItem = function(i) if i == 121 then return "Hearthstone", "|cffffffff|Hitem:6948::::|h[Hearthstone]|h|r" end end
env.PlayerHasToy = function(id) return id == 54452 end
env.C_Spell = {
    GetSpellName = function(id) return ({ [118] = "Polymorph", [133] = "Fireball" })[id] end,
    GetSpellTexture = function(id) if id == 7 then return SECRET end return 1000 + id end,
    GetSpellSubtext = function(id) return ({ [133] = "Rank 3" })[id] end,
}
env.C_Item = { GetItemIconByID = function() return nil end }
env.C_MountJournal = {
    GetMountInfoByID = function(id) if id == 50 then return "Swift Horse", 23229, 132261 end end,
    GetNumDisplayedMounts = function() return 3 end,
    GetDisplayedMountID = function(i) return ({ 10, 50, 60 })[i] end,
    Pickup = function(i) cursor = { "mount", ({ 10, 50, 60 })[i] } end,
}
env.C_TransmogOutfitInfo = {
    GetOutfitInfo = function(id) if id == 4 then return { name = "Casual", icon = 99, playerFacingOutfitIndex = 2, isDisabled = false } end end,
}
env.C_EquipmentSet = {
    GetEquipmentSetInfo = function(id) if id == 3 then return "Tank", 55 end end,
    GetEquipmentSetID = function(name) if name == "Tank" then return 3 end end,
}
env.C_ActionBar = { IsEquippedGearOutfitAction = function(slot) return slot == 99 end }

local ns = Env.Load(env, {
    "Libs/MiliUIWidgets/Secret.lua", "Core/Media.lua", "Core/Model.lua", "Core/Keys.lua", "Core/Actions.lua", "Core/Bars.lua",
}, { L = Env.PlainL() })
local A, B = ns.Actions, ns.Bars

------------------------------------------------------------
-- 游標 → entry
------------------------------------------------------------
local function from(c) cursor = c; return A.FromCursor() end
local e, why = from(nil)
check("游標空", e == nil and why == "empty")
e = from({ "spell", 12, "spell", 133, 133 })
check("法術取第四個值", e and e.kind == "spell" and e.id == 133)
e, why = from({ "spell", 3, "pet", 4 })
eq("寵物技能不收（自己的拒收句，審查 1-17）", why, "pet")
e, why = from({ "spell", 12, "spell", SECRET })
eq("秘密的法術編號", why, "secret")
e = from({ "item", 6948, "link" })
check("物品", e and e.kind == "item" and e.id == 6948)
e = from({ "macro", 2 })
check("巨集帶名稱與內文", e and e.id == "Heal" and e.text == "/cast Renew")
e = from({ "mount", 50, 7 })
check("坐騎", e and e.kind == "mount" and e.id == 50)
e = from({ "battlepet", "BattlePet-0-1" })
check("寵物", e and e.id == "BattlePet-0-1")
e = from({ "equipmentset", "Tank" })
check("套裝名稱", e and e.id == "Tank")
e = from({ "equipmentset", 3 })
check("套裝編號轉名稱", e and e.id == "Tank")
e = from({ "outfit", 4 })
check("外觀", e and e.kind == "outfit" and e.id == 4)
e, why = from({ "money", 100 })
eq("錢不收", why, "unsupported")
e, why = from({ "petaction", 1 })
eq("寵物動作不收", why, "unsupported")
eq("CursorKind", (function() cursor = { "item", 1 }; return A.CursorKind() end)(), "item")

------------------------------------------------------------
-- 動作格 → entry
------------------------------------------------------------
actions = {
    [1] = { "spell", 133, "spell" },
    [2] = { "summonmount", 50 },
    [3] = { "summonpet", "BattlePet-0-2" },
    [4] = { "macro", 121 },
    [5] = { "flyout", 1 },
    [6] = { "spell", 1, "assistedcombat" },
    [7] = { "equipmentset", "Tank" },
    [8] = { "item", SECRET },
    [9] = { "macro", 118, "spell" },     -- 子類型 spell：id 是巨集目前施放的法術，不是巨集編號
    [10] = { "macro", 999, "spell" },    -- 同名多支：用施放的法術分；分不出來取第一支
}
env.C_ActionBar = env.C_ActionBar or {}
env.C_ActionBar.GetActionText = function(slot) return ({ [9] = " ", [10] = "Heal" })[slot] end
e = A.FromAction(1); check("動作格法術", e and e.id == 133)
e = A.FromAction(2); check("動作格坐騎", e and e.kind == "mount" and e.id == 50)
e = A.FromAction(3); check("動作格寵物", e and e.kind == "battlepet")
e = A.FromAction(4); check("動作格角色巨集", e and e.id == "Solo" and e.text == "/use Hearthstone")
eq("內建 flyout 不收", select(2, A.FromAction(5)), "unsupported")
eq("輔助戰鬥按鈕不收", select(2, A.FromAction(6)), "unsupported")
e = A.FromAction(7); check("動作格套裝", e and e.id == "Tank")
eq("秘密的物品編號", select(2, A.FromAction(8)), "secret")
eq("空格", select(2, A.FromAction(42)), "empty")
e = A.FromAction(99); check("穿著的裝備外觀＝outfit 0", e and e.kind == "outfit" and e.id == 0)
e = A.FromAction(9); check("帶法術子類型的巨集：用格子名稱找回巨集", e and e.id == " " and e.text == "/cast [@focus] Polymorph")
e = A.FromAction(10); check("同名多支分不出來取第一支", e and e.id == "Heal" and e.text == "/cast Flash Heal")

------------------------------------------------------------
-- 巨集查找、名稱、圖示
------------------------------------------------------------
local idx, unique = A.MacroIndex({ kind = "macro", id = "Heal", text = "/cast Renew" })
check("同名巨集靠內文找到第 2 支", idx == 2 and unique == false)
idx, unique = A.MacroIndex({ kind = "macro", id = "Solo", text = "/use Hearthstone" })
check("角色巨集在 121 起", idx == 121 and unique == true)
eq("找不到", A.MacroIndex({ kind = "macro", id = "Heal", text = "x" }), nil)
eq("空白名稱巨集用施放的法術當名字", A.Name({ kind = "macro", id = " ", text = "/cast [@focus] Polymorph" }), "Polymorph")
eq("巨集代表的物品", A.ItemOf({ kind = "macro", id = "Solo", text = "/use Hearthstone" }), 6948)
eq("巨集代表的法術", A.SpellOf({ kind = "macro", id = " ", text = "/cast [@focus] Polymorph" }), 118)
eq("坐騎的召喚法術", A.SpellOf({ kind = "mount", id = 50 }), 23229)
eq("坐騎名", A.Name({ kind = "mount", id = 50 }), "Swift Horse")
eq("法術圖示", A.Icon({ kind = "spell", id = 133 }), 1133)
check("秘密圖示原樣交出", rawequal(A.Icon({ kind = "spell", id = 7 }), SECRET))
eq("拿不到圖示給後備", A.Icon({ kind = "item", id = 1 }), ns.Media.KIND_ICON.item)
eq("外觀圖示", A.Icon({ kind = "outfit", id = 4 }), 99)
eq("套裝圖示", A.Icon({ kind = "equipmentset", id = "Tank" }), 55)
local g, r = A.Rank({ kind = "spell", id = 133 })
check("等級從副標取數字", g == "Fireball" and r == 3)
g, r = A.Rank({ kind = "spell", id = 118 })
check("沒副標退回法術編號", g == "Polymorph" and r == 118)
check("玩具判斷", A.IsToy({ kind = "item", id = 54452 }) and not A.IsToy({ kind = "item", id = 1 }))
eq("玩具算有", A.Have({ kind = "item", id = 54452 }), true)
eq("非物品算有", A.Have({ kind = "spell", id = 1 }), true)

------------------------------------------------------------
-- secure 屬性
------------------------------------------------------------
local function attrs(x)
    local t = A.Attributes(x)
    if not t then return "nil" end
    local out = {}
    for _, k in ipairs(A.ATTRS) do if t[k] ~= nil then out[#out + 1] = k .. "=" .. tostring(t[k]) end end
    return table.concat(out, " ")
end
eq("法術", attrs({ kind = "spell", id = 133 }), "type=spell spell=133")
eq("物品", attrs({ kind = "item", id = 6948 }), "type=item item=item:6948")
eq("玩具", attrs({ kind = "item", id = 54452 }), "type=toy toy=54452")
eq("同名巨集用編號", attrs({ kind = "macro", id = "Heal", text = "/cast Renew" }), "type=macro macro=2")
eq("唯一巨集用名稱", attrs({ kind = "macro", id = "Solo", text = "/use Hearthstone" }), "type=macro macro=Solo")
eq("巨集不見了", attrs({ kind = "macro", id = "Gone", text = "" }), "nil")
-- 這個環境沒有 C_MountJournal.SummonByID：走退路（主要做法與隨機最愛在 Review5_test H-3）
eq("坐騎退路：施放召喚法術（拿不到名稱用編號）", attrs({ kind = "mount", id = 50 }), "type=spell spell=23229")
eq("隨機最愛坐騎：沒有日誌 API 就不給屬性（不走 /run）", attrs({ kind = "mount", id = A.RANDOM_MOUNT }), "nil")
eq("寵物", attrs({ kind = "battlepet", id = "BattlePet-0-1" }), "type=macro macrotext=/summonpet BattlePet-0-1")
eq("套裝", attrs({ kind = "equipmentset", id = "Tank" }), "type=equipmentset equipmentset=Tank")
eq("清除外觀", attrs({ kind = "outfit", id = 0 }), "type=outfit action=clear")
eq("外觀用玩家看到的序號", attrs({ kind = "outfit", id = 4 }), "type=outfit action=change outfit-index=2")
eq("外觀不存在", attrs({ kind = "outfit", id = 5 }), "nil")

------------------------------------------------------------
-- 拿起、接受的種類、拒收句子
------------------------------------------------------------
cursor = nil
check("坐騎靠顯示索引拿起", A.Pickup({ kind = "mount", id = 60 }) and cursor and cursor[2] == 60)
check("沒有的種類拿不起", not A.Pickup({ kind = "outfit", id = 0 }))
check("戰鬥中只收法術物品巨集", A.Accepts("macro", true) and not A.Accepts("mount", true))
check("脫戰全收", A.Accepts("outfit", false) and not A.Accepts("flyout", false))
for _, reason in ipairs({ "combat", "full", "dupe", "auto", "secret", "unsupported", "pet", "autohost" }) do
    check("RejectText " .. reason, type(A.RejectText(reason)) == "string")
end

------------------------------------------------------------
-- Bars 的純函式
------------------------------------------------------------
local bar, i = B.Info("MultiBarRightButton7")
check("Info 右邊那條是 MULTIACTIONBAR3", bar and bar.command == "MULTIACTIONBAR3BUTTON" and i == 7)
check("Info 名單外", B.Info("FooButton1") == nil and B.Info("ActionButton13") == nil and B.Info("ActionButton") == nil)
check("Info 前綴相近的不混淆", select(2, B.Info("MultiBar5Button12")) == 12 and (B.Info("MultiBar5Button12")).command == "MULTIACTIONBAR5BUTTON")
check("IsPaged 只有主列", B.IsPaged("ActionButton3") and not B.IsPaged("MultiBar7Button3"))
eq("AbsoluteSlot", B.AbsoluteSlot(3, 5), 29)
local pg, ix = B.SplitSlot(29)
check("SplitSlot", pg == 3 and ix == 5)
pg, ix = B.SplitSlot(12)
check("SplitSlot 邊界", pg == 1 and ix == 12)
eq("PageFor 一般", B.PageFor({ page = 2 }), 2)
eq("PageFor 載具優先", B.PageFor({ vehicle = 12, override = 14, page = 1 }), 12)
eq("PageFor 覆蓋列", B.PageFor({ override = 14, temp = 13, page = 1 }), 14)
eq("PageFor 暫時變形", B.PageFor({ temp = 13, bonus = 7, page = 1 }), 13)
eq("PageFor 額外列只在第 1 頁", B.PageFor({ bonus = 7, page = 1 }), 7)
eq("PageFor 額外列不在第 2 頁", B.PageFor({ bonus = 7, page = 2 }), 2)
eq("Classify 橫", B.Classify({ { dx = 40, dy = 0, shown = true } }), false)
eq("Classify 直", B.Classify({ { dx = 0, dy = -40, shown = true } }), true)
eq("Classify 優先看得到的鄰居", B.Classify({ { dx = 40, dy = 0, shown = false }, { dx = 0, dy = 80, shown = true } }), true)
eq("Classify 全藏著用第一個", B.Classify({ { dx = 0, dy = 40, shown = false } }), true)
eq("Classify 沒鄰居", B.Classify({}), nil)
env.GetBindingKey = function(cmd)
    if cmd == "MULTIACTIONBAR1BUTTON3" then return "shift-3", "F" end
    if cmd == "CLICK MultiBarBottomLeftButton3:LeftButton" then return "F", "BUTTON4" end
end
local keys = B.HostKeys("MultiBarBottomLeftButton3")
eq("HostKeys 正規化去重", table.concat(keys, " "), "SHIFT-3 F BUTTON4")

------------------------------------------------------------
-- 可用性：沒學的技能、可以裝備的物品（1.8.2 對照）
------------------------------------------------------------
do
    local spell = function(id) return { kind = "spell", id = id } end
    local item = function(id) return { kind = "item", id = id } end
    env.C_Spell.IsSpellUsable = function() return true, false end
    eq("沒有任何「有沒有學」的 API：照 IsSpellUsable", (A.Usable(spell(133))), true)
    check("沒有 API 不算沒學", A.Unlearned(133) == false)

    local player, book, names = { [133] = true }, { [133] = true }, { Fireball = 133 }
    env.IsPlayerSpell = function(id) return player[id] == true end
    env.C_SpellBook = {
        IsSpellKnown = function(id) return book[id] == true end,
        IsSpellInSpellBook = function(id) return book[id] == true end,
    }
    env.C_Spell.GetSpellIDForSpellIdentifier = function(name) return names[name] end
    eq("學了的技能照常", (A.Usable(spell(133))), true)
    -- 118：三支都說沒有、名稱也查不到編號
    eq("沒學的技能不可用（IsSpellUsable 說可用也一樣）", (A.Usable(spell(118))), false)
    check("Unlearned", A.Unlearned(118) == true)
    book[118] = true
    eq("只有法術書說有＝學了", (A.Usable(spell(118))), true)
    book[118] = nil
    names.Polymorph = 28272
    eq("名稱查得到別的編號（被取代、會變身）＝學了", (A.Usable(spell(118))), true)
    names.Polymorph = nil
    env.C_Spell.GetOverrideSpell = function(id) if id == 118 then return 28272 end return id end
    player[28272] = true
    eq("目前的覆蓋有學＝學了", (A.Usable(spell(118))), true)
    player[28272] = nil
    eq("覆蓋也沒學＝沒學", (A.Usable(spell(118))), false)
    env.C_Spell.GetOverrideSpell = nil
    env.IsPlayerSpell = function() return SECRET end
    env.C_SpellBook.IsSpellKnown = function() return SECRET end
    env.C_SpellBook.IsSpellInSpellBook = function() return SECRET end
    eq("全部讀不到（秘密值）＝不判斷", (A.Usable(spell(118))), true)
    env.IsPlayerSpell = function(id) return player[id] == true end
    local realName = env.C_Spell.GetSpellName
    env.C_Spell.GetSpellName = function() return SECRET end
    eq("名稱是秘密值＝不判斷", (A.Usable(spell(118))), true)
    env.C_Spell.GetSpellName = realName
    eq("巨集不看有沒有學", (A.Usable({ kind = "macro", id = " ", text = "/cast [@focus] Polymorph" })), true)

    local usable, equip = { [6948] = true }, { [19019] = true }
    env.C_Item.IsUsableItem = function(id) return usable[id] == true, false end
    eq("有使用效果的物品", (A.Usable(item(6948))), true)
    eq("不能用也不能裝備的物品", (A.Usable(item(2589))), false)
    eq("沒有 IsEquippableItem：照 IsUsableItem", (A.Usable(item(19019))), false)
    env.C_Item.IsEquippableItem = function(id) return equip[id] == true end
    eq("只能裝備的物品算可用", (A.Usable(item(19019))), true)
    eq("不能裝備的照舊不可用", (A.Usable(item(2589))), false)
    env.C_Item.IsEquippableItem = function() return SECRET end
    eq("能不能裝備讀不到：照 IsUsableItem", (A.Usable(item(19019))), false)
    env.C_Item.IsEquippableItem = nil
    env.IsEquippableItem = function(id) return equip[id] == true end
    eq("舊的全域 IsEquippableItem 也認", (A.Usable(item(19019))), true)
    env.C_Item.IsUsableItem = function() return SECRET, SECRET end
    eq("可用性是秘密值：不改", (A.Usable(item(19019))), nil)
end

T.done()
