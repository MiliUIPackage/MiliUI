------------------------------------------------------------
-- 框後面的毛筆墨跡（frame.ink：水墨四款樣式會打開，其他樣式也可以自己開）
--
-- 參考 GW2UI 的「框後面墊一大團墨」：一張白色剪影＋alpha 的貼圖（Core/Media.lua 的 M.INK），
-- 照條與頭像的位置拉伸、上墨色（朱墨多一層朱色）。貼圖與錨點數字由技能 miliui-ink-textures 產生。
--
-- 怎麼貼（Ink.Geometry）：貼圖裡有三個錨點 —— 起筆 hx（墨團／起筆的位置）、血條遠端 ex、
-- 主幹的中線 my。起筆對到頭像中心、ex 對到血條遠離頭像的那一端，水平比例就定了；
-- 高照寬等比例算、再乘垂直拉伸 k；my 對到「名字那一行頂 ～ 能量條底」的中線。
-- 頭像在條的右邊（目標側）就整張水平翻過來，筆尾往左拖。
-- 沒有圓形頭像（「某某的目標」、玩家在別的樣式自己開）：起筆不往框外伸，貼圖左緣對齊條的左緣往左 4，
-- 墨團壓在條的左段底下、筆尾一樣拖出右端（水彩換小張，往左多少、翻不翻由小張自己給，見下面）。
--
-- 只看設定表、不讀任何 frame 的幾何：框可能錨在別的框上，幾何讀起來不一定是明文；
-- 樣式庫的示意圖（Options/StylePicker.lua）也拿同一支算，示意圖跟實際貼的位置才會一致。
--
-- 疊層（ns.ApplyInk）：墨跡 0 ＜ 驅散光暈（ns.DISPEL_HIGHLIGHT_LEVEL 2，holder 在它下面一層）＜ 條。
-- 光暈在框體外、畫在墨跡上面；圓相（頭像層級＋1，Elements/Portrait.lua）又疊在光暈前面
-- ——符合「光暈壓到最底、誰都可以疊在它前面」。墨跡跟圓相都不進視覺框體（Core/UnitFrame.lua 的
-- BodyBounds 只收條），光暈與滑鼠框只框條。
-- 墨跡跟底板（frame.panel，ns.ApplyPanel）都在 0 層，同層 frame 的前後不保證：四款水墨不開底板，
-- 玩家自己兩個都開的話誰蓋誰不一定，不特別處理。
--
-- 水彩（frame.ink = "watercolor"，水彩樣式；貼圖與錨點是 Media.INK.watercolor，技能 miliui-uf-craft-textures 產的）
-- 走同一套，多三件事：
--   * def.color ＝ "unit"：整張上**血條的填充色**（不是墨色）。登記進單位色（Core/Shapes.lua 的 RegisterUnitTint，key "ink"），
--     血條上色那一處一次刷——顏色可能是秘密值，這裡只傳不讀、不算術
--   * def.alphaScale：不透明度 ＝ inkAlpha × alphaScale（0.92 × 0.78 ≈ 0.72，草稿的濃度；玩家的滑桿照樣有效）
--   * def.small：沒有圓形頭像時（「某某的目標」）換用小一號的貼圖與錨點（大張的暈染是照「包住頭像」畫的，小框沒頭像會空一截）
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

ns.Ink = {}
local Ink = ns.Ink

-- 同 Core/UnitFrame.lua 的 Scale：版面單位對齊實體像素
local Scale = function(v) return ns.P.Scale(v or 0) end

-- 沒有圓形頭像時，貼圖左緣在條左緣往左多少
local LEFT_BLEED = 4

------------------------------------------------------------
-- 墨跡的矩形（純函式）
--
-- udb：一個單位的設定表（units.<key>，或 Styles.Build 的結果）。
-- 回傳 nil（不畫）或 { left, top, w, h, flip, alphaScale, layers = { { file, color = "ink"|"accent"|"unit" }, … } }，
-- left／top 是框座標（相對框 TOPLEFT、往下為負，同元件座標）；alphaScale ＝ def.alphaScale（沒有就 nil ＝ 1）。
------------------------------------------------------------
function Ink.Geometry(udb)
    local fdb = type(udb) == "table" and udb.frame
    local def = type(fdb) == "table" and Media.INK[fdb.ink]
    if not def then return nil end
    local els = type(udb.elements) == "table" and udb.elements or {}
    local hp = els.hpbar
    if type(hp) ~= "table" or hp.enabled == false then return nil end

    -- 條那一段：左右是血條；上緣是血條頂，名字那一行在條的上方就取它的頂；下緣取血條與能量條較低的那個
    local barL = tonumber(hp.x) or 0
    local barR = barL + (tonumber(hp.w) or 0)
    if barR <= barL then return nil end
    local top = tonumber(hp.y) or 0
    local bottom = top - (tonumber(hp.h) or 0)
    local mp = els.mpbar
    if type(mp) == "table" and mp.enabled ~= false then
        bottom = math.min(bottom, (tonumber(mp.y) or 0) - (tonumber(mp.h) or 0))
    end
    -- 名字：框層文字裡含 [name 的條目（含「等級 ＋ 名字」那種），跟條那一段左右重疊、頂比血條頂高
    for _, t in ipairs(type(els.texts) == "table" and els.texts or {}) do
        if type(t) == "table" and t.enabled ~= false and type(t.pattern) == "string"
                and t.pattern:find("[name", 1, true) then
            local x1 = tonumber(t.x) or 0
            local x2 = x1 + (tonumber(t.w) or 0)
            local ty = tonumber(t.y) or 0
            if x1 < barR and barL < x2 and ty > top then top = ty end
        end
    end
    local midY = (top + bottom) / 2

    -- 起筆與筆尾的 x。沒有圓形頭像、而且這款有小張（水彩）⇒ 錨點與貼圖都換小張的（d）
    local p = els.portrait
    local circle = type(p) == "table" and p.enabled ~= false and p.shape == "circle"
    local d = (not circle and type(def.small) == "table") and def.small or def
    local hx, ex = d.hx, d.ex
    local headX, endX, flip
    if circle then
        headX = (tonumber(p.x) or 0) + (tonumber(p.w) or 0) / 2
        flip = headX > (barL + barR) / 2          -- 頭像在條的右邊 ⇒ 整張翻過來、筆尾往左
        endX = flip and barL or barR
    else
        -- 貼圖左緣（headX − hx·drawW）＝ barL − bleed，drawW ＝ (barR − headX) / (ex − hx)，解出 headX：
        --   headX·ex ＝ (barL − bleed)(ex − hx) ＋ hx·barR
        -- bleed：墨跡 LEFT_BLEED（4，墨團壓在條的左段底下）；水彩的小張自己給（d.bleed，暈染要包住條的左端）
        local bleed = tonumber(d.bleed) or LEFT_BLEED
        flip = false
        endX = barR
        headX = ((barL - bleed) * (ex - hx) + hx * barR) / ex
    end
    local span = math.abs(endX - headX)
    if span <= 0 then return nil end

    -- 起筆到血條遠端在貼圖裡佔 ex − hx ⇒ 整張的寬；高照貼圖比例再乘垂直拉伸
    local drawW = span / (ex - hx)
    local drawH = drawW * d.aspect * d.k
    -- 翻過來時起筆在貼圖的 1 − hx
    local left = flip and (headX - (1 - hx) * drawW) or (headX - hx * drawW)
    -- my 從貼圖頂往下量 ⇒ 貼圖頂在中線上方 my·drawH
    local topY = midY + d.my * drawH
    -- 小張可以整張水平翻過來貼（d.flip，水彩：原圖的淡尾在左，翻過來才是「頭實、尾淡出」跟大張同一個方向）。
    -- 小張只走上面「沒有圓形頭像」那條路（位置照不翻算）⇒ 它的錨點量的是**翻過來之後**的那張圖，這裡只翻貼圖座標
    if d ~= def and d.flip then flip = true end

    local layers = {}
    if d ~= def then
        -- 小張（水彩）：一張，顏色同大張
        layers[1] = { file = d.file, color = def.color or "ink" }
    elseif #def.files >= 2 then
        -- 朱墨：底層整張上朱色（淡墨暈變成朱色）、上層只有濃墨的主幹上墨色
        layers[1] = { file = def.files[1], color = "accent" }
        layers[2] = { file = def.files[2], color = "ink" }
    else
        -- 一張：上墨色；水彩上血條的填充色（def.color "unit"）
        layers[1] = { file = def.files[1], color = def.color or "ink" }
    end
    return { left = left, top = topY, w = drawW, h = drawH, flip = flip, layers = layers, alphaScale = def.alphaScale }
end

------------------------------------------------------------
-- 套到框上（照 ns.ApplyPanel 的寫法）：Core/UnitFrame.lua 的 ns.BuildElements 開頭叫，
-- 真實框與預覽孿生都會走到
------------------------------------------------------------
local MAX_LAYERS = 2

function ns.ApplyInk(uf)
    local g = Ink.Geometry(uf.db)
    if not g then
        if uf.ink then uf.ink:Hide() end
        -- 上一款是水彩的話它的那層還登記在單位色裡：拿掉（藏起來的貼圖不必再刷）
        if ns.Shapes then ns.Shapes.RegisterUnitTint(uf, "ink", nil) end
        return
    end
    local f = uf.ink
    if not f then
        f = CreateFrame("Frame", nil, uf)
        f:EnableMouse(false)
        f.tex = {}
        uf.ink = f
    end
    -- 層級 0：在所有元件與驅散光暈底下（理由見檔頭）
    f:SetFrameLevel(0)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", uf, "TOPLEFT", Scale(g.left), Scale(g.top))
    f:SetSize(Scale(g.w), Scale(g.h))

    local fdb = uf.db.frame
    -- 不透明度 ＝ 玩家的 inkAlpha × 這款的 alphaScale（水彩 0.78；墨跡沒有 ＝ 1）
    local alpha = (tonumber(fdb.inkAlpha) or 0.92) * (tonumber(g.alphaScale) or 1)
    local unitTex = {}
    for i = 1, MAX_LAYERS do
        local layer = g.layers[i]
        local t = f.tex[i]
        if layer then
            if not t then
                -- 兩層疊在同一層 BACKGROUND，sublevel 0／1 決定上下（朱墨：朱色在下、墨色在上）
                t = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND", nil, i - 1))
                t:SetAllPoints(f)
                f.tex[i] = t
            end
            t:SetTexture(layer.file)
            if g.flip then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
            if layer.color == "unit" then
                -- 水彩：下面一起登記進單位色（立刻套上一次血條的色，可能是秘密值：只傳不讀；沒有就先中灰）
                unitTex[#unitTex + 1] = t
            else
                local c = layer.color == "accent" and fdb.inkAccent or fdb.inkColor
                if type(c) ~= "table" then
                    c = layer.color == "accent" and ns.DB.INK_ACCENT or ns.DB.INK_COLOR
                end
                t:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, alpha)
            end
            t:Show()
        elseif t then
            t:Hide()
        end
    end
    -- 單位色登記（key "ink"）：水彩的那層登記、alpha 照上面算的；不是水彩 ⇒ 空表 ＝ 把這個 key 拿掉
    -- （上一款是水彩、這一款是墨跡時，那張貼圖已經改上墨色，不能再被血條上色蓋回去）
    if ns.Shapes then ns.Shapes.RegisterUnitTint(uf, "ink", unitTex, alpha) end
    f:Show()
end
