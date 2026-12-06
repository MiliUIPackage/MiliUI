------------------------------------------------------------
-- 多組光環元件的 records 與預算（Core/AuraRecords.lua）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/AuraRecords_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 遊戲裡宣告錯了不會報錯，只會「該出現的減益不見了」或「同一個減益畫兩次」。這裡守的是：
--   1. 重要減益五類全開時，每一組的 filter 字串與 candidateFilters 一字不差（照成熟團隊框中央的分法）
--   2. 否定只出現在**有宣告**的類別上（否定沒開的會吃掉該顯示的）
--   3. 預算：3,1,1,1,1；含短減益 1,3,1,1,1,1；只有一組時整份給它
--   4. 減傷單開／雙開；全部關掉回空表
--   5. 被拒的 token 逐級退回：那一類當作沒開、別組不否定它；絕不退成裸 HARMFUL／HELPFUL
--   6. 簽章（RecordsKey）不受 pairs 順序影響
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns = Env.Load(here .. "/..", { want = { "AuraRecords" } })
local AR = ns.AuraRecords

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end

check("載得到 AuraRecords", type(AR) == "table" and type(AR.ImportantRecords) == "function")
if type(AR) ~= "table" then
    print(("AuraRecords_test: %d passed, %d failed"):format(passed, failed))
    os.exit(1)
end

local Ser = AR.Serialize
local function Keys(recs)
    local out = {}
    for i, r in ipairs(recs) do out[i] = r.key end
    return table.concat(out, ",")
end
local function ByKey(recs)
    local out = {}
    for _, r in ipairs(recs) do out[r.key] = r end
    return out
end
local function Budgets(recs, num) return table.concat(AR.Budgets(recs, num), ",") end
local ALL = { bossRole = true, priority = true, cc = true, raid = true, dispel = true }
local function Copy(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end

------------------------------------------------------------
-- 1. 五類全開：照表逐字
------------------------------------------------------------
do
    local recs = AR.ImportantRecords({ cats = Copy(ALL) })
    check("五類全開：順序", Keys(recs) == "bossrole,priority,cc,raid,dispel", Keys(recs))
    local r = ByKey(recs)
    local want = {
        bossrole = { "HARMFUL", "{isBossOrRoleAura=true}" },
        priority = { "HARMFUL", "{isBossOrRoleAura=false,isPriorityAura=true}" },
        cc       = { "HARMFUL|CROWD_CONTROL", "{isBossOrRoleAura=false,isPriorityAura=false}" },
        raid     = { "HARMFUL|RAID|!CROWD_CONTROL", "{isBossOrRoleAura=false,isPriorityAura=false}" },
        dispel   = { "HARMFUL|RAID_PLAYER_DISPELLABLE|!CROWD_CONTROL|!RAID", "{isBossOrRoleAura=false,isPriorityAura=false}" },
    }
    for key, w in pairs(want) do
        local rec = r[key]
        check("五類全開 " .. key .. " filter", rec and rec.filter == w[1], rec and rec.filter)
        check("五類全開 " .. key .. " candidateFilters", rec and Ser(rec.cand) == w[2], rec and Ser(rec.cand))
    end
    check("首領「!」只在首領職責那組", r.bossrole.badge == true and not r.priority.badge and not r.cc.badge
        and not r.raid.badge and not r.dispel.badge)
    check("五類全開沒有寫死份量的組", not (r.bossrole.budget or r.priority.budget or r.cc.budget or r.raid.budget or r.dispel.budget))
    check("預算 3,1,1,1,1", Budgets(recs, 3) == "3,1,1,1,1", Budgets(recs, 3))
    check("預算 num=1 ⇒ 1,1,1,1,1", Budgets(recs, 1) == "1,1,1,1,1", Budgets(recs, 1))

    -- 短減益（預設關）打開：排第一、固定 1 顆，否定全部三個 token
    local opts = { cats = Copy(ALL), short = true, shortSeconds = 8 }
    recs = AR.ImportantRecords(opts)
    r = ByKey(recs)
    check("含短減益：順序", Keys(recs) == "short,bossrole,priority,cc,raid,dispel", Keys(recs))
    check("短減益 filter", r.short.filter == "HARMFUL|!CROWD_CONTROL|!RAID|!RAID_PLAYER_DISPELLABLE", r.short.filter)
    check("短減益 candidateFilters", Ser(r.short.cand)
        == "{isBossOrRoleAura=false,isFromPlayerOrPlayerPet=false,isPriorityAura=false,maxDuration=8}", Ser(r.short.cand))
    check("短減益固定 1 顆", r.short.budget == 1)
    check("短減益那組不畫「+」", r.short.noDispelBadge == true)
    check("預算 1,3,1,1,1,1", Budgets(recs, 3) == "1,3,1,1,1,1", Budgets(recs, 3))

    -- 時長上限只套首領職責／重要兩組
    recs = AR.ImportantRecords({ cats = Copy(ALL), limit = true, limitSeconds = 60 })
    r = ByKey(recs)
    check("時長上限：首領職責", Ser(r.bossrole.cand) == "{isBossOrRoleAura=true,maxDuration=60}", Ser(r.bossrole.cand))
    check("時長上限：重要", Ser(r.priority.cand) == "{isBossOrRoleAura=false,isPriorityAura=true,maxDuration=60}", Ser(r.priority.cand))
    check("時長上限：控場／團隊／驅散不套", not r.cc.cand.maxDuration and not r.raid.cand.maxDuration and not r.dispel.cand.maxDuration)
    recs = AR.ImportantRecords({ cats = Copy(ALL), limit = false, limitSeconds = 60 })
    check("時長上限關著：不帶 maxDuration", ByKey(recs).bossrole.cand.maxDuration == nil)

    -- 首領角標關掉
    recs = AR.ImportantRecords({ cats = Copy(ALL), bossBadge = false })
    check("首領角標關：bossrole 沒有 badge", ByKey(recs).bossrole.badge == nil)
end

------------------------------------------------------------
-- 2. 否定只出現在有開的類別（各種開關組合）
------------------------------------------------------------
do
    local names = { "bossRole", "priority", "cc", "raid", "dispel" }
    local KEY = { bossRole = "bossrole", priority = "priority", cc = "cc", raid = "raid", dispel = "dispel" }
    local bad = {}
    for mask = 0, 31 do
        local cats = {}
        for i, n in ipairs(names) do cats[n] = math.floor(mask / 2 ^ (i - 1)) % 2 == 1 end
        local recs = AR.ImportantRecords({ cats = cats })
        local r = ByKey(recs)
        -- 筆數＝開的類別數
        local n = 0
        for _, nm in ipairs(names) do if cats[nm] then n = n + 1 end end
        if #recs ~= n then bad[#bad + 1] = ("mask %d 筆數 %d≠%d"):format(mask, #recs, n) end
        for _, rec in ipairs(recs) do
            -- token 否定：只能否定有開的
            if rec.filter:find("!CROWD_CONTROL", 1, true) and not cats.cc then bad[#bad + 1] = ("mask %d %s 否定了沒開的控場"):format(mask, rec.key) end
            if rec.filter:find("!RAID|", 1, true) or rec.filter:sub(-5) == "!RAID" then
                if not cats.raid then bad[#bad + 1] = ("mask %d %s 否定了沒開的團隊"):format(mask, rec.key) end
            end
            -- 旗標否定：只能否定有宣告的
            local cf = rec.cand or {}
            if cf.isBossOrRoleAura == false and not cats.bossRole then bad[#bad + 1] = ("mask %d %s 否定了沒開的首領職責"):format(mask, rec.key) end
            if cf.isPriorityAura == false and not cats.priority then bad[#bad + 1] = ("mask %d %s 否定了沒開的重要"):format(mask, rec.key) end
            -- 有開的就一定要否定（互斥）：排在它後面的每一組
        end
        -- 互斥：每一組都要減掉排在它前面、有開的類別
        if r.priority and cats.bossRole and r.priority.cand.isBossOrRoleAura ~= false then bad[#bad + 1] = ("mask %d priority 沒減首領職責"):format(mask) end
        for _, key in ipairs({ "cc", "raid", "dispel" }) do
            local rec = r[key]
            if rec then
                local cf = rec.cand or {}
                if cats.bossRole and cf.isBossOrRoleAura ~= false then bad[#bad + 1] = ("mask %d %s 沒減首領職責"):format(mask, key) end
                if cats.priority and cf.isPriorityAura ~= false then bad[#bad + 1] = ("mask %d %s 沒減重要"):format(mask, key) end
            end
        end
        if r.raid and cats.cc and not r.raid.filter:find("!CROWD_CONTROL", 1, true) then bad[#bad + 1] = ("mask %d raid 沒減控場"):format(mask) end
        if r.dispel and cats.cc and not r.dispel.filter:find("!CROWD_CONTROL", 1, true) then bad[#bad + 1] = ("mask %d dispel 沒減控場"):format(mask) end
        if r.dispel and cats.raid and not r.dispel.filter:find("!RAID", 1, true) then bad[#bad + 1] = ("mask %d dispel 沒減團隊"):format(mask) end
        -- 預算：第一組整份、其餘 1
        local b = AR.Budgets(recs, 3)
        for i = 1, #b do
            local want = (#b == 1 or i == 1) and 3 or 1
            if b[i] ~= want then bad[#bad + 1] = ("mask %d 預算[%d]=%s"):format(mask, i, tostring(b[i])) end
        end
        -- 沒有裸 HARMFUL 又沒有任何 candidateFilters 的組（那是「全部減益」）
        for _, rec in ipairs(recs) do
            if rec.filter == "HARMFUL" and not (rec.cand and next(rec.cand)) then bad[#bad + 1] = ("mask %d %s 是裸 HARMFUL"):format(mask, rec.key) end
        end
    end
    check("32 種開關組合：否定只對有開的、互斥、預算、沒有裸 HARMFUL", #bad == 0, table.concat(bad, "；", 1, math.min(#bad, 5)))

    -- 只開一類：沒有任何否定
    for _, nm in ipairs(names) do
        local cats = { bossRole = false, priority = false, cc = false, raid = false, dispel = false }
        cats[nm] = true
        local recs = AR.ImportantRecords({ cats = cats })
        local rec = recs[1]
        local neg = rec and (rec.filter:find("!", 1, true) or (rec.cand and (rec.cand.isBossOrRoleAura == false or rec.cand.isPriorityAura == false)))
        check("只開 " .. nm .. "：一組、沒有否定、預算整份", #recs == 1 and rec.key == KEY[nm] and not neg
            and AR.Budgets(recs, 3)[1] == 3, rec and (rec.filter .. " " .. Ser(rec.cand)))
    end

    -- 全部關掉 ⇒ 空表（呼叫端不建容器）
    local recs = AR.ImportantRecords({ cats = { bossRole = false, priority = false, cc = false, raid = false, dispel = false } })
    check("五類全關 ⇒ 空表", #recs == 0)
    -- 只開短減益 ⇒ 一組、整份預算（只有一組時不切）
    recs = AR.ImportantRecords({ cats = { bossRole = false, priority = false, cc = false, raid = false, dispel = false }, short = true })
    check("只開短減益 ⇒ 一組、預算整份", #recs == 1 and recs[1].key == "short" and AR.Budgets(recs, 3)[1] == 3)
    -- cats 缺鍵＝開（跟預設值一致）
    check("cats 缺鍵當作開", Keys(AR.ImportantRecords({})) == "bossrole,priority,cc,raid,dispel")
end

------------------------------------------------------------
-- 3. 預算：寫死份量的組不佔「第一個」、加入失敗時由下一組接手
------------------------------------------------------------
do
    local short, a, b = { key = "short", budget = 1 }, { key = "a" }, { key = "b" }
    check("GroupBudget：只有一組整份", AR.GroupBudget(3, short, 1, 1) == 3)
    check("GroupBudget：寫死的拿自己的", AR.GroupBudget(3, short, 1, 3) == 1)
    check("GroupBudget：第一個彈性組整份", AR.GroupBudget(3, a, 1, 3) == 3)
    check("GroupBudget：其餘 1", AR.GroupBudget(3, b, 2, 3) == 1)
    -- 模擬 Elements/Auras.lua 的逐組加入：第一組被拒 ⇒ 第二組變成第一個彈性組
    local recs = { a, b, { key = "c" } }
    local flexAdded, got = 0, {}
    for i, rec in ipairs(recs) do
        local budget = AR.GroupBudget(3, rec, flexAdded + 1, #recs)
        if i == 1 then
            -- 被拒：不加
        else
            got[#got + 1] = budget
            flexAdded = flexAdded + 1
        end
    end
    check("第一組被拒 ⇒ 下一組接手整份", table.concat(got, ",") == "3,1", table.concat(got, ","))
end

------------------------------------------------------------
-- 4. 減傷
------------------------------------------------------------
do
    local recs = AR.DefensiveRecords({ big = true, ext = true })
    check("減傷雙開：兩組、互斥", Keys(recs) == "big,ext" and recs[1].filter == "HELPFUL|BIG_DEFENSIVE"
        and recs[2].filter == "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE", recs[2] and recs[2].filter)
    check("減傷雙開：沒有 candidateFilters", recs[1].cand == nil and recs[2].cand == nil)
    check("減傷雙開：預算 2,1", Budgets(recs, 2) == "2,1", Budgets(recs, 2))
    recs = AR.DefensiveRecords({ big = true, ext = false })
    check("只開重大減傷：一組、不帶否定", Keys(recs) == "big" and recs[1].filter == "HELPFUL|BIG_DEFENSIVE")
    recs = AR.DefensiveRecords({ big = false, ext = true })
    check("只開外部減傷：一組、不帶否定", Keys(recs) == "ext" and recs[1].filter == "HELPFUL|EXTERNAL_DEFENSIVE")
    check("減傷全關 ⇒ 空表", #AR.DefensiveRecords({ big = false, ext = false }) == 0)
    check("減傷缺鍵當作開", Keys(AR.DefensiveRecords({})) == "big,ext")
end

------------------------------------------------------------
-- 5. 被拒的 filter 逐級退回
------------------------------------------------------------
do
    local function Rejecting(...)
        local bad = {}
        for _, tok in ipairs({ ... }) do bad[tok] = true end
        local seen = {}
        return function(f)
            seen[#seen + 1] = f
            for tok in f:gmatch("[^|]+") do
                if bad[(tok:gsub("^!", ""))] then return false end
            end
            return true
        end, seen
    end
    -- 控場 token 不認得：控場那組沒了，團隊／驅散不否定它，短減益也不帶它
    local valid = Rejecting("CROWD_CONTROL")
    local recs = AR.ImportantRecords({ cats = Copy(ALL), short = true }, valid)
    local r = ByKey(recs)
    check("控場被拒：沒有控場那組", r.cc == nil and Keys(recs) == "short,bossrole,priority,raid,dispel", Keys(recs))
    check("控場被拒：團隊不否定它", r.raid and r.raid.filter == "HARMFUL|RAID", r.raid and r.raid.filter)
    check("控場被拒：驅散只否定團隊", r.dispel and r.dispel.filter == "HARMFUL|RAID_PLAYER_DISPELLABLE|!RAID", r.dispel and r.dispel.filter)
    check("控場被拒：短減益照樣成立", r.short and r.short.filter == "HARMFUL|!RAID|!RAID_PLAYER_DISPELLABLE", r.short and r.short.filter)
    -- 三個 token 全被拒：剩首領職責／重要兩組（旗標型，不靠 token），沒有裸 HARMFUL 的「全部」組
    valid = Rejecting("CROWD_CONTROL", "RAID", "RAID_PLAYER_DISPELLABLE")
    recs = AR.ImportantRecords({ cats = Copy(ALL) }, valid)
    check("三個 token 全被拒：剩兩組旗標型", Keys(recs) == "bossrole,priority", Keys(recs))
    -- 減傷：重大的 token 被拒 ⇒ 外部那組不否定它；兩個都被拒 ⇒ 空表（絕不退成裸 HELPFUL）
    valid = Rejecting("BIG_DEFENSIVE")
    recs = AR.DefensiveRecords({}, valid)
    check("重大減傷被拒：只剩外部、不帶否定", Keys(recs) == "ext" and recs[1].filter == "HELPFUL|EXTERNAL_DEFENSIVE", recs[1] and recs[1].filter)
    valid = Rejecting("BIG_DEFENSIVE", "EXTERNAL_DEFENSIVE")
    recs = AR.DefensiveRecords({}, valid)
    check("減傷兩個都被拒 ⇒ 空表", #recs == 0)
end

------------------------------------------------------------
-- 6. 簽章與幾何
------------------------------------------------------------
do
    local a = AR.RecordsKey(AR.ImportantRecords({ cats = Copy(ALL), short = true, limit = true, limitSeconds = 30 }))
    local b = AR.RecordsKey(AR.ImportantRecords({ limitSeconds = 30, limit = true, short = true, cats = Copy(ALL) }))
    check("同一份設定簽章一樣", a == b)
    local c = AR.RecordsKey(AR.ImportantRecords({ cats = Copy(ALL), short = true, limit = true, limitSeconds = 31 }))
    check("改了秒數簽章不一樣", a ~= c)
    check("改了首領角標簽章不一樣", AR.RecordsKey(AR.ImportantRecords({ bossBadge = false }))
        ~= AR.RecordsKey(AR.ImportantRecords({ bossBadge = true })))

    check("CenterShift 0 ＝ 不推", AR.CenterShift({ centerOn = 0, w = 18, spacing = 2 }) == 0)
    check("CenterShift 1 ＝ 半顆", AR.CenterShift({ centerOn = 1, w = 18, spacing = 2 }) == 9)
    check("CenterShift 2 ＝ 兩顆加一縫的一半", AR.CenterShift({ centerOn = 2, w = 18, spacing = 2 }) == 19)
    check("LineBudget 3 顆 18＋2 ⇒ 3×18＋2×2＋9", AR.LineBudget(3, 18, 2) == 67)
end

-- 7. 隊伍框預設值的重要減益就是表裡那五組
do
    local d = ns.DB.BuildDefaults().units.party.elements
    local recs = AR.ImportantRecords(d.important)
    check("隊伍預設：五類、預算 3,1,1,1,1", Keys(recs) == "bossrole,priority,cc,raid,dispel"
        and Budgets(recs, d.important.num) == "3,1,1,1,1")
    check("隊伍預設：減傷兩組（預設關）", Keys(AR.DefensiveRecords(d.defensives)) == "big,ext" and d.defensives.enabled == false)
    check("隊伍預設：減益列關、重要減益開", d.debuffs.enabled == false and d.important.enabled == true)
    for _, key in ipairs({ "player", "target", "focus", "boss" }) do
        local u = ns.DB.BuildDefaults().units[key]
        check(key .. " 沒有重要減益／減傷", u.elements.important == nil and u.elements.defensives == nil)
    end
end

------------------------------------------------------------
-- 8. 減益列扣掉重要減益已認領的類別（ImportantClaims／DebuffExclusion／ExcludeImportant）
--    減益列那一組照 Elements/Auras.lua 的 BuildFilter 組（模式 token ＋ PLAYER、模式的 cand），再過 ExcludeImportant
------------------------------------------------------------
do
    local MODE = {
        all = {}, dispellable = { token = "RAID_PLAYER_DISPELLABLE" }, cc = { token = "CROWD_CONTROL" },
        priority = { cand = { isPriorityAura = true } }, bossrole = { cand = { isBossOrRoleAura = true } },
    }
    local function Row(mode, imp, valid, onlyMine, cand0)
        local m = MODE[mode]
        local f = "HARMFUL" .. (m.token and ("|" .. m.token) or "") .. (onlyMine and "|PLAYER" or "")
        return AR.ExcludeImportant(f, cand0 or m.cand, mode, AR.ImportantClaims(imp, valid), valid)
    end
    local NEG3 = "|!CROWD_CONTROL|!RAID|!RAID_PLAYER_DISPELLABLE"
    local function Is(name, mode, imp, wantF, wantC, valid, onlyMine)
        local f, c = Row(mode, imp, valid, onlyMine)
        local ok = (f == wantF) and (wantF == nil or Ser(c) == wantC)
        check(name, ok, tostring(f) .. " " .. Ser(c))
    end

    -- 模式 all
    Is("all／五類全開", "all", { cats = Copy(ALL) }, "HARMFUL" .. NEG3, "{isBossOrRoleAura=false,isPriorityAura=false}")
    Is("all／時長上限開 ⇒ 首領職責／重要不扣", "all", { cats = Copy(ALL), limit = true, limitSeconds = 60 }, "HARMFUL" .. NEG3, "nil")
    Is("all／時長上限勾了但秒數無效 ⇒ 照扣", "all", { cats = Copy(ALL), limit = true, limitSeconds = 0 }, "HARMFUL" .. NEG3,
        "{isBossOrRoleAura=false,isPriorityAura=false}")
    Is("all／只開控場", "all", { cats = { bossRole = false, priority = false, cc = true, raid = false, dispel = false } },
        "HARMFUL|!CROWD_CONTROL", "nil")
    Is("all／只開首領職責", "all", { cats = { bossRole = true, priority = false, cc = false, raid = false, dispel = false } },
        "HARMFUL", "{isBossOrRoleAura=false}")
    Is("all／只開我放的", "all", { cats = Copy(ALL) }, "HARMFUL|PLAYER" .. NEG3, "{isBossOrRoleAura=false,isPriorityAura=false}", nil, true)
    -- 重要減益關著／沒有／五類全關／只開短減益 ⇒ 原樣
    Is("重要減益停用 ⇒ 原樣", "all", { enabled = false, cats = Copy(ALL) }, "HARMFUL", "nil")
    Is("沒有重要減益 ⇒ 原樣", "all", nil, "HARMFUL", "nil")
    Is("五類全關 ⇒ 原樣", "all", { cats = { bossRole = false, priority = false, cc = false, raid = false, dispel = false } }, "HARMFUL", "nil")
    Is("只開短減益 ⇒ 原樣（扣不掉）", "all", { short = true, cats = { bossRole = false, priority = false, cc = false, raid = false, dispel = false } },
        "HARMFUL", "nil")

    -- 模式本身是其中一類、而且被認領了 ⇒ 空集合（nil）
    Is("dispellable／五類全開 ⇒ 空", "dispellable", { cats = Copy(ALL) }, nil)
    Is("dispellable／驅散關 ⇒ 扣其餘", "dispellable", { cats = { bossRole = true, priority = true, cc = true, raid = true, dispel = false } },
        "HARMFUL|RAID_PLAYER_DISPELLABLE|!CROWD_CONTROL|!RAID", "{isBossOrRoleAura=false,isPriorityAura=false}")
    Is("bossrole／五類全開 ⇒ 空", "bossrole", { cats = Copy(ALL) }, nil)
    Is("bossrole／時長上限開 ⇒ 不空、不扣首領職責與重要", "bossrole", { cats = Copy(ALL), limit = true, limitSeconds = 60 },
        "HARMFUL" .. NEG3, "{isBossOrRoleAura=true}")
    Is("bossrole／首領職責關 ⇒ 扣重要", "bossrole", { cats = { bossRole = false, priority = true, cc = true, raid = true, dispel = true } },
        "HARMFUL" .. NEG3, "{isBossOrRoleAura=true,isPriorityAura=false}")
    Is("priority／五類全開 ⇒ 空", "priority", { cats = Copy(ALL) }, nil)
    Is("priority／重要關 ⇒ 扣首領職責", "priority", { cats = { bossRole = true, priority = false, cc = false, raid = false, dispel = false } },
        "HARMFUL", "{isBossOrRoleAura=false,isPriorityAura=true}")
    Is("cc／五類全開 ⇒ 空", "cc", { cats = Copy(ALL) }, nil)
    Is("cc／控場關 ⇒ 扣其餘", "cc", { cats = { bossRole = true, priority = true, cc = false, raid = true, dispel = true } },
        "HARMFUL|CROWD_CONTROL|!RAID|!RAID_PLAYER_DISPELLABLE", "{isBossOrRoleAura=false,isPriorityAura=false}")

    -- 不改呼叫端的 cand（模式的 cand 是共用常數表）；黑名單照帶
    local shared = { isPriorityAura = true }
    local _, c = AR.ExcludeImportant("HARMFUL", shared, "priority",
        AR.ImportantClaims({ cats = { bossRole = true, priority = false, cc = false, raid = false, dispel = false } }))
    check("不改呼叫端的 cand", Ser(shared) == "{isPriorityAura=true}" and c ~= shared, Ser(shared))
    local bl = { excludeSpellIDs = { [57723] = true } }
    _, c = AR.ExcludeImportant("HARMFUL", bl, "all", AR.ImportantClaims({ cats = Copy(ALL) }))
    check("黑名單照帶", Ser(c) == "{excludeSpellIDs={57723=true},isBossOrRoleAura=false,isPriorityAura=false}", Ser(c))

    -- 逐級退回：整條被拒 ⇒ 退回不扣的那條（cand 的兩個 false 照加）；被拒的類別本來就不算認領
    local seen = {}
    local function NoThreeNeg(f)
        seen[#seen + 1] = f
        local _, n = f:gsub("!", "")
        return n < 3
    end
    Is("整條被拒 ⇒ 退回不扣的那條", "all", { cats = Copy(ALL) }, "HARMFUL", "{isBossOrRoleAura=false,isPriorityAura=false}", NoThreeNeg)
    local asked = false
    for _, f in ipairs(seen) do if f == "HARMFUL" .. NEG3 then asked = true end end
    check("被拒的整條有問過（呼叫端的 valid 會記進 ns.auraRejectedFilters）", asked)
    local function NoRaid(f) return not f:find("RAID|", 1, true) and f:sub(-4) ~= "RAID" end
    Is("RAID token 被拒 ⇒ 重要減益沒宣告團隊、這邊也不扣", "all", { cats = Copy(ALL) },
        "HARMFUL|!CROWD_CONTROL|!RAID_PLAYER_DISPELLABLE", "{isBossOrRoleAura=false,isPriorityAura=false}", NoRaid)

    -- 窮舉：五種模式 × 32 種類別開關 × 時長上限開關
    local names = { "bossRole", "priority", "cc", "raid", "dispel" }
    local TOK = { cc = "CROWD_CONTROL", raid = "RAID", dispel = "RAID_PLAYER_DISPELLABLE" }
    local CF = { bossRole = "isBossOrRoleAura", priority = "isPriorityAura" }
    local bad = {}
    for mode in pairs(MODE) do
        for mask = 0, 31 do
            for _, lim in ipairs({ false, true }) do
                local cats = {}
                for i, n in ipairs(names) do cats[n] = math.floor(mask / 2 ^ (i - 1)) % 2 == 1 end
                local imp = { cats = cats, limit = lim, limitSeconds = 60 }
                local f, c = Row(mode, imp)
                local own = AR.MODE_CATEGORY[mode]
                local claimed = function(n) return cats[n] and not (lim and CF[n]) end
                local tag = ("%s/%d/%s"):format(mode, mask, tostring(lim))
                if f == nil then
                    if not (own and claimed(own)) then bad[#bad + 1] = tag .. " 不該是空的" end
                else
                    if own and claimed(own) then bad[#bad + 1] = tag .. " 應該是空的" end
                    local toks = {}
                    for t in f:gmatch("[^|]+") do toks[t] = true end
                    for n, tok in pairs(TOK) do
                        if toks[tok] and toks["!" .. tok] then bad[#bad + 1] = tag .. " 自相矛盾 " .. tok end
                        if toks["!" .. tok] ~= (claimed(n) or nil) then bad[#bad + 1] = tag .. " 否定 " .. tok .. " 不對" end
                    end
                    for n, key in pairs(CF) do
                        -- ⚠ 不能寫 `claimed(n) and false or …`（and/or 吃掉 false）
                        local want
                        if claimed(n) then want = false else want = MODE[mode].cand and MODE[mode].cand[key] end
                        local got = c and c[key]
                        if got ~= want then
                            bad[#bad + 1] = tag .. " " .. key .. "=" .. tostring(c and c[key])
                        end
                    end
                end
            end
        end
    end
    check("窮舉 5 模式 × 32 × 時長上限：空集合只在模式那一類被認領時、否定只對認領的、沒有自相矛盾", #bad == 0,
        table.concat(bad, "；", 1, math.min(#bad, 5)))

    -- 預設值：隊伍框的減益列有 excludeImportant（開），其他單位沒有；在保留清單裡
    local d = ns.DB.BuildDefaults().units
    check("隊伍預設 excludeImportant ＝ true", d.party.elements.debuffs.excludeImportant == true)
    for _, key in ipairs({ "player", "target", "focus", "boss" }) do
        check(key .. " 沒有 excludeImportant", d[key].elements.debuffs == nil or d[key].elements.debuffs.excludeImportant == nil)
    end
    local inPreserve = false
    for _, path in ipairs(ns.Styles.PRESERVE) do
        if path[1] == "elements" and path[2] == "debuffs" and path[3] == "excludeImportant" then inPreserve = true end
    end
    check("excludeImportant 在保留清單", inPreserve)
    -- 隊伍預設（v43 起減益列篩「全部」、重要減益五類全開）⇒ 打開減益列看到的是重要減益沒顯示的其餘減益，不是空的
    check("隊伍預設的篩選是全部", d.party.elements.debuffs.filterMode == "all")
    check("隊伍預設：減益列全部 ＋ 重要減益全開 ⇒ 有東西可顯示", Row(d.party.elements.debuffs.filterMode, d.party.elements.important) ~= nil)
    -- 舊預設（bossrole）在同樣情況下是空的（那一類全在重要減益那排）——v43 遷移就是為了這個
    check("減益列 bossrole ＋ 重要減益全開 ⇒ 空", Row("bossrole", d.party.elements.important) == nil)
end

------------------------------------------------------------
-- 倒數依剩餘時間上色：DurationColorPoints（設定 → 曲線點列表）與 DurationColorAt（預覽取色）
------------------------------------------------------------
do
    local function P(pts)
        if pts == nil then return "nil" end
        local out = {}
        for i, p in ipairs(pts) do
            out[i] = ("%g:%g,%g,%g,%g"):format(p[1], p[2], p[3], p[4], p[5])
        end
        return table.concat(out, " ")
    end
    local function Colors(warnOn, warnSec, critOn, critSec)
        return {
            normal = { r = 1, g = 1, b = 1 },
            warn = { enabled = warnOn, seconds = warnSec, r = 1, g = 1, b = 0 },
            crit = { enabled = critOn, seconds = critSec, r = 1, g = 0, b = 0 },
        }
    end
    local function E(t, on, colors) return { durationThreshold = t, durationColor = on, durationColors = colors } end
    local function Mono(pts)
        for i = 2, #pts do if not (pts[i][1] > pts[i - 1][1]) then return false end end
        return true
    end

    -- 預設值（門檻 60／警示 10／緊急 3）
    local def = ns.DB.BuildDefaults().units.party.elements.buffs
    local pts = AR.DurationColorPoints(def)
    local want = "0:1,0,0,1 3:1,0,0,1 3.01:1,1,0,1 10:1,1,0,1 10.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0"
    check("預設值的點列表", P(pts) == want, P(pts))

    local function At(x) local r, g, b, a = AR.DurationColorAt(pts, x) return ("%g,%g,%g,%g"):format(r, g, b, a) end
    check("預設：2 秒紅", At(2) == "1,0,0,1", At(2))
    check("預設：3 秒紅", At(3) == "1,0,0,1", At(3))
    check("預設：8 秒黃", At(8) == "1,1,0,1", At(8))
    check("預設：42 秒白", At(42) == "1,1,1,1", At(42))
    check("預設：118 秒隱藏（顏色沿用白）", At(118) == "1,1,1,0", At(118))

    -- 關掉 ＝ 加這個功能以前那條白字 alpha 曲線（一字不差）
    check("關掉：只剩顯示門檻", P(AR.DurationColorPoints(E(60, false, Colors(true, 10, true, 3))))
        == "0:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")
    check("關掉又沒門檻：nil（不綁顏色）", AR.DurationColorPoints(E(nil, false)) == nil)
    check("什麼都沒給：nil", AR.DurationColorPoints(nil) == nil)

    -- 各段可關
    check("只開緊急", P(AR.DurationColorPoints(E(60, true, Colors(false, 10, true, 3))))
        == "0:1,0,0,1 3:1,0,0,1 3.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")
    check("只開警示", P(AR.DurationColorPoints(E(60, true, Colors(true, 10, false, 3))))
        == "0:1,1,0,1 10:1,1,0,1 10.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")
    check("兩段都關：一般色＋門檻", P(AR.DurationColorPoints(E(60, true, Colors(false, 10, false, 3))))
        == "0:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")
    check("秒數 0 當沒開", P(AR.DurationColorPoints(E(60, true, Colors(true, 0, true, 3))))
        == "0:1,0,0,1 3:1,0,0,1 3.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")

    -- 緊急 ≥ 警示：門檻小的管靠近 0 的那截
    check("緊急 10 ＞ 警示 3", P(AR.DurationColorPoints(E(60, true, Colors(true, 3, true, 10))))
        == "0:1,1,0,1 3:1,1,0,1 3.01:1,0,0,1 10:1,0,0,1 10.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")
    check("一樣秒數：緊急優先、只留一段", P(AR.DurationColorPoints(E(60, true, Colors(true, 5, true, 5))))
        == "0:1,0,0,1 5:1,0,0,1 5.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")

    -- 色階門檻超過顯示門檻：截在顯示門檻，隱藏照樣生效
    check("警示 10 ＞ 門檻 5：截在 5", P(AR.DurationColorPoints(E(5, true, Colors(true, 10, true, 3))))
        == "0:1,0,0,1 3:1,0,0,1 3.01:1,1,0,1 5:1,1,0,1 5.01:1,1,0,0 86405:1,1,0,0")
    check("兩段都 ≥ 門檻：只剩最小那段到門檻", P(AR.DurationColorPoints(E(5, true, Colors(true, 30, true, 10))))
        == "0:1,0,0,1 5:1,0,0,1 5.01:1,0,0,0 86405:1,0,0,0")
    check("警示＝門檻：一般色那段消失", P(AR.DurationColorPoints(E(10, true, Colors(true, 10, true, 3))))
        == "0:1,0,0,1 3:1,0,0,1 3.01:1,1,0,1 10:1,1,0,1 10.01:1,1,0,0 86410:1,1,0,0")

    -- 沒有顯示門檻也要能上色（最後一段一路延伸、不隱藏）
    check("沒有門檻：照樣上色", P(AR.DurationColorPoints(E(nil, true, Colors(true, 10, true, 3))))
        == "0:1,0,0,1 3:1,0,0,1 3.01:1,1,0,1 10:1,1,0,1 10.01:1,1,1,1 86410:1,1,1,1")
    check("沒有門檻、兩段都關：一般色常駐", P(AR.DurationColorPoints(E(nil, true, Colors(false, 10, false, 3))))
        == "0:1,1,1,1 86400:1,1,1,1")

    -- 壞掉的存檔：缺表、型別不對、色值超出 0～1 ⇒ 退回預設色、不拋錯
    local okBad, badPts = pcall(AR.DurationColorPoints, E(60, true, { normal = "x", warn = { seconds = 10, r = 2, g = -1 }, crit = 5 }))
    check("壞存檔不拋錯", okBad, badPts)
    check("壞存檔：夾住／退回預設", okBad and P(badPts) == "0:1,0,0,1 10:1,0,0,1 10.01:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0", okBad and P(badPts))
    check("顏色表缺：用預設三色", P(AR.DurationColorPoints(E(60, true, nil))) == "0:1,1,1,1 60:1,1,1,1 60.01:1,1,1,0 86460:1,1,1,0")

    -- 窮舉：秒數遞增、alpha 只在門檻外是 0、門檻內的顏色＝離 0 最近的有開段落
    local bad = {}
    for _, t in ipairs({ false, 3, 5, 10, 60 }) do
        for _, wOn in ipairs({ true, false }) do
            for _, cOn in ipairs({ true, false }) do
                for _, ws in ipairs({ 1, 3, 10, 60, 120 }) do
                    for _, cs in ipairs({ 1, 3, 10, 60, 120 }) do
                        local th = t or nil
                        local p2 = AR.DurationColorPoints(E(th, true, Colors(wOn, ws, cOn, cs)))
                        local tag = ("t=%s w=%s/%s c=%s/%s"):format(tostring(th), tostring(wOn), ws, tostring(cOn), cs)
                        if not (p2 and Mono(p2)) then bad[#bad + 1] = tag .. " 非遞增"
                        else
                            for _, x in ipairs({ 0.5, 2, 4, 9, 30, 59, 61, 200 }) do
                                local r, g, b, a = AR.DurationColorAt(p2, x)
                                local hidden = th and x > th
                                if (a == 0) ~= (hidden and true or false) then bad[#bad + 1] = tag .. " x=" .. x .. " alpha" end
                                if not hidden then
                                    -- 期待色：門檻最小、且 x ≤ 門檻的那段；都不是 ⇒ 白
                                    local er, eg, eb = 1, 1, 1
                                    local best
                                    if cOn and x <= cs then best = cs; er, eg, eb = 1, 0, 0 end
                                    if wOn and x <= ws and (not best or ws < best) then er, eg, eb = 1, 1, 0 end
                                    if r ~= er or g ~= eg or b ~= eb then
                                        bad[#bad + 1] = tag .. (" x=%s got %g,%g,%g"):format(x, r, g, b)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    check("窮舉 5 門檻 × 段落開關 × 秒數：遞增、隱藏只在門檻外、顏色＝最近的有開段落", #bad == 0,
        table.concat(bad, "；", 1, math.min(#bad, 5)))

    -- 預設值：每個單位、四個光環元件裡有的都補上；在保留清單裡
    local units = ns.DB.BuildDefaults().units
    local missing, count = {}, 0
    for key, u in pairs(units) do
        local els = type(u) == "table" and u.elements
        for _, name in ipairs(ns.AURA_ELEMENTS) do
            local e = type(els) == "table" and els[name]
            if type(e) == "table" then
                count = count + 1
                local c = e.durationColors
                if not (e.durationColor == true and type(c) == "table" and type(c.warn) == "table"
                        and c.warn.seconds == 10 and c.crit.seconds == 3 and c.normal.r == 1) then
                    missing[#missing + 1] = key .. "." .. name
                end
            end
        end
    end
    check("預設值：有光環元件的都補上（" .. count .. " 個）", count > 0 and #missing == 0, table.concat(missing, ","))
    check("預設值：每個元件的顏色表是各自一張（不共用參照）",
        units.player.elements.buffs.durationColors ~= units.target.elements.buffs.durationColors)
    local pres = {}
    for _, path in ipairs(ns.Styles.PRESERVE) do
        if path[1] == "elements" and #path == 3 then pres[path[2] .. "." .. path[3]] = true end
    end
    local notKept = {}
    for _, name in ipairs(ns.AURA_ELEMENTS) do
        for _, k in ipairs({ "durationColor", "durationColors" }) do
            if not pres[name .. "." .. k] then notKept[#notKept + 1] = name .. "." .. k end
        end
    end
    check("兩個鍵 × 四個元件都在保留清單", #notKept == 0, table.concat(notKept, ","))
end

print(("AuraRecords_test: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
