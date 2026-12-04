------------------------------------------------------------
-- 戰鬥中認出暴雪的首領事件是哪個技能
--
-- 首領事件的名稱、法術、圖示在戰鬥中是秘密值：畫得出來（SetText 照傳），但插件拿不到明文，
-- 所以記不進紀錄、也沒辦法「藏掉某個技能」。兩條路補明文名稱，可靠的先：
--
--   1. DBM（有開的話）：DBM 的首領模組在收到 ENCOUNTER_TIMELINE_EVENT_ADDED 的同一刻，
--      靠「這個時長是哪個技能」的規則認出事件，然後發 DBM_TimerBegin 回呼，帶著明文的
--      技能名、法術 ID、圖示與時長。我們拿「同一幀＋時長一樣」配對到自己收的那一條。
--      DBM 的回呼與我們的 ADDED 誰先誰後不一定（同一幀、各自的事件框），兩種順序都接：
--      回呼先到 → 排進 pending；事件先到 → 回呼來時回頭認領。
--   2. MRT 時間軸對時間：開戰後第幾秒「會發生」（放上時間軸那一刻的經過秒數＋剩餘秒數），
--      在 MRT 這一場難度的統計裡找 TOLERANCE 秒內最近、還沒被認領過的那一次。
--      統計值會漂，所以：最近的兩個候選（不同技能）差不到 AMBIGUOUS 秒就不猜。
--      MRT 猜的標 source = "mrt"，之後 DBM 認出不同答案時以 DBM 為準。
--
-- 結果寫在事件記錄上：rec.ident = { name, spell, icon, source = "dbm"/"mrt"/… }（全是明文）。
-- 用到的地方：上一場紀錄記得住名稱、一般分頁列得出名稱、「在時間軸上隱藏」某個技能。
--
-- 外部來源（Sources.lua）也靠這裡的配對：DBM 的計時配到哪一條暴雪事件、MRT 的哪一次施放已經
-- 有暴雪的那條了。配對只要「辨識」開著、或目前場景用的就是那個來源就跑；辨識設定（db.identify）只管
-- 要不要把名稱補到暴雪事件上。DBM 的回呼只在 Sources/DBM.lua 掛一次，配對交給 I.OfferDBM。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local MD = ns.MRTData

ns.Identify = {}
local I = ns.Identify

local SAME_FRAME   = 0.05    -- 秒：DBM 回呼與事件「同一刻」的容許差
local DUR_TOL      = 0.25    -- 秒：時長的容許差（DBM 可能已經套過變異量）
local PENDING_LIFE = 1.0
local TOLERANCE    = 3.0     -- MRT 對時：最多差幾秒
local AMBIGUOUS    = 0.75    -- 前兩名差不到這麼多就不猜

local pending = {}           -- DBM 先到的
local fight                  -- { id, difficulty, start, variant, claimed = { [mrtEventIndex] = true }, events }

local function Settings()
    return ns.db and ns.db.identify
end

-- 名稱的可信度：數字小的蓋過數字大的，一樣的不重複蓋（先到先贏）。
-- 首領模組明講是哪個技能的（DBM／BigWigs）> EXBoss 的對應 > MRT 照時間猜的
local IDENT_RANK = { dbm = 1, bigwigs = 1, exboss = 2, mrt = 3 }

local function Assign(rec, ident)
    local cur = rec.ident
    if cur and (IDENT_RANK[cur.source] or 3) <= (IDENT_RANK[ident.source] or 3) then return end
    local first = cur == nil
    rec.ident = ident
    -- 第一次認出來才通知錨點（Scheduler 照順序數第幾次施放，同一條不能數兩次）
    if first then ns.Fire("TimelineIdentified", rec) end
    ns.Fire("TimelineChanged")
end

-- 外部來源認出了這條暴雪事件（Sources.lua）：照同一套覆蓋規則補名稱
function I.Offer(rec, ident)
    if rec and rec.kind == "blizzard" and ident and ident.name then Assign(rec, ident) end
end

------------------------------------------------------------
-- DBM：同一幀＋時長一樣 ⇒ 同一條
------------------------------------------------------------
local function Matches(rec, p)
    return rec.kind == "blizzard" and math.abs(rec.added - p.t) <= SAME_FRAME
        and rec.duration and p.timer and math.abs(rec.duration - p.timer) <= DUR_TOL
end

-- 配上了：記下「這條暴雪事件已經有 DBM 的計時」（同一條不配兩次）、
-- 外部記錄記住對到哪條（合併用），辨識開著才補名稱
local function Link(rec, p)
    rec.dbmPaired = true
    if p.dbmID and ns.Sources then ns.Sources.SetNative("dbm", p.dbmID, rec.id) end
    local s = Settings()
    if p.ident and s and s.dbm then Assign(rec, p.ident) end
end

-- Sources/DBM.lua 收到 DBM_TimerBegin 時叫
--   p = { t = GetTime(), timer = 明文時長, ident = { name, spell, icon, source = "dbm" } 或 nil,
--         dbmID = 外部記錄的 id（DBM 轉接器在跑、而且收了這筆才有）}
function I.OfferDBM(p)
    local s = Settings()
    if not p.dbmID and not (p.ident and s and s.dbm) then return end
    if not p.timer then return end
    -- 事件已經先進來了：直接認領
    for _, rec in ns.Events.Iterate() do
        if not rec.dbmPaired and Matches(rec, p) then
            Link(rec, p)
            return
        end
    end
    local now = p.t
    for i = #pending, 1, -1 do
        if now - pending[i].t > PENDING_LIFE then table.remove(pending, i) end
    end
    pending[#pending + 1] = p
end

function I.DBMHooked()
    return ns.SourceDBM ~= nil and ns.SourceDBM.Hooked() or false
end

------------------------------------------------------------
-- MRT 對時
------------------------------------------------------------
local function MatchMRT(rec)
    if not fight or not fight.events then return end
    local rem = S.PlainNumber(S.SafeCall(C_EncounterTimeline.GetEventTimeRemaining, rec.id)) or rec.duration
    if not rem then return end
    local due = GetTime() - fight.start + rem
    -- 最近的一個；再找「不同技能」裡最近的一個，兩者太接近就不猜
    local best, bestD
    for i, ev in ipairs(fight.events) do
        if not fight.claimed[i] then
            local d = math.abs(ev.t - due)
            if d <= TOLERANCE and (not bestD or d < bestD) then best, bestD = i, d end
        end
    end
    if not best then return end
    local bestSpell = fight.events[best].spell
    for i, ev in ipairs(fight.events) do
        if not fight.claimed[i] and ev.spell ~= bestSpell and math.abs(ev.t - due) - bestD < AMBIGUOUS then
            return
        end
    end
    fight.claimed[best] = true
    local ev = fight.events[best]
    -- MRT 來源：這一次已經有暴雪的那條了，預測改成跟著它（Sources/MRT.lua）
    ns.Fire("MRTClaimed", best, rec, GetTime() + rem)
    local s = Settings()
    if not (s and s.mrt) then return end
    if not ev.name then ev.name, ev.icon = MD.SpellInfo(ev.spell) end
    if not ev.name then return end
    Assign(rec, { name = ev.name, spell = ev.spell, icon = ev.icon, source = "mrt" })
end

ns.RegisterCallback("TimelineEventAdded", "identify", function(rec)
    if rec.kind ~= "blizzard" then return end
    -- DBM 先到的
    for i, p in ipairs(pending) do
        if Matches(rec, p) then
            table.remove(pending, i)
            Link(rec, p)
            return
        end
    end
    local s = Settings()
    if (s and s.mrt) or (ns.Sources and ns.Sources.UsedHere("mrt")) then MatchMRT(rec) end
end)

-- 這一場（MRT 來源要拿 events／claimed／start）
function I.Fight()
    return fight
end

------------------------------------------------------------
-- 首領戰開始／結束
------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ENCOUNTER_START")
frame:RegisterEvent("ENCOUNTER_END")
frame:SetScript("OnEvent", function(_, event, a1, _, a3)
    if event == "ENCOUNTER_START" then
        -- 只拿難度對得上的那份來猜：英雄的節奏拿去套傳奇，猜錯比不猜糟
        local variant
        for _, v in ipairs(MD.Variants(a1)) do
            if v.difficulty == a3 then variant = v.index break end
        end
        fight = {
            id = a1, difficulty = a3, start = GetTime(), claimed = {},
            events = variant and MD.Events(a1, variant) or nil,
        }
        wipe(pending)
        ns.Fire("FightStarted", fight)
    else
        fight = nil
        ns.Fire("FightEnded")
    end
end)
