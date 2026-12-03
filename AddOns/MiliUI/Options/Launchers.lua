------------------------------------------------------------
-- 主設定視窗外側右緣的「小地圖圖示欄」
--
-- 把小地圖旁的插件圖示在這裡再列一次，玩家開著設定視窗就能直接點。所有分頁都看得到
-- （掛在主視窗 panel 底下，跟著它顯示／隱藏、一起被拖動）。
--
-- 來源是兩者聯集（同名去重）：
--   1. LibDBIcon-1.0 登記的按鈕：GetButtonList() ＋ GetMinimapButton(name).dataObject
--   2. LibDataBroker-1.1 裡標了 miliuiMinimapButton = true 的物件——套組自製插件的手刻小地圖鈕
--      （Libs/MiliUIMinimapButton）在 Apply 時順手登記的 launcher
--   3. 沒登記任何函式庫的手刻小地圖鈕（後備）：MiliUI_Minimap 的收納袋有收就問它要清單
--      （MiliUIMinimap_GetCollectedButtons），沒裝就自己掃 Minimap 底下名字帶 minimap 的 Button。
--      這種沒有 dataObject，替身轉發的是**原按鈕自己的 script**（OnClick，沒有就 OnMouseDown＋OnMouseUp；
--      OnEnter／OnLeave），self 傳原按鈕——它們的處理函式讀的是自己身上的狀態。
--      只讀它的圖示、只呼叫它的 script，一樣不搬、不藏、不寫欄位。原按鈕藏著（插件自己關掉）就不列。
--   其他沒有 LibDBIcon 登記的一般 LDB 物件不列（那些本來就不在小地圖上）。
-- 兩個函式庫都是別的插件帶進來的，可能都不存在：一律 silent 取，取不到就整條不顯示，
-- 每次主視窗顯示時再試一次（晚載入的插件才帶進來的也接得到）。
--
-- ⚠ 絕對不碰原本小地圖上的按鈕：不 reparent、不 Hide、不寫它們任何欄位，只讀 dataObject，
--   這裡畫的全是自己的替身按鈕。所以 MiliUI_Minimap 把按鈕永久搬進它的收納袋也不衝突——
--   dataObject 跟著函式庫走，不跟著按鈕的父層走。
--
-- 替身的行為照 LibDBIcon 自己的按鈕：
--   · 圖示：dataObject 的 icon／iconCoords／iconR/G/B（聽 LDB 的屬性變更即時更新）
--   · 滑過：OnTooltipShow(GameTooltip) 優先，否則 OnEnter(替身)／OnLeave(替身)，都沒有就顯示名稱。
--     傳進去的 frame 是替身——有些插件拿它當自己提示框的錨點，錨在替身上才是對的位置。
--   · 點擊：任何鍵原樣轉給 OnClick(替身, 鍵)；轉之前先讓主視窗退到後面（Options.YieldFront，
--     別家視窗多半在較低的 strata）。錯誤經 geterrorhandler 照常進 BugSack，不會中斷我們。
-- 排版：一欄直排、照顯示名排序；超過視窗高度就往右多開一欄。視窗太靠右放不下就改貼左緣。
-- 戰鬥：主視窗的戰鬥遮罩蓋不到視窗外面，所以進戰鬥自己藏、脫戰再出來（我們的框都不是受保護框）。
------------------------------------------------------------
local _, ns = ...

local W, P = ns.W, ns.P

local BTN, GAP, PAD, EDGE = 28, 2, 3, 2     -- 按鈕邊長、按鈕間距、欄內距、離主視窗的距離
local BG, BG_HOVER = { 0.115, 0.115, 0.115, 1 }, { 0.23, 0.23, 0.23, 1 }
local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local DEFAULT_COORDS = { 0, 1, 0, 1 }
local ICON_KEYS = { "icon", "iconCoords", "iconR", "iconG", "iconB" }
local REANCHOR_TICK = 0.25

local panel, bar
local dbi, ldb
local proxies, byName, entries = {}, {}, {}  -- 替身池、name -> 替身、這次要列的 { name, obj | frame, label }
local handle = {}                           -- CallbackHandler 的 self（我們自己的表）
local dirty, queued = true, false
local side                                  -- "right"｜"left"：貼在主視窗的哪一側

local function Call(fn, ...)
    return xpcall(fn, geterrorhandler(), ...)
end

------------------------------------------------------------
-- 資料來源
------------------------------------------------------------
local function DataObject(name)
    local obj
    if dbi and type(dbi.GetMinimapButton) == "function" then
        local ok, btn = pcall(dbi.GetMinimapButton, dbi, name)
        if ok and type(btn) == "table" then obj = btn.dataObject end
    end
    if not obj and ldb and type(ldb.GetDataObjectByName) == "function" then
        obj = ldb:GetDataObjectByName(name)
    end
    if type(obj) == "table" then return obj end
end

local function Label(name, obj)
    local l = obj and obj.label
    if type(l) == "string" and l ~= "" then return l end
    return name
end

-- 手刻按鈕（來源 3）。回傳 frame 陣列、找圖示的函式、取標籤的函式（後兩個可能是 nil）。
-- 沒裝收納袋時自己掃：名字帶 minimap 的具名 Button、寬 ≥ 18，暴雪自己的幾顆排除。
local SCAN_SKIP = {
    MinimapZoomIn = true, MinimapZoomOut = true, MinimapBackdrop = true, MinimapCluster = true,
    MiniMapMailFrame = true, MiniMapTracking = true, MinimapZoneTextButton = true,
    QueueStatusMinimapButton = true, ExpansionLandingPageMinimapButton = true,
}

local function HandMade()
    local api = _G.MiliUIMinimap_GetCollectedButtons
    if type(api) == "function" then
        local ok, list, findIcon, label = pcall(api)
        if ok and type(list) == "table" then return list, findIcon, label end
    end
    local list = {}
    if Minimap then
        for _, child in ipairs({ Minimap:GetChildren() }) do
            local name = child:GetName()
            if name and not SCAN_SKIP[name] and name:lower():find("minimap", 1, true)
                    and child:IsObjectType("Button") and (child:GetWidth() or 0) >= 18 then
                list[#list + 1] = child
            end
        end
    end
    return list
end

local function FrameLabel(name)
    return (name:gsub("_?MinimapButton$", ""):gsub("_?MinimapIcon.*$", ""):gsub("_?MinimapFrame$", ""))
end

local function Collect()
    wipe(entries)
    local seen = {}
    local function Add(name, obj)
        if type(name) ~= "string" or seen[name] or type(obj) ~= "table" then return end
        seen[name] = true
        entries[#entries + 1] = { name = name, obj = obj, label = Label(name, obj) }
    end
    if dbi and type(dbi.GetButtonList) == "function" then
        local ok, list = pcall(dbi.GetButtonList, dbi)
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do Add(name, DataObject(name)) end
        end
    end
    if ldb and type(ldb.DataObjectIterator) == "function" then
        for name, obj in ldb:DataObjectIterator() do
            if obj.miliuiMinimapButton == true then Add(name, obj) end
        end
    end
    -- 手刻按鈕：名字已經列過的（自製插件登記的 launcher 跟按鈕同名）與 LibDBIcon 自己的框跳過
    local list, findIcon, labelOf = HandMade()
    for _, f in ipairs(list) do
        local name = f.GetName and f:GetName()
        if name and not seen[name] and not name:match("^LibDBIcon") and not f.dataObject and f:IsShown() then
            seen[name] = true
            local label
            if type(labelOf) == "function" then
                local ok, l = pcall(labelOf, f)
                if ok and type(l) == "string" and l ~= "" then label = l end
            end
            entries[#entries + 1] = { name = name, frame = f, findIcon = findIcon, label = label or FrameLabel(name) }
        end
    end
    table.sort(entries, function(a, b)
        local la, lb = a.label:lower(), b.label:lower()
        if la ~= lb then return la < lb end
        return a.name < b.name
    end)
end

------------------------------------------------------------
-- 替身按鈕
------------------------------------------------------------
-- 手刻按鈕的圖示：抄原按鈕那張貼圖的圖（atlas 或檔案）、座標與顏色。找不到就問號。
local function FrameIconTexture(p)
    local f = p.frame
    if type(p.findIcon) == "function" then
        local ok, tex = pcall(p.findIcon, f)
        if ok and tex then return tex end
        return nil
    end
    local tex = f.icon or f.Icon
    if type(tex) == "table" and tex.GetTexture then return tex end
    tex = f.GetNormalTexture and f:GetNormalTexture()
    if tex and tex:GetTexture() then return tex end
end

local function PaintFrameIcon(p)
    local tex = FrameIconTexture(p)
    local atlas = tex and tex.GetAtlas and tex:GetAtlas()
    if atlas and atlas ~= "" then
        p.icon:SetAtlas(atlas)
    else
        p.icon:SetTexture(tex and tex:GetTexture() or QMARK)
        if tex then
            p.icon:SetTexCoord(tex:GetTexCoord())
        else
            p.icon:SetTexCoord(0, 1, 0, 1)
        end
    end
    if tex then
        p.icon:SetVertexColor(tex:GetVertexColor())
    else
        p.icon:SetVertexColor(1, 1, 1, 1)
    end
end

local function PaintIcon(p)
    if p.frame then
        if not pcall(PaintFrameIcon, p) then
            p.icon:SetTexture(QMARK)
            p.icon:SetTexCoord(0, 1, 0, 1)
            p.icon:SetVertexColor(1, 1, 1, 1)
        end
        return
    end
    local o = p.obj
    if not o then return end
    p.icon:SetTexture(o.icon or QMARK)
    local c = type(o.iconCoords) == "table" and o.iconCoords or DEFAULT_COORDS
    p.icon:SetTexCoord(c[1] or 0, c[2] or 1, c[3] or 0, c[4] or 1)
    p.icon:SetVertexColor(tonumber(o.iconR) or 1, tonumber(o.iconG) or 1, tonumber(o.iconB) or 1)
end

-- 提示框放在圖示欄外側，不蓋到主視窗
local function TipPoint(p)
    if side == "left" then return "TOPRIGHT", p, "TOPLEFT", -4, 0 end
    return "TOPLEFT", p, "TOPRIGHT", 4, 0
end

local function OnEnter(self)
    self:SetBackdropColor(unpack(BG_HOVER))
    self:SetBackdropBorderColor(W.Accent(1))
    local f = self.frame
    if f then
        -- 原按鈕自己的 OnEnter 會把提示框掛在原按鈕上（它可能在收納袋裡、甚至看不到）：
        -- 叫完之後把提示框拉到替身旁邊
        local fn = f:GetScript("OnEnter")
        if fn then Call(fn, f, false) end
        if GameTooltip:IsShown() and GameTooltip:GetOwner() == f then
            GameTooltip:SetAnchorType("ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint(TipPoint(self))
        elseif not GameTooltip:IsShown() then
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint(TipPoint(self))
            GameTooltip:SetText(self.label or self.name or "", 1, 1, 1)
            GameTooltip:Show()
        end
        return
    end
    local o = self.obj
    if not o then return end
    if type(o.OnTooltipShow) == "function" then
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint(TipPoint(self))
        Call(o.OnTooltipShow, GameTooltip)
        GameTooltip:Show()
    elseif type(o.OnEnter) == "function" then
        Call(o.OnEnter, self)
    else
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint(TipPoint(self))
        GameTooltip:SetText(self.label or self.name or "", 1, 1, 1)
        GameTooltip:Show()
    end
end

local function OnLeave(self)
    self:SetBackdropColor(unpack(BG))
    self:SetBackdropBorderColor(0, 0, 0, 1)
    local f = self.frame
    if f then
        local fn = f:GetScript("OnLeave")
        if fn then Call(fn, f, false) end
        local owner = GameTooltip:GetOwner()
        if owner == f or owner == self then GameTooltip:Hide() end
        return
    end
    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    local o = self.obj
    if o and type(o.OnLeave) == "function" then Call(o.OnLeave, self) end
end

local function OnClick(self, button)
    local f = self.frame
    if f then
        local owner = GameTooltip:GetOwner()
        if owner == f or owner == self then GameTooltip:Hide() end
        ns.Options.YieldFront()
        -- 有 OnClick 就走它；有些手刻按鈕為了自己判斷拖曳，把點擊寫在 OnMouseDown／OnMouseUp
        local click = f:GetScript("OnClick")
        if click then
            Call(click, f, button, false)
        else
            local down, up = f:GetScript("OnMouseDown"), f:GetScript("OnMouseUp")
            if down then Call(down, f, button) end
            if up then Call(up, f, button, true) end
        end
        return
    end
    local o = self.obj
    if not o or type(o.OnClick) ~= "function" then return end
    if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    ns.Options.YieldFront()
    Call(o.OnClick, self, button)
end

local function CreateProxy()
    local b = CreateFrame("Button", nil, bar, "BackdropTemplate")
    P.Size(b, BTN, BTN)
    W.Stylize(b, BG)
    b:RegisterForClicks("AnyUp")
    local inset = P.Scale(3)
    b.icon = P.NoSnap(b:CreateTexture(nil, "ARTWORK"))
    b.icon:SetPoint("TOPLEFT", inset, -inset)
    b.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    b:SetScript("OnClick", OnClick)
    return b
end

------------------------------------------------------------
-- 排版與顯示
------------------------------------------------------------
local function UpdateVisibility()
    if not bar then return end
    bar:SetShown(#entries > 0 and not InCombatLockdown())
end

-- 預設貼右緣；右邊放不下（視窗拖到螢幕右側）就改貼左緣
local function Reanchor()
    local want = "right"
    local right, uiRight, w = panel:GetRight(), UIParent:GetRight(), bar:GetWidth()
    if right and uiRight and w and right + EDGE + w > uiRight then want = "left" end
    if want == side then return end
    side = want
    bar:ClearAllPoints()
    if side == "left" then
        bar:SetPoint("TOPRIGHT", panel, "TOPLEFT", -P.Scale(EDGE), 0)
    else
        bar:SetPoint("TOPLEFT", panel, "TOPRIGHT", P.Scale(EDGE), 0)
    end
end

local function Layout()
    dirty = false
    Collect()
    wipe(byName)
    local n = #entries
    local s, g, pad = P.Scale(BTN), P.Scale(GAP), P.Scale(PAD)
    local perCol = math.max(1, math.floor((panel:GetHeight() - 2 * pad + g) / (s + g)))
    for i, e in ipairs(entries) do
        local p = proxies[i]
        if not p then
            p = CreateProxy()
            proxies[i] = p
        end
        p.name, p.label, p.obj = e.name, e.label, e.obj
        p.frame, p.findIcon = e.frame, e.findIcon
        p.dataObject = e.obj        -- 照 LibDBIcon 按鈕的欄位名：有些插件的 OnEnter 會讀 self.dataObject
        byName[e.name] = p
        local col, row = math.floor((i - 1) / perCol), (i - 1) % perCol
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", bar, "TOPLEFT", pad + col * (s + g), -(pad + row * (s + g)))
        PaintIcon(p)
        p:Show()
    end
    for i = n + 1, #proxies do
        local p = proxies[i]
        p:Hide()
        p.name, p.label, p.obj, p.dataObject, p.frame, p.findIcon = nil, nil, nil, nil, nil, nil
    end
    if n > 0 then
        local cols, rows = math.ceil(n / perCol), math.min(n, perCol)
        bar:SetSize(2 * pad + cols * s + (cols - 1) * g, 2 * pad + rows * s + (rows - 1) * g)
        side = nil
        Reanchor()
    end
    UpdateVisibility()
end

-- 晚登記的圖示：主視窗開著就下一幀重排（同一幀可能連來好幾個），沒開就等下次顯示
local function MarkDirty()
    dirty = true
    if queued or not (panel and panel:IsShown()) then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        if dirty and panel:IsShown() then Layout() end
    end)
end

local function OnIconAttr(_, name)
    local p = byName[name]
    if p and p.obj then PaintIcon(p) end
end

-- 函式庫是別的插件帶進來的：沒找到就每次顯示時再找一次，找到就把 callback 掛上（各掛一次）
local function FindLibs()
    local stub = _G.LibStub
    if type(stub) ~= "table" or type(stub.GetLibrary) ~= "function" then return end
    if not dbi then
        dbi = stub:GetLibrary("LibDBIcon-1.0", true)
        if dbi and type(dbi.RegisterCallback) == "function" then
            dbi.RegisterCallback(handle, "LibDBIcon_IconCreated", MarkDirty)
            dirty = true
        end
    end
    if not ldb then
        ldb = stub:GetLibrary("LibDataBroker-1.1", true)
        if ldb and type(ldb.RegisterCallback) == "function" then
            for _, key in ipairs(ICON_KEYS) do
                ldb.RegisterCallback(handle, "LibDataBroker_AttributeChanged__" .. key, OnIconAttr)
            end
            ldb.RegisterCallback(handle, "LibDataBroker_DataObjectCreated", function(_, _, obj)
                if type(obj) == "table" and obj.miliuiMinimapButton == true then MarkDirty() end
            end)
            dirty = true
        end
    end
end

-- 每次開窗都重排：手刻按鈕沒有「新增／顯示狀態變了」的通知可聽，重收一次很便宜（十來顆）
local function OnPanelShow()
    FindLibs()
    Layout()
end

local function Init()
    if bar then return end
    panel = ns.Options.panel
    if not panel then return end

    -- 樣式照主視窗：W.CreateFrame 的預設底＋職業色 0.8 的 1px 邊（Options/Panel.lua 的 CreatePanel）
    bar = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    W.Stylize(bar)
    bar:SetBackdropBorderColor(W.Accent(0.8))
    bar:EnableMouse(true)
    bar:Hide()

    -- 主視窗被拖到右側時換邊：只在圖示欄看得到時跑（OnUpdate 隨框隱藏停派送）
    local acc = 0
    bar:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < REANCHOR_TICK then return end
        acc = 0
        Reanchor()
    end)

    -- 主視窗每次顯示（含被暴雪面板收掉又叫回來那條路）：圖示欄本身可能是藏著的，
    -- 收不到 OnShow，所以另外放一顆永遠跟著主視窗顯示的空框當探針
    local probe = CreateFrame("Frame", nil, panel)
    probe:SetSize(1, 1)
    probe:SetPoint("TOPLEFT")
    probe:SetScript("OnShow", OnPanelShow)

    local ev = CreateFrame("Frame", nil, probe)
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            bar:Hide()
        else
            UpdateVisibility()
        end
    end)

    OnPanelShow()   -- 第一次是在主視窗已經開著的時候才建，探針的 OnShow 不會來
end

-- 主視窗是第一次開窗才建的；第一次切分頁時它一定已經在了
ns.RegisterCallback("ShowOptionsTab", "launchers", function()
    Init()
end)
