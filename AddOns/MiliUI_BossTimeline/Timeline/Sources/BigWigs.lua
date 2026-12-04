------------------------------------------------------------
-- 外部來源：BigWigs 的計時條
--
-- 訊息走 BigWigsLoader（BigWigs 的載入器，一直都在；核心是按需載入的）：
--   BigWigsLoader.RegisterMessage(owner, "訊息名", 函式)，函式收 (訊息名, …)
--
--   BigWigs_StartBar(module, key, text, time, icon, maxQueueDuration, maxTime, eventId, indicatorEventId)
--     * 首領模組的條：module＝模組表（name 以 "BigWigs_Bosses_" 開頭）、key 多半是法術 ID、text 明文；
--       第 9 個參數有時帶對應的暴雪事件 ID（給職責小圖示用），第 8 個是 nil
--     * 鏡射暴雪事件的條：module、key 都是 nil，text／icon 是秘密值，第 8 個（有時第 9 個也是）＝暴雪事件 ID
--     * 開怪倒數：module＝Pull 外掛（name "BigWigs_Plugins_Pull"）
--     * 其他外掛（休息、最佳時間、重生）、別人送的自訂條、其他插件借 BigWigs 開的條：不收
--   BigWigs_StopBar／PauseBar／ResumeBar(module, text, eventId)：
--     有 eventId 就認 eventId，沒有就認「模組＋文字」（文字是秘密值時只能靠事件 ID）
--   BigWigs_StopBars／OnBossDisable／OnBossWipe／OnBossWin(module)：那個模組的條全停
--
-- 記錄的 id：有事件 ID 就是 "e<事件 ID>"，沒有就是 "m<模組序號>:<文字>"——兩種停止方式都反查得回來。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local SRC = ns.Sources

local SOURCE = "bigwigs"
local BOSS_PREFIX = "BigWigs_Bosses_"
local PULL_PLUGIN = "BigWigs_Plugins_Pull"

local owner = {}          -- RegisterMessage 的 owner（不能是 BigWigsLoader 本身）
local active = false
local modIndex = {}       -- [模組表] = 序號（模組表不能拿來串字）
local modCount = 0
local scratch = {}

local function Loader()
    local l = _G.BigWigsLoader
    if l and type(l.RegisterMessage) == "function" then return l end
end

local function ModuleName(module)
    if type(module) ~= "table" then return end
    return S.PlainText(rawget(module, "name"))
end

local function ModKey(module, create)
    local n = modIndex[module]
    if not n and create then
        modCount = modCount + 1
        n = modCount
        modIndex[module] = n
    end
    return n
end

-- 停止／暫停用的 id：跟 StartBar 收進來時同一套
local function RecordID(module, text, eventId)
    local eid = S.PlainNumber(eventId)
    if eid then return "e" .. eid end
    text = S.PlainText(text)
    if not text or type(module) ~= "table" then return end
    local n = ModKey(module, false)
    if n then return "m" .. n .. ":" .. text end
end

local function OnStart(_, module, key, text, time, icon, _, maxTime, eventId, indicatorId)
    time = S.PlainNumber(time)
    if not time or time <= 0 then return end
    local eid = S.PlainNumber(eventId)
    local native = eid or S.PlainNumber(indicatorId)
    local spell
    if module == nil then
        -- 鏡射暴雪事件的條：一定要有事件 ID（沒有的是其他插件借 BigWigs 開的條）
        if not native or key ~= nil then return end
    else
        local name = ModuleName(module)
        if not name then return end
        if name == PULL_PLUGIN then
            spell = "pull"
        elseif name:sub(1, #BOSS_PREFIX) == BOSS_PREFIX then
            local k = S.PlainNumber(key)
            spell = (k and k > 0) and k or nil
        else
            return
        end
    end

    local id
    if eid then
        id = "e" .. eid
    else
        local plain = S.PlainText(text)
        if not plain or type(module) ~= "table" then return end
        id = "m" .. ModKey(module, true) .. ":" .. plain
    end

    wipe(scratch)
    scratch.name = text
    scratch.icon = icon
    scratch.spell = spell
    scratch.duration = S.PlainNumber(maxTime) or time
    scratch.expires = GetTime() + time
    scratch.nativeID = native
    -- 帶暴雪事件 ID 的：暴雪那條到 0 會排隊等施放，跟著留著
    scratch.hold = native ~= nil
    scratch.module = module
    SRC.Upsert(SOURCE, id, scratch)
end

local function OnStop(_, module, text, eventId)
    local id = RecordID(module, text, eventId)
    if id then SRC.Remove(SOURCE, id) end
end

local function OnPause(_, module, text, eventId)
    local id = RecordID(module, text, eventId)
    if id then SRC.SetPaused(SOURCE, id, true) end
end

local function OnResume(_, module, text, eventId)
    local id = RecordID(module, text, eventId)
    if id then SRC.SetPaused(SOURCE, id, false) end
end

local function OnModuleDone(_, module)
    if module == nil then return end
    SRC.RemoveAll(SOURCE, function(rec) return rec.module == module end)
end

local MESSAGES = {
    BigWigs_StartBar      = OnStart,
    BigWigs_StopBar       = OnStop,
    BigWigs_PauseBar      = OnPause,
    BigWigs_ResumeBar     = OnResume,
    BigWigs_StopBars      = OnModuleDone,
    BigWigs_OnBossDisable = OnModuleDone,
    BigWigs_OnBossWipe    = OnModuleDone,
    BigWigs_OnBossWin     = OnModuleDone,
}

local wrapped = {}
for msg, fn in pairs(MESSAGES) do
    wrapped[msg] = function(...)
        if not active then return end
        xpcall(fn, ns.ReportError, ...)
    end
end

SRC.Register(SOURCE, {
    Installed = function() return Loader() ~= nil end,
    Start = function()
        local l = Loader()
        for msg, fn in pairs(wrapped) do
            l.RegisterMessage(owner, msg, fn)
        end
        active = true
    end,
    Stop = function()
        active = false
        wipe(modIndex)
        local l = Loader()
        if not l or type(l.UnregisterMessage) ~= "function" then return end
        for msg in pairs(wrapped) do
            pcall(l.UnregisterMessage, owner, msg)
        end
    end,
    Active = function() return active end,
})
