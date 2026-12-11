local _, Cell = ...
local F = Cell.funcs

-- stolen from elvui
local hiddenParent = CreateFrame("Frame", nil, _G.UIParent)
hiddenParent:SetAllPoints()
hiddenParent:Hide()

local function HideFrame(frame)
    if not frame then return end

    frame:UnregisterAllEvents()
    frame:Hide()
    frame:SetParent(hiddenParent)

    local health = frame.healthBar or frame.healthbar
    if health then
        health:UnregisterAllEvents()
    end

    local power = frame.manabar
    if power then
        power:UnregisterAllEvents()
    end

    local spell = frame.castBar or frame.spellbar
    if spell then
        spell:UnregisterAllEvents()
    end

    local altpowerbar = frame.powerBarAlt
    if altpowerbar then
        altpowerbar:UnregisterAllEvents()
    end

    local buffFrame = frame.BuffFrame
    if buffFrame then
        buffFrame:UnregisterAllEvents()
    end

    local petFrame = frame.PetFrame
    if petFrame then
        petFrame:UnregisterAllEvents()
    end
end

-- Stock Cell called _G.UIParent:UnregisterEvent("GROUP_ROSTER_UPDATE") here (and in
-- HideBlizzardRaid), inherited from the ElvUI recipe this file is stolen from. Removed: it is
-- DEAD CODE. UIParent does not register that event -- in current retail the whole
-- Blizzard_UIParent addon is an 11-line stub with no OnEvent handler at all, and nothing in
-- Blizzard's UI source calls UIParent:RegisterEvent (verified by grep over wow-ui-source live:
-- 0 hits across 2551 files, against 2519 :RegisterEvent calls overall). The monolithic
-- UIParent_OnEvent that used to drive UIParent_ManageFramePositions is long gone.
--
-- So this is a no-op either way; it is deleted for being misleading, not for an effect.
-- NeeRgY's fork also drops it and credits it with fixing scenario/delve objective tracking --
-- that cannot be the mechanism, so if their fix is real it came from something else in their
-- HideBlizzard rewrite. Do not re-add this line expecting it to hide anything.
-- fix from MiliUI: ping marker (RaidFrames/PingMarker.lua) needs Blizzard's compact frames alive.
--
-- The marker is mirrored off the ping icon Blizzard keeps on each of ITS compact frames, so those
-- frames must still be laid out on every roster change (each one bound to the right unit) even
-- though nobody sees them. While the option is on we therefore only PARK things under the hidden
-- parent and leave the pieces that drive the layout registered:
--   * CompactRaidFrameManager keeps its events -- it is what runs the roster through the
--     container (the container's own events are still unregistered below, same as before)
--   * CompactPartyFrame keeps its events -- it refreshes its own member frames
-- With the option off this file behaves exactly as it always did: everything unregistered,
-- nothing runs in the background. The choice is read once at login (unregistering is one-way),
-- hence the reload prompt on the checkbox.
local function PingMarkerOn()
    return not (CellDB and CellDB["general"] and CellDB["general"]["pingMarker"] == false)
end

-- A parked frame must stay parked: with their events alive, Blizzard's own code can hand these
-- frames back to UIParent. Re-park on the next frame (never inside the hook -- that runs in
-- Blizzard's execution path) and only out of combat (they are protected).
local parkHooked = {}
local function Park(frame)
    frame:SetParent(hiddenParent)
    if parkHooked[frame] then return end
    parkHooked[frame] = true
    hooksecurefunc(frame, "SetParent", function(self, parent)
        if parent == hiddenParent then return end
        C_Timer.After(0, function()
            if self:GetParent() ~= hiddenParent and not InCombatLockdown() then
                self:SetParent(hiddenParent)
            end
        end)
    end)
end

function F.HideBlizzardParty()
    -- Midnight 12.0.0+ may have different party frame structure
    if _G.CompactPartyFrame then
        if PingMarkerOn() then
            Park(_G.CompactPartyFrame)
        else
            _G.CompactPartyFrame:UnregisterAllEvents()
            _G.CompactPartyFrame:SetParent(hiddenParent)
        end
    end

    if _G.PartyFrame then
        _G.PartyFrame:UnregisterAllEvents()
        _G.PartyFrame:SetScript("OnShow", nil)
        if _G.PartyFrame.PartyMemberFramePool then
            for frame in _G.PartyFrame.PartyMemberFramePool:EnumerateActive() do
                HideFrame(frame)
            end
        end
        HideFrame(_G.PartyFrame)
    else
        -- Legacy party frame fallback
        for i = 1, 4 do
            HideFrame(_G["PartyMemberFrame"..i])
            HideFrame(_G["CompactPartyMemberFrame"..i])
        end
        if _G.PartyMemberBackground then
            HideFrame(_G.PartyMemberBackground)
        end
    end
end

-- fix from MiliUI: Blizzard's main tank / main assist target frames repaint EVERY frame, hidden or not.
--
-- For each raid member flagged MAINTANK / MAINASSIST the container adds two extra frames -- that
-- member's target and target-of-target (CompactRaidFrameContainerMixin:AddFlaggedUnits) -- and
-- switches both to CompactUnitFrame_SetUpdateAllOnUpdate(frame, true), because there are no events
-- for "raid1targettarget". That helper is a parentless frame whose OnUpdate calls
-- CompactUnitFrame_UpdateAll(frame); Blizzard's own comment: "so UpdateAll is called even when the
-- frame is hidden". Parking the container therefore does not stop it.
--
-- Measured 2026-12-11 (boss trace, function level, 28-29 players): two tanks = 4 frames, three
-- flagged = 6, a full UpdateAll each, every frame -- 1.8-2.6 ms per frame, 5.6-9.3% of the fight's
-- wall time (inflated somewhat by the profiler itself), for frames nobody can see.
--
-- What we do: hide that helper frame. A hidden frame gets no OnUpdate, and visibility is plain
-- widget state -- no field of a Blizzard frame is written, no script is replaced (both would taint
-- whatever Blizzard code touches them next; see .claude/notes/wow-121-addon-code-in-secure-stack.md).
-- Blizzard only ever calls SetScript on the helper, never Show, so it stays stopped when the frame
-- is reused for another unit.
--   * the hook runs in Blizzard's execution path (the container's layout): it only queues, the
--     work happens on the next frame
--   * only frames that live in the raid container we parked -- the same function may be used on
--     compact frames elsewhere, and those are visible
--   * one-way until /reload, exactly like the rest of this file
local tankTargetQueue, tankTargetArmed, tankTargetHooked = {}, false, false

-- The helper of a frame we are allowed to stop, or nil. Runs under pcall: the function we hook is
-- shared by every compact frame, and some of those (nameplates) can be forbidden objects.
local function TankTargetTicker(frame, container)
    if frame:IsForbidden() or frame:GetParent() ~= container then return nil end
    return frame.onUpdateFrame                          -- read only
end

local function StopTankTargetTicks()
    tankTargetArmed = false
    local container = _G.CompactRaidFrameContainer
    for frame in pairs(tankTargetQueue) do
        tankTargetQueue[frame] = nil
        if container then
            local ok, ticker = pcall(TankTargetTicker, frame, container)
            if ok and ticker then ticker:Hide() end
        end
    end
end

local function QueueTankTarget(frame)
    tankTargetQueue[frame] = true
    if not tankTargetArmed then
        tankTargetArmed = true
        C_Timer.After(0, StopTankTargetTicks)
    end
end

local function HookTankTargetTicks()
    if tankTargetHooked or type(_G.CompactUnitFrame_SetUpdateAllOnUpdate) ~= "function" then return end
    tankTargetHooked = true
    hooksecurefunc("CompactUnitFrame_SetUpdateAllOnUpdate", function(frame, doUpdate)
        if doUpdate and type(frame) == "table" then QueueTankTarget(frame) end
    end)
    -- frames switched on before this hook existed (a /reload inside a raid)
    pcall(function()
        local container = _G.CompactRaidFrameContainer
        local list = container and container.flowFrames
        if type(list) ~= "table" then return end
        for i = 1, #list do
            local frame = list[i]                       -- unit frames, group frames, and "linebreak" strings
            if type(frame) == "table" and frame.onUpdateFrame then QueueTankTarget(frame) end
        end
    end)
end

-- Same dead UIParent:UnregisterEvent call removed here too. See the note above.
function F.HideBlizzardRaid()
    if _G.CompactRaidFrameContainer then
        _G.CompactRaidFrameContainer:UnregisterAllEvents()
        if PingMarkerOn() then
            Park(_G.CompactRaidFrameContainer)
        else
            _G.CompactRaidFrameContainer:SetParent(hiddenParent)
        end
        HookTankTargetTicks()
    end
end

function F.HideBlizzardRaidManager()
    -- ping marker on: park only, keep the manager running (see PingMarkerOn above)
    if PingMarkerOn() then
        if _G.CompactRaidFrameManager then Park(_G.CompactRaidFrameManager) end
        return
    end

    if CompactRaidFrameManager_SetSetting then
        CompactRaidFrameManager_SetSetting("IsShown", "0")
    end

    if _G.CompactRaidFrameManager then
        _G.CompactRaidFrameManager:UnregisterAllEvents()
        _G.CompactRaidFrameManager:SetParent(hiddenParent)
    end
end
