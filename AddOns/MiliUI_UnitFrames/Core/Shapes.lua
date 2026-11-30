------------------------------------------------------------
-- 形狀樣式的共用地基：斜切（slant）、膠囊（pill）的端蓋遮罩、分格（segments）的 REPEAT 遮罩、形狀邊框（襯底）與粗外框、
-- 柔和陰影與硬陰影、像素框（PixelFrame）、框的裝飾（frame.decor）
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
-- 1b（像素、新粗獷）加的：
--   分格（shape "segments"）：一張 REPEAT 遮罩 shape-segmask-8.png（左 7/8 不透明、右 1/8 透明），錨在元件的
--     TOPLEFT／BOTTOMLEFT、寬 ＝ 節距 p。格距 g ＝ p ÷ 8，n 格總寬 n·p − g ＝ 元件寬 W ⇒ p ＝ W ÷ (n − 1/8)，
--     REPEAT 往右重複，第 n 個節距的透明那截剛好落在 W..n·p（元件外面）⇒ 最後一格收在右緣。圖案左右對稱，反向填充不用翻。
--     做法同 MiliUI_CooldownManager 的 Modules/AuraBar.lua（MaskPlan）。分格不改畫襯底（格距要透出底下）。
--   粗外框（outline > 0）：襯底改照 outline 的粗細畫，**矩形也畫**（取代 backdrop 的 1px 邊）。
--   硬陰影（shadow "hard"）：一張黑色、不透明的貼圖，矩形 ＝ 襯底的外輪廓（元件每邊外擴襯底粗細），整塊往右下偏
--     (d, −d)，d ＝ shadowOffset（預設 HARD_OFFSET）。形狀照襯底（端蓋）；沒有襯底的分格條照分格切（每一格自己的影子）。
--     畫在 BACKGROUND −8（襯底 −7 底下）。偏移一律往右下（光源在左上），鏡像的框也一樣。
--   像素框（Shapes.PixelFrame）：全部用純色貼圖拼的缺角黑框＋內填＋斜面，面板（frame.panelStyle "pixel"）與頭像外框
--     （ring "pixel"）共用。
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

-- 端蓋貼圖：[形狀][鏡像] = { 左端, 右端 }，每個方向各一張**預先翻好**的圖，遮罩的 texcoord 一律 (0, 1, 0, 1)。
-- ⚠ 不要用 SetTexCoord 去翻遮罩：2026-12-01 實機，斜切／膠囊只有不翻的左端蓋生效，右端與鏡像（翻過的）全部沒切到
--   （另一個可能是「一張貼圖只吃第一張遮罩」，探針確認中；預翻的圖兩種情況都不會更糟）。
--   圖由 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 flipped_variants() 產生。
local function capFiles(l, r) return { MEDIA_PATH .. l .. ".png", MEDIA_PATH .. r .. ".png" } end
Shapes.CAP_FILE = {
    slant = { [false] = capFiles("shape-slant-end", "shape-slant-end-r"),        -- 「/」
              [true]  = capFiles("shape-slant-end-ml", "shape-slant-end-mr") },  -- 「\」
    pill  = { [false] = capFiles("shape-pill-end", "shape-pill-end-r"),
              [true]  = capFiles("shape-pill-end", "shape-pill-end-r") },        -- 膠囊左右對稱，鏡像一樣
}
Shapes.SHADOW_FILE = MEDIA_PATH .. "shape-shadow-soft.png"
-- ⚠ 分格遮罩：跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 segmask(8) 綁在一起（右端 1/SEG_DEN 透明）
Shapes.SEG_FILE = MEDIA_PATH .. "shape-segmask-8.png"
Shapes.SEG_DEN = 8
Shapes.HEART_FILE = MEDIA_PATH .. "shape-heart.png"   -- 框的裝飾（frame.decor 的 tex "heart"）
Shapes.HARD_OFFSET = 3          -- 硬陰影預設往右下偏多少（版面單位；設定鍵 shadowOffset）
-- 像素框（PixelFrame）的顏色：內填深紫（alpha 由呼叫端給，面板是 panelAlpha）、上左亮斜面、下右暗斜面
Shapes.PIXEL_FILL  = { r = 0.14, g = 0.12, b = 0.20 }
Shapes.PIXEL_LIGHT = { r = 1, g = 1, b = 1, a = 0.27 }
Shapes.PIXEL_DARK  = { r = 0, g = 0, b = 0, a = 0.35 }

-- 端蓋的 texcoord（left, right, top, bottom）：[形狀][鏡像] = { 左端, 右端 }

------------------------------------------------------------
-- 純函式
------------------------------------------------------------
-- 認得的形狀照回，其餘（nil、舊存檔、打錯字）一律 "rect"＝現狀
local KNOWN_SHAPE = { slant = true, pill = true, segments = true }
function Shapes.Normalize(shape)
    if KNOWN_SHAPE[shape] then return shape end
    return "rect"
end

-- 有遮罩的形狀（斜切、膠囊、分格）：條不畫 backdrop 的 1px 邊、內容鋪滿元件矩形（Elements/Health.lua、Power.lua）
function Shapes.IsShaped(shape)
    return KNOWN_SHAPE[shape] == true
end

-- 端蓋形狀（兩端各掛一張端蓋）：斜切、膠囊。只有它們的 1px 邊改畫成襯底；分格不畫（格距要透出底下）
function Shapes.IsCapped(shape)
    return shape == "slant" or shape == "pill"
end

-- 分格的節距（版面單位）：n 格、格距 g ＝ p ÷ SEG_DEN，n·p − g ＝ W ⇒ p ＝ W ÷ (n − 1/SEG_DEN)。
-- 例：寬 153、10 格 ⇒ 153 ÷ 9.875 ＝ 15.49、格距 1.94、一格 13.56。寬不到 0 或格數不到 1 ⇒ nil（不分格）
function Shapes.SegPitch(w, n)
    w, n = tonumber(w) or 0, math.floor(tonumber(n) or 0)
    if w <= 0 or n < 1 then return nil end
    return w / (n - 1 / Shapes.SEG_DEN)
end

-- 粗外框（outline，版面單位）換算後的粗細；沒設或 ≤ 0 ＝ 0（照舊）
function Shapes.OutlineOf(edb)
    local o = type(edb) == "table" and tonumber(edb.outline) or 0
    if not o or o <= 0 then return 0 end
    return ns.P.Scale(o)
end

-- 條的 backdrop 1px 邊要不要藏（內容不內縮）：有遮罩的形狀，或開了粗外框（改畫襯底）
function Shapes.OwnsBorder(edb)
    return type(edb) == "table" and (Shapes.IsShaped(edb.shape) or (tonumber(edb.outline) or 0) > 0)
end

-- 硬陰影的偏移（換算後）
function Shapes.ShadowOffset(edb)
    local d = type(edb) == "table" and tonumber(edb.shadowOffset) or nil
    return ns.P.Scale(d or Shapes.HARD_OFFSET)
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
-- 端蓋遮罩（＋分格的 REPEAT 遮罩）
--
-- art：呼叫端存的狀態表（建一次就留著，放在我們自己的框上）：
--   art.pairs[host] = { 左, 右 }   host 上建的那一組遮罩（分格只用第一張，第二張藏著）
--   art.on[tex]     = 那一組        貼圖現在掛著哪一組（拿掉時要用同一組）
--   art.cnt[tex]    = 1｜2          掛了幾張（分格 1、端蓋 2；形狀換了張數不同就重掛）
--   art.shape／art.flip／art.anchor／art.h／art.pitch   上一次套的（Extend 照這個補掛）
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

local function PlaceCap(m, anchor, left, cw, file)
    m:SetTexture(file, WRAP, WRAP)
    m:SetTexCoord(0, 1, 0, 1)          -- 一律不翻（見 CAP_FILE 上面的說明）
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

-- 分格：一張 REPEAT 遮罩貼元件左緣、寬 ＝ 節距（矩形外照樣重複 ⇒ 每個節距右端挖掉同一截）
local function PlaceSeg(m, anchor, pitch)
    m:SetTexture(Shapes.SEG_FILE, "REPEAT", WRAP)
    m:SetTexCoord(0, 1, 0, 1)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
    m:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
    m:SetWidth(pitch)
    m:Show()
end

local function Detach(art, tex)
    local p = art.on and art.on[tex]
    if not p then return end
    if tex.RemoveMaskTexture then
        pcall(tex.RemoveMaskTexture, tex, p[1])
        if (art.cnt and art.cnt[tex] or 2) >= 2 then pcall(tex.RemoveMaskTexture, tex, p[2]) end
    end
    art.on[tex] = nil
    if art.cnt then art.cnt[tex] = nil end
end

-- 一張貼圖掛上它所在框的那一組（已經掛著就不動）。placed[host]＝這一輪擺過位置了
local function Attach(art, tex, placed)
    if not (tex and tex.AddMaskTexture and tex.GetParent) then return end
    local host = tex:GetParent()
    local p = host and Pair(art, host)
    if not p then return end
    local seg = art.shape == "segments"
    if not placed[host] then
        if seg then
            PlaceSeg(p[1], art.anchor, art.pitch)
            p[2]:Hide()
        else
            local cw = Shapes.CapWidth(art.shape, art.h)
            local files = Shapes.CAP_FILE[art.shape][art.flip]
            PlaceCap(p[1], art.anchor, true, cw, files[1])
            PlaceCap(p[2], art.anchor, false, cw, files[2])
        end
        placed[host] = true
    end
    art.cnt = art.cnt or {}
    local need = seg and 1 or 2
    if art.on[tex] ~= p or art.cnt[tex] ~= need then
        Detach(art, tex)
        tex:AddMaskTexture(p[1])
        if need == 2 then tex:AddMaskTexture(p[2]) end
        art.on[tex] = p
        art.cnt[tex] = need
    end
    return true
end

-- anchor：形狀的矩形（元件框，或襯底那張貼圖自己）；h：它的高（版面單位，跟 anchor 實際的高一致）
-- targets：要掛的貼圖。w、n：分格才用——anchor 的寬（版面單位、已換算）與格數（見 SegPitch）。
-- 回傳形狀有沒有生效
function Shapes.Mask(art, anchor, shape, flip, targets, h, w, n)
    art.on = art.on or {}
    shape = Shapes.Normalize(shape)
    local pitch = shape == "segments" and Shapes.SegPitch(w, n) or nil
    if shape == "rect" or not anchor or (shape == "segments" and not pitch) then
        for tex in pairs(art.on) do Detach(art, tex) end
        for _, p in pairs(art.pairs or {}) do p[1]:Hide(); p[2]:Hide() end
        art.shape, art.anchor = nil, nil
        return false
    end
    art.shape, art.flip, art.anchor, art.h = shape, flip and true or false, anchor, tonumber(h) or 0
    art.pitch = pitch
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
-- 襯底（形狀的邊框）、柔和陰影、硬陰影
--
-- host 上建：襯底一張（BACKGROUND −7）＋它自己的一組端蓋、陰影三張（BACKGROUND −8）、
--   硬陰影一張（BACKGROUND −8，第一次用到才建）＋它自己的一組遮罩。
-- 同一個 art 換過 host（條的層級改了，見 Shapes.UnderFrame）：舊 host 上那一份藏起來、留著（貼圖刪不掉）。
-- o = {
--   region  元件矩形（錨點）
--   w, h    元件寬高（版面單位、已 Scale）
--   shape   "rect"｜"slant"｜"pill"｜"segments"（襯底只認端蓋形狀，其餘畫矩形；柔和陰影任何形狀都行）
--   flip    斜切鏡像
--   t       襯底每邊外擴多少（0／nil ＝ 不畫襯底）。t > 0 時矩形也畫（粗外框）
--   color   { r, g, b, a } 襯底色（＝邊框色）
--   shadow  true ＝ 畫柔和陰影
--   hard    true ＝ 畫硬陰影；offset ＝ 往右下偏多少（已 Scale）；n ＝ 分格的格數（沒有襯底的分格條照分格切影子）
-- }
------------------------------------------------------------
local function BackOf(art, host)
    art.backs = art.backs or {}
    local b = art.backs[host]
    if not b then
        b = { mask = {}, hardMask = {} }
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
    if b.hard then
        b.hard:Hide()
        Shapes.Mask(b.hardMask, nil, "rect")
    end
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
    -- 襯底與硬陰影只認端蓋形狀；分格與矩形畫矩形
    local capShape = Shapes.IsCapped(shape) and shape or "rect"
    local t = tonumber(o.t) or 0
    if t < 0 then t = 0 end
    local h = tonumber(o.h) or 0
    -- 斜切的斜邊：四邊都外擴 t 的話，斜邊的垂直粗細只剩 t(1 − K)/√(1 ＋ K²) ≈ 0.6t（比上下邊細）。
    -- 襯底左右改外擴 ex，斜邊到條斜邊的水平距離 ＝ ex − K·t，垂直距離 ＝ (ex − K·t)/√(1 ＋ K²) ＝ t
    --   ⇒ ex ＝ t(√(1 ＋ K²) ＋ K) ≈ 1.42t（膠囊與矩形照舊四邊 t）
    local ex = t
    if capShape == "slant" then
        local K = Shapes.SLANT_K
        ex = t * (math.sqrt(1 + K * K) + K)
    end
    -- 襯底：端蓋形狀的 1px 邊（1a），或粗外框（t 由呼叫端給，矩形也畫）。t ＝ 0 不畫
    if t > 0 then
        local u = b.under
        local c = o.color or {}
        u:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
        u:ClearAllPoints()
        u:SetPoint("TOPLEFT", region, "TOPLEFT", -ex, t)
        u:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", ex, -t)
        -- 端蓋寬照襯底自己的高算（＝ 元件高 ＋ 2t）；矩形 ⇒ Mask 把遮罩拿掉
        Shapes.Mask(b.mask, u, capShape, o.flip, { u }, h + 2 * t)
        u:Show()
    else
        b.under:Hide()
        Shapes.Mask(b.mask, nil, "rect")
    end
    -- 硬陰影：襯底的外輪廓（沒有襯底就是元件本身）整塊往右下偏 d，黑色不透明，墊在襯底底下（−8）
    if o.hard then
        if not b.hard then
            b.hard = Media.NoSnap(host:CreateTexture(nil, "BACKGROUND", nil, -8))
            b.hard:SetTexture(WHITE)
        end
        local hd = b.hard
        local d = tonumber(o.offset) or 0
        hd:ClearAllPoints()
        hd:SetPoint("TOPLEFT", region, "TOPLEFT", -ex + d, t - d)
        hd:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", ex + d, -t - d)
        hd:SetVertexColor(0, 0, 0, 1)
        if shape == "segments" and t <= 0 then
            -- 沒有襯底的分格條：影子也是一格一格的（同一個節距，從影子自己的左緣起算 ⇒ 剛好是每一格往右下偏 d）
            Shapes.Mask(b.hardMask, hd, "segments", nil, { hd }, h, tonumber(o.w) or 0, o.n)
        else
            Shapes.Mask(b.hardMask, hd, capShape, o.flip, { hd }, h + 2 * t)
        end
        hd:Show()
    elseif b.hard then
        b.hard:Hide()
        Shapes.Mask(b.hardMask, nil, "rect")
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
-- edb     條的設定（shape／shapeFlip／segments／shadow／shadowOffset／outline／border／borderColor／level／bgLevel）
-- targets 條矩形裡畫的每一張貼圖
-- bgHost  底色所在的框。條最底下那層已經是 0、沒有更低的層可以放襯底時，改畫在這個框上
--         （同一個框靠 BACKGROUND sublevel 墊在底色下面）；nil ＝ 沒得退，照樣自己建子框（同層，前後不保證）
-- 回傳形狀有沒有生效（呼叫端在 Build 開頭就要知道，用 Shapes.IsShaped／OwnsBorder 判斷；這裡的回傳給 debug 用）
------------------------------------------------------------
function Shapes.ApplyBar(f, edb, targets, bgHost)
    local art = f.shapeArt
    if not art then
        art = {}
        f.shapeArt = art
    end
    local shape = Shapes.Normalize(edb.shape)
    local h = ns.P.Scale(edb.h or 10)
    local w = ns.P.Scale(edb.w or 10)
    local shaped = Shapes.Mask(art, f, shape, edb.shapeFlip, targets, h, w, edb.segments)
    if not shaped then shape = "rect" end
    -- 邊框：粗外框（outline > 0）照它的粗細畫襯底，矩形也畫（Elements/Health.lua／Power.lua 那邊藏掉 backdrop 的邊）；
    -- 沒有粗外框時，只有端蓋形狀把 1px 邊改畫成襯底（粗細照全域邊框粗細，border ＝ false 或粗細 0 ＝ 不畫）。
    -- 分格不畫（格距要透出底下的面板），矩形照舊是 backdrop 的 1px 邊
    local t = Shapes.OutlineOf(edb)
    if t <= 0 and Shapes.IsCapped(shape) and edb.border ~= false then t = Media.BorderInset() end
    local soft, hard = edb.shadow == "soft", edb.shadow == "hard"
    if t <= 0 and not soft and not hard then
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
        region = f, w = w, h = h, shape = shape, flip = edb.shapeFlip,
        t = t, color = edb.borderColor or (g and g.borderColor), shadow = soft,
        hard = hard, offset = Shapes.ShadowOffset(edb), n = edb.segments,
    })
    return shaped
end

------------------------------------------------------------
-- 像素框（像素樣式的面板 frame.panelStyle "pixel"、頭像外框 ring "pixel"）
--
-- 全部用純色貼圖拼、不用遮罩。外輪廓 ＝ anchor 的矩形每邊外擴 out；p ＝ 缺角與斜面的粗細（版面單位、已換算）。
-- 下面座標相對外輪廓（W × H，x 往右、y 往下）：
--   黑框：四條 p 粗的邊，各自讓開兩端的 p ⇒ 四個角缺一格 p × p（同兩個矩形 (p,0)–(W−p,H)、(0,p)–(W,H−p) 疊出的外形）
--     上 (p,0)–(W−p,p)、下 (p,H−p)–(W−p,H)、左 (0,p)–(p,H−p)、右 (W−p,p)–(W,H−p)
--     ⚠ 只畫一圈、不鋪滿：疊兩個滿版黑矩形的話，內填半透明時中間會透出黑色（面板的 panelAlpha 調低就變黑板），
--       頭像外框的內填是透明的、更不能鋪
--   內填：(p,p)–(W−p,H−p)，fill 給才畫（顏色＋alpha）
--   斜面（內填的四邊各一條 p 粗）：上 (p,p)–(W−p,2p)、左 (p,2p)–(2p,H−2p) 白 0.27；
--     下 (p,H−2p)–(W−p,H−p)、右 (W−2p,2p)–(W−p,H−2p) 黑 0.35。左右兩條讓開上下兩條（角落不重疊、不會疊成兩倍深）
-- 圖層：內填 BACKGROUND、斜面 BORDER 0、黑框 BORDER 1（都在 host 自己的層級；頭像外框要壓在模型上 ⇒ host 是頭像＋1 的子框）
--
-- art：呼叫端存的狀態表（art.tex 九張貼圖；建在第一次的 host 上，換 host 就整份重建、舊的藏起來）
-- o = { p, out, fill = { r, g, b, a }｜nil }
------------------------------------------------------------
local PIXEL_PIECES = 9

function Shapes.HidePixelFrame(art)
    for _, t in ipairs(art and art.tex or {}) do t:Hide() end
end

function Shapes.PixelFrame(art, host, anchor, o)
    if not (art and host and anchor and o) then return end
    if art.host ~= host then
        Shapes.HidePixelFrame(art)
        art.tex, art.host = {}, host
        for i = 1, PIXEL_PIECES do
            local layer, sub = "BORDER", (i <= 4) and 1 or 0
            if i == 5 then layer, sub = "BACKGROUND", 0 end
            local tx = Media.NoSnap(host:CreateTexture(nil, layer, nil, sub))
            tx:SetTexture(WHITE)
            art.tex[i] = tx
        end
    end
    local p = tonumber(o.p) or 0
    local d = tonumber(o.out) or 0
    if p <= 0 then
        Shapes.HidePixelFrame(art)
        return
    end
    local T = art.tex
    -- 外輪廓相對 anchor：左上 (−d, d)、右下 (d, −d)（SetPoint 的 y 往上為正）
    local function H(tx, top, l, r, y, hh)     -- 橫條：top ＝ 貼上緣（否則貼下緣），l／r ＝ 左右各讓多少，y ＝ 離那一緣多遠
        tx:ClearAllPoints()
        if top then
            tx:SetPoint("TOPLEFT", anchor, "TOPLEFT", -d + l, d - y)
            tx:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", d - r, d - y)
        else
            tx:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -d + l, -d + y)
            tx:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", d - r, -d + y)
        end
        tx:SetHeight(hh)
    end
    local function V(tx, left, x, t, b, ww)    -- 直條：left ＝ 貼左緣（否則右緣），x ＝ 離那一緣多遠，t／b ＝ 上下各讓多少
        tx:ClearAllPoints()
        if left then
            tx:SetPoint("TOPLEFT", anchor, "TOPLEFT", -d + x, d - t)
            tx:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -d + x, -d + b)
        else
            tx:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", d - x, d - t)
            tx:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", d - x, -d + b)
        end
        tx:SetWidth(ww)
    end
    -- 黑框四條
    H(T[1], true,  p, p, 0, p)
    H(T[2], false, p, p, 0, p)
    V(T[3], true,  0, p, p, p)
    V(T[4], false, 0, p, p, p)
    for i = 1, 4 do T[i]:SetVertexColor(0, 0, 0, 1); T[i]:Show() end
    -- 內填
    local fill = o.fill
    if type(fill) == "table" then
        T[5]:ClearAllPoints()
        T[5]:SetPoint("TOPLEFT", anchor, "TOPLEFT", -d + p, d - p)
        T[5]:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", d - p, -d + p)
        T[5]:SetVertexColor(fill.r or 0, fill.g or 0, fill.b or 0, fill.a or 1)
        T[5]:Show()
    else
        T[5]:Hide()
    end
    -- 斜面：上、下兩條整條，左、右兩條讓開它們
    local L, D = Shapes.PIXEL_LIGHT, Shapes.PIXEL_DARK
    H(T[6], true,  p, p, p, p)
    H(T[7], false, p, p, p, p)
    V(T[8], true,  p, 2 * p, 2 * p, p)
    V(T[9], false, p, 2 * p, 2 * p, p)
    T[6]:SetVertexColor(L.r, L.g, L.b, L.a)
    T[8]:SetVertexColor(L.r, L.g, L.b, L.a)
    T[7]:SetVertexColor(D.r, D.g, D.b, D.a)
    T[9]:SetVertexColor(D.r, D.g, D.b, D.a)
    for i = 6, 9 do T[i]:Show() end
end

------------------------------------------------------------
-- 框的裝飾（frame.decor，預設 nil）：樣式畫在框上的幾何小塊（斜切樣式的速度線）
--
-- frame.decor = { { x, y, w, h, shape = "rect"|"slant", flip, tex = "white"|"heart", color = "unit"|"accent"|{r,g,b,a}, level = n }, … }
--   tex（預設 "white"）："heart" ＝ shape-heart.png（像素愛心的白色剪影，連四周一格透明邊是 9 × 8 格 ⇒ 矩形照 9:8 給），一樣靠 color 上色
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
                tex:SetAllPoints(f)
                pc = { frame = f, tex = tex, art = {} }
                pool[n] = pc
            end
            local f, tex = pc.frame, pc.tex
            -- 池化的貼圖可能上一次是別款：每次重設檔案
            tex:SetTexture(d.tex == "heart" and Shapes.HEART_FILE or WHITE)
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
