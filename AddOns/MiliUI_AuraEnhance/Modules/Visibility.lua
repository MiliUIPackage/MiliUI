------------------------------------------------------------
-- 隱藏增益框／減益框：連動暴雪編輯模式自己的「顯示」設定
--
-- 暴雪的光環框本來就有這個設定（`Enum.EditModeAuraFrameSetting.VisibleSetting`：
-- 總是／戰鬥中／隱藏，增益與減益各一份），選隱藏時是暴雪自己把框 Hide 掉。
-- 設定頁的兩個勾選只是替玩家去改那個值，**值存在暴雪的版面裡、我們不另存**：
-- 單一真相在暴雪那邊，玩家在編輯模式改了這裡也跟著對。
--
-- 為什麼不自己藏（解事件、透明度 0、改掛隱藏框）：這兩個是編輯模式管的系統框，
-- 暴雪會照自己的設定把它顯示回來、還有自己的透明度設定；我們動手就是跟它搶，
-- 而且碰過的框會讓暴雪後續的流程帶污染。
--
-- 寫入只走 `C_EditMode` 的 C API（跟套組其他改編輯模式設定的地方同一條路）：
--   `GetLayouts()` → 預設版面接在前面（activeLayout 是照這個順序算的）→ 改那一筆 →
--   `SaveLayouts()` → `SetActiveLayout(同一個 index)` 請暴雪重讀並套用。
--   不寫 EditModeManagerFrame／BuffFrame／DebuffFrame 的任何欄位。
--
-- 改不了的情況回傳原因代號，設定頁印一行說明、勾選彈回原狀：
--   "combat"  戰鬥中（套版面會動到保護框）
--   "editing" 編輯模式開著（玩家正在改，不搶）
--   "preset"  目前用暴雪的預設版面（預設版面不能存，暴雪自己的介面也要先另存）
--   "missing" 這個客戶端沒有這個設定（列舉不在／版面裡找不到那一筆）
------------------------------------------------------------
local _, ns = ...

ns.Visibility = {}
local Visibility = ns.Visibility

local function HasAPI()
    if not (C_EditMode and C_EditMode.GetLayouts and C_EditMode.SaveLayouts) then return false end
    local E = Enum
    if not (E and E.EditModeSystem and E.EditModeSystem.AuraFrame ~= nil
        and E.EditModeLayoutType and E.EditModeLayoutType.Preset ~= nil
        and E.EditModeAuraFrameSystemIndices
        and E.EditModeAuraFrameSetting and E.EditModeAuraFrameSetting.VisibleSetting ~= nil
        and E.AuraFrameVisibleSetting and E.AuraFrameVisibleSetting.Hidden ~= nil
        and E.AuraFrameVisibleSetting.Always ~= nil) then
        return false
    end
    return (EditModePresetLayoutManager and EditModePresetLayoutManager.GetCopyOfPresetLayouts) and true or false
end

-- which："buffs"／"debuffs" → 系統索引
local function SystemIndex(which)
    local indices = Enum.EditModeAuraFrameSystemIndices
    if which == "buffs" then return indices.BuffFrame end
    return indices.DebuffFrame
end

-- 回傳 整包版面資訊, 目前版面, 那一筆設定；任何一步拿不到就回 nil
local function Locate(which)
    if not HasAPI() then return end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok or type(info) ~= "table" or type(info.layouts) ~= "table"
        or type(info.activeLayout) ~= "number" then return end

    local okPreset, layouts = pcall(EditModePresetLayoutManager.GetCopyOfPresetLayouts, EditModePresetLayoutManager)
    if not okPreset or type(layouts) ~= "table" then return end
    for _, layout in ipairs(info.layouts) do
        layouts[#layouts + 1] = layout
    end
    info.layouts = layouts

    local active = layouts[info.activeLayout]
    if type(active) ~= "table" or type(active.systems) ~= "table" then return end

    local system, index = Enum.EditModeSystem.AuraFrame, SystemIndex(which)
    local setting = Enum.EditModeAuraFrameSetting.VisibleSetting
    if index == nil then return info, active end
    for _, systemInfo in ipairs(active.systems) do
        if systemInfo.system == system and systemInfo.systemIndex == index
            and type(systemInfo.settings) == "table" then
            for _, settingInfo in ipairs(systemInfo.settings) do
                if settingInfo.setting == setting then
                    return info, active, settingInfo
                end
            end
            break
        end
    end
    return info, active
end

-- 這個框現在是不是設成隱藏。讀不到一律當沒隱藏。
function Visibility.IsHidden(which)
    local _, _, settingInfo = Locate(which)
    return settingInfo ~= nil and settingInfo.value == Enum.AuraFrameVisibleSetting.Hidden
end

-- 回傳 true，或 false, 原因代號
function Visibility.SetHidden(which, hidden)
    if InCombatLockdown() then return false, "combat" end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return false, "editing" end

    local info, active, settingInfo = Locate(which)
    if not info or not settingInfo then return false, "missing" end
    if active.layoutType == Enum.EditModeLayoutType.Preset then return false, "preset" end

    local want = hidden and Enum.AuraFrameVisibleSetting.Hidden or Enum.AuraFrameVisibleSetting.Always
    if settingInfo.value == want then return true end
    settingInfo.value = want

    if not pcall(C_EditMode.SaveLayouts, info) then return false, "missing" end
    -- 請客戶端重發 EDIT_MODE_LAYOUTS_UPDATED，讓暴雪自己重讀、套用
    if C_EditMode.SetActiveLayout then
        pcall(C_EditMode.SetActiveLayout, info.activeLayout)
    end
    return true
end

-- 存進去之後暴雪有沒有真的照做（同一個 index 的 SetActiveLayout 客戶端不一定理）。
-- 只在脫戰時有意義：隱藏＝框不顯示、取消＝框顯示。
function Visibility.Applied(which)
    local frame = (which == "buffs") and BuffFrame or DebuffFrame
    if not frame then return true end
    local ok, shown = pcall(frame.IsShown, frame)
    if not ok or (issecretvalue and issecretvalue(shown)) then return true end
    return (not shown) == Visibility.IsHidden(which)
end
