------------------------------------------------------------
-- MasqueBlizzBars 啟用時，自動勾選編輯模式「快捷列 1 → 隱藏快捷列美術」
--
-- MasqueBlizzBars 把暴雪快捷列的按鈕交給 Masque 換膚。主快捷列的美術
-- （底板、分隔線、兩端的獅鷲／端蓋）是照暴雪原本的按鈕尺寸畫的，按鈕換了
-- 樣式之後會跟底板對不上，所以這兩樣要一起開：有 MasqueBlizzBars 就把
-- `Enum.EditModeActionBarSetting.HideBarArt` 設成 1。
--
-- 做法：只走 `C_EditMode` 的 C API ——
--   `GetLayouts()` 拿一份新的版面表 → 改目前版面裡主快捷列的那一筆設定值 →
--   `SaveLayouts()` 存回去 → `SetActiveLayout(同一個 index)` 請客戶端重發
--   `EDIT_MODE_LAYOUTS_UPDATED`，暴雪自己的處理器（secure）會重讀並套用。
--   **不寫 `EditModeManagerFrame`／`MainActionBar` 的任何欄位**（`hideBarArt`
--   是暴雪自己在 secure 流程裡算的，插件一寫整條快捷列就髒了）。
--   重發事件那一步如果客戶端沒理（同一個 index），值也已經存進版面，
--   `/reload` 或下次登入就生效。
--
-- 每一步都先偵測 API 在不在（列舉、函式、設定那一筆），缺任何一樣就整支
-- 不動 —— 哪個客戶端／哪一版沒有這個選項都不會報錯，之後補上了會自己生效。
--
-- 動不了的情況（都是靜靜跳過）：
--   * 目前用的是暴雪預設版面（「現代」「經典」）：預設版面不能存，暴雪自己
--     的介面也是要玩家先另存一份。換成自己的版面之後就會套用。
--   * 戰鬥中：套版面會動到保護框，等脫戰再做。
--   * 編輯模式開著：玩家正在改，不搶。
--
-- **每個版面只做一次**，記在 `MiliUI_DB.masqueBlizzBarsBarArtDone`（帳號版面記
-- 版面名，角色版面再加角色名）。看到已經是勾選的也算做過 —— 之後玩家自己取消
-- 勾選，我們不會再把它勾回去。
-- 完全不要這個行為：`/run MiliUI_DB.masqueBlizzBarsKeepBarArt = true`
------------------------------------------------------------
local AddonName, _ = ...
if AddonName ~= "MiliUI" then return end

local TARGET_ADDON = "MasqueBlizzBars"

-- 這個客戶端有沒有這個選項、有沒有我們要用的 API。少一樣就回 nil。
local function GetIDs()
    if not (C_EditMode and C_EditMode.GetLayouts and C_EditMode.SaveLayouts) then return end
    if not (Enum and Enum.EditModeSystem and Enum.EditModeActionBarSetting
        and Enum.EditModeActionBarSystemIndices and Enum.EditModeLayoutType) then return end

    local system   = Enum.EditModeSystem.ActionBar
    local mainBar  = Enum.EditModeActionBarSystemIndices.MainBar
    local setting  = Enum.EditModeActionBarSetting.HideBarArt
    local preset   = Enum.EditModeLayoutType.Preset
    if system == nil or mainBar == nil or setting == nil or preset == nil then return end

    -- 存檔時暴雪是「預設版面在前、玩家版面在後」整包送，activeLayout 也是照這個順序算
    if not (EditModePresetLayoutManager and EditModePresetLayoutManager.GetCopyOfPresetLayouts) then return end

    return system, mainBar, setting, preset
end

local function IsTargetLoaded()
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return isLoaded and isLoaded(TARGET_ADDON) or false
end

-- 在版面裡找主快捷列的 HideBarArt 那一筆設定
local function FindSetting(layout, system, mainBar, setting)
    if type(layout) ~= "table" or type(layout.systems) ~= "table" then return end
    for _, systemInfo in ipairs(layout.systems) do
        if systemInfo.system == system and systemInfo.systemIndex == mainBar
            and type(systemInfo.settings) == "table" then
            for _, settingInfo in ipairs(systemInfo.settings) do
                if settingInfo.setting == setting then
                    return settingInfo
                end
            end
            return
        end
    end
end

-- 做過的版面：[版面類型:版面名(:角色)] = true，跟著存檔走
local function DoneTable()
    MiliUI_DB = MiliUI_DB or {}
    local done = MiliUI_DB.masqueBlizzBarsBarArtDone
    if type(done) ~= "table" then
        done = {}
        MiliUI_DB.masqueBlizzBarsBarArtDone = done
    end
    return done
end

local function LayoutKey(layout)
    local key = tostring(layout.layoutType) .. ":" .. tostring(layout.layoutName)
    -- 角色版面各角色各一份，同名也不是同一個
    if Enum.EditModeLayoutType.Character and layout.layoutType == Enum.EditModeLayoutType.Character then
        key = key .. ":" .. (UnitGUID("player") or "?")
    end
    return key
end

local waitingCombat = false
local queued = false

local function Apply()
    if MiliUI_DB and MiliUI_DB.masqueBlizzBarsKeepBarArt then return end
    if not IsTargetLoaded() then return end

    local system, mainBar, setting, preset = GetIDs()
    if not system then return end

    if InCombatLockdown() then
        waitingCombat = true
        return
    end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end

    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok or type(info) ~= "table" or type(info.layouts) ~= "table"
        or type(info.activeLayout) ~= "number" then return end

    -- 照暴雪 `UpdateLayoutInfo` 的排法把預設版面接在前面
    local okPreset, layouts = pcall(EditModePresetLayoutManager.GetCopyOfPresetLayouts, EditModePresetLayoutManager)
    if not okPreset or type(layouts) ~= "table" then return end
    for _, layout in ipairs(info.layouts) do
        layouts[#layouts + 1] = layout
    end
    info.layouts = layouts

    local active = layouts[info.activeLayout]
    if not active or active.layoutType == preset then return end

    local settingInfo = FindSetting(active, system, mainBar, setting)
    if not settingInfo then return end

    local done, key = DoneTable(), LayoutKey(active)
    if done[key] then return end
    done[key] = true
    if settingInfo.value == 1 then return end

    settingInfo.value = 1
    if not pcall(C_EditMode.SaveLayouts, info) then return end

    -- 請客戶端重發 EDIT_MODE_LAYOUTS_UPDATED，讓暴雪自己重讀、套用
    if C_EditMode.SetActiveLayout then
        pcall(C_EditMode.SetActiveLayout, info.activeLayout)
    end
end

-- 事件當下暴雪自己的處理器可能還沒跑完（登入時它還會順手 reconcile、存檔），
-- 一律排到下一幀再讀
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Apply()
    end)
end

local watcher = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "EDIT_MODE_LAYOUTS_UPDATED",
    "PLAYER_SPECIALIZATION_CHANGED",   -- 各專精可以綁不同版面
    "PLAYER_REGEN_ENABLED",
}) do
    -- 不認得的事件名 RegisterEvent 會直接報錯，哪個客戶端少一個都不該拖垮整支
    pcall(watcher.RegisterEvent, watcher, event)
end
watcher:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_REGEN_ENABLED" then
        if not waitingCombat then return end
        waitingCombat = false
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" and unit ~= "player" then
        return
    end
    Queue()
end)
