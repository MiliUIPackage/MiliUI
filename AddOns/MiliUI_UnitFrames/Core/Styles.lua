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
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local DB = ns.DB
local DeepCopy = ns.MiliUIDB.DeepCopy

ns.Styles = {}
local Styles = ns.Styles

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
    -- 多格單位自動步距時玩家設的「剩下的空隙」（步距本身照框與光環列自動算，見 ns.AutoStackStep）
    { "frame", "autoSpacing" }, { "frame", "stackGap" },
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

    -- 玩家框底下那疊（整組）
    { "elements", "classpower" }, { "elements", "manabar" },

    -- 觀察按鈕
    { "elements", "inspect", "enabled" }, { "elements", "inspect", "hideInCombat" },
    { "elements", "inspect", "style" },

    -- 寵物快樂度表情（永恆版才有這個元件）：開關與「什麼時候顯示」是行為不是版面
    { "elements", "icons", "happiness", "enabled" }, { "elements", "icons", "happiness", "showWhen" },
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
    },
    -- 頭像方塊的隊伍是橫排的：隊伍的目標預設貼在隊伍框右邊會壓到下一格 ⇒ 改貼在每一格的正下方
    partytarget = {
        token = { on = true, to = "party", point = "TOP", relPoint = "BOTTOM", x = 0, y = -4 },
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
-- ⚠ 這支檔的 main chunk 貼著 Lua 200 個 local 的上限：新樣式的數字加進表裡，不要再開新的檔案層 local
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
                          { "frame", "hSpacing", v = 8 } } },
}
-- 觀察按鈕（只有目標框有）：按鈕得放在框**左邊**外側的樣式一律先關掉（使用者定案：想要的人自己開）。
-- 頭像在右端的樣式（頭像卡／徽章／對戰）按鈕浮在頭像角上，照常留著。開關平常在保留清單裡，
-- 所以走這張表：玩家自己打開的（存檔不等於這裡帶的 false）換樣式時會留著，重新套用同一款則回到關。
STYLE_FORCE.target = {}
-- 鬥陣特攻（ow）：右上角給團標了（跨在頭像可見頂邊的正中），觀察按鈕走 OuterIcons 預設的左邊外側 ⇒ 一樣先關
for _, id in ipairs({ "slim", "nameline", "banner", "twin", "bignum", "block",
                      "tab", "roster", "token", "panel", "segmented",
                      "masthead", "gauge", "plaque", "ow", "ow2" }) do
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
-- ⚠ 掛在 Styles 上、不開檔案層 local（main chunk 貼著 200 個 local 的上限）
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
-- ⚠ 掛在 Styles 上、不開檔案層 local：這支檔的 main chunk 貼著 Lua 200 個 local 的上限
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
-- ⚠ 掛在 Styles 上、不開檔案層 local：這支檔的 main chunk 貼著 Lua 200 個 local 的上限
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
-- ⚠ 掛在 Styles 上、不開檔案層 local：這支檔的 main chunk 貼著 Lua 200 個 local 的上限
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

------------------------------------------------------------
-- 名條（nameline）
--
-- 名字與數字浮在條的**上方**一行，條只剩一道細條。沒有頭像。
--   大框 200 × 28：文字 14（0..-14）、血條 11（-14..-25）、能量條 4（-24..-28，共用 1px）
--   窄框 120 × 22：文字 12、血條 8（-12..-20）、能量條 3（-19..-22）
--   隊伍 160 × 26：文字 13、血條 10（-13..-23）、能量條 4（-22..-26）
-- 血量數字掛在 hpbar.texts（座標相對血條 TOPLEFT，y 為正＝在條的上方）。
------------------------------------------------------------
local function NamelineBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 12 or 14, narrow and 8 or 11, narrow and 3 or 4
    local H = T + HP + MP - 1                      -- 28／22
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    -- 百分比貼右緣；大框再多一條目前血量（右緣在 200 - 40 = 160，留 40 給「100%」）
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = narrow and 11 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = -40, y = T, w = W, h = T, size = 10,
                                     justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 名字：大框寬 86（到 87；團標 90～110、目前血量從 160 往左長到 105～115）；窄框 120 - 1 - 40 = 79
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 1, y = 0, w = narrow and (W - 1 - 40) or 86, h = T,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T),
    }
    BigTail(u, unitKey, W, H)
end

local function NamelineParty(u)
    local els = u.elements
    local W, T, HP, MP = P_W, 13, 10, 4
    local H = T + HP + MP - 1                      -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方在文字那一行最左；名字 12 + 2 = 14 起、寬 104 ⇒ 到 118，百分比在 122 之後
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = 104, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 橫幅頭像（banner）
--
-- 頭像是一條寬橫幅在最上面（深色底＋1px 邊框），名字壓在橫幅左下角，血條與能量條收在橫幅底下。
--   大框 200 × 49：頭像 32（0..-32）、血條 14（-31..-45）、能量條 5（-44..-49）
--   窄框 120 × 31：頭像 20、血條 10（-19..-29）、能量條 3（-28..-31）
--   隊伍 160 × 35：頭像 22、血條 11（-21..-32）、能量條 4（-31..-35）
-- 施法條蓋在橫幅上（條照常看得到）。
------------------------------------------------------------
local function BannerBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local PT, HP, MP = narrow and 20 or 32, narrow and 10 or 14, narrow and 3 or 5
    local H = PT + HP + MP - 2                     -- 49／31
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = narrow and 9 or 11,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 4, y = 0, w = 100, h = HP, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    -- 名字貼橫幅底（大框：高 14、y = -(32 - 14 - 2) = -16；窄框：高 12、y = -7）。
    -- 大框右下角是等級（玩家）／等級與分類（目標），寬 60
    local nh = narrow and 12 or 14
    local ny = -(PT - nh - (narrow and 1 or 2))
    els.texts = {
        TextDef{ pattern = "[name]", x = narrow and 3 or 4, y = ny, w = narrow and (W - 6) or (W - 4 - 64), h = nh,
                 size = narrow and 10 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, PT, narrow and 10 or 12),
    }
    if not narrow then
        tinsert(els.texts, 2, TextDef{
            pattern = TARGET_SIDE[unitKey] and "[difficulty:level][difficulty:classification]" or "[level]",
            x = -4, y = ny, w = W, h = nh, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 團標放橫幅右上角（正中是模型的臉）：20 寬、右緣離框 4 ⇒ x = W - 24
    BigTail(u, unitKey, W, H, { cy = 0, ch = PT, rtx = W - 24 })
end

local function BannerParty(u)
    local els = u.elements
    local W, PT, HP, MP = P_W, 22, 11, 4
    local H = PT + HP + MP - 2                     -- 35
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 9,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    -- 職責 14 見方在橫幅左側垂直置中 (22 - 14) / 2 = 4；名字 3 + 14 + 2 = 19 起
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = W - 19 - 4, h = PT, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, -(PT - 1), W, HP, 9),
    }
    Icon(els, "role", 3, -(PT - 14) / 2, 14)
    PartyTail(u, H, { cy = 0, ch = PT })
end

------------------------------------------------------------
-- 雙條（twin）
--
-- 能量條加厚到放得下數字，跟血條是上下兩條同等地位的條。沒有頭像。
--   大框 200 × 32：血條 20、能量條 13（-19..-32），能量條上有目前值（左）與百分比（右）
--   窄框 120 × 23：血條 16、能量條 8（-15..-23），能量條不放字
--   隊伍 160 × 26：血條 18、能量條 9（-17..-26）
------------------------------------------------------------
local function TwinBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 16 or 20, narrow and 8 or 13
    local H = HP + MP - 1                          -- 32／23
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = SlimBigHPTexts(W, HP)
    if narrow then hpTexts = { hpTexts[2] } end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    local mpTexts = {}
    if not narrow then
        mpTexts = {
            TextDef{ pattern = "[curmp]", x = 4, y = 0, w = 100, h = MP, size = 9,
                     justifyV = "MIDDLE", level = 11, color = GRAY_TEXT },
            TextDef{ pattern = "[percmp]%", x = -3, y = 0, w = W, h = MP, size = 10,
                     justifyH = "RIGHT", justifyV = "MIDDLE", level = 11 },
        }
    end
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = mpTexts })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 3, y = 0, w = narrow and (W - 3 - 42) or 86, h = HP,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, HP, 12),
    }
    BigTail(u, unitKey, W, H)
end

local function TwinParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 18, 9
    local H = HP + MP - 1                          -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = 95, h = HP, size = 12, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, HP),
    }
    Icon(els, "role", 3, -(HP - 14) / 2, 14)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 徽章（badge）
--
-- 小方頭像在外側（玩家／寵物／隊伍在左、目標／專注在右），名字獨立一行在條的上方，條比頭像卡矮。
--   大框 200 × 36：頭像 36、間隔 2、條欄 162；文字 17（0..-17）、血條 14（-17..-31）、能量條 6（-30..-36）
--   窄框 120 × 24：頭像 24、條欄 94；文字 12、血條 9（-12..-21）、能量條 4（-20..-24）
--   隊伍 160 × 30：頭像 30、條欄 128；文字 13、血條 12（-13..-25）、能量條 6（-24..-30）
------------------------------------------------------------
local function BadgeBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 120 or 200, narrow and 24 or 36
    local T, HP, MP = narrow and 12 or 17, narrow and 9 or 14, narrow and 4 or 6
    local px, bx, bw = CardColumns(W, H, right)    -- 大框：玩家 0,38,162／目標 164,0,162
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    -- 數字在**遠離頭像**那一側
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local fx, nx = right and 3 or -3, right and -3 or 3
    local hpTexts
    if narrow then
        -- 窄框的血條只有 9 高放不下字：百分比放到文字那一行（條的上方）
        hpTexts = { TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T, w = bw, h = T, size = 10,
                             justifyH = far, justifyV = "MIDDLE" } }
    else
        hpTexts = {
            TextDef{ pattern = "[curhp]", x = nx, y = 0, w = bw, h = HP, size = 10,
                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT },
            TextDef{ pattern = "[perchp]%", x = fx, y = 0, w = bw, h = HP, size = 11,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    end
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 名字在**靠近頭像**那一側。大框：目標側的等級寫在名字裡、名字用整欄寬；玩家另放一條等級在遠側（寬 30）。
    -- 窄框：讓出百分比（約 36 寬）
    local nameW = narrow and (bw - 2 - 38) or (right and (bw - 4) or (bw - 4 - 32))
    local nameX = right and (bx + bw - 2 - nameW) or (bx + 2)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = nameX, y = 0, w = nameW, h = T, size = narrow and 10 or 12,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, -T, bw, HP, narrow and 9 or 11),
    }
    if not narrow and not right then
        tinsert(els.texts, 2, TextDef{ pattern = "[level]", x = bx + bw - 2 - 30, y = 0, w = 30, h = T, size = 10,
                                       justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在條那一欄（不蓋頭像）；觀察按鈕同頭像卡：浮在右邊頭像的右上角
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, inspectX = W - 20, inspectY = 5 })
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：頭像右下角內側，同頭像卡的寵物
        Icon(els, "happiness", H - 15 - 1, -(H - 15 - 1), 15)
    end
end

local function BadgeParty(u)
    local els = u.elements
    local W, H, T, HP, MP = P_W, 30, 13, 12, 6
    local px, bx, bw = CardColumns(W, H, false)    -- 0, 32, 128
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = bw, h = T, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 職責 12 見方在文字那一行（條欄左緣）；名字 32 + 12 + 2 = 46 起、寬 76 ⇒ 到 122，百分比在 124 之後
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = 0, w = 76, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, -T, bw, HP, 10),
    }
    Icon(els, "role", bx, -(T - 12) / 2, 12)
    PartyTail(u, H, { cx = bx, cw = bw, inPortrait = H })
end

------------------------------------------------------------
-- 大數字（bignum）
--
-- 血量百分比放到最大，條退成底下一道細線。玩家／寵物／隊伍的數字在右、目標／專注在左（鏡像）。
--   大框 200 × 34：文字 27（0..-27）、血條 5（-27..-32）、能量條 3（-31..-34）；數字 22 號
--   窄框 120 × 21：文字 15、血條 4（-15..-19）、能量條 3（-18..-21）；數字 13 號
--   隊伍 160 × 24：文字 17、血條 5（-17..-22）、能量條 3（-21..-24）；數字 15 號
------------------------------------------------------------
local function BignumBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true     -- 目標側：數字在左、名字在右
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 15 or 27, narrow and 4 or 5, 3
    local H = T + HP + MP - 1                      -- 34／21
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local numSide  = right and "LEFT" or "RIGHT"
    local nameSide = right and "RIGHT" or "LEFT"
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T, w = W, h = T, size = narrow and 13 or 22,
                 justifyH = numSide, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量：名字底下第二行（框座標 -14..-26 ⇒ 相對血條 y = 27 - 14 = 13）
        tinsert(hpTexts, TextDef{ pattern = "[curhp]", x = right and -1 or 1, y = 13, w = W, h = 12, size = 10,
                                  justifyH = nameSide, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 名字寬：大框 86（團標在 90～110；「100%」22 號約 62 寬，在另一端）；窄框 120 - 1 - 44 = 75
    local nameW = narrow and (W - 1 - 44) or 86
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (W - 1 - nameW) or 1, y = narrow and 0 or -1,
                 w = nameW, h = narrow and T or 13, size = narrow and 10 or 12,
                 justifyH = nameSide, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T, narrow and 10 or 12),
    }
    BigTail(u, unitKey, W, H)
end

local function BignumParty(u)
    local els = u.elements
    local W, T, HP, MP = P_W, 17, 5, 3
    local H = T + HP + MP - 1                      -- 24
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -1, y = T, w = W, h = T, size = 15,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方；名字 14 起、寬 96 ⇒ 到 110（「100%」15 號約 44 寬，從 159 往左到 115）
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = 96, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 厚條（block）
--
-- 一整塊高血條、沒有頭像：名字在左上、目前血量在左下、百分比用大字靠右。
--   大框 200 × 41：血條 36、能量條 6（-35..-41）；百分比 19 號
--   窄框 120 × 27：血條 24、能量條 4（-23..-27）；百分比 13 號，不放目前血量
--   隊伍 160 × 32：血條 28、能量條 5（-27..-32）；百分比 15 號
------------------------------------------------------------
local function BlockBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 24 or 36, narrow and 4 or 6
    local H = HP + MP - 1                          -- 41／27
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = narrow and -4 or -5, y = 0, w = W, h = HP, size = narrow and 13 or 19,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量：第二行（-19..-32）
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 5, y = -19, w = 120, h = 13, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    -- 名字：大框第一行（-3..-18）、寬 132（「100%」19 號約 54 寬，從 195 往左到 141）；
    -- 窄框整條高度垂直置中、寬 120 - 4 - 44 = 72
    if narrow then
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = 4, y = 0, w = W - 4 - 44, h = HP, size = 11, justifyV = "MIDDLE" },
            StatusText(unitKey, 0, 0, W, HP, 11),
        }
    else
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = 5, y = -3, w = 132, h = 15, size = 13, justifyV = "MIDDLE" },
            StatusText(unitKey, 0, 0, W, HP, 12),
        }
    end
    -- 團標放右上角（正中上緣是名字）：百分比的字面上緣約 -9，團標下緣 -8
    BigTail(u, unitKey, W, H, { rtx = W - 26 })
end

local function BlockParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 28, 5
    local H = HP + MP - 1                          -- 32
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -4, y = 0, w = W, h = HP, size = 15,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    -- 職責 14 見方垂直置中 (28 - 14) / 2 = 7；名字 4 + 14 + 2 = 20 起、寬 90 ⇒ 到 110
    els.texts = {
        TextDef{ pattern = "[name]", x = 20, y = 0, w = 90, h = HP, size = 12, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, HP),
    }
    Icon(els, "role", 4, -(HP - 14) / 2, 14)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 對戰（versus）
--
-- 格鬥遊戲的血條：玩家與目標兩條長條面對面，頭像在外側兩端，血量從外側往中央扣
-- （玩家的條從右往左填，見 STYLE_FORCE）。只有玩家與目標是這個長相；專注／寵物／隊伍用精簡條。
--   276 × 34：頭像 34、間隔 2、條欄 240；名字 13（0..-13）、血條 16（-13..-29）、能量條 6（-28..-34）
-- 名字在條的**上方**：玩家框底下掛著魔力小條與資源條（從能量條底邊起算），名字放下面會被壓到。
-- 位置：樣式照例不動框的位置；設定頁套用時的彈窗問要不要搬到畫面上方中央（Styles.OPTIONS 的 place）。
------------------------------------------------------------
local VS_W, VS_H = 276, 34
local function VersusBig(u, unitKey)
    local els = u.elements
    local right = TARGET_SIDE[unitKey] == true     -- 目標：頭像在右端、條的左端朝中央
    local W, H, T, HP, MP = VS_W, VS_H, 13, 16, 6
    local px, bx, bw = CardColumns(W, H, right)    -- 玩家 0,36,240／目標 242,0,240
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, px, 0, H, H)
    -- 百分比在**朝中央**那一端、目前血量在外側那一端
    local inner = right and "LEFT" or "RIGHT"
    local outer = right and "RIGHT" or "LEFT"
    Put(els.hpbar, { x = bx, y = -T, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[curhp]", x = right and -4 or 4, y = 0, w = bw, h = HP, size = 10,
                                  justifyH = outer, justifyV = "MIDDLE", color = GRAY_TEXT },
                         TextDef{ pattern = "[perchp]%", x = right and 4 or -4, y = 0, w = bw, h = HP, size = 12,
                                  justifyH = inner, justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(T + HP - 1), w = bw, h = MP, texts = {} })
    -- 名字在外側那一端、寬 108（團標在條欄正中 110～130）
    local nameW = 108
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - 1 - nameW) or (bx + 1), y = 0, w = nameW, h = T,
                 size = 11, justifyH = outer, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, -T, bw, HP, 11),
    }
    -- 兩個框朝中央那一側只隔 16，放不下外側圖示：
    --   目標的觀察按鈕浮在右端頭像的右上角（凸出框外 5）；
    --   PvP 都放在自己頭像的正上方（玩家 x = 3、目標 x = 242 + 3，下緣離框頂 4）
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, inspectX = W - 20, inspectY = 5,
                                pvpX = px + (H - PVP_SIZE) / 2, pvpY = PVP_SIZE + 4 })
end

-- 套用「對戰」時把玩家／目標搬到畫面上方中央（玩家選了才搬）：框的上緣中點貼畫面上緣中點，
-- 兩個框各往外推「半個框寬 ＋ 8」（中間留 16），往下 48（容得下框上方那排 24 的減益與狀態圖示）。
-- x／y 是畫面單位、框寬要乘上縮放（框自己的 × 全域的）。錨定在別的框上的話關掉（on = false）。
local function PlaceVersus(u, unitKey)
    local sign = (unitKey == "player" and -1) or (unitKey == "target" and 1) or nil
    local f = u.frame
    if not sign or type(f) ~= "table" then return end
    local g = (tonumber(ns.db and ns.db.global and ns.db.global.scale) or 100) / 100
    local s = (tonumber(f.scale) or 100) / 100 * g
    f.point, f.relPoint = "TOP", "TOP"
    f.x = sign * math.floor(VS_W * s / 2 + 8 + 0.5)
    f.y = -48
    if type(f.anchor) == "table" then f.anchor.on = false end
end
------------------------------------------------------------
-- 套用時的選項（2026-12-01 使用者要求：套用前跳一個彈窗讓玩家挑，Options/StylePicker.lua）
--
-- 一款樣式可以有幾種挑法（對戰搬不搬位置、一個入口底下的兩種變體、以後的施法條樣式…），樣式庫只有一張卡，
-- 按「套用樣式」時彈窗把這款的選項列出來，玩家挑完才套。
-- Styles.OPTIONS[樣式 id] = { 選項, … }，每個選項：
--   key      builder 收到的 choices[key]（BUILDERS[id] ＝ function(u, unitKey, choices)）；
--            沒有 apply 的選項會存進 udb.styleOpts[key]（重新套用時預選、表單那一列的小示意圖照它畫）
--   label    L["…"]：彈窗裡那一節的標題
--   desc     選填 L["…"]：那一節底下的灰字
--   default  預設值（choices 裡某一個的 value）；樣式卡的示意圖畫的就是預設那一個
--   choices  { { value = …, label = L["…"], desc = L["…"]（選填：選中時接在 desc 後面） }, … }
--   units    選填：套用範圍有這些單位才問（搬位置只跟玩家／目標有關）
--   apply    選填：function(u, unitKey, value)，「套用當下才做的動作」：不進 Build、不存、試穿看不到（搬位置）
-- choices 一律先過 Styles.ResolveChoices：每個 key 都有合法的值，builder 不用判 nil。
------------------------------------------------------------
Styles.OPTIONS = {
    versus = {
        { key = "place", label = L["Position"], default = "keep", units = { player = true, target = true },
          desc = L["This style is designed for the top centre of the screen. Move the player and target frames there?"],
          choices = { { value = "move", label = L["Move them"] }, { value = "keep", label = L["Keep position"] } },
          apply = function(u, unitKey, v) if v == "move" then PlaceVersus(u, unitKey) end end },
    },
    -- 鬥陣特攻：浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板（見 Ow 那一節）。
    -- 變體的 label 要短：設定頁表單那一列會在樣式名後面用灰字接選中的那一個
    ow = {
        { key = "variant", label = L["Look"], default = "float", choices = {
            { value = "float", label = L["Floating"],
              desc = L["No backplate: bars and text float over the scene, held up by outlines and soft shadows."] },
            { value = "panel", label = L["Backplate"],
              desc = L["A translucent dark slanted panel behind the bars; easier to read on bright scenes."] },
        } },
    },
}

-- 鬥陣特攻 2（六角頭像）跟第一版同一組變體（浮空／底板）
Styles.OPTIONS.ow2 = Styles.OPTIONS.ow

------------------------------------------------------------
-- 每款共用的一題：施法條（2026-12-01 使用者定案）
--
-- 三個選擇（值會存進 udb.styleOpts.castbar，定了就不要改名）：
--   separate 不重疊 ＝ 施法條不蓋血條與能量條：玩家／目標／寵物／隊伍浮在框頂上方（Styles.FloatCastbar，長相跟著這款的血條）、
--                     專注照原本浮在框上方（FocusCastbar）、首領照原本在框下方（BossFix）
--   overlap  重疊   ＝ 施法時蓋住條：多數樣式原本的排法；專注改成蓋住它的條那一欄（Styles.OverlapCastbar）
--   hidden   不顯示 ＝ 施法條關掉（castbar.enabled ＝ false）；排法照原本。**不存進 styleOpts**（開關本身才是事實）
-- 開關（castbar.enabled，在保留清單裡）**只在玩家這次在彈窗裡親手點過這一題時才動**（2026-12-01 使用者定案）：
--   點過 ⇒ 不顯示＝關、重疊／不重疊＝開（這次套用的每個有施法條、能用那個選擇的單位）；沒點過（接受預選）、點卡片試穿 ⇒ 不動，
--   只照選擇改排法。機制：Compose 的第四個參數 ⇒ 表上掛暫時旗標 castbarForce（true／false／nil）⇒ CopyPreserved 最後照它
--   覆寫（預覽孿生重建也走 CopyPreserved，所以試穿看得到）⇒ ApplyMany 寫進存檔前拿掉旗標。
-- 每一款、每個有施法條的單位都問（units）；不能用的選擇在彈窗裡反灰（allow ＝ Styles.CastbarModes，理由見那支）。
-- 彈窗的預選（沒存過、或存的值這次不能用時）走 preselect（Styles.CastbarPreselect）。
-- **沒有預設值**：ResolveChoices 對這題沒給／認不得 ⇒ nil ＝ 每個單位照樣式原本的排法（Styles.CastbarNatural）⇒
--   沒重新套用的人、regress 都一個數字不變、不用遷移。選的跟原本一樣也不動。
-- 範圍裡只有部分單位不能用某個選擇（例：全部套用選「重疊」，首領不能用）⇒ 那些單位當作沒選（照原本的排法）。
-- 沒有 apply ⇒ 跟變體一樣存進 udb.styleOpts（不重疊／重疊；不顯示不存，見 noStore）。
-- ⚠ 掛在 Styles 上、不開檔案層 local：這支檔的 main chunk 貼著 Lua 200 個 local 的上限
------------------------------------------------------------
-- 「重疊」不能選的樣式：膠囊、水彩是使用者特地把施法條搬離血條的（圓頭施法條浮在名字行上方／只蓋名字行）；
-- 頭像牌的牌只有 56 寬，施法條是浮在牌上方的寬條
Styles.CASTBAR_FIXED = { pill = true, watercolor = true, token = true }
Styles.CASTBAR_OPTION = { key = "castbar", label = L["Cast bar"],
    units = { player = true, target = true, focus = true, pet = true, party = true, boss = true },
    allow = function(styleId, unitKey, value) return Styles.CastbarModes(styleId, unitKey)[value] == true end,
    preselect = function(styleId, unitKey, unitKeys, stored) return Styles.CastbarPreselect(styleId, unitKey, unitKeys, stored) end,
    -- 不存進 styleOpts／lastChoices 的值（Styles.StoredChoices）：不顯示的事實是開關本身
    noStore = { hidden = true },
    choices = {
        { value = "separate", label = L["Separate"],
          desc = L["The cast bar stays off the health and power bars (above the frame for most units, below it for boss frames), shaped like this style's bars. Debuffs and small icons in its way move aside."] },
        { value = "overlap",  label = L["Overlap"],
          desc = L["While casting, the cast bar covers the health and power bars."] },
        { value = "hidden",   label = L["Not shown"],
          desc = L["No cast bar on this frame (same as turning off Show on the cast bar page)."] },
    } }

-- 沒挑過時的選擇（2026-12-04 使用者定案）：不重疊。用在三個地方——彈窗的預選（Styles.CastbarPreselect）、樣式庫點卡片試穿
-- （Options/StylePicker.lua 的 InitialChoices）、全新設定檔的種子（Styles.Fresh）。
-- ⚠ **不是** ResolveChoices 的 default：那邊沒給 ⇒ nil ＝ 照樣式原本的排法，已經套用過的存檔（styleOpts 沒有 castbar）
--   才不會被改動、不用遷移。這個值只在「玩家這次選樣式」與「第一次安裝」時帶進去
Styles.CASTBAR_DEFAULT = "separate"
function Styles.DefaultChoices() return { castbar = Styles.CASTBAR_DEFAULT } end

-- 全新設定檔的單位表（units ＝ DB.BuildDefaults().units，原地改、回傳同一張）：每個樣式管的單位換成
-- 「經典＋沒挑過時的選擇」那一份，等於第一次安裝就套用過一次（style／styleOpts 照 ApplyMany 寫）。
-- 預設值本身（BuildDefaults）不動：它是每款樣式的底、也是 MergeDefaults 補鍵的來源，動了舊存檔會跟著變
function Styles.Fresh(units)
    local ch = Styles.DefaultChoices()
    local stored = Styles.StoredChoices("classic", Styles.ResolveChoices("classic", ch))
    for _, key in ipairs(Styles.UNITS) do
        local u = units[key] and Styles.Build(key, "classic", ch)
        if u then
            u.style = "classic"
            u.styleOpts = stored and DeepCopy(stored) or nil
            units[key] = u
        end
    end
    return units
end

-- 這個單位能用哪幾個選擇（{ separate, overlap, hidden } ＝ true／false）。沒有施法條的單位（「某某的目標」）三個都不行。
--   overlap：首領不行（首領一直在施法，蓋住框會擋名字，BossFix 才把它放到框下方）；CASTBAR_FIXED 的三款不行（理由見上）
--   separate、hidden：有施法條就行
function Styles.CastbarModes(styleId, unitKey)
    local has = Styles.CASTBAR_OPTION.units[unitKey] == true
    return { separate = has, overlap = has and unitKey ~= "boss" and not Styles.CASTBAR_FIXED[styleId], hidden = has }
end

-- 這個單位實際用哪個選擇：選了而且這個單位能用 ⇒ 那個值；沒選、認不得、這個單位不能用 ⇒ nil（照原本的排法）
function Styles.CastbarChoice(styleId, unitKey, value)
    if value ~= nil and Styles.CastbarModes(styleId, unitKey)[value] then return value end
    return nil
end

-- 施法條原本的樣子（純函式，u ＝ 一張單位設定表）：施法條的矩形跟框的矩形有交集 ⇒ "overlap"，否則 "separate"
function Styles.CastbarNatural(u)
    local cb, f = u and u.elements and u.elements.castbar, u and u.frame
    if type(cb) ~= "table" or type(f) ~= "table" then return nil end
    local x, y, w, h = tonumber(cb.x) or 0, tonumber(cb.y) or 0, tonumber(cb.w) or 0, tonumber(cb.h) or 0
    local fw, fh = tonumber(f.w) or 0, tonumber(f.h) or 0
    return (x < fw and x + w > 0 and y > -fh and y - h < 0) and "overlap" or "separate"
end

-- 這款樣式、這個單位原本的樣子：「重疊」不能選的單位一律算不重疊（不然原本的樣子本身就是一個不能選的選擇）——
--   膠囊／水彩的寵物與隊伍、頭像牌的隊伍，施法條在框裡但只蓋名字行或牌的下緣、不蓋條（使用者設計的「離開血條」那一版）；
--   經典的首領沒有 BossFix，施法條壓在框底、能量條下面，也不蓋條。
-- u 沒給 ⇒ 照這款樣式（不帶選項）建一份
function Styles.CastbarNaturalFor(styleId, unitKey, u)
    if not Styles.CASTBAR_OPTION.units[unitKey] then return nil end
    if not Styles.CastbarModes(styleId, unitKey).overlap then return "separate" end
    return Styles.CastbarNatural(u or Styles.Build(unitKey, styleId))
end

-- 某個選項的某個值，這次套用範圍（unitKeys，沒給 ⇒ 全部單位）能不能用：
--   回傳 any（範圍裡至少一個單位能用 ⇒ 彈窗不反灰）、all（範圍裡用得到這題的單位全部能用）。選項沒有 allow ⇒ 一律能用
function Styles.ChoiceAllowed(styleId, opt, value, unitKeys)
    if not opt.allow then return true, true end
    local any, all = false, true
    for _, key in ipairs(unitKeys or Styles.UNITS) do
        if not opt.units or opt.units[key] then
            if opt.allow(styleId, key, value) then any = true else all = false end
        end
    end
    return any, all
end

-- 彈窗的預選，依序（2026-12-01 使用者定案）：
--   1. 開彈窗的那個單位施法條現在關著 ⇒ 不顯示
--   2. 存過的不重疊／重疊（stored：這次登入挑過的、或這個單位存檔裡套用中的 styleOpts.castbar），這次範圍能用才算
--   3. 不重疊（2026-12-04 使用者定案：能選不重疊就預選不重疊；有施法條的單位一律能選）
--   4. 這一款原本的樣子（Styles.CastbarNaturalFor）
-- 那個單位沒有施法條（「某某的目標」）⇒ 1 與 3 看範圍裡第一個有施法條的單位。預選的值反灰的話 ⇒ 照選項順序第一個能用的
function Styles.CastbarPreselect(styleId, unitKey, unitKeys, stored)
    local key = Styles.CASTBAR_OPTION.units[unitKey] and unitKey or nil
    if not key then
        for _, k in ipairs(unitKeys or Styles.UNITS) do
            if Styles.CASTBAR_OPTION.units[k] then key = k break end
        end
    end
    local function ok(v) return v ~= nil and (Styles.ChoiceAllowed(styleId, Styles.CASTBAR_OPTION, v, unitKeys)) end
    if key then
        local udb = ns.GetUnitDB and ns.GetUnitDB(key)
        local cb = udb and udb.elements and udb.elements.castbar
        if type(cb) == "table" and cb.enabled == false then return "hidden" end
    end
    if (stored == "separate" or stored == "overlap") and ok(stored) then return stored end
    if ok(Styles.CASTBAR_DEFAULT) then return Styles.CASTBAR_DEFAULT end
    local v = key and Styles.CastbarNaturalFor(styleId, key)
    if ok(v) then return v end
    for _, c in ipairs(Styles.CASTBAR_OPTION.choices) do
        if Styles.ChoiceAllowed(styleId, Styles.CASTBAR_OPTION, c.value, unitKeys) then return c.value end
    end
    return nil
end

-- 玩家親手點過施法條那一題時，這個單位的開關要寫成什麼：不顯示 ⇒ false、不重疊／重疊 ⇒ true；
-- 沒選、認不得、這個單位不能用那個選擇（照原本的排法）或沒有施法條 ⇒ nil（不動）。Compose 把它掛成 u.castbarForce
function Styles.CastbarForce(styleId, unitKey, value)
    local mode = Styles.CastbarChoice(styleId, unitKey, value)
    if mode == "hidden" then return false end
    if mode then return true end
    return nil
end

-- 這款樣式套用時的全部選項：樣式自己的（Styles.OPTIONS，排前面）＋ 共用的施法條。
-- 每次給一份新的清單、不快取：選項表在執行期可能換（離線測試會臨時掛假的選項），快取會讀到舊的
function Styles.OptionList(styleId)
    local out = {}
    for _, opt in ipairs(Styles.OPTIONS[styleId] or {}) do out[#out + 1] = opt end
    if KNOWN[styleId] then out[#out + 1] = Styles.CASTBAR_OPTION end
    return out
end

-- 存進 udb.styleOpts 的那幾個（會改長相的、沒有 apply 的；值是 nil 的不存 ⇒ 沒挑施法條、又沒有變體的樣式照舊是 nil；
-- 選項的 noStore 列的值也不存：施法條的「不顯示」，事實是開關本身）。彈窗的 lastChoices 也用這支
function Styles.StoredChoices(styleId, ch)
    local stored
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local v = type(ch) == "table" and ch[opt.key] or nil
        if not opt.apply and v ~= nil and not (opt.noStore and opt.noStore[v]) then
            stored = stored or {}
            stored[opt.key] = v
        end
    end
    return stored
end

-- 這次套用要問哪些（unitKeys 照 units 過濾；沒給 ⇒ 全部）
function Styles.OptionsFor(styleId, unitKeys)
    local out = {}
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local ask = not (opt.units and unitKeys)
        if not ask then
            for _, key in ipairs(unitKeys) do
                if opt.units[key] then ask = true break end
            end
        end
        if ask then out[#out + 1] = opt end
    end
    return out
end

-- 每個選項填上合法的值（沒給、認不得 ⇒ default；沒有 default 的（施法條）⇒ nil）。回傳新表，raw 不動
function Styles.ResolveChoices(styleId, raw)
    local out = {}
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local v = type(raw) == "table" and raw[opt.key] or nil
        local ok = false
        for _, c in ipairs(opt.choices or {}) do
            if c.value == v then ok = true break end
        end
        out[opt.key] = ok and v or opt.default
    end
    return out
end

------------------------------------------------------------
-- 頁籤（tab）
--
-- 名字裝在一塊 HUD 皮的小牌子裡（黑透明底＋1px 自己職業色的邊，文字條目的 box／boxAccent），
-- 掛在血條外側上緣（玩家／寵物／隊伍在左、目標／專注在右），牌子底邊跟血條頂共用 1px。
--   大框 200 × 36：牌子 92 × 16（0..-16）、血條 18（-15..-33）、能量條 4（-32..-36）
--   窄框 120 × 26：牌子 72 × 13、血條 12（-12..-24）、能量條 3（-23..-26）
--   隊伍 160 × 30：牌子 84 × 14、血條 14（-13..-27）、能量條 4（-26..-30）
------------------------------------------------------------
local function TabBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 12 or 15, narrow and 12 or 18, narrow and 3 or 4
    local H = T + HP + MP - 1                      -- 36／26
    local TW = narrow and 72 or 92                 -- 牌子寬
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = narrow and 10 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = 4, y = 0, w = 110, h = HP, size = 10,
                                     justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - TW) or 0, y = 0, w = TW, h = T + 1,
                 size = narrow and 10 or 11, justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true },
        StatusText(unitKey, 0, -T, W, HP, narrow and 10 or 11),
    }
    if not narrow then
        -- 牌子另一側：等級（玩家）／等級與分類（目標）
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and 2 or (W - 2 - 100), y = -1, w = 100, h = T - 1, size = 10,
            justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在兩條上（不蓋牌子）；團標放沒有牌子的那一半
    BigTail(u, unitKey, W, H, { cy = -T, ch = HP + MP - 1, rtx = right and 60 or (W - 80) })
end

local function TabParty(u)
    local els = u.elements
    local W, T, HP, MP, TW = P_W, 13, 14, 4, 84
    local H = T + HP + MP - 1                      -- 30
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = 0, y = 0, w = TW, h = T + 1, size = 10,
                 justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true },
        StatusText("party", 0, -T, W, HP, 10),
    }
    -- 職責 12 見方接在牌子右邊（84 + 3）
    Icon(els, "role", TW + 3, -(T - 12) / 2, 12)
    PartyTail(u, H, { cy = -T, ch = HP + MP - 1 })
end

------------------------------------------------------------
-- 名冊（roster）
--
-- 每個框切成兩欄：外側一格深色名字欄（文字條目的 box，黑邊），內側才是條，像計分板的一列。
-- 玩家／寵物／隊伍的名字欄在左、目標／專注在右。名字欄與條共用 1px。
--   大框 200 × 26：名字欄 72、條欄 129；血條 20、能量條 7（-19..-26）
--   窄框 120 × 18：名字欄 46、條欄 75；血條 15、能量條 4（-14..-18）
--   隊伍 160 × 22：名字欄 58（職責圖示在欄內左端）、條欄 103；血條 17、能量條 6（-16..-22）
------------------------------------------------------------
local function RosterColumns(W, NW, right)
    local bw = W - NW + 1
    if right then return W - NW, 0, bw end       -- 名字欄 x、條 x、條寬
    return 0, NW - 1, bw
end

local function RosterBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, NW = narrow and 120 or 200, narrow and 46 or 72
    local HP, MP = narrow and 15 or 20, narrow and 4 or 7
    local H = HP + MP - 1                          -- 26／18
    local nx, bx, bw = RosterColumns(W, NW, right)
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    -- 數字在遠離名字欄那一端：百分比貼邊、目前血量接在它內側；靠名字欄那一端放等級
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 3 or -3, y = 0, w = bw, h = HP, size = narrow and 10 or 12,
                 justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and 44 or -44, y = 0, w = bw, h = HP, size = 10,
                                     justifyH = far, justifyV = "MIDDLE", color = GRAY_TEXT })
        tinsert(hpTexts, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and -4 or 4, y = 0, w = bw, h = HP, size = 10,
            justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = bx, y = -(HP - 1), w = bw, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = 0, w = NW, h = H, size = narrow and 10 or 11,
                 justifyH = near, justifyV = "MIDDLE", box = true, boxAlpha = 0.82 },
        StatusText(unitKey, bx, 0, bw, HP, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw })
end

local function RosterParty(u)
    local els = u.elements
    local W, NW, HP, MP = P_W, 58, 17, 6
    local H = HP + MP - 1                          -- 22
    local nx, bx, bw = RosterColumns(W, NW, false) -- 0, 57, 103
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = 0, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = bw, h = HP, size = 11,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -(HP - 1), w = bw, h = MP, texts = {} })
    -- 職責 12 見方在名字欄左端 (3, 垂直置中)；名字的字再往右讓 14（boxPadL）
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = 0, w = NW, h = H, size = 10, justifyV = "MIDDLE",
                 box = true, boxAlpha = 0.82, boxPadL = 14 },
        StatusText("party", bx, 0, bw, HP, 10),
    }
    Icon(els, "role", 3, -(H - 12) / 2, 12)
    PartyTail(u, H, { cx = bx, cw = bw })
end

------------------------------------------------------------
-- 面板（panel）
--
-- 整個框是一塊 HUD 皮面板（frame.panel：黑透明底＋1px 自己職業色的邊），名字與數字在面板上半，
-- 兩條細條收在面板裡面留邊。能量條的層級墊到 2（底板在 0，見 ns.ApplyPanel）。
--   大框 200 × 38：內距 5；文字 15（-3..-18）、血條 10（-19..-29）、能量條 5（-28..-33）
--   窄框 120 × 28：內距 4；文字 12（-3..-15）、血條 6（-16..-22）、能量條 3（-21..-24）
--   隊伍 160 × 32：內距 4；文字 13（-3..-16）、血條 8（-17..-25）、能量條 4（-24..-28）
-- 文字那一行的上緣一律離面板頂 3（實機回報：窄框只留 1，字黏在邊框上）、下緣離血條 1；
-- 能量條底離面板底＝內距。
------------------------------------------------------------
local function PanelBars(els, pad, top, W, HP, MP, hpTexts)
    Put(els.hpbar, { x = pad, y = -top, w = W - 2 * pad, h = HP, barAlpha = 1, texts = hpTexts })
    Put(els.mpbar, { x = pad, y = -(top + HP - 1), w = W - 2 * pad, h = MP, texts = {}, level = 2 })
end

local function PanelBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W, H = narrow and 120 or 200, narrow and 28 or 38
    local pad, top = narrow and 4 or 5, narrow and 16 or 19
    local HP, MP = narrow and 6 or 10, narrow and 3 or 5
    local th = narrow and 12 or 15                 -- 文字那一行的高；底邊貼血條頂上 1
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    local bw = W - 2 * pad
    -- 數字掛在血條上方（相對血條 TOPLEFT，y = 行高 + 1）
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = -1, y = th + 1, w = bw, h = th, size = narrow and 10 or 12,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = -40, y = th + 1, w = bw, h = th, size = 10,
                                     justifyH = "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    PanelBars(els, pad, top, W, HP, MP, hpTexts)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = pad + 1, y = -(top - th - 1), w = narrow and (bw - 1 - 40) or 86, h = th,
                 size = narrow and 10 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, -(top - th - 1), W, th, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H)
end

local function PanelParty(u)
    local els = u.elements
    local W, H, pad, top, HP, MP, th = P_W, 32, 4, 17, 8, 4, 13
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    local bw = W - 2 * pad
    PanelBars(els, pad, top, W, HP, MP, {
        TextDef{ pattern = "[perchp]%", x = -1, y = th + 1, w = bw, h = th, size = 11,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在面板左上（內距 4 起）；名字 4 + 12 + 2 = 18 起、寬 98 ⇒ 到 116
    els.texts = {
        TextDef{ pattern = "[name]", x = 18, y = -(top - th - 1), w = 98, h = th, size = 11, justifyV = "MIDDLE" },
        StatusText("party", 0, -(top - th - 1), W, th, 10),
    }
    Icon(els, "role", pad, -(top - th - 1) - (th - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 刻度條（segmented）
--
-- 血條上每 10% 一道刻度線（hpbar.ticks，Elements/Health.lua），其餘同精簡條的排法、血條高一點。
--   大框 200 × 29：血條 24（十格）、能量條 6（-23..-29）
--   窄框 120 × 20：血條 17（四格）、能量條 4（-16..-20）
--   隊伍 160 × 25：血條 20（四格）、能量條 6（-19..-25）
------------------------------------------------------------
local function SegmentedBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W = narrow and 120 or 200
    local HP, MP = narrow and 17 or 24, narrow and 4 or 6
    local H = HP + MP - 1                          -- 29／20
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    local hpTexts = SlimBigHPTexts(W, HP)
    if narrow then hpTexts = { hpTexts[2] } end
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, texts = hpTexts, ticks = narrow and 4 or 10 })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = 3, y = 0, w = narrow and (W - 3 - 42) or 86, h = HP,
                 size = narrow and 11 or 12, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, HP, 12),
    }
    BigTail(u, unitKey, W, H)
end

local function SegmentedParty(u)
    local els = u.elements
    local W, HP, MP = P_W, 20, 6
    local H = HP + MP - 1                          -- 25
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = 0, w = W, h = HP, barAlpha = 1, ticks = 4,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = W, h = HP, size = 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(HP - 1), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = 19, y = 0, w = 95, h = HP, size = 12, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, HP),
    }
    Icon(els, "role", 3, -(HP - 14) / 2, 14)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 刊頭（masthead）
--
-- 名字用大字當主角，血條退成名字底下一道粗底線，百分比裝在一顆職業色邊的小籤裡（血條文字的 box）。
-- 玩家／寵物／隊伍的小籤在右端、目標／專注在左端（鏡像）。
--   大框 200 × 28：名字那一行 21（16 號）、小籤 46 × 16（-2..-18）、血條 5（-21..-26）、能量條 3（-25..-28）
--   窄框 120 × 21：那一行 15（11 號）、小籤 34 × 12、血條 4（-15..-19）、能量條 3（-18..-21）
--   隊伍 160 × 26：那一行 19（13 號）、小籤 40 × 14、血條 5（-19..-24）、能量條 3（-23..-26）
------------------------------------------------------------
-- 小籤：掛在 hpbar.texts（座標相對血條 TOPLEFT；fy＝相對框頂的 y）
local function PctChip(x, fy, T, w, h, size, accent, alpha)
    return TextDef{ pattern = "[perchp]%", x = x, y = fy + T, w = w, h = h, size = size,
                    justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = accent, boxAlpha = alpha,
                    boxPad = 0 }      -- 數字置中、不內縮（實機：內縮 3 之後「100」被截成「1…」）
end

local function MastheadBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local T, HP, MP = narrow and 15 or 21, narrow and 4 or 5, 3
    local H = T + HP + MP - 1                      -- 28／21
    local CW, CH = narrow and 34 or 46, narrow and 12 or 16
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = { PctChip(right and 0 or (W - CW), narrow and -1 or -2, T, CW, CH, narrow and 9 or 12, true) } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    local near = right and "RIGHT" or "LEFT"       -- 名字那一端
    -- 名字：大框寬 86（團標在 90～110）；窄框讓出小籤
    local nameW = narrow and (W - 1 - CW - 3) or 86
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - 1 - nameW) or 1, y = 0, w = nameW, h = T,
                 size = narrow and 11 or 16, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, 0, 0, W, T, narrow and 10 or 12),
    }
    if not narrow then
        -- 名字與小籤之間的小字：玩家是目前血量、目標側是等級與分類；靠小籤那一端對齊、貼那一行的下半
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[curhp]",
            x = right and (CW + 4) or (W - CW - 4 - 62), y = -7, w = 62, h = 13, size = 10,
            justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    BigTail(u, unitKey, W, H)
end

local function MastheadParty(u)
    local els = u.elements
    local W, T, HP, MP, CW = P_W, 19, 5, 3, 40
    local H = T + HP + MP - 1                      -- 26
    Put(u.frame, { w = W, h = H })
    NoPortrait(els)
    Put(els.hpbar, { x = 0, y = -T, w = W, h = HP, barAlpha = 1,
                     texts = { PctChip(W - CW, -2, T, CW, 14, 11, true) } })
    Put(els.mpbar, { x = 0, y = -(T + HP - 1), w = W, h = MP, texts = {} })
    -- 職責 12 見方；名字 14 起、寬 160 - 14 - 40 - 3 = 103
    els.texts = {
        TextDef{ pattern = "[name]", x = 14, y = 0, w = W - 14 - CW - 3, h = T, size = 13, justifyV = "MIDDLE" },
        StatusText("party", 0, 0, W, T, 10),
    }
    Icon(els, "role", 0, -(T - 12) / 2, 12)
    PartyTail(u, H)
end

------------------------------------------------------------
-- 儀表（gauge）
--
-- 整個框是 HUD 皮面板（frame.panel），外側一格方形讀數窗顯示血量百分比（血條文字的 box，數字不帶 %：
-- 窗只有 32 寬、「100%」放不下），旁邊是名字與帶刻度的血條。玩家／隊伍的讀數窗在左、目標在右。
--   大框 200 × 40：讀數窗 32 × 32（內距 4）；條欄 154：名字 14（-4..-18）、血條 10 十格（-20..-30）、能量條 6（-29..-35）
--   窄框 120 × 28：放不下讀數窗 ⇒ 面板的窄框排法＋血條四格
--   隊伍 160 × 34：讀數窗 26 × 26；條欄 122：名字 13、血條 8 四格（-17..-25）、能量條 6（-24..-30）
------------------------------------------------------------
local function GaugeBig(u, unitKey)
    if NARROW[unitKey] then
        PanelBig(u, unitKey)
        u.elements.hpbar.ticks = 4
        return
    end
    local els = u.elements
    local right = TARGET_SIDE[unitKey] == true
    local W, H, pad, RD = 200, 40, 4, 32
    local rx = right and (W - pad - RD) or pad                  -- 讀數窗 x：4／164
    local bx, bw = right and 5 or (pad + RD + 5), 154           -- 條欄：41／5 起、寬 154
    local top, HP, MP = 20, 10, 6
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = -top, w = bw, h = HP, barAlpha = 1, ticks = 10,
                     texts = {
                         TextDef{ pattern = "[perchp]", x = rx - bx, y = top - pad, w = RD, h = RD, size = 13,
                                  justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, boxAlpha = 0.5,
                                  boxPad = 0 },
                     } })
    Put(els.mpbar, { x = bx, y = -(top + HP - 1), w = bw, h = MP, texts = {}, level = 2 })
    -- 名字靠讀數窗那一端、寬 100；另一端的小字（玩家目前血量／目標等級與分類）寬 50
    local near = right and "RIGHT" or "LEFT"
    local far  = right and "LEFT" or "RIGHT"
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (bx + bw - 1 - 100) or (bx + 1), y = -4, w = 100, h = 14,
                 size = 12, justifyH = near, justifyV = "MIDDLE" },
        TextDef{ pattern = right and "[difficulty:level][difficulty:classification]" or "[curhp]",
                 x = right and (bx + 1) or (bx + bw - 1 - 50), y = -4, w = 50, h = 14, size = 10,
                 justifyH = far, justifyV = "MIDDLE", color = GRAY_TEXT },
        StatusText(unitKey, bx, -4, bw, 14, 11),
    }
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw })
end

local function GaugeParty(u)
    local els = u.elements
    local W, H, pad, RD = P_W, 34, 4, 26
    local bx, bw = pad + RD + 4, P_W - (pad + RD + 4) - 4       -- 34、122
    local top, HP, MP = 17, 8, 6
    Put(u.frame, { w = W, h = H, panel = true })
    NoPortrait(els)
    Put(els.hpbar, { x = bx, y = -top, w = bw, h = HP, barAlpha = 1, ticks = 4,
                     texts = {
                         TextDef{ pattern = "[perchp]", x = pad - bx, y = top - pad, w = RD, h = RD, size = 11,
                                  justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, boxAlpha = 0.5,
                                  boxPad = 0 },
                     } })
    Put(els.mpbar, { x = bx, y = -(top + HP - 1), w = bw, h = MP, texts = {}, level = 2 })
    -- 職責 12 見方在條欄左上；名字接在後面
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -3, w = bw - 14 - 2, h = 13, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, -3, bw, 13, 10),
    }
    Icon(els, "role", bx, -3.5, 12)
    PartyTail(u, H, { cx = bx, cw = bw })
end

------------------------------------------------------------
-- 掛牌（plaque）
--
-- 橫幅頭像當底，名字裝在職業色邊的名牌裡、故意凸出頭像的外側上角（玩家／寵物／隊伍左上、目標／專注右上）；
-- 百分比是一顆黑邊小籤，別在頭像另一側的下角、壓著血條的邊。血條四格刻度。
--   大框 200 × 51：頭像 34、血條 14（-33..-47）、能量條 5（-46..-51）；名牌 96 × 16（凸出框頂 7、框側 4）、
--                  小籤 44 × 15（-22..-37，凸出框側 4）
--   窄框 120 × 30：頭像 20、血條 9（-19..-28）、能量條 3（-27..-30）；名牌 70 × 13（凸出 6／3），百分比壓在血條裡
--   隊伍 160 × 37：頭像 24、血條 11（-23..-34）、能量條 4（-33..-37）；名牌 84 × 14、小籤 40 × 14
-- 框上方的減益列往上讓到名牌之上（y = 名牌凸出的高 ＋ 3）。
-- 名牌與小籤是掛在框上的牌子，唱法時要留在施法條**上面**（使用者定案 2026-12-01）：施法條蓋住整片橫幅，
-- 文字一般在它底下（覆蓋層 10／11 < 施法條 12，子框到 16）⇒ 這兩個牌子放 17（同觀察鈕那一階，見 Core/DB.lua）。
-- v32 遷移把已經套用掛牌的存檔一起改（Core/DB.lua）。
------------------------------------------------------------
local PLATE_LEVEL = 17
Styles.PLATE_LEVEL = PLATE_LEVEL
local function PlaqueBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W = narrow and 120 or 200
    local PT, HP, MP = narrow and 20 or 34, narrow and 9 or 14, narrow and 3 or 5
    local H = PT + HP + MP - 2                     -- 51／30
    local NW, NH, up, out = narrow and 70 or 96, narrow and 13 or 16, narrow and 6 or 7, narrow and 3 or 4
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local hpTexts
    if narrow then
        hpTexts = { TextDef{ pattern = "[perchp]%", x = right and 3 or -3, y = 0, w = W, h = HP, size = 9,
                             justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE" } }
    else
        -- 小籤在名牌的對角：玩家右下（x = 200 - 44 + 4 = 160）、目標左下（x = -4）；
        -- 目前血量壓在血條裡、靠名牌那一端
        hpTexts = {
            TextDef{ pattern = "[curhp]", x = right and -4 or 4, y = 0, w = W, h = HP, size = 10,
                     justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE", color = GRAY_TEXT },
            PctChip(right and -out or (W - 44 + out), -22, PT - 1, 44, 15, 12, false, 0.85),
        }
        hpTexts[2].level = PLATE_LEVEL
    end
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, ticks = 4, texts = hpTexts })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = right and (W - NW + out) or -out, y = up, w = NW, h = NH,
                 size = narrow and 10 or 11, justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true,
                 level = PLATE_LEVEL },
        StatusText(unitKey, 0, 0, W, PT, narrow and 10 or 12),
    }
    if not narrow then
        -- 等級（玩家）／等級與分類（目標）：頭像下緣、靠名牌那一側
        tinsert(els.texts, 2, TextDef{
            pattern = right and "[difficulty:level][difficulty:classification]" or "[level]",
            x = right and (W - 4 - 100) or 4, y = -(PT - 14), w = 100, h = 12, size = 10,
            justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    -- 施法條蓋在橫幅上；團標放沒有名牌的那個上角
    BigTail(u, unitKey, W, H, { cy = 0, ch = PT, rtx = right and 4 or (W - 24) })
    -- 框上方的減益列讓開名牌（專注目標的兩排本來就在框下方）
    if unitKey ~= "focus" then Aura(els, "debuffs", { y = up + 3 }) end
    -- 玩家框左上角的狀態與隊長圖示（經典跨在框頂左端）正好是名牌的位置 ⇒ 搬到名牌正上方
    if unitKey == "player" then
        Icon(els, "status", 0, up + 15, 14)
        Icon(els, "leader", 18, up + 13, 12)
    end
end

local function PlaqueParty(u)
    local els = u.elements
    local W, PT, HP, MP = P_W, 24, 11, 4
    local H = PT + HP + MP - 2                     -- 37
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, 0, W, PT)
    local chip = PctChip(W - 40 + 4, -13, PT - 1, 40, 14, 11, false, 0.85)
    chip.level = PLATE_LEVEL
    Put(els.hpbar, { x = 0, y = -(PT - 1), w = W, h = HP, barAlpha = 1, ticks = 4, texts = { chip } })
    Put(els.mpbar, { x = 0, y = -(PT + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = -4, y = 6, w = 84, h = 14, size = 10,
                 justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = true, level = PLATE_LEVEL },
        StatusText("party", 0, 0, W, PT, 10),
    }
    -- 職責 12 見方接在名牌右邊（-4 + 84 + 3 = 83），跟名牌同高
    Icon(els, "role", 83, 5, 12)
    PartyTail(u, H, { cy = 0, ch = PT })
    Aura(els, "debuffs", { y = 6 + 3 })
end

------------------------------------------------------------
-- 頭像方塊（token）
--
-- 每個單位是一張直的牌：名字一行在最上面、方形頭像、血條與能量條貼在頭像底下。
-- （名字不放最下面：玩家框底下掛著魔力小條與資源條，從能量條底邊起算。）
--   大框  56 × 79：名字 13（文字框比牌寬：-20 起、寬 96）、頭像 56（-13..-69）、血條 8（-68..-76）、能量條 4（-75..-79）
--   窄框  40 × 60：名字 12（-20 起、寬 80）、頭像 40（-12..-52）、血條 7（-51..-58）、能量條 3（-57..-60）
--   隊伍  56 × 79：同大框，名字只比牌寬一點（-3 起、寬 62）；四格**橫排**、間隔 8（STYLE_FORCE）
-- 百分比壓在頭像右下角。牌太窄，施法條放不進去 ⇒ 一條比牌寬的細條浮在牌的**上方**、水平置中
-- （同專注目標經典的施法條）；本來在框上方的減益列再往上讓到 y = 20。
-- 首領框不用這個排法（五張牌直排加上各自的施法條太佔位置）⇒ 用徽章的。
-- 「某某的目標」沒有頭像：名字與兩條對齊主框的條（在整張牌的最底下那一段）；
-- 隊伍的目標改貼在每一格正下方（STYLE_ANCHOR）、寬度同牌寬。
------------------------------------------------------------
local TOKEN_CB_W = { big = 140, narrow = 120 }
local function TokenCore(u, unitKey, W, T, HP, MP, nameX, nameW, small)
    local els = u.elements
    local H = T + W + HP + MP - 2
    Put(u.frame, { w = W, h = H })
    DarkPortrait(els, 0, -T, W, W)
    local ph = small and 12 or 14
    Put(els.hpbar, { x = 0, y = -(T + W - 1), w = W, h = HP, barAlpha = 1,
                     texts = {
                         -- 頭像右下角：相對血條 TOPLEFT 往上 ph（+1 讓開共用的那 1px）
                         TextDef{ pattern = "[perchp]%", x = -2, y = ph + 1, w = W, h = ph, size = small and 10 or 12,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = 0, y = -(T + W + HP - 2), w = W, h = MP, texts = {} })
    els.texts = {
        TextDef{ pattern = "[name]", x = nameX, y = 0, w = nameW, h = T, size = small and 10 or 11,
                 justifyH = "CENTER", justifyV = "MIDDLE" },
        StatusText(unitKey, 0, -T, W, W - ph, small and 9 or 10),
    }
    return H
end

local function TokenBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local W, T = narrow and 40 or 56, narrow and 12 or 13
    local H
    if narrow then H = TokenCore(u, unitKey, W, T, 7, 3, -20, 80, true)
    else H = TokenCore(u, unitKey, W, T, 8, 4, -20, 96, false) end
    -- 觀察按鈕／PvP：照 OuterIcons 的左右規則，垂直對齊頭像頂
    BigTail(u, unitKey, W, H, { rtx = 2, inspectY = -T, pvpY = -T })
    -- 施法條：浮在牌上方、水平置中（FocusCastbar：高 14、下緣離框頂 2）
    if els.castbar then
        local cw = narrow and TOKEN_CB_W.narrow or TOKEN_CB_W.big
        FocusCastbar(els.castbar, cw)
        els.castbar.x = -(cw - W) / 2
    end
    -- 框上方的減益列讓到施法條之上（專注目標的兩排本來就在框下方）。
    -- 寵物例外：寵物的目標貼在寵物框上方 22，減益再往上會壓到它 ⇒ 兩排都放框下方（減益在上、增益在下）
    if unitKey == "pet" then
        Aura(els, "debuffs", { y = -(H + 4) })
        Aura(els, "buffs",   { y = -(H + 4) - 19 - 4 })
    elseif unitKey ~= "focus" then
        Aura(els, "debuffs", { y = 20 })
    end
    if not narrow then
        -- 團標收進頭像左上角內側（框頂是名字與施法條）
        Icon(els, "raidtarget", 2, -(T + 2), 16)
    end
end

local function TokenParty(u)
    local els = u.elements
    local W, T = 56, 13
    local H = TokenCore(u, "party", W, T, 8, 4, -3, W + 6, false)
    PartyTail(u, H)
    -- 橫排：一排光環只放得下三顆 18（3 × 18 ＋ 2 ＝ 56），最多兩排
    Aura(els, "debuffs", { x = 0, y = 4, w = 18, h = 18, perRow = 3, maxCount = 6 })
    Aura(els, "buffs",   { x = 0, y = -(H + 4), w = 18, h = 18, perRow = 3, maxCount = 6 })
    -- 施法條（預設關）：頭像最底下那一條 14 高
    if els.castbar then
        RectCastbar(els.castbar, 0, -(T + W - 14), W, 14, true)
        Put(els.castbar.castTarget, { x = -2, y = 0, w = W, h = 10, justifyV = "TOP" })
    end
    -- 小圖示全部收進頭像（左右都是隔壁的牌）：職責左上、隊長右上、團標左下
    Icon(els, "role", 2, -(T + 2), 12)
    Icon(els, "leader", W - 12, -(T + 2), 10)
    Icon(els, "raidtarget", 2, -(T + W - 16), 14)
end

-- 頭像方塊裡隊伍的目標：貼在每一格正下方、寬度同牌寬，只有名字一行與兩條（不照主框那 79 高）
local TOKEN_PT_HOST = {
    frame = { h = 24 },
    elements = { hpbar = { y = -13, h = 8, texts = {} }, mpbar = { y = -20, h = 4 }, texts = {} },
}

------------------------------------------------------------
-- 水墨（splash 潑墨／wash 水墨／zhu 朱墨／stroke 一筆）
--
-- 參考 GW2UI 的「框後面墊一大團墨」：框後面一張毛筆墨跡（frame.ink ＝ 樣式 id，Core/Ink.lua 照條與頭像的
-- 位置算矩形），頭像是圓形 2D 圖＋一圈圓相（Elements/Portrait.lua）。四款的條排法一模一樣，差別只有墨跡。
-- 頭像側：玩家／隊伍在左；目標／專注／首領／寵物在右（INK_RIGHT）。寵物也放右邊：寵物框貼在玩家框左邊，
-- 頭像在右、筆尾往左拖，才不會整條拖進玩家框。墨跡與圓相照頭像側翻轉（ringFlip）。
-- 圓相凸出頭像 R × (outer ÷ inner − 1) ＝ R × (0.9701 ÷ 0.7 − 1) ≈ 0.386R（Core/Media.lua 的 M.INK_ENSO），
-- 條那一欄讓開它再留 3（隊伍留 2）：
--   大框 220 × 46（玩家／目標／首領）：頭像 46（R 23，凸出 8.9 ≈ 9）、條欄 162 ＝ 220 − 46 − 9 − 3
--     名字行 14（-7..-21）、血條 12（-22..-34）、能量條 5（-33..-38，共用 1px）
--     31 ＝ 14 ＋ 1 ＋ 12 ＋ 5 − 1，上下置中 (46 − 31) / 2 ＝ 7.5 取 7
--   窄框 150 × 32（專注／寵物）：頭像 32（R 16，凸出 6.2 ≈ 6）、條欄 109 ＝ 150 − 32 − 6 − 3
--     名字行 12（-4..-16）、血條 9（-17..-26）、能量條 3（-25..-28）；24 ＝ 12 ＋ 1 ＋ 9 ＋ 3 − 1，(32 − 24) / 2 ＝ 4
--   隊伍 160 × 30：頭像 30（R 15，凸出 5.8 ≈ 6）在左、條欄 122 從 38 起（30 ＋ 6 ＋ 2）
--     名字行 12（-2..-14）、血條 10（-15..-25）、能量條 4（-24..-28）；26 ＝ 12 ＋ 1 ＋ 10 ＋ 4 − 1，(30 − 26) / 2 ＝ 2
-- 名字靠頭像那一側；百分比在名字那一行的遠側（掛在血條文字上，y 為正）；大框的目前血量壓在條裡、靠頭像那一側。
-- 墨跡與圓形頭像都不進視覺框體（Core/UnitFrame.lua 的 BodyBounds）：光暈、滑鼠框與選取框只框條。
-- 圓相凸出框頂與框底 ⇒ 框上方的減益列往上讓（大框 y = 10、隊伍 7、首領見 InkBossFix），
-- 目標框底下的增益列往下讓。
------------------------------------------------------------
local INK_OUT_BIG    = 9      -- 23 × 0.386 ＝ 8.87
local INK_OUT_NARROW = 6      -- 16 × 0.386 ＝ 6.17
local INK_OUT_PARTY  = 6      -- 15 × 0.386 ＝ 5.79

-- 頭像 x、條欄 x、條欄寬。gap ＝ 頭像與條欄之間（圓相凸出 ＋ 留白）
local function InkColumns(W, PH, gap, right)
    local bw = W - PH - gap
    if right then return W - PH, 0, bw end
    return 0, PH + gap, bw
end

-- 圓形 2D 頭像＋圓相（深色底一樣套圓形遮罩，沒抓到圖時是一顆深色的圓）。不畫方框
local function InkPortrait(els, x, size, right)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "enso", ringFlip = right, border = false,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function InkBig(u, unitKey, id)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = INK_RIGHT[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    -- 大框：玩家 0,58,162／目標與首領 174,0,162；窄框（專注與寵物，頭像在右）118,0,109
    local px, bx, bw = InkColumns(W, H, (narrow and INK_OUT_NARROW or INK_OUT_BIG) + 3, right)
    local ny, T = narrow and -4 or -7, narrow and 12 or 14     -- 名字那一行的 y 與高
    local HP, MP = narrow and 9 or 12, narrow and 3 or 5
    local hy = ny - T - 1                                      -- 血條頂：名字行底再空 1（-22／-17）
    Put(u.frame, { w = W, h = H, ink = id })
    InkPortrait(els, px, H, right)
    local far  = right and "LEFT" or "RIGHT"                   -- 遠離頭像那一側
    local near = right and "RIGHT" or "LEFT"
    -- 百分比：名字那一行的遠側（相對血條 TOPLEFT 往上 T ＋ 1 ⇒ 15／13），離條邊 1
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and 1 or -1, y = T + 1, w = bw, h = T, size = narrow and 10 or 12,
                 justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量壓在條裡、靠頭像那一側（離條邊 3）。窄框的條只有 9 高，不放
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -3 or 3, y = 0, w = bw, h = HP, size = 10,
                                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = bx, y = hy, w = bw, h = HP, barAlpha = 1, texts = hpTexts })
    -- 能量條疊在血條最下面那 1px 上（-33／-25）；層級墊到 2（墨跡在 0，見 Core/Ink.lua）
    Put(els.mpbar, { x = bx, y = hy - HP + 1, w = bw, h = MP, texts = {}, level = 2 })
    -- 名字靠頭像那一側、離條邊 1；寬讓出遠側的「100%」（12 號約 38 ＋ 留 6 ＝ 44；窄框 10 號約 30 ＋ 4 ＝ 34）
    --   大框：玩家 58 ＋ 1 ＝ 59 起；目標右緣 162 − 1 ＝ 161 ⇒ x ＝ 161 − 118 ＝ 43
    --   窄框（頭像在右）：右緣 109 − 1 ＝ 108 ⇒ x ＝ 108 − 75 ＝ 33
    local nameW = bw - (narrow and 34 or 44)                   -- 118／75
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - 1 - nameW) or (bx + 1), y = ny, w = nameW, h = T,
                 size = narrow and 10 or 12, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, bx, hy, bw, HP, narrow and 10 or 11),
    }
    -- 施法條蓋住名字行＋兩條（不蓋頭像）：高 T ＋ 1 ＋ HP ＋ MP − 1（31／24）。專注走 FocusCastbar（浮在框上方）。
    -- 觀察按鈕（目標）浮在右邊頭像的右上角，同頭像卡：x ＝ 220 − 25 ＋ 5 ⇒ 凸出框外 5
    BigTail(u, unitKey, W, H, { cx = bx, cw = bw, cy = ny, ch = T + HP + MP,
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：BigTail 放在框左邊外側，那裡是寵物框往左拖出去的筆尾 ⇒
        -- 改放頭像左下角內側，15×15：x ＝ 118 ＋ 1、y ＝ -(32 − 15 − 1) ＝ -16
        Icon(els, "happiness", px + 1, -(H - 15 - 1), 15)
    end
    -- 圓相凸出框頂 9：框上方的減益列（玩家／目標）往上讓到 9 ＋ 1 ＝ 10。
    -- 專注的兩排本來就在框下方；首領在 Styles.Build 的 BossFix 之後另外讓（InkBossFix）。
    -- 寵物不動：減益（y ＝ 1、寬 6 × 19 ＋ 5 ＝ 119）到 x 119 為止，圓相（中心 134、外緣半徑 22.2）
    -- 在那裡只高出框頂 0.3；再往上讓會壓到貼在寵物框上方 22 的寵物的目標
    if unitKey == "player" or unitKey == "target" then
        Aura(els, "debuffs", { y = INK_OUT_BIG + 1 })
    end
    -- 目標框底下的增益列（BigTail 放在框底往下 4、寬 199 ⇒ 伸到右邊頭像底下）同理往下讓開圓相：
    -- -(46 ＋ 9 ＋ 1) ＝ -56。玩家的增益在框下那疊之下（-73），碰不到
    if unitKey == "target" then
        Aura(els, "buffs", { y = -(H + INK_OUT_BIG + 1) })
    end
end

local function InkParty(u, id)
    local els = u.elements
    local W, H = P_W, 30
    local px, bx, bw = InkColumns(W, H, INK_OUT_PARTY + 2, false)   -- 0, 38, 122
    local ny, T, HP, MP = -2, 12, 10, 4
    local hy = ny - T - 1                                          -- -15
    Put(u.frame, { w = W, h = H, ink = id })
    InkPortrait(els, px, H, false)
    Put(els.hpbar, { x = bx, y = hy, w = bw, h = HP, barAlpha = 1,
                     texts = {
                         -- 百分比：名字那一行的右端（相對血條往上 13）
                         TextDef{ pattern = "[perchp]%", x = -1, y = T + 1, w = bw, h = T, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = hy - HP + 1, w = bw, h = MP, texts = {}, level = 2 })   -- -24
    -- 職責 12 見方在名字那一行最左 (38, -2)；名字 38 ＋ 14 ＝ 52 起、寬 122 − 14 − 34 ＝ 74 ⇒ 到 126，
    -- 百分比（10 號「100%」約 30 寬）從 159 往左到 129
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = ny, w = bw - 14 - 34, h = T, size = 11, justifyV = "MIDDLE" },
        StatusText("party", bx, hy, bw, HP, 10),
    }
    Icon(els, "role", bx, ny, 12)
    -- 隊長與團標收進頭像的兩個角（同頭像卡）；施法條蓋住名字行＋兩條（高 12 ＋ 10 ＋ 4 ＝ 26）
    PartyTail(u, H, { cx = bx, cw = bw, cy = ny, ch = T + HP + MP, inPortrait = H })
    -- 圓相凸出框頂 6：減益列往上讓到 6 ＋ 1 ＝ 7，格距跟著多 3（PartyTail 的減益在 4）
    Aura(els, "debuffs", { y = INK_OUT_PARTY + 1 })
    u.frame.spacing = u.frame.spacing + (INK_OUT_PARTY + 1 - 4)
end

-- 首領：BossFix 把減益放在框上方 y ＝ 4、格距照那個位置算。圓相凸出框頂 9 ⇒ 減益搬到 10、
-- 格距多 10 − 4 ＝ 6（下一格的減益列跟著往上 6）。施法條在框下方、只到條欄右緣 162，碰不到右端的圓相（165 起）
local function InkBossFix(u)
    Aura(u.elements, "debuffs", { y = INK_OUT_BIG + 1 })
    u.frame.spacing = u.frame.spacing + (INK_OUT_BIG + 1 - 4)
end

------------------------------------------------------------
-- 斜切（slant）
--
-- 「/」平行四邊形的頭像、速度線、名牌、血條、能量條（Core/Shapes.lua 的端蓋遮罩），所有斜邊**平行**：
-- 同一個 K ＝ Shapes.SLANT_K ＝ 0.36，端蓋寬 ＝ K × 高。間距一律用水平距離算——頭像的右緣是一條斜線
--   x_r(y) ＝ PW − K·y      （y：從框頂往下量的距離；PW ＝ 頭像矩形寬 ＝ 可見頂邊的右端）
-- 每一塊的**底左角** ＝ x_r(那一塊的底) ＋ 間距 ⇒ 它的左斜邊跟頭像右緣平行、水平距離處處是那個間距。
-- 下面的區間寫成「y 往下為正」，元件座標是負的。
--   大框 220 × 46（玩家／目標／首領）：頭像矩形寬 58（可見頂邊 16.56..58、底邊 0..41.44：58 − K·46 ＝ 41.44）
--     速度線（frame.decor，跟血條同色）y 12..46，左斜邊 ＝ x_r ＋ 4、水平寬 3 ⇒ 矩形 x 45.44、寬 3 ＋ K·34 ＝ 15.24
--     名牌（名字的底板，boxStyle slant）y 3..18，底左角 x_r(18) ＋ 11 ＝ 62.52、寬 118
--     血條 y 21..36，底左角 x_r(36) ＋ 11 ＝ 56.04 取 56、寬 164（到框右緣）
--     能量條 y 38..43（跟血條空 2），底左角 x_r(43) ＋ 11 ＝ 53.52、寬 140
--   窄框 150 × 32（專注／寵物）：頭像 26 ＋ K·32 ＝ 37.52（x_r(y) ＝ 37.52 − K·y）；速度線 y 6..32、左斜邊 x_r ＋ 3、寬 2；
--     血條 y 4..18、能量條 y 20..24（間距 9）；沒有名牌：名字與百分比壓在血條裡
--   隊伍 160 × 30：頭像 24 ＋ K·30 ＝ 34.8；速度線 y 6..30；血條 y 4..17、能量條 y 19..23（間距 9）；職責＋名字＋百分比壓在血條裡
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：所有矩形 x' ＝ W − x − w、形狀鏡像成「\」
-- （shapeFlip），文字對齊左右互換（near／far，同水墨）。
-- 斜切頭像與速度線都不進視覺框體（Core/UnitFrame.lua 的 BodyBounds）：光暈、滑鼠框只框兩條。
-- 每一塊都在框矩形內 ⇒ 光環列、格距、錨定都不用讓。
-- 團標：名字在條上方那一行（名牌）⇒ 不放條欄正中（會壓到名牌，技能 miliui-uf-style-workflow 的 2.7），
-- 改跨在頭像可見頂邊的正中（目標側同理，在觀察鈕左邊、碰不到）。
------------------------------------------------------------
local function SlantPortrait(els, x, w, h, flip)
    if els.portrait then
        -- 外框＝斜切的襯底（Elements/Portrait.lua：border ＝ true 才畫），不畫方框；一律 2D（PlayerModel 不能加遮罩）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = w, h = h, mode = "2d",
                            shape = "slant", shapeFlip = flip, ring = "none", border = true,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function SlantBig(u, unitKey)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local PW = narrow and (26 + K * H) or 58                    -- 37.52／58
    local function XR(y) return PW - K * y end                  -- 頭像右緣在往下 y 那一列的 x
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local gap = narrow and 9 or 11                              -- 頭像右緣 → 條／名牌的底左角
    Put(u.frame, { w = W, h = H })
    SlantPortrait(els, X(0, PW), PW, H, right)

    -- 速度線：y 12..46（窄框 6..32）、左斜邊 x_r ＋ 4（窄框 3）、水平寬 3（窄框 2）
    --   矩形 x ＝ x_r(框底) ＋ 4 ＝ 45.44（窄框 26 ＋ 3 ＝ 29）、寬 ＝ 3 ＋ K·34 ＝ 15.24（窄框 2 ＋ K·26 ＝ 11.36）
    -- 層級 3：在驅散光暈（2）之上——速度線的左半落在條外面那一圈光暈裡，同層的話前後不保證；
    -- 頭像也在 3，但兩者水平隔 4、不重疊（2026-12-01 驗收時從 2 提上來）
    local dTop, dw0 = narrow and 6 or 12, narrow and 2 or 3
    local dH = H - dTop
    local dx = XR(H) + (narrow and 3 or 4)
    local dw = dw0 + K * dH
    u.frame.decor = { { x = X(dx, dw), y = -dTop, w = dw, h = dH, shape = "slant", flip = right,
                        color = "unit", level = 3 } }

    -- 兩條：底左角 x_r(條底) ＋ gap。血條寬到框右緣（56.04 取 56 ⇒ 164；窄框 40.04 取 40 ⇒ 110）
    local hTop, HP = narrow and 4 or 21, narrow and 14 or 15
    local hx = math.floor(XR(hTop + HP) + gap)
    local bw = W - hx
    local mTop, MP = narrow and 20 or 38, narrow and 4 or 5
    local mx = XR(mTop + MP) + gap                              -- 53.52／37.88
    local mw = narrow and 100 or 140
    -- 字離斜邊：端蓋寬 ＋ 4（大框 K·15 ＋ 4 ＝ 9.4、窄框 K·14 ＋ 4 ＝ 9.04）；遠端（斜邊在下半）讓 端蓋寬 ＋ 2
    local pad, padFar = K * HP + 4, K * HP + 2
    local hpTexts
    if narrow then
        hpTexts = {
            TextDef{ pattern = "[perchp]%", x = right and padFar or -padFar, y = 0, w = bw, h = HP, size = 10,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    else
        hpTexts = {
            -- 目前血量在條裡、靠頭像那一側
            TextDef{ pattern = "[curhp]", x = right and -pad or pad, y = 0, w = bw, h = HP, size = 10,
                     justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT },
            -- 百分比在名牌那一行的遠端：相對血條頂往上 20、高 20（框 y 1..21），離框邊 2
            TextDef{ pattern = "[perchp]%", x = right and 2 or -2, y = 20, w = bw, h = 20, size = 17,
                     justifyH = far, justifyV = "MIDDLE" },
        }
    end
    Put(els.hpbar, { x = X(hx, bw), y = -hTop, w = bw, h = HP, barAlpha = 1,
                     shape = "slant", shapeFlip = right, texts = hpTexts })
    -- 能量條層級墊到 2（同水墨；它底下的襯底子框在 1，Core/Shapes.lua 的 ApplyBar）
    Put(els.mpbar, { x = X(mx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     shape = "slant", shapeFlip = right })

    if narrow then
        -- 名字壓在血條裡、靠頭像那一側；寬讓出遠端的「100%」（10 號約 26 ＋ 遠端內距 ＋ 留 3 ⇒ 36）
        local nameW = bw - pad - 36
        local bx = X(hx, bw)
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = right and (bx + bw - pad - nameW) or (bx + pad), y = -hTop,
                     w = nameW, h = HP, size = 10.5, justifyH = near, justifyV = "MIDDLE" },
            StatusText(unitKey, bx, -hTop, bw, HP, 10),
        }
    else
        -- 名牌：y 3..18、底左角 x_r(18) ＋ 11 ＝ 62.52、寬 110（右端頂 172.52）。遠端的百分比 17 號：
        -- 滿血「100%」約 41 寬、左緣約 220 − 2 − 41 ＝ 177 ⇒ 跟名牌留 4.5（驗收時從 118／18 號改小：滿血會疊 3～6）
        -- 字的內距（Elements/Texts.lua）：斜條那一側 ＝ 3 ＋ boxPadL 3 ＋ 端蓋寬 K·15 ＝ K·15 ＋ 6
        local nx, nw = XR(18) + gap, 110
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(nx, nw), y = -3, w = nw, h = 15, size = 12,
                     justifyH = near, justifyV = "MIDDLE",
                     box = true, boxAccent = true, boxStyle = "slant", boxFlip = right, boxPadL = 3 },
            StatusText(unitKey, X(hx, bw), -hTop, bw, HP, 11),
        }
    end

    -- 施法條：大框蓋住名牌＋兩條（y 3..43、x 56..220），窄框（寵物）蓋住兩條（4..24）；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）。
    -- 團標跨在頭像可見頂邊（K·H..PW ＝ 16.56..58）的正中：(16.56 ＋ 58) ÷ 2 − 10 ＝ 27.28（目標 172.72，觀察鈕從 200 起）
    local cy, ch = narrow and -hTop or -3, narrow and (mTop + MP - hTop) or 40
    BigTail(u, unitKey, W, H, { cx = X(hx, bw), cw = bw, cy = cy, ch = ch,
                                rtx = X((K * H + PW) / 2 - 10, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

local function SlantParty(u)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local W, H = P_W, 30
    local PW = 24 + K * H                                       -- 34.8
    local function XR(y) return PW - K * y end
    Put(u.frame, { w = W, h = H })
    SlantPortrait(els, 0, PW, H, false)
    -- 速度線 y 6..30、矩形 x ＝ x_r(30) ＋ 3 ＝ 27、寬 2 ＋ K·24 ＝ 10.64
    local dTop = 6
    local dH = H - dTop
    local dw = 2 + K * dH
    u.frame.decor = { { x = XR(H) + 3, y = -dTop, w = dw, h = dH, shape = "slant", flip = false,
                        color = "unit", level = 3 } }
    -- 血條 y 4..17：x_r(17) ＋ 9 ＝ 37.68、寬 122（到 159.68）；能量條 y 19..23：x_r(23) ＋ 9 ＝ 35.52、寬 112
    local hTop, HP = 4, 13
    local hx, bw = XR(hTop + HP) + 9, 122
    local mTop, MP = 19, 4
    local mx, mw = XR(mTop + MP) + 9, 112
    local padFar = K * HP + 2
    Put(els.hpbar, { x = hx, y = -hTop, w = bw, h = HP, barAlpha = 1, shape = "slant", shapeFlip = false,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -padFar, y = 0, w = bw, h = HP, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "slant", shapeFlip = false })
    -- 職責 12 見方在血條裡最左：讓開斜邊（血條頂的左端在 hx ＋ K·13 ＝ 42.36）再留 1 ⇒ 43.36，垂直置中 4 ＋ 0.5；
    -- 名字接在後面（＋ 14），寬讓出遠端的「100%」（36）
    local rx = hx + K * HP + 1
    local nx = rx + 14
    els.texts = {
        TextDef{ pattern = "[name]", x = nx, y = -hTop, w = bw - (nx - hx) - 36, h = HP, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, bw, HP, 10),
    }
    Icon(els, "role", rx, -(hTop + (HP - 12) / 2), 12)
    -- 隊長與團標收進頭像的兩個角（同水墨）；施法條蓋住兩條（4..23）
    PartyTail(u, H, { cx = hx, cw = bw, cy = -hTop, ch = mTop + MP - hTop, inPortrait = H })
    -- inPortrait 是照方形頭像擺的，斜切頭像的左上與右下是切掉的三角 ⇒ 兩個圖示改放進可見的平行四邊形裡：
    --   左斜邊 x_l(y) ＝ K(30 − y)、右斜邊 x_r(y) ＝ 24 ＋ K(30 − y)（y 往下為正）
    --   隊長 10 見方 y 1..11：左緣要 ≥ x_l(1) ＝ 10.44 ⇒ x 12（右緣 22 ＜ x_r(11) ＝ 30.84）
    --   團標 14 見方 y 15..29：x ≥ x_l(15) ＝ 5.4、x ＋ 14 ≤ x_r(29) ＝ 24.36 ⇒ x 8
    Icon(els, "leader", 12, -1, 10)
    Icon(els, "raidtarget", 8, -15, 14)
end

------------------------------------------------------------
-- 膠囊（pill）
--
-- 圓頭像（2D、白圈、柔和陰影）在左，膠囊血條緊接在白圈外面，能量條是底下一條細膠囊、跟血條左緣對齊。
-- ⚠ 血條**不伸進頭像底下**（2026-12-01 實機回饋：原本從 x 28 起、前 9% 的填充藏在頭像後面，殘血時看起來是空的；
--   滑鼠框照血條範圍畫，還會從頭像上劃過去）。條的左緣 ＝ 頭像 ＋ 白圈 ＋ 2（滑鼠框／光暈的粗細往外長，要留縫）。
-- 頭像側同斜切：玩家／寵物／隊伍在左、目標／專注／首領在右（TARGET_SIDE；圓形左右對稱，形狀不用鏡像）。
--   大框 220 × 46：頭像 46；血條 x 50（46 ＋ 白圈 2 ＋ 2）y 21..35、寬 170 到框右緣；
--     能量條 x 50 y 38..42、寬 150；名字 x 52 y 2..19（13 號），寬到 216（目標側靠右對齊到 168）
--   窄框 150 × 32：頭像 32；名字 x 38 y 0..12；血條 x 36（32 ＋ 1.5 ＋ 2 ＝ 35.5 取 36）y 14..25、寬 114；能量條 x 36 y 27..30、寬 100
--   隊伍 160 × 32：同窄框、寬 160（血條 124、能量條 110）；職責 12 見方放名字前面
-- 百分比在血條裡的遠端、目前血量（大框）在近端，兩個都讓開圓頭（x ＝ 條高 ÷ 2 ＝ 半徑，目前血量再 ＋ 1）。
-- 白圈外擴 2（窄框 1.5）凸出框頂框底：增益列在框下方 4 起，碰不到。
-- 圓形頭像不進視覺框體（光暈只框兩條）。團標：名字那一行在條上方 ⇒ 不放條欄正中，改跨在頭像右上
-- （x ＝ 46 − 18 ＝ 28 ⇒ 28..48，跟施法條的左緣 50 留 2；目標側 172..192，施法條到 170、觀察鈕從 200 起）。
-- 施法條（2026-12-01 使用者指定，Styles.RoundCastbar）：兩端圓頭，浮在名字那一行**上方**、跟條那一欄等寬，不蓋血條：
--   大框：x 50..220（目標側 0..170，左端再讓開左上角的隊長／狀態圖示 ⇒ 23..170，Styles.ClearCorners）、高 13、下緣離框頂 3 ⇒ y ＝ 3 ＋ 13 ＝ 16
--     （頭像白圈凸出框頂 2，但白圈右緣 46 ＋ 2 ＝ 48 ＜ 50，水平上就讓開了）
--     ⇒ 框上方的減益列讓到施法條之上：y ＝ 16 ＋ 4 ＝ 20；目標的左緣本來就 ＝ 施法條左緣 0
--   專注：x 0..114、高 11、下緣離框頂 2 ⇒ y 13（取代 FocusCastbar 的整框寬細條；專注的光環都在框下方）
--   寵物：上方是寵物的目標 ⇒ 只蓋名字那一行（x 36..150、y 0..12），血條照樣看得到
--   隊伍：上方是減益列 ⇒ 只蓋名字那一行、讓開最前面的職責圖示（x 52..160、y 0..12）
--   首領：BossFix 搬到框下方（形狀與圓形圖示照留）
-- 施法條帶柔和陰影（同血條）；只蓋名字行的那兩種不帶：陰影往下拖 8，會壓暗底下的血條。
------------------------------------------------------------
local function PillPortrait(els, x, size, ringW)
    if els.portrait then
        -- 層級 3（同其他樣式）：條不伸進頭像底下，不必壓在血條上；白圈與陰影畫在頭像自己的框上（Elements/Portrait.lua）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "white", ringWidth = ringW, shadow = "soft", border = false,
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 }, level = 3 })
    end
end

local function PillBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    Put(u.frame, { w = W, h = H })
    PillPortrait(els, X(0, H), H, narrow and 1.5 or 2)
    local hx, hTop, HP = narrow and 36 or 50, narrow and 14 or 21, narrow and 11 or 14
    local bw = W - hx                                           -- 170／114
    local mx, mTop, MP, mw = narrow and 36 or 50, narrow and 27 or 38, narrow and 3 or 4, narrow and 100 or 150
    local nx, nTop, NH = mx + 2, narrow and 0 or 2, narrow and 12 or 17     -- 名字 52／38
    local nameW = W - nx - (narrow and 2 or 4)                  -- 164（到 216）／110
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and HP / 2 or -HP / 2, y = 0, w = bw, h = HP,
                 size = narrow and 9.5 or 11, justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -(HP / 2 + 1) or (HP / 2 + 1), y = 0, w = bw, h = HP,
                                     size = 9.5, justifyH = near, justifyV = "MIDDLE", color = GRAY_TEXT })
    end
    Put(els.hpbar, { x = X(hx, bw), y = -hTop, w = bw, h = HP, barAlpha = 1,
                     shape = "pill", shadow = "soft", texts = hpTexts })
    -- 能量條層級墊到 2（它底下的襯底子框在 1，Core/Shapes.lua 的 ApplyBar）
    Put(els.mpbar, { x = X(mx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill" })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(nx, nameW), y = -nTop, w = nameW, h = NH,
                 size = narrow and 10.5 or 13, justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(hx, bw), -hTop, bw, HP, narrow and 10 or 11),
    }
    BigTail(u, unitKey, W, H, { cx = X(mx, W - mx), cw = W - mx, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(H - 18, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 施法條：兩端圓頭、名字那一行上方（寵物只蓋名字行），數字見上面檔頭
    if els.castbar then
        if unitKey == "pet" then
            Styles.RoundCastbar(els.castbar, X(hx, bw), -nTop, bw, NH, right, true)
        else
            -- 跨在框頂角落的隊長／狀態圖示：條的那一端往內縮（Styles.ClearCorners；目標的條原本從 0 起、疊在它們上面 ⇒ 23..170）。
            -- 圓頭的 1px 襯底左右外擴 1（Media.BorderInset，版面單位當 1）；柔和陰影是淡的，不算
            local ch, cg = narrow and 11 or 13, narrow and 2 or 3
            local x1, x2 = Styles.ClearCorners(els, X(hx, bw), X(hx, bw) + bw, cg - 1, cg + ch + 1, 1, 0)
            Styles.RoundCastbar(els.castbar, x1, cg + ch, x2 - x1, ch, right, narrow)
            els.castbar.shadow = "soft"
        end
    end
    if not narrow then
        Aura(els, "debuffs", { y = 3 + 13 + 4 })
    end
end

local function PillParty(u)
    local els = u.elements
    local W, H = P_W, 32
    PillPortrait(els, 0, H, 1.5)
    local hx, hTop, HP = 36, 14, 11                             -- 32 ＋ 白圈 1.5 ＋ 2 ＝ 35.5 取 36（同窄框，不伸進頭像）
    local bw = W - hx                                           -- 124
    local mx, mTop, MP, mw = 36, 27, 3, 110
    Put(u.frame, { w = W, h = H })
    Put(els.hpbar, { x = hx, y = -hTop, w = bw, h = HP, barAlpha = 1, shape = "pill", shadow = "soft",
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = -HP / 2, y = 0, w = bw, h = HP, size = 9.5,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill" })
    -- 職責 12 見方在名字那一行最前面 (38, 0)；名字 38 ＋ 14 ＝ 52 起、寬到 158
    els.texts = {
        TextDef{ pattern = "[name]", x = mx + 16, y = 0, w = W - (mx + 16) - 2, h = 12, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, bw, HP, 10),
    }
    Icon(els, "role", mx + 2, 0, 12)
    -- 隊長與團標收進頭像的兩個角
    PartyTail(u, H, { cx = mx, cw = W - mx, cy = 0, ch = mTop + MP, inPortrait = H })
    -- 施法條：兩端圓頭、只蓋名字那一行（框上方是減益列），讓開職責圖示 ⇒ x 52..160、y 0..12
    if els.castbar then
        Styles.RoundCastbar(els.castbar, mx + 16, 0, W - (mx + 16), 12, false, true)
    end
end

-- 顏色表每次給新的一份：樣式建出來的表會整張寫進存檔，共用常數的話玩家在設定頁改色會改到常數本身
local function Col(c) return { r = c.r, g = c.g, b = c.b, a = c.a or 1 } end

------------------------------------------------------------
-- 像素（pixel）
--
-- 整個框是一塊像素面板（frame.panel ＋ panelStyle "pixel"，Core/Shapes.lua 的 PixelFrame：純色拼的缺角黑框、
-- 深紫內填（alpha 0.92）、上左亮下右暗的斜面，粗細 panelPixel），頭像外面同一款像素框（ring "pixel"，外擴 ringWidth ＝ 面板的 p），
-- 血條與能量條切成一格一格（shape "segments"，一張 REPEAT 遮罩，格距透出面板），大框血條前面一顆像素愛心（frame.decor，tex heart）。
-- 頭像是方形 ⇒ 照單位預設的 3D／2D（不強制 2D）。像素化頭像做不到（2D 頭像是引擎畫的，執行期不能降解析度），不做。
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：矩形 x' ＝ W − x − w，文字對齊左右互換（near／far）。
-- 下面的區間寫成「y 往下為正」，元件座標是負的。
--   大框 220 × 48（p 2）：頭像 x 6..42 y 6..42（像素框外擴到 4..44：面板的黑框 0..2、斜面 2..4，頭像框從斜面內緣起、不重疊；
--     2026-12-01 實機：原本頭像在 4..44、框外擴到 2..46 壓在面板斜面上，缺角露出面板的亮線）
--     名字行 y 5..18（離面板頂 5 − 2 ＝ 3）x 50 起；百分比在名字行的遠端、右緣 214 ＝ 血條右緣，金黃
--     愛心 x 50..59 y 23..31（9 × 8 ＝ shape-heart.png 連透明邊 9 × 8 格），中線 27 ＝ 血條中線 (22 ＋ 32) ÷ 2
--     血條 x 61..214 y 22..32（10 格）、能量條 x 61..214 y 35..40（10 格）；能量條底離面板黑框內緣 46 − 40 ＝ 6
--     分格節距 153 ÷ (10 − 1/8) ＝ 15.49、格距 1.94（Core/Shapes.lua 的 SegPitch）。目前血量不放（格子裡放不下）
--   窄框 150 × 32（p 1.5）：頭像 x 4.5..27.5 y 4.5..27.5（3p 起、邊長 H − 6p，同大框的道理）；名字行 y 3..14 x 33 起；血條 x 33..144 y 17..24（8 格）、
--     能量條 y 26..29（8 格）；沒有愛心。節距 111 ÷ 7.875 ＝ 14.1
--   隊伍 160 × 32：同窄框、條寬 121（33..154）；職責 12 見方在名字前面
-- 名字寬讓出遠端的「100%」：大框 11 號約 38 ＋ 留 6 ＝ 44、窄框 9.5 號約 28 ＋ 留 6 ＝ 34（同水墨）。
-- 面板 ⇒ 視覺框體收整個框架矩形（Core/UnitFrame.lua 的 BodyBounds，同面板樣式）；每一塊都在框裡 ⇒ 光環列、格距、錨定都不用讓。
-- 層級：面板 0 ＜ 血條、能量條 2 ＜ 頭像 3（像素框 4）、愛心 3。血條拿掉獨立底色框（bgLevel）：底色框跟填充同層 2 的話
--   前後不保證、會蓋掉填充（Elements/Health.lua 的說明）⇒ 底色放回 clip 裡。
-- 團標：名字行在條上方 ⇒ 不放條欄正中（會壓到名字，技能 miliui-uf-style-workflow 的 2.7），改跨在頭像右上角（同膠囊）：
--   x ＝ 4 ＋ 40 − 15 ＝ 29 ⇒ 29..49，名字從 50 起（目標側 171..191，名字到 170、觀察鈕從 200 起）。
------------------------------------------------------------
local PIXEL_PCT   = { r = 1, g = 0.87, b = 0.35, a = 1 }      -- 百分比的金黃
local PIXEL_HEART = { r = 0.92, g = 0.2, b = 0.24, a = 1 }
local PIXEL_ALPHA = 0.92

-- 方形頭像、黑底、像素框外擴 p；不畫 1px 邊（外框就是像素框）。mode 不動（照單位預設）。
-- 層級明寫 3：首領框預設的頭像在 0，跟面板同層的話前後不保證（面板會蓋掉頭像）
local function PixelPortrait(els, x, y, size, p)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = y, w = size, h = size, shape = "square", level = 3,
                            ring = "pixel", ringWidth = p, border = false, bg = { r = 0, g = 0, b = 0, a = 1 },
                            -- 圖往內縮一格（p）：像素框外擴 p 是黑框、往內一格是斜面亮線（Shapes.PixelFrame），
                            -- 不縮的話亮線落在頭像圖上被蓋掉（3D 模型會畫在同框的貼圖上面；2026-12-01 實機回報上、左兩條不見）
                            inset = p })
    end
end

-- 兩條（分格、層級 2）＋百分比（名字行的遠端，掛在血條文字上、y 為正）。bx／bw ＝ 條的 x 與寬（已鏡像）
local function PixelBars(els, bx, bw, hTop, HP, mTop, MP, segs, ny, T, size, far)
    Put(els.hpbar, { x = bx, y = -hTop, w = bw, h = HP, barAlpha = 1, level = 2, shape = "segments", segments = segs,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = 0, y = hTop - ny, w = bw, h = T, size = size,
                                  justifyH = far, justifyV = "MIDDLE", color = Col(PIXEL_PCT) },
                     } })
    -- 拿掉獨立底色框要寫 false、不能寫 nil：預設值的血條帶 bgLevel 2，存檔載入時 MergeDefaults 只補 nil 的鍵 ⇒
    -- 寫 nil 的話 /reload 之後 2 又被補回來，底色框跟填充同層 2、前後不保證（2026-12-01 實機：隊伍框血條整條看不到填充）。
    -- 讀的地方都是 `if edb.bgLevel` 或 tonumber，false 等於沒設
    els.hpbar.bgLevel = false
    Put(els.mpbar, { x = bx, y = -mTop, w = bw, h = MP, texts = {}, level = 2, shape = "segments", segments = segs })
end

local function PixelBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H, p = narrow and 150 or 220, narrow and 32 or 48, narrow and 1.5 or 2
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    -- 頭像的 x（＝ y）與邊長：面板黑框 p ＋ 斜面 p ＋ 頭像自己的像素框 p ⇒ 3p 起；上下各讓 3p ⇒ 邊長 H − 6p（36／23）
    local PX, PS = 3 * p, H - 6 * p
    local bx, bw = narrow and 33 or 61, narrow and 111 or 153      -- 兩條：右緣 144／214
    local nx = narrow and 33 or 50                                 -- 名字行的左緣（大框對齊愛心那一欄）
    local ny, T = narrow and 3 or 5, narrow and 11 or 13           -- 名字行的 y 與高
    local hTop, HP = narrow and 17 or 22, narrow and 7 or 10
    local mTop, MP = narrow and 26 or 35, narrow and 3 or 5
    local size = narrow and 9.5 or 11
    local nw = bx + bw - (narrow and 34 or 44) - nx                -- 名字寬：120／77
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "pixel", panelPixel = p, panelAlpha = PIXEL_ALPHA })
    PixelPortrait(els, X(PX, PS), -PX, PS, p)
    PixelBars(els, X(bx, bw), bw, hTop, HP, mTop, MP, narrow and 8 or 10, ny, T, size, far)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(nx, nw), y = -ny, w = nw, h = T, size = size,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(bx, bw), -hTop, bw, HP, narrow and 9 or 10),
    }
    if not narrow then
        -- 愛心：x 50..59 y 23..31，跟血條（61 起）空 2
        u.frame.decor = { { x = X(50, 9), y = -23, w = 9, h = 8, tex = "heart", color = Col(PIXEL_HEART), level = 3 } }
    end
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 50..214 y 4..42（計畫給的 cx 50、cw 164、cy 4、ch 38）；
    -- 窄框（寵物）x 33..144 y 3..29（名字行頂到能量條底）。專注走 FocusCastbar（浮在框上方）。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）
    local cy, ch = narrow and ny or 2 * p, narrow and (mTop + MP - ny) or 38     -- 大框照面板內緣（黑框＋斜面 ＝ 2p ＝ 4）、不跟頭像
    BigTail(u, unitKey, W, H, { cx = X(nx, bx + bw - nx), cw = bx + bw - nx, cy = -cy, ch = ch,
                                rtx = X(PX + PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

local function PixelParty(u)
    local els = u.elements
    local W, H, p = P_W, 32, 1.5
    local PX, PS = 3 * p, H - 6 * p                                 -- 4.5、23（同 PixelBig）
    local bx, bw = 33, 121                                         -- 右緣 154
    local ny, T, hTop, HP, mTop, MP = 3, 11, 17, 7, 26, 3
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "pixel", panelPixel = p, panelAlpha = PIXEL_ALPHA })
    PixelPortrait(els, PX, -PX, PS, p)
    PixelBars(els, bx, bw, hTop, HP, mTop, MP, 8, ny, T, 9.5, "RIGHT")
    -- 職責 12 見方在名字行最前面 (33, 2.5..14.5)；名字 33 ＋ 14 ＝ 47 起、寬 154 − 34 − 47 ＝ 73
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -ny, w = bx + bw - 34 - (bx + 14), h = T, size = 9.5,
                 justifyV = "MIDDLE" },
        StatusText("party", bx, -hTop, bw, HP, 9),
    }
    Icon(els, "role", bx, -(ny + (T - 12) / 2), 12)
    -- 施法條蓋住名字行＋兩條（3..29）；團標收進頭像右下角內側（inPortrait 照頭像右下角 4 ＋ 24 ＝ 28 擺：13..27）
    PartyTail(u, H, { cx = bx, cw = bw, cy = -ny, ch = mTop + MP - ny, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；像素的頭像在 (4.5, 4.5) ⇒ 挪進頭像左上角內側 (5.5, 5.5)
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

------------------------------------------------------------
-- 新粗獷（brutal）
--
-- 平面色塊＋黑色粗框＋往右下的黑色硬陰影（Core/Shapes.lua：條與頭像的 outline／shadow "hard"，文字底板的 boxStyle
-- "brutal"／"brutalDark"）。頭像是黃底方塊、模型往內縮（inset）露出一圈黃，可以 3D。名字裝在白底黑字的名牌裡，
-- 大框的百分比是一顆黑底白字的牌子。硬陰影一律往右下（光源在左上），鏡像的框也一樣。
-- 頭像側同像素：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）。區間寫成「y 往下為正」。
--   大框 220 × 46：頭像 x 0..44 y 0..44（黃底、內縮 3、外框 1.6、陰影 4）
--     名牌 x 53..157 y 0..17（12 號黑字、flags ""）；百分比牌 x 174..216 y 0..17（12 號白字、置中）
--     血條 x 53..216 y 22..36（外框 1.6、陰影 3），目前血量在條裡 x 5、9.5 號
--     能量條 x 53..186 y 39..44（外框 1.2、陰影 2，層級 2）
--   窄框 150 × 32：頭像 30（內縮 2、外框 1.2、陰影 3）；名牌 x 38 y 0..13、9.5 號；百分比（一般文字、描邊）在名牌那一行的
--     遠端、右緣 144、10 號；血條 x 38..144 y 17..27（外框 1.2、陰影 2）；能量條 x 38..128 y 29..32（外框 1、陰影 1.5）
--   隊伍 160 × 34：同窄框、寬 160（血條 116、能量條 100）；職責 12 見方放名牌右邊（左邊會撞頭像）
-- 凸出框外的東西（外輪廓 ＝ 元件每邊外擴外框，陰影 ＝ 外輪廓往右下偏）：
--   大框頭像底 44 ＋ 1.6 ＋ 4 ＝ 49.6、右緣 ＋5.6；能量條底 44 ＋ 1.2 ＋ 2 ＝ 47.2；名牌與頭像的外框凸出框頂 1.5／1.6
--   ⇒ 目標框底下的增益列往下讓 2（−(H ＋ 6) ＝ −52，跟頭像影子留 2.4）；框上方的減益列（y 4）不用讓；
--     「某某的目標」往外推（SHAPE_ANCHOR.brutal）
--   窄框頭像底 30 ＋ 1.2 ＋ 3 ＝ 34.2、能量條底 32 ＋ 1 ＋ 1.5 ＝ 34.5（凸出框底 2.5）、名牌外框凸出框頂 1.5
--   ⇒ 專注框底下的兩排光環往下讓 3、寵物框上方的減益往上讓 2
-- 血條的硬陰影往下 3 會伸到能量條頂上（36 ＋ 1.6 ＋ 3 ＝ 40.6 ＞ 能量條外框頂 37.8）⇒ 要墊在能量條底下：
--   血條帶 bgLevel 2 ⇒ 襯底子框在 1（Core/Shapes.lua 的 ApplyBar：最底層 − 1）＜ 能量條 2。
--   不帶的話專注（血條 5）與首領（4）的襯底子框在 4／3，影子會蓋掉能量條上面那 1.6。
-- 名牌的陰影底 17 ＋ 1.5 ＋ 3 ＝ 21.5 ＜ 血條 22（窄框 13 ＋ 4.5 ＝ 17.5，壓到血條頂 0.5，在血條外框上、看不太出來）。
-- 視覺框體（BodyBounds）：兩條各自外擴外框（光暈貼在黑框外面）；頭像跟條隔 9、名牌在條上方，都不收（同斜切）。
-- 團標跨在頭像右上角（同像素）：x ＝ 44 − 15 ＝ 29 ⇒ 29..49（窄框 15..35），名牌從 53（38）起。
------------------------------------------------------------
local BRUTAL_BG    = { r = 1, g = 0.84, b = 0, a = 1 }        -- 頭像底（內縮露出來的那圈）
local BRUTAL_BLACK = { r = 0, g = 0, b = 0, a = 1 }
local BRUTAL_WHITE = { r = 1, g = 1, b = 1, a = 1 }

local function BrutalPortrait(els, x, size, inset, outline, offset)
    if els.portrait then
        -- 外框全靠 outline（border ＝ false：不畫 1px 邊，也不進視覺框體）。mode 不動（方形可以 3D）。
        -- 層級明寫 3（首領框預設 0，同像素）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = size, h = size, shape = "square", ring = "none", level = 3,
                            border = false, bg = Col(BRUTAL_BG), inset = inset, outline = outline,
                            shadow = "hard", shadowOffset = offset })
    end
end

-- 名牌：白底黑字、粗框＋硬陰影（Elements/Texts.lua 的 boxStyle "brutal"）
local function BrutalPlate(pattern, x, w, h, size, justifyH)
    return TextDef{ pattern = pattern, x = x, y = 0, w = w, h = h, size = size, justifyH = justifyH, justifyV = "MIDDLE",
                    color = Col(BRUTAL_BLACK), flags = "", box = true, boxStyle = "brutal" }
end

local function BrutalBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PS = narrow and 30 or 44
    local bx = narrow and 38 or 53                                  -- 名牌與兩條的左緣：頭像 ＋ 8／9
    -- 窄框名牌寬：計畫寫 80，但百分比（10 號「100%」約 26）放在同一行右端（右緣 144）時，名牌 38..118 的
    -- 粗框＋陰影伸到 122.5 ⇒ 只剩 21.5、滿血會疊上去。改 74：38 ＋ 74 ＋ 1.5 ＋ 3 ＝ 116.5，留 27.5 給百分比
    local NH, NW = narrow and 13 or 17, narrow and 74 or 104
    local hTop, HP, hw = narrow and 17 or 22, narrow and 10 or 14, narrow and 106 or 163
    local mTop, MP, mw = narrow and 29 or 39, narrow and 3 or 5, narrow and 90 or 133
    Put(u.frame, { w = W, h = H })
    BrutalPortrait(els, X(0, PS), PS, narrow and 2 or 3, narrow and 1.2 or 1.6, narrow and 3 or 4)
    local hpTexts
    if narrow then
        -- 百分比：名牌那一行的遠端（相對血條頂往上 17、高 13），右緣 ＝ 血條右緣
        hpTexts = { TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = NH, size = 10,
                             justifyH = far, justifyV = "MIDDLE" } }
    else
        hpTexts = { TextDef{ pattern = "[curhp]", x = right and -5 or 5, y = 0, w = hw, h = HP, size = 9.5,
                             justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) } }
    end
    Put(els.hpbar, { x = X(bx, hw), y = -hTop, w = hw, h = HP, barAlpha = 1, bgLevel = 2,
                     outline = narrow and 1.2 or 1.6, shadow = "hard", shadowOffset = narrow and 2 or 3, texts = hpTexts })
    Put(els.mpbar, { x = X(bx, mw), y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = narrow and 1 or 1.2, shadow = "hard", shadowOffset = narrow and 1.5 or 2 })
    els.texts = {
        BrutalPlate(NameOf(unitKey), X(bx, NW), NW, NH, narrow and 9.5 or 12, near),
        StatusText(unitKey, X(bx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    if not narrow then
        -- 百分比牌：x 174..216（跟名牌的陰影 161.5 空 12.5），黑底白字、數字置中不內縮（同小籤：內縮 3 會截成「1…」）
        tinsert(els.texts, 2, TextDef{ pattern = "[perchp]%", x = X(174, 42), y = 0, w = 42, h = NH, size = 12,
                                       justifyH = "CENTER", justifyV = "MIDDLE", color = Col(BRUTAL_WHITE),
                                       box = true, boxStyle = "brutalDark", boxPad = 0 })
    end
    -- 施法條蓋住名牌＋兩條、不蓋頭像：大框 x 53..216 y 0..44、窄框（寵物）x 38..144 y 0..32；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡）
    BigTail(u, unitKey, W, H, { cx = X(bx, hw), cw = hw, cy = 0, ch = narrow and 32 or 44,
                                rtx = X(PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    if unitKey == "target" then
        -- 頭像的影子底 49.6 ⇒ 增益列從 −(46 ＋ 4) 讓到 −(46 ＋ 6) ＝ −52
        Aura(els, "buffs", { y = -(H + 6) })
    elseif unitKey == "focus" then
        -- 能量條的影子底 34.5、頭像 34.2（凸出框底 2.5）⇒ 兩排都比 BigTail 的 −(H ＋ 1) 再往下 3
        Aura(els, "debuffs", { y = -(H + 4) })
        Aura(els, "buffs",   { y = -(H + 4) - 19 - 1 })
    elseif unitKey == "pet" then
        -- 名牌與頭像的粗框凸出框頂 1.5 ⇒ 減益列從 1 讓到 3（頂 3 ＋ 19 ＝ 22；寵物的目標同時往上抬到 25，見 SHAPE_ANCHOR）
        Aura(els, "debuffs", { y = 3 })
    end
end

local function BrutalParty(u)
    local els = u.elements
    local W, H, PS = P_W, 34, 30
    -- 名牌寬：計畫寫 80，但職責（12）要放名牌右邊、百分比又在同一行右端（右緣 154、「100%」約 26）：
    -- 38 ＋ 80 ＋ 4.5（粗框＋陰影）＋ 職責 14 ＝ 136.5 ⇒ 只剩 17.5 放百分比，滿血會疊。改 66：
    --   名牌 38..104（陰影到 108.5）、職責 110..122、百分比從 154 往左到約 128
    local bx, NH, NW = 38, 13, 66
    local hTop, HP, hw = 17, 10, 116
    local mTop, MP, mw = 29, 3, 100
    Put(u.frame, { w = W, h = H })
    BrutalPortrait(els, 0, PS, 2, 1.2, 3)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, bgLevel = 2,
                     outline = 1.2, shadow = "hard", shadowOffset = 2,
                     texts = {
                         TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = NH, size = 10,
                                  justifyH = "RIGHT", justifyV = "MIDDLE" },
                     } })
    Put(els.mpbar, { x = bx, y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = 1, shadow = "hard", shadowOffset = 1.5 })
    els.texts = {
        BrutalPlate("[name]", bx, NW, NH, 9.5, "LEFT"),
        StatusText("party", bx, -hTop, hw, HP, 10),
    }
    -- 職責 12 見方：名牌右邊、讓開粗框＋陰影 4.5 再留 1.5 ⇒ 38 ＋ 66 ＋ 6 ＝ 110；垂直置中 (13 − 12) ÷ 2 ＝ 0.5
    Icon(els, "role", bx + NW + 6, -(NH - 12) / 2, 12)
    -- 施法條蓋住名牌＋兩條（0..32）、不蓋頭像；隊長與團標收進頭像的兩個角（同頭像卡）。
    -- 框高 34 已經包住頭像的影子 34.2、能量條的影子 34.5（差 0.5），增益列在框底往下 4，碰不到
    PartyTail(u, H, { cx = bx, cw = hw, cy = 0, ch = mTop + MP, inPortrait = PS })
end

------------------------------------------------------------
-- 霓虹（neon）
--
-- 整個框是一塊霓虹面板（frame.panel ＋ panelStyle "neon"，Core/Shapes.lua 的 NeonPanel）：兩個角切 45° 的深色內填（alpha 0.8）、
-- 掃描線、單位色的外框（外擴 1 實體像素）、框外一圈單位色光暈（寬 4、alpha 0.55，不呼吸）。方形頭像外框 1、單位色
-- （outlineColor "unit"，可以 3D），頭像兩個對角各一個白色 L 括號（frame.decor），血條十格刻度＋尾端亮點（spark）。
-- 頭像側：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE）：矩形 x' ＝ W − x − w、文字對齊左右互換（near／far），
-- 面板的切角跟著鏡像（panelFlip：頭像在右 ⇒ 切右上＋左下，切角永遠在頭像那一側的上角）。區間寫成「y 往下為正」。
--   大框 220 × 48（切角 8）：頭像 x 5..43 y 5..43（外框 1 ⇒ 4..44；外框的左上角 (4, 4) 剛好落在面板的切邊 x ＋ y ＝ 8 上）
--     L 括號（白 0.9、層級 4、各兩條 6 × 1 與 1 × 6）：左上外角 (3, 3)、右下外角 (45, 45) 往內畫（貼著頭像外框外面一格）
--     名字 x 49 y 3..17（11 號）；百分比 15 號在名字行的遠端、右緣 214（離框 6）
--     血條 x 49..213 y 22..31（高 9、十格、亮點），目前血量在條裡近端、內距 3、8 號；能量條 x 49..213 y 35..39（高 4）
--   窄框 150 × 32（切角 6、內距 4）：頭像 x 4..28 y 4..28；名字 x 33 y 2..13（9.5 號）；百分比 10 號在名字行遠端、右緣 144
--     （＝ 血條右緣，同大框「離框 6」）；血條 x 33..144 y 16..23（高 7、十格、亮點）；能量條 y 26..29（高 3）
--   隊伍 160 × 32：同窄框、條寬 121（33..154）；職責 12 見方在名字前面
-- 計畫沒寫、這裡定的：
--   * 百分比的文字框高 18（y 1..19，中線 10 ＝ 名字行 3..17 的中線）：15 號字放進 14 高的框，字形比框高會被截掉
--   * 窄框／隊伍也畫 L 括號：頭像外框 3..29 ⇒ 外角 (2, 2)、(30, 30)，臂長照頭像比例 6 × 24 ÷ 38 ≈ 3.8 取 4
-- 面板 ⇒ 視覺框體收整個框架矩形（同面板樣式；外框外擴的那 1 實體像素在框體外，滑鼠框的細線剛好疊在外框上）。
-- 層級：面板 0 ＜ 血條、能量條 2（底色放回 clip，同像素）＜ 頭像 3 ＜ 括號 4。
-- 光暈凸出框外 4 ＋ 外框 1 實體像素 ≈ 5（SKILL 2.4）：
--   * 貼著框（只隔 1）的光環列往外讓 Neon.AURA_PUSH ＝ 4：專注框下方兩排（−(H ＋ 1) ⇒ −(H ＋ 5)）、寵物框上方的減益（1 ⇒ 5，
--     寵物的目標跟著往上抬 3，見 SHAPE_ANCHOR）；「某某的目標」同理（MiniBuild）。隔 4 的（目標的增益、隊伍、首領的減益）
--     只壓到光暈最外面那一格（alpha 剩幾 %），不動
--   * 「某某的目標」往外推 8（SHAPE_ANCHOR.neon）
-- 團標：名字行在條上方 ⇒ 跨在頭像右上角（同像素）：x ＝ 5 ＋ 38 − 15 ＝ 28 ⇒ 28..48，名字從 49 起（目標側 172..192，觀察鈕從 200 起）。
------------------------------------------------------------
-- ⚠ 這支檔的 main chunk 貼著 Lua 200 個 local 的上限：霓虹、紋章的常數與函式都收進一張表（Neon／Herald），不開新的檔案層 local
local Neon = {
    AURA_PUSH = 4,                                  -- 貼著框的光環列往外讓多少（光暈 4 ＋ 外框 1 實體像素 − 原本的 1）
    BRACKET = { r = 1, g = 1, b = 1, a = 0.9 },     -- L 括號
}

-- 頭像兩個對角的 L 括號（左上、右下；鏡像後是右上、左下）：x1／y1 ＝ 左上外角、x2／y2 ＝ 右下外角（y 往下為正）、arm ＝ 臂長、粗 1
function Neon.Brackets(X, x1, y1, x2, y2, arm)
    local function D(x, y, w, h)
        return { x = X(x, w), y = -y, w = w, h = h, color = Col(Neon.BRACKET), level = 4 }
    end
    return {
        D(x1, y1, arm, 1), D(x1, y1, 1, arm),                        -- 左上：橫、直
        D(x2 - arm, y2 - 1, arm, 1), D(x2 - 1, y2 - arm, 1, arm),    -- 右下：橫、直
    }
end

-- 方形頭像、黑底、外框 1 單位色；不畫 1px 邊（外框是襯底）。mode 不動（方形可以 3D）。層級明寫 3（首領框預設 0，同像素）
function Neon.Portrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = y, w = size, h = size, shape = "square", ring = "none", level = 3,
                            border = false, bg = { r = 0, g = 0, b = 0, a = 1 }, outline = 1, outlineColor = "unit" })
    end
end

-- 兩條（層級 2、血條十格＋亮點）＋百分比（名字行的遠端，掛在血條文字上、y 為正）
function Neon.Bars(els, bx, bw, hTop, HP, mTop, MP, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = bw, h = HP, barAlpha = 1, level = 2, ticks = 10, spark = true, texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars
    Put(els.mpbar, { x = bx, y = -mTop, w = bw, h = MP, texts = {}, level = 2 })
end

function Neon.Big(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 48
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PX, PS = narrow and 4 or 5, narrow and 24 or 38           -- 頭像的 x（＝ y）與邊長
    local bx, bw = narrow and 33 or 49, narrow and 111 or 164       -- 兩條：右緣 144／213
    local ny, T = narrow and 2 or 3, narrow and 11 or 14            -- 名字行的 y 與高
    local hTop, HP = narrow and 16 or 22, narrow and 7 or 9
    local mTop, MP = narrow and 26 or 35, narrow and 3 or 4
    -- 百分比的右緣（框座標）：大框 220 − 6 ＝ 214（比血條右緣 213 多 1）、窄框 150 − 6 ＝ 144（＝ 血條右緣）⇒ 相對血條往遠端推 px
    local px = narrow and 0 or 1
    -- 百分比字寬（「100%」）＋ 跟名字留 6：大框 15 號約 36 ＋ 6 ＝ 42、窄框 10 號約 26 ＋ 6 ＝ 32
    local nw = (bx + bw + px) - (narrow and 32 or 42) - bx           -- 名字寬：123／79
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "neon", panelChamfer = narrow and 6 or 8,
                   panelAlpha = 0.8, panelFlip = right })
    Neon.Portrait(els, X(PX, PS), -PX, PS)
    -- 百分比：大框 15 號，文字框 y 1..19（高 18、中線 10 ＝ 名字行中線）；窄框 10 號、就用名字行 2..13
    local pTop, pH = narrow and ny or 1, narrow and T or 18
    local hpTexts = {
        TextDef{ pattern = "[perchp]%", x = right and -px or px, y = hTop - pTop, w = bw, h = pH,
                 size = narrow and 10 or 15, justifyH = far, justifyV = "MIDDLE" },
    }
    if not narrow then
        -- 目前血量在條裡近端、內距 3、8 號
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -3 or 3, y = 0, w = bw, h = HP, size = 8,
                                     justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) })
    end
    Neon.Bars(els, X(bx, bw), bw, hTop, HP, mTop, MP, hpTexts)
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(bx, nw), y = -ny, w = nw, h = T, size = narrow and 9.5 or 11,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(bx, bw), -hTop, bw, HP, 9),
    }
    -- L 括號：頭像外框（每邊外擴 1）再外面一格
    local o1, o2 = PX - 2, PX + PS + 2                              -- 大框 3／45、窄框 2／30
    u.frame.decor = Neon.Brackets(X, o1, o1, o2, o2, narrow and 4 or 6)
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 49..213 y 3..39、窄框（寵物）x 33..144 y 2..29；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）
    BigTail(u, unitKey, W, H, { cx = X(bx, bw), cw = bw, cy = -ny, ch = mTop + MP - ny,
                                rtx = X(PX + PS - 15, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 光暈讓位（見上面）：貼著框只隔 1 的光環列往外讓 4
    if unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 1 + Neon.AURA_PUSH) })
        Aura(els, "buffs",   { y = -(H + 1 + Neon.AURA_PUSH) - 19 - 1 })
    elseif unitKey == "pet" then
        Aura(els, "debuffs", { y = 1 + Neon.AURA_PUSH })
    end
end

function Neon.Party(u)
    local els = u.elements
    local W, H = P_W, 32
    local PX, PS = 4, 24
    local bx, bw = 33, 121                                          -- 右緣 154
    local ny, T, hTop, HP, mTop, MP = 2, 11, 16, 7, 26, 3
    Put(u.frame, { w = W, h = H, panel = true, panelStyle = "neon", panelChamfer = 6, panelAlpha = 0.8, panelFlip = false })
    Neon.Portrait(els, PX, -PX, PS)
    -- 百分比在名字行的遠端、右緣 154（＝ 血條右緣）
    Neon.Bars(els, bx, bw, hTop, HP, mTop, MP, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - ny, w = bw, h = T, size = 10,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在名字行最前面 (33, 1.5..13.5)；名字 33 ＋ 14 ＝ 47 起、寬讓出遠端的「100%」：154 − 32 − 47 ＝ 75
    els.texts = {
        TextDef{ pattern = "[name]", x = bx + 14, y = -ny, w = bx + bw - 32 - (bx + 14), h = T, size = 9.5,
                 justifyV = "MIDDLE" },
        StatusText("party", bx, -hTop, bw, HP, 9),
    }
    Icon(els, "role", bx, -(ny + (T - 12) / 2), 12)
    u.frame.decor = Neon.Brackets(function(x) return x end, PX - 2, PX - 2, PX + PS + 2, PX + PS + 2, 4)
    -- 施法條蓋住名字行＋兩條（2..29）；團標收進頭像右下角內側（inPortrait 照頭像右下角 4 ＋ 24 ＝ 28 擺：13..27）
    PartyTail(u, H, { cx = bx, cw = bw, cy = -ny, ch = mTop + MP - ny, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；霓虹的頭像在 (4, 4) ⇒ 挪進頭像左上角內側 (5, 5)（同像素）
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

------------------------------------------------------------
-- 紋章（herald）
--
-- 盾形頭像（shape "shield"，Elements/Portrait.lua：一張盾形遮罩、強制 2D）＋金色粗外框（outline、outlineColor 金），
-- 名字裝在單位色的燕尾緞帶裡（文字底板 boxStyle "ribbon"，Elements/Texts.lua：深色的單位色、金色外框），
-- 血條與能量條金色粗外框，血條兩端各一顆金色菱形（frame.decor，tex "diamond"）。百分比淡金字。
-- 金 GOLD (0.84, 0.70, 0.38)、暗金 (0.59, 0.47, 0.24)、淡金字 (0.93, 0.83, 0.55)。
-- 頭像側同霓虹：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE），區間寫成「y 往下為正」。
--   大框 220 × 50：盾 x 0..40 y 0..50（40 × 50 ＝ 0.8，跟 shape-shield.png 128 × 160 同比例、不變形），外框 1.6、層級 3
--     緞帶 x 44 y 3..19（11.5 號、置中、白字）、外框 0.9 金；百分比 x 162..216 y 3..19（框層文字、12 號淡金、靠右）
--     血條 x 46..214 y 24..38（高 14）外框 0.9 金，目前血量在條裡 x 10、9.5 號；能量條 x 54..206 y 41..46（高 5）外框 0.6 暗金、層級 2
--     菱形 13 × 19、中心在血條兩端 (46, 31)、(214, 31) ⇒ 矩形 (39.5, 21.5)、(207.5, 21.5)
--   窄框 150 × 34：盾 27 × 34（27 ÷ 34 ＝ 0.79）；名字不用緞帶 x 33 y 0..12、10 號；百分比在名字行遠端 10 號淡金、右緣 144
--     血條 x 33..144 y 13..24（高 11）外框 0.9 金、菱形 10 × 15（中心 (33, 18.5)、(144, 18.5)）；能量條 x 41..136 y 27..31（高 4）外框 0.6 暗金
--   隊伍 160 × 34：同窄框、條寬 121（33..154、能量條 41..146）；職責 12 見方放名字前面
-- 計畫沒寫或改掉的（理由寫在用到的地方）：
--   * 緞帶寬 150 ⇒ 136：百分比 x 162..216 跟緞帶 44..194 疊在同一行，滿血「100%」12 號約 30 寬、左緣 ≈ 186 會壓進緞帶右端
--     的燕尾（外框到 195.9）。改 136 ⇒ 緞帶到 180、外框到 180 ＋ 2.08 × 0.9 ≈ 181.9，跟「100%」留 4
--   * 菱形層級 5 ⇒ 8：血條自己的疊加層在 ＋1..＋3（吸收盾 5、治療預估與溢盾光暈 6、治療吸收 7，Elements/Health.lua），
--     層級 5 跟吸收盾同層、前後不保證（盾從空的那端長回來，正好蓋在右邊那顆菱形上）。血條層級明寫 4 ⇒ 菱形 4 ＋ 4 ＝ 8
--   * 窄框／隊伍的盾外框 1.2（1.6 × 34 ÷ 50 ≈ 1.09，取新粗獷窄框的 1.2）
--   * 血條拿掉獨立底色框（bgLevel）：底色放回 clip（同像素、霓虹），外框的襯底子框在 血條 − 1 ＝ 3，各單位一致
-- 盾形頭像不進視覺框體（光暈、滑鼠框只框兩條，同斜切）；菱形是畫、不收。
-- 凸出框外（SKILL 2.4）：盾的外框凸出框頂框底 1.6（窄框 1.2）、頭像那一側 1.6；右邊那顆菱形凸出框右緣 0.5（目標側在左）。
--   目標的增益列 −(H ＋ 4) 跟外框留 2.4、減益列 4 留 2.4，不動；專注框下方兩排 −(H ＋ 1) 會壓到盾的外框 0.2 ⇒ 往下 2（−(H ＋ 3)）；
--   寵物框上方的減益 1 同理 ⇒ 3（同新粗獷，頂 3 ＋ 19 ＝ 22 剛好貼著寵物的目標）；「某某的目標」往外推 4（SHAPE_ANCHOR.herald）
-- 團標：名字行在條上方 ⇒ 跨在盾的右上角：x 22..42（緞帶外框從 42.1 起；目標側 178..198，觀察鈕從 200 起）
------------------------------------------------------------
local Herald = {
    GOLD = { r = 0.84, g = 0.70, b = 0.38, a = 1 },
    DARK = { r = 0.59, g = 0.47, b = 0.24, a = 1 },     -- 暗金（能量條的外框）
    PALE = { r = 0.93, g = 0.83, b = 0.55, a = 1 },     -- 淡金字（百分比）
    HP_LEVEL = 4,
}
Herald.GEM_LEVEL = Herald.HP_LEVEL + 4                  -- 菱形：壓在血條所有疊加層（＋1..＋3）之上（理由見上面）

function Herald.Portrait(els, x, w, h, outline)
    if els.portrait then
        -- 一律 2D（盾形遮罩掛不上 PlayerModel，Elements/Portrait.lua 的 Update 看 shape 自己走 2D）；外框全靠 outline（border ＝ false）
        Put(els.portrait, { enabled = true, x = x, y = 0, w = w, h = h, mode = "2d", shape = "shield", ring = "none", level = 3,
                            border = false, outline = outline, outlineColor = Col(Herald.GOLD),
                            bg = { r = PORTRAIT_BG.r, g = PORTRAIT_BG.g, b = PORTRAIT_BG.b, a = 1 } })
    end
end

-- 兩條：血條外框 0.9 金、能量條外框 0.6 暗金（層級 2）
function Herald.Bars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = hx, y = -hTop, w = hw, h = HP, barAlpha = 1, level = Herald.HP_LEVEL,
                     outline = 0.9, outlineColor = Col(Herald.GOLD), texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2,
                     outline = 0.6, outlineColor = Col(Herald.DARK) })
end

-- 血條兩端的菱形：中心在 (cx, cy)（y 往下為正），gw × gh
function Herald.Gem(X, cx, cy, gw, gh)
    return { x = X(cx - gw / 2, gw), y = -(cy - gh / 2), w = gw, h = gh, tex = "diamond",
             color = Col(Herald.GOLD), level = Herald.GEM_LEVEL }
end

function Herald.Big(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 34 or 50
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PW = narrow and 27 or 40                                 -- 盾寬（高 ＝ 框高）
    local hx, hTop, HP, hw = narrow and 33 or 46, narrow and 13 or 24, narrow and 11 or 14, narrow and 111 or 168
    local mx, mTop, MP, mw = narrow and 41 or 54, narrow and 27 or 41, narrow and 4 or 5, narrow and 95 or 152
    Put(u.frame, { w = W, h = H })
    Herald.Portrait(els, X(0, PW), PW, H, narrow and 1.2 or 1.6)
    local hpTexts = {}
    if narrow then
        -- 百分比：名字行（y 0..12）的遠端、右緣 144 ＝ 血條右緣（相對血條頂往上 13）
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = 12, size = 10,
                              justifyH = far, justifyV = "MIDDLE", color = Col(Herald.PALE) }
    else
        -- 目前血量在條裡、離近端 10
        hpTexts[1] = TextDef{ pattern = "[curhp]", x = right and -10 or 10, y = 0, w = hw, h = HP, size = 9.5,
                              justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) }
    end
    Herald.Bars(els, X(hx, hw), hTop, HP, hw, X(mx, mw), mTop, MP, mw, hpTexts)
    if narrow then
        -- 名字（不用緞帶）：x 33 y 0..12、寬讓出遠端的「100%」（10 號約 26 ＋ 留 6 ⇒ 32）：144 − 32 − 33 ＝ 79
        local nw = hx + hw - 32 - hx
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(hx, nw), y = 0, w = nw, h = 12, size = 10,
                     justifyH = near, justifyV = "MIDDLE" },
            StatusText(unitKey, X(hx, hw), -hTop, hw, HP, 10),
        }
    else
        -- 緞帶 x 44 y 3..19、寬 136（計畫 150，理由見檔頭）；百分比 x 162..216 y 3..19、12 號淡金、靠遠端
        local rx, rw = 44, 136
        els.texts = {
            TextDef{ pattern = NameOf(unitKey), x = X(rx, rw), y = -3, w = rw, h = 16, size = 11.5,
                     justifyH = "CENTER", justifyV = "MIDDLE",
                     box = true, boxStyle = "ribbon", outlineColor = Col(Herald.GOLD), boxOutline = 0.9 },
            TextDef{ pattern = "[perchp]%", x = X(162, 54), y = -3, w = 54, h = 16, size = 12,
                     justifyH = far, justifyV = "MIDDLE", color = Col(Herald.PALE) },
            StatusText(unitKey, X(hx, hw), -hTop, hw, HP, 11),
        }
    end
    -- 菱形：中心在血條兩端、血條的中線上（大框 24 ＋ 14 ÷ 2 ＝ 31、窄框 13 ＋ 11 ÷ 2 ＝ 18.5）
    local gw, gh = narrow and 10 or 13, narrow and 15 or 19
    local cy = hTop + HP / 2
    u.frame.decor = { Herald.Gem(X, hx, cy, gw, gh), Herald.Gem(X, hx + hw, cy, gw, gh) }
    -- 施法條蓋住名字行＋兩條、不蓋頭像：大框 x 44..216 y 3..46、窄框（寵物）x 33..144 y 0..31；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在盾的右上角（盾的上半是直邊，同頭像卡：x ＝ 220 − 25 ＋ 5）
    local cx, cw = narrow and hx or 44, narrow and hw or 172
    local cy0, ch = narrow and 0 or 3, narrow and (mTop + MP) or 43
    BigTail(u, unitKey, W, H, { cx = X(cx, cw), cw = cw, cy = -cy0, ch = ch,
                                rtx = X(PW - 18, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 盾的外框凸出框頂框底（見檔頭）：專注框下方兩排往下 2、寵物框上方的減益往上 2
    if unitKey == "focus" then
        Aura(els, "debuffs", { y = -(H + 3) })
        Aura(els, "buffs",   { y = -(H + 3) - 19 - 1 })
    elseif unitKey == "pet" then
        Aura(els, "debuffs", { y = 3 })
    end
end

function Herald.Party(u)
    local els = u.elements
    local W, H, PW = P_W, 34, 27
    local hx, hTop, HP, hw = 33, 13, 11, 121                       -- 血條 33..154
    local mx, mTop, MP, mw = 41, 27, 4, 105                        -- 能量條 41..146（兩端各內縮 8，同窄框）
    Put(u.frame, { w = W, h = H })
    Herald.Portrait(els, 0, PW, H, 1.2)
    Herald.Bars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop, w = hw, h = 12, size = 10,
                 justifyH = "RIGHT", justifyV = "MIDDLE", color = Col(Herald.PALE) },
    })
    -- 職責 12 見方在名字行最前面 (33, 0)；名字 33 ＋ 14 ＝ 47 起、寬讓出遠端的「100%」：154 − 32 − 47 ＝ 75
    els.texts = {
        TextDef{ pattern = "[name]", x = hx + 14, y = 0, w = hx + hw - 32 - (hx + 14), h = 12, size = 10,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", hx, 0, 12)
    local cy = hTop + HP / 2                                        -- 18.5
    u.frame.decor = { Herald.Gem(function(x) return x end, hx, cy, 10, 15),
                      Herald.Gem(function(x) return x end, hx + hw, cy, 10, 15) }
    -- 施法條蓋住名字行＋兩條（0..31）、不蓋頭像；隊長收進盾的左上角（上半是直邊）
    PartyTail(u, H, { cx = hx, cw = hw, cy = 0, ch = mTop + MP, inPortrait = PW })
    -- 團標：inPortrait 照方形的右下角擺（12..26），盾的下半往尖收：y 14..28 那段盾寬 ≈ 20.2（v ＝ 28 ÷ 34 處，
    -- shapes.py 的盾形：半寬 0.5·√(1 − t^1.6)、t ＝ (v − 0.55) ÷ 0.45）⇒ 置中 (27 − 14) ÷ 2 ＝ 6.5 才整顆在盾裡
    Icon(els, "raidtarget", (PW - 14) / 2, -14, 14)
end

------------------------------------------------------------
-- 朱印（seal）、水彩（watercolor）
--
-- 手作感的兩款，貼圖由技能 miliui-uf-craft-textures 產生（Core/Media.lua 的 CRAFT_* 與 INK.watercolor）。
-- 下面的區間寫成「y 往下為正」，元件座標是負的；比例尺同其他款（大框 220、窄框 150、隊伍 P_W 160）。
--
-- 朱印：方形頭像外面一張朱色印章（ring "seal"，Elements/Portrait.lua：邊長 ＝ 頭像 ÷ (inner ＋ 0.05)，方形頭像可以 3D），
--   名字裝在撕邊的米色宣紙名條裡（文字底板 boxStyle "paper"，墨色字、不描邊），百分比是朱色字、壓在名條遠端，
--   血條與能量條是毛筆的一筆（shape "brush"，Core/Shapes.lua 的整張遮罩）。
--   頭像側同斜切：玩家／寵物／隊伍在左；目標／專注／首領在右（TARGET_SIDE），矩形 x' ＝ W − x − w、文字對齊左右互換。
--   毛筆條**不照頭像側鏡像**：圓頭起筆一律在填充的起點（Core/Shapes.lua 的 BarFlip 看玩家設的填充方向）。
--   計畫（與草稿）原本是起筆在頭像那側，但目標框預設從左往右填 ⇒ 填充從飛白那端長，殘血時只剩幾絲毛刷有色，看不見。
--   大框 220 × 46：頭像 39 見方 (3.5, 3.5)（46 × 0.85 ＝ 39.1；印章 39 ÷ (0.7574 ＋ 0.09) ＝ 46.02 ⇒ −0.01..46.01，貼滿框高）
--     宣紙名條 x 50..220 y 1..19（12.5 號墨色字，近端內距 6、遠端讓出百分比：12.5 號「100%」約 34 ＋ 留 8 ＝ 42）
--     百分比 12.5 號朱色，名字行的遠端、離框邊 6（掛在血條文字上，y 為正；層級 11 ⇒ 壓在名條的紙上面）
--     血條 x 52..220 y 23..35（高 12），目前血量在條裡近端、離近端 9（毛筆起筆是圓頭）、9.5 號
--     能量條 x 56..194 y 38..42（高 4）
--   窄框 150 × 32：頭像 27 見方 (2.5, 2.5)（32 × 0.85 ＝ 27.2；印章 27 ÷ 0.8482 ＝ 31.8 ⇒ 0.1..31.9）；名條 x 36..150 y 0..13、
--     10 號，近端內距 4、遠端讓 32（10 號「100%」約 26 ＋ 留 6）；百分比 10 號離框邊 4；血條 x 37..150 y 16..25（高 9）；
--     能量條 x 40..130 y 27..30（高 3）；不放目前血量
--   隊伍 160 × 32：同窄框，名條 x 36..160、血條 x 37..160、能量條 x 40..140；職責 12 見方在名條裡、名字前面
--     （名字的近端內距 4 ＋ 14 ＝ 18）；隊長、團標收進頭像（同霓虹 Party）
--   計畫沒寫、這裡定的：
--     * 窄框的百分比離框邊 4（大框 6 × 32 ÷ 46 ≈ 4.2），名條近端內距 4（同比例）
--     * 百分比層級 11：文字框都在覆蓋層、預設 10，跟名條同層的話前後不保證（紙會蓋掉百分比）
--     * 目標側的名字用不上難度色的「[level][classification] [name]」（米色紙上的難度黃字看不見；Core/Tags.lua 兩個都是明文 info tag）
--   兩條層級 2、血條拿掉獨立底色框（bgLevel ＝ false，理由見 PixelBars）；頭像 3、印章 4（頭像＋1 的子框）。
--   毛筆條沒有襯底（Core/Shapes.lua 的 AutoBacking），印章、名條都在框裡 ⇒ 光環列、格距、錨定都不用讓（不加 SHAPE_ANCHOR）。
--   視覺框體（BodyBounds）只收兩條（頭像 border ＝ false，名條在條上方、不跟條等高）。
--   團標：名字行在條上方 ⇒ 跨在印章右上角 x 29..49（名條從 50 起；目標側 171..191，觀察鈕從 200 起）。
--
-- 水彩：框後面一團血條色的水彩暈染（frame.ink "watercolor"，Core/Ink.lua；color "unit"、不透明度 × 0.78），
--   圓形 2D 頭像＋白圈（同膠囊），膠囊條＋白色細外框（outline／outlineColor），白字。
--   頭像側同水墨：玩家／隊伍在左；目標／專注／首領／**寵物**在右（INK_RIGHT：寵物框貼在玩家框左邊，暈染的尾巴往外拖、
--   不拖進玩家框）。
--   大框 220 × 46：頭像圓 42 見方 (1.5, 2)（白圈 1.5 ⇒ 外緣 0..45 × 0.5..45.5，不凸出框）
--     名字 x 52 y 3..19（13 號）、寬讓出遠端的「100%」（13 號約 36 ＋ 留 6 ＝ 42 ⇒ 120）；百分比在名字行遠端、右緣 214、13 號
--     血條 x 52..214 y 22..33（高 11）外框 1 白 0.9；能量條 x 52..182 y 36..40（高 4）外框 0.8 白 0.7、層級 2
--     不放目前血量（草稿沒有，柔和款留白）
--   窄框 150 × 32：頭像 28 (1.5, 2)；名字 x 36 y 1..14（10.5 號，寬 108 − 32 ＝ 76）；百分比 10.5 號、右緣 144；
--     血條 x 36..144 y 16..24（高 8）；能量條 x 36..122 y 26..29（高 3）
--   隊伍 160 × 32：同窄框（頭像在左）、血條 x 36..154、能量條 x 36..130；職責 12 見方放名字前面；隊長、團標照膠囊 Party
--   計畫沒寫、這裡定的：窄框／隊伍的外框粗細同大框（1／0.8）；寵物的快樂度同水墨收進頭像左下角（框左邊外側是暈染的尾巴）
--   暈染是軟背景（同水墨的墨跡）：不進視覺框體、不讓光環列；白圈在框裡。「某某的目標」走 InkAnchor（見 OwnAnchor），
--   寵物框 STYLE_ANCHOR.pet.watercolor（同水墨）。
--   團標：名字行在條上方 ⇒ 跨在頭像右上角 x 28..48（名字從 52 起；目標側 172..192）。
------------------------------------------------------------
-- ⚠ 這支檔的 main chunk 貼著 Lua 200 個 local 的上限：兩款的常數與函式全部收進這一張表，不開新的檔案層 local
local Craft = {
    -- 目標側宣紙名條上的名字：等級＋分類＋名字，不上難度色（LEVEL_NAME 的難度黃在米色紙上看不見）
    PLAIN_LEVEL_NAME = "[level][classification] [name]",
    -- 水彩兩條的白色細外框
    WATER_LINE    = { r = 1, g = 1, b = 1, a = 0.9 },
    WATER_LINE_MP = { r = 1, g = 1, b = 1, a = 0.7 },
}

-- 宣紙名條：墨色字、不描邊；內距 boxPad 0、左右各自給（Elements/Texts.lua：左 ＝ boxPad ＋ boxPadL、右 ＝ boxPadR）
function Craft.Paper(pattern, x, y, w, h, size, justifyH, padL, padR)
    return TextDef{ pattern = pattern, x = x, y = -y, w = w, h = h, size = size, justifyH = justifyH, justifyV = "MIDDLE",
                    color = Col(DB.INK_COLOR), flags = "", box = true, boxStyle = "paper",
                    boxPad = 0, boxPadL = padL, boxPadR = padR }
end

-- 方形頭像＋印章框：不畫 1px 邊（外框就是印章）、深色底、層級 3（首領框預設 0，同像素）。mode 不動（方形可以 3D）
function Craft.SealPortrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = -y, w = size, h = size, shape = "square", ring = "seal", level = 3,
                            border = false, bg = Col(PORTRAIT_BG) })
    end
end

-- 兩條毛筆（層級 2）。bx／mx 已鏡像。起筆在哪一端由填充方向決定（Shapes.BarFlip），這裡不給 shapeFlip
function Craft.SealBars(els, bx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, level = 2, shape = "brush", texts = hpTexts })
    els.hpbar.bgLevel = false      -- 不寫 nil：理由見 PixelBars（預設 bgLevel 2 跟條同層）
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "brush" })
end

-- 百分比：朱色、不描邊、層級 11（壓在名條的紙上面），名字行的遠端、離框邊 edge。
-- 座標相對血條 TOPLEFT：文字框寬 ＝ 條寬 hw、右緣（頭像在右的框是左緣）落在離框邊 edge 的地方
--   未鏡像的框座標 x ＝ W − edge − hw；減掉血條的 x（未鏡像 hx）；頭像在右的框整個鏡像 ⇒ 正負對調
function Craft.SealPct(W, hx, hw, hTop, nTop, NH, edge, size, right)
    local off = (W - edge - hw) - hx
    return TextDef{ pattern = "[perchp]%", x = right and -off or off, y = hTop - nTop, w = hw, h = NH, size = size,
                    justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE",
                    color = Col(DB.INK_ACCENT), flags = "", level = 11 }
end

function Craft.SealBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local near = right and "RIGHT" or "LEFT"
    local PX, PS = narrow and 2.5 or 3.5, narrow and 27 or 39                   -- 頭像的 x（＝ y）與邊長
    local nx, nTop, NH = narrow and 36 or 50, narrow and 0 or 1, narrow and 13 or 18    -- 宣紙名條（寬到框右緣）
    local nw = W - nx                                                            -- 170／114
    local hx, hTop, HP = narrow and 37 or 52, narrow and 16 or 23, narrow and 9 or 12
    local hw = W - hx                                                            -- 168／113
    local mx, mTop, MP, mw = narrow and 40 or 56, narrow and 27 or 38, narrow and 3 or 4, narrow and 90 or 138
    local size = narrow and 10 or 12.5
    local padNear, padFar = narrow and 4 or 6, narrow and 32 or 42
    Put(u.frame, { w = W, h = H })
    Craft.SealPortrait(els, X(PX, PS), PX, PS)
    local hpTexts = { Craft.SealPct(W, hx, hw, hTop, nTop, NH, narrow and 4 or 6, size, right) }
    if not narrow then
        -- 目前血量在條裡近端、離近端 9（毛筆的起筆是圓頭，太貼會壓在圓頭的弧上）
        tinsert(hpTexts, 1, TextDef{ pattern = "[curhp]", x = right and -9 or 9, y = 0, w = hw, h = HP, size = 9.5,
                                     justifyH = near, justifyV = "MIDDLE", color = Col(GRAY_TEXT) })
    end
    Craft.SealBars(els, X(hx, hw), hTop, HP, hw, X(mx, mw), mTop, MP, mw, hpTexts)
    local padL, padR = padNear, padFar
    if right then padL, padR = padFar, padNear end
    els.texts = {
        Craft.Paper(TARGET_SIDE[unitKey] and Craft.PLAIN_LEVEL_NAME or "[name]", X(nx, nw), nTop, nw, NH, size, near,
                    padL, padR),
        StatusText(unitKey, X(hx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    -- 施法條蓋住名條＋兩條、不蓋頭像：大框 x 50..220 y 1..42、窄框（寵物）x 36..150 y 0..30；專注走 FocusCastbar。
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡：x ＝ 220 − 25 ＋ 5）。團標跨在印章右上角 x 29..49（窄框不用：
    -- 專注與寵物的團標由 BigTail 放在框左邊外側）
    BigTail(u, unitKey, W, H, { cx = X(nx, nw), cw = nw, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(29, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
end

function Craft.SealParty(u)
    local els = u.elements
    local W, H = P_W, 32
    local PX, PS = 2.5, 27
    local nx, nTop, NH = 36, 0, 13
    local nw = W - nx                                                            -- 124
    local hx, hTop, HP = 37, 16, 9
    local hw = W - hx                                                            -- 123
    local mx, mTop, MP, mw = 40, 27, 3, 100
    Put(u.frame, { w = W, h = H })
    Craft.SealPortrait(els, PX, PX, PS)
    Craft.SealBars(els, hx, hTop, HP, hw, mx, mTop, MP, mw, { Craft.SealPct(W, hx, hw, hTop, nTop, NH, 4, 10, false) })
    -- 職責 12 見方在名條裡、名字前面：x ＝ 名條左緣 ＋ 近端內距 4 ＝ 40（40..52），垂直置中 (13 − 12) ÷ 2 ＝ 0.5；
    -- 名字的近端內距 4 ＋ 14 ＝ 18（從 54 起），遠端讓 32
    els.texts = {
        Craft.Paper("[name]", nx, nTop, nw, NH, 10, "LEFT", 18, 32),
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", nx + 4, -(nTop + (NH - 12) / 2), 12)
    -- 施法條蓋住名條＋兩條（0..30）、不蓋頭像；團標收進頭像右下角內側（inPortrait 照頭像右下角 2.5 ＋ 27 ＝ 29.5 擺：14.5..28.5）
    PartyTail(u, H, { cx = nx, cw = nw, cy = -nTop, ch = mTop + MP - nTop, inPortrait = PX + PS })
    -- inPortrait 的隊長是照「頭像貼在 (0, 0)」擺的；頭像在 (2.5, 2.5) ⇒ 挪進頭像左上角內側 (3.5, 3.5)（同霓虹）
    Icon(els, "leader", PX + 1, -(PX + 1), 10)
end

-- 圓形 2D 頭像＋白圈 1.5（同膠囊，不畫陰影：底下是暈染）。層級 3（Elements/Portrait.lua 會把非方形頭像墊到細線之上）
function Craft.WaterPortrait(els, x, y, size)
    if els.portrait then
        Put(els.portrait, { enabled = true, x = x, y = -y, w = size, h = size, mode = "2d",
                            shape = "circle", ring = "white", ringWidth = 1.5, border = false,
                            bg = Col(PORTRAIT_BG), level = 3 })
    end
end

-- 兩條膠囊＋白色細外框（血條 1 白 0.9、能量條 0.8 白 0.7）。層級照膠囊：血條維持預設（4、底色框 2）、能量條墊到 2
function Craft.WaterBars(els, bx, hTop, HP, hw, mx, mTop, MP, mw, hpTexts)
    Put(els.hpbar, { x = bx, y = -hTop, w = hw, h = HP, barAlpha = 1, shape = "pill",
                     outline = 1, outlineColor = Col(Craft.WATER_LINE), texts = hpTexts })
    Put(els.mpbar, { x = mx, y = -mTop, w = mw, h = MP, texts = {}, level = 2, shape = "pill",
                     outline = 0.8, outlineColor = Col(Craft.WATER_LINE_MP) })
end

function Craft.WaterBig(u, unitKey)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = INK_RIGHT[unitKey] == true
    local W, H = narrow and 150 or 220, narrow and 32 or 46
    local function X(x, w) return right and (W - x - w) or x end
    local far  = right and "LEFT" or "RIGHT"
    local near = right and "RIGHT" or "LEFT"
    local PS = narrow and 28 or 42
    local nTop, NH = narrow and 1 or 3, narrow and 13 or 16                      -- 名字那一行
    local hx, hTop, HP, hw = narrow and 36 or 52, narrow and 16 or 22, narrow and 8 or 11, narrow and 108 or 162
    local mTop, MP, mw = narrow and 26 or 36, narrow and 3 or 4, narrow and 86 or 130
    local size = narrow and 10.5 or 13
    -- 名字寬讓出遠端的「100%」：13 號約 36 ＋ 留 6 ＝ 42、10.5 號約 28 ＋ 留 4 ＝ 32 ⇒ 120／76
    local nameW = hw - (narrow and 32 or 42)
    Put(u.frame, { w = W, h = H, ink = "watercolor" })
    Craft.WaterPortrait(els, X(1.5, PS), 2, PS)
    -- 百分比：名字行的遠端，右緣 ＝ 血條遠端（214／144），相對血條頂往上 hTop − nTop
    Craft.WaterBars(els, X(hx, hw), hTop, HP, hw, X(hx, mw), mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - nTop, w = hw, h = NH, size = size,
                 justifyH = far, justifyV = "MIDDLE" },
    })
    els.texts = {
        TextDef{ pattern = NameOf(unitKey), x = X(hx, nameW), y = -nTop, w = nameW, h = NH, size = size,
                 justifyH = near, justifyV = "MIDDLE" },
        StatusText(unitKey, X(hx, hw), -hTop, hw, HP, narrow and 10 or 11),
    }
    -- 觀察鈕（目標）浮在右邊頭像的右上角（同頭像卡）。團標跨在頭像右上角 x 28..48（目標側 172..192）
    BigTail(u, unitKey, W, H, { cx = X(hx, hw), cw = hw, cy = -nTop, ch = mTop + MP - nTop,
                                rtx = X(28, 20),
                                inspectX = W - INSPECT_SIZE + 5, inspectY = 5 })
    -- 施法條（2026-12-01 使用者指定，排法同膠囊，見 Styles.RoundCastbar）：兩端圓頭、白色細外框（同血條），
    -- 浮在名字那一行上方、跟血條等寬，不蓋血條：
    --   大框 x 52..214（目標側 6..168）、高 13、下緣離框頂 3 ⇒ y 16（團標 28..48、頭像白圈 0..45 都在 52 左邊）
    --     ⇒ 框上方的減益列讓到 16 ＋ 4 ＝ 20；目標的減益列左緣對齊血條（6，右緣 6 ＋ 199 ＝ 205 ＜ 220）
    --     目標的條左端讓開左上角的隊長／狀態圖示（Styles.ClearCorners）⇒ 23..168
    --   專注 x 6..114、高 11、y 13；寵物（上方是寵物的目標）只蓋名字那一行：x 6..114、高 12、置中在 1..14 ⇒ y −1.5
    if els.castbar then
        local cx = X(hx, hw)
        if unitKey == "pet" then
            Styles.RoundCastbar(els.castbar, cx, -(nTop + (NH - 12) / 2), hw, 12, right, true)
        else
            -- 跨在框頂角落的隊長／狀態圖示：條的那一端往內縮（Styles.ClearCorners，同膠囊；目標的條原本從 6 起 ⇒ 23..168）。白色外框 1 左右外擴 1
            local ch, cg = narrow and 11 or 13, narrow and 2 or 3
            local x1, x2 = Styles.ClearCorners(els, cx, cx + hw, cg - 1, cg + ch + 1, 1, 0)
            Styles.RoundCastbar(els.castbar, x1, cg + ch, x2 - x1, ch, right, narrow)
        end
        Put(els.castbar, { outline = 1, outlineColor = Col(Craft.WATER_LINE) })
        if not narrow then
            Aura(els, "debuffs", { y = 3 + 13 + 4 })
            if right then Aura(els, "debuffs", { x = cx }) end
        end
    end
    if unitKey == "pet" then
        -- 快樂度表情（永恆版）：BigTail 放在框左邊外側，那裡是寵物框往左拖出去的暈染尾巴 ⇒ 同水墨改放頭像左下角內側：
        -- x ＝ 頭像左緣 150 − 1.5 − 28 ＋ 1 ＝ 121.5、y ＝ -(32 − 15 − 1) ＝ -16
        Icon(els, "happiness", X(1.5, PS) + 1, -(H - 15 - 1), 15)
    end
end

function Craft.WaterParty(u)
    local els = u.elements
    local W, H, PS = P_W, 32, 28
    local nTop, NH = 1, 13
    local hx, hTop, HP, hw = 36, 16, 8, 118                                      -- 血條 36..154
    local mTop, MP, mw = 26, 3, 94
    Put(u.frame, { w = W, h = H, ink = "watercolor" })
    Craft.WaterPortrait(els, 1.5, 2, PS)
    -- 百分比在名字行的右端、右緣 154（＝ 血條右緣）
    Craft.WaterBars(els, hx, hTop, HP, hw, hx, mTop, MP, mw, {
        TextDef{ pattern = "[perchp]%", x = 0, y = hTop - nTop, w = hw, h = NH, size = 10.5,
                 justifyH = "RIGHT", justifyV = "MIDDLE" },
    })
    -- 職責 12 見方在名字行最前面 (36, 1.5..13.5)；名字 36 ＋ 14 ＝ 50 起、寬讓出遠端的「100%」：154 − 32 − 50 ＝ 72
    els.texts = {
        TextDef{ pattern = "[name]", x = hx + 14, y = -nTop, w = hx + hw - 32 - (hx + 14), h = NH, size = 10.5,
                 justifyV = "MIDDLE" },
        StatusText("party", hx, -hTop, hw, HP, 10),
    }
    Icon(els, "role", hx, -(nTop + (NH - 12) / 2), 12)
    -- 隊長與團標收進頭像的兩個角（同膠囊）
    PartyTail(u, H, { cx = hx, cw = hw, cy = -nTop, ch = mTop + MP - nTop, inPortrait = H })
    -- 施法條：兩端圓頭、白色細外框，只蓋名字那一行（框上方是減益列）、讓開職責圖示 ⇒ x 50..154、高 12 置中在 1..14
    if els.castbar then
        Styles.RoundCastbar(els.castbar, hx + 14, -(nTop + (NH - 12) / 2), hw - 14, 12, false, true)
        Put(els.castbar, { outline = 1, outlineColor = Col(Craft.WATER_LINE) })
    end
end

------------------------------------------------------------
-- 鬥陣特攻（ow）
--
-- 競技 HUD 的樣子。所有斜邊同一個斜率 K ＝ Shapes.SLANT_K（0.36），一律「/」、**不鏡像**（像斜體字）：
-- 目標側只把頭像搬到右邊，shapeFlip 一律 false。一個樣式兩個變體（套用時彈窗挑，選項在 Styles.OPTIONS.ow；鬥陣特攻 2 共用同一份）：
--   浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板。builder 從第三個參數 choices.variant 拿
-- 長相（兩款共用）：
--   頭像：「/」平行四邊形（shape slant、強制 2D）、白色細描邊（border ＋ outlineColor 白 0.92，粗細 Media.BorderInset）、
--     深藍底、硬陰影往右下 1、alpha 0.45（shadowAlpha）
--   血條：10 格斜格（shape "pips"，Core/Shapes.lua），填充的前緣也切成「/」（edgeCut，Elements/Health.lua），空格 ＝ 底色透出來的
--     暗槽 ＋ 每格上緣 1 實體像素白線 alpha 0.16（pipRim），格子底下硬陰影同頭像；不畫 1px 邊（border ＝ false）
--   能量條：同斜率的細條（shape slant、不分格）、border ＝ false、硬陰影同上
--   文字閱讀順序不鏡像：名字靠左、數字靠右。數字分兩個字串：大號 [perchp] 右對齊、小號「%」固定在最右，基線對齊（Ow.Row）；
--     大框多一條 [curhp] 小灰字（10 號）在能量條那一列的數字那一側（能量條那一端讓出 40）
--   等級白籤（只有大框的目標側：目標、首領）：boxStyle "chip"（Elements/Texts.lua）、深色字、內容 [level]；
--     名字改成 [name][difficulty:classification]（分類照難度色接在名字後面）。窄框（專注）不放籤，名字只放 [name]（放不下）
--   橘色細斜條（frame.decor、shape slant、固定 OW 橘、層級 3）：跟頭像斜邊平行。B 款它就是底板靠頭像那一側的邊
--   B 款底板（frame.decor，**不是** frame.panel ⇒ 不進視覺框體，光暈與滑鼠框只框兩條，同斜切）：深色「/」平行四邊形 alpha 0.72、
--     層級 0；上緣一條 1 實體像素白線 alpha 0.22（decor 的 hairline）、層級 1
-- 座標（y 往下為正寫在註解裡，元件座標是負的）：
--   頭像矩形 (px, py, PW, H)：左斜邊 pl(y) ＝ px ＋ K(py ＋ H − y)、右斜邊 pr(y) ＝ px ＋ PW − K(y − py)
--   內容夾在兩條斜線之間（斜率都是 K）：L(y) 左界、R(y) 右界。條 x ＝ L(條底)、w ＝ R(條頂) − L(條底) ⇒ 兩個斜端剛好貼在線上
--   浮空：頭像側那條 ＝ 頭像斜邊往內 gap；遠端那條：玩家側通過 (W, H − mb)、目標側通過 (0, mb)（mb ＝ 能量條底）
--     ⇒ 兩條關於框中心點對稱，玩家框與目標框的條一樣長
--   底板：框高 ＋ 2v（內容整個往下 v），底板 ＝ 整個框高的「/」平行四邊形：頭像側邊 N(y) ＝ 頭像斜邊往外 acc、
--     遠端邊 P(y) 通過框角（玩家側 (W, 0)、目標側 (0, 框高)）；內容 L／R ＝ 底板兩邊往內（頭像側：橘條 2 ＋ gapB；遠端 far）
-- 算出來的數字（Ow.Lay 照上面的式子算；大框 220 寬，玩家側／目標側）：
--   浮空 220 × 46：L ＝ 60 − Ky／14.76 − Ky、R ＝ 221.8 − Ky／176.56 − Ky；頭像 (0, 0)／(168, 0) 52 × 46
--     橘條 (40.24, −20, 9.56, 21)／(164.8, …)；血條 (47.76, −20, 166.84, 14)／(2.52, …)；能量條 (45.24, −37, 123.24, 4)／(0, …)
--     「%」右緣 ＝ R(基線 15) ＝ 216.4／171.16；等級籤（目標側）(9, −4, 24, 12)；名字 x 54.6／37
--   底板 220 × 52：L ＝ 63.08 − Ky／24.72 − Ky、R ＝ 214 − Ky／175.64 − Ky；頭像往下 3；底板 (37.36, 0, 182.64, 52)／(0, …)
--     橘條 (37.36, 0, 20.72, 52)／(161.92, …)；血條 (49.76, −23, 155.96, 14)／(11.4, …)；能量條 (47.24, −40, 112.36, 4)／(8.88, …)
--   窄框 150 × 32（底板 38）、隊伍 160 × 30（底板 34）同一套式子，參數見 Ow.SPEC
-- 每一塊都在框矩形裡（頭像的細描邊＋影子凸出框右緣 ≈ 2.4，只在頭像右上那個尖角）⇒ 光環列、格距、錨定都不用讓。
-- 層級：底板 0、白線 1 ＜ 驅散光暈 2 ＜ 能量條 3、橘條 3、頭像 3（非方形頭像 Portrait.lua 會墊到細線之上）＜ 血條 4。
-- 計畫沒寫、這裡定的：窄框（寵物）的施法條同大框的算法（名字列頂到能量條底：浮空列 1..31、底板 4..34）；
--   [curhp] 的文字框寬 44、數字框 × 1.4、「%」框 × 2（都靠右對齊，位置不變，只是換字型時不被截成「…」）；等級籤字級 10。
-- ⚠ 這支檔的 main chunk 貼著 Lua 200 個 local 的上限：常數與函式全部收進這一張表，不開新的檔案層 local
------------------------------------------------------------
local Ow = {
    ORANGE = { r = 0.976, g = 0.620, b = 0.102, a = 1 },        -- OW 橘（249, 158, 26）：唯一的固定點綴色
    NAVY   = { r = 0.11, g = 0.13, b = 0.20, a = 1 },           -- 頭像底
    EDGE   = { r = 1, g = 1, b = 1, a = 0.92 },                 -- 頭像的白色細描邊
    PANEL  = { r = 0.043, g = 0.051, b = 0.075, a = 0.72 },     -- B 款的深色斜底板
    HAIR   = { r = 1, g = 1, b = 1, a = 0.22 },                 -- B 款底板上緣的白線
    CHIP_INK = { r = 0.09, g = 0.10, b = 0.12, a = 1 },         -- 等級白籤的字
    SHADOW_D = 1, SHADOW_A = 0.45,                              -- 硬陰影往右下 1、alpha 0.45（頭像、兩條）
    RIM = 0.16,                                                 -- 空格上緣白線的 alpha
    -- 字型下降部 ÷ 字級：思源黑體 ascender 1.058／descender 0.262 ⇒ 0.262 ÷ 1.32 ≈ 0.2（行高照 asc ＋ desc 縮放的話）。
    -- ⚠ 未實機：萬一遊戲是照 em 縮放（行高 ＝ 字級），下降部就是 0.262 ⇒ 整組只改這個常數
    DESC = 0.2,
    LINE = 1.35,                                                -- 文字框高 ＝ 字級 × 1.35
    -- 參數（y 往下為正；W／H／PW ＝ 框寬／浮空框高／頭像矩形寬；base ＝ 名字與數字的基線；pt..pb 血條、mt..mb 能量條；
    --   gap ＝ 浮空時頭像斜邊 → 條；acc ＝ 頭像斜邊 → 橘條（寬 2）；v ＝ 底板款內容往下挪；gapB ＝ 橘條 → 條；far ＝ 底板遠端邊 → 條；
    --   num／pct／name ＝ 數字／「%」／名字字級，numW ＝ 數字文字框寬（計畫的 40／30／26 × 1.4，見下）；pctW ＝「%」字寬、
    --   n100 ＝「100」字寬（照 num 字級）；
    --   curhp ＝ 能量條那一端讓給 [curhp] 的寬（只有大框））
    SPEC = {
        big    = { W = 220, H = 46, PW = 52, base = 15, pt = 20, pb = 34, mt = 37, mb = 41, gap = 8, acc = 3,
                   v = 3, gapB = 5, far = 6, num = 21, pct = 11, name = 12.5, numW = 56, pctW = 10.45, n100 = 36.52,
                   curhp = 40 },
        narrow = { W = 150, H = 32, PW = 36, base = 11, pt = 15, pb = 26, mt = 28, mb = 31, gap = 7, acc = 2.5,
                   v = 3, gapB = 4.5, far = 6, num = 15, pct = 9, name = 11, numW = 42, pctW = 8.55, n100 = 26.1 },
        party  = { W = 160, H = 30, PW = 34, base = 10, pt = 14, pb = 24, mt = 26, mb = 29, gap = 7, acc = 2.5,
                   v = 2, gapB = 4.5, far = 6, num = 13, pct = 8, name = 10.5, numW = 36.4, pctW = 7.62, n100 = 22.65 },
    },
}

-- 一行字（justifyV BOTTOM）：基線 base（往下為正的列）、字級 size ⇒ 文字框下緣 ＝ base ＋ DESC × size、框高 ＝ LINE × size。
-- 回傳文字框的頂（往下為正的列）與高。例：大框數字 21 號 ⇒ 下緣 15 ＋ 4.2 ＝ 19.2、高 28.35、頂 −9.15（字框伸出框頂，字形不會）
function Ow.Row(base, size)
    local h = Ow.LINE * size
    return base + Ow.DESC * size - h, h
end

-- 版面的線與列：s ＝ Ow.SPEC 的一份、right ＝ 頭像在右（目標側）、panel ＝ 底板款。回傳 g：
--   W、H（框高，底板款 ＋ 2v）、px／py（頭像矩形左上，py 往下為正）、L／R／A（內容左界、右界、橘條左緣，y 的函式）、
--   P／N（底板的遠端邊與頭像側邊，只有底板款）、pt／pb／mt／mb／base（已經往下挪 v 的列）
function Ow.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    local v = panel and s.v or 0
    local W, H, PW = s.W, s.H, s.PW
    local HB = H + 2 * v
    local px = right and (W - PW) or 0
    local function pl(y) return px + K * (v + H - y) end         -- 頭像左斜邊
    local function pr(y) return px + PW - K * (y - v) end        -- 頭像右斜邊
    local g = { W = W, H = HB, PH = H, PW = PW, px = px, py = v, v = v,
                pt = s.pt + v, pb = s.pb + v, mt = s.mt + v, mb = s.mb + v, base = s.base + v }
    if not panel then
        if right then
            -- 目標側：頭像側 R ＝ pl − gap；遠端 L 通過 (0, mb)；橘條左緣 ＝ pl − acc − 2（橘條右緣離頭像 acc）
            g.R = function(y) return pl(y) - s.gap end
            g.L = function(y) return K * (s.mb - y) end
            g.A = function(y) return pl(y) - s.acc - 2 end
        else
            -- 玩家側：頭像側 L ＝ pr ＋ gap；遠端 R 通過 (W, H − mb)；橘條左緣 ＝ pr ＋ acc
            g.L = function(y) return pr(y) + s.gap end
            g.R = function(y) return W - K * (y - (H - s.mb)) end
            g.A = function(y) return pr(y) + s.acc end
        end
    else
        if right then
            -- 底板頭像側邊 N ＝ pl − acc、遠端邊 P 通過 (0, HB)；橘條 ＝ N 往內 2；內容 R ＝ N − 2 − gapB、L ＝ P ＋ far
            g.N = function(y) return pl(y) - s.acc end
            g.P = function(y) return K * (HB - y) end
            g.A = function(y) return g.N(y) - 2 end
            g.R = function(y) return g.N(y) - 2 - s.gapB end
            g.L = function(y) return g.P(y) + s.far end
        else
            -- 底板頭像側邊 N ＝ pr ＋ acc、遠端邊 P 通過 (W, 0)；橘條就是 N 往內 2；內容 L ＝ N ＋ 2 ＋ gapB、R ＝ P − far
            g.N = function(y) return pr(y) + s.acc end
            g.P = function(y) return W - K * y end
            g.A = g.N
            g.L = function(y) return g.N(y) + 2 + s.gapB end
            g.R = function(y) return g.P(y) - s.far end
        end
    end
    return g
end

-- 底板（B 款）：x ＝ 左邊那條在框底的 x、w ＝ 右邊那條在框頂的 x − x，整個框高；上緣白線 ＝ 底板頂邊（x ＋ K·H 起、寬 w − K·H）。
-- 回傳兩塊 decor（底板 0、白線 1）
function Ow.PanelDecor(x, w, H)
    local K = ns.Shapes.SLANT_K
    return {
        { x = x, y = 0, w = w, h = H, shape = "slant", flip = false, color = Col(Ow.PANEL), level = 0 },
        { x = x + K * H, y = 0, w = w - K * H, h = 1, hairline = true, color = Col(Ow.HAIR), level = 1 },
    }
end

-- 主框是不是底板款：底板的上緣白線（hairline）只有 B 款有（「某某的目標」從主框表判斷，見 MiniFix）
function Ow.IsPanel(u)
    for _, d in ipairs(type(u.frame.decor) == "table" and u.frame.decor or {}) do
        if type(d) == "table" and d.hairline == true then return true end
    end
    return false
end

-- 頭像、裝飾（橘條／底板）、兩條、條上的數字。回傳血條的 x、w（施法條與文字對齊用）
function Ow.Core(u, s, g, panel, right)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    if els.portrait then
        -- 一律 2D（斜切遮罩掛不上 PlayerModel）；外框 ＝ 斜切的襯底（border ＝ true，色照 outlineColor）
        Put(els.portrait, { enabled = true, x = g.px, y = -g.py, w = s.PW, h = s.H, mode = "2d",
                            shape = "slant", shapeFlip = false, ring = "none", border = true, outlineColor = Col(Ow.EDGE),
                            bg = Col(Ow.NAVY), shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A,
                            level = 3 })
    end
    -- 橘條：浮空只畫兩條那一段（列 pt..mb）、底板款整個框高（＝ 底板靠頭像那一側的邊）。矩形 x ＝ 左緣那條在矩形底的 x、
    -- 寬 ＝ 2 ＋ K × 高（例：浮空大框 x ＝ A(41) ＝ 52 − K·41 ＋ 3 ＝ 40.24、寬 2 ＋ K·21 ＝ 9.56）
    local a0, a1 = g.pt, g.mb
    if panel then a0, a1 = 0, g.H end
    local decor = {}
    if panel then
        local left, rightEdge = right and g.P or g.N, right and g.N or g.P
        local x = left(g.H)
        decor = Ow.PanelDecor(x, rightEdge(0) - x, g.H)
    end
    decor[#decor + 1] = { x = g.A(a1), y = -a0, w = 2 + K * (a1 - a0), h = a1 - a0, shape = "slant", flip = false,
                          color = Col(Ow.ORANGE), level = 3 }
    u.frame.decor = decor
    -- 兩條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；能量條那一端讓出 curhp（只有大框）
    local HP, MP = s.pb - s.pt, s.mb - s.mt
    local hx = g.L(g.pb)
    local hw = g.R(g.pt) - hx
    local mx = g.L(g.mb)
    local mw = g.R(g.mt) - (s.curhp or 0) - mx
    -- 數字：「%」右緣 ＝ R(基線)、左緣 ＝ R(基線) − 它的字寬 pctW；數字右緣 ＝「%」左緣 ＋ 0.6（兩個字串之間不留縫）。
    -- 兩條都靠右對齊 ⇒ 文字框寬不影響位置，只要放得下：計畫給的框寬（「%」＝ 字寬、數字 40）剛好等於思源黑體量的字寬，
    -- 換成字比較寬的字型（玩家自己換字型、別的語系的預設字型）單行放不下就被截成「…」⇒ 往左放寬：「%」2 倍、數字 1.4 倍。
    -- 兩條都 justifyV BOTTOM、文字框下緣照各自的字級算（Ow.Row）⇒ 基線對齊。掛在血條的文字上（座標相對血條 TOPLEFT：
    -- x ＝ 框 x − 血條 x、y ＝ 血條頂列 − 文字框頂列，正的＝在條的上方）；MiniBuild 從這裡找主框百分比的字級
    local pctR = g.R(g.base)
    local numR = pctR - s.pctW + 0.6
    local nTop, nH = Ow.Row(g.base, s.num)
    local pTop, pH = Ow.Row(g.base, s.pct)
    local hpTexts = {
        TextDef{ pattern = "[perchp]", x = numR - s.numW - hx, y = g.pt - nTop, w = s.numW, h = nH, size = s.num,
                 justifyH = "RIGHT", justifyV = "BOTTOM" },
        TextDef{ pattern = "%", x = pctR - 2 * s.pctW - hx, y = g.pt - pTop, w = 2 * s.pctW, h = pH, size = s.pct,
                 justifyH = "RIGHT", justifyV = "BOTTOM" },
    }
    if s.curhp then
        -- 目前血量：能量條那一列的數字那一側，右緣 ＝ R(40 ＋ v)、文字框列 34..46（＋ v，中線 40 ≈ 能量條中線 39）。
        -- 框寬 44：能量條讓出 40（「1240萬」10 號約 33）、靠右對齊，往左多放一點免得換字型被截（框蓋到能量條的末端沒關係）
        local cR = g.R(40 + g.v)
        hpTexts[#hpTexts + 1] = TextDef{ pattern = "[curhp]", x = cR - 44 - hx, y = g.pt - (34 + g.v), w = 44, h = 12,
                                         size = 10, justifyH = "RIGHT", justifyV = "MIDDLE", color = Col(GRAY_TEXT) }
    end
    Put(els.hpbar, { x = hx, y = -g.pt, w = hw, h = HP, barAlpha = 1, level = 4, shape = "pips", shapeFlip = false,
                     border = false, edgeCut = true, pipRim = Ow.RIM,
                     shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A, texts = hpTexts })
    -- 空格亮線要底色在 clip 裡 ⇒ 拿掉獨立底色框；寫 false 不寫 nil（理由見 PixelBars：預設 bgLevel 2 會被 MergeDefaults 補回來）
    els.hpbar.bgLevel = false
    Put(els.mpbar, { x = mx, y = -g.mt, w = mw, h = MP, texts = {}, level = 3, shape = "slant", shapeFlip = false,
                     border = false, shadow = "hard", shadowOffset = Ow.SHADOW_D, shadowAlpha = Ow.SHADOW_A })
    return hx, hw
end

-- 名字：x 起、寬到「數字的「100」再留 6」之前：寬 ＝ (R(基線) − pctW) − n100 − 6 − x
--   例：浮空大框玩家 (216.4 − 10.45) − 36.52 − 6 − 54.6 ＝ 108.83；目標（籤後面）x 37 ⇒ 81.19
function Ow.Name(s, g, pattern, x)
    local top, h = Ow.Row(g.base, s.name)
    return TextDef{ pattern = pattern, x = x, y = -top, w = (g.R(g.base) - s.pctW) - s.n100 - 6 - x, h = h, size = s.name,
                    justifyH = "LEFT", justifyV = "BOTTOM" }
end

function Ow.Big(u, unitKey, panel)
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local s = narrow and Ow.SPEC.narrow or Ow.SPEC.big
    local g = Ow.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    Put(u.frame, { w = g.W, h = g.H })
    local hx, hw = Ow.Core(u, s, g, panel, right)
    local texts = {}
    local nx = g.L(g.base)
    if right and not narrow then
        -- 等級白籤：底 ＝ 基線 ＋ 1、高 12、寬 24，左斜邊貼著 L（底左角 ＝ L(底)）；名字接在籤後面 4
        --   浮空目標 L(16) ＝ 14.76 − K·16 ＝ 9 ⇒ (9, −4)、名字 x 37；底板目標 L(19) ＝ 24.72 − K·19 ＝ 17.88 ⇒ (17.88, −7)、名字 45.88
        local cb = g.base + 1
        local cx = g.L(cb)
        texts[#texts + 1] = TextDef{ pattern = "[level]", x = cx, y = -(cb - 12), w = 24, h = 12, size = 10,
                                     justifyH = "CENTER", justifyV = "MIDDLE", color = Col(Ow.CHIP_INK), flags = "",
                                     box = true, boxStyle = "chip", boxPad = 0 }
        nx = cx + 24 + 4
        texts[#texts + 1] = Ow.Name(s, g, "[name][difficulty:classification]", nx)
    else
        texts[#texts + 1] = Ow.Name(s, g, "[name]", nx)
    end
    texts[#texts + 1] = StatusText(unitKey, hx, -g.pt, hw, s.pb - s.pt, narrow and 10 or 11)
    els.texts = texts
    -- 施法條：BigTail 先照矩形排（x／w 照血條，蓋住名字列到能量條底：浮空列 1..mb、底板往下 v；專注走 FocusCastbar），
    -- 下面再改成斜切（Styles.SlantCastbar）。
    -- 團標跨在頭像可見頂邊（K·H..PW）的正中：(K·46 ＋ 52) ÷ 2 − 10 ＝ 24.28（目標側 168 ＋ 24.28 ＝ 192.28）。
    -- 觀察按鈕（只有目標）放左邊外側（OuterIcons 預設；右上角給團標了，預設關，見 STYLE_FORCE.target）
    BigTail(u, unitKey, g.W, g.H, { cx = hx, cw = hw, cy = -(1 + g.v), ch = s.mb - 1,
                                    rtx = g.px + (K * s.H + s.PW) / 2 - 10 })
    -- 施法條改斜切（2026-12-01 使用者指定，Styles.SlantCastbar）：
    --   大框／寵物：同一塊列（1 ＋ v .. mb），矩形改成內容的「/」平行四邊形：x ＝ L(mb)、w ＝ R(1 ＋ v) − x
    --     ⇒ 兩條斜邊疊在 L／R 上（例：浮空大框玩家 L(41) ＝ 45.24、R(1) ＝ 221.44 ⇒ w 176.2；目標 L(41) ＝ 0、R(1) ＝ 176.2）
    --   專注：照 FocusCastbar 的位置（框上方 2、高 14）改斜切；兩端走斜線格（Styles.LatticeSpan，2026-12-02 照六角那款：
    --     「施法的左右都要切齊」）：原本整個框寬 0..150 ⇒ 浮空 11.88..124.28、底板 20.4..123.36（頭像在框內、不凸出框頂，條在框上方蓋不到）
    if els.castbar then
        if unitKey == "focus" then
            local x1, x2 = Styles.LatticeSpan(els.hpbar, 2, 2 + 14, K)
            Styles.SlantCastbar(els.castbar, x1, 2 + 14, x2 - x1, 14, true)
        else
            local cx = g.L(g.mb)
            Styles.SlantCastbar(els.castbar, cx, -(1 + g.v), g.R(1 + g.v) - cx, s.mb - 1, narrow)
        end
    end
end

function Ow.Party(u, panel)
    local els = u.elements
    local s = Ow.SPEC.party
    local g = Ow.Lay(s, false, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local hx, hw = Ow.Core(u, s, g, panel, false)
    -- 職責 10 見方：左緣 L(基線)、底在基線 ＋ 1（浮空 (37.4, −1)、底板 (39.4, −3)）；名字接在後面 12
    local rx = g.L(g.base)
    Icon(els, "role", rx, -(g.base - 9), 10)
    els.texts = {
        Ow.Name(s, g, "[name]", rx + 12),
        StatusText("party", hx, -g.pt, hw, s.pb - s.pt, 10),
    }
    -- 施法條蓋住名字列＋兩條（x／w 照血條、浮空列 0..29、底板 2..31）
    PartyTail(u, g.H, { cx = hx, cw = hw, cy = -g.v, ch = s.mb })
    -- 施法條改斜切（Styles.SlantCastbar）：同一塊列（v .. mb），x ＝ L(mb)、w ＝ R(v) − x；施法目標在條內（格距小，條上方放不下）
    if els.castbar then
        local cx = g.L(g.mb)
        Styles.SlantCastbar(els.castbar, cx, -g.v, g.R(g.v) - cx, s.mb, true, true)
    end
    -- 隊長與團標收進斜頭像的可見區（浮空；底板款整個往下 v）：左斜邊 x_l(y) ＝ K(30 − y)、右斜邊 x_r(y) ＝ 34 − K·y
    --   隊長 10 見方列 1..11：12 ≥ x_l(1) ＝ 10.44、22 ≤ x_r(11) ＝ 30.04
    --   團標 14 見方列 15..29：7 ≥ x_l(15) ＝ 5.4、21 ≤ x_r(29) ＝ 23.56
    Icon(els, "leader", 12, -(1 + g.v), 10)
    Icon(els, "raidtarget", 7, -(15 + g.v), 14)
end

-- 「某某的目標」（MiniBuild 的最後面叫，只有主框是鬥陣特攻才進來）：MiniBuild 照抄了主框條的 y／h、斜格、硬陰影、
-- 文字那一行的位置；這裡只重算兩條與文字的 x／w，補抄 MiniBuild 沒抄的新鍵，底板款補底板。浮空／底板從主框表 host 判斷
-- （Ow.IsPanel：底板上緣那條白線只有 B 款有）——Styles.Build 傳了 choices 的話，主框就是同一份 choices 建出來的
-- 列（往下為正，從 MiniBuild 的結果讀）：血條 pt..pb、能量條 mt..mb、名字那一行的底 nb；W、H ＝ 這個框的寬高
--   浮空：L(y) ＝ K(mb − y)、R(y) ＝ W − K(y − pt)（兩條斜線通過框的兩個角落：左下 (0, mb)、右上 (W, pt)）
--   底板：底板 decor (0, 0, W, H)「/」＋ 上緣白線；L(y) ＝ K(H − y) ＋ 5、R(y) ＝ W − K·y − 5（底板兩邊往內 5）
--   條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；名字 x ＝ L(nb)；百分比右緣 ＝ 浮空 W − 1、底板 R(nb)；名字寬讓出百分比
--   驗算：目標的目標（120 寬、主框浮空大框）血條 x ＝ K·7 ＝ 2.52、w ＝ 120 − 2.52 ＝ 117.48；能量條 x 0、w ＝ R(37) ＝ 120 − K·17 ＝ 113.88
-- 鬥陣特攻兩款的「某某的目標」放不下百分比時（Ow.MiniFix／OwHex.MiniFix）：留著、預設關。
--   MiniBuild 給的是壓在血條裡的那種（窄框，y ≤ 0）⇒ 寬改成重算過的血條寬、右緣讓開右斜端（條半高那一列的斜邊再留 3）；
--   跟名字同一行的那種 ⇒ 文字框寬不動（靠右對齊），右緣搬到 pctR
function Styles.MiniPctOff(pct, hp, pctR, K)
    pct.enabled = false
    if (pct.y or 0) <= 0 then
        pct.w = hp.w
        pct.x = -(3 + K * (hp.h or 0) / 2)
    else
        pct.x = pctR - (pct.w or 0) - hp.x
    end
end

function Ow.MiniFix(u, host)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local hp, mp = els.hpbar, els.mpbar
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    local W, H = u.frame.w or 120, u.frame.h or 46
    local pt, pb = -(hp.y or 0), -(hp.y or 0) + (hp.h or 0)
    local mt, mb = -(mp.y or 0), -(mp.y or 0) + (mp.h or 0)
    local panel = Ow.IsPanel(host)
    local L, R
    if panel then
        L = function(y) return K * (H - y) + 5 end
        R = function(y) return W - K * y - 5 end
        u.frame.decor = Ow.PanelDecor(0, W, H)
    else
        L = function(y) return K * (mb - y) end
        R = function(y) return W - K * (y - pt) end
    end
    -- MiniBuild 沒抄的鍵：前緣切斜、空格亮線、硬陰影的透明度；不畫 1px 邊（斜切的能量條不然會補 1px 襯底）、底色放回 clip
    Put(hp, { x = L(pb), w = R(pt) - L(pb), edgeCut = hhp.edgeCut, pipRim = hhp.pipRim, shadowAlpha = hhp.shadowAlpha,
              border = false })
    hp.bgLevel = false
    Put(mp, { x = L(mb), w = R(mt) - L(mb), shadowAlpha = hmp.shadowAlpha, border = false })
    -- 文字：名字（框層、沒有底板的那條）與百分比（血條的文字）
    local name, pct
    for _, t in ipairs(els.texts or {}) do
        if not t.box and type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then name = t end
    end
    for _, t in ipairs(hp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then pct = t end
    end
    if not name then return end
    local nb = -(name.y or 0) + (name.h or 0)
    name.x = L(nb)
    local pctR = panel and R(nb) or (W - 1)
    -- 百分比的寬照 MiniBuild 的 pctW（13 號以上 46、其餘 38）
    local pw = pct and ((pct.size or 10) >= 13 and 46 or 38) or 0
    -- 名字讓出百分比之後不到 40 ⇒ 不放百分比、整行給名字（同 MiniBuild「寬度不到 90 只留名字」的道理）。
    -- 例：底板款的隊伍的目標 90 寬，名字只剩 80.3 − 38 − 12.56 ≈ 30（2026-12-01 驗收出圖：名字跟百分比疊在一起）
    -- 2026-12-02：以前是整條拿掉；改成留著、預設關（使用者：打勾就能用），名字照樣拿整行
    local off = false
    if pct and (pct.enabled == false or pctR - pw - name.x < 40) then
        off = true
        Styles.MiniPctOff(pct, hp, pctR, K)
    end
    if pct and not off then
        -- 文字框寬不動（靠右對齊），只把右緣搬到 pctR
        pct.x = pctR - (pct.w or 0) - hp.x
        name.w = pctR - pw - name.x
    else
        -- 寬度不到 90（專注的目標）只有名字：寬到 R(nb) 再留 1
        name.w = R(nb) - 1 - name.x
    end
end

------------------------------------------------------------
-- 鬥陣特攻 2（ow2）
--
-- 第二版（六角頭像）2026-12-01 使用者要「獨立一個樣式」：第一版（上面的 Ow，id ow）原樣留著，這一版是 ow2、表叫 OwHex。
-- 兩款共用同一組變體選項（Styles.OPTIONS.ow2 ＝ ow 那一份）、同一套斜格／楔形前緣（Elements/Health.lua）。
--
-- 競技 HUD 的樣子（2026-12-01 第二版，照使用者給的 OW 參考圖）。所有斜邊同一個斜率 K ＝ Shapes.SLANT_K（0.36），一律「/」、
-- **不鏡像**（像斜體字）：目標側只把頭像搬到右邊，shapeFlip 一律 false。一個樣式兩個變體（套用時彈窗挑，選項在 Styles.OPTIONS.ow；鬥陣特攻 2 共用同一份）：
--   浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板。builder 從第三個參數 choices.variant 拿
-- 長相（兩款共用）：
--   頭像：尖頂六角形（shape "hex"，Elements/Portrait.lua）；第三版起走 3D、頭頂凸出六角頂（mode "3d" ＋ popout，
--     模型框靠錨點切）。第五版：模型框寬 ＝ 頭像寬 × 0.7、置中（2026-12-02 改 × 1），上緣往上 popout、下角藏在環帶裡（Shapes.HexModelBox）；
--     底色 ＝ 單位色 0.25（bgColor "unit"）；鏡頭 zoom 0.9、上下 −0.05＋種族×性別表（raceCam）。外面一圈六角環＋框外柔光（ring "hex"），
--     環與光都是職業色（ringColor "unit" ＝ 跟著血條填充色，單位色登記；秘密色只傳不讀）。
--     環的垂直粗細 ＝ 0.07 × 外框高、柔光每邊凸出 0.1 × 外框高（Core/Shapes.lua 的 HEX_RING／HEX_GLOW_PAD）
--   等級：六角下半的小牌（boxStyle "badge"：深色底、淺色 1px 邊、白字），第五版往上壓住模型框下緣那一刀；名牌裡不放等級
--   名牌：白底「/」斜牌（boxStyle "chip"）、深色字、只放名字（目標側 [name][classification]，不用難度色：白底上看不見）；
--     窄框／隊伍的名牌右端放深色的百分比（大號數字＋小號「%」）；隊伍的職責圖示在名牌最前面
--   數字（只有大框）：大號 [curhp] ＋ 小號「 / [maxhp]」，兩個字串、接縫固定（大字靠右對齊到接縫、小字從接縫往右），基線對齊
--     百分比（2026-12-02）：浮空款在同一行的右端一條 [perchp]%（11 號、右緣 ＝ 內容右界 R(基線) ＋ 2，OwHex.BigPct）；
--     底板款那一行放不下 ⇒ 在名牌右端（同窄框，OwHex.PlatePct）
--   血條：10 格斜格（shape "pips"，Core/Shapes.lua）、斜的前緣（edgeCut，Elements/Health.lua）、空格上緣白線（pipRim）、
--     格子底下硬陰影往右下 1、alpha 0.45；不畫 1px 邊（border ＝ false）
--   能量條：同斜率的細條（shape slant）、前緣一顆發光的亮點（spark，Elements/Power.lua）、硬陰影同上
--   橘色細斜條（frame.decor、shape slant、固定 OW 橘、層級 3）：浮空款在兩條的頭像側、跟條平行；底板款就是底板靠頭像那一側的邊
--   B 款底板（frame.decor，**不是** frame.panel ⇒ 不進視覺框體，光暈與滑鼠框只框兩條）：深色「/」平行四邊形 alpha 0.72、
--     層級 0；上緣一條 1 實體像素白線 alpha 0.22（decor 的 hairline）、層級 1
-- 座標（y 往下為正寫在註解裡，元件座標是負的）：
--   六角外框 (hx, hy, Wo, Ho)：Wo ＝ Ho × cos30°；頭像矩形 ＝ 外框的內六角（× HEX_RING_INNER）每邊再多 HEX_OVERLAP（Shapes.HexPortraitSize）
--   內容夾在兩條斜線之間（斜率都是 K）：L(y) 左界、R(y) 右界。
--     名牌 x ＝ L(名牌底)、w ＝ R(名牌頂) − x；斜格、能量條同（x ＝ L(條底)、w ＝ R(條頂) − x ⇒ 兩個斜端剛好貼在線上）
--   浮空：頭像側那條通過「六角外框側邊 ± gap、能量條底那一列」；遠端那條：玩家側通過 (W, 1)、目標側通過 (0, 能量條底)
--     玩家側 L(y) ＝ Wo ＋ gap ＋ K(mb − y)、R(y) ＝ W − K(y − 1)；目標側 R(y) ＝ (hx − gap) − K(y − 1)、L(y) ＝ K(mb − y)
--     橘條：兩條那一段（列 ht..mb）、跟條的頭像側斜端隔 accA、寬 2
--   底板：框高 ＋ 2v（內容整個往下 v）。底板頭像側邊 N：玩家側通過 (Wo ＋ 2, 框底)、目標側通過 (hx − 2, 框頂)（六角外框側邊往外 2）；
--     遠端邊 P 通過框角（玩家側 (W, 0)、目標側 (0, 框高)）；內容 L／R ＝ N 往內（2 ＋ inB）、P 往內 far；橘條 ＝ N 往內 2
-- 算出來的數字（OwHex.Lay 照上面的式子算；大框 220 寬，玩家側／目標側）。第四版（2026-12-01）六角外框高 68（＝ 框高），
-- 寬 68 × cos30° ＝ 58.89，內容（名牌頂..能量條底 51 高）垂直置中 ⇒ 整塊往下 dy 6.5；內容離六角照舊 gap 6：
--   浮空 220 × 68：六角外框 (0, 0, 58.89, 68)／(161.11, …)；L ＝ 64.89 ＋ K(59.5 − y)／K(59.5 − y)、R ＝ 220 − K(y − 7.5)／155.11 − K(y − 7.5)
--     頭像 (4.26, −4.92, 50.37, 58.16)／(165.37, …)；3D 模型框（寬 1，2026-12-02）x 29.45 ± 25.18 ＝ 4.27..54.63／165.37..215.73、
--       列 −26.08..52.09（頭像頂 4.92 往上 31、往下 HexModelBox 47.17）
--     名牌 (77.85, −8.5, 141.79, 15)／(12.96, …)；斜格 (66.69, −43.5, 140.35, 11)／(1.8, …)；能量 (64.89, −56.5, 137.47, 3)／(0, …)
--     橘條 (59.89, −43.5, 7.76, 16)／(139.39, …)；等級牌（模型寬 1）(18.44, −50.09, 22, 12)／(179.56, …)；數字接縫 133.37／68.48、基線 41.5
--   底板 220 × 74（六角往下 3）：底板 (60.89, 0, 159.11, 74)／(0, …)；橘條 (60.89, 0, 28.64, 74)／(130.47, …)；
--     名牌 (83.99, −11.5, 125.87, 15)／(23.1, …)；斜格 (72.83, −46.5, 124.43, 11)／(11.94, …)；能量 (71.03, −59.5, 121.55, 3)／(10.14, …)
--   窄框 150 × 48（底板 54）、隊伍 160 × 42（底板 46）同一套式子，參數見 OwHex.SPEC
-- 凸出框外：
--   * 六角的柔光每邊凸出 0.1 × 外框高（大框 6.8、窄框 4.8、隊伍 4.2）；目標側貼在右側的「某某的目標」往外推 8（SHAPE_ANCHOR.ow2）
--   * 頭頂（第三版起）：凸出框頂 prot ＝ popout −（頭像矩形頂離框頂）：第四版浮空大框 26.08、窄框 18.7、隊伍 16.18（底板款再少 v）。
--     讓位：首領的減益列右緣改到六角左邊（BossFix）、專注的施法條只到內容區、寵物與隊伍的減益列往上讓（寵物的目標跟著抬）、
--     玩家的減益列（預設關）往上讓、目標的減益圖示縮到整排不伸到六角上方、團標搬到六角外側的下角、
--     玩家的休息／戰鬥與隊長圖示搬到六角左外側（見 Big）
-- 層級：底板 0、白線 1、柔光 1（頭像的子框，Elements/Portrait.lua）＜ 驅散光暈 2、能量條 2（不重疊：光暈在框體外）＜ 能量條亮點 3、
--   橘條 3 ＜ 血條 4 ＜ 頭像框（非方形頭像墊到細線之上 ≈ 20；單位色底、環頂上的「∧」在它自己的 OVERLAY）＜ 3D 模型框（頭像框的子框、
--   同層，畫在父框的貼圖之上 ⇒ 頭擋在「∧」前面）＜ 環的其餘（兩條側邊＋下面的「V」，頭像 ＋ 1 的子框，壓在模型上）＜
--   文字覆蓋層（等級牌 level 22）、小圖示（團標）。
-- 計畫沒寫、這裡定的：
--   * 頭像矩形比內六角每邊多 HEX_OVERLAP 0.5（環的內緣壓進頭像，不露縫）⇒ 環的外框剛好是上表的六角外框
--   * 頭像不帶硬陰影（六角外面已經有柔光）
--   * 名牌上的百分比：基線 ＝ 名牌底 − (名牌高 − 數字字高) ÷ 2（數字字高 ＝ CAP × 字級）⇒ 數字在名牌裡垂直置中
--   * 數字與「%」、「目前 / 最大」的文字框都往外放寬（靠右／靠左對齊，位置不變，換字型時不被截成「…」）
-- ⚠ 這支檔的 main chunk 貼著 Lua 200 個 local 的上限：常數與函式全部收進這一張表，不開新的檔案層 local
------------------------------------------------------------
local OwHex = {
    ORANGE = { r = 0.976, g = 0.620, b = 0.102, a = 1 },        -- OW 橘（249, 158, 26）：唯一的固定點綴色
    NAVY   = { r = 0.11, g = 0.13, b = 0.20, a = 1 },           -- 頭像底（第五版起改單位色，見 BG_ALPHA；bgColor 拿掉時的退路）
    BG_ALPHA = 0.25,                                            -- 頭像底：單位色（跟著血條填充色）、不透明度 0.25
    -- 鏡頭通用值（3D 頭頂凸出）：縮放 0.9、上下 −0.05（模型空間；SetPosition 的 z）；種族×性別差很多 ⇒ 頭像開 raceCam，
    -- 逐種族的值見 Elements/Portrait.lua 的 RACE_CAM（待實機校正，/muf cam）
    ZOOM = 0.9, CAM_Y = -0.05,
    PANEL  = { r = 0.043, g = 0.051, b = 0.075, a = 0.72 },     -- B 款的深色斜底板
    HAIR   = { r = 1, g = 1, b = 1, a = 0.22 },                 -- B 款底板上緣的白線
    INK    = { r = 0.09, g = 0.10, b = 0.12, a = 1 },           -- 白底名牌上的字（名字、百分比）
    WHITE  = { r = 1, g = 1, b = 1, a = 1 },                    -- 等級牌的字
    MAXHP  = { r = 0.84, g = 0.85, b = 0.89, a = 1 },           -- 「 / 最大血量」的小字
    PLATE_ALPHA = 0.94,                                         -- 名牌的白底
    SHADOW_D = 1, SHADOW_A = 0.45,                              -- 硬陰影往右下 1、alpha 0.45（兩條）
    RIM = 0.16,                                                 -- 空格上緣白線的 alpha
    -- 字型下降部 ÷ 字級：思源黑體 ascender 1.058／descender 0.262 ⇒ 0.262 ÷ 1.32 ≈ 0.2（行高照 asc ＋ desc 縮放的話）。
    -- ⚠ 未實機：萬一遊戲是照 em 縮放（行高 ＝ 字級），下降部就是 0.262 ⇒ 整組只改這個常數
    DESC = 0.2,
    LINE = 1.35,                                                -- 文字框高 ＝ 字級 × 1.35
    CAP = 0.73,                                                 -- 阿拉伯數字的字高 ÷ 字級（名牌上的百分比照這個置中）
    -- 大框的「目前 / 最大」：[curhp] 18 號白字、「 / [maxhp]」10 號；接縫 ＝ L(基線) ＋ 62（「1240萬」18 號約 58 寬）
    -- 2026-12-04：「 / [maxhp]」10 ⇒ 9 號、右端的百分比 11 ⇒ 10 號（BIGPCT）。實機（思源黑體）「 / 100萬」10 號 43 寬、「100%」11 號 30.4 寬
    --   ⇒ 62.5 ＋ 43 ＋ 30.4 ＝ 135.9，內容那一行 136.4：兩條剛好相碰（使用者截圖「/ 100萬100%」）。改完 62.5 ＋ 38.7 ＋ 27.6 ＝ 128.8 ⇒ 隔 7.6；
    --   最大血量四位數（「 / 1240萬」9 號 ≈ 43.9）還隔 2.4。離線出圖的字型比較窄，這個碰撞圖上看不到——寬度照實機量的算
    CUR = 18, MAX = 9, JOIN = 62,
    -- 大框數字那一行右端的百分比（2026-12-02 使用者要的，玩家／目標／首領）：[perchp]% 一個字串、11 號白字照預設描邊
    -- 2026-12-04 改 10 號（跟「 / 最大」隔開，算式見上面 MAX）
    -- 同日再往右挪 2（BIGPCT_OUT，使用者指定）：右緣 ＝ R(基線) ＋ 2 ⇒ 平常隔 9.6、最大血量千萬級（四位數＋萬）隔 4.4。
    --   斜線「/」往上是往右走的，字身那幾列的 R 本來就比基線那一列靠右（字中線約 ＋1.6）⇒ 視覺上還貼著斜邊；
    --   目標側右緣 144.87，橘條在基線下面（列 ht 起）、六角 161.11 起，碰不到
    -- 同日定案（使用者看了幾組出圖後選的「18／9／11＋空白縮 3」）：百分比回到 11 號（比 10 號好讀），多佔的 2.7 從
    --   大數字與「 / 最大」之間那塊空白拿：實機那塊約 6.2（大數字墨水右緣在接縫內 2.5 ＋ 0.5 ＋ 開頭空白與字距 3.2），
    --   「 / 最大」的文字框左緣從 J ＋ 0.5 改成 J − 2.5（MAX_IN 3；壓進大數字文字框的那 2.5 是它右邊的留白）⇒ 剩約 3.2。
    --   大數字與接縫不動；間距跟 10 號那版一樣（平常約 10、千萬級仍有小縫）。
    --   試過不採用的：最大血量也回 10 號（千萬級相貼／重疊）、整組左移（千萬級的大數字貼到血條左端）
    BIGPCT = 11, BIGPCT_OUT = 2, MAX_IN = 3,
    -- 窄框／隊伍名牌右端的百分比：[perchp] 11 號＋「%」7.7 號；N100 ＝「100」的字寬 ÷ 字級（1.74）、PCTW ＝「%」÷ 字級（0.95）
    PCT = 11, PCTS = 7.7, N100 = 1.74, PCTW = 0.95,
    -- 參數（y 往下為正；W ＝ 框寬、H ＝ 浮空框高、Ho ＝ 六角外框高（寬 ＝ Ho × cos30°）、hy ＝ 六角外框頂；
    --   gap ＝ 浮空時六角外框側邊 → 條的頭像側斜線（量在能量條底那一列）；accA ＝ 浮空時橘條跟條的縫（橘條寬 2）；
    --   pt、ph ＝ 名牌頂與高；base ＝ 數字基線（只有大框）；ht..hb 斜格、mt..mb 能量條；
    --   v ＝ 底板款內容往下挪；inB ＝ 底板款橘條 → 條；far ＝ 底板遠端邊 → 條；bw × bh ＝ 等級牌；name ＝ 名字字級；lv ＝ 等級字級；
    --   pop ＝ 頭頂凸出量（頭像的 popout：3D 模型框的上緣 ＝ 頭像矩形頂往上 pop，Elements/Portrait.lua））
    -- 第三版（2026-12-01）：六角外框高 ＝ 框高（浮空款 hy 0，撐滿框高；底板款照舊往下 v）、頭像走 3D、頭頂凸出 pop。
    -- 第四版（2026-12-01 使用者看了實機截圖：六角太小、頭被切平）：
    --   六角外框高放大到「名牌＋數字＋血格」那一塊的約 1.3 倍：大框 68、窄框 48、隊伍 42（框高跟著，框寬不變）；
    --   內容那一塊（列 pt..mb，相對位置照舊）在六角旁邊垂直置中（OwHex.Lay 的 dy）；
    --   pop ＝ 0.45 × 外框高取整（大框 30.6 ⇒ 31、窄框 21.6 ⇒ 22、隊伍 18.9 ⇒ 19）：模型框上緣高一點，帽子、角不會被切平；
    --   等級牌跟六角等比例放大（× 68 ÷ 54 ≈ 1.26：18 × 10 ⇒ 22 × 12、字 9 ⇒ 11；窄框 × 1.2：14 × 8 ⇒ 17 × 10、字 7.5 ⇒ 9；
    --     隊伍 × 1.17：16 × 9、字 8.5）
    SPEC = {
        big    = { W = 220, H = 68, Ho = 68, hy = 0, pop = 31, gap = 6, accA = 3, pt = 2, ph = 15, base = 35,
                   ht = 37, hb = 48, mt = 50, mb = 53, v = 3, inB = 4, far = 6, bw = 22, bh = 12, name = 12, lv = 11 },
        narrow = { W = 150, H = 48, Ho = 48, hy = 0, pop = 22, gap = 5, accA = 2.5, pt = 2, ph = 13,
                   ht = 18, hb = 28, mt = 31, mb = 34, v = 3, inB = 3.5, far = 5, bw = 17, bh = 10, name = 10.5, lv = 9 },
        party  = { W = 160, H = 42, Ho = 42, hy = 0, pop = 19, gap = 5, accA = 2.5, pt = 2, ph = 12,
                   ht = 17, hb = 26, mt = 29, mb = 32, v = 2, inB = 3.5, far = 5, bw = 16, bh = 9, name = 10.5, lv = 8.5 },
    },
    ACC_B = 2,          -- 底板款：底板的頭像側邊離六角外框側邊 2（橘條就是那條邊往內 2）
}

-- 一行字（justifyV BOTTOM）：基線 base（往下為正的列）、字級 size ⇒ 文字框下緣 ＝ base ＋ DESC × size、框高 ＝ LINE × size。
-- 回傳文字框的頂（往下為正的列）與高。例：大框目前血量 18 號 ⇒ 下緣 35 ＋ 3.6 ＝ 38.6、高 24.3、頂 14.3
function OwHex.Row(base, size)
    local h = OwHex.LINE * size
    return base + OwHex.DESC * size - h, h
end

-- 版面的線與列：s ＝ OwHex.SPEC 的一份、right ＝ 頭像在右（目標側）、panel ＝ 底板款。回傳 g：
--   W、H（框高，底板款 ＋ 2v）、Wo／Ho、hx／hy（六角外框左上，hy 往下為正）、L／R／A（內容左界、右界、橘條左緣，y 的函式）、
--   P／N（底板的遠端邊與頭像側邊，只有底板款）、pt／pb／ht／hb／mt／mb／base（已經往下挪 dy ＋ v 的列）
-- 第四版：內容那一塊（列 pt..mb）在框裡垂直置中 ⇒ 整塊往下挪 dy ＝ (框高 − (mb − pt)) ÷ 2 − pt
--   （大框 (68 − 51) ÷ 2 − 2 ＝ 6.5、窄框 (48 − 32) ÷ 2 − 2 ＝ 6、隊伍 (42 − 30) ÷ 2 − 2 ＝ 4）；浮空款的兩條斜線跟著往下 dy
function OwHex.Lay(s, right, panel)
    local K = ns.Shapes.SLANT_K
    local v = panel and s.v or 0
    local W = s.W
    local HB = s.H + 2 * v
    local Wo = s.Ho * ns.Shapes.HEX_C30
    local hx = right and (W - Wo) or 0
    local dy = (s.H - (s.mb - s.pt)) / 2 - s.pt
    local o = dy + v
    local g = { W = W, H = HB, v = v, dy = dy, Wo = Wo, Ho = s.Ho, hx = hx, hy = s.hy + v,
                pt = s.pt + o, pb = s.pt + s.ph + o, ht = s.ht + o, hb = s.hb + o, mt = s.mt + o, mb = s.mb + o,
                base = s.base and (s.base + o) or nil }
    if not panel then
        if right then
            -- 目標側：頭像側 R 通過 (hx − gap, 1 ＋ dy)；遠端 L 通過 (0, mb ＋ dy)；橘條在 R 外面 accA
            local near = hx - s.gap
            g.R = function(y) return near - K * (y - 1 - dy) end
            g.L = function(y) return K * (s.mb + dy - y) end
            g.A = function(y) return g.R(y) + s.accA end
        else
            -- 玩家側：頭像側 L 通過 (Wo ＋ gap, mb ＋ dy)；遠端 R 通過 (W, 1 ＋ dy)；橘條在 L 外面 accA（右緣離 L accA、寬 2）
            local near = Wo + s.gap
            g.L = function(y) return near + K * (s.mb + dy - y) end
            g.R = function(y) return W - K * (y - 1 - dy) end
            g.A = function(y) return g.L(y) - s.accA - 2 end
        end
    else
        local acc = OwHex.ACC_B
        if right then
            -- 底板頭像側邊 N 通過 (hx − 2, 0)、遠端邊 P 通過 (0, HB)；橘條 ＝ N 往內 2；內容 R ＝ N − 2 − inB、L ＝ P ＋ far
            g.N = function(y) return hx - acc - K * y end
            g.P = function(y) return K * (HB - y) end
            g.A = function(y) return g.N(y) - 2 end
            g.R = function(y) return g.N(y) - 2 - s.inB end
            g.L = function(y) return g.P(y) + s.far end
        else
            -- 底板頭像側邊 N 通過 (Wo ＋ 2, HB)、遠端邊 P 通過 (W, 0)；橘條就是 N 往內 2；內容 L ＝ N ＋ 2 ＋ inB、R ＝ P − far
            g.N = function(y) return Wo + acc + K * (HB - y) end
            g.P = function(y) return W - K * y end
            g.A = g.N
            g.L = function(y) return g.N(y) + 2 + s.inB end
            g.R = function(y) return g.P(y) - s.far end
        end
    end
    return g
end

-- 底板（B 款）：x ＝ 左邊那條在框底的 x、w ＝ 右邊那條在框頂的 x − x，整個框高；上緣白線 ＝ 底板頂邊（x ＋ K·H 起、寬 w − K·H）。
-- 回傳兩塊 decor（底板 0、白線 1）
function OwHex.PanelDecor(x, w, H)
    local K = ns.Shapes.SLANT_K
    return {
        { x = x, y = 0, w = w, h = H, shape = "slant", flip = false, color = Col(OwHex.PANEL), level = 0 },
        { x = x + K * H, y = 0, w = w - K * H, h = 1, hairline = true, color = Col(OwHex.HAIR), level = 1 },
    }
end

-- 主框是不是底板款：底板的上緣白線（hairline）只有 B 款有（「某某的目標」從主框表判斷，見 MiniFix）
function OwHex.IsPanel(u)
    for _, d in ipairs(type(u.frame.decor) == "table" and u.frame.decor or {}) do
        if type(d) == "table" and d.hairline == true then return true end
    end
    return false
end

-- 白底斜名牌（boxStyle "chip"）：深色字、不描邊、靠左；padL 讓開左斜邊（＋ 職責圖示）、padR 讓開右斜邊（＋ 百分比）
function OwHex.Plate(pattern, p, size, padL, padR)
    return TextDef{ pattern = pattern, x = p.x, y = -p.top, w = p.w, h = p.h, size = size,
                    justifyH = "LEFT", justifyV = "MIDDLE", color = Col(OwHex.INK), flags = "",
                    box = true, boxStyle = "chip", boxAlpha = OwHex.PLATE_ALPHA, boxPad = 0, boxPadL = padL, boxPadR = padR }
end

-- 頭像（六角＋環＋柔光）、等級牌、裝飾（橘條／底板）、兩條。回傳 c：
--   hx／hw 血條、mx 能量條的 x、plate ＝ 名牌矩形 { x, top, w, h }、texts ＝ 框層文字（目前只有等級牌）
function OwHex.Core(u, s, g, panel, right)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    -- 頭像：環的外框 ＝ 六角外框 (hx, hy, Wo, Ho)；頭像矩形 ＝ 內六角每邊多 HEX_OVERLAP（Shapes.HexPortraitSize），中心對齊
    --   例（第四版）：大框 Wo 58.89 × Ho 68 ⇒ 頭像 58.89 × 0.8383 ＋ 1 ＝ 50.37、68 × 0.8383 ＋ 1 ÷ cos30° ＝ 58.16 ⇒ (4.26, −4.92)
    -- 第三版：頭像走 3D、頭頂凸出（popout ＝ pop，Elements/Portrait.lua 用模型框的錨點切）。
    -- 第五版（2026-12-01 實機：模型太大塞滿六角、肩膀蓋掉框、帽子被切平、六角下半一塊黑）：
    --   模型框改窄（頭像寬 × 0.7、置中；2026-12-02 使用者改回 × 1）、下角藏在環帶裡（Shapes.HexModelBox）；環只有頂上的「∧」在模型後面；
    --   底色改單位色 0.25（bgColor "unit"、bgAlpha）；鏡頭 zoom 0.9、上下 −0.05，raceCam 開（種族×性別表，見 Portrait.lua）
    -- 凸出框頂的量 prot ＝ pop −（頭像矩形頂離六角外框頂 (Ho − ph) ÷ 2）− 六角外框頂 hy（模型框上緣沒變，第五版同第四版）：
    --   頭像高 ＝ Ho × 0.8383 ＋ 1 ÷ cos30°（大框 68 ⇒ 58.16、窄框 48 ⇒ 41.39、隊伍 42 ⇒ 36.37）
    --   浮空大框 31 − (68 − 58.16) ÷ 2 − 0 ＝ 26.08、窄框 22 − 3.3 ＝ 18.7、隊伍 19 − 2.82 ＝ 16.18；底板款再少 v（23.08／15.7／14.18）
    local pw, ph = ns.Shapes.HexPortraitSize(g.Wo, g.Ho)
    local py = g.hy + (g.Ho - ph) / 2
    if els.portrait then
        Put(els.portrait, { enabled = true, x = g.hx + (g.Wo - pw) / 2, y = -py, w = pw, h = ph,
                            mode = "3d", popout = s.pop, zoom = OwHex.ZOOM, rotation = 0, modelOffsetX = 0,
                            modelOffsetY = OwHex.CAM_Y, raceCam = true,
                            shape = "hex", shapeFlip = false, ring = "hex", ringColor = "unit",
                            border = false, bg = Col(OwHex.NAVY), bgColor = "unit", bgAlpha = OwHex.BG_ALPHA, level = 3 })
    end
    local prot = math.max(0, s.pop - py)
    -- 等級牌：中心對齊六角；第五版往上壓住 3D 模型框下緣那一刀的中間：牌頂 ＝ 模型框下緣 − 2（Shapes.HexModelBox，從頭像矩形頂量）
    --   例（模型寬 1）：大框 4.92 ＋ 47.17 − 2 ＝ 50.09（..62.09，六角底尖 68）；窄框 3.3 ＋ 33.38 − 2 ＝ 34.68（..44.68 ＜ 48）；
    --   隊伍 2.82 ＋ 29.24 − 2 ＝ 30.06（..39.06 ＜ 42）。刀口兩側在 V 形底板後面，只有正中間比 V 線中心高的那一小段
    --   （±3.18／±2.39／±2.16）露在底板上面 ⇒ 牌寬 22／17／16 整段蓋住；兩端藏在環底下
    --   （第五版模型寬 0.7 時牌頂 53.07／36.81／31.94）
    local _, mbot = ns.Shapes.HexModelBox(pw, ph)
    local badge = TextDef{ pattern = "[level]", x = g.hx + g.Wo / 2 - s.bw / 2, y = -(py + mbot - 2),
                           w = s.bw, h = s.bh, size = s.lv, justifyH = "CENTER", justifyV = "MIDDLE",
                           color = Col(OwHex.WHITE), flags = "", box = true, boxStyle = "badge", boxPad = 0, level = 22 }
    -- 橘條：浮空在兩條那一段（列 ht..mb）、底板款整個框高（＝ 底板靠頭像那一側的邊）。矩形 x ＝ 左緣那條在矩形底的 x、
    -- 寬 ＝ 2 ＋ K × 高（例：第四版浮空大框玩家 A(59.5) ＝ 64.89 − 3 − 2 ＝ 59.89、寬 2 ＋ K·16 ＝ 7.76）
    local a0, a1 = g.ht, g.mb
    if panel then a0, a1 = 0, g.H end
    local decor = {}
    if panel then
        local left, rightEdge = right and g.P or g.N, right and g.N or g.P
        local x = left(g.H)
        decor = OwHex.PanelDecor(x, rightEdge(0) - x, g.H)
    end
    decor[#decor + 1] = { x = g.A(a1), y = -a0, w = 2 + K * (a1 - a0), h = a1 - a0, shape = "slant", flip = false,
                          color = Col(OwHex.ORANGE), level = 3 }
    u.frame.decor = decor
    -- 名牌與兩條：x ＝ L(底)、w ＝ R(頂) − x
    local plate = { x = g.L(g.pb), top = g.pt, h = s.ph }
    plate.w = g.R(g.pt) - plate.x
    local hx = g.L(g.hb)
    local hw = g.R(g.ht) - hx
    local mx = g.L(g.mb)
    local mw = g.R(g.mt) - mx
    Put(els.hpbar, { x = hx, y = -g.ht, w = hw, h = s.hb - s.ht, barAlpha = 1, level = 4, shape = "pips", shapeFlip = false,
                     border = false, edgeCut = true, pipRim = OwHex.RIM,
                     shadow = "hard", shadowOffset = OwHex.SHADOW_D, shadowAlpha = OwHex.SHADOW_A, texts = {} })
    -- 空格亮線要底色在 clip 裡 ⇒ 拿掉獨立底色框；寫 false 不寫 nil（理由見 PixelBars：預設 bgLevel 2 會被 MergeDefaults 補回來）
    els.hpbar.bgLevel = false
    -- 能量條層級 2、前緣亮點的子框在 能量條 ＋ 1 ＝ 3（Elements/Power.lua）⇒ 亮點的柔光墊在血條（4）底下，碰到斜格最下面那一列也只被格子蓋住、
    -- 不會蓋到格子上（2026-12-01 驗收：原本能量條 3、亮點 ＋2 ＝ 5，比血條高）
    Put(els.mpbar, { x = mx, y = -g.mt, w = mw, h = s.mb - s.mt, texts = {}, level = 2, shape = "slant", shapeFlip = false,
                     border = false, shadow = "hard", shadowOffset = OwHex.SHADOW_D, shadowAlpha = OwHex.SHADOW_A, spark = true })
    -- clear ＝ 框上方的光環列要往上讓多少：凸出量取整再留 1（大框 26.08 ⇒ 28、窄框 18.7 ⇒ 20、隊伍 16.18 ⇒ 18；底板款 25／17／16）
    return { hx = hx, hw = hw, mx = mx, plate = plate, texts = { badge }, prot = prot, clear = math.ceil(prot) + 1 }
end

-- 名牌右端的百分比（窄框／隊伍）：大號 [perchp] ＋ 小號「%」，深色、不描邊、文字層 11（名牌那條是 10：同層前後不保證，
-- 名牌的白底會蓋掉字）。右緣 ＝ 名牌右斜邊在名牌底那一列的 x − 2；基線 ＝ 名牌底 − (名牌高 − CAP × 字級) ÷ 2（數字垂直置中）；
-- 「%」靠右到右緣、數字靠右到「%」左緣 ＋ 0.6，兩條 justifyV BOTTOM、基線對齊（OwHex.Row）。文字框往左放寬（靠右對齊，位置不變）。
-- 回傳兩條文字、它們佔掉的寬（名字的 padR 要讓開）
function OwHex.PlatePct(p)
    local K = ns.Shapes.SLANT_K
    local pctR = p.x + p.w - K * p.h - 2
    local base = p.top + p.h - (p.h - OwHex.CAP * OwHex.PCT) / 2
    local pw, nw = OwHex.PCTW * OwHex.PCTS, OwHex.N100 * OwHex.PCT
    local numR = pctR - pw + 0.6
    local nTop, nH = OwHex.Row(base, OwHex.PCT)
    local pTop, pH = OwHex.Row(base, OwHex.PCTS)
    return {
        TextDef{ pattern = "[perchp]", x = numR - 1.4 * nw, y = -nTop, w = 1.4 * nw, h = nH, size = OwHex.PCT,
                 justifyH = "RIGHT", justifyV = "BOTTOM", color = Col(OwHex.INK), flags = "", level = 11 },
        TextDef{ pattern = "%", x = pctR - 2 * pw, y = -pTop, w = 2 * pw, h = pH, size = OwHex.PCTS,
                 justifyH = "RIGHT", justifyV = "BOTTOM", color = Col(OwHex.INK), flags = "", level = 11 },
    }, (p.x + p.w) - (pctR - pw - nw)
end

-- 大框數字那一行右端的百分比（掛在血條的文字上；hx ＝ 血條的 x）。DB 的 v36 遷移也從 Styles.Build 的結果拿這一條
function OwHex.BigPct(g, hx)
    local top, h = OwHex.Row(g.base, OwHex.BIGPCT)
    local w = 2 * (OwHex.N100 + OwHex.PCTW) * OwHex.BIGPCT
    return TextDef{ pattern = "[perchp]%", x = g.R(g.base) + OwHex.BIGPCT_OUT - w - hx, y = g.ht - top, w = w, h = h,
                    size = OwHex.BIGPCT,
                    justifyH = "RIGHT", justifyV = "BOTTOM" }
end

function OwHex.Big(u, unitKey, panel)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local narrow = NARROW[unitKey] == true
    local right = TARGET_SIDE[unitKey] == true
    local s = narrow and OwHex.SPEC.narrow or OwHex.SPEC.big
    local g = OwHex.Lay(s, right, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local c = OwHex.Core(u, s, g, panel, right)
    local p = c.plate
    local texts = c.texts
    local name = right and "[name][classification]" or "[name]"
    if narrow then
        -- 名牌右端放百分比；名字讓開它（再留 3）
        local pct, used = OwHex.PlatePct(p)
        texts[#texts + 1] = OwHex.Plate(name, p, s.name, K * p.h, used + 3)
        for _, t in ipairs(pct) do texts[#texts + 1] = t end
    else
        -- 百分比（2026-12-02 使用者要的，玩家／目標／首領）：
        --   浮空：數字那一行的右端（OwHex.BigPct，下面掛在血條的文字上）；
        --   底板：內容那一行只有 120.5 寬（浮空 136.4），「165萬 / 165萬」再接「100%」就疊在一起（差 4.5，離線出圖看到的）⇒
        --     改放名牌右端、同窄框的做法（OwHex.PlatePct：深色字壓在白底上），名字讓開它
        local platePct, used
        if panel then platePct, used = OwHex.PlatePct(p) end
        texts[#texts + 1] = OwHex.Plate(name, p, s.name, K * p.h, platePct and (used + 3) or K * p.h)
        for _, t in ipairs(platePct or {}) do texts[#texts + 1] = t end
        -- 目前 / 最大：接縫 J ＝ L(基線) ＋ 62；[curhp] 18 號白字（照預設描邊）文字框靠右、右緣 ＝ J；
        -- 「 / [maxhp]」9 號淡灰、文字框左緣 ＝ J ＋ 0.5 − 3（MAX_IN，往大數字靠）、靠左、寬到 R(基線)；兩條 justifyV BOTTOM、基線對齊（OwHex.Row）。
        -- 掛在血條的文字上（座標相對血條 TOPLEFT：x ＝ 框 x − 血條 x、y ＝ 血條頂列 − 文字框頂列）
        --   例（第四版）：浮空玩家 J ＝ L(41.5) ＋ 62 ＝ 71.37 ＋ 62 ＝ 133.37、目標 6.48 ＋ 62 ＝ 68.48
        local J = g.L(g.base) + OwHex.JOIN
        local cTop, cH = OwHex.Row(g.base, OwHex.CUR)
        local mTop, mH = OwHex.Row(g.base, OwHex.MAX)
        local cw = OwHex.JOIN + 10                                     -- 往左多放 10（靠右對齊，位置不變）
        els.hpbar.texts = {
            TextDef{ pattern = "[curhp]", x = J - cw - c.hx, y = g.ht - cTop, w = cw, h = cH, size = OwHex.CUR,
                     justifyH = "RIGHT", justifyV = "BOTTOM" },
            TextDef{ pattern = " / [maxhp]", x = J + 0.5 - OwHex.MAX_IN - c.hx, y = g.ht - mTop,
                     w = g.R(g.base) - J - 0.5 + OwHex.MAX_IN, h = mH,
                     size = OwHex.MAX, justifyH = "LEFT", justifyV = "BOTTOM", color = Col(OwHex.MAXHP) },
            -- 百分比（2026-12-02，使用者自己加了一條、指定位置：數字那一行的右端）：跟「目前 / 最大」同一條基線，
            -- 右緣 ＝ R(基線) ＋ 2（內容右界那條斜線再往右 BIGPCT_OUT，名牌與斜格的右斜端都在這條線上）、靠右對齊；文字框往左放寬（位置不變）。
            --   例：浮空玩家 R(41.5) ＝ 220 − K·34 ＝ 207.76、目標 155.11 − K·34 ＝ 142.87；內容那一行寬 136.4，
            --   字寬與間距的算式見 OwHex.MAX（2026-12-04 兩條各縮 1 號：平常隔 7.6、最大血量四位數隔 2.4）
            -- 底板款放不下，百分比在名牌上（見上面）
            (not panel) and OwHex.BigPct(g, c.hx) or nil,
        }
    end
    texts[#texts + 1] = StatusText(unitKey, c.hx, -g.ht, c.hw, s.hb - s.ht, narrow and 10 or 11)
    els.texts = texts
    -- 施法條：內容那一塊 ＝ x 從能量條左緣到名牌右緣、列從名牌頂到能量條底（BigTail 先照矩形排，下面改斜切）；專注見下面。
    -- 團標：BigTail 先照 rtx 跨在六角頂上（六角中心 − 10），玩家／目標下面再搬到六角外側的下角（頂上是頭）。
    -- 觀察按鈕（只有目標）放左邊外側（OuterIcons 預設；右上角是六角與團標，預設關，見 STYLE_FORCE.target）
    BigTail(u, unitKey, g.W, g.H, { cx = c.mx, cw = p.x + p.w - c.mx, cy = -g.pt, ch = s.mb - s.pt,
                                    rtx = g.hx + g.Wo / 2 - 10 })
    -- 施法條改斜切（2026-12-01 使用者指定，Styles.SlantCastbar）：大框／寵物同一塊（名牌頂 .. 能量條底），
    -- 原本的外接矩形 x ＝ 能量條左緣 L(mb)、w ＝ 名牌右緣 R(名牌頂) − x 剛好就是內容的「/」平行四邊形 ⇒ 斜邊疊在 L／R 上
    if els.castbar and unitKey ~= "focus" then
        Styles.SlantCastbar(els.castbar, c.mx, -g.pt, p.x + p.w - c.mx, s.mb - s.pt, narrow)
    end
    -- 頭頂凸出框頂 c.prot（見 Core）之後要讓的（第三版）：
    if unitKey == "focus" then
        -- 專注的施法條浮在框上方（FocusCastbar 的位置：框上方 2、高 14），原本整個框寬、會壓到凸出的頭 ⇒ 改斜切。
        -- 兩端走斜線格（Styles.LatticeSpan，2026-12-02 使用者：「專注目標施法也要切齊，和目標一樣」「左右都要切齊」）：
        -- 兩條斜邊接在血條／名牌的斜邊延長線上：浮空款 0..103.07 ⇒ 15.12..111.71（右上角碰到模型框左緣 111.29，
        -- 只有最上面 1.2 那一角；模型的頭在框中間）；底板款 25.16..106.69
        if els.castbar then
            local x1, x2 = Styles.LatticeSpan(els.hpbar, 2, 2 + 14, K)
            Styles.SlantCastbar(els.castbar, x1, 2 + 14, x2 - x1, 14, true)
        end
    elseif unitKey == "pet" then
        -- 框上方的減益列（y 1、從左長）在寵物的六角正上方 ⇒ 往上讓 clear（第四版浮空 1 ＋ 20 ＝ 21、底板款 1 ＋ 17 ＝ 18）；
        -- 寵物的目標（貼在寵物上方 22）照同一個量往上抬（SHAPE_ANCHOR.ow2 的 lift 20）
        Aura(els, "debuffs", { y = 1 + c.clear })
    elseif unitKey == "player" or unitKey == "target" then
        -- 團標：原本跨在六角頂上（BigTail 的 rtx），現在那裡是頭 ⇒ 改到六角外側的下角、16 見方，中心在六角外框的
        -- 下半垂直邊終點（玩家 (hx, hy ＋ 0.75·Ho) ＝ 第四版 (0, 51)、目標側 (hx ＋ Wo, …) ＝ (220, 51)；底板款往下 v），
        -- 一半壓在環與柔光上、一半在框外（玩家 −8..8：寵物貼在左邊 10 外，隔 2；目標 212..228：目標的目標在 238 起）
        local vx = right and (g.hx + g.Wo) or g.hx
        Icon(els, "raidtarget", vx - 8, -(g.hy + 0.75 * g.Ho - 8), 16)
        if unitKey == "target" then
            -- 目標的減益列（y 4、從左長、每排 8 個）會伸到六角上方、疊在冒出來的頭上 ⇒ 圖示縮到整排不超過名牌右緣：
            --   邊長 ＝ ⌊(名牌右緣 ＋ 1) ÷ 8⌋ − 1（間距 1）。第四版浮空 ⌊155.75 ÷ 8⌋ − 1 ＝ 18 ⇒ 整排 8 × 19 − 1 ＝ 151
            --   （模型從 161.11 ＋ 4.26 ＝ 165.37 起，離 14）；底板款 ⌊149.97 ÷ 8⌋ − 1 ＝ 17 ⇒ 143
            local per = tonumber(els.debuffs and els.debuffs.perRow) or 8
            local sz = math.floor((p.x + p.w + 1) / per) - 1
            Aura(els, "debuffs", { w = sz, h = sz })
        else
            -- 玩家框上方預設沒有東西（減益列預設關）；打開的話它從左長、在六角正上方 ⇒ 一樣往上讓 clear（第四版 4 ＋ 28 ＝ 32）
            Aura(els, "debuffs", { y = 4 + c.clear })
            -- 休息／戰鬥（status 14）與隊長（12）預設在框左上（−8, 10）／（7, 10），正好在冒出來的頭旁邊（實機截圖的 zzZ）⇒
            -- 搬到六角左外側、一半壓在環與柔光上：status 中心在六角左上頂點 (hx, hy ＋ 0.25·Ho)、隊長中心在左側邊的正中 (hx, hy ＋ 0.5·Ho)、
            -- 團標在左下頂點（上面）⇒ 三顆從上到下排在六角左外側：浮空大框列 10..24、28..40、43..59，x −7..7／−6..6／−8..8
            -- （寵物貼在左邊 10 外，隔 2～4）
            Icon(els, "status", g.hx - 7, -(g.hy + 0.25 * g.Ho - 7), 14)
            Icon(els, "leader", g.hx - 6, -(g.hy + 0.5 * g.Ho - 6), 12)
        end
    end
end

function OwHex.Party(u, panel)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local s = OwHex.SPEC.party
    local g = OwHex.Lay(s, false, panel)
    Put(u.frame, { w = g.W, h = g.H })
    local c = OwHex.Core(u, s, g, panel, false)
    local p = c.plate
    -- 職責 10 見方放名牌左斜邊內側：左緣 ＝ 名牌.x ＋ K·(高 − 1) ＋ 1.5（左斜邊在圖示頂那一列的 x 再留 1.5）、列 名牌頂 ＋ 1 .. ＋ 11；
    -- 名字的 padL 再讓 12
    Icon(els, "role", p.x + K * (p.h - 1) + 1.5, -(p.top + 1), 10)
    local pct, used = OwHex.PlatePct(p)
    local texts = c.texts
    texts[#texts + 1] = OwHex.Plate("[name]", p, s.name, K * p.h + 12, used + 3)
    for _, t in ipairs(pct) do texts[#texts + 1] = t end
    texts[#texts + 1] = StatusText("party", c.hx, -g.ht, c.hw, s.hb - s.ht, 10)
    els.texts = texts
    -- 施法條蓋住內容那一塊（同大框）；隊長與團標照 PartyTail 預設放框左邊外側（六角頭像沒地方收）
    PartyTail(u, g.H, { cx = c.mx, cw = p.x + p.w - c.mx, cy = -g.pt, ch = s.mb - s.pt })
    -- 施法條改斜切（Styles.SlantCastbar）：同一塊（內容的「/」平行四邊形），施法目標在條內（格距小，條上方放不下）
    if els.castbar then
        Styles.SlantCastbar(els.castbar, c.mx, -g.pt, p.x + p.w - c.mx, s.mb - s.pt, true, true)
    end
    -- 頭頂凸出框頂（第三版起）：每格上方的減益列（y 4、從左長）在六角正上方 ⇒ 往上讓 clear（第四版浮空 4 ＋ 18 ＝ 22、底板款 4 ＋ 16 ＝ 20），
    -- 直排格距跟著加 clear。自動步距（frame.autoSpacing，ns.AutoStackStep）照有開的光環列與頭頂凸出算，不用另外處理
    Aura(els, "debuffs", { y = 4 + c.clear })
    u.frame.spacing = u.frame.spacing + c.clear
end

-- 「某某的目標」（MiniBuild 的最後面叫，只有主框是鬥陣特攻才進來）：MiniBuild 照抄了主框條的 y／h、斜格、硬陰影、
-- 名字那一行的位置與名牌（主框的名字是 chip 名牌 ⇒ 這裡的名字也是 chip，但字色是預設的白字描邊）；這裡重算兩條與名牌的
-- x／w、補名牌的深色字與內距、補抄 MiniBuild 沒抄的新鍵，底板款補底板。浮空／底板從主框表 host 判斷
-- （OwHex.IsPanel：底板上緣那條白線只有 B 款有）——Styles.Build 把同一份 choices 傳給主框
-- 列（往下為正，從 MiniBuild 的結果讀）：血條 pt..pb、能量條 mt..mb、名牌 nt..nb；W、H ＝ 這個框的寬高
--   浮空：L(y) ＝ K(mb − y)、R(y) ＝ W − K(y − pt)（兩條斜線通過框的兩個角落：左下 (0, mb)、右上 (W, pt)）
--   底板：底板 decor (0, 0, W, H)「/」＋ 上緣白線；L(y) ＝ K(H − y) ＋ 5、R(y) ＝ W − K·y − 5（底板兩邊往內 5）
--   條：x ＝ L(條底)、w ＝ R(條頂) − L(條底)；名牌 x ＝ L(nb)、右緣到百分比左邊（浮空 W − 1、底板 R(nb) 再讓 pctW），
--   沒有百分比就到 R(nt)（不超過框右緣）
--   百分比照 MiniBuild 放在名牌外面右邊（白字描邊）；主框的 [perchp] 是 11 號（不到 15）⇒ MiniBuild 的百分比字級是 10
--   驗算：目標的目標（120 寬、主框浮空大框）斜格 x ＝ L(48) ＝ K·5 ＝ 1.8、w ＝ R(37) − 1.8 ＝ 118.2；能量條 x 0、w ＝ R(50) ＝ 120 − K·13 ＝ 115.32
function OwHex.MiniFix(u, host)
    local K = ns.Shapes.SLANT_K
    local els = u.elements
    local hp, mp = els.hpbar, els.mpbar
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    local W, H = u.frame.w or 120, u.frame.h or 54
    local pt, pb = -(hp.y or 0), -(hp.y or 0) + (hp.h or 0)
    local mt, mb = -(mp.y or 0), -(mp.y or 0) + (mp.h or 0)
    local panel = OwHex.IsPanel(host)
    local L, R
    if panel then
        L = function(y) return K * (H - y) + 5 end
        R = function(y) return W - K * y - 5 end
        u.frame.decor = OwHex.PanelDecor(0, W, H)
    else
        L = function(y) return K * (mb - y) end
        R = function(y) return W - K * (y - pt) end
    end
    -- MiniBuild 沒抄的鍵：斜的前緣、空格亮線、硬陰影的透明度、能量條的前緣亮點；不畫 1px 邊（斜切的能量條不然會補 1px 襯底）、
    -- 底色放回 clip
    Put(hp, { x = L(pb), w = R(pt) - L(pb), edgeCut = hhp.edgeCut, pipRim = hhp.pipRim, shadowAlpha = hhp.shadowAlpha,
              border = false })
    hp.bgLevel = false
    Put(mp, { x = L(mb), w = R(mt) - L(mb), shadowAlpha = hmp.shadowAlpha, spark = hmp.spark, border = false })
    -- 文字：名字（框層，MiniBuild 照主框給了 chip 名牌）與百分比（血條的文字）
    local name, pct
    for _, t in ipairs(els.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then name = t end
    end
    for _, t in ipairs(hp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then pct = t end
    end
    if not name then return end
    -- 名牌的列：MiniBuild 給的是那一行 ＋ 1（壓在血條最上面那 1px 上，頁籤的做法）⇒ 收 2：名牌跟斜格留 1
    local nt = -(name.y or 0)
    local nh = math.max(8, (name.h or 15) - 2)
    local nb = nt + nh
    name.h = nh
    name.x = L(nb)
    local pctR = panel and R(nb) or (W - 1)
    -- 百分比的寬照 MiniBuild 的 pctW（13 號以上 46、其餘 38）
    local pw = pct and ((pct.size or 10) >= 13 and 46 or 38) or 0
    -- 名牌讓出百分比之後不到 40 ⇒ 不放百分比、整行給名牌（同 MiniBuild「寬度不到 90 只留名字」的道理）
    -- 2026-12-02：以前是整條拿掉；改成留著、預設關（使用者：打勾就能用），名字照樣拿整行
    local off = false
    if pct and (pct.enabled == false or pctR - pw - name.x < 40) then
        off = true
        Styles.MiniPctOff(pct, hp, pctR, K)
    end
    if pct and not off then
        -- 文字框寬不動（靠右對齊），只把右緣搬到 pctR
        pct.x = pctR - (pct.w or 0) - hp.x
        name.w = pctR - pw - name.x
    else
        name.w = math.min(R(nt), W) - name.x
    end
    if name.box then
        -- 名牌：深色字、不描邊、靠左，讓開兩端的斜邊（同主框的名牌，OwHex.Plate）
        Put(name, { color = Col(OwHex.INK), flags = "", justifyH = "LEFT", boxAlpha = OwHex.PLATE_ALPHA, boxPad = 0,
                    boxPadL = K * nh, boxPadR = K * nh })
    end
end

------------------------------------------------------------
-- 「某某的目標」的小號版本（目標的目標／目標的目標的目標／專注的目標／寵物的目標／隊伍的目標／首領的目標）
--
-- 這些框沒有頭像與施法條，寬度維持各自經典的寬（120／120／70／120／90／120）——它們是貼在主框
-- 旁邊的（frame.anchor，保留清單會留著），寬度變了會擠到隔壁。
--
-- **高度與每一條的位置照抄它的主框**（MINI_HOST；主框＝同一款樣式建出來的那一份）：框一樣高、
-- 血條與能量條一樣高、上緣在同一條線上。隊伍的目標貼在隊伍框右邊（頂緣對齊），兩邊的條不等高的話
-- 一排看過去就是歪的（實機回報：名條／雙條／徽章／大數字／厚條／對戰都歪）。
--   主框的血條上方有一行（名字那一行、橫幅的頭像）⇒ 名字與百分比放那一行的最底下 14 高；
--   沒有 ⇒ 壓在血條裡。主框的百分比字級是大字（大數字）⇒ 這裡也放大一點，但不超過那一行。
-- 寬度不到 90（專注的目標 70）放不下名字＋百分比：只留名字。
------------------------------------------------------------
local MINI_HOST = { targettarget = "target", targettargettarget = "target", focustarget = "focus",
                    pettarget = "pet", partytarget = "party", bosstarget = "boss" }
local MINI = MINI_HOST

-- host：Styles.Build(主框, 同一款樣式) 的結果
local function MiniBuild(u, unitKey, host)
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    if not (type(hhp) == "table" and type(hmp) == "table") then return end
    local els = u.elements
    local W = u.frame.w
    local H = host.frame.h
    -- 主框開了底板（面板）⇒ 這裡也開，條照主框的內距往內縮；能量條墊到底板之上
    -- 內距取條兩側留白較小的那邊（儀表的條欄一側讓給讀數窗，那一側不是內距）
    local inset = 0
    if host.frame.panel then
        local l = hhp.x or 0
        inset = math.max(0, math.min(l, (host.frame.w or 0) - l - (hhp.w or 0)))
    end
    local BW = W - 2 * inset
    u.frame.panel = host.frame.panel and true or false
    -- 底板的樣式（像素面板：panelStyle／panelPixel；霓虹面板：panelChamfer／panelFlip）與不透明度跟著主框
    -- （像素的 0.92、霓虹的 0.8 跟預設 0.6 不同，不抄的話小框淡一截）。
    -- 其餘樣式兩邊都是預設值，抄了一樣；主框沒有這個鍵（頭像方塊給隊伍的目標的假主框 TOKEN_PT_HOST）就留自己的
    for _, k in ipairs({ "panelStyle", "panelPixel", "panelAlpha", "panelChamfer", "panelFlip" }) do
        if host.frame[k] ~= nil then u.frame[k] = host.frame[k] end
    end
    local neon = host.frame.panel and host.frame.panelStyle == "neon"
    -- 主框是水墨 ⇒ 這裡也墊同一款墨跡。這些框沒有頭像：Core/Ink.lua 走「貼圖左緣對齊條」那條路
    u.frame.ink = host.frame.ink or "none"
    -- 主框的名字有底板（頁籤）⇒ 名字照樣裝底板，貼著血條頂（跟條共用 1px）。
    -- 底板的樣式（斜切樣式的名牌：boxStyle／boxFlip，Elements/Texts.lua）一起照抄
    local box, boxAccent, boxStyle, boxFlip, nameDef
    for _, t in ipairs(host.elements.texts or {}) do
        if t.box and type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then
            box, boxAccent, boxStyle, boxFlip = true, t.boxAccent, t.boxStyle, t.boxFlip
            nameDef = t
        end
    end
    -- 新粗獷的名牌（白底／黑底、粗框＋硬陰影）：字色與描邊也要抄（白底配預設的白字描邊就看不見），
    -- 位置照主框名牌的 y 與高（見下面）。紋章的緞帶（燕尾、外框 0.9）同理不壓血條：位置照主框，外框色與粗細一起抄。
    -- 朱印的宣紙名條同理（米色紙配預設的白字描邊看不見 ⇒ 墨色字、不描邊照抄；位置照主框，不壓毛筆條）
    local brutal = box and (boxStyle == "brutal" or boxStyle == "brutalDark")
    local ribbon = box and boxStyle == "ribbon"
    local paper = box and boxStyle == "paper"
    local plate = brutal or ribbon or paper
    local T, HP = -(hhp.y or 0), hhp.h          -- 血條上方那一行的高、血條高
    local wide = W >= 90
    -- 經典那份若有狀態文字（首領的目標有），樣式照樣留一條
    local status
    for _, t in ipairs(els.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("gray_if", 1, true) then status = t.pattern end
    end
    -- 主框百分比的字級（找不到就 10）：大數字那種才放大
    local hostPct = 10
    for _, t in ipairs(hhp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then hostPct = t.size or 12 end
    end
    -- 文字那一行：血條上方有 11 以上的空間就用它最底下 14 高；不然壓在血條裡
    local above = T >= 11
    -- 有底板的框：那一行的上緣離面板頂至少 3（不然字黏在邊框上）
    local th = above and math.min(T - (inset > 0 and 3 or 0), 14) or HP
    local ty = above and -(T - th) or -T        -- 相對框頂
    box = box and above
    -- 新粗獷的名牌往下凸出粗框＋陰影 4.5：照預設貼著血條頂的話會壓進血條 ⇒ 照主框名牌的 y 與高擺
    -- （離血條的距離跟主框一樣：大框 0..17、血條 22 起），同一行的百分比跟著對齊名牌。
    -- 紋章的緞帶同理（外框 0.9 往下凸、預設那樣壓血條 1 的話會蓋到血條的金框）：大框 3..19、血條 24 起
    if box and plate then
        ty, th = nameDef.y or ty, nameDef.h or th
    end
    -- 主框的百分比壓在血條裡、而且這裡的血條放得下（頁籤）⇒ 百分比也壓在條裡，上面那行整行給名字
    local pctInBar = false
    for _, t in ipairs(hhp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) and (t.y or 0) <= 0 then pctInBar = true end
    end
    pctInBar = above and pctInBar and HP >= 11
    local pctSize = (above and hostPct >= 15) and math.max(10, math.min(14, th - 1)) or 10
    local pctW = pctSize >= 13 and 46 or 38     -- 「100%」的寬 ＋ 留邊
    local hpTexts = {}
    if pctInBar then
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = BW, h = HP, size = 10,
                              justifyH = "RIGHT", justifyV = "MIDDLE" }
    elseif wide then
        -- 相對血條 TOPLEFT：y = ty + T（在條上方時是正的）
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = above and -1 or -3, y = ty + T, w = BW, h = th, size = pctSize,
                              justifyH = "RIGHT", justifyV = "MIDDLE" }
    else
        -- 寬度不到 90（專注的目標 70、頭像方塊的隊伍的目標 56）放不下名字＋百分比 ⇒ 百分比照樣給一條、**預設關**
        -- （2026-12-02 使用者：沒有百分比的也要先放好，打勾就能用）。位置挑不跟名字搶的地方：名字在條上方那一行、
        -- 血條放得下字（高 ≥ 10）⇒ 壓在血條裡靠右；不然（名字本來就壓在條裡、或條太細）跟名字同一行靠右
        local inBar = above and HP >= 10
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = (inBar or not above) and -3 or -1, y = inBar and 0 or (ty + T),
                              w = BW, h = inBar and HP or th, size = inBar and math.min(10, HP - 1) or 10,
                              justifyH = "RIGHT", justifyV = "MIDDLE", enabled = false }
    end
    -- 條的形狀與陰影（斜切／膠囊／分格，Core/Shapes.lua）照抄主框：一排看過去是同一套條。主框的裝飾（frame.decor）不帶。
    -- 分格的格數、粗外框、硬陰影的偏移、外框色（紋章的金框）、尾端亮點（霓虹）一起抄（其餘樣式兩邊都是預設值，抄了一樣）
    -- ⚠ 外框色多數樣式是 nil：共用層的 DeepCopy 收到 nil 會報錯（pairs(nil)）⇒ 先判有沒有再拷
    --   （2026-12-01 實機：霓虹「全部套用」套不上去——建目標的目標時在這裡中斷，整批沒套）
    Put(els.hpbar, { x = inset, y = hhp.y or 0, w = BW, h = HP, barAlpha = 1, texts = hpTexts,
                     ticks = (tonumber(hhp.ticks) or 0) >= 2 and 4 or 0,
                     shape = hhp.shape, shapeFlip = hhp.shapeFlip, shadow = hhp.shadow,
                     segments = hhp.segments, outline = hhp.outline, shadowOffset = hhp.shadowOffset,
                     outlineColor = hhp.outlineColor and DeepCopy(hhp.outlineColor), spark = hhp.spark })
    Put(els.mpbar, { x = inset, y = hmp.y or 0, w = BW, h = hmp.h, texts = {}, level = hmp.level,
                     shape = hmp.shape, shapeFlip = hmp.shapeFlip, shadow = hmp.shadow,
                     segments = hmp.segments, outline = hmp.outline, shadowOffset = hmp.shadowOffset,
                     outlineColor = hmp.outlineColor and DeepCopy(hmp.outlineColor) })
    -- 粗外框的血條（新粗獷）：硬陰影要墊在能量條底下，底色層級一起抄（襯底子框 ＝ 最底層 − 1，理由見 BrutalBig）
    local hostOut = math.max(0, tonumber(hhp.outline) or 0)
    if hostOut > 0 then els.hpbar.bgLevel = hhp.bgLevel end
    -- 斜切：兩條的左斜邊接成同一條線（大框也是這樣排，見 SlantBig）。gap ＝ 血條底到能量條頂（往下為正）
    --   「/」：能量條在下、往左下延伸 ⇒ 血條往右挪 K ×（gap ＋ 能量條高），能量條留在 inset
    --   「\」（鏡像）：往右下延伸 ⇒ 能量條往右挪 K ×（血條高 ＋ gap），血條留在 inset
    if hhp.shape == "slant" and hmp.shape == "slant" and ns.Shapes then
        local K = ns.Shapes.SLANT_K
        local gap = ((hhp.y or 0) - (hhp.h or 0)) - (hmp.y or 0)
        local d = hhp.shapeFlip and K * (HP + gap) or K * (gap + (hmp.h or 0))
        local bar = hhp.shapeFlip and els.mpbar or els.hpbar
        bar.x, bar.w = bar.x + d, bar.w - d
    end
    if box then
        -- 底板：寬到 76 為止（窄框整個框寬）、高＝那一行 ＋ 1（壓在血條最上面那 1px 上）；
        -- 新粗獷的名牌與紋章的緞帶不壓血條（高＝主框名牌的高），字色、描邊、外框色與外框粗細照主框。
        -- 同一行右端有百分比時名牌讓開它：寬 ≤ W − 1 − 百分比寬 − 名牌凸出右緣的量
        --   新粗獷：粗框與陰影 4.5（隊伍的目標 90 寬 ⇒ 46.5；目標的目標 120 寬照舊 76）
        --   緞帶：燕尾外框往右凸出 2.08 × 0.9 ≈ 1.9 取 2（隊伍的目標 90 寬 ⇒ 49）
        --   宣紙：沒有凸出（撕邊在紙的矩形裡）⇒ 0（隊伍的目標 90 寬 ⇒ 51）。百分比是這裡的預設白字描邊，
        --     放在紙外面才看得清楚（主框的朱色字壓在紙上，這裡不抄字色）
        local plateW = math.min(W, 76)
        local plateOut = (brutal and 4.5) or (ribbon and 2) or 0
        if plate and wide and not pctInBar then plateW = math.min(plateW, W - 1 - pctW - plateOut) end
        els.texts = {
            TextDef{ pattern = "[name]", x = 0, y = ty, w = plateW, h = plate and th or (th + 1), size = 10,
                     justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = boxAccent,
                     boxStyle = boxStyle, boxFlip = boxFlip,
                     color = plate and nameDef.color and DeepCopy(nameDef.color) or nil, flags = plate and nameDef.flags or nil,
                     outlineColor = plate and nameDef.outlineColor and DeepCopy(nameDef.outlineColor) or nil,
                     boxOutline = plate and nameDef.boxOutline or nil },
        }
    else
        local nx = inset + (above and 1 or 3)
        local full = pctInBar or not wide
        els.texts = {
            TextDef{ pattern = "[name]", x = nx, y = ty, w = full and (W - 2 * nx) or (W - nx - inset - pctW), h = th,
                     size = (wide and th >= 13) and 11 or 10, justifyV = "MIDDLE" },
        }
    end
    if status then
        tinsert(els.texts, TextDef{ pattern = status, x = 0, y = ty, w = W, h = th, size = 10,
                                    justifyH = "CENTER", justifyV = "MIDDLE", level = 10 })
    end
    Put(u.frame, { w = W, h = H })
    -- 粗外框＋硬陰影（新粗獷）凸出框外：條的粗框＋陰影凸出框底與右緣 ⇒ 框下方的光環列與團標往外讓 pad
    -- （＝ 血條粗框 ＋ 陰影偏移：大框 1.6 ＋ 3 ＝ 4.6，蓋過能量條底凸出的 1.2 ＋ 2）；名牌的粗框凸出框頂 1.5 ⇒
    -- 框上方的減益列從 1 讓到 3。其餘樣式 pad 0、沒有粗框名牌 ＝ 不動
    local pad = hostOut > 0 and (hostOut + (hhp.shadow == "hard" and (tonumber(hhp.shadowOffset) or 3) or 0)) or 0
    -- 霓虹面板的光暈（寬 4 ＋ 外框 1 實體像素）四邊都凸出框外 ⇒ 光環列與團標往外讓 Neon.AURA_PUSH（同 Neon.Big），
    -- 框上方的減益列從 1 讓到 5
    if neon then pad = math.max(pad, Neon.AURA_PUSH) end
    -- 光環（預設多半是關的）：同經典的擺法，只把框高代進去。
    --   專注的目標：兩排都在框下方（減益貼框底留 1、增益接在下面）；其餘：減益在框上方（y = 1 不動）、增益貼框底留 1
    if unitKey == "focustarget" then
        Aura(els, "debuffs", { y = -(H + 1 + pad) })
        Aura(els, "buffs",   { y = -(H + 1 + pad) - 19 - 1 })
    else
        Aura(els, "buffs", { y = -(H + 1 + pad) })
        if box and brutal then Aura(els, "debuffs", { y = 3 }) end
        if neon then Aura(els, "debuffs", { y = 1 + Neon.AURA_PUSH }) end
    end
    -- 團標：框**右邊外側**、對著名字與兩條那一段垂直置中，大小維持經典。
    -- 不放框頂正中：名字在條上方那一行的樣式，標記會直接壓在名字上（實機回報）。
    -- 這些框都貼在主框的右邊或上方，自己的右邊外側是空的。
    local rt = els.icons and els.icons.raidtarget
    if rt then
        local size = rt.w or 15
        local top = above and ty or 0               -- 那一段的頂（頭像方塊：條在整張牌的最底下）
        Icon(els, "raidtarget", W + 2 + pad, top - ((H + top) - size) / 2, size)
    end
    -- 鬥陣特攻：上面照抄的條的 y／h 與文字列不動，兩條的 x／w 與文字的 x／w 照兩條斜線重算、B 款補底板（Ow.MiniFix）。
    -- 認法：主框的血條帶 edgeCut（前緣切斜，只有鬥陣特攻會寫）；其餘樣式一律不進來
    -- 第一版／第二版從主框的頭像形狀分：六角（hex）是鬥陣特攻 2
    if hhp.edgeCut == true then
        local hpt = host.elements.portrait
        if type(hpt) == "table" and hpt.shape == "hex" then OwHex.MiniFix(u, host) else Ow.MiniFix(u, host) end
    end
end

------------------------------------------------------------
-- 首領框的收尾（每款樣式先照「目標側」排完再過這一支）
--
-- 首領一直在施法，施法條不能蓋在框上（會擋住名字與血量）⇒ 放框的**下方**，寬＝條那一欄。
-- 減益（只看自己的，預設開）在框的上方、右緣對齊框右緣往左長（growth RLBT：x／y 釘右下角）；
-- 增益（預設關）在框左邊外側往左長（RLTB：x 釘整排右緣）；團標在框左邊外側垂直置中，增益再往左讓開。
-- 施法條跟框留 2px 縫：選取邊框（預設 2px）往框外長，要整條落在縫裡（施法條在覆蓋層、比邊框高）。
-- 格距：框高 ＋ 施法條（2 ＋ 14）＋ 下一格的減益列（4 ＋ 18）＋ 層數與空隙 5 ⇒ 框高 ＋ 43
-- （v31 縫從 1 加到 2 時沒動格距，空隙從 6 讓出 1，首領框的位置不變）
------------------------------------------------------------
local BOSS_CB_H = 14
local function BossFix(u)
    local els = u.elements
    local W, H = u.frame.w, u.frame.h
    local hp = els.hpbar
    local cx, cw = hp.x or 0, hp.w or W
    u.frame.spacing = H + 2 + BOSS_CB_H + 4 + 18 + 5
    local cb = els.castbar
    if cb then
        Put(cb, { x = cx, y = -(H + 2), w = cw, h = BOSS_CB_H })
        Put(cb.icon,  { x = 0, y = 0, w = BOSS_CB_H, h = BOSS_CB_H })
        Put(cb.spell, { x = BOSS_CB_H + 3, y = 0, w = math.max(20, cw - BOSS_CB_H - 3 - 44), h = BOSS_CB_H,
                        size = 10, justifyH = "LEFT", justifyV = "MIDDLE" })
        -- 圓頭施法條（膠囊、水彩）：秒數讓開右端的圓頭（半徑 BOSS_CB_H ÷ 2），左端的圓頭就是圓形圖示
        local tx = cb.shape == "pill" and -(BOSS_CB_H / 2) or -3
        Put(cb.time,  { x = tx, y = 0, w = cw, h = BOSS_CB_H, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" })
        -- 施法目標（預設關）：條內右上角（條上方就是框本身）
        Put(cb.castTarget, { x = -3, y = 0, w = cw, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" })
        -- 斜切施法條（鬥陣特攻兩款，Styles.SlantCastbar）：上面照矩形排的圖示在 x 0、會被左斜邊切掉 ⇒ 同一個矩形照斜切重排
        -- （施法目標一樣在條內）。其餘樣式照舊
        if cb.shape == "slant" then Styles.SlantCastbar(cb, cx, -(H + 2), cw, BOSS_CB_H, true, true) end
    end
    -- 名牌凸出框頂的樣式（掛牌）：減益列再往上讓開它
    local over = 0
    for _, t in ipairs(els.texts or {}) do
        if t.box and (t.y or 0) > over then over = t.y end
    end
    -- 頭像的頭頂凸出框頂（鬥陣特攻 2 的六角頭像 popout，頭像在右端）：減益列原本右緣對齊框右緣、往左長 ⇒ 正好疊在冒出來的頭上。
    -- 右緣改到六角外框的左緣再留 6（＝ 內容區的右緣附近），往左長；不動格距：下一格的頭頂凸出 ≈ 12、碰不到上一格的施法條
    -- （施法條底 H ＋ 16、下一格的頭頂 H ＋ 43 − 12.2 ＝ H ＋ 30.8）。其餘樣式照舊（右緣 ＝ 框右緣）
    local dx = W
    local pt = els.portrait
    if type(pt) == "table" and pt.enabled ~= false and pt.shape == "hex" and (tonumber(pt.popout) or 0) > 0 then
        local rw = ns.Shapes.HexRingSize(pt.w, pt.h)
        dx = (pt.x or 0) + ((pt.w or 0) - rw) / 2 - 6
    end
    Aura(els, "debuffs", { x = dx, y = over > 0 and (over + 3) or 4 })
    local bs = math.min(23, H)
    Aura(els, "buffs", { x = -28, y = 0, w = bs, h = bs })
    Icon(els, "raidtarget", -24, -math.max(0, (H - 20) / 2), 20)
end

-- 斜線格（Styles.FLOAT_CB_LATTICE，鬥陣特攻六角；2026-12-02 使用者：「首領也是」）：BossFix 排好的框下方施法條（y −(H ＋ 2)、高 14）
-- 整條沿斜邊平移、兩端接在血條斜邊的延長線上。條在血條下面 ⇒ 往左移：x 1.8 ⇒ −8.82（左下角凸出框左緣 8.8，
-- 框左邊外側的團標在 −24..−4、高度在框的半高，碰不到）、右端 142.15 ⇒ 132.61
function Styles.BossLattice(u)
    local cb, hp = u.elements.castbar, u.elements.hpbar
    if type(cb) ~= "table" or type(hp) ~= "table" or cb.shape ~= "slant" then return end
    local y, h = tonumber(cb.y) or 0, tonumber(cb.h) or BOSS_CB_H
    local x1, x2 = Styles.LatticeSpan(hp, y - h, y, ns.Shapes.CapSlope("slant"))
    Styles.SlantCastbar(cb, x1, y, x2 - x1, h, true, true)
end

------------------------------------------------------------
-- 浮在框上方的施法條（套用時選「不重疊」、而且這個單位原本是蓋在框上的：玩家／目標／寵物／隊伍；
-- Styles.CASTBAR_OPTION，Styles.Build 在樣式排完之後叫）
--
-- 只改施法條與跟它撞到的東西，其餘照樣式原樣：
--   大小：條高 大框（玩家／目標）13、小框（寵物／隊伍）11；跟框本體的縫 3／2（同膠囊的圓頭施法條）。
--   水平：條那一欄 ＝ 血條的 x..x＋w（同膠囊：頭像在旁邊的款不蓋頭像）。跨在框頂角落的小圖示（隊長、狀態、PvP、觀察鈕）
--     跟條（含外框、硬陰影）有交集 ⇒ 那一端往內縮到離圖示 3（滿版那一欄的款：玩家 22..200（隊長 7..19）、經典的目標 22..177（觀察鈕 180 起））。
--   垂直：條（含外框與硬陰影）的底 ＝ 框本體在條那一段的最高點（Styles.FloatBodyTop）＋ FLOAT_CB_TOP（畫出來的、表裡讀不到的）＋ 縫。
--   長相：從血條抄 FLOAT_CB_LOOK（形狀、鏡像、分格、邊框、粗外框、外框色、陰影）。例外：
--     斜格（pips，鬥陣特攻）⇒ 斜切：斜格的填充前緣要另外補楔形（只有血條有，Elements/Health.lua 的 edgeCut），施法條斜切兩端就好；
--     膠囊 ⇒ 直接走 RoundCastbar（目前會問這題的樣式沒有膠囊血條，留著給以後）；
--     外框色 "unit"：施法條的 ApplyBar 沒有 uf（不登記單位色）⇒ 退回 borderColor／全域邊框色（目前沒有樣式的血條用 "unit"）。
--     填充不透明（barAlpha 1：不蓋東西）、不畫火花（2.2 倍條高，會戳到框和減益；寫 false 不寫 nil，MergeDefaults 會補回預設）。
--   圖示與文字：Styles.ShapedCastbar（圖示 h × h 在頭像那一側、讓開端蓋；頭像是圓的就用圓圖示）。
--   團標：跟條撞到 ⇒ 搬到框外、條的遠端那一側、垂直對齊條的中線（玩家 x ＝ 框寬 ＋ 3；目標 x ＝ −(20 ＋ 3)，
--     但目標的狀態圖示跨在左上角（−8..6）⇒ 再往外推到離它 3：x ＝ −31）。
--     那裡的鄰居：玩家右邊外側是 PvP、目標左邊外側是觀察鈕與 PvP，都在框的半高（OuterIcons）；矮的框（高 ≤ 28）它們的頂
--     貼著框頂，團標的底改成至少離它們 1（中線往上偏 1～1.5）。
--     隊伍：收到框左邊外側下半（同 PartyTail；框頂上方是減益列、右邊外側貼著隊伍的目標）。
--     對戰：兩個框朝中央只隔 16，框外放不下 ⇒ 收在條的遠端、條讓出來（FLOAT_RT_INSIDE）。
--   減益列（往上長、y 釘底邊）：原本在框上方的 ⇒ 新 y ＝ 條頂（含外框）＋ 原本離框本體的縫（＝ 原 y − 框本體在減益列那一段的最高點，
--     至少 FLOAT_DEBUFF_GAP ＝ 2：水墨原本離圓相只有 1，那是對著柔邊的墨跡量的，換成邊緣俐落的施法條看起來擠，2026-12-01 改），
--     但不低於原本的 y（原本已經為了更高的東西讓過的就照原位）。
--   隊伍：格距（frame.spacing，autoSpacing 關掉時的備用）加上減益列往上搬的量；自動步距（ns.AutoStackStep）自己算得到條與減益列。
--   寵物：寵物的目標（預設貼在寵物上方）往上抬同一個量，見 Styles.CastbarAnchor。
-- ⚠ 全部掛在 Styles 上、不開檔案層 local：這支檔的 main chunk 貼著 Lua 200 個 local 的上限
------------------------------------------------------------
Styles.FLOAT_CB = { big = { h = 13, gap = 3 }, small = { h = 11, gap = 2 } }
Styles.FLOAT_CB_LOOK = { "shape", "shapeFlip", "segments", "border", "borderColor", "outline", "outlineColor",
                         "shadow", "shadowOffset", "shadowAlpha" }
-- [樣式] ＝ 框本體另外凸出框頂多少（畫出來的裝飾，設定表裡讀不到；看出圖補）：
--   霓虹：面板外面一圈光暈 4 ＋ 外框 1 實體像素 ＝ 5 ⇒ 墊 2：大框條底 2 ＋ 3 ＝ 5 剛好在光暈外緣；小框 2 ＋ 2 ＝ 4，
--     只碰到光暈最外面那一格（alpha 剩幾 %，同隊伍、目標的減益列隔 4 的道理，見 Neon 那一節）
Styles.FLOAT_CB_TOP = { neon = 2 }
Styles.FLOAT_RT_INSIDE = { versus = true }
-- [樣式] ＝ 條那一欄改成「斜線格」：血條、魔力條的斜邊（斜率 Shapes.CapSlope）往上延長，施法條兩端的斜切面接在同一條線上
--   ＝ 整條沿斜邊平移、寬不變（血條的 x 是底邊那一端、x＋w 是頂邊那一端，條底高出血條底 Δ ⇒ 左端 ＋KΔ；頂同理；鏡像「\」反過來）。
--   鬥陣特攻（六角頭像）2026-12-02 使用者要的（「讓左側斜切面對齊」）：K ＝ 0.36，大框血條底 −54.5、頂 −43.5，條 4..17 ⇒
--     玩家 x 66.69 ⇒ 87.75（＝ 66.69 ＋ 0.36 × 58.5）、右端 207.04 ⇒ 228.82（＋ 0.36 × 60.5，凸出框右緣 8.8）；
--     目標 1.8 ⇒ 22.86（原本被隊長圖示 7..19 頂到 22）、右端 ⇒ 163.93（六角頭像從 165.37 起）。
--     隊伍（小框：條高 11、條 3..14）43.53 ⇒ 55.41、右端 166.84（凸出框右緣 6.8，懸在隊伍的目標左上角的上方：那裡框頂以上是空的）；
--     寵物 48.73 ⇒ 62.05、右端 157.56（凸出 7.6：寵物右邊隔 10 是玩家框左上角的狀態圖示，條底比它的頂高 3，碰不到）。
--   左右兩端一律在線上、不另外收（使用者 2026-12-02：「施法的左右都要切齊，在六角形模式下」）。
--   專注（條本來就浮在框上方，OwHex.Big）與首領（條在框下方，Styles.BossLattice）也走斜線格。
--   條往中間多伸 21.78 ⇒ 玩家、目標框各往外挪（STYLE_POS），不然中間的冷卻管理器會蓋到
Styles.FLOAT_CB_LATTICE = { ow = true, ow2 = true }
-- 斜線格的兩端：條底 b、條頂 t（框座標、往上為正）時，接在血條 hp 兩條斜邊延長線上的 x1（底邊那一端）、x2（頂邊那一端）。
-- k ＝ 斜率（Shapes.CapSlope）；flip ＝ 鏡像「\」（兩端反過來：x1 是頂邊那一端）。浮空、專注、首領的施法條共用這一支
function Styles.LatticeSpan(hp, b, t, k, flip)
    local hx, hw, hy = tonumber(hp.x) or 0, tonumber(hp.w) or 0, tonumber(hp.y) or 0
    local hb = hy - (tonumber(hp.h) or 0)
    local dB, dT = k * (b - hb), k * (t - hy)
    if flip then return hx - dT, hx + hw - dB end
    return hx + dB, hx + hw + dT
end
Styles.FLOAT_DEBUFF_GAP = 2
-- 水墨的圓相凸出頭像外 0.386R（同 INK_OUT_BIG 等的算式）
Styles.ENSO_OUT = 0.386

-- 頭像（含畫在外面的框）的頂，框座標：圓相 ＋0.386R、六角框的柔光（Shapes.HexRingSize，同心）、
-- 印章框（邊長 ＝ 短邊 ÷ (inner ＋ 重疊量)，同心，同 Elements/Portrait.lua）、像素框／白圈（外擴 ringWidth）；其餘 ＝ 頭像矩形的頂。
-- 3D 頭頂凸出（popout：模型框的上緣 ＝ 頭像矩形頂往上 popout，Elements/Portrait.lua）取兩者較高的
function Styles.PortraitTop(p)
    local y, w, h = tonumber(p.y) or 0, tonumber(p.w) or 0, tonumber(p.h) or 0
    local S, M = ns.Shapes, ns.Media
    local top = y
    if p.ring == "enso" then
        top = y + math.min(w, h) / 2 * Styles.ENSO_OUT
    elseif p.ring == "hex" and S and S.HexRingSize then
        local _, _, _, gh = S.HexRingSize(w, h)
        top = y - h / 2 + gh / 2
    elseif p.ring == "seal" and S and S.SEAL_OVERLAP and M and M.CRAFT_SEAL then
        top = y - h / 2 + math.min(w, h) / (M.CRAFT_SEAL.inner + S.SEAL_OVERLAP) / 2
    elseif p.ring == "pixel" or p.ring == "white" then
        top = y + (tonumber(p.ringWidth) or 2)
    end
    local pop = p.mode == "3d" and tonumber(p.popout) or 0
    if pop > 0 then top = math.max(top, y + pop) end
    return top
end

-- 文字底板（box）的粗框往外凸多少：新粗獷 1.5、緞帶 0.9（同 Elements/Texts.lua 的 BRUTAL_OUTLINE／RIBBON_OUTLINE），其餘 0
function Styles.BoxOutline(t)
    local brutal = t.boxStyle == "brutal" or t.boxStyle == "brutalDark"
    return tonumber(t.boxOutline) or (brutal and 1.5) or (t.boxStyle == "ribbon" and 0.9) or 0
end

-- 框本體在 x1..x2 這一段的最高點（框座標、往上為正，至少 0 ＝ 框頂）：兩條（含粗外框）、兩條與框的文字、
-- 頭像（含畫在外面的框，PortraitTop）、框的裝飾（frame.decor）。小圖示、光環、施法條本身不算（小圖示另外讓、光環跟著條搬）。
-- 文字估字面、不看整個文字框：TOP 對齊 ＝ 文字框的頂；MIDDLE／BOTTOM 照字級（≈ 字面高）從文字框的中線／底往上算
--   （經典的狀態字、寵物的百分比，文字框都比字高很多，照框頂算的話條會被頂到半空中）；
--   有底板的 ＝ 整個底板＋粗框（新粗獷 1.5、緞帶 0.9，同 Elements/Texts.lua 的 BRUTAL_OUTLINE／RIBBON_OUTLINE）
function Styles.FloatBodyTop(u, x1, x2)
    local els = u.elements
    local top = 0
    local function Hit(x, w)
        x = tonumber(x) or 0
        return x < x2 and x + (tonumber(w) or 0) > x1
    end
    local function Text(t, ox, oy)
        if type(t) ~= "table" or t.enabled == false or not Hit(ox + (tonumber(t.x) or 0), t.w) then return end
        local y, h, s = oy + (tonumber(t.y) or 0), tonumber(t.h) or 0, tonumber(t.size) or 12
        if t.box then
            y = y + Styles.BoxOutline(t)
        elseif t.justifyV == "BOTTOM" and h > s then
            y = y - (h - s)
        elseif t.justifyV ~= "TOP" and h > s then
            y = y - (h - s) / 2
        end
        if y > top then top = y end
    end
    for _, name in ipairs({ "hpbar", "mpbar" }) do
        local b = els[name]
        if type(b) == "table" and b.enabled ~= false then
            if Hit(b.x, b.w) then top = math.max(top, (tonumber(b.y) or 0) + math.max(0, tonumber(b.outline) or 0)) end
            for _, t in ipairs(b.texts or {}) do Text(t, tonumber(b.x) or 0, tonumber(b.y) or 0) end
        end
    end
    for _, t in ipairs(els.texts or {}) do Text(t, 0, 0) end
    local p = els.portrait
    if type(p) == "table" and p.enabled ~= false and Hit(p.x, p.w) then top = math.max(top, Styles.PortraitTop(p)) end
    for _, d in ipairs(u.frame.decor or {}) do
        if type(d) == "table" and Hit(d.x, d.w) then top = math.max(top, tonumber(d.y) or 0) end
    end
    return top
end

-- 浮空施法條的圖示與文字（RoundCastbar 的通用版：條是什麼形狀都行，形狀已經寫在 cb.shape）。
--   圖示 h × h 在頭像那一側的端點、讓開端蓋寬（斜切 K·h；矩形、分格、毛筆 0）⇒ 整個落在條身裡；round ＝ 圓圖示（白圈 1）
--   法術名接在圖示後面（＋ 3）、寬到秒數之前；秒數在遠端、讓開端蓋 ＋ 3。字級同 RoundCastbar（大框 11／10、小框 10／9），
--   秒數的字寬也同那邊（40／36）
--   施法目標（預設關）：條的正上方一行、靠遠端（同 RoundCastbar）
--   right ＝ 頭像在右：圖示在右端、法術名靠右、秒數靠左
function Styles.ShapedCastbar(cb, x, y, w, h, right, small, round)
    local cap = ns.Shapes.CapWidth(cb.shape, h)
    local timeW = small and 36 or 40
    local pad = cap + h + 3
    local far = cap + 3
    Put(cb, { x = x, y = y, w = w, h = h, barAlpha = 1, showSpark = false })
    Put(cb.icon, { x = right and (w - cap - h) or cap, y = 0, w = h, h = h })
    if round then Put(cb.icon, { shape = "circle", ringWidth = 1 }) end
    Put(cb.spell, { x = right and (far + timeW) or pad, y = 0, w = math.max(20, w - pad - far - timeW), h = h,
                    size = small and 10 or 11, justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE" })
    Put(cb.time,  { x = right and far or -far, y = 0, w = w, h = h, size = small and 9 or 10,
                    justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE" })
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, size = 9,
                         justifyH = right and "LEFT" or "RIGHT", justifyV = "BOTTOM" })
end

function Styles.FloatCastbar(u, unitKey, styleId)
    local els = u.elements
    local cb, hp = els.castbar, els.hpbar
    local S = ns.Shapes
    if type(cb) ~= "table" or type(hp) ~= "table" or not S then return end
    local W, H = tonumber(u.frame.w) or 0, tonumber(u.frame.h) or 0
    local small = unitKey == "pet" or unitKey == "party"
    local dim = small and Styles.FLOAT_CB.small or Styles.FLOAT_CB.big
    local h, gap = dim.h, dim.gap
    -- 頭像那一側：側邊的頭像（寬不到框寬一半）看它在哪一半（水墨、水彩的寵物頭像在右）；
    -- 滿版的頭像（經典、橫幅、掛牌）或沒有頭像 ⇒ 照目標側
    local right = TARGET_SIDE[unitKey] == true
    local p = els.portrait
    local hasP = type(p) == "table" and p.enabled ~= false
    if hasP and (tonumber(p.w) or 0) < W / 2 then right = (tonumber(p.x) or 0) + (tonumber(p.w) or 0) / 2 > W / 2 end

    -- 長相：照抄血條（表就深拷貝：同一張表掛兩個地方的話，設定頁改一邊另一邊跟著變）
    local look = {}
    for _, k in ipairs(Styles.FLOAT_CB_LOOK) do
        local v = hp[k]
        if type(v) == "table" then v = DeepCopy(v) end
        look[k] = v
    end
    if look.shape == "pips" then look.shape = "slant" end
    local shape = S.Normalize(look.shape)
    -- 條實際畫到哪（框座標）：外框往四邊外擴 t（粗外框；沒有的話端蓋形狀補 1px 襯底，同 Shapes.ApplyBar），
    -- 斜邊那兩端外擴 ex ＝ t(√(1＋k²)＋k)（同 Shapes.Backing）；硬陰影再往右下多 d
    local t = math.max(0, tonumber(look.outline) or 0)
    if t <= 0 and S.AutoBacking(shape) and look.border ~= false then t = 1 end
    local k = S.CapSlope(shape)
    local ex = t * (math.sqrt(1 + k * k) + k)
    local d = look.shadow == "hard" and (tonumber(look.shadowOffset) or S.HARD_OFFSET or 3) or 0
    local x1 = tonumber(hp.x) or 0
    local x2 = x1 + (tonumber(hp.w) or 0)

    -- 垂直：條的底 ＝ 框本體最高點 ＋ 補的凸出量 ＋ 縫 ＋ 條自己往下凸出的（外框、硬陰影）
    local bottom = Styles.FloatBodyTop(u, x1 - ex, x2 + ex + d) + (Styles.FLOAT_CB_TOP[styleId] or 0) + gap + t + d
    -- 斜線格（FLOAT_CB_LATTICE）：整條沿斜邊平移到兩端接在血條斜邊的延長線上；平移後那一段的框本體更高 ⇒ 照新的底再算一次
    if Styles.FLOAT_CB_LATTICE[styleId] and k > 0 then
        for _ = 1, 2 do
            x1, x2 = Styles.LatticeSpan(hp, bottom, bottom + h, k, look.shapeFlip)
            local nb = Styles.FloatBodyTop(u, x1 - ex, x2 + ex + d) + (Styles.FLOAT_CB_TOP[styleId] or 0) + gap + t + d
            if nb <= bottom then break end
            bottom = nb
        end
    end
    local top = bottom + h
    local vB, vT = bottom - t - d, top + t          -- 含外框、陰影的上下緣
    local function Rect(e)                          -- 左、上、右、下
        local x, y = tonumber(e.x) or 0, tonumber(e.y) or 0
        return x, y, x + (tonumber(e.w) or 0), y - (tonumber(e.h) or 0)
    end
    local function Hits(e) return Styles.CornerHits(e, x1, x2, vB, vT, ex, d) end

    -- 跨在框頂角落的小圖示：那一端往內縮到離圖示 3（Styles.ClearCorners）；斜線格的兩端不能縮 ⇒ 改推圖示（Styles.PushCorners）
    local icons = els.icons or {}
    if Styles.FLOAT_CB_LATTICE[styleId] and k > 0 then
        Styles.PushCorners(els, x1, x2, vB, vT, ex, d)
    else
        x1, x2 = Styles.ClearCorners(els, x1, x2, vB, vT, ex, d)
    end

    -- 團標（理由見上面檔頭）
    local rt = icons.raidtarget
    if Hits(rt) then
        local rs = tonumber(rt.w) or 20
        local ry = bottom + h / 2 + rs / 2          -- 垂直對齊條的中線
        if unitKey == "party" then
            Icon(els, "raidtarget", -17, -math.max(11, H - 14), 14)
        elseif Styles.FLOAT_RT_INSIDE[styleId] then
            if right then
                Icon(els, "raidtarget", x1, ry, rs)
                x1 = x1 + rs + 3 + ex
            else
                Icon(els, "raidtarget", x2 - rs, ry, rs)
                x2 = x2 - rs - 3 - ex - d
            end
        else
            local rx = right and -(rs + 3) or (W + 3)
            -- 那一側跨在框角上的小圖示（目標的狀態圖示在 −8..6）：再往外推到離它 3（目標 ⇒ −8 − 3 − 20 ＝ −31）
            for _, e in ipairs({ icons.status or false, icons.leader or false }) do
                if type(e) == "table" and (tonumber(e.y) or 0) > 0 then
                    local l, _, r = Rect(e)
                    if right and l < rx + rs + 3 and r > rx - 3 then rx = math.min(rx, l - 3 - rs) end
                    if not right and r > rx - 3 and l < rx + rs + 3 then rx = math.max(rx, r + 3) end
                end
            end
            -- 框外側的 PvP、觀察鈕在框的半高、團標底下：矮的框（框高 ≤ 28）它們的頂貼著框頂，團標的底至少離它們 1
            for _, e in ipairs({ icons.pvp or false, els.inspect or false }) do
                if type(e) == "table" then
                    local l, tp, r = Rect(e)
                    if l < rx + rs and r > rx and tp + 1 > ry - rs then ry = tp + 1 + rs end
                end
            end
            Icon(els, "raidtarget", rx, ry, rs)
        end
    end

    Put(cb, look)
    if look.shape == "pill" then
        Styles.RoundCastbar(cb, x1, top, x2 - x1, h, right, small)
    else
        Styles.ShapedCastbar(cb, x1, top, x2 - x1, h, right, small, hasP and p.shape == "circle")
    end

    -- 減益列：原本在框上方的搬到條的上面，離條的縫 ＝ 原本離框本體的縫
    local db = els.debuffs
    local lift = math.max(0, vT)
    if type(db) == "table" and (tonumber(db.y) or 0) > 0 then
        local n = math.max(1, math.min(tonumber(db.perRow) or 8, tonumber(db.maxCount) or 8))
        local rw = n * (tonumber(db.w) or 20) + (n - 1) * (tonumber(db.spacing) or 0)
        local dl = tonumber(db.x) or 0
        if (db.growth or "LRBT"):sub(1, 2) == "RL" then dl = dl - rw end        -- 往左長：x 釘右緣
        if dl < x2 + ex + d and dl + rw > x1 - ex then
            -- 不會比原本低：原本已經為了更高的東西往上讓過的（例：頭頂凸出框頂的頭像），條比那個東西矮 ⇒ 照原位
            local oldY = tonumber(db.y)
            local newY = math.max(oldY, vT + math.max(Styles.FLOAT_DEBUFF_GAP, oldY - Styles.FloatBodyTop(u, dl, dl + rw)))
            Aura(els, "debuffs", { y = newY })
            lift = newY - oldY
        end
    end
    if unitKey == "party" and tonumber(u.frame.spacing) then
        u.frame.spacing = u.frame.spacing + lift
    end
end

------------------------------------------------------------
-- 寵物選「不重疊」時，寵物的目標往上抬（2026-12-01 使用者定案）
--
-- 寵物的目標預設貼在寵物**上方**（BOTTOMLEFT 貼寵物的 TOPLEFT、y 22，Core/DB.lua 的 ANCHOR_PAIRS 換算；新粗獷／霓虹再抬 3，
-- SHAPE_ANCHOR）。寵物的施法條浮到框頂上方、框上方的減益列跟著往上搬（FloatCastbar）之後，寵物的目標往上抬**同一個量**，
-- 跟減益列的距離不變：
--   抬多少 ＝ 寵物「框頂上方最高的東西」浮空後 − 原本（Styles.FloatTopExtent：減益列的頂；減益列不在框上方時是施法條頂）
--   例：精簡條 減益列 1..20 ⇒ 14..33，抬 13（y 22 ⇒ 35）；新粗獷 3..22 ⇒ 20.4..39.4，抬 17.4（25 ⇒ 42.4）
-- 只抬貼在寵物**上方**的（宿主是寵物、relPoint 含 TOP）；寵物沒浮空（沒選、選的跟原本一樣、膠囊這種本來就不壓條的）⇒ 不動。
-- 用在兩個地方（同一支，數字才不會兩份）：Styles.Build 寫進寵物的目標的貼法（MiniBuild 的主框走 Styles.Build(MINI_HOST, 樣式, ch)，
-- 選項是同一份）；StyleAnchor（Styles.CopyPreserved 判斷「存檔的貼法是不是上一個樣式帶的」，照存檔的 styleOpts 算，
-- 不然抬過的貼法會被當成玩家拖過的、換樣式時留下來）。
------------------------------------------------------------
function Styles.FloatTopExtent(u)
    local els = u.elements
    local top = 0
    local db = els.debuffs
    if type(db) == "table" and (tonumber(db.y) or 0) > 0 then
        local up = (db.growth or "LRBT"):find("BT", 1, true)
        top = math.max(top, db.y + (up and (tonumber(db.h) or 0) or 0))
    end
    local cb = els.castbar
    if type(cb) == "table" and (tonumber(cb.y) or 0) > 0 then
        top = math.max(top, cb.y + math.max(0, tonumber(cb.outline) or 0))
    end
    return top
end

-- ch：已經過 ResolveChoices 的選項
function Styles.PetFloatLift(styleId, ch)
    if type(ch) ~= "table" or Styles.CastbarChoice(styleId, "pet", ch.castbar) ~= "separate" then return 0 end
    local plain = {}
    for k, v in pairs(ch) do
        if k ~= "castbar" then plain[k] = v end
    end
    local before, after = Styles.Build("pet", styleId, plain), Styles.Build("pet", styleId, ch)
    if not (before and after) then return 0 end
    return math.max(0, Styles.FloatTopExtent(after) - Styles.FloatTopExtent(before))
end

-- 斜線格（Styles.FLOAT_CB_LATTICE）的寵物選「不重疊」：施法條兩端留在斜邊延長線上，右端凸出寵物框（矩形 155.76、六角 157.56），
-- 寵物貼在玩家框左邊 10 外 ⇒ 會撞到玩家框左上角跨出框頂的狀態／隊長圖示（矩形那款 −8..6、y 10..−4；六角那款的在框內 y −10 起，碰不到）
-- ⇒ 寵物往左推到條（外接矩形）離圖示 3：矩形 推 ⌈6.76⌉ ＝ 7（10 ⇒ 17）。2026-12-02 使用者：「施法的左右都要切齊」——不收條、推框。
-- 只算 RIGHT 貼 LEFT（DB.PET_ANCHOR 那種）。回傳要往左推多少（≥ 0）。
-- 會再建一次寵物（Styles.Build 最後又問 CastbarAnchor）⇒ busyPetPush 擋遞迴
function Styles.PetCornerPush(styleId, ch, base)
    if Styles.busyPetPush or not Styles.FLOAT_CB_LATTICE[styleId] or type(ch) ~= "table"
        or Styles.CastbarChoice(styleId, "pet", ch.castbar) ~= "separate" then return 0 end
    local pt, rel = DB.AnchorPoints(base)
    if pt ~= "RIGHT" or rel ~= "LEFT" then return 0 end
    Styles.busyPetPush = true
    local ok, pet, pl = pcall(function() return Styles.Build("pet", styleId, ch), Styles.Build("player", styleId, ch) end)
    Styles.busyPetPush = nil
    local cb = ok and pet and pet.elements.castbar
    if type(cb) ~= "table" or not pl then return 0 end
    local top = ((tonumber(pet.frame.h) or 0) - (tonumber(pl.frame.h) or 0)) / 2 + (tonumber(base.y) or 0)   -- 寵物框頂（玩家框座標）
    local cT = top + (tonumber(cb.y) or 0)
    local cB = cT - (tonumber(cb.h) or 0)
    local cR = (tonumber(base.x) or 0) - (tonumber(pet.frame.w) or 0) + (tonumber(cb.x) or 0) + (tonumber(cb.w) or 0)
    local push = 0
    local icons = pl.elements.icons or {}
    for _, e in ipairs({ icons.status or false, icons.leader or false }) do
        if type(e) == "table" then
            local l, t = tonumber(e.x) or 0, tonumber(e.y) or 0
            if t > cB and t - (tonumber(e.h) or 0) < cT and l < cR + 3 then push = math.max(push, cR + 3 - l) end
        end
    end
    return push
end

-- base：這個樣式本來的貼法（OwnAnchor，沒有就是預設值那份）。要抬（寵物的目標）／推（寵物，PetCornerPush）⇒ 回傳新表；不用 ⇒ nil
function Styles.CastbarAnchor(unitKey, styleId, ch, base)
    if unitKey == "pet" and type(base) == "table" and base.to == "player" then
        local push = Styles.PetCornerPush(styleId, ch, base)
        if push <= 0 then return nil end
        local a = DeepCopy(base)
        a.x = (tonumber(base.x) or 0) - math.ceil(push)
        return a
    end
    if unitKey ~= "pettarget" or type(base) ~= "table" or base.to ~= "pet" then return nil end
    local _, rel = DB.AnchorPoints(base)
    if not (rel and rel:find("TOP", 1, true)) then return nil end
    local lift = Styles.PetFloatLift(styleId, ch)
    if lift <= 0 then return nil end
    local a = DeepCopy(base)
    a.y = (tonumber(base.y) or 0) + lift
    return a
end

------------------------------------------------------------
-- 蓋在條上的施法條（選「重疊」、而且這個單位原本不蓋條：目前只有專注——它的施法條原本浮在框上方，FocusCastbar）
--
-- 範圍 ＝ 專注的「條那一欄」：水平 ＝ 血條的 x／w；垂直 ＝ 血條頂到能量條底（能量條在血條下方、左右跟血條有重疊才算進去，
--   不然只蓋血條）。例：精簡條專注 120 × 27 ⇒ (0, 0, 120, 27)；膠囊那種血條與能量條之間有縫的，縫一起蓋。
--   那一段不到 OVERLAP_CB_MIN（14）高 ⇒ 往上一路蓋到框頂（名字那一行一起蓋，2026-12-01 使用者定案）：細條的款
--   （刊頭、大數字 6、儀表、面板 8、名條 10、掛牌／水墨 11、橫幅／徽章／像素 12）只蓋條的話字與圖示塞不進去。
-- 長相照這款**寵物**那種蓋上去的施法條（使用者指定）：寵物的施法條（Styles.Build("pet", 樣式)）的形狀、邊框、外框、陰影、
--   填充透明度、火花照抄；排法照 RectCastbar（圖示 ＝ 高 − 8、最大 20、垂直置中，窄框的字級）。
--   寵物的施法條是斜切的（之後的鬥陣特攻兩款，Styles.SlantCastbar）就照它排，圖示才不會被斜邊切掉。
--   凸出框頂的名牌（文字底板 box，例：掛牌的名牌凸出框頂 6）跨在施法條的頂邊上 ⇒ 施法條往上蓋到名牌頂（含粗框），
--   不然名牌上半截露在施法條外面，看起來像被切掉一半（2026-12-02 使用者定案）。只跟施法條頂邊共用 1、2 的不算
--   （頁籤的名牌底邊跟血條頂共用 1px 邊框：施法條蓋條那一欄就好，名牌照樣露在上面）。
--   法術名的寬（同 RectCastbar：寬 − 4 − 圖示 − 4 − 秒數 44）不到 OVERLAP_SPELL_MIN（30，約兩個中文字）⇒ 橫向撐到整個框寬
--   （連頭像／名字欄一起蓋，2026-12-02 使用者定案）：名冊（條那一欄 75 ⇒ 法術名 20）、徽章（94 ⇒ 26）法術名與秒數疊在一起；
--   撐開後 120 ⇒ 名冊 66、徽章 58。水墨（37）、鬥陣特攻 2（34）這種還放得下兩三個字的不撐。
-- 光環不動（專注的光環都在框下方）。團標多半原本就為了讓開浮在框上方的施法條搬到框左邊外側（BigTail），那裡照樣空著；
-- 還壓在條那一欄上的（經典的團標跨在框頂正中 (52, 12)）⇒ 搬到同一個位置：框左邊外側、垂直置中（x −20、16 見方）。
------------------------------------------------------------
Styles.OVERLAP_CB_MIN = 14
Styles.OVERLAP_SPELL_MIN = 30
Styles.OVERLAP_CB_LOOK = { "shape", "shapeFlip", "segments", "border", "borderColor", "outline", "outlineColor",
                           "shadow", "shadowOffset", "shadowAlpha", "barAlpha", "showSpark" }
function Styles.OverlapCastbar(u, unitKey, styleId)
    local els = u.elements
    local cb, hp, mp = els.castbar, els.hpbar, els.mpbar
    if type(cb) ~= "table" or type(hp) ~= "table" then return end
    local x, w = tonumber(hp.x) or 0, tonumber(hp.w) or 0
    local top = tonumber(hp.y) or 0
    local bottom = top - (tonumber(hp.h) or 0)
    if type(mp) == "table" and mp.enabled ~= false then
        local mx, mw, mTop = tonumber(mp.x) or 0, tonumber(mp.w) or 0, tonumber(mp.y) or 0
        local mBot = mTop - (tonumber(mp.h) or 0)
        if mTop <= top and mBot < bottom and mx < x + w and mx + mw > x then bottom = mBot end
    end
    if top - bottom < Styles.OVERLAP_CB_MIN then top = 0 end
    for _, t in ipairs(els.texts or {}) do
        if type(t) == "table" and t.box and t.enabled ~= false then
            local tx, tw, ty = tonumber(t.x) or 0, tonumber(t.w) or 0, tonumber(t.y) or 0
            local tTop, tBot = ty + Styles.BoxOutline(t), ty - (tonumber(t.h) or 0)
            if tx < x + w and tx + tw > x and tTop > top and tBot < top - 2 then top = tTop end
        end
    end
    local icon = math.max(8, math.min(top - bottom - 8, 20))
    if Styles.FLOAT_CB_LATTICE[styleId] then
        -- 斜線格（鬥陣特攻六角）：兩條斜邊接在血條斜邊的延長線上（條比血條高、往下蓋到能量條 ⇒ 左端往左 K × 多出來的高）；
        -- 不退回整個框寬（那會蓋到六角頭像）。專注：浮空款 2.16..97.31 ⇒ 0..97.31、底板款 0..150 ⇒ 8.96..91.21
        local x2
        x, x2 = Styles.LatticeSpan(hp, bottom, top, ns.Shapes.SLANT_K)
        w = x2 - x
    elseif w - (4 + icon + 4) - 44 < Styles.OVERLAP_SPELL_MIN then
        x, w = 0, tonumber(u.frame.w) or w
    end
    -- 長相：照抄寵物的施法條（沒有的鍵不寫 nil：MergeDefaults 會補回預設；形狀另外清成矩形）
    local pet = Styles.Build("pet", styleId)
    local pcb = pet and pet.elements.castbar or {}
    for _, k in ipairs(Styles.OVERLAP_CB_LOOK) do
        local v = pcb[k]
        if v ~= nil then cb[k] = type(v) == "table" and DeepCopy(v) or v end
    end
    if pcb.shape == nil and cb.shape ~= nil then cb.shape = "rect" end
    if cb.shape == "slant" and Styles.SlantCastbar then
        Styles.SlantCastbar(cb, x, top, w, top - bottom, true)
    else
        RectCastbar(cb, x, top, w, top - bottom, true)
    end
    local rt = els.icons and els.icons.raidtarget
    if type(rt) == "table" then
        local rx, ry, rw, rh = tonumber(rt.x) or 0, tonumber(rt.y) or 0, tonumber(rt.w) or 0, tonumber(rt.h) or 0
        if rx < x + w and rx + rw > x and ry > bottom and ry - rh < top then
            local H = tonumber(u.frame.h) or 0
            Icon(els, "raidtarget", -20, -(H - 16) / 2, 16)
        end
    end
end

------------------------------------------------------------
-- 組裝
------------------------------------------------------------
local BUILDERS = {
    slim = function(u, unitKey)
        if unitKey == "party" then SlimParty(u) else SlimBig(u, unitKey) end
    end,
    card = function(u, unitKey)
        if unitKey == "party" then CardParty(u)
        elseif unitKey == "pet" then CardPet(u)
        else CardBig(u, unitKey) end
    end,
    nameline = function(u, unitKey)
        if unitKey == "party" then NamelineParty(u) else NamelineBig(u, unitKey) end
    end,
    banner = function(u, unitKey)
        if unitKey == "party" then BannerParty(u) else BannerBig(u, unitKey) end
    end,
    twin = function(u, unitKey)
        if unitKey == "party" then TwinParty(u) else TwinBig(u, unitKey) end
    end,
    badge = function(u, unitKey)
        if unitKey == "party" then BadgeParty(u) else BadgeBig(u, unitKey) end
    end,
    bignum = function(u, unitKey)
        if unitKey == "party" then BignumParty(u) else BignumBig(u, unitKey) end
    end,
    block = function(u, unitKey)
        if unitKey == "party" then BlockParty(u) else BlockBig(u, unitKey) end
    end,
    masthead = function(u, unitKey)
        if unitKey == "party" then MastheadParty(u) else MastheadBig(u, unitKey) end
    end,
    gauge = function(u, unitKey)
        if unitKey == "party" then GaugeParty(u) else GaugeBig(u, unitKey) end
    end,
    plaque = function(u, unitKey)
        if unitKey == "party" then PlaqueParty(u) else PlaqueBig(u, unitKey) end
    end,
    tab = function(u, unitKey)
        if unitKey == "party" then TabParty(u) else TabBig(u, unitKey) end
    end,
    roster = function(u, unitKey)
        if unitKey == "party" then RosterParty(u) else RosterBig(u, unitKey) end
    end,
    panel = function(u, unitKey)
        if unitKey == "party" then PanelParty(u) else PanelBig(u, unitKey) end
    end,
    segmented = function(u, unitKey)
        if unitKey == "party" then SegmentedParty(u) else SegmentedBig(u, unitKey) end
    end,
    token = function(u, unitKey)
        if unitKey == "party" then TokenParty(u)
        elseif unitKey == "boss" then BadgeBig(u, unitKey)
        else TokenBig(u, unitKey) end
    end,
    versus = function(u, unitKey)
        if unitKey == "party" then SlimParty(u)
        elseif unitKey == "player" or unitKey == "target" then VersusBig(u, unitKey)
        else SlimBig(u, unitKey) end
    end,
    slant = function(u, unitKey)
        if unitKey == "party" then SlantParty(u) else SlantBig(u, unitKey) end
    end,
    pill = function(u, unitKey)
        if unitKey == "party" then PillParty(u) else PillBig(u, unitKey) end
    end,
    pixel = function(u, unitKey)
        if unitKey == "party" then PixelParty(u) else PixelBig(u, unitKey) end
    end,
    brutal = function(u, unitKey)
        if unitKey == "party" then BrutalParty(u) else BrutalBig(u, unitKey) end
    end,
    neon = function(u, unitKey)
        if unitKey == "party" then Neon.Party(u) else Neon.Big(u, unitKey) end
    end,
    herald = function(u, unitKey)
        if unitKey == "party" then Herald.Party(u) else Herald.Big(u, unitKey) end
    end,
    seal = function(u, unitKey)
        if unitKey == "party" then Craft.SealParty(u) else Craft.SealBig(u, unitKey) end
    end,
    watercolor = function(u, unitKey)
        if unitKey == "party" then Craft.WaterParty(u) else Craft.WaterBig(u, unitKey) end
    end,
    -- 鬥陣特攻：choices ＝ 套用時彈窗挑的選項（Styles.OPTIONS.ow，Styles.Build 先過 ResolveChoices ⇒ variant 一定有值；
    -- 保險起見 nil 照樣當浮空）
    ow = function(u, unitKey, choices)
        local panel = (choices and choices.variant) == "panel"
        if unitKey == "party" then Ow.Party(u, panel) else Ow.Big(u, unitKey, panel) end
    end,
    -- 鬥陣特攻 2（六角頭像）：同一組變體
    ow2 = function(u, unitKey, choices)
        local panel = (choices and choices.variant) == "panel"
        if unitKey == "party" then OwHex.Party(u, panel) else OwHex.Big(u, unitKey, panel) end
    end,
}
-- 水墨四款：同一套排法，frame.ink 帶樣式 id（首領另有 InkBossFix，見 Styles.Build）
for _, id in ipairs(INK_IDS) do
    BUILDERS[id] = function(u, unitKey)
        if unitKey == "party" then InkParty(u, id) else InkBig(u, unitKey, id) end
    end
end
-- 專注目標的經典版面沒有頭像元件；這幾個樣式要一個
local FOCUS_NEEDS_PORTRAIT = { card = true, banner = true, badge = true, token = true, plaque = true,
                               slant = true, pill = true, pixel = true, brutal = true, neon = true, herald = true,
                               seal = true, watercolor = true, ow = true, ow2 = true }
for _, id in ipairs(INK_IDS) do FOCUS_NEEDS_PORTRAIT[id] = true end

-- 一張完整的單位設定表（跟 BuildDefaults().units[unitKey] 同形狀、全新的表）。
-- 不含玩家的保留欄位；要套保留清單用 Styles.Compose。
-- choices：套用時的選項（Styles.OPTIONS；nil ＝ 全部預設）。「某某的目標」照主框排，主框用同一份
function Styles.Build(unitKey, styleId, choices)
    if not (SUPPORTED[unitKey] and KNOWN[styleId]) then return nil end
    local ch = Styles.ResolveChoices(styleId, choices)
    local defaults = DB.BuildDefaults().units
    local u = defaults[unitKey]
    if not u then return nil end
    -- 專注目標的經典版面沒有頭像元件；有頭像的樣式要一個 ⇒ 借目標框預設的那份（3D、層級 3…），
    -- 位置與尺寸由各樣式給。回到經典時整張表換掉，這個元件就跟著消失
    if FOCUS_NEEDS_PORTRAIT[styleId] and unitKey == "focus" and not u.elements.portrait then
        u.elements.portrait = defaults.target.elements.portrait
    end
    if MINI[unitKey] then
        -- 經典＝預設值原樣；其餘照主框同一款樣式的那一份排
        if styleId ~= "classic" then
            local host
            if styleId == "token" and unitKey == "partytarget" then
                u.frame.w = 56
                host = TOKEN_PT_HOST
            else
                host = Styles.Build(MINI_HOST[unitKey], styleId, ch)
            end
            if host then MiniBuild(u, unitKey, host) end
        end
    else
        local fn = BUILDERS[styleId]
        if fn then
            fn(u, unitKey, ch)
            if unitKey == "boss" then
                BossFix(u)
                -- 水墨：BossFix 排完之後再讓開圓相（減益列與格距）
                if INK_STYLE[styleId] then InkBossFix(u) end
                -- 鬥陣特攻六角：框下方的施法條走斜線格
                if Styles.FLOAT_CB_LATTICE[styleId] then Styles.BossLattice(u) end
            end
        end
        -- 施法條（套用時選的，Styles.CASTBAR_OPTION）：樣式排完之後再改；經典（沒有 builder）也走。
        -- 沒選、這個單位不能用、選的跟原本一樣 ⇒ 上面排好的原樣，什麼都不動。不顯示的版面照原樣（開關只在玩家親手點過時才關，見 Styles.Compose）
        local mode = Styles.CastbarChoice(styleId, unitKey, ch.castbar)
        if (mode == "separate" or mode == "overlap") and mode ~= Styles.CastbarNaturalFor(styleId, unitKey, u) then
            if mode == "separate" then
                Styles.FloatCastbar(u, unitKey, styleId)
            else
                Styles.OverlapCastbar(u, unitKey, styleId)
            end
        end
    end
    -- 樣式自己帶的貼法（寵物框貼玩家框左側、水墨讓開圓相，理由與數字見 STYLE_ANCHOR／InkAnchor）；
    -- 寵物選「不重疊」時寵物的目標再往上抬（Styles.CastbarAnchor）
    local own = OwnAnchor(unitKey, styleId)
    own = Styles.CastbarAnchor(unitKey, styleId, ch, own or DefaultAnchor(unitKey)) or own
    if own then u.frame.anchor = DeepCopy(own) end
    -- 樣式自己帶的欄位（見 STYLE_FORCE）與框位置（STYLE_POS）
    for _, f in ipairs(StyleForce(unitKey, styleId) or {}) do PathSet(u, f, f.v) end
    u.frame.x = Styles.StylePosX(unitKey, styleId) or u.frame.x
    return u
end

-- 樣式 ＋ 玩家現有設定的保留欄位。試穿與套用都用這一份，兩邊才會一模一樣。
-- 套用時的選項（會改長相的那幾個）記在 u.styleOpts：ApplyMany 照樣寫進存檔（同一份）；試穿時預覽孿生每次重建都會
-- 再過一次 CopyPreserved（Options/Preview.lua 的 Rebuild，只帶樣式 id），靠它知道選了什麼（寵物的目標的貼法）。
-- castbarTouched：玩家這次在彈窗裡親手點過施法條那一題 ⇒ 掛暫時旗標 u.castbarForce（Styles.CastbarForce），
--   CopyPreserved 最後照它覆寫開關；沒點過（接受預選）、點卡片試穿 ⇒ 不掛、開關照存檔。⚠ 旗標不能進存檔（ApplyMany 拿掉）
function Styles.Compose(unitKey, styleId, choices, castbarTouched)
    local u = Styles.Build(unitKey, styleId, choices)
    if not u then return nil end
    local ch = Styles.ResolveChoices(styleId, choices)
    u.styleOpts = Styles.StoredChoices(styleId, ch)
    if castbarTouched then u.castbarForce = Styles.CastbarForce(styleId, unitKey, ch.castbar) end
    return Styles.CopyPreserved(u, ns.GetUnitDB(unitKey), unitKey, styleId, ch)
end

------------------------------------------------------------
-- 套用與復原
--
-- 復原快照只留一層、只放記憶體（不進 SavedVariables）：它是「剛剛手滑」的保險，
-- 不是版本紀錄。一次套用多個單位就一次復原那幾個。換設定檔時丟掉（快照是舊設定檔的）。
------------------------------------------------------------
local undo     -- { profile = 名字, units = { [unitKey] = 深拷貝 }, keys = { … } }

-- 原地 wipe 再灌回：uf.db、設定面板的 ctx 都抓著這張表的參照（同 DB.ResetUnit）
local function Replace(live, data)
    wipe(live)
    for k, v in pairs(data) do live[k] = v end
end

local function Finish(keys)
    -- 先放掉試穿（不重建：下面的 ApplySettings 會帶孿生照新的存檔重建一次）
    if ns.Preview and ns.Preview.ClearOverride then
        for _, key in ipairs(keys) do ns.Preview.ClearOverride(key, true) end
    end
    -- ⚠ 先派送再 ApplySettings：設定頁收到 StyleApplied 會先丟掉這幾個單位的快取面板、
    -- 正在顯示的那份排到下一幀重建（Options/Tab_Unit.lua）。反過來的話 SettingsApplied 會因為
    -- 文字條數變了，當場把正在顯示的表單重建一次，下一幀又再建一次
    ns.Fire("StyleApplied", keys)
    for _, key in ipairs(keys) do ns.ApplySettings(key) end
end

-- 回傳 true；戰鬥中或參數不對回 false（呼叫端印訊息）
-- opts.choices＝套用時的選項（Styles.OPTIONS，設定頁的彈窗問過玩家才帶；nil ＝ 全部預設）
-- opts.castbarTouched＝玩家在彈窗裡親手點過施法條那一題（開關才照選擇寫，見 Styles.Compose）
function Styles.ApplyMany(unitKeys, styleId, opts)
    if InCombatLockdown() then return false end
    if not (KNOWN[styleId] and ns.db and type(unitKeys) == "table") then return false end
    local ch = Styles.ResolveChoices(styleId, opts and opts.choices)
    -- 存進 udb.styleOpts 的：會改長相的那幾個（沒有 apply 的，含共用的施法條；沒挑的不存）。搬位置這種動作做完就算，不存
    local list = Styles.OptionList(styleId)
    local stored = Styles.StoredChoices(styleId, ch)
    local keys, built, snap = {}, {}, {}
    for _, key in ipairs(unitKeys) do
        local live = ns.GetUnitDB(key)
        local u = live and Styles.Compose(key, styleId, ch, opts and opts.castbarTouched)
        if u then
            for _, opt in ipairs(list) do
                if opt.apply and (not opt.units or opt.units[key]) then opt.apply(u, key, ch[opt.key]) end
            end
            keys[#keys + 1] = key
            built[key] = u
            snap[key] = DeepCopy(live)
        end
    end
    if #keys == 0 then return false end
    for _, key in ipairs(keys) do
        local u = built[key]
        u.castbarForce = nil       -- Compose 的暫時旗標（開關已經照它寫好了），不進存檔
        u.style = styleId          -- 不進預設值：舊玩家是 nil ＝ 沒有哪一張卡是「目前」
        u.styleOpts = stored and DeepCopy(stored) or nil   -- 同上，不進預設值
        Replace(ns.GetUnitDB(key), u)
    end
    undo = { profile = ns.profileName, units = snap, keys = keys }
    Finish(keys)
    return true
end

function Styles.Apply(unitKey, styleId)
    return Styles.ApplyMany({ unitKey }, styleId)
end

function Styles.CanUndo()
    return undo ~= nil and undo.profile == ns.profileName
end

-- 復原上一次套用的那幾個單位（快照裡記著是哪幾個）。回傳 true／false
function Styles.Undo()
    if InCombatLockdown() then return false end
    if not Styles.CanUndo() then return false end
    local u = undo
    undo = nil
    for _, key in ipairs(u.keys) do
        local live = ns.GetUnitDB(key)
        if live then Replace(live, u.units[key]) end
    end
    Finish(u.keys)
    return true
end

-- 換設定檔：快照是上一份設定檔的，復原過去等於把它寫進新的這份 ⇒ 丟掉
ns.RegisterCallback("ProfileChanged", "styles", function() undo = nil end)
