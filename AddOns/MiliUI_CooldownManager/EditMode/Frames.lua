------------------------------------------------------------
-- 編輯模式的框：每條容器上一個覆蓋層、一個自製選取框；四條檢視器的暴雪 Selection 接線
--
--   EM.OnContainer(key, c)   Bars 建容器時叫一次：建覆蓋層、自製選取框、磁吸註冊
--   EM.WireViewer(key)       把暴雪檢視器 Selection 的拖曳腳本換成拖我們的容器（每框一次）
--   EM.RefreshBar(key)       依目前是否在編輯模式顯示／收起這條的覆蓋層與選取框（走 ns.Write）
--   EM.AfterApply(key)       Bars.ApplyStructure 套完位置之後（覆蓋層重排、磁吸 Restore）
--
-- 天空騎術的接力模式（Modules/Skyriding.lua）：不給它自己的覆蓋層與選取框（不能拖，拖資源條就一起走），
-- 改在資源條覆蓋層的條名後面接「＋天空騎術」讓玩家知道它跟著資源條。閒置的面板（獨立擺放的資源列）同一條路（EM.Dormant）。
--
-- 覆蓋層（自己的框，parent 容器；**只在暴雪編輯模式**，設定視窗開著時改用 Options/LiveEdit.lua 的條名籤）：
-- 1px 職業色邊、左上角條名、條名後面一顆白色「!」記號（方框＋驚嘆號，
-- Media/hint-mark.png，拖曳會被限制時才出現）。整句提示接在滑過這條時本來就有的 tooltip 最下面，
-- 黃字前面用 |T 塞同一張圖染黃（見 EM.AppendHint）——提示寫成一整行黃字時，疊在一起的條會互相蓋住、
-- 也擋住底下的樣式。整個 EnableMouse(false) —— 不能擋到底下選取框的拖曳。
--
-- 選取框：
--   * 四條檢視器用**暴雪自己的** viewer.Selection（它勾了「冷卻管理器」才會顯示）。
--     我們只做兩件事：SetAllPoints 到覆蓋層、換掉拖曳腳本（見 EditMode.lua 檔頭的例外說明）。
--     ⚠ 不呼叫它的 ShowHighlighted／Hide —— 那些方法會寫它的欄位（textureShown、isSelected），
--       暴雪框上的欄位一個都不寫。顯示與否交給暴雪。
--   * 自訂條（以及暴雪那個沒顯示時的四條檢視器）用我們自己借模板建的選取框：
--     開檔就建、pcall ＋ 自畫藍框備援、OnMouseDown 換掉（不跑 SelectSystem）、sel.system stub。
--     兩種選取框共用同一套拖曳（EM.BeginDrag／EM.EndDrag），點一下（沒拖）開那條的設定頁。
--
-- 平常空的條（沒 buff）容器可能只有 1×1：覆蓋層至少一格大（layout.size），選取框貼覆蓋層，
-- 空條也點得到、拖得動。樣板內容（假圖示）留給之後的預覽階段。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

ns.EditMode = ns.EditMode or {}
local EM = ns.EditMode

EM.overlay   = {}      -- key → 覆蓋層
EM.customSel = {}      -- key → 自製選取框
EM.selKind   = {}      -- key → "blizzard" | "template" | "fallback"（debug 用）

-- 暴雪 Selection → 已接過拖曳腳本的 key（弱鍵：不在暴雪框上寫欄位）
local wired = setmetatable({}, { __mode = "k" })

local SNAP_PREFIX = "cdm:"
EM.SNAP_PREFIX = SNAP_PREFIX

local HINT_R, HINT_G, HINT_B = 1, 0.82, 0          -- 暴雪提示用的金黃
-- 「!」記號：16×16 格的貼圖（.claude/skills/miliui-cdm-scope-icons 的腳本畫的），顯示 16 單位一格＝一像素；
-- 純白，覆蓋層直接用、tooltip 用 |T 的 vertex color 染成上面的金黃
local HINT_TEX = "Interface\\AddOns\\MiliUI_CooldownManager\\Media\\hint-mark.png"
local HINT_W = 16
local HINT_ICON = ("|T%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t"):format(
    HINT_TEX, HINT_W, HINT_W, math.floor(HINT_R * 255 + 0.5), math.floor(HINT_G * 255 + 0.5), math.floor(HINT_B * 255 + 0.5))

-- 條或面板（資源條、施法條）的設定表
local function BarCfg(key)
    return ns.DB.ConfigTable(key)
end
EM.BarCfg = BarCfg

-- 給玩家看的條名：設定視窗的頁名（沒有自己一頁的面板如自訂格子，Options.PageTitle 也認得）
-- → 自訂群組自己的名字 → key
function EM.BarLabel(key)
    local O = ns.Options
    local t = O and O.PageTitle and O.PageTitle(key)
    if t then return t end
    local bar = BarCfg(key)
    if bar and type(bar.name) == "string" and bar.name ~= "" then return bar.name end
    return tostring(key)
end

-- 一格多大（覆蓋層的最小尺寸）
local function CellSize(bar)
    local layout = type(bar.layout) == "table" and bar.layout or {}
    local size = type(layout.size) == "table" and layout.size or {}
    local w, h = tonumber(size.w) or 36, tonumber(size.h) or 36
    if bar.kind == "bars" then
        local cfg = type(bar.bar) == "table" and bar.bar or {}
        local bw = tonumber(cfg.width) or 0
        if bw > 0 then w = bw end
        h = tonumber(cfg.height) or h
        if cfg.vertical then w, h = h, w end        -- 直向長條（F8c）：格子轉 90 度
    elseif ns.Layout.IsRings(layout, bar.kind, bar.source) then
        h = w                                       -- 圓環：最內圈＝基準直徑 × 基準直徑（Layout 的 ComputeRings 只看 size.w）
    end
    return w, h
end
EM.CellSize = CellSize

-- 覆蓋層／點擊層的最小尺寸：面板問模組（寬、一列高），條照一格
function EM.MinSize(key, bar)
    local B = ns.Bars
    if B and B.IsPanel and B.IsPanel(key) then
        local w, h = B.PanelMinSize(key)
        if w then return w, h end
        return 36, 12
    end
    return CellSize(bar)
end

------------------------------------------------------------
-- 覆蓋層
------------------------------------------------------------
local function BuildOverlay(key, c)
    local Style, Media = ns.Style, ns.Media
    local ov = CreateFrame("Frame", nil, c, "BackdropTemplate")
    ov:SetFrameStrata("HIGH")
    ov:SetIgnoreParentAlpha(true)      -- 容器可能被顯示條件淡掉；覆蓋層永遠看得到
    ov:EnableMouse(false)
    ov:SetBackdrop({ edgeFile = Style.WHITE, edgeSize = ns.P.Pixel(1) })
    if ns.NoSnapBackdrop then ns.NoSnapBackdrop(ov) end
    ov:SetBackdropBorderColor(Style.Accent(1))
    -- ⚠ 容器一建好（登入時）就建了這層，那時縮放不一定是最終值：EM.LayoutOverlay（顯示前）會重新換算
    ov:Hide()

    local name = ov:CreateFontString(nil, "OVERLAY")
    Media.SetFont(name, 11, "OUTLINE")
    name:SetPoint("TOPLEFT", ov, "TOPLEFT", 2, -2)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetTextColor(1, 1, 1)
    ov.name = name

    -- 「!」記號：白色的方框＋驚嘆號貼圖；純標記（貼圖不吃滑鼠，滑鼠留給底下的選取框／點擊層）
    local hint = ov:CreateTexture(nil, "OVERLAY")
    hint:SetSize(HINT_W, HINT_W)
    hint:SetPoint("LEFT", name, "RIGHT", 2, 0)
    hint:SetTexture(HINT_TEX)
    hint:SetVertexColor(1, 1, 1, 1)
    hint:Hide()
    ov.hint = hint

    ns.RegisterCallback("AccentChanged", "editmode_" .. tostring(key), function()
        ov:SetBackdropBorderColor(Style.Accent(1))
    end)
    return ov
end

-- 覆蓋層的位置與大小：貼容器的錨點那一邊，至少一格大
function EM.LayoutOverlay(key)
    local c, ov, bar = ns.Bars.Get(key), EM.overlay[key], BarCfg(key)
    if not (c and ov and bar) then return end
    -- 錨定鏈接到外部框時尺寸可能讀回秘密值：讀不到就當 1（覆蓋層照最小尺寸）
    local cw, ch = c:GetWidth(), c:GetHeight()
    if type(cw) ~= "number" or (ns.IsSecret and ns.IsSecret(cw)) then cw = 1 end
    if type(ch) ~= "number" or (ns.IsSecret and ns.IsSecret(ch)) then ch = 1 end
    local w, h = EM.MinSize(key, bar)
    if cw > w then w = cw end
    if ch > h then h = ch end
    local ap = ns.Bars.AnchorPoint(key)
    ov:ClearAllPoints()
    ov:SetPoint(ap, c, ap, 0, 0)
    ov:SetSize(w, h)
    -- 1px 邊：顯示前換算、跟上次不同才重套（登入後才定的縮放、改過 UI 縮放）；貼圖不貼齊
    local px = ns.P.Pixel(1)
    if ov.edgePx ~= px then
        ov.edgePx = px
        ov:SetBackdrop({ edgeFile = ns.Style.WHITE, edgeSize = px })
        if ns.NoSnapBackdrop then ns.NoSnapBackdrop(ov) end
        ov:SetBackdropBorderColor(ns.Style.Accent(1))
    end
end

-- 「!」記號的提示：拖曳會被限制時才有字（目前只有「錨在別條上」這一種）
local function HintText(bar, key)
    if type(bar) ~= "table" then return nil end
    -- 正跟著天空騎術條的坐騎特效按鈕：拖它改的是位移，不會脫離自己的錨定（EditMode.lua 的 SkyFollow）⇒ 沒有提示
    if key == "mountspecial" and ns.Bars and ns.Bars.MountFollowsSky and ns.Bars.MountFollowsSky() then return nil end
    local a = type(bar.anchor) == "table" and bar.anchor
    if a and type(a.to) == "string" and BarCfg(a.to) then
        return L["Dragging stops it following %s"]:format(EM.BarLabel(a.to))
    end
    -- 錨在單位框／具名框上（Core/Anchor.lua）：解析得到才算「跟著」
    if a and ns.Anchor and ns.Anchor.IsExternal(a.to) and ns.Anchor.Resolve(a.to) then
        return L["Dragging stops it following %s"]:format(ns.Anchor.Label(a.to))
    end
    return nil
end

-- 滑過這條的 tooltip（暴雪選取框的系統名、設定視窗點擊層的操作說明）最下面接一行黃字提醒。
-- 從 OnEnter 的後掛勾叫：tooltip 已經是 self 的就往下加；暴雪在系統「已選取」時不開 tooltip，那就自己開一個只寫條名的
function EM.AppendHint(owner, key)
    local hint = HintText(BarCfg(key), key)
    if not hint then return end
    if not (GameTooltip:IsShown() and GameTooltip:GetOwner() == owner) then
        GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
        GameTooltip:SetText(EM.BarLabel(key))
    end
    GameTooltip:AddLine(HINT_ICON .. " " .. hint, HINT_R, HINT_G, HINT_B, true)
    GameTooltip:Show()
end

-- 當它不存在的面板（Core/Bars.lua 的 Dormant）：接力中的天空騎術（跟著接力對象，沒有自己的覆蓋層）、
-- 閒置的面板（獨立擺放的資源列開關關著／這個專精沒有這一列）。沒有覆蓋層與選取框、不能拖、不能微調
EM.Dormant = function(key)
    local B = ns.Bars
    return B and B.Dormant and B.Dormant(key) or false
end

-- 接力對象的條名後面接「＋天空騎術」（覆蓋層的條名、設定模式的條名籤共用）
function EM.RelayLabel(key, label)
    if ns.Bars and ns.Bars.SkyRelayTo and key == ns.Bars.SkyRelayTo() then
        local sky = BarCfg("skyriding")
        if sky and sky.enabled ~= false then return L["%s + %s"]:format(label, EM.BarLabel("skyriding")) end
    end
    return label
end

local function UpdateTexts(key, bar)
    local ov = EM.overlay[key]
    ov.name:SetText(EM.RelayLabel(key, EM.BarLabel(key)))
    ov.hint:SetShown(HintText(bar, key) ~= nil)
end

------------------------------------------------------------
-- 點一下（沒拖）＝開這條的設定頁
--
-- 按下記一筆、開始拖就劃掉，放開時還在就是點擊。開視窗延一幀：暴雪 Selection 那邊是
-- 後掛勾，跑在它的滑鼠腳本裡，不在那一次執行裡做事。
------------------------------------------------------------
local pressed = {}

local function OnPress(key, button)
    pressed[key] = (button == "LeftButton") or nil
end

local function OnRelease(self, key, button)
    local was = pressed[key]
    pressed[key] = nil
    if not (was and button == "LeftButton" and self:IsMouseOver()) then return end
    ns.Defer(function()
        if ns.Options and ns.Options.FocusBar then ns.Options.FocusBar(key) end
    end)
end

local function OnDragBegin(key)
    pressed[key] = nil
    EM.BeginDrag(key)
end

------------------------------------------------------------
-- 自製選取框（自訂條；暴雪那個沒顯示時四條檢視器也用它）
------------------------------------------------------------
local function BuildSelection(key, c, ov)
    local ok, sel = pcall(CreateFrame, "Frame", nil, c, "EditModeSystemSelectionTemplate")
    if ok and sel then
        -- ⚠⚠ 模板的 XML 綁了 OnMouseDown → EditModeManagerFrame:SelectSystem(self.parent)。
        --   我們不是真的編輯模式系統，讓它跑下去＝暴雪讀我們寫的 self.parent，整條選取流程
        --   帶著本插件的 taint 掃過每一個已註冊系統（快捷列也在內），當下不報錯、戰鬥中才爆。
        sel:SetScript("OnMouseDown", function(_, button) OnPress(key, button) end)
        -- 標籤與滑鼠提示走 self.system:GetSystemName()
        sel.system = { GetSystemName = function() return EM.BarLabel(key) end }
    else
        -- 模板建不出來（靜默失敗）就自己畫一個藍框頂著，拖曳照常
        sel = CreateFrame("Frame", nil, c, "BackdropTemplate")
        sel:SetBackdrop({ bgFile = ns.Style.WHITE, edgeFile = ns.Style.WHITE, edgeSize = ns.P.Pixel(1) })
        if ns.NoSnapBackdrop then ns.NoSnapBackdrop(sel) end
        sel:SetBackdropColor(0.25, 0.6, 1, 0.15)
        sel:SetBackdropBorderColor(0.25, 0.6, 1, 0.9)
        sel:SetIgnoreParentAlpha(true)
        sel:EnableMouse(true)
        sel.ShowHighlighted = sel.Show
        sel.isFallback = true
    end
    if sel.isFallback then
        sel:SetScript("OnMouseDown", function(_, button) OnPress(key, button) end)
        sel:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- 樣板的 OnEnter 開一個寫系統名的 tooltip（已選取時不開）：後掛勾把黃字接在最下面；備援框從頭開
    sel:HookScript("OnEnter", function(self) EM.AppendHint(self, key) end)
    sel:SetAllPoints(ov)
    sel:Hide()
    sel:RegisterForDrag("LeftButton")
    sel:SetScript("OnDragStart", function() OnDragBegin(key) end)
    sel:SetScript("OnDragStop", function() EM.EndDrag(true) end)
    sel:SetScript("OnMouseUp", function(self, button) OnRelease(self, key, button) end)
    return sel
end

------------------------------------------------------------
-- 暴雪檢視器的 Selection：換拖曳腳本（每個 Selection 一次）
--
-- ⚠ SetScript 整條換掉，不是 HookScript：暴雪原本的 OnDragStart 會去 StartMoving 檢視器
--   系統框本身，我們要的是它完全不動（它被釘在容器上）、改拖容器。後掛勾做不到「不要做」。
--   這是計畫 §2「只後掛勾」的唯一例外；OnMouseDown 不動（那是暴雪自己的 SelectSystem）。
------------------------------------------------------------
function EM.WireViewer(key)
    local V = ns.Viewers
    if not (V and V.VIEWERS[key]) then return nil end
    local viewer = V.Get(key)
    local sel = viewer and viewer.Selection
    if type(sel) ~= "table" or type(sel.SetScript) ~= "function" then return nil end
    if wired[sel] ~= key then
        wired[sel] = key
        sel:SetScript("OnDragStart", function() OnDragBegin(key) end)
        sel:SetScript("OnDragStop", function() EM.EndDrag(true) end)
        -- 點一下開設定頁：後掛勾，暴雪自己的 OnMouseDown（SelectSystem）照跑
        sel:HookScript("OnMouseDown", function(_, button) OnPress(key, button) end)
        sel:HookScript("OnMouseUp", function(self, button) OnRelease(self, key, button) end)
        -- 暴雪的 OnEnter 開系統名 tooltip：後掛勾把「拖曳會解除跟隨」接在最下面
        sel:HookScript("OnEnter", function(self) EM.AppendHint(self, key) end)
    end
    return sel
end

-- 滑鼠底下的框是哪一條的選取框（暴雪的、自製的、設定視窗的點擊層）；都不是回 nil。
-- 方向鍵微調用：問「游標停在誰上」而不是幾何重疊，設定視窗蓋在條上時才不會動到後面那條
function EM.KeyOfSelection(f)
    if not f then return nil end
    if wired[f] then return wired[f] end
    for key, sel in pairs(EM.customSel) do
        if sel == f then return key end
    end
    local CL = ns.ClickLayer
    for key, l in pairs(CL and CL.layers or {}) do
        if l == f then return CL.DragKey and CL.DragKey(key) or key end
    end
    -- 畫面編輯（Options/LiveEdit.lua）的條名籤
    local LE = ns.LiveEdit
    if LE and LE.KeyOfTag then return LE.KeyOfTag(f) end
    return nil
end

------------------------------------------------------------
-- 容器建好：覆蓋層、自製選取框、磁吸
------------------------------------------------------------
function EM.OnContainer(key, c)
    if EM.overlay[key] then return end
    local ov = BuildOverlay(key, c)
    EM.overlay[key] = ov
    EM.customSel[key] = BuildSelection(key, c, ov)
    -- 容器是自己的框，掛它的 OnSizeChanged 沒有污染問題：格子增減時覆蓋層跟著長
    c:HookScript("OnSizeChanged", function()
        if EM.Editing() then EM.LayoutOverlay(key) end
    end)
    local S = ns.Snap
    if S and S.Register then
        -- 只做對齊（align），不做貼附；同組（本插件自己的條）互不對齊——它們彼此另有錨定
        S.Register(SNAP_PREFIX .. key, c, {
            label   = EM.BarLabel(key),
            group   = "cdm",
            enabled = function()
                if BarCfg(key) == nil or EM.Dormant(key) then return false end
                local w = c:GetWidth()
                return type(w) == "number" and not (ns.IsSecret and ns.IsSecret(w)) and w > 1
            end,
        })
    end
end

------------------------------------------------------------
-- 顯示／收起
------------------------------------------------------------
function EM.ApplyBarNow(key)
    local c, ov = ns.Bars.Get(key), EM.overlay[key]
    if not (c and ov) then return end
    local bar = BarCfg(key)
    local csel = EM.customSel[key]
    local bsel = EM.WireViewer(key)
    -- 覆蓋層（1px 職業色邊＋框內條名＋「!」）只在暴雪編輯模式畫（2026-11-29）：設定視窗開著時，條名改由滑過才出現的
    -- 條名籤（Options/LiveEdit.lua 的 LE.NewTags：假格宿主與點擊層各一組）、框改由點擊層滑過才亮、「拖曳會解除跟隨」
    -- 改在籤的滑過提示裡——全部常駐的話每條每個面板疊在一起讀不出來（使用者截圖）
    if EM.active and bar and not EM.Dormant(key) then
        EM.LayoutOverlay(key)
        UpdateTexts(key, bar)
        ov:Show()
        local useBlizz = false
        if bsel then
            -- 暴雪的 Selection 貼到覆蓋層（非空的條＝容器本身；空條至少一格）
            bsel:ClearAllPoints()
            bsel:SetAllPoints(ov)
            useBlizz = bsel:IsShown() and true or false
        end
        -- 選取框只在暴雪編輯模式裡出現；只有設定視窗開著時，滑鼠交給點擊層（點了開設定、拖了移動）
        if csel then
            if useBlizz or not EM.active then csel:Hide() else csel:ShowHighlighted() end
        end
        EM.selKind[key] = useBlizz and "blizzard"
            or (csel and (csel.isFallback and "fallback" or "template")) or nil
    else
        ov:Hide()
        if csel then csel:Hide() end
        -- 設定視窗開著：滑鼠交給點擊層／假格（/mcdm debug 用）
        local live = ns.LiveEdit and ns.LiveEdit.Suppresses and ns.LiveEdit.Suppresses(key) or false
        EM.selKind[key] = (EM.optionsOpen and bar and not EM.Dormant(key)) and (live and "liveedit" or "clicklayer") or nil
    end
end

-- 碰保護鏈的一律走 ns.Write：容器被光環格的 secure 持有框連坐時，戰鬥中記帳、脫戰照
-- **當下**的狀態重跑一次（閉包裡不帶狀態，只帶 key）
function EM.RefreshBar(key)
    local c = ns.Bars and ns.Bars.Get(key)
    if not c then return end
    ns.Write(c, function() EM.ApplyBarNow(key) end, "editmode")
end

-- Bars.ApplyStructure 套完位置（已經在 ns.Write 裡）
function EM.AfterApply(key)
    if EM.Editing() and ns.dragging ~= key then EM.ApplyBarNow(key) end
    if ns.Snap and ns.Snap.Restore then ns.Snap.Restore(SNAP_PREFIX .. key) end
end
