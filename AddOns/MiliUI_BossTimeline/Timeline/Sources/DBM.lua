------------------------------------------------------------
-- 外部來源：DBM 自己的計時
--
-- DBM 的回呼（DBM:RegisterCallback，回呼第一個參數是事件名）：
--   DBM_TimerBegin(id, msg, timer, icon, simpType, spellId, colorId, modId, keep, fade, name, guid,
--                  timerCount, isPriority, type, hasVariance, maxTimer, isBarEnabled, textOnly, customColor)
--   DBM_TimerStop(id)／DBM_TimerPause(id)／DBM_TimerResume(id)／DBM_TimerUpdate(id, elapsed, total)
--   DBM_TimerUpdateName(id, name)／DBM_TimerUpdateIcon(id, icon)／DBM_Kill(mod)／DBM_Wipe(mod)
--
-- DBM 鏡射暴雪事件的那種條直接建條、不發 DBM_TimerBegin；會發的是首領模組寫死的計時
-- （對應某條暴雪事件，但回呼裡沒有事件 ID）與小怪／其他計時。對應哪條暴雪事件靠
-- Identify 的「同一幀＋時長」配對（I.OfferDBM），配到就記成 nativeID。
--
-- ⚠ DBM_TimerBegin 在這支**只掛一次**、DBM 在就掛（不管目前場景有沒有用 DBM）：
--   「戰鬥中辨識」的 DBM 名稱也靠它。轉接器啟動（目前場景用到 DBM）才收成記錄、才掛其餘的回呼。
--
-- 不收：沒建條也不是純文字倒數的（isBarEnabled == false 且不是 textOnly）、
--       排隊邀請／戰場／重生（extratimer）、自訂計時（pizzatimer）、休息（break）、
--       名條專用的（cdnp／castnp、type 結尾是 np）。開怪倒數（pull）收，法術記成 "pull"，
--       跟其他來源的開怪倒數互相合併。
--
-- 小怪計時：第 8 個參數 modId 用 DBM:GetModByName 查回模組，看 mod.isTrashMod；查不到就交給倉
-- （收進來那一刻不在首領戰裡就算小怪）。
--
-- 藏 DBM 原本的計時條（下半段）：
--   DBM 自己的「隱藏計時條」選項一開，計時根本不建、也不發 DBM_TimerBegin，時間軸就收不到——所以由我們藏。
--   DBM 的每一條（DBT_Bar_<n>）都建在同一個容器框底下（放大的那組也是，只是錨點換到另一個框），
--   把容器的透明度設成 0 就整組看不見；原值記著，還原時設回去。
--   條本身會吃滑鼠（工具提示、右鍵選單）：藏的時候逐條關掉，還原時照 DBM 自己的規則
--   （ClickThrough 沒開、或在移動模式）放回去。條是晚建、會回收重用的：每次建條（CreateBar 的後掛勾）、
--   收到計時回呼都補做一次，下一幀再做一次。
--   藏條跟「這個場景用哪個來源」脫鉤（見 Sources.HideWanted）：用到的只有一直掛著的 DBM_TimerBegin、
--   建條的後掛勾與脫戰重試，都不靠轉接器的 Start／Stop，所以來源不是 DBM、沒在收記錄時也藏得住。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local SRC = ns.Sources

ns.SourceDBM = {}
local D = ns.SourceDBM

local SOURCE = "dbm"

local SKIP_SIMPTYPE = {
    extratimer = true, pizzatimer = true, ["break"] = true, cdnp = true, castnp = true,
}

local hooked = false      -- DBM_TimerBegin 掛上了沒
local active = false      -- 其餘回呼掛上了沒（轉接器啟動）
local scratch = {}

local function DBMObject()
    local dbm = _G.DBM
    if type(dbm) == "table" and type(dbm.RegisterCallback) == "function" then return dbm end
end

-- DBM 的圖示常是數字字串（"237538"）：換成數字才交給 SetTexture
local function Icon(icon)
    local n = S.PlainNumber(icon)
    if n then return n end
    local t = S.PlainText(icon)
    if t then return tonumber(t) or t end
    return icon      -- 秘密值：原樣往下傳
end

local function Accept(id, timer, simpType, ttype, isBarEnabled, textOnly)
    if not id or not timer or timer <= 0 then return false end
    if simpType and SKIP_SIMPTYPE[simpType] then return false end
    if ttype and ttype:find("np$") then return false end
    if isBarEnabled == false and textOnly ~= true then return false end
    return true
end

-- modId → 是不是小怪模組；查不到回 nil（交給倉的後備判斷）
local function IsTrashMod(modId)
    modId = S.PlainText(modId) or S.PlainNumber(modId)
    local dbm = DBMObject()
    if modId == nil or not dbm or type(dbm.GetModByName) ~= "function" then return end
    local ok, mod = pcall(dbm.GetModByName, dbm, modId)
    if not ok or type(mod) ~= "table" then return end
    return mod.isTrashMod == true
end

local OnTimerSeen   -- 藏原條（下面定義）

local function OnBegin(_, id, msg, timer, icon, simpType, spellId, _, modId, keep, _, name,
                       _, timerCount, _, ttype, _, maxTimer, isBarEnabled, textOnly)
    if OnTimerSeen then OnTimerSeen() end
    local now = GetTime()
    timer = S.PlainNumber(timer)
    local plainID = S.PlainText(id)
    simpType = S.PlainText(simpType)
    local spell = S.PlainNumber(spellId)
    if simpType == "pull" then spell = "pull" end

    local dbmID
    if active and Accept(plainID, timer, simpType, S.PlainText(ttype),
            S.ToBool(isBarEnabled), S.ToBool(textOnly)) then
        wipe(scratch)
        scratch.name = msg
        scratch.icon = Icon(icon)
        scratch.spell = spell
        -- 第幾次：計數型計時器才有 timerCount，其他從明文文字尾端解析
        scratch.count = S.PlainNumber(timerCount) or SRC.TrailingCount(msg)
        -- 階段／過場／劇情／開戰計時：帶的法術 ID 是轉階段那一招，文字才是重點，不換成法術原名
        local tt = S.PlainText(ttype)
        scratch.keepName = (tt and (tt:find("^stage") or tt:find("^intermission")
            or tt == "roleplay" or tt == "combat")) and true or nil
        scratch.duration = S.PlainNumber(maxTimer) or timer
        scratch.expires = now + timer
        scratch.hold = S.ToBool(keep) == true
        -- ⚠ 不能寫成 `x and IsTrashMod() or nil`：查到 false 會被吃成 nil
        if spell ~= "pull" then scratch.trash = IsTrashMod(modId) end
        SRC.Upsert(SOURCE, plainID, scratch)
        dbmID = plainID
    end

    -- 配對（合併用）與「戰鬥中辨識」的名稱：Identify 決定要不要做
    local text = S.PlainText(name) or S.PlainText(msg)
    ns.Identify.OfferDBM({
        t = now, timer = timer, dbmID = dbmID,
        ident = text and {
            name = text, spell = type(spell) == "number" and spell or nil,
            icon = S.PlainNumber(icon) or S.PlainText(icon), source = "dbm",
        } or nil,
    })
end

------------------------------------------------------------
-- 其餘回呼：轉接器啟動才掛
------------------------------------------------------------
local function ID(id) return S.PlainText(id) end

local handlers = {
    DBM_TimerStop = function(_, id)
        id = ID(id)
        if id then SRC.Remove(SOURCE, id) end
    end,
    DBM_TimerPause = function(_, id)
        id = ID(id)
        if id then SRC.SetPaused(SOURCE, id, true) end
    end,
    DBM_TimerResume = function(_, id)
        id = ID(id)
        if id then SRC.SetPaused(SOURCE, id, false) end
    end,
    DBM_TimerUpdate = function(_, id, elapsed, total)
        id = ID(id)
        elapsed, total = S.PlainNumber(elapsed), S.PlainNumber(total)
        if not id or not total then return end
        local rem = total - (elapsed or 0)
        if rem <= 0 then
            SRC.Remove(SOURCE, id)
        else
            SRC.SetRemaining(SOURCE, id, rem, total)
        end
    end,
    DBM_TimerUpdateName = function(_, id, name)
        local rec = ID(id) and SRC.Get(SOURCE, ID(id))
        -- 新文字尾端沒有計數（或是秘密值）就沿用原本的
        if rec then SRC.Rename(rec, name, SRC.TrailingCount(name) or rec.count) end
    end,
    DBM_TimerUpdateIcon = function(_, id, icon)
        local rec = ID(id) and SRC.Get(SOURCE, ID(id))
        if rec then rec.icon = Icon(icon) end
    end,
    DBM_Kill = function() SRC.RemoveAll(SOURCE) end,
    DBM_Wipe = function() SRC.RemoveAll(SOURCE) end,
}

-- DBM 的取消註冊要拿同一個函式，所以包裝只建一次
local wrapped = {}
for event, fn in pairs(handlers) do
    wrapped[event] = function(...)
        xpcall(fn, ns.ReportError, ...)
    end
end

local function Hook()
    if hooked then return end
    local dbm = DBMObject()
    if not dbm then return end
    hooked = pcall(dbm.RegisterCallback, dbm, "DBM_TimerBegin", function(...)
        xpcall(OnBegin, ns.ReportError, ...)
    end)
end

function D.Hooked()
    return hooked
end

------------------------------------------------------------
-- 藏 DBM 原本的計時條（見檔頭）
------------------------------------------------------------
local hideWanted = false
local container            -- 我們藏住的容器框（nil＝沒藏）
local savedAlpha           -- 容器原本的透明度
local mouseOff = {}        -- [條的框] = true：滑鼠是我們關的
local retryAfterCombat = false
local createHooked = false
local applyQueued = false

local function DBT()
    local dbt = rawget(_G, "DBT")
    if type(dbt) == "table" then return dbt end
end

-- DBM 的條框依序叫 DBT_Bar_1、DBT_Bar_2…（回收重用、不刪）。parent 是 UIParent 的是設定介面的示範條，不算
local function EachBar(fn)
    local i = 1
    while true do
        local f = rawget(_G, "DBT_Bar_" .. i)
        if type(f) ~= "table" then return end
        local ok, parent = pcall(f.GetParent, f)
        if ok and parent and parent ~= UIParent then fn(f, parent) end
        i = i + 1
    end
end

local function FindContainer()
    local found
    EachBar(function(_, parent)
        if not found then found = parent end
    end)
    return found
end

-- DBM 自己的規則：ClickThrough 沒開、或在移動模式時條吃滑鼠
local function NativeMouse()
    local dbt = DBT()
    local opts = dbt and type(dbt.Options) == "table" and dbt.Options
    if not opts then return true end
    return (not opts.ClickThrough) or (dbt.movable and true or false)
end

local function Apply()
    if hideWanted then
        local c = container or FindContainer()
        if not c then return end           -- 還沒建過條：等計時回呼或建條再補
        if container ~= c then
            local okA, a = pcall(c.GetAlpha, c)
            savedAlpha = okA and S.PlainNumber(a) or 1
            container = c
        end
        if not pcall(c.SetAlpha, c, 0) then retryAfterCombat = true end
        EachBar(function(f, parent)
            if parent == c then
                if pcall(f.EnableMouse, f, false) then
                    mouseOff[f] = true
                else
                    retryAfterCombat = true
                end
            end
        end)
    else
        if container then
            if pcall(container.SetAlpha, container, savedAlpha or 1) then
                container, savedAlpha = nil, nil
            else
                retryAfterCombat = true
            end
        end
        if next(mouseOff) then
            local on = NativeMouse()
            for f in pairs(mouseOff) do
                if pcall(f.EnableMouse, f, on) then
                    mouseOff[f] = nil
                else
                    retryAfterCombat = true
                end
            end
        end
    end
end

local function SafeApply()
    xpcall(Apply, ns.ReportError)
end

-- 下一幀再做一次（同一幀裡 DBM 可能還沒把條建好、擺好）
local function ApplyNextFrame()
    if applyQueued then return end
    applyQueued = true
    C_Timer.After(0, function()
        applyQueued = false
        SafeApply()
    end)
end

-- 建條的後掛勾：只讀不改，藏著的時候把新條的滑鼠也關掉
local function HookCreate()
    if createHooked then return end
    local dbt = DBT()
    if not dbt or type(dbt.CreateBar) ~= "function" then return end
    createHooked = pcall(hooksecurefunc, dbt, "CreateBar", function()
        if hideWanted then
            SafeApply()
            ApplyNextFrame()
        end
    end)
end

-- 收到任何 DBM 計時（DBM_TimerBegin）時：條可能剛建好
OnTimerSeen = function()
    if not hideWanted then return end
    HookCreate()
    SafeApply()
    ApplyNextFrame()
end

local function SetHidden(want)
    want = want and true or false
    if want then
        Hook()          -- 一直掛著的那支（通常 Init／ADDON_LOADED 已經掛了；這裡只是保險）
        HookCreate()
    end
    if want == hideWanted and not retryAfterCombat then
        if want then SafeApply() end    -- 容器可能剛出現
        return
    end
    hideWanted = want
    retryAfterCombat = false
    Apply()
    if want then ApplyNextFrame() end
end

local function HideState()
    if not hideWanted then return container and "yes" or "no" end
    return container and "yes" or "waiting"
end

local combatFrame = CreateFrame("Frame")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatFrame:SetScript("OnEvent", function()
    if retryAfterCombat then
        retryAfterCombat = false
        SafeApply()
    end
end)

SRC.Register(SOURCE, {
    Installed = function() return DBMObject() ~= nil end,
    Start = function()
        Hook()
        local dbm = DBMObject()
        for event, fn in pairs(wrapped) do
            pcall(dbm.RegisterCallback, dbm, event, fn)
        end
        active = true
    end,
    Stop = function()
        active = false
        local dbm = DBMObject()
        if not dbm or type(dbm.UnregisterCallback) ~= "function" then return end
        for event, fn in pairs(wrapped) do
            pcall(dbm.UnregisterCallback, dbm, event, fn)
        end
    end,
    Active = function() return hooked and active end,
    SetHidden = SetHidden,
    HideState = HideState,
})

ns.RegisterCallback("Init", "sourceDBM", Hook)

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, addon)
    if addon == "DBM-Core" then Hook() end
end)
