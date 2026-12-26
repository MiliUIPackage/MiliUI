------------------------------------------------------------
-- Core/Catalog.lua 的離線自我測試（不進 TOC，遊戲不會載入）
--
--   lua  AddOns/MiliUI_CooldownManager/Tests/Catalog_test.lua
--
-- 做法：Catalog.lua 載進自己的環境表，WoW API 全部 stub。暴雪版面字串的解碼鏈
-- （DecodeBase64 → DecompressString → DeserializeCBOR）stub 成「查表」：字串 "1|B64<名字>"
-- 解出 fixtures[<名字>] 這張手工組的表（形狀照暴雪 CooldownViewerSettingsDataStoreSerialization
-- 存檔格式 v5：data[1]=版本、data[2][specTag]=layoutID、data[3][specTag][layoutID]={順序, 分類覆寫}）。
--
-- 覆蓋：玩家順序解析（去重、丟掉不存在的、新 id 接在後面）、分類覆寫（含蓋過 HideByDefault）、
-- 候選池類別、isKnown／隱形項目過濾、各種解不開的退路（無感）、字串鍵、簽章比對、
-- 設定面板開關的暫停與「沒變就不重讀」、profile 的 order／groupOf／hidden 套用、
-- 天賦條件（TalentCondPass、TalentKnown、C.Bar 正式清單不收／設定頁清單照收、結果變了才廣播）。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local PATH = here .. "/../Core/Catalog.lua"

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end
local function list(t) return table.concat(t or {}, ",") end
local function eqList(name, got, want) eq(name, list(got), list(want)) end

------------------------------------------------------------
-- 假資料
------------------------------------------------------------
local CAT = {
    Essential = 0, Utility = 1, TrackedBuff = 2, TrackedBar = 3, GroupBuff = 4,
    SpecAgnosticEssential = 5, SpecAgnosticTracked = 6, EquipSlotEssential = 7, EquipSlotTracked = 8,
}
local sets = {
    [0] = { 101, 102, 103 },
    [1] = { 201, 202 },
    [2] = { 301, 302 },
    [3] = { 401 },
    [5] = { 501 },
    [6] = { 601 },
    [7] = { 701 },
    [8] = {},
}
local infos = {}
local function def(id, cat, extra)
    local t = { cooldownID = id, spellID = id * 10, category = cat, isKnown = true, flags = 0,
                hasAura = false, charges = false, isInvisible = false, linkedSpellIDs = {} }
    for k, v in pairs(extra or {}) do t[k] = v end
    infos[id] = t
end
def(101, 0); def(102, 0, { charges = true }); def(103, 0, { isKnown = false })
def(201, 1); def(202, 1, { flags = 2 })            -- HideByDefault
def(301, 2, { hasAura = true }); def(302, 2, { isInvisible = true })
def(401, 3); def(501, 5); def(601, 6); def(701, 7, { equipSlot = 13 })

local fixtures = {}
-- 聖騎士（classID 2）第一專精 ⇒ specTag 21
fixtures.main = {
    [1] = 5,
    [2] = { [21] = 7, [22] = 3 },
    [3] = {
        [21] = {
            [7] = {
                [1] = { 103, 102, 201, 101, 701, 999, 102 },     -- 999 已不存在、102 重複
                [2] = { [0] = { 701, 202 }, [1] = { 101 } },       -- 701、202 → 核心；101 → 輔助
            },
        },
    },
    [4] = { [7] = "我的版面" },
}
fixtures.oldver = { [1] = 3, [2] = { [21] = "Layout 1" } }
fixtures.defaultLayout = { [1] = 5, [2] = { [21] = 1 }, [3] = {} }       -- 預設版面沒有存檔
fixtures.otherSpec = { [1] = 5, [2] = { [22] = 3 }, [3] = { [22] = { [3] = { [1] = { 102, 101 } } } } }
fixtures.stringKeys = {
    ["1"] = 5,
    ["2"] = { ["21"] = 7 },
    ["3"] = { ["21"] = { ["7"] = { ["1"] = { 102, 101 } } } },
}
fixtures.main2 = {
    [1] = 5,
    [2] = { [21] = 7 },
    [3] = { [21] = { [7] = { [1] = { 101, 102 } } } },
}

local layoutString = ""
local cborCalls = 0

------------------------------------------------------------
-- 環境
------------------------------------------------------------
local env = setmetatable({}, { __index = _G })
env._G = env                 -- Catalog 用 _G.xxx 讀暴雪全域
env.Enum = {
    CooldownViewerCategory = CAT,
    CooldownSetSpellFlags = { HideAura = 1, HideByDefault = 2 },
    CompressionMethod = { Deflate = 1 },
}
env.CDM_HIDE_INVISIBLE_ITEMS = false
env.canaccessvalue = function() return true end
env.UnitClass = function() return "聖騎士", "PALADIN", 2 end
env.GetSpecialization = function() return 1 end
env.C_CooldownViewer = {
    GetCooldownViewerCategorySet = function(cat, allowUnlearned)
        assert(allowUnlearned == true, "要帶 allowUnlearned=true（跟暴雪一樣先全拿再濾 isKnown）")
        local s = sets[cat]
        if not s then error("unknown category") end
        local out = {}
        for i, v in ipairs(s) do out[i] = v end
        return out
    end,
    GetCooldownViewerCooldownInfo = function(id)
        local t = infos[id]
        if not t then error("no info") end
        local copy = {}
        for k, v in pairs(t) do copy[k] = v end
        return copy
    end,
    GetLayoutData = function() return layoutString end,
}
env.C_EncodingUtil = {
    DecodeBase64 = function(s)
        if s:sub(1, 3) ~= "B64" then error("bad base64") end
        return s:sub(4)
    end,
    DecompressString = function(s, method)
        assert(method == 1, "要用 Deflate")
        return s
    end,
    DeserializeCBOR = function(s)
        cborCalls = cborCalls + 1
        local t = fixtures[s]
        if not t then error("bad cbor") end
        return t
    end,
}
env.C_Spell = {
    GetSpellTexture = function(id) return 1000000 + id end,
    GetSpellName = function(id) return "法術" .. id end,
}
local callbacks = {}
env.EventRegistry = {
    RegisterCallback = function(self, event, fn) callbacks[event] = fn end,
}

local fired = {}
local ns = {
    IsSecret = function() return false end,
    Events = { Register = function() end },
    Defer = function(fn, ...) fn(...) end,
    Fire = function(event, ...) fired[#fired + 1] = event end,
    ReportError = function(e) print("ReportError: " .. tostring(e)) end,
    specIndex = 1,
    specID = 65,
}

-- 自訂項目的 id 解析與三層合併在 Core/DB.lua（DB.ParseCustomID／EffectiveCustom）：先載 DB 再載 Catalog（TOC 也是這個順序）
local function LoadInto(path)
    local chunk, err
    if setfenv then
        chunk, err = loadfile(path)
        if chunk then setfenv(chunk, env) end
    else
        chunk, err = loadfile(path, "t", env)
    end
    assert(chunk, err)
    chunk("MiliUI_CooldownManager", ns)
end
env.CreateFrame = env.CreateFrame or function()    -- DB.lua 載入時建一個等脫戰的框（這裡用不到）
    return { SetScript = function() end, RegisterEvent = function() end, UnregisterEvent = function() end }
end
LoadInto(here .. "/../Libs/MiliUIDB.lua")      -- 共用層要在 DB.lua 之前（TOC 同順序）
LoadInto(here .. "/../Core/DB.lua")
LoadInto(here .. "/../Core/DB_Custom.lua")
LoadInto(PATH)
local C = ns.Catalog

local function countFired(name)
    local n = 0
    for _, e in ipairs(fired) do if e == name then n = n + 1 end end
    return n
end

------------------------------------------------------------
-- 1. 解碼器本身
------------------------------------------------------------
do
    local d, why = C.DecodeLayoutString("1|B64main")
    check("解碼：正常", type(d) == "table", why)
    eq("specTag", C.SpecTag(), 21)
    local order, ov, src = C.ExtractSpecLayout(d, 21)
    eqList("解碼：順序去重、保留未知 id（交給建置時丟）", order, { 103, 102, 201, 101, 701, 999 })
    eq("解碼：覆寫 701 → 核心", ov[701], 0)
    eq("解碼：覆寫 101 → 輔助", ov[101], 1)
    eq("解碼：來源", src, "layout")

    local cases = {
        { "", "empty" }, { "1|", "no-payload" }, { "abc", "no-version" },
        { "2|B64main", "encoding-2" }, { "1|xxmain", "base64" }, { "1|B64nope", "cbor" },
        { "1|B64oldver", "data-3" },
    }
    for _, c in ipairs(cases) do
        local r, w = C.DecodeLayoutString(c[1])
        check("解碼退路 " .. c[2], r == nil and w == c[2], tostring(w))
    end
    local r, w = C.DecodeLayoutString(nil)
    check("解碼退路 nil", r == nil and w == "not-string")

    local _, _, why2 = C.ExtractSpecLayout(C.DecodeLayoutString("1|B64defaultLayout"), 21)
    eq("預設版面（沒有存檔）", why2, "default-layout")
    local _, _, why3 = C.ExtractSpecLayout(C.DecodeLayoutString("1|B64otherSpec"), 21)
    eq("別的專精才有版面", why3, "no-active-layout")
    local o4 = C.ExtractSpecLayout(C.DecodeLayoutString("1|B64stringKeys"), 21)
    eqList("CBOR 字串鍵也吃", o4, { 102, 101 })
end

------------------------------------------------------------
-- 2. 建置：玩家順序＋分類覆寫
------------------------------------------------------------
layoutString = "1|B64main"
eq("第一次 Refresh 有變", C.Refresh("test"), true)
eq("順序來源", C.source, "layout")
eqList("完整順序", C.ordered, { 103, 102, 201, 101, 701, 202, 301, 302, 401, 501, 601 })
eqList("核心（覆寫進來的 701、202；未學會的 103 不列）", C.lists.essential, { 102, 701, 202 })
eqList("輔助（101 被覆寫過來）", C.lists.utility, { 201, 101 })
eqList("增益圖示（隱形項目照暴雪預設也列）", C.lists.buffs, { 301, 302 })
eqList("增益長條", C.lists.buffbars, { 401 })
eqList("候選池：核心那邊", C.Pool("essential"), { 501 })
eqList("候選池：增益那邊", C.Pool("buffs"), { 601 })
eq("Info：spellID", C.Info(102).spellID, 1020)
eq("Info：圖示", C.Info(102).icon, 1000000 + 1020)
eq("Info：名字", C.Info(102).name, "法術1020")
eq("Info：charges", C.Info(102).charges, true)
eq("Info：equipSlot", C.Info(701).equipSlot, 13)
eq("Info：有效類別", C.Info(101).effectiveCategory, 1)
eq("SourceOf 覆寫後", C.SourceOf(101), "utility")
eq("SourceOf 候選池", C.SourceOf(501), nil)
eq("CatalogChanged 廣播一次", countFired("CatalogChanged"), 1)

------------------------------------------------------------
-- 3. 簽章：沒變就不廣播
------------------------------------------------------------
eq("同內容 Refresh 無變化", C.Refresh("again"), false)
eq("CatalogChanged 仍是一次", countFired("CatalogChanged"), 1)
local sigBefore = C.sig
layoutString = "1|B64main2"
eq("版面字串換了 ⇒ 有變", C.Refresh("changed"), true)
check("簽章換了", C.sig ~= sigBefore)
eqList("新順序：核心", C.lists.essential, { 101, 102 })
eqList("新順序：沒覆寫 ⇒ 202 回到 HideByDefault 隱藏", C.lists.utility, { 201 })

-- 暴雪在它自己的下一幀才存版面：沒有事件，排版前的新鮮度檢查要抓得到
eq("CheckFresh：沒變", C.CheckFresh(), false)
layoutString = "1|B64main"
eq("CheckFresh：字串偷偷變了", C.CheckFresh(), true)
eqList("CheckFresh 之後清單是新的", C.lists.essential, { 102, 701, 202 })
env.GetSpecialization = function() return 2 end
ns.specIndex = nil
eq("CheckFresh：專精換了", C.CheckFresh(), true)
eq("CheckFresh：新 specTag", C.specTag, 22)
env.GetSpecialization = function() return 1 end
ns.specIndex = 1
C.Refresh("back")
layoutString = "1|B64main2"
C.Refresh("back2")

------------------------------------------------------------
-- 4. 退路：解不開一律回類別集合順序，而且無感
------------------------------------------------------------
for _, s in ipairs({ "", "2|B64main", "1|B64nope", "1|B64oldver", "1|B64defaultLayout" }) do
    layoutString = s
    C.Refresh("fallback")
    check("退路 [" .. s .. "] 來源", C.source:sub(1, 9) == "fallback:", C.source)
    eqList("退路 [" .. s .. "] 核心", C.lists.essential, { 101, 102 })
    eqList("退路 [" .. s .. "] 輔助（202 預設隱藏）", C.lists.utility, { 201 })
    eqList("退路 [" .. s .. "] 候選池（701 還在裝備欄類別）", C.Pool("essential"), { 701, 501 })
end

------------------------------------------------------------
-- 5. 隱形項目：暴雪那個全域開了才濾
------------------------------------------------------------
env.CDM_HIDE_INVISIBLE_ITEMS = true
C.Refresh("invisible")
eqList("隱形項目過濾", C.lists.buffs, { 301 })
env.CDM_HIDE_INVISIBLE_ITEMS = false
C.Refresh("invisible-off")

------------------------------------------------------------
-- 6. 設定面板開關：開著暫停；關掉時版面字串沒變就不重讀
------------------------------------------------------------
layoutString = "1|B64main"
C.Refresh("reset")
C.Init()
check("EventRegistry OnShow 掛上", type(callbacks["CooldownViewerSettings.OnShow"]) == "function")
check("EventRegistry OnHide 掛上", type(callbacks["CooldownViewerSettings.OnHide"]) == "function")
callbacks["CooldownViewerSettings.OnShow"]()
eq("面板開著 ⇒ 暫停", C.IsPaused(), true)
local builds = C.builds
local calls = cborCalls
callbacks["CooldownViewerSettings.OnHide"]()
eq("面板關掉 ⇒ 恢復", C.IsPaused(), false)
eq("字串沒變 ⇒ 不重建", C.builds, builds)
eq("字串沒變 ⇒ 不解碼", cborCalls, calls)
eq("恢復時廣播 CatalogResumed", countFired("CatalogResumed"), 1)
callbacks["CooldownViewerSettings.OnShow"]()
layoutString = "1|B64main2"
local changedBefore = countFired("CatalogChanged")
callbacks["CooldownViewerSettings.OnHide"]()
eq("字串變了 ⇒ 重建", C.builds, builds + 1)
eq("字串變了 ⇒ CatalogChanged", countFired("CatalogChanged"), changedBefore + 1)

------------------------------------------------------------
-- 7. profile 覆寫：groupOf／hidden／order
------------------------------------------------------------
layoutString = "1|B64main"
C.Refresh("profile")
ns.profile = {
    bars = {
        essential = { source = "essential" },
        utility   = { source = "utility" },
        buffs     = { source = "buffs" },
        buffbars  = { source = "buffbars" },
        g1        = { source = "custom" },
    },
    spells = {
        [65] = {
            order   = { essential = { 202, 999, 102 }, g1 = { 102 } },
            groupOf = { [102] = "g1", [201] = "essential", [301] = "gone" },
            hidden  = { [701] = true },
        },
    },
}
eqList("核心：102 拉走、701 隱藏、201 拉進來、照 order 排", C.Bar("essential"), { 202, 201 })
eqList("輔助：201 被拉走", C.Bar("utility"), { 101 })
eqList("自訂群組 g1", C.Bar("g1"), { 102 })
eqList("拉到不存在的群組 ⇒ 留在原條", C.Bar("buffs"), { 301, 302 })
eqList("不存在的條 ⇒ 空", C.Bar("nope"), {})
ns.specID = 66
eqList("別的專精沒有覆寫", C.Bar("essential"), { 102, 701, 202 })
ns.specID = 65
do
    -- withHidden：隱藏的另外回一張（照 order 排），顯示的那張不變
    local vis, hid = C.Bar("essential", true)
    eqList("withHidden：顯示的多了沒學會的 103（order 沒列到 ⇒ 照完整順序接在後）", vis, { 202, 103, 201 })
    eqList("withHidden：隱藏的另回一張", hid, { 701 })
    local _, none = C.Bar("utility", true)
    eqList("withHidden：沒有隱藏 ⇒ 空表", none, {})
    eq("不帶 withHidden 只回一張", select("#", C.Bar("essential")) == 2 and select(2, C.Bar("essential")), nil)
end
local b1 = C.Bar("essential")
b1[1] = "x"
eqList("回傳的是新表", C.Bar("essential"), { 202, 201 })
do
    -- GroupTargets：某條檢視器有動靜時，從它拉法術出去的條（Bars.RequestSource 只標這些＋來源條）
    local function keys(t)
        local out = {}
        for k in pairs(t) do out[#out + 1] = k end
        table.sort(out)
        return out
    end
    eqList("GroupTargets：核心的 102 拉到 g1", keys(C.GroupTargets("essential")), { "g1" })
    eqList("GroupTargets：輔助的 201 拉到核心", keys(C.GroupTargets("utility")), { "essential" })
    eqList("GroupTargets：拉到不存在的條不算", keys(C.GroupTargets("buffs")), {})
    local acc = { buffs = true }
    C.GroupTargets("essential", acc)
    eqList("GroupTargets：累加進傳進來的表", keys(acc), { "buffs", "g1" })
    ns.specID = 66
    eqList("GroupTargets：別的專精沒有 groupOf", keys(C.GroupTargets("essential")), {})
    ns.specID = 65
end
do
    -- Explain（/mcdm debug 的增益診斷）：每個 id 落在哪條、沒落地是哪一關
    local lines = C.Explain({ "essential" })
    local function find(id)
        for _, l in ipairs(lines) do
            if l:find(" " .. id .. " ", 1, true) then return l end
        end
    end
    check("Explain：拉去群組的落在 g1", (find(102) or ""):find("✓ 102 .*在 g1") ~= nil, find(102))
    check("Explain：面板覆寫進核心的 202", (find(202) or ""):find("面板覆寫.*在 essential") ~= nil, find(202))
    check("Explain：玩家移除的 701", (find(701) or ""):find("✕ 701 .*移除") ~= nil, find(701))
    check("Explain：沒學會的 103", (find(103) or ""):find("✕ 103 .*沒學會") ~= nil, find(103))
    check("Explain：別條來源的不列", find(301) == nil)
end
ns.profile = nil
eqList("沒有 profile ⇒ 空", C.Bar("essential"), {})

------------------------------------------------------------
-- 8. 讀不到的欄位不收（canaccessvalue 回 false）
------------------------------------------------------------
env.canaccessvalue = function(v) return v ~= 1020 end
C.Refresh("secret")
eq("秘密 spellID 不收", C.Info(102).spellID, nil)
eq("其他欄位照收", C.Info(101).spellID, 1010)
env.canaccessvalue = function() return true end

------------------------------------------------------------
-- 9. CheckFresh 的輪詢節流：最多每秒讀一次版面字串；事件路徑（標髒）不受限
------------------------------------------------------------
do
    local clock, reads = 100, 0
    local realGet = env.C_CooldownViewer.GetLayoutData
    env.C_CooldownViewer.GetLayoutData = function() reads = reads + 1; return realGet() end
    env.GetTime = function() return clock end
    layoutString = "1|B64main"
    C.Refresh("throttle")
    eq("節流：第一次照讀", C.CheckFresh(), false)
    local r1 = reads
    check("節流：第一次有讀版面字串", r1 > 0)
    clock = 100.5
    layoutString = "1|B64main2"
    eq("節流：一秒內不讀（字串變了也先不管）", C.CheckFresh(), false)
    eq("節流：一秒內沒有呼叫 GetLayoutData", reads, r1)
    clock = 101.2
    eq("節流：過了一秒照讀、抓到變化", C.CheckFresh(), true)
    eqList("節流：清單是新的", C.lists.essential, { 101, 102 })
    clock = 101.3
    layoutString = "1|B64main"
    C.MarkDirty()
    eq("節流：標髒（事件路徑）不受限", C.CheckFresh(), true)
    eqList("節流：標髒後清單是新的", C.lists.essential, { 102, 701, 202 })
    -- 戰鬥中不輪詢（#16b）：過了一秒、字串也變了，照樣不讀；標髒（事件路徑）照做
    local combat = true
    env.InCombatLockdown = function() return combat end
    clock = 105
    layoutString = "1|B64main2"
    local r2 = reads
    eq("戰鬥中：不輪詢", C.CheckFresh(), false)
    eq("戰鬥中：沒有呼叫 GetLayoutData", reads, r2)
    C.MarkDirty()
    eq("戰鬥中：標髒照樣重讀", C.CheckFresh(), true)
    eqList("戰鬥中：標髒後清單是新的", C.lists.essential, { 101, 102 })
    combat = false
    layoutString = "1|B64main"
    clock = 107
    eq("脫戰：輪詢回來、抓到變化", C.CheckFresh(), true)
    env.InCombatLockdown = nil
    env.GetTime = nil
    env.C_CooldownViewer.GetLayoutData = realGet
end

------------------------------------------------------------
-- 收養：暴雪正在顯示、清單卻漏掉的 id（API 在進場／換專精那幾幀回的東西不完整）
------------------------------------------------------------
do
    local timers = {}
    env.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end }
    local realInfo = env.C_CooldownViewer.GetCooldownViewerCooldownInfo
    local realSet = env.C_CooldownViewer.GetCooldownViewerCategorySet
    local savedProfile = ns.profile
    ns.profile = { bars = { essential = { source = "essential", kind = "icons" }, utility = { source = "utility", kind = "icons" },
                            buffs = { source = "buffs", kind = "icons" }, buffbars = { source = "buffbars", kind = "bars" } },
                   spells = {} }
    layoutString = "1|B64main2"
    C.Refresh("adopt-base")
    eqList("收養前：核心清單", C.lists.essential, { 101, 102 })
    local utilBefore = list(C.lists.utility)

    -- 過渡狀態：輔助那一類整個查不到、102 的資訊暫時拿不到
    env.C_CooldownViewer.GetCooldownViewerCategorySet = function(cat, allow)
        if cat == 1 then return {} end
        return realSet(cat, allow)
    end
    env.C_CooldownViewer.GetCooldownViewerCooldownInfo = function(id)
        if id == 102 then error("transient") end
        return realInfo(id)
    end
    C.Refresh("adopt-transient")
    eqList("過渡：核心少了 102", C.lists.essential, { 101 })
    eqList("過渡：輔助是空的", C.lists.utility, {})

    -- 暴雪的檢視器上其實都在（有 cooldownID 的作用中 item）
    local n = C.Adopt({ essential = { 101, 102 }, utility = { 201 } })
    eq("收養：兩個", n, 2)
    eqList("收養：核心補回 102（接在尾端）", C.lists.essential, { 101, 102 })
    eqList("收養：輔助補回 201", C.lists.utility, { 201 })
    eqList("收養：C.Bar 也看得到", C.Bar("utility"), { 201 })
    check("收養：有資訊表、標記 adopted", type(C.Info(102)) == "table" and C.Info(102).adopted == true and C.Info(102).bar == "essential")
    eq("收養：排了一次重讀", #timers, 1)
    eq("收養：同一輪再對一次不重複收", C.Adopt({ essential = { 101, 102 }, utility = { 201 } }), 0)
    eqList("收養：清單沒有長出重複的", C.lists.essential, { 101, 102 })
    -- 玩家藏掉的照舊生效
    ns.profile.spells[ns.specID or 0] = nil
    eq("收養：不是數字的 id 不收", C.Adopt({ essential = { "c:1" } }), 0)
    eq("收養：nil 不炸", C.Adopt(nil), 0)

    -- 重讀時 API 還沒好：清單又漏、下一輪排版再收一次，重讀排第二次
    timers[1].fn()
    eqList("重讀後（API 還沒好）：又漏了", C.lists.utility, {})
    eq("再收一次", C.Adopt({ essential = { 101, 102 }, utility = { 201 } }), 2)
    eq("重讀排了第二次", #timers, 2)
    check("重讀的間隔越來越長", timers[2].delay > timers[1].delay)

    -- API 恢復：清單自己就完整，不必收養
    env.C_CooldownViewer.GetCooldownViewerCategorySet = realSet
    env.C_CooldownViewer.GetCooldownViewerCooldownInfo = realInfo
    timers[2].fn()
    eqList("恢復：核心清單", C.lists.essential, { 101, 102 })
    eq("恢復：輔助清單跟原本一樣", list(C.lists.utility), utilBefore)
    eq("恢復：不必收養", C.Adopt({ essential = { 101, 102 }, utility = { 201 } }), 0)
    check("恢復：102 不再標 adopted", C.Info(102).adopted == nil)

    ns.profile = savedProfile
    env.C_Timer = nil
end

------------------------------------------------------------
-- 沒有 spellID 的項目：物品冷卻類別（藥水／治療石）與空的裝備欄，圖示與名字另外找
------------------------------------------------------------
do
    def(801, 5); infos[801].spellID = nil; infos[801].spellCategoryID = 30      -- 治療藥水
    def(802, 5); infos[802].spellCategoryID = 1711                               -- 治療石（有 spellID）
    def(803, 7, { equipSlot = 14 }); infos[803].spellID = nil                   -- 空的飾品欄
    def(804, 5); infos[804].spellID = nil; infos[804].spellCategoryID = 99999   -- 不認得的類別
    sets[5] = { 501, 801, 802, 804 }
    sets[7] = { 701, 803 }
    env.COOLDOWN_VIEWER_TOOLTIP_POTION_HEALTH_TITLE = "治療藥水"
    env.COOLDOWN_VIEWER_TOOLTIP_POTION_HEALTHSTONE_TITLE = "治療石"
    env.TRINKET1SLOT = "飾品"
    env.GetInventorySlotInfo = function(token)
        if token == "TRINKET1SLOT" then return 14, "EmptyTrinketTexture" end
        error("unknown slot")
    end
    local savedSpell = env.C_Spell
    env.C_Spell = { GetSpellTexture = function(id) return "tex" .. id end, GetSpellName = function(id) return "法術" .. id end }
    layoutString = "1|B64main2"
    C.Refresh("category-icons")
    local a, b, c2, d = C.Info(801), C.Info(802), C.Info(803), C.Info(804)
    check("類別項目（沒有 spellID）：圖示用類別的", type(a) == "table" and type(a.icon) == "string" and a.icon:find("INV_Potion_54", 1, true) ~= nil)
    eq("類別項目（沒有 spellID）：名字用類別標題", a and a.name, "治療藥水")
    eq("類別項目：記下 spellCategoryID", a and a.spellCategoryID, 30)
    check("類別項目（有 spellID）：圖示仍用類別的", b and type(b.icon) == "string" and b.icon:find("Healthstone", 1, true) ~= nil)
    eq("類別項目（有 spellID）：名字用法術名", b and b.name, "法術8020")
    eq("空的裝備欄：圖示用空格圖", c2 and c2.icon, "EmptyTrinketTexture")
    eq("空的裝備欄：名字用欄位名", c2 and c2.name, "飾品")
    check("不認得的類別：維持沒有圖示（交給呼叫端的問號）", d and d.icon == nil and d.name == nil)
    env.C_Spell = savedSpell
    env.GetInventorySlotInfo = nil
    sets[5] = { 501 }; sets[7] = { 701 }
    infos[801], infos[802], infos[803], infos[804] = nil, nil, nil, nil
    C.Refresh("category-icons-reset")
end

------------------------------------------------------------
-- 自訂項目的兩個選用欄位（物品的 alts、光環格的 spellIDs）：形狀檢查只看主 ID，選用欄位壞了不算整筆壞
------------------------------------------------------------
do
    local V = C.ValidCustom
    check("物品帶 alts", V({ kind = "item", itemID = 241308, alts = { 241309 } }))
    check("物品 alts 不是表", V({ kind = "item", itemID = 241308, alts = 5 }))
    check("物品沒有主 ID ⇒ 壞", not V({ kind = "item", alts = { 241309 } }))
    check("光環帶 spellIDs", V({ kind = "aura", spellID = 2825, spellIDs = { 32182 }, filter = "HELPFUL" }))
    check("光環 spellIDs 不是表", V({ kind = "aura", spellID = 2825, spellIDs = "x" }))
    check("光環沒有主 ID ⇒ 壞", not V({ kind = "aura", spellIDs = { 32182 } }))
end

------------------------------------------------------------
-- 以增益取代（overrides[A].replaceWith = B）：成立條件、B 從每一條拿掉、GroupTargets、放格判斷
------------------------------------------------------------
do
    local function keys(t)
        local out = {}
        for k in pairs(t) do out[#out + 1] = k end
        table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
        return out
    end
    layoutString = "1|B64main"
    C.Refresh("replace")
    -- 核心 {102, 701, 202}、輔助 {201, 101}、增益圖示 {301, 302}、增益長條 {401}
    local sp = { order = {}, groupOf = {}, hidden = {}, overrides = {} }
    ns.profile = {
        bars = {
            essential = { source = "essential", kind = "icons" },
            utility   = { source = "utility", kind = "icons" },
            buffs     = { source = "buffs", kind = "icons" },
            buffbars  = { source = "buffbars", kind = "bars" },
            g1        = { source = "custom", kind = "icons" },
        },
        spells = { [65] = sp },
    }
    ns.specID = 65

    local byA, byB = C.Replacements()
    eq("沒設 ⇒ 空", #keys(byA) + #keys(byB), 0)
    eqList("沒設 ⇒ 增益圖示照舊", C.Bar("buffs"), { 301, 302 })

    sp.overrides[102] = { replaceWith = 301 }
    byA, byB = C.Replacements()
    eq("成立：A → B", byA[102], 301)
    eq("成立：B → A", byB[301], 102)
    eq("ReplacedSet", C.ReplacedSet()[301], 102)
    eq("ReplaceTarget", C.ReplaceTarget(102), 301)
    eq("ReplaceTarget：沒設的 A", C.ReplaceTarget(701), nil)
    eq("ReplaceTarget：不是數字", C.ReplaceTarget("c:1"), nil)
    eqList("C.Bar：B 從增益圖示拿掉", C.Bar("buffs"), { 302 })
    eqList("C.Bar：A 那條照舊（B 的位置就是 A 那一格）", C.Bar("essential"), { 102, 701, 202 })
    do
        local vis, hid = C.Bar("buffs", true)
        eqList("withHidden：顯示的沒有 B", vis, { 302 })
        eqList("withHidden：被移除清單也不列 B", hid, {})
        sp.hidden[301] = true
        vis, hid = C.Bar("buffs", true)
        eqList("B 被玩家移除過：被移除清單照樣不列", hid, {})
        sp.hidden[301] = nil
    end
    -- B 被拉去自訂群組：那一條也不列
    sp.groupOf[301] = "g1"
    eqList("B 拉去群組：群組也不列", C.Bar("g1"), {})
    sp.groupOf[301] = nil
    eqList("SourceIDs：增益圖示檢視器自己的清單（含被取代的 B）", C.SourceIDs("buffs"), { 301, 302 })

    -- 不成立的情況（設定留著，條件回來自動生效）
    sp.hidden[102] = true
    eq("A 被移除 ⇒ 不成立", C.ReplaceTarget(102), nil)
    eqList("A 被移除 ⇒ B 回到增益圖示", C.Bar("buffs"), { 301, 302 })
    sp.hidden[102] = nil
    sp.overrides[102] = { replaceWith = 999 }
    eq("B 不在目錄（天賦沒點）⇒ 不成立", C.ReplaceTarget(102), nil)
    sp.overrides[102] = { replaceWith = 401 }
    eq("B 是增益長條 ⇒ 不收", C.ReplaceTarget(102), nil)
    eqList("B 是增益長條 ⇒ 長條照舊", C.Bar("buffbars"), { 401 })
    sp.overrides[102] = { replaceWith = 201 }
    eq("B 是輔助技能 ⇒ 不收", C.ReplaceTarget(102), nil)
    sp.overrides[102] = nil
    sp.overrides[301] = { replaceWith = 302 }
    eq("A 是增益 ⇒ 不收", C.ReplaceTarget(301), nil)
    sp.overrides[301] = nil
    sp.overrides[103] = { replaceWith = 301 }
    eq("A 沒學會（不在清單上）⇒ 不成立", C.ReplaceTarget(103), nil)
    eqList("A 沒學會 ⇒ B 照舊在增益圖示", C.Bar("buffs"), { 301, 302 })
    sp.overrides[103] = nil
    sp.overrides[102] = { replaceWith = 102 }
    eq("取代自己 ⇒ 不收", C.ReplaceTarget(102), nil)
    sp.overrides[102] = { replaceWith = "301" }
    eq("不是數字 ⇒ 不收", C.ReplaceTarget(102), nil)
    sp.overrides[102] = { replaceWith = false }
    eq("false ＝ 不取代", C.ReplaceTarget(102), nil)

    -- 同一個 B 兩個 A：取 cooldownID 小的（結果固定）
    sp.overrides[201] = { replaceWith = 301 }
    sp.overrides[101] = { replaceWith = 301 }
    byA, byB = C.Replacements()
    eq("重複：小的 A 拿到", byB[301], 101)
    eq("重複：大的 A 不成立", byA[201], nil)
    sp.overrides[101] = nil
    eq("重複解除：輔助的 201 拿到", C.ReplaceTarget(201), 301)

    -- 別的專精：各管各的
    ns.specID = 66
    eq("別的專精沒有取代", C.ReplaceTarget(201), nil)
    eqList("別的專精：增益圖示照舊", C.Bar("buffs"), { 301, 302 })
    ns.specID = 65

    -- GroupTargets：增益圖示有動靜 ⇒ A 所在的條也算
    sp.overrides = { [102] = { replaceWith = 301 } }
    eqList("GroupTargets：B 在增益圖示 ⇒ A 的來源條（核心）", keys(C.GroupTargets("buffs")), { "essential" })
    eqList("GroupTargets：別條檢視器的動靜不算", keys(C.GroupTargets("buffbars")), {})
    sp.groupOf[102] = "g1"
    eqList("GroupTargets：A 拉去群組 ⇒ 那個群組（核心的動靜也照舊算 g1）", keys(C.GroupTargets("buffs")), { "g1" })
    sp.groupOf[102] = nil
    sp.overrides = {}
    eqList("GroupTargets：沒設 ⇒ 跟以前一樣", keys(C.GroupTargets("buffs")), {})

    -- 天賦條件（master 的 overrides[id].talentCond）：A 被擋 ⇒ 沒有那一格，B 不能跟著消失；B 被擋 ⇒ 不換
    local savedBook, savedPlayer = env.C_SpellBook, env.IsPlayerSpell
    env.C_SpellBook = nil
    env.IsPlayerSpell = function(id) return id == 10 end
    sp.overrides = { [102] = { replaceWith = 301, talentCond = { spellID = 11, mode = "known" } } }
    eq("A 被天賦條件擋掉 ⇒ 不成立", C.ReplaceTarget(102), nil)
    eqList("A 被天賦條件擋掉 ⇒ B 回到增益圖示", C.Bar("buffs"), { 301, 302 })
    sp.overrides[102].talentCond = { spellID = 10, mode = "known" }
    eq("A 的天賦條件成立 ⇒ 成立", C.ReplaceTarget(102), 301)
    sp.overrides[102].talentCond = nil
    sp.overrides[301] = { talentCond = { spellID = 11, mode = "known" } }
    eq("B 被天賦條件擋掉 ⇒ 不成立", C.ReplaceTarget(102), nil)
    sp.overrides = {}
    env.C_SpellBook, env.IsPlayerSpell = savedBook, savedPlayer

    -- 放格判斷（純函式）：B 有框、沒被別條認領、顯示中、IsActive 明文 true 才換
    local R = C.ReplaceNow
    eq("放格：全部成立 ⇒ B", R({ item = true, free = true, shown = true, active = true }), true)
    eq("放格：沒生效 ⇒ A", R({ item = true, free = true, shown = true, active = false }), false)
    eq("放格：讀不到（nil）⇒ A", R({ item = true, free = true, shown = true }), false)
    eq("放格：不是 true 的真值 ⇒ A", R({ item = true, free = true, shown = true, active = 1 }), false)
    eq("放格：沒顯示 ⇒ A", R({ item = true, free = true, shown = false, active = true }), false)
    eq("放格：被別條認領 ⇒ A", R({ item = true, free = false, shown = true, active = true }), false)
    eq("放格：沒有框 ⇒ A", R({ item = false, free = true, shown = true, active = true }), false)
    eq("放格：nil ⇒ A", R(nil), false)
    do
        local SEC = {}
        local saved = ns.IsSecret
        ns.IsSecret = function(v) return v == SEC end
        eq("放格：秘密值 ⇒ A（副本戰鬥中）", R({ item = true, free = true, shown = true, active = SEC }), false)
        ns.IsSecret = saved
    end
    ns.profile = nil
end

------------------------------------------------------------
-- 長條類的條也列自訂項目（光環格跟其他格同走 order 表、沒有固定前綴）
------------------------------------------------------------
do
    local savedProfile = ns.profile
    layoutString = "1|B64main2"
    C.Refresh("custom-bars")
    ns.profile = {
        bars = {
            essential = { source = "essential", kind = "icons" },
            buffbars  = { source = "buffbars", kind = "bars" },
            g2        = { source = "custom", kind = "bars" },
        },
        spells = {
            [65] = {
                custom = {
                    { kind = "spell", spellID = 9000, bar = "buffbars" },
                    { kind = "aura", spellID = 8000, filter = "HELPFUL", placeholder = true, bar = "buffbars" },
                    { kind = "item", itemID = 241308, bar = "g2" },
                    { kind = "slot", slot = 13, bar = "g2" },
                    { kind = "aura", spellID = 8001, filter = "HELPFUL", placeholder = false, bar = "g2" },
                },
                order = { g2 = { "c:4", "c:3", "c:5" } },
            },
        },
    }
    eqList("增益長條：暴雪的長條在前、自訂照清單順序接在後（光環格不拉到最前）", C.Bar("buffbars"), { 401, "c:1", "c:2" })
    eqList("長條型自訂群組：照順序覆寫，光環格也照 order（沒列進去的接在後）", C.Bar("g2"), { "c:4", "c:3", "c:5" })
    check("長條 BarHasAuraSlot（固定格位強制打開）", C.BarHasAuraSlot("buffbars") and C.BarHasAuraSlot("g2"))
    eq("長條上的自訂項目 SourceOf ＝ 它的 bar", C.SourceOf("c:3"), "g2")
    ns.profile = savedProfile
end

------------------------------------------------------------
-- 天賦條件（overrides[id].talentCond）：純函式＋ C.Bar 的正式清單／設定頁清單
------------------------------------------------------------
do
    local Pass = C.TalentCondPass
    local function known(set) return function(id) return set[id] end end
    local K = known({ [1] = true, [2] = false })
    check("沒條件 ⇒ 成立", Pass(nil, K))
    check("known：學了 ⇒ 成立", Pass({ spellID = 1, mode = "known" }, K))
    check("known：沒學 ⇒ 不成立", not Pass({ spellID = 2, mode = "known" }, K))
    check("unknown：沒學 ⇒ 成立", Pass({ spellID = 2, mode = "unknown" }, K))
    check("unknown：學了 ⇒ 不成立", not Pass({ spellID = 1, mode = "unknown" }, K))
    check("isKnown 回 nil（讀不到）⇒ 成立", Pass({ spellID = 3, mode = "known" }, K))
    check("isKnown 回 nil、unknown 也成立", Pass({ spellID = 3, mode = "unknown" }, K))
    check("沒給 isKnown ⇒ 成立", Pass({ spellID = 2, mode = "known" }, nil))
    check("壞資料：mode 不認得", Pass({ spellID = 2, mode = "maybe" }, K))
    check("壞資料：spellID 是字串", Pass({ spellID = "2", mode = "known" }, K))
    check("壞資料：spellID 是 0", Pass({ spellID = 0, mode = "known" }, K))
    check("壞資料：spellID 是小數", Pass({ spellID = 2.5, mode = "known" }, K))
    check("壞資料：只有 mode", Pass({ mode = "known" }, K))
    check("壞資料：不是表", Pass(true, K))

    -- 遊戲裡的 isKnown：兩支 API 任一明文 true 就算學了，都明文 false 才算沒學，讀不到 nil
    local book, player = {}, {}
    env.C_SpellBook = { IsSpellKnown = function(id) return book[id] end }
    env.IsPlayerSpell = function(id) return player[id] end
    book[10], player[10] = false, true
    eq("TalentKnown：天賦被動只有 IsPlayerSpell 是 true", C.TalentKnown(10), true)
    book[11], player[11] = false, false
    eq("TalentKnown：兩個都 false ⇒ false", C.TalentKnown(11), false)
    book[12] = false
    eq("TalentKnown：一個讀不到又沒有 true ⇒ nil", C.TalentKnown(12), nil)
    env.IsPlayerSpell = function() error("boom") end
    eq("TalentKnown：pcall 失敗算讀不到", C.TalentKnown(11), nil)
    env.IsPlayerSpell = function(id) return player[id] end

    local savedProfile = ns.profile
    layoutString = "1|B64main2"
    C.Refresh("talent-cond")
    ns.profile = {
        bars = {
            essential = { source = "essential", kind = "icons" },
        },
        spells = {
            [65] = {
                custom = {
                    { kind = "spell", spellID = 9000, bar = "essential" },
                    { kind = "spell", spellID = 9001, bar = "essential" },
                },
                overrides = {
                    [101]  = { talentCond = { spellID = 11, mode = "known" } },     -- 沒學 ⇒ 擋掉
                    [102]  = { talentCond = { spellID = 10, mode = "known" } },     -- 學了 ⇒ 留著
                    ["c:1"] = { talentCond = { spellID = 10, mode = "unknown" } },  -- 學了 ⇒ 擋掉
                    ["c:2"] = { talentCond = { spellID = 12, mode = "known" } },    -- 讀不到 ⇒ 留著
                },
            },
        },
    }
    eqList("天賦條件：正式清單沒有不成立的（暴雪的與自訂的）", C.Bar("essential"), { 102, "c:2" })
    local vis, hid = C.Bar("essential", true)
    eqList("天賦條件：withHidden 的第一張照樣有（沒學會的 103 也列）", vis, { 101, 102, 103, "c:1", "c:2" })
    eqList("天賦條件：不進隱藏那張", hid, {})
    check("TalentBlocked：暴雪的", C.TalentBlocked(101) and not C.TalentBlocked(102))
    check("TalentBlocked：自訂的", C.TalentBlocked("c:1") and not C.TalentBlocked("c:2"))
    check("TalentBlocked：沒條件", not C.TalentBlocked(701))

    -- 換天賦：條件結果變了 ⇒ 簽章變、廣播 CatalogChanged；沒變 ⇒ 不廣播
    -- 二選一天賦共用一格（烈焰風暴 2120／1254851）
    do
        local known = {}
        local function V(base, ov, linked) return C.VariantOf(base, ov, linked, function(id) return known[id] end) end
        known[2120], known[1254851] = false, true
        eq("VariantOf：學的是另一招", V(2120, nil, { 1254851 }), 1254851)
        eq("VariantOf：覆蓋就是本體自己也算沒覆蓋", V(2120, 2120, { 1254851 }), 1254851)
        eq("VariantOf：有真的覆蓋 ⇒ 不認", V(2120, 5, { 1254851 }), nil)
        eq("VariantOf：沒有連結 ⇒ nil", V(2120, nil, nil), nil)
        known[2120] = true
        eq("VariantOf：本體學了 ⇒ nil", V(2120, nil, { 1254851 }), nil)
        known[2120] = nil
        eq("VariantOf：本體讀不到 ⇒ nil", V(2120, nil, { 1254851 }), nil)
        known[2120], known[1254851] = false, nil
        eq("VariantOf：連結的讀不到 ⇒ nil", V(2120, nil, { 1254851 }), nil)

        local saved102, saved301 = infos[102].linkedSpellIDs, infos[301].linkedSpellIDs
        infos[102].linkedSpellIDs, infos[301].linkedSpellIDs = { 77 }, { 77 }
        book[1020], player[1020], book[3010], player[3010], book[77], player[77] = false, false, false, false, true, true
        C.Refresh("variant")
        eq("目錄：冷卻格的覆蓋換成學的那招", C.Info(102).overrideSpellID, 77)
        eq("目錄：記下 variantSpellID", C.Info(102).variantSpellID, 77)
        eq("目錄：本體不動", C.Info(102).spellID, 1020)
        eq("目錄：增益格的連結是光環 ⇒ 不認", C.Info(301).variantSpellID, nil)
        infos[102].linkedSpellIDs, infos[301].linkedSpellIDs = saved102, saved301
        book[1020], player[1020], book[3010], player[3010], book[77], player[77] = nil, nil, nil, nil, nil, nil
    end

    C.Refresh("talents-baseline")
    local before = countFired("CatalogChanged")
    C.Refresh("talents-same")
    eq("天賦條件結果沒變 ⇒ 不廣播", countFired("CatalogChanged"), before)
    player[11] = true
    C.Refresh("talents")
    eq("天賦條件結果變了 ⇒ CatalogChanged", countFired("CatalogChanged"), before + 1)
    eqList("學了之後正式清單有它", C.Bar("essential"), { 101, 102, "c:2" })
    player[11] = false
    ns.profile = savedProfile
    env.C_SpellBook, env.IsPlayerSpell = nil, nil
end

------------------------------------------------------------
-- 自訂項目的三層範圍（P8）：C.Bar 列三層、被窄層蓋掉的連設定頁清單都不列（挑選器「已在…」區跟著不列）、
-- 寬層的天賦條件存在那一筆身上、寬層「沒學就不列」的結果變了 ⇒ 簽章變、廣播 CatalogChanged
------------------------------------------------------------
do
    local savedProfile, savedClass = ns.profile, ns.playerClass
    layoutString = "1|B64main2"
    C.Refresh("scopes")
    ns.playerClass = "PALADIN"
    local learned = { [9100] = true, [11] = false }      -- 11：天賦條件要的天賦沒點
    env.C_SpellBook = { IsSpellKnown = function(id) local v = learned[id]; if v == nil then return true end return v end }
    ns.profile = {
        bars = {
            essential = { source = "essential", kind = "icons" },
            buffs     = { source = "buffs", kind = "icons" },
        },
        customShared = {
            { kind = "spell", spellID = 9000, bar = "essential", uid = 1, hideUnknown = true },
            { kind = "aura", spellID = 8000, filter = "HELPFUL", placeholder = true, bar = "buffs", uid = 2, hideUnknown = true },
            { kind = "item", itemID = 241308, bar = "essential", uid = 3, hideUnknown = true,
              overrides = { talentCond = { spellID = 11, mode = "known" } } },     -- 寬層的條件存在那一筆身上
        },
        customClass = {
            PALADIN = {
                { kind = "spell", spellID = 9000, bar = "essential", uid = 4, hideUnknown = true },   -- 蓋掉戰隊層的 9000
                { kind = "spell", spellID = 9100, bar = "essential", uid = 5, hideUnknown = true },
            },
            MAGE = { { kind = "spell", spellID = 9200, bar = "essential", uid = 6 } },             -- 別的職業：不列
        },
        spells = {
            [65] = {
                custom = { { kind = "spell", spellID = 9300, bar = "essential" } },
                order = { essential = { "c:1", 102, "k:5" } },
            },
        },
    }
    eqList("三層都列，照 order 排（沒列到的照戰隊 → 職業 → 專精接在後）", C.Bar("essential"), { "c:1", 102, "k:5", 101, "k:4" })
    local vis, hid = C.Bar("essential", true)
    check("被窄層蓋掉的連設定頁清單都不列", (function()
        for _, id in ipairs(vis) do if id == "w:1" then return false end end
        for _, id in ipairs(hid or {}) do if id == "w:1" then return false end end
        return true
    end)())
    eqList("寬層的天賦條件不成立：設定頁清單照樣有（沒學會的 103 也列）", vis, { "c:1", 102, "k:5", 101, 103, "w:3", "k:4" })
    check("TalentBlocked：寬層的", C.TalentBlocked("w:3"))
    check("BarHasAuraSlot：戰隊層的光環格", C.BarHasAuraSlot("buffs"))
    eq("Info：被蓋掉的 ⇒ nil", C.Info("w:1"), nil)
    eq("Info：別的職業的 ⇒ nil", C.Info("k:6"), nil)
    eq("Info：範圍", C.Info("k:5") and C.Info("k:5").scope, "class")

    -- 換天賦：職業層的 9100 忘掉 ⇒ 不列（hideUnknown），簽章變了 ⇒ CatalogChanged
    C.Refresh("scopes-baseline")
    local before = countFired("CatalogChanged")
    C.Refresh("scopes-same")
    eq("沒變 ⇒ 不廣播", countFired("CatalogChanged"), before)
    learned[9100] = false
    C.Refresh("spells")
    eq("寬層沒學就不列的結果變了 ⇒ CatalogChanged", countFired("CatalogChanged"), before + 1)
    eqList("忘掉之後職業層的 9100 不列", C.Bar("essential"), { "c:1", 102, 101, "k:4" })

    ns.profile, ns.playerClass = savedProfile, savedClass
    env.C_SpellBook = nil
end

------------------------------------------------------------
-- 法術索引的作廢點（效能 #6）：目錄每重建一次（C.info 整張換新）就把 SpellIndex.dirty 標起來——
-- 覆寫法術不在目錄簽章裡，簽章沒變也可能換了
------------------------------------------------------------
do
    local savedSI = ns.SpellIndex
    ns.SpellIndex = { dirty = false }
    C.Refresh("si-dirty")
    eq("目錄重建：SpellIndex.dirty 標起來", ns.SpellIndex.dirty, true)
    ns.SpellIndex.dirty = false
    eq("版面沒變的 CheckFresh 不重建、不標髒", (function() C.CheckFresh(); return ns.SpellIndex.dirty end)(), false)
    ns.SpellIndex = savedSI
end

------------------------------------------------------------
-- 讀取端的 memo（效能修整 E2 #5）：customGen 在每個自訂項目寫入 API 之後都變；EffectiveCustom 同幀同 gen
-- 回同一張表、同一幀寫完立刻讀拿得到新的、換幀重算；Catalog.Info（自訂）／CustomEntry／Replacements 跟著作廢
------------------------------------------------------------
do
    local DB = ns.DB
    local savedProfile, savedClass, savedSpec = ns.profile, ns.playerClass, ns.specID
    local clock = 500
    env.GetTime = function() return clock end
    ns.playerClass = "PALADIN"
    ns.specID = 65
    local sp = { order = {}, groupOf = {}, hidden = {}, overrides = {} }
    ns.profile = {
        bars = {
            essential = { source = "essential", kind = "icons" },
            utility   = { source = "utility", kind = "icons" },
            buffs     = { source = "buffs", kind = "icons" },
            buffbars  = { source = "buffbars", kind = "bars" },
            g9        = { source = "custom", kind = "icons" },
        },
        spells = { [65] = sp },
    }
    layoutString = "1|B64main"
    C.Refresh("memo")

    local function Changes(name, fn)
        local before = DB.customGen
        local r = fn()
        check("customGen 變了：" .. name, DB.customGen ~= before, "還是 " .. tostring(before))
        return r
    end

    -- EffectiveCustom：同幀同 gen ⇒ 同一張
    local e1 = DB.EffectiveCustom()
    check("同幀同 gen：同一張表", DB.EffectiveCustom() == e1)
    clock = clock + 1
    check("換幀：重算（新表）", DB.EffectiveCustom() ~= e1)

    -- 同一幀寫完立刻讀：拿得到新的（作廢點在寫入出口）
    local e2 = DB.EffectiveCustom()
    local cid = Changes("AddCustom（CustomList(true)）", function()
        return DB.AddCustom({ kind = "spell", spellID = 9300, bar = "essential" })
    end)
    local e3 = DB.EffectiveCustom()
    check("同幀寫完立刻讀：新表", e3 ~= e2)
    eq("同幀寫完立刻讀：新的那筆在", e3[#e3] and e3[#e3].id, "c:" .. tostring(cid))
    local info = C.Info("c:1")
    check("Info：同幀同 gen 回同一張", info ~= nil and C.Info("c:1") == info)
    eq("CustomEntry：查得到", (C.CustomEntry("c:1") or {}).spellID, 9300)

    local wid = Changes("AddCustomTo 職業層（ScopeList(true)）", function()
        return DB.AddCustomTo("class", { kind = "spell", spellID = 9400, bar = "essential" })
    end)
    eq("CustomEntry：同幀新增的寬層查得到", (C.CustomEntry(wid) or {}).spellID, 9400)
    Changes("AddCustomTo 戰隊層", function() DB.AddCustomTo("shared", { kind = "aura", spellID = 8100, bar = "buffs" }) end)
    Changes("SetCustomBar", function() DB.SetCustomBar("c:1", "g9") end)
    eq("Info：同幀改了條 ⇒ 讀得到新的條", C.Info("c:1") and C.Info("c:1").bar, "g9")
    local moved = Changes("MoveCustomScope", function() return DB.MoveCustomScope(wid, "shared") end)
    check("MoveCustomScope 成功", moved ~= nil)
    eq("CustomEntry：搬走的舊 id 查不到", C.CustomEntry(wid), nil)
    Changes("CopyCustomEntry", function() DB.CopyCustomEntry("c:1", 66) end)
    Changes("RemoveCustom（專精層）", function() DB.RemoveCustom("c:1") end)
    eq("CustomEntry：同幀刪掉 ⇒ 查不到", C.CustomEntry("c:1"), nil)
    Changes("RemoveCustom（寬層）", function() DB.RemoveCustom(moved) end)
    Changes("DeleteBar（自訂項目回家）", function() DB.DeleteBar("g9") end)
    Changes("TouchCustom（設定頁直接改欄位）", function() DB.TouchCustom() end)

    -- 只讀不動世代
    local g = DB.customGen
    DB.EffectiveCustom(); DB.CustomList(false); DB.ScopeList("class", false); DB.CustomEntry("w:1"); C.Info("w:1")
    eq("只讀不動 customGen", DB.customGen, g)

    -- Replacements：同幀同鍵 ⇒ 同一張；覆寫寫入、hidden 寫入（SpecSpells(true)）、收養 ⇒ 同幀就作廢
    sp = ns.profile.spells[65]
    local a1 = C.Replacements()
    check("Replacements：同幀同鍵 ⇒ 同一張", C.Replacements() == a1)
    DB.SetOverride(102, "replaceWith", 301)
    eq("Replacements：同幀寫覆寫 ⇒ 立刻成立", C.ReplaceTarget(102), 301)
    DB.SpecSpells(true).hidden[102] = true
    eq("Replacements：同幀寫 hidden ⇒ 立刻不成立", C.ReplaceTarget(102), nil)
    DB.SpecSpells(true).hidden[102] = nil
    eq("Replacements：同幀拿掉 hidden ⇒ 回來", C.ReplaceTarget(102), 301)
    local bg = C.buildGen
    C.Adopt({ essential = { 777 } })
    check("Adopt 收養 ⇒ buildGen 變", C.buildGen ~= bg)
    local a2 = C.Replacements()
    clock = clock + 1
    check("Replacements：換幀 ⇒ 新表", C.Replacements() ~= a2)

    -- 換專精、換設定檔：鍵裡有專精／設定檔
    local e4 = DB.EffectiveCustom()
    ns.specID = 66
    check("EffectiveCustom：換專精 ⇒ 新表", DB.EffectiveCustom() ~= e4)
    ns.specID = 65

    ns.profile, ns.playerClass, ns.specID = savedProfile, savedClass, savedSpec
    env.GetTime = nil
    C.Refresh("memo-done")
end

------------------------------------------------------------
-- 格數上限＋溢出（Core/Overflow.lua）：C.Bar 套溢出、withHidden 只回 base、GroupTargets、
-- 接收條算「有光環格」、佔位判斷、memo 的鍵
------------------------------------------------------------
do
    LoadInto(here .. "/../Core/Overflow.lua")
    local function keys(t)
        local out = {}
        for k in pairs(t) do out[#out + 1] = k end
        table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
        return out
    end
    local savedProfile, savedSpec = ns.profile, ns.specID
    layoutString = "1|B64main"
    C.Refresh("overflow")
    ns.specID = 65
    -- 核心 {102, 701, 202}、輔助 {201, 101}、增益圖示 {301, 302}、增益長條 {401}
    local sp = { order = {}, groupOf = {}, hidden = {}, overrides = {} }
    local function Icons(src, max, to)
        return { source = src, kind = "icons", layout = { maxIcons = max, overflowTo = to } }
    end
    ns.profile = {
        barOrder = { "essential", "utility", "buffs", "buffbars", "g1" },
        bars = {
            essential = Icons("essential", 0, false),
            utility   = Icons("utility", 0, false),
            buffs     = Icons("buffs", 0, false),
            buffbars  = { source = "buffbars", kind = "bars", layout = {} },
            g1        = Icons("custom", 0, false),
        },
        spells = { [65] = sp },
    }
    eqList("沒設 ⇒ 核心照舊", C.Bar("essential"), { 102, 701, 202 })
    eq("沒設 ⇒ Overflow() nil", C.Overflow(), nil)
    eq("沒設 ⇒ OverflowPairs nil", C.OverflowPairs(), nil)

    ns.profile.bars.essential.layout.maxIcons = 2
    eqList("有上限沒目標 ⇒ 不截斷", C.Bar("essential"), { 102, 701, 202 })
    ns.profile.bars.essential.layout.overflowTo = "utility"
    eqList("核心留兩顆", C.Bar("essential"), { 102, 701 })
    eqList("輔助尾端接溢來的", C.Bar("utility"), { 201, 101, 202 })
    eqList("BarBase：核心照舊", C.BarBase("essential"), { 102, 701, 202 })
    do
        local vis, hid = C.Bar("essential", true)
        eqList("withHidden 只回 base（設定頁自己畫溢出；沒學會的 103 也列、不算顆數）", vis, { 103, 102, 701, 202 })
        eqList("withHidden 第二張照舊", hid, {})
        local u = C.Bar("utility", true)
        eqList("withHidden：接收條不含溢來的", u, { 201, 101 })
    end
    local b1 = C.Bar("utility")
    b1[1] = "x"
    eqList("C.Bar 回的是複本", C.Bar("utility"), { 201, 101, 202 })
    eq("不帶 withHidden 回兩個值", select("#", C.Bar("utility")), 2)
    -- 順序覆寫：溢出的是 order 後的最後幾顆
    sp.order.essential = { 202, 102, 701 }
    eqList("order：核心留 order 的前兩顆", C.Bar("essential"), { 202, 102 })
    eqList("order：溢出的是 701", C.Bar("utility"), { 201, 101, 701 })
    sp.order.essential = nil
    -- 被移除的不算顆數
    sp.hidden[701] = true
    eqList("hidden 的不算：剛好兩顆", C.Bar("essential"), { 102, 202 })
    eqList("hidden 的不算：沒有溢出", C.Bar("utility"), { 201, 101 })
    sp.hidden[701] = nil

    -- 佔位判斷（Bars 交進來）：202 沒框 ⇒ 不佔位 ⇒ 留在核心
    C.SetOccupancy(function(_, id) return id ~= 701 end, {})
    eqList("occ：不佔位的不算、不搬", C.Bar("essential"), { 102, 701, 202 })
    eqList("occ：輔助照舊", C.Bar("utility"), { 201, 101 })
    C.SetOccupancy(nil, nil)

    -- 以增益取代：A 溢出去之後 B 照樣從每一條拿掉（Replacements 看 placed，不看條）
    sp.overrides[202] = { replaceWith = 301 }
    eq("取代：A 溢到輔助也成立", C.ReplaceTarget(202), 301)
    eqList("取代：B 照樣從增益圖示拿掉", C.Bar("buffs"), { 302 })
    eqList("取代：A 在接收條上", C.Bar("utility"), { 201, 101, 202 })
    sp.overrides[202] = nil

    -- 成立條件不成立 ⇒ 整條照舊
    ns.profile.bars.utility.layout.maxIcons = 1
    eqList("目標自己有上限 ⇒ 不截斷", C.Bar("essential"), { 102, 701, 202 })
    ns.profile.bars.utility.layout.maxIcons = 0
    ns.profile.bars.essential.layout.overflowTo = "buffbars"
    eqList("目標是長條類 ⇒ 不截斷", C.Bar("essential"), { 102, 701, 202 })
    ns.profile.bars.essential.layout.overflowTo = "nope"
    eqList("目標不存在 ⇒ 不截斷", C.Bar("essential"), { 102, 701, 202 })

    -- GroupTargets：來源條受影響 ⇒ 接收條也算
    ns.profile.bars.essential.layout.overflowTo = "g1"
    eqList("溢到群組：群組尾端", C.Bar("g1"), { 202 })
    eqList("GroupTargets：核心檢視器有動靜 ⇒ 接收條", keys(C.GroupTargets("essential")), { "g1" })
    eqList("GroupTargets：別條檢視器不算", keys(C.GroupTargets("utility")), {})
    eqList("GroupTargets：傳進來的表裡已經有來源條（認領）也算",
        keys(C.GroupTargets("buffs", { essential = true })), { "essential", "g1" })
    eqList("GroupTargets：接收條的動靜不牽動來源條", keys(C.GroupTargets("g1")), {})
    -- 以增益取代＋溢出：B 在增益圖示 ⇒ A 所在的條（核心）⇒ 接著接收條
    sp.overrides[202] = { replaceWith = 301 }
    eqList("GroupTargets：取代那一段算到核心 ⇒ 溢出那一段再算到群組", keys(C.GroupTargets("buffs")), { "essential", "g1" })
    sp.overrides[202] = nil

    -- 接收條算「有光環格」（固定格位強制、不能跟著游標）：成立的來源條上有光環格才算
    local savedEff = ns.DB.EffectiveCustom
    ns.DB.EffectiveCustom = function()
        return { { id = "c:1", entry = { kind = "aura", spellID = 1, bar = "essential" } } }
    end
    eq("BarHasAuraSlot：來源條自己", C.BarHasAuraSlot("essential"), true)
    eq("BarHasAuraSlot：接收條也算", C.BarHasAuraSlot("g1"), true)
    eq("BarHasAuraSlot：無關的條", C.BarHasAuraSlot("utility"), false)
    ns.profile.bars.essential.layout.maxIcons = 0
    eq("BarHasAuraSlot：溢出不成立 ⇒ 接收條不算", C.BarHasAuraSlot("g1"), false)
    ns.profile.bars.essential.layout.maxIcons = 2
    ns.DB.EffectiveCustom = savedEff

    -- memo：同幀同鍵回同一份；Bars.flushes、occ 代號、設定檔換了就重算
    local clock = 900
    env.GetTime = function() return clock end
    local savedBars = ns.Bars
    ns.Bars = { flushes = 1 }
    local r1 = C.Overflow()
    check("memo：同幀同鍵同一份", r1 ~= nil and C.Overflow() == r1)
    ns.Bars.flushes = 2
    local r2 = C.Overflow()
    check("memo：flushes 變了 ⇒ 重算", r2 ~= r1)
    C.SetOccupancy(function() return true end, {})
    check("memo：occ 代號換了 ⇒ 重算", C.Overflow() ~= r2)
    local r3 = C.Overflow()
    ns.DB.SpecSpells(true).hidden[701] = true
    check("memo：hidden 寫入（overrideGen）⇒ 同幀重算", C.Overflow() ~= r3)
    eqList("memo：同幀寫 hidden 立刻反映", C.Bar("essential"), { 102, 202 })
    ns.DB.SpecSpells(true).hidden[701] = nil
    local r4 = C.Overflow()
    clock = clock + 1
    check("memo：換幀 ⇒ 重算", C.Overflow() ~= r4)
    C.SetOccupancy(nil, nil)
    env.GetTime = nil
    ns.Bars = savedBars

    -- BarKeys：barOrder 在前、其他照字母
    ns.profile.bars.z9 = Icons("custom", 0, false)
    ns.profile.bars.a1 = Icons("custom", 0, false)
    eqList("BarKeys", C.BarKeys(), { "essential", "utility", "buffs", "buffbars", "g1", "a1", "z9" })

    ns.profile, ns.specID = savedProfile, savedSpec
    C.Refresh("overflow-done")
end

------------------------------------------------------------
-- 名字／圖示走 overrideTooltipSpellID（暴雪設定面板的靜態路徑）
------------------------------------------------------------
do
    infos[301].overrideTooltipSpellID = 9999
    C.Refresh("tooltip-name")
    eq("名字：tooltip 法術優先", C.Info(301).name, "法術9999")
    eq("法術 id 照舊", C.Info(301).spellID, 3010)
    infos[301].overrideTooltipSpellID = nil
    C.Refresh("tooltip-name-done")
    eq("沒有 tooltip 法術 ⇒ 照舊用 spellID", C.Info(301).name, "法術3010")
end

------------------------------------------------------------
-- 裝備欄的增益法術（C.SlotBuffIDs）：EquipSlotTracked 的 linkedSpellIDs、第幾個增益、退回使用效果、快取作廢
------------------------------------------------------------
do
    -- 純函式
    local INF = {
        { equipSlot = 13, buffSlot = 2, linkedSpellIDs = { 1305376 } },
        { equipSlot = 13, buffSlot = 1, linkedSpellIDs = { 1297761, 1297762 } },
        { equipSlot = 14, buffSlot = 1, linkedSpellIDs = {} },
        { equipSlot = 13, buffSlot = 3, linkedSpellIDs = { 1297761 } },      -- 跟第 1 個重複的 ID
    }
    eqList("From：第 1 個", (C.SlotBuffIDsFrom(INF, 13, 1, 5)), { 1297761, 1297762 })
    eqList("From：第 2 個", (C.SlotBuffIDsFrom(INF, 13, 2, 5)), { 1305376 })
    eqList("From：nil ＝ 全部照 buffSlot 排、去重", (C.SlotBuffIDsFrom(INF, 13, nil, 5)), { 1297761, 1297762, 1305376 })
    eqList("From：第 4 個（沒有）不退使用效果", (C.SlotBuffIDsFrom(INF, 13, 4, 5)), {})
    eqList("From：linkedSpellIDs 空 ⇒ 第 1 個退使用效果", (C.SlotBuffIDsFrom(INF, 14, 1, 77)), { 77 })
    eqList("From：linkedSpellIDs 空 ⇒ nil 也退", (C.SlotBuffIDsFrom(INF, 14, nil, 77)), { 77 })
    eqList("From：第 2 個不退", (C.SlotBuffIDsFrom(INF, 14, 2, 77)), {})
    eqList("From：沒有使用效果 ⇒ 空", (C.SlotBuffIDsFrom(INF, 14, 1, nil)), {})
    eq("From：簽章是排序後串起來", select(2, C.SlotBuffIDsFrom(INF, 13, nil, 5)), "1297761,1297762,1305376")
    eq("From：空的簽章", select(2, C.SlotBuffIDsFrom(INF, 14, 2, nil)), "")
    eqList("From：buffSlot 壞值當第 1 個", (C.SlotBuffIDsFrom({ { equipSlot = 13, buffSlot = "x", linkedSpellIDs = { 9 } } }, 13, 1)), { 9 })
    eqList("From：壞的 ID 跳過", (C.SlotBuffIDsFrom({ { equipSlot = 13, buffSlot = 1, linkedSpellIDs = { 0, -1, 2.5, "9", 10 } } }, 13, 1)), { 10 })
    eqList("IndicesFrom：解得出的那幾個（排序）", C.SlotBuffIndicesFrom(INF, 13, 5), { 1, 2, 3 })
    eqList("IndicesFrom：都空 ⇒ 有使用效果就一個", C.SlotBuffIndicesFrom(INF, 14, 77), { 1 })
    eqList("IndicesFrom：都空也沒使用效果 ⇒ 零個", C.SlotBuffIndicesFrom(INF, 14, nil), {})

    -- 接上 API：EquipSlotTracked（類別 8）兩筆給槽 13、一筆空的給槽 14
    def(801, 8, { equipSlot = 13, buffSlot = 1, linkedSpellIDs = { 1297761 } })
    def(802, 8, { equipSlot = 13, buffSlot = 2, linkedSpellIDs = { 1305376 } })
    def(803, 8, { equipSlot = 14, buffSlot = 1, linkedSpellIDs = {} })
    sets[8] = { 801, 802, 803 }
    local equipped = { [13] = 270175 }
    local itemSpell = { [270175] = 1297761, [280000] = 1400000 }
    local savedInv, savedItem = env.GetInventoryItemID, env.C_Item
    local spellCalls = 0
    env.GetInventoryItemID = function(_, slot) return equipped[slot] end
    env.C_Item = { GetItemSpell = function(id)
        spellCalls = spellCalls + 1
        local s = itemSpell[id]
        if s then return "使用效果", s end
    end }
    C.InvalidateSlotBuffs()
    eqList("SlotBuffIDs：第 1 個", (C.SlotBuffIDs(13, 1)), { 1297761 })
    eqList("SlotBuffIDs：第 2 個", (C.SlotBuffIDs(13, 2)), { 1305376 })
    eqList("SlotBuffIDs：nil 全部", (C.SlotBuffIDs(13)), { 1297761, 1305376 })
    eq("SlotBuffIDs：簽章", select(2, C.SlotBuffIDs(13)), "1297761,1305376")
    eqList("SlotBuffIndices：槽 13 兩個", C.SlotBuffIndices(13), { 1, 2 })
    eqList("SlotBuffIDs：槽 14 沒東西 ⇒ 空", (C.SlotBuffIDs(14, 1)), {})
    eqList("SlotBuffIndices：槽 14 沒東西 ⇒ 零個", C.SlotBuffIndices(14), {})
    eqList("SlotBuffIDs：不收的欄位 ⇒ 空", (C.SlotBuffIDs(4, 1)), {})
    eqList("SlotBuffIDs：buffIndex 壞值 ⇒ 空", (C.SlotBuffIDs(13, 0)), {})
    -- 槽 14 裝上去：linkedSpellIDs 空 ⇒ 第 1 個退使用效果
    equipped[14] = 280000
    eqList("SlotBuffIDs：沒作廢也照問（空格不快取）", (C.SlotBuffIDs(14, 1)), { 1400000 })
    eqList("SlotBuffIDs：第 2 個不退", (C.SlotBuffIDs(14, 2)), {})
    -- 快取：同一個 key 不重掃、不重問
    local n0 = spellCalls
    C.SlotBuffIDs(13, 1); C.SlotBuffIDs(13, 1)
    eq("SlotBuffIDs：命中快取不再問 GetItemSpell", spellCalls, n0)
    -- 換飾品：暴雪那邊的增益換了 ⇒ 作廢前還是舊的、作廢後是新的
    infos[801].linkedSpellIDs = { 1500000 }
    eqList("作廢前：快取", (C.SlotBuffIDs(13, 1)), { 1297761 })
    C.InvalidateSlotBuffs()
    check("作廢：記下要重排", C.slotBuffStale == true)
    eqList("作廢後：新的增益", (C.SlotBuffIDs(13, 1)), { 1500000 })
    -- 冷卻格（使用效果）認的增益：暴雪 EquipSlotEssential（類別 7）那一筆沒有 ⇒ 退第 1 個；有就照它、不合併第 2 個
    eqList("SlotUseBuffIDs：沒有冷卻那一筆 ⇒ 第 1 個", (C.SlotUseBuffIDs(13)), { 1500000 })
    local savedSet7, savedInfo = sets[7], infos[7901]
    def(7901, 7, { equipSlot = 13, linkedSpellIDs = { 1600000 } })
    sets[7] = { 7901 }
    C.InvalidateSlotBuffs()
    eqList("SlotUseBuffIDs：照冷卻那一筆的 linkedSpellIDs", (C.SlotUseBuffIDs(13)), { 1600000 })
    eqList("SlotUseBuffIDs：槽 14 沒有那一筆 ⇒ 退使用效果", (C.SlotUseBuffIDs(14)), { 1400000 })
    eqList("SlotUseBuffIDs：不收的欄位 ⇒ 空", (C.SlotUseBuffIDs(4)), {})
    sets[7], infos[7901] = savedSet7, savedInfo
    C.InvalidateSlotBuffs()
    -- 秘密值（讀不到）的增益 ID 不收
    env.canaccessvalue = function(v) return v ~= 1305376 end
    C.InvalidateSlotBuffs()
    eqList("秘密值的增益 ID 不收 ⇒ 第 2 個空、不退使用效果", (C.SlotBuffIDs(13, 2)), {})
    env.canaccessvalue = function() return true end

    -- 觸發增益（SlotProcIDs）：全部增益扣掉使用效果那幾個；沒有使用效果（純被動）一個都不扣；判不出來 ⇒ 空
    eqList("SlotProcIDsFrom：使用效果＋兩個觸發 ⇒ 兩個觸發", (C.SlotProcIDsFrom({ 11, 22, 33 }, { 11 }, true)), { 22, 33 })
    eq("SlotProcIDsFrom：簽章", select(2, C.SlotProcIDsFrom({ 11, 33, 22 }, { 11 }, true)), "22,33")
    eqList("SlotProcIDsFrom：純被動兩個觸發 ⇒ 都不扣（use 退回的第 1 個也不扣）",
        (C.SlotProcIDsFrom({ 22, 33 }, { 22 }, false)), { 22, 33 })
    eqList("SlotProcIDsFrom：只有使用效果 ⇒ 空", (C.SlotProcIDsFrom({ 11 }, { 11 }, true)), {})
    eqList("SlotProcIDsFrom：判不出來 ⇒ 空", (C.SlotProcIDsFrom({ 11, 22 }, { 11 }, nil)), {})
    eqList("SlotProcIDsFrom：去重、壞值不收", (C.SlotProcIDsFrom({ 22, 22, 0, "x", 33 }, nil, true)), { 22, 33 })
    do
        -- 整合：槽 13 有使用效果（270175 → 1297761），暴雪冷卻那一筆認 1500000；增益 buffSlot 1／2／3
        -- 槽 14 純被動（290000 沒有使用法術），兩個觸發（buffSlot 1、2）
        local s8, s7, s7i = sets[8], sets[7], infos[7901]
        local i803 = infos[803]
        def(804, 8, { equipSlot = 13, buffSlot = 3, linkedSpellIDs = { 1700000 } })
        def(803, 8, { equipSlot = 14, buffSlot = 1, linkedSpellIDs = { 1800000 } })
        def(805, 8, { equipSlot = 14, buffSlot = 2, linkedSpellIDs = { 1900000 } })
        sets[8] = { 801, 802, 803, 804, 805 }
        def(7901, 7, { equipSlot = 13, linkedSpellIDs = { 1500000 } })
        sets[7] = { 7901 }
        local savedEq14 = equipped[14]
        equipped[14] = 290000
        local cachedOf = { [270175] = true, [290000] = true }
        local loads = 0
        env.C_Item.IsItemDataCachedByID = function(id) return cachedOf[id] end
        env.C_Item.RequestLoadItemDataByID = function() loads = loads + 1 end
        C.InvalidateSlotBuffs()
        eqList("SlotProcIDs：使用效果＋兩個觸發（buffSlot 2、3）⇒ 兩個觸發", (C.SlotProcIDs(13)), { 1305376, 1700000 })
        eqList("SlotProcIDs：純被動兩個觸發 ⇒ 兩個都收", (C.SlotProcIDs(14)), { 1800000, 1900000 })
        eqList("SlotProcIDs：不收的欄位 ⇒ 空", (C.SlotProcIDs(4)), {})
        -- 物品資料還沒到：不猜、不快取，要一次資料
        cachedOf[290000] = false
        C.InvalidateSlotBuffs()
        eqList("SlotProcIDs：資料沒到 ⇒ 空", (C.SlotProcIDs(14)), {})
        check("SlotProcIDs：資料沒到 ⇒ 要一次", loads >= 1)
        cachedOf[290000] = true
        eqList("SlotProcIDs：資料到了（沒快取空結果）", (C.SlotProcIDs(14)), { 1800000, 1900000 })
        -- 快取：作廢前不變、作廢後換新
        infos[805].linkedSpellIDs = { 1950000 }
        eqList("SlotProcIDs：作廢前是快取", (C.SlotProcIDs(14)), { 1800000, 1900000 })
        C.InvalidateSlotBuffs()
        eqList("SlotProcIDs：作廢後換新", (C.SlotProcIDs(14)), { 1800000, 1950000 })
        -- 判準：逐法術 procGlow、長條／圓環條不疊
        local savedSS, savedS, savedDB = ns.SpellSetting, ns.Setting, ns.DB
        local proc, kind, rings = true, "icons", false
        ns.SpellSetting = function(_, _, k) if k == "procGlow" then return proc end end
        ns.Setting = function(_, k) if k == "kind" then return kind end end
        ns.DB = setmetatable({ BarIsRings = function() return rings end }, { __index = savedDB })
        eqList("SlotProcOverlayIDs：開著 ⇒ 觸發增益", (C.SlotProcOverlayIDs("essential", "c:1", 13)), { 1305376, 1700000 })
        proc = false
        eq("SlotProcOverlayIDs：procGlow 關 ⇒ nil", C.SlotProcOverlayIDs("essential", "c:1", 13), nil)
        proc, kind = true, "bars"
        eq("SlotProcOverlayIDs：長條類 ⇒ nil", C.SlotProcOverlayIDs("essential", "c:1", 13), nil)
        kind, rings = "icons", true
        eq("SlotProcOverlayIDs：圓環條 ⇒ nil", C.SlotProcOverlayIDs("essential", "c:1", 13), nil)
        rings = false
        eq("SlotProcOverlayIDs：id nil ⇒ nil", C.SlotProcOverlayIDs("essential", nil, 13), nil)
        ns.SpellSetting, ns.Setting, ns.DB = savedSS, savedS, savedDB
        env.C_Item.IsItemDataCachedByID, env.C_Item.RequestLoadItemDataByID = nil, nil
        sets[8], sets[7], infos[7901], infos[803] = s8, s7, s7i, i803
        infos[804], infos[805] = nil, nil
        equipped[14] = savedEq14
        C.InvalidateSlotBuffs()
    end

    -- 自訂物品（藥水那類）的增益：常用預設認得的組照 AURAS 同 key＋使用法術；ITEM_NO_BUFF 的組沒有；其餘照使用法術
    local savedPresets = ns.Presets
    ns.Presets = {
        ITEMS = { { key = "dps", items = { 900001, 900002 } }, { key = "heal", items = { 900010 } } },
        AURAS = { { key = "dps", ids = { 1236616 } } },
        ITEM_NO_BUFF = { heal = true },
    }
    itemSpell[900001], itemSpell[900002], itemSpell[900010], itemSpell[900020] = 5001, 5001, 5010, 5020
    C.InvalidateSlotBuffs()
    eqList("ItemUseBuffIDs：預設組 ⇒ 登記的增益＋使用法術（去重）", (C.ItemUseBuffIDs({ 900001, 900002 })), { 1236616, 5001 })
    eq("ItemUseBuffIDs：簽章照數字排序", select(2, C.ItemUseBuffIDs({ 900001, 900002 })), "5001,1236616")
    eqList("ItemUseBuffIDs：替代品也認得那一組", (C.ItemUseBuffIDs({ 900002 })), { 1236616, 5001 })
    eqList("ItemUseBuffIDs：沒有增益的組 ⇒ 空", (C.ItemUseBuffIDs({ 900010 })), {})
    eqList("ItemUseBuffIDs：不在預設裡 ⇒ 使用法術", (C.ItemUseBuffIDs({ 900020 })), { 5020 })
    eqList("ItemUseBuffIDs：物品資料沒載入 ⇒ 空（不快取）", (C.ItemUseBuffIDs({ 900030 })), {})
    itemSpell[900030] = 5030
    eqList("ItemUseBuffIDs：載入後再問就有", (C.ItemUseBuffIDs({ 900030 })), { 5030 })
    eq("ItemOverlayIDs：不是物品 ⇒ nil", C.ItemOverlayIDs("essential", "c:1", { kind = "spell", spellID = 1 }), nil)
    eqList("ItemOverlayIDs：主＋替代合併", (C.ItemOverlayIDs("essential", "c:1", { kind = "item", itemID = 900001, alts = { 900002 } })),
        { 1236616, 5001 })
    eq("ItemOverlayIDs：治療那組 ⇒ nil（不疊、不強制固定格位）", C.ItemOverlayIDs("essential", "c:1", { kind = "item", itemID = 900010 }), nil)
    ns.Presets = savedPresets

    sets[8] = {}
    infos[801], infos[802], infos[803] = nil, nil, nil
    env.GetInventoryItemID, env.C_Item = savedInv, savedItem
    C.InvalidateSlotBuffs()
    C.slotBuffStale = false
end

------------------------------------------------------------
-- 沒學會的（天賦沒點）：畫面上不收、設定頁照樣列在它的位置；拖曳寫回不丟（C.MergeOrder）；
-- 收養換了條的跟著搬（2026-10-21 回報：治療武僧團隊本青龍、傳奇鑰石朱鶴，切天賦後新出的排到最後）
------------------------------------------------------------
do
    -- MergeOrder 純邏輯
    eqList("MergeOrder：沒有舊的", C.MergeOrder(nil, { 2, 1 }), { 2, 1 })
    eqList("MergeOrder：這次沒列到的錨在舊鄰居後面、前面沒鄰居放最前", C.MergeOrder({ 9, 1, 8, 2 }, { 2, 1 }), { 9, 2, 1, 8 })
    eqList("MergeOrder：自訂項目的字串 id 一樣留", C.MergeOrder({ "c:1", 5, "w:3" }, { 5 }), { "c:1", 5, "w:3" })
    eqList("MergeOrder：壞資料跳過", C.MergeOrder({ false, 3, {} }, { 1 }), { 3, 1 })
    eqList("MergeOrder：新的重複只收一次", C.MergeOrder(nil, { 1, 1, 2 }), { 1, 2 })

    local savedProfile, savedSpec = ns.profile, ns.specID
    layoutString = "1|B64main"
    C.Refresh("unlearned")
    ns.specID = 65
    eqList("allLists：核心含沒學會的 103（照完整順序）", C.allLists.essential, { 103, 102, 701, 202 })
    eqList("lists：核心照舊不含 103", C.lists.essential, { 102, 701, 202 })
    check("Unlearned：沒學會的暴雪法術", C.Unlearned(103))
    check("Unlearned：學了的不算", not C.Unlearned(102))
    check("Unlearned：候選池的不算（不在任何一條）", not C.Unlearned(501))
    check("Unlearned：自訂項目不算", not C.Unlearned("c:1"))
    check("Unlearned：不認得的 id 不算", not C.Unlearned(424242))

    local sp = { order = {}, groupOf = {}, hidden = {}, overrides = {} }
    ns.profile = {
        barOrder = { "essential", "utility", "g1" },
        bars = {
            essential = { source = "essential", kind = "icons", layout = {} },
            utility   = { source = "utility", kind = "icons", layout = {} },
            g1        = { source = "custom", kind = "icons", layout = {} },
        },
        spells = { [65] = sp },
    }
    eqList("正式清單：沒學會的不收", C.Bar("essential"), { 102, 701, 202 })
    local vis, hid = C.Bar("essential", true)
    eqList("設定頁：沒學會的照完整順序列在它的位置", vis, { 103, 102, 701, 202 })
    eqList("設定頁：不進被移除那張", hid, {})

    -- 天賦 A（103 沒點）：玩家在設定頁把 202 拖到最前面（預覽寫回的是設定頁那份，灰格 103 也在）
    sp.order.essential = C.MergeOrder(sp.order.essential, { 202, 103, 102, 701 })
    eqList("天賦 A：正式清單照 order、103 照舊不收", C.Bar("essential"), { 202, 102, 701 })
    -- 換天賦 B（103 點了、102 沒點）：103 出現在排好的位置，不是最後
    infos[103].isKnown, infos[102].isKnown = true, false
    C.Refresh("unlearned-swap-b")
    eqList("天賦 B：103 出現在排好的位置", C.Bar("essential"), { 202, 103, 701 })
    vis = C.Bar("essential", true)
    eqList("天賦 B：設定頁 102 變灰格、留在原位", vis, { 202, 103, 102, 701 })
    check("天賦 B：102 是灰格", C.Unlearned(102) and not C.Unlearned(103))
    -- 天賦 B 底下把灰格 102 拖到最前面（不用切回 A 也排得到）
    sp.order.essential = C.MergeOrder(sp.order.essential, { 102, 202, 103, 701 })
    infos[103].isKnown, infos[102].isKnown = false, true
    C.Refresh("unlearned-swap-a")
    eqList("切回天賦 A：102 在排好的最前面", C.Bar("essential"), { 102, 202, 701 })
    -- 預覽沒列到的（例如被拉去群組的）寫回時不丟：拉去 g1 再拉回來，位置還在
    sp.groupOf[102] = "g1"
    eqList("拉去 g1：核心設定頁不列 102", (C.Bar("essential", true)), { 202, 103, 701 })
    sp.order.essential = C.MergeOrder(sp.order.essential, { 202, 701, 103 })
    sp.groupOf[102] = nil
    eqList("拉回來：102 錨在舊鄰居（最前面）", C.Bar("essential"), { 102, 202, 701 })
    -- 自訂群組的設定頁也列拉進來的沒學會的
    sp.groupOf[103] = "g1"
    eqList("自訂群組：正式清單不收沒學會的", C.Bar("g1"), {})
    eqList("自訂群組：設定頁照樣列", (C.Bar("g1", true)), { 103 })
    sp.groupOf[103] = nil

    -- 收養：暴雪說沒學會、卻正在顯示 ⇒ 收養，不算灰格，設定頁不重複列
    eq("收養沒學會的 103", C.Adopt({ essential = { 103 } }), 1)
    check("收養過的不算灰格", not C.Unlearned(103))
    local n = 0
    for _, id in ipairs(C.allLists.essential) do if id == 103 then n = n + 1 end end
    eq("收養：設定頁那份不重複", n, 1)
    -- 收養換了條：輔助上沒學會的 201 被暴雪顯示在核心 ⇒ 設定頁那份從輔助搬到核心
    infos[201].isKnown = false
    C.Refresh("unlearned-adopt-move")
    eqList("allLists：輔助含沒學會的 201", C.allLists.utility, { 201, 101 })
    eq("收養 201 到核心", C.Adopt({ essential = { 201 } }), 1)
    eqList("收養換條：輔助那份拿掉", C.allLists.utility, { 101 })
    eqList("收養換條：核心那份接在後", C.allLists.essential, { 103, 102, 701, 202, 201 })
    eqList("收養換條：輔助設定頁不再列 201", (C.Bar("utility", true)), { 101 })

    infos[201].isKnown, infos[102].isKnown, infos[103].isKnown = true, true, false
    ns.profile, ns.specID = savedProfile, savedSpec
    C.Refresh("unlearned-done")
end

------------------------------------------------------------
-- 順序保護：暴雪換專精時自己把存檔順序洗成預設，記住的不跟
------------------------------------------------------------
do
    -- 純邏輯
    local st = {}
    local out, kept = C.GuardOrder(st, 7, { 1, 2, 3 }, false, true)
    eqList("Guard：第一次 ⇒ 照收", out, { 1, 2, 3 })
    eq("Guard：第一次 ⇒ 沒沿用", kept, false)
    eq("Guard：記下 seen", st.seen, "1,2,3")
    out, kept = C.GuardOrder(st, 7, { 1, 2, 3, 4 }, false, false)
    eqList("Guard：只接新的在後面 ⇒ 照收", out, { 1, 2, 3, 4 })
    eq("Guard：只接新的 ⇒ 沒沿用", kept, false)
    local missing, reordered
    out, kept, missing, reordered = C.GuardOrder(st, 7, { 3, 1, 2, 4 }, false, false)
    eqList("Guard：面板外先後變了 ⇒ 沿用記住的", out, { 1, 2, 3, 4 })
    eq("Guard：先後變了 ⇒ 沿用中", kept, true)
    eq("Guard：先後變了 ⇒ 少 0 個", missing, 0)
    eq("Guard：先後變了 ⇒ reordered", reordered, true)
    out, kept = C.GuardOrder(st, 7, { 3, 1, 2, 4 }, false, false)
    eqList("Guard：同一份再看一次 ⇒ 繼續沿用", out, { 1, 2, 3, 4 })
    eq("Guard：同一份再看一次 ⇒ kept", kept, true)
    out, kept = C.GuardOrder(st, 7, { 1, 2, 3, 4, 5 }, false, false)
    eqList("Guard：暴雪那份跟記住的對上了（只多接一個）⇒ 改回照收", out, { 1, 2, 3, 4, 5 })
    eq("Guard：對上了 ⇒ 清掉 keep", st.keep, nil)
    out, kept = C.GuardOrder(st, 7, { 5, 9 }, false, false)
    eqList("Guard：少了 id（被另一個專精的集合洗過）⇒ 沿用", out, { 1, 2, 3, 4, 5 })
    out, kept = C.GuardOrder(st, 7, { 5, 9, 1, 2, 3, 4 }, false, true)
    eqList("Guard：第一次看、只差先後，但正在沿用 ⇒ 不收", out, { 1, 2, 3, 4, 5 })
    out, kept = C.GuardOrder(st, 7, { 4, 3, 2, 1, 5 }, true, false)
    eqList("Guard：面板拖過 ⇒ 照收", out, { 4, 3, 2, 1, 5 })
    eq("Guard：面板拖過 ⇒ 沒沿用", kept, false)
    out, kept = C.GuardOrder(st, 7, { 5, 4, 3, 2, 1 }, false, true)
    eqList("Guard：第一次看、只差先後、沒在沿用 ⇒ 照收（別台電腦排過）", out, { 5, 4, 3, 2, 1 })
    out, kept = C.GuardOrder(st, 7, { 1, 2, 5 }, false, true)
    eqList("Guard：第一次看但少了 id ⇒ 不收", out, { 5, 4, 3, 2, 1 })
    out, kept = C.GuardOrder(st, 8, { 2, 1 }, false, false)
    eqList("Guard：換了版面 ⇒ 照收、重新記", out, { 2, 1 })
    eq("Guard：換了版面 ⇒ 清掉 keep", st.keep, nil)
    eq("Guard：換了版面 ⇒ 記 layoutID", st.layout, 8)

    -- 整條路：復仇 → 被系統換成噬滅 → 換回復仇（2026-10-20 回報）
    -- 玩家排的：102 在 101 前面、302 在 301 前面（暴雪預設是 101,102,103／301,302）
    fixtures.vGood = { [1] = 5, [2] = { [21] = 7 }, [3] = { [21] = { [7] = {
        [1] = { 102, 101, 103, 201, 202, 302, 301, 401, 501, 601, 701 } } } } }
    -- 換回來那一刻暴雪拿另一個專精的集合對：只剩共用的 501、601，接上那個專精的 id
    fixtures.vWashed1 = { [1] = 5, [2] = { [21] = 7 }, [3] = { [21] = { [7] = {
        [1] = { 501, 601, 9001, 9002 } } } } }
    -- 集合恢復之後再對一次：另一個專精的刪掉、本專精的照預設順序接回來
    fixtures.vWashed2 = { [1] = 5, [2] = { [21] = 7 }, [3] = { [21] = { [7] = {
        [1] = { 501, 601, 101, 102, 103, 201, 202, 301, 302, 401, 701 } } } } }
    -- 玩家在面板裡重排
    fixtures.vPanel = { [1] = 5, [2] = { [21] = 7 }, [3] = { [21] = { [7] = {
        [1] = { 101, 102, 103, 201, 202, 301, 302, 401, 501, 601, 701 } } } } }

    local savedSV, savedUnitName, savedRealm = env.MiliUI_CooldownManager_DB, env.UnitName, env.GetRealmName
    env.MiliUI_CooldownManager_DB = { layoutGuard = {} }
    env.UnitName = function() return "米利" end
    env.GetRealmName = function() return "語風" end
    local savedProfile = ns.profile
    ns.profile = nil
    env.GetSpecialization = function() return 1 end
    ns.specIndex = 1

    layoutString = "1|B64vGood"
    C.Refresh("guard")
    eq("整條：記住玩家排的", C.source, "layout")
    eqList("整條：核心照玩家排的", C.lists.essential, { 102, 101 })
    eqList("整條：增益照玩家排的", C.lists.buffs, { 302, 301 })
    local rec = env.MiliUI_CooldownManager_DB.layoutGuard["米利 - 語風"]
    check("整條：記在角色＋specTag 底下", type(rec) == "table" and type(rec[21]) == "table")

    layoutString = "1|B64vWashed1"
    C.Refresh("guard-washed1")
    eq("整條：洗到一半 ⇒ 沿用", C.source, "layout:kept")
    eqList("整條：洗到一半 ⇒ 核心不變", C.lists.essential, { 102, 101 })
    eq("整條：debug 記錄少了幾個", C.guard and C.guard.missing, 9)

    layoutString = "1|B64vWashed2"
    C.Refresh("guard-washed2")
    eq("整條：洗成預設 ⇒ 沿用", C.source, "layout:kept")
    eqList("整條：洗成預設 ⇒ 核心不變", C.lists.essential, { 102, 101 })
    eqList("整條：洗成預設 ⇒ 增益不變", C.lists.buffs, { 302, 301 })
    eq("整條：面板會看到不一樣的 ⇒ GuardDiverged", C.GuardDiverged(), true)

    -- 重載：這次登入第一次看，暴雪那份跟上次看到的一樣 ⇒ 繼續沿用
    LoadInto(PATH)
    C = ns.Catalog
    local printed = {}
    local savedPrint, savedL = ns.Print, ns.L
    ns.Print = function(msg) printed[#printed + 1] = msg end
    ns.L = setmetatable({}, { __index = function(_, k) return k end })
    C.Init()
    eq("重載：繼續沿用", C.source, "layout:kept")
    eqList("重載：核心照記住的", C.lists.essential, { 102, 101 })

    -- 打開面板：提示一次（面板裡看到的是洗過的）；同一次登入不再提示
    callbacks["CooldownViewerSettings.OnShow"]()
    eq("面板：提示一次", #printed, 1)
    callbacks["CooldownViewerSettings.OnHide"]()
    eq("面板：沒拖、字串沒變 ⇒ 繼續沿用", C.source, "layout:kept")
    callbacks["CooldownViewerSettings.OnShow"]()
    eq("面板：同一次登入不再提示", #printed, 1)

    -- 面板裡拖過 ⇒ 關掉時照收面板的順序
    check("面板：BeginOrderChange 掛上", type(callbacks["CooldownViewerSettings.BeginOrderChange"]) == "function")
    callbacks["CooldownViewerSettings.BeginOrderChange"]()
    layoutString = "1|B64vPanel"
    callbacks["CooldownViewerSettings.OnHide"]()
    eq("面板拖過：改用暴雪的", C.source, "layout")
    eqList("面板拖過：核心照面板", C.lists.essential, { 101, 102 })
    eqList("面板拖過：增益照面板", C.lists.buffs, { 301, 302 })
    eq("面板拖過：沒在沿用 ⇒ 不分歧", C.GuardDiverged(), false)

    -- 旗標用過就清：之後面板外的先後變動又不信
    layoutString = "1|B64vGood"
    C.Refresh("guard-after-panel")
    eq("面板關掉之後：面板外重排 ⇒ 沿用", C.source, "layout:kept")
    eqList("面板關掉之後：核心照面板排的", C.lists.essential, { 101, 102 })

    ns.Print, ns.L = savedPrint, savedL
    ns.profile = savedProfile
    env.MiliUI_CooldownManager_DB, env.UnitName, env.GetRealmName = savedSV, savedUnitName, savedRealm
end

print(("Catalog_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
