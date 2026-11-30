------------------------------------------------------------
-- 形狀樣式的共用地基：斜切（slant）、膠囊（pill）的端蓋遮罩、形狀邊框（襯底）、柔和陰影、框的裝飾（frame.decor）
--
-- 貼圖由技能 miliui-uf-shape-textures 的腳本產生（Media/shape-*.png），不要手改。
--
-- 端蓋的道理：一整張形狀遮罩拉到條的大小，條一長斜角就變斜、圓頭就變扁。改成元件的左端與右端各掛一張「端蓋」遮罩，
--   大小＝端蓋寬 × 元件高，SetTexture(檔, "CLAMPTOWHITE", "CLAMPTOWHITE") ⇒ 遮罩範圍外一律保留，
--   兩張取交集就是整個形狀，元件多長都不變形。
--     斜切「/」：端蓋寬 ＝ SLANT_K × 高；左端 texcoord (0,1,0,1)、右端 (1,0,1,0)（轉 180°）
--          鏡像「\」（shapeFlip）：左端 (0,1,1,0)（上下翻）、右端 (1,0,0,1)（左右翻）
--     膠囊：端蓋寬 ＝ 高 ÷ 2（半圓，圓心在端蓋內側邊的中點）；左端 (0,1,0,1)、右端 (1,0,0,1)
--   ⇒ 斜切的四條斜邊（頭像、條、名牌、速度線）只要用同一個 K 就全部平行。
--
-- 遮罩一律建在**被遮貼圖所在的框**上（host:CreateMaskTexture()，host ＝ 貼圖的 GetParent()），錨點貼元件的矩形
-- （可跨框錨定）。一個框上的多張貼圖共用那一組兩張遮罩；跨框掛遮罩沒有文件依據，不用（同 MiliUI_CooldownManager 的
-- Core/Shape.lua）。所以一條血條的貼圖分在 clip、底色框、各個 StatusBar、光暈框…上，每個框各建一組。
--
-- 形狀的邊框用「襯底」：一張邊框色的純色貼圖，每邊比元件大 t（＝ Media.BorderInset()，預設 P.Pixel(1)＝1 實體像素），
--   掛同形狀的端蓋（端蓋寬照襯底自己的高算），墊在元件最底下 ⇒ 露出來的那一圈就是邊框。
--   ⚠ 斜切的襯底四邊各外擴 t，斜邊的垂直距離只有 t × (1 − K) ÷ √(1 ＋ K²) ≈ 0.6t（襯底的左斜邊
--   x ＝ K·y − t(1 − K)，水平差 0.64t），比上下邊細一點；膠囊的圓頭是同心圓，一圈都是 t。
-- 柔和陰影：shape-shadow-soft.png 三段拼（左半 tc 0..0.5、中段 tc 0.5 那一欄拉伸、右半 0.5..1），每段高 ＝ 元件高 ×
--   (1 ＋ 2 × SHADOW_PAD)，左右兩段寬各 ＝ 那個高的一半 ⇒ 圖裡的圓（直徑 ＝ 段高 ÷ 2 ＝ 元件高）剛好包住元件的兩個圓頭，
--   條多長圓頭都不變形；元件寬 ≤ 高（圓頭像）就只有左右兩半（中段寬 0）＝ 正圓。整組往下偏 SHADOW_DY、黑色 SHADOW_ALPHA。
--
-- 疊層：襯底 BACKGROUND −7、陰影 −8，跟元件自己的底色（BACKGROUND 0）在同一個框的話靠 sublevel 墊在底下；
--   條的底色在別的框（clip、獨立底色框）⇒ 另建一個子框、層級在條最底下那層 − 1（Shapes.UnderFrame）。
--
-- 只看設定值、不讀任何 frame 的幾何（條的 StatusBar 吃過秘密值，整個物件的幾何都是秘密，見 notes 的 wow-121-secret-values）。
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

ns.Shapes = {}
local Shapes = ns.Shapes

local MEDIA_PATH = "Interface\\AddOns\\MiliUI_UnitFrames\\Media\\"
local WHITE = "Interface\\BUTTONS\\WHITE8X8"
local WRAP = "CLAMPTOWHITE"

-- ⚠ 斜率跟 Media/shape-slant-end.png 的畫法綁在一起：貼圖裡斜邊從端蓋左下走到右上，端蓋寬 ＝ K × 高 才是這個斜率。
-- Core/Styles.lua 的斜切樣式拿它算每一條斜邊的位置
Shapes.SLANT_K = 0.36
-- ⚠ 跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 soft_shadow() 的 PAD 是同一個數：
-- 陰影圖四邊各留 PAD 倍的元件高給模糊（中間 1 ÷ (1 ＋ 2·PAD) 是元件本身）
Shapes.SHADOW_PAD = 0.5
Shapes.SHADOW_DY = -2           -- 陰影整組往下偏（版面單位）
Shapes.SHADOW_ALPHA = 0.5
Shapes.STRIPE_W = 4             -- 斜切文字底板的強調色斜條寬（版面單位，水平量）

Shapes.CAP_FILE = {
    slant = MEDIA_PATH .. "shape-slant-end.png",
    pill  = MEDIA_PATH .. "shape-pill-end.png",
}
Shapes.SHADOW_FILE = MEDIA_PATH .. "shape-shadow-soft.png"

-- 端蓋的 texcoord（left, right, top, bottom）：[形狀][鏡像] = { 左端, 右端 }
local CAP_TC = {
    slant = { [false] = { { 0, 1, 0, 1 }, { 1, 0, 1, 0 } },
              [true]  = { { 0, 1, 1, 0 }, { 1, 0, 0, 1 } } },
    pill  = { [false] = { { 0, 1, 0, 1 }, { 1, 0, 0, 1 } },
              [true]  = { { 0, 1, 0, 1 }, { 1, 0, 0, 1 } } },     -- 膠囊左右對稱，鏡像一樣
}

------------------------------------------------------------
-- 純函式
------------------------------------------------------------
-- 認得的形狀照回，其餘（nil、舊存檔、打錯字）一律 "rect"＝現狀
function Shapes.Normalize(shape)
    if shape == "slant" or shape == "pill" then return shape end
    return "rect"
end

function Shapes.IsShaped(shape)
    return shape == "slant" or shape == "pill"
end

-- 端蓋寬（版面單位）：斜切 K·h、膠囊 h ÷ 2、矩形 0
function Shapes.CapWidth(shape, h)
    h = tonumber(h) or 0
    if shape == "slant" then return Shapes.SLANT_K * h end
    if shape == "pill" then return h / 2 end
    return 0
end

-- 柔和陰影三段的矩形（相對元件 TOPLEFT、往下為負；版面單位）。w、h＝元件寬高。
-- 回傳 { { x, y, w, h, l, r }, … }（l、r ＝ 橫向 texcoord）；中段寬 ≤ 0 就不列
function Shapes.ShadowPieces(w, h)
    w, h = tonumber(w) or 0, tonumber(h) or 0
    if h <= 0 then return {} end
    local ph = h * (1 + 2 * Shapes.SHADOW_PAD)          -- 每段高
    local pw = ph / 2                                    -- 左右兩段寬
    local top = Shapes.SHADOW_PAD * h + Shapes.SHADOW_DY  -- 段頂（元件頂往上 PAD·h、再往下偏）
    -- 圖裡的圓心在左半的右緣 ⇒ 左段右緣對元件左圓頭的圓心（x ＝ h ÷ 2），右段左緣對右圓頭的圓心（x ＝ w − h ÷ 2）
    local cl, cr = h / 2, w - h / 2
    if cr < cl then cl, cr = w / 2, w / 2 end            -- 元件比高還窄：兩半併在正中
    local out = {
        { x = cl - pw, y = top, w = pw, h = ph, l = 0, r = 0.5 },
        { x = cr, y = top, w = pw, h = ph, l = 0.5, r = 1 },
    }
    if cr - cl > 0 then
        out[3] = { x = cl, y = top, w = cr - cl, h = ph, l = 0.5, r = 0.5 }
    end
    return out
end

------------------------------------------------------------
-- 端蓋遮罩
--
-- art：呼叫端存的狀態表（建一次就留著，放在我們自己的框上）：
--   art.pairs[host] = { 左, 右 }   host 上建的那一組遮罩
--   art.on[tex]     = 那一組        貼圖現在掛著哪一組（拿掉時要用同一組）
--   art.shape／art.flip／art.anchor／art.h   上一次套的（Extend 照這個補掛）
-- 冪等：形狀改回 "rect" 就全部拿掉、遮罩藏起來。
------------------------------------------------------------
local function Pair(art, host)
    art.pairs = art.pairs or {}
    local p = art.pairs[host]
    if not p and host and host.CreateMaskTexture then
        p = { host:CreateMaskTexture(), host:CreateMaskTexture() }
        art.pairs[host] = p
    end
    return p
end

local function PlaceCap(m, anchor, left, cw, file, tc)
    m:SetTexture(file, WRAP, WRAP)
    m:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    m:ClearAllPoints()
    if left then
        m:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
        m:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
    else
        m:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
        m:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
    end
    m:SetWidth(cw)
    m:Show()
end

local function Detach(art, tex)
    local p = art.on and art.on[tex]
    if not p then return end
    if tex.RemoveMaskTexture then
        pcall(tex.RemoveMaskTexture, tex, p[1])
        pcall(tex.RemoveMaskTexture, tex, p[2])
    end
    art.on[tex] = nil
end

-- 一張貼圖掛上它所在框的那一組（已經掛著就不動）。placed[host]＝這一輪擺過位置了
local function Attach(art, tex, placed)
    if not (tex and tex.AddMaskTexture and tex.GetParent) then return end
    local host = tex:GetParent()
    local p = host and Pair(art, host)
    if not p then return end
    if not placed[host] then
        local tc = CAP_TC[art.shape][art.flip]
        local cw = Shapes.CapWidth(art.shape, art.h)
        local file = Shapes.CAP_FILE[art.shape]
        PlaceCap(p[1], art.anchor, true, cw, file, tc[1])
        PlaceCap(p[2], art.anchor, false, cw, file, tc[2])
        placed[host] = true
    end
    if art.on[tex] ~= p then
        Detach(art, tex)
        tex:AddMaskTexture(p[1])
        tex:AddMaskTexture(p[2])
        art.on[tex] = p
    end
    return true
end

-- anchor：形狀的矩形（元件框，或襯底那張貼圖自己）；h：它的高（版面單位，跟 anchor 實際的高一致）
-- targets：要掛的貼圖。回傳形狀有沒有生效
function Shapes.Mask(art, anchor, shape, flip, targets, h)
    art.on = art.on or {}
    shape = Shapes.Normalize(shape)
    if shape == "rect" or not anchor then
        for tex in pairs(art.on) do Detach(art, tex) end
        for _, p in pairs(art.pairs or {}) do p[1]:Hide(); p[2]:Hide() end
        art.shape, art.anchor = nil, nil
        return false
    end
    art.shape, art.flip, art.anchor, art.h = shape, flip and true or false, anchor, tonumber(h) or 0
    local want, placed = {}, {}
    for _, tex in ipairs(targets or {}) do
        if Attach(art, tex, placed) then want[tex] = true end
    end
    for tex in pairs(art.on) do
        if not want[tex] then Detach(art, tex) end
    end
    for host, p in pairs(art.pairs or {}) do
        if not placed[host] then p[1]:Hide(); p[2]:Hide() end
    end
    return true
end

-- 照上一次 Mask 的形狀補掛幾張貼圖（後來才建出來的，例：漸染材質第一次上色時才建的疊層）
function Shapes.Extend(art, targets)
    if not (art and art.shape and art.anchor) then return end
    local placed = {}
    for host in pairs(art.pairs or {}) do placed[host] = true end      -- 位置上一次擺好了
    for _, tex in ipairs(targets or {}) do Attach(art, tex, placed) end
end

-- frame 自己的每一張 Texture（StatusBar 的填充＋漸染疊層）。
-- ⚠ StatusBar 吃過秘密值之後整個物件帶秘密：這裡只拿物件、問型別，一律 pcall，讀不到就當沒有
local function CollectTextures(out, frame)
    for _, r in ipairs({ frame:GetRegions() }) do
        if type(r) == "table" and r.AddMaskTexture and r.GetObjectType then
            local t = r:GetObjectType()
            if not ns.IsSecret(t) and t == "Texture" then out[#out + 1] = r end
        end
    end
end
function Shapes.Regions(frame, out)
    out = out or {}
    if frame and frame.GetRegions then pcall(CollectTextures, out, frame) end
    return out
end

------------------------------------------------------------
-- 襯底（形狀的邊框）與柔和陰影
--
-- host 上建：襯底一張（BACKGROUND −7）＋它自己的一組端蓋、陰影三張（BACKGROUND −8）。
-- 同一個 art 換過 host（條的層級改了，見 Shapes.UnderFrame）：舊 host 上那一份藏起來、留著（貼圖刪不掉）。
-- o = {
--   region  元件矩形（錨點）
--   w, h    元件寬高（版面單位、已 Scale）
--   shape   "rect"｜"slant"｜"pill"（rect 不畫襯底；陰影任何形狀都行）
--   flip    斜切鏡像
--   t       襯底每邊外擴多少（0／nil ＝ 不畫襯底）
--   color   { r, g, b, a } 襯底色（＝邊框色）
--   shadow  true ＝ 畫柔和陰影
-- }
------------------------------------------------------------
local function BackOf(art, host)
    art.backs = art.backs or {}
    local b = art.backs[host]
    if not b then
        b = { mask = {} }
        b.under = Media.NoSnap(host:CreateTexture(nil, "BACKGROUND", nil, -7))
        b.under:SetTexture(WHITE)
        b.shadow = {}
        for i = 1, 3 do
            local s = Media.NoSnap(host:CreateTexture(nil, "BACKGROUND", nil, -8))
            s:SetTexture(Shapes.SHADOW_FILE)
            b.shadow[i] = s
        end
        art.backs[host] = b
    end
    return b
end

local function HideBack(art, b)
    b.under:Hide()
    Shapes.Mask(b.mask, nil, "rect")
    for i = 1, 3 do b.shadow[i]:Hide() end
end

function Shapes.ClearBacking(art)
    if not art then return end
    for _, b in pairs(art.backs or {}) do HideBack(art, b) end
    if art.underFrame then art.underFrame:Hide() end
end

function Shapes.Backing(art, host, o)
    if not (art and host and o and o.region) then return end
    for h, b in pairs(art.backs or {}) do
        if h ~= host then HideBack(art, b) end
    end
    local b = BackOf(art, host)
    local region, shape = o.region, Shapes.Normalize(o.shape)
    local t = tonumber(o.t) or 0
    if shape ~= "rect" and t > 0 then
        local u = b.under
        local c = o.color or {}
        u:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
        -- 斜切的斜邊：四邊都外擴 t 的話，斜邊的垂直粗細只剩 t(1 − K)/√(1 ＋ K²) ≈ 0.6t（比上下邊細）。
        -- 襯底左右改外擴 ex，斜邊到條斜邊的水平距離 ＝ ex − K·t，垂直距離 ＝ (ex − K·t)/√(1 ＋ K²) ＝ t
        --   ⇒ ex ＝ t(√(1 ＋ K²) ＋ K) ≈ 1.42t（膠囊與矩形照舊四邊 t）
        local ex = t
        if shape == "slant" then
            local K = Shapes.SLANT_K
            ex = t * (math.sqrt(1 + K * K) + K)
        end
        u:ClearAllPoints()
        u:SetPoint("TOPLEFT", region, "TOPLEFT", -ex, t)
        u:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", ex, -t)
        -- 端蓋寬照襯底自己的高算（＝ 元件高 ＋ 2t）
        Shapes.Mask(b.mask, u, shape, o.flip, { u }, (tonumber(o.h) or 0) + 2 * t)
        u:Show()
    else
        b.under:Hide()
        Shapes.Mask(b.mask, nil, "rect")
    end
    if o.shadow then
        local pieces = Shapes.ShadowPieces(o.w, o.h)
        for i = 1, 3 do
            local s, pc = b.shadow[i], pieces[i]
            if pc then
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", region, "TOPLEFT", pc.x, pc.y)
                s:SetSize(pc.w, pc.h)
                s:SetTexCoord(pc.l, pc.r, 0, 1)
                s:SetVertexColor(0, 0, 0, Shapes.SHADOW_ALPHA)
                s:Show()
            else
                s:Hide()
            end
        end
    else
        for i = 1, 3 do b.shadow[i]:Hide() end
    end
end

-- 襯底與陰影自己的子框：parent 底下、層級 level（夾在 0 以上，每次重設：條的層級可能改過）
function Shapes.UnderFrame(art, parent, level)
    local f = art.underFrame
    if not f then
        f = CreateFrame("Frame", nil, parent)
        f:EnableMouse(false)
        f:SetAllPoints(parent)
        art.underFrame = f
    end
    f:SetFrameLevel(math.max(0, level or 0))
    f:Show()
    return f
end

------------------------------------------------------------
-- 條（Elements/Health.lua、Power.lua）
--
-- f       元件框（形狀的矩形；我們自己的框，狀態記在 f.shapeArt）
-- edb     條的設定（shape／shapeFlip／shadow／border／borderColor／level／bgLevel）
-- targets 條矩形裡畫的每一張貼圖
-- bgHost  底色所在的框。條最底下那層已經是 0、沒有更低的層可以放襯底時，改畫在這個框上
--         （同一個框靠 BACKGROUND sublevel 墊在底色下面）；nil ＝ 沒得退，照樣自己建子框（同層，前後不保證）
-- 回傳形狀有沒有生效（呼叫端在 Build 開頭就要知道，用 Shapes.IsShaped 判斷；這裡的回傳給 debug 用）
------------------------------------------------------------
function Shapes.ApplyBar(f, edb, targets, bgHost)
    local art = f.shapeArt
    if not art then
        art = {}
        f.shapeArt = art
    end
    local shape = Shapes.Normalize(edb.shape)
    local h = ns.P.Scale(edb.h or 10)
    local shaped = Shapes.Mask(art, f, shape, edb.shapeFlip, targets, h)
    -- 邊框：有形狀才改畫襯底（矩形條照舊是 backdrop 的 1px 邊）。粗細照全域邊框粗細，0 ＝ 不畫
    local t = (shaped and edb.border ~= false) and Media.BorderInset() or 0
    local shadow = edb.shadow == "soft"
    if t <= 0 and not shadow then
        Shapes.ClearBacking(art)
        return shaped
    end
    local level = tonumber(edb.level) or 0
    local base = math.min(level, tonumber(edb.bgLevel) or level)
    local host
    if base >= 1 or not bgHost then
        host = Shapes.UnderFrame(art, f, base - 1)
    else
        host = bgHost
        if art.underFrame then art.underFrame:Hide() end
    end
    local g = ns.db and ns.db.global
    Shapes.Backing(art, host, {
        region = f, w = ns.P.Scale(edb.w or 10), h = h, shape = shape, flip = edb.shapeFlip,
        t = t, color = edb.borderColor or (g and g.borderColor), shadow = shadow,
    })
    return shaped
end

------------------------------------------------------------
-- 框的裝飾（frame.decor，預設 nil）：樣式畫在框上的幾何小塊（斜切樣式的速度線）
--
-- frame.decor = { { x, y, w, h, shape = "rect"|"slant", flip, color = "unit"|"accent"|{r,g,b,a}, level = n }, … }
--   x／y／w／h 是元件座標（相對框 TOPLEFT、往下為負）；color "unit" ＝ 跟著血條目前的填充色
--   （Elements/Health.lua 上色那一處呼叫 Shapes.TintUnitDecor，不另外算顏色）、"accent" ＝ 自己的職業色。
-- 不吃滑鼠、不進視覺框體（Core/UnitFrame.lua 的 BodyBounds 只看條與頭像）。
-- 一塊一個子框（層級各自設）＋一張貼圖，池化：框刪不掉，換樣式只藏不丟（uf.decorPool）。
-- 真實框與預覽孿生都走 ns.BuildElements ⇒ 兩邊都畫。
------------------------------------------------------------
local DECOR_PLACEHOLDER = { r = 0.5, g = 0.5, b = 0.5 }     -- 血條還沒上過色（或關著）時的 unit 色

function ns.ApplyDecor(uf)
    local fdb = uf.db and uf.db.frame
    local list = type(fdb) == "table" and type(fdb.decor) == "table" and fdb.decor or nil
    local pool = uf.decorPool
    if not list and not pool then return end
    pool = pool or {}
    uf.decorPool = pool
    local unitTex = {}
    local n = 0
    for _, d in ipairs(list or {}) do
        if type(d) == "table" and (tonumber(d.w) or 0) > 0 and (tonumber(d.h) or 0) > 0 then
            n = n + 1
            local pc = pool[n]
            if not pc then
                local f = CreateFrame("Frame", nil, uf)
                f:EnableMouse(false)
                local tex = Media.NoSnap(f:CreateTexture(nil, "ARTWORK"))
                tex:SetTexture(WHITE)
                tex:SetAllPoints(f)
                pc = { frame = f, tex = tex, art = {} }
                pool[n] = pc
            end
            local f, tex = pc.frame, pc.tex
            f:SetFrameLevel(tonumber(d.level) or 2)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", uf, "TOPLEFT", ns.P.Scale(tonumber(d.x) or 0), ns.P.Scale(tonumber(d.y) or 0))
            f:SetSize(ns.P.Scale(d.w), ns.P.Scale(d.h))
            Shapes.Mask(pc.art, f, d.shape, d.flip, { tex }, ns.P.Scale(d.h))
            local c = d.color
            if c == "unit" then
                unitTex[#unitTex + 1] = tex
                -- 重建時沿用上一次血條的色（可能是秘密值：只傳不讀），沒有就先中灰，血條下一次上色就換掉
                local u = uf.decorTint or DECOR_PLACEHOLDER
                tex:SetVertexColor(u.r, u.g, u.b, 1)
            else
                if c == "accent" or type(c) ~= "table" then c = ns.AccentColor() end
                tex:SetVertexColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1)
            end
            f:Show()
        end
    end
    for i = n + 1, #pool do pool[i].frame:Hide() end
    uf.decorUnit = (#unitTex > 0) and unitTex or nil
end

-- 血條上色那一處（Elements/Health.lua 的 ApplyColors）把同一組 r,g,b 傳進來。
-- r,g,b 可能是秘密值（職業色的 C_ClassColor 管道）：只存、只傳給 SetVertexColor，不比較、不算術
function Shapes.TintUnitDecor(uf, r, g, b)
    local list = uf.decorUnit
    if not list then return end
    local t = uf.decorTint
    if not t then
        t = {}
        uf.decorTint = t
    end
    t.r, t.g, t.b = r, g, b
    for i = 1, #list do list[i]:SetVertexColor(r, g, b, 1) end
end
