------------------------------------------------------------
-- 媒體：在地化字型與強調色
--
-- 零資產檔：字型走暴雪內建路徑，貼圖只用 WHITE8X8 與內建圖示。
-- 這支插件沒有「玩家自選字型」的設定，所以不接 LibSharedMedia。
------------------------------------------------------------
local _, ns = ...

ns.Media = {}
local M = ns.Media

-- 預設字型＝暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
M.DEFAULT_FONT = DEFAULT_FONT

-- 共用層只會用無參數的形式；留著 token 參數是為了跟其他插件的 Env 契約同形
function M.Font(_token)
    return DEFAULT_FONT
end

------------------------------------------------------------
-- 強調色 = 玩家職業色（設定介面的邊框與分頁高亮、面板的 1px 邊）
--
-- ⚠ classFile 在 12.1 可能是秘密值，查表前一律先擋 ——
--   RAID_CLASS_COLORS[secret] 會丟 "cannot be indexed with secret keys"。
--   不過 player token 讀職業是安全的，這裡只是保險。
------------------------------------------------------------
local issecret = ns.Secret.IsSecret

local ar, ag, ab = 0.7, 0.7, 0.7
do
    local cls = ns.playerClass
    if cls and cls ~= "" and not issecret(cls) then
        local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[cls]) or RAID_CLASS_COLORS[cls]
        if c then ar, ag, ab = c.r, c.g, c.b end
    end
end

function M.Accent()
    return ar, ag, ab
end
