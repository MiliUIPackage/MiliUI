------------------------------------------------------------
-- 把暴雪編輯模式版面裡殘留的容器名字清掉
--
-- 舊版本（2026-10-03 之前）在暴雪 SetPoint 檢視器的當下就把它釘回容器，暴雪下一行讀錨點時
-- 讀到的是我們的容器，"MiliUICDM_Bar_<key>" 就被存進玩家的編輯模式版面（Bars.PinViewerSoon 的註解）。
-- 存進去的東西不會自己消失：
--   * 插件開著：登入、離開編輯模式時暴雪套版面要照名字找框，每次都在暴雪的執行流程裡讀到我們的全域
--     （taint 記錄洗一排「while reading global MiliUICDM_Bar_essential」）。
--   * 插件關掉：名字解不到，開編輯模式就報「Couldn't find region named …」、檢視器沒有錨點。
--
-- 這裡把那幾筆錨點換成等效的 UIParent 錨點再存回去。只走 C_EditMode 的 C API
-- （GetLayouts 拿到的是全新的一份 → 改 → SaveLayouts → SetActiveLayout 請暴雪重讀），
-- 暴雪記憶體裡的版面表一個欄位都不寫。
--
-- 時機：登入後、每次離開編輯模式後（暴雪存檔寫的是它記憶體裡那一份；萬一它沒重讀，
-- 玩家在編輯模式按儲存會把舊名字再寫回去，離開時再清一次）。戰鬥中、編輯模式開著都不做。
-- 沒有髒資料就什麼都不寫。
------------------------------------------------------------
local _, ns = ...

ns.LayoutScrub = {}
local S = ns.LayoutScrub

local PREFIX = "MiliUICDM_Bar_"

local function IsOurs(anchor)
    local rel = type(anchor) == "table" and anchor.relativeTo
    return type(rel) == "string" and rel:sub(1, #PREFIX) == PREFIX
end

-- 一筆版面資訊（C_EditMode.GetLayouts 的回傳；layouts 有沒有接預設版面都可以）就地清理。
-- place(name) → x, y：那個容器現在的左上角相對 UIParent 左上的位移（選用；拿不到就擺正中央）。
-- 只對「目前版面」問 place：別的版面的位置跟現在畫面無關。
-- 回傳清掉幾個系統
function S.Scrub(info, place)
    if type(info) ~= "table" or type(info.layouts) ~= "table" then return 0 end
    local n = 0
    for index, layout in ipairs(info.layouts) do
        if type(layout) == "table" and type(layout.systems) == "table" then
            for _, sys in ipairs(layout.systems) do
                local a1, a2 = sys.anchorInfo, sys.anchorInfo2
                if IsOurs(a1) then
                    local x, y
                    if place and index == info.activeLayout then x, y = place(a1.relativeTo) end
                    if type(x) == "number" and type(y) == "number" then
                        a1.point, a1.relativePoint, a1.offsetX, a1.offsetY = "TOPLEFT", "TOPLEFT", x, y
                    else
                        a1.point, a1.relativePoint, a1.offsetX, a1.offsetY = "CENTER", "CENTER", 0, 0
                    end
                    a1.relativeTo = "UIParent"
                    sys.anchorInfo2 = nil        -- 第二個點是配第一個點撐尺寸用的，第一個點換了就不成對
                    sys.isInDefaultPosition = false
                    n = n + 1
                elseif IsOurs(a2) then
                    sys.anchorInfo2 = nil
                    n = n + 1
                end
            end
        end
    end
    return n
end

-- 容器現在的位置（讀不到、秘密值都回 nil）
local function Place(name)
    local c = _G[name]
    if type(c) ~= "table" or not c.GetLeft then return end
    local ok, x, y = pcall(function()
        local left, top = c:GetLeft(), c:GetTop()
        if not (left and top) or ns.IsSecret(left) or ns.IsSecret(top) then return end
        local w, h = c:GetSize()
        if ns.IsSecret(w) or ns.IsSecret(h) or not w or w <= 1 or not h or h <= 1 then return end   -- 還沒排過版
        local s = c:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return left * s, top * s - UIParent:GetHeight()
    end)
    if ok then return x, y end
end

local function HasAPI()
    return C_EditMode and C_EditMode.GetLayouts and C_EditMode.SaveLayouts
        and EditModePresetLayoutManager and EditModePresetLayoutManager.GetCopyOfPresetLayouts and true or false
end

-- 回傳清掉幾個系統，或 nil, 原因
function S.Run()
    if not HasAPI() then return nil, "api" end
    if InCombatLockdown() then return nil, "combat" end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return nil, "editing" end

    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok or type(info) ~= "table" or type(info.layouts) ~= "table" then return nil, "layouts" end

    -- 先看有沒有髒的（絕大多數玩家沒有）：沒有就不碰
    local dirty = false
    for _, layout in ipairs(info.layouts) do
        for _, sys in ipairs(type(layout) == "table" and type(layout.systems) == "table" and layout.systems or {}) do
            if IsOurs(sys.anchorInfo) or IsOurs(sys.anchorInfo2) then dirty = true break end
        end
        if dirty then break end
    end
    if not dirty then return 0 end

    -- 預設版面接在前面：activeLayout 是照這個順序算的，暴雪自己存檔時交出去的也是這個形狀
    local okPreset, layouts = pcall(EditModePresetLayoutManager.GetCopyOfPresetLayouts, EditModePresetLayoutManager)
    if not okPreset or type(layouts) ~= "table" then return nil, "presets" end
    for _, layout in ipairs(info.layouts) do layouts[#layouts + 1] = layout end
    info.layouts = layouts

    local n = S.Scrub(info, Place)
    if n == 0 then return 0 end
    local okSave = pcall(C_EditMode.SaveLayouts, info)
    if not okSave then return nil, "save" end
    -- 請客戶端重發 EDIT_MODE_LAYOUTS_UPDATED，讓暴雪丟掉記憶體裡那份舊的
    if C_EditMode.SetActiveLayout and type(info.activeLayout) == "number" then
        pcall(C_EditMode.SetActiveLayout, info.activeLayout)
    end
    S.cleaned = (S.cleaned or 0) + n
    return n
end

local pending, waiter
local function Try()
    pending = nil
    local _, why = S.Run()
    if why == "combat" then
        waiter = waiter or CreateFrame("Frame")
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        waiter:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            S.Soon()
        end)
    end
end

function S.Soon()
    if pending then return end
    pending = true
    C_Timer.After(2, Try)
end

if ns.RegisterCallback then
    ns.RegisterCallback("Loaded", "layoutscrub", S.Soon)
    ns.RegisterCallback("EditModeChanged", "layoutscrub", function(active)
        if not active then S.Soon() end
    end)
end
