------------------------------------------------------------
-- 顯示條件「戰鬥中」的離線測試（Meter/Combat.lua 的「參戰中」；不進 TOC）
--
--   lua AddOns/MiliUI_DamageMeters/Tests/CombatVisibility_test.lua
--
-- 視窗用一個布林代替：每次 Windows.UpdateVisibility 被叫就照 Window.lua WantShown 的式子重算。
-- 重點是**有沒有人來叫**——狀態變了但沒人重算，畫面就停在舊的。
-- 覆蓋：單人、隊友晚脫戰（副本內／外）、自己先死團隊還在打（跨過 5 秒保險絲）、首領擊殺後才脫戰、
-- 沒有自己脫戰事件的收尾、連拉、隊友先開怪、事件框的先後順序。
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

-- opts.group＝{ "party1", ... }；opts.instance＝"party"|"raid"|nil；
-- opts.visFirst＝Manager 的事件框比 Combat 先收到（RegisterCallback 用 pairs，順序不保證）
local function Setup(opts)
    opts = opts or {}
    local env = { now = 100, units = { player = {} }, timers = {}, lockdown = false, shown = false, updates = 0 }
    for _, u in ipairs(opts.group or {}) do env.units[u] = {} end
    local frames, callbacks = {}, {}

    local G = setmetatable({}, { __index = _G })
    G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    G.strfind = string.find
    G.GetTime = function() return env.now end
    G.CreateFrame = function()
        local f = { RegisterEvent = function() end }
        f.SetScript = function(_, _, fn) f.script = fn; frames[#frames + 1] = f end
        return f
    end
    local function Add(d, fn, every)
        local t = { at = env.now + d, fn = fn, every = every, Cancel = function(self) self.dead = true end }
        env.timers[#env.timers + 1] = t
        return t
    end
    G.C_Timer = {
        After = function(d, fn) Add(d, fn) end,
        NewTicker = function(d, fn) return Add(d, fn, d) end,
    }
    G.InCombatLockdown = function() return env.lockdown end
    G.UnitExists = function(u) return env.units[u] ~= nil end
    G.UnitClassBase = function() return "MAGE" end
    G.UnitIsDeadOrGhost = function(u) return env.units[u] and env.units[u].dead or false end
    G.UnitIsFeignDeath = function(u) return env.units[u] and env.units[u].feign or false end
    G.UnitAffectingCombat = function(u) return env.units[u] and env.units[u].combat or false end
    G.GetNumGroupMembers = function() return opts.group and #opts.group + 1 or 0 end
    G.IsInRaid = function() return false end
    G.IsInInstance = function() return opts.instance ~= nil, opts.instance or "none" end
    G.C_PvP = { IsMatchActive = function() return false end }

    local ns
    ns = {
        Data = {
            S = { Current = 0, Overall = 1 }, T = { Deaths = 9 },
            IsSecret = function() return false end, SafeClass = function(c) return c end,
            GetSessionDuration = function() return 0 end,
            GetSession = function() return { combatSources = {} } end,
        },
        playerClass = "MAGE",
        DB = { Style = function() return { refreshRate = 0.5 } end, Account = function() return {} end },
        ReportError = function(e) error(e, 0) end,
        RegisterCallback = function(name, _, fn) callbacks[name] = fn end,
        Windows = {
            ForEach = function() end, InvalidateData = function() end, InvalidateAll = function() end,
            SmartApply = function() end,
            UpdateVisibility = function()
                env.updates = env.updates + 1
                env.shown = ns.Combat.IsEngaged() or env.lockdown
            end,
        },
    }
    assert(loadfile(here .. "/../Meter/Combat.lua", "t", G))("MiliUI_DamageMeters", ns)
    env.C = ns.Combat
    callbacks.Init()

    -- Manager 的 visFrame：事件當下算一次、一秒後再算一次
    local function VisFrame()
        ns.Windows.UpdateVisibility()
        Add(1, ns.Windows.UpdateVisibility)
    end
    local VIS = { PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true, PLAYER_ENTERING_WORLD = true }
    function env.Fire(event, ...)
        if opts.visFirst and VIS[event] then VisFrame() end
        frames[1].script(frames[1], event, ...)
        if not opts.visFirst and VIS[event] then VisFrame() end
    end
    -- 0.1 秒一格往前走；離開副本內的戰鬥時 UNIT_FLAGS 每秒吵一次（真的遊戲裡更吵）
    function env.Advance(secs, noisy)
        for i = 1, math.floor(secs * 10 + 0.5) do
            env.now = env.now + 0.1
            local due = {}
            for _, t in ipairs(env.timers) do
                if not t.dead and t.at <= env.now + 1e-6 then due[#due + 1] = t end
            end
            for _, t in ipairs(due) do
                if not t.dead then
                    if t.every then t.at = t.at + t.every else t.dead = true end
                    t.fn()
                end
            end
            for j = #env.timers, 1, -1 do if env.timers[j].dead then table.remove(env.timers, j) end end
            if noisy and i % 10 == 0 then frames[1].script(frames[1], "UNIT_FLAGS", "party1") end
        end
    end
    function env.Enter()   -- REGEN_DISABLED 發火時鎖定還沒生效
        env.units.player.combat = true
        env.Fire("PLAYER_REGEN_DISABLED")
        env.lockdown = true
    end
    function env.Leave()
        env.units.player.combat = false
        env.lockdown = false
        env.Fire("PLAYER_REGEN_ENABLED")
    end
    function env.Tickers()
        local n = 0
        for _, t in ipairs(env.timers) do if t.every and not t.dead then n = n + 1 end end
        return n
    end
    return env
end

for _, visFirst in ipairs({ false, true }) do
    local tag = visFirst and "（顯示框先收到事件）" or "（統計框先收到事件）"
    local function New(o) o = o or {}; o.visFirst = visFirst; return Setup(o) end

    do
        local e = New()
        check("脫戰時藏著" .. tag, not e.shown)
        e.Enter()
        check("單人：開打當下就出現" .. tag, e.shown)
        e.Advance(20)
        check("單人：戰鬥中一直在" .. tag, e.shown)
        e.Leave()
        check("單人：脫戰當下就收" .. tag, not e.shown)
        e.Advance(5)
        check("單人：脫戰後沒有留下輪詢" .. tag, e.Tickers() == 0)
    end

    -- 原本的 bug：隊友晚幾秒脫戰，視窗就一直留著
    for _, late in ipairs({ 0.5, 3, 12 }) do
        local e = New({ group = { "party1" }, instance = "party" })
        e.units.party1.combat = true
        e.Enter(); e.Advance(10)
        e.Leave(); e.Advance(late, true)
        check(("副本：隊友晚 %.1f 秒脫戰，等待期間還在"):format(late) .. tag, e.shown)
        e.units.party1.combat = false
        e.Advance(1.1, true)
        check(("副本：隊友晚 %.1f 秒脫戰，之後會收"):format(late) .. tag, not e.shown)
        e.Advance(5, true)
        check(("副本：隊友晚 %.1f 秒脫戰，沒有留下輪詢"):format(late) .. tag, e.Tickers() == 0)
    end

    -- 自己先死、團隊再打一分鐘：不能在 5 秒保險絲那一刻閃掉
    do
        local e = New({ group = { "party1" }, instance = "raid" })
        e.units.party1.combat = true
        e.Fire("ENCOUNTER_START"); e.Enter(); e.Advance(10)
        e.units.player.dead = true
        e.Leave()
        local always = true
        for _ = 1, 60 do e.Advance(1, true); always = always and e.shown end
        check("自己先死：團隊還在打就一直在" .. tag, always)
        e.units.party1.combat = false
        e.Fire("ENCOUNTER_END", 1, "x", 1, 1, 1)
        e.Advance(1.6, true)
        check("自己先死：打完就收" .. tag, not e.shown)
    end

    -- 副本外：隊友繼續打他自己的怪，不該拖著我的視窗
    do
        local e = New({ group = { "party1" } })
        e.units.party1.combat = true
        e.Enter(); e.Advance(10); e.Leave()
        e.Advance(7)
        check("副本外：隊友還在打別的怪，自己收尾後就收" .. tag, not e.shown)
    end

    -- 首領擊殺先收尾統計，玩家晚幾秒才脫戰
    do
        local e = New({ group = { "party1" }, instance = "raid" })
        e.units.party1.combat = true
        e.Enter(); e.Fire("ENCOUNTER_START"); e.Advance(30)
        e.Fire("ENCOUNTER_END", 1, "x", 1, 1, 1)
        e.Advance(3)
        check("擊殺後自己還沒脫戰：還在" .. tag, e.shown and not e.C.IsInCombat())
        e.units.party1.combat = false
        e.Leave()
        check("擊殺後脫戰：收" .. tag, not e.shown)
    end

    -- 首領戰開打時自己沒進戰（死著／在外圈），整場都不會有 REGEN 事件
    do
        local e = New({ group = { "party1" }, instance = "raid" })
        e.units.party1.combat = true
        e.Fire("ENCOUNTER_START"); e.Advance(20)
        check("沒有 REGEN 的首領戰：看得到" .. tag, e.shown)
        e.units.party1.combat = false
        e.Fire("ENCOUNTER_END", 1, "x", 1, 1, 1)
        e.Advance(1.6)
        check("沒有 REGEN 的首領戰：打完會收" .. tag, not e.shown)
    end

    -- 等隊友的時候又開了下一波
    do
        local e = New({ group = { "party1" }, instance = "party" })
        e.units.party1.combat = true
        e.Enter(); e.Advance(10); e.Leave(); e.Advance(2, true)
        e.Enter(); e.Advance(8, true)
        check("連拉：第二波還在" .. tag, e.shown)
        e.units.party1.combat = false
        e.Leave()
        check("連拉：第二波打完就收" .. tag, not e.shown)
        e.Advance(5, true)
        check("連拉：沒有疊出第二條輪詢" .. tag, e.Tickers() == 0)
    end

    -- 隊友先開怪、自己沒進戰：維持原本的行為（不出現）
    do
        local e = New({ group = { "party1" }, instance = "party" })
        e.units.party1.combat = true
        e.Advance(5, true)
        check("隊友先開怪、自己沒進戰：不出現" .. tag, not e.shown)
        e.Enter()
        check("自己進戰的當下出現" .. tag, e.shown)
    end
end

print(("CombatVisibility: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
