local _, Cell = ...
local L = Cell.L
---@type CellFuncs
local F = Cell.funcs
---@class CellIndicatorFuncs
local I = Cell.iFuncs

local UnitGUID = UnitGUID
local UnitCanAttack = UnitCanAttack
local UnitIsOtherPlayersPet = UnitIsOtherPlayersPet
local UnitThreatSituation = UnitThreatSituation
local UnitAffectingCombat = UnitAffectingCombat
local UnitExists = UnitExists
local UnitName = UnitName

-------------------------------------------------
-- events
-------------------------------------------------
local nameplates = {
    -- nameplateUnitId = true,
}

local counts = {
    -- friendGUID = number of enemy nameplates targeting it, rebuilt every tick
}

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(self, event, ...)
    self[event](self, ...)
end)


function eventFrame:NAME_PLATE_UNIT_REMOVED(unit)
    nameplates[unit] = nil
end

-- fix from MiliUI: the "is it an enemy" test used to run here, once, when the plate appeared.
-- A unit that turns hostile afterwards (a duel starting, an NPC flipping after its dialogue, a
-- mind-controlled player) was left out until its plate went away and came back. The ticker asks
-- instead, see IsEnemy.
function eventFrame:NAME_PLATE_UNIT_ADDED(unit)
    if not unit then return end
    nameplates[unit] = true
end

local function IsEnemy(unit)
    local canAttack = UnitCanAttack(unit, "player")
    if not F.IsValueNonSecret(canAttack) or not canAttack then return false end
    local othersPet = UnitIsOtherPlayersPet(unit)
    if not F.IsValueNonSecret(othersPet) or othersPet then return false end
    return true
end

-- fix from MiliUI: second fallback for a secret target GUID, for enemy PLAYERS -- they have no
-- threat table, so ThreatTarget below can never answer for them, and battlegrounds / arenas are
-- this indicator's default zone. Player names stay readable during a PvP match, and
-- Cell.vars.names maps a member's name (same format as GetUnitName(unit, true)) to its unit.
-- A secret name is no key: nil, fail closed.
local function NameTarget(nameplate)
    local name, server = UnitName(nameplate.."target")
    if not name or not F.IsValueNonSecret(name) or not F.IsValueNonSecret(server) then return end
    if server and server ~= "" then name = name.."-"..server end
    local unit = Cell.vars.names[name]
    local guid = unit and UnitGUID(unit)
    if F.IsValueNonSecret(guid) then return guid end
end

-- fix from MiliUI: 12.x rewrote Blizzard's nameplates and the frame no longer carries
-- namePlateUnitToken (the token now sits in a Blizzard-internal field), so this scan handed
-- nil to NAME_PLATE_UNIT_ADDED for every plate and added nothing. Every enable, filter change
-- and loading screen wipes the list first, so the mobs already on screen stayed invisible to
-- the counter until their plate left and came back. Walk the documented unit tokens instead --
-- no frame field to drift.
local NAMEPLATE_TOKENS = {}
for i = 1, 40 do NAMEPLATE_TOKENS[i] = "nameplate" .. i end

local function ScanNameplates()
    for _, unit in ipairs(NAMEPLATE_TOKENS) do
        if UnitExists(unit) then
            eventFrame:NAME_PLATE_UNIT_ADDED(unit)
        end
    end
end

-- fix from MiliUI: 12.1 -- inside instances every enemy NPC is identity-restricted, and a
-- compound token is secret as soon as one link is, so UnitGUID("nameplateNtarget") comes back
-- secret for every nameplate there. The old loop skipped secrets, i.e. the counter read 0 in
-- every dungeon and raid -- exactly where it is wanted.
-- Fallback when the GUID is secret: a mob's target is the group member it is attacking, the one
-- whose threat status on it is 2 or 3 ("tanking"; at most one member per mob).
-- UnitThreatSituation(member, mob) stays readable there (nameplate threat colouring relies on
-- the same call); still gated -- a secret status just isn't counted (fail closed).
-- Mobs not yet in combat have no target to count either way. PvP / open world keep the exact
-- GUID path: players and non-restricted units answer UnitGUID in the clear.
local tanking = {
    -- friendGUID = unit, members tanking at least one mob, rebuilt per tick on demand
}

local function CollectTanking()
    wipe(tanking)
    for guid, unit in pairs(Cell.vars.guids) do
        -- no mob = the highest status over all threat tables: a cheap pre-filter, so the
        -- per-nameplate loop below only walks the few members anything is attacking
        local status = UnitThreatSituation(unit)
        if F.IsValueNonSecret(status) and status and status >= 2 then
            tanking[guid] = unit
        end
    end
end

local function ThreatTarget(nameplate)
    for guid, unit in pairs(tanking) do
        local status = UnitThreatSituation(unit, nameplate)
        if F.IsValueNonSecret(status) and status and status >= 2 then
            return guid
        end
    end
end

-- fix from MiliUI: each button reads its own unit and compares against what it already shows
-- (SetCount returns early when nothing changed). The old per-GUID push rewrote every button
-- 4x a second -- Show/Hide + SetText -- and on top of that F.HandleUnitButton compared every
-- spotlight frame against every member with UnitIsUnit.
-- Why not remember the last count per GUID and push only the changes: a button that changed
-- hands (roster shuffle, a spotlight retargeted) would keep its previous owner's number until
-- the new owner's count happened to change. Comparing at the button cannot go stale.
-- A secret GUID (spotlight on a restricted unit) is never a group member: 0, never a key.
local function UpdateButton(b)
    local unit = b.states and b.states.unit
    local guid = unit and UnitGUID(unit)
    local n = 0
    if F.IsValueNonSecret(guid) and guid then
        n = counts[guid] or 0
    end
    b.indicators.targetCounter:SetCount(n)
end

local ticker
local function StartTicker()
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(0.25, function()
        wipe(counts)

        -- check & calculate
        local tankingCollected
        for unit in pairs(nameplates) do
            local target
            if IsEnemy(unit) then
                target = UnitGUID(unit.."target")

                if not F.IsValueNonSecret(target) then
                    target = NameTarget(unit)

                    if not target then
                        -- fix from MiliUI: a mob out of combat has no threat table, so it cannot
                        -- be tanked by anyone -- skip it before walking the members. Unpulled
                        -- packs in nameplate range are most of the plates on a raid trash pull,
                        -- and each used to walk the whole tanking list for nothing. Only on this
                        -- path: the GUID path above still counts an enemy player who targets
                        -- someone before combat (PvP).
                        -- A secret answer falls through to the walk (the old behaviour).
                        local inCombat = UnitAffectingCombat(unit)
                        if not F.IsValueNonSecret(inCombat) or inCombat then
                            if not tankingCollected then
                                CollectTanking()
                                tankingCollected = true
                            end
                            target = ThreatTarget(unit)
                        end
                    end
                end
            end

            -- fix from MiliUI: no "is it in Cell.vars.guids" test any more -- each button looks
            -- its own guid up in counts (UpdateButton), so a target outside the group is a key
            -- nobody reads, while a member missing from that map used to lose its number.
            if target then
                counts[target] = (counts[target] or 0) + 1
            end
        end

        -- update indicator
        F.IterateAllUnitButtons(UpdateButton, true)
    end)
end

local function StopTicker()
    if ticker then ticker:Cancel() end
    ticker = nil
end

local counterEnabled, zoneFilters = false, {}
function eventFrame:PLAYER_ENTERING_WORLD()
    -- reset
    wipe(nameplates)
    wipe(counts)
    F.IterateAllUnitButtons(function(b)
        b.indicators.targetCounter:SetCount(0)
    end, true)

    local isIn, iType = IsInInstance()

    local isValidZone
    if not isIn or iType == "none" then
        isValidZone = zoneFilters["outdoor"]
    elseif iType == "pvp" or iType == "arena" then
        isValidZone = zoneFilters["pvp"]
    else -- party, raid, scenario
        isValidZone = zoneFilters["pve"]
    end

    if counterEnabled and isValidZone then
        eventFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        eventFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        ScanNameplates()
        StartTicker()
    else
        eventFrame:UnregisterEvent("NAME_PLATE_UNIT_ADDED")
        eventFrame:UnregisterEvent("NAME_PLATE_UNIT_REMOVED")
        StopTicker()
    end
end

function I.EnableTargetCounter(enabled)
    if enabled then
        eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        counterEnabled = true
    else
        eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        counterEnabled = false
    end
    eventFrame:PLAYER_ENTERING_WORLD() -- check now
end

function I.UpdateTargetCounterFilters(filters, noUpdate)
    if filters then zoneFilters = filters end
    if not noUpdate and counterEnabled then
        eventFrame:PLAYER_ENTERING_WORLD()
    end
end

-------------------------------------------------
-- CreateTargetCounter
-------------------------------------------------
function I.CreateTargetCounter(parent)
    local targetCounter = CreateFrame("Frame", parent:GetName().."TargetCounter", parent)
    parent.indicators.targetCounter = targetCounter
    targetCounter:Hide()

    local text = targetCounter:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    targetCounter.text = text
    -- stack:SetJustifyH("RIGHT")
    text:SetPoint("CENTER", 1, 0)

    function targetCounter:SetFont(font, size, outline, shadow)
        font = F.GetFont(font)

        local flags
        if outline == "None" then
            flags = ""
        elseif outline == "Outline" then
            flags = "OUTLINE"
        else
            flags = "OUTLINE,MONOCHROME"
        end

        text:SetFont(font, size, flags)

        if shadow then
            text:SetShadowOffset(1, -1)
            text:SetShadowColor(0, 0, 0, 1)
        else
            text:SetShadowOffset(0, 0)
            text:SetShadowColor(0, 0, 0, 0)
        end

        local point = targetCounter:GetPoint(1)
        text:ClearAllPoints()
        if string.find(point, "LEFT") then
            text:SetPoint("LEFT")
        elseif string.find(point, "RIGHT") then
            text:SetPoint("RIGHT")
        else
            text:SetPoint("CENTER")
        end
        targetCounter:SetSize(size+3, size+3)
    end

    targetCounter._SetPoint = targetCounter.SetPoint
    function targetCounter:SetPoint(point, relativeTo, relativePoint, x, y)
        text:ClearAllPoints()
        if string.find(point, "LEFT") then
            text:SetPoint("LEFT")
        elseif string.find(point, "RIGHT") then
            text:SetPoint("RIGHT")
        else
            text:SetPoint("CENTER")
        end
        targetCounter:_SetPoint(point, relativeTo, relativePoint, x, y)
    end

    function targetCounter:SetCount(n)
        -- fix from MiliUI: the ticker hands every button its count 4x a second; skip the
        -- Show/Hide + SetText when that is what it already shows. The IsShown half re-shows a
        -- counter something else hid (layout reload) even though the number did not change.
        if n == targetCounter.count and targetCounter:IsShown() == (n ~= 0) then return end
        targetCounter.count = n
        if n == 0 then
            targetCounter:Hide()
        else
            targetCounter:Show()
        end
        text:SetText(n)
    end

    function targetCounter:SetColor(r, g, b)
        text:SetTextColor(r, g, b)
    end
end
