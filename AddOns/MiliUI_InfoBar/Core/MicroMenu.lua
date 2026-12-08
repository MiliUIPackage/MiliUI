------------------------------------------------------------
-- 微型選單區塊：secure 點擊轉發 ＋ 暴雪那排的 secure hider
--
-- 做法照 EllesmereUI DataBars 的 micromenu 區塊（tmp/ 裡研究過的那份）：
--
-- 1. 每顆自製按鈕是 SecureActionButtonTemplate，*type1 = "macro"、
--    *macrotext1 = "/click <暴雪 MicroButton 的名字>"。點我們的按鈕＝secure 的巨集
--    處理器去按暴雪按鈕，戰鬥中的行為跟原廠一模一樣（天賦、角色資訊照樣打得開）。
--    ⚠ 12.1 起天賦／法術書**必須**走 secure 轉發：addon Lua 直接開視窗會污染框架，
--    之後 SetCooldown 吃到秘密值就崩。
--    ⚠⚠ 而且**不能用 `*clickbutton1 = 框`**（第一版就是這樣寫的）：框參照型的屬性
--    引擎沒辦法像字串那樣複製成乾淨的值，讀回來就是髒的，轉發出去的點擊整段帶
--    InfoBar 的 taint —— 效果跟 addon Lua 直接開視窗一樣糟，只是堆疊上看不到我們。
--    2026-09-07 taint.log 抓到的，見方塊建立處的說明。
--    跟 EUI 不同的刻意決定：不掛戰鬥鎖（他們戰鬥中把 *type1 卸掉），
--    因為「戰鬥中能點開天賦／換擲骰」正是這條資訊列要解的需求。
--
-- 2. 隱藏暴雪那排不能從 insecure 程式 :Hide()——MicroMenuContainer 是
--    Edit Mode 管理框，會污染 managed frame system（症狀：之後離開載具時
--    ActionBarController_UpdateAll 被封鎖）。用 SecureHandlerStateTemplate
--    的 _onstate-vis 在 secure 環境裡執行。driver 註冊的是**常數**狀態，
--    snippet 只跑一次不會重新求值，所以外力（載入畫面、編輯模式）把它
--    Show 回來時要靠呼叫端傳 force 重推修復。
--
-- ⚠ 區域變數不要叫 MicroMenu：暴雪在 DF 之後有一個全域框就叫這個名字，
--    遮蔽掉會讓 hider 的目標清單拿到我們自己的 table。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W

ns.MicroMenu = {}
local MM = ns.MicroMenu

------------------------------------------------------------
-- 按鈕定義（順序即顯示順序）
--
-- label 走暴雪的全域字串（各語系免費），沒有合適全域的才用自己的語系 key。
-- globals 是候選清單，第一個存在的全域勝出；整串都不存在就跳過這顆
-- （例如某版本沒有 HousingMicroButton），跨版本才不會炸。
------------------------------------------------------------
local BUTTON_DEFS = {
    { key = "char",    label = CHARACTER_BUTTON,                 binding = "TOGGLECHARACTER0",       globals = { "CharacterMicroButton" }, portrait = true },
    { key = "prof",    label = TRADE_SKILLS,                     binding = "TOGGLEPROFESSIONBOOK",   globals = { "ProfessionMicroButton", "ProfessionsMicroButton" } },
    { key = "spell",   label = TALENTS_BUTTON,                   binding = "TOGGLESPELLBOOK",        globals = { "PlayerSpellsMicroButton", "SpellbookMicroButton", "TalentMicroButton" } },
    { key = "ach",     label = ACHIEVEMENTS,                     binding = "TOGGLEACHIEVEMENT",      globals = { "AchievementMicroButton" } },
    { key = "quest",   label = QUEST_LOG,                        binding = "TOGGLEQUESTLOG",         globals = { "QuestLogMicroButton" } },
    { key = "guild",   label = GUILD_AND_COMMUNITIES or GUILD,   binding = "TOGGLEGUILD",            globals = { "GuildMicroButton" } },
    { key = "lfg",     label = DUNGEONS_BUTTON,                  binding = "TOGGLEGROUPFINDER",      globals = { "LFDMicroButton" } },
    { key = "housing", label = HOUSING_MICRO_BUTTON,             binding = "TOGGLEHOUSINGDASHBOARD", globals = { "HousingMicroButton" } },
    { key = "pet",     label = COLLECTIONS,                      binding = "TOGGLECOLLECTIONS",      globals = { "CollectionsMicroButton" } },
    { key = "journal", label = ADVENTURE_JOURNAL,                binding = "TOGGLEENCOUNTERJOURNAL", globals = { "EJMicroButton" } },
    { key = "shop",    label = BLIZZARD_STORE,                   binding = nil,                      globals = { "StoreMicroButton" } },
    { key = "help",    label = HELP_BUTTON,                      binding = nil,                      globals = { "HelpMicroButton" } },
    -- menu 不走 /click 轉發：MainMenuMicroButtonMixin:OnClick 第一行就是 IsMouseOver() 閘
    -- （Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.lua），secure 轉發時
    -- 滑鼠不在被藏起來的原鈕身上，點擊被整顆吃掉。改走 _onclick snippet，見方塊建立處。
    { key = "menu",    label = MAINMENU_BUTTON,                  binding = "TOGGLEGAMEMENU",         globals = { "MainMenuMicroButton" }, snippet = true },
}

MM.BUTTON_DEFS = BUTTON_DEFS

------------------------------------------------------------
-- 永恆版的按鈕組（Blizzard_MicroMenu/Camelot/MicroMenuContainerOverrides.lua 的
-- GenerateButtonInfos）：法術書與天賦分開兩顆（SpellbookMicroButton／TalentMicroButton），
-- 合併的 PlayerSpellsMicroButton 跟成就鈕不在那排；家園、地城手冊、商店、客服看伺服器的
-- 遊戲規則。⚠ 這些按鈕的**全域都在**（共用的 XML 一律建出來，只是沒收進那排），
-- 所以「全域存在」在永恆不能當判準——藏著的那幾顆點下去，暴雪的 OnClick 會去叫永恆
-- 根本沒載入的介面（家園就是）。改成只認暴雪那排真的收進去的：MicroMenuMixin:AddButton
-- 會寫 layoutIndex，沒收的就沒有（只讀，不寫暴雪的欄位）。
--
-- 「spell」那格在永恆對到天賦鈕（標籤本來就是 TALENTS_BUTTON），法術書與永恆獨有的
-- Legacy 鈕（LegacyMicroButton）各補一格、照暴雪那排的順序排在它前後——資訊列預設把暴雪
-- 那排藏起來，不補的話這兩個介面就只剩快捷鍵打得開。標籤用暴雪自己的全域字串；
-- 預設開關在 Config.lua。Legacy 還沒解鎖時暴雪會把原鈕停用，轉發過去的點擊照樣沒反應。
------------------------------------------------------------
if ns.IS_FOREVER then
    for i, def in ipairs(BUTTON_DEFS) do
        if def.key == "spell" then
            def.globals = { "TalentMicroButton" }
            def.binding = "TOGGLETALENTS"
            table.insert(BUTTON_DEFS, i + 1, { key = "legacy", label = LEGACY_BUTTON,
                binding = "TOGGLELEGACYSYSTEM", globals = { "LegacyMicroButton" } })
            table.insert(BUTTON_DEFS, i, { key = "spellbook", label = SPELLBOOK_ABILITIES_BUTTON,
                binding = "TOGGLESPELLBOOK", globals = { "SpellbookMicroButton" } })
            break
        end
    end
end

local function ResolveMicroButton(def)
    for _, name in ipairs(def.globals) do
        local ref = _G[name]
        if ref and (not ns.IS_FOREVER or ref.layoutIndex ~= nil) then return ref end
    end
end
-- 設定頁（Options/Tab_Micro.lua）在永恆只列解得出來的按鈕
MM.Resolve = ResolveMicroButton

------------------------------------------------------------
-- 圖示：從暴雪按鈕身上「抄」而不是自備圖檔
--
-- 12.x 的微型按鈕每顆是一張 atlas，執行期讀 GetNormalTexture():GetAtlas()
-- 就拿得到，改版換圖也自動跟上。單色風格＝同一張圖 SetDesaturated(true)
-- 再上灰／職業色；官方彩色風格＝原圖直出。什麼都讀不到就退回字母。
------------------------------------------------------------
local function DiscoverIcon(def, ref)
    if def.portrait then return { mode = "portrait" } end
    local nt = ref.GetNormalTexture and ref:GetNormalTexture()
    local atlas = nt and nt.GetAtlas and nt:GetAtlas()
    if atlas and atlas ~= "" then return { mode = "atlas", atlas = atlas } end
    local file = nt and nt:GetTexture()
    if file then return { mode = "file", file = file } end
    return { mode = "letter" }
end

-- 貼圖、尺寸、單色／彩色都在 Core/Bar.lua 的 ns.ApplyTileIcon（坐騎方塊共用同一支）
local ApplyIconStyle = ns.ApplyTileIcon

------------------------------------------------------------
-- 工具提示：只寫我們自己的字串（名稱＋快捷鍵），沒有讀受限資料，
-- 所以戰鬥中照常顯示，不用像 EUI 那樣換成戰鬥告示
------------------------------------------------------------
local function ShowTooltip(tile)
    local def = tile.def
    local _, cy = tile:GetCenter()
    local anchor = "ANCHOR_TOP"
    if cy and cy > UIParent:GetHeight() / 2 then anchor = "ANCHOR_BOTTOM" end
    GameTooltip:SetOwner(tile, anchor)
    GameTooltip:SetText(def.label or def.key, 1, 1, 1)
    if def.binding then
        local k1, k2 = GetBindingKey(def.binding)
        local keys = {}
        if k1 and k1 ~= "" then keys[#keys + 1] = GetBindingText(k1) end
        if k2 and k2 ~= "" then keys[#keys + 1] = GetBindingText(k2) end
        if #keys > 0 then
            GameTooltip:AddLine(table.concat(keys, " / "), 1, 0.82, 0)
        end
    end
    GameTooltip:Show()
end

------------------------------------------------------------
-- 通知鏡射：暴雪原鈕的閃爍搬到我們的方塊上
--
-- 原鈕被藏起來之後，暴雪畫在它身上的提示（有人申請入隊、法術書有新東西、
-- 公會有未讀）玩家就看不到了。
--
-- 掛的是**全域函式** MicroButtonPulse / MicroButtonPulseStop
-- （Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.lua），不是逐一去接
-- 「哪些情境會閃」——那份清單散在十幾支暴雪檔案裡，列舉一定會漏，而且改版
-- 就過期。掛在源頭上，誰呼叫都算數。
--
-- 聲音不用管：PlaySound 跟框的顯示狀態無關，照樣會響（唯一的例外是排隊眼睛，
-- 它的音效綁在自己的動畫上，所以上面的 hider 不碰它）。
------------------------------------------------------------
local refToTile = {}          -- 暴雪原鈕 → 我們的方塊
local ourTiles = {}           -- 我們的方塊（集合），診斷時用來認出「已經重錨過了」
local pulseHooked = false

local function EnsurePulseTexture(tile)
    if tile.pulseTex then return tile.pulseTex end
    local t = ns.P.NoSnap(tile:CreateTexture(nil, "OVERLAY", nil, 7))   -- 蓋滿方塊、跟 1px 邊相接
    t:SetAllPoints()
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetAlpha(0)
    t:Hide()
    local ag = t:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(0.4)
    a:SetDuration(0.6)
    t.anim = ag
    tile.pulseTex = t
    return t
end

local function SetTilePulsing(tile, on)
    if not tile then return end
    if on then
        local t = EnsurePulseTexture(tile)
        t:SetVertexColor(ns.W.Accent(1))
        t:Show()
        t.anim:Play()
    elseif tile.pulseTex then
        tile.pulseTex.anim:Stop()
        tile.pulseTex:SetAlpha(0)
        tile.pulseTex:Hide()
    end
end

local function EnsurePulseHooks()
    if pulseHooked then return end
    if not (_G.MicroButtonPulse and _G.MicroButtonPulseStop) then return end
    pulseHooked = true
    hooksecurefunc("MicroButtonPulse", function(btn)
        local t0 = ns.Perf.Begin()
        SetTilePulsing(refToTile[btn], true)
        ns.Perf.End("hook MicroButtonPulse", t0)
    end)
    hooksecurefunc("MicroButtonPulseStop", function(btn)
        local t0 = ns.Perf.Begin()
        SetTilePulsing(refToTile[btn], false)
        ns.Perf.End("hook MicroButtonPulseStop", t0)
    end)
end

------------------------------------------------------------
-- 教學提示鏡射（「你還有尚未選用的天賦」那種黃色泡泡）
--
-- 暴雪把提示錨在**原鈕**上：MainMenuMicroButton_ShowAlert 裡是
-- `HelpTip:Show(UIParent, info, microButton)`（MainMenuBarMicroButtons.lua）。
-- 原鈕被藏起來但位置還在畫面右下角，提示就飛到那裡，跟資訊列完全對不上。
--
-- ⚠⚠ 第一版（2026-08-29 ~ 09-07）是把暴雪那顆提示的 `relativeRegion`／
-- `info.targetPoint` 改成指向我們的方塊，再讓它自己重錨。**這就是整個套組
-- 「快捷列 SetCooldown 秘密值／戰鬥中 SetShown 被擋、全記在 InfoBar 頭上」的根**：
--
--   Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame.lua:41
--     OnShow → PlayerSpellsMicroButton:EvaluateAlertVisibility()   收掉那顆提示
--   Blizzard_SharedXML/HelpTip.lua:408
--     OnHide → local relativeRegion = self.relativeRegion            ← 我們寫的欄位
--
-- 天賦視窗一開，暴雪在同一條執行流程裡讀到我們寫的欄位，從那一行起整條都是
-- InfoBar 的：SetTab 的 SetShown（戰鬥中打不開）、之後 ESC 關窗把所有快捷列的
-- 格子收起來、每顆按鈕永久染髒。只在「有未用天賦點、提示正顯示」時發生 ⇒ 隨機。
-- 2026-09-07 taint.log ＋ /cdprobe scan 抓到的。
--
-- 所以現在的規則：**對暴雪的提示框只讀不寫，也不呼叫 HelpTip 的任何 API**
-- （Show／Hide／Acknowledge 都會在我們的執行流程裡寫它的 pool 與 FrameWatcher）。
--   · 文字從 `frame.info.text` 讀出來，畫在自己的泡泡上、錨在自己的方塊上
--   · 暴雪那顆用 SetAlpha(0) ＋ EnableMouse(false) 讓它隱形——純 C 端的 widget
--     狀態，taint 不追蹤；Release 掛勾把它還原，pool 重用時才不會看不見
--   · 泡泡的叉叉走 SetCVarBitfield 直接記「已看過」（HelpTip 自己的
--     HandleAcknowledge 也是這一行），暴雪那顆留給它自己的生命週期收
-- 掛勾全是 hooksecurefunc 的後置勾，本體只做讀取、自己的框、C 端呼叫。
------------------------------------------------------------
local helpTipHooked = false
local dimmed = setmetatable({}, { __mode = "k" })   -- 被我們隱形的暴雪提示框
local acked = {}                                    -- 已按過叉叉的提示文字（本場）
-- 自己的泡泡：每顆方塊各一顆（暴雪的微型按鈕提示本來一次只顯示一顆，但判準是
-- 「錨在哪顆原鈕」，不是列舉提示種類——專業／天賦／PvP 點數／成就／收藏／公會／地城
-- 都走同一支 MainMenuMicroButton_ShowAlert，兩顆同時在也各自接得住）
local bubbles = {}                                  -- tile → 泡泡框

-- 這顆暴雪提示對應到我們哪一顆方塊（只讀）
local function TileForTip(frame)
    local rr = frame.relativeRegion
    return rr and refToTile[rr] or nil
end

local function Dim(frame)
    if dimmed[frame] then return end
    dimmed[frame] = true
    frame:SetAlpha(0)
    frame:EnableMouse(false)
    if frame.CloseButton then frame.CloseButton:EnableMouse(false) end
end

local function Undim(frame)
    if not dimmed[frame] then return end
    dimmed[frame] = nil
    frame:SetAlpha(1)
    frame:EnableMouse(true)
    if frame.CloseButton then frame.CloseButton:EnableMouse(true) end
end

local function AcknowledgeInfo(info)
    if info and info.cvarBitfield and info.bitfieldFlag then
        SetCVarBitfield(info.cvarBitfield, info.bitfieldFlag, true)
    end
end

local BUBBLE_W, BUBBLE_PAD = 260, 8

local function EnsureBubble(tile)
    local b = bubbles[tile]
    if b then return b end
    b = W.CreateFrame(nil, UIParent)
    b:SetFrameStrata("DIALOG")
    b:SetClampedToScreen(true)
    W.Stylize(b, { 0, 0, 0, 0.85 }, { W.Accent(1) })

    local text = b:CreateFontString(nil, "OVERLAY")
    text:SetFont(ns.LOCALE_FONT, 12, "")
    text:SetTextColor(1, 1, 1)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetWidth(BUBBLE_W - BUBBLE_PAD * 2 - 18)
    text:SetPoint("TOPLEFT", b, "TOPLEFT", BUBBLE_PAD, -BUBBLE_PAD)
    b.text = text

    local close = CreateFrame("Button", nil, b)
    close:SetSize(16, 16)
    close:SetPoint("TOPRIGHT", b, "TOPRIGHT", -4, -4)
    local x = close:CreateFontString(nil, "OVERLAY")
    x:SetFont(ns.LOCALE_FONT, 14, "")
    x:SetPoint("CENTER")
    x:SetText("×")
    x:SetTextColor(1, 0.82, 0)
    close:SetScript("OnEnter", function() x:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function() x:SetTextColor(1, 0.82, 0) end)
    close:SetScript("OnClick", function()
        if b.info then
            AcknowledgeInfo(b.info)
            if b.info.text then acked[b.info.text] = true end
        end
        b:Hide()
    end)
    b.close = close
    b:Hide()
    bubbles[tile] = b
    return b
end

local function ShowBubbleFor(tile, info)
    local b = EnsureBubble(tile)
    b.info = info
    b.text:SetText(info.text or "")
    b:SetSize(BUBBLE_W, math.ceil(b.text:GetStringHeight() + BUBBLE_PAD * 2))
    b:ClearAllPoints()
    local _, cy = tile:GetCenter()
    if cy and cy > UIParent:GetHeight() / 2 then
        b:SetPoint("TOP", tile, "BOTTOM", 0, -6)
    else
        b:SetPoint("BOTTOM", tile, "TOP", 0, 6)
    end
    b:Show()
end

local function HideAllBubbles()
    for _, b in pairs(bubbles) do b:Hide() end
end

-- 把現況對齊。只讀暴雪的 pool，不寫它任何東西。
--   · 不藏原廠那排：全部還原、泡泡收掉
--   · 藏著：每一顆錨在「我們有顯示的方塊」對應原鈕上的暴雪提示 → 原泡泡隱形、
--     方塊上開自己的泡泡。方塊被使用者藏掉的那顆**不動**：留著暴雪的原泡泡
--     （位置會對不上，但總比整顆提示消失好），也不隱形它。
local function SyncBubble()
    local pool = HelpTip and HelpTip.framePool
    if not (pool and pool.EnumerateActive) then return end
    if not ns.GetDB().hideBlizzard then
        for frame in pairs(dimmed) do Undim(frame) end
        HideAllBubbles()
        return
    end
    local shown = {}                       -- tile → 這一輪有鏡射到
    for frame in pool:EnumerateActive() do
        local tile = TileForTip(frame)
        if tile then
            local info = frame.info
            if tile:IsShown() and info and info.text then
                Dim(frame)
                if not acked[info.text] and not shown[tile] then
                    ShowBubbleFor(tile, info)
                    shown[tile] = true
                end
            else
                Undim(frame)               -- 方塊藏著就把原泡泡還給暴雪
            end
        end
    end
    for tile, b in pairs(bubbles) do
        if not shown[tile] then b:Hide() end
    end
end
MM.SyncHelpBubble = SyncBubble

local function EnsureHelpTipHook()
    if helpTipHooked then return end
    local pool = HelpTip and HelpTip.framePool
    if not (HelpTip and HelpTip.Show and pool and pool.EnumerateActive) then return end
    helpTipHooked = true
    -- 後置勾：暴雪做完、taint 已還原，我們的本體丟到下一幀再同步
    -- （方塊排完位置錨點才有效；也順便完全脫離觸發那次 Show 的暴雪堆疊）
    local function Resync() ns.NextFrame("helptip-sync", SyncBubble) end
    hooksecurefunc(HelpTip, "Show", Resync)
    hooksecurefunc(HelpTip, "Hide", Resync)
    hooksecurefunc(HelpTip, "HideAllSystem", Resync)
    hooksecurefunc(HelpTip, "Acknowledge", Resync)
    hooksecurefunc(HelpTip, "AcknowledgeSystem", Resync)
    -- 回 pool 前立刻還原隱形：同一幀就可能被別的系統 Acquire 回去用
    hooksecurefunc(HelpTip, "Release", function(_, frame)
        if frame then Undim(frame) end
        Resync()
    end)
end

------------------------------------------------------------
-- /mib debug 用的現場報告
------------------------------------------------------------
local function FrameName(f)
    if not f then return "nil" end
    if f.GetName and f:GetName() then return f:GetName() end
    return "(無名框)"
end

function MM.DebugInfo()
    print("  hideBlizzard：" .. tostring(ns.GetDB().hideBlizzard)
        .. "　HelpTip 掛勾：" .. (helpTipHooked and "已掛" or "沒掛"))
    local n = 0
    for _ in pairs(refToTile) do n = n + 1 end
    print("  refToTile 登記了 " .. n .. " 顆原鈕")
    local pool = HelpTip and HelpTip.framePool
    if not (pool and pool.EnumerateActive) then
        print("  HelpTip.framePool：讀不到（這就是掛勾失敗的原因）")
        return
    end
    local function Pos(f)
        if not (f and f.GetLeft and f:IsRectValid()) then return "座標讀不到" end
        return string.format("x=%d y=%d 顯示=%s",
            math.floor(f:GetLeft() or 0), math.floor(f:GetTop() or 0), tostring(f:IsShown()))
    end

    local any = false
    for frame in pool:EnumerateActive() do
        any = true
        local rr = frame.relativeRegion
        local state
        if rr and refToTile[rr] then
            state = dimmed[frame] and "|cff33ff66已鏡射到資訊列（原泡泡隱形）|r"
                                   or "|cffff9900錨在暴雪原鈕上，尚未鏡射|r"
        else
            state = "跟資訊列無關，不動它"
        end
        local text = frame.info and frame.info.text or frame.lastInfoText or "?"
        if #text > 18 then text = text:sub(1, 18) .. "…" end
        print("  提示「" .. text .. "」" .. state)
        print("      錨在 " .. FrameName(rr) .. "（" .. Pos(rr) .. "）")
        print("      暴雪泡泡 " .. Pos(frame))
    end
    if not any then print("  現役提示：沒有") end
    local shownBubbles = 0
    for tile, b in pairs(bubbles) do
        if b:IsShown() then
            shownBubbles = shownBubbles + 1
            print("  自己的泡泡（" .. FrameName(tile) .. "）" .. Pos(b))
        end
    end
    if shownBubbles == 0 then print("  自己的泡泡：沒顯示") end
end

------------------------------------------------------------
-- 右鍵選單（共用層 W.Menu）：進設定的捷徑＋隱藏這一顆。
-- 「隱藏」跟一般項目用分隔線隔開、不放第一個（選單設計標準）；
-- 藏掉之後的救回路徑就是上面那條「開啟設定」。
------------------------------------------------------------
local function ShowButtonMenu(tile)
    GameTooltip:Hide()
    local def = tile.def
    W.Menu.Show({
        { isTitle = true, text = L["ADDON_NAME"] },
        {
            text = L["MENU_OPEN_SETTINGS"],
            onClick = function() ns.OpenSettings("micro") end,
        },
        { isSeparator = true },
        {
            text = L["MENU_HIDE_BUTTON"]:format(def.label or def.key),
            onClick = function()
                ns.GetDB().micro[def.key] = false
                ns.ApplyAll()
            end,
        },
    }, tile)
end

------------------------------------------------------------
-- 區塊實例
------------------------------------------------------------
ns.Blocks = ns.Blocks or {}

ns.Blocks.micromenu = {}
function ns.Blocks.micromenu.create()
    local inst = { tiles = {}, buttons = {} }

    for _, def in ipairs(BUTTON_DEFS) do
        local ref = ResolveMicroButton(def)
        if ref then
            local tile = ns.CreateTile("MiliUIInfoBar_Micro_" .. def.key, {
                clickable = true,
                template  = def.snippet and "SecureHandlerClickTemplate" or "SecureActionButtonTemplate",
            })
            tile.def = def

            if def.snippet then
                -- 遊戲選單：沒有任何 secure 入口可以轉發 —— 全暴雪原始碼只有 ESC 綁定與原鈕
                -- 那個 IsMouseOver 閘兩條路，而「點擊 → 觸發按鍵綁定」沒有 secure 動作可用
                -- （RunBinding／ToggleGameMenu 由插件呼叫＝髒的，戰鬥中還會被下面那道閘擋）。
                -- 2026-09-21 查過。所以在 _onclick snippet 裡直接 Show／Hide GameMenuFrame：
                -- restricted 環境的執行是乾淨的 ⇒ OnShow → InitButtons 建出來的每顆選單按鈕
                -- （編輯模式、選項…）都不帶我們的 taint。
                --
                -- ⚠ 插件 Lua 自己開的兩條死路（都實測過）：
                --   ToggleFrame／ShowUIPanel／HideUIPanel —— UIParentPanelManager 的
                --     CheckProtectedFunctionsAllowed 寫死「戰鬥中不准插件開關 UI 面板」，直接
                --     return 並印一次「介面功能因插件而失效」，**taint.log 不記**，之後連訊息
                --     都沒有 ⇒ 症狀是「點了沒反應」。
                --   GameMenuFrame:Show() —— 開得起來，但那一趟選單的每顆按鈕都是髒的
                --     （從那裡進編輯模式＝用插件的身分進編輯模式）。
                --
                -- restricted 環境戰鬥中只拿得到**保護框**的 handle（RestrictedFrames.lua 的
                -- GetHandleFrame：非保護框 ＋ InCombatLockdown ⇒ "Invalid frame handle"）。
                -- GameMenuFrame 原廠不是保護框，所以掛一個 1×1 的 secure 空框在它底下 ——
                -- 父框底下有保護框就是隱式保護框，snippet 戰鬥內外都能合法開關它，一條路到底。
                -- （TeleportMenu 的傳送按鈕本來就會讓它變保護框，但要等第一次開選單才建，
                -- reload 後直接進戰鬥就還不是；這裡只是把那個狀態變成從登入起就確定。）
                -- ⚠ 這顆空框上**一個欄位都不要寫**，包括 ignoreInLayout：GameMenuFrame 是 layout
                -- frame，Layout() 會逐一讀每個子框的 ignoreInLayout／layoutIndex
                -- （LayoutFrame.lua AddLayoutChildren）。我們寫的值是髒的，一讀到整趟 Layout 就染成
                -- InfoBar ⇒ 接下來的 GameMenuFrame:SetSize() 戰鬥中被擋（它現在是保護框），
                -- 連 ESC 開的也中。不寫的話讀到的是乾淨的 nil，而且沒有 layoutIndex 的子框
                -- 本來就不會被排進版面。2026-09-21 taint.log 實測。
                if GameMenuFrame then
                    local protector = CreateFrame("Frame", nil, GameMenuFrame, "SecureFrameTemplate")
                    protector:SetSize(1, 1)
                    protector:SetPoint("CENTER")
                    SecureHandlerSetFrameRef(tile, "gamemenu", GameMenuFrame)
                end
                tile:SetAttribute("_onclick", [[
                    if button == "RightButton" then
                        self:CallMethod("OnTileRightClick")
                    elseif button == "LeftButton" then
                        local menu = self:GetFrameRef("gamemenu")
                        -- 保險：萬一不是保護框（protector 沒建成），戰鬥中碰它會報錯，寧可不動作
                        if not menu or (PlayerInCombat() and not menu:IsProtected()) then return end
                        if menu:IsShown() then menu:Hide(true) else menu:Show(true) end
                    end
                ]])
            else
                -- secure 點擊轉發：走 **macrotext 的 /click <名字>**，不是 clickbutton。
                --
                -- ⚠⚠ 2026-09-07 taint.log 實測：`*clickbutton1 = 框` 這條轉發出來的點擊
                -- 是**髒的**（SecureTemplates.lua:565 handler → clickbutton:Click() 整段
                -- 帶 MiliUI_InfoBar 的 taint，天賦視窗在裡面開啟就整個染髒，之後 ESC 關窗
                -- 那趟把所有快捷列格子收起來，每顆按鈕永久帶 taint ⇒ 戰鬥中 SetShown 被擋、
                -- UpdateCooldown 的 SetCooldown 吃秘密值就炸）。原因：字串型屬性引擎會複製成
                -- 乾淨的值，**框物件參照沒辦法複製**，插件端 SetAttribute 寫進去的參照讀回來
                -- 就是髒的。/click 吃的是名字字串，屬性乾淨、由 secure 的巨集處理器去按。
                -- MiliUI_UnitFrames 的右鍵選單 proxy 同一招（Core/UnitFrame.lua，12.1 實測）。
                -- useOnKeyDown=false —— 沒有這行，ActionButtonUseKeyDown 這個 CVar
                -- 會讓 secure handler 只認 key-down，把我們的 AnyUp 點擊丟掉
                tile:SetAttribute("*type1", "macro")
                tile:SetAttribute("*macrotext1", "/click " .. ref:GetName())
                tile:SetAttribute("useOnKeyDown", false)
            end

            local icon = tile:CreateTexture(nil, "OVERLAY")
            icon:SetPoint("CENTER")
            tile.icon = icon
            tile.iconInfo = DiscoverIcon(def, ref)

            if tile.iconInfo.mode == "letter" then
                local fs = tile:CreateFontString(nil, "OVERLAY")
                fs:SetFont(ns.LOCALE_FONT, 12, "")
                fs:SetPoint("CENTER")
                local label = def.label or def.key
                fs:SetText(label:sub(1, (label:byte(1) or 0) > 127 and 3 or 1))
                tile.letter = fs
            end

            -- 右鍵＝選單。secure 方塊不能在 OnClick 上直接掛 Lua（會把左鍵的 secure 轉發
            -- 一起染髒），走 Core/Bar.lua 的 ns.SecureRightClick（WrapScript ＋ CallMethod）；
            -- 遊戲選單那顆的 OnClick 整個就是 snippet，右鍵在裡面 CallMethod 回來
            if def.snippet then
                function tile:OnTileRightClick()
                    xpcall(ShowButtonMenu, ns.ReportError, self)
                end
            else
                ns.SecureRightClick(tile, ShowButtonMenu)
            end

            tile:HookScript("OnEnter", function(self)
                ns.TintTileIcon(self, true)
                ShowTooltip(self)
            end)
            tile:HookScript("OnLeave", function(self)
                ns.TintTileIcon(self, false)
                GameTooltip:Hide()
            end)

            refToTile[ref] = tile
            ourTiles[tile] = true
            inst.buttons[def.key] = tile
            inst.tiles[#inst.tiles + 1] = tile
        end
    end

    function inst:Update()
        local db = ns.GetDB()
        for key, tile in pairs(self.buttons) do
            tile._blockHidden = not db.micro[key]
            tile.desiredW = db.height          -- 正方形
            ApplyIconStyle(tile)
        end
        -- 方塊排完位置才有效的錨點：延到下一幀同步鏡射的泡泡
        -- （登入當下就掛著的提示不會再有 Show 呼叫，也靠這一趟接住）
        ns.NextFrame("helptip-sync", SyncBubble)
    end

    function inst:Enable()
        EnsurePulseHooks()
        EnsureHelpTipHook()
        -- 頭像要跟著換裝／換形象更新；別的圖示是 atlas，不會變
        -- RegisterUnit：C 端只送玩家的；arg1 可能是秘密字串，不拿來比
        ns.Events.RegisterUnit("UNIT_PORTRAIT_UPDATE", "player", "micromenu", function()
            local tile = inst.buttons.char
            if tile and not tile._blockHidden then ApplyIconStyle(tile) end
        end)
        ns.Events.Register("PLAYER_ENTERING_WORLD", "micromenu", function()
            local tile = inst.buttons.char
            if tile and not tile._blockHidden then ApplyIconStyle(tile) end
        end)
    end

    function inst:Disable()
        ns.Events.Unregister("UNIT_PORTRAIT_UPDATE", "micromenu")
        ns.Events.Unregister("PLAYER_ENTERING_WORLD", "micromenu")
    end

    return inst
end

------------------------------------------------------------
-- 暴雪微型選單的 secure hider
------------------------------------------------------------
local hiders = {}
local lastApplied = nil    -- 上次推的狀態（"hide"/"show"）；nil = 從來沒動過

local function GetHider(target)
    local h = hiders[target]
    if h then return h end
    if InCombatLockdown() then return nil end
    h = CreateFrame("Frame", nil, nil, "SecureHandlerStateTemplate")
    h:SetFrameRef("target", target)
    -- newstate 是 nil（重推前先清空那一步，見 UpdateBlizzardHidden）就什麼都不做
    h:SetAttribute("_onstate-vis", [[
        local target = self:GetFrameRef('target')
        if newstate == 'hide' then target:Hide() elseif newstate == 'show' then target:Show() end
    ]])
    hiders[target] = h
    return h
end

-- force：想要的狀態沒變也重推。driver 註冊的是常數狀態、snippet 不會重新求值，
-- 外力（載入畫面重置、編輯模式把它 Show 回來）造成的偏移只有重推救得回來。
function MM.UpdateBlizzardHidden(force)
    local db = ns.GetDB()
    local blockCfg = db.blocks and db.blocks.micromenu
    local hide = (db.enabled and db.hideBlizzard and blockCfg and blockCfg.enabled) and true or false

    -- 玩家從沒開過隱藏就一根手指都不碰暴雪的框：不掛 hider、不推 "show"
    if not hide and lastApplied == nil then return end

    local want = hide and "hide" or "show"
    if not force and want == lastApplied then return end
    lastApplied = want

    ns.Defer("mm-blizzhider", function()
        local targets = {}
        -- ⚠ 藏的是 MicroMenu（按鈕格），**不是** MicroMenuContainer。
        -- QueueStatusButton（排隊中的綠色眼睛）的父層就是那個容器，跟按鈕格是
        -- 兄弟——藏容器會把眼睛一起帶走，而那顆眼睛不只是顯示排隊狀態：
        -- 「有人申請入隊」的音效是掛在它的 EyeHighlightAnim 動畫迴圈的 OnLoop 上
        -- （Blizzard_QueueStatusFrame/Mainline/QueueStatusFrame.xml），動畫不跑
        -- 就連聲音都沒了。所以只藏按鈕格，眼睛留給暴雪自己管。
        if _G.MicroMenu then targets[#targets + 1] = _G.MicroMenu end
        if _G.MicroButtonAndBagsBar then targets[#targets + 1] = _G.MicroButtonAndBagsBar end
        for i = 1, #targets do
            local h = GetHider(targets[i])
            if h then
                -- ⚠ 先把 state-vis 清成 nil 再註冊。state driver 只在「算出來的值跟屬性
                -- 現值不同」時才寫屬性（SecureStateDriver.lua 的 resolveDriver），而
                -- _onstate-vis 是屬性**變了**才跑 —— 同一個 "hide" 再註冊一次是空操作，
                -- 外力把目標 Show 回來之後根本藏不回去。永恆版每次進世界都會中：
                -- MainActionBar 在 PLAYER_ENTERING_WORLD 註冊鍵鼠介面的初始化
                -- （InputUtil.RegisterMKBInit，註冊當下就執行一次），裡面直接
                -- MicroMenu:Show()（Blizzard_ActionBar/Shared/MainActionBar.lua 的
                -- MainActionBar_InitializeMKB）。清空那一步 snippet 收到 nil、不動作。
                UnregisterStateDriver(h, "vis")
                h:SetAttribute("state-vis", nil)
                RegisterStateDriver(h, "vis", want)
            end
        end
    end)
end
