------------------------------------------------------------
-- 樣式本體（六）：鬥陣特攻兩款（矩形頭像 Ow、六角頭像 OwHex）。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾、Core/Styles/Shape.lua 的 Col；
-- Ow／OwHex 兩張表掛回 Styles.Kit，給 Core/Styles/Assemble.lua 的組裝與小號版用。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local L, TARGET_SIDE, Put, TextDef, GRAY_TEXT, Aura = Kit.L, Kit.TARGET_SIDE, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT, Kit.Aura
local Icon, NARROW, BigTail, PartyTail, StatusText, Col = Kit.Icon, Kit.NARROW, Kit.BigTail, Kit.PartyTail, Kit.StatusText, Kit.Col

------------------------------------------------------------
-- 鬥陣特攻（ow）
--
-- 競技 HUD 的樣子。所有斜邊同一個斜率 K ＝ Shapes.SLANT_K（0.36），一律「/」、**不鏡像**（像斜體字）：
-- 目標側只把頭像搬到右邊，shapeFlip 一律 false。一個樣式兩個變體（套用時彈窗挑，選項在 Styles.OPTIONS.ow；鬥陣特攻 2 共用同一份）：
--   浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板。builder 從第三個參數 choices.variant 拿
-- 長相（兩款共用）：
--   頭像：「/」平行四邊形（shape slant、強制 2D）、白色細描邊（border ＋ outlineColor 白 0.92，粗細 Media.BorderInset）、
--     深藍底、硬陰影往右下 1、alpha 0.45（shadowAlpha）
--   血條：10 格斜格（shape "pips"，Core/Shapes.lua），填充的前緣也切成「/」（edgeCut，Elements/Health.lua），空格 ＝ 底色透出來的
--     暗槽 ＋ 每格上緣 1 實體像素白線 alpha 0.16（pipRim），格子底下硬陰影同頭像；不畫 1px 邊（border ＝ false）
--   能量條：同斜率的細條（shape slant、不分格）、border ＝ false、硬陰影同上
--   文字閱讀順序不鏡像：名字靠左、數字靠右。數字分兩個字串：大號 [perchp] 右對齊、小號「%」固定在最右，基線對齊（Ow.Row）；
--     大框多一條 [curhp] 小灰字（10 號）在能量條那一列的數字那一側（能量條那一端讓出 40）
--   等級白籤（只有大框的目標側：目標、首領）：boxStyle "chip"（Elements/Texts.lua）、深色字、內容 [level]；
--     名字改成 [name][difficulty:classification]（分類照難度色接在名字後面）。窄框（專注）不放籤，名字只放 [name]（放不下）
--   橘色細斜條（frame.decor、shape slant、固定 OW 橘、層級 3）：跟頭像斜邊平行。B 款它就是底板靠頭像那一側的邊
--   B 款底板（frame.decor，**不是** frame.panel ⇒ 不進視覺框體，光暈與滑鼠框只框兩條，同斜切）：深色「/」平行四邊形 alpha 0.72、
--     層級 0；上緣一條 1 實體像素白線 alpha 0.22（decor 的 hairline）、層級 1
-- 座標（y 往下為正寫在註解裡，元件座標是負的）：
--   頭像矩形 (px, py, PW, H)：左斜邊 pl(y) ＝ px ＋ K(py ＋ H − y)、右斜邊 pr(y) ＝ px ＋ PW − K(y − py)
--   內容夾在兩條斜線之間（斜率都是 K）：L(y) 左界、R(y) 右界。條 x ＝ L(條底)、w ＝ R(條頂) − L(條底) ⇒ 兩個斜端剛好貼在線上
--   浮空：頭像側那條 ＝ 頭像斜邊往內 gap；遠端那條：玩家側通過 (W, H − mb)、目標側通過 (0, mb)（mb ＝ 能量條底）
--     ⇒ 兩條關於框中心點對稱，玩家框與目標框的條一樣長
--   底板：框高 ＋ 2v（內容整個往下 v），底板 ＝ 整個框高的「/」平行四邊形：頭像側邊 N(y) ＝ 頭像斜邊往外 acc、
--     遠端邊 P(y) 通過框角（玩家側 (W, 0)、目標側 (0, 框高)）；內容 L／R ＝ 底板兩邊往內（頭像側：橘條 2 ＋ gapB；遠端 far）
-- 算出來的數字（Ow.Lay 照上面的式子算；大框 220 寬，玩家側／目標側）：
--   浮空 220 × 46：L ＝ 60 − Ky／14.76 − Ky、R ＝ 221.8 − Ky／176.56 − Ky；頭像 (0, 0)／(168, 0) 52 × 46
--     橘條 (40.24, −20, 9.56, 21)／(164.8, …)；血條 (47.76, −20, 166.84, 14)／(2.52, …)；能量條 (45.24, −37, 123.24, 4)／(0, …)
--     「%」右緣 ＝ R(基線 15) ＝ 216.4／171.16；等級籤（目標側）(9, −4, 24, 12)；名字 x 54.6／37
--   底板 220 × 52：L ＝ 63.08 − Ky／24.72 − Ky、R ＝ 214 − Ky／175.64 − Ky；頭像往下 3；底板 (37.36, 0, 182.64, 52)／(0, …)
--     橘條 (37.36, 0, 20.72, 52)／(161.92, …)；血條 (49.76, −23, 155.96, 14)／(11.4, …)；能量條 (47.24, −40, 112.36, 4)／(8.88, …)
--   窄框 150 × 32（底板 38）、隊伍 160 × 30（底板 34）同一套式子，參數見 Ow.SPEC
-- 每一塊都在框矩形裡（頭像的細描邊＋影子凸出框右緣 ≈ 2.4，只在頭像右上那個尖角）⇒ 光環列、格距、錨定都不用讓。
-- 層級：底板 0、白線 1 ＜ 驅散光暈 2 ＜ 能量條 3、橘條 3、頭像 3（非方形頭像 Portrait.lua 會墊到細線之上）＜ 血條 4。
-- 計畫沒寫、這裡定的：窄框（寵物）的施法條同大框的算法（名字列頂到能量條底：浮空列 1..31、底板 4..34）；
--   [curhp] 的文字框寬 44、數字框 × 1.4、「%」框 × 2（都靠右對齊，位置不變，只是換字型時不被截成「…」）；等級籤字級 10。
-- 常數與函式全部收進這一張表，不開新的檔案層 local（拆檔前樣式檔貼著 Lua 200 個 local 的上限才這樣收；跨檔也只要傳這一張表）
------------------------------------------------------------
local Ow = {
    ORANGE = { r = 0.976, g = 0.620, b = 0.102, a = 1 },        -- OW 橘（249, 158, 26）：唯一的固定點綴色
    NAVY   = { r = 0.11, g = 0.13, b = 0.20, a = 1 },           -- 頭像底
    EDGE   = { r = 1, g = 1, b = 1, a = 0.92 },                 -- 頭像的白色細描邊
    PANEL  = { r = 0.043, g = 0.051, b = 0.075, a = 0.72 },     -- B 款的深色斜底板
    HAIR   = { r = 1, g = 1, b = 1, a = 0.22 },                 -- B 款底板上緣的白線
    CHIP_INK = { r = 0.09, g = 0.10, b = 0.12, a = 1 },         -- 等級白籤的字
    SHADOW_D = 1, SHADOW_A = 0.45,                              -- 硬陰影往右下 1、alpha 0.45（頭像、兩條）
    RIM = 0.16,                                                 -- 空格上緣白線的 alpha
    -- 字型下降部 ÷ 字級：思源黑體 ascender 1.058／descender 0.262 ⇒ 0.262 ÷ 1.32 ≈ 0.2（行高照 asc ＋ desc 縮放的話）。
    -- ⚠ 未實機：萬一遊戲是照 em 縮放（行高 ＝ 字級），下降部就是 0.262 ⇒ 整組只改這個常數
    DESC = 0.2,
    LINE = 1.35,                                                -- 文字框高 ＝ 字級 × 1.35
    -- 參數（y 往下為正；W／H／PW ＝ 框寬／浮空框高／頭像矩形寬；base ＝ 名字與數字的基線；pt..pb 血條、mt..mb 能量條；
    --   gap ＝ 浮空時頭像斜邊 → 條；acc ＝ 頭像斜邊 → 橘條（寬 2）；v ＝ 底板款內容往下挪；gapB ＝ 橘條 → 條；far ＝ 底板遠端邊 → 條；
    --   num／pct／name ＝ 數字／「%」／名字字級，numW ＝ 數字文字框寬（計畫的 40／30／26 × 1.4，見下）；pctW ＝「%」字寬、
    --   n100 ＝「100」字寬（照 num 字級）；
    --   curhp ＝ 能量條那一端讓給 [curhp] 的寬（只有大框））
    SPEC = {
        big    = { W = 220, H = 46, PW = 52, base = 15, pt = 20, pb = 34, mt = 37, mb = 41, gap = 8, acc = 3,
                   v = 3, gapB = 5, far = 6, num = 21, pct = 11, name = 12.5, numW = 56, pctW = 10.45, n100 = 36.52,
                   curhp = 40 },
        narrow = { W = 150, H = 32, PW = 36, base = 11, pt = 15, pb = 26, mt = 28, mb = 31, gap = 7, acc = 2.5,
                   v = 3, gapB = 4.5, far = 6, num = 15, pct = 9, name = 11, numW = 42, pctW = 8.55, n100 = 26.1 },
        party  = { W = 160, H = 30, PW = 34, base = 10, pt = 14, pb = 24, mt = 26, mb = 29, gap = 7, acc = 2.5,
                   v = 2, gapB = 4.5, far = 6, num = 13, pct = 8, name = 10.5, numW = 36.4, pctW = 7.62, n100 = 22.65 },
    },
}

-- 一行字（justifyV BOTTOM）：基線 base（往下為正的列）、字級 size ⇒ 文字框下緣 ＝ base ＋ DESC × size、框高 ＝ LINE × size。
-- 回傳文字框的頂（往下為正的列）與高。例：大框數字 21 號 ⇒ 下緣 15 ＋ 4.2 ＝ 19.2、高 28.35、頂 −9.15（字框伸出框頂，字形不會）
function Ow.Row(base, size)
    local h = Ow.LINE * size
    return base + Ow.DESC * size - h, h
end

-- 版面的線與列：s ＝ Ow.SPEC 的一份、right ＝ 頭像在右（目標側）、panel ＝ 底板款。回傳 g：
--   W、H（框高，底板款 ＋ 2v）、px／py（頭像矩形左上，py 往下為正）、L／R／A（內容左界、右界、橘條左緣，y 的函式）、
--   P／N（底板的遠端邊與頭像側邊，只有底板款）、pt／pb／mt／mb／base（已經往下挪 v 的列）
function Ow.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    local v = panel and s.v or 0
    local W, H, PW = s.W, s.H, s.PW
    local HB = H + 2 * v
    local px = right and (W - PW) or 0
    local function pl(y) return px + K * (v + H - y) end         -- 頭像左斜邊
    local function pr(y) return px + PW - K * (y - v) end        -- 頭像右斜邊
    local g = { W = W, H = HB, PH = H, PW = PW, px = px, py = v, v = v,
                pt = s.pt + v, pb = s.pb + v, mt = s.mt + v, mb = s.mb + v, base = s.base + v }
    if not panel then
        if right then
            -- 目標側：頭像側 R ＝ pl − gap；遠端 L 通過 (0, mb)；橘條左緣 ＝ pl − acc − 2（橘條右緣離頭像 acc）
            g.R = function(y) return pl(y) - s.gap end
            g.L = function(y) return K * (s.mb - y) end
            g.A = function(y) return pl(y) - s.acc - 2 end
        else
            -- 玩家側：頭像側 L ＝ pr ＋ gap；遠端 R 通過 (W, H − mb)；橘條左緣 ＝ pr ＋ acc
            g.L = function(y) return pr(y) + s.gap end
            g.R = function(y) return W - K * (y - (H - s.mb)) end
            g.A = function(y) return pr(y) + s.acc end
        end
    else
        if right then
            -- 底板頭像側邊 N ＝ pl − acc、遠端邊 P 通過 (0, HB)；橘條 ＝ N 往內 2；內容 R ＝ N − 2 − gapB、L ＝ P ＋ far
            g.N = function(y) return pl(y) - s.acc end
            g.P = function(y) return K * (HB - y) end
            g.A = function(y) return g.N(y) - 2 end
            g.R = function(y) return g.N(y) - 2 - s.gapB end
            g.L = function(y) return g.P(y) + s.far end
        else
            -- 底板頭像側邊 N ＝ pr ＋ acc、遠端邊 P 通過 (W, 0)；橘條就是 N 往內 2；內容 L ＝ N ＋ 2 ＋ gapB、R ＝ P − far
            g.N = function(y) return pr(y) + s.acc end
            g.P = function(y) return W - K * y end
            g.A = g.N
            g.L = function(y) return g.N(y) + 2 + s.gapB end
            g.R = function(y) return g.P(y) - s.far end
        end
    end
    return g
end

-- 底板（B 款）：x ＝ 左邊那條在框底的 x、w ＝ 右邊那條在框頂的 x − x，整個框高；上緣白線 ＝ 底板頂邊（x ＋ K·H 起、寬 w − K·H）。
-- 回傳兩塊 decor（底板 0、白線 1）
function Ow.PanelDecor(x, w, H)
    local K = ns.Shapes.SLANT_K
    return {
        { x = x, y = 0, w = w, h = H, shape = "slant", flip = false, color = Col(Ow.PANEL), level = 0 },
        { x = x + K * H, y = 0, w = w - K * H, h = 1, hairline = true, color = Col(Ow.HAIR), level = 1 },
    }
end

-- 主框是不是底板款：底板的上緣白線（hairline）只有 B 款有（「某某的目標」從主框表判斷，見 MiniFix）
function Ow.IsPanel(u)
    for _, d in ipairs(type(u.frame.decor) == "table" and u.frame.decor or {}) do
        if type(d) == "table" and d.hairline == true then return true end
    end
    return false
end

-- 頭像、裝飾（橘條／底板）、兩條、條上的數字。回傳血條的 x、w（施法條與文字對齊用）
function Ow.Core(u, s, g, panel, right)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    if els.portrait then
        -- 一律 2D（斜切遮罩掛不上 PlayerModel）；外框 ＝ 斜切的襯底（border ＝ true，色照 outlineColor）
        Put(els.portrait, { enabled = true, x = g.px, y = -g.py, w = s.PW, h = s.H, mode = "2d",
                            shape = "slant", shapeFlip = false, ring = "none", border = true, outlineColor = Col(Ow.EDGE),
                            bg = Col(Ow.NAVY), shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A,
                            level = 3 })
    end
    -- 橘條：浮空只畫兩條那一段（列 pt..mb）、底板款整個框高（＝ 底板靠頭像那一側的邊）。矩形 x ＝ 左緣那條在矩形底的 x、
    -- 寬 ＝ 2 ＋ K × 高（例：浮空大框 x ＝ A(41) ＝ 52 − K·41 ＋ 3 ＝ 40.24、寬 2 ＋ K·21 ＝ 9.56）
    local a0, a1 = g.pt, g.mb
    if panel then a0, a1 = 0, g.H end
    local decor = {}
    if panel then
        local left, rightEdge = right and g.P or g.N, right and g.N or g.P
        local x = left(g.H)
        decor = Ow.PanelDecor(x, rightEdge(0) - x, g.H)
    end
    decor[#decor + 1] = { x = g.A(a1), y = -a0, w = 2 + K * (a1 - a0), h = a1 - a0, shape = "slant", flip = false,
                          color = Col(Ow.ORANGE), level = 3 }
    u.frame.decor = decor
    -- 兩條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；能量條那一端讓出 curhp（只有大框）
    local HP, MP = s.pb - s.pt, s.mb - s.mt
    local hx = g.L(g.pb)
    local hw = g.R(g.pt) - hx
    local mx = g.L(g.mb)
    local mw = g.R(g.mt) - (s.curhp or 0) - mx
    -- 數字：「%」右緣 ＝ R(基線)、左緣 ＝ R(基線) − 它的字寬 pctW；數字右緣 ＝「%」左緣 ＋ 0.6（兩個字串之間不留縫）。
    -- 兩條都靠右對齊 ⇒ 文字框寬不影響位置，只要放得下：計畫給的框寬（「%」＝ 字寬、數字 40）剛好等於思源黑體量的字寬，
    -- 換成字比較寬的字型（玩家自己換字型、別的語系的預設字型）單行放不下就被截成「…」⇒ 往左放寬：「%」2 倍、數字 1.4 倍。
    -- 兩條都 justifyV BOTTOM、文字框下緣照各自的字級算（Ow.Row）⇒ 基線對齊。掛在血條的文字上（座標相對血條 TOPLEFT：
    -- x ＝ 框 x − 血條 x、y ＝ 血條頂列 − 文字框頂列，正的＝在條的上方）；MiniBuild 從這裡找主框百分比的字級
    local pctR = g.R(g.base)
    local numR = pctR - s.pctW + 0.6
    local nTop, nH = Ow.Row(g.base, s.num)
    local pTop, pH = Ow.Row(g.base, s.pct)
    local hpTexts = {
        TextDef{ pattern = "[perchp]", x = numR - s.numW - hx, y = g.pt - nTop, w = s.numW, h = nH, size = s.num,
                 justifyH = "RIGHT", justifyV = "BOTTOM" },
        TextDef{ pattern = "%", x = pctR - 2 * s.pctW - hx, y = g.pt - pTop, w = 2 * s.pctW, h = pH, size = s.pct,
                 justifyH = "RIGHT", justifyV = "BOTTOM" },
    }
    if s.curhp then
        -- 目前血量：能量條那一列的數字那一側，右緣 ＝ R(40 ＋ v)、文字框列 34..46（＋ v，中線 40 ≈ 能量條中線 39）。
        -- 框寬 44：能量條讓出 40（「1240萬」10 號約 33）、靠右對齊，往左多放一點免得換字型被截（框蓋到能量條的末端沒關係）
        local cR = g.R(40 + g.v)
        hpTexts[#hpTexts + 1] = TextDef{ pattern = "[curhp]", x = cR - 44 - hx, y = g.pt - (34 + g.v), w = 44, h = 12,
                                         size = 10, justifyH = "RIGHT", justifyV = "MIDDLE", color = Col(GRAY_TEXT) }
    end
    Put(els.hpbar, { x = hx, y = -g.pt, w = hw, h = HP, barAlpha = 1, level = 4, shape = "pips", shapeFlip = false,
                     border = false, edgeCut = true, pipRim = Ow.RIM,
                     shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A, texts = hpTexts })
    -- 空格亮線要底色在 clip 裡 ⇒ 拿掉獨立底色框；寫 false 不寫 nil（理由見 PixelBars：預設 bgLevel 2 會被 MergeDefaults 補回來）
    els.hpbar.bgLevel = false
    Put(els.mpbar, { x = mx, y = -g.mt, w = mw, h = MP, texts = {}, level = 3, shape = "slant", shapeFlip = false,
                     border = false, shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A })
    return hx, hw
end

-- 名字：x 起、寬到「數字的「100」再留 6」之前：寬 ＝ (R(基線) − pctW) − n100 − 6 − x
--   例：浮空大框玩家 (216.4 − 10.45) − 36.52 − 6 − 54.6 ＝ 108.83；目標（籤後面）x 37 ⇒ 81.19
function Ow.Name(s, g, pattern, x)
    local top, h = Ow.Row(g.base, s.name)
    return TextDef{ pattern = pattern, x = x, y = -top, w = (g.R(g.base) - s.pctW) - s.n100 - 6 - x, h = h, size = s.name,
                    justifyH = "LEFT", justifyV = "BOTTOM" }
end

function Ow.Big(u, unitKey, panel)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local s = narrow and Ow.SPEC.narrow or Ow.SPEC.big
    local g = Ow.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    Put(u.frame, { w = g.W, h = g.H })
    local hx, hw = Ow.Core(u, s, g, panel, right)
    local texts = {}
    local nx = g.L(g.base)
    if right and not narrow then
        -- 等級白籤：底 ＝ 基線 ＋ 1、高 12、寬 24，左斜邊貼著 L（底左角 ＝ L(底)）；名字接在籤後面 4
        --   浮空目標 L(16) ＝ 14.76 − K·16 ＝ 9 ⇒ (9, −4)、名字 x 37；底板目標 L(19) ＝ 24.72 − K·19 ＝ 17.88 ⇒ (17.88, −7)、名字 45.88
        local cb = g.base + 1
        local cx = g.L(cb)
        texts[#texts + 1] = TextDef{ pattern = "[level]", x = cx, y = -(cb - 12), w = 24, h = 12, size = 10,
                                     justifyH = "CENTER", justifyV = "MIDDLE", color = Col(Ow.CHIP_INK), flags = "",
                                     box = true, boxStyle = "chip", boxPad = 0 }
        nx = cx + 24 + 4
        texts[#texts + 1] = Ow.Name(s, g, "[name][difficulty:classification]", nx)
    else
        texts[#texts + 1] = Ow.Name(s, g, "[name]", nx)
    end
    texts[#texts + 1] = StatusText(unitKey, hx, -g.pt, hw, s.pb - s.pt, narrow and 10 or 11)
    els.texts = texts
    -- 施法條：BigTail 先照矩形排（x／w 照血條，蓋住名字列到能量條底：浮空列 1..mb、底板往下 v；專注走 FocusCastbar），
    -- 下面再改成斜切（Styles.SlantCastbar）。
    -- 團標跨在頭像可見頂邊（K·H..PW）的正中：(K·46 ＋ 52) ÷ 2 − 10 ＝ 24.28（目標側 168 ＋ 24.28 ＝ 192.28）。
    -- 觀察按鈕（只有目標）放左邊外側（OuterIcons 預設；右上角給團標了，預設關，見 STYLE_FORCE.target）
    BigTail(u, unitKey, g.W, g.H, { cx = hx, cw = hw, cy = -(1 + g.v), ch = s.mb - 1,
                                    rtx = g.px + (K * s.H + s.PW) / 2 - 10 })
    -- 施法條改斜切（2026-12-01 使用者指定，Styles.SlantCastbar）：
    --   大框／寵物：同一塊列（1 ＋ v .. mb），矩形改成內容的「/」平行四邊形：x ＝ L(mb)、w ＝ R(1 ＋ v) − x
    --     ⇒ 兩條斜邊疊在 L／R 上（例：浮空大框玩家 L(41) ＝ 45.24、R(1) ＝ 221.44 ⇒ w 176.2；目標 L(41) ＝ 0、R(1) ＝ 176.2）
    --   專注：照 FocusCastbar 的位置（框上方 2、高 14）改斜切；兩端走斜線格（Styles.LatticeSpan，2026-12-02 照六角那款：
    --     「施法的左右都要切齊」）：原本整個框寬 0..150 ⇒ 浮空 11.88..124.28、底板 20.4..123.36（頭像在框內、不凸出框頂，條在框上方蓋不到）
    if els.castbar then
        if unitKey == "focus" then
            local x1, x2 = Styles.LatticeSpan(els.hpbar, 2, 2 + 14, K)
            Styles.SlantCastbar(els.castbar, x1, 2 + 14, x2 - x1, 14, true)
        else
            local cx = g.L(g.mb)
            Styles.SlantCastbar(els.castbar, cx, -(1 + g.v), g.R(1 + g.v) - cx, s.mb - 1, narrow)
        end
    end
end

function Ow.Party(u, panel)
    local els = u.elements
    local s = Ow.SPEC.party
    local g = Ow.Lay(s, false, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local hx, hw = Ow.Core(u, s, g, panel, false)
    -- 職責 10 見方：左緣 L(基線)、底在基線 ＋ 1（浮空 (37.4, −1)、底板 (39.4, −3)）；名字接在後面 12
    local rx = g.L(g.base)
    Icon(els, "role", rx, -(g.base - 9), 10)
    els.texts = {
        Ow.Name(s, g, "[name]", rx + 12),
        StatusText("party", hx, -g.pt, hw, s.pb - s.pt, 10),
    }
    -- 施法條蓋住名字列＋兩條（x／w 照血條、浮空列 0..29、底板 2..31）
    PartyTail(u, g.H, { cx = hx, cw = hw, cy = -g.v, ch = s.mb })
    -- 施法條改斜切（Styles.SlantCastbar）：同一塊列（v .. mb），x ＝ L(mb)、w ＝ R(v) − x；施法目標在條內（格距小，條上方放不下）
    if els.castbar then
        local cx = g.L(g.mb)
        Styles.SlantCastbar(els.castbar, cx, -g.v, g.R(g.v) - cx, s.mb, true, true)
    end
    -- 隊長與團標收進斜頭像的可見區（浮空；底板款整個往下 v）：左斜邊 x_l(y) ＝ K(30 − y)、右斜邊 x_r(y) ＝ 34 − K·y
    --   隊長 10 見方列 1..11：12 ≥ x_l(1) ＝ 10.44、22 ≤ x_r(11) ＝ 30.04
    --   團標 14 見方列 15..29：7 ≥ x_l(15) ＝ 5.4、21 ≤ x_r(29) ＝ 23.56
    Icon(els, "leader", 12, -(1 + g.v), 10)
    Icon(els, "raidtarget", 7, -(15 + g.v), 14)
end

-- 「某某的目標」（MiniBuild 的最後面叫，只有主框是鬥陣特攻才進來）：MiniBuild 照抄了主框條的 y／h、斜格、硬陰影、
-- 文字那一行的位置；這裡只重算兩條與文字的 x／w，補抄 MiniBuild 沒抄的新鍵，底板款補底板。浮空／底板從主框表 host 判斷
-- （Ow.IsPanel：底板上緣那條白線只有 B 款有）——Styles.Build 傳了 choices 的話，主框就是同一份 choices 建出來的
-- 列（往下為正，從 MiniBuild 的結果讀）：血條 pt..pb、能量條 mt..mb、名字那一行的底 nb；W、H ＝ 這個框的寬高
--   浮空：L(y) ＝ K(mb − y)、R(y) ＝ W − K(y − pt)（兩條斜線通過框的兩個角落：左下 (0, mb)、右上 (W, pt)）
--   底板：底板 decor (0, 0, W, H)「/」＋ 上緣白線；L(y) ＝ K(H − y) ＋ 5、R(y) ＝ W − K·y − 5（底板兩邊往內 5）
--   條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；名字 x ＝ L(nb)；百分比右緣 ＝ 浮空 W − 1、底板 R(nb)；名字寬讓出百分比
--   驗算：目標的目標（120 寬、主框浮空大框）血條 x ＝ K·7 ＝ 2.52、w ＝ 120 − 2.52 ＝ 117.48；能量條 x 0、w ＝ R(37) ＝ 120 − K·17 ＝ 113.88
-- 鬥陣特攻兩款的「某某的目標」放不下百分比時（Ow.MiniFix／OwHex.MiniFix）：留著、預設關。
--   MiniBuild 給的是壓在血條裡的那種（窄框，y ≤ 0）⇒ 寬改成重算過的血條寬、右緣讓開右斜端（條半高那一列的斜邊再留 3）；
--   跟名字同一行的那種 ⇒ 文字框寬不動（靠右對齊），右緣搬到 pctR
function Styles.MiniPctOff(pct, hp, pctR, K)
    pct.enabled = false
    if (pct.y or 0) <= 0 then
        pct.w = hp.w
        pct.x = -(3 + K * (hp.h or 0) / 2)
    else
        pct.x = pctR - (pct.w or 0) - hp.x
    end
end

function Ow.MiniFix(u, host)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local hp, mp = els.hpbar, els.mpbar
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    local W, H = u.frame.w or 120, u.frame.h or 46
    local pt, pb = -(hp.y or 0), -(hp.y or 0) + (hp.h or 0)
    local mt, mb = -(mp.y or 0), -(mp.y or 0) + (mp.h or 0)
    local panel = Ow.IsPanel(host)
    local L, R
    if panel then
        L = function(y) return K * (H - y) + 5 end
        R = function(y) return W - K * y - 5 end
        u.frame.decor = Ow.PanelDecor(0, W, H)
    else
        L = function(y) return K * (mb - y) end
        R = function(y) return W - K * (y - pt) end
    end
    -- MiniBuild 沒抄的鍵：前緣切斜、空格亮線、硬陰影的透明度；不畫 1px 邊（斜切的能量條不然會補 1px 襯底）、底色放回 clip
    Put(hp, { x = L(pb), w = R(pt) - L(pb), edgeCut = hhp.edgeCut, pipRim = hhp.pipRim, shadowAlpha = hhp.shadowAlpha,
              border = false })
    hp.bgLevel = false
    Put(mp, { x = L(mb), w = R(mt) - L(mb), shadowAlpha = hmp.shadowAlpha, border = false })
    -- 文字：名字（框層、沒有底板的那條）與百分比（血條的文字）
    local name, pct
    for _, t in ipairs(els.texts or {}) do
        if not t.box and type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then name = t end
    end
    for _, t in ipairs(hp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then pct = t end
    end
    if not name then return end
    local nb = -(name.y or 0) + (name.h or 0)
    name.x = L(nb)
    local pctR = panel and R(nb) or (W - 1)
    -- 百分比的寬照 MiniBuild 的 pctW（13 號以上 46、其餘 38）
    local pw = pct and ((pct.size or 10) >= 13 and 46 or 38) or 0
    -- 名字讓出百分比之後不到 40 ⇒ 不放百分比、整行給名字（同 MiniBuild「寬度不到 90 只留名字」的道理）。
    -- 例：底板款的隊伍的目標 90 寬，名字只剩 80.3 − 38 − 12.56 ≈ 30（2026-12-01 驗收出圖：名字跟百分比疊在一起）
    -- 2026-12-02：以前是整條拿掉；改成留著、預設關（使用者：打勾就能用），名字照樣拿整行
    local off = false
    if pct and (pct.enabled == false or pctR - pw - name.x < 40) then
        off = true
        Styles.MiniPctOff(pct, hp, pctR, K)
    end
    if pct and not off then
        -- 文字框寬不動（靠右對齊），只把右緣搬到 pctR
        pct.x = pctR - (pct.w or 0) - hp.x
        name.w = pctR - pw - name.x
    else
        -- 寬度不到 90（專注的目標）只有名字：寬到 R(nb) 再留 1
        name.w = R(nb) - 1 - name.x
    end
end

------------------------------------------------------------
-- 鬥陣特攻 2（ow2）
--
-- 第二版（六角頭像）2026-12-01 使用者要「獨立一個樣式」：第一版（上面的 Ow，id ow）原樣留著，這一版是 ow2、表叫 OwHex。
-- 兩款共用同一組變體選項（Styles.OPTIONS.ow2 ＝ ow 那一份）、同一套斜格／楔形前緣（Elements/Health.lua）。
--
-- 競技 HUD 的樣子（2026-12-01 第二版，照使用者給的 OW 參考圖）。所有斜邊同一個斜率 K ＝ Shapes.SLANT_K（0.36），一律「/」、
-- **不鏡像**（像斜體字）：目標側只把頭像搬到右邊，shapeFlip 一律 false。一個樣式兩個變體（套用時彈窗挑，選項在 Styles.OPTIONS.ow；鬥陣特攻 2 共用同一份）：
--   浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板。builder 從第三個參數 choices.variant 拿
-- 長相（兩款共用）：
--   頭像：尖頂六角形（shape "hex"，Elements/Portrait.lua）；第三版起走 3D、頭頂凸出六角頂（mode "3d" ＋ popout，
--     模型框靠錨點切）。第五版：模型框寬 ＝ 頭像寬 × 0.7、置中（2026-12-02 改 × 1），上緣往上 popout、下角藏在環帶裡（Shapes.HexModelBox）；
--     底色 ＝ 單位色 0.25（bgColor "unit"）；鏡頭 zoom 0.9、上下 −0.05＋種族×性別表（raceCam）。外面一圈六角環＋框外柔光（ring "hex"），
--     環與光都是職業色（ringColor "unit" ＝ 跟著血條填充色，單位色登記；秘密色只傳不讀）。
--     環的垂直粗細 ＝ 0.07 × 外框高、柔光每邊凸出 0.1 × 外框高（Core/Shapes.lua 的 HEX_RING／HEX_GLOW_PAD）
--   等級：六角下半的小牌（boxStyle "badge"：深色底、淺色 1px 邊、白字），第五版往上壓住模型框下緣那一刀；名牌裡不放等級
--   名牌：白底「/」斜牌（boxStyle "chip"）、深色字、只放名字（目標側 [name][classification]，不用難度色：白底上看不見）；
--     窄框／隊伍的名牌右端放深色的百分比（大號數字＋小號「%」）；隊伍的職責圖示在名牌最前面
--   數字（只有大框）：大號 [curhp] ＋ 小號「 / [maxhp]」，兩個字串、接縫固定（大字靠右對齊到接縫、小字從接縫往右），基線對齊
--     百分比（2026-12-02）：浮空款在同一行的右端一條 [perchp]%（11 號、右緣 ＝ 內容右界 R(基線) ＋ 2，OwHex.BigPct）；
--     底板款那一行放不下 ⇒ 在名牌右端（同窄框，OwHex.PlatePct）
--   血條：10 格斜格（shape "pips"，Core/Shapes.lua）、斜的前緣（edgeCut，Elements/Health.lua）、空格上緣白線（pipRim）、
--     格子底下硬陰影往右下 1、alpha 0.45；不畫 1px 邊（border ＝ false）
--   能量條：同斜率的細條（shape slant）、前緣一顆發光的亮點（spark，Elements/Power.lua）、硬陰影同上
--   橘色細斜條（frame.decor、shape slant、固定 OW 橘、層級 3）：浮空款在兩條的頭像側、跟條平行；底板款就是底板靠頭像那一側的邊
--   B 款底板（frame.decor，**不是** frame.panel ⇒ 不進視覺框體，光暈與滑鼠框只框兩條）：深色「/」平行四邊形 alpha 0.72、
--     層級 0；上緣一條 1 實體像素白線 alpha 0.22（decor 的 hairline）、層級 1
-- 座標（y 往下為正寫在註解裡，元件座標是負的）：
--   六角外框 (hx, hy, Wo, Ho)：Wo ＝ Ho × cos30°；頭像矩形 ＝ 外框的內六角（× HEX_RING_INNER）每邊再多 HEX_OVERLAP（Shapes.HexPortraitSize）
--   內容夾在兩條斜線之間（斜率都是 K）：L(y) 左界、R(y) 右界。
--     名牌 x ＝ L(名牌底)、w ＝ R(名牌頂) − x；斜格、能量條同（x ＝ L(條底)、w ＝ R(條頂) − x ⇒ 兩個斜端剛好貼在線上）
--   浮空：頭像側那條通過「六角外框側邊 ± gap、能量條底那一列」；遠端那條：玩家側通過 (W, 1)、目標側通過 (0, 能量條底)
--     玩家側 L(y) ＝ Wo ＋ gap ＋ K(mb − y)、R(y) ＝ W − K(y − 1)；目標側 R(y) ＝ (hx − gap) − K(y − 1)、L(y) ＝ K(mb − y)
--     橘條：兩條那一段（列 ht..mb）、跟條的頭像側斜端隔 accA、寬 2
--   底板：框高 ＋ 2v（內容整個往下 v）。底板頭像側邊 N：玩家側通過 (Wo ＋ 2, 框底)、目標側通過 (hx − 2, 框頂)（六角外框側邊往外 2）；
--     遠端邊 P 通過框角（玩家側 (W, 0)、目標側 (0, 框高)）；內容 L／R ＝ N 往內（2 ＋ inB）、P 往內 far；橘條 ＝ N 往內 2
-- 算出來的數字（OwHex.Lay 照上面的式子算；大框 220 寬，玩家側／目標側）。第四版（2026-12-01）六角外框高 68（＝ 框高），
-- 寬 68 × cos30° ＝ 58.89，內容（名牌頂..能量條底 51 高）垂直置中 ⇒ 整塊往下 dy 6.5；內容離六角照舊 gap 6：
--   浮空 220 × 68：六角外框 (0, 0, 58.89, 68)／(161.11, …)；L ＝ 64.89 ＋ K(59.5 − y)／K(59.5 − y)、R ＝ 220 − K(y − 7.5)／155.11 − K(y − 7.5)
--     頭像 (4.26, −4.92, 50.37, 58.16)／(165.37, …)；3D 模型框（寬 1，2026-12-02）x 29.45 ± 25.18 ＝ 4.27..54.63／165.37..215.73、
--       列 −26.08..52.09（頭像頂 4.92 往上 31、往下 HexModelBox 47.17）
--     名牌 (77.85, −8.5, 141.79, 15)／(12.96, …)；斜格 (66.69, −43.5, 140.35, 11)／(1.8, …)；能量 (64.89, −56.5, 137.47, 3)／(0, …)
--     橘條 (59.89, −43.5, 7.76, 16)／(139.39, …)；等級牌（模型寬 1）(18.44, −50.09, 22, 12)／(179.56, …)；數字接縫 133.37／68.48、基線 41.5
--   底板 220 × 74（六角往下 3）：底板 (60.89, 0, 159.11, 74)／(0, …)；橘條 (60.89, 0, 28.64, 74)／(130.47, …)；
--     名牌 (83.99, −11.5, 125.87, 15)／(23.1, …)；斜格 (72.83, −46.5, 124.43, 11)／(11.94, …)；能量 (71.03, −59.5, 121.55, 3)／(10.14, …)
--   窄框 150 × 48（底板 54）、隊伍 160 × 42（底板 46）同一套式子，參數見 OwHex.SPEC
-- 凸出框外：
--   * 六角的柔光每邊凸出 0.1 × 外框高（大框 6.8、窄框 4.8、隊伍 4.2）；目標側貼在右側的「某某的目標」往外推 8（SHAPE_ANCHOR.ow2）
--   * 頭頂（第三版起）：凸出框頂 prot ＝ popout −（頭像矩形頂離框頂）：第四版浮空大框 26.08、窄框 18.7、隊伍 16.18（底板款再少 v）。
--     讓位：首領的減益列右緣改到六角左邊（BossFix）、專注的施法條只到內容區、寵物與隊伍的減益列往上讓（寵物的目標跟著抬）、
--     玩家的減益列（預設關）往上讓、目標的減益圖示縮到整排不伸到六角上方、團標搬到六角外側的下角、
--     玩家的休息／戰鬥與隊長圖示搬到六角左外側（見 Big）
-- 層級：底板 0、白線 1、柔光 1（頭像的子框，Elements/Portrait.lua）＜ 驅散光暈 2、能量條 2（不重疊：光暈在框體外）＜ 能量條亮點 3、
--   橘條 3 ＜ 血條 4 ＜ 頭像框（非方形頭像墊到細線之上 ≈ 20；單位色底、環頂上的「∧」在它自己的 OVERLAY）＜ 3D 模型框（頭像框的子框、
--   同層，畫在父框的貼圖之上 ⇒ 頭擋在「∧」前面）＜ 環的其餘（兩條側邊＋下面的「V」，頭像 ＋ 1 的子框，壓在模型上）＜
--   文字覆蓋層（等級牌 level 22）、小圖示（團標）。
-- 計畫沒寫、這裡定的：
--   * 頭像矩形比內六角每邊多 HEX_OVERLAP 0.5（環的內緣壓進頭像，不露縫）⇒ 環的外框剛好是上表的六角外框
--   * 頭像不帶硬陰影（六角外面已經有柔光）
--   * 名牌上的百分比：基線 ＝ 名牌底 − (名牌高 − 數字字高) ÷ 2（數字字高 ＝ CAP × 字級）⇒ 數字在名牌裡垂直置中
--   * 數字與「%」、「目前 / 最大」的文字框都往外放寬（靠右／靠左對齊，位置不變，換字型時不被截成「…」）
-- 常數與函式全部收進這一張表，不開新的檔案層 local（拆檔前樣式檔貼著 Lua 200 個 local 的上限才這樣收；跨檔也只要傳這一張表）
------------------------------------------------------------
local OwHex = {
    ORANGE = { r = 0.976, g = 0.620, b = 0.102, a = 1 },        -- OW 橘（249, 158, 26）：唯一的固定點綴色
    NAVY   = { r = 0.11, g = 0.13, b = 0.20, a = 1 },           -- 頭像底（第五版起改單位色，見 BG_ALPHA；bgColor 拿掉時的退路）
    BG_ALPHA = 0.25,                                            -- 頭像底：單位色（跟著血條填充色）、不透明度 0.25
    -- 鏡頭通用值（3D 頭頂凸出）：縮放 0.9、上下 −0.05（模型空間；SetPosition 的 z）；種族×性別差很多 ⇒ 頭像開 raceCam，
    -- 逐種族的值見 Elements/Portrait.lua 的 RACE_CAM（待實機校正，/muf cam）
    ZOOM = 0.9, CAM_Y = -0.05,
    PANEL  = { r = 0.043, g = 0.051, b = 0.075, a = 0.72 },     -- B 款的深色斜底板
    HAIR   = { r = 1, g = 1, b = 1, a = 0.22 },                 -- B 款底板上緣的白線
    INK    = { r = 0.09, g = 0.10, b = 0.12, a = 1 },           -- 白底名牌上的字（名字、百分比）
    WHITE  = { r = 1, g = 1, b = 1, a = 1 },                    -- 等級牌的字
    MAXHP  = { r = 0.84, g = 0.85, b = 0.89, a = 1 },           -- 「 / 最大血量」的小字
    PLATE_ALPHA = 0.94,                                         -- 名牌的白底
    SHADOW_D = 1, SHADOW_A = 0.45,                              -- 硬陰影往右下 1、alpha 0.45（兩條）
    RIM = 0.16,                                                 -- 空格上緣白線的 alpha
    -- 字型下降部 ÷ 字級：思源黑體 ascender 1.058／descender 0.262 ⇒ 0.262 ÷ 1.32 ≈ 0.2（行高照 asc ＋ desc 縮放的話）。
    -- ⚠ 未實機：萬一遊戲是照 em 縮放（行高 ＝ 字級），下降部就是 0.262 ⇒ 整組只改這個常數
    DESC = 0.2,
    LINE = 1.35,                                                -- 文字框高 ＝ 字級 × 1.35
    CAP = 0.73,                                                 -- 阿拉伯數字的字高 ÷ 字級（名牌上的百分比照這個置中）
    -- 大框的「目前 / 最大」：[curhp] 18 號白字、「 / [maxhp]」10 號；接縫 ＝ L(基線) ＋ 62（「1240萬」18 號約 58 寬）
    -- 2026-12-04：「 / [maxhp]」10 ⇒ 9 號、右端的百分比 11 ⇒ 10 號（BIGPCT）。實機（思源黑體）「 / 100萬」10 號 43 寬、「100%」11 號 30.4 寬
    --   ⇒ 62.5 ＋ 43 ＋ 30.4 ＝ 135.9，內容那一行 136.4：兩條剛好相碰（使用者截圖「/ 100萬100%」）。改完 62.5 ＋ 38.7 ＋ 27.6 ＝ 128.8 ⇒ 隔 7.6；
    --   最大血量四位數（「 / 1240萬」9 號 ≈ 43.9）還隔 2.4。離線出圖的字型比較窄，這個碰撞圖上看不到——寬度照實機量的算
    CUR = 18, MAX = 9, JOIN = 62,
    -- 大框數字那一行右端的百分比（2026-12-02 使用者要的，玩家／目標／首領）：[perchp]% 一個字串、11 號白字照預設描邊
    -- 2026-12-04 改 10 號（跟「 / 最大」隔開，算式見上面 MAX）
    -- 同日再往右挪 2（BIGPCT_OUT，使用者指定）：右緣 ＝ R(基線) ＋ 2 ⇒ 平常隔 9.6、最大血量千萬級（四位數＋萬）隔 4.4。
    --   斜線「/」往上是往右走的，字身那幾列的 R 本來就比基線那一列靠右（字中線約 ＋1.6）⇒ 視覺上還貼著斜邊；
    --   目標側右緣 144.87，橘條在基線下面（列 ht 起）、六角 161.11 起，碰不到
    -- 同日定案（使用者看了幾組出圖後選的「18／9／11＋空白縮 3」）：百分比回到 11 號（比 10 號好讀），多佔的 2.7 從
    --   大數字與「 / 最大」之間那塊空白拿：實機那塊約 6.2（大數字墨水右緣在接縫內 2.5 ＋ 0.5 ＋ 開頭空白與字距 3.2），
    --   「 / 最大」的文字框左緣從 J ＋ 0.5 改成 J − 2.5（MAX_IN 3；壓進大數字文字框的那 2.5 是它右邊的留白）⇒ 剩約 3.2。
    --   大數字與接縫不動；間距跟 10 號那版一樣（平常約 10、千萬級仍有小縫）。
    --   試過不採用的：最大血量也回 10 號（千萬級相貼／重疊）、整組左移（千萬級的大數字貼到血條左端）
    BIGPCT = 11, BIGPCT_OUT = 2, MAX_IN = 3,
    -- 窄框／隊伍名牌右端的百分比：[perchp] 11 號＋「%」7.7 號；N100 ＝「100」的字寬 ÷ 字級（1.74）、PCTW ＝「%」÷ 字級（0.95）
    PCT = 11, PCTS = 7.7, N100 = 1.74, PCTW = 0.95,
    -- 參數（y 往下為正；W ＝ 框寬、H ＝ 浮空框高、Ho ＝ 六角外框高（寬 ＝ Ho × cos30°）、hy ＝ 六角外框頂；
    --   gap ＝ 浮空時六角外框側邊 → 條的頭像側斜線（量在能量條底那一列）；accA ＝ 浮空時橘條跟條的縫（橘條寬 2）；
    --   pt、ph ＝ 名牌頂與高；base ＝ 數字基線（只有大框）；ht..hb 斜格、mt..mb 能量條；
    --   v ＝ 底板款內容往下挪；inB ＝ 底板款橘條 → 條；far ＝ 底板遠端邊 → 條；bw × bh ＝ 等級牌；name ＝ 名字字級；lv ＝ 等級字級；
    --   pop ＝ 頭頂凸出量（頭像的 popout：3D 模型框的上緣 ＝ 頭像矩形頂往上 pop，Elements/Portrait.lua））
    -- 第三版（2026-12-01）：六角外框高 ＝ 框高（浮空款 hy 0，撐滿框高；底板款照舊往下 v）、頭像走 3D、頭頂凸出 pop。
    -- 第四版（2026-12-01 使用者看了實機截圖：六角太小、頭被切平）：
    --   六角外框高放大到「名牌＋數字＋血格」那一塊的約 1.3 倍：大框 68、窄框 48、隊伍 42（框高跟著，框寬不變）；
    --   內容那一塊（列 pt..mb，相對位置照舊）在六角旁邊垂直置中（OwHex.Lay 的 dy）；
    --   pop ＝ 0.45 × 外框高取整（大框 30.6 ⇒ 31、窄框 21.6 ⇒ 22、隊伍 18.9 ⇒ 19）：模型框上緣高一點，帽子、角不會被切平；
    --   等級牌跟六角等比例放大（× 68 ÷ 54 ≈ 1.26：18 × 10 ⇒ 22 × 12、字 9 ⇒ 11；窄框 × 1.2：14 × 8 ⇒ 17 × 10、字 7.5 ⇒ 9；
    --     隊伍 × 1.17：16 × 9、字 8.5）
    SPEC = {
        big    = { W = 220, H = 68, Ho = 68, hy = 0, pop = 31, gap = 6, accA = 3, pt = 2, ph = 15, base = 35,
                   ht = 37, hb = 48, mt = 50, mb = 53, v = 3, inB = 4, far = 6, bw = 22, bh = 12, name = 12, lv = 11 },
        narrow = { W = 150, H = 48, Ho = 48, hy = 0, pop = 22, gap = 5, accA = 2.5, pt = 2, ph = 13,
                   ht = 18, hb = 28, mt = 31, mb = 34, v = 3, inB = 3.5, far = 5, bw = 17, bh = 10, name = 10.5, lv = 9 },
        party  = { W = 160, H = 42, Ho = 42, hy = 0, pop = 19, gap = 5, accA = 2.5, pt = 2, ph = 12,
                   ht = 17, hb = 26, mt = 29, mb = 32, v = 2, inB = 3.5, far = 5, bw = 16, bh = 9, name = 10.5, lv = 8.5 },
    },
    ACC_B = 2,          -- 底板款：底板的頭像側邊離六角外框側邊 2（橘條就是那條邊往內 2）
}

-- 一行字（justifyV BOTTOM）：基線 base（往下為正的列）、字級 size ⇒ 文字框下緣 ＝ base ＋ DESC × size、框高 ＝ LINE × size。
-- 回傳文字框的頂（往下為正的列）與高。例：大框目前血量 18 號 ⇒ 下緣 35 ＋ 3.6 ＝ 38.6、高 24.3、頂 14.3
function OwHex.Row(base, size)
    local h = OwHex.LINE * size
    return base + OwHex.DESC * size - h, h
end

-- 版面的線與列：s ＝ OwHex.SPEC 的一份、right ＝ 頭像在右（目標側）、panel ＝ 底板款。回傳 g：
--   W、H（框高，底板款 ＋ 2v）、Wo／Ho、hx／hy（六角外框左上，hy 往下為正）、L／R／A（內容左界、右界、橘條左緣，y 的函式）、
--   P／N（底板的遠端邊與頭像側邊，只有底板款）、pt／pb／ht／hb／mt／mb／base（已經往下挪 dy ＋ v 的列）
-- 第四版：內容那一塊（列 pt..mb）在框裡垂直置中 ⇒ 整塊往下挪 dy ＝ (框高 − (mb − pt)) ÷ 2 − pt
--   （大框 (68 − 51) ÷ 2 − 2 ＝ 6.5、窄框 (48 − 32) ÷ 2 − 2 ＝ 6、隊伍 (42 − 30) ÷ 2 − 2 ＝ 4）；浮空款的兩條斜線跟著往下 dy
function OwHex.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    local v = panel and s.v or 0
    local W = s.W
    local HB = s.H + 2 * v
    local Wo = s.Ho * ns.Shapes.HEX_C30
    local hx = right and (W - Wo) or 0
    local dy = (s.H - (s.mb - s.pt)) / 2 - s.pt
    local o = dy + v
    local g = { W = W, H = HB, v = v, dy = dy, Wo = Wo, Ho = s.Ho, hx = hx, hy = s.hy + v,
                pt = s.pt + o, pb = s.pt + s.ph + o, ht = s.ht + o, hb = s.hb + o, mt = s.mt + o, mb = s.mb + o,
                base = s.base and (s.base + o) or nil }
    if not panel then
        if right then
            -- 目標側：頭像側 R 通過 (hx − gap, 1 ＋ dy)；遠端 L 通過 (0, mb ＋ dy)；橘條在 R 外面 accA
            local near = hx - s.gap
            g.R = function(y) return near - K * (y - 1 - dy) end
            g.L = function(y) return K * (s.mb + dy - y) end
            g.A = function(y) return g.R(y) + s.accA end
        else
            -- 玩家側：頭像側 L 通過 (Wo ＋ gap, mb ＋ dy)；遠端 R 通過 (W, 1 ＋ dy)；橘條在 L 外面 accA（右緣離 L accA、寬 2）
            local near = Wo + s.gap
            g.L = function(y) return near + K * (s.mb + dy - y) end
            g.R = function(y) return W - K * (y - 1 - dy) end
            g.A = function(y) return g.L(y) - s.accA - 2 end
        end
    else
        local acc = OwHex.ACC_B
        if right then
            -- 底板頭像側邊 N 通過 (hx − 2, 0)、遠端邊 P 通過 (0, HB)；橘條 ＝ N 往內 2；內容 R ＝ N − 2 − inB、L ＝ P ＋ far
            g.N = function(y) return hx - acc - K * y end
            g.P = function(y) return K * (HB - y) end
            g.A = function(y) return g.N(y) - 2 end
            g.R = function(y) return g.N(y) - 2 - s.inB end
            g.L = function(y) return g.P(y) + s.far end
        else
            -- 底板頭像側邊 N 通過 (Wo ＋ 2, HB)、遠端邊 P 通過 (W, 0)；橘條就是 N 往內 2；內容 L ＝ N ＋ 2 ＋ inB、R ＝ P − far
            g.N = function(y) return Wo + acc + K * (HB - y) end
            g.P = function(y) return W - K * y end
            g.A = g.N
            g.L = function(y) return g.N(y) + 2 + s.inB end
            g.R = function(y) return g.P(y) - s.far end
        end
    end
    return g
end

-- 底板（B 款）：x ＝ 左邊那條在框底的 x、w ＝ 右邊那條在框頂的 x − x，整個框高；上緣白線 ＝ 底板頂邊（x ＋ K·H 起、寬 w − K·H）。
-- 回傳兩塊 decor（底板 0、白線 1）
function OwHex.PanelDecor(x, w, H)
    local K = ns.Shapes.SLANT_K
    return {
        { x = x, y = 0, w = w, h = H, shape = "slant", flip = false, color = Col(OwHex.PANEL), level = 0 },
        { x = x + K * H, y = 0, w = w - K * H, h = 1, hairline = true, color = Col(OwHex.HAIR), level = 1 },
    }
end

-- 主框是不是底板款：底板的上緣白線（hairline）只有 B 款有（「某某的目標」從主框表判斷，見 MiniFix）
function OwHex.IsPanel(u)
    for _, d in ipairs(type(u.frame.decor) == "table" and u.frame.decor or {}) do
        if type(d) == "table" and d.hairline == true then return true end
    end
    return false
end

-- 白底斜名牌（boxStyle "chip"）：深色字、不描邊、靠左；padL 讓開左斜邊（＋ 職責圖示）、padR 讓開右斜邊（＋ 百分比）
function OwHex.Plate(pattern, p, size, padL, padR)
    return TextDef{ pattern = pattern, x = p.x, y = -p.top, w = p.w, h = p.h, size = size,
                    justifyH = "LEFT", justifyV = "MIDDLE", color = Col(OwHex.INK), flags = "",
                    box = true, boxStyle = "chip", boxAlpha = OwHex.PLATE_ALPHA, boxPad = 0, boxPadL = padL, boxPadR = padR }
end

-- 頭像（六角＋環＋柔光）、等級牌、裝飾（橘條／底板）、兩條。回傳 c：
--   hx／hw 血條、mx 能量條的 x、plate ＝ 名牌矩形 { x, top, w, h }、texts ＝ 框層文字（目前只有等級牌）
function OwHex.Core(u, s, g, panel, right)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    -- 頭像：環的外框 ＝ 六角外框 (hx, hy, Wo, Ho)；頭像矩形 ＝ 內六角每邊多 HEX_OVERLAP（Shapes.HexPortraitSize），中心對齊
    --   例（第四版）：大框 Wo 58.89 × Ho 68 ⇒ 頭像 58.89 × 0.8383 ＋ 1 ＝ 50.37、68 × 0.8383 ＋ 1 ÷ cos30° ＝ 58.16 ⇒ (4.26, −4.92)
    -- 第三版：頭像走 3D、頭頂凸出（popout ＝ pop，Elements/Portrait.lua 用模型框的錨點切）。
    -- 第五版（2026-12-01 實機：模型太大塞滿六角、肩膀蓋掉框、帽子被切平、六角下半一塊黑）：
    --   模型框改窄（頭像寬 × 0.7、置中；2026-12-02 使用者改回 × 1）、下角藏在環帶裡（Shapes.HexModelBox）；環只有頂上的「∧」在模型後面；
    --   底色改單位色 0.25（bgColor "unit"、bgAlpha）；鏡頭 zoom 0.9、上下 −0.05，raceCam 開（種族×性別表，見 Portrait.lua）
    -- 凸出框頂的量 prot ＝ pop −（頭像矩形頂離六角外框頂 (Ho − ph) ÷ 2）− 六角外框頂 hy（模型框上緣沒變，第五版同第四版）：
    --   頭像高 ＝ Ho × 0.8383 ＋ 1 ÷ cos30°（大框 68 ⇒ 58.16、窄框 48 ⇒ 41.39、隊伍 42 ⇒ 36.37）
    --   浮空大框 31 − (68 − 58.16) ÷ 2 − 0 ＝ 26.08、窄框 22 − 3.3 ＝ 18.7、隊伍 19 − 2.82 ＝ 16.18；底板款再少 v（23.08／15.7／14.18）
    local pw, ph = ns.Shapes.HexPortraitSize(g.Wo, g.Ho)
    local py = g.hy + (g.Ho - ph) / 2
    if els.portrait then
        Put(els.portrait, { enabled = true, x = g.hx + (g.Wo - pw) / 2, y = -py, w = pw, h = ph,
                            mode = "3d", popout = s.pop, zoom = OwHex.ZOOM, rotation = 0, modelOffsetX = 0,
                            modelOffsetY = OwHex.CAM_Y, raceCam = true,
                            shape = "hex", shapeFlip = false, ring = "hex", ringColor = "unit",
                            border = false, bg = Col(OwHex.NAVY), bgColor = "unit", bgAlpha = OwHex.BG_ALPHA, level = 3 })
    end
    local prot = math.max(0, s.pop - py)
    -- 等級牌：中心對齊六角；第五版往上壓住 3D 模型框下緣那一刀的中間：牌頂 ＝ 模型框下緣 − 2（Shapes.HexModelBox，從頭像矩形頂量）
    --   例（模型寬 1）：大框 4.92 ＋ 47.17 − 2 ＝ 50.09（..62.09，六角底尖 68）；窄框 3.3 ＋ 33.38 − 2 ＝ 34.68（..44.68 ＜ 48）；
    --   隊伍 2.82 ＋ 29.24 − 2 ＝ 30.06（..39.06 ＜ 42）。刀口兩側在 V 形底板後面，只有正中間比 V 線中心高的那一小段
    --   （±3.18／±2.39／±2.16）露在底板上面 ⇒ 牌寬 22／17／16 整段蓋住；兩端藏在環底下
    --   （第五版模型寬 0.7 時牌頂 53.07／36.81／31.94）
    local _, mbot = ns.Shapes.HexModelBox(pw, ph)
    local badge = TextDef{ pattern = "[level]", x = g.hx + g.Wo / 2 - s.bw / 2, y = -(py + mbot - 2),
                           w = s.bw, h = s.bh, size = s.lv, justifyH = "CENTER", justifyV = "MIDDLE",
                           color = Col(OwHex.WHITE), flags = "", box = true, boxStyle = "badge", boxPad = 0, level = 22 }
    -- 橘條：浮空在兩條那一段（列 ht..mb）、底板款整個框高（＝ 底板靠頭像那一側的邊）。矩形 x ＝ 左緣那條在矩形底的 x、
    -- 寬 ＝ 2 ＋ K × 高（例：第四版浮空大框玩家 A(59.5) ＝ 64.89 − 3 − 2 ＝ 59.89、寬 2 ＋ K·16 ＝ 7.76）
    local a0, a1 = g.ht, g.mb
    if panel then a0, a1 = 0, g.H end
    local decor = {}
    if panel then
        local left, rightEdge = right and g.P or g.N, right and g.N or g.P
        local x = left(g.H)
        decor = OwHex.PanelDecor(x, rightEdge(0) - x, g.H)
    end
    decor[#decor + 1] = { x = g.A(a1), y = -a0, w = 2 + K * (a1 - a0), h = a1 - a0, shape = "slant", flip = false,
                          color = Col(OwHex.ORANGE), level = 3 }
    u.frame.decor = decor
    -- 名牌與兩條：x ＝ L(底)、w ＝ R(頂) − x
    local plate = { x = g.L(g.pb), top = g.pt, h = s.ph }
    plate.w = g.R(g.pt) - plate.x
    local hx = g.L(g.hb)
    local hw = g.R(g.ht) - hx
    local mx = g.L(g.mb)
    local mw = g.R(g.mt) - mx
    Put(els.hpbar, { x = hx, y = -g.ht, w = hw, h = s.hb - s.ht, barAlpha = 1, level = 4, shape = "pips", shapeFlip = false,
                     border = false, edgeCut = true, pipRim = OwHex.RIM,
                     shadow = "hard", shadowOffset = OwHex.SHADOW_D, shadowAlpha = OwHex.SHADOW_A, texts = {} })
    -- 空格亮線要底色在 clip 裡 ⇒ 拿掉獨立底色框；寫 false 不寫 nil（理由見 PixelBars：預設 bgLevel 2 會被 MergeDefaults 補回來）
    els.hpbar.bgLevel = false
    -- 能量條層級 2、前緣亮點的子框在 能量條 ＋ 1 ＝ 3（Elements/Power.lua）⇒ 亮點的柔光墊在血條（4）底下，碰到斜格最下面那一列也只被格子蓋住、
    -- 不會蓋到格子上（2026-12-01 驗收：原本能量條 3、亮點 ＋2 ＝ 5，比血條高）
    Put(els.mpbar, { x = mx, y = -g.mt, w = mw, h = s.mb - s.mt, texts = {}, level = 2, shape = "slant", shapeFlip = false,
                     border = false, shadow = "hard", shadowOffset = OwHex.SHADOW_D, shadowAlpha = OwHex.SHADOW_A, spark = true })
    -- clear ＝ 框上方的光環列要往上讓多少：凸出量取整再留 1（大框 26.08 ⇒ 28、窄框 18.7 ⇒ 20、隊伍 16.18 ⇒ 18；底板款 25／17／16）
    return { hx = hx, hw = hw, mx = mx, plate = plate, texts = { badge }, prot = prot, clear = math.ceil(prot) + 1 }
end

-- 名牌右端的百分比（窄框／隊伍）：大號 [perchp] ＋ 小號「%」，深色、不描邊、文字層 11（名牌那條是 10：同層前後不保證，
-- 名牌的白底會蓋掉字）。右緣 ＝ 名牌右斜邊在名牌底那一列的 x − 2；基線 ＝ 名牌底 − (名牌高 − CAP × 字級) ÷ 2（數字垂直置中）；
-- 「%」靠右到右緣、數字靠右到「%」左緣 ＋ 0.6，兩條 justifyV BOTTOM、基線對齊（OwHex.Row）。文字框往左放寬（靠右對齊，位置不變）。
-- 回傳兩條文字、它們佔掉的寬（名字的 padR 要讓開）
function OwHex.PlatePct(p)
    local K = ns.Shapes.SLANT_K
    local pctR = p.x + p.w - K * p.h - 2
    local base = p.top + p.h - (p.h - OwHex.CAP * OwHex.PCT) / 2
    local pw, nw = OwHex.PCTW * OwHex.PCTS, OwHex.N100 * OwHex.PCT
    local numR = pctR - pw + 0.6
    local nTop, nH = OwHex.Row(base, OwHex.PCT)
    local pTop, pH = OwHex.Row(base, OwHex.PCTS)
    return {
        TextDef{ pattern = "[perchp]", x = numR - 1.4 * nw, y = -nTop, w = 1.4 * nw, h = nH, size = OwHex.PCT,
                 justifyH = "RIGHT", justifyV = "BOTTOM", color = Col(OwHex.INK), flags = "", level = 11 },
        TextDef{ pattern = "%", x = pctR - 2 * pw, y = -pTop, w = 2 * pw, h = pH, size = OwHex.PCTS,
                 justifyH = "RIGHT", justifyV = "BOTTOM", color = Col(OwHex.INK), flags = "", level = 11 },
    }, (p.x + p.w) - (pctR - pw - nw)
end

-- 大框數字那一行右端的百分比（掛在血條的文字上；hx ＝ 血條的 x）。DB 的 v36 遷移也從 Styles.Build 的結果拿這一條
function OwHex.BigPct(g, hx)
    local top, h = OwHex.Row(g.base, OwHex.BIGPCT)
    local w = 2 * (OwHex.N100 + OwHex.PCTW) * OwHex.BIGPCT
    return TextDef{ pattern = "[perchp]%", x = g.R(g.base) + OwHex.BIGPCT_OUT - w - hx, y = g.ht - top, w = w, h = h,
                    size = OwHex.BIGPCT,
                    justifyH = "RIGHT", justifyV = "BOTTOM" }
end

function OwHex.Big(u, unitKey, panel)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local s = narrow and OwHex.SPEC.narrow or OwHex.SPEC.big
    local g = OwHex.Lay(s, right, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local c = OwHex.Core(u, s, g, panel, right)
    local p = c.plate
    local texts = c.texts
    local name = right and "[name][classification]" or "[name]"
    if narrow then
        -- 名牌右端放百分比；名字讓開它（再留 3）
        local pct, used = OwHex.PlatePct(p)
        texts[#texts + 1] = OwHex.Plate(name, p, s.name, K * p.h, used + 3)
        for _, t in ipairs(pct) do texts[#texts + 1] = t end
    else
        -- 百分比（2026-12-02 使用者要的，玩家／目標／首領）：
        --   浮空：數字那一行的右端（OwHex.BigPct，下面掛在血條的文字上）；
        --   底板：內容那一行只有 120.5 寬（浮空 136.4），「165萬 / 165萬」再接「100%」就疊在一起（差 4.5，離線出圖看到的）⇒
        --     改放名牌右端、同窄框的做法（OwHex.PlatePct：深色字壓在白底上），名字讓開它
        local platePct, used
        if panel then platePct, used = OwHex.PlatePct(p) end
        texts[#texts + 1] = OwHex.Plate(name, p, s.name, K * p.h, platePct and (used + 3) or K * p.h)
        for _, t in ipairs(platePct or {}) do texts[#texts + 1] = t end
        -- 目前 / 最大：接縫 J ＝ L(基線) ＋ 62；[curhp] 18 號白字（照預設描邊）文字框靠右、右緣 ＝ J；
        -- 「 / [maxhp]」9 號淡灰、文字框左緣 ＝ J ＋ 0.5 − 3（MAX_IN，往大數字靠）、靠左、寬到 R(基線)；兩條 justifyV BOTTOM、基線對齊（OwHex.Row）。
        -- 掛在血條的文字上（座標相對血條 TOPLEFT：x ＝ 框 x − 血條 x、y ＝ 血條頂列 − 文字框頂列）
        --   例（第四版）：浮空玩家 J ＝ L(41.5) ＋ 62 ＝ 71.37 ＋ 62 ＝ 133.37、目標 6.48 ＋ 62 ＝ 68.48
        local J = g.L(g.base) + OwHex.JOIN
        local cTop, cH = OwHex.Row(g.base, OwHex.CUR)
        local mTop, mH = OwHex.Row(g.base, OwHex.MAX)
        local cw = OwHex.JOIN + 10                                     -- 往左多放 10（靠右對齊，位置不變）
        els.hpbar.texts = {
            TextDef{ pattern = "[curhp]", x = J - cw - c.hx, y = g.ht - cTop, w = cw, h = cH, size = OwHex.CUR,
                     justifyH = "RIGHT", justifyV = "BOTTOM" },
            TextDef{ pattern = " / [maxhp]", x = J + 0.5 - OwHex.MAX_IN - c.hx, y = g.ht - mTop,
                     w = g.R(g.base) - J - 0.5 + OwHex.MAX_IN, h = mH,
                     size = OwHex.MAX, justifyH = "LEFT", justifyV = "BOTTOM", color = Col(OwHex.MAXHP) },
            -- 百分比（2026-12-02，使用者自己加了一條、指定位置：數字那一行的右端）：跟「目前 / 最大」同一條基線，
            -- 右緣 ＝ R(基線) ＋ 2（內容右界那條斜線再往右 BIGPCT_OUT，名牌與斜格的右斜端都在這條線上）、靠右對齊；文字框往左放寬（位置不變）。
            --   例：浮空玩家 R(41.5) ＝ 220 − K·34 ＝ 207.76、目標 155.11 − K·34 ＝ 142.87；內容那一行寬 136.4，
            --   字寬與間距的算式見 OwHex.MAX（2026-12-04 兩條各縮 1 號：平常隔 7.6、最大血量四位數隔 2.4）
            -- 底板款放不下，百分比在名牌上（見上面）
            (not panel) and OwHex.BigPct(g, c.hx) or nil,
        }
    end
    texts[#texts + 1] = StatusText(unitKey, c.hx, -g.ht, c.hw, s.hb - s.ht, narrow and 10 or 11)
    els.texts = texts
    -- 施法條：內容那一塊 ＝ x 從能量條左緣到名牌右緣、列從名牌頂到能量條底（BigTail 先照矩形排，下面改斜切）；專注見下面。
    -- 團標：BigTail 先照 rtx 跨在六角頂上（六角中心 − 10），玩家／目標下面再搬到六角外側的下角（頂上是頭）。
    -- 觀察按鈕（只有目標）放左邊外側（OuterIcons 預設；右上角是六角與團標，預設關，見 STYLE_FORCE.target）
    BigTail(u, unitKey, g.W, g.H, { cx = c.mx, cw = p.x + p.w - c.mx, cy = -g.pt, ch = s.mb - s.pt,
                                    rtx = g.hx + g.Wo / 2 - 10 })
    -- 施法條改斜切（2026-12-01 使用者指定，Styles.SlantCastbar）：大框／寵物同一塊（名牌頂 .. 能量條底），
    -- 原本的外接矩形 x ＝ 能量條左緣 L(mb)、w ＝ 名牌右緣 R(名牌頂) − x 剛好就是內容的「/」平行四邊形 ⇒ 斜邊疊在 L／R 上
    if els.castbar and unitKey ~= "focus" then
        Styles.SlantCastbar(els.castbar, c.mx, -g.pt, p.x + p.w - c.mx, s.mb - s.pt, narrow)
    end
    -- 頭頂凸出框頂 c.prot（見 Core）之後要讓的（第三版）：
    if unitKey == "focus" then
        -- 專注的施法條浮在框上方（FocusCastbar 的位置：框上方 2、高 14），原本整個框寬、會壓到凸出的頭 ⇒ 改斜切。
        -- 兩端走斜線格（Styles.LatticeSpan，2026-12-02 使用者：「專注目標施法也要切齊，和目標一樣」「左右都要切齊」）：
        -- 兩條斜邊接在血條／名牌的斜邊延長線上：浮空款 0..103.07 ⇒ 15.12..111.71（右上角碰到模型框左緣 111.29，
        -- 只有最上面 1.2 那一角；模型的頭在框中間）；底板款 25.16..106.69
        if els.castbar then
            local x1, x2 = Styles.LatticeSpan(els.hpbar, 2, 2 + 14, K)
            Styles.SlantCastbar(els.castbar, x1, 2 + 14, x2 - x1, 14, true)
        end
    elseif unitKey == "pet" then
        -- 框上方的減益列（y 1、從左長）在寵物的六角正上方 ⇒ 往上讓 clear（第四版浮空 1 ＋ 20 ＝ 21、底板款 1 ＋ 17 ＝ 18）；
        -- 寵物的目標（貼在寵物上方 22）照同一個量往上抬（SHAPE_ANCHOR.ow2 的 lift 20）
        Aura(els, "debuffs", { y = 1 + c.clear })
    elseif unitKey == "player" or unitKey == "target" then
        -- 團標：原本跨在六角頂上（BigTail 的 rtx），現在那裡是頭 ⇒ 改到六角外側的下角、16 見方，中心在六角外框的
        -- 下半垂直邊終點（玩家 (hx, hy ＋ 0.75·Ho) ＝ 第四版 (0, 51)、目標側 (hx ＋ Wo, …) ＝ (220, 51)；底板款往下 v），
        -- 一半壓在環與柔光上、一半在框外（玩家 −8..8：寵物貼在左邊 10 外，隔 2；目標 212..228：目標的目標在 238 起）
        local vx = right and (g.hx + g.Wo) or g.hx
        Icon(els, "raidtarget", vx - 8, -(g.hy + 0.75 * g.Ho - 8), 16)
        if unitKey == "target" then
            -- 目標的減益列（y 4、從左長、每排 8 個）會伸到六角上方、疊在冒出來的頭上 ⇒ 圖示縮到整排不超過名牌右緣：
            --   邊長 ＝ ⌊(名牌右緣 ＋ 1) ÷ 8⌋ − 1（間距 1）。第四版浮空 ⌊155.75 ÷ 8⌋ − 1 ＝ 18 ⇒ 整排 8 × 19 − 1 ＝ 151
            --   （模型從 161.11 ＋ 4.26 ＝ 165.37 起，離 14）；底板款 ⌊149.97 ÷ 8⌋ − 1 ＝ 17 ⇒ 143
            local per = tonumber(els.debuffs and els.debuffs.perRow) or 8
            local sz = math.floor((p.x + p.w + 1) / per) - 1
            Aura(els, "debuffs", { w = sz, h = sz })
        else
            -- 玩家框上方預設沒有東西（減益列預設關）；打開的話它從左長、在六角正上方 ⇒ 一樣往上讓 clear（第四版 4 ＋ 28 ＝ 32）
            Aura(els, "debuffs", { y = 4 + c.clear })
            -- 休息／戰鬥（status 14）與隊長（12）預設在框左上（−8, 10）／（7, 10），正好在冒出來的頭旁邊（實機截圖的 zzZ）⇒
            -- 搬到六角左外側、一半壓在環與柔光上：status 中心在六角左上頂點 (hx, hy ＋ 0.25·Ho)、隊長中心在左側邊的正中 (hx, hy ＋ 0.5·Ho)、
            -- 團標在左下頂點（上面）⇒ 三顆從上到下排在六角左外側：浮空大框列 10..24、28..40、43..59，x −7..7／−6..6／−8..8
            -- （寵物貼在左邊 10 外，隔 2～4）
            Icon(els, "status", g.hx - 7, -(g.hy + 0.25 * g.Ho - 7), 14)
            Icon(els, "leader", g.hx - 6, -(g.hy + 0.5 * g.Ho - 6), 12)
        end
    end
end

function OwHex.Party(u, panel)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local s = OwHex.SPEC.party
    local g = OwHex.Lay(s, false, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local c = OwHex.Core(u, s, g, panel, false)
    local p = c.plate
    -- 職責 10 見方放名牌左斜邊內側：左緣 ＝ 名牌.x ＋ K·(高 − 1) ＋ 1.5（左斜邊在圖示頂那一列的 x 再留 1.5）、列 名牌頂 ＋ 1 .. ＋ 11；
    -- 名字的 padL 再讓 12
    Icon(els, "role", p.x + K * (p.h - 1) + 1.5, -(p.top + 1), 10)
    local pct, used = OwHex.PlatePct(p)
    local texts = c.texts
    texts[#texts + 1] = OwHex.Plate("[name]", p, s.name, K * p.h + 12, used + 3)
    for _, t in ipairs(pct) do texts[#texts + 1] = t end
    texts[#texts + 1] = StatusText("party", c.hx, -g.ht, c.hw, s.hb - s.ht, 10)
    els.texts = texts
    -- 施法條蓋住內容那一塊（同大框）；隊長與團標照 PartyTail 預設放框左邊外側（六角頭像沒地方收）
    PartyTail(u, g.H, { cx = c.mx, cw = p.x + p.w - c.mx, cy = -g.pt, ch = s.mb - s.pt })
    -- 施法條改斜切（Styles.SlantCastbar）：同一塊（內容的「/」平行四邊形），施法目標在條內（格距小，條上方放不下）
    if els.castbar then
        Styles.SlantCastbar(els.castbar, c.mx, -g.pt, p.x + p.w - c.mx, s.mb - s.pt, true, true)
    end
    -- 頭頂凸出框頂（第三版起）：每格上方的減益列（y 4、從左長）在六角正上方 ⇒ 往上讓 clear（第四版浮空 4 ＋ 18 ＝ 22、底板款 4 ＋ 16 ＝ 20），
    -- 直排格距跟著加 clear。自動步距（frame.autoSpacing，ns.AutoStackStep）照有開的光環列與頭頂凸出算，不用另外處理
    Aura(els, "debuffs", { y = 4 + c.clear })
    u.frame.spacing = u.frame.spacing + c.clear
end

-- 「某某的目標」（MiniBuild 的最後面叫，只有主框是鬥陣特攻才進來）：MiniBuild 照抄了主框條的 y／h、斜格、硬陰影、
-- 名字那一行的位置與名牌（主框的名字是 chip 名牌 ⇒ 這裡的名字也是 chip，但字色是預設的白字描邊）；這裡重算兩條與名牌的
-- x／w、補名牌的深色字與內距、補抄 MiniBuild 沒抄的新鍵，底板款補底板。浮空／底板從主框表 host 判斷
-- （OwHex.IsPanel：底板上緣那條白線只有 B 款有）——Styles.Build 把同一份 choices 傳給主框
-- 列（往下為正，從 MiniBuild 的結果讀）：血條 pt..pb、能量條 mt..mb、名牌 nt..nb；W、H ＝ 這個框的寬高
--   浮空：L(y) ＝ K(mb − y)、R(y) ＝ W − K(y − pt)（兩條斜線通過框的兩個角落：左下 (0, mb)、右上 (W, pt)）
--   底板：底板 decor (0, 0, W, H)「/」＋ 上緣白線；L(y) ＝ K(H − y) ＋ 5、R(y) ＝ W − K·y − 5（底板兩邊往內 5）
--   條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；名牌 x ＝ L(nb)、右緣到百分比左邊（浮空 W − 1、底板 R(nb) 再讓 pctW），
--   沒有百分比就到 R(nt)（不超過框右緣）
--   百分比照 MiniBuild 放在名牌外面右邊（白字描邊）；主框的 [perchp] 是 11 號（不到 15）⇒ MiniBuild 的百分比字級是 10
--   驗算：目標的目標（120 寬、主框浮空大框）斜格 x ＝ L(48) ＝ K·5 ＝ 1.8、w ＝ R(37) − 1.8 ＝ 118.2；能量條 x 0、w ＝ R(50) ＝ 120 − K·13 ＝ 115.32
function OwHex.MiniFix(u, host)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local hp, mp = els.hpbar, els.mpbar
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    local W, H = u.frame.w or 120, u.frame.h or 54
    local pt, pb = -(hp.y or 0), -(hp.y or 0) + (hp.h or 0)
    local mt, mb = -(mp.y or 0), -(mp.y or 0) + (mp.h or 0)
    local panel = OwHex.IsPanel(host)
    local L, R
    if panel then
        L = function(y) return K * (H - y) + 5 end
        R = function(y) return W - K * y - 5 end
        u.frame.decor = OwHex.PanelDecor(0, W, H)
    else
        L = function(y) return K * (mb - y) end
        R = function(y) return W - K * (y - pt) end
    end
    -- MiniBuild 沒抄的鍵：斜的前緣、空格亮線、硬陰影的透明度、能量條的前緣亮點；不畫 1px 邊（斜切的能量條不然會補 1px 襯底）、
    -- 底色放回 clip
    Put(hp, { x = L(pb), w = R(pt) - L(pb), edgeCut = hhp.edgeCut, pipRim = hhp.pipRim, shadowAlpha = hhp.shadowAlpha,
              border = false })
    hp.bgLevel = false
    Put(mp, { x = L(mb), w = R(mt) - L(mb), shadowAlpha = hmp.shadowAlpha, spark = hmp.spark, border = false })
    -- 文字：名字（框層，MiniBuild 照主框給了 chip 名牌）與百分比（血條的文字）
    local name, pct
    for _, t in ipairs(els.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then name = t end
    end
    for _, t in ipairs(hp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then pct = t end
    end
    if not name then return end
    -- 名牌的列：MiniBuild 給的是那一行 ＋ 1（壓在血條最上面那 1px 上，頁籤的做法）⇒ 收 2：名牌跟斜格留 1
    local nt = -(name.y or 0)
    local nh = math.max(8, (name.h or 15) - 2)
    local nb = nt + nh
    name.h = nh
    name.x = L(nb)
    local pctR = panel and R(nb) or (W - 1)
    -- 百分比的寬照 MiniBuild 的 pctW（13 號以上 46、其餘 38）
    local pw = pct and ((pct.size or 10) >= 13 and 46 or 38) or 0
    -- 名牌讓出百分比之後不到 40 ⇒ 不放百分比、整行給名牌（同 MiniBuild「寬度不到 90 只留名字」的道理）
    -- 2026-12-02：以前是整條拿掉；改成留著、預設關（使用者：打勾就能用），名字照樣拿整行
    local off = false
    if pct and (pct.enabled == false or pctR - pw - name.x < 40) then
        off = true
        Styles.MiniPctOff(pct, hp, pctR, K)
    end
    if pct and not off then
        -- 文字框寬不動（靠右對齊），只把右緣搬到 pctR
        pct.x = pctR - (pct.w or 0) - hp.x
        name.w = pctR - pw - name.x
    else
        name.w = math.min(R(nt), W) - name.x
    end
    if name.box then
        -- 名牌：深色字、不描邊、靠左，讓開兩端的斜邊（同主框的名牌，OwHex.Plate）
        Put(name, { color = Col(OwHex.INK), flags = "", justifyH = "LEFT", boxAlpha = OwHex.PLATE_ALPHA, boxPad = 0,
                    boxPadL = K * nh, boxPadR = K * nh })
    end
end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.Ow = Ow
Kit.OwHex = OwHex
