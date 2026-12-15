local _, Cell = ...
local L = Cell.L
local F = Cell.funcs
local P = Cell.pixelPerfectFuncs

local utilitiesTab = Cell.CreateFrame("CellOptionsFrame_UtilitiesTab", Cell.frames.optionsFrame, nil, nil, true)
Cell.frames.utilitiesTab = utilitiesTab
utilitiesTab:SetAllPoints(Cell.frames.optionsFrame)
utilitiesTab:Hide()

-------------------------------------------------
-- list
-------------------------------------------------
local buttons = {}
local listFrame, lastShown

local function UpdateFontString(b)
    local fs = b:GetFontString()
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", 3, 0)
    fs:SetPoint("RIGHT", -3, 0)
    fs:SetWordWrap(true)
    fs:SetSpacing(3)
end

function F.CreateUtilityList(anchor)
    listFrame = CreateFrame("Frame", nil, Cell.frames.optionsFrame, "BackdropTemplate")
    Cell.StylizeFrame(listFrame, {0,1,0,0.1}, {0,0,0,1})
    listFrame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 1, 0)
    listFrame:Hide()

    Cell.StylizeFrame(listFrame, nil, Cell.GetAccentColorTable())

    -- update width to show full text
    local dumbFS1 = listFrame:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
    dumbFS1:SetText(L["Quick Assist"])
    -- fix from MiliUI: the hints entry has the longest label, so it decides the width
    local dumbFS3 = listFrame:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
    dumbFS3:SetText(L["Click-Casting Hints"])

    -- buttons
    buttons["raidTools"] = Cell.CreateButton(listFrame, L["Raid Tools"], "transparent-accent", {20, 20}, true)
    buttons["raidTools"].id = "raidTools"
    buttons["raidTools"]:SetPoint("TOPLEFT")
    buttons["raidTools"]:SetPoint("TOPRIGHT")

    -- removed from MiliUI: Spell Request and Dispel Request. Both were delivered by addon
    -- message -- blocked during an encounter / an active M+ / a battleground, i.e. whenever
    -- anyone would ask for a cooldown or a dispel -- both leaned on aura reads that are
    -- restricted in that same content, and both cleared their glow from CLEU, which addons
    -- cannot register on Midnight. CellDB["spellRequest"] / ["dispelRequest"] are left in
    -- place: Revise.lua still migrates them.

    local lastButton
    if Cell.isRetail then
        buttons["quickAssist"] = Cell.CreateButton(listFrame, L["Quick Assist"], "transparent-accent", {20, 20}, true)
        buttons["quickAssist"].id = "quickAssist"
        buttons["quickAssist"]:SetPoint("TOPLEFT", buttons["raidTools"], "BOTTOMLEFT")
        buttons["quickAssist"]:SetPoint("TOPRIGHT", buttons["raidTools"], "BOTTOMRIGHT")

        buttons["quickCast"] = Cell.CreateButton(listFrame, L["Quick Cast"], "transparent-accent", {20, 20}, true)
        buttons["quickCast"].id = "quickCast"
        buttons["quickCast"]:SetPoint("TOPLEFT", buttons["quickAssist"], "BOTTOMLEFT")
        buttons["quickCast"]:SetPoint("TOPRIGHT", buttons["quickAssist"], "BOTTOMRIGHT")
        lastButton = buttons["quickCast"]
    else
        lastButton = buttons["raidTools"]
    end

    -- fix from MiliUI: click-casting hints
    buttons["clickCastingHints"] = Cell.CreateButton(listFrame, L["Click-Casting Hints"], "transparent-accent", {20, 20}, true)
    buttons["clickCastingHints"].id = "clickCastingHints"
    buttons["clickCastingHints"]:SetPoint("TOPLEFT", lastButton, "BOTTOMLEFT")
    buttons["clickCastingHints"]:SetPoint("TOPRIGHT", lastButton, "BOTTOMRIGHT")

    -- fix from MiliUI: party targets
    buttons["partyTargets"] = Cell.CreateButton(listFrame, L["Party Targets"], "transparent-accent", {20, 20}, true)
    buttons["partyTargets"].id = "partyTargets"
    buttons["partyTargets"]:SetPoint("TOPLEFT", buttons["clickCastingHints"], "BOTTOMLEFT")
    buttons["partyTargets"]:SetPoint("TOPRIGHT", buttons["clickCastingHints"], "BOTTOMRIGHT")

    local listWidth = ceil(max(dumbFS1:GetStringWidth(), dumbFS3:GetStringWidth())) + 13
    P.Size(listFrame, listWidth, 20 * (Cell.isRetail and 5 or 3))

    local highlight = Cell.CreateButtonGroup(buttons, function(id)
        lastShown = id
        anchor:Click()
        Cell.Fire("ShowUtilitySettings", id)
        listFrame:Hide()
    end)
    highlight("raidTools")
end

function F.ShowUtilityList()
    listFrame:SetFrameStrata("TOOLTIP")
    listFrame:Show()
end

function F.HideUtilityList()
    if listFrame then listFrame:Hide() end
end

function F.IsUtilityListMouseover()
    return listFrame and listFrame:IsMouseOver()
end

-------------------------------------------------
-- show
-------------------------------------------------
local utilityHeight = {
    ["raidTools"] = 340,
    ["quickAssist"] = 510,
    ["quickCast"] = 510,
    -- fix from MiliUI: 492, not 450. The attach settings cost two extra rows (the
    -- party/raid switch, then side + direction + gap), which is 42 more than the single
    -- "my anchor point" dropdown they replaced. The pane leaves 13 between its last edit
    -- box and the "restore defaults" button; that is what this number keeps.
    ["clickCastingHints"] = 492,
    ["partyTargets"] = 520, -- fix from MiliUI: preview + style cards above the sliders
}

local init
local function ShowTab(tab)
    if tab == "utilities" then
        if not init then
            init = true
            lastShown = lastShown or "raidTools"
        end
        Cell.Fire("ShowUtilitySettings", lastShown)
        utilitiesTab:Show()
    else
        utilitiesTab:Hide()
    end
end
Cell.RegisterCallback("ShowOptionsTab", "UtilitiesTab_ShowTab", ShowTab)

Cell.RegisterCallback("ShowUtilitySettings", "UtilitiesTab_ShowUtilitySettings", function(which)
    P.Height(Cell.frames.optionsFrame, utilityHeight[which])
end)

function F.ShowQuickAssistTab()
    buttons["quickAssist"]:Click()
end

-- fix from MiliUI: the Click-Castings tab links here (its own settings live two tabs away)
function F.ShowClickCastingHintsTab()
    if buttons["clickCastingHints"] then buttons["clickCastingHints"]:Click() end
end