------------------------------------------------------------
-- 「快速設定」分頁：主設定視窗的第一頁（預設頁），ESC 選單「米利UI設定」按鈕左鍵直達
--
-- 由左到右三區：
--   左：分組標籤（第一顆「全部」，分組＝各插件 TOC 的 Category（-語系））
--   中：搜尋框 ＋ 兩欄精簡列（圖示、標題、滑動開關）＋ 底部篩選列
--       （「已啟用 N」「未啟用 N」兩個勾選、「全部啟用」「全部停用」）
--   右：詳情欄（擷圖、標題、分類、版本、狀態、CPU／記憶體、完整說明、「開啟設定」）
--
-- 點列＝選取（右邊詳情換成它）；點列右側的開關＝切換啟用。兩個點擊區分開：
-- 開關是列的子按鈕，點它不會改選取。列是池化重用的（frame 刪不掉），
-- 換分組／搜尋／篩選都只是重填。
--
-- 搜尋：打字即時過濾、不分大小寫，比對顯示標題、完整標題、說明、所有資料夾名。
-- 搜尋字非空時跨全部分組（無視左邊選的那一組），清空就回到選的分組；點左邊的分組會清掉搜尋。
-- 篩選勾選與它們的數字看的是「目前實際的啟用狀態」，不看待套用的變更——
-- 不然按一下開關，那一列就會從游標底下消失。
--
-- 資料全部是被動的，這裡沒有任何清單要維護：
--   · 收錄＝全部已安裝的插件（Info.CollectVisible，資料層在 Options/Tab_Addons.lua：名冊條目＋沒列名冊的
--     自動條目）。停用中的也列，整列壓暗——不列的話關掉之後就沒地方開回來。
--   · 擷圖＝Media\Shots\<key>.png（2:1），沒有就露出底下的佔位層（插件圖示放大）
--   · 標題／說明＝TOC 的 Title／Notes（名冊的 desc 優先）
-- 開設定的路由是 ns.AddonInfo.OpenSettings。
--
-- 開關是批次的（Info.SetDesired／GetDesired）：按開關只是記下來（列的左緣多一條橘線），
-- 底部浮出「N 項變更待套用」列，按「套用並重載介面」才一次生效。套用範圍可選
-- 「全部角色」（預設）或「只有這個角色」；範圍不存檔，每次開頁回到全部角色。
--
-- 視窗外側右緣那一條小地圖圖示欄是 Options/Launchers.lua，跟這一頁無關（所有分頁都有）。
-- 戰鬥中由主視窗的戰鬥遮罩整頁蓋住（Options/Panel.lua），這裡不用自己擋。
------------------------------------------------------------
local _, ns = ...

local W, P = ns.W, ns.P
local Info = ns.AddonInfo

-- 版面常數收在一張表裡：這支檔的 local 已經不少（上限 200）
local C = {
    TOP_Y     = -46,        -- 三區的上緣（上面是分頁標題）
    PAD       = 12,         -- 左右外距
    GUTTER    = 6,          -- 區與區之間
    TAB_W     = 140,        -- 標籤欄（含捲軸讓出的 20，列實際寬 120）
    TAB_H     = 26,
    DETAIL_W  = 196,        -- 右邊詳情欄
    SEARCH_H  = 22,
    ROW_H     = 28,
    ROW_GAP   = 2,
    FILTER_H  = 24,         -- 中間底部的篩選列
    BAR_H     = 34,         -- 最底下的套用列（有待套用變更才出現）
    SW_W      = 28,         -- 滑動開關（直角：外框＋一塊會左右移的滑塊）
    SW_H      = 14,
    SW_HIT_W  = 44,         -- 開關的點擊區比看得到的開關寬，好點
    TEXT_PAD  = 7,
    DESC_PAD  = 10,         -- 詳情欄內距
    FOOT_H    = 34,         -- 詳情欄底部按鈕區（按鈕 24 ＋上下留白）
    NOTE_H    = 18,         -- 按鈕上方的一行灰字說明
    WHEEL     = 30,         -- 說明捲動一格
    USE_TICK  = 2,          -- CPU 數字的重讀間隔（秒）；記憶體只在開頁時量一次
    WARN_MS   = 0.3,        -- CPU 上色門檻（ms/幀），跟效能監控分頁同一組
    HEAVY_MS  = 1.0,
    OFF_ALPHA = 0.4,        -- 停用列的圖與字
    SEL_K     = 0.28,       -- 選中列的底：職業色往深底混的比例（miliui-color-states）
    BASE      = 0.07,
    SHOTS     = "Interface\\AddOns\\MiliUI\\Media\\Shots\\",
    QMARK     = "Interface\\Icons\\INV_Misc_QuestionMark",
    ALL       = "\001all",  -- 「全部」標籤的鍵；不會跟任何 TOC 分類撞名
}
C.MID_X = C.PAD + C.TAB_W + C.GUTTER
C.MID_W = ns.Options.PANEL_W - C.PAD - C.DETAIL_W - C.GUTTER - C.MID_X
-- 兩欄：扣掉捲軸讓出的 20 與欄距
C.COL_W = math.floor((C.MID_W - 20 - C.ROW_GAP) / 2)

local ROW_BG, ROW_BG_HOVER = { 0.115, 0.115, 0.115, 1 }, { 0.17, 0.17, 0.17, 1 }

local tab, tabList, listScroll, listEmpty
local filterRow, cbOn, cbOff
local searchBox
local ui = {}                   -- 套用列的元件：text / apply / discard / scope / scopeLabel
local D = {}                    -- 詳情欄的元件
local rows = {}                 -- 列池
local groups = {}               -- { { key =, label =, entries = {} }, ... }，第一筆是「全部」
local hay = {}                  -- entry -> 搜尋用的小寫字串（Rebuild 時重算）
local visible = {}              -- 目前畫在清單上的條目（照順序）
local state = {
    group = C.ALL,              -- 左邊選的分組
    query = "",                 -- 搜尋字（已轉小寫、去頭尾空白）
    sel = nil,                  -- 選取的條目 key
    showOn = true, showOff = true,
    perChar = false,            -- 套用範圍：只有這個角色
}

------------------------------------------------------------
-- 文字整理
------------------------------------------------------------
-- 列上的標題：剝掉色碼、開頭的「[標籤]」與「米利的／MiliUI」前綴。
-- 標籤那一段就是分組，左邊已經有了；前綴在這扇叫「米利UI設定」的視窗裡是雜訊。
local function CardTitle(entry)
    local s = Info.StripCodes(Info.EntryTitle(entry))
    s = s:gsub("^%s*%[.-%]%s*", "")
    s = s:gsub("^MiliUI[%s_]*", ""):gsub("^米利UI%s*", ""):gsub("^米利的", "")
    if s == "" then s = entry.folders[1] end
    return s
end

local function EntryDesc(entry)
    return entry.desc or Info.EntryMeta(entry, "Notes")
end

-- 這一筆能不能開設定。locked 的（套組本體）設定就在這扇視窗的其他分頁，不算。
local function HasEntry(entry)
    return (entry.menuKey or entry.slash or entry.category or entry.settings) and not entry.locked
end

local function FmtMem(kb)
    local mb = kb / 1024
    if mb >= 100 then return ("%.0f MB"):format(mb) end
    if mb >= 10 then return ("%.1f MB"):format(mb) end
    return ("%.2f MB"):format(mb)
end

-- 畫面上的開關狀態（有待套用的變更就看變更後的）、有沒有待套用的變更
local function ShownState(entry)
    local on = Info.EntryEnabled(entry)
    local want = Info.GetDesired(entry)
    -- 不能寫 want ~= nil and want or on：want 是 false 時會 fall through
    if want ~= nil then on = want end
    return on, want ~= nil
end

------------------------------------------------------------
-- 名冊 → 分組
------------------------------------------------------------
local function Rebuild()
    wipe(groups)
    wipe(hay)
    local all = { key = C.ALL, label = "全部", entries = {} }
    local byCat, order = {}, {}

    for _, e in ipairs(Info.CollectVisible()) do
        local cat = Info.EntryCategory(e)
        local g = byCat[cat]
        if not g then
            g = { key = cat, label = cat, entries = {} }
            byCat[cat] = g
            order[#order + 1] = cat
        end
        g.entries[#g.entries + 1] = e

        -- 搜尋字串：顯示標題＋完整標題＋說明＋全部資料夾名，一次轉小寫
        local parts = { CardTitle(e), Info.StripCodes(Info.EntryTitle(e)), EntryDesc(e) or "" }
        for _, f in ipairs(e.folders) do parts[#parts + 1] = f end
        hay[e] = table.concat(parts, "\n"):lower()
    end

    -- 排序：分組照名稱、組內照剝掉色碼的標題。
    -- 「全部」就是各組照順序接起來，同組的插件才會排在一起。
    table.sort(order)
    groups[1] = all
    for _, cat in ipairs(order) do
        local g = byCat[cat]
        table.sort(g.entries, function(a, b)
            return Info.StripCodes(Info.EntryTitle(a)) < Info.StripCodes(Info.EntryTitle(b))
        end)
        groups[#groups + 1] = g
        for _, e in ipairs(g.entries) do all.entries[#all.entries + 1] = e end
    end

    -- 上次選的那一組不見了（插件被移除）就退回「全部」
    local found
    for _, g in ipairs(groups) do
        if g.key == state.group then found = true break end
    end
    if not found then state.group = C.ALL end
end

local function CurrentGroup()
    for _, g in ipairs(groups) do
        if g.key == state.group then return g end
    end
    return groups[1]
end

-- 填 visible，回傳範圍內（分組或搜尋結果）已啟用、未啟用、符合搜尋的數量。
-- 篩選看實際的啟用狀態（不看待套用），理由見檔頭。
local function CollectList()
    wipe(visible)
    local q = state.query
    local base = (q ~= "") and groups[1].entries or CurrentGroup().entries
    local nOn, nOff, nMatch = 0, 0, 0
    for _, e in ipairs(base) do
        if q == "" or (hay[e] and hay[e]:find(q, 1, true)) then
            nMatch = nMatch + 1
            local en = Info.EntryEnabled(e)
            if en then nOn = nOn + 1 else nOff = nOff + 1 end
            if (en and state.showOn) or (not en and state.showOff) then
                visible[#visible + 1] = e
            end
        end
    end
    return nOn, nOff, nMatch
end

------------------------------------------------------------
-- 滑動開關（直角）：開＝職業色框與滑塊、滑塊靠右；關＝黑框灰滑塊、靠左
------------------------------------------------------------
local function PaintSwitch(sw, on, locked, hover)
    local r, g, b = W.Accent()
    sw.thumb:ClearAllPoints()
    if on then
        sw:SetBackdropColor(r * 0.3, g * 0.3, b * 0.3, 1)
        if hover then
            sw:SetBackdropBorderColor(r, g, b, 1)
        else
            sw:SetBackdropBorderColor(r * 0.6, g * 0.6, b * 0.6, 1)
        end
        sw.thumb:SetColorTexture(r, g, b, 1)
        sw.thumb:SetPoint("TOPRIGHT", -sw.inset, -sw.inset)
        sw.thumb:SetPoint("BOTTOMRIGHT", -sw.inset, sw.inset)
    else
        sw:SetBackdropColor(0.17, 0.17, 0.17, 1)
        if hover then
            sw:SetBackdropBorderColor(r * 0.6, g * 0.6, b * 0.6, 1)
        else
            sw:SetBackdropBorderColor(0, 0, 0, 1)
        end
        sw.thumb:SetColorTexture(0.45, 0.45, 0.45, 1)
        sw.thumb:SetPoint("TOPLEFT", sw.inset, -sw.inset)
        sw.thumb:SetPoint("BOTTOMLEFT", sw.inset, sw.inset)
    end
    sw:SetAlpha(locked and 0.4 or 1)
end

------------------------------------------------------------
-- 列
------------------------------------------------------------
local UpdateApplyBar, RefreshDetail, RefreshList

-- 列的三態（miliui-color-states）：
--   閒置＝中性底、黑邊；滑過＝底亮一階、邊職業色半亮；選中＝職業色往深底混出的不透明底＋職業色全亮邊
-- 子框會搶走滑鼠焦點（wow-child-frame-steals-mouse-focus）：滑過一律用 IsMouseOver 幾何判定，
-- 游標停在開關上時列本體不算滑過——那時候點下去是切換、不是選取。
local function PaintRow(row)
    local entry = row.entry
    if not entry then return end
    local sel = entry.key == state.sel
    local hover = row:IsMouseOver() and not row.hit:IsMouseOver()
    if sel then
        local r, g, b = W.Accent()
        local k = C.SEL_K
        local rest = C.BASE * (1 - k)
        if hover then k = k + 0.06 end
        row:SetBackdropColor(r * k + rest, g * k + rest, b * k + rest, 1)
        row:SetBackdropBorderColor(r, g, b, 1)
    elseif hover then
        row:SetBackdropColor(unpack(ROW_BG_HOVER))
        row:SetBackdropBorderColor(W.Accent(0.55))
    else
        row:SetBackdropColor(unpack(ROW_BG))
        row:SetBackdropBorderColor(0, 0, 0, 1)
    end
end

local function PaintRowState(row)
    local entry = row.entry
    if not entry then return end
    local on, changed = ShownState(entry)
    local a = on and 1 or C.OFF_ALPHA
    row.icon:SetDesaturated(not on)
    row.icon:SetAlpha(a)
    row.title:SetAlpha(a)
    row.pend:SetShown(changed)
    PaintSwitch(row.sw, on, entry.locked, row.hit:IsMouseOver())
    PaintRow(row)
end

local function RepaintRows()
    for _, row in ipairs(rows) do
        if row.entry and row:IsShown() then PaintRowState(row) end
    end
end

local function Select(key)
    if state.sel == key then return end
    state.sel = key
    for _, row in ipairs(rows) do
        if row.entry and row:IsShown() then PaintRow(row) end
    end
    RefreshDetail()
end

-- ⚠ 列會回收：script 一律讀 row.entry，不把資料抓進 closure
local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    P.Size(row, C.COL_W, C.ROW_H)
    W.Stylize(row, ROW_BG)
    row:RegisterForClicks("LeftButtonUp")

    -- 有待套用的變更：左緣一條橘線（跟「N 項變更待套用」同色；選中與滑過用的是邊框，不搶同一個訊號）
    row.pend = P.NoSnap(row:CreateTexture(nil, "OVERLAY", nil, 2))
    row.pend:SetColorTexture(1, 0.6, 0, 1)
    row.pend:SetPoint("TOPLEFT", 0, 0)
    row.pend:SetPoint("BOTTOMLEFT", 0, 0)
    row.pend:SetWidth(P.Scale(3))
    row.pend:Hide()

    row.icon = P.NoSnap(row:CreateTexture(nil, "ARTWORK"))
    P.Size(row.icon, 16, 16)
    row.icon:SetPoint("LEFT", C.TEXT_PAD, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- 開關：點擊區（透明按鈕，整列高、比開關寬）裡面放看得到的開關
    local hit = CreateFrame("Button", nil, row)
    hit:SetPoint("TOPRIGHT", 0, 0)
    hit:SetPoint("BOTTOMRIGHT", 0, 0)
    hit:SetWidth(P.Scale(C.SW_HIT_W))
    hit:RegisterForClicks("LeftButtonUp")
    row.hit = hit

    local sw = CreateFrame("Frame", nil, hit, "BackdropTemplate")
    P.Size(sw, C.SW_W, C.SW_H)
    sw:SetPoint("RIGHT", -C.TEXT_PAD, 0)
    W.Stylize(sw, { 0.17, 0.17, 0.17, 1 })
    sw.inset = P.Pixel(2, sw)           -- 1px 框＋1px 空隙
    sw.thumb = P.NoSnap(sw:CreateTexture(nil, "ARTWORK"))
    sw.thumb:SetWidth(P.Scale(C.SW_W / 2 - 2))
    row.sw = sw

    row.title = row:CreateFontString(nil, "OVERLAY")
    row.title:SetFontObject(W.fontNormal)
    row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.title:SetPoint("RIGHT", hit, "LEFT", 0, 0)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)

    row:SetScript("OnClick", function(self)
        if self.entry then Select(self.entry.key) end
    end)
    row:SetScript("OnEnter", PaintRow)
    row:SetScript("OnLeave", PaintRow)

    hit:SetScript("OnClick", function()
        local entry = row.entry
        if not entry or entry.locked then return end
        Info.SetDesired(entry, not (ShownState(entry)))
        PaintRowState(row)
        UpdateApplyBar()
        if entry.key == state.sel then RefreshDetail() end
    end)
    hit:SetScript("OnEnter", function(self)
        PaintRowState(row)
        if row.entry and row.entry.locked then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("套組本體無法停用", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    hit:SetScript("OnLeave", function(self)
        PaintRowState(row)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    return row
end

local function FillRow(row, entry)
    row.entry = entry
    row.icon:SetTexture(Info.EntryMeta(entry, "IconTexture") or C.QMARK)
    row.title:SetText(CardTitle(entry))
    PaintRowState(row)
end

------------------------------------------------------------
-- 清單（兩欄）
------------------------------------------------------------
local function SetCheckLabel(cb, text)
    cb.label:SetText(text)
    cb:SetHitRectInsets(0, -(cb.label:GetStringWidth() + 8), 0, 0)
end

function RefreshList()
    if not tab then return end
    local nOn, nOff, nMatch = CollectList()

    -- 尺寸與位移用同一個換算後的值累加，列之間才不會依縮放露縫或疊到
    local cw, rh, gap = P.Scale(C.COL_W), P.Scale(C.ROW_H), P.Scale(C.ROW_GAP)
    local parent = listScroll.child
    for i, entry in ipairs(visible) do
        local row = rows[i]
        if not row then
            row = CreateRow(parent)
            rows[i] = row
        end
        local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", col * (cw + gap), -line * (rh + gap))
        row:Show()
        FillRow(row, entry)
    end
    for i = #visible + 1, #rows do
        rows[i]:Hide()
        rows[i].entry = nil
    end
    local lines = math.ceil(#visible / 2)
    listScroll:SetContentHeight(math.max(1, lines * (rh + gap)))
    listScroll:SetVerticalScroll(0)

    SetCheckLabel(cbOn, ("已啟用 %d"):format(nOn))
    SetCheckLabel(cbOff, ("未啟用 %d"):format(nOff))

    if #visible == 0 then
        if state.query ~= "" and nMatch == 0 then
            listEmpty:SetText("|cff888888找不到符合的插件|r")
        elseif nMatch > 0 then
            listEmpty:SetText("|cff888888沒有符合篩選的插件|r")
        else
            listEmpty:SetText("|cff888888這一組目前沒有插件|r")
        end
        listEmpty:Show()
    else
        listEmpty:Hide()
    end

    -- 原選取不在清單裡（換組、搜尋、篩選掉了）就選第一列；清單空的就沒有選取
    local keep
    for _, e in ipairs(visible) do
        if e.key == state.sel then keep = true break end
    end
    if not keep then state.sel = visible[1] and visible[1].key or nil end
    for _, row in ipairs(rows) do
        if row.entry and row:IsShown() then PaintRow(row) end
    end
    RefreshDetail()
end

------------------------------------------------------------
-- 詳情欄
------------------------------------------------------------
local function SelectedEntry()
    if not state.sel then return nil end
    for _, e in ipairs(visible) do
        if e.key == state.sel then return e end
    end
end

-- 用量：「CPU 0.7%」（佔整個遊戲一幀的比例，近期平均）與記憶體。
-- 沒在跑的（停用、還沒載入）顯示「—」。CPU 偏高照 ms/幀 的門檻上色（橘／紅），其餘灰字。
local function UsageText(entry)
    local running = Info.EntryEnabled(entry) and C_AddOns.IsAddOnLoaded(entry.folders[1])
    local ms, pct
    if running then ms, pct = Info.EntryCPU(entry) end
    local cpu
    if ms then
        local color = (ms >= C.HEAVY_MS and "|cffff5555") or (ms >= C.WARN_MS and "|cffff9900") or "|cffd0d0d0"
        if pct then
            cpu = ("%s%.1f%%|r  |cff8c8c8c(%.2f ms/幀)|r"):format(color, pct, ms)
        else
            cpu = ("%s%.2f ms/幀|r"):format(color, ms)
        end
    else
        cpu = "|cff5a5a5a—|r"
    end
    local kb = running and Info.EntryMemKB(entry) or nil
    local mem = kb and ("|cffd0d0d0" .. FmtMem(kb) .. "|r") or "|cff5a5a5a—|r"
    return cpu, mem
end

local function MetaLine(label, value)
    return "|cff8c8c8c" .. label .. "|r  " .. value
end

local function PaintMeta(entry)
    local on, changed = ShownState(entry)
    local stateText
    if entry.locked then
        stateText = "|cffd0d0d0已啟用（無法停用）|r"
    elseif changed then
        stateText = on and "|cffff9900待套用：啟用|r" or "|cffff9900待套用：停用|r"
    elseif on then
        stateText = "|cffd0d0d0已啟用|r"
    else
        stateText = "|cff8c8c8c已停用|r"
    end
    local cpu, mem = UsageText(entry)
    local lines = {
        MetaLine("分類", "|cffd0d0d0" .. Info.EntryCategory(entry) .. "|r"),
        MetaLine("版本", "|cffd0d0d0" .. (Info.EntryMeta(entry, "Version") or "—") .. "|r"),
        MetaLine("狀態", stateText),
        MetaLine("CPU", cpu),
        MetaLine("記憶體", mem),
    }
    if #entry.folders > 1 then
        lines[#lines + 1] = MetaLine("開關", ("|cffd0d0d0連同 %d 個資料夾一起開關|r"):format(#entry.folders))
    end
    D.meta:SetText(table.concat(lines, "\n"))
end

-- 說明區的捲動指示：共用層的捲軸要讓出 20px，詳情欄只有 196 寬，
-- 所以這裡自己畫一條細的位置指示，捲動靠滾輪。內容放得下就不出現。
local function UpdateDescThumb()
    local sf = D.scroll
    local range = sf:GetVerticalScrollRange() or 0
    local viewH = sf:GetHeight() or 0
    if range < 1 or viewH <= 0 then
        D.thumb:Hide()
        return
    end
    local thumbH = math.max(12, viewH * viewH / (viewH + range))
    local y = (viewH - thumbH) * (sf:GetVerticalScroll() / range)
    D.thumb:ClearAllPoints()
    D.thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, -y)
    D.thumb:SetHeight(thumbH)
    D.thumb:Show()
end

function RefreshDetail()
    if not D.frame then return end
    local entry = SelectedEntry()
    D.entry = entry
    D.body:SetShown(entry ~= nil)
    D.empty:SetShown(entry == nil)
    if not entry then return end

    local icon = Info.EntryMeta(entry, "IconTexture") or C.QMARK
    local on = ShownState(entry)
    D.phIcon:SetTexture(icon)
    D.phIcon:SetDesaturated(not on)
    D.shot:SetTexture(nil)
    D.shot:SetTexture(C.SHOTS .. entry.key .. ".png")
    D.shot:SetDesaturated(not on)
    D.shot:SetAlpha(on and 1 or C.OFF_ALPHA)
    D.phIcon:SetAlpha(on and 1 or C.OFF_ALPHA)

    D.title:SetText(CardTitle(entry))
    PaintMeta(entry)

    -- 完整說明：原樣交給 FontString（|n 換行與色碼它自己會處理），整段可捲
    local desc = EntryDesc(entry)
    if not desc or desc == "" then desc = "|cff5a5a5a沒有說明|r" end
    D.desc:SetText(desc)
    D.descChild:SetHeight(math.max(1, (D.desc:GetStringHeight() or 0) + 4))
    D.scroll:SetVerticalScroll(0)

    -- 底部：能開設定＝primary「開啟設定」；停用中（含待套用）＝按鈕停用＋上方一行灰字；
    -- 沒有設定入口＝灰字「無設定介面」（名冊有給 noUI 就講去哪裡開）；套組本體＝設定就在這扇視窗
    local canOpen = HasEntry(entry) and true or false
    local ready = canOpen and on and Info.EntryEnabled(entry)
    local note
    D.openBtn:SetShown(canOpen)
    D.noUI:SetShown(not canOpen)
    if entry.locked then
        D.noUI:SetText("設定就在這個視窗的其他分頁")
    elseif not canOpen then
        D.noUI:SetText(entry.noUI or "無設定介面")
    else
        D.openBtn:SetEnabled(ready and true or false)
        if not ready then note = "啟用並重載介面後才能開啟設定" end
    end
    D.note:SetText(note or "")
    D.note:SetShown(note ~= nil)
    D.scroll:SetPoint("BOTTOMRIGHT", D.body, "BOTTOMRIGHT", -C.DESC_PAD,
        C.FOOT_H + (note and C.NOTE_H or 0) + 4)
    UpdateDescThumb()
end

local function BuildDetail(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Stylize(f, ROW_BG)
    P.Width(f, C.DETAIL_W)
    D.frame = f

    D.empty = f:CreateFontString(nil, "OVERLAY")
    D.empty:SetFontObject(W.fontSmall)
    D.empty:SetPoint("CENTER")
    D.empty:SetText("|cff888888沒有選取的插件|r")

    local body = CreateFrame("Frame", nil, f)
    body:SetAllPoints()
    D.body = body

    -- 擷圖區：佔位層墊在底下，擷圖檔存在時整片蓋過去、不存在時 SetTexture 靜默失敗
    -- 露出佔位層（不用偵測檔案在不在）。
    -- 貼著外框的 1px 邊：內縮用 P.Pixel、貼圖關像素貼齊（.claude/notes/wow-1px-border-rules.md）
    local bpx = P.Pixel(1, f)
    local ph = P.NoSnap(body:CreateTexture(nil, "BACKGROUND", nil, 1))
    ph:SetPoint("TOPLEFT", f, "TOPLEFT", bpx, -bpx)
    ph:SetPoint("TOPRIGHT", f, "TOPRIGHT", -bpx, -bpx)
    ph:SetHeight(P.Scale(C.DETAIL_W / 2))
    ph:SetColorTexture(1, 1, 1, 1)
    local ar, ag, ab = W.Accent()
    ph:SetGradient("VERTICAL", CreateColor(ar, ag, ab, 0.02), CreateColor(ar, ag, ab, 0.14))

    D.phIcon = body:CreateTexture(nil, "ARTWORK")
    P.Size(D.phIcon, 40, 40)
    D.phIcon:SetPoint("CENTER", ph, "CENTER")
    D.phIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    D.shot = P.NoSnap(body:CreateTexture(nil, "OVERLAY"))
    D.shot:SetAllPoints(ph)

    -- 擷圖底下一條 1px 黑線，把圖跟文字區分開
    local line = P.NoSnap(body:CreateTexture(nil, "BORDER"))
    line:SetColorTexture(0, 0, 0, 1)
    line:SetPoint("TOPLEFT", ph, "BOTTOMLEFT")
    line:SetPoint("TOPRIGHT", ph, "BOTTOMRIGHT")
    line:SetHeight(bpx)

    local textW = C.DETAIL_W - C.DESC_PAD * 2
    D.title = body:CreateFontString(nil, "OVERLAY")
    D.title:SetFontObject(W.fontTitle)
    D.title:SetPoint("TOPLEFT", ph, "BOTTOMLEFT", C.DESC_PAD - bpx, -8)
    D.title:SetWidth(textW)
    D.title:SetJustifyH("LEFT")
    D.title:SetWordWrap(true)
    D.title:SetMaxLines(2)

    D.meta = body:CreateFontString(nil, "OVERLAY")
    D.meta:SetFontObject(W.fontSmall)
    D.meta:SetPoint("TOPLEFT", D.title, "BOTTOMLEFT", 0, -6)
    D.meta:SetWidth(textW)
    D.meta:SetJustifyH("LEFT")
    D.meta:SetSpacing(3)
    D.meta:SetWordWrap(true)

    -- 完整說明：可捲（滾輪），右緣一條細的位置指示
    local sf = CreateFrame("ScrollFrame", nil, body)
    sf:SetPoint("TOPLEFT", D.meta, "BOTTOMLEFT", 0, -8)
    sf:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -C.DESC_PAD, C.FOOT_H + 4)
    sf:EnableMouseWheel(true)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(textW, 1)
    sf:SetScrollChild(child)
    D.scroll, D.descChild = sf, child

    D.desc = child:CreateFontString(nil, "OVERLAY")
    D.desc:SetFontObject(W.fontSmall)
    D.desc:SetTextColor(0.85, 0.85, 0.85)
    D.desc:SetPoint("TOPLEFT")
    D.desc:SetWidth(textW - 6)          -- 讓出捲動指示那一條
    D.desc:SetJustifyH("LEFT")
    D.desc:SetJustifyV("TOP")
    D.desc:SetSpacing(2)
    D.desc:SetWordWrap(true)
    D.desc:SetNonSpaceWrap(true)

    D.thumb = P.NoSnap(sf:CreateTexture(nil, "OVERLAY"))
    D.thumb:SetColorTexture(W.Accent(0.6))
    D.thumb:SetWidth(P.Scale(2))
    D.thumb:Hide()

    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local v = math.min(range, math.max(0, self:GetVerticalScroll() - delta * C.WHEEL))
        self:SetVerticalScroll(v)
    end)
    sf:SetScript("OnVerticalScroll", UpdateDescThumb)
    sf:SetScript("OnScrollRangeChanged", UpdateDescThumb)
    sf:SetScript("OnSizeChanged", UpdateDescThumb)

    -- 底部：開啟設定（primary，一個區塊只有這一顆）
    D.openBtn = W.CreateButton(body, "開啟設定", "primary", textW, 24)
    D.openBtn:SetPoint("BOTTOM", body, "BOTTOM", 0, 10)
    D.openBtn:SetScript("OnClick", function()
        local entry = D.entry
        -- 停用的（含「待套用」還沒重載的）不開設定
        if not entry or not HasEntry(entry) or not Info.EntryEnabled(entry) or not (ShownState(entry)) then return end
        if InCombatLockdown() then
            ns.Print("戰鬥中無法開啟。")
            return
        end
        Info.OpenSettings(entry)    -- 主設定視窗不關，退到後面讓路給別家的視窗
    end)

    D.note = body:CreateFontString(nil, "OVERLAY")
    D.note:SetFontObject(W.fontSmall)
    D.note:SetTextColor(0.55, 0.55, 0.55)
    D.note:SetPoint("BOTTOM", D.openBtn, "TOP", 0, 6)
    D.note:SetWidth(textW)

    D.noUI = body:CreateFontString(nil, "OVERLAY")
    D.noUI:SetFontObject(W.fontSmall)
    D.noUI:SetTextColor(0.55, 0.55, 0.55)
    D.noUI:SetPoint("CENTER", D.openBtn, "CENTER")
    D.noUI:SetWidth(textW)
    D.noUI:SetJustifyH("CENTER")
    return f
end

------------------------------------------------------------
-- 套用列（底部，有待套用變更才出現；三區跟著讓出高度）
------------------------------------------------------------
function UpdateApplyBar()
    local n = Info.PendingCount()
    local show = n > 0
    if show then
        ui.text:SetText(("|cffff9900%d 項變更待套用|r"):format(n))
    end
    for _, k in ipairs({ "text", "apply", "discard", "scope", "scopeLabel" }) do
        ui[k]:SetShown(show)
    end
    local bottom = show and (C.BAR_H + 6) or 10
    tabList:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", C.PAD, bottom)
    filterRow:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", C.MID_X, bottom)
    D.frame:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -C.PAD, bottom)
end

local function SetAllDesired(on)
    for _, e in ipairs(visible) do
        if not e.locked then Info.SetDesired(e, on) end
    end
    RepaintRows()
    UpdateApplyBar()
    RefreshDetail()
end

------------------------------------------------------------
-- 分組標籤（左欄）
------------------------------------------------------------
local RefreshTabs

local function BuildTab(row)
    row:EnableMouse(true)

    row.sel = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(W.Accent(0.16))
    row.sel:Hide()

    row.hoverTex = row:CreateTexture(nil, "BACKGROUND", nil, 3)
    row.hoverTex:SetAllPoints()
    row.hoverTex:SetColorTexture(1, 1, 1, 0.05)
    row.hoverTex:Hide()

    row.indicator = row:CreateTexture(nil, "ARTWORK")
    row.indicator:SetColorTexture(W.Accent(0.9))
    row.indicator:SetPoint("TOPLEFT", 0, 0)
    row.indicator:SetPoint("BOTTOMLEFT", 0, 0)
    row.indicator:SetWidth(P.Scale(3))
    row.indicator:Hide()

    row.count = row:CreateFontString(nil, "OVERLAY")
    row.count:SetFontObject(W.fontSmall)
    row.count:SetTextColor(0.5, 0.5, 0.5)
    row.count:SetPoint("RIGHT", -8, 0)

    row.label = row:CreateFontString(nil, "OVERLAY")
    row.label:SetFontObject(W.fontNormal)
    row.label:SetPoint("LEFT", 10, 0)
    row.label:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false)

    row:SetScript("OnEnter", function(self) self.hoverTex:Show() end)
    row:SetScript("OnLeave", function(self) self.hoverTex:Hide() end)
    row:SetScript("OnMouseDown", function(self)
        if not self.groupKey then return end
        -- 搜尋中點分組＝回去逛這一組：清掉搜尋（OnTextChanged 會重畫清單）
        local searching = state.query ~= ""
        if self.groupKey == state.group and not searching then return end
        state.group = self.groupKey
        RefreshTabs()
        if searching then
            searchBox:SetText("")
        else
            RefreshList()
        end
    end)
end

-- ⚠ 列會回收：每一格都重設
-- 搜尋中標籤的選中態壓暗：清單這時候看的是全部分組，不是選的那一組
local function UpdateTab(row, g)
    row.groupKey = g.key
    row.stripe:Hide()               -- 標籤欄不要斑馬紋，選中／滑過才有底
    row.label:SetText(g.label)
    row.count:SetText(#g.entries)
    local isSel = (g.key == state.group)
    local dim = state.query ~= ""
    row.sel:SetShown(isSel)
    row.indicator:SetShown(isSel)
    row.sel:SetAlpha(dim and 0.4 or 1)
    row.indicator:SetAlpha(dim and 0.4 or 1)
    row.label:SetAlpha((isSel and not dim) and 1 or 0.75)
end

function RefreshTabs()
    tabList:Update(groups, UpdateTab)
end

------------------------------------------------------------
-- 分頁組裝
------------------------------------------------------------
local function BuildSearch()
    local eb = W.CreateEditBox(tab, C.MID_W, C.SEARCH_H)
    eb:SetPoint("TOPLEFT", tab, "TOPLEFT", C.MID_X, C.TOP_Y)
    eb:SetTextInsets(6, 22, 0, 0)
    eb:SetMaxLetters(60)
    searchBox = eb

    -- 佔位灰字：沒字而且沒在打字時才出現
    local ph = eb:CreateFontString(nil, "OVERLAY")
    ph:SetFontObject(W.fontSmall)
    ph:SetTextColor(0.5, 0.5, 0.5)
    ph:SetPoint("LEFT", 6, 0)
    ph:SetText("搜尋插件名稱、說明或資料夾")

    -- 清除鈕：有字才出現（用貼圖不用「×」字元，中文字型可能沒有這個字形）
    local clear = CreateFrame("Button", nil, eb)
    P.Size(clear, 16, 16)
    clear:SetPoint("RIGHT", -4, 0)
    local x = clear:CreateTexture(nil, "ARTWORK")
    x:SetTexture("Interface\\Buttons\\UI-StopButton")
    x:SetAllPoints()
    x:SetVertexColor(0.6, 0.6, 0.6)
    clear:SetScript("OnEnter", function() x:SetVertexColor(1, 1, 1) end)
    clear:SetScript("OnLeave", function() x:SetVertexColor(0.6, 0.6, 0.6) end)
    clear:SetScript("OnClick", function()
        eb:SetText("")
        eb:ClearFocus()
    end)
    clear:Hide()

    local function SyncPlaceholder()
        local empty = (eb:GetText() or "") == ""
        ph:SetShown(empty and not eb:HasFocus())
        clear:SetShown(not empty)
    end
    eb:HookScript("OnEditFocusGained", SyncPlaceholder)
    eb:HookScript("OnEditFocusLost", SyncPlaceholder)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnTextChanged", function(self)
        SyncPlaceholder()
        local q = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if q == state.query then return end
        local wasSearching = state.query ~= ""
        state.query = q
        if wasSearching ~= (q ~= "") then RefreshTabs() end
        RefreshList()
    end)
end

local function BuildFilterRow()
    filterRow = CreateFrame("Frame", nil, tab)
    P.Size(filterRow, C.MID_W, C.FILTER_H)
    filterRow:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", C.MID_X, 10)

    cbOn = W.CreateCheckButton(filterRow, "已啟用", function(v)
        state.showOn = v
        RefreshList()
    end)
    cbOn:SetPoint("LEFT", 2, 0)
    cbOn:SetChecked(true)

    cbOff = W.CreateCheckButton(filterRow, "未啟用", function(v)
        state.showOff = v
        RefreshList()
    end)
    cbOff:SetPoint("LEFT", cbOn.label, "RIGHT", 14, 0)
    cbOff:SetChecked(true)

    -- 兩顆是平行的一對動作，都用 normal（一個區塊最多一顆 primary，這裡沒有「確認」）
    local offBtn = W.CreateButton(filterRow, "全部停用", "normal", 72, 22)
    offBtn:SetPoint("RIGHT", 0, 0)
    W.FitButton(offBtn, 72, 22)
    offBtn:SetScript("OnClick", function() SetAllDesired(false) end)

    local onBtn = W.CreateButton(filterRow, "全部啟用", "normal", 72, 22)
    onBtn:SetPoint("RIGHT", offBtn, "LEFT", -4, 0)
    W.FitButton(onBtn, 72, 22)
    onBtn:SetScript("OnClick", function() SetAllDesired(true) end)

    local function Tip(btn, text)
        btn:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(text, 1, 1, 1, 1, true)
            GameTooltip:AddLine("作用在目前清單上看得到的插件（無法停用的跳過），套用並重載後生效", 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
        end)
        btn:HookScript("OnLeave", function(self)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
    end
    Tip(onBtn, "全部啟用")
    Tip(offBtn, "全部停用")
end

local function BuildApplyBar()
    ui.apply = W.CreateButton(tab, "套用並重載介面", "primary", 140, 24)
    ui.apply:SetPoint("BOTTOMRIGHT", -C.PAD, 8)
    ui.apply:SetScript("OnClick", function() Info.ApplyPending(state.perChar) end)

    ui.discard = W.CreateButton(tab, "放棄變更", "normal", 90, 24)
    ui.discard:SetPoint("RIGHT", ui.apply, "LEFT", -8, 0)
    ui.discard:SetScript("OnClick", function()
        Info.DiscardPending()
        UpdateApplyBar()
        RepaintRows()
        RefreshDetail()
    end)

    ui.scope = W.CreateDropdown(tab, 120, {
        { text = "全部角色", value = "all" },
        { text = "只有這個角色", value = "char" },
    }, function(value)
        state.perChar = (value == "char")
    end)
    ui.scope:SetPoint("RIGHT", ui.discard, "LEFT", -16, 0)
    ui.scope:SetSelectedValue("all")

    ui.scopeLabel = tab:CreateFontString(nil, "OVERLAY")
    ui.scopeLabel:SetFontObject(W.fontSmall)
    ui.scopeLabel:SetTextColor(0.7, 0.7, 0.7)
    ui.scopeLabel:SetPoint("RIGHT", ui.scope, "LEFT", -6, 0)
    ui.scopeLabel:SetText("套用範圍")

    ui.text = tab:CreateFontString(nil, "OVERLAY")
    ui.text:SetFontObject(W.fontNormal)
    ui.text:SetPoint("LEFT", tab, "BOTTOMLEFT", C.PAD + 4, 8 + 12)
end

local function Init()
    if tab then return end
    tab = ns.Options.NewTabFrame()

    -- 詳情欄的 CPU 數字定期重讀。掛在分頁 frame 上：分頁一藏引擎就不派送，不用自己拆。
    local acc = 0
    tab:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + elapsed
        if acc < C.USE_TICK then return end
        acc = 0
        if D.entry and D.body:IsShown() then PaintMeta(D.entry) end
    end)

    local title = W.CreateSectionTitle(tab, "快速設定", ns.Options.PANEL_W - 32)
    title:SetPoint("TOPLEFT", 16, -14)

    local hint = tab:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(W.fontSmall)
    hint:SetPoint("BOTTOMRIGHT", title, "BOTTOMRIGHT", 0, 7)
    hint:SetJustifyH("RIGHT")
    hint:SetText("|cff888888點選插件看詳情與開啟設定；右側開關切換啟用，套用並重載後生效|r")

    tabList = W.CreateRowList(tab, C.TAB_W, 1, C.TAB_H, BuildTab)
    tabList:SetPoint("TOPLEFT", C.PAD, C.TOP_Y)
    tabList:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", C.PAD, 10)
    -- 分組通常十來個、裝得下：捲軸用不到就收起來
    local bar = tabList.scroll.ScrollBar
    if bar and bar.SetHideIfUnscrollable then bar:SetHideIfUnscrollable(true) end

    BuildSearch()
    BuildFilterRow()

    local holder = CreateFrame("Frame", nil, tab)
    holder:SetPoint("TOPLEFT", tab, "TOPLEFT", C.MID_X, C.TOP_Y - C.SEARCH_H - 6)
    holder:SetPoint("BOTTOMRIGHT", filterRow, "TOPRIGHT", 0, 6)
    listScroll = W.CreateScrollFrame(holder)

    listEmpty = holder:CreateFontString(nil, "OVERLAY")
    listEmpty:SetFontObject(W.fontSmall)
    listEmpty:SetPoint("TOP", 0, -40)
    listEmpty:Hide()

    local detail = BuildDetail(tab)
    detail:SetPoint("TOPRIGHT", tab, "TOPRIGHT", -C.PAD, C.TOP_Y)
    detail:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -C.PAD, 10)

    BuildApplyBar()
end

-- 每次切進來都重讀名冊（插件清單、啟用狀態）。搜尋清空、選取回到第一列、套用範圍回到全部角色。
ns.RegisterCallback("ShowOptionsTab", "quickTab", function(id)
    if id ~= "quick" then
        if tab then tab:Hide() end
        return
    end
    Init()
    Info.MeasureMemory()    -- 整個 Lua 堆掃一次（有 30 秒冷卻、戰鬥中不掃）；之後這一頁不再量
    Rebuild()
    state.sel = nil
    state.perChar = false
    ui.scope:SetSelectedValue("all")
    state.query = ""
    if searchBox:GetText() ~= "" then searchBox:SetText("") end   -- OnTextChanged 看 query 沒變就不重畫
    searchBox:ClearFocus()
    RefreshTabs()
    RefreshList()
    UpdateApplyBar()
    tab:Show()
end)
