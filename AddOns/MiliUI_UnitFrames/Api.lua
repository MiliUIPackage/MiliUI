------------------------------------------------------------
-- 對外出口：slash、AddonCompartment、MiliUI 整合入口
------------------------------------------------------------
local _, ns = ...

local L = ns.L

-- 設定介面入口（委派給 Options 模組；本檔在 TOC 最後載入，不可直接覆寫）
function ns.OpenOptions(tabId)
    if ns.Options and ns.Options.Open then
        ns.Options.Open(tabId)
    else
        print("|cff4DD2FF" .. L["[MiliUI UF]"] .. "|r " .. L["Options UI failed to load."])
    end
end

-- MiliUI 設定面板與其他插件呼叫的全域入口
function MiliUI_OpenUnitFrameSettings()
    ns.OpenOptions()
end

------------------------------------------------------------
-- 公開 API：給其他插件問（全域表 MiliUI_UnitFrames）
--
-- ⚠ **契約**：回傳形狀之後不改。呼叫端要處理「本插件沒載入」（表不存在）。
------------------------------------------------------------
MiliUI_UnitFrames = MiliUI_UnitFrames or {}

-- 暴雪的玩家施法條是不是被我們解了事件（玩家框的施法條元件有建出來、隱藏流程跑過）。
-- 布林。**單向**：Core/HideBlizzard.lua 沒有還原路徑，一旦為真就維持到 /reload
-- （之後在設定裡關掉施法條也一樣 —— 暴雪那條要 /reload 才回來）。
-- 別的插件取消「隱藏暴雪施法條」、要把事件原樣裝回去之前先問這支：為真就別裝。
function MiliUI_UnitFrames.HidesPlayerCastBar()
    return ns.playerCastBarHidden == true
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。
-- 直接往全域表塞而不是呼叫 MiliUI 的函式：兩邊沒有相依宣告，載入順序不保證，
-- 而且玩家可能只裝這支、根本沒有 MiliUI 套組。接口說明見 MiliUI/Menu.lua。
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "unitframes",
    text    = L["MiliUI Unit Frames"],
    icon    = "Interface\\Icons\\inv_pet_riverotter_red",
    order   = 10,
    OnClick = function() ns.OpenOptions() end,
}

-- 小地圖旁插件選單（AddonCompartment）
function MiliUIUF_OnAddonCompartmentClick()
    ns.OpenOptions()
end

SLASH_MILIUIUF1 = "/muf"
SlashCmdList.MILIUIUF = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "reset" then
        ns.DB.ResetAll()
    elseif msg == "debug" then
        ns.Debug.Run()
        ns.Debug.Secret()        -- 秘密數字畫在畫面上（印不出來）
    elseif msg == "secret" then
        ns.Debug.Secret()
    elseif msg == "bench" then
        ns.Debug.Bench()
    elseif msg == "rebase" then
        -- 不看版本簽章，強制拿現在的樣式對一次基準（開發中改了樣式數字、版本號還沒 bump 時用）
        local db = MiliUI_UnitFrames_DB
        local prof = db and db.profiles and db.profiles[ns.profileName]
        if InCombatLockdown() or not (prof and ns.Styles and ns.Styles.RebaseProfile) then
            print("|cff4DD2FFMiliUI UnitFrames|r 現在不能對（戰鬥中或設定檔還沒載入）")
        else
            local report = ns.Styles.RebaseProfile(prof, true) or {}
            local n = 0
            for key, c in pairs(report) do
                n = n + c
                ns.ApplySettings(key)
            end
            print("|cff4DD2FFMiliUI UnitFrames|r 樣式基準對完，跟上 " .. n .. " 格")
        end
    elseif msg == "watch" then
        -- 換目標漏畫的看門狗（Units.lua 的 WatchDirect）：預設關，要抓的時候才開
        local on = ns.ToggleWatchdog()
        print("|cff4DD2FFMiliUI UnitFrames|r 看門狗：" .. (on and "開（目標／專注框每 0.5 秒比一次 GUID，結果在 /muf debug 的時間線）" or "關"))
    elseif msg == "maxhp" then
        ns.Debug.MaxHP()
    elseif msg == "maxhp clear" then
        ns.Debug.MaxHP(true)
    elseif msg == "cam" or msg:find("^cam%s") then
        -- 頭像鏡頭的種族×性別校正（Elements/Portrait.lua 的 ns.PortraitCam）
        ns.PortraitCam((msg:gsub("^cam%s*", "")))
    else
        ns.OpenOptions()
    end
end
