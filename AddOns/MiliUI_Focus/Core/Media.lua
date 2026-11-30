------------------------------------------------------------
-- 媒體：在地化字型、施法條材質、音效播放
------------------------------------------------------------
local _, ns = ...

ns.Media = {}
local M = ns.Media

M.WHITE8X8 = "Interface\\BUTTONS\\WHITE8X8"

-- 可斷法發光的柔邊貼圖（八格 backdrop edge 排法、白底、內緣不透明外緣透明），交給共用發光引擎的 BarGlow。
-- 跟冷卻管理器的 Media/shadow-edge.png 是同一張（那邊由 .claude/skills/miliui-cdm-shape-masks 的腳本產生）：
-- 要改就改那邊的腳本、重產之後複製過來，不要手改這張
M.GLOW_EDGE = "Interface\\AddOns\\MiliUI_Focus\\Media\\glow-edge.png"

-- 預設字型＝暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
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

------------------------------------------------------------
-- 施法條材質：沿用套組原本的自動挑選（有 SharedMedia 用它的 normTex，
-- 其次 DBM 的計時條材質，都沒有就用白貼圖）。這裡不做成選項——
-- 一條 22px 高的施法條看不出材質差異，多一個下拉只是多一個要維護的東西。
------------------------------------------------------------
local barTexture
function M.BarTexture()
    if barTexture then return barTexture end
    if C_AddOns.IsAddOnLoaded("SharedMedia") then
        barTexture = "Interface\\AddOns\\SharedMedia\\statusbar\\normTex"
    elseif C_AddOns.IsAddOnLoaded("DBM-StatusBarTimers") then
        barTexture = "Interface\\AddOns\\DBM-StatusBarTimers\\textures\\default.blp"
    else
        barTexture = M.WHITE8X8
    end
    return barTexture
end

------------------------------------------------------------
-- 音效：數字 = 暴雪 SoundKit ID，字串 = LibSharedMedia 註冊名
------------------------------------------------------------
function M.PlaySoundValue(sound)
    if not sound then return end
    local num = tonumber(sound)
    if num then
        PlaySound(num, "Master")
    elseif type(sound) == "string" then
        local lsm = LSM()
        if lsm then
            local path = lsm:Fetch("sound", sound, true)
            if path then PlaySoundFile(path, "Master") end
        end
    end
end
