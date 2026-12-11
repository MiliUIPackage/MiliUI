local _, Cell = ...
local L = Cell.L
---@type CellFuncs
local F = Cell.funcs
---@class CellIndicatorFuncs
local I = Cell.iFuncs
---@type PixelPerfectFuncs
local P = Cell.pixelPerfectFuncs

-- NOTE (Midnight 12.0.0+): Health text formatting with arithmetic on health/maxHealth
-- is guarded for secret values in Indicators/Built-in.lua (HealthText_SetValue).
-- All other numeric display in this file uses SetText/SetFormattedText which accept secrets.

local LCG = Cell.MiliUIGlow

-- Midnight 12.0.0+: helper for stack text display (most common pattern)
-- Secret stack counts are passed through directly; SetText is C-level and
-- renders secret values safely. We cannot test == 0/1, so secret stacks
-- always display (may show "1" for single-stack auras, which is acceptable).
local function _StackText(count)
    if not F.IsValueNonSecret(count) then return count end
    count = count or 0
    return (count == 0 or count == 1) and "" or count
end

CELL_BORDER_SIZE = 1
CELL_BORDER_COLOR = {0, 0, 0, 1}
CELL_COOLDOWN_STYLE = "VERTICAL"

-------------------------------------------------
-- cooldown animation style (per indicator)
-------------------------------------------------
-- "border"   the DEFAULT and what Cell has always drawn: the coloured ring counts
--            down. Two layers -- a static coloured ring, and a black sweep over it
--            with the icon on top -- so the sweep is only ever visible on the border
--            and the middle of the icon never darkens.
-- "clock"    the sweep itself, over the ICON, the way Blizzard's own spell cooldown
--            looks. Same widget as "border", just moved above the icon.
-- "vertical" a dark mask falling from the top down over the icon -- the look
--            CELL_COOLDOWN_STYLE = "VERTICAL" used to give globally, now a
--            per-indicator choice that also works on the container path.
-- "none"     no animation; the ring/border stays static.
--
-- Layouts saved before this option carry the old showAnimation boolean instead.
-- Absent counts as ON, which is what those layouts were already doing -- and "on" for
-- them meant the border countdown, so that is the fallback.
local ANIMATION_STYLES = {border = true, clock = true, vertical = true, none = true}

-------------------------------------------------
-- icon ring colour (per indicator)
-------------------------------------------------
-- layout key "borderColor":
--   absent / {"type", ...}         the ring follows the aura: dispel school, debuff red,
--                                  buff green (AuraDisplay.StyleButton's three-way rule)
--   {"custom", {r, g, b, a}}       one fixed colour for every aura, school ignored
-- Returns the fixed colour table, or nil when the ring follows the aura.
function I.GetFixedBorderColor(borderColor)
    if type(borderColor) == "table" and borderColor[1] == "custom"
        and type(borderColor[2]) == "table" and type(borderColor[2][1]) == "number" then
        return borderColor[2]
    end
end

-- "border" countdown is a BLACK sweep eating the coloured ring, so a dark fixed ring leaves
-- nothing to see. The settings panel greys that style out when this says false.
local BORDER_COUNTDOWN_MIN_BRIGHTNESS = 0.25
function I.IsBorderCountdownUsable(borderColor)
    local c = I.GetFixedBorderColor(borderColor)
    if not c then return true end
    return math.max(c[1] or 0, c[2] or 0, c[3] or 0) >= BORDER_COUNTDOWN_MIN_BRIGHTNESS
end

function I.ResolveAnimationStyle(t)
    local style = t and t.animationStyle
    if ANIMATION_STYLES[style] then return style end
    if t and t.showAnimation == false then return "none" end
    return "border"
end

-- Widgets accept both the new string and the old boolean: ShowAnimation is still
-- called with a boolean from QuickAssist, which has no per-indicator style of its own.
-- ⚠ A boolean only turns the animation ON or OFF -- it must never pick a style, or
-- QuickAssist (whose BarIcons default to the global CELL_COOLDOWN_STYLE) would silently
-- flip to the other look the first time its options were applied.
function I.NormalizeAnimationStyle(style, current)
    if ANIMATION_STYLES[style] then return style end
    if style == false then return "none" end
    -- true / nil
    if ANIMATION_STYLES[current] and current ~= "none" then return current end
    return "border"
end

-- 12.1: an engine-provided DurationObject drives a StatusBar without the addon ever
-- reading the remaining time. ElapsedTime + SetReverseFill(true) on a VERTICAL bar
-- is the mask falling downward. See .claude/notes/wow-121-duration-objects.md.
local ELAPSED_TIMER_DIR = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime

local function VerticalMask_OnUpdate(self)
    if not self._duration then return end
    local elapsed = GetTime() - self._start
    if elapsed >= self._duration then
        self:SetValue(self._duration)
        self:SetScript("OnUpdate", nil)
        return
    end
    self:SetValue(elapsed)
end

-- plaintext start/duration (preview, and any non-secret in-game update)
local function VerticalMask_Arm(bar, start, duration)
    if not bar then return end
    bar._start, bar._duration = start, duration
    bar:SetMinMaxValues(0, duration)
    bar:SetValue(0)
    bar:SetScript("OnUpdate", VerticalMask_OnUpdate)
    bar:Show()
end

-- secret-safe path: hand the engine's own duration object over and never read it back
local function VerticalMask_ArmFromDuration(bar, durObj)
    if not (bar and durObj and bar.SetTimerDuration and ELAPSED_TIMER_DIR) then return false end
    bar:SetScript("OnUpdate", nil)
    bar._start, bar._duration = nil, nil
    if not pcall(bar.SetTimerDuration, bar, durObj, nil, ELAPSED_TIMER_DIR) then return false end
    bar:Show()
    return true
end

local function VerticalMask_Clear(bar)
    if not bar then return end
    bar:SetScript("OnUpdate", nil)
    bar._start, bar._duration = nil, nil
    bar:Hide()
end

--! ⚠ forward declaration. BorderIcon_SetCooldown / _SetCooldownFromAura are defined
--! ABOVE the body of this function, and a `local function` declared below its call site
--! resolves to a nil GLOBAL there -- no error until it actually runs.
local BorderIcon_ApplySweep

-- A dark mask that covers `region` and fills from the top down. Used by BorderIcon;
-- AuraDisplay builds its own (Blizzard drives that one through SetDurationBar).
local function CreateVerticalMask(parent, region, frameLevel)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:Hide()
    bar:SetOrientation("VERTICAL")
    bar:SetReverseFill(true)
    bar:SetStatusBarTexture(Cell.vars.whiteTexture)
    bar:GetStatusBarTexture():SetVertexColor(0, 0, 0, 0.65)
    bar:SetAllPoints(region)
    bar:SetFrameLevel(frameLevel)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    return bar
end

-------------------------------------------------
-- SetFont
-------------------------------------------------
function I.JustifyText(text, point)
    if strfind(point, "LEFT$") then
        text:SetJustifyH("LEFT")
    elseif strfind(point, "RIGHT$") then
        text:SetJustifyH("RIGHT")
    else
        text:SetJustifyH("CENTER")
    end

    if strfind(point, "^TOP") then
        text:SetJustifyV("TOP")
    elseif strfind(point, "^BOTTOM") then
        text:SetJustifyV("BOTTOM")
    else
        text:SetJustifyV("MIDDLE")
    end
end

function I.SetFont(fs, anchorTo, font, size, outline, shadow, anchor, xOffset, yOffset, color)
    font = F.GetFont(font)

    local flags
    if outline == "None" then
        flags = ""
    elseif outline == "Outline" then
        flags = "OUTLINE"
    else
        flags = "OUTLINE,MONOCHROME"
    end

    fs:SetFont(font, size, flags)

    if shadow then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
    else
        fs:SetShadowOffset(0, 0)
        fs:SetShadowColor(0, 0, 0, 0)
    end

    P.ClearPoints(fs)
    P.Point(fs, anchor, anchorTo, anchor, xOffset, yOffset)
    I.JustifyText(fs, anchor)

    if color then
        fs.r = color[1]
        fs.g = color[2]
        fs.b = color[3]
        fs:SetTextColor(fs.r, fs.g, fs.b)
    else
        fs.r, fs.g, fs.b = 1, 1, 1
    end
end

-------------------------------------------------
-- Shared
-------------------------------------------------
-- Apply font settings to Blizzard's CooldownFrame countdown text (Midnight)
-- Only applies to CooldownFrame cooldowns (BorderIcon), not StatusBar (BarIcon)
local function ApplyCountdownFont(frame, font2)
    if not frame.cooldown then return end
    if not frame.cooldown.GetCountdownFontString then return end
    local cdText = frame.cooldown:GetCountdownFontString()
    if not cdText then return end
    -- Re-parent above the icon (and above the vertical mask when there is one) so the
    -- number renders on top, and center it on the icon
    local host = frame.textFrame or frame.iconFrame
    if host and cdText:GetParent() ~= host then
        cdText:SetParent(host)
        cdText:ClearAllPoints()
        cdText:SetPoint("CENTER", host, "CENTER", 0, 0)
    end
    if font2 then
        local fontFace = F.GetFont(font2[1]) or cdText:GetFont()
        local fontSize = font2[2] or 11
        local outline = font2[3]
        local flags = outline == "Outline" and "OUTLINE"
            or outline == "Monochrome" and "OUTLINE,MONOCHROME"
            or ""
        cdText:SetFont(fontFace, fontSize, flags)
    else
        local fontFace = cdText:GetFont()
        cdText:SetFont(fontFace, 11, "OUTLINE")
    end
end

-- fix from MiliUI: the CooldownFrame countdown (Midnight) uses the same formatter as the aura
-- containers, so both paths read the same ("1:59" / "3m" per the time format setting) instead of
-- Blizzard's abbreviation. Called on every SetCooldown; the formatter is cached per setting, so
-- a time format change lands on the next SetCooldown. No API / no formatter -> Blizzard's own
-- text (SetCountdownAbbrevThreshold) stays.
local function ApplyCountdownFormat(frame)
    local cd = frame.cooldown
    if not (cd and cd.SetCountdownFormatter and Cell.AuraContainerCore) then return end
    local fmt = Cell.AuraContainerCore.GetDurationFormatter(true)
    if fmt and frame._countdownFmt ~= fmt and pcall(cd.SetCountdownFormatter, cd, fmt) then
        frame._countdownFmt = fmt
    end
end

local function Shared_SetFont(frame, font1, font2)
    I.SetFont(frame.stack, frame, unpack(font1))
    I.SetFont(frame.duration, frame, unpack(font2))
    -- Store duration font config for Midnight countdown text on CooldownFrame
    frame._durationFont = font2
    -- Live-update countdown FontString if it exists; reset cache flag
    if Cell.isMidnight then
        frame._countdownFontApplied = false
        ApplyCountdownFont(frame, font2)
        frame._countdownFontApplied = true
    end
end

local function Shared_ShowStack(frame, show)
    frame.stack:SetShown(show)
end

local function Shared_ShowDuration(frame, show)
    frame.showDuration = show
    frame.duration:SetShown(show)
end

-------------------------------------------------
-- VerticalCooldown
-------------------------------------------------
local function ReCalcTexCoord(self, width, height)
    local texCoord = F.GetTexCoord(width, height)
    self.icon:SetTexCoord(unpack(texCoord))
    if self.cooldown.icon then
        self.cooldown.icon:SetTexCoord(unpack(texCoord))
    end
end

local function VerticalCooldown_OnUpdate(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.1 then
        -- Track value in Lua variable instead of GetValue() — avoids permanent
        -- taint from secret SetValue() calls (12.0+). GetValue() returns tainted
        -- forever once any secret value is passed to SetValue/SetMinMaxValues.
        self._currentValue = (self._currentValue or 0) + self.elapsed
        self:SetValue(self._currentValue)
        self.elapsed = 0
    end
end

-- for LCG.ButtonGlow_Start
local function VerticalCooldown_GetCooldownDuration()
    return 0
end

local function VerticalCooldown_ShowCooldown(self, start, duration, _, icon, debuffType)
    if debuffType then
        self.spark:SetColorTexture(I.GetDebuffTypeColor(debuffType))
    else
        self.spark:SetColorTexture(0.5, 0.5, 0.5)
    end

    if self.icon then
        self.icon:SetTexture(icon)
    end

    self.elapsed = 0.1 -- update immediately
    self:SetMinMaxValues(0, duration)
    self._currentValue = GetTime() - start
    self:SetValue(self._currentValue)
    self:Show()
end

local function Shared_CreateCooldown_Vertical(frame)
    local cooldown = CreateFrame("StatusBar", nil, frame)
    frame.cooldown = cooldown
    cooldown:Hide()

    cooldown.GetCooldownDuration = VerticalCooldown_GetCooldownDuration
    cooldown.ShowCooldown = VerticalCooldown_ShowCooldown
    cooldown:SetScript("OnUpdate", VerticalCooldown_OnUpdate)

    P.Point(cooldown, "TOPLEFT", frame.icon)
    P.Point(cooldown, "BOTTOMRIGHT", frame.icon, "BOTTOMRIGHT", 0, CELL_BORDER_SIZE)
    cooldown:SetOrientation("VERTICAL")
    cooldown:SetReverseFill(true)
    cooldown:SetStatusBarTexture(Cell.vars.whiteTexture)

    local texture = cooldown:GetStatusBarTexture()
    texture:SetAlpha(0)

    local spark = cooldown:CreateTexture(nil, "BORDER")
    cooldown.spark = spark
    P.Height(spark, 1)
    spark:SetBlendMode("ADD")
    spark:SetPoint("TOPLEFT", texture, "BOTTOMLEFT")
    spark:SetPoint("TOPRIGHT", texture, "BOTTOMRIGHT")

    local mask = cooldown:CreateMaskTexture()
    mask:SetTexture(Cell.vars.whiteTexture, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("TOPLEFT")
    mask:SetPoint("BOTTOMRIGHT", texture)

    local icon = cooldown:CreateTexture(nil, "ARTWORK")
    cooldown.icon = icon
    -- icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    icon:SetDesaturated(true)
    icon:SetAllPoints(frame.icon)
    icon:SetVertexColor(0.5, 0.5, 0.5, 1)
    icon:AddMaskTexture(mask)
end

local function Shared_CreateCooldown_Vertical_NoIcon(frame)
    local cooldown = CreateFrame("StatusBar", nil, frame)
    frame.cooldown = cooldown
    cooldown:Hide()

    cooldown.GetCooldownDuration = VerticalCooldown_GetCooldownDuration
    cooldown.ShowCooldown = VerticalCooldown_ShowCooldown
    cooldown:SetScript("OnUpdate", VerticalCooldown_OnUpdate)

    P.Point(cooldown, "TOPLEFT", frame, CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
    P.Point(cooldown, "BOTTOMRIGHT", frame, -CELL_BORDER_SIZE, CELL_BORDER_SIZE + CELL_BORDER_SIZE)
    cooldown:SetOrientation("VERTICAL")
    cooldown:SetReverseFill(true)
    cooldown:SetStatusBarTexture(Cell.vars.whiteTexture)

    local texture = cooldown:GetStatusBarTexture()
    texture:SetVertexColor(0, 0, 0, 0.8)

    local spark = cooldown:CreateTexture(nil, "BORDER")
    cooldown.spark = spark
    P.Height(spark, 1)
    spark:SetBlendMode("ADD")
    spark:SetPoint("TOPLEFT", texture, "BOTTOMLEFT")
    spark:SetPoint("TOPRIGHT", texture, "BOTTOMRIGHT")
end

-------------------------------------------------
-- ClockCooldown
-------------------------------------------------
local function Shared_CreateCooldown_Clock(frame)
    local cooldown = CreateFrame("Cooldown", nil, frame)
    frame.cooldown = cooldown
    cooldown:Hide()

    P.Point(cooldown, "TOPLEFT", frame, CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
    P.Point(cooldown, "BOTTOMRIGHT", frame, -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    cooldown:SetReverse(true)
    cooldown:SetDrawEdge(false)
    cooldown:SetSwipeTexture(Cell.vars.whiteTexture)
    cooldown:SetSwipeColor(0, 0, 0, 0.77)
    -- cooldown:SetEdgeTexture([[Interface\Cooldown\UI-HUD-ActionBar-SecondaryCooldown]])

    -- cooldown text
    cooldown:SetHideCountdownNumbers(true)
    -- disable omnicc
    cooldown.noCooldownCount = true
    -- prevent some dirty addons from adding cooldown text
    cooldown.ShowCooldown = cooldown.SetCooldown
    cooldown.SetCooldown = nil
end

-------------------------------------------------
-- SetCooldownStyle
-------------------------------------------------
local function Shared_SetCooldownStyle(frame, style, noIcon)
    if frame.style == style then return end

    if frame.cooldown then
        frame.cooldown:SetParent(nil)
        frame.cooldown:Hide()
    end

    frame.style = style

    if style == "CLOCK" then
        Shared_CreateCooldown_Clock(frame)
    else
        if noIcon then
            Shared_CreateCooldown_Vertical_NoIcon(frame)
        else
            Shared_CreateCooldown_Vertical(frame)
        end
    end
end

--------------------------------------------------
-- glow
--------------------------------------------------
---@type function
local ButtonGlow_Start = LCG.ButtonGlow_Start
---@type function
local ButtonGlow_Stop = LCG.ButtonGlow_Stop
---@type function
local PixelGlow_Start = LCG.PixelGlow_Start
---@type function
local PixelGlow_Stop = LCG.PixelGlow_Stop
---@type function
local AutoCastGlow_Start = LCG.AutoCastGlow_Start
---@type function
local AutoCastGlow_Stop = LCG.AutoCastGlow_Stop
---@type function
local ProcGlow_Start = LCG.ProcGlow_Start
---@type function
local ProcGlow_Stop = LCG.ProcGlow_Stop

local StartGlow = {
    ["none"] = function(frame)
    end,
    ["normal"] = function(frame)
        ButtonGlow_Start(frame, frame.glowOptions.color)
    end,
    ["pixel"] = function(frame)
        PixelGlow_Start(frame, frame.glowOptions.color, frame.glowOptions.N, frame.glowOptions.frequency, frame.glowOptions.length, frame.glowOptions.thickness)
    end,
    ["shine"] = function(frame)
        AutoCastGlow_Start(frame, frame.glowOptions.color, frame.glowOptions.N, frame.glowOptions.frequency, frame.glowOptions.scale)
    end,
    ["proc"] = function(frame)
        ProcGlow_Start(frame, frame.glowOptions)
    end,
}

local StopGlow = {
    ["none"] = function(frame)
    end,
    ["normal"] = ButtonGlow_Stop,
    ["pixel"] = PixelGlow_Stop,
    ["shine"] = AutoCastGlow_Stop,
    ["proc"] = ProcGlow_Stop,
}

local GlowLitNow -- glow timing, defined below

local function Shared_SetupGlow(frame, glowOptions)
    frame.glowType = glowOptions[1]
    frame.glowOptions = {}

    ButtonGlow_Stop(frame)
    PixelGlow_Stop(frame)
    AutoCastGlow_Stop(frame)
    ProcGlow_Stop(frame)

    frame.StartGlow = StartGlow[strlower(frame.glowType)]
    frame.StopGlow = StopGlow[strlower(frame.glowType)]

    if frame.glowType == "Normal" then
        frame.glowOptions.color = glowOptions[2]
    elseif frame.glowType == "Pixel" then
        frame.glowOptions.color = glowOptions[2]
        frame.glowOptions.N = glowOptions[3]
        frame.glowOptions.frequency = glowOptions[4]
        frame.glowOptions.length = glowOptions[5]
        frame.glowOptions.thickness = glowOptions[6]
    elseif frame.glowType == "Shine" then
        frame.glowOptions.color = glowOptions[2]
        frame.glowOptions.N = glowOptions[3]
        frame.glowOptions.frequency = glowOptions[4]
        frame.glowOptions.scale = glowOptions[5]
    elseif frame.glowType == "Proc" then
        frame.glowOptions = {color = glowOptions[2], duration = glowOptions[3], startAnim = false}
    end

    if frame.glowType ~= "None" then
        -- timed glows (buff rect / block): see GlowLitNow -- a windowed one is left to the
        -- OnUpdate (Shared_SetGlowWindow), "none" never starts
        if GlowLitNow(frame) then
            frame:StartGlow()
        end
        if not frame._sizeChangedHooked then
            frame._sizeChangedHooked = true
            frame:HookScript("OnSizeChanged", function()
                if GlowLitNow(frame) then
                    frame:StartGlow()
                end
            end)
        end
    end
end

-- Glow timing (every indicator with a 發光 section: icon / icons / bar / bars / rect / block /
-- blocks and the built-in cooldown rows -- frame.glowTiming stays nil on everything else,
-- e.g. the glow indicator, which means "lit while the indicator is up", as it always was):
--   "none"     = never lit
--   "aura"     = lit while the indicator is up
--   "pandemic" = lit only inside the Pandemic window
-- On the container path the ENGINE decides the window (AuraDisplay StyleGlow,
-- AddPandemicRegion); here -- options preview and manual fallback -- "the last 30%" stands
-- in for it, same as the Pandemic colour band, and independent of whether that colour is on.
-- (The options page only offers "pandemic" to container-path indicators; a manual-path one
-- that still receives it gets the same 30% stand-in rather than an error.)
-- The options PREVIEW (frame._isPreview, set by the Indicators page): "aura" is lit the
-- whole time, as in game; "pandemic" blinks 2s lit / 2s dark instead of waiting for the
-- window, so the player sees the picked glow right away and keeps seeing it.
local function GlowWindowed(frame)
    return frame.glowTiming == "pandemic"
end

-- the preview flag lives on whatever frame the Indicators page ran SetOnUpdate on: the
-- indicator itself, or -- for the row types (icons / bars / blocks) -- possibly only the row.
-- Manual path only: GetParent() is our own frame here, never an engine button.
local function IsPreview(frame)
    if frame._isPreview then return true end
    local parent = frame:GetParent()
    return parent and parent._isPreview == true or false
end

-- whether the glow should be showing right now (forward-declared above SetupGlow)
GlowLitNow = function(frame)
    if frame.glowTiming == "none" then return false end
    if GlowWindowed(frame) then return frame._glowWindow == true end
    return true
end

-- "inside the glow window" from the running countdown; callers only ask when GlowWindowed
local function GlowWindowNow(frame)
    if IsPreview(frame) then
        -- 2s lit / 2s dark from the start of the preview cycle: lit first, so a type change
        -- (which restarts the cycle) shows the new glow immediately
        return ((frame._duration - frame._remain) % 4) < 2
    end
    return frame._remain <= frame._duration * 0.3
end

local function Shared_SetGlowWindow(frame, now)
    now = now and true or false
    if frame._glowWindow == now then return end
    frame._glowWindow = now
    if not frame.StartGlow or frame.glowType == "None" or not GlowWindowed(frame) then return end
    if now then frame:StartGlow() else frame:StopGlow() end
end

-- the OnUpdate hook: re-decide the window, only for windowed glows
local function Shared_UpdateGlowWindow(frame)
    if GlowWindowed(frame) then
        Shared_SetGlowWindow(frame, GlowWindowNow(frame))
    end
end

local function Shared_SetGlowTiming(frame, timing)
    if timing ~= "none" and timing ~= "pandemic" then timing = "aura" end
    frame.glowTiming = timing
    if not frame.StartGlow or frame.glowType == "None" then return end
    if GlowLitNow(frame) then
        frame:StartGlow()
    else
        frame:StopGlow()
    end
end

-- a hidden indicator is out of its window; the next SetCooldown's tick re-decides
local function Shared_GlowWindowOnHide(frame)
    Shared_SetGlowWindow(frame, false)
end

-- a new countdown: no window yet (the options preview restarts its blink from lit, see
-- GlowWindowNow); the caller's OnUpdate re-decides on its first tick
local function Shared_ResetGlowWindow(frame)
    if IsPreview(frame) then frame._glowWindow = nil end
end

function I.Glow_SetupForChildren(parent, glowOptions)
    for _, child in ipairs(parent) do
        child:SetupGlow(glowOptions)
    end
end

-- row types (icons / bars / blocks, the built-in cooldown rows): the timing goes to every
-- child that has one. A container-backed row has no children left (DiscardFallbackIcons),
-- and the container reads glowTiming through ConfigureContainer instead.
function I.Glow_SetTimingForChildren(parent, timing)
    for _, child in ipairs(parent) do
        if child.SetGlowTiming then
            child:SetGlowTiming(timing)
        end
    end
end

-------------------------------------------------
-- Icon_OnUpdate
-------------------------------------------------
local function Icon_OnUpdate(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end
    -- glow timing (BarIcon): ahead of the threshold early-out, which would skip it for
    -- as long as the countdown text is hidden
    Shared_UpdateGlowWindow(frame)

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0
        -- color
        if Cell.vars.iconDurationColors then
            if frame._remain < Cell.vars.iconDurationColors[3][4] then
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[3][1], Cell.vars.iconDurationColors[3][2], Cell.vars.iconDurationColors[3][3])
            elseif frame._remain < (Cell.vars.iconDurationColors[2][4] * frame._duration) then
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[2][1], Cell.vars.iconDurationColors[2][2], Cell.vars.iconDurationColors[2][3])
            else
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[1][1], Cell.vars.iconDurationColors[1][2], Cell.vars.iconDurationColors[1][3])
            end
        else
            frame.duration:SetTextColor(frame.duration.r, frame.duration.g, frame.duration.b)
        end
    end

    -- format
    if frame._remain > 60 then
        frame.duration:SetFormattedText("%dm", frame._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            frame.duration:SetFormattedText("%d", ceil(frame._remain))
        else
            if Cell.vars.iconDurationDecimal and frame._remain < Cell.vars.iconDurationDecimal then
                frame.duration:SetFormattedText("%.1f", frame._remain)
            else
                frame.duration:SetFormattedText("%d", frame._remain)
            end
        end
    end
end

local function Icon_OnUpdate_ElapsedTime(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0
        -- color
        if Cell.vars.iconDurationColors then
            if frame._remain < Cell.vars.iconDurationColors[3][4] then
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[3][1], Cell.vars.iconDurationColors[3][2], Cell.vars.iconDurationColors[3][3])
            elseif frame._remain < (Cell.vars.iconDurationColors[2][4] * frame._duration) then
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[2][1], Cell.vars.iconDurationColors[2][2], Cell.vars.iconDurationColors[2][3])
            else
                frame.duration:SetTextColor(Cell.vars.iconDurationColors[1][1], Cell.vars.iconDurationColors[1][2], Cell.vars.iconDurationColors[1][3])
            end
        else
            frame.duration:SetTextColor(frame.duration.r, frame.duration.g, frame.duration.b)
        end
    end

    -- format
    frame._elapsedTime = GetTime() - frame._start
    if frame._elapsedTime > frame._duration then frame._elapsedTime = frame._duration end

    if frame._elapsedTime > 60 then
        frame.duration:SetFormattedText("%dm", frame._elapsedTime / 60)
    else
        frame.duration:SetFormattedText("%d", frame._elapsedTime)
    end
end

-------------------------------------------------
-- Midnight 12.0.0+: C-level cooldown display via DurationObject
-- These methods use GetAuraDuration → DurationObject → SetCooldownFromDurationObject
-- (BorderIcon) or EvaluateElapsedPercent (BarIcon). No Lua arithmetic on secret values.
-- APIs return nil for expired/invalid auras (no pcall needed).
-------------------------------------------------
local _GetAuraDuration = C_UnitAuras and C_UnitAuras.GetAuraDuration
local _GetAuraAppDisplayCount = C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount

-- BorderIcon: SetCooldownFromAura — drives CooldownFrame with DurationObject
local function BorderIcon_SetCooldownFromAura(frame, unit, auraInstanceID, texture, refreshing)
    -- Icon and stack
    frame.icon:SetTexture(texture)
    if _GetAuraAppDisplayCount then
        local displayCount = _GetAuraAppDisplayCount(unit, auraInstanceID)
        frame.stack:SetText(displayCount and _StackText(displayCount) or "")
    else
        frame.stack:SetText("")
    end

    -- Cooldown swipe via DurationObject
    -- Swipe color defaults to black; UnitButton.lua overrides border/swipe color
    -- for dispel types via bracket curves after this call.
    local durObj = _GetAuraDuration and _GetAuraDuration(unit, auraInstanceID)
    if durObj and frame.cooldown and frame.cooldown._SetCooldown
        and frame.cooldown.SetCooldownFromDurationObject then
        local style = frame.animationStyle or "border"
        frame.cooldown:SetDrawSwipe(true)
        frame.cooldown:SetReverse(true)
        BorderIcon_ApplySweep(frame, style)
        frame.cooldown:SetCooldownFromDurationObject(durObj, true)
        -- Apply font settings once (cached via _countdownFontApplied flag)
        if not frame._countdownFontApplied then
            ApplyCountdownFont(frame, frame._durationFont)
            frame._countdownFontApplied = true
        end
        ApplyCountdownFormat(frame)
        -- Keep border visible as base color (caller sets color); black swipe fills over it
        frame.cooldown:Show()
        if style == "vertical" then
            VerticalMask_ArmFromDuration(frame.vMask, durObj)
        else
            VerticalMask_Clear(frame.vMask)
        end
    else
        -- No cooldown animation — show static border
        frame.border:Show()
        local fixed = frame.fixedBorderColor
        if fixed then
            frame.border:SetColorTexture(fixed[1], fixed[2], fixed[3])
        else
            frame.border:SetColorTexture(0, 0, 0)
        end
        frame.cooldown:Hide()
        VerticalMask_Clear(frame.vMask)
    end

    -- Duration text hidden on Midnight (SetFormattedText produces invisible output with secrets)
    frame.duration:Hide()
    frame:SetScript("OnUpdate", nil)
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

-- BarIcon: SetCooldownFromAura — CooldownFrame overlay for clock-swipe animation.
-- DurationObject:EvaluateElapsedPercent/EvaluateRemainingPercent both error in tainted
-- combat contexts, so StatusBar can't be driven by DurationObject directly.
-- NOTE: Built-in indicators (debuffs, defensives, externals) use BorderIcon on Midnight.
-- This BarIcon path remains for user-created custom indicators that use BarIcon.
local function BarIcon_SetCooldownFromAura(frame, unit, auraInstanceID, texture, refreshing)
    frame.icon:SetTexture(texture)
    if _GetAuraAppDisplayCount then
        local displayCount = _GetAuraAppDisplayCount(unit, auraInstanceID)
        frame.stack:SetText(displayCount and _StackText(displayCount) or "")
    else
        frame.stack:SetText("")
    end

    local durObj = _GetAuraDuration and _GetAuraDuration(unit, auraInstanceID)
    if durObj and frame.animationStyle == "none" then
        durObj = nil
    end
    if durObj then
        if not frame._midnightCooldown then
            local cd = CreateFrame("Cooldown", nil, frame)
            cd:SetAllPoints(frame.icon)
            cd:SetFrameLevel(frame:GetFrameLevel() + 5)
            cd:SetSwipeTexture(Cell.vars.whiteTexture)
            cd:SetSwipeColor(0, 0, 0)
            cd:SetDrawEdge(false)
            cd:SetReverse(true)
            cd:SetHideCountdownNumbers(true)
            cd.noCooldownCount = true
            frame._midnightCooldown = cd
        end
        if frame._midnightCooldown.SetCooldownFromDurationObject then
            frame._midnightCooldown:SetCooldownFromDurationObject(durObj, false)
            frame._midnightCooldown:Show()
        end
    else
        if frame._midnightCooldown then frame._midnightCooldown:Hide() end
    end

    frame.cooldown:Hide()
    frame.duration:Hide()
    local fixed = frame.fixedBorderColor
    if fixed then
        frame:SetBackdropColor(fixed[1], fixed[2], fixed[3])
    else
        frame:SetBackdropColor(0, 0, 0)
    end
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

-------------------------------------------------
-- CreateAura_BorderIcon
-------------------------------------------------
local function BorderIcon_SetCooldown(frame, start, duration, debuffType, texture, count, refreshing, useElapsedTime)
    local r, g, b
    if frame.fixedBorderColor then
        r, g, b = frame.fixedBorderColor[1], frame.fixedBorderColor[2], frame.fixedBorderColor[3]
    elseif debuffType then
        r, g, b = I.GetDebuffTypeColor(debuffType)
    else
        r, g, b = 0, 0, 0
    end

    if duration == 0 then
        frame.border:Show()
        frame.border:SetColorTexture(r, g, b)
        frame.cooldown:Hide()
        VerticalMask_Clear(frame.vMask)
        frame.duration:Hide()
        frame:SetScript("OnUpdate", nil)
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._elapsed = nil
        frame._threshold = nil
        frame._elapsedTime = nil
    else
        local style = frame.animationStyle or "border"
        -- ⚠ The COLOUR lives on the static ring and the sweep is the black that eats
        -- it -- not the other way round. This used to paint a coloured sweep over a
        -- hidden border, which disagreed with BOTH the secret path in this same file
        -- (SetCooldownFromAura) and the AuraContainer path that actually renders these
        -- indicators in game (AuraDisplay.StyleButton). The preview looked inverted
        -- against the frames it was previewing.
        frame.border:Show()
        frame.border:SetColorTexture(r, g, b)
        frame.cooldown:SetDrawSwipe(true)
        frame.cooldown:SetReverse(true)
        BorderIcon_ApplySweep(frame, style)
        frame.cooldown:Show()
        frame.cooldown:_SetCooldown(start, duration)
        if Cell.isMidnight and not frame._countdownFontApplied then
            ApplyCountdownFont(frame, frame._durationFont)
            frame._countdownFontApplied = true
        end
        if Cell.isMidnight then ApplyCountdownFormat(frame) end

        if style == "vertical" then
            VerticalMask_Arm(frame.vMask, start, duration)
        else
            VerticalMask_Clear(frame.vMask)
        end

        if Cell.isMidnight then
            -- Midnight: the countdown is rendered by Blizzard's built-in cooldown numbers
            -- (toggled via SetHideCountdownNumbers in BorderIcon_ShowDuration). Cell's own
            -- duration FontString + OnUpdate MUST stay off here, otherwise both render and
            -- overlap -- e.g. Blizzard "29分" (localized, rounds up) on top of Cell's "28m"
            -- (literal "m", truncated). This keeps the non-secret SetCooldown path consistent
            -- with the secret SetCooldownFromAura path, which already shows only Blizzard's.
            frame.duration:Hide()
            frame:SetScript("OnUpdate", nil)
            frame._start = nil
            frame._duration = nil
            frame._remain = nil
            frame._elapsed = nil
            frame._threshold = nil
            frame._elapsedTime = nil
        else
            if not frame.showDuration then
                frame.duration:Hide()
            else
                if frame.showDuration == true then
                    frame._threshold = duration
                elseif frame.showDuration >= 1 then
                    frame._threshold = frame.showDuration
                else -- < 1
                    frame._threshold = frame.showDuration * duration
                end
                frame.duration:Show()
            end

            if frame.showDuration then
                frame._start = start
                frame._duration = duration
                frame._elapsed = 0.1 -- update immediately
                frame:SetScript("OnUpdate", useElapsedTime and Icon_OnUpdate_ElapsedTime or Icon_OnUpdate)
            end
        end
    end

    frame.icon:SetTexture(texture)
    frame.stack:SetText(_StackText(count))
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

local function BorderIcon_SetBorder(frame, thickness)
    P.ClearPoints(frame.iconFrame)
    P.Point(frame.iconFrame, "TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
    P.Point(frame.iconFrame, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
end

-- Fixed layering, re-asserted on every pass because SetFrameLevel stores an ABSOLUTE
-- number and the indicator's own level moves with its frameLevel setting:
--   L+1  the sweep, for "border" (under the icon -> only the ring shows it)
--   L+2  the icon
--   L+3  the vertical mask
--   L+4  the sweep, for "clock" (over the icon -> the sweep IS what you see)
--   L+5  stack / countdown text, always on top of both animations
function BorderIcon_ApplySweep(frame, style)
    local base = frame:GetFrameLevel()

    frame.iconFrame:SetFrameLevel(base + 2)
    frame.vMask:SetFrameLevel(base + 3)
    frame.textFrame:SetFrameLevel(base + 5)

    local cd = frame.cooldown
    if not cd then return end

    cd:ClearAllPoints()
    if style == "clock" then
        cd:SetAllPoints(frame.iconFrame)
        cd:SetFrameLevel(base + 4)
        -- not opaque: the whole point of this style is watching the icon behind it
        cd:SetSwipeColor(0, 0, 0, 0.77)
    else
        cd:SetAllPoints(frame)
        cd:SetFrameLevel(base + 1)
        --! "border" eats the coloured ring outright. For the other styles the swipe is
        --! made INVISIBLE rather than switched off -- the Cooldown still has to run,
        --! because it is what draws Blizzard's countdown numbers and what the previews
        --! loop on through OnCooldownDone.
        cd:SetSwipeColor(0, 0, 0, style == "border" and 1 or 0)
    end
end

-- ⚠ used to be a no-op, which is why the animation option had no effect on the
-- preview button (the preview is the only place BorderIcon carries a pool).
local function BorderIcon_ShowAnimation(frame, style)
    frame.animationStyle = I.NormalizeAnimationStyle(style, frame.animationStyle or "border")
    if frame.animationStyle ~= "vertical" then
        VerticalMask_Clear(frame.vMask)
    end
    BorderIcon_ApplySweep(frame, frame.animationStyle)
end

-- value = the layout's "borderColor" entry (see I.GetFixedBorderColor). Takes effect on the
-- next SetCooldown, which is where the ring gets painted.
local function Icon_SetBorderColor(frame, borderColor)
    frame.fixedBorderColor = I.GetFixedBorderColor(borderColor)
end

local function BorderIcon_ShowDuration(frame, show)
    frame.showDuration = show
    if Cell.isMidnight and frame.cooldown and frame.cooldown.SetHideCountdownNumbers then
        -- Midnight: Cell's duration text is always hidden (produces invisible output
        -- with secrets). Only toggle Blizzard's built-in countdown.
        frame.duration:Hide()
        frame.cooldown:SetHideCountdownNumbers(not show)
    else
        -- Pre-Midnight: use Cell's own duration text
        if show then
            frame.duration:Show()
        else
            frame.duration:Hide()
        end
    end
end

local function BorderIcon_UpdatePixelPerfect(frame)
    P.Resize(frame)
    P.Repoint(frame)
    P.Repoint(frame.iconFrame)
    BorderIcon_ApplySweep(frame, frame.animationStyle or "border")
    P.Repoint(frame.stack)
    P.Repoint(frame.duration)
end

function I.CreateAura_BorderIcon(name, parent, borderSize)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:Hide()
    -- frame:SetSize(11, 11)
    frame:SetBackdrop({bgFile = Cell.vars.whiteTexture})
    frame:SetBackdropColor(0, 0, 0, 0.85)

    local border = frame:CreateTexture(name.."Border", "BORDER")
    frame.border = border
    border:SetAllPoints(frame)
    border:Hide()

    local cooldown = CreateFrame("Cooldown", name.."Cooldown", frame)
    frame.cooldown = cooldown
    cooldown:SetAllPoints(frame)
    cooldown:SetSwipeTexture(Cell.vars.whiteTexture)
    cooldown:SetSwipeColor(1, 1, 1)
    cooldown:SetHideCountdownNumbers(true)
    -- Midnight: set abbreviation threshold once at creation (shows "1m" above 60s)
    if Cell.isMidnight and cooldown.SetCountdownAbbrevThreshold then
        cooldown:SetCountdownAbbrevThreshold(60)
    end
    -- disable omnicc
    cooldown.noCooldownCount = true
    -- prevent some addons from adding cooldown text
    cooldown._SetCooldown = cooldown.SetCooldown
    cooldown.SetCooldown = nil

    local iconFrame = CreateFrame("Frame", name.."IconFrame", frame)
    frame.iconFrame = iconFrame
    P.Point(iconFrame, "TOPLEFT", frame, "TOPLEFT", borderSize, -borderSize)
    P.Point(iconFrame, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -borderSize, borderSize)
    iconFrame:SetFrameLevel(frame:GetFrameLevel() + 2) -- see BorderIcon_ApplySweep

    local icon = iconFrame:CreateTexture(name.."Icon", "ARTWORK")
    frame.icon = icon
    icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    icon:SetAllPoints(iconFrame)

    -- "vertical" animation: covers the ICON, not the ring, so the dispel colour on
    -- the ring stays readable while the mask falls. Above iconFrame or the icon
    -- texture would cover it (a child frame always draws over the parent's layers).
    frame.vMask = CreateVerticalMask(frame, iconFrame, frame:GetFrameLevel() + 3)

    -- ⚠ Text goes ABOVE both animations, for the same reason: on the container path the
    -- countdown and stack sit at base+6/+7 while the mask is at base+3, so if these
    -- stayed on iconFrame the preview would dim its own numbers and in-game would not.
    local textFrame = CreateFrame("Frame", nil, frame)
    frame.textFrame = textFrame
    textFrame:SetAllPoints(iconFrame)
    textFrame:SetFrameLevel(frame:GetFrameLevel() + 5)

    frame.stack = textFrame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    frame.duration = textFrame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")

    local ag = frame:CreateAnimationGroup()
    frame.ag = ag
    local t1 = ag:CreateAnimation("Translation")
    t1:SetOffset(0, 5)
    t1:SetDuration(0.1)
    t1:SetOrder(1)
    t1:SetSmoothing("OUT")
    local t2 = ag:CreateAnimation("Translation")
    t2:SetOffset(0, -5)
    t2:SetDuration(0.1)
    t2:SetOrder(2)
    t2:SetSmoothing("IN")

    frame.SetFont = Shared_SetFont
    frame.SetBorder = BorderIcon_SetBorder
    frame.SetCooldown = BorderIcon_SetCooldown
    frame.SetCooldownFromAura = BorderIcon_SetCooldownFromAura
    frame.ShowDuration = BorderIcon_ShowDuration
    frame.ShowAnimation = BorderIcon_ShowAnimation
    frame.SetBorderColor = Icon_SetBorderColor
    -- BarIcon-compatible methods (no-ops for BorderIcon, needed when used as
    -- cooldown indicator child frames which call these on all children)
    frame.ShowStack = function() end
    frame.SetupGlow = function() end
    frame.SetGlowTiming = function() end
    frame.UpdatePixelPerfect = BorderIcon_UpdatePixelPerfect

    return frame
end

-------------------------------------------------
-- CreateAura_BarIcon
-------------------------------------------------
-- a windowed glow with the countdown text off: Icon_OnUpdate is not running, so this keeps
-- the window ticking on its own (the glow window only -- no text)
local function BarIcon_OnUpdate_Glow(frame)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end
    Shared_UpdateGlowWindow(frame)
end

local function BarIcon_SetCooldown(frame, start, duration, debuffType, texture, count, refreshing)
    if duration == 0 then
        Shared_SetGlowWindow(frame, false) -- no duration, no window
        frame.cooldown:Hide()
        frame.duration:Hide()
        frame.stack:SetParent(frame)
        frame:SetScript("OnUpdate", nil)
        frame._start = nil
        frame._duration = nil
        frame._threshold = nil
        frame._remain = nil
        frame._elapsed = nil
    else
        if frame.showAnimation then
            frame.cooldown:ShowCooldown(start, duration, nil, texture, debuffType)
            --! in "border" mode the sweep sits UNDER the icon frame, so hanging the text
            --! off it would bury the numbers behind the icon
            local textHost = (frame.animationStyle == "border" and frame.iconFrame) or frame.cooldown
            frame.duration:SetParent(textHost)
            frame.stack:SetParent(textHost)
        else
            frame.cooldown:Hide()
            frame.duration:SetParent(frame)
            frame.stack:SetParent(frame)
        end

        if not frame.showDuration then
            frame.duration:Hide()
        else
            if frame.showDuration == true then
                frame._threshold = duration
            elseif frame.showDuration >= 1 then
                frame._threshold = frame.showDuration
            else -- < 1
                frame._threshold = frame.showDuration * duration
            end
            frame.duration:Show()
        end

        if frame.showDuration then
            frame._start = start
            frame._duration = duration
            Shared_ResetGlowWindow(frame)
            frame._elapsed = 0.1 -- update immediately
            frame:SetScript("OnUpdate", Icon_OnUpdate)
        elseif GlowWindowed(frame) then
            -- no countdown text, but the glow window still needs a tick
            frame._start = start
            frame._duration = duration
            Shared_ResetGlowWindow(frame)
            frame:SetScript("OnUpdate", BarIcon_OnUpdate_Glow)
        end
    end

    if frame.fixedBorderColor then
        frame:SetBackdropColor(frame.fixedBorderColor[1], frame.fixedBorderColor[2], frame.fixedBorderColor[3])
    elseif debuffType then
        frame:SetBackdropColor(I.GetDebuffTypeColor(debuffType))
    else
        frame:SetBackdropColor(0, 0, 0)
    end

    frame.icon:SetTexture(texture)
    frame.stack:SetText(_StackText(count))
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

-- Accepts the new style string and the old boolean (QuickAssist still passes a
-- boolean). "vertical"/"clock" swap the whole cooldown widget through
-- Shared_SetCooldownStyle, which is the same switch CELL_COOLDOWN_STYLE used to do
-- globally -- it is now per indicator.
-- "border" needs the icon ABOVE the sweep, so that only the 1px backdrop border
-- animates. Created lazily and ONLY for that style: QuickAssist and the buff-tracker
-- BarIcons never ask for it, and moving their icon into a frame would put it above the
-- vertical mask (a child frame) and hide the mask completely.
local function BarIcon_EnsureIconFrame(frame)
    if not frame.iconFrame then
        local f = CreateFrame("Frame", nil, frame)
        frame.iconFrame = f
        f:SetAllPoints(frame)
        frame.icon:SetParent(f) -- its points anchor to `frame`, so they still resolve
    end
    return frame.iconFrame
end

local function BarIcon_ShowAnimation(frame, style)
    -- a BarIcon is built with the global CELL_COOLDOWN_STYLE, so that is what a bare
    -- "on" means for this widget
    local current = frame.animationStyle
        or (frame.style == "CLOCK" and "clock" or "vertical")
    style = I.NormalizeAnimationStyle(style, current)
    frame.animationStyle = style
    frame.showAnimation = style ~= "none"

    if style == "none" then
        frame.cooldown:Hide()
        return
    end

    local base = frame:GetFrameLevel()

    if style == "vertical" then
        -- the mask belongs OVER the icon
        if frame.iconFrame then frame.iconFrame:SetFrameLevel(base) end
        Shared_SetCooldownStyle(frame, "VERTICAL")
        frame.cooldown:SetFrameLevel(base + 1)
        frame.cooldown:Show()
        return
    end

    --! ⚠ Both remaining styles reuse the CLOCK widget, so Shared_SetCooldownStyle
    --! early-returns when switching BETWEEN them -- every difference has to be re-applied
    --! here by hand, or "clock" would keep the border geometry it inherited.
    --! P.ClearPoints, not ClearAllPoints: it also empties frame.points, so a later
    --! P.Repoint (UpdatePixelPerfect) cannot drag the widget back to its creation anchors.
    Shared_SetCooldownStyle(frame, "CLOCK")
    P.ClearPoints(frame.cooldown)
    frame.cooldown:SetFrameLevel(base + 1)

    if style == "border" then
        frame.cooldown:SetAllPoints(frame) -- the backdrop border too, not just the icon
        frame.cooldown:SetSwipeColor(0, 0, 0, 1)
        BarIcon_EnsureIconFrame(frame):SetFrameLevel(base + 2)
    else -- clock: back to the inset sweep, over the icon
        P.Point(frame.cooldown, "TOPLEFT", frame, CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        P.Point(frame.cooldown, "BOTTOMRIGHT", frame, -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
        frame.cooldown:SetSwipeColor(0, 0, 0, 0.77)
        if frame.iconFrame then frame.iconFrame:SetFrameLevel(base) end
    end

    frame.cooldown:Show()
end

local function BarIcon_UpdatePixelPerfect(frame)
    P.Resize(frame)
    P.Repoint(frame)
    P.Repoint(frame.icon)
    P.Repoint(frame.stack)
    P.Repoint(frame.duration)
    P.Repoint(frame.cooldown)
    if frame.cooldown.spark then
        P.Resize(frame.cooldown.spark)
    end
end

function I.CreateAura_BarIcon(name, parent)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:Hide()
    -- frame:SetSize(11, 11)
    frame:SetBackdrop({bgFile = Cell.vars.whiteTexture})
    frame:SetBackdropColor(0, 0, 0, 1)

    local icon = frame:CreateTexture(name and name.."Icon", "ARTWORK")
    frame.icon = icon
    -- icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    P.Point(icon, "TOPLEFT", frame, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
    P.Point(icon, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    -- icon:SetDrawLayer("ARTWORK", 1)

    frame.stack = frame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    frame.duration = frame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")

    local ag = frame:CreateAnimationGroup()
    frame.ag = ag
    local t1 = ag:CreateAnimation("Translation")
    t1:SetOffset(0, 5)
    t1:SetDuration(0.1)
    t1:SetOrder(1)
    t1:SetSmoothing("OUT")
    local t2 = ag:CreateAnimation("Translation")
    t2:SetOffset(0, -5)
    t2:SetDuration(0.1)
    t2:SetOrder(2)
    t2:SetSmoothing("IN")

    frame.SetFont = Shared_SetFont
    frame.SetCooldown = BarIcon_SetCooldown
    frame.SetCooldownFromAura = BarIcon_SetCooldownFromAura
    frame.ShowDuration = Shared_ShowDuration
    frame.ShowStack = Shared_ShowStack
    frame.ShowAnimation = BarIcon_ShowAnimation
    frame.SetBorderColor = Icon_SetBorderColor
    frame.SetupGlow = Shared_SetupGlow
    frame.SetGlowTiming = Shared_SetGlowTiming
    frame.UpdatePixelPerfect = BarIcon_UpdatePixelPerfect

    Shared_SetCooldownStyle(frame, CELL_COOLDOWN_STYLE)

    frame:SetScript("OnSizeChanged", ReCalcTexCoord)
    -- set here, at creation, so later HookScript("OnHide") callers are unaffected (as rect)
    frame:SetScript("OnHide", Shared_GlowWindowOnHide)

    -- frame:SetScript("OnEnter", function()
        -- local f = frame
        -- repeat
        --     f = f:GetParent()
        -- until f:IsObjectType("button")
        -- f:GetScript("OnEnter")(f)
    -- end)

    return frame
end

-------------------------------------------------
-- CreateAura_Icons
-------------------------------------------------
local function Icons_UpdateSize(icons, numAuras)
    if not (icons.width and icons.orientation) then return end -- not init

    -- ⚠ An AuraContainer-backed indicator has had its legacy icon pool thrown away by
    -- I.DiscardFallbackIcons, which sets maxNum = 0 -- and Icons_SetNumPerLine clamps with
    -- min(numPerLine, maxNum), so numPerLine lands on 0 too. There is no grid left to
    -- measure, and the "lines" division below divides by it. Bail: every loop past this
    -- point is `for i = 1, maxNum` and would do nothing anyway.
    if not icons.numPerLine or icons.numPerLine <= 0 then return end

    if numAuras then -- call from I.CheckCustomIndicators or preview
        for i = numAuras + 1, icons.maxNum do
            icons[i]:Hide()
        end
    else
        numAuras = 0
        for i = 1, icons.maxNum do
            if icons[i]:IsShown() then
                numAuras = i
            else
                break
            end
        end
    end

    -- set size
    local lines = ceil(numAuras / icons.numPerLine)
    numAuras = min(numAuras, icons.numPerLine)

    if icons.isHorizontal then
        P.SetGridSize(icons, icons.width, icons.height, icons.spacingX, icons.spacingY, numAuras, lines)
    else
        P.SetGridSize(icons, icons.width, icons.height, icons.spacingX, icons.spacingY, lines, numAuras)
    end
end

local function Icons_SetNumPerLine(icons, numPerLine)
    icons.numPerLine = min(numPerLine, icons.maxNum)


    if icons.orientation then
        icons:SetOrientation(icons.orientation)
    -- else
    --     icons:UpdateSize()
    end
end

-- ⚠ Every legacy *_SetOrientation branches on these four strings with NO else, so an
-- unrecognised value leaves point1 nil and the next P.Point() throws
-- "Frame:SetPoint(): Usage:" -- the whole frame goes down instead of the layout degrading.
-- Reachable in practice: an indicator string imported from another Cell build, a layout saved
-- while an option existed that no longer does, or a hand-edited SavedVariables.
-- `default` exists because not every consumer supports all four (QuickAssist's bars are
-- vertical-only, so left-to-right would be just as nil-producing there).
local VALID_ORIENTATIONS = {
    ["left-to-right"] = true, ["right-to-left"] = true,
    ["top-to-bottom"] = true, ["bottom-to-top"] = true,
}
function I.SafeOrientation(orientation, default)
    if VALID_ORIENTATIONS[orientation] then return orientation end
    return default or "left-to-right"
end

local function Icons_SetOrientation(icons, orientation)
    orientation = I.SafeOrientation(orientation)
    icons.orientation = orientation

    local anchor = icons:GetPoint()
    assert(anchor, "[indicator] SetPoint must be called before SetOrientation")

    icons.isHorizontal = not strfind(orientation, "top")

    local point1, point2, x, y
    local newLinePoint2, newLineX, newLineY

    if orientation == "left-to-right" then
        if strfind(anchor, "^BOTTOM") then
            point1 = "BOTTOMLEFT"
            point2 = "BOTTOMRIGHT"
            newLinePoint2 = "TOPLEFT"
            y = 0
            newLineY = icons.spacingY
        else
            point1 = "TOPLEFT"
            point2 = "TOPRIGHT"
            newLinePoint2 = "BOTTOMLEFT"
            y = 0
            newLineY = -icons.spacingY
        end
        x = icons.spacingX
        newLineX = 0

    elseif orientation == "right-to-left" then
        if strfind(anchor, "^BOTTOM") then
            point1 = "BOTTOMRIGHT"
            point2 = "BOTTOMLEFT"
            newLinePoint2 = "TOPRIGHT"
            y = 0
            newLineY = icons.spacingY
        else
            point1 = "TOPRIGHT"
            point2 = "TOPLEFT"
            newLinePoint2 = "BOTTOMRIGHT"
            y = 0
            newLineY = -icons.spacingY
        end
        x = -icons.spacingX
        newLineX = 0

    elseif orientation == "top-to-bottom" then
        if strfind(anchor, "RIGHT$") then
            point1 = "TOPRIGHT"
            point2 = "BOTTOMRIGHT"
            newLinePoint2 = "TOPLEFT"
            x = 0
            newLineX = -icons.spacingX
        else
            point1 = "TOPLEFT"
            point2 = "BOTTOMLEFT"
            newLinePoint2 = "TOPRIGHT"
            x = 0
            newLineX = icons.spacingX
        end
        y = -icons.spacingY
        newLineY = 0

    elseif orientation == "bottom-to-top" then
        if strfind(anchor, "RIGHT$") then
            point1 = "BOTTOMRIGHT"
            point2 = "TOPRIGHT"
            newLinePoint2 = "BOTTOMLEFT"
            x = 0
            newLineX = -icons.spacingX
        else
            point1 = "BOTTOMLEFT"
            point2 = "TOPLEFT"
            newLinePoint2 = "BOTTOMRIGHT"
            x = 0
            newLineX = icons.spacingX
        end
        y = icons.spacingY
        newLineY = 0
    end

    for i = 1, icons.maxNum do
        P.ClearPoints(icons[i])
        if i == 1 then
            P.Point(icons[i], point1)
        elseif i % icons.numPerLine == 1 then
            P.Point(icons[i], point1, icons[i-icons.numPerLine], newLinePoint2, newLineX, newLineY)
        else
            P.Point(icons[i], point1, icons[i-1], point2, x, y)
        end
    end

    icons:UpdateSize()
end

local function Icons_SetSize(icons, width, height)
    icons.width = width
    icons.height = height

    for i = 1, icons.maxNum do
        icons[i]:SetSize(width, height)
        --! width & height P.Scaled
        icons[i].width = nil
        icons[i].height = nil
    end

    icons:UpdateSize()
end

local function Icons_SetSpacing(icons, spacing)
    icons.spacingX = spacing[1]
    icons.spacingY = spacing[2]

    if icons.orientation then
        icons:SetOrientation(icons.orientation)
    end
end

local function Icons_Hide(icons, hideAll)
    icons:_Hide()
    if hideAll then
        for i = 1, icons.maxNum do
            icons[i]:Hide()
        end
    end
end

local function Icons_SetFont(icons, ...)
    for i = 1, icons.maxNum do
        icons[i]:SetFont(...)
    end
end

local function Icons_ShowDuration(icons, show)
    for i = 1, icons.maxNum do
        icons[i]:ShowDuration(show)
    end
end

local function Icons_ShowStack(icons, show)
    for i = 1, icons.maxNum do
        icons[i]:ShowStack(show)
    end
end

local function Icons_ShowAnimation(icons, show)
    for i = 1, icons.maxNum do
        icons[i]:ShowAnimation(show)
    end
end

local function Icons_SetBorderColor(icons, borderColor)
    for i = 1, icons.maxNum do
        icons[i]:SetBorderColor(borderColor)
    end
end

local function Icons_UpdatePixelPerfect(icons)
    P.Repoint(icons)
    P.Resize(icons)
    for i = 1, icons.maxNum do
        icons[i]:UpdatePixelPerfect()
    end
end

function I.CreateAura_Icons(name, parent, num)
    local icons = CreateFrame("Frame", name, parent)
    icons:Hide()

    icons.indicatorType = "icons"
    icons.maxNum = num
    icons.numPerLine = num
    icons.spacingX = 0
    icons.spacingY = 0

    icons._SetSize = icons.SetSize
    icons.SetSize = Icons_SetSize
    icons._Hide = icons.Hide
    icons.Hide = Icons_Hide
    icons.SetFont = Icons_SetFont
    icons.UpdateSize = Icons_UpdateSize
    icons.SetOrientation = Icons_SetOrientation
    icons.SetSpacing = Icons_SetSpacing
    icons.SetNumPerLine = Icons_SetNumPerLine
    icons.ShowDuration = Icons_ShowDuration
    icons.ShowStack = Icons_ShowStack
    icons.ShowAnimation = Icons_ShowAnimation
    icons.SetBorderColor = Icons_SetBorderColor
    icons.SetupGlow = I.Glow_SetupForChildren
    icons.SetGlowTiming = I.Glow_SetTimingForChildren
    icons.UpdatePixelPerfect = Icons_UpdatePixelPerfect

    for i = 1, num do
        local name = name and name.."Icon"..i
        local frame = I.CreateAura_BarIcon(name, icons)
        icons[i] = frame
    end

    return icons
end

-------------------------------------------------
-- CreateAura_Text
-------------------------------------------------
local function Text_SetFont(frame, font, size, outline, shadow)
    font = F.GetFont(font)

    local flags
    if outline == "None" then
        flags = ""
    elseif outline == "Outline" then
        flags = "OUTLINE"
    else
        flags = "OUTLINE,MONOCHROME"
    end

    frame.text:SetFont(font, size, flags)

    if shadow then
        frame.text:SetShadowOffset(1, -1)
        frame.text:SetShadowColor(0, 0, 0, 1)
    else
        frame.text:SetShadowOffset(0, 0)
        frame.text:SetShadowColor(0, 0, 0, 0)
    end

    frame:SetSize(size, size)
end

local function Text_SetPoint(frame, point, relativeTo, relativePoint, x, y)
    frame.text:ClearAllPoints()
    frame.text:SetPoint(point)
    frame:_SetPoint(point, relativeTo, relativePoint, x, y)
    I.JustifyText(frame.text, point)
end

local function Text_SetDuration(frame, durationTbl)
    frame.durationTbl = durationTbl
end

local function Text_SetStack(frame, stack)
    frame.showStack = stack[1]
    frame.circledStackNums = stack[2]
end

local function Text_SetColors(frame, colors)
    frame.state = nil
    frame.colors = colors
end

-- The unified countdown-colour widget: {masterEnabled, base, {en,sec,col}, {en,sec,col}}.
-- Text indicators used to carry the legacy per-indicator `colors` table, but their settings
-- list only offers `durationColor` now -- so SetColors was never called, frame.colors stayed
-- nil, and Text_OnUpdateColor indexed it 10x a second. Normalise once here rather than at tick
-- rate; both threshold bands are in SECONDS (the legacy [2] band was a percentage).
local function Text_SetDurationColors(frame, dc)
    frame.state = nil
    if type(dc) ~= "table" then
        frame.durColors = nil
        return
    end
    local base = type(dc[2]) == "table" and dc[2] or {1, 1, 1, 1}
    if not dc[1] then -- master off: flat base, no bands
        frame.durColors = {base = base}
        return
    end
    local bands = {}
    for i = 3, 4 do
        local b = dc[i]
        if type(b) == "table" and b[1] and type(b[3]) == "table" then
            bands[#bands + 1] = {sec = tonumber(b[2]) or 0, col = b[3]}
        end
    end
    table.sort(bands, function(x, y) return x.sec < y.sec end) -- tightest threshold wins
    frame.durColors = {base = base, bands = bands}
end

local function Text_OnUpdateColor(frame)
    local dc = frame.durColors
    if dc then
        local want, state = dc.base, 0
        if dc.bands then
            for i = 1, #dc.bands do
                if frame._remain <= dc.bands[i].sec then
                    want, state = dc.bands[i].col, i
                    break
                end
            end
        end
        if frame.state ~= state then
            frame.state = state
            frame.text:SetTextColor(want[1], want[2] or 1, want[3] or 1, want[4] or 1)
        end
        return
    end

    -- Legacy `colors` shape, kept for layouts saved before the unified widget: [1] base,
    -- [2] {en, PERCENT of duration, col}, [3] {en, seconds, col}. Nothing populates it for
    -- text any more, so the nil check is what stops the spam if neither is configured.
    local c = frame.colors
    if not c then return end
    if c[3][1] and frame._remain <= c[3][2] then
        if frame.state ~= 3 then
            frame.state = 3
            frame.text:SetTextColor(c[3][3][1], c[3][3][2], c[3][3][3], c[3][3][4])
        end
    elseif c[2][1] and frame._remain <= frame._duration * c[2][2] then
        if frame.state ~= 2 then
            frame.state = 2
            frame.text:SetTextColor(c[2][3][1], c[2][3][2], c[2][3][3], c[2][3][4])
        end
    elseif frame.state ~= 1 then
        frame.state = 1
        frame.text:SetTextColor(c[1][1], c[1][2], c[1][3], c[1][4])
    end
end

local function Text_OnUpdateDuration(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end

    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0
        -- color
        Text_OnUpdateColor(frame)
    end

    -- format
    if frame._remain > 60 then
        frame.text:SetFormattedText(frame._count.."%dm", frame._remain/60)
    else
        if frame.durationTbl[2] then
            frame.text:SetFormattedText(frame._count.."%d", ceil(frame._remain))
        else
            if frame._remain < frame.durationTbl[3] then
                frame.text:SetFormattedText(frame._count.."%.1f", frame._remain)
            else
                frame.text:SetFormattedText(frame._count.."%d", frame._remain)
            end
        end
    end
end

local function Text_OnUpdate(frame, elapsed)
    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0

        frame._remain = frame._duration - (GetTime() - frame._start)
        -- update color
        Text_OnUpdateColor(frame)
    end
end

local circled = {"①","②","③","④","⑤","⑥","⑦","⑧","⑨","⑩","⑪","⑫","⑬","⑭","⑮","⑯","⑰","⑱","⑲","⑳","㉑","㉒","㉓","㉔","㉕","㉖","㉗","㉘","㉙","㉚","㉛","㉜","㉝","㉞","㉟","㊱","㊲","㊳","㊴","㊵","㊶","㊷","㊸","㊹","㊺","㊻","㊼","㊽","㊾","㊿"}
local function Text_SetCooldown(frame, start, duration, debuffType, texture, count)
    -- Secret stack count: can't compare or index circled[], pass directly to
    -- SetText (C-level, renders secret values safely)
    local isSecretCount = not F.IsValueNonSecret(count)

    if duration == 0 then
        -- always show stack
        if isSecretCount then
            frame.text:SetText(count)
        else
            count = count or 0
            count = count == 0 and 1 or count
            count = frame.circledStackNums and circled[count] or count
            frame.text:SetText(count)
        end
        frame.text:SetTextColor(frame.colors[1][1], frame.colors[1][2], frame.colors[1][3], frame.colors[1][4])
        frame:SetScript("OnUpdate", nil)
        frame._count = nil
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._elapsed = nil
    else
        frame._start = start
        frame._duration = duration

        if frame.durationTbl[1] then
            if isSecretCount then
                -- Can't concatenate secret with " "; skip stack prefix for duration text
                frame._count = ""
            else
                count = count or 0
                if frame.showStack and count ~= 0 then
                    if frame.circledStackNums then
                        frame._count = circled[count].." "
                    else
                        frame._count = count.." "
                    end
                else
                    frame._count = ""
                end
            end

            frame._elapsed = 0.1 -- update immediately
            frame:SetScript("OnUpdate", Text_OnUpdateDuration)
        else
            -- always show stack
            if isSecretCount then
                frame.text:SetText(count)
            else
                count = count or 0
                count = count == 0 and 1 or count
                if frame.circledStackNums then
                    frame.text:SetText(circled[count])
                else
                    frame.text:SetText(count)
                end
            end

            frame._elapsed = 0.1 -- update immediately
            frame:SetScript("OnUpdate", Text_OnUpdate)
        end
    end

    frame:Show()
end

function I.CreateAura_Text(name, parent)
    local frame = CreateFrame("Frame", name, parent)
    frame:Hide()
    frame.indicatorType = "text"

    local text = frame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    frame.text = text
    text:SetPoint("CENTER", 1, 0)

    frame.SetFont = Text_SetFont
    frame._SetPoint = frame.SetPoint
    frame.SetPoint = Text_SetPoint
    frame.SetCooldown = Text_SetCooldown
    frame.SetDuration = Text_SetDuration
    frame.SetStack = Text_SetStack
    frame.SetColors = Text_SetColors
    frame.SetDurationColors = Text_SetDurationColors

    return frame
end

-------------------------------------------------
-- CreateAura_Rect
-------------------------------------------------
local function Rect_SetFont(frame, font1, font2)
    I.SetFont(frame.stack, frame, unpack(font1))
    I.SetFont(frame.duration, frame, unpack(font2))
end

local function Rect_OnUpdateColor(frame)
    -- glow timing: the window stand-in (see GlowWindowNow), independent of the colour option
    Shared_UpdateGlowWindow(frame)
    -- Bands, most urgent first: seconds band > Pandemic > percent band > normal.
    -- A buff rect is drawn in game by an AuraContainer, where all three time-based layers are
    -- ENGINE-driven (AuraDisplay: the two bands are |T fills bound with SetDurationText on
    -- companion slots, Pandemic is AddPandemicRegion) and stack in this same order. This
    -- function only runs for the options preview and for the manual fallback when no
    -- container could be built -- and for debuff rects, which never left the manual path.
    -- fix from MiliUI: each type is a list now (F.GetTimeBands, smallest threshold first), so
    -- the first one the remaining time is under is the most urgent of its type.
    local hit
    for i, b in ipairs(frame._secBands) do
        if frame._remain <= b.thr then hit = b; frame._hitState = "s" .. i; break end
    end
    -- Pandemic (buff rects only). Neither the preview nor the manual fallback has the
    -- engine's window, so "the last 30%" stands in for it -- the usual carry-over cap.
    if not hit and frame.pandemic and frame._remain <= frame._duration * 0.3 then
        if frame.state ~= 4 then
            frame.state = 4
            local c = frame.pandemic
            frame.tex:SetColorTexture(c[1], c[2], c[3], c[4])
        end
        return
    end
    if not hit then
        for i, b in ipairs(frame._pctBands) do
            if frame._remain <= frame._duration * b.thr then hit = b; frame._hitState = "p" .. i; break end
        end
    end
    if hit then
        if frame.state ~= frame._hitState then
            frame.state = frame._hitState
            local c = hit.color
            frame.tex:SetColorTexture(c[1], c[2], c[3], c[4])
        end
    elseif frame.state ~= 1 then
        frame.state = 1
        frame.tex:SetColorTexture(frame.colors[1][1], frame.colors[1][2], frame.colors[1][3], frame.colors[1][4])
    end
end

local function Rect_OnUpdate(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end

    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0
        -- update color
        Rect_OnUpdateColor(frame)
    end

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    -- format
    if frame._remain > 60 then
        frame.duration:SetFormattedText("%dm", frame._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            frame.duration:SetFormattedText("%d", ceil(frame._remain))
        else
            if Cell.vars.iconDurationDecimal and frame._remain < Cell.vars.iconDurationDecimal then
                frame.duration:SetFormattedText("%.1f", frame._remain)
            else
                frame.duration:SetFormattedText("%d", frame._remain)
            end
        end
    end
end

local function Rect_SetCooldown(frame, start, duration, debuffType, texture, count)
    if duration == 0 then
        Shared_SetGlowWindow(frame, false) -- no duration, no window
        frame.tex:SetColorTexture(unpack(frame.colors[1]))
        frame:SetScript("OnUpdate", nil)
        frame.duration:Hide()
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._elapsed = nil
        frame._threshold = nil
    else
        if not frame.showDuration then
            frame._threshold = -1
            frame.duration:Hide()
        else
            if frame.showDuration == true then
                frame._threshold = duration
            elseif frame.showDuration >= 1 then
                frame._threshold = frame.showDuration
            else -- < 1
                frame._threshold = frame.showDuration * duration
            end
            frame.duration:Show()
        end

        frame._start = start
        frame._duration = duration
        -- options preview: every 13s cycle re-decides the glow window from scratch
        if frame._isPreview then frame._glowWindow = nil end
        frame._elapsed = 0.1 -- update immediately
        frame:SetScript("OnUpdate", Rect_OnUpdate)
    end

    frame.stack:SetText(_StackText(count))
    frame:Show()
end

local function Rect_SetColors(frame, colors)
    frame.state = nil
    frame.colors = colors
    frame._pctBands, frame._secBands = F.GetTimeBands(colors, 2, 3)
    frame:SetBackdropBorderColor(colors[4][1], colors[4][2], colors[4][3], colors[4][4])
end

-- pc = the indicator's pandemicColor {enabled, {r,g,b,a}}; absent or off = no Pandemic band
local function Rect_SetPandemicColor(frame, pc)
    frame.state = nil
    -- only a buff rect carries the key (Indicator_Defaults / the settings page write it back)
    frame.pandemic = (type(pc) == "table" and pc[1] and type(pc[2]) == "table") and pc[2] or nil
end

local function Rect_UpdatePixelPerfect(frame)
    P.Resize(frame)
    P.Reborder(frame)
    P.Repoint(frame)
end

function I.CreateAura_Rect(name, parent)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:Hide()
    frame.indicatorType = "rect"
    frame:SetBackdrop({edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(CELL_BORDER_SIZE)})
    frame:SetBackdropBorderColor(0, 0, 0, 1)

    local tex = frame:CreateTexture(nil, "BORDER", nil, -7)
    frame.tex = tex
    tex:SetAllPoints()

    frame.stack = frame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    frame.duration = frame:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")

    frame.SetFont = Rect_SetFont
    frame.SetCooldown = Rect_SetCooldown
    frame.SetColors = Rect_SetColors
    frame.SetPandemicColor = Rect_SetPandemicColor
    frame.ShowStack = Shared_ShowStack
    frame.ShowDuration = Shared_ShowDuration
    frame.SetupGlow = Shared_SetupGlow
    frame.SetGlowTiming = Shared_SetGlowTiming
    frame.UpdatePixelPerfect = Rect_UpdatePixelPerfect
    frame:SetScript("OnHide", Shared_GlowWindowOnHide)

    return frame
end

-------------------------------------------------
-- CreateAura_Bar
-------------------------------------------------
local function Bar_SetFont(bar, font1, font2)
    I.SetFont(bar.stack, bar, unpack(font1))
    I.SetFont(bar.duration, bar, unpack(font2))
end

local function Bar_OnUpdate(bar, elapsed)
    bar._remain = bar._duration - (GetTime() - bar._start)
    if bar._remain < 0 then bar._remain = 0 end
    bar:SetValue(bar._remain)
    -- glow timing: see Rect_OnUpdateColor
    Shared_UpdateGlowWindow(bar)

    bar._elapsed = bar._elapsed + elapsed
    if bar._elapsed >= 0.1 then
        bar._elapsed = 0
        -- update color
        if bar.colors[3][1] and bar._remain <= bar.colors[3][2] then
            if bar.state ~= 3 then
                bar.state = 3
                bar:SetStatusBarColor(bar.colors[3][3][1], bar.colors[3][3][2], bar.colors[3][3][3], bar.colors[3][3][4])
            end
        elseif bar.colors[2][1] and bar._remain <= bar._duration * bar.colors[2][2] then
            if bar.state ~= 2 then
                bar.state = 2
                bar:SetStatusBarColor(bar.colors[2][3][1], bar.colors[2][3][2], bar.colors[2][3][3], bar.colors[2][3][4])
            end
        elseif bar.state ~= 1 then
            bar.state = 1
            bar:SetStatusBarColor(bar.colors[1][1], bar.colors[1][2], bar.colors[1][3], bar.colors[1][4])
        end
    end

    if bar._remain > bar._threshold then
        bar.duration:SetText("")
        return
    end

    -- format
    if bar._remain > 60 then
        bar.duration:SetFormattedText("%dm", bar._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            bar.duration:SetFormattedText("%d", ceil(bar._remain))
        else
            if Cell.vars.iconDurationDecimal and bar._remain < Cell.vars.iconDurationDecimal then
                bar.duration:SetFormattedText("%.1f", bar._remain)
            else
                bar.duration:SetFormattedText("%d", bar._remain)
            end
        end
    end
end

local function Bar_SetCooldown(bar, start, duration, debuffType, texture, count)
    if duration == 0 then
        Shared_SetGlowWindow(bar, false) -- no duration, no window
        bar:SetScript("OnUpdate", nil)
        bar.duration:Hide()
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar._start = nil
        bar._duration = nil
        bar._threshold = nil
        bar._remain = nil
        bar._elapsed = nil
    else
        if not bar.showDuration then
            bar._threshold = -1
            bar.duration:Hide()
        else
            if bar.showDuration == true then
                bar._threshold = duration
            elseif bar.showDuration >= 1 then
                bar._threshold = bar.showDuration
            else -- < 1
                bar._threshold = bar.showDuration * duration
            end
            bar.duration:Show()
        end

        if bar.maxValue then
            bar:SetMinMaxValues(0, bar.allowSmaller and min(bar.maxValue, duration) or bar.maxValue)
        else
            bar:SetMinMaxValues(0, duration)
        end
        bar._start = start
        bar._duration = duration
        Shared_ResetGlowWindow(bar)
        bar._elapsed = 0.1 -- update immediately
        bar:SetScript("OnUpdate", Bar_OnUpdate)
    end

    bar.stack:SetText(_StackText(count))
    bar:Show()
end

local function Bar_SetMaxValue(bar, maxValue)
    if maxValue[1]then
        bar.maxValue = maxValue[2]
        bar.allowSmaller = maxValue[3]
    else
        bar.maxValue = nil
        bar.allowSmaller = nil
    end
end

local function Bar_SetColors(bar, colors)
    bar:SetBackdropBorderColor(colors[4][1], colors[4][2], colors[4][3], colors[4][4])
    bar:SetBackdropColor(colors[5][1], colors[5][2], colors[5][3], colors[5][4])
    bar.state = nil
    bar.colors = colors
end

function I.CreateAura_Bar(name, parent)
    local bar = Cell.CreateStatusBar(name, parent, 18, 4, 100)
    bar:Hide()
    bar.indicatorType = "bar"

    bar.stack = bar:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    bar.duration = bar:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")

    bar.SetFont = Bar_SetFont
    bar.SetCooldown = Bar_SetCooldown
    bar.ShowStack = Shared_ShowStack
    bar.ShowDuration = Shared_ShowDuration
    bar.SetMaxValue = Bar_SetMaxValue
    bar.SetupGlow = Shared_SetupGlow
    bar.SetGlowTiming = Shared_SetGlowTiming
    bar.SetColors = Bar_SetColors
    -- HookScript, not SetScript: Cell.CreateStatusBar already owns OnHide (resets the value)
    bar:HookScript("OnHide", Shared_GlowWindowOnHide)

    return bar
end

-------------------------------------------------
-- CreateAura_Bars
-------------------------------------------------
local function Bars_OnUpdate(bar, elapsed)
    bar._remain = bar._duration - (GetTime() - bar._start)
    if bar._remain < 0 then bar._remain = 0 end
    bar:SetValue(bar._remain)
    -- glow timing: ahead of the threshold early-out (see Rect_OnUpdateColor)
    Shared_UpdateGlowWindow(bar)

    if bar._remain > bar._threshold then
        bar.duration:SetText("")
        return
    end

    -- format
    if bar._remain > 60 then
        bar.duration:SetFormattedText("%dm", bar._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            bar.duration:SetFormattedText("%d", ceil(bar._remain))
        else
            if Cell.vars.iconDurationDecimal and bar._remain < Cell.vars.iconDurationDecimal then
                bar.duration:SetFormattedText("%.1f", bar._remain)
            else
                bar.duration:SetFormattedText("%d", bar._remain)
            end
        end
    end
end

local function Bars_SetCooldown(bar, start, duration, debuffType, texture, count, refreshing, color)
    if duration == 0 then
        Shared_SetGlowWindow(bar, false) -- no duration, no window
        bar:SetScript("OnUpdate", nil)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar.duration:Hide()
        bar._start = nil
        bar._duration = nil
        bar._remain = nil
        bar._threshold = nil
    else
        if not bar.showDuration then
            bar._threshold = -1
            bar.duration:Hide()
        else
            if bar.showDuration == true then
                bar._threshold = duration
            elseif bar.showDuration >= 1 then
                bar._threshold = bar.showDuration
            else -- < 1
                bar._threshold = bar.showDuration * duration
            end
            bar.duration:Show()
        end

        if bar.maxValue then
            bar:SetMinMaxValues(0, bar.allowSmaller and min(bar.maxValue, duration) or bar.maxValue)
        else
            bar:SetMinMaxValues(0, duration)
        end
        bar._start = start
        bar._duration = duration
        Shared_ResetGlowWindow(bar)
        bar:SetScript("OnUpdate", Bars_OnUpdate)
    end

    bar:SetStatusBarColor(color[1], color[2], color[3], color[4])
    bar:SetBackdropColor(color[1] * 0.2, color[2] * 0.2, color[3] * 0.2, color[4])
    bar.stack:SetText(_StackText(count))
    bar:Show()
end

local function Bars_SetMaxValue(bars, maxValue)
    for _, bar in ipairs(bars) do
        bar:SetMaxValue(maxValue)
    end
end

function I.CreateAura_Bars(name, parent, num)
    local bars = CreateFrame("Frame", name, parent)
    bars:Hide()

    bars.indicatorType = "bars"
    bars.maxNum = num
    bars.numPerLine = num

    bars._SetSize = bars.SetSize
    bars.SetSize = Icons_SetSize
    bars._Hide = bars.Hide
    bars.Hide = Icons_Hide
    bars.SetFont = Icons_SetFont
    bars.UpdateSize = Icons_UpdateSize
    bars.SetOrientation = Icons_SetOrientation
    bars.SetSpacing = Icons_SetSpacing
    bars.SetNumPerLine = Icons_SetNumPerLine
    bars.ShowDuration = Icons_ShowDuration
    bars.ShowStack = Icons_ShowStack
    bars.SetMaxValue = Bars_SetMaxValue
    bars.SetupGlow = I.Glow_SetupForChildren
    bars.SetGlowTiming = I.Glow_SetTimingForChildren
    bars.UpdatePixelPerfect = Icons_UpdatePixelPerfect

    for i = 1, num do
        local name = name and name.."Icons"..i
        local frame = I.CreateAura_Bar(name, bars)
        bars[i] = frame
        frame.parent = bars
        frame.SetCooldown = Bars_SetCooldown
        frame:SetBackdropBorderColor(0, 0, 0, 1)
    end

    return bars
end

-------------------------------------------------
-- CreateAura_Color
-------------------------------------------------
local function Color_OnUpdate(color, elapsed)
    color._elapsed = color._elapsed + elapsed
    if color._elapsed >= 0.1 then
        color._elapsed = 0

        color._remain = color._duration - (GetTime() - color._start)
        -- update color
        if color._remain <= color.colors[6][1] then
            if color.state ~= 3 then
                color.state = 3
                color.solidTex:SetVertexColor(color.colors[6][2][1], color.colors[6][2][2], color.colors[6][2][3], color.colors[6][2][4])
            end
        elseif color._remain <= color._duration * color.colors[5][1] then
            if color.state ~= 2 then
                color.state = 2
                color.solidTex:SetVertexColor(color.colors[5][2][1], color.colors[5][2][2], color.colors[5][2][3], color.colors[5][2][4])
            end
        elseif color.state ~= 1 then
            color.state = 1
            color.solidTex:SetVertexColor(color.colors[4][1], color.colors[4][2], color.colors[4][3], color.colors[4][4])
        end
    end
end

local function Color_SetCooldown(color, start, duration, debuffType)
    if color.type == "change-over-time" then
        if duration == 0 then
            color.solidTex:SetVertexColor(unpack(color.colors[4]))
            color:SetScript("OnUpdate", nil)
            color._start = nil
            color._duration = nil
            color._remain = nil
            color._elapsed = nil
        else
            color._start = start
            color._duration = duration
            color._elapsed = 0.1 -- update immediately
            color:SetScript("OnUpdate", Color_OnUpdate)
        end
    elseif color.type == "class-color" then
        color.solidTex:SetVertexColor(F.GetClassColor(color.parent.states.class))
    elseif color.type == "debuff-type" and debuffType then
        color.solidTex:SetVertexColor(CellDB["debuffTypeColor"][debuffType]["r"], CellDB["debuffTypeColor"][debuffType]["g"], CellDB["debuffTypeColor"][debuffType]["b"], 1)
    end
    color:Show()
end

-- +6 ~ +55
local function Color_SetFrameLevel(color, frameLevel)
    color:_SetFrameLevel(frameLevel + 5)
end

local function Color_SetAnchor(color, anchorTo)
    color:ClearAllPoints()
    if anchorTo == "healthbar-current" then
        -- current hp texture
        color:SetAllPoints(color.parent.widgets.healthBar:GetStatusBarTexture())
    elseif anchorTo == "healthbar-loss" then
        -- lost texture
        color:SetAllPoints(color.parent.widgets.healthBarLoss)
    elseif anchorTo == "healthbar-entire" then
        -- entire hp bar
        color:SetAllPoints(color.parent.widgets.healthBar)
    else -- unitbutton
        P.Point(color, "TOPLEFT", color.parent, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
        P.Point(color, "BOTTOMRIGHT", color.parent, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)
    end

    -- color:SetFrameLevel(color:GetParent():GetFrameLevel() + color.configs.frameLevel)
end

local function Color_SetColors(self, colors)
    self.state = nil
    self.type = colors[1]
    self.colors = colors

    if colors[1] == "solid" then
        self:SetScript("OnUpdate", nil)
        self.solidTex:SetVertexColor(colors[2][1], colors[2][2], colors[2][3], colors[2][4])
        self.solidTex:Show()
        self.gradientTex:Hide()
    elseif colors[1] == "gradient-vertical" then
        self:SetScript("OnUpdate", nil)
        self.gradientTex:SetGradient("VERTICAL", CreateColor(colors[2][1], colors[2][2], colors[2][3], colors[2][4]), CreateColor(colors[3][1], colors[3][2], colors[3][3], colors[3][4]))
        self.gradientTex:Show()
        self.solidTex:Hide()
    elseif colors[1] == "gradient-horizontal" then
        self:SetScript("OnUpdate", nil)
        self.gradientTex:SetGradient("HORIZONTAL", CreateColor(colors[2][1], colors[2][2], colors[2][3], colors[2][4]), CreateColor(colors[3][1], colors[3][2], colors[3][3], colors[3][4]))
        self.gradientTex:Show()
        self.solidTex:Hide()
    elseif colors[1] == "debuff-type" then
        self:SetScript("OnUpdate", nil)
        self.solidTex:SetVertexColor(colors[2][1], colors[2][2], colors[2][3], colors[2][4])
        self.solidTex:Show()
        self.gradientTex:Hide()
    elseif colors[1] == "change-over-time" then
        self.solidTex:SetVertexColor(colors[4][1], colors[4][2], colors[4][3], colors[4][4])
        self.solidTex:Show()
        self.gradientTex:Hide()
    elseif colors[1] == "class-color" then
        self:SetScript("OnUpdate", nil)
        self.solidTex:Show()
        self.gradientTex:Hide()
    end
end

function I.CreateAura_Color(name, parent)
    local color = CreateFrame("Frame", name, parent)
    color:Hide()
    color.indicatorType = "color"
    color.parent = parent

    local solidTex = color:CreateTexture(nil, "ARTWORK")
    color.solidTex = solidTex
    solidTex:SetTexture(Cell.vars.texture)
    solidTex:SetAllPoints(color)
    solidTex:Hide()

    solidTex:SetScript("OnShow", function()
        -- update texture
        solidTex:SetTexture(Cell.vars.texture)
    end)

    local gradientTex = color:CreateTexture(nil, "ARTWORK")
    color.gradientTex = gradientTex
    gradientTex:SetTexture(Cell.vars.whiteTexture)
    gradientTex:SetAllPoints(color)
    gradientTex:Hide()

    color.SetCooldown = Color_SetCooldown
    color._SetFrameLevel = color.SetFrameLevel
    color.SetFrameLevel = Color_SetFrameLevel
    color.SetAnchor = Color_SetAnchor
    color.SetColors = Color_SetColors

    return color
end

-------------------------------------------------
-- CreateAura_Texture
-------------------------------------------------
local function Texture_OnUpdate(texture, elapsed)
    texture._elapsed = texture._elapsed + elapsed
    if texture._elapsed >= 0.1 then
        texture._elapsed = 0

        texture._remain = texture._duration - (GetTime() - texture._start)
        if texture._remain < 0 then texture._remain = 0 end
        texture.tex:SetAlpha(texture._remain / texture._duration * 0.9 + 0.1)
    end
end

local function Texture_SetCooldown(texture, start, duration)
    if duration ~= 0 and texture.fadeOut then
        texture._start = start
        texture._duration = duration
        texture._elapsed = 0.1 -- update immediately
        texture:SetScript("OnUpdate", Texture_OnUpdate)
    else
        texture:SetScript("OnUpdate", nil)
        texture.tex:SetAlpha(texture.colorAlpha)
        texture._start = nil
        texture._duration = nil
        texture._remain = nil
        texture._elapsed = nil
    end
    texture:Show()
end

local function Texture_SetFadeOut(texture, fadeOut)
    texture.fadeOut = fadeOut
end

local function Texture_SetTexture(texture, texTbl) -- texture, rotation, color
    if strfind(strlower(texTbl[1]), "^interface") then
        texture.tex:SetTexture(texTbl[1])
    else
        texture.tex:SetAtlas(texTbl[1])
    end
    texture.tex:SetRotation(texTbl[2] * math.pi / 180)
    texture.tex:SetVertexColor(unpack(texTbl[3]))
    texture.colorAlpha = texTbl[3][4]
end

function I.CreateAura_Texture(name, parent)
    local texture = CreateFrame("Frame", name, parent)
    texture:Hide()
    texture.indicatorType = "texture"

    local tex = texture:CreateTexture(name, "OVERLAY")
    texture.tex = tex
    tex:SetAllPoints(texture)

    texture.SetCooldown = Texture_SetCooldown
    texture.SetFadeOut = Texture_SetFadeOut
    texture.SetTexture = Texture_SetTexture

    return texture
end

-------------------------------------------------
-- CreateAura_Glow
-------------------------------------------------
local function Glow_OnUpdate(glow, elapsed)
    glow._elapsed = glow._elapsed + elapsed
    if glow._elapsed >= 0.1 then
        glow._elapsed = 0

        glow._remain = glow._duration - (GetTime() - glow._start)
        if glow._remain < 0 then glow._remain = 0 end
        glow:SetAlpha(glow._remain / glow._duration * 0.9 + 0.1)
    end
end

local function Glow_SetCooldown(glow, start, duration)
    if duration ~= 0 and glow.fadeOut then
        glow._start = start
        glow._duration = duration
        glow._elapsed = 0.1 -- update immediately
        glow:SetScript("OnUpdate", Glow_OnUpdate)
    else
        glow:SetScript("OnUpdate", nil)
        glow:SetAlpha(1)
        glow._start = nil
        glow._duration = nil
        glow._remain = nil
        glow._elapsed = nil
    end

    glow:Show()
end

function I.CreateAura_Glow(name, parent)
    local glow = CreateFrame("Frame", name, parent)
    glow:SetAllPoints(parent)
    glow:Hide()
    glow.indicatorType = "glow"

    glow.SetCooldown = Glow_SetCooldown

    function glow:SetFadeOut(fadeOut)
        glow.fadeOut = fadeOut
    end

    glow.SetupGlow = Shared_SetupGlow

    -- glow:SetScript("OnHide", function()
    --     LCG.ButtonGlow_Stop(glow)
    --     LCG.PixelGlow_Stop(glow)
    --     LCG.AutoCastGlow_Stop(glow)
    --     LCG.ProcGlow_Stop(glow)
    -- end)

    return glow
end

-------------------------------------------------
-- CreateAura_QuickAssistBars
-------------------------------------------------
local function QuickAssistBars_OnUpdate(bar, elapsed)
    bar._remain = bar._duration - (GetTime() - bar._start)
    if bar._remain < 0 then bar._remain = 0 end
    bar:SetValue(bar._remain)
end

local function QuickAssistBars_SetCooldown(bar, start, duration, color)
    if duration == 0 then
        bar:SetScript("OnUpdate", nil)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
        bar._start = nil
        bar._duration = nil
        bar._remain = nil
    else
        bar._start = start
        bar._duration = duration
        bar:SetMinMaxValues(0, duration)
        bar:SetScript("OnUpdate", QuickAssistBars_OnUpdate)
    end

    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    bar:Show()
end

local function QuickAssistBars_UpdateSize(bars, barsShown)
    if not (bars.width and bars.height) then return end -- not init
    if barsShown then -- call from I.CheckCustomIndicators or preview
        for i = barsShown + 1, bars.num do
            bars[i]:Hide()
        end
        if barsShown ~= 0 then
            bars:_SetSize(bars.width, bars.height*barsShown-P.Scale(1)*(barsShown-1))
        end
    else
        for i = 1, bars.num do
            if bars[i]:IsShown() then
                bars:_SetSize(bars.width, bars.height*i-P.Scale(1)*(i-1))
            else
                break
            end
        end
    end
end

local function QuickAssistBars_SetSize(bars, width, height)
    bars.width = width
    bars.height = height

    for i = 1, bars.num do
        bars[i]:SetSize(width, height)
    end

    bars:UpdateSize()
end

local function QuickAssistBars_SetOrientation(bars, orientation)
    orientation = I.SafeOrientation(orientation, "top-to-bottom")
    local point1, point2, offset
    if orientation == "top-to-bottom" then
        point1 = "TOPLEFT"
        point2 = "BOTTOMLEFT"
        offset = 1
    elseif orientation == "bottom-to-top" then
        point1 = "BOTTOMLEFT"
        point2 = "TOPLEFT"
        offset = -1
    end

    for i = 1, bars.num do
        P.ClearPoints(bars[i])
        if i == 1 then
            P.Point(bars[i], point1)
        else
            P.Point(bars[i], point1, bars[i-1], point2, 0, offset)
        end
    end

    bars:UpdateSize()
end

local function QuickAssistBars_Hide(bars, hideAll)
    bars:_Hide()
    if hideAll then
        for i = 1, bars.num do
            bars[i]:Hide()
        end
    end
end

local function QuickAssistBars_UpdatePixelPerfect(bars)
    -- P.Resize(bars)
    P.Repoint(bars)
    for i = 1, bars.num do
        bars[i]:UpdatePixelPerfect()
    end
end

function I.CreateAura_QuickAssistBars(name, parent, num)
    local bars = CreateFrame("Frame", name, parent)
    bars:Hide()
    bars.indicatorType = "bars"
    bars.num = num

    bars._SetSize = bars.SetSize
    bars.SetSize = QuickAssistBars_SetSize
    bars.UpdateSize = QuickAssistBars_UpdateSize
    bars.SetOrientation = QuickAssistBars_SetOrientation
    bars._Hide = bars.Hide
    bars.Hide = QuickAssistBars_Hide
    bars.UpdatePixelPerfect = QuickAssistBars_UpdatePixelPerfect

    for i = 1, num do
        local name = name and name.."Bar"..i
        local bar = I.CreateAura_Bar(name, bars)
        bars[i] = bar

        bar.stack:Hide()
        bar.duration:Hide()
        bar.SetCooldown = QuickAssistBars_SetCooldown
    end

    return bars
end

-------------------------------------------------
-- CreateAura_Overlay
-------------------------------------------------
local function Overlay_OnUpdate(overlay, elapsed)
    overlay._remain = overlay._duration - (GetTime() - overlay._start)
    if overlay._remain < 0 then overlay._remain = 0 end
    overlay:_SetValue(overlay._remain)

    overlay._elapsed = overlay._elapsed + elapsed
    if overlay._elapsed >= 0.1 then
        overlay._elapsed = 0
        -- update color
        if overlay.colors[3][1] and overlay._remain <= overlay.colors[3][2] then
            if overlay.state ~= 3 then
                overlay.state = 3
                overlay:SetStatusBarColor(overlay.colors[3][3][1], overlay.colors[3][3][2], overlay.colors[3][3][3], overlay.colors[3][3][4])
            end
        elseif overlay.colors[2][1] and overlay._remain <= overlay._duration * overlay.colors[2][2] then
            if overlay.state ~= 2 then
                overlay.state = 2
                overlay:SetStatusBarColor(overlay.colors[2][3][1], overlay.colors[2][3][2], overlay.colors[2][3][3], overlay.colors[2][3][4])
            end
        elseif overlay.state ~= 1 then
            overlay.state = 1
            overlay:SetStatusBarColor(overlay.colors[1][1], overlay.colors[1][2], overlay.colors[1][3], overlay.colors[1][4])
        end
    end
end

local function Overlay_SetCooldown(overlay, start, duration, debuffType, texture, count)
    if duration == 0 then
        overlay:SetScript("OnUpdate", nil)
        overlay:_SetMinMaxValues(0, 1)
        overlay:_SetValue(1)
        overlay:SetStatusBarColor(unpack(overlay.colors[1]))
        overlay._start = nil
        overlay._duration = nil
        overlay._remain = nil
        overlay._elapsed = nil
    else
        overlay:_SetMinMaxValues(0, duration)
        overlay._start = start
        overlay._duration = duration
        overlay._elapsed = 0.1 -- update immediately
        overlay:SetScript("OnUpdate", Overlay_OnUpdate)
    end

    overlay:Show()
end

local function Overlay_EnableSmooth(overlay, smooth)
    if smooth then
        overlay._SetMinMaxValues = overlay.SetMinMaxSmoothedValue
        overlay._SetValue = overlay.SetSmoothedValue
    else
        overlay._SetMinMaxValues = overlay.SetMinMaxValues
        overlay._SetValue = overlay.SetValue
    end
end

local function Overlay_SetColors(overlay, colors)
    overlay.state = nil
    overlay.colors = colors
end

-- +56 ~ +110
local function Overlay_SetFrameLevel(overlay, frameLevel)
    overlay:_SetFrameLevel(frameLevel + 55)
end

function I.CreateAura_Overlay(name, parent)
    local overlay = CreateFrame("StatusBar", name, parent.widgets.healthBar)
    overlay:SetStatusBarTexture(Cell.vars.whiteTexture)
    overlay:Hide()
    overlay.indicatorType = "overlay"

    Mixin(overlay, SmoothStatusBarMixin)
    overlay:SetAllPoints()
    -- overlay:SetBackdropColor(0, 0, 0, 0)

    overlay.SetCooldown = Overlay_SetCooldown
    overlay._SetMinMaxValues = overlay.SetMinMaxValues
    overlay._SetValue = overlay.SetValue
    overlay._SetFrameLevel = overlay.SetFrameLevel
    overlay.SetFrameLevel = Overlay_SetFrameLevel
    overlay.EnableSmooth = Overlay_EnableSmooth
    overlay.SetColors = Overlay_SetColors

    return overlay
end

-------------------------------------------------
-- CreateAura_Block
-------------------------------------------------
local function Block_OnUpdate_Duration(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end

    frame._elapsed = frame._elapsed + elapsed
    if frame._elapsed >= 0.1 then
        frame._elapsed = 0
        -- glow timing: see Rect_OnUpdateColor
        Shared_UpdateGlowWindow(frame)
        -- update color. Most urgent first: seconds band > Pandemic > percent band > normal --
        -- the same order the buff block's engine-driven layers stack in on the container
        -- path (AuraDisplay's EFFECT_LAYER); see Rect_OnUpdateColor.
        -- fix from MiliUI: each type is a list now (F.GetTimeBands, smallest threshold first)
        local hit
        for i, b in ipairs(frame._secBands) do
            if frame._remain <= b.thr then hit = b; frame._hitState = "s" .. i; break end
        end
        -- Pandemic (buff blocks only). Neither the preview nor the manual fallback has the
        -- engine's window, so "the last 30%" stands in for it -- the usual carry-over cap.
        if not hit and frame.pandemic and frame._remain <= frame._duration * 0.3 then
            if frame.state ~= 4 then
                frame.state = 4
                local c = frame.pandemic
                frame:SetBackdropColor(c[1], c[2], c[3], c[4])
            end
        else
            if not hit then
                for i, b in ipairs(frame._pctBands) do
                    if frame._remain <= frame._duration * b.thr then hit = b; frame._hitState = "p" .. i; break end
                end
            end
            if hit then
                if frame.state ~= frame._hitState then
                    frame.state = frame._hitState
                    local c = hit.color
                    frame:SetBackdropColor(c[1], c[2], c[3], c[4])
                end
            elseif frame.state ~= 1 then
                frame.state = 1
                frame:SetBackdropColor(frame.colors[2][1], frame.colors[2][2], frame.colors[2][3], frame.colors[2][4])
            end
        end
    end

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    -- format
    if frame._remain > 60 then
        frame.duration:SetFormattedText("%dm", frame._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            frame.duration:SetFormattedText("%d", ceil(frame._remain))
        else
            if Cell.vars.iconDurationDecimal and frame._remain < Cell.vars.iconDurationDecimal then
                frame.duration:SetFormattedText("%.1f", frame._remain)
            else
                frame.duration:SetFormattedText("%d", frame._remain)
            end
        end
    end
end

local function Block_SetCooldown_Duration(frame, start, duration, debuffType, texture, count, refreshing)
    -- local r, g, b
    -- if debuffType then
    --     r, g, b = I.GetDebuffTypeColor(debuffType)
    -- else
    --     r, g, b = 0, 0, 0
    -- end

    if duration == 0 then
        Shared_SetGlowWindow(frame, false) -- no duration, no window
        frame.cooldown:Hide()
        frame.duration:Hide()
        frame:SetScript("OnUpdate", nil)
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._elapsed = nil
        frame._threshold = nil
    else
        -- frame.cooldown:SetSwipeColor(r, g, b)
        frame.cooldown:ShowCooldown(start, duration)

        if not frame.showDuration then
            frame._threshold = -1
            frame.duration:Hide()
        else
            if frame.showDuration == true then
                frame._threshold = duration
            elseif frame.showDuration >= 1 then
                frame._threshold = frame.showDuration
            else -- < 1
                frame._threshold = frame.showDuration * duration
            end
            frame.duration:Show()
        end

        frame._start = start
        frame._duration = duration
        -- options preview: every 13s cycle re-decides the glow window from scratch
        if frame._isPreview then frame._glowWindow = nil end
        frame._elapsed = 0.1 -- update immediately
        frame:SetScript("OnUpdate", Block_OnUpdate_Duration)
    end

    frame.stack:SetText(_StackText(count))
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

local function Block_OnUpdate_Stack(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end
    -- the glow's window does not care about the colour mode (the engine's doesn't)
    Shared_UpdateGlowWindow(frame)

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    -- format
    if frame._remain > 60 then
        frame.duration:SetFormattedText("%dm", frame._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            frame.duration:SetFormattedText("%d", ceil(frame._remain))
        else
            if Cell.vars.iconDurationDecimal and frame._remain < Cell.vars.iconDurationDecimal then
                frame.duration:SetFormattedText("%.1f", frame._remain)
            else
                frame.duration:SetFormattedText("%d", frame._remain)
            end
        end
    end
end

local function Block_SetCooldown_Stack(frame, start, duration, debuffType, texture, count, refreshing)
    if duration == 0 then
        Shared_SetGlowWindow(frame, false) -- no duration, no window
        frame.cooldown:Hide()
        frame.duration:Hide()
        frame:SetScript("OnUpdate", nil)
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._threshold = nil
    else
        -- frame.cooldown:SetSwipeColor(r, g, b)
        frame.cooldown:ShowCooldown(start, duration)

        if not frame.showDuration then
            frame._threshold = -1
            frame.duration:Hide()
        else
            if frame.showDuration == true then
                frame._threshold = duration
            elseif frame.showDuration >= 1 then
                frame._threshold = frame.showDuration
            else -- < 1
                frame._threshold = frame.showDuration * duration
            end
            frame.duration:Show()
        end

        frame._start = start
        frame._duration = duration
        -- options preview: every 13s cycle re-decides the glow window from scratch
        if frame._isPreview then frame._glowWindow = nil end
        frame:SetScript("OnUpdate", Block_OnUpdate_Stack)
    end

    -- update color
    if frame.colors[4][1] and count >= frame.colors[4][2] then
        frame:SetBackdropColor(frame.colors[4][3][1], frame.colors[4][3][2], frame.colors[4][3][3], frame.colors[4][3][4])
    elseif frame.colors[3][1] and count >= frame.colors[3][2] then
        frame:SetBackdropColor(frame.colors[3][3][1], frame.colors[3][3][2], frame.colors[3][3][3], frame.colors[3][3][4])
    else
        frame:SetBackdropColor(frame.colors[2][1], frame.colors[2][2], frame.colors[2][3], frame.colors[2][4])
    end

    frame.stack:SetText(_StackText(count))
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

local function Block_SetColors(frame, colors)
    if colors[1] == "duration" then
        frame.SetCooldown = Block_SetCooldown_Duration
    else
        frame.SetCooldown = Block_SetCooldown_Stack
    end
    frame:SetBackdropBorderColor(colors[5][1], colors[5][2], colors[5][3], colors[5][4])
    frame.state = nil
    frame.colors = colors
    -- duration mode only: in stack mode [3]/[4] are stack thresholds (Block_OnUpdate_Stack)
    frame._pctBands, frame._secBands = F.GetTimeBands(colors, 3, 4)
end

-- pc = the indicator's pandemicColor {enabled, {r,g,b,a}}; absent or off = no Pandemic band.
-- Only the "duration" mode reads it (Block_OnUpdate_Duration); stack mode ignores it.
local function Block_SetPandemicColor(frame, pc)
    frame.state = nil
    -- only a buff block carries the key (Indicator_Defaults / the settings page write it back)
    frame.pandemic = (type(pc) == "table" and pc[1] and type(pc[2]) == "table") and pc[2] or nil
end

local function Block_UpdatePixelPerfect(frame)
    P.Resize(frame)
    P.Repoint(frame)
    P.Repoint(frame.stack)
    P.Repoint(frame.duration)
    P.Repoint(frame.cooldown)
    P.Reborder(frame)
    if frame.cooldown.spark then
        P.Resize(frame.cooldown.spark)
    end
end

function I.CreateAura_Block(name, parent)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:Hide()
    frame.indicatorType = "block"

    frame:SetBackdrop({bgFile = Cell.vars.whiteTexture, edgeFile = Cell.vars.whiteTexture, edgeSize = P.Scale(CELL_BORDER_SIZE)})

    Shared_SetCooldownStyle(frame, CELL_COOLDOWN_STYLE, true)

    frame.stack = frame.cooldown:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")
    frame.duration = frame.cooldown:CreateFontString(nil, "OVERLAY", "CELL_FONT_STATUS")

    frame.SetFont = Shared_SetFont
    frame.SetColors = Block_SetColors
    frame.SetPandemicColor = Block_SetPandemicColor
    frame.ShowStack = Shared_ShowStack
    frame.ShowDuration = Shared_ShowDuration
    frame.SetCooldown = Block_SetCooldown_Duration
    frame.SetupGlow = Shared_SetupGlow
    frame.SetGlowTiming = Shared_SetGlowTiming
    frame.UpdatePixelPerfect = Block_UpdatePixelPerfect
    frame:SetScript("OnHide", Shared_GlowWindowOnHide)

    local ag = frame:CreateAnimationGroup()
    frame.ag = ag
    local t1 = ag:CreateAnimation("Translation")
    t1:SetOffset(0, 5)
    t1:SetDuration(0.1)
    t1:SetOrder(1)
    t1:SetSmoothing("OUT")
    local t2 = ag:CreateAnimation("Translation")
    t2:SetOffset(0, -5)
    t2:SetDuration(0.1)
    t2:SetOrder(2)
    t2:SetSmoothing("IN")

    return frame
end

-------------------------------------------------
-- CreateAura_Blocks
-------------------------------------------------
local function Blocks_OnUpdate(frame, elapsed)
    frame._remain = frame._duration - (GetTime() - frame._start)
    if frame._remain < 0 then frame._remain = 0 end
    -- glow timing: ahead of the threshold early-out (see Rect_OnUpdateColor)
    Shared_UpdateGlowWindow(frame)

    if frame._remain > frame._threshold then
        frame.duration:SetText("")
        return
    end

    -- format
    if frame._remain > 60 then
        frame.duration:SetFormattedText("%dm", frame._remain / 60)
    else
        if Cell.vars.iconDurationRoundUp then
            frame.duration:SetFormattedText("%d", ceil(frame._remain))
        else
            if Cell.vars.iconDurationDecimal and frame._remain < Cell.vars.iconDurationDecimal then
                frame.duration:SetFormattedText("%.1f", frame._remain)
            else
                frame.duration:SetFormattedText("%d", frame._remain)
            end
        end
    end
end

local function Blocks_SetCooldown(frame, start, duration, debuffType, texture, count, refreshing, color)
    if duration == 0 then
        Shared_SetGlowWindow(frame, false) -- no duration, no window
        frame.cooldown:Hide()
        frame.duration:Hide()
        frame:SetScript("OnUpdate", nil)
        frame._start = nil
        frame._duration = nil
        frame._remain = nil
        frame._threshold = nil
    else
        frame.cooldown:ShowCooldown(start, duration)

        if not frame.showDuration then
            frame._threshold = -1
            frame.duration:Hide()
        else
            if frame.showDuration == true then
                frame._threshold = duration
            elseif frame.showDuration >= 1 then
                frame._threshold = frame.showDuration
            else -- < 1
                frame._threshold = frame.showDuration * duration
            end
            frame.duration:Show()
        end

        frame._start = start
        frame._duration = duration
        Shared_ResetGlowWindow(frame)
        frame:SetScript("OnUpdate", Blocks_OnUpdate)
    end

    frame:SetBackdropColor(color[1], color[2], color[3], color[4])
    frame.stack:SetText(_StackText(count))
    frame:Show()

    if refreshing then
        frame.ag:Play()
    end
end

function I.CreateAura_Blocks(name, parent, num)
    local blocks = CreateFrame("Frame", name, parent)
    blocks:Hide()

    blocks.indicatorType = "blocks"
    blocks.maxNum = num
    blocks.numPerLine = num

    blocks._SetSize = blocks.SetSize
    blocks.SetSize = Icons_SetSize
    blocks._Hide = blocks.Hide
    blocks.Hide = Icons_Hide
    blocks.SetFont = Icons_SetFont
    blocks.UpdateSize = Icons_UpdateSize
    blocks.SetOrientation = Icons_SetOrientation
    blocks.SetSpacing = Icons_SetSpacing
    blocks.SetNumPerLine = Icons_SetNumPerLine
    blocks.ShowDuration = Icons_ShowDuration
    blocks.ShowStack = Icons_ShowStack
    blocks.SetupGlow = I.Glow_SetupForChildren
    blocks.SetGlowTiming = I.Glow_SetTimingForChildren
    blocks.UpdatePixelPerfect = Icons_UpdatePixelPerfect

    for i = 1, num do
        local name = name and name.."Icons"..i
        local frame = I.CreateAura_Block(name, blocks)
        blocks[i] = frame
        frame.SetCooldown = Blocks_SetCooldown
        frame:SetBackdropBorderColor(0, 0, 0, 1)
    end

    return blocks
end

-------------------------------------------------
-- CreateAura_Border
-------------------------------------------------
local function Border_OnUpdate(border, elapsed)
    border._elapsed = border._elapsed + elapsed
    if border._elapsed >= 0.1 then
        border._elapsed = 0

        border._remain = border._duration - (GetTime() - border._start)
        if border._remain < 0 then border._remain = 0 end
        border:SetAlpha(border._remain / border._duration * 0.9 + 0.1)
    end
end

local function Border_SetFadeOut(border, fadeOut)
    border.fadeOut = fadeOut
end

local function Border_SetCooldown(border, start, duration, _, _, _, _, color)
    if duration ~= 0 and border.fadeOut then
        border._start = start
        border._duration = duration
        border._elapsed = 0.1 -- update immediately
        border:SetScript("OnUpdate", Border_OnUpdate)
    else
        border:SetScript("OnUpdate", nil)
        border._start = nil
        border._duration = nil
        border._remain = nil
        border._elapsed = nil
        border:SetAlpha(1)
    end
    border.tex:SetVertexColor(color[1], color[2], color[3], color[4])
    border:Show()
end

local function Border_UpdatePixelPerfect(border)
    P.Repoint(border)
    P.Repoint(border.mask)
    P.Repoint(border.mask2)
end

local function Border_SetThickness(border, thickness)
    P.ClearPoints(border.mask)
    P.Point(border.mask, "TOPLEFT", thickness, -thickness)
    P.Point(border.mask, "BOTTOMRIGHT", -thickness, thickness)
    P.ClearPoints(border.mask2)
    P.Point(border.mask2, "TOPLEFT", thickness+CELL_BORDER_SIZE, -thickness-CELL_BORDER_SIZE)
    P.Point(border.mask2, "BOTTOMRIGHT", -thickness-CELL_BORDER_SIZE, thickness+CELL_BORDER_SIZE)
end

function I.CreateAura_Border(name, parent)
    local border = CreateFrame("Frame", name, parent)
    border:Hide()
    border.indicatorType = "border"

    P.Point(border, "TOPLEFT", CELL_BORDER_SIZE, -CELL_BORDER_SIZE)
    P.Point(border, "BOTTOMRIGHT", -CELL_BORDER_SIZE, CELL_BORDER_SIZE)

    local mask = border:CreateMaskTexture()
    border.mask = mask
    mask:SetTexture(Cell.vars.emptyTexture, "CLAMPTOWHITE","CLAMPTOWHITE")

    local tex = border:CreateTexture(nil, "ARTWORK")
    border.tex = tex
    tex:SetAllPoints()
    tex:SetTexture(Cell.vars.whiteTexture)
    tex:AddMaskTexture(mask)

    local mask2 = border:CreateMaskTexture()
    border.mask2 = mask2
    mask2:SetTexture(Cell.vars.emptyTexture, "CLAMPTOWHITE","CLAMPTOWHITE")

    local tex2 = border:CreateTexture(nil, "ARTWORK", nil, -1)
    tex2:SetAllPoints()
    tex2:SetColorTexture(0, 0, 0)
    tex2:AddMaskTexture(mask2)

    border.SetCooldown = Border_SetCooldown
    border.SetFadeOut = Border_SetFadeOut
    border.SetThickness = Border_SetThickness
    border.UpdatePixelPerfect = Border_UpdatePixelPerfect

    return border
end