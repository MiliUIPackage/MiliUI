------------------------------------------------------------
-- 樣式本體：團隊風格（raid）
--
-- 隊伍框做成團隊框那種方塊：四到五格橫排（含自己那格，STYLE_FORCE 帶 includeSelf／selfFirst），
-- 每格正下方一條「隊伍的目標」（STYLE_ANCHOR）。光環全部收進格子裡：
--   左上 職責＋名字、右上 最多三顆「我放的增益」、中央一排重要減益、左下減傷、底部細能量條。
-- 其他單位（玩家、目標、專注、寵物、首領與「某某的目標」）沒有方塊版本，比照頭像方塊對首領的做法
-- 退到別款排法 —— 一律走精簡條（SlimBig；首領照常再過 BossFix）。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具；builder 掛回 Styles.Kit，由 Core/Styles/Assemble.lua 組進 BUILDERS。
--
-- 隊伍格 92 × 48（座標同 Core/Styles.lua 檔頭：相對框 TOPLEFT、往下為負）：
--   血條  0..92 × 0..−45；能量條 y −44、高 4（共用 1px）⇒ −44..−48 ＝ 框底。光暈框體 ＝ 兩條 ＝ 整格 92 × 48
--   職責  10 × 10 在 (3, −3) ⇒ x 3..13、y −3..−13
--   名字  x 15、y −1、高 13、11 號，寬 92 − 15 − 2 − 3 × 13 ＝ 36 ⇒ 15..51（讓出右上三顆增益）
--   增益  12 × 12、間距 1、最多 3、RLTB（x ＝ 整排右緣、y ＝ 頂）x 90、y −2 ⇒ 90 − (3 × 12 ＋ 2) ＝ 52..90、−2..−14
--         名字右緣 51 ⇒ 縫 1
--   重要減益 18 × 18、num 3、間距 2、centerOn 2、LRTB：置中點 x 46（＝ 92 ÷ 2）、頂 y −15
--         左緣 ＝ 46 − (2 × 18 ＋ 2) ÷ 2 ＝ 27；一顆 27..45、兩顆 27..65（中點 46）、三顆 27..85（≤ 92，右邊留 7）
--         上下 −15..−33：名字與增益的底 −14 ⇒ 縫 1
--   減傷  11 × 16、num 2、間距 1、LRBT（x ＝ 左緣、y ＝ 底）x 2、y −42 ⇒ 2..13、14..25、−26..−42
--         右緣 25 對重要減益左緣 27 ⇒ 縫 2；底 −42 對能量條頂 −44 ⇒ 縫 2；左緣離框 2
--   狀態文字（死亡／離線…）血條底部置中 y −33、高 11 ⇒ −33..−44
--   施法條（預設關）血條最底下 10 高：y −35 ⇒ −35..−45（隊伍格不提供重疊／不重疊，Styles.CASTBAR_FIXED.raid ＝ { party }；其餘單位照精簡條三個都能選）
--   隊長  8 × 8、團標 12 × 12 都放框頂**外面**（離框頂 2）：名字就在框頂那一行，跨在框頂上會壓到名字
--         （Core/Styles 的老規矩：名字在條上方那一行時團標別放框頂正中）
--   減益列（v42 起預設關、開關在保留清單）框上方 y 16（讓開團標）、18 見方、一排 4 顆 ⇒ 4 × 18 ＋ 3 ＝ 75 ≤ 92
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local Put, TextDef, Aura, Icon, RectCastbar, StatusText = Kit.Put, Kit.TextDef, Kit.Aura, Kit.Icon, Kit.RectCastbar, Kit.StatusText
local NoPortrait = Kit.NoPortrait

-- 數字收進一張表（不開一堆檔案層 local）；算式見檔頭
local R = {
    W = 92, H = 48, HP_H = 45, MP_Y = -44, MP_H = 4,
    ROLE = 10, ROLE_X = 3, ROLE_Y = -3,
    NAME_X = 15, NAME_Y = -1, NAME_H = 13, NAME_SIZE = 11,
    BUFF = 12, BUFF_N = 3, BUFF_SP = 1, BUFF_Y = -2,
    IMP = 18, IMP_N = 3, IMP_SP = 2, IMP_CENTER = 2, IMP_Y = -15,
    DEF_W = 11, DEF_H = 16, DEF_N = 2, DEF_SP = 1, DEF_X = 2,
    CB_H = 10,
    LEADER = 8, RT = 12, ICON_GAP = 2,
    DEB = 18, DEB_N = 4,
    PT_GAP = 2,                      -- 隊伍的目標離格子底（STYLE_ANCHOR，Core/Styles.lua）
}
Styles.RAID = R

local function RaidParty(u)
    local els = u.elements
    local W, H = R.W, R.H
    -- 直排時的備用格距（autoSpacing 關掉才用得到）：格子 48 ＋ 隊伍的目標 2 ＋ 24 ＋ 4
    Put(u.frame, { w = W, h = H, spacing = H + R.PT_GAP + 24 + 4 })
    NoPortrait(els)
    -- 血條：不放百分比（團隊框看條的長短就夠了；texts 給空表 ＝ 玩家的選擇，MergeDefaults 不補）
    Put(els.hpbar, { x = 0, y = 0, w = W, h = R.HP_H, barAlpha = 1, texts = {} })
    Put(els.mpbar, { x = 0, y = R.MP_Y, w = W, h = R.MP_H, texts = {} })
    -- 名字寬 ＝ W − 名字 x − 縫 2 − 三顆增益（3 × (12 ＋ 1)）
    local nameW = W - R.NAME_X - 2 - R.BUFF_N * (R.BUFF + R.BUFF_SP)
    els.texts = {
        TextDef{ pattern = "[name]", x = R.NAME_X, y = R.NAME_Y, w = nameW, h = R.NAME_H, size = R.NAME_SIZE,
                 justifyH = "LEFT", justifyV = "MIDDLE" },
        StatusText("party", 0, -(R.HP_H - 12), W, 11, 10),
    }
    -- 施法條（預設關）：血條最底下 10 高的一條（RectCastbar：圖示 8、法術名與秒數縮字）
    if els.castbar then
        RectCastbar(els.castbar, 0, -(R.HP_H - R.CB_H), W, R.CB_H, true)
        els.castbar.spell.size = 9
        els.castbar.time.size = 9
        -- 條上方是重要減益，放不下一行字：施法目標收進條內右上角（同其他款的隊伍）
        Put(els.castbar.castTarget, { x = -4, y = 0, w = W, h = R.CB_H, justifyV = "TOP" })
    end
    -- 增益：右上角往左長、只看自己放的（onlyMine 在保留清單，預設就是開）、收進框裡 ⇒ 不收滑鼠、不放倒數。
    -- 層數字縮成 8、貼圖示右下角（預設的「頂端往上 4」會凸到框頂外面）
    Aura(els, "buffs", { x = W - 2, y = R.BUFF_Y, w = R.BUFF, h = R.BUFF, spacing = R.BUFF_SP,
                         maxCount = R.BUFF_N, perRow = R.BUFF_N, growth = "RLTB", noMouse = true,
                         durationText = false, stackSize = 8, stackAnchor = "BOTTOMRIGHT", stackX = 1, stackY = 0 })
    -- 減益列：開關不動（保留清單），位置給框上方一個合理值（讓開框頂外面的團標）
    Aura(els, "debuffs", { x = 0, y = R.ICON_GAP + R.RT + R.ICON_GAP, w = R.DEB, h = R.DEB, spacing = 1,
                           maxCount = R.DEB_N, perRow = R.DEB_N, growth = "LRBT" })
    -- 重要減益：置中點在框寬一半、以前兩顆為準置中（centerOn 2），從名字那一行底下往下長
    Aura(els, "important", { x = W / 2, y = R.IMP_Y, w = R.IMP, h = R.IMP, num = R.IMP_N, spacing = R.IMP_SP,
                             centerOn = R.IMP_CENTER, growth = "LRTB",
                             stackAnchor = "BOTTOMRIGHT", stackX = 1, stackY = 0 })
    -- 減傷：左下角往右長，底緣在能量條頂再往上 2
    Aura(els, "defensives", { x = R.DEF_X, y = R.MP_Y + 2, w = R.DEF_W, h = R.DEF_H, num = R.DEF_N,
                              spacing = R.DEF_SP, growth = "LRBT" })
    -- 小圖示：職責在左上角內側；隊長在左上角、團標在框頂正中，兩個都在框頂外面（底邊離框頂 2）
    Icon(els, "role", R.ROLE_X, R.ROLE_Y, R.ROLE)
    Icon(els, "leader", 1, R.ICON_GAP + R.LEADER, R.LEADER)
    Icon(els, "raidtarget", (W - R.RT) / 2, R.ICON_GAP + R.RT, R.RT)
end

-- 隊伍的目標的假主框（MiniBuild 照它的高度與條的位置排）：同頭像方塊那一份——名字一行 13、血條 8、能量條 4（共用 1px），
-- 不照隊伍格那 48 高。寬度由 Assemble.lua 的 MINI_PT 給 92（＝ 隊伍格寬）
local RAID_PT_HOST = {
    frame = { h = 24 },
    elements = { hpbar = { y = -13, h = 8, texts = {} }, mpbar = { y = -20, h = 4 }, texts = {} },
}

-- 隊伍的目標排完之後的修正：MiniBuild 把團標放在框右邊外側，橫排時格與格只隔 4 ⇒ 會壓到隔壁那條。
-- 收進框裡、壓在兩條的右端（名字那一行右邊是百分比）：12 見方，x ＝ 92 − 12 − 1 ＝ 79、y −12 ⇒ −12..−24（條 −13..−24、框底 −24）
local function RaidPartyTargetFix(u)
    local rt = u.elements.icons and u.elements.icons.raidtarget
    if rt then Icon(u.elements, "raidtarget", R.W - R.RT - 1, -(24 - R.RT), R.RT) end
end

------------------------------------------------------------
-- 樣式庫卡片（Options/StylePicker.lua 的 Skeleton）
--
-- 其他單位都是精簡條 ⇒ 照當下那個單位畫的話，這張卡跟精簡條一模一樣。這款的長相在隊伍格：
--   Styles.CARD_UNIT  ＝ 卡片（與表單那一列的小示意圖）一律畫哪個單位
--   Styles.CARD_AURAS ＝ 收在格子裡的光環列也畫成小方塊（重要減益紅、減傷藍、增益綠，同離線出圖的配色）
------------------------------------------------------------
Styles.CARD_UNIT = { raid = "party" }
function Styles.CardUnit(unitKey, styleId)
    return Styles.CARD_UNIT[styleId] or unitKey
end
Styles.CARD_AURAS = {
    raid = {
        { name = "buffs",      color = { 0.30, 0.78, 0.36 } },
        { name = "important",  color = { 0.86, 0.22, 0.20 } },
        { name = "defensives", color = { 0.27, 0.52, 0.95 } },
    },
}

Kit.RaidParty = RaidParty
Kit.RAID_PT_HOST = RAID_PT_HOST
Kit.RaidPartyTargetFix = RaidPartyTargetFix
