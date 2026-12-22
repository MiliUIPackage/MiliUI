local _, Cell = ...
local L = Cell.L
---@type CellFuncs
local F = Cell.funcs
---@class CellIndicatorFuncs
local I = Cell.iFuncs
---@type CellAnimations
local A = Cell.animations
---@type PixelPerfectFuncs
local P = Cell.pixelPerfectFuncs

local LCG = Cell.MiliUIGlow
local LibTranslit = LibStub("LibTranslit-1.0")

local function noop() end

-------------------------------------------------
-- shared functions
-------------------------------------------------
function I.Cooldowns_SetSize(self, width, height)
    self.width = width
    self.height = height

    for i = 1, #self do
        self[i]:SetSize(width, height)
    end

    self:UpdateSize()
end

function I.Cooldowns_UpdateSize(self, iconsShown)
    if not (self.width and self.height and self.orientation) then return end -- not init

    if iconsShown then -- call from I.UnitButton_UpdateBuffs or preview
        for i = iconsShown + 1, #self do
            self[i]:Hide()
        end
        if iconsShown ~= 0 then
            if self.orientation == "horizontal" then
                self:_SetSize(self.width*iconsShown-P.Scale(iconsShown-1), self.height)
            else
                self:_SetSize(self.width, self.height*iconsShown-P.Scale(iconsShown-1))
            end
        end
    else
        for i = 1, #self do
            if self[i]:IsShown() then
                if self.orientation == "horizontal" then
                    self:_SetSize(self.width*i-P.Scale(i-1), self.height)
                else
                    self:_SetSize(self.width, self.height*i-P.Scale(i-1))
                end
            end
        end
    end
end

function I.Cooldowns_UpdateSize_WithSpacing(self, iconsShown)
    if not (self.width and self.height and self.orientation) then return end -- not init

    if iconsShown then -- call from I.UnitButton_UpdateBuffs or preview
        for i = iconsShown + 1, #self do
            self[i]:Hide()
        end
        if iconsShown ~= 0 then
            if self.orientation == "horizontal" then
                self:_SetSize(self.width * iconsShown + P.Scale(iconsShown - 1), self.height)
            else
                self:_SetSize(self.width, self.height * iconsShown + P.Scale(iconsShown - 1))
            end
        end
    else
        for i = 1, #self do
            if self[i]:IsShown() then
                if self.orientation == "horizontal" then
                    self:_SetSize(self.width * i + P.Scale(i - 1), self.height)
                else
                    self:_SetSize(self.width, self.height * i + P.Scale(i - 1))
                end
            end
        end
    end
end

function I.Cooldowns_SetBorder(self, border)
    for i = 1, #self do
        self[i]:SetBorder(border)
    end
end

function I.Cooldowns_SetFont(self, ...)
    for i = 1, #self do
        self[i]:SetFont(...)
    end
end

function I.Cooldowns_ShowDuration(self, show)
    for i = 1, #self do
        self[i]:ShowDuration(show)
    end
end

function I.Cooldowns_ShowAnimation(self, show)
    for i = 1, #self do
        self[i]:ShowAnimation(show)
    end
end

function I.Cooldowns_SetBorderColor(self, borderColor)
    for i = 1, #self do
        self[i]:SetBorderColor(borderColor)
    end
end

function I.Cooldowns_UpdatePixelPerfect(self)
    P.Repoint(self)
    for i = 1, #self do
        self[i]:UpdatePixelPerfect()
    end
end

function I.Cooldowns_SetOrientation(self, orientation)
    orientation = I.SafeOrientation(orientation)
    local point1, point2, x, y

    if orientation == "left-to-right" then
        point1 = "TOPLEFT"
        point2 = "TOPRIGHT"
        self.orientation = "horizontal"
        x = -1
        y = 0
    elseif orientation == "right-to-left" then
        point1 = "TOPRIGHT"
        point2 = "TOPLEFT"
        self.orientation = "horizontal"
        x = 1
        y = 0
    elseif orientation == "top-to-bottom" then
        point1 = "TOPLEFT"
        point2 = "BOTTOMLEFT"
        self.orientation = "vertical"
        x = 0
        y = 1
    elseif orientation == "bottom-to-top" then
        point1 = "BOTTOMLEFT"
        point2 = "TOPLEFT"
        self.orientation = "vertical"
        x = 0
        y = -1
    end

    for i = 1, #self do
        P.ClearPoints(self[i])
        if i == 1 then
            P.Point(self[i], point1)
        else
            P.Point(self[i], point1, self[i-1], point2, x, y)
        end
    end

    self:UpdateSize()
end

function I.Cooldowns_SetOrientation_WithSpacing(self, orientation)
    orientation = I.SafeOrientation(orientation)
    local point1, point2, x, y

    if orientation == "left-to-right" then
        point1 = "TOPLEFT"
        point2 = "TOPRIGHT"
        self.orientation = "horizontal"
        x = 1
        y = 0
    elseif orientation == "right-to-left" then
        point1 = "TOPRIGHT"
        point2 = "TOPLEFT"
        self.orientation = "horizontal"
        x = -1
        y = 0
    elseif orientation == "top-to-bottom" then
        point1 = "TOPLEFT"
        point2 = "BOTTOMLEFT"
        self.orientation = "vertical"
        x = 0
        y = -1
    elseif orientation == "bottom-to-top" then
        point1 = "BOTTOMLEFT"
        point2 = "TOPLEFT"
        self.orientation = "vertical"
        x = 0
        y = 1
    end

    for i = 1, #self do
        P.ClearPoints(self[i])
        if i == 1 then
            P.Point(self[i], point1)
        else
            P.Point(self[i], point1, self[i-1], point2, x, y)
        end
    end

    self:UpdateSize()
end

-------------------------------------------------
-- CreateDefensiveCooldowns
-------------------------------------------------
-------------------------------------------------
-- Container-backed indicators are driven from UnitButton_UpdateAuras (SetContainerUnit).
-- Registering them per button keeps that hot path from walking every indicator.
-------------------------------------------------
-- The built-in indicators no longer build a legacy icon pool at all. Custom indicators
-- still do -- I.CreateAura_Icons is shared with the effect types (colour/glow/bar/...)
-- that genuinely need the manual path -- so for the icon types an AuraContainer takes over,
-- throw the pool away here instead. Those frames live on widgets.indicatorFrame, BELOW the
-- container, so anything that showed one painted a second layer under the real icons.
-- maxNum = 0 makes every Icons_* loop a no-op afterwards.
function I.DiscardFallbackIcons(indicator)
    if not indicator then return end
    for i = 1, (indicator.maxNum or #indicator) do
        local f = indicator[i]
        if type(f) == "table" and f.Hide and f.SetParent then
            f:Hide()
            f:ClearAllPoints()
            f:SetParent(nil)
        end
        indicator[i] = nil
    end
    indicator.maxNum = 0
end

function I.RegisterContainerIndicator(parent, indicator)
    parent._containerIndicators = parent._containerIndicators or {}
    tinsert(parent._containerIndicators, indicator)

    -- SetEnabled only registers aura events while the container is VISIBLE, so every
    -- container has to re-assert when its button shows.
    --
    -- ⚠ ONE hook per button, ever, and it walks the registry instead of capturing an
    -- indicator. Hooking from each attach site looked equivalent but was not: CUSTOM
    -- indicators are destroyed and rebuilt on every layout apply, and HookScript cannot
    -- unhook -- so that path added a fresh closure holding a now-dead indicator on every
    -- single apply, forever. The built-ins happened to be safe only because they are
    -- created once.
    if not parent._containerOnShowHooked then
        parent._containerOnShowHooked = true
        parent:HookScript("OnShow", function(self)
            for _, ind in next, (self._containerIndicators or {}) do
                if ind.container then ind.container:ReassertEnable() end
                if ind.highlightContainer then ind.highlightContainer:ReassertEnable() end
            end
        end)
    end
end

-- Custom indicators are created/removed on the fly (layout switch, user edit). Their
-- container is parented to the BUTTON, so dropping the indicator alone would leave a live
-- container rendering ghost icons -- tear it down explicitly.
function I.UnregisterContainerIndicator(parent, indicator)
    if not indicator then return end
    if indicator.container then
        indicator.container:Destroy()
        indicator.container = nil
    end
    local list = parent._containerIndicators
    if list then
        for i = #list, 1, -1 do
            if list[i] == indicator then table.remove(list, i) end
        end
    end
end

-------------------------------------------------
-- AuraContainer backing for BUFF indicators (12.1 "Route A")
-- Friendly-unit BUFFS may still be filtered by spell ID (the 12.1 ban covers debuffs on
-- friendly units only), so Cell's curated + custom lists carry over as
-- candidateFilters.includeSpellIDs. Blizzard drives the buttons, so these keep updating
-- in combat -- the manual aura scan cannot, because auras are secret there.
-- getSpellIDs(t) returns the numeric-keyed set for the indicator's current config.
-------------------------------------------------
-- Preview buttons (CellIndicatorsPreviewButton and friends) are mock frames that never get
-- a unit, so an AuraContainer on one renders nothing at all -- the preview would be blank.
-- They keep the legacy icon pool instead: on a preview button that pool IS the preview.
-- Real unit buttons get the container and never build a pool.
local function IsPreviewButton(frame)
    local name = frame and frame.GetName and frame:GetName()
    return name ~= nil and name:find("PreviewButton", 1, true) ~= nil
end

-- ⚠ Resolved at CALL time, never at file scope: this file loads before AuraDisplay.lua
-- (Cell.toc), so Cell.AuraDisplay is still nil here. A file-scope copy would be an empty
-- table forever and every effect indicator would silently fall through to the icon path.
local function IsEffectStyle(style)
    local AD = Cell.AuraDisplay
    local set = AD and AD.EFFECT_SLOT_STYLES
    return style ~= nil and set ~= nil and set[style] == true
end

-- The unit's class colour as an {r,g,b,a} array. F.GetClassColor desecrets and falls back to
-- white on its own, so this is safe on a teammate whose identity is restricted.
local function ClassColorFor(parent)
    local cls = parent and parent.states and parent.states.class
    local r, g, b = F.GetClassColor(cls)
    return { r, g, b, 1 }
end

-- EFFECT SLOT anchoring. These styles are not a row of icons -- they ARE the frame they
-- cover -- so the container's holder is stretched over whatever the indicator is meant to
-- tint, and the whole chain (holder -> AuraContainer -> slot button -> our texture) rides
-- along. Returns true when it placed the frame; false = use the ordinary position/size path.
local function AnchorEffectFrame(cfr, parent, style, t)
    if style == "color" then
        -- mirrors Color_SetAnchor: the four things a colour indicator can cover
        local anchorTo = t["anchor"]
        local w = parent.widgets
        local target
        if anchorTo == "healthbar-current" then
            target = w and w.healthBar and w.healthBar:GetStatusBarTexture()
        elseif anchorTo == "healthbar-loss" then
            target = w and w.healthBarLoss
        elseif anchorTo == "healthbar-entire" then
            target = w and w.healthBar
        end
        cfr:ClearAllPoints()
        if target then
            cfr:SetAllPoints(target)
        else -- "unitbutton" (and any unknown value): the button inside its own border
            cfr:SetPoint("TOPLEFT", parent, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
            cfr:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
        end
        return true
    elseif style == "border" then
        cfr:ClearAllPoints()
        cfr:SetPoint("TOPLEFT", parent, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        cfr:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
        return true
    end
    return false -- rect / texture are ordinary positioned boxes
end

-- Per-spell colours for the effect styles whose colour belongs to the SPELL rather than to
-- the indicator (border, bars). The layout stores those lists as {spellID, {r,g,b,a}} rows;
-- AuraDisplay turns the result into one single-spell slot (border) or row (bars) each.
-- Second return: the spell IDs in LIST order, for bars, where the rows' order is visible
-- and the options page promises "priority decreases from top to bottom".
local function EffectSpellColors(t)
    local out, order = nil, {}
    for _, row in ipairs(t["auras"] or {}) do
        if type(row) == "table" and type(row[1]) == "number" and type(row[2]) == "table" then
            out = out or {}
            out[row[1]] = row[2]
            order[#order + 1] = row[1]
        end
    end
    return out, order
end

-- The icon grid the preview draws (Icons_SetOrientation): per-line wrap, the X/Y gaps and
-- the anchor corner the row grows away from. Only the custom icons type has numPerLine and
-- spacing settings; the rest send `false` and keep AuraDisplay's defaults.
-- ⚠ `false`, never nil, for anything absent: SetOptions only walks the keys that are
-- present, so a nil would leave the previous value standing.
local function GridOpts(opts, t)
    local sp, pos = t.spacing, t.position
    opts.numPerLine = type(t.numPerLine) == "number" and t.numPerLine or false
    opts.spacingX = type(sp) == "table" and type(sp[1]) == "number" and sp[1] or false
    opts.spacingY = type(sp) == "table" and type(sp[2]) == "number" and sp[2] or false
    opts.anchor = type(pos) == "table" and type(pos[1]) == "string" and pos[1] or false
end

-- The 邊框顏色 option. A fixed colour also drops the dispel-school tint, and that tint is a
-- bind made while the button is being styled -- so fixedRing is the structural half (a
-- rebuild) and borderColor the cosmetic half (a restyle, cheap while the picker drags).
local function RingOpts(opts, t, fallback)
    local fixed = I.GetFixedBorderColor(t.borderColor)
    opts.fixedRing = fixed and true or false
    opts.borderColor = fixed and { fixed[1], fixed[2] or 0, fixed[3] or 0, 1 } or fallback or false
end

-- useConfigColor: take the ring colour from the indicator's own 顏色 setting instead of
-- the default green. Only custom indicators have such a setting; the three built-in
-- cooldown rows keep the default.
-- fix from MiliUI: 永恆（WoW Forever）的法術每一階各有 spellID、容器只認 ID —— 把玩家法術書裡同名各階
-- 補進集合（F.ExpandSpellRanks，Utils.lua 的永恆區塊；學到新的一階時那邊會重推指示器）。
-- 正式服原表回傳，不複製。
local function ExpandRanks(ids)
    if Cell.isForever and F.ExpandSpellRanks then
        return F.ExpandSpellRanks(ids)
    end
    return ids
end

local function AttachBuffContainer(parent, indicator, getSpellIDs, defaultNum, useConfigColor, customStyle)
    if IsPreviewButton(parent) then return end
    if not (Cell.AuraDisplay and Cell.AuraDisplay.IsSupported()) then return end

    local container = Cell.AuraDisplay.Create(parent, {
        mode = "buff",
        num = defaultNum or 2,
        -- 1.5 matches I.CreateAura_BorderIcon, which is what the preview button draws
        border = 1.5,
        -- "block"/"text" for effect-type custom buff indicators; nil = the default icon look
        customStyle = customStyle,
        -- fix from MiliUI: the same value ConfigureContainer sends for "any caster", so its
        -- first push is not a nil -> "anyone" change (that would count as structural and
        -- rebuild every buff row once at login)
        castBy = "anyone",
    })
    if not container then return end

    indicator.container = container
    -- The container's frame is parented to the BUTTON, not to this indicator, so the
    -- indicator frame is no longer part of the display at all. Keep it hidden: the
    -- single-icon custom types (CreateAura_BarIcon) carry their own artwork, and showing
    -- an empty one paints a blank icon next to the real container icon.
    indicator:Hide()

    function indicator:ConfigureContainer(t)
        if not self.container then return end
        -- ⚠ Anchor the container's frame to the BUTTON, never to the indicator frame:
        -- Cooldowns_SetSize only records width/height, so the indicator frame stays
        -- rect-less while its (now unused) fallback icons are hidden -- and children of a
        -- rect-less frame never render, even though IsVisible() reports true.
        local cfr = self.container:GetFrame()
        -- colour / border stretch over the health bar or the whole button; rect / texture
        -- are ordinary boxes and fall through to position + size like every icon display.
        if not AnchorEffectFrame(cfr, parent, customStyle, t) then
            local pos = t.position
            local rel = (pos and pos[2] == "healthBar" and parent.widgets and (parent.widgets.healthArea or parent.widgets.healthBar))
                or parent
            cfr:ClearAllPoints()
            if pos then
                cfr:SetPoint(pos[1], rel, pos[3], pos[4], pos[5])
            else
                cfr:SetPoint("CENTER", parent, "CENTER", 0, 0)
            end
            cfr:SetSize((t.size and t.size[1]) or 20, (t.size and t.size[2]) or 20)
        end

        local opts = {
            spellIDs = ExpandRanks(getSpellIDs(t)),
            showDuration = t.showDuration,
            showStack = t.showStack,
            -- cooldown animation: "clock" / "vertical" / "none" (see StyleButton).
            -- Both carried through as-is so nil stays nil -- AuraDisplay falls back to
            -- the old showAnimation boolean for layouts saved before the style existed.
            animationStyle = t.animationStyle,
            showAnimation = t.showAnimation,
            -- fix from MiliUI: 施法者（我／其他人／任何人）整個送過去，而且永遠有值——
            -- SetOptions 用 pairs 合併，送 nil 的鍵根本不會被走到，舊值就留在 config 裡
            -- （以前的 onlyMine = nil 就是這樣：從「我」切走之後容器還是只看我的，要重載才放開）。
            castBy = t.castBy or "anyone",
            orientation = t.orientation,
        }
        -- glow (發光): the style goes over as-is minus the colour (structural -- fresh
        -- textures need the initializeFrame window), the colour on its own (cosmetic -- a
        -- colour drag repaints, no rebuild). Sent as false when off, never left out: an
        -- absent key would keep the last glow (same lesson as durationColors below).
        -- Glow timing (every indicator with a 發光 section; a layout the options page has not
        -- normalised yet may have no key): "none" = no glow at all. A layout without the key reads the old "None" glow type as
        -- "none" -- the same rule the options page normalises with and Base.lua's manual path.
        local g = t.glowOptions
        local timing = t.glowTiming
        if timing ~= "aura" and timing ~= "pandemic" and timing ~= "none" then
            timing = (type(g) == "table" and g[1] == "None") and "none" or "aura"
        end
        if timing ~= "none" and type(g) == "table" and type(g[1]) == "string" and g[1] ~= "None" then
            opts.glowStyle = { g[1], g[3], g[4], g[5], g[6] }
            opts.glowColor = g[2]
        else
            opts.glowStyle = false
            opts.glowColor = false
        end
        -- when it glows: structural -- the two timings hand the engine different things
        -- (AddAuraShownAnimation vs AddPandemicRegion), so a change is fresh buttons. Not in
        -- COSMETIC_KEYS.
        opts.glowTiming = timing
        -- icon rows only: an effect frame is positioned by AnchorEffectFrame / its own size,
        -- and handing it an anchor corner would move a single block by the size mismatch.
        -- bars is a row grid like icons (one row per spell), so it takes the grid too.
        if not customStyle or customStyle == "bars" then GridOpts(opts, t) end
        -- fix from MiliUI: icons, "sort by spell list order" -- the list itself goes over and
        -- the display declares one group per spell in that order (AuraDisplay's BuildRecords).
        -- false when off, never nil (SetOptions only walks the keys it is given).
        opts.spellOrder = false
        if not customStyle and t.type == "icons" and t.listOrder then
            local order = {}
            for _, id in ipairs(t.auras or {}) do
                if type(id) == "number" and id > 0 then order[#order + 1] = id end
            end
            if #order > 0 then opts.spellOrder = order end
        end
        -- EFFECT SLOTS (colour/border/rect/texture): the visual is built from the
        -- indicator's own settings, and everything Lua-timed is dropped -- the fade-out and
        -- colour's change-over-time all needed a countdown that is now secret. (rect is the
        -- exception: its Pandemic fill and its two colour bands are timed by the ENGINE, see
        -- below.)
        -- (Fonts fall through to the icon/block branch below: rect stores t.font in the same
        -- {stackFont, durationFont} shape.)
        -- (bars is not a slot style -- it is a flow of one-row groups -- but its colours
        -- are built the same way: per spell, like border's.)
        if IsEffectStyle(customStyle) or customStyle == "bars" then
            -- only the colour style has a live, unit-derived tint; everything else is baked
            -- at style time, so SetContainerUnit can skip the lookup entirely
            self._effWantsClassColor = customStyle == "color"
                and type(t["colors"]) == "table" and t["colors"][1] == "class-color"
            opts.effectColors = t["colors"]
            opts.effectThickness = t["thickness"]
            opts.effectTexture = t["texture"]
            if customStyle == "border" or customStyle == "bars" then
                -- the colour is per SPELL, so the display splits into one slot (border) /
                -- one row (bars) per spell. bars also sends the list order: its rows are
                -- declared in it (border's slots overlap, so order means nothing there).
                local perSpell, order = EffectSpellColors(t)
                opts.effectSpellColors = perSpell
                opts.effectSpellOrder = customStyle == "bars" and order or false
                -- the fallback when the list is over the split cap: the first row's colour
                local first = t["auras"] and t["auras"][1]
                opts.effectColors = (type(first) == "table" and first[2]) or t["colors"]
            end
            if customStyle == "rect" or customStyle == "bar" then
                -- rect and bar keep their number and stack (Blizzard renders both blind),
                -- and both get the two colour bands below. The Pandemic fill is rect's
                -- alone: a bar has no pandemicColor setting, so the key stays off for it.
                -- Pandemic fill: the one time-based colour a rect can still have, because the
                -- ENGINE decides when to show it (AddPandemicRegion). The switch is structural
                -- (the region is handed over in the initializeFrame window, so turning it on
                -- or off needs fresh buttons); the colour is cosmetic (a repaint of our own
                -- texture). Absent = off.
                local pc = t["pandemicColor"]
                opts.pandemicOn = type(pc) == "table" and pc[1] == true
                opts.pandemicColor = type(pc) == "table" and pc[2] or nil
                -- The two colour bands, colors[2] = {en, fraction, col} ("remaining < N% of
                -- the duration") and colors[3] = {en, seconds, col} ("remaining < N sec") --
                -- the same two slots in rect's and bar's colours tables.
                -- Each becomes a companion slot whose fill is a |T escape the ENGINE picks
                -- against the secret remaining time (AuraDisplay's BuildBandSlot). A band that
                -- is off is not sent at all.
                -- ⚠ Structural, NOT a cosmetic key: the threshold and the colour are baked
                -- into a formatter that is frozen once bound, so any change needs fresh
                -- buttons -- the table's signature changing is exactly the rebuild wanted.
                -- Both off = false, never nil (SetOptions only walks the keys it is given).
                -- fix from MiliUI (2026-12-11): each type is a LIST now (F.GetTimeBands; a bar or an
                -- old table still reads as one band per slot), and all bands of one type
                -- share ONE companion slot -- one colour curve with a step per threshold.
                local pct, sec = F.GetTimeBands(t["colors"], 2, 3)
                opts.effectBands = (#pct > 0 or #sec > 0) and { pct = pct, sec = sec } or false
            elseif customStyle ~= "bars" then
                -- a fill or a ring has nowhere to put a number. bars keeps its number and
                -- stack at the fonts' own anchors, like bar -- no bands and no Pandemic fill
                -- (it has no colours table), so nothing else to send.
                opts.showDuration = false
                opts.showStack = false
            end
        end
        -- a text-style indicator with no explicit duration toggle still shows its countdown
        -- (a text indicator that renders nothing is useless); an explicit false is respected.
        if customStyle == "text" and opts.showDuration == nil then
            opts.showDuration = true
        end
        if customStyle == "text" then
            -- text's settings have DIFFERENT shapes from the icon/block keys: a single FLAT
            -- font {name,size,outline,shadow} (NOT {stackFont,durationFont} -- reading
            -- t.font[2] fed ApplyFont a bare size number, the number rendered with a broken
            -- font = invisible, which is why a text indicator showed nothing); the base colour
            -- lives in colors[1] (not t.color); stack is {show,circled}. Threshold colours
            -- can't work (secret remaining time) -- only the base is carried.
            -- ⚠ ONLY the duration number carries the text's flat font. The duration path is
            -- forceCenter (reads font[1..4] + a hardcoded CENTER anchor) so a flat
            -- {name,size,outline,shadow} works. The STACK path is NON-forceCenter and
            -- re-anchors from font[5..7], which a flat text font lacks -> SetPoint(nil) THREW
            -- every style pass, aborting BindDurStack BEFORE SetDurationText -> the number
            -- never bound = the "text invisible" bug. Leave stackFont unset so ApplyFont bails;
            -- an enabled stack then just uses the default CELL_FONT_STATUS at its corner.
            if type(t.font) == "table" then
                opts.durationFont = t.font
            end
            opts.showStack = (t.stack and t.stack[1]) and true or false
        else
            -- icon / block: font is {stackFont, durationFont}
            if t.font then
                opts.stackFont = t.font[1]
                opts.durationFont = t.font[2]
            end
            -- icon only: single per-aura colour (block's colour comes from t.colors below).
            -- Typed check: the colour-per-aura types store colours inside t.auras, so t.color
            -- is then something else entirely.
            if not customStyle then
                local configColor
                if useConfigColor and type(t.color) == "table" and type(t.color[1]) == "number" then
                    configColor = { t.color[1], t.color[2] or 0, t.color[3] or 0, 1 }
                end
                RingOpts(opts, t, configColor)
            end
        end
        -- ⚠ block's raw colours table is NOT rect's layout: it prepends a "Color By" slot, so
        -- it is [1]="duration"/"stack", [2]=fill, [3]={en,frac,col}, [4]={en,sec,col},
        -- [5]=border (rect: [1]=fill, [2]/[3] bands, [4]=border).
        -- BLOCK fill = blockColors Normal (colors[2]); its countdown colour-by-time is the
        -- unified durationColor now (handled below), not the old colours-table thresholds.
        -- TEXT uses durationColor only -- with the option OFF the text stays plain white.
        -- BLOCK also gets rect's other two engine-driven time layers (see the rect branch
        -- above): the Pandemic fill and the two remaining-time colour bands, plus its border
        -- (colors[5]). Same key rules as rect: pandemicOn / effectBands are structural,
        -- pandemicColor / blockBorderColor cosmetic; a band that is off is not sent, both off
        -- = false.
        if customStyle == "block" and type(t.colors) == "table" then
            local c = t.colors
            opts.borderColor = type(c[2]) == "table" and c[2] or nil        -- the fill (old key name)
            opts.blockBorderColor = type(c[5]) == "table" and c[5] or nil
            local pc = t["pandemicColor"]
            opts.pandemicOn = type(pc) == "table" and pc[1] == true
            opts.pandemicColor = type(pc) == "table" and pc[2] or nil
            -- Bands only in "colour by duration" mode: in "stack" mode [3]/[4] are STACK
            -- thresholds, and reading them as a fraction / seconds would light the wrong band.
            -- (Colour-by-stack cannot exist here at all: the stack count is secret and
            -- SetApplicationCount takes no formatter -- see BindDurStack. The settings page
            -- normalises a buff block saved in stack mode back to duration.)
            opts.effectBands = false
            if c[1] == "duration" then
                local pct, sec = F.GetTimeBands(c, 3, 4)
                opts.effectBands = (#pct > 0 or #sec > 0) and { pct = pct, sec = sec } or false
            end
        end
        -- unified durationColor { en, base, {en,sec,col}, {en,sec,col} }: takes precedence and is
        -- the countdown-colour source for icon / defensive types (no per-type colours table).
        if type(t.durationColor) == "table" and t.durationColor[1] then
            local d = t.durationColor
            local thresholds = {}
            for i = 3, 4 do
                local th = d[i]
                if type(th) == "table" and th[1] and type(th[2]) == "number" and type(th[3]) == "table" then
                    thresholds[#thresholds + 1] = { sec = th[2], color = th[3] }
                end
            end
            opts.durationColors = { base = d[2], thresholds = thresholds }
        else
            -- ⚠ Sent as false, not left out: SetOptions only walks the keys it is given, so
            -- an absent key kept the curve from when the option was on -- turning it off did
            -- nothing until a /reload. false = "no curve" everywhere durationColors is read.
            opts.durationColors = false
        end
        if t.size then opts.size = t.size[1]; opts.sizeH = t.size[2] end
        if t.num then opts.num = t.num end
        -- keep the AuraContainer at the indicator's frameLevel (self = the indicator frame,
        -- already moved to indicatorFrame + t.frameLevel), else its icons sit at the default
        -- level and the name text covers them no matter what the frameLevel option says.
        if self.container.SetContainerLevel then
            self.container:SetContainerLevel(self:GetFrameLevel())
        end
        if self._effWantsClassColor then
            -- stamped BEFORE SetOptions: a structural change rebuilds inside that call, and
            -- the rebuild styles its fresh buttons from the handle's stored colour
            self.container._effClassColor = ClassColorFor(parent)
        end
        self.container:SetOptions(opts)
        self.container:SetEnabled(t.enabled and true or false)
    end

    function indicator:SetContainerUnit(unit)
        if not self.container then return end
        self.container:SetUnit(unit)
        self.container:ReassertEnable()
        -- A class-coloured effect follows the PERSON, not the config, so the tint is
        -- repainted here rather than through SetOptions -- see Handle:RefreshEffectTint for
        -- why routing it through the option channel would rebuild on every roster update.
        if self._effWantsClassColor and self.container.SetEffectClassColor then
            self.container:SetEffectClassColor(ClassColorFor(parent))
        end
    end

    I.DiscardFallbackIcons(indicator) -- no legacy pool under the container
    I.RegisterContainerIndicator(parent, indicator)
end
I.AttachBuffContainer = AttachBuffContainer -- also used by custom buff indicators

function I.CreateDefensiveCooldowns(parent)
    local defensiveCooldowns = CreateFrame("Frame", parent:GetName().."DefensiveCooldownParent", parent.widgets.indicatorFrame)
    parent.indicators.defensiveCooldowns = defensiveCooldowns
    -- defensiveCooldowns:SetSize(20, 10)
    defensiveCooldowns:Hide()

    defensiveCooldowns._SetSize = defensiveCooldowns.SetSize
    defensiveCooldowns.SetSize = I.Cooldowns_SetSize
    defensiveCooldowns.UpdateSize = I.Cooldowns_UpdateSize
    defensiveCooldowns.SetFont = I.Cooldowns_SetFont
    defensiveCooldowns.SetOrientation = I.Cooldowns_SetOrientation
    defensiveCooldowns.ShowDuration = I.Cooldowns_ShowDuration
    defensiveCooldowns.ShowAnimation = I.Cooldowns_ShowAnimation
    defensiveCooldowns.SetBorderColor = I.Cooldowns_SetBorderColor
    defensiveCooldowns.SetupGlow = I.Glow_SetupForChildren
    defensiveCooldowns.SetGlowTiming = I.Glow_SetTimingForChildren
    defensiveCooldowns.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    if IsPreviewButton(parent) then
        for i = 1, 5 do
            local n = parent:GetName().."DefensiveCooldown"..i
            tinsert(defensiveCooldowns, Cell.isMidnight and I.CreateAura_BorderIcon(n, defensiveCooldowns, 1.5)
                or I.CreateAura_BarIcon(n, defensiveCooldowns))
        end
    end

    AttachBuffContainer(parent, defensiveCooldowns, I.GetDefensiveSpellIDs, 2)
end

-------------------------------------------------
-- CreateExternalCooldowns
-------------------------------------------------
function I.CreateExternalCooldowns(parent)
    local externalCooldowns = CreateFrame("Frame", parent:GetName().."ExternalCooldownParent", parent.widgets.indicatorFrame)
    parent.indicators.externalCooldowns = externalCooldowns
    externalCooldowns:Hide()

    externalCooldowns._SetSize = externalCooldowns.SetSize
    externalCooldowns.SetSize = I.Cooldowns_SetSize
    externalCooldowns.UpdateSize = I.Cooldowns_UpdateSize
    externalCooldowns.SetFont = I.Cooldowns_SetFont
    externalCooldowns.SetOrientation = I.Cooldowns_SetOrientation
    externalCooldowns.ShowDuration = I.Cooldowns_ShowDuration
    externalCooldowns.ShowAnimation = I.Cooldowns_ShowAnimation
    externalCooldowns.SetBorderColor = I.Cooldowns_SetBorderColor
    externalCooldowns.SetupGlow = I.Glow_SetupForChildren
    externalCooldowns.SetGlowTiming = I.Glow_SetTimingForChildren
    externalCooldowns.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    if IsPreviewButton(parent) then
        for i = 1, 5 do
            local n = parent:GetName().."ExternalCooldown"..i
            tinsert(externalCooldowns, Cell.isMidnight and I.CreateAura_BorderIcon(n, externalCooldowns, 1.5)
                or I.CreateAura_BarIcon(n, externalCooldowns))
        end
    end

    AttachBuffContainer(parent, externalCooldowns, I.GetExternalSpellIDs, 2)
end

-------------------------------------------------
-- CreateAllCooldowns
-------------------------------------------------
function I.CreateAllCooldowns(parent)
    local allCooldowns = CreateFrame("Frame", parent:GetName().."AllCooldownParent", parent.widgets.indicatorFrame)
    parent.indicators.allCooldowns = allCooldowns
    allCooldowns:Hide()

    allCooldowns._SetSize = allCooldowns.SetSize
    allCooldowns.SetSize = I.Cooldowns_SetSize
    allCooldowns.UpdateSize = I.Cooldowns_UpdateSize
    allCooldowns.SetFont = I.Cooldowns_SetFont
    allCooldowns.SetOrientation = I.Cooldowns_SetOrientation
    allCooldowns.ShowDuration = I.Cooldowns_ShowDuration
    allCooldowns.ShowAnimation = I.Cooldowns_ShowAnimation
    allCooldowns.SetBorderColor = I.Cooldowns_SetBorderColor
    allCooldowns.SetupGlow = I.Glow_SetupForChildren
    allCooldowns.SetGlowTiming = I.Glow_SetTimingForChildren
    allCooldowns.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    if IsPreviewButton(parent) then
        for i = 1, 5 do
            local n = parent:GetName().."AllCooldown"..i
            tinsert(allCooldowns, Cell.isMidnight and I.CreateAura_BorderIcon(n, allCooldowns, 1.5)
                or I.CreateAura_BarIcon(n, allCooldowns))
        end
    end

    AttachBuffContainer(parent, allCooldowns, I.GetAllCooldownSpellIDs, 2)
end

-------------------------------------------------
-- CreateOffensiveCooldowns
-------------------------------------------------
function I.CreateOffensiveCooldowns(parent)
    local offensiveCooldowns = CreateFrame("Frame", parent:GetName().."OffensiveCooldownParent", parent.widgets.indicatorFrame)
    parent.indicators.offensiveCooldowns = offensiveCooldowns
    offensiveCooldowns:Hide()

    offensiveCooldowns._SetSize = offensiveCooldowns.SetSize
    offensiveCooldowns.SetSize = I.Cooldowns_SetSize
    offensiveCooldowns.UpdateSize = I.Cooldowns_UpdateSize
    offensiveCooldowns.SetFont = I.Cooldowns_SetFont
    offensiveCooldowns.SetOrientation = I.Cooldowns_SetOrientation
    offensiveCooldowns.ShowDuration = I.Cooldowns_ShowDuration
    offensiveCooldowns.ShowAnimation = I.Cooldowns_ShowAnimation
    offensiveCooldowns.SetBorderColor = I.Cooldowns_SetBorderColor
    offensiveCooldowns.SetupGlow = I.Glow_SetupForChildren
    offensiveCooldowns.SetGlowTiming = I.Glow_SetTimingForChildren
    offensiveCooldowns.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    if IsPreviewButton(parent) then
        for i = 1, 5 do
            local n = parent:GetName().."OffensiveCooldown"..i
            tinsert(offensiveCooldowns, Cell.isMidnight and I.CreateAura_BorderIcon(n, offensiveCooldowns, 1.5)
                or I.CreateAura_BarIcon(n, offensiveCooldowns))
        end
    end

    -- Offensives are HELPFUL auras on a friendly unit, which is exactly the pool 12.1 still
    -- lets us filter by spell ID -- so the curated list survives on the container path the
    -- same way the defensive/external rows do.
    AttachBuffContainer(parent, offensiveCooldowns, I.GetOffensiveSpellIDs, 2)
end

-------------------------------------------------
-- CreateTankActiveMitigation
-------------------------------------------------
function I.CreateTankActiveMitigation(parent)
    local bar = Cell.CreateStatusBar(parent:GetName().."TanckActiveMitigation", parent.widgets.indicatorFrame, 20, 6, 100)
    parent.indicators.tankActiveMitigation = bar
    bar:Hide()

    bar:SetStatusBarTexture(Cell.vars.whiteTexture)
    bar:GetStatusBarTexture():SetAlpha(0)
    bar:SetReverseFill(true)

    local tex = bar:CreateTexture(nil, "BORDER", nil, -1)
    bar.tex = tex
    tex:SetColorTexture(F.GetClassColor(Cell.vars.playerClass))
    tex:SetPoint("TOPLEFT")
    tex:SetPoint("BOTTOMRIGHT", bar:GetStatusBarTexture(), "BOTTOMLEFT")

    local elapsedTime = 0
    bar:SetScript("OnUpdate", function(self, elapsed)
        if elapsedTime >= 0.1 then
            bar:SetValue(bar:GetValue() + elapsedTime)
            elapsedTime = 0
        end
        elapsedTime = elapsedTime + elapsed
    end)

    function bar:SetCooldown(start, duration)
        if bar.cType == "class_color" then
            if not parent.states.class then parent.states.class = F.Desecret(UnitClassBase(parent.states.unit)) end --? why sometimes parent.states.class == nil ???
            tex:SetColorTexture(F.GetClassColor(parent.states.class))
        else
            tex:SetColorTexture(bar.cTable[1], bar.cTable[2], bar.cTable[3])
        end
        bar:SetMinMaxValues(0, duration)
        bar:SetValue(GetTime()-start)
        bar:Show()
    end

    function bar:SetColor(cType, cTable)
        bar.cType = cType
        bar.cTable = cTable
    end
end

-------------------------------------------------
-- CreateDebuffs
-------------------------------------------------
-- 12.1: the debuff row is AuraContainer-backed and its setting is a plain size now (a
-- container group has ONE element size, and bigDebuffs is gone with the spell-ID ban).
-- Only preview buttons still own an icon pool, so the loops below are pool-driven.
local function Debuffs_SetSize(self, width, height)
    self.width = width
    self.height = height

    for i = 1, #self do
        P.Size(self[i], width, height)
    end

    self:_SetSize(P.Scale(width), P.Scale(height))
    self:UpdateSize()
end

local function Debuffs_UpdateSize(self, iconsShown)
    if not (self.width and self.height and self.orientation) then return end -- not init

    if iconsShown then
        for i = iconsShown + 1, #self do
            self[i]:Hide()
        end
    end

    local size = 0
    for i = 1, #self do
        if self[i]:IsShown() then
            size = size + (self[i].width or self.width)
        end
    end
    if size == 0 then return end -- container-backed: nothing in the pool to size around

    if self.orientation == "left-to-right" or self.orientation == "right-to-left" then
        self:_SetSize(P.Scale(size), P.Scale(self.height))
    else
        self:_SetSize(P.Scale(self.width), P.Scale(size))
    end
end

local function Debuffs_SetFont(self, ...)
    for i = 1, #self do
        self[i]:SetFont(...)
    end
end

local function Debuffs_SetPoint(self, point, relativeTo, relativePoint, x, y)
    self:_SetPoint(point, relativeTo, relativePoint, x, y)

    if string.find(point, "LEFT$") then
        self.hAlignment = "LEFT"
    elseif string.find(point, "RIGHT$") then
        self.hAlignment = "RIGHT"
    else
        self.hAlignment = ""
    end

    if string.find(point, "^TOP") then
        self.vAlignment = "TOP"
    elseif string.find(point, "^BOTTOM") then
        self.vAlignment = "BOTTOM"
    else
        self.vAlignment = ""
    end

    if self.hAlignment == "" and self.vAlignment == "" then
        self.vAlignment = "CENTER"
    end

    -- self[1]:ClearAllPoints()
    -- self[1]:SetPoint(self.vAlignment..self.hAlignment)
    -- --! update icons
    self:SetOrientation(self.orientation or "left-to-right")
end

--! NOTE: SetPoint must be invoked before SetOrientation
local function Debuffs_SetOrientation(self, orientation)
    orientation = I.SafeOrientation(orientation)
    self.orientation = orientation
    local point1, point2, v, h
    v = self.vAlignment == "CENTER" and "" or self.vAlignment
    h = self.hAlignment
    if orientation == "left-to-right" then
        point1 = v.."LEFT"
        point2 = v.."RIGHT"
    elseif orientation == "right-to-left" then
        point1 = v.."RIGHT"
        point2 = v.."LEFT"
    elseif orientation == "top-to-bottom" then
        point1 = "TOP"..h
        point2 = "BOTTOM"..h
    elseif orientation == "bottom-to-top" then
        point1 = "BOTTOM"..h
        point2 = "TOP"..h
    end

    for i = 1, #self do
        P.ClearPoints(self[i])
        if i == 1 then
            P.Point(self[i], point1)
        else
            P.Point(self[i], point1, self[i-1], point2)
        end
    end

    self:UpdateSize()
end

local function Debuffs_ShowTooltip(debuffs, show)
    debuffs.showTooltip = show

    for i = 1, #debuffs do
        if show then
            debuffs[i]:SetScript("OnEnter", function(self)
                if self.index then
                    F.ShowTooltips(debuffs.parent, "spell", debuffs.parent.states.displayedUnit, self.index, "HARMFUL")
                elseif self.auraInstanceID then
                    F.ShowTooltips(debuffs.parent, "aura", debuffs.parent.states.displayedUnit, self.auraInstanceID, "HARMFUL")
                end
            end)

            debuffs[i]:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            -- https://warcraft.wiki.gg/wiki/API_ScriptRegion_EnableMouse
            if not debuffs.enableBlacklistShortcut then
                debuffs[i]:SetMouseClickEnabled(false)
            end
        else
            debuffs[i]:SetScript("OnEnter", nil)
            debuffs[i]:SetScript("OnLeave", nil)
            if debuffs.enableBlacklistShortcut then
                debuffs[i]:SetMouseMotionEnabled(false)
            else
                debuffs[i]:EnableMouse(false)
            end
        end
    end
end

local function Debuffs_EnableBlacklistShortcut(debuffs, enabled)
    debuffs.enableBlacklistShortcut = enabled

    for i = 1, #debuffs do
        if enabled then
            debuffs[i]:SetScript("OnMouseUp", function(self, button, isInside)
                if button == "RightButton" and isInside and IsLeftAltKeyDown() and IsLeftControlKeyDown()
                    and self.spellId and not F.TContains(CellDB["debuffBlacklist"], self.spellId) then
                    -- print msg
                    local name, icon = F.GetSpellInfo(self.spellId)
                    if name and icon then
                        F.Print(L["Added |T%d:0|t|cFFFF3030%s(%d)|r into debuff blacklist."]:format(icon, name, self.spellId))
                    end
                    -- update db
                    tinsert(CellDB["debuffBlacklist"], self.spellId)
                    Cell.vars.debuffBlacklist = F.ConvertTable(CellDB["debuffBlacklist"])
                    Cell.Fire("UpdateIndicators", Cell.vars.currentLayout, "", "debuffBlacklist")
                    -- refresh
                    F.ReloadIndicatorOptions(Cell.defaults.indicatorIndices.debuffs)
                end
            end)
        else
            debuffs[i]:SetScript("OnMouseUp", nil)
            if debuffs.showTooltip then
                debuffs[i]:SetMouseClickEnabled(false)
            else
                debuffs[i]:EnableMouse(false)
            end
        end
    end
end

function I.CreateDebuffs(parent)
    local debuffs = CreateFrame("Frame", parent:GetName().."DebuffParent", parent.widgets.indicatorFrame)
    parent.indicators.debuffs = debuffs
    debuffs:Hide()
    debuffs.parent = parent

    debuffs._SetSize = debuffs.SetSize
    debuffs.SetSize = Debuffs_SetSize
    debuffs.UpdateSize = Debuffs_UpdateSize
    debuffs.SetFont = Debuffs_SetFont

    debuffs.hAlignment = ""
    debuffs.vAlignment = ""
    debuffs._SetPoint = debuffs.SetPoint
    debuffs.SetPoint = Debuffs_SetPoint
    debuffs.SetOrientation = Debuffs_SetOrientation

    debuffs.ShowDuration = I.Cooldowns_ShowDuration
    debuffs.ShowAnimation = I.Cooldowns_ShowAnimation
    debuffs.SetBorderColor = I.Cooldowns_SetBorderColor
    debuffs.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    debuffs.ShowTooltip = Debuffs_ShowTooltip
    debuffs.EnableBlacklistShortcut = Debuffs_EnableBlacklistShortcut

    -- 12.1 "Route A": back the debuff row with a Blizzard AuraContainer. The manual scan
    -- (GetAuraSlots) throws once auras are secret, so a fallback icon pool would freeze at
    -- whatever was up when combat started -- the container keeps updating throughout.
    -- Only preview buttons keep a pool; on a preview button that pool IS the preview.
    if IsPreviewButton(parent) then
        for i = 1, 10 do
            local n = parent:GetName().."Debuff"..i
            tinsert(debuffs, Cell.isMidnight and I.CreateAura_BorderIcon(n, debuffs, 1.5)
                or I.CreateAura_BarIcon(n, debuffs))
        end
        return
    end

    if not (Cell.AuraDisplay and Cell.AuraDisplay.IsSupported()) then return end

    local container = Cell.AuraDisplay.Create(parent, {
        mode = "debuff",
        num = 4,
        border = 1.5, -- matches I.CreateAura_BorderIcon, which is what the preview draws
    })
    if not container then return end

    debuffs.container = container
    debuffs:Show() -- static host; the container owns which icons are visible

    function debuffs:ConfigureContainer(t)
        if not self.container then return end
        -- ⚠ Anchor to the BUTTON, never to the debuffs frame: Debuffs_SetSize only records
        -- width/height, so with no icon pool the frame stays rect-less forever and children
        -- anchored to it never resolve (IsVisible() still reports true).
        local cfr = self.container:GetFrame()
        local pos = t.position
        local rel = (pos and pos[2] == "healthBar" and parent.widgets and (parent.widgets.healthArea or parent.widgets.healthBar))
            or parent
        cfr:ClearAllPoints()
        if pos then
            cfr:SetPoint(pos[1], rel, pos[3], pos[4], pos[5])
        else
            cfr:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 4)
        end
        cfr:SetSize((t.size and t.size[1]) or 20, (t.size and t.size[2]) or 20)

        -- ⚠ Reads ANOTHER indicator's settings, on purpose. The Important Debuffs display
        -- owns the definition of "important"; this row just subtracts whatever that one is
        -- currently claiming, so no aura is ever drawn in both places. Reading its five
        -- toggles directly is what keeps them from drifting apart.
        --
        -- Gated on that indicator being ENABLED: if it is off it claims nothing, and
        -- subtracting anyway would make those debuffs vanish from the frame entirely.
        -- `false`, never nil, when there is nothing to subtract -- an absent key would
        -- leave the container's previous value in place and the row could never go back.
        local excludeImportant = false
        if t.excludeImportant then
            local lt = Cell.vars.currentLayoutTable
            for _, it in next, (lt and lt["indicators"] or {}) do
                if it["indicatorName"] == "raidDebuffs" then
                    if it["enabled"] then
                        local rf = it["filters"] or {}
                        local function claimed(k) return rf[k] == nil or rf[k] and true or false end
                        -- With the long-debuff limit on, boss/role and priority only claim
                        -- what is SHORT enough, and "short enough" cannot be subtracted here
                        -- (there is no minDuration). Subtracting the whole category would make
                        -- the long ones vanish from both rows, so stop subtracting it: the
                        -- short ones are drawn twice instead. Visible beats vanished.
                        -- The short category itself cannot be subtracted either -- same reason.
                        local limited = rf["limit"] == true
                        excludeImportant = {
                            bossRole     = claimed("bossRole") and not limited,
                            priority     = claimed("priority") and not limited,
                            crowdControl = claimed("crowdControl"),
                            raid         = claimed("raid"),
                            dispellable  = claimed("dispellable"),
                        }
                    end
                    break
                end
            end
        end

        local opts = {
            dispelByMe = t.dispellableByMe and true or false,
            excludeImportant = excludeImportant,
            showDuration = t.showDuration,
            showStack = t.showStack,
            orientation = t.orientation,
            animationStyle = t.animationStyle,
            showAnimation = t.showAnimation,
            -- fix from MiliUI: the engine's own aura tooltip (AuraDisplay StyleButton)
            tooltip = t.showTooltip == true,
            -- ⚠ The blacklist only bites on spells flagged NeverSecret: ID filtering is
            -- banned for harmful auras on assistable units. That still covers what it is
            -- actually for -- the noisy always-on debuffs (Exhaustion/Sated and friends).
            excludeSpellIDs = Cell.vars.debuffBlacklist,
        }
        -- the categories are separate groups, so a busy unit can still overflow `num` onto a
        -- second line -- which has to grow away from the anchor, not off the frame
        GridOpts(opts, t)
        RingOpts(opts, t)
        if t.font then
            opts.stackFont = t.font[1]
            opts.durationFont = t.font[2]
        end
        if t.size then opts.size = t.size[1]; opts.sizeH = t.size[2] end
        if t.num then opts.num = t.num end
        self.container:SetOptions(opts)
        self.container:SetEnabled(t.enabled and true or false)
    end

    function debuffs:SetContainerUnit(unit)
        if not self.container then return end
        self.container:SetUnit(unit)
        self.container:ReassertEnable()
    end

    I.RegisterContainerIndicator(parent, debuffs)
end

-------------------------------------------------
-- CreateDispels
-------------------------------------------------
local function Dispels_SetSize(self, width, height)
    self.width = width
    self.height = height

    self:_SetSize(width, height)
    for i = 1, #self do
        self[i]:SetSize(width, height)
    end

    if self._orientation then
        self:SetOrientation(self._orientation)
    else
        self:UpdateSize()
    end
end

local function Dispels_UpdateSize(self, iconsShown)
    if not (self.orientation and self.width and self.height) then return end

    local width, height = self.width, self.height
    if iconsShown then -- SetDispels
        if self.orientation == "horizontal"  then
            width = self.width + (iconsShown - 1) * floor(self.width / 2)
            height = self.height
        else
            width = self.width
            height = self.height + (iconsShown - 1) * floor(self.height / 2)
        end
    else
        for i = 1, #self do
            if self[i]:IsShown() then
                if self.orientation == "horizontal"  then
                    width = self.width + (i - 1) * floor(self.width / 2)
                    height = self.height
                else
                    width = self.width
                    height = self.height + (i - 1) * floor(self.height / 2)
                end
            else
                break
            end
        end
    end

    self:_SetSize(width, height)
end

local dispelOrder = {"Magic", "Curse", "Disease", "Poison", "Bleed"}
local function Dispels_SetDispels(self, dispelTypes)
    local r, g, b = 0, 0, 0
    local found

    self.highlight:Hide()

    local i = 0
    for _, dispelType in ipairs(dispelOrder) do
        local showHighlight = dispelTypes[dispelType]
        if type(showHighlight) == "boolean" then
            -- highlight
            if not found and self.highlightType ~= "none" and dispelType and showHighlight then
                found = true
                local r, g, b = I.GetDebuffTypeColor(dispelType)
                if self.highlightType == "entire" then
                    self.highlight:SetTexture(Cell.vars.whiteTexture)
                    self.highlight:SetVertexColor(r, g, b, 0.5)
                elseif self.highlightType == "current" or self.highlightType == "current+" then
                    self.highlight:SetTexture(Cell.vars.texture)
                    self.highlight:SetVertexColor(r, g, b, 1)
                elseif self.highlightType == "gradient" or self.highlightType == "gradient-half" then
                    self.highlight:SetTexture(Cell.vars.whiteTexture)
                    self.highlight:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
                end
                self.highlight:Show()
            end
            -- icons (the pool is empty once an AuraContainer owns this indicator)
            if self.showIcons and self[i + 1] then
                i = i + 1
                self[i]:SetDispel(dispelType)
            end
        end
    end

    self:UpdateSize(i)

    -- hide unused
    for j = i+1, #self do
        self[j]:Hide()
    end
end

local function Dispels_SetDispel_Blizzard(self, dispelType)
    self:SetTexture("Interface\\AddOns\\Cell\\Media\\Debuffs\\"..dispelType)
    self:Show()
end

local function Dispels_SetDispel_Rhombus(self, dispelType)
    self:SetTexture("Interface\\AddOns\\Cell\\Media\\Debuffs\\Rhombus")
    self:SetVertexColor(I.GetDebuffTypeColor(dispelType))
    self:Show()
end

local function Dispels_SetIconStyle(self, style)
    self.showIcons = style ~= "none"
    for i = 1, #self do
        if style == "rhombus" then
            self[i].SetDispel = Dispels_SetDispel_Rhombus
        else -- blizzard
            self[i].SetDispel = Dispels_SetDispel_Blizzard
            self[i]:SetVertexColor(1, 1, 1, 1)
        end
    end
end

--! SetSize must be invoked before this
local function Dispels_SetOrientation(self, orientation)
    orientation = I.SafeOrientation(orientation)
    self._orientation = orientation
    local point, x, y
    if orientation == "left-to-right" then
        point = "TOPLEFT"
        x = floor(self.width / 2)
        y = 0
        self.orientation = "horizontal"
    elseif orientation == "right-to-left" then
        point = "TOPRIGHT"
        x = -floor(self.width / 2)
        y = 0
        self.orientation = "horizontal"
    elseif orientation == "top-to-bottom" then
        point = "TOPLEFT"
        x = 0
        y = -floor(self.height / 2)
        self.orientation = "vertical"
    elseif orientation == "bottom-to-top" then
        point = "BOTTOMLEFT"
        x = 0
        y = floor(self.height / 2)
        self.orientation = "vertical"
    end

    for i = 1, #self do
        self[i]:ClearAllPoints()
        if i == 1 then
            self[i]:SetPoint(point)
        else
            self[i]:SetPoint(point, self[i-1], point, x, y)
        end
    end

    self:UpdateSize()
end

local function Dispels_UpdateHighlight(self, highlightType)
    self.highlightType = highlightType
    self.highlight:SetBlendMode("BLEND")

    if highlightType == "none" then
        self.highlight:Hide()
    elseif highlightType == "gradient" then
        -- self.highlight:SetParent(self.parent.widgets.indicatorFrame)
        self.highlight:ClearAllPoints()
        self.highlight:SetAllPoints(self.parent.widgets.healthBar)
        self.highlight:SetTexture(Cell.vars.whiteTexture)
        self.highlight:SetDrawLayer("ARTWORK", 0)
    elseif highlightType == "gradient-half" then
        -- self.highlight:SetParent(self.parent.widgets.indicatorFrame)
        self.highlight:ClearAllPoints()
        self.highlight:SetPoint("BOTTOMLEFT", self.parent.widgets.healthBar)
        self.highlight:SetPoint("TOPRIGHT", self.parent.widgets.healthBar, "RIGHT")
        self.highlight:SetTexture(Cell.vars.whiteTexture)
        self.highlight:SetDrawLayer("ARTWORK", 0)
    elseif highlightType == "entire" then
        -- self.highlight:SetParent(self.parent.widgets.indicatorFrame)
        self.highlight:ClearAllPoints()
        self.highlight:SetAllPoints(self.parent.widgets.healthBar)
        self.highlight:SetTexture(Cell.vars.whiteTexture)
        self.highlight:SetDrawLayer("ARTWORK", 0)
    elseif highlightType == "current" then
        -- self.highlight:SetParent(self.parent.widgets.healthBar)
        self.highlight:ClearAllPoints()
        self.highlight:SetAllPoints(self.parent.widgets.healthBar:GetStatusBarTexture())
        self.highlight:SetTexture(Cell.vars.texture)
        self.highlight:SetDrawLayer("ARTWORK", -7)
    elseif highlightType == "current+" then
        -- self.highlight:SetParent(self.parent.widgets.healthBar)
        self.highlight:ClearAllPoints()
        self.highlight:SetAllPoints(self.parent.widgets.healthBar:GetStatusBarTexture())
        self.highlight:SetTexture(Cell.vars.texture)
        self.highlight:SetDrawLayer("ARTWORK", -7)
        self.highlight:SetBlendMode("ADD")
    end
end

function I.CreateDispels(parent)
    local dispels = CreateFrame("Frame", parent:GetName().."DispelParent", parent.widgets.indicatorFrame)
    parent.indicators.dispels = dispels
    dispels.parent = parent
    dispels:Hide()

    dispels:SetScript("OnHide", function()
        dispels.highlight:Hide()
    end)

    dispels.highlight = parent.widgets.midLevelFrame:CreateTexture(parent:GetName().."DispelHighlight")
    dispels.highlight:Hide()

    dispels._SetSize = dispels.SetSize
    dispels.SetSize = Dispels_SetSize
    dispels.UpdateSize = Dispels_UpdateSize
    dispels.SetDispels = Dispels_SetDispels
    dispels.UpdateHighlight = Dispels_UpdateHighlight
    dispels.SetIconStyle = Dispels_SetIconStyle
    dispels.SetOrientation = Dispels_SetOrientation

    -- 12.1 "Route A": back the dispel display with a Blizzard AuraContainer. The dispel
    -- SCHOOL is secret, so the type symbol/colour can only be rendered blind by an
    -- AuraButton -- the old manual path can't classify at all in restricted content.
    if IsPreviewButton(parent) then
        for i = 1, 5 do
            local icon = dispels:CreateTexture(parent:GetName().."Dispel"..i, "ARTWORK")
            tinsert(dispels, icon)
            icon:Hide()
            icon:SetDrawLayer("ARTWORK", 6-i)
            icon.SetDispel = Dispels_SetDispel_Blizzard
        end
    end

    if not IsPreviewButton(parent) and Cell.AuraDisplay and Cell.AuraDisplay.IsSupported() then
        -- (1) dispel-type ICONS at the indicator's own anchor (bottom-right)
        local iconC = Cell.AuraDisplay.Create(dispels, {
            mode = "dispel",
            num = 3,
            dispelIcon = true,   -- Blizzard renders the dispel-type icon art (Magic/Curse/...)
        })
        -- (2) dispel HIGHLIGHT: a tint overlay covering the health bar, vertex-tinted by
        --     dispel type blind. Anchored to the health bar, not the indicator anchor.
        local hlC = Cell.AuraDisplay.Create(parent.widgets.healthBar, {
            mode = "overlay",
            tintAlpha = 0.5,
        })

        if iconC or hlC then
            dispels.container = iconC -- kept for the "is container-backed?" checks
            dispels.highlightContainer = hlC
            if iconC then iconC:GetFrame():SetAllPoints(dispels) end
            if hlC then hlC:GetFrame():SetAllPoints(parent.widgets.healthBar) end
            dispels:Show()

            function dispels:ConfigureContainer(t)
                local f = t.filters or {}
                -- checked per-type toggles -> includeDispelTypes for "all" mode
                local types
                for _, k in ipairs({"Magic", "Curse", "Disease", "Poison", "Bleed"}) do
                    if f[k] then types = types or {}; types[k] = true end
                end
                local base = { dispelByMe = f.dispellableByMe and true or false, dispelTypes = types }
                local on = t.enabled and true or false
                if self.container then
                    local o = { dispelByMe = base.dispelByMe, dispelTypes = base.dispelTypes,
                                orientation = t.orientation }
                    if t.size then o.size = t.size[1] end
                    self.container:SetOptions(o)
                    self.container:SetEnabled(on)
                end
                if self.highlightContainer then
                    self.highlightContainer:SetOptions({
                        dispelByMe = base.dispelByMe,
                        dispelTypes = base.dispelTypes,
                        highlightStyle = t.highlightType,   -- gradient / gradient-half / entire / current
                    })
                    -- highlight follows the indicator AND highlightType ("none" = off)
                    self.highlightContainer:SetEnabled(on and t.highlightType ~= "none")
                end
            end

            function dispels:SetContainerUnit(unit)
                if self.container then self.container:SetUnit(unit); self.container:ReassertEnable() end
                if self.highlightContainer then self.highlightContainer:SetUnit(unit); self.highlightContainer:ReassertEnable() end
            end

            I.RegisterContainerIndicator(parent, dispels)
        end
    end
end

-------------------------------------------------
-- CreateRaidDebuffs
-------------------------------------------------
local currentAreaDebuffs = {}
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

local function UpdateDebuffsForCurrentZone(instanceName)
    wipe(currentAreaDebuffs)
    local iName = F.GetInstanceName()
    if iName == "" then return end

    if iName == instanceName or instanceName == nil then
        currentAreaDebuffs = F.GetDebuffList(iName)
        F.Log("aura", "|cffff77AARaidDebuffsChanged:|r", iName)
    end
end
Cell.RegisterCallback("RaidDebuffsChanged", "UpdateDebuffsForCurrentZone", UpdateDebuffsForCurrentZone)
eventFrame:SetScript("OnEvent", function()
    UpdateDebuffsForCurrentZone()
end)

local function CheckCondition(operator, checkedValue, currentValue)
    -- Midnight 12.0.0+: applications (count) may be secret even when spellId is not;
    -- comparisons on secret values throw errors
    if issecretvalue and (issecretvalue(currentValue) or issecretvalue(checkedValue)) then return end
    if operator == "=" then
        if currentValue == checkedValue then return true end
    elseif operator == ">" then
        if currentValue > checkedValue then return true end
    elseif operator == ">=" then
        if currentValue >= checkedValue then return true end
    elseif operator == "<" then
        if currentValue < checkedValue then return true end
    elseif operator == "<=" then
        if currentValue <= checkedValue then return true end
    else -- ~=
        if currentValue ~= checkedValue then return true end
    end
end

function I.GetDebuffOrder(spellName, spellId, count)
    -- Midnight 12.0.0+: spellId/spellName may be secret; cannot use as table key
    if issecretvalue and (issecretvalue(spellId) or issecretvalue(spellName)) then return end
    local t = currentAreaDebuffs[spellId] or currentAreaDebuffs[spellName]
    if not t then return end

    -- check condition
    local show
    if t["condition"][1] == "Stack" then
        show = CheckCondition(t["condition"][2], t["condition"][3], count)
    else -- no condition
        show = true
    end

    if show then return t["order"] end
end

function I.GetDebuffGlow(spellName, spellId, count)
    -- Midnight 12.0.0+: spellId/spellName may be secret; cannot use as table key
    if issecretvalue and (issecretvalue(spellId) or issecretvalue(spellName)) then return end
    local t = currentAreaDebuffs[spellId] or currentAreaDebuffs[spellName]
    if not t then return end

    local showGlow
    if t["glowCondition"] then
        if t["glowCondition"][1] == "Stack" then
            showGlow = CheckCondition(t["glowCondition"][2], t["glowCondition"][3], count)
        end
    else
        showGlow = true
    end

    if showGlow then
        return t["glowType"], t["glowOptions"]
    else
        return "None", nil
    end
end

function I.IsDebuffUseElapsedTime(spellName, spellId)
    -- Midnight 12.0.0+: spellId/spellName may be secret; cannot use as table key
    if issecretvalue and (issecretvalue(spellId) or issecretvalue(spellName)) then return end
    local t = currentAreaDebuffs[spellId] or currentAreaDebuffs[spellName]
    if not t then return end

    return t["useElapsedTime"]
end

local function RaidDebuffs_ShowGlow(self, glowType, glowOptions, noHiding)
    if glowType == "Normal" then
        if not noHiding then
            LCG.PixelGlow_Stop(self.parent)
            LCG.AutoCastGlow_Stop(self.parent)
            LCG.ProcGlow_Stop(self.parent)
        end
        LCG.ButtonGlow_Start(self.parent, glowOptions[1])
    elseif glowType == "Pixel" then
        if not noHiding then
            LCG.ButtonGlow_Stop(self.parent)
            LCG.AutoCastGlow_Stop(self.parent)
            LCG.ProcGlow_Stop(self.parent)
        end
        -- color, N, frequency, length, thickness
        LCG.PixelGlow_Start(self.parent, glowOptions[1], glowOptions[2], glowOptions[3], glowOptions[4], glowOptions[5])
    elseif glowType == "Shine" then
        if not noHiding then
            LCG.ButtonGlow_Stop(self.parent)
            LCG.PixelGlow_Stop(self.parent)
            LCG.ProcGlow_Stop(self.parent)
        end
        -- color, N, frequency, scale
        LCG.AutoCastGlow_Start(self.parent, glowOptions[1], glowOptions[2], glowOptions[3], glowOptions[4])
    elseif glowType == "Proc" then
        if not noHiding then
            LCG.ButtonGlow_Stop(self.parent)
            LCG.PixelGlow_Stop(self.parent)
            LCG.AutoCastGlow_Stop(self.parent)
        end
        -- color, duration
        LCG.ProcGlow_Start(self.parent, {color=glowOptions[1], duration=glowOptions[2], startAnim=false})
    else
        LCG.ButtonGlow_Stop(self.parent)
        LCG.PixelGlow_Stop(self.parent)
        LCG.AutoCastGlow_Stop(self.parent)
        LCG.ProcGlow_Stop(self.parent)
    end
end

local hiders = {
    ["Normal"] = LCG.ButtonGlow_Stop,
    ["Pixel"] = LCG.PixelGlow_Stop,
    ["Shine"] = LCG.AutoCastGlow_Stop,
    ["Proc"] = LCG.ProcGlow_Stop,
}

local function RaidDebuffs_HideGlow(self, glowType)
    if not glowType then
        for _, stop in pairs(hiders) do
            stop(self.parent)
        end
    else
        hiders[glowType](self.parent)
    end
end

local function RaidDebuffs_ShowTooltip(raidDebuffs, show)
    for i = 1, #raidDebuffs do
        if show then
            raidDebuffs[i]:SetScript("OnEnter", function(self)
                if self.index then
                    F.ShowTooltips(raidDebuffs.parent, "spell", raidDebuffs.parent.states.displayedUnit, self.index, "HARMFUL")
                elseif self.auraInstanceID then
                    F.ShowTooltips(raidDebuffs.parent, "aura", raidDebuffs.parent.states.displayedUnit, self.auraInstanceID, "HARMFUL")
                end
            end)
            raidDebuffs[i]:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)
        else
            raidDebuffs[i]:SetScript("OnEnter", nil)
            raidDebuffs[i]:SetScript("OnLeave", nil)
            raidDebuffs[i]:EnableMouse(false)
        end
    end
end

function I.CreateRaidDebuffs(parent)
    local raidDebuffs = CreateFrame("Frame", parent:GetName().."RaidDebuffParent", parent.widgets.indicatorFrame)
    parent.indicators.raidDebuffs = raidDebuffs
    raidDebuffs:Hide()
    raidDebuffs.parent = parent

    hooksecurefunc(raidDebuffs, "Hide", RaidDebuffs_HideGlow)
    -- raidDebuffs:SetScript("OnHide", RaidDebuffs_HideGlow)

    raidDebuffs._SetSize = raidDebuffs.SetSize
    raidDebuffs.SetSize = I.Cooldowns_SetSize
    raidDebuffs.SetBorder = I.Cooldowns_SetBorder
    raidDebuffs.UpdateSize = I.Cooldowns_UpdateSize_WithSpacing
    raidDebuffs.ShowDuration = I.Cooldowns_ShowDuration
    raidDebuffs.ShowAnimation = I.Cooldowns_ShowAnimation
    raidDebuffs.SetBorderColor = I.Cooldowns_SetBorderColor
    raidDebuffs.SetOrientation = I.Cooldowns_SetOrientation_WithSpacing
    raidDebuffs.SetFont = I.Cooldowns_SetFont
    raidDebuffs.ShowGlow = RaidDebuffs_ShowGlow
    raidDebuffs.HideGlow = RaidDebuffs_HideGlow
    raidDebuffs.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    raidDebuffs.ShowTooltip = RaidDebuffs_ShowTooltip

    -- 12.1 "Route A": back the central raid-debuff display with a Blizzard
    -- AuraContainer so classification is done secret-safe / Blizzard-side
    -- (boss/role/priority/cc/raid/dispel via candidateFilters) instead of
    -- matching a curated spell-ID list. nil on Classic / unsupported -> the
    -- 3-icon fallback above stays in charge.
    if IsPreviewButton(parent) then
        for i = 1, 3 do
            tinsert(raidDebuffs, I.CreateAura_BorderIcon(parent:GetName().."RaidDebuff"..i, raidDebuffs, 2))
        end
    end

    if not IsPreviewButton(parent) and Cell.AuraDisplay and Cell.AuraDisplay.IsSupported() then
        local container = Cell.AuraDisplay.Create(raidDebuffs, {})
        if container then
            -- ⚠ Do NOT SetAllPoints(raidDebuffs): Cooldowns_SetSize only stores
            -- width/height -- the raidDebuffs frame itself is sized in UpdateSize and
            -- ONLY when its (permanently hidden) fallback icons show, so in container
            -- mode it is rect-less forever and children anchored to it never resolve
            -- (IsVisible stays true, nothing renders). Anchor the container's frame
            -- directly to the unit button; ConfigureContainer refines from t.position.
            container:GetFrame():SetPoint("CENTER", parent, "CENTER", 0, 3)
            raidDebuffs.container = container
            -- the anchor frame is now a static host; the container child manages
            -- which icons are visible. Keep the host shown (the manual Show/Hide
            -- path is skipped in UnitButton when a container backs the indicator).
            raidDebuffs:Show()

            -- push Cell layout values into the container (called from UnitButton
            -- config apply); category toggles default true when absent.
            function raidDebuffs:ConfigureContainer(t)
                if not self.container then return end
                -- re-anchor to the unit button per the configured position (never to
                -- the rect-less raidDebuffs frame -- see the creation-time note)
                local cfr = self.container:GetFrame()
                cfr:ClearAllPoints()
                local pos = t.position
                local rel = (pos and pos[2] == "healthBar") and (parent.widgets.healthArea or parent.widgets.healthBar) or parent
                if pos then
                    cfr:SetPoint(pos[1], rel, pos[3], pos[4], pos[5])
                else
                    cfr:SetPoint("CENTER", parent, "CENTER", 0, 3)
                end
                cfr:SetSize((t.size and t.size[1]) or 18, (t.size and t.size[2]) or 18)

                -- the category toggles, from the indicator's ["filters"] table.
                -- Absent means ON: a layout saved before the toggles existed must keep
                -- showing everything, not suddenly show nothing.
                local f = t.filters or {}
                local function on(k) return f[k] == nil or f[k] and true or false end
                local secs = Cell.defaults.importantDebuffSeconds

                local opts = {
                    filterBossRole      = on("bossRole"),
                    filterPriority      = on("priority"),
                    filterCrowdControl  = on("crowdControl"),
                    filterRaid          = on("raid"),
                    filterDispellable   = on("dispellable"),
                    -- ⚠ The two duration options are the toggles where absent means OFF.
                    -- The options widget reads them the same way (== true).
                    filterShort         = f.short == true,
                    shortSeconds        = f.shortSeconds or secs.short,
                    -- `false`, never nil, so switching it off clears the container's value
                    importantMaxDuration = f.limit == true and (f.limitSeconds or secs.limit) or false,
                    -- 首領技能驚嘆號. Absent = off, same as the options checkbox shows it;
                    -- Revise writes true into every layout that predates the option.
                    bossBadge           = t.bossBadge == true,
                    -- 可驅散加號: the schools THIS spec can dispel, or false (never nil -- a nil
                    -- would never reach SetOptions, so switching it off would not clear it).
                    -- Re-pushed on "DispellableChanged" (see UnitButton.lua).
                    dispelBadge         = t.dispelBadge == true
                        and Cell.AuraContainerCore.GetMyDispelTypes() or false,
                    -- true = always; number N = only when remaining < N s; false = never
                    showDuration        = t.showDuration,
                    orientation         = t.orientation,
                    animationStyle      = t.animationStyle,
                    showAnimation       = t.showAnimation,
                    -- fix from MiliUI: the engine's own aura tooltip (AuraDisplay StyleButton)
                    tooltip             = t.showTooltip == true,
                }
                RingOpts(opts, t)
                -- Cell font tables: [1] = stack, [2] = duration
                if t.font then
                    opts.stackFont = t.font[1]
                    opts.durationFont = t.font[2]
                end
                if t.size then opts.size = t.size[1] end
                if t.border then opts.border = t.border end
                if t.num then opts.num = t.num end
                self.container:SetOptions(opts)
                self.container:SetEnabled(t.enabled and true or false)
            end

            -- driven by UnitButton on displayedUnit change
            function raidDebuffs:SetContainerUnit(unit)
                if not self.container then return end
                self.container:SetUnit(unit)
                self.container:ReassertEnable()
            end

            -- SetEnabled only registers aura events while the container is VISIBLE. The
            -- button may be hidden when the container is first built, so re-assert when the
            -- button becomes shown.
            I.RegisterContainerIndicator(parent, raidDebuffs)
        end
    end
end

-------------------------------------------------
-- private auras
-------------------------------------------------
local function PrivateAuras_UpdatePrivateAuraAnchor(self, unit)
    -- remove old
    if self.auraAnchorID then
        C_UnitAuras.RemovePrivateAuraAnchor(self.auraAnchorID)
        self.unit = nil
        self.auraAnchorID = nil
    end

    -- add new
    if unit then
        -- FORCED: ignore user privateAuraOptions. {true, true} = "style 1" -> the countdown
        -- number is shown centered ON the icon. (The separate below-icon "X秒" text is always
        -- rendered by Blizzard regardless of params -- confirmed by the PA Lab experiment -- and
        -- cannot be disabled or moved; we accept it.)
        local _showCountdownFrame, _showCountdownNumbers = true, true

        self.unit = unit
        self.auraAnchorID = C_UnitAuras.AddPrivateAuraAnchor({
            unitToken = unit,
            auraIndex = 1,
            parent = self,
            isContainer = false,
            showCountdownFrame = _showCountdownFrame,
            showCountdownNumbers = _showCountdownNumbers,
            iconInfo = {
                iconWidth = self:GetWidth(),
                iconHeight = self:GetHeight(),
                iconAnchor = {
                    point = "CENTER",
                    relativeTo = self,
                    relativePoint = "CENTER",
                    offsetX = 0,
                    offsetY = 0,
                },
                -- borderScale: -1000 fully removes the border (and the category/type badge with
                -- it); the unscaled default is too big (huge gap). DBM uses Width/16 -- a small
                -- proportional border that avoids the gap AND keeps Blizzard's type badge / border
                -- edge visible on the icon. Match DBM so the "type" indicator shows.
                borderScale = self:GetWidth() / 16,
            },
        })
    end
end

function I.CreatePrivateAuras(parent)
    local privateAuras = CreateFrame("Frame", parent:GetName().."PrivateAuraParent", parent.widgets.indicatorFrame)
    parent.indicators.privateAuras = privateAuras
    privateAuras:Hide()

    privateAuras.UpdatePrivateAuraAnchor = PrivateAuras_UpdatePrivateAuraAnchor
    privateAuras._SetSize = privateAuras.SetSize

    function privateAuras:SetSize(width, height)
        privateAuras:_SetSize(width, height)
        privateAuras:UpdatePrivateAuraAnchor(privateAuras.unit)
    end

    function privateAuras:UpdateOptions(t)
        self.showCountdownFrame = t[1]
        self.showCountdownNumbers = t[2]
        privateAuras:UpdatePrivateAuraAnchor(privateAuras.unit)
    end
end

-------------------------------------------------
-- player raid icon
-------------------------------------------------
function I.CreatePlayerRaidIcon(parent)
    -- local playerRaidIcon = parent.widgets.indicatorFrame:CreateTexture(parent:GetName().."PlayerRaidIcon", "ARTWORK", nil, -7)
    -- parent.indicators.playerRaidIcon = playerRaidIcon
    -- playerRaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    local playerRaidIcon = CreateFrame("Frame", parent:GetName().."PlayerRaidIcon", parent.widgets.indicatorFrame)
    parent.indicators.playerRaidIcon = playerRaidIcon
    playerRaidIcon.tex = playerRaidIcon:CreateTexture(nil, "ARTWORK")
    playerRaidIcon.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    playerRaidIcon.tex:SetAllPoints(playerRaidIcon)
    playerRaidIcon:Hide()
end

-------------------------------------------------
-- target raid icon
-------------------------------------------------
function I.CreateTargetRaidIcon(parent)
    local targetRaidIcon = CreateFrame("Frame", parent:GetName().."TargetRaidIcon", parent.widgets.indicatorFrame)
    parent.indicators.targetRaidIcon = targetRaidIcon
    targetRaidIcon.tex = targetRaidIcon:CreateTexture(nil, "ARTWORK")
    targetRaidIcon.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    targetRaidIcon.tex:SetAllPoints(targetRaidIcon)
    targetRaidIcon:Hide()
end

-------------------------------------------------
-- name text
-------------------------------------------------
local font_name = CreateFont("CELL_FONT_NAME")
font_name:SetFont(GameFontNormal:GetFont(), 13, "")
--! NOTE: VERY IMPORTANT, if not set, shadows will DISAPPER when wow window size changed
font_name:SetTextColor(1, 1, 1, 1)
font_name:SetShadowColor(0, 0, 0)
font_name:SetShadowOffset(1, -1)

local font_status = CreateFont("CELL_FONT_STATUS")
font_status:SetFont(GameFontNormal:GetFont(), 11, "")
--! NOTE: VERY IMPORTANT, if not set, shadows will DISAPPER when wow window size changed
font_status:SetTextColor(1, 1, 1, 1)
font_status:SetShadowColor(0, 0, 0)
font_status:SetShadowOffset(1, -1)

function I.CreateNameText(parent)
    local nameText = CreateFrame("Frame", parent:GetName().."NameText", parent.widgets.indicatorFrame)
    parent.indicators.nameText = nameText
    nameText:Hide()

    nameText.name = nameText:CreateFontString(parent:GetName().."NameText_Name", "OVERLAY", "CELL_FONT_NAME")

    nameText.vehicle = nameText:CreateFontString(parent:GetName().."NameText_Vehicle", "OVERLAY", "CELL_FONT_STATUS")
    nameText.vehicle:SetTextColor(0.8, 0.8, 0.8, 1)
    nameText.vehicle:Hide()

    nameText:SetScript("OnShow", function()
        if nameText.vehicleEnabled then
            nameText.vehicle:Show()
        end
    end)
    nameText:SetScript("OnHide", function()
        nameText.vehicle:Hide()
    end)

    function nameText:SetFont(font, size, outline, shadow)
        font = F.GetFont(font)

        local flags
        if outline == "None" then
            flags = ""
        elseif outline == "Outline" then
            flags = "OUTLINE"
        else
            flags = "OUTLINE,MONOCHROME"
        end

        nameText.name:SetFont(font, size, flags)
        nameText.vehicle:SetFont(font, size-2, flags)

        if shadow then
            nameText.name:SetShadowOffset(1, -1)
            nameText.name:SetShadowColor(0, 0, 0, 1)
            nameText.vehicle:SetShadowOffset(1, -1)
            nameText.vehicle:SetShadowColor(0, 0, 0, 1)
        else
            nameText.name:SetShadowOffset(0, 0)
            nameText.name:SetShadowColor(0, 0, 0, 0)
            nameText.vehicle:SetShadowOffset(0, 0)
            nameText.vehicle:SetShadowColor(0, 0, 0, 0)
        end
        nameText.shadow = shadow

        nameText:UpdateName()
        if parent.states.inVehicle or nameText.isPreview then
            nameText:UpdateVehicleName()
        end
    end

    nameText._SetPoint = nameText.SetPoint
    function nameText:SetPoint(point, relativeTo, relativePoint, x, y)
        -- override relativeTo
        nameText:_SetPoint(point, relativeTo, relativePoint, x, y)

        -- update name
        nameText.name:ClearAllPoints()
        nameText.name:SetPoint(point)

        -- update vehicle
        local vp, _, vrp, _, vy = nameText.vehicle:GetPoint(1)
        -- Midnight: GetPoint may return secret values; the flip below does string.find/concat
        -- on the point name, which errors on secrets. Skip it (cosmetic) when secret.
        if vp and vrp and vy and F.IsValueNonSecret(vp) and F.IsValueNonSecret(vrp) then
            if string.find(vp, "TOP") then
                vp, vrp = "TOP", "BOTTOM"
            else -- BOTTOM
                vp, vrp = "BOTTOM", "TOP"
            end

            nameText.vehicle:ClearAllPoints()
            if string.find(point, "LEFT") then
                nameText.vehicle:SetPoint(vp.."LEFT", nameText.name, vrp.."LEFT", 0, vy)
            elseif string.find(point, "RIGHT") then
                nameText.vehicle:SetPoint(vp.."RIGHT", nameText.name, vrp.."RIGHT", 0, vy)
            else -- "CENTER"
                nameText.vehicle:SetPoint(vp, nameText.name, vrp, 0, vy)
            end
        end
    end

    function nameText:UpdateName()
        local name

        -- supporter rainbow
        -- if nameText.name.rainbow then
        --     nameText.name.updater:SetScript("OnUpdate", nil)
        --     if nameText.name.timer then
        --         nameText.name.timer:Cancel()
        --         nameText.name.timer = nil
        --     end
        -- end

        -- fix from MiliUI: a secret name (12.1, players outside the group) can be neither a
        -- nickname key nor transliterated -- both read it. SetText takes it as is, so pass it
        -- straight through; UpdateTextWidth already does the same.
        -- fix from MiliUI: 永恆的姓氏只接在本名後面（F.AppendSurname 看「名字顯示姓氏」）；
        -- 秘密的名字不能查暱稱，姓氏照樣直接串接。有暱稱就只顯示暱稱。
        if not F.IsValueNonSecret(parent.states.name) then
            name = F.AppendSurname(parent.states.name, parent.states.surname)

        -- only check nickname for players
        elseif parent.states.isPlayer then
            if CELL_NICKTAG_ENABLED and Cell.NickTag then
                name = Cell.NickTag:GetNickname(parent.states.name, nil, true)
            end
            name = name or F.GetNickname(parent.states.name, parent.states.fullName)
            if name == parent.states.name then
                name = F.AppendSurname(name, parent.states.surname)
            end
        else
            name = parent.states.name
        end

        if Cell.loaded and CellDB["general"]["translit"] and F.IsValueNonSecret(name) then
            name = LibTranslit:Transliterate(name)
        end

        F.UpdateTextWidth(nameText.name, name, nameText.width, parent.widgets.healthBar)

        if CELL_SHOW_GROUP_PET_OWNER_NAME and parent.isGroupPet then
            local owner = F.GetPlayerUnit(parent.states.unit)
            owner = UnitName(owner)
            if CELL_SHOW_GROUP_PET_OWNER_NAME == "VEHICLE" then
                F.UpdateTextWidth(nameText.vehicle, owner, nameText.width, parent.widgets.healthBar)
            elseif CELL_SHOW_GROUP_PET_OWNER_NAME == "NAME" then
                F.UpdateTextWidth(nameText.name, owner, nameText.width, parent.widgets.healthBar)
            end
        end

        if nameText.name:GetText() then
            if nameText.isPreview then
                if nameText.showGroupNumber then
                    nameText.name:SetText("|cffbbbbbb7-|r"..nameText.name:GetText())
                end
            else
                if IsInRaid() and nameText.showGroupNumber then
                    local raidIndex = UnitInRaid(parent.states.unit)
                    if raidIndex then
                        local subgroup = select(3, GetRaidRosterInfo(raidIndex))
                        -- nameText.name:SetText("|TInterface\\AddOns\\Cell\\Media\\Icons\\group"..subgroup..":0:0:0:-1:64:64:6:58:6:58|t"..nameText.name:GetText())
                        nameText.name:SetText("|cffbbbbbb"..subgroup.."-|r"..nameText.name:GetText())
                    end
                end
            end
        end

        local nW, nH = nameText.name:GetWidth(), nameText.name:GetHeight()
        -- Midnight: FontString dimensions may be secret values; skip SetSize if so
        if F.IsValueNonSecret(nW) and F.IsValueNonSecret(nH) then
            nameText:SetSize(nW, nH)
        end
    end

    function nameText:UpdateVehicleName()
        F.UpdateTextWidth(nameText.vehicle, nameText.isPreview and L["vehicle name"] or UnitName(parent.states.displayedUnit), nameText.width, parent.widgets.healthBar)
    end

    function nameText:UpdateVehicleNamePosition(pTable)
        local p = nameText:GetPoint(1) or ""
        if string.find(p, "LEFT") then
            p = "LEFT"
        elseif string.find(p, "RIGHT") then
            p = "RIGHT"
        else -- "CENTER"
            p = ""
        end

        nameText.vehicle:ClearAllPoints()
        if pTable[1] == "TOP" then
            nameText.vehicle:Show()
            nameText.vehicle:SetPoint("BOTTOM"..p, nameText.name, "TOP"..p, 0, pTable[2])
            nameText.vehicleEnabled = true
        elseif pTable[1] == "BOTTOM" then
            nameText.vehicle:Show()
            nameText.vehicle:SetPoint("TOP"..p, nameText.name, "BOTTOM"..p, 0, pTable[2])
            nameText.vehicleEnabled = true
        else -- Hide
            nameText.vehicle:Hide()
            nameText.vehicleEnabled = false
        end
    end

    function nameText:UpdateTextWidth(width)
        nameText.width = width

        nameText:UpdateName()

        if parent.states.inVehicle or nameText.isPreview then
            F.UpdateTextWidth(nameText.vehicle, nameText.isPreview and L["Vehicle Name"] or UnitName(parent.states.displayedUnit), width, parent.widgets.healthBar)
        end
    end

    function nameText:UpdatePreviewColor(color)
        if color[1] == "class_color" then
            nameText.name:SetTextColor(F.GetClassColor(Cell.vars.playerClass))
        else
            nameText.name:SetTextColor(unpack(color[2]))
        end
    end

    function nameText:SetColor(r, g, b)
        nameText.name:SetTextColor(r, g, b)
    end

    function nameText:ShowGroupNumber(show)
        nameText.showGroupNumber = show
        nameText:UpdateName()
    end

    parent.widgets.healthBar:SetScript("OnSizeChanged", function()
        if parent.states.name then
            nameText:UpdateName()

            if parent.states.inVehicle or nameText.isPreview then
                nameText:UpdateVehicleName()
            end
        end
    end)
end

-------------------------------------------------
-- status text
-------------------------------------------------
local function StatusText_SetFont(self, font, size, outline, shadow)
    font = F.GetFont(font)

    local flags
    if outline == "None" then
        flags = ""
    elseif outline == "Outline" then
        flags = "OUTLINE"
    else
        flags = "OUTLINE,MONOCHROME"
    end

    self.text:SetFont(font, size, flags)
    self.timer:SetFont(font, size, flags)

    if shadow then
        self.text:SetShadowOffset(1, -1)
        self.text:SetShadowColor(0, 0, 0, 1)
        self.timer:SetShadowOffset(1, -1)
        self.timer:SetShadowColor(0, 0, 0, 1)
    else
        self.text:SetShadowOffset(0, 0)
        self.text:SetShadowColor(0, 0, 0, 0)
        self.timer:SetShadowOffset(0, 0)
        self.timer:SetShadowColor(0, 0, 0, 0)
    end
    self.shadow = shadow

    self:SetHeight(self.text:GetHeight()+P.Scale(1)*2)
end

local function StatusText_GetStatus(self)
    return self.status
end

local function StatusText_SetStatus(self, status)
    -- print("status: " .. (status or "nil"))
    self.status = status
    if status and self.colors then
        self.text:SetText(L[status])
        self.text:SetTextColor(unpack(self.colors[status]))
        self.timer:SetTextColor(unpack(self.colors[status]))
        self:SetHeight(self.text:GetHeight()+P.Scale(1)*2)
    else
        self:Hide()
    end
end

local function StatusText_SetColors(self, colors)
    self.colors = colors
end

local function StatusText_SetShowTimer(self, show)
    self.showTimer = show
end

local function StatusText_ShowBackground(self, show)
    if show then
        self.bg:Show()
    else
        self.bg:Hide()
    end
end

local function StatusText_SetPosition(self, point, yOffset, justify)
    self:ClearAllPoints()
    self:SetPoint("LEFT", self.parent.widgets.healthBar)
    self:SetPoint("RIGHT", self.parent.widgets.healthBar)
    self:SetPoint(point, self.parent.widgets.healthBar, 0, P.Scale(yOffset))

    self.text:ClearAllPoints()
    self.timer:ClearAllPoints()
    if justify == "justify" then
        self.text:SetPoint("LEFT")
        self.text:SetJustifyH("LEFT")
        self.timer:SetPoint("RIGHT")
        self.timer:SetJustifyH("RIGHT")
        self.bg:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.777), CreateColor(0, 0, 0, 0))
    elseif justify == "left" then
        self.text:SetPoint("LEFT")
        self.text:SetJustifyH("LEFT")
        self.timer:SetPoint("LEFT", self.text, "RIGHT", 2, 0)
        self.timer:SetJustifyH("LEFT")
        self.bg:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.777), CreateColor(0, 0, 0, 0))
    else
        self.text:SetPoint("RIGHT")
        self.text:SetJustifyH("RIGHT")
        self.timer:SetPoint("RIGHT", self.text, "LEFT", -2, 0)
        self.timer:SetJustifyH("RIGHT")
        self.bg:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.777))
    end

    self:SetHeight(self.text:GetHeight()+P.Scale(1)*2)
end

-- status timer format: mm:ss (hh:mm:ss past an hour), matching DandersFrames' AFK timer
-- instead of Cell's default coarse "4m" / "12s" buckets
local function FormatStatusTime(s)
    s = math.floor(s)
    if s >= 3600 then
        return string.format("%02d:%02d:%02d", math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60)
    end
    return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local startTimeCache = {}
local function StatusText_ShowTimer(self)
    if not self.showTimer then
        self:HideTimer(true)
        return
    end

    self.timer:Show()

    -- Midnight 12.0.0+: guid may be secret for NPC/boss units
    local showGuid = self.parent.states.guid
    if not (issecretvalue and issecretvalue(showGuid)) then
        if showGuid and not startTimeCache[showGuid] then startTimeCache[showGuid] = GetTime() end
    end

    -- UpdateStatusText 每次重繪都會再叫一次；已有 ticker 就沿用，否則舊的蓋掉後永遠取消不到、越疊越多
    if self.ticker then return end
    self.ticker = C_Timer.NewTicker(1, function()
        if not self.parent.states.guid and self.parent.states.unit then -- ElvUI AFK mode
            self.parent.states.guid = UnitGUID(self.parent.states.unit)
        end
        local tickGuid = self.parent.states.guid
        if tickGuid and not (issecretvalue and issecretvalue(tickGuid)) and startTimeCache[tickGuid] then
            self.timer:SetText(FormatStatusTime(GetTime() - startTimeCache[tickGuid]))
        else
            self.timer:SetText("")
        end
    end)
end

local function StatusText_HideTimer(self, reset)
    self.timer:Hide()
    self.timer:SetText("")
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if reset then
        -- Midnight 12.0.0+: guid may be secret for NPC/boss units
        local guid = self.parent.states.guid
        if guid and not (issecretvalue and issecretvalue(guid)) then
            startTimeCache[guid] = nil
        end
    end
end

function I.CreateStatusText(parent)
    local statusText = CreateFrame("Frame", parent:GetName().."StatusText", parent.widgets.indicatorFrame)
    parent.indicators.statusText = statusText
    statusText:SetIgnoreParentAlpha(true)
    statusText:Hide()

    statusText.parent = parent

    statusText.bg = statusText:CreateTexture(nil, "ARTWORK")
    statusText.bg:SetTexture(Cell.vars.whiteTexture)
    -- statusText.bg:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.777), CreateColor(0, 0, 0, 0))
    statusText.bg:SetAllPoints(statusText)

    local text = statusText:CreateFontString(nil, "ARTWORK", "CELL_FONT_STATUS")
    statusText.text = text

    local timer = statusText:CreateFontString(nil, "ARTWORK", "CELL_FONT_STATUS")
    statusText.timer = timer

    statusText.GetStatus = StatusText_GetStatus
    statusText.SetStatus = StatusText_SetStatus
    statusText.SetColors = StatusText_SetColors
    statusText.SetPosition = StatusText_SetPosition
    statusText.SetFont = StatusText_SetFont
    statusText.SetShowTimer = StatusText_SetShowTimer
    statusText.ShowBackground = StatusText_ShowBackground
    statusText.ShowTimer = StatusText_ShowTimer
    statusText.HideTimer = StatusText_HideTimer
end

-------------------------------------------------
-- health text
-------------------------------------------------
local sub = string.sub
local gsub = string.gsub
local find = string.find
local format = string.format
local tinsert = table.insert

local formatter = {
    ["none"] = function()
        return ""
    end,

    -- health
    ["health"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(health)
    end,
    ["health_short"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(F.FormatNumber(health))
    end,
    ["health_percent"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(F.Round(health / maxHealth * 100))
    end,
    ["deficit"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(health - maxHealth)
    end,
    ["deficit_short"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(F.FormatNumber(health - maxHealth))
    end,
    ["deficit_percent"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) then return "" end
        return pattern:format(F.Round((health - maxHealth) / maxHealth * 100))
    end,

    -- effective health
    ["effective"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) and absorbs == 0 and healAbsorbs == 0 then return "" end
        return pattern:format(health + absorbs - healAbsorbs)
    end,
    ["effective_short"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) and absorbs == 0 and healAbsorbs == 0 then return "" end
        return pattern:format(F.FormatNumber(health + absorbs - healAbsorbs))
    end,
    ["effective_percent"] = function(pattern, hideIfEmptyOrFull, health, maxHealth, absorbs, healAbsorbs)
        if hideIfEmptyOrFull and (health == 0 or health == maxHealth) and absorbs == 0 and healAbsorbs == 0 then return "" end
        return pattern:format(F.Round((health + absorbs - healAbsorbs) / maxHealth * 100))
    end,

    -- shields
    ["shields"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if absorbs == 0 then return "" end
        return pattern:format(absorbs)
    end,
    ["shields_short"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if absorbs == 0 then return "" end
        return pattern:format(F.FormatNumber(absorbs))
    end,
    ["shields_percent"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if absorbs == 0 then return "" end
        return pattern:format(F.Round(absorbs / maxHealth * 100))
    end,

    -- heal absorbs
    ["healabsorbs"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if healAbsorbs == 0 then return "" end
        return pattern:format(healAbsorbs)
    end,
    ["healabsorbs_short"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if healAbsorbs == 0 then return "" end
        return pattern:format(F.FormatNumber(healAbsorbs))
    end,
    ["healabsorbs_percent"] = function(pattern, health, maxHealth, absorbs, healAbsorbs)
        if healAbsorbs == 0 then return "" end
        return pattern:format(F.Round(healAbsorbs / maxHealth * 100))
    end,
}

local function BuildPattern(config)
    if config.format == "none" then
        return ""
    end

    local prefix
    if config.delimiter == nil then
        prefix = ""
    else
        prefix = "|cffababab" .. config.delimiter .. "|r"
    end

    local suffix = config.format:find("percent$") and "%%" or ""

    if config.color[1] == "class_color" then
        return prefix .. "%s" .. suffix
    else
        return prefix .. "|cff" .. F.ConvertRGBToHEX(F.ConvertRGB_256(unpack(config.color[2]))) .. "%s" .. suffix .. "|r"
    end
end

-- Fallback width when GetStringWidth returns a secret-tainted value (rejected by SetWidth).
local function SafeTextWidth(fontString, fontSize)
    local w = fontString:GetStringWidth()
    if Cell.isMidnight and F.IsSecretValue and F.IsSecretValue(w) then
        return fontSize and fontSize * 4 or 60
    end
    return w
end

-- 12.0.5 secret-safe formatters. HealPredictionCalculator returns secret numbers even
-- in normal gameplay; Lua arithmetic and comparisons throw. Values go through calculator
-- methods and C-implemented pass-throughs (string.format, AbbreviateNumbers,
-- BreakUpLargeNumbers). effective_* and *_percent variants without a calc method fall
-- back to the closest supported format.

local _pct01to100, _pct01toNeg100
local function GetMidnightCurves()
    if _pct01to100 then return _pct01to100, _pct01toNeg100 end
    if not C_CurveUtil then return nil, nil end
    _pct01to100 = C_CurveUtil.CreateCurve()
    _pct01to100:AddPoint(0.0, 0.0)
    _pct01to100:AddPoint(1.0, 100.0)
    _pct01toNeg100 = C_CurveUtil.CreateCurve()
    _pct01toNeg100:AddPoint(0.0, 0.0)
    _pct01toNeg100:AddPoint(1.0, -100.0)
    return _pct01to100, _pct01toNeg100
end

-- fix from MiliUI: "is this secret number zero?" without reading it. TruncateWhenZero turns a
-- secret 0 into an empty string; written into a hidden FontString, GetText() then comes back
-- nil exactly when the value was zero (EUI's field-tested probe). The answer is a secret-free
-- truthiness test on a non-boolean, which is legal. Unknown (no API) = non-zero, the old output.
local TruncateWhenZero = C_StringUtil and C_StringUtil.TruncateWhenZero
local function NonZero(probe, value)
    if not (TruncateWhenZero and probe) then return true end
    probe:SetText(TruncateWhenZero(value))
    return probe:GetText() and true or false
end

-- hideIfEmptyOrFull on the secret path: empty = current 0, full = missing 0.
local function HideEmptyOrFull(hide, probe, calc)
    return hide and not (NonZero(probe, calc:GetCurrentHealth()) and NonZero(probe, calc:GetMissingHealth()))
end

local midnightFormatter = {
    none = function() return "" end,

    health = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        return pattern:format(calc:GetCurrentHealth())
    end,
    health_short = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        return pattern:format(AbbreviateNumbers(calc:GetCurrentHealth()))
    end,
    -- Percent formatters round via %.0f since F.Round would do arithmetic on a secret.
    health_percent = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        local pos = GetMidnightCurves()
        return pattern:format(string.format("%.0f", calc:EvaluateCurrentHealthPercent(pos)))
    end,

    -- Sign is embedded in the string (can't negate a secret), so it is only added when the
    -- deficit is non-zero -- a full unit used to read "-0".
    deficit = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        local missing = calc:GetMissingHealth()
        if not NonZero(probe, missing) then return pattern:format("0") end
        return pattern:format("-"..BreakUpLargeNumbers(missing))
    end,
    deficit_short = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        local missing = calc:GetMissingHealth()
        if not NonZero(probe, missing) then return pattern:format("0") end
        return pattern:format("-"..AbbreviateNumbers(missing))
    end,
    deficit_percent = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        local _, neg = GetMidnightCurves()
        return pattern:format(string.format("%.0f", calc:EvaluateMissingHealthPercent(neg)))
    end,

    -- effective_* degrades to health_* (no calc method for effective health).
    effective = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        return pattern:format(calc:GetCurrentHealth())
    end,
    effective_short = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        return pattern:format(AbbreviateNumbers(calc:GetCurrentHealth()))
    end,
    effective_percent = function(pattern, calc, hide, probe)
        if HideEmptyOrFull(hide, probe, calc) then return "" end
        local pos = GetMidnightCurves()
        return pattern:format(string.format("%.0f", calc:EvaluateCurrentHealthPercent(pos)))
    end,

    -- Shields / heal absorbs: blank at zero like the plain path (every frame used to read "0").
    shields = function(pattern, calc, _, probe)
        local v = calc:GetTotalDamageAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(v)
    end,
    shields_short = function(pattern, calc, _, probe)
        local v = calc:GetTotalDamageAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(AbbreviateNumbers(v))
    end,
    -- *_percent variants degrade to short absolute (no calc method for absorbs percent).
    shields_percent = function(pattern, calc, _, probe)
        local v = calc:GetTotalDamageAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(AbbreviateNumbers(v))
    end,

    healabsorbs = function(pattern, calc, _, probe)
        local v = calc:GetTotalHealAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(v)
    end,
    healabsorbs_short = function(pattern, calc, _, probe)
        local v = calc:GetTotalHealAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(AbbreviateNumbers(v))
    end,
    healabsorbs_percent = function(pattern, calc, _, probe)
        local v = calc:GetTotalHealAbsorbs()
        if not NonZero(probe, v) then return "" end
        return pattern:format(AbbreviateNumbers(v))
    end,
}

local function HealthText_SetFormat(self, format)
    local h1 = format.health1.format:gsub("_no_sign$", "")
    local h2 = format.health2.format:gsub("_no_sign$", "")
    local sh = format.shields.format:gsub("_no_sign$", "")
    local ha = format.healAbsorbs.format:gsub("_no_sign$", "")

    self.GetHealth1 = formatter[h1]
    self.GetHealth2 = formatter[h2]
    self.GetShields = formatter[sh]
    self.GetHealAbsorbs = formatter[ha]

    -- Names kept for the Midnight secret path to look up a different formatter table.
    self._health1_format = h1
    self._health2_format = h2
    self._shields_format = sh
    self._healAbsorbs_format = ha

    self.health1 = BuildPattern(format.health1)
    self.health1_hideIfEmptyOrFull = format.health1.hideIfEmptyOrFull
    self.health2 = BuildPattern(format.health2)
    self.health2_hideIfEmptyOrFull = format.health2.hideIfEmptyOrFull
    self.shields = BuildPattern(format.shields)
    self.healAbsorbs = BuildPattern(format.healAbsorbs)
end

local function HealthText_SetValue(self, health, maxHealth, shields, healAbsorbs, calc)
    -- Secret path routes the user's format through calculator methods; calc is the unit's HealPredictionCalculator.
    if Cell.isMidnight and calc and F.IsSecretValue and (F.IsSecretValue(health) or F.IsSecretValue(maxHealth)) then
        local f1 = midnightFormatter[self._health1_format or "none"] or midnightFormatter.none
        local f2 = midnightFormatter[self._health2_format or "none"] or midnightFormatter.none
        local fs = midnightFormatter[self._shields_format or "none"] or midnightFormatter.none
        local fh = midnightFormatter[self._healAbsorbs_format or "none"] or midnightFormatter.none
        local probe = self.zeroProbe
        self.text:SetFormattedText("%s%s%s%s",
            f1(self.health1, calc, self.health1_hideIfEmptyOrFull, probe),
            f2(self.health2, calc, self.health2_hideIfEmptyOrFull, probe),
            fs(self.shields, calc, nil, probe),
            fh(self.healAbsorbs, calc, nil, probe))
        local _, fontSize = self.text:GetFont()
        self:SetWidth(SafeTextWidth(self.text, fontSize))
        return
    end

    maxHealth = maxHealth == 0 and 1 or maxHealth

    self.text:SetFormattedText("%s%s%s%s",
        self.GetHealth1(self.health1, self.health1_hideIfEmptyOrFull, health, maxHealth, shields, healAbsorbs),
        self.GetHealth2(self.health2, self.health2_hideIfEmptyOrFull, health, maxHealth, shields, healAbsorbs),
        self.GetShields(self.shields, health, maxHealth, shields, healAbsorbs),
        self.GetHealAbsorbs(self.healAbsorbs, health, maxHealth, shields, healAbsorbs))
    self:SetWidth(self.text:GetStringWidth())
end

local function HealthText_SetFont(self, font, size, outline, shadow)
    font = F.GetFont(font)

    local flags
    if outline == "None" then
        flags = ""
    elseif outline == "Outline" then
        flags = "OUTLINE"
    else
        flags = "OUTLINE,MONOCHROME"
    end

    self.text:SetFont(font, size, flags)

    if shadow then
        self.text:SetShadowOffset(1, -1)
        self.text:SetShadowColor(0, 0, 0, 1)
    else
        self.text:SetShadowOffset(0, 0)
        self.text:SetShadowColor(0, 0, 0, 0)
    end

    self:SetSize(SafeTextWidth(self.text, size), size)
end

local function HealthText_SetPoint(self, point, relativeTo, relativePoint, x, y)
    self.text:ClearAllPoints()
    if string.find(point, "LEFT$") then
        self.text:SetPoint("LEFT")
    elseif string.find(point, "RIGHT$") then
        self.text:SetPoint("RIGHT")
    else
        self.text:SetPoint("CENTER")
    end
    self:_SetPoint(point, relativeTo, relativePoint, x, y)
    I.JustifyText(self.text, point)
end

local function HealthText_SetColor(self, r, g, b)
    self.text:SetTextColor(r, g, b)
end

local function HealthText_UpdatePreviewColor(self, color)
    -- if color[1] == "class_color" then
        self.text:SetTextColor(F.GetClassColor(Cell.vars.playerClass))
    -- else
    --     self.text:SetTextColor(unpack(color[2]))
    -- end
end

function I.CreateHealthText(parent)
    local healthText = CreateFrame("Frame", parent:GetName().."HealthText", parent.widgets.indicatorFrame)
    parent.indicators.healthText = healthText
    healthText:Hide()

    local text = healthText:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    healthText.text = text

    -- fix from MiliUI: never shown, only read back -- see NonZero
    local zeroProbe = healthText:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    zeroProbe:Hide()
    healthText.zeroProbe = zeroProbe

    healthText.GetHealth1 = formatter.none
    healthText.GetHealth2 = formatter.none
    healthText.GetShields = formatter.none
    healthText.GetHealAbsorbs = formatter.none

    healthText.SetFont = HealthText_SetFont
    healthText._SetPoint = healthText.SetPoint
    healthText.SetPoint = HealthText_SetPoint
    healthText.SetFormat = HealthText_SetFormat
    healthText.SetValue = HealthText_SetValue
    healthText.SetColor = HealthText_SetColor
    healthText.UpdatePreviewColor = HealthText_UpdatePreviewColor
end

-------------------------------------------------
-- power text
-------------------------------------------------
-- Power values come back secret from within Cell's tainted execution context (no
-- power-side calculator exists). hideIfEmptyOrFull is a no-op in the secret path
-- because it needs comparisons. The non-secret paths use SafeTextWidth because a
-- FontString that ever held secret text returns a secret GetStringWidth thereafter.

local function SetPower_SecretWidth(self)
    local _, fontSize = self.text:GetFont()
    self:SetWidth(fontSize and fontSize * 4 or 60)
    self:Show()
end

local function SetPower_Percentage(self, current, max, unit)
    -- Preferred path on Midnight: UnitPowerPercent(unit, powerType, useCurve, curve) returns
    -- a plain 0-100 number directly from the C layer, bypassing the secret-value restriction
    -- on UnitPower. pcall because the API can throw in some restricted contexts.
    if unit and Cell.isMidnight and UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
        local ok, pct = pcall(UnitPowerPercent, unit, nil, true, CurveConstants.ScaleTo100)
        if ok and type(pct) == "number" then
            local _, fontSize = self.text:GetFont()
            self.text:SetFormattedText("%d%%", pct)
            self:SetWidth(SafeTextWidth(self.text, fontSize))
            self:Show()
            return
        end
    end
    -- Fallback when the UnitPowerPercent path isn't available or fails: abbreviated if secret, else arithmetic.
    if Cell.isMidnight and F.IsSecretValue and (F.IsSecretValue(current) or F.IsSecretValue(max)) then
        self.text:SetText(AbbreviateNumbers and AbbreviateNumbers(current) or tostring(current))
        return SetPower_SecretWidth(self)
    end
    if self.hideIfEmptyOrFull and (current == 0 or current == max) then
        self:Hide()
    else
        local _, fontSize = self.text:GetFont()
        self.text:SetFormattedText("%d%%", current/max*100)
        self:SetWidth(SafeTextWidth(self.text, fontSize))
        self:Show()
    end
end

local function SetPower_Number(self, current, max)
    if Cell.isMidnight and F.IsSecretValue and (F.IsSecretValue(current) or F.IsSecretValue(max)) then
        self.text:SetText(string.format("%d", current))
        return SetPower_SecretWidth(self)
    end
    if self.hideIfEmptyOrFull and (current == 0 or current == max) then
        self:Hide()
    else
        local _, fontSize = self.text:GetFont()
        self.text:SetText(current)
        self:SetWidth(SafeTextWidth(self.text, fontSize))
        self:Show()
    end
end

local function SetPower_Number_Short(self, current, max)
    if Cell.isMidnight and F.IsSecretValue and (F.IsSecretValue(current) or F.IsSecretValue(max)) then
        -- F.FormatNumber does comparisons that would throw on secrets.
        self.text:SetText(AbbreviateNumbers and AbbreviateNumbers(current) or tostring(current))
        return SetPower_SecretWidth(self)
    end
    if self.hideIfEmptyOrFull and (current == 0 or current == max) then
        self:Hide()
    else
        local _, fontSize = self.text:GetFont()
        self.text:SetText(F.FormatNumber(current))
        self:SetWidth(SafeTextWidth(self.text, fontSize))
        self:Show()
    end
end

local function PowerText_SetFont(self, font, size, outline, shadow)
    font = F.GetFont(font)

    local flags
    if outline == "None" then
        flags = ""
    elseif outline == "Outline" then
        flags = "OUTLINE"
    else
        flags = "OUTLINE,MONOCHROME"
    end

    self.text:SetFont(font, size, flags)

    if shadow then
        self.text:SetShadowOffset(1, -1)
        self.text:SetShadowColor(0, 0, 0, 1)
    else
        self.text:SetShadowOffset(0, 0)
        self.text:SetShadowColor(0, 0, 0, 0)
    end

    self:SetSize(SafeTextWidth(self.text, size), size)
end

local function PowerText_SetPoint(self, point, relativeTo, relativePoint, x, y)
    self.text:ClearAllPoints()
    if string.find(point, "LEFT$") then
        self.text:SetPoint("LEFT")
    elseif string.find(point, "RIGHT$") then
        self.text:SetPoint("RIGHT")
    else
        self.text:SetPoint("CENTER")
    end
    self:_SetPoint(point, relativeTo, relativePoint, x, y)
end

local function PowerText_SetFormat(self, format)
    if format == "percentage" then
        self.SetValue = SetPower_Percentage
    elseif format == "number" then
        self.SetValue = SetPower_Number
    else
        self.SetValue = SetPower_Number_Short
    end
end

local function PowerText_SetColor(self, r, g, b)
    self.text:SetTextColor(r, g, b)
end

local function PowerText_SetHideIfEmptyOrFull(self, hideIfEmptyOrFull)
    self.hideIfEmptyOrFull = hideIfEmptyOrFull
end

local function PowerText_UpdatePreviewColor(self, color)
    local r, g, b
    if color[1] == "power_color" then
        r, g, b = F.GetPowerColor("player")
    elseif color[1] == "class_color" then
        r, g, b = F.GetClassColor(Cell.vars.playerClass)
    else
        r, g, b = unpack(color[2])
    end
    self.text:SetTextColor(r, g, b)
end

function I.CreatePowerText(parent)
    local powerText = CreateFrame("Frame", parent:GetName().."PowerText", parent.widgets.indicatorFrame)
    parent.indicators.powerText = powerText
    powerText:Hide()

    local text = powerText:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    powerText.text = text

    powerText.SetFont = PowerText_SetFont
    powerText._SetPoint = powerText.SetPoint
    powerText.SetPoint = PowerText_SetPoint
    powerText.SetFormat = PowerText_SetFormat
    powerText.SetColor = PowerText_SetColor
    powerText.SetHideIfEmptyOrFull = PowerText_SetHideIfEmptyOrFull
    powerText.UpdatePreviewColor = PowerText_UpdatePreviewColor
    powerText.SetValue = noop
end

-------------------------------------------------
-- role icon
-------------------------------------------------
local ICON_PATH = "Interface\\AddOns\\Cell\\Media\\Roles\\"

local function GetTexCoordsForRole(role)
    if role == "TANK" then
        return 0, 67/256, 67/256, 134/256
    elseif role == "HEALER" then
        return 67/256, 134/256, 0, 67/256
    elseif role == "DAMAGER" then
        return 67/256, 134/256, 67/256, 134/256
    end
end

local function GetTexCoordsForRoleSmall(role)
    if role == "TANK" then
        return 0, 19/64, 22/64, 41/64
    elseif role == "HEALER" then
        return 20/64, 39/64, 1/64, 20/64
    elseif role == "DAMAGER" then
        return 20/64, 39/64, 22/64, 41/64
    end
end

local function RoleIcon_SetRole(self, role)
    self.tex:SetTexCoord(0, 1, 0, 1)
    self.tex:SetVertexColor(1, 1, 1)

    if role == "TANK" or role == "HEALER" or (not self.hideDamager and role == "DAMAGER") then
        if self.texture == "default" then
            self.tex:SetTexture(ICON_PATH .. "Default_" .. role)
        elseif self.texture == "default2" then
            self.tex:SetTexture(ICON_PATH .. "Default2_ROLES")
            self.tex:SetTexCoord(GetTexCoordsForRole(role))
        elseif self.texture == "blizzard" then
            self.tex:SetTexture(ICON_PATH .. "Blizzard_ROLES")
            self.tex:SetTexCoord(GetTexCoordsForRoleSmall(role))
        elseif self.texture == "blizzard2" then
            self.tex:SetTexture(ICON_PATH .. "Blizzard2_ROLES")
            self.tex:SetTexCoord(GetTexCoordsForRole(role))
        elseif self.texture == "blizzard3" then
            self.tex:SetTexture(ICON_PATH .. "Blizzard3_" .. role)
        elseif self.texture == "blizzard4" then
            self.tex:SetTexture(ICON_PATH .. "Blizzard4_" .. role)
        elseif self.texture == "ffxiv" then
            self.tex:SetTexture(ICON_PATH .. "FFXIV_" .. role)
        elseif self.texture == "miirgui" then
            self.tex:SetTexture(ICON_PATH .. "MiirGui_" .. role)
        elseif self.texture == "mattui" then
            self.tex:SetTexture(ICON_PATH .. "MattUI_ROLES")
            self.tex:SetTexCoord(GetTexCoordsForRoleSmall(role))
        elseif self.texture == "custom" then
            self.tex:SetTexture(self[role])
        end
        self:Show()
    elseif role == "VEHICLE-ROOT" then
        self.tex:SetTexture(ICON_PATH .. "VEHICLE")
        self:Show()
    elseif role == "VEHICLE" then
        self.tex:SetTexture(ICON_PATH .. "VEHICLE")
        self.tex:SetVertexColor(0.6, 0.6, 1)
        self:Show()
    else
        self:Hide()
    end
end

local function RoleIcon_SetRoleTexture(self, t)
    self.texture = t[1]
    self.TANK = t[2]
    self.HEALER = t[3]
    self.DAMAGER = t[4]
end

local function RoleIcon_HideDamager(self, hide)
    self.hideDamager = hide
end

local function RoleIcon_UpdatePixelPerfect(self)
    P.Resize(self)
    P.Repoint(self)
end

function I.CreateRoleIcon(parent)
    local roleIcon = CreateFrame("Frame", parent:GetName().."RoleIcon", parent.widgets.indicatorFrame)
    parent.indicators.roleIcon = roleIcon
    -- roleIcon:SetPoint("TOPLEFT", indicatorFrame)
    -- roleIcon:SetSize(11, 11)

    roleIcon.tex = roleIcon:CreateTexture(nil, "ARTWORK")
    roleIcon.tex:SetAllPoints()

    roleIcon.SetRole = RoleIcon_SetRole
    roleIcon.SetRoleTexture = RoleIcon_SetRoleTexture
    roleIcon.HideDamager = RoleIcon_HideDamager
    roleIcon.UpdatePixelPerfect = RoleIcon_UpdatePixelPerfect
end

-------------------------------------------------
-- party assignment icon
-------------------------------------------------
function I.CreatePartyAssignmentIcon(parent)
    local partyAssignmentIcon = parent.widgets.indicatorFrame:CreateTexture(parent:GetName().."PartyAssignmentIcon", "ARTWORK", nil, -7)
    parent.indicators.partyAssignmentIcon = partyAssignmentIcon
    partyAssignmentIcon:Hide()

    function partyAssignmentIcon:UpdateAssignment(unit)
        if GetPartyAssignment("MAINTANK", unit) then
            partyAssignmentIcon:SetTexture("Interface\\GroupFrame\\UI-Group-MainTankIcon")
            partyAssignmentIcon:Show()
        elseif GetPartyAssignment("MAINASSIST", unit) then
            partyAssignmentIcon:SetTexture("Interface\\GroupFrame\\UI-Group-MainAssistIcon")
            partyAssignmentIcon:Show()
        else
            partyAssignmentIcon:Hide()
        end
    end

    function partyAssignmentIcon:UpdatePixelPerfect()
        P.Resize(partyAssignmentIcon)
        P.Repoint(partyAssignmentIcon)
    end
end

-------------------------------------------------
-- leader icon
-------------------------------------------------
function I.CreateLeaderIcon(parent)
    local leaderIcon = parent.widgets.indicatorFrame:CreateTexture(parent:GetName().."LeaderIcon", "ARTWORK", nil, -7)
    parent.indicators.leaderIcon = leaderIcon
    -- leaderIcon:SetPoint("TOPLEFT", roleIcon, "BOTTOM")
    -- leaderIcon:SetPoint("TOPLEFT", 0, -11)
    -- leaderIcon:SetSize(11, 11)
    leaderIcon:Hide()

    function leaderIcon:SetIcon(isLeader, isAssistant)
        if isLeader then
            leaderIcon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
            leaderIcon:Show()
        elseif isAssistant then
            leaderIcon:SetTexture("Interface\\GroupFrame\\UI-Group-AssistantIcon")
            leaderIcon:Show()
        else
            leaderIcon:Hide()
        end
    end

    function leaderIcon:UpdatePixelPerfect()
        P.Resize(leaderIcon)
        P.Repoint(leaderIcon)
    end
end

-------------------------------------------------
-- ready check icon
-------------------------------------------------
-- READY_CHECK_WAITING_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-Waiting"
-- READY_CHECK_READY_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- READY_CHECK_NOT_READY_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-NotReady"
-- READY_CHECK_AFK_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-NotReady"
-- ↓↓↓ since 10.1.5
-- READY_CHECK_WAITING_TEXTURE = "UI-LFG-PendingMark"
-- READY_CHECK_READY_TEXTURE = "UI-LFG-ReadyMark"
-- READY_CHECK_NOT_READY_TEXTURE = "UI-LFG-DeclineMark"
-- READY_CHECK_AFK_TEXTURE = "UI-LFG-DeclineMark"

local READY_CHECK_STATUS = {
    ready = {t = "Interface\\AddOns\\Cell\\Media\\Icons\\readycheck-ready", c = {0, 1, 0, 1}},
    waiting = {t = "Interface\\AddOns\\Cell\\Media\\Icons\\readycheck-waiting", c = {1, 1, 0, 1}},
    notready = {t = "Interface\\AddOns\\Cell\\Media\\Icons\\readycheck-notready", c = {1, 0, 0, 1}},
}

function I.CreateReadyCheckIcon(parent)
    local readyCheckIcon = CreateFrame("Frame", parent:GetName().."ReadyCheckIcon", parent.widgets.indicatorFrame)
    parent.indicators.readyCheckIcon = readyCheckIcon
    readyCheckIcon:Hide()
    readyCheckIcon:SetIgnoreParentAlpha(true)

    readyCheckIcon.tex = readyCheckIcon:CreateTexture(nil, "ARTWORK")
    readyCheckIcon.tex:SetAllPoints(readyCheckIcon)

    function readyCheckIcon:SetStatus(status)
        readyCheckIcon.tex:SetTexture(READY_CHECK_STATUS[status].t)
        -- readyCheckIcon.tex:SetAtlas(READY_CHECK_STATUS[status].t)
        readyCheckIcon:Show()

    end
end

-------------------------------------------------
-- aggro border
-------------------------------------------------
function I.CreateAggroBorder(parent)
    local aggroBorder = CreateFrame("Frame", parent:GetName().."AggroBorder", parent, "BackdropTemplate")
    parent.indicators.aggroBorder = aggroBorder
    P.Point(aggroBorder, "TOPLEFT", parent, "TOPLEFT", 1, -1)
    P.Point(aggroBorder, "BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)
    aggroBorder:Hide()

    local top = aggroBorder:CreateTexture(nil, "BORDER")
    local bottom = aggroBorder:CreateTexture(nil, "BORDER")
    local left = aggroBorder:CreateTexture(nil, "BORDER")
    local right = aggroBorder:CreateTexture(nil, "BORDER")

    top:SetTexture(Cell.vars.whiteTexture)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(5)

    bottom:SetTexture(Cell.vars.whiteTexture)
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(5)

    left:SetTexture(Cell.vars.whiteTexture)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(5)

    right:SetTexture(Cell.vars.whiteTexture)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(5)

    top:SetGradient("VERTICAL", CreateColor(1, 0.1, 0.1, 0.2), CreateColor(1, 0.1, 0.1, 1))
    bottom:SetGradient("VERTICAL", CreateColor(1, 0.1, 0.1, 1), CreateColor(1, 0.1, 0.1, 0.2))
    left:SetGradient("HORIZONTAL", CreateColor(1, 0.1, 0.1, 1), CreateColor(1, 0.1, 0.1, 0.2))
    right:SetGradient("HORIZONTAL", CreateColor(1, 0.1, 0.1, 0.2), CreateColor(1, 0.1, 0.1, 1))

    function aggroBorder:ShowAggro(r, g, b)
        top:SetGradient("VERTICAL", CreateColor(r, g, b, 0.2), CreateColor(r, g, b, 1))
        bottom:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0.2))
        left:SetGradient("HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0.2))
        right:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.2), CreateColor(r, g, b, 1))
        aggroBorder:Show()
    end

    function aggroBorder:SetThickness(n)
        top:SetHeight(n)
        bottom:SetHeight(n)
        left:SetWidth(n)
        right:SetWidth(n)
    end

    function aggroBorder:UpdatePixelPerfect()
        P.Repoint(aggroBorder)
    end
end

-------------------------------------------------
-- aggro blink
-------------------------------------------------
function I.CreateAggroBlink(parent)
    local aggroBlink = CreateFrame("Frame", parent:GetName().."AggroBlink", parent.widgets.indicatorFrame, "BackdropTemplate")
    parent.indicators.aggroBlink = aggroBlink
    -- aggroBlink:SetPoint("TOPLEFT")
    -- aggroBlink:SetSize(10, 10)
    aggroBlink:SetBackdrop({bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(1)})
    aggroBlink:SetBackdropColor(1, 0, 0, 1)
    aggroBlink:SetBackdropBorderColor(0, 0, 0, 1)
    aggroBlink:Hide()

    local blink = aggroBlink:CreateAnimationGroup()
    aggroBlink.blink = blink
    blink:SetLooping("REPEAT")

    local alpha = blink:CreateAnimation("Alpha")
    blink.alpha = alpha
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0)
    alpha:SetDuration(0.5)

    aggroBlink:SetScript("OnShow", function(self)
        self.blink:Play()
    end)

    aggroBlink:SetScript("OnHide", function(self)
        self.blink:Stop()
    end)

    function aggroBlink:ShowAggro(r, g, b)
        aggroBlink:SetBackdropColor(r, g, b)
        aggroBlink:Show()
    end

    function aggroBlink:UpdatePixelPerfect()
        P.Resize(aggroBlink)
        P.Repoint(aggroBlink)
        aggroBlink:SetBackdrop({bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(1)})
        aggroBlink:SetBackdropColor(1, 0, 0, 1)
        aggroBlink:SetBackdropBorderColor(0, 0, 0, 1)
    end
end

-------------------------------------------------
-- shield bar
-------------------------------------------------
local function ShieldBar_SetHorizontalValue(bar, percent)
    local maxWidth = bar.parentHealthBar:GetWidth()
    local barWidth
    if percent >= 1 then
        barWidth = maxWidth
    else
        barWidth = maxWidth * percent
    end
    bar:SetWidth(max(barWidth, 3))
end

local function ShieldBar_SetVerticalValue(bar, percent)
    local maxHeight = bar.parentHealthBar:GetHeight()
    local barHeight
    if percent >= 1 then
        barHeight = maxHeight
    else
        barHeight = maxHeight * percent
    end
    bar:SetHeight(max(barHeight, 3))
end

-- Midnight: absorbs and maxHealth are SECRET, so the width-from-percent math above is
-- impossible (the comparison, the multiply and Frame:SetWidth all reject secrets). Keep the
-- frame at full health-bar width and let the native StatusBar fill resolve the fraction --
-- SetMinMaxValues/SetValue are the only setters that accept secrets.
-- maxValue is nil for the options preview, which still passes a plain 0-1 percent.
local function ShieldBar_SetSecretValue(bar, value, maxValue)
    bar:SetWidth(bar.parentHealthBar:GetWidth())
    bar:SetMinMaxValues(0, maxValue or 1)
    bar:_SetValue(value)
end

local function ShieldBar_SetPoint(bar, point, anchorTo, anchorPoint, x, y)
    -- if point == "HEALTH_BAR_HORIZONTAL" then
    --     bar:_SetPoint("TOPLEFT", b.widgets.healthBar)
    --     bar:_SetPoint("BOTTOMLEFT", b.widgets.healthBar)
    --     bar.SetValue = ShieldBar_SetHorizontalValue
    -- elseif point == "HEALTH_BAR_VERTICAL" then
    --     bar:_SetPoint("TOPLEFT", b.widgets.healthBar)
    --     bar:_SetPoint("BOTTOMLEFT", b.widgets.healthBar)
    --     bar.SetValue = ShieldBar_SetVerticalValue
    if point == "HEALTH_BAR" then
        bar:_SetPoint("TOPLEFT", bar.parentHealthBar, P.Scale(-1), P.Scale(1))
        bar:_SetPoint("BOTTOMLEFT", bar.parentHealthBar, P.Scale(-1), P.Scale(-1))
    else
        bar:_SetPoint(point, anchorTo, anchorPoint, x, y)
    end
    -- On Midnight SetValue stays ShieldBar_SetSecretValue -- the percent variants would crash.
    if not Cell.isMidnight then
        bar.SetValue = ShieldBar_SetHorizontalValue
    end
end

function I.CreateShieldBar(parent)
    local shieldBar
    if Cell.isMidnight then
        -- StatusBar: only the native fill can size itself from a secret absorb value.
        -- No backdrop border here -- the frame spans the whole health bar, so an outline
        -- would frame the empty part too instead of hugging the shield.
        shieldBar = CreateFrame("StatusBar", parent:GetName().."ShieldBar", parent.widgets.indicatorFrame)
        shieldBar:SetStatusBarTexture(Cell.vars.whiteTexture)
        shieldBar:GetStatusBarTexture():SetDrawLayer("BORDER", -7)

        shieldBar._SetValue = shieldBar.SetValue
        shieldBar.SetValue = ShieldBar_SetSecretValue

        function shieldBar:SetColor(r, g, b, a)
            shieldBar:SetStatusBarColor(r, g, b, a)
        end
    else
        shieldBar = CreateFrame("Frame", parent:GetName().."ShieldBar", parent.widgets.indicatorFrame, "BackdropTemplate")
        -- shieldBar:SetSize(4, 4)
        shieldBar:SetBackdrop({edgeFile=Cell.vars.whiteTexture, edgeSize=P.Scale(1)})
        shieldBar:SetBackdropBorderColor(0, 0, 0, 1)

        local tex = shieldBar:CreateTexture(nil, "BORDER", nil, -7)
        tex:SetAllPoints()

        shieldBar.SetValue = ShieldBar_SetHorizontalValue

        function shieldBar:SetColor(r, g, b, a)
            tex:SetColorTexture(r, g, b, a)
        end
    end
    parent.indicators.shieldBar = shieldBar
    shieldBar:Hide()

    shieldBar._SetPoint = shieldBar.SetPoint
    shieldBar.SetPoint = ShieldBar_SetPoint

    shieldBar.parentHealthBar = parent.widgets.healthBar

    function shieldBar:UpdatePixelPerfect()
        P.Resize(shieldBar)
        P.Repoint(shieldBar)
        P.Reborder(shieldBar)
    end
end

-------------------------------------------------
-- health threshold
-------------------------------------------------
function I.CreateHealthThresholds(parent)
    local healthThresholds = CreateFrame("Frame", parent:GetName().."HealthThresholds", parent.widgets.highLevelFrame)
    parent.indicators.healthThresholds = healthThresholds
    healthThresholds:SetAllPoints(parent.widgets.healthBar)

    healthThresholds.tex = healthThresholds:CreateTexture(nil, "ARTWORK")

    function healthThresholds:SetThickness(thickness)
        healthThresholds.thickness = thickness
        P.Size(healthThresholds.tex, thickness, thickness)
    end

    function healthThresholds:SetOrientation(orientation)
        healthThresholds.orientation = orientation
        healthThresholds.tex:ClearAllPoints()
        if orientation == "horizontal" then
            healthThresholds.tex:SetPoint("TOP")
            healthThresholds.tex:SetPoint("BOTTOM")
        else
            healthThresholds.tex:SetPoint("LEFT")
            healthThresholds.tex:SetPoint("RIGHT")
        end
    end

    function healthThresholds:CheckThreshold(percent)
        local found
        for i, t in ipairs(Cell.vars.healthThresholds) do
            if percent < t[1] then
                found = i
                break
            end
        end
        if found then
            if healthThresholds.orientation == "horizontal" then
                healthThresholds.tex:SetPoint("LEFT", Cell.vars.healthThresholds[found][1] * parent.widgets.healthBar:GetWidth(), 0)
            else
                healthThresholds.tex:SetPoint("BOTTOM", 0, Cell.vars.healthThresholds[found][1] * parent.widgets.healthBar:GetHeight())
            end
            healthThresholds.tex:SetColorTexture(unpack(Cell.vars.healthThresholds[found][2]))
            healthThresholds:Show()
        else
            healthThresholds:Hide()
        end
    end

    -- ⚠ 12.x: health percent is a SECRET number, so CheckThreshold's "which threshold is this
    -- unit under" loop cannot run in Lua at all -- `percent < t[1]` on a secret throws. The
    -- branch therefore moves into the engine: one texture per threshold, all of them placed and
    -- coloured up front, each one's ALPHA driven by a curve that is 1 inside that threshold's
    -- band and 0 outside. The engine evaluates the curve against the secret percent and we never
    -- compare anything. Same trick as CELL_FADE_OUT_HEALTH_PERCENT in UnitButton.lua.
    --
    -- Bands, not "below this line": the legacy loop picks the FIRST threshold ABOVE current
    -- health, so threshold i owns [t(i-1), t(i)) with t(0) = 0. Independent "health < t(i)"
    -- curves would light every threshold above the unit at once.
    --
    -- ⚠ This method was CALLED from UnitButton_UpdateHealth but never defined -- enabling the
    -- indicator on 12.x threw "attempt to call a nil value" on every health event.
    local mnTextures, mnCurves, mnSignature

    local function BuildMidnightBands()
        local list = Cell.vars.healthThresholds or {}
        local bar = parent.widgets.healthBar
        local horizontal = healthThresholds.orientation ~= "vertical"
        -- the bar's own extent is part of the signature: it is 0 until the layout settles, and a
        -- cached build from that moment would pin every line at offset 0 forever
        local extent = horizontal and bar:GetWidth() or bar:GetHeight()
        local sig = table.concat({tostring(healthThresholds.orientation), tostring(healthThresholds.thickness),
            tostring(extent), tostring(#list)}, "|")
        for _, t in ipairs(list) do
            sig = sig .. ";" .. tostring(t[1]) .. ":" .. table.concat(t[2], ",")
        end
        if mnSignature == sig then return end
        mnSignature = sig

        mnTextures = mnTextures or {}
        mnCurves = {}

        local prev = 0
        for i, t in ipairs(list) do
            local percent, color = t[1], t[2]
            local tex = mnTextures[i]
            if not tex then
                tex = healthThresholds:CreateTexture(nil, "ARTWORK")
                mnTextures[i] = tex
            end

            P.Size(tex, healthThresholds.thickness or 1, healthThresholds.thickness or 1)
            tex:SetColorTexture(unpack(color))
            tex:ClearAllPoints()
            if horizontal then
                tex:SetPoint("TOP")
                tex:SetPoint("BOTTOM")
                tex:SetPoint("LEFT", percent * extent, 0)
            else
                tex:SetPoint("LEFT")
                tex:SetPoint("RIGHT")
                tex:SetPoint("BOTTOM", 0, percent * extent)
            end
            tex:SetAlpha(0) -- until a curve says otherwise
            tex:Show()

            -- a duplicate or out-of-order threshold has an empty band: leave it dark rather
            -- than feeding the engine a curve that walks backwards
            if C_CurveUtil and percent > prev then
                local c = C_CurveUtil.CreateCurve()
                local eps = 0.0005
                if prev > 0 then
                    c:AddPoint(0, 0)
                    c:AddPoint(prev - eps, 0)
                end
                c:AddPoint(prev, 1)
                c:AddPoint(percent - eps, 1)
                c:AddPoint(percent, 0)
                c:AddPoint(1, 0)
                mnCurves[i] = c
            end
            prev = percent
        end

        for i = #list + 1, #mnTextures do
            mnTextures[i]:SetAlpha(0)
            mnTextures[i]:Hide()
        end
    end

    function healthThresholds:CheckThresholdMidnight(calc)
        if not calc or not C_CurveUtil then
            healthThresholds:Hide()
            return
        end
        BuildMidnightBands()
        if not mnTextures or #mnTextures == 0 then
            healthThresholds:Hide()
            return
        end
        -- the legacy path shares this frame with a single tex; it has no place on this one
        healthThresholds.tex:SetAlpha(0)
        for i, tex in ipairs(mnTextures) do
            local curve = mnCurves[i]
            if curve then
                -- alpha comes back SECRET for a teammate; SetAlpha takes secrets on 12.x
                local ok, alpha = pcall(calc.EvaluateCurrentHealthPercent, calc, curve)
                if ok then
                    pcall(tex.SetAlpha, tex, alpha)
                else
                    tex:SetAlpha(0)
                end
            end
        end
        healthThresholds:Show()
    end

    if parent == CellIndicatorsPreviewButton then
        healthThresholds.tex:Hide()

        function healthThresholds:UpdateThresholdsPreview()
            for i, t in ipairs(Cell.vars.healthThresholds) do
                healthThresholds[i] = healthThresholds[i] or healthThresholds:CreateTexture(nil, "ARTWORK")
                P.Size(healthThresholds[i], healthThresholds.thickness, healthThresholds.thickness)
                healthThresholds[i]:SetColorTexture(unpack(t[2]))
                -- healthThresholds[i]:SetBlendMode("ADD")

                healthThresholds[i]:ClearAllPoints()
                if healthThresholds.orientation == "horizontal" then
                    healthThresholds[i]:SetPoint("TOP")
                    healthThresholds[i]:SetPoint("BOTTOM")
                    healthThresholds[i]:SetPoint("LEFT", t[1] * parent.widgets.healthBar:GetWidth(), 0)
                else
                    healthThresholds[i]:SetPoint("LEFT")
                    healthThresholds[i]:SetPoint("RIGHT")
                    healthThresholds[i]:SetPoint("BOTTOM", 0, t[1] * parent.widgets.healthBar:GetHeight())
                end
                healthThresholds[i]:Show()
            end
            -- hide unused
            for i = #Cell.vars.healthThresholds+1, #healthThresholds do
                if healthThresholds[i] then
                    healthThresholds[i]:Hide()
                end
            end
        end
    end
end

-- sort and save
function I.UpdateHealthThresholds()
    Cell.vars.healthThresholds = Cell.vars.currentLayoutTable.indicators[Cell.defaults.indicatorIndices.healthThresholds].thresholds
    F.Sort(Cell.vars.healthThresholds, 1, "ascending")
end

-------------------------------------------------
-- power word : shield 怀旧服API太落后，蛋疼！
-------------------------------------------------
function I.CreatePowerWordShield(parent)
    local powerWordShield = CreateFrame("Frame", parent:GetName().."PowerWordShield", parent.widgets.indicatorFrame, "BackdropTemplate")
    parent.indicators.powerWordShield = powerWordShield
    powerWordShield:Hide()

    powerWordShield:SetBackdrop({bgFile = [[Interface\AddOns\Cell\Media\Shapes\circle_filled.tga]]})
    powerWordShield:SetBackdropColor(0, 0, 0, 0.75)

    --! shield amount
    local shieldAmount = CreateFrame("Cooldown", parent:GetName().."PowerWordShieldAmount", powerWordShield)
    -- shieldAmount:SetAllPoints(powerWordShield)
    shieldAmount:SetSwipeTexture([[Interface\AddOns\Cell\Media\Shapes\circle_filled.tga]])
    -- shieldAmount:SetSwipeTexture(Cell.vars.whiteTexture)
    shieldAmount:SetSwipeColor(1, 1, 0)
    shieldAmount.noCooldownCount = true -- disable omnicc
    shieldAmount:SetHideCountdownNumbers(true)

    --! innerBG
    local innerBG = shieldAmount:CreateTexture(nil, "OVERLAY")
    innerBG:SetPoint("CENTER")
    innerBG:SetTexture([[Interface\AddOns\Cell\Media\Shapes\circle_filled.tga]], "CLAMP", "CLAMP", "TRILINEAR")
    innerBG:SetVertexColor(0, 0, 0, 1)

    --! shield duration
    local shieldCooldown = CreateFrame("Cooldown", parent:GetName().."PowerWordShieldDuration", powerWordShield)
    shieldCooldown:SetFrameLevel(shieldAmount:GetFrameLevel() + 1)
    -- shieldCooldown:SetPoint("CENTER")
    shieldCooldown:SetPoint("TOPLEFT", P.Scale(1), P.Scale(-1))
    shieldCooldown:SetPoint("BOTTOMRIGHT", P.Scale(-1), P.Scale(1))
    shieldCooldown:SetSwipeTexture([[Interface\AddOns\Cell\Media\Shapes\circle_filled.tga]])
    shieldCooldown:SetSwipeColor(0, 1, 0)
    shieldCooldown.noCooldownCount = true -- disable omnicc
    shieldCooldown:SetHideCountdownNumbers(true)
    shieldCooldown:Hide()
    shieldCooldown:SetScript("OnCooldownDone", function()
        shieldCooldown:Hide()
    end)

    --! weakened soul duration
    local weakendedSoulCooldown = CreateFrame("Cooldown", parent:GetName().."WeakenedSoulDuration", powerWordShield)
    weakendedSoulCooldown:SetFrameLevel(shieldAmount:GetFrameLevel() + 2)
    -- weakendedSoulCooldown:SetPoint("CENTER")
    weakendedSoulCooldown:SetPoint("TOPLEFT", P.Scale(1), P.Scale(-1))
    weakendedSoulCooldown:SetPoint("BOTTOMRIGHT", P.Scale(-1), P.Scale(1))
    weakendedSoulCooldown:SetSwipeTexture([[Interface\AddOns\Cell\Media\Shapes\circle_filled.tga]])
    weakendedSoulCooldown:SetSwipeColor(1, 0, 0)
    weakendedSoulCooldown.noCooldownCount = true -- disable omnicc
    weakendedSoulCooldown:SetHideCountdownNumbers(true)
    weakendedSoulCooldown:Hide()
    weakendedSoulCooldown:SetScript("OnCooldownDone", function()
        weakendedSoulCooldown:Hide()
    end)

    powerWordShield._SetSize = powerWordShield.SetSize
    function powerWordShield:SetSize(width, height)
        powerWordShield.size = width
        powerWordShield:UpdatePixelPerfect()
    end

    function powerWordShield:UpdatePixelPerfect()
        local size = powerWordShield.size
        if not size then return end

        powerWordShield:_SetSize(P.Scale(size), P.Scale(size))
        innerBG:SetSize(P.Scale(ceil(size/2)+2), P.Scale(ceil(size/2)+2))

        shieldCooldown:SetSize(P.Scale(ceil(size/2)), P.Scale(ceil(size/2)))
        weakendedSoulCooldown:SetSize(P.Scale(ceil(size/2)), P.Scale(ceil(size/2)))

        shieldAmount:SetPoint("TOPLEFT", P.Scale(1), P.Scale(-1))
        shieldAmount:SetPoint("BOTTOMRIGHT", P.Scale(-1), P.Scale(1))
    end

    function powerWordShield:SetShape(shape)
        local tex = "Interface\\AddOns\\Cell\\Media\\Shapes\\"..shape.."_filled.tga"
        powerWordShield:SetBackdrop({bgFile = tex})
        powerWordShield:SetBackdropColor(0, 0, 0, 0.75)
        shieldAmount:SetSwipeTexture(tex)
        innerBG:SetTexture(tex, "CLAMP", "CLAMP", "TRILINEAR")
        shieldCooldown:SetSwipeTexture(tex)
        weakendedSoulCooldown:SetSwipeTexture(tex)
    end

    function powerWordShield:UpdateShield(value, max, resetMax)
        if resetMax then
            powerWordShield.max = nil
        elseif max then
            powerWordShield.max = max
        end
        -- print("remain:", value, "max:", powerWordShield.max, resetMax and "(reset)" or "")

        shieldCooldown:ClearAllPoints()
        weakendedSoulCooldown:ClearAllPoints()

        if value > 0 and powerWordShield.max then
            local progress = (powerWordShield.max - value) / powerWordShield.max
            local start = GetTime() - (progress * 100)
            shieldAmount:SetCooldown(start, 100)
            shieldAmount:Pause()
            shieldCooldown:SetPoint("CENTER")
            weakendedSoulCooldown:SetPoint("CENTER")
        else
            shieldCooldown:SetPoint("TOPLEFT", P.Scale(1), P.Scale(-1))
            shieldCooldown:SetPoint("BOTTOMRIGHT", P.Scale(-1), P.Scale(1))
            weakendedSoulCooldown:SetPoint("TOPLEFT", P.Scale(1), P.Scale(-1))
            weakendedSoulCooldown:SetPoint("BOTTOMRIGHT", P.Scale(-1), P.Scale(1))
        end
    end

    local function Update()
        if not (shieldCooldown:IsShown() or weakendedSoulCooldown:IsShown()) then
            powerWordShield:Hide()
        end
    end

    function powerWordShield:SetShieldCooldown(start, duration)
        if start and duration then
            powerWordShield:Show()
            shieldCooldown:Show()
            shieldCooldown:SetCooldown(start, duration)
        else
            shieldCooldown:Hide()
            shieldAmount:Hide()
            Update()
        end
    end

    function powerWordShield:SetWeakenedSoulCooldown(start, duration, isMine)
        if start and duration then
            powerWordShield:Show()
            weakendedSoulCooldown:Show()
            weakendedSoulCooldown:SetCooldown(start, duration)
        else
            weakendedSoulCooldown:Hide()
            Update()
        end
    end
end

-------------------------------------------------
-- crowd controls
-------------------------------------------------
function I.CreateCrowdControls(parent)
    local crowdControls = CreateFrame("Frame", parent:GetName().."CrowdControlsParent", parent.widgets.indicatorFrame)
    parent.indicators.crowdControls = crowdControls
    crowdControls:Hide()

    crowdControls._SetSize = crowdControls.SetSize
    crowdControls.SetSize = I.Cooldowns_SetSize
    crowdControls.SetBorder = I.Cooldowns_SetBorder
    crowdControls.UpdateSize = I.Cooldowns_UpdateSize_WithSpacing
    crowdControls.ShowDuration = I.Cooldowns_ShowDuration
    crowdControls.ShowAnimation = I.Cooldowns_ShowAnimation
    crowdControls.SetBorderColor = I.Cooldowns_SetBorderColor
    crowdControls.SetOrientation = I.Cooldowns_SetOrientation_WithSpacing
    crowdControls.SetFont = I.Cooldowns_SetFont
    crowdControls.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    for i = 1, 3 do
        local frame = I.CreateAura_BorderIcon(parent:GetName().."CrowdControl"..i, crowdControls, 2)
        tinsert(crowdControls, frame)
        -- frame:SetScript("OnShow", crowdControls.UpdateSize)
        -- frame:SetScript("OnHide", crowdControls.UpdateSize)
    end
end

--------------------------------------------------
-- Combat Icon
--------------------------------------------------
local function CombatIcon_UpdatePixelPerfect(self)
    P.Resize(self)
    P.Repoint(self)
end

function I.CreateCombatIcon(parent)
    local combatIcon = CreateFrame("Frame", parent:GetName() .. "CombatIcon", parent.widgets.indicatorFrame)
    parent.indicators.combatIcon = combatIcon
    combatIcon.root = parent
    combatIcon:Hide()

    combatIcon.tex = combatIcon:CreateTexture(nil, "ARTWORK", nil, 0)
    combatIcon.tex:SetAllPoints()
    combatIcon.tex:SetTexture("Interface\\AddOns\\Cell\\Media\\Icons\\combat", nil, nil, "TRILINEAR")
    -- combatIcon.tex:SetAtlas("combat_swords-dynamicIcon")

    combatIcon.flashTex = combatIcon:CreateTexture(nil, "ARTWORK", nil, -5)
    combatIcon.flashTex:SetAllPoints()
    combatIcon.flashTex:SetTexture("Interface\\AddOns\\Cell\\Media\\Icons\\combat_glow", nil, nil, "TRILINEAR")
    -- combatIcon.flashTex:SetAtlas("combat_swords-flash")
    combatIcon.flashTex:SetBlendMode("ADD")

    A.CreateBlinkAnimation(combatIcon.flashTex, nil, true)

    combatIcon:SetScript("OnEvent", CombatIcon_OnEvent)

    combatIcon.UpdatePixelPerfect = CombatIcon_UpdatePixelPerfect

    return combatIcon
end

-------------------------------------------------
-- missing buffs
-------------------------------------------------
function I.CreateMissingBuffs(parent)
    local missingBuffs = CreateFrame("Frame", parent:GetName().."MissingBuffParent", parent.widgets.indicatorFrame)
    parent.indicators.missingBuffs = missingBuffs
    missingBuffs:Hide()

    missingBuffs._SetSize = missingBuffs.SetSize
    missingBuffs.SetSize = I.Cooldowns_SetSize
    missingBuffs.UpdateSize = I.Cooldowns_UpdateSize
    missingBuffs.SetOrientation = I.Cooldowns_SetOrientation
    missingBuffs.UpdatePixelPerfect = I.Cooldowns_UpdatePixelPerfect

    for i = 1, 3 do
        local name = parent:GetName().."MissingBuff"..i
        local frame = I.CreateAura_BarIcon(name, missingBuffs)
        tinsert(missingBuffs, frame)
        frame:HookScript("OnSizeChanged", function()
            LCG.ButtonGlow_Start(frame)
        end)
    end
end

local missingBuffsEnabled = false
function I.EnableMissingBuffs(enabled)
    missingBuffsEnabled = enabled

    if enabled and CellDB["tools"]["buffTracker"][1] then
        CellBuffTrackerFrame:GROUP_ROSTER_UPDATE(true)
    end
end

function I.UpdateMissingBuffsFilters(filters, noUpdate)
    if filters then missingBuffsFilters = filters end

    if not noUpdate and missingBuffsEnabled and CellDB["tools"]["buffTracker"][1] then
        CellBuffTrackerFrame:GROUP_ROSTER_UPDATE(true)
    end
end

local function HideMissingBuffs(b)
    for i = 1, 3 do
        b.indicators.missingBuffs[i]:Hide()
    end
end

local missingBuffsCounter = {}
function I.HideMissingBuffs(unit, force)
    if not (missingBuffsEnabled or force) then return end
    missingBuffsCounter[unit] = nil
    F.HandleUnitButton("unit", unit, HideMissingBuffs)
end

local function ShowMissingBuff(b, index, icon)
    b.indicators.missingBuffs:UpdateSize(index)

    local f = b.indicators.missingBuffs[index]
    f:SetCooldown(0, 0, nil, icon, 0)
    LCG.ButtonGlow_Start(f)
end

function I.ShowMissingBuff(unit, icon)
    if not missingBuffsEnabled then return end

    missingBuffsCounter[unit] = (missingBuffsCounter[unit] or 0) + 1
    if missingBuffsCounter[unit] > 3 then return end

    F.HandleUnitButton("unit", unit, ShowMissingBuff, missingBuffsCounter[unit], icon)
end