------------------------------------------------------------
-- MiliUI: Platynator 預設值的事後遷移
-- 只改「還停在舊預設值」的欄位，玩家自己調過的不碰
------------------------------------------------------------

-- 為什麼要有這支：Luxthos_Platynator.lua 的新版預設值只在「還沒有 MiliUI profile」時才匯入；
-- 強制覆蓋開關（MiliUI_PlatynatorForceUpdate）會把玩家的自訂整包蓋掉，不能拿來推一兩個值。
-- 已經在用的玩家要改某個預設值，就在下面 MIGRATIONS 加一筆，並且同時改 Luxthos_Platynator.lua
-- （新玩家走那邊）。重產那份預設值檔時不會動到這支。
--
-- 時機：Platynator 的 TOC 列了 OptionalDeps: MiliUI，所以 MiliUI 先載入、這個框先註冊
-- ADDON_LOADED，事件派到 "Platynator" 時排在它自己的初始化前面 —— 它的存檔這時已經到貨，
-- 改完它初始化直接讀到新值。就算哪天順序反過來，也只是晚一次 /reload 才看到，不會改錯。
-- 新玩家（還沒有 MiliUI profile）這裡什麼都不做：Platynator 隨後匯入的就是新版預設值。
--
-- 旗標記在 PLATYNATOR_CONFIG.MiliUI_Migrations（跟 MiliUI_Version 同一層），跟著資料走：
-- 玩家把 Platynator 存檔整個清掉，重新匯入的已經是新值，不需要再跑。

local PROFILE = "MiliUI"

local function Near(a, b)
    return type(a) == "number" and math.abs(a - b) < 0.001
end

local MIGRATIONS = {
    {
        -- 2026-12-01 友方姓名不換行。永恆版的玩家名字是「名 姓」，名、姓各最多 12 字；
        -- 寬度限制 104% 在繁中字型下只放得下約 9 個中文字，第 10 個起折到第二行。
        -- 改成 0%（不設寬度、照字串長度撐開，永遠單行）。勾了「截短」的玩家是自己選了單行截斷，不動。
        key = "friendlyNameNoWrap",
        run = function(profile)
            local design = type(profile.designs) == "table" and profile.designs["MiliUI (Only Name)"]
            if type(design) ~= "table" or type(design.texts) ~= "table" then return end
            for _, text in ipairs(design.texts) do
                if type(text) == "table" and text.kind == "creatureName"
                    and not text.truncate and Near(text.maxWidth, 1.04) then
                    text.maxWidth = 0
                end
            end
        end,
    },
}

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, _, name)
    if name ~= "Platynator" then return end
    self:UnregisterEvent("ADDON_LOADED")

    local config = PLATYNATOR_CONFIG
    if type(config) ~= "table" or type(config.Profiles) ~= "table" then return end
    local profile = config.Profiles[PROFILE]
    -- 還沒有 MiliUI profile：等 Platynator 匯入新版預設值，旗標留到下次登入再記
    if type(profile) ~= "table" then return end

    if type(config.MiliUI_Migrations) ~= "table" then config.MiliUI_Migrations = {} end
    local done = config.MiliUI_Migrations
    for _, m in ipairs(MIGRATIONS) do
        if not done[m.key] then
            m.run(profile)
            done[m.key] = true
        end
    end
end)
