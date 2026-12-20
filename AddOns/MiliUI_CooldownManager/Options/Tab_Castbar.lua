------------------------------------------------------------
-- 「施法條」頁（profile.castbar；引擎在 Modules/Castbar.lua）
--
-- 控件照單位框架的施法條設定改（單位固定是自己，所以沒有施法目標、斷法者、重要法術），
-- 多了引導刻度、延遲條、蓄力四階顏色、隱藏暴雪施法條、「錨定」一節（Specs.Anchor；key ＝ "castbar"）。
-- 頁首一顆「預覽」：跑一條十秒的假施法，再按一次停。「材質」上方另有一條內嵌的樣本條（SampleRow），一直循環。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W = ns.W

local Options = ns.Options

ns.TabCastbar = {}
local Tab = ns.TabCastbar

local KEY = "castbar"
local FORM_W = Options.PAGE_W - 6

local function Cfg() return ns.DB.ConfigTable(KEY) end

local function BS(kind, path, label, extra)
    local s = { type = kind, root = "bar", path = path, key = path, label = label }
    if extra then for k, v in pairs(extra) do s[k] = v end end
    return s
end

local function Note(label) return { type = "text", label = label } end

local FILL_ITEMS = {
    { text = L["Left to right"], value = "ltr" },
    { text = L["Right to left"], value = "rtl" },
}

local SIDE_ITEMS = {
    { text = L["Left"],  value = "LEFT" },
    { text = L["Right"], value = "RIGHT" },
}

local TIME_ITEMS = {
    { text = L["Remaining / total (0.3/1.5)"], value = "remainTotal" },
    { text = L["Elapsed / total (1.2/1.5)"],   value = "elapsedTotal" },
    { text = L["Remaining (0.3)"],             value = "remain" },
    { text = L["Elapsed (1.2)"],               value = "elapsed" },
}

-- 材質：多一項「暴雪施法條」，排在「純色」後面（只有施法條有，資源條與自訂格子的選單不加）
local function TextureItems()
    local items = ns.Specs.TextureItems()
    return ns.Specs.InsertAfterSolid(items, { text = L["Blizzard cast bar"], value = ns.Castbar.BLIZZARD_TEXTURE })
end

-- 動畫的三列（播放動畫、速度、說明）只在材質是動畫材質時出現（Core/Media.lua 的 M.FX）：
-- 這一頁已經很長，絕大多數人不用動畫材質，永遠灰著的兩列是雜訊。材質下拉帶 refreshPage ⇒ 換材質當下增減列
local function FxRows()
    local cfg = Cfg()
    if not (cfg and ns.Media.IsFx(cfg.texture)) then return nil end
    return {
        BS("toggle", "animate", L["Play animation"]),
        BS("slider", "animSpeed", L["Animation speed"], { min = 0.25, max = 3, step = 0.25 }),
        Note(L["Animated textures carry their own colors, so the cast color turns white; empowered stages, interrupt-ready, non-interruptible and interrupted still layer on top. The animation steps aside while non-interruptible or interrupt-ready so that color shows."]),
    }
end

-- 樣本條（引擎的 ns.Castbar.CreateSample）：一條自己循環填滿的假施法條，照目前的設定畫；放在「材質」正上方，
-- 換材質／動畫當場看得到（頁首那顆「預覽」是在畫面上那條真的跑假施法，常被設定視窗擋住）。
-- 表單引擎在值變了之後只叫 ctx.apply、不叫 refreshers ⇒ 包一層 ctx.apply 讓樣本跟著換（同 Specs 的發光預覽）。
-- 列高固定（表單建好就不變）：條置中、高度上限 SAMPLE_MAX_H，上下留的空間剛好夠火舌竄出去
local SAMPLE_ROW_H = ns.Castbar.SAMPLE_MAX_H + 20
local function SampleRow()
    return { type = "custom", label = L["Preview"], h = SAMPLE_ROW_H, noReset = true,
        build = function(parent, x, y, width, ctx)
            local s = ns.Castbar.CreateSample(parent)
            s:SetPoint("LEFT", parent, "TOPLEFT", x, y - SAMPLE_ROW_H / 2)
            local function Refresh() s:Refresh(width) end
            local apply = ctx.apply
            ctx.apply = function(...)
                apply(...)
                Refresh()
            end
            return SAMPLE_ROW_H, Refresh
        end }
end

local function ResetAll()
    local cfg = Cfg()
    if not cfg then return end
    for k in pairs(cfg) do cfg[k] = nil end
    ns.DB.MergeDefaults(cfg, ns.DB.BuildDefaults().profile.castbar)
end

local function Controls()
    local list = {
        BS("toggle", "enabled", L["Show the cast bar"]),
        BS("toggle", "hideBlizzard", L["Hide Blizzard's player cast bar"]),
        Note(L["Only stops Blizzard's bar from listening to your casts; unchecking brings it right back, unless the unit frames are hiding it too."]),
        { type = "header", label = L["Layout"] },
        BS("slider", "width", L["Width"], { min = 0, max = 600, step = 1 }),
        Note(L["0 matches the first row of the icon group it follows; otherwise Essential Cooldowns (icon included)."]),
        BS("slider", "minWidth", L["Minimum width"], { min = 0, max = 600, step = 1,
            disabled = function() local c = Cfg(); return (tonumber(c and c.width) or 0) > 0 end }),
        Note(L["Only used while Width is 0: the bar never gets narrower than this. 0 = no minimum."]),
        BS("slider", "height", L["Height"], { min = 6, max = 60, step = 1 }),
        SampleRow(),
        BS("dropdown", "texture", L["Texture"], { items = TextureItems, refreshPage = true }),
        Note(L["Blizzard cast bar: the gradient look of the game's own cast bar, tinted with the colors below."]),
        BS("color", "bgColor", L["Background color"]),
        BS("dropdown", "fillDirection", L["Fill direction"], { items = FILL_ITEMS }),
        -- 邊緣陰影（Core/Shape.lua 的 SH.EdgeShadow）：條身與每顆圖示各一圈
        BS("toggle", "shadow", L["Shadow"], { refreshPage = true }),
        BS("slider", "shadowSize", L["Shadow size"], { min = 1, max = 8, step = 1,
            disabled = function() local c = Cfg(); return not (c and c.shadow) end }),
        BS("slider", "shadowAlpha", L["Shadow opacity"], { min = 10, max = 100, step = 5, scale = 100,
            disabled = function() local c = Cfg(); return not (c and c.shadow) end }),
        Note(L["The shadow is drawn outside the bar and each of its icons, one ring each."]),
        { type = "header", label = L["Colors"] },
        BS("toggle", "useClassColor", L["Use the class color for the fill"]),
        Note(L["One color for casting and channeling alike. Empowered stages, non-interruptible and interrupt-ready still apply on top."]),
        BS("color", "colors.cast", L["Casting"], { hasAlpha = false }),
        BS("color", "colors.channel", L["Channeling"], { hasAlpha = false }),
        BS("color", "colors.uninterruptible", L["Non-interruptible"], { hasAlpha = false }),
        BS("color", "colors.interrupted", L["Interrupted or failed"], { hasAlpha = false }),
        BS("color", "colors.empowerStage1", L["Empowered stage %d"]:format(1), { hasAlpha = false }),
        BS("color", "colors.empowerStage2", L["Empowered stage %d"]:format(2), { hasAlpha = false }),
        BS("color", "colors.empowerStage3", L["Empowered stage %d"]:format(3), { hasAlpha = false }),
        BS("color", "colors.empowerStage4", L["Empowered stage %d"]:format(4), { hasAlpha = false }),
        Note(L["An empowered cast takes the color of the stage it would release at right now."]),
        BS("toggle", "interruptReady", L["Tint while your interrupt is ready"]),
        BS("color", "colors.interruptReady", L["Interrupt-ready color"], { hasAlpha = false }),
        Note(L["Tints the bar while your own interrupt is off cooldown. A non-interruptible cast still wins."]),
        { type = "header", label = L["Icon"] },
        BS("toggle", "showIcon", L["Show icon"]),
        BS("dropdown", "iconSide", L["Icon position"], { items = SIDE_ITEMS }),
        BS("slider", "iconGap", L["Icon gap"], { min = 0, max = 10, step = 1 }),
        { type = "header", label = L["Text"] },
        BS("toggle", "showName", L["Show spell name"]),
        BS("slider", "nameMaxChars", L["Max characters"], { min = 0, max = 40, step = 1 }),
        Note(L["0 shows the whole name."]),
        BS("dropdown", "font", L["Name font"], { items = ns.Specs.ElementFontItems,
            get = function() local c = Cfg(); return ns.Specs.InheritOr(c and c.font) end }),
        BS("slider", "textSize", L["Name size"], { min = 6, max = 30, step = 1 }),
        BS("numbers", nil, L["Name offset"], { sub = "nameOffset", path = false, resetPaths = { "nameOffset" },
            fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } }),
        BS("toggle", "showTime", L["Show time"]),
        BS("dropdown", "timeFormat", L["Time format"], { items = TIME_ITEMS }),
        BS("dropdown", "timeFont", L["Time font"], { items = ns.Specs.ElementFontItems,
            get = function() local c = Cfg(); return ns.Specs.InheritOr(c and c.timeFont) end }),
        BS("slider", "timeTextSize", L["Time size"], { min = 6, max = 30, step = 1 }),
        BS("numbers", nil, L["Time offset"], { sub = "timeOffset", path = false, resetPaths = { "timeOffset" },
            fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } }),
        { type = "header", label = L["Effects"] },
        BS("toggle", "showSpark", L["Spark at the leading edge"]),
        BS("toggle", "interruptShake", L["Shake when interrupted or failed"]),
        BS("toggle", "ticks", L["Channel ticks"]),
        Note(L["Marks each tick of a channeled spell (fixed tick counts for known spells)."]),
        BS("toggle", "latency", L["Latency"]),
        Note(L["Shades the end of the bar by your latency: releasing the next cast inside it is safe."]),
        Note(L["Ticks, latency and empowered stages need readable cast times; in restricted content they may not show while the bar keeps moving."]),
        { type = "header", label = L["Visibility"] },
        BS("toggle", "hideWhenNotCasting", L["Hide when not casting"]),
        Note(L["Unchecked, an empty bar stays on screen. Edit Mode always shows it."]),
    }
    -- 動畫材質的三列插在材質下拉與它的說明後面
    local fx = FxRows()
    if fx then
        for i, s in ipairs(list) do
            if s.path == "texture" then
                for j, row in ipairs(fx) do table.insert(list, i + 1 + j, row) end
                break
            end
        end
    end
    for _, s in ipairs(ns.Specs.Anchor(KEY)) do list[#list + 1] = s end
    list[#list + 1] = { type = "header", label = L["Reset"] }
    list[#list + 1] = { type = "custom", label = L["Restore defaults"], h = 30, noReset = true,
        build = function(parent, x, y, width, ctx)
            local b = W.CreateButton(parent, L["Restore cast bar defaults"], "red", 180, 22)
            W.FitButton(b, 180, 22)
            b:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
            local popup
            b:SetScript("OnClick", function()
                if not popup then
                    popup = W.CreateConfirmPopup(Options.panel, 320, L["Restore the cast bar settings to their defaults?"], function()
                        ResetAll()
                        ctx.lastSpec = { refreshPage = true }
                        ctx.apply()
                    end)
                end
                popup:Show()
            end)
            return 30
        end }
    return list
end

local function Signature()
    local cfg = Cfg() or {}
    local p = ns.profile
    return table.concat({
        type(cfg.anchor) == "table" and "a" or "-",
        table.concat(p and p.barOrder or {}, ","),
        ns.Specs.AnchorGraphSig(),
    }, "|")
end

function Tab.Build(parent, title)
    local page, y = Options.NewPage(parent, title)
    local pad = Options.PAGE_PAD

    -- 預覽：跑一條十秒的假施法（真的施法一開始就讓位）
    local preview = W.CreateButton(page, L["Preview"], "normal", 100, 22)
    W.FitButton(preview, 100, 22)
    preview:SetPoint("TOPLEFT", page, "TOPLEFT", pad, y)
    -- 設定模式（Options/LiveEdit.lua 的 Showcase）中畫面上那條本來就循環播著假施法：這顆改成「重播」（從頭再播一次）；
    -- 「停止預覽」在那時按了也會被循環接回去，沒有意義。暴雪編輯模式開著設定視窗時照舊是預覽／停止預覽
    local function Showcase() return ns.LiveEdit and ns.LiveEdit.Showcase and ns.LiveEdit.Showcase() or false end
    local function PreviewText()
        if Showcase() then
            preview:SetText(L["Replay"])
        else
            preview:SetText(ns.Castbar.IsPreviewing() and L["Stop preview"] or L["Preview"])
        end
        W.FitButton(preview, 100, 22)
    end
    preview:SetScript("OnClick", function()
        if Showcase() then
            ns.Castbar.StopPreview()
            if not ns.Castbar.StartPreview() then ns.Print(L["The cast bar is off or you're casting right now."]) end
        elseif ns.Castbar.IsPreviewing() then
            ns.Castbar.StopPreview()
        elseif not ns.Castbar.StartPreview() then
            ns.Print(L["The cast bar is off or you're casting right now."])
        end
        PreviewText()
    end)
    ns.RegisterCallback("CastbarPreview", "tab_castbar", PreviewText)
    ns.RegisterCallback("ShowcaseChanged", "tab_castbar", PreviewText)
    y = y - 22 - 8

    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", page, "TOPLEFT", pad - 2, y)
    holder:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 10)
    local scroll = W.CreateScrollFrame(holder)
    page.scroll = scroll
    local forms = {}

    local function OnApply(spec)
        ns.Castbar.Apply()
        if ns.EditMode and ns.EditMode.Editing() and ns.EditMode.RequestRefresh then ns.EditMode.RequestRefresh() end
        if ns.Fire then ns.Fire("BarsListChanged") end
        ns.Defer(function()
            if page:IsVisible() and (page.sig ~= Signature() or (spec and spec.refreshPage)) then
                page:RefreshForm()
            end
        end)
    end

    function page:RefreshForm()
        if not Cfg() then return end
        local sig = Signature()
        local form = forms[sig]
        if not form then
            local ctx = ns.Specs.MakeCtx({ mode = "panel", key = KEY }, OnApply)
            form = ns.Specs.BuildForm(scroll.child, Controls(), ctx, FORM_W)
            forms[sig] = form
        end
        for _, fm in pairs(forms) do fm.content:SetShown(fm == form) end
        -- 表單換了形狀（規則增刪、開關長出新列）：**維持原本的捲動位置**，只在第一次建這頁時歸零。
        -- 換表單就跳回最上面的話，按一下「新增規則」整頁飛走、玩家還得拉回來找自己在哪
        local keep = self.form and scroll:GetVerticalScroll() or 0
        if self.form ~= form and not self.form then scroll:SetVerticalScroll(0) end
        self.form, self.sig = form, sig
        scroll:SetContentHeight(form.height)
        if keep > 0 then
            local maxScroll = math.max(0, form.height - (scroll:GetHeight() or 0))
            scroll:SetVerticalScroll(math.min(keep, maxScroll))
        end
        form:Refresh()
    end

    function page:OnShowPage()
        PreviewText()
        self:RefreshForm()
    end

    -- 離開這一頁或關掉視窗：預覽收掉（不要留一條假施法在畫面上）
    page:HookScript("OnHide", function() if not Showcase() then ns.Castbar.StopPreview() end end)
    return page
end

Options.RegisterPage(KEY, Options.PageTitle(KEY), Tab.Build)

-- 編輯模式拖完（拖了就脫離錨定）、錨定視窗改了值：錨定那一節重讀
local function RefreshMoved(key)
    if key ~= KEY then return end
    local page = Options.GetPage(KEY)
    if page and page:IsVisible() and page.RefreshForm then ns.Defer(function() page:RefreshForm() end) end
end
ns.RegisterCallback("BarMoved", "tab_castbar", RefreshMoved)
ns.RegisterCallback("AnchorChanged", "tab_castbar", RefreshMoved)
