------------------------------------------------------------
-- 樣式本體（二）：頁籤、名冊、面板、刻度條、刊頭、儀表、掛牌、頭像方塊。
-- 依賴 Core/Styles.lua 掛在 Styles.Kit 上的共用工具與收尾；
-- 各款的 builder 掛回 Styles.Kit，由 Core/Styles/Assemble.lua 組進 BUILDERS。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local TARGET_SIDE, Put, TextDef, GRAY_TEXT, Aura, Icon = Kit.TARGET_SIDE, Kit.Put, Kit.TextDef, Kit.GRAY_TEXT, Kit.Aura, Kit.Icon
local NARROW, SlimBigHPTexts, FocusCastbar, RectCastbar, BigTail, P_W = Kit.NARROW, Kit.SlimBigHPTexts, Kit.FocusCastbar, Kit.RectCastbar, Kit.BigTail, Kit.P_W
local PartyTail, StatusText, DarkPortrait, NoPortrait, NameOf = Kit.PartyTail, Kit.StatusText, Kit.DarkPortrait, Kit.NoPortrait, Kit.NameOf

------------------------------------------------------------
-- 頁籤（tab）
--
-- 名字裝在一塊 HUD 皮的小牌子裡（黑透明底＋1px 自己職業色的邊，文字條目的 box／boxAccent），
-- 掛在血條外側上緣（玩家／寵物／隊伍在左、目標／專注在右），牌子底邊跟血條頂共用 1px。
--   大框 200 × 36：牌子 92 × 16（0..-16）、血條 18（-15..-33）、能量條 4（-32..-36）
--   窄框 120 × 26：牌子 72 × 13、血條 12（-12..-24）、能量條 3（-23..-26）
--   隊伍 160 × 30：牌子 84 × 14、血條 14（-13..-27）、能量條 4（-26..-30）
------------------------------------------------------------
local function TabBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 12 or 15, narrow and 12 or 18, narrow and 3 or 4
    local H = T + HP + MP - 1                      -- 36／26
    local TW = narrow and 72 or 92                 -- 牌子寬
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = narrow and 10 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 4, y = 0, w = 110, h = HP, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - TW) or 0, y = 0, w = TW, h = T + 1,
                 size = narrow and 10 or 11, justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true },
        StatusText(unitKey, 0, -T, W, HP, narrow and 10 or 11),
    }
    if not narrow then
        -- 牌子另一側：等級（玩家）／等級與分類（目標）
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and 2 or (W - 2 - 100), y = -1, w = 100, h = T - 1, size = 10,
            justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在兩條上（不蓋牌子）；團標放沒有牌子的那一半
    BigTail(u, unitKey, W, H, { cy = -T, ch = HP + MP - 1, rtx = right and 60 or (W - 80) })
end

local function TabParty(u)
    local els = u.elements
    local W, T, HP, MP, TW = P_W, 13, 14, 4, 84
    local H = T + HP + MP - 1                      -- 30
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = 0, y = 0, w = TW, h = T + 1, size = 10,
                 justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true },
        StatusText("party", 0, -T, W, HP, 10),
    }
    -- 職責 12 見方接在牌子右邊（84 + 3）
    Icon(els, "role", TW + 3, -(T - 12) / 2, 12)
    PartyTail(u, H, { cy = -T, ch = HP + MP - 1 })
end

------------------------------------------------------------
-- 名冊（roster）
--
-- 每個框切成兩欄：外側一格深色名字欄（文字條目的 box，黑邊），內側才是條，像計分板的一列。
-- 玩家／寵物／隊伍的名字欄在左、目標／專注在右。名字欄與條共用 1px。
--   大框 200 × 26：名字欄 72、條欄 129；血條 20、能量條 7（-19..-26）
--   窄框 120 × 18：名字欄 46、條欄 75；血條 15、能量條 4（-14..-18）
--   隊伍 160 × 22：名字欄 58（職責圖示在欄內左端）、條欄 103；血條 17、能量條 6（-16..-22）
------------------------------------------------------------
local function RosterColumns(W, NW, right)
    local bw = W - NW + 1
    if right then return W - NW, 0, bw end       -- 名字欄 x、條 x、條寬
    return 0, NW - 1, bw
end

local function RosterBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, NW = narrow and 120 or 200, narrow and 46 or 72
    local HP, MP = narrow and 15 or 20, narrow and 4 or 7
    local H = HP + MP - 1                          -- 26／18
    local nx, bx, bw = RosterColumns(W, NW, right)
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    -- 數字在遠離名字欄那一端：百分比貼邊、目前血量接在它內側；靠名字欄那一端放等級
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 3 or -3, y = 0, w = bw, h = HP, size = narrow and 10 or 12,
                 justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and 44 or -44, y = 0, w = bw, h = HP, size = 10,
                                     justifyH = far, justifyV = "MIDDLE", color = GRAY_TEXT })
        tinsert(hpTexts, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and -4 or 4, y = 0, w = bw, h = HP, size = 10,
            justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = bx, y = -(HP - 1), w = bw, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = 0, w = NW, h = H, size = narrow and 10 or 11,
                 justifyH = near, justifyV = "MIDDLE", box = true, boxAlpha = 0.82 },
        StatusText(unitKey, bx, 0, bw, HP, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw })
end

local function RosterParty(u)
    local els = u.elements
    local W, NW, HP, MP = P_W, 58, 17, 6
    local H = HP + MP - 1                          -- 22
    local nx, bx, bw = RosterColumns(W, NW, false) -- 0, 57, 103
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = bw, h = HP, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(HP - 1), w = bw, h = MP, texts = {} })
    -- 職責 12 見方在名字欄左端 (3, 垂直置中)；名字的字再往右讓 14（boxPadL）
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = 0, w = NW, h = H, size = 10, justifyV = "MIDDLE",
                 box = true, boxAlpha = 0.82, boxPadL = 14 },
        StatusText("party", bx, 0, bw, HP, 10),
    }
    Icon(els, "role", 3, -(H - 12) / 2, 12)
    PartyTail(u, H, { cx = bx, cw = bw })
end

------------------------------------------------------------
-- 面板（panel）
--
-- 整個框是一塊 HUD 皮面板（frame.panel：黑透明底＋1px 自己職業色的邊），名字與數字在面板上半，
-- 兩條細條收在面板裡面留邊。能量條的層級墊到 2（底板在 0，見 ns.ApplyPanel）。
--   大框 200 × 38：內距 5；文字 15（-3..-18）、血條 10（-19..-29）、能量條 5（-28..-33）
--   窄框 120 × 28：內距 4；文字 12（-3..-15）、血條 6（-16..-22）、能量條 3（-21..-24）
--   隊伍 160 × 32：內距 4；文字 13（-3..-16）、血條 8（-17..-25）、能量條 4（-24..-28）
-- 文字那一行的上緣一律離面板頂 3（實機回報：窄框只留 1，字黏在邊框上）、下緣離血條 1；
-- 能量條底離面板底＝內距。
------------------------------------------------------------
local function PanelBars(els, pad, top, W, HP, MP, hpTexts)
    Put(els.hpbar, { x = pad, y = -top, w = W - 2 * pad, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = pad, y = -(top + HP - 1), w = W - 2 * pad, h = MP, texts = {}, level = 2 })
end

local function PanelBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W, H = narrow and 120 or 200, narrow and 28 or 38
    local pad, top = narrow and 4 or 5, narrow and 16 or 19
    local HP, MP = narrow and 6 or 10, narrow and 3 or 5
    local th = narrow and 12 or 15                 -- 文字那一行的高；底邊貼血條頂上 1
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    local bw = W - 2 * pad
    -- 數字掛在血條上方（相對血條 TOPLEFT，y = 行高 + 1）
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -1, y = th + 1, w = bw, h = th, size = narrow and 10 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = -40, y = th + 1, w = bw, h = th, size = 10,
                                     justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    PanelBars(els, pad, top, W, HP, MP, hpTexts)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = pad + 1, y = -(top - th - 1), w = narrow and (bw - 1 - 40) or 86, h = th,
                 size = narrow and 10 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, -(top - th - 1), W, th, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H)
end

local function PanelParty(u)
    local els = u.elements
    local W, H, pad, top, HP, MP, th = P_W, 32, 4, 17, 8, 4, 13
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    local bw = W - 2 * pad
    PanelBars(els, pad, top, W, HP, MP, {
        TextDef{ pattern = "[perchp]%", x = -1, y = th + 1, w = bw, h = th, size = 11,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在面板左上（內距 4 起）；名字 4 + 12 + 2 = 18 起、寬 98 ⇒ 到 116
    els.texts = {
        TextDef{ pattern = "[name]", x = 18, y = -(top - th - 1), w = 98, h = th, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, -(top - th - 1), W, th, 10),
    }
    Icon(els, "role", pad, -(top - th - 1) - (th - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 刻度條（segmented）
--
-- 血條上每 10% 一道刻度線（hpbar.ticks，Elements/Health.lua），其餘同精簡條的排法、血條高一點。
--   大框 200 × 29：血條 24（十格）、能量條 6（-23..-29）
--   窄框 120 × 20：血條 17（四格）、能量條 4（-16..-20）
--   隊伍 160 × 25：血條 20（四格）、能量條 6（-19..-25）
------------------------------------------------------------
local function SegmentedBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 17 or 24, narrow and 4 or 6
    local H = HP + MP - 1                          -- 29／20
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = SlimBigHPTexts(W, HP)
    if narrow then hpTexts = { hpTexts[2] } end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts, ticks = narrow and 4 or 10 })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 3, y = 0, w = narrow and (W - 3 - 42) or 86, h = HP,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, HP, 12),
    }
    BigTail(u, unitKey, W, H)
end

local function SegmentedParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 20, 6
    local H = HP + MP - 1                          -- 25
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, ticks = 4,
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
-- 刊頭（masthead）
--
-- 名字用大字當主角，血條退成名字底下一道粗底線，百分比裝在一顆職業色邊的小籤裡（血條文字的 box）。
-- 玩家／寵物／隊伍的小籤在右端、目標／專注在左端（鏡像）。
--   大框 200 × 28：名字那一行 21（16 號）、小籤 46 × 16（-2..-18）、血條 5（-21..-26）、能量條 3（-25..-28）
--   窄框 120 × 21：那一行 15（11 號）、小籤 34 × 12、血條 4（-15..-19）、能量條 3（-18..-21）
--   隊伍 160 × 26：那一行 19（13 號）、小籤 40 × 14、血條 5（-19..-24）、能量條 3（-23..-26）
------------------------------------------------------------
-- 小籤：掛在 hpbar.texts（座標相對血條 TOPLEFT；fy＝相對框頂的 y）
local function PctChip(x, fy, T, w, h, size, accent, alpha)
    return TextDef{ pattern = "[perchp]%", x = x, y = fy + T, w = w, h = h, size = size,
                    justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = accent, boxAlpha = alpha,
                    boxPad = 0 }      -- 數字置中、不內縮（實機：內縮 3 之後「100」被截成「1…」）
end

local function MastheadBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 15 or 21, narrow and 4 or 5, 3
    local H = T + HP + MP - 1                      -- 28／21
    local CW, CH = narrow and 34 or 46, narrow and 12 or 16
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = { PctChip(right and 0 or (W - CW), narrow and -1 or -2, T, CW, CH, narrow and 9 or 12, true) } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    local near = right and "RIGHT" or "LEFT"       -- 名字那一端
    -- 名字：大框寬 86（團標在 90～110）；窄框讓出小籤
    local nameW = narrow and (W - 1 - CW - 3) or 86
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - 1 - nameW) or 1, y = 0, w = nameW, h = T,
                 size = narrow and 11 or 16, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T, narrow and 10 or 12),
    }
    if not narrow then
        -- 名字與小籤之間的小字：玩家是目前血量、目標側是等級與分類；靠小籤那一端對齊、貼那一行的下半
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[curhp]",
            x = right and (CW + 4) or (W - CW - 4 - 62), y = -7, w = 62, h = 13, size = 10,
            justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    BigTail(u, unitKey, W, H)
end

local function MastheadParty(u)
    local els = u.elements
    local W, T, HP, MP, CW = P_W, 19, 5, 3, 40
    local H = T + HP + MP - 1                      -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = { PctChip(W - CW, -2, T, CW, 14, 11, true) } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方；名字 14 起、寬 160 - 14 - 40 - 3 = 103
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = W - 14 - CW - 3, h = T, size = 13, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 儀表（gauge）
--
-- 整個框是 HUD 皮面板（frame.panel），外側一格方形讀數窗顯示血量百分比（血條文字的 box，數字不帶 %：
-- 窗只有 32 寬、「100%」放不下），旁邊是名字與帶刻度的血條。玩家／隊伍的讀數窗在左、目標在右。
--   大框 200 × 40：讀數窗 32 × 32（內距 4）；條欄 154：名字 14（-4..-18）、血條 10 十格（-20..-30）、能量條 6（-29..-35）
--   窄框 120 × 28：放不下讀數窗 ⇒ 面板的窄框排法＋血條四格
--   隊伍 160 × 34：讀數窗 26 × 26；條欄 122：名字 13、血條 8 四格（-17..-25）、能量條 6（-24..-30）
------------------------------------------------------------
local function GaugeBig(u, unitKey)
    if NARROW[unitKey] then
        PanelBig(u, unitKey)
        u.elements.hpbar.ticks = 4
        return
    end
    local els = u.elements
    local right = TARGET_SIDE[unitKey] == true
    local W, H, pad, RD = 200, 40, 4, 32
    local rx = right and (W - pad - RD) or pad                  -- 讀數窗 x：4／164
    local bx, bw = right and 5 or (pad + RD + 5), 154           -- 條欄：41／5 起、寬 154
    local top, HP, MP = 20, 10, 6
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = -top, w = bw, h = HP, barAlpha = 1, ticks = 10,
                     texts = {
                         TextDef{ pattern = "[perchp]", x = rx - bx, y = top - pad, w = RD, h = RD, size = 13,
                                  justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, boxAlpha = 0.5,
                                  boxPad = 0 },
                     } })
    Put(els.mpbar, { x = bx, y = -(top + HP - 1), w = bw, h = MP, texts = {}, level = 2 })
    -- 名字靠讀數窗那一端、寬 100；另一端的小字（玩家目前血量／目標等級與分類）寬 50
    local near = right and "RIGHT" or "LEFT"
    local far  = right and "LEFT" or "RIGHT"
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (bx + bw - 1 - 100) or (bx + 1), y = -4, w = 100, h = 14,
                 size = 12, justifyH = near, justifyV = "MIDDLE" },
        TextDef{ pattern = right and "[difficulty:level][difficulty:classification]" or "[curhp]",
                 x = right and (bx + 1) or (bx + bw - 1 - 50), y = -4, w = 50, h = 14, size = 10,
                 justifyH = far, justifyV = "MIDDLE", color = GRAY_TEXT },
        StatusText(unitKey, bx, -4, bw, 14, 11),
    }
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw })
end

local function GaugeParty(u)
    local els = u.elements
    local W, H, pad, RD = P_W, 34, 4, 26
    local bx, bw = pad + RD + 4, P_W - (pad + RD + 4) - 4       -- 34、122
    local top, HP, MP = 17, 8, 6
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = -top, w = bw, h = HP, barAlpha = 1, ticks = 4,
                     texts = {
                         TextDef{ pattern = "[perchp]", x = pad - bx, y = top - pad, w = RD, h = RD, size = 11,
                                  justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, boxAlpha = 0.5,
                                  boxPad = 0 },
                     } })
    Put(els.mpbar, { x = bx, y = -(top + HP - 1), w = bw, h = MP, texts = {}, level = 2 })
    -- 職責 12 見方在條欄左上；名字接在後面
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -3, w = bw - 14 - 2, h = 13, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, -3, bw, 13, 10),
    }
    Icon(els, "role", bx, -3.5, 12)
    PartyTail(u, H, { cx = bx, cw = bw })
end

------------------------------------------------------------
-- 掛牌（plaque）
--
-- 橫幅頭像當底，名字裝在職業色邊的名牌裡、故意凸出頭像的外側上角（玩家／寵物／隊伍左上、目標／專注右上）；
-- 百分比是一顆黑邊小籤，別在頭像另一側的下角、壓著血條的邊。血條四格刻度。
--   大框 200 × 51：頭像 34、血條 14（-33..-47）、能量條 5（-46..-51）；名牌 96 × 16（凸出框頂 7、框側 4）、
--                  小籤 44 × 15（-22..-37，凸出框側 4）
--   窄框 120 × 30：頭像 20、血條 9（-19..-28）、能量條 3（-27..-30）；名牌 70 × 13（凸出 6／3），百分比壓在血條裡
--   隊伍 160 × 37：頭像 24、血條 11（-23..-34）、能量條 4（-33..-37）；名牌 84 × 14、小籤 40 × 14
-- 框上方的減益列往上讓到名牌之上（y = 名牌凸出的高 ＋ 3）。
-- 名牌與小籤是掛在框上的牌子，唱法時要留在施法條**上面**（使用者定案 2026-12-01）：施法條蓋住整片橫幅，
-- 文字一般在它底下（覆蓋層 10／11 < 施法條 12，子框到 16）⇒ 這兩個牌子放 17（同觀察鈕那一階，見 Core/DB.lua）。
-- v32 遷移把已經套用掛牌的存檔一起改（Core/DB.lua）。
------------------------------------------------------------
local PLATE_LEVEL = 17
Styles.PLATE_LEVEL = PLATE_LEVEL
local function PlaqueBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local PT, HP, MP = narrow and 20 or 34, narrow and 9 or 14, narrow and 3 or 5
    local H = PT + HP + MP - 2                     -- 51／30
    local NW, NH, up, out = narrow and 70 or 96, narrow and 13 or 16, narrow and 6 or 7, narrow and 3 or 4
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local hpTexts
    if narrow then
        hpTexts = { TextDef{ pattern = "[perchp]%", x = right and 3 or -3, y = 0, w = W, h = HP, size = 9,
                             justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE" } }
    else
        -- 小籤在名牌的對角：玩家右下（x = 200 - 44 + 4 = 160）、目標左下（x = -4）；
        -- 目前血量壓在血條裡、靠名牌那一端
        hpTexts = {
            TextDef{ pattern = "[curhp]", x = right and -4 or 4, y = 0, w = W, h = HP, size = 10,
                     justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE", color = GRAY_TEXT },
            PctChip(right and -out or (W - 44 + out), -22, PT - 1, 44, 15, 12, false, 0.85),
        }
        hpTexts[2].level = PLATE_LEVEL
    end
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, ticks = 4, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - NW + out) or -out, y = up, w = NW, h = NH,
                 size = narrow and 10 or 11, justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true,
                 level = PLATE_LEVEL },
        StatusText(unitKey, 0, 0, W, PT, narrow and 10 or 12),
    }
    if not narrow then
        -- 等級（玩家）／等級與分類（目標）：頭像下緣、靠名牌那一側
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and (W - 4 - 100) or 4, y = -(PT - 14), w = 100, h = 12, size = 10,
            justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在橫幅上；團標放沒有名牌的那個上角
    BigTail(u, unitKey, W, H, { cy = 0, ch = PT, rtx = right and 4 or (W - 24) })
    -- 框上方的減益列讓開名牌（專注目標的兩排本來就在框下方）
    if unitKey ~= "focus" then Aura(els, "debuffs", { y = up + 3 }) end
    -- 玩家框左上角的狀態與隊長圖示（經典跨在框頂左端）正好是名牌的位置 ⇒ 搬到名牌正上方
    if unitKey == "player" then
        Icon(els, "status", 0, up + 15, 14)
        Icon(els, "leader", 18, up + 13, 12)
    end
end

local function PlaqueParty(u)
    local els = u.elements
    local W, PT, HP, MP = P_W, 24, 11, 4
    local H = PT + HP + MP - 2                     -- 37
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local chip = PctChip(W - 40 + 4, -13, PT - 1, 40, 14, 11, false, 0.85)
    chip.level = PLATE_LEVEL
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, ticks = 4, texts = { chip } })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = -4, y = 6, w = 84, h = 14, size = 10,
                 justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, level = PLATE_LEVEL },
        StatusText("party", 0, 0, W, PT, 10),
    }
    -- 職責 12 見方接在名牌右邊（-4 + 84 + 3 = 83），跟名牌同高
    Icon(els, "role", 83, 5, 12)
    PartyTail(u, H, { cy = 0, ch = PT })
    Aura(els, "debuffs", { y = 6 + 3 })
end

------------------------------------------------------------
-- 頭像方塊（token）
--
-- 每個單位是一張直的牌：名字一行在最上面、方形頭像、血條與能量條貼在頭像底下。
-- （名字不放最下面：玩家框底下掛著魔力小條與資源條，從能量條底邊起算。）
--   大框  56 × 79：名字 13（文字框比牌寬：-20 起、寬 96）、頭像 56（-13..-69）、血條 8（-68..-76）、能量條 4（-75..-79）
--   窄框  40 × 60：名字 12（-20 起、寬 80）、頭像 40（-12..-52）、血條 7（-51..-58）、能量條 3（-57..-60）
--   隊伍  56 × 79：同大框，名字只比牌寬一點（-3 起、寬 62）；四格**橫排**、間隔 8（STYLE_FORCE）
-- 百分比壓在頭像右下角。牌太窄，施法條放不進去 ⇒ 一條比牌寬的細條浮在牌的**上方**、水平置中
-- （同專注目標經典的施法條）；本來在框上方的減益列再往上讓到 y = 20。
-- 首領框不用這個排法（五張牌直排加上各自的施法條太佔位置）⇒ 用徽章的。
-- 「某某的目標」沒有頭像：名字與兩條對齊主框的條（在整張牌的最底下那一段）；
-- 隊伍的目標改貼在每一格正下方（STYLE_ANCHOR）、寬度同牌寬。
------------------------------------------------------------
local TOKEN_CB_W = { big = 140, narrow = 120 }
local function TokenCore(u, unitKey, W, T, HP, MP, nameX, nameW, small)
    local els = u.elements
    local H = T + W + HP + MP - 2
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, -T, W, W)
    local ph = small and 12 or 14
    Put(els.hpbar, { x = 0, y = -(T + W - 1), w = W, h = HP, barAlpha = 1,
                     texts = {
                         -- 頭像右下角：相對血條 TOPLEFT 往上 ph（+1 讓開共用的那 1px）
                         TextDef{ pattern = "[perchp]%", x = -2, y = ph + 1, w = W, h = ph, size = small and 10 or 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + W + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = nameX, y = 0, w = nameW, h = T, size = small and 10 or 11,
                 justifyH = "CENTER", justifyV = "MIDDLE" },
        StatusText(unitKey, 0, -T, W, W - ph, small and 9 or 10),
    }
    return H
end

local function TokenBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W, T = narrow and 40 or 56, narrow and 12 or 13
    local H
    if narrow then H = TokenCore(u, unitKey, W, T, 7, 3, -20, 80, true)
    else H = TokenCore(u, unitKey, W, T, 8, 4, -20, 96, false) end
    -- 觀察按鈕／PvP：照 OuterIcons 的左右規則，垂直對齊頭像頂
    BigTail(u, unitKey, W, H, { rtx = 2, inspectY = -T, pvpY = -T })
    -- 施法條：浮在牌上方、水平置中（FocusCastbar：高 14、下緣離框頂 2）
    if els.castbar then
        local cw = narrow and TOKEN_CB_W.narrow or TOKEN_CB_W.big
        FocusCastbar(els.castbar, cw)
        els.castbar.x = -(cw - W) / 2
    end
    -- 框上方的減益列讓到施法條之上（專注目標的兩排本來就在框下方）。
    -- 寵物例外：寵物的目標貼在寵物框上方 22，減益再往上會壓到它 ⇒ 兩排都放框下方（減益在上、增益在下）
    if unitKey == "pet" then
        Aura(els, "debuffs", { y = -(H + 4) })
        Aura(els, "buffs",   { y = -(H + 4) - 19 - 4 })
    elseif unitKey ~= "focus" then
        Aura(els, "debuffs", { y = 20 })
    end
    if not narrow then
        -- 團標收進頭像左上角內側（框頂是名字與施法條）
        Icon(els, "raidtarget", 2, -(T + 2), 16)
    end
end

local function TokenParty(u)
    local els = u.elements
    local W, T = 56, 13
    local H = TokenCore(u, "party", W, T, 8, 4, -3, W + 6, false)
    PartyTail(u, H)
    -- 橫排：一排光環只放得下三顆 18（3 × 18 ＋ 2 ＝ 56），最多兩排
    Aura(els, "debuffs", { x = 0, y = 4, w = 18, h = 18, perRow = 3, maxCount = 6 })
    Aura(els, "buffs",   { x = 0, y = -(H + 4), w = 18, h = 18, perRow = 3, maxCount = 6 })
    -- 重要減益與減傷（只有這兩排是 2026-12-06 加的，Styles.OWN_AURA_ROWS；其餘欄位照舊）：
    --   重要減益接手減益列的位置（框上方 y 4、往上長、x 0 起），圖示縮到 17、間距 2 ⇒ 3 × 17 ＋ 2 × 2 ＝ 55 ≤ 56（照抄減益列的 20 會凸出框外）
    --   減傷不壓頭像：疊在重要減益那一排的上面、右緣對齊牌的右緣往左長（RLBT：x ＝ 右緣、y ＝ 底）
    --     底 ＝ 4 ＋ 17 ＋ 2 ＝ 23、12 × 18 ⇒ 23..41；兩顆 56 − (2 × 12 ＋ 1) ＝ 31..56
    Aura(els, "important",  { x = 0, y = 4, w = 17, h = 17, spacing = 2, centerOn = 0, growth = "LRBT" })
    Aura(els, "defensives", { x = W, y = 4 + 17 + 2, w = 12, h = 18, spacing = 1, growth = "RLBT" })
    -- 施法條（預設關）：頭像最底下那一條 14 高
    if els.castbar then
        RectCastbar(els.castbar, 0, -(T + W - 14), W, 14, true)
        Put(els.castbar.castTarget, { x = -2, y = 0, w = W, h = 10, justifyV = "TOP" })
    end
    -- 小圖示全部收進頭像（左右都是隔壁的牌）：職責左上、隊長右上、團標左下
    Icon(els, "role", 2, -(T + 2), 12)
    Icon(els, "leader", W - 12, -(T + 2), 10)
    Icon(els, "raidtarget", 2, -(T + W - 16), 14)
end

-- 頭像方塊裡隊伍的目標：貼在每一格正下方、寬度同牌寬，只有名字一行與兩條（不照主框那 79 高）
local TOKEN_PT_HOST = {
    frame = { h = 24 },
    elements = { hpbar = { y = -13, h = 8, texts = {} }, mpbar = { y = -20, h = 4 }, texts = {} },
}

-- 給後面的樣式檔取回（Styles.Kit）
Kit.TabBig = TabBig
Kit.TabParty = TabParty
Kit.RosterBig = RosterBig
Kit.RosterParty = RosterParty
Kit.PanelBig = PanelBig
Kit.PanelParty = PanelParty
Kit.SegmentedBig = SegmentedBig
Kit.SegmentedParty = SegmentedParty
Kit.MastheadBig = MastheadBig
Kit.MastheadParty = MastheadParty
Kit.GaugeBig = GaugeBig
Kit.GaugeParty = GaugeParty
Kit.PlaqueBig = PlaqueBig
Kit.PlaqueParty = PlaqueParty
Kit.TokenBig = TokenBig
Kit.TokenParty = TokenParty
Kit.TOKEN_PT_HOST = TOKEN_PT_HOST
