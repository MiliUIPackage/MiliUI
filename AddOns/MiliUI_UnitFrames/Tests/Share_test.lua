------------------------------------------------------------
-- 設定檔匯出匯入（Options/Tab_Share.lua 的 Share.Export／Decode／Import）的離線測試
-- （不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/Share_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 匯入之後馬上 ReloadUI，字串有問題的話錯誤要等下次開面板／登入才炸，那時已經沒有回頭路。這裡守的是：
--   1. 來回：匯出再解碼，global／units 逐鍵相同（含 styleBase、styleOpts 這種樣式欄位）
--   2. 驗證：每一種壞字串各自回 nil＋錯誤訊息，不拋錯
--   3. Import：只留預設值裡存在的單位鍵、舊字串補遷移、不動帳號層的 schemaVersion 與別份設定檔、
--      寫進目前角色指到的那份
-- 離線沒有 C_EncodingUtil：放一組可逆的假實作（序列化＝Lua 原始碼、壓縮＝反轉加標頭、base64＝十六進位），
-- 只驗 Tab_Share 自己的流程與驗證，不驗暴雪的 CBOR／壓縮。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns, G = Env.Load(here .. "/..", { after = { "Options/Tab_Share.lua" } })
local Share, DB = ns.Share, ns.DB
local DeepCopy, Diff = Env.DeepCopy, Env.Diff

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function head(list)
    local out = {}
    for i = 1, math.min(#list, 5) do out[#out + 1] = list[i] end
    return table.concat(out, "；") .. (#list > 5 and ("…共 " .. #list .. " 筆") or "")
end

------------------------------------------------------------
-- 假 C_EncodingUtil（可逆）
------------------------------------------------------------
local function Ser(v)
    local t = type(v)
    if t == "table" then
        local parts = {}
        for k, x in pairs(v) do
            local ks = type(k) == "number" and ("[" .. Ser(k) .. "]") or ("[" .. ("%q"):format(k) .. "]")
            parts[#parts + 1] = ks .. "=" .. Ser(x)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return ("%q"):format(v)
    elseif t == "number" then
        if math.type and math.type(v) == "integer" then return ("%d"):format(v) end
        return ("%.17g"):format(v)
    elseif t == "boolean" then
        return tostring(v)
    end
    error("不能序列化 " .. t)
end
local Fake = {
    SerializeCBOR = function(t) return Ser(t) end,
    DeserializeCBOR = function(s)
        local chunk = assert(load("return " .. s, "cbor", "t", {}))
        return chunk()
    end,
    CompressString = function(s) return "Z" .. s:reverse() end,
    DecompressString = function(s)
        if s:sub(1, 1) ~= "Z" then error("不是壓縮過的資料") end
        return s:sub(2):reverse()
    end,
    EncodeBase64 = function(s) return (s:gsub(".", function(c) return ("%02X"):format(c:byte()) end)) end,
    DecodeBase64 = function(s)
        if #s % 2 == 1 or s:find("[^0-9A-F]") then error("不是 base64") end
        return (s:gsub("..", function(h) return string.char(tonumber(h, 16)) end))
    end,
}
local function UseFake() G.C_EncodingUtil = setmetatable({}, { __index = Fake }) end
UseFake()

-- 自己組一個字串（模擬舊版／被改過的字串）
local PREFIX = "MILIUF!1!"
local function Wire(payloadSource)
    return PREFIX .. Fake.EncodeBase64(Fake.CompressString(payloadSource))
end
local function WireTable(t) return Wire(Ser(t)) end

------------------------------------------------------------
-- 目前的設定檔：預設值 ＋ 套用過樣式的單位
------------------------------------------------------------
local function Profile()
    local d = DB.BuildDefaults()
    local p = { global = d.global, units = d.units }
    local u = p.units.player
    u.style = "slim"
    u.styleOpts = { castbar = "separate", nested = { a = 1, b = { true, false } } }
    u.styleBase = { elements = { hpbar = { h = 22, w = 233.5 } }, list = { 1, 2.25, "三" } }
    p.global.someFloat = 0.1 + 0.2       -- 小數要精確來回
    p.global.unicode = "米利UI：「測試」\n第二行"
    return p
end
local current = Profile()
ns.db = current

------------------------------------------------------------
-- 1. 來回
------------------------------------------------------------
do
    local s, err = Share.Export()
    check("Export 成功", type(s) == "string", err)
    check("Export 帶 MILIUF!1! 前綴", s and s:sub(1, #PREFIX) == PREFIX)

    local data, derr = Share.Decode(s)
    check("Decode 自己匯出的字串成功", type(data) == "table", derr)
    if data then
        check("schemaVersion＝目前的 DB_VERSION", data.schemaVersion == ns.DB_VERSION, data.schemaVersion)
        local dg = Diff(current.global, data.global)
        check("global 逐鍵相同", #dg == 0, head(dg))
        local du = Diff(current.units, data.units)
        check("units 逐鍵相同", #du == 0, head(du))
        check("styleBase 帶得過去", type(data.units.player.styleBase) == "table"
            and #Diff(current.units.player.styleBase, data.units.player.styleBase) == 0)
        check("styleOpts 帶得過去", type(data.units.player.styleOpts) == "table"
            and data.units.player.styleOpts.castbar == "separate")
        check("解出來的是新表（不是同一張的參照）", data.global ~= current.global)
        local extra = {}
        for k in pairs(data) do
            if k ~= "schemaVersion" and k ~= "global" and k ~= "units" then extra[#extra + 1] = tostring(k) end
        end
        check("匯出只帶 schemaVersion／global／units（帳號層的東西不跟著跑）", #extra == 0, table.concat(extra, ","))
    end

    -- 貼上時常被插進換行與空白
    local spaced = s and (s:sub(1, 20) .. "\n  " .. s:sub(21, 60) .. "\t" .. s:sub(61) .. "\n")
    data = Share.Decode(spaced)
    check("字串中間夾換行／空白照樣解得開", type(data) == "table")
end

------------------------------------------------------------
-- 2. Export 失敗
------------------------------------------------------------
do
    G.C_EncodingUtil = false           -- G 查不到的全域會回假物件，用 false 模擬「沒有」
    local s, err = Share.Export()
    check("沒有 C_EncodingUtil ⇒ nil＋訊息", s == nil and err == "This client build has no C_EncodingUtil", err)
    G.C_EncodingUtil = {}
    s, err = Share.Export()
    check("C_EncodingUtil 沒有 SerializeCBOR ⇒ nil＋訊息", s == nil and err == "This client build has no C_EncodingUtil")

    local steps = {
        { "SerializeCBOR", "Serialization failed" },
        { "CompressString", "Compression failed" },
        { "EncodeBase64", "Encoding failed" },
    }
    for _, st in ipairs(steps) do
        for _, mode in ipairs({ "error", "nil" }) do
            G.C_EncodingUtil = setmetatable({ [st[1]] = mode == "error" and function() error("x") end or function() return nil end },
                { __index = Fake })
            local ok, r, e = pcall(Share.Export)
            check(("Export：%s %s ⇒ nil＋「%s」、不拋錯"):format(st[1], mode == "error" and "拋錯" or "回 nil", st[2]),
                ok and r == nil and e == st[2], tostring(r) .. "/" .. tostring(e))
        end
    end
    UseFake()
end

------------------------------------------------------------
-- 3. Decode 驗證
------------------------------------------------------------
do
    local function Bad(name, text, want)
        local ok, data, err = pcall(Share.Decode, text)
        check("Decode：" .. name .. " ⇒ nil＋「" .. want .. "」、不拋錯", ok and data == nil and err == want,
            ok and (tostring(data) .. "/" .. tostring(err)) or data)
    end
    local good = { schemaVersion = ns.DB_VERSION, global = {}, units = {} }

    Bad("nil", nil, "Empty string")
    Bad("數字", 123, "Empty string")
    Bad("空字串", "", "Empty string")
    Bad("只有空白", "  \n\t ", "Empty string")
    Bad("前綴不對", "MILIUF!2!" .. Fake.EncodeBase64("Zx"), "Wrong prefix (not a MiliUI UF export string)")
    Bad("別支插件的字串", "!CDM:abc", "Wrong prefix (not a MiliUI UF export string)")
    Bad("前綴小寫", "miliuf!1!00", "Wrong prefix (not a MiliUI UF export string)")
    do
        local ok, data, err = pcall(Share.Decode, PREFIX)
        check("Decode：只有前綴 ⇒ nil＋某個錯誤訊息、不拋錯", ok and data == nil and type(err) == "string")
    end
    Bad("base64 解不開", PREFIX .. "這不是base64", "Base64 decode failed")
    Bad("解壓失敗", PREFIX .. Fake.EncodeBase64("沒壓縮過"), "Decompression failed")
    Bad("反序列化拋錯", Wire("{ 這不是 lua"), "Deserialization failed")
    Bad("反序列化出來不是表", Wire("42"), "Deserialization failed")
    Bad("缺 schemaVersion", WireTable({ global = {}, units = {} }), "Missing version field")
    Bad("schemaVersion 是字串", WireTable({ schemaVersion = "40", global = {}, units = {} }), "Missing version field")
    Bad("global 缺", WireTable({ schemaVersion = 1, units = {} }), "Deserialization failed")
    Bad("units 缺", WireTable({ schemaVersion = 1, global = {} }), "Deserialization failed")
    Bad("global 不是表", WireTable({ schemaVersion = 1, global = "x", units = {} }), "Deserialization failed")
    Bad("units 不是表", WireTable({ schemaVersion = 1, global = {}, units = 5 }), "Deserialization failed")
    Bad("比目前新的版本", WireTable({ schemaVersion = ns.DB_VERSION + 1, global = {}, units = {} }),
        "String comes from a newer version, please update the addon first")

    -- 解碼函式回 nil（而不是拋錯）也要擋
    G.C_EncodingUtil = setmetatable({ DecodeBase64 = function() return nil end }, { __index = Fake })
    Bad("DecodeBase64 回 nil", WireTable(good), "Base64 decode failed")
    G.C_EncodingUtil = setmetatable({ DecompressString = function() return nil end }, { __index = Fake })
    Bad("DecompressString 回 nil", WireTable(good), "Decompression failed")
    UseFake()

    local data = Share.Decode(WireTable(good))
    check("目前版本 ⇒ 收", type(data) == "table")
    data = Share.Decode(WireTable({ schemaVersion = 3, global = {}, units = {} }))
    check("舊版本 ⇒ 收（遷移交給 Import）", type(data) == "table" and data.schemaVersion == 3)
end

------------------------------------------------------------
-- 4. Import
------------------------------------------------------------
local CHAR = DB.CharKey()
local function SV()
    local other = Profile()
    other.global.marker = "別份"
    return {
        schemaVersion = ns.DB_VERSION,
        schemaVersionSeen = ns.DB_VERSION,
        profileKeys = { [CHAR] = "Mine", ["別人 - Realm"] = "Default" },
        profiles = { Default = other, Mine = Profile() },
        minimap = { angle = 123 },
    }
end
local reloads = 0
G.ReloadUI = function() reloads = reloads + 1 end

do
    local sv = SV()
    G.MiliUI_UnitFrames_DB = sv
    local before = DeepCopy(sv)
    local src = Profile()
    src.global.marker = "匯入的"
    src.units.fakeunit = { enabled = true }          -- 預設值裡沒有的單位
    src.units.party9 = { enabled = true }
    src.units.target = "壞掉的單位"                   -- 預設有這個鍵、但不是表
    local data = Share.Decode(WireTable({ schemaVersion = ns.DB_VERSION, global = src.global, units = src.units }))
    check("Import 用的字串解得開", type(data) == "table")

    local migrated
    local realMigrate = DB.MigrateProfile
    DB.MigrateProfile = function(p, from) migrated = { p = p, from = from } return realMigrate(p, from) end
    local errsBefore = #ns.errors
    local ok, err = pcall(Share.Import, data)
    DB.MigrateProfile = realMigrate
    check("Import 不拋錯", ok, err)

    local mine = sv.profiles.Mine
    check("寫進目前角色指到的那份（Mine）", mine and mine.global and mine.global.marker == "匯入的")
    check("多出來的假單位被濾掉", mine.units.fakeunit == nil and mine.units.party9 == nil)
    check("預設有但不是表的單位鍵也被濾掉", mine.units.target == nil)
    check("認得的單位留著（含樣式欄位）", type(mine.units.player) == "table" and type(mine.units.player.styleBase) == "table"
        and mine.units.player.styleOpts.castbar == "separate")
    local ref = DB.BuildDefaults().units
    local unknown = {}
    for k in pairs(mine.units) do if ref[k] == nil then unknown[#unknown + 1] = k end end
    check("匯入後所有單位鍵都在預設值裡", #unknown == 0, table.concat(unknown, ","))

    check("DB.MigrateProfile 被叫、帶字串的 schemaVersion", migrated and migrated.from == ns.DB_VERSION and migrated.p == mine)
    check("目前版本的字串：遷移沒有記錯誤", #ns.errors == errsBefore, head(ns.errors))
    check("別份設定檔（Default）一個值都沒動", #Diff(before.profiles.Default, sv.profiles.Default) == 0)
    check("帳號層 schemaVersion 沒動", sv.schemaVersion == before.schemaVersion and sv.schemaVersionSeen == before.schemaVersionSeen)
    check("帳號層其他東西（profileKeys／minimap）沒動", #Diff(before.profileKeys, sv.profileKeys) == 0
        and #Diff(before.minimap, sv.minimap) == 0)
    check("Import 完叫 ReloadUI", reloads == 1, reloads)
end

-- 舊版字串：照字串的版本補遷移，帳號層版本不降
do
    local sv = SV()
    G.MiliUI_UnitFrames_DB = sv
    local chunk = loadfile(here .. "/fixtures/defaults_v24.lua")
    check("樣本 v24 讀得到", chunk ~= nil)
    if chunk then
        local fx = chunk()
        local data = Share.Decode(WireTable({ schemaVersion = fx.version, global = fx.profile.global, units = fx.profile.units }))
        check("v24 的字串解得開", type(data) == "table" and data.schemaVersion == 24)
        local froms = {}
        local realMigrate = DB.MigrateProfile
        DB.MigrateProfile = function(p, from) froms[#froms + 1] = from return realMigrate(p, from) end
        local errsBefore = #ns.errors
        reloads = 0
        local ok, err = pcall(Share.Import, data)
        DB.MigrateProfile = realMigrate
        check("v24 字串 Import 不拋錯", ok, err)
        check("只遷移匯入的那一份、從 v24 起跑", #froms == 1 and froms[1] == 24, table.concat(froms, ","))
        local newErr = {}
        for i = errsBefore + 1, #ns.errors do newErr[#newErr + 1] = ns.errors[i] end
        check("v24 → 目前的遷移沒有任何一步拋錯", #newErr == 0, head(newErr))
        check("帳號層 schemaVersion 沒被降成 24", sv.schemaVersion == ns.DB_VERSION)
        check("別份設定檔沒動", sv.profiles.Default.global.marker == "別份")
        check("v24 Import 也叫了 ReloadUI", reloads == 1)
    end
end

-- 找不到目前角色的設定檔 ⇒ 什麼都不做
do
    local data = Share.Decode(WireTable({ schemaVersion = ns.DB_VERSION, global = {}, units = {} }))
    for _, case in ipairs({
        { "profileKeys 裡沒有這隻角色", { profileKeys = {}, profiles = { Default = {} } } },
        { "沒有 profileKeys", { profiles = { Default = {} } } },
        { "沒有 profiles", { profileKeys = { [CHAR] = "Default" } } },
    }) do
        local sv = case[2]
        G.MiliUI_UnitFrames_DB = sv
        local before = DeepCopy(sv)
        reloads = 0
        local ok, err = pcall(Share.Import, data)
        check("Import：" .. case[1] .. " ⇒ 不拋錯、不寫、不重載",
            ok and #Diff(before, sv) == 0 and reloads == 0, ok and reloads or err)
    end
end

print("Share: " .. passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
