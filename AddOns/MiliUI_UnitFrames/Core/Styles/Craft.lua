------------------------------------------------------------
-- 樣式本體（五）：朱印、水彩（Craft 表）。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾、Core/Styles/Shape.lua 的 Col；
-- Craft 表掛回 Styles.Kit，由 Core/Styles/Assemble.lua 組裝。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local DB, TARGET_SIDE, INK_RIGHT, Put, TextDef, GRAY_TEXT = Kit.DB, Kit.TARGET_SIDE, Kit.INK_RIGHT, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT
local Aura, Icon, INSPECT_SIZE, NARROW, PORTRAIT_BG, BigTail = Kit.Aura, Kit.Icon, Kit.INSPECT_SIZE, Kit.NARROW, Kit.PORTRAIT_BG, Kit.BigTail
local P_W, PartyTail, StatusText, NameOf, Col = Kit.P_W, Kit.PartyTail, Kit.StatusText, Kit.NameOf, Kit.Col

------------------------------------------------------------
-- 朱印（seal）、水彩（watercolor）
--
-- 手作感的兩款，貼圖由技能 miliui-uf-craft-textures 產生（Core/Media.lua 的 CRAFT_* 與 INK.watercolor）。
-- 下面的區間寫成「y 往下為正」，元件座標是負的；比例尺同其他款（大框 220、窄框 150、隊伍 P_W 160）。
--
-- 朱印：方形頭像外面一張朱色印章（ring "seal"，Elements/Portrait.lua：邊長 ＝ 頭像 ÷ (inner ＋ 0.05)，方形頭像可以 3D），
--   名字裝在撕邊的米色宣紙名條裡（文字底板 boxStyle "paper"，墨色字、不描邊），百分比是朱色字、壓在名條遠端，
--   血條與能量條是毛筆的一筆（shape "brush"，Core/Shapes.lua 的整張遮罩）。
--   頭像側同斜切：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE），矩形 x' ＝ W − x − w、文字對齊左右互換。
--   毛筆條**不照頭像側鏡像**：圓頭起筆一律在填充的起點（Core/Shapes.lua 的 BarFlip 看玩家設的填充方向）。
--   計畫（與草稿）原本是起筆在頭像那側，但目標框預設從左往右填 ⇒ 填充從飛白那端長，殘血時只剩幾絲毛刷有色，看不見。
--   大框 220 × 46：頭像 39 見方 (3.5, 3.5)（46 × 0.85 ＝ 39.1；印章 39 ÷ (0.7574 ＋ 0.09) ＝ 46.02 ⇒ −0.01..46.01，貼滿框高）
--     宣紙名條 x 50..220 y 1..19（12.5 號墨色字，近端內距 6、遠端讓出百分比：12.5 號「100%」約 34 ＋ 留 8 ＝ 42）
--     百分比 12.5 號朱色，名字行的遠端、離框邊 6（掛在血條文字上，y 為正；層級 11 ⇒ 壓在名條的紙上面）
--     血條 x 52..220 y 23..35（高 12），目前血量在條裡近端、離近端 9（毛筆起筆是圓頭）、9.5 號
--     能量條 x 56..194 y 38..42（高 4）
--   窄框 150 × 32：頭像 27 見方 (2.5, 2.5)（32 × 0.85 ＝ 27.2；印章 27 ÷ 0.8482 ＝ 31.8 ⇒ 0.1..31.9）；名條 x 36..150 y 0..13、
--     10 號，近端內距 4、遠端讓 32（10 號「100%」約 26 ＋ 留 6）；百分比 10 號離框邊 4；血條 x 37..150 y 16..25（高 9）；
--     能量條 x 40..130 y 27..30（高 3）；不放目前血量
--   隊伍 160 × 32：同窄框，名條 x 36..160、血條 x 37..160、能量條 x 40..140；職責 12 見方在名條裡、名字前面
--     （名字的近端內距 4 ＋ 14 ＝ 18）；隊長、團標收進頭像（同霓虹 Party）
--   計畫沒寫、這裡定的：
--     * 窄框的百分比離框邊 4（大框 6 × 32 ÷ 46 ≈ 4.2），名條近端內距 4（同比例）
--     * 百分比層級 11：文字框都在覆蓋層、預設 10，跟名條同層的話前後不保證（紙會蓋掉百分比）
--     * 目標側的名字用不上難度色的「[level][classification] [name]」（米色紙上的難度黃字看不見；Core/Tags.lua 兩個都是明文 info tag）
--   兩條層級 2、血條拿掉獨立底色框（bgLevel ＝ false，理由見 PixelBars）；頭像 3、印章 4（頭像＋1 的子框）。
--   毛筆條沒有襯底（Core/Shapes.lua 的 AutoBacking），印章、名條都在框裡 ⇒ 光環列、格距、錨定都不用讓（不加 SHAPE_ANCHOR）。
--   視覺框體（BodyBounds）只收兩條（頭像 border ＝ false，名條在條上方、不跟條等高）。
--   團標：名字行在條上方 ⇒ 跨在印章右上角 x 29..49（名條從 50 起；目標側 171..191，觀察鈕從 200 起）。
--
-- 水彩：框後面一團血條色的水彩暈染（frame.ink "watercolor"，Core/Ink.lua；color "unit"、不透明度 × 0.78），
--   圓形 2D 頭像＋白圈（同膠囊），膠囊條＋白色細外框（outline／outlineColor），白字。
--   頭像側同水墨：玩家／隊伍在左；目標／專注／首領／**寵物**在右（INK_RIGHT：寵物框貼在玩家框左邊，暈染的尾巴往外拖、
--   不拖進玩家框）。
--   大框 220 × 46：頭像圓 42 見方 (1.5, 2)（白圈 1.5 ⇒ 外緣 0..45 × 0.5..45.5，不凸出框）
--     名字 x 52 y 3..19（13 號）、寬讓出遠端的「100%」（13 號約 36 ＋ 留 6 ＝ 42 ⇒ 120）；百分比在名字行遠端、右緣 214、13 號
--     血條 x 52..214 y 22..33（高 11）外框 1 白 0.9；能量條 x 52..182 y 36..40（高 4）外框 0.8 白 0.7、層級 2
--     不放目前血量（草稿沒有，柔和款留白）
--   窄框 150 × 32：頭像 28 (1.5, 2)；名字 x 36 y 1..14（10.5 號，寬 108 − 32 ＝ 76）；百分比 10.5 號、右緣 144；
--     血條 x 36..144 y 16..24（高 8）；能量條 x 36..122 y 26..29（高 3）
--   隊伍 160 × 32：同窄框（頭像在左）、血條 x 36..154、能量條 x 36..130；職責 12 見方放名字前面；隊長、團標照膠囊 Party
--   計畫沒寫、這裡定的：窄框／隊伍的外框粗細同大框（1／0.8）；寵物的快樂度同水墨收進頭像左下角（框左邊外側是暈染的尾巴）
--   暈染是軟背景（同水墨的墨跡）：不進視覺框體、不讓光環列；白圈在框裡。「某某的目標」走 InkAnchor（見 OwnAnchor），
--   寵物框 STYLE_ANCHOR.pet.watercolor（同水墨）。
--   團標：名字行在條上方 ⇒ 跨在頭像右上角 x 28..48（名字從 52 起；目標側 172..192）。
------------------------------------------------------------
-- 兩款的常數與函式全部收進這一張表，不開新的檔案層 local（拆檔前樣式檔貼著 Lua 200 個 local 的上限才這樣收；跨檔也只要傳這一張表）
local Craft = {
    -- 目標側宣紙名條上的名字：等級＋分類＋名字，不上難度色（LEVEL_NAME 的難度黃在米色紙上看不見）
    PLAIN_LEVEL_NAME = "[level][classification] [name]",
    -- 水彩兩條的白色細外框
    WATER_LINE    = { r = 1, g = 1, b = 1, a = 0.9 },
    WATER_LINE_MP = { r = 1, g = 1, b = 1, a = 0.7 },
}

-- 宣紙名條：墨色字、不描邊；內距 boxPad 0、左右各自給（Elements/Texts.lua：左 ＝ boxPad ＋ boxPadL、右 ＝ boxPadR）
function Craft.Paper(pattern, x, y, w, h, size, justifyH, padL, padR)
    return TextDef{ pattern = pattern, x = x, y = -y, w = w, h = h, size = size, justifyH = justifyH, justifyV = "MIDDLE",
                    color = Col(DB.INK_COLOR), flags = "", box = true, boxStyle = "paper",
                    boxPad = 0, boxPadL = padL, boxPadR = padR }
end

-- 方形頭像＋印章框：不畫 1px 邊（外框就是印章）、深色底、層級 3（首領框預設 0，同像素）。mode 不動（方形可以 3D）
function Craft.SealPortrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = -y, w = size, h = size, shape = "square", ring = "seal", level = 3,
                            border = false, bg = Col(PORTRAIT_BG) })
    end
end

-- 兩條毛筆（層級 2）。bx／mx 已鏡像。起筆在哪一端由填充方向決定（Shapes.BarFlip），這裡不給 shapeFlip
function Craft.SealBars(els, bx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, level = 2, shape = "brush", texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars（預設 bgLevel 2 跟條同層）
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "brush" })
end

-- 百分比：朱色、不描邊、層級 11（壓在名條的紙上面），名字行的遠端、離框邊 edge。
-- 座標相對血條 TOPLEFT：文字框寬 ＝ 條寬 hw、右緣（頭像在右的框是左緣）落在離框邊 edge 的地方
--   未鏡像的框座標 x ＝ W − edge − hw；減掉血條的 x（未鏡像 hx）；頭像在右的框整個鏡像 ⇒ 正負對調
function Craft.SealPct(W, hx, hw, hTop, nTop, NH, edge, size, right)
    local off = (W - edge - hw) - hx
    return TextDef{ pattern = "[perchp]%", x = right and -off or off, y = hTop - nTop, w = hw, h = NH, size = size,
                    justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE",
                    color = Col(DB.INK_ACCENT), flags = "", level = 11 }
end

function Craft.SealBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local near = right and "RIGHT" or "LEFT"
    local PX, PS = narrow and 2.5 or 3.5, narrow and 27 or 39                   -- 頭像的 x（＝ y）與邊長
    local nx, nTop, NH = narrow and 36 or 50, narrow and 0 or 1, narrow and 13 or 18    -- 宣紙名條（寬到框右緣）
    local nw = W - nx                                                            -- 170／114
    local hx, hTop, HP = narrow and 37 or 52, narrow and 16 or 23, narrow and 9 or 12
    local hw = W - hx                                                            -- 168／113
    local mx, mTop, MP, mw = narrow and 40 or 56, narrow and 27 or 38, narrow and 3 or 4, narrow and 90 or 138
    local size = narrow and 10 or 12.5
    local padNear, padFar = narrow and 4 or 6, narrow and 32 or 42
    Put(u.frame, { w = W, h = H })
    Craft.SealPortrait(els, X(PX, PS), PX, PS)
    local hpTexts = { Craft.SealPct(W, hx, hw, hTop, nTop, NH, narrow and 4 or 6, size, right) }
    if not narrow then
        -- 目前血量在條裡近端、離近端 9（毛筆的起筆是圓頭，太貼會壓在圓頭的弧上）
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -9 or 9, y = 0, w = hw, h = HP, size = 9.5,
                                     justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) })
    end
    Craft.SealBars(els, X(hx, hw), hTop, HP, hw, X(mx, mw), mTop, MP, mw, hpTexts)
    local padL, padR = padNear, padFar
    if right then padL, padR = padFar, padNear end
    els.texts = {
        Craft.Paper(TARGET_SIDE[unitKey] and Craft.PLAIN_LEVEL_NAME or "[name]", X(nx, nw), nTop, nw, NH, size, near,
                    padL, padR),
        StatusText(unitKey, X(hx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    -- 施法條蓋住名條＋兩條、不蓋頭像：大框 x 50..220 y 1..42、窄框（寵物）x 36..150 y 0..30；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）。團標跨在印章右上角 x 29..49（窄框不用：
    -- 專注與寵物的團標由 BigTail 放在框左邊外側）
    BigTail(u, unitKey, W, H, { cx = X(nx, nw), cw = nw, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(29, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

function Craft.SealParty(u)
    local els = u.elements
    local W, H = P_W, 32
    local PX, PS = 2.5, 27
    local nx, nTop, NH = 36, 0, 13
    local nw = W - nx                                                            -- 124
    local hx, hTop, HP = 37, 16, 9
    local hw = W - hx                                                            -- 123
    local mx, mTop, MP, mw = 40, 27, 3, 100
    Put(u.frame, { w = W, h = H })
    Craft.SealPortrait(els, PX, PX, PS)
    Craft.SealBars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, { Craft.SealPct(W, hx, hw, hTop, nTop, NH, 4, 10, false) })
    -- 職責 12 見方在名條裡、名字前面：x ＝ 名條左緣 ＋ 近端內距 4 ＝ 40（40..52），垂直置中 (13 − 12) ÷ 2 ＝ 0.5；
    -- 名字的近端內距 4 ＋ 14 ＝ 18（從 54 起），遠端讓 32
    els.texts = {
        Craft.Paper("[name]", nx, nTop, nw, NH, 10, "LEFT", 18, 32),
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", nx + 4, -(nTop + (NH - 12) / 2), 12)
    -- 施法條蓋住名條＋兩條（0..30）、不蓋頭像；團標收進頭像右下角內側（inPortrait 照頭像右下角 2.5 ＋ 27 ＝ 29.5 擺：14.5..28.5）
    PartyTail(u, H, { cx = nx, cw = nw, cy = -nTop, ch = mTop + MP - nTop, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；頭像在 (2.5, 2.5) ⇒ 挪進頭像左上角內側 (3.5, 3.5)（同霓虹）
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

-- 圓形 2D 頭像＋白圈 1.5（同膠囊，不畫陰影：底下是暈染）。層級 3（Elements/Portrait.lua 會把非方形頭像墊到細線之上）
function Craft.WaterPortrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = -y, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "white", ringWidth = 1.5, border = false,
                            bg = Col(PORTRAIT_BG), level = 3 })
    end
end

-- 兩條膠囊＋白色細外框（血條 1 白 0.9、能量條 0.8 白 0.7）。層級照膠囊：血條維持預設（4、底色框 2）、能量條墊到 2
function Craft.WaterBars(els, bx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, shape = "pill",
                     outline = 1, outlineColor = Col(Craft.WATER_LINE), texts = hpTexts })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill",
                     outline = 0.8, outlineColor = Col(Craft.WATER_LINE_MP) })
end

function Craft.WaterBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = INK_RIGHT[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PS = narrow and 28 or 42
    local nTop, NH = narrow and 1 or 3, narrow and 13 or 16                      -- 名字那一行
    local hx, hTop, HP, hw = narrow and 36 or 52, narrow and 16 or 22, narrow and 8 or 11, narrow and 108 or 162
    local mTop, MP, mw = narrow and 26 or 36, narrow and 3 or 4, narrow and 86 or 130
    local size = narrow and 10.5 or 13
    -- 名字寬讓出遠端的「100%」：13 號約 36 ＋ 留 6 ＝ 42、10.5 號約 28 ＋ 留 4 ＝ 32 ⇒ 120／76
    local nameW = hw - (narrow and 32 or 42)
    Put(u.frame, { w = W, h = H, ink = "watercolor" })
    Craft.WaterPortrait(els, X(1.5, PS), 2, PS)
    -- 百分比：名字行的遠端，右緣 ＝ 血條遠端（214／144），相對血條頂往上 hTop − nTop
    Craft.WaterBars(els, X(hx, hw), hTop, HP, hw, X(hx, mw), mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - nTop, w = hw, h = NH, size = size,
                 justifyH = far, justifyV = "MIDDLE" },
    })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(hx, nameW), y = -nTop, w = nameW, h = NH, size = size,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(hx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡）。團標跨在頭像右上角 x 28..48（目標側 172..192）
    BigTail(u, unitKey, W, H, { cx = X(hx, hw), cw = hw, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(28, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 施法條（2026-12-01 使用者指定，排法同膠囊，見 Styles.RoundCastbar）：兩端圓頭、白色細外框（同血條），
    -- 浮在名字那一行上方、跟血條等寬，不蓋血條：
    --   大框 x 52..214（目標側 6..168）、高 13、下緣離框頂 3 ⇒ y 16（團標 28..48、頭像白圈 0..45 都在 52 左邊）
    --     ⇒ 框上方的減益列讓到 16 ＋ 4 ＝ 20；目標的減益列左緣對齊血條（6，右緣 6 ＋ 199 ＝ 205 ＜ 220）
    --     目標的條左端讓開左上角的隊長／狀態圖示（Styles.ClearCorners）⇒ 23..168
    --   專注 x 6..114、高 11、y 13；寵物（上方是寵物的目標）只蓋名字那一行：x 6..114、高 12、置中在 1..14 ⇒ y −1.5
    if els.castbar then
        local cx = X(hx, hw)
        if unitKey == "pet" then
            Styles.RoundCastbar(els.castbar, cx, -(nTop + (NH - 12) / 2), hw, 12, right, true)
        else
            -- 跨在框頂角落的隊長／狀態圖示：條的那一端往內縮（Styles.ClearCorners，同膠囊；目標的條原本從 6 起 ⇒ 23..168）。白色外框 1 左右外擴 1
            local ch, cg = narrow and 11 or 13, narrow and 2 or 3
            local x1, x2 = Styles.ClearCorners(els, cx, cx + hw, cg - 1, cg + ch + 1, 1, 0)
            Styles.RoundCastbar(els.castbar, x1, cg + ch, x2 - x1, ch, right, narrow)
        end
        Put(els.castbar, { outline = 1, outlineColor = Col(Craft.WATER_LINE) })
        if not narrow then
            Aura(els, "debuffs", { y = 3 + 13 + 4 })
            if right then Aura(els, "debuffs", { x = cx }) end
        end
    end
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：BigTail 放在框左邊外側，那裡是寵物框往左拖出去的暈染尾巴 ⇒ 同水墨改放頭像左下角內側：
        -- x ＝ 頭像左緣 150 − 1.5 − 28 ＋ 1 ＝ 121.5、y ＝ -(32 − 15 − 1) ＝ -16
        Icon(els, "happiness", X(1.5, PS) + 1, -(H - 15 - 1), 15)
    end
end

function Craft.WaterParty(u)
    local els = u.elements
    local W, H, PS = P_W, 32, 28
    local nTop, NH = 1, 13
    local hx, hTop, HP, hw = 36, 16, 8, 118                                      -- 血條 36..154
    local mTop, MP, mw = 26, 3, 94
    Put(u.frame, { w = W, h = H, ink = "watercolor" })
    Craft.WaterPortrait(els, 1.5, 2, PS)
    -- 百分比在名字行的右端、右緣 154（＝ 血條右緣）
    Craft.WaterBars(els, hx, hTop, HP, hw, hx, mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - nTop, w = hw, h = NH, size = 10.5,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在名字行最前面 (36, 1.5..13.5)；名字 36 ＋ 14 ＝ 50 起、寬讓出遠端的「100%」：154 − 32 − 50 ＝ 72
    els.texts = {
        TextDef{ pattern = "[name]", x = hx + 14, y = -nTop, w = hx + hw - 32 - (hx + 14), h = NH, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", hx, -(nTop + (NH - 12) / 2), 12)
    -- 隊長與團標收進頭像的兩個角（同膠囊）
    PartyTail(u, H, { cx = hx, cw = hw, cy = -nTop, ch = mTop + MP - nTop, inPortrait = H })
    -- 施法條：兩端圓頭、白色細外框，只蓋名字那一行（框上方是減益列）、讓開職責圖示 ⇒ x 50..154、高 12 置中在 1..14
    if els.castbar then
        Styles.RoundCastbar(els.castbar, hx + 14, -(nTop + (NH - 12) / 2), hw - 14, 12, false, true)
        Put(els.castbar, { outline = 1, outlineColor = Col(Craft.WATER_LINE) })
    end
end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.Craft = Craft
