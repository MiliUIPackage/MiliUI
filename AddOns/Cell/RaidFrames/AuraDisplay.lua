local _, Cell = ...

-- ============================================================
-- AURA DISPLAY  (Cell, 12.1 "Route A")
--
-- The Blizzard-driven AuraContainer / AuraButton backing for every aura-icon
-- display on a Cell unit button: the central Raid Debuffs indicator, the debuff
-- row, the dispel icons and health-bar highlight, the three cooldown rows, and
-- custom buff-icon indicators.
--
-- In 12.1 an aura's spellId / name / duration / dispel school on a teammate are
-- secret, so classification MUST happen Blizzard-side. We register one AuraGroup
-- per category with a filter string + candidateFilters; Blizzard fills and drives
-- the buttons and calls our initializeFrame to style each one. We never read
-- spellId / expirationTime / dispelName / presence -- membership IS the predicate,
-- and the widgets we hand over are driven by the engine, not by us.
--
-- Mirrors the mechanism validated in-game by Coolinator and DandersFrames v5.
-- Everything is gated behind IsSupported(); when unsupported (Classic, or the
-- widget missing) each caller keeps its legacy path. Every state change is
-- pcall-wrapped and OOC-only so a raid frame is never broken.
--
-- Was RaidDebuffContainer.lua / Cell.RaidDebuffContainer -- renamed once it stopped
-- being about raid debuffs. The Blizzard-API adapters it sits on (capability probe,
-- duration formatter, flow layout, dispel binding, fonts) live in
-- AuraContainerCore.lua; this file is the Cell policy and the lifecycle.
-- ============================================================

local AD = {}
Cell.AuraDisplay = AD

local ACC = Cell.AuraContainerCore
---@type CellFuncs
local F = Cell.funcs

-- 除錯指令（/cell aura …）的輸出出口：進除錯主控台的視窗，不印聊天框。主控台那支檔案
-- 萬一沒載入才退回聊天框，免得指令看起來沒反應。
function AD.Say(...)
    if F.LogCommand then F.LogCommand("aura", ...) else print("|cff33ff99[Cell 光環]|r", ...) end
end
---@type CellIndicatorFuncs
local I = Cell.iFuncs

local pcall, ipairs, pairs, next, tinsert = pcall, ipairs, pairs, next, tinsert
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local issecretvalue = issecretvalue or function() return false end

-- UnitIsUnit answers with a SECRET boolean as soon as the pairing involves a unit you are
-- not allowed to identify -- "boss1" vs "party4" is the one that shows up in the vehicle
-- watcher -- and comparing a secret boolean is an instant Lua error, not a false.
-- Tri-state on purpose: true/false only when the engine actually told us, nil for
-- "not allowed to know", so every caller has to say out loud what it does with doubt.
local function SameUnit(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    if a == b then return true end
    local ok, same = pcall(UnitIsUnit, a, b)
    if not ok or issecretvalue(same) then return nil end
    return same == true
end

-- ============================================================
-- 容器時間線  ->  /cell aura inspect 印出來
--
-- 卡住的光環很少見，而且 /reload 就清掉了，所以平常就記，發作時才有前因可看。
-- 只記容器自己的生命週期：建置、換單位、顯示／隱藏、身分閘、重讀（彈跳）。
-- 不記 UNIT_AURA —— 量太大，光環內容在秘密視窗裡也讀不到；容器的增量更新本來就會處理
-- 移除，會卡幾乎都是「該重讀的時候沒重讀」，那正是這條線記的東西。
-- 參數一律先 tostring，再擋秘密值：格式化秘密值會直接報錯。
-- ============================================================
local TRACE_MAX = 30
local function TraceArg(v)
    if issecretvalue(v) then return "(秘密)" end
    return tostring(v)
end
local function Trace(h, fmt, ...)
    if not h then return end
    local n = select("#", ...)
    local args = { ... }
    for i = 1, n do args[i] = TraceArg(args[i]) end
    local ok, text = pcall(string.format, fmt, unpack(args, 1, n))
    local log = h._trace
    if not log then log = {}; h._trace = log; h._traceHead = 0 end
    h._traceHead = h._traceHead % TRACE_MAX + 1
    log[h._traceHead] = date("%H:%M:%S") .. (InCombatLockdown() and " [戰]" or "") .. " " .. (ok and text or fmt)
end

-- How many single-spell effect slots one indicator may declare before it collapses back to
-- a single shared slot. Each slot is an AuraButton on EVERY unit button, so this is a real
-- per-frame cost, not a config nicety. bars (one row per spell, see BuildEffectBar) gets
-- the manual path's ten -- that is how many rows CreateAura_Bars ever built.
local EFFECT_PER_SPELL_CAP = { default = 8, bars = 10, listOrder = 10 }

-- Blizzard filter tokens (defensive: names differ slightly across PTR builds).
local TOKEN_CC   = "CROWD_CONTROL"
local TOKEN_DISP = "RAID_PLAYER_DISPELLABLE"

-- ============================================================
-- SUPPORT GATE  (see AuraContainerCore.lua for the probe itself)
-- ============================================================

function AD.IsSupported()
    return ACC.IsSupported()
end

-- ============================================================
-- CATEGORY RECORDS
-- One record -> one AuraGroup. Order = display priority (groups render in
-- declaration order and do NOT dedupe against each other, so records must be
-- mutually exclusive to avoid showing an aura twice). "Important-first": the
-- boss/role and priority records claim their auras first with NO negation, and
-- the token records (cc, raid, dispel) subtract them via candidateFilter false
-- flags. This matches DandersFrames v5's IMPORTANT-FIRST precedence.
--
-- opts (from the indicator's ["filters"] table) -- all boolean, default true:
--   filterBossRole, filterPriority, filterCrowdControl, filterRaid, filterDispellable
-- and the two duration options, both default OFF (they change what the row means):
--   filterShort (+ shortSeconds), importantMaxDuration (seconds, or false = no limit).
-- bossBadge (default OFF when absent; Revise fills it in) is not a filter: it marks the
-- boss/role record so its icons wear the corner "!" (see ACC.StyleBossBadge). Nor is
-- dispelBadge (a school set, or false): StyleButton puts the "+" on every icon, per aura.
-- Boss and Role are ONE toggle: isBossOrRoleAura covers both, and no UI ever split them.
--
-- The two DURATION options exist because every category above is a flag Blizzard sets by
-- hand, spell by spell, and misses some (DBM's author: "a good half of boss auras at least
-- were not correctly flagged" on the PTR). The case that forced it: Mythic Coiled Altar,
-- where Gloombomb (1286901, 5 s, the one healers must spot-heal) carries no flag at all and
-- Unnerving Fixation (1285911, 7 DAYS, on eight people) lands in the centre anyway -- not as
-- priority (C_Spell.IsPriorityAura is false for both, checked in game), so by elimination
-- through the boss/role flag, which is exactly what the limit trims. Spell IDs cannot help:
-- ID filtering of debuffs on friendly units is banned outright. Duration is the one thing
-- that tells them apart, and maxDuration is not an identity filter, so it survives secrets.
-- ============================================================

-- all dispel schools, named explicitly so Blizzard never consults the player's spec
-- (DandersFrames Features/Dispel.lua: "All Dispellable must NOT depend on what the
-- player can dispel" -- processedAuraType is secretly player-relative, includeDispelTypes
-- is not).
local ALL_DISPEL_TYPES = ACC.ALL_DISPEL_TYPES

-- ⚠ A rejected filter string used to just make the record vanish. A display whose records
-- all vanish builds no container and renders NOTHING -- silently, with no error, looking
-- exactly like "the addon is broken". Record every rejection so /cab can name it.
AD.rejectedFilters = {}
local function ValidFilter(f)
    if AuraUtil.IsValidFilterString(f) then return true end
    AD.rejectedFilters[f] = (AD.rejectedFilters[f] or 0) + 1
    return false
end

-- Lifecycle counters -> /cab stats. A build is not free and, worse, is not reclaimable:
-- WoW frames cannot be destroyed, so every container we discard stays resident until
-- /reload. `discards` is therefore a running leak count, not just a work count -- if it
-- climbs while nothing but the roster is changing, something is rebuilding that should be
-- re-pointing (see Handle:SetUnit).
-- `parks`/`reuses` are the same counters seen from the other side: a park is a container
-- kept instead of leaked, a reuse is one taken back instead of created. builds+reuses is
-- the total demand; builds alone is what the client actually had to allocate.
AD.stats = {builds = 0, discards = 0, repoints = 0, parks = 0, reuses = 0,
    settles = 0, settleBounced = 0, settleSkipped = 0,
    -- regen queue: who queued (reason -> count), and how long the queue was when the
    -- last / the longest drain started. The producer hunt behind the time-sliced flush.
    deferWhy = {}, flushLast = 0, flushPeak = 0,
    -- lazy groups (see LAZY GROUPS below Build): shells whose groups were declared later,
    -- how many of those declarations happened in combat and how many combat refused, and
    -- the instance-entry prewarm (handles, total ms, sweeps that queued anything)
    lazyAdds = 0, lazyCombatOK = 0, lazyCombatFail = 0,
    prewarmHandles = 0, prewarmMs = 0, prewarmSweeps = 0}

local function BuildRecordsRaw(opts)
    opts = opts or {}

    -- Dispel indicator mode: a single slot/record. dispelByMe (Cell's dispellableByMe):
    --   true  -> only debuffs THIS character can dispel  -> HARMFUL|RAID_PLAYER_DISPELLABLE
    --   false -> ALL dispellable debuffs                 -> HARMFUL + includeDispelTypes
    -- "overlay" = the health-bar highlight, same filter, rendered as a tint (see StyleButton).
    if opts.mode == "dispel" or opts.mode == "overlay" then
        local rec
        if opts.dispelByMe then
            rec = { key = "dispel", filter = "HARMFUL|" .. TOKEN_DISP }
        else
            rec = { key = "dispel", filter = "HARMFUL",
                    candidateFilters = { includeDispelTypes = opts.dispelTypes or ALL_DISPEL_TYPES } }
        end
        if ValidFilter(rec.filter) then return { rec } end
        return {}
    end

    -- Plain debuff indicator mode (Cell's "Debuffs"): every harmful aura, optionally only
    -- the ones this character can dispel.
    --
    -- ⚠ The blacklist rides on excludeSpellIDs, which the client only honours for spells
    -- flagged NeverSecret (CanApplyIdentityCandidateFilters bans ID filtering for harmful
    -- auras on assistable units -- anti-automation). That still covers what the blacklist
    -- is actually for: the noisy always-on debuffs (Exhaustion/Sated and friends), which is
    -- the exact case Blizzard carved the exemption for. Encounter debuffs cannot be
    -- excluded by ID at all -- use maxDuration / excludeDispelTypes for those.
    if opts.mode == "debuff" then
        local base = "HARMFUL"
        if opts.dispelByMe then base = base .. "|" .. TOKEN_DISP end

        -- excludeImportant: subtract whatever the Important Debuffs display is CURRENTLY
        -- claiming, so the same aura is never drawn in both places. It arrives as the five
        -- category booleans read off that indicator (nil/false = nothing to subtract).
        --
        -- Every subtraction here is the exact inverse of the record that display builds, and
        -- all five forms are already load-bearing inside the important mode below: the token
        -- negations in its raid/dispel records, the boolean falses in its notImportant().
        local neg = ""
        local ex = opts.excludeImportant
        if type(ex) == "table" then
            if ex.crowdControl then neg = neg .. "|!" .. TOKEN_CC end
            if ex.raid then neg = neg .. "|!RAID" end
            -- ⚠ Skipped when dispelByMe is on. "Only what I can dispel" plus "none of what I
            -- can dispel" composes to a filter that matches NOTHING, with no error and no
            -- visible reason -- so the explicit "only" wins and the subtraction is dropped.
            if ex.dispellable and not opts.dispelByMe then neg = neg .. "|!" .. TOKEN_DISP end
        end

        -- Fall back toward LESS subtraction, never toward an empty row: an over-full row is
        -- visible and fixable, an empty one reads as "the addon is broken".
        local f
        if ValidFilter(base .. neg) then
            f = base .. neg
        elseif ValidFilter(base) then
            f = base
        elseif ValidFilter("HARMFUL") then
            f = "HARMFUL"
        else
            return {}
        end

        local cf
        local function need() cf = cf or {}; return cf end
        if type(ex) == "table" then
            -- these two have no filter-string token; they are candidateFilter booleans
            if ex.bossRole then need().isBossOrRoleAura = false end
            if ex.priority then need().isPriorityAura = false end
        end
        if type(opts.excludeSpellIDs) == "table" and next(opts.excludeSpellIDs) then
            need().excludeSpellIDs = opts.excludeSpellIDs
        end
        if type(opts.excludeDispelTypes) == "table" and next(opts.excludeDispelTypes) then
            need().excludeDispelTypes = opts.excludeDispelTypes
        end
        if type(opts.maxDuration) == "number" and opts.maxDuration > 0 then
            need().maxDuration = opts.maxDuration
        end
        return { { key = "debuff", filter = f, candidateFilters = cf } }
    end

    -- Buff indicator mode (defensives / externals / custom buff indicators). Friendly-unit
    -- BUFFS may be filtered by spell ID -- the 12.1 ban applies only to debuffs on friendly
    -- units -- so Cell's curated + custom spell lists carry straight over.
    --   castBy = "me"     -> only auras cast by the player ("HELPFUL|PLAYER")
    --   castBy = "others" -> only auras cast by someone else ("HELPFUL|!PLAYER")
    --   anything else     -> any caster
    if opts.mode == "buff" then
        local ids = opts.spellIDs
        -- empty list = match nothing. A bare HELPFUL record would show EVERY buff.
        if type(ids) ~= "table" or next(ids) == nil then return {} end
        -- ⚠ NEVER return nothing when only the refinement is rejected. The caster filter of
        -- a custom buff indicator (castBy, the Healers row) is the ONLY thing in Cell that
        -- asks for HELPFUL|PLAYER / HELPFUL|!PLAYER, so if this build does not accept the
        -- token, those rows go completely blank while every other buff row keeps working.
        -- Showing every caster's buffs from the curated spell list is wrong; showing nothing
        -- is worse AND invisible.
        -- fix from MiliUI: "others" used to fall through to bare HELPFUL here, so a row set
        -- to 其他人 still showed the player's own HoTs.
        local f = (opts.castBy == "me" and "HELPFUL|PLAYER")
            or (opts.castBy == "others" and "HELPFUL|!PLAYER")
            or "HELPFUL"
        if not ValidFilter(f) then
            f = "HELPFUL"
            if not ValidFilter(f) then return {} end
        end
        -- PER-AURA COLOUR (the border effect): the colour belongs to the SPELL, and which
        -- spell matched is exactly what a container will not tell us. So ask a different
        -- question -- declare one slot PER spell, each filtered to that single ID and tinted
        -- at style time. The engine shows whichever one is actually present, and the colour
        -- is right because the slot could only ever have been that spell.
        -- Capped: each slot is a real AuraButton on every unit button, and past a handful the
        -- indicator is really a list, not a highlight. Over the cap it collapses to one slot
        -- in the first spell's colour rather than refusing to render.
        -- bars (one row per spell) is the same shape: a flow group per spell, each one
        -- row wide (GroupBudget), declared in the LIST's order -- on a row display the
        -- order is visible, and the options page promises "priority decreases from top to
        -- bottom". effectSpellOrder carries that order; without it (border) the records
        -- are sorted by key, which is all a single overlapping slot needs.
        -- fix from MiliUI: icons with listOrder on (照法術清單排序) are the same shape without
        -- the colours: spellOrder is the plain ID list, one flow group per spell in that
        -- order. The engine sorts INSIDE a group only, so the group order is the only way to
        -- pin one buff in front of another.
        local spellOrder = type(opts.spellOrder) == "table" and opts.spellOrder or nil
        local perSpell = opts.effectSpellColors
        if type(perSpell) ~= "table" and spellOrder then
            perSpell = {}
            for _, id in ipairs(spellOrder) do perSpell[id] = false end
        end
        if type(perSpell) == "table" then
            local recs, seen = {}, {}
            local function add(id)
                if type(id) == "number" and ids[id] and not seen[id] then
                    seen[id] = true
                    -- fix from MiliUI: a listed spell can land as other aura ids (cast vs aura,
                    -- see F.ExpandAuraIDs). Those ride in the SAME record, so they take its
                    -- colour and its row and cost nothing against the cap -- unless the player
                    -- listed one of them with a colour of its own.
                    local include = F.ExpandAuraIDs({ [id] = true })
                    for auraID in pairs(include) do
                        if auraID ~= id then
                            if perSpell[auraID] ~= nil or seen[auraID] then
                                include[auraID] = nil
                            else
                                seen[auraID] = true
                            end
                        end
                    end
                    recs[#recs + 1] = {
                        key = "eff" .. id, filter = f,
                        candidateFilters = { includeSpellIDs = include },
                        effColor = perSpell[id] or nil,
                    }
                end
            end
            local order = spellOrder or opts.effectSpellOrder
            if type(order) == "table" then
                for _, id in ipairs(order) do add(id) end
            else
                -- fix from MiliUI: the listed spells first (sorted, so which of two claims a
                -- shared aura id does not depend on table order), then whatever is left
                local listed = {}
                for id in pairs(perSpell) do listed[#listed + 1] = id end
                table.sort(listed)
                for _, id in ipairs(listed) do add(id) end
                for id in pairs(ids) do add(id) end
                -- stable order so a park key built from these records does not churn
                table.sort(recs, function(a, b) return a.key < b.key end)
            end
            local cap = spellOrder and EFFECT_PER_SPELL_CAP.listOrder
                or EFFECT_PER_SPELL_CAP[opts.customStyle] or EFFECT_PER_SPELL_CAP.default
            if #recs > 0 and #recs <= cap then
                return recs
            end
        end
        local main = { key = "buff", filter = f, candidateFilters = { includeSpellIDs = ids } }
        -- COLOUR BANDS ("remaining < N%" / "remaining < N sec", rect and block): one
        -- companion slot per band, same filter and same spell list as the main slot. An
        -- AuraButton has exactly ONE SetDurationText binding and the main slot's is the
        -- countdown number, so each band needs a button of its own to carry its |T fill (see
        -- BuildBandSlot). Groups are never de-duplicated against each other, so the same aura
        -- lands in all of them -- which is the point: the slots stack into one box (both
        -- styles are single-slot containers, see IsSlotMode).
        -- ⚠ Threshold and colour are baked into the KEY: the park key is built from the
        -- records, and a band's formatter is frozen once bound, so a parked container must
        -- never come back to a config asking for a different threshold or colour.
        local rb = opts.effectBands
        if type(rb) == "table" and (opts.customStyle == "rect" or opts.customStyle == "block"
            or opts.customStyle == "bar") then
            -- one companion slot per TYPE, however many thresholds it has: they are steps
            -- of one colour curve. The whole list goes into the key.
            local function listKey(list)
                local parts = {}
                for i, b in ipairs(list) do
                    local c = b.color
                    parts[i] = string.format("%s=%.3f,%.3f,%.3f,%.3f", tostring(b.thr), tonumber(c[1]) or 1,
                        tonumber(c[2]) or 1, tonumber(c[3]) or 1, tonumber(c[4]) or 1)
                end
                return table.concat(parts, ";")
            end
            local recs = { main }
            for _, kind in ipairs({ "pct", "sec" }) do
                local list = rb[kind]
                if type(list) == "table" and #list > 0 then
                    recs[#recs + 1] = {
                        key = "band_" .. kind .. ":" .. listKey(list), filter = f,
                        candidateFilters = { includeSpellIDs = ids },
                        band = { kind = kind, list = list },
                    }
                end
            end
            return recs
        end
        return { main }
    end

    local function on(k) local v = opts[k]; return v == nil or v end -- default true

    local bossRole = on("filterBossRole")
    local priority = on("filterPriority")
    local cc   = on("filterCrowdControl")
    local raid = on("filterRaid")
    local disp = on("filterDispellable")
    -- default OFF, unlike the five above: absent must not switch it on
    local short = opts.filterShort == true

    -- Long-debuff limit on the two FLAG categories only. Crowd control and the dispel
    -- tokens are deliberately exempt: "needs dispelling" and "cannot act" matter however
    -- long they last, and plenty of dispellable debuffs have no duration at all (they
    -- last until dispelled -- maxDuration hides permanent auras outright).
    local limit = opts.importantMaxDuration
    if type(limit) ~= "number" or limit <= 0 then limit = nil end

    local records = {}

    -- SHORT: the debuffs Blizzard left unflagged. Declared FIRST because what it catches is
    -- by definition about to expire -- a bomb marker is the thing to look at for its five
    -- seconds -- and pinned to ONE slot (FIXED_BUDGET) so it never takes the full `num`
    -- away from the boss/role group below it.
    --   * NPC-caused only (isFromPlayerOrPlayerPet = false): keeps enemy players' short
    --     slows and DoTs out of the row in PvP.
    --   * Negates EVERY other category, enabled or not, so it is exactly "no flag at all".
    --     A category the user switched off stays out of the centre instead of sneaking back
    --     in through here, and nothing is lost: the debuff row only subtracts ENABLED
    --     categories, so those auras are still drawn there.
    --   * Cannot be subtracted from the debuff row (there is no minDuration), so these
    --     auras show in both places. Duplicated is visible; vanished is not.
    if short then
        local secs = tonumber(opts.shortSeconds) or 8
        records[#records + 1] = {
            key = "short",
            filter = "HARMFUL|!" .. TOKEN_CC .. "|!RAID|!" .. TOKEN_DISP,
            candidateFilters = {
                isBossOrRoleAura = false, isPriorityAura = false,
                isFromPlayerOrPlayerPet = false, maxDuration = secs,
            },
        }
    end

    -- set when the boss/role record was declared, so the lower records can subtract it
    local importantFlag
    if bossRole then
        importantFlag = "isBossOrRoleAura"
        records[#records + 1] = {
            key = "bossrole", filter = "HARMFUL",
            candidateFilters = { isBossOrRoleAura = true, maxDuration = limit },
            -- 首領技能驚嘆號: every icon this group creates wears the corner badge. The group
            -- can only ever show boss/role debuffs, so the badge needs no read of the aura.
            badge = opts.bossBadge == true or nil,
        }
    end

    local priorityDeclared = false
    if priority then
        priorityDeclared = true
        local cf = { isPriorityAura = true, maxDuration = limit }
        if importantFlag then cf[importantFlag] = false end
        records[#records + 1] = { key = "priority", filter = "HARMFUL", candidateFilters = cf }
    end

    -- subtract whichever important records were declared (fresh table each call)
    local function notImportant(extra)
        extra = extra or {}
        if importantFlag then extra[importantFlag] = false end
        if priorityDeclared then extra.isPriorityAura = false end
        return extra
    end

    if cc then
        records[#records + 1] = {
            key = "cc", filter = "HARMFUL|" .. TOKEN_CC,
            candidateFilters = notImportant(),
        }
    end
    if raid then
        -- exclude cc so a CC that also carries RAID stays in the cc record
        local f = "HARMFUL|RAID" .. (cc and ("|!" .. TOKEN_CC) or "")
        records[#records + 1] = { key = "raid", filter = f, candidateFilters = notImportant() }
    end
    if disp then
        local f = "HARMFUL|" .. TOKEN_DISP
            .. (cc and ("|!" .. TOKEN_CC) or "")
            .. (raid and "|!RAID" or "")
        records[#records + 1] = { key = "dispel", filter = f, candidateFilters = notImportant() }
    end

    -- prune records whose filter string the client rejects (unknown token)
    local out = {}
    for _, rec in ipairs(records) do
        if ValidFilter(rec.filter) then
            out[#out + 1] = rec
        end
    end
    return out
end

-- ============================================================
-- CANONICAL FILTER STRINGS
--
-- The engine batches aura parsing per container BY THE FILTER STRING, and two of them share
-- one parse only when the strings are byte-identical. Everything above builds these by
-- concatenation, in whatever order each branch happens to append -- so
-- "HARMFUL|RAID|!CROWD_CONTROL" and "HARMFUL|!CROWD_CONTROL|RAID" mean exactly the same
-- thing and get scanned twice, once per spelling.
--
-- One canonical order fixes that for free: polarity first (the engine wants it there), then
-- everything else alphabetically, with a negation sorted directly after its bare token so
-- "!RAID" never drifts away from "RAID".
--
-- ⚠ Applied AFTER ValidFilter, deliberately. Validation runs on the string each branch
-- actually composed, so a rejected token is still reported against the spelling that was
-- written -- and reordering a token set never changes whether it is valid.
-- ============================================================
local filterCanonCache = {}

local function CanonFilter(f)
    if type(f) ~= "string" or f == "" then return f end
    local cached = filterCanonCache[f]
    if cached then return cached end

    local base, rest = nil, {}
    for token in f:gmatch("[^|]+") do
        if token == "HELPFUL" or token == "HARMFUL" then
            base = token
        else
            rest[#rest + 1] = token
        end
    end
    table.sort(rest, function(a, b)
        local ka = a:sub(1, 1) == "!" and (a:sub(2) .. "!") or a
        local kb = b:sub(1, 1) == "!" and (b:sub(2) .. "!") or b
        return ka < kb
    end)

    local out
    if base and #rest > 0 then
        out = base .. "|" .. table.concat(rest, "|")
    elseif base then
        out = base
    else
        out = table.concat(rest, "|")
    end
    filterCanonCache[f] = out
    return out
end
AD.CanonFilter = CanonFilter

local function BuildRecords(opts)
    local records = BuildRecordsRaw(opts)
    for i = 1, #records do
        records[i].filter = CanonFilter(records[i].filter)
    end
    return records
end
AD.BuildRecords = BuildRecords

-- ============================================================
-- IDENTITY GATE  (12.1 -- why a whitelist row silently shows EVERY buff)
--
-- include/excludeSpellIDs are only consulted inside Blizzard's
-- CanApplyIdentityCandidateFilters, and for a HELPFUL pool that check requires
-- UnitCanAssist("player", unit). A FAILED check does not reject the aura -- it skips the
-- ID filters WHOLESALE, so the pool fails OPEN and every buff renders. Nothing errors,
-- the filter string is still right, and /cab inspect still prints +cf{includeSpellIDs}:
-- the row just fills with food buffs.
--
-- Assist flips false for a cross-faction group member outside instanced content, for a
-- duel partner, and -- the one everybody hits -- for the duration of a CINEMATIC, which
-- fires UNIT_FACTION. 12.1 forces a cinematic on first login, which is why "it was fine
-- on the PTR, it's broken on live" and why the three curated rows all broke at once.
-- (Mechanism found and documented by DandersFrames v5; same finding, same fix.)
--
-- ⚠ THE ENGINE DOES NOT RE-PARSE WHEN ASSIST COMES BACK. It re-parses when an aura
-- CHANGES, so the unfiltered pool simply stays -- which is why /reload is the only thing
-- that ever "fixed" it. Recovery needs an explicit bounce (Handle:GateRefresh), not just
-- a visibility flip.
--
-- "Only mine" pools (HELPFUL|PLAYER, our castBy = "me") have a SECOND fail-open
-- condition: for a unit outside your visible world (a different instance/phase) the
-- engine cannot attribute a caster, so "mine" passes every caster's auras while
-- UnitCanAssist stays true. Signal for that one is UnitIsVisible. "Others" pools
-- (HELPFUL|!PLAYER, castBy = "others") lean on the same attribution, so they ride the same
-- gate (RecordSourceRelative strips the "!").
--
-- HARMFUL pools have their own ID gate (UnitCanAttack, and ID filtering on a friendly
-- unit's debuffs is banned outright anyway -- see the debuff mode above), so they never
-- lose a whitelist the way a buff row does. They are NOT exempt from the fallout, though:
-- when the engine refuses to resolve a unit's identity AT ALL it drops the entire
-- candidateFilters payload, booleans included, and the HARMFUL rows lean on those just as
-- hard (see RecordUsesCandidateFilters). Offline proved that; a cross-faction party member
-- is handled the same way here -- user call: an empty row beats a wrong one.
--
-- FAIL DIRECTION when a vulnerable row is caught in the gate (cinematic / loading /
-- cross-faction / phase):
--   SHOW  (false) -- keep the row up and eat a moment of unfiltered icons. The original
--                    12.1 default: a wrongly-hidden row was judged worse than garbage.
--   HIDE  (true)  -- render nothing until the whitelist is trustworthy again. User
--                    preference: an empty row beats a food-buff-filled one.
-- Recovery is the same GateRefresh bounce either way, so HIDE self-corrects the instant
-- assist/visibility comes back; the only cost is a legit row can blink out for the length
-- of one confirmed-false probe. Only CONFIRMED fail-open is flipped (definite non-secret
-- false, plus the cinematic latch) -- genuine doubt (secret value, pcall failure, no unit)
-- still falls to SHOW, so normal secret-aura combat never blanks a row.
local GATE_FAIL_CLOSED = true
-- ============================================================

local function RecordVulnerableToIdentityGate(rec)
    local f = rec.filter
    if type(f) ~= "string" or not f:find("HELPFUL", 1, true) then return false end
    local cf = rec.candidateFilters
    -- ⚠ "HELPFUL|PLAYER" is NOT immune. The PLAYER token narrows the query, but the
    -- spell-ID whitelist is still skipped -- a "my buffs" row degrades to "anything I
    -- cast", which is exactly what the Healers row did.
    return (cf and (cf.includeSpellIDs or cf.excludeSpellIDs)) and true or false
end

-- A record whose CORRECTNESS rests on candidateFilters, whatever the pool. The two
-- predicates above are about the HELPFUL identity gate; this one exists for the OFFLINE
-- case, where the engine drops candidateFilters wholesale for a unit it can no longer
-- resolve -- and Cell's HARMFUL rows lean on them just as hard as the buff rows do:
--   * the debuff row's blacklist rides on excludeSpellIDs (Ghost / Resurrecting /
--     Exhaustion -- exactly what a disconnected, usually dead player is wearing), and
--   * every "already claimed by the row above" subtraction is a candidateFilter boolean
--     (isBossOrRoleAura = false, isPriorityAura = false), so losing them double-draws the
--     same debuff in the central row AND the debuff row.
-- Pure filter-string records (the dispel icons, the health-bar overlay) have nothing to
-- lose here and are deliberately NOT flagged -- they keep working while a member is offline.
local function RecordUsesCandidateFilters(rec)
    local cf = rec.candidateFilters
    return (type(cf) == "table" and next(cf) ~= nil) and true or false
end

local function RecordSourceRelative(rec)
    local f = rec.filter
    if type(f) == "string" then
        for token in f:gmatch("[^|%s]+") do
            if (token:gsub("^!", "")) == "PLAYER" then return true end
        end
    end
    local cf = rec.candidateFilters
    return (cf and cf.isFromPlayerOrPlayerPet ~= nil) and true or false
end

-- ============================================================
-- BUTTON STYLING  (initializeFrame)
-- Build FRESH regions as children of the button (never reparent an existing
-- scripted widget -- forbidden-aspect inheritance blocks it). Then hand each
-- region to Blizzard's inbound setters. Never read spellId/duration/count.
-- ============================================================

-- The duration formatter, the dispel-texture binding and the font applier all live in
-- AuraContainerCore.lua now -- they used to exist twice, once here and once in the
-- bridge, and the two copies had already drifted (different countdown format, and the
-- bridge never read CellDB.debuffTypeColor at all).
local ApplyFont = ACC.ApplyFont
local BindDispelTexture = ACC.BindDispelTexture

-- ============================================================
-- ICON RENDERING -- one look, everywhere
--
-- Cell's I.CreateAura_BorderIcon shape: the Cooldown covers the WHOLE button and the
-- icon sits in an inset child frame ABOVE it, so only the outer ring shows and the
-- countdown reads as a border draining clockwise. Every icon display uses it -- the
-- central raid debuffs, the debuff row, the cooldown rows and custom buff icons.
--
-- ⚠ The colour is on the STATIC ring and the swipe is what EATS it, not the other way
-- round. That inversion is forced, not stylistic: SetSwipeColor takes a literal RGB and
-- an AuraButton never tells us the dispel school, so a coloured swipe could not be
-- school-coloured. A static texture can -- Blizzard vertex-tints it for us, blind.
--
-- So the ring colour is:
--   dispel school present -> the user's own palette colour (CellDB.debuffTypeColor)
--   no school, HARMFUL    -> plain debuff red, also from the palette ("none")
--   no school, HELPFUL    -> green
-- cfg.borderColor overrides the last two (custom indicators with their own 顏色 setting),
-- and the swipe grows over whatever it is in SPENT_COLOR as the aura runs out.
-- cfg.fixedRing (the per-indicator 邊框顏色 = custom) overrides the first one as well: the
-- school tint is never bound, so cfg.borderColor is the ring for every aura.
-- ============================================================

-- Deliberately dark. This started at {0, 0.9, 0.2} and was dialled down because a bright
-- green ring visually swamps the icon inside it at 12-20px.
local BUFF_GREEN  = { 0, 0.55, 0.15, 1 }
-- what the ring turns into as it drains -- black, i.e. Cell's ordinary icon border
local SPENT_COLOR = { 0, 0, 0, 1 }

-- ============================================================
-- EFFECT SLOTS  (the answer to "presence is secret")
--
-- An effect indicator (colour tint, frame border, rect, texture) renders aura PRESENCE
-- rather than an icon, and presence is exactly what 12.1 took away -- which is why these
-- froze on the manual scan path for a whole encounter.
--
-- The way out is to stop asking. Declare an AddAuraSlot, let the engine own the slot
-- button's visibility, and BUILD THE EFFECT ONTO THAT BUTTON: the tint/border/texture is
-- a child of the button, so it appears and disappears with the aura and nothing on our
-- side ever reads whether the aura is there. The whole chain
-- (handle.frame -> host -> AuraContainer -> slot button) is SetAllPoints, so anchoring
-- handle.frame at the health bar puts the effect on the health bar.
--
-- Usually that is one slot. Where the colour belongs to the SPELL rather than to the
-- indicator (border), it is one slot PER spell instead -- see BuildRecords: the slot could
-- only ever have been that one spell, so its colour is knowable without reading anything.
--
-- Three rules, all learned the hard way (and all of them fail SILENTLY):
--   1. Every region is created in the initializeFrame window (StyleButton's first pass on
--      a button). Outside it the engine denies calls on the button subtree and the pcall
--      swallows the denial, so "create it in the apply pass" builds nothing, ever.
--   2. Nothing is READ back from the button afterwards -- not a level, not a rect. Set it
--      at creation and leave it.
--   3. No Lua-driven animation: OnUpdate / AnimationGroup attach inside the subtree but
--      never tick (onUpdateMode is disabled and inherits). Effects are static. Anything
--      time-based must come from the engine (SetDurationCooldown / SetDurationBar /
--      AddPandemicRegion) or not at all -- "fade out as it expires" is gone with the
--      remaining duration.
--      ⚠ Disputed for the AnimationGroup half: DandersFrames v5.3.3 (AuraContainer.lua
--      header, note 6, 2026-08-27) found that a DECLARATIVE group built and Play()ed inside
--      the window keeps running C-side, secret or not -- only scripts are dead. The
--      container glow (StyleGlow) now relies on exactly that; /cab probe anim (A1/A2)
--      is the in-game check.
--
-- The engine-driven exceptions, on rect and on block (block is not an effect slot style --
-- it keeps its own StyleButton branch with a swipe -- but it is single-slot too, see IsSlotMode):
--   * Pandemic fill (12.1.5). We hand the engine a texture with AddPandemicRegion and it
--     SetShown()s it while the aura sits in its Pandemic window (recasting would waste none
--     of the remaining time). The region is stamped SecretAspect.Shown, so we never read
--     whether it is showing and never Show/Hide it again; turning the option off is a
--     rebuild (pandemicOn is structural), never a Hide.
--   * The "remaining < N%" / "< N sec" colour bands. A texture has no colour curve, so each
--     band is a FontString holding an inline |T fill, bound with SetDurationText to a
--     breakpoint formatter that the engine evaluates against the secret remaining value
--     (fill below the threshold, "" above it). Two things shape it: an AuraButton has only
--     ONE SetDurationText binding (taken by the countdown), so every band rides its own
--     companion slot; and an inline |T does not render at the size asked for (the factor
--     varies by setup), so the escape is oversized and CLIPPED to the box by its holder.
--     See COLOUR BANDS below.
-- ============================================================
local EFFECT_SLOT_STYLES = {
    color   = true,   -- health-bar / unit-button tint
    border  = true,   -- ring around the unit button
    rect    = true,   -- filled rectangle with a border
    texture = true,   -- arbitrary texture / atlas
    bar     = true,   -- progress bar: an engine-driven StatusBar (see BuildEffectBar)
    -- NOT here: bars (進度條組). It draws the same bar per aura, but as a FLOW of one-row
    -- groups (one per spell, see BuildRecords), so it is a grid like icons, not a slot.
}
AD.EFFECT_SLOT_STYLES = EFFECT_SLOT_STYLES

-- Single-slot containers: one AddAuraSlot filling the handle frame, no flow layout.
-- The dispel health-bar highlight (mode "overlay") was the first of these; the effect
-- styles are the same shape with a different visual.
-- block is one too, though it is not an effect style (it keeps its countdown, stack and
-- swipe in its own StyleButton branch): it only ever shows ONE box (Custom.lua attaches it
-- with num 1), and its colour-band companion slots must STACK on that box. In a flow
-- layout every group is laid out after the previous one, so a band would land beside the
-- block instead of on it.
local function IsSlotMode(cfg)
    if not cfg then return false end
    return cfg.mode == "overlay" or cfg.customStyle == "block"
        or (cfg.customStyle ~= nil and EFFECT_SLOT_STYLES[cfg.customStyle] == true)
end
AD.IsSlotMode = IsSlotMode

-- Seconds-based colour curve for a countdown: hard bands built from a base colour + a list of
-- { sec, color } thresholds. The C side samples it against the SECRET remaining duration, so
-- we never read the time. Bands are made with close-point pairs (a 0.01s gap) so the colour
-- SWITCHES at each threshold instead of gradient-ramping (matching Cell's native behaviour).
local function BuildCountdownColorCurve(base, thresholds)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    if not thresholds or #thresholds == 0 then return nil end
    table.sort(thresholds, function(a, b) return a.sec < b.sec end)
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then return nil end
    local function col(c) return CreateColor(c[1], c[2] or 1, c[3] or 1, c[4] or 1) end
    local baseC = (type(base) == "table" and type(base[1]) == "number") and col(base) or CreateColor(1, 1, 1, 1)
    local added = pcall(function()
        -- [0,t1]=c1  (t1,t2]=c2  ...  (tN, inf)=base ; smallest threshold is the most urgent
        local prev = 0
        for _, th in ipairs(thresholds) do
            local c = col(th.color)
            curve:AddPoint(prev, c)
            curve:AddPoint(th.sec, c)
            prev = th.sec + 0.01
        end
        curve:AddPoint(prev, baseC)
        curve:AddPoint(prev + 86400, baseC)
    end)
    if not added then return nil end
    return curve
end

-- Build the SetDurationText textColor { curve, property } from the indicator's colours config.
-- cfg.durationColors is a NORMALISED { base = {r,g,b,a}, sec = {en, secThr, {r,g,b,a}} } spec
-- (AttachBuffContainer flattens text's vs block's differing raw layouts into this). baseOverride
-- lets the block use a readable number colour instead of its fill. nil when the seconds band is
-- disabled/absent.
local function BuildDurColorOpt(cfg, baseOverride)
    if not (Enum and Enum.DurationTextBindingProperty) then return nil end
    local dc = cfg.durationColors
    if type(dc) ~= "table" or type(dc.thresholds) ~= "table" or #dc.thresholds == 0 then return nil end
    local curve = BuildCountdownColorCurve(baseOverride or dc.base, dc.thresholds)
    if not curve then return nil end
    return { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration }
end

-- Blizzard-rendered countdown number (centre) + stack count (corner), handed off blind.
-- Shared by the block/text custom styles; the default icon branch keeps its OWN inline copy
-- because there it interleaves with icon/cooldown frame-level assignment.
-- durColorOpt (optional): SetDurationText textColor { curve, property } for colour-by-time.
-- keepAnchor: place the number at the font's own anchor/offset instead of the icon's forced
-- centre (the bar's duration font carries one: RIGHT by default, opposite the stack's LEFT).
local function BindDurStack(button, cfg, base, durColorOpt, keepAnchor)
    if not button.dfDur then
        button.dfDurHolder = CreateFrame("Frame", nil, button)
        button.dfDurHolder:SetAllPoints(button)
        button.dfDur = button.dfDurHolder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
        button.dfDur:SetPoint("CENTER")
    end
    button.dfDurHolder:SetFrameLevel(base + 6)
    ApplyFont(button.dfDur, button.dfDurHolder, cfg.durationFont, not keepAnchor)

    if not button.dfStack then
        button.dfStackHolder = CreateFrame("Frame", nil, button)
        button.dfStackHolder:SetAllPoints(button)
        button.dfStack = button.dfStackHolder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
        button.dfStack:SetPoint("BOTTOMRIGHT", 2, -1)
    end
    button.dfStackHolder:SetFrameLevel(base + 7)
    ApplyFont(button.dfStack, button.dfStackHolder, cfg.stackFont)

    -- ⚠ SetApplicationCount with EMPTY opts, NEVER a formatter: Blizzard runs
    -- formatter:FormatNumber on the SECRET stack in Lua and bricks the container.
    if button.dfStack and button.SetApplicationCount and not button._boundStack
        and cfg.showStack ~= false then
        button:SetApplicationCount(button.dfStack, {})
        button._boundStack = true
    end
    if button.dfDur and button.SetDurationText and not button._boundDur then
        local fmt = ACC.GetDurationFormatter(cfg.showDuration)
        if fmt then
            local opts = { textFormatter = fmt }
            if durColorOpt then opts.textColor = durColorOpt end
            -- textColor {curve,property} is only honoured on build 68914+; an older client may
            -- refuse the option table, so fall back to plain text rather than drop the number.
            if not pcall(button.SetDurationText, button, button.dfDur, opts) then
                pcall(button.SetDurationText, button, button.dfDur, { textFormatter = fmt })
            end
            button._boundDur = true
        end
    end
end

-- ============================================================
-- EFFECT SLOT RENDERING
--
-- One slot button, one static visual built onto it. Read the EFFECT SLOTS note above
-- before touching anything here -- especially rule 1 (create in the window) and rule 3
-- (nothing animates).
--
-- Every region hangs off a holder frame we create on the button rather than off the button
-- itself: a holder is ours, so its colours can still be written later (the class-colour
-- refresh does exactly that), while the button's own methods are denied outside the window.
-- ============================================================

-- Resolve a {r,g,b,a} array, with a fallback for a malformed/absent entry.
local function ColorOr(c, fr, fg, fb, fa)
    if type(c) == "table" and type(c[1]) == "number" then
        return c[1], c[2] or 0, c[3] or 0, c[4] or 1
    end
    return fr, fg, fb, fa
end

-- The colour a `color` indicator settles on. Its time-varying modes cannot survive here --
-- change-over-time reads the remaining duration, which is secret -- so each collapses onto
-- the shade it would show at full duration. class-color is resolved live (see
-- Handle:RefreshEffectTint); everything else is baked at style time.
local function EffectColorFor(handle, cfg)
    local colors = cfg.effectColors
    local kind = type(colors) == "table" and colors[1] or "solid"
    if kind == "class-color" then
        -- Resolved from the UNIT, so it changes with no config change at all: SetContainerUnit
        -- stamps handle._effClassColor and Handle:RefreshEffectTint repaints the live texture.
        -- ⚠ Deliberately NOT in config -- ParkKey hashes config, so a class colour in there
        -- would give every class its own park bucket and destroy reuse for the one style that
        -- does not need a rebuild to change colour.
        return ColorOr(handle._effClassColor, 0.5, 0.5, 0.5, 1)
    end
    if kind == "change-over-time" then
        -- colors[4] is the "plenty of time left" colour; [5]/[6] are the percent/seconds
        -- bands, and neither can fire without a readable countdown.
        return ColorOr(colors[4], 0, 1, 0, 1)
    end
    return ColorOr(colors and colors[2], 0, 1, 0, 1)
end

local function BuildEffectColor(handle, button, cfg)
    local holder = button.dfEffHolder
    if not holder then
        holder = CreateFrame("Frame", nil, button)
        holder:SetAllPoints(button)
        button.dfEffHolder = holder
        button.dfEffTex = holder:CreateTexture(nil, "ARTWORK")
        button.dfEffTex:SetAllPoints(holder)
        button.dfEffGrad = holder:CreateTexture(nil, "ARTWORK")
        button.dfEffGrad:SetAllPoints(holder)
    end

    local colors = cfg.effectColors
    local kind = type(colors) == "table" and colors[1] or "solid"
    local tex, grad = button.dfEffTex, button.dfEffGrad

    if kind == "gradient-vertical" or kind == "gradient-horizontal" then
        tex:Hide()
        grad:SetTexture(Cell.vars.whiteTexture)
        local r1, g1, b1, a1 = ColorOr(colors[2], 0, 1, 0, 1)
        local r2, g2, b2, a2 = ColorOr(colors[3], 0, 1, 0, 0)
        grad:SetGradient(kind == "gradient-vertical" and "VERTICAL" or "HORIZONTAL",
            CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
        grad:Show()
    else
        grad:Hide()
        -- The player's own statusbar texture, matching what the manual path drew. Read here
        -- (style time) rather than on an OnShow hook: script handlers are forbidden on this
        -- subtree, and an appearance change rebuilds the container anyway.
        tex:SetTexture(Cell.vars.texture)
        local r, g, b, a = EffectColorFor(handle, cfg)
        tex:SetVertexColor(r, g, b, a)
        tex:Show()
    end
end

local function BuildEffectBorder(handle, button, cfg)
    -- Cell's border ring is a full-rect texture with a mask punched out of the middle,
    -- plus a second, larger-masked black texture underneath for the outline. Masks are
    -- pure rendering, so the whole thing survives the forbidden subtree untouched.
    local thickness = cfg.effectThickness or 2
    local holder = button.dfEffHolder
    if not holder then
        holder = CreateFrame("Frame", nil, button)
        holder:SetAllPoints(button)
        button.dfEffHolder = holder

        local mask = holder:CreateMaskTexture()
        mask:SetTexture(Cell.vars.emptyTexture, "CLAMPTOWHITE", "CLAMPTOWHITE")
        button.dfEffMask = mask
        local tex = holder:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(holder)
        tex:SetTexture(Cell.vars.whiteTexture)
        tex:AddMaskTexture(mask)
        button.dfEffTex = tex

        local mask2 = holder:CreateMaskTexture()
        mask2:SetTexture(Cell.vars.emptyTexture, "CLAMPTOWHITE", "CLAMPTOWHITE")
        button.dfEffMask2 = mask2
        local tex2 = holder:CreateTexture(nil, "ARTWORK", nil, -1)
        tex2:SetAllPoints(holder)
        tex2:SetColorTexture(0, 0, 0)
        tex2:AddMaskTexture(mask2)
    end

    local m, m2 = button.dfEffMask, button.dfEffMask2
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", holder, "TOPLEFT", thickness, -thickness)
    m:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -thickness, thickness)
    m2:ClearAllPoints()
    m2:SetPoint("TOPLEFT", holder, "TOPLEFT", thickness + CELL_BORDER_SIZE, -thickness - CELL_BORDER_SIZE)
    m2:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -thickness - CELL_BORDER_SIZE, thickness + CELL_BORDER_SIZE)

    -- per-spell slot colour first (see BuildRecords), then the indicator-level fallback
    local r, g, b, a = ColorOr(button._adEffColor or cfg.effectColors, 1, 0, 0, 1)
    button.dfEffTex:SetVertexColor(r, g, b, a)
end

-- ============================================================
-- COLOUR BANDS  ("remaining < N%" / "remaining < N sec", rect and block, on the container path)
--
-- A texture has no colour curve, but a FontString bound with SetDurationText has a
-- formatter, and a NumericRuleFormatter picks a format string per breakpoint IN C, against
-- the secret remaining value. So each band is a FontString whose only possible texts are an
-- inline |T fill (below the threshold) or "" (at/above it) -- the engine chooses, we never
-- read anything. (DandersFrames v5.3.3's expiry fill; see the aura-containers note.)
--
-- Why a companion SLOT per band instead of two more FontStrings on the main button: an
-- AuraButton has exactly ONE SetDurationText binding (CustomAuraButtonSharedMixin keeps a
-- single durationText), and the main slot's is the countdown number. The companion slots use
-- the main slot's filter and spell list, so the same aura shows in all of them and they
-- stack into one box (see BuildRecords).
--
-- Stacking inside a rect / block, bottom -> top, as offsets from the slot button's level:
--   fill    rect: dfEffHolder (CreateFrame puts it at +1 on its own, border on the same frame)
--           block: dfBlock, a BACKGROUND texture on the button itself (+0)
--   border  block: dfBlockBorder (+1, edge only)
--   pct band, Pandemic fill, sec band
--   swipe   block only (dfMask, a VERTICAL shadow falling from the top via SetDurationBar):
--           ABOVE the bands, so the elapsed part goes black and the part still to run shows
--           whichever band colour is current -- the preview's look (CELL_COOLDOWN_STYLE)
--   countdown text +6, stack +7 (BindDurStack)
-- The order matches the preview's priority in Base.lua's Rect_OnUpdateColor and
-- Block_OnUpdate_Duration (sec > Pandemic > pct > normal). Every layer above the border is
-- inset by CELL_BORDER_SIZE, so nothing ever covers the edge.
-- ============================================================
local EFFECT_LAYER = { border = 1, pct = 2, pandemic = 3, sec = 4, swipe = 5 }

-- The part of an engine-driven bar that is still to run (the bar custom style, see
-- BuildEffectBar). The StatusBar is handed over with the default direction (elapsed time)
-- and ReverseFill, so its own texture is the ELAPSED part growing in from the far end; what
-- remains is the span from the bar's near edge to that texture's near edge. Pure anchoring:
-- the engine moves the texture every frame, the anchor follows, and nothing here ever
-- reads a value. Shared by the bar's own fill and by its colour bands (BuildBandSlot), so
-- a band recolours the remaining part only -- which is what the manual bar did.
local function AnchorBarRemaining(region, bar, tex, vertical)
    region:ClearAllPoints()
    if vertical then
        -- ReverseFill + VERTICAL = the elapsed texture hangs from the top (same recipe as
        -- block's shadow); the remainder is the bottom span
        region:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT")
        region:SetPoint("TOPRIGHT", tex, "BOTTOMRIGHT")
    else
        region:SetPoint("TOPLEFT", bar, "TOPLEFT")
        region:SetPoint("BOTTOMRIGHT", tex, "BOTTOMLEFT")
    end
end

local BuildBandSlot
do  -- local-budget block: the band helpers are only reachable through BuildBandSlot
    -- HOW A BAND IS DRAWN (2026-12-11; the |T fill this used to be stopped rendering on
    -- 12.1.7 -- the binding was accepted, nothing was drawn, no error):
    -- the FontString's TEXT is constant, a row of solid squares from our own font
    -- (Media/Fonts/band.ttf: every digit is a filled box, see .claude/scripts/
    -- cell-band-font.py), and the engine picks its COLOUR through SetDurationText's
    -- textColor curve -- the same binding the countdown number's colour-by-time uses. The
    -- curve is a step per threshold (most urgent = smallest first) and alpha 0 above the
    -- largest one, so all thresholds of one type live on ONE companion slot.
    -- Everything below was measured in game, one build at a time; do not "simplify":
    --  * the row is centred on the box, drawn at the size asked, and tiles seamlessly along
    --    the line; a line break in the formatter's text does nothing (one row, always). So
    --    height comes from the font size alone (1.6x the box) and width from the column
    --    count (3x the box); the holder clips the rest.
    --  * RemainingPercent's scale is undocumented, so the curve answers for both 0-1 and
    --    0-100 (see BandCurve).
    --  * the font must NOT be loaded inside initializeFrame (see BandFont).
    --  * levels and anchors come from the MAIN slot's button (see BuildBandSlot).
    local BAND_FONT = "Interface\\AddOns\\Cell\\Media\\Fonts\\band.ttf"
    local BAND_OVERSCAN = 3
    local ceil, max, min, format = math.ceil, math.max, math.min, string.format

    -- ⚠ The font is NEVER loaded from inside initializeFrame. In game a
    -- FontString:SetFont(band.ttf) made there at login returned false on every button,
    -- and so did the first load of a Font object -- the file only becomes usable a moment
    -- later. So it is loaded here, at addon load, into one Font object per size, and a
    -- band FontString only ever does SetFontObject: it follows its font object, so a load
    -- that lands late still reaches buttons bound while it was missing. A size that
    -- failed is retried on the next ask and by the timers below.
    local bandFonts = {}
    local BAND_FONT_MIN, BAND_FONT_MAX = 8, 96
    local function BandFont(size)
        local f = bandFonts[size]
        if not f then
            f = CreateFont("CellBandFont" .. size)
            bandFonts[size] = f
        end
        if not f._cellLoaded then
            local ok, loaded = pcall(f.SetFont, f, BAND_FONT, size, "")
            f._cellLoaded = (ok and loaded) and true or false
        end
        return f, f._cellLoaded
    end
    local function LoadBandFonts()
        local n = 0
        for size = BAND_FONT_MIN, BAND_FONT_MAX do
            local _, ok = BandFont(size)
            if ok then n = n + 1 end
        end
        return n, BAND_FONT_MAX - BAND_FONT_MIN + 1
    end
    AD.LoadBandFonts = LoadBandFonts
    LoadBandFonts()
    if C_Timer and C_Timer.After then
        for _, t in ipairs({ 0, 1, 2, 5, 10, 30 }) do C_Timer.After(t, LoadBandFonts) end
    end

    -- ONE ROW of squares, taller than the box and three times its width. A box taller than
    -- BAND_FONT_MAX / 1.6 (a long vertical bar) is covered in its middle only.
    local function BlockText(innerW, innerH)
        local size = max(BAND_FONT_MIN, min(BAND_FONT_MAX, ceil(innerH * 1.6)))
        local cols = min(120, ceil(innerW * BAND_OVERSCAN / (size * 0.94)) + 2) -- 0.94 = the font's advance
        return string.rep("0", cols), size
    end

    local blockCache = {}
    local function BlockFormatter(text)
        local cached = blockCache[text]
        if cached ~= nil then return cached end
        blockCache[text] = false
        local ok, f = pcall(function()
            local fmt = C_StringUtil.CreateNumericRuleFormatter()
            fmt:AddBreakpoint({ threshold = 0, step = 1, rounding = Enum.NumericRuleFormatRounding.Down, format = text })
            return fmt
        end)
        if ok and f then blockCache[text] = f end
        return blockCache[text]
    end

    -- a DurationTextBinding whose expired text is the squares (see EXPIRED TEXT in
    -- BuildBandSlot); only ever used as a template, the button copies it
    local bindingCache = {}
    local function BandBinding(text)
        local cached = bindingCache[text]
        if cached ~= nil then return cached end
        bindingCache[text] = false
        if not (C_DurationUtil and C_DurationUtil.CreateDurationTextBinding) then return false end
        local ok, b = pcall(function()
            local binding = C_DurationUtil.CreateDurationTextBinding()
            binding:SetExpiredText(text)
            return binding
        end)
        if ok and b then bindingCache[text] = b end
        return bindingCache[text]
    end

    -- list = { {thr =, color =}, ... } smallest threshold first. The curve is
    --   [0, t1] = c1   (t1, t2] = c2   ...   (tN, inf) = alpha 0
    -- with close-point pairs so it switches instead of fading (same recipe as
    -- BuildCountdownColorCurve).
    -- pct = true (the percent band): the same steps are repeated at 100x past 1, for the
    -- 0-100 reading of RemainingPercent. On a 0-1 scale no sample ever exceeds 1, so the
    -- copy is never reached; on a 0-100 scale it IS the band, and the only flaw is that the
    -- stretch below 1% of the duration reads through the 0-1 steps (lit as the most urgent
    -- colour up to t1, dark between tN and 1 -- a blink at the very end, at worst).
    local curveCache = {}
    local function BandCurve(list, pct)
        local parts = { pct and "p" or "s" }
        for i, b in ipairs(list) do
            local c = b.color
            parts[i + 1] = format("%s=%.3f,%.3f,%.3f,%.3f", tostring(b.thr), tonumber(c[1]) or 1,
                tonumber(c[2]) or 1, tonumber(c[3]) or 1, tonumber(c[4]) or 1)
        end
        local key = table.concat(parts, ";")
        local cached = curveCache[key]
        if cached ~= nil then return cached end
        curveCache[key] = false
        if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return false end
        local ok, curve = pcall(function()
            local cv = C_CurveUtil.CreateColorCurve()
            local function steps(from, scale, eps)
                local prev, off = from, nil
                for _, b in ipairs(list) do
                    local c = b.color
                    local r, g, bl, a = tonumber(c[1]) or 1, tonumber(c[2]) or 1, tonumber(c[3]) or 1, tonumber(c[4]) or 1
                    local thr = b.thr * scale
                    if thr > prev then
                        local on = CreateColor(r, g, bl, a)
                        cv:AddPoint(prev, on)
                        cv:AddPoint(thr, on)
                        prev = thr + eps
                        off = CreateColor(r, g, bl, 0)
                    end
                end
                if off then cv:AddPoint(prev, off) end
                return prev, off
            end
            local last, off
            if pct then
                last, off = steps(0, 1, 0.0001)
                if off and last < 1 then
                    cv:AddPoint(1, off)
                    local last2, off2 = steps(1.001, 100, 0.01)
                    if off2 then last, off = last2, off2 end
                end
            else
                last, off = steps(0, 1, 0.01)
            end
            if not off then error("no usable threshold") end
            cv:AddPoint(last + 86400, off)
            return cv
        end)
        if ok and curve then curveCache[key] = curve end
        return curveCache[key]
    end

    local function Err(handle, msg)
        local e = handle._errors
        if e and #e < 6 then e[#e + 1] = msg end -- cap, same as the style errors in AddGroups
    end

    -- A companion slot carries nothing but its band: no fill, no border, no countdown, no
    -- stack. Everything is created in the initializeFrame window and bound ONCE; thresholds,
    -- colours and size all live in the record key / config, so a change is a fresh button.
    function BuildBandSlot(handle, button, cfg, band)
        if not button.dfBandHolder then
            local holder = CreateFrame("Frame", nil, button)
            -- inset by the border like the Pandemic fill: a band never covers the box's edge
            holder:SetPoint("TOPLEFT", button, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
            holder:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
            -- the oversized row below is cut to this box; this is what makes the size exact
            holder:SetClipsChildren(true)
            button.dfBandHolder = holder
            local fs = holder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
            fs:SetPoint("CENTER", holder, "CENTER", 0, 0)
            fs:SetJustifyH("CENTER")
            fs:SetWordWrap(false)
            fs:SetShadowOffset(0, 0) -- CELL_FONT_STATUS carries a 1,-1 text shadow
            button.dfBand = fs
        end
        -- Levelled from the MAIN slot's button, not from this one: every band is its own
        -- slot button and nothing says they share a level. In game the percent band covered
        -- the seconds band -- the more urgent one must be on top.
        button.dfBandHolder:SetFrameLevel((handle._mainSlotLevel or button:GetFrameLevel()) + (EFFECT_LAYER[band.kind] or 2))
        -- bar: the band covers the REMAINING span of the main slot's bar, not the box. The
        -- main slot is the first record, so its bar is already built when this companion
        -- is styled (AddAuraSlot creates its frame synchronously; Restyle walks the buttons
        -- in creation order). Re-anchored every pass like the level above, so an
        -- orientation change follows.
        if cfg.customStyle == "bar" then
            local bf = handle._barFill
            if bf then
                AnchorBarRemaining(button.dfBandHolder, bf.bar, bf.tex, bf.vertical)
            else
                Err(handle, "band " .. tostring(band.kind) .. ": bar not built before its band")
            end
        elseif handle._mainSlotButton then
            -- rect / block: the box the band covers is the MAIN slot's, so anchor to that
            -- button, not to this companion's. The slot buttons are placed (and pixel
            -- snapped) one by one; in game the percent band left a hairline of the fill
            -- showing along one edge and the seconds band along the opposite one.
            -- With the main slot's border copy on top (BandEdgeOverlay) the band covers the
            -- whole box and its rim is hidden; without one it stays inside the border.
            local holder, main = button.dfBandHolder, handle._mainSlotButton
            -- Half the border, not 0: in game the clip edge strayed OUTSIDE the box as well
            -- (a rim of the band past the frame line), so it is aimed at the middle of the
            -- border, with half a border of slack either way under the copy.
            local inset = main._bandEdgeOn and (CELL_BORDER_SIZE / 2) or CELL_BORDER_SIZE
            pcall(function()
                holder:ClearAllPoints()
                holder:SetPoint("TOPLEFT", main, "TOPLEFT", inset, -inset)
                holder:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -inset, inset)
            end)
        end

        -- sizes come from config, never from the button
        local innerW = (cfg.size or 11) - 2 * CELL_BORDER_SIZE
        local innerH = (cfg.sizeH or cfg.size or 4) - 2 * CELL_BORDER_SIZE
        local fs = button.dfBand
        local P = Enum and Enum.DurationTextBindingProperty

        -- constant squares, colour (and alpha) from the engine's curve. The FontString's
        -- alpha is the engine's from the moment it is bound -- never set here.
        local text, fontSize = BlockText(max(1, innerW), max(1, innerH))
        -- font object, never a file load here (see BandFont). A restyle pass on an
        -- already-bound button may be refused (forbidden subtree): not an error.
        local fontObj, loaded = BandFont(fontSize)
        local okF, errF = pcall(fs.SetFontObject, fs, fontObj)
        if button._boundBand then return end
        if not okF then
            Err(handle, "band " .. tostring(band.kind) .. " SetFontObject: " .. tostring(errF))
            return
        end
        -- not loaded YET is not fatal: bind anyway, the FontString follows the font object
        -- when a retry gets the file in
        if not loaded then
            Err(handle, "band " .. tostring(band.kind) .. ": band.ttf not loaded yet (size " .. tostring(fontSize) .. ")")
        end
        pcall(fs.SetSpacing, fs, 0)
        if not button.SetDurationText then return end
        local caps = ACC.GetCaps()
        if not (caps and caps.numericFormatter and P) then return end
        local list = band.list
        if type(list) ~= "table" or #list == 0 then return end
        local prop = P.RemainingDuration
        if band.kind == "pct" then
            if not P.RemainingPercent then
                Err(handle, "band pct: no RemainingPercent property")
                return
            end
            prop = P.RemainingPercent
        end
        local fmt = BlockFormatter(text)
        local curve = BandCurve(list, band.kind == "pct")
        if not fmt then Err(handle, "band " .. tostring(band.kind) .. ": formatter refused"); return end
        if not curve then Err(handle, "band " .. tostring(band.kind) .. ": colour curve refused"); return end
        -- EXPIRED TEXT: when the aura runs out, the binding swaps its text for the "expired"
        -- one -- empty by default -- a moment before the button itself goes, and in game
        -- the box flashed back to its normal colour right at the end. A binding of our own
        -- with the squares as its expired text is handed in (options.binding: the button
        -- copies it, then applies the formatter and the curve on top), so the most urgent
        -- colour stays until the button is hidden. Zero-duration text is left alone: a
        -- permanent aura must not light a band.
        local opts = { textFormatter = fmt, textColor = { curve = curve, property = prop } }
        local seed = BandBinding(text)
        local ok, err
        if seed then
            opts.binding = seed
            ok, err = pcall(button.SetDurationText, button, fs, opts)
            if not ok then
                Err(handle, "band " .. tostring(band.kind) .. " binding refused: " .. tostring(err))
                opts.binding = nil
            end
        end
        if not ok then
            ok, err = pcall(button.SetDurationText, button, fs, opts)
        end
        if ok then
            button._boundBand = true
        else
            Err(handle, "band " .. tostring(band.kind) .. " SetDurationText: " .. tostring(err))
        end
    end
end

-- Pandemic fill (12.1.5), shared by rect and block: a texture the ENGINE shows while the
-- aura sits in its Pandemic window (AddPandemicRegion). parentFrame is what the fill covers
-- -- rect's dfEffHolder, or the block button itself. The caller checks cfg.pandemicOn and
-- button.AddPandemicRegion. See the EFFECT SLOTS note for the rules.
local function BuildPandemicFill(handle, button, cfg, parentFrame)
    if not button.dfPandemicTex then
        -- Its own frame, at the Pandemic step of the stack (EFFECT_LAYER): the two colour
        -- bands are sibling SLOT buttons (BuildBandSlot), and a texture drawn straight on the
        -- fill's frame would sit under both of them whatever its sublevel.
        -- The holder is ours and is never handed over -- only the texture is.
        local ph = CreateFrame("Frame", nil, parentFrame)
        ph:SetAllPoints(parentFrame)
        button.dfPandemicHolder = ph
        -- ⚠ A TEXTURE, not a frame: AddPandemicRegion validates RequireObjectType("Region")
        -- and a Frame is not a Region in the current widget hierarchy -- the pcall would
        -- swallow the refusal and the option would just never light up.
        -- Inset by the border so it never covers the edge. Hidden before the hand-over: if
        -- the engine refuses it, it must not sit there permanently lit (on success the
        -- engine sets it right away).
        local pt = ph:CreateTexture(nil, "ARTWORK")
        pt:SetPoint("TOPLEFT", ph, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        pt:SetPoint("BOTTOMRIGHT", ph, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
        pt:Hide()
        button.dfPandemicTex = pt
    end
    -- re-applied every pass like every other level (the container re-levels its buttons)
    button.dfPandemicHolder:SetFrameLevel(button:GetFrameLevel() + EFFECT_LAYER.pandemic)
    -- the colour is ours to write at any time (cosmetic key -> Restyle lands here);
    -- only its visibility belongs to the engine
    local pr, pg, pb, pa = ColorOr(cfg.pandemicColor, unpack(Cell.defaults.pandemicColor))
    button.dfPandemicTex:SetColorTexture(pr, pg, pb, pa)
    if not button._boundPandemic then
        button._boundPandemic = true
        -- only legal inside the initializeFrame window; after the hand-over this texture
        -- carries SecretAspect.Shown -- never read IsShown / never Show or Hide it
        pcall(button.AddPandemicRegion, button, button.dfPandemicTex)
    end
end

-- A second copy of the box's border, drawn ABOVE the colour bands (rect / block with bands).
-- The bands are other slot buttons' frames clipped to the box, and no anchoring made their
-- edge land exactly on the border's inner edge -- in game (2026-12-11) a hairline of the fill
-- kept showing along one side, whatever they were anchored to. So the bands now cover the
-- WHOLE box and this copy -- same frame, same backdrop, same colour as the real border, so
-- it rasterises identically -- hides their rim.
-- Opaque borders only: over a translucent one the band would show through the copy, so
-- there the bands stay inset (button.dfBandEdge is what BuildBandSlot checks).
local function BandEdgeOverlay(button, cfg, base, r, g, b, a)
    if not cfg.effectBands or (a or 1) < 1 then
        if button.dfBandEdge then button.dfBandEdge:Hide() end
        button._bandEdgeOn = nil
        return
    end
    local o = button.dfBandEdge
    if not o then
        o = CreateFrame("Frame", nil, button, "BackdropTemplate")
        o:SetAllPoints(button)
        o:SetBackdrop({ edgeFile = Cell.vars.whiteTexture, edgeSize = CELL_BORDER_SIZE })
        button.dfBandEdge = o
    end
    o:SetFrameLevel(base + EFFECT_LAYER.swipe)
    o:SetBackdropBorderColor(r, g, b, a)
    o:Show()
    button._bandEdgeOn = true
end

local function BuildEffectRect(handle, button, cfg)
    local holder = button.dfEffHolder
    if not holder then
        holder = CreateFrame("Frame", nil, button, "BackdropTemplate")
        holder:SetAllPoints(button)
        holder:SetBackdrop({ edgeFile = Cell.vars.whiteTexture, edgeSize = CELL_BORDER_SIZE })
        button.dfEffHolder = holder
        button.dfEffTex = holder:CreateTexture(nil, "BORDER", nil, -7)
        button.dfEffTex:SetAllPoints(holder)
    end
    local colors = cfg.effectColors
    local fr, fg, fb, fa = ColorOr(colors and colors[1], 0, 1, 0, 1)
    button.dfEffTex:SetColorTexture(fr, fg, fb, fa)
    local br, bg, bb, ba = ColorOr(colors and colors[4], 0, 0, 0, 1)
    holder:SetBackdropBorderColor(br, bg, bb, ba)
    BandEdgeOverlay(button, cfg, button:GetFrameLevel(), br, bg, bb, ba)

    -- Pandemic fill (12.1.5): a second fill over the normal one that the ENGINE shows while
    -- the aura is in its Pandemic window. See the EFFECT SLOTS note for the rules.
    if cfg.pandemicOn and button.AddPandemicRegion then BuildPandemicFill(handle, button, cfg, holder) end
end

local function BuildEffectTexture(handle, button, cfg)
    local holder = button.dfEffHolder
    if not holder then
        holder = CreateFrame("Frame", nil, button)
        holder:SetAllPoints(button)
        button.dfEffHolder = holder
        button.dfEffTex = holder:CreateTexture(nil, "OVERLAY")
        button.dfEffTex:SetAllPoints(holder)
    end
    local spec = cfg.effectTexture
    local path = type(spec) == "table" and spec[1] or nil
    local tex = button.dfEffTex
    if type(path) == "string" and path ~= "" then
        if path:lower():find("^interface") then
            tex:SetTexture(path)
        else
            tex:SetAtlas(path)
        end
    end
    tex:SetRotation(((type(spec) == "table" and spec[2]) or 0) * math.pi / 180)
    local r, g, b, a = ColorOr(type(spec) == "table" and spec[3] or nil, 1, 1, 1, 1)
    tex:SetVertexColor(r, g, b, a)
end

-- Bar (進度條) custom style, buff only. The manual bar is a Lua OnUpdate countdown
-- (Base.lua Bar_OnUpdate), and that is exactly what froze in combat: the aura's start and
-- duration are secret there, so the value, the colour bands and the number all stopped at
-- whatever they showed when the pull started (2026-10-08 report). Here the ENGINE is the
-- clock: a StatusBar handed over with SetDurationBar, and every visual is geometry hung
-- off it -- nothing on our side reads a remaining time.
--
-- Recipe: the same hand-over as block's vertical shadow (default direction = elapsed time,
-- ReverseFill, NO options table), so the bar's own texture is the elapsed part growing in
-- from the far end -- painted with nothing, so the backdrop shows through it exactly as
-- on the manual bar. The remaining part is our own texture anchored between the near edge
-- and that texture's near edge (AnchorBarRemaining); the colour bands are companion
-- slots anchored to the same span (BuildBandSlot), so "< N%" / "< N sec" recolour the
-- remaining part only. Countdown number and stack are blind-rendered (BindDurStack) at
-- the font's own anchor, as the manual bar placed them.
--
-- Not carried over: 設置進度條最大值. The engine owns the bar's min/max (the aura's full
-- duration), so a fixed scale cannot be imposed on it; Custom.lua neutralises the setting
-- on the preview as well so the two agree, and the options page hides it for buff bars.
--
-- bars (進度條組, 2026-10-15) draws the same bar once per aura: not a slot but a flow of
-- one-row groups, one group per spell in the list (BuildRecords' per-spell path, as
-- border uses), each capped at one row (GroupBudget), laid out by the icon grid options.
-- No colour bands and no companion slots: the row's colour is the spell's. `num` is only
-- the line-wrap budget there (there is no cross-group total; a spell past `num` wraps to
-- the next line rather than vanishing).
local function BuildEffectBar(handle, button, cfg)
    local holder = button.dfEffHolder
    if not holder then
        -- backdrop (colors[5]) + edge (colors[4]) on a holder of our own, the StatusBar
        -- inset inside it: the elapsed/remaining geometry never touches the edge
        holder = CreateFrame("Frame", nil, button, "BackdropTemplate")
        holder:SetAllPoints(button)
        holder:SetBackdrop({ bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = CELL_BORDER_SIZE })
        button.dfEffHolder = holder
        local bar = CreateFrame("StatusBar", nil, holder)
        bar:SetPoint("TOPLEFT", holder, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
        -- a texture must be set BEFORE GetStatusBarTexture is read (it is nil until then)
        bar:SetStatusBarTexture(ACC.WHITE)
        bar:GetStatusBarTexture():SetVertexColor(0, 0, 0, 0) -- the elapsed part: invisible
        bar:SetReverseFill(true)
        button.dfBar = bar
        button.dfEffTex = bar:CreateTexture(nil, "ARTWORK")
    end
    holder:SetFrameLevel(button:GetFrameLevel() + EFFECT_LAYER.border)

    local bar = button.dfBar
    local multi = cfg.customStyle == "bars"
    -- bars: `orientation` is the GRID's (top-to-bottom...), and every row is horizontal,
    -- as the manual rows were (CreateAura_Bars never turned one on its side)
    local vertical = not multi and type(cfg.orientation) == "string" and strlower(cfg.orientation) == "vertical"
    bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    local tex = bar:GetStatusBarTexture()
    AnchorBarRemaining(button.dfEffTex, bar, tex, vertical)

    local colors = cfg.effectColors
    if multi then
        -- one row per spell: the fill is the spell's colour from the list (stamped on the
        -- button by its record, see AddGroups), the backdrop that colour at 0.2 and the
        -- edge black -- Bars_SetCooldown's recipe, since bars has no colours table of its
        -- own. effectColors is the fallback for the over-cap collapse (the first row's).
        local r, g, b, a = ColorOr(button._adEffColor or colors, 0, 1, 0, 1)
        button.dfEffTex:SetColorTexture(r, g, b, a)
        holder:SetBackdropBorderColor(0, 0, 0, 1)
        holder:SetBackdropColor(r * 0.2, g * 0.2, b * 0.2, a)
    else
        -- for the band companions styled after this button (see BuildBandSlot)
        handle._barFill = { bar = bar, tex = tex, vertical = vertical }
        local fr, fg, fb, fa = ColorOr(colors and colors[1], 0, 1, 0, 1)
        button.dfEffTex:SetColorTexture(fr, fg, fb, fa)
        local br, bg, bb, ba = ColorOr(colors and colors[4], 0, 0, 0, 1)
        holder:SetBackdropBorderColor(br, bg, bb, ba)
        local gr, gg, gb, ga = ColorOr(colors and colors[5], 0.07, 0.07, 0.07, 0.9)
        holder:SetBackdropColor(gr, gg, gb, ga)
    end

    if button.SetDurationBar and not button._boundBar then
        button:SetDurationBar(bar)
        button._boundBar = true
    end
end

local EFFECT_BUILDERS = {
    color   = BuildEffectColor,
    border  = BuildEffectBorder,
    rect    = BuildEffectRect,
    texture = BuildEffectTexture,
    bar     = BuildEffectBar,
    bars    = BuildEffectBar, -- one row per spell; same drawing, per-spell colour
}

-- ============================================================
-- GLOW  (the indicator's 發光 option, on the container path)
--
-- The manual path starts the glow on the indicator frame itself. Here that frame is hidden
-- (AttachBuffContainer) and the visual lives on the engine's AuraButton, so the glow has to
-- be built INTO the button's subtree -- that is the only way it appears and disappears with
-- the aura, because presence is secret and nothing outside the subtree can ask.
--
-- The subtree's rules (see EFFECT SLOTS) rule out MiliUIGlow's Start API: pooled frames
-- reparented in, sized by GetSize, moved by a Lua driver. Its Attach API is the answer: we
-- make one clean child frame per button in the initializeFrame window, hand it over with the
-- size we already know, and the lib builds fresh textures under it.
--   pixel / shine / normal's ants  -> declarative AnimationGroups the lib builds AND Plays
--                                     inside this window (Translation laps / FlipBook). Not
--                                     scripts, so they keep running C-side while auras are
--                                     secret (instances, boss fights) -- the old external
--                                     driver's SetPoint/SetTexCoord was refused there and
--                                     froze the glow on its last frame
--   proc's loop                    -> the same: a REPEAT FlipBook the lib plays itself
--                                     (handing it to the engine's shown-animation let a
--                                     Stop leave alpha 1 + frame 0 = the whole sheet as
--                                     a grid of dots)
--   normal's entrance flash        -> one-shot AnimationGroup, handed to the ENGINE with
--                                     AddAuraShownAnimation (it plays it; we never Play)
-- glowStyle is structural (new textures need the window); glowColor is cosmetic, so a colour
-- drag only restyles (the lib repaints the textures it already has, animations untouched).
--
-- glowTiming (every container-backed indicator with a 發光 section: custom buff icon /
-- icons / rect / block and the built-in cooldown rows): "aura" = the above, lit while the
-- aura is present.
-- "pandemic" = lit only inside the engine's Pandemic window: the glow frame f ITSELF is
-- handed over with AddPandemicRegion (a Frame passes its "Region" check -- DandersFrames'
-- dfPandemicHolder is the same move), so the engine SetShown's f and everything the lib
-- drew under it; the textures and their animations stay ours. ☠ From then on f's Shown is
-- a secret aspect: never Show/Hide f again (button._glowHolderBound). Fallback if the
-- frame is refused: every texture the lib drew is handed over one by one instead (the lib
-- is told first via f._glowEngineShown so it never Show/Hides them). The AnimationGroups
-- normal's entrance flash goes to AddPandemicEnterAnimation (once on entering); proc's
-- loop plays on its own under f like every other declarative glow. It does NOT depend on
-- the Pandemic colour option -- the window is the engine's either way.
-- Structural: the two timings bind different things, so a change is fresh buttons and the
-- bind-once flags start from zero. A client without AddPandemicRegion (12.1.0) falls back
-- to "aura" and notes it in handle._errors.
-- "none" never reaches here as a glow: Built-in sends glowStyle = false for it.
-- ============================================================
local GLOW_LEVEL = 8 -- the lib's own default offset: above the countdown (+6) and stack (+7)

local function StyleGlow(handle, button, width, height)
    local cfg = handle.config
    local gs = cfg.glowStyle
    local kind = type(gs) == "table" and type(gs[1]) == "string" and strlower(gs[1]) or "none"
    local LCG = Cell.MiliUIGlow
    if kind == "none" or not (LCG and LCG.PixelGlow_Attach) then
        if button.dfGlow then
            if LCG and LCG.Glow_Detach then LCG.Glow_Detach(button.dfGlow) end
            -- a frame handed to AddPandemicRegion is the engine's to show/hide
            if not button._glowHolderBound then button.dfGlow:Hide() end
        end
        return
    end
    local color = cfg.glowColor
    if type(color) ~= "table" then color = nil end
    local pandemicTiming = cfg.glowTiming == "pandemic" and button.AddPandemicRegion ~= nil
    if cfg.glowTiming == "pandemic" and not pandemicTiming and not handle._glowTimingErr then
        handle._glowTimingErr = true -- once per handle: this runs per button per restyle
        local e = handle._errors
        if e and #e < 6 then e[#e + 1] = "glow timing: no AddPandemicRegion" end
    end

    local f = button.dfGlow
    if not f then
        f = CreateFrame("Frame", nil, button)
        button.dfGlow = f
    end
    -- before any Attach: the lib must not Show/Hide textures the engine will own
    f._glowEngineShown = pandemicTiming or nil
    f:SetFrameLevel(button:GetFrameLevel() + GLOW_LEVEL)
    f:ClearAllPoints()
    local gw, gh = width, height
    if kind == "normal" or kind == "proc" then
        -- the lib draws these two 1.4x the button (ButtonGlow_Start / ProcGlow_Start)
        local dx, dy = width * 0.2, height * 0.2
        f:SetPoint("TOPLEFT", button, "TOPLEFT", -dx, dy)
        f:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", dx, -dy)
        gw, gh = width * 1.4, height * 1.4
    else
        f:SetAllPoints(button)
    end
    -- anchors/level stay ours after the Pandemic hand-over (only Shown is stamped); Shown not
    if not button._glowHolderBound then f:Show() end

    local anim
    if kind == "pixel" then
        LCG.PixelGlow_Attach(f, color, gs[2], gs[3], gs[4], gs[5], gw, gh)
    elseif kind == "shine" then
        LCG.AutoCastGlow_Attach(f, color, gs[2], gs[3], gs[4], gw, gh)
    elseif kind == "normal" then
        anim = LCG.ButtonGlow_Attach(f, color, nil, gw, gh)
    elseif kind == "proc" then
        anim = LCG.ProcGlow_Attach(f, color, gs[2], gw, gh)
    end
    if pandemicTiming then
        -- visibility: the engine owns it from here on (Shown is a secret aspect). Hidden
        -- before the hand-over, like the Pandemic fill: if the engine refuses it, it stays
        -- dark instead of permanently lit (on success the engine sets it right away).
        -- First choice is f itself: the lib keeps Show/Hide of its own textures and the
        -- animations under f keep running whether f is shown or not.
        if not button._boundPandemicGlow then
            f:Hide()
            if pcall(button.AddPandemicRegion, button, f) then
                button._glowHolderBound = true
            elseif pcall(f.Show, f) then
                -- fallback: hand every drawn texture over instead (f._glowEngineShown was
                -- set before the Attach, so the lib already treats them as engine-owned)
                for _, r in ipairs(LCG.Glow_Regions(f)) do
                    r:Hide()
                    pcall(button.AddPandemicRegion, button, r)
                end
            else
                -- the refusal came after the stamp (Show is already the engine's): treat f
                -- as handed over rather than write its Shown again
                button._glowHolderBound = true
            end
            button._boundPandemicGlow = true
        end
        -- animations: normal's entrance flash plays once on entering the window (the only
        -- glow animation still handed to the engine -- the loops play on their own under f)
        if anim and not button._boundGlowAnim then
            button._boundGlowAnim = true
            if kind == "normal" and button.AddPandemicEnterAnimation then
                pcall(button.AddPandemicEnterAnimation, button, anim)
            end
        end
    -- bind-once, flagged only after the call returns (same rule as the other binds)
    elseif anim and button.AddAuraShownAnimation and not button._boundGlowAnim then
        button:AddAuraShownAnimation(anim)
        button._boundGlowAnim = true
    end
end

-- fix from MiliUI: where the engine's aura tooltip hangs off the icon (see StyleButton).
-- ANCHOR_RIGHT is what the stock raid frames use. /run Cell.AuraDisplay.TOOLTIP_ANCHOR = "ANCHOR_BOTTOMRIGHT"
-- then toggle the option to re-style; any anchor name GameTooltip:SetOwner accepts works.
AD.TOOLTIP_ANCHOR = "ANCHOR_RIGHT"

local function StyleButton(handle, button)
    local cfg = handle.config
    local size = cfg.size or 22
    local sizeH = cfg.sizeH or size -- cooldown indicators are 12x20, not square
    local border = cfg.border or 1

    -- click-through ALWAYS; mouse motion is the tooltip opt-in (cfg.tooltip).
    --
    -- fix from MiliUI: the tooltip is the ENGINE's. An AuraButton that takes mouse motion shows
    -- its own aura tooltip from OnEnter_Intrinsic (Blizzard_AuraButton.lua), reading the aura
    -- on the secure side -- so it works while auras are secret, which the old route
    -- (GameTooltip:SetUnitDebuffByAuraInstanceID from our OnEnter) cannot: we can neither
    -- read the instance ID nor attach a script to these buttons.
    --
    -- Nothing has to be passed down by hand. The AuraButton template carries
    -- ForbiddenAspect.AlwaysPropagateInput -- documented as "Forces propagation of mouse and
    -- keypress input for this object" -- so the unit button underneath keeps its hover, its
    -- mouseover unit and every click whether or not the icon takes motion.
    -- ⚠ Do NOT add SetPropagateMouseMotion here: it is refused in combat on ANY frame
    --   (HasRestrictions), and this function also runs for buttons the engine creates mid-fight.
    -- ⚠ The tooltip is AuraButtonTooltip, a frame of its own, not GameTooltip: with unit
    --   tooltips on, both are up while the cursor is on an icon. Hence the icon-relative
    --   anchor instead of Cell's tooltip position -- two tooltips on one spot would overlap.
    if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
    local tip = cfg.tooltip == true
    if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(tip) end
    if tip then
        -- plain setters on the button's own table, valid anchor names only (it asserts).
        -- Never hidden in combat: reading a debuff mid-fight is what this is for.
        if button.SetTooltipAnchorPoint then
            pcall(button.SetTooltipAnchorPoint, button, AD.TOOLTIP_ANCHOR or "ANCHOR_RIGHT", 0, 0)
        end
        if button.SetHideTooltipInCombat then pcall(button.SetHideTooltipInCombat, button, false) end
    end
    if button.SetCollapsesLayout then button:SetCollapsesLayout(true) end
    button:SetSize(size, sizeH)

    -- BISECT: minimal styling (icon bind only, Coolinator-proven). Isolates "does the
    -- container render at this anchor at all" from the full styling/bind path.
    -- ⚠ its OWN texture field, never button.dfIcon: sharing it would leave the real icon
    -- anchored to the whole button afterwards, covering the ring -- a rendering artefact
    -- introduced by the tool that exists to diagnose rendering artefacts.
    if handle._testMinimal then
        if not button.dfTestIcon then
            button.dfTestIcon = button:CreateTexture(nil, "OVERLAY")
            button.dfTestIcon:SetAllPoints(button)
        end
        if button.SetIcon and not button._boundTestIcon then
            button._boundTestIcon = true
            button:SetIcon(button.dfTestIcon)
        end
        return
    end

    -- PROBE A (/cab probe anim): animated markers created in THIS window, to test rule 3
    -- (see EFFECT SLOTS) against EUI's claim. Off = one table read. See the PROBES section.
    if AD._probe and AD._probe.anim and not cfg.mode then
        AD._probe.MarkButton(handle, button, size)
    end

    -- OVERLAY MODE: a tint texture covering the button (positioned over the health bar),
    -- vertex-tinted by dispel type BLIND ("Color"/PreserveAsset style). This is Cell's
    -- dispel HIGHLIGHT, done the DandersFrames way -- our art, Blizzard's colour. The
    -- gradient shape comes from the texture's own alpha (SetGradient would fight the
    -- vertex tint), so a gradient look needs a gradient texture file; v1 uses a flat tint.
    if cfg.mode == "overlay" then
        local style = cfg.highlightStyle or "gradient"
        -- Cell/Media/gradient.tga = white RGB + vertical alpha ramp (opaque bottom -> fade
        -- up). Blizzard vertex-tints the RGB by school; the file's alpha is the gradient,
        -- so we never SetGradient (which would fight the tint). Solid styles use WHITE8x8.
        local isSolid = (style == "entire" or style == "current" or style == "current+")
        local tex = isSolid and "Interface\\Buttons\\WHITE8x8" or "Interface\\AddOns\\Cell\\Media\\gradient"
        if not button.dfTint then
            button.dfTint = button:CreateTexture(nil, "ARTWORK")
        end
        button.dfTint:SetTexture(tex)
        button.dfTint:SetAlpha(cfg.tintAlpha or 0.5)
        button.dfTint:ClearAllPoints()
        if style == "gradient-half" then
            -- bottom half of the bar, matching Cell's original gradient-half geometry
            button.dfTint:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT")
            button.dfTint:SetPoint("TOPRIGHT", button, "RIGHT")
        else
            button.dfTint:SetAllPoints(button)
        end
        if not button._boundTint then
            button._boundTint = true
            BindDispelTexture(button, button.dfTint, "Color")
        end
        return
    end

    -- DISPEL-ICON MODE: show ONLY the Blizzard dispel-type icon (Magic/Curse/Disease/
    -- Poison/Bleed art -- the same RaidFrame-Icon-Debuff* set Cell's "blizzard" style uses),
    -- rendered BLIND via the "Icon" texture style. No debuff spell icon / cooldown / stack.
    if cfg.dispelIcon then
        if not button.dfDispelIcon then
            button.dfDispelIcon = button:CreateTexture(nil, "ARTWORK")
            button.dfDispelIcon:SetAllPoints(button)
        end
        if not button._boundDispelIcon then
            button._boundDispelIcon = true
            BindDispelTexture(button, button.dfDispelIcon, "Icon")
        end
        return
    end

    -- EFFECT SLOT styles (buff-only): colour / border / rect / texture. Same cure as
    -- block/text -- the container owns the button's visibility, so aura PRESENCE needs no
    -- read -- but these fill their whole anchor rather than sitting in a row, so the slot
    -- button IS the effect. See the EFFECT SLOTS note at the top of the file.
    -- ⚠ No Lua-driven time-based behaviour: the old fade-out / colour-by-remaining needed a
    -- countdown we can no longer read. What time-based remains is engine-driven, on rect
    -- (and block, below): its countdown text (with its colour curve), its Pandemic fill
    -- (AddPandemicRegion, see BuildPandemicFill) and its two colour bands (companion slots,
    -- see BuildBandSlot).
    -- rect / block colour-band companion slot: its band and nothing else (see COLOUR BANDS).
    -- ⚠ Must stay ABOVE both the effect builders and the BLOCK / TEXT branch: a companion
    -- slot of a block would otherwise get a second fill, border and countdown of its own.
    if button._adBand then
        BuildBandSlot(handle, button, cfg, button._adBand)
        return
    end
    -- the main slot's level, for its band companions (styled after it, see BuildBandSlot)
    if cfg.effectBands then
        local okL, lvl = pcall(button.GetFrameLevel, button)
        if okL and type(lvl) == "number" then handle._mainSlotLevel = lvl end
        handle._mainSlotButton = button
    end
    local effBuild = cfg.customStyle and EFFECT_BUILDERS[cfg.customStyle]
    if effBuild then
        effBuild(handle, button, cfg)
        -- rect is the one effect with room for text, and Blizzard renders both blind, so it
        -- keeps its countdown and stack -- more than the manual path could show in an
        -- instance. The others are pure fills with nowhere sensible to put a number.
        -- bar keeps both too, at the font's own anchors (number RIGHT, stack LEFT by
        -- default) -- the manual bar never centred them.
        local st = cfg.customStyle
        if st == "rect" or st == "bar" or st == "bars" then
            BindDurStack(button, cfg, button:GetFrameLevel(), BuildDurColorOpt(cfg), st ~= "rect")
            if cfg.customStyle == "rect" and button.dfDur then
                local colors = cfg.effectColors
                local nb = (cfg.durationColors and cfg.durationColors.base)
                    or (type(colors) == "table" and colors[4])
                local r, g, b, a = ColorOr(nb, 1, 1, 1, 1)
                button.dfDur:SetTextColor(r, g, b, a)
            end
        end
        StyleGlow(handle, button, size, sizeH)
        return
    end

    -- BLOCK / TEXT custom styles (buff-only). These effect types used to freeze on the manual
    -- path because they render aura PRESENCE, and presence is secret. Here the container owns
    -- the button's visibility, so presence needs no read: draw a fixed-colour rect (block) or
    -- nothing (text), and let Blizzard blind-render the countdown number + stack onto our
    -- fontstrings. ⚠ No Lua-timed recolour (剩X秒變紅/到期閃光): remaining duration is secret.
    -- block's time-based colours are all engine-driven, the same three layers as rect: the
    -- two bands (companion slots, see COLOUR BANDS), the Pandemic fill, and the countdown
    -- text's colour curve. Stacking: see EFFECT_LAYER.
    if cfg.customStyle == "block" or cfg.customStyle == "text" then
        local base = button:GetFrameLevel()
        local col = cfg.borderColor
        local hasCol = type(col) == "table" and type(col[1]) == "number"
        local durationOn = cfg.showDuration and cfg.showDuration ~= false

        if cfg.customStyle == "block" then
            -- the colour fill (presence = Blizzard shows/hides the button)
            if not button.dfBlock then
                button.dfBlock = button:CreateTexture(nil, "BACKGROUND")
                button.dfBlock:SetAllPoints(button)
            end
            local c = hasCol and col or BUFF_GREEN
            button.dfBlock:SetColorTexture(c[1], c[2] or 0, c[3] or 0, c[4] or 1)

            -- the border (colors[5]): edge only, on a holder of our own -- same as rect's
            -- dfEffHolder, which carries its fill on the same frame
            if not button.dfBlockBorder then
                local bh = CreateFrame("Frame", nil, button, "BackdropTemplate")
                bh:SetAllPoints(button)
                bh:SetBackdrop({ edgeFile = Cell.vars.whiteTexture, edgeSize = CELL_BORDER_SIZE })
                button.dfBlockBorder = bh
            end
            button.dfBlockBorder:SetFrameLevel(base + EFFECT_LAYER.border)
            local br, bg, bb, ba = ColorOr(cfg.blockBorderColor, 0, 0, 0, 1)
            button.dfBlockBorder:SetBackdropBorderColor(br, bg, bb, ba)
            BandEdgeOverlay(button, cfg, base, br, bg, bb, ba)

            -- Pandemic fill: the engine shows it while the aura is in its Pandemic window
            if cfg.pandemicOn and button.AddPandemicRegion then BuildPandemicFill(handle, button, cfg, button) end

            -- the drain over the fill and the bands: a BLIND visual timer (Blizzard drives it
            -- from the aura's duration; we never read the remaining time). It sits above the
            -- bands (EFFECT_LAYER.swipe), so the part still to run shows the current band colour.
            -- Same look as the preview (Shared_CreateCooldown_Vertical_NoIcon: a black 0.8
            -- shadow falling from the top, so the colour appears to shrink downward), and the
            -- same recipe as the icon path's "vertical" style: VERTICAL + ReverseFill, handed
            -- over with SetDurationBar. Was a clock sweep until 2026-09-29, which is why the
            -- preview and the unit frames disagreed.
            if durationOn then
                if not button.dfMask then
                    button.dfMask = CreateFrame("StatusBar", nil, button)
                    button.dfMask:SetOrientation("VERTICAL")
                    button.dfMask:SetReverseFill(true)     -- shadow grows from the top down
                    button.dfMask:SetStatusBarTexture(ACC.WHITE)
                    button.dfMask:GetStatusBarTexture():SetVertexColor(0, 0, 0, 0.8)
                end
                button.dfMask:ClearAllPoints()
                -- inset like the manual block's cooldown: the shadow never covers the border
                button.dfMask:SetPoint("TOPLEFT", button, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
                button.dfMask:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
                button.dfMask:SetFrameLevel(base + EFFECT_LAYER.swipe)
                button.dfMask:Show()
                if button.SetDurationBar and not button._boundMask then
                    button:SetDurationBar(button.dfMask)
                    button._boundMask = true
                end
            end
        end

        -- countdown colour-by-time from the indicator's own colours (base + seconds thresholds).
        -- text: the number's base is the indicator colour (col). block: keep the number a
        -- readable WHITE over the coloured fill -- only the threshold bands recolour it.
        local durColorOpt = BuildDurColorOpt(cfg, cfg.customStyle == "block" and { 1, 1, 1, 1 } or nil)
        BindDurStack(button, cfg, base, durColorOpt)

        -- static baseline colour for the number (the curve, if bound, drives the bands and its
        -- top band equals this, so they agree; if the curve was refused this is the whole colour).
        -- text: durationColors.base (the unified widget's Normal), falling back to borderColor.
        if button.dfDur then
            if cfg.customStyle == "block" then
                button.dfDur:SetTextColor(1, 1, 1, 1)
            else
                -- text: the option's base colour when it's on; plain WHITE when off (no more
                -- falling back to the old green/red colours the option is meant to replace).
                local nb = cfg.durationColors and cfg.durationColors.base
                if type(nb) == "table" and type(nb[1]) == "number" then
                    button.dfDur:SetTextColor(nb[1], nb[2] or 1, nb[3] or 1, nb[4] or 1)
                else
                    button.dfDur:SetTextColor(1, 1, 1, 1)
                end
            end
        end
        StyleGlow(handle, button, size, sizeH)
        return
    end

    -- Levels are RE-APPLIED every pass, never set once at creation: SetFrameLevel stores an
    -- ABSOLUTE level, and the container re-levels its AuraButtons as groups grow, so a region
    -- left on the old number sinks below the button and disappears. That was the
    -- "文字被擋在後面" ghost.
    local base = button:GetFrameLevel()

    -- ring colour when the aura has no dispel school: green for buffs, debuff red otherwise
    local ring = cfg.borderColor
    if type(ring) ~= "table" or type(ring[1]) ~= "number" then
        ring = (cfg.mode == "buff") and BUFF_GREEN or ACC.GetNoDispelColor()
    end

    -- ---- the ring ------------------------------------------------------------
    -- Two layers with strictly separate jobs. ⚠ They must NOT both carry the fallback
    -- colour: Blizzard's school tint arrives as a vertex colour, and a red tint over a
    -- dark-green base multiplies down to near-black.
    --   dfBG            BACKGROUND, OUR colour, always drawn -> the no-school ring
    --   dfDispelBorder  BORDER, plain WHITE, handed to Blizzard -> shown and tinted only
    --                   when the aura has a school, covering dfBG when it is
    if not button.dfBG then
        button.dfBG = button:CreateTexture(nil, "BACKGROUND")
    end
    button.dfBG:SetAllPoints(button)
    button.dfBG:SetColorTexture(ring[1], ring[2] or 0, ring[3] or 0, ring[4] or 1)

    -- Skipped for buff containers: the binding is showWhenHarmful-only, so on a HELPFUL
    -- container it is a texture and a bind per button that can never draw anything.
    -- Skipped for a fixed ring too. fixedRing is structural (not a COSMETIC_KEY), so a switch
    -- rebuilds with fresh buttons -- a bind can never be undone on a live one -- and the park
    -- key carries the config, so a parked school-tinted button is never handed back here.
    if cfg.mode ~= "buff" and not cfg.fixedRing then
        if not button.dfDispelBorder then
            button.dfDispelBorder = button:CreateTexture(nil, "BORDER")
            button.dfDispelBorder:SetColorTexture(1, 1, 1, 1) -- white: the tint IS the colour
        end
        button.dfDispelBorder:SetAllPoints(button)
        if not button._boundDispelBorder then
            button._boundDispelBorder = true
            BindDispelTexture(button, button.dfDispelBorder, "Color")
        end
    end

    -- ---- the icon, inset, ABOVE the swipe so only the ring shows --------------
    if not button.dfIconFrame then
        button.dfIconFrame = CreateFrame("Frame", nil, button)
        button.dfIcon = button.dfIconFrame:CreateTexture(nil, "ARTWORK")
        button.dfIcon:SetAllPoints(button.dfIconFrame)
        button.dfIcon:SetTexCoord(0.12, 0.88, 0.12, 0.88) -- match Cell's crop
    end
    button.dfIconFrame:ClearAllPoints()
    button.dfIconFrame:SetPoint("TOPLEFT", button, "TOPLEFT", border, -border)
    button.dfIconFrame:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -border, border)
    button.dfIconFrame:SetFrameLevel(base + 2)

    -- ---- the drain -----------------------------------------------------------
    -- Three mutually exclusive looks, picked per indicator by animationStyle:
    --
    --   "border"    the default, and what Cell has always drawn. A Cooldown covering the
    --               WHOLE button, UNDER the icon frame -- so only the ring shows it, and
    --               SetReverse(true) makes the swipe cover the ELAPSED arc: black grows,
    --               the coloured arc shrinks clockwise. Two layers, only the border moves.
    --   "clock"     the same Cooldown moved ABOVE the icon and made translucent, i.e.
    --               Blizzard's own spell-cooldown look, sweeping over the art itself.
    --   "vertical"  a StatusBar over the ICON, filling downward from the top: Cell's old
    --               CELL_COOLDOWN_STYLE = "VERTICAL" shadow, driven by Blizzard through
    --               SetDurationBar instead of by a ticker we cannot run on secret auras.
    --               VERTICAL + SetReverseFill(true) is what makes it fall downward --
    --               verified in game on the pre-Cell AuraContainer bridge.
    --   "none"      none of them.
    --
    -- animationStyle is not in COSMETIC_KEYS/LAYOUT_KEYS, so SetOptions treats a change as
    -- structural and rebuilds -- which is what this needs, since the binds only happen while
    -- the button is being styled. Absent falls back to the old showAnimation boolean.
    local animStyle = I.ResolveAnimationStyle(cfg)
    local ringSweep = animStyle == "border"
    local iconSweep = animStyle == "clock"
    local swipeOn = ringSweep or iconSweep
    local maskOn = animStyle == "vertical"

    if swipeOn and not button.dfCD then
        button.dfCD = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        button.dfCD:SetSwipeTexture(ACC.WHITE)
        button.dfCD:SetSwipeColor(SPENT_COLOR[1], SPENT_COLOR[2], SPENT_COLOR[3])
        button.dfCD:SetReverse(true)
        button.dfCD:SetDrawSwipe(true)
        button.dfCD:SetHideCountdownNumbers(true)
        button.dfCD:SetDrawEdge(false)
        button.dfCD:SetDrawBling(false)
        button.dfCD.noCooldownCount = true -- keep OmniCC off our numbers
    end
    if button.dfCD then
        if swipeOn then
            button.dfCD:ClearAllPoints()
            if iconSweep then
                -- over the icon, translucent: the point of this style is seeing the art
                button.dfCD:SetAllPoints(button.dfIconFrame)
                button.dfCD:SetFrameLevel(base + 4)
                button.dfCD:SetSwipeColor(SPENT_COLOR[1], SPENT_COLOR[2], SPENT_COLOR[3], 0.77)
            else
                -- under the icon: only the ring is left to show it, opaque so it fully
                -- replaces the ring colour as it grows
                button.dfCD:SetAllPoints(button)
                button.dfCD:SetFrameLevel(base + 1)
                button.dfCD:SetSwipeColor(SPENT_COLOR[1], SPENT_COLOR[2], SPENT_COLOR[3], 1)
            end
            button.dfCD:Show()
        else
            -- A recycled button may already carry a bound swipe. Unbind before hiding, or
            -- Blizzard keeps driving a frame the user asked to be rid of.
            if button._boundCD and button.ClearDurationCooldown then
                button:ClearDurationCooldown()
                button._boundCD = nil
            end
            button.dfCD:Hide()
        end
    end

    if maskOn and not button.dfMask then
        -- ⚠ Parented to the button, anchored to the icon frame: it has to sit ABOVE the
        -- icon (base + 3) or the mask would be hidden behind it, and it deliberately does
        -- NOT cover the ring so the dispel colour stays readable while the shadow falls.
        button.dfMask = CreateFrame("StatusBar", nil, button)
        button.dfMask:SetOrientation("VERTICAL")
        button.dfMask:SetReverseFill(true)
        button.dfMask:SetStatusBarTexture(ACC.WHITE)
        button.dfMask:GetStatusBarTexture():SetVertexColor(0, 0, 0, 0.65)
    end
    if button.dfMask then
        if maskOn then
            button.dfMask:ClearAllPoints()
            button.dfMask:SetAllPoints(button.dfIconFrame)
            button.dfMask:SetFrameLevel(base + 3)
            button.dfMask:Show()
        else
            if button._boundMask and button.ClearDurationBar then
                button:ClearDurationBar()
                button._boundMask = nil
            end
            button.dfMask:Hide()
        end
    end

    -- ---- text -----------------------------------------------------------------
    -- ⚠ The holders MUST be anchored: a frame with no points/size is rect-less, and a
    -- fontstring anchored to a rect-less frame never renders.
    if not button.dfDur then
        button.dfDurHolder = CreateFrame("Frame", nil, button)
        button.dfDurHolder:SetAllPoints(button)
        button.dfDur = button.dfDurHolder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
        button.dfDur:SetPoint("CENTER")
    end
    button.dfDurHolder:SetFrameLevel(base + 6)
    -- re-applied every pass (not create-once) so font sliders are live
    ApplyFont(button.dfDur, button.dfDurHolder, cfg.durationFont, true)

    if not button.dfStack then
        button.dfStackHolder = CreateFrame("Frame", nil, button)
        button.dfStackHolder:SetAllPoints(button)
        button.dfStack = button.dfStackHolder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
        button.dfStack:SetPoint("BOTTOMRIGHT", 2, -1)
    end
    button.dfStackHolder:SetFrameLevel(base + 7)
    ApplyFont(button.dfStack, button.dfStackHolder, cfg.stackFont)

    -- ---- boss badge (首領技能驚嘆號) -------------------------------------------
    -- Drawn on the countdown's holder rather than a frame of its own: base + 6 is already
    -- above the icon, the vertical mask and the clock sweep, and the badge's ARTWORK layer
    -- sits under the countdown's OVERLAY text on that same frame. One frame fewer per button.
    -- Re-applied every pass so a size change resizes it.
    if button._adBadge then
        ACC.StyleBossBadge(button.dfDurHolder, button.dfDurHolder, math.min(size, sizeH), handle.frame)
    end

    -- ---- dispel badge (可驅散加號) ----------------------------------------------
    -- Per aura, not per group: Blizzard shows it blind for the schools in the set (see
    -- ACC.BindDispelBadge). Same holder and layer as the "!", opposite corner. The set is
    -- config, so a spec change rebuilds -- the colour map is copied in at bind time.
    -- _adNoDispelBadge is stamped in initializeFrame for a group whose filter already
    -- excludes RAID_PLAYER_DISPELLABLE (the "short" record): no aura that group can hold is
    -- one the player dispels, so its four textures and binds would never draw anything.
    local dispelTypes = cfg.dispelBadge
    if type(dispelTypes) == "table" and next(dispelTypes) and not button._adNoDispelBadge then
        ACC.StyleDispelBadge(button.dfDurHolder, button.dfDurHolder, math.min(size, sizeH), handle.frame)
        if not button._boundDispelBadge
            and ACC.BindDispelBadge(button, button.dfDurHolder, dispelTypes) then
            button._boundDispelBadge = true
        end
    end

    -- ---- native binds (bind-once via flags) ----
    -- Direct calls, NOT pcall'd: StyleButton's caller captures errors into
    -- handle._errors so /cab and /cab test can surface the real failure
    -- instead of silently swallowing it.
    -- ⚠ Each flag is set only AFTER its call returns. StyleButton runs under pcall from
    -- Restyle, and an AuraButton that has gone forbidden throws on the first restricted
    -- call -- flagging first would permanently skip that bind, leaving a half-styled button
    -- (fontstrings created, icon never bound) that no later pass can repair.
    if button.dfIcon and button.SetIcon and not button._boundIcon then
        button:SetIcon(button.dfIcon)
        button._boundIcon = true
    end
    if swipeOn and button.dfCD and button.SetDurationCooldown and not button._boundCD then
        button:SetDurationCooldown(button.dfCD)
        button._boundCD = true
    end
    if maskOn and button.dfMask and button.SetDurationBar and not button._boundMask then
        button:SetDurationBar(button.dfMask)
        button._boundMask = true
    end
    if button.dfStack and button.SetApplicationCount and not button._boundStack
        and cfg.showStack ~= false then
        -- ⚠ EMPTY opts, NEVER a formatter: Blizzard runs formatter:FormatNumber in
        -- Lua on the SECRET stack count -> throws inside ProcessDirtyFlags and
        -- bricks the container for the session.
        button:SetApplicationCount(button.dfStack, {})
        button._boundStack = true
    end
    if button.dfDur and button.SetDurationText and not button._boundDur then
        local fmt = ACC.GetDurationFormatter(cfg.showDuration)
        -- ⚠ only flag it when a bind actually happened. Flagging on the disabled path too
        -- meant an indicator created with showDuration off could never get its text back.
        if fmt then
            -- unified countdown colour-by-time (icon/defensive types): base + seconds thresholds
            local durColorOpt = BuildDurColorOpt(cfg)
            local opts = { textFormatter = fmt }
            if durColorOpt then opts.textColor = durColorOpt end
            if not pcall(button.SetDurationText, button, button.dfDur, opts) then
                pcall(button.SetDurationText, button, button.dfDur, { textFormatter = fmt })
            end
            button._boundDur = true
        end
    end

    -- dispel-type SYMBOL letter (config-driven). Blizzard writes the school glyph into
    -- our fontstring, blind.
    if cfg.showDispelSymbol and not button._boundDispelSym then
        button._boundDispelSym = true
        if not button.dfSymbol then
            button.dfSymbolHolder = CreateFrame("Frame", nil, button)
            button.dfSymbolHolder:SetAllPoints(button)
            button.dfSymbol = button.dfSymbolHolder:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
            button.dfSymbol:SetPoint("CENTER")
        end
        button.dfSymbolHolder:SetFrameLevel(base + 8)
        ACC.BindDispelText(button, button.dfSymbol)
    end

    StyleGlow(handle, button, size, sizeH)
end

-- ============================================================
-- FLOW LAYOUT
-- ============================================================

-- Honour the indicator's orientation. The anchor frame is one icon big and sits at the
-- configured position; the row must flow OUT of that point in the configured direction,
-- or a TOPRIGHT/right-to-left indicator (Healers) spills icons rightward off the frame.
-- The gap between icons on a line (main) and between lines (cross).
--
-- Cell's spacing setting is {X, Y} on SCREEN axes (Icons_SetOrientation: X is always the
-- horizontal gap, Y the vertical one), while the flow layout thinks in main/cross, so a
-- vertical row swaps them. Indicators without that setting fall back to the single
-- cfg.spacing on both.
local function Spacing(cfg)
    local x, y = cfg.spacingX, cfg.spacingY
    if type(x) ~= "number" or type(y) ~= "number" then
        local s = cfg.spacing or 2
        return s, s
    end
    if cfg.orientation == "top-to-bottom" or cfg.orientation == "bottom-to-top" then
        return y, x
    end
    return x, y
end

local function ApplyLayout(handle)
    local c = handle.container
    if not c then return end
    local cfg = handle.config
    local main = Spacing(cfg)

    local point = ACC.ApplyFlowLayout(c, {
        orientation = cfg.orientation,
        num = cfg.num or 3,
        numPerLine = cfg.numPerLine,
        anchor = cfg.anchor,
        width = cfg.size or 22,
        height = cfg.sizeH or cfg.size or 22,
        spacing = main,
    })

    -- pin the container to the SAME side (or corner) of the anchor frame the row flows from
    pcall(function()
        c:ClearAllPoints()
        c:SetPoint(point, handle.frame, point, 0, 0)
    end)
end

-- per-group cell size passed to AddAuraGroup
local function GroupLayout(cfg)
    local size = cfg.size or 22
    local main, cross = Spacing(cfg)
    return {
        elementWidth = size, elementHeight = cfg.sizeH or size,
        elementSpacing = main, lineSpacing = cross, groupSpacing = 0,
    }
end

-- How many icons ONE group may show, given its position in the declaration order.
--
-- ⚠ There is no cross-group total anywhere in the API: maxFrameCount is per GROUP, and
-- SetFlowLayoutMaximumLineSize is a line-WRAP budget (overflow starts a second row, it is
-- never clipped). So the total is whatever we hand out here, and handing it out badly is
-- silent in one direction and ugly in the other.
--
-- Splitting `num` evenly across the groups was worse than it looks. The important display
-- declares five categories and defaults to num=3, so every group got ceil(3/5) = 1:
--   * the common case UNDER-fills -- three boss debuffs and nothing else is one populated
--     group and four idle ones, so two of the three icons the user asked for silently
--     never appear;
--   * and the worst case still overshoots anyway (five populated groups = 5 > 3), so the
--     even split did not even buy the cap it was paying for.
--
-- Declaration order already IS the priority order (BuildRecords declares important-first),
-- so the budget follows it: the first group gets the whole `num`, everyone below gets one
-- slot to prove they have something. num=3 over five categories is 3,1,1,1,1 -- worst case
-- 7 instead of 15, and the case that actually happens is correct.
--
-- Index is the position among groups that were ADDED SUCCESSFULLY (handle._groupKeys),
-- not among records: if the top record's filter string is rejected, the next one becomes
-- the first real group and inherits the full budget. Keep Build and Handle:SetNum both
-- calling this -- they used to carry the same formula twice.
--
-- A FIXED group always gets exactly its own count and is invisible to that ranking, so
-- "first" means first FLEXIBLE group. The short-debuff group sits on top of the important
-- display for its ordering, not for its share: with it first and flexible, the boss/role
-- group would drop to 1 and the common case above would break again. `flexIndex` is the
-- position among the flexible groups only (see FlexCount).
--
-- bars (one flow group PER SPELL, see BuildRecords): every group is exactly one row, in
-- declaration order -- there the first group must NOT take the whole `num`, or the first
-- spell would be allowed `num` rows and the others one each. `num` is the line-wrap
-- budget only (ApplyLayout). The over-cap collapse is a single group and keeps `num`.
-- icons with listOrder on (cfg.spellOrder) follow the same rule: one icon per spell.
local FIXED_BUDGET = { short = 1 }

local function GroupBudget(cfg, key, flexIndex, total)
    local wanted = cfg.num or 3
    if total <= 1 then return wanted end
    local fixed = FIXED_BUDGET[key]
    if fixed then return fixed end
    if cfg.customStyle == "bars" or cfg.spellOrder then return 1 end
    return flexIndex == 1 and wanted or 1
end

local function FlexCount(keys)
    local n = 0
    for _, key in ipairs(keys) do
        if not FIXED_BUDGET[key] then n = n + 1 end
    end
    return n
end

-- Table-valued options need a CONTENT signature, and the config must remember the
-- signature rather than the table. Both halves matter, and each one was a bug:
--
--   * Some tables arrive fresh every call (spellIDs is rebuilt per push), so comparing by
--     reference reports "changed" every time and rebuilds the container on every touch.
--   * Others are mutated IN PLACE by the options panel -- Cell's font widget edits
--     indicatorTable["font"][2] directly and then fires with the same table. There the
--     reference is stable AND self.config[k] points at that very table, so the stored
--     "old" value moves with the new one: identity says unchanged, and so does any content
--     compare against it. That is why dragging the Healers duration font size did nothing.
--
-- Snapshotting the signature at the moment we accept a value is the only comparison that
-- survives both. Keys AND values: font tables are arrays whose keys never change, so a
-- keys-only signature reports "identical" no matter what the user drags.
local function TableSig(t)
    if type(t) ~= "table" then return nil end
    local parts = {}
    for k, v in pairs(t) do
        parts[#parts + 1] = tostring(k) .. "=" .. (type(v) == "table" and TableSig(v) or tostring(v))
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

-- ============================================================
-- CONTAINER PARK
--
-- WoW frames cannot be destroyed, so every container a rebuild throws away stays resident
-- until /reload. Re-pointing already killed the roster-churn rebuilds (Handle:SetUnit), but
-- the ones that remain are the expensive kind: an automatic LAYOUT SWITCH rebuilds every
-- container on every unit button at once, and people switch layouts every time they zone.
--
-- So a torn-down host is parked under its build key instead of orphaned, and the next build
-- asking for that exact key takes it back. Dungeon -> raid -> dungeon then costs one set of
-- containers, not three.
--
-- ⚠ WHAT THE KEY MUST COVER: everything baked into the container at build time -- the group
-- topology AND the per-button styling. Styling is in there because an existing AuraButton
-- can only be styled from initializeFrame: once auras are secret, Restyle cannot touch it
-- and rebuilds instead (see Handle:Restyle) -- which is exactly the situation inside the
-- instance where the layout just switched. A container is therefore only ever handed to a
-- handle that would have styled its buttons identically.
-- Live-settable state (unit, frame level, layout geometry, maxFrameCount) is deliberately
-- NOT in the key -- Build re-sends all of it.
-- ============================================================

-- Kill switch. If a reused container ever comes back showing the wrong unit's auras or a
-- blank row, turn it off and /reload: every build then creates fresh, as it did before.
--   /run Cell.AuraDisplay.PARK_ENABLED=false
AD.PARK_ENABLED = true
local PARK_CAP = 240        -- parked hosts held at once; past this, teardown orphans as before
local park, parkCount = {}, 0
local parkHolder

local function ParkHolder()
    if not parkHolder then
        parkHolder = CreateFrame("Frame", nil, UIParent)
        parkHolder:Hide()   -- parked hosts must not render or lay out while stored
    end
    return parkHolder
end

local function ParkKey(handle, records, slotMode)
    local parts = {slotMode and "ov" or "flow", handle._testMinimal and "min" or ""}
    for _, rec in ipairs(records) do
        parts[#parts + 1] = rec.key .. "~" .. rec.filter .. "~" .. (TableSig(rec.candidateFilters) or "")
    end
    parts[#parts + 1] = "cfg:" .. (TableSig(handle.config) or "")
    -- StyleButton reads the dispel palette straight out of CellDB rather than from config,
    -- so it belongs to the key as well: a container styled with the old colours must not be
    -- handed to a handle expecting the new ones.
    parts[#parts + 1] = "pal:" .. (TableSig(CellDB and CellDB["debuffTypeColor"]) or "")
    -- fix from MiliUI: same for the duration time format -- StyleButton binds its formatter, and
    -- the formatter follows the global setting rather than config
    parts[#parts + 1] = "tf:" .. ACC.DurationTimeFormat()
    return table.concat(parts, "|")
end

-- Quiesce the handle's host and stash it (its container, buttons and group keys ride along),
-- or orphan it exactly the way this used to when parking is off/full/unsafe.
local function ParkOrDiscard(handle)
    local host, c = handle.host, handle.container
    handle.host, handle.container = nil, nil

    -- glow pause hook, paired with Glow_Resume in Build. Currently a no-op in the lib: the
    -- Attach glows are declarative AnimationGroups with no driver to unsubscribe, and they
    -- keep playing under a parked host at negligible cost. Kept as the lib's interface.
    local LCG = Cell.MiliUIGlow
    if LCG and LCG.Glow_Suspend then
        for _, b in ipairs(handle.buttons or {}) do
            if b.dfGlow then LCG.Glow_Suspend(b.dfGlow) end
        end
    end

    -- ⚠ Nothing beyond SetEnabled/Hide is ever called ON the container: it carries Forbidden
    -- Aspects, a refused SetParent would be swallowed by the pcall, and the container would
    -- keep rendering under its replacement. The host is ours -- moving that moves it.
    if c then
        pcall(function() c:SetEnabled(false) end)
        if not host then
            pcall(function() c:Hide() end)
            AD.stats.discards = AD.stats.discards + 1
            return
        end
    end
    if not host then return end

    host._adOwner = nil     -- a late initializeFrame must not append to a handle that let go
    host:Hide()
    host:ClearAllPoints()

    local key = handle._parkKey
    if AD.PARK_ENABLED and c and key and parkCount < PARK_CAP then
        host._adGroupsAdded = handle._groupsAdded
        host:SetParent(ParkHolder())
        -- verify the host actually went quiet; a host that still shows would draw its icons
        -- on top of whatever replaced it, and parking it would spread that to the next user
        if not host:IsShown() then
            local stack = park[key]
            if not stack then stack = {}; park[key] = stack end
            stack[#stack + 1] = host
            parkCount = parkCount + 1
            AD.stats.parks = AD.stats.parks + 1
            return
        end
    end

    host:SetParent(nil)
    -- verify the disposal actually took. If this ever trips, the ghost icons are NOT a
    -- teardown-order problem and AD.Ghosts() will say so instead of us guessing.
    if host:IsShown() or host:GetParent() then
        handle._disposeFailed = (handle._disposeFailed or 0) + 1
    end
    AD.stats.discards = AD.stats.discards + 1
end

local function AcquireParked(key)
    if not AD.PARK_ENABLED then return nil end
    local stack = park[key]
    if not stack or #stack == 0 then return nil end
    local host = table.remove(stack)
    if #stack == 0 then park[key] = nil end
    parkCount = parkCount - 1
    if not host._adContainer then return nil end -- can't happen; never hand back a bare host
    return host
end

-- /cab park  -- what is being held, and under how many distinct keys
function AD.ParkStats()
    local keys = 0
    for _ in pairs(park) do keys = keys + 1 end
    return parkCount, keys
end

-- ============================================================
-- GROUP DECLARATION
--
-- Declares `records` on the handle's container. Split out of Build because a container can
-- now receive its groups later than its creation (see LAZY GROUPS below Build) -- and that
-- later call may land in combat.
--
-- strict: combat. Stop at the FIRST refused declaration with nothing added, and return
-- false, so the caller can hand the whole set to the regen queue instead of leaving a
-- half-declared container behind. Out of combat a refused group is recorded and skipped,
-- exactly as it always was (a rejected filter must not take the other groups with it).
-- ============================================================
local function AddGroups(handle, host, c, records, slotMode, strict)
    local groupLayout = GroupLayout(handle.config)
    -- ⚠ maxFrameCount is PER GROUP, not per container. The important display declares five
    -- category groups, so num=3 meant "up to 15 icons" and made Blizzard pre-allocate a
    -- batch of 10 buttons PER GROUP (50 for three visible icons). The budget is handed out
    -- per group by GroupBudget -- read the note above it before changing the shape.
    local first = true

    for _, rec in ipairs(records) do
        -- a group whose filter subtracts "dispellable by me" never holds an aura the "+"
        -- could mark; stamped per button so StyleButton skips the badge there
        local noDispelBadge = rec.filter:find("!" .. TOKEN_DISP, 1, true) and true or nil
        local initFn = function(button)
            -- ⚠ Resolve the owner through the HOST, never through the captured `handle`.
            -- Blizzard keeps this closure inside the group for the container's whole life,
            -- and a parked container comes back owned by a different handle -- a captured
            -- one would append the button to a list nobody reads and style it from a config
            -- nobody is showing.
            local h = host._adOwner
            if not h then return end
            h._initCount = (h._initCount or 0) + 1
            if slotMode then pcall(function() button:SetAllPoints(c) end) end
            -- Per-spell effect slots: stamp the record's colour BEFORE StyleButton so the
            -- builder can read it. Stamped once, at creation, and never re-read from the
            -- engine -- the park key covers the record set, so a returning button always
            -- carries the colour its record was built with.
            if rec.effColor ~= nil then button._adEffColor = rec.effColor end
            -- rect colour-band companion slot (see BuildRecords): same rule -- stamped at
            -- creation, never re-read; threshold/colour live in rec.key, so a returning
            -- button always carries the band it was bound with
            if rec.band then button._adBand = rec.band end
            -- Same for the boss badge. It never has to come off again: bossBadge is structural
            -- (a toggle rebuilds) and part of the park key, so this button only ever serves
            -- a config that asked for it.
            if rec.badge then button._adBadge = true end
            if noDispelBadge then button._adNoDispelBadge = true end
            -- ⚠ Tracked HERE and nowhere else. This is the only place a genuinely new
            -- button arrives; StyleButton must never append, because Restyle iterates this
            -- very list and calls StyleButton on each entry -- appending from there grew
            -- the list exactly as fast as the iterator advanced, so the loop never ended
            -- and the client froze on every option change that triggers a restyle.
            tinsert(h.buttons, button)
            local okS, errS = pcall(StyleButton, h, button)
            if not okS and h._errors and #h._errors < 6 then -- cap: 50 identical lines helps nobody
                h._errors[#h._errors + 1] = "style: " .. tostring(errS)
            end
        end
        local okG, errG
        if slotMode then
            -- single slot covering the frame (AddAuraGroup eagerly batches; AddAuraSlot
            -- is the genuine single-icon/overlay primitive)
            okG, errG = pcall(c.AddAuraSlot, c, rec.key, rec.filter, {
                initializeFrame = initFn,
                candidateFilters = rec.candidateFilters,
            })
        else
            okG, errG = pcall(c.AddAuraGroup, c, rec.key, rec.filter, {
                -- position among flexible groups added so far (+1 = this one, if flexible)
                maxFrameCount = GroupBudget(handle.config, rec.key, FlexCount(handle._groupKeys) + 1, #records),
                initializeFrame = initFn,
                layout = groupLayout,
                candidateFilters = rec.candidateFilters,
            })
        end
        if okG then
            handle._groupsAdded = handle._groupsAdded + 1
            -- remembered so SetNum can drive maxFrameCount live (slots are always 1)
            if not slotMode then handle._groupKeys[#handle._groupKeys + 1] = rec.key end
        else
            if strict and first then
                handle._errors[#handle._errors + 1] = "combat Add[" .. rec.key .. "]: " .. tostring(errG)
                return false
            end
            handle._errors[#handle._errors + 1] = "Add[" .. rec.key .. "] (" .. rec.filter .. "): " .. tostring(errG)
        end
        first = false
    end
    return true
end

-- ============================================================
-- BUILD  (create -> SetUnit -> AddAuraGroup* -> SetEnabled LAST)
-- ============================================================

local function Build(handle, why)
    if handle._destroyed then return end
    -- ⚠ Decided BEFORE the combat gate: nothing to tear down, and the early return below
    -- (disabled / no unit) would build nothing either. Queueing that is pure noise -- a full
    -- indicator pass that lands in combat (a /reload mid-fight) put every never-shown NPC and
    -- spotlight handle in the regen queue: 2026-09-14, 225 queued, 135 of them enable/disable
    -- on buttons without a unit. SetUnit/SetEnabled bring the handle back here when it can build.
    if not handle.host and not handle.container and not (handle.enabled and handle.unit) then
        handle._pendingBuild = nil
        AD._pending[handle] = nil
        return
    end
    -- PROBE B (/cab probe build | reloadbuild): _probeBypassCombat is set only around the
    -- probe's own Build call. CombatBuild returns false unless the saved switch is on, in
    -- which case it has just run this build itself (re-entering with the bypass set).
    if InCombatLockdown() and not handle._probeBypassCombat then
        if AD._probe and AD._probe.CombatBuild(handle, why) then return end
        handle._pendingBuild = true
        if AD._defer then AD._defer(handle, why or "build") end
        Trace(handle, "建置延到脫戰 why=%s", why or "build")
        return
    end
    handle._pendingBuild = nil
    Trace(handle, "建置 why=%s unit=%s", why or "build", handle.unit)

    -- Tear down the previous native container (add-only topology -> recreate on change).
    -- ⚠ The AuraContainer carries Forbidden Aspects, so Hide()/SetParent() ON IT can be
    -- refused for a tainted caller -- and the pcall then swallows the refusal, leaving the
    -- old container rendering *underneath* the new one (the duplicated stack counts that
    -- only /reload cleared). So every build gets its own plain host frame that WE own:
    -- hiding and orphaning that is never forbidden, and it takes the container with it.
    -- Parked under the key it was BUILT with, not the one about to be computed (the config
    -- may have just changed -- that is why we are rebuilding). See the PARK section.
    ParkOrDiscard(handle)
    -- ⚠ REPLACED, not wiped: the old list belongs to the parked host now. Those buttons are
    -- still its buttons, they keep their styling, and they come back together or not at all.
    handle.buttons = {}
    handle._groupKeys = nil
    -- a shell's pending declaration belonged to the host that was just parked
    handle._groupsDeferred, handle._pendingGroups = nil, nil
    -- Identity-gate state is re-derived from THIS build's records below. Clearing it here
    -- is what lets a handle rebuilt onto non-vulnerable filters drop a stale hidden flag
    -- instead of staying hidden forever; the assist verdict resets too, because a fresh
    -- parse has no fail-open history to recover from.
    handle._gateVulnerable, handle._gateSourceRelative, handle._gateCFDependent = nil, nil, nil
    handle._gateAssist, handle._gateVisible, handle._gateConnected = nil, nil, nil
    handle._gateFaction = nil

    if not handle.enabled or not handle.unit then return end

    -- Compute the records FIRST. A container with no groups renders nothing, yet still costs
    -- a Frame + an AuraContainer + a batch of AuraButtons on every unit button -- that is
    -- exactly what the three cooldown indicators were doing with empty curated lists.
    -- Nothing to show => build nothing.
    local records = handle.records or BuildRecords(handle.config)
    if #records == 0 then return end

    for _, rec in ipairs(records) do
        if RecordVulnerableToIdentityGate(rec) then handle._gateVulnerable = true end
        if RecordSourceRelative(rec) then handle._gateSourceRelative = true end
        if RecordUsesCandidateFilters(rec) then handle._gateCFDependent = true end
    end

    -- ⚠ declared here, not further down: ParkKey reads it, and a `local` declared after the
    -- read would silently resolve to a nil global there (every overlay keyed as flow).
    -- Slot mode = ONE AddAuraSlot filling the frame: the dispel health-bar highlight and
    -- every effect style (colour/border/rect/texture). Flow mode = a row of icons.
    local slotMode = IsSlotMode(handle.config)

    local key = ParkKey(handle, records, slotMode)
    handle._parkKey = key
    handle._parkRecords = records -- Restyle re-keys against these (see the note there)

    local host, c = AcquireParked(key)
    local reused = host ~= nil
    if reused then
        c = host._adContainer
        host:SetParent(handle.frame)
        host:ClearAllPoints()
        host:SetAllPoints(handle.frame)
        host._adOwner = handle
        host:Show()
        -- its buttons come back with it, already initialised and styled for exactly this key
        handle.buttons = host._adButtons
        local LCG = Cell.MiliUIGlow
        if LCG and LCG.Glow_Resume then
            for _, b in ipairs(handle.buttons) do
                if b.dfGlow then LCG.Glow_Resume(b.dfGlow) end
            end
        end
        handle._groupKeys = host._adGroupKeys
        AD.stats.reuses = AD.stats.reuses + 1
    else
        host = CreateFrame("Frame", nil, handle.frame)
        host:SetAllPoints(handle.frame)

        local ok
        ok, c = pcall(CreateFrame, "AuraContainer", nil, host, "CustomAuraContainerTemplate")
        if not ok or not c then
            host:Hide()
            host:SetParent(nil)
            return
        end
        host._adContainer = c
        host._adButtons = handle.buttons
        host._adGroupKeys = {}
        host._adOwner = handle
        handle._groupKeys = host._adGroupKeys
        AD.stats.builds = AD.stats.builds + 1
    end
    handle.host = host
    handle.container = c
    -- honour the indicator's frameLevel: the AuraButtons inherit their level from THIS chain
    -- (handle.frame -> host -> AuraContainer -> buttons), so set it BEFORE AddAuraGroup or the
    -- buttons keep the default level and the name text (indicatorFrame + level) covers them no
    -- matter what the frameLevel option is set to.
    if handle._hostLevel then
        pcall(function() host:SetFrameLevel(handle._hostLevel) end)
        pcall(function() c:SetFrameLevel(handle._hostLevel) end)
    end
    handle._errors = {}          -- diagnostics: per-step failures (see AD.Debug)
    -- how many buttons Blizzard asked us to style: a reused container already asked, once
    handle._initCount = reused and #handle.buttons or 0
    handle._groupsAdded = reused and (host._adGroupsAdded or #handle._groupKeys) or 0
    handle._enabledWhileVisible = false

    if slotMode then
        -- the slot covers its anchor frame (health bar, unit button, wherever the indicator
        -- put it); no flow layout
        pcall(function() c:SetAllPoints(handle.frame) end)
    else
        ApplyLayout(handle)
    end

    -- SetUnit BEFORE groups/slots
    local okU, errU = pcall(function() c:SetUnit(handle.unit) end)
    if not okU then handle._errors[#handle._errors + 1] = "SetUnit: " .. tostring(errU) end

    -- diagnostics: what filters/cf this container actually built with
    handle._recordInfo = {}
    -- 原始 filter 字串，給 inspect 拿去對照單位身上實際的光環
    handle._recordFilters = {}
    for _, rec in ipairs(records) do
        handle._recordFilters[#handle._recordFilters + 1] = {
            key = rec.key, filter = rec.filter, cf = rec.candidateFilters ~= nil,
        }
        local cfDesc = ""
        if rec.candidateFilters then
            local keys = {}
            for k in pairs(rec.candidateFilters) do keys[#keys + 1] = k end
            cfDesc = " +cf{" .. table.concat(keys, ",") .. "}"
        end
        handle._recordInfo[#handle._recordInfo + 1] = rec.key .. "=" .. rec.filter .. cfDesc
            .. (rec.badge and " [!]" or "")
    end
    handle._modeDbg = handle.config.mode or "important"

    -- ⚠ A REUSED container already carries exactly these groups -- they are part of the park
    -- key -- with their buttons created, initialised and styled. Declaring them here would
    -- add every one a second time, so only a fresh container (or a parked SHELL, which never
    -- got its groups) declares anything.
    local needGroups = not reused or host._adShell
    if needGroups and AD.LAZY_GROUPS and not handle.frame:IsVisible() then
        -- SHELL: host + container + unit, no groups => no AuraButtons yet. The groups are
        -- declared the first time the button is actually on screen (see LAZY GROUPS below).
        -- ⚠ No SetEnabled either: SetEnabled stays LAST, after the groups, as always.
        host._adShell = true
        handle._groupsDeferred = true
        handle:_ApplyVisibility()
        handle:ApplyIdentityGate()
        -- a boss / raid slot inside an instance: declare now, sliced, rather than on the
        -- ENCOUNTER_START frame that first shows it
        if AD._PrewarmWanted(handle) and not InCombatLockdown() then
            AD._QueueGroups(handle, true)
        end
        return
    end
    if needGroups then
        AddGroups(handle, host, c, records, slotMode, false)
        host._adShell = nil
    end

    -- SetEnabled LAST (gates aura-event registration). Only "counts" if the frame is
    -- visible right now; otherwise ReassertEnable() re-runs it when the button shows.
    local okE, errE = pcall(function() c:SetEnabled(true) end)
    if not okE then handle._errors[#handle._errors + 1] = "SetEnabled: " .. tostring(errE) end
    handle:_ApplyVisibility()
    -- Whatever the gate says right now is this parse's baseline (_gateAssist was cleared
    -- above, so this probe records rather than recovers).
    handle:ApplyIdentityGate()
    if reused then
        -- ⚠ A container that has already parsed does NOT re-parse just because SetUnit
        -- changed underneath it -- same trap as Handle:SetUnit and GateRefresh. Without the
        -- Hide/Show bounce that crosses the partition, the row keeps showing the auras of
        -- whichever unit this container was parked from.
        handle._enabledWhileVisible = false
        handle:ReassertEnable()
        if not handle._enabledWhileVisible then handle:GateRefresh() end
    elseif handle.frame:IsVisible() then
        handle._enabledWhileVisible = true
    end
end

-- regen flush
--
-- ⚠ TIME-SLICED. This used to drain the whole queue inside the PLAYER_REGEN_ENABLED
-- handler, and every Build in it is a CreateFrame("AuraContainer") + N AddAuraGroup + a
-- pre-allocated batch of AuraButtons. A layout switch, a spec change, boss frames binding
-- on ENCOUNTER_START, a raid joined mid-pull -- each of those queues a build on EVERY
-- container of EVERY affected button, and 40 buttons x ~8 containers all coming due in
-- one script execution is what tripped Blizzard's per-script limit:
--     AuraDisplay.lua:1334: script ran too long   (2026-09-06, unit=boss5 was just where
--     the budget happened to run out -- the stack was regen -> Build -> ParkOrDiscard)
-- Same recipe as the post-fight settle: a few ms per frame, then yield. The queue is
-- consumed with next(), so a Build that re-defers itself (re-pulled mid-drain) or a
-- Destroy that pulls its handle out are both fine, and whatever is left when combat
-- starts again simply waits for the next regen.
do
    local regen = CreateFrame("Frame")
    regen:RegisterEvent("PLAYER_REGEN_ENABLED")
    AD._pending = {}
    AD.FLUSH_BUDGET_MS = 8      -- per-frame build budget; /run Cell.AuraDisplay.FLUSH_BUDGET_MS = n
    -- Log line when a regen queue is at least this long. Persisted in CellDB and OFF by
    -- default: this is a producer-hunt diagnostic, players must never see it. /cab report <n>
    -- fix from MiliUI: 只寫進除錯主控台（/cell debug 的光環分類），不再印聊天框
    local function ReportMin()
        local v = CellDB and tonumber(CellDB["auraQueueReportMin"])
        return v or 0
    end
    local flushTicker
    local restyleList           -- snapshot, taken once the build queue is empty

    -- One queued item. Builds first (a restyle on a handle that is about to be rebuilt
    -- would be wasted), then the restyles refused during combat -- without the replay the
    -- buttons keep whatever state they had when the option was changed.
    local function Step()
        local h = next(AD._pending)
        if h then
            AD._pending[h] = nil
            if h._pendingBuild then
                Build(h)
            elseif h._pendingGroups then
                -- combat refused a shell's first-show declaration; declare it now. Its
                -- own re-parse bounce makes any gate kick queued alongside redundant.
                h._pendingGroups, h._pendingGateKick = nil, nil
                if h._groupsDeferred and h.container and not h._destroyed then
                    h:_AddDeferredGroups()
                end
            elseif h._pendingGateKick then
                -- an identity-gate recovery that landed mid-combat only got to mark the
                -- container dirty; the bounce that actually re-parses is OOC-only
                h._pendingGateKick = nil
                h:GateRefresh()
            end
            return true
        end
        if not restyleList then
            restyleList = {}
            for inst in pairs(AD._instances or {}) do
                if inst._restylePending then restyleList[#restyleList + 1] = inst end
            end
        end
        local r = table.remove(restyleList)
        if r then
            if r._restylePending and not r._destroyed then r:Restyle() end
            return true
        end
        return false
    end

    local function Stop(t)
        t:Cancel()
        if flushTicker == t then flushTicker = nil end
        restyleList = nil
    end

    local function Tick(t)
        -- re-pulled: Build/Restyle would only re-defer themselves; the next regen restarts
        if InCombatLockdown() then Stop(t); return end
        local start = debugprofilestop()
        repeat
            if not Step() then Stop(t); return end
        until debugprofilestop() - start >= AD.FLUSH_BUDGET_MS
    end

    regen:SetScript("OnEvent", function()
        if flushTicker then return end
        local n, whys = 0, {}
        for h in pairs(AD._pending) do
            n = n + 1
            local why = h._deferWhy or "?"
            whys[why] = (whys[why] or 0) + 1
        end
        AD.stats.flushLast = n
        if n > AD.stats.flushPeak then AD.stats.flushPeak = n end
        -- A long queue is the symptom being hunted (see AD._defer). Say so right after the
        -- fight that produced it, with the breakdown of THIS queue, so nobody has to remember
        -- which pull it was.
        local reportMin = ReportMin()
        if reportMin > 0 and n >= reportMin then
            local list = {}
            for why, c in pairs(whys) do list[#list + 1] = {why, c} end
            table.sort(list, function(a, b) return a[2] > b[2] end)
            for i, e in ipairs(list) do list[i] = e[1] .. " " .. e[2] end
            -- fix from MiliUI: 這是自動回報、不是玩家下的指令，只進除錯主控台，不洗聊天框
            F.Log("aura", ("脫戰時佇列 %d 筆：%s"):format(n, table.concat(list, "、")))
        end
        restyleList = nil
        flushTicker = C_Timer.NewTicker(0, Tick)
        Tick(flushTicker)   -- first slice right now: the usual one-or-two-item queue lands as before
    end)

    -- `why` names the producer. The flush is sliced so a long queue cannot error any more,
    -- but a long queue is still a symptom -- something is queueing work per unit button
    -- during combat -- and the counts in /cab stats (and the tag on each PENDING-BUILD
    -- line of /cab ghosts) are how that something gets a name.
    function AD._defer(h, why)
        why = why or "?"
        if not AD._pending[h] then AD._pending[h] = true end
        h._deferWhy = why
        local w = AD.stats.deferWhy
        w[why] = (w[why] or 0) + 1
    end
end

-- ============================================================
-- LAZY GROUPS
--
-- Every AddAuraGroup makes Blizzard pre-allocate a batch of AuraButtons (FrameCreationBatch
-- Size = 10, the frame provider's anti-fingerprinting batch), each styled by StyleButton
-- with its own Cooldown / holders / textures -- and WoW frames can never be freed. Declaring
-- groups on every handle at login cost 140 groups -> 1400 AuraButtons for a SOLO layout
-- (heap census 2026-09-27, standing in a city): boss1-8 and the spotlight slots own full
-- containers although they are almost never on screen.
--
-- So a handle whose frame is not visible when it builds gets a SHELL: host + container +
-- SetUnit, no groups (no buttons), not enabled. The groups are declared the first time the
-- frame is actually visible -- hooked where visibility already re-asserts (ReassertEnable,
-- GateRefresh, _ApplyVisibility). Once declared they stay: hiding the button again does not
-- tear anything down (teardown cannot free frames; rebuilding on the next show would leak).
--
-- ⚠ FIRST SHOW IN COMBAT IS THE NORMAL CASE for boss frames (ENCOUNTER_START). The
-- declaration then runs in combat, on an existing container. Declaring a group on a live
-- container is EXPECTED to be combat-legal (the container is ours and nothing protected is
-- touched), but that is not verified here yet -- so it is pcall'd, strict (first refusal =
-- nothing added), and a refusal falls back to the regen queue ("lazy-combat"). /cab stats
-- counts both outcomes; a non-zero failure count is the answer to that question.
--
-- ⚠ Never inline from the show hooks: the button's OnShow can be running inside a secure
-- show (RegisterUnitWatch), and declaring a group creates and styles ten frames. The work
-- goes through a queue drained NEXT frame with the same per-frame budget as the regen flush,
-- which also keeps a boss pull or a raid join from declaring dozens of groups in one frame.
--
-- PREWARM: inside a party/raid/scenario instance, out of combat, the shells of boss1-5 and
-- of the raid slots the group already fills are declared ahead of time (same queue, forced
-- past the visibility test), so the pull does not pay for them. The in-combat declaration
-- stays as the last line of defence.
--
-- Kill switches (this session, for every build from then on; shells that already exist
-- still get their groups on first show):
--   /run Cell.AuraDisplay.LAZY_GROUPS = false
--   /run Cell.AuraDisplay.PREWARM_ENABLED = false
-- ============================================================
AD.LAZY_GROUPS = true
AD.PREWARM_ENABLED = true
do
    local PREWARM_BOSSES = 5
    -- explicit head/tail: the drained slots are nil'd, so #lazyQ would be meaningless
    local lazyQ, lazyForce, head, tail = {}, {}, 1, 0
    local lazyTicker

    local function Tick(t)
        local start = debugprofilestop()
        while head <= tail do
            local h = lazyQ[head]
            lazyQ[head] = nil
            head = head + 1
            local force = lazyForce[h]
            lazyForce[h] = nil
            if h._groupsDeferred and h.container and not h._destroyed
                and (force or h.frame:IsVisible()) then
                local t0 = debugprofilestop()
                h:_AddDeferredGroups()
                if force then
                    AD.stats.prewarmHandles = AD.stats.prewarmHandles + 1
                    AD.stats.prewarmMs = AD.stats.prewarmMs + (debugprofilestop() - t0)
                end
            end
            if debugprofilestop() - start >= AD.FLUSH_BUDGET_MS then return end
        end
        t:Cancel()
        if lazyTicker == t then lazyTicker = nil end
        lazyQ, head, tail = {}, 1, 0
    end

    -- force = prewarm: declare even while the frame is hidden. A plain entry re-checks
    -- visibility when its turn comes (a button that flashed on and off again stays a shell).
    function AD._QueueGroups(h, force)
        if not h._groupsDeferred or h._destroyed then return end
        if not force and not h.frame:IsVisible() then return end
        local cur = lazyForce[h]
        if cur ~= nil then
            if force then lazyForce[h] = true end
            return
        end
        lazyForce[h] = force and true or false
        tail = tail + 1
        lazyQ[tail] = h
        if not lazyTicker then lazyTicker = C_Timer.NewTicker(0, Tick) end
    end

    function AD.LazyQueueLength()
        return tail - head + 1
    end

    -- ---- prewarm ------------------------------------------------------------------------
    local prewarmZone = false

    function AD._PrewarmWanted(h)
        if not prewarmZone or not AD.PREWARM_ENABLED then return false end
        local u = h.unit
        if type(u) ~= "string" then return false end
        local b = tonumber(u:match("^boss(%d+)$"))
        if b then return b <= PREWARM_BOSSES end
        local r = tonumber(u:match("^raid(%d+)$"))
        if r then return IsInRaid() and r <= GetNumGroupMembers() end
        return false
    end

    local sweepQueued, sweepAfterRegen = false, false
    local function Sweep()
        sweepQueued = false
        local okI, inInstance, kind = pcall(IsInInstance)
        prewarmZone = okI and inInstance and (kind == "party" or kind == "raid" or kind == "scenario") or false
        if not prewarmZone or not AD.PREWARM_ENABLED or not AD.LAZY_GROUPS then return end
        -- a zone-in that landed mid-fight (or a pull right after the loading screen) waits
        -- for regen; the in-combat declaration covers anything that shows before then
        if InCombatLockdown() then
            sweepAfterRegen = true
            return
        end
        local n = 0
        for h in pairs(AD._instances or {}) do
            if h._groupsDeferred and not h._destroyed and AD._PrewarmWanted(h) then
                n = n + 1
                AD._QueueGroups(h, true)
            end
        end
        if n > 0 then AD.stats.prewarmSweeps = AD.stats.prewarmSweeps + 1 end
    end

    local zone = CreateFrame("Frame")
    zone:RegisterEvent("PLAYER_ENTERING_WORLD")
    zone:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    zone:RegisterEvent("PLAYER_REGEN_ENABLED")
    zone:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if not sweepAfterRegen then return end
            sweepAfterRegen = false
        end
        -- after the loading screen's layout switch and its rebuilds have settled; a shell
        -- rebuilt later still prewarms itself from Build while the zone flag stays up
        if not sweepQueued then
            sweepQueued = true
            C_Timer.After(2, Sweep)
        end
    end)
end

-- ============================================================
-- PUBLIC HANDLE
-- ============================================================

local Handle = {}
Handle.__index = Handle

function Handle:GetFrame() return self.frame end
function Handle:SetPoint(...) self.frame:ClearAllPoints(); self.frame:SetPoint(...) end

-- Match the container chain's frame level to the indicator's frameLevel so its AuraButtons
-- render above/below siblings as configured. Existing buttons were levelled by Blizzard at
-- build time, so a rebuild is needed to re-level them (frameLevel is an editbox, changes rarely).
function Handle:SetContainerLevel(lvl)
    if type(lvl) ~= "number" or self._hostLevel == lvl then return end
    self._hostLevel = lvl
    -- not built yet -> Build() applies _hostLevel itself, no rebuild needed. Already built ->
    -- set the levels now and rebuild so the existing (Blizzard-levelled) buttons re-inherit.
    if self.host then
        pcall(function() self.host:SetFrameLevel(lvl) end)
        if self.container then pcall(function() self.container:SetFrameLevel(lvl) end) end
        self:Rebuild("level")
    end
end
function Handle:ClearAllPoints() self.frame:ClearAllPoints() end

function Handle:SetSize(w, h)
    self.config.size = w or self.config.size
    self.frame:SetSize(w or self.config.size, h or w or self.config.size)
end

function Handle:SetNum(n)
    if self.config.num == n then return end
    self.config.num = n
    -- a shell has no groups to resize; they are declared from the current config later
    if self._groupsDeferred then
        if not IsSlotMode(self.config) then ApplyLayout(self) end
        return
    end

    -- maxFrameCount is a LIVE setter, so the icon count never needs a rebuild -- and a
    -- rebuild is exactly what left the old icons stacked under the new ones. Layout depends
    -- on num too (the flow line budget is a pixel budget derived from it).
    local c = self.container
    if c and c.SetAuraGroupMaxFrameCount and self._groupKeys and #self._groupKeys > 0 then
        -- same allocation Build uses -- one shared GroupBudget so the two cannot drift
        local total = #self._groupKeys
        local allOK = true
        local flex = 0
        for _, key in ipairs(self._groupKeys) do
            if not FIXED_BUDGET[key] then flex = flex + 1 end
            local per = GroupBudget(self.config, key, flex, total)
            if not pcall(c.SetAuraGroupMaxFrameCount, c, key, per) then allOK = false end
        end
        if allOK then
            ApplyLayout(self)
            return
        end
    end

    self.records = nil
    self:Rebuild("num")
end

-- keys that only affect per-button cosmetics: restyle the cached buttons instead of
-- recreating the container (a rebuild re-creates ~10 buttons per group -- far too heavy
-- for a font slider drag)
local COSMETIC_KEYS = {
    stackFont = true, durationFont = true, borderColor = true,
    -- effect-slot visuals: pure styling, so a colour/thickness/texture tweak restyles the
    -- existing slot instead of tearing the container down and rebuilding it
    effectColors = true, effectThickness = true, effectTexture = true,
    -- rect / block Pandemic fill colour: a repaint of our own texture. Its on/off switch
    -- (pandemicOn) is NOT here -- the region is handed to the engine in the initializeFrame
    -- window, so flipping it needs fresh buttons. Neither are the colour bands
    -- (effectBands): their colours are baked into a formatter that is frozen once bound.
    pandemicColor = true,
    -- block's border (colors[5]): a repaint of our own backdrop edge
    blockBorderColor = true,
    -- glow colour: the lib repaints the textures it already has (see StyleGlow)
    glowColor = true,
    -- aura tooltip on/off: StyleButton flips mouse motion on the cached buttons
    tooltip = true,
}

-- geometry keys: 12.1 has SetAuraGroupLayout as a LIVE setter and StyleButton already
-- re-applies per-button size/border, so these never need a rebuild either. Keeping them
-- off the rebuild path is what stops a size/border tweak from leaving a stale container.
local LAYOUT_KEYS = {
    size = true, sizeH = true, border = true, spacing = true, orientation = true,
    -- the icon grid: wrap budget, the two gaps, and the corner lines grow away from
    numPerLine = true, spacingX = true, spacingY = true, anchor = true,
}

function Handle:Restyle()
    -- ⚠ Combat used to `return` outright, with no flag -- the restyle was simply lost, and
    -- the option looked like it had never been applied. Flag it; the regen handler replays.
    -- A shell has no buttons to restyle, and its groups will style from the current config
    -- when declared; only the park key has to follow the config (see the re-key below).
    if self._groupsDeferred then
        self._restylePending = nil
        if self._parkKey and self._parkRecords then
            self._parkKey = ParkKey(self, self._parkRecords, IsSlotMode(self.config))
        end
        return
    end

    if InCombatLockdown() then
        self._restylePending = true
        return
    end

    -- Styling an EXISTING AuraButton is only legal from initializeFrame; once auras are
    -- secret the button is forbidden and every restricted call throws, half-applying the
    -- pass (fonts land, binds don't) -- the "text with no icon" state.
    --
    -- ⚠ But this used to defer to PLAYER_REGEN_ENABLED, and that is not the same condition:
    -- auras stay secret for a whole dungeon/encounter, not just while you are in combat. So
    -- an option changed while standing still in an instance waited for a combat-end that
    -- might never come. Rebuilding IS legal here -- it makes fresh buttons and styles them
    -- from initializeFrame -- and out of combat it costs one rebuild and applies NOW.
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        self._restylePending = nil
        self:Rebuild("restyle-secret")
        return
    end

    self._restylePending = nil
    -- snapshot the length: a numeric loop over a fixed bound cannot be walked off the end
    -- by anything that touches self.buttons mid-pass
    local n = #self.buttons
    for i = 1, n do
        local b = self.buttons[i]
        if b then pcall(StyleButton, self, b) end
    end

    -- ⚠ Re-key. The park key was taken at BUILD time and carries TableSig(config); the
    -- buttons now wear the current config instead. Left alone, a container restyled to a new
    -- ring colour or font would be parked as its OLD look and handed to the next handle that
    -- asks for that old look -- styled wrong, with no way to restyle it once auras are secret.
    if self._parkKey and self._parkRecords then
        self._parkKey = ParkKey(self, self._parkRecords, IsSlotMode(self.config))
    end
end

-- (TableSig moved above Build -- both SetOptions and the container park need it.)

-- push the current geometry onto the live container; false = caller must rebuild
function Handle:ApplyLiveLayout()
    local c = self.container
    if not c then return true end -- nothing built yet; Build will read the new config
    if self._groupsDeferred then
        -- shell: the groups will read the new config when they are declared
        if not IsSlotMode(self.config) then ApplyLayout(self) end
        return true
    end
    if not c.SetAuraGroupLayout or not self._groupKeys or #self._groupKeys == 0 then
        return false -- overlay/slot mode has no groups to relayout
    end
    local gl = GroupLayout(self.config)
    for _, key in ipairs(self._groupKeys) do
        if not pcall(c.SetAuraGroupLayout, c, key, gl) then return false end
    end
    ApplyLayout(self)
    return true
end

-- Repaint the effect slot's tint WITHOUT a restyle.
--
-- The texture is ours (created on a holder frame we own), and writing to our own regions
-- stays legal outside the initializeFrame window -- it is the BUTTON's own methods and any
-- read-back that the engine denies. That is what makes a live class-colour possible: a
-- roster shuffle re-points the container at a new unit, and this repaints the tint in the
-- same breath. Routing it through SetOptions instead would mark the config dirty and
-- rebuild the container on every roster update, which is the cost SetUnit exists to avoid.
function Handle:SetEffectClassColor(color)
    self._effClassColor = color
    self:RefreshEffectTint()
end

function Handle:RefreshEffectTint()
    local cfg = self.config
    if cfg.customStyle ~= "color" then return end
    local colors = cfg.effectColors
    if type(colors) ~= "table" or colors[1] ~= "class-color" then return end
    local r, g, b, a = ColorOr(self._effClassColor, 0.5, 0.5, 0.5, 1)
    for _, button in ipairs(self.buttons) do
        local tex = button.dfEffTex
        if tex then pcall(tex.SetVertexColor, tex, r, g, b, a) end
    end
end

function Handle:SetOptions(opts)
    if not opts then return end
    -- `num` is handled by SetNum, which drives maxFrameCount live instead of rebuilding
    local newNum = opts.num
    local structural, cosmetic, layout = false, false, false
    self._sigs = self._sigs or {}
    for k, v in pairs(opts) do
        if k ~= "num" then
            local changed
            if type(v) == "table" then
                -- compare against the SNAPSHOT, never against self.config[k] -- see TableSig
                local sig = TableSig(v)
                changed = sig ~= self._sigs[k]
                self._sigs[k] = sig
            elseif self._sigs[k] ~= nil then
                self._sigs[k] = nil -- was a table, now is not
                changed = true
            else
                changed = self.config[k] ~= v
            end
            if changed then
                if COSMETIC_KEYS[k] then
                    cosmetic = true
                elseif LAYOUT_KEYS[k] then
                    layout = true
                else
                    structural = true
                end
            end
            self.config[k] = v
        end
    end
    -- ConfigureContainer re-sends the WHOLE option set on every panel touch, so most calls
    -- carry no change at all (dragging a position slider, say). Restyling regardless walked
    -- every cached AuraButton on every unit button per drag tick -- that was the freeze.
    if structural then
        if newNum ~= nil then self.config.num = newNum end -- fold into the rebuild
        self.records = nil
        self:Rebuild("options")
        return
    end
    if newNum ~= nil then self:SetNum(newNum) end
    if layout and not self:ApplyLiveLayout() then
        self.records = nil
        self:Rebuild("options-layout")
        return
    end
    if cosmetic or layout then self:Restyle() end
end

-- ⚠ Re-point the LIVE container; do not rebuild.
--
-- This used to call Rebuild(), and it was the single biggest cost Cell paid on
-- GROUP_ROSTER_UPDATE. The secure group header re-sorts, a large slice of the buttons get a
-- new unit token, and each of those tore down and recreated EVERY container it owns -- host
-- Frame + AuraContainer + a batch of AuraButtons, each styled with its own Cooldown and
-- holder frames. All in one frame, out of combat (which is when people join and leave), with
-- nothing throttling it. And because WoW frames cannot be destroyed, Build only hides and
-- orphans the old ones: every roster change leaked a batch of frames that only /reload
-- reclaimed. That is the "gets laggier the longer the raid runs" report.
--
-- Nothing structural depends on the unit -- BuildRecords reads config alone -- so the group
-- topology is already correct for the new binding. Re-pointing is the same recipe used by
-- MiliUI_UnitFrames for vehicle swaps (Elements/Auras.lua) and by Platynator for nameplate
-- recycling: SetUnit, then a bounce, because the container does NOT re-parse on its own when
-- the token changes underneath it (UpdateAllAuras from addon context only sets dirty flags --
-- see GateRefresh).
function Handle:SetUnit(unit)
    if issecretvalue(unit) then return end
    if self.unit == unit then return end
    Trace(self, "換單位 %s → %s", self.unit, unit)
    self.unit = unit

    -- Nothing built yet, disabled, or unbinding entirely: those are Build's paths (a nil
    -- unit is how a container gets torn down, and there is nothing to re-point without one).
    if not self.container or not unit then
        self:Rebuild(unit and "setunit-nocontainer" or "setunit-nil")
        return
    end

    -- Refused: fall back to the old behaviour rather than leave the container rendering the
    -- PREVIOUS unit's auras, which is the one failure mode worse than the cost of a rebuild.
    if not pcall(function() self.container:SetUnit(unit) end) then
        Trace(self, "容器拒絕換單位 → 重建")
        self:Rebuild("setunit-refused")
        return
    end
    AD.stats.repoints = AD.stats.repoints + 1

    -- Both gate verdicts belong to the old unit. Clear them exactly as Build does, so the
    -- re-probe below records a fresh baseline instead of firing a bogus recovery edge.
    self._gateAssist, self._gateVisible, self._gateConnected = nil, nil, nil
    self._gateFaction = nil
    -- Runs first: bouncing a row the gate wants hidden does nothing (Show() on a frame whose
    -- parent chain is hidden never fires OnShow), so visibility has to settle before the kick.
    self:ApplyIdentityGate()

    -- Re-parse. ReassertEnable is the fuller kick (SetEnabled + Hide/Show) but only fires out
    -- of combat on a visible frame, and it is one-shot per binding -- this IS a new binding,
    -- so clear the latch and let it run. When it declines, GateRefresh covers the rest: it is
    -- the one that marks the container dirty in combat and replays the real bounce on regen.
    self._enabledWhileVisible = false
    self:ReassertEnable()
    if not self._enabledWhileVisible then self:GateRefresh() end
end

function Handle:SetShown(shown)
    self.shown = shown and true or false
    self:_ApplyVisibility()
end

-- Consumer intent (SetShown) composed with the two render-side latches: the identity gate
-- and the cinematic latch. Plain-frame ops only -- the secure enabled state is never
-- touched here -- so it stays combat-safe.
function Handle:_ApplyVisibility()
    local want = (self.shown ~= false) and not self._gateHidden and not self._cineLatched
    if self._traceWant ~= want then
        self._traceWant = want
        Trace(self, "%s（指示器=%s 身分閘藏=%s 過場鎖=%s）", want and "顯示" or "隱藏",
            self.shown ~= false and "開" or "關", self._gateHidden and "是" or "否",
            self._cineLatched and "是" or "否")
    end
    self.frame:SetShown(want)
    if self.container then pcall(function() self.container:SetShown(want) end) end
    -- a shell revealed by its own gate/latch/consumer: the button's OnShow never fires for that
    if want and self._groupsDeferred then AD._QueueGroups(self) end
end

-- Declare a shell's groups (see LAZY GROUPS). Called from the lazy queue's tick -- never
-- from a show hook directly -- and from the regen flush when combat refused it first time.
function Handle:_AddDeferredGroups()
    local host, c = self.host, self.container
    if not (self._groupsDeferred and host and c) then return end
    local records = self._parkRecords
    if not records then return end
    local slotMode = IsSlotMode(self.config)
    local inCombat = InCombatLockdown()

    if not AddGroups(self, host, c, records, slotMode, inCombat) then
        -- refused before anything was added: the shell stays a shell, regen declares it
        AD.stats.lazyCombatFail = AD.stats.lazyCombatFail + 1
        self._pendingGroups = true
        AD._defer(self, "lazy-combat")
        return
    end
    if inCombat then AD.stats.lazyCombatOK = AD.stats.lazyCombatOK + 1 end
    AD.stats.lazyAdds = AD.stats.lazyAdds + 1
    self._groupsDeferred, self._pendingGroups = nil, nil
    host._adShell = nil
    -- the buttons were just styled from the CURRENT config; key the host by that
    self._parkKey = ParkKey(self, records, slotMode)

    -- SetEnabled LAST, as in Build. On a visible container it registers the aura events and
    -- queues the first parse by itself; the bounce below is the belt-and-braces re-parse
    -- (in combat ReassertEnable declines and GateRefresh marks it for regen instead).
    local okE, errE = pcall(function() c:SetEnabled(true) end)
    if not okE and self._errors then self._errors[#self._errors + 1] = "SetEnabled: " .. tostring(errE) end
    self._enabledWhileVisible = false
    if self.frame:IsVisible() then
        self:ReassertEnable()
        if not self._enabledWhileVisible then self:GateRefresh() end
    end
    -- hidden (prewarm): the button's OnShow runs ReassertEnable when it finally appears
end

function Handle:SetEnabled(enabled)
    enabled = enabled and true or false
    -- ConfigureContainer calls this on EVERY option touch. A blind Rebuild tore down and
    -- recreated the entire AuraContainer (CreateFrame + SetUnit + N AddAuraGroup + ~10
    -- AuraButtons) per unit button per slider tick. `container` is nil until the first
    -- Build, so the initial creation still goes through.
    if self.enabled == enabled and self.container then return end
    self.enabled = enabled
    self:Rebuild(enabled and "enable" or "disable")
end

-- `why` is a short tag naming the caller (see AD._defer): it is what /cab ghosts and
-- /cab stats show for a build that had to wait for combat to end.
-- Build owns the combat gate (and the no-op check that has to run before it).
function Handle:Rebuild(why)
    Build(self, why or "rebuild")
end

-- Re-assert enable while the frame is actually VISIBLE. SetEnabled gates aura-event
-- registration on IsVisible(); if Build ran while the button was hidden, the container
-- enabled-but-never-registered and stays empty. Call this when the button becomes shown.
-- EXPERIMENT (2026-09-06): bounce the host DURING combat instead of queueing a gate kick.
-- The combat gates on ReassertEnable/GateRefresh date from when the bounce was a Hide() on
-- the container itself, which Blizzard refuses in combat. The bounce moved to the host --
-- a plain frame we own, Hide/Show on it is never restricted, and the container's intrinsic
-- OnShow runs secure-side. If that holds, a repoint re-parses on the spot and the regen
-- queue of "gatekick" entries (50 in one open-world fight, 2026-09-06 -- the load behind
-- the script-ran-too-long) stops existing. Handles without a host keep the old gate.
-- Test with /console taintLog 2 in open-world fights and an instance; then flip the default.
--   /cab bounce on|off   (saved in CellDB, survives /reload)
--   /run Cell.AuraDisplay.BOUNCE_IN_COMBAT = true   (this session only)
AD.BOUNCE_IN_COMBAT = false
AD.stats.combatBounces = 0

local function BounceInCombat()
    return AD.BOUNCE_IN_COMBAT == true or (CellDB ~= nil and CellDB["auraBounceInCombat"] == true)
end
AD.BounceInCombat = BounceInCombat

local function CombatGateOpen(self)
    return not InCombatLockdown() or (BounceInCombat() and self.host ~= nil)
end

function Handle:ReassertEnable()
    -- A shell has nothing to enable yet: this is its "first time on screen" signal instead.
    -- Queued, not declared here -- this runs from the button's OnShow (see LAZY GROUPS).
    if self._groupsDeferred then
        AD._QueueGroups(self)
        return
    end
    if not CombatGateOpen(self) then return end
    local c = self.container
    if not c then return end
    if not self.frame:IsVisible() then return end
    if self._enabledWhileVisible then return end
    self._enabledWhileVisible = true
    Trace(self, "顯示後重新啟用＋彈跳")
    pcall(function() c:SetEnabled(true) end)
    -- partition kick -> force a fresh scan. Host first, for the same reason as GateRefresh:
    -- a Hide() on the container itself can be refused and the pcall would eat the refusal.
    local host = self.host
    if host then
        if InCombatLockdown() then AD.stats.combatBounces = AD.stats.combatBounces + 1 end
        pcall(function() host:Hide(); host:Show() end)
    else
        pcall(function() c:Hide(); c:Show() end)
    end
end

-- ============================================================
-- IDENTITY GATE, handle half  (see the big header above BuildRecords)
-- ============================================================

-- Force a re-parse of the whole container. UpdateAllAuras() from ADDON context only sets
-- the dirty flags -- it cannot arm the private-side processor -- so out of combat the
-- Hide/Show bounce is what actually crosses the partition (the intrinsic OnShow runs
-- secure-side and re-parses from in there). In combat: mark, and replay the real bounce
-- on regen.
function Handle:GateRefresh()
    local c = self.container
    if not c then return end
    -- a shell has never parsed, so there is nothing stale to re-parse; it parses when its
    -- groups are declared (and if it is on screen, that is now due)
    if self._groupsDeferred then
        AD._QueueGroups(self)
        return
    end
    if not CombatGateOpen(self) then
        Trace(self, "重讀：戰鬥中只能標記，脫戰補彈")
        self._pendingGateKick = true
        AD._defer(self, "gatekick")
        if type(c.UpdateAllAuras) == "function" then pcall(function() c:UpdateAllAuras() end) end
        return
    end
    -- ⚠ bounce the HOST, not the container. The container carries Forbidden Aspects, so
    -- Hide()/Show() ON IT can be refused for a tainted caller -- and the pcall swallows the
    -- refusal, so the re-parse silently never happens and the row keeps rendering whatever
    -- it last parsed (a buff that has long since fallen off, or the previous occupant's).
    -- The host is a plain frame we created, hiding it can never be refused, and it takes the
    -- container's visibility with it -- which is what fires the intrinsic OnShow that IS the
    -- re-parse. Same reasoning as the park path, which stopped touching the container for
    -- exactly this reason. The container bounce stays as a fallback for handles built before
    -- the host existed.
    local host = self.host
    Trace(self, "重讀：彈跳%s%s", host and "宿主框" or "容器（無宿主，可能被拒）",
        self.frame:IsVisible() and "" or "（框不可見，OnShow 不會觸發）")
    if host then
        if InCombatLockdown() then AD.stats.combatBounces = AD.stats.combatBounces + 1 end
        pcall(function() host:Hide(); host:Show() end)
    else
        pcall(function() c:Hide(); c:Show() end)
    end
end

-- assist false -> true is the moment the pool stops being fail-open, and the only moment a
-- bounce is needed. nil (the first probe after a build) is not an edge -- that parse was
-- born with whatever verdict it recorded.
function Handle:_NoteGateRecovery(can)
    local was = self._gateAssist
    self._gateAssist = can and true or false
    return was == false and self._gateAssist
end

-- Genuine doubt (no unit, pcall failure, secret value) always leaves the row visible --
-- that is uncertainty, not a confirmed fail-open, and blanking a row mid-combat is worse.
-- A CONFIRMED non-secret false is the fail-open signal; whether that hides the player's
-- OWN row too is GATE_FAIL_CLOSED (SHOW kept own visible -- a wrongly-hidden own row was
-- judged worse than unfiltered icons; HIDE blanks it like everyone else, per user pref).
function Handle:ApplyIdentityGate()
    local hide, recovered = false, false

    if self._gateVulnerable or self._gateSourceRelative or self._gateCFDependent then
        local unit = self.unit
        if type(unit) == "string" and UnitExists(unit) then
            local isOwn = unit == "player"
            if not isOwn then
                -- "raid5" can be you. Doubt counts as own, per the note above: that is
                -- the answer that leaves the row visible in SHOW mode.
                isOwn = SameUnit(unit, "player") ~= false
            end

            -- (1) OFFLINE. UnitCanAssist stays TRUE for a disconnected member -- faction did
            --     not change -- so the assist check below never fires, while the engine can no
            --     longer resolve the unit well enough to apply includeSpellIDs: the curated
            --     rows fill with every buff the player was carrying when they dropped. This is
            --     the fail-open people actually hit (someone disconnects mid-dungeon), and it
            --     is checked first because it is the cheapest definite answer of the three.
            --     ⚠ The event matters as much as the check: UNIT_CONNECTION is the only thing
            --     that fires at the moment of the drop. Without it the row stays wrong until
            --     some unrelated watched event happens to sweep.
            --     ⚠ Unlike (2)/(3) this one is NOT limited to the HELPFUL pools: offline drops
            --     candidateFilters wholesale, so every row that depends on them is affected --
            --     see RecordUsesCandidateFilters. No inner flag test: reaching here already
            --     means at least one of the three dependencies holds.
            do
                local okC, conn = pcall(UnitIsConnected, unit)
                if okC and not issecretvalue(conn) then
                    local was = self._gateConnected
                    self._gateConnected = conn and true or false
                    if was == false and self._gateConnected then recovered = true end
                    if not conn and (not isOwn or GATE_FAIL_CLOSED) then hide = true end
                end
            end

            -- (2) non-assistable (cross-faction, duel, cinematic): includeSpellIDs is
            --     skipped and every helpful aura passes. Signal: UnitCanAssist.
            --     ⚠ Scope is every cf-DEPENDENT row, not just the HELPFUL whitelists -- the
            --     same widening (1) needed. A unit the engine will not resolve loses the
            --     whole candidateFilters payload, so the debuff row's excludeSpellIDs
            --     blacklist and the "already claimed above" booleans go with it.
            if self._gateVulnerable or self._gateCFDependent then
                local ok, can = pcall(UnitCanAssist, "player", unit)
                if ok then
                    if issecretvalue(can) then can = true end
                    -- ⚠ OR, never plain assignment: the offline check above may already
                    -- have set it, and an assignment here would wipe that recovery edge
                    -- (reconnect while assist never moved = no bounce = row stays stale).
                    if self:_NoteGateRecovery(can) then recovered = true end
                    if not can and (not isOwn or GATE_FAIL_CLOSED) then hide = true end
                end
            end

            -- (2b) CROSS-FACTION IN THE OPEN WORLD -- a Horde player with an Alliance
            --      party member. (2) is meant to cover it (assist is documented to go false
            --      for a cross-faction member outside instanced content) but it only fires
            --      if UnitCanAssist actually says false, and a group member you are allowed
            --      to heal answers true. The faction mismatch itself is a definite,
            --      never-secret answer, so it stands as its own signal.
            --      ⚠ INSTANCED CONTENT IS EXEMPT. Cross-faction dungeon/raid groups are a
            --      supported feature; blanking every curated row for a whole cross-faction
            --      key would be a worse bug than the one being fixed. Open world only.
            --      Neutral (an undecided pandaren) is not a mismatch -- it is "no answer".
            if (self._gateVulnerable or self._gateCFDependent) and not isOwn then
                local same -- nil = no answer (instanced, neutral, secret, no faction yet)
                local okF, mine = pcall(UnitFactionGroup, "player")
                local okU, theirs = pcall(UnitFactionGroup, unit)
                if okF and okU and not IsInInstance()
                    and not issecretvalue(mine) and not issecretvalue(theirs)
                    and type(mine) == "string" and type(theirs) == "string"
                    and mine ~= "Neutral" and theirs ~= "Neutral" then
                    same = mine == theirs
                end
                local was = self._gateFaction
                self._gateFaction = same
                -- ⚠ the recovery edge is "stopped being a mismatch", which includes
                -- BECOMING UNANSWERABLE: zoning into a dungeon takes this whole branch
                -- away, and the container is still holding the open-world fail-open parse.
                -- Nothing else bounces it -- entering an instance is not an aura change.
                if was == false and same ~= false then recovered = true end
                if same == false then hide = true end
            end

            -- (3) not in your visible world -- a different shard/phase, or simply too far
            --     away (an LFG member idling in another city shard is the everyday case):
            --     the engine cannot attribute a caster, so "mine" passes everyone's auras.
            --     Signal: UnitIsVisible. Same fail-safe -- only a definite, non-secret
            --     false hides. Probed even when (1)/(2) already hid us, so the recovery
            --     edge is recorded: this pool goes stale-open exactly like the assist one,
            --     and coming back into view is not an aura change either.
            --     ⚠ Scope is every cf-DEPENDENT row too, the same widening (1) and (2)
            --     needed: a unit the engine will not resolve loses the whole
            --     candidateFilters payload. Field fingerprint (out-of-shard party member,
            --     connected and assistable): the SAME debuff drawn twice in the central row
            --     (boss/role and priority both degrade to bare HARMFUL), again in the
            --     debuff row (the "already claimed above" booleans are gone), and the buff
            --     whitelists fill with everything.
            if self._gateSourceRelative or self._gateVulnerable or self._gateCFDependent then
                local okV, vis = pcall(UnitIsVisible, unit)
                if okV and not issecretvalue(vis) then
                    local was = self._gateVisible
                    self._gateVisible = vis and true or false
                    if was == false and self._gateVisible then recovered = true end
                    if not vis and (not isOwn or GATE_FAIL_CLOSED) then hide = true end
                end
            end
        end
    end

    local newHidden = hide or nil
    if self._gateHidden ~= newHidden then
        self._gateHidden = newHidden
        self:_ApplyVisibility()
    end

    if recovered then
        Trace(self, "身分閘恢復（assist／visible 回來）→ 重讀")
        -- ⚠ Un-latch BEFORE the bounce. Show() on a frame whose parent chain is hidden
        -- never fires OnShow, and OnShow is the entire mechanism of the bounce -- bouncing
        -- while still hidden would silently do nothing, which is the bug we are fixing.
        if self._cineLatched then
            self._cineLatched = nil
            self:_ApplyVisibility()
        end
        self:GateRefresh()
    end
end

function Handle:Destroy()
    Trace(self, "銷毀")
    self._destroyed = true -- Build/Rebuild must not resurrect it
    self._pendingBuild = nil
    AD._pending[self] = nil
    if AD._instances then AD._instances[self] = nil end
    -- Same disposal as a rebuild: park it if it is still worth something, orphan it if not.
    -- An indicator that gets deleted and re-added (or a preview button) hands its container
    -- straight back to the next one asking for that key.
    ParkOrDiscard(self)
    self.frame:Hide()
end

-- ============================================================
-- FACTORY
-- config: { size, sizeH, border, spacing, num, orientation, showDuration, showStack,
--           stackFont, durationFont, borderColor, mode, and the category toggles
--           filterBossRole / filterPriority / filterCrowdControl / filterRaid /
--           filterDispellable / filterShort (+ shortSeconds), importantMaxDuration,
--           bossBadge, dispelBadge }
-- returns a handle, or nil when unsupported (caller keeps its fallback path).
-- ============================================================

-- The dispel palette is COPIED into each AuraButton when AddDispelTypeTexture binds it, so
-- a colour change cannot be pushed onto live buttons -- they have to be rebuilt. Debounced,
-- because a colour picker fires continuously while the user drags it and a rebuild touches
-- every container on every unit button.
local rebuildAllTimer
local function RebuildAllSoon(why)
    if rebuildAllTimer then return end
    rebuildAllTimer = true
    C_Timer.After(0.3, function()
        rebuildAllTimer = nil
        if InCombatLockdown() then return end -- Rebuild would just defer each one anyway
        for h in pairs(AD._instances or {}) do
            h:Rebuild(why)
        end
    end)
end

function AD.RefreshDispelPalette()
    RebuildAllSoon("palette")
end

-- fix from MiliUI: the duration formatter is bound the same way (SetDurationText, once per
-- AuraButton), so a time format change (Appearance > Aura Icon Options) rebuilds as well
function AD.RefreshDurationFormat()
    RebuildAllSoon("timeformat")
end

function AD.Create(parent, config)
    if not AD.IsSupported() then return nil end
    config = config or {}
    config.num = config.num or 3
    config.size = config.size or 22
    config.border = config.border or 1
    config.spacing = config.spacing or 2
    -- a definite false, so the first SetOptions carrying `tooltip = false` is not a change
    -- (nil ~= false would count as one and restyle -- or, with auras secret, rebuild)
    if config.tooltip == nil then config.tooltip = false end

    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(config.size, config.size)

    local handle = setmetatable({
        frame = frame,
        config = config,
        buttons = {},
        enabled = true,
        shown = true,
    }, Handle)

    AD._instances = AD._instances or {}
    AD._instances[handle] = true

    return handle
end

-- ============================================================
-- IDENTITY-GATE WATCHER
--
-- Re-probe every vulnerable handle whenever assistability can flip: faction changes
-- (cross-faction membership, duels -- and cinematics, which fire UNIT_FACTION), phasing,
-- roster and member-data settling, zoning, target/focus swaps -- and vehicle transitions,
-- which get their own handling further down. Event bursts coalesce onto
-- one 50ms timer and the per-handle probe is two API calls, so a raid-wide sweep is cheap.
--
-- PLAYER_ENTERING_WORLD parks two delayed sweeps as well: straight after a loading screen
-- UnitCanAssist can still answer with the pre-load value, and once it settles no watched
-- event necessarily fires again.
--
-- The cinematic pair latches vulnerable rows hidden for the duration, so the fail-open
-- parse a cinematic leaves behind is never SEEN -- the rows come back only once the
-- recovery bounce has re-parsed them (ApplyIdentityGate clears each latch as it bounces).
-- The 3s fallback then resolves whatever is still latched -- force-shown in SHOW mode
-- (never below the old behaviour), or re-probed in HIDE mode (stays hidden until assist
-- actually recovers). See GATE_FAIL_CLOSED.
-- ============================================================
do
    local watcher = CreateFrame("Frame")
    for _, e in ipairs({
        "UNIT_FACTION", "UNIT_PHASE", "UNIT_NAME_UPDATE",
        "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE", "GROUP_ROSTER_UPDATE",
        "UNIT_CONNECTION", -- the drop/reconnect edge; nothing else fires at that moment
        "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
        "CINEMATIC_START", "CINEMATIC_STOP", "PLAY_MOVIE", "STOP_MOVIE",
        "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "UNIT_PET",
        "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ENCOUNTER_START",
        -- the post-fight settle and the secret-window gate that arms it, see below
    }) do
        watcher:RegisterEvent(e)
    end

    local queued
    local function Sweep()
        queued = nil
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and (h._gateVulnerable or h._gateSourceRelative or h._gateCFDependent) then
                pcall(function() h:ApplyIdentityGate() end)
            end
        end
    end
    AD.GateSweep = Sweep

    local function SetLatch(h, on)
        on = on or nil
        if h._cineLatched == on then return end
        h._cineLatched = on
        pcall(function() h:_ApplyVisibility() end)
    end

    local function LatchAll()
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and h._gateVulnerable then SetLatch(h, true) end
        end
    end

    -- clear = every latch still standing; assistOnly = only the handles whose assist never
    -- dropped (they were never fail-open, so there is nothing to wait for)
    local function UnlatchAll(assistOnly)
        for h in pairs(AD._instances or {}) do
            if h._cineLatched and (not assistOnly or h._gateAssist ~= false) then
                SetLatch(h, nil)
            end
        end
    end

    -- ── VEHICLE TRANSITIONS ───────────────────────────────────
    -- Boarding or leaving a vehicle re-parses the pools while the unit is mid-transition,
    -- when the assist check cannot be answered -- the same fail-open a cinematic causes,
    -- announced by events nothing in the list above was listening to. It sticks HARDER
    -- than the cinematic one: the engine re-parses on an aura CHANGE, and a taxi or
    -- mount-style vehicle ride has no aura churn at all, so the unfiltered pool survives
    -- the entire ride. That is the "I got on the boat and the whitelist row filled up with
    -- everything" report -- /cab gate clears it, which is exactly what the settle pass
    -- below now does by itself.
    --
    -- Both halves are needed:
    --   1. probe + latch on the way IN, so the fail-open parse is never SEEN, and so the
    --      assist false -> true EDGE ends up on record. Without a probe DURING the
    --      transition there is no edge later, and ApplyIdentityGate never bounces.
    --   2. a FORCED bounce once it settles. If assist never actually dropped, (1) records
    --      nothing at all and only an unconditional re-parse can clear the stale pool.
    --      This half also covers the button whose unit was swapped to the vehicle token,
    --      which (1) cannot match against the event's unit.
    -- ⚠ Latch OUT OF COMBAT only: in combat GateRefresh can only mark dirty, so a latched
    -- row would stay blank until regen -- and in combat the aura churn re-parses it anyway.
    -- UNIT_PET is watched because THAT, not UNIT_ENTERED_VEHICLE, is when the vehicle
    -- actually lands; the enter event fires at the start of the transition, before data.
    local vehQueued
    local function VehicleSettle(final)
        if final then vehQueued = nil end
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and h.container
                and (h._gateVulnerable or h._gateSourceRelative or h._gateCFDependent) then
                -- un-latch BEFORE the bounce: Show() on a hidden parent chain never fires
                -- OnShow, and OnShow IS the re-parse (same trap as ApplyIdentityGate)
                if h._cineLatched then SetLatch(h, nil) end
                pcall(function() h:ApplyIdentityGate() end)
                h:GateRefresh()
            end
        end
    end

    local function VehicleTransition(event, unit)
        local okA, canA = pcall(UnitCanAssist, "player", unit)
        AD._gateVehicleLog = ("%s unit=%s assist=%s t=%.1f"):format(
            tostring(event), tostring(unit),
            okA and (issecretvalue(canA) and "secret" or tostring(canA)) or "err",
            GetTime())

        local latch = not InCombatLockdown()
        for h in pairs(AD._instances or {}) do
            -- SameUnit nil (unknown -- a boss/arena row against a group token) is falsy
            -- and skips: latching a row that has nothing to do with this transition would
            -- blank it for a second, and the forced settle bounce below covers it anyway.
            if not h._destroyed and h._gateVulnerable and SameUnit(h.unit, unit) then
                pcall(function() h:ApplyIdentityGate() end)
                if latch then SetLatch(h, true) end
            end
        end

        -- one pair of passes per burst (a raid boarding together is still one burst):
        -- 1s covers the normal case, 3s the slow landing.
        if not vehQueued then
            vehQueued = true
            C_Timer.After(1, function() VehicleSettle(false) end)
            C_Timer.After(3, function() VehicleSettle(true) end)
        end
    end

    -- ── POST-FIGHT SETTLE ─────────────────────────────────────
    -- Auras are secret for the WHOLE encounter, not just while in combat, and the engine
    -- only re-parses a container when an aura CHANGES. A debuff that drops inside that
    -- window can therefore leave the last parse standing -- and once the pull is over
    -- there is no further churn to correct it, so the row keeps an icon for an aura
    -- nobody carries any more. Exactly the vehicle failure ("a taxi ride has no aura
    -- churn at all, so the pool survives the entire ride"), announced by a different
    -- event. Field report 2026-08-28: one CC icon frozen on the central row after a
    -- fight, on own and teammates' buttons alike; /cab gate cleared it, and this pass is
    -- that command running by itself.
    --
    -- No gate verdict moved, so an edge-only Sweep() cannot fix it -- the bounce has to be
    -- UNCONDITIONAL. Two things keep the cost down, because unlike a vehicle ride this
    -- fires after every trash pull:
    --   * VISIBLE containers only -- a hidden one re-parses from the Show that reveals it
    --     (the intrinsic OnShow IS the re-parse; see GateRefresh);
    --   * spread over frames, and coalesced so back-to-back pulls share one pass.
    -- Kill switch: /run Cell.AuraDisplay.SETTLE_ENABLED = false
    AD.SETTLE_ENABLED = true

    -- CHANNEL EXPERIMENT (studied against EUI-RF and BuffReminders, 2026-08-29). Both
    -- of those resync a stale container with container:UpdateAllAuras() ALONE -- no
    -- Hide/Show -- and their comments call it field-proven (EUI: "the assist gate's
    -- proven channel"; BuffReminders resyncs after cinematics/vehicles with it and
    -- labels the staleness a Blizzard bug). Cell's identity-gate work concluded the
    -- opposite: addon-context UpdateAllAuras only sets dirty flags, and the host
    -- bounce is what actually re-parses (see GateRefresh). Only a live test can
    -- adjudicate. The bounce stays the default because it is the channel /cab gate
    -- verified against THIS bug; the engine-side re-filter (the dominant cost) is the
    -- same either way, so the cheap channel saves only the frame Hide/Show churn.
    --   /run Cell.AuraDisplay.SETTLE_CHEAP = true
    -- If a post-fight icon then sticks while 戰後補彈 keeps counting, the claim is
    -- settled the other way: flip it back and record the answer in the notes.
    AD.SETTLE_CHEAP = false
    local SETTLE_DELAY = 1          -- let the secret->readable flip settle before asking
    local SETTLE_THROTTLE = 3       -- minimum gap between passes (coalesced, never dropped)
    local SETTLE_PER_TICK = 10      -- containers bounced per frame

    local settleQueued, settleLast, settleTicker = nil, 0, nil

    -- ⚠ ARMED BY THE SECRET WINDOW, not by combat. A parse can only drift while auras are
    -- secret -- that is when candidateFilters degrade and when removals can go undelivered.
    -- Outside it the engine re-parses on every aura change like it always did, so a pass
    -- there would be pure waste, and killing a quest mob is BY FAR the most common way to
    -- leave combat. Probed at both ends because either can be the only true one: entering
    -- an instance mid-fight, or an encounter that ends before combat does.
    -- If a row ever sticks after a fight where auras were never secret, this gate is what
    -- suppressed the pass -- `跳過` in /cab stats counts exactly that, so widen it then.
    local sawSecret = false

    local function AurasSecret()
        local fn = C_Secrets and C_Secrets.ShouldAurasBeSecret
        if not fn then return false end
        local ok, v = pcall(fn)
        return ok and v == true
    end

    local function SettlePass()
        settleQueued = nil
        sawSecret = false
        if not AD.SETTLE_ENABLED then return end
        -- Re-pulled while we waited: GateRefresh could only mark dirty now, and the aura
        -- churn of the new fight re-parses anyway. The next regen brings us back.
        if InCombatLockdown() then return end
        settleLast = GetTime()

        -- ⚠ Snapshot first: the pass spans frames and _instances mutates underneath it.
        local list, n = {}, 0
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and h.container and h.frame:IsVisible()
                and (h._gateVulnerable or h._gateSourceRelative or h._gateCFDependent) then
                n = n + 1
                list[n] = h
            end
        end
        if n == 0 then return end
        AD.stats.settles = AD.stats.settles + 1

        if settleTicker then settleTicker:Cancel() end
        local i = 0
        settleTicker = C_Timer.NewTicker(0, function(t)
            for _ = 1, SETTLE_PER_TICK do
                i = i + 1
                if i > n then
                    t:Cancel()
                    if settleTicker == t then settleTicker = nil end
                    return
                end
                local h = list[i]
                -- destroyed or torn down since the snapshot
                if not h._destroyed and h.container then
                    -- un-latch BEFORE the bounce: Show() on a hidden parent chain never
                    -- fires OnShow, and OnShow IS the re-parse (same trap as everywhere else)
                    if h._cineLatched then SetLatch(h, nil) end
                    -- ApplyIdentityGate is edge-driven with same-state early-outs, so it
                    -- is near-free here; a genuine recovery edge escalates to a full
                    -- bounce on its own regardless of the channel chosen below.
                    pcall(function() h:ApplyIdentityGate() end)
                    Trace(h, "戰後補彈（%s）", AD.SETTLE_CHEAP and "只標髒" or "彈跳")
                    if AD.SETTLE_CHEAP then
                        local c = h.container
                        if c then pcall(function() c:UpdateAllAuras() end) end
                    else
                        h:GateRefresh()
                    end
                    AD.stats.settleBounced = AD.stats.settleBounced + 1
                end
            end
        end)
    end

    watcher:SetScript("OnEvent", function(_, event, unit)
        if event == "CINEMATIC_START" or event == "PLAY_MOVIE" then
            LatchAll()
            return
        end

        if event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE"
            or event == "UNIT_PET" then
            -- UNIT_PET fires for every pet summon in the group; only a landing matters
            if event == "UNIT_PET" then
                local okV, inv = pcall(UnitInVehicle, unit)
                if not okV or issecretvalue(inv) or inv ~= true then return end
            end
            VehicleTransition(event, unit)
            return
        end

        if event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START" then
            if AurasSecret() then sawSecret = true end
            return
        end

        if event == "PLAYER_REGEN_ENABLED" then
            if AurasSecret() then sawSecret = true end
            if not sawSecret then
                AD.stats.settleSkipped = AD.stats.settleSkipped + 1
                return
            end
            -- Coalesce rather than drop: two pulls ending inside the throttle window still
            -- get a pass, just one shared one. Dropping the second would leave a row that
            -- only went stale in THAT fight frozen until something else bounces it.
            if not settleQueued then
                settleQueued = true
                local wait, since = SETTLE_DELAY, GetTime() - settleLast
                if since < SETTLE_THROTTLE then wait = math.max(wait, SETTLE_THROTTLE - since) end
                C_Timer.After(wait, SettlePass)
            end
            return
        end

        if not queued then
            queued = true
            C_Timer.After(0.05, Sweep)
        end

        if event == "CINEMATIC_STOP" or event == "STOP_MOVIE" then
            Sweep()             -- assist may already be back; bounce now, not in 50ms
            UnlatchAll(true)
            -- SHOW mode force-shows whatever is still latched after 3s (never below old
            -- behaviour). HIDE mode instead re-probes: recovered rows un-latch via their
            -- bounce, rows whose assist is still down stay hidden (fail-closed).
            if GATE_FAIL_CLOSED then
                C_Timer.After(3, Sweep)
            else
                C_Timer.After(3, function() UnlatchAll(false) end)
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(2, Sweep)
            C_Timer.After(6, Sweep)
        end
    end)
end

-- ============================================================
-- FILTER BISECT TOOL  ->  /cab test  (or Cell.AuraDisplay.Test("HARMFUL") by hand)
--
-- Whether an aura MATCHES a group is secret -- only eyes can judge -- so this
-- swaps every CENTRAL (important-mode) container onto ONE test record live,
-- letting the user bisect which filter/candidateFilter combination actually
-- matches in the current build. Out of combat only (rebuild defers otherwise).
--   Test("HARMFUL")                          -> every debuff should show (rendering check)
--   Test("HARMFUL|RAID_PLAYER_DISPELLABLE")  -> dispellable-by-me only
--   Test("HARMFUL", {isBossOrRoleAura=false}) -> tests boolean-false cf mechanics
--   Test(nil)                                -> restore the normal 5 records
-- ============================================================

function AD.Test(filter, cf, minimal)
    if filter and AuraUtil and AuraUtil.IsValidFilterString and not AuraUtil.IsValidFilterString(filter) then
        AD.Say("invalid filter string:", filter)
        return
    end
    local n = 0
    for h in pairs(AD._instances or {}) do
        if not h.config.mode then -- central/important containers only
            h._testMinimal = (filter and minimal) or nil
            if filter then
                h.records = { { key = "test", filter = filter, candidateFilters = cf } }
            else
                h.records = nil -- restore: BuildRecords runs again on rebuild
            end
            h:Rebuild("test")
            n = n + 1
        end
    end
    local cfDesc = ""
    if cf then
        local keys = {}
        for k, v in pairs(cf) do
            -- set-valued candidateFilters (includeDispelTypes, include/excludeSpellIDs) would
            -- otherwise print as "table: 0x..." and tell the tester nothing
            if type(v) == "table" then
                local inner = {}
                for ik in pairs(v) do inner[#inner + 1] = tostring(ik) end
                table.sort(inner)
                v = "{" .. table.concat(inner, ",") .. "}"
            end
            keys[#keys + 1] = k .. "=" .. tostring(v)
        end
        cfDesc = " cf{" .. table.concat(keys, ",") .. "}"
    end
    AD.Say("central containers -> " .. (filter and (filter .. cfDesc) or "(restored to normal records)") .. " (" .. n .. " rebuilt; OOC only)")
end

-- The player's own dispel schools, i.e. the candidateFilter spelling of what the
-- RAID_PLAYER_DISPELLABLE token says. Computed at press time because it follows the spec.
-- nil when nothing is dispellable on this spec
local MyDispelTypes = ACC.GetMyDispelTypes

-- One-button stepper: /cab test
-- Each press advances to the next bisect case and prints what to look for.
--
-- ⚠ Steps 3 and 6 are a PAIR, and they only answer their question IN COMBAT. NeeRgY's fork
-- claims RAID_PLAYER_DISPELLABLE stops matching once you are in combat and moved every
-- "dispellable by me" row onto includeDispelTypes because of it; we still ship the token in
-- three places (debuff mode, dispel mode, the important row's dispel record). AD.Test cannot
-- switch filters in combat (Rebuild is OOC-only), so the probe is: set step 3, pull, watch --
-- then set step 6, pull again. Same debuffs, one filter each. Whichever survives combat wins.
local TEST_STEPS = {
    { f = "HARMFUL", minimal = true,                desc = "第1步 最小渲染(只綁icon):任何減益都該亮" },
    { f = "HARMFUL",                                desc = "第2步 完整樣式:第1亮這步不亮=樣式綁定壞" },
    { f = "HARMFUL|RAID_PLAYER_DISPELLABLE",        desc = "第3步 可驅散token:可驅散減益該亮。設好後開打,看戰鬥中會不會整排消失(跟第6步對照)" },
    { f = "HARMFUL", cf = { isBossOrRoleAura = false },
                                                    desc = "第4步 布林false旗標:跟第2步同,不亮=布林false壞" },
    { f = "HARMFUL|RAID_PLAYER_DISPELLABLE|!RAID",  desc = "第5步 !RAID抵銷:第3步亮這步不亮=RAID抵銷確認" },
    { f = "HARMFUL", cfFn = MyDispelTypes, cfKey = "includeDispelTypes",
                                                    desc = "第6步 驅散學派cf(第3步的對照組):同樣開打,第3步戰鬥中掉、這步還在=token在戰鬥中失效" },
    { f = nil,                                      desc = "已恢復正常5組filter(再按一次回到第1步)" },
}
local testStep = 0
local function StepTest()
    testStep = testStep % #TEST_STEPS + 1
    local s = TEST_STEPS[testStep]
    local cf = s.cf
    if s.cfFn then
        local v = s.cfFn()
        -- ⚠ never fall through to a bare HARMFUL: that shows EVERY debuff and reads as
        -- "the candidateFilter works", which is the exact opposite of what happened.
        if not v then
            AD.Say("[測試] 這個專精沒有可驅散學派,第" .. testStep .. "步跳過(不改動容器)")
            return
        end
        cf = { [s.cfKey] = v }
    end
    AD.Test(s.f, cf, s.minimal)
    AD.Say("[測試 " .. testStep .. "/" .. #TEST_STEPS .. "] " .. s.desc)
    -- auto-surface any styling/bind errors captured during the rebuild
    if C_Timer and C_Timer.After then
        C_Timer.After(1.5, function()
            for h in pairs(AD._instances or {}) do
                if not h.config.mode and h._errors and #h._errors > 0 then
                    for _, e in ipairs(h._errors) do AD.Say("[錯誤] " .. e) end
                    return -- one instance's errors are representative
                end
            end
        end)
    end
end

-- ============================================================
-- DIAGNOSTICS  ->  /cab
-- ============================================================

-- 玩家自己下的 /cab 指令：只進除錯主控台的光環分類（視窗會自己打開），不印聊天框
local function p(...)
    AD.Say(...)
end

function AD.Debug()
    p("Cell.isMidnight =", tostring(Cell.isMidnight))
    p("IsSupported() =", tostring(AD.IsSupported()))

    -- raw probe detail
    local toc = select(4, GetBuildInfo())
    p("TOC build =", tostring(toc))
    p("AuraUtil.IsValidFilterString =", tostring(AuraUtil and AuraUtil.IsValidFilterString ~= nil))
    local okF, frame = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    p("CreateFrame(AuraContainer, CustomAuraContainerTemplate) ok =", tostring(okF),
        "AddAuraGroup fn =", tostring(okF and frame and type(frame.AddAuraGroup) == "function"))

    -- filter string validity for each category record
    if AuraUtil and AuraUtil.IsValidFilterString then
        for _, rec in ipairs(BuildRecords({})) do
            -- ⚠ escape the pipes: the chat frame eats "|R" as a colour reset, so
            -- "HARMFUL|RAID" prints as "HARMFULAID" and reads like a broken filter
            p("filter valid?", rec.key, (rec.filter:gsub("|", "||")), "->",
                tostring(AuraUtil.IsValidFilterString(rec.filter)))
        end
        -- the buff row's optional refinements, which is what castBy = "me" / "others" ask for
        p("filter valid?", "HELPFUL||PLAYER", "->", tostring(AuraUtil.IsValidFilterString("HELPFUL|PLAYER")))
        p("filter valid?", "HELPFUL||!PLAYER", "->", tostring(AuraUtil.IsValidFilterString("HELPFUL|!PLAYER")))
    end

    -- anything the client refused. A display whose records all got refused renders nothing
    -- at all, so this is the first place to look when one row is blank and the rest are fine.
    local anyRejected = false
    for f, n in pairs(AD.rejectedFilters) do
        anyRejected = true
        p(("|cffff5555REJECTED FILTER|r %s (x%d) -- any display relying on it fell back or went empty")
            :format((f:gsub("|", "||")), n))
    end
    if not anyRejected then p("rejected filters: none") end

    -- live instances (the actual per-button containers) -- prioritise VISIBLE ones,
    -- those are the units actually on screen with debuffs.
    local total, built, visible, shown = 0, 0, 0, 0
    local samples = 0
    for h in pairs(AD._instances or {}) do
        total = total + 1
        if h.container then built = built + 1 end
        local vis = h.frame:IsVisible()
        if vis then visible = visible + 1 end
        if h.container and h.container:IsVisible() then shown = shown + 1 end
        -- ⚠ EVERY visible container-backed instance gets a line. The old cap of 5 was a
        -- silent coverage hole: whichever display is actually broken has no reason to be in
        -- the first five, and a capture that omits it looks like a clean bill of health.
        -- A visible unit button carries under a dozen of these, so printing them all is free.
        if vis and h.container then
            samples = samples + 1
            -- NOTE: AuraButton IsShown/geometry are SECRET (branching on them errors), so we
            -- CANNOT read whether a button is rendering -- only the user's eyes can confirm that.
            p(("VISIBLE unit=%s mode=%s enabled=%s groupsAdded=%s initCount=%s ewv=%s buttons=%d%s")
                :format(tostring(h.unit), tostring(h._modeDbg), tostring(h.enabled), tostring(h._groupsAdded),
                    tostring(h._initCount), tostring(h._enabledWhileVisible), #h.buttons,
                    h._groupsDeferred and " SHELL(groups pending)" or ""))
            -- our own anchor frame: rect is readable (not secret). A 0x0/nil rect means
            -- children can't resolve -> container renders nothing despite being visible.
            local fw, fh = h.frame:GetSize()
            local fx, fy = h.frame:GetCenter()
            p(("   anchorFrame size=%.1fx%.1f center=%s,%s")
                :format(tonumber(fw) or -1, tonumber(fh) or -1,
                    fx and string.format("%.0f", fx) or "nil", fy and string.format("%.0f", fy) or "nil"))
            if h._recordInfo then
                for _, ri in ipairs(h._recordInfo) do p("   filter:", (ri:gsub("|", "||"))) end
            end
            if h._errors and #h._errors > 0 then
                for _, e in ipairs(h._errors) do p("   ERR:", e) end
            end
        end
    end
    p(("totals: instances=%d built=%d frameVisible=%d containerVisible=%d"):format(total, built, visible, shown))
    if samples == 0 then p("!! no VISIBLE container-backed instance found -- stand in a group with debuffs and retry") end
end

-- ============================================================
-- GHOST CHECK  ->  /cab ghosts
--
-- Answers "is this icon rendered twice?". Every live handle should still be owned by an
-- indicator registered on its button. One that isn't is an orphan: its frame is parented
-- to the button and its container is still bound to the unit, so it keeps drawing an icon
-- at whatever position it last had -- on top of whatever legitimately replaced it.
-- AuraButton IsShown/geometry are SECRET, so this is the only readable way to detect it.
-- ============================================================

-- The handle's frame is parented to the INDICATOR frame (raidDebuffs/dispels) or to the
-- HEALTH BAR (overlay mode) -- never directly to the unit button, which is where
-- _containerIndicators lives. Walk up to find it.
local function FindOwnerButton(frame)
    local f = frame
    for _ = 1, 8 do
        if not f then return nil end
        if rawget(f, "_containerIndicators") ~= nil or f._containerIndicators then return f end
        f = f:GetParent()
    end
    return nil
end

function AD.Ghosts()
    local total, orphans, disposeFails, unowned = 0, 0, 0, 0
    for h in pairs(AD._instances or {}) do
        total = total + 1
        local mode = tostring(h.config and h.config.mode or "important")

        if h._disposeFailed then
            disposeFails = disposeFails + 1
            p(("DISPOSE-FAILED x%d unit=%s mode=%s -- host survived Hide()/SetParent(nil)")
                :format(h._disposeFailed, tostring(h.unit), mode))
        end
        if h._pendingBuild then
            p(("PENDING-BUILD unit=%s mode=%s why=%s -- queued until combat ends")
                :format(tostring(h.unit), mode, tostring(h._deferWhy)))
        end

        local btn = FindOwnerButton(h.frame)
        if not btn then
            -- can't attribute it: report only if it is actually rendering something
            if h.container and h.frame:IsShown() then
                unowned = unowned + 1
                p(("UNATTRIBUTED unit=%s mode=%s parent=%s -- no owning button found")
                    :format(tostring(h.unit), mode, tostring(h.frame:GetParent() and h.frame:GetParent():GetName() or "?")))
            end
        else
            local owned = false
            for _, ind in ipairs(btn._containerIndicators or {}) do
                -- dispels registers TWO handles: the icon container and the highlight one
                if ind.container == h or ind.highlightContainer == h then owned = true break end
            end
            -- a torn-down handle keeps no container; only a LIVE one can draw a ghost
            if not owned and h.container then
                orphans = orphans + 1
                p(("ORPHAN unit=%s mode=%s shown=%s button=%s")
                    :format(tostring(h.unit), mode, tostring(h.frame:IsShown()), tostring(btn:GetName() or "?")))
            end
        end
    end
    p(("ghost check: %d live orphans, %d unattributed, %d dispose-failed, %d handles total")
        :format(orphans, unowned, disposeFails, total))
end

-- ============================================================
-- INSPECT  ->  /cab inspect [unit]   (no unit = target, or player when nothing is targeted)
--
-- Dumps every container on one unit's button: what filter/candidateFilters it actually
-- built with, how many spell IDs its include map holds, and its duration-text state.
-- A buff container with no include map (or one that fell back to a bare HELPFUL record)
-- shows EVERY buff -- that is the difference between "filtered" and "everything".
-- ============================================================

-- One person can be bound on several buttons at once: "raid5" on the raid frame, "target" on the
-- party-target button (slot 1 of the party header is the player, so its target token is plain
-- "target") and on spotlight. The party-target button keeps its binding while hidden in a raid,
-- so an exact token match proves nothing: /cab inspect target used to land there and print a
-- dozen built=false handles instead of the button on screen. Rank: on screen beats hidden, a
-- group token beats an alias, and the token as typed only breaks ties.
local function ResolveInspectUnit(unitToken)
    local onScreen = {}
    for h in pairs(AD._instances or {}) do
        if type(h.unit) == "string" and not h._destroyed then
            local btn = FindOwnerButton(h.frame)
            onScreen[h.unit] = onScreen[h.unit] or (btn ~= nil and btn:IsVisible() == true)
        end
    end
    local best, bestScore = unitToken, -1
    for u, visible in pairs(onScreen) do
        if SameUnit(u, unitToken) then
            local isGroupToken = u == "player" or strfind(u, "^raid%d+$") or strfind(u, "^party%d+$")
            local score = (visible and 4 or 0) + (isGroupToken and 2 or 0) + (u == unitToken and 1 or 0)
            if score > bestScore then best, bestScore = u, score end
        end
    end
    return best
end

-- crowdControls is still drawn by the manual aura scan, not by a container, so the handle loop
-- in AD.Inspect cannot see it -- and it is the indicator that can outlive its aura (see
-- _auraScanMissed in UnitButton_UpdateAuras). Named from the button's own cache: that entry is
-- exactly what keeps a stale icon alive, and the unit itself no longer has the aura to ask about.
local function PrintManualIcons(unitToken, truthIcons)
    local seen = {}
    for h in pairs(AD._instances or {}) do
        local btn = h.unit == unitToken and not h._destroyed and FindOwnerButton(h.frame)
        if btn and not seen[btn] then
            seen[btn] = true
            local cc = btn.indicators and btn.indicators.crowdControls
            local descs = {}
            for i = 1, cc and #cc or 0 do
                if cc[i]:IsShown() and cc[i].icon then
                    local id = cc[i].icon:GetTexture()
                    local desc = issecretvalue(id) and "(秘密)" or tostring(id)
                    for _, a in pairs(btn._debuffs_cache or {}) do
                        if not issecretvalue(id) and not issecretvalue(a.icon) and a.icon == id
                            and not issecretvalue(a.name) and not issecretvalue(a.spellId) then
                            desc = ("%s(%s) icon=%s"):format(tostring(a.name), tostring(a.spellId), tostring(id))
                            break
                        end
                    end
                    if not issecretvalue(id) and not truthIcons[id] then
                        desc = desc .. "＝單位身上沒有這個圖示（殘影）"
                    end
                    descs[#descs + 1] = desc
                end
            end
            p(("手動路｜%s 群體控制亮著 %d 顆%s｜漏掉光環變動待補掃=%s"):format(tostring(btn:GetName()), #descs,
                #descs > 0 and ("：" .. table.concat(descs, "、")) or "", tostring(btn._auraScanMissed or false)))
        end
    end
end

-- What is ACTUALLY on the unit, straight from C_UnitAuras -- the ground truth to hold the
-- icons against. Only readable out of combat (in combat the fields come back secret and
-- print as "(秘密)"). The filter string is evaluated, candidateFilters are not: there is no
-- API for those, so this is an UPPER bound of what a row may show.
local function ScanAuras(unit, filter)
    local out = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return out, "API 不存在" end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok then return out, "讀取被拒（" .. tostring(a) .. "）" end
        if a == nil then break end
        local function v(x) if issecretvalue(x) then return nil end return x end
        local remain
        local exp, dur = v(a.expirationTime), v(a.duration)
        if exp and dur then remain = (exp > 0 and dur > 0) and math.max(0, exp - GetTime()) or -1 end
        out[#out + 1] = {
            name = v(a.name), spellId = v(a.spellId), dispel = v(a.dispelName),
            icon = v(a.icon), remain = remain, secret = v(a.name) == nil,
        }
    end
    return out
end

local function AuraLine(a)
    if a.secret then return "(秘密，戰鬥中讀不到)" end
    local r = a.remain == nil and "?" or (a.remain < 0 and "永久" or ("%.0f秒"):format(a.remain))
    return ("%s(%s) 驅散=%s 剩=%s icon=%s"):format(tostring(a.name), tostring(a.spellId),
        tostring(a.dispel or "無"), r, tostring(a.icon))
end

function AD.Inspect(unitToken)
    unitToken = unitToken or "player"
    local asked = unitToken
    unitToken = ResolveInspectUnit(unitToken)
    local okName, uname = pcall(UnitName, unitToken)
    if not okName or issecretvalue(uname) then uname = nil end
    p(("=== inspect %s%s（%s）%s ==="):format(asked, asked ~= unitToken and (" → " .. unitToken) or "",
        tostring(uname or "?"), InCombatLockdown() and " ⚠ 戰鬥中，光環內容大多讀不到，脫戰再打一次" or ""))

    -- ground truth first: everything on the unit, buffs and debuffs
    local truthIcons = {}
    for _, f in ipairs({ "HARMFUL", "HELPFUL" }) do
        local list, err = ScanAuras(unitToken, f)
        p(("  實際%s %d 個%s"):format(f == "HARMFUL" and "減益" or "增益", #list, err and ("｜" .. err) or ""))
        for _, a in ipairs(list) do
            p("    · " .. AuraLine(a))
            if a.icon then truthIcons[a.icon] = a end
        end
    end
    -- assist=false here is the whole answer to "why did my whitelist row fill up after I
    -- got on that boat"; assist=true means the fail-open came from somewhere else
    if AD._gateVehicleLog then p("最近一次載具轉場：" .. AD._gateVehicleLog) end
    PrintManualIcons(unitToken, truthIcons)
    local n = 0
    for h in pairs(AD._instances or {}) do
        if h.unit == unitToken then
            n = n + 1
            local cfg = h.config or {}
            local ids = cfg.spellIDs
            local idCount = 0
            if type(ids) == "table" then for _ in pairs(ids) do idCount = idCount + 1 end end

            p(("--- handle #%d mode=%s%s shown=%s built=%s buttons=%d")
                :format(n, tostring(cfg.mode or "important"),
                    cfg.customStyle and ("/" .. cfg.customStyle .. (IsSlotMode(cfg) and " slot" or "")) or "",
                    tostring(h.frame:IsShown()),
                    tostring(h.container ~= nil) .. (h._groupsDeferred and "（空殼，群組等首次顯示）" or ""),
                    #h.buttons))
            p(("    parent=%s size=%s num=%s castBy=%s")
                :format(tostring(h.frame:GetParent() and h.frame:GetParent():GetName() or "?"),
                    tostring(cfg.size), tostring(cfg.num), tostring(cfg.castBy)))
            p(("    spellIDs=%d  showDuration=%s  durFmt=%s")
                :format(idCount, tostring(cfg.showDuration),
                    tostring(ACC.GetDurationFormatter(cfg.showDuration) and true or false)))
            -- escape the pipes: the chat frame eats "|R" (colour reset) and prints
            -- "HARMFUL|RAID" as "HARMFULAID", which reads like a broken filter string
            for _, ri in ipairs(h._recordInfo or {}) do p("    record:", (ri:gsub("|", "||"))) end
            if h._recordInfo and #h._recordInfo == 0 then p("    record: (none -- container shows nothing)") end

            -- 卡住判定：畫面上亮著幾顆 vs 這些 filter 字串在單位身上實際對得到幾顆。
            -- candidateFilters 只會再刪，不會加，所以「亮的 > 對得到的」就一定有殘影。
            local c = h.container
            local function q(fn, ...)
                if not c or type(c[fn]) ~= "function" then return "?" end
                local ok, a = pcall(c[fn], c, ...)
                if not ok then return "拒" end
                return TraceArg(a)
            end
            p(("    容器：unit=%s visible=%s enabled=%s｜框 visible=%s｜重讀閂=%s 待補彈=%s 待建=%s")
                :format(q("GetUnit"), q("IsVisible"), q("IsEnabled"), tostring(h.frame:IsVisible()),
                    tostring(h._enabledWhileVisible), tostring(h._pendingGateKick or false),
                    tostring(h._pendingBuild or false)))
            if c and q("GetUnit") ~= "?" and q("GetUnit") ~= "拒" and q("GetUnit") ~= "(秘密)"
                and q("GetUnit") ~= tostring(h.unit) then
                p(("    ⚠ 容器綁的單位（%s）跟 Cell 以為的（%s）不同 —— 畫的是別人的光環")
                    :format(q("GetUnit"), tostring(h.unit)))
            end
            local lit, unknown, litIcons = 0, 0, {}
            for _, b in ipairs(h.buttons or {}) do
                -- IsVisible, not IsShown: a hidden row keeps its buttons "shown"
                local okS, shown = pcall(b.IsVisible, b)
                if not okS or issecretvalue(shown) then
                    unknown = unknown + 1
                elseif shown then
                    lit = lit + 1
                    local tex = b.dfIcon
                    if tex then
                        local okT, id = pcall(tex.GetTexture, tex)
                        litIcons[#litIcons + 1] = (okT and not issecretvalue(id)) and id or "(秘密)"
                    end
                end
            end
            local expect, expectSecret, expectErr = 0, false, false
            for _, rf in ipairs(h._recordFilters or {}) do
                local list, err = ScanAuras(unitToken, rf.filter)
                local names = {}
                for _, a in ipairs(list) do
                    if a.secret then expectSecret = true end
                    names[#names + 1] = a.secret and "?" or tostring(a.name)
                end
                expect = expect + #list
                if err then expectErr = true end
                p(("    對得到 %s：%d 顆%s%s%s"):format(rf.key, #list, rf.cf and "（未計 cf，實際可能更少）" or "",
                    #names > 0 and (" " .. table.concat(names, "、")) or "", err and ("｜" .. err) or ""))
            end
            local iconDesc = {}
            for _, id in ipairs(litIcons) do
                local a = truthIcons[id]
                iconDesc[#iconDesc + 1] = a and (tostring(a.name) .. "(" .. tostring(a.spellId) .. ")")
                    or (tostring(id) .. (id ~= "(秘密)" and "＝單位身上沒有這個圖示" or ""))
            end
            p(("    亮著 %d 顆%s%s"):format(lit, unknown > 0 and ("（另 %d 顆讀不到）"):format(unknown) or "",
                #iconDesc > 0 and ("：" .. table.concat(iconDesc, "、")) or ""))
            local stuck = not expectSecret and not expectErr and not InCombatLockdown() and lit > expect
            if stuck then
                p(("    ⚠⚠ 卡住：亮著 %d 顆，但 filter 對得到的只有 %d 顆 —— 多出來的是殘影。先別 reload，把整段貼出來；/cell aura gate 可以手動解")
                    :format(lit, expect))
            end
            -- 時間線只印有東西亮著的列，不然一個按鈕十幾個容器會把聊天框洗掉
            if h._trace and (lit > 0 or unknown > 0 or stuck) then
                p("    時間線（舊→新）：")
                local head = h._traceHead or 0
                for i = 1, TRACE_MAX do
                    local line = h._trace[(head + i - 1) % TRACE_MAX + 1]
                    if line then p("      " .. line) end
                end
            end
            -- the fail-open state: "assist=false" IS the "why is my whitelist showing
            -- every buff" answer, and it is invisible from anywhere else
            if h._gateVulnerable or h._gateSourceRelative or h._gateCFDependent then
                p(("    身分閘：白名單依賴=%s 來源依賴=%s cf依賴=%s assist=%s visible=%s connected=%s 同陣營=%s 隱藏=%s 失效方向=%s")
                    :format(tostring(h._gateVulnerable or false), tostring(h._gateSourceRelative or false),
                        tostring(h._gateCFDependent or false),
                        tostring(h._gateAssist), tostring(h._gateVisible), tostring(h._gateConnected),
                        tostring(h._gateFaction),
                        tostring(h._gateHidden or false),
                        GATE_FAIL_CLOSED and "隱藏(fail-closed)" or "顯示(fail-open)"))
            end
            -- flow-layout ground truth: what orientation asked for, what the container
            -- ACTUALLY resolved to, and whether each setter took (see ACC.ApplyFlowLayout).
            -- If Get* disagrees with the orientation, the setters are not applying; if they
            -- agree yet growth still looks wrong, it is the container pin / SetSize instead.
            if h.container and h.container.GetFlowLayoutAnchorPoint and not IsSlotMode(cfg) then
                local c = h.container
                local function g(fn) local ok, a, b = pcall(fn, c); if not ok then return "?" end
                    return b ~= nil and (tostring(a) .. "," .. tostring(b)) or tostring(a) end
                local d = c._acFlowDbg or {}
                p(("    flow：orient=%s → anchor=%s axis=%s growth=%s maxline=%s")
                    :format(tostring(d.orientation),
                        g(c.GetFlowLayoutAnchorPoint), g(c.GetFlowLayoutAxis),
                        g(c.GetFlowLayoutGrowthDirection), g(c.GetFlowLayoutMaximumLineSize)))
                p(("        set{axis=%s growth=%s anchor=%s maxline=%s} AnchorUtil.FlowDirection=%s")
                    :format(tostring(d.axis), tostring(d.growth), tostring(d.anchor), tostring(d.maxline),
                        tostring(AnchorUtil and AnchorUtil.FlowDirection ~= nil)))
            end
            for _, e in ipairs(h._errors or {}) do p("    ERR:", e) end
        end
    end
    if n == 0 then p("no container handles bound to unit " .. tostring(unitToken)) end
end

-- ============================================================
-- OVERDRAW REPORT  ->  /cab overdraw [unit]
--
-- Answers "what is drawing twice, and what is wasted". AuraButton visibility is secret,
-- but a container's own RECT is not -- two containers sharing a rect ARE overlapping,
-- and that is what a doubled icon looks like. Also totals the buttons Blizzard allocated
-- (it batches 10 at a time, per GROUP) so the real cost is visible.
-- ============================================================

local function RectKey(f)
    local l, b = f:GetLeft(), f:GetBottom()
    local w, h = f:GetWidth(), f:GetHeight()
    if not (l and b and w and h) then return nil end
    return ("%d,%d %dx%d"):format(l + 0.5, b + 0.5, w + 0.5, h + 0.5)
end

function AD.Overdraw(unitToken)
    unitToken = unitToken or "player"
    local byRect, rows = {}, {}
    local buttons, empties, live = 0, 0, 0

    for h in pairs(AD._instances or {}) do
        if h.unit == unitToken then
            local cfg = h.config or {}
            local mode = tostring(cfg.mode or "important")
            local recs = h._recordInfo and #h._recordInfo or 0
            buttons = buttons + #h.buttons
            if h.container then live = live + 1 end
            if h.container and recs == 0 then empties = empties + 1 end

            local key = h.frame and RectKey(h.frame) or nil
            if key then
                byRect[key] = byRect[key] or {}
                tinsert(byRect[key], mode)
            end
            tinsert(rows, ("  %-10s rect=%-18s groups=%d buttons=%d init=%s num=%s")
                :format(mode, tostring(key), recs, #h.buttons, tostring(h._initCount), tostring(cfg.num)))
        end
    end

    p("=== containers on " .. tostring(unitToken) .. " ===")
    for _, r in ipairs(rows) do p(r) end

    local collisions = 0
    for key, modes in pairs(byRect) do
        if #modes > 1 then
            collisions = collisions + 1
            p(("|cffff5555OVERLAP|r rect=%s <- %s"):format(key, table.concat(modes, " + ")))
        end
    end

    p(("totals: %d live containers, %d with NO groups (pure waste), %d AuraButtons allocated, %d overlapping rects")
        :format(live, empties, buttons, collisions))

    -- global waste tally: recordless containers exist on every button in every header
    local gLive, gEmpty, gButtons = 0, 0, 0
    for h in pairs(AD._instances or {}) do
        if h.container then
            gLive = gLive + 1
            gButtons = gButtons + #h.buttons
            if not h._recordInfo or #h._recordInfo == 0 then gEmpty = gEmpty + 1 end
        end
    end
    p(("ACCOUNT-WIDE: %d live containers, %d recordless, %d AuraButtons"):format(gLive, gEmpty, gButtons))
end

-- ============================================================
-- /cab -- one entry point for all of the above
-- (inherited from the old bridge; the sub-commands that only made sense for its
-- scrape-and-poll model -- test / reset / where -- are gone with it.)
-- ============================================================

-- Manual full resync -- the container half of the main menu's right-click "refresh
-- unit buttons". B.UpdateAll only re-drives the MANUALLY-driven widgets (and its aura
-- scan bails outright while auras are secret); a container's parse lives engine-side,
-- and only the host bounce reaches it. Every live container, not just the gate-relevant
-- set: this is a user-initiated escape hatch, so completeness beats cost.
function AD.BounceAll()
    if AD.GateSweep then AD.GateSweep() end
    local n = 0
    for h in pairs(AD._instances or {}) do
        if not h._destroyed and h.container then
            n = n + 1
            h:GateRefresh()
        end
    end
    return n
end

-- ============================================================
-- PROBES  ->  /cab probe [anim | build | reloadbuild on|off]
--
-- EUI Raid Frames ships two things our rules say cannot work. These answer yes/no in game
-- instead of by argument. All of it is inert until a /cab probe command turns it on.
--
--   A  "An AnimationGroup created in initializeFrame and Play()ed right there keeps
--      animating in C, in combat and while auras are secret." Contradicts rule 3 of the
--      EFFECT SLOTS note. /cab probe anim rebuilds the central containers as HARMFUL and
--      puts three markers on every new button:
--        A1  top-left, white   Translation, REPEAT, Play() inside the window (EUI's way)
--        A2  top-right, yellow Alpha 1 -> 0.1, BOUNCE, Play() inside the window
--        A3  bottom-left, red  same as A1, but Play() one frame LATER (C_Timer.After 0).
--            Control: expected to be refused or to sit still.
--      plus a plain UIParent frame at the top of the screen with A1's animation, which
--      must always move -- if it stops, the test itself is broken, not the rule.
--      The markers live on a child frame of the button in DIALOG strata, created in the
--      same window: a texture on the button itself would be covered by dfIconFrame (child
--      frames always draw over parent textures), and a strata needs no frame-level read
--      and cannot sink when the container re-levels its buttons.
--      Parking is off while A runs, both ways: a reused host would skip initializeFrame
--      (no markers), and a marked host must never be parked and handed to a normal build.
--
--   B  "Since build 68914 AuraContainer creation is legal in combat." Build defers every
--      build to regen. B1 (/cab probe build) rebuilds every central container once, 1 s
--      into the next fight, with parking off so the constructor really runs, and counts
--      ADDON_ACTION_BLOCKED/FORBIDDEN naming Cell for 3 s afterwards. B2
--      (/cab probe reloadbuild on) removes the defer for the whole session (saved), i.e.
--      what shipping without it would look like; its block counter covers every Cell block
--      while the switch is on, not only the ones a build caused.
-- ============================================================
AD._probe = {
    anim = false,
    animMarks = setmetatable({}, { __mode = "k" }),  -- every marker region, for the hide pass
    animButtons = 0,
    animLateOk = 0,
    animLateFail = 0,
    b2 = { builds = 0, fresh = 0, failed = 0, errs = 0, ms = 0, maxMs = 0, blocked = 0, funcs = {} },
}
do
    local P = AD._probe
    local function say(s) AD.Say(s) end

    local function NoteErr(handle, tag, err)
        local e = handle and handle._errors
        if e and #e < 6 then e[#e + 1] = "probe " .. tag .. ": " .. tostring(err) end
    end

    local function FuncList(set)
        local t = {}
        for fn in pairs(set) do t[#t + 1] = fn end
        table.sort(t)
        if #t > 5 then
            for i = #t, 6, -1 do t[i] = nil end
            t[6] = "…"
        end
        return #t > 0 and ("（" .. table.concat(t, "、") .. "）") or ""
    end

    -- ---- A: animated markers ------------------------------------------------------------
    local function Marker(parent, point, r, g, b)
        local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
        t:SetSize(4, 4)
        t:SetPoint(point, parent, point, 0, 0)
        t:SetColorTexture(r, g, b, 1)
        return t
    end

    local function SlideGroup(tex, dx)
        local ag = tex:CreateAnimationGroup()
        ag:SetLooping("REPEAT")
        local a = ag:CreateAnimation("Translation")
        a:SetOffset(dx, 0)
        a:SetDuration(1)
        return ag
    end

    -- Called from StyleButton, i.e. inside initializeFrame for a new button. Each marker is
    -- its own pcall so one refusal cannot hide the answer of the other two.
    function P.MarkButton(handle, button, size)
        if button._adProbeMarked then return end
        button._adProbeMarked = true -- first: a failed attempt must never retry outside the window
        P.animButtons = P.animButtons + 1
        local dx = (size or 22) / 2

        local okF, pf = pcall(function()
            local f = CreateFrame("Frame", nil, button)
            f:SetAllPoints(button)
            f:SetFrameStrata("DIALOG")
            return f
        end)
        if okF and pf then
            P.animMarks[pf] = true
        else
            NoteErr(handle, "frame", pf)
            pf = button
        end

        local ok1, e1 = pcall(function()
            local t = Marker(pf, "TOPLEFT", 1, 1, 1)
            P.animMarks[t] = true
            SlideGroup(t, dx):Play()
        end)
        if not ok1 then NoteErr(handle, "A1", e1) end

        local ok2, e2 = pcall(function()
            local t = Marker(pf, "TOPRIGHT", 1, 0.82, 0)
            P.animMarks[t] = true
            local ag = t:CreateAnimationGroup()
            ag:SetLooping("BOUNCE")
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(1)
            a:SetToAlpha(0.1)
            a:SetDuration(0.5)
            ag:Play()
        end)
        if not ok2 then NoteErr(handle, "A2", e2) end

        local ok3, e3 = pcall(function()
            local t = Marker(pf, "BOTTOMLEFT", 1, 0, 0)
            P.animMarks[t] = true
            local ag = SlideGroup(t, dx)
            C_Timer.After(0, function()
                -- a closure, not pcall(ag.Play, ag): indexing a forbidden object throws too
                local ok, err = pcall(function() ag:Play() end)
                if ok then
                    P.animLateOk = P.animLateOk + 1
                else
                    P.animLateFail = P.animLateFail + 1
                    if not P.animLateErr then P.animLateErr = tostring(err) end
                end
            end)
        end)
        if not ok3 then NoteErr(handle, "A3", e3) end
    end

    local control
    local function Control()
        if control then return control end
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(24, 24)
        f:SetPoint("TOP", UIParent, "TOP", 0, -120)
        f:SetFrameStrata("DIALOG")
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(f)
        bg:SetColorTexture(0.05, 0.05, 0.05, 0.9)
        f.ag = SlideGroup(Marker(f, "TOPLEFT", 1, 1, 1), 12)
        f:Hide()
        control = f
        return f
    end

    local savedPark
    function P.ToggleAnim()
        if InCombatLockdown() then
            say("探針 A：戰鬥中不能切換——容器要在脫戰時重建，標記只有按鈕建立的那一刻掛得上。")
            return
        end
        if not P.anim then
            P.anim = true
            P.animButtons, P.animLateOk, P.animLateFail, P.animLateErr = 0, 0, 0, nil
            savedPark = AD.PARK_ENABLED
            AD.PARK_ENABLED = false
            AD.Test("HARMFUL")
            local c = Control()
            c:Show()
            c.ag:Play()
            say("探針 A 開：中央容器改成顯示所有減益。每顆圖示上：")
            say("  左上白點＝建立當下播放（左右滑）、右上黃點＝建立當下播放（閃爍）、左下紅點＝下一幀才播放（對照組，預期不動）。")
            say("  螢幕頂端中央的深色方塊是一般框架的對照組，應該一直在動。野外／戰鬥中／首領戰／M+ 各看一次。再打一次 /cab probe anim 關閉。")
            return
        end
        P.anim = false
        AD.Test(nil)            -- still with parking off: the marked hosts are discarded, not parked
        if savedPark ~= nil then AD.PARK_ENABLED = savedPark end
        savedPark = nil
        if control then
            control.ag:Stop()
            control:Hide()
        end
        local failed = 0
        for region in pairs(P.animMarks) do
            if not pcall(function() region:Hide() end) then failed = failed + 1 end
        end
        wipe(P.animMarks)
        say("探針 A 關：已恢復正常 5 組 filter。")
        if failed > 0 then
            say(("  有 %d 個標記藏不掉（按鈕已被鎖住），/reload 會清掉。"):format(failed))
        end
    end

    -- ---- B: blocked-action counting (B1 window + B2 session) ------------------------------
    local function CombatBuildOn()
        return CellDB ~= nil and CellDB["probeCombatBuild"] == true
    end
    P.CombatBuildOn = CombatBuildOn

    local b1Window -- { blocked = n, funcs = {} } while B1 listens
    local blockFrame = CreateFrame("Frame")
    blockFrame:SetScript("OnEvent", function(_, _, addon, func)
        if issecretvalue(addon) or addon ~= "Cell" then return end
        func = issecretvalue(func) and "?" or tostring(func)
        if b1Window then
            b1Window.blocked = b1Window.blocked + 1
            b1Window.funcs[func] = true
        end
        if CombatBuildOn() then
            P.b2.blocked = P.b2.blocked + 1
            P.b2.funcs[func] = true
        end
    end)
    local function SyncBlockEvents()
        local want = b1Window ~= nil or CombatBuildOn()
        for _, e in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
            if want then blockFrame:RegisterEvent(e) else blockFrame:UnregisterEvent(e) end
        end
    end

    -- New entries a Build left in handle._errors: Build replaces the list once it gets past
    -- its early returns, so a different table means every entry is new.
    local function NewErrs(h, before, nBefore)
        local e = h._errors
        if not e then return 0, nil end
        if e ~= before then return #e, e[1] end
        return #e - nBefore, e[nBefore + 1]
    end

    -- ---- B1: one in-combat rebuild of every central container -----------------------------
    local armFrame = CreateFrame("Frame")

    local function RunB1()
        if not P.buildArmed then return end
        if not InCombatLockdown() then
            say("探針 B1：1 秒後已經脫戰，這次不算，繼續待命。")
            return
        end
        P.buildArmed = false
        armFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
        b1Window = { blocked = 0, funcs = {} }
        SyncBlockEvents()

        local built, empty, failed, errs = 0, 0, 0, 0
        local firstErr
        local fresh0 = AD.stats.builds
        local park = AD.PARK_ENABLED
        AD.PARK_ENABLED = false -- a reused host would skip the very constructor under test
        local start = debugprofilestop()
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and not h.config.mode then
                local before = h._errors
                local nBefore = before and #before or 0
                h._probeBypassCombat = true
                local ok, err = pcall(Build, h, "probe")
                h._probeBypassCombat = nil
                if not ok then
                    failed = failed + 1
                    firstErr = firstErr or tostring(err)
                else
                    if h.container then built = built + 1 else empty = empty + 1 end
                    local n, e1 = NewErrs(h, before, nBefore)
                    if n > 0 then
                        errs = errs + n
                        firstErr = firstErr or e1
                    end
                end
            end
        end
        local ms = debugprofilestop() - start
        AD.PARK_ENABLED = park
        local fresh = AD.stats.builds - fresh0

        -- blocks can be reported late; keep listening a little before closing the window
        C_Timer.After(3, function()
            local w = b1Window
            b1Window = nil
            SyncBlockEvents()
            P.b1Last = ("建好 %d（新建 %d）／失敗 %d／沒東西可建 %d／步驟錯誤 %d／%.1f ms／封鎖 %d%s"):format(
                built, fresh, failed, empty, errs, ms, w.blocked, FuncList(w.funcs))
            P.b1FirstErr = firstErr
            say("探針 B1 結果：" .. P.b1Last)
            if firstErr then say("  第一個錯誤：" .. firstErr) end
        end)
    end

    armFrame:SetScript("OnEvent", function()
        if P.buildArmed then C_Timer.After(1, RunB1) end
    end)

    function P.ArmBuild()
        P.buildArmed = true
        armFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
        say("探針 B1 待命：下次進戰鬥 1 秒後，所有中央容器會在戰鬥中直接重建一次（不排脫戰佇列、不領寄存），約 4 秒後印結果。")
    end

    -- ---- B2: no combat defer at all (saved switch) ----------------------------------------
    -- Called from Build's combat gate. false = switch off, defer as usual. true = this build
    -- has just been run here, with the gate bypassed, and the caller must return.
    local b2Announced
    function P.CombatBuild(handle, why)
        if not CombatBuildOn() then return false end
        if not b2Announced then
            b2Announced = true
            say("[探針] 戰鬥中直接建容器")
        end
        local s = P.b2
        local before = handle._errors
        local nBefore = before and #before or 0
        local fresh0 = AD.stats.builds
        handle._probeBypassCombat = true
        local t0 = debugprofilestop()
        local ok, err = pcall(Build, handle, why)
        local ms = debugprofilestop() - t0
        handle._probeBypassCombat = nil
        s.builds = s.builds + 1
        s.ms = s.ms + ms
        if ms > s.maxMs then s.maxMs = ms end
        if AD.stats.builds > fresh0 then s.fresh = s.fresh + 1 end
        if not ok then
            s.failed = s.failed + 1
            s.firstErr = s.firstErr or tostring(err)
        else
            local n, e1 = NewErrs(handle, before, nBefore)
            if n > 0 then
                s.errs = s.errs + n
                s.firstErr = s.firstErr or e1
            end
        end
        return true
    end

    function P.SetCombatBuild(on)
        if not CellDB then
            say("CellDB 還沒載入。")
            return
        end
        CellDB["probeCombatBuild"] = on and true or nil
        SyncBlockEvents()
        say(on and "探針 B2 開（已存檔）：戰鬥中的容器建立不再延到脫戰。關閉：/cab probe reloadbuild off"
            or "探針 B2 關（已存檔）：戰鬥中的容器建立照舊延到脫戰。")
    end

    Cell.RegisterCallback("AddonLoaded", "AuraDisplay_Probe", function()
        if not CombatBuildOn() then return end
        SyncBlockEvents()
        say("|cffff5555提醒|r：探針 B2 開著——戰鬥中的容器建立不會延到脫戰。/cab probe reloadbuild off 關閉。")
    end)

    function P.Status()
        say(("探針 A（動畫）：%s｜標記按鈕 %d 顆｜紅點下一幀播放 成功 %d／失敗 %d")
            :format(P.anim and "開" or "關", P.animButtons, P.animLateOk, P.animLateFail))
        if P.animLateErr then say("  紅點第一個錯誤：" .. P.animLateErr) end
        say("探針 B1（戰鬥中重建一次）：" .. (P.buildArmed and "待命中" or "未待命")
            .. "｜上次：" .. (P.b1Last or "無"))
        if P.b1FirstErr then say("  第一個錯誤：" .. P.b1FirstErr) end
        local s = P.b2
        say(("探針 B2（不延到脫戰）：%s｜本次登入 %d 次（新建 %d）／失敗 %d／步驟錯誤 %d／共 %.1f ms、最長 %.1f ms／封鎖 %d%s")
            :format(CombatBuildOn() and "開" or "關", s.builds, s.fresh, s.failed, s.errs,
                s.ms, s.maxMs, s.blocked, FuncList(s.funcs)))
        if s.firstErr then say("  第一個錯誤：" .. s.firstErr) end
        say("用法：/cab probe anim｜build｜reloadbuild on|off")
    end
end

-- ============================================================
-- /cab audit  -- fix from MiliUI
--
-- Why it exists: a container with ANY spell-ID candidate filter (includeSpellIDs /
-- excludeSpellIDs) is registered by Blizzard for the PLAYER's UNIT_FLAGS / UNIT_FACTION and
-- does a full aura rebuild on each one (Blizzard_AuraContainerUtil: "UNIT_FLAGS and
-- UNIT_FACTION invalidate UnitCanAssist checks"). Every such container on every unit button
-- rebuilds in the same frame -- measured 22-32 ms per event in a 30-man raid (2026-12-11), and
-- none of it shows up in a Lua function of ours because it runs in the container's intrinsic
-- handler. See .claude/notes/wow-auracontainer-unitflags-full-rebuild.md.
--
-- The only lever is having fewer such containers, i.e. replacing a curated spell list with the
-- filter token Blizzard flags the same category with. This command answers "what would that
-- lose": for every spell in the lists the current layout feeds to includeSpellIDs, does
-- Blizzard flag it? Plus how many containers are actually in the storm right now.
--
-- Out of the game the flags cannot be read, so the result is stored in CellDB["auraFlagAudit"]
-- (plain strings; overwritten each run) and a summary is printed. Read-only otherwise.
-- ============================================================
function AD.FlagAudit()
    local S, UA = C_Spell or {}, C_UnitAuras or {}
    local VT = Enum and Enum.SpellAuraVisibilityType
    local inCombatVis = VT and VT.RaidInCombat or 0
    local function flag(fn, ...)
        if type(fn) ~= "function" then return "?" end
        local ok, v = pcall(fn, ...)
        if not ok or issecretvalue(v) then return "?" end
        return v and "1" or "0"
    end
    local function vis(id)
        if type(S.GetVisibilityInfo) ~= "function" then return "?" end
        local ok, hasCustom, alwaysShowMine, showForMySpec = pcall(S.GetVisibilityInfo, id, inCombatVis)
        if not ok or issecretvalue(hasCustom) then return "?" end
        return (hasCustom and "1" or "0") .. (alwaysShowMine and "1" or "0") .. (showForMySpec and "1" or "0")
    end
    local function row(id)
        local name = S.GetSpellName and S.GetSpellName(id)
        if issecretvalue(name) then name = nil end
        return ("%d|%s|ext=%s|big=%s|vis=%s|self=%s|known=%s"):format(id, tostring(name or "?"),
            flag(S.IsExternalDefensive, id), flag(UA.AuraIsBigDefensive, id), vis(id),
            flag(S.IsSelfBuff, id), flag(IsPlayerSpell, id))
    end
    local function list(ids)
        local out = {}
        if type(ids) == "table" then
            local sorted = {}
            -- two shapes: a set { [id] = true } (the curated lists) and the layout's own array
            -- { id, id, ... } or { { id, colour }, ... } (custom indicators)
            for k, v in pairs(ids) do
                local id
                if type(v) == "number" then id = v
                elseif type(v) == "table" then id = type(v[1]) == "number" and v[1] or nil
                elseif type(k) == "number" then id = k end
                if id then sorted[#sorted + 1] = id end
            end
            table.sort(sorted)
            for i, id in ipairs(sorted) do out[i] = row(id) end
        end
        return out
    end
    local function valid(f)
        return ValidFilter(f) and true or false
    end

    local audit = {
        t = date("%Y-%m-%d %H:%M:%S"),
        build = (select(2, GetBuildInfo())),
        class = Cell.vars.playerClass, spec = Cell.vars.playerSpecID,
        layout = Cell.vars.currentLayout,
        keys = "id|name|ext(EXTERNAL_DEFENSIVE)|big(BIG_DEFENSIVE)|vis(RaidInCombat: hasCustom,alwaysShowMine,showForMySpec)|self|known",
        filters = {
            ["HELPFUL|EXTERNAL_DEFENSIVE"] = valid("HELPFUL|EXTERNAL_DEFENSIVE"),
            ["HELPFUL|BIG_DEFENSIVE"] = valid("HELPFUL|BIG_DEFENSIVE"),
            ["HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE"] = valid("HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE"),
            ["HELPFUL|PLAYER|RAID_IN_COMBAT"] = valid("HELPFUL|PLAYER|RAID_IN_COMBAT"),
        },
        externals = list(I.GetExternalSpellIDs and I.GetExternalSpellIDs()),
        defensives = list(I.GetDefensiveSpellIDs and I.GetDefensiveSpellIDs()),
        custom = {},
    }
    -- custom buff indicators of the current layout (the Healers row and friends)
    local lt = Cell.vars.currentLayoutTable
    for _, ind in ipairs(lt and lt["indicators"] or {}) do
        if ind["type"] ~= "built-in" and ind["auraType"] == "buff" and ind["enabled"] then
            audit.custom[#audit.custom + 1] = {
                name = ind["name"], castBy = ind["castBy"], trackByName = ind["trackByName"] or nil,
                spells = list(ind["auras"]),
            }
        end
    end
    -- who is in the UNIT_FLAGS storm right now
    -- (_gateCFDependent is broader -- it also counts the boolean candidate filters, which do
    -- NOT cause the registration -- so the records are checked for the two ID sets directly)
    local function hasSpellIDFilter(h)
        local ok, recs = pcall(function() return h.records or BuildRecords(h.config) end)
        if not ok or type(recs) ~= "table" then return false end
        for _, rec in ipairs(recs) do
            local cf = rec.candidateFilters
            if type(cf) == "table" and (cf.includeSpellIDs or cf.excludeSpellIDs) then return true end
        end
        return false
    end
    local total, visible, storm = 0, 0, 0
    local byMode = {}
    for h in pairs(AD._instances or {}) do
        if not h._destroyed then
            total = total + 1
            local vis2 = h.container ~= nil and h.frame:IsVisible()
            if vis2 then
                visible = visible + 1
                if hasSpellIDFilter(h) then
                    storm = storm + 1
                    local mode = tostring(h.config and h.config.mode or "important")
                    local castBy = h.config and h.config.castBy
                    if castBy == "me" then mode = mode .. "+mine"
                    elseif castBy == "others" then mode = mode .. "+others" end
                    byMode[mode] = (byMode[mode] or 0) + 1
                end
            end
        end
    end
    audit.containers = { total = total, visible = visible, spellIDFiltered = storm, byMode = byMode }
    CellDB["auraFlagAudit"] = audit

    local function miss(rows, key)
        local n, names = 0, {}
        for _, r in ipairs(rows) do
            if r:find(key .. "=0", 1, true) then
                n = n + 1
                if #names < 8 then names[#names + 1] = r:match("^%d+|([^|]*)") end
            end
        end
        return n, table.concat(names, "、")
    end
    p(("容器：共 %d、看得見 %d、其中帶法術 ID 名單（玩家旗標一變就整個重掃）%d"):format(total, visible, storm))
    local n, names = miss(audit.externals, "ext")
    p(("外部減傷清單 %d 個法術，暴雪沒標成外部防禦的 %d 個%s"):format(#audit.externals, n, n > 0 and ("：" .. names) or ""))
    n, names = miss(audit.defensives, "big")
    p(("自身減傷清單 %d 個法術，暴雪沒標成主要防禦的 %d 個%s"):format(#audit.defensives, n, n > 0 and ("：" .. names) or ""))
    for _, c in ipairs(audit.custom) do
        local who = (c.castBy == "me" and "我") or (c.castBy == "others" and "其他人") or "任何人"
        p(("自訂增益「%s」%d 個法術（施法者：%s）"):format(tostring(c.name), #c.spells, who))
    end
    p("完整結果已存進 CellDB.auraFlagAudit，/reload 之後就寫進存檔。")
end

SLASH_CELLAURACONTAINER1 = "/cab"
SlashCmdList["CELLAURACONTAINER"] = function(msg)
    local cmd, arg = strsplit(" ", strtrim(msg or ""), 2)
    cmd = (cmd or ""):lower()

    if cmd == "test" then
        StepTest()
    elseif cmd == "probe" then
        -- /cab probe [anim | build | reloadbuild on|off]  -- see the PROBES section
        local sub, val = strsplit(" ", strtrim(arg or ""), 2)
        sub = (sub or ""):lower()
        val = val and strtrim(val):lower() or ""
        if sub == "anim" then
            AD._probe.ToggleAnim()
        elseif sub == "build" then
            AD._probe.ArmBuild()
        elseif sub == "reloadbuild" and (val == "on" or val == "off") then
            AD._probe.SetCombatBuild(val == "on")
        else
            AD._probe.Status()
        end
    elseif cmd == "ghosts" then
        AD.Ghosts()
    elseif cmd == "inspect" then
        -- 沒給單位就查目標（要查的通常是「畫面上那個人」），沒有目標才退回自己
        AD.Inspect(arg and strtrim(arg) ~= "" and strtrim(arg)
            or (UnitExists("target") and "target" or "player"))
    elseif cmd == "overdraw" then
        AD.Overdraw(arg and strtrim(arg) ~= "" and strtrim(arg) or "player")
    elseif cmd == "gate" then
        -- manual unstick: re-probe every vulnerable handle and force the re-parse the
        -- engine will not do on its own. This is the /reload workaround, without /reload.
        local n = 0
        if AD.GateSweep then AD.GateSweep() end
        for h in pairs(AD._instances or {}) do
            if not h._destroyed and h.container
                and (h._gateVulnerable or h._gateSourceRelative or h._gateCFDependent) then
                n = n + 1
                h:GateRefresh()
            end
        end
        p(("身分閘：已重新掃描並強制重讀 %d 個容器%s"):format(n,
            InCombatLockdown() and "（戰鬥中只能標記，離開戰鬥後補跑）" or ""))
    elseif cmd == "audit" then
        -- 清單 vs 暴雪旗標的對照，結果存進 CellDB.auraFlagAudit（見 AD.FlagAudit）
        AD.FlagAudit()
    elseif cmd == "spell" then
        -- 法術旗標分析視窗（AuraSpellInspector.lua）：arg 可以是 ID、名稱或法術連結，
        -- 空白就開一個空的視窗。視窗不在（檔案沒載入）才退回下面的一行版。
        if Cell.AuraSpellInspector then
            Cell.AuraSpellInspector.Show(arg)
            return
        end
        -- "will this spell go secret in combat?" ShouldSpellAuraBeSecret answers for the
        -- SPELL, not for anyone currently carrying it, so it is safe to ask mid-combat.
        local spellID = tonumber(arg)
        if not spellID then
            p("用法：/cab spell <spellID>")
            return
        end
        local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
        p(("法術 %d %s"):format(spellID, name and ("（" .. name .. "）") or ""))
        if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
            local isSecret = C_Secrets.ShouldSpellAuraBeSecret(spellID)
            p(("戰鬥中是否 secret：%s%s"):format(tostring(isSecret),
                isSecret and " —— 讀不到它，只有容器的 includeSpellIDs 看得見（且僅限增益）" or ""))
        else
            p("C_Secrets.ShouldSpellAuraBeSecret 不存在")
        end
    elseif cmd == "band" then
        -- /cab band  -> is the colour bands' font in? (see BandFont above BuildBandSlot)
        local n, total = 0, 0
        if AD.LoadBandFonts then n, total = AD.LoadBandFonts() end
        p(("色帶字型 band.ttf：%d/%d 個字級已載入"):format(n, total))
        if CellDB then CellDB["auraBandMode"] = nil end -- 舊的切換開關，已經沒有第二種畫法
    elseif cmd == "bounce" then
        -- /cab bounce on|off  -> the BOUNCE_IN_COMBAT experiment, saved in CellDB
        local v = arg and strtrim(arg):lower() or ""
        if v == "on" or v == "off" then
            if CellDB then CellDB["auraBounceInCombat"] = (v == "on") or nil end
            p(v == "on" and "戰鬥中直接彈跳：開（已存檔）" or "戰鬥中直接彈跳：關（已存檔）")
        else
            p(("戰鬥中直接彈跳：%s。用法：/cab bounce on|off"):format(AD.BounceInCombat() and "開" or "關"))
        end
    elseif cmd == "report" then
        -- /cab report 40  -> log the queue breakdown after any fight that queued >= 40 (/cell debug)
        -- /cab report 0   -> off (default). Saved in CellDB, so it survives /reload.
        local n = tonumber(arg and strtrim(arg))
        if not n then
            local cur = CellDB and tonumber(CellDB["auraQueueReportMin"]) or 0
            p(("脫戰佇列自動回報：%s。用法：/cab report <筆數>，0 關閉"):format(cur > 0 and ("≥ " .. cur .. " 筆時記進 /cell debug") or "關"))
            return
        end
        if CellDB then CellDB["auraQueueReportMin"] = n > 0 and n or nil end
        p(n > 0 and ("脫戰時佇列 ≥ %d 筆就在 /cell debug 記一行來源分佈（已存檔）"):format(n) or "脫戰佇列自動回報已關閉")
    elseif cmd == "stats" then
        -- The measurement behind the roster-stutter fix. Zero it, make people join/leave the
        -- group, read it again: `repoints` should climb and `builds`/`discards` should not.
        -- Every discard is a container orphaned until /reload, so a discard count that tracks
        -- roster churn means something is still rebuilding when it should be re-pointing.
        if arg and strtrim(arg):lower() == "reset" then
            AD.stats.builds, AD.stats.discards, AD.stats.repoints = 0, 0, 0
            AD.stats.parks, AD.stats.reuses = 0, 0
            AD.stats.settles, AD.stats.settleBounced, AD.stats.settleSkipped = 0, 0, 0
            AD.stats.deferWhy, AD.stats.flushLast, AD.stats.flushPeak = {}, 0, 0
            AD.stats.combatBounces = 0
            AD.stats.lazyAdds, AD.stats.lazyCombatOK, AD.stats.lazyCombatFail = 0, 0, 0
            AD.stats.prewarmHandles, AD.stats.prewarmMs, AD.stats.prewarmSweeps = 0, 0, 0
            p("計數歸零")
            return
        end
        local live = 0
        for h in pairs(AD._instances or {}) do
            if h.container then live = live + 1 end
        end
        local parked, parkKeys = AD.ParkStats()
        p(("容器建立 %d ／ 丟棄 %d（= 洩漏，只有 /reload 收得回）／ 換單位重指 %d ／ 目前存活 %d")
            :format(AD.stats.builds, AD.stats.discards, AD.stats.repoints, live))
        p(("寄存 %d ／ 取回 %d ／ 目前寄存中 %d（%d 種簽章）%s")
            :format(AD.stats.parks, AD.stats.reuses, parked, parkKeys,
                AD.PARK_ENABLED and "" or " ｜寄存已關閉"))
        p(("戰後補彈 %d 次／共彈 %d 個容器／跳過 %d 次（光環沒進過秘密狀態）%s")
            :format(AD.stats.settles, AD.stats.settleBounced, AD.stats.settleSkipped,
                AD.SETTLE_ENABLED and "" or " ｜已關閉"))
        local pending = 0
        for _ in pairs(AD._pending or {}) do pending = pending + 1 end
        local whys = {}
        for why, n in pairs(AD.stats.deferWhy) do whys[#whys + 1] = {why, n} end
        table.sort(whys, function(a, b) return a[2] > b[2] end)
        local parts = {}
        for _, e in ipairs(whys) do parts[#parts + 1] = e[1] .. " " .. e[2] end
        p(("戰鬥中排隊：目前 %d ／ 上次脫戰時 %d ／ 最長 %d ｜來源：%s")
            :format(pending, AD.stats.flushLast, AD.stats.flushPeak,
                #parts > 0 and table.concat(parts, "、") or "無"))
        -- lazy groups: what is actually allocated vs. what is still waiting for a first show
        local groups, auraButtons, shells, shellsVisible = 0, 0, 0, 0
        for h in pairs(AD._instances or {}) do
            if h.container and not h._destroyed then
                if h._groupsDeferred then
                    shells = shells + 1
                    if h.frame:IsVisible() then shellsVisible = shellsVisible + 1 end
                else
                    groups = groups + (h._groupsAdded or 0)
                    auraButtons = auraButtons + #h.buttons
                end
            end
        end
        p(("光環群組：已登記 %d 個（%d 顆 AuraButton）／等待首次顯示 %d 個 handle%s／佇列中 %d%s")
            :format(groups, auraButtons, shells,
                shellsVisible > 0 and ("（其中 %d 個已在畫面上）"):format(shellsVisible) or "",
                AD.LazyQueueLength(), AD.LAZY_GROUPS and "" or " ｜按需登記已關閉"))
        p(("首次顯示時登記 %d 次：戰鬥中成功 %d ／戰鬥中失敗 %d（失敗的改在脫戰後登記）")
            :format(AD.stats.lazyAdds, AD.stats.lazyCombatOK, AD.stats.lazyCombatFail))
        p(("進副本預熱：%d 次／共 %d 個 handle ／ %.1f ms（平均 %.1f ms）%s")
            :format(AD.stats.prewarmSweeps, AD.stats.prewarmHandles, AD.stats.prewarmMs,
                AD.stats.prewarmHandles > 0 and AD.stats.prewarmMs / AD.stats.prewarmHandles or 0,
                AD.PREWARM_ENABLED and "" or " ｜已關閉"))
        p(("戰鬥中直接彈跳：%s，已彈 %d 次")
            :format(AD.BounceInCombat() and "開" or "關（/cab bounce on）", AD.stats.combatBounces))
        p("進出隊伍時 repoints 該漲、builds/discards 不該漲。歸零：/cab stats reset")
        p("換版面（副本↔團隊↔野外）來回一次：第二次該是 reuses 漲、builds 不漲。")

    elseif cmd == "list" then
        -- which indicators are container-backed on a real unit button
        local shown = false
        F.IterateAllUnitButtons(function(b)
            if shown or not b.indicators then return end
            shown = true
            p("=== " .. tostring(b:GetName() or "?") .. " ===")
            for name, ind in pairs(b.indicators) do
                if type(ind) == "table" and (ind.container or ind.highlightContainer) then
                    local c = ind.container
                    p(("  %-22s mode=%s num=%s built=%s"):format(name,
                        tostring(c and c.config and c.config.mode or "important"),
                        tostring(c and c.config and c.config.num or "?"),
                        tostring(c ~= nil and c.container ~= nil)))
                end
            end
        end, true)
        if not shown then p("找不到任何 unit button") end
    else
        p("supported =", tostring(AD.IsSupported()), "|", tostring(ACC.Failure() or "OK"))
        AD.Debug()
        p("其他（/cell aura 或簡寫 /cab 都可以）：/cell aura list | stats | ghosts | report [n] | bounce on|off | inspect [unit，預設目標] | overdraw [unit] | spell [id｜名稱｜連結]（旗標分析視窗） | gate | test | probe [anim｜build｜reloadbuild on|off]")
    end
end

-- ============================================================
-- fix from MiliUI: boss-trace probe (MiliUI/Options/BossTrace.lua, function-level mode).
--
-- The recorder times functions with GetFunctionCPUUsage, and it can only find the ones it can
-- reach: frame scripts and whatever hangs off a global table. Everything that matters in this
-- file is out of its sight -- Handle is a local metatable, Build / AddGroups / StyleButton are
-- file locals, and they are entered from tickers and from Blizzard's container callbacks, not
-- from a frame script of ours. Result (2026-12-11, three raid bosses): 40-50 frames per fight
-- with 15-30 ms billed to Cell and not one Cell function above 3 ms in the same bucket.
--
-- This only REGISTERS the functions (no wrapping, nothing replaced, behaviour unchanged), and
-- only when the recorder asks: Core.lua calls it at login if function-level tracing is on.
-- ============================================================
function AD._TraceProbe(probe)
    probe.AddRoot("Cell.AD.Handle", Handle)
    probe.AddFunc(Build, "Cell.AD.Build")
    probe.AddFunc(AddGroups, "Cell.AD.AddGroups")
    probe.AddFunc(StyleButton, "Cell.AD.StyleButton")
    probe.AddFunc(StyleGlow, "Cell.AD.StyleGlow")
    probe.AddFunc(ApplyLayout, "Cell.AD.ApplyLayout")
    probe.AddFunc(BuildRecords, "Cell.AD.BuildRecords")
    probe.AddFunc(ParkOrDiscard, "Cell.AD.ParkOrDiscard")
    probe.AddFunc(AcquireParked, "Cell.AD.AcquireParked")
    probe.AddFunc(BindDurStack, "Cell.AD.BindDurStack")
end

return AD
