------------------------------------------------------------
-- MiliUI_Skin: 永恆版背包列的「正式服樣式」—— 圓形背包鈕＋收納箭頭
--
-- ⚠ 這支**不是換皮配方**，不走 Engine、也不受 STYLE.md ③「只重畫不重排」那份契約管
--   （所以住在 `Bars/`，不在 `Skins/`；check_skin.py 不掃這裡）。它會改背包鈕的大小、
--   顯示與位置 —— 那正是這個功能本身。2026-11-30 從本體的
--   `MiliUI/Enhance/EditMode_BagsAlpha.lua` 搬來（使用者定：背包列的外觀歸這包；
--   淡出／滑過顯示歸 MiliUI_QoL 的 Modules/BarFade.lua）。
--
-- 做什麼（只在永恆版；正式服本來就是這個樣子，整支不動）：
--   暴雪編輯模式點「背包」，設定視窗外緣多接一塊面板，勾選框「正式服樣式（圓形＋收納箭頭）」，
--   存在 `MiliUI_Skin_DB.bagsBar.retailStyle`（預設開）；收合狀態存 `.collapsed`。
--   背包鈕換成正式服的圓形樣式，主背包旁邊多一顆收納箭頭。
--
--   永恆版把暴雪自己那顆箭頭關掉了（`BagsBar.hideExpandToggle`），光設 `expandBagBar`
--   這個 CVar 沒用 —— 暴雪在 `MainMenuBarBagManager:OnExpandBarChanged` 第一行就擋掉
--   沒有箭頭的列；而那個欄位是暴雪框的欄位，插件一寫整條列的排版就髒了。所以箭頭、
--   收合、排位置全部自己做：
--   · 收合預設只藏「一般背包」那四格；箭袋／彈藥包、材料包、鑰匙圈留著。
--     `.collapseAll`（預設關）開著就連那三樣一起收，只留主背包 —— 設定視窗裡
--     面板裡縮排在「正式服樣式」底下的第二個勾選框，或是右鍵點收納箭頭切換
--   · 游標拿著物品時暫時展開，才換得了背包
--   · 圓形外框用正式服的 atlas（`bag-border` 那組）；客戶端沒有那組圖就只做箭頭與
--     收合，按鈕維持永恆的樣子
--   · 鑰匙圈原本是張長方形的 atlas，套圓框時圖示換成暴雪手把背包列用的那張方形圖
--     （`Interface\ICONS\ui-hud-actionbar-keyring`）；暴雪每次排版會把它的大小改回
--     33×45（`KeyRingMixin:UpdateOrientation`），所以每次都要再設一次
--   · 這個樣式開著時背包鈕不交給 Masque（兩邊都在換同一張外框）
--   · 動按鈕的大小／顯示／位置一律等脫戰
--
-- 對暴雪的框不寫任何欄位（狀態全記在這支的 local 表）；只呼叫 widget 方法與
-- 暴雪自己的 `UpdateTextures`／`GetBagButtonAnchorPoints`。
--
-- 對外：全域 `MiliUI_BagsBar`（本體的 Masque 那支要跟這裡協調外框、分隔線與方形遮罩；
--   名字登記在 .claude/scripts/check_lua.py 的 ALLOWED_GLOBAL_WRITES）。
--   設定列沒出現的時候看現場：`/run MiliUI_BagsBar.Debug()`
------------------------------------------------------------
local _, ns = ...
if not ns.IS_FOREVER then return end

local L = ns.L

-- 尺寸抄暴雪的設定列範本，面板裡的列才會跟設定視窗裡那幾列等寬等高
local ROW_WIDTH, ROW_HEIGHT, ROW_SPACING = 343, 32, 2
local PANEL_PAD_Y = 16
local DIALOG_LEVEL = 200    -- 暴雪那個視窗的 frameLevel（XML 寫死的；DIALOG strata）
-- 面板接在設定視窗外緣的順序：MiliUI_QoL 的淡出面板是 10，這塊接在它後面
local DOCK_ORDER = 20
local SUB_INDENT = 22       -- 第二個勾選框縮排：它是「正式服樣式」底下的子選項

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
-- 暴雪的外框與分隔線（永恆版才有）
--
-- 兩個來源會要求收掉：「只顯示主背包」跟 Masque 換樣式
-- （本體的 MiliUI/Enhance/MasqueBlizzBars_ForeverBars.lua）。任何一個要求就收，都沒有才還原，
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
-- 方形遮罩（永恆版背包鈕的 SquareMask）
--
-- 跟外框一樣有兩個來源要拿掉它（Masque、正式服樣式），集中在這裡記實際狀態，
-- 才不會同一張遮罩被加兩次／拿兩次。
------------------------------------------------------------
local maskReasons = {}
local maskRemoved = {}      -- button → true：SquareMask 目前被我們拿掉了

local function ApplySquareMask()
    local manager = _G.MainMenuBarBagManager
    if not (manager and manager.EnumerateBagButtons) then return end
    local remove = next(maskReasons) ~= nil
    for _, button in manager:EnumerateBagButtons() do
        local icon, mask = button.icon, button.SquareMask
        if icon and mask and icon.RemoveMaskTexture then
            if remove and not maskRemoved[button] then
                icon:RemoveMaskTexture(mask)
                maskRemoved[button] = true
            elseif not remove and maskRemoved[button] then
                icon:AddMaskTexture(mask)
                maskRemoved[button] = nil
            end
        end
    end
end

local function SetSquareMaskRemoved(reason, removed)
    maskReasons[reason] = removed and true or nil
    ApplySquareMask()
end

------------------------------------------------------------
-- 正式服樣式＋收納箭頭（永恆版）
------------------------------------------------------------
local SLOT_SIZE, BACKPACK_SIZE = 30, 48     -- Mainline 版 XML 的尺寸
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local KEYRING_ICON = "Interface\\ICONS\\ui-hud-actionbar-keyring"

local function Settings()
    local db = ns.db
    local t = db and db.bagsBar
    if db and type(t) ~= "table" then
        t = {}
        db.bagsBar = t
    end
    return t
end

local function GetRetail()
    local t = Settings()
    return not (t and t.retailStyle == false)
end

local function GetCollapsed()
    local t = Settings()
    return (t and t.collapsed) and true or false
end

-- 收納時連箭袋／彈藥包、材料包、鑰匙圈一起收（預設只收一般背包）
local function GetCollapseAll()
    local t = Settings()
    return (t and t.collapseAll) and true or false
end

-- 列上有暴雪自己的收合箭頭（正式服）就不重做
local function RetailSupported()
    local frame = BagsSystem()
    return (frame and frame.ShouldShowExpandToggle and not frame:ShouldShowExpandToggle()) or false
end

local function HasAtlas(name)
    return (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil) or false
end

local function Kind(button)
    if button == _G.MainMenuBarBackpackButton then return "backpack" end
    if button == _G.CharacterReagentBag0Slot then return "reagent" end
    if button == _G.KeyRingButton then return "keyring" end
    return "bag"
end

-- 這一格裝的是箭袋／彈藥包（物品類別 Quiver）：不收進去
local function HoldsQuiver(button)
    local itemID = GetInventoryItemID and GetInventoryItemID("player", button:GetID())
    if not itemID then return false end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    return classID == ((Enum.ItemClass and Enum.ItemClass.Quiver) or 11)
end

local styled = {}           -- button → { w, h, on, mask }
local hiddenByUs = {}       -- 我們 Hide 掉的背包鈕；還原時只 Show 這些
local retailTouched         -- 開過一次才會去動背包鈕；從沒開過就一根手指都不碰
local retailPending         -- 戰鬥中沒做的，脫戰補
local artOK                 -- 客戶端有沒有正式服那組圓框圖
local arrow
local ApplyRetail           -- 箭頭的 OnClick 要用，先宣告
local RefreshRows           -- 箭頭右鍵改了收納範圍，設定視窗那一列要跟著變

-- 暴雪的 UpdateTextures 每次都把外框換回永恆的方框，跟在後面再畫一次
local function Paint(button)
    local st = styled[button]
    if not (st and st.on) then return end
    local kind = Kind(button)
    local atlas, highlight
    if kind == "backpack" then
        atlas, highlight = "bag-main", "bag-main-highlight"
    elseif kind == "keyring" then
        atlas, highlight = "bag-border", "bag-border-highlight"
        if button.icon then button.icon:SetTexture(KEYRING_ICON) end
    else
        local has = GetInventoryItemTexture("player", button:GetID()) ~= nil
        if kind == "reagent" then
            atlas = has and "bag-reagent-border" or "bag-reagent-border-empty"
        else
            atlas = has and "bag-border" or "bag-border-empty"
        end
        highlight = "bag-border-highlight"
    end
    local normal, pushed = button:GetNormalTexture(), button:GetPushedTexture()
    if normal then normal:ClearAllPoints(); normal:SetAllPoints(button); normal:SetAtlas(atlas) end
    if pushed then pushed:ClearAllPoints(); pushed:SetAllPoints(button); pushed:SetAtlas(atlas) end
    -- 高亮也要自己貼齊按鈕：Masque 把按鈕還回來時，高亮的大小停在它預設樣式照舊尺寸
    -- （45）算的值，不重錨的話滑過去的亮圈會比 30 的圓框大一圈
    local hl = button:GetHighlightTexture()
    if hl then
        hl:ClearAllPoints()
        hl:SetAllPoints(button)
        hl:SetAtlas(highlight)
        hl:SetBlendMode("ADD")
        hl:SetAlpha(0.4)
    end
    local slotHl = button.SlotHighlightTexture
    if slotHl then
        slotHl:ClearAllPoints()
        slotHl:SetAllPoints(button)
        slotHl:SetAtlas(highlight)
    end
    -- 正式服的主背包整顆就是那張圖，沒有另外的圖示
    if kind == "backpack" and button.icon then button.icon:SetAlpha(0) end
end

local function SetStyled(button, on)
    local kind = Kind(button)
    local st = styled[button]
    if not st then
        if not on then return end
        st = { w = button:GetWidth(), h = button:GetHeight() }
        styled[button] = st
        if button.UpdateTextures then hooksecurefunc(button, "UpdateTextures", Paint) end
    end
    local size = (kind == "backpack") and BACKPACK_SIZE or SLOT_SIZE
    if on == (st.on or false) then
        if on then
            -- 鑰匙圈的大小會被暴雪排版改回去
            if kind == "keyring" then button:SetSize(size, size) end
            Paint(button)
        end
        return
    end
    st.on = on or nil

    local icon = button.icon
    if on then
        button:SetSize(size, size)
        if icon and kind ~= "backpack" then
            if not st.mask then
                st.mask = button:CreateMaskTexture()
                st.mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                st.mask:SetPoint("TOPLEFT", 2, -2)
                st.mask:SetPoint("BOTTOMRIGHT", -4, 4)
            end
            icon:AddMaskTexture(st.mask)
        end
        Paint(button)
    else
        button:SetSize(st.w, st.h)
        if icon then
            if st.mask and kind ~= "backpack" then icon:RemoveMaskTexture(st.mask) end
            icon:SetAlpha(1)
        end
        -- 外框的錨點清掉，讓暴雪自己那支照永恆的樣子重畫
        local normal, pushed = button:GetNormalTexture(), button:GetPushedTexture()
        if normal then normal:ClearAllPoints() end
        if pushed then pushed:ClearAllPoints() end
        if button.UpdateTextures then button:UpdateTextures() end
    end
end

local function EnsureArrow(frame)
    if arrow then return arrow end
    arrow = CreateFrame("Button", nil, frame)
    if HasAtlas("bag-arrow") then
        arrow:SetNormalAtlas("bag-arrow")
        arrow:SetPushedAtlas("bag-arrow")
        arrow:SetHighlightAtlas("bag-arrow", "ADD")
    else
        local tex = "Interface\\ChatFrame\\ChatFrameExpandArrow"
        arrow:SetNormalTexture(tex)
        arrow:SetPushedTexture(tex)
        arrow:SetHighlightTexture(tex, "ADD")
    end
    arrow:GetHighlightTexture():SetAlpha(0.4)

    local function ShowTip(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Bag bar"])
        GameTooltip:AddLine(GetCollapsed() and L["Left-click: expand"] or L["Left-click: collapse"], 1, 1, 1)
        GameTooltip:AddLine(GetCollapseAll() and L["Right-click: collapse regular bags only"]
            or L["Right-click: also collapse quiver and keyring"], 1, 1, 1)
        GameTooltip:Show()
    end
    arrow:SetScript("OnEnter", ShowTip)
    arrow:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- 左鍵收合／展開；右鍵切換收納範圍（只收一般背包 ↔ 全部收）
    arrow:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    arrow:SetScript("OnClick", function(self, mouseButton)
        local t = Settings()
        if not t then return end
        if mouseButton == "RightButton" then
            t.collapseAll = not GetCollapseAll()
            if RefreshRows then RefreshRows() end
        else
            t.collapsed = not GetCollapsed()
        end
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        ApplyRetail()
        if self:IsMouseOver() then ShowTip(self) end
    end)
    return arrow
end

-- 箭頭的方向照暴雪 `BagBarExpandToggleMixin:GetRotation`
local function ArrowRotation(frame, expanded)
    if frame:IsHorizontal() then
        if frame:IsDirectionLeft() then
            return expanded and math.pi or 0
        end
        return expanded and 0 or math.pi
    end
    local up, down = 3 * math.pi / 2, math.pi / 2
    if frame:IsDirectionUp() then
        return expanded and down or up
    end
    return expanded and up or down
end

function ApplyRetail()
    if not RetailSupported() then return end
    local on = GetRetail()
    if not on and not retailTouched then return end
    -- 大小、顯示、位置都可能碰到保護框，一律脫戰再做
    if InCombatLockdown() then
        retailPending = true
        return
    end
    retailPending = false
    retailTouched = true

    local frame = BagsSystem()
    local manager = _G.MainMenuBarBagManager
    local backpack = _G.MainMenuBarBackpackButton
    if not (frame and backpack and manager and manager.EnumerateBagButtons) then return end

    if artOK == nil then
        artOK = HasAtlas("bag-border") and HasAtlas("bag-main")
    end
    local style = on and artOK

    -- 跟 Masque 那支交接背包鈕，順序不能反：
    --   開樣式＝它先收回去（還原暴雪原樣），我們再畫
    --   關樣式＝我們先把大小與外框還原，它再接手（Masque 換膚當下會記按鈕尺寸）
    local listener = MiliUI_BagsBar and MiliUI_BagsBar.OnRetailStyle
    if not style then
        for _, button in manager:EnumerateBagButtons() do SetStyled(button, false) end
    end
    if listener then xpcall(listener, geterrorhandler(), style) end

    SetArtHidden("retail", on)
    SetSquareMaskRemoved("retail", style)

    -- 游標拿著東西（要換背包、丟進某一包）就先展開
    local collapsed = on and GetCollapsed() and not (GetCursorInfo and GetCursorInfo() ~= nil)
    local collapseAll = GetCollapseAll()
    for _, button in manager:EnumerateBagButtons() do
        SetStyled(button, style)
        if button ~= backpack then
            if collapsed and (collapseAll or (Kind(button) == "bag" and not HoldsQuiver(button))) then
                -- 暴雪自己藏著的（例如沒有鑰匙的鑰匙圈）不算我們藏的，還原時才不會把它叫出來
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

    -- 排位置：主背包留在暴雪放的地方，後面接箭頭，再接還顯示著的按鈕
    local point, relativePoint, xOffset, yOffset = frame:GetBagButtonAnchorPoints()
    local previous = backpack
    if on then
        local toggle = EnsureArrow(frame)
        if frame:IsHorizontal() then toggle:SetSize(10, 16) else toggle:SetSize(16, 10) end
        local rotation = ArrowRotation(frame, not GetCollapsed())
        toggle:GetNormalTexture():SetRotation(rotation)
        toggle:GetPushedTexture():SetRotation(rotation)
        toggle:GetHighlightTexture():SetRotation(rotation)
        toggle:ClearAllPoints()
        toggle:SetPoint(point, backpack, relativePoint)
        toggle:Show()
        previous = toggle
    elseif arrow then
        arrow:Hide()
    end
    for _, button in manager:EnumerateBagButtons() do
        if button ~= backpack and button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint(point, previous, relativePoint, xOffset, yOffset)
            previous = button
        end
    end
end

local layoutHooked
local function HookLayout()
    if layoutHooked then return end
    local frame = BagsSystem()
    if not (frame and frame.Layout) then return end
    layoutHooked = true
    -- 暴雪重排之後按鈕又接回它的順序（沒有箭頭那一格）。掛勾裡只排程，下一幀再排
    hooksecurefunc(frame, "Layout", function()
        if retailTouched then C_Timer.After(0, ApplyRetail) end
    end)
end

local function SetRetail(on)
    local t = Settings()
    if not t then return end
    t.retailStyle = on and true or false
    HookLayout()
    ApplyRetail()
end

local function SetCollapseAll(on)
    local t = Settings()
    if not t then return end
    t.collapseAll = on and true or false
    ApplyRetail()
end

------------------------------------------------------------
-- 編輯模式設定視窗外緣的勾選框面板
--
-- 外觀抄 `EditModeSettingCheckboxTemplate`（32×32 的勾選框往左凸 5px、標籤接在右邊）。
-- 不直接用範本：它的 OnClick 通往暴雪的 setting 存檔（存一個不存在的 setting）。
-- 細節見 .claude/notes/wow-editmode-custom-setting-row.md
------------------------------------------------------------
local panel, row, rowAll, installed

local function BuildCheckRow(parent, indent, text, onClick)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(ROW_WIDTH, ROW_HEIGHT)

    local check = CreateFrame("CheckButton", nil, r)
    check:SetSize(32, 32)
    check:SetPoint("LEFT", -5 + indent, 0)
    check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
    check:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
    r.check = check

    local label = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
    label:SetJustifyH("LEFT")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    r.label = label
    return r
end

-- 兩列照存檔值重畫。子選項在「正式服樣式」沒勾時變灰不能點（不整列消失：
-- 面板高度不會跳，玩家也看得到有這個選項）
function RefreshRows()
    if not row then return end
    local retail = GetRetail()
    row.check:SetChecked(retail)
    rowAll.check:SetChecked(GetCollapseAll())
    rowAll.check:SetEnabled(retail)
    rowAll.check:SetAlpha(retail and 1 or 0.5)
    if retail then
        rowAll.label:SetTextColor(1, 1, 1)
    else
        rowAll.label:SetTextColor(0.5, 0.5, 0.5)
    end
end

-- 設定視窗現在是不是還掛在背包列上（每幀輪詢用，只讀暴雪的框的欄位、不叫它的 Lua）
local function DialogOnBags()
    local dialog = EditModeSystemSettingsDialog
    local attached = dialog and dialog:IsShown() and dialog.attachedToSystem
    return attached ~= nil and attached ~= false and attached == BagsSystem()
end

local function BuildPanel()
    panel = CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(DIALOG_LEVEL)
    panel:EnableMouse(true)     -- 點到面板空白處不要穿下去
    panel:SetHeight(PANEL_PAD_Y * 2 + ROW_HEIGHT * 2 + ROW_SPACING)
    panel:Hide()
    -- 跟暴雪那個視窗同一款外框（NineSlice，自己 setAllPoints）
    CreateFrame("Frame", nil, panel, "DialogBorderTranslucentTemplate")

    row = BuildCheckRow(panel, 0,
        L["Retail style (round buttons + collapse arrow)"],
        function(checked)
            SetRetail(checked)
            RefreshRows()
        end)
    row:SetPoint("TOP", 0, -PANEL_PAD_Y)
    rowAll = BuildCheckRow(panel, SUB_INDENT,
        L["Also collapse quiver and keyring"], SetCollapseAll)
    rowAll:SetPoint("TOP", row, "BOTTOM", 0, -ROW_SPACING)

    -- 視窗關掉、或改掛到別的系統上就自己收起來。只讀暴雪的框，不掛它的腳本。
    panel:SetScript("OnUpdate", function(self)
        if not DialogOnBags() then
            self:Hide()
            return
        end
        dock:Relayout()
    end)
    panel:SetScript("OnHide", function() dock:Relayout() end)
    dock:Register(panel, DOCK_ORDER)
end

local function Install()
    if installed then return true end
    if not (EditModeSystemSettingsDialog and EditModeSystemSettingsDialog.UpdateSettings
        and EditModeManagerFrame) then
        return false
    end
    installed = true

    BuildPanel()

    -- 後置勾：暴雪那一整段跑完才輪到我們，這裡只動自己的面板
    hooksecurefunc(EditModeSystemSettingsDialog, "UpdateSettings", function(dialog, systemFrame)
        -- 暴雪這支對「不是目前掛著的系統」整段跳過，我們跟著跳過
        if systemFrame ~= dialog.attachedToSystem then return end
        if systemFrame == BagsSystem() and RetailSupported() then
            RefreshRows()
            panel:Show()
        else
            panel:Hide()
        end
        dock:Relayout()
    end)

    -- 「還原變更」只會還原暴雪自己的設定，這一列也跟著還原
    local revertRetail, revertAll
    if EditModeManagerFrame.EnterEditMode then
        hooksecurefunc(EditModeManagerFrame, "EnterEditMode", function()
            revertRetail = GetRetail()
            revertAll = GetCollapseAll()
        end)
    end
    if EditModeManagerFrame.RevertSystemChanges then
        hooksecurefunc(EditModeManagerFrame, "RevertSystemChanges", function(_, systemFrame)
            if revertRetail == nil or systemFrame ~= BagsSystem() then return end
            if revertAll ~= GetCollapseAll() then SetCollapseAll(revertAll) end
            if revertRetail ~= GetRetail() then SetRetail(revertRetail) end
            RefreshRows()
        end)
    end
    return true
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
-- 切換版面／套用預設版面之後暴雪會重排整條列
watcher:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
-- 游標拿起／放下物品時暫時展開、換背包時重判箭袋與空格、戰鬥中沒做的脫戰補
watcher:RegisterEvent("CURSOR_CHANGED")
watcher:RegisterEvent("BAG_UPDATE_DELAYED")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", function(_, event)
    -- 存檔在 Core/Init.lua 的 PLAYER_LOGIN 才建好；事件框的先後不保證，沒有就等下一個事件
    if not ns.db then return end
    if event == "CURSOR_CHANGED" then
        if retailTouched and GetRetail() and GetCollapsed() then ApplyRetail() end
        return
    elseif event == "BAG_UPDATE_DELAYED" then
        if retailTouched and GetRetail() then ApplyRetail() end
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        if retailPending then ApplyRetail() end
        return
    end
    Install()
    HookLayout()
    ApplyRetail()
end)

------------------------------------------------------------
-- 對外 handle
------------------------------------------------------------
MiliUI_BagsBar = {
    -- 要求收掉／還原暴雪的外框與分隔線、方形遮罩（reason 各自一個字串，任何一個要求就收）
    SetArtHidden = SetArtHidden,
    SetSquareMaskRemoved = SetSquareMaskRemoved,
    -- 正式服樣式現在是不是真的畫在背包鈕上（開著而且客戶端有那組圖）
    IsRetailStyle = function()
        if not (ns.db and GetRetail() and RetailSupported()) then return false end
        if artOK == nil then artOK = HasAtlas("bag-border") and HasAtlas("bag-main") end
        return artOK
    end,
    -- OnRetailStyle(on)：Masque 那支掛上來的回呼，樣式切換時被叫到
    Debug = function()
        local dialog = EditModeSystemSettingsDialog
        local frame = BagsSystem()
        local attached = dialog and dialog.attachedToSystem
        print(ns.PREFIX_COLOR .. "MiliUI Skin 背包列|r",
            "已掛上編輯模式:", tostring(installed), "面板:", tostring(panel and panel:IsShown() or false),
            "背包系統框:", frame and (frame.GetName and frame:GetName() or "(無名)") or "nil",
            "視窗掛在:", attached and (attached.GetName and attached:GetName() or "(無名)") or "nil",
            "正式服樣式:", tostring(GetRetail()), "（可用:", tostring(RetailSupported()),
            "圓框圖:", tostring(artOK) .. "）", "收合:", tostring(GetCollapsed()),
            "全部收:", tostring(GetCollapseAll()))
        local manager = _G.MainMenuBarBagManager
        if manager and manager.EnumerateBagButtons then
            for i, button in manager:EnumerateBagButtons() do
                print(("  %d %s 顯示=%s alpha=%.2f 我們藏的=%s"):format(i,
                    button.GetName and button:GetName() or "(無名)", tostring(button:IsShown()),
                    button:GetAlpha(), tostring(hiddenByUs[button] or false)))
            end
        else
            print("  MainMenuBarBagManager 讀不到")
        end
    end,
}
