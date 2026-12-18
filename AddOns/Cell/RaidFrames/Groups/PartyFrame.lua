local _, Cell = ...
local F = Cell.funcs
local B = Cell.bFuncs
local P = Cell.pixelPerfectFuncs

local partyFrame = CreateFrame("Frame", "CellPartyFrame", Cell.frames.mainFrame, "SecureFrameTemplate")
Cell.frames.partyFrame = partyFrame
partyFrame:SetAllPoints(Cell.frames.mainFrame)

local header = CreateFrame("Frame", "CellPartyFrameHeader", partyFrame, "SecureGroupHeaderTemplate")
header:SetAttribute("template", "CellUnitButtonTemplate")

function header:UpdateButtonUnit(bName, unit)
    if not unit then return end

    _G[bName].unit = unit -- OmniCD

    local petUnit, targetUnit
    if unit == "player" then
        petUnit = "pet"
        targetUnit = "target"
    else
        petUnit = string.gsub(unit, "party", "partypet")
        targetUnit = unit.."target"
    end
    Cell.unitButtons.party.units[unit] = _G[bName]
    Cell.unitButtons.party.units[petUnit] = _G[bName].petButton

    -- fix from MiliUI: same bookkeeping for the target button, so F.GetUnitButtonByUnit
    -- (and through it LibGetFrame) can find the frame that is drawing "party2target".
    -- Piggy-backs on the branch above rather than testing `unit` again: on 12.1 a unit
    -- token can be a secret string, and each comparison against a literal is a chance to
    -- feed `if` a secret boolean.
    if _G[bName].targetButton then
        Cell.unitButtons.party.units[targetUnit] = _G[bName].targetButton
    end
end

-- header:SetAttribute("initialConfigFunction", [[
--     RegisterUnitWatch(self)

--     local header = self:GetParent()
--     self:SetWidth(header:GetAttribute("buttonWidth") or 66)
--     self:SetHeight(header:GetAttribute("buttonHeight") or 46)
-- ]])

header:SetAttribute("_initialAttributeNames", "refreshUnitChange")
header:SetAttribute("_initialAttribute-refreshUnitChange", [[
    local unit = self:GetAttribute("unit")
    local header = self:GetParent()
    local petButton = self:GetFrameRef("petButton")

    -- print(self:GetName(), unit, petButton)

    if petButton and header:GetAttribute("showPartyPets") and not header:GetAttribute("partyDetached") then
        local petUnit
        if unit == "player" then
            petUnit = "pet"
        else
            petUnit = string.gsub(unit, "party", "partypet")
        end
        petButton:SetAttribute("unit", petUnit)
        RegisterUnitWatch(petButton)
    end

    --! fix from MiliUI: party targets. All three attributes are set HERE, in the secure
    --! environment, and not from a Lua OnAttributeChanged hook: the buttons are protected,
    --! SetAttribute on a protected frame is refused in combat, and "who sits in which slot"
    --! is exactly what changes in combat (someone dies out of the party, roles resort).
    --! Blizzard runs this closure for every DISPLAYED child, so `unit` is never nil here;
    --! surplus slots are hidden by the header instead, which hides this child with them.
    local targetButton = self:GetFrameRef("targetButton")
    if targetButton and header:GetAttribute("showPartyTargets") then
        if unit == "player" then
            targetButton:SetAttribute("unit", "target")
            targetButton:SetAttribute("refreshOnUpdate", nil)
            targetButton:SetAttribute("updateOnTargetChanged", true)
        else
            targetButton:SetAttribute("unit", unit.."target")
            --! no UNIT_TARGET-style event reaches a partyNtarget token, so this one rides
            --! the shared 0.25s tick driver, exactly as a Spotlight bound to "XXtarget" does
            targetButton:SetAttribute("refreshOnUpdate", true)
            targetButton:SetAttribute("updateOnTargetChanged", nil)
        end
        RegisterUnitWatch(targetButton)
    end

    header:CallMethod("UpdateButtonUnit", self:GetName(), unit)
]])

header:SetAttribute("point", "TOP")
header:SetAttribute("xOffset", 0)
header:SetAttribute("yOffset", -1)
header:SetAttribute("maxColumns", 1)
header:SetAttribute("unitsPerColumn", 5)
header:SetAttribute("showPlayer", true)
header:SetAttribute("showParty", true)

--! to make needButtons == 5 cheat configureChildren in SecureGroupHeaders.lua
header:SetAttribute("startingIndex", -4)
header:Show()
header:SetAttribute("startingIndex", 1)

-- init pet buttons
for i, playerButton in ipairs(header) do
    -- playerButton.type = "main" -- layout setup

    local petButton = CreateFrame("Button", playerButton:GetName().."Pet", playerButton, "CellUnitButtonTemplate")
    -- petButton.type = "pet" -- layout setup
    petButton:SetIgnoreParentAlpha(true)

    --! button for pet/vehicle only, toggleForVehicle MUST be false
    petButton:SetAttribute("toggleForVehicle", false)

    playerButton.petButton = petButton
    SecureHandlerSetFrameRef(playerButton, "petButton", petButton)

    -- fix from MiliUI: party targets -- one full unit button per slot, showing that
    -- member's target. A plain CellUnitButtonTemplate on purpose: health, name, class
    -- colour, the 12.1 secret-value handling and click-casting all come with it, and
    -- left-click-to-target is already Cell's default click-cast.
    local targetButton = CreateFrame("Button", playerButton:GetName().."Target", playerButton, "CellUnitButtonTemplate")
    targetButton:SetIgnoreParentAlpha(true)
    --! the token is always "<member>target", never a vehicle of one
    targetButton:SetAttribute("toggleForVehicle", false)
    --! borrowed from the Spotlight buttons: a target button does NOT own the unit it is
    --! showing. Letting it write Cell.vars.guids / Cell.vars.names would point the shared
    --! guid->unit map at "party2target" the moment somebody targets a party member, and
    --! every guid-routed update (CLEU health, comms, nicknames) would follow it there.
    targetButton.isSpotlight = true
    --! read in UnitButton.lua: no role icon, raid marker always on, health bar coloured by
    --! reaction instead of Cell's flat "friendly NPC" green
    targetButton.isPartyTarget = true
    targetButton.isTrimmed = true -- draws a short list of things, see TrimmedTo in UnitButton.lua

    playerButton.targetButton = targetButton
    SecureHandlerSetFrameRef(playerButton, "targetButton", targetButton)

    -- the space the target column takes, for the pets and the NPC frame to hang off (see
    -- F.PlacePartyTarget). Protected, because the NPC frame's secure handlers anchor to it.
    playerButton.targetSlot = CreateFrame("Frame", playerButton:GetName().."TargetSlot", playerButton, "SecureFrameTemplate")

    -- for IterateAllUnitButtons
    Cell.unitButtons.party["player"..i] = playerButton
    Cell.unitButtons.party["pet"..i] = petButton
    Cell.unitButtons.partyTarget[i] = targetButton

    -- OmniCD
    _G["CellPartyFrameMember"..i] = playerButton
end

-------------------------------------------------
-- fix from MiliUI: party targets
--
-- Geometry only. WHICH unit each button shows is decided in the secure snippet above --
-- never here -- because the roster changes in combat and Lua may not touch a protected
-- frame's attributes then.
-------------------------------------------------
local function GetPartyTargetsDB()
    return CellDB and CellDB["tools"] and CellDB["tools"]["partyTargets"]
end

--! Which side of a member the target column hangs on, in screen terms, or nil while the
--! tool is off: "left" / "right" when the party frame runs down the screen, "top" /
--! "bottom" when it runs across -- the setting rotated the way F.PlacePartyTarget rotates
--! it. Read by the NPC frame, which has to step over the column when it shares the side.
function F.GetPartyTargetsSide(layout)
    local db = GetPartyTargetsDB()
    if not (db and db["enabled"]) then return end
    layout = layout or Cell.vars.currentLayoutTable
    if not layout then return end
    local side = db["side"] or "right"
    if layout["main"]["orientation"] == "vertical" then return side end
    return side == "left" and "top" or "bottom"
end

--! Where a target button goes, as plain numbers: nothing here touches a frame. Read by the
--! code below and by the settings page (Utilities/PartyTargets.lua) for its sliders, its
--! snapping and its preview, so all of them mean the same thing by the same setting.
--!   width / height  0 in the database = whatever the main button has, and follows it
--!   spacing         distance from the member, away from it; negative overlaps
--!   offset          along the member's edge, 0 = centred on it: up is positive beside a
--!                   member, right is positive above / below one
--!   arrow           drawn in the gap, if it fits
--!   inset           what centring costs, measured from the member's top (left) edge
--! A named style (Cell.partyTargetStyles) replaces the five numbers with shares of the main
--! button, worked out here every time; "custom" or no style at all means the numbers.
local STYLE_MIN_WIDTH, STYLE_MIN_HEIGHT = 30, 16 -- what still holds a name and a health %

function F.GetPartyTargetGeometry(layout, db)
    db = db or GetPartyTargetsDB() or Cell.defaults.partyTargets
    local mainWidth, mainHeight = unpack(layout["main"]["size"])

    local width, height, spacing, offset, arrow
    local style = db["style"] and Cell.partyTargetStyles[db["style"]]
    if style then
        width = style.width < 1 and max(STYLE_MIN_WIDTH, floor(mainWidth * style.width + 0.5)) or mainWidth
        height = style.height < 1 and max(STYLE_MIN_HEIGHT, floor(mainHeight * style.height + 0.5)) or mainHeight
        spacing, offset, arrow = style.spacing, 0, style.arrow
    else
        width = (db["width"] or 0) > 0 and db["width"] or mainWidth
        height = (db["height"] or 0) > 0 and db["height"] or mainHeight
        spacing, offset, arrow = db["spacing"] or 3, db["offset"] or 0, db["arrow"]
    end

    local g = {
        mainWidth = mainWidth, mainHeight = mainHeight,
        width = width, height = height,
        spacing = spacing, offset = offset,
        arrow = arrow and true or false,
        vertical = layout["main"]["orientation"] == "vertical",
        before = (db["side"] or "right") == "left", -- left of / above the member
    }
    g.fitted = g.width ~= mainWidth or g.height ~= mainHeight
    if g.vertical then
        g.inset = floor((mainHeight - g.height) / 2)
    else
        g.inset = floor((mainWidth - g.width) / 2)
    end
    return g
end

--! The arrow in the gap, pointing from the member to the target. Same size as the main button
--! is the case it is for: without it, nothing says which column is the team.
--! The glyph fills 42 of the texture's 64 pixels along its direction, hence ARROW_GLYPH.
local ARROW_SIZE, ARROW_MIN_GAP, ARROW_GLYPH = 14, 5, 42 / 64
F.PARTY_TARGET_ARROW_MIN_GAP = ARROW_MIN_GAP

local function UpdatePartyTargetArrow(b, g)
    local arrow = b.partyTargetArrow
    if not (g.arrow and g.spacing >= ARROW_MIN_GAP) then
        if arrow then arrow:Hide() end
        return
    end

    if not arrow then
        -- on the target button: no target, no arrow
        arrow = b:CreateTexture(nil, "OVERLAY")
        arrow:SetTexture("Interface\\AddOns\\Cell\\Media\\Icons\\target-arrow.png")
        b.partyTargetArrow = arrow
    end

    local size = min(ARROW_SIZE, g.spacing / ARROW_GLYPH)
    arrow:SetSize(size, size)
    arrow:ClearAllPoints()
    -- centred in the gap, level with the TARGET (the member may be a lot taller)
    local half = P.Scale(g.spacing) / 2
    if g.vertical then
        arrow:SetPoint("CENTER", b, g.before and "RIGHT" or "LEFT", g.before and half or -half, 0)
        arrow:SetRotation(g.before and math.pi or 0)
    else
        arrow:SetPoint("CENTER", b, g.before and "BOTTOM" or "TOP", 0, g.before and -half or half)
        arrow:SetRotation(g.before and math.pi / 2 or -math.pi / 2)
    end
    arrow:Show()
end

--! Size, point, arrow and text of one target button, plus its slot. Protected frames on the
--! real row: out of combat only, which is the callers' business.
--!
--! `slot` is an invisible stand-in for the space the target column takes beside a member:
--! level with the member, reaching out to the target's far edge. The pets and the friendly
--! NPC frame hang off THAT and not off the target button, so they stay lined up with the
--! member however far the target is moved along the edge or however low it is.
--! nil in the settings preview, which has neither.
function F.PlacePartyTarget(b, playerButton, layout, slot)
    local g = F.GetPartyTargetGeometry(layout)
    local away = P.Scale(g.spacing)

    P.Size(b, g.width, g.height)
    b:ClearAllPoints()
    if g.vertical then
        local y = P.Scale(g.offset - g.inset)
        if g.before then
            b:SetPoint("TOPRIGHT", playerButton, "TOPLEFT", -away, y)
        else
            b:SetPoint("TOPLEFT", playerButton, "TOPRIGHT", away, y)
        end
    else
        --! the party frame itself runs sideways here, so left/right would land on the
        --! neighbouring slot. Same setting, rotated: "left" reads as above, "right" as below.
        local x = P.Scale(g.inset + g.offset)
        if g.before then
            b:SetPoint("BOTTOMLEFT", playerButton, "TOPLEFT", x, away)
        else
            b:SetPoint("TOPLEFT", playerButton, "BOTTOMLEFT", x, -away)
        end
    end

    if slot then
        slot:ClearAllPoints()
        if g.vertical then
            slot:SetSize(max(away + P.Scale(g.width), 1), P.Scale(g.mainHeight))
            slot:SetPoint(g.before and "TOPRIGHT" or "TOPLEFT", playerButton, g.before and "TOPLEFT" or "TOPRIGHT")
        else
            slot:SetSize(P.Scale(g.mainWidth), max(away + P.Scale(g.height), 1))
            slot:SetPoint(g.before and "BOTTOMLEFT" or "TOPLEFT", playerButton, g.before and "TOPLEFT" or "BOTTOMLEFT")
        end
    end

    UpdatePartyTargetArrow(b, g)

    b._ptFitted = g.fitted
    B.LayoutPartyTargetText(b)
end

--! The pet button and the target button both hang off the side of a member. When the
--! target column takes the side the layout anchor hands to the pets, the pets step
--! OUTWARD and hang off the target's slot instead: member | target | pet. The target stays
--! next to the member it belongs to, and the other side of the party frame stays free.
--!
--! ⚠ Not the other way round -- the first version of this tool flipped the pets over to
--! the free side, and that side is exactly where the click-casting hints park by default
--! (ClickCastingHints.lua: to the left of the raid frames), so a hunter joining put a pet
--! on top of the hints. The NPC frame chains behind the pets the same way (NPCFrame.lua).
--! Returns true when the pets are to hang off the target slots.
local function WantPetChain(layout)
    local side = F.GetPartyTargetsSide(layout)
    if not side then return false end
    if not F.ArePetsBesideMembers(layout) then return false end

    local anchor = layout["main"]["anchor"]
    if layout["main"]["orientation"] == "vertical" then
        -- an anchor ending in LEFT puts the pet on the member's right (see the table below)
        return side == (strfind(anchor, "LEFT$") and "right" or "left")
    end
    -- an anchor starting with BOTTOM puts the pet above the member
    return side == (strfind(anchor, "^BOTTOM") and "top" or "bottom")
end

--! what the last arrangement pass actually applied, so the tool knows when the pets need
--! moving and can leave them alone the rest of the time
local petChainApplied = false

local PartyFrame_UpdateLayout

local partyTargetsDelay = CreateFrame("Frame")
partyTargetsDelay:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    F.UpdatePartyTargets()
end)

--! Every line below is a protected action on a protected frame -- SetSize, SetPoint,
--! SetAttribute, Register/UnregisterUnitWatch -- and all of them are refused in combat.
--! Cell's own F.UpdateLayout defers the same way; this needs its own because the tool can
--! be switched on from the options pane, which opens in combat.
--!
--! Exported rather than reached through Cell.Fire("UpdateLayout", ..., "partyTargets"):
--! three of the UpdateLayout listeners ignore `which` and rebuild their preview button on
--! every fire, and the sliders and the preview on the settings page fire once per step
--! while being dragged.
function F.UpdatePartyTargets()
    local layout = Cell.vars.currentLayoutTable
    if not layout then return end

    if InCombatLockdown() then
        partyTargetsDelay:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    partyTargetsDelay:UnregisterEvent("PLAYER_REGEN_ENABLED")

    local db = GetPartyTargetsDB()
    local enabled = db and db["enabled"] and true or false

    for _, playerButton in ipairs(header) do
        local b = playerButton.targetButton
        F.PlacePartyTarget(b, playerButton, layout, playerButton.targetSlot)
        -- NOTE: SetOrientation BEFORE SetPowerSize
        B.SetOrientation(b, layout["barOrientation"][1], layout["barOrientation"][2])
        --! no power bar: this row is health and nothing else (see PARTY_TARGET_INDICATORS
        --! in UnitButton.lua). Most of what a group hits has no power worth a bar, and the
        --! strip is narrow enough that one more stripe costs more than it says.
        B.SetPowerSize(b, 0)

        if not enabled then
            UnregisterUnitWatch(b)
            b:SetAttribute("unit", nil)
            b:SetAttribute("refreshOnUpdate", nil)
            b:SetAttribute("updateOnTargetChanged", nil)
            b:Hide()
        end
    end

    --! LAST, and this is what actually turns the tool on: any attribute set on a visible
    --! SecureGroupHeader re-runs configureChildren, which re-runs refreshUnitChange for
    --! every displayed slot -- the snippet then hands out the unit tokens and the unit
    --! watches. There is no Lua path that could do that job: reading a slot's unit back
    --! from Lua would mean comparing a possibly-secret token against "player".
    --! ⚠ Only on a real change. A full secure-header reconfigure (every button repositioned,
    --! the snippet re-run five times) is not what dragging the spacing slider should cost,
    --! and the roster events already re-run it whenever the group actually moves.
    if header:GetAttribute("showPartyTargets") ~= enabled then
        header:SetAttribute("showPartyTargets", enabled)
    end

    --! and if the pets now belong behind the targets (or back next to the member), re-run
    --! the arrangement that places them. Gated on a real change for the same reason as
    --! the attribute above: this is a full re-anchor of every button and the width slider
    --! must not pay for it.
    if Cell.vars.groupType == "party" and WantPetChain(layout) ~= petChainApplied then
        PartyFrame_UpdateLayout(Cell.vars.currentLayout, "pet-arrangement")
    end

    --! and the friendly NPC frame, which hangs off the same side as the pets, steps over
    --! the column (NPCFrame.lua). Gated on a real change in there for the same reason.
    if F.UpdateNPCFrameAnchor then F.UpdateNPCFrameAnchor() end
end

function PartyFrame_UpdateLayout(layout, which)
    -- visibility
    if Cell.vars.groupType ~= "party" or Cell.vars.isHidden then
        UnregisterAttributeDriver(partyFrame, "state-visibility")
        partyFrame:Hide()
        return
    else
        RegisterAttributeDriver(partyFrame, "state-visibility", "[@raid1,exists] hide;[@party1,exists] show;[group:party] show;hide")
    end

    -- update
    layout = CellDB["layouts"][layout]

    -- anchor
    if not which or which == "main-arrangement" or which == "pet-arrangement" then
        local orientation = layout["main"]["orientation"]
        local anchor = layout["main"]["anchor"]
        local spacingX = layout["main"]["spacingX"]
        local spacingY = layout["main"]["spacingY"]
        local petSpacingX = layout["pet"]["sameArrangementAsMain"] and spacingX or layout["pet"]["spacingX"]
        local petSpacingY = layout["pet"]["sameArrangementAsMain"] and spacingY or layout["pet"]["spacingY"]

        local point, playerAnchorPoint, petAnchorPoint, playerSpacing, petSpacing, headerPoint
        if orientation == "vertical" then
            if anchor == "BOTTOMLEFT" then
                point, playerAnchorPoint, petAnchorPoint = "BOTTOMLEFT", "TOPLEFT", "BOTTOMRIGHT"
                headerPoint = "BOTTOM"
                playerSpacing = spacingY
                petSpacing = petSpacingX
            elseif anchor == "BOTTOMRIGHT" then
                point, playerAnchorPoint, petAnchorPoint = "BOTTOMRIGHT", "TOPRIGHT", "BOTTOMLEFT"
                headerPoint = "BOTTOM"
                playerSpacing = spacingY
                petSpacing = -petSpacingX
            elseif anchor == "TOPLEFT" then
                point, playerAnchorPoint, petAnchorPoint = "TOPLEFT", "BOTTOMLEFT", "TOPRIGHT"
                headerPoint = "TOP"
                playerSpacing = -spacingY
                petSpacing = petSpacingX
            elseif anchor == "TOPRIGHT" then
                point, playerAnchorPoint, petAnchorPoint = "TOPRIGHT", "BOTTOMRIGHT", "TOPLEFT"
                headerPoint = "TOP"
                playerSpacing = -spacingY
                petSpacing = -petSpacingX
            end

            header:SetAttribute("xOffset", 0)
            header:SetAttribute("yOffset", P.Scale(playerSpacing))
        else
            -- anchor
            if anchor == "BOTTOMLEFT" then
                point, playerAnchorPoint, petAnchorPoint = "BOTTOMLEFT", "BOTTOMRIGHT", "TOPLEFT"
                headerPoint = "LEFT"
                playerSpacing = spacingX
                petSpacing = petSpacingY
            elseif anchor == "BOTTOMRIGHT" then
                point, playerAnchorPoint, petAnchorPoint = "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT"
                headerPoint = "RIGHT"
                playerSpacing = -spacingX
                petSpacing = petSpacingY
            elseif anchor == "TOPLEFT" then
                point, playerAnchorPoint, petAnchorPoint = "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT"
                headerPoint = "LEFT"
                playerSpacing = spacingX
                petSpacing = -petSpacingY
            elseif anchor == "TOPRIGHT" then
                point, playerAnchorPoint, petAnchorPoint = "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT"
                headerPoint = "RIGHT"
                playerSpacing = -spacingX
                petSpacing = -petSpacingY
            end

            header:SetAttribute("xOffset", P.Scale(playerSpacing))
            header:SetAttribute("yOffset", 0)
        end

        header:ClearAllPoints()
        header:SetPoint(point)
        header:SetAttribute("point", headerPoint)
        -- fix from MiliUI: members reading the other way round from the anchor are handed out
        -- backwards; nothing moves, child 1 stays on the anchor edge (F.GetMemberOrder, RaidFrame.lua)
        header:SetAttribute("sortDir", select(2, F.GetMemberOrder(layout["main"])) and "DESC" or "ASC")

        --! force update unitbutton's point
        -- fix from MiliUI: when the target column took the pets' side, the pet hangs off
        -- the TARGET's slot (member | target | pet) -- same point, same spacing, one frame
        -- further out. See WantPetChain.
        petChainApplied = WantPetChain(layout)

        for j = 1, 5 do
            header[j]:ClearAllPoints()
            -- update petButton's point
            header[j].petButton:ClearAllPoints()
            local petRel = petChainApplied and header[j].targetSlot or header[j]
            if orientation == "vertical" then
                header[j].petButton:SetPoint(point, petRel, petAnchorPoint, P.Scale(petSpacing), 0)
            else
                header[j].petButton:SetPoint(point, petRel, petAnchorPoint, 0, P.Scale(petSpacing))
            end
            -- fix from MiliUI: the target button rides the main orientation, not the pet anchor
            F.PlacePartyTarget(header[j].targetButton, header[j], layout, header[j].targetSlot)
        end
        header:SetAttribute("unitsPerColumn", 5)
    end

    if not which or strfind(which, "size$") or strfind(which, "power$") or which == "barOrientation" or which == "powerFilter" then
        for i, playerButton in ipairs(header) do
            local petButton = playerButton.petButton

            -- fix from MiliUI: party targets
            local targetButton = playerButton.targetButton

            if not which or strfind(which, "size$") then
                local width, height = unpack(layout["main"]["size"])
                P.Size(playerButton, width, height)
                header:SetAttribute("buttonWidth", P.Scale(width))
                header:SetAttribute("buttonHeight", P.Scale(height))
                if layout["pet"]["sameSizeAsMain"] then
                    P.Size(petButton, width, height)
                else
                    P.Size(petButton, layout["pet"]["size"][1], layout["pet"]["size"][2])
                end
                -- the point goes with the size: a target is centred on its member
                F.PlacePartyTarget(targetButton, playerButton, layout, playerButton.targetSlot)
            end

            -- NOTE: SetOrientation BEFORE SetPowerSize
            if not which or which == "barOrientation" then
                B.SetOrientation(playerButton, layout["barOrientation"][1], layout["barOrientation"][2])
                B.SetOrientation(petButton, layout["barOrientation"][1], layout["barOrientation"][2])
                B.SetOrientation(targetButton, layout["barOrientation"][1], layout["barOrientation"][2])
            end

            if not which or strfind(which, "power$") or which == "barOrientation" or which == "powerFilter" then
                B.SetPowerSize(playerButton, layout["main"]["powerSize"])
                if layout["pet"]["sameSizeAsMain"] then
                    B.SetPowerSize(petButton, layout["main"]["powerSize"])
                else
                    B.SetPowerSize(petButton, layout["pet"]["powerSize"])
                end
                B.SetPowerSize(targetButton, 0) -- fix from MiliUI: health only
            end
        end
    end

    if not which or which == "pet" then
        header:SetAttribute("showPartyPets", layout["pet"]["partyEnabled"])
        -- fix from MiliUI: "detached" to this header means "somewhere else", compact included
        header:SetAttribute("partyDetached", not F.ArePetsBesideMembers(layout))
        if F.ArePetsBesideMembers(layout) then
            for i, playerButton in ipairs(header) do
                RegisterUnitWatch(playerButton.petButton)
            end
        else
            for i, playerButton in ipairs(header) do
                UnregisterUnitWatch(playerButton.petButton)
                playerButton.petButton:Hide()
            end
        end
    end

    -- fix from MiliUI: party targets
    if not which then
        F.UpdatePartyTargets()
    end

    if not which or which == "sort" then
        if layout["main"]["sortByRole"] then
            header:SetAttribute("sortMethod", "NAME")
            local order = table.concat(layout["main"]["roleOrder"], ",")..",NONE"
            header:SetAttribute("groupingOrder", order)
            header:SetAttribute("groupBy", "ASSIGNEDROLE")
        else
            header:SetAttribute("sortMethod", "INDEX")
            header:SetAttribute("groupingOrder", "")
            header:SetAttribute("groupBy", nil)
        end
    end

    if not which or which == "hideSelf" then
        header:SetAttribute("showPlayer", not layout["main"]["hideSelf"])
    end
end
Cell.RegisterCallback("UpdateLayout", "PartyFrame_UpdateLayout", PartyFrame_UpdateLayout)

-- local function PartyFrame_UpdateVisibility(which)
--     if not which or which == "party" then
--         header:SetAttribute("showParty", CellDB["general"]["showParty"])
--         if CellDB["general"]["showParty"] then
--             --! [group] won't fire during combat
--             -- RegisterAttributeDriver(partyFrame, "state-visibility", "[group:raid] hide; [group:party] show; hide")
--             -- NOTE: [group:party] show: fix for premade, only player in party, but party1 not exists
--             RegisterAttributeDriver(partyFrame, "state-visibility", "[@raid1,exists] hide;[@party1,exists] show;[group:party] show;hide")
--         else
--             UnregisterAttributeDriver(partyFrame, "state-visibility")
--             partyFrame:Hide()
--         end
--     end
-- end
-- Cell.RegisterCallback("UpdateVisibility", "PartyFrame_UpdateVisibility", PartyFrame_UpdateVisibility)

-- local f = CreateFrame("Frame", nil, CellParent, "SecureFrameTemplate")
-- RegisterAttributeDriver(f, "state-group", "[@raid1,exists] raid;[@party1,exists] party; solo")
-- SecureHandlerWrapScript(f, "OnAttributeChanged", f, [[
--     print(name, value)
--     if name ~= "state-group" then return end
-- ]])

-- RegisterStateDriver(f, "groupstate", "[group:raid] raid; [group:party] party; solo")
-- f:SetAttribute("_onstate-groupstate", [[
--     print(stateid, newstate)
-- ]])
