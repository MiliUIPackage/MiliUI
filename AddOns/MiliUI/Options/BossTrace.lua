------------------------------------------------------------
-- 首領戰記錄器（/miliui trace）
--
-- 卡頓記錄器（LagWatch）回答「剛剛那一下是誰」，但只留在記憶體、只抄前五名、
-- 門檻是 250 毫秒的大頓。這台是給「某個首領的某一招會卡，而且沒幾次機會打」
-- 用的：整場首領戰從頭錄到尾，寫進存檔，打完 /reload 就能離線讀。
--
-- 兩層資料：
--
--   標準（勾了就有，不用動 CVar）
--     每一幀    幀時間、插件合計（C_AddOnProfiler 的 LastTime）
--     每一秒    每個插件那一秒的合計、那一秒收到的事件與次數
--     慢的幀    全部插件的逐幀帳單、前後兩幀的事件、GC 掉了多少
--     整場      LUA_WARNING 每一則的時間點、ADDON_ACTION_BLOCKED／FORBIDDEN
--               （BugGrabber 把這兩個吃掉了）、暴雪自己的效能警告
--               （CheckForPerformanceMessage）、各插件首領戰平均／尖峰／超時幀數
--
--   深度（要 scriptProfile CVar ＋ /reload；12.0.7 把這組 API 加回來了）
--     函式級    GetFunctionCPUUsage：每個框的 script 處理函式（OnEvent、OnUpdate…）
--               與插件放在全域表裡的函式，每 0.25 秒一格的耗時與呼叫次數
--     事件級    GetEventCPUUsage：每種事件整場花了多久
--     scriptProfile 本身有成本（每次函式呼叫都計時），所以是另外開的。
--     看不到的：檔案區域函式（local function）只會算在呼叫它的處理函式裡，
--     C_Timer 的 callback 與 hooksecurefunc 的掛勾沒有進入點可查。
--     補洞：插件把自己的私有命名空間交給 MiliUITraceProbe.AddRoot(名字, ns)，裡面的函式
--     就進名冊；掛勾的包裝函式逐顆交給 MiliUITraceProbe.AddFunc(fn, 標籤)。
--     計時器的 callback：錄的時候掛著 C_Timer.After／NewTimer／NewTicker 的後置勾，插件排進去的
--     callback 逐顆登記，標籤是「timer@檔案:行號」（見「計時器回呼」那一節）。
--
-- 成本紀律：
--   沒在錄的時候只聽 ENCOUNTER_START／END，零成本。
--   錄的時候每幀大約七十次免費查表＋一次全事件計數；深度模式另外每幀查幾百個函式。
--   每幀量自己花了多久，超過預算就把深度掃描砍半、再不行就整場關掉深度。
--   任何一處報錯就整台停到下次 /reload —— 記錄器不能自己變成首領戰裡的錯誤來源。
--
-- 資料在 MiliUI_DB.perf.trace.runs（新的在後面，最多六場）。場次一開始就掛進存檔、
-- 每秒補寫，所以中途斷線或 /reload 也留得住已經錄到的部分。
------------------------------------------------------------
local _, ns = ...

local T = {}
ns.BossTrace = T

-- 慢幀門檻。原本是 33 毫秒／8 毫秒，但團本的基準就是 40fps 上下：兩成的幀都算慢幀，
-- 五百筆的額度三分鐘用完，後半場的尖峰全沒錄到（2026-12-04 六場實測）。
local SLOW_FRAME_MS  = 50       -- 低於 20fps 的幀
local SLOW_ADDON_MS  = 15       -- 或插件合計吃掉一整幀（60fps）
local SLOW_GC_KB     = 8192     -- 或這一幀回收掉 8MB 以上（回收幀一律留帳單）
local MAX_SLOW       = 800      -- 一場最多留幾筆慢幀；超過之後只收更嚴重的
local MAX_SLOW_HARD  = 1500
local MAX_RUNS       = 6
local MAX_SECONDS    = 1200     -- 二十分鐘還沒結束就自己收（忘了 stop 的手動場次）
local BILL_MIN_MS    = 0.05
local SEC_ADDON_MIN  = 0.3      -- 每秒合計低於這個的插件不寫，省存檔
local SELF_BUDGET_MS = 1.2      -- 記錄器自己每幀平均可以花多少

-- 深度模式
local SCRIPTS = { "OnEvent", "OnUpdate", "OnShow", "OnHide", "OnAttributeChanged",
                  "OnSizeChanged", "OnValueChanged", "OnCooldownDone" }
local MAX_FUNCS      = 40000
local MAX_NODES      = 400000
local MAX_HOT        = 600
local HOT_PROMOTE_MS = 0.05
local BUCKET_SEC     = 0.25
local BUCKET_MIN_MS  = 0.2
local FN_TOP         = 200
local SLOW_EVENTS    = 60       -- 慢幀留幾種事件。原本 20：照次數排，被截掉的正好是只來一次、最能指認觸發點的那幾種
local TIMER_PER_SITE = 8        -- 一場裡同一個呼叫點最多登記幾顆 callback（每次都新建的匿名函式會一直來）
local TIMER_PER_RUN  = 2000     -- 一場最多登記幾顆
local TIMER_PER_SEC  = 40       -- 每秒最多為「新面孔」取幾次呼叫點（debugstack 不是免費的；也免得一個熱點把額度吃光）
local TICKER_MAX     = 600      -- NewTicker 的 callback 不分場次都收（數量少、會一直跑），總數上限

local driver   = CreateFrame("Frame")   -- OnUpdate：只在錄的時候顯示
local listener = CreateFrame("Frame")   -- RegisterAllEvents：只在錄的時候註冊
local control  = CreateFrame("Frame")   -- 常駐，只聽進出首領戰
local builder  = CreateFrame("Frame")   -- 深度模式的函式名冊，戰鬥外分批建
driver:Hide()
builder:Hide()

local dead                              -- 報過錯就整台停擺
local E                                 -- Enum.AddOnProfilerMetric
local run                               -- 正在錄的場次（同時掛在存檔裡）
local runStart, secStart, secIndex = 0, 0, 0
local folders, nFolders = {}, 0
local accum, last = {}, {}              -- 每插件：這一秒合計／上一幀
local frameMs, frameAddon = {}, {}      -- 這一秒的逐幀數字
local evCur, evPrev, evSec = {}, {}, {} -- 事件計數：這一幀／上一幀／這一秒
local evBase                            -- 深度：事件第一次出現時的 GetEventCPUUsage 基準
local prevKB = 0
local selfSum, selfN = 0, 0

local GetAddOnMetric, GetOverallMetric, GetApplicationMetric
local debugprofilestop, GetTime = debugprofilestop, GetTime
local format, concat, floor = string.format, table.concat, math.floor

local function DB()
    if not MiliUI_DB then MiliUI_DB = {} end
    local p = MiliUI_DB.perf
    if type(p) ~= "table" then p = {}; MiliUI_DB.perf = p end
    local t = p.trace
    if type(t) ~= "table" then t = {}; p.trace = t end
    if type(t.runs) ~= "table" then t.runs = {} end
    if type(t.on) ~= "boolean" then t.on = false end
    return t
end

local function Good(v)
    return type(v) == "number" and v == v and v ~= math.huge and v or 0
end

local function Plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == "string" and v or nil
end

local function Fail(where, err)
    dead = true
    driver:Hide()
    builder:Hide()
    listener:UnregisterAllEvents()
    control:UnregisterAllEvents()
    local msg = where .. ": " .. tostring(Plain(err) or "?")
    DB().lastError = date("%m/%d %H:%M:%S ") .. msg
    if run then run.aborted = msg end
    run = nil
    ns.Print("|cffff5555首領戰記錄器出錯，已停用到下次重載|r：" .. msg)
end

------------------------------------------------------------
-- 深度模式：函式名冊
------------------------------------------------------------
local deep = {
    fn = {}, label = {}, n = 0,
    idxOf = setmetatable({}, { __mode = "k" }),
    prevT = {}, prevC = {}, gen = {},   -- gen[i] ~= runGen：這場還沒讀過，第一次只打底
    tot = {}, totC = {},
    bucket = {}, bucketC = {}, bucketList = {},
    hot = {}, isHot = {}, nHot = 0,
    cursor = 1, chunk = 250,
    runGen = 0, bucketAt = 0,
    built = false, off = false,
    free = {},                          -- 放掉的名冊格（一次性的計時器 callback），之後的登記先用這些
    oneShot = {},                       -- [i] = true：計時器登記進來、還沒被排第二次的 callback
}

local function DeepAvailable()
    if type(GetFunctionCPUUsage) ~= "function" then return false end
    local v = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("scriptProfile")
    return v == "1"
end

local function AddFunc(fn, label)
    if deep.idxOf[fn] then return end
    local i = table.remove(deep.free)
    if not i then
        if deep.n >= MAX_FUNCS then return end
        i = deep.n + 1
        deep.n = i
    end
    deep.fn[i] = fn
    deep.label[i] = label
    deep.idxOf[fn] = i
    deep.gen[i] = nil                   -- 重用的格：這場第一次讀照樣只打底
    deep.isHot[i] = nil
    return i
end

local function FrameLabel(f)
    local name = f.GetDebugName and f:GetDebugName() or "?"
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then name = "?" end
    if f.GetSourceLocation then
        local src = f:GetSourceLocation()
        if type(src) == "string" and not (issecretvalue and issecretvalue(src)) and src ~= "" then
            name = name .. " <" .. src:gsub("^[Ii]nterface[/\\][Aa]dd[Oo]ns[/\\]", "") .. ">"
        end
    end
    return name
end

local function AddFrame(f)
    if f:IsForbidden() then return end
    local label
    for i = 1, #SCRIPTS do
        local s = SCRIPTS[i]
        if f:HasScript(s) then
            local fn = f:GetScript(s)
            if type(fn) == "function" and not deep.idxOf[fn] then
                label = label or FrameLabel(f)
                AddFunc(fn, label .. ":" .. s)
            end
        end
    end
end

-- 插件放在全域的表（Cell、各種 Mixin…）裡的函式。issecurevariable 為假＝插件建的全域。
-- 帶 [0]＝userdata 的是框，框的 script 走另一條路。
local crawlSeen, crawlNodes = setmetatable({}, { __mode = "k" }), 0

local function Crawl(tbl, path, depth, maxDepth)
    for k, v in pairs(tbl) do
        crawlNodes = crawlNodes + 1
        if crawlNodes > MAX_NODES or deep.n >= MAX_FUNCS then return end
        if type(k) == "string" then
            local tv = type(v)
            if tv == "function" then
                AddFunc(v, path .. k)
            elseif tv == "table" and depth < maxDepth and not crawlSeen[v]
                    and type(rawget(v, 0)) ~= "userdata" then
                crawlSeen[v] = true
                Crawl(v, path .. k .. ".", depth + 1, maxDepth)
            end
        end
    end
end

local function CrawlGlobals()
    for k, v in pairs(_G) do
        if type(k) == "string" and k ~= "_G" and not issecurevariable(k) then
            local tv = type(v)
            if tv == "function" then
                AddFunc(v, k)
            elseif tv == "table" and not crawlSeen[v] and type(rawget(v, 0)) ~= "userdata" then
                crawlSeen[v] = true
                pcall(Crawl, v, k .. ".", 1, 3)
            end
        end
    end
end

------------------------------------------------------------
-- 探針：給別的插件把「全域表掃不到」的函式交進名冊
--
--   MiliUITraceProbe.Wanted()            記錄器開著而且函式級生效中（沒有就別花力氣取標籤）
--   MiliUITraceProbe.AddRoot(name, tbl)  私有命名空間：裡面（三層以內）的函式都進名冊
--   MiliUITraceProbe.AddFunc(fn, label)  單一函式（掛勾的包裝、延後佇列的出口…）
--   MiliUITraceProbe.Site(level)         呼叫點「檔案:行號」，給包裝函式當標籤
--
-- 只做登記、不包裝也不替換任何函式：量測仍然是 GetFunctionCPUUsage，被登記的插件
-- 行為完全不變。根表排隊到戰鬥外才掃（跟框一樣）；重複交同一張表是空操作。
------------------------------------------------------------
local rootQueue, rootSeen = {}, setmetatable({}, { __mode = "k" })
local Probe = {}

function Probe.Wanted()
    if dead then return false end
    local ok, on = pcall(function() return DB().on and DeepAvailable() end)
    return ok and on or false
end

function Probe.AddRoot(name, tbl)
    if dead or type(tbl) ~= "table" or type(name) ~= "string" or rootSeen[tbl] then return end
    rootSeen[tbl] = true
    rootQueue[#rootQueue + 1] = { name, tbl }
    if Probe.Wanted() then builder:Show() end
end

function Probe.AddFunc(fn, label)
    if dead or type(fn) ~= "function" then return end
    AddFunc(fn, type(label) == "string" and label or "?")
end

-- 堆疊上有秘密值參與時 debugstack 回的是秘密字串（type 照樣是 "string"），
-- 對它 :match 就拋錯；而呼叫端是在掛勾當下要標籤，拋錯會連掛勾一起裝不上 ⇒ 一律回 "?"。
function Probe.Site(level)
    local s = Plain(debugstack((tonumber(level) or 1) + 1, 1, 0))
    if not s then return "?" end
    local file, line = s:match("[Aa]dd[Oo]ns[/\\](.-%.lua)%]?:(%d+)")
    return file and (file .. ":" .. line) or "?"
end

local function DrainRoots()
    for i = 1, #rootQueue do
        local r = rootQueue[i]
        rootQueue[i] = nil
        if not crawlSeen[r[2]] then
            crawlSeen[r[2]] = true
            pcall(Crawl, r[2], r[1] .. ".", 1, 3)
        end
    end
end

_G.MiliUITraceProbe = Probe

------------------------------------------------------------
-- 計時器回呼（函式級）
--
-- C_Timer 的 callback 是名冊最大的盲區：沒有框、不在任何表裡，而「延到下一幀再做」的重活正好都在裡面
-- （2026-12-11：Cell 每場四五十幀 15～30 毫秒，同一格裡名冊看得到的 Cell 函式全在 3 毫秒以下）。
-- 做法：對 C_Timer.After／NewTimer／NewTicker 掛後置勾（hooksecurefunc：不換函式、不包 callback、不碰參數以外的
-- 東西），看到插件排進來的 callback 就登記進名冊，標籤「timer@檔案:行號」（排它的那一行）。
--   * After／NewTimer 只在錄製中收，登記當下就打底（它還沒跑）⇒ 之後輪到讀的那次差值就是它跑的那一次。
--     每次都新建的匿名函式會一直來：同一個呼叫點一場最多 TIMER_PER_SITE 顆（夠認出是哪一行、各花多久），
--     收場時把只排過一次的放掉、名冊格回收（不然幾場就滿了）
--   * 同一顆函式被排第二次＝有名字的函式：留在名冊，之後跟一般函式一樣（可以升熱、跨場保留）
--   * NewTicker 的 callback 不分場次都收（數量少、之後每一幀都可能跑）、不放掉
--   * 暴雪自己排的不收（Blizzard_ 開頭的檔），認過一次就記住、不再取呼叫點
--   * 勾不到的：載入時就把 C_Timer.After 存成 local 的呼叫端；勾子裝上之前就建好的 ticker
--     （Cell 比 MiliUI 早載入，它登入流程裡建的 ticker 看不到）
--   * 勾子只在函式級生效時裝（登入時，或第一次函式級錄製開始時）；沒在錄的時候 After／NewTimer 是一次布林判斷
------------------------------------------------------------
local timerOn, timerHooked = false, false
local timerSite, timerCount, timerSecTries, tickerCount = {}, 0, 0, 0
local timerList = {}                                            -- 這場登記的名冊格
local timerSkip = setmetatable({}, { __mode = "k" })            -- 認過是暴雪排的 callback

-- 排這顆 callback 的那一行（跳過這個檔自己與 C 函式的那幾層）
local function TimerSite()
    local s = Plain(debugstack(2, 8, 0))
    if not s then return nil end
    for file, line in s:gmatch("[Aa]dd[Oo]ns[/\\](.-%.lua)%]?:(%d+)") do
        if not file:find("BossTrace.lua", 1, true) then return file, line end
    end
end

local function CaptureTimer(cb, recurring)
    if type(cb) ~= "function" or timerSkip[cb] then return end
    local i = deep.idxOf[cb]
    if i then
        deep.oneShot[i] = nil                                   -- 被排第二次：不是一次性的
        return
    end
    if recurring then
        if tickerCount >= TICKER_MAX then return end
    elseif timerCount >= TIMER_PER_RUN then
        return
    end
    if timerSecTries >= TIMER_PER_SEC then return end
    timerSecTries = timerSecTries + 1
    local file, line = TimerSite()
    if not file then return end
    if file:find("^Blizzard_") then timerSkip[cb] = true return end
    local site = file .. ":" .. line
    if recurring then
        if AddFunc(cb, "ticker@" .. site) then tickerCount = tickerCount + 1 end
        return
    end
    local n = timerSite[site] or 0
    if n >= TIMER_PER_SITE then return end
    i = AddFunc(cb, "timer@" .. site)
    if not i then return end
    timerSite[site] = n + 1
    timerCount = timerCount + 1
    timerList[#timerList + 1] = i
    deep.oneShot[i] = true
    -- 打底：它還沒跑（計數是逐顆還是逐函式原型都成立——讀到多少就從多少起算）
    local ok, t, c = pcall(GetFunctionCPUUsage, cb, true)
    deep.gen[i] = deep.runGen
    deep.prevT[i], deep.prevC[i] = ok and Good(t) or 0, ok and Good(c) or 0
    deep.tot[i], deep.totC[i] = 0, 0
end

local function InstallTimerHooks()
    if timerHooked or type(C_Timer) ~= "table" or type(hooksecurefunc) ~= "function" then return end
    timerHooked = true
    local function Hook(recurring)
        return function(_, cb)
            if dead then return end
            if not recurring and (not timerOn or deep.off) then return end
            if not pcall(CaptureTimer, cb, recurring) then timerOn = false end
        end
    end
    if type(C_Timer.After) == "function" then hooksecurefunc(C_Timer, "After", Hook(false)) end
    if type(C_Timer.NewTimer) == "function" then hooksecurefunc(C_Timer, "NewTimer", Hook(false)) end
    if type(C_Timer.NewTicker) == "function" then hooksecurefunc(C_Timer, "NewTicker", Hook(true)) end
end

-- 收場（DeepFinish 讀完之後）：只排過一次的放掉，名冊格留給之後的登記
local function ReleaseTimers()
    for k = 1, #timerList do
        local i = timerList[k]
        timerList[k] = nil
        if deep.oneShot[i] then
            deep.oneShot[i] = nil
            local fn = deep.fn[i]
            if fn then deep.idxOf[fn] = nil end
            deep.fn[i] = false
            deep.free[#deep.free + 1] = i
        end
    end
end

-- 框分批掃：每幀一百個，掃完一輪休息一分鐘再掃（之後才建的框要補進來）
local buildCur, buildRest, buildFirst = nil, 0, true
builder:SetScript("OnUpdate", function(_, elapsed)
    if dead then builder:Hide() return end
    if run or InCombatLockdown() then return end
    if rootQueue[1] and not buildFirst then DrainRoots() end      -- 插件交進來的根表不等那一分鐘
    if buildRest > 0 then buildRest = buildRest - elapsed return end
    if buildFirst then
        buildFirst = false
        if ns.LagWatch then ns.LagWatch.Suppress(3) end
        local ok, err = pcall(CrawlGlobals)
        if not ok then Fail("crawl", err) return end
    end
    if rootQueue[1] then DrainRoots() end
    for _ = 1, 100 do
        local ok, nxt = pcall(EnumerateFrames, buildCur)
        if not ok then Fail("enum", nxt) return end
        buildCur = nxt
        if not nxt then
            deep.built = true
            buildRest = 60
            return
        end
        pcall(AddFrame, nxt)
    end
end)

local function ReadFunc(i)
    local fn = deep.fn[i]
    if not fn then return end
    local ok, t, c = pcall(GetFunctionCPUUsage, fn, true)
    if not ok then deep.fn[i] = false return end
    t, c = Good(t), Good(c)
    if deep.gen[i] ~= deep.runGen then            -- 這場第一次讀：只打底
        deep.gen[i] = deep.runGen
        deep.prevT[i], deep.prevC[i] = t, c
        deep.tot[i], deep.totC[i] = 0, 0
        return
    end
    local d, dc = t - deep.prevT[i], c - deep.prevC[i]
    if d < 0 then d = t end                       -- 有人重置過計數
    if dc < 0 then dc = c end
    deep.prevT[i], deep.prevC[i] = t, c
    if d <= 0 then return end
    deep.tot[i] = deep.tot[i] + d
    deep.totC[i] = deep.totC[i] + dc
    if not deep.bucket[i] then
        deep.bucket[i], deep.bucketC[i] = d, dc
        deep.bucketList[#deep.bucketList + 1] = i
    else
        deep.bucket[i] = deep.bucket[i] + d
        deep.bucketC[i] = deep.bucketC[i] + dc
    end
    if d >= HOT_PROMOTE_MS and not deep.isHot[i] and not deep.oneShot[i] and deep.nHot < MAX_HOT then
        deep.nHot = deep.nHot + 1
        deep.hot[deep.nHot] = i
        deep.isHot[i] = true
    end
end

local function FlushBucket(now)
    local parts
    local list = deep.bucketList
    for k = 1, #list do
        local i = list[k]
        local d = deep.bucket[i]
        if d >= BUCKET_MIN_MS then
            parts = parts or {}
            parts[#parts + 1] = format("%d:%.2f:%d", i, d, deep.bucketC[i])
            run.fn[i] = deep.label[i]
        end
        deep.bucket[i], deep.bucketC[i] = nil, nil
        list[k] = nil
    end
    if parts then
        run.fb[#run.fb + 1] = format("%.2f|%s", now - runStart, concat(parts, ","))
    end
end

local function DeepTick(now)
    -- 冷的：輪流掃，一幀 chunk 個
    local n, cur = deep.n, deep.cursor
    for _ = 1, deep.chunk do
        if cur > n then cur = 1 end
        if not deep.isHot[cur] then ReadFunc(cur) end
        cur = cur + 1
    end
    deep.cursor = cur
    -- 熱的：每 0.25 秒全讀一次，然後收這一格
    if now - deep.bucketAt >= BUCKET_SEC then
        deep.bucketAt = now
        for k = 1, deep.nHot do ReadFunc(deep.hot[k]) end
        FlushBucket(now)
    end
end

local function DeepFinish()
    for i = 1, deep.n do ReadFunc(i) end
    FlushBucket(GetTime())
    local order = {}
    for i = 1, deep.n do
        if deep.gen[i] == deep.runGen and (deep.tot[i] or 0) > 0 then order[#order + 1] = i end
    end
    table.sort(order, function(a, b)
        if deep.tot[a] ~= deep.tot[b] then return deep.tot[a] > deep.tot[b] end
        return a < b
    end)
    local top = {}
    for k = 1, math.min(FN_TOP, #order) do
        local i = order[k]
        top[k] = format("%.2f|%d|%s", deep.tot[i], deep.totC[i], deep.label[i])
    end
    run.fnTop = top
    run.fnCount = deep.n
    -- 事件級
    if evBase and type(GetEventCPUUsage) == "function" then
        local evs = {}
        for name, base in pairs(evBase) do
            local ok, t, c = pcall(GetEventCPUUsage, name)
            if ok then
                local d = Good(t) - base[1]
                if d > 0.01 then evs[name] = format("%.2f|%d", d, Good(c) - base[2]) end
            end
        end
        run.evCpu = evs
    end
end

------------------------------------------------------------
-- 錄製
------------------------------------------------------------
local COUNT_KEYS = { "CountTimeOver1Ms", "CountTimeOver5Ms", "CountTimeOver10Ms",
                     "CountTimeOver50Ms", "CountTimeOver100Ms", "CountTimeOver500Ms" }

local function AddonCounts(folder)
    local out = {}
    for k = 1, #COUNT_KEYS do
        local m = E[COUNT_KEYS[k]]
        out[k] = m and Good(GetAddOnMetric(folder, m)) or 0
    end
    return out
end

local function EventList(tbl, limit)
    local arr = {}
    for name, n in pairs(tbl) do arr[#arr + 1] = name end
    if #arr == 0 then return nil end
    table.sort(arr, function(a, b)
        if tbl[a] ~= tbl[b] then return tbl[a] > tbl[b] end
        return a < b
    end)
    local parts = {}
    for k = 1, math.min(limit, #arr) do parts[k] = arr[k] .. ":" .. tbl[arr[k]] end
    return concat(parts, ",")
end

local function FlushSecond(now)
    local i = secIndex
    run.st[i] = format("%.2f", now - runStart)     -- 這一格收尾的時間點（大頓會讓格子不等長）
    run.fr[i] = concat(frameMs, ",")
    run.fa[i] = concat(frameAddon, ",")
    local parts
    for k = 1, nFolders do
        local v = accum[k]
        if v >= SEC_ADDON_MIN then
            parts = parts or {}
            parts[#parts + 1] = format("%d:%.1f", k, v)
        end
        accum[k] = 0
    end
    run.ad[i] = parts and concat(parts, ",") or ""
    run.es[i] = EventList(evSec, 14) or ""
    wipe(evSec)
    wipe(frameMs)
    wipe(frameAddon)
    run.dur = now - runStart

    -- 暴雪自己的「插件嚴重影響效能」判定
    if C_AddOnProfiler.CheckForPerformanceMessage then
        local ok, msg = pcall(C_AddOnProfiler.CheckForPerformanceMessage)
        if ok and type(msg) == "table" then
            run.perfMsg[#run.perfMsg + 1] = format("%.1f|type=%s|metric=%s|addon=%s|value=%s|thresh=%s",
                now - runStart, tostring(msg.type), tostring(msg.metric),
                tostring(Plain(msg.addOnName) or "?"), tostring(msg.metricValue), tostring(msg.thresholdValue))
        end
    end

    -- 自己的預算
    if selfN > 0 then
        local avg = selfSum / selfN
        if avg > (run.selfMaxAvg or 0) then run.selfMaxAvg = avg end
        run.selfTotal = (run.selfTotal or 0) + selfSum
        if run.deep and not deep.off and avg > SELF_BUDGET_MS then
            if deep.chunk > 50 then
                deep.chunk = math.max(50, floor(deep.chunk / 2))
            else
                deep.off = true
                run.deepDropped = format("%.0f", now - runStart)
            end
        end
    end
    selfSum, selfN = 0, 0
    timerSecTries = 0

    secIndex = i + 1
    secStart = secStart + 1
    if now - secStart > 1 then secStart = now end   -- 大頓之後不要連補好幾秒
    if secIndex > MAX_SECONDS then T.Stop("timeout") end
end

local function CaptureSlow(now, ms, overall, gcDelta)
    local slow = run.slow
    local n = #slow
    if n >= MAX_SLOW_HARD then return end
    if n >= MAX_SLOW and ms < 100 and overall < 30 and gcDelta > -SLOW_GC_KB then
        run.slowSkipped = (run.slowSkipped or 0) + 1
        return
    end
    local parts = {}
    for k = 1, nFolders do
        local v = last[k]
        if v >= BILL_MIN_MS then parts[#parts + 1] = format("%d:%.2f", k, v) end
    end
    slow[n + 1] = {
        t = floor((now - runStart) * 100 + 0.5) / 100,
        ms = floor(ms * 10 + 0.5) / 10,
        all = floor(overall * 100 + 0.5) / 100,
        app = GetApplicationMetric and floor(Good(GetApplicationMetric(E.LastTime)) * 10 + 0.5) / 10 or nil,
        gc = gcDelta < -512 and floor(-gcDelta) or nil,     -- KB，掉超過半 MB 才記
        bill = concat(parts, ","),
        ev = EventList(evCur, SLOW_EVENTS),
        ev0 = EventList(evPrev, SLOW_EVENTS),
    }
end

local function Tick(elapsed)
    local t0 = debugprofilestop()
    local now = GetTime()
    local ms = elapsed * 1000
    local overall = Good(GetOverallMetric(E.LastTime))
    local mLast = E.LastTime

    local sum = 0
    for k = 1, nFolders do
        local v = GetAddOnMetric(folders[k], mLast)
        if type(v) ~= "number" or v ~= v or v == math.huge or v < 0 then v = 0 end
        last[k] = v
        accum[k] = accum[k] + v
        sum = sum + v
    end
    if overall < sum then overall = sum end

    local nowKB = collectgarbage("count")
    local gcDelta = nowKB - prevKB
    prevKB = nowKB

    local n = #frameMs + 1
    frameMs[n] = format("%.0f", ms)
    frameAddon[n] = format("%.1f", overall)

    -- 回收時間線：不管那一幀慢不慢都記（一筆一小段字，整場幾十筆）
    if gcDelta <= -SLOW_GC_KB then
        run.gc[#run.gc + 1] = format("%.2f:%.0f:%.0f", now - runStart, -gcDelta / 1024, ms)
    end

    if ms >= SLOW_FRAME_MS or overall >= SLOW_ADDON_MS or gcDelta <= -SLOW_GC_KB then
        CaptureSlow(now, ms, overall, gcDelta)
    end

    -- 事件計數換手：這一幀的變成上一幀的
    evCur, evPrev = evPrev, evCur
    wipe(evCur)

    if run.deep and not deep.off then DeepTick(now) end

    if now - secStart >= 1 then FlushSecond(now) end

    selfSum = selfSum + (debugprofilestop() - t0)
    selfN = selfN + 1
end

driver:SetScript("OnUpdate", function(_, elapsed)
    if not run then driver:Hide() return end
    local ok, err = pcall(Tick, elapsed)
    if not ok then Fail("tick", err) end
end)

-- 全事件計數。參數一律不碰：首領戰裡它們可能是秘密值。
listener:SetScript("OnEvent", function(_, event)
    local n = evSec[event]
    if not n then
        n = 0
        if not run.evTotal[event] then
            run.evTotal[event] = 0
            if evBase and type(GetEventCPUUsage) == "function" then
                local ok, t, c = pcall(GetEventCPUUsage, event)
                if ok then evBase[event] = { Good(t), Good(c) } end
            end
        end
    end
    evSec[event] = n + 1
    evCur[event] = (evCur[event] or 0) + 1
    run.evTotal[event] = run.evTotal[event] + 1
end)

local function OnWarning(a1, a2)
    local text = Plain(a2) or Plain(a1)
    if not text then return end
    local w = run.warn
    local at = format("%.2f", GetTime() - runStart)
    local cur = w[text]
    if not cur then
        w[text] = at
    elseif #cur < 1500 then
        w[text] = cur .. "," .. at
    end
    run.warnCount = (run.warnCount or 0) + 1
end

local function OnBlocked(event, addon, func)
    local key = event .. "|" .. (Plain(addon) or "?") .. "|" .. (Plain(func) or "?")
    local b = run.blocked[key]
    if not b then
        run.blocked[key] = { n = 1, first = format("%.2f", GetTime() - runStart) }
    else
        b.n = b.n + 1
        b.last = format("%.2f", GetTime() - runStart)
    end
end

function T.Start(info)
    if dead or run then return false end
    if not (E and E.LastTime and GetAddOnMetric) then return false end
    local db = DB()

    wipe(folders)
    for i = 1, C_AddOns.GetNumAddOns() do
        if C_AddOns.IsAddOnLoaded(i) then
            folders[#folders + 1] = (C_AddOns.GetAddOnInfo(i))
        end
    end
    nFolders = #folders
    local names, base = {}, {}
    for k = 1, nFolders do
        names[k] = folders[k]
        accum[k], last[k] = 0, 0
        base[k] = AddonCounts(folders[k])
    end

    local now = GetTime()
    local useDeep = DeepAvailable() and deep.n > 0
    run = {
        v = 1,
        name = info and info.name or "manual",
        id = info and info.id, diff = info and info.diff, size = info and info.size,
        startDate = date("%Y-%m-%d %H:%M:%S"),
        startEpoch = time(),
        build = (select(2, GetBuildInfo())),
        folders = names,
        st = {}, fr = {}, fa = {}, ad = {}, es = {},
        slow = {}, gc = {}, warn = {}, blocked = {}, perfMsg = {}, evTotal = {},
        gcKeys = "t:MB:frameMs",
        slowRule = format("ms>=%d|addon>=%d|gc>=%dMB", SLOW_FRAME_MS, SLOW_ADDON_MS, SLOW_GC_KB / 1024),
        deep = useDeep or nil,
        deepWanted = DeepAvailable() or nil,
        deepBuilt = deep.built or nil,
        fn = useDeep and {} or nil, fb = useDeep and {} or nil,
        dur = 0,
    }
    run._base = base
    db.runs[#db.runs + 1] = run
    while #db.runs > MAX_RUNS do table.remove(db.runs, 1) end

    runStart, secStart, secIndex = now, now, 1
    wipe(frameMs); wipe(frameAddon); wipe(evCur); wipe(evPrev); wipe(evSec)
    prevKB = collectgarbage("count")
    selfSum, selfN = 0, 0
    evBase = useDeep and {} or nil
    if useDeep then
        deep.runGen = deep.runGen + 1
        deep.off = false
        deep.chunk = 250
        deep.cursor = 1
        deep.bucketAt = now
        wipe(deep.hot); wipe(deep.isHot); deep.nHot = 0
        wipe(deep.bucket); wipe(deep.bucketC); wipe(deep.bucketList)
        InstallTimerHooks()
        timerSite, timerCount, timerSecTries = {}, 0, 0
        wipe(timerList)
        timerOn = true
    end

    listener:RegisterAllEvents()
    control:RegisterEvent("LUA_WARNING")
    control:RegisterEvent("ADDON_ACTION_BLOCKED")
    control:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    driver:Show()
    return true
end

function T.Stop(reason, success)
    if not run then return end
    timerOn = false
    listener:UnregisterAllEvents()
    control:UnregisterEvent("LUA_WARNING")
    control:UnregisterEvent("ADDON_ACTION_BLOCKED")
    control:UnregisterEvent("ADDON_ACTION_FORBIDDEN")
    driver:Hide()
    if ns.LagWatch then ns.LagWatch.Suppress(3) end

    local r = run
    local ok, err = pcall(function()
        local now = GetTime()
        r.dur = now - runStart
        r.endReason = reason
        r.success = success
        if #frameMs > 0 then
            r.fr[secIndex] = concat(frameMs, ",")
            r.fa[secIndex] = concat(frameAddon, ",")
        end
        -- 每插件整場：首領戰平均、尖峰、超時幀數（跟開戰時的差）
        local stats = {}
        for k = 1, nFolders do
            local f = folders[k]
            local cnt = AddonCounts(f)
            local b = r._base[k]
            local any = false
            for c = 1, #cnt do
                cnt[c] = cnt[c] - (b[c] or 0)
                if cnt[c] > 0 then any = true end
            end
            local enc = E.EncounterAverageTime and Good(GetAddOnMetric(f, E.EncounterAverageTime)) or 0
            if any or enc >= 0.01 then
                stats[f] = format("%.3f|%.1f|%s", enc,
                    E.PeakTime and Good(GetAddOnMetric(f, E.PeakTime)) or 0, concat(cnt, "/"))
            end
        end
        r.addon = stats
        r.addonKeys = "encAvgMs|sessionPeakMs|over1/5/10/50/100/500ms frames"
        if r.deep then
            DeepFinish()
            r.timerFns = timerCount > 0 and timerCount or nil      -- 這場登記了幾顆計時器 callback
            ReleaseTimers()
        end
        r._base = nil
    end)
    run = nil
    evBase = nil
    if not ok then Fail("stop", err) return end
    ns.Print(("首領戰記錄：%s，%.0f 秒，慢幀 %d 筆%s%s。/reload 之後存檔才會寫出去")
        :format(tostring(r.name), r.dur, #r.slow,
            r.warnCount and ("，LUA 警告 " .. r.warnCount .. " 則") or "",
            r.deep and "，含函式級資料" or ""))
end

------------------------------------------------------------
-- 進出首領戰
------------------------------------------------------------
control:RegisterEvent("PLAYER_LOGIN")
control:RegisterEvent("ENCOUNTER_START")
control:RegisterEvent("ENCOUNTER_END")
control:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if dead then return end
    if event == "LUA_WARNING" then
        if run then pcall(OnWarning, a1, a2) end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if run then pcall(OnBlocked, event, a1, a2) end
    elseif event == "ENCOUNTER_START" then
        if DB().on and not run then
            local ok, err = pcall(T.Start, { id = a1, name = Plain(a2) or "?", diff = a3, size = a4 })
            if not ok then Fail("start", err) end
        end
    elseif event == "ENCOUNTER_END" then
        if run and run.id == a1 then T.Stop("encounter_end", a5) end
    elseif event == "PLAYER_LOGIN" then
        E = Enum and Enum.AddOnProfilerMetric
        if C_AddOnProfiler then
            GetAddOnMetric = C_AddOnProfiler.GetAddOnMetric
            GetOverallMetric = C_AddOnProfiler.GetOverallMetric
            GetApplicationMetric = C_AddOnProfiler.GetApplicationMetric
        end
        local db = DB()
        -- 上一場沒收尾（斷線、/reload）留下的內部欄位清掉
        for _, r in ipairs(db.runs) do
            if r._base then r._base = nil; r.endReason = r.endReason or "interrupted" end
        end
        if db.on and DeepAvailable() then
            InstallTimerHooks()         -- 之後建的 ticker 才收得到，所以登入就裝
            C_Timer.After(8, function() if not dead then builder:Show() end end)
        end
    end
end)

------------------------------------------------------------
-- 指令
------------------------------------------------------------
local function TopOfBill(r, bill, limit)
    local arr = {}
    for idx, v in bill:gmatch("(%d+):([%d%.]+)") do
        arr[#arr + 1] = { r.folders[tonumber(idx)] or idx, tonumber(v) }
    end
    table.sort(arr, function(a, b) return a[2] > b[2] end)
    local parts = {}
    for k = 1, math.min(limit, #arr) do parts[k] = ("%s %.1f"):format(arr[k][1], arr[k][2]) end
    return concat(parts, "、")
end

local function Report(r)
    ns.Print(("%s｜%s｜%.0f 秒｜慢幀 %d 筆｜LUA 警告 %d 則%s"):format(
        tostring(r.startDate), tostring(r.name), r.dur or 0, #r.slow, r.warnCount or 0,
        r.deep and "｜深度" or ""))
    local worst = {}
    for i, s in ipairs(r.slow) do worst[i] = s end
    table.sort(worst, function(a, b) return a.ms > b.ms end)
    for k = 1, math.min(5, #worst) do
        local s = worst[k]
        print(("  %6.1f 秒｜%.0f 毫秒｜插件 %.1f（%s）"):format(s.t, s.ms, s.all, TopOfBill(r, s.bill, 3)))
    end
    for text, times in pairs(r.warn) do
        print(("  警告 @%s 秒起：%s"):format(times:match("^[^,]+") or "?", text:sub(1, 140)))
    end
    for key, b in pairs(r.blocked) do
        print(("  %s ×%d"):format(key, b.n))
    end
    if r.fnTop then
        for k = 1, math.min(8, #r.fnTop) do
            local ms, calls, label = r.fnTop[k]:match("^([^|]+)|([^|]+)|(.*)$")
            print(("  函式 %s 毫秒／%s 次｜%s"):format(ms or "?", calls or "?", (label or "?"):sub(1, 110)))
        end
    end
    if r.aborted then print("  |cffff5555中斷：" .. tostring(r.aborted) .. "|r") end
end

-- 效能監控分頁的勾選框與 /miliui trace 共用這幾支
function T.IsEnabled()
    return DB().on
end

function T.SetEnabled(on)
    local db = DB()
    db.on = on and true or false
    if dead then return end
    if db.on then
        if DeepAvailable() then builder:Show() end
    else
        if run then T.Stop("off") end
        builder:Hide()
    end
end

function T.DeepSupported()
    return type(GetFunctionCPUUsage) == "function"
end

-- CVar 的值，不是「現在有沒有生效」：改了要 /reload 才算數
function T.DeepWanted()
    return C_CVar.GetCVar("scriptProfile") == "1"
end

-- 這次登入載入時 CVar 就是開的＝函式級資料真的在收
function T.DeepActive()
    return DeepAvailable()
end

function T.SetDeep(on)
    if on and not T.DeepSupported() then return false end
    C_CVar.SetCVar("scriptProfile", on and "1" or "0")
    if C_CVar.GetCVar("enableSourceLocationLookup") ~= nil then
        C_CVar.SetCVar("enableSourceLocationLookup", on and "1" or "0")
    end
    if on then
        DB().on = true
    else
        builder:Hide()
    end
    return true
end

function T.Command(arg)
    arg = strtrim(arg or "")
    local db = DB()
    if dead then
        ns.Print("首領戰記錄器這次登入已經停用：" .. tostring(db.lastError))
    elseif arg == "on" then
        T.SetEnabled(true)
        ns.Print("首領戰記錄器：開。之後每場首領戰自動錄，打完 /reload 寫進存檔。"
            .. (DeepAvailable() and "（深度模式生效中）" or "（標準模式；要函式級資料用 /miliui trace deep on）"))
    elseif arg == "off" then
        T.SetEnabled(false)
        ns.Print("首領戰記錄器：關")
    elseif arg == "deep on" then
        if not T.SetDeep(true) then
            ns.Print("這個客戶端沒有 GetFunctionCPUUsage，深度模式用不了")
            return
        end
        ns.Print("深度模式：已設定 scriptProfile=1，|cffffff00要 /reload 才生效|r。"
            .. "它會讓所有插件變慢一些，錄完記得 /miliui trace deep off 再 /reload。")
    elseif arg == "deep off" then
        T.SetDeep(false)
        ns.Print("深度模式：已設定 scriptProfile=0，/reload 之後恢復正常速度。標準記錄不受影響。")
    elseif arg == "start" then
        if run then ns.Print("已經在錄了") return end
        local ok, res = pcall(T.Start, { name = "manual" })
        if not ok then Fail("start", res) return end
        ns.Print(res and "手動開始錄。/miliui trace stop 結束" or "開不了：效能分析器不在")
    elseif arg == "stop" then
        if not run then ns.Print("現在沒有在錄") return end
        T.Stop("manual")
    elseif arg == "clear" then
        if run then T.Stop("clear") end
        wipe(db.runs)
        ns.Print("首領戰記錄已清空")
    else
        local deepState
        if DeepAvailable() then
            deepState = ("生效中，名冊 %d 個函式%s"):format(deep.n, deep.built and "" or "（還在建）")
        elseif C_CVar.GetCVar("scriptProfile") == "1" then
            deepState = "CVar 開了但這個客戶端沒有函式級 API"
        else
            deepState = "沒開"
        end
        ns.Print(("首領戰記錄器：%s｜深度模式：%s｜已存 %d 場%s"):format(
            db.on and "開" or "|cffff5555關|r", deepState, #db.runs, run and "｜|cff33ff66錄製中|r" or ""))
        if db.lastError then print("  上次出錯：" .. tostring(db.lastError)) end
        if #db.runs == 0 then
            print("  /miliui trace on｜off｜deep on｜deep off｜start｜stop｜clear")
        else
            Report(db.runs[#db.runs])
        end
    end
end
