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
-- 2（霓虹、紋章）加的：
--   單位色登記（Shapes.RegisterUnitTint）：任何一組貼圖都可以登記「跟著血條填充色」，血條上色那一處（TintUnitDecor）一次刷全部。
--     decor 的 "unit"、霓虹面板的外框與光暈、outlineColor "unit" 的襯底、緞帶底板都走這套。
--   燕尾（shape "fork"）：端蓋形狀，端蓋寬 ＝ FORK_K × 高，從端點往內切一個 V 字缺口（緞帶底板）。
--   整張遮罩（shape "shield"）：一張圖 SetAllPoints 拉到元件矩形（盾形頭像；比例由樣式固定，不會被任意拉長）。
--   霓虹面板（Shapes.NeonPanel，frame.panelStyle "neon"）：兩個角切角的深色內填＋掃描線＋單位色外框＋框外光暈。
--   框的裝飾多一種 tex "diamond"（菱形）。
--
-- 3（朱印、水彩）加的：
--   毛筆（shape "brush"，條用）：整張遮罩 Media.CRAFT_BRUSH（ink-stroke.png 衍生的一筆，左端圓頭起筆、右端飛白收尾），
--     **分鏡像**：WHOLE_FILE 改成 [形狀][鏡像]，從右往左填的條用預先翻好的那張（Shapes.BarFlip；盾形左右對稱，兩邊同一張）。
--     毛筆不補 1px 襯底（Shapes.AutoBacking）：筆畫的邊就是邊，外面再描一圈 1px 會很怪。
--   印章頭像框的重疊量 SEAL_OVERLAP（Elements/Portrait.lua 的 ring "seal"）。
--
-- 4（鬥陣特攻）加的：
--   斜格（shape "pips"，條用）：整張遮罩，圖裡畫好 10 格「/」平行四邊形＋兩端斜切（shape-pips-<寬高比>.png）。
--     圖是拉到條的矩形的 ⇒ 條的寬高比要跟圖一樣斜率才是 K：預先產一組寬高比（Shapes.PIPS），照條的 w ÷ h 挑最接近的
--     （Shapes.PipsFile）。所以**每個可能收到 pips 的 Shapes.Mask 呼叫都要給 w**（換算後）。
--     不用 REPEAT 分格＋兩端端蓋：那要一張貼圖掛三張遮罩；填充還要再掛一張前緣遮罩（Elements/Health.lua 的 edgeCut）。
--     ⚠ 任何一張貼圖最多掛兩張遮罩（實機驗過的上限）：斜格一張 ＋ 前緣一張 ＝ 2。
--     格數固定 10（不看 segments）、一律「/」（不看鏡像：遮罩轉 180° 不變，左右翻要另一組圖，用不到）。
--     不補 1px 襯底（AutoBacking，同分格：格距要透出底下）；開了粗外框的話外輪廓照「/」平行四邊形畫（見 Backing）。
--   硬陰影的透明度（o.alpha，條與頭像的設定鍵 shadowAlpha；沒設＝1 照舊）。
--   框的裝飾多一種 hairline（1 實體像素高的細線，見 ApplyDecor）。
--   六角頭像（shape "hex"，頭像用）：整張遮罩 shape-hex.png（尖頂、左右兩邊垂直，寬 ＝ 高 × cos30°），同盾形的路線。
--   六角頭像框（頭像的 ring "hex"，Elements/Portrait.lua）：環 portrait-hexring.png ＋ 框外柔光 portrait-hexglow.png，
--     比例常數 HEX_RING／HEX_RING_INNER／HEX_GLOW_PAD 跟產圖腳本綁在一起；尺寸照 Shapes.HexRingSize 算。
--
-- ⚠ 遮罩一律用預先翻好的圖、texcoord (0, 1, 0, 1)：MaskTexture 的 SetTexCoord 翻轉實機無效（.claude/notes/wow-masktexture-texcoord-flip.md）。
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
-- Core/Styles/Shape.lua 的斜切樣式拿它算每一條斜邊的位置
Shapes.SLANT_K = 0.36
-- ⚠ 跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 soft_shadow() 的 PAD 是同一個數：
-- 陰影圖四邊各留 PAD 倍的元件高給模糊（中間 1 ÷ (1 ＋ 2·PAD) 是元件本身）
Shapes.SHADOW_PAD = 0.5
Shapes.SHADOW_DY = -2           -- 陰影整組往下偏（版面單位）
Shapes.SHADOW_ALPHA = 0.5
Shapes.STRIPE_W = 4             -- 斜切文字底板的強調色斜條寬（版面單位，水平量）

-- 端蓋貼圖：[形狀][鏡像] = { 左端, 右端 }，每個方向各一張**預先翻好**的圖，遮罩的 texcoord 一律 (0, 1, 0, 1)。
-- ⚠ 不要用 SetTexCoord 去翻遮罩：2026-12-01 實機，翻過座標的端蓋（右端、鏡像）全部沒切到；
--   換成預先翻好的圖、座標不翻之後兩端都正常（一張貼圖掛兩張遮罩沒問題）。
--   圖由 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 flipped_variants() 產生（燕尾、切角、盾形、菱形是 batch2()）。
local function capFiles(l, r) return { MEDIA_PATH .. l .. ".png", MEDIA_PATH .. r .. ".png" } end
Shapes.CAP_FILE = {
    slant = { [false] = capFiles("shape-slant-end", "shape-slant-end-r"),        -- 「/」
              [true]  = capFiles("shape-slant-end-ml", "shape-slant-end-mr") },  -- 「\」
    pill  = { [false] = capFiles("shape-pill-end", "shape-pill-end-r"),
              [true]  = capFiles("shape-pill-end", "shape-pill-end-r") },        -- 膠囊左右對稱，鏡像一樣
    -- 燕尾（緞帶底板）：左端從端點往內切 V 字缺口（缺口頂點在端蓋內側邊的中點），右端是它的左右翻；左右對稱，鏡像一樣
    fork  = { [false] = capFiles("shape-fork-end", "shape-fork-end-r"),
              [true]  = capFiles("shape-fork-end", "shape-fork-end-r") },
}
-- ⚠ 燕尾端蓋寬 ÷ 高：跟 shapes.py 的 batch2() 綁在一起（圖 52 × 128，照「端蓋寬 ＝ 高 × 0.4」畫：缺口頂點在 x ＝ 52、
--   上下兩個尖在 x ＝ 0）。V 字斜邊的斜率（水平量 ÷ 垂直量）＝ 端蓋寬 ÷ (高 ÷ 2) ＝ 2·FORK_K ＝ 0.8（襯底外擴照它算，見 CapSlope）
Shapes.FORK_K = 0.4
-- 整張遮罩（一張圖 SetAllPoints 拉到元件矩形）：[形狀][鏡像] ＝ 檔，每個方向各一張**預先翻好**的圖（理由同 CAP_FILE）。
--   盾形頭像：圖 128 × 160（寬高比 0.8），樣式給的頭像矩形照這個比例才不變形；左右對稱，鏡像同一張
--   毛筆條：Media.CRAFT_BRUSH（技能 miliui-uf-craft-textures 產的，256 × 32，拉到條的矩形）；不翻的那張圓頭起筆在左、
--     飛白在右，鏡像那張反過來。用哪張看填充方向、不看頭像側：起筆永遠在填充的起點（Shapes.BarFlip）
local SHIELD_FILE = MEDIA_PATH .. "shape-shield.png"
-- 六角頭像：圖 128 × 148（頂點與左右邊貼圖邊），拉到頭像矩形；樣式給的矩形照 寬 ÷ 高 ＝ cos30° 才不變形。左右對稱，鏡像同一張
local HEX_FILE = MEDIA_PATH .. "shape-hex.png"
Shapes.WHOLE_FILE = {
    shield = { [false] = SHIELD_FILE, [true] = SHIELD_FILE },
    brush  = Media.CRAFT_BRUSH,
    hex    = { [false] = HEX_FILE, [true] = HEX_FILE },
}
-- 六角頭像框（Elements/Portrait.lua 的 ring "hex"）。⚠ 三個比例跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的
-- hex_shapes() 綁同一組數字（改一邊另一邊要跟著改）：
--   HEX_RING        環的垂直粗細 ÷ 外框高（內外六角同心、等比 ⇒ 一圈一樣粗）
--   HEX_RING_INNER  內六角 ÷ 外六角 ＝ 1 − 2 × HEX_RING ÷ cos30° ≈ 0.8383（邊心距 ＝ 高 × cos30° ÷ 2，往內少 HEX_RING × 高）
--   HEX_GLOW_PAD    柔光每邊凸出外框多少 ÷ 外框高（柔光圖的畫布 ＝ 外框每邊加這麼多）
-- HEX_OVERLAP：環的內緣比頭像的六角邊多壓進去多少（版面單位，垂直距離）。拉伸的兩張圖各自取樣，邊剛好疊在一起的話
--   次像素的縫會透出底下（同印章的 SEAL_OVERLAP）⇒ 頭像比環的內六角每邊大 0.5（樣式照這個數給頭像矩形，見 HexRingSize）
Shapes.HEX_C30 = math.cos(math.pi / 6)
Shapes.HEX_RING = 0.07
Shapes.HEX_RING_INNER = 1 - 2 * Shapes.HEX_RING / Shapes.HEX_C30
Shapes.HEX_GLOW_PAD = 0.1
Shapes.HEX_GLOW_ALPHA = 0.55
Shapes.HEX_OVERLAP = 0.5
-- 頭頂凸出的 3D 模型框寬 ÷ 頭像矩形寬（Elements/Portrait.lua，見 Shapes.HexModelBox）：預設值，種族鏡頭表的 width 可以逐種族×體型蓋。
-- 第五版 2026-12-01 是 0.7（原本 1 ＝ 跟頭像一樣寬，實機肩膀塞滿六角、被模型框右緣切出一條直線）；
-- 2026-12-02 使用者在種族鏡頭表試過之後「模型寬度先統一改成 1」：V 形底板、框拆前後（側邊的環在模型前面）做完之後，
-- 模型框的兩條直邊落在環的側邊底下、看不到，窄框反而把頭髮、角切掉
Shapes.HEX_MODEL_W = 1
-- 環的切線（Elements/Portrait.lua）：環圖上面這一段（外六角頂上的「∧」：頂點到兩側的頂角 ＝ 外框高 × 1/4）畫在模型後面，
-- 其餘（兩條垂直邊＋下面的「V」）畫在模型前面
Shapes.HEX_RING_BACK = 0.25
Shapes.HEXRING_FILE = MEDIA_PATH .. "portrait-hexring.png"
Shapes.HEXGLOW_FILE = MEDIA_PATH .. "portrait-hexglow.png"
-- V 形底板（3D 頭頂凸出時蓋在模型前面，藏住模型框長方形的下緣；參考 OwD／Quafe UI 的做法）：跟 portrait-hexring.png 同一張畫布、同樣拉到環的矩形。
-- HEX_PLATE_TOP ＝ V 線中心離外框頂多遠（÷ 外框高），跟 shapes.py 的 hex_plate() 綁在一起。
-- 模型寬 0.7 時模型下緣 ≈ 0.813、整條在 V 線以下；寬 1（2026-12-02 起）下緣 ≈ 0.766，比 V 線中心高 ⇒ 正中間 ±3（大框）露出來的那一小段
-- 由等級牌蓋住（牌頂 ＝ 模型下緣 − 2、牌寬 22，見 Core/Styles/Ow.lua 的 OwHex.Core），兩側照舊在 V 線以下
Shapes.HEXPLATE_FILE = MEDIA_PATH .. "portrait-hexplate.png"
Shapes.HEX_PLATE_TOP = 0.793
-- 印章頭像框（頭像的 ring "seal"，Elements/Portrait.lua）：印章的邊長 ＝ 頭像邊長 ÷ (Media.CRAFT_SEAL.inner ＋ SEAL_OVERLAP)
-- ⇒ 頭像比印章的開口每邊大 SEAL_OVERLAP ÷ 2（以印章邊長計），壓在印泥底下才不露縫：
--   印章開口的四個內角是圓的，方形頭像的角要整個藏進印泥裡。例：頭像 39 ⇒ 印章 39 ÷ (0.7574 ＋ 0.09) ≈ 46，
--   開口 46 × 0.7574 ≈ 34.9，頭像每邊多出 (39 − 34.9) ÷ 2 ≈ 2.1 壓在印泥下
-- ⚠ 跟 inner **一起調**，兩者的和要維持 ≈ 0.848：朱印的版面是「頭像 39、印章 46 貼滿框高」（Core/Styles/Craft.lua 的
--   SealPortrait）。2026-12-01 換了更斑駁、框更粗的印章（inner 0.7982 → 0.7574），框變粗的部分往內吃頭像、
--   不往外長（往外長的話印章凸出框體上下左緣各 1px）；舊圖那時是 0.05。
Shapes.SEAL_OVERLAP = 0.09
Shapes.DIAMOND_FILE = MEDIA_PATH .. "shape-diamond.png"   -- 框的裝飾（frame.decor 的 tex "diamond"）：白色剪影上色
-- 切角遮罩（霓虹面板）：c × c，檔名那個角的三角透明（範圍外 CLAMPTOWHITE 保留）。四個角各一張預翻的圖
Shapes.CHAMFER_FILE = {
    tl = MEDIA_PATH .. "shape-chamfer-tl.png", tr = MEDIA_PATH .. "shape-chamfer-tr.png",
    bl = MEDIA_PATH .. "shape-chamfer-bl.png", br = MEDIA_PATH .. "shape-chamfer-br.png",
}
-- 掃描線平鋪磚：4 × 4，第一列白、其餘透明（REPEAT 平鋪，一個 texel 對一個實體像素 ⇒ 每 4 個實體像素一條 1px 線）
Shapes.SCANLINE_FILE = MEDIA_PATH .. "shape-scanline.png"
Shapes.SCANLINE_TILE = 4
-- 霓虹面板（NeonPanel）：深色內填（alpha 由呼叫端給，面板是 panelAlpha）、掃描線白 0.06、框外光暈寬 4（版面單位）、alpha 0.55
Shapes.NEON_FILL = { r = 0.03, g = 0.04, b = 0.09 }
Shapes.NEON_SCAN_ALPHA = 0.06
Shapes.NEON_GLOW_W = 4
Shapes.NEON_GLOW_ALPHA = 0.55
Shapes.SHADOW_FILE = MEDIA_PATH .. "shape-shadow-soft.png"
-- ⚠ 分格遮罩：跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 segmask(8) 綁在一起（右端 1/SEG_DEN 透明）
Shapes.SEG_FILE = MEDIA_PATH .. "shape-segmask-8.png"
Shapes.SEG_DEN = 8
Shapes.HEART_FILE = MEDIA_PATH .. "shape-heart.png"   -- 框的裝飾（frame.decor 的 tex "heart"）
-- ⚠ 斜格（shape "pips"）遮罩的寬高比清單：跟 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py 的 PIPS_ASPECTS
--   是**同一組數字**（檔名 shape-pips-<寬高比 × 100 四位數>.png），改一邊另一邊要跟著改。5.00 起每次 ×1.1 到 ≥ 14：
--   相鄰兩張差 10% ⇒ 挑最接近的那張，寬高比差 ±5% 以內、斜率誤差 ≤ 0.36 × 0.05 ≈ 0.02（看不出來）。
--   格數固定 PIPS_N（畫在圖裡）
Shapes.PIPS = { 5.00, 5.50, 6.05, 6.66, 7.32, 8.05, 8.86, 9.74, 10.72, 11.79, 12.97, 14.27 }
Shapes.PIPS_N = 10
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
local KNOWN_SHAPE = { slant = true, pill = true, segments = true, fork = true, shield = true, brush = true, pips = true,
                      hex = true }
function Shapes.Normalize(shape)
    if KNOWN_SHAPE[shape] then return shape end
    return "rect"
end

-- 有遮罩的形狀（斜切、膠囊、分格、燕尾、盾形、毛筆、斜格）：條不畫 backdrop 的 1px 邊、內容鋪滿元件矩形（Elements/Health.lua、Power.lua）
function Shapes.IsShaped(shape)
    return KNOWN_SHAPE[shape] == true
end

-- 端蓋形狀（兩端各掛一張端蓋）：斜切、膠囊、燕尾。只有它們的 1px 邊改畫成襯底；分格不畫（格距要透出底下）
function Shapes.IsCapped(shape)
    return shape == "slant" or shape == "pill" or shape == "fork"
end

-- 整張遮罩的形狀（一張圖 SetAllPoints 拉到元件矩形）：盾形、毛筆
function Shapes.IsWhole(shape)
    return Shapes.WHOLE_FILE[shape] ~= nil
end

-- 條（與條的暗色層、吸收盾細條）要用哪個方向的遮罩：
--   毛筆 ⇒ **起筆一律在填充的起點**：從右往左填（fillDirection "rtl"）用鏡像那張，不看 shapeFlip。
--     起筆是濃墨圓頭、收尾是稀疏的飛白；填充從飛白那端長的話，殘血時只剩幾絲毛刷有顏色、幾乎看不見
--     （2026-12-01 驗收出圖：本來照頭像側鏡像，目標框預設又是從左往右填，正好從飛白長起）。
--   其餘 ⇒ shapeFlip（斜切的「\」由樣式照頭像側給）。
-- 填充方向在保留清單裡（玩家自己選的），樣式建表時不知道 ⇒ 只能在畫的時候決定
function Shapes.BarFlip(edb)
    if type(edb) ~= "table" then return false end
    if edb.shape == "brush" then return ns.FillReversed(edb) end
    return edb.shapeFlip and true or false
end

-- 沒有粗外框時，條的 1px 邊要不要改畫成同形狀的襯底：端蓋形狀與整張遮罩要（分格不要：格距要透出底下；
-- 毛筆不要：筆畫的邊就是邊，外面再描一圈 1px 會很怪）。斜格同分格不要（IsWhole 不含它，這裡自然是 false）。
-- 不靠樣式寫 border ＝ false 排除毛筆：border 是設定頁「邊框」那一節玩家自己開關的值，玩家一打開毛筆就長出外框
function Shapes.AutoBacking(shape)
    return (Shapes.IsCapped(shape) or Shapes.IsWhole(shape)) and shape ~= "brush"
end

-- 端蓋斜邊的斜率（水平量 ÷ 垂直量，元件往下量 y、斜邊往內走 k·y）：斜切 K、燕尾的 V 字 2·FORK_K；圓頭與矩形 0。
-- 襯底左右外擴 ex ＝ t(√(1 ＋ k²) ＋ k) 斜邊的垂直粗細才等於 t（推導見 Backing）；k ＝ 0 ⇒ ex ＝ t（照舊）
function Shapes.CapSlope(shape)
    if shape == "slant" then return Shapes.SLANT_K end
    if shape == "fork" then return 2 * Shapes.FORK_K end
    return 0
end

-- 斜格的遮罩檔：照元件的寬高比 w ÷ h 挑 Shapes.PIPS 裡最接近的那張（比 log 差：差 ×1.1 跟差 ÷1.1 一樣遠）。
-- 例：鬥陣特攻大框血條 166.84 × 14 ⇒ 11.92 ⇒ 11.79（差 1.1%）；窄框 111.32 × 11 ⇒ 10.12 ⇒ 9.74（差 3.9%）。
-- w、h 讀不到（沒給、0）⇒ 當 10（中間那一段），照樣有形狀、斜率差一點
function Shapes.PipsFile(w, h)
    w, h = tonumber(w) or 0, tonumber(h) or 0
    local a = (w > 0 and h > 0) and (w / h) or 10
    local best, bd
    for _, x in ipairs(Shapes.PIPS) do
        local d = math.abs(math.log(a / x))
        if not bd or d < bd then best, bd = x, d end
    end
    return MEDIA_PATH .. ("shape-pips-%04d.png"):format(math.floor(best * 100 + 0.5))
end

-- 六角頭像框的尺寸（純函式，版面單位）。w、h ＝ 頭像矩形（內六角每邊再多 HEX_OVERLAP，見上面的常數）：
--   環的外六角 rw ＝ (w − 2·OV) ÷ INNER、rh ＝ (h − 2·OV ÷ cos30°) ÷ INNER（環的內六角 ＝ 頭像的六角每邊往內 OV，中心對齊）
--   柔光 gw ＝ rw ＋ 2·PAD·rh、gh ＝ rh ＋ 2·PAD·rh（外框每邊凸出 PAD × 外框高）
-- 例：鬥陣特攻大框頭像 37.3 × 43.07 ⇒ 環 43.3 × 50、柔光 53.3 × 60（凸出 5）
function Shapes.HexRingSize(w, h)
    w, h = tonumber(w) or 0, tonumber(h) or 0
    local ov, inner = Shapes.HEX_OVERLAP, Shapes.HEX_RING_INNER
    local rw = math.max(0, w - 2 * ov) / inner
    local rh = math.max(0, h - 2 * ov / Shapes.HEX_C30) / inner
    local pad = Shapes.HEX_GLOW_PAD * rh
    return rw, rh, rw + 2 * pad, rh + 2 * pad
end

-- 反過來：環的外六角 Wo × Ho（樣式排版用的那個框）⇒ 頭像矩形 w × h（同心，見 HexRingSize）
function Shapes.HexPortraitSize(Wo, Ho)
    local ov, inner = Shapes.HEX_OVERLAP, Shapes.HEX_RING_INNER
    return (tonumber(Wo) or 0) * inner + 2 * ov, (tonumber(Ho) or 0) * inner + 2 * ov / Shapes.HEX_C30
end

-- 頭頂凸出的 3D 模型框（純函式，版面單位；Elements/Portrait.lua 錨點、Core/Styles/Ow.lua 的等級牌都用它）。w、h ＝ 頭像矩形。
-- ratio ＝ 模型框寬 ÷ 頭像寬（種族鏡頭表的 width，Elements/Portrait.lua 的 ApplyCamera）；沒給 ＝ HEX_MODEL_W（預設 1）。
-- 回傳 a ＝ 模型框半寬（＝ ratio × w ÷ 2，以頭像中心為準左右各 a）、bottom ＝ 模型框下緣離頭像矩形頂多遠（往下為正）。
-- 下緣：模型框的兩個下角要藏在環帶裡（再低，角就露出環外）。V 形底板蓋住 V 線以下到環帶一半、環帶整條在模型前面
--   ⇒ 下角最多放到環帶**外側 1/4**（再往外是抗鋸齒那一圈，會透出模型）：
--   環的外六角 rw × rh（HexRingSize），離外框頂 d（d ≥ 0.75·rh）那一列，下半斜邊的半寬 ＝ 2·rw·(rh − d) ÷ rh；
--   斜邊跟水平夾 30° ⇒ 往內（垂直於邊）s ＝ 同一個 x 往上 s ÷ cos30°；環帶粗（垂直於邊）＝ HEX_RING·rh，外側 1/4 ＝ 往內 HEX_RING·rh ÷ 4
--   a ≤ 2·rw·(rh − d − HEX_RING·rh ÷ (4·cos30°)) ÷ rh ⇒ d ≤ rh·(1 − HEX_RING ÷ (4·cos30°)) − a·rh ÷ (2·rw)
--   換成從頭像矩形頂量：bottom ＝ d −（rh − h）÷ 2（環與頭像同心）
--   比預設寬**窄**的時候下緣照預設寬那一列（等級牌、V 形底板對著它擺）；寬的時候照上式往上收
-- 例（大框頭像 50.37 × 58.16 ⇒ 環 58.89 × 68）：寬 1 ⇒ a ＝ 25.18、d ＝ 68 × 0.9798 − 25.18 × 68 ÷ 117.78 ＝ 52.09（0.766 × 環高）、
--   bottom ＝ 52.09 − 4.92 ＝ 47.17；寬 1.1（種族鏡頭表滑桿的上限）⇒ d ＝ 50.63，還在等級牌頂 50.09 以下
--   （窄框 48 高：寬 1 ⇒ d 36.68、牌頂 34.68；隊伍 42 高：d 32.06、牌頂 30.06）
-- （第五版寬 0.7、下角壓在環帶中線：d ＝ 55.07；2026-12-02 改寬 1，下緣往上 3、等級牌跟著往上 3）
function Shapes.HexModelBox(w, h, ratio)
    w, h = tonumber(w) or 0, tonumber(h) or 0
    local rw, rh = Shapes.HexRingSize(w, h)
    local r = tonumber(ratio)
    if not (r and r > 0) then r = Shapes.HEX_MODEL_W end
    local a = r * w / 2
    if rw <= 0 or rh <= 0 then return a, 0.75 * h end
    local aa = math.max(a, Shapes.HEX_MODEL_W * w / 2)
    local d = rh * (1 - Shapes.HEX_RING / (4 * Shapes.HEX_C30)) - aa * rh / (2 * rw)
    return a, d - (rh - h) / 2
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

-- 端蓋寬（版面單位）：斜切 K·h、膠囊 h ÷ 2、燕尾 FORK_K·h、矩形 0
function Shapes.CapWidth(shape, h)
    h = tonumber(h) or 0
    if shape == "slant" then return Shapes.SLANT_K * h end
    if shape == "pill" then return h / 2 end
    if shape == "fork" then return Shapes.FORK_K * h end
    return 0
end

-- 外框色（outlineColor：條、頭像、文字底板都認）：
--   { r, g, b, a } ⇒ 那個色；"unit" ⇒ 跟著血條填充色（回第二個值 true，呼叫端把襯底登記進單位色，見 RegisterUnitTint）；
--   nil ⇒ fallback（照舊：borderColor → 全域邊框色）
function Shapes.OutlineColor(edb, fallback)
    local c = type(edb) == "table" and edb.outlineColor or nil
    if type(c) == "table" then return c, false end
    if c == "unit" then return fallback, true end
    return fallback, false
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
-- 端蓋遮罩（＋分格的 REPEAT 遮罩、盾形這種整張遮罩）
--
-- art：呼叫端存的狀態表（建一次就留著，放在我們自己的框上）：
--   art.pairs[host] = { 左, 右 }   host 上建的那一組遮罩（分格與整張遮罩只用第一張，第二張藏著）
--   art.on[tex]     = 那一組        貼圖現在掛著哪一組（拿掉時要用同一組）
--   art.cnt[tex]    = 1｜2          掛了幾張（分格／整張 1、端蓋 2；形狀換了張數不同就重掛）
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

-- ext（斜切才給，版面單位）：遮罩上下各多伸出 ext、左右照斜率往外推 K·ext、寬多 2K·ext ⇒ **斜線位置不變**，只是遮罩的上下邊落在元件外面。
--   為什麼：遮罩範圍外是 CLAMPTOWHITE（保留），雙線性取樣在遮罩的上下邊那一列會跟範圍外的「保留」混在一起 ⇒ 被切掉的三角最上面
--   （左端「/」）／最下面（右端）那一列沒切乾淨，留下一條約 1 像素的線。矮的條幾乎看不出來；高的施法條（鬥陣特攻「重疊」，條高 51、
--   底色黑）在兩個切角各露一條（2026-12-01 實機回報）。伸出去之後混色的那一列在元件外面、沒有東西可以遮。
--   推導（y 從元件頂往下量、斜率 K ＝ 每往下 1 往內 K）：左端「/」的斜線 x ＝ K(h − y)，在 y ＝ −ext 是 K(h ＋ ext)、y ＝ h ＋ ext 是 −K·ext
--   ⇒ 遮罩矩形左緣 −K·ext、寬 K(h ＋ 2ext)；右端與鏡像「\」同理，左端一律往左推、右端一律往右推，跟鏡像無關
local function PlaceCap(m, anchor, left, cw, file, ext)
    ext = ext or 0
    local push = Shapes.SLANT_K * ext
    m:SetTexture(file, WRAP, WRAP)
    m:SetTexCoord(0, 1, 0, 1)          -- 一律不翻（見 CAP_FILE 上面的說明）
    m:ClearAllPoints()
    if left then
        m:SetPoint("TOPLEFT", anchor, "TOPLEFT", -push, ext)
        m:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -push, -ext)
    else
        m:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", push, ext)
        m:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", push, -ext)
    end
    m:SetWidth(cw + 2 * push)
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

-- 整張遮罩（盾形、毛筆）：圖拉到元件矩形，範圍外 CLAMPTOBLACKADDITIVE（不留東西；遮罩本來就鋪滿元件，範圍外只在襯底
-- 錨別的矩形時才碰得到，那時候也該切掉）。file 已經照鏡像挑好（WHOLE_FILE[形狀][鏡像]），座標一律不翻
local function PlaceWhole(m, anchor, file)
    m:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetTexCoord(0, 1, 0, 1)
    m:ClearAllPoints()
    m:SetAllPoints(anchor)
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
    -- 斜格也是整張遮罩（一張、拉到元件矩形），只是檔案照元件的寬高比挑（PipsFile），不分鏡像
    local pips = art.shape == "pips"
    local whole = pips or Shapes.IsWhole(art.shape)
    if not placed[host] then
        if seg then
            PlaceSeg(p[1], art.anchor, art.pitch)
            p[2]:Hide()
        elseif whole then
            PlaceWhole(p[1], art.anchor, pips and Shapes.PipsFile(art.w, art.h) or Shapes.WHOLE_FILE[art.shape][art.flip])
            p[2]:Hide()
        else
            local cw = Shapes.CapWidth(art.shape, art.h)
            local files = Shapes.CAP_FILE[art.shape][art.flip]
            -- 斜切的遮罩上下伸出 2 實體像素（理由見 PlaceCap）；膠囊與燕尾不伸（圓頭／V 字會跟著變形）
            local ext = art.shape == "slant" and ns.P.Pixel(2) or 0
            PlaceCap(p[1], art.anchor, true, cw, files[1], ext)
            PlaceCap(p[2], art.anchor, false, cw, files[2], ext)
        end
        placed[host] = true
    end
    art.cnt = art.cnt or {}
    local need = (seg or whole) and 1 or 2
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
-- targets：要掛的貼圖。w：anchor 的寬（版面單位、已換算）——分格算節距、斜格挑遮罩檔（寬高比）要用；n：分格的格數（見 SegPitch）。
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
    art.pitch, art.w = pitch, tonumber(w)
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
--   shape   "rect"｜"slant"｜"pill"｜"fork"｜"shield"｜"segments"（襯底只認端蓋形狀與整張遮罩，其餘畫矩形；柔和陰影任何形狀都行）
--   flip    斜切鏡像
--   t       襯底每邊外擴多少（0／nil ＝ 不畫襯底）。t > 0 時矩形也畫（粗外框）
--   color   { r, g, b, a } 襯底色（＝邊框色）
--   shadow  true ＝ 畫柔和陰影
--   hard    true ＝ 畫硬陰影；offset ＝ 往右下偏多少（已 Scale）；n ＝ 分格的格數（沒有襯底的分格條照分格切影子）；
--           alpha ＝ 硬陰影的不透明度（設定鍵 shadowAlpha，沒設＝1 照舊的不透明黑）
--   （斜格 "pips"：襯底照「/」平行四邊形畫——外框是整條的外輪廓、格距透出外框色，同分格的矩形襯底；
--     沒有襯底時硬陰影照斜格切，每一格自己的影子）
--   uf, tintKey   給了就把襯底登記進 uf 的單位色（unitColor ＝ true 而且有畫襯底）、否則把這個 key 拿掉（Shapes.RegisterUnitTint）
--   unitColor     true ＝ 襯底跟著血條填充色（outlineColor "unit"）；color 只是登記前的底色
-- }
-- 回傳 host 上那一份（b.under ＝ 襯底）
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
    -- 襯底與硬陰影只認端蓋形狀與整張遮罩（盾形：同一張圖拉到外擴後的矩形）；分格與矩形畫矩形；
    -- 斜格的外輪廓是「/」平行四邊形 ⇒ 照斜切畫（斜邊外擴同斜切的 1.42t）
    local capShape = (shape == "pips" and "slant")
        or ((Shapes.IsCapped(shape) or Shapes.IsWhole(shape)) and shape) or "rect"
    local t = tonumber(o.t) or 0
    if t < 0 then t = 0 end
    local h = tonumber(o.h) or 0
    -- 端蓋的斜邊（斜切「/」、燕尾的 V 字）：四邊都外擴 t 的話，斜邊的垂直粗細不到 t（斜切只剩 t(1 − K)/√(1 ＋ K²) ≈ 0.6t，
    -- 燕尾只剩 0.2t/√1.64 ≈ 0.16t）。斜邊 x ＝ k·y（k ＝ Shapes.CapSlope）；襯底左右改外擴 ex、端蓋寬照襯底自己的高算 ⇒
    -- 襯底的斜邊 x ＝ k(y ＋ t) − ex，兩條平行線 x − k·y ＝ 0 與 ＝ k·t − ex 的垂直距離 ＝ (ex − k·t)/√(1 ＋ k²) ＝ t
    --   ⇒ ex ＝ t(√(1 ＋ k²) ＋ k)：斜切 K ＝ 0.36 ⇒ 1.42t、燕尾 k ＝ 0.8 ⇒ 2.08t（膠囊、盾形與矩形 k ＝ 0 ⇒ 照舊四邊 t）
    local k = Shapes.CapSlope(capShape)
    local ex = t * (math.sqrt(1 + k * k) + k)
    -- 襯底：端蓋形狀的 1px 邊（1a），或粗外框（t 由呼叫端給，矩形也畫）。t ＝ 0 不畫
    if t > 0 then
        local u = b.under
        local c = o.color or {}
        u:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
        u:ClearAllPoints()
        u:SetPoint("TOPLEFT", region, "TOPLEFT", -ex, t)
        u:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", ex, -t)
        -- 端蓋寬照襯底自己的高算（＝ 元件高 ＋ 2t）；整張遮罩拉到襯底自己的矩形；矩形 ⇒ Mask 把遮罩拿掉
        Shapes.Mask(b.mask, u, capShape, o.flip, { u }, h + 2 * t)
        u:Show()
    else
        b.under:Hide()
        Shapes.Mask(b.mask, nil, "rect")
    end
    -- 外框色跟著血條（outlineColor "unit"）：登記進單位色（立刻刷成上一次的單位色）；不是就把這個 key 拿掉
    if o.uf and o.tintKey ~= nil then
        Shapes.RegisterUnitTint(o.uf, o.tintKey, (t > 0 and o.unitColor) and { b.under } or nil)
    end
    -- 硬陰影：襯底的外輪廓（沒有襯底就是元件本身）整塊往右下偏 d，黑色（不透明度 o.alpha，沒設＝1），墊在襯底底下（−8）
    if o.hard then
        if not b.hard then
            b.hard = Media.NoSnap(host:CreateTexture(nil, "BACKGROUND", nil, -8))
            b.hard:SetTexture(WHITE)
        end
        local hd = b.hard
        local d = tonumber(o.offset) or 0
        local ha = tonumber(o.alpha) or 1
        if ha < 0 then ha = 0 elseif ha > 1 then ha = 1 end
        hd:ClearAllPoints()
        hd:SetPoint("TOPLEFT", region, "TOPLEFT", -ex + d, t - d)
        hd:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", ex + d, -t - d)
        hd:SetVertexColor(0, 0, 0, ha)
        if (shape == "segments" or shape == "pips") and t <= 0 then
            -- 沒有襯底的分格／斜格條：影子也是一格一格的（分格：同一個節距，從影子自己的左緣起算；斜格：同一張圖拉到
            -- 跟元件一樣大的影子矩形 ⇒ 剛好是每一格往右下偏 d）。t ＝ 0 ⇒ ex ＝ 0、影子跟元件同寬 o.w
            Shapes.Mask(b.hardMask, hd, shape, nil, { hd }, h, tonumber(o.w) or 0, o.n)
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
    return b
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
-- edb     條的設定（shape／shapeFlip／segments／shadow／shadowOffset／shadowAlpha／outline／outlineColor／border／borderColor／level／bgLevel）
-- targets 條矩形裡畫的每一張貼圖
-- bgHost  底色所在的框。條最底下那層已經是 0、沒有更低的層可以放襯底時，改畫在這個框上
--         （同一個框靠 BACKGROUND sublevel 墊在底色下面）；nil ＝ 沒得退，照樣自己建子框（同層，前後不保證）
-- uf      單位框（外框色 outlineColor "unit" 要登記進它的單位色；登記的 key ＝ 元件名 ..「Outline」）
-- baseLevel 給了就用它代替 edb.level 判斷襯底放哪（施法條給 0：它的 edb.level 是覆蓋層的相對值，
--         照它建子框會掉到覆蓋層底下；0 ⇒ 襯底直接畫在 bgHost 上，靠 BACKGROUND sublevel 墊在底色下面）
-- 回傳形狀有沒有生效（呼叫端在 Build 開頭就要知道，用 Shapes.IsShaped／OwnsBorder 判斷；這裡的回傳給 debug 用）
------------------------------------------------------------
function Shapes.ApplyBar(f, edb, targets, bgHost, uf, baseLevel)
    local art = f.shapeArt
    if not art then
        art = {}
        f.shapeArt = art
    end
    local shape = Shapes.Normalize(edb.shape)
    local h = ns.P.Scale(edb.h or 10)
    local w = ns.P.Scale(edb.w or 10)
    local flip = Shapes.BarFlip(edb)
    local shaped = Shapes.Mask(art, f, shape, flip, targets, h, w, edb.segments)
    if not shaped then shape = "rect" end
    local tintKey = (f.ename or "bar") .. "Outline"
    -- 邊框：粗外框（outline > 0）照它的粗細畫襯底，矩形也畫（Elements/Health.lua／Power.lua 那邊藏掉 backdrop 的邊）；
    -- 沒有粗外框時，只有端蓋形狀與整張遮罩把 1px 邊改畫成襯底（粗細照全域邊框粗細，border ＝ false 或粗細 0 ＝ 不畫）。
    -- 分格與毛筆不畫（Shapes.AutoBacking：格距要透出底下的面板；毛筆的邊就是筆畫），矩形照舊是 backdrop 的 1px 邊
    local t = Shapes.OutlineOf(edb)
    if t <= 0 and Shapes.AutoBacking(shape) and edb.border ~= false then t = Media.BorderInset() end
    local soft, hard = edb.shadow == "soft", edb.shadow == "hard"
    if t <= 0 and not soft and not hard then
        Shapes.ClearBacking(art)
        if uf then Shapes.RegisterUnitTint(uf, tintKey, nil) end
        return shaped
    end
    local level = tonumber(baseLevel) or tonumber(edb.level) or 0
    local base = baseLevel and level or math.min(level, tonumber(edb.bgLevel) or level)
    local host
    if base >= 1 or not bgHost then
        host = Shapes.UnderFrame(art, f, base - 1)
    else
        host = bgHost
        if art.underFrame then art.underFrame:Hide() end
    end
    local g = ns.db and ns.db.global
    -- 外框色：outlineColor（表 ＝ 那個色、"unit" ＝ 跟著血條）優先，沒設照舊 borderColor → 全域邊框色
    local color, unitColor = Shapes.OutlineColor(edb, edb.borderColor or (g and g.borderColor))
    Shapes.Backing(art, host, {
        region = f, w = w, h = h, shape = shape, flip = flip,
        t = t, color = color, shadow = soft,
        hard = hard, offset = Shapes.ShadowOffset(edb), n = edb.segments, alpha = edb.shadowAlpha,
        uf = uf, tintKey = tintKey, unitColor = unitColor,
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
-- 單位色登記（「跟著血條目前的填充色」的貼圖）
--
-- uf.unitTint[key] = { list = { 貼圖… }, alpha = a }：同一個 key 再登記一次＝整組換掉（不會重複），給 nil／空表＝拿掉。
-- key 是任何值（字串，或文字框這種一個框一組的直接拿框當 key）。
-- 血條上色那一處（Elements/Health.lua 的 ApplyColors）呼叫 TintUnitDecor，把同一組 r,g,b 一次刷給全部；
-- 那組色存在 uf.decorTint，之後才登記（重建）的貼圖立刻套上一次的色，沒有就先中灰（血條還沒上過色或關著）。
-- ⚠ r,g,b 可能是秘密值（職業色的 C_ClassColor 管道）：只存、只傳給 SetVertexColor，不比較、不算術
--   （要變暗就疊一層半透明黑，例：緞帶底板）。
------------------------------------------------------------
local DECOR_PLACEHOLDER = { r = 0.5, g = 0.5, b = 0.5 }     -- 血條還沒上過色（或關著）時的 unit 色

function Shapes.RegisterUnitTint(uf, key, textures, alpha)
    if not uf or key == nil then return end
    local reg = uf.unitTint
    if type(textures) ~= "table" or #textures == 0 then
        if reg then reg[key] = nil end
        return
    end
    if not reg then
        reg = {}
        uf.unitTint = reg
    end
    local a = tonumber(alpha) or 1
    reg[key] = { list = textures, alpha = a }
    local u = uf.decorTint or DECOR_PLACEHOLDER
    for i = 1, #textures do textures[i]:SetVertexColor(u.r, u.g, u.b, a) end
end

-- 血條上色那一處（Elements/Health.lua 的 ApplyColors）把同一組 r,g,b 傳進來（每次上色都叫：沒有登記也要記下這個色，
-- 之後才建的貼圖要沿用）
function Shapes.TintUnitDecor(uf, r, g, b)
    local t = uf.decorTint
    if not t then
        t = {}
        uf.decorTint = t
    end
    t.r, t.g, t.b = r, g, b
    local reg = uf.unitTint
    if not reg then return end
    for _, grp in pairs(reg) do
        local list, a = grp.list, grp.alpha
        for i = 1, #list do list[i]:SetVertexColor(r, g, b, a) end
    end
end

------------------------------------------------------------
-- 框的裝飾（frame.decor，預設 nil）：樣式畫在框上的幾何小塊（斜切樣式的速度線）
--
-- frame.decor = { { x, y, w, h, shape = "rect"|"slant", flip, tex = "white"|"heart"|"diamond", color = "unit"|"accent"|{r,g,b,a}, level = n }, … }
--   tex（預設 "white"）："heart" ＝ shape-heart.png（像素愛心的白色剪影，連四周一格透明邊是 9 × 8 格 ⇒ 矩形照 9:8 給）、
--     "diamond" ＝ shape-diamond.png（菱形，紋章的金飾），一樣靠 color 上色
--   x／y／w／h 是元件座標（相對框 TOPLEFT、往下為負）；color "unit" ＝ 跟著血條目前的填充色
--   （單位色登記，key "decor"；不另外算顏色）、"accent" ＝ 自己的職業色；表的 a 照用（半透明的底板、細線）。
--   hairline ＝ true（鬥陣特攻底板上緣那條白線）：高度改成 1 實體像素（P.Pixel(1)，照 .claude/notes/wow-1px-border-rules.md），
--     不看 h 的換算、不掛形狀遮罩（當矩形）。
-- 不吃滑鼠、不進視覺框體（Core/UnitFrame.lua 的 BodyBounds 只看條與頭像）。
-- 一塊一個子框（層級各自設）＋一張貼圖，池化：框刪不掉，換樣式只藏不丟（uf.decorPool）。
-- 真實框與預覽孿生都走 ns.BuildElements ⇒ 兩邊都畫。
------------------------------------------------------------
local DECOR_TEX = { heart = Shapes.HEART_FILE, diamond = Shapes.DIAMOND_FILE }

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
        local hair = type(d) == "table" and d.hairline == true
        if type(d) == "table" and (tonumber(d.w) or 0) > 0 and (hair or (tonumber(d.h) or 0) > 0) then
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
            tex:SetTexture(DECOR_TEX[d.tex] or WHITE)
            f:SetFrameLevel(tonumber(d.level) or 2)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", uf, "TOPLEFT", ns.P.Scale(tonumber(d.x) or 0), ns.P.Scale(tonumber(d.y) or 0))
            local w, h = ns.P.Scale(d.w), hair and ns.P.Pixel(1) or ns.P.Scale(d.h)
            f:SetSize(w, h)
            -- w 也給：形狀是斜格時要照寬高比挑遮罩檔（樣式目前沒有斜格的裝飾，給了無妨）
            Shapes.Mask(pc.art, f, not hair and d.shape or "rect", d.flip, { tex }, h, w)
            local c = d.color
            if c == "unit" then
                -- 下面一起登記進單位色（立刻套上一次血條的色，可能是秘密值：只傳不讀；沒有就先中灰）
                unitTex[#unitTex + 1] = tex
            else
                if c == "accent" or type(c) ~= "table" then c = ns.AccentColor() end
                tex:SetVertexColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1)
            end
            f:Show()
        end
    end
    for i = n + 1, #pool do pool[i].frame:Hide() end
    Shapes.RegisterUnitTint(uf, "decor", unitTex)
end

------------------------------------------------------------
-- 霓虹面板（frame.panelStyle "neon"，Core/UnitFrame.lua 的 ns.ApplyPanel 叫）
--
-- 面板矩形 P（＝ 框架矩形）兩個角切成 45°（一般左上＋右下；frame.panelFlip ＝ 頭像在右的框，右上＋左下），切角 c × c。
--   內填：深色 NEON_FILL、alpha ＝ panelAlpha；掃描線：shape-scanline.png REPEAT 平鋪（texcoord 照實體像素算 ⇒ 一個 texel
--     一個實體像素、每 4 列一條），白 NEON_SCAN_ALPHA。兩張都掛面板的切角遮罩（c，錨在 P 的那兩個角）。
--   外框：單位色、外擴 t（＝ Media.BorderInset()）。外輪廓 U ＝ P 每邊外擴 t、切角 c_u ＝ c ＋ (2 − √2)·t：
--     兩條平行斜線 x ＋ y ＝ c（P 的切邊）與 x ＋ y ＝ c_u − 2t（U 的切邊，座標相對 P 的角）的距離
--     ＝ (c − c_u ＋ 2t) ÷ √2 ＝ √2·t ÷ √2 ＝ t ⇒ 45° 斜邊的垂直粗細跟直邊一樣是 t。
--     ⚠ 計畫寫的是「襯底做法」（一整塊外框色墊在面板底下），但內填是半透明的（panelAlpha 0.8、玩家可以調到 0）：
--       墊一整塊會從內填透出 20% 單位色、而且整塊面板變不透明（不透明度滑桿調到 0 會剩一塊單位色）。
--       ⇒ 外框只畫「U 減掉 P」那一圈：四條直邊（各掛 U 的切角遮罩）＋兩個切角上的斜帶。斜帶 ＝ 角上 (c ＋ t) 見方的貼圖，
--       掛 U 的切角遮罩（留 x ＋ y ≥ c_u − 2t）與 P 的「反面」遮罩（對角那張圖錨在 P 的角、c 見方：留 x ＋ y ≤ c），
--       兩張取交集＝兩條斜線之間那一帶。反面遮罩與內填的遮罩是同一條線的兩面（tl 圖與 br 圖互為 180° 翻轉 ⇒ alpha 互補），接縫不露底。
--   光暈：Media.BuildOuterGlow 八張畫在 U 外面一圈寬 NEON_GLOW_W、單位色 alpha NEON_GLOW_ALPHA，不做呼吸（驅散光暈也在框外、
--     會呼吸，靠動畫與顏色分辨）。切角那兩個角掛光暈自己的切角遮罩：c_g ＝ c_u ＋ 2g、錨在光暈外輪廓 G（U 每邊外擴 g）的角，
--     座標換回 P：x ＋ y ≥ c_g − 2t − 2g ＝ c_u − 2t ⇒ 光暈在 U 的切邊延長線上切齊（斜邊本身沒有光暈，直邊的光暈 45° 收尾）。
-- 層級：全部畫在面板框（frame level 0）上 ⇒ 光暈 0 ＜ 驅散光暈 2，誰都可以疊在它前面。
-- 單位色：外框（key "panel"，alpha 1）、光暈（key "panelGlow"，alpha NEON_GLOW_ALPHA）登記進 uf 的單位色。
--
-- art：呼叫端存的狀態表（第一次建在 host 上就留著；host 固定是 uf.panel）
-- o = { c, t, flip, alpha, w, h }（c／t／w／h 版面單位、已換算；w、h ＝ 面板寬高，掃描線的 texcoord 用）
------------------------------------------------------------
local CORNER_POINT = { tl = "TOPLEFT", tr = "TOPRIGHT", bl = "BOTTOMLEFT", br = "BOTTOMRIGHT" }
local CORNER_OPPOSITE = { tl = "br", br = "tl", tr = "bl", bl = "tr" }
-- 那個角往外的方向（SetPoint 的 x 往右、y 往上為正）
local CORNER_OUT = { tl = { -1, 1 }, tr = { 1, 1 }, bl = { -1, -1 }, br = { 1, -1 } }

-- 切角遮罩：file 那張（fileKey 那個角的三角透明）c × c，貼在 anchor 的 corner 角上、再往外推 (dx, dy)
local function PlaceChamfer(m, corner, fileKey, anchor, c, dx, dy)
    m:SetTexture(Shapes.CHAMFER_FILE[fileKey], WRAP, WRAP)
    m:SetTexCoord(0, 1, 0, 1)
    m:ClearAllPoints()
    m:SetPoint(CORNER_POINT[corner], anchor, CORNER_POINT[corner], dx or 0, dy or 0)
    m:SetSize(math.max(c, 0.01), math.max(c, 0.01))      -- 切角 0（玩家自己改設定檔）：遮罩縮成一點 ＝ 不切
    m:Show()
end

function Shapes.HideNeonPanel(art)
    if not (art and art.fill) then return end
    art.fill:Hide()
    art.scan:Hide()
    for i = 1, 4 do art.edges[i]:Hide() end
    for i = 1, 2 do art.bands[i]:Hide() end
    for _, t in ipairs(art.glow) do t:Hide() end
end

local function BuildNeon(art, host)
    local function Tex(layer, sub, file)
        local t = Media.NoSnap(host:CreateTexture(nil, layer, nil, sub))
        t:SetTexture(file or WHITE)
        return t
    end
    local function Masks() return { host:CreateMaskTexture(), host:CreateMaskTexture() } end
    art.mFill, art.mOuter, art.mInv, art.mGlow = Masks(), Masks(), Masks(), Masks()
    -- 看不見的錨點：外輪廓 U（外框的外緣、光暈貼在它外面）
    art.outer = host:CreateTexture(nil, "BACKGROUND", nil, -8)
    art.outer:SetColorTexture(0, 0, 0, 0)
    art.fill = Tex("BACKGROUND", 1)
    art.scan = Media.NoSnap(host:CreateTexture(nil, "BACKGROUND", nil, 2))
    art.scan:SetTexture(Shapes.SCANLINE_FILE, "REPEAT", "REPEAT")
    art.edges, art.bands = {}, {}
    for i = 1, 4 do art.edges[i] = Tex("BACKGROUND", -7) end
    for i = 1, 2 do art.bands[i] = Tex("BACKGROUND", -7) end
    -- 光暈（Media.BuildOuterGlow：八張、BACKGROUND，全部在 U 外面）
    art.glow = Media.BuildOuterGlow(host, Shapes.NEON_GLOW_W, 1, 1, 1, Shapes.NEON_GLOW_ALPHA, art.outer)
    -- 遮罩掛一次就好（換鏡像只是遮罩換圖、換錨點）：內填與掃描線掛 P 的切角；四條直邊掛 U 的切角；
    -- 斜帶 i 掛 U 的第 i 個切角＋P 的第 i 個反面；光暈八張掛光暈的切角
    for _, t in ipairs({ art.fill, art.scan }) do
        t:AddMaskTexture(art.mFill[1]); t:AddMaskTexture(art.mFill[2])
    end
    for i = 1, 4 do
        art.edges[i]:AddMaskTexture(art.mOuter[1]); art.edges[i]:AddMaskTexture(art.mOuter[2])
    end
    for i = 1, 2 do
        art.bands[i]:AddMaskTexture(art.mOuter[i]); art.bands[i]:AddMaskTexture(art.mInv[i])
    end
    for _, t in ipairs(art.glow) do
        t:AddMaskTexture(art.mGlow[1]); t:AddMaskTexture(art.mGlow[2])
    end
    art.host = host
end

function Shapes.NeonPanel(art, host, uf, o)
    if not (art and host and o) then return end
    if not art.fill then BuildNeon(art, host) end
    local c = math.max(0, tonumber(o.c) or 0)
    local t = math.max(0, tonumber(o.t) or 0)
    local g = ns.P.Scale(Shapes.NEON_GLOW_W)
    local cu = c + (2 - math.sqrt(2)) * t                 -- 外輪廓 U 的切角（推導見上面）
    local corners = o.flip and { "tr", "bl" } or { "tl", "br" }
    -- 外輪廓 U：面板每邊外擴 t
    local U = art.outer
    U:ClearAllPoints()
    U:SetPoint("TOPLEFT", host, "TOPLEFT", -t, t)
    U:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", t, -t)
    U:Show()
    for i, k in ipairs(corners) do
        local ox, oy = CORNER_OUT[k][1], CORNER_OUT[k][2]
        PlaceChamfer(art.mFill[i], k, k, host, c)                          -- P 的切角
        PlaceChamfer(art.mOuter[i], k, k, U, cu)                           -- U 的切角
        PlaceChamfer(art.mInv[i], k, CORNER_OPPOSITE[k], host, c)          -- P 的反面：對角的圖貼在 P 的這個角
        PlaceChamfer(art.mGlow[i], k, k, U, cu + 2 * g, ox * g, oy * g)    -- 光暈：貼在 G 的角（U 的角再往外 g）
    end
    -- 內填（深色、panelAlpha）
    local f = Shapes.NEON_FILL
    art.fill:ClearAllPoints()
    art.fill:SetAllPoints(host)
    art.fill:SetVertexColor(f.r, f.g, f.b, tonumber(o.alpha) or 0.8)
    art.fill:Show()
    -- 掃描線：texcoord 的重複次數 ＝ 面板的實體像素數 ÷ 磚的邊長（P.Pixel(1, host) ＝ 一個實體像素是幾個版面單位，照框自己的縮放）
    local px = ns.P.Pixel(1, host)
    local s = art.scan
    s:ClearAllPoints()
    s:SetAllPoints(host)
    if px > 0 then
        local tile = Shapes.SCANLINE_TILE
        s:SetTexCoord(0, (tonumber(o.w) or 0) / px / tile, 0, (tonumber(o.h) or 0) / px / tile)
        s:SetVertexColor(1, 1, 1, Shapes.NEON_SCAN_ALPHA)
        s:Show()
    else
        s:Hide()
    end
    -- 外框：四條直邊（各 t 粗、整條 U 的邊長）＋兩條斜帶（角上 (c ＋ t) 見方）
    local E = art.edges
    if t > 0 then
        E[1]:ClearAllPoints(); E[1]:SetPoint("TOPLEFT", U, "TOPLEFT"); E[1]:SetPoint("TOPRIGHT", U, "TOPRIGHT"); E[1]:SetHeight(t)
        E[2]:ClearAllPoints(); E[2]:SetPoint("BOTTOMLEFT", U, "BOTTOMLEFT"); E[2]:SetPoint("BOTTOMRIGHT", U, "BOTTOMRIGHT"); E[2]:SetHeight(t)
        E[3]:ClearAllPoints(); E[3]:SetPoint("TOPLEFT", U, "TOPLEFT"); E[3]:SetPoint("BOTTOMLEFT", U, "BOTTOMLEFT"); E[3]:SetWidth(t)
        E[4]:ClearAllPoints(); E[4]:SetPoint("TOPRIGHT", U, "TOPRIGHT"); E[4]:SetPoint("BOTTOMRIGHT", U, "BOTTOMRIGHT"); E[4]:SetWidth(t)
        for i = 1, 4 do E[i]:Show() end
        for i, k in ipairs(corners) do
            local b = art.bands[i]
            b:ClearAllPoints()
            b:SetPoint(CORNER_POINT[k], U, CORNER_POINT[k], 0, 0)
            b:SetSize(c + t, c + t)
            b:SetShown(c > 0)
        end
        Shapes.RegisterUnitTint(uf, "panel", { E[1], E[2], E[3], E[4], art.bands[1], art.bands[2] }, 1)
    else
        for i = 1, 4 do E[i]:Hide() end
        for i = 1, 2 do art.bands[i]:Hide() end
        Shapes.RegisterUnitTint(uf, "panel", nil)
    end
    -- 光暈：寬 g、單位色 alpha NEON_GLOW_ALPHA（先照預設色擺好四角的大小，再登記進單位色換成單位色）
    Media.PaintGlow(art.glow, g, 1, 1, 1, Shapes.NEON_GLOW_ALPHA)
    for _, tx in ipairs(art.glow) do tx:Show() end
    Shapes.RegisterUnitTint(uf, "panelGlow", art.glow, Shapes.NEON_GLOW_ALPHA)
end

-- 不是霓虹：全部藏起來、從單位色拿掉
function Shapes.ClearNeonPanel(art, uf)
    Shapes.HideNeonPanel(art)
    if uf then
        Shapes.RegisterUnitTint(uf, "panel", nil)
        Shapes.RegisterUnitTint(uf, "panelGlow", nil)
    end
end
