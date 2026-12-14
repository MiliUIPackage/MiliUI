------------------------------------------------------------
-- MiliUI Enhance: KeystoneLoot 專精快速切換
--
-- KeystoneLoot 視窗右上角外側（催化器那條的上面）多一排圖示：「全部」＋目前職業的每個專精。
-- 點一下等於在職業下拉選單裡選那一項（寫 filters.specId）；清單、下拉的文字、催化器欄都由
-- KeystoneLoot 自己的觀察者跟著更新，這裡不重畫它的任何東西。
--   · 顯示的是**職業下拉目前選的職業**（filters.classId），不一定是自己的職業；換職業就換一排。
--   · 圖示用官方的專精圖示，「全部」用職業圖示（classicon-<職業> atlas）；名字寫在圖示下緣，
--     跟 KeystoneLoot 裝備圖示上寫部位（手、飾品）是同一種寫法。滑過有工具提示寫全名，
--     給名字長、圖示寫不下的語系用。
--   · 三態照技能 miliui-color-states，色源＝那個職業的職業色：
--       閒置＝圖示去飽和壓暗、職業色邊 α0.55；滑過＝圖示全彩、邊 α0.85；
--       選中＝圖示全彩、邊 α1 ＋圖示下方一條職業色底線。字一律白。
--
-- 掛法（不改 KeystoneLoot 的介面檔）：
--   · 跟 KeystoneLoot_GearStats 一樣掛在 UIParent、錨在 KeystoneLootFrame 上，顯示跟著它的
--     OnShow／OnHide 走。不當它的子框 —— 它有自己的視窗縮放，子框的 1px 邊會被縮成非整數像素
--     （.claude/notes/wow-1px-border-rules.md 成因 ②）。改成照它的縮放算圖示大小，所以圖示
--     跟它的裝備圖示一樣大，也一定塞得進視窗頂邊到催化器欄之間那 40 單位（催化器錨在 -40）。
--   · 讀寫篩選走 KeystoneLoot 的 DB 模組（Get／Set／AddObserver），公開的 KeystoneLootAPI 沒有篩選。
--
-- ⚠ 跟 GearStats 一樣依賴 KeystoneLoot/modules/api.lua 結尾那一行本地修補（`_G.KeystoneLootNS`）。
--   上游更新洗掉時整支靜默不啟用；守門在 .claude/scripts/check_forks.py、
--   重套跑 .claude/patches/KeystoneLoot-expose-namespace.py。
------------------------------------------------------------
local _, ns = ...

local P = ns.P
local S = MiliUI.Style

local DB        -- KeystoneLoot 的 DB 模組
local Host      -- KeystoneLootFrame

------------------------------------------------------------
-- 常數
------------------------------------------------------------
-- 版面：KeystoneLoot 的單位，排版時乘上它的視窗縮放
local ICON      = 28    -- 跟 KeystoneLoot 裝備圖示的內容區一樣大
local GAP       = 3     -- 圖示之間
local TOP_Y     = -3    -- 頂邊離視窗頂邊（催化器欄在 -40）
local LABEL_H   = 11    -- 名字底下那條黑底的高
local FONT_SIZE = 10
-- 實體像素
local BORDER_PX   = 1
local LINE_PX     = 2   -- 選中的底線
local LINE_GAP_PX = 2   -- 底線離圖示

-- 三態：邊框 alpha（職業色不打折，只調 alpha）
local EDGE_ALPHA = { idle = 0.55, hover = 0.85, on = 1 }
local IDLE_DIM   = 0.5  -- 閒置時圖示的亮度（再加去飽和）

local CLASS_ATLAS = "classicon-%s"
local FALLBACK_ICON = 134400   -- INV_Misc_QuestionMark

------------------------------------------------------------
-- 狀態
------------------------------------------------------------
local bar
local buttons = {}      -- 池：最多「全部」＋四個專精，建了就不丟
local entries = {}      -- 目前這一排：{ specId, label, tip, atlas, icon }
local cr, cg, cb = 1, 1, 1

------------------------------------------------------------
-- 上色
------------------------------------------------------------
local function Paint(btn)
    local state = btn.selected and "on" or btn.hover and "hover" or "idle"
    local a = EDGE_ALPHA[state]
    for _, edge in ipairs(btn.edges) do edge:SetVertexColor(cr, cg, cb, a) end

    local idle = state == "idle"
    btn.icon:SetDesaturated(idle)
    local v = idle and IDLE_DIM or 1
    btn.icon:SetVertexColor(v, v, v)

    btn.underline:SetVertexColor(cr, cg, cb, 1)
    btn.underline:SetShown(btn.selected)
end

------------------------------------------------------------
-- 按鈕
------------------------------------------------------------
local function WhiteTexture(btn, layer, sub)
    local t = btn:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(1, 1, 1, 1)
    return P.NoSnap(t)
end

local function OnClick(self)
    local entry = entries[self.index]
    if not entry or DB:Get("filters.specId") == entry.specId then return end
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
    DB:Set("filters.specId", entry.specId)   -- 觀察者會叫回 Refresh
end

local function OnEnter(self)
    self.hover = true
    Paint(self)
    local entry = entries[self.index]
    if entry then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(entry.tip, 1, 1, 1)
        GameTooltip:Show()
    end
end

local function OnLeave(self)
    self.hover = false
    Paint(self)
    GameTooltip:Hide()
end

local function CreateSpecButton(index)
    local btn = CreateFrame("Button", nil, bar)
    btn.index = index

    btn.icon = P.NoSnap(btn:CreateTexture(nil, "ARTWORK"))

    -- 名字：圖示下緣一條黑底＋白字
    btn.labelBg = WhiteTexture(btn, "ARTWORK", 2)
    btn.labelBg:SetVertexColor(0, 0, 0, 0.6)
    btn.label = btn:CreateFontString(nil, "OVERLAY")
    btn.label:SetFont(S.Font, FONT_SIZE, "")   -- 先給字型才能 SetText
    btn.label:SetTextColor(1, 1, 1)
    btn.label:SetShadowOffset(1, -1)
    btn.label:SetShadowColor(0, 0, 0, 1)
    btn.label:SetWordWrap(false)
    btn.label:SetJustifyH("CENTER")
    btn.label:SetPoint("CENTER", btn.labelBg, "CENTER", 0, 0)

    -- 1px 邊：上下兩條吃滿寬，左右兩條夾在中間（角落不重疊，α 才不會在角上疊亮）
    btn.edges = {
        WhiteTexture(btn, "OVERLAY"), WhiteTexture(btn, "OVERLAY"),
        WhiteTexture(btn, "OVERLAY"), WhiteTexture(btn, "OVERLAY"),
    }

    btn.underline = WhiteTexture(btn, "OVERLAY")

    btn:SetScript("OnClick", OnClick)
    btn:SetScript("OnEnter", OnEnter)
    btn:SetScript("OnLeave", OnLeave)
    return btn
end

------------------------------------------------------------
-- 排版：每次顯示、換職業、KeystoneLoot 改視窗縮放、UI 縮放變了都重算
-- （1px 不能在建立時算一次存起來，規則見 wow-1px-border-rules ③）
------------------------------------------------------------
local function Layout()
    if not bar then return end
    local ratio = Host:GetEffectiveScale() / bar:GetEffectiveScale()
    local size  = ICON * ratio
    local gap   = GAP * ratio
    local px    = P.Pixel(BORDER_PX, bar)
    local line  = P.Pixel(LINE_PX, bar)
    local lineGap = P.Pixel(LINE_GAP_PX, bar)
    local fontSize = math.max(8, math.floor(FONT_SIZE * ratio + 0.5))

    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", Host, "TOPRIGHT", 2, TOP_Y * ratio)

    local n = #entries
    bar:SetSize(math.max(1, n * size + math.max(0, n - 1) * gap), size + lineGap + line)

    for i, btn in ipairs(buttons) do
        if i <= n then
            btn:SetSize(size, size)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * (size + gap), 0)

            local top, bottom, left, right = btn.edges[1], btn.edges[2], btn.edges[3], btn.edges[4]
            top:ClearAllPoints()
            top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(px)
            bottom:ClearAllPoints()
            bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(px)
            left:ClearAllPoints()
            left:SetPoint("TOPLEFT", 0, -px); left:SetPoint("BOTTOMLEFT", 0, px); left:SetWidth(px)
            right:ClearAllPoints()
            right:SetPoint("TOPRIGHT", 0, -px); right:SetPoint("BOTTOMRIGHT", 0, px); right:SetWidth(px)

            btn.icon:ClearAllPoints()
            btn.icon:SetPoint("TOPLEFT", px, -px)
            btn.icon:SetPoint("BOTTOMRIGHT", -px, px)

            btn.labelBg:ClearAllPoints()
            btn.labelBg:SetPoint("BOTTOMLEFT", btn.icon, "BOTTOMLEFT")
            btn.labelBg:SetPoint("BOTTOMRIGHT", btn.icon, "BOTTOMRIGHT")
            btn.labelBg:SetHeight(LABEL_H * ratio)

            if btn.fontSize ~= fontSize then
                btn.fontSize = fontSize
                btn.label:SetFont(S.Font, fontSize, "")
            end
            btn.label:SetWidth(size - 2 * px)

            btn.underline:ClearAllPoints()
            btn.underline:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -lineGap)
            btn.underline:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -lineGap)
            btn.underline:SetHeight(line)
        end
    end
end

------------------------------------------------------------
-- 內容：照 KeystoneLoot 目前選的職業／專精重排
------------------------------------------------------------
local function BuildEntries(classId)
    wipe(entries)
    local info = classId and classId ~= 0 and C_CreatureInfo.GetClassInfo(classId)
    if not info then return end

    local color = C_ClassColor.GetClassColor(info.classFile)
    if color then cr, cg, cb = color:GetRGB() else cr, cg, cb = 1, 1, 1 end

    entries[1] = {
        specId = 0,
        label  = ALL or "全部",
        tip    = ALL_SPECS or "所有專精",
        atlas  = CLASS_ATLAS:format(info.classFile:lower()),
    }
    for index = 1, C_SpecializationInfo.GetNumSpecializationsForClassID(classId) or 0 do
        local specId, specName, _, icon = GetSpecializationInfoForClassID(classId, index)
        if specId then
            entries[#entries + 1] = { specId = specId, label = specName, tip = specName, icon = icon }
        end
    end
end

local function SetIcon(tex, entry)
    if entry.atlas and C_Texture.GetAtlasInfo(entry.atlas) then
        tex:SetAtlas(entry.atlas)
    else
        tex:SetTexture(entry.icon or FALLBACK_ICON)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)   -- 裁掉內建圖示的外框，跟 KeystoneLoot 一樣
    end
end

local function Refresh()
    if not bar or not bar:IsShown() then return end

    BuildEntries(DB:Get("filters.classId"))
    local current = DB:Get("filters.specId")

    for i, entry in ipairs(entries) do
        local btn = buttons[i] or CreateSpecButton(i)
        buttons[i] = btn
        SetIcon(btn.icon, entry)
        btn.label:SetText(entry.label)
        btn.selected = entry.specId == current
        btn:Show()
    end
    for i = #entries + 1, #buttons do
        buttons[i].hover = false
        buttons[i]:Hide()
    end

    Layout()
    for i = 1, #entries do Paint(buttons[i]) end
end

------------------------------------------------------------
-- 跟著 KeystoneLoot 視窗開關
------------------------------------------------------------
local function CreateBar()
    bar = CreateFrame("Frame", nil, UIParent)
    bar:SetFrameStrata(Host:GetFrameStrata())
    bar:Hide()
    bar:RegisterEvent("UI_SCALE_CHANGED")
    bar:RegisterEvent("DISPLAY_SIZE_CHANGED")
    bar:SetScript("OnEvent", function(self)
        if self:IsShown() then Layout() end
    end)
end

local function OnHostShow()
    if not bar then CreateBar() end
    bar:SetFrameStrata(Host:GetFrameStrata())
    bar:Show()
    Refresh()
end

local function OnHostHide()
    if bar then bar:Hide() end
end

------------------------------------------------------------
-- 啟動
------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if not C_AddOns.IsAddOnLoaded("KeystoneLoot") then return end

    local KSL = _G.KeystoneLootNS
    DB = type(KSL) == "table" and KSL.DB
    Host = _G.KeystoneLootFrame
    -- 命名空間那行修補被洗掉、或上游改了 DB 的介面：整支不啟用（不報錯、不留半套 UI）
    if type(DB) ~= "table" or not Host
        or type(DB.Get) ~= "function" or type(DB.Set) ~= "function"
        or type(DB.AddObserver) ~= "function"
        or type(GetSpecializationInfoForClassID) ~= "function" then
        DB, Host = nil, nil
        return
    end

    -- 職業下拉、角色下拉、匯入都會先寫 classId 再寫 specId；兩個都聽，換職業時先換一排
    DB:AddObserver("filters.classId", Refresh)
    DB:AddObserver("filters.specId", Refresh)
    -- KeystoneLoot 設定裡的「視窗縮放」直接 SetScale，不發事件
    hooksecurefunc(Host, "SetScale", function()
        if bar and bar:IsShown() then Layout() end
    end)

    Host:HookScript("OnShow", OnHostShow)
    Host:HookScript("OnHide", OnHostHide)
    if Host:IsShown() then OnHostShow() end
end)
