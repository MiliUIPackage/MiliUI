------------------------------------------------------------
-- 外部來源：EXBoss 的計時
--
-- EXBoss 沒有公開的回呼，只有 ExBoss.Timeline.Scheduler:GetActiveTimers() 回傳它內部的活動計時表
-- （[timerID] = timer）。所以目前場景用到 EXBoss 時每 POLL 秒讀一次，用不到就整個不跑。
-- **只讀**：不包裝、不改寫它的任何函式，也不寫它的存檔。
--
-- 用到的欄位（任何一個都可能是秘密值或型別不對，先洗過再比；洗不出來就當沒有）：
--   source           fixed／fixed_ai／blizzard／trash／pull，其他值不收
--   castTime         GetTime 基準的發生時間
--   displayName／baseDisplayName、iconFileID    名稱與圖示：洗不出明文就原樣往下傳、不比較
--   spellID／spellIdentifier                     法術
--   occurrenceCount  第幾次（可能沒有）
--   timelineEventID  對應的暴雪時間軸事件（nativeID）
--   castFired        已經放了 ⇒ 不畫
--   trashReadyAt     有值＝時間到了、等它真的施放 ⇒ 留著當排隊中
--   fixedAIPaused／fixedAIPausedAt                暫停
--   displaySource、trashMeta／trashRuntime／trashSpellData   小怪計時的記號（見 IsTrash）
--
-- 這次輪詢沒看到的記錄，連續 MISS_LIMIT 次沒看到才移除（它的表在重排時可能有一幀空窗）。
--
-- 獨立計時（副本通用機制，例：納羅拉克之巢一王到二王之間的強風）：它的模組直接叫
-- ExBoss.UI.BunBar／TimerBar 的 StartExternalTimer(timer)／StopExternalTimer(id)，**不進排程器**，
-- 存放的表又是它檔案裡的 local，輪詢讀不到 ⇒ 在這兩個入口掛事後掛勾（hooksecurefunc，不改它的行為）。
-- 它自己的條關著時入口照樣會被叫（只是提早 return），所以我們照收。
-- 這種記錄標 rec.ext：不參加輪詢的「沒看到就移除」，靠 Stop 掛勾與到期清掉。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local SRC = ns.Sources

local SOURCE = "exboss"
local POLL = 0.1
local MISS_LIMIT = 2

local KNOWN = { fixed = true, fixed_ai = true, blizzard = true, trash = true, pull = true }

local ticker
local scratch = {}
local hooked = {}     -- [BunBar／TimerBar 的表] = true：已掛過

local function Scheduler()
    local ex = _G.ExBoss
    local tl = type(ex) == "table" and ex.Timeline
    local sch = type(tl) == "table" and tl.Scheduler
    if type(sch) == "table" and type(sch.GetActiveTimers) == "function" then return sch end
end

local function GetTimers(sch)
    return sch:GetActiveTimers()
end

local function TextOrNil(v)
    local t = type(v)
    if t == "string" then return v end
end

local function IconOrNil(v)
    local t = type(v)
    if t == "number" or t == "string" then return v end
end

-- 小怪計時：source 是 trash，或顯示來源標成 trash，或掛著小怪的設定（暴雪時間軸上的小怪事件會帶這些）。
-- EXBoss 自己分得出來，所以一律給明確的 true／false（不交給倉的後備判斷）；開怪倒數不算
local function IsTrash(source, timer)
    if source == "pull" then return false end
    if source == "trash" or S.PlainText(timer.displaySource) == "trash" then return true end
    -- type() 不會碰到值本身（秘密值也安全）
    return type(timer.trashMeta) ~= "nil" or type(timer.trashRuntime) ~= "nil" or type(timer.trashSpellData) ~= "nil"
end

-- 讀一筆：欄位不對就當沒有（外面包 pcall，它的資料結構改版時不洗版報錯）
local function ReadTimer(id, timer, now)
    local source = S.PlainText(timer.source)
    local castTime = S.PlainNumber(timer.castTime)
    local fired = S.ToBool(timer.castFired) == true
    if not (source and KNOWN[source] and castTime) or fired then return end
    local readyAt = S.PlainNumber(timer.trashReadyAt)
    local paused = S.ToBool(timer.fixedAIPaused) == true
    wipe(scratch)
    scratch.name = TextOrNil(timer.displayName) or TextOrNil(timer.baseDisplayName)
    scratch.icon = IconOrNil(timer.iconFileID)
    if source == "pull" then
        scratch.spell = "pull"
    else
        scratch.spell = S.PlainNumber(timer.spellID) or S.PlainNumber(timer.spellIdentifier)
    end
    -- 第幾次：occurrenceCount 沒有就從明文文字尾端解析
    scratch.count = S.PlainNumber(timer.occurrenceCount) or SRC.TrailingCount(scratch.name)
    scratch.nativeID = S.PlainNumber(timer.timelineEventID)
    scratch.trash = IsTrash(source, timer)
    scratch.duration = S.PlainNumber(timer.duration)
    if readyAt then
        -- 時間到了、等施放：到期時間記在就緒那一刻，排隊中最多留 15 秒
        scratch.expires = math.min(castTime, readyAt)
        scratch.hold = true
    else
        scratch.expires = castTime
    end
    if paused then
        local at = S.PlainNumber(timer.fixedAIPausedAt) or now
        scratch.paused = true
        scratch.pausedRem = castTime - at
    end
    local rec = SRC.Upsert(SOURCE, id, scratch)
    rec.pollSeen = true
end

------------------------------------------------------------
-- 獨立計時（不進排程器的那種）
------------------------------------------------------------
local function ExtID(v)
    local id = S.PlainText(v) or S.PlainNumber(v)
    if id ~= nil then return "ext:" .. tostring(id) end
end

local function ReadExternal(timer)
    if type(timer) ~= "table" or S.IsSecret(timer) then return end
    local id = ExtID(timer.id)
    if not id then return end
    local now = GetTime()
    local duration = S.PlainNumber(timer.duration) or S.PlainNumber(timer.timerBarDuration)
    local castTime = S.PlainNumber(timer.castTime) or (duration and now + duration)
    if not castTime or castTime <= now then return end
    wipe(scratch)
    scratch.name = TextOrNil(timer.displayName) or TextOrNil(timer.baseDisplayName)
    scratch.icon = IconOrNil(timer.iconFileID)
    scratch.spell = S.PlainNumber(timer.spellID) or S.PlainNumber(timer.spellIdentifier)
    scratch.count = SRC.TrailingCount(scratch.name)
    scratch.trash = IsTrash(S.PlainText(timer.source), timer)
    scratch.duration = duration
    scratch.expires = castTime
    local rec = SRC.Upsert(SOURCE, id, scratch)
    rec.ext = true
end

local function OnExternalStart(_, timer)
    if not ticker then return end
    xpcall(SRC.Batch, ns.ReportError, ReadExternal, timer)
end

local function OnExternalStop(_, timerID)
    if not ticker then return end
    local id = ExtID(timerID)
    if id then xpcall(SRC.Batch, ns.ReportError, SRC.Remove, SOURCE, id) end
end

-- 我們可能比 EXBoss 早載入 ⇒ 啟動時掛，沒掛到的每次輪詢再試（掛過就是一次查表）
local function HookExternal()
    local ex = _G.ExBoss
    local ui = type(ex) == "table" and ex.UI
    if type(ui) ~= "table" then return end
    for _, name in ipairs({ "BunBar", "TimerBar" }) do
        local bar = ui[name]
        if type(bar) == "table" and not hooked[bar]
            and type(bar.StartExternalTimer) == "function" and type(bar.StopExternalTimer) == "function" then
            hooked[bar] = true
            hooksecurefunc(bar, "StartExternalTimer", OnExternalStart)
            hooksecurefunc(bar, "StopExternalTimer", OnExternalStop)
        end
    end
end

local function Poll()
    HookExternal()
    local sch = Scheduler()
    if not sch then return end
    local ok, timers = pcall(GetTimers, sch)
    if not ok or type(timers) ~= "table" or S.IsSecret(timers) then timers = nil end

    local now = GetTime()
    if timers then
        for timerID, timer in pairs(timers) do
            local id = S.PlainNumber(timerID) or S.PlainText(timerID)
            if id ~= nil and type(timer) == "table" then
                pcall(ReadTimer, id, timer, now)
            end
        end
    end

    -- 這次沒看到的：連續兩次才移除
    for _, rec in SRC.Iterate() do
        if rec.source == SOURCE and not rec.ext then
            if rec.pollSeen then
                rec.pollSeen = nil
            else
                rec.miss = (rec.miss or 0) + 1
            end
        end
    end
    SRC.RemoveAll(SOURCE, function(rec) return (rec.miss or 0) >= MISS_LIMIT end)
end

SRC.Register(SOURCE, {
    Installed = function() return Scheduler() ~= nil end,
    Start = function()
        if ticker then ticker:Cancel() end
        HookExternal()
        ticker = C_Timer.NewTicker(POLL, function()
            xpcall(SRC.Batch, ns.ReportError, Poll)
        end)
    end,
    Stop = function()
        if ticker then ticker:Cancel() ticker = nil end
    end,
    Active = function() return ticker ~= nil end,
})
