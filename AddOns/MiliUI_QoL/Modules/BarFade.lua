------------------------------------------------------------
-- MiliUI_QoL: 快捷列／背包列的淡出與滑過顯示
--
-- 暴雪編輯模式點選一條快捷列（或背包列），設定視窗下緣多接一塊面板，裡面兩列：
--
--   顯示方式    一直顯示 ／ 滑鼠移過才顯示 ／ 戰鬥中或滑鼠移過才顯示
--   淡出時透明度  0%～100%（預設 0%；顯示方式不是「一直顯示」才出現）
--
-- 每條列各自設定，存在 `MiliUI_QoL_DB.barFade.bars[<框名>] = { mode, alpha }`。
-- 設計上「顯示方式」是主開關：選下去立刻有效果，透明度只是程度
-- （2026-11-30 使用者定案；前一版是「平時透明度」滑桿＋勾選框，滑桿預設 100% 時
-- 勾選框看起來沒作用）。背包列那一段 2026-11-30 從本體的
-- `MiliUI/Enhance/EditMode_BagsAlpha.lua` 搬來，舊值 `MiliUI_DB.bagsAlpha` 第一次載入時接手。
--
-- 會讓淡出中的列完全顯示的情況：
--   · 滑鼠在那條列上
--   · 游標拿著東西（技能、物品、巨集…要拖上去／丟進背包）
--   · 「戰鬥中或滑鼠移過」模式下人在戰鬥中
--   · 編輯模式開著（才看得到、選得到）；例外是設定視窗正掛在那條列上時照淡出值畫，
--     拉滑桿才預覽得到
--
-- 為什麼是 SetAlpha 不是隱藏：
--   透明度 0 的框照樣吃滑鼠 —— 看不見但按得到、快捷鍵照常，滑過去才有東西可以亮回來。
--   而且這些列都是保護框，戰鬥中 Hide 會被擋；SetAlpha 不是保護函式，什麼時候改都有效。
--   跟暴雪自己的「顯示條列：總是／戰鬥中／非戰鬥／隱藏」是兩層，互不干涉
--   （那個是 Show／Hide，被它藏掉的列我們調透明度也看不到）。
--
-- 為什麼不真的去加一個暴雪設定：
--   `Enum.EditMode…Setting` 是 C 端列舉，版面也是暴雪自己存的（`C_EditMode.SaveLayouts`）。
--   塞一個它不認得的 setting id 進去，輕則被丟掉，重則弄壞整份版面。所以**介面借它的、
--   值自己存**。暴雪的設定列範本也不能直接用：它們的 mixin 在 OnLoad 就把值變更接到
--   `EditModeSystemSettingsDialog:OnSettingValueChanged`（→ 存一個不存在的 setting），
--   所以下拉、滑桿都自己拼一份同外觀的。細節見 .claude/notes/wow-editmode-custom-setting-row.md
--
-- 為什麼是視窗外的面板、不是視窗裡多兩列：
--   2026-11-30 第一版把列塞進 `EditModeSystemSettingsDialog.Settings`（暴雪的 LayoutFrame），
--   暴雪排版讀到我們寫的 layoutIndex，整條「選取系統」的流程跟著髒 → 快捷列的 isSelected
--   髒 → 離開編輯模式後戰鬥中快捷鍵 `ClearAttribute` 被擋、點名本插件（12-01 永恆回報）。
--   所以面板掛 UIParent、錨在視窗外緣，暴雪的框一個子框都不給它多。
--
-- 滑過偵測用自己的小框輪詢 `IsMouseOver`，不去掛按鈕的 OnEnter／OnLeave：那些是保護框上的
-- 暴雪按鈕，而且按鈕之間有間距，逐顆掛會在縫上閃。沒有任何一條列在淡出時輪詢框是藏著的。
--
-- 對暴雪的框只呼叫 SetAlpha／IsMouseOver／IsShown／GetTop／GetBottom（面板錨在設定視窗上），
-- 一個欄位都不寫、一支暴雪的 Lua 都不叫。
------------------------------------------------------------
local _, ns = ...
if ns.legacyCore then return end
local L = ns.L

-- 可以設定的列（全域框名）。名字就是存檔的 key，不要改。
-- 不存在的（別的客戶端沒有那條）自然跳過。
local BAR_NAMES = {
    "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
    "StanceBar", "PetActionBar",
    "BagsBar",
}

local MODES = { "always", "hover", "combat" }
local MODE_TEXT = {
    always = L["Always show"],
    hover  = L["Show on mouseover"],
    combat = L["Show in combat or on mouseover"],
}
local MODE_LABEL  = L["Visibility"]
local ALPHA_LABEL = L["Faded opacity"]

local STEP_PERCENT = 5      -- 滑桿一格 5%
-- 淡入快、淡出慢一點（秒，跑完 0 → 1 整段的時間）
local FADE_IN, FADE_OUT = 0.15, 0.35

-- 尺寸抄暴雪的設定列範本（EditModeSettingDropdownTemplate／SliderTemplate），
-- 面板裡的列才會跟設定視窗裡那幾列等寬等高，上下看起來是同一套。
local ROW_WIDTH, ROW_HEIGHT, ROW_SPACING = 343, 32, 2
local LABEL_WIDTH, SLIDER_WIDTH, DROPDOWN_WIDTH = 100, 200, 225
local PANEL_PAD_Y = 16
local DIALOG_LEVEL = 200    -- 暴雪那個視窗的 frameLevel（XML 寫死的；DIALOG strata）
-- 面板接在設定視窗外緣的順序：MiliUI_Skin 的背包列面板是 20，接在這塊後面
local DOCK_ORDER = 10

------------------------------------------------------------
-- 設定視窗外緣的面板堆疊
--
-- ⚠ 這一段 MiliUI_QoL/Modules/BarFade.lua 與 MiliUI_Skin/Bars/BagsBar.lua 各一份，**兩份要一字不差**
--   （全域表先到先贏，版本號大的蓋過小的；改了要兩邊一起改、DOCK_VERSION 加一）。
--
-- 自己的設定列**不能**掛進 `EditModeSystemSettingsDialog`（或它的 `.Settings`）底下：
-- 兩個都是 LayoutFrame，暴雪每次排版都會讀子框的 layoutIndex／ignoreInLayout，讀到插件
-- 寫的值，那條執行流程就髒了 —— 一路染到 `<快捷列>.isSelected`，離開編輯模式後戰鬥中
-- 快捷鍵的 `UpdatePingAttributes` 被擋（2026-12-01 永恆實例）。所以面板掛 UIParent、
-- 錨在視窗外緣，暴雪的 `Layout`／`UpdateSizeAndAnchors` 一支都不叫。
-- 細節見 .claude/notes/wow-editmode-custom-setting-row.md
--
-- 兩支插件的面板可能同時出現（永恆點背包列：淡出＋正式服樣式），照 order 接成一串，
-- 視窗下面放得下就往下接，放不下改往上。
------------------------------------------------------------
local DOCK_VERSION = 1
local dock = _G.MiliUI_EditDialogDock
if type(dock) ~= "table" then
    dock = { panels = {} }
    _G.MiliUI_EditDialogDock = dock
end
if (tonumber(dock.version) or 0) < DOCK_VERSION then
    dock.version = DOCK_VERSION
    local GAP = 2

    function dock:Register(panel, order)
        panel.dockOrder = order
        table.insert(self.panels, panel)
        table.sort(self.panels, function(a, b) return a.dockOrder < b.dockOrder end)
        self.key = nil
    end

    -- 面板顯示／藏起來／換高度之後叫；「接哪幾塊、往上還往下」沒變就不重錨。
    -- 視窗被拖動不用管：錨點是相對的，整串自己跟著走。
    function dock:Relayout()
        local dialog = EditModeSystemSettingsDialog
        if not dialog then return end
        local total, key = 0, 0
        for i, panel in ipairs(self.panels) do
            if panel:IsShown() then
                total = total + panel:GetHeight() + GAP
                key = key + 2 ^ i
            end
        end
        if key == 0 then
            self.key = nil
            return
        end
        local below = true
        local bottom, top = dialog:GetBottom(), dialog:GetTop()
        if type(bottom) == "number" and type(top) == "number"
            and not (issecretvalue and (issecretvalue(bottom) or issecretvalue(top))) then
            below = bottom >= total or bottom >= UIParent:GetHeight() - top
        end
        if below then key = -key end
        if key == self.key then return end
        self.key = key
        local prev = dialog
        for _, panel in ipairs(self.panels) do
            if panel:IsShown() then
                panel:ClearAllPoints()
                if below then
                    panel:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -GAP)
                    panel:SetPoint("TOPRIGHT", prev, "BOTTOMRIGHT", 0, -GAP)
                else
                    panel:SetPoint("BOTTOMLEFT", prev, "TOPLEFT", 0, GAP)
                    panel:SetPoint("BOTTOMRIGHT", prev, "TOPRIGHT", 0, GAP)
                end
                prev = panel
            end
        end
    end
end

------------------------------------------------------------
-- 設定值
------------------------------------------------------------
local function Root()
    local db = ns.db
    if not db then return nil end
    local t = db.barFade
    if type(t) ~= "table" then
        t = {}
        db.barFade = t
    end
    if type(t.bars) ~= "table" then t.bars = {} end
    return t
end

-- 讀：沒設定過就是「一直顯示」，不建表
local function GetMode(name)
    local root = Root()
    local bar = root and root.bars[name]
    local mode = bar and bar.mode
    if mode == "hover" or mode == "combat" then return mode end
    return "always"
end

local function GetAlpha(name)
    local root = Root()
    local bar = root and root.bars[name]
    local a = bar and tonumber(bar.alpha) or 0
    return math.max(0, math.min(1, a))
end

local function BarDB(name)
    local root = Root()
    if not root then return nil end
    local bar = root.bars[name]
    if type(bar) ~= "table" then
        bar = {}
        root.bars[name] = bar
    end
    return bar
end

-- 本體那支的舊值（`MiliUI_DB.bagsAlpha`，0～1 的固定透明度）：調低過的人接成
-- 「滑鼠移過才顯示」＋同一個透明度。只搬一次，本體的值不動（唯讀）。
local function MigrateLegacy()
    local root = Root()
    if not root or root.legacyBagsDone then return end
    root.legacyBagsDone = true
    local old = type(MiliUI_DB) == "table" and tonumber(MiliUI_DB.bagsAlpha)
    if old and old < 1 and not root.bars.BagsBar then
        root.bars.BagsBar = { mode = "hover", alpha = math.max(0, old) }
    end
end

------------------------------------------------------------
-- 淡出
------------------------------------------------------------
local frames = {}       -- name → frame（存在的才有）
local shownAlpha = {}   -- name → 目前畫在列上的值（自己記，不回頭讀暴雪框）
local fader = CreateFrame("Frame")
fader:Hide()

local function EditModeActive()
    local m = EditModeManagerFrame
    return (m and m.IsEditModeActive and m:IsEditModeActive()) or false
end

-- 編輯模式的設定視窗現在掛在哪條列上（只讀）
local function AttachedFrame()
    local dialog = EditModeSystemSettingsDialog
    if dialog and dialog:IsShown() then return dialog.attachedToSystem end
end

local function WantAlpha(name, frame, editing, attached, cursorBusy, inCombat)
    local mode = GetMode(name)
    if mode == "always" then return 1 end
    local idle = GetAlpha(name)
    if editing then
        return (attached == frame) and idle or 1
    end
    if cursorBusy then return 1 end
    if mode == "combat" and inCombat then return 1 end
    if frame:IsMouseOver() then return 1 end
    return idle
end

local function Snapshot()
    return EditModeActive(), AttachedFrame(),
        (GetCursorInfo and GetCursorInfo() ~= nil) or false,
        (InCombatLockdown() or UnitAffectingCombat("player")) and true or false
end

fader:SetScript("OnUpdate", function(_, elapsed)
    local editing, attached, cursorBusy, inCombat = Snapshot()
    for name, frame in pairs(frames) do
        if GetMode(name) ~= "always" then
            local want = WantAlpha(name, frame, editing, attached, cursorBusy, inCombat)
            local cur = shownAlpha[name] or want
            if cur ~= want then
                if cur < want then
                    cur = math.min(want, cur + elapsed / FADE_IN)
                else
                    cur = math.max(want, cur - elapsed / FADE_OUT)
                end
                shownAlpha[name] = cur
                frame:SetAlpha(cur)
            elseif shownAlpha[name] == nil then
                shownAlpha[name] = cur
                frame:SetAlpha(cur)
            end
        end
    end
end)

-- 當場對齊一次（改設定要即時預覽），之後交給 fader 追。
-- 從來沒設成淡出過的列一根手指都不碰。
local touched = {}
local function Apply(name)
    local frame = frames[name]
    if not frame then return end
    local mode = GetMode(name)
    if mode == "always" then
        if touched[name] then
            shownAlpha[name] = 1
            frame:SetAlpha(1)
        end
    else
        touched[name] = true
        local want = WantAlpha(name, frame, Snapshot())
        shownAlpha[name] = want
        frame:SetAlpha(want)
    end
end

local function UpdateFader()
    local any = false
    for name in pairs(frames) do
        if GetMode(name) ~= "always" then any = true; break end
    end
    fader:SetShown(any)
end

local function ApplyAll()
    for _, name in ipairs(BAR_NAMES) do
        if not frames[name] then
            local frame = _G[name]
            if type(frame) == "table" and frame.SetAlpha and frame.IsMouseOver then
                frames[name] = frame
            end
        end
        Apply(name)
    end
    UpdateFader()
end

local function NameOf(systemFrame)
    for name, frame in pairs(frames) do
        if frame == systemFrame then return name end
    end
end

local function SetMode(name, mode)
    local bar = BarDB(name)
    if not bar then return end
    bar.mode = mode
    if bar.alpha == nil then bar.alpha = 0 end
    Apply(name)
    UpdateFader()
end

local function SetAlpha(name, alpha)
    local bar = BarDB(name)
    if not bar then return end
    bar.alpha = math.max(0, math.min(1, tonumber(alpha) or 0))
    Apply(name)
end

------------------------------------------------------------
-- 編輯模式設定視窗下緣的面板（兩列）
------------------------------------------------------------
local panel, modeRow, alphaRow, initInProgress
local current           -- 設定視窗現在掛著的那條列的名字（不是我們管的就是 nil）
local RefreshPanel      -- 下面才建得出來，先宣告

local function BuildPanel()
    panel = CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(DIALOG_LEVEL)
    panel:EnableMouse(true)     -- 點到面板空白處不要穿下去
    panel:Hide()
    -- 跟暴雪那個視窗同一款外框（NineSlice，自己 setAllPoints）
    CreateFrame("Frame", nil, panel, "DialogBorderTranslucentTemplate")

    -- 顯示方式（下拉）
    modeRow = CreateFrame("Frame", nil, panel)
    modeRow:SetSize(ROW_WIDTH, ROW_HEIGHT)
    modeRow:SetPoint("TOP", 0, -PANEL_PAD_Y)

    local label = modeRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    label:SetJustifyH("LEFT")
    label:SetSize(LABEL_WIDTH, ROW_HEIGHT)
    label:SetPoint("LEFT")
    label:SetText(MODE_LABEL)

    local dropdown = CreateFrame("DropdownButton", nil, modeRow, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(DROPDOWN_WIDTH)
    dropdown:SetPoint("LEFT", label, "RIGHT", 5, 0)
    dropdown:SetupMenu(function(_, rootDescription)
        for _, mode in ipairs(MODES) do
            rootDescription:CreateRadio(MODE_TEXT[mode],
                function(value) return current ~= nil and GetMode(current) == value end,
                function(value)
                    if not current then return end
                    SetMode(current, value)
                    RefreshPanel()
                end,
                mode)
        end
    end)
    modeRow.dropdown = dropdown

    -- 淡出時透明度（滑桿）
    alphaRow = CreateFrame("Frame", nil, panel)
    alphaRow:SetSize(ROW_WIDTH, ROW_HEIGHT)
    alphaRow:SetPoint("TOP", modeRow, "BOTTOM", 0, -ROW_SPACING)
    alphaRow:Hide()

    local alphaLabel = alphaRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    alphaLabel:SetJustifyH("LEFT")
    alphaLabel:SetSize(LABEL_WIDTH, ROW_HEIGHT)
    alphaLabel:SetPoint("LEFT")
    alphaLabel:SetText(ALPHA_LABEL)

    local slider = CreateFrame("Frame", nil, alphaRow, "MinimalSliderWithSteppersTemplate")
    slider:SetSize(SLIDER_WIDTH, ROW_HEIGHT)
    slider:SetPoint("LEFT", alphaLabel, "RIGHT", 5, 0)
    alphaRow.slider = slider
    alphaRow.formatters = {
        [MinimalSliderWithSteppersMixin.Label.Right] = function(value)
            return ("%d%%"):format(math.floor(value + 0.5))
        end,
    }
    -- CallbackRegistry 的 function 型回呼會被叫成 func(owner, ...)，
    -- 所以第一個參數是 owner（這裡就是 alphaRow），第二個才是值。
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged,
        function(_, value)
            if initInProgress or not current then return end
            SetAlpha(current, value / 100)
        end, alphaRow)

    -- 視窗關掉、或改掛到別的系統上（沒經過 UpdateSettings 的路）就自己收起來。
    -- 只讀暴雪的框，不掛它的腳本。
    panel:SetScript("OnUpdate", function(self)
        local dialog = EditModeSystemSettingsDialog
        if not (current and dialog and dialog:IsShown() and dialog.attachedToSystem == frames[current]) then
            current = nil
            self:Hide()
            return
        end
        dock:Relayout()
    end)
    panel:SetScript("OnHide", function() dock:Relayout() end)
    dock:Register(panel, DOCK_ORDER)
end

-- 照 current 重畫面板（沒有就收起來）
-- ⚠ 滑桿 `Init` 裡的 `SetValue` 是在**舊的** OnValueChanged 腳本還掛著的時候跑的，
--   不擋一下會把上一次的值又寫回 DB（暴雪自己也用同一個 initInProgress 手法）。
function RefreshPanel()
    if not panel then return end
    if not current then
        panel:Hide()
        return
    end
    if modeRow.dropdown.GenerateMenu then modeRow.dropdown:GenerateMenu() end
    local fading = GetMode(current) ~= "always"
    if fading then
        initInProgress = true
        alphaRow.slider:Init(GetAlpha(current) * 100, 0, 100, 100 / STEP_PERCENT, alphaRow.formatters)
        initInProgress = false
    end
    alphaRow:SetShown(fading)
    panel:SetHeight(PANEL_PAD_Y * 2 + ROW_HEIGHT + (fading and (ROW_SPACING + ROW_HEIGHT) or 0))
    panel:Show()
    dock:Relayout()
end

local installed
local function Install()
    if installed then return true end
    if not (EditModeSystemSettingsDialog and EditModeSystemSettingsDialog.UpdateSettings
        and EditModeManagerFrame and MinimalSliderWithSteppersMixin) then
        return false
    end
    installed = true

    BuildPanel()

    -- 後置勾：暴雪那一整段跑完才輪到我們，這裡只動自己的面板
    hooksecurefunc(EditModeSystemSettingsDialog, "UpdateSettings", function(dialog, systemFrame)
        -- 暴雪這支對「不是目前掛著的系統」整段跳過，我們跟著跳過
        if systemFrame ~= dialog.attachedToSystem then return end
        current = NameOf(systemFrame)
        RefreshPanel()
    end)

    -- 「還原變更」只會還原暴雪自己的設定。進編輯模式時記一份，按下去的時候
    -- 把那條列的淡出設定也一起還原，免得那顆按鈕對這兩列說謊。
    local revert
    if EditModeManagerFrame.EnterEditMode then
        hooksecurefunc(EditModeManagerFrame, "EnterEditMode", function()
            revert = {}
            for name in pairs(frames) do
                revert[name] = { mode = GetMode(name), alpha = GetAlpha(name) }
            end
        end)
    end
    if EditModeManagerFrame.RevertSystemChanges then
        hooksecurefunc(EditModeManagerFrame, "RevertSystemChanges", function(_, systemFrame)
            local name = NameOf(systemFrame)
            local old = revert and name and revert[name]
            if not old then return end
            local bar = BarDB(name)
            if not bar then return end
            bar.mode, bar.alpha = old.mode, old.alpha
            Apply(name)
            UpdateFader()
            RefreshPanel()
        end)
    end

    return true
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
-- 切換版面／套用預設版面之後暴雪會重建整條列，透明度要再蓋回去
watcher:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
watcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then MigrateLegacy() end
    Install()
    ApplyAll()
end)

------------------------------------------------------------
-- 對內 API（走 ns，不開全域）
------------------------------------------------------------
ns.BarFade = {
    BAR_NAMES = BAR_NAMES,
    GetMode   = GetMode,
    GetAlpha  = GetAlpha,
    SetMode   = function(name, mode)
        if MODE_TEXT[mode] then SetMode(name, mode); RefreshPanel() end
    end,
    SetAlpha  = function(name, alpha) SetAlpha(name, alpha); RefreshPanel() end,
    -- 設定列沒出現／沒有淡出的時候看現場：`/run MiliUIQoL.BarFade.Debug()`
    Debug = function()
        print("|cff338FFF" .. L["MiliUI QoL bar fade"] .. "|r", L["Edit Mode hooked:"], tostring(installed),
            L["Polling:"], tostring(fader:IsShown()), L["Docked to:"], tostring(current),
            L["Panel:"], tostring(panel and panel:IsShown() or false))
        for _, name in ipairs(BAR_NAMES) do
            local frame = frames[name]
            print(L["  %s exists=%s mode=%s fade=%d%% current=%s"]:format(name, tostring(frame ~= nil),
                GetMode(name), math.floor(GetAlpha(name) * 100 + 0.5),
                shownAlpha[name] and ("%.2f"):format(shownAlpha[name]) or "-"))
        end
    end,
}
