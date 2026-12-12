------------------------------------------------------------
-- 按鈕樣式
--
-- 一款樣式＝「按鈕長什麼形狀、字放哪、顏色怎麼分配」。版面（顆數、寬度平分、磁吸）
-- 還是 ChatBar.lua 的 UpdateLayout 在算，這裡只回答它三件事：
--   S.Def()            這款的版面參數（字在裡面還是上面、間距、畫不畫底條、固定長寬比）
--   S.Layout(bu, w, h) 按鈕大小定了之後擺形狀貼圖（只在脫戰的排版裡呼叫）
--   S.Paint(bu)        上色（顏色變了、滑鼠滑過都會呼叫；只寫顏色與顯示，戰鬥中也安全）
--
-- 形狀全部是按鈕自己的貼圖，不建子框：骰／開怪／重置是 secure 鈕，貼圖不受保護、
-- 戰鬥中照樣能換色與顯示隱藏。
--
-- 存檔值是下面 ORDER 裡的代號（cb.Style），顯示名稱在語系檔——改名不必遷移。
-- 貼圖由 .claude/skills/miliui-chatbar-icons/scripts/chatbar-shapes.py 產生，
-- 這裡的幾何常數要跟腳本一致。
------------------------------------------------------------
local _, ns = ...

local S = {}
ns.Style = S

local MEDIA = "Interface\\AddOns\\MiliUI_ChatBar\\Media\\"

-- 跟 chatbar-shapes.py 同名的常數
local SLANT    = 0.32   -- 斜切：上緣往右推的量 ÷ 高度
local GLOW_PAD = 0.5    -- 斜切光暈往外留的邊 ÷ 高度
local GLOW_IN  = 0.72   -- 光暈端片往形狀裡吃的量 ÷ 高度
local HEX_PAD  = 0.25   -- 六角光暈往外留的邊 ÷ 六角高度
local HEX_ASPECT = 0.866

local floor, min, max = math.floor, math.min, math.max

S.ORDER = { "classic", "chip", "plate", "tag", "pips", "hex" }

-- inside ：字與圖示放在按鈕裡（否則在按鈕上方）
-- gap    ：按鈕間距
-- bg     ：畫不畫聊天列的底條
-- aspect ：按鈕寬 ÷ 高固定（不吃「按鈕寬度」與自適應）
-- minH   ：按鈕高度下限 ÷ 字級（字在裡面的樣式要容得下字）
S.DEFS = {
    classic = { gap = 5, bg = true },
    chip    = { gap = 3, bg = false, inside = true, minH = 1.6 },
    plate   = { gap = 3, bg = false, inside = true, minH = 1.6 },
    tag     = { gap = 3, bg = false, inside = true, minH = 1.6 },
    pips    = { gap = 3, bg = true },
    hex     = { gap = 4, bg = false, inside = true, minH = 2.2, aspect = HEX_ASPECT },
}

S.active = "classic"

-- 把存檔裡的樣式讀進來。回傳「有沒有換」。
-- 換樣式會動到 secure 鈕的大小與位置，所以只由 UpdateLayout 在脫戰時呼叫——
-- 戰鬥中改設定，畫面上的樣式與 S.active 一起等到脫戰那次排版才換，兩邊不會錯開。
function S.Sync()
    local cb = MiliUI_ChatBar_DB and MiliUI_ChatBar_DB.Chatbar
    local key = cb and cb.Style
    if not S.DEFS[key] then key = "classic" end
    if key == S.active then return false end
    S.active = key
    return true
end

function S.Def()
    return S.DEFS[S.active]
end

function S.ButtonHeight(bh, fontSize)
    local def = S.Def()
    if def.minH then
        bh = max(bh, floor(fontSize * def.minH + 0.5))
    end
    return bh
end

-- 字在按鈕裡的樣式不描邊（深字壓在亮底上，描邊只會糊）
function S.FontFlags()
    return S.Def().inside and "" or "OUTLINE"
end

------------------------------------------------------------
-- 貼圖
------------------------------------------------------------
local function Tex(bu, layer, sub, file)
    local t = bu:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    t:Hide()
    return t
end

-- 斜切塊：左端蓋（三角）＋中段＋右端蓋。三張都帶同一條直向亮度，乘上頂點色就是成品。
local function NewSlant(bu, layer, sub)
    return {
        Tex(bu, layer, sub, "shape-slant-l.png"),
        Tex(bu, layer, sub, "shape-slant-m.png"),
        Tex(bu, layer, sub, "shape-slant-r.png"),
    }
end

-- 光暈：右端片＝左端片上下左右都翻（平行四邊形是點對稱的）
local function NewGlow(bu, sub)
    local g = {
        Tex(bu, "BACKGROUND", sub, "shape-slant-glow-l.png"),
        Tex(bu, "BACKGROUND", sub, "shape-slant-glow-m.png"),
        Tex(bu, "BACKGROUND", sub, "shape-slant-glow-l.png"),
    }
    g[3]:SetTexCoord(1, 0, 1, 0)
    return g
end

local function ShowSet(set, shown)
    for i = 1, #set do set[i]:SetShown(shown) end
end

local function ColorSet(set, r, g, b, a)
    for i = 1, #set do set[i]:SetVertexColor(r, g, b, a or 1) end
end

-- 斜切塊貼在按鈕左下角，外接矩形 w × h（斜出去的部分算在 w 裡，整排才不會超出聊天列）
local function PlaceSlant(set, bu, w, h)
    local dx = min(h * SLANT, max(0.5, (w - 1) / 2))
    local l, m, r = set[1], set[2], set[3]
    l:ClearAllPoints()
    l:SetPoint("BOTTOMLEFT", bu, "BOTTOMLEFT", 0, 0)
    l:SetSize(dx, h)
    m:ClearAllPoints()
    m:SetPoint("BOTTOMLEFT", l, "BOTTOMRIGHT", 0, 0)
    m:SetSize(max(0.01, w - dx * 2), h)
    r:ClearAllPoints()
    r:SetPoint("BOTTOMLEFT", m, "BOTTOMRIGHT", 0, 0)
    r:SetSize(dx, h)
end

-- 光暈（或陰影：同一組圖染黑、往右下偏）。按鈕太窄、兩片端片會疊在一起時回傳 false。
local function PlaceGlow(set, bu, w, h, ox, oy)
    if w < h * GLOW_IN * 2 + 1 then return false end
    local pad = h * GLOW_PAD
    local pw, ph = pad + h * GLOW_IN, h + pad * 2
    local l, m, r = set[1], set[2], set[3]
    l:ClearAllPoints()
    l:SetPoint("BOTTOMLEFT", bu, "BOTTOMLEFT", -pad + ox, -pad + oy)
    l:SetSize(pw, ph)
    r:ClearAllPoints()
    r:SetPoint("BOTTOMRIGHT", bu, "BOTTOMRIGHT", pad + ox, -pad + oy)
    r:SetSize(pw, ph)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0)
    m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    return true
end

-- 一顆按鈕的全部形狀貼圖，第一次用到才建（玩家多半只用一款，但建起來很便宜，
-- 一次建齊比每款各自補洞好維護）。
local function Art(bu)
    local a = bu.styleArt
    if a then return a end
    a = {
        shadow = NewGlow(bu, -2),
        glow   = NewGlow(bu, -1),
        main   = NewSlant(bu, "BORDER", 0),
        accent = NewSlant(bu, "ARTWORK", 1),
        hexGlow = Tex(bu, "BACKGROUND", -1, "shape-hex-glow.png"),
        hexOut  = Tex(bu, "BORDER", 0, "shape-hex.png"),
        hexIn   = Tex(bu, "ARTWORK", 1, "shape-hex.png"),
    }
    bu.styleArt = a
    return a
end

local function HideAll(a)
    ShowSet(a.shadow, false)
    ShowSet(a.glow, false)
    ShowSet(a.main, false)
    ShowSet(a.accent, false)
    a.hexGlow:Hide()
    a.hexOut:Hide()
    a.hexIn:Hide()
end

------------------------------------------------------------
-- 上色
------------------------------------------------------------
local INK_R, INK_G, INK_B = 0.08, 0.08, 0.11

-- 壓在一塊顏色上的字：亮底用墨色，暗底用白（玩家自訂的頻道色什麼都有可能）
local function InkOn(r, g, b)
    if r * 0.299 + g * 0.587 + b * 0.114 > 0.5 then
        return INK_R, INK_G, INK_B
    end
    return 1, 1, 1
end

local function Label(bu, lr, lg, lb, ir, ig, ib)
    if bu.fs then bu.fs:SetTextColor(lr, lg, lb) end
    if bu.iconTint then bu.iconTint:SetVertexColor(ir, ig, ib) end
end

-- 每款回傳前自己把字色、圖示染色、各層顏色都寫完。r/g/b＝按鈕色，hover＝滑鼠在上面。
local PAINT = {}

function PAINT.classic(bu, a, r, g, b)
    Label(bu, r, g, b, r, g, b)
end

-- 彩色斜切塊，字壓在上面；滑過變白＋發光
function PAINT.chip(bu, a, r, g, b, hover)
    if hover then
        ColorSet(a.main, 1, 1, 1)
        Label(bu, INK_R, INK_G, INK_B, r, g, b)
    else
        ColorSet(a.main, r, g, b)
        local lr, lg, lb = InkOn(r, g, b)
        Label(bu, lr, lg, lb, 1, 1, 1)
    end
end

-- 深色斜切牌＋底部一道按鈕色；滑過整顆翻成按鈕色
function PAINT.plate(bu, a, r, g, b, hover)
    if hover then
        ColorSet(a.main, r, g, b)
        local lr, lg, lb = InkOn(r, g, b)
        Label(bu, lr, lg, lb, 1, 1, 1)
    else
        ColorSet(a.main, 0.17, 0.18, 0.21, 0.92)
        Label(bu, 1, 1, 1, r, g, b)
    end
    ColorSet(a.accent, r, g, b)
    ShowSet(a.accent, not hover)
end

-- 白牌深字，左側一截按鈕色；滑過變純白＋發光
function PAINT.tag(bu, a, r, g, b, hover)
    if hover then
        ColorSet(a.main, 1, 1, 1)
    else
        ColorSet(a.main, 0.90, 0.91, 0.94)
    end
    ColorSet(a.accent, r, g, b)
    Label(bu, 0.16, 0.17, 0.23, r, g, b)
end

-- 版面跟經典一樣（字在上面），色條換成斜格；滑過變白＋發光
function PAINT.pips(bu, a, r, g, b, hover)
    if hover then
        ColorSet(a.main, 1, 1, 1)
        Label(bu, 1, 1, 1, 1, 1, 1)
    else
        ColorSet(a.main, r, g, b)
        Label(bu, r, g, b, r, g, b)
    end
end

-- 深底六角＋按鈕色的框與柔光；滑過翻成白底
function PAINT.hex(bu, a, r, g, b, hover)
    a.hexOut:SetVertexColor(r, g, b)
    a.hexGlow:SetVertexColor(r, g, b, hover and 0.95 or 0.4)
    if hover then
        a.hexIn:SetVertexColor(1, 1, 1)
        Label(bu, INK_R, INK_G, INK_B, r, g, b)
    else
        a.hexIn:SetVertexColor(0.14, 0.15, 0.18)
        Label(bu, 1, 1, 1, r, g, b)
    end
end

-- 還沒照現行樣式排過版的按鈕不畫（形狀還沒擺好）；S.Layout 的最後一步會補畫。
function S.Paint(bu)
    local key = S.active
    if bu.styleKey ~= key then return end
    local r, g, b = bu.Icon:GetVertexColor()
    local a = bu.styleArt
    local hover = bu.hover and true or false

    if key == "classic" then
        bu.Icon:SetAlpha(1)
        if bu.SetBackdropColor and ns.BgColor then bu:SetBackdropColor(ns.BgColor()) end
    else
        -- 原本那塊色條與它的底留著當「按鈕色」的存放處，只是不畫
        bu.Icon:SetAlpha(0)
        if bu.SetBackdropColor then bu:SetBackdropColor(0, 0, 0, 0) end
        if bu.glowOK then
            ColorSet(a.glow, r, g, b, 0.9)
            ShowSet(a.glow, hover)
        end
    end
    PAINT[key](bu, a, r, g, b, hover)
end

------------------------------------------------------------
-- 排版：按鈕大小定了之後擺形狀。只在脫戰的 UpdateLayout 裡呼叫。
------------------------------------------------------------
function S.Layout(bu, w, h)
    local key = S.active
    local def = S.DEFS[key]
    local a = (key ~= "classic" or bu.styleArt) and Art(bu) or nil
    if a then HideAll(a) end

    bu.styleKey = key
    bu.glowOK = false
    -- 字／圖示相對按鈕中心的位移（字在裡面的樣式用；ChatBar.lua 擺圖示時也讀）
    bu.labelOX, bu.labelOY = 0, 0

    if key == "chip" or key == "plate" or key == "tag" or key == "pips" then
        PlaceSlant(a.main, bu, w, h)
        ShowSet(a.main, true)
        bu.glowOK = PlaceGlow(a.glow, bu, w, h, 0, 0)

        -- 浮在畫面上的三款墊一層陰影；斜格坐在底條上，不需要
        if key ~= "pips" and PlaceGlow(a.shadow, bu, w, h, 1, -2) then
            ColorSet(a.shadow, 0, 0, 0, 0.45)
            ShowSet(a.shadow, true)
        end

        local dx = min(h * SLANT, max(0.5, (w - 1) / 2))
        if key == "plate" then
            -- 底部一道：同斜率的矮平行四邊形，左緣跟主體的斜邊重合
            local sh = max(2, floor(h * 0.17 + 0.5))
            PlaceSlant(a.accent, bu, max(2, w - dx + sh * SLANT), sh)
            bu.labelOY = sh / 2
        elseif key == "tag" then
            -- 左側一截：整顆高、窄的平行四邊形
            local ww = min(w * 0.3, h * 0.6)
            PlaceSlant(a.accent, bu, ww + dx, h)
            ShowSet(a.accent, true)
            bu.labelOX = ww / 2
        end
    elseif key == "hex" then
        local hw = h * HEX_ASPECT
        a.hexOut:ClearAllPoints()
        a.hexOut:SetPoint("CENTER", bu, "CENTER", 0, 0)
        a.hexOut:SetSize(hw, h)
        a.hexOut:Show()
        a.hexIn:ClearAllPoints()
        a.hexIn:SetPoint("CENTER", bu, "CENTER", 0, 0)
        a.hexIn:SetSize(hw * 0.82, h * 0.82)
        a.hexIn:Show()
        a.hexGlow:ClearAllPoints()
        a.hexGlow:SetPoint("CENTER", bu, "CENTER", 0, 0)
        a.hexGlow:SetSize(hw + h * HEX_PAD * 2, h + h * HEX_PAD * 2)
        a.hexGlow:Show()
    end

    if bu.fs then
        bu.fs:ClearAllPoints()
        if def.inside then
            bu.fs:SetPoint("CENTER", bu, "CENTER", bu.labelOX, bu.labelOY)
        else
            bu.fs:SetPoint("BOTTOM", bu, "TOP", 0, 1)
        end
    end

    S.Paint(bu)
end
