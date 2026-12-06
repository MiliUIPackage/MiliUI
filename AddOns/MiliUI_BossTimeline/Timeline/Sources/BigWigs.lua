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
--
-- 小怪計時：首領模組問 module:IsTrashModule()（沒有這支就看有沒有首領戰 ID engageId）；
-- 鏡射條分不出來，交給倉（收進來那一刻不在首領戰裡就算小怪）；開怪倒數一律不算。
--
-- 藏 BigWigs 原本的計時條（下半段）：
--   BigWigs_BarCreated(plugin, bar, module, key, text, time, icon, …)、BigWigs_BarEmphasized(plugin, bar)
--   **只藏我們會收的那幾種**（Classify，跟收記錄同一支判斷），做法是那條 SetAlpha(0)、圖示的滑鼠關掉（工具提示）。
--   條用的 LibCandyBar 在回收再發出去時（lib:New）會把透明度設回 1，所以條停掉（LibCandyBar_Stop）只要忘掉它。
--   BigWigs 自己排條時（超過「最多顯示幾條」的會被它設成 0、輪到時再設回 1）可能把我們藏的條設回 1：
--   收到任何條的建立／停止／放大後，下一幀把藏著的條再藏一次。
--
-- 收記錄與藏原條是兩件獨立的事（藏條跟「這個場景用哪個來源」脫鉤，見 Sources.HideWanted），
-- 訊息註冊也分兩組、各用自己的 owner（BigWigsLoader 的註冊表是 [訊息][owner]，取消一組不會拔到另一組）：
--   收記錄  owner      StartBar／StopBar／PauseBar／ResumeBar／StopBars／OnBossDisable／OnBossWipe／OnBossWin
--                      轉接器 Start 掛、Stop 拔（目前場景有一格解析出 BigWigs）
--   藏原條  hideOwner  BarCreated／BarEmphasized
--                      SetHidden(true) 掛、SetHidden(false) 還原之後拔
--   LibCandyBar_Stop   第一次需要時掛上就不拔（只忘掉條、排一次重藏，沒在藏時什麼都不做）
-- 藏條用的狀態（eligible／hidden）只在 SetHidden(false) 時清；收記錄的 Stop 不碰它。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local SRC = ns.Sources

local SOURCE = "bigwigs"
local BOSS_PREFIX = "BigWigs_Bosses_"
local PULL_PLUGIN = "BigWigs_Plugins_Pull"

local owner = {}          -- 收記錄那組訊息的 owner（不能是 BigWigsLoader 本身）
local hideOwner = {}      -- 藏原條那組訊息的 owner（跟上面分開：取消其中一組不會拔到另一組）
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

-- 首領模組是不是小怪模組；分不出來回 nil
local function TrashOf(module)
    local fn = module.IsTrashModule
    if type(fn) == "function" then return fn(module) == true end
    return module.engageId == nil
end

local function IsTrashModule(module)
    local ok, v = pcall(TrashOf, module)
    if ok then return v end
end

-- 這條收不收（收記錄與藏原條共用，條件一定要同一套）：
--   回傳 收不收, 法術（明文 ID／"pull"／nil）, 是不是小怪（nil＝分不出來）
--   native：這條對應的暴雪事件 ID（已洗成明文，或 nil）
local function Classify(module, key, native)
    if module == nil then
        -- 鏡射暴雪事件的條：一定要有事件 ID（沒有的是其他插件借 BigWigs 開的條）
        if not native or key ~= nil then return false end
        return true, nil, nil
    end
    local name = ModuleName(module)
    if not name then return false end
    if name == PULL_PLUGIN then return true, "pull", false end
    if name:sub(1, #BOSS_PREFIX) == BOSS_PREFIX then
        local k = S.PlainNumber(key)
        return true, (k and k > 0) and k or nil, IsTrashModule(module)
    end
    return false
end

local function OnStart(_, module, key, text, time, icon, _, maxTime, eventId, indicatorId)
    time = S.PlainNumber(time)
    if not time or time <= 0 then return end
    local eid = S.PlainNumber(eventId)
    local native = eid or S.PlainNumber(indicatorId)
    local accept, spell, trash = Classify(module, key, native)
    if not accept then return end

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
    -- 第幾次：BigWigs 沒有計數欄位，寫在文字尾端（"%s (%d)"，中文語系可能是全形括號）
    scratch.count = SRC.TrailingCount(text)
    scratch.duration = S.PlainNumber(maxTime) or time
    scratch.expires = GetTime() + time
    scratch.nativeID = native
    -- 帶暴雪事件 ID 的：暴雪那條到 0 會排隊等施放，跟著留著
    scratch.hold = native ~= nil
    scratch.module = module
    scratch.trash = trash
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

------------------------------------------------------------
-- 藏 BigWigs 原本的計時條（見檔頭）
------------------------------------------------------------
local hideWanted = false
local eligible = setmetatable({}, { __mode = "k" })   -- [條] = true：我們會收的那種（不管有沒有在藏）
local hidden = setmetatable({}, { __mode = "k" })     -- [條] = true：目前是我們藏著的
local retryAfterCombat = false
local reapplyQueued = false
local candyOwner = {}
local candyHooked = false
local hideRegistered = false

local function BarGet(bar, k)
    local ok, v = pcall(bar.Get, bar, k)
    if ok then return v end
end

local function HideBar(bar)
    if not pcall(bar.SetAlpha, bar, 0) then
        retryAfterCombat = true
        return
    end
    hidden[bar] = true
    local icon = rawget(bar, "candyBarIconFrame")
    if icon then pcall(icon.EnableMouse, icon, false) end
end

-- 照 BigWigs 自己的狀態放回去：超過顯示上限被它藏的維持 0；有工具提示的圖示照它的規則吃滑鼠
local function RestoreBar(bar)
    local over = BarGet(bar, "bigwigs:notvisible") and true or false
    if not pcall(bar.SetAlpha, bar, over and 0 or 1) then
        retryAfterCombat = true
        return
    end
    hidden[bar] = nil
    local icon = rawget(bar, "candyBarIconFrame")
    if icon and BarGet(bar, "bigwigs:tooltip") then pcall(icon.EnableMouse, icon, not over) end
end

local function ApplyAll()
    if hideWanted then
        for bar in pairs(eligible) do HideBar(bar) end
    else
        for bar in pairs(hidden) do RestoreBar(bar) end
    end
end

-- 下一幀把藏著的條再藏一次（BigWigs 排條時可能把它設回 1）
local function ReapplySoon()
    if not hideWanted or reapplyQueued then return end
    reapplyQueued = true
    C_Timer.After(0, function()
        reapplyQueued = false
        if hideWanted then xpcall(ApplyAll, ns.ReportError) end
    end)
end

local HookCandy

local function OnBarCreated(_, _, bar, module, key)
    if type(bar) ~= "table" then return end
    HookCandy()
    local native = S.PlainNumber(BarGet(bar, "bigwigs:eventId")) or S.PlainNumber(BarGet(bar, "bigwigs:indicators"))
    if not Classify(module, key, native) then
        -- 回收重用成別的條（休息、自訂…）：不是我們的了，藏著就放回去
        eligible[bar] = nil
        if hidden[bar] then RestoreBar(bar) end
        return
    end
    eligible[bar] = true
    if hideWanted then
        HideBar(bar)
        ReapplySoon()
    end
end

local function OnBarEmphasized(_, _, bar)
    if type(bar) == "table" and eligible[bar] and hideWanted then
        HideBar(bar)
        ReapplySoon()
    end
end

-- 條停掉、回收：忘掉它（再發出去時 LibCandyBar 會把透明度設回 1）。
-- 條一停 BigWigs 會重排（輪到的條設回 1）：藏著的時候下一幀再藏一次
local function OnCandyStop(_, bar)
    if bar == nil then return end
    eligible[bar] = nil
    hidden[bar] = nil
    ReapplySoon()
end

HookCandy = function()
    if candyHooked then return end
    -- LibCandyBar 跟著 BigWigs 的外掛按需載入，轉接器啟動時可能還沒有：收到第一條條時再試
    local stub = rawget(_G, "LibStub")
    if stub == nil then return end
    local okStub, candy = pcall(stub, "LibCandyBar-3.0", true)
    if not okStub then return end
    if type(candy) ~= "table" or type(candy.RegisterCallback) ~= "function" then return end
    candyHooked = pcall(candy.RegisterCallback, candyOwner, "LibCandyBar_Stop", function(...)
        xpcall(OnCandyStop, ns.ReportError, ...)
    end)
end

-- 藏條用的兩個訊息：不收記錄，只登記條（跟收記錄那組分開註冊，見檔頭）
local HIDE_MESSAGES = {
    BigWigs_BarCreated    = OnBarCreated,
    BigWigs_BarEmphasized = OnBarEmphasized,
}

local hideWrapped = {}
for msg, fn in pairs(HIDE_MESSAGES) do
    hideWrapped[msg] = function(...)
        if not hideWanted then return end
        xpcall(fn, ns.ReportError, ...)
    end
end

local function RegisterHide(on)
    if on == hideRegistered then return end
    local l = Loader()
    if not l then return end
    if on then
        for msg, fn in pairs(hideWrapped) do
            l.RegisterMessage(hideOwner, msg, fn)
        end
        hideRegistered = true
    else
        if type(l.UnregisterMessage) == "function" then
            for msg in pairs(hideWrapped) do
                pcall(l.UnregisterMessage, hideOwner, msg)
            end
        end
        hideRegistered = false
    end
end

-- 藏原條的唯一入口（Sources.RefreshHide 叫）：跟收記錄的 Start／Stop 無關
local function SetHidden(want)
    want = want and true or false
    if want then
        RegisterHide(true)
        HookCandy()
    end
    if want == hideWanted and not retryAfterCombat then return end
    hideWanted = want
    retryAfterCombat = false
    ApplyAll()
    if want then
        ReapplySoon()
    else
        -- 不藏了：條都放回去之後忘掉（戰鬥中放不回去的留在 hidden，脫戰再放），訊息也拔掉
        wipe(eligible)
        RegisterHide(false)
    end
end

-- 藏著的條一條都沒有：選項開著就是「等條出現」
local function HideState()
    if next(hidden) ~= nil then return "yes" end
    return hideWanted and "waiting" or "no"
end

local combatFrame = CreateFrame("Frame")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatFrame:SetScript("OnEvent", function()
    if retryAfterCombat then
        retryAfterCombat = false
        xpcall(ApplyAll, ns.ReportError)
    end
end)

-- 收記錄那組（轉接器 Start／Stop 掛拔）
local wrapped = {}
for msg, fn in pairs(MESSAGES) do
    wrapped[msg] = function(...)
        if not active then return end
        xpcall(fn, ns.ReportError, ...)
        -- 任何條開始／停止／暫停都會讓 BigWigs 重排：藏著的下一幀再藏一次（沒在藏時 ReapplySoon 什麼都不做）
        ReapplySoon()
    end
end

SRC.Register(SOURCE, {
    Installed = function() return Loader() ~= nil end,
    Start = function()
        local l = Loader()
        for msg, fn in pairs(wrapped) do
            l.RegisterMessage(owner, msg, fn)
        end
        HookCandy()
        active = true
    end,
    Stop = function()
        active = false
        wipe(modIndex)
        -- 只停收記錄：藏原條另外由 SetHidden 管（eligible／hidden 不在這裡清，見檔頭）
        local l = Loader()
        if not l or type(l.UnregisterMessage) ~= "function" then return end
        for msg in pairs(wrapped) do
            pcall(l.UnregisterMessage, owner, msg)
        end
    end,
    Active = function() return active end,
    SetHidden = SetHidden,
    HideState = HideState,
})
