------------------------------------------------------------
-- 樣式本體（四）：形狀樣式——斜切、膠囊、像素、新粗獷、霓虹、紋章（端蓋遮罩在 Core/Shapes.lua）。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾；
-- 各款的 builder（含 Neon／Herald 兩張表、Col）掛回 Styles.Kit，給後面的樣式檔與 Core/Styles/Assemble.lua 用。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local TARGET_SIDE, Put, TextDef, GRAY_TEXT, Aura, Icon = Kit.TARGET_SIDE, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT, Kit.Aura, Kit.Icon
local INSPECT_SIZE, NARROW, PORTRAIT_BG, BigTail, P_W, PartyTail = Kit.INSPECT_SIZE, Kit.NARROW, Kit.PORTRAIT_BG, Kit.BigTail, Kit.P_W, Kit.PartyTail
local StatusText, NameOf = Kit.StatusText, Kit.NameOf

------------------------------------------------------------
-- 斜切（slant）
--
-- 「/」平行四邊形的頭像、速度線、名牌、血條、能量條（Core/Shapes.lua 的端蓋遮罩），所有斜邊**平行**：
-- 同一個 K ＝ Shapes.SLANT_K ＝ 0.36，端蓋寬 ＝ K × 高。間距一律用水平距離算——頭像的右緣是一條斜線
--   x_r(y) ＝ PW − K·y      （y：從框頂往下量的距離；PW ＝ 頭像矩形寬 ＝ 可見頂邊的右端）
-- 每一塊的**底左角** ＝ x_r(那一塊的底) ＋ 間距 ⇒ 它的左斜邊跟頭像右緣平行、水平距離處處是那個間距。
-- 下面的區間寫成「y 往下為正」，元件座標是負的。
--   大框 220 × 46（玩家／目標／首領）：頭像矩形寬 58（可見頂邊 16.56..58、底邊 0..41.44：58 − K·46 ＝ 41.44）
--     速度線（frame.decor，跟血條同色）y 12..46，左斜邊 ＝ x_r ＋ 4、水平寬 3 ⇒ 矩形 x 45.44、寬 3 ＋ K·34 ＝ 15.24
--     名牌（名字的底板，boxStyle slant）y 3..18，底左角 x_r(18) ＋ 11 ＝ 62.52、寬 118
--     血條 y 21..36，底左角 x_r(36) ＋ 11 ＝ 56.04 取 56、寬 164（到框右緣）
--     能量條 y 38..43（跟血條空 2），底左角 x_r(43) ＋ 11 ＝ 53.52、寬 140
--   窄框 150 × 32（專注／寵物）：頭像 26 ＋ K·32 ＝ 37.52（x_r(y) ＝ 37.52 − K·y）；速度線 y 6..32、左斜邊 x_r ＋ 3、寬 2；
--     血條 y 4..18、能量條 y 20..24（間距 9）；沒有名牌：名字與百分比壓在血條裡
--   隊伍 160 × 30：頭像 24 ＋ K·30 ＝ 34.8；速度線 y 6..30；血條 y 4..17、能量條 y 19..23（間距 9）；職責＋名字＋百分比壓在血條裡
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：所有矩形 x' ＝ W − x − w、形狀鏡像成「\」
-- （shapeFlip），文字對齊左右互換（near／far，同水墨）。
-- 斜切頭像與速度線都不進視覺框體（Core/UnitFrame.lua 的 BodyBounds）：光暈、滑鼠框只框兩條。
-- 每一塊都在框矩形內 ⇒ 光環列、格距、錨定都不用讓。
-- 團標：名字在條上方那一行（名牌）⇒ 不放條欄正中（會壓到名牌，技能 miliui-uf-style-workflow 的 2.7），
-- 改跨在頭像可見頂邊的正中（目標側同理，在觀察鈕左邊、碰不到）。
------------------------------------------------------------
local function SlantPortrait(els, x, w, h, flip)
    if els.portrait then
        -- 外框＝斜切的襯底（Elements/Portrait.lua：border ＝ true 才畫），不畫方框；一律 2D（PlayerModel 不能加遮罩）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = w, h = h, mode = "2d",
                            shape = "slant", shapeFlip = flip, ring = "none", border = true,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function SlantBig(u, unitKey)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local PW = narrow and (26 + K * H) or 58                    -- 37.52／58
    local function XR(y) return PW - K * y end                  -- 頭像右緣在往下 y 那一列的 x
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local gap = narrow and 9 or 11                              -- 頭像右緣 → 條／名牌的底左角
    Put(u.frame, { w = W, h = H })
    SlantPortrait(els, X(0, PW), PW, H, right)

    -- 速度線：y 12..46（窄框 6..32）、左斜邊 x_r ＋ 4（窄框 3）、水平寬 3（窄框 2）
    --   矩形 x ＝ x_r(框底) ＋ 4 ＝ 45.44（窄框 26 ＋ 3 ＝ 29）、寬 ＝ 3 ＋ K·34 ＝ 15.24（窄框 2 ＋ K·26 ＝ 11.36）
    -- 層級 3：在驅散光暈（2）之上——速度線的左半落在條外面那一圈光暈裡，同層的話前後不保證；
    -- 頭像也在 3，但兩者水平隔 4、不重疊（2026-12-01 驗收時從 2 提上來）
    local dTop, dw0 = narrow and 6 or 12, narrow and 2 or 3
    local dH = H - dTop
    local dx = XR(H) + (narrow and 3 or 4)
    local dw = dw0 + K * dH
    u.frame.decor = { { x = X(dx, dw), y = -dTop, w = dw, h = dH, shape = "slant", flip = right,
                        color = "unit", level = 3 } }

    -- 兩條：底左角 x_r(條底) ＋ gap。血條寬到框右緣（56.04 取 56 ⇒ 164；窄框 40.04 取 40 ⇒ 110）
    local hTop, HP = narrow and 4 or 21, narrow and 14 or 15
    local hx = math.floor(XR(hTop + HP) + gap)
    local bw = W - hx
    local mTop, MP = narrow and 20 or 38, narrow and 4 or 5
    local mx = XR(mTop + MP) + gap                              -- 53.52／37.88
    local mw = narrow and 100 or 140
    -- 字離斜邊：端蓋寬 ＋ 4（大框 K·15 ＋ 4 ＝ 9.4、窄框 K·14 ＋ 4 ＝ 9.04）；遠端（斜邊在下半）讓 端蓋寬 ＋ 2
    local pad, padFar = K * HP + 4, K * HP + 2
    local hpTexts
    if narrow then
        hpTexts = {
            TextDef{ pattern = "[perchp]%", x = right and padFar or -padFar, y = 0, w = bw, h = HP, size = 10,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    else
        hpTexts = {
            -- 目前血量在條裡、靠頭像那一側
            TextDef{ pattern = "[curhp]", x = right and -pad or pad, y = 0, w = bw, h = HP, size = 10,
                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT },
            -- 百分比在名牌那一行的遠端：相對血條頂往上 20、高 20（框 y 1..21），離框邊 2
            TextDef{ pattern = "[perchp]%", x = right and 2 or -2, y = 20, w = bw, h = 20, size = 17,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    end
    Put(els.hpbar, { x = X(hx, bw), y = -hTop, w = bw, h = HP, barAlpha = 1,
                     shape = "slant", shapeFlip = right, texts = hpTexts })
    -- 能量條層級墊到 2（同水墨；它底下的襯底子框在 1，Core/Shapes.lua 的 ApplyBar）
    Put(els.mpbar, { x = X(mx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     shape = "slant", shapeFlip = right })

    if narrow then
        -- 名字壓在血條裡、靠頭像那一側；寬讓出遠端的「100%」（10 號約 26 ＋ 遠端內距 ＋ 留 3 ⇒ 36）
        local nameW = bw - pad - 36
        local bx = X(hx, bw)
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - pad - nameW) or (bx + pad), y = -hTop,
                     w = nameW, h = HP, size = 10.5, justifyH = near, justifyV = "MIDDLE" },
            StatusText(unitKey, bx, -hTop, bw, HP, 10),
        }
    else
        -- 名牌：y 3..18、底左角 x_r(18) ＋ 11 ＝ 62.52、寬 110（右端頂 172.52）。遠端的百分比 17 號：
        -- 滿血「100%」約 41 寬、左緣約 220 − 2 − 41 ＝ 177 ⇒ 跟名牌留 4.5（驗收時從 118／18 號改小：滿血會疊 3～6）
        -- 字的內距（Elements/Texts.lua）：斜條那一側 ＝ 3 ＋ boxPadL 3 ＋ 端蓋寬 K·15 ＝ K·15 ＋ 6
        local nx, nw = XR(18) + gap, 110
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(nx, nw), y = -3, w = nw, h = 15, size = 12,
                     justifyH = near, justifyV = "MIDDLE",
                     box = true, boxAccent = true, boxStyle = "slant", boxFlip = right, boxPadL = 3 },
            StatusText(unitKey, X(hx, bw), -hTop, bw, HP, 11),
        }
    end

    -- 施法條：大框蓋住名牌＋兩條（y 3..43、x 56..220），窄框（寵物）蓋住兩條（4..24）；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）。
    -- 團標跨在頭像可見頂邊（K·H..PW ＝ 16.56..58）的正中：(16.56 ＋ 58) ÷ 2 − 10 ＝ 27.28（目標 172.72，觀察鈕從 200 起）
    local cy, ch = narrow and -hTop or -3, narrow and (mTop + MP - hTop) or 40
    BigTail(u, unitKey, W, H, { cx = X(hx, bw), cw = bw, cy = cy, ch = ch,
                                rtx = X((K * H + PW) / 2 - 10, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

local function SlantParty(u)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local W, H = P_W, 30
    local PW = 24 + K * H                                       -- 34.8
    local function XR(y) return PW - K * y end
    Put(u.frame, { w = W, h = H })
    SlantPortrait(els, 0, PW, H, false)
    -- 速度線 y 6..30、矩形 x ＝ x_r(30) ＋ 3 ＝ 27、寬 2 ＋ K·24 ＝ 10.64
    local dTop = 6
    local dH = H - dTop
    local dw = 2 + K * dH
    u.frame.decor = { { x = XR(H) + 3, y = -dTop, w = dw, h = dH, shape = "slant", flip = false,
                        color = "unit", level = 3 } }
    -- 血條 y 4..17：x_r(17) ＋ 9 ＝ 37.68、寬 122（到 159.68）；能量條 y 19..23：x_r(23) ＋ 9 ＝ 35.52、寬 112
    local hTop, HP = 4, 13
    local hx, bw = XR(hTop + HP) + 9, 122
    local mTop, MP = 19, 4
    local mx, mw = XR(mTop + MP) + 9, 112
    local padFar = K * HP + 2
    Put(els.hpbar, { x = hx, y = -hTop, w = bw, h = HP, barAlpha = 1, shape = "slant", shapeFlip = false,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -padFar, y = 0, w = bw, h = HP, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "slant", shapeFlip = false })
    -- 職責 12 見方在血條裡最左：讓開斜邊（血條頂的左端在 hx ＋ K·13 ＝ 42.36）再留 1 ⇒ 43.36，垂直置中 4 ＋ 0.5；
    -- 名字接在後面（＋ 14），寬讓出遠端的「100%」（36）
    local rx = hx + K * HP + 1
    local nx = rx + 14
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = -hTop, w = bw - (nx - hx) - 36, h = HP, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, bw, HP, 10),
    }
    Icon(els, "role", rx, -(hTop + (HP - 12) / 2), 12)
    -- 隊長與團標收進頭像的兩個角（同水墨）；施法條蓋住兩條（4..23）
    PartyTail(u, H, { cx = hx, cw = bw, cy = -hTop, ch = mTop + MP - hTop, inPortrait = H })
    -- inPortrait 是照方形頭像擺的，斜切頭像的左上與右下是切掉的三角 ⇒ 兩個圖示改放進可見的平行四邊形裡：
    --   左斜邊 x_l(y) ＝ K(30 − y)、右斜邊 x_r(y) ＝ 24 ＋ K(30 − y)（y 往下為正）
    --   隊長 10 見方 y 1..11：左緣要 ≥ x_l(1) ＝ 10.44 ⇒ x 12（右緣 22 ＜ x_r(11) ＝ 30.84）
    --   團標 14 見方 y 15..29：x ≥ x_l(15) ＝ 5.4、x ＋ 14 ≤ x_r(29) ＝ 24.36 ⇒ x 8
    Icon(els, "leader", 12, -1, 10)
    Icon(els, "raidtarget", 8, -15, 14)
end

------------------------------------------------------------
-- 膠囊（pill）
--
-- 圓頭像（2D、白圈、柔和陰影）在左，膠囊血條緊接在白圈外面，能量條是底下一條細膠囊、跟血條左緣對齊。
-- ⚠ 血條**不伸進頭像底下**（2026-12-01 實機回饋：原本從 x 28 起、前 9% 的填充藏在頭像後面，殘血時看起來是空的；
--   滑鼠框照血條範圍畫，還會從頭像上劃過去）。條的左緣 ＝ 頭像 ＋ 白圈 ＋ 2（滑鼠框／光暈的粗細往外長，要留縫）。
-- 頭像側同斜切：玩家／寵物／隊伍在左、目標／專注／首領在右（TARGET_SIDE；圓形左右對稱，形狀不用鏡像）。
--   大框 220 × 46：頭像 46；血條 x 50（46 ＋ 白圈 2 ＋ 2）y 21..35、寬 170 到框右緣；
--     能量條 x 50 y 38..42、寬 150；名字 x 52 y 2..19（13 號），寬到 216（目標側靠右對齊到 168）
--   窄框 150 × 32：頭像 32；名字 x 38 y 0..12；血條 x 36（32 ＋ 1.5 ＋ 2 ＝ 35.5 取 36）y 14..25、寬 114；能量條 x 36 y 27..30、寬 100
--   隊伍 160 × 32：同窄框、寬 160（血條 124、能量條 110）；職責 12 見方放名字前面
-- 百分比在血條裡的遠端、目前血量（大框）在近端，兩個都讓開圓頭（x ＝ 條高 ÷ 2 ＝ 半徑，目前血量再 ＋ 1）。
-- 白圈外擴 2（窄框 1.5）凸出框頂框底：增益列在框下方 4 起，碰不到。
-- 圓形頭像不進視覺框體（光暈只框兩條）。團標：名字那一行在條上方 ⇒ 不放條欄正中，改跨在頭像右上
-- （x ＝ 46 − 18 ＝ 28 ⇒ 28..48，跟施法條的左緣 50 留 2；目標側 172..192，施法條到 170、觀察鈕從 200 起）。
-- 施法條（2026-12-01 使用者指定，Styles.RoundCastbar）：兩端圓頭，浮在名字那一行**上方**、跟條那一欄等寬，不蓋血條：
--   大框：x 50..220（目標側 0..170，左端再讓開左上角的隊長／狀態圖示 ⇒ 23..170，Styles.ClearCorners）、高 13、下緣離框頂 3 ⇒ y ＝ 3 ＋ 13 ＝ 16
--     （頭像白圈凸出框頂 2，但白圈右緣 46 ＋ 2 ＝ 48 ＜ 50，水平上就讓開了）
--     ⇒ 框上方的減益列讓到施法條之上：y ＝ 16 ＋ 4 ＝ 20；目標的左緣本來就 ＝ 施法條左緣 0
--   專注：x 0..114、高 11、下緣離框頂 2 ⇒ y 13（取代 FocusCastbar 的整框寬細條；專注的光環都在框下方）
--   寵物：上方是寵物的目標 ⇒ 只蓋名字那一行（x 36..150、y 0..12），血條照樣看得到
--   隊伍：上方是減益列 ⇒ 只蓋名字那一行、讓開最前面的職責圖示（x 52..160、y 0..12）
--   首領：BossFix 搬到框下方（形狀與圓形圖示照留）
-- 施法條帶柔和陰影（同血條）；只蓋名字行的那兩種不帶：陰影往下拖 8，會壓暗底下的血條。
------------------------------------------------------------
local function PillPortrait(els, x, size, ringW)
    if els.portrait then
        -- 層級 3（同其他樣式）：條不伸進頭像底下，不必壓在血條上；白圈與陰影畫在頭像自己的框上（Elements/Portrait.lua）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "white", ringWidth = ringW, shadow = "soft", border = false,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function PillBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    Put(u.frame, { w = W, h = H })
    PillPortrait(els, X(0, H), H, narrow and 1.5 or 2)
    local hx, hTop, HP = narrow and 36 or 50, narrow and 14 or 21, narrow and 11 or 14
    local bw = W - hx                                           -- 170／114
    local mx, mTop, MP, mw = narrow and 36 or 50, narrow and 27 or 38, narrow and 3 or 4, narrow and 100 or 150
    local nx, nTop, NH = mx + 2, narrow and 0 or 2, narrow and 12 or 17     -- 名字 52／38
    local nameW = W - nx - (narrow and 2 or 4)                  -- 164（到 216）／110
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and HP / 2 or -HP / 2, y = 0, w = bw, h = HP,
                 size = narrow and 9.5 or 11, justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -(HP / 2 + 1) or (HP / 2 + 1), y = 0, w = bw, h = HP,
                                     size = 9.5, justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = X(hx, bw), y = -hTop, w = bw, h = HP, barAlpha = 1,
                     shape = "pill", shadow = "soft", texts = hpTexts })
    -- 能量條層級墊到 2（它底下的襯底子框在 1，Core/Shapes.lua 的 ApplyBar）
    Put(els.mpbar, { x = X(mx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill" })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(nx, nameW), y = -nTop, w = nameW, h = NH,
                 size = narrow and 10.5 or 13, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(hx, bw), -hTop, bw, HP, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H, { cx = X(mx, W - mx), cw = W - mx, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(H - 18, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 施法條：兩端圓頭、名字那一行上方（寵物只蓋名字行），數字見上面檔頭
    if els.castbar then
        if unitKey == "pet" then
            Styles.RoundCastbar(els.castbar, X(hx, bw), -nTop, bw, NH, right, true)
        else
            -- 跨在框頂角落的隊長／狀態圖示：條的那一端往內縮（Styles.ClearCorners；目標的條原本從 0 起、疊在它們上面 ⇒ 23..170）。
            -- 圓頭的 1px 襯底左右外擴 1（Media.BorderInset，版面單位當 1）；柔和陰影是淡的，不算
            local ch, cg = narrow and 11 or 13, narrow and 2 or 3
            local x1, x2 = Styles.ClearCorners(els, X(hx, bw), X(hx, bw) + bw, cg - 1, cg + ch + 1, 1, 0)
            Styles.RoundCastbar(els.castbar, x1, cg + ch, x2 - x1, ch, right, narrow)
            els.castbar.shadow = "soft"
        end
    end
    if not narrow then
        Aura(els, "debuffs", { y = 3 + 13 + 4 })
    end
end

local function PillParty(u)
    local els = u.elements
    local W, H = P_W, 32
    PillPortrait(els, 0, H, 1.5)
    local hx, hTop, HP = 36, 14, 11                             -- 32 ＋ 白圈 1.5 ＋ 2 ＝ 35.5 取 36（同窄框，不伸進頭像）
    local bw = W - hx                                           -- 124
    local mx, mTop, MP, mw = 36, 27, 3, 110
    Put(u.frame, { w = W, h = H })
    Put(els.hpbar, { x = hx, y = -hTop, w = bw, h = HP, barAlpha = 1, shape = "pill", shadow = "soft",
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -HP / 2, y = 0, w = bw, h = HP, size = 9.5,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill" })
    -- 職責 12 見方在名字那一行最前面 (38, 0)；名字 38 ＋ 14 ＝ 52 起、寬到 158
    els.texts = {
        TextDef{ pattern = "[name]", x = mx + 16, y = 0, w = W - (mx + 16) - 2, h = 12, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, bw, HP, 10),
    }
    Icon(els, "role", mx + 2, 0, 12)
    -- 隊長與團標收進頭像的兩個角
    PartyTail(u, H, { cx = mx, cw = W - mx, cy = 0, ch = mTop + MP, inPortrait = H })
    -- 施法條：兩端圓頭、只蓋名字那一行（框上方是減益列），讓開職責圖示 ⇒ x 52..160、y 0..12
    if els.castbar then
        Styles.RoundCastbar(els.castbar, mx + 16, 0, W - (mx + 16), 12, false, true)
    end
end

-- 顏色表每次給新的一份：樣式建出來的表會整張寫進存檔，共用常數的話玩家在設定頁改色會改到常數本身
local function Col(c) return { r = c.r, g = c.g, b = c.b, a = c.a or 1 } end

------------------------------------------------------------
-- 像素（pixel）
--
-- 整個框是一塊像素面板（frame.panel ＋ panelStyle "pixel"，Core/Shapes.lua 的 PixelFrame：純色拼的缺角黑框、
-- 深紫內填（alpha 0.92）、上左亮下右暗的斜面，粗細 panelPixel），頭像外面同一款像素框（ring "pixel"，外擴 ringWidth ＝ 面板的 p），
-- 血條與能量條切成一格一格（shape "segments"，一張 REPEAT 遮罩，格距透出面板），大框血條前面一顆像素愛心（frame.decor，tex heart）。
-- 頭像是方形 ⇒ 照單位預設的 3D／2D（不強制 2D）。像素化頭像做不到（2D 頭像是引擎畫的，執行期不能降解析度），不做。
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：矩形 x' ＝ W − x − w，文字對齊左右互換（near／far）。
-- 下面的區間寫成「y 往下為正」，元件座標是負的。
--   大框 220 × 48（p 2）：頭像 x 6..42 y 6..42（像素框外擴到 4..44：面板的黑框 0..2、斜面 2..4，頭像框從斜面內緣起、不重疊；
--     2026-12-01 實機：原本頭像在 4..44、框外擴到 2..46 壓在面板斜面上，缺角露出面板的亮線）
--     名字行 y 5..18（離面板頂 5 − 2 ＝ 3）x 50 起；百分比在名字行的遠端、右緣 214 ＝ 血條右緣，金黃
--     愛心 x 50..59 y 23..31（9 × 8 ＝ shape-heart.png 連透明邊 9 × 8 格），中線 27 ＝ 血條中線 (22 ＋ 32) ÷ 2
--     血條 x 61..214 y 22..32（10 格）、能量條 x 61..214 y 35..40（10 格）；能量條底離面板黑框內緣 46 − 40 ＝ 6
--     分格節距 153 ÷ (10 − 1/8) ＝ 15.49、格距 1.94（Core/Shapes.lua 的 SegPitch）。目前血量不放（格子裡放不下）
--   窄框 150 × 32（p 1.5）：頭像 x 4.5..27.5 y 4.5..27.5（3p 起、邊長 H − 6p，同大框的道理）；名字行 y 3..14 x 33 起；血條 x 33..144 y 17..24（8 格）、
--     能量條 y 26..29（8 格）；沒有愛心。節距 111 ÷ 7.875 ＝ 14.1
--   隊伍 160 × 32：同窄框、條寬 121（33..154）；職責 12 見方在名字前面
-- 名字寬讓出遠端的「100%」：大框 11 號約 38 ＋ 留 6 ＝ 44、窄框 9.5 號約 28 ＋ 留 6 ＝ 34（同水墨）。
-- 面板 ⇒ 視覺框體收整個框架矩形（Core/UnitFrame.lua 的 BodyBounds，同面板樣式）；每一塊都在框裡 ⇒ 光環列、格距、錨定都不用讓。
-- 層級：面板 0 ＜ 血條、能量條 2 ＜ 頭像 3（像素框 4）、愛心 3。血條拿掉獨立底色框（bgLevel）：底色框跟填充同層 2 的話
--   前後不保證、會蓋掉填充（Elements/Health.lua 的說明）⇒ 底色放回 clip 裡。
-- 團標：名字行在條上方 ⇒ 不放條欄正中（會壓到名字，技能 miliui-uf-style-workflow 的 2.7），改跨在頭像右上角（同膠囊）：
--   x ＝ 4 ＋ 40 − 15 ＝ 29 ⇒ 29..49，名字從 50 起（目標側 171..191，名字到 170、觀察鈕從 200 起）。
------------------------------------------------------------
local PIXEL_PCT   = { r = 1, g = 0.87, b = 0.35, a = 1 }      -- 百分比的金黃
local PIXEL_HEART = { r = 0.92, g = 0.2, b = 0.24, a = 1 }
local PIXEL_ALPHA = 0.92

-- 方形頭像、黑底、像素框外擴 p；不畫 1px 邊（外框就是像素框）。mode 不動（照單位預設）。
-- 層級明寫 3：首領框預設的頭像在 0，跟面板同層的話前後不保證（面板會蓋掉頭像）
local function PixelPortrait(els, x, y, size, p)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = y, w = size, h = size, shape = "square", level = 3,
                            ring = "pixel", ringWidth = p, border = false, bg = { r = 0, g = 0, b = 0, a = 1 },
                            -- 圖往內縮一格（p）：像素框外擴 p 是黑框、往內一格是斜面亮線（Shapes.PixelFrame），
                            -- 不縮的話亮線落在頭像圖上被蓋掉（3D 模型會畫在同框的貼圖上面；2026-12-01 實機回報上、左兩條不見）
                            inset = p })
    end
end

-- 兩條（分格、層級 2）＋百分比（名字行的遠端，掛在血條文字上、y 為正）。bx／bw ＝ 條的 x 與寬（已鏡像）
local function PixelBars(els, bx, bw, hTop, HP, mTop, MP, segs, ny, T, size, far)
    Put(els.hpbar, { x = bx, y = -hTop, w = bw, h = HP, barAlpha = 1, level = 2, shape = "segments", segments = segs,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = 0, y = hTop - ny, w = bw, h = T, size = size,
                                  justifyH = far, justifyV = "MIDDLE", color = Col(PIXEL_PCT) },
                     } })
    -- 拿掉獨立底色框要寫 false、不能寫 nil：預設值的血條帶 bgLevel 2，存檔載入時 MergeDefaults 只補 nil 的鍵 ⇒
    -- 寫 nil 的話 /reload 之後 2 又被補回來，底色框跟填充同層 2、前後不保證（2026-12-01 實機：隊伍框血條整條看不到填充）。
    -- 讀的地方都是 `if edb.bgLevel` 或 tonumber，false 等於沒設
    els.hpbar.bgLevel = false
    Put(els.mpbar, { x = bx, y = -mTop, w = bw, h = MP, texts = {}, level = 2, shape = "segments", segments = segs })
end

local function PixelBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H, p = narrow and 150 or 220, narrow and 32 or 48, narrow and 1.5 or 2
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    -- 頭像的 x（＝ y）與邊長：面板黑框 p ＋ 斜面 p ＋ 頭像自己的像素框 p ⇒ 3p 起；上下各讓 3p ⇒ 邊長 H − 6p（36／23）
    local PX, PS = 3 * p, H - 6 * p
    local bx, bw = narrow and 33 or 61, narrow and 111 or 153      -- 兩條：右緣 144／214
    local nx = narrow and 33 or 50                                 -- 名字行的左緣（大框對齊愛心那一欄）
    local ny, T = narrow and 3 or 5, narrow and 11 or 13           -- 名字行的 y 與高
    local hTop, HP = narrow and 17 or 22, narrow and 7 or 10
    local mTop, MP = narrow and 26 or 35, narrow and 3 or 5
    local size = narrow and 9.5 or 11
    local nw = bx + bw - (narrow and 34 or 44) - nx                -- 名字寬：120／77
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "pixel", panelPixel = p, panelAlpha = PIXEL_ALPHA })
    PixelPortrait(els, X(PX, PS), -PX, PS, p)
    PixelBars(els, X(bx, bw), bw, hTop, HP, mTop, MP, narrow and 8 or 10, ny, T, size, far)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(nx, nw), y = -ny, w = nw, h = T, size = size,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(bx, bw), -hTop, bw, HP, narrow and 9 or 10),
    }
    if not narrow then
        -- 愛心：x 50..59 y 23..31，跟血條（61 起）空 2
        u.frame.decor = { { x = X(50, 9), y = -23, w = 9, h = 8, tex = "heart", color = Col(PIXEL_HEART), level = 3 } }
    end
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 50..214 y 4..42（計畫給的 cx 50、cw 164、cy 4、ch 38）；
    -- 窄框（寵物）x 33..144 y 3..29（名字行頂到能量條底）。專注走 FocusCastbar（浮在框上方）。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）
    local cy, ch = narrow and ny or 2 * p, narrow and (mTop + MP - ny) or 38     -- 大框照面板內緣（黑框＋斜面 ＝ 2p ＝ 4）、不跟頭像
    BigTail(u, unitKey, W, H, { cx = X(nx, bx + bw - nx), cw = bx + bw - nx, cy = -cy, ch = ch,
                                rtx = X(PX + PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

local function PixelParty(u)
    local els = u.elements
    local W, H, p = P_W, 32, 1.5
    local PX, PS = 3 * p, H - 6 * p                                 -- 4.5、23（同 PixelBig）
    local bx, bw = 33, 121                                         -- 右緣 154
    local ny, T, hTop, HP, mTop, MP = 3, 11, 17, 7, 26, 3
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "pixel", panelPixel = p, panelAlpha = PIXEL_ALPHA })
    PixelPortrait(els, PX, -PX, PS, p)
    PixelBars(els, bx, bw, hTop, HP, mTop, MP, 8, ny, T, 9.5, "RIGHT")
    -- 職責 12 見方在名字行最前面 (33, 2.5..14.5)；名字 33 ＋ 14 ＝ 47 起、寬 154 − 34 − 47 ＝ 73
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -ny, w = bx + bw - 34 - (bx + 14), h = T, size = 9.5,
                 justifyV = "MIDDLE" },
        StatusText("party", bx, -hTop, bw, HP, 9),
    }
    Icon(els, "role", bx, -(ny + (T - 12) / 2), 12)
    -- 施法條蓋住名字行＋兩條（3..29）；團標收進頭像右下角內側（inPortrait 照頭像右下角 4 ＋ 24 ＝ 28 擺：13..27）
    PartyTail(u, H, { cx = bx, cw = bw, cy = -ny, ch = mTop + MP - ny, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；像素的頭像在 (4.5, 4.5) ⇒ 挪進頭像左上角內側 (5.5, 5.5)
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

------------------------------------------------------------
-- 新粗獷（brutal）
--
-- 平面色塊＋黑色粗框＋往右下的黑色硬陰影（Core/Shapes.lua：條與頭像的 outline／shadow "hard"，文字底板的 boxStyle
-- "brutal"／"brutalDark"）。頭像是黃底方塊、模型往內縮（inset）露出一圈黃，可以 3D。名字裝在白底黑字的名牌裡，
-- 大框的百分比是一顆黑底白字的牌子。硬陰影一律往右下（光源在左上），鏡像的框也一樣。
-- 頭像側同像素：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）。區間寫成「y 往下為正」。
--   大框 220 × 46：頭像 x 0..44 y 0..44（黃底、內縮 3、外框 1.6、陰影 4）
--     名牌 x 53..157 y 0..17（12 號黑字、flags ""）；百分比牌 x 174..216 y 0..17（12 號白字、置中）
--     血條 x 53..216 y 22..36（外框 1.6、陰影 3），目前血量在條裡 x 5、9.5 號
--     能量條 x 53..186 y 39..44（外框 1.2、陰影 2，層級 2）
--   窄框 150 × 32：頭像 30（內縮 2、外框 1.2、陰影 3）；名牌 x 38 y 0..13、9.5 號；百分比（一般文字、描邊）在名牌那一行的
--     遠端、右緣 144、10 號；血條 x 38..144 y 17..27（外框 1.2、陰影 2）；能量條 x 38..128 y 29..32（外框 1、陰影 1.5）
--   隊伍 160 × 34：同窄框、寬 160（血條 116、能量條 100）；職責 12 見方放名牌右邊（左邊會撞頭像）
-- 凸出框外的東西（外輪廓 ＝ 元件每邊外擴外框，陰影 ＝ 外輪廓往右下偏）：
--   大框頭像底 44 ＋ 1.6 ＋ 4 ＝ 49.6、右緣 ＋5.6；能量條底 44 ＋ 1.2 ＋ 2 ＝ 47.2；名牌與頭像的外框凸出框頂 1.5／1.6
--   ⇒ 目標框底下的增益列往下讓 2（−(H ＋ 6) ＝ −52，跟頭像影子留 2.4）；框上方的減益列（y 4）不用讓；
--     「某某的目標」往外推（SHAPE_ANCHOR.brutal）
--   窄框頭像底 30 ＋ 1.2 ＋ 3 ＝ 34.2、能量條底 32 ＋ 1 ＋ 1.5 ＝ 34.5（凸出框底 2.5）、名牌外框凸出框頂 1.5
--   ⇒ 專注框底下的兩排光環往下讓 3、寵物框上方的減益往上讓 2
-- 血條的硬陰影往下 3 會伸到能量條頂上（36 ＋ 1.6 ＋ 3 ＝ 40.6 ＞ 能量條外框頂 37.8）⇒ 要墊在能量條底下：
--   血條帶 bgLevel 2 ⇒ 襯底子框在 1（Core/Shapes.lua 的 ApplyBar：最底層 − 1）＜ 能量條 2。
--   不帶的話專注（血條 5）與首領（4）的襯底子框在 4／3，影子會蓋掉能量條上面那 1.6。
-- 名牌的陰影底 17 ＋ 1.5 ＋ 3 ＝ 21.5 ＜ 血條 22（窄框 13 ＋ 4.5 ＝ 17.5，壓到血條頂 0.5，在血條外框上、看不太出來）。
-- 視覺框體（BodyBounds）：兩條各自外擴外框（光暈貼在黑框外面）；頭像跟條隔 9、名牌在條上方，都不收（同斜切）。
-- 團標跨在頭像右上角（同像素）：x ＝ 44 − 15 ＝ 29 ⇒ 29..49（窄框 15..35），名牌從 53（38）起。
------------------------------------------------------------
local BRUTAL_BG    = { r = 1, g = 0.84, b = 0, a = 1 }        -- 頭像底（內縮露出來的那圈）
local BRUTAL_BLACK = { r = 0, g = 0, b = 0, a = 1 }
local BRUTAL_WHITE = { r = 1, g = 1, b = 1, a = 1 }

local function BrutalPortrait(els, x, size, inset, outline, offset)
    if els.portrait then
        -- 外框全靠 outline（border ＝ false：不畫 1px 邊，也不進視覺框體）。mode 不動（方形可以 3D）。
        -- 層級明寫 3（首領框預設 0，同像素）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, shape = "square", ring = "none", level = 3,
                            border = false, bg = Col(BRUTAL_BG), inset = inset, outline = outline,
                            shadow = "hard", shadowOffset = offset })
    end
end

-- 名牌：白底黑字、粗框＋硬陰影（Elements/Texts.lua 的 boxStyle "brutal"）
local function BrutalPlate(pattern, x, w, h, size, justifyH)
    return TextDef{ pattern = pattern, x = x, y = 0, w = w, h = h, size = size, justifyH = justifyH, justifyV = "MIDDLE",
                    color = Col(BRUTAL_BLACK), flags = "", box = true, boxStyle = "brutal" }
end

local function BrutalBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PS = narrow and 30 or 44
    local bx = narrow and 38 or 53                                  -- 名牌與兩條的左緣：頭像 ＋ 8／9
    -- 窄框名牌寬：計畫寫 80，但百分比（10 號「100%」約 26）放在同一行右端（右緣 144）時，名牌 38..118 的
    -- 粗框＋陰影伸到 122.5 ⇒ 只剩 21.5、滿血會疊上去。改 74：38 ＋ 74 ＋ 1.5 ＋ 3 ＝ 116.5，留 27.5 給百分比
    local NH, NW = narrow and 13 or 17, narrow and 74 or 104
    local hTop, HP, hw = narrow and 17 or 22, narrow and 10 or 14, narrow and 106 or 163
    local mTop, MP, mw = narrow and 29 or 39, narrow and 3 or 5, narrow and 90 or 133
    Put(u.frame, { w = W, h = H })
    BrutalPortrait(els, X(0, PS), PS, narrow and 2 or 3, narrow and 1.2 or 1.6, narrow and 3 or 4)
    local hpTexts
    if narrow then
        -- 百分比：名牌那一行的遠端（相對血條頂往上 17、高 13），右緣 ＝ 血條右緣
        hpTexts = { TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = NH, size = 10,
                             justifyH = far, justifyV = "MIDDLE" } }
    else
        hpTexts = { TextDef{ pattern = "[curhp]", x = right and -5 or 5, y = 0, w = hw, h = HP, size = 9.5,
                             justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) } }
    end
    Put(els.hpbar, { x = X(bx, hw), y = -hTop, w = hw, h = HP, barAlpha = 1, bgLevel = 2,
                     outline = narrow and 1.2 or 1.6, shadow = "hard", shadowOffset = narrow and 2 or 3, texts = hpTexts })
    Put(els.mpbar, { x = X(bx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = narrow and 1 or 1.2, shadow = "hard", shadowOffset = narrow and 1.5 or 2 })
    els.texts = {
        BrutalPlate(NameOf(unitKey), X(bx, NW), NW, NH, narrow and 9.5 or 12, near),
        StatusText(unitKey, X(bx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    if not narrow then
        -- 百分比牌：x 174..216（跟名牌的陰影 161.5 空 12.5），黑底白字、數字置中不內縮（同小籤：內縮 3 會截成「1…」）
        tinsert(els.texts, 2, TextDef{ pattern = "[perchp]%", x = X(174, 42), y = 0, w = 42, h = NH, size = 12,
                                       justifyH = "CENTER", justifyV = "MIDDLE", color = Col(BRUTAL_WHITE),
                                       box = true, boxStyle = "brutalDark", boxPad = 0 })
    end
    -- 施法條蓋住名牌＋兩條、不蓋頭像：大框 x 53..216 y 0..44、窄框（寵物）x 38..144 y 0..32；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡）
    BigTail(u, unitKey, W, H, { cx = X(bx, hw), cw = hw, cy = 0, ch = narrow and 32 or 44,
                                rtx = X(PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    if unitKey == "target" then
        -- 頭像的影子底 49.6 ⇒ 增益列從 −(46 ＋ 4) 讓到 −(46 ＋ 6) ＝ −52
        Aura(els, "buffs", { y = -(H + 6) })
    elseif unitKey == "focus" then
        -- 能量條的影子底 34.5、頭像 34.2（凸出框底 2.5）⇒ 兩排都比 BigTail 的 −(H ＋ 1) 再往下 3
        Aura(els, "debuffs", { y = -(H + 4) })
        Aura(els, "buffs",   { y = -(H + 4) - 19 - 1 })
    elseif unitKey == "pet" then
        -- 名牌與頭像的粗框凸出框頂 1.5 ⇒ 減益列從 1 讓到 3（頂 3 ＋ 19 ＝ 22；寵物的目標同時往上抬到 25，見 SHAPE_ANCHOR）
        Aura(els, "debuffs", { y = 3 })
    end
end

local function BrutalParty(u)
    local els = u.elements
    local W, H, PS = P_W, 34, 30
    -- 名牌寬：計畫寫 80，但職責（12）要放名牌右邊、百分比又在同一行右端（右緣 154、「100%」約 26）：
    -- 38 ＋ 80 ＋ 4.5（粗框＋陰影）＋ 職責 14 ＝ 136.5 ⇒ 只剩 17.5 放百分比，滿血會疊。改 66：
    --   名牌 38..104（陰影到 108.5）、職責 110..122、百分比從 154 往左到約 128
    local bx, NH, NW = 38, 13, 66
    local hTop, HP, hw = 17, 10, 116
    local mTop, MP, mw = 29, 3, 100
    Put(u.frame, { w = W, h = H })
    BrutalPortrait(els, 0, PS, 2, 1.2, 3)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, bgLevel = 2,
                     outline = 1.2, shadow = "hard", shadowOffset = 2,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = NH, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = 1, shadow = "hard", shadowOffset = 1.5 })
    els.texts = {
        BrutalPlate("[name]", bx, NW, NH, 9.5, "LEFT"),
        StatusText("party", bx, -hTop, hw, HP, 10),
    }
    -- 職責 12 見方：名牌右邊、讓開粗框＋陰影 4.5 再留 1.5 ⇒ 38 ＋ 66 ＋ 6 ＝ 110；垂直置中 (13 − 12) ÷ 2 ＝ 0.5
    Icon(els, "role", bx + NW + 6, -(NH - 12) / 2, 12)
    -- 施法條蓋住名牌＋兩條（0..32）、不蓋頭像；隊長與團標收進頭像的兩個角（同頭像卡）。
    -- 框高 34 已經包住頭像的影子 34.2、能量條的影子 34.5（差 0.5），增益列在框底往下 4，碰不到
    PartyTail(u, H, { cx = bx, cw = hw, cy = 0, ch = mTop + MP, inPortrait = PS })
end

------------------------------------------------------------
-- 霓虹（neon）
--
-- 整個框是一塊霓虹面板（frame.panel ＋ panelStyle "neon"，Core/Shapes.lua 的 NeonPanel）：兩個角切 45° 的深色內填（alpha 0.8）、
-- 掃描線、單位色的外框（外擴 1 實體像素）、框外一圈單位色光暈（寬 4、alpha 0.55，不呼吸）。方形頭像外框 1、單位色
-- （outlineColor "unit"，可以 3D），頭像兩個對角各一個白色 L 括號（frame.decor），血條十格刻度＋尾端亮點（spark）。
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：矩形 x' ＝ W − x − w、文字對齊左右互換（near／far），
-- 面板的切角跟著鏡像（panelFlip：頭像在右 ⇒ 切右上＋左下，切角永遠在頭像那一側的上角）。區間寫成「y 往下為正」。
--   大框 220 × 48（切角 8）：頭像 x 5..43 y 5..43（外框 1 ⇒ 4..44；外框的左上角 (4, 4) 剛好落在面板的切邊 x ＋ y ＝ 8 上）
--     L 括號（白 0.9、層級 4、各兩條 6 × 1 與 1 × 6）：左上外角 (3, 3)、右下外角 (45, 45) 往內畫（貼著頭像外框外面一格）
--     名字 x 49 y 3..17（11 號）；百分比 15 號在名字行的遠端、右緣 214（離框 6）
--     血條 x 49..213 y 22..31（高 9、十格、亮點），目前血量在條裡近端、內距 3、8 號；能量條 x 49..213 y 35..39（高 4）
--   窄框 150 × 32（切角 6、內距 4）：頭像 x 4..28 y 4..28；名字 x 33 y 2..13（9.5 號）；百分比 10 號在名字行遠端、右緣 144
--     （＝ 血條右緣，同大框「離框 6」）；血條 x 33..144 y 16..23（高 7、十格、亮點）；能量條 y 26..29（高 3）
--   隊伍 160 × 32：同窄框、條寬 121（33..154）；職責 12 見方在名字前面
-- 計畫沒寫、這裡定的：
--   * 百分比的文字框高 18（y 1..19，中線 10 ＝ 名字行 3..17 的中線）：15 號字放進 14 高的框，字形比框高會被截掉
--   * 窄框／隊伍也畫 L 括號：頭像外框 3..29 ⇒ 外角 (2, 2)、(30, 30)，臂長照頭像比例 6 × 24 ÷ 38 ≈ 3.8 取 4
-- 面板 ⇒ 視覺框體收整個框架矩形（同面板樣式；外框外擴的那 1 實體像素在框體外，滑鼠框的細線剛好疊在外框上）。
-- 層級：面板 0 ＜ 血條、能量條 2（底色放回 clip，同像素）＜ 頭像 3 ＜ 括號 4。
-- 光暈凸出框外 4 ＋ 外框 1 實體像素 ≈ 5（SKILL 2.4）：
--   * 貼著框（只隔 1）的光環列往外讓 Neon.AURA_PUSH ＝ 4：專注框下方兩排（−(H ＋ 1) ⇒ −(H ＋ 5)）、寵物框上方的減益（1 ⇒ 5，
--     寵物的目標跟著往上抬 3，見 SHAPE_ANCHOR）；「某某的目標」同理（MiniBuild）。隔 4 的（目標的增益、隊伍、首領的減益）
--     只壓到光暈最外面那一格（alpha 剩幾 %），不動
--   * 「某某的目標」往外推 8（SHAPE_ANCHOR.neon）
-- 團標：名字行在條上方 ⇒ 跨在頭像右上角（同像素）：x ＝ 5 ＋ 38 − 15 ＝ 28 ⇒ 28..48，名字從 49 起（目標側 172..192，觀察鈕從 200 起）。
------------------------------------------------------------
-- 霓虹、紋章的常數與函式都收進一張表（Neon／Herald），不開新的檔案層 local（拆檔前樣式檔貼著 Lua 200 個 local 的上限才這樣收；跨檔也只要傳這一張表）
local Neon = {
    AURA_PUSH = 4,                                  -- 貼著框的光環列往外讓多少（光暈 4 ＋ 外框 1 實體像素 − 原本的 1）
    BRACKET = { r = 1, g = 1, b = 1, a = 0.9 },     -- L 括號
}

-- 頭像兩個對角的 L 括號（左上、右下；鏡像後是右上、左下）：x1／y1 ＝ 左上外角、x2／y2 ＝ 右下外角（y 往下為正）、arm ＝ 臂長、粗 1
function Neon.Brackets(X, x1, y1, x2, y2, arm)
    local function D(x, y, w, h)
        return { x = X(x, w), y = -y, w = w, h = h, color = Col(Neon.BRACKET), level = 4 }
    end
    return {
        D(x1, y1, arm, 1), D(x1, y1, 1, arm),                        -- 左上：橫、直
        D(x2 - arm, y2 - 1, arm, 1), D(x2 - 1, y2 - arm, 1, arm),    -- 右下：橫、直
    }
end

-- 方形頭像、黑底、外框 1 單位色；不畫 1px 邊（外框是襯底）。mode 不動（方形可以 3D）。層級明寫 3（首領框預設 0，同像素）
function Neon.Portrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = y, w = size, h = size, shape = "square", ring = "none", level = 3,
                            border = false, bg = { r = 0, g = 0, b = 0, a = 1 }, outline = 1, outlineColor = "unit" })
    end
end

-- 兩條（層級 2、血條十格＋亮點）＋百分比（名字行的遠端，掛在血條文字上、y 為正）
function Neon.Bars(els, bx, bw, hTop, HP, mTop, MP, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = bw, h = HP, barAlpha = 1, level = 2, ticks = 10, spark = true, texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars
    Put(els.mpbar, { x = bx, y = -mTop, w = bw, h = MP, texts = {}, level = 2 })
end

function Neon.Big(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 48
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PX, PS = narrow and 4 or 5, narrow and 24 or 38           -- 頭像的 x（＝ y）與邊長
    local bx, bw = narrow and 33 or 49, narrow and 111 or 164       -- 兩條：右緣 144／213
    local ny, T = narrow and 2 or 3, narrow and 11 or 14            -- 名字行的 y 與高
    local hTop, HP = narrow and 16 or 22, narrow and 7 or 9
    local mTop, MP = narrow and 26 or 35, narrow and 3 or 4
    -- 百分比的右緣（框座標）：大框 220 − 6 ＝ 214（比血條右緣 213 多 1）、窄框 150 − 6 ＝ 144（＝ 血條右緣）⇒ 相對血條往遠端推 px
    local px = narrow and 0 or 1
    -- 百分比字寬（「100%」）＋ 跟名字留 6：大框 15 號約 36 ＋ 6 ＝ 42、窄框 10 號約 26 ＋ 6 ＝ 32
    local nw = (bx + bw + px) - (narrow and 32 or 42) - bx           -- 名字寬：123／79
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "neon", panelChamfer = narrow and 6 or 8,
                   panelAlpha = 0.8, panelFlip = right })
    Neon.Portrait(els, X(PX, PS), -PX, PS)
    -- 百分比：大框 15 號，文字框 y 1..19（高 18、中線 10 ＝ 名字行中線）；窄框 10 號、就用名字行 2..13
    local pTop, pH = narrow and ny or 1, narrow and T or 18
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and -px or px, y = hTop - pTop, w = bw, h = pH,
                 size = narrow and 10 or 15, justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量在條裡近端、內距 3、8 號
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -3 or 3, y = 0, w = bw, h = HP, size = 8,
                                     justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) })
    end
    Neon.Bars(els, X(bx, bw), bw, hTop, HP, mTop, MP, hpTexts)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(bx, nw), y = -ny, w = nw, h = T, size = narrow and 9.5 or 11,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(bx, bw), -hTop, bw, HP, 9),
    }
    -- L 括號：頭像外框（每邊外擴 1）再外面一格
    local o1, o2 = PX - 2, PX + PS + 2                              -- 大框 3／45、窄框 2／30
    u.frame.decor = Neon.Brackets(X, o1, o1, o2, o2, narrow and 4 or 6)
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 49..213 y 3..39、窄框（寵物）x 33..144 y 2..29；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）
    BigTail(u, unitKey, W, H, { cx = X(bx, bw), cw = bw, cy = -ny, ch = mTop + MP - ny,
                                rtx = X(PX + PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 光暈讓位（見上面）：貼著框只隔 1 的光環列往外讓 4
    if unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 1 + Neon.AURA_PUSH) })
        Aura(els, "buffs",   { y = -(H + 1 + Neon.AURA_PUSH) - 19 - 1 })
    elseif unitKey == "pet" then
        Aura(els, "debuffs", { y = 1 + Neon.AURA_PUSH })
    end
end

function Neon.Party(u)
    local els = u.elements
    local W, H = P_W, 32
    local PX, PS = 4, 24
    local bx, bw = 33, 121                                          -- 右緣 154
    local ny, T, hTop, HP, mTop, MP = 2, 11, 16, 7, 26, 3
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "neon", panelChamfer = 6, panelAlpha = 0.8, panelFlip = false })
    Neon.Portrait(els, PX, -PX, PS)
    -- 百分比在名字行的遠端、右緣 154（＝ 血條右緣）
    Neon.Bars(els, bx, bw, hTop, HP, mTop, MP, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - ny, w = bw, h = T, size = 10,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在名字行最前面 (33, 1.5..13.5)；名字 33 ＋ 14 ＝ 47 起、寬讓出遠端的「100%」：154 − 32 − 47 ＝ 75
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -ny, w = bx + bw - 32 - (bx + 14), h = T, size = 9.5,
                 justifyV = "MIDDLE" },
        StatusText("party", bx, -hTop, bw, HP, 9),
    }
    Icon(els, "role", bx, -(ny + (T - 12) / 2), 12)
    u.frame.decor = Neon.Brackets(function(x) return x end, PX - 2, PX - 2, PX + PS + 2, PX + PS + 2, 4)
    -- 施法條蓋住名字行＋兩條（2..29）；團標收進頭像右下角內側（inPortrait 照頭像右下角 4 ＋ 24 ＝ 28 擺：13..27）
    PartyTail(u, H, { cx = bx, cw = bw, cy = -ny, ch = mTop + MP - ny, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；霓虹的頭像在 (4, 4) ⇒ 挪進頭像左上角內側 (5, 5)（同像素）
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

------------------------------------------------------------
-- 紋章（herald）
--
-- 盾形頭像（shape "shield"，Elements/Portrait.lua：一張盾形遮罩、強制 2D）＋金色粗外框（outline、outlineColor 金），
-- 名字裝在單位色的燕尾緞帶裡（文字底板 boxStyle "ribbon"，Elements/Texts.lua：深色的單位色、金色外框），
-- 血條與能量條金色粗外框，血條兩端各一顆金色菱形（frame.decor，tex "diamond"）。百分比淡金字。
-- 金 GOLD (0.84, 0.70, 0.38)、暗金 (0.59, 0.47, 0.24)、淡金字 (0.93, 0.83, 0.55)。
-- 頭像側同霓虹：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE），區間寫成「y 往下為正」。
--   大框 220 × 50：盾 x 0..40 y 0..50（40 × 50 ＝ 0.8，跟 shape-shield.png 128 × 160 同比例、不變形），外框 1.6、層級 3
--     緞帶 x 44 y 3..19（11.5 號、置中、白字）、外框 0.9 金；百分比 x 162..216 y 3..19（框層文字、12 號淡金、靠右）
--     血條 x 46..214 y 24..38（高 14）外框 0.9 金，目前血量在條裡 x 10、9.5 號；能量條 x 54..206 y 41..46（高 5）外框 0.6 暗金、層級 2
--     菱形 13 × 19、中心在血條兩端 (46, 31)、(214, 31) ⇒ 矩形 (39.5, 21.5)、(207.5, 21.5)
--   窄框 150 × 34：盾 27 × 34（27 ÷ 34 ＝ 0.79）；名字不用緞帶 x 33 y 0..12、10 號；百分比在名字行遠端 10 號淡金、右緣 144
--     血條 x 33..144 y 13..24（高 11）外框 0.9 金、菱形 10 × 15（中心 (33, 18.5)、(144, 18.5)）；能量條 x 41..136 y 27..31（高 4）外框 0.6 暗金
--   隊伍 160 × 34：同窄框、條寬 121（33..154、能量條 41..146）；職責 12 見方放名字前面
-- 計畫沒寫或改掉的（理由寫在用到的地方）：
--   * 緞帶寬 150 ⇒ 136：百分比 x 162..216 跟緞帶 44..194 疊在同一行，滿血「100%」12 號約 30 寬、左緣 ≈ 186 會壓進緞帶右端
--     的燕尾（外框到 195.9）。改 136 ⇒ 緞帶到 180、外框到 180 ＋ 2.08 × 0.9 ≈ 181.9，跟「100%」留 4
--   * 菱形層級 5 ⇒ 8：血條自己的疊加層在 ＋1..＋3（吸收盾 5、治療預估與溢盾光暈 6、治療吸收 7，Elements/Health.lua），
--     層級 5 跟吸收盾同層、前後不保證（盾從空的那端長回來，正好蓋在右邊那顆菱形上）。血條層級明寫 4 ⇒ 菱形 4 ＋ 4 ＝ 8
--   * 窄框／隊伍的盾外框 1.2（1.6 × 34 ÷ 50 ≈ 1.09，取新粗獷窄框的 1.2）
--   * 血條拿掉獨立底色框（bgLevel）：底色放回 clip（同像素、霓虹），外框的襯底子框在 血條 − 1 ＝ 3，各單位一致
-- 盾形頭像不進視覺框體（光暈、滑鼠框只框兩條，同斜切）；菱形是畫、不收。
-- 凸出框外（SKILL 2.4）：盾的外框凸出框頂框底 1.6（窄框 1.2）、頭像那一側 1.6；右邊那顆菱形凸出框右緣 0.5（目標側在左）。
--   目標的增益列 −(H ＋ 4) 跟外框留 2.4、減益列 4 留 2.4，不動；專注框下方兩排 −(H ＋ 1) 會壓到盾的外框 0.2 ⇒ 往下 2（−(H ＋ 3)）；
--   寵物框上方的減益 1 同理 ⇒ 3（同新粗獷，頂 3 ＋ 19 ＝ 22 剛好貼著寵物的目標）；「某某的目標」往外推 4（SHAPE_ANCHOR.herald）
-- 團標：名字行在條上方 ⇒ 跨在盾的右上角：x 22..42（緞帶外框從 42.1 起；目標側 178..198，觀察鈕從 200 起）
------------------------------------------------------------
local Herald = {
    GOLD = { r = 0.84, g = 0.70, b = 0.38, a = 1 },
    DARK = { r = 0.59, g = 0.47, b = 0.24, a = 1 },     -- 暗金（能量條的外框）
    PALE = { r = 0.93, g = 0.83, b = 0.55, a = 1 },     -- 淡金字（百分比）
    HP_LEVEL = 4,
}
Herald.GEM_LEVEL = Herald.HP_LEVEL + 4                  -- 菱形：壓在血條所有疊加層（＋1..＋3）之上（理由見上面）

function Herald.Portrait(els, x, w, h, outline)
    if els.portrait then
        -- 一律 2D（盾形遮罩掛不上 PlayerModel，Elements/Portrait.lua 的 Update 看 shape 自己走 2D）；外框全靠 outline（border ＝ false）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = w, h = h, mode = "2d", shape = "shield", ring = "none", level = 3,
                            border = false, outline = outline, outlineColor = Col(Herald.GOLD),
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 } })
    end
end

-- 兩條：血條外框 0.9 金、能量條外框 0.6 暗金（層級 2）
function Herald.Bars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = hx, y = -hTop, w = hw, h = HP, barAlpha = 1, level = Herald.HP_LEVEL,
                     outline = 0.9, outlineColor = Col(Herald.GOLD), texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = 0.6, outlineColor = Col(Herald.DARK) })
end

-- 血條兩端的菱形：中心在 (cx, cy)（y 往下為正），gw × gh
function Herald.Gem(X, cx, cy, gw, gh)
    return { x = X(cx - gw / 2, gw), y = -(cy - gh / 2), w = gw, h = gh, tex = "diamond",
             color = Col(Herald.GOLD), level = Herald.GEM_LEVEL }
end

function Herald.Big(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 34 or 50
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PW = narrow and 27 or 40                                 -- 盾寬（高 ＝ 框高）
    local hx, hTop, HP, hw = narrow and 33 or 46, narrow and 13 or 24, narrow and 11 or 14, narrow and 111 or 168
    local mx, mTop, MP, mw = narrow and 41 or 54, narrow and 27 or 41, narrow and 4 or 5, narrow and 95 or 152
    Put(u.frame, { w = W, h = H })
    Herald.Portrait(els, X(0, PW), PW, H, narrow and 1.2 or 1.6)
    local hpTexts = {}
    if narrow then
        -- 百分比：名字行（y 0..12）的遠端、右緣 144 ＝ 血條右緣（相對血條頂往上 13）
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = 12, size = 10,
                              justifyH = far, justifyV = "MIDDLE", color = Col(Herald.PALE) }
    else
        -- 目前血量在條裡、離近端 10
        hpTexts[1] = TextDef{ pattern = "[curhp]", x = right and -10 or 10, y = 0, w = hw, h = HP, size = 9.5,
                              justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) }
    end
    Herald.Bars(els, X(hx, hw), hTop, HP, hw, X(mx, mw), mTop, MP, mw, hpTexts)
    if narrow then
        -- 名字（不用緞帶）：x 33 y 0..12、寬讓出遠端的「100%」（10 號約 26 ＋ 留 6 ⇒ 32）：144 − 32 − 33 ＝ 79
        local nw = hx + hw - 32 - hx
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(hx, nw), y = 0, w = nw, h = 12, size = 10,
                     justifyH = near, justifyV = "MIDDLE" },
            StatusText(unitKey, X(hx, hw), -hTop, hw, HP, 10),
        }
    else
        -- 緞帶 x 44 y 3..19、寬 136（計畫 150，理由見檔頭）；百分比 x 162..216 y 3..19、12 號淡金、靠遠端
        local rx, rw = 44, 136
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(rx, rw), y = -3, w = rw, h = 16, size = 11.5,
                     justifyH = "CENTER", justifyV = "MIDDLE",
                     box = true, boxStyle = "ribbon", outlineColor = Col(Herald.GOLD), boxOutline = 0.9 },
            TextDef{ pattern = "[perchp]%", x = X(162, 54), y = -3, w = 54, h = 16, size = 12,
                     justifyH = far, justifyV = "MIDDLE", color = Col(Herald.PALE) },
            StatusText(unitKey, X(hx, hw), -hTop, hw, HP, 11),
        }
    end
    -- 菱形：中心在血條兩端、血條的中線上（大框 24 ＋ 14 ÷ 2 ＝ 31、窄框 13 ＋ 11 ÷ 2 ＝ 18.5）
    local gw, gh = narrow and 10 or 13, narrow and 15 or 19
    local cy = hTop + HP / 2
    u.frame.decor = { Herald.Gem(X, hx, cy, gw, gh), Herald.Gem(X, hx + hw, cy, gw, gh) }
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 44..216 y 3..46、窄框（寵物）x 33..144 y 0..31；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在盾的右上角（盾的上半是直邊，同頭像卡：x ＝ 220 − 25 ＋ 5）
    local cx, cw = narrow and hx or 44, narrow and hw or 172
    local cy0, ch = narrow and 0 or 3, narrow and (mTop + MP) or 43
    BigTail(u, unitKey, W, H, { cx = X(cx, cw), cw = cw, cy = -cy0, ch = ch,
                                rtx = X(PW - 18, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 盾的外框凸出框頂框底（見檔頭）：專注框下方兩排往下 2、寵物框上方的減益往上 2
    if unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 3) })
        Aura(els, "buffs",   { y = -(H + 3) - 19 - 1 })
    elseif unitKey == "pet" then
        Aura(els, "debuffs", { y = 3 })
    end
end

function Herald.Party(u)
    local els = u.elements
    local W, H, PW = P_W, 34, 27
    local hx, hTop, HP, hw = 33, 13, 11, 121                       -- 血條 33..154
    local mx, mTop, MP, mw = 41, 27, 4, 105                        -- 能量條 41..146（兩端各內縮 8，同窄框）
    Put(u.frame, { w = W, h = H })
    Herald.Portrait(els, 0, PW, H, 1.2)
    Herald.Bars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = 12, size = 10,
                 justifyH = "RIGHT", justifyV = "MIDDLE", color = Col(Herald.PALE) },
    })
    -- 職責 12 見方在名字行最前面 (33, 0)；名字 33 ＋ 14 ＝ 47 起、寬讓出遠端的「100%」：154 − 32 − 47 ＝ 75
    els.texts = {
        TextDef{ pattern = "[name]", x = hx + 14, y = 0, w = hx + hw - 32 - (hx + 14), h = 12, size = 10,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", hx, 0, 12)
    local cy = hTop + HP / 2                                        -- 18.5
    u.frame.decor = { Herald.Gem(function(x) return x end, hx, cy, 10, 15),
                      Herald.Gem(function(x) return x end, hx + hw, cy, 10, 15) }
    -- 施法條蓋住名字行＋兩條（0..31）、不蓋頭像；隊長收進盾的左上角（上半是直邊）
    PartyTail(u, H, { cx = hx, cw = hw, cy = 0, ch = mTop + MP, inPortrait = PW })
    -- 團標：inPortrait 照方形的右下角擺（12..26），盾的下半往尖收：y 14..28 那段盾寬 ≈ 20.2（v ＝ 28 ÷ 34 處，
    -- shapes.py 的盾形：半寬 0.5·√(1 − t^1.6)、t ＝ (v − 0.55) ÷ 0.45）⇒ 置中 (27 − 14) ÷ 2 ＝ 6.5 才整顆在盾裡
    Icon(els, "raidtarget", (PW - 14) / 2, -14, 14)
end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.SlantBig = SlantBig
Kit.SlantParty = SlantParty
Kit.PillBig = PillBig
Kit.PillParty = PillParty
Kit.Col = Col
Kit.PixelBig = PixelBig
Kit.PixelParty = PixelParty
Kit.BrutalBig = BrutalBig
Kit.BrutalParty = BrutalParty
Kit.Neon = Neon
Kit.Herald = Herald
