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
--   Skin.TailState(f, state)   尾端「+」格的狀態："plus"（閒置）|"hot"（滑入）|"bad"（滿了／拒收）
--   Skin.Cell(parent) → cell   一顆普通框的「格」（A3）：「+」放置格、拖曳中的浮起圖示、讓位的預覽殘影都用它
--   Skin.PaintCell(holder, sizeFrame, state, icon?, alpha?)
--        state："plus"|"hot"|"bad"|"icon"（顯示 icon 這張圖）；holder 是帶 mf* 欄位的那張表（cell 自己或 tail）
--   Skin.Mark(e, on)           選單裡某顆圖示的「取代／互換的目標」標記（白色 ADD 薄膜）
--   Skin.Colors()              目前外觀的幾個顏色（給握把、grip 上的「+」等小東西共用）
--   Skin.RingColor() → r, g, b 宿主外圈與成功回饋的顏色：黑框白、職業色邊職業色、原生金（狀態只換明暗）
--   Skin.ATLAS                 原生外觀用的四張 atlas 名（HostOverlay 的疊圖也用）
--   Skin.PALETTE               外觀的幾個數值（滑過、按下、選單底、格底…），各模組讀同一份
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
Skin.ATLAS = ATLAS

-- 外觀數值（慣例：純色、狀態只換明暗）。改這裡，選單、宿主疊圖、格、握把一起變
local PALETTE = {
    hover = 0.18,                 -- 滑過：白色 ADD 薄膜的 α
    push = 0.35,                  -- 按下：黑色薄膜的 α
    menu = { 0.06, 0.85 },        -- 黑框外觀的選單底（灰階、α）
    hud = { 0.102, 0.80 },        -- 職業色邊外觀的選單底（套組 HUD 皮）
    native = 0.55,                -- 原生外觀的選單底（純黑的 α）
    cell = 0.15, cellHot = 0.25,  -- 「格」的底：閒置比選單亮一階、滑入再亮一階
    gold = { 1, 0.82, 0 },        -- 原生外觀的外圈（貼近暴雪自己的高亮）
    bad = { 0.9, 0.2, 0.2 },      -- 拒收：紅是語意（「錯」），不是裝飾
}
Skin.PALETTE = PALETTE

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
    -- 「放開就換掉這顆／跟這顆互換」的目標標記（A3 的 Drop／Move）：只換明暗，不換色相
    local mark = P.NoSnap(art:CreateTexture(nil, "OVERLAY", nil, 5))
    mark:SetAllPoints(e)
    mark:SetTexture(WHITE)
    mark:SetBlendMode("ADD")
    mark:SetVertexColor(1, 1, 1, 0.3)
    mark:Hide()
    e.mfMark = mark
end

------------------------------------------------------------
-- 「格」：尾端「+」、+ 放置格、浮起圖示、預覽殘影共用的一套貼圖
--   holder 上的欄位：mfBg mfIcon mfFrame mfBorder mfPlus（＋blizzard 外觀才建的 mfMask）
--   十字是圖記不是髮絲線：CreateLine，線粗 P.Scale（跟著按鈕縮放，.claude/notes/wow-1px-border-rules.md 第 6 點）
------------------------------------------------------------
local function BuildCell(art, h)
    local bg = P.NoSnap(art:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints(art)
    bg:SetTexture(WHITE)
    h.mfBg = bg
    local icon = P.NoSnap(art:CreateTexture(nil, "ARTWORK"))
    icon:SetAllPoints(art)
    icon:Hide()
    h.mfIcon = icon
    local frame = P.NoSnap(art:CreateTexture(nil, "OVERLAY", nil, 6))
    frame:SetAllPoints(art)
    frame:Hide()
    h.mfFrame = frame
    h.mfBorder = NewBorder(art)
    h.mfPlus = { art:CreateLine(nil, "OVERLAY", nil, 7), art:CreateLine(nil, "OVERLAY", nil, 7) }
    h.mfArtOf = art
end

local function BuildTail(t)
    local art = Frames.Art(t)
    BuildCell(art, t)
    art:SetAlpha(0)
end

function Skin.Cell(parent)
    local c = CreateFrame("Frame", nil, parent)
    BuildCell(c, c)
    return c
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
local tailState = {}

local function RelayoutSet(set, key)
    -- 片段 place 會改選單的 level；美術層是普通框，跟著對齊（底在圖示之下、邊與字在冷卻之上）
    local menuArt = Frames.Art(set.menu)
    menuArt:SetFrameLevel(set.menu:GetFrameLevel())
    for i = 1, MAX do
        local e = set.entries[i]
        Frames.Art(e):SetFrameLevel(e:GetFrameLevel() + 3)
    end
    Frames.Art(set.tail):SetFrameLevel(set.tail:GetFrameLevel() + 3)
    local px = P.Pixel(1, set.menu)
    if lastPx[key] == px then return end
    lastPx[key] = px
    LayoutBorder(set.menu.mfBorder, Frames.Art(set.menu), px)
    for i = 1, MAX do
        local e = set.entries[i]
        LayoutBorder(e.mfBorder, Frames.Art(e), px)
    end
    set.tail.mfPx = nil
    Skin.PaintCell(set.tail, set.tail, tailState[key] or "plus")
end

function Skin.Relayout(f)
    local set = Frames.Get(f)
    if set then RelayoutSet(set, f) end
end

-- 冷卻轉圈的範圍：原生外觀照暴雪快捷列的比例內縮（45 的圖示內縮 3、充能 2 ⇒ 選單裡 30 的圖示內縮 2／1.33），
-- 不然方角會露在圓角遮罩外（審查 外觀 9）；其他外觀鋪滿直角的圖示
local function CooldownInset(e, inset)
    for _, cd in ipairs({ e.mfCooldown, e.mfCharge }) do
        cd:ClearAllPoints()
        if inset > 0 then
            local k = (cd == e.mfCharge) and inset * 2 / 3 or inset
            cd:SetPoint("TOPLEFT", e, "TOPLEFT", k, -k)
            cd:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", -k, k)
        else
            cd:SetAllPoints(e)
        end
    end
end

local function ApplyEntry(e, skin, r, g, b)
    local icon = e.mfIcon
    if e.mfCooldown and e.mfCharge then CooldownInset(e, skin == "blizzard" and 2 or 0) end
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
        e.mfHover:SetVertexColor(1, 1, 1, PALETTE.hover)
        e.mfPushed:SetTexture(WHITE)
        e.mfPushed:SetVertexColor(0, 0, 0, PALETTE.push)
    end
end

-- 一組選單的上色（實際的選單與設定頁的示意共用；key＝lastPx／tailState 的索引）
local function PaintSet(set, key)
    local skin = Skin.Current()
    local p = ns.profile or {}
    local back = p.background ~= false
    local alpha = p.backAlpha or 1
    local menu = set.menu
    local r, g, b = ClassColor()
    -- 透明度只乘在底色上；1px 邊固定 α1（套組 HUD 皮：邊是不透明的線，審查 外觀 6）。要連邊都不要＝關掉背景
    if skin == "class" then
        menu.mfBg:SetVertexColor(PALETTE.hud[1], PALETTE.hud[1], PALETTE.hud[1], PALETTE.hud[2] * alpha)
        ColorBorder(menu.mfBorder, r, g, b, back and 1 or 0)
    elseif skin == "blizzard" then
        menu.mfBg:SetVertexColor(0, 0, 0, PALETTE.native * alpha)
        ColorBorder(menu.mfBorder, 0, 0, 0, 0)
    else
        menu.mfBg:SetVertexColor(PALETTE.menu[1], PALETTE.menu[1], PALETTE.menu[1], PALETTE.menu[2] * alpha)
        ColorBorder(menu.mfBorder, 0, 0, 0, back and 1 or 0)
    end
    menu.mfBg:SetShown(back)
    for i = 1, MAX do ApplyEntry(set.entries[i], skin, r, g, b) end
    -- 「+」格：同一套框；底比選單亮一階、十字白（Skin.PaintCell）
    lastPx[key] = nil
    RelayoutSet(set, key)
end

function Skin.Apply(f)
    local set = Frames.Get(f)
    if set then PaintSet(set, f) end
end

------------------------------------------------------------
-- 設定頁的示意（說明頁四步、一般頁的外觀預覽）：普通框建一組「假的選單」，
-- 零件（Display.BuildEntry、Build）、上色（PaintSet、PaintCell）、排版（Shape.Layout＋Metrics）全部走實際那一套，
-- 只有位置用插件 Lua 擺（實際的是片段 place，同一套數字，Snippets_test 逐格比對過）。
-- 切外觀時示意跟著變——使用者拿它檢查樣式（.claude/notes/feedback-preview-shares-real-paint-code.md）
--   set = Skin.Sample(parent)
--   Skin.LayoutSample(set, host, n, shape, opts?)   opts = { tail = bool, size = number }
--   Skin.PaintSample(set)                            依目前外觀重畫（切外觀時叫）
------------------------------------------------------------
function Skin.Sample(parent)
    local menu = CreateFrame("Frame", nil, parent)
    local set = { menu = menu, entries = {}, sample = true }
    for i = 1, MAX do
        local e = CreateFrame("Button", nil, menu)
        e:SetSize(30, 30)
        e:EnableMouse(false)
        ns.Display.BuildEntry(e)
        e:Hide()
        set.entries[i] = e
    end
    set.tail = CreateFrame("Frame", nil, menu)
    set.tail:SetSize(30, 30)
    Build(set)
    Frames.Art(set.tail):SetAlpha(1)
    PaintSet(set, set)
    return set
end

function Skin.PaintSample(set)
    PaintSet(set, set)
end

function Skin.LayoutSample(set, host, n, shape, opts)
    opts = opts or {}
    local Shape = ns.Shape
    local hw = host:GetWidth()
    local m = Shape.Metrics(Shape.M.BASE, 1)
    local lay = Shape.Layout(shape, n, m, Shape.M.BASE, Shape.M.BASE, opts.tail)
    -- 選單座標（圖示永遠 30）× 縮放＝宿主寬 ÷ 45 × 大小（同片段 place，決策 A2-3）
    local k = (hw / Shape.M.BASE) * (opts.size or 1)
    local menu = set.menu
    menu:SetScale(k)
    local R = lay.rect
    menu:ClearAllPoints()
    menu:SetSize(R.r - R.l, R.t - R.b)
    -- 錨點位移以選單自己（縮放後）的單位計（.claude/notes/wow-setscale-offset-units.md），選單座標直接用
    menu:SetPoint("CENTER", host, "CENTER", (R.l + R.r) / 2, (R.b + R.t) / 2)
    for i = 1, MAX do
        local e = set.entries[i]
        local c = lay.cells[i]
        if i <= n and c then
            e:ClearAllPoints()
            e:SetPoint("CENTER", menu, "CENTER", c.x - (R.l + R.r) / 2, c.y - (R.b + R.t) / 2)
            e:Show()
        else
            e:Hide()
        end
    end
    local tc = opts.tail and lay.cells[n + 1]
    if tc then
        set.tail:ClearAllPoints()
        set.tail:SetPoint("CENTER", menu, "CENTER", tc.x - (R.l + R.r) / 2, tc.y - (R.b + R.t) / 2)
        set.tail:Show()
    else
        set.tail:Hide()
    end
    menu:Show()
    lastPx[set] = nil
    RelayoutSet(set, set)
    return lay
end

------------------------------------------------------------
-- 「格」的上色（A3）
--   plus  閒置：底比選單亮一階（0.15）、白十字；黑框／原生外觀邊是黑的、職業色邊外觀邊是職業色 ×0.55
--   hot   滑入：底再亮一階（0.25）、十字全亮、職業色邊全亮（只換明暗，色相不動；技能 miliui-color-states）
--   bad   滿了／拒收：底與十字偏紅（狀態本身就是「錯」，紅色是語意不是裝飾）
--   icon  顯示一張圖（浮起的圖示、預覽殘影）：不畫底與十字，alpha 由呼叫端給
--   ⚠ 1px 邊照框自己的有效縮放換算（選單被 SetScale 過），跟上次不同才重設
------------------------------------------------------------
local BAD = PALETTE.bad

function Skin.Colors()
    local skin = Skin.Current()
    local r, g, b = ClassColor()
    return skin, r, g, b
end

function Skin.RingColor()
    local skin = Skin.Current()
    if skin == "class" then return ClassColor() end
    if skin == "blizzard" then return PALETTE.gold[1], PALETTE.gold[2], PALETTE.gold[3] end
    return 1, 1, 1
end

function Skin.PaintCell(h, sizeFrame, state, icon, alpha)
    local art = h.mfArtOf
    if not art then return end
    local skin, r, g, b = Skin.Colors()
    local px = P.Pixel(1, sizeFrame)
    if h.mfPx ~= px then
        h.mfPx = px
        LayoutBorder(h.mfBorder, art, px)
    end
    local w = sizeFrame:GetWidth() or 30
    local arm = w * 0.27
    local plus = h.mfPlus
    plus[1]:SetStartPoint("CENTER", art, -arm, 0); plus[1]:SetEndPoint("CENTER", art, arm, 0)
    plus[2]:SetStartPoint("CENTER", art, 0, -arm); plus[2]:SetEndPoint("CENTER", art, 0, arm)
    local th = P.Scale(2)
    plus[1]:SetThickness(th); plus[2]:SetThickness(th)

    local showIcon = (state == "icon" or state == "hot") and icon ~= nil
    if showIcon then
        h.mfIcon:SetTexture(icon)
        h.mfIcon:SetDesaturated(false)
        h.mfIcon:SetVertexColor(1, 1, 1)
        h.mfIcon:SetAlpha(alpha or 1)
        h.mfIcon:Show()
    else
        h.mfIcon:Hide()
    end
    -- 原生外觀：圓角遮罩＋快捷列的框；其餘：裁邊直角。遮罩建一次留著、用旗標掛／卸
    -- （遮罩銷毀不掉，每切一次就新建一張會一直累積；同 ApplyEntry，審查 3-7）
    if skin == "blizzard" then
        if not h.mfMask then
            h.mfMask = art:CreateMaskTexture()
            h.mfMask:SetAllPoints(art)
            h.mfMask:SetAtlas(ATLAS.mask, false)
        end
        if not h.mfMasked then
            h.mfIcon:AddMaskTexture(h.mfMask)
            h.mfBg:AddMaskTexture(h.mfMask)
            h.mfMasked = true
        end
        h.mfIcon:SetTexCoord(0, 1, 0, 1)
        h.mfFrame:SetAtlas(ATLAS.frame)
        h.mfFrame:Show()
    else
        h.mfIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        h.mfFrame:Hide()
        if h.mfMasked then
            h.mfIcon:RemoveMaskTexture(h.mfMask)
            h.mfBg:RemoveMaskTexture(h.mfMask)
            h.mfMasked = false
        end
    end

    local bgr, bga = PALETTE.cell, 0.9
    local cross, ca = 1, 0.8
    local br, bg2, bb, ba = 0, 0, 0, 1
    if skin == "class" then br, bg2, bb, ba = r, g, b, 0.55 end
    if state == "hot" then
        bgr, ca = PALETTE.cellHot, 1
        if skin == "class" then ba = 1 end
    elseif state == "bad" then
        ca = 1
        if skin == "class" then br, bg2, bb, ba = BAD[1], BAD[2], BAD[3], 1 end
    end
    if skin == "blizzard" then ba = 0 end
    if state == "bad" then
        h.mfBg:SetVertexColor(0.30, 0.05, 0.05, 0.92)
        for i = 1, 2 do plus[i]:SetColorTexture(BAD[1], BAD[2], BAD[3], ca) end
    else
        h.mfBg:SetVertexColor(bgr, bgr, bgr, bga)
        for i = 1, 2 do plus[i]:SetColorTexture(cross, cross, cross, ca) end
    end
    local iconOnly = (state == "icon")
    h.mfBg:SetShown(not iconOnly)
    -- 滑入時預覽圖示蓋在十字上：十字收起來，看得到「放下去會是這顆」
    plus[1]:SetShown(not showIcon); plus[2]:SetShown(not showIcon)
    ColorBorder(h.mfBorder, br, bg2, bb, iconOnly and ba * (alpha or 1) or ba)
end

function Skin.Mark(e, on)
    if e and e.mfMark then e.mfMark:SetShown(on and true or false) end
end

-- 尾端「+」格的狀態（滑入、滿了）。tail 的美術層 alpha 另外由 ShowTail 管（游標上有沒有東西）
function Skin.TailState(f, state)
    state = state or "plus"
    if tailState[f] == state then return end
    tailState[f] = state
    local set = type(f) == "table" and f or Frames.Get(f)
    if set then Skin.PaintCell(set.tail, set.tail, state) end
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

-- 建零件與上色分兩段（Secure/Frames.lua 的說明）：上色要用到別的模組建的圖示與冷卻，不能跟建零件同一段
ns.RegisterCallback("FramesCreated", "Skin", function(_, set) Build(set) end)
ns.RegisterCallback("FramesBuilt", "Skin", function(f) Skin.Apply(f) end)

ns.OnStart("secure", function()
    Root.On("OnPlaced", function(f) Skin.Relayout(f) end)
end)
-- 外觀只跟設定檔的三個值有關（外觀、背景、透明度）：佈置完只有切設定檔才要整套重塗。新建的框在 FramesCreated
-- 各自塗過，設定頁改外觀走 Options 的 Cosmetic；其他佈置（重排、加入、跟隨）外觀沒變，不每次重設 12 顆的貼圖（審查 2-2）
ns.RegisterCallback("Laid", "Skin", function(reason) if reason == "profile" then Skin.ApplyAll() end end)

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
