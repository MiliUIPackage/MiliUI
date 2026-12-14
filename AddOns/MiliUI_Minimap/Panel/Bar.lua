------------------------------------------------------------
-- 社交列：地圖正下方一條，切成三格
--
--   ┌──────────────┬────┬──────────────┐
--   │     公會 12  │ ▦  │    好友 4    │
--   └──────────────┴────┴──────────────┘
--
-- 三格各自可選：公會／好友／插件收納袋／無。
--
-- ── 寬度怎麼分 ──────────────────────────────────────────────
--
-- **收納袋那格是固定寬（一個正方形），其餘的平分剩下的寬度。**
-- 理由：收納袋格裡只有一顆 3×3 的圖示，給它四分之一條的寬度只會讓那顆圖示
-- 孤零零地飄在一大片空白中間；而公會／好友是文字，寬度多一點才不會截斷。
-- 選「無」的格子完全不佔位置，剩下的自動填滿 —— 所以「只留公會」就是
-- 一條整寬的公會列，不是一格公會加兩格空白。
--
-- ── 文字置中 ────────────────────────────────────────────────
--
-- ⚠ 標籤與數字是**同一個 FontString**（數字用 |cff 色碼上色），不是兩個。
--   兩個 FontString 各自置中會分別以自己的中心對齊，中間的縫會隨著數字位數
--   變動而左右晃 —— 從 9 跳到 10 的時候整組字會抖一下。
------------------------------------------------------------
local _, ns = ...

ns.Bar = {}
local Bar = ns.Bar
local S = ns.Style
local D = ns.Data
local W = ns.W
local P = ns.P

local bar
local seps = {}
local slots = {}          -- [1..3] 由左至右

-- 提示裡的名單上限。大公會不設限會長出一條蓋滿整個螢幕的提示，
-- 而超過三十行之後那張表已經不是「掃一眼」而是「找人」—— 那是公會面板的工作。
local function MaxRows()
    local n = ns.DB.Get().tipMaxRows
    return (n and n > 0) and n or math.huge
end

-- 名單列池要在戰鬥外先長好（理由見 Panel/Tip.lua 的列池段），這裡算一張名單最多幾列。
-- 人名以外最多 11 列，好友那張最長：標題 1、「我的最愛」「好友」兩個小標各帶半列空白 4、
-- 「還有 N 人」1、說明的空白＋兩行 3、按鈕的空白＋按鈕 2。**改名單的版面要跟著改這個數。**
-- 上限被關掉（存檔裡是 0）時沒有上界，先備到設定滑桿的最大值 60。
local LIST_CHROME_ROWS = 11
local function ReserveRows()
    local cap = MaxRows()
    if cap == math.huge then cap = 60 end
    ns.Tip.Reserve(cap + LIST_CHROME_ROWS)
end

------------------------------------------------------------
-- 跟著游標活著的彈出物
--
-- 名單與收納袋都是同一種東西：**格子打開它、游標在格子或面板上就留著、
-- 離開兩者才關。** 這是「滑鼠可以移上去點」的前提 —— 第一版的名單是 GameTooltip，
-- 游標一離開格子就消失，人名再怎麼排得漂亮都只能看不能點。
--
-- 「打開」有兩種：名單是滑過去停一下就開，收納袋是**點了才開**（`clickOnly`，
-- 2026-12-14 使用者要求：袋子比名單大一圈，路過就展開會擋到地圖下方的東西）。
-- 關閉的規則兩邊一樣，都走這一段。
--
-- ⚠ 關閉不能掛在格子的 OnLeave 上立刻做。游標從格子移到面板要跨過中間那幾 px 的縫，
--   那一瞬間兩邊都不在 —— 立刻關等於永遠移不進面板。所以離開只是**開始計時**，
--   寬限期內回到任一邊就取消；判定在到期時做、不在離開時做
--   （同 ContextMenu 子選單的關閉延遲，那邊踩過一次）。
--
-- 用 OnUpdate 輪詢而不是事件：游標從面板離開沒有可靠的事件可掛 —— 面板的 OnLeave
-- 在游標移到它自己的子列上時也會觸發。只在面板開著時跑，每幀兩次 IsMouseOver，
-- 關掉就停，不是常駐成本。
--
-- 格子上開著選單（右鍵設定、左鍵密語選單）也算「還在」：選單是從格子長出來的，
-- 游標在選單上時把面板收掉會連帶把選單的錨點藏掉。
--
-- 同一個理由要再往下推一層：**面板自己也會長出東西。** 收納袋裡那些第三方按鈕
-- 按下去會開各自的選單，那些選單不是袋子的子框，游標移過去在這裡就等於離開了。
-- 面板哪些延伸物算數只有面板自己知道，所以由 Hover.Start 收一個 `alive` 述詞
-- （袋子傳 ns.Buttons.MouseInPopup，判斷寫在 Map/Buttons.lua）。
------------------------------------------------------------
local Hover = {}
local GRACE = 0.35
local OPEN_DELAY = 0.5   -- 滑入格子後停多久才開面板（見 BuildSlot 的 OnEnter）

local watcher = CreateFrame("Frame")
watcher:Hide()
local hoverOwner, hoverFrame, hoverClose, hoverAlive, away

-- 格子回到閒置外觀（亮塊收掉、收納袋圖示變暗）。跟 OnLeave 做的事一樣，
-- 但 OnLeave 在「游標移到面板上」時要留著亮塊，所以拆出來由關閉那一刻叫。
local function SlotIdle(btn)
    btn.hl:Hide()
    if btn.dots and btn.sourceKey == "bag" then
        ns.Buttons.TintIcon(btn, S.STATE_ALPHA.idle)
    end
end

local function StopHover()
    watcher:Hide()
    local o = hoverOwner
    hoverOwner, hoverFrame, hoverClose, hoverAlive, away = nil, nil, nil, nil, nil
    if o then SlotIdle(o) end
end

-- 關掉目前開著的那一個。換格子、按下會開別的東西的鍵之前都先叫這個。
function Hover.Close()
    local close = hoverClose
    StopHover()
    if close then ns.Safe(close) end
end

-- alive：可選。回 true 就當作「游標還在這個彈出物的勢力範圍內」，
-- 用來把面板自己開出來的東西（第三方選單）算進來。
function Hover.Start(slot, frame, close, alive)
    -- 同一格重畫（名單刷新）不重來：計時器照舊，不然每次刷新都把離開的時間歸零
    if hoverOwner == slot and hoverFrame == frame then
        hoverClose, hoverAlive = close, alive
        return
    end
    Hover.Close()
    hoverOwner, hoverFrame, hoverClose, hoverAlive, away = slot, frame, close, alive, nil
    watcher:Show()
end

function Hover.IsOpen()
    return hoverFrame ~= nil and hoverFrame:IsShown()
end

function Hover.IsOpenFor(slot)
    return hoverOwner == slot and hoverFrame ~= nil and hoverFrame:IsShown()
end

-- 目前開著的那一個是哪一格開的（沒開就 nil）
function Hover.Owner()
    if hoverFrame ~= nil and hoverFrame:IsShown() then return hoverOwner end
end

watcher:SetScript("OnUpdate", function(_, elapsed)
    -- 被 ESC 或別的路徑關掉了（收納袋在 UISpecialFrames 裡）：跟著收工
    if not hoverFrame or not hoverFrame:IsShown() then StopHover(); return end
    if hoverOwner:IsMouseOver() or hoverFrame:IsMouseOver()
        or W.Menu.IsOpenFor(hoverOwner)
        or (hoverAlive and hoverAlive()) then
        away = nil
        return
    end
    away = (away or 0) + elapsed
    if away >= GRACE then Hover.Close() end
end)

------------------------------------------------------------
-- 名單列上的兩個動作
--
--   左鍵  密語 —— **不在這裡**。名字是聊天超連結，由暴雪開密語（Panel/Tip.lua 檔頭），
--         這支的 Lua 一行都不能碰輸入框；左鍵被名字上的連結框接走，到不了 MemberAction。
--   右鍵  邀請組隊（邀不到的人 —— 沒角色名、跨版本 —— 什麼都不做）
--
-- 開完整面板（公會名冊／好友清單）是名單最底下的一顆按鈕，不綁在任何一鍵上 ——
-- 第一版綁中鍵，使用者的回饋是不直覺。
-- ⚠ 那顆按鈕是 **secure 點擊轉發**（Panel/Tip.lua 的 Openers 段），這裡沒有
--   ToggleGuildFrame / ToggleFriendsFrame 的呼叫，也**不要加回來** —— 12.1 從插件
--   Lua 直接開會被封鎖（「介面功能因插件而失效」，實測）。
--
-- ⚠ 邀請的目標名字**必須是明文**（見 wow-121-chat-reply-secret-taint）。
--   Data.lua 已經把每個 name 過了 PlainText，撈不出明文的那幾筆在那邊就被丟掉了。
--
-- 邀請完名單**留著**：連拉幾個人進隊是常態，每邀一個就關一次等於要重新滑過去三次。
-- 密語與開面板則把名單收掉 —— 那兩個動作的下一步都不在名單上了（兩條路都走 Tip.afterOpen）。
------------------------------------------------------------
local function MemberAction(entry, button)
    if button ~= "RightButton" then return end
    if entry.canInvite then C_PartyInfo.InviteUnit(entry.full or entry.name) end
end

-- secure 鈕點下去（面板已經在 secure 環境裡開了）、名字連結點下去（暴雪開了密語）
-- 之後把名單收掉
ns.Tip.afterOpen = function() Hover.Close() end

------------------------------------------------------------
-- 兩種讀數的定義
--
-- 做成表而不是兩段 if：左右哪一格放什麼是設定，加第三種讀數（例如「隊伍」）
-- 時只要往這裡多加一筆。
------------------------------------------------------------
local SOURCES = {}

SOURCES.guild = {
    label = function() return ns.L["Guild"] end,

    count = function()
        local online = D.GuildOnline()
        return online          -- nil = 沒公會
    end,

    -- 沒公會時整格變灰字「無公會」，不要顯示 0 —— 0 的意思是「有公會但沒人在線」，
    -- 兩件事的下一步動作完全不同。
    empty = function() return ns.L["No Guild"] end,

    tooltip = function(tip)
        local online, total = D.GuildOnline()
        if not online then
            tip:AddLine(ns.L["No Guild"], 1, 1, 1)
            return
        end
        local gname = ns.Secret.PlainText(GetGuildInfo("player"))
        local ar, ag, ab = S.Accent()   -- ⚠ 不能直接展開，見 Tip.AddSection 的註解
        tip:AddDoubleLine(gname or ns.L["Guild"],
            string.format("%d / %d", online, total or 0), ar, ag, ab, ar, ag, ab)

        local roster = D.GuildRoster()
        local zone = D.CurrentZone()
        local showZone = ns.DB.Get().tipShowZone
        local cap = MaxRows()

        if #roster == 0 then
            ns.Tip.AddSection(ns.L["Nobody else online."])
        else
            -- 標題與名單之間**半列**就夠。整列空白是 GameTooltip 時代的寫法
            -- （那時只有 AddLine(" ") 可用），在自己畫的面板上那一列會讀成「少了一行」，
            -- 而好友那邊因為有「我的最愛」小標填在同一個位置，兩張表的節奏才對不上。
            tip:AddGap()
            for i, entry in ipairs(roster) do
                if i > cap then
                    tip:AddLine(ns.L["...and %d more"]:format(#roster - cap), S.TEXT_DIM[1], S.TEXT_DIM[2], S.TEXT_DIM[3])
                    break
                end
                ns.Tip.AddMember(entry, zone, showZone, MemberAction)
            end
        end
        ns.Tip.AddHint(ns.L["Left-click: whisper"], ns.L["Right-click: invite"])
        ns.Tip.AddButton(ns.L["Guild roster"], "guild")
    end,

    -- 格子本身：任一鍵＝邀請選單。名單現在自己就點得動（上面兩個動作），
    -- 選單留著當備援 —— 名單有列數上限，超過的人只能從選單邀；密語則只有名單上的
    -- 名字（超過上限的人去開完整面板）。
    -- 開公會面板只走名單底部那顆 secure 鈕，格子上不另外綁（理由見 MemberAction 上方）。
    click = function(_, slot)
        Hover.Close()
        Bar.ShowMemberMenu("guild", slot)
    end,
}

SOURCES.friends = {
    label = function() return ns.L["Friends"] end,

    count = function() return D.FriendsOnline() end,

    tooltip = function(tip)
        local favorites, others = D.FriendsRoster()
        local total = #favorites + #others
        local ar, ag, ab = S.Accent()
        tip:AddDoubleLine(ns.L["Friends"], tostring(total), ar, ag, ab, ar, ag, ab)

        local zone = D.CurrentZone()
        local showZone = ns.DB.Get().tipShowZone
        local cap = MaxRows()

        if total == 0 then
            ns.Tip.AddSection(ns.L["Nobody else online."])
        else
            local shown = 0
            -- 星號好友獨立一段排最前面。玩家標星號就是在說「這幾個先給我看」。
            if #favorites > 0 then
                ns.Tip.AddSection(ns.L["Favorites"])
                for _, entry in ipairs(favorites) do
                    if shown >= cap then break end
                    ns.Tip.AddMember(entry, zone, showZone, MemberAction)
                    shown = shown + 1
                end
            end
            if #others > 0 then
                if #favorites > 0 then
                    ns.Tip.AddSection(ns.L["Friends"])
                else
                    tip:AddGap()      -- 同公會那張：標題下半列
                end
                for _, entry in ipairs(others) do
                    if shown >= cap then
                        tip:AddLine(ns.L["...and %d more"]:format(total - shown), S.TEXT_DIM[1], S.TEXT_DIM[2], S.TEXT_DIM[3])
                        break
                    end
                    ns.Tip.AddMember(entry, zone, showZone, MemberAction)
                    shown = shown + 1
                end
            end
        end
        ns.Tip.AddHint(ns.L["Left-click: whisper"], ns.L["Right-click: invite"])
        ns.Tip.AddButton(ns.L["Friends list"], "friends")
    end,

    -- 同公會那格：任一鍵開選單（理由見上面）
    click = function(_, slot)
        Hover.Close()
        Bar.ShowMemberMenu("friends", slot)
    end,
}

------------------------------------------------------------
-- 收納袋那一格：不是讀數，是一顆按鈕
--
-- 它沒有 count/label（那兩個是給文字格用的），改用 `icon = true` 讓
-- 排版與更新兩邊都認得出「這格畫圖示、寬度固定」。
------------------------------------------------------------
SOURCES.bag = {
    icon = true,

    -- 點了才開，滑過只亮圖示（見 Hover 段的檔頭）。BuildSlot 的 OnEnter 認這個旗標
    clickOnly = true,

    -- 點下去開袋子，不彈提示 —— 袋子本身就是「這格裡有什麼」的答案，
    -- 再彈一張寫著「收納袋 12 顆」的提示只是在說明一件已經看得到的事。
    -- ⚠ 提示與袋子從同一格的下緣往下長 ＝ 完全重疊，而提示在 TOOLTIP 層、
    --   袋子在 HIGH 層 —— 兩個都開的話提示的不透明底會整片蓋在圖示上。
    --   所以是二選一：有收到任何按鈕就開袋子，一顆都沒收到才用提示說「0 顆」。
    -- 「任何按鈕」包含釘出去的：全部釘出去之後袋子是空的，但它仍然是把按鈕拖回來
    -- 的地方（拖曳只在袋子開著時能用，見 Map/Buttons.lua 的拖曳段）。
    popup = function(slot)
        local inBag, pinned = ns.Buttons.Counts()
        if inBag > 0 or pinned > 0 then
            ns.Buttons.Open(slot)
            -- 第四個參數：袋子裡的按鈕開出來的選單也算「游標還在袋子上」
            Hover.Start(slot, ns.buttonBag, ns.Buttons.Close, ns.Buttons.MouseInPopup)
            return
        end
        local left = (slot:GetCenter() or 0) < (GetScreenWidth() or 1920) / 2
        local tip = ns.Tip.Open(slot,
            left and "TOPLEFT" or "TOPRIGHT",
            left and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -4)
        -- ⚠ 不能直接展開 S.Accent()（回四個值，第四個會被 AddLine 當成 wrapText）
        local ar, ag, ab = S.Accent()
        tip:AddLine(ns.L["Addon buttons"], ar, ag, ab)
        tip:AddLine(ns.L["%d in the bag, %d pinned"]:format(inBag, pinned), 1, 1, 1)
        ns.Tip.AddHint(ns.L["Right-click: settings"])
        tip:Show()
        Hover.Start(slot, tip, ns.Tip.Close)
    end,

    -- 左鍵：袋子開著就收、收著就開。
    -- 右鍵：設定選單 —— 先把袋子收掉，選單從同一格往下長，疊在袋子上會蓋住圖示。
    click = function(btnName, slot)
        if btnName == "RightButton" then
            Hover.Close()
            ns.Buttons.ShowMenu(slot)
        elseif btnName == "LeftButton" then
            if Hover.IsOpenFor(slot) then
                Hover.Close()
            else
                SOURCES.bag.popup(slot)
            end
        end
    end,
}

------------------------------------------------------------
-- 右鍵選單：邀請
--
-- 選單裡**沒有密語**：選單項目是插件的 OnClick，從那裡開聊天輸入框會污染聊天狀態
--（Panel/Tip.lua 檔頭）。密語一律點名單上的名字，那是聊天超連結、由暴雪開。
--
-- ⚠ 邀請的目標名字**必須是明文**。Data.lua 已經把每個 name 過了 PlainText，
--   所以這裡拿到的都是明文；撈不出明文的那幾筆在那邊就被丟掉了。
------------------------------------------------------------
local MENU_CAP = 30

local function InviteItems(list)
    local items = {}
    local n = 0
    for _, entry in ipairs(list) do
        if n >= MENU_CAP then break end
        -- ⚠ 兩道過濾，缺一個就會在選單裡看到空白列：
        --   ① 沒有名字的（戰網好友卡在選角畫面時 characterName 是空字串）
        --   ② 邀不到的人（沒角色名、或在經典服那種跨版本的帳號）
        local skip = (not entry.name) or entry.name == "" or not entry.canInvite
        if not skip then
        n = n + 1
        local hex = S.ClassHex(entry.class)
        -- 邀請一律用「角色名-伺服器」
        local target = entry.full or entry.name
        items[#items + 1] = {
            text = string.format("|c%s%s|r", hex, entry.name),
            onClick = function() C_PartyInfo.InviteUnit(target) end,
        }
        end
    end
    if #items == 0 then
        items[1] = { text = ns.L["Nobody else online."], isTitle = true }
    end
    return items
end

function Bar.ShowMemberMenu(kind, slot)
    local list
    if kind == "guild" then
        list = D.GuildRoster()
    else
        local fav, others = D.FriendsRoster()
        list = fav
        for _, e in ipairs(others) do list[#list + 1] = e end
    end

    local items = {
        { text = kind == "guild" and ns.L["Guild"] or ns.L["Friends"], isTitle = true },
        { text = ns.L["Invite"],  submenu = InviteItems(list) },
        { isSeparator = true },
        { text = ns.L["Settings"], onClick = function() ns.Options.Open() end },
    }
    W.Menu.Show(items, slot)
end

------------------------------------------------------------
-- 一格
------------------------------------------------------------
local NUM_SLOTS = 3

local function BuildSlot(index)
    local btn = CreateFrame("Button", nil, bar)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    -- hover 的視覺回饋走**底色明暗**，不換色（miliui-color-states 的核心規則）。
    -- alpha 0 = 平常完全看不見，只有滑過去才浮出一塊比條再亮一階的方塊。
    btn.hl = S.NoSnap(btn:CreateTexture(nil, "BACKGROUND"))   -- 貼著外框內側
    btn.hl:SetAllPoints(btn)
    btn.hl:SetColorTexture(1, 1, 1, 0.08)
    btn.hl:Hide()

    -- ⚠ 建出來就給字型。沒有字型物件的 FontString 一 SetText 就丟
    --   "Font not set"，而且會中斷整支初始化
    --   （見 .claude/notes/wow-fontstring-font-before-settext.md）。
    -- 鋪滿整格 ＋ JustifyV MIDDLE，而不是單點 CENTER 錨定。
    -- 兩者幾何上等價，但鋪滿的寫法在格子寬度改變（換來源、改字級）時
    -- 不需要重新設點，而且截斷也是以格子為界而不是以字串為界。
    btn.text = btn:CreateFontString(nil, "OVERLAY")
    btn.text:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, 0)
    btn.text:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 0)
    btn.text:SetJustifyH("CENTER")
    btn.text:SetJustifyV("MIDDLE")
    btn.text:SetWordWrap(false)
    S.SetFont(btn.text, ns.DB.Get().infoBarFontSize)

    -- 開面板（名單／收納袋）。名單刷新時 Bar 會直接叫這支重畫，不經過延遲
    function btn:OpenPopup()
        local src = SOURCES[self.sourceKey]
        if not src then return end
        if src.popup then src.popup(self); return end
        if not src.tooltip then return end
        -- 名單往**下**長（社交列貼在畫面上緣，往上開會被切掉），
        -- 左右對齊跟著格子在螢幕的哪一半走，才不會橫跨整個畫面。
        local left = (self:GetCenter() or 0) < (GetScreenWidth() or 1920) / 2
        local tip = ns.Tip.Open(self,
            left and "TOPLEFT" or "TOPRIGHT",
            left and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -4)
        ns.Safe(src.tooltip, tip)
        tip:Show()
        Hover.Start(self, tip, ns.Tip.Close)
    end

    btn:SetScript("OnEnter", function(self)
        self.hl:Show()
        -- 收納袋那格的圖示跟著亮起來。狀態只換明暗、色相不動
        -- （miliui-color-states 的核心規則）。
        if self.dots and self.sourceKey == "bag" then
            ns.Buttons.TintIcon(self, 1)
        end
        if self.openTimer then self.openTimer:Cancel(); self.openTimer = nil end
        -- 收納袋那格滑過不開，只等點擊（OnClick → SOURCES.bag.click）
        local src = SOURCES[self.sourceKey]
        if src and src.clickOnly then return end
        -- 拖著按鈕經過公會／好友格（常駐排在地圖上方時拖曳路線會經過這裡）：開名單會先把
        -- 收納袋收掉，拖到一半東西就沒了
        if ns.Buttons.IsDragging() then return end
        -- 停留 OPEN_DELAY 秒才開：游標只是路過（往下移去點別的插件）時，
        -- 面板會擋住底下的東西。已經有面板開著（在格子間換來換去）就直接切換 ——
        -- ⚠ 但**點開的袋子不算**：袋子往下開、跟隔壁格只隔一條縫，游標從袋子那格
        --   斜著往下移進袋子時會擦過隔壁格，立即切換就變成袋子被名單換掉。
        --   點開的東西照一般的停留延遲走，擦過去不會觸發。
        local owner = Hover.Owner()
        local ownerSrc = owner and SOURCES[owner.sourceKey]
        if owner and not (ownerSrc and ownerSrc.clickOnly) then
            self:OpenPopup()
            return
        end
        self.openTimer = C_Timer.NewTimer(OPEN_DELAY, function()
            self.openTimer = nil
            if self:IsVisible() and self:IsMouseOver() and not ns.Buttons.IsDragging() then
                ns.Safe(self.OpenPopup, self)
            end
        end)
    end)

    -- ⚠ 這裡**不關**名單／袋子，也不把格子變暗：游標可能正要移到面板上。
    --   關閉由 Hover 的計時器決定，格子的亮塊留到面板真的關掉那一刻（SlotIdle）。
    btn:SetScript("OnLeave", function(self)
        if self.openTimer then self.openTimer:Cancel(); self.openTimer = nil end
        if Hover.IsOpenFor(self) then return end
        SlotIdle(self)
    end)

    btn:SetScript("OnClick", function(self, mouseBtn)
        local src = SOURCES[self.sourceKey]
        if src and src.click then ns.Safe(src.click, mouseBtn, self) end
    end)

    slots[index] = btn
    return btn
end

------------------------------------------------------------
-- 讀數更新
--
-- 只做 SetText，不碰版面。事件很密（公會名冊每次更新都發），
-- 這裡做任何 SetPoint 都會變成每秒好幾次的重排。
------------------------------------------------------------
local function UpdateSlot(btn)
    ns.Count("Bar.UpdateSlot")
    local src = SOURCES[btn.sourceKey]
    if not src or not btn.laidOut then
        btn:Hide()
        return
    end
    btn:Show()

    -- 圖示格（收納袋）沒有文字
    if src.icon then
        btn.text:SetText("")
        return
    end

    -- ⚠ 這裡**不要**包 ns.Meter。包了就得傳一個 closure，而 closure 是每次呼叫
    --   都會配置的 —— 即使剖析關著。量測工具自己變成配置點是最糟的一種 bug
    --   （ns.Fire 那裡已經踩過一次）。要量單次成本就直接量 Data 那一層。
    local n = src.count()
    if n == nil then
        -- 沒公會：灰字「無公會」。不要顯示 0 —— 0 的意思是「有公會但沒人在線」，
        -- 兩件事的下一步動作完全不同。
        btn.text:SetText(src.empty and src.empty() or "")
        btn.text:SetTextColor(unpack(S.TEXT_DIM))
        btn.lastN = nil    -- 退出這個狀態時要能重畫（例如重新加入公會）
        return
    end

    btn.text:SetTextColor(unpack(S.TEXT))
    -- ⚠ 內容沒變就不要重寫。`SetFormattedText` 每次都會**組一條新字串**
    --   （還要先組出 |cffXXXXXX 的色碼），而這支是掛在事件上的 ——
    --   公會名冊與好友狀態在大公會裡一秒可以發好幾十次。
    --   數字沒動的那幾十次全部是純垃圾。
    if btn.lastN ~= n then
        btn.lastN = n
        if ns.DB.Get().infoAccentNumbers then
            btn.text:SetFormattedText("%s |c%s%d|r", src.label(), S.AccentHex(), n)
        else
            btn.text:SetFormattedText("%s %d", src.label(), n)
        end
    end
end

local lastTipRefresh = 0

function Bar.Update()
    ns.Count("Bar.Update")
    if not bar or not bar:IsShown() then return end
    for _, btn in ipairs(slots) do UpdateSlot(btn) end

    -- 提示開著的時候順便重畫：公會有人上線時那張名單要跟著動，
    -- 不然玩家會看到「數字變了但名單沒變」。
    --
    -- ⚠ 但這是**整條路徑上最貴的一件事** —— 重建一張 30 列的名單要走一遍
    --   761 人的公會名冊，每一列還要 string.format 好幾次。而觸發它的事件
    --   （BN_FRIEND_INFO_CHANGED）是會連發的，所以自己再壓一道秒級節流。
    --   名單晚一秒更新，人眼看不出來。
    local now = GetTime()
    if now - lastTipRefresh < 1 then return end
    for _, btn in ipairs(slots) do
        if ns.Tip.IsOwnedBy(btn) then
            lastTipRefresh = now
            ns.Safe(btn.OpenPopup, btn)
        end
    end
end

------------------------------------------------------------
-- 事件合流
--
-- ⚠⚠ **`BN_FRIEND_INFO_CHANGED` 是消防水管。** 好友一換區域、改狀態、改廣播
--   都會發一次；三十個好友在打副本的時候一秒可以來好幾十發。把 Bar.Update
--   直接掛上去，等於把「掃一遍全部好友」掛上那個頻率。
--
--   （2026-08-30 第二輪：第一輪只在 D.FriendsOnline 加了 1 秒 TTL，那只是把
--   「每幀」壓成「每秒」—— 只要事件不停就永遠每秒掃一次，一小時還是好幾 MB。
--   TTL 是**地板**不是節流，真正該做的是讓事件本身合流。）
--
--   一連串事件只排一次更新，而且**分兩種急迫度**：
--     慢（5 秒）好友名單的雜訊 —— 人數晚五秒更新沒有人看得出來
--     快（0.5 秒）真的上下線／換公會 —— 這種要有反應
------------------------------------------------------------
local pending
local function Schedule(delay)
    if pending and pending <= delay then return end
    pending = delay
    C_Timer.After(delay, function()
        pending = nil
        ns.Safe(Bar.Update)
    end)
end

-- 雜訊事件（好友換區、公會名冊刷新）走慢速合流；其餘走快速。
-- 人數本身是免費算的，這裡合流只是為了少跑幾次版面與提示重建。
local SLOW_EVENTS = {
    BN_FRIEND_INFO_CHANGED = true,
    GUILD_ROSTER_UPDATE = true,
}

-- （2026-08-30：這裡本來還有一組 EXACT_EVENTS 負責讓好友快取失效。
--   人數改用零配置的 API 之後那整套快取／TTL／dirty 旗標都不需要了 ——
--   每次事件直接重算是免費的。少一個會不同步的狀態機。）

------------------------------------------------------------
-- 建框
------------------------------------------------------------
local function Build()
    if bar then return end

    bar = CreateFrame("Frame", "MiliUIMinimapInfoBar", UIParent, "BackdropTemplate")
    bar:SetFrameStrata("LOW")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    S.ApplyPanel(bar)
    ns.infoBar = bar
    -- 套組磁吸的目標（Libs/MiliUISnap.lua）：貼著地圖時整組的下緣就是它
    if ns.Snap then ns.Snap.Register("minimapInfoBar", bar, { group = "minimap" }) end

    for i = 1, NUM_SLOTS do
        BuildSlot(i)
        -- 分隔線一格一條（畫在該格的左緣），最左邊那條在排版時關掉。
        -- 只有 1px、alpha 很低 —— 它的工作是「告訴你這是幾個可以分別點的東西」，
        -- 不是切開版面。畫得跟外框一樣重就變成三個框並排了。
        seps[i] = S.NoSnap(bar:CreateTexture(nil, "ARTWORK"))
        seps[i]:SetPoint("TOP", bar, "TOP", 0, -3)
        seps[i]:SetPoint("BOTTOM", bar, "BOTTOM", 0, 3)
        seps[i]:SetColorTexture(1, 1, 1, 0.12)
        seps[i]:Hide()
    end
end

------------------------------------------------------------
-- 排版：算出每一格多寬、擺在哪
--
-- 收納袋固定寬（正方形），其餘平分剩下的。選「無」的格子不佔位置。
------------------------------------------------------------
local function LayoutSlots(db, barW, barH)
    -- 第一遍：先知道有幾格是彈性的、固定的總共吃掉多少寬
    local keys = { db.infoSlot1, db.infoSlot2, db.infoSlot3 }
    -- 外框寬＝bar 縮放後的 1 實體像素；格子的內縮、分隔線都用同一個值
    local px = S.Pixel(bar, 1)
    local fixedTotal, flexCount = 0, 0
    for i = 1, NUM_SLOTS do
        local src = SOURCES[keys[i]]
        if src then
            -- 扣掉上下各 1px 的外框，格子的可用高就是 barH - 2px；
            -- 寬用同一個數字才是真正的正方形。
            if src.icon then fixedTotal = fixedTotal + (barH - 2 * px) else flexCount = flexCount + 1 end
        end
    end

    -- 全部選「無」：整條收起來，不要留一條空的深色橫槓在畫面上
    if fixedTotal == 0 and flexCount == 0 then
        for i = 1, NUM_SLOTS do
            slots[i].laidOut = false
            seps[i]:Hide()
        end
        return false
    end

    local flexW = flexCount > 0 and math.floor((barW - 2 * px - fixedTotal) / flexCount) or 0

    -- 第二遍：依序擺過去。x 是累加的，所以「無」自然不佔位置。
    local x = px
    local first = true
    for i = 1, NUM_SLOTS do
        local btn, src = slots[i], SOURCES[keys[i]]
        btn.sourceKey = keys[i]
        if not src then
            btn.laidOut = false
            btn:Hide()
            seps[i]:Hide()
        else
            local w = src.icon and (barH - 2 * px) or flexW
            btn.laidOut = true
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -px)
            btn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, px)
            btn:SetWidth(w)
            -- 最左邊那格前面不畫線（那裡是外框）
            seps[i]:ClearAllPoints()
            seps[i]:SetPoint("LEFT", bar, "LEFT", x, 0)
            seps[i]:SetWidth(px)
            seps[i]:SetShown(not first)
            x = x + w
            first = false
        end
    end
    return true
end

------------------------------------------------------------
-- 套用設定
------------------------------------------------------------
function Bar.Apply()
    ns.Count("Bar.Apply")
    local db = ns.DB.Get()
    if not db.infoBar then
        if bar then bar:Hide() end
        return
    end

    Build()

    local h = P.Scale(db.infoBarHeight)
    bar:SetHeight(h)
    bar:ClearAllPoints()
    local barW
    if db.infoBarAttached and ns.holder then
        -- 貼著地圖：寬度也跟著地圖走，兩件東西的左右緣要對齊到像素
        -- （見 project-miliui-pixel-snapping —— 差半格就會看到一條白邊）。
        bar:SetPoint("TOPLEFT", ns.holder, "BOTTOMLEFT", 0, -P.Scale(db.infoBarGap))
        bar:SetPoint("TOPRIGHT", ns.holder, "BOTTOMRIGHT", 0, -P.Scale(db.infoBarGap))
        barW = ns.holder:GetWidth()
    else
        barW = P.Scale(db.size)
        bar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", db.infoBarX, db.infoBarY)
        bar:SetWidth(barW)
    end
    bar:SetScale(db.scale)
    S.RefreshPanel(bar)   -- 縮放之後才換算邊寬（S.Pixel 照 bar 自己的有效縮放）

    for _, btn in ipairs(slots) do
        S.SetFont(btn.text, db.infoBarFontSize)
    end

    -- 設定變動（換來源、開關職業色數字、換字級）之後標籤本身會變，
    -- 清掉 UpdateSlot 的去重快取讓它重畫一次
    for _, btn in ipairs(slots) do btn.lastN = nil end

    local any = LayoutSlots(db, barW, h)
    bar:SetShown(any)

    -- 收納袋那格的 3×3 圖示。⚠ 換到別的來源時要把點**藏起來** ——
    -- 貼圖建了就刪不掉（wow-frame-lifecycle-costs），只能顯隱。
    for _, btn in ipairs(slots) do
        local isBag = btn.laidOut and btn.sourceKey == "bag"
        if isBag then
            ns.Buttons.BuildIcon(btn, h - 2)
            ns.Buttons.TintIcon(btn, S.STATE_ALPHA.idle)
            for _, t in ipairs(btn.dots) do t:Show() end
        elseif btn.dots then
            for _, t in ipairs(btn.dots) do t:Hide() end
        end
    end

    Bar.Update()
end

------------------------------------------------------------
-- 事件
--
-- ⚠ 公會名冊要**主動要**：GetNumGuildMembers() 在沒有請求過的情況下可能是 0。
--   C_GuildInfo.GuildRoster() 有伺服器端節流（約 10 秒），所以可以放心在
--   進入世界與滑過去的時候各叫一次，叫太密它自己會忽略。
------------------------------------------------------------
-- ⚠ 這裡**故意不叫 Bar.Apply()**。
--   ns.Fire 的派送順序是 pairs()，不保證 Skin 的 Init 先跑 —— 先跑到這裡的話
--   ns.holder 還是 nil，「貼在地圖下緣」那條路走不到，社交列會用絕對座標貼出去，
--   要到下一次設定變動才修正。改由 Skin.Apply 結尾的 SkinApplied 驅動，
--   順序就由呼叫鏈保證而不是靠運氣。
ns.RegisterCallback("Init", "Bar", function()
    ns.Safe(ReserveRows)

    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("GUILD_ROSTER_UPDATE")
    ev:RegisterEvent("PLAYER_GUILD_UPDATE")
    ev:RegisterEvent("FRIENDLIST_UPDATE")
    ev:RegisterEvent("BN_FRIEND_INFO_CHANGED")
    ev:RegisterEvent("BN_CONNECTED")
    ev:RegisterEvent("BN_DISCONNECTED")
    ev:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
    ev:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" and IsInGuild() then
            C_GuildInfo.GuildRoster()
        end
        Schedule(SLOW_EVENTS[event] and 5 or 0.5)
    end)
end)

ns.RegisterCallback("ConfigChanged", "Bar", function()
    ns.Safe(ReserveRows)      -- tipMaxRows 可能變了
    ns.Safe(Bar.Apply)
end)
ns.RegisterCallback("AccentChanged", "Bar", function() ns.Safe(Bar.Apply) end)
ns.RegisterCallback("SkinApplied", "Bar", function() ns.Safe(Bar.Apply) end)
ns.RegisterCallback("BagCountChanged", "Bar", function() ns.Safe(Bar.Update) end)
