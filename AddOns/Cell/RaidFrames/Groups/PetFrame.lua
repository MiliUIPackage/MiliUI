local _, Cell = ...
local L = Cell.L
local F = Cell.funcs
local B = Cell.bFuncs
local A = Cell.animations
local P = Cell.pixelPerfectFuncs

local tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY

-------------------------------------------------
-- fix from MiliUI: "compact row" pets
-------------------------------------------------
--! Two ways to show pets, per layout (layout.pet.compact):
--!   compact (default)  small chips -- name and health, in the owner's class colour -- packed
--!                      together and docked to the end of the group. One header for solo,
--!                      party, arena and raid: this file's, which already lists only the pets
--!                      that exist, in group order, and repacks itself in combat.
--!   large              how it always was: full unit buttons, beside each member (party,
--!                      solo) or in this file's free-standing frame (raid, "detached").
--!
--! ⚠ The key is read as "not false". A layout saved before it existed has nil, and those get
--! the new look as well (the user's decision). nil and true differ in ONE place: a raid pet
--! frame the player had already dragged somewhere stays there -- see IsDocked -- until they
--! pick a style themselves.
function F.IsPetCompact(layout)
    return layout["pet"]["compact"] ~= false
end

--! Do pets sit in a button of their own beside each member? Everything that reserves room
--! for that column asks here.
function F.ArePetsBesideMembers(layout)
    local pet = layout["pet"]
    return pet["partyEnabled"] and not pet["partyDetached"] and not F.IsPetCompact(layout)
end

--! Do the pets of the CURRENT group live in this file's header? Then that is where a pet
--! unit's button is, not in the (hidden) one beside its owner.
function F.ArePetsInPetFrame()
    local layout = Cell.vars.currentLayoutTable
    if not layout then return false end
    local pet = layout["pet"]
    if Cell.vars.groupType == "solo" then
        return pet["soloEnabled"] and F.IsPetCompact(layout)
    elseif Cell.vars.groupType == "party" or Cell.vars.inBattleground == 5 then
        return pet["partyEnabled"] and (pet["partyDetached"] or F.IsPetCompact(layout))
    end
    return pet["raidEnabled"]
end

--! Does the pet frame have a place of its own on the screen -- something to drag, and to show
--! in the layout preview? The large one always; a compact one when "Detached" asks for it, or
--! where a raid pet frame had been dragged before there was a choice.
function F.IsPetFrameFree(layout)
    local pet = layout["pet"]
    if not F.IsPetCompact(layout) then return true end
    if pet["partyDetached"] then return pet["partyEnabled"] or pet["raidEnabled"] end
    return pet["raidEnabled"] and pet["compact"] == nil and #pet["position"] > 0
end

local petFrame = CreateFrame("Frame", "CellPetFrame", Cell.frames.mainFrame, "SecureHandlerAttributeTemplate")
Cell.frames.petFrame = petFrame

-------------------------------------------------
-- anchor
-------------------------------------------------
local anchorFrame = CreateFrame("Frame", "CellPetAnchorFrame", petFrame, "BackdropTemplate")
Cell.frames.petFrameAnchor = anchorFrame
anchorFrame:SetPoint("TOPLEFT", CellParent, "CENTER")
anchorFrame:SetMovable(true)
anchorFrame:SetClampedToScreen(true)
-- Cell.StylizeFrame(anchorFrame, {1, 0, 0, 0.4})

local hoverFrame = CreateFrame("Frame", nil, petFrame)
hoverFrame:SetPoint("TOP", anchorFrame, 0, 1)
hoverFrame:SetPoint("BOTTOM", anchorFrame, 0, -1)
hoverFrame:SetPoint("LEFT", anchorFrame, -1, 0)
hoverFrame:SetPoint("RIGHT", anchorFrame, 1, 0)

A.ApplyFadeInOutToMenu(anchorFrame, hoverFrame)

local dumb = Cell.CreateButton(anchorFrame, nil, "accent", {20, 10}, false, true)
dumb:Hide()
dumb:SetFrameStrata("MEDIUM")
dumb:SetAllPoints(anchorFrame)
dumb:SetScript("OnDragStart", function()
    F.StartAnchorMoving(anchorFrame, function()
        P.SavePosition(anchorFrame, Cell.vars.currentLayoutTable["pet"]["position"])
    end)
end)
dumb:SetScript("OnDragStop", function()
    F.StopAnchorMoving()
end)
dumb:HookScript("OnEnter", function()
    hoverFrame:GetScript("OnEnter")(hoverFrame)
    CellTooltip:SetOwner(dumb, "ANCHOR_NONE")
    CellTooltip:SetPoint(tooltipPoint, dumb, tooltipRelativePoint, tooltipX, tooltipY)
    CellTooltip:AddLine(L["Pets"])
    CellTooltip:Show()
end)
dumb:HookScript("OnLeave", function()
    hoverFrame:GetScript("OnLeave")(hoverFrame)
    CellTooltip:Hide()
end)

local docked = false -- compact and hanging off the group: there is nothing to drag

local function UpdateAnchor()
    local show
    if docked then
        show = false
    elseif Cell.vars.currentLayoutTable["pet"]["raidEnabled"]
    or (Cell.vars.currentLayoutTable["pet"]["partyEnabled"] and Cell.vars.currentLayoutTable["pet"]["partyDetached"]) then
        show = Cell.unitButtons.pet[1]:IsShown()
    end

    hoverFrame:EnableMouse(show)
    if show then
        dumb:Show()
        if CellDB["general"]["fadeOut"] then
            if hoverFrame:IsMouseOver() then
                anchorFrame.fadeIn:Play()
            else
                anchorFrame.fadeOut:GetScript("OnFinished")(anchorFrame.fadeOut)
            end
        end
    else
        dumb:Hide()
    end
end

-------------------------------------------------
-- header
-------------------------------------------------
local header = CreateFrame("Frame", "CellPetFrameHeader", petFrame, "SecureGroupPetHeaderTemplate")
header:SetAllPoints(petFrame)

header:SetAttribute("initialConfigFunction", [[
    --! button for pet/vehicle only, toggleForVehicle MUST be false
    self:SetAttribute("toggleForVehicle", false)

    -- RegisterUnitWatch(self)

    -- local header = self:GetParent()
    -- self:SetWidth(header:GetAttribute("buttonWidth") or 66)
    -- self:SetHeight(header:GetAttribute("buttonHeight") or 46)
]])

function header:UpdateButtonUnit(bName, unit)
    if not unit then return end
    Cell.unitButtons.pet.units[unit] = _G[bName]
    _G[bName].isGroupPet = true
end

header:SetAttribute("_initialAttributeNames", "refreshUnitChange")
header:SetAttribute("_initialAttribute-refreshUnitChange", [[
    self:GetParent():CallMethod("UpdateButtonUnit", self:GetName(), self:GetAttribute("unit"))
]])

header:SetAttribute("template", "CellUnitButtonTemplate")
header:SetAttribute("point", "TOP")
header:SetAttribute("columnAnchorPoint", "LEFT")
header:SetAttribute("unitsPerColumn", 5)
header:SetAttribute("showPlayer", true) -- show player pet while not in a raid

if Cell.isRetail then
    header:SetAttribute("maxColumns", 4)
    --! make needButtons == 20
    header:SetAttribute("startingIndex", -19)
else
    header:SetAttribute("maxColumns", 5)
    --! make needButtons == 25
    header:SetAttribute("startingIndex", -24)
end
header:Show()
header:SetAttribute("startingIndex", 1)

for i, b in ipairs(header) do
    Cell.unitButtons.pet[i] = b
    -- b.type = "pet" -- layout setup
    b.isPetFrameButton = true
    -- fix from MiliUI: whoever steps around the pets (the click-casting hints) hears about it
    b:HookScript("OnShow", function() Cell.Fire("PetChipsChanged") end)
    b:HookScript("OnHide", function() Cell.Fire("PetChipsChanged") end)
end

-- update mover
header[1]:HookScript("OnShow", function()
    UpdateAnchor()
end)
header[1]:HookScript("OnHide", function()
    UpdateAnchor()
end)

-------------------------------------------------
-- functions
-------------------------------------------------
local function UpdatePosition()
    petFrame:ClearAllPoints()
    -- NOTE: detach from spotlightPreviewAnchor
    P.LoadPosition(anchorFrame, Cell.vars.currentLayoutTable["pet"]["position"])

    local anchor
    if Cell.vars.currentLayoutTable["pet"]["sameArrangementAsMain"] then
        anchor = Cell.vars.currentLayoutTable["main"]["anchor"]
    else
        anchor = Cell.vars.currentLayoutTable["pet"]["anchor"]
    end

    if CellDB["general"]["menuPosition"] == "top_bottom" then
        P.Size(anchorFrame, 20, 10)
        if anchor == "BOTTOMLEFT" then
            petFrame:SetPoint("BOTTOMLEFT", anchorFrame, "TOPLEFT", 0, 4)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "TOPLEFT", "BOTTOMLEFT", 0, -3
        elseif anchor == "BOTTOMRIGHT" then
            petFrame:SetPoint("BOTTOMRIGHT", anchorFrame, "TOPRIGHT", 0, 4)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "TOPRIGHT", "BOTTOMRIGHT", 0, -3
        elseif anchor == "TOPLEFT" then
            petFrame:SetPoint("TOPLEFT", anchorFrame, "BOTTOMLEFT", 0, -4)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "BOTTOMLEFT", "TOPLEFT", 0, 3
        elseif anchor == "TOPRIGHT" then
            petFrame:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMRIGHT", 0, -4)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "BOTTOMRIGHT", "TOPRIGHT", 0, 3
        end
    else
        P.Size(anchorFrame, 10, 20)
        if anchor == "BOTTOMLEFT" then
            petFrame:SetPoint("BOTTOMLEFT", anchorFrame, "BOTTOMRIGHT", 4, 0)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "BOTTOMRIGHT", "BOTTOMLEFT", -3, 0
        elseif anchor == "BOTTOMRIGHT" then
            petFrame:SetPoint("BOTTOMRIGHT", anchorFrame, "BOTTOMLEFT", -4, 0)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "BOTTOMLEFT", "BOTTOMRIGHT", 3, 0
        elseif anchor == "TOPLEFT" then
            petFrame:SetPoint("TOPLEFT", anchorFrame, "TOPRIGHT", 4, 0)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "TOPRIGHT", "TOPLEFT", -3, 0
        elseif anchor == "TOPRIGHT" then
            petFrame:SetPoint("TOPRIGHT", anchorFrame, "TOPLEFT", -4, 0)
            tooltipPoint, tooltipRelativePoint, tooltipX, tooltipY = "TOPLEFT", "TOPRIGHT", 3, 0
        end
    end

    UpdateAnchor()
end

local function UpdateMenu(which)
    if not which or which == "lock" then
        if CellDB["general"]["locked"] then
            dumb:RegisterForDrag()
        else
            dumb:RegisterForDrag("LeftButton")
        end
    end

    if not which or which == "fadeOut" then
        if CellDB["general"]["fadeOut"] then
            anchorFrame.fadeOut:Play()
        else
            anchorFrame.fadeIn:Play()
        end
    end

    if which == "position" and not docked then
        UpdatePosition()
    end
end
Cell.RegisterCallback("UpdateMenu", "PetFrame_UpdateMenu", UpdateMenu)

-------------------------------------------------
-- fix from MiliUI: compact pets -- geometry
-------------------------------------------------
--! What the chips look like for a group, as plain numbers; nothing here touches a frame.
--!
--! They are cut to the width of what is above them, so both edges line up whatever else is
--! switched on:
--!   party   two to a row across member + target; one to a row, as wide as the member, when
--!           the target tool is off (or leaves too little room for two names)
--!   raid    one under each group column
--!   a group that runs sideways: one under each member
--! ⚠ Cut from the SETTINGS, never from who has a target right now: a chip must not change size
--! because somebody's target died.
local CHIP_MIN_HALF = 70 -- a name of four characters and "100%"
local CHIP_GAP = 3 -- between the group and the chips
local CHIP_MAX_ROWS_RAID = 3 -- how much room to ask for; more than this many rows is rare

local function GetChipMetrics(layout, groupType, columns)
    local main = layout["main"]
    local width, height = unpack(main["size"])
    local m = {
        perRow = 1, width = width, shift = 0,
        height = Clamp(floor(height * 0.34 + 0.5), 14, 22),
        gapX = Clamp(main["spacingX"], -1, 3),
        gapY = Clamp(main["spacingY"], -1, 3),
        depthExtra = 0, -- what sticks out past the members on the far side
        nearExtra = 0, -- ... and on the near one
    }
    local vertical = main["orientation"] == "vertical"
    local right = strfind(main["anchor"], "RIGHT$")
    local top = strfind(main["anchor"], "^TOP")

    if groupType == "solo" then
        return m
    end

    if groupType == "free" then
        -- in a frame of their own there is nothing to line up with
        m.perRow = 2
    elseif groupType == "party" and vertical then
        if F.GetPartyTargetsSide(layout) then
            local g = F.GetPartyTargetGeometry(layout)
            local reach = max(g.spacing + g.width, 0)
            local block = width + reach
            m.block = block
            if (block - m.gapX) / 2 >= CHIP_MIN_HALF then
                m.perRow = 2
            else
                m.width = block
            end
            -- the chips start at the edge the layout grows from, and the block may reach past it
            if right and not g.before then
                m.shift = reach
            elseif not right and g.before then
                m.shift = -reach
            end
        end
    elseif not vertical then
        m.perRow = groupType == "party" and 5 or columns or 5
        m.gapX = main["spacingX"]
        if groupType == "party" and F.GetPartyTargetsSide(layout) then
            local g = F.GetPartyTargetGeometry(layout)
            local reach = max(g.spacing + g.height, 0)
            -- before = above the member
            if g.before == (top and true or false) then m.nearExtra = reach else m.depthExtra = reach end
        end
    else
        m.perRow = max(columns or 1, 1)
        m.gapX = main["spacingX"]
    end
    return m
end
F.GetPetChipMetrics = GetChipMetrics

--! How many columns the raid takes up, and how deep it is past its first button. The groups
--! that are there, not the groups the layout allows: a 20 man raid in an eight-group layout
--! has four columns. (Groups keep their slot even when empty, hence the LAST one.)
local function GetRaidBlock(layout)
    local main = layout["main"]
    local width, height = unpack(main["size"])
    local spacingX, spacingY = main["spacingX"], main["spacingY"]
    local vertical = main["orientation"] == "vertical"
    local members = max(GetNumGroupMembers(), 1)

    if main["combineGroups"] then
        local lines = Clamp(ceil(members / main["unitsPerColumn"]), 1, main["maxColumns"])
        local perLine = min(members, main["unitsPerColumn"])
        if vertical then
            return lines, perLine * height + (perLine - 1) * spacingY
        end
        return main["unitsPerColumn"], lines * height + (lines - 1) * spacingY
    end

    local present = {}
    for i = 1, members do
        local _, _, subgroup = GetRaidRosterInfo(i)
        if subgroup then present[subgroup] = true end
    end
    local last, shown = 1, 0
    for group, isShown in ipairs(layout["groupFilter"]) do
        if isShown then
            shown = shown + 1
            if present[group] then last = shown end
        end
    end

    local groupsPerLine = max(main["maxColumns"], 1)
    local lines = ceil(last / groupsPerLine)
    if vertical then
        local depth = lines * (height * 5 + spacingY * 4) + (lines - 1) * (spacingY + main["groupSpacing"])
        return min(last, groupsPerLine), depth
    end
    local rows = min(last, groupsPerLine)
    return 5, rows * height + (rows - 1) * spacingY
end

-------------------------------------------------
-- compact pets -- placing
-------------------------------------------------
local appliedCompact -- signature of what is on screen; nil while the pets are large

--! Docked = hanging off the group. Not when the player asked for a frame of its own
--! ("Detached"), and not for a raid pet frame dragged somewhere before there was a choice.
local function IsDocked(layout)
    local pet = layout["pet"]
    if Cell.vars.groupType == "solo" then return true end
    if pet["partyDetached"] then return false end
    if Cell.vars.groupType == "raid" and Cell.vars.inBattleground ~= 5
        and pet["compact"] == nil and #pet["position"] > 0 then
        return false
    end
    return true
end

--! Which end of the group: the far one, where the group grows to -- unless that would run off
--! the screen and the other end has more room. The near end is where Cell's menu button is,
--! so there the chips start on the far side of it.
--! Measured against a FULL party, not the one that happens to be there: the pets must not
--! change ends because a fifth player joined.
local function ChooseEnd(layout, m, depth, rows)
    local main = Cell.frames.mainFrame
    local top, bottom = main:GetTop(), main:GetBottom()
    local screenTop, screenBottom = CellParent:GetTop(), CellParent:GetBottom()
    local clear = max(CellDB["general"]["menuPosition"] == "top_bottom" and 18 or CHIP_GAP, m.nearExtra + CHIP_GAP)
    if not (top and bottom and screenTop and screenBottom) then return false, clear end

    local need = rows * (m.height + m.gapY) + CHIP_GAP
    local far, near
    if strfind(layout["main"]["anchor"], "^TOP") then
        far = top - depth - m.depthExtra - screenBottom
        near = screenTop - top - clear
    else
        far = screenTop - bottom - depth - m.depthExtra
        near = bottom - screenBottom - clear
    end
    return far < need and near > far, clear
end

local function GetDockFrame(layout)
    if Cell.vars.groupType == "solo" then
        return CellSoloFramePlayer
    elseif Cell.vars.groupType == "party" then
        --! the header, not the main frame: it is as long as the party is, and Blizzard's
        --! secure code keeps it so in combat
        return CellPartyFrameHeader
    elseif layout["main"]["combineGroups"] then
        return CellRaidFrameHeader0
    end
    return Cell.frames.mainFrame
end

local compactEvents = CreateFrame("Frame")

--! Everything here is a protected action. Called from UpdateLayout (out of combat by
--! contract) and from the events below, which wait for the fight to end.
local function ApplyCompact(force)
    local layout = Cell.vars.currentLayoutTable
    if not layout or Cell.vars.isHidden or not F.IsPetCompact(layout) then return end
    if InCombatLockdown() then
        compactEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    local groupType = Cell.vars.groupType
    local main = layout["main"]
    local width, height = unpack(main["size"])
    local isDocked = IsDocked(layout)

    local columns, depth, rows
    if groupType == "raid" then
        columns, depth = GetRaidBlock(layout)
    elseif groupType == "party" and main["orientation"] == "vertical" then
        depth = height * 5 + main["spacingY"] * 4
    else
        depth = height
    end
    local m = GetChipMetrics(layout, isDocked and groupType or "free", columns)
    if groupType == "solo" then
        rows = 1
    elseif groupType == "party" then
        rows = ceil(5 / m.perRow)
    else
        rows = CHIP_MAX_ROWS_RAID
    end

    local near, clear = false, 0
    if isDocked then near, clear = ChooseEnd(layout, m, depth, rows) end

    local anchor = main["anchor"]
    local signature = table.concat({
        groupType, tostring(isDocked), tostring(near), clear, anchor, depth,
        m.perRow, m.width, m.block or 0, m.shift, m.height, m.gapX, m.gapY, m.depthExtra, P.Scale(1),
    }, "|")
    if not force and signature == appliedCompact then return end
    appliedCompact = signature
    docked = isDocked

    local side = strfind(anchor, "RIGHT$") and "RIGHT" or "LEFT"
    local startEdge = strfind(anchor, "^TOP") and "TOP" or "BOTTOM" -- where the group starts
    local endEdge = startEdge == "TOP" and "BOTTOM" or "TOP"
    local away = startEdge == "TOP" and -1 or 1 -- from the start of the group to its end
    --! the edge the chips grow FROM: the one facing the group
    local face = near and endEdge or startEdge

    -- size
    local gapX, gapY = P.Scale(m.gapX), P.Scale(m.gapY)
    local chipHeight = P.Scale(m.height)
    local first = P.Scale(m.width)
    local second = first
    if m.perRow == 2 and m.block then
        --! the second chip takes what is left, so the right edge lands on the block's own pixel
        --! instead of one beside it
        local g = F.GetPartyTargetGeometry(layout)
        local block = P.Scale(width) + P.Scale(g.spacing) + P.Scale(g.width)
        first = P.Scale((block - gapX) / 2)
        second = block - gapX - first
    end
    for i, b in ipairs(header) do
        local w = (m.perRow == 2 and i % 2 == 0) and second or first
        b.width, b.height = w, m.height
        b:SetSize(w, chipHeight)
        b:ClearAllPoints()
        -- NOTE: SetOrientation BEFORE SetPowerSize
        B.SetOrientation(b, "horizontal", false)
        B.SetPowerSize(b, 0)
        B.LayoutPartyTargetText(b)
    end

    -- frame
    P.Size(petFrame, m.width, m.height)
    petFrame:ClearAllPoints()
    if isDocked then
        local dock = GetDockFrame(layout)
        local x = P.Scale(m.shift)
        if near then
            petFrame:SetPoint(face..side, dock, startEdge..side, x, -away * P.Scale(clear))
        else
            local y = P.Scale(CHIP_GAP) + P.Scale(m.depthExtra)
            --! separate raid groups have no frame that spans them all: count from the first one
            if dock == Cell.frames.mainFrame then y = y + P.Scale(depth - height) end
            petFrame:SetPoint(face..side, dock, endEdge..side, x, away * y)
        end
        UpdateAnchor()
    else
        UpdatePosition()
    end

    -- header: rows of perRow, growing away from the group
    --! One corner and not SetAllPoints: the header then sizes itself to the pets that are out,
    --! which is what the battle-res timer sits on when the chips are up beside the menu.
    header:ClearAllPoints()
    header:SetPoint(face..side, petFrame)
    --! every attribute re-runs the whole header; hold that back until the last one
    header:SetAttribute("_ignore", true)
    header:SetAttribute("minWidth", 0.1)
    header:SetAttribute("minHeight", 0.1)
    header:SetAttribute("point", side)
    header:SetAttribute("columnAnchorPoint", face)
    header:SetAttribute("xOffset", side == "LEFT" and gapX or -gapX)
    header:SetAttribute("yOffset", 0)
    header:SetAttribute("columnSpacing", gapY)
    header:SetAttribute("maxColumns", 20)
    header:SetAttribute("_ignore", nil)
    header:SetAttribute("unitsPerColumn", m.perRow)

    Cell.Fire("PetDockChanged")
end

--! For the battle-res timer: the frame to stand on while the chips have its usual spot.
function F.GetPetDockBesideMenu()
    if appliedCompact and docked and strmatch(appliedCompact, "^[^|]*|true|true") and petFrame:IsShown() then
        return header
    end
end

--! Late, and once per burst: the headers lay their buttons out after the event, and nothing
--! has a rect yet when a layout is applied at login.
local compactTimer
local function ScheduleCompact()
    if compactTimer then return end
    compactTimer = C_Timer.NewTimer(0.2, function()
        compactTimer = nil
        ApplyCompact()
    end)
end
compactEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
compactEvents:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
    ScheduleCompact()
end)
Cell.RegisterCallback("UpdateLayout", "PetFrame_ScheduleCompact", ScheduleCompact)
Cell.RegisterCallback("UpdateMenu", "PetFrame_CompactMenu", function(which)
    if which == "position" then ScheduleCompact() end
end)
Cell.RegisterCallback("UpdateTools", "PetFrame_PartyTargets", function(which)
    -- the chips are as wide as member + target
    if not which or which == "partyTargets" then ScheduleCompact() end
end)
hooksecurefunc(F, "StopAnchorMoving", ScheduleCompact) -- dragged to where the other end fits better

--! Chips are trimmed unit buttons (UnitButton.lua: isTrimmed / isPetChip). The same twenty
--! buttons serve both looks, so switching re-runs their indicator setup.
--! Alone there can only ever be one pet: the other nineteen are set up when a group comes
--! along, not at every solo login.
local function SetChips(enable)
    for i, b in ipairs(header) do
        if (b.isPetChip or false) ~= enable then
            b.isPetChip = enable
            b.isTrimmed = enable
            b._ptFitted = enable
            b._needsReinit = true
        end
        if b._needsReinit and (i == 1 or Cell.vars.groupType ~= "solo") then
            b._needsReinit = nil
            B.ReinitIndicators(b)
            B.RefreshUnitEvents(b) -- a chip does not listen for absorbs and the like
        end
    end
end

-- which units the header lists, and whether there is anything to show at all
local function UpdateShownUnits(layout)
    local pet = layout["pet"]
    local solo, party, raid = false, false, false
    if Cell.vars.groupType == "solo" then
        solo = F.ArePetsInPetFrame()
    elseif Cell.vars.inBattleground == 5 then -- arena: the team is a raid
        raid = F.ArePetsInPetFrame()
    elseif Cell.vars.groupType == "party" then
        party = F.ArePetsInPetFrame()
    else
        raid = pet["raidEnabled"]
    end
    header:SetAttribute("showSolo", solo and true or false)
    header:SetAttribute("showParty", party and true or false)
    header:SetAttribute("showRaid", raid and true or false)
    if solo or party or raid then
        petFrame:Show()
    else
        petFrame:Hide()
    end
end

local function PetFrame_UpdateLayout(layout, which)
    -- fix from MiliUI: solo pets live here too when they are compact
    local solo = Cell.vars.groupType == "solo"

    -- visibility
    if Cell.vars.isHidden or (solo and not F.ArePetsInPetFrame()) then
        UnregisterAttributeDriver(petFrame, "state-visibility")
        petFrame:Hide()
        return
    end
    if solo then
        -- [vehicleui]: the player's own button is showing the vehicle already
        RegisterAttributeDriver(petFrame, "state-visibility", "[@raid1,exists] hide;[@party1,exists] hide;[vehicleui] hide;show")
    else
        RegisterAttributeDriver(petFrame, "state-visibility", "[@raid1,exists] show;[@party1,exists] show;hide")
    end

    -- update
    layout = CellDB["layouts"][layout]

    -- fix from MiliUI: compact pets share nothing with the large ones but the header
    SetChips(F.IsPetCompact(layout))
    if F.IsPetCompact(layout) then
        UpdateShownUnits(layout)
        ApplyCompact(true)
        return
    end
    if appliedCompact or which == "pet" then
        which = nil -- coming back from compact: everything below has been overwritten
        appliedCompact = nil
        docked = false
        header:ClearAllPoints()
        header:SetAllPoints(petFrame)
        Cell.Fire("PetDockChanged")
    end

    if not which or strfind(which, "size$") or strfind(which, "power$") or which == "barOrientation" then
        local width, height, powerSize

        if layout["pet"]["sameSizeAsMain"] then
            width, height = unpack(layout["main"]["size"])
            powerSize = layout["main"]["powerSize"]
        else
            width, height = unpack(layout["pet"]["size"])
            powerSize = layout["pet"]["powerSize"]
        end

        P.Size(petFrame, width, height)

        -- header:SetAttribute("buttonWidth", P.Scale(width))
        -- header:SetAttribute("buttonHeight", P.Scale(height))

        for i, b in ipairs(header) do
            if not which or strfind(which, "size$") then
                P.Size(b, width, height)
            end

            -- NOTE: SetOrientation BEFORE SetPowerSize
            if not which or which == "barOrientation" then
                B.SetOrientation(b, layout["barOrientation"][1], layout["barOrientation"][2])
            end

            if not which or strfind(which, "power$") or which == "barOrientation" or which == "powerFilter" then
                B.SetPowerSize(b, powerSize)
            end
        end
    end

    if not which or strfind(which, "arrangement$") then
        local orientation, anchor, spacingX, spacingY
        if layout["pet"]["sameArrangementAsMain"] then
            orientation = layout["main"]["orientation"]
            anchor = layout["main"]["anchor"]
            spacingX = layout["main"]["spacingX"]
            spacingY = layout["main"]["spacingY"]
        else
            orientation = layout["pet"]["orientation"]
            anchor = layout["pet"]["anchor"]
            spacingX = layout["pet"]["spacingX"]
            spacingY = layout["pet"]["spacingY"]
        end

        local point, anchorPoint, unitSpacing, headerPoint, headerColumnAnchorPoint
        if orientation == "vertical" then
            -- anchor
            if anchor == "BOTTOMLEFT" then
                point, anchorPoint = "BOTTOMLEFT", "TOPLEFT"
                headerPoint, headerColumnAnchorPoint = "BOTTOM", "LEFT"
                unitSpacing = spacingY
            elseif anchor == "BOTTOMRIGHT" then
                point, anchorPoint = "BOTTOMRIGHT", "TOPRIGHT"
                headerPoint, headerColumnAnchorPoint = "BOTTOM", "RIGHT"
                unitSpacing = spacingY
            elseif anchor == "TOPLEFT" then
                point, anchorPoint = "TOPLEFT", "BOTTOMLEFT"
                headerPoint, headerColumnAnchorPoint = "TOP", "LEFT"
                unitSpacing = -spacingY
            elseif anchor == "TOPRIGHT" then
                point, anchorPoint = "TOPRIGHT", "BOTTOMRIGHT"
                headerPoint, headerColumnAnchorPoint = "TOP", "RIGHT"
                unitSpacing = -spacingY
            end

            header:SetAttribute("columnSpacing", P.Scale(spacingX))
            header:SetAttribute("xOffset", 0)
            header:SetAttribute("yOffset", P.Scale(unitSpacing))
        else
            -- anchor
            if anchor == "BOTTOMLEFT" then
                point, anchorPoint = "BOTTOMLEFT", "BOTTOMRIGHT"
                headerPoint, headerColumnAnchorPoint = "LEFT", "BOTTOM"
                unitSpacing = spacingX
            elseif anchor == "BOTTOMRIGHT" then
                point, anchorPoint = "BOTTOMRIGHT", "BOTTOMLEFT"
                headerPoint, headerColumnAnchorPoint = "RIGHT", "BOTTOM"
                unitSpacing = -spacingX
            elseif anchor == "TOPLEFT" then
                point, anchorPoint = "TOPLEFT", "TOPRIGHT"
                headerPoint, headerColumnAnchorPoint = "LEFT", "TOP"
                unitSpacing = spacingX
            elseif anchor == "TOPRIGHT" then
                point, anchorPoint = "TOPRIGHT", "TOPLEFT"
                headerPoint, headerColumnAnchorPoint = "RIGHT", "TOP"
                unitSpacing = -spacingX
            end

            header:SetAttribute("columnSpacing", P.Scale(spacingY))
            header:SetAttribute("xOffset", P.Scale(unitSpacing))
            header:SetAttribute("yOffset", 0)
        end

        -- header:ClearAllPoints()
        -- header:SetPoint(point)
        header:SetAttribute("point", headerPoint)
        header:SetAttribute("columnAnchorPoint", headerColumnAnchorPoint)

        --! force update unitbutton's point
        for i, b in ipairs(header) do
            b:ClearAllPoints()
        end
        header:SetAttribute("unitsPerColumn", 5)
        header:SetAttribute("maxColumns", 8)
    end

    if not which or strfind(which, "arrangement$") then
        UpdatePosition()
    end

    if not which or which == "pet" then
        UpdateShownUnits(layout)
    end
end
Cell.RegisterCallback("UpdateLayout", "PetFrame_UpdateLayout", PetFrame_UpdateLayout)