------------------------------------------------------------
-- 設定頁的預覽（也是編輯器）
--
--   local pv = ns.Preview.Create(parent, key, width)   條頁建一次
--   pv:Refresh()                                       照目前設定重畫
--   ns.Preview.Refresh(key)                            設定改了（任何地方）叫這支
--   ns.Preview.Create(parent, key, nil, { bare = true, drop = 放置目標 })
--                                                      畫面編輯（Options/LiveEdit.lua）的實例：同一套格子、同一份
--                                                      Fill／Wire，只是沒有底框／捲動／效果列／內距、「＋」在框外，
--                                                      放置目標換成畫面上別條的假格（見 CreateBare）
--
-- 畫的是**我們自己的假框**，不碰真實條：
--   * 真實尺寸：版面照 ns.Layout.Compute 算（每列上限、間距、兩列尺寸、成長方向），
--     比可用寬大就水平捲動，太高就垂直捲動（滾輪；有橫向溢出時 Shift＋滾輪橫捲）。
--   * 外觀走 ns.Decorate.ApplyPreview：跟真實條同一套邊框／縮放／轉圈色／文字樣式。
--   * 假資料：奇數格「冷卻中」（轉圈＋倒數「15」＋去飽和），偶數格就緒。核心／輔助技能與自訂圖示群組不畫假冷卻，
--     改由底下的效果預覽列按了才在第一個技能格演示五秒（冷卻中／增益持續時間／觸發發光／就緒發光）。技能印充能「2」、
--     增益印層數「2」；長條跑一個十五秒的循環（名字＝法術名、時間 15→0）。
--
-- 互動
--   左鍵點格         → 逐法術面板（Options/SpellPopover.lua）
--   右鍵點格         → 選單：設定／移到 ›（放得進去的條，同拖曳）／從這條移除（Preview.CellMenuItems，點擊層共用）
--   中鍵點格         → 移除（從這條拿掉、不再顯示）。移除的不留在預覽上，要加回來按「＋」
--                      （暴雪清單上的法術記在 spells[spec].hidden、挑選器第一區列得到；自己加的項目整筆刪掉）
--   拖曳（門檻 3px） → 排序（spells[spec].order[key] 寫完整清單，跟舊的用 Catalog.MergeOrder 合併：
--                      這次沒列到的不丟）；拖到左欄的自訂群組上＝拉進那一群（groupOf），拖回原本的檢視器上＝清掉 groupOf
-- 天賦沒點的暴雪法術（Catalog.Unlearned）：畫面上沒有，預覽照樣列在它的位置、圖示畫灰（同暴雪設定面板、
--   同沒學會的自訂法術），照樣能拖、能移除；換到有它的天賦就出現在排好的地方
--   最右邊「＋」     → 挑選器（Options/Picker.lua）
-- 光環格（自訂項目 kind = "aura"）跟其他格一樣：可以拖到條上任意位置（同一張 order 表）、拖到左欄群組，
-- 中鍵＝整筆移除，左鍵照樣開逐法術面板。
-- 自訂項目（"c:<index>"／"k:<uid>"／"p:<uid>"／"w:<uid>"）拖到左欄＝改它的 bar（任何一條都收，含四條檢視器與長條類的條）；
-- 寬層（戰隊／職業／角色）的那一筆只有一份，改 bar 等於每個看得到它的專精都跟著搬。
-- 範圍記號：寬層的自訂項目右上角一個 10×10 的小記號（Media/scope-class.png 盾牌、scope-shared.png
-- 兩個人像、scope-char.png 單一人像，Pillow 腳本產生），黑底、職業層染職業色、戰隊層與角色層白；
-- 滑過提示寫範圍。專精層不畫。
-- 長條格的自訂項目：名字＝法術／物品名、跑同一個十五秒假條；沒學會的自訂法術圖示灰掉。
-- 以增益取代（overrides[id].replaceWith）：那一格右下角畫一個 12×12、1px 黑邊的增益圖示當記號；
-- 被拿去取代的增益不在任何一條的清單上（Catalog.Bar 拿掉了），預覽自然不列（跟真實條一致）。
-- 格數上限＋溢出（Core/Overflow.lua；預覽用 Catalog.OverflowStatic：每一格都算顆數）：
--   來源條：溢出去的那幾格畫暗（0.35）＋右下角「→」＋提示「溢出到：X」；照樣能拖（順序決定哪幾顆溢出）、中鍵移除
--   接收條：溢來的格畫在尾端（「＋」前面）＋同樣的記號＋提示「來自：A」；外觀照這條。**不能拖**（順序屬於來源條，
--          拖了跳彈窗，附「前往那條」）；中鍵移除對來源條生效（移除本來就不分條：hidden／整筆刪掉）
-- 不顯示（只給其他插件讀取；逐法術 hidden，Catalog.HiddenOnly）：畫面上不放，預覽照樣列（點得到才取消得了），
--   畫暗（同其他暗格 0.35）＋**左上角**一顆 10×10 的「眼睛劃一撇」（Media/hidden.png，同範圍記號的框；右上角是範圍記號）＋提示說明
-- 戰隊層項目對這隻角色被排除（DB_Custom.lua「戰隊層的排除」；Catalog.Bar(key, true) 照 order 列進來、Catalog.ExcludedKind）：
--   同「不顯示」的畫法（暗 0.35＋左上角眼睛記號）＋提示寫哪一種排除；點、右鍵、移除、拖曳照常（是戰隊層那一筆本身）。
--   畫面編輯的假格（bare）同一支 Fill，也是暗格
-- 圓環條（layout.style ＝ "rings"）：圓環格（NewRingCell：軌道貼圖＋環形 swipe 的 Cooldown＋圖示框）照 Layout.Compute 的同心幾何排，
--   每一圈都跑假的十五秒循環；圓環條只收增益，技能冷卻與自訂法術／物品標暗＋提示寫原因（光環格照畫成一圈）；「＋」放在整組圓環右邊。格子是一層套一層的正方形 ⇒ 內圈的框層級高（滑鼠內圈優先）；
--   拖曳的插入位置照「游標離圓心多遠」挑最近的那一圈（InsertionAt）。效果預覽列與發光樣本不畫（圓環條不畫發光）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W, P = ns.W, ns.P

ns.Preview = {}
local Preview = ns.Preview

local WHITE     = "Interface\\BUTTONS\\WHITE8X8"
local QUESTION  = 134400
local PAD       = 10
local MAX_H     = 170
local MIN_H     = 56
local DRAG_MIN  = 3
local BARE_DROP_MARGIN = 12      -- 畫面編輯：游標離格子這麼近還算在這條上（插在頭尾）
local CYCLE     = 15
local AURA_SRC  = { buffs = true, buffbars = true }
-- 不畫假冷卻、改用效果預覽列的條：核心／輔助技能與自訂圖示群組（使用者 2026-10-03）。
-- 增益類（增益圖示、增益長條）本來就沒有假冷卻；長條類另有十五秒假條
local function NoFakeCD(key)
    if key == "essential" or key == "utility" then return true end
    local b = ns.DB.BarTable(key)          -- BarCfg 定義在下面，這裡直接問
    return type(b) == "table" and b.source == "custom" and b.kind ~= "bars" or false
end

-- 效果預覽列（NoFakeCD 的條才有，平常不畫假冷卻；長條類同一條列放的是 STACK_BUTTONS）：按一下，**第一個技能格**演示那個效果 FX_SECS 秒
--   （倒數類會拉長到門檻＋3 秒，見 StartFx）
--   （光環格、被移除的格不算；整排一起演示太吵，看一格就知道長相）
--   cooldown  冷卻中：轉圈＋倒數＋去飽和／冷卻狀態效果（倒數照設定的小數門檻與低秒變色）
--   aura      增益持續時間：同上，倒數用增益那一段的換色
--   proc／ready／full／active  觸發／就緒／充能滿了／增益期間發光：照這條的發光設定畫在那一格上（條層的樣式與顏色，不看開關）；
--             圖示交給 Masque 時跟著皮的形狀（Glow.GlowShape，同真實格）
--   press     按鍵鏡射：每 FX_PRESS_EVERY 秒閃 FX_PRESS_ON 秒（貼圖與真實格同一支 Keybinds.PressTexture，
--             透明度照這條的 icon.pressFlashAlpha；沒勾「按鍵閃光」也照樣演示，看長相用）
local FX_H, FX_SECS = 30, 5          -- FX_H：效果列只有一列時的高（換行後是 pv.fxH）
local FX_BTN_H, FX_PAD_Y, FX_GAP_X, FX_GAP_Y = 20, 5, 6, 4
local FX_PRESS_SECS, FX_PRESS_EVERY, FX_PRESS_ON = 6, 1.5, 0.15
-- on：這條實際（主題繼承後）有沒有啟用那個效果 ⇒ 按鈕用 primary（職業色）；冷卻中沒有開關、一律算開著。
-- 只是配色：沒啟用的照樣按得下去、照樣演示（看長相用）
local FX_BUTTONS = {
    { kind = "cooldown", label = L["On cooldown"],      on = function() return true end },   -- 冷卻一律會顯示：當成開著
    { kind = "aura",     label = L["Buff duration"],    on = function(k) return ns.Setting(k, "icon.showAuraTime") ~= false end },
    { kind = "proc",     label = L["Proc glow"],        on = function(k) return ns.Setting(k, "glow.proc.enabled") and true or false end },
    { kind = "ready",    label = L["Ready glow"],       on = function(k) return ns.Setting(k, "glow.ready.enabled") and true or false end },
    { kind = "full",     label = L["Glow at max charges"], on = function(k) return ns.Setting(k, "glow.full.enabled") and true or false end },
    { kind = "active",   label = L["Glow during buff"], on = function(k) return ns.Setting(k, "glow.active.enabled") and true or false end },
    { kind = "press",    label = L["Flash on key press"], on = function(k) return ns.Setting(k, "icon.pressFlash") and true or false end },
}
-- 長條類（增益長條、自訂長條群組）的預覽列只有一顆開關：層數預覽（增益格印假層數「2」，讓玩家看著調層數字的位置）。
-- 按一下開、再按一次關；primary ＝ 開著。不存檔：預覽框一隱藏就關（每次進這頁都是關的）
local STACK_BUTTONS = {
    { label = L["Show stacks"], on = function(_, pv) return pv.showStacks and true or false end,
      click = function(pv) pv.showStacks = not pv.showStacks; pv:Refresh() end },
}

local instances = {}
-- 畫面編輯（Options/LiveEdit.lua）的實例：一條一個，畫在畫面上那條的位置（bare）
local live = {}

------------------------------------------------------------
-- 小工具
------------------------------------------------------------
local function Cursor(frame)
    local s = frame:GetEffectiveScale()
    if not s or s <= 0 then s = 1 end
    local x, y = GetCursorPosition()
    return x / s, y / s
end

local function BarCfg(key) return ns.DB.BarTable(key) end

-- 長條寬 0 ＝ 跟核心技能第一列同寬（跟 Bars 的算法同一條）
local function Sizing(key, bar)
    local layout = type(bar.layout) == "table" and bar.layout or {}
    if bar.kind ~= "bars" then
        -- 圓環：同 Bars 的 BarSize（基準直徑沿用 size.w，環寬／間距／方向在條的 ring 子表）
        if ns.Layout.IsRings(layout, bar.kind, bar.source) then return { style = "rings", size = layout.size, ring = bar.ring } end
        -- 核心／輔助存著 rings（圓環條只收增益）：照圖示排
        if layout.style == "rings" then return ns.Layout.AsIcons(layout) end
        return layout
    end
    local cfg = type(bar.bar) == "table" and bar.bar or {}
    local w = tonumber(cfg.width) or 0
    if w <= 0 then
        local ess = BarCfg("essential")
        w = ess and ns.Layout.FirstRowWidth(#ns.Catalog.Bar("essential"), Sizing("essential", ess)) or 0
        if w <= 0 then w = (type(layout.size) == "table" and tonumber(layout.size.w)) or 200 end
        local m = tonumber(cfg.minWidth) or 0
        if m > w then w = m end
    end
    local h = tonumber(cfg.height) or 20
    -- 直向（F8c）：「寬」是條長、「高」是粗細 ⇒ 格子轉 90 度，條並排（Layout.Compute 看 vertical）
    local vertical = cfg.vertical and true or false
    w, h = ns.Layout.BarCellSize(w, h, vertical)
    return { maxPerRow = 1, spacing = layout.spacing, grow = layout.grow, size = { w = w, h = h }, vertical = vertical }
end

local function SetupFont(fs, size)
    ns.Media.SetFont(fs, size or 12, "OUTLINE")
    fs:SetText("")
end

------------------------------------------------------------
-- 範圍記號（寬層的自訂項目：戰隊／職業／角色）：右上角 10×10，黑底＋圖案（Pillow 腳本畫的白色圖案，染色用 SetVertexColor）
------------------------------------------------------------
local SCOPE_MARK_TEX = {
    shared = "Interface\\AddOns\\MiliUI_CooldownManager\\Media\\scope-shared.png",
    class  = "Interface\\AddOns\\MiliUI_CooldownManager\\Media\\scope-class.png",
    char   = "Interface\\AddOns\\MiliUI_CooldownManager\\Media\\scope-char.png",
}
local SCOPE_MARK = 10
-- 不顯示（只給其他插件讀取）的記號：同一個框（黑底＋內縮 1px 的白色圖案），畫在左上角、染灰白
local HIDDEN_MARK_TEX = "Interface\\AddOns\\MiliUI_CooldownManager\\Media\\hidden.png"

local function NewScopeMark(ov, anchor, corner)
    corner = corner or "TOPRIGHT"
    local m = CreateFrame("Frame", nil, ov)
    m:SetSize(SCOPE_MARK, SCOPE_MARK)
    m:SetPoint(corner, anchor, corner, 0, 0)
    m:SetFrameLevel(ov:GetFrameLevel() + 2)
    local bg = m:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 1)
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetPoint("TOPLEFT", 1, -1)
    m.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    m:Hide()
    return m
end

-- scope ＝ "shared"｜"class"｜"char" 才畫；其餘收起來（格子是池化的，一定要明確收）
local function PaintScopeMark(m, scope)
    if not m then return end
    local tex = SCOPE_MARK_TEX[scope]
    if not tex then m:Hide() return end
    m.icon:SetTexture(tex)
    if scope == "class" then
        m.icon:SetVertexColor(W.Accent(1))
    else
        m.icon:SetVertexColor(1, 1, 1, 1)
    end
    m:Show()
end

local function NewHiddenMark(ov, anchor)
    local m = NewScopeMark(ov, anchor, "TOPLEFT")
    m.icon:SetTexture(HIDDEN_MARK_TEX)
    m.icon:SetVertexColor(0.85, 0.85, 0.85, 1)
    return m
end

------------------------------------------------------------
-- 類別角標（只畫在預覽格，真實條不畫）：底部一條黑底白字「飾品／裝備／種族／防禦／光環」，一眼看出這格是什麼。
-- 掛在格子本身（不是 ov）、層級夾在轉圈與 ov 之間：倒數／充能字、取代記號、邊框都蓋在它上面。
-- 只有圖示格畫；圓環格只收增益、長條格有名字，都不畫。
--   飾品／裝備：暴雪的裝備欄項目（equipSlot）、自訂的裝備欄位／飾品欄增益（slot）；13／14 欄叫飾品，其餘叫裝備
--   種族：種族技能那一筆（racial）或在 Presets.RACIALS 裡
--   防禦：在 Presets.DEFENSIVES 裡，或暴雪標了 BIG_DEFENSIVE（C_UnitAuras.AuraIsBigDefensive；只當補充，暴雪會漏標）
--   斷控：在 Presets.CONTROLS 裡（不拿 C_Spell.IsSpellCrowdControl 補：緩速之類也算進去，太雜）
--   光環：自訂光環格，放在增益類以外的條上才標（增益條上每格都是光環，標了只是雜訊）
------------------------------------------------------------
local TAG_H = 12
local TRINKET_SLOT = { [13] = true, [14] = true }

local function NewTag(c)
    local t = CreateFrame("Frame", nil, c)
    t:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
    t:SetHeight(TAG_H)
    t:SetFrameLevel(c:GetFrameLevel() + 4)
    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.75)
    t.text = t:CreateFontString(nil, "OVERLAY")
    ns.Media.SetFont(t.text, 10)
    t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
    t.text:SetTextColor(1, 1, 1, 1)
    t.text:SetWordWrap(false)
    t:Hide()
    return t
end

-- BIG_DEFENSIVE 旗標：明文 spellID 隨時能問（不受秘密限制），每個 ID 問一次就記住
local bigDefMemo = {}
local function BigDefensive(spellID)
    if type(spellID) ~= "number" then return false end
    local v = bigDefMemo[spellID]
    if v == nil then
        local fn = C_UnitAuras and C_UnitAuras.AuraIsBigDefensive
        local ok, r = false, nil
        if fn then ok, r = pcall(fn, spellID) end
        v = (ok and ns.Catalog.Plain(r) == true) and true or false
        bigDefMemo[spellID] = v
    end
    return v
end

local function TagOf(key, info)
    if not info then return nil end
    local slot = info.equipSlot or info.slot
    if type(slot) == "number" then
        return TRINKET_SLOT[slot] and L["Trinket"] or L["Gear"]
    end
    local PR = ns.Presets
    local sid, oid = info.spellID, info.overrideSpellID
    if info.racial or PR.IsRacial(sid) or PR.IsRacial(oid) then return L["Racial"] end
    if PR.IsDefensive(sid) or PR.IsDefensive(oid) or BigDefensive(sid) or BigDefensive(oid) then
        return L["Def"]
    end
    if PR.IsControl(sid) or PR.IsControl(oid) then return L["CC"] end
    if info.custom and info.kind == "aura" and not AURA_SRC[key] then return L["Aura"] end
    return nil
end

local function PaintTag(c, key, info)
    local t = c.tag
    if not t then return end
    local text = c.kind == "icons" and TagOf(key, info) or nil
    if not text then t:Hide() return end
    t.text:SetText(text)
    t:Show()
end

------------------------------------------------------------
-- 格子
------------------------------------------------------------
local function NewIconCell(canvas)
    local c = CreateFrame("Frame", nil, canvas)
    c:EnableMouse(true)
    c.Icon = c:CreateTexture(nil, "ARTWORK")
    c.Icon:SetAllPoints()
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, c, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints()
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetSwipeTexture then pcall(cd.SetSwipeTexture, cd, WHITE, 1, 1, 1, 1) end
        -- 循環：轉完一圈重來（自己的框，隨便掛）
        cd:SetScript("OnCooldownDone", function(self)
            if c.onCD and c:IsVisible() then self:SetCooldown(GetTime(), CYCLE) end
        end)
        c.Cooldown = cd
    end
    local ov = CreateFrame("Frame", nil, c)
    ov:SetAllPoints()
    ov:SetFrameLevel(c:GetFrameLevel() + 5)
    c.overlay = ov
    c.cdText = ov:CreateFontString(nil, "OVERLAY")
    SetupFont(c.cdText, 16)
    c.chargeText = ov:CreateFontString(nil, "OVERLAY")
    SetupFont(c.chargeText, 12)
    c.stackText = ov:CreateFontString(nil, "OVERLAY")
    SetupFont(c.stackText, 12)
    -- 自訂文字（M）：增益類的格照逐法術的設定畫（Text.ApplyPreviewIcon）
    -- 放在 ov 上面一層的子框：ov 的 OVERLAY 7 是邊框（Decorate.ApplyPreview 的 MakeBorder），同框同層會被蓋到
    local lf = CreateFrame("Frame", nil, ov)
    lf:SetAllPoints()
    lf:SetFrameLevel(ov:GetFrameLevel() + 2)
    c.labelText = lf:CreateFontString(nil, "OVERLAY")
    SetupFont(c.labelText, 12)
    c.labelText:Hide()
    -- 以增益取代的記號：右下角一個小圖示（外框 1px 黑），層級在倒數／充能字的上面
    local mark = CreateFrame("Frame", nil, ov)
    mark:SetSize(14, 14)
    mark:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 0, 0)
    mark:SetFrameLevel(ov:GetFrameLevel() + 2)
    local mbg = mark:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0, 0, 0, 1)
    mark.icon = mark:CreateTexture(nil, "ARTWORK")
    mark.icon:SetPoint("TOPLEFT", 1, -1)
    mark.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    mark.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mark:Hide()
    c.replaceMark = mark
    -- 溢出記號（來源條溢出去的格、接收條溢來的格）：右下角一個「→」；有取代記號時排在它左邊
    local om = ov:CreateFontString(nil, "OVERLAY")
    ns.Media.SetFont(om, 12, "OUTLINE")
    om:SetText("→")
    om:SetTextColor(1, 0.82, 0, 1)
    om:Hide()
    c.ovMark = om
    c.scopeMark = NewScopeMark(ov, ov)
    c.hiddenMark = NewHiddenMark(ov, ov)
    c.tag = NewTag(c)
    c.kind = "icons"
    c.isPlus, c.hiddenItem, c.dragging = false, false, false
    return c
end

-- 圓環格：圖示格＋軌道（格子自己最底層的貼圖，Cooldown 子框畫在它上面）＋圖示換到 Cooldown 上面一層的框（同真實格的 rec.ringIcon）。
-- 外觀由 Decorate.ApplyRingPreview 套（環形 swipe、reverse、填色、軌道色、圖示位置），文字由 Text.ApplyRingPreview 錨
local RING_LIFT = 40
local function NewRingCell(canvas)
    local c = NewIconCell(canvas)
    c.ringTrack = c:CreateTexture(nil, "BACKGROUND")
    c.ringTrack:SetAllPoints()
    local ri = CreateFrame("Frame", nil, c)
    ri:SetAllPoints()
    ri:SetFrameLevel(((c.Cooldown and c.Cooldown:GetFrameLevel()) or c:GetFrameLevel()) + 1)
    c.Icon:SetParent(ri)
    c.ringIcon = ri
    -- 每個子孫框相對格子的層級差（換層級時照這張表重設：不管客戶端會不會連帶調整子框，結果都一樣）
    local offs = {}
    local base = c:GetFrameLevel()
    local function Walk(f)
        for _, ch in ipairs({ f:GetChildren() }) do
            offs[#offs + 1] = { f = ch, d = ch:GetFrameLevel() - base }
            Walk(ch)
        end
    end
    Walk(c)
    c.levelOffs = offs
    c.kind = "rings"
    return c
end

-- 圓環格的層級：內圈（rank 小）高，滑鼠在一層套一層的正方形上內圈優先
local function SetRingLevel(c, lvl)
    if c:GetFrameLevel() == lvl then return end
    c:SetFrameLevel(lvl)
    for _, o in ipairs(c.levelOffs or {}) do o.f:SetFrameLevel(lvl + o.d) end
    if c.glowHost then c.glowHost:SetFrameLevel(lvl + 3) end
end

local function NewBarCell(canvas)
    local c = CreateFrame("Frame", nil, canvas)
    c:EnableMouse(true)
    local icon = CreateFrame("Frame", nil, c)
    icon.Icon = icon:CreateTexture(nil, "ARTWORK")
    icon.Icon:SetAllPoints()
    icon.Applications = icon:CreateFontString(nil, "OVERLAY")
    SetupFont(icon.Applications, 12)
    c.Icon = icon
    local bar = CreateFrame("StatusBar", nil, c)
    bar:SetMinMaxValues(0, 1)
    bar:SetStatusBarTexture(WHITE)
    bar.BarBG = bar:CreateTexture(nil, "BACKGROUND")
    bar.Name = bar:CreateFontString(nil, "OVERLAY")
    SetupFont(bar.Name, 12)
    bar.Duration = bar:CreateFontString(nil, "OVERLAY")
    SetupFont(bar.Duration, 12)
    -- 火花（bar.spark）：填充末端一條 2px 亮線；錨點與顯示由 Decorate 的 ApplyBarLook 管（ownPip）
    bar.Pip = bar:CreateTexture(nil, "OVERLAY")
    bar.Pip:SetTexture(WHITE)
    bar.Pip:SetVertexColor(1, 1, 1, 0.9)
    bar.Pip:SetWidth(2)
    bar.Pip:SetAlpha(0)
    bar.ownPip = true
    c.Bar = bar
    local ov = CreateFrame("Frame", nil, c)
    ov:SetAllPoints()
    ov:SetFrameLevel(c:GetFrameLevel() + 5)
    c.overlay = ov
    c.scopeMark = NewScopeMark(ov, icon)       -- 長條：記號在左邊圖示那一格的右上角
    c.hiddenMark = NewHiddenMark(ov, icon)     -- 不顯示的記號：圖示那一格的左上角
    -- 層數字墊到邊框（ov）與發光之上：真實條是 Text.ApplyBar 把它換父層到 TextHolder（overlay ＋TEXT_LIFT），
    -- 預覽格沒有 rec 走不到那條路，這裡直接建一層同高度的框
    local th = CreateFrame("Frame", nil, c)
    th:SetAllPoints()
    th:SetFrameLevel(ov:GetFrameLevel() + ns.Text.TEXT_LIFT)
    icon.Applications:SetParent(th)
    c.kind = "bars"
    c.isPlus, c.hiddenItem, c.dragging = false, false, false
    return c
end

local function NewPlusCell(canvas)
    local c = CreateFrame("Frame", nil, canvas, "BackdropTemplate")
    c:EnableMouse(true)
    W.Stylize(c, { 0.115, 0.115, 0.115, 1 }, { W.Accent(0.6) })
    local fs = c:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontTitle)
    fs:SetPoint("CENTER")
    fs:SetText("+")
    c.label = fs
    c.isPlus, c.hiddenItem, c.dragging = true, false, false
    c:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.23, 0.23, 0.23, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Add spells to this bar"])
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.115, 0.115, 0.115, 1)
        GameTooltip:Hide()
    end)
    return c
end

------------------------------------------------------------
-- 寫入（本專精的 spells 表）
------------------------------------------------------------
local function Changed(level, ...)
    for i = 1, select("#", ...) do
        local k = select(i, ...)
        if k then Preview.Refresh(k) end
    end
    ns.Options.ApplyEngine(level or "membership")
    -- 群組的內容變了：左欄「這個專精沒有內容」的標記跟著對一次
    if ns.Sidebar and ns.Sidebar.RefreshEmpty then ns.Sidebar.RefreshEmpty() end
end

function Preview.SetHidden(key, id, hidden)
    local sp = ns.DB.SpecSpells(true)
    if not sp or id == nil then return end
    sp.hidden[id] = hidden and true or nil
    Changed("membership", key)
end

-- 移除：從這條拿掉、不再顯示。對使用者只有這一個動作（設定面板上有什麼，畫面上就有什麼）：
--   * 暴雪清單上的法術 → 記進 spells[spec].hidden（暴雪那邊的清單我們不動；逐法術設定留著，加回來照舊）
--   * 自己用「＋」加的項目 → 整筆刪掉
-- 加回來一律走「＋」。
function Preview.Remove(key, id)
    if id == nil then return false end
    if ns.Catalog.IsCustom(id) then return Preview.RemoveCustom(key, id) end
    if ns.SpellPopover and ns.SpellPopover.Close then ns.SpellPopover.Close() end
    Preview.SetHidden(key, id, true)
    return true
end

-- 確認彈窗（共用一顆；文字與確定後要做的事每次換）
local confirmPopup, confirmAction
function Preview.Confirm(text, onAccept)
    if not confirmPopup then
        confirmPopup = W.CreateConfirmPopup(ns.Options.panel, 340, "", function()
            local fn = confirmAction
            confirmAction = nil
            if fn then fn() end
        end)
        ns.RegisterCallback("OptionsHidden", "preview_confirm", function() confirmPopup:Hide() end)
    end
    confirmAction = onAccept
    confirmPopup.text:SetText(text)
    confirmPopup:Show()
end

-- 戰隊層的移除確認：三顆鈕＝移除（整筆刪掉）／只排除這個角色／取消（共用一顆；動作每次換）。
-- 移除是破壞性的、不當 primary；只排除這個角色是比較輕的那一個 ⇒ primary（同 Picker 的多選項彈窗配色）
local sharedPopup, sharedRemove, sharedExclude
function Preview.ConfirmShared(text, onRemove, onExclude)
    if not sharedPopup then
        sharedPopup = W.CreateChoicePopup(ns.Options.panel, 380, "", {
            { text = L["Remove"], color = "normal", onClick = function()
                local fn = sharedRemove
                sharedRemove, sharedExclude = nil, nil
                if fn then fn() end
            end },
            { text = L["Exclude this character only"], color = "primary", onClick = function()
                local fn = sharedExclude
                sharedRemove, sharedExclude = nil, nil
                if fn then fn() end
            end },
            { text = L["Cancel"], color = "normal" },
        })
        ns.RegisterCallback("OptionsHidden", "preview_confirm_shared", function() sharedPopup:Hide() end)
    end
    sharedRemove, sharedExclude = onRemove, onExclude
    sharedPopup.text:SetText(text)
    sharedPopup:Hide()          -- 重開才會跑 OnShow 依字數重算高度
    sharedPopup:Show()
end

-- 排除／取消排除之後的收尾（跟 SpellPopover 的 Pop.SetScope 同一套：目錄重算、預覽全部重畫、引擎重排）
function Preview.AfterExclude(key)
    ns.Catalog.MarkDirty()
    Preview.RefreshAll()
    Changed("membership", key)
end

-- 移除自訂項目（玩家自己用「＋」加的）：整筆刪掉，它的逐法術設定一起走。
-- 寬層（戰隊／職業／角色）的一筆：刪掉＝看得到它的每個專精（戰隊層：每個角色）都沒了 ⇒ 先問（專精層照舊不問）
function Preview.RemoveCustom(key, id)
    if not ns.Catalog.IsCustom(id) then return false end
    if ns.SpellPopover and ns.SpellPopover.Close then ns.SpellPopover.Close() end
    local function Do()
        if not ns.DB.RemoveCustom(id) then return false end
        Preview.Refresh(key)
        if ns.TabBar and ns.TabBar.RefreshForm then ns.TabBar.RefreshForm(key) end
        ns.Options.ApplyEngine("membership")
        if ns.Sidebar and ns.Sidebar.RefreshEmpty then ns.Sidebar.RefreshEmpty() end
        return true
    end
    local scope = ns.DB.ParseCustomID(id)
    -- 戰隊層：多一顆「只排除這個角色」（這個角色已經是角色除外、或讀不到角色 key ⇒ 退回兩顆鈕的確認窗）
    if scope == "shared" and ns.DB.CustomExcludedKind(id) ~= "char" and ns.DB.ExcludeKeys().char ~= nil then
        Preview.ConfirmShared(L["Remove it for every character and specialization using this profile?"], Do, function()
            if ns.DB.SetCustomExclude(id, "char") then Preview.AfterExclude(key) end
        end)
        return true
    end
    if ns.DB.IsWideScope(scope) then
        Preview.Confirm(scope == "shared"
            and L["Remove it for every character and specialization using this profile?"]
            or scope == "char"
            and L["Remove it from every specialization of this character?"]
            or L["Remove it from every specialization of this class?"], Do)
        return true
    end
    return Do()
end

-- 把 id 拉進 target（nil 或它原本的檢視器 ＝ 清掉 groupOf）
-- 自訂項目沒有「原本的檢視器」：直接改它的 bar
function Preview.MoveTo(id, target, fromKey)
    if ns.Catalog.IsCustom(id) then
        if not target or not ns.DB.SetCustomBar(id, target) then return end
        Changed("membership", fromKey, target)
        return
    end
    local sp = ns.DB.SpecSpells(true)
    if not sp or id == nil then return end
    local origin = ns.Catalog.SourceOf(id)
    if target == origin then target = nil end
    sp.groupOf[id] = target
    Changed("membership", fromKey, target or origin)
end

-- 拖到哪幾條上是合法的：同類型（長條只收長條）的自訂群組，以及它原本的檢視器
function Preview.DropCandidates(key, id)
    local out = {}
    if ns.Catalog.IsCustom(id) then
        -- 自訂項目：任何一條（圖示類、長條類都收；放在長條上時畫成長條，見 Modules/Custom.lua）
        local p = ns.profile
        local ringOK = ns.Catalog.RingAccepts(id)
        for k, bar in pairs(p and p.bars or {}) do
            -- 圓環條只收增益（Core/Bars.lua 的 RingRefuses）：自訂法術／物品不收（DropRefusal 說原因），光環格收
            if k ~= key and type(bar) == "table" and (ringOK or not ns.DB.BarIsRings(k)) then out[k] = true end
        end
        return out
    end
    local origin = ns.Catalog.SourceOf(id)
    local originBar = origin and BarCfg(origin)
    local wantBars = originBar and originBar.kind == "bars"
    local ringOK = ns.Catalog.RingAccepts(id)
    local p = ns.profile
    for k, bar in pairs(p and p.bars or {}) do
        if k ~= key and type(bar) == "table" and not ns.DB.IsBuiltinBar(k)
            and (bar.kind == "bars") == (wantBars and true or false)
            and (ringOK or not ns.DB.BarIsRings(k)) then
            out[k] = true
        end
    end
    if origin and origin ~= key then out[origin] = true end
    return out
end

-- 拖到左欄某一條上卻放不進去的原因（給使用者看；nil ＝ 不用說，例如拖回自己這條、不是條的頁面）
--   * 內建條之間：清單是暴雪冷卻管理器分的。同一家族（核心↔輔助、增益圖示↔增益長條）暴雪面板裡拖得過去，
--     指過去；不同家族暴雪也不收
--   * 自訂群組：圖示類的法術只進圖示群組、長條類只進長條群組（DropCandidates 同一條規則）
local FAMILY = { essential = "cd", utility = "cd", buffs = "aura", buffbars = "aura" }
function Preview.DropRefusal(key, id, target)
    if not target or target == key or id == nil then return nil end
    -- 圓環條只收增益：技能冷卻、自訂法術／物品不收
    if ns.DB.BarIsRings(target) and not ns.Catalog.RingAccepts(id) then
        return L["Ring bars only take buffs: skill cooldowns, custom spells and items can't go here."]
    end
    if ns.Catalog.IsCustom(id) then return nil end
    local bar = BarCfg(target)
    if type(bar) ~= "table" then return nil end
    local name = ns.Options.BarTitle(target) or target
    local origin = ns.Catalog.SourceOf(id)
    if ns.DB.IsBuiltinBar(target) then
        if origin and FAMILY[origin] and FAMILY[origin] == FAMILY[target] then
            return L["To move it to %s, drag it there in Blizzard's Cooldown Manager."]:format(name)
        end
        return L["%s only shows what Blizzard's Cooldown Manager puts on it."]:format(name)
    end
    local originBar = origin and BarCfg(origin)
    if originBar and originBar.kind == "bars" then
        return L["Spells from a bar list can only go into bar groups."]
    end
    return L["Spells from an icon list can only go into icon groups."]
end

------------------------------------------------------------
-- 右鍵選單「這一格」那一段：預覽格（設定頁與畫面編輯的假格，Proto:Wire）與設定視窗的點擊層
-- （Options/ClickLayer.lua 的 CL.ShowMenu）共用這一支產生器，規則見 miliui-menu-design：
--   標題（格名，灰）→「設定」→「移到 ›」（右側灰字是現在所在的條；子選單照左欄順序列出放得進去的條，
--   現在這條打勾、點了不動）→ 分隔線 →「從這條移除」（破壞性：有分隔線、不放第一個）
--   * 「移到」的候選與動作跟拖曳放手同一條路：Preview.DropCandidates／Preview.MoveTo；一個候選都沒有就不列
--   * 溢來的格（順序與歸屬屬於來源條，拖了會跳說明）不列「移到」；移除照舊對來源條生效（同中鍵）
--   * hiddenItem（已移除、只列著的格；Wire 對它不接拖曳）不列「移到」與「移除」
--
--   Preview.CellMenuItems(key, id, opts) → items（W.Menu.Show 的形狀）
--     opts.settings    「設定」要做的事；nil ＝ 不列（預覽格開小窗貼格子、點擊層要先切頁再貼畫面上的格，由呼叫端給）
--     opts.incoming    溢來的格（給 false／來源條 key 就照給的；nil ＝ 自己查溢出表）
--     opts.hiddenItem
--     opts.candidates  蓋掉 DropCandidates（離線測試用）
------------------------------------------------------------
function Preview.CellName(id)
    local info = id ~= nil and ns.Catalog.Info(id)
    return (info and info.name) or ("#" .. tostring(id))
end

local function BarName(k)
    return ns.Options.PageTitle(k) or ns.Options.BarTitle(k) or tostring(k)
end

-- 這一格是不是從別條溢過來的（回來源條 key）：畫面上的格看實際的溢出、預覽看設定算出來的
function Preview.IncomingFrom(key, id)
    local C = ns.Catalog
    for _, fn in ipairs({ C.Overflow, C.OverflowStatic }) do
        local res = fn and fn()
        local from = res and res.from and res.from[key]
        if from and from[id] then return from[id] end
    end
    return nil
end

-- 一組條 key 照左欄順序排（barOrder；沒列到的照字母接在後面）
function Preview.OrderedBars(set)
    local p = ns.profile
    local out, seen = {}, {}
    for _, k in ipairs(p and type(p.barOrder) == "table" and p.barOrder or {}) do
        if set[k] and not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
    local extra = {}
    for k in pairs(set) do
        if not seen[k] then extra[#extra + 1] = k end
    end
    table.sort(extra, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(extra) do out[#out + 1] = k end
    return out
end

function Preview.CellMenuItems(key, id, opts)
    opts = opts or {}
    local items = { { text = Preview.CellName(id), isTitle = true } }
    if opts.settings then
        items[#items + 1] = { text = L["Settings"], onClick = opts.settings }
    end
    local incoming = opts.incoming
    if incoming == nil then incoming = Preview.IncomingFrom(key, id) or false end
    if not incoming and not opts.hiddenItem then
        local cands = opts.candidates or Preview.DropCandidates(key, id)
        if next(cands) then
            local set = { [key] = true }
            for k in pairs(cands) do set[k] = true end
            local sub = {}
            for _, k in ipairs(Preview.OrderedBars(set)) do
                if k == key then
                    sub[#sub + 1] = { text = BarName(k), isActive = true }
                else
                    sub[#sub + 1] = { text = BarName(k), onClick = function() Preview.MoveTo(id, k, key) end }
                end
            end
            items[#items + 1] = { text = L["Move to"], value = BarName(key), submenu = sub }
        end
    end
    if not opts.hiddenItem then
        items[#items + 1] = { isSeparator = true }
        items[#items + 1] = { text = L["Remove from this bar"], onClick = function() Preview.Remove(key, id) end }
    end
    return items
end

------------------------------------------------------------
-- 預覽物件
------------------------------------------------------------
local Proto = {}
Proto.__index = Proto

-- 長條的十五秒循環、效果預覽的倒數（只在顯示中跑）。拖曳中換成 DragTick，放手由 RestoreTicker 換回這支
local function StartTicker(pv)
    local acc = 0
    pv.frame:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < 0.05 then return end
        acc = 0
        pv:Tick()
        pv:FxTick()
    end)
end

-- 畫面編輯的實例（opts.bare）：沒有底框、不捲動、沒有效果預覽列、沒有內距；框＝格子那一塊（不含「＋」），
-- 格子座標就是 Layout.Compute 的 rect 原值 ⇒ 錨在真實容器的同一個錨點上，每格都疊在真實那格的位置。
-- 沒有「＋」格（進 Compute 會讓置中成長的條整排偏半格、掛在框外又每條位置不一樣）：加入法術那顆由 LiveEdit 併在條名籤旁。
-- opts.drop：拖曳的放置目標（BeginDrop／DropTargetAtCursor／ButtonAtCursor／EndDrop 四支），預設左欄 ns.Sidebar
local function CreateBare(parent, key, opts)
    local pv = setmetatable({ key = key, cells = { icons = {}, bars = {}, rings = {} }, used = {},
        bare = true, drop = opts.drop or ns.Sidebar }, Proto)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(1, 1)
    pv.frame, pv.canvas = f, f
    local line = f:CreateTexture(nil, "OVERLAY", nil, 7)
    line:SetTexture(WHITE)
    line:Hide()
    pv.line = line
    StartTicker(pv)
    live[key] = pv
    return pv
end

function Preview.Create(parent, key, width, opts)
    if opts and opts.bare then return CreateBare(parent, key, opts) end
    local pv = setmetatable({ key = key, width = width, cells = { icons = {}, bars = {}, rings = {} }, used = {},
        drop = opts and opts.drop or ns.Sidebar }, Proto)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Stylize(f, { 0.06, 0.06, 0.06, 1 }, { 0, 0, 0, 1 })
    P.Size(f, width, MIN_H)
    pv.frame = f

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", 1, -1)
    scroll:SetPoint("BOTTOMRIGHT", -1, 1)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetSize(width, MIN_H)
    scroll:SetScrollChild(canvas)
    pv.scroll, pv.canvas = scroll, canvas

    -- 橫向捲軸（溢出才出現）：細條＋職業色拇指
    local hbar = CreateFrame("Slider", nil, f, "BackdropTemplate")
    hbar:SetOrientation("HORIZONTAL")
    hbar:SetPoint("BOTTOMLEFT", 2, 2)
    hbar:SetPoint("BOTTOMRIGHT", -2, 2)
    hbar:SetHeight(6)
    W.Stylize(hbar, { 0.115, 0.115, 0.115, 1 }, { 0, 0, 0, 1 })
    local thumb = hbar:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(W.Accent(0.8))
    thumb:SetSize(40, 6)
    hbar:SetThumbTexture(thumb)
    hbar:SetMinMaxValues(0, 0)
    hbar:SetValueStep(1)
    hbar:SetScript("OnValueChanged", function(_, v) scroll:SetHorizontalScroll(v) end)
    hbar:Hide()
    pv.hbar = hbar

    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        local maxX = pv.maxX or 0
        local maxY = pv.maxY or 0
        if maxX > 0 and (maxY <= 0 or IsShiftKeyDown()) then
            local v = math.min(maxX, math.max(0, (scroll:GetHorizontalScroll() or 0) - delta * 40))
            hbar:SetValue(v)
        elseif maxY > 0 then
            scroll:SetVerticalScroll(math.min(maxY, math.max(0, (scroll:GetVerticalScroll() or 0) - delta * 30)))
        end
    end)

    -- 插入位置的職業色線、拖曳中的鬼影
    local line = canvas:CreateTexture(nil, "OVERLAY", nil, 7)
    line:SetTexture(WHITE)
    line:Hide()
    pv.line = line

    StartTicker(pv)

    -- 效果預覽列：預覽框底下那一條（捲動區與橫向捲軸往上讓出 pv.fxH）。
    -- 按鈕照自然寬一顆接一顆排，放不下就換到下一列（各語系長短不同、視窗寬也不同），列高跟著長
    local barCfg = BarCfg(key)
    local rowDefs = NoFakeCD(key) and FX_BUTTONS
        or (type(barCfg) == "table" and barCfg.kind == "bars" and STACK_BUTTONS) or nil
    if rowDefs then
        f:HookScript("OnHide", function() pv.showStacks = false end)
        local row = CreateFrame("Frame", nil, f)
        row:SetPoint("BOTTOMLEFT", 1, 1)
        row:SetPoint("BOTTOMRIGHT", -1, 1)
        local label = row:CreateFontString(nil, "OVERLAY")
        label:SetFontObject(W.fontNormal)
        label:SetText(L["Preview:"])
        local x0 = PAD + math.ceil(label:GetStringWidth() or 0) + 6
        local btns = {}
        for _, def in ipairs(rowDefs) do
            local b = W.CreateButton(row, def.label, "normal", 70, FX_BTN_H)
            b.natW = W.FitButton(b, 70, FX_BTN_H)
            b:SetScript("OnClick", function()
                if def.click then def.click(pv) else pv:StartFx(def.kind) end
            end)
            b.fxDef = def
            btns[#btns + 1] = b
        end
        local function SetFxHeight(h)
            row:SetHeight(h)
            scroll:SetPoint("BOTTOMRIGHT", -1, 1 + h)
            hbar:ClearAllPoints()
            hbar:SetPoint("BOTTOMLEFT", 2, 2 + h)
            hbar:SetPoint("BOTTOMRIGHT", -2, 2 + h)
        end
        local function LayoutFx()
            local right = (row:GetWidth() or 0) - PAD
            if right <= x0 then return end
            local x, line = x0, 0
            for _, b in ipairs(btns) do
                local w = math.min(b.natW, right - x0)
                if x > x0 and x + w > right then
                    x, line = x0, line + 1
                end
                b:SetWidth(w)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", row, "TOPLEFT", x, -(FX_PAD_Y + line * (FX_BTN_H + FX_GAP_Y)))
                x = x + w + FX_GAP_X
            end
            label:ClearAllPoints()
            label:SetPoint("LEFT", row, "TOPLEFT", PAD, -(FX_PAD_Y + FX_BTN_H / 2))
            local h = FX_PAD_Y * 2 + (line + 1) * FX_BTN_H + line * FX_GAP_Y
            if pv.fxH ~= h then
                pv.fxH = h
                SetFxHeight(h)
                ns.Defer(function() pv:Refresh() end)        -- 整個預覽框的高度要跟著變（Refresh 裡 P.Size）
            end
        end
        pv.fxH = FX_H
        SetFxHeight(FX_H)
        row:SetScript("OnSizeChanged", LayoutFx)
        LayoutFx()
        pv.fxRow = row
        pv.fxBtns = btns
    end

    instances[key] = pv
    return pv
end

-- 設定頁的預覽與畫面編輯的假格兩張表都掃（看得到的才重畫）
local TABLES = { instances, live }
function Preview.Refresh(key)
    -- 溢出的兩端互相牽動（來源條改順序／移除，接收條尾端跟著變；反之亦然）
    local pairsList = ns.Catalog.OverflowPairs and ns.Catalog.OverflowPairs()
    for _, t in ipairs(TABLES) do
        local pv = t[key]
        if pv and pv.frame:IsVisible() then pv:Refresh() end
        for _, pr in ipairs(pairsList or {}) do
            local other = (pr.src == key and pr.dst) or (pr.dst == key and pr.src) or nil
            local opv = other and t[other]
            if opv and opv.frame:IsVisible() then opv:Refresh() end
        end
    end
end

-- 引擎那邊「畫不出來的格子」變了：預覽跟著重畫
ns.RegisterCallback("MissingChanged", "preview", function(key) Preview.Refresh(key) end)

function Preview.RefreshAll()
    for _, t in ipairs(TABLES) do
        for _, pv in pairs(t) do
            if pv.frame:IsVisible() then pv:Refresh() end
        end
    end
end

function Proto:Height()
    return self.frame:GetHeight() or MIN_H
end

function Proto:Acquire(kind)
    local pool = self.cells[kind]
    local n = (self.used[kind] or 0) + 1
    self.used[kind] = n
    local c = pool[n]
    if not c then
        if kind == "bars" then c = NewBarCell(self.canvas)
        elseif kind == "rings" then c = NewRingCell(self.canvas)
        else c = NewIconCell(self.canvas) end
        pool[n] = c
        self:Wire(c)
    end
    return c
end

-- 效果列的按鈕配色跟著設定（Refresh 每次叫：設定一改預覽就重畫，這裡順手對一次）
function Proto:PaintFxButtons()
    for _, b in ipairs(self.fxBtns or {}) do
        local on = b.fxDef.on
        W.SetButtonVariant(b, (on and on(self.key, self)) and "primary" or "normal")
    end
end

function Proto:Refresh()
    local key = self.key
    local bar = BarCfg(key)
    self:PaintFxButtons()
    for _, pool in pairs(self.cells) do for _, c in ipairs(pool) do c:Hide() end end
    self.used = {}
    self.fxTaken = false
    if not bar then return end
    local kind = bar.kind == "bars" and "bars" or "icons"
    self.kind = kind

    -- 移除的不畫在預覽上（要加回來按「＋」）：預覽上有什麼，畫面上就有什麼
    local visible, hidden = ns.Catalog.Bar(key, true)
    hidden = hidden or {}
    local entries = {}
    -- 溢出（圖示類才有）：來源條要畫暗的那幾顆、接收條尾端要補畫的那幾顆
    local ov = kind == "icons" and ns.Catalog.OverflowStatic and ns.Catalog.OverflowStatic() or nil
    local goneSet = ov and ov.toSet[key]
    local goneTo = ov and ov.target[key]
    for _, id in ipairs(visible) do
        entries[#entries + 1] = { id = id, overflowTo = goneSet and goneSet[id] and goneTo or nil }
    end
    local from = ov and ov.from[key]
    if from then
        for _, id in ipairs(ov.out[key]) do
            if from[id] then entries[#entries + 1] = { id = id, incoming = from[id] } end
        end
    end
    -- 畫面編輯沒有「＋」格：加入法術那顆跟條名籤併成一組（Options/LiveEdit.lua），不散在每條的右邊／下面
    if not self.bare then entries[#entries + 1] = { plus = true } end
    self.count, self.hiddenCount = #visible, #hidden

    local sizing = Sizing(key, bar)
    local rings = ns.Layout.IsRings(sizing, kind)
    self.ring = rings
    local rects, totalW, totalH
    local bare = self.bare
    if bare then
        -- 畫面編輯：框＝格子那一塊（錨在真實容器同一個錨點上）。空條給一格大的框當拖曳的放置區
        rects, totalW, totalH = ns.Layout.Compute(entries, sizing, kind)
        if #entries == 0 then
            local w, h = 24, 24
            if ns.EditMode and ns.EditMode.MinSize then w, h = ns.EditMode.MinSize(key, bar) end
            totalW, totalH = w or 24, h or 24
        end
        if rings then
            local thick, _, dir = ns.Layout.RingParams(bar.ring)
            self.ringThick, self.ringDir = thick, dir
        end
    elseif rings then
        -- 圓環：只排真的格子，「＋」放在整組右邊、垂直置中
        local n = #entries - 1
        local list = {}
        for k = 1, n do list[k] = entries[k] end
        rects, totalW, totalH = ns.Layout.Compute(list, sizing, kind)
        local ps, gap = 24, 8
        local x = totalW > 0 and (totalW + gap) or 0
        totalW = x + ps
        if totalH < ps then
            for k = 1, n do rects[k].y = rects[k].y + math.floor((ps - totalH) / 2) end
            totalH = ps
        end
        rects[#entries] = { x = x, y = math.floor((totalH - ps) / 2), w = ps, h = ps }
        do
            local thick, _, dir = ns.Layout.RingParams(bar.ring)
            self.ringThick, self.ringDir = thick, dir
        end
    else
        rects, totalW, totalH = ns.Layout.Compute(entries, sizing, kind)
    end

    local ox, oy
    if bare then
        -- 框跟真實容器同尺寸（容器也是 Compute 的 totalW × totalH，直接 SetSize、不另外對齊）
        self.frame:SetSize(math.max(1, totalW), math.max(1, totalH))
        ox, oy = 0, 0
    else
        -- 視窗：寬固定（頁面寬），高跟著內容、上限 MAX_H；內容比較窄時置中
        local viewW = self.width
        local contentW, contentH = totalW + PAD * 2, totalH + PAD * 2
        local viewH = math.max(MIN_H, math.min(MAX_H, contentH + 2))
        ox, oy = contentW < viewW and math.floor((viewW - totalW) / 2) or PAD, PAD
        self.maxX = math.max(0, contentW - viewW + 2)
        self.maxY = math.max(0, contentH - viewH + 2)
        if self.maxX > 0 then viewH = math.min(MAX_H + 8, viewH + 8) end   -- 讓出捲軸那一條
        P.Size(self.frame, viewW, viewH + (self.fxRow and (self.fxH or FX_H) or 0))
        self.canvas:SetSize(math.max(viewW, contentW), math.max(viewH, contentH))
        self.hbar:SetShown(self.maxX > 0)
        self.hbar:SetMinMaxValues(0, self.maxX)
        if self.maxX <= 0 then self.scroll:SetHorizontalScroll(0) end
        if self.maxY <= 0 then self.scroll:SetVerticalScroll(0) end
    end

    local now = GetTime()
    self.slots = {}
    for i, e in ipairs(entries) do
        local r = rects[i]
        local c
        if e.plus then
            c = self.plus
            if not c then
                c = NewPlusCell(self.canvas)
                self.plus = c
                self:Wire(c)
            end
        else
            c = self:Acquire(rings and "rings" or kind)
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", ox + r.x, -(oy + r.y))
        c:SetSize(r.w, r.h)
        if rings and not e.plus then
            c.ringRank, c.ringTex = r.ring, r.tex
            c.ringR = (r.w - (self.ringThick or 0)) / 2           -- 環帶中線的半徑（拖曳的插入位置用）
            SetRingLevel(c, self.canvas:GetFrameLevel() + 1 + math.max(0, RING_LIFT - (r.ring or 0)))
        end
        c.id, c.hiddenItem, c.index = e.id, e.hidden and true or false, i
        c.overflowTo, c.incoming = e.overflowTo or false, e.incoming or false
        if not e.plus then
            self:Fill(c, e, i, r, now)
            -- 溢來的格不進 slots：拖曳排序寫的是這條自己的 order，它的順序屬於來源條
            if not e.hidden and not e.incoming then self.slots[#self.slots + 1] = c end
        end
        -- 清單上有、暴雪卻沒給框的：畫面上不會有，這裡標暗（提示有說明），不要假裝它在
        c.missing = (not e.plus and ns.Bars and ns.Bars.IsMissing and ns.Bars.IsMissing(key, e.id)) and true or false
        -- 暴雪沒給框、由我們代畫的裝備欄冷卻格（Core/Bars.lua）：畫面上有，不標暗，提示換成代畫說明
        c.proxied = (not e.plus and ns.Bars and ns.Bars.IsProxied and ns.Bars.IsProxied(key, e.id)) and true or false
        -- 天賦條件不成立（Core/Catalog.lua）：畫面上不顯示，預覽照樣列出來（點得到才改得回來），一樣標暗
        c.talentBlocked = (not e.plus and ns.Catalog.TalentBlocked(e.id)) and true or false
        -- 沒有物品時隱藏／被動飾品不顯示（Core/Catalog.lua 的 HideReason）：畫面上收掉了，預覽照樣列、標暗、提示寫原因。
        -- 暴雪的數字 id 只在這一輪真的是代畫格時才算（暴雪自己給框的那格不歸這兩個開關管）
        local hideWhy = nil
        if not e.plus and (type(e.id) ~= "number" or c.proxied) then
            hideWhy = ns.Catalog.HideReason(key, e.id)
        elseif not e.plus and ns.Catalog.EquipCellListed(e.id) then
            hideWhy = "listed"                  -- 暴雪給框的裝備欄冷卻格裝著「不顯示的飾品」名單上的東西
        end
        c.itemHidden = hideWhy or false
        -- 圓環條只收增益（Core/Bars.lua 的 RingRefuses）：技能冷卻、自訂法術／物品畫面上不會有，預覽照樣列
        -- （點得到才移得走）、標暗、提示寫原因。光環格照畫成一圈
        c.ringSkip = (rings and not e.plus and not ns.Catalog.RingAccepts(e.id)) and true or false
        -- 不顯示（只給其他插件讀取）：畫面上停放著，預覽照樣列、標暗、左上角記號（格子是池化的，一定要明確收）
        c.hideOnly = (not e.plus and not e.hidden and ns.Catalog.HiddenOnly(key, e.id)) and true or false
        -- 戰隊層項目對這隻角色被排除（這個角色／職業／專精除外）：畫面上沒有，預覽照樣列、標暗、同一顆眼睛記號
        c.excluded = (not e.plus and ns.Catalog.ExcludedKind(e.id)) or false
        if c.hiddenMark then c.hiddenMark:SetShown(c.hideOnly or c.excluded ~= false) end
        -- 冷卻狀態效果：Decorate.ApplyPreview 照設定算好的 alpha（變暗＝設定值、兩種隱藏＝0.25）
        c:SetAlpha((e.hidden or c.missing or c.talentBlocked or c.itemHidden or e.overflowTo or c.ringSkip or c.hideOnly
            or c.excluded) and 0.35
            or (not e.plus and c.stateAlpha) or 1)
        c:Show()
    end
    if self.onRefresh then self.onRefresh(self) end
end

-- 預覽格右下的充能數：真的有充能（GetSpellCharges 明文 maxCharges > 1）才印它的上限，
-- 問不到／秘密值／沒充能一律不印——整排假「2」會誤導（使用者 2026-10-03）
local function PreviewCharges(info)
    if not info or info.kind == "aura" or info.kind == "item" or info.kind == "slot" then return nil end
    local spellID = info.overrideSpellID or info.spellID
    local fn = C_Spell and C_Spell.GetSpellCharges
    if type(spellID) ~= "number" or not fn then return nil end
    local ok, ci = pcall(fn, spellID)
    if not ok or type(ci) ~= "table" then return nil end
    local ok2, m = pcall(function() return ci.maxCharges end)
    m = ok2 and ns.Catalog.Plain(m) or nil
    if type(m) == "number" and m > 1 then return m end
    return nil
end

function Proto:Fill(c, e, i, r, now)
    local key, id = self.key, e.id
    local info = ns.Catalog.Info(id)
    c.charges = PreviewCharges(info)
    -- 自訂圖示（逐法術覆寫）也照畫；光環格不支援（ns.IconFor 自己會略過）
    local tex = ns.IconFor(key, id, info) or QUESTION
    if info and info.custom then
        c.aura = info.kind == "aura"
        c.custom, c.known = info.kind, info.isKnown ~= false
        c.scope = info.scope or "spec"
    else
        local src = ns.Catalog.SourceOf(id)
        c.aura = AURA_SRC[src] and true or false
        c.custom, c.known = false, true    -- false 不是 nil：格子是池化的框，欄位要明確蓋掉
        c.scope = false
    end
    PaintScopeMark(c.scopeMark, c.scope)
    PaintTag(c, key, info)
    -- 天賦沒點的暴雪法術：畫灰（下面跟沒學會的自訂法術同一處），不拿來演示效果
    c.unlearned = ns.Catalog.Unlearned(id)
    -- 核心／輔助技能（暴雪那兩條）不畫假冷卻：轉圈、倒數、去飽和一律不上，看起來就是就緒的樣子（使用者 2026-10-03）
    c.onCD = (not c.aura) and (i % 2 == 1) and not e.hidden and not NoFakeCD(key)
    -- 圓環：每一圈都跑假循環（圓環條的長相就是那一圈在走），效果預覽不演示
    local ringCell = c.kind == "rings"
    if ringCell then c.onCD = not e.hidden end
    -- 效果預覽：只有第一個技能格演示（Refresh 開頭把 fxTaken 歸零）
    local fx = self:ActiveFx()
    if fx and (c.aura or e.hidden or self.fxTaken or ringCell or c.unlearned) then fx = nil end
    if fx then self.fxTaken = true end
    -- 按鍵演示的那一格（FxTick 照時間開關閃光）；其餘格的閃光一律收掉（格子是池化的）
    c.fxPress = (fx and fx.kind == "press" and c.kind ~= "bars") and true or false
    if c.pressTex and not c.fxPress then c.pressTex:Hide() end
    local fxTimer = fx and (fx.kind == "cooldown" or fx.kind == "aura")
    if fxTimer then c.onCD = (not c.aura) and not e.hidden end
    -- 假冷卻的格每隔一格當成「還在倒增益的持續時間」（倒數換 durationColor）；自訂項目沒有那一段
    c.auraPhase = (c.onCD and not c.custom and (i % 4 == 1)) and true or false
    if fxTimer then c.auraPhase = (c.onCD and fx.kind == "aura") and true or false end
    if ringCell then c.auraPhase = false end
    c.name = (info and info.name) or ("#" .. tostring(id))
    c.decorated = nil
    if c.kind == "bars" then
        c.Icon.Icon:SetTexture(tex)
        -- 沒學會的自訂法術：問號＋灰（圖示格那邊由轉圈的假冷卻表達，長條沒有）；天賦沒點的暴雪法術同樣灰
        c.Icon.Icon:SetDesaturated(((c.custom and not c.known) or c.unlearned) and true or false)
        c.cycleOffset = (i * 3) % CYCLE
    else
        c.Icon:SetTexture(tex)
        if c.Cooldown then
            if c.onCD and fxTimer then
                c.Cooldown:SetCooldown(fx.start, fx.secs)
            elseif c.onCD and ringCell then
                c.Cooldown:SetCooldown(now - ((i * 3) % CYCLE), CYCLE)      -- 每圈錯開，看得出是各走各的
            elseif c.onCD then
                c.Cooldown:SetCooldown(now - ((i * 2) % CYCLE), CYCLE)
            else
                c.Cooldown:Clear()
            end
        end
    end
    ns.Decorate.ApplyPreview(c, key, id, r.w, r.h)
    -- 層數當填充／層數刻度（增益長條）：假條上照真實條的算法畫（Core/StackGate.lua）
    if c.kind == "bars" and ns.StackGate and ns.StackGate.ApplyPreview then
        ns.StackGate.ApplyPreview(c, key, id, r.w, r.h)
    end
    -- 沒學會的自訂法術：圖示格以前靠假冷卻的去飽和表達，假冷卻拿掉之後自己灰（同長條）；天賦沒點的暴雪法術同樣灰
    if c.kind ~= "bars" and ((c.custom and not c.known) or c.unlearned) and c.Icon and c.Icon.SetDesaturated then
        c.Icon:SetDesaturated(true)
    end
    self:FxGlow(c, (fx and (fx.kind == "proc" or fx.kind == "ready" or fx.kind == "full" or fx.kind == "active")
            and not c.aura and not e.hidden)
        and fx.kind or nil)
    -- 生效發光：勾了的增益在預覽上常亮（樣式、顏色照單一法術小窗的設定）。長條亮在圖示那一格
    if ns.Glow and ns.Glow.PreviewActive then
        if not c.glowHost then
            c.glowHost = CreateFrame("Frame", nil, c)
            c.glowHost:SetAllPoints(c.kind == "bars" and c.Icon or c)
            c.glowHost:SetFrameLevel(c:GetFrameLevel() + 3)
        end
        ns.Glow.PreviewActive(c.glowHost, key, (c.aura and not e.hidden and not ringCell) and id or nil,
            c.kind ~= "bars" and ns.Glow.GlowShape and ns.Glow.GlowShape(c, key) or nil)
    end
    if c.kind == "bars" then
        c.Bar.Name:SetText(c.name)
        -- 假層數平常不印（礙眼；增益圖示的預覽同樣不印），按了預覽列的「顯示層數」才印在增益格上
        c.Icon.Applications:SetText((self.showStacks and c.aura and not e.hidden) and "2" or "")
    else
        c.cdText:SetText(fxTimer and self:FxText(c) or "15")
        c.chargeText:SetText(c.charges and tostring(c.charges) or "")
        c.stackText:SetText("2")
    end
    -- 以增益取代：成立的才畫記號（設了但增益現在不在 ⇒ 不畫，真實條上也是技能本身）
    if c.replaceMark then
        local b = (not e.hidden) and ns.Catalog.ReplaceTarget(id) or nil
        local binfo = b and ns.Catalog.Info(b)
        if b then
            c.replaceMark.icon:SetTexture((binfo and binfo.icon) or QUESTION)
            c.replaceMark:Show()
        else
            c.replaceMark:Hide()
        end
    end
    -- 溢出記號：溢出去的（來源條）與溢來的（接收條）都畫；有取代記號時排在它左邊
    if c.ovMark then
        local om = c.ovMark
        om:ClearAllPoints()
        if c.replaceMark and c.replaceMark:IsShown() then
            om:SetPoint("BOTTOMRIGHT", c.replaceMark, "BOTTOMLEFT", -1, 0)
        else
            om:SetPoint("BOTTOMRIGHT", c.overlay, "BOTTOMRIGHT", -1, 1)
        end
        om:SetShown((e.overflowTo or e.incoming) and true or false)
    end
end

-- 長條的時間跑 15→0（名字＝法術名）。**只印整數**：真的長條秒數是暴雪每幀用秘密的剩餘時間寫的
-- （RefreshCooldownInfo 的 COOLDOWN_DURATION_SEC），插件換不了格式，小數門檻對長條無效；
-- 預覽印小數會讓玩家以為設定沒生效（2026-10-03 使用者回報）
function Proto:Tick()
    if self.kind ~= "bars" then return end
    local pool = self.cells.bars
    local now = GetTime()
    for n = 1, self.used.bars or 0 do
        local c = pool[n]
        if c and c:IsShown() then
            local left = CYCLE - ((now + (c.cycleOffset or 0)) % CYCLE)
            -- 層數當填充：條畫成 2/N（不跑時間）；時間字照跑
            if c.stackPreviewMax then
                c.Bar:SetValue(ns.StackGate.PreviewFill(c.stackPreviewMax))
            else
                c.Bar:SetValue(left / CYCLE)
            end
            c.Bar.Duration:SetFormattedText("%d", math.ceil(left))
        end
    end
end

------------------------------------------------------------
-- 滑鼠：點、中鍵、拖曳
------------------------------------------------------------
local ghost
local function Ghost()
    if ghost then return ghost end
    ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetSize(32, 32)
    ghost.tex = ghost:CreateTexture(nil, "ARTWORK")
    ghost.tex:SetAllPoints()
    ghost:SetAlpha(0.8)
    ghost:Hide()
    return ghost
end

-- 被排除的戰隊層項目（Catalog.ExcludedKind）：提示寫是哪一種排除
local EXCLUDED_TIP = {
    char  = L["Excluded for this character"],
    class = L["Excluded for this class"],
    spec  = L["Excluded for this specialization"],
}

local function ShowTip(c)
    if c.isPlus or c.dragging then return end
    -- 畫面編輯的假格：提示放在整條的下方（Options/LiveEdit.lua 的 LE.PlaceTip），不蓋那一條與它左上角的條名籤
    if c.liveCell and ns.LiveEdit and ns.LiveEdit.PlaceTip then
        ns.LiveEdit.PlaceTip(c, c:GetParent())
    else
        GameTooltip:SetOwner(c, "ANCHOR_TOP")
    end
    -- 飾品欄增益：上半段跟挑選器的增益鈕同一支（飾品名、增益名、照裝備等級算過的效果說明；解不出來寫原因）
    local info = c.custom and ns.Catalog.Info(c.id)
    local sb = info and info.slotBuff
    if sb then
        ns.Catalog.SlotBuffTooltip(GameTooltip, sb.slot, sb.buff, function() ShowTip(c) end)
    else
        GameTooltip:SetText(c.name or "")
    end
    if c.custom and not c.known and not sb then
        GameTooltip:AddLine(L["Not learned"], 1, 0.3, 0.3)
    end
    if c.unlearned then
        GameTooltip:AddLine(L["Not learned with your current talents, so it isn't shown on screen. It keeps this spot and shows up here once you pick the talent."], 1, 0.3, 0.3, true)
    end
    if c.talentBlocked then
        GameTooltip:AddLine(L["Talent condition not met, so it isn't shown on screen."], 1, 0.3, 0.3, true)
    end
    if c.itemHidden == "noItem" then
        GameTooltip:AddLine(L["None left in your bags, so it isn't shown on screen."], 1, 0.3, 0.3, true)
    elseif c.itemHidden == "passive" then
        GameTooltip:AddLine(L["The equipped item has no use effect, so it isn't shown on screen."], 1, 0.3, 0.3, true)
    elseif c.itemHidden == "listed" then
        GameTooltip:AddLine(L["The equipped item is on your hidden trinkets list, so it isn't shown on screen."], 1, 0.3, 0.3, true)
    end
    if c.hideOnly then
        GameTooltip:AddLine(L["Not shown: kept in Blizzard's tracking list only for other addons to read."], 1, 0.82, 0, true)
    end
    if c.excluded then
        GameTooltip:AddLine(EXCLUDED_TIP[c.excluded] or EXCLUDED_TIP.char, 1, 0.82, 0, true)
    end
    if c.ringSkip then
        GameTooltip:AddLine(L["Ring bars only take buffs: skill cooldowns, custom spells and items can't go here."], 1, 0.3, 0.3, true)
    end
    if c.missing then
        GameTooltip:AddLine(L["Blizzard's Cooldown Manager isn't showing this one right now, so it can't appear on the bar."], 1, 0.3, 0.3, true)
        local info = ns.Catalog.Info(c.id)
        if info and info.equipSlot then
            GameTooltip:AddLine(L["Blizzard's trinket tracking is unreliable. Use the \"Equipment slot\" button instead: it follows whatever is equipped in that slot."], 1, 0.82, 0, true)
        end
    elseif c.proxied then
        -- 代畫中：已經是照裝備欄畫的，「改用裝備欄」那句不必再講
        GameTooltip:AddLine(L["Blizzard's Cooldown Manager isn't providing this one, so MiliUI draws it from the equipment slot instead."], 1, 0.82, 0, true)
    end
    if c.custom == "aura" then
        -- 光環格：只講它什麼時候出現；位置跟其他格一樣可以拖
        GameTooltip:AddLine(L["Aura slot: only appears while the aura is up."], 1, 0.82, 0, true)
    end
    -- 自訂項目的適用範圍（寬層：戰隊／職業／角色右上角有記號，這裡寫明）
    if c.custom and c.scope then
        GameTooltip:AddLine(L["Scope: %s"]:format(ns.Picker.ScopeText(c.scope)), 0.8, 0.8, 0.8)
    end
    -- 溢出：去向／來源（條名）
    if c.overflowTo then
        GameTooltip:AddLine(L["Overflows to: %s"]:format(ns.Options.BarTitle(c.overflowTo) or c.overflowTo), 1, 0.82, 0, true)
    end
    if c.incoming then
        GameTooltip:AddLine(L["From: %s"]:format(ns.Options.BarTitle(c.incoming) or c.incoming), 1, 0.82, 0, true)
    end
    GameTooltip:AddLine(L["Left-click: settings for this spell"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Middle-click: remove"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Right-click: more options"], 0.8, 0.8, 0.8)
    if not c.incoming then
        -- 畫面編輯的假格：放置目標是畫面上別條的假格，不是左欄
        GameTooltip:AddLine(c.liveCell and L["Drag: reorder, or drop on another bar"]
            or L["Drag: reorder, or drop on a group on the left"], 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function Proto:Wire(c)
    local pv = self
    c.liveCell = pv.bare and true or false
    if not c.isPlus then
        c:SetScript("OnEnter", ShowTip)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    c:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or self.isPlus or self.hiddenItem then return end
        local x, y = Cursor(pv.canvas)
        pv.press = { cell = self, x = x, y = y }
        pv.frame:SetScript("OnUpdate", function(_, elapsed) pv:DragTick(elapsed) end)
    end)
    c:SetScript("OnMouseUp", function(self, button)
        -- 右鍵不碰拖曳：按著左鍵拖的途中放開右鍵，什麼都不做（press 留給左鍵放手收尾）
        if button == "RightButton" and pv.press then return end
        local press = pv.press
        if press and press.dragging then pv:EndDrag(true) return end
        pv.press = nil
        pv:RestoreTicker()
        -- 溢來的格被拖、已經跳了彈窗：這次放手不算點擊（不管按了多久）
        if self.suppressClick then self.suppressClick = nil return end
        -- 拖曳剛在 OnUpdate 那邊收掉（放手的那一幀先跑到 DragTick）：這一下不算點擊
        if pv.dragEnded and GetTime() - pv.dragEnded < 0.2 then return end
        if not self:IsMouseOver() then return end
        if self.isPlus then
            if button == "LeftButton" and ns.Picker then ns.Picker.Open(pv.key, self) end
        elseif button == "MiddleButton" then
            -- 中鍵＝移除（不問）。要的話再按「＋」加回來
            GameTooltip:Hide()
            Preview.Remove(pv.key, self.id)
        elseif button == "LeftButton" then
            if ns.SpellPopover then ns.SpellPopover.Open(pv.key, self.id, self) end
        elseif button == "RightButton" then
            pv:CellMenu(self)
        end
    end)
end

-- 預覽格的右鍵選單（「＋」格沒有：Wire 的放手那段先接走了）
function Proto:CellMenu(c)
    if not (W.Menu and W.Menu.Show) or c.isPlus or c.id == nil then return end
    GameTooltip:Hide()
    local pv = self
    -- 畫面編輯：選單開著的期間這一條的條名籤與焦點留著（Options/LiveEdit.lua 的 Sticky）
    if pv.bare and ns.LiveEdit and ns.LiveEdit.NoteMenu then ns.LiveEdit.NoteMenu(pv.key) end
    W.Menu.Show(Preview.CellMenuItems(pv.key, c.id, {
        settings = function() if ns.SpellPopover then ns.SpellPopover.Open(pv.key, c.id, c) end end,
        incoming = c.incoming or false,
        hiddenItem = c.hiddenItem,
    }))
end

function Proto:RestoreTicker()
    StartTicker(self)
end

------------------------------------------------------------
-- 效果預覽（核心／輔助技能）
------------------------------------------------------------
-- 進行中的效果（過期的當沒有：計時器收尾前那幾幀也不會畫錯）
function Proto:ActiveFx()
    local fx = self.fx
    if fx and GetTime() < fx.start + fx.secs then return fx end
    return nil
end

function Proto:StartFx(kind)
    -- 倒數類（冷卻中／增益持續時間）要看得到「正常 → 低秒變色／小數」的轉換：從門檻（低秒、小數取大的）
    -- 再往上 3 秒開始倒，至少 FX_SECS；預設門檻 5 ⇒ 倒 8 秒。發光類固定 FX_SECS
    local secs = FX_SECS
    if kind == "press" then secs = FX_PRESS_SECS end
    if kind == "cooldown" or kind == "aura" then
        local ct = ns.Decorate.Resolve(self.key).cooldownText or {}
        -- 冷卻的變色秒數也是開關開著才算（Text.CdLowBelow：lowColorOn 關 ⇒ 0）
        local th = math.max(ns.Text.CdLowBelow(ct), tonumber(ct.decimalsBelow) or 0)
        -- 增益持續時間的演示：增益持續時間自己的小數門檻（I）與變色秒數（J，開關開著才算）
        if kind == "aura" then
            th = math.max(th, tonumber(ct.buffDecimalsBelow) or 0)
            if ct.buffLowColor == true then th = math.max(th, tonumber(ct.buffLowBelow) or 0) end
        end
        secs = math.max(FX_SECS, math.ceil(th) + 3)
    end
    local fx = { kind = kind, start = GetTime(), secs = secs }
    self.fx = fx
    self:Refresh()
    C_Timer.After(secs, function()
        if self.fx ~= fx then return end         -- 期間又按了別的：讓新的那個收尾
        self.fx = nil
        if self.frame:IsVisible() then self:Refresh() else self:ClearFxGlows() end
    end)
end

-- 一格的效果發光：which ＝ "proc"／"ready"／"full"／"active"／nil（收掉）。發光框是格子上自己的子框（池化的格子一起重用）。
-- 圖示交給 Masque 時照皮的形狀畫（沒裝 Masque／米利模式 ⇒ GlowShape 第一行就回 nil，照舊方形）
function Proto:FxGlow(c, which)
    local G = ns.Glow
    if not (G and G.PaintOn) then return end
    local shape = which and c.kind ~= "bars" and G.GlowShape and G.GlowShape(c, self.key) or nil
    local cur = c.fxGlow
    if cur and cur.which == which and cur.shape == shape then return end
    if cur then
        G.StopOn(c.fxHost, cur.t, "pvfx")
        c.fxGlow = nil
    end
    c.fxWant = which or nil
    if not which then return end
    if not c.fxHost then
        c.fxHost = CreateFrame("Frame", nil, c)
        c.fxHost:SetFrameLevel(c:GetFrameLevel() + 4)
    end
    c.fxHost:ClearAllPoints()
    c.fxHost:SetAllPoints(c.kind == "bars" and c.Icon or c)
    local cfg = ns.Setting(self.key, "glow." .. which)
    local t = G.PaintOn(c.fxHost, type(cfg) == "table" and cfg or {}, which, "pvfx", true, shape)
    if t then
        c.fxGlow = { which = which, t = t, shape = shape }
    elseif G.HostSized and not G.HostSized(c.fxHost) then
        -- 宿主剛建、尺寸還沒解析（Core/Glow.lua 的 HostSized）：解析出來再畫；那時效果已經結束就不畫了
        local pv = self
        c.fxWant = which
        G.WhenSized(c.fxHost, function() if c.fxWant == which then pv:FxGlow(c, which) end end)
    end
end

-- 頁面關著時效果到期：發光直接收掉（下次 Refresh 也會收，這裡只是不讓它在背景一直轉）
function Proto:ClearFxGlows()
    for _, pool in pairs(self.cells) do
        for _, c in ipairs(pool) do
            self:FxGlow(c, nil)
            c.fxPress = false
            if c.pressTex then c.pressTex:Hide() end
        end
    end
end

-- 這一格的倒數樣式：條層 ⊕ 這一招的文字覆寫（Text.SpellText；快取命中不配置，倒數每 0.05 秒重寫一次）
local function CellCountdown(key, c)
    local T = ns.Text
    if T and T.SpellText and c and c.id ~= nil then return (T.SpellText(key, c.id, "cooldownText")) end
    return ns.Decorate.Resolve(key).cooldownText or {}
end

-- 倒數字：照這一格「倒數文字」的小數門檻（逐法術可蓋；倒增益那一段的格照增益持續時間的小數門檻，I）；回傳字串
function Proto:FxText(c)
    local fx = self:ActiveFx()
    if not fx then return "" end
    local left = math.max(0, fx.start + fx.secs - GetTime())
    local ct = CellCountdown(self.key, c)
    local dec = tonumber(ct.decimalsBelow) or 0
    if c and c.buffTime then dec = (ns.Text.BuffTiming(ct)) end
    if left < dec then return ("%.1f"):format(left) end
    return tostring(math.ceil(left))
end

local function RGBA(t, r, g, b, a)
    if type(t) ~= "table" then return r, g, b, a end
    return t.r or r, t.g or g, t.b or b, t.a or a
end

-- 冷卻中／增益持續時間：倒數每 0.05 秒重寫一次，低秒變色照設定（增益那一段用它自己的低秒色）
function Proto:FxTick()
    local fx = self:ActiveFx()
    if fx and fx.kind == "press" and self.kind ~= "bars" then
        local on = ((GetTime() - fx.start) % FX_PRESS_EVERY) < FX_PRESS_ON
        local alpha = tonumber(ns.Setting(self.key, "icon.pressFlashAlpha")) or 0.35   -- 拖滑桿當下就看得到
        for _, c in ipairs(self.slots or {}) do
            if c.fxPress and c.overlay then
                local t = ns.Keybinds.PressTexture(c, c.overlay, alpha)
                if t:IsShown() ~= on then t:SetShown(on) end
            end
        end
        return
    end
    if not fx or (fx.kind ~= "cooldown" and fx.kind ~= "aura") or self.kind == "bars" then return end
    local left = fx.start + fx.secs - GetTime()
    for _, c in ipairs(self.slots or {}) do
        if c.onCD and c.cdText then
            -- 門檻與顏色逐格（逐法術的文字覆寫）；倒增益那一段的格照增益持續時間的低秒變色（I／J：開關預設關、門檻 buffLowBelow、
            -- 顏色＝增益持續時間低秒顏色，也逐法術）
            local ct = CellCountdown(self.key, c)
            c.cdText:SetText(self:FxText(c))
            local lowBelow, lc = ns.Text.CdLowBelow(ct), ct.lowColor
            if c.buffTime then
                local _
                _, lowBelow, lc = ns.Text.BuffTiming(ct, ns.SpellSetting(self.key, c.id, "durationLowColor"))
            end
            if left < lowBelow then
                c.cdText:SetTextColor(RGBA(lc, 1, 0.3, 0.3, 1))
            else
                c.cdText:SetTextColor(RGBA(c.durColor or ct.color, 1, 1, 1, 1))
            end
        end
    end
end

function Proto:BeginDrag()
    local press = self.press
    local c = press.cell
    press.dragging = true
    c.dragging = true
    GameTooltip:Hide()
    local g = Ghost()
    local info = ns.Catalog.Info(c.id)
    g.tex:SetTexture(ns.IconFor(self.key, c.id, info) or QUESTION)
    g:Show()
    for _, s in ipairs(self.slots) do
        if s ~= c then s:SetAlpha(0.5) end
    end
    c:SetAlpha(0.25)
    press.candidates = Preview.DropCandidates(self.key, c.id)
    -- 第二個參數：拖曳的來源條（畫面編輯的放置目標要排除自己；左欄不看）
    self.drop.BeginDrop(press.candidates, self.key)
end

-- 游標底下的插入位置：離游標最近的格，決定插在它前面或後面。
-- 「後面」是清單順序的方向，不一定是右邊／下面：條往上長（長條、直向圖示）時第 1 格在最下面、
-- 往左長時第 1 格在最右邊。方向照相鄰格的實際位置量（同一列的鄰格最近，換列那格比較遠），
-- 只有一格時才退回預設（長條往下、圖示往右）。
-- 回傳 pos, 格子, 插入線畫在格子的哪一邊（"TOP"／"BOTTOM"／"LEFT"／"RIGHT"）
function Proto:InsertionAt()
    -- 畫面編輯的框剛好包住格子：往外留一圈（拖到最後一格後面一點點也算插在尾端）
    if self.bare then
        local m = BARE_DROP_MARGIN
        if not self.frame:IsMouseOver(m, -m, -m, m) then return nil end
    elseif not self.frame:IsMouseOver() then
        return nil
    end
    local cx, cy = Cursor(self.canvas)
    -- 圓環：每一格同一個圓心，照「游標離圓心多遠」挑環帶中線最近的那一圈；比它遠＝外側。
    -- 清單往後在由內往外是往外、由外往內是往內。插入線畫在那一格的頂邊
    if self.ring then
        local best, bestD, bestR
        for i, s in ipairs(self.slots) do
            local x, y = s:GetCenter()
            if x then
                local r = math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2)
                local d = math.abs(r - (s.ringR or 0))
                if not bestD or d < bestD then best, bestD, bestR = i, d, r end
            end
        end
        if not best then return nil end
        local s = self.slots[best]
        local outside = bestR > (s.ringR or 0)
        local after = (self.ringDir == "inward") ~= outside
        return best + (after and 1 or 0), s, "TOP"
    end
    local best, bestD
    for i, s in ipairs(self.slots) do
        local x, y = s:GetCenter()
        if x then
            local d = (x - cx) ^ 2 + (y - cy) ^ 2
            if not bestD or d < bestD then best, bestD = i, d end
        end
    end
    if not best then return nil end
    local s = self.slots[best]
    local x, y = s:GetCenter()
    -- 清單順序往後的方向向量（dx, dy）
    local dx, dy
    local nearD
    for _, j in ipairs({ best - 1, best + 1 }) do
        local n = self.slots[j]
        -- ⚠ 不能寫 `n and n:GetCenter()`：and 只留第一個回傳值，ny 會是 nil
        local nx, ny
        if n then nx, ny = n:GetCenter() end
        if nx and ny then
            local d = (nx - x) ^ 2 + (ny - y) ^ 2
            if d > 0 and (not nearD or d < nearD) then
                nearD = d
                if j > best then dx, dy = nx - x, ny - y else dx, dy = x - nx, y - ny end
            end
        end
    end
    if not dx then
        if self.kind == "bars" then dx, dy = 0, -1 else dx, dy = 1, 0 end
    end
    local after = (cx - x) * dx + (cy - y) * dy > 0
    local side
    if math.abs(dx) >= math.abs(dy) then
        side = ((dx > 0) == after) and "RIGHT" or "LEFT"
    else
        side = ((dy > 0) == after) and "TOP" or "BOTTOM"
    end
    return best + (after and 1 or 0), s, side
end

function Proto:DragTick()
    local press = self.press
    if not press then return end
    if not IsMouseButtonDown("LeftButton") then
        if press.dragging then self:EndDrag(true) else self.press = nil; self:RestoreTicker() end
        return
    end
    local x, y = Cursor(self.canvas)
    if not press.dragging then
        if math.abs(x - press.x) < DRAG_MIN and math.abs(y - press.y) < DRAG_MIN then return end
        -- 溢來的格：順序屬於來源條，這裡不能拖 ⇒ 收掉這次按下、跳彈窗說明（附「前往那條」）
        if press.cell.incoming then
            local src = press.cell.incoming
            self.press = nil
            press.cell.suppressClick = true  -- 放手那一下不算點擊（不開逐法術面板）
            self:RestoreTicker()
            GameTooltip:Hide()
            Preview.ShowIncomingRefusal(src)
            return
        end
        self:BeginDrag()
    end
    local g = Ghost()
    local ux, uy = Cursor(UIParent)
    g:ClearAllPoints()
    g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ux + 12, uy - 12)

    local line = self.line
    if self.drop.DropTargetAtCursor() or self.drop.ButtonAtCursor() then
        line:Hide()
        press.pos = nil
        return
    end
    local pos, s, side = self:InsertionAt()
    press.pos = pos
    if not pos then line:Hide() return end
    line:SetVertexColor(W.Accent(1))
    line:ClearAllPoints()
    local t = P.Pixel(2)
    if side == "BOTTOM" then
        line:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -1)
        line:SetSize(s:GetWidth(), t)
    elseif side == "TOP" then
        line:SetPoint("BOTTOMLEFT", s, "TOPLEFT", 0, 1)
        line:SetSize(s:GetWidth(), t)
    elseif side == "RIGHT" then
        line:SetPoint("TOPLEFT", s, "TOPRIGHT", 1, 0)
        line:SetSize(t, s:GetHeight())
    else
        line:SetPoint("TOPRIGHT", s, "TOPLEFT", -1, 0)
        line:SetSize(t, s:GetHeight())
    end
    line:Show()
end

-- 放在放不進去的左欄按鈕上：彈窗說原因，附一顆開暴雪冷卻管理器（跨暴雪清單只能在那裡搬）。
-- 不關自己的視窗：開暴雪面板的慣例是兩邊並排（Tab_Bar 的 AttachOpener）
local refusePopup
local function ShowRefusal(reason)
    if not refusePopup then
        refusePopup = W.CreateChoicePopup(ns.Options.panel, 360, "", {
            { text = L["Open Blizzard Cooldown Manager"], color = "primary" },
            { text = L["Close"], color = "normal" },
        })
        -- 開面板走 secure 轉發鈕（Tab_Bar 的 AttachOpener）：它蓋在那顆按鈕上，彈窗自己收不到點擊，點完由它關
        local openText = L["Open Blizzard Cooldown Manager"]
        for _, child in ipairs({ refusePopup:GetChildren() }) do
            if child.GetText and child:GetText() == openText and ns.TabBar and ns.TabBar.AttachOpener then
                ns.TabBar.AttachOpener(child, function() refusePopup:Hide() end)
                break
            end
        end
    end
    refusePopup.text:SetText(reason)
    refusePopup:Hide()          -- 重開才會跑 OnShow 依字數重算高度
    refusePopup:Show()
end
Preview.ShowRefusal = ShowRefusal

-- 溢來的格被拖：說明它的位置跟著來源條，附一顆「前往那條」（切到來源條的頁面）
local incomingPopup, incomingSrc
function Preview.ShowIncomingRefusal(src)
    incomingSrc = src
    if not incomingPopup then
        incomingPopup = W.CreateChoicePopup(ns.Options.panel, 360, "", {
            { text = L["Go to that bar"], color = "primary",
              onClick = function() if incomingSrc then ns.Options.ShowPage(incomingSrc) end end },
            { text = L["Close"], color = "normal" },
        })
    end
    local name = ns.Options.BarTitle(src) or tostring(src)
    incomingPopup.text:SetText(L["This icon overflows here from %s. Its place follows the order on that bar, so reorder it there."]:format(name))
    incomingPopup:Hide()        -- 重開才會跑 OnShow 依字數重算高度
    incomingPopup:Show()
end

function Proto:EndDrag(commit)
    local press = self.press
    self.press = nil
    self:RestoreTicker()
    self.line:Hide()
    if ghost then ghost:Hide() end
    if not (press and press.dragging) then return end
    self.dragEnded = GetTime()
    local c = press.cell
    c.dragging = false
    local target = self.drop.DropTargetAtCursor()
    local over = self.drop.ButtonAtCursor()
    self.drop.EndDrop()
    if not commit then self:Refresh() return end
    if target and press.candidates and press.candidates[target] then
        Preview.MoveTo(c.id, target, self.key)
        return
    end
    if over then
        self:Refresh()
        local reason = Preview.DropRefusal(self.key, c.id, over)
        if reason then ShowRefusal(reason) end
        return
    end
    local pos = press.pos
    if not pos then self:Refresh() return end
    -- 新順序：可見的（含天賦沒點的灰格）照畫面順序、拖的那顆移到插入位置；隱藏的接在後面；
    -- 預覽上沒列到的（別的範圍的自訂項目、拉去別條的…）錨在舊順序的鄰居後面，不丟
    local ids, from = {}, nil
    for i, s in ipairs(self.slots) do
        ids[i] = s.id
        if s == c then from = i end
    end
    if not from then self:Refresh() return end
    if pos == from or pos == from + 1 then self:Refresh() return end
    table.remove(ids, from)
    if pos > from then pos = pos - 1 end
    table.insert(ids, pos, c.id)
    local _, hidden = ns.Catalog.Bar(self.key, true)
    for _, id in ipairs(hidden or {}) do ids[#ids + 1] = id end
    local sp = ns.DB.SpecSpells(true)
    if not sp then self:Refresh() return end
    sp.order[self.key] = ns.Catalog.MergeOrder(sp.order[self.key], ids)
    Changed("membership", self.key)
end
