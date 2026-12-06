------------------------------------------------------------
-- tooltip 字型：寫全域字型物件（接觸面清單第 7 條）
--
-- GameTooltipHeaderText / GameTooltipText / Tooltip_Small 是所有 tooltip 共用的
-- 字型物件，改字型只有這一條路（業界標準做法）。一次性 + 設定變更時寫入，
-- 不在任何顯示路徑上重複寫。
--
-- ⚠ 選的是 LibSharedMedia 字型時，登記它的插件可能比我們晚載入（SharedMedia、Platynator
-- 字母序都排在後面）：ADDON_LOADED 當下查不到 ⇒ Media.Font 退回預設字型，存檔值沒變、
-- 設定頁照樣顯示新字型，/reload 後就「自己跳回去」（2026-12-07 玩家回報）。
-- 所以登入時再套一次（Hooks.lua 的 PLAYER_LOGIN），之後 LSM 每登記一支字型、
-- 名字是設定中的那支就重套（隨選載入的插件更晚才登記）。
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

ns.Fonts = {}
local Fonts = ns.Fonts

-- 載入時記下暴雪預設，"default" 就還原成這組
local defHeaderFont, defHeaderSize, defHeaderFlag = GameTooltipHeaderText:GetFont()
local defBodyFont, defBodySize, defBodyFlag = GameTooltipText:GetFont()

-- SetFont 第三參數只吃特定 flag；"NORMAL" 不合法，"default" 還原預設
local function NormalizeFlag(flag, defaultFlag)
    if type(flag) ~= "string" or flag == "" then return defaultFlag end
    if flag == "default" then return defaultFlag end
    if flag == "NORMAL" then return "" end
    return flag
end

-- LSM 晚登記的字型：名字對上設定中的標題／內文字型就重套。
-- LSM 本身也可能比我們晚載入，所以每次 Apply 都試著掛一次（掛上就不再掛）
local watching = false
local function WatchLSM()
    if watching then return end
    local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not lsm then return end
    watching = true
    lsm.RegisterCallback(Fonts, "LibSharedMedia_Registered", function(_, mediatype, key)
        if mediatype ~= "font" or not ns.db then return end
        local g = ns.db.general
        if key == g.headerFont or key == g.bodyFont then Fonts.Apply() end
    end)
end

function Fonts.Apply()
    if not ns.db then return end
    WatchLSM()
    local g = ns.db.general

    local headerFont = (g.headerFont == "default") and defHeaderFont or Media.Font(g.headerFont)
    local headerSize = (tonumber(g.headerFontSize) or 0) > 0 and g.headerFontSize or defHeaderSize
    GameTooltipHeaderText:SetFont(headerFont, headerSize, NormalizeFlag(g.headerFontFlag, defHeaderFlag))
    GameTooltipHeaderText:SetShadowOffset(1, -1)
    GameTooltipHeaderText:SetShadowColor(0, 0, 0, 0.9)

    local bodyFont = (g.bodyFont == "default") and defBodyFont or Media.Font(g.bodyFont)
    local bodySize = (tonumber(g.bodyFontSize) or 0) > 0 and g.bodyFontSize or defBodySize
    GameTooltipText:SetFont(bodyFont, bodySize, NormalizeFlag(g.bodyFontFlag, defBodyFlag))
    GameTooltipText:SetShadowOffset(1, -1)
    GameTooltipText:SetShadowColor(0, 0, 0, 0.9)

    if Tooltip_Small then
        Tooltip_Small:SetShadowOffset(1, -1)
        Tooltip_Small:SetShadowColor(0, 0, 0, 0.9)
    end
end
