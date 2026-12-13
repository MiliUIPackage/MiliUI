------------------------------------------------------------
-- 法術 → 格子的索引，與「這次 SPELL_UPDATE_COOLDOWN 只要重算哪幾格」的判斷
--
--   ns.SpellIndex.Rebuild()               照現在認領／放好的格子重建。目錄變了（CatalogChanged）當場叫一次；
--                                         Bars 每輪排版結尾只在「認領變了（Bars.claimsChanged）或 SI.dirty」時叫
--   ns.SpellIndex.dirty                   索引的輸入在認領之外變了 ⇒ 下一輪排版結尾要重建。設的地方（寫入出口）：
--                                         Catalog 重建目錄（C.info 整張換新：覆寫法術不在目錄簽章裡，
--                                         簽章沒變也可能換了）、Catalog.Adopt 收養、自訂法術的 overrideID 換了
--                                         （Modules/Custom.lua 的 UpdateSpell）。Rebuild 清掉；重建完 Fire("SpellIndexRebuilt")
--   ns.SpellIndex.Lookup(spellID)         → { { owner, rec, key }, … }（沒有回共用的空表，唯讀）
--   ns.SpellIndex.Build(sources)          純函式：sources = { { ids = { … }, owner, rec, key }, … } → 索引表
--   ns.SpellIndex.Classify(lookup, isSecret, spellID, baseSpellID, category, startRecoveryCategory, itemID)
--                                         純函式：nil ＝ 全掃；否則回這次事件命中的 entry 清單
--   ns.SpellIndex.ClassifyGCD(lookup, isSecret, spellID, baseSpellID, category, startRecoveryCategory, itemID)
--                                         純函式：「GCD 開始」的精準分類（效能修整 E3 #8）。只有 startRecoveryCategory
--                                         有值、spellID 是明文數字、category／itemID 都是 nil 才回清單（可以是空的），其餘 nil
--   ns.SpellIndex.NewBatch() / Add(batch, …) / Take(batch)
--                                         同一幀多次事件合併：任何一次是「全掃」就全掃，否則收集命中的格子；
--                                         Take 回 all, entries, gcd（gcd ＝ 這一批有 GCD 開始，全掃時恆 false）
--   ns.SpellIndex.Subscribe(fn, wants)    SPELL_UPDATE_COOLDOWN 的消費者（Decorate、Custom）。事件處理器只有這裡一支：
--                                         分類只跑一次、合併、延一幀，之後 fn(all, entries, gcd) 逐一交出（逐項隔離）。
--                                         wants() 回 false 的消費者沒事做；**全部都沒事做時連分類與 Defer 都不排**
--   ns.SpellIndex.GCD_PRECISE             true ＝ GCD 開始的事件走 ClassifyGCD（命中的格整套重算＋其餘隱藏 GCD 的格只重算
--                                         GCD 轉圈，見 Core/Decorate.lua）；false ＝ 回到「帶 GCD 類別一律全掃」
--
-- 只收「認領中／放在條上」的：暴雪 item 收 Catalog 的 spellID 與 overrideSpellID，自訂法術收
-- rec.spellID 與 rec.overrideID。key 一律是明文數字（秘密值不進來，Catalog／Custom 讀的時候已過 Plain）。
--
-- 事件參數（warcraft.wiki.gg：11.1.5 加 spellID／baseSpellID／category／startRecoveryCategory，12.1 加 itemID；
-- spellID 是 nil ＝ 全部冷卻都要更新）。暴雪自己的檢視器對 category（共用冷卻）、startRecoveryCategory
-- （GCD 開始 ⇒ 每一格都刷新計時）、itemID（物品）都另外比對 ⇒ 這三個任一有值、或 spellID 讀不懂（nil／秘密／
-- 不是數字）、或索引裡查不到，一律全掃。**「讀不懂就全掃」是安全退路**：參數形狀沒有實機驗過（README 待實機驗證）。
------------------------------------------------------------
local _, ns = ...

ns.SpellIndex = {}
local SI = ns.SpellIndex

local EMPTY = setmetatable({}, { __newindex = function() error("SpellIndex: EMPTY is read-only", 2) end })
SI.EMPTY = EMPTY

local index = {}
SI.dirty = true                 -- 見檔頭；開機第一輪一定建
SI.rebuilds = 0
SI.precise, SI.full = 0, 0      -- 合併後的批次各走了幾次（debug）
SI.gcd = 0                      -- 精準的批次裡有幾次帶「GCD 開始」（/mcdm perf）
-- 事件參數形狀沒實機驗過（README 待實機驗證 276）：關掉 ⇒ 帶 startRecoveryCategory 的事件照舊全掃
SI.GCD_PRECISE = true

------------------------------------------------------------
-- 純函式
------------------------------------------------------------
function SI.Build(sources)
    local out = {}
    for _, s in ipairs(sources or {}) do
        local entry = { owner = s.owner, rec = s.rec, key = s.key }
        local seen = {}
        for _, id in ipairs(s.ids or {}) do
            if type(id) == "number" and not seen[id] then
                seen[id] = true
                local list = out[id]
                if not list then list = {}; out[id] = list end
                list[#list + 1] = entry
            end
        end
    end
    return out
end

-- spellID（＋不同的 baseSpellID）在索引裡命中的 entry，去重
local function Collect(lookup, spellID, baseSpellID)
    local hits, seen = {}, {}
    local function take(id)
        if type(id) ~= "number" then return end
        for _, e in ipairs(lookup(id) or EMPTY) do
            if not seen[e] then
                seen[e] = true
                hits[#hits + 1] = e
            end
        end
    end
    take(spellID)
    if baseSpellID ~= spellID then take(baseSpellID) end
    return hits
end

-- lookup(id) → 清單（沒有回空表或 nil）；isSecret(v) → 布林
function SI.Classify(lookup, isSecret, spellID, baseSpellID, category, startRecoveryCategory, itemID)
    -- 秘密值連跟 nil 比都會拋錯：每個參數先問是不是秘密值
    if isSecret(spellID) or isSecret(baseSpellID) or isSecret(category)
        or isSecret(startRecoveryCategory) or isSecret(itemID) then
        return nil
    end
    if type(spellID) ~= "number" then return nil end
    if category ~= nil or startRecoveryCategory ~= nil or itemID ~= nil then return nil end
    local hits = Collect(lookup, spellID, baseSpellID)
    if #hits == 0 then return nil end
    return hits
end

-- GCD 開始（startRecoveryCategory 有值）：暴雪自己的檢視器會刷新每一格的 GCD 轉圈，但 GCD 不影響「在不在冷卻」
-- （冷卻狀態、就緒時一直亮都是 isActive and not isOnGCD）⇒ 命中的格整套重算、其餘只要重算 GCD 轉圈。
-- 查不到也回空清單（施放沒追蹤的法術：只有 GCD 轉圈要動）。共用冷卻（category）、物品（itemID）照舊 nil ＝ 全掃
function SI.ClassifyGCD(lookup, isSecret, spellID, baseSpellID, category, startRecoveryCategory, itemID)
    if isSecret(spellID) or isSecret(baseSpellID) or isSecret(category)
        or isSecret(startRecoveryCategory) or isSecret(itemID) then
        return nil
    end
    if type(spellID) ~= "number" then return nil end
    if startRecoveryCategory == nil or category ~= nil or itemID ~= nil then return nil end
    return Collect(lookup, spellID, baseSpellID)
end

function SI.NewBatch()
    return { all = false, entries = {}, n = 0, gcd = false }
end

function SI.Add(batch, lookup, isSecret, ...)
    if batch.all then return end
    local hits = SI.Classify(lookup, isSecret, ...)
    if not hits and SI.GCD_PRECISE then
        hits = SI.ClassifyGCD(lookup, isSecret, ...)
        if hits then batch.gcd = true end
    end
    if not hits then
        batch.all, batch.gcd = true, false
        batch.entries, batch.n = {}, 0
        return
    end
    for _, e in ipairs(hits) do
        if not batch.entries[e] then
            batch.entries[e] = true
            batch.n = batch.n + 1
        end
    end
end

-- 取出並清空：回 all, entries（set：entry → true）, gcd
function SI.Take(batch)
    local all, entries, gcd = batch.all, batch.entries, batch.gcd
    batch.all, batch.entries, batch.n, batch.gcd = false, {}, 0, false
    return all, entries, gcd and not all
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
function SI.Lookup(spellID)
    if type(spellID) ~= "number" then return EMPTY end
    return index[spellID] or EMPTY
end

function SI.Rebuild()
    SI.dirty = false
    local sources = {}
    local p = ns.profile
    local B, C = ns.Bars, ns.Catalog
    if B and B.ForEachClaimed and C and C.Info and type(p) == "table" and type(p.bars) == "table" then
        for key in pairs(p.bars) do
            B.ForEachClaimed(key, function(item, rec)
                local info = C.Info(rec.cooldownID)
                if info then
                    sources[#sources + 1] = { ids = { info.spellID, info.overrideSpellID }, owner = item, rec = rec, key = key }
                end
            end)
        end
    end
    if ns.Custom and ns.Custom.ForEachPlaced then
        ns.Custom.ForEachPlaced(function(f, rec, key)
            if rec.kind == "spell" then
                sources[#sources + 1] = { ids = { rec.spellID, rec.overrideID }, owner = f, rec = rec, key = key }
            end
        end)
    end
    index = SI.Build(sources)
    SI.rebuilds = SI.rebuilds + 1
    -- 畫在格子上的東西（Modules/ProcDeck.lua 的 overlay）：rec 可能換了，要重找
    if ns.Fire then ns.Fire("SpellIndexRebuilt") end
end

function SI.Count()
    local n = 0
    for _ in pairs(index) do n = n + 1 end
    return n
end

------------------------------------------------------------
-- SPELL_UPDATE_COOLDOWN：唯一的事件處理器（效能修整 E3 #8）
--
-- 以前 Decorate 與 Custom 各註冊一支、各 Classify 一次（各配置 hits／seen／閉包）。現在這裡分類一次、合併到
-- 共用批次、延一幀（ns.Defer）交給每個消費者：
--   Decorate  暴雪 item：全掃只走 Decorate.cdWork（開了隱藏 GCD／冷卻狀態／就緒時一直亮的格）。GCD 開始：命中的格
--             整套重算，其餘隱藏 GCD 的格只重算 GCD 轉圈（暴雪每次 GCD 對每一格 SetCooldown，冷卻狀態與就緒發光
--             另有 SetCooldown 後掛勾補算）
--   Custom    自訂法術／物品：entries 裡挑 rec.custom 標髒；全掃與 GCD 開始全標（自訂框沒有那個後掛勾當安全網）。
--             它在這一輪直接 Flush（已經是事件的下一幀，再 Defer 會多晚一幀）
-- 每個消費者的 wants() 都回 false（沒有要做的格）⇒ 事件來了直接走，連分類都不做
------------------------------------------------------------
local subs = {}
local cdBatch = SI.NewBatch()
local cdArmed = false

function SI.Subscribe(fn, wants)
    subs[#subs + 1] = { fn = fn, wants = wants }
end

local function AnyWants()
    for i = 1, #subs do
        local w = subs[i].wants
        if not w or w() then return true end
    end
    return false
end
SI.AnyWants = AnyWants                    -- 測試用

local function Dispatch()
    cdArmed = false
    local all, entries, gcd = SI.Take(cdBatch)
    if all then
        SI.full = SI.full + 1
    else
        SI.precise = SI.precise + 1
        if gcd then SI.gcd = SI.gcd + 1 end
    end
    local report = ns.ReportError or geterrorhandler
    for i = 1, #subs do
        xpcall(subs[i].fn, report, all, entries, gcd)
    end
end
SI.Dispatch = Dispatch                    -- 測試用

function SI.OnCooldownEvent(...)
    if not AnyWants() then return end
    SI.Add(cdBatch, SI.Lookup, ns.IsSecret, ...)
    if cdArmed then return end
    cdArmed = true
    ns.Defer(Dispatch)
end

if ns.Events and ns.Events.Register then
    ns.Events.Register("SPELL_UPDATE_COOLDOWN", "spellindex", function(...) SI.OnCooldownEvent(...) end)
end

------------------------------------------------------------
-- 充能技能自帶的短冷卻：GetSpellCooldown 的「isActive 且不是 isOnGCD」到底是「0 充能」還是「兩次施放的間隔」
--
-- 不佔 GCD 的充能技能兩次施放之間有自己的一小段冷卻（閃光術 0.5 秒，資料表 SpellCooldowns.RecoveryTime；
-- GetSpellBaseCooldown 回這個毫秒數，靜態明文）。這段時間內旗標跟「0 充能」一模一樣、充能數戰鬥中又是秘密值；
-- 它轉完也沒有任何事件 ⇒ 照旗標畫的去飽和／轉圈／冷卻狀態會停在「冷卻中」到下一次刷新（2026-12-13 奧法閃光術回報）。
--
--   ns.ShortCD.Length(id)              → 這招的短冷卻秒數；沒有／讀不到／長得不像間隔（> MAX 毫秒：天賦才給充能的技能，
--                                        底下記的是沒充能時的冷卻）⇒ nil
--   ns.ShortCD.Real(id, active, gcd)   兩個旗標（明文布林）→ true 真的在冷卻（0 充能）｜false 沒有｜nil 這一小段內判不出來
--                                        （到期會自己再判一次並通知）。沒有短冷卻／不是充能技能 ⇒ 就是 active and not gcd
--   ns.ShortCD.RealNow(id)             自己讀旗標版；旗標讀不到 ⇒ nil
--   ns.ShortCD.OnSettle(fn)            短冷卻那一小段過完（判斷可能變了）⇒ fn(id)，消費者照現況重畫
--
-- 判法（由準到不準）：
--   1. 充能數讀得到明文（脫戰）：直接看是不是 0
--   2. 旗標不成立 ⇒ 沒在冷卻；順手記下「回充有沒有在跑」（GetSpellCharges 的 isActive，明文）＝ 下一次施放**之前**的狀態
--   3. 旗標剛成立（這一小段內）：
--        施放前回充沒在跑（滿的）          ⇒ 用掉一層還有剩 ⇒ 是間隔
--        施放前在回充、上限 2 層           ⇒ 原本剩 1 層 ⇒ 現在 0 充能
--        其餘（上限 3 層以上、第一次看到） ⇒ 看 isOnGCD 欄位在不在（SCFieldGuess，實機歸納）；再讀不到才是 nil
--   4. 旗標成立超過「短冷卻＋PAD」⇒ 間隔早就過了 ⇒ 0 充能
--   「施放前」只認上一幀以前記的（SCIdle）：施放那一幀充能資料可能比冷卻旗標早更新
--   間隔一結束就再施放（計時器還沒對到）：UNIT_SPELLCAST_SUCCEEDED 把這一小段重新起算（那時一定在回充 ⇒ 照 3 重判）
-- 取樣點：消費者每次判斷、SPELL_UPDATE_CHARGES（看過的法術全對一次，「施放前的狀態」才不會過期）、到期計時器
------------------------------------------------------------
local SC = { MAX = 3000, PAD = 0.1 }
ns.ShortCD = SC
local scState = {}              -- spellID → { since, guess, idle }
local scSettle = {}
SC.state = scState              -- 測試／除錯用

-- 記下「回充有沒有在跑」。同一幀裡先後寫的只算最後一次、而且保留上一幀的值（prev）：施放那一幀充能資料可能比
-- 冷卻旗標早更新（先看到「回充開始跑」、同一幀稍後旗標才成立）——那一筆是施放**之後**的，不能拿來當施放前
local function SCIdle(st, run, now)
    if st.idleAt ~= now then
        st.prev = st.idle
        st.idleAt = now
    end
    st.idle = run
end

local function SCPlain(v)
    if v == nil or ns.IsSecret(v) then return nil end
    local can = _G.canaccessvalue
    if can and not can(v) then return nil end
    return v
end

function SC.Length(id)
    if type(id) ~= "number" or type(GetSpellBaseCooldown) ~= "function" then return nil end
    local ok, ms = pcall(GetSpellBaseCooldown, id)
    ms = ok and SCPlain(ms) or nil
    if type(ms) ~= "number" or ms <= 0 or ms > SC.MAX then return nil end
    return ms / 1000
end

function SC.OnSettle(fn)
    scSettle[#scSettle + 1] = fn
end

local function SCSettle(id)
    if ns.released then return end
    SC.RealNow(id)                                  -- 對一次（間隔過了 ⇒ 旗標不成立 ⇒ 清掉這一小段）
    local report = ns.ReportError or geterrorhandler
    for i = 1, #scSettle do
        xpcall(scSettle[i], report, id)
    end
end
SC.Settle = SCSettle                                -- 測試用

-- 判不出來時的最後一招：GetSpellCooldown 的 isOnGCD **有沒有這個欄位**。
-- 實機 2026-12-13（/mcdm shortcd；奧法閃光術脫戰、武僧翻滾 3 層戰鬥中）：還有充能、在兩次施放的間隔裡 ⇒ 欄位不在（nil）；
-- 0 充能 ⇒ 明文 false。推定：冷卻來自充能類別（回充）時引擎才填這個欄位，技能自己的冷卻不填（惡魔暴君真冷卻中也是 nil）。
-- 只看過兩招、文件沒寫 ⇒ **只在其他判法都答不出來時用**，到期的計時器照樣會再判一次
-- → true 0 充能｜false 是間隔｜nil 讀不到
local function SCFieldGuess(id)
    if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
    if not ok or type(cd) ~= "table" then return nil end
    local v = cd.isOnGCD
    if ns.IsSecret(v) then return nil end
    if v == nil then return false end
    if v == false then return true end
    return nil
end

local SCReal
function SC.Real(id, active, gcd)
    local v = SCReal(id, active, gcd)
    if SC.tracing then SC.TraceLine(("    判斷 id=%s active=%s gcd=%s → %s"):format(tostring(id), tostring(active), tostring(gcd), tostring(v))) end
    return v
end

SCReal = function(id, active, gcd)
    if type(active) ~= "boolean" or type(gcd) ~= "boolean" then return nil end
    local a = active and not gcd
    local len = SC.Length(id)
    if not len then return a end
    local okI, info = pcall(C_Spell.GetSpellCharges, id)
    if not okI or type(info) ~= "table" then return a end           -- 不是充能技能
    local max = SCPlain(info.maxCharges)
    if type(max) == "number" and max <= 1 then return a end         -- 天賦沒點第二層
    local run = SCPlain(info.isActive)
    local st = scState[id]
    if not st then st = {}; scState[id] = st end
    local cur = SCPlain(info.currentCharges)
    local now = GetTime()
    if type(cur) == "number" then                                   -- 1. 明文充能數
        st.since, st.guess = nil, nil
        if type(max) == "number" then SCIdle(st, cur < max, now) elseif type(run) == "boolean" then SCIdle(st, run, now) end
        return a and cur <= 0
    end
    if not a then                                                   -- 2.
        st.since, st.guess = nil, nil
        if type(run) == "boolean" then SCIdle(st, run, now) end
        return false
    end
    if not st.since then                                            -- 3. 剛成立
        st.since = now
        local before = st.idle                                      -- 施放前：這一幀才寫的不算，用上一幀的
        if st.idleAt == now then before = st.prev end
        if before == false then st.guess = false
        elseif before == true and max == 2 then st.guess = true
        else st.guess = SCFieldGuess(id) end
        SCIdle(st, true, now)                                       -- 從現在起一定在回充
        if C_Timer and C_Timer.After then
            C_Timer.After(len + SC.PAD, function() SCSettle(id) end)
        end
    end
    if now - st.since >= len + SC.PAD - 0.01 then return true end   -- 4.
    return st.guess
end

function SC.RealNow(id)
    if type(id) ~= "number" or not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
    if not ok or type(cd) ~= "table" then return nil end
    local active = SCPlain(cd.isActive)
    local gcd = cd.isOnGCD
    if gcd == nil then gcd = false else gcd = SCPlain(gcd) end       -- 不在 GCD 時暴雪不給這個欄位（見 Decorate 的 GCDOf）
    return SC.Real(id, active, gcd)
end

-- 施放成功：還在上一段間隔裡（計時器沒對到）⇒ 重新起算。(unit, castGUID, spellID)／(unit, spellID) 兩種形狀
function SC.OnCast(_, a2, a3)
    local id = a3
    if type(a2) == "number" then id = a2 end
    id = SCPlain(id)
    local st = type(id) == "number" and scState[id] or nil
    if st and st.since then st.since, st.guess = nil, nil end
end

local scArmed = false
local function SCSample()
    scArmed = false
    if ns.released then return end
    for id in pairs(scState) do SC.RealNow(id) end
end

-- 當場對一次、下一幀再對一次（事件當下充能資料可能還沒更新）
function SC.OnCharges()
    if next(scState) == nil then return end
    SCSample()
    if scArmed or not ns.Defer then return end
    scArmed = true
    ns.Defer(SCSample)
end

if ns.Events and ns.Events.Register then
    ns.Events.Register("SPELL_UPDATE_CHARGES", "shortcd", SC.OnCharges)
    ns.Events.Register("UNIT_SPELLCAST_SUCCEEDED", "shortcd", SC.OnCast, "player")
end

------------------------------------------------------------
-- /mcdm shortcd：量「施放那一刻各個訊號的先後順序」（開發用字串，不進語系檔）
--
-- 打一次開始錄、再打一次停下來看。錄的時候每個相關事件（SPELL_UPDATE_COOLDOWN／SPELL_UPDATE_CHARGES／
-- UNIT_SPELLCAST_SUCCEEDED）當下、以及之後連續三幀，對每個「有短冷卻的充能法術」各記一行現況：
-- 冷卻旗標、回充旗標、充能數讀不讀得到、暴雪那一格說的「充能在手」、ShortCD 自己記的狀態。**只讀不寫**（不叫 SC.Real，
-- 免得量測改變被量的東西）；消費者叫 SC.Real 的結果另外記「判斷」行。
-- 要回答的問題：(1) 充能資料與冷卻旗標是不是同一幀更新；(2) 暴雪旗標在施放當下準不準、晚幾幀；(3) 上限 3 層以上判不判得出來
------------------------------------------------------------
local TRACE_MAX = 600
local traceIDs = {}
local traceFrames = 0

local function TShow(v)
    if v == nil then return "nil" end
    if ns.IsSecret(v) then return "秘密" end
    return tostring(v)
end

function SC.TraceLine(text)
    local t = SC.tracing
    if not t then return end
    if #t >= TRACE_MAX then return end
    t[#t + 1] = text
    if #t == TRACE_MAX then t[#t + 1] = "（滿了，後面不記）" end
end

local function TraceBlizz(id)
    local SIx, D = ns.SpellIndex, ns.Decorate
    if not (SIx and SIx.Lookup and D and D.ChargesInHand) then return "—" end
    local list = SIx.Lookup(id)
    for i = 1, #list do
        local e = list[i]
        if e.rec and not e.rec.custom and type(e.owner) == "table" then
            local v = D.ChargesInHand(e.owner)
            if v == nil then return "讀不到" end
            return v and "在手" or "沒有"
        end
    end
    return "—"
end

local function TraceSnap(tag)
    if not SC.tracing then return end
    for id in pairs(scState) do traceIDs[id] = true end
    local any = false
    for id in pairs(traceIDs) do
        any = true
        local okC, cd = pcall(C_Spell.GetSpellCooldown, id)
        local okI, info = pcall(C_Spell.GetSpellCharges, id)
        cd = okC and type(cd) == "table" and cd or {}
        info = okI and type(info) == "table" and info or {}
        local st = scState[id] or {}
        SC.TraceLine(("%.3f %s｜id=%d 冷卻 active=%s gcd=%s｜回充=%s 層數=%s/%s｜暴雪格=%s｜ShortCD since=%s guess=%s idle=%s prev=%s"):format(
            GetTime(), tag, id, TShow(cd.isActive), TShow(cd.isOnGCD), TShow(info.isActive), TShow(info.currentCharges),
            TShow(info.maxCharges), TraceBlizz(id), st.since and ("%.3f"):format(st.since) or "nil", tostring(st.guess),
            tostring(st.idle), tostring(st.prev)))
    end
    if not any then SC.TraceLine(("%.3f %s｜（還沒看到有短冷卻的充能法術）"):format(GetTime(), tag)) end
end

local function TraceFollow()
    if not SC.tracing or traceFrames <= 0 then traceFrames = 0 return end
    TraceSnap("  下一幀")
    traceFrames = traceFrames - 1
    if traceFrames > 0 then C_Timer.After(0, TraceFollow) end
end

local function TraceEvent(tag)
    TraceSnap(tag)
    local was = traceFrames
    traceFrames = 3
    if was <= 0 and C_Timer and C_Timer.After then C_Timer.After(0, TraceFollow) end
end

-- → true 開始錄｜false 停了（SC.TraceLines() 拿結果）
function SC.TraceToggle()
    local E = ns.Events
    if SC.tracing then
        SC.traceDone = SC.tracing
        SC.tracing = nil
        if E and E.Unregister then
            E.Unregister("SPELL_UPDATE_COOLDOWN", "shortcd_trace")
            E.Unregister("SPELL_UPDATE_CHARGES", "shortcd_trace")
            E.Unregister("UNIT_SPELLCAST_SUCCEEDED", "shortcd_trace")
        end
        return false
    end
    SC.tracing = {}
    for id in pairs(traceIDs) do traceIDs[id] = nil end
    traceFrames = 0
    SC.TraceLine(("[米利冷卻 shortcd] 開始 %.3f"):format(GetTime()))
    TraceSnap("起點")
    if E and E.Register then
        E.Register("SPELL_UPDATE_COOLDOWN", "shortcd_trace", function(spellID)
            TraceEvent("SPELL_UPDATE_COOLDOWN(" .. TShow(spellID) .. ")")
        end)
        E.Register("SPELL_UPDATE_CHARGES", "shortcd_trace", function() TraceEvent("SPELL_UPDATE_CHARGES") end)
        E.Register("UNIT_SPELLCAST_SUCCEEDED", "shortcd_trace", function(_, a2, a3)
            local id = a3
            if type(a2) == "number" then id = a2 end
            id = SCPlain(id)
            -- 施放的是有短冷卻的充能法術 ⇒ 收進要記的清單（自訂法術還沒問過 ShortCD 時也看得到）
            if type(id) == "number" and SC.Length(id) then
                local ok, info = pcall(C_Spell.GetSpellCharges, id)
                if ok and type(info) == "table" then traceIDs[id] = true end
            end
            TraceEvent("UNIT_SPELLCAST_SUCCEEDED(" .. TShow(id) .. ")")
        end, "player")
    end
    return true
end

function SC.TraceLines()
    return SC.tracing or SC.traceDone or { "[米利冷卻 shortcd] 還沒錄過：打 /mcdm shortcd 開始" }
end
