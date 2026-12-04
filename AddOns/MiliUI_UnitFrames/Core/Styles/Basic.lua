------------------------------------------------------------
-- 樣式本體（一）：名條、橫幅頭像、雙條、徽章、大數字、厚條、對戰。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾（Put、BigTail、PartyTail…）；
-- 各款的 builder 掛回 Styles.Kit，由 Core/Styles/Assemble.lua 組進 BUILDERS。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local TARGET_SIDE, Put, TextDef, GRAY_TEXT, Icon, PVP_SIZE = Kit.TARGET_SIDE, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT, Kit.Icon, Kit.PVP_SIZE
local NARROW, SlimBigHPTexts, CardColumns, BigTail, P_W, PartyTail = Kit.NARROW, Kit.SlimBigHPTexts, Kit.CardColumns, Kit.BigTail, Kit.P_W, Kit.PartyTail
local StatusText, DarkPortrait, NoPortrait, NameOf = Kit.StatusText, Kit.DarkPortrait, Kit.NoPortrait, Kit.NameOf

------------------------------------------------------------
-- 名條（nameline）
--
-- 名字與數字浮在條的**上方**一行，條只剩一道細條。沒有頭像。
--   大框 200 × 28：文字 14（0..-14）、血條 11（-14..-25）、能量條 4（-24..-28，共用 1px）
--   窄框 120 × 22：文字 12、血條 8（-12..-20）、能量條 3（-19..-22）
--   隊伍 160 × 26：文字 13、血條 10（-13..-23）、能量條 4（-22..-26）
-- 血量數字掛在 hpbar.texts（座標相對血條 TOPLEFT，y 為正＝在條的上方）。
------------------------------------------------------------
local function NamelineBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 12 or 14, narrow and 8 or 11, narrow and 3 or 4
    local H = T + HP + MP - 1                      -- 28／22
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    -- 百分比貼右緣；大框再多一條目前血量（右緣在 200 - 40 = 160，留 40 給「100%」）
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = narrow and 11 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = -40, y = T, w = W, h = T, size = 10,
                                     justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 名字：大框寬 86（到 87；團標 90～110、目前血量從 160 往左長到 105～115）；窄框 120 - 1 - 40 = 79
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 1, y = 0, w = narrow and (W - 1 - 40) or 86, h = T,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T),
    }
    BigTail(u, unitKey, W, H)
end

local function NamelineParty(u)
    local els = u.elements
    local W, T, HP, MP = P_W, 13, 10, 4
    local H = T + HP + MP - 1                      -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方在文字那一行最左；名字 12 + 2 = 14 起、寬 104 ⇒ 到 118，百分比在 122 之後
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = 104, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 橫幅頭像（banner）
--
-- 頭像是一條寬橫幅在最上面（深色底＋1px 邊框），名字壓在橫幅左下角，血條與能量條收在橫幅底下。
--   大框 200 × 49：頭像 32（0..-32）、血條 14（-31..-45）、能量條 5（-44..-49）
--   窄框 120 × 31：頭像 20、血條 10（-19..-29）、能量條 3（-28..-31）
--   隊伍 160 × 35：頭像 22、血條 11（-21..-32）、能量條 4（-31..-35）
-- 施法條蓋在橫幅上（條照常看得到）。
------------------------------------------------------------
local function BannerBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local PT, HP, MP = narrow and 20 or 32, narrow and 10 or 14, narrow and 3 or 5
    local H = PT + HP + MP - 2                     -- 49／31
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = narrow and 9 or 11,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 4, y = 0, w = 100, h = HP, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    -- 名字貼橫幅底（大框：高 14、y = -(32 - 14 - 2) = -16；窄框：高 12、y = -7）。
    -- 大框右下角是等級（玩家）／等級與分類（目標），寬 60
    local nh = narrow and 12 or 14
    local ny = -(PT - nh - (narrow and 1 or 2))
    els.texts = {
        TextDef{ pattern = "[name]", x = narrow and 3 or 4, y = ny, w = narrow and (W - 6) or (W - 4 - 64), h = nh,
                 size = narrow and 10 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, PT, narrow and 10 or 12),
    }
    if not narrow then
        tinsert(els.texts, 2, TextDef{
            pattern = TARGET_SIDE[unitKey] and "[difficulty:level][difficulty:classification]" or "[level]",
            x = -4, y = ny, w = W, h = nh, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 團標放橫幅右上角（正中是模型的臉）：20 寬、右緣離框 4 ⇒ x = W - 24
    BigTail(u, unitKey, W, H, { cy = 0, ch = PT, rtx = W - 24 })
end

local function BannerParty(u)
    local els = u.elements
    local W, PT, HP, MP = P_W, 22, 11, 4
    local H = PT + HP + MP - 2                     -- 35
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 9,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    -- 職責 14 見方在橫幅左側垂直置中 (22 - 14) / 2 = 4；名字 3 + 14 + 2 = 19 起
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = W - 19 - 4, h = PT, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, -(PT - 1), W, HP, 9),
    }
    Icon(els, "role", 3, -(PT - 14) / 2, 14)
    PartyTail(u, H, { cy = 0, ch = PT })
end

------------------------------------------------------------
-- 雙條（twin）
--
-- 能量條加厚到放得下數字，跟血條是上下兩條同等地位的條。沒有頭像。
--   大框 200 × 32：血條 20、能量條 13（-19..-32），能量條上有目前值（左）與百分比（右）
--   窄框 120 × 23：血條 16、能量條 8（-15..-23），能量條不放字
--   隊伍 160 × 26：血條 18、能量條 9（-17..-26）
------------------------------------------------------------
local function TwinBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 16 or 20, narrow and 8 or 13
    local H = HP + MP - 1                          -- 32／23
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = SlimBigHPTexts(W, HP)
    if narrow then hpTexts = { hpTexts[2] } end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    local mpTexts = {}
    if not narrow then
        mpTexts = {
            TextDef{ pattern = "[curmp]", x = 4, y = 0, w = 100, h = MP, size = 9,
                     justifyV = "MIDDLE", level = 11, color = GRAY_TEXT },
            TextDef{ pattern = "[percmp]%", x = -3, y = 0, w = W, h = MP, size = 10,
                     justifyH = "RIGHT", justifyV = "MIDDLE", level = 11 },
        }
    end
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = mpTexts })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 3, y = 0, w = narrow and (W - 3 - 42) or 86, h = HP,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, HP, 12),
    }
    BigTail(u, unitKey, W, H)
end

local function TwinParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 18, 9
    local H = HP + MP - 1                          -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = 95, h = HP, size = 12, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, HP),
    }
    Icon(els, "role", 3, -(HP - 14) / 2, 14)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 徽章（badge）
--
-- 小方頭像在外側（玩家／寵物／隊伍在左、目標／專注在右），名字獨立一行在條的上方，條比頭像卡矮。
--   大框 200 × 36：頭像 36、間隔 2、條欄 162；文字 17（0..-17）、血條 14（-17..-31）、能量條 6（-30..-36）
--   窄框 120 × 24：頭像 24、條欄 94；文字 12、血條 9（-12..-21）、能量條 4（-20..-24）
--   隊伍 160 × 30：頭像 30、條欄 128；文字 13、血條 12（-13..-25）、能量條 6（-24..-30）
------------------------------------------------------------
local function BadgeBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 120 or 200, narrow and 24 or 36
    local T, HP, MP = narrow and 12 or 17, narrow and 9 or 14, narrow and 4 or 6
    local px, bx, bw = CardColumns(W, H, right)    -- 大框：玩家 0,38,162／目標 164,0,162
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    -- 數字在**遠離頭像**那一側
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local fx, nx = right and 3 or -3, right and -3 or 3
    local hpTexts
    if narrow then
        -- 窄框的血條只有 9 高放不下字：百分比放到文字那一行（條的上方）
        hpTexts = { TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T, w = bw, h = T, size = 10,
                             justifyH = far, justifyV = "MIDDLE" } }
    else
        hpTexts = {
            TextDef{ pattern = "[curhp]", x = nx, y = 0, w = bw, h = HP, size = 10,
                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT },
            TextDef{ pattern = "[perchp]%", x = fx, y = 0, w = bw, h = HP, size = 11,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    end
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 名字在**靠近頭像**那一側。大框：目標側的等級寫在名字裡、名字用整欄寬；玩家另放一條等級在遠側（寬 30）。
    -- 窄框：讓出百分比（約 36 寬）
    local nameW = narrow and (bw - 2 - 38) or (right and (bw - 4) or (bw - 4 - 32))
    local nameX = right and (bx + bw - 2 - nameW) or (bx + 2)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = nameX, y = 0, w = nameW, h = T, size = narrow and 10 or 12,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, -T, bw, HP, narrow and 9 or 11),
    }
    if not narrow and not right then
        tinsert(els.texts, 2, TextDef{ pattern = "[level]", x = bx + bw - 2 - 30, y = 0, w = 30, h = T, size = 10,
                                       justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在條那一欄（不蓋頭像）；觀察按鈕同頭像卡：浮在右邊頭像的右上角
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, inspectX = W - 20, inspectY = 5 })
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：頭像右下角內側，同頭像卡的寵物
        Icon(els, "happiness", H - 15 - 1, -(H - 15 - 1), 15)
    end
end

local function BadgeParty(u)
    local els = u.elements
    local W, H, T, HP, MP = P_W, 30, 13, 12, 6
    local px, bx, bw = CardColumns(W, H, false)    -- 0, 32, 128
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = bw, h = T, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 職責 12 見方在文字那一行（條欄左緣）；名字 32 + 12 + 2 = 46 起、寬 76 ⇒ 到 122，百分比在 124 之後
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = 0, w = 76, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, -T, bw, HP, 10),
    }
    Icon(els, "role", bx, -(T - 12) / 2, 12)
    PartyTail(u, H, { cx = bx, cw = bw, inPortrait = H })
end

------------------------------------------------------------
-- 大數字（bignum）
--
-- 血量百分比放到最大，條退成底下一道細線。玩家／寵物／隊伍的數字在右、目標／專注在左（鏡像）。
--   大框 200 × 34：文字 27（0..-27）、血條 5（-27..-32）、能量條 3（-31..-34）；數字 22 號
--   窄框 120 × 21：文字 15、血條 4（-15..-19）、能量條 3（-18..-21）；數字 13 號
--   隊伍 160 × 24：文字 17、血條 5（-17..-22）、能量條 3（-21..-24）；數字 15 號
------------------------------------------------------------
local function BignumBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true     -- 目標側：數字在左、名字在右
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 15 or 27, narrow and 4 or 5, 3
    local H = T + HP + MP - 1                      -- 34／21
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local numSide  = right and "LEFT" or "RIGHT"
    local nameSide = right and "RIGHT" or "LEFT"
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T, w = W, h = T, size = narrow and 13 or 22,
                 justifyH = numSide, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量：名字底下第二行（框座標 -14..-26 ⇒ 相對血條 y = 27 - 14 = 13）
        tinsert(hpTexts, TextDef{ pattern = "[curhp]", x = right and -1 or 1, y = 13, w = W, h = 12, size = 10,
                                  justifyH = nameSide, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 名字寬：大框 86（團標在 90～110；「100%」22 號約 62 寬，在另一端）；窄框 120 - 1 - 44 = 75
    local nameW = narrow and (W - 1 - 44) or 86
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (W - 1 - nameW) or 1, y = narrow and 0 or -1,
                 w = nameW, h = narrow and T or 13, size = narrow and 10 or 12,
                 justifyH = nameSide, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T, narrow and 10 or 12),
    }
    BigTail(u, unitKey, W, H)
end

local function BignumParty(u)
    local els = u.elements
    local W, T, HP, MP = P_W, 17, 5, 3
    local H = T + HP + MP - 1                      -- 24
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = 15,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方；名字 14 起、寬 96 ⇒ 到 110（「100%」15 號約 44 寬，從 159 往左到 115）
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = 96, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 厚條（block）
--
-- 一整塊高血條、沒有頭像：名字在左上、目前血量在左下、百分比用大字靠右。
--   大框 200 × 41：血條 36、能量條 6（-35..-41）；百分比 19 號
--   窄框 120 × 27：血條 24、能量條 4（-23..-27）；百分比 13 號，不放目前血量
--   隊伍 160 × 32：血條 28、能量條 5（-27..-32）；百分比 15 號
------------------------------------------------------------
local function BlockBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 24 or 36, narrow and 4 or 6
    local H = HP + MP - 1                          -- 41／27
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = narrow and -4 or -5, y = 0, w = W, h = HP, size = narrow and 13 or 19,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量：第二行（-19..-32）
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 5, y = -19, w = 120, h = 13, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    -- 名字：大框第一行（-3..-18）、寬 132（「100%」19 號約 54 寬，從 195 往左到 141）；
    -- 窄框整條高度垂直置中、寬 120 - 4 - 44 = 72
    if narrow then
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = 4, y = 0, w = W - 4 - 44, h = HP, size = 11, justifyV = "MIDDLE" },
            StatusText(unitKey, 0, 0, W, HP, 11),
        }
    else
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = 5, y = -3, w = 132, h = 15, size = 13, justifyV = "MIDDLE" },
            StatusText(unitKey, 0, 0, W, HP, 12),
        }
    end
    -- 團標放右上角（正中上緣是名字）：百分比的字面上緣約 -9，團標下緣 -8
    BigTail(u, unitKey, W, H, { rtx = W - 26 })
end

local function BlockParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 28, 5
    local H = HP + MP - 1                          -- 32
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -4, y = 0, w = W, h = HP, size = 15,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    -- 職責 14 見方垂直置中 (28 - 14) / 2 = 7；名字 4 + 14 + 2 = 20 起、寬 90 ⇒ 到 110
    els.texts = {
        TextDef{ pattern = "[name]", x = 20, y = 0, w = 90, h = HP, size = 12, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, HP),
    }
    Icon(els, "role", 4, -(HP - 14) / 2, 14)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 對戰（versus）
--
-- 格鬥遊戲的血條：玩家與目標兩條長條面對面，頭像在外側兩端，血量從外側往中央扣
-- （玩家的條從右往左填，見 STYLE_FORCE）。只有玩家與目標是這個長相；專注／寵物／隊伍用精簡條。
--   276 × 34：頭像 34、間隔 2、條欄 240；名字 13（0..-13）、血條 16（-13..-29）、能量條 6（-28..-34）
-- 名字在條的**上方**：玩家框底下掛著魔力小條與資源條（從能量條底邊起算），名字放下面會被壓到。
-- 位置：樣式照例不動框的位置；設定頁套用時的彈窗問要不要搬到畫面上方中央（Styles.OPTIONS 的 place）。
------------------------------------------------------------
local VS_W, VS_H = 276, 34
local function VersusBig(u, unitKey)
    local els = u.elements
    local right = TARGET_SIDE[unitKey] == true     -- 目標：頭像在右端、條的左端朝中央
    local W, H, T, HP, MP = VS_W, VS_H, 13, 16, 6
    local px, bx, bw = CardColumns(W, H, right)    -- 玩家 0,36,240／目標 242,0,240
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    -- 百分比在**朝中央**那一端、目前血量在外側那一端
    local inner = right and "LEFT" or "RIGHT"
    local outer = right and "RIGHT" or "LEFT"
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[curhp]", x = right and -4 or 4, y = 0, w = bw, h = HP, size = 10,
                                  justifyH = outer, justifyV = "MIDDLE", color = GRAY_TEXT },
                         TextDef{ pattern = "[perchp]%", x = right and 4 or -4, y = 0, w = bw, h = HP, size = 12,
                                  justifyH = inner, justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 名字在外側那一端、寬 108（團標在條欄正中 110～130）
    local nameW = 108
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - 1 - nameW) or (bx + 1), y = 0, w = nameW, h = T,
                 size = 11, justifyH = outer, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, -T, bw, HP, 11),
    }
    -- 兩個框朝中央那一側只隔 16，放不下外側圖示：
    --   目標的觀察按鈕浮在右端頭像的右上角（凸出框外 5）；
    --   PvP 都放在自己頭像的正上方（玩家 x = 3、目標 x = 242 + 3，下緣離框頂 4）
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, inspectX = W - 20, inspectY = 5,
                                pvpX = px + (H - PVP_SIZE) / 2, pvpY = PVP_SIZE + 4 })
end

-- 套用「對戰」時把玩家／目標搬到畫面上方中央（玩家選了才搬）：框的上緣中點貼畫面上緣中點，
-- 兩個框各往外推「半個框寬 ＋ 8」（中間留 16），往下 48（容得下框上方那排 24 的減益與狀態圖示）。
-- x／y 是畫面單位、框寬要乘上縮放（框自己的 × 全域的）。錨定在別的框上的話關掉（on = false）。
local function PlaceVersus(u, unitKey)
    local sign = (unitKey == "player" and -1) or (unitKey == "target" and 1) or nil
    local f = u.frame
    if not sign or type(f) ~= "table" then return end
    local g = (tonumber(ns.db and ns.db.global and ns.db.global.scale) or 100) / 100
    local s = (tonumber(f.scale) or 100) / 100 * g
    f.point, f.relPoint = "TOP", "TOP"
    f.x = sign * math.floor(VS_W * s / 2 + 8 + 0.5)
    f.y = -48
    if type(f.anchor) == "table" then f.anchor.on = false end
end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.NamelineBig = NamelineBig
Kit.NamelineParty = NamelineParty
Kit.BannerBig = BannerBig
Kit.BannerParty = BannerParty
Kit.TwinBig = TwinBig
Kit.TwinParty = TwinParty
Kit.BadgeBig = BadgeBig
Kit.BadgeParty = BadgeParty
Kit.BignumBig = BignumBig
Kit.BignumParty = BignumParty
Kit.BlockBig = BlockBig
Kit.BlockParty = BlockParty
Kit.VersusBig = VersusBig
Kit.PlaceVersus = PlaceVersus
