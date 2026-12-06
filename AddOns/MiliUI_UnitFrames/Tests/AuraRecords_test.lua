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

print(("AuraRecords_test: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
