------------------------------------------------------------
-- 專精解析（Meter/Data.lua 的 D.SourceSpec ＋ Meter/ItemLevel.lua 的名單與照職業推）
-- 的離線測試（不進 TOC）
--
--   lua AddOns/MiliUI_DamageMeters/Tests/SpecByClass_test.lua
--
-- 重點是 12.1.7 之後的戰鬥中：列的 specIconID 與 GUID 都是秘密值，認不出是誰。
-- 覆蓋：照職業推得出來／推不出來（專精不一致、有人沒問到）、自己那一列不吃隊友的專精、
-- 不是隊友的列不推（NPC、敵方玩家、PvP 裡敵我讀不到）、明碼 GUID 查不到不推、
-- 目前（現在的隊友）與總計（待過隊伍的人）兩份名單、重置後名單重來、隊友換專精、
-- 分段綁住的專精表、名單讀不到時不縮水、追隨者地城的 NPC 隊友。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."

local pass, fail = 0, 0
local function check(name, cond)
    if cond then
        pass = pass + 1
    else
        fail = fail + 1
        print("✗ " .. name)
    end
end

-- 秘密值：每個都是不同的物件（兩個秘密互比不會相等），印出來就炸
local secrets = setmetatable({}, { __mode = "k" })
local function Secret()
    local v = setmetatable({}, { __tostring = function() error("tostring on secret") end })
    secrets[v] = true
    return v
end

-- 測試用的職業與專精（specID 與圖示編號照「職業第幾個」排，對真實數字沒有依賴）
local CLASSES = {
    { "WARRIOR", { { 71, "Arms" }, { 72, "Fury" }, { 73, "Protection" } } },
    { "PALADIN", { { 65, "Holy" }, { 66, "Protection" }, { 70, "Retribution" } } },
    { "MAGE",    { { 62, "Arcane" }, { 63, "Fire" }, { 64, "Frost" } } },
    { "DRUID",   { { 102, "Balance" }, { 103, "Feral" }, { 104, "Guardian" }, { 105, "Restoration" } } },
}

local CURRENT, OVERALL = 1, 0

-- 每個情境一份全新的環境。opts.units＝{ party1 = { guid, class, spec }, ... }
local function Setup(opts)
    opts = opts or {}
    local env = {
        now = 100, units = {}, raid = opts.raid or false, inCombat = false,
        instanceType = opts.instanceType or "party", playerSpecIndex = opts.playerSpecIndex or 1,
    }
    env.units.player = { guid = "Player-1-ME", class = opts.playerClass or "WARRIOR" }
    for u, def in pairs(opts.units or {}) do
        env.units[u] = { guid = def[1], class = def[2], spec = def[3] }
    end

    local G = setmetatable({}, { __index = _G })
    G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    G.format, G.date = string.format, os.date
    G.GetLocale = function() return "enUS" end
    G.GetTime = function() return env.now end
    G.Enum = {
        DamageMeterSessionType = { Current = CURRENT, Overall = OVERALL },
        DamageMeterSourceDisplayType = { None = 0, Ally = 1, Enemy = 2 },
    }
    G.CreateFrame = function()
        local f = { RegisterEvent = function() end }
        f.SetScript = function(_, _, fn) env.handler = fn end
        return f
    end
    G.C_Timer = { NewTicker = function() return { Cancel = function() end } end }

    G.GetNumClasses = function() return #CLASSES end
    G.GetClassInfo = function(i) return CLASSES[i][1], CLASSES[i][1], i end
    G.GetNumSpecializationsForClassID = function(i) return #CLASSES[i][2] end
    G.GetSpecializationInfoForClassID = function(i, n)
        local s = CLASSES[i][2][n]
        return s[1], s[2], "", 900000 + s[1]
    end
    -- 自己的專精：這個職業的第 playerSpecIndex 個
    G.C_SpecializationInfo = {
        GetSpecialization = function() return env.playerSpecIndex end,
        GetSpecializationInfo = function(idx)
            for _, c in ipairs(CLASSES) do
                if c[1] == env.units.player.class then return c[2][idx][1] end
            end
        end,
    }

    local function U(u) return env.units[u] end
    G.UnitExists = function(u) return U(u) ~= nil end
    G.UnitGUID = function(u)
        local d = U(u)
        if not d then return nil end
        if d.guidSecret then return Secret() end
        return d.guid
    end
    G.UnitClassBase = function(u)
        local d = U(u)
        if not d then return nil end
        if d.classSecret then return Secret() end
        return d.class
    end
    G.UnitName = function(u) return U(u) and u or nil end
    G.UnitIsPlayer = function(u) return U(u) ~= nil and not U(u).npc end
    G.UnitIsConnected = function() return true end
    G.UnitIsVisible = function() return true end
    G.IsInRaid = function() return env.raid end
    G.IsInGroup = function() return true end
    G.GetNumGroupMembers = function()
        local n = 0
        for u in pairs(env.units) do if u:match("^raid%d+$") then n = n + 1 end end
        return n
    end
    G.IsInInstance = function() return env.instanceType ~= "none", env.instanceType end
    G.InCombatLockdown = function() return env.inCombat end
    G.GetInspectSpecialization = function(u) return U(u) and U(u).spec or 0 end

    local ns = {
        Secret = { IsSecret = function(v) return secrets[v] == true end },
        L = setmetatable({}, { __index = function(_, k) return k end }),
        Media = {}, HAS_API = false, IS_FOREVER = false,
        playerGUID = env.units.player.guid,
        ReportError = function(e) error(e, 0) end,
    }
    assert(loadfile(here .. "/../Meter/Data.lua", "t", G))("MiliUI_DamageMeters", ns)
    assert(loadfile(here .. "/../Meter/ItemLevel.lua", "t", G))("MiliUI_DamageMeters", ns)
    env.D, env.IL = ns.Data, ns.ItemLevel

    function env.Fire(event, ...) env.handler(nil, event, ...) end
    -- 觀察回來：把這個 unit 現在的專精寫進快取
    function env.Inspect(u) env.Fire("INSPECT_READY", env.units[u].guid) end
    function env.InspectAll()
        for u in pairs(env.units) do
            if u ~= "player" and env.units[u].spec then env.Inspect(u) end
        end
    end
    function env.EnterCombat() env.inCombat = true; env.Fire("PLAYER_REGEN_DISABLED") end
    function env.LeaveCombat() env.inCombat = false; env.Fire("PLAYER_REGEN_ENABLED") end

    -- 戰鬥中的列：specIconID 與 GUID 都是秘密值，只剩職業與 isLocalPlayer 是明文
    function env.BlindRow(class, extra)
        local src = {
            sourceGUID = Secret(), name = Secret(), specIconID = Secret(),
            classFilename = class, isLocalPlayer = false, sourceDisplayType = 0,
        }
        for k, v in pairs(extra or {}) do src[k] = v end
        return src
    end
    -- 這一列在某個畫面解析出來的 specID（nil＝畫職業圖）
    function env.Spec(src, sessType, sessID)
        local map, wide = env.IL.SpecMap(sessType, sessID)
        local info = env.D.SourceSpec(src, map, wide)
        return info and info.specID or nil
    end

    env.Fire("PLAYER_ENTERING_WORLD")
    return env
end

------------------------------------------------------------
-- 五人隊：每個職業一個人，戰鬥中照職業推得出來
------------------------------------------------------------
do
    local e = Setup({ units = {
        party1 = { "Player-1-MAGE", "MAGE", 64 },
        party2 = { "Player-1-DRUID", "DRUID", 105 },
        party3 = { "Player-1-PAL", "PALADIN", 66 },
        party4 = { "Player-1-WAR", "WARRIOR", 72 },
    } })

    -- 脫戰、觀察還沒問到：明碼 GUID 查不到就是不知道，不能拿職業去推
    local plain = { sourceGUID = "Player-1-MAGE", classFilename = "MAGE", specIconID = Secret(), isLocalPlayer = false }
    check("觀察前：明碼 GUID 查不到＝不知道", e.Spec(plain, CURRENT) == nil)
    check("觀察前：戰鬥中的列也推不出來", e.Spec(e.BlindRow("MAGE"), CURRENT) == nil)

    e.InspectAll()
    check("脫戰：明碼 GUID 查觀察快取", e.Spec(plain, CURRENT) == 64)

    e.EnterCombat()
    check("戰鬥中：法師照職業推到冰霜", e.Spec(e.BlindRow("MAGE"), CURRENT) == 64)
    check("戰鬥中：德魯伊照職業推到恢復", e.Spec(e.BlindRow("DRUID"), CURRENT) == 105)
    check("戰鬥中：總計也推得出來", e.Spec(e.BlindRow("PALADIN"), OVERALL) == 66)

    -- 自己是武器戰、隊友是狂怒戰：兩列各畫各的
    local own = e.BlindRow("WARRIOR", { isLocalPlayer = true })
    check("自己那一列問自己的專精", e.Spec(own, CURRENT) == 71)
    check("同職業隊友那一列是隊友的專精", e.Spec(e.BlindRow("WARRIOR"), CURRENT) == 72)

    -- 頭像卡片自己組的 src：沒有 isLocalPlayer、GUID 放在 guid
    local card = { guid = Secret(), classFilename = "MAGE", specIconID = Secret(), isOwn = false }
    check("卡片的 src 一樣推得出來", e.Spec(card, CURRENT) == 64)
    local ownCard = { guid = e.units.player.guid, classFilename = "WARRIOR", specIconID = Secret(), isOwn = true }
    check("卡片的自己那一列不吃隊友的專精", e.Spec(ownCard, CURRENT) == 71)

    -- 不是隊友的列
    check("當玩家顯示的 NPC 不推", e.Spec(e.BlindRow("MAGE", { sourceCreatureID = 12345 }), CURRENT) == nil)
    check("creatureID 是秘密值也不推", e.Spec(e.BlindRow("MAGE", { sourceCreatureID = Secret() }), CURRENT) == nil)
    check("敵方玩家不推", e.Spec(e.BlindRow("MAGE", { sourceDisplayType = 2 }), CURRENT) == nil)
    check("是不是自己讀不到就不推", e.Spec(e.BlindRow("MAGE", { isLocalPlayer = Secret() }), CURRENT) == nil)
    check("隊上沒有的職業不推", e.Spec(e.BlindRow("HUNTER"), CURRENT) == nil)
    check("職業是秘密值不推", e.Spec(e.BlindRow(Secret()), CURRENT) == nil)

    -- 敵我讀不到：副本裡照推（清單裡只有隊友），戰場／競技場不推
    check("敵我讀不到、不在 PvP：照推", e.Spec(e.BlindRow("MAGE", { sourceDisplayType = Secret() }), CURRENT) == 64)
    e.instanceType = "arena"; e.Fire("PLAYER_ENTERING_WORLD")
    check("敵我讀不到、競技場：不推", e.Spec(e.BlindRow("MAGE", { sourceDisplayType = Secret() }), CURRENT) == nil)
    check("競技場裡讀得到是友方：照推", e.Spec(e.BlindRow("MAGE", { sourceDisplayType = 1 }), CURRENT) == 64)
end

------------------------------------------------------------
-- 同職業不只一人：專精一樣才算數
------------------------------------------------------------
do
    local e = Setup({ units = {
        party1 = { "Player-1-D1", "DRUID", 105 },
        party2 = { "Player-1-D2", "DRUID", 102 },
        party3 = { "Player-1-M1", "MAGE", 63 },
        party4 = { "Player-1-M2", "MAGE", 63 },
    } })
    e.InspectAll()
    e.EnterCombat()
    check("兩個德魯伊專精不同：不猜", e.Spec(e.BlindRow("DRUID"), CURRENT) == nil)
    check("兩個法師專精一樣：推得出來", e.Spec(e.BlindRow("MAGE"), CURRENT) == 63)
end
do
    local e = Setup({ units = {
        party1 = { "Player-1-M1", "MAGE", 63 },
        party2 = { "Player-1-M2", "MAGE", 63 },
    } })
    e.Inspect("party1")
    e.EnterCombat()
    check("同職業有一位還沒問到：不猜", e.Spec(e.BlindRow("MAGE"), CURRENT) == nil)
    -- 戰鬥中別的插件發的觀察回來了
    e.Inspect("party2")
    check("補問到之後就推得出來（備忘有作廢）", e.Spec(e.BlindRow("MAGE"), CURRENT) == 63)
end

------------------------------------------------------------
-- 換人：目前看現在的隊友，總計看待過隊伍的人；重置之後名單重來
------------------------------------------------------------
do
    local e = Setup({ units = { party1 = { "Player-1-OLD", "MAGE", 64 } } })
    e.InspectAll()
    e.EnterCombat()
    check("換人前：目前推到冰霜", e.Spec(e.BlindRow("MAGE"), CURRENT) == 64)
    e.LeaveCombat()

    e.units.party1 = { guid = "Player-1-NEW", class = "MAGE", spec = 63 }
    e.Fire("GROUP_ROSTER_UPDATE")
    e.Inspect("party1")
    e.EnterCombat()
    check("換人後：目前推到新隊友的火焰", e.Spec(e.BlindRow("MAGE"), CURRENT) == 63)
    check("換人後：總計裡兩個人專精不同，不猜", e.Spec(e.BlindRow("MAGE"), OVERALL) == nil)
    e.LeaveCombat()

    e.Fire("DAMAGE_METER_RESET")
    e.EnterCombat()
    check("重置後：總計只剩現在的隊友", e.Spec(e.BlindRow("MAGE"), OVERALL) == 63)
end

------------------------------------------------------------
-- 隊友換專精＋分段綁住的專精表
------------------------------------------------------------
do
    local e = Setup({ units = { party1 = { "Player-1-D", "DRUID", 105 } } })
    e.InspectAll()
    e.Fire("DAMAGE_METER_COMBAT_SESSION_UPDATED", nil, 1)
    e.EnterCombat()
    check("第一段：恢復", e.Spec(e.BlindRow("DRUID"), CURRENT) == 105)
    e.LeaveCombat()

    e.units.party1.spec = 102
    e.Fire("PLAYER_SPECIALIZATION_CHANGED", "party1")
    -- 「目前」還是剛打完的第一段，那一段綁的專精表不動
    check("換專精、還沒問到：剛打完那一段還是恢復", e.Spec(e.BlindRow("DRUID"), CURRENT) == 105)
    check("換專精、還沒問到：總計不猜", e.Spec(e.BlindRow("DRUID"), OVERALL) == nil)
    e.Inspect("party1")
    e.Fire("DAMAGE_METER_COMBAT_SESSION_UPDATED", nil, 2)
    e.EnterCombat()
    check("第二段：平衡", e.Spec(e.BlindRow("DRUID"), CURRENT) == 102)
    check("戰鬥中回頭看第一段：還是恢復", e.Spec(e.BlindRow("DRUID"), nil, 1) == 105)
    check("用 ID 看目前這一段：平衡", e.Spec(e.BlindRow("DRUID"), nil, 2) == 102)

    local _, wide = e.IL.SpecMap(CURRENT)
    check("目前＝現在的隊友", wide == false)
    _, wide = e.IL.SpecMap(OVERALL)
    check("總計＝待過隊伍的人", wide == true)
    _, wide = e.IL.SpecMap(nil, 2)
    check("目前這一段的 ID＝現在的隊友", wide == false)
    _, wide = e.IL.SpecMap(nil, 1)
    check("過去的分段＝待過隊伍的人", wide == true)
end

------------------------------------------------------------
-- 名單讀不到（剛進隊、或隊友的 GUID／職業哪天也變秘密值）：舊名單不縮水
------------------------------------------------------------
do
    local e = Setup({ units = {
        party1 = { "Player-1-D1", "DRUID", 105 },
        party2 = { "Player-1-D2", "DRUID", 102 },
    } })
    e.InspectAll()
    e.EnterCombat()
    e.units.party2.guidSecret = true
    e.Fire("GROUP_ROSTER_UPDATE")
    check("有人讀不到：他還在名單上，兩個德魯伊照樣不猜", e.Spec(e.BlindRow("DRUID"), CURRENT) == nil)
    e.units.party2.guidSecret = nil
    e.units.party2.classSecret = true
    e.Fire("GROUP_ROSTER_UPDATE")
    check("職業讀不到也一樣", e.Spec(e.BlindRow("DRUID"), CURRENT) == nil)
end

------------------------------------------------------------
-- 追隨者地城：NPC 隊友（假職業、沒有專精）不擋住同職業的真人隊友
------------------------------------------------------------
do
    local e = Setup({ units = {
        party1 = { "Player-1-M1", "MAGE", 64 },
        party2 = { "Creature-0-1-2-3-4", "MAGE" },
    } })
    e.units.party2.npc = true
    e.Fire("GROUP_ROSTER_UPDATE")
    e.InspectAll()
    e.EnterCombat()
    check("NPC 隊友不算進名單", e.Spec(e.BlindRow("MAGE"), CURRENT) == 64)
    check("NPC 自己的列不推", e.Spec(e.BlindRow("MAGE", { sourceCreatureID = 4 }), CURRENT) == nil)
end

------------------------------------------------------------
-- 團隊：raidN 包含自己，自己不能算進名單
------------------------------------------------------------
do
    local e = Setup({ raid = true, playerSpecIndex = 3, units = {
        raid1 = { "Player-1-ME", "WARRIOR" },
        raid2 = { "Player-1-W2", "WARRIOR", 72 },
        raid3 = { "Player-1-M1", "MAGE", 62 },
    } })
    e.InspectAll()
    e.EnterCombat()
    check("團隊：同職業隊友不被自己擋住", e.Spec(e.BlindRow("WARRIOR"), CURRENT) == 72)
    check("團隊：自己那一列是自己的專精", e.Spec(e.BlindRow("WARRIOR", { isLocalPlayer = true }), CURRENT) == 73)
    check("團隊：法師", e.Spec(e.BlindRow("MAGE"), CURRENT) == 62)
end

print(("SpecByClass: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
