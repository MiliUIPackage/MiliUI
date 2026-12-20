------------------------------------------------------------
-- 「條」的頁面：四條檢視器與自訂群組共用這一支
--
-- 由上到下：
--   標題（自訂群組多一顆「改名」）＋ 開暴雪冷卻管理器／開暴雪警示設定
--   預覽即編輯器（Options/Preview.lua）
--   一行灰字操作說明
--   分頁鈕（J）：版面（含錨定、淡出）｜顯示條件｜圖示｜文字｜效果｜音效（Specs.SplitTabs；這條沒有的節不出鈕）
--   捲動表單：目前分頁那一張（規格在 Options/Specs.lua）
--
-- 表單照「形狀」（Specs.BarSignature：第二列尺寸開關、有沒有錨定、條清單）＋分頁快取：
-- 形狀變了才另建一份、變回來就拿舊的（frame 刪不掉，每改一次重建一次就是洩漏）。
-- 同一個形狀的每個分頁第一次切過去才建。上次看的分頁每條各記一個（只存執行期，同單一法術小窗）。
-- 文字分頁有兩組子分頁（倒數的冷卻｜增益持續時間、充能｜層數，K）：每種選法也是一張表單（Specs.FilterSubTab），
-- 選擇同樣只存執行期。
--
-- 套用兩層：值寫進去的當下只重畫預覽；真實條由 Options.ApplyEngine 合併 0.2 秒一次
-- （Controls 自己已經把滑桿拖動合併成 0.05 秒一次 apply）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W = ns.W

ns.TabBar = {}
local TabBar = ns.TabBar

local Options = ns.Options

------------------------------------------------------------
-- 暴雪冷卻管理器的設定面板
--
-- 警示（聲音／文字提醒）在暴雪面板裡是逐法術右鍵設定的，面板本身沒有「警示」分頁；
-- 所以這裡只有一顆「開暴雪冷卻管理器」。
--
-- ⚠ 不能從插件程式直接 ShowUIPanel（securecall 也一樣，它不洗污染）：暴雪面板的 OnShow 整段會帶著我們的污染跑，
--   期間建的表都算我們的，暴雪之後讀到就被染。12.1.7 起檢視器的 UNIT_AURA 流程會碰「污染的執行不准存取」的
--   安全表（auraInstanceIDToItemFramesMap），一染就當場報錯（2026-12-20 玩家回報的 CheckAuraAddedAlertTriggers；
--   是不是這顆按鈕造成的還沒有實機證實，但這個入口本身就不該留）。
-- ⇒ 走 secure 點擊轉發：一顆 SecureActionButton 跑暴雪自己的斜線指令（SLASH_COOLDOWNMANAGER1，TogglePanel：
--   開著就關）。它掛在 UIParent、用絕對座標蓋在被滑過的那顆按鈕上，跟設定視窗沒有父子／錨點關係
--   （被 secure 框錨定的框戰鬥中會變保護框）。進戰鬥前藏掉；戰鬥中按鈕沒有作用（同以前）。
--
-- TabBar.AttachOpener(btn [, after])：btn 滑過時蓋上轉發鈕；after 在點擊之後叫（彈窗用來關自己）。
------------------------------------------------------------
local opener, openerHost, openerAfter

local function HideOpener()
    if opener and not InCombatLockdown() then opener:Hide() end
    openerHost, openerAfter = nil, nil
end

local function RunScript(frame, name)
    local fn = frame and frame:GetScript(name)
    if fn then xpcall(fn, ns.ReportError, frame) end
end

local function EnsureOpener()
    if opener or InCombatLockdown() then return opener end
    opener = CreateFrame("Button", "MiliUICDM_OpenBlizzardButton", UIParent, "SecureActionButtonTemplate")
    opener:Hide()
    opener:SetFrameStrata("TOOLTIP")
    opener:RegisterForClicks("AnyUp")
    opener:SetAttribute("useOnKeyDown", false)     -- 少這行 ActionButtonUseKeyDown 會把 AnyUp 點擊丟掉
    opener:SetAttribute("*type1", "macro")
    local slash = _G.SLASH_COOLDOWNMANAGER1
    if type(slash) ~= "string" or slash == "" then slash = "/cooldownmanager" end
    opener:SetAttribute("*macrotext1", slash)
    -- 滑鼠在轉發鈕上時，底下那顆按鈕收到的是 OnLeave：把滑過的樣子轉回去
    opener:SetScript("OnEnter", function() RunScript(openerHost, "OnEnter") end)
    opener:SetScript("OnLeave", function()
        local host = openerHost
        HideOpener()
        RunScript(host, "OnLeave")
    end)
    -- 底下的按鈕被捲走／收起來：跟著收（只在顯示時跑）
    opener:SetScript("OnUpdate", function()
        local host = openerHost
        if not host or not host:IsVisible() or not host:IsMouseOver() then
            HideOpener()
            if host then RunScript(host, "OnLeave") end
        end
    end)
    -- PostClick：secure 動作已經跑完（前面不放任何 Lua）
    opener:SetScript("PostClick", function()
        local after = openerAfter
        if after then xpcall(after, ns.ReportError) end
    end)
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("PLAYER_REGEN_DISABLED")     -- 鎖定前的最後窗口
    watcher:SetScript("OnEvent", function()
        opener:Hide()
        openerHost, openerAfter = nil, nil
    end)
    return opener
end

local function PlaceOpener(btn, after)
    if InCombatLockdown() then return end
    local o = EnsureOpener()
    if not o then return end
    if openerHost == btn and o:IsShown() then return end
    local l, b, w, h = btn:GetLeft(), btn:GetBottom(), btn:GetWidth(), btn:GetHeight()
    if not (l and b and w and h) then return end
    local s = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    openerHost, openerAfter = btn, after
    o:ClearAllPoints()
    o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    o:SetSize(w * s, h * s)
    o:Show()
end

function TabBar.AttachOpener(btn, after)
    if not btn then return end
    btn:HookScript("OnEnter", function(self) PlaceOpener(self, after) end)
end

------------------------------------------------------------
-- 頁面
------------------------------------------------------------
local FORM_W = Options.PAGE_W - 6

local function Concat(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, s in ipairs((select(i, ...))) do out[#out + 1] = s end
    end
    return out
end

local function HelpText(pv)
    local parts = {}
    if pv.count == 0 then parts[#parts + 1] = L["This bar has no spells right now."] end
    parts[#parts + 1] = L["Left-click an icon for its own settings, middle-click removes it from this bar, drag to reorder or onto a group on the left. \"+\" adds spells, including ones you removed."]
    if ns.Catalog.IsPaused() then
        parts[#parts + 1] = L["Blizzard's Cooldown Manager settings are open; changes there show up here once you close them."]
    end
    if not ns.specID then parts[#parts + 1] = L["Pick a specialization first: order, hiding and per-spell settings are saved per specialization."] end
    return table.concat(parts, " ")
end

function TabBar.Build(parent, title, key)
    local page, y = Options.NewPage(parent, title)
    page.key = key
    local pad = Options.PAGE_PAD

    -- 按鈕列
    local btnHolder = CreateFrame("Frame", nil, page)
    btnHolder:SetPoint("TOPLEFT", page, "TOPLEFT", pad, y)
    btnHolder:SetSize(Options.PAGE_W, 22)
    local buttons = {}
    local open = W.CreateButton(btnHolder, L["Open Blizzard Cooldown Manager"], "normal", 150, 22)
    W.FitButton(open, 150, 22)
    TabBar.AttachOpener(open)
    buttons[#buttons + 1] = open
    if not ns.DB.IsBuiltinBar(key) then
        local rename = W.CreateButton(btnHolder, L["Rename"], "normal", 80, 22)
        W.FitButton(rename, 80, 22)
        rename:SetScript("OnClick", function() ns.Sidebar.RenameGroup(key) end)
        buttons[#buttons + 1] = rename
    end
    local _, bh = W.FlowLayout(btnHolder, buttons, Options.PAGE_W, 6, 4, 22)
    btnHolder:SetHeight(bh)
    y = y - bh - 8

    -- 預覽
    local pv = ns.Preview.Create(page, key, Options.PAGE_W)
    pv.frame:SetPoint("TOPLEFT", page, "TOPLEFT", pad, y)
    page.preview = pv

    local note = page:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetTextColor(0.65, 0.65, 0.65)
    note:SetPoint("TOPLEFT", pv.frame, "BOTTOMLEFT", 2, -5)
    note:SetWidth(Options.PAGE_W - 4)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    pv.onRefresh = function() note:SetText(HelpText(pv)) end

    -- 分頁鈕（預覽與說明在它上面、不跟分頁走）
    local curTab
    local curSub = ns.Specs.NewSubTabs()     -- 文字分頁的子分頁（冷卻｜增益持續時間、充能｜層數，K）
    local strip = ns.Specs.CreateTabStrip(page, Options.PAGE_W, function(id)
        if id == curTab then return end
        curTab = id
        page:RefreshForm(true)
    end)
    strip:SetPoint("TOPLEFT", note, "BOTTOMLEFT", -2, -8)

    -- 表單
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -6)
    holder:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -8, 10)
    local scroll = W.CreateScrollFrame(holder)
    page.scroll = scroll
    local shapes, allForms = {}, {}      -- 形狀簽章 → { byTab, ids, forms[分頁] }；建過的每一張表單

    local function OnApply(spec)
        if spec and spec.refreshPage then page:RefreshForm() end
        ns.Preview.Refresh(key)
        Options.ApplyEngine("structure")
    end

    -- tabChanged：玩家點了分頁鈕（捲動歸零）；其他情況（形狀變了、重新顯示）維持捲動位置
    function page:RefreshForm(tabChanged)
        if not ns.DB.BarTable(key) then return end
        local Sp = ns.Specs
        local sig = Sp.BarSignature(key)
        local shape = shapes[sig]
        if not shape then
            -- 錨定排在 Themed 前面：「版面」分頁的順序＝版面、錨定、淡出（淡出在 Themed 裡）
            local controls = Concat(Sp.Layout(key), Sp.Anchor(key), Sp.Themed("bar", key), Sp.Visibility())
            local byTab, ids = Sp.SplitTabs(controls)
            shape = { byTab = byTab, ids = ids, forms = {} }
            shapes[sig] = shape
        end
        -- 這個形狀沒有上次那個分頁（不會發生在現有的節上，保險）⇒ 回第一個
        local tab = shape.byTab[curTab] and curTab or shape.ids[1]
        if tab ~= curTab then curTab, tabChanged = tab, true end
        strip:SetTabs(shape.ids, tab)
        -- 子分頁（K）：每個子分頁一張表單，快取 key 是「分頁/子分頁」；換子分頁不算換分頁（捲動位置不動）
        local specs, hasSub = Sp.FilterSubTab(shape.byTab[tab], curSub)
        local fkey = hasSub and (tab .. "/" .. Sp.SubTabKey(curSub)) or tab
        local form = shape.forms[fkey]
        if not form then
            local ctx = Sp.MakeCtx({ mode = "bar", key = key }, OnApply)
            ctx.subTab = CopyTable(curSub)
            ctx.onSubTab = function(group, id)
                curSub[group] = id
                page:RefreshForm()
            end
            form = Sp.BuildForm(scroll.child, specs, ctx, FORM_W)
            shape.forms[fkey] = form
            allForms[#allForms + 1] = form
        end
        for _, f in ipairs(allForms) do f.content:SetShown(f == form) end
        -- 表單換了形狀（規則增刪、開關長出新列）：**維持原本的捲動位置**，只在第一次建這頁與換分頁時歸零。
        -- 換表單就跳回最上面的話，按一下「新增規則」整頁飛走、玩家還得拉回來找自己在哪
        local keep = (self.form and not tabChanged) and scroll:GetVerticalScroll() or 0
        if tabChanged or not self.form then scroll:SetVerticalScroll(0) end
        self.form = form
        scroll:SetContentHeight(form.height)
        if keep > 0 then
            local maxScroll = math.max(0, form.height - (scroll:GetHeight() or 0))
            scroll:SetVerticalScroll(math.min(keep, maxScroll))
        end
        form:Refresh()
    end

    function page:OnShowPage()
        if self.head and self.head.text then self.head.text:SetText(Options.PageTitle(key) or key) end
        self:RefreshForm()
        pv:Refresh()
    end

    return page
end

function TabBar.RefreshForm(key)
    local page = Options.GetPage(key)
    if page and page.form then page.form:Refresh() end
end

-- 四條檢視器的頁面（自訂群組由 Options.SyncBarPages 動態登記）
for _, key in ipairs({ "essential", "utility", "buffs", "buffbars" }) do
    Options.RegisterPage(key, Options.PageTitle(key), TabBar.Build)
end

-- 編輯模式拖完：錨定那一節可能變了（拖了就脫離錨定）。錨定視窗改了值（AnchorChanged）同一招：摘要列重讀、
-- 形狀變了（有／無錨定、錨定圖）換表單
local function RefreshMoved(key)
    local page = Options.GetPage(key)
    if page and page:IsVisible() and page.RefreshForm then page:RefreshForm() end
end
ns.RegisterCallback("BarMoved", "tabbar", RefreshMoved)
ns.RegisterCallback("AnchorChanged", "tabbar", RefreshMoved)
-- 暴雪那邊的清單變了（面板關掉、換天賦）：看得到的預覽重畫
ns.RegisterCallback("CatalogChanged", "tabbar", function() ns.Preview.RefreshAll() end)
ns.RegisterCallback("CatalogResumed", "tabbar", function() ns.Preview.RefreshAll() end)
