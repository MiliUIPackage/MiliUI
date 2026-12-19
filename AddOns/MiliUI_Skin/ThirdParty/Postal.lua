------------------------------------------------------------
-- 伴隨元件：套組內建的郵件增強插件（掛在郵件視窗上）
--
-- 收件匣與寄信頁上長著它的一排按鈕。第二輪定的是「只 skin 暴雪自己的物件」，
-- 結果是一個換了皮的視窗上擺著三顆原生紅色按鈕 —— 比整個視窗都沒換皮更難看。
-- 所以走 STYLE.md ③ 的「伴隨元件」那條窄路。
--
-- ## 掛了哪些元件
--
-- | 全域名稱 | 是什麼 | 模板 | 用哪個原語 |
-- |---|---|---|---|
-- | `PostalSelectOpenButton` | 收件匣「開啟」 | `UIPanelButtonTemplate` 系 | `Skin.Button` |
-- | `PostalSelectReturnButton` | 收件匣「返回」 | 同上 | `Skin.Button` |
-- | `PostalOpenAllButton` | 收件匣「收取全部」 | 同上 | `Skin.Button` |
-- | `OpenMailForwardButton` | 讀信視窗「轉寄」 | 同上 | `Skin.Button` |
-- | `Postal_ModuleMenuButton` | 視窗右上的 ▼ | 小圖示鈕 | `Skin.IconButton`（`inset = 4`、`glyph = "chevronDown"`） |
-- | `Postal_OpenAllMenuButton` | 「收取全部」右邊的 ▼ | 同上 | 同上 |
-- | `Postal_BlackBookButton` | 寄信頁收件人欄右邊的 ▼ | 同上 | 同上 |
-- | `Postal_QuickAttachButton1..N` | 寄信頁視窗右外側那一排「快速附加」圖示 | `ActionButtonTemplate` | 本檔的 `SkinQuickAttach` |
-- | `PostalInboxCB1..7` | 每一列左邊的勾選框 | `UICheckButtonTemplate` 系 | `Skin.CheckBox` |
--
-- ⚠⚠ **「收取全部」有兩顆，兩顆都要有皮。** 暴雪自己那顆 `OpenAllMail`
--   （`Blizzard_MailFrame/MailFrame.xml:431`）會被這支插件藏起來、換成它自己的
--   `PostalOpenAllButton` 擺在同一個位置。我們**兩顆都上皮**：
--     * `OpenAllMail` 的皮在 `Skins/Mail.lua` 的 `SkinInbox`（玩家可能沒裝這支插件）；
--     * `PostalOpenAllButton` 的皮在這一份。
--   兩邊各自獨立、互相不知道對方在不在 —— 這正是伴隨元件規則第 2、3 條要的：
--   不呼叫它的函式、不問它藏了誰、沒有就靜默跳過。搬檔案的時候**不要**把
--   `Skins/Mail.lua` 那一顆順手拿掉。
--
-- ## 觸發時機與理由
--
-- `Engine.AddCompanion("mail", { event = "MAIL_SHOW", … })` ＋ 引擎延一幀。
-- 這些元件是**開信箱那一刻才建**的（不像預組隊伍過濾那支是檔案層一次建完），
-- 所以有一個擺在對的時間點上的暴雪事件可以用，不需要 `atLogin`。
-- 冪等（`Engine.Overlay` 本來就是），每次開信箱重掃一遍無害；戰鬥閘照走
-- （信箱在戰鬥中開得起來），戰鬥中收到的事件由引擎在 `PLAYER_REGEN_ENABLED` 補跑。
--
-- host ＝ `mail` ⇒ 郵件視窗的開關關掉時這一支也不跑（伴隨元件本來就跟著視窗走）。
-- 單獨關掉走設定頁「其他插件」那一節（`addonKey = "postal"`）。
--
------------------------------------------------------------
-- ## taint 接觸面清單（伴隨元件）
--
-- ⚠ 這一份**一個暴雪物件都沒有碰**，所以只有這一張表（STYLE.md ③ 第 6 條）。
--
-- | 物件 | 動作 |
-- |---|---|
-- | 四顆按鈕的 `Left`／`Right`／`Middle` | `SetAlpha(0)`（`Skin.Button`） |
-- | 同四顆 | `SetNormalFontObject(GameFontHighlight)` |
-- | 同四顆的 Highlight | `SetAlpha(0)`（滑過自己畫，`Engine.TrackButtonHover`） |
-- | 三顆 ▼ 小鈕的 Normal／Pushed／Disabled／Highlight | `SetAlpha(0)`（`Skin.IconButton` 的 `glyph` 模式，箭頭改畫自己的 ⌄ 線條圖記） |
-- | 快速附加鈕的 Normal／Checked／`SlotBackground`／`SlotArt` | `SetAlpha(0)` |
-- | 同上的 Highlight | `SetColorTexture`（白 8%，`Engine.ButtonStates`） |
-- | 同上的 `icon` | `RemoveMaskTexture`（`Engine.UnmaskIcon`）＋ `SetTexCoord`（裁邊） |
-- | `PostalOpenAllButton` | `Engine.ShiftRoot`（置中，見 `Apply`） |
-- | `PostalInboxCB1..7` 的 Normal／Pushed／Disabled／Highlight | `SetAlpha(0)` |
-- | 同七顆的 Checked／DisabledChecked | `SetAlpha(1)` ＋ 形狀遮罩／去飽和 ＋ 職業色 |
-- | 以上各框 | `CreateFrame` 掛自己的 overlay（錨在目標上、不吃滑鼠、零腳本） |
--
-- hook：**一支都沒有掛在它的函式上**。只有原語內建的
--   `HookScript("OnEnter"/"OnLeave")`（`Engine.TrackButtonHover`，只碰我們自己的
--   overlay）；**第九輪**起 primary 的那一顆（`PostalOpenAllButton`）再多
--   `HookScript("OnEnable"/"OnDisable")`（同一支引擎函式，停用時退回中性底）。**沒有 `hooksecurefunc`、沒有 `SetScript`、沒有呼叫它的任何函式。**
-- 寫入它的欄位：無（狀態全在 `Engine.State` 的弱鍵表裡）。
-- 讀它的物件：只有 `_G[名字]` 在不在，以及原語內部的 getter（`GetHighlightTexture`…）。
--
------------------------------------------------------------
-- ## 刻意不碰的東西
--
-- * **那幾顆按鈕的文字內容與它自己的選單內容** —— 選單的列、勾、箭頭、字一律不碰（STYLE.md ③）。
--   ⚠ 三顆 ▼ 彈出來的是**暴雪的舊式下拉清單**（`DropDownList1..N`，不是這支插件的框），
--   它的底與邊由 `Skins/Menu.lua` 的舊式下拉那一段統一換（所有用舊式下拉的插件一起），不在這一份。
-- * **它掛在暴雪信件列上的任何東西的位置** —— `SetPoint`／`SetSize` 對伴隨元件
--   跟對暴雪物件同一條線，契約禁止。
------------------------------------------------------------
local _, ns = ...

local Skin = ns.Skin
local E = ns.Engine
local T = ns.Tokens

------------------------------------------------------------
-- ⚠ 一律 `_G[...]` 判斷，**找不到就靜默跳過**，不走 `E.Missing`
--   （STYLE.md ③ 第 2 條：玩家沒裝那支插件不是暴雪改版事故）。
------------------------------------------------------------
local BUTTONS = {
    "PostalSelectOpenButton",     -- 收件匣「開啟」
    "PostalSelectReturnButton",   -- 收件匣「返回」
    "PostalOpenAllButton",        -- 收件匣「收取全部」（暴雪那顆 OpenAllMail 會被它
                                  --  藏起來，但 Skins/Mail.lua 照樣給 OpenAllMail
                                  --  上皮 —— 玩家可能沒裝，見檔頭）
    "OpenMailForwardButton",      -- 讀信視窗「轉寄」
}

local ICON_BUTTONS = {
    "Postal_ModuleMenuButton",    -- 視窗右上的 ▼
    "Postal_OpenAllMenuButton",   -- 「收取全部」右邊的 ▼
    "Postal_BlackBookButton",     -- 寄信頁收件人欄右邊的 ▼
}

local CHECKBOXES = 7              -- PostalInboxCB1..7

------------------------------------------------------------
-- 「快速附加」那一排（寄信頁、視窗右外側，一顆一種專業材料）
--
-- 出處：Postal/Modules/QuickAttach.lua:28-45 `CreateQAButton` ——
--   `CreateFrame("Button", "Postal_QuickAttachButtonN", SendMailFrame, "ActionButtonTemplate")`、
--   `SetScale(0.73)`、從 `MailFrame` 的 TOPRIGHT 往下一顆接一顆（間距 0、每顆 45 高）。
--   正式服 13 顆，數量跟著版本走 ⇒ 掃到沒有為止。
-- 模板（Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml:4-）：
--   `icon`（無錨點＝鋪滿）＋ `IconMask`（圓角遮罩）、`SlotBackground`／`SlotArt`（空格底）、
--   NormalTexture（圓角框）、Highlight、Pushed、Checked。
--   它是插件自己 `CreateFrame` 出來的普通按鈕（沒有 action 屬性、不在快捷列上），不是 secure 動作鈕。
--
-- 做什麼：圓角框與空格底中和、圓角遮罩拿掉後裁邊、畫一圈 1px 方框（蓋在圖示上）。
--   * 相鄰兩顆之間只畫一條線：第二顆起不畫上邊（共用上一顆的下邊），不然接縫是 2px。
--   * 遮罩拿不掉（戰鬥中）就整顆先不動，下次開信箱再來 —— 否則是「方框裡一顆圓角圖」。
--   * Checked 中和：它是 CheckButton 模板，點一下就會被 C 端勾起來、亮一圈黃框，
--     但這排按鈕沒有「勾選」這個狀態（Postal 零處 SetChecked／GetChecked）。
------------------------------------------------------------
local QUICK_ATTACH_MAX = 30       -- 安全上限；實際掃到第一個不存在的名字就停

local function SkinQuickAttach()
    for i = 1, QUICK_ATTACH_MAX do
        local key = "Postal_QuickAttachButton" .. i
        local btn = _G[key]
        if not btn then break end

        local icon, mask
        pcall(function() icon, mask = btn.icon, btn.IconMask end)
        -- 沒有遮罩（別的版本的模板）＝圖示本來就是方的，照樣上皮
        local square = icon and (not mask or E.UnmaskIcon(icon, mask, key .. ".icon"))
        if square then
            E.CropIcon(icon, key .. ".icon")
            for _, k in ipairs({ "SlotBackground", "SlotArt" }) do
                local r
                if pcall(function() r = btn[k] end) and r then E.Neutralize(r, key .. "." .. k) end
            end
            for _, getter in ipairs({ "GetNormalTexture", "GetCheckedTexture" }) do
                if type(btn[getter]) == "function" then
                    local ok, tex = pcall(btn[getter], btn)
                    if ok and tex then E.Neutralize(tex, key .. "." .. getter) end
                end
            end
            E.ButtonStates(btn, key)
            local ov = E.Overlay(btn, {
                key = key .. ".border",
                levelOffset = 1,
                skipEdges = i > 1 and { "TOP" } or nil,
            })
            E.Paint(ov, { 0, 0, 0, 0 }, T.border)
        end
    end
end

local function Apply()
    for _, name in ipairs(BUTTONS) do
        local btn = _G[name]
        -- 第九輪：「收取全部」primary（它取代暴雪那顆單獨的主按鈕）；
        -- 開啟／返回（對勾選信件的一對平行操作）與轉寄 secondary
        if btn then
            Skin.Button(btn, name, {
                variant = name ~= "PostalOpenAllButton" and "secondary" or nil,
            })
        end
    end
    for _, name in ipairs(ICON_BUTTONS) do
        local btn = _G[name]
        -- 2026-12-19 使用者要求：▼ 換成套組的樣子。原本只把暴雪那張立體小箭頭
        -- （`UI-ChatIcon-ScrollDown-*`，圓角底＋金箭頭）染暗，看起來還是原生按鈕；
        -- 改成跟收件匣翻頁鈕同一套：素材整組中和、自己畫 ⌄ 線條圖記，三態交給引擎。
        if btn then
            Skin.IconButton(btn, name, {
                inset = 4,
                glyph = "chevronDown",
                glyphColor = T.textDim,
                trackEnabled = true,
            })
        end
    end
    SkinQuickAttach()
    for i = 1, CHECKBOXES do
        local cb = _G["PostalInboxCB" .. i]
        if cb then Skin.CheckBox(cb, "PostalInboxCB" .. i) end
    end

    -- 「開啟／返回」置中（2026-09-24 使用者要求，實機擷圖整組偏右）
    --
    -- 原因：Postal 把兩顆錨在 **`InboxFrame` 的 TOP**（Postal/Modules/Select.lua:92,103：
    --   開啟 `RIGHT → InboxFrame TOP 0,-42`、返回 `LEFT → InboxFrame TOP 5,-42`），
    --   但 `InboxFrame` 是舊版寬度 384、錨在 `MailFrame` 的 TOPLEFT
    --   （Blizzard_MailFrame/MailFrame.xml:288-291），比可見的 `MailFrame` 寬 ⇒ 中心偏右約 23。
    -- 做法：`Engine.ShiftRoot`（重錨的唯一例外）把**同名錨點**改掛到 `MailFrame` 的 TOP，
    --   兩顆各離中線 3（原本間距 5 ⇒ 6，對稱）。y 照 Postal 原值 -42。
    --   * Postal 只在 `OnEnable` 建立時錨一次、之後零處重設或讀回這兩顆的位置（grep 過）⇒ 撐得住；
    --     它是 Postal 建的框、不在任何 secure 路徑上。
    --   * `db.relayout = false` 整批關；戰鬥中 ShiftRoot 自己回 false（伴隨輪本來就過戰鬥閘）。
    local mail = _G.MailFrame
    if mail then
        local open, ret = _G.PostalSelectOpenButton, _G.PostalSelectReturnButton
        if open then E.ShiftRoot(open, "RIGHT", mail, "TOP", -3, -42, "PostalSelectOpenButton") end
        if ret then E.ShiftRoot(ret, "LEFT", mail, "TOP", 3, -42, "PostalSelectReturnButton") end
    end

    -- 「收取全部」＋它右邊的 ▼ 整組置中（2026-12-19 使用者要求，實機擷圖按鈕左緣壓到「上頁」）
    --
    -- 原因：Postal 錨的是 `CENTER → InboxFrame TOP -36,-399`（Modules/OpenAll.lua:98-102，
    --   frFR 是 -46），寬 120 ⇒ 按鈕佔 x ∈ [-96, 24]，左邊離翻頁鈕的「上頁」太近；
    --   中文字大，字尾就被按鈕蓋住。右邊到「繼續」之間反而空著一大段。
    -- 做法：`Engine.ShiftRoot` 同名錨點改掛 `MailFrame` 的 TOP、x 改 -12：
    --   按鈕 [-72, 48] ＋ ▼ 的可見方塊 [50, 72]（▼ 錨在按鈕 RIGHT -2、30 寬、皮內縮 4）
    --   ⇒ 整組 [-72, 72] 對稱於視窗中線，跟上面的「開啟／返回」同一條中線。y 照 Postal 原值。
    --   * 相對框從 `InboxFrame` 換成 `MailFrame`：12.1.7 起 `InboxFrame` 鋪滿 `MailFrame`
    --     （MailFrame.xml:291-295），兩者的 TOP 同一點；更早的版本 `InboxFrame` 比視窗寬，
    --     掛 `MailFrame` 才是真的中線（同「開啟／返回」那一段）。
    --   * Postal 只在建立時錨一次、之後零處重設或讀回（grep 過）；▼ 錨在這顆上，跟著走。
    if mail then
        local openAll = _G.PostalOpenAllButton
        if openAll then E.ShiftRoot(openAll, "CENTER", mail, "TOP", -12, -399, "PostalOpenAllButton") end
    end

    -- 收件人欄的 ▼ 貼回輸入框右邊（2026-11-22 使用者要求，實機擷圖它飄到「郵資」的銅幣上）
    --
    -- 原因：Postal 錨的是 `LEFT → SendMailNameEditBox 的 RIGHT -2,+2`（Modules/BlackBook.lua:42），
    --   也就是跟著 EditBox 的**框**走；但輸入框的視覺寬度是 XML 寫死的三張切片
    --   （x ∈ [-8, 108]，見 `Skins/Mail.lua` 的 `NAME_BOX_POINTS`），框比美術寬的時候
    --   ▼ 就離開輸入框、撞上右邊的郵資。
    -- 做法：`Engine.ShiftRoot` 同名錨點改掛輸入框的 **TOPLEFT**，照美術矩形算：
    --   x = 108（美術右緣）＋ 2（間距）− 4（`IconButton` 的 inset）＝ 106；
    --   y = -12（美術 y ∈ [-2, -22] 的中線）。
    --   * Postal 只在建立時錨一次、之後零處重設或讀回（grep 過）；是 Postal 建的框。
    local book, nameBox = _G.Postal_BlackBookButton, _G.SendMailNameEditBox
    if book and nameBox then
        -- ⚠ 搬過來之後它落在 EditBox 的**框**裡（框比美術寬，上面那段的同一件事），
        --   兩個是 `SendMailFrame` 底下同層級的兄弟、EditBox 吃滑鼠 ⇒ 實機點不到（2026-11-22）。
        --   搬成功才墊高到 EditBox 之上。
        if E.ShiftRoot(book, "LEFT", nameBox, "TOPLEFT", 106, -12, "Postal_BlackBookButton") then
            E.RaiseAbove(book, nameBox, "Postal_BlackBookButton")
        end
    end
end

E.AddCompanion("mail", {
    event    = "MAIL_SHOW",
    addonKey = "postal",
    apply    = Apply,
})
