local _, Cell = ...
-- fix from MiliUI: main-chunk local budget. This chunk sat at EXACTLY Lua's 200-local
-- ceiling (one more and the whole file fails to compile -- no raid frames at all). Unused
-- aliases (L, U, IsDelveInProgress, UnitPhaseReason, a second UnitIsPlayer) are gone, a
-- load-time-only cache is read straight from the global, and self-contained sections are
-- wrapped in `do ... end` so their private state stops occupying a slot. Those blocks are
-- NOT re-indented, to keep the diff reviewable; each opens with a "local-budget block"
-- comment. check-all reports the remaining headroom.
---@type CellFuncs
local F = Cell.funcs
---@class CellUnitButtonFuncs
local B = Cell.bFuncs
---@type CellIndicatorFuncs
local I = Cell.iFuncs
---@type PixelPerfectFuncs
local P = Cell.pixelPerfectFuncs
---@type CellAnimations
local A = Cell.animations
local LGI = LibStub:GetLibrary("LibGroupInfo")

CELL_FADE_OUT_HEALTH_PERCENT = nil

local UnitGUID = UnitGUID
-- local UnitHealth = LibCLHealth.UnitHealth
local UnitName = UnitName
local GetUnitName = GetUnitName
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitGetIncomingHeals = UnitGetIncomingHeals
local UnitGetTotalAbsorbs = UnitGetTotalAbsorbs
local UnitGetTotalHealAbsorbs = UnitGetTotalHealAbsorbs
local UnitIsFriend = UnitIsFriend
local UnitIsUnit = UnitIsUnit
local UnitIsPlayer = UnitIsPlayer
local UnitIsConnected = UnitIsConnected
local UnitIsAFK = UnitIsAFK
local UnitIsFeignDeath = UnitIsFeignDeath
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsGhost = UnitIsGhost
local UnitPowerType = UnitPowerType
local UnitPowerMax = UnitPowerMax
-- local UnitInRange = UnitInRange
local UnitIsVisible = UnitIsVisible -- UnitButton_UpdateInRange, on the event path
local GetTime = GetTime
local GetRaidTargetIndex = GetRaidTargetIndex
local SetRaidTargetIconTexture = SetRaidTargetIconTexture
local GetReadyCheckStatus = GetReadyCheckStatus
local UnitHasVehicleUI = UnitHasVehicleUI
-- local UnitInVehicle = UnitInVehicle
-- local UnitUsingVehicle = UnitUsingVehicle
local UnitIsCharmed = UnitIsCharmed
local UnitInPartyIsAI = UnitInPartyIsAI
local UnitGroupRolesAssigned = UnitGroupRolesAssigned
-- GetSpecialization / GetSpecializationInfo: moved into SpecRole's local-budget block
local UnitThreatSituation = UnitThreatSituation
local GetThreatStatusColor = GetThreatStatusColor
local UnitExists = UnitExists
local UnitIsGroupLeader = UnitIsGroupLeader
local UnitIsGroupAssistant = UnitIsGroupAssistant
local InCombatLockdown = InCombatLockdown
local UnitAffectingCombat = UnitAffectingCombat
-- local UnitBuff = UnitBuff
-- local UnitDebuff = UnitDebuff
local IsInRaid = IsInRaid
local UnitDetailedThreatSituation = UnitDetailedThreatSituation
local GetAuraDataByAuraInstanceID = C_UnitAuras.GetAuraDataByAuraInstanceID
local GetAuraSlots = C_UnitAuras.GetAuraSlots
local GetAuraDataBySlot = C_UnitAuras.GetAuraDataBySlot
local IsAuraFilteredOutByInstanceID = C_UnitAuras.IsAuraFilteredOutByInstanceID
local UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction  -- nil pre-12.0
-- CreateUnitHealPredictionCalculator (nil pre-12.0) is read as a global: only button creation uses it

--! for AI followers, UnitClassBase is buggy
local UnitClassBase = function(unit)
    return select(2, UnitClass(unit))
end

local barAnimationType, highlightEnabled, predictionEnabled
local shieldEnabled, overshieldEnabled, overshieldReverseFillEnabled, overshieldGlowReverseEnabled
local absorbEnabled, absorbInvertColor
-- fix from MiliUI: max health reduction (see B.MHL.Update). ⚠ NO new locals for it: when it
-- was written this file's main chunk sat at EXACTLY Lua's 200-local ceiling. The nine locals
-- it first used, and then a single table local, each made the whole file fail to compile
-- ("too many local variables") -- i.e. no raid frames at all. So its state and functions
-- hang off B instead. The chunk has since been slimmed (see the note at the top of the
-- file); check-all prints the remaining headroom and fails below 20.
--   api      GetUnitTotalModifiedMaxHealthPercent, nil on classic flavours
--   enabled, color   appearance "maxHealthLoss", set by B.UpdateMaxHealthLoss
B.MHL = {api = GetUnitTotalModifiedMaxHealthPercent}

-- SMOOTH BARS ON MIDNIGHT
-- SmoothStatusBarMixin is dead here: it is Lua, it caches min/max, and its per-frame Clamp()
-- does arithmetic -- which throws the moment health or powerMax was ever a secret value. The
-- replacement is the engine's own interpolation: StatusBar:SetValue(value, interpolation) does
-- the easing in C, so it takes secrets happily. Enum.StatusBarInterpolation is {Immediate = 0,
-- ExponentialEaseOut = 1}. Same primitive MiliUI_UnitFrames uses (Core/Secret.lua BarInterp).
local SBI = Enum and Enum.StatusBarInterpolation
local SBI_SMOOTH = SBI and SBI.ExponentialEaseOut
local SBI_IMMEDIATE = SBI and SBI.Immediate
-- Resolved by B.UpdateAnimation; nil on pre-Midnight so the old SetBarValue path is untouched.
local barInterp

-- ⚠ B.UpdateAnimation is the only writer, and it only runs from inside an
-- F.IterateAllUnitButtons callback (Appearance.lua). If that fires before any unit button
-- exists, the loop body never executes and barInterp stays nil -- SetValue then falls back to
-- its Immediate default and "Smooth" silently does nothing for the rest of the session. That
-- was harmless before Midnight (barAnimationType only gated Flash and the SetBarValue path),
-- but the interpolation argument made load order load-bearing. Resolve from the DB on demand
-- so the setting cannot be lost to it. SBI_IMMEDIATE is 0, not nil, so this fills in once.
local function ResolveBarInterp()
    if not Cell.isMidnight then return nil end
    if barInterp == nil then
        if barAnimationType == nil then
            local a = CellDB and CellDB["appearance"]
            barAnimationType = a and a["barAnimation"]
        end
        barInterp = (barAnimationType == "Smooth") and SBI_SMOOTH or SBI_IMMEDIATE
    end
    return barInterp
end

-- Midnight: Curve for CELL_FADE_OUT_HEALTH_PERCENT feature
-- Maps health percent â†’ alpha so we can evaluate secret health% without comparisons
local fadeOutHealthCurve
local fadeOutHealthCurve_threshold -- track last threshold to know when to rebuild
local fadeOutHealthCurve_alpha -- track last outOfRangeAlpha to know when to rebuild

-- Builds/rebuilds the fade-out health curve when threshold or alpha changes.
-- health% < threshold â†’ alpha 1.0 (fully visible, needs healing)
-- health% >= threshold â†’ outOfRangeAlpha (faded out, healthy enough)
local function RebuildFadeOutHealthCurve()
    if not Cell.isMidnight or not C_CurveUtil then return end
    local threshold = CELL_FADE_OUT_HEALTH_PERCENT
    local alpha = CellDB and CellDB["appearance"] and CellDB["appearance"]["outOfRangeAlpha"] or 0.4
    if not threshold then
        fadeOutHealthCurve = nil
        fadeOutHealthCurve_threshold = nil
        fadeOutHealthCurve_alpha = nil
        return
    end
    if fadeOutHealthCurve and fadeOutHealthCurve_threshold == threshold and fadeOutHealthCurve_alpha == alpha then
        return -- no change needed
    end
    fadeOutHealthCurve = C_CurveUtil.CreateCurve()
    -- Below threshold: fully visible (unit needs healing)
    fadeOutHealthCurve:AddPoint(0.0, 1.0)
    fadeOutHealthCurve:AddPoint(threshold - 0.001, 1.0)
    -- At/above threshold: faded out (unit is healthy enough)
    fadeOutHealthCurve:AddPoint(threshold, alpha)
    fadeOutHealthCurve:AddPoint(1.0, alpha)
    fadeOutHealthCurve_threshold = threshold
    fadeOutHealthCurve_alpha = alpha
end

-------------------------------------------------
-- unit button func declarations
-------------------------------------------------
local UnitButton_UpdateAll
local UnitButton_UpdateAuras, UnitButton_UpdateRole, UnitButton_UpdateLeader, UnitButton_UpdateStatusText
local UnitButton_UpdateHealthColor, UnitButton_UpdateNameTextColor, UnitButton_UpdateHealthTextColor
local UnitButton_UpdatePowerMax, UnitButton_UpdatePower, UnitButton_UpdatePowerType, UnitButton_UpdatePowerText, UnitButton_UpdatePowerTextColor
local UnitButton_UpdateShieldAbsorbs
local CheckPowerEventRegistration, ShouldShowPowerText, ShouldShowPowerBar
-- assigned with the unit-scoped registration helpers, further down
local ScopeTokens

-------------------------------------------------
-- unit button init indicators
-------------------------------------------------
local enabledIndicators = {}
local indicatorNums, indicatorBooleans, indicatorColors, indicatorCustoms = {}, {}, {}, {}

-- fix from MiliUI: what a party-target button is allowed to draw.
--
-- ⚠ An ALLOWLIST, not a list of things to switch off. Cell ships thirty indicators and the
-- next one to arrive would otherwise turn up on this row uninvited -- which is how the row
-- ended up wearing a threat border, a dispel drop and a debuff square in the first place.
-- Everything here is health, or was asked for by name: the raid marker.
--
-- The aura-fed indicators (debuffs, dispels, the three cooldown rows, crowd controls,
-- raid debuffs, tank mitigation, missing buffs, private auras) are covered twice over --
-- HandleBuff/HandleDebuff never file anything for these buttons, and the containers
-- themselves are hidden by UpdateIndicatorParentVisibility below.
--! HEALTH_TEXT_GAP: the gap between the name and the health % under it. TEXT_PAD: what the
--! text keeps clear of the button's left and right edge once the button has a size of its own.
--! NPC_GREEN is what Cell
--! paints a friendly NPC, used as the fallback when a palette key is missing. layoutLoaded
--! (set by ResetIndicators) holds the allowlist back until a layout exists -- see IsEnabled.
--! (One table rather than two locals: this file's main chunk is near Lua's 200-local ceiling.)
local PARTY_TARGET = {
    HEALTH_TEXT_GAP = 2,
    TEXT_PAD = 4,
    NPC_GREEN = {0, 1, 0.2},
}

local PARTY_TARGET_INDICATORS = {
    ["nameText"] = true,
    ["healthText"] = true,
    ["playerRaidIcon"] = true,
}
--! ⚠ healthThresholds (the execute line) is NOT here, even though it is drawn from health.
--! It answers "can I finish this off", which is a question about the player's own target --
--! on a row of five other people's targets it is five vertical lines that mean nothing.
--! ⚠ shieldBar is not here either, and neither are the built-in shield / heal-prediction /
--! heal-absorb WIDGETS -- those are not indicators and this list cannot reach them, so they
--! are switched off at the head of their own updaters instead (see
--! UnitButton_UpdateShieldAbsorbs and the two below it). A row of enemy targets is health,
--! name and the raid marker; an absorb on a mob is not a healing decision.

-- The short list of a trimmed button, nil for an ordinary one. A compact pet (PetFrame.lua) is
-- a party-target button without the raid marker: on a 17 high chip it would cover the name.
PARTY_TARGET.PET_CHIP = {["nameText"] = true, ["healthText"] = true}
local function TrimmedTo(b)
    if b.isPartyTarget then return PARTY_TARGET_INDICATORS end
    if b.isPetChip then return PARTY_TARGET.PET_CHIP end
end

-- Per-button view of enabledIndicators. Everything that asks "is this indicator on" goes
-- through here; the plain table is only written, never read directly.
--! ⚠ The allowlist overrides the layout's CHOICE, not the layout's ABSENCE. Until
--! ResetIndicators has read a layout, enabledIndicators is empty and every other button
--! answers "off" -- which is what keeps the updaters away from indicatorColors /
--! indicatorNums, empty too until then. A button shown before F.UpdateLayout (logging in
--! while grouped: the header shows its children at PLAYER_LOGIN, OnShow runs UpdateAll)
--! answering "on" from the constant list walked straight into indicatorColors["nameText"]
--! == nil. So the party-target view waits for the same load, via PARTY_TARGET.layoutLoaded.
local function IsEnabled(b, indicatorName)
    local only = TrimmedTo(b)
    if only then
        return PARTY_TARGET.layoutLoaded and only[indicatorName]
    end
    return enabledIndicators[indicatorName]
end

-- The ONE way a layout entry reaches a button's container. A trimmed button gets every
-- container it is not allowed as DISABLED; an ordinary one gets the entry as it is.
--! ⚠ Every ConfigureContainer call in this file goes through here. The trim used to live
--! only in the initial pass (HandleIndicators), and the three re-push paths further down
--! handed the raw entry to every button -- so touching any debuff / cooldown option, the
--! blacklist, or the Important Debuffs toggles switched the containers back on for the
--! party-target row, and it wore debuff icons and the dispel wash until the next /reload.
function PARTY_TARGET.Configure(b, indicator, t)
    local only = TrimmedTo(b)
    if only and not only[t["indicatorName"]] then
        local off = {}
        for k, v in pairs(t) do off[k] = v end
        off["enabled"] = false
        t = off
    end
    indicator:ConfigureContainer(t)
end

local function UpdateIndicatorParentVisibility(b, indicatorName, enabled)
    -- fix from MiliUI: a trimmed button hides every container it is not allowed
    local only = TrimmedTo(b)
    if only then
        enabled = only[indicatorName]
    end

    if not (indicatorName == "debuffs" or
            indicatorName == "privateAuras" or
            indicatorName == "defensiveCooldowns" or
            indicatorName == "externalCooldowns" or
            indicatorName == "offensiveCooldowns" or
            indicatorName == "allCooldowns" or
            indicatorName == "dispels" or
            indicatorName == "crowdControls" or
            indicatorName == "missingBuffs") then
        return
    end

    if enabled then
        b.indicators[indicatorName]:Show()
    else
        b.indicators[indicatorName]:Hide()
    end
end

local function ResetIndicators()
    wipe(enabledIndicators)
    wipe(indicatorNums)
    -- fix from MiliUI: the per-indicator tables are about to hold a layout -- see IsEnabled
    PARTY_TARGET.layoutLoaded = true

    for _, t in next, Cell.vars.currentLayoutTable["indicators"] do
        -- update enabled
        if t["enabled"] then
            enabledIndicators[t["indicatorName"]] = true
        end
        -- update num
        if t["num"] then
            indicatorNums[t["indicatorName"]] = t["num"]
        end

        -- update statusIcon
        if t["indicatorName"] == "statusIcon" then
            I.EnableStatusIcon(t["enabled"])

        -- update targetCounter
        elseif t["indicatorName"] == "targetCounter" then
            I.UpdateTargetCounterFilters(t["filters"], true)
            I.EnableTargetCounter(t["enabled"])

        -- update targetedSpells
        elseif t["indicatorName"] == "targetedSpells" then
            I.UpdateTargetedSpellsNum(t["num"])
            I.ShowAllTargetedSpells(t["showAllSpells"])
            I.UpdateTargetedSpellsDisplayMode(t["displayMode"])
            I.EnableTargetedSpells(t["enabled"])

        -- update actions
        elseif t["indicatorName"] == "actions" then
            I.EnableActions(t["enabled"])

        -- update missingBuffs
        elseif t["indicatorName"] == "missingBuffs" then
            I.EnableMissingBuffs(t["enabled"])

        -- update healthThresholds
        elseif t["indicatorName"] == "healthThresholds" then
            I.UpdateHealthThresholds()
        end

        -- update extra
        if t["indicatorName"] == "nameText" or t["indicatorName"] == "powerText" then
            indicatorColors[t["indicatorName"]] = t["color"]
        end
        if t["indicatorName"] == "powerText" then
            indicatorCustoms[t["indicatorName"]] = t["filters"]
        end
        if t["indicatorName"] == "dispels" then
            indicatorBooleans["dispels"] = t["filters"]
        end
        if t["dispellableByMe"] ~= nil then
            indicatorBooleans[t["indicatorName"]] = t["dispellableByMe"]
        end
        if t["onlyShowTopGlow"] ~= nil then
            indicatorBooleans[t["indicatorName"]] = t["onlyShowTopGlow"]
        end
        if t["hideInCombat"] ~= nil then
            indicatorBooleans[t["indicatorName"]] = t["hideInCombat"]
        end
        if t["onlyEnableNotInCombat"] ~= nil then
            indicatorBooleans[t["indicatorName"]] = t["onlyEnableNotInCombat"]
        end
        if t["onlyShowOvershields"] ~= nil then
            indicatorBooleans[t["indicatorName"]] = t["onlyShowOvershields"]
        end
    end
end

-- fix from MiliUI: the two texts on a party-target button. Called after the indicators are
-- configured, whenever the button changes size (PartyFrame.lua), and by the settings preview
-- (Utilities/PartyTargets.lua) -- the same function, so the preview cannot disagree.
--! b._ptNameConfig is the layout's nameText entry; nil = not configured yet, nothing to place.
--! b._ptFitted is set by the geometry code: the button has a width or height of its own.
--!
--! Two arrangements:
--!   * stacked -- the health % sits under the name, anchored to the NAME rather than to the
--!     button: wherever the layout puts the name, the pair travels together and stays centred
--!     on it. Anchored to the FONT STRING, not to the frame around it, so the gap is measured
--!     from the drawn text rather than from whatever box holds it.
--!   * one line -- name left, % right, for a button too low to hold both lines.
--!
--! ⚠ A fitted button fixes the WIDTH of the name's font string and lets the engine truncate.
--! The usual way (F.UpdateTextWidth: cut a character, measure, repeat) cannot read a secret
--! name at all, and inside dungeons and raids that is what every mob's name is -- it would
--! run straight off a narrow button. A button the size of the main one keeps the old way, so
--! nothing moves for anybody who never touched the size.
function B.LayoutPartyTargetText(b)
    local nameText, healthText = b.indicators.nameText, b.indicators.healthText
    local config = b._ptNameConfig
    if not (config and config["position"] and healthText and nameText and nameText.name) then return end

    local name = nameText.name
    local _, nameSize = name:GetFont()
    local _, healthSize = healthText.text:GetFont()
    if not (nameSize and healthSize) then return end

    local gap, pad = PARTY_TARGET.HEALTH_TEXT_GAP, PARTY_TARGET.TEXT_PAD
    local pos = config["position"]
    local oneLine = b._ptFitted and b.height and b.height < nameSize + healthSize + gap + 6
    local justify, textWidth

    P.ClearPoints(healthText)
    P.ClearPoints(nameText)
    if oneLine then
        P.Point(healthText, "RIGHT", b, "RIGHT", -pad, 0)
        P.Point(nameText, "LEFT", b, "LEFT", pad, 0)
        justify = "LEFT"
        -- room for "100%": its width is not asked for, the number may be secret
        textWidth = b.width - pad * 3 - healthSize * 2.6
    else
        P.Point(healthText, "TOP", name, "BOTTOM", 0, -gap)
        --! ...and lift the NAME by half of what the % costs, so the pair ends up centred on
        --! the button instead of hanging off the name's own centre. The layout's own point and
        --! offsets are kept -- only Y moves -- so moving the name in the layout moves it here.
        local relativeTo = pos[2] == "healthBar" and (b.widgets.healthArea or b.widgets.healthBar) or b
        P.Point(nameText, pos[1], relativeTo, pos[3], pos[4], (pos[5] or 0) + (healthSize + gap) / 2)
        justify = pos[1]
        textWidth = b._ptFitted and b.width - pad * 2
    end

    if b._ptFitted then
        name:SetWordWrap(false)
        name:SetWidth(P.Scale(max(textWidth, 1)))
        I.JustifyText(name, justify)
        nameText.width = "unlimited" -- the engine truncates
    else
        name:SetWidth(0) -- back to its natural width
        nameText.width = config["textWidth"]
    end
    nameText:UpdateName()
end

local function HandleIndicators(b)
    b._indicatorsReady = nil

    if b._waitingForIndicatorCreation then
        b._waitingForIndicatorCreation = nil
        I.CreateDefensiveCooldowns(b)
        I.CreateExternalCooldowns(b)
        I.CreateOffensiveCooldowns(b)
        I.CreateAllCooldowns(b)
        I.CreateDebuffs(b)
    end

    -- NOTE: Remove old
    I.RemoveAllCustomIndicators(b)

    local only = TrimmedTo(b) -- fix from MiliUI
    local nameConfig --! fix from MiliUI: kept for the re-anchor of a trimmed button below
    for _, t in next, b._config do
        local indicator = b.indicators[t["indicatorName"]] or I.CreateIndicator(b, t)
        indicator.configs = t
        if t["indicatorName"] == "nameText" then nameConfig = t end

        -- update position
        if t["position"] then
            if t["indicatorName"] == "statusText" then
                indicator:SetPosition(t["position"][1], t["position"][2], t["position"][3])
            else
                P.ClearPoints(indicator)
                local relativeTo = t["position"][2] == "healthBar" and (b.widgets.healthArea or b.widgets.healthBar) or b
                P.Point(indicator, t["position"][1], relativeTo, t["position"][3], t["position"][4], t["position"][5])
            end
        end
        -- update anchor
        if t["anchor"] then
            indicator:SetAnchor(t["anchor"])
        end
        -- update frameLevel
        if t["frameLevel"] then
            indicator:SetFrameLevel(indicator:GetParent():GetFrameLevel()+t["frameLevel"])
        end
        -- update size
        if t["size"] then
            -- debuffs keeps its own SetSize (it must size the preview pool too); the value
            -- is a plain {w, h} now -- Revise rewrites the old {{w,h},{w,h}} shape.
            if t["indicatorName"] == "debuffs" then
                indicator:SetSize(t["size"][1], t["size"][2])
            else
                P.Size(indicator, t["size"][1], t["size"][2])
            end
        end
        -- update thickness
        if t["thickness"] then
            indicator:SetThickness(t["thickness"])
        end
        -- update border
        if t["border"] then
            indicator:SetBorder(t["border"])
        end
        -- update height
        if t["height"] then
            P.Height(indicator, t["height"])
        end
        -- update height
        if t["textWidth"] then
            indicator:UpdateTextWidth(t["textWidth"])
        end
        -- update alpha
        if t["alpha"] then
            indicator:SetAlpha(t["alpha"])
        end
        -- update numPerLine
        if t["numPerLine"] then
            indicator:SetNumPerLine(t["numPerLine"])
        end
        -- update spacing
        if t["spacing"] then
            indicator:SetSpacing(t["spacing"])
        end
        -- update orientation
        if t["orientation"] then
            indicator:SetOrientation(t["orientation"])
        end
        -- update font
        if t["font"] then
            indicator:SetFont(unpack(t["font"]))
        end
        -- update format
        if t["format"] then
            indicator:SetFormat(t["format"])
            if t["indicatorName"] == "healthText" then
                B.UpdateHealthText(b)
            elseif t["indicatorName"] == "powerText" then
                B.UpdatePowerText(b)
            end
        end
        -- update color
        if t["color"] and t["indicatorName"] ~= "nameText" and t["indicatorName"] ~="powerText" then
            indicator:SetColor(unpack(t["color"]))
        end
        -- update colors
        if t["colors"] then
            indicator:SetColors(t["colors"])
        end
        -- update pandemicColor (rect). Only the manual fallback reads it here; the container
        -- gets it through ConfigureContainer (AddPandemicRegion).
        if indicator.SetPandemicColor then
            indicator:SetPandemicColor(t["pandemicColor"])
        end
        -- update durationColor (unified countdown colour widget). Only the text indicator
        -- consumes it off the container path; the rest read it via ConfigureContainer.
        if indicator.SetDurationColors then
            indicator:SetDurationColors(t["durationColor"])
        end
        -- update texture
        if t["texture"] then
            indicator:SetTexture(t["texture"])
        end
        -- update dispel highlight
        if t["highlightType"] then
            indicator:UpdateHighlight(t["highlightType"])
        end
        -- update icon style
        if t["iconStyle"] then
            indicator:SetIconStyle(t["iconStyle"])
        end
        -- update animation (style string wins; the boolean is the pre-12.1 spelling)
        -- ⚠ guarded on the METHOD, not just on the key: only aura-icon indicators have
        -- ShowAnimation, and a layout entry can carry the key without the widget
        if indicator.ShowAnimation then
            if type(t["animationStyle"]) == "string" then
                indicator:ShowAnimation(t["animationStyle"])
            elseif type(t["showAnimation"]) == "boolean" then
                indicator:ShowAnimation(t["showAnimation"])
            end
        end
        -- update ring colour (per indicator; absent = follow the aura type). Always sent, so a
        -- layout switch drops a fixed colour the previous layout set on the same widget.
        if indicator.SetBorderColor then
            indicator:SetBorderColor(t["borderColor"])
        end
        -- update duration
        if type(t["showDuration"]) == "boolean" or type(t["showDuration"]) == "number" then
            indicator:ShowDuration(t["showDuration"])
        end
        -- update stack
        if type(t["showStack"]) == "boolean" then
            indicator:ShowStack(t["showStack"])
        end
        -- update duration
        if t["duration"] then
            indicator:SetDuration(t["duration"])
        end
        -- update stack
        if t["stack"] then
            indicator:SetStack(t["stack"])
        end
        -- update groupNumber
        if type(t["showGroupNumber"]) == "boolean" then
            indicator:ShowGroupNumber(t["showGroupNumber"])
        end
        -- update vehicleNamePosition
        if t["vehicleNamePosition"] then
            indicator:UpdateVehicleNamePosition(t["vehicleNamePosition"])
        end
        -- update timer
        if type(t["showTimer"]) == "boolean" then
            indicator:SetShowTimer(t["showTimer"])
        end
        -- update background
        if type(t["showBackground"]) == "boolean" then
            indicator:ShowBackground(t["showBackground"])
        end
        -- update role texture
        if t["roleTexture"] then
            indicator:SetRoleTexture(t["roleTexture"])
            indicator:HideDamager(t["hideDamager"])
            UnitButton_UpdateRole(b)
        end
        -- tooltip
        if type(t["showTooltip"]) == "boolean" then
            indicator:ShowTooltip(t["showTooltip"])
        end
        -- blacklist shortcut
        if type(t["enableBlacklistShortcut"]) == "boolean" then
            indicator:EnableBlacklistShortcut(t["enableBlacklistShortcut"])
        end
        -- speed
        if t["speed"] then
            indicator:SetSpeed(t["speed"])
        end
        -- privateAuraOptions
        if t["privateAuraOptions"] then
            indicator:UpdateOptions(t["privateAuraOptions"])
        end
        -- update fadeOut
        if type(t["fadeOut"]) == "boolean" then
            indicator:SetFadeOut(t["fadeOut"])
        end
        -- update glow
        if t["glowOptions"] then
            indicator:SetupGlow(t["glowOptions"])
        end
        -- glow timing (every indicator with a 發光 section, built-in cooldown rows included):
        -- the manual path and the preview; the container reads it through
        -- ConfigureContainer (structural). No key (a layout never opened since) reads "aura",
        -- which with the old "None" type is still no glow.
        if indicator.SetGlowTiming then
            indicator:SetGlowTiming(t["glowTiming"])
        end
        -- update smooth
        if type(t["smooth"]) == "boolean" then
            indicator:EnableSmooth(t["smooth"])
        end
        -- max value
        if t["maxValue"] then
            indicator:SetMaxValue(t["maxValue"])
        end
        -- update hideIfEmptyOrFull
        if type(t["hideIfEmptyOrFull"]) == "boolean" then
            indicator:SetHideIfEmptyOrFull(t["hideIfEmptyOrFull"])
        end

        -- update AuraContainer-backed indicators (12.1 Route A: Blizzard-side
        -- classification). Every container-backed indicator reads the WHOLE layout entry,
        -- so the dispatch is on the method, not on a hardcoded name list -- the debuff row,
        -- the three cooldown rows and custom buff-icon indicators all arrive here too.
        if indicator.ConfigureContainer then
            -- fix from MiliUI: a party-target button configures every container it is not
            -- allowed as DISABLED.
            --! ⚠ Hiding the indicator frame is NOT enough for these. A container-backed
            --! indicator is drawn by Blizzard, not by us, and the dispel one owns a SECOND
            --! container for the type wash across the health bar (Built-in.lua's
            --! highlightContainer) -- a texture on midLevelFrame that never sees the
            --! indicator's OnHide. That wash is what put a poison tint on this row.
            PARTY_TARGET.Configure(b, indicator, t)
        end

        -- init
        -- update name visibility
        if t["indicatorName"] == "nameText" or t["indicatorName"] == "healthText" then
            if t["enabled"] then
                indicator:Show()
            else
                indicator:Hide()
            end
        elseif t["indicatorName"] == "playerRaidIcon" then
            B.UpdatePlayerRaidIcon(b, t["enabled"])
        elseif t["indicatorName"] == "targetRaidIcon" then
            B.UpdateTargetRaidIcon(b, t["enabled"])
        elseif t["indicatorName"] == "readyCheckIcon" then
            B.UpdateReadyCheckIcon(b, t["enabled"])
        else
            UpdateIndicatorParentVisibility(b, t["indicatorName"], t["enabled"])
        end

        -- update pixel perfect for built-in widgets
        -- if t["type"] == "built-in" then
        --     if indicator.UpdatePixelPerfect then
        --         indicator:UpdatePixelPerfect()
        --     end
        -- end
    end

    --! update pixel perfect for widgets
    B.UpdatePixelPerfect(b, true)

    -- fix from MiliUI: safety net for the party-target buttons. The gates above cover every
    -- indicator whose updater lives in this file; this catches the ones driven from
    -- Indicators/*.lua (actions, targetCounter, targetedSpells), which route by GUID or by
    -- name and so cannot reach a button that owns neither -- but "cannot reach" is a claim
    -- about today's routing, and a hidden frame is not.
    if only then
        for name, indicator in pairs(b.indicators) do
            if not only[name] and indicator.Hide then
                indicator:Hide()
            end
        end

        --! Done here, after the config loop, because that loop walks b._config in hash order
        --! -- nameText may not exist yet while healthText is being placed.
        b._ptNameConfig = nameConfig
        B.LayoutPartyTargetText(b)
    elseif b._ptNameConfig then
        -- was trimmed until now (pets switched back to large): the name gets its natural width
        -- back. Everything else LayoutPartyTargetText touched, the loop above has just redone.
        b._ptNameConfig = nil
        b.indicators.nameText.name:SetWidth(0)
        b.indicators.nameText:UpdateName()
    end

    b._indicatorsReady = true
end

-------------------------------------------------
-- indicator update queue
-------------------------------------------------
local updater = CreateFrame("Frame")
updater:Hide()
local AddToInitQueue, AddToUpdateQueue
do -- local-budget block: the queue itself is private; UpdateIndicators uses updater + the two Add*
local queue = {}

local WAITING_FOR_INIT = "WAITING_FOR_INIT"
local WAITING_FOR_UPDATE = "WAITING_FOR_UPDATE"

local function Process(b)
    if b then
        -- print("Process", GetTime(), b:GetName(), b._status)
        if b._status == WAITING_FOR_INIT then
            -- print("processing_init", GetTime(), b:GetName())
            b._status = "processing"
            HandleIndicators(b)
            UnitButton_UpdateAuras(b)
        elseif b._status == WAITING_FOR_UPDATE then
            -- print("processing_update", GetTime(), b:GetName())
            b._indicatorsReady = true
            b._status = "processing"
            UnitButton_UpdateAuras(b)
        end

        CellLoadingBar.current = (CellLoadingBar.current or 0) + 1
        CellLoadingBar:SetValue(CellLoadingBar.current)
        b._status = nil
        b._config = nil
        queue[b] = nil
    else
        CellLoadingBar:Hide()
        CellLoadingBar.current = 0
        updater:Hide()
    end
end

updater:SetScript("OnUpdate", function()
    Process(next(queue))
    Process(next(queue))
end)

hooksecurefunc(updater, "Show", function()
    CellLoadingBar.total = F.Getn(queue)
    CellLoadingBar.current = 0
    CellLoadingBar:SetMinMaxValues(0, CellLoadingBar.total)
    CellLoadingBar:SetValue(0)
    CellLoadingBar:Show()
end)

local function FlushQueue()
    updater:Hide()
    wipe(queue)
end

function AddToInitQueue(b)
    b._indicatorsReady = nil
    b._status = WAITING_FOR_INIT
    b._config = Cell.vars.currentLayoutTable["indicators"]
    queue[b] = true
end

-- fix from MiliUI: for a button that changed what it is allowed to draw (compact pets)
function B.ReinitIndicators(b)
    if not Cell.vars.currentLayoutTable then return end
    AddToInitQueue(b)
    updater:Show()
end

function AddToUpdateQueue(b)
    if queue[b] then return end
    b._indicatorsReady = nil
    b._status = WAITING_FOR_UPDATE
    queue[b] = true
end
end -- local-budget block (update queue)

-------------------------------------------------
-- UpdateIndicators
-------------------------------------------------
local activeLayouts = {
    solo = nil,
    party = nil,
    raid = nil,
}

-- Container-backed indicators whose config is derived from ANOTHER indicator's settings, so
-- changing the source has to reconfigure the dependant too. Right now: the debuff row
-- subtracts whatever the Important Debuffs display claims, so touching that display's
-- category toggles (or its enabled state) must re-push the debuff row as well.
local CONTAINER_DEPENDENTS = {
    ["raidDebuffs"] = { "debuffs" },
}

-- Re-run ConfigureContainer for an indicator and anything derived from it. Reads the layout
-- ENTRY, which already holds the new value by the time UpdateIndicators fires.
local function PushContainerConfig(indicatorName)
    if not indicatorName or indicatorName == "" then return end
    -- ⚠ `layout` in the caller is the layout NAME (a string), not the table -- index the
    -- current layout TABLE. The caller has already returned unless this is the active layout.
    local entries = Cell.vars.currentLayoutTable and Cell.vars.currentLayoutTable["indicators"]
    if not entries then return end

    local names = { indicatorName }
    for _, dep in next, (CONTAINER_DEPENDENTS[indicatorName] or {}) do
        names[#names + 1] = dep
    end

    for _, name in next, names do
        local t
        for _, it in next, entries do
            if it["indicatorName"] == name then t = it break end
        end
        if t then
            F.IterateAllUnitButtons(function(b)
                local ind = b.indicators[name]
                if ind and ind.ConfigureContainer then PARTY_TARGET.Configure(b, ind, t) end
            end, true)
        end
    end
end

local function UpdateIndicators(layout, indicatorName, setting, value, value2)
    F.Log("layout", "|cffff7777UpdateIndicators:|r ", layout, indicatorName, setting, value, value2)

    -- FlushQueue()

    local currentLayout = Cell.vars.currentLayout
    local INDEX = Cell.vars.groupType

    if layout then
        -- Cell.Fire("UpdateIndicators", layout): indicators copy/import
        -- Cell.Fire("UpdateIndicators", xxx, ...): indicator updated
        for groupType, groupLayout in next, activeLayouts do
            if groupLayout == layout then
                activeLayouts[groupType] = nil -- update required
                F.Log("layout", "  -> UPDATE REQUIRED:", groupType)
            end
        end

        --! indicator changed, but not current layout
        if layout ~= currentLayout then
            F.Log("layout", "  -> NO UPDATE: not active layout")
            return
        end

    else -- Cell.Fire("UpdateIndicators")
        --! layout/groupType switched, check if update is required
        if activeLayouts[INDEX] == currentLayout then
            I.ResetCustomIndicatorTables()
            ResetIndicators()
            F.Log("layout", "  -> NO FULL UPDATE: only reset custom indicator tables")
            F.IterateAllUnitButtons(AddToUpdateQueue, true, nil, true)
            F.IterateSharedUnitButtons(AddToInitQueue)
            updater:Show()
            return
        end
    end

    if Cell.vars.isHidden then
        F.Log("layout", "  -> NO UPDATE: Cell is hidden")
        I.ResetCustomIndicatorTables()
        ResetIndicators()
        return
    end

    activeLayouts[INDEX] = currentLayout

    if not indicatorName then -- init
        F.Log("layout", "  -> FULL UPDATE", INDEX, currentLayout)
        I.ResetCustomIndicatorTables()
        ResetIndicators()
        F.IterateAllUnitButtons(AddToInitQueue, true)
        updater:Show()

    else
        -- changed in IndicatorsTab
        if setting == "enabled" then
            enabledIndicators[indicatorName] = value

            if indicatorName == "combatIcon" then
                F.IterateAllUnitButtons(function(b)
                    if not value then
                        b.indicators[indicatorName]:Hide()
                    end
                end, true)
            elseif indicatorName == "targetCounter" then
                I.EnableTargetCounter(value)
            elseif indicatorName == "targetedSpells" then
                I.EnableTargetedSpells(value)
            elseif indicatorName == "actions" then
                I.EnableActions(value)
            elseif indicatorName == "roleIcon" then
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateRole(b)
                end, true)
            elseif indicatorName == "leaderIcon" then
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateLeader(b)
                end, true)
            elseif indicatorName == "playerRaidIcon" then
                F.IterateAllUnitButtons(function(b)
                    B.UpdatePlayerRaidIcon(b, value)
                end, true)
            elseif indicatorName == "targetRaidIcon" then
                F.IterateAllUnitButtons(function(b)
                    B.UpdateTargetRaidIcon(b, value)
                end, true)
            elseif indicatorName == "readyCheckIcon" then
                F.IterateAllUnitButtons(function(b)
                    B.UpdateReadyCheckIcon(b, value)
                end, true)
            elseif indicatorName == "nameText" then
                F.IterateAllUnitButtons(function(b)
                    if value then
                        b.indicators[indicatorName]:Show()
                    else
                        b.indicators[indicatorName]:Hide()
                    end
                end, true)
            elseif indicatorName == "statusText" then
                F.IterateAllUnitButtons(function(b)
                    B.UpdateStatusText(b)
                end, true)
            elseif indicatorName == "healthText" then
                F.IterateAllUnitButtons(function(b)
                    if value then
                        b.indicators[indicatorName]:Show()
                        B.UpdateHealthText(b)
                    else
                        b.indicators[indicatorName]:Hide()
                    end
                end, true)
            elseif indicatorName == "powerText" then
                F.IterateAllUnitButtons(function(b)
                    b._shouldShowPowerText = ShouldShowPowerText(b)
                    CheckPowerEventRegistration(b)
                    if b._shouldShowPowerText then
                        B.UpdatePowerText(b)
                    else
                        b.indicators[indicatorName]:Hide()
                    end
                end, true)
            elseif indicatorName == "shieldBar" then
                F.IterateAllUnitButtons(function(b)
                    B.UpdateShield(b)
                end, true)
            elseif indicatorName == "healthThresholds" then
                if value then
                    I.UpdateHealthThresholds()
                end
                F.IterateAllUnitButtons(function(b)
                    B.UpdateHealth(b)
                end, true)
            elseif indicatorName == "missingBuffs" then
                I.EnableMissingBuffs(value)
                F.IterateAllUnitButtons(function(b)
                    UpdateIndicatorParentVisibility(b, indicatorName, value)
                end, true)
            else
                -- refresh
                F.IterateAllUnitButtons(function(b)
                    UpdateIndicatorParentVisibility(b, indicatorName, value)
                    if not value then
                        b.indicators[indicatorName]:Hide() -- hide indicators which is shown right now
                    end
                    UnitButton_UpdateAuras(b)
                end, true)
            end
        elseif setting == "position" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                if indicatorName == "statusText" then
                    indicator:SetPosition(value[1], value[2], value[3])
                else
                    P.ClearPoints(indicator)
                    local relativeTo = value[2] == "healthBar" and (b.widgets.healthArea or b.widgets.healthBar) or b
                    P.Point(indicator, value[1], relativeTo, value[3], value[4], value[5])
                end
                -- update arrangement
                if indicator.indicatorType == "icons" then
                    indicator:SetOrientation(indicator.orientation)
                end
            end, true)
        elseif setting == "anchor" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetAnchor(value)
            end, true)
        elseif setting == "frameLevel" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetFrameLevel(indicator:GetParent():GetFrameLevel()+value)
                -- container-backed indicators: the empty indicator frame moved, but the
                -- AuraContainer + its buttons live in a separate chain -- re-level it too.
                if indicator.container and indicator.container.SetContainerLevel then
                    indicator.container:SetContainerLevel(indicator:GetFrameLevel())
                end
            end, true)
        elseif setting == "size" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                if indicatorName == "debuffs" then
                    indicator:SetSize(value[1], value[2])
                    -- update debuffs' normal/big icon sizes
                    UnitButton_UpdateAuras(b)
                else
                    P.Size(indicator, value[1], value[2])
                end
            end, true)
        elseif setting == "size-border" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                P.Size(indicator, value[1], value[2])
                indicator:SetBorder(value[3])
            end, true)
        elseif setting == "thickness" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetThickness(value)
            end, true)
        elseif setting == "height" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                P.Height(indicator, value)
            end, true)
        elseif setting == "textWidth" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:UpdateTextWidth(value)
            end, true)
        elseif setting == "alpha" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetAlpha(value)
            end, true)
        elseif setting == "spacing" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetSpacing(value)
            end, true)
        elseif setting == "orientation" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetOrientation(value)
            end, true)
        elseif setting == "font" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetFont(unpack(value))
            end, true)
        elseif setting == "format" then
            if indicatorName == "healthText" then
                F.IterateAllUnitButtons(function(b)
                    local indicator = b.indicators[indicatorName]
                    indicator:SetFormat(value)
                    B.UpdateHealthText(b)
                end, true)
            elseif indicatorName == "powerText" then
                F.IterateAllUnitButtons(function(b)
                    local indicator = b.indicators[indicatorName]
                    indicator:SetFormat(value)
                    B.UpdatePowerText(b)
                end, true)
            end
        elseif setting == "color" then
            if indicatorName == "nameText" then
                indicatorColors[indicatorName] = value
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateNameTextColor(b)
                end, true)
            elseif indicatorName == "powerText" then
                indicatorColors[indicatorName] = value
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdatePowerTextColor(b)
                end, true)
            else
                F.IterateAllUnitButtons(function(b)
                    local indicator = b.indicators[indicatorName]
                    indicator:SetColor(unpack(value))
                end, true)
            end
        elseif setting == "colors" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetColors(value) -- update color on next SetCooldown
                UnitButton_UpdateAuras(b) -- call SetCooldown now
            end, true)
        elseif setting == "durationColor" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                if indicator and indicator.SetDurationColors then
                    indicator:SetDurationColors(value)
                    UnitButton_UpdateAuras(b)
                end
            end, true)
        elseif setting == "pandemicColor" then
            -- Like borderColor: only the manual rect (container fallback) needs this; the
            -- container-backed rect picks it up in PushContainerConfig below.
            F.IterateAllUnitButtons(function(b)
                local ind = b.indicators[indicatorName]
                if ind and ind.SetPandemicColor then
                    ind:SetPandemicColor(value)
                end
            end, true)
        elseif setting == "vehicleNamePosition" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:UpdateVehicleNamePosition(value)
            end, true)
        elseif setting == "statusColors" then
            F.IterateAllUnitButtons(function(b)
                UnitButton_UpdateStatusText(b)
            end, true)
        elseif setting == "num" then
            indicatorNums[indicatorName] = value
            if indicatorName == "targetedSpells" then
                I.UpdateTargetedSpellsNum(value)
            else
                -- refresh
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateAuras(b)
                end, true)
            end
        elseif setting == "numPerLine" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetNumPerLine(value)
            end, true)
        elseif setting == "roleTexture" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetRoleTexture(value)
                UnitButton_UpdateRole(b)
            end, true)
        elseif setting == "texture" then
            F.IterateAllUnitButtons(function(b)
                local indicator = b.indicators[indicatorName]
                indicator:SetTexture(value)
            end, true)
        elseif setting == "duration" or setting == "dispelFilters" then
            F.IterateAllUnitButtons(function(b)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "stack" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:SetStack(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "highlightType" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:UpdateHighlight(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "thresholds" then
            I.UpdateHealthThresholds()
            F.IterateAllUnitButtons(function(b)
                B.UpdateHealth(b)
            end, true)
        elseif setting == "showDuration" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:ShowDuration(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "animationStyle" then
            -- Only reaches the legacy widgets (crowdControls, and the fallback pools where
            -- AuraContainer is unsupported). Container-backed indicators get it from
            -- PushContainerConfig at the end of this function.
            F.IterateAllUnitButtons(function(b)
                local ind = b.indicators[indicatorName]
                if ind and ind.ShowAnimation then
                    ind:ShowAnimation(value)
                    UnitButton_UpdateAuras(b)
                end
            end, true)
        elseif setting == "borderColor" then
            -- Like animationStyle: only the legacy widgets need this (crowdControls, fallback
            -- pools). Container-backed indicators pick it up in PushContainerConfig below.
            F.IterateAllUnitButtons(function(b)
                local ind = b.indicators[indicatorName]
                if ind and ind.SetBorderColor then
                    ind:SetBorderColor(value)
                    UnitButton_UpdateAuras(b)
                end
            end, true)
        elseif setting == "privateAuraOptions" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:UpdateOptions(value)
            end, true)
        elseif setting == "powerTextFilters" then
            F.IterateAllUnitButtons(function(b)
                b._shouldShowPowerText = ShouldShowPowerText(b)
                CheckPowerEventRegistration(b)
                if b._shouldShowPowerText then
                    B.UpdatePowerText(b)
                else
                    b.indicators[indicatorName]:Hide()
                end
            end, true)
        elseif setting == "targetCounterFilters" then
            I.UpdateTargetCounterFilters()
        elseif setting == "maxValue" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:SetMaxValue(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "glowOptions" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:SetupGlow(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "glowTiming" then
            -- like pandemicColor: only the manual path needs this (row types forward it to
            -- their children); the container rebuilds from PushContainerConfig below
            -- (structural key)
            F.IterateAllUnitButtons(function(b)
                local ind = b.indicators[indicatorName]
                if ind and ind.SetGlowTiming then
                    ind:SetGlowTiming(value)
                end
            end, true)
        elseif setting == "iconStyle" then
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:SetIconStyle(value)
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "checkbutton" then
            if value == "showGroupNumber" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:ShowGroupNumber(value2)
                end, true)
            elseif value == "showTimer" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:SetShowTimer(value2)
                    UnitButton_UpdateStatusText(b)
                end, true)
            elseif value == "showBackground" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:ShowBackground(value2)
                end, true)
            elseif value == "hideIfEmptyOrFull" then
                if indicatorName == "powerText" then
                    F.IterateAllUnitButtons(function(b)
                        b.indicators[indicatorName]:SetHideIfEmptyOrFull(value2)
                        B.UpdatePowerText(b)
                    end, true)
                end
            elseif value == "hideInCombat" then
                indicatorBooleans[indicatorName] = value2
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateLeader(b)
                end, true)
            elseif value == "onlyEnableNotInCombat" then
                indicatorBooleans[indicatorName] = value2
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:Hide()
                end, true)
            elseif value == "onlyShowOvershields" then
                indicatorBooleans[indicatorName] = value2
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateShieldAbsorbs(b)
                end, true)
            elseif value == "showStack" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:ShowStack(value2)
                    UnitButton_UpdateAuras(b)
                end, true)
            elseif value == "showAnimation" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:ShowAnimation(value2)
                    UnitButton_UpdateAuras(b)
                end, true)
            elseif value == "trackByName" then
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateAuras(b)
                end, true)
            elseif value == "dispellableByMe" then
                indicatorBooleans[indicatorName] = value2
                F.IterateAllUnitButtons(function(b)
                    UnitButton_UpdateAuras(b)
                end, true)
            elseif value == "showTooltip" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:ShowTooltip(value2)
                end, true)
            elseif value == "enableBlacklistShortcut" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:EnableBlacklistShortcut(value2)
                end, true)
            elseif value == "hideDamager" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:HideDamager(value2)
                    UnitButton_UpdateRole(b)
                end, true)
            elseif value == "fadeOut" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:SetFadeOut(value2)
                    UnitButton_UpdateAuras(b)
                end, true)
            elseif value == "smooth" then
                F.IterateAllUnitButtons(function(b)
                    b.indicators[indicatorName]:EnableSmooth(value2)
                end, true)
            elseif value == "showAllSpells" then
                I.ShowAllTargetedSpells(value2)
            elseif value == "excludeImportant" or value == "bossBadge" or value == "dispelBadge" or value == "listOrder" then
                -- ⚠ Deliberately a no-op here: PushContainerConfig at the end of this
                -- function is what applies it. It must NOT reach the generic write below --
                -- indicatorBooleans is keyed by INDICATOR, not by setting, so a second
                -- checkbox on the same indicator overwrites the first. excludeImportant
                -- shares an indicator with dispellableByMe, the two badges with onlyShowTopGlow.
            else
                indicatorBooleans[indicatorName] = value2
            end
        elseif setting == "create" then
            I.UpdateIndicatorTable(value)
            F.IterateAllUnitButtons(function(b)
                local indicator = I.CreateIndicator(b, value)
                indicator.configs = value

                -- update position
                if value["position"] then
                    P.ClearPoints(indicator)
                    local relativeTo = value["position"][2] == "healthBar" and (b.widgets.healthArea or b.widgets.healthBar) or b
                    P.Point(indicator, value["position"][1], relativeTo, value["position"][3], value["position"][4], value["position"][5])
                end
                -- update anchor
                if value["anchor"] then
                    indicator:SetAnchor(value["anchor"])
                end
                -- update size
                if value["size"] then
                    P.Size(indicator, value["size"][1], value["size"][2])
                end
                -- update thickness
                if value["thickness"] then
                    indicator:SetThickness(value["thickness"])
                end
                -- update frameLevel
                if value["frameLevel"] then
                    indicator:SetFrameLevel(indicator:GetParent():GetFrameLevel()+value["frameLevel"])
                end
                -- update numPerLine
                if value["numPerLine"] then
                    indicator:SetNumPerLine(value["numPerLine"])
                end
                -- update spacing
                if value["spacing"] then
                    indicator:SetSpacing(value["spacing"])
                end
                -- update orientation
                if value["orientation"] then
                    indicator:SetOrientation(value["orientation"])
                end
                -- update font
                if value["font"] then
                    indicator:SetFont(unpack(value["font"]))
                end
                -- update color
                if value["color"] then
                    indicator:SetColor(unpack(value["color"]))
                end
                -- update colors
                if value["colors"] then
                    indicator:SetColors(value["colors"])
                end
                if indicator.SetDurationColors then
                    indicator:SetDurationColors(value["durationColor"])
                end
                if indicator.SetPandemicColor then
                    indicator:SetPandemicColor(value["pandemicColor"])
                end
                -- update texture
                if value["texture"] then
                    indicator:SetTexture(value["texture"])
                end
                -- update showAnimation
                if indicator.ShowAnimation then
                    if type(value["animationStyle"]) == "string" then
                        indicator:ShowAnimation(value["animationStyle"])
                    elseif type(value["showAnimation"]) == "boolean" then
                        indicator:ShowAnimation(value["showAnimation"])
                    end
                end
                if indicator.SetBorderColor then
                    indicator:SetBorderColor(value["borderColor"])
                end
                -- update showDuration
                if type(value["showDuration"]) ~= "nil" then
                    indicator:ShowDuration(value["showDuration"])
                end
                -- update showStack
                if type(value["showStack"]) ~= "nil" then
                    indicator:ShowStack(value["showStack"])
                end
                -- update duration
                if value["duration"] then
                    indicator:SetDuration(value["duration"])
                end
                -- update stack
                if value["stack"] then
                    indicator:SetStack(value["stack"])
                end
                -- update fadeOut
                if type(value["fadeOut"]) == "boolean" then
                    indicator:SetFadeOut(value["fadeOut"])
                end
                -- update glow
                if value["glowOptions"] then
                    indicator:SetupGlow(value["glowOptions"])
                end
                if indicator.SetGlowTiming then
                    indicator:SetGlowTiming(value["glowTiming"])
                end
                -- FirstRun: Healers
                if value["auras"] and #value["auras"] ~= 0 then
                    UnitButton_UpdateAuras(b)
                end
            end, true)
        elseif setting == "remove" then
            F.IterateAllUnitButtons(function(b)
                I.RemoveIndicator(b, indicatorName, value)
            end, true)
        elseif setting == "auras" then
            -- indicator auras changed, hide them all, then recheck whether to show
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:Hide()
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "debuffBlacklist" or setting == "dispelBlacklist" or setting == "defensives" or setting == "externals" or setting == "offensives" or setting == "crowdControls" or setting == "bigDebuffs" or setting == "debuffTypeColor" or setting == "castBy" then
            -- These settings live in CellDB, not in the layout entry, so the event carries
            -- no indicatorName and the generic ConfigureContainer pass above never sees it.
            -- But the containers read CellDB when they build their filters (the blacklist
            -- rides on excludeSpellIDs, the curated lists on includeSpellIDs), so the
            -- affected indicators have to be pushed through explicitly or they keep the
            -- old spell set until a /reload.
            local AFFECTED = {
                debuffBlacklist = { "debuffs" },
                defensives      = { "defensiveCooldowns", "allCooldowns" },
                externals       = { "externalCooldowns", "allCooldowns" },
                offensives      = { "offensiveCooldowns" },
                castBy          = { "defensiveCooldowns", "externalCooldowns", "allCooldowns" },
            }
            -- the palette is baked into each AuraButton at bind time; only a rebuild moves it
            if setting == "debuffTypeColor" and Cell.AuraDisplay then
                Cell.AuraDisplay.RefreshDispelPalette()
            end
            local names = AFFECTED[setting]
            local tables
            if names then
                local lt = Cell.vars.currentLayoutTable
                for _, it in next, (lt and lt["indicators"] or {}) do
                    for _, n in next, names do
                        if it["indicatorName"] == n then
                            tables = tables or {}
                            tables[n] = it
                        end
                    end
                end
            end
            F.IterateAllUnitButtons(function(b)
                if tables then
                    for n, t in next, tables do
                        local ind = b.indicators[n]
                        if ind and ind.ConfigureContainer then PARTY_TARGET.Configure(b, ind, t) end
                    end
                end
                UnitButton_UpdateAuras(b)
            end, true)
        elseif setting == "speed" then
            -- only Actions indicator has this option for now
            F.IterateAllUnitButtons(function(b)
                b.indicators[indicatorName]:SetSpeed(value)
            end, true)
        end

        -- 12.1 Route A: container-backed indicators read the WHOLE layout entry, not a single
        -- value, so any option change has to re-run ConfigureContainer or the container stays
        -- stale until a /reload. The layout entry already holds the new value by now.
        --
        -- ⚠ This runs AFTER the dispatch above, not before, and that ordering is the whole
        -- point: `setting == "create"` builds the indicator INSIDE the dispatch. Running
        -- first meant b.indicators[indicatorName] did not exist yet, so a freshly created
        -- indicator was skipped -- its container kept the Create() defaults, spellIDs stayed
        -- empty, BuildRecords returned no records and it rendered NOTHING. That is exactly
        -- what the first-run "create a Healers indicator?" prompt hit: blank until a /reload
        -- happened to run the HandleIndicators path, which configures containers properly.
        PushContainerConfig(indicatorName)

        -- fix from MiliUI: the branches above place and size the text for every button; a
        -- party target has its own arrangement, so put that one back
        if indicatorName == "nameText" or indicatorName == "healthText" then
            for _, b in pairs(Cell.unitButtons.partyTarget) do
                B.LayoutPartyTargetText(b)
            end
            for _, b in ipairs(Cell.unitButtons.pet) do
                if b.isPetChip then B.LayoutPartyTargetText(b) end
            end
        end
    end
end
Cell.RegisterCallback("UpdateIndicators", "UnitButton_UpdateIndicators", UpdateIndicators)

-- The dispel badge's school set is part of the Important Debuffs container config, and it
-- changes under the layout's feet: a second after login, and on every spec/talent change.
-- Re-push; SetOptions only rebuilds when the set actually differs.
Cell.RegisterCallback("DispellableChanged", "UnitButton_DispellableChanged", function()
    PushContainerConfig("raidDebuffs")
end)

-------------------------------------------------
-- ForEachAura
-------------------------------------------------
local function ForEachAuraHelper(button, func, continuationToken, ...)
    -- continuationToken is the first return value of GetAuraSlots()
    local n = select('#', ...)
    for i = 1, n do
        local slot = select(i, ...)
        local auraInfo = GetAuraDataBySlot(button.states.displayedUnit, slot)
        if auraInfo then
            -- auraInfo.index = i
            func(button, auraInfo)
        end
        -- local done = func(button, auraInfo)
        -- if done then
        --     -- if func returns true then no further slots are needed, so don't return continuationToken
        --     return nil
        -- end
    end
end

local function ForEachAura(button, filter, func)
    ForEachAuraHelper(button, func, GetAuraSlots(button.states.displayedUnit, filter))
end

-------------------------------------------------
-- ForEachAuraCache
-------------------------------------------------
local function ForEachAuraCache(button, filter, func)
    if filter == "HARMFUL" then
        for auraInstanceID, aura in next, button._debuffs_cache do
            func(button, aura)
        end
    elseif filter == "HELPFUL" then
        for auraInstanceID, aura in next, button._buffs_cache do
            func(button, aura)
        end
    end
end

-------------------------------------------------
-- UpdateAuraRefreshState
-------------------------------------------------
local function UpdateAuraRefreshState(auraInfo)
    if Cell.vars.iconAnimation == "duration" then
        local timeIncreased, countIncreased
        if Cell.isMidnight and (
            not F.IsValueNonSecret(auraInfo.expirationTime)
            or not F.IsValueNonSecret(auraInfo.oldExpirationTime)
            or not F.IsValueNonSecret(auraInfo.applications)
            or not F.IsValueNonSecret(auraInfo.oldApplications)
        ) then
            -- One or more fields are secret: can't do arithmetic/comparison (Midnight 12.0.0+)
            timeIncreased = false
            countIncreased = false
        else
            timeIncreased = auraInfo.oldExpirationTime and ((auraInfo.expirationTime or 0) - auraInfo.oldExpirationTime >= 0.5) or false
            countIncreased = auraInfo.oldApplications and (auraInfo.applications > auraInfo.oldApplications) or false
        end
        auraInfo.refreshing = timeIncreased or countIncreased
    elseif Cell.vars.iconAnimation == "stack" then
        if Cell.isMidnight and (
            not F.IsValueNonSecret(auraInfo.applications)
            or not F.IsValueNonSecret(auraInfo.oldApplications)
        ) then
            -- Secret applications: can't compare (Midnight 12.0.0+)
            auraInfo.refreshing = false
        else
            auraInfo.refreshing = auraInfo.oldApplications and (auraInfo.applications > auraInfo.oldApplications) or false
        end
    else
        auraInfo.refreshing = false
    end

    auraInfo.oldExpirationTime = nil
    auraInfo.oldApplications = nil
end

-------------------------------------------------
-- debuffs
-------------------------------------------------
-- cleuAuras
-- local cleuUnits = {}

-- NOTE: Weakened Soul has been removed in Dragonflight
-- won't show if not a priest, otherwise show mine only
-- local function FilterWeakenedSoul(spellId, caster)
--     if spellId ~= 6788 then return true end

--     if not Cell.vars.playerClassID == 5 then return end
--     return caster == "player"
-- end

local function ResetDebuffVars(self)
    self._debuffs.resurrectionFound = false
    self._debuffs.crowdControlsFound = 0

    self.states.BGOrb = nil -- TODO: move to _debuffs
end

local function HandleDebuff(self, auraInfo)
    local auraInstanceID = auraInfo.auraInstanceID
    local name = auraInfo.name
    -- auraInfo.icon may be a secret fileID on Midnight 12.0.0+
    -- SetTexture() accepts secret numbers, so this works as-is
    local icon = auraInfo.icon
    local count = auraInfo.applications
    -- Midnight 12.0.0+: dispelName may be secret (truthy, so `or ""` won't help); sanitize it
    local debuffType = (auraInfo.dispelName and (not issecretvalue or not issecretvalue(auraInfo.dispelName))) and auraInfo.dispelName or ""
    local expirationTime = auraInfo.expirationTime or 0
    local duration = auraInfo.duration
    -- Midnight 12.0.0+: expirationTime and duration may be secret even when spellId is not.
    -- Guard per-field: non-secret temporal fields get proper duration/cooldown display.
    local start
    if F.IsValueNonSecret(expirationTime) and F.IsValueNonSecret(duration) then
        start = expirationTime - duration
    else
        start = 0
        duration = 0
    end
    local source = auraInfo.sourceUnit
    local spellId = auraInfo.spellId
    -- local attribute = auraInfo.points[1] -- UnitAura:arg16

    auraInfo.refreshing = false

    -- check Bleed
    -- On Midnight in restricted context, spellId may be secret; I.CheckDebuffType guards internally
    debuffType = I.CheckDebuffType(debuffType, spellId)

    local isSecret = Cell.isMidnight and not F.IsAuraNonSecret(auraInfo)

    -- 12.1: same as HandleBuff -- a secret auraInstanceID can never key the cache. It also
    -- must not enter _debuffs_raid, because UnitButton_UpdateDebuffs feeds that back into
    -- _debuffs_cache[topAuraInstanceID] for the glow.
    local cacheable = F.IsValueNonSecret(auraInstanceID)

    -- Secret-aware fallback for the CENTRAL raid-debuff display: when spellId/name are
    -- secret the curated list can't match by ID, so classify via Blizzard's secret-safe
    -- HARMFUL|RAID filter instead. Only reachable when no AuraContainer backs the
    -- indicator (Classic, or the widget missing) -- when one does, it owns classification
    -- and this per-aura C call was pure waste on every single debuff.
    local secretIsRaidDebuff = false
    local debuffUnit = self.states.displayedUnit
    if Cell.isMidnight and IsAuraFilteredOutByInstanceID and auraInstanceID and debuffUnit
        and not self.indicators.raidDebuffs.container then
        secretIsRaidDebuff = not IsAuraFilteredOutByInstanceID(debuffUnit, auraInstanceID, "HARMFUL|RAID")
    end

    if duration or isSecret then
        UpdateAuraRefreshState(auraInfo)
        if cacheable then
            self._debuffs_cache[auraInstanceID] = auraInfo
        end

        -- The debuff row is AuraContainer-backed: Blizzard filters it (blacklist rides on
        -- excludeSpellIDs, dispellable-only on the filter string), so classifying every aura
        -- here was pure per-aura waste. bigDebuffs is gone with the spell-ID ban.
        local isDispelBlacklisted = false
        if F.IsAuraNonSecret(auraInfo) then
            isDispelBlacklisted = spellId and Cell.vars.dispelBlacklist[spellId] or false
        end

        -- user created indicators
        I.UpdateCustomIndicators(self, auraInfo)

        -- prepare raidDebuffs
        -- GetDebuffOrder is secret-safe: returns nil for secret spellId/name, so the
        -- curated list only ever matches NON-secret auras (old / not-cleanly-sealed
        -- content). This is the intentional fallback for the central indicator.
        local order = I.GetDebuffOrder(name, spellId, count)
        -- Secret fallback: classify secret debuffs as raid debuffs via HARMFUL|RAID.
        -- Never set when the AuraContainer backs this indicator (see above) -- letting
        -- this fire too would double-show every secret raid debuff.
        if not order and secretIsRaidDebuff then
            order = 10000
        end
        if IsEnabled(self, "raidDebuffs") and order and cacheable then
            auraInfo.raidDebuffOrder = order
            tinsert(self._debuffs_raid, auraInstanceID)

            if not indicatorBooleans["raidDebuffs"] then -- glow all
                local glowType, glowOptions = I.GetDebuffGlow(name, spellId, count)
                if glowType and glowType ~= "None" then
                    auraInfo.raidDebuffGlowType = glowType
                    auraInfo.raidDebuffGlowOptions = glowOptions
                    self._debuffs_glow_current[glowType] = glowOptions
                end
            end
        end

        if IsEnabled(self, "dispels") and debuffType and debuffType ~= "" then
            -- all dispels / only dispellableByMe
            if not indicatorBooleans ["dispels"]["dispellableByMe"] or I.CanDispel(debuffType) then
                if indicatorBooleans["dispels"][debuffType] then
                    if isDispelBlacklisted then
                        -- no highlight
                        self._debuffs_dispel[debuffType] = false
                    else
                        self._debuffs_dispel[debuffType] = true
                    end
                end
            end
        end

        -- crowdControls
        if IsEnabled(self, "crowdControls") and I.IsCrowdControls(name, spellId) and self._debuffs.crowdControlsFound < indicatorNums["crowdControls"] then
            self._debuffs.crowdControlsFound = self._debuffs.crowdControlsFound + 1
            self.indicators.crowdControls[self._debuffs.crowdControlsFound]:SetCooldown(start, duration, debuffType, icon, count, auraInfo.refreshing)
        end

        -- Per-aura check: only compare spellId if non-secret
        if F.IsAuraNonSecret(auraInfo) then
            -- resurrections: å›¾è…¾å¤ç”Ÿ/å¤ç”Ÿ
            if spellId == 255234 or spellId == 225080 then
                -- NOTE: this rez lasts longer than the debuff
                self._debuffs.resurrectionFound = true
                self.states.hasRezDebuff = true
            end

            -- BG orbs
            if spellId == 121164 then
                self.states.BGOrb = "blue"
            elseif spellId == 121175 then
                self.states.BGOrb = "purple"
            elseif spellId == 121176 then
                self.states.BGOrb = "green"
            elseif spellId == 121177 then
                self.states.BGOrb = "orange"
            end
        end
    end
end

local RAID_DEBUFFS_GLOW_TYPES = {"Normal", "Pixel", "Shine", "Proc"}

local function UnitButton_UpdateDebuffs(self, isFullUpdate)
    local unit = self.states.displayedUnit

    ResetDebuffVars(self)
    I.ResetCustomIndicators(self, "debuff")

    if isFullUpdate then
        wipe(self._debuffs_cache)
        ForEachAura(self, "HARMFUL", HandleDebuff)
    else
        ForEachAuraCache(self, "HARMFUL", HandleDebuff)
    end

    if not self._debuffs.resurrectionFound then
        self.states.hasRezDebuff = nil
    end

    -- 12.1: the central raid-debuff icons are AuraContainer-backed (see I.CreateRaidDebuffs).
    -- The manual curated-ID renderer that used to fill a 3-icon pool is gone along with the
    -- pool itself. The glow is kept: it paints the indicator frame, not an icon.
    if self._debuffs_raid[1] then
        -- The ID is non-secret by construction (HandleDebuff only inserts cacheable ones), but
        -- the cache entry can still be gone -- indexing that nil is a hard error, so read once.
        local topAura = self._debuffs_cache[self._debuffs_raid[1]]
        -- update glow
        if not indicatorBooleans["raidDebuffs"] then
            -- to make sure top glow has highest priority
            local topGlowType, topGlowOptions
            if topAura then
                topGlowType, topGlowOptions = topAura["raidDebuffGlowType"], topAura["raidDebuffGlowOptions"]
            end
            if topGlowType and topGlowType ~= "None" then
                self._debuffs_glow_current[topGlowType] = topGlowOptions
            end
            for t, o in next, self._debuffs_glow_current do
                self.indicators.raidDebuffs:ShowGlow(t, o, true)
            end
            for _, t in next, RAID_DEBUFFS_GLOW_TYPES do
                if not self._debuffs_glow_current[t] then
                    self.indicators.raidDebuffs:HideGlow(t)
                end
            end
            wipe(self._debuffs_glow_current)
        elseif topAura then
            self.indicators.raidDebuffs:ShowGlow(
                I.GetDebuffGlow(
                    topAura["name"],
                    topAura["spellId"],
                    topAura["applications"]
                )
            )
        end
    end

    -- 12.1: the debuff row is AuraContainer-backed (see I.CreateDebuffs). The manual
    -- scan that used to fill it is gone -- GetAuraSlots throws once auras are secret, so
    -- it froze in exactly the content it mattered for.

    -- update dispels -- skipped when a Blizzard AuraContainer backs the indicator (it
    -- drives itself from SetUnit and renders the secret dispel school blind). The manual
    -- path can't classify the school in restricted content anyway.
    if not self.indicators.dispels.container and (F.UnitInGroup(unit) or UnitIsFriend("player", unit)) then
        self.indicators.dispels:SetDispels(self._debuffs_dispel)
    end

    -- update crowdControls
    self.indicators.crowdControls:UpdateSize(self._debuffs.crowdControlsFound)

    -- user created indicators
    I.ShowCustomIndicators(self, "debuff")

    wipe(self._debuffs_dispel)
    wipe(self._debuffs_raid)
end

-------------------------------------------------
-- buffs
-------------------------------------------------
local function ResetBuffVars(self)
    self._buffs.tankActiveMitigationFound = false
    self._buffs.drinkingFound = false

    self.states.BGFlag = nil -- TODO: move to _buffs
end

local function HandleBuff(self, auraInfo)
    local auraInstanceID = auraInfo.auraInstanceID
    local name = auraInfo.name
    local expirationTime = auraInfo.expirationTime or 0
    local duration = auraInfo.duration
    -- Midnight 12.0.0+: expirationTime and duration may be secret even when spellId is not.
    -- Guard per-field: non-secret temporal fields get proper duration/cooldown display.
    local start
    if F.IsValueNonSecret(expirationTime) and F.IsValueNonSecret(duration) then
        start = expirationTime - duration
    else
        start = 0
        duration = 0
    end
    local spellId = auraInfo.spellId

    auraInfo.refreshing = false

    local isSecret = Cell.isMidnight and not F.IsAuraNonSecret(auraInfo)

    -- 12.1: auraInstanceID itself can be secret, and a secret can NEVER be a table key --
    -- reading or writing with one is an immediate Lua error. Note the global bail in
    -- UnitButton_UpdateAuras (ShouldAurasBeSecret) does NOT cover this: outside restricted
    -- content the global state is clear, yet individual auras still come back secret.
    local cacheable = F.IsValueNonSecret(auraInstanceID)

    if duration or isSecret then
        UpdateAuraRefreshState(auraInfo)
        if cacheable then
            self._buffs_cache[auraInstanceID] = auraInfo
        end

        -- NOTE: defensiveCooldowns / externalCooldowns / allCooldowns used to be driven from
        -- here by scanning each aura against curated spell tables (plus a BIG_DEFENSIVE /
        -- EXTERNAL_DEFENSIVE / RAID filter probe for secret auras). On 12.1 all three are
        -- AuraContainer-backed (see AttachBuffContainer) and drive themselves from SetUnit,
        -- so that path was dead code AND a second thing drawing icons on the same anchors.
        -- Removed: retail only, no fallback.

        -- tankActiveMitigation
        if IsEnabled(self, "tankActiveMitigation") and I.IsTankActiveMitigation(spellId) then
            self.indicators.tankActiveMitigation:SetCooldown(start, duration)
            self._buffs.tankActiveMitigationFound = true
        end

        -- drinking
        if IsEnabled(self, "statusText") and I.IsDrinking(name) then
            if not self.indicators.statusText:GetStatus() then
                self.indicators.statusText:SetStatus("DRINKING")
                self.indicators.statusText:Show()
            end
            self._buffs.drinkingFound = true
        end

        -- user created indicators
        I.UpdateCustomIndicators(self, auraInfo)

        -- Per-aura check: only compare spellId if non-secret
        if F.IsAuraNonSecret(auraInfo) then
            -- check BG flags for statusIcon
            if spellId == 156621 then
                self.states.BGFlag = "alliance"
            elseif spellId == 156618 then
                self.states.BGFlag = "horde"
            end
        end
    end
end

local function UnitButton_UpdateBuffs(self, isFullUpdate)
    local unit = self.states.displayedUnit

    ResetBuffVars(self)
    I.ResetCustomIndicators(self, "buff")

    if isFullUpdate then
        wipe(self._buffs_cache)
        ForEachAura(self, "HELPFUL", HandleBuff)
    else
        ForEachAuraCache(self, "HELPFUL", HandleBuff)
    end

    -- Mirror Image / Mass Barrier used to be injected here from CLEU (they leave no aura),
    -- straight onto the fallback icon pools and WITHOUT the .container gate the aura path
    -- had -- so they kept drawing on top of the AuraContainer. Removed with the rest of the
    -- legacy buff path; the containers own these anchors now.

    -- The fallback icon pools stay collapsed to zero. They are no longer fed by anything,
    -- and leaving a stale count is what left icons stuck on screen.
    self.indicators.defensiveCooldowns:UpdateSize(0)
    self.indicators.externalCooldowns:UpdateSize(0)
    self.indicators.offensiveCooldowns:UpdateSize(0)
    self.indicators.allCooldowns:UpdateSize(0)

    -- hide tankActiveMitigation
    if not self._buffs.tankActiveMitigationFound then
        self.indicators.tankActiveMitigation:Hide()
    end

    -- hide drinking
    if not self._buffs.drinkingFound and self.indicators.statusText:GetStatus() == "DRINKING" then
        -- self.indicators.statusText:Hide()
        self.indicators.statusText:SetStatus()
    end

    -- user created indicators
    I.ShowCustomIndicators(self, "buff")
end

-------------------------------------------------
-- aura tables
-------------------------------------------------
local function InitAuraTables(self)
    -- vars
    self._buffs = {}
    self._debuffs = {}

    -- for icon animation only
    self._buffs_cache = {}
    self._debuffs_cache = {}
    self._missing_auras = {}

    -- debuffs
    self._debuffs_dispel = {} -- [debuffType] = true/false
    self._debuffs_raid = {} -- {id1, id2, ...}
    self._debuffs_glow_current = {}
end

local function ResetAuraTables(self)
    wipe(self._buffs_cache)
    wipe(self._debuffs_cache)
    wipe(self._missing_auras)

    -- debuffs
    wipe(self._debuffs_dispel)
    wipe(self._debuffs_raid)

    -- raid debuffs glow
    wipe(self._debuffs_glow_current)
    if self.indicators.raidDebuffs then
        self.indicators.raidDebuffs:HideGlow()
    end

end

-- Mirror Image / Mass Barrier tracking used to live here, fed by COMBAT_LOG_EVENT_UNFILTERED.
-- Gone on 12.x twice over: addons cannot register CLEU at all, and the only consumers of
-- _mirror_image / _mass_barrier were the aura-scanning cooldown rows, which the AuraContainer
-- rewrite already replaced. Nothing read those flags any more.

-------------------------------------------------
-- functions
-------------------------------------------------

--! DRINKING is the one status that can outlive its aura. It is written by the manual buff
--! scan -- and that scan is exactly what stops running the moment auras go secret (a boss
--! pull, a key). A teammate who drank before the pull therefore wears "DRINKING" for the
--! whole fight, and nothing takes it off until that unit's next READABLE aura change, which
--! may not come until the group leaves the instance.
--!
--! Two rules, and both are free unless the status is actually up:
--!   * auras readable   -> ask the API whether a drink buff is still on the unit;
--!   * cannot tell      -> clear it. Nobody drinks through combat, and a status we can
--!                         neither verify nor refresh is a lie by default.
--! It re-appears by itself the moment a readable scan sees the buff again.
local function ClearStaleDrinking(self)
    local statusText = self.indicators and self.indicators.statusText
    if not statusText or statusText:GetStatus() ~= "DRINKING" then return end

    if I.HasDrinkAura(self.states.displayedUnit) == true then return end

    if self._buffs then self._buffs.drinkingFound = false end
    statusText:SetStatus()
end

UnitButton_UpdateAuras = function(self, updateInfo)
    if not self._indicatorsReady then return end

    local unit = self.states.displayedUnit
    if not unit then return end

    --! before the secret bails below, not after: those bails are the reason it gets stuck
    ClearStaleDrinking(self)

    -- 12.1 Route A: hand the current unit to the raid-debuff AuraContainer BEFORE the
    -- secret-payload bail below. The container is Blizzard-driven, so it keeps working
    -- for teammate debuffs precisely when the manual diff path cannot. SetUnit no-ops
    -- when the unit is unchanged.
    if self._containerIndicators then
        for _, ind in next, self._containerIndicators do
            if ind.SetContainerUnit then ind:SetContainerUnit(unit) end
        end
    end

    -- fix from MiliUI: a party-target button shows no aura indicator (PARTY_TARGET_INDICATORS),
    -- and it runs UpdateAll on the 0.25s tick -- the scan below had no reader, 16x/s in a 5-man
    if self.isTrimmed then return end

    -- 12.1: when auras are secret the payload cannot be diffed (isFullUpdate is a secret boolean,
    -- addedAuras a secret table) AND the slot-based full rescan below errors as well, because
    -- GetAuraSlots/GetAuraDataBySlot Lua-error while auras are secret. Nothing can be updated, so
    -- keep the last known state instead of erroring every UNIT_AURA. Cell needs to move to
    -- AuraContainers for a real fix.
    --
    -- The CanDiffAuraPayload guard below only covers INCREMENTAL updates (updateInfo ~= nil). A
    -- FULL update (updateInfo == nil, e.g. from UnitButton_UpdateAll) slips past it and reaches
    -- ForEachAura -> GetAuraSlots, which Lua-errors ("Auras cannot be accessed when secret while
    -- tainted") on every UpdateAll in restricted content. Bail here on the secret state itself so
    -- BOTH paths keep the last known state. The raid-debuff AuraContainer (SetContainerUnit above)
    -- is what actually drives teammate debuffs while this is secret.
    if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then
        self._auraScanMissed = true
        return
    end

    if updateInfo ~= nil and not F.CanDiffAuraPayload(updateInfo) then
        self._auraScanMissed = true
        return
    end

    -- fix from MiliUI: whatever those two bails dropped cannot be diffed back. A removal nobody
    -- saw leaves the aura in _debuffs_cache, and the incremental path below RE-RENDERS that
    -- cache -- so the manual widgets (crowdControls, debuff-type custom indicators) keep an icon
    -- for an aura nobody carries, through every later UNIT_AURA, until a roster change or a
    -- /reload. Only a full scan rebuilds the cache. UnitButton_OnTick runs this once auras are
    -- readable again, because the next UNIT_AURA for this unit may be a long way off.
    if self._auraScanMissed then
        self._auraScanMissed = nil
        updateInfo = nil
    end

    local isFullUpdate = not updateInfo or updateInfo.isFullUpdate

    if isFullUpdate then
        -- full update
        UnitButton_UpdateBuffs(self, true)
        UnitButton_UpdateDebuffs(self, true)
    else
        -- Classification via isHelpful/isHarmful is always safe; temporal fields are guarded at read sites.
        local buffsChanged, debuffsChanged
        wipe(self._missing_auras)

        if updateInfo.addedAuras then
            for _, aura in next, updateInfo.addedAuras do
                -- CanDiffAuraPayload only proves the PAYLOAD is diffable; individual auras
                -- inside it can still carry a secret auraInstanceID, which cannot key a table.
                if F.IsValueNonSecret(aura.auraInstanceID) then
                    if aura.isHelpful then
                        buffsChanged = true
                        self._buffs_cache[aura.auraInstanceID] = aura
                    end
                    if aura.isHarmful then
                        debuffsChanged = true
                        self._debuffs_cache[aura.auraInstanceID] = aura
                    end
                end
            end
        end

        if updateInfo.updatedAuraInstanceIDs then
            local aura
            for _, auraInstanceID in next, updateInfo.updatedAuraInstanceIDs do
                -- 12.1: the ID itself can be secret -- the old "auraInstanceID is NOT secret"
                -- assumption no longer holds. A secret cannot index a table at all, not even to
                -- test membership, so there is nothing to do but skip it.
                if not F.IsValueNonSecret(auraInstanceID) then
                    -- skip
                elseif self._buffs_cache[auraInstanceID] then
                    buffsChanged = true
                    aura = GetAuraDataByAuraInstanceID(unit, auraInstanceID)
                    if aura then
                        if F.IsAuraNonSecret(aura) then
                            -- Sanitize cached values: they may be secret even if new aura's spellId is not
                            local cachedExp = self._buffs_cache[auraInstanceID].expirationTime
                            local cachedApp = self._buffs_cache[auraInstanceID].applications
                            aura.oldExpirationTime = (cachedExp and F.IsValueNonSecret(cachedExp)) and cachedExp or 0
                            aura.oldApplications = (cachedApp and F.IsValueNonSecret(cachedApp)) and cachedApp or nil
                        end
                        self._buffs_cache[auraInstanceID] = aura
                    end
                elseif self._debuffs_cache[auraInstanceID] then
                    debuffsChanged = true
                    aura = GetAuraDataByAuraInstanceID(unit, auraInstanceID)
                    if aura then
                        if F.IsAuraNonSecret(aura) then
                            -- Sanitize cached values: they may be secret even if new aura's spellId is not
                            local cachedExp = self._debuffs_cache[auraInstanceID].expirationTime
                            local cachedApp = self._debuffs_cache[auraInstanceID].applications
                            aura.oldExpirationTime = (cachedExp and F.IsValueNonSecret(cachedExp)) and cachedExp or 0
                            aura.oldApplications = (cachedApp and F.IsValueNonSecret(cachedApp)) and cachedApp or nil
                        end
                        self._debuffs_cache[auraInstanceID] = aura
                    end
                else
                    aura = GetAuraDataByAuraInstanceID(unit, auraInstanceID)
                    if aura then
                        self._missing_auras[auraInstanceID] = aura
                    end
                end
            end
        end

        if updateInfo.removedAuraInstanceIDs then
            for _, auraInstanceID in next, updateInfo.removedAuraInstanceIDs do
                -- same as above: a secret ID can never have entered any of these tables
                if not F.IsValueNonSecret(auraInstanceID) then
                    -- skip
                elseif self._buffs_cache[auraInstanceID] then
                    self._buffs_cache[auraInstanceID] = nil
                    buffsChanged = true
                elseif self._debuffs_cache[auraInstanceID] then
                    self._debuffs_cache[auraInstanceID] = nil
                    debuffsChanged = true
                else
                    self._missing_auras[auraInstanceID] = nil
                end
            end
        end

        if next(self._missing_auras) then
            for _, aura in next, self._missing_auras do
                if F.IsAuraNonSecret(aura) and F.IsValueNonSecret(aura.auraInstanceID) then
                    if aura.isHelpful then
                        buffsChanged = true
                        self._buffs_cache[aura.auraInstanceID] = aura
                    elseif aura.isHarmful then
                        debuffsChanged = true
                        self._debuffs_cache[aura.auraInstanceID] = aura
                    end
                end
                -- Secret missing auras are silently dropped â€” they'll be
                -- picked up on the next full update if needed
            end
        end

        if buffsChanged then UnitButton_UpdateBuffs(self) end
        if debuffsChanged then UnitButton_UpdateDebuffs(self) end
    end

    I.UpdateStatusIcon(self)
end

-- Updates the health prediction calculator for a button (Midnight 12.0.0+)
-- Refresh the heal-prediction calculator for this button.
--
-- ⚠ AT MOST one refresh per button per frame on the OVERLAY paths (shield absorbs, heal
-- absorbs): a single UNIT_HEALTH already refreshed for all of them, and absorb-family
-- events often land several per button in one frame too.
--
-- ⚠ The health-states path passes force=true. "Game state cannot change inside one frame"
-- is FALSE on multi-packet frames: under load (a raid-wide AoE, mass deaths) the client
-- applies several server packets inside one rendered frame and dispatches events after
-- each, while GetTime() stays frozen -- so a stamp hit hands back a snapshot from an
-- EARLIER packet. Death makes that permanent: a bar painted from a stale pre-death
-- snapshot never gets another UNIT_HEALTH to repair it (the "dead but bar shows full"
-- freeze). The overlay painters can afford the stamp because absorbs keep producing events
-- that repaint them a frame later; the health VALUE has no such second chance.
--
-- Stamping the UNIT as well means a vehicle swap or a roster re-point in the same frame
-- still forces a real refresh.
local function UnitButton_UpdateCalculator(self, force)
    local unit = self.states.displayedUnit
    if not unit then return end
    local calc = self.widgets.healthCalculator
    if not calc then return end
    local now = GetTime()
    if not force and self.__calcStamp == now and self.__calcUnit == unit then return end
    self.__calcStamp, self.__calcUnit = now, unit
    UnitGetDetailedHealPrediction(unit, "player", calc)
end

local function UnitButton_UpdateHealthStates(self, diff)
    local unit = self.states.displayedUnit

    if Cell.isMidnight and self.widgets.healthCalculator then
        -- MIDNIGHT PATH: use calculator â€" no arithmetic on secrets
        -- force: the bar value below is a snapshot read, and a same-frame stamp skip here
        -- freezes a dying unit's bar at its pre-death health forever (see the comment on
        -- UnitButton_UpdateCalculator)
        UnitButton_UpdateCalculator(self, true)
        -- Store healthPercent for color logic.
        -- GetCurrentHealthPercent() returns a secret value inside PvP instances —
        -- Lua comparisons on secrets throw errors. Use it only when non-secret.
        local hpPct = self.widgets.healthCalculator:GetCurrentHealthPercent()
        if F.IsValueNonSecret(hpPct) then
            self.states.healthPercent = hpPct
        else
            -- Secret: 讀不到就填 0。⚠ 這個 0 只是給還在讀明文百分比的地方一個不會爆的值
            -- （pre-Midnight 的動畫、healthPercentOld…）, 它不是真的血量。
            -- 顏色不再依賴它：會隨血量變的模式（閾值三色、滿血換色）已經改走 ColorCurve,
            -- 由引擎在 C 端判斷落在哪一段, 見 UnitButton_ApplyHealthColorCurves。
            self.states.healthPercent = 0
        end
        -- Death detection uses non-secret boolean
        self.states.wasDead = self.states.isDead
        self.states.isDead = UnitIsDeadOrGhost(unit) or false
        -- Fallback: use UnitIsDeadOrGhost which is always non-secret
        self.states.wasDeadOrGhost = self.states.isDeadOrGhost
        self.states.isDeadOrGhost = UnitIsDeadOrGhost(unit) or false

        -- Health text: use calculator secret values
        if IsEnabled(self, "healthText") then
            local calc = self.widgets.healthCalculator
            local health = calc:GetCurrentHealth()
            local maxHealth = calc:GetMaximumHealth()
            local totalAbsorbs = calc:GetTotalDamageAbsorbs()
            local healAbsorbs = calc:GetTotalHealAbsorbs()
            -- Pass calc so SetValue can route through Midnight curve/format methods when values are secret.
            self.indicators.healthText:SetValue(health, maxHealth, totalAbsorbs, healAbsorbs, calc)
            self.indicators.healthText:Show()
        else
            self.indicators.healthText:Hide()
        end

        -- Fire death-state change callbacks
        if self.states.wasDead ~= self.states.isDead then
            UnitButton_UpdateStatusText(self)
            I.UpdateStatusIcon_Resurrection(self)
            if not self.states.isDead then
                self.states.hasSoulstone = nil
                I.UpdateStatusIcon(self)
            end
        end
        if self.states.wasDeadOrGhost ~= self.states.isDeadOrGhost then
            I.UpdateStatusIcon_Resurrection(self)
            UnitButton_UpdateHealthColor(self)
        end
    else
        -- CLASSIC/PRE-MIDNIGHT PATH: original logic preserved
        local health = UnitHealth(unit) + (diff or 0)
        local healthMax = UnitHealthMax(unit)
        health = min(health, healthMax) --! diff

        self.states.health = health
        self.states.healthMax = healthMax
        self.states.totalAbsorbs = UnitGetTotalAbsorbs(unit)
        self.states.healAbsorbs = UnitGetTotalHealAbsorbs(unit)

        if healthMax == 0 then
            self.states.healthPercent = 0
        else
            self.states.healthPercent = health / healthMax
        end

        self.states.wasDead = self.states.isDead
        self.states.isDead = health == 0
        if self.states.wasDead ~= self.states.isDead then
            UnitButton_UpdateStatusText(self)
            I.UpdateStatusIcon_Resurrection(self)
            if not self.states.isDead then
                self.states.hasSoulstone = nil
                I.UpdateStatusIcon(self)
            end
        end

        self.states.wasDeadOrGhost = self.states.isDeadOrGhost
        self.states.isDeadOrGhost = UnitIsDeadOrGhost(unit)
        if self.states.wasDeadOrGhost ~= self.states.isDeadOrGhost then
            I.UpdateStatusIcon_Resurrection(self)
            UnitButton_UpdateHealthColor(self)
        end

        if IsEnabled(self, "healthText") then -- and not self.states.isDeadOrGhost then
            self.indicators.healthText:SetValue(health, healthMax, self.states.totalAbsorbs, self.states.healAbsorbs)
            self.indicators.healthText:Show()
        else
            self.indicators.healthText:Hide()
        end
    end
end

local function UnitButton_UpdatePowerStates(self)
    local unit = self.states.displayedUnit
    if not unit then return end

    -- fix from MiliUI: a party-target button has no power bar and no power text, so these
    -- two reads had no reader at all -- see PARTY_TARGET_INDICATORS
    if self.isTrimmed then return end

    self.states.power = UnitPower(unit)
    self.states.powerMax = UnitPowerMax(unit)
    -- powerMax can be secret on arena pets / enemy PvP; IsAuraRestricted misses this.
    if not (Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(self.states.powerMax)) then
        if self.states.powerMax <= 0 then self.states.powerMax = 1 end
    end
end

-------------------------------------------------
-- power filter funcs
-------------------------------------------------
local function GetRole(b)
    if b.states.role and b.states.role ~= "NONE" then
        return b.states.role
    end

    local info = LGI:GetCachedInfo(b.states.guid)
    if not info then return end
    return info.role
end

ShouldShowPowerText = function(b)
    if not IsEnabled(b, "powerText") then return end
    if not (b:IsVisible() or b.isPreview) then return end

    if not b.states.guid then
        return true
    end

    local class, role
    if b.states.inVehicle then
        class = "VEHICLE"
    elseif F.IsPlayer(b.states.guid) then
        class = b.states.class
        role = GetRole(b)
    elseif F.IsPet(b.states.guid) then
        class = "PET"
    elseif F.IsNPC(b.states.guid) then
        if UnitInPartyIsAI(b.states.unit) then
            class = b.states.class
            role = GetRole(b)
        else
            class = "NPC"
        end
    elseif F.IsVehicle(b.states.guid) then
        class = "VEHICLE"
    end

    if class then
        if type(indicatorCustoms["powerText"][class]) == "boolean" then
            return indicatorCustoms["powerText"][class]
        else
            if role then
                return indicatorCustoms["powerText"][class][role]
            else
                return true -- show power if role not found
            end
        end
    end

    return true
end

ShouldShowPowerBar = function(b)
    if not (b:IsVisible() or b.isPreview) then return end
    if not b.powerSize or b.powerSize == 0 then return end

    if not b.states.guid then
        return true
    end

    local class, role
    if b.states.inVehicle then
        class = "VEHICLE"
    elseif F.IsPlayer(b.states.guid) then
        class = b.states.class
        role = GetRole(b)
    elseif F.IsPet(b.states.guid) then
        class = "PET"
    elseif F.IsNPC(b.states.guid) then
        if UnitInPartyIsAI(b.states.unit) then
            class = b.states.class
            role = GetRole(b)
        else
            class = "NPC"
        end
    elseif F.IsVehicle(b.states.guid) then
        class = "VEHICLE"
    end

    if class and Cell.vars.currentLayoutTable then
        if type(Cell.vars.currentLayoutTable["powerFilters"][class]) == "boolean" then
            return Cell.vars.currentLayoutTable["powerFilters"][class]
        else
            if role then
                return Cell.vars.currentLayoutTable["powerFilters"][class][role]
            else
                return true -- show power if role not found
            end
        end
    end

    return true
end

CheckPowerEventRegistration = function(b)
    -- UNIT_POWER_FREQUENT is the single noisiest event in the game -- every rogue's energy,
    -- every mana tick, on every unit -- so it is scoped to this button's tokens like the rest
    -- (see RegisterUnitScopedEvents). No unit yet = nothing to listen for.
    local u, du = ScopeTokens(b)
    if u and b:IsVisible() and not b.isPreview and (b._shouldShowPowerText or b._shouldShowPowerBar) then
        b:RegisterUnitEvent("UNIT_POWER_FREQUENT", u, du)
        b:RegisterUnitEvent("UNIT_MAXPOWER", u, du)
        b:RegisterUnitEvent("UNIT_DISPLAYPOWER", u, du)
        return true
    else
        b:UnregisterEvent("UNIT_POWER_FREQUENT")
        b:UnregisterEvent("UNIT_MAXPOWER")
        b:UnregisterEvent("UNIT_DISPLAYPOWER")
        return false
    end
end

-- fix from MiliUI: max health reduction. The slot the health bar used to fill is now
-- healthArea, and the health bar itself hangs off it:
--
--   healthArea   the full health slot. What ShowPowerBar / HidePowerBar used to anchor the
--                health bar to, and what the power bar and "anchor to health bar" indicators
--                anchor to now -- so none of them move when the health bar shortens.
--                It is also a StatusBar used as a RULER: its value is (1 - lost share), its
--                (invisible) fill texture ends exactly where the health bar should end.
--   healthBar    near edge on healthArea, far edge on the ruler's fill edge. Everything that
--                SetAllPoints the health bar (midLevelFrame, shields, heal absorb) and the
--                health-loss texture shortens with it for free.
--   maxHealthLoss   the stretch between the ruler's edge and the end of healthArea.
--
-- The ruler lets the ENGINE do the proportion: nothing here reads a frame size, so there is
-- no pixel maths, no stale width before the first layout pass, and a resize just works.
-- Health fills left -> right (horizontal) or bottom -> top (vertical / vertical_health);
-- the far end, where max health would be, is where the bar gives way.
function B.MHL.Anchor(b)
    local w = b.widgets
    local area, healthBar = w.healthArea, w.healthBar
    local ruler = area:GetStatusBarTexture()
    local loss, divider = w.maxHealthLoss, w.maxHealthLossDivider

    P.ClearPoints(healthBar)
    P.ClearPoints(loss)
    P.ClearPoints(divider)
    if b.orientation == "horizontal" or not b.orientation then
        P.Point(healthBar, "TOPLEFT", area, "TOPLEFT")
        P.Point(healthBar, "BOTTOMRIGHT", ruler, "BOTTOMRIGHT")
        P.Point(loss, "TOPLEFT", ruler, "TOPRIGHT")
        P.Point(loss, "BOTTOMRIGHT", area, "BOTTOMRIGHT")
        P.Point(divider, "TOPLEFT", loss, "TOPLEFT")
        P.Point(divider, "BOTTOMLEFT", loss, "BOTTOMLEFT")
        divider.height = nil  -- P.Resize replays whichever is stored; only one axis is ours
        P.Width(divider, 1)
    else
        P.Point(healthBar, "BOTTOMLEFT", area, "BOTTOMLEFT")
        P.Point(healthBar, "TOPRIGHT", ruler, "TOPRIGHT")
        P.Point(loss, "BOTTOMLEFT", ruler, "TOPLEFT")
        P.Point(loss, "TOPRIGHT", area, "TOPRIGHT")
        P.Point(divider, "BOTTOMLEFT", loss, "BOTTOMLEFT")
        P.Point(divider, "BOTTOMRIGHT", loss, "BOTTOMRIGHT")
        divider.width = nil
        P.Height(divider, 1)
    end
end

local function ShowPowerBar(b)
    b.widgets.powerBar:Show()
    b.widgets.powerBarLoss:Show()
    b.widgets.gapTexture:SetShown(CELL_BORDER_SIZE ~= 0)

    -- fix from MiliUI: healthArea, not healthBar -- see B.MHL.Anchor. The power bar used to
    -- anchor to the health bar's edges; on "vertical" that is its TOP edge, which is exactly
    -- the edge a max health reduction pulls down.
    local area = b.widgets.healthArea
    P.ClearPoints(area)
    P.ClearPoints(b.widgets.powerBar)
    if b.orientation == "horizontal" or b.orientation == "vertical_health" then
        P.Point(area, "TOPLEFT", b, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        P.Point(area, "BOTTOMRIGHT", b, "BOTTOMRIGHT", -CELL_BORDER_SIZE, b.powerSize + CELL_BORDER_SIZE * 2)
        P.Point(b.widgets.powerBar, "TOPLEFT", area, "BOTTOMLEFT", 0, -CELL_BORDER_SIZE)
        P.Point(b.widgets.powerBar, "BOTTOMRIGHT", b, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    else
        P.Point(area, "TOPLEFT", b, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        P.Point(area, "BOTTOMRIGHT", b, "BOTTOMRIGHT", -(b.powerSize + CELL_BORDER_SIZE * 2), CELL_BORDER_SIZE)
        P.Point(b.widgets.powerBar, "TOPLEFT", area, "TOPRIGHT", CELL_BORDER_SIZE, 0)
        P.Point(b.widgets.powerBar, "BOTTOMRIGHT", b, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    end
    B.MHL.Anchor(b)

    if b:IsVisible() then
        -- update now
        CheckPowerEventRegistration(b)
        UnitButton_UpdatePowerStates(b)
        UnitButton_UpdatePowerType(b)
        UnitButton_UpdatePowerMax(b)
        UnitButton_UpdatePower(b)
    end
end

local function HidePowerBar(b)
    CheckPowerEventRegistration(b)
    b.widgets.powerBar:Hide()
    b.widgets.powerBarLoss:Hide()
    b.widgets.gapTexture:Hide()

    -- fix from MiliUI: healthArea, see B.MHL.Anchor
    local area = b.widgets.healthArea
    P.ClearPoints(area)
    P.Point(area, "TOPLEFT", b, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
    P.Point(area, "BOTTOMRIGHT", b, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    B.MHL.Anchor(b)
end

-------------------------------------------------
-- unit button functions
-------------------------------------------------
local function UnitButton_UpdateTarget(self)
    -- fix from MiliUI: the target border never lights up on a party-target button.
    --
    -- ⚠ Before the displayedUnit read, so B.UpdateHighlightSize's "0 -> !0, show it again"
    -- call lands here too. The whole row IS targets -- lighting the one that happens to be
    -- the player's as well says nothing, and on the player's own slot it would be lit
    -- permanently. mouseoverHighlight is deliberately left alone: that one is click-casting's
    -- pointer feedback, and these buttons take click-castings like any other button.
    if self.isPartyTarget then
        self.widgets.targetHighlight:Hide()
        return
    end

    local unit = self.states.displayedUnit
    if not unit then return end

    -- 12.1: UnitIsUnit answers with a SECRET boolean as soon as either side is a unit you are
    -- not allowed to identify, and "target" becomes exactly that the moment the player targets
    -- a boss or an enemy player -- so a raw boolean test here is a hard Lua error, not a false.
    --
    -- Fail CLOSED (secret -> hide). The highlight marks ONE frame: "show on doubt" lights up
    -- every row in the raid at once, which is worse than a missing highlight and reads as the
    -- addon being broken. A wrongly-hidden highlight self-corrects on the next target change.
    if F.ToBool(UnitIsUnit(unit, "target")) then
        if highlightEnabled then self.widgets.targetHighlight:Show() end
    else
        self.widgets.targetHighlight:Hide()
    end
end


do -- local-budget block: CheckVehicleRoot / SpecRole are private to UnitButton_UpdateRole
local GetSpecialization = GetSpecialization or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
local GetSpecializationInfo = GetSpecializationInfo or (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo)

local function CheckVehicleRoot(self, petUnit)
    if not petUnit then return end

    local playerUnit = F.GetPlayerUnit(petUnit)

    local isRoot
    for i = 1, UnitVehicleSeatCount(playerUnit) do
        local controlType, occupantName, serverName, ejectable, canSwitchSeats = UnitVehicleSeatInfo(playerUnit, i)
        local pName = UnitName(playerUnit)
        -- On Midnight 12.0.0+, UnitName() may return a secret string in instances
        -- Comparing a secret string with == will error, so guard before comparing
        if not (Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(pName)) and pName == occupantName then
            isRoot = controlType == "Root"
            break
        end
    end

    self.indicators.roleIcon:SetRole(isRoot and "VEHICLE-ROOT" or "VEHICLE")
end

-- The player's OWN role when Blizzard has not assigned one. Deliberately NOT via
-- LibGroupInfo: LGI rebuilds its cache from the same PLAYER_SPECIALIZATION_CHANGED this
-- refreshes on, and whichever handler the client happens to call first would decide whether
-- we read the new spec or the old one. The spec itself is one call away and never stale.
local function SpecRole()
    -- fix from MiliUI: 永恆（WoW Forever）沒有專精，GetSpecialization 回的是主天賦樹索引，
    -- 查出來的角色是正式服專精的、對 1.x 天賦樹不準 —— 永恆只信隊伍指派的角色
    if Cell.isForever then return end
    if not (GetSpecialization and GetSpecializationInfo) then return end
    local index = GetSpecialization()
    if not index then return end
    return select(5, GetSpecializationInfo(index))
end

UnitButton_UpdateRole = function(self)
    local unit = self.states.unit
    if not unit then return end

    -- fix from MiliUI: a party-target button never shows a role. What it draws is whatever
    -- its member is looking at -- usually a mob, which has no role -- and on the rare pass
    -- where that IS a group member, the role already sits on that member's own frame.
    -- Bails before the lookup, not just before the icon: the fallback chain below costs a
    -- LibGroupInfo query per button per pass, four times a second.
    if self.isTrimmed then
        self.indicators.roleIcon:Hide()
        return
    end

    -- 12.1: secret for identity-restricted units (boss frames); roleIcon:SetRole compares it
    local role = F.Desecret(UnitGroupRolesAssigned(unit))
    self.states.role = role

    -- Blizzard only ASSIGNS a role in real group content. Solo, world groups and delves all
    -- answer "NONE" -- a delve hands the AI companion whatever role you picked for it and
    -- gives the player none at all -- so the icon hid itself exactly where the frame is one
    -- of two. GetRole() falls back to LibGroupInfo's spec-derived role, the same fallback
    -- the power filters have used all along. states.role keeps the ASSIGNED value so nothing
    -- else starts reading a derived role as an assigned one.
    -- Respecs are covered by PLAYER_SPECIALIZATION_CHANGED (registered below); solo there is
    -- no GROUP_ROSTER_UPDATE to do it for us.
    local iconRole = role
    if not iconRole or iconRole == "NONE" then
        if unit == "player" or F.ToBool(UnitIsUnit(unit, "player")) then
            iconRole = SpecRole() or role
        else
            iconRole = GetRole(self) or role
        end
    end

    local roleIcon = self.indicators.roleIcon
    if IsEnabled(self, "roleIcon") then

        roleIcon:SetRole(iconRole)

        --! check vehicle root
        -- Midnight 12.0.0+: guid may be secret for NPC/boss units
        if self.states.guid and not (issecretvalue and issecretvalue(self.states.guid)) and strfind(self.states.guid, "^Vehicle") and not UnitInPartyIsAI(unit) then
            CheckVehicleRoot(self, unit)
        end
    else
        roleIcon:Hide()
    end
end
end -- local-budget block (UnitButton_UpdateRole)

UnitButton_UpdateLeader = function(self, event)
    local unit = self.states.unit
    if not unit then return end

    local leaderIcon = self.indicators.leaderIcon

    if IsEnabled(self, "leaderIcon") then
        if indicatorBooleans["leaderIcon"] and (InCombatLockdown() or event == "PLAYER_REGEN_DISABLED") then
            leaderIcon:Hide()
            return
        end

        -- 12.1: both return secret booleans for identity-restricted units
        local isLeader = F.ToBool(UnitIsGroupLeader(unit))
        self.states.isLeader = isLeader
        local isAssistant = F.ToBool(UnitIsGroupAssistant(unit)) and IsInRaid()
        self.states.isAssistant = isAssistant

        leaderIcon:SetIcon(isLeader, isAssistant)
    else
        leaderIcon:Hide()
    end
end

--! fix from MiliUI: hand the marker index straight to Blizzard's own helper.
--!
--! ⚠ GetRaidTargetIndex is `SecretReturns = true` -- UNCONDITIONALLY secret, so a tainted
--! addon can never read the number. Cell guarded that with IsValueNonSecret and nil'd the
--! index, and the guard quietly meant the marker never appeared on ANY Cell frame. Classic
--! "the gate removed the feature, not the bug".
--!
--! SetRaidTargetIconTexture ACCEPTS the secret index -- measured, not deduced: MiliUI's own
--! unit frames have shipped on exactly this call since 12.1. Whatever the pre-12.x FrameXML
--! body did with `index - 1`, the shipping one puts the arithmetic on the engine side.
--!
--! ⚠ Do NOT hand-roll this with SetSpriteSheetCell "because the index is secret". That API
--! does take a secret cell, but UI-RaidTargetingIcons is a 4x4 sheet with only the first
--! eight cells used (each cell is 0.25 x 0.25 -- the bottom half is empty), so guessing 2
--! rows draws the wrong icon on every frame. The stock helper already knows the layout.
local function UnitButton_UpdatePlayerRaidIcon(self)
    local unit = self.states.displayedUnit
    if not unit then return end

    local playerRaidIcon = self.indicators.playerRaidIcon

    if not IsEnabled(self, "playerRaidIcon") then
        playerRaidIcon:Hide()
        return
    end

    --! a truthiness test on a NON-boolean secret is legal (unlike on a secret boolean),
    --! and an unmarked unit answers with a plain nil
    local index = GetRaidTargetIndex(unit)
    if index then
        SetRaidTargetIconTexture(playerRaidIcon.tex, index)
        playerRaidIcon:Show()
    else
        playerRaidIcon:Hide()
    end
end

local function UnitButton_UpdateTargetRaidIcon(self)
    local unit = self.states.displayedUnit
    if not unit then return end

    local targetRaidIcon = self.indicators.targetRaidIcon

    -- fix from MiliUI: cheapest test first -- see UnitButton_UpdateReadyCheck. This one also
    -- saves a string allocation per pass: the token below is built, not a constant.
    if not IsEnabled(self, "targetRaidIcon") then
        targetRaidIcon:Hide()
        return
    end

    -- same courier trick as the player icon above
    local index = GetRaidTargetIndex(unit.."target")
    if index then
        SetRaidTargetIconTexture(targetRaidIcon.tex, index)
        targetRaidIcon:Show()
    else
        targetRaidIcon:Hide()
    end
end

local function UnitButton_UpdateReadyCheck(self)
    local unit = self.states.unit
    if not unit then return end

    -- fix from MiliUI: cheapest test first. With the icon off this used to call
    -- GetReadyCheckStatus and throw the answer away -- on the party-target buttons that is
    -- four times a second forever, because they refresh on a ticker rather than on events.
    -- states.readyCheckStatus goes stale with it, which is safe: the only other reader is
    -- UnitButton_FinishReadyCheck, and that returns on the same test.
    if not IsEnabled(self, "readyCheckIcon") then
        self.indicators.readyCheckIcon:Hide()
        return
    end

    local status = GetReadyCheckStatus(unit)
    self.states.readyCheckStatus = status

    if IsEnabled(self, "readyCheckIcon") and status then
        -- self.widgets.readyCheckHighlight:SetVertexColor(unpack(READYCHECK_STATUS[status].c))
        -- self.widgets.readyCheckHighlight:Show()
        self.indicators.readyCheckIcon:SetStatus(status)
    else
        -- self.widgets.readyCheckHighlight:Hide()
        self.indicators.readyCheckIcon:Hide()
    end
end

local function UnitButton_FinishReadyCheck(self)
    if not IsEnabled(self, "readyCheckIcon") then return end

    if self.states.readyCheckStatus == "waiting" then
        -- self.widgets.readyCheckHighlight:SetVertexColor(unpack(READYCHECK_STATUS.notready.c))
        self.indicators.readyCheckIcon:SetStatus("notready")
    end
    C_Timer.After(6, function()
        -- self.widgets.readyCheckHighlight:Hide()
        self.indicators.readyCheckIcon:Hide()
    end)
end

UnitButton_UpdatePowerText = function(self)
    if not self._shouldShowPowerText then return end

    if self.states.powerMax and self.states.power and not self.states.isDeadOrGhost then
        -- Pass the unit so the percent formatter can use UnitPowerPercent(unit, nil, true, curve)
        -- which returns a plain 0-100 value in contexts where raw UnitPower would be secret.
        self.indicators.powerText:SetValue(self.states.power, self.states.powerMax, self.states.displayedUnit)
    else
        self.indicators.powerText:Hide()
    end
end

UnitButton_UpdatePowerTextColor = function(self)
    if not self._shouldShowPowerText then return end

    local unit = self.states.displayedUnit
    if not unit then return end

    if indicatorColors["powerText"][1] == "power_color" then
        self.indicators.powerText:SetColor(F.GetPowerColor(unit))
    elseif indicatorColors["powerText"][1] == "class_color" then
        self.indicators.powerText:SetColor(F.GetUnitClassColor(unit))
    else
        self.indicators.powerText:SetColor(unpack(indicatorColors["powerText"][2]))
    end
end

UnitButton_UpdatePowerMax = function(self)
    if not (self._shouldShowPowerBar and self.states.powerMax) then return end

    -- Force native SetMinMaxValues on Midnight. SmoothStatusBarMixin caches min/max
    -- internally and its per-frame Clamp() throws if either value was ever secret,
    -- so the Smooth path is unsafe even when the current powerMax happens to be plain.
    if barAnimationType == "Smooth" and not Cell.isMidnight then
        self.widgets.powerBar:SetMinMaxSmoothedValue(0, self.states.powerMax)
    else
        self.widgets.powerBar:SetMinMaxValues(0, self.states.powerMax)
    end
end

UnitButton_UpdatePower = function(self)
    if not (self._shouldShowPowerBar and self.states.power) then return end

    -- Midnight stays off the SmoothStatusBar tick (see UpdatePowerMax) but still animates:
    -- barInterp carries the easing into the engine's own SetValue.
    if Cell.isMidnight then
        self.widgets.powerBar:SetValue(self.states.power, ResolveBarInterp())
    else
        self.widgets.powerBar:SetBarValue(self.states.power)
    end
end

UnitButton_UpdatePowerType = function(self)
    if not self._shouldShowPowerBar then return end

    local unit = self.states.displayedUnit
    if not unit then return end

    local r, g, b, lossR, lossG, lossB
    local a = Cell.loaded and CellDB["appearance"]["lossAlpha"] or 1

    if not UnitIsConnected(unit) then
        r, g, b = 0.4, 0.4, 0.4
        lossR, lossG, lossB = 0.4, 0.4, 0.4
    else
        r, g, b, lossR, lossG, lossB, self.states.powerType = F.GetPowerBarColor(unit, self.states.class)
    end

    -- MiliUI (2026-11-13): "MiliUI Ombre" texture paints the fill as a two-colour gradient (Utils.lua)
    F.PaintBarFill(self.widgets.powerBar, false, r, g, b)
    self.widgets.powerBarLoss:SetVertexColor(lossR, lossG, lossB)
end

-------------------------------------------------
-- fix from MiliUI: max health reduction
--
-- A debuff that lowers MAXIMUM health makes UnitHealthMax shrink with it, so the bar is
-- full again at the new cap and the player cannot tell a fifth of their health is gone.
-- Blizzard's own frames (TempMaxHealthLossMixin) shorten the health bar by that share and
-- paint the freed stretch; this does the same (layout in B.MHL.Anchor).
--
-- GetUnitTotalModifiedMaxHealthPercent(unit) is the lost share, 0..1. 12.1's API docs give
-- it NO secret flag -- verified in a dungeon boss encounter: plain 0.2499 -- which makes it one
-- of the few health values a tainted addon can do layout maths with. Guarded anyway: a
-- secret or an error reads as 0, i.e. "draw nothing", never an arithmetic error.
-- Blizzard only draws a LOSS and clamps to 0..1; same here.
-------------------------------------------------
-- pct is plain, already clamped. Nothing at all happens while the share is unchanged -- this
-- sits in UnitButton_UpdateAll, which refreshOnUpdate buttons (spotlight) run every 0.25s.
-- b._maxHealthLoss == nil forces a repaint: a fresh button, or B.UpdateMaxHealthLoss after a
-- colour change.
function B.MHL.Set(b, pct)
    if b._maxHealthLoss == pct then return end
    b._maxHealthLoss = pct
    local w = b.widgets
    w.healthArea:SetValue(1 - pct)
    local shown = pct > 0
    local c = B.MHL.color
    if shown and c then
        w.maxHealthLoss:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
    w.maxHealthLoss:SetShown(shown)
    w.maxHealthLossDivider:SetShown(shown)
end
B.SetMaxHealthLoss = B.MHL.Set  -- the appearance preview draws its sample through this

function B.MHL.Update(self)
    local pct = 0
    -- a party-target button draws health, name and raid marker only (see PARTY_TARGET_INDICATORS)
    if B.MHL.enabled and B.MHL.api and not self.isTrimmed then
        local unit = self.states.displayedUnit
        if unit then
            local ok, v = pcall(B.MHL.api, unit)
            if ok and not F.IsSecretValue(v) and type(v) == "number" and v > 0 then
                -- keep 1% of the bar: at a value of 0 the ruler's fill texture has no extent
                -- and the health bar anchored to its edge would collapse with it
                pct = v < 0.99 and v or 0.99
            end
        end
    end
    B.MHL.Set(self, pct)
end

local function UnitButton_UpdateHealthMax(self)
    local unit = self.states.displayedUnit
    if not unit then return end

    UnitButton_UpdateHealthStates(self)

    if Cell.isMidnight and self.widgets.healthCalculator then
        -- MIDNIGHT PATH: pass secret maxHealth directly
        -- SetMinMaxSmoothedValue is a Lua mixin that does arithmetic (Clamp) â€” fails on secrets.
        -- Always use native SetMinMaxValues on Midnight since maxHealth may be secret.
        local maxHealth = self.widgets.healthCalculator:GetMaximumHealth()
        self.widgets.healthBar:SetMinMaxValues(0, maxHealth)
        -- Also update overlay bar ranges
        if self.widgets.incomingHeal then
            self.widgets.incomingHeal:SetMinMaxValues(0, maxHealth)
        end
        if self.widgets.shieldBar then
            self.widgets.shieldBar:SetMinMaxValues(0, maxHealth)
        end
        if self.widgets.shieldBarR then
            self.widgets.shieldBarR:SetMinMaxValues(0, maxHealth)
        end
        if self.widgets.absorbsBar then
            self.widgets.absorbsBar:SetMinMaxValues(0, maxHealth)
        end
    else
        -- CLASSIC/PRE-MIDNIGHT PATH: original logic
        if barAnimationType == "Smooth" then
            self.widgets.healthBar:SetMinMaxSmoothedValue(0, self.states.healthMax)
        else
            self.widgets.healthBar:SetMinMaxValues(0, self.states.healthMax)
        end
    end

    if Cell.vars.useThresholdColor or Cell.vars.useFullColor then
        UnitButton_UpdateHealthColor(self)
    end
end

local function UnitButton_UpdateHealth(self, diff, skipStateUpdates)
    local unit = self.states.displayedUnit
    if not unit then return end

    if not skipStateUpdates then
        UnitButton_UpdateHealthStates(self, diff)
    end

    if Cell.isMidnight and self.widgets.healthCalculator then
        -- MIDNIGHT PATH: pass secret values directly to status bar
        local calc = self.widgets.healthCalculator
        local health = calc:GetCurrentHealth()
        -- Native SetValue on Midnight — SetSmoothedValue (SetBarValue in Smooth mode) is a Lua
        -- mixin that does Clamp() arithmetic, which fails on secret values. barInterp asks the
        -- engine for the easing instead, so "Smooth" still animates a secret health value.
        self.widgets.healthBar:SetValue(health, ResolveBarInterp())
        if barAnimationType == "Flash" then
            -- Flash: we can't compute exact diff without arithmetic on secrets, so skip precise flash
            B.HideFlash(self)
        end

        if Cell.vars.useThresholdColor or Cell.vars.useFullColor then
            UnitButton_UpdateHealthColor(self)
        end

        -- Health thresholds: use EvaluateCurrentHealthPercent with a curve
        if IsEnabled(self, "healthThresholds") and self.widgets.healthCalculator then
            self.indicators.healthThresholds:CheckThresholdMidnight(self.widgets.healthCalculator)
        else
            self.indicators.healthThresholds:Hide()
        end

        -- CELL_FADE_OUT_HEALTH_PERCENT: use EvaluateMissingHealthPercent with a Curve to fade
        -- frames that are above the health threshold (healthy enough to fade out)
        -- fix from MiliUI: not on a party-target button -- see UnitButton_UpdateInRange
        if CELL_FADE_OUT_HEALTH_PERCENT and self.widgets.healthCalculator and not self.isTrimmed then
            RebuildFadeOutHealthCurve()
            if fadeOutHealthCurve and self.states.inRange and not self.states.secretRange then
                -- EvaluateCurrentHealthPercent feeds secret health% into the curve
                -- Curve output: 1.0 if below threshold (needs healing), outOfRangeAlpha if above
                local targetAlpha = self.widgets.healthCalculator:EvaluateCurrentHealthPercent(fadeOutHealthCurve)
                -- targetAlpha is a secret value â€” SetAlpha accepts secrets on Midnight
                self:SetAlpha(targetAlpha)
            end
        end
    else
        -- CLASSIC/PRE-MIDNIGHT PATH: original logic
        local healthPercent = self.states.healthPercent

        if barAnimationType == "Flash" then
            self.widgets.healthBar:SetValue(self.states.health)
            local diff = healthPercent - (self.states.healthPercentOld or healthPercent)
            if diff >= 0 or self.states.healthMax == 0 then
                B.HideFlash(self)
            elseif diff <= -0.05 and diff >= -1 then --! player (just joined) UnitHealthMax(unit) may be 1 ====> diff == -maxHealth
                B.ShowFlash(self, abs(diff))
            end
        else
            self.widgets.healthBar:SetBarValue(self.states.health)
        end

        if Cell.vars.useThresholdColor or Cell.vars.useFullColor then
            UnitButton_UpdateHealthColor(self)
        end

        self.states.healthPercentOld = healthPercent

        if IsEnabled(self, "healthThresholds") then
            self.indicators.healthThresholds:CheckThreshold(healthPercent)
        else
            self.indicators.healthThresholds:Hide()
        end

        if CELL_FADE_OUT_HEALTH_PERCENT and not self.isTrimmed then -- fix from MiliUI
            if self.states.inRange and healthPercent < CELL_FADE_OUT_HEALTH_PERCENT then
                A.FrameFadeIn(self, 0.25, self:GetAlpha(), 1)
            else
                A.FrameFadeOut(self, 0.25, self:GetAlpha(), CellDB["appearance"]["outOfRangeAlpha"])
            end
        end
    end
end

local function UnitButton_UpdateHealPrediction(self, skipStateUpdates)
    -- fix from MiliUI: no heal prediction on a party-target button. Incoming heals on
    -- somebody else's target are not a healing decision, and the bar is drawn from the health
    -- fill edge -- on a narrow target row it reads as the health bar being wrong.
    --! ⚠ Ahead of BOTH branches (Midnight and classic), because both of them draw.
    if self.isTrimmed then
        self.widgets.incomingHeal:Hide()
        return
    end

    if Cell.isMidnight and self.widgets.healPredictionCalculator then
        -- MIDNIGHT PATH: use a DEDICATED calculator for heal prediction.
        -- This keeps clamp/overflow settings isolated from the shared
        -- healthCalculator used by health, absorb, and heal-absorb reads.
        -- Bar is anchored to health fill edge (set in SetOrientation).
        -- SetMinMaxValues(0, maxHealth) + SetValue(incomingHeals) lets the
        -- C++ widget compute the proportional fill natively with secrets.
        if not predictionEnabled then
            self.widgets.incomingHeal:Hide()
            return
        end
        local unit = self.states.displayedUnit
        if not unit then return end
        local calc = self.widgets.healPredictionCalculator
        -- Configure clamp: 0 = MissingHealth (no overheal past frame edge)
        calc:SetIncomingHealClampMode(0)
        calc:SetIncomingHealOverflowPercent(1.0)
        -- Populate calculator with fresh data
        UnitGetDetailedHealPrediction(unit, "player", calc)
        local maxHealth = calc:GetMaximumHealth()
        local incomingHeals = calc:GetIncomingHeals()
        local bar = self.widgets.incomingHeal
        -- Set explicit size: bar fills from health edge across remaining bar space
        if self.orientation == "horizontal" then
            bar:SetWidth(self.widgets.healthBar:GetWidth())
        else
            bar:SetHeight(self.widgets.healthBar:GetHeight())
        end
        bar:SetMinMaxValues(0, maxHealth)
        bar:SetValue(incomingHeals)
        bar:Show()
        return
    end
    -- CLASSIC/PRE-MIDNIGHT PATH: original logic
    if not predictionEnabled then
        self.widgets.incomingHeal:Hide()
        return
    end

    local unit = self.states.displayedUnit
    if not unit then return end

    local value = UnitGetIncomingHeals(unit) or 0
    if value == 0 then
        self.widgets.incomingHeal:Hide()
        return
    end

    if not skipStateUpdates then
        UnitButton_UpdateHealthStates(self)
    end

    self.widgets.incomingHeal:SetValue(value / self.states.healthMax, self.states.healthPercent)
end

-- Toggle an overshield glow from a SECRET clamped-bool without reading it. SetAlphaFromBoolean
-- (the Midnight-safe primitive DandersFrames uses) sets alpha = 1 when isClamped is true, 0 when
-- false, so the texture stays Shown and alpha does the hiding. If the option is off, isClamped is
-- unavailable, or the API is missing on this client, just hide the glow outright.
function B.SetOvershieldGlow(glow, enabled, isClamped)
    if not glow then return end
    if enabled and isClamped ~= nil and glow.SetAlphaFromBoolean then
        glow:Show()
        glow:SetAlphaFromBoolean(isClamped, 1, 0)
    else
        glow:Hide()
    end
end

UnitButton_UpdateShieldAbsorbs = function(self, skipStateUpdates)
    -- fix from MiliUI: no shield of any kind on a party-target button -- neither the built-in
    -- widget (the white diagonal hatch on the right of the health bar) nor the shieldBar
    -- indicator (the yellow stub in the corner). This row is health, name and the raid
    -- marker; an absorb on a mob is not something the group acts on.
    --! ⚠ Ahead of BOTH branches (Midnight and classic), because both of them draw. The
    --! indicator is ALSO off the allowlist, so IsEnabled already answers false for it --
    --! this hides it outright so a stale fill from before the tool was switched on cannot
    --! survive on screen.
    if self.isTrimmed then
        self.widgets.shieldBar:Hide()
        self.widgets.shieldBarR:Hide()
        self.widgets.overShieldGlow:Hide()
        self.widgets.overShieldGlowR:Hide()
        --! guarded: this runs from B.UpdateShields, which the appearance path calls before
        --! the button has been handed its indicator config
        if self.indicators.shieldBar then self.indicators.shieldBar:Hide() end
        return
    end

    if Cell.isMidnight and self.widgets.healthCalculator then
        -- MIDNIGHT PATH: use calculator secret values
        if not shieldEnabled then
            self.widgets.shieldBar:Hide()
            self.widgets.shieldBarR:Hide()
            self.widgets.overShieldGlow:Hide()
            self.widgets.overShieldGlowR:Hide()
            self.indicators.shieldBar:Hide()
            return
        end
        local unit = self.states.displayedUnit
        if not unit then return end
        -- Refresh calculator so we have current data (critical for standalone UNIT_ABSORB_AMOUNT_CHANGED events)
        UnitButton_UpdateCalculator(self)
        -- ⚠ GetDamageAbsorbs()'s FIRST return is the absorb CLAMPED to missing health, so at full
        -- health it's 0 and the shield vanishes -- that was the "满血不显示护盾" bug. Its SECOND
        -- return, isClamped, is a secret bool that's true when the absorb overflows past max health
        -- (an overshield). Feed the bar the UNCLAMPED total instead (GetTotalDamageAbsorbs -- the
        -- same source healthText uses, off the calculator we just refreshed) so the shield stays
        -- visible at full health, and drive the overshield glow off isClamped -- never reading it
        -- -- exactly like DandersFrames.
        local _, isClamped = self.widgets.healthCalculator:GetDamageAbsorbs()
        local totalAbsorbs = self.widgets.healthCalculator:GetTotalDamageAbsorbs()
        -- Exactly ONE shield bar shows. Reverse fill draws from the RIGHT (the front of the health
        -- bar, so the shield reads as extra HP); forward fill draws from the left over the health.
        if overshieldReverseFillEnabled then
            self.widgets.shieldBar:Hide()
            self.widgets.shieldBarR:SetValue(totalAbsorbs)
            self.widgets.shieldBarR:Show()
        else
            self.widgets.shieldBar:SetValue(totalAbsorbs)
            self.widgets.shieldBar:Show()
            self.widgets.shieldBarR:Hide()
        end
        -- Overshield glow: independent direction toggle (overShieldGlowR = left edge, overShieldGlow
        -- = right edge). Only the chosen one is driven by isClamped; the other is hidden.
        if overshieldGlowReverseEnabled then
            self.widgets.overShieldGlow:Hide()
            B.SetOvershieldGlow(self.widgets.overShieldGlowR, overshieldEnabled, isClamped)
        else
            self.widgets.overShieldGlowR:Hide()
            B.SetOvershieldGlow(self.widgets.overShieldGlow, overshieldEnabled, isClamped)
        end

        -- Update shield indicator (user-configurable indicator on top of health bar)
        if IsEnabled(self, "shieldBar") then
            -- On Midnight the indicator is a StatusBar (see I.CreateShieldBar), so it takes the
            -- raw secret absorb + maxHealth and lets the native fill resolve the fraction --
            -- the pre-Midnight percent path can't touch secrets at all.
            -- NOTE: indicatorBooleans["shieldBar"] (onlyShowOvershields) can't be honored with
            -- secrets since we can't compute overshieldPercent. Show full absorbs instead.
            -- The bar stays Shown even at 0 absorbs: a zero-width fill renders nothing.
            self.indicators.shieldBar:Show()
            self.indicators.shieldBar:SetValue(totalAbsorbs, self.widgets.healthCalculator:GetMaximumHealth())
        else
            self.indicators.shieldBar:Hide()
        end
        return
    end

    -- CLASSIC/PRE-MIDNIGHT PATH: original logic
    local unit = self.states.displayedUnit
    if not unit then return end

    if not skipStateUpdates then
        UnitButton_UpdateHealthStates(self)
    end

    if self.states.totalAbsorbs > 0 then
        local shieldPercent = self.states.totalAbsorbs / self.states.healthMax

        if IsEnabled(self, "shieldBar") then
            if indicatorBooleans["shieldBar"] then
                -- onlyShowOvershields
                local overshieldPercent = (self.states.totalAbsorbs + self.states.health - self.states.healthMax) / self.states.healthMax
                if overshieldPercent > 0 then
                    self.indicators.shieldBar:Show()
                    self.indicators.shieldBar:SetValue(overshieldPercent)
                else
                    self.indicators.shieldBar:Hide()
                end
            else
                self.indicators.shieldBar:Show()
                self.indicators.shieldBar:SetValue(shieldPercent)
            end
        else
            self.indicators.shieldBar:Hide()
        end

        self.widgets.shieldBar:SetValue(shieldPercent, self.states.healthPercent)
    else
        self.indicators.shieldBar:Hide()
        self.widgets.shieldBar:Hide()
        self.widgets.overShieldGlow:Hide()
        self.widgets.shieldBarR:Hide()
        self.widgets.overShieldGlowR:Hide()
    end
end

local function UnitButton_UpdateHealAbsorbs(self, skipStateUpdates)
    -- fix from MiliUI: no heal absorb on a party-target button, for the same reason as the
    -- shield above -- and the glow sits on the health bar's own edge, where it reads as part
    -- of the bar rather than as an overlay.
    --! ⚠ Ahead of BOTH branches (Midnight and classic), because both of them draw.
    if self.isTrimmed then
        self.widgets.absorbsBar:Hide()
        self.widgets.overAbsorbGlow:Hide()
        return
    end

    if Cell.isMidnight and self.widgets.healthCalculator then
        -- MIDNIGHT PATH: use calculator secret values
        if not absorbEnabled then
            self.widgets.absorbsBar:Hide()
            self.widgets.overAbsorbGlow:Hide()
            return
        end
        local unit = self.states.displayedUnit
        if not unit then return end
        -- Refresh calculator so we have current data (critical for standalone UNIT_HEAL_ABSORB_AMOUNT_CHANGED events)
        UnitButton_UpdateCalculator(self)
        local healAbsorbs = self.widgets.healthCalculator:GetHealAbsorbs()
        self.widgets.absorbsBar:SetValue(healAbsorbs)
        self.widgets.absorbsBar:Show()
        return
    end

    -- CLASSIC/PRE-MIDNIGHT PATH: original logic
    if not absorbEnabled then
        self.widgets.absorbsBar:Hide()
        self.widgets.overAbsorbGlow:Hide()
        return
    end

    local unit = self.states.displayedUnit
    if not unit then return end

    if not skipStateUpdates then
        UnitButton_UpdateHealthStates(self)
    end

    if self.states.healAbsorbs > 0 then
        local absorbsPercent = self.states.healAbsorbs / self.states.healthMax
        self.widgets.absorbsBar:SetValue(absorbsPercent, self.states.healthPercent)
    else
        self.widgets.absorbsBar:Hide()
        self.widgets.overAbsorbGlow:Hide()
    end
end

local function UnitButton_UpdateThreat(self)
    -- fix from MiliUI: cheapest test first -- see UnitButton_UpdateReadyCheck
    local blink, border = IsEnabled(self, "aggroBlink"), IsEnabled(self, "aggroBorder")
    if not (blink or border) then
        self.indicators.aggroBlink:Hide()
        self.indicators.aggroBorder:Hide()
        return
    end

    local unit = self.states.displayedUnit
    if not unit or not UnitExists(unit) then return end

    -- 12.1: UnitThreatSituation is SecretWhenUnitThreatStateRestricted. Party/raid allies are
    -- normally readable, but a boss or a charmed ally is not -- and `status >= 1` on a secret
    -- number is a hard error, so the comparison has to be gated, not just the nil check.
    local status = UnitThreatSituation(unit)
    if F.IsValueNonSecret(status) and status and status >= 1 then
        if blink then
            self.indicators.aggroBlink:ShowAggro(GetThreatStatusColor(status))
        end
        if border then
            self.indicators.aggroBorder:ShowAggro(GetThreatStatusColor(status))
        end
    else
        self.indicators.aggroBlink:Hide()
        self.indicators.aggroBorder:Hide()
    end
end

local function UnitButton_UpdateThreatBar(self)
    if not IsEnabled(self, "aggroBar") then
        self.indicators.aggroBar:Hide()
        return
    end

    local unit = self.states.displayedUnit
    if not unit or not UnitExists(unit) then return end

    -- isTanking, status, scaledPercentage, rawPercentage, threatValue = UnitDetailedThreatSituation(unit, mobUnit)
    -- 12.1 splits this into TWO secret gates: `status` is SecretWhenUnitThreatStateRestricted,
    -- the percentages are SecretWhenUnitThreatValuesRestricted. They do NOT move together, so
    -- both need their own guard -- status because GetThreatStatusColor indexes a table with it.
    local _, status, scaledPercentage, rawPercentage = UnitDetailedThreatSituation(unit, "target")
    if F.IsValueNonSecret(status) and status then
        self.indicators.aggroBar:Show()
        -- SetSmoothedValue is a Lua mixin whose Clamp() would throw every tick on a secret percentage.
        -- Fall back to native SetValue when the threat percent is secret.
        if Cell.isMidnight and F.IsValueNonSecret and not F.IsValueNonSecret(scaledPercentage) then
            self.indicators.aggroBar:SetValue(scaledPercentage)
        else
            self.indicators.aggroBar:SetSmoothedValue(scaledPercentage)
        end
        self.indicators.aggroBar:SetStatusBarColor(GetThreatStatusColor(status))
    else
        self.indicators.aggroBar:Hide()
    end
end

local function UnitButton_UpdateCombatIcon(self)
    if not IsEnabled(self, "combatIcon") then return end

    local unit = self.states.displayedUnit
    if not unit then return end

    if not (indicatorBooleans["combatIcon"] and InCombatLockdown()) and UnitAffectingCombat(unit) then
        self.indicators.combatIcon:Show()
    else
        self.indicators.combatIcon:Hide()
    end
end

-- UNIT_IN_RANGE_UPDATE hands us `inRange` for the unit that changed. For a GROUP member
-- that is exactly what F.IsInRange computes anyway (UnitInRange, no spell refinement -- read
-- the group branch there), so taking it saves the whole call and, more to the point, makes
-- the fade instant instead of up to half a second late.
--
-- ⚠ Not a total replacement, which is why the periodic sweep survives at half its old rate:
--   * the event only exists for group members. A spotlight bound to target/focus/bossN, an
--     NPC frame or an Xtarget never fires it and is still swept.
--   * visibility stays ours to decide. The event answers "in range", and upstream's copy of
--     this in QuickAssist carries a "FIXME: BLIZZARD, IT'S BUGGY!" -- so a missed edge is
--     assumed, not ruled out, and the sweep corrects it within 0.5s.
local IsInRange = F.IsInRange
local function UnitButton_UpdateInRange(self, ir)
    local unit = self.states.displayedUnit
    if not unit then return end

    -- fix from MiliUI: a party-target button never fades for range. The row shows what a
    -- member is hitting, and "can I reach it" is not a question that row answers. It was
    -- not even answered consistently: for a hostile token the probe is a harmful-spell
    -- range check that comes out differently from one partyNtarget token to the next, so
    -- the same mob sat dimmed on one row and lit on the row below. The health fade reads
    -- inRange too and is gated on its own in UnitButton_UpdateHealth.
    if self.isPartyTarget then
        self.states.inRange = true
        self.states.wasInRange = true
        return
    end

    local inRange, secretInRange
    -- ⚠ secret test FIRST, then the nil test. `ir ~= nil` is still a comparison, and the
    -- payload for an identity-restricted teammate can arrive secret; F.IsValueNonSecret(nil)
    -- answers true, so ordering it this way costs nothing and keeps the nil case working.
    if F.IsValueNonSecret(ir) and ir ~= nil then
        local visible = UnitIsVisible(unit)
        if F.IsValueNonSecret(visible) and not visible then
            inRange = false
        else
            inRange = ir and true or false
        end
    else
        inRange, secretInRange = IsInRange(unit)
    end

    -- fix from MiliUI: the only answer is a SECRET boolean (12.1 restricted content). It used
    -- to come back as "in range", so classes with no friendly range spell (DK, DH, hunter,
    -- rogue, warrior) never saw a frame fade in combat. Let the engine pick the alpha from it
    -- without us reading it. No animated fade here -- it needs a readable start and end.
    if secretInRange ~= nil and self.SetAlphaFromBoolean then
        self.states.inRange = true -- readers of states.inRange keep the old "unknown = in range"
        self.states.wasInRange = nil -- next readable answer always re-applies its alpha
        if Cell.loaded then
            A.FrameFadeStop(self)
            self.states.secretRange = true
            self:SetAlphaFromBoolean(secretInRange, 1, CellDB["appearance"]["outOfRangeAlpha"])
        end
        return
    end
    -- A readable answer again. wasInRange was cleared on the secret path, so this is always a
    -- transition, and the secret-alpha check there takes care of the alpha.
    self.states.secretRange = nil

    -- Nil-safety: if IsInRange errors (e.g. secret value issue), default to true
    -- so frames don't grey out incorrectly
    if inRange == nil then inRange = true end

    self.states.inRange = inRange
    if Cell.loaded then
        if self.states.inRange ~= self.states.wasInRange then
            -- fix from MiliUI: GetAlpha() below can be secret (SetAlphaFromBoolean on the
            -- secret-range path, the health-fade curve); the fades snap to their end value then.
            if inRange then
                if CELL_FADE_OUT_HEALTH_PERCENT then
                    if Cell.isMidnight and self.widgets and self.widgets.healthCalculator then
                        -- Midnight: use Curve-based fade (secret-safe)
                        RebuildFadeOutHealthCurve()
                        if fadeOutHealthCurve then
                            local targetAlpha = self.widgets.healthCalculator:EvaluateCurrentHealthPercent(fadeOutHealthCurve)
                            self:SetAlpha(targetAlpha)
                        else
                            A.FrameFadeIn(self, 0.25, self:GetAlpha(), 1)
                        end
                    elseif not self.states.healthPercent or self.states.healthPercent < CELL_FADE_OUT_HEALTH_PERCENT then
                        A.FrameFadeIn(self, 0.25, self:GetAlpha(), 1)
                    else
                        A.FrameFadeOut(self, 0.25, self:GetAlpha(), CellDB["appearance"]["outOfRangeAlpha"])
                    end
                else
                    A.FrameFadeIn(self, 0.25, self:GetAlpha(), 1)
                end
            else
                A.FrameFadeOut(self, 0.25, self:GetAlpha(), CellDB["appearance"]["outOfRangeAlpha"])
            end
        end
        self.states.wasInRange = inRange
        -- self:SetAlpha(inRange and 1 or CellDB["appearance"]["outOfRangeAlpha"])
    end
end

-------------------------------------------------
-- unit-scoped event registration
--
-- Every event listed below is handled ONLY inside UnitButton_OnEvent's
-- `self.states.displayedUnit == unit or self.states.unit == unit` branch -- so let the ENGINE
-- do that filtering in C instead of waking 40 Lua handlers to throw 39 of them away.
--
-- The old shape was not subtly wasteful. With plain RegisterEvent, every UNIT_HEALTH /
-- UNIT_POWER_FREQUENT / UNIT_AURA fired by ANY unit in the world -- teammates, the boss,
-- every nameplate, your own energy ticking -- entered EVERY unit button's handler and was
-- rejected by a string compare. In a 20-man fight that is tens of thousands of pointless
-- Lua calls a second, and it scales with raid size times world activity.
--
-- ⚠ TWO units per registration, `unit` AND `displayedUnit`. They differ for the whole time
-- someone is in a vehicle (raid3 / raid3pet, player / vehicle) and BOTH tokens get dispatched
-- during the ride -- registering only one goes deaf halfway through.
--
-- ⚠ What is deliberately NOT scoped:
--   * UNIT_THREAT_LIST_UPDATE -- also handled in the OTHER branch, where it drives the threat
--     BAR from the payload of units this button is NOT bound to. Scoping it would silently
--     freeze that bar, with nothing to point at.
--   * PLAYER_FLAGS_CHANGED / INCOMING_SUMMON_CHANGED -- they carry a unit argument but are
--     not unit events, so RegisterUnitEvent does not filter them. They stay broadcast and
--     Lua-filtered; both are rare.
--   * READY_CHECK / READY_CHECK_CONFIRM / READY_CHECK_FINISHED -- broadcast, and no longer
--     Lua-filtered either: their unit argument can be SECRET in 12.1, and each button reads
--     its own status anyway. See the head of UnitButton_OnEvent.
-------------------------------------------------
-- fix from MiliUI: the three events whose ONLY job is to repaint the shield / heal-prediction
-- / heal-absorb overlay. Their handler is MarkOverlayDirty and nothing else, and all three
-- of those updaters now return immediately on a party-target button -- so registering them
-- there buys a dirty flag, a frame of OnUpdate and three early returns per absorb tick on
-- five buttons. UNIT_HEALTH is NOT in here: it marks the overlay too, but it also drives the
-- health bar, which this row very much does draw.
local OVERLAY_ONLY_EVENTS = {
    ["UNIT_HEAL_PREDICTION"] = true,
    ["UNIT_ABSORB_AMOUNT_CHANGED"] = true,
    ["UNIT_HEAL_ABSORB_AMOUNT_CHANGED"] = true,
    -- fix from MiliUI: max health reduction is not drawn on that row either
    ["UNIT_MAX_HEALTH_MODIFIERS_CHANGED"] = true,
}

local UNIT_SCOPED_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH",
    "UNIT_AURA",
    "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
    "UNIT_THREAT_SITUATION_UPDATE",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "UNIT_PET",
    "UNIT_FLAGS", "UNIT_FACTION", "UNIT_CONNECTION",
    "UNIT_IN_RANGE_UPDATE", "UNIT_NAME_UPDATE", "UNIT_PORTRAIT_UPDATE",
}
-- fix from MiliUI: max health reduction, handled ahead of the unit filter (see UnitButton_OnEvent).
-- Only where it exists: registering an event the client does not know is a hard error, and the
-- classic flavours have neither the event nor the API.
if B.MHL.api then
    tinsert(UNIT_SCOPED_EVENTS, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
end

-- The button's current token pair, or nil when it has no unit.
ScopeTokens = function(b)
    local u = b.states and b.states.unit
    if type(u) ~= "string" then return nil end
    local du = b.states.displayedUnit
    if du == u or type(du) ~= "string" then du = nil end
    return u, du
end

-- Register ONE scoped event for the button's current tokens. Used by the indicator toggles,
-- which turn a single event on and off without touching the rest.
local function RegisterScopedEvent(b, event)
    local u, du = ScopeTokens(b)
    if not u then return end
    b:RegisterUnitEvent(event, u, du)
end

-- Re-point every scoped registration at the button's current tokens. Called wherever those
-- tokens can change: the header assigning a unit, a vehicle swap, and the OnShow path that
-- registers everything from scratch.
--
-- ⚠ Gated on _eventsRegistered. The secure header assigns units to HIDDEN buttons too, and
-- registering there would resurrect events on a button OnHide had just torn down -- a hidden
-- raid slot quietly updating for whoever used to stand in it.
local function RegisterUnitScopedEvents(b)
    if not b._eventsRegistered then return end
    local u, du = ScopeTokens(b)
    if not u then return end
    for i = 1, #UNIT_SCOPED_EVENTS do
        local event = UNIT_SCOPED_EVENTS[i]
        -- fix from MiliUI: see OVERLAY_ONLY_EVENTS. PLAYER_TARGET_CHANGED is NOT dropped the
        -- same way, even though UnitButton_UpdateTarget is a no-op here: the player's own
        -- slot carries updateOnTargetChanged and re-reads the whole button from it
        -- (PartyFrame.lua's refreshUnitChange snippet).
        if not (b.isTrimmed and OVERLAY_ONLY_EVENTS[event]) then
            b:RegisterUnitEvent(event, u, du)
        end
    end
    -- UNIT_TARGET rides the targetRaidIcon toggle (see B.UpdateTargetRaidIcon); before Cell
    -- has loaded its indicator config everything is registered, matching UnitButton_RegisterEvents.
    if not Cell.loaded or IsEnabled(b, "targetRaidIcon") then
        b:RegisterUnitEvent("UNIT_TARGET", u, du)
    end
    CheckPowerEventRegistration(b)
end
B.RefreshUnitEvents = RegisterUnitScopedEvents -- fix from MiliUI: a pet going from compact to large

local function UnitButton_UpdateVehicleStatus(self)
    local unit = self.states.unit
    if not unit then return end

    local displayedUnit
    -- fix from MiliUI: never on a party-target button. Its token is "<member>target", and
    -- the pet derivation below would turn party2target into partypet2 the moment that
    -- member targets someone riding a vehicle -- the pet's health and shield under the
    -- target's name. The button shows the target itself, vehicle or not.
    if not self.isPartyTarget and UnitHasVehicleUI(unit) then -- or UnitInVehicle(unit) or UnitUsingVehicle(unit) then
        if unit == "player" then
            displayedUnit = "vehicle"
        else
            -- local prefix, id, suffix = strmatch(unit, "([^%d]+)([%d]*)(.*)")
            local prefix, id = strmatch(unit, "([^%d]+)([%d]*)")
            displayedUnit = prefix .. "pet" .. (id or "")
        end

        -- ⚠ Do not adopt a token that does not resolve YET. UNIT_ENTERED_VEHICLE fires at the
        -- START of the transition: "vehicle" is already a valid token by then, but it carries
        -- no data, so the name reads UNKNOWNOBJECT ("未知目標") and every health read lands on
        -- nothing. Adopting it there is sticky, too -- UpdateAll only re-runs when something
        -- sets _updateRequired, so the frame stayed wrong for the whole ride.
        --
        -- Stay on the real unit instead and let the UNIT_PET retry (the vehicle rides in the
        -- pet slot) pick it up once it exists. Same lesson as MiliUI_UnitFrames' EvalActiveUnit
        -- -- see the comment on the UNIT_PET branch in UnitButton_OnEvent.
        if not UnitExists(displayedUnit) then displayedUnit = nil end
    end

    if displayedUnit then
        self.states.inVehicle = true
        self.states.displayedUnit = displayedUnit
        self.indicators.nameText:UpdateVehicleName()
    else
        self.states.inVehicle = nil
        self.states.displayedUnit = self.states.unit
        self.indicators.nameText.vehicle:SetText("")
    end

    -- displayedUnit just moved; the scoped registrations are pinned to the OLD pair until
    -- they are re-pointed, and a button listening to the wrong token shows nothing at all.
    RegisterUnitScopedEvents(self)
end

-- 12.1: UnitIsAFK can return a SECRET boolean (or error) -- a direct boolean test on it
-- is a hard Lua error, which is why AFK was blanket-skipped on Midnight. Read it safely
-- instead (pcall + F.ToBool): true only when AFK is readable AND set, nil otherwise.
-- Matches how DandersFrames reads it (pcall + canaccessvalue) -- it IS readable for
-- party/raid members, so the old skip lost AFK unnecessarily.
local function SafeIsAFK(unit)
    if not UnitIsAFK then return nil end
    local ok, v = pcall(UnitIsAFK, unit)
    if not ok then return nil end
    return F.ToBool(v)
end

UnitButton_UpdateStatusText = function(self)
    local statusText = self.indicators.statusText
    if not IsEnabled(self, "statusText") then
        -- statusText:Hide()
        statusText:SetStatus()
        return
    end

    local unit = self.states.unit
    if not unit then return end

    self.states.guid = UnitGUID(unit) -- update!
    if not self.states.guid then return end

    if not UnitIsConnected(unit) and UnitIsPlayer(unit) then
        statusText:Show()
        statusText:SetStatus("OFFLINE")
        statusText:ShowTimer()
    -- 12.1: UnitIsAFK may be secret; SafeIsAFK reads it without erroring (was skipped
    -- entirely on Midnight before, which lost AFK even when it's perfectly readable).
    elseif SafeIsAFK(unit) then
        statusText:Show()
        statusText:SetStatus("AFK")
        statusText:ShowTimer()
    elseif UnitIsFeignDeath(unit) then
        statusText:Show()
        statusText:SetStatus("FEIGN")
        statusText:HideTimer(true)
    elseif UnitIsDeadOrGhost(unit) then
        statusText:Show()
        statusText:HideTimer(true)
        if UnitIsGhost(unit) then
            statusText:SetStatus("GHOST")
        else
            statusText:SetStatus("DEAD")
        end
    elseif C_IncomingSummon.HasIncomingSummon(unit) then
        statusText:Show()
        statusText:HideTimer()
        local status = C_IncomingSummon.IncomingSummonStatus(unit)
        if status == Enum.SummonStatus.Pending then
            statusText:SetStatus("PENDING")
        else
            if status == Enum.SummonStatus.Accepted then
                statusText:SetStatus("ACCEPTED")
            elseif status == Enum.SummonStatus.Declined then
                statusText:SetStatus("DECLINED")
            end
            C_Timer.After(6, function() UnitButton_UpdateStatusText(self) end)
        end
    elseif statusText:GetStatus() == "DRINKING" then
        -- update colors
        statusText:Show()
        statusText:SetStatus("DRINKING")
    else
        -- statusText:Hide()
        statusText:HideTimer(true)
        statusText:SetStatus()
    end
end

local function UnitButton_UpdateName(self)
    local unit = self.states.unit
    if not unit then return end

    -- unit name may be a secret string in instances on Midnight 12.0.0+
    -- FontString:SetText() accepts secrets, so display works without change
    -- However, any NAME COMPARISONS (name == something) will error if name is secret
    self.states.name = UnitName(unit)
    self.states.surname = F.UnitSurname(unit) -- fix from MiliUI: 永恆的姓氏（正式服是 nil）
    self.states.fullName = F.UnitFullName(unit)
    -- 12.1: UnitClass/UnitClassBase are secret when the unit's identity is restricted, and
    -- states.class is used as a RAID_CLASS_COLORS key downstream -- sanitise at the source
    self.states.class = F.Desecret(UnitClassBase(unit))
    self.states.guid = UnitGUID(unit)
    self.states.isPlayer = UnitIsPlayer(unit)

    self.indicators.nameText:UpdateName()
end

UnitButton_UpdateNameTextColor = function(self)
    local unit = self.states.unit
    if not unit then return end

    if IsEnabled(self, "nameText") then
        -- 12.1: UnitIsCharmed returns a secret boolean whenever auras are secret (ie. in combat)
        -- for anything other than the player/pet/vehicle tokens
        if indicatorColors["nameText"][1] == "class_color" or not UnitIsConnected(unit)
        or ((UnitIsPlayer(unit) or UnitInPartyIsAI(unit)) and F.ToBool(UnitIsCharmed(unit))) or self.states.inVehicle then
            self.indicators.nameText:SetColor(F.GetUnitClassColor(unit))
        else
            self.indicators.nameText:SetColor(unpack(indicatorColors["nameText"][2]))
        end
    end
end

UnitButton_UpdateHealthTextColor = function(self)
    local unit = self.states.unit
    if not unit then return end

    if IsEnabled(self, "healthText") then
        self.indicators.healthText:SetColor(F.GetUnitClassColor(unit))
    end
end

-- fix from MiliUI: health bar colours for the party-target buttons.
--
-- Cell paints every non-player unit the same green, which is right for a raid frame (the
-- only NPCs it draws are friendly) and wrong for a row of "what is my group hitting":
-- everything an enemy, an enemy of someone else's, and a friendly quest giver came out the
-- same shade. Two layers, the same two a nameplate uses -- reaction anywhere, and kind
-- inside a dungeon or raid, where everything is hostile and "is it a caster" is the
-- question worth a colour.
--
-- The palette is a SETTING (CellDB.tools.partyTargets.colors, shipped with the pack's
-- nameplate colours). Cached here rather than read through the database on every pass:
-- this runs four times a second per button.
--
-- ⚠ None of the APIs below is secret in 12.1 -- checked against
-- Blizzard_APIDocumentationGenerated/UnitDocumentation.lua: UnitSelectionType,
-- UnitIsTapDenied, UnitPlayerControlled, UnitIsFriend, UnitCanAttack, UnitClassification,
-- UnitEffectiveLevel, UnitIsLieutenant and UnitPowerType carry no
-- `SecretWhenUnitIdentityRestricted`, unlike UnitClassBase and UnitGroupRolesAssigned. So
-- these are plain values even for a boss and the branches are real branches. UnitPowerMax
-- DOES carry one, which is why "has mana" is asked by power TYPE.
local InvalidateHealthColor
do -- local-budget block: health colour helpers, private to UnitButton_UpdateHealthColor
   -- (InvalidateHealthColor is the one B.SetTexture / B.UpdateColor call from outside)
local partyTargetColors = {}

Cell.RegisterCallback("UpdateTools", "UnitButton_PartyTargetColors", function(which)
    if which and which ~= "partyTargets" then return end
    local db = CellDB and CellDB["tools"] and CellDB["tools"]["partyTargets"]
    partyTargetColors = db and db["colors"] or (Cell.defaults.partyTargets or {})["colors"] or {}
end)

--! The `quest` layer, top of the nameplate chain: a mob that still owes you an objective.
--!
--! ⚠ Open world only, and that is the nameplate rule's own gate, not a shortcut -- it bails
--! inside dungeons, raids and battlegrounds, and whenever the unit identity is secret. Both
--! come to the same thing here: the answer lives in the unit's TOOLTIP, and there is no
--! readable tooltip for a unit you are not allowed to identify.
--!
--! Cached by GUID. Scanning a tooltip four times a second per button would be the most
--! expensive thing on the row by a wide margin; this way it is one scan per creature, ever.
--!
--! ⚠ The GUID is read HERE, not taken from the button's `__displayedGuid`: OnTick only
--! refreshes that cache while UnitGUID is plaintext, so after a swap to an identity-secret
--! unit it still holds the previous creature's GUID -- readable, and wrong. The gate is the
--! engine's own `C_Secrets.ShouldUnitIdentityBeSecret` (the nameplate rule asks the same),
--! and a secret identity is never cached: the next readable unit gets a real scan.
--!
--! ⚠ Wrapped in do...end on purpose: UnitButton.lua's main chunk is close to Lua's
--! 200-local ceiling, and a block's locals give their registers back at its end.
local IsQuestUnit
do
    local questCache = {}

    local questCacheReset = CreateFrame("Frame")
    questCacheReset:RegisterEvent("PLAYER_ENTERING_WORLD")
    questCacheReset:RegisterEvent("QUEST_ACCEPTED")
    questCacheReset:RegisterEvent("QUEST_REMOVED")
--! ⚠ deliberately NOT QUEST_LOG_UPDATE: it fires on every objective tick, and each wipe
--! costs a fresh tooltip scan for every unit on the row. The cost of leaving it out is that
--! a mob whose objective you just finished keeps the colour until you accept or drop
--! something, or change zone -- a wrong shade for a while, against a scan storm mid-fight.
    questCacheReset:SetScript("OnEvent", function() wipe(questCache) end)

    local function ScanQuestUnit(unit)
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit and Enum.TooltipDataLineType) then return false end
    local info = C_TooltipInfo.GetUnit(unit)
    if not info or not info.lines then return false end

    local playerName = UnitName("player")
    local skip = false
    for _, line in ipairs(info.lines) do
        local t = line.type
        --! 12.1: a line's text can be a secret string even on a unit whose identity is
        --! readable (another player's name, for one). Comparing or pattern-matching a
        --! secret is a hard Lua error, so an unreadable line is treated as "not ours".
        local text = F.Desecret(line.leftText)
        if t == Enum.TooltipDataLineType.QuestPlayer then
            --! a NAME here means the objectives under it belong to that group member
            skip = text ~= playerName
        elseif t == Enum.TooltipDataLineType.QuestTitle then
            skip = false
        elseif not skip and t == Enum.TooltipDataLineType.QuestObjective and text then
            local have, need = strmatch(text, "(%d+)/(%d+)")
            if have and have ~= need then return true end
            local percent = strmatch(text, "(%d+)%%")
            if percent and percent ~= "100" then return true end
        end
    end
    return false
    end

    function IsQuestUnit(unit)
    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
        and F.ToBool(C_Secrets.ShouldUnitIdentityBeSecret(unit)) then
        return false
    end
    local guid = F.Desecret(UnitGUID(unit))
    if not guid then return false end
    local cached = questCache[guid]
    if cached == nil then
        cached = ScanQuestUnit(unit)
        questCache[guid] = cached
    end
    return cached
    end
end

local function EliteType(unit)
    local classification = UnitClassification(unit)

    if classification == "elite" then
        --! lieutenant first, same order as the nameplate rule: a lieutenant is the thing
        --! worth spending a cooldown on and it must not be lost to the boss test
        if UnitIsLieutenant and UnitIsLieutenant(unit) then return "miniboss" end
        if UnitEffectiveLevel(unit) == -1 then return "boss" end
        local hasMana = UnitHasPowerType and UnitHasPowerType(unit, Enum.PowerType.Mana)
            or UnitPowerType(unit) == Enum.PowerType.Mana
        return hasMana and "caster" or "melee"
    elseif classification == "normal" or classification == "trivial" or classification == "minus" then
        return "trivial"
    end
    --! rare / rareelite fall through to reaction on purpose: the nameplate rule has its own
    --! layer for those and this row is not where you go looking for a rare
end

local function ReactionColor(unit)
    --! quest sits above everything the nameplate chain does except class colours, and Cell
    --! already colours players by class before this is ever called
    if partyTargetColors["quest"]
        and Cell.vars.instanceType ~= "party" and Cell.vars.instanceType ~= "raid"
        and Cell.vars.instanceType ~= "pvp" and Cell.vars.instanceType ~= "arena"
        and IsQuestUnit(unit) then
        return partyTargetColors["quest"]
    end

    if not UnitPlayerControlled(unit) and UnitIsTapDenied(unit) then
        return partyTargetColors["tapped"]
    end

    -- UnitSelectionType is the nameplate's own classifier: 1 unfriendly, 2 neutral. Cell
    -- also ships for Classic, where the function may not exist -- same fallback Platynator
    -- carries, and UnitReaction's numbering is the mirror of it (3 unfriendly, 4 neutral).
    local neutral, unfriendly
    if UnitSelectionType then
        local selection = UnitSelectionType(unit)
        neutral, unfriendly = selection == 2, selection == 1
    else
        local reaction = UnitReaction(unit, "player")
        neutral, unfriendly = reaction == 4, reaction == 3
    end

    --! instances only, and never over a neutral -- both straight from the nameplate rule
    --! (`instancesOnly = true`, and the neutral test guarding it)
    if not neutral and (Cell.vars.instanceType == "party" or Cell.vars.instanceType == "raid") then
        local t = EliteType(unit)
        if t and partyTargetColors[t] then return partyTargetColors[t] end
    end

    if neutral then
        return partyTargetColors["neutral"]
    elseif unfriendly then
        return partyTargetColors["unfriendly"]
    elseif UnitIsFriend("player", unit) and not UnitCanAttack("player", unit) then
        return partyTargetColors["friendly"]
    else
        return partyTargetColors["hostile"]
    end
end

-- Forget what colour the widgets are wearing. Anything that replaces or repaints them from
-- outside UnitButton_UpdateHealthColor must call this, or the stamp below will skip the
-- repaint that puts the colour back.
function InvalidateHealthColor(b)
    b.__hcBarR, b.__hcBarG, b.__hcBarB, b.__hcBarA = nil, nil, nil, nil
    b.__hcLossR, b.__hcLossG, b.__hcLossB, b.__hcLossA = nil, nil, nil, nil
    b.__hcIhR, b.__hcIhG, b.__hcIhB, b.__hcIhA = nil, nil, nil, nil
    -- 曲線的簽章也要清：B.SetTexture 換掉了貼圖物件、B.UpdateColor 是使用者剛改完設定,
    -- 兩種情形下舊曲線都不再代表畫面上的東西
    b.__hcCurveSig, b.__hcLossCurveSig = nil, nil
end

-- fix from MiliUI: 血量顏色的曲線路徑
--
-- 12.x 受限單位（副本／M+／團隊／PvP）的血量百分比是秘密值, states.healthPercent 在那裡被
-- 釘成 0（見 UnitButton_UpdateHealthStates）, 所以「閾值落在哪一段」「是不是滿血」這種判斷
-- 不能在 Lua 裡做 —— 做了就是永遠第一色。改成把設定翻成一條 ColorCurve 交給引擎,
-- EvaluateCurrentHealthPercent 在 C 端求值, 回來的 ColorMixin 分量可能是秘密值,
-- 只能往貼圖的 SetVertexColor 餵, 不能讀、不能比較、不能印。
--
-- 曲線只在簽章（模式＋六欄設定＋職業色＋滿血色）變動時重建；求值則每次呼叫都做,
-- 因為血量變了我們看不出來。
local function HealthCurveSig(mode, c, r, g, b, fullColor)
    local hasFull = fullColor and 1 or 0
    local fr, fg, fb = 0, 0, 0
    if fullColor then fr, fg, fb = fullColor[1] or 0, fullColor[2] or 0, fullColor[3] or 0 end
    if not c then
        return string.format("%s|%s|%s|%s|%s|%s|%s|%s", mode, r, g, b, hasFull, fr, fg, fb)
    end
    return string.format("%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s",
        mode, r, g, b, hasFull, fr, fg, fb,
        c[1][1] or 0, c[1][2] or 0, c[1][3] or 0,
        c[2][1] or 0, c[2][2] or 0, c[2][3] or 0,
        c[3][1] or 0, c[3][2] or 0, c[3][3] or 0,
        c[4] or 0, c[5] or 1, tostring(c[6]))
end

-- 明文路徑用 SetStatusBarColor, 曲線路徑用貼圖的 SetVertexColor（那支吃得下秘密分量）。
-- 兩者是同一份顏色, 所以切換路徑時把另一層重設成白色, 免得留下上一條路徑的殘值。
-- viaTexture 為 true 時貼圖上不了色（還沒有貼圖物件）就回 false, 由呼叫端退回明文。
-- MiliUI (2026-11-13): ombre = this is a single colour the "MiliUI Ombre" texture may take over with its
-- layered gradient (F.PaintOmbreFill in Utils.lua; it declines on other textures and vertical bars, and
-- always gets called so it can put away a stack it left earlier).
local function SetBarColor(bar, r, g, b, a, viaTexture, ombre)
    if F.PaintOmbreFill(bar, ombre, r, g, b, a) then return true end
    local tex = bar:GetStatusBarTexture()
    if viaTexture then
        if not tex then return false end
        bar:SetStatusBarColor(1, 1, 1, 1)
        tex:SetVertexColor(r, g, b, a)
    else
        if tex then tex:SetVertexColor(1, 1, 1, 1) end
        bar:SetStatusBarColor(r, g, b, a)
    end
    return true
end

-- 回傳 barDone, lossDone：哪一條真的靠曲線上完色了。沒上到的由呼叫端的明文值補。
local function UnitButton_ApplyHealthColorCurves(self, baseR, baseG, baseB, barA, lossA, ihCustom)
    if not (Cell.loaded and Cell.isMidnight) then return end
    if baseR == nil then return end --! 離線／被控：顏色跟血量無關, 不需要曲線
    local calc = self.widgets.healthCalculator
    if not (calc and C_CurveUtil and CreateColor and F.BuildHealthColorCurve) then return end
    --! 職業色本身是秘密值的話（受限單位的 C_ClassColor 那條路）就組不出曲線, 退回明文
    if not (F.IsValueNonSecret(baseR) and F.IsValueNonSecret(baseG) and F.IsValueNonSecret(baseB)) then return end

    local appearance = CellDB["appearance"]
    local barMode = appearance["barColor"][1]
    local lossMode = appearance["lossColor"][1]
    local fullColor = Cell.vars.useFullColor and appearance["fullColor"][2] or nil

    local barDone, lossDone
    -- MiliUI (2026-11-13): Cell's own by-health gradient modes keep their colouring, the ombre stays out
    local ombre = not strfind(barMode, "^threshold")

    -- bar：閾值模式要曲線；滿血換色也要, percent == 1 這個比較一樣做不了
    if fullColor or strfind(barMode, "^threshold") then
        local curve = self.widgets.healthColorCurve
        if curve then
            local c, cr, cg, cb
            if strfind(barMode, "^threshold") then
                c = appearance["colorThresholds"]
                cr, cg, cb = baseR, baseG, baseB
            elseif barMode == "class_color" then
                cr, cg, cb = baseR, baseG, baseB
            elseif barMode == "class_color_dark" then
                cr, cg, cb = baseR * 0.2, baseG * 0.2, baseB * 0.2
            else
                local cc = appearance["barColor"][2]
                cr, cg, cb = cc[1], cc[2], cc[3]
            end

            local sig = HealthCurveSig(barMode, c, cr, cg, cb, fullColor)
            if self.__hcCurveSig ~= sig then
                self.__hcCurveSig = F.BuildHealthColorCurve(curve, barMode, c, cr, cg, cb, false, fullColor) and sig or nil
            end

            if self.__hcCurveSig then
                local ok, col = pcall(calc.EvaluateCurrentHealthPercent, calc, curve)
                if ok and col and SetBarColor(self.widgets.healthBar, col.r, col.g, col.b, barA, true, ombre) then
                    barDone = true
                    --! 沒有自訂色的預估治療量沿用血條顏色的 40%
                    if not ihCustom then
                        SetBarColor(self.widgets.incomingHeal, col.r, col.g, col.b, 0.4, true)
                    end
                end
            end
        end
    end

    -- loss：死亡色優先（UnitIsDeadOrGhost 是明文）, 那條照舊走明文
    if strfind(lossMode, "^threshold")
        and not ((self.states.isDeadOrGhost or self.states.isDead) and Cell.vars.useDeathColor) then
        local curve = self.widgets.healthLossColorCurve
        if curve then
            local c = appearance["colorThresholdsLoss"]
            local sig = HealthCurveSig(lossMode, c, baseR, baseG, baseB, nil)
            if self.__hcLossCurveSig ~= sig then
                self.__hcLossCurveSig = F.BuildHealthColorCurve(curve, lossMode, c, baseR, baseG, baseB, true, nil) and sig or nil
            end

            if self.__hcLossCurveSig then
                local ok, col = pcall(calc.EvaluateCurrentHealthPercent, calc, curve)
                if ok and col then
                    self.widgets.healthBarLoss:SetVertexColor(col.r, col.g, col.b, lossA)
                    lossDone = true
                end
            end
        end
    end

    if barDone or lossDone then
        --! 明文那條的印記作廢：曲線路徑每次呼叫都重新求值上色, 而且秘密分量本來就不能拿去比。
        --! 清掉之後, 哪天切回明文（改設定、離線、死亡色）才會確實重畫一次。
        self.__hcBarR, self.__hcBarG, self.__hcBarB, self.__hcBarA = nil, nil, nil, nil
        self.__hcLossR, self.__hcLossG, self.__hcLossB, self.__hcLossA = nil, nil, nil, nil
        self.__hcIhR, self.__hcIhG, self.__hcIhB, self.__hcIhA = nil, nil, nil, nil
    end

    return barDone, lossDone
end

UnitButton_UpdateHealthColor = function(self)
    local unit = self.states.unit
    if not unit then return end

    -- NOTE: 下面算的是「明文」顏色, 給 pre-Midnight, 以及 Midnight 上不隨血量變的那些情形
    -- （class_color / custom / 離線 / 被控 / 死亡色）用 —— 那些的輸入全是明文資料
    -- （職業、設定、UnitIsPlayer…）, 兩邊都算得對。
    -- 會隨血量變的（閾值三色、滿血換色）在 Midnight 的受限單位上明文必然算錯, 走
    -- UnitButton_ApplyHealthColorCurves 讓引擎判斷, 見下面。

    self.states.class = F.Desecret(UnitClassBase(unit)) --! update class

    local barR, barG, barB
    local lossR, lossG, lossB
    local barA, lossA = 1, 1
    --! 這顆按鈕的「職業色」明文來源, 曲線要拿它當 threshold2/3 的其中一段。
    --! nil ＝這條分支的顏色跟血量無關（離線／被控）, 不走曲線。
    local baseR, baseG, baseB

    if Cell.loaded then
        barA =  CellDB["appearance"]["barAlpha"]
        lossA =  CellDB["appearance"]["lossAlpha"]
    end

    if UnitIsPlayer(unit) or UnitInPartyIsAI(unit) then -- player
        if not UnitIsConnected(unit) then
            barR, barG, barB = 0.4, 0.4, 0.4
            lossR, lossG, lossB = 0.4, 0.4, 0.4
        elseif F.ToBool(UnitIsCharmed(unit)) then
            barR, barG, barB, barA = 0.5, 0, 1, 1
            lossR, lossG, lossB, lossA = barR*0.2, barG*0.2, barB*0.2, 1
        elseif self.states.inVehicle then
            baseR, baseG, baseB = 0, 1, 0.2
            barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
        else
            baseR, baseG, baseB = F.GetClassColor(self.states.class)
            barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
        end
    elseif self.isPetChip then -- fix from MiliUI: a compact pet wears its owner's class, darker
        baseR, baseG, baseB = F.GetPetChipColor(unit)
        barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
    elseif F.IsPet(self.states.guid, self.states.unit) then -- pet
        baseR, baseG, baseB = 0.5, 0.5, 1
        barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
    elseif self.isPartyTarget then -- fix from MiliUI: npc on a party-target button
        --! `or` the stock green, not an assert: a palette key can be missing for one frame
        --! after a profile swap, and a wrong shade beats a Lua error on a health update
        local c = ReactionColor(unit) or PARTY_TARGET.NPC_GREEN
        baseR, baseG, baseB = c[1], c[2], c[3]
        barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
    else -- npc
        baseR, baseG, baseB = 0, 1, 0.2
        barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(self.states.healthPercent, self.states.isDeadOrGhost or self.states.isDead, baseR, baseG, baseB)
    end

    -- Incoming-heal tint: the configured colour, or the bar's own at 40%.
    local ihR, ihG, ihB, ihA
    local ihCustom = (Cell.loaded and CellDB["appearance"]["healPrediction"][2]) and true or false
    if ihCustom then
        local hp = CellDB["appearance"]["healPrediction"][3]
        ihR, ihG, ihB, ihA = hp[1], hp[2], hp[3], hp[4]
    else
        ihR, ihG, ihB, ihA = barR, barG, barB, 0.4
    end

    --! 會隨血量變的那些模式在這裡交給引擎。回傳說明哪一條已經上完色, 剩下的走下面的明文。
    local barDone, lossDone = UnitButton_ApplyHealthColorCurves(self, baseR, baseG, baseB, barA, lossA, ihCustom)

    -- ⚠ APPLIED-COLOUR STAMP. With "colour by health" or "full-health colour" on, this whole
    -- function runs on EVERY UNIT_HEALTH -- and the colour it computes is usually the one
    -- already on the bar. On Midnight it is worse: health percent is secret inside instances,
    -- states.healthPercent is pinned to 0, so the colour provably cannot change and every
    -- tick re-applied identical values to three widgets.
    --
    -- Stamping the OUTPUT (not the inputs) keeps this exact: the incoming-heal colour is
    -- folded in above, so a settings change moves one of the twelve numbers and the skip
    -- lifts by itself. The two paths that replace the widgets underneath us -- B.SetTexture
    -- and B.UpdateColor -- clear the stamp explicitly.
    --
    -- ⚠ 曲線路徑不能用這個印記：顏色分量可能是秘密值, 那 12 個 == 比較會當場炸。曲線那條
    -- 的印記是簽章（存在 __hcCurveSig / __hcLossCurveSig）, 只擋「重建曲線」, 求值＋上色
    -- 每次呼叫都做 —— 引擎端一次 C 呼叫, 比原本的 Lua 上色還便宜。印記已經在
    -- UnitButton_ApplyHealthColorCurves 裡清掉了, 這裡只管明文的部分。
    if not (barDone or lossDone) then
        if self.__hcBarR == barR and self.__hcBarG == barG and self.__hcBarB == barB and self.__hcBarA == barA
            and self.__hcLossR == lossR and self.__hcLossG == lossG and self.__hcLossB == lossB and self.__hcLossA == lossA
            and self.__hcIhR == ihR and self.__hcIhG == ihG and self.__hcIhB == ihB and self.__hcIhA == ihA then
            return
        end
        self.__hcBarR, self.__hcBarG, self.__hcBarB, self.__hcBarA = barR, barG, barB, barA
        self.__hcLossR, self.__hcLossG, self.__hcLossB, self.__hcLossA = lossR, lossG, lossB, lossA
        self.__hcIhR, self.__hcIhG, self.__hcIhB, self.__hcIhA = ihR, ihG, ihB, ihA
    end

    if not barDone then
        -- MiliUI (2026-11-13): single colour (class / custom / offline / charmed ...) -> ombre may take it;
        -- Cell's by-health gradient modes ("threshold*") are left alone
        SetBarColor(self.widgets.healthBar, barR, barG, barB, barA, false,
            Cell.loaded and not strfind(CellDB["appearance"]["barColor"][1], "^threshold"))
    end

    if not lossDone then
        self.widgets.healthBarLoss:SetVertexColor(lossR, lossG, lossB, lossA)
    end

    --! bar 走曲線而且沒有自訂色時, incomingHeal 已經在曲線那邊跟著上完了
    if not barDone or ihCustom then
        if Cell.isMidnight then
            -- StatusBar on Midnight: use SetStatusBarColor
            SetBarColor(self.widgets.incomingHeal, ihR, ihG, ihB, ihA, false)
        else
            -- Texture on pre-Midnight: use SetVertexColor
            self.widgets.incomingHeal:SetVertexColor(ihR, ihG, ihB, ihA)
        end
    end
end
end -- local-budget block (health colour)

-------------------------------------------------
-- translit names
-------------------------------------------------
Cell.RegisterCallback("TranslitNames", "UnitButton_TranslitNames", function()
    F.IterateAllUnitButtons(function(b)
        UnitButton_UpdateName(b)
    end, true)
end)

-------------------------------------------------
-- update all
-------------------------------------------------
UnitButton_UpdateAll = function(self)
    if not self:IsVisible() then return end

    -- print(GetTime(), "UpdateAll", self:GetName())

    UnitButton_UpdateVehicleStatus(self)
    UnitButton_UpdateName(self)
    UnitButton_UpdateNameTextColor(self)
    UnitButton_UpdateHealthTextColor(self)
    UnitButton_UpdateHealthMax(self)
    B.MHL.Update(self)  -- fix from MiliUI: a new unit may already carry one
    UnitButton_UpdateHealth(self, nil, true)
    UnitButton_UpdateHealPrediction(self, true)
    UnitButton_UpdateStatusText(self)
    UnitButton_UpdateHealthColor(self)
    UnitButton_UpdateTarget(self)
    UnitButton_UpdatePlayerRaidIcon(self)
    UnitButton_UpdateTargetRaidIcon(self)
    UnitButton_UpdateShieldAbsorbs(self, true)
    UnitButton_UpdateHealAbsorbs(self, true)
    UnitButton_UpdateInRange(self)
    UnitButton_UpdateRole(self)
    UnitButton_UpdateLeader(self)
    UnitButton_UpdateReadyCheck(self)
    UnitButton_UpdateThreat(self)
    UnitButton_UpdateThreatBar(self)
    -- UnitButton_UpdateStatusIcon(self)
    I.UpdateStatusIcon_Resurrection(self)

    UnitButton_UpdatePowerStates(self)
    if Cell.loaded then
        if self._powerUpdateRequired then
            self._powerUpdateRequired = nil

            self._shouldShowPowerText = ShouldShowPowerText(self)
            self._shouldShowPowerBar = ShouldShowPowerBar(self)
            CheckPowerEventRegistration(self)

            if self._shouldShowPowerText then
                UnitButton_UpdatePowerTextColor(self)
                UnitButton_UpdatePowerText(self)
            else
                self.indicators.powerText:Hide()
            end

            if self._shouldShowPowerBar then
                ShowPowerBar(self)
            else
                HidePowerBar(self)
            end

        end
    end

    UnitButton_UpdateAuras(self)
end

-------------------------------------------------
-- unit button events
-------------------------------------------------
local function UnitButton_RegisterEvents(self)
    self._eventsRegistered = true
    -- self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("GROUP_ROSTER_UPDATE")

    -- The UNIT_* events this button actually cares about are registered per-token at the
    -- bottom of this function (RegisterUnitScopedEvents) so the engine filters them in C.
    -- What stays broadcast here is what CANNOT be scoped -- read the note above
    -- UNIT_SCOPED_EVENTS before moving anything between the two lists.

    -- also handled in the non-matching branch, for the threat BAR: it reads the payload of
    -- units this button is not bound to, so it must keep hearing everyone
    self:RegisterEvent("UNIT_THREAT_LIST_UPDATE")

    -- carry a unit argument but are not unit events; RegisterUnitEvent would not filter them
    self:RegisterEvent("INCOMING_SUMMON_CHANGED")
    self:RegisterEvent("PLAYER_FLAGS_CHANGED") -- afk

    self:RegisterEvent("ZONE_CHANGED_NEW_AREA") --? update status text

    -- self:RegisterEvent("PARTY_LEADER_CHANGED") -- GROUP_ROSTER_UPDATE
    -- self:RegisterEvent("PLAYER_ROLES_ASSIGNED") -- GROUP_ROSTER_UPDATE
    -- the role icon falls back to the spec's role when nothing is assigned (delves, solo,
    -- world groups -- see UnitButton_UpdateRole), and a solo respec fires nothing else that
    -- would re-read it
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("PLAYER_REGEN_DISABLED")

    self:RegisterEvent("PLAYER_TARGET_CHANGED")

    if Cell.loaded then
        if IsEnabled(self, "playerRaidIcon") then
            self:RegisterEvent("RAID_TARGET_UPDATE")
        end
        -- UNIT_TARGET is scoped; RegisterUnitScopedEvents below reads the same flag
        if IsEnabled(self, "readyCheckIcon") then
            self:RegisterEvent("READY_CHECK")
            self:RegisterEvent("READY_CHECK_FINISHED")
            self:RegisterEvent("READY_CHECK_CONFIRM")
        end
    else
        self:RegisterEvent("RAID_TARGET_UPDATE")
        self:RegisterEvent("READY_CHECK")
        self:RegisterEvent("READY_CHECK_FINISHED")
        self:RegisterEvent("READY_CHECK_CONFIRM")
    end

    -- self:RegisterEvent("UNIT_PHASE") -- warmode, traditional sources of phasing such as progress through quest chains
    -- self:RegisterEvent("PARTY_MEMBER_DISABLE")
    -- self:RegisterEvent("PARTY_MEMBER_ENABLE")
    -- self:RegisterEvent("INCOMING_RESURRECT_CHANGED")

    -- self:RegisterEvent("VOICE_CHAT_CHANNEL_ACTIVATED")
    -- self:RegisterEvent("VOICE_CHAT_CHANNEL_DEACTIVATED")

    -- Everything unit-scoped, pointed at this button's current tokens.
    RegisterUnitScopedEvents(self)

    --! OnShowæ—¶ç«‹å³æ‰§è¡Œï¼Œä½†UpdateIndicatorså¯èƒ½å¹¶æœªæ‰§è¡Œå®Œæ¯•ï¼Œå¯¼è‡´åœ¨ResetCustomIndicatorsè¿‡ç¨‹ä¸­æŒ‡ç¤ºå™¨å‘ç”Ÿå˜åŒ–ï¼Œè¿›è€ŒæŠ¥é”™
    local success, result = pcall(UnitButton_UpdateAll, self)
    if not success then
        F.Log("error", "UnitButton_UpdateAll |cffff0000FAILED:|r", self:GetName(), result)
    end
end

local function UnitButton_UnregisterEvents(self)
    self:UnregisterAllEvents()
    -- ⚠ Cleared so a unit assignment on a HIDDEN button cannot re-register anything
    -- (RegisterUnitScopedEvents is gated on this).
    self._eventsRegistered = nil
end

-------------------------------------------------
-- overlay repaint coalescer
--
-- Heal prediction, shields and heal absorbs are three repaints of the SAME overlay stack on
-- the health bar, and each of the five health/absorb events wants some combination of them.
-- At raid scale the server lands several of those on one button in a single frame -- a heal
-- landing while a shield ticks while the target takes damage -- and only the LAST repaint is
-- ever seen. The rest are drawn and thrown away before the frame reaches the screen.
--
-- So mark here, paint once. This is Blizzard's own model for the stock raid frames: absorb
-- and heal-prediction repaints are "frequent and expensive, update once per frame at most".
--
-- ⚠ Only the EVENT paths are coalesced. UnitButton_UpdateAll, the appearance/option paths and
-- anything the user just clicked keep calling the three directly -- those must land before
-- whatever reads the widgets next, and none of them are hot.
--
-- ⚠ The budget is the backstop for a genuine storm (a raid-wide shield landing on everyone in
-- one frame). Leftovers keep the frame shown and are painted next frame; because entries are
-- removed as they are painted, the next pass naturally starts with whoever was skipped.
--
-- ⚠ The flush paints all three rather than tracking which event marked the button. That is a
-- deliberate trade, not an oversight: UNIT_HEALTH is by far the most common of the five and
-- already wanted all three, and with the calculator refresh stamped per frame the extra two
-- are a handful of getters and a SetValue. Tracking dirty KINDS would save that in the
-- single-absorb-event-alone case and cost a mask on every mark.
-------------------------------------------------
local MarkOverlayDirty
do -- local-budget block: flush state is private; UnitButton_OnEvent uses MarkOverlayDirty
local overlayDirty = {}
local overlayFlush = CreateFrame("Frame")
local OVERLAY_FLUSH_BUDGET = 20
overlayFlush:Hide()
overlayFlush:SetScript("OnUpdate", function(self)
    local left = OVERLAY_FLUSH_BUDGET
    for b in pairs(overlayDirty) do
        overlayDirty[b] = nil
        -- a button can be hidden, or re-pointed at someone else, between mark and paint
        if b:IsVisible() and b.states and b.states.displayedUnit then
            -- ⚠ skipStateUpdates = true below, so the pre-Midnight branches inside the three
            -- would skip their own UnitButton_UpdateHealthStates -- which is where classic
            -- reads states.totalAbsorbs / healAbsorbs from. Run it ONCE here instead of up to
            -- three times inside them. On Midnight all three return before that block (the
            -- calculator path), so this is skipped entirely.
            if not Cell.isMidnight then
                UnitButton_UpdateHealthStates(b)
            end
            UnitButton_UpdateHealPrediction(b, true)
            UnitButton_UpdateShieldAbsorbs(b, true)
            UnitButton_UpdateHealAbsorbs(b, true)
            -- fix from MiliUI: the health text prints shields / heal absorbs too, and on
            -- Midnight it was only rewritten from UNIT_HEALTH. An absorb that came or went
            -- with no health change (a shield expiring on a full-health unit, someone else's
            -- shield landing) left the old number on the frame. Pre-Midnight is covered by
            -- UnitButton_UpdateHealthStates above. Skipped when the text shows neither.
            local calc = Cell.isMidnight and b.widgets.healthCalculator
            local healthText = calc and IsEnabled(b, "healthText") and b.indicators.healthText
            if healthText and ((healthText._shields_format or "none") ~= "none"
                or (healthText._healAbsorbs_format or "none") ~= "none") then
                UnitButton_UpdateCalculator(b)
                healthText:SetValue(calc:GetCurrentHealth(), calc:GetMaximumHealth(),
                    calc:GetTotalDamageAbsorbs(), calc:GetTotalHealAbsorbs(), calc)
            end
        end
        left = left - 1
        if left <= 0 then break end
    end
    if next(overlayDirty) == nil then self:Hide() end
end)

function MarkOverlayDirty(b)
    overlayDirty[b] = true
    overlayFlush:Show()
end
end -- local-budget block (overlay flush)

-- fix from MiliUI: max health reduction gets its OWN dirty set rather than riding the overlay
-- flush -- that one runs on every UNIT_HEALTH, and this needs one read per actual change.
-- Deferred to the next frame: the event is documented SynchronousEvent, so it may be dispatched
-- from inside a secure key-press flow (Tab's TargetUnit, UseAction), and painting there would
-- run Cell's Lua in Blizzard's stack. Marking is a table write; the flush also collapses the
-- several dispatches one change can produce into one read.
B.MHL.dirty = {}
B.MHL.flush = CreateFrame("Frame")
B.MHL.flush:Hide()
B.MHL.flush:SetScript("OnUpdate", function(self)
    self:Hide()
    for b in pairs(B.MHL.dirty) do
        B.MHL.dirty[b] = nil
        if b:IsVisible() and b.states and b.states.displayedUnit then
            B.MHL.Update(b)
        end
    end
end)

function B.MHL.MarkDirty(b)
    B.MHL.dirty[b] = true
    B.MHL.flush:Show()
end

local function UnitButton_OnEvent(self, event, unit, arg)
    -- Handled ahead of the unit filter on purpose: the event's unit is "player", which does
    -- not match a button whose token is "raid5", and every button re-reads only its own role.
    if event == "PLAYER_SPECIALIZATION_CHANGED" then
        UnitButton_UpdateRole(self)
        return
    end

    -- Ready check, ahead of the filter as well -- and here it is not a preference. 12.1 hands
    -- READY_CHECK / READY_CHECK_CONFIRM a SECRET unit token whenever the initiator (or the
    -- player confirming) is someone we may not identify, and the filter below COMPARES that
    -- token against ours. Comparing a secret from tainted code is a hard error:
    --   attempt to compare local 'unit' (a secret string value, while execution tainted by 'Cell')
    --
    -- Nothing here ever wanted arg1. All three handlers re-read GetReadyCheckStatus for their
    -- OWN unit, so the token that arrives with the event carries no information -- routing by
    -- it only ever skipped the buttons that would have painted an unchanged status. Dropping
    -- the routing costs one status read per button per confirm and removes the comparison.
    -- It also fixes a long-standing miss: READY_CHECK sat in the non-matching branch, so the
    -- initiator's own button never heard the start of a ready check.
    if event == "READY_CHECK" or event == "READY_CHECK_CONFIRM" then
        UnitButton_UpdateReadyCheck(self)
        return
    elseif event == "READY_CHECK_FINISHED" then
        UnitButton_FinishReadyCheck(self)
        return
    end

    -- fix from MiliUI: max health reduction, ahead of the filter for the ready-check reason.
    -- 12.1's docs mark the event SecretPayloads (unitTarget + the share), so arg1 is never
    -- compared and the share is never read -- the flush re-asks the API for the button's own
    -- unit. RegisterUnitEvent already filtered it to this button's tokens in C.
    if event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
        B.MHL.MarkDirty(self)
        return
    end

    if unit and (self.states.displayedUnit == unit or self.states.unit == unit) then
        if  event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" or event == "UNIT_CONNECTION" then
            self._updateRequired = 1
            self._powerUpdateRequired = 1

        elseif event == "UNIT_PET" then
            -- The retry that makes the vehicle actually land. UNIT_ENTERED_VEHICLE fires at the
            -- start of the transition, when "vehicle" / "<unit>pet" resolves as a token but has
            -- no data behind it; UNIT_PET is what fires once the vehicle materialises in the pet
            -- slot. Without it nothing ever re-reads, and the row kept the name and health it
            -- saw mid-transition -- the "未知目標 + wrong health while in a vehicle" report.
            -- (MiliUI_UnitFrames watches exactly these three events for the same reason.)
            --
            -- Gated on the vehicle state so an ordinary pet summon does not drag every owner's
            -- button through a full UpdateAll: UnitHasVehicleUI is already true by this point
            -- when we are entering, and inVehicle covers the leaving side.
            if self.states.inVehicle or (self.states.unit and UnitHasVehicleUI(self.states.unit)) then
                self._updateRequired = 1
                self._powerUpdateRequired = 1
            end

        elseif event == "UNIT_NAME_UPDATE" then
            UnitButton_UpdateName(self)
            -- The vehicle line is UnitName(displayedUnit), and this event is registered
            -- precisely for names that arrive as UNKNOWNOBJECT and resolve later. Nothing else
            -- re-reads it, so without this the vehicle label keeps whatever it first saw.
            if self.states.inVehicle then
                self.indicators.nameText:UpdateVehicleName()
            end
            UnitButton_UpdateNameTextColor(self)
            UnitButton_UpdateHealthColor(self)
            UnitButton_UpdateHealthTextColor(self)
            UnitButton_UpdatePowerTextColor(self)

        elseif event == "UNIT_MAXHEALTH" then
            UnitButton_UpdateHealthMax(self)
            UnitButton_UpdateHealth(self, nil, true)
            MarkOverlayDirty(self)

        elseif event == "UNIT_HEALTH" then
            -- the bar value itself stays synchronous: it is one SetValue, and states.* below
            -- it are read by other handlers in the same frame
            UnitButton_UpdateHealth(self)
            MarkOverlayDirty(self)
            -- UnitButton_UpdateStatusText(self)

        elseif event == "UNIT_HEAL_PREDICTION"
            or event == "UNIT_ABSORB_AMOUNT_CHANGED"
            or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
            MarkOverlayDirty(self)

        elseif event == "UNIT_MAXPOWER" then
            UnitButton_UpdatePowerStates(self)
            UnitButton_UpdatePowerMax(self)
            UnitButton_UpdatePower(self)
            UnitButton_UpdatePowerText(self)

        elseif event == "UNIT_POWER_FREQUENT" then
            UnitButton_UpdatePowerStates(self)
            UnitButton_UpdatePower(self)
            UnitButton_UpdatePowerText(self)

        elseif event == "UNIT_DISPLAYPOWER" then
            UnitButton_UpdatePowerStates(self)
            UnitButton_UpdatePowerMax(self)
            UnitButton_UpdatePower(self)
            UnitButton_UpdatePowerType(self)
            UnitButton_UpdatePowerTextColor(self)
            UnitButton_UpdatePowerText(self)

        elseif event == "UNIT_AURA" then
            UnitButton_UpdateAuras(self, arg)
            -- fix from MiliUI: a shield running out on its TIMER, on a unit nobody hits or
            -- heals, fires no absorb/health event at all -- UNIT_AURA (the aura leaving) is the
            -- only signal, and the payload cannot be read for "was it a removal" while secret.
            -- Marking is a table write; the flush paints each button at most once a frame.
            MarkOverlayDirty(self)

        elseif event == "UNIT_IN_RANGE_UPDATE" then
            UnitButton_UpdateInRange(self, arg)

        elseif event == "UNIT_TARGET" then
            UnitButton_UpdateTargetRaidIcon(self)

        elseif event == "PLAYER_FLAGS_CHANGED" or event == "UNIT_FLAGS" or event == "INCOMING_SUMMON_CHANGED" then
            -- if CELL_SUMMON_ICONS_ENABLED then UnitButton_UpdateStatusIcon(self) end
            UnitButton_UpdateStatusText(self)

        elseif event == "UNIT_FACTION" then -- mind control
            UnitButton_UpdateNameTextColor(self)
            UnitButton_UpdateHealthColor(self)

        elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
            UnitButton_UpdateThreat(self)

        -- elseif event == "INCOMING_RESURRECT_CHANGED" or event == "UNIT_PHASE" or event == "PARTY_MEMBER_DISABLE" or event == "PARTY_MEMBER_ENABLE" then
            -- UnitButton_UpdateStatusIcon(self)

        elseif event == "UNIT_PORTRAIT_UPDATE" then -- pet summoned far away
            if self.states.healthMax == 0 then
                self._updateRequired = 1
                self._powerUpdateRequired = 1
            end
        end

    else
        if event == "GROUP_ROSTER_UPDATE" then
            -- FIXME:
            -- if IsDelveInProgress() then
            --     self.__tickCount = 2
            --     self.__updateElapsed = 0.25
            -- else
                self._updateRequired = 1
                self._powerUpdateRequired = 1
            -- end

        elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
            UnitButton_UpdateLeader(self, event)
            --! combat started: whatever they were drinking, they are not any more -- and this
            --! is the one moment we are certain to hear about, UNIT_AURA is not
            if event == "PLAYER_REGEN_DISABLED" then ClearStaleDrinking(self) end

        elseif event == "PLAYER_TARGET_CHANGED" then
            UnitButton_UpdateTarget(self)
            UnitButton_UpdateThreatBar(self)
            if self:GetAttribute("updateOnTargetChanged") then
                UnitButton_UpdateAll(self)
            end

        elseif event == "UNIT_THREAT_LIST_UPDATE" then
            UnitButton_UpdateThreatBar(self)

        elseif event == "RAID_TARGET_UPDATE" then
            UnitButton_UpdatePlayerRaidIcon(self)
            UnitButton_UpdateTargetRaidIcon(self)

        elseif event == "ZONE_CHANGED_NEW_AREA" then
            -- F.Debug("|cffbbbbbb=== ZONE_CHANGED_NEW_AREA ===")
            -- self._updateRequired = 1
            UnitButton_UpdateStatusText(self)

        -- elseif event == "VOICE_CHAT_CHANNEL_ACTIVATED" or event == "VOICE_CHAT_CHANNEL_DEACTIVATED" then
        -- 	VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED
        end
    end
end

do -- local-budget block: enter/leave instance refresh
local timer
local function EnterLeaveInstance()
    if timer then timer:Cancel() timer=nil end
    timer = C_Timer.NewTimer(1, function()
        F.Log("group", "|cffff1111*** EnterLeaveInstance:|r UnitButton_UpdateAll")
        F.IterateAllUnitButtons(UnitButton_UpdateAll, true)
        timer = nil
    end)
end
Cell.RegisterCallback("EnterInstance", "UnitButton_EnterInstance", EnterLeaveInstance)
Cell.RegisterCallback("LeaveInstance", "UnitButton_LeaveInstance", EnterLeaveInstance)
end -- local-budget block (enter/leave instance)

local function UnitButton_OnAttributeChanged(self, name, value)
    if name == "unit" then
        if not value or value ~= self.states.unit then
            -- NOTE: when unitId for this button changes
            F.ReleaseUnitIdentity(self) -- self.__unitGuid / __unitName are deleted when hide
            wipe(self.states)
            -- Reset calculator predicted values to prevent stale data from previous unit
            if self.widgets and self.widgets.healthCalculator then
                self.widgets.healthCalculator:ResetPredictedValues()
            end
        end

        -- private auras
        if self.states.unit ~= value then
            -- print("unitChanged:", self:GetName(), value)
            self.indicators.privateAuras:UpdatePrivateAuraAnchor(value)
        end

        if type(value) == "string" then
            self.states.unit = value
            self.states.displayedUnit = value
            if string.find(value, "^raid%d+$") then Cell.unitButtons.raid.units[value] = self end

            -- The token just changed, so every scoped registration is pointed at the
            -- PREVIOUS occupant. No-op while the button is hidden -- OnShow registers from
            -- scratch -- see the gate in RegisterUnitScopedEvents.
            RegisterUnitScopedEvents(self)

            -- for omnicd
            if string.match(value, "raid%d") then
                local i = string.match(value, "%d")
                _G["CellRaidFrameMember"..i] = self
                self.unit = value
            end

            -- ResetAuraTables(self)
        end
    end
end

-------------------------------------------------
-- unit button show/hide/enter/leave
-------------------------------------------------
Cell.vars.guids = {} -- guid to unitid
Cell.vars.names = {} -- name to unitid

-- Shared tick driver membership; defined with the driver, below UnitButton_OnTick.
local StartTicking, StopTicking

local function UnitButton_OnShow(self)
    -- print(GetTime(), "OnShow", self:GetName())
    self._updateRequired = nil -- prevent UnitButton_UpdateAll twice. when convert party <-> raid, GROUP_ROSTER_UPDATE fired.
    self._powerUpdateRequired = 1
    UnitButton_RegisterEvents(self)
    StartTicking(self)

    --[[
    if self.states.unit then
        -- NOTE: update Cell.vars.guids
        local guid = UnitGUID(self.states.unit)
        if guid then
            Cell.vars.guids[guid] = self.states.unit
        end
        --! NOTE: can't get valid name immediately after an unseen player joining into group
        self.__timer = C_Timer.NewTicker(0.5, function()
            local name = GetUnitName(self.states.unit, true)
            if name and name ~= _G.UNKNOWN then
                Cell.vars.names[name] = self.states.unit
                self.__timer:Cancel()
                self.__timer = nil
            end
        end)
        -- print("show", self.states.unit, guid, name)
    end
    ]]
end

local function UnitButton_OnHide(self)
    -- print(GetTime(), "OnHide", self:GetName())
    UnitButton_UnregisterEvents(self)
    StopTicking(self)

    ResetAuraTables(self)

    -- NOTE: update Cell.vars.guids
    -- print("hide", self.states.unit, self.__unitGuid, self.__unitName)
    F.ReleaseUnitIdentity(self)
    self.__displayedGuid = nil
    self._updateRequired = nil
    F.RemoveElementsExceptKeys(self.states, "unit", "displayedUnit")
    -- Reset calculator predicted values so hidden button doesn't hold stale data
    if self.widgets and self.widgets.healthCalculator then
        self.widgets.healthCalculator:ResetPredictedValues()
    end
end

local function UnitButton_OnEnter(self)
    if not IsEncounterInProgress() then UnitButton_UpdateStatusText(self) end

    if highlightEnabled then self.widgets.mouseoverHighlight:Show() end

    local unit = self.states.displayedUnit
    if not unit then return end

    F.ShowTooltips(self, "unit", unit)
end

local function UnitButton_OnLeave(self)
    self.widgets.mouseoverHighlight:Hide()
    GameTooltip:Hide()
end

do -- local-budget block: OnTick and the shared tick driver; OnShow/OnHide use StartTicking/StopTicking
local UNKNOWN = _G.UNKNOWN
local UNKNOWNOBJECT = _G.UNKNOWNOBJECT
-- Catch-up scans after a secret window, per 0.25s pass. A whole raid missed updates at once and
-- all of them come due together -- 40 full scans in one tick is exactly the stall a post-combat
-- queue must not cause. 5 per pass clears 40 buttons in 2 seconds.
local AURA_RESCANS_PER_PASS = 5
local auraRescansLeft = 0
local function UnitButton_OnTick(self)
    -- print(GetTime(), "OnTick", self._updateRequired, self:GetAttribute("refreshOnUpdate"), self:GetName())
    local e = (self.__tickCount or 0) + 1
    if e >= 2 then -- every 0.5 second
        e = 0

        if self.states.unit and self.states.displayedUnit then
            local displayedGuid = UnitGUID(self.states.displayedUnit)
            -- Secret GUID can't be compared against the cached plaintext; skip change detection this tick.
            -- Real unit changes still come through the secure header.
            local displayedGuidReadable = not (Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(displayedGuid))
            if displayedGuidReadable and displayedGuid ~= self.__displayedGuid then
                -- NOTE: displayed unit entity changed
                F.RemoveElementsExceptKeys(self.states, "unit", "displayedUnit")
                self.__displayedGuid = displayedGuid
                if displayedGuid then --? clearing unit may come before hiding
                    self._updateRequired = 1
                    self._powerUpdateRequired = 1
                end
            end

            local guid = UnitGUID(self.states.unit)
            local guidReadable = not (Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(guid))
            if guidReadable and guid and guid ~= self.__unitGuid then
                -- print("guidChanged:", self:GetName(), self.states.unit, guid)
                -- NOTE: unit entity changed
                -- update Cell.vars.guids
                self.__unitGuid = guid
                -- On Midnight 12.0.0+, GUIDs for non-player units in instances are secret
                -- Can't use a secret as a table key â€” only store non-secret GUIDs
                if not self.isSpotlight then
                    if not (Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(guid)) then
                        Cell.vars.guids[guid] = self.states.unit
                    end
                end

                -- NOTE: only save players' names
                if UnitIsPlayer(self.states.unit) then
                    -- update Cell.vars.names
                    local name = GetUnitName(self.states.unit, true)
                    if (name and self.__nameRetries and self.__nameRetries >= 4) or (name and name ~= UNKNOWN and name ~= UNKNOWNOBJECT) then
                        self.__unitName = name
                        if not self.isSpotlight then Cell.vars.names[name] = self.states.unit end
                        self.__nameRetries = nil
                    else
                        -- NOTE: update on next tick
                        -- å›½æœå¯ä»¥èµ·åä¸ºâ€œæœªçŸ¥ç›®æ ‡â€ï¼Œå¹²ï¼å°±åªå¤šé‡è¯•4æ¬¡å¥½äº†
                        self.__nameRetries = (self.__nameRetries or 0) + 1
                        self.__unitGuid = nil
                    end
                end
            end
        end
    end

    self.__tickCount = e

    -- Range SWEEP, every other tick (0.5s). Group members are already event-driven and
    -- correct within a frame of the change (UNIT_IN_RANGE_UPDATE, see UnitButton_UpdateInRange);
    -- this is the safety net for a missed edge and the only path for the tokens the event
    -- does not cover -- spotlight target/focus/bossN, NPC frames, Xtarget.
    if e == 0 then
        UnitButton_UpdateInRange(self)
    end

    if self._updateRequired and self._indicatorsReady then
        self._updateRequired = nil
        UnitButton_UpdateAll(self)
    end

    -- auraRescansLeft stays 0 while auras are secret (see the ticker), so this cannot bail
    -- straight back into the flag. displayedUnit: without one UpdateAuras returns before it
    -- clears the flag, and this button would eat the pass's budget forever.
    if self._auraScanMissed and auraRescansLeft > 0 and self._indicatorsReady and self.states.displayedUnit then
        auraRescansLeft = auraRescansLeft - 1
        UnitButton_UpdateAuras(self)
    end

    --! for Xtarget
    if self:GetAttribute("refreshOnUpdate") then
        UnitButton_UpdateAll(self)
    end
end

-------------------------------------------------
-- shared tick driver
--
-- ONE ticker for every shown unit button, in place of an OnUpdate on each of them.
--
-- The old shape paid a Lua call per button per FRAME just to accumulate `elapsed` -- 40
-- buttons at 144fps is ~5,700 calls a second -- while the body it was gating only ever ran
-- four times a second. A C_Timer ticker sleeps in C between fires, so the same four passes
-- now cost four calls a second regardless of raid size or framerate.
--
-- Membership rides OnShow/OnHide, which already pair with Register/UnregisterEvents, so a
-- hidden button stops ticking exactly as it stopped getting OnUpdate. The ticker cancels
-- itself when the last button leaves: with the frames hidden there is no per-frame code at
-- all, which an always-on ticker would not give us.
--
-- ⚠ Iterating `pairs` while a tick body hides a button is safe (removing the CURRENT key
-- during traversal is defined in Lua), but a body that SHOWS one may or may not visit it
-- this pass. Both are fine here -- the newly shown button just starts next pass.
--
-- ⚠ Each button is ticked under pcall. A per-button OnUpdate isolated failures for free;
-- one shared loop does not, and an error on raid7 would silently cost raid8..40 their tick
-- for the rest of the fight. Same guard, and the same error-log report, as UnitButton_UpdateAll.
-------------------------------------------------
local tickingButtons = {}
local tickDriver

local function TickOne(b)
    UnitButton_OnTick(b)
    UnitButton_UpdateCombatIcon(b)
end

function StartTicking(self)
    tickingButtons[self] = true
    if not tickDriver then
        tickDriver = C_Timer.NewTicker(0.25, function()
            -- Polled, not event-driven: secrecy lifts on combat end, encounter end, key end or
            -- match end, whichever comes last, and nothing announces the final flip.
            local secret = C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
            auraRescansLeft = secret and 0 or AURA_RESCANS_PER_PASS
            for b in pairs(tickingButtons) do
                local ok, err = pcall(TickOne, b)
                -- fix from MiliUI: 每 0.25 秒一輪，壞掉的按鈕會每輪都失敗；記錄只記每顆第一次，
                -- 不然幾秒就把除錯主控台的緩衝洗光
                if not ok and not b._tickFailLogged then
                    b._tickFailLogged = true
                    F.Log("error", "UnitButton tick |cffff0000FAILED:|r", b:GetName(), err)
                end
            end
        end)
    end
end

function StopTicking(self)
    if tickingButtons[self] == nil then return end
    tickingButtons[self] = nil
    if tickDriver and next(tickingButtons) == nil then
        tickDriver:Cancel()
        tickDriver = nil
    end
end
end -- local-budget block (OnTick / tick driver)

-------------------------------------------------
-- button functions
-------------------------------------------------
function B.SetPowerSize(button, size)
    -- print(GetTime(), "SetPowerSize", button:GetName(), button:IsShown(), button:IsVisible())
    button.powerSize = size

    if size == 0 then
        HidePowerBar(button)
        button._shouldShowPowerBar = false
    else
        button._shouldShowPowerBar = ShouldShowPowerBar(button)
        if button._shouldShowPowerBar then
            ShowPowerBar(button)
        else
            HidePowerBar(button)
        end
    end
    CheckPowerEventRegistration(button)
end

function B.UpdateShields(button)
    predictionEnabled = CellDB["appearance"]["healPrediction"][1]
    shieldEnabled = CellDB["appearance"]["shield"][1]
    -- OVERSHIELD (12.1): overshield = the absorb clamped past max health. We can't COMPUTE it
    -- (absorbs/health/max are all secret), but healthCalculator:GetDamageAbsorbs() returns an
    -- `isClamped` secret bool as its 2nd value -- true exactly when there's an overshield. The
    -- glow's visibility is driven off that bool via SetAlphaFromBoolean, never reading it. This
    -- is how DandersFrames shows overshields at full health. Detection restored.
    overshieldEnabled = shieldEnabled and CellDB["appearance"]["overshield"][1]
    overshieldReverseFillEnabled = shieldEnabled and CellDB["appearance"]["overshieldReverseFill"]
    -- Overshield-glow direction is its OWN toggle (default off), independent of the shield bar's
    -- fill direction: the bar can fill from the front while the overshield glow sits on either edge.
    overshieldGlowReverseEnabled = shieldEnabled and CellDB["appearance"]["overshieldGlowReverse"]
    absorbEnabled = CellDB["appearance"]["healAbsorb"][1]
    absorbInvertColor = CellDB["appearance"]["healAbsorbInvertColor"]

    if Cell.isMidnight then
        -- StatusBars on Midnight: use SetStatusBarColor
        button.widgets.shieldBar:SetStatusBarColor(unpack(CellDB["appearance"]["shield"][2]))
        button.widgets.shieldBarR:SetStatusBarColor(unpack(CellDB["appearance"]["shield"][2]))
    else
        -- Textures on pre-Midnight: use SetVertexColor
        button.widgets.shieldBar:SetVertexColor(unpack(CellDB["appearance"]["shield"][2]))
        button.widgets.shieldBarR:SetVertexColor(unpack(CellDB["appearance"]["shield"][2]))
    end
    -- overShieldGlow textures are always textures
    button.widgets.overShieldGlow:SetVertexColor(unpack(CellDB["appearance"]["overshield"][2]))
    button.widgets.overShieldGlowR:SetVertexColor(unpack(CellDB["appearance"]["overshield"][2]))
    if not absorbInvertColor then
        button.widgets.overAbsorbGlow:SetVertexColor(unpack(CellDB["appearance"]["healAbsorb"][2]))
        if Cell.isMidnight then
            button.widgets.absorbsBar:SetStatusBarColor(unpack(CellDB["appearance"]["healAbsorb"][2]))
        else
            button.widgets.absorbsBar:SetVertexColor(unpack(CellDB["appearance"]["healAbsorb"][2]))
        end
    end

    -- the reversed glow's anchor depends on the fill direction that was just read
    if button.orientation then B.AnchorOvershieldGlowR(button) end

    UnitButton_UpdateHealPrediction(button)
    UnitButton_UpdateHealAbsorbs(button)
    UnitButton_UpdateShieldAbsorbs(button)
end

-- fix from MiliUI: the reversed overshield glow sits on the leading edge of the reverse-filled
-- shield. Pre-Midnight shieldBarR is a texture sized to the absorb, so anchoring to it was
-- enough; on Midnight it is a StatusBar covering the whole health bar, and the same anchor
-- pinned the glow to the far edge of the frame no matter how big the shield was. Anchor to
-- the bar's FILL texture instead (its size is engine-driven, nothing here reads it).
-- With forward fill shieldBarR is hidden and carries no value: keep the frame edge.
function B.AnchorOvershieldGlowR(button)
    local shieldBarR = button.widgets.shieldBarR
    local glow = button.widgets.overShieldGlowR
    local anchor = shieldBarR
    if Cell.isMidnight and overshieldReverseFillEnabled and shieldBarR.GetStatusBarTexture then
        anchor = shieldBarR:GetStatusBarTexture() or shieldBarR
    end
    P.ClearPoints(glow)
    if button.orientation == "horizontal" then
        P.Point(glow, "TOP", anchor, "TOPLEFT", 0, 0)
        P.Point(glow, "BOTTOM", anchor, "BOTTOMLEFT", 0, 0)
    else
        P.Point(glow, "LEFT", anchor, "BOTTOMLEFT", 0, 0)
        P.Point(glow, "RIGHT", anchor, "BOTTOMRIGHT", 0, 0)
    end
end

-- fix from MiliUI: max health reduction settings (appearance "maxHealthLoss" = {enabled, rgba})
function B.UpdateMaxHealthLoss(button)
    local t = CellDB["appearance"]["maxHealthLoss"]
    B.MHL.enabled = t[1] and true or false
    B.MHL.color = t[2]
    button._maxHealthLoss = nil  -- the next B.MHL.Set repaints, new colour included
    if button.isPreview then return end  -- previews draw a sample, see Appearance.lua
    B.MHL.Update(button)
end

function B.SetTexture(button, tex)
    -- new texture objects underneath, so whatever colour they were wearing is gone
    InvalidateHealthColor(button)
    button.widgets.healthBar:SetStatusBarTexture(tex)
    button.widgets.healthBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", -7) --! VERY IMPORTANT
    button.widgets.healthBarLoss:SetTexture(tex)
    button.widgets.powerBar:SetStatusBarTexture(tex)
    button.widgets.powerBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", -7) --! VERY IMPORTANT
    button.widgets.powerBarLoss:SetTexture(tex)
    if Cell.isMidnight then
        button.widgets.incomingHeal:SetStatusBarTexture(tex)
    else
        button.widgets.incomingHeal:SetTexture(tex)
    end
    button.widgets.damageFlashTex:SetTexture(tex)
end

function B.UpdateColor(button)
    -- the user just changed a colour setting: this call is the whole point, do not let the
    -- stamp decide it is unnecessary
    InvalidateHealthColor(button)
    UnitButton_UpdateHealthColor(button)
    UnitButton_UpdatePowerType(button)
    UnitButton_UpdatePowerTextColor(button)
    button:SetBackdropColor(0, 0, 0, CellDB["appearance"]["bgAlpha"])
end

do -- local-budget block: the eight SetValue variants are private to B.SetOrientation
local function IncomingHeal_SetValue_Horizontal(self, incomingPercent, healthPercent)
    local barWidth = self:GetParent():GetWidth()
    local incomingHealWidth = incomingPercent * barWidth
    local lostHealthWidth = barWidth * (1 - healthPercent)

    -- print(incomingPercent, barWidth, incomingHealWidth, lostHealthWidth)
    -- FIXME: if incomingPercent is a very tiny number, like 0.005
    -- P.Scale(incomingHealWidth) ==> 0
    --! if width is set to 0, then the ACTUAL width may be 256!!!

    if lostHealthWidth == 0 then
        self:Hide()
    else
        if lostHealthWidth > incomingHealWidth then
            self:SetWidth(incomingHealWidth)
        else
            self:SetWidth(lostHealthWidth)
        end
        self:Show()
    end
end

local function ShieldBar_SetValue_Horizontal(self, shieldPercent, healthPercent)
    local barWidth = self:GetParent():GetWidth()
    if shieldPercent + healthPercent > 1 then -- overshield
        local p = 1 - healthPercent
        if p ~= 0 then
            if shieldEnabled then
                self:SetWidth(p * barWidth)
                self:Show()
            else
                self:Hide()
            end
        else
            self:Hide()
        end

        if overshieldReverseFillEnabled then
            p = shieldPercent + healthPercent - 1
            if p > healthPercent then p = healthPercent end
            self.shieldBarR:SetWidth(p * barWidth)
            self.shieldBarR:Show()
            if overshieldEnabled then
                self.overShieldGlowR:Show()
            else
                self.overShieldGlowR:Hide()
            end
            self.overShieldGlow:Hide()
        else
            if overshieldEnabled then
                self.overShieldGlow:Show()
            else
                self.overShieldGlow:Hide()
            end
            self.shieldBarR:Hide()
            self.overShieldGlowR:Hide()
        end
    else
        if shieldEnabled then
            self:SetWidth(shieldPercent * barWidth)
            self:Show()
        else
            self:Hide()
        end
        self.shieldBarR:Hide()
        self.overShieldGlow:Hide()
        self.overShieldGlowR:Hide()
    end
end

local function AbsorbsBar_SetValue_Horizontal(self, absorbsPercent, healthPercent)
    if absorbInvertColor then
        local r, g, b = F.InvertColor(self.healthBar:GetStatusBarColor())
        self:SetVertexColor(r, g, b)
        self.overAbsorbGlow:SetVertexColor(r, g, b)
    end

    local barWidth = self:GetParent():GetWidth()
    if absorbsPercent > healthPercent then
        self:SetWidth(healthPercent * barWidth)
        self.overAbsorbGlow:Show()
    else
        self:SetWidth(absorbsPercent * barWidth)
        self.overAbsorbGlow:Hide()
    end
    self:Show()
end

local function DamageFlashTex_SetValue_Horizontal(self, lostPercent)
    local barWidth = self:GetParent():GetWidth()
    self:SetWidth(barWidth * lostPercent)
end

local function IncomingHeal_SetValue_Vertical(self, incomingPercent, healthPercent)
    local barHeight = self:GetParent():GetHeight()
    local incomingHealHeight = incomingPercent * barHeight
    local lostHealthHeight = barHeight * (1 - healthPercent)

    if lostHealthHeight == 0 then
        self:Hide()
    else
        if lostHealthHeight > incomingHealHeight then
            self:SetHeight(incomingHealHeight)
        else
            self:SetHeight(lostHealthHeight)
        end
        self:Show()
    end
end

local function ShieldBar_SetValue_Vertical(self, shieldPercent, healthPercent)
    local barHeight = self:GetParent():GetHeight()
    if shieldPercent + healthPercent > 1 then -- overshield
        local p = 1 - healthPercent
        if p ~= 0 then
            if shieldEnabled then
                self:SetHeight(p * barHeight)
                self:Show()
            else
                self:Hide()
            end
        else
            self:Hide()
        end

        if overshieldReverseFillEnabled then
            p = shieldPercent + healthPercent - 1
            if p > healthPercent then p = healthPercent end
            self.shieldBarR:SetHeight(p * barHeight)
            self.shieldBarR:Show()
            if overshieldEnabled then
                self.overShieldGlowR:Show()
            else
                self.overShieldGlowR:Hide()
            end
            self.overShieldGlow:Hide()
        else
            if overshieldEnabled then
                self.overShieldGlow:Show()
            else
                self.overShieldGlow:Hide()
            end
            self.shieldBarR:Hide()
            self.overShieldGlowR:Hide()
        end
    else
        if shieldEnabled then
            self:SetHeight(shieldPercent * barHeight)
            self:Show()
        else
            self:Hide()
        end
        self.shieldBarR:Hide()
        self.overShieldGlow:Hide()
        self.overShieldGlowR:Hide()
    end
end

local function AbsorbsBar_SetValue_Vertical(self, absorbsPercent, healthPercent)
    if absorbInvertColor then
        local r, g, b = F.InvertColor(self.healthBar:GetStatusBarColor())
        self:SetVertexColor(r, g, b)
        self.overAbsorbGlow:SetVertexColor(r, g, b)
    end

    local barHeight = self:GetParent():GetHeight()
    if absorbsPercent > healthPercent then
        self:SetHeight(healthPercent * barHeight)
        self.overAbsorbGlow:Show()
    else
        self:SetHeight(absorbsPercent * barHeight)
        self.overAbsorbGlow:Hide()
    end
    self:Show()
end

local function DamageFlashTex_SetValue_Vertical(self, lostPercent)
    local barHeight = self:GetParent():GetHeight()
    self:SetHeight(barHeight * lostPercent)
end

function B.SetOrientation(button, orientation, rotateTexture)
    local healthBar = button.widgets.healthBar
    local healthBarLoss = button.widgets.healthBarLoss
    local powerBar = button.widgets.powerBar
    local powerBarLoss = button.widgets.powerBarLoss
    local incomingHeal = button.widgets.incomingHeal
    local damageFlashTex = button.widgets.damageFlashTex
    local gapTexture = button.widgets.gapTexture
    local shieldBar = button.widgets.shieldBar
    local shieldBarR = button.widgets.shieldBarR
    local overShieldGlow = button.widgets.overShieldGlow
    local overShieldGlowR = button.widgets.overShieldGlowR
    local overAbsorbGlow = button.widgets.overAbsorbGlow
    local absorbsBar = button.widgets.absorbsBar

    gapTexture:SetColorTexture(unpack(CELL_BORDER_COLOR))

    button.orientation = orientation
    if orientation == "vertical_health" then
        healthBar:SetOrientation("vertical")
        powerBar:SetOrientation("horizontal")
    else
        healthBar:SetOrientation(orientation)
        powerBar:SetOrientation(orientation)
    end
    healthBar:SetRotatesTexture(rotateTexture)
    powerBar:SetRotatesTexture(rotateTexture)
    -- MiliUI (2026-11-13): an ombre gradient follows the bar's axis
    F.RefreshOmbreFill(healthBar)
    F.RefreshOmbreFill(powerBar)

    -- fix from MiliUI: the ruler measures along the health bar's own axis, and which corners
    -- the health bar hangs from flips with it (see B.MHL.Anchor)
    button.widgets.healthArea:SetOrientation(orientation == "vertical_health" and "vertical" or orientation)
    B.MHL.Anchor(button)

    button.indicators.healthThresholds:SetOrientation(orientation)

    if rotateTexture then
        F.RotateTexture(healthBarLoss, 90)
        F.RotateTexture(powerBarLoss, 90)
        if not Cell.isMidnight then F.RotateTexture(incomingHeal, 90) end
        F.RotateTexture(damageFlashTex, 90)
        -- F.RotateTexture(shieldBar, 90)
        -- F.RotateTexture(absorbsBar, 90)
    else
        F.RotateTexture(healthBarLoss, 0)
        F.RotateTexture(powerBarLoss, 0)
        if not Cell.isMidnight then F.RotateTexture(incomingHeal, 0) end
        F.RotateTexture(damageFlashTex, 0)
        -- F.RotateTexture(overShieldGlow, 0)
        -- F.RotateTexture(shieldBar, 0)
        -- F.RotateTexture(absorbsBar, 0)
    end

    if orientation == "horizontal" then
        -- update healthBarLoss
        P.ClearPoints(healthBarLoss)
        P.Point(healthBarLoss, "TOPRIGHT", healthBar)
        P.Point(healthBarLoss, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")

        -- update powerBarLoss
        P.ClearPoints(powerBarLoss)
        P.Point(powerBarLoss, "TOPRIGHT", powerBar)
        P.Point(powerBarLoss, "BOTTOMLEFT", powerBar:GetStatusBarTexture(), "BOTTOMRIGHT")

        -- update gapTexture
        P.ClearPoints(gapTexture)
        P.Point(gapTexture, "BOTTOMLEFT", powerBar, "TOPLEFT")
        P.Point(gapTexture, "BOTTOMRIGHT", powerBar, "TOPRIGHT")
        P.Height(gapTexture, CELL_BORDER_SIZE)

        if Cell.isMidnight then
            -- Midnight: anchor incomingHeal to health fill edge so it starts where health ends
            P.ClearPoints(incomingHeal)
            P.Point(incomingHeal, "TOPLEFT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
            P.Point(incomingHeal, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")
            incomingHeal:SetOrientation("horizontal")
            shieldBar:SetOrientation("horizontal")
            shieldBarR:SetOrientation("horizontal")
            absorbsBar:SetOrientation("horizontal")
        else
            -- Pre-Midnight: Textures with manual positioning
            -- update incomingHeal
            incomingHeal.SetValue = IncomingHeal_SetValue_Horizontal
            P.ClearPoints(incomingHeal)
            P.Point(incomingHeal, "TOPLEFT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
            P.Point(incomingHeal, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")

            -- update shieldBar
            shieldBar.SetValue = ShieldBar_SetValue_Horizontal
            P.ClearPoints(shieldBar)
            P.Point(shieldBar, "TOPLEFT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
            P.Point(shieldBar, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")

            -- update shieldBarR
            P.ClearPoints(shieldBarR)
            P.Point(shieldBarR, "TOPRIGHT", healthBar:GetStatusBarTexture())
            P.Point(shieldBarR, "BOTTOMRIGHT", healthBar:GetStatusBarTexture())

            -- update absorbsBar
            absorbsBar.SetValue = AbsorbsBar_SetValue_Horizontal
            P.ClearPoints(absorbsBar)
            P.Point(absorbsBar, "TOPRIGHT", healthBar:GetStatusBarTexture())
            P.Point(absorbsBar, "BOTTOMRIGHT", healthBar:GetStatusBarTexture())
        end

        -- update overShieldGlow
        P.ClearPoints(overShieldGlow)
        P.Point(overShieldGlow, "TOPRIGHT")
        P.Point(overShieldGlow, "BOTTOMRIGHT")
        P.Width(overShieldGlow, 4)
        F.RotateTexture(overShieldGlow, 0)

        -- update overShieldGlowR
        B.AnchorOvershieldGlowR(button)
        P.Width(overShieldGlowR, 8)
        F.RotateTexture(overShieldGlowR, 0)

        -- update overAbsorbGlow
        P.ClearPoints(overAbsorbGlow)
        P.Point(overAbsorbGlow, "TOPLEFT")
        P.Point(overAbsorbGlow, "BOTTOMLEFT")
        P.Width(overAbsorbGlow, 4)
        F.RotateTexture(overAbsorbGlow, 0)

        -- update damageFlashTex
        damageFlashTex.SetValue = DamageFlashTex_SetValue_Horizontal
        P.ClearPoints(damageFlashTex)
        P.Point(damageFlashTex, "TOPLEFT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
        P.Point(damageFlashTex, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")

    else -- vertical / vertical_health
        P.ClearPoints(healthBarLoss)
        P.Point(healthBarLoss, "TOPRIGHT", healthBar)
        P.Point(healthBarLoss, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "TOPLEFT")

        if orientation == "vertical" then
            -- update powerBarLoss
            P.ClearPoints(powerBarLoss)
            P.Point(powerBarLoss, "TOPRIGHT", powerBar)
            P.Point(powerBarLoss, "BOTTOMLEFT", powerBar:GetStatusBarTexture(), "TOPLEFT")

            -- update gapTexture
            P.ClearPoints(gapTexture)
            P.Point(gapTexture, "TOPRIGHT", powerBar, "TOPLEFT")
            P.Point(gapTexture, "BOTTOMRIGHT", powerBar, "BOTTOMLEFT")
            P.Width(gapTexture, CELL_BORDER_SIZE)
        else -- vertical_health
            -- update powerBarLoss
            P.ClearPoints(powerBarLoss)
            P.Point(powerBarLoss, "TOPRIGHT", powerBar)
            P.Point(powerBarLoss, "BOTTOMLEFT", powerBar:GetStatusBarTexture(), "BOTTOMRIGHT")

            -- update gapTexture
            P.ClearPoints(gapTexture)
            P.Point(gapTexture, "BOTTOMLEFT", powerBar, "TOPLEFT")
            P.Point(gapTexture, "BOTTOMRIGHT", powerBar, "TOPRIGHT")
            P.Height(gapTexture, CELL_BORDER_SIZE)
        end

        if Cell.isMidnight then
            -- Midnight: anchor incomingHeal to health fill edge so it starts where health ends
            P.ClearPoints(incomingHeal)
            P.Point(incomingHeal, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "TOPLEFT")
            P.Point(incomingHeal, "BOTTOMRIGHT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
            incomingHeal:SetOrientation("vertical")
            shieldBar:SetOrientation("vertical")
            shieldBarR:SetOrientation("vertical")
            absorbsBar:SetOrientation("vertical")
        else
            -- Pre-Midnight: Textures with manual positioning
            -- update incomingHeal
            incomingHeal.SetValue = IncomingHeal_SetValue_Vertical
            P.ClearPoints(incomingHeal)
            P.Point(incomingHeal, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "TOPLEFT")
            P.Point(incomingHeal, "BOTTOMRIGHT", healthBar:GetStatusBarTexture(), "TOPRIGHT")

            -- update shieldBar
            shieldBar.SetValue = ShieldBar_SetValue_Vertical
            P.ClearPoints(shieldBar)
            P.Point(shieldBar, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "TOPLEFT")
            P.Point(shieldBar, "BOTTOMRIGHT", healthBar:GetStatusBarTexture(), "TOPRIGHT")

            -- update shieldBarR
            P.ClearPoints(shieldBarR)
            P.Point(shieldBarR, "TOPLEFT", healthBar:GetStatusBarTexture())
            P.Point(shieldBarR, "TOPRIGHT", healthBar:GetStatusBarTexture())

            -- update absorbsBar
            absorbsBar.SetValue = AbsorbsBar_SetValue_Vertical
            P.ClearPoints(absorbsBar)
            P.Point(absorbsBar, "TOPLEFT", healthBar:GetStatusBarTexture())
            P.Point(absorbsBar, "TOPRIGHT", healthBar:GetStatusBarTexture())
        end

        -- update overShieldGlow
        P.ClearPoints(overShieldGlow)
        P.Point(overShieldGlow, "TOPLEFT")
        P.Point(overShieldGlow, "TOPRIGHT")
        P.Height(overShieldGlow, 4)
        F.RotateTexture(overShieldGlow, 90)

        -- update overShieldGlowR
        B.AnchorOvershieldGlowR(button)
        P.Height(overShieldGlowR, 8)
        F.RotateTexture(overShieldGlowR, 90)

        -- update overAbsorbGlow
        P.ClearPoints(overAbsorbGlow)
        P.Point(overAbsorbGlow, "BOTTOMLEFT")
        P.Point(overAbsorbGlow, "BOTTOMRIGHT")
        P.Height(overAbsorbGlow, 4)
        F.RotateTexture(overAbsorbGlow, 90)

        -- update damageFlashTex
        damageFlashTex.SetValue = DamageFlashTex_SetValue_Vertical
        P.ClearPoints(damageFlashTex)
        P.Point(damageFlashTex, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "TOPLEFT")
        P.Point(damageFlashTex, "BOTTOMRIGHT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
    end

    -- update actions
    I.UpdateActionsOrientation(button, orientation)
end
end -- local-budget block (B.SetOrientation)

function B.UpdateHighlightColor(button)
    button.widgets.targetHighlight:SetBackdropBorderColor(unpack(CellDB["appearance"]["targetColor"]))
    button.widgets.mouseoverHighlight:SetBackdropBorderColor(unpack(CellDB["appearance"]["mouseoverColor"]))
end

function B.UpdateHighlightSize(button)
    local targetHighlight = button.widgets.targetHighlight
    local mouseoverHighlight = button.widgets.mouseoverHighlight

    local size = CellDB["appearance"]["highlightSize"]

    if size ~= 0 then
        highlightEnabled = true

        P.ClearPoints(targetHighlight)
        P.ClearPoints(mouseoverHighlight)

        -- update point
        if size < 0 then
            size = abs(size)
            P.Point(targetHighlight, "TOPLEFT", button, "TOPLEFT")
            P.Point(targetHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT")
            P.Point(mouseoverHighlight, "TOPLEFT", button, "TOPLEFT")
            P.Point(mouseoverHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT")
        else
            P.Point(targetHighlight, "TOPLEFT", button, "TOPLEFT", -size, size)
            P.Point(targetHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT", size, -size)
            P.Point(mouseoverHighlight, "TOPLEFT", button, "TOPLEFT", -size, size)
            P.Point(mouseoverHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT", size, -size)
        end

        -- update thickness
        targetHighlight:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(size)})
        mouseoverHighlight:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(size)})

        -- update color
        targetHighlight:SetBackdropBorderColor(unpack(CellDB["appearance"]["targetColor"]))
        mouseoverHighlight:SetBackdropBorderColor(unpack(CellDB["appearance"]["mouseoverColor"]))

        UnitButton_UpdateTarget(button) -- 0->!0 show highlight again
    else
        highlightEnabled = false
        targetHighlight:Hide()
        mouseoverHighlight:Hide()
    end
end

-- raidIcons
function B.UpdatePlayerRaidIcon(button, enabled)
    if not button:IsShown() then return end
    UnitButton_UpdatePlayerRaidIcon(button)
    if IsEnabled(button, "playerRaidIcon") then -- fix from MiliUI: party targets always show it
        button:RegisterEvent("RAID_TARGET_UPDATE")
    else
        button:UnregisterEvent("RAID_TARGET_UPDATE")
    end
end

function B.UpdateTargetRaidIcon(button, enabled)
    if not button:IsShown() then return end
    UnitButton_UpdateTargetRaidIcon(button)
    if IsEnabled(button, "targetRaidIcon") then -- fix from MiliUI: never on a party target
        RegisterScopedEvent(button, "UNIT_TARGET")
    else
        button:UnregisterEvent("UNIT_TARGET")
    end
end

-- readyCheckIcon
function B.UpdateReadyCheckIcon(button, enabled)
    if not button:IsShown() then return end
    UnitButton_UpdateReadyCheck(button)
    if IsEnabled(button, "readyCheckIcon") then -- fix from MiliUI: never on a party target
        button:RegisterEvent("READY_CHECK")
        button:RegisterEvent("READY_CHECK_FINISHED")
        button:RegisterEvent("READY_CHECK_CONFIRM")
    else
        button:UnregisterEvent("READY_CHECK")
        button:UnregisterEvent("READY_CHECK_FINISHED")
        button:UnregisterEvent("READY_CHECK_CONFIRM")
    end
end

-- healthText
function B.UpdateHealthText(button)
    if button.states.displayedUnit then
        UnitButton_UpdateHealthStates(button)
    end
end

-- powerText
function B.UpdatePowerText(button)
    if button.states.displayedUnit then
        UnitButton_UpdatePowerStates(button)
        UnitButton_UpdatePowerText(button)
        UnitButton_UpdatePowerTextColor(button)
    end
end

-- statusText
function B.UpdateStatusText(button)
    UnitButton_UpdateStatusText(button)
end

-- shields
function B.UpdateShield(button)
    UnitButton_UpdateShieldAbsorbs(button)
end

-- animation
function B.UpdateAnimation(button)
    barAnimationType = CellDB["appearance"]["barAnimation"]

    -- Midnight drives easing through SetValue's second argument instead of the mixin. Passing
    -- nil is identical to the one-argument SetValue, so a client without the enum just snaps.
    if Cell.isMidnight then
        barInterp = (barAnimationType == "Smooth") and SBI_SMOOTH or SBI_IMMEDIATE
    else
        barInterp = nil
    end

    if barAnimationType == "Smooth" then
        button.widgets.healthBar.SetBarValue = button.widgets.healthBar.SetSmoothedValue
        button.widgets.powerBar.SetBarValue = button.widgets.powerBar.SetSmoothedValue
    else
        button.widgets.healthBar:ResetSmoothedValue()
        button.widgets.healthBar.SetBarValue = button.widgets.healthBar.SetValue
        button.widgets.powerBar:ResetSmoothedValue()
        button.widgets.powerBar.SetBarValue = button.widgets.powerBar.SetValue
    end

    if barAnimationType ~= "Flash" then
        button.widgets.damageFlashAG:Finish()
    end
end

-- damageFlash
function B.ShowFlash(button, lostPercent)
    -- fix from MiliUI: a party-target button never flashes. Only the classic health path can
    -- reach here today (Midnight cannot compute the drop from a secret health), but "cannot
    -- reach" is a claim about one branch, and a white flash across a row of mobs every time
    -- anything takes damage is exactly the kind of noise this row is being trimmed of.
    if button.isTrimmed then return end
    button.widgets.damageFlashTex:SetValue(lostPercent)
    button.widgets.damageFlashAG:Play()
end

function B.HideFlash(button)
    button.widgets.damageFlashAG:Finish()
end

-- backdrop
function B.UpdateBackdrop(button)
    if CELL_BORDER_SIZE == 0 then
        button:SetBackdrop({bgFile = Cell.vars.whiteTexture})
        button:SetBackdropColor(0, 0, 0, CellDB["appearance"]["bgAlpha"])
    else
        button:SetBackdrop({bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(CELL_BORDER_SIZE)})
        button:SetBackdropColor(0, 0, 0, CellDB["appearance"]["bgAlpha"])
        button:SetBackdropBorderColor(unpack(CELL_BORDER_COLOR))
    end
end

-- pixel perfect
function B.UpdatePixelPerfect(button, updateIndicators)
    if not InCombatLockdown() then P.Resize(button) end
    P.Reborder(button)

    P.Repoint(button.widgets.healthArea)  -- fix from MiliUI: before healthBar, which hangs off it
    P.Repoint(button.widgets.healthBar)
    P.Repoint(button.widgets.healthBarLoss)
    P.Repoint(button.widgets.maxHealthLoss)
    P.Repoint(button.widgets.maxHealthLossDivider)
    P.Resize(button.widgets.maxHealthLossDivider)
    P.Repoint(button.widgets.powerBar)
    P.Repoint(button.widgets.powerBarLoss)
    P.Repoint(button.widgets.gapTexture)
    P.Resize(button.widgets.gapTexture)

    P.Repoint(button.widgets.incomingHeal)
    P.Repoint(button.widgets.shieldBar)
    P.Repoint(button.widgets.absorbsBar)
    P.Repoint(button.widgets.damageFlashTex)

    P.Resize(button.widgets.overShieldGlow)
    P.Repoint(button.widgets.overShieldGlow)
    P.Resize(button.widgets.overAbsorbGlow)
    P.Repoint(button.widgets.overAbsorbGlow)

    B.UpdateHighlightSize(button)
    B.UpdateBackdrop(button)

    if updateIndicators then
        -- indicators
        for _, i in next, button.indicators do
            if i.UpdatePixelPerfect then
                i:UpdatePixelPerfect()
            end
        end
    end

end

B.UpdateAll = UnitButton_UpdateAll
B.UpdateHealth = UnitButton_UpdateHealth
B.UpdateHealthMax = UnitButton_UpdateHealthMax
B.UpdateAuras = UnitButton_UpdateAuras
B.UpdateName = UnitButton_UpdateName

-------------------------------------------------
-- unit button init
-------------------------------------------------
do -- local-budget block: startTimeCache / DumbFunc are private to CellUnitButton_OnLoad
-- local startTimeCache, statusCache = {}, {}
local startTimeCache = {}

-- Layers ---------------------------------------
-- OVERLAY
-- ARTWORK
--  -2 overAbsorbGlow
--  -3 absorbsBar
--  -4 overShieldGlow, overShieldGlowR
--  -5 shieldBar, shieldBarR
--	-6 incomingHeal, damageFlashTex
--	-7 healthBar, healthBarLoss
-- BORDER
--  0 gapTexture
-- BACKGROUND
-------------------------------------------------

-- NOTE: prevent a nil method error
local DumbFunc = function() end

function CellUnitButton_OnLoad(button)
    local name = button:GetName()

    button.widgets = {}
    button.states = {}
    button.indicators = {}

    -- Health prediction calculator (Patch 12.0.0+)
    if Cell.isMidnight and CreateUnitHealPredictionCalculator then
        button.widgets.healthCalculator = CreateUnitHealPredictionCalculator()
        -- Separate calculator for heal prediction so clamp settings don't
        -- corrupt the shared healthCalculator used by health/absorb reads.
        button.widgets.healPredictionCalculator = CreateUnitHealPredictionCalculator()
    end
    -- Color curves for health bar coloring (Patch 12.0.0+)
    -- 兩條：血條本身一條, 損失血量一條 —— 兩邊的模式與三個顏色是各自設定的
    if Cell.isMidnight and C_CurveUtil then
        button.widgets.healthColorCurve = C_CurveUtil.CreateColorCurve()
        button.widgets.healthLossColorCurve = C_CurveUtil.CreateColorCurve()
    end

    InitAuraTables(button)

    -- ping system
    Mixin(button, PingableType_UnitFrameMixin)
    button:SetAttribute("ping-receiver", true)
    -- fix from MiliUI: no GetTargetPingGUID override. It is the 10.1 interface nobody calls
    -- any more, and addon Lua anywhere in the ping path is what 12.1 punishes -- a secret
    -- GUID handed through it becomes inaccessible to PingManager (hard error, stuck
    -- listener). The mixin resolves the target from the "unit" attribute on its own.

    -- background
    -- local background = button:CreateTexture(name.."Background", "BORDER")
    -- button.widgets.background = background
    -- background:SetAllPoints(button)
    -- background:SetTexture(Cell.vars.whiteTexture)
    -- background:SetVertexColor(0, 0, 0, 1)

    -- NOTE: SecureUnitButton has no OnActionButtonPressAndHoldRelease
    -- button:SetAttribute("pressAndHoldAction", true)
    -- button:SetAttribute("typerelease", "macro")

    -- backdrop
    -- button:SetBackdrop({bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(CELL_BORDER_SIZE)})
    -- button:SetBackdropColor(0, 0, 0, 1)
    -- button:SetBackdropBorderColor(unpack(CELL_BORDER_COLOR))

    -- healthbar
    local healthBar = CreateFrame("StatusBar", name.."HealthBar", button)
    button.widgets.healthBar = healthBar
    -- P.Point(healthBar, "TOPLEFT", button, "TOPLEFT", 1, -1)
    -- P.Point(healthBar, "BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 4)
    healthBar:SetStatusBarTexture(Cell.vars.texture)
    healthBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", -7)
    healthBar:SetFrameLevel(button:GetFrameLevel()+1)
    healthBar.SetBarValue = healthBar.SetValue

    -- fix from MiliUI: max health reduction -- the full health slot + ruler, see B.MHL.Anchor.
    -- Its fill is never drawn (alpha 0): only the fill texture's EDGE is used, as an anchor.
    local healthArea = CreateFrame("StatusBar", name.."HealthArea", button)
    button.widgets.healthArea = healthArea
    healthArea:SetStatusBarTexture(Cell.vars.whiteTexture)
    healthArea:GetStatusBarTexture():SetAlpha(0)
    healthArea:SetMinMaxValues(0, 1)
    healthArea:SetValue(1)
    healthArea:SetFrameLevel(button:GetFrameLevel())

    -- the reduced stretch: the button's own textures, below every child frame -- it never
    -- overlaps the health bar, and indicators / highlights stay on top of it
    local maxHealthLoss = button:CreateTexture(name.."MaxHealthLoss", "ARTWORK", nil, -6)
    button.widgets.maxHealthLoss = maxHealthLoss
    maxHealthLoss:SetTexture(Cell.vars.whiteTexture)
    maxHealthLoss:Hide()
    -- 1px line where the bar now ends: reads as "the bar stops here", not as missing health
    local maxHealthLossDivider = button:CreateTexture(name.."MaxHealthLossDivider", "ARTWORK", nil, -5)
    button.widgets.maxHealthLossDivider = maxHealthLossDivider
    maxHealthLossDivider:SetTexture(Cell.vars.whiteTexture)
    maxHealthLossDivider:SetVertexColor(1, 1, 1, 0.8)
    maxHealthLossDivider:Hide()

    -- healthBar:SetScript("OnValueChanged", function(self, value)
    --     if value == 0 then
    --         healthBar:SetValue(0.1)
    --     end
    -- end)

    -- hp loss
    local healthBarLoss = button:CreateTexture(name.."HealthBarLoss", "ARTWORK", nil , -7)
    button.widgets.healthBarLoss = healthBarLoss
    -- P.Point(healthBarLoss, "TOPRIGHT", healthBar)
    -- P.Point(healthBarLoss, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")
    healthBarLoss:SetTexture(Cell.vars.texture)

    -- powerbar
    local powerBar = CreateFrame("StatusBar", name.."PowerBar", button)
    button.widgets.powerBar = powerBar
    -- P.Point(powerBar, "TOPLEFT", healthBar, "BOTTOMLEFT", 0, -1)
    -- P.Point(powerBar, "BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    powerBar:SetStatusBarTexture(Cell.vars.texture)
    powerBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", -7)
    powerBar:SetFrameLevel(button:GetFrameLevel()+2)
    powerBar.SetBarValue = powerBar.SetValue

    local gapTexture = button:CreateTexture(nil, "BORDER")
    button.widgets.gapTexture = gapTexture
    -- P.Point(gapTexture, "BOTTOMLEFT", powerBar, "TOPLEFT")
    -- P.Point(gapTexture, "BOTTOMRIGHT", powerBar, "TOPRIGHT")
    -- P.Height(gapTexture, 1)
    gapTexture:SetColorTexture(unpack(CELL_BORDER_COLOR))

    -- power loss
    local powerBarLoss = button:CreateTexture(name.."PowerBarLoss", "ARTWORK", nil , -7)
    button.widgets.powerBarLoss = powerBarLoss
    -- P.Point(powerBarLoss, "TOPRIGHT", powerBar)
    -- P.Point(powerBarLoss, "BOTTOMLEFT", powerBar:GetStatusBarTexture(), "BOTTOMRIGHT")
    powerBarLoss:SetTexture(Cell.vars.texture)

    -- incoming heal
    local incomingHeal
    if Cell.isMidnight then
        -- Midnight: StatusBar so native SetMinMaxValues/SetValue work with secret values
        -- Health values are always secret in instances, so we must use calculator-based StatusBar
        incomingHeal = CreateFrame("StatusBar", name.."IncomingHealBar", healthBar)
        incomingHeal:SetStatusBarTexture(Cell.vars.texture)
        incomingHeal:GetStatusBarTexture():SetDrawLayer("ARTWORK", -6)
        incomingHeal:SetFrameLevel(healthBar:GetFrameLevel()+1)
        -- Positioned by SetOrientation (anchored to health fill edge, not SetAllPoints)
        -- Compatibility shims: map Texture methods to StatusBar equivalents
        incomingHeal.SetVertexColor = incomingHeal.SetStatusBarColor
        incomingHeal.SetTexture = incomingHeal.SetStatusBarTexture
    else
        -- Pre-Midnight: Texture with manual width/height positioning
        incomingHeal = healthBar:CreateTexture(name.."IncomingHealBar", "ARTWORK", nil, -3)
        incomingHeal:SetTexture(Cell.vars.texture)
        incomingHeal.SetValue = DumbFunc
    end
    button.widgets.incomingHeal = incomingHeal
    incomingHeal:Hide()

    --* indicatorFrame
    local indicatorFrame = CreateFrame("Frame", name.."IndicatorFrame", button)
    button.widgets.indicatorFrame = indicatorFrame
    indicatorFrame:SetFrameLevel(button:GetFrameLevel()+220)
    indicatorFrame:SetAllPoints(button)

    --* tsGlowFrame (Targeted Spells)
    local tsGlowFrame = CreateFrame("Frame", name.."TSGlowFrame", button)
    button.widgets.tsGlowFrame = tsGlowFrame
    tsGlowFrame:SetFrameLevel(button:GetFrameLevel()+200)
    tsGlowFrame:SetAllPoints(button)

    --* srGlowFrame / drGlowFrame (Spell + Dispel Request): both features are gone on 12.x
    --* (comm blocked in encounters, aura reads restricted, CLEU unavailable), and with them
    --* two frames per unit button that had nothing left to draw.

    --* highLevelFrame
    local highLevelFrame = CreateFrame("Frame", name.."HighLevelFrame", button)
    button.widgets.highLevelFrame = highLevelFrame
    highLevelFrame:SetFrameLevel(button:GetFrameLevel()+140)
    highLevelFrame:SetAllPoints(button)

    --* midLevelFrame
    local midLevelFrame = CreateFrame("Frame", name.."MidLevelFrame", button)
    button.widgets.midLevelFrame = midLevelFrame
    midLevelFrame:SetFrameLevel(button:GetFrameLevel()+120)
    midLevelFrame:SetAllPoints(healthBar)

    -- shield bar
    local shieldBar
    if Cell.isMidnight then
        -- Midnight: StatusBar so native SetMinMaxValues/SetValue work with secret values
        shieldBar = CreateFrame("StatusBar", name.."ShieldBar", midLevelFrame)
        shieldBar:SetStatusBarTexture("Interface\\AddOns\\Cell\\Media\\shield")
        shieldBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", -5)
        shieldBar:SetFrameLevel(midLevelFrame:GetFrameLevel()+1)
        shieldBar:SetAllPoints(healthBar)
        -- Compatibility shims: map Texture methods to StatusBar equivalents
        shieldBar.SetVertexColor = shieldBar.SetStatusBarColor
        shieldBar.SetTexture = shieldBar.SetStatusBarTexture
    else
        -- Pre-Midnight: Texture with manual width/height positioning
        shieldBar = midLevelFrame:CreateTexture(name.."ShieldBar", "ARTWORK", nil, -5)
        shieldBar:SetTexture("Interface\\AddOns\\Cell\\Media\\shield", "REPEAT", "REPEAT")
        shieldBar:SetHorizTile(true)
        shieldBar:SetVertTile(true)
        shieldBar.SetValue = DumbFunc
    end
    button.widgets.shieldBar = shieldBar
    shieldBar:Hide()

    local shieldBarR
    if Cell.isMidnight then
        -- Midnight: StatusBar for reverse-fill shield display with secret values
        shieldBarR = CreateFrame("StatusBar", name.."ShieldBarR", midLevelFrame)
        shieldBarR:SetStatusBarTexture("Interface\\AddOns\\Cell\\Media\\shield")
        shieldBarR:GetStatusBarTexture():SetDrawLayer("ARTWORK", -5)
        shieldBarR:SetFrameLevel(midLevelFrame:GetFrameLevel()+1)
        shieldBarR:SetAllPoints(healthBar)
        shieldBarR:SetReverseFill(true)
        -- Compatibility shims: map Texture methods to StatusBar equivalents
        shieldBarR.SetVertexColor = shieldBarR.SetStatusBarColor
        shieldBarR.SetTexture = shieldBarR.SetStatusBarTexture
    else
        -- Pre-Midnight: Texture with manual width/height positioning
        shieldBarR = midLevelFrame:CreateTexture(name.."ShieldBarR", "ARTWORK", nil, -5)
        shieldBarR:SetTexture("Interface\\AddOns\\Cell\\Media\\shield", "REPEAT", "REPEAT")
        shieldBarR:SetHorizTile(true)
        shieldBarR:SetVertTile(true)
    end
    button.widgets.shieldBarR = shieldBarR
    shieldBarR:Hide()
    shieldBar.shieldBarR = shieldBarR

    -- over-shield glow
    local overShieldGlow = midLevelFrame:CreateTexture(name.."OverShieldGlow", "ARTWORK", nil, -4)
    button.widgets.overShieldGlow = overShieldGlow
    overShieldGlow:SetTexture("Interface\\AddOns\\Cell\\Media\\overshield")
    -- overShieldGlow:SetBlendMode("ADD")
    overShieldGlow:Hide()
    shieldBar.overShieldGlow = overShieldGlow

    -- over-shield glow reversed
    local overShieldGlowR = midLevelFrame:CreateTexture(name.."OverShieldGlowR", "ARTWORK", nil, -4)
    button.widgets.overShieldGlowR = overShieldGlowR
    overShieldGlowR:SetTexture("Interface\\AddOns\\Cell\\Media\\overshield_reversed")
    -- overShieldGlowR:SetBlendMode("ADD")
    overShieldGlowR:Hide()
    shieldBar.overShieldGlowR = overShieldGlowR

    -- over-absorb glow
    local overAbsorbGlow = midLevelFrame:CreateTexture(name.."OverAbsorbGlow", "ARTWORK", nil, -2)
    button.widgets.overAbsorbGlow = overAbsorbGlow
    overAbsorbGlow:SetTexture("Interface\\AddOns\\Cell\\Media\\overabsorb")
    -- overAbsorbGlow:SetBlendMode("ADD")
    overAbsorbGlow:Hide()

    -- absorbs bar
    local absorbsBar
    if Cell.isMidnight then
        -- Midnight: StatusBar so native SetMinMaxValues/SetValue work with secret values
        absorbsBar = CreateFrame("StatusBar", name.."AbsorbsBar", midLevelFrame)
        absorbsBar:SetStatusBarTexture("Interface\\AddOns\\Cell\\Media\\shield.tga")
        absorbsBar:GetStatusBarTexture():SetDrawLayer("ARTWORK", 1)
        absorbsBar:SetStatusBarColor(1, 0.1, 0.1, 1)
        absorbsBar:SetFrameLevel(midLevelFrame:GetFrameLevel()+2)
        absorbsBar:SetAllPoints(healthBar)
        absorbsBar:SetReverseFill(true)
        -- Compatibility shims: map Texture methods to StatusBar equivalents
        absorbsBar.SetVertexColor = absorbsBar.SetStatusBarColor
        absorbsBar.SetTexture = absorbsBar.SetStatusBarTexture
    else
        -- Pre-Midnight: Texture with manual width/height positioning
        absorbsBar = midLevelFrame:CreateTexture(name.."AbsorbsBar", "ARTWORK", nil, 1)
        absorbsBar:SetTexture("Interface\\AddOns\\Cell\\Media\\shield.tga", "REPEAT", "REPEAT")
        absorbsBar:SetHorizTile(true)
        absorbsBar:SetVertTile(true)
        absorbsBar:SetVertexColor(1, 0.1, 0.1, 1)
        absorbsBar.SetValue = DumbFunc
    end
    button.widgets.absorbsBar = absorbsBar
    absorbsBar.healthBar = healthBar
    -- absorbsBar:SetBlendMode("ADD")
    absorbsBar:Hide()
    absorbsBar.overAbsorbGlow = overAbsorbGlow

    -- Midnight: Overlay StatusBars need initial min/max for SetValue to work before UpdateHealthMax fires
    if Cell.isMidnight then
        if button.widgets.incomingHeal then
            button.widgets.incomingHeal:SetMinMaxValues(0, 1)
        end
        if button.widgets.shieldBar then
            button.widgets.shieldBar:SetMinMaxValues(0, 1)
        end
        if button.widgets.shieldBarR then
            button.widgets.shieldBarR:SetMinMaxValues(0, 1)
        end
        if button.widgets.absorbsBar then
            button.widgets.absorbsBar:SetMinMaxValues(0, 1)
        end
    end

    -- bar animation
    -- flash
    local damageFlashTex = healthBar:CreateTexture(name.."DamageFlash", "ARTWORK", nil, -6)
    button.widgets.damageFlashTex = damageFlashTex
    damageFlashTex:SetTexture(Cell.vars.whiteTexture)
    damageFlashTex:SetVertexColor(1, 1, 1, 0.7)
    -- P.Point(damageFlashTex, "TOPLEFT", healthBar:GetStatusBarTexture(), "TOPRIGHT")
    -- P.Point(damageFlashTex, "BOTTOMLEFT", healthBar:GetStatusBarTexture(), "BOTTOMRIGHT")
    damageFlashTex:Hide()
    damageFlashTex.SetValue = DumbFunc

    -- damage flash animation group
    local damageFlashAG = damageFlashTex:CreateAnimationGroup()
    button.widgets.damageFlashAG = damageFlashAG

    local alpha = damageFlashAG:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.7)
    alpha:SetToAlpha(0)
    alpha:SetDuration(0.2)

    damageFlashAG:SetScript("OnPlay", function(self)
        damageFlashTex:Show()
    end)

    damageFlashAG:SetScript("OnFinished", function(self)
        damageFlashTex:Hide()
    end)

    -- smooth
    Mixin(healthBar, SmoothStatusBarMixin)
    Mixin(powerBar, SmoothStatusBarMixin)

    -- target highlight
    local targetHighlight = CreateFrame("Frame", name.."TargetHighlight", button, "BackdropTemplate")
    button.widgets.targetHighlight = targetHighlight
    targetHighlight:SetIgnoreParentAlpha(true)
    targetHighlight:SetFrameLevel(button:GetFrameLevel()+3)
    -- targetHighlight:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(1)})
    -- P.Point(targetHighlight, "TOPLEFT", button, "TOPLEFT", -1, 1)
    -- P.Point(targetHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
    targetHighlight:Hide()

    -- mouseover highlight
    local mouseoverHighlight = CreateFrame("Frame", name.."MouseoverHighlight", button, "BackdropTemplate")
    button.widgets.mouseoverHighlight = mouseoverHighlight
    mouseoverHighlight:SetIgnoreParentAlpha(true)
    mouseoverHighlight:SetFrameLevel(button:GetFrameLevel()+4)
    -- mouseoverHighlight:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(1)})
    -- P.Point(mouseoverHighlight, "TOPLEFT", button, "TOPLEFT", -1, 1)
    -- P.Point(mouseoverHighlight, "BOTTOMRIGHT", button, "BOTTOMRIGHT", 1, -1)
    mouseoverHighlight:Hide()

    -- readyCheck highlight
    -- local readyCheckHighlight = button:CreateTexture(name.."ReadyCheckHighlight", "BACKGROUND")
    -- button.widgets.readyCheckHighlight = readyCheckHighlight
    -- readyCheckHighlight:SetPoint("TOPLEFT", -1, 1)
    -- readyCheckHighlight:SetPoint("BOTTOMRIGHT", 1, -1)
    -- readyCheckHighlight:SetTexture(Cell.vars.whiteTexture)
    -- readyCheckHighlight:Hide()

    -- aggro bar
    local aggroBar = Cell.CreateStatusBar(name.."AggroBar", indicatorFrame, 20, 4, 100, true)
    button.indicators.aggroBar = aggroBar
    aggroBar:Hide()

    -- indicators
    I.CreateNameText(button)
    I.CreateStatusText(button)
    I.CreateHealthText(button)
    I.CreatePowerText(button)
    I.CreateStatusIcon(button)
    I.CreateRoleIcon(button)
    I.CreateLeaderIcon(button)
    I.CreateCombatIcon(button)
    I.CreateReadyCheckIcon(button)
    I.CreateAggroBlink(button)
    I.CreateAggroBorder(button)
    I.CreatePlayerRaidIcon(button)
    I.CreateTargetRaidIcon(button)
    I.CreateShieldBar(button)
    I.CreateTankActiveMitigation(button)
    -- I.CreateDefensiveCooldowns(button)
    -- I.CreateExternalCooldowns(button)
    -- I.CreateAllCooldowns(button)
    -- I.CreateDebuffs(button)
    I.CreateDispels(button)
    I.CreateRaidDebuffs(button)
    I.CreatePrivateAuras(button)
    I.CreateTargetedSpells(button)
    I.CreateTargetCounter(button)
    I.CreateCrowdControls(button)
    I.CreateActions(button)
    I.CreateMissingBuffs(button)
    I.CreateHealthThresholds(button)

    button._waitingForIndicatorCreation = true

    -- events
    button:SetScript("OnAttributeChanged", UnitButton_OnAttributeChanged) -- init
    button:HookScript("OnShow", UnitButton_OnShow)
    button:HookScript("OnHide", UnitButton_OnHide) -- use _onhide for click-castings
    button:HookScript("OnEnter", UnitButton_OnEnter) -- SecureHandlerEnterLeaveTemplate
    button:HookScript("OnLeave", UnitButton_OnLeave) -- SecureHandlerEnterLeaveTemplate
    -- no OnUpdate: the 0.25s tick runs on one shared C_Timer for every shown button
    -- (see the shared tick driver above UnitButton_OnShow's StartTicking)
    button:SetScript("OnEvent", UnitButton_OnEvent)
    button:RegisterForClicks("AnyDown")
end
end -- local-budget block (CellUnitButton_OnLoad)

-------------------------------------------------
-- fix from MiliUI: boss-trace probe -- see AD._TraceProbe in AuraDisplay.lua for the why.
-- Registration only; called from Core.lua at login when function-level tracing is on.
-- (Assigned into B rather than declared: this chunk has no room for another local.)
-------------------------------------------------
B._TraceProbe = function(probe)
    probe.AddFunc(UnitButton_UpdateAll, "Cell.UnitButton_UpdateAll")
end
