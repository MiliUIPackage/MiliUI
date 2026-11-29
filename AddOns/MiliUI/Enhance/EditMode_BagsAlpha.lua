------------------------------------------------------------
-- MiliUI: 編輯模式「背包」多一條透明度滑桿
--
-- 暴雪內建的背包列（編輯模式裡的「背包」系統）只有四個設定 —— 方向、方向、
-- 大小、背包間距（`Enum.EditModeBagsSetting` 就這四個，沒有透明度）。這支在
-- 同一個設定視窗底下多掛一條「平時透明度」，值存在 `MiliUI_DB.bagsAlpha`。
--
-- 這條是**平時**的透明度：滑鼠移到背包列上（或游標上拿著物品，要丟進背包）就淡入
-- 到全顯示，移開再淡回設定值。設 0% ＝平常看不到、滑過才出現；設 100% ＝一直顯示，
-- 連輪詢都不跑。編輯模式開著的時候不做滑過顯示，照設定值畫，滑桿才預覽得到。
-- 滑桿下面另有一個勾選框「滑鼠移過時顯示」（`MiliUI_DB.bagsHoverShow`，預設開），
-- 取消勾選就是單純的固定透明度。
--
-- 永恆版另外多一個勾選框「只顯示主背包」（`MiliUI_DB.bagsSingle`，預設關）：
--   正式服的背包列有個小箭頭可以把四個背包欄收起來只留主背包；永恆版把那顆箭頭關掉了
--   （`BagsBar.hideExpandToggle`），光設 `expandBagBar` 這個 CVar 沒用 —— 暴雪在
--   `MainMenuBarBagManager:OnExpandBarChanged` 第一行就擋掉沒有箭頭的列。所以自己做：
--   主背包以外的背包鈕藏起來（Hide，另外 SetAlpha(0)＋不吃滑鼠當保險），暴雪的外框
--   與分隔線一起收掉。跟正式服一樣列的大小不變（暴雪收合時也是只 SetShown(false)
--   那幾顆按鈕），游標拿著物品時暫時全部顯示，才換得了背包。只 Show 回「我們藏掉
--   的」那幾顆（鑰匙圈沒鑰匙時暴雪自己藏著，不能被我們叫出來）。不叫暴雪的 Layout：
--   那條列是保護框。
--   正式服不出現這個勾選框（用暴雪自己的箭頭）。
-- 正式服與永恆版同一份（永恆的背包列也是編輯模式的「背包」系統）。
--
-- 為什麼是 SetAlpha 不是隱藏：
--   透明度 0 的框照樣吃滑鼠 —— 背包鈕看不見但按得到，這正是「藏起來、按鈕還在」
--   要的行為。而且 BagsBar 是保護框，戰鬥中 Hide 會被擋下來；SetAlpha 不是保護
--   函式，什麼時候改都有效。
--
-- 為什麼不真的去加一個暴雪設定：
--   `Enum.EditModeBagsSetting` 是 C 端列舉，版面也是暴雪自己存的
--   （`C_EditMode.SaveLayouts`）。塞一個它不認得的 setting id 進去，輕則被丟掉，
--   重則弄壞整份版面。所以**介面借它的、值自己存**，兩邊不相干。
--
-- ⚠ 選取框一定要 SetIgnoreParentAlpha：
--   透明度拉到 0 之後，暴雪的選取框（`BagsBar.Selection`）是子框，會跟著一起
--   透明 —— 下次進編輯模式看不到那條列，點不到就再也叫不出這個滑桿，等於把
--   設定鎖死。把選取框設成不吃父層透明度之後，列本身照設定值即時預覽（含全
--   透明），外框在編輯模式裡永遠看得見，隨時點得到、拖得動。
--
-- 對外：`MiliUI_BagsAlpha.Get()` / `.Set(0~1)`，不開編輯模式也能調
--   （例：`/run MiliUI_BagsAlpha.Set(0)`）。
------------------------------------------------------------

local DEFAULT_ALPHA = 1
local STEP_PERCENT  = 5     -- 滑桿一格 5%

-- 尺寸抄 `EditModeSettingSliderTemplate`（沒有 min/max 文字時的那組），
-- 這樣新增的這一列跟暴雪原本那幾列等寬等高，視窗寬度不會被撐開。
local ROW_WIDTH, ROW_HEIGHT = 343, 32
local LABEL_WIDTH, SLIDER_WIDTH = 100, 200

-- 暴雪自己那幾條是 1..N（`UpdateSettings` 裡用 ipairs 的 index），
-- 排在後面就好。⚠ layoutIndex 撞號會被 `LayoutIndexComparator` 拋 GMError。
local LAYOUT_INDEX = 100

local LABEL_TEXT = "平時透明度"
local HOVER_TEXT = "滑鼠移過時顯示"
local SINGLE_TEXT = "只顯示主背包"
-- 滑桿停在 100% 時勾選框看起來「沒作用」，講明白是哪一條在決定淡出
local HINT_TEXT = "平時透明度調低才會淡出"

-- 滑過顯示：淡入快、淡出慢一點（秒，跑完 0 → 1 整段的時間）
local FADE_IN, FADE_OUT = 0.15, 0.35

------------------------------------------------------------
-- 設定值
------------------------------------------------------------
local function GetAlpha()
    local a = MiliUI_DB and tonumber(MiliUI_DB.bagsAlpha)
    if not a then return DEFAULT_ALPHA end
    return math.max(0, math.min(1, a))
end

local function GetHover()
    return not (MiliUI_DB and MiliUI_DB.bagsHoverShow == false)
end

------------------------------------------------------------
-- 背包系統框
--
-- 不寫死 `BagsBar` 這個全域名字，跟編輯模式自己要 —— 暴雪改名的時候這裡才不會
-- 整支失效（拿不到就退回全域名，兩條路都斷了才放棄）。
------------------------------------------------------------
local bagsSystem
local function BagsSystem()
    if bagsSystem then return bagsSystem end
    if EditModeManagerFrame and EditModeManagerFrame.GetRegisteredSystemFrame
        and Enum and Enum.EditModeSystem and Enum.EditModeSystem.Bags then
        -- 背包沒有 systemIndex，查表是兩邊都拿 nil 去比，所以第二個參數不要傳
        bagsSystem = EditModeManagerFrame:GetRegisteredSystemFrame(Enum.EditModeSystem.Bags)
    end
    bagsSystem = bagsSystem or _G.BagsBar
    return bagsSystem
end

------------------------------------------------------------
-- 滑過顯示
--
-- 自己的小框輪詢 `IsMouseOver`，不去掛背包鈕的 OnEnter／OnLeave —— 那幾顆是保護框
-- 上的暴雪按鈕，少碰一樣是一樣；而且按鈕之間有間距，逐顆掛會在縫上閃。
-- 平時透明度是 100% 的時候這個框是藏著的，OnUpdate 完全不跑。
------------------------------------------------------------
local fader = CreateFrame("Frame")
fader:Hide()
local shownAlpha        -- 目前畫在列上的值（我們自己記，不回頭讀暴雪框）

local function WantAlpha(frame)
    local idle = GetAlpha()
    if idle >= 1 then return 1 end
    if EditModeManagerFrame and EditModeManagerFrame.IsEditModeActive
        and EditModeManagerFrame:IsEditModeActive() then
        return idle
    end
    if GetHover() and (frame:IsMouseOver() or (GetCursorInfo and GetCursorInfo() ~= nil)) then
        return 1
    end
    return idle
end

fader:SetScript("OnUpdate", function(_, elapsed)
    local frame = bagsSystem
    if not frame then return end
    local want = WantAlpha(frame)
    local cur = shownAlpha or want
    if cur ~= want then
        if cur < want then
            cur = math.min(want, cur + elapsed / FADE_IN)
        else
            cur = math.max(want, cur - elapsed / FADE_OUT)
        end
    elseif shownAlpha == cur then
        return
    end
    shownAlpha = cur
    frame:SetAlpha(cur)
end)

local function Apply()
    local frame = BagsSystem()
    if not frame then return end

    -- 當場對齊一次（拉滑桿要即時預覽），之後交給 fader 追
    shownAlpha = WantAlpha(frame)
    frame:SetAlpha(shownAlpha)
    fader:SetShown(GetHover() and GetAlpha() < 1)

    -- 見檔頭：選取框不吃父層透明度，編輯模式裡才永遠找得到這條列
    local selection = frame.Selection
    if selection and selection.SetIgnoreParentAlpha then
        selection:SetIgnoreParentAlpha(true)
    end
end

------------------------------------------------------------
-- 暴雪的外框與分隔線（永恆版才有）
--
-- 兩個來源會要求收掉：「只顯示主背包」跟 Masque 換樣式
-- （Enhance/MasqueBlizzBars_ForeverBars.lua）。任何一個要求就收，都沒有才還原，
-- 所以集中在這裡管，不要兩邊各寫各的 alpha。
------------------------------------------------------------
local artReasons = {}
local dividersHooked

local function ApplyArt()
    local frame = BagsSystem()
    if not frame then return end
    local alpha = next(artReasons) and 0 or 1
    if frame.BorderArt and frame.BorderArt.SetAlpha then frame.BorderArt:SetAlpha(alpha) end
    for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
        local pool = frame[key]
        if pool and pool.EnumerateActive then
            for divider in pool:EnumerateActive() do divider:SetAlpha(alpha) end
        end
    end
end

local function SetArtHidden(reason, hidden)
    artReasons[reason] = hidden and true or nil
    local frame = BagsSystem()
    -- 分隔線每次排版都從池子重新拿，要再收一次
    if frame and not dividersHooked and frame.UpdateDividers then
        dividersHooked = true
        hooksecurefunc(frame, "UpdateDividers", ApplyArt)
    end
    ApplyArt()
end

------------------------------------------------------------
-- 只顯示主背包（永恆版）
------------------------------------------------------------
local function GetSingle()
    return (MiliUI_DB and MiliUI_DB.bagsSingle) and true or false
end

-- 列上有暴雪自己的收合箭頭（正式服）就不重做
local function SingleSupported()
    local frame = BagsSystem()
    return (frame and frame.ShouldShowExpandToggle and not frame:ShouldShowExpandToggle()) or false
end

local singleTouched     -- 開過一次才會去動背包鈕；從沒開過就一根手指都不碰
local mousePending      -- 戰鬥中動不了的（保護框），脫戰補
local hiddenByUs = {}   -- 我們 Hide 掉的背包鈕；還原時只 Show 這些

local function ApplySingle()
    if not SingleSupported() then return end
    local single = GetSingle()
    if not single and not singleTouched then return end
    singleTouched = true

    local manager = _G.MainMenuBarBagManager
    if not (manager and manager.EnumerateBagButtons) then return end
    -- 游標拿著東西（要換背包、丟進某一包）就先全部顯示
    local hide = single and not (GetCursorInfo and GetCursorInfo() ~= nil)
    mousePending = false
    for _, button in manager:EnumerateBagButtons() do
        if button ~= _G.MainMenuBarBackpackButton then
            button:SetAlpha(hide and 0 or 1)
            if InCombatLockdown() and button:IsProtected() then
                mousePending = true
            else
                button:EnableMouse(not hide)
                if hide then
                    if button:IsShown() then
                        hiddenByUs[button] = true
                        button:Hide()
                    end
                elseif hiddenByUs[button] then
                    hiddenByUs[button] = nil
                    button:Show()
                end
            end
        end
    end
    SetArtHidden("single", single)
end

local function SetSingle(on)
    if not MiliUI_DB then MiliUI_DB = {} end
    MiliUI_DB.bagsSingle = on and true or false
    ApplySingle()
end

local RefreshSlider   -- 下面才建得出來，先宣告

local function SetHover(on)
    if not MiliUI_DB then MiliUI_DB = {} end
    MiliUI_DB.bagsHoverShow = on and true or false
    Apply()
end

local function SetAlpha(alpha)
    alpha = math.max(0, math.min(1, tonumber(alpha) or DEFAULT_ALPHA))
    if not MiliUI_DB then MiliUI_DB = {} end
    MiliUI_DB.bagsAlpha = alpha
    Apply()
end

------------------------------------------------------------
-- 滑桿
--
-- 沒有直接用 `EditModeSettingSliderTemplate`：那個範本的 mixin 在 OnLoad 就把
-- 值變更接到 `EditModeSystemSettingsDialog:OnSettingValueChanged`，最後會走進
-- `EditModeManagerFrame:OnSystemSettingChange` 去存一個不存在的 setting。
-- 回呼是 OnLoad 當下綁死的，事後覆寫方法也攔不掉，所以自己拼一份一模一樣的
-- 外觀：`GameFontHighlightMedium` 標籤 ＋ `MinimalSliderWithSteppersTemplate`。
------------------------------------------------------------
local row, hoverRow, hintRow, singleRow, initInProgress

-- 勾選框列：外觀抄 `EditModeSettingCheckboxTemplate`（32×32 的勾選框往左凸 5px、
-- 標籤接在右邊），同樣不直接用範本 —— 它的 OnClick 也是通往暴雪的 setting 存檔
local function BuildCheckRow(dialog, layoutIndex, text, onClick)
    local r = CreateFrame("Frame", nil, dialog.Settings)
    r:SetSize(ROW_WIDTH, ROW_HEIGHT)
    r:Hide()
    r.layoutIndex = layoutIndex

    local check = CreateFrame("CheckButton", nil, r)
    check:SetSize(32, 32)
    check:SetPoint("LEFT", -5, 0)
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
    r.check = check

    local label = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    label:SetJustifyH("LEFT")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    return r
end

local function BuildRow(dialog)
    row = CreateFrame("Frame", nil, dialog.Settings)
    row:SetSize(ROW_WIDTH, ROW_HEIGHT)
    row:Hide()
    row.layoutIndex = LAYOUT_INDEX

    local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    label:SetJustifyH("LEFT")
    label:SetSize(LABEL_WIDTH, ROW_HEIGHT)
    label:SetPoint("LEFT")
    label:SetText(LABEL_TEXT)

    local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    slider:SetSize(SLIDER_WIDTH, ROW_HEIGHT)
    slider:SetPoint("LEFT", label, "RIGHT", 5, 0)
    row.slider = slider

    row.formatters = {
        [MinimalSliderWithSteppersMixin.Label.Right] = function(value)
            return ("%d%%"):format(math.floor(value + 0.5))
        end,
    }

    -- CallbackRegistry 的 function 型回呼會被叫成 func(owner, ...)，
    -- 所以第一個參數是 owner（這裡就是 row），第二個才是值。
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged,
        function(_, value)
            if initInProgress then return end
            SetAlpha(value / 100)
        end, row)

    hoverRow  = BuildCheckRow(dialog, LAYOUT_INDEX + 1, HOVER_TEXT, SetHover)
    singleRow = BuildCheckRow(dialog, LAYOUT_INDEX + 3, SINGLE_TEXT, SetSingle)

    -- 滑過顯示底下的灰字說明
    hintRow = CreateFrame("Frame", nil, dialog.Settings)
    hintRow:SetSize(ROW_WIDTH, 18)
    hintRow:Hide()
    hintRow.layoutIndex = LAYOUT_INDEX + 2
    local hint = hintRow:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    hint:SetJustifyH("LEFT")
    hint:SetPoint("LEFT", 28, 0)
    hint:SetText(HINT_TEXT)
end

-- ⚠ `Init` 裡的 `SetValue` 是在**舊的** OnValueChanged 腳本還掛著的時候跑的，
--   不擋一下會把上一次的值又寫回 DB（暴雪自己也用同一個 initInProgress 手法）。
function RefreshSlider()
    if not row then return end
    initInProgress = true
    row.slider:Init(GetAlpha() * 100, 0, 100, 100 / STEP_PERCENT, row.formatters)
    initInProgress = false
    hoverRow.check:SetChecked(GetHover())
    singleRow.check:SetChecked(GetSingle())
end

------------------------------------------------------------
-- 掛進編輯模式的設定視窗
------------------------------------------------------------
local installed

local function Install()
    if installed then return true end
    if not (EditModeSystemSettingsDialog and EditModeSystemSettingsDialog.Settings
        and EditModeManagerFrame and MinimalSliderWithSteppersMixin) then
        return false
    end
    installed = true

    BuildRow(EditModeSystemSettingsDialog)

    hooksecurefunc(EditModeSystemSettingsDialog, "UpdateSettings", function(dialog, systemFrame)
        -- 暴雪這支對「不是目前掛著的系統」整段跳過，我們跟著跳過
        if systemFrame ~= dialog.attachedToSystem then return end

        if systemFrame == BagsSystem() then
            RefreshSlider()
            row:Show()
            hoverRow:Show()
            hintRow:Show()
            singleRow:SetShown(SingleSupported())
        else
            row:Hide()
            hoverRow:Hide()
            hintRow:Hide()
            singleRow:Hide()
        end

        -- 暴雪在 UpdateSettings 中段就 Layout 過一次了 —— 那時我們這一列還沒
        -- Show，它自己那幾條的高度也還沒定案（高度是後面 SetupSetting 才設的）。
        -- 這裡補排一次，接在後面的 UpdateSizeAndAnchors 才量得到正確高度，
        -- 視窗不會少一列的高度。
        dialog.Settings:Layout()
    end)

    -- 「還原變更」只會還原暴雪自己的設定。進編輯模式時記一份，按下去的時候
    -- 把透明度也一起還原，免得那顆按鈕對這一列說謊。
    local revertAlpha, revertHover, revertSingle
    if EditModeManagerFrame.EnterEditMode then
        hooksecurefunc(EditModeManagerFrame, "EnterEditMode", function()
            revertAlpha = GetAlpha()
            revertHover = GetHover()
            revertSingle = GetSingle()
        end)
    end
    if EditModeManagerFrame.RevertSystemChanges then
        hooksecurefunc(EditModeManagerFrame, "RevertSystemChanges", function(_, systemFrame)
            if revertAlpha == nil or systemFrame ~= BagsSystem() then return end
            SetHover(revertHover)
            if revertSingle ~= GetSingle() then SetSingle(revertSingle) end
            SetAlpha(revertAlpha)
            RefreshSlider()
        end)
    end

    return true
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
-- 切換版面／套用預設版面之後暴雪會重建整條列，透明度要再蓋回去
watcher:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
-- 只顯示主背包：游標拿起／放下物品時切換、戰鬥中沒改到滑鼠的脫戰補
watcher:RegisterEvent("CURSOR_CHANGED")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", function(_, event)
    if event == "CURSOR_CHANGED" then
        if singleTouched then ApplySingle() end
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        if mousePending then ApplySingle() end
        return
    end
    Install()
    Apply()
    ApplySingle()
end)

------------------------------------------------------------
-- 對外 API
------------------------------------------------------------
MiliUI_BagsAlpha = {
    Get = GetAlpha,
    Set = function(alpha)
        SetAlpha(alpha)
        RefreshSlider()
    end,
    Apply = Apply,
    -- 給 Masque 那支用：要求收掉／還原暴雪的外框與分隔線
    SetArtHidden = SetArtHidden,
    -- 設定列沒出現的時候看現場：`/run MiliUI_BagsAlpha.Debug()`（編輯模式裡點著背包列再跑）
    Debug = function()
        local dialog = EditModeSystemSettingsDialog
        local frame = BagsSystem()
        local attached = dialog and dialog.attachedToSystem
        print("|cffffe00aMiliUI 背包透明度|r",
            "已掛進設定視窗:", tostring(installed),
            "背包系統框:", frame and (frame.GetName and frame:GetName() or "(無名)") or "nil",
            "視窗掛在:", attached and (attached.GetName and attached:GetName() or "(無名)") or "nil",
            "滑桿列顯示:", tostring(row and row:IsShown()),
            "勾選列顯示:", tostring(hoverRow and hoverRow:IsShown()),
            "平時透明度:", GetAlpha(), "滑過顯示:", tostring(GetHover()),
            "只顯示主背包:", tostring(GetSingle()), "（可用:", tostring(SingleSupported()) .. "）")
        local manager = _G.MainMenuBarBagManager
        if manager and manager.EnumerateBagButtons then
            for i, button in manager:EnumerateBagButtons() do
                print(("  %d %s 顯示=%s alpha=%.2f 滑鼠=%s 我們藏的=%s"):format(i,
                    button.GetName and button:GetName() or "(無名)", tostring(button:IsShown()),
                    button:GetAlpha(), tostring(button:IsMouseEnabled()), tostring(hiddenByUs[button] or false)))
            end
        else
            print("  MainMenuBarBagManager 讀不到")
        end
    end,
}
