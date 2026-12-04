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
-- ⚠ DBM_TimerBegin 在這支**只掛一次**、DBM 在就掛（不管來源有沒有勾）：
--   「戰鬥中辨識」的 DBM 名稱也靠它。來源有勾才收成記錄、才掛其餘的回呼。
--
-- 不收：沒建條也不是純文字倒數的（isBarEnabled == false 且不是 textOnly）、
--       排隊邀請／戰場／重生（extratimer）、自訂計時（pizzatimer）、休息（break）、
--       名條專用的（cdnp／castnp、type 結尾是 np）。開怪倒數（pull）收，法術記成 "pull"，
--       跟其他來源的開怪倒數互相合併。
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
local active = false      -- 其餘回呼掛上了沒（來源有勾）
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

local function OnBegin(_, id, msg, timer, icon, simpType, spellId, _, _, keep, _, name,
                       _, _, _, ttype, _, maxTimer, isBarEnabled, textOnly)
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
        scratch.duration = S.PlainNumber(maxTimer) or timer
        scratch.expires = now + timer
        scratch.hold = S.ToBool(keep) == true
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
-- 其餘回呼：來源有勾才掛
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
        if rec then rec.name = name end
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
})

ns.RegisterCallback("Init", "sourceDBM", Hook)

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, _, addon)
    if addon == "DBM-Core" then Hook() end
end)
