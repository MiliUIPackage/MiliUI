------------------------------------------------------------
-- 樣式本體（三）：水墨四款（潑墨／水墨／朱墨／一筆，墨跡幾何在 Core/Ink.lua）。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾；
-- InkBig／InkParty／InkBossFix 掛回 Styles.Kit，由 Core/Styles/Assemble.lua 組裝。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local INK_RIGHT, Put, TextDef, GRAY_TEXT, Aura, Icon = Kit.INK_RIGHT, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT, Kit.Aura, Kit.Icon
local INSPECT_SIZE, NARROW, PORTRAIT_BG, BigTail, P_W, PartyTail = Kit.INSPECT_SIZE, Kit.NARROW, Kit.PORTRAIT_BG, Kit.BigTail, Kit.P_W, Kit.PartyTail
local StatusText, NameOf = Kit.StatusText, Kit.NameOf

------------------------------------------------------------
-- 水墨（splash 潑墨／wash 水墨／zhu 朱墨／stroke 一筆）
--
-- 參考 GW2UI 的「框後面墊一大團墨」：框後面一張毛筆墨跡（frame.ink ＝ 樣式 id，Core/Ink.lua 照條與頭像的
-- 位置算矩形），頭像是圓形 2D 圖＋一圈圓相（Elements/Portrait.lua）。四款的條排法一模一樣，差別只有墨跡。
-- 頭像側：玩家／隊伍在左；目標／專注／首領／寵物在右（INK_RIGHT）。寵物也放右邊：寵物框貼在玩家框左邊，
-- 頭像在右、筆尾往左拖，才不會整條拖進玩家框。墨跡與圓相照頭像側翻轉（ringFlip）。
-- 圓相凸出頭像 R × (outer ÷ inner − 1) ＝ R × (0.9701 ÷ 0.7 − 1) ≈ 0.386R（Core/Media.lua 的 M.INK_ENSO），
-- 條那一欄讓開它再留 3（隊伍留 2）：
--   大框 220 × 46（玩家／目標／首領）：頭像 46（R 23，凸出 8.9 ≈ 9）、條欄 162 ＝ 220 − 46 − 9 − 3
--     名字行 14（-7..-21）、血條 12（-22..-34）、能量條 5（-33..-38，共用 1px）
--     31 ＝ 14 ＋ 1 ＋ 12 ＋ 5 − 1，上下置中 (46 − 31) / 2 ＝ 7.5 取 7
--   窄框 150 × 32（專注／寵物）：頭像 32（R 16，凸出 6.2 ≈ 6）、條欄 109 ＝ 150 − 32 − 6 − 3
--     名字行 12（-4..-16）、血條 9（-17..-26）、能量條 3（-25..-28）；24 ＝ 12 ＋ 1 ＋ 9 ＋ 3 − 1，(32 − 24) / 2 ＝ 4
--   隊伍 160 × 30：頭像 30（R 15，凸出 5.8 ≈ 6）在左、條欄 122 從 38 起（30 ＋ 6 ＋ 2）
--     名字行 12（-2..-14）、血條 10（-15..-25）、能量條 4（-24..-28）；26 ＝ 12 ＋ 1 ＋ 10 ＋ 4 − 1，(30 − 26) / 2 ＝ 2
-- 名字靠頭像那一側；百分比在名字那一行的遠側（掛在血條文字上，y 為正）；大框的目前血量壓在條裡、靠頭像那一側。
-- 墨跡與圓形頭像都不進視覺框體（Core/UnitFrame.lua 的 BodyBounds）：光暈、滑鼠框與選取框只框條。
-- 圓相凸出框頂與框底 ⇒ 框上方的減益列往上讓（大框 y = 10、隊伍 7、首領見 InkBossFix），
-- 目標框底下的增益列往下讓。
------------------------------------------------------------
local INK_OUT_BIG    = 9      -- 23 × 0.386 ＝ 8.87
local INK_OUT_NARROW = 6      -- 16 × 0.386 ＝ 6.17
local INK_OUT_PARTY  = 6      -- 15 × 0.386 ＝ 5.79

-- 頭像 x、條欄 x、條欄寬。gap ＝ 頭像與條欄之間（圓相凸出 ＋ 留白）
local function InkColumns(W, PH, gap, right)
    local bw = W - PH - gap
    if right then return W - PH, 0, bw end
    return 0, PH + gap, bw
end

-- 圓形 2D 頭像＋圓相（深色底一樣套圓形遮罩，沒抓到圖時是一顆深色的圓）。不畫方框
local function InkPortrait(els, x, size, right)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "enso", ringFlip = right, border = false,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function InkBig(u, unitKey, id)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = INK_RIGHT[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    -- 大框：玩家 0,58,162／目標與首領 174,0,162；窄框（專注與寵物，頭像在右）118,0,109
    local px, bx, bw = InkColumns(W, H, (narrow and INK_OUT_NARROW or INK_OUT_BIG) + 3, right)
    local ny, T = narrow and -4 or -7, narrow and 12 or 14     -- 名字那一行的 y 與高
    local HP, MP = narrow and 9 or 12, narrow and 3 or 5
    local hy = ny - T - 1                                      -- 血條頂：名字行底再空 1（-22／-17）
    Put(u.frame, { w = W, h = H, ink = id })
    InkPortrait(els, px, H, right)
    local far  = right and "LEFT" or "RIGHT"                   -- 遠離頭像那一側
    local near = right and "RIGHT" or "LEFT"
    -- 百分比：名字那一行的遠側（相對血條 TOPLEFT 往上 T ＋ 1 ⇒ 15／13），離條邊 1
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T + 1, w = bw, h = T, size = narrow and 10 or 12,
                 justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量壓在條裡、靠頭像那一側（離條邊 3）。窄框的條只有 9 高，不放
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -3 or 3, y = 0, w = bw, h = HP, size = 10,
                                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = bx, y = hy, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    -- 能量條疊在血條最下面那 1px 上（-33／-25）；層級墊到 2（墨跡在 0，見 Core/Ink.lua）
    Put(els.mpbar, { x = bx, y = hy - HP + 1, w = bw, h = MP, texts = {}, level = 2 })
    -- 名字靠頭像那一側、離條邊 1；寬讓出遠側的「100%」（12 號約 38 ＋ 留 6 ＝ 44；窄框 10 號約 30 ＋ 4 ＝ 34）
    --   大框：玩家 58 ＋ 1 ＝ 59 起；目標右緣 162 − 1 ＝ 161 ⇒ x ＝ 161 − 118 ＝ 43
    --   窄框（頭像在右）：右緣 109 − 1 ＝ 108 ⇒ x ＝ 108 − 75 ＝ 33
    local nameW = bw - (narrow and 34 or 44)                   -- 118／75
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - 1 - nameW) or (bx + 1), y = ny, w = nameW, h = T,
                 size = narrow and 10 or 12, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, hy, bw, HP, narrow and 10 or 11),
    }
    -- 施法條蓋住名字行＋兩條（不蓋頭像）：高 T ＋ 1 ＋ HP ＋ MP − 1（31／24）。專注走 FocusCastbar（浮在框上方）。
    -- 觀察按鈕（目標）浮在右邊頭像的右上角，同頭像卡：x ＝ 220 − 25 ＋ 5 ⇒ 凸出框外 5
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, cy = ny, ch = T + HP + MP,
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：BigTail 放在框左邊外側，那裡是寵物框往左拖出去的筆尾 ⇒
        -- 改放頭像左下角內側，15×15：x ＝ 118 ＋ 1、y ＝ -(32 − 15 − 1) ＝ -16
        Icon(els, "happiness", px + 1, -(H - 15 - 1), 15)
    end
    -- 圓相凸出框頂 9：框上方的減益列（玩家／目標）往上讓到 9 ＋ 1 ＝ 10。
    -- 專注的兩排本來就在框下方；首領在 Styles.Build 的 BossFix 之後另外讓（InkBossFix）。
    -- 寵物不動：減益（y ＝ 1、寬 6 × 19 ＋ 5 ＝ 119）到 x 119 為止，圓相（中心 134、外緣半徑 22.2）
    -- 在那裡只高出框頂 0.3；再往上讓會壓到貼在寵物框上方 22 的寵物的目標
    if unitKey == "player" or unitKey == "target" then
        Aura(els, "debuffs", { y = INK_OUT_BIG + 1 })
    end
    -- 目標框底下的增益列（BigTail 放在框底往下 4、寬 199 ⇒ 伸到右邊頭像底下）同理往下讓開圓相：
    -- -(46 ＋ 9 ＋ 1) ＝ -56。玩家的增益在框下那疊之下（-73），碰不到
    if unitKey == "target" then
        Aura(els, "buffs", { y = -(H + INK_OUT_BIG + 1) })
    end
end

local function InkParty(u, id)
    local els = u.elements
    local W, H = P_W, 30
    local px, bx, bw = InkColumns(W, H, INK_OUT_PARTY + 2, false)   -- 0, 38, 122
    local ny, T, HP, MP = -2, 12, 10, 4
    local hy = ny - T - 1                                          -- -15
    Put(u.frame, { w = W, h = H, ink = id })
    InkPortrait(els, px, H, false)
    Put(els.hpbar, { x = bx, y = hy, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         -- 百分比：名字那一行的右端（相對血條往上 13）
                         TextDef{ pattern = "[perchp]%", x = -1, y = T + 1, w = bw, h = T, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = hy - HP + 1, w = bw, h = MP, texts = {}, level = 2 })   -- -24
    -- 職責 12 見方在名字那一行最左 (38, -2)；名字 38 ＋ 14 ＝ 52 起、寬 122 − 14 − 34 ＝ 74 ⇒ 到 126，
    -- 百分比（10 號「100%」約 30 寬）從 159 往左到 129
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = ny, w = bw - 14 - 34, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, hy, bw, HP, 10),
    }
    Icon(els, "role", bx, ny, 12)
    -- 隊長與團標收進頭像的兩個角（同頭像卡）；施法條蓋住名字行＋兩條（高 12 ＋ 10 ＋ 4 ＝ 26）
    PartyTail(u, H, { cx = bx, cw = bw, cy = ny, ch = T + HP + MP, inPortrait = H })
    -- 圓相凸出框頂 6：減益列往上讓到 6 ＋ 1 ＝ 7，格距跟著多 3（PartyTail 的減益在 4）
    Aura(els, "debuffs", { y = INK_OUT_PARTY + 1 })
    u.frame.spacing = u.frame.spacing + (INK_OUT_PARTY + 1 - 4)
end

-- 首領：BossFix 把減益放在框上方 y ＝ 4、格距照那個位置算。圓相凸出框頂 9 ⇒ 減益搬到 10、
-- 格距多 10 − 4 ＝ 6（下一格的減益列跟著往上 6）。施法條在框下方、只到條欄右緣 162，碰不到右端的圓相（165 起）
local function InkBossFix(u)
    Aura(u.elements, "debuffs", { y = INK_OUT_BIG + 1 })
    u.frame.spacing = u.frame.spacing + (INK_OUT_BIG + 1 - 4)
end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.InkBig = InkBig
Kit.InkParty = InkParty
Kit.InkBossFix = InkBossFix
