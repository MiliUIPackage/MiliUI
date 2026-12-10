-- Core/Profiles.lua（與 Core/DB.lua 的正規化）的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Profiles_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Profiles_test")
local check, eq = T.check, T.eq

local FILES = {
    "Libs/MiliUIWidgets/Secret.lua", "Libs/MiliUIDB.lua",
    "Core/Model.lua", "Core/Keys.lua", "Core/Shape.lua", "Core/AutoRules.lua", "Core/Store.lua",
    "Core/DB.lua", "Core/Profiles.lua",
}

local function NewNS()
    local ns = { L = Env.PlainL(), printed = {}, fired = {} }
    ns.Print = function(...) ns.printed[#ns.printed + 1] = table.concat({ ... }, " ") end
    ns.Fire = function(ev, ...) ns.fired[#ns.fired + 1] = ev .. ":" .. tostring((...)) end
    ns.DB_VERSION = 1
    ns.playerClass = "MAGE"
    return ns
end

local env = Env.WoW()
local ns = Env.Load(env, FILES, NewNS())
local P = ns.Profiles

------------------------------------------------------------
-- 核心：用可注入的 env 綁定（目前角色、職業、是否戰鬥中）
------------------------------------------------------------
local fake = { key = "G-1", name = "Mili - Shadowmoon", class = "法師", combat = false, changes = {} }
local function Bind(sv)
    return P.Bind(sv, {
        charKey = function() return fake.key end,
        charName = function() return fake.name end,
        className = function() return fake.class end,
        inCombat = function() return fake.combat end,
        newProfile = function() return { flyouts = {}, size = 1 } end,
        onChange = function(r) fake.changes[#fake.changes + 1] = r end,
    })
end

local sv = {}
local mgr = Bind(sv)
eq("新角色預設用自己的", mgr:ActiveName(), "Mili - Shadowmoon")
check("自己的被建出來", type(sv.profiles["Mili - Shadowmoon"]) == "table")
eq("角色記錄名字", sv.chars["G-1"].name, "Mili - Shadowmoon")
local own, class, def = mgr:Fixed()
check("Fixed 三個", own == "Mili - Shadowmoon" and class == "法師" and def == "Default")
check("IsFixed", mgr:IsFixed("法師") and mgr:IsFixed("Default") and not mgr:IsFixed("PvP"))

-- 固定名稱第一次被選到才建，內容是當時設定檔的複本
mgr:Active().size = 1.5
check("Use 職業", mgr:Use("法師"))
eq("切到職業", mgr:ActiveName(), "法師")
eq("複本帶著原本的值", sv.profiles["法師"].size, 1.5)
check("複本是新表", sv.profiles["法師"] ~= sv.profiles["Mili - Shadowmoon"])
eq("onChange 被叫", fake.changes[#fake.changes], "use")
check("Use 同一個沒事", mgr:Use("法師"))
local ok, err = mgr:Use("不存在")
check("Use 不存在的自訂", not ok and err == "missing")
ok, err = mgr:Use(nil)
eq("Use nil", err, "invalid")

-- 戰鬥中一律拒絕
fake.combat = true
for _, call in ipairs({
    function() return mgr:Use("Default") end,
    function() return mgr:Create("X") end,
    function() return mgr:Copy("X") end,
    function() return mgr:CopyFrom("Default") end,
    function() return mgr:Rename("X") end,
    function() return mgr:Delete("法師") end,
    function() return mgr:Reset() end,
}) do
    local o, e = call()
    check("戰鬥中拒絕", not o and e == "combat", e)
end
fake.combat = false

-- 建立 / 名稱檢查
check("Create", mgr:Create("PvP"))
eq("Create 切過去", mgr:ActiveName(), "PvP")
eq("Create 是空的新檔", sv.profiles["PvP"].size, 1)
ok, err = mgr:Create("pvp")
eq("不分大小寫重複", err, "exists")
ok, err = mgr:Create("default")
eq("撞固定名稱（不分大小寫）", err, "exists")
ok, err = mgr:Create("   ")
eq("空白名稱", err, "invalid")
ok, err = mgr:Create("a|cffff0000b")
eq("含跳脫字元", err, "invalid")
ok, err = mgr:Create(string.rep("字", 33))
eq("超過 32 字（UTF-8 字數）", err, "long")
check("剛好 32 個中文字可以", mgr:Create(string.rep("字", 32)))
eq("UTF-8 字數", P.Utf8Len("米利UI"), 4)
check("名稱前後空白去掉", mgr:Create("  團本  ") and mgr:ActiveName() == "團本")

-- 複製
mgr:Active().size = 0.75
check("Copy", mgr:Copy("團本2"))
eq("Copy 內容", sv.profiles["團本2"].size, 0.75)
check("Copy 是深拷貝", sv.profiles["團本2"] ~= sv.profiles["團本"])
-- CopyFrom：就地覆蓋（參考不變）
local ref = mgr:Active()
check("CopyFrom", mgr:CopyFrom("法師"))
check("CopyFrom 參考不變", mgr:Active() == ref)
eq("CopyFrom 值", ref.size, 1.5)
ok, err = mgr:CopyFrom("團本")
check("CopyFrom 別份", ok)
ok, err = mgr:CopyFrom(mgr:ActiveName())
eq("CopyFrom 自己", err, "same")
ok, err = mgr:CopyFrom("沒有")
eq("CopyFrom 不存在", err, "missing")

-- 清單排序：固定三個在前，其餘不分大小寫
local list = mgr:List()
eq("List 第 1 個是自己的", list[1], "Mili - Shadowmoon")
eq("List 第 3 個是 Default", list[3], "Default")
eq("List 自訂排序", list[4], "PvP")

------------------------------------------------------------
-- 改名與轉址
------------------------------------------------------------
-- 另一個角色在用「團本2」
sv.chars["G-2"] = { profile = "團本2", name = "Alt - Shadowmoon" }
mgr:Use("團本2")
check("Rename", mgr:Rename("團本B"))
check("舊名不存在了", sv.profiles["團本2"] == nil and sv.profiles["團本B"] ~= nil)
eq("留轉址", sv.moved["團本2"], "團本B")
eq("別的角色指向直接更新", sv.chars["G-2"].profile, "團本B")
eq("自己也跟著", mgr:ActiveName(), "團本B")
-- 再改一次：舊轉址也一起指到最新，鏈不變長
check("Rename 第二次", mgr:Rename("團本C"))
eq("舊轉址更新", sv.moved["團本2"], "團本C")
eq("新轉址", sv.moved["團本B"], "團本C")
local final, hops = mgr:Resolve("團本2")
check("Resolve 一跳到位", final == "團本C" and hops == 1)
-- 只改大小寫
check("Rename 只改大小寫", mgr:Rename("團本c"))
eq("大小寫改名", mgr:ActiveName(), "團本c")
ok, err = mgr:Rename("PvP")
eq("Rename 撞名", err, "exists")
mgr:Use("Default")
ok, err = mgr:Rename("X")
eq("固定的不能改名", err, "fixed")

-- 轉址鏈最多 10 跳（手改壞的存檔可能有環）
local sv2 = { profiles = { Z = {} }, moved = {} }
for i = 1, 15 do sv2.moved["n" .. i] = "n" .. (i + 1) end
local m2 = Bind(sv2)
local _, h = m2:Resolve("n1")
eq("最多 10 跳", h, 10)
sv2.moved = { a = "b", b = "a" }
local r, h2 = m2:Resolve("a")
check("環不會無窮迴圈", h2 == 10 and (r == "a" or r == "b"))
-- 別的角色登入：他的設定檔被改過名，順著轉址找到
local sv3 = { profiles = { New = { size = 2 } }, moved = { Old = "New" }, chars = { ["G-1"] = { profile = "Old" } } }
local m3 = Bind(sv3)
eq("登入時順著轉址", m3:ActiveName(), "New")
eq("並寫回新名", sv3.chars["G-1"].profile, "New")

------------------------------------------------------------
-- 刪除與清空
------------------------------------------------------------
ok, err = mgr:Delete("Mili - Shadowmoon")
eq("自己的不能刪", err, "own")
ok, err = mgr:Delete("沒有")
eq("刪不存在", err, "missing")
mgr:Use("PvP")
check("刪使用中的", mgr:Delete("PvP"))
eq("退回自己的", mgr:ActiveName(), "Mili - Shadowmoon")
check("刪了", sv.profiles["PvP"] == nil)
-- 刪掉時，指向它的轉址一起清
sv.moved["舊"] = "法師"
check("刪職業設定檔（允許）", mgr:Delete("法師"))
eq("指向它的轉址清掉", sv.moved["舊"], nil)
-- 職業的被刪了，再選一次會重建
check("再選職業會重建", mgr:Use("法師") and sv.profiles["法師"] ~= nil)
-- 別的角色指著被刪的自訂設定檔 → 他登入時退回自己的
sv.chars["G-3"] = { profile = "團本c" }
mgr:Delete("團本c")
fake.key, fake.name = "G-3", "Third - Shadowmoon"
eq("被刪的退回自己的", mgr:ActiveName(), "Third - Shadowmoon")
fake.key, fake.name = "G-1", "Mili - Shadowmoon"
-- 指向別的角色的固定名稱（對他來說是固定、對我是自訂）且被刪
sv.chars["G-1"].profile = "Ghost"
eq("指向不存在的自訂名退回自己的", mgr:ActiveName(), "Mili - Shadowmoon")

-- 清空：就地
local act = mgr:Active()
act.size = 1.9; act.extra = true
check("Reset", mgr:Reset())
check("Reset 參考不變", mgr:Active() == act)
check("Reset 內容回預設", act.size == 1 and act.extra == nil)

-- Users：還有哪些角色在用（不含自己）
sv.chars["G-4"] = { profile = "Default", name = "Four - X" }
sv.chars["G-5"] = { profile = "Default", name = "Five - X" }
local users = mgr:Users("Default")
eq("Users 數量", #users, 2)
eq("Users 排序", users[1], "Five - X")

------------------------------------------------------------
-- 錯誤句子
------------------------------------------------------------
for _, code in ipairs({ "combat", "long", "exists", "fixed", "own", "missing", "same", "invalid", "???" }) do
    check("ErrorText " .. code, type(P.ErrorText(code)) == "string" and P.ErrorText(code) ~= "")
end
eq("DisplayName Default 走語系", P.DisplayName("Default"), "Default")
eq("DisplayName 其他原樣", P.DisplayName("PvP"), "PvP")

------------------------------------------------------------
-- DB.NormalizeProfile：存檔壞掉時的值域夾制
------------------------------------------------------------
local DB = ns.DB
local p = {
    size = 7, backAlpha = -1, skin = "neon", background = "yes",
    flyouts = { { main = { kind = "spell", id = 1 }, entries = {} } },   -- 舊模型的欄位：丟掉（決策 J-7）
    trash = { 1 },
    spotKeys = { "q", "SHIFT", nil, "e" },
}
DB.NormalizeProfile(p)
eq("size 夾到上限 2.25（設定頁的 150%）", p.size, 2.25)
eq("backAlpha 夾到 0", p.backAlpha, 0)
eq("skin 不認得退回預設", p.skin, "black")
eq("布林型別不對退回預設", p.background, true)
eq("舊模型的 flyouts 丟掉（決策 J-7）", p.flyouts, nil)
eq("舊模型的 trash 丟掉", p.trash, nil)
-- 彈出列的清洗搬到帳號層清單（Store.Clean ＋ DB.CleanFly）：同樣的三種壞法
local sv = { flyouts = {
    [1] = { main = { kind = "spell", id = 1 }, entries = { { kind = "spell", id = 1, key = "shift-q" }, { kind = "spell", id = 2, key = "SHIFT" } }, shape = { side = "TOP", run = "BOTTOM" } },
    [2] = { main = { kind = "spell", id = 3 }, entries = { { kind = "spell", id = 3 } } },   -- 只剩一顆：丟
    [3] = "junk",
}, chars = {} }
ns.Store.Clean(sv, DB.CleanFly)
local n = 0
for _ in pairs(sv.flyouts) do n = n + 1 end
eq("壞掉的 flyout 丟掉", n, 1)
eq("圖示的鍵正規化", sv.flyouts[1].entries[1].key, "SHIFT-Q")
eq("壞的鍵清掉", sv.flyouts[1].entries[2].key, nil)
eq("壞的形狀清掉", sv.flyouts[1].shape, nil)
eq("編號接著最大的往下", sv.nextFly, 2)
eq("格位鍵正規化", p.spotKeys[1], "Q")
eq("格位鍵壞的變 nil", p.spotKeys[2], nil)
eq("格位鍵第 4 格", p.spotKeys[4], "E")
local p2 = { spotKeys = { "SHIFT" } }
DB.NormalizeProfile(p2)
eq("格位鍵全壞＝沒設", p2.spotKeys, nil)
eq("size 吸附到格點（0.025 一格）", (function() local t = { size = 1.26 }; DB.NormalizeProfile(t); return math.floor(t.size * 100 + 0.5) end)(), 125)
eq("size 非數字", (function() local t = { size = "big" }; DB.NormalizeProfile(t); return t.size end)(), 1.5)
eq("flyouts 非表也丟", (function() local t = { flyouts = 3 }; DB.NormalizeProfile(t); return t.flyouts end)(), nil)

------------------------------------------------------------
-- 遊戲那一側：DB.Init → Profiles.Init（WoW stub）
------------------------------------------------------------
local wenv = Env.WoW({ guid = "Player-9-ABC", name = "米利", realm = "暗影之月", class = "法師" })
wenv.MiliUI_Flyouts_DB = nil
local wns = Env.Load(wenv, FILES, NewNS())
wns.DB.Init()
check("DB.Init 建 SV", type(wenv.MiliUI_Flyouts_DB) == "table" and wns.db == wenv.MiliUI_Flyouts_DB)
eq("dbVersion", wns.db.dbVersion, 1)
eq("hints 預設開", wns.db.hints, true)
wns.Profiles.Init()
eq("角色鍵用 GUID", next(wns.db.chars), "Player-9-ABC")
eq("自己的設定檔名", wns.Profiles.mgr:ActiveName(), "米利 - 暗影之月")
check("ns.profile 補滿預設值", wns.profile and wns.profile.skin == "black" and wns.profile.closeOutside == true)
check("切換後發 ProfileChanged", wns.Profiles.Do("Use", "Default") and wns.fired[#wns.fired] == "ProfileChanged:use")
wenv.__combat = true
local okc = wns.Profiles.Do("Use", "法師")
check("Do 戰鬥中失敗並印出原因", not okc and wns.printed[#wns.printed]:find("combat", 1, true) ~= nil)
wenv.__combat = false

-- GUID 是秘密值：退回名字-伺服器
local senv = Env.WoW({ name = "Sec", realm = "R" })
local sns = Env.Load(senv, FILES, NewNS())
senv.UnitGUID = function() return Env.SECRET end
sns.DB.Init(); sns.Profiles.Init()
eq("秘密 GUID 退回名字-伺服器", next(sns.db.chars), "Sec-R")

-- 存檔子表被寫壞
local benv = Env.WoW()
benv.MiliUI_Flyouts_DB = { profiles = 5, chars = "x", mixes = 1, hints = false }
local bns = Env.Load(benv, FILES, NewNS())
bns.DB.Init()
check("壞掉的子表重建", type(bns.db.profiles) == "table" and type(bns.db.chars) == "table" and type(bns.db.mixes.list) == "table")
eq("玩家的 false 不被蓋回", bns.db.hints, false)

T.done()
