local _, Cell = ...
local L = Cell.L
local F = Cell.funcs
local B = Cell.bFuncs
local P = Cell.pixelPerfectFuncs

-------------------------------------------------
-- party targets
-------------------------------------------------
--! Settings only. The buttons themselves live in RaidFrames/Groups/PartyFrame.lua, next to
--! the pet buttons, because they have to be created as children of the secure group header's
--! own children and handed out their unit token from the header's secure snippet -- the
--! roster resorts in combat, and Lua may not set an attribute on a protected frame then.
--!
--! Nothing here reads a unit. The buttons are plain CellUnitButtonTemplates, so the 12.1
--! secret-value handling (a target can be an NPC nobody is allowed to identify: secret name,
--! secret reaction, secret GUID) is whatever Cell already does for a Spotlight bound to
--! "XXtarget". See .claude/notes/wow-121-unit-api-secrets.md.

-------------------------------------------------
-- defaults
-------------------------------------------------
--! ⚠ ONE copy of these values, here, because two things read them: Core's per-key top-up
--! (which fills whatever a saved database is missing) and the "restore defaults" button.
--! Written out twice they drift, and the drift is invisible.
--! Read at ADDON_LOADED, which fires after every file in the addon has run, so Core can use
--! it even though this file loads long after Core.lua.
Cell.defaults.partyTargets = {
    ["enabled"] = false,
    -- which side of the party button the target sits on. Rotated by the party frame's own
    -- orientation, because left/right on a sideways party frame lands on the next member:
    -- vertical -> left | right, horizontal -> above | below.
    ["side"] = "right",
    --! Which look (Cell.partyTargetStyles below), or "custom" for the five numbers under it.
    --! A style is kept as its NAME and worked out from the main button every time, so it fits
    --! a 66x46 layout as well as a 100x50 one; the numbers only count once the player has
    --! moved something. What they mean is F.GetPartyTargetGeometry's business (PartyFrame.lua).
    ["style"] = "arrow",
    ["spacing"] = 3, -- away from the member; negative overlaps it
    ["offset"] = 0, -- along the member's edge; 0 = centred on it
    ["width"] = 0, -- 0 = as wide as the main button
    ["height"] = 0, -- 0 = as high as the main button
    ["arrow"] = false, -- in the gap, pointing from the member to the target
    --! Health bar colours. The shipped values are the pack's nameplate palette (they are the
    --! reaction + eliteType layers of MiliUI/Config/Luxthos_Platynator.lua), so a target on
    --! this row reads the same as the nameplate over the same mob -- but they are SETTINGS,
    --! not constants: the nameplate addon keeps its copy in its own saved variables and
    --! offers no way to ask, so the two can only be kept together by hand.
    --! Read in RaidFrames/UnitButton.lua; the two lists there decide which one wins.
    ["colors"] = {
        -- a mob that still owes you an objective. Open world only: the tooltip it is read
        -- from does not exist for a unit you may not identify, which is everything indoors.
        ["quest"]      = {1, 0.5882353, 0.1607843},
        -- by reaction, anywhere
        ["tapped"]     = {0.4313725, 0.4313725, 0.4313725}, -- someone else's kill
        ["hostile"]    = {0.7294118, 0.1411765, 0.1686275},
        ["unfriendly"] = {1, 0.5058824, 0},
        ["neutral"]    = {0.8588236, 0.7176471, 0.3176471},
        ["friendly"]   = {0.2745098, 0.8862746, 0.3372549},
        -- by kind, inside dungeons and raids only, and never over a neutral. Wins over the
        -- reaction colours above: in there everything is hostile, so "what kind is it" is
        -- the question worth a colour.
        ["boss"]       = {0.7372549, 0.1098039, 0},
        ["miniboss"]   = {0.5647059, 0, 0.7372549},
        ["caster"]     = {0, 0.6431373, 1},
        ["melee"]      = {0.7803922, 0.6196079, 0.3686275},
        ["trivial"]    = {0.4705883, 0.4039216, 0.3254902},
    },
}

--! The looks, in the order the cards are drawn. width / height are shares of the main button,
--! 1 = follow it. Every one describes all five numbers (offset is 0 in all of them): a style is
--! a complete look, not a tweak on the last one.
Cell.partyTargetStyles = {
    {id = "beside", label = "Same Size", width = 1, height = 1, spacing = 3},
    {id = "shorter", label = "Shorter", width = 0.8, height = 0.72, spacing = 6},
    {id = "arrow", label = "With Arrow", width = 0.8, height = 0.72, spacing = 16, arrow = true},
    {id = "slim", label = "Slim Bar", width = 1, height = 0.4, spacing = 6},
}
for _, style in ipairs(Cell.partyTargetStyles) do
    Cell.partyTargetStyles[style.id] = style
end

--! One-time step for a database from before there were styles (no "style" key), called by Core
--! ahead of its top-up. A row nobody ever shaped moves to the new default look; the side and
--! the colours are the player's and stay. A row whose spacing or size was changed keeps its
--! numbers: that was a choice.
--! The missing key is the marker, so there is nothing to bump and nothing to run twice.
function F.MigratePartyTargets(t)
    if type(t["style"]) == "string" then return end
    local untouched = (t["spacing"] or 3) == 3 and (t["offset"] or 0) == 0
        and (t["width"] or 0) == 0 and (t["height"] or 0) == 0 and not t["arrow"]
    t["style"] = untouched and Cell.defaults.partyTargets["style"] or "custom"
end

--! The palette, grouped the way the settings pane draws it and in the order the colours are
--! consulted: quest wins over kind, kind wins over reaction.
Cell.partyTargetColorGroups = {
    {["heading"] = "Quest", ["keys"] = {"quest"}},
    {["heading"] = "Elite Type", ["keys"] = {"boss", "miniboss", "caster", "melee", "trivial"}},
    {["heading"] = "Reaction", ["keys"] = {"tapped", "hostile", "unfriendly", "neutral", "friendly"}},
}

-------------------------------------------------
-- callbacks
-------------------------------------------------
local function UpdateTools(which)
    if not which or which == "partyTargets" then
        --! straight to the party frame rather than through Cell.Fire("UpdateLayout", ...):
        --! three UpdateLayout listeners ignore `which` and rebuild a preview button on every
        --! fire, and the sliders below fire once per step while being dragged.
        if F.UpdatePartyTargets then F.UpdatePartyTargets() end
    end
end
Cell.RegisterCallback("UpdateTools", "PartyTargets_UpdateTools", UpdateTools)

-------------------------------------------------
-- settings pane
-------------------------------------------------
--! Three ways into the same five numbers, in the order most people need them: a style card
--! (one click, done), dragging in the preview, sliders for an exact value. Everything goes
--! through Apply() and everything is read back by Refresh(), so none of them can drift.
local ptPane, enabledCB, sideLabel, arrowCB
local sideButtons, styleCards, sliders, colorPickers = {}, {}, {}, {}
local HighlightSide, HighlightStyle
local preview
--! forward declarations: CreatePane's closures use them, and a GLOBAL here would be shared
--! with every other utility that names a function the same -- last file loaded wins
local RestoreDefaults, Refresh, RefreshPreview

local MIN_WIDTH, MAX_WIDTH, MIN_HEIGHT, MAX_HEIGHT = 30, 200, 16, 100
local MIN_SPACING, MAX_SPACING, MAX_OFFSET = -50, 100, 60
local DEFAULT_SPACING, ARROW_SPACING = 3, 16
local SNAP = 3 -- how near (in layout units) a drag has to come before it catches

local function GetDB()
    return CellDB["tools"]["partyTargets"]
end

--! The row only exists beside the party frame. Switching it on alone (or in a raid) changes
--! nothing on screen, which reads as broken -- so the page says so, on a line of its own.
local function IsInParty()
    return Cell.vars.groupType == "party"
end

--! The layout whose numbers the page shows. Solo, the active layout is the solo one -- and
--! there is no party frame on screen to look at either, which is what the preview is for --
--! so it goes by the layout this character gets in a party.
local function GetLayout()
    if not IsInParty() then
        local name = Cell.vars.layoutAutoSwitch and Cell.vars.layoutAutoSwitch["party"]
        if name and CellDB["layouts"][name] then return CellDB["layouts"][name] end
    end
    return Cell.vars.currentLayoutTable
end

local SHAPE_KEYS = {"width", "height", "spacing", "offset", "arrow"}

--! The style a set of numbers amounts to in this layout, if any.
local function MatchStyle(layout, db)
    local g = F.GetPartyTargetGeometry(layout, db)
    for _, style in ipairs(Cell.partyTargetStyles) do
        local s = F.GetPartyTargetGeometry(layout, {["side"] = db["side"], ["style"] = style.id})
        local match = true
        for _, key in ipairs(SHAPE_KEYS) do
            if s[key] ~= g[key] then match = false break end
        end
        if match then return style.id end
    end
end

--! One write for a whole gesture: the real row is rebuilt once per Fire.
--! Touching one number of a style writes out all five first, so the other four stay where they
--! were on screen. Numbers that land on a style ARE that style again, and follow the layout.
--! A size equal to the main button's is stored as 0, "follow the main button": that is what
--! matching it means, and it stays matched when the layout's size changes later.
local function Apply(changes)
    local db, layout = GetDB(), GetLayout()
    local shaped = false
    for _, key in ipairs(SHAPE_KEYS) do
        if changes[key] ~= nil then shaped = true end
    end
    if shaped then
        local g = F.GetPartyTargetGeometry(layout)
        for _, key in ipairs(SHAPE_KEYS) do db[key] = g[key] end
        db["style"] = "custom"
    end

    for key, value in pairs(changes) do db[key] = value end

    if shaped then
        local width, height = unpack(layout["main"]["size"])
        if db["width"] == width then db["width"] = 0 end
        if db["height"] == height then db["height"] = 0 end
        db["style"] = MatchStyle(layout, db) or "custom"
    end
    Cell.Fire("UpdateTools", "partyTargets")
    Refresh()
end

-- styles ---------------------------------------------------------------------------------
local function Round(value) return floor(value + 0.5) end

--! the target's rect, x to the right and y up from the member's top left corner
local function TargetRect(g)
    if g.vertical then
        return g.before and -(g.spacing + g.width) or g.mainWidth + g.spacing, g.offset - g.inset
    end
    return g.inset + g.offset, g.before and g.spacing + g.height or -(g.mainHeight + g.spacing)
end

local THUMB_WIDTH, THUMB_HEIGHT = 88, 32

local function CreateStyleCard(parent, style)
    local card = Cell.CreateButton(parent, L[style.label], "accent-hover", {98, 58})
    card.id = style.id
    card.style = style
    card.fs:ClearAllPoints()
    card.fs:SetPoint("BOTTOM", 0, P.Scale(5))

    --! border and fill as two textures per box: a backdrop would need a frame for each, and
    --! frames would take the mouse from the card
    local function Box(layer)
        local box = {}
        box.edge = card:CreateTexture(nil, "ARTWORK", nil, layer)
        box.edge:SetColorTexture(0, 0, 0, 1)
        box.fill = card:CreateTexture(nil, "ARTWORK", nil, layer + 1)
        box.fill:SetPoint("TOPLEFT", box.edge, P.Scale(1), P.Scale(-1))
        box.fill:SetPoint("BOTTOMRIGHT", box.edge, P.Scale(-1), P.Scale(1))
        return box
    end
    card.member, card.target = Box(0), Box(2)

    card.arrow = card:CreateTexture(nil, "ARTWORK", nil, 4)
    card.arrow:SetTexture("Interface\\AddOns\\Cell\\Media\\Icons\\target-arrow.png")
    P.Size(card.arrow, 10, 10)
    card.arrow:Hide()
    return card
end

local function UpdateStyleCard(card, layout)
    local g = F.GetPartyTargetGeometry(layout, {["side"] = GetDB()["side"], ["style"] = card.style.id})
    local x, y = TargetRect(g)

    local left, right = min(0, x), max(g.mainWidth, x + g.width)
    local top, bottom = max(0, y), min(-g.mainHeight, y - g.height)
    local scale = min(THUMB_WIDTH / (right - left), THUMB_HEIGHT / (top - bottom))
    local originX = (98 - (right - left) * scale) / 2 - left * scale
    local originY = -5 - (THUMB_HEIGHT - (top - bottom) * scale) / 2 - top * scale

    local function Place(box, bx, by, w, h)
        box.edge:ClearAllPoints()
        box.edge:SetPoint("TOPLEFT", P.Scale(originX + bx * scale), P.Scale(originY + by * scale))
        P.Size(box.edge, w * scale, h * scale)
    end
    Place(card.member, 0, 0, g.mainWidth, g.mainHeight)
    Place(card.target, x, y, g.width, g.height)
    card.member.fill:SetColorTexture(F.GetClassColor(Cell.vars.playerClass))
    card.target.fill:SetColorTexture(unpack(GetDB()["colors"]["caster"]))

    card.arrow:SetShown(g.arrow)
    if g.arrow then
        card.arrow:ClearAllPoints()
        local half = g.spacing * scale / 2
        if g.vertical then
            card.arrow:SetPoint("CENTER", card.target.edge, g.before and "RIGHT" or "LEFT", g.before and half or -half, 0)
            card.arrow:SetRotation(g.before and math.pi or 0)
        else
            card.arrow:SetPoint("CENTER", card.target.edge, g.before and "BOTTOM" or "TOP", 0, g.before and -half or half)
            card.arrow:SetRotation(g.before and math.pi / 2 or -math.pi / 2)
        end
    end
end

-- preview --------------------------------------------------------------------------------
--! Real unit buttons (the preview template the other tabs use), placed by F.PlacePartyTarget
--! and written on by B.LayoutPartyTargetText -- the functions the party frame itself uses.
--! Only the units are made up: two members, what each is hitting, and how hurt that is.
--! ⚠ "PreviewButton" has to be in the names: that is how the indicators know not to build
--! aura containers on them (Built-in.lua, IsPreviewButton).
local PREVIEW_WIDTH, PREVIEW_HEIGHT, PREVIEW_HINT = 412, 152, 18
local PREVIEW_MARGIN = 8

local function HintHeight()
    return IsInParty() and PREVIEW_HINT or PREVIEW_HINT + 16
end

local function CreatePreviewUnit(name, parent)
    local b = CreateFrame("Button", name, parent, "CellPreviewButtonTemplate")
    b:UnregisterAllEvents()
    for _, script in ipairs({"OnEnter", "OnLeave", "OnShow", "OnHide", "OnUpdate"}) do
        b:SetScript(script, nil)
    end
    b:EnableMouse(false)
    b.widgets.healthBar:SetMinMaxValues(0, 100)
    b.widgets.powerBar:SetMinMaxValues(0, 1)
    b.widgets.powerBar:SetValue(1)
    b:Show()
    return b
end

local function PaintPreviewUnit(b, layout, name, health, r, g, b2, nameR, nameG, nameB)
    local appearance = CellDB["appearance"]
    local target = b.isPartyTarget

    B.UpdateBackdrop(b)
    B.SetOrientation(b, layout["barOrientation"][1], layout["barOrientation"][2])
    B.SetPowerSize(b, target and 0 or layout["main"]["powerSize"])
    B.SetTexture(b, Cell.vars.texture)

    b.widgets.healthBar:SetValue(health)
    local barR, barG, barB, lossR, lossG, lossB = F.GetHealthBarColor(health / 100, false, r, g, b2)
    F.PaintBarFill(b.widgets.healthBar, true, barR, barG, barB, appearance["barAlpha"])
    b.widgets.healthBarLoss:SetVertexColor(lossR, lossG, lossB, appearance["lossAlpha"])
    if not target then
        local powerR, powerG, powerB = F.GetPowerBarColor("player", Cell.vars.playerClass)
        F.PaintBarFill(b.widgets.powerBar, false, powerR, powerG, powerB)
    end

    b.states.name = name
    for _, t in ipairs(layout["indicators"]) do
        local which = t["indicatorName"]
        if which == "nameText" or which == "healthText" then
            local indicator = b.indicators[which]
            indicator:SetFont(unpack(t["font"]))
            P.ClearPoints(indicator)
            P.Point(indicator, t["position"][1], t["position"][2] == "healthBar" and b.widgets.healthArea or b,
                t["position"][3], t["position"][4], t["position"][5])
            if which == "nameText" then
                indicator.width = t["textWidth"]
                indicator:UpdateName()
                if t["color"][1] == "class_color" then
                    indicator:SetColor(nameR, nameG, nameB)
                else
                    indicator:SetColor(unpack(t["color"][2]))
                end
                indicator:SetShown(t["enabled"])
                b._ptNameConfig = t
            else
                indicator:SetFormat(t["format"])
                indicator:SetValue(health, 100, 0, 0)
                indicator:SetColor(nameR, nameG, nameB)
                -- the target row always shows it, whatever the layout says
                indicator:SetShown(target or t["enabled"])
            end
        end
    end
end

local function CreatePreview(parent)
    preview = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Cell.StylizeFrame(preview, {0.06, 0.06, 0.06, 1})
    P.Size(preview, PREVIEW_WIDTH, PREVIEW_HEIGHT)
    preview:SetClipsChildren(true)

    local stage = CreateFrame("Frame", nil, preview)
    stage:SetSize(1, 1)
    preview.stage = stage

    preview.members, preview.targets = {}, {}
    for i = 1, 2 do
        local member = CreatePreviewUnit("CellPartyTargetsPreviewButton"..i, stage)
        local target = CreatePreviewUnit("CellPartyTargetsPreviewButton"..i.."Target", stage)
        target.isPartyTarget = true
        target.isTrimmed = true
        preview.members[i], preview.targets[i] = member, target
    end

    local r, g, b = Cell.GetAccentColorRGB()

    -- the line a drag has caught on
    -- (on a frame of its own: a texture of the stage would be drawn under the buttons)
    local guideFrame = CreateFrame("Frame", nil, stage)
    guideFrame:SetFrameLevel(preview.targets[1]:GetFrameLevel() + 40)
    guideFrame:SetAllPoints()
    local guide = guideFrame:CreateTexture(nil, "OVERLAY")
    guide:SetColorTexture(r, g, b, 1)
    guide:Hide()
    preview.guide = guide

    -- the handles, over the first target only: the second one shows that all rows move alike
    local mover = CreateFrame("Frame", nil, stage, "BackdropTemplate")
    mover:SetAllPoints(preview.targets[1])
    mover:SetFrameLevel(preview.targets[1]:GetFrameLevel() + 30)
    mover:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(1)})
    mover:SetBackdropBorderColor(r, g, b, 1)
    mover:EnableMouse(true)
    preview.mover = mover

    local sizer = CreateFrame("Frame", nil, mover)
    P.Size(sizer, 10, 10)
    sizer:SetFrameLevel(mover:GetFrameLevel() + 1)
    sizer:EnableMouse(true)
    sizer:SetHitRectInsets(-3, -3, -3, -3)
    local sizerTex = sizer:CreateTexture(nil, "ARTWORK")
    sizerTex:SetAllPoints()
    sizerTex:SetColorTexture(r, g, b, 1)
    preview.sizer = sizer

    local function Line()
        local line = preview:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        line:SetPoint("BOTTOMLEFT", P.Scale(6), P.Scale(5))
        line:SetPoint("BOTTOMRIGHT", P.Scale(-6), P.Scale(5))
        return line
    end
    preview.hint, preview.notice = Line(), Line()
    preview.notice:SetText(L["PARTY_TARGETS_NOT_IN_PARTY"])
    preview.notice:SetTextColor(1, 0.82, 0)

    local start
    local function Catch(value, to, caught)
        if abs(value - to) <= SNAP then return to, true end
        return value, caught
    end

    --! Distances are turned into "away from the member" and "along its edge" first, so the
    --! rest does not care which side the target is on or which way the party frame runs.
    local function OnUpdate()
        local x, y = GetCursorPosition()
        local dx, dy = (x - start.x) / start.scale, (y - start.y) / start.scale
        local g = start.g
        local away, along
        if g.vertical then
            away, along = g.before and -dx or dx, dy
        else
            away, along = g.before and dy or -dy, dx
        end

        local changes, line = {}, nil
        if start.moving then
            local spacing = Clamp(Round(g.spacing + away), MIN_SPACING, MAX_SPACING)
            local offset = Clamp(Round(g.offset + along), -MAX_OFFSET, MAX_OFFSET)
            -- flush with either end of the member, or centred on it
            local free = g.vertical and g.mainHeight - g.height or g.mainWidth - g.width
            local first = g.vertical and g.inset or -g.inset
            local last = g.vertical and g.inset - free or free - g.inset
            for _, to in ipairs({{0, "CENTER"}, {first, g.vertical and "TOP" or "LEFT"}, {last, g.vertical and "BOTTOM" or "RIGHT"}}) do
                if abs(offset - to[1]) <= SNAP then
                    offset, line = to[1], to[2]
                    break
                end
            end
            changes["spacing"] = Catch(spacing, DEFAULT_SPACING)
            changes["offset"] = offset
        else
            -- the far corner follows the cursor. The target stays centred while it grows, so
            -- along the edge every unit the corner moves is two units of size
            local width = g.vertical and g.width + away or g.width + along * 2
            local height = g.vertical and g.height - along * 2 or g.height + away
            local caughtWidth, caughtHeight
            width, caughtWidth = Catch(Clamp(Round(width), MIN_WIDTH, max(MAX_WIDTH, g.mainWidth)), g.mainWidth)
            height, caughtHeight = Catch(Clamp(Round(height), MIN_HEIGHT, max(MAX_HEIGHT, g.mainHeight)), g.mainHeight)
            changes["width"], changes["height"] = width, height
            if g.vertical and caughtHeight then
                line = "BOTTOM"
            elseif not g.vertical and caughtWidth then
                line = "RIGHT"
            end
        end

        guide:SetShown(line ~= nil)
        if line then
            guide:ClearAllPoints()
            guide:SetPoint("CENTER", preview.members[1], line)
            if g.vertical then
                guide:SetSize(g.mainWidth * 6, P.Scale(1))
            else
                guide:SetSize(P.Scale(1), g.mainHeight * 6)
            end
        end

        -- only a real step is worth rebuilding the row for
        local db = F.GetPartyTargetGeometry(GetLayout())
        for key, value in pairs(changes) do
            if db[key] ~= value then
                Apply(changes)
                return
            end
        end
    end

    local function Stop()
        if not start then return end
        start = nil
        preview.dragging = nil
        preview:SetScript("OnUpdate", nil)
        guide:Hide()
        RefreshPreview()
    end

    local function Start(moving)
        return function(_, button)
            if button ~= "LeftButton" or not GetDB()["enabled"] then return end
            local x, y = GetCursorPosition()
            start = {
                moving = moving, x = x, y = y, scale = stage:GetEffectiveScale(),
                g = F.GetPartyTargetGeometry(GetLayout()),
            }
            preview.dragging = true
            preview:SetScript("OnUpdate", OnUpdate)
        end
    end

    mover:SetScript("OnMouseDown", Start(true))
    mover:SetScript("OnMouseUp", Stop)
    sizer:SetScript("OnMouseDown", Start(false))
    sizer:SetScript("OnMouseUp", Stop)
    preview:SetScript("OnHide", Stop)
    mover:SetScript("OnEnter", function() SetCursor("Interface/CURSOR/UI-Cursor-Move.blp") end)
    mover:SetScript("OnLeave", function() ResetCursor() end)
    sizer:SetScript("OnEnter", function() SetCursor("Interface/CURSOR/UI-Cursor-SizeRight.blp") end)
    sizer:SetScript("OnLeave", function() ResetCursor() end)
    return preview
end

--! Where the stage sits and how big it is drawn. Laid out around the DEFAULT target, so the
--! members stay put while the sliders move; only a target that would leave the box takes the
--! whole picture along.
--! ⚠ Not while dragging: shifting the stage under a held cursor would feed back into the drag.
local function FitPreview(layout, g)
    local default = F.GetPartyTargetGeometry(layout, {["side"] = GetDB()["side"], ["spacing"] = ARROW_SPACING})
    local stepX = g.vertical and 0 or g.mainWidth + layout["main"]["spacingX"]
    local stepY = g.vertical and -(g.mainHeight + layout["main"]["spacingY"]) or 0
    local boxWidth = PREVIEW_WIDTH - PREVIEW_MARGIN * 2
    local boxHeight = PREVIEW_HEIGHT - HintHeight() - PREVIEW_MARGIN

    local left, right, top, bottom = 0, stepX + g.mainWidth, 0, stepY - g.mainHeight
    local function Include(t)
        local x, y = TargetRect(t)
        left, right = min(left, x), max(right, x + stepX + t.width)
        top, bottom = max(top, y), min(bottom, y + stepY - t.height)
    end
    Include(default)
    local scale = min(1, boxWidth / (right - left), boxHeight / (top - bottom))
    local x, y = TargetRect(g)
    local cx, cy = (left + right) / 2, (top + bottom) / 2
    if max(cx - x, x + stepX + g.width - cx) * scale > boxWidth / 2
        or max(y - cy, cy - (y + stepY - g.height)) * scale > boxHeight / 2 then
        Include(g)
        scale = min(1, boxWidth / (right - left), boxHeight / (top - bottom))
        cx, cy = (left + right) / 2, (top + bottom) / 2
    end

    preview.stage:SetScale(scale)
    preview.members[1]:ClearAllPoints()
    preview.members[1]:SetPoint("TOPLEFT", preview.stage, "CENTER", P.Scale(-cx), P.Scale(-cy))
    preview.members[2]:ClearAllPoints()
    preview.members[2]:SetPoint("TOPLEFT", preview.members[1], "TOPLEFT", P.Scale(stepX), P.Scale(stepY))
    preview.stage:ClearAllPoints()
    preview.stage:SetPoint("CENTER", preview, "CENTER", 0, (HintHeight() - PREVIEW_MARGIN) / 2 / scale)
end

local function PaintPreview(layout, g)
    local playerClass = Cell.vars.playerClass
    local otherClass = playerClass == "DRUID" and "PRIEST" or "DRUID"
    local units = {
        {UnitName("player"), 100, playerClass, "caster", 72},
        {LOCALIZED_CLASS_NAMES_MALE[otherClass], 64, otherClass, "melee", 46},
    }
    for i, unit in ipairs(units) do
        local member, target = preview.members[i], preview.targets[i]
        P.Size(member, g.mainWidth, g.mainHeight)
        local r, gr, b = F.GetClassColor(unit[3])
        PaintPreviewUnit(member, layout, unit[1], unit[2], r, gr, b, r, gr, b)
        r, gr, b = unpack(GetDB()["colors"][unit[4]])
        -- a class-coloured name is green on anything that is not a player
        PaintPreviewUnit(target, layout, L[unit[4]], unit[5], r, gr, b, 0, 1, 0.2)
    end
end

--! `repaint`: the layout, the appearance or a colour may have changed. A drag or a slider
--! only moves things, and swaps no textures on every step.
function RefreshPreview(repaint)
    local db = GetDB()
    local layout = GetLayout()
    local g = F.GetPartyTargetGeometry(layout)
    if repaint then PaintPreview(layout, g) end
    if not preview.dragging then FitPreview(layout, g) end
    for i, target in ipairs(preview.targets) do
        F.PlacePartyTarget(target, preview.members[i], layout)
    end

    -- the corner that moves away from the member
    preview.sizer:ClearAllPoints()
    local corner = (not g.vertical and g.before) and "TOPRIGHT" or (g.vertical and g.before) and "BOTTOMLEFT" or "BOTTOMRIGHT"
    preview.sizer:SetPoint("CENTER", preview.mover, corner)

    preview:SetAlpha(db["enabled"] and 1 or 0.35)
    preview.mover:SetShown(db["enabled"])

    preview.notice:SetShown(not IsInParty())
    preview.hint:ClearAllPoints()
    preview.hint:SetPoint("BOTTOMLEFT", P.Scale(6), P.Scale(HintHeight() - PREVIEW_HINT + 5))
    preview.hint:SetPoint("BOTTOMRIGHT", P.Scale(-6), P.Scale(HintHeight() - PREVIEW_HINT + 5))
    if preview.dragging then
        preview.hint:SetFormattedText("%s %d   %s %d   %s %d   %s %d",
            L["Width"], g.width, L["Height"], g.height, L["Spacing"], g.spacing,
            g.vertical and L["Up/Down"] or L["Left/Right"], g.offset)
        preview.hint:SetTextColor(1, 1, 1)
    elseif g.arrow and g.spacing < F.PARTY_TARGET_ARROW_MIN_GAP then
        preview.hint:SetText(L["PARTY_TARGETS_ARROW_NO_ROOM"])
        preview.hint:SetTextColor(1, 0.82, 0)
    else
        preview.hint:SetText(L["PARTY_TARGETS_DRAG_TIPS"])
        preview.hint:SetTextColor(0.67, 0.67, 0.67)
    end
end

-- pane -----------------------------------------------------------------------------------
local function CreatePane()
    ptPane = Cell.CreateTitledPane(Cell.frames.utilitiesTab, L["Party Targets"], 422, 190)
    ptPane:SetPoint("TOPLEFT", 5, -5)
    ptPane:SetPoint("BOTTOMRIGHT", -5, 5)

    -- enabled, side, arrow ---------------------------------------------------------------
    enabledCB = Cell.CreateCheckButton(ptPane, L["Party Targets"], function(checked)
        Apply({["enabled"] = checked})
    end, L["Party Targets"], L["PARTY_TARGETS_TIPS"])
    P.Point(enabledCB, "TOPLEFT", ptPane, "TOPLEFT", 5, -27)

    sideLabel = ptPane:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
    sideLabel:SetText(L["Side"])
    P.Point(sideLabel, "LEFT", enabledCB, "LEFT", 130, 0)

    for i, side in ipairs({"left", "right"}) do
        local b = Cell.CreateButton(ptPane, " ", "accent-hover", {46, 18}, nil, nil, nil, nil, nil,
            L["Side"], L["PARTY_TARGETS_SIDE_TIPS"])
        b.id = side
        if i == 1 then
            P.Point(b, "LEFT", sideLabel, "RIGHT", 6, 0)
        else
            P.Point(b, "LEFT", sideButtons[1], "RIGHT", -1, 0)
        end
        sideButtons[i] = b
    end
    HighlightSide = Cell.CreateButtonGroup(sideButtons, function(side) Apply({["side"] = side}) end)

    arrowCB = Cell.CreateCheckButton(ptPane, L["Arrow"], function(checked)
        local changes = {["arrow"] = checked}
        -- make room for it, rather than switching on something that cannot be seen
        if checked and F.GetPartyTargetGeometry(GetLayout()).spacing < ARROW_SPACING then changes["spacing"] = ARROW_SPACING end
        Apply(changes)
    end, L["Arrow"], L["PARTY_TARGETS_ARROW_TIPS"])
    P.Point(arrowCB, "LEFT", sideButtons[2], "RIGHT", 20, 0)

    -- preview ----------------------------------------------------------------------------
    P.Point(CreatePreview(ptPane), "TOPLEFT", enabledCB, "BOTTOMLEFT", 0, -9)

    -- styles -----------------------------------------------------------------------------
    local styles = Cell.partyTargetStyles
    for i, style in ipairs(styles) do
        local card = CreateStyleCard(ptPane, style)
        if i == 1 then
            P.Point(card, "TOPLEFT", preview, "BOTTOMLEFT", 0, -7)
        else
            P.Point(card, "TOPLEFT", styleCards[i - 1], "TOPRIGHT", (PREVIEW_WIDTH - 98 * #styles) / (#styles - 1), 0)
        end
        styleCards[i] = card
    end
    HighlightStyle = Cell.CreateButtonGroup(styleCards, function(_, card)
        Apply({["style"] = card.style.id})
    end, function(_, card)
        card:SetBackdropBorderColor(Cell.GetAccentColorRGB())
    end, function(_, card)
        card:SetBackdropBorderColor(0, 0, 0, 1)
    end)

    -- sliders ----------------------------------------------------------------------------
    for i, t in ipairs({
        {"width", L["Width"], MIN_WIDTH, MAX_WIDTH},
        {"height", L["Height"], MIN_HEIGHT, MAX_HEIGHT},
        {"spacing", L["Spacing"], MIN_SPACING, MAX_SPACING},
        {"offset", L["Up/Down"], -MAX_OFFSET, MAX_OFFSET},
    }) do
        local key = t[1]
        local slider = Cell.CreateSlider(t[2], ptPane, t[3], t[4], 88, 1, function(value)
            Apply({[key] = value})
        end)
        P.Point(slider, "TOPLEFT", styleCards[1], "BOTTOMLEFT", (i - 1) * 108, -25)
        -- four in a row leaves 88 each: the stock 48 wide box would sit on the two end labels
        P.ClearPoints(slider.currentEditBox)
        P.Width(slider.currentEditBox, 34)
        P.Point(slider.currentEditBox, "TOPLEFT", slider, "BOTTOMLEFT", 27, -1)
        sliders[key] = slider
    end

    -- colours ----------------------------------------------------------------------------
    --! One row per group, headed by the group's name. Five to a row at 80pt: the widest
    --! label in any group is three characters, so the last swatch still lands inside the
    --! pane. Widen a label and check this before shipping -- there is no wrapping, the
    --! fifth one just walks off the edge.
    local anchor, yOffset = sliders["width"], -42
    for _, group in ipairs(Cell.partyTargetColorGroups) do
        local text = ptPane:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
        text:SetText(L[group["heading"]])
        P.Point(text, "TOPLEFT", anchor, "TOPLEFT", 0, yOffset)

        for i, key in ipairs(group["keys"]) do
            local cp = Cell.CreateColorPicker(ptPane, L[key], false, function(r, g, b)
                local c = GetDB()["colors"][key]
                c[1], c[2], c[3] = r, g, b
                --! not Apply(): the table is edited in place, so there is nothing to assign
                Cell.Fire("UpdateTools", "partyTargets")
                for _, card in ipairs(styleCards) do UpdateStyleCard(card, GetLayout()) end
                RefreshPreview(true)
            end)
            colorPickers[key] = cp
            P.Point(cp, "TOPLEFT", text, "BOTTOMLEFT", (i - 1) * 80, -4)
        end

        anchor, yOffset = text, -42
    end

    -- restore defaults -------------------------------------------------------------------
    local tips = ptPane:CreateFontString(nil, "OVERLAY", "CELL_FONT_WIDGET")
    tips:SetText("|cffababab" .. L["PARTY_TARGETS_PANE_TIPS"])
    tips:SetPoint("BOTTOMLEFT")
    tips:SetPoint("BOTTOMRIGHT")
    tips:SetJustifyH("LEFT")
    tips:SetSpacing(2)

    --! no confirmation popup, unlike the click-casting hints pane: there are a few cosmetic
    --! numbers behind this button and nothing hand-typed, so a popup would cost more than
    --! the mistake it is guarding against
    local resetBtn = Cell.CreateButton(ptPane, L["Restore Defaults"], "red-hover", {110, 20})
    P.Point(resetBtn, "BOTTOMRIGHT", tips, "TOPRIGHT", 0, 4)
    resetBtn:SetScript("OnClick", function()
        RestoreDefaults()
    end)
end

function Refresh(repaint)
    local db = GetDB()
    local layout = GetLayout()
    local g = F.GetPartyTargetGeometry(layout)
    local enabled = db["enabled"]

    enabledCB:SetChecked(enabled)
    arrowCB:SetChecked(g.arrow)

    -- named after where the target ends up, which turns with the party frame
    --! L["LEFT"] / L["RIGHT"], not L["Left"] / L["Right"]: on zhCN the latter pair is
    --! translated as the MOUSE buttons ("左键" / "右键"), not as directions
    sideButtons[1]:SetText(g.vertical and L["LEFT"] or L["TOP"])
    sideButtons[2]:SetText(g.vertical and L["RIGHT"] or L["BOTTOM"])
    -- nothing is lit while the tool is off: a bright choice on a dead page reads as live
    HighlightSide(enabled and db["side"])

    for _, card in ipairs(styleCards) do
        UpdateStyleCard(card, layout)
        card:SetAlpha(enabled and 1 or 0.4)
    end
    HighlightStyle(enabled and MatchStyle(layout, db))

    -- a main button outside the usual range still has to be reachable
    sliders["width"]:UpdateMinMaxValues(min(MIN_WIDTH, g.mainWidth), max(MAX_WIDTH, g.mainWidth))
    sliders["height"]:UpdateMinMaxValues(min(MIN_HEIGHT, g.mainHeight), max(MAX_HEIGHT, g.mainHeight))
    sliders["width"]:SetValue(g.width)
    sliders["height"]:SetValue(g.height)
    sliders["spacing"]:SetValue(g.spacing)
    sliders["offset"]:SetLabel(g.vertical and L["Up/Down"] or L["Left/Right"])
    sliders["offset"]:SetValue(g.offset)

    for key, cp in pairs(colorPickers) do
        cp:SetColor(db["colors"][key])
        cp:SetEnabled(enabled)
    end
    Cell.SetEnabled(enabled, sideLabel, arrowCB, unpack(sideButtons))
    Cell.SetEnabled(enabled, unpack(styleCards))
    for _, slider in pairs(sliders) do slider:SetEnabled(enabled) end

    RefreshPreview(repaint)
end

--! Everything except `enabled`. The master switch is not part of "how it looks", and a reset
--! that makes the buttons disappear reads as a bug rather than as a reset.
function RestoreDefaults()
    local t = GetDB()
    local enabled = t["enabled"]

    wipe(t)
    for key, value in pairs(Cell.defaults.partyTargets) do
        t[key] = type(value) == "table" and F.Copy(value) or value
    end
    t["enabled"] = enabled

    Cell.Fire("UpdateTools", "partyTargets")
    Refresh(true)
end

local init
local function ShowUtilitySettings(which)
    if which == "partyTargets" then
        if not init then
            init = true
            CreatePane()
        end

        Refresh(true)
        ptPane:Show()

    elseif init then
        ptPane:Hide()
    end
end
Cell.RegisterCallback("ShowUtilitySettings", "PartyTargets_ShowUtilitySettings", ShowUtilitySettings)

-- joining a party (or switching the layout) with the page open changes what it is about
Cell.RegisterCallback("UpdateLayout", "PartyTargets_UpdateLayout", function()
    if ptPane and ptPane:IsVisible() and not preview.dragging then Refresh(true) end
end)
