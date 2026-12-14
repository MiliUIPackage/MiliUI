------------------------------------------------------------
-- 樣式快速選擇（資料層）
--
-- 樣式＝一包單位設定值。玩家在設定頁點一張樣式卡先「試穿」（只有預覽孿生換樣子，
-- 見 Options/Preview.lua 的 SetOverride），按「套用」才寫進目前設定檔，可以「復原上一次」。
--
-- ⚠ 沒按套用的人行為完全不變：這支**不動任何預設值**、不需要遷移、不 bump DB_VERSION。
--   classic 就是 DB.BuildDefaults 的現行預設值；slim／card 從 classic 那份出發、只覆寫
--   版面相關的欄位（尺寸、元件位置、文字、小圖示），其餘欄位自然跟著現行預設。
--
-- 套用時哪些東西留玩家自己的（位置、縮放、顯示條件、顏色、光環過濾…）只看下面那張
-- PRESERVE 表 —— 別在程式裡零散地判斷「這個要留」。
--
-- 數字都在註解寫出算式：沒辦法實機看，審查靠算式。座標語意同 Core/DB.lua 檔頭：
--   元件 x/y ＝ 相對框 TOPLEFT（往下為負）；hpbar／mpbar 的 texts ＝ 相對**該條** TOPLEFT；
--   castbar 的 icon／spell／time／castTarget ＝ 相對施法條 TOPLEFT；
--   光環 x/y 釘的是容器的錨點角（往上長釘 BOTTOM、往左長釘 RIGHT，見 Elements/Auras.lua）。
-- 條的邊框畫在條自己的矩形**裡面**（內縮 1 實體像素），所以「兩條共用 1px 邊框」＝能量條的
-- y 往上疊 1、壓在血條最下面那一列上（能量條層級 0 在血條 4 底下，看到的是血條的下邊框）。
--
-- 檔案分工（2026-12-04 拆檔）：這支放檔頭、PRESERVE、小工具、精簡條／頭像卡與共用收尾；各款樣式本體在
-- Core/Styles/*.lua；套用時的選項、小號版、首領收尾、施法條排法、組裝與套用在 Core/Styles/Assemble.lua（TOC 排最後）。
-- 跨檔共用的檔案層 local 掛在 Styles.Kit。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local DB = ns.DB
local DeepCopy = ns.MiliUIDB.DeepCopy

ns.Styles = {}
local Styles = ns.Styles

-- 跨檔共用的檔案層 local（Core/Styles/*.lua 開頭用 local X = Kit.X 取回）：樣式檔拆成數支之後，
-- 小工具、共用收尾、各款的 builder 掛在這張表上傳遞。內部用，不是對外介面（對外的照舊掛在 Styles.*）
local Kit = {}
Styles.Kit = Kit

-- 有樣式的單位＝全部十二種單位框（設定頁每個單位都有「樣式」那一節；範圍選「全部」就是這一串）。
--   主框：玩家／目標／專注目標／寵物／隊伍，每款樣式各有自己的排法。
--   首領：照該樣式「目標側」的排法，再由 BossFix 把施法條、光環、團標搬到不擋框的位置。
--   「某某的目標」六種：照它主框同一款樣式的高度與條的位置排（MiniBuild），沒有頭像與施法條。
Styles.UNITS = { "player", "target", "targettarget", "targettargettarget",
                 "focus", "focustarget", "pet", "pettarget",
                 "party", "partytarget", "boss", "bosstarget" }
local SUPPORTED = {}
for _, k in ipairs(Styles.UNITS) do SUPPORTED[k] = true end
function Styles.Supports(unitKey) return SUPPORTED[unitKey] == true end

-- ⚠ label 必須是 L["…"] 單一字面值（語系稽核靠這個對 key）
Styles.LIST = {
    -- 樣式庫每列三張，這裡的順序就是卡片的順序（使用者排的）：
    --   第一列：原本的三款；第二列：刊頭／儀表／掛牌；第三列從大數字起，後面接水墨四款
    { id = "classic", label = L["Classic portrait"] },
    { id = "slim",    label = L["Slim bars"] },
    { id = "card",    label = L["Portrait card"] },
    { id = "masthead", label = L["Masthead"] },
    { id = "gauge",    label = L["Gauge"] },
    { id = "plaque",   label = L["Pinned labels"] },
    { id = "bignum",   label = L["Big number"] },
    -- 水墨四款（框後面墊一張毛筆墨跡，Core/Ink.lua）；使用者排在大數字後面（2026-12-01）
    { id = "splash",    label = L["Ink splash"] },
    { id = "wash",      label = L["Ink wash"] },
    { id = "zhu",       label = L["Vermilion ink"] },
    { id = "stroke",    label = L["Single stroke"] },
    -- 形狀兩款（端蓋遮罩把條、頭像、名牌切成斜切／膠囊，Core/Shapes.lua）；接在水墨後面（2026-12-01）
    { id = "slant",     label = L["Slanted"] },
    { id = "pill",      label = L["Capsule"] },
    -- 形狀第二批（分格條＋像素面板、粗框＋硬陰影，Core/Shapes.lua）；接在膠囊後面（2026-12-01）
    { id = "pixel",     label = L["Pixel"] },
    { id = "brutal",    label = L["Neo-brutal"] },
    -- 形狀第三批（霓虹面板＋尾端亮點、盾形頭像＋緞帶名牌，Core/Shapes.lua）；接在新粗獷後面（2026-12-01）
    { id = "neon",      label = L["Neon"] },
    { id = "herald",    label = L["Heraldry"] },
    -- 形狀第四批（印章框＋宣紙名條＋毛筆條、水彩暈染＋白圈頭像，見下面的 Craft 那一節）；接在紋章後面（2026-12-01）
    { id = "seal",       label = L["Vermilion seal"] },
    { id = "watercolor", label = L["Watercolor"] },
    -- 鬥陣特攻（競技 HUD：同斜率的「/」頭像、10 格斜格血條、橘色細斜條；浮空／底板兩個變體由套用時的彈窗挑，
    -- 見 Styles.OPTIONS.ow 與下面的 Ow 那一節）；接在水彩後面（2026-12-01）
    { id = "ow",         label = L["Overwatch (rectangle portrait)"] },
    -- 鬥陣特攻（六角頭像）：六角頭像＋職業色框＋柔光、底部等級牌、白底名牌、目前／最大血量（見 OwHex 那一節）；第二版，使用者要獨立一款（2026-12-01）
    { id = "ow2",        label = L["Overwatch (hexagon portrait)"] },
    { id = "nameline", label = L["Nameline"] },
    { id = "banner",   label = L["Banner portrait"] },
    { id = "twin",     label = L["Twin bars"] },
    { id = "badge",    label = L["Portrait badge"] },
    { id = "block",    label = L["Block bar"] },
    { id = "versus",   label = L["Versus"] },
    { id = "tab",       label = L["Name tab"] },
    { id = "roster",    label = L["Roster"] },
    { id = "token",     label = L["Portrait token"] },
    { id = "panel",     label = L["Panel"] },
    { id = "segmented", label = L["Segmented bar"] },
    -- 團隊風格（隊伍框做成團隊框的方塊、四到五格橫排含自己，光環收進格子裡；其他單位走精簡條，見 Core/Styles/Raid.lua）；
    -- 接在最後（2026-12-06）
    { id = "raid",      label = L["Raid style"] },
}
local KNOWN = {}
for _, def in ipairs(Styles.LIST) do KNOWN[def.id] = true end

-- 目標側：頭像卡的頭像放右邊（跟玩家框鏡像，兩個框面對面）。首領框也算（預設在畫面右邊）
local TARGET_SIDE = { target = true, focus = true, boss = true }
Styles.TARGET_SIDE = TARGET_SIDE

-- 水墨四款（樣式 id 也是 frame.ink 的值，排法見下面「水墨」那一節）。
-- 頭像在右的單位比目標側多一個寵物（理由見那一節）
local INK_IDS = { "splash", "wash", "zhu", "stroke" }
local INK_STYLE = {}
for _, id in ipairs(INK_IDS) do INK_STYLE[id] = true end
local INK_RIGHT = { target = true, focus = true, boss = true, pet = true }

------------------------------------------------------------
-- 保留清單：套用（與試穿）時從玩家現有設定複製回來的欄位
--
-- 路徑相對單位設定表（units.<key>）。玩家存檔裡那格是 nil 就不複製（用樣式給的值）；
-- 樣式那份沒有對應的父表就略過（例如隊伍框沒有 classpower）。
-- 表就整張深拷貝過來（黑名單、門檻、資源條）。
--
-- 為什麼是這些：
--   * 框的「在哪裡、多大縮放、什麼時候出現、怎麼淡出／高亮」是玩家對**這個框**的選擇，
--     跟長相無關。多格單位的 growth／hSpacing 一樣；直排格距 spacing 跟框高綁在一起，
--     由樣式給（不在這裡）。
--   * 血條／能量條的上色方式與每一個顏色欄位（含背景透明度、閾值上色、各疊加層的色）。
--     前景透明度 barAlpha 不在這裡：精簡條／頭像卡要不透明的條，那是長相的一部分。
--   * 施法條的開關一定要留：關掉施法條時暴雪原生施法條是放出來的（Core/HideBlizzard.lua
--     看「我們的施法條實際建出來沒有」），樣式把它打開的話兩條疊在一起直到 /reload。
--     例外：玩家在套用彈窗裡**親手點過**「施法條」那一題（不顯示／重疊／不重疊）＝明講要關／開 ⇒ Compose 在表上掛
--     castbarForce 旗標、CopyPreserved 最後照它覆寫（見 Styles.CastbarForce；之後照設定頁「顯示」那顆開關的同一條路
--     ns.ApplySettings 生效）。沒點過（接受預選）、點卡片試穿 ⇒ 照留。
--     施法條的上色選項（職業色填充、不可打斷灰、斷法就緒、重要法術）是顏色，一起留。
--   * 光環：開關、過濾模式、只看自己的、黑白名單、右鍵取消 —— 「顯示哪些」不是版面。
--     倒數依剩餘時間上色（開關、三段顏色與秒數）是玩家選的色，一起留。
--   * 玩家框掛在框底下的資源條（classpower）與魔力小條（manabar）整組不動：兩個都是
--     TOPLEFT 錨在單位框 BOTTOMLEFT（Elements/ClassPower.lua），框高變了會自己跟著走。
--     召喚物在 units.totem、不在單位表裡，本來就碰不到，也是錨在玩家框 BOTTOMLEFT。
--   * 觀察按鈕的開關、戰鬥中隱藏、圖示款式（位置與尺寸由樣式給）。
------------------------------------------------------------
local PRESERVE = {
    { "enabled" },

    -- 框：位置、縮放、多格排列方向
    { "frame", "x" }, { "frame", "y" }, { "frame", "scale" },
    -- 不錨定時貼畫面的哪一點（x／y 是從這兩個點量的，跟著 x／y 一起留）
    { "frame", "point" }, { "frame", "relPoint" },
    { "frame", "growth" }, { "frame", "hSpacing" },
    -- 隊伍包含自己、自己排第一、單人時也顯示（只有隊伍框有）：是「顯示哪些格」不是版面。
    -- 樣式要強制的話走 STYLE_FORCE（CopyPreserved 會在存檔還等於上一個樣式帶的值時還原，換回別款就回到關）
    { "frame", "includeSelf" }, { "frame", "selfFirst" }, { "frame", "selfWhenSolo" },
    -- 多格單位自動步距時玩家設的「剩下的空隙」（步距本身照框與光環列自動算，見 ns.AutoStackStep）
    { "frame", "autoSpacing" }, { "frame", "stackGap" },
    -- 自由排列與每一格的座標（只有隊伍框有）：玩家自己擺的位置，跟 x／y 同一類
    { "frame", "freeLayout" }, { "frame", "slots" },
    -- 依職責排格（只有隊伍框有）：是「誰排哪一格」不是版面
    { "frame", "roleSlots" },
    -- 框：錨定在別的單位框上（整張表）。樣式自己帶的貼法（頭像卡的寵物框貼玩家框左側）
    -- 玩家沒動過的話不算他的選擇、換樣式時跟著樣式走，見 Styles.CopyPreserved 的 STYLE_ANCHOR 那一段
    { "frame", "anchor" },
    -- 框：顯示條件（Core/Visibility.lua 讀的全部鍵）
    { "frame", "visShowCombat" }, { "frame", "visShowTarget" },
    { "frame", "visShowEnemy" },  { "frame", "visShowFocus" },
    { "frame", "visOnlyInstances" }, { "frame", "visHideMounted" },
    { "frame", "visHideCombat" }, { "frame", "visGroup" },
    { "frame", "clickWhenHidden" },
    -- 框：淡出
    { "frame", "fadeOutOfRange" }, { "frame", "fadeOutOfCombat" },
    { "frame", "oocShowWhenHurt" }, { "frame", "oocShowWithTarget" },
    -- 框：滑鼠／選中／驅散高亮
    { "frame", "highlight" }, { "frame", "targetHighlight" }, { "frame", "dispelHighlight" },
    -- 框：墨跡的不透明度與顏色（玩家選的色，換樣式不洗掉）。墨跡開不開（frame.ink）是長相、由樣式給，不在這裡
    { "frame", "inkAlpha" }, { "frame", "inkColor" }, { "frame", "inkAccent" },

    -- 血條：上色
    { "elements", "hpbar", "colorMethod" }, { "elements", "hpbar", "bgColorMethod" },
    { "elements", "hpbar", "barColor" },    { "elements", "hpbar", "bgColor" },
    { "elements", "hpbar", "bgAlpha" },     { "elements", "hpbar", "borderColor" },
    { "elements", "hpbar", "fillDirection" },
    { "elements", "hpbar", "thresholdEnabled" }, { "elements", "hpbar", "thresholds" },
    { "elements", "hpbar", "lossColor" },
    { "elements", "hpbar", "healPredictionColor" }, { "elements", "hpbar", "healPredictionFollowBar" },
    { "elements", "hpbar", "healPredictionAlpha" },
    { "elements", "hpbar", "absorbColor" },  { "elements", "hpbar", "absorbBarColor" },
    { "elements", "hpbar", "overshieldColor" }, { "elements", "hpbar", "healAbsorbColor" },
    { "elements", "hpbar", "maxHealthLossColor" }, { "elements", "hpbar", "threatColor" },
    -- 能量條：上色
    { "elements", "mpbar", "colorMethod" }, { "elements", "mpbar", "bgColorMethod" },
    { "elements", "mpbar", "barColor" },    { "elements", "mpbar", "bgColor" },
    { "elements", "mpbar", "bgAlpha" },     { "elements", "mpbar", "borderColor" },
    { "elements", "mpbar", "fillDirection" },

    -- 施法條：開關與上色
    { "elements", "castbar", "enabled" }, { "elements", "castbar", "bg" },
    { "elements", "castbar", "fillDirection" }, { "elements", "castbar", "classColorBar" },
    { "elements", "castbar", "showInterruptState" }, { "elements", "castbar", "showInterruptReady" },
    { "elements", "castbar", "showImportantCast" },

    -- 光環：顯示與過濾
    { "elements", "buffs", "enabled" },  { "elements", "buffs", "filterMode" },
    { "elements", "buffs", "onlyMine" }, { "elements", "buffs", "blacklist" },
    { "elements", "buffs", "whitelist" }, { "elements", "buffs", "rightClickCancel" },
    { "elements", "debuffs", "enabled" },  { "elements", "debuffs", "filterMode" },
    { "elements", "debuffs", "onlyMine" }, { "elements", "debuffs", "blacklist" },
    { "elements", "debuffs", "whitelist" }, { "elements", "debuffs", "rightClickCancel" },
    -- 減益列扣掉重要減益已顯示的類別（只有隊伍框有）：「顯示哪些」
    { "elements", "debuffs", "excludeImportant" },
    -- 重要減益與減傷（只有隊伍框有）：開關、哪幾類、時長條件、兩個角標是「顯示哪些」，不是版面
    { "elements", "important", "enabled" }, { "elements", "important", "cats" },
    { "elements", "important", "short" }, { "elements", "important", "shortSeconds" },
    { "elements", "important", "limit" }, { "elements", "important", "limitSeconds" },
    { "elements", "important", "bossBadge" }, { "elements", "important", "dispelBadge" },
    { "elements", "defensives", "enabled" }, { "elements", "defensives", "big" }, { "elements", "defensives", "ext" },
    -- 倒數「依剩餘時間上色」：開關與三段顏色／秒數是玩家選的色，四個光環元件都留
    { "elements", "buffs", "durationColor" },      { "elements", "buffs", "durationColors" },
    { "elements", "debuffs", "durationColor" },    { "elements", "debuffs", "durationColors" },
    { "elements", "important", "durationColor" },  { "elements", "important", "durationColors" },
    { "elements", "defensives", "durationColor" }, { "elements", "defensives", "durationColors" },

    -- 玩家框底下那疊（整組）
    { "elements", "classpower" }, { "elements", "manabar" },

    -- 觀察按鈕
    { "elements", "inspect", "enabled" }, { "elements", "inspect", "hideInCombat" },
    { "elements", "inspect", "style" },

    -- 寵物快樂度表情（永恆版才有這個元件）：開關與「什麼時候顯示」是行為不是版面
    { "elements", "icons", "happiness", "enabled" }, { "elements", "icons", "happiness", "showWhen" },
    -- 就位確認（只有隊伍框有這個元件）：開關是行為；位置與大小由樣式給（Core/Styles/Assemble.lua 的 PlaceReadyCheck）
    { "elements", "icons", "readycheck", "enabled" },
}
Styles.PRESERVE = PRESERVE

-- 樣式自己帶的 frame.anchor（[單位][樣式]）。沒列的＝用預設值那一份（Core/DB.lua 的 ANCHOR_PAIRS
-- 從預設位置換算的），預設值也沒有的單位就是不錨定（走 frame.x/y）。Styles.Build 照這張表蓋上去。
--
-- 水墨四款另有調整（寵物框間距、「某某的目標」讓開圓相），見下面的 InkAnchor 與 OwnAnchor。
-- 寵物框：三種樣式都明寫一份、而且都是 DB.PET_ANCHOR（右緣中點貼玩家框左緣中點、留 10）。
--   頭像卡的寵物卡寬 160（經典 120），照經典的畫面座標擺會往右多長 20、蓋住玩家框左端的頭像（實際回報）
--   ⇒ 右緣貼玩家框左緣，玩家框搬家也跟著走。點選中點對中點 ⇒ 框高不同（卡 36 對 44、精簡條）也垂直置中。
-- frame.x/y 不動：關掉錨定、或玩家框沒啟用時退回原本的畫面座標。
local STYLE_ANCHOR = {
    pet = {
        classic = DB.PET_ANCHOR,
        slim    = DB.PET_ANCHOR,
        card    = DB.PET_ANCHOR,
        -- 團隊風格的寵物就是精簡條那一份（Core/Styles/Raid.lua），貼法一起照精簡條
        raid    = DB.PET_ANCHOR,
    },
    -- 頭像方塊的隊伍是橫排的：隊伍的目標預設貼在隊伍框右邊會壓到下一格 ⇒ 改貼在每一格的正下方
    partytarget = {
        token = { on = true, to = "party", point = "TOP", relPoint = "BOTTOM", x = 0, y = -4 },
        -- 團隊風格同理（橫排、格與格隔 4）：貼每一格正下方，離格底 2（選取邊框 2px 往框外長，整條落在縫裡）
        raid  = { on = true, to = "party", point = "TOP", relPoint = "BOTTOM", x = 0, y = -2 },
    },
}
-- 水墨四款的寵物框：頭像在右（理由見「水墨」那一節），一樣右緣中點貼玩家框左緣中點，間距拉到 20：
--   玩家圓相往左凸出 9 ＋ 寵物圓相往右凸出 6 ＋ 留 5 ＝ 20（凸出量見 INK_OUT_BIG／INK_OUT_NARROW）
for _, id in ipairs(INK_IDS) do
    STYLE_ANCHOR.pet[id] = { on = true, to = "player", point = "RIGHT", relPoint = "LEFT", x = -20, y = 0 }
end
-- 水彩的寵物框：頭像同樣在右（INK_RIGHT，理由見水墨那一節：暈染的尾巴往外拖、不拖進玩家框），貼法同水墨那一份
STYLE_ANCHOR.pet.watercolor = { on = true, to = "player", point = "RIGHT", relPoint = "LEFT", x = -20, y = 0 }
-- 預設值帶的那份（只讀、不要改它）；false＝這個單位預設不錨定。算一次就留著：預設值不會在執行期變
local defaultAnchor = {}
local function DefaultAnchor(unitKey)
    local a = defaultAnchor[unitKey]
    if a == nil then
        local u = DB.BuildDefaults().units[unitKey]
        a = u and u.frame and type(u.frame.anchor) == "table" and u.frame.anchor or false
        defaultAnchor[unitKey] = a
    end
    return a or nil
end

-- 水墨四款的「某某的目標」：從預設貼法（DefaultAnchor）出發，只有**宿主的頭像在右（INK_RIGHT）、
-- 而且預設貼在宿主右側**（relPoint 含 RIGHT）的，x 再往外推 INK_ANCHOR_PUSH，讓開宿主往右凸出的圓相：
--   目標的目標 → 目標右側 10 ⇒ 22；首領的目標 → 首領右側 2 ⇒ 14；專注的目標 → 專注右側 5 ⇒ 17
--   寵物的目標預設貼在寵物**上方**（relPoint TOPLEFT）⇒ 不動。目標的目標的目標貼在目標的目標上方、
--   隊伍的目標的宿主頭像在左 ⇒ 不在這張表裡，照預設。
-- 12 ＝ 大框圓相凸出 9 ＋ 3。專注是窄框、只凸出 6，沿用同一個數（多留 3）。
-- 跟預設值一樣算一次就留著（四款共用同一份）；false＝這個單位不調整
local INK_ANCHOR_PUSH = 12
-- 隊伍的目標 → 隊伍：水墨（INK_RIGHT）與新粗獷（TARGET_SIDE）都沒有隊伍 ⇒ 對它們沒有作用；霓虹的光暈四邊都凸出，才要推它
local INK_ANCHOR_HOST = { targettarget = "target", focustarget = "focus", bosstarget = "boss", pettarget = "pet",
                          partytarget = "party" }
-- 從預設貼法出發，宿主的頭像在 rightSide 那幾個單位、而且預設貼在宿主右側的，x 再往外推 push（cache 記結果）
local function PushedAnchor(cache, unitKey, rightSide, push)
    local a = cache[unitKey]
    if a == nil then
        a = false
        local host = INK_ANCHOR_HOST[unitKey]
        local d = host and rightSide[host] and DefaultAnchor(unitKey)
        if d and d.to == host then
            local _, rel = DB.AnchorPoints(d)
            if rel:find("RIGHT", 1, true) then
                a = DeepCopy(d)
                a.x = (tonumber(d.x) or 0) + push
            end
        end
        cache[unitKey] = a
    end
    return a or nil
end
local inkAnchor = {}
local function InkAnchor(unitKey) return PushedAnchor(inkAnchor, unitKey, INK_RIGHT, INK_ANCHOR_PUSH) end

-- 新粗獷的「某某的目標」：宿主的頭像在右（目標側）、粗框＋硬陰影往右凸出 1.6 ＋ 4 ＝ 5.6（大框；專注 1.2 ＋ 3 ＝ 4.2），
-- 「某某的目標」自己的條有同一份粗框、往左凸出 1.6 ⇒ 兩邊加起來 7.2，取 8 往外推：
--   目標的目標 10 ⇒ 18（不推也還有 2.8，一起推、各款一致）；專注的目標 5 ⇒ 13（不推會疊 0.4）；首領的目標 2 ⇒ 10（不推會疊 5.2）
-- 寵物的頭像在左 ⇒ 寵物的目標不動
-- 寵物的目標預設貼在寵物**上方** 22（relPoint TOPLEFT）：它的能量條粗框＋陰影凸出自己框底 1 ＋ 1.5 ＝ 2.5，
-- 寵物框上方的減益列又讓到 3..22（見 BrutalBig）⇒ 寵物的目標往上抬 3（22 ⇒ 25），影子底 25 − 2.5 ＝ 22.5，跟減益列留 0.5
-- （新粗獷、霓虹、紋章三款的數字都在下面的 SHAPE_ANCHOR，同一支 ShapeAnchor 算）
--
-- 霓虹的「某某的目標」：每個框（主框與「某某的目標」都是霓虹面板）外面一圈光暈凸出 4 ＋ 外框 1 實體像素（≤ 1）≈ 5，
-- 兩個框之間要 10 才不會兩圈光暈疊在一起 ⇒ 貼在宿主右側的往外推 8（同新粗獷）。光暈四邊都有，宿主不分頭像在哪一側，
-- 隊伍也算（side 多一個 party）：
--   目標的目標 10 ⇒ 18、專注的目標 5 ⇒ 13、首領的目標 2 ⇒ 10（不推的話首領的目標整個框泡在首領的光暈裡）、
--   隊伍的目標 4 ⇒ 12。寵物貼玩家左側 10 剛好。
-- 寵物的目標預設貼在寵物上方 22：寵物框上方的減益列讓開光暈（1 ⇒ 5，見 Neon.Big）之後佔到 5..24 ⇒ 往上抬 3（22 ⇒ 25），留 1
--
-- 紋章的「某某的目標」：宿主在目標側的盾形頭像在右端，金色外框往右凸出 1.6（大框；專注 1.2），「某某的目標」自己的
-- 緞帶外框往左凸出 2.08 × 0.9 ≈ 1.9（Core/Shapes.lua 的 Backing，燕尾的 ex）、血條外框 0.9：
--   首領的目標只隔 2 ⇒ 疊 1.5 ⇒ 往外推 4（2 ⇒ 6，留 2.5）；目標的目標 10 ⇒ 14、專注的目標 5 ⇒ 9 一起推（各款一致）。
-- 寵物的目標不動（寵物的頭像在左；「某某的目標」框底沒有凸出物，寵物上方的減益列讓到 3..22 剛好貼著它）
--
-- [樣式] = { push ＝ 宿主在 side（預設 TARGET_SIDE）的「某某的目標」往外推多少（PushedAnchor）、
--           lift ＝ 寵物的目標（預設貼在寵物**上方**）往上抬多少（0 ＝ 不抬）、cache ＝ 算過的結果（false＝這個單位不調整） }
-- 新樣式的數字加進表裡，不要另開檔案層 local（拆檔前這支貼著 Lua 200 個 local 的上限才這樣收；拆成 Core/Styles/*.lua 之後照舊集中在這張表）
local SHAPE_ANCHOR = {
    brutal = { push = 8, lift = 3, cache = {} },
    neon   = { push = 8, lift = 3, cache = {}, side = { target = true, focus = true, boss = true, party = true } },
    herald = { push = 4, lift = 0, cache = {} },
    -- 鬥陣特攻：目標側的六角頭像在框右緣，框外柔光凸出 0.1 × 六角外框高（第四版放大：大框 6.8、窄框 4.8）⇒ 貼在它右側的「某某的目標」
    -- 往外推 8：目標的目標 10 ⇒ 18、專注的目標 5 ⇒ 13、首領的目標 2 ⇒ 10（推 6 的話首領的目標只離光 1.2；不推會整個泡在光裡）。
    -- 目標框的團標在六角右下角外側凸出框右緣 8（OwHex.Big）⇒ 目標的目標離它 10。
    -- 寵物（六角在寵物左端）貼玩家左側 10：寵物右緣是名牌／條、玩家的六角在玩家左端 ⇒ 隔 10 − 5 ＝ 5，不用動。
    -- 寵物的目標（預設貼在寵物上方 22）往上抬 20：寵物的頭頂凸出框頂（第四版 18.7，見 OwHex 那一節），寵物框上方的減益列
    -- 讓到 y 1 ＋ 20 ＝ 21（浮空款；底板款凸出得少、讓 17，多留 3）⇒ 寵物的目標跟著抬同一個量，跟減益列的距離不變
    ow2    = { push = 8, lift = 20, cache = {} },
}
local function ShapeAnchor(unitKey, def)
    local cache = def.cache
    if unitKey ~= "pettarget" then return PushedAnchor(cache, unitKey, def.side or TARGET_SIDE, def.push) end
    local a = cache[unitKey]
    if a == nil then
        a = false
        local d = def.lift ~= 0 and DefaultAnchor(unitKey)
        if d and d.to == "pet" then
            local _, rel = DB.AnchorPoints(d)
            if rel:find("TOP", 1, true) then
                a = DeepCopy(d)
                a.y = (tonumber(d.y) or 0) + def.lift
            end
        end
        cache[unitKey] = a
    end
    return a or nil
end

-- 樣式自己帶的貼法：STYLE_ANCHOR 明寫的，或水墨四款／水彩／新粗獷／霓虹／紋章調整過的；都沒有＝nil（跟著預設值）
local function OwnAnchor(unitKey, styleId)
    local byUnit = STYLE_ANCHOR[unitKey]
    local own = byUnit and byUnit[styleId or "classic"]
    if own then return own end
    -- 水彩的「某某的目標」走水墨那一份（InkAnchor）：頭像側同水墨（INK_RIGHT），宿主的暈染在頭像那側凸出框外
    -- ≈ 18（Core/Ink.lua：目標大框頭像中心 197.5 ＋ hx 0.14 × 寬 290 − 220），貼在它右側的往外推 12（10 ⇒ 22）。
    -- 「某某的目標」自己的小張暈染往左凸出 8（bleed）⇒ 兩塊暈染的貼圖邊緣疊 18 − (22 − 8) ＝ 4，都是淡邊、接成一片不成團。
    -- 不併進 INK_STYLE：那張表還管首領的 InkBossFix（讓開圓相），水彩沒有圓相
    if INK_STYLE[styleId] or styleId == "watercolor" then return InkAnchor(unitKey) end
    local shaped = SHAPE_ANCHOR[styleId or "classic"]
    if shaped then return ShapeAnchor(unitKey, shaped) end
    return nil
end
-- 這個樣式實際用的貼法（**唯一來源**：Styles.Build 寫進去的、CopyPreserved 判斷「舊樣式帶的貼法」都問這支）。
-- styleId 是 nil（從沒套過樣式）＝經典
-- choices：套用時的選項（寵物選「不重疊」時寵物的目標往上抬、斜線格的寵物往左推，Styles.CastbarAnchor）；nil ＝ 都沒選
local function StyleAnchor(unitKey, styleId, choices)
    local a = OwnAnchor(unitKey, styleId) or DefaultAnchor(unitKey)
    if (unitKey ~= "pettarget" and unitKey ~= "pet") or choices == nil then return a end
    return Styles.CastbarAnchor(unitKey, styleId, Styles.ResolveChoices(styleId, choices), a) or a
end
local function SameAnchor(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    local ap, ar = DB.AnchorPoints(a)
    local bp, br = DB.AnchorPoints(b)
    return (a.on and true or false) == (b.on and true or false)
        and a.to == b.to and ap == bp and ar == br and a.x == b.x and a.y == b.y
end

-- 樣式自己帶的、平常在保留清單裡的欄位（[單位][樣式] = { { 路徑…, v = 值 }, … }）。
-- Styles.Build 照這張表寫，Styles.CopyPreserved 不讓玩家存檔蓋掉它。
--   對戰的玩家框：條的右端在畫面中央，血量要從外側（左）往中央扣 ⇒ 血條／能量條從右往左填。
--     目標框的條左端在中央，預設的從左往右就是了，不必帶。
--   頭像方塊的隊伍：一格是直的一張牌，四格橫排（格與格之間 8）。
-- 跟 STYLE_ANCHOR 同一個道理：存檔裡的值若還等於它目前樣式帶的那份，那是上一個樣式的版面
-- 不是玩家的選擇 ⇒ 換樣式時不保留，回到新樣式自己的（沒有就是預設值）。
local STYLE_FORCE = {
    player = { versus = { { "elements", "hpbar", "fillDirection", v = "rtl" },
                          { "elements", "mpbar", "fillDirection", v = "rtl" } } },
    party  = { token  = { { "frame", "growth", v = "RIGHT" },
                          { "frame", "hSpacing", v = 8 } },
               -- 團隊風格：格子橫排、隔 4，而且自己也是一格、排第一（團隊框的習慣）。「單人時也顯示」不帶（維持玩家的）。
               -- 換回別款時，存檔還等於這裡帶的值（玩家沒改過）⇒ 回到那款建出來的（包含自己 ＝ 關），見 CopyPreserved
               raid   = { { "frame", "growth", v = "RIGHT" },
                          { "frame", "hSpacing", v = 4 },
                          { "frame", "includeSelf", v = true },
                          { "frame", "selfFirst", v = true },
                          -- 減傷那排（全域預設關、開關在保留清單）這款一律打開（2026-12-07 使用者指定；不遷移，已套用的重套一次才有）
                          { "elements", "defensives", "enabled", v = true } } },
}
-- 觀察按鈕（只有目標框有）：按鈕得放在框**左邊**外側的樣式一律先關掉（使用者定案：想要的人自己開）。
-- 頭像在右端的樣式（頭像卡／徽章／對戰）按鈕浮在頭像角上，照常留著。開關平常在保留清單裡，
-- 所以走這張表：玩家自己打開的（存檔不等於這裡帶的 false）換樣式時會留著，重新套用同一款則回到關。
STYLE_FORCE.target = {}
-- 鬥陣特攻（ow）：右上角給團標了（跨在頭像可見頂邊的正中），觀察按鈕走 OuterIcons 預設的左邊外側 ⇒ 一樣先關
-- 團隊風格（raid）的目標框就是精簡條那一份 ⇒ 跟精簡條一樣
for _, id in ipairs({ "slim", "nameline", "banner", "twin", "bignum", "block",
                      "tab", "roster", "token", "panel", "segmented",
                      "masthead", "gauge", "plaque", "ow", "ow2", "raid" }) do
    STYLE_FORCE.target[id] = { { "elements", "inspect", "enabled", v = false } }
end
local function StyleForce(unitKey, styleId)
    local byUnit = STYLE_FORCE[unitKey]
    return byUnit and byUnit[styleId or "classic"] or nil
end

-- 樣式自己帶的框位置（[樣式][單位] ＝ x 在預設值上再加多少；不錨定時的畫面位置，frame.x 在保留清單裡）。
--   鬥陣特攻（六角頭像）：施法條選「不重疊」時整條沿斜邊往中間多伸 21.78（Styles.FLOAT_CB_LATTICE），
--     中間的冷卻管理器會蓋到 ⇒ 玩家框往左、目標框往右各挪 25（2026-12-02 使用者要的；條的近中間那端比原本還遠 3.2）。
--     寵物、目標的目標貼著這兩個框（frame.anchor）會跟著走；專注不動。不分施法條選哪一個（使用者說「鬥陣六角形時」整個框挪）
-- 只蓋「玩家沒動過」的位置（Styles.PosUntouched）：存檔的 point／relPoint／y 還是預設值、x 還等於上一個樣式帶的那個
--   ⇒ 換樣式時跟著樣式走；拖過的照存檔（同 STYLE_ANCHOR 的道理）
-- ⚠ 掛在 Styles 上、不開檔案層 local（拆檔前是為了繞 main chunk 200 個 local 的上限；現在 Core/Styles/*.lua 各檔也直接叫 Styles.*）
Styles.STYLE_POS = { ow = { player = -25, target = 25 }, ow2 = { player = -25, target = 25 } }
Styles.defaultPos = {}
-- 預設值那份的不錨定位置（只讀）；這個單位沒有 ⇒ nil
function Styles.DefaultPos(unitKey)
    local p = Styles.defaultPos[unitKey]
    if p == nil then
        local u = DB.BuildDefaults().units[unitKey]
        local f = u and u.frame
        p = type(f) == "table" and { x = f.x, y = f.y, point = f.point, relPoint = f.relPoint } or false
        Styles.defaultPos[unitKey] = p
    end
    return p or nil
end
-- 這個樣式建出來的 frame.x；沒帶位移 ⇒ nil（照預設值）
function Styles.StylePosX(unitKey, styleId)
    local byStyle = Styles.STYLE_POS[styleId or "classic"]
    local dx = byStyle and byStyle[unitKey]
    local p = dx and Styles.DefaultPos(unitKey)
    return p and tonumber(p.x) and p.x + dx or nil
end
-- 存檔的位置是不是沒動過：point／relPoint／y 是預設值，x 是預設值或 styleId 那個樣式帶的
-- （x 是預設值也算：加這張表以前就套過鬥陣特攻的存檔 x 還是預設值，重新套用要挪得動）
function Styles.PosUntouched(unitKey, f, styleId)
    local p = Styles.DefaultPos(unitKey)
    if not p or type(f) ~= "table" then return false end
    return (f.point or "CENTER") == p.point and (f.relPoint or "CENTER") == p.relPoint and f.y == p.y
        and (f.x == p.x or f.x == Styles.StylePosX(unitKey, styleId))
end
local function PathGet(t, path)
    for i = 1, #path do
        if type(t) ~= "table" then return nil end
        t = t[path[i]]
    end
    return t
end
local function PathSet(t, path, v)
    for i = 1, #path - 1 do
        t = type(t) == "table" and t[path[i]] or nil
    end
    if type(t) == "table" then t[path[#path]] = v end
end

-- 把 src（玩家存檔）在保留清單上的值深拷貝進 dst（樣式那份）。dst 原地改、也回傳。
-- dstAnchor：dst 這個樣式自己帶的 frame.anchor（Styles.Build 給的那份，沒有就 nil）。
--   存檔裡的 anchor 若還**等於它目前樣式帶的那份**（玩家沒拖過、沒關掉），那是上一個樣式的
--   版面不是玩家的選擇 ⇒ 不保留，換回 dst 樣式自己的（沒有就拿掉，回到 frame.x/y）。
--   不這樣的話，某個樣式帶的貼法會被當成玩家的選擇、帶進下一個樣式（以前頭像卡的寵物框
--   「左側、往下 4」帶回經典就差 4）。比對看 point／relPoint（DB.AnchorPoints，舊存檔的 side 也讀得懂）。
-- 預覽孿生試穿時每次重建前都會再叫一次（Options/Preview.lua 的 Rebuild）：
-- 試穿期間拖曳孿生、改顏色寫的是存檔，孿生要跟著反映。
function Styles.CopyPreserved(dst, src, unitKey, dstStyle, dstChoices)
    if type(dst) ~= "table" or type(src) ~= "table" then return dst end
    -- dst 這次的選項（寵物的目標的貼法要看）：Compose 給的，沒給（預覽孿生重建）就看 Compose 記在 dst.styleOpts 的那份
    dstChoices = dstChoices or dst.styleOpts
    local own = StyleAnchor(unitKey, dstStyle, dstChoices)
    local stale = type(src.frame) == "table"
        and SameAnchor(src.frame.anchor, StyleAnchor(unitKey, src.style, src.styleOpts))
    -- 樣式自己帶的欄位：先記下樣式那份建出來的值，保留清單跑完再決定要不要還原（見 STYLE_FORCE）。
    -- restore[i] = { 路徑, 建出來的值 }：新樣式自己帶的一律還原；上一個樣式帶的，只有存檔還等於
    -- 它帶的那個值（玩家沒改過）才還原
    local restore = {}
    for _, f in ipairs(StyleForce(unitKey, dstStyle) or {}) do
        restore[#restore + 1] = { f, PathGet(dst, f) }
    end
    for _, f in ipairs(StyleForce(unitKey, src.style) or {}) do
        if PathGet(src, f) == f.v then restore[#restore + 1] = { f, PathGet(dst, f) } end
    end
    -- 框位置（見 STYLE_POS）：存檔是上一個樣式的原樣 ⇒ 用新樣式建出來的 x
    if type(dst.frame) == "table" and Styles.PosUntouched(unitKey, src.frame, src.style) then
        restore[#restore + 1] = { { "frame", "x" }, dst.frame.x }
    end
    for _, path in ipairs(PRESERVE) do
        local s = src
        for i = 1, #path do
            if type(s) ~= "table" then s = nil break end
            s = s[path[i]]
        end
        if s ~= nil then
            local d = dst
            for i = 1, #path - 1 do
                d = type(d) == "table" and d[path[i]] or nil
            end
            if type(d) == "table" then
                d[path[#path]] = type(s) == "table" and DeepCopy(s) or s
            end
        end
    end
    if stale and type(dst.frame) == "table" then
        dst.frame.anchor = own and DeepCopy(own) or nil
    end
    for _, r in ipairs(restore) do PathSet(dst, r[1], r[2]) end
    -- 玩家在彈窗裡親手點過施法條那一題：開關在保留清單裡，抄完才照 Compose 掛的旗標覆寫（見 Styles.CastbarForce）。
    -- 旗標掛在 dst 上，預覽孿生每次重建（Options/Preview.lua 的 Rebuild）也讀得到；ApplyMany 寫進存檔前拿掉
    local cb = type(dst.elements) == "table" and dst.elements.castbar
    if dst.castbarForce ~= nil and type(cb) == "table" then cb.enabled = dst.castbarForce end
    return dst
end

------------------------------------------------------------
-- 小工具
------------------------------------------------------------
local function Put(t, fields)
    if type(t) ~= "table" then return end
    for k, v in pairs(fields) do t[k] = v end
end

local TextDef = DB.TextDef
local GRAY_TEXT = { r = 0.851, g = 0.851, b = 0.851, a = 1 }   -- 目前血量（同經典的那條）

-- 光環：只動位置／尺寸，數量、每排幾個、方向維持經典預設
local function Aura(els, name, fields) Put(els[name], fields) end

-- 小圖示：只動位置與尺寸
local function Icon(els, name, x, y, w, h)
    local ic = els.icons and els.icons[name]
    if ic then Put(ic, { x = x, y = y, w = w, h = h or w }) end
end

------------------------------------------------------------
-- 框外側小圖示的位置（觀察按鈕、PvP）——每款樣式共用，不要各寫各的
--
-- 框的四周各有主：
--   右邊外側：目標的目標貼在目標框右緣外 10（frame.anchor 的預設）⇒ 目標框右邊外側**不能放東西**
--             （實機回報：觀察按鈕 25 寬放在右邊外側，整顆壓在目標的目標上）。
--   左邊外側：寵物框貼在玩家框左緣外 10 ⇒ 玩家框左邊外側不能放東西。
--   上方是減益列與團標、下方是增益列（玩家框是資源條那一疊）。
-- 所以：
--   觀察按鈕（只有目標框有）放**左邊**外側、垂直置中；頭像在右端的樣式另外指定（浮在頭像右上角，
--   只凸出框外 5，碰不到隔 10 的目標的目標）。
--   PvP：玩家放**右邊**外側；目標放左邊外側，觀察按鈕也在左邊時排在它外面。
------------------------------------------------------------
local INSPECT_SIZE, PVP_SIZE = 25, 28
-- o.inspectX／o.inspectY＝這款樣式自己指定觀察按鈕；o.pvpX／o.pvpY 同理
local function OuterIcons(u, unitKey, W, H, o)
    o = o or {}
    local els = u.elements
    local ix = o.inspectX or -(INSPECT_SIZE + 3)
    if els.inspect then
        Put(els.inspect, { x = ix, y = o.inspectY or -(H - INSPECT_SIZE) / 2, w = INSPECT_SIZE, h = INSPECT_SIZE })
    end
    local px
    if unitKey == "player" then
        px = W + 2
    elseif els.inspect and ix < 0 then
        px = ix - 2 - PVP_SIZE          -- 觀察按鈕的外面
    else
        px = -(PVP_SIZE + 2)
    end
    Icon(els, "pvp", o.pvpX or px, o.pvpY or -math.max(0, (H - PVP_SIZE) / 2), PVP_SIZE)
end

------------------------------------------------------------
-- 精簡條（slim）
--
-- 沒有頭像；血條不透明；能量條是血條正下方緊貼的一條細條（x 相同、不錯位），
-- 能量條上緣跟血條下緣共用 1px 邊框。
------------------------------------------------------------
-- 玩家／目標：寬 200（同經典寬度）。專注目標維持它經典的 120：它本來就是比目標小一號的框，
-- 精簡條把它撐到跟目標一樣寬反而變大了。寵物同理（經典也是 120）
local SLIM_W    = 200
local SLIM_FOCUS_W = 120
local SLIM_HP_H = 22
local SLIM_MP_H = 6
local SLIM_MP_Y = -(SLIM_HP_H - 1)           -- -21：疊在血條最下面那 1px 上
local SLIM_H    = SLIM_HP_H + SLIM_MP_H - 1  -- 27 = 22 + 6 - 1（框底＝能量條底）

-- 隊伍：寬 160
local SLIM_P_W    = 160
local SLIM_P_HP_H = 22
local SLIM_P_MP_H = 5
local SLIM_P_MP_Y = -(SLIM_P_HP_H - 1)              -- -21
local SLIM_P_H    = SLIM_P_HP_H + SLIM_P_MP_H - 1   -- 26 = 22 + 5 - 1
-- 光環同經典隊伍框：減益在框上方、增益在框下方，圖示 19（8 × 19 ＋ 7 ＝ 159 ＝ 160 − 1，跟框等寬）
local SLIM_P_AURA = 19
-- 格距要容得下上下兩排光環（同經典隊伍框的算法，見 Core/DB.lua 的 party）：
--   框高 26 ＋ 4 ＋ 這一格的增益列 19 ＋ 4 ＋ 下一格的減益列 19 ＋ 4 ＝ 76
local SLIM_P_SPACING = SLIM_P_H + 4 + SLIM_P_AURA + 4 + SLIM_P_AURA + 4

local STATUS_FULL = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"]
local STATUS_SELF = L["[gray_if_dead:Dead][gray_if_ghost:Ghost]"]
local STATUS_PET  = L["[gray_if_dead:Dead]"]   -- 同經典寵物框：只有死亡
-- 窄框（120 寬）：專注目標與寵物，經典就是比玩家／目標小一號的框
local NARROW = { focus = true, pet = true }
local function StatusFor(unitKey)
    if unitKey == "player" then return STATUS_SELF end
    if unitKey == "pet" then return STATUS_PET end
    return STATUS_FULL
end
-- 目標／專注：等級與分類寫在名字**前面、同一條文字裡**。分開兩條的話等級的寬度跟著
-- 「精英／稀有精英」變，名字那條的 x 只能猜；同一條就由字型自己排，永遠不會疊字。
local LEVEL_NAME = "[difficulty:level][difficulty:classification] [name]"

-- 血條右側：百分比貼右緣、目前血量接在它左邊（同經典：x = -42 ⇒ 右緣落在 200 - 42 = 158，
-- 留 42 給「100%」）。目前血量的字（10 號約 45～55 寬）從 158 往左長到 103～113。
-- 名字從左邊 3 起、寬 86 ⇒ 到 89：跟目前血量之間留 14 以上，也剛好讓開團標（90～110，見 SlimBig）。
local function SlimBigHPTexts(w, h)
    return {
        TextDef{ pattern = "[curhp] || ", x = -42, y = 0, w = w, h = h, size = 10,
                 justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT },
        TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = w, h = h, size = 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
end

-- 蓋在框上的施法條（玩家／目標／隊伍）：跟框一樣大，圖示在左、法術名接著、秒數靠右
--   圖示邊長 = 框高 - 8（上下各留 4）
--   法術名 x = 4 + 圖示 + 4；寬到秒數的字（約 40 寬、靠右留 4）之前
local function OverlayCastbar(cb, w, h, spellW)
    local icon = h - 8
    Put(cb, { x = 0, y = 0, w = w, h = h })
    Put(cb.icon,  { x = 4, y = -4, w = icon, h = icon })
    Put(cb.spell, { x = 4 + icon + 4, y = 0, w = spellW, h = h, justifyV = "MIDDLE" })
    Put(cb.time,  { x = -4, y = 0, w = w, h = h, justifyH = "RIGHT", justifyV = "MIDDLE", size = 11 })
    -- 施法目標（預設關）：施法條正上方一行，右緣對齊施法條右緣
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, justifyH = "RIGHT", justifyV = "BOTTOM", size = 9 })
end

-- 專注目標的施法條：經典是一條細條浮在框**上方**（不蓋框），精簡條／頭像卡沿用這個位置，
-- 只把寬度拉成框寬。高 14，下緣離框頂 2 ⇒ y = 2 + 14 = 16。
--   圖示 14×14 貼左（同經典：圖示邊長＝條高）
--   法術名從 14 + 3 = 17 起，寬到秒數的字（約 40 寬、靠右留 4）之前：
--   框寬 200 ⇒ 130（上限）；框寬 120 ⇒ 120 - 17 - 44 = 59
local FOCUS_CB_H = 14
local function FocusCastbar(cb, w)
    Put(cb, { x = 0, y = 2 + FOCUS_CB_H, w = w, h = FOCUS_CB_H })
    Put(cb.icon,  { x = 0, y = 0, w = FOCUS_CB_H, h = FOCUS_CB_H })
    Put(cb.spell, { x = FOCUS_CB_H + 3, y = 0, w = math.min(130, w - FOCUS_CB_H - 3 - 44),
                    h = FOCUS_CB_H, size = 10,
                    justifyH = "LEFT", justifyV = "MIDDLE" })
    Put(cb.time,  { x = -3, y = 0, w = w, h = FOCUS_CB_H, size = 9,
                    justifyH = "RIGHT", justifyV = "MIDDLE" })
    -- 施法目標在施法條上方（y = 12，高 10 ⇒ 底邊在施法條頂 +2）
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 10, size = 9,
                         justifyH = "RIGHT", justifyV = "BOTTOM" })
end

local function SlimBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W, H = narrow and SLIM_FOCUS_W or SLIM_W, SLIM_H
    Put(u.frame, { w = W, h = H })
    if els.portrait then els.portrait.enabled = false end
    -- 專注目標／寵物（120 寬）放不下「目前血量 | 百分比」兩條，只留百分比
    local hpTexts = SlimBigHPTexts(W, SLIM_HP_H)
    if narrow then hpTexts = { hpTexts[2] } end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = SLIM_HP_H, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = SLIM_MP_Y, w = W, h = SLIM_MP_H, texts = {} })

    -- 框層文字：名字在血條內靠左（寬 86，理由見 SlimBigHPTexts）、狀態置中（死亡／離線時
    -- 數字多半是 0 或空的，蓋在中間不會跟名字搶）。不放種族職業那一行。
    local name = TARGET_SIDE[unitKey] and LEVEL_NAME or "[name]"
    els.texts = {
        -- 專注目標／寵物：120 - 3 - 42（留給「100%」）= 75
        TextDef{ pattern = name, x = 3, y = 0, w = narrow and (W - 3 - 42) or 86, h = SLIM_HP_H,
                 size = 12, justifyV = "MIDDLE" },
        TextDef{ pattern = StatusFor(unitKey),
                 x = 0, y = 0, w = W, h = SLIM_HP_H, size = 12,
                 justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
    }

    -- 施法條
    if els.castbar then
        if unitKey == "focus" then
            FocusCastbar(els.castbar, W)
        elseif unitKey == "pet" then
            -- 同經典寵物框：蓋在框上。法術名從 27 起、寬 120 - 27 - 44 = 49（字縮一號）
            OverlayCastbar(els.castbar, W, H, W - 27 - 44)
            els.castbar.spell.size = 11
            els.castbar.time.size = 10
        else
            -- 法術名從 4 + 19 + 4 = 27 起、寬 125 ⇒ 到 152，秒數（約 40 寬）在 156～196
            OverlayCastbar(els.castbar, W, H, 125)
        end
    end

    -- 光環
    if unitKey == "player" then
        -- 同經典的規則：增益對齊框下那疊（魔力小條／資源條，x = 8）、在框底往下 27
        -- 讓開那疊（經典 y = -(50 + 27) = -77）⇒ -(27 + 27) = -54。減益在框上，不變（y = 4）。
        Aura(els, "buffs", { y = -(H + 27) })
    elseif unitKey == "target" then
        -- 經典的增益 x = -8 是為了讓開往左露 8 的能量條；精簡條沒有露出，
        -- 改成跟減益同一套：8 × 24 ＋ 7 間距 = 199，從 0 起算右緣落在 199（框寬 200 減 1px 邊框）。
        -- y：框底 -27 往下留 4（同經典 -58 → -62）⇒ -31
        Aura(els, "buffs", { x = 0, y = -(H + 4), w = 24, h = 24 })
    elseif unitKey == "focus" then
        -- 同經典：兩排都在框下方，減益貼框底留 1、增益接在下面（19 ＋ 1 間距）
        Aura(els, "debuffs", { y = -(H + 1) })            -- -28
        Aura(els, "buffs",   { y = -(H + 1) - 19 - 1 })   -- -48
    elseif unitKey == "pet" then
        -- 同經典：減益在框上方（y = 1，不變）、增益在框底往下留 4（經典 -(50 + 4) = -54）⇒ -31。
        -- 留 4 是給層數的：數字頂緣高出圖示 4（stackY = 4），留 1 的話會壓在框體上
        Aura(els, "buffs", { y = -(H + 4) })
    end

    -- 小圖示（狀態、隊長、小隊編號在框頂之上，框高變了不必動）
    if unitKey == "focus" then
        -- 經典的團標在框頂正中（y = 12），跟浮在框上方的施法條（16..2）會疊在一起；
        -- 搬到框左邊外側、垂直置中：16 寬，右緣離框 4 ⇒ x = -20；y = -(27 - 16) / 2 ≈ -5
        Icon(els, "raidtarget", -20, -5, 16)
    elseif unitKey == "pet" then
        -- 快樂度表情（永恆版才有）：經典在框內右上角，精簡條那裡是百分比 ⇒ 搬到框**左**邊外側、
        -- 垂直置中：15 寬、右緣離框 2 ⇒ x = -17；y = -(27 - 15) / 2 = -6。
        -- 不放右邊：預設位置下寵物框右緣離玩家框左緣只有 10（-410 對 -400），放右邊會壓到玩家框
        Icon(els, "happiness", -17, -(H - 15) / 2, 15)
    else
        -- 團標：水平置中 (200 - 20) / 2 = 90 ⇒ 90～110，在名字（到 89）右邊；y = 12 ⇒ 跨在框頂上、
        -- 下緣 -8（同頭像卡；經典 y = 10）
        Icon(els, "raidtarget", (W - 20) / 2, 12, 20)
    end

    -- 觀察按鈕與 PvP：框外側，位置規則見上面的 OuterIcons
    if not NARROW[unitKey] then OuterIcons(u, unitKey, W, H) end
end

local function SlimParty(u)
    local els = u.elements
    local W, H = SLIM_P_W, SLIM_P_H
    Put(u.frame, { w = W, h = H, spacing = SLIM_P_SPACING })
    if els.portrait then els.portrait.enabled = false end
    -- 百分比貼右緣（字約 32 寬 ⇒ 125～157）
    Put(els.hpbar, { x = 0, y = 0, w = W, h = SLIM_P_HP_H, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = SLIM_P_HP_H, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = SLIM_P_MP_Y, w = W, h = SLIM_P_MP_H, texts = {} })
    -- 名字：讓出左邊的職責圖示（3 + 14 + 2 = 19 起），寬 95 ⇒ 到 114，百分比在 125 之後
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = 95, h = SLIM_P_HP_H, size = 12, justifyV = "MIDDLE" },
        TextDef{ pattern = STATUS_FULL, x = 0, y = 0, w = W, h = SLIM_P_HP_H, size = 11,
                 justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
    }
    -- 施法條（預設關）：蓋滿整格。圖示 26 - 8 = 18；法術名 4 + 18 + 4 = 26 起、寬 90 ⇒ 到 116
    if els.castbar then
        OverlayCastbar(els.castbar, W, H, 90)
        els.castbar.time.size = 10
        -- 格距只有 4，條上方放不下一行字：施法目標改成條內右上角
        Put(els.castbar.castTarget, { x = -4, y = -1, w = W, h = 10, justifyV = "TOP" })
    end
    -- 光環：同經典隊伍框的上下兩排（位置語意見 Core/DB.lua 的 party），只換圖示大小讓整排跟框等寬
    --   減益 y = 4（框頂上方）；增益 y = -(26 + 4) = -30（框底下方留 4）
    Aura(els, "debuffs", { x = 0, y = 4, w = SLIM_P_AURA, h = SLIM_P_AURA })
    Aura(els, "buffs",   { x = 0, y = -(H + 4), w = SLIM_P_AURA, h = SLIM_P_AURA })
    -- 小圖示：框頂上方是減益列，經典那種跨在框頂上的團標／隊長會蓋到減益 ⇒ 全部收進框的高度裡。
    --   職責：血條內左側，14×14、垂直置中 (22 - 14) / 2 = 4
    --   隊長：框左邊外側上半，10×10、y = -1 ⇒ -1..-11
    --   團標：框左邊外側下半，14×14、y = -12 ⇒ -12..-26（剛好到框底 26）
    --   兩個的水平中心都在 -10（隊長 -15..-5、團標 -17..-3）
    Icon(els, "role", 3, -(SLIM_P_HP_H - 14) / 2, 14)
    Icon(els, "leader", -15, -1, 10)
    Icon(els, "raidtarget", -17, -12, 14)
end

------------------------------------------------------------
-- 頭像卡（card）
--
-- 方形頭像在血條**外側**（不被血條蓋住），玩家／隊伍在左、目標／專注在右（鏡像）。
-- 頭像邊長＝框高，深色底＋1px 邊框。血條在頭像旁邊、不透明，能量條緊貼在血條下方
-- （共用 1px 邊框），兩條加起來等於框高。頭像與條之間留 2。
------------------------------------------------------------
local CARD_W, CARD_H = 200, 44
local CARD_GAP       = 2
local CARD_BAR_W     = CARD_W - CARD_H - CARD_GAP   -- 154 = 200 - 44 - 2
local CARD_HP_H      = 35
local CARD_MP_H      = CARD_H - CARD_HP_H + 1       -- 10 = 44 - 35 + 1（共用 1px）
local CARD_MP_Y      = -(CARD_HP_H - 1)             -- -34 ⇒ 能量條底 -34 - 10 = -44 ＝ 框底

local CARD_P_W, CARD_P_H = 168, 36                  -- 隊伍：同經典隊伍框的外框尺寸
local CARD_P_BAR_W   = CARD_P_W - CARD_P_H - CARD_GAP    -- 130 = 168 - 36 - 2
local CARD_P_HP_H    = 28
local CARD_P_MP_H    = CARD_P_H - CARD_P_HP_H + 1        -- 9 = 36 - 28 + 1
local CARD_P_MP_Y    = -(CARD_P_HP_H - 1)                -- -27 ⇒ 底 -36
-- 格距要容得下上下兩排光環（光環同經典隊伍框：上減益、下增益，20 見方）：
--   框高 36 ＋ 4 ＋ 這一格的增益列 20 ＋ 4 ＋ 下一格的減益列 20 ＋ 4 ＝ 88
local CARD_P_SPACING = CARD_P_H + 4 + 20 + 4 + 20 + 4

local PORTRAIT_BG = { r = 0.08, g = 0.08, b = 0.08, a = 1 }

-- 頭像方塊與兩條的 x
--   頭像在左：頭像 0、條從 頭像 + 2 起
--   頭像在右：條從 0 起、頭像在 條寬 + 2
local function CardColumns(w, h, right)
    local barW = w - h - CARD_GAP
    if right then return w - h, 0, barW end
    return 0, h + CARD_GAP, barW
end

local function CardBig(u, unitKey)
    local els = u.elements
    local right = TARGET_SIDE[unitKey] == true
    local W, H = CARD_W, CARD_H
    local px, bx, bw = CardColumns(W, H, right)   -- 玩家 0,46,154；目標／專注 156,0,154
    Put(u.frame, { w = W, h = H })
    if els.portrait then
        Put(els.portrait, { enabled = true, x = px, y = 0, w = H, h = H,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 },
                            border = true })
    end

    -- 血條文字：百分比與目前血量在**遠離頭像**的那一側，上下兩行
    --   百分比 13 號：y = -2、高 16 ⇒ 中線 -10
    --   目前血量 10 號：y = -18、高 14 ⇒ 中線 -25（血條底 -35 之內）
    --   兩行右（左）緣都離條邊 3
    local side = right and "LEFT" or "RIGHT"
    local nx = right and 3 or -3
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = CARD_HP_H, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = nx, y = -2, w = bw, h = 16, size = 13,
                                  justifyH = side, justifyV = "MIDDLE" },
                         TextDef{ pattern = "[curhp]", x = nx, y = -18, w = bw, h = 14, size = 10,
                                  justifyH = side, justifyV = "MIDDLE", color = GRAY_TEXT },
                     } })
    Put(els.mpbar, { x = bx, y = CARD_MP_Y, w = bw, h = CARD_MP_H, texts = {} })

    -- 名字在**靠近頭像**那一側、整條血條高度內垂直置中，寬 98：
    --   數字那一欄最寬是「目前血量」（10 號字約 45～50 寬）＋ 離邊 3 ⇒ 名字留 154 - 3 - 50 - 3 = 98
    --   玩家：條內 3 起 ⇒ 框座標 46 + 3 = 49
    --   目標：靠右對齊，右緣離條邊 3 ⇒ x = 154 - 3 - 98 = 53
    local nameW = 98
    local nameX = right and (bx + bw - 3 - nameW) or (bx + 3)
    els.texts = {
        TextDef{ pattern = right and LEVEL_NAME or "[name]", x = nameX, y = 0, w = nameW, h = CARD_HP_H,
                 size = 13, justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE" },
        TextDef{ pattern = StatusFor(unitKey),
                 x = bx, y = 0, w = bw, h = CARD_HP_H, size = 12,
                 justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
    }

    -- 施法條：蓋在兩條上（不蓋頭像）。圖示 20（垂直置中 (44 - 20) / 2 = 12），
    -- 法術名 4 + 20 + 4 = 28 起、寬 82 ⇒ 到 110，秒數（約 40 寬）在 110～150
    if els.castbar then
        if unitKey == "focus" then
            FocusCastbar(els.castbar, W)
        else
            local cb = els.castbar
            Put(cb, { x = bx, y = 0, w = bw, h = H })
            Put(cb.icon,  { x = 4, y = -(H - 20) / 2, w = 20, h = 20 })
            Put(cb.spell, { x = 28, y = 0, w = 82, h = H, justifyV = "MIDDLE" })
            Put(cb.time,  { x = -4, y = 0, w = bw, h = H, size = 11, justifyH = "RIGHT", justifyV = "MIDDLE" })
            Put(cb.castTarget, { x = 0, y = 12, w = bw, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" })
        end
    end

    -- 光環
    if unitKey == "player" then
        -- 同精簡條：增益 x = 8 對齊框下那疊、框底往下 27 ⇒ -(44 + 27) = -71；減益不變
        Aura(els, "buffs", { y = -(H + 27) })
    elseif unitKey == "target" then
        -- 跟精簡條同一套：8 × 24 ＋ 7 = 199 從 0 起算，右緣 199（頭像也在這個寬度裡）。
        -- y：框底 -44 往下留 4 ⇒ -48
        Aura(els, "buffs", { x = 0, y = -(H + 4), w = 24, h = 24 })
    elseif unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 1) })            -- -45
        Aura(els, "buffs",   { y = -(H + 1) - 19 - 1 })   -- -65
    end

    -- 小圖示
    if unitKey == "focus" then
        -- 同精簡條：框外側、垂直置中。頭像在右 ⇒ 放左邊：x = -20，y = -(44 - 16) / 2 = -14
        Icon(els, "raidtarget", -20, -(H - 16) / 2, 16)
    else
        -- 團標：條那一段的正中、跨在框頂（y = 12 ⇒ 下緣 -8；名字 13 號在 35 高的條裡置中，
        -- 字面上緣約 -11，不碰）。玩家 46 + (154 - 20) / 2 = 113；目標 (154 - 20) / 2 = 67
        Icon(els, "raidtarget", bx + (bw - 20) / 2, 12, 20)
    end
    -- 觀察按鈕（目標）：經典位置 (180, 5) 剛好浮在右邊頭像的右上角，跟經典一樣蓋在框角上（凸出框外 5）。
    -- PvP 照 OuterIcons 的規則（玩家在右邊外側、目標在左邊外側）
    if not NARROW[unitKey] then OuterIcons(u, unitKey, W, H, { inspectX = 180, inspectY = 5 }) end
end

-- 寵物：比玩家小一號的卡，尺寸比照隊伍框那一級（頭像在左，跟玩家同側）
local CARD_PET_W, CARD_PET_H = 160, 36
local CARD_PET_HP_H = 28
local CARD_PET_MP_H = CARD_PET_H - CARD_PET_HP_H + 1    -- 9 = 36 - 28 + 1
local CARD_PET_MP_Y = -(CARD_PET_HP_H - 1)              -- -27 ⇒ 底 -36

local function CardPet(u)
    local els = u.elements
    local W, H = CARD_PET_W, CARD_PET_H
    local px, bx, bw = CardColumns(W, H, false)   -- 0, 38, 122
    Put(u.frame, { w = W, h = H })
    if els.portrait then
        Put(els.portrait, { enabled = true, x = px, y = 0, w = H, h = H,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 },
                            border = true })
    end
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = CARD_PET_HP_H, barAlpha = 1,
                     texts = {
                         -- 百分比貼右緣（「100%」12 號約 38 寬）
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = bw, h = CARD_PET_HP_H, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = CARD_PET_MP_Y, w = bw, h = CARD_PET_MP_H, texts = {} })
    -- 名字：條內 3 起（框座標 41），寬 122 - 3 - 42（留給「100%」）= 77
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 3, y = 0, w = bw - 3 - 42, h = CARD_PET_HP_H, size = 12,
                 justifyV = "MIDDLE" },
        TextDef{ pattern = STATUS_PET, x = bx, y = 0, w = bw, h = CARD_PET_HP_H, size = 11,
                 justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
    }
    -- 施法條：蓋在兩條上（不蓋頭像）。圖示 16（(36 - 16) / 2 = 10），法術名 4 + 16 + 4 = 24 起、
    -- 寬 122 - 24 - 44 = 54，秒數（約 40 寬、靠右留 4）在 78～118
    if els.castbar then
        local cb = els.castbar
        Put(cb, { x = bx, y = 0, w = bw, h = H })
        Put(cb.icon,  { x = 4, y = -(H - 16) / 2, w = 16, h = 16 })
        Put(cb.spell, { x = 24, y = 0, w = bw - 24 - 44, h = H, size = 11, justifyV = "MIDDLE" })
        Put(cb.time,  { x = -4, y = 0, w = bw, h = H, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" })
        Put(cb.castTarget, { x = -4, y = -1, w = bw, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" })
    end
    -- 光環：同經典寵物框，減益在框上方（y = 1，不變）、增益在框底往下留 4 ⇒ -(36 + 4) = -40
    -- （留 4 給高出圖示的層數，同目標框）
    Aura(els, "buffs", { y = -(H + 4) })
    -- 快樂度表情（永恆版才有）：頭像右下角內側，15×15：x = 36 - 15 - 1 = 20、y = -20
    Icon(els, "happiness", H - 15 - 1, -(H - 15 - 1), 15)
end

local function CardParty(u)
    local els = u.elements
    local W, H = CARD_P_W, CARD_P_H
    local px, bx, bw = CardColumns(W, H, false)   -- 0, 38, 130
    Put(u.frame, { w = W, h = H, spacing = CARD_P_SPACING })
    if els.portrait then
        Put(els.portrait, { enabled = true, x = px, y = 0, w = H, h = H,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 },
                            border = true })
    end
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = CARD_P_HP_H, barAlpha = 1,
                     texts = {
                         -- 百分比貼右緣（約 32 寬 ⇒ 條內 95..127，框座標 133..165）
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = bw, h = CARD_P_HP_H, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = CARD_P_MP_Y, w = bw, h = CARD_P_MP_H, texts = {} })
    -- 職責圖示在條內左側（38 + 3 = 41、垂直置中 (28 - 14) / 2 = 7），
    -- 名字接在後面：41 + 14 + 2 = 57 起、寬 68 ⇒ 到 125，百分比（「100%」12 號約 38 寬，
    -- 從右緣 165 往左長到 127）之前留 2
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 3 + 14 + 2, y = 0, w = 68, h = CARD_P_HP_H, size = 12,
                 justifyV = "MIDDLE" },
        TextDef{ pattern = STATUS_FULL, x = bx, y = 0, w = bw, h = CARD_P_HP_H, size = 11,
                 justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
    }
    -- 施法條（預設關）：蓋在兩條上。圖示 16（(36 - 16) / 2 = 10），法術名 4 + 16 + 4 = 24 起、寬 60 ⇒ 到 84，
    -- 秒數（約 40 寬、靠右留 4）在 86～126
    if els.castbar then
        local cb = els.castbar
        Put(cb, { x = bx, y = 0, w = bw, h = H })
        Put(cb.icon,  { x = 4, y = -(H - 16) / 2, w = 16, h = 16 })
        Put(cb.spell, { x = 24, y = 0, w = 60, h = H, size = 11, justifyV = "MIDDLE" })
        Put(cb.time,  { x = -4, y = 0, w = bw, h = H, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" })
        Put(cb.castTarget, { x = -4, y = -1, w = bw, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" })
    end
    -- 光環：框寬跟經典隊伍框相同 ⇒ 減益沿用經典（x = 0、y = 4、20 見方、8 × 20 ＋ 7 ＝ 167）；
    -- 這裡沒有往左下錯開的能量條，增益改成跟減益同一個左緣（x = 0）、貼框底留 4 ⇒ y = -(36 + 4) = -40
    Aura(els, "buffs", { x = 0, y = -(H + 4) })
    -- 小圖示：全部收進框裡（框頂上方是減益列，跨框頂的會蓋到減益）
    --   職責：條內左側 (41, -7)
    --   隊長：頭像左上角內側 (1, -1)，10×10
    --   團標：頭像右下角內側，14×14：x = 36 - 14 - 1 = 21、y = -(36 - 14 - 1) = -21
    Icon(els, "role", bx + 3, -(CARD_P_HP_H - 14) / 2, 14)
    Icon(els, "leader", 1, -1, 10)
    Icon(els, "raidtarget", H - 14 - 1, -(H - 14 - 1), 14)
end

------------------------------------------------------------
-- 第二批樣式共用的收尾：施法條、光環、小圖示、觀察按鈕
--
-- 規則全部比照精簡條（理由見 SlimBig／SlimParty 的註解），差別只有框的寬高與「條那一欄」在哪：
--   o.cx／o.cw   條那一欄的左緣與寬（頭像在旁邊的樣式不是整個框寬）；施法條與團標的水平範圍
--   o.cy／o.ch   施法條蓋住的那一段（預設整個框高）
--   o.rtx        團標的 x（預設在那一欄正中）
--   o.inspectX／o.inspectY／o.pvpX／o.pvpY  觀察按鈕與 PvP（預設照 OuterIcons 的規則）
------------------------------------------------------------
-- 蓋在框上的施法條，任意矩形：圖示 = 高 - 8（最大 20）、垂直置中；法術名接在圖示後面，
-- 寬到秒數的字（約 40 寬、靠右留 4）之前。small＝窄框／隊伍（字縮一號）
local function RectCastbar(cb, x, y, w, h, small)
    local icon = math.max(8, math.min(h - 8, 20))
    Put(cb, { x = x, y = y, w = w, h = h })
    Put(cb.icon,  { x = 4, y = -(h - icon) / 2, w = icon, h = icon })
    Put(cb.spell, { x = 4 + icon + 4, y = 0, w = math.max(20, w - (4 + icon + 4) - 44), h = h,
                    size = small and 11 or nil, justifyV = "MIDDLE" })
    Put(cb.time,  { x = -4, y = 0, w = w, h = h, size = small and 10 or 11,
                    justifyH = "RIGHT", justifyV = "MIDDLE" })
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" })
end

------------------------------------------------------------
-- 圓頭施法條（膠囊、水彩，2026-12-01 使用者指定）：兩端圓頭（shape "pill"，Core/Shapes.lua 的端蓋遮罩）、
-- 圖示就是頭像那一側的圓頭（圓形、白圈 1，直徑 ＝ 條高 h，呼應圓頭像）、法術名接在圖示後面、秒數在遠端讓開圓頭（h ÷ 2）。
-- 條不再蓋住血條：浮在名字那一行上方，或（寵物、隊伍：上方是別的框或減益列）只蓋名字那一行 ⇒ 填充不透明、
-- 不畫火花（填充不透明就不靠火花讀進度；火花 2.2 倍條高，會從圓頭上下戳出去）。
--   right ＝ 頭像在右（目標側）：圖示在右端、法術名靠右、秒數靠左（跟名字／百分比那一行一起鏡像）
--   small ＝ 窄框／隊伍（字縮一號）
-- 秒數的字寬：「0.3/1.5」11 號約 36、10 號約 32 ⇒ 法術名讓出 40／36（長引導的「12.3/15.0」多 8 左右，只在法術名也很長時才會碰到）
-- 施法目標（預設關）：條的正上方一行、靠遠端
-- ⚠ 掛在 Styles 上、不開檔案層 local：拆檔前是為了繞 main chunk 200 個 local 的上限；現在 Core/Styles/*.lua 各檔也直接叫 Styles.*，別改回 local
------------------------------------------------------------
function Styles.RoundCastbar(cb, x, y, w, h, right, small)
    local r = h / 2
    local pad = h + 3
    local timeW = small and 36 or 40
    Put(cb, { x = x, y = y, w = w, h = h, shape = "pill", barAlpha = 1, showSpark = false })
    Put(cb.icon, { x = right and (w - h) or 0, y = 0, w = h, h = h, shape = "circle", ringWidth = 1 })
    Put(cb.spell, { x = right and (r + timeW) or pad, y = 0, w = math.max(20, w - pad - r - timeW), h = h,
                    size = small and 10 or 11, justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE" })
    -- 秒數的框從圓頭內側（r）拉到另一端，靠遠端對齊
    Put(cb.time,  { x = right and r or -r, y = 0, w = w, h = h, size = small and 9 or 10,
                    justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE" })
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, size = 9,
                         justifyH = right and "LEFT" or "RIGHT", justifyV = "BOTTOM" })
end

------------------------------------------------------------
-- 斜切施法條（鬥陣特攻兩款，2026-12-01 使用者指定「施法條也改成斜的」）：「/」平行四邊形（shape "slant"、shapeFlip false，
-- Core/Shapes.lua 的端蓋遮罩；Elements/Castbar.lua 吃 edb.shape、走 Shapes.ApplyBar），斜率同條與名牌 K ＝ SLANT_K。
-- 樣式給的矩形 ＝ 內容那一塊的「/」平行四邊形（x ＝ L(底)、w ＝ R(頂) − x）⇒ 兩條斜邊疊在內容的 L／R 斜線上。
-- 不畫火花（同 RoundCastbar：火花 2.2 倍條高，會從斜邊上下戳出去）。
--   圖示方形 s ＝ clamp(h − 8, 8, 20)、垂直置中；左緣讓開左斜邊：「/」的左斜邊 x(y) ＝ K·(h − y)（y 從條頂往下量），
--     圖示頂那一列 y ＝ (h − s) ÷ 2 ⇒ 斜邊在 K·(h ＋ s) ÷ 2，再留 2 ⇒ 圖示 x ＝ K·(h ＋ s) ÷ 2 ＋ 2
--     （例：大框 h 40 ⇒ s 20、x ＝ 0.36 × 30 ＋ 2 ＝ 12.8；h 14 ⇒ s 8、x ＝ 0.36 × 11 ＋ 2 ＝ 5.96）
--   法術名 x ＝ 圖示 x ＋ s ＋ 4；秒數靠右、右緣讓開右斜邊在條中線那一列的位置 K·h ÷ 2 再留 4；
--     法術名寬讓出秒數（大 40、small 36）與右斜邊
--   施法目標：預設照 RoundCastbar（條上方一行、靠右）；inside ＝ 條上方放不下一行字（隊伍、首領）⇒ 條內右上角、讓開右斜邊
-- ⚠ 掛在 Styles 上、不開檔案層 local：拆檔前是為了繞 main chunk 200 個 local 的上限；現在 Core/Styles/*.lua 各檔也直接叫 Styles.*，別改回 local
------------------------------------------------------------
function Styles.SlantCastbar(cb, x, y, w, h, small, inside)
    local K = ns.Shapes.SLANT_K
    local s = math.max(8, math.min(h - 8, 20))
    local ix = K * (h + s) / 2 + 2
    local tr = K * h / 2 + 4
    local timeW = small and 36 or 40
    local sx = ix + s + 4
    Put(cb, { x = x, y = y, w = w, h = h, shape = "slant", shapeFlip = false, barAlpha = 1, showSpark = false })
    Put(cb.icon, { x = ix, y = -(h - s) / 2, w = s, h = s })
    Put(cb.spell, { x = sx, y = 0, w = math.max(20, w - sx - tr - timeW), h = h,
                    size = small and 10 or 11, justifyH = "LEFT", justifyV = "MIDDLE" })
    Put(cb.time,  { x = -tr, y = 0, w = w, h = h, size = small and 9 or 10, justifyH = "RIGHT", justifyV = "MIDDLE" })
    if inside then
        Put(cb.castTarget, { x = -tr, y = -1, w = w, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" })
    else
        Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" })
    end
end

------------------------------------------------------------
-- 跨在框頂角落的小圖示（隊長 7..19、狀態 −8..6，頂都在 10；PvP、觀察鈕）跟浮在框頂上方的施法條撞到 ⇒ 條的那一端往內縮到
-- 離圖示 3（開關不看：位置是給玩家打開時用的）。撞到 ＝ 有交集，或貼在一起（差不到 1：邊貼邊看起來是黏著的，
-- 例：掛牌目標的條底剛好落在隊長圖示的頂 10）。
--   x1／x2 ＝ 條的左右（不含外框）；vB／vT ＝ 條含外框與陰影的下／上緣；ex ＝ 外框左右外擴；d ＝ 硬陰影往右下偏
-- 用的地方：浮空的施法條（FloatCastbar）、膠囊／水彩浮在名字行上方的圓頭施法條（PillBig、Craft.WaterBig：目標的條從 0／6 起，
-- 原本跟左上角的隊長、狀態圖示疊在一起，2026-12-01 修）
-- ⚠ 掛在 Styles 上、不開檔案層 local：拆檔前是為了繞 main chunk 200 個 local 的上限；現在 Core/Styles/*.lua 各檔也直接叫 Styles.*，別改回 local
------------------------------------------------------------
function Styles.CornerHits(e, x1, x2, vB, vT, ex, d)
    if type(e) ~= "table" then return false end
    local l, tp = tonumber(e.x) or 0, tonumber(e.y) or 0
    local r, b = l + (tonumber(e.w) or 0), tp - (tonumber(e.h) or 0)
    return r > l and tp > b and tp > vB - 1 and b < vT + 1 and l < x2 + ex + d + 1 and r > x1 - ex - 1
end

function Styles.ClearCorners(els, x1, x2, vB, vT, ex, d)
    local icons = els.icons or {}
    for _, e in ipairs({ icons.leader or false, icons.status or false, icons.pvp or false, els.inspect or false }) do
        if Styles.CornerHits(e, x1, x2, vB, vT, ex, d) then
            local l = tonumber(e.x) or 0
            local r = l + (tonumber(e.w) or 0)
            if (l + r) / 2 < (x1 + x2) / 2 then
                x1 = math.max(x1, r + 3 + ex)
            else
                x2 = math.min(x2, l - 3 - ex - d)
            end
        end
    end
    return x1, x2
end

-- 斜線格（Styles.FLOAT_CB_LATTICE）的浮空施法條：兩端要留在斜邊延長線上、不能像 ClearCorners 那樣往內縮 ⇒ 反過來推圖示。
-- 撞到條的那一側，跟條同高（含外框、陰影的 vB..vT）的角落圖示**整組**往外推同一個量（彼此的相對位置不變），推到最近那顆離條 3。
--   例：鬥陣特攻（矩形頭像）的目標 條左端 16.85，隊長 7..19、狀態 −8..6 跨在左上角 ⇒ 整組往左 5.15（隊長 1.85..13.85、狀態 −13.15..0.85）；
--   六角那款的條左端 22.86 本來就離隊長 3.86，不動
function Styles.PushCorners(els, x1, x2, vB, vT, ex, d)
    local icons = els.icons or {}
    local list = { icons.leader or false, icons.status or false, icons.pvp or false, els.inspect or false }
    local mid = (x1 + x2) / 2
    local dl, dr = 0, 0
    for _, e in ipairs(list) do
        if Styles.CornerHits(e, x1, x2, vB, vT, ex, d) then
            local l = tonumber(e.x) or 0
            local r = l + (tonumber(e.w) or 0)
            if (l + r) / 2 < mid then dl = math.min(dl, x1 - 3 - ex - r) else dr = math.max(dr, x2 + 3 + ex + d - l) end
        end
    end
    if dl == 0 and dr == 0 then return end
    for _, e in ipairs(list) do
        if type(e) == "table" then
            local l, w, tp = tonumber(e.x) or 0, tonumber(e.w) or 0, tonumber(e.y) or 0
            if tp > vB - 1 and tp - (tonumber(e.h) or w) < vT + 1 then
                if l + w / 2 < mid then e.x = l + dl else e.x = l + dr end
            end
        end
    end
end

local function BigTail(u, unitKey, W, H, o)
    o = o or {}
    local els = u.elements
    local cx, cw = o.cx or 0, o.cw or W
    if els.castbar then
        if unitKey == "focus" then
            FocusCastbar(els.castbar, W)
        else
            RectCastbar(els.castbar, cx, o.cy or 0, cw, o.ch or H, unitKey == "pet")
        end
    end
    -- 光環：同精簡條，只把框高代進去
    if unitKey == "player" then
        Aura(els, "buffs", { y = -(H + 27) })
    elseif unitKey == "target" then
        Aura(els, "buffs", { x = 0, y = -(H + 4), w = 24, h = 24 })
    elseif unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 1) })
        Aura(els, "buffs",   { y = -(H + 1) - 19 - 1 })
    elseif unitKey == "pet" then
        Aura(els, "buffs", { y = -(H + 4) })
    end
    -- 小圖示：同精簡條（專注的團標、寵物的快樂度在框左邊外側垂直置中；玩家／目標的團標跨在框頂、
    -- PvP 在框左邊外側）
    if unitKey == "focus" then
        Icon(els, "raidtarget", -20, -(H - 16) / 2, 16)
    elseif unitKey == "pet" then
        Icon(els, "happiness", -17, -(H - 15) / 2, 15)
    else
        Icon(els, "raidtarget", o.rtx or (cx + (cw - 20) / 2), 12, 20)
        OuterIcons(u, unitKey, W, H, o)
    end
end

-- 隊伍：光環上下兩排（圖示 19：8 × 19 ＋ 7 ＝ 159 ＝ 160 − 1）、格距容得下兩排、施法條蓋在框上、
-- 隊長與團標在框左邊外側（o.inPortrait＝頭像在左的樣式，收進頭像的兩個角，同頭像卡）
local P_W, P_AURA = 160, 19
local function PartyTail(u, H, o)
    o = o or {}
    local els = u.elements
    local W = P_W
    u.frame.spacing = H + 4 + P_AURA + 4 + P_AURA + 4
    if els.castbar then
        local cw = o.cw or W
        RectCastbar(els.castbar, o.cx or 0, o.cy or 0, cw, o.ch or H, true)
        -- 格距小，條上方放不下一行字：施法目標改成條內右上角（同精簡條）
        Put(els.castbar.castTarget, { x = -4, y = -1, w = cw, h = 10, justifyV = "TOP" })
    end
    Aura(els, "debuffs", { x = 0, y = 4, w = P_AURA, h = P_AURA })
    Aura(els, "buffs",   { x = 0, y = -(H + 4), w = P_AURA, h = P_AURA })
    if o.inPortrait then
        local ph = o.inPortrait
        Icon(els, "leader", 1, -1, 10)
        Icon(els, "raidtarget", ph - 14 - 1, -(ph - 14 - 1), 14)
    else
        Icon(els, "leader", -15, -1, 10)
        Icon(els, "raidtarget", -17, -math.max(11, H - 14), 14)
    end
end

local function StatusText(unitKey, x, y, w, h, size)
    return TextDef{ pattern = StatusFor(unitKey), x = x, y = y, w = w, h = h, size = size or 11,
                    justifyH = "CENTER", justifyV = "MIDDLE", level = 10 }
end
local function DarkPortrait(els, x, y, w, h)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = y, w = w, h = h,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 },
                            border = true })
    end
end
local function NoPortrait(els)
    if els.portrait then els.portrait.enabled = false end
end
-- 目標／專注的名字帶等級與分類（同一條文字，理由見 LEVEL_NAME）
local function NameOf(unitKey) return TARGET_SIDE[unitKey] and LEVEL_NAME or "[name]" end

-- 給後面的樣式檔取回（Styles.Kit）
Kit.L = L
Kit.DB = DB
Kit.DeepCopy = DeepCopy
Kit.SUPPORTED = SUPPORTED
Kit.KNOWN = KNOWN
Kit.TARGET_SIDE = TARGET_SIDE
Kit.INK_IDS = INK_IDS
Kit.INK_STYLE = INK_STYLE
Kit.INK_RIGHT = INK_RIGHT
Kit.DefaultAnchor = DefaultAnchor
Kit.OwnAnchor = OwnAnchor
Kit.StyleForce = StyleForce
Kit.PathSet = PathSet
Kit.Put = Put
Kit.TextDef = TextDef
Kit.GRAY_TEXT = GRAY_TEXT
Kit.Aura = Aura
Kit.Icon = Icon
Kit.INSPECT_SIZE = INSPECT_SIZE
Kit.PVP_SIZE = PVP_SIZE
Kit.NARROW = NARROW
Kit.SlimBigHPTexts = SlimBigHPTexts
Kit.FocusCastbar = FocusCastbar
Kit.SlimBig = SlimBig
Kit.SlimParty = SlimParty
Kit.PORTRAIT_BG = PORTRAIT_BG
Kit.CardColumns = CardColumns
Kit.CardBig = CardBig
Kit.CardPet = CardPet
Kit.CardParty = CardParty
Kit.RectCastbar = RectCastbar
Kit.BigTail = BigTail
Kit.P_W = P_W
Kit.PartyTail = PartyTail
Kit.StatusText = StatusText
Kit.DarkPortrait = DarkPortrait
Kit.NoPortrait = NoPortrait
Kit.NameOf = NameOf
