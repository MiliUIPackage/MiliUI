------------------------------------------------------------
-- 三種外觀（DESIGN §6.4、使用者拍板 U5）：可即時切換，不重載、不必脫戰（只動貼圖）
--
--   black     （預設）選單底 0.06 灰 α0.85、1px 純黑邊；圖示直角、裁邊 0.08–0.92、1px 純黑邊；
--             滑過＝白色 ADD 薄膜，按下＝壓暗；不用職業色
--   class     套組 HUD 皮：底 0.102 灰 α0.80、1px 職業色邊（.claude/notes/project-miliui-hud-skin.md）；圖示同 black
--   blizzard  暴雪快捷列的圖示框美術（圓角遮罩＋框／滑過／按下）。atlas 一律先 C_Texture.GetAtlasInfo 確認，
--             缺任何一張就整套退回 black；**不讀內建 SpellFlyout 的框**（12.2 改版）
--
-- ⚠ 1px 邊照 .claude/notes/wow-1px-border-rules.md：選單被 SetScale 了（跟宿主大小），粗細要照**框自己的**
--   有效縮放換算（P.Pixel(1, 框)），而且在排版時（片段 place 之後的 OnPlaced）才換算、跟上次不同才重設；
--   自己建的貼圖全部 P.NoSnap。邊、底都畫在「美術層」（Frames.Art：普通子框），戰鬥中換宿主重排也不會被擋。
--
-- 公開函式
--   Skin.Apply(f)        依目前外觀畫第 f 組
--   Skin.ApplyAll()
--   Skin.Current() → "black"|"class"|"blizzard"（blizzard 的 atlas 不在時回 "black"）
--   Skin.Relayout(f)     1px 粗細重算（縮放變了）
--   Skin.ShowTail(on)    尾端「+」格看不看得到（游標上有東西時）
------------------------------------------------------------
local _, ns = ...

local Skin = {}
ns.Skin = Skin

local P, Frames, Root = ns.P, ns.Frames, ns.Root
local WHITE = ns.Media.WHITE8X8
local MAX = ns.Model.MAX

local ATLAS = {
    frame  = "UI-HUD-ActionBar-IconFrame",
    mask   = "UI-HUD-ActionBar-IconFrame-Mask",
    hover  = "UI-HUD-ActionBar-IconFrame-Mouseover",
    down   = "UI-HUD-ActionBar-IconFrame-Down",
}

local blizzOK
local function BlizzardAvailable()
    if blizzOK ~= nil then return blizzOK end
    blizzOK = true
    if not (C_Texture and C_Texture.GetAtlasInfo) then blizzOK = false; return false end
    for _, name in pairs(ATLAS) do
        if not C_Texture.GetAtlasInfo(name) then blizzOK = false; break end
    end
    return blizzOK
end

function Skin.Current()
    local s = ns.profile and ns.profile.skin or "black"
    if s == "blizzard" and not BlizzardAvailable() then return "black" end
    return s
end

local function ClassColor()
    local cc = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[ns.playerClass])
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.playerClass])
    if cc then return cc.r, cc.g, cc.b end
    return 1, 1, 1
end

------------------------------------------------------------
-- 1px 邊（四條）：建一次，粗細在 Relayout 換算
------------------------------------------------------------
local function NewBorder(art, layer)
    local b = {}
    for i = 1, 4 do
        local t = P.NoSnap(art:CreateTexture(nil, layer or "OVERLAY", nil, 7))
        t:SetTexture(WHITE)
        b[i] = t
    end
    return b
end

local function LayoutBorder(b, art, px)
    local top, bottom, left, right = b[1], b[2], b[3], b[4]
    top:ClearAllPoints();    top:SetPoint("TOPLEFT", art);       top:SetPoint("TOPRIGHT", art);       top:SetHeight(px)
    bottom:ClearAllPoints(); bottom:SetPoint("BOTTOMLEFT", art); bottom:SetPoint("BOTTOMRIGHT", art); bottom:SetHeight(px)
    left:ClearAllPoints();   left:SetPoint("TOPLEFT", art, "TOPLEFT", 0, -px);  left:SetPoint("BOTTOMLEFT", art, "BOTTOMLEFT", 0, px);  left:SetWidth(px)
    right:ClearAllPoints();  right:SetPoint("TOPRIGHT", art, "TOPRIGHT", 0, -px); right:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 0, px); right:SetWidth(px)
end

local function ColorBorder(b, r, g, bl, a)
    for i = 1, 4 do
        b[i]:SetVertexColor(r, g, bl, a)
        b[i]:SetShown(a > 0)
    end
end

------------------------------------------------------------
-- 建（每組一次）
------------------------------------------------------------
local function BuildEntry(e)
    local art = Frames.Art(e)
    e.mfBorder = NewBorder(art)
    -- 滑過／按下：只換明暗（色相不動，慣例文件 §2.8）
    local hover = P.NoSnap(e:CreateTexture(nil, "HIGHLIGHT"))
    hover:SetAllPoints(e)
    e.mfHover = hover
    e:SetHighlightTexture(hover)
    local pushed = P.NoSnap(e:CreateTexture(nil, "OVERLAY"))
    pushed:SetAllPoints(e)
    e.mfPushed = pushed
    e:SetPushedTexture(pushed)
    local frame = P.NoSnap(art:CreateTexture(nil, "OVERLAY", nil, 6))
    frame:SetAllPoints(e)
    frame:Hide()
    e.mfFrame = frame
end

local function BuildTail(t)
    local art = Frames.Art(t)
    local bg = P.NoSnap(art:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints(t)
    bg:SetTexture(WHITE)
    t.mfBg = bg
    t.mfBorder = NewBorder(art)
    -- 「+」：CreateLine 畫十字，線粗跟著按鈕縮放（圖記，不是髮絲線：P.Scale）
    local h = art:CreateLine(nil, "OVERLAY")
    local v = art:CreateLine(nil, "OVERLAY")
    h:SetStartPoint("CENTER", art, -8, 0); h:SetEndPoint("CENTER", art, 8, 0)
    v:SetStartPoint("CENTER", art, 0, -8); v:SetEndPoint("CENTER", art, 0, 8)
    t.mfPlus = { h, v }
    art:SetAlpha(0)
end

local function Build(set)
    local art = Frames.Art(set.menu)
    art:SetFrameLevel(set.menu:GetFrameLevel())
    local bg = P.NoSnap(art:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints(set.menu)
    bg:SetTexture(WHITE)
    set.menu.mfBg = bg
    set.menu.mfBorder = NewBorder(art, "BORDER")
    for i = 1, MAX do BuildEntry(set.entries[i]) end
    BuildTail(set.tail)
end

------------------------------------------------------------
-- 套用
------------------------------------------------------------
local lastPx = {}

function Skin.Relayout(f)
    local set = Frames.Get(f)
    if not set then return end
    -- 片段 place 會改選單的 level；美術層是普通框，跟著對齊（底在圖示之下、邊與字在冷卻之上）
    local menuArt = Frames.Art(set.menu)
    menuArt:SetFrameLevel(set.menu:GetFrameLevel())
    for i = 1, MAX do
        local e = set.entries[i]
        Frames.Art(e):SetFrameLevel(e:GetFrameLevel() + 3)
    end
    Frames.Art(set.tail):SetFrameLevel(set.tail:GetFrameLevel() + 3)
    local px = P.Pixel(1, set.menu)
    if lastPx[f] == px then return end
    lastPx[f] = px
    LayoutBorder(set.menu.mfBorder, Frames.Art(set.menu), px)
    for i = 1, MAX do
        local e = set.entries[i]
        LayoutBorder(e.mfBorder, Frames.Art(e), px)
    end
    LayoutBorder(set.tail.mfBorder, Frames.Art(set.tail), px)
    local th = P.Scale(2)
    for _, l in ipairs(set.tail.mfPlus) do l:SetThickness(th) end
end

local function ApplyEntry(e, skin, r, g, b)
    local icon = e.mfIcon
    if skin == "blizzard" then
        ColorBorder(e.mfBorder, 0, 0, 0, 0)
        if icon then
            icon:SetTexCoord(0, 1, 0, 1)
            if not e.mfMask then
                e.mfMask = e:CreateMaskTexture()
                e.mfMask:SetAllPoints(e)
                e.mfMask:SetAtlas(ATLAS.mask, false)
            end
            if not e.mfMasked then icon:AddMaskTexture(e.mfMask); e.mfMasked = true end
        end
        e.mfFrame:SetAtlas(ATLAS.frame)
        e.mfFrame:Show()
        e.mfHover:SetAtlas(ATLAS.hover)
        e.mfHover:SetBlendMode("BLEND")
        e.mfHover:SetVertexColor(1, 1, 1, 1)
        e.mfPushed:SetAtlas(ATLAS.down)
        e.mfPushed:SetVertexColor(1, 1, 1, 1)
    else
        ColorBorder(e.mfBorder, 0, 0, 0, 1)
        if icon then
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            if e.mfMasked then icon:RemoveMaskTexture(e.mfMask); e.mfMasked = false end
        end
        e.mfFrame:Hide()
        e.mfHover:SetTexture(WHITE)
        e.mfHover:SetBlendMode("ADD")
        e.mfHover:SetVertexColor(1, 1, 1, 0.18)
        e.mfPushed:SetTexture(WHITE)
        e.mfPushed:SetVertexColor(0, 0, 0, 0.35)
    end
end

function Skin.Apply(f)
    local set = Frames.Get(f)
    if not set then return end
    local skin = Skin.Current()
    local p = ns.profile or {}
    local back = p.background ~= false
    local alpha = p.backAlpha or 1
    local menu = set.menu
    local r, g, b = ClassColor()
    if skin == "class" then
        menu.mfBg:SetVertexColor(0.102, 0.102, 0.102, 0.80 * alpha)
        ColorBorder(menu.mfBorder, r, g, b, back and alpha or 0)
    elseif skin == "blizzard" then
        menu.mfBg:SetVertexColor(0, 0, 0, 0.55 * alpha)
        ColorBorder(menu.mfBorder, 0, 0, 0, 0)
    else
        menu.mfBg:SetVertexColor(0.06, 0.06, 0.06, 0.85 * alpha)
        ColorBorder(menu.mfBorder, 0, 0, 0, back and alpha or 0)
    end
    menu.mfBg:SetShown(back)
    for i = 1, MAX do ApplyEntry(set.entries[i], skin, r, g, b) end
    -- 「+」格：同一套框；底比選單亮一階、十字白
    local t = set.tail
    t.mfBg:SetVertexColor(0.15, 0.15, 0.15, 0.9)
    if skin == "class" then ColorBorder(t.mfBorder, r, g, b, 1) else ColorBorder(t.mfBorder, 0, 0, 0, 1) end
    for _, l in ipairs(t.mfPlus) do l:SetColorTexture(1, 1, 1, 0.9) end
    lastPx[f] = nil
    Skin.Relayout(f)
end

function Skin.ApplyAll()
    for f = 1, (ns.Layout.rt.nfly or 0) do Skin.Apply(f) end
end

-- 游標上有東西時尾端「+」格現身（只動美術層的 alpha，戰鬥中也可以）
local tailShown = false
function Skin.ShowTail(on)
    on = on and true or false
    if on == tailShown then return end
    tailShown = on
    for f = 1, (ns.Layout.rt.nfly or 0) do
        local set = Frames.Get(f)
        if set then Frames.Art(set.tail):SetAlpha(on and 1 or 0) end
    end
end

ns.RegisterCallback("FramesCreated", "Skin", function(f, set)
    Build(set)
    Skin.Apply(f)
end)

ns.OnStart("secure", function()
    Root.On("OnPlaced", function(f) Skin.Relayout(f) end)
end)
ns.RegisterCallback("Laid", "Skin", function(reason) if reason ~= "one" then Skin.ApplyAll() end end)
ns.RegisterCallback("ProfileChanged", "Skin", function() Skin.ApplyAll() end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("CURSOR_CHANGED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
-- 游標事件可能在暴雪的拿起／放下流程裡同步派送：排到下一幀再看
local cursorQueued = false
local function OnCursor()
    cursorQueued = false
    local has = ns.Actions.CursorKind() ~= nil
    Skin.ShowTail(has)
    Frames.EnableTail(has)
end

ev:SetScript("OnEvent", function(_, event)
    if ns.dormant or not ns.started then return end
    if event == "CURSOR_CHANGED" then
        if not cursorQueued then
            cursorQueued = true
            C_Timer.After(0, OnCursor)
        end
    else
        wipe(lastPx)
        for f = 1, (ns.Layout.rt.nfly or 0) do Skin.Relayout(f) end
    end
end)
