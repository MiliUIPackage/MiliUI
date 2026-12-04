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

local function Poll()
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
        if rec.source == SOURCE then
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
        ticker = C_Timer.NewTicker(POLL, function()
            xpcall(SRC.Batch, ns.ReportError, Poll)
        end)
    end,
    Stop = function()
        if ticker then ticker:Cancel() ticker = nil end
    end,
    Active = function() return ticker ~= nil end,
})
