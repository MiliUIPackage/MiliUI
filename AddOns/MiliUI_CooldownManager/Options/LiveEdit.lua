------------------------------------------------------------
-- 畫面編輯（2026-11-21）：設定視窗開著時，每一條「條」在它畫面上的實際位置畫一份完整的假格，玩家看著畫面直接改。
-- 2026-11-22 使用者實機後改：**一開設定視窗就是這個樣子**，不必另外按一顆鈕；那顆鈕改叫「隱藏設定介面」，
-- 只管把視窗收成一條（Options.SetCompact）讓出畫面，跟假格畫不畫無關。
--
--   LE.Active()          唯一的判準：設定視窗顯示中（收合不收合都算）且 不在暴雪編輯模式 且 不在戰鬥
--                        （InCombatLockdown()，加上自己在 PLAYER_REGEN_DISABLED 當下同步設的旗標）。
--                        假格要不要畫、真實條要不要壓、點擊層要不要讓位，全部問它
--   LE.Wants(key)        Active() 而且這條能畫假格（點擊層問這支決定讓不讓位：跟 Refresh 的先後無關）
--   LE.Suppresses(key)   這條現在真的畫著假格（Visibility.Alpha 最前面問：是 ⇒ 真實的條 alpha 0）
--   LE.Refresh()         照 Active() 建／顯示／收起每條的宿主；畫著哪幾條變了才重套 alpha、覆蓋層、點擊層
--
-- 畫什麼：就是設定頁的預覽那一套（Preview.Create 的 bare 模式）——連現在沒亮的增益、沒點的天賦、
-- 「不顯示」的格都列出來，暗格與記號的規則、左鍵開逐法術小窗（貼在那一格旁邊）、中鍵移除、拖曳排序、
-- 尾端「＋」開挑選器，都是同一份 Fill／Wire。放置目標換成本檔（BeginDrop／DropTargetAtCursor／
-- ButtonAtCursor／EndDrop，跟左欄 ns.Sidebar 同名同語意）：拖到**另一條的假格區**上＝搬到那一條，
-- 放不進去的照舊跳原因（Preview.DropRefusal）。
--
-- 條名籤（每條假格**左上角外側**一組「［條名］［＋］」，左緣對齊假格左緣、貼在上緣上面；HUD 皮：黑透明底、1px 職業色邊、
-- 白字、直角；「＋」＝加入法術，預覽在畫面編輯模式不畫自己的「＋」格。2026-11-22 使用者實機兩次調整：「＋」原本掛在每條
-- 右邊／下面，位置每條不同、空條那顆又跟籤不等高，很亂 ⇒ 併成一組；整組原本放左邊，會壓到左邊的單位框 ⇒ 改左上）：
--   拖＝移動那一條（EM.BeginDrag／EndDrag，同點擊層）、左鍵＝展開設定視窗並切到那一條、右鍵＝點擊層那份條選單（CL.ShowMenu）、
--   方向鍵微調（EM.KeyOfSelection 認得它）。
--   放上方的代價：條一條疊一條時，下一條的籤會壓在上一條最後一列的左下角（籤只有 18 高，使用者看過後選這個）。
--   2026-11-29 使用者看截圖說「全部同時顯示很亂」⇒ **籤平常不顯示，只在滑過那一條時出現**（條與面板同一套）：
--     * 一組籤＝LE.NewTags（條：籤＋「＋」；面板（Options/ClickLayer.lua 的點擊層）：只有籤）。籤的建構只有這一份。
--     * 判定由一顆輪詢框（0.05 秒一拍、只在 Active 時跑）統一做：滑鼠在那一條的區域（假格框／點擊層）或籤上 ⇒ 熱；
--       離開後再留 GRACE 秒（從條移到籤的路上不消失）。拖曳那一條、它的選單／挑選器／逐法術小窗開著的期間也算熱（Sticky）。
--       用輪詢而不是 OnEnter／OnLeave：假格每一格都自己收滑鼠，宿主收不到可靠的進出事件。
--     * 瞄準（同日實機後補）：游標離開焦點那一條、但每一拍都更靠近它的籤 ⇒ 焦點不換人，路過的別條不搶（Tick 的 aim）。
--     * 滑過提示放在整條下方（LE.PlaceTip），不蓋籤。
--     * 「拖曳會解除跟隨」不再是常駐的「!」，只在籤的滑過提示最下面（EM.AppendHint）。
--   焦點淡出（同一天第四項）：滑過的那一條（同上面的「熱」，取最近滑過的）優先，否則設定視窗目前那一頁對應的條／面板
--   （Options.HostPage 反查）就是焦點；其餘假格宿主 alpha FADE_ALPHA、真實條與面板走 Visibility 乘 LE.FadeFactor。
--   純判斷是 LE.FadeSet（離線測試）。只降 alpha、不去飽和：假格的貼圖本來就有自己的去飽和規則（沒學會的天賦），
--   面板內容很雜（暴雪 item、引擎畫的 StatusBar），逐貼圖改會跟各自的繪製打架。
--
-- 設定模式的範例（同一天第二項）：Active 的變化一律廣播 "ShowcaseChanged"（on）——施法條／專注目標施法條循環假施法
-- （本檔的 Showcase 一節）、自訂列／自訂格子把「只在生效時顯示」的冷卻列照「一直顯示」畫、下一招圖示沒有建議時畫範例法術。
--
-- 宿主：每條一個自己的框（parent UIParent、strata HIGH），裡面是 bare 預覽；預覽框錨在真實容器的
-- Bars.AnchorPoint(key) 同一點（格子座標＝Layout.Compute 的 rect 原值 ⇒ 每一格疊在真實那一格的位置）。
-- 容器被拖著走時假格跟著走。框池化、不丟（frame 刪不掉）；只在戰鬥外建、戰鬥外顯示。
-- 面板（資源條、施法條…）不畫假格，照舊蓋點擊層（點了＝展開並切頁：Options.ShowPage 收合時會先展開）。
--
-- 離開：關視窗（含 ESC）、進戰鬥、進暴雪編輯模式（收合著的視窗跟著展開）。
-- ⚠ 進戰鬥那一刻（PLAYER_REGEN_DISABLED，鎖定還沒生效）**同步**把真實條的 alpha 還回去：先設 combat 旗標
--   （Suppresses 從這一刻起回 false），當場 Visibility.ApplyAll，再收假格。Visibility 自己還有兩道戰鬥閘
--   （它的 inCombat 與 InCombatLockdown()），任何一條路讓這裡在戰鬥中還說「壓」都壓不下去。
--   脫戰（0.15 秒後，等 Visibility 自己 0.1 秒的脫戰緩衝過去）若視窗還是收合的就恢復畫面編輯。
--
-- 查清楚再決定的三件事（2026-11-21 讀碼）：
--   1. 跟著游標的自訂圖示群組（Core/Cursor.lua）：Cur.Following 在設定視窗開著時（optionsShown 旗標＋
--      panel:IsShown()）一律 false，容器回到存檔位置、不跟游標 ⇒ 收合也是「開著」，這種條照樣畫假格、照樣壓真實條。
--      錨定選單項目照每頁摘要列的規矩：跟著游標的條不列（摘要列那時是停用的）。
--   2. 可點擊的群組（Core/Clickable.lua）：secure 鈕是容器的子框（level 容器 +40），alpha 只影響畫，
--      **容器 alpha 0 之後鈕照樣收滑鼠**。條的 strata 存檔固定 MEDIUM（Core/DB.lua，設定頁沒有改它的控件），
--      假格的宿主是 HIGH ⇒ 假格整片蓋在鈕上面，點到的是假格。假格沒蓋到的地方（假格比真實格少的情況
--      不存在：假格是完整清單）理論上沒有鈕露出來。**未實機**：見回報的待驗清單。
--   3. 設定視窗的子彈窗（確認、選擇、輸入 ID、挑選器的欄位／預設清單小窗）是**對視窗置中**的（共用層
--      W.CreateConfirmPopup／CreateChoicePopup／CreateInputPopup、Picker 的三個小窗都是 SetPoint("CENTER")），
--      遮罩 SetAllPoints(視窗)。視窗收成一條之後：彈窗照樣置中在那一條上、比它高的部分上下凸出去；
--      遮罩只剩那一條大（擋不住畫面上的假格，這是可以接受的）。條貼在螢幕上下緣時凸出去的部分會被切掉
--      ⇒ 收合時把視窗的夾邊範圍上下各撐大（Options/Panel.lua 的 COMPACT_CLAMP），整條被推離邊緣、彈窗放得下。
--      不改共用層。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W, P = ns.W, ns.P

ns.LiveEdit = {}
local LE = ns.LiveEdit

local WHITE = "Interface\\BUTTONS\\WHITE8X8"
local TAG_H, TAG_PAD, TAG_GAP = 18, 6, 4
local HUD_BG, HUD_BG_HOT = 0x1A / 255, 0.2

local GRACE = 0.25          -- 滑鼠離開那一條之後籤再留幾秒（從條移到籤的路上）
local POLL = 0.05           -- 輪詢間隔
local FADE_ALPHA = 0.4      -- 非焦點的假格／條／面板
LE.FADE_ALPHA = FADE_ALPHA

local hosts = {}            -- key → { holder, pv, tag, plus, tags, edge }（池化，不丟）
LE.hosts = hosts            -- 除錯／測試用
local drawn = {}            -- key → true：這條現在畫著假格（Suppresses 看這個）
local combat = false        -- PLAYER_REGEN_DISABLED 當下同步設；脫戰 0.15 秒後清
local groups = {}           -- 所有籤組（假格宿主的、點擊層的），輪詢逐一看
LE.groups = groups
local faded = {}            -- key → true：現在淡出中（LE.FadeFactor）
local menuKey               -- 最近一次右鍵選單是哪一條開的（Sticky 用）
local SetShowcase           -- 下面「設定模式的範例」定義（Refresh／進戰鬥叫）

------------------------------------------------------------
-- 判準
------------------------------------------------------------
function LE.Active()
    if combat or InCombatLockdown() then return false end
    if ns.released then return false end
    local O = ns.Options
    local panel = O and O.panel
    if not (panel and panel:IsShown()) then return false end
    if ns.EditMode and ns.EditMode.active then return false end
    return true
end

-- 這條能不能畫假格：是條（不是面板）、容器在、不是閒置的、容器的幾何讀得到明文
-- （錨在外部單位框上、秘密錨點沿錨定鏈傳染的條：假格錨在它身上也會讀回秘密值，拖曳排序要拿格子中心做算術 ⇒ 不畫，留給點擊層）
function LE.Eligible(key)
    local p = ns.profile
    local bar = p and type(p.bars) == "table" and p.bars[key]
    if type(bar) ~= "table" then return false end
    local B = ns.Bars
    local c = B and B.Get(key)
    if not c then return false end
    if B.Dormant and B.Dormant(key) then return false end
    -- 天空騎術樣式模擬中（或真的在騎）、「藏起冷卻管理器」開著：會被藏的條連假格一起藏
    local V = ns.Visibility
    if V and V.SkyHides and V.SkyHides(key) then return false end
    local l, t = c:GetLeft(), c:GetTop()
    if ns.IsSecret(l) or ns.IsSecret(t) then return false end
    return type(l) == "number" and type(t) == "number"
end

function LE.Wants(key)
    return LE.Active() and LE.Eligible(key)
end

-- ⚠ 戰鬥中一律 false（Active 查 InCombatLockdown 與 combat 旗標；Visibility 那邊另有兩道閘）
function LE.Suppresses(key)
    return drawn[key] == true and LE.Active()
end

------------------------------------------------------------
-- 條名籤
------------------------------------------------------------
local function PaintTag(tag, hot)
    local px = P.Pixel(1)
    if tag.edgePx ~= px then
        tag.edgePx = px
        tag:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = px })
        if ns.NoSnapBackdrop then ns.NoSnapBackdrop(tag) end
    end
    local g = hot and HUD_BG_HOT or HUD_BG
    tag:SetBackdropColor(g, g, g, hot and 0.95 or 0.8)
    tag:SetBackdropBorderColor(W.Accent(1))
    tag.text:SetTextColor(1, 1, 1, hot and 1 or 0.9)
end

local function TagLabel(key)
    local O = ns.Options
    local label = O.PageTitle(key) or O.BarTitle(key)
    -- 接力對象：條名後面接「＋天空騎術」（原本寫在編輯模式覆蓋層的條名上）
    local EM = ns.EditMode
    if EM and EM.RelayLabel then label = EM.RelayLabel(key, label) end
    return label
end
LE.TagLabel = TagLabel

local function TagTip(tag, key)
    GameTooltip:SetOwner(tag, "ANCHOR_TOP")
    GameTooltip:SetText(TagLabel(key))
    GameTooltip:AddLine(L["Click to open this bar's settings."], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Right-click: more options"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Drag to move. Hold Shift to disable snapping."], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L["Hover a bar and press the arrow keys to nudge it by 1 (Shift: 10)."], 0.8, 0.8, 0.8)
    GameTooltip:Show()
    -- 「拖曳會解除跟隨 X」：設定模式不畫常駐的「!」，只在這裡（黃字＋記號）
    if ns.EditMode and ns.EditMode.AppendHint then ns.EditMode.AppendHint(tag, key) end
end

-- 這組籤拖了／方向鍵微調時動的是哪一條（點擊層：接力中的天空騎術動接力對象）
local function DragKey(g)
    return g.dragKey and g.dragKey() or g.key
end

local function NewTag(parent, g)
    local key = g.key
    local tag = CreateFrame("Button", nil, parent, "BackdropTemplate")
    tag:SetFrameLevel(parent:GetFrameLevel() + 60)
    tag:SetClampedToScreen(true)
    tag:EnableMouse(true)
    tag:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    tag:RegisterForDrag("LeftButton")
    local fs = tag:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontSmall)
    fs:SetPoint("CENTER", tag, "CENTER", 0, 0)
    fs:SetWordWrap(false)
    tag.text = fs
    tag:SetScript("OnDragStart", function()
        GameTooltip:Hide()
        if ns.EditMode and ns.EditMode.BeginDrag then ns.EditMode.BeginDrag(DragKey(g)) end
    end)
    tag:SetScript("OnDragStop", function()
        if ns.EditMode and ns.EditMode.EndDrag then ns.EditMode.EndDrag(true) end
    end)
    tag:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ns.ClickLayer and ns.ClickLayer.ShowMenu then ns.ClickLayer.ShowMenu(key, nil, self) end
            return
        end
        GameTooltip:Hide()
        ns.Options.ShowPage(key, true)          -- 收合中 ⇒ 先展開
    end)
    tag:SetScript("OnEnter", function(self)
        PaintTag(self, true)
        TagTip(self, key)
    end)
    tag:SetScript("OnLeave", function(self)
        PaintTag(self, false)
        GameTooltip:Hide()
    end)
    tag.key = key
    return tag
end

-- 「＋」（加入法術）：跟條名籤同一張皮、同高，緊貼在籤的右邊併成一組（共用中間那條邊）。
-- 每條只有這一組控件、位置都一樣（假格左邊、上緣對齊）；空條也就是「條名＋」一組，不另外冒一顆大小不同的「＋」
local function NewPlus(parent, key)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetFrameLevel(parent:GetFrameLevel() + 60)
    b:EnableMouse(true)
    b:RegisterForClicks("LeftButtonUp")
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontSmall)
    fs:SetPoint("CENTER", b, "CENTER", 0, 0)
    fs:SetText("+")
    b.text = fs
    b:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        if ns.Picker then ns.Picker.Open(key, self) end
    end)
    b:SetScript("OnEnter", function(self)
        PaintTag(self, true)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Add spells to this bar"])
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        PaintTag(self, false)
        GameTooltip:Hide()
    end)
    return b
end

-- 一組籤（條與面板共用；建構只有這一份）。平常藏著，輪詢判定滑過才顯示（見檔頭）。
--   parent    籤的父框（假格宿主／點擊層）
--   key       哪一條／面板（點擊＝切到它的頁、右鍵＝它的選單、提示寫它的名字）
--   withPlus  有「加入法術」的才給（條）
--   opts      { areas = { 命中測試的框… }, live = fn → 這組現在算不算數, busy = fn → 額外的「熱」（拖曳排序中）,
--               dragKey = fn → 拖／微調動哪一條, onHot = fn(on) 籤顯示狀態一變就叫（點擊層的滑過框） }
function LE.NewTags(parent, key, withPlus, opts)
    opts = opts or {}
    local g = { key = key, areas = opts.areas or {}, live = opts.live, busy = opts.busy,
                dragKey = opts.dragKey, onHot = opts.onHot, shown = false, lastHot = 0 }
    g.tag = NewTag(parent, g)
    g.tag:Hide()
    if withPlus then
        g.plus = NewPlus(parent, key)
        g.plus:Hide()
    end
    groups[#groups + 1] = g
    return g
end

-- 籤貼在 f 的左上角外側（左緣對齊、在上緣上面）；兩顆疊 1px，中間只有一條邊
function LE.PlaceTags(g, f)
    local tag = g.tag
    tag.text:SetText(TagLabel(g.key))
    local w = math.ceil(tag.text:GetStringWidth() or 0) + TAG_PAD * 2
    P.Size(tag, math.max(TAG_H, w), TAG_H)
    tag:ClearAllPoints()
    tag:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, TAG_GAP)
    PaintTag(tag, tag:IsMouseOver())
    local plus = g.plus
    if plus then
        P.Size(plus, TAG_H, TAG_H)
        plus:ClearAllPoints()
        plus:SetPoint("TOPLEFT", tag, "TOPRIGHT", -P.Pixel(1), 0)
        PaintTag(plus, plus:IsMouseOver())
    end
end

local function SetTagsShown(g, on)
    on = on and true or false
    if g.shown == on then return end
    g.shown = on
    g.tag:SetShown(on)
    if g.plus then g.plus:SetShown(on) end
    if not on then g.hotUntil = nil end
    if g.onHot then g.onHot(on) end
end

local function Over(f)
    return f ~= nil and f:IsVisible() and f:IsMouseOver() and true or false
end

local function AnyOver(g)
    for _, f in ipairs(g.areas) do
        if Over(f) then return true end
    end
    return Over(g.tag) or Over(g.plus)
end

-- 讀得到的明文數字才回（錨在外部單位框上的條，幾何會沿錨定鏈變成秘密值）
local function Num(v)
    if type(v) ~= "number" or (ns.IsSecret and ns.IsSecret(v)) then return nil end
    return v
end

-- 框的矩形換成 UIParent 座標 { l, r, t, b }；讀不到回 nil
local function UIRect(f)
    if not f then return nil end
    local l, r, t, b = Num(f:GetLeft()), Num(f:GetRight()), Num(f:GetTop()), Num(f:GetBottom())
    local s, us = Num(f:GetEffectiveScale()), Num(UIParent:GetEffectiveScale())
    if not (l and r and t and b and s and us) or us <= 0 then return nil end
    local k = s / us
    return { l * k, r * k, t * k, b * k }
end

-- 滑過提示的位置（假格、點擊層共用，2026-11-29 使用者實機：ANCHOR_TOP 的提示會蓋住左上角外側的條名籤）：
-- 放在 area（整條／整個面板）的**下方**、水平對齊 owner——蓋到的是下面別的條，那些本來就淡出了；
-- 下面放不下（離螢幕下緣 TIP_ROOM 以內）就改放條名籤的上面。幾何讀不到 ⇒ 退回 ANCHOR_BOTTOM
local TIP_GAP, TIP_ROOM = 4, 200
function LE.PlaceTip(owner, area)
    local o, a = UIRect(owner), UIRect(area)
    local s, us = Num(owner:GetEffectiveScale()), Num(UIParent:GetEffectiveScale())
    if not (o and a and s and us) or s <= 0 then
        GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
        return
    end
    local k = us / s                         -- UIParent 座標 → owner 自己的單位（SetPoint 的位移）
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    if a[4] >= TIP_ROOM then
        GameTooltip:SetPoint("TOP", owner, "BOTTOM", 0, -((o[4] - a[4]) * k + TIP_GAP))
    else
        GameTooltip:SetPoint("BOTTOM", owner, "TOP", 0, (a[3] - o[3]) * k + TAG_GAP + TAG_H + TIP_GAP)
    end
end

-- 朝條名籤移動中（選單瞄準）：游標到籤（含「＋」）的距離，UIParent 座標；讀不到回 nil
local function TagDistance(g)
    if not GetCursorPosition then return nil end
    local r = UIRect(g.tag)
    local us = Num(UIParent:GetEffectiveScale())
    if not (r and us) or us <= 0 then return nil end
    local pr = g.plus and UIRect(g.plus)
    if pr and pr[2] > r[2] then r[2] = pr[2] end
    local x, y = GetCursorPosition()
    x, y = x / us, y / us
    local dx = (x < r[1] and r[1] - x) or (x > r[2] and x - r[2]) or 0
    local dy = (y < r[4] and r[4] - y) or (y > r[3] and y - r[3]) or 0
    return math.sqrt(dx * dx + dy * dy)
end

-- 純函式：這一拍算不算「正朝籤靠近」（距離比上一拍短超過 AIM_EPS；任一拍讀不到 ⇒ 不算）
local AIM_EPS = 0.5
function LE.Approaching(prev, cur)
    return prev ~= nil and cur ~= nil and cur < prev - AIM_EPS
end

-- 右鍵選單是哪一條開的（點擊層／條名籤的 CL.ShowMenu、假格的格選單 Preview:CellMenu 叫）
function LE.NoteMenu(key) menuKey = key end

-- 這一條「被占用中」：拖曳它、它的選單／挑選器／逐法術小窗開著。籤與焦點都留著
local function Sticky(g)
    local key = g.key
    local EM = ns.EditMode
    local dk = EM and EM.DraggingKey and EM.DraggingKey()
    if dk ~= nil and (dk == key or dk == DragKey(g)) then return true end
    if g.busy and g.busy() then return true end
    local Pk = ns.Picker
    if Pk and Pk.Key and Pk.Key() == key then return true end
    local Pop = ns.SpellPopover
    if Pop and Pop.IsShown and Pop.IsShown() and Pop.cur and Pop.cur.key == key then return true end
    if menuKey == key and W.Menu and W.Menu.IsOpenFor and W.Menu.IsOpenFor(nil) then return true end
    return false
end

-- 方向鍵微調：游標停在哪一條的條名籤（或「＋」）上（EM.KeyOfSelection 問；不是籤回 nil）
function LE.KeyOfTag(f)
    if not f then return nil end
    for _, g in ipairs(groups) do
        if (g.tag == f or g.plus == f) and g.live and g.live() then return DragKey(g) end
    end
    return nil
end

------------------------------------------------------------
-- 焦點淡出
------------------------------------------------------------
-- 純函式：哪幾個 key 要淡出（回傳 set；空表＝全部正常）
--   keys      現在畫面上算數的條／面板（陣列）
--   hoverKey  滑過的那一個（nil ＝ 沒有）——優先
--   page      設定視窗目前那一頁（nil ＝ 沒有）
--   hostOf    key → 它的設定在哪一頁（Options.HostPage；nil ＝ 頁名就是 key）
-- 沒滑過任何東西、而且那一頁不對應任何 key（主題頁、設定檔頁…）⇒ 全部正常
function LE.FadeSet(keys, hoverKey, page, hostOf)
    local out = {}
    local function host(k) return hostOf and hostOf(k) or k end
    if hoverKey ~= nil then
        for _, k in ipairs(keys) do
            if k ~= hoverKey then out[k] = true end
        end
        return out
    end
    if page == nil then return out end
    local any = false
    for _, k in ipairs(keys) do
        if host(k) == page then any = true break end
    end
    if not any then return out end
    for _, k in ipairs(keys) do
        if host(k) ~= page then out[k] = true end
    end
    return out
end

-- 這個 key 現在的淡出係數（Visibility 乘上去；設定模式以外一律 1）
function LE.FadeFactor(key)
    if not faded[key] then return 1 end
    if not LE.Active() then return 1 end
    return FADE_ALPHA
end

local function SameSet(a, b)
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end

-- 淡出名單變了才重套：假格宿主自己 SetAlpha（自己的框），真實條與面板交給 Visibility（下一幀合併）
local function ApplyFade(set)
    if SameSet(set, faded) then return end
    faded = set
    for key, h in pairs(hosts) do
        if drawn[key] then h.holder:SetAlpha(faded[key] and FADE_ALPHA or 1) end
    end
    if ns.Visibility and ns.Visibility.Later then ns.Visibility.Later() end
end

------------------------------------------------------------
-- 輪詢（只在 Active 時跑）：籤顯示與焦點
------------------------------------------------------------
local focusG, focusDist      -- 上一拍的焦點那一組、那時游標到它的籤的距離（瞄準用）

local function Tick(now)
    local hoverG
    local keys, seen = {}, {}
    -- 瞄準：焦點那一條的籤顯示著、游標已經離開它、而且這一拍比上一拍更靠近它的籤 ⇒ 玩家正往籤移動。
    -- 這一拍它繼續當焦點，路過的別條不搶（2026-11-29 使用者實機：籤在條的左上角外側，從右邊或下面的格子過去要經過別條，
    -- 一經過焦點就換人、原本的籤在寬限結束時消失，根本點不到）。停下來或轉向（距離不再縮短）就照常換人
    local aim
    local f = focusG
    if f and f.shown and f.live and f.live() then
        local d = TagDistance(f)
        if not AnyOver(f) and LE.Approaching(focusDist, d) then aim = f end
        focusDist = d
    else
        focusG, focusDist = nil, nil
    end
    -- 游標就在某一組顯示中的籤（或「＋」）上：那一組獨占。籤在條的外側，常常壓在上一條的最後一列上，
    -- 幾何上兩條都「滑過」，不獨占的話焦點會被底下那條搶走
    for _, g in ipairs(groups) do
        if g.shown and g.live and g.live() and (Over(g.tag) or Over(g.plus)) then aim = g break end
    end
    for _, g in ipairs(groups) do
        local live = g.live and g.live() or false
        if live then
            if not seen[g.key] then seen[g.key] = true; keys[#keys + 1] = g.key end
            if g == aim then
                g.hotUntil, g.lastHot = now + GRACE, now
            elseif aim == nil and AnyOver(g) then
                g.hotUntil, g.lastHot = now + GRACE, now
            elseif Sticky(g) then
                -- 占用中：比「正滑過的」弱一點，比「寬限中的」強
                g.hotUntil, g.lastHot = now + GRACE, now - 0.001
            end
            local want = g.hotUntil ~= nil and now < g.hotUntil
            SetTagsShown(g, want)
            if want and (not hoverG or g.lastHot > hoverG.lastHot) then hoverG = g end
        elseif g.shown then
            SetTagsShown(g, false)
        end
    end
    if hoverG ~= focusG then focusG, focusDist = hoverG, hoverG and TagDistance(hoverG) or nil end
    local O = ns.Options
    local page = O and O.CurrentPage and O.CurrentPage() or nil
    ApplyFade(LE.FadeSet(keys, hoverG and hoverG.key or nil, page, O and O.HostPage))
end
LE.Tick = Tick              -- 測試用

local poller = CreateFrame("Frame")
poller:Hide()
do
    local acc = 0
    poller:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc < POLL then return end
        acc = 0
        if not LE.Active() then return end
        local ok, err = pcall(Tick, GetTime())
        if not ok and ns.ReportError then ns.ReportError(err) end
    end)
end

-- 收掉：籤全藏、淡出全清（宿主的 alpha 還回 1；條與面板由呼叫端的 ApplyAll 還）
local function StopPoll()
    poller:Hide()
    for _, g in ipairs(groups) do SetTagsShown(g, false) end
    focusG, focusDist = nil, nil
    faded = {}
    for _, h in pairs(hosts) do h.holder:SetAlpha(1) end
end

------------------------------------------------------------
-- 宿主
------------------------------------------------------------
local function Ensure(key)
    local h = hosts[key]
    if h then return h end
    if InCombatLockdown() or not (ns.Preview and ns.Preview.Create) then return nil end
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetFrameStrata("HIGH")
    holder:SetSize(1, 1)
    holder:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    holder:Hide()
    local pv = ns.Preview.Create(holder, key, nil, { bare = true, drop = LE })
    -- 可以放的條：拖曳中亮 1px 職業色框（滑過的那條全亮＋淡淡的底）
    local edge = CreateFrame("Frame", nil, pv.frame, "BackdropTemplate")
    edge:SetPoint("TOPLEFT", pv.frame, "TOPLEFT", -2, 2)
    edge:SetPoint("BOTTOMRIGHT", pv.frame, "BOTTOMRIGHT", 2, -2)
    edge:SetFrameLevel(pv.frame:GetFrameLevel() + 50)
    edge:EnableMouse(false)
    edge:Hide()
    local tags = LE.NewTags(holder, key, true, {
        areas = { pv.frame },
        live  = function() return drawn[key] == true end,
        busy  = function() return pv.press ~= nil end,   -- 拖曳排序這一條的格子中
    })
    h = { holder = holder, pv = pv, tags = tags, tag = tags.tag, plus = tags.plus, edge = edge }
    hosts[key] = h
    -- 預覽每次重畫完（設定變了、增刪格）：照新的大小與錨點重貼
    pv.onRefresh = function() LE.Place(key) end
    -- 引擎重排比預覽晚（設定改了 0.2 秒後才套）：成長方向一換，容器的錨點跟著換，那時才重貼得對。
    -- 自己的容器，掛它的 OnSizeChanged 沒有污染問題
    local c = ns.Bars and ns.Bars.Get(key)
    if c and c.HookScript then
        c:HookScript("OnSizeChanged", function()
            if drawn[key] then LE.Place(key) end
        end)
    end
    return h
end

-- 預覽框錨到真實容器的同一個錨點；條名籤那一組貼在框的左上角外側（左緣對齊、在上緣上面）
function LE.Place(key)
    local h = hosts[key]
    local c = ns.Bars and ns.Bars.Get(key)
    if not (h and c) then return end
    local ap = ns.Bars.AnchorPoint(key)
    local f = h.pv.frame
    f:ClearAllPoints()
    f:SetPoint(ap, c, ap, 0, 0)
    LE.PlaceTags(h.tags, f)
end

local function PaintEdge(h, a, fill)
    local e = h.edge
    local px = P.Pixel(1)
    if e.edgePx ~= px then
        e.edgePx = px
        e:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = px })
        if ns.NoSnapBackdrop then ns.NoSnapBackdrop(e) end
    end
    e:SetBackdropBorderColor(W.Accent(a))
    local r, g, b = W.Accent(1)
    e:SetBackdropColor(r, g, b, fill and 0.15 or 0)
    e:Show()
end

local function HideHost(key)
    local h = hosts[key]
    drawn[key] = nil
    if not h then return end
    -- 拖到一半被收掉（進戰鬥、關視窗）：當作沒放手
    if h.pv.press then h.pv:EndDrag(false) end
    h.edge:Hide()
    h.holder:Hide()
end

------------------------------------------------------------
-- 設定模式的範例（Showcase）
--
-- 施法條、專注目標施法條：設定模式期間循環播假施法（各自的 StartPreview，就是設定頁「預覽」那一條路），
-- 播完（淡出、收起）0.5 秒內重來；真的施法時 StartPreview 自己拒絕（castState 是施法／引導），讓位給真的，
-- 真的唱完再接回假的。離開設定模式（關視窗、進戰鬥、進暴雪編輯模式）當場 StopPreview。
------------------------------------------------------------
local showcase = false
local loop                  -- C_Timer ticker（只在設定模式中存在）

local function LoopOnce()
    if not LE.Active() then return end
    for _, M in ipairs({ ns.Castbar, ns.FocusCastbar }) do
        if M and M.IsActive and M.StartPreview and not M.IsActive() then pcall(M.StartPreview) end
    end
end

local function StopLoop()
    if loop then loop:Cancel(); loop = nil end
    for _, M in ipairs({ ns.Castbar, ns.FocusCastbar }) do
        if M and M.StopPreview then pcall(M.StopPreview) end
    end
end

-- 設定模式中嗎（Visibility 的快照、各模組的範例問這支；同 LE.Active，另外給一個語意清楚的名字）
function LE.Showcase() return LE.Active() end

-- Active 變了才做事、才廣播
SetShowcase = function(on)
    on = on and true or false
    if on == showcase then return end
    showcase = on
    if on then
        LoopOnce()
        if C_Timer and C_Timer.NewTicker and not loop then loop = C_Timer.NewTicker(0.5, LoopOnce) end
    else
        StopLoop()
    end
    if ns.Fire then ns.Fire("ShowcaseChanged", on) end
end

-- 畫著哪幾條變了：真實條的 alpha、編輯模式覆蓋層（假格那幾條收起來）、點擊層（讓位）跟著對一次
local function Changed()
    if ns.Visibility and ns.Visibility.ApplyAll then ns.Visibility.ApplyAll() end
    if ns.EditMode and ns.EditMode.RequestRefresh then ns.EditMode.RequestRefresh() end
    if ns.ClickLayer and ns.ClickLayer.Refresh then ns.ClickLayer.Refresh() end
end

function LE.Refresh()
    local active = LE.Active()
    local seen = {}
    local changed = false
    if active then
        local p = ns.profile
        for key in pairs(p and type(p.bars) == "table" and p.bars or {}) do
            if LE.Eligible(key) then
                local h = Ensure(key)
                if h then
                    seen[key] = true
                    h.holder:SetAlpha(faded[key] and FADE_ALPHA or 1)
                    h.holder:Show()
                    h.pv:Refresh()            -- 結尾 onRefresh → Place
                    if not drawn[key] then drawn[key] = true; changed = true end
                end
            end
        end
    end
    for key in pairs(hosts) do
        if not seen[key] then
            if drawn[key] then changed = true end
            HideHost(key)
        end
    end
    for key in pairs(drawn) do
        if not seen[key] then drawn[key] = nil; changed = true end
    end
    if changed then Changed() end
    -- 設定模式進出：籤／焦點的輪詢跟著開關，並廣播（施法條循環預覽、自訂列的範例、天空騎術樣式聽這個）
    if active then poller:Show() elseif poller:IsShown() then StopPoll() end
    SetShowcase(active)
end

------------------------------------------------------------
-- 放置目標（Preview 的拖曳；跟 ns.Sidebar 同名同語意）
------------------------------------------------------------
local dropCands, dropFrom, dropHover

-- 游標底下是哪一條的假格（來源條自己優先：游標還在自己那一塊上就不算別條，兩條疊著時才能照常排序）
local function HostAtCursor()
    local src = dropFrom and hosts[dropFrom]
    if src and drawn[dropFrom] and src.pv.frame:IsMouseOver() then return nil end
    -- 條名籤那一組也算那一條（空條的假格區只有一格大，放在名字上比較好瞄）
    for key, h in pairs(hosts) do
        if drawn[key] and key ~= dropFrom
            and (h.pv.frame:IsMouseOver() or Over(h.tag) or Over(h.plus)) then return key end
    end
    return nil
end

function LE.BeginDrop(candidates, fromKey)
    dropCands, dropFrom, dropHover = candidates or {}, fromKey, nil
    for key, h in pairs(hosts) do
        if drawn[key] and key ~= fromKey and dropCands[key] then PaintEdge(h, 0.6, false) end
    end
end

function LE.DropTargetAtCursor()
    if not dropCands then return nil end
    local key = HostAtCursor()
    local hit = (key and dropCands[key]) and key or nil
    if hit ~= dropHover then
        local old = dropHover and hosts[dropHover]
        if old then PaintEdge(old, 0.6, false) end
        local new = hit and hosts[hit]
        if new then PaintEdge(new, 1, true) end
        dropHover = hit
    end
    return hit
end

-- 游標底下的別條（不管能不能放）：放不進去的要說為什麼
function LE.ButtonAtCursor()
    if not dropCands then return nil end
    return HostAtCursor()
end

function LE.EndDrop()
    dropCands, dropFrom, dropHover = nil, nil, nil
    for _, h in pairs(hosts) do h.edge:Hide() end
end

------------------------------------------------------------
-- 戰鬥
------------------------------------------------------------
-- 進戰鬥那一刻：旗標 → 同步還 alpha → 收假格（每一步各自隔離，前面炸了後面照做）
function LE.OnCombatStart()
    combat = true
    if ns.Visibility and ns.Visibility.ApplyAll then xpcall(ns.Visibility.ApplyAll, ns.ReportError) end
    for key in pairs(hosts) do xpcall(HideHost, ns.ReportError, key) end
    for key in pairs(drawn) do drawn[key] = nil end
    -- 籤、焦點淡出收掉（淡出係數從 combat 旗標那一刻起就是 1，上面的 ApplyAll 已經照 1 套了）；
    -- 範例收掉、廣播（天空騎術樣式在這裡同步把坐騎特效按鈕貼回自己的位置）
    xpcall(StopPoll, ns.ReportError)
    xpcall(SetShowcase, ns.ReportError, false)
    if ns.EditMode and ns.EditMode.RequestRefresh then xpcall(ns.EditMode.RequestRefresh, ns.ReportError) end
end

------------------------------------------------------------
-- 排程：跟點擊層同一批回呼，下一幀對一次
------------------------------------------------------------
local armed = false
local function Later()
    if armed then return end
    armed = true
    ns.Defer(function()
        armed = false
        LE.Refresh()
    end)
end
LE.Later = Later

ns.RegisterCallback("OptionsShown", "liveedit", Later)
ns.RegisterCallback("OptionsHidden", "liveedit", function() LE.Refresh() end)
ns.RegisterCallback("OptionsCompactChanged", "liveedit", Later)
-- 進暴雪編輯模式：畫面編輯結束、視窗跟著展開（編輯模式有自己的覆蓋層與選取框）
ns.RegisterCallback("EditModeChanged", "liveedit", function(on)
    local O = ns.Options
    if on and O and O.IsCompact and O.IsCompact() and O.SetCompact then O.SetCompact(false) end
    Later()
end)
ns.RegisterCallback("BarsListChanged", "liveedit", Later)
ns.RegisterCallback("ProfileChanged", "liveedit", Later)
ns.RegisterCallback("BarMoved", "liveedit", Later)
ns.RegisterCallback("SpecChanged", "liveedit", Later)
ns.RegisterCallback("CatalogChanged", "liveedit", Later)
ns.RegisterCallback("AnchorChanged", "liveedit", Later)
-- 天空騎術面板顯示中（真的在騎，或「天空騎術樣式」模擬中）變了：「藏起冷卻管理器」會藏的條連假格一起收／放
ns.RegisterCallback("SkyridingShownChanged", "liveedit", Later)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        LE.OnCombatStart()
    else
        C_Timer.After(0.15, function()
            if InCombatLockdown() then return end
            combat = false
            Later()
        end)
    end
end)
