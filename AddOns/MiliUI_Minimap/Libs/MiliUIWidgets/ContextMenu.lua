------------------------------------------------------------
-- 右鍵／情境選單（共用層）
--
-- ⚠ 這支可以逐字複製到其他 MiliUI 插件，宿主專屬的東西一律走 ns.WidgetsEnv。
--   改這裡時**不要引進新的 ns.* 依賴**，也不要把宿主的選單內容寫回來 ——
--   「有哪些項目」是宿主自己的事（見 README 的規矩那節）。
--
-- 為什麼不用 W.CreateDropdown：那是設定表單裡的控件，長寬與配色跟著設定視窗走。
-- 這個選單長在遊戲畫面上、貼著宿主的框開，外觀要跟著**宿主自己的字型與字級**。
--
-- 用法：
--   W.Menu.Show(items, anchorBtn, keepAnchor)
--   W.Menu.Hide()
--   W.Menu.IsOpenFor(btn)          -- 同一顆按鈕再按一次＝關閉，宿主用它避免疊工具提示
--   W.SetMenuFont(token, size)     -- 選用；不叫就用 Env 的預設字型與 12
--
-- items 是一個陣列，每一筆：
--   { text, onClick, value, isActive, isTitle, isSeparator, isInfo, submenu, keepOpen, tooltip }
--   value    右側的「目前值」讀數（灰色）—— 不用展開子選單就知道現在選什麼
--   isInfo   唯讀的一列「標籤 ── 值」（詳情卡那種）：不吃滑鼠、滑過不亮，
--            標籤是後設資訊所以退成灰、值才是內容所以用一般字色（跟上面 value 反過來）
--   isActive 左槽打勾 ＋ 強調色
--   keepOpen 點下去不關閉（開關型項目用；配 keepAnchor 原地重畫）
--   tooltip  選用，function(tt)：滑過這一列時在它右邊開 GameTooltip，宿主往 tt 裡
--            AddLine（不必 SetOwner／Show，這裡包辦）。用來預覽「點下去會發生什麼」
--
-- 版面與互動的設計規則寫在 .claude/skills/miliui-menu-design。
-- 最多兩層（主選單 ＋ 一層子選單）：三層以上在遊戲裡沒人點得動。
--
-- 選單一律畫在開它的那個框**之上**：平常在 FULLSCREEN_DIALOG，來源站得比那更高
-- （例如 TOOLTIP 層的名單面板，名單列上開的選單）就整組搬到來源那一層、疊在它上面 ——
-- 不然整張選單被自己的來源蓋住。見 Raise。
------------------------------------------------------------
local _, ns = ...

local Env = ns.WidgetsEnv
local W = ns.W
local NS = Env.NAMESPACE

W.Menu = {}
local Menu = W.Menu

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- 1px 邊框／髮絲線：實體像素（P.Pixel）、每次排版時換算（面板池化，建立時的縮放不一定是最終值），
-- 選單跟著游標停在小數座標，貼圖一律關掉像素貼齊。規則見 .claude/notes/wow-1px-border-rules.md
local function Px()
    local P = Env.P
    return (P and P.Pixel) and P.Pixel(1) or 1
end
local function NoSnap(t)
    local P = Env.P
    if P and P.NoSnap then P.NoSnap(t) end
    return t
end

------------------------------------------------------------
-- 版面尺寸
--
-- ⚠ GUTTER 是**每一列都要留**的打勾欄，不是只有勾起來的那列。
--   只在有勾的時候才留位置的話，文字會參差不齊，整份選單看起來像壞掉。
------------------------------------------------------------
local ITEM_H  = 22
local TITLE_H = 21
local SEP_H   = 7
local MIN_W   = 110
local PAD_X   = 6      -- 面板左右內距
local GUTTER  = 16     -- 打勾欄寬
local CHECK   = 11     -- 打勾圖的邊長
local ARROW_W = 14     -- 子選單箭頭佔寬
local VAL_GAP = 14     -- 標籤與右側值之間的最小間距
local FONT_SZ = 12

------------------------------------------------------------
-- 子選單的關閉延遲
--
-- 從「統計類型」斜著移到它右邊的子選單，路徑一定會經過主選單的其他列
-- （分段、鎖定視窗…）。那些列的 OnEnter 若是**立刻**把子選單關掉，
-- 使用者的體感就是「滑鼠稍微移過去就關了」，根本點不到。
--
-- 對策是經典的做法：非子選單列只**排程**關閉，給一段寬限期；期間內
-- 游標進到子選單（或回到帶子選單的列）就取消。世代 token 讓舊的排程自己作廢。
------------------------------------------------------------
local SUB_CLOSE_DELAY = 0.4
local _subGen = 0

local _main, _sub, _catcher
local _subParent      -- 子選單目前掛在主選單的哪一列（keepAnchor 重畫後照同一列再開）
local _anchorBtn      -- 哪顆按鈕開的（同一顆再按一次＝關閉）
local _anchorPoints   -- 上次解出來的錨點，供 keepAnchor 重畫時原地重貼

------------------------------------------------------------
-- 貼齊螢幕：翻面由這裡決定，平移交給共用層的 W.PlaceClamped
-- （設計理由與座標空間的注意事項寫在 Widgets.lua 的同名段落）
------------------------------------------------------------
local SCREEN_PAD = W.SCREEN_PAD

-- 選單字型。宿主想跟著自己的字型設定走就叫 W.SetMenuFont，不叫就用 Env 的預設。
local menuFontToken, menuFontSize = nil, FONT_SZ

function W.SetMenuFont(token, size)
    menuFontToken = token
    menuFontSize = size or FONT_SZ
end

-- delta 讓標題那一列小一級（見 Layout 的階層規則）
local function StyleFont(fs, delta)
    fs:SetFont(Env.Font(menuFontToken), menuFontSize + (delta or 0), "")
end

-- ⚠ 具名：ESC 關閉走暴雪的 UISpecialFrames，而它是靠**全域名稱**反查框的。
-- 名字必須唯一 —— 具名 frame 撞名會拿到既有物件而不是新的，而且不報錯。
local panelSeq = 0

local function MakePanel()
    panelSeq = panelSeq + 1
    local f = CreateFrame("Frame", NS .. "_ContextMenu" .. panelSeq, UIParent, "BackdropTemplate")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f.rows = {}
    f:Hide()
    return f
end

-- 邊框粗細跟上次不同才重設 backdrop（Layout 每次開選單都會呼叫）
local function ApplyPanelBorder(f, px)
    if f._px == px then return end
    f._px = px
    f:SetBackdrop({
        bgFile = WHITE,
        edgeFile = WHITE,
        edgeSize = px,
    })
    local P = Env.P
    if P and P.NoSnapBackdrop then P.NoSnapBackdrop(f) end
    f:SetBackdropColor(0.06, 0.06, 0.06, 0.96)
    f:SetBackdropBorderColor(0, 0, 0, 1)
end

------------------------------------------------------------
-- ESC 關閉
--
-- 走 Widgets.lua 的 W.CloseOnEscape。**不要自己 EnableKeyboard 抓 ESC**：
-- 鍵盤啟用又不轉發的框會擋掉全部快捷鍵、連 ESC 本身都會失效。
--
-- 只註冊主面板：暴雪的 CloseSpecialWindows 會把表裡**所有**顯示中的框一起關掉，
-- 而子選單只在主面板開著時才存在 —— 主面板的 OnHide 會把它一起收掉。
--
-- ⚠ ESC 是**繞過 Menu.Hide() 直接 Hide 框**的，所以收尾一定要掛在 OnHide 上，
--   不能只寫在 Menu.Hide 裡。漏了的話：ESC 之後那層全螢幕的點擊攔截器還留著，
--   下一次點擊會被它吃掉（症狀是「按了 ESC 之後第一下點不到東西」）。
------------------------------------------------------------
local function SetupEscape(f)
    W.CloseOnEscape(f, true)      -- 開暴雪面板時跟著收（選單不該留著）
    f:SetScript("OnHide", function()
        if _sub then _sub:Hide() end
        if _catcher then _catcher:Hide() end
        _anchorBtn = nil
    end)
end

local function EnsureRow(panel, idx)
    local row = panel.rows[idx]
    if row then return row end

    row = CreateFrame("Button", nil, panel)
    row:SetHeight(ITEM_H)
    row:SetPoint("LEFT", panel, "LEFT", 1, 0)
    row:SetPoint("RIGHT", panel, "RIGHT", -1, 0)

    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(W.Accent())
    row.hl:SetAlpha(0.25)
    row.hl:Hide()

    row.text = row:CreateFontString(nil, "OVERLAY")
    StyleFont(row.text)
    row.text:SetPoint("LEFT", row, "LEFT", PAD_X + GUTTER, 0)
    row.text:SetJustifyH("LEFT")

    -- 有子選單的箭頭：用字元不用圖檔
    row.arrow = row:CreateFontString(nil, "OVERLAY")
    StyleFont(row.arrow)
    row.arrow:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.arrow:SetText("|cff888888>|r")
    row.arrow:Hide()

    -- 右側的「目前值」：不用展開子選單就看得到現在選的是什麼。
    -- 刻意用灰不用強調色 —— 它是狀態讀數，不是「這一列被選中了」；
    -- 上強調色會跟子選單裡真正的選中項搶同一個語意。
    row.value = row:CreateFontString(nil, "OVERLAY")
    StyleFont(row.value)
    row.value:SetJustifyH("RIGHT")
    row.value:SetTextColor(0.58, 0.58, 0.58)
    row.value:Hide()

    ------------------------------------------------------------
    -- 打勾
    --
    -- 暴雪的 checkmark-minimal 圖集（跟設定面板勾選框的勾同一個形狀），
    -- 但**不畫方框** —— 選單列本來就整列可點，框只是多餘的噪音。
    -- 純白貼圖染強調色，勾形用圖集的 alpha 當遮罩摳。
    -- （勾選框 2026-09-22 起改用自帶的 64×64 黑框貼圖：圖集只有 30×29，24 的勾在高解析度
    --  螢幕上被放大兩倍以上就糊了。這裡只有 11，放大倍率小，所以沒跟著換。）
    -- 直接把圖集當貼圖染色會偏暗（染色是乘法、素材不是純白），所以要走遮罩。
    --
    -- 圖集有可能被暴雪拿掉，而且是**靜默**的（見 miliui-inspect-icons 技能踩過的坑），
    -- 所以留一條退路：退回從古至今都在的 UI-CheckBox-Check（那張本來就只有勾、沒有框）。
    ------------------------------------------------------------
    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(CHECK, CHECK)
    row.check:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
    local hasAtlas = C_Texture and C_Texture.GetAtlasInfo
        and C_Texture.GetAtlasInfo("checkmark-minimal")
    if hasAtlas then
        row.check:SetTexture("Interface\\Buttons\\WHITE8X8")
        local mask = row:CreateMaskTexture()
        mask:SetAtlas("checkmark-minimal")
        mask:SetAllPoints(row.check)
        row.check:AddMaskTexture(mask)
    else
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    end
    row.check:Hide()

    -- 標題底下的髮絲線。標題與內容之間需要一條**結構性**的分隔 ——
    -- 光靠顏色不同還是會被讀成「另一個選項」。
    row.rule = NoSnap(row:CreateTexture(nil, "ARTWORK"))   -- 高度在 Layout 設（實體像素）
    row.rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", PAD_X, 0)
    row.rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -PAD_X, 0)
    row.rule:SetColorTexture(1, 1, 1, 0.10)
    row.rule:Hide()

    row:SetScript("OnEnter", function(self)
        if self.enabled == false then return end
        self.hl:Show()
        if self.submenu then
            _subGen = _subGen + 1            -- 取消還在排隊的關閉
            Menu.ShowSub(self.submenu, self)
        elseif _sub and _sub:IsShown() then
            Menu.ScheduleSubClose()
        end
        -- 提示貼在這一列的右邊、頂端對齊，而不是 ANCHOR_RIGHT：那個是從列的右上角
        -- **往上**長，列在選單下半部時提示會離開它說明的那一列
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 0)
            self.tooltip(GameTooltip)
            GameTooltip:Show()
        end
    end)
    local function HideOwnTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    row:SetScript("OnLeave", function(self)
        self.hl:Hide()
        HideOwnTooltip(self)
    end)
    -- 點下去就關選單的項目：游標底下的框被藏起來時不保證有 OnLeave，
    -- 提示要跟著這一列一起收（祖先被 Hide 時子框也會收到 OnHide）
    row:SetScript("OnHide", HideOwnTooltip)

    panel.rows[idx] = row
    return row
end

------------------------------------------------------------
-- 排版
--
-- items 是 { text, onClick, isActive, isTitle, isSeparator, submenu, keepOpen } 的陣列。
--
-- ⚠ 標題與「目前選中」**不能用同一種視覺訊號**。第一版兩者都上強調色，
--   結果子選單最上面兩行（標題「統計類型」與選中的「傷害輸出」）看起來一模一樣，
--   分不出哪個是標籤哪個是選項。分法：
--     標題 → 比內容**更弱**（灰、小一級、底下一條髮絲線）。它是後設資訊，不該搶戲。
--     選中 → 比內容**更強**（強調色 ＋ 左槽打勾）。它是內容，而且是當前狀態。
--   顏色只是其中一層；真正把兩者分開的是「結構」（分隔線）與「圖示」（打勾）。
------------------------------------------------------------
local function Layout(panel, items, onDismiss)
    local width = MIN_W
    local px = Px()
    ApplyPanelBorder(panel, px)
    local y = -px
    local shown = 0

    for i, item in ipairs(items) do
        local row = EnsureRow(panel, i)
        shown = i
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", px, y)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -px, y)
        row.rule:SetHeight(px)
        row.submenu = item.submenu
        row.enabled = not (item.isTitle or item.isSeparator or item.isInfo)
        -- 列是池化的：沒給就要清掉，不然會沿用上一次畫在這一格的提示
        row.tooltip = row.enabled and item.tooltip or nil

        row.check:Hide()
        row.rule:Hide()
        row.value:Hide()
        if row.sepTex then row.sepTex:Hide() end

        if item.isSeparator then
            row:SetHeight(SEP_H)
            row.text:SetText("")
            row.arrow:Hide()
            row:EnableMouse(false)
            if not row.sepTex then
                row.sepTex = NoSnap(row:CreateTexture(nil, "ARTWORK"))
                row.sepTex:SetPoint("LEFT", row, "LEFT", PAD_X, 0)
                row.sepTex:SetPoint("RIGHT", row, "RIGHT", -PAD_X, 0)
                row.sepTex:SetColorTexture(1, 1, 1, 0.12)
            end
            row.sepTex:SetHeight(px)
            row.sepTex:Show()
            y = y - SEP_H

        elseif item.isTitle then
            row:SetHeight(TITLE_H)
            -- 小一級 ＋ 灰：標題要**退後**，不要跟選項爭
            StyleFont(row.text, -1)
            row.text:SetText(item.text or "")
            row.text:SetTextColor(0.52, 0.52, 0.52)
            row.arrow:Hide()
            row:SetScript("OnClick", nil)
            row:EnableMouse(false)
            row.rule:Show()
            y = y - TITLE_H

        else
            row:SetHeight(ITEM_H)
            StyleFont(row.text)
            row:EnableMouse(not item.isInfo)
            row.text:SetText(item.text or "")
            -- 列是池化的：值的顏色每次都重下（isInfo 會把它調亮）
            row.value:SetTextColor(0.58, 0.58, 0.58)
            if item.isInfo then
                -- 唯讀資料列：標籤退成灰、值才是內容（見檔頭 isInfo）
                row.text:SetTextColor(0.58, 0.58, 0.58)
                row.value:SetTextColor(0.86, 0.86, 0.86)
            elseif item.isActive then
                row.check:SetVertexColor(W.Accent())
                row.check:Show()
                row.text:SetTextColor(W.Accent())
            else
                row.text:SetTextColor(0.86, 0.86, 0.86)
            end
            row.arrow:SetShown(item.submenu ~= nil)
            if item.value then
                row.value:SetText(item.value)
                row.value:ClearAllPoints()
                row.value:SetPoint("RIGHT", row, "RIGHT",
                    -(PAD_X + (item.submenu and ARROW_W or 0)), 0)
                row.value:Show()
            end
            local fn, keepOpen = item.onClick, item.keepOpen
            row:SetScript("OnClick", function()
                if item.submenu or item.isInfo then return end
                if fn then fn() end
                if not keepOpen and onDismiss then onDismiss() end
            end)
            y = y - ITEM_H
        end

        local w = PAD_X + GUTTER + row.text:GetStringWidth() + PAD_X
        if item.value then w = w + VAL_GAP + row.value:GetStringWidth() end
        if item.submenu then w = w + ARROW_W end
        if w > width then width = w end
    end

    -- 多餘的列藏起來（池化：不銷毀）
    for i = shown + 1, #panel.rows do panel.rows[i]:Hide() end
    for i = 1, shown do panel.rows[i]:Show() end

    panel:SetSize(math.ceil(width), math.ceil(-y + px))
    return width
end

local _catcherLevel     -- 點擊攔截器建立時的層級（Raise 搬上去之後要能搬回來）

local function EnsureCatcher()
    if _catcher then return _catcher end
    -- 點選單外面關掉。用一個全螢幕的透明按鈕，不是 OnUpdate 追滑鼠。
    _catcher = CreateFrame("Button", nil, UIParent)
    _catcher:SetAllPoints(UIParent)
    _catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    _catcher:RegisterForClicks("AnyUp")
    _catcher:SetScript("OnClick", function() Menu.Hide() end)
    _catcher:Hide()
    _catcherLevel = _catcher:GetFrameLevel()
    return _catcher
end

-- 選單畫在來源之上（見檔頭）。攔截器、主選單、子選單一起搬，相對層級照舊：
-- 攔截器在來源上面一點（點名單其他地方＝點選單外面，先關選單），選單再上面。
-- 12.1.7：GetFrameStrata 對帶秘密面向的框回秘密字串 —— 那種當成一般來源，照預設層。
local STRATA_RANK = {
    BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4,
    DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}
local function Raise(anchorBtn)
    local strata, level = "FULLSCREEN_DIALOG", _catcherLevel
    local s = anchorBtn and anchorBtn.GetFrameStrata and anchorBtn:GetFrameStrata()
    if s and not (issecretvalue and issecretvalue(s))
        and (STRATA_RANK[s] or 0) > STRATA_RANK.FULLSCREEN_DIALOG then
        strata, level = s, anchorBtn:GetFrameLevel() + 5
    end
    _catcher:SetFrameStrata(strata)
    _catcher:SetFrameLevel(level)
    _main:SetFrameStrata(strata)
    _main:SetFrameLevel(level + 5)
    if _sub then
        _sub:SetFrameStrata(strata)
        _sub:SetFrameLevel(level + 15)
    end
end

function Menu.Hide()
    if _sub then _sub:Hide() end
    if _main then _main:Hide() end
    if _catcher then _catcher:Hide() end
    _anchorBtn = nil
end

function Menu.IsOpenFor(btn)
    return _main and _main:IsShown() and _anchorBtn == btn
end

-- 排程關閉子選單。時間到才判斷游標在不在子選單裡 —— 判斷點放在「到期時」
-- 而不是「排程時」，游標中途繞進子選單也算數。
function Menu.ScheduleSubClose()
    _subGen = _subGen + 1
    local gen = _subGen
    C_Timer.After(SUB_CLOSE_DELAY, function()
        if gen ~= _subGen then return end             -- 已被新的動作取代
        if not _sub or not _sub:IsShown() then return end
        if _sub:IsMouseOver() then return end         -- 人已經在裡面了
        _sub:Hide()
    end)
end

function Menu.ShowSub(items, parentRow)
    if not _sub then
        _sub = MakePanel()
    end
    -- 跟著主選單的層（Raise 可能把它搬到 TOOLTIP 了）
    if _main then
        _sub:SetFrameStrata(_main:GetFrameStrata())
        _sub:SetFrameLevel(_main:GetFrameLevel() + 10)
    else
        _sub:SetFrameLevel(20)
    end
    Layout(_sub, items, Menu.Hide)
    _sub:Show()
    _subParent = parentRow

    -- x 偏移 0 而不是 1：留一格空隙的話，游標橫著移過去會先掉進「兩個選單之間」
    -- 那一列縫裡。子選單直接壓在主選單的邊框上，路徑才是連續的。
    local pts = { "TOPLEFT", parentRow, "TOPRIGHT", 0, 2 }
    _sub:ClearAllPoints()
    _sub:SetPoint(unpack(pts))
    -- 超出右邊界就翻到左邊
    local right, pr = _sub:GetRight(), UIParent:GetRight()
    if right and pr and right > pr - SCREEN_PAD then
        pts = { "TOPRIGHT", parentRow, "TOPLEFT", 0, 2 }
    end
    -- 垂直方向**只平移不翻面**。子選單常常比主選單長得多（分段清單動輒二十列），
    -- 從靠下的那一列展開時必定掉出下緣 —— 但翻成「往上長」會讓它的頂端離開所屬
    -- 的那一列，看起來像另一個選單。平移只是頂端不再對齊，來源仍然讀得出來。
    W.PlaceClamped(_sub, pts)
end

-- anchorBtn 給了就貼著它開，並且「同一顆再按一次＝關閉」。
--
-- keepAnchor：選單裡的開關項目按下去之後要**原地重畫**（更新勾選狀態）。
-- 沒有這個參數的話那條路會撞上上面的「同一顆再按一次＝關閉」而直接關掉選單，
-- 而且用游標錨定（沒有 anchorBtn）的選單會跳到新的游標位置。
-- 子選單開著的話會照同一列重開（宿主整份 items 重給就好，子選單內容跟著更新）。
function Menu.Show(items, anchorBtn, keepAnchor)
    if not keepAnchor and anchorBtn and Menu.IsOpenFor(anchorBtn) then
        Menu.Hide()
        return
    end
    if not _main then
        _main = MakePanel()
        _main:SetFrameLevel(EnsureCatcher():GetFrameLevel() + 5)
        SetupEscape(_main)
    end
    EnsureCatcher()
    if not keepAnchor then Raise(anchorBtn) end
    _catcher:Show()

    -- 重畫若是從**子選單裡**點出來的（keepOpen 的單選／開關），子選單要跟著留在原地：
    -- 收掉的話玩家看不到自己剛勾的那一格，體感是「按了沒反應」。
    -- 記下它掛在主選單第幾列，重畫完照同一列、用新的項目再開一次
    local reopen
    if keepAnchor and _sub and _sub:IsShown() and _subParent and _main then
        for i, r in ipairs(_main.rows) do
            if r == _subParent then reopen = i; break end
        end
    end
    if _sub then _sub:Hide() end

    Layout(_main, items, Menu.Hide)
    _main:ClearAllPoints()

    if keepAnchor and _anchorPoints then
        _main:SetPoint(unpack(_anchorPoints))
        _main:Show()
        _anchorBtn = anchorBtn
        local item = reopen and items[reopen]
        if item and item.submenu then Menu.ShowSub(item.submenu, _main.rows[reopen]) end
        return
    end

    if anchorBtn then
        _anchorPoints = { "TOPRIGHT", anchorBtn, "BOTTOMRIGHT", 0, -2 }
    else
        local scale = UIParent:GetEffectiveScale()
        local x, y = GetCursorPosition()
        _anchorPoints = { "TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale }
    end
    _main:Show()

    -- 第一段：翻面。往下開會超出下緣就改成往上開。
    _main:ClearAllPoints()
    _main:SetPoint(unpack(_anchorPoints))
    local b, pb = _main:GetBottom(), UIParent:GetBottom()
    if b and pb and b < pb + SCREEN_PAD then
        if anchorBtn then
            _anchorPoints = { "BOTTOMRIGHT", anchorBtn, "TOPRIGHT", 0, 2 }
        else
            -- 游標錨定：讓游標那一點變成左下角，選單往上長
            _anchorPoints[1] = "BOTTOMLEFT"
        end
    end
    -- 第二段：平移。翻完還是出界（上下都塞不下、或選單比按鈕寬出畫面）就推回來。
    -- 這裡取代了舊版「左邊出界就丟到畫面左下角」的處理 —— 那會讓選單整個離開
    -- 它的來源，玩家看到的是憑空出現在角落的一張選單。
    W.PlaceClamped(_main, _anchorPoints)
    _anchorBtn = anchorBtn
end
