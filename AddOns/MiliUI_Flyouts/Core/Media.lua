------------------------------------------------------------
-- 媒體：字型、貼圖路徑、各動作種類的後備圖示
--
-- 這支插件不出自己的圖：「+」、箭頭、十字一律用 CreateLine 畫（線粗 P.Scale，
-- 跟按鈕一起縮放；.claude/notes/wow-1px-border-rules.md 第 6 點），底與邊用白貼圖上色。
-- 外觀「暴雪原生」要借的 atlas 由 Modules/Skin.lua 先問 C_Texture.GetAtlasInfo 再用。
------------------------------------------------------------
local _, ns = ...

ns.Media = {}
local M = ns.Media

M.WHITE8X8 = "Interface\\Buttons\\WHITE8X8"
M.ADDON_ICON = "Interface\\Icons\\INV_Misc_Bag_EnchantedRunecloth"
M.QUESTION = 134400   -- INV_Misc_QuestionMark：圖示拿不到（秘密、資料未到、已刪除）時的後備

-- 各種類拿不到圖示時的後備圖（也是「自動 flyout 空了」那張灰圖的來源之一）
M.KIND_ICON = {
    spell        = 134400,
    item         = 134400,
    macro        = 134400,
    mount        = "Interface\\Icons\\Ability_Mount_RidingHorse",
    battlepet    = "Interface\\Icons\\INV_Box_PetCarrier_01",
    equipmentset = "Interface\\Icons\\INV_Chest_Chain",
    outfit       = "Interface\\Icons\\INV_Chest_Cloth_17",
}

-- 預設字型＝暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（依語系設好）。
-- ⚠ 不要寫死 FRIZQT__：中文／韓文會變方框、俄文變錯字。全域是 nil 才退回
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function LSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end
M.LSM = LSM

-- token → 字型路徑；nil / "default" = 在地化字型
function M.Font(token)
    if not token or token == "default" or token == "DEFAULT" then return DEFAULT_FONT end
    local lsm = LSM()
    if lsm then
        local path = lsm:Fetch("font", token, true)
        if path then return path end
    end
    return DEFAULT_FONT
end

-- 快捷鍵與數量文字用暴雪快捷列同一個字型物件（玩家換過字型的插件會一起跟著走）
M.HOTKEY_FONT = "NumberFontNormalSmallGray"
M.COUNT_FONT  = "NumberFontNormal"
