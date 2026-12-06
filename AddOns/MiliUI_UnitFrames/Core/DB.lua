------------------------------------------------------------
-- SavedVariables：MiliUI_UnitFrames_DB
-- 單一帳號設定檔。預設值轉譯自使用者原本調好的版面，邊框改為全域 1px 細框。
--
-- 座標語意：
--   units.<key>.frame.x/y = 框的 frame.point 那一點相對畫面（UIParent）frame.relPoint 那一點的偏移；
--                           兩個點預設 CENTER＝「框中心相對畫面中心」（v30 前只有這一種）
--   units.<key>.frame.anchor = 錨定在別的單位框上（on／to／point／relPoint／x／y，見 Core/UnitFrame.lua）
--   units.<key>.frame.scale = 整框縮放百分比；w/h 仍寫「未縮放」的尺寸，
--                           畫面上的實際大小是 w×scale%（中心不動）
--   global.scale          = 全域縮放百分比，**乘**在每個框自己的 scale 上
--                           （見 ns.FrameScale；全域拉動不會改寫任何一個框的值）
--   元件 x/y             = 相對單位框 TOPLEFT 的偏移（跟著整框縮放）
--   hpbar.texts／mpbar.texts 的 x/y = 相對**該條元件框** TOPLEFT（v22 起；條搬文字跟著搬）
--
-- 合併規則（堵死 boolean 預設值陷阱）：
--   * defaults 每個 boolean 都明寫 true/false，一律正向 enabled（廢除 hide）
--   * 使用者值只補 nil、永不覆蓋
------------------------------------------------------------
local _, ns = ...

local L = ns.L

ns.DB = {}
local DB = ns.DB

------------------------------------------------------------
-- 光環元件清單（Elements/Auras.lua 的元件、設定頁、預覽、自動步距、/muf debug 都照這一張走）
--
-- 放在這支而不是 Elements/Auras.lua：離線工具（Tests、樣式出圖）只載資料層，自動步距（Core/UnitFrame.lua）
-- 與樣式也要知道有哪幾列。新的光環元件加在這裡，別在各處另寫一份「buffs／debuffs」。
--   kind  buff ＝ 增益（1px 黑框）、debuff ＝ 減益（驅散類型色框）
--   row   一排小圖示（數量 num、可以有好幾組 AuraGroup）；沒有 row 的是舊式的單組多列（maxCount／perRow）
------------------------------------------------------------
ns.AURA_ELEMENTS = { "buffs", "debuffs", "important", "defensives" }
ns.AURA_KIND = { buffs = "buff", debuffs = "debuff", important = "debuff", defensives = "buff" }
ns.AURA_ROW = { important = true, defensives = true }
ns.AURA_ELEMENT_SET = {}
for _, name in ipairs(ns.AURA_ELEMENTS) do ns.AURA_ELEMENT_SET[name] = true end

------------------------------------------------------------
-- 共用小工具
------------------------------------------------------------
local function black(a) return { r = 0, g = 0, b = 0, a = a or 1 } end
local function white(a) return { r = 1, g = 1, b = 1, a = a or 1 } end

-- 減益黑名單的預設內容：嗜血／英勇類的疲勞（首領框除外，它永遠是敵方）。
-- 直接放進名單而不是另做一個勾選：玩家打開黑名單就看得到為什麼它不見了，
-- 想看回來就移除那一條。移除記成 false 不是 nil（見 AuraBlacklist.lua 的
-- RemoveFromBlacklist），否則 MergeDefaults 下次載入又會補回來。
-- 新的嗜血類技能出來時補在這裡，舊設定檔會自動補到；但要先確認
-- C_Secrets.GetSpellAuraSecrecy(id) 是 0，不然在友方身上無效。
-- （下面七個 2026-09-23 實測全是 0）
local SATED_DEBUFFS = {
    57723,    -- Exhaustion（英勇）
    57724,    -- Sated（嗜血）
    80354,    -- Temporal Displacement（時間扭曲）
    95809,    -- Insanity（寵物：Ancient Hysteria）
    160455,   -- Fatigued（寵物：Netherwinds）
    264689,   -- Fatigued（寵物：Primal Rage）
    390435,   -- Exhaustion（喚能師：Fury of the Aspects）
}
local function satedBlacklist()
    local t = {}
    for _, id in ipairs(SATED_DEBUFFS) do t[id] = true end
    return t
end

-- 小圖示（團標／隊長／休息戰鬥／PvP）的層級：覆蓋層裡最高的一階（文字 10／11 <
-- 施法條 12 < 觀察鈕 17 < 小圖示 21）。它們是浮在框上的徽章，壓過其他覆蓋層元件。
-- ⚠ 這是覆蓋層**內部**的相對值：文字／施法條／觀察鈕／小圖示實際的 frame level 都經
-- Core/UnitFrame.lua 的 ns.OverlayLevel 再加 OVERLAY_LEVEL_BASE（21），整層一律高於
-- 滑鼠高亮與選取邊框（19）；驅散光暈在框體外、層級 2，本來就在所有東西底下。
local ICON_LEVEL = 21

------------------------------------------------------------
-- 每個單位的 frame 區塊共通欄位（顯示條件／淡出／高亮）
--
-- 抽成一支的理由：這幾個鍵七個單位都要有，散在七處遲早漂掉。呼叫點已經寫了的值
-- 不覆蓋（例如 target 的 fadeOutOfRange 是 true），這裡只補「維持現狀」的預設。
--
--   scale             整框縮放，百分比（100 = 原始大小）
--   visShow*          顯示時機，**任一成立就顯示**；一個都沒開＝一直顯示
--   visHide* / visGroup / visOnlyInstances
--                     限制條件，任一不符就藏，而且**優先於**顯示時機
--                     （完整規則與巨集字串見 Core/Visibility.lua 的 DriverSpec）
--   clickWhenHidden   被顯示條件藏起來時仍可點擊選取（目前只有玩家框的設定頁有這個選項）
--   fadeOutOfRange    超出距離淡出（輪詢）
--   fadeOutOfCombat   脫戰淡出（吃事件）
--   oocShowWhenHurt   脫戰淡出的例外：血不滿時不淡（借血條的血量事件判）
--   oocShowWithTarget 脫戰淡出的例外：有目標時不淡
--   highlight         滑鼠移過時畫一圈高亮邊框
--   dispelHighlight   身上有魔法／詛咒／疾病／中毒／流血減益（敵方：激怒）時，
--                     框體畫一圈該類型顏色的邊框（Elements/DispelHighlight.lua）
--   targetHighlight   這個單位是你的目標時畫一圈邊框（預設只有首領框開；目標框不給）
--   ink               框後面的毛筆墨跡（Core/Ink.lua）："none"｜"splash"｜"wash"｜"zhu"｜"stroke"
--   inkAlpha／inkColor／inkAccent  墨跡的不透明度、墨色（圓相頭像框也用它）、朱色（只有朱墨用）
------------------------------------------------------------
-- 墨色與朱色的預設值：frameDef 拿複本、Core/Ink.lua 與 Elements/Portrait.lua 缺鍵時退回這兩張（唯讀、不要改它）
DB.INK_COLOR  = { r = 0.055, g = 0.055, b = 0.063, a = 1 }
DB.INK_ACCENT = { r = 0.72, g = 0.15, b = 0.12, a = 1 }
local function CopyColor(c) return { r = c.r, g = c.g, b = c.b, a = c.a } end

local function frameDef(o)
    if o.scale == nil then o.scale = 100 end
    -- 不錨定時的畫面位置：框的 point 貼畫面的 relPoint，位移 x/y（見下面錨定那一節）。
    -- 預設兩個 CENTER＝「框中心相對畫面中心」，跟加這兩個欄位以前一樣
    if o.point == nil then o.point = "CENTER" end
    if o.relPoint == nil then o.relPoint = "CENTER" end
    if o.visShowCombat == nil then o.visShowCombat = false end
    if o.visShowTarget == nil then o.visShowTarget = false end
    if o.visShowEnemy == nil then o.visShowEnemy = false end
    if o.visShowFocus == nil then o.visShowFocus = false end
    if o.visOnlyInstances == nil then o.visOnlyInstances = false end
    if o.visHideMounted == nil then o.visHideMounted = false end
    if o.visHideCombat == nil then o.visHideCombat = false end
    if o.visGroup == nil then o.visGroup = "any" end
    if o.clickWhenHidden == nil then o.clickWhenHidden = false end
    if o.fadeOutOfRange == nil then o.fadeOutOfRange = false end
    if o.fadeOutOfCombat == nil then o.fadeOutOfCombat = false end
    if o.oocShowWhenHurt == nil then o.oocShowWhenHurt = false end
    if o.oocShowWithTarget == nil then o.oocShowWithTarget = false end
    if o.highlight == nil then o.highlight = true end
    if o.dispelHighlight == nil then o.dispelHighlight = true end
    if o.targetHighlight == nil then o.targetHighlight = false end
    -- 框的底板（HUD 皮：半透明黑底＋1px 自己職業色的邊，Core/UnitFrame.lua 的 ns.ApplyPanel）。
    -- 新鍵由 MergeDefaults 補、預設關，不必遷移
    if o.panel == nil then o.panel = false end
    if o.panelAlpha == nil then o.panelAlpha = 0.6 end
    -- 底板的樣式（像素樣式，Core/Shapes.lua 的 PixelFrame）："hud"＝上面那種、"pixel"＝缺角黑框＋深紫內填＋斜面、
    -- "neon"＝霓虹面板（兩個角切角的深色內填＋掃描線＋單位色外框＋框外光暈，Core/Shapes.lua 的 NeonPanel）；
    -- panelPixel＝像素面板的粗細（版面單位）。新鍵由 MergeDefaults 補、預設 hud ＝ 跟加這兩個鍵以前一樣，不必遷移
    if o.panelStyle == nil then o.panelStyle = "hud" end
    if o.panelPixel == nil then o.panelPixel = 2 end
    -- 霓虹面板（panelStyle "neon"，Core/Shapes.lua 的 NeonPanel）：panelChamfer＝兩個切角的邊長（版面單位）、
    -- panelFlip＝切右上＋左下（頭像在右的框；false 切左上＋右下）。只有霓虹面板讀，新鍵由 MergeDefaults 補、不必遷移
    if o.panelChamfer == nil then o.panelChamfer = 6 end
    if o.panelFlip == nil then o.panelFlip = false end
    -- 框後面的墨跡（水墨四款樣式會打開，其他樣式也可以自己開，Core/Ink.lua 的 ns.ApplyInk）。
    -- 新鍵由 MergeDefaults 補、預設不畫，不必遷移
    if o.ink == nil then o.ink = "none" end
    if o.inkAlpha == nil then o.inkAlpha = 0.92 end
    if o.inkColor == nil then o.inkColor = CopyColor(DB.INK_COLOR) end
    if o.inkAccent == nil then o.inkAccent = CopyColor(DB.INK_ACCENT) end
    return o
end

------------------------------------------------------------
-- 錨定（frame.anchor，機制見 Core/UnitFrame.lua）與畫面位置（frame.x/y/point/relPoint）的換算
--
-- 「某某的目標」五個框與寵物框預設貼在主框上，主框搬家、改尺寸、換樣式都會跟著走。
-- 貼法**不是另外挑一組數字**，而是從兩個框的畫面矩形換算出來的（DB.ComputeAnchor／DB.AnchorBetween）：
-- 預設值、舊設定檔的遷移、設定頁「錨定到」切換走同一套，換算前後畫面上的位置相同。
--
-- 座標系：一律是「相對畫面中心」的 UIParent 單位（x 往右、y 往上），尺寸要乘上各自的縮放才是畫面上的大小。
-- 一個點在矩形裡的位置用 (FX, FY) 表示：左／下 0、中 0.5、右／上 1。所以
--   SetPoint(point, 宿主, relPoint, x, y)  ⇔  自己的 point 那一點 ＝ 宿主的 relPoint 那一點 ＋ (x, y)
--   ⇒ x = (自己左 + 寬 × FX(point)) − (宿主左 + 宿主寬 × FX(relPoint))，y 同理
-- 不錨定時宿主就是整個畫面（左 −畫面寬/2、底 −畫面高/2），frame.point／relPoint 預設 CENTER ⇒ 跟以前
-- 「框中心相對畫面中心」一模一樣（兩個 CENTER 時畫面寬高在式子裡互相抵掉，不必知道畫面多大）。
--
-- 換算出來的貼法挑哪一組點：看自己在宿主的哪一側（以前的 side），左右兩側頂緣對齊、上下兩側左緣對齊：
--   在右側  自己左上 對 宿主右上     在左側  自己右上 對 宿主左上
--   在上方  自己左下 對 宿主左上     在下方  自己左上 對 宿主左下
--   四側搭配任意位移可以表示任何相對位置，所以挑哪一側只影響「宿主改尺寸時哪一邊跟著走」。
-- 兩種情況算得出位移、但遷移／預設值給的是 **on = false（不錨定）**：
--   * 兩個框離得很遠（空隙超過 ANCHOR_MAX_GAP）—— 看起來是刻意分開擺的，主框搬家不該拖著它走
--   * 多格對多格（首領的目標 → 首領）而兩邊的排列方向或步距不同 —— 錨定是第 n 格貼第 n 格，
--     排法不同的話第 2 格以後會跑位
-- 設定頁是玩家自己選的，一律 on（見 Options/Tab_Unit.lua 的錨定那一節）。
-- frame.x/y 在錨定中不動：關掉錨定、或宿主沒生出來時退回原本的位置。
------------------------------------------------------------
local ANCHOR_PAIRS = {
    { "targettarget", "target" },
    { "targettargettarget", "targettarget" },
    { "focustarget", "focus" },
    { "pettarget", "pet" },
    { "bosstarget", "boss" },
    -- 寵物 → 玩家（v29）：預設貼法不走換算，用 DB.PET_ANCHOR（見下）
    { "pet", "player" },
}

-- 寵物框的貼法（預設值與三種樣式都是這一份，見 Core/Styles.lua 的 STYLE_ANCHOR）：
-- 右緣中點貼玩家框的左緣中點、留 10 ⇒ 垂直置中，框高跟玩家框不一樣（頭像卡 36 對 44）也一樣置中，
-- 不必像以前的「左側＝頂緣對齊」那樣另帶 y −4。10＝經典預設版面的間距（玩家左緣 −400、寵物右緣 −410）。
DB.PET_ANCHOR = { on = true, to = "player", point = "RIGHT", relPoint = "LEFT", x = -10, y = 0 }

-- 舊存檔的 side（v29 以前只有四側）→ point, relPoint。v30 遷移、執行期讀到沒遷移的表（匯入字串…）共用
DB.LEGACY_SIDES = {
    RIGHT  = { "TOPLEFT",    "TOPRIGHT" },
    LEFT   = { "TOPRIGHT",   "TOPLEFT" },
    TOP    = { "BOTTOMLEFT", "TOPLEFT" },
    BOTTOM = { "TOPLEFT",    "BOTTOMLEFT" },
}

local VALID_POINT = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}
DB.VALID_POINT = VALID_POINT

-- anchor 表的兩個點；缺欄位照舊 side 讀，連 side 都沒有就當以前的預設（右側）
function DB.AnchorPoints(a)
    local legacy = DB.LEGACY_SIDES[type(a) == "table" and a.side or "RIGHT"] or DB.LEGACY_SIDES.RIGHT
    local p = type(a) == "table" and VALID_POINT[a.point] and a.point or legacy[1]
    local r = type(a) == "table" and VALID_POINT[a.relPoint] and a.relPoint or legacy[2]
    return p, r
end

-- 不錨定時的兩個點（frame.point／relPoint；缺欄位＝CENTER，跟加這兩個欄位以前一樣）
function DB.ScreenPoints(f)
    local p = type(f) == "table" and VALID_POINT[f.point] and f.point or "CENTER"
    local r = type(f) == "table" and VALID_POINT[f.relPoint] and f.relPoint or "CENTER"
    return p, r
end

local function FX(p)
    if p:find("LEFT") then return 0 end
    if p:find("RIGHT") then return 1 end
    return 0.5
end
local function FY(p)
    if p:find("TOP") then return 1 end
    if p:find("BOTTOM") then return 0 end
    return 0.5
end
DB.PointFX, DB.PointFY = FX, FY

-- 矩形 = { l, b, w, h }（相對畫面中心）。點的位置
local function PointAt(rect, p)
    return rect[1] + rect[3] * FX(p), rect[2] + rect[4] * FY(p)
end

-- 自己的矩形 rect 要用 point 貼宿主矩形 host 的 relPoint：位移是多少
function DB.OffsetFor(rect, point, host, relPoint)
    local ax, ay = PointAt(rect, point)
    local bx, by = PointAt(host, relPoint)
    return ax - bx, ay - by
end

-- 反過來：照 point／relPoint／位移放上去之後，自己（寬 w 高 h）的矩形
function DB.PlaceRect(w, h, point, host, relPoint, x, y)
    local bx, by = PointAt(host, relPoint)
    return { bx + (x or 0) - w * FX(point), by + (y or 0) - h * FY(point), w, h }
end

-- 整個畫面的矩形（pw／ph＝UIParent 的寬高）
function DB.ScreenRect(pw, ph)
    return { -pw / 2, -ph / 2, pw, ph }
end

-- 這個框（設定表 f）在畫面上的縮放與尺寸。g ＝ 全域縮放（倍率）
local function FrameScaleOf(f, g)
    local s = g * (tonumber(f.scale) or 100) / 100
    if s <= 0 then s = 1 end
    return s, (tonumber(f.w) or 100) * s, (tonumber(f.h) or 30) * s
end
DB.FrameScaleOf = FrameScaleOf

-- 不錨定時這個框的矩形（frame.x/y/point/relPoint）。pw／ph 可以省略：兩個點都是 CENTER 時用不到
function DB.ScreenFrameRect(f, g, pw, ph)
    local _, vw, vh = FrameScaleOf(f, g)
    local p, r = DB.ScreenPoints(f)
    return DB.PlaceRect(vw, vh, p, DB.ScreenRect(pw or 0, ph or 0), r, tonumber(f.x) or 0, tonumber(f.y) or 0)
end

-- 預設版面裡最遠的一組是「目標的目標的目標」在「目標的目標」上方 84（中間隔著光環列），取 160 留餘裕
local ANCHOR_MAX_GAP = 160

local function Round2(v) return math.floor(v * 100 + 0.5) / 100 end
DB.Round2 = Round2

-- 兩個矩形 → 等價的貼法（point, relPoint, x, y）與兩框之間的空隙。挑點的規則見這一節開頭
function DB.AnchorBetween(me, host)
    local L, B, vw, vh = me[1], me[2], me[3], me[4]
    local R, T = L + vw, B + vh
    local hL, hB, hvw, hvh = host[1], host[2], host[3], host[4]
    local hR, hT = hL + hvw, hB + hvh
    local dcx, dcy = (L + R) / 2 - (hL + hR) / 2, (T + B) / 2 - (hT + hB) / 2
    local gapX = math.max(L - hR, hL - R, 0)
    local gapY = math.max(B - hT, hB - T, 0)
    local horizontal
    if gapX > 0 or gapY > 0 then
        horizontal = gapX >= gapY
    else
        -- 兩個矩形疊在一起：看中心差在哪個方向比較大（各自除以兩框的平均邊長）
        horizontal = math.abs(dcx) / ((vw + hvw) / 2) >= math.abs(dcy) / ((vh + hvh) / 2)
    end
    local side
    if horizontal then side = dcx >= 0 and "RIGHT" or "LEFT"
    else side = dcy >= 0 and "TOP" or "BOTTOM" end
    local pts = DB.LEGACY_SIDES[side]
    local x, y = DB.OffsetFor(me, pts[1], host, pts[2])
    return pts[1], pts[2], Round2(x), Round2(y), math.max(gapX, gapY)
end

-- 多格單位的步距（畫面單位）：直排是 spacing、橫排是框寬＋空隙，都乘縮放（同 ns.ApplyFramePosition）
local function StackStep(f, s)
    local growth = f.growth or "DOWN"
    if growth == "RIGHT" or growth == "LEFT" then
        return ((tonumber(f.w) or 100) + (tonumber(f.hSpacing) or 10)) * s
    end
    return (tonumber(f.spacing) or 47) * s
end

-- me／host：兩個框的 frame 設定表（都是不錨定的畫面座標）；multi：兩邊都是一份設定多個框的單位。
-- pw／ph（選用）：畫面寬高，只有 frame.point／relPoint 不是 CENTER 時才用得到（遷移與預設值都是 CENTER）
function DB.ComputeAnchor(me, host, hostKey, globalScale, multi, pw, ph)
    if type(me) ~= "table" or type(host) ~= "table" then return nil end
    local g = (tonumber(globalScale) or 100) / 100
    if g <= 0 then g = 1 end
    local s = FrameScaleOf(me, g)
    local hs = FrameScaleOf(host, g)
    local point, relPoint, x, y, gap = DB.AnchorBetween(DB.ScreenFrameRect(me, g, pw, ph),
                                                        DB.ScreenFrameRect(host, g, pw, ph))
    local on = gap <= ANCHOR_MAX_GAP
    if on and multi then
        if (me.growth or "DOWN") ~= (host.growth or "DOWN")
                or math.abs(StackStep(me, s) - StackStep(host, hs)) > 0.5 then
            on = false
        end
    end
    return { on = on, to = hostKey, point = point, relPoint = relPoint, x = x, y = y }
end

-- 舊設定檔補 frame.anchor（v23、v29 共用）：照玩家**現在**兩個框的位置換算出等價的貼法，
-- 畫面位置不變。已經有 anchor 表的不動；缺單位／缺欄位拿預設值補進來算（MergeDefaults 接著補的就是那些值）
local function MigrateAnchors(profile, hostOf)
    local units = profile.units
    if type(units) ~= "table" then return end
    local d = DB.BuildDefaults()
    local function View(key)
        local f = type(units[key]) == "table" and units[key].frame
        local df = d.units[key] and d.units[key].frame
        if type(df) ~= "table" then return nil end
        if type(f) ~= "table" then return df end
        local v = {}
        for _, k in ipairs({ "x", "y", "w", "h", "scale", "growth", "spacing", "hSpacing", "point", "relPoint" }) do
            if f[k] ~= nil then v[k] = f[k] else v[k] = df[k] end
        end
        return v
    end
    local gscale = type(profile.global) == "table" and profile.global.scale or d.global.scale
    for _, pair in ipairs(ANCHOR_PAIRS) do
        if hostOf[pair[1]] == pair[2] then
            local udb = units[pair[1]]
            local f = type(udb) == "table" and udb.frame
            if type(f) == "table" and f.anchor == nil then
                f.anchor = DB.ComputeAnchor(View(pair[1]), View(pair[2]), pair[2], gscale,
                    ns.MULTI_UNIT_KEYS and ns.MULTI_UNIT_KEYS[pair[1]] and ns.MULTI_UNIT_KEYS[pair[2]])
            end
        end
    end
end

-- 標準文字元件預設
local function textDef(o)
    o.enabled  = o.enabled ~= false
    o.size     = o.size or 12
    o.flags    = o.flags or "OUTLINE"
    o.justifyH = o.justifyH or "LEFT"
    o.justifyV = o.justifyV or "TOP"
    -- ⚠ 預設 10，不是 5。文字必須高於所有「條」：
    --   * 條的 level 是 0–6，5 夾在中間 ⇒ 施法條(6) 本來就會蓋住預設層級的文字
    --   * 超出距離的暗色遮罩最高到 9，低於它的文字會跟著被蓋暗（使用者要的是
    --     「條變暗、數字保持清晰」）
    -- 10 之上還留 11 給需要再壓一層的（既有的幾條文字就是用 11）。
    -- 這是覆蓋層內的相對值：實際 frame level 經 ns.OverlayLevel 墊到邊框之上。
    o.level    = o.level or 10
    o.color    = o.color or white(1)
    return o
end
-- 設定頁「新增文字」用同一支補欄位，新條目跟預設條目長得一樣
DB.TextDef = textDef

-- 大框（player/target 200×50）的 castbar 預設
-- own = 自己的施法條：單一顏色、不畫「不可打斷」的灰（只有敵方才需要標示）
--
-- ⚠ 這兩個框的施法條是 200×52 @ (0,0)，跟頭像 200×50 @ (0,0) **完全重疊**，
-- 所以填充不透明的話唱法時整片蓋住 3D 頭像。使用者定案：填充 0.3 + 開前緣亮點
-- ——薄薄一層色帶過去、頭像看得見，亮點負責標出進度到哪。
-- 專注／寵物／首領的施法條不疊在頭像上，維持 1.0 且不畫亮點。
local function bigCastbar(own)
    return {
        -- 施法條是暫時蓋住框內容的覆蓋層，唱法時本來就該把底下的名字／血量數字遮住：
        -- 12 是覆蓋層內的相對值（文字 10／11 < 施法條 12 < 觀察鈕 17），實際層級經 ns.OverlayLevel
        -- 墊到邊框之上。邊框與驅散光暈都畫在框體外面，跟這條不重疊（見 Core/UnitFrame.lua）。
        -- 高度 = 血條的 50：施法條蓋的是血條／頭像那塊，再高就會在
        -- 魔力條沒墊到的那一側露出去（玩家的魔力條右移 8、目標左移 8）
        enabled = true, x = 0, y = 0, w = 200, h = 50, level = 12,
        bg = black(0.8), timeFormat = "remainTotal",    -- 剩餘 / 總長（使用者定案，v27）
        showInterruptState = not own,   -- 自己的施法不套「不可打斷灰」也不畫盾牌
        showCompleteFlash = true, fadeTime = 0.5, interruptHold = 0.4,
        showSpark = true,               -- 填充前緣的亮點：填充變淡之後靠它讀進度
        barAlpha = 0.3,                 -- 只有彩色填充變淡；圖示與文字照樣清楚
        -- C8：你的斷法好了就換色。自己的施法沒有「能不能被斷」的意義，所以只有敵方開
        showInterruptReady = not own,
        -- 重要法術（暴雪的 C_Spell.IsSpellImportant 判定）換色，同樣只有敵方開
        showImportantCast = not own,
        -- 自己的施法條疊在頭像上，跟血條／資源條擠在同一塊。三個顏色各走各的很花，
        -- 統一成職業色之後整個框只剩一個色調。敵方要靠顏色分辨施法狀態，所以不開。
        classColorBar = own and true or false,
        -- C4：對誰施法。預設關（開了會多一行字，位置每個人喜好不同）
        showCastTarget = false,
        castTarget = { x = 0, y = -2, w = 196, h = 50, size = 10, flags = "OUTLINE",
                       justifyH = "RIGHT", justifyV = "MIDDLE",
                       color = { r = 1, g = 0.82, b = 0.4, a = 1 } },
        showShield = not own, shieldStyle = "blizzard", shieldScale = own and 1.2 or 1.4, shieldOffsetX = 0, shieldOffsetY = 0,
        spell = { x = 34, y = -2, w = 166, h = 50, size = 12, flags = "OUTLINE",
                  justifyH = "LEFT", justifyV = "MIDDLE", color = white(1) },
        time  = { x = -2, y = -35, w = 200, h = 12, size = 12, flags = "OUTLINE",
                  justifyH = "CENTER", justifyV = "MIDDLE", color = white(1) },
        icon  = { x = 10, y = -17, w = 20, h = 20 },
    }
end

------------------------------------------------------------
-- 預設值本體
------------------------------------------------------------
-- 有「填充方向」選項的條（見 ns.FillReversed）。預設全部從左到右，由 BuildDefaults 最後
-- 一次補上，不必在十個單位的字面表裡各寫一次
local FILL_DIRECTION_ELEMENTS = { "hpbar", "mpbar", "castbar", "manabar", "classpower" }

------------------------------------------------------------
-- 資源條的顏色：**單一來源**
--
-- Elements/ClassPower.lua 的 RESOURCES 不自己寫死顏色，一律從這裡取
-- （TOC 裡 Core\DB.lua 排在 Elements\ClassPower.lua 之前，那邊讀得到）。
-- 兩邊各寫一份的結果是：改了一邊忘了另一邊，「新玩家看到的預設色」跟
-- 「老玩家被 MergeDefaults 補出來的預設色」會不一樣，而且完全不報錯。
--
-- ⚠ 這張表是**唯讀的共用表**：設定面板的色票是「ctx.get 拿到 table 就原地改」，
-- 所以 classpower.colors 一定要拿 ResourceColors() 複製出來的那一份，
-- 不可以直接指向這裡（否則調一次顏色就把預設值本身改掉了，還會跨設定檔傳染）。
--
-- ComboPoints 多兩個欄位：盜賊天賦「超級充能器」與野德的「滿溢之力」會讓某幾格
-- 連擊點變成充能點，暴雪內建 UI 畫成藍色。值跟 Ayije_CDM 的
-- chargedColor／chargedEmptyColor 一致（見 Ayije_CDM/Config/Defaults.lua），
-- 這樣「跟隨冷卻管理器」勾掉之後顏色不會整個跳掉。
------------------------------------------------------------
local RESOURCE_COLORS = {
    Rage            = { color = { r = 0.78,  g = 0.25,  b = 0.25  } },
    Energy          = { color = { r = 1,     g = 0.96,  b = 0.41  } },
    Focus           = { color = { r = 1,     g = 0.5,   b = 0.25  } },
    RunicPower      = { color = { r = 0,     g = 0.82,  b = 1     } },
    LunarPower      = { color = { r = 0.3,   g = 0.52,  b = 0.9   } },
    Maelstrom       = { color = { r = 0,     g = 0.5,   b = 1     } },
    Insanity        = { color = { r = 0.4,   g = 0,     b = 0.8   } },
    Fury            = { color = { r = 0.788, g = 0.259, b = 0.992 } },
    HolyPower       = { color = { r = 0.914, g = 0.678, b = 0.275 } },
    ComboPoints     = { color             = { r = 1,    g = 0.96, b = 0.41 },
                        -- 充能且已填滿
                        chargedColor      = { r = 0.24, g = 0.60, b = 1.00 },
                        -- 充能但還沒填到：暗色，讓人在打滿之前就看得出哪幾格是充能格
                        chargedEmptyColor = { r = 0.12, g = 0.30, b = 0.50 } },
    Chi             = { color = { r = 0.71, g = 1,    b = 0.92 } },
    SoulShards      = { color = { r = 0.58, g = 0.51, b = 0.79 } },
    ArcaneCharges   = { color = { r = 0.25, g = 0.35, b = 0.98 } },
    Essence         = { color = { r = 0.28, g = 0.73, b = 0.92 } },
    Runes           = { color = { r = 0.77, g = 0.12, b = 0.23 } },
    MaelstromWeapon = { color = { r = 0.2,  g = 0.65, b = 1    } },
    TipOfTheSpear   = { color = { r = 1,    g = 0.6,  b = 0.2  } },
    SoulFragments   = { color = { r = 0.64, g = 0.19, b = 0.79 } },
}
DB.RESOURCE_COLORS = RESOURCE_COLORS

-- 每次呼叫都是一份全新的深複製（理由見上面的 ⚠）
local function ResourceColors()
    local out = {}
    for key, fields in pairs(RESOURCE_COLORS) do
        local t = {}
        for field, c in pairs(fields) do
            t[field] = { r = c.r, g = c.g, b = c.b }
        end
        out[key] = t
    end
    return out
end

-- DB.BuildDefaults 的各塊：每次呼叫都建一份全新的表（呼叫端會原地改回傳值，不能快取、不能共用子表）
local function GlobalDefaults()
    return {
        -- 整套框架的縮放（百分比）。跟每個框自己的 frame.scale **相乘**，
        -- 不改寫它們的值 —— 全域＝整套放大多少，個別＝這個框相對其他框的修正。
        scale       = 100,
        barTexture  = "satin",       -- 套組自製的 MiliUI Satin（Core/Media.lua）
        font        = "DEFAULT",
        borderSize  = 1,
        borderColor = black(1),
        numberFormat = "auto",       -- auto | wan | km | raw（見 Tags.NumberMode）
        percentDecimals = 0,
        -- 永恆版：[name] 要不要帶姓氏（預設帶；正式服沒有姓氏，這個鍵沒有作用）
        showSurname = true,
        -- 光環倒數的時間格式（Elements/Auras.lua）："mmss" 兩分鐘以內印 1:59、以上 3m｜"minutes" 2m → 90。
        -- 新鍵由 MergeDefaults 補，不必遷移
        auraTimeFormat = "mmss",
        previewBossDisplayID = 131474,   -- 預覽敵對單位的示範模型（薩拉塔斯 12.x 形態；117121 = TWW 形態）
        -- 超出距離的表現方式：
        --   dim   疊一層暗色（預設）。alpha 保持 1 ⇒ 背景不會透出來，顏色可預測，
        --         而且遮罩層級 9 夾在「非文字元件最高 8」與「文字最低 10」之間，
        --         條變暗、數字保持清晰。
        --   fade  整個框降 alpha（舊行為）。缺點是血條會跟背景混色 ——
        --         紅條疊在草地上變濁褐，亮背景上甚至會顯得更亮，語意剛好相反。
        oorStyle    = "dim",
        oorDim      = 0.35,          -- dim：暗色層的不透明度（0.55 太深，v8 調淺）
        oorAlpha    = 0.45,          -- fade：超出距離時整個框的透明度
        oocAlpha    = 0.5,           -- 脫戰時整個框的透明度（哪些框要淡出是每單位設的）
        -- 滑鼠移過的高亮邊框（開關在每單位的 frame.highlight）
        highlightColor = white(0.7),
        highlightSize  = 1,
        -- 選中目標的邊框（開關在每單位的 frame.targetHighlight）。比滑鼠高亮亮一階、
        -- 粗一格：兩個同時出現時要分得出哪一個是「選中」
        targetHighlightColor = white(1),
        targetHighlightSize  = 2,
        -- 驅散類型高亮（開關在每單位的 frame.dispelHighlight）：框外一圈光暈的寬度（版面單位）。
        -- v31 以前是框內 2px 邊框（dispelHighlightSize，v31 遷移刪掉）。
        dispelGlowSize = 6,
        -- 光暈一明一暗（使用者要的「會呼吸的發光」，2026-12-01）。動畫掛在光環容器外面那層
        dispelGlowPulse = true,
        -- 五種減益是團隊框常見的那組經典減益類型色（流血另補一個洋紅）；
        -- 激怒跟名條沿用暴雪預設的那個紅：暴雪的 DEBUFF_DISPLAY_INFO 沒有 Enrage
        -- 那一格，退到 None ＝ DEBUFF_TYPE_NONE_COLOR（#CC0000，wago.tools GlobalColor 查的）。
        -- ⚠ key 就是引擎的 dispelName，Elements/DispelHighlight.lua 直接拿去當
        --   includeDispelTypes，不要翻譯或改大小寫。
        dispelColors = {
            Magic   = { r = 0.2, g = 0.6, b = 1,   a = 1 },
            Curse   = { r = 0.6, g = 0,   b = 1,   a = 1 },
            Disease = { r = 0.6, g = 0.4, b = 0,   a = 1 },
            Poison  = { r = 0,   g = 0.6, b = 0,   a = 1 },
            Bleed   = { r = 1,   g = 0.2, b = 0.6, a = 1 },
            Enrage  = { r = 0.8, g = 0,   b = 0,   a = 1 },
        },
        -- 編輯模式拖曳時吸附到格線。預設關：沒開過設定的人不該看到框自己跳格
        snapToGrid  = false,
        strata      = "LOW",
        smoothBars  = true,
        pingFlash = true,            -- 隊友被 ping 時在框上閃 ping 標記（鏡射暴雪團隊框，Core/PingMark.lua）
        pingFlashSeconds = 3,        -- 閃幾秒（使用者指定預設 3，一般分頁可調 1～10；只看這個秒數，不跟暴雪的清除）
        showTooltip = true,          -- 滑鼠移到單位框顯示提示
        tooltipHideInCombat = false, -- 戰鬥中不顯示提示
        colors = {
            reaction = {
                [1] = { r = 1, g = 0, b = 0 },     [2] = { r = 0.8, g = 0, b = 0 },
                [3] = { r = 1, g = 0.3, b = 0 },   [4] = { r = 1, g = 1, b = 0 },
                [5] = { r = 0.4, g = 0.8, b = 0.2 },[6] = { r = 0, g = 0.9, b = 0 },
                [7] = { r = 0, g = 0.7, b = 0 },   [8] = { r = 0, g = 0.5, b = 0 },
                [9] = { r = 0.8, g = 1, b = 0.8 }, [10] = { r = 1, g = 0.8, b = 0.8 },
            },
            power = {
                [0] = { r = 0.2, g = 0.5, b = 1 },     -- 法力藍（其餘讀 PowerBarColor）
            },
            hpGreen = { r = 0, g = 0.5, b = 0, a = 1 },
            hpRed   = { r = 0.5, g = 0, b = 0, a = 1 },
            gray    = { r = 0.4, g = 0.4, b = 0.4, a = 0.8 },
            -- 寵物專精色（methods.petspec）。暴雪沒有官方配色（獸欄介面只換背景圖），
            -- 照職責挑：狂野＝輸出／嗜血紅、堅韌＝坦藍、狡詐＝機動紫。
            -- ⚠ 刻意避開綠：獵人職業色是綠的，而「沒有專精」會退回主人職業色 ——
            --   狡詐也用綠的話，「專精色生效」和「退回職業色」在獵人身上分不出來。
            petFerocity = { r = 0.85, g = 0.25, b = 0.2 },
            petTenacity = { r = 0.25, g = 0.5,  b = 0.9 },
            petCunning  = { r = 0.65, g = 0.35, b = 0.9 },
            bg      = black(0.4),
            shadow  = black(0.9),
            ------------------------------------------------------------
            -- 施法條配色：直接對齊 Platynator 名條的 autoColors
            -- （MiliUI/Config/Luxthos_Platynator.lua，也是玩家實際在跑的那組）。
            -- 名條與頭像框同時出現在畫面上，兩邊同一個狀態卻不同色最難讀。
            --
            -- Platynator 的優先序（上蓋下）也跟這裡一致：
            --   不可打斷 > 斷法就緒 > 重要法術 > 一般施法
            --
            -- 「重要法術」不需要自己維護法術清單 —— Platynator 也沒有。
            -- 它問的是 `C_Spell.IsSpellImportant(spellID)`，暴雪自己的 API。
            -- 詳見 Elements/Castbar.lua 的 ImportantTint。
            --
            -- ⚠ 一般施法**不能**用琥珀色：Platynator 的「斷法就緒」就是琥珀
            --   （1/0.741/0），舊的 cast 值 1/0.7/0 幾乎一模一樣，兩個狀態會分不出來。
            --   一般施法要留在橘色，琥珀讓給就緒。
            ------------------------------------------------------------
            important = { r = 0.761, g = 0.380, b = 1 },    -- Platy importantCast 紫
            cast    = { r = 0.906, g = 0.424, b = 0.2 },    -- Platy cast 橘
            channel = { r = 0.906, g = 0.424, b = 0.2 },    -- Platy 引導同色
            empowered = { r = 0.020, g = 0.776, b = 0.4 },  -- Platy empowered 綠
            fail    = { r = 1, g = 0.204, b = 0.145 },      -- Platy interrupted 紅
            notInterruptible = { r = 0.529, g = 0.529, b = 0.529 },  -- Platy uninterruptable 灰
            -- 斷法就緒（C8）：你的打斷技能好了，敵方施法條換這個色
            interruptReady = { r = 1, g = 0.741, b = 0 },   -- Platy interruptReady 琥珀
            -- ⚠ 完成色是 MiliUI 自己的（施法結束閃一下），Platynator 沒有對應項。
            -- 不想要就把每單位的「完成時著色」關掉，行為就跟 Platynator 一樣只淡出。
            complete = { r = 1, g = 1, b = 0 },
        },
        classification = {
            worldboss = L[" Boss"], rareelite = L[" Rare Elite"],
            elite = L[" Elite"], rare = L[" Rare"], normal = "", unknown = "??",
        },
    }
end

------------------------------------------------------------
local function UnitPlayerDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = -300, y = -225, w = 200, h = 50, fadeOutOfRange = false },
        elements = {
            -- 層級嚴格遞增：mp 條 0 / mp 框 1 / 血條背景 2 / 3D 頭像 3（去背）/ 血條前景 4
            -- （背景若跟 mp 框同層，mp 的黑框會浮上來透過半透明前景露出）
            portrait = { enabled = true, x = 0, y = 0, w = 200, h = 50, mode = "3d",
                         bg = { r = 0.165, g = 0.165, b = 0.165, a = 0 }, level = 3,
                         modelAlpha = 1, zoom = 1, rotation = 0,       -- 正面朝鏡頭（度）
                         modelOffsetX = 0, modelOffsetY = 0,      -- 設定面板顯示 ×100
                         fallback2D = true,
                         -- 形狀與外框（水墨樣式：圓形＋圓相，Elements/Portrait.lua）；新鍵由 MergeDefaults 補
                         shape = "square", ring = "none" },
            hpbar = { enabled = true, x = 0, y = 0, w = 200, h = 50, level = 4, bgLevel = 2, lossAlpha = 0.9,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[curhp] || ", x = -42, y = -2, w = 200, h = 50, size = 10,
                                   justifyH = "RIGHT", justifyV = "MIDDLE",
                                   color = { r = 0.851, g = 0.851, b = 0.851, a = 1 } },
                          textDef{ pattern = "[perchp]%", x = -2, y = -2, w = 200, h = 50, size = 13,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "class", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.5, bgAlpha = 1, border = true,
                      showHealPrediction = true, showAbsorb = true,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 疊加層顏色／方向沿用團隊框慣用的預設
                      healPredictionFollowBar = false, healPredictionColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,          -- 從右端往左長，讀起來像額外的血
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      -- 最大生命值被 debuff 壓低的那一截（Elements/Health.lua）：血條內容縮短、
                      -- 空出來那段畫這個色。新鍵由 MergeDefaults 補，不必遷移。
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 },
                      -- 仇恨提醒（Elements/HealthThreat.lua）：怪在打你 → 血條變紅閃爍。
                      -- 只有玩家框有這組鍵；新鍵由 MergeDefaults 補，不必遷移。
                      -- 何時提醒是三個勾選、符合任一個就亮：預設副本中＋隊伍中，單人在野外不亮
                      -- （被打是常態）；坦克專精也不亮（被打是本分）
                      threatWarn = true, threatInInstance = true, threatInGroup = true, threatSolo = false,
                      threatSkipTank = true,
                      threatFlash = true, threatColor = { r = 1, g = 0.1, b = 0.1, a = 0.8 } },
            mpbar = { enabled = true, x = 8, y = -8, w = 200, h = 50, level = 0,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 8,-8）
                          textDef{ pattern = "[curmp]/[maxmp]", x = 0, y = -3, w = 200, h = 50, size = 10,
                                   justifyH = "CENTER", justifyV = "BOTTOM", level = 11 },
                          textDef{ pattern = "[percmp]%", x = 2, y = -43, w = 200, h = 10, size = 10,
                                   justifyH = "RIGHT", justifyV = "BOTTOM", level = 11 },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            -- follow：左緣、寬度與 Y 的起算點跟著哪條走（Core/UnitFrame.lua 的 ns.FollowSpan）。預設能量條：
            -- 經典樣式算出來就是 x = 8、寬 200；x／totalw 留著給「不對齊」時用。
            -- y 從對齊的那條的**底邊**往下算（v26）：經典的能量條凸出框底 8，所以 -6 ＝ 以前的框底 -14
            classpower = { enabled = true, follow = "mpbar", x = 8, y = -6, totalw = 200, h = 6,
                           spacing = 1, rowSpacing = 2, level = 5,
                           barAlpha = 1, showText = true,
                           runeText = "countdown",  -- 死騎符文列的數字：countdown／count，showText 開著才有（見 ClassPower.lua 的 RuneText）
                           runeQueued = true,       -- 排隊中（還沒開始轉）的符文也算：印總等待秒數、填充照整段等待時間走（見 ClassPower.lua 的 RuneProgress）
                           resources = {},   -- [資源key] = false 表示關掉
                           -- 條件規則（見 Elements/ClassPower.lua 的「條件規則」）：
                           -- [資源key] = { rule, rule, ... }，由上而下第一條成立的就用它。
                           -- 跟 resources 一樣是**開放式鍵值表**、預設空的 ⇒ MergeDefaults
                           -- 走進來時沒有任何子鍵可補，不會替玩家生出規則；
                           -- 匯入（Options/Tab_Share.lua）只過濾頂層單位鍵，這張表原樣帶過去
                           conditions = {},
                           -- 每一種資源自己的顏色（見上面的 RESOURCE_COLORS）。
                           -- 每個 key 都寫進來，設定面板的色票才有一張**自己的**
                           -- table 可以原地改；新鍵由 MergeDefaults 補給老玩家。
                           -- ⚠ followAyije ＝「跟隨冷卻管理器（MiliUI_CooldownManager 或舊來源）」
                           -- 的顏色與條件。鍵名是存檔相容留下來的，**不要改名**。**刻意沒有預設值**：
                           -- nil 是有意義的第三態「玩家還沒碰過 ⇒ 冷卻管理器有載入就跟隨」，
                           -- 給了 true/false 就等於替玩家做了決定。
                           colors = ResourceColors() },
            -- 小魔力條：設定完全獨立，但錨點語意與外觀比照資源條
            -- （TOPLEFT 對框架 BOTTOMLEFT、底色＋1px 黑邊）。
            -- 版面（y 從能量條底邊起算，v26）：魔力條 y = 2（壓著能量條最下面 2px，＝以前的框底 -6）
            -- →2px→ 資源條（y = -6，6 高）不重疊
            manabar = { enabled = true, follow = "mpbar", x = 8, y = 2, w = 200, h = 6, level = 6,
                        color = { r = 0.2, g = 0.5, b = 1, a = 1 },   -- 法力藍
                        barAlpha = 1, bgAlpha = 0.8, border = true },
            -- 框層文字（名字／等級／狀態）。血量、能量數字在各自的條底下（hpbar.texts／mpbar.texts）
            texts = {
                textDef{ pattern = "[name]",   x = 3,   y = -3,  w = 200, h = 50, size = 15 },
                textDef{ pattern = "[level]",  x = 3,   y = -21, w = 140, h = 12 },
                textDef{ pattern = L["[gray_if_dead:Dead][gray_if_ghost:Ghost]"],
                         x = 0, y = 3, w = 200, h = 50, size = 14,
                         justifyH = "CENTER", justifyV = "BOTTOM" },
            },
            castbar = bigCastbar(true),
            -- 版面比照目標框（見那邊的說明），差別只在左右相反：玩家的魔力條
            -- 往**右**露 8，框體是 0~208。兩排都是 8 顆 × 24 ＋ 7 間距 = 199 寬：
            --   增益：x = 8 靠齊魔力條／資源條的左緣（不是血條左緣），右緣落在 207，
            --         y = -77 讓開框下那疊（魔力條露出的一截到 -58、資源條到 -20）
            --   減益：x = 0 對血條左緣、右緣落在 199，在框上 y = 4 往上長
            -- 舊預設兩排都是 y = -52，同時開的話會完全疊在一起。
            buffs  = { enabled = false, x = 8, y = -77, w = 24, h = 24,
                       maxCount = 16, perRow = 8, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = true, durationThreshold = 60, filterMode = "all",
                       -- 只有玩家框有這個鍵；新鍵由 MergeDefaults 補，不必遷移
                       rightClickCancel = true },
            debuffs = { enabled = false, x = 0, y = 4, w = 24, h = 24,
                        maxCount = 16, perRow = 8, growth = "LRBT", spacing = 1,
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = true, durationThreshold = 60, filterMode = "all",
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true,  x = 84,  y = 10, w = 20, h = 20, level = ICON_LEVEL },
                      -- 只有玩家框吃得到這兩個：
                      --   restAnimated   休息 zzZ 用暴雪內建的 flipbook 動畫
                      --   combatBlizzard 戰鬥改用內建 AttackIcon（原尺寸 16×16，不吃寬高設定）
                      status     = { enabled = true,  x = -8,  y = 10, w = 14, h = 14, level = ICON_LEVEL,
                                     restAnimated = true, combatBlizzard = false },
                      leader     = { enabled = true,  x = 7,   y = 10, w = 12, h = 12, level = ICON_LEVEL },
                      pvp        = { enabled = false, x = -15, y = -12, w = 28, h = 28, level = ICON_LEVEL },
                      -- 小隊編號（只在團隊裡顯示）：框右上角外側，右緣對齊框體 200。
                      -- 新鍵由 MergeDefaults 補、預設關，不必遷移
                      group      = { enabled = false, x = 156, y = 22, w = 44, h = 18, size = 11, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitTargetDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = 300, y = -225, w = 200, h = 50, fadeOutOfRange = true },
        elements = {
            -- 層級嚴格遞增：mp 條 0 / mp 框 1 / 血條背景 2 / 3D 頭像 3（去背）/ 血條前景 4
            -- （背景若跟 mp 框同層，mp 的黑框會浮上來透過半透明前景露出）
            portrait = { enabled = true, x = 0, y = 0, w = 200, h = 50, mode = "3d",
                         bg = { r = 0.165, g = 0.165, b = 0.165, a = 0 }, level = 3,
                         modelAlpha = 1, zoom = 1, rotation = 0,       -- 正面朝鏡頭（度）
                         modelOffsetX = 0, modelOffsetY = 0,      -- 設定面板顯示 ×100
                         fallback2D = true,    -- 副本小怪 3D 取不到時退 2D（2026-12-02 使用者改成預設勾選：用到 3D 頭像的樣式都要）
                         -- 形狀與外框（水墨樣式：圓形＋圓相，Elements/Portrait.lua）；新鍵由 MergeDefaults 補
                         shape = "square", ring = "none" },
            hpbar = { enabled = true, x = 0, y = 0, w = 200, h = 50, level = 4, bgLevel = 2, lossAlpha = 0.9,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[curhp] || ", x = -42, y = -2, w = 200, h = 50, size = 10,
                                   justifyH = "RIGHT", justifyV = "MIDDLE",
                                   color = { r = 0.851, g = 0.851, b = 0.851, a = 1 } },
                          textDef{ pattern = "[perchp]%", x = -2, y = -2, w = 200, h = 50, size = 13,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.5, bgAlpha = 1, border = true,
                      showHealPrediction = true, showAbsorb = true,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 疊加層顏色／方向沿用團隊框慣用的預設
                      healPredictionFollowBar = false, healPredictionColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,          -- 從右端往左長，讀起來像額外的血
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = -8, y = -8, w = 200, h = 50, level = 0,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 -8,-8）
                          textDef{ pattern = "[curmp]/[maxmp]", x = 0, y = -3, w = 200, h = 50, size = 10,
                                   justifyH = "CENTER", justifyV = "BOTTOM", level = 11 },
                          textDef{ pattern = "[percmp]%", x = 8, y = -43, w = 200, h = 10, size = 10,
                                   justifyH = "RIGHT", justifyV = "BOTTOM", level = 11 },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            -- 框層文字（名字／等級／狀態／種族職業）。血量、能量數字在各自的條底下
            texts = {
                textDef{ pattern = "[name]",   x = 3, y = -3,  w = 200, h = 50, size = 15 },
                textDef{ pattern = "[difficulty:level][difficulty:classification]",
                         x = 3, y = -21, w = 200, h = 14 },
                textDef{ pattern = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"],
                         x = 0, y = 3, w = 200, h = 50, size = 14,
                         justifyH = "CENTER", justifyV = "BOTTOM", level = 10 },
                textDef{ pattern = "[class_if_pc:race][class_if_pc:class][class_if_npc:creaturetype]",
                         x = 3, y = -16, w = 195, h = 50, size = 10, justifyV = "MIDDLE",
                         color = { r = 0.984, g = 1, b = 0.953, a = 0.861 } },
            },
            castbar = bigCastbar(),
            -- 上下兩排的右緣都落在 199（框體 200 減 1px 邊框）：
            --   增益 8×25 ＋ 7 間距 = 207，所以 x 要退到 -8
            --   減益 8×24 ＋ 7 間距 = 199，從 0 起算剛好
            -- 兩排尺寸不同是為了對齊右緣，不是打錯。
            buffs  = { enabled = true, x = -8, y = -62, w = 25, h = 25,
                       maxCount = 16, perRow = 8, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = true, durationThreshold = 60, filterMode = "all",
                       -- 目標是自己時可右鍵取消；新鍵由 MergeDefaults 補，不必遷移
                       rightClickCancel = true },
            debuffs = { enabled = true, x = 0, y = 4, w = 24, h = 24,
                        maxCount = 16, perRow = 8, growth = "LRBT", spacing = 1,
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = true, durationThreshold = 60, filterMode = "all",
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true,  x = 84, y = 10, w = 20, h = 20, level = ICON_LEVEL },
                      status     = { enabled = true,  x = -8, y = 10, w = 14, h = 14, level = ICON_LEVEL },
                      leader     = { enabled = true,  x = 7,  y = 10, w = 12, h = 12, level = ICON_LEVEL },
                      pvp        = { enabled = false, x = 176, y = -12, w = 28, h = 28, level = ICON_LEVEL },
                      -- 小隊編號：目標是團員時顯示**他的**小隊。位置同玩家框；
                      -- 下緣在 +4，跟觀察按鈕（上緣 +5）重疊 1 單位，小框層級較高會蓋在上面。
                      -- 減益列超過 6 顆會被蓋住
                      group      = { enabled = false, x = 156, y = 22, w = 44, h = 18, size = 11, level = ICON_LEVEL } },
            -- 觀察按鈕：點下去開觀察視窗。座標是使用者在遊戲裡調定的
            -- （框右上角外側，往上凸出 5）。
            -- 預設是「圖示直接浮在框上」——不畫邊框也不畫底色（使用者定案）；
            -- 圖本身帶描邊與投影，亮背景上也撐得住
            -- ⚠ 層級要在施法條**之上**：施法條本體 12，內部子框（條／圖示／文字／盾）
            -- 疊到 12+4=16，按鈕壓不過去的話唱法時就點不到。17 剛好在它上面、
            -- 又在小圖示（ICON_LEVEL 21）下面。整層再經 ns.OverlayLevel 墊到邊框之上。
            inspect = { enabled = true, x = 180, y = 5, w = 25, h = 25, level = 17, alpha = 1,
                        style = "glass", border = false, bgColor = black(0),
                        iconPadding = 0,
                        -- 戰鬥中不顯示（使用者定案）：打架時那顆按鈕沒用，還會擋到框的角落
                        hideInCombat = true },
        },
    }
end

------------------------------------------------------------
local function UnitTargetTargetDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = 470, y = -214, w = 120, h = 28, fadeOutOfRange = true },
        elements = {
            -- 條寬 119 不是 120：底下那排光環 6 顆 × 19 ＋ 5 個 1px 間距 = 119，
            -- 條跟光環整排等寬（使用者定案，見 v6 遷移）
            hpbar = { enabled = true, x = 0, y = 0, w = 119, h = 20, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 122, y = -2, w = 60, h = 10,
                                   justifyH = "LEFT", justifyV = "TOP" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      -- 治療預估仍然關著（跟護盾是不同的勾選）
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：全部單位一致（疊加層只對 cache.assist 的單位畫，
                      -- 敵人身上本來就不會出現，開著不會多花什麼）
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -20, w = 119, h = 10, level = 0,
                      texts = {},
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 0.6, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 0, y = 1, w = 120, h = 20,
                         justifyH = "CENTER", justifyV = "MIDDLE" },
            },
            -- 光環 19×19、上下各離框體 1（框體底緣 = 血條 20 ＋ 魔力條 10 = -30）
            buffs  = { enabled = true, x = 0, y = -31, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            -- 減益走 bossrole 而不是 all：目標的目標通常是坦或補的目標，這麼小的
            -- 一排位置有限，只有首領技能和職責相關的減益值得占位，其餘都是雜訊。
            debuffs = { enabled = true, x = 0, y = 1, w = 19, h = 19,
                        maxCount = 12, perRow = 6, growth = "LRBT", spacing = 1,
                        onlyMine = false, filterMode = "bossrole",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 54, y = 10, w = 15, h = 15, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
-- 目標的目標的目標（targettargettarget）
--
-- 「目標的目標在看誰」——打首領時通常是：目標＝首領、目標的目標＝坦、
-- 這一格＝坦在打的那隻（看得出坦有沒有被拉走）。
-- **元件整組照抄 targettarget**（使用者指定）：尺寸、顏色、文字、光環過濾都一樣，
-- 疊在它正上方看起來就是同一疊。只有 frame 的 y 跟 enabled 不同。
--
-- 預設位置：兩個框的光環方向相同（減益從上緣往上長、增益從下緣往下長），
-- 各最多 12 顆／每排 6 ⇒ 兩排 = 19 × 2 ＋ 1 間距 = 39 高。
--   目標的目標：中心 y = -214、高 28 ⇒ 上緣 -200
--     它的減益列：底 -199，兩排滿載時頂到 -160
--   這個框的增益列：底放 -158（跟上面那排留 2px）⇒ 頂 = -158 + 39 = -119
--   增益列在框頂往下 31 ⇒ 框頂 = -119 + 31 = -88，中心 = -88 - 14 = -102
--     它自己的減益列：底 -87，兩排滿載時頂到 -48
-- ⇒ 兩個框中間夾著「目標的目標的減益」與「這個框的增益」各兩排，滿載也不重疊。
-- ⚠ 改了這裡或 targettarget 的 maxCount／perRow／光環尺寸／框的 y，這個 y 要重算。
--
-- 預設不啟用（使用者指定）。
local function UnitTargetTargetTargetDefaults()
    return {
        enabled = false,
        frame = frameDef{ x = 470, y = -102, w = 120, h = 28, fadeOutOfRange = true },
        elements = {
            hpbar = { enabled = true, x = 0, y = 0, w = 119, h = 20, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 122, y = -2, w = 60, h = 10,
                                   justifyH = "LEFT", justifyV = "TOP" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -20, w = 119, h = 10, level = 0,
                      texts = {},
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 0.6, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 0, y = 1, w = 120, h = 20,
                         justifyH = "CENTER", justifyV = "MIDDLE" },
            },
            buffs  = { enabled = true, x = 0, y = -31, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            debuffs = { enabled = true, x = 0, y = 1, w = 19, h = 19,
                        maxCount = 12, perRow = 6, growth = "LRBT", spacing = 1,
                        onlyMine = false, filterMode = "bossrole",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 54, y = 10, w = 15, h = 15, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitFocusDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = 260, y = -115, w = 120, h = 30, fadeOutOfRange = true },
        elements = {
            hpbar = { enabled = true, x = 0, y = 0, w = 120, h = 20, level = 5,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 44, y = 6, w = 120, h = 10, size = 11,
                                   justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,      -- 跟目標框同款（0.4）
                      -- 治療預估仍然關著（跟護盾是不同的勾選）
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：全部單位一致（疊加層只對 cache.assist 的單位畫，
                      -- 敵人身上本來就不會出現，開著不會多花什麼）
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -20, w = 120, h = 10, level = 5,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 0,-20）
                          textDef{ pattern = "[curmp]/[maxmp]", x = 0, y = -1, w = 120, h = 10,
                                   size = 10, justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 0, y = -4, w = 120, h = 12,
                         justifyH = "CENTER", justifyV = "TOP" },
            },
            castbar = {
                enabled = true, x = -20, y = 20, w = 160, h = 10, level = 12, timeFormat = "remainTotal", showInterruptState = true, showCompleteFlash = true, fadeTime = 0.5, interruptHold = 0.4, showSpark = false, barAlpha = 1, showInterruptReady = true, showImportantCast = true,
                showCastTarget = false,
                castTarget = { x = 0, y = 18, w = 160, h = 10, size = 9, flags = "OUTLINE",
                              justifyH = "RIGHT", justifyV = "TOP",
                              color = { r = 1, g = 0.82, b = 0.4, a = 1 } },
                showShield = true, shieldStyle = "blizzard", shieldScale = 1.2, shieldOffsetX = 0, shieldOffsetY = 0,
                bg = black(1), border = true,
                spell = { x = 12, y = 7, w = 160, h = 10, size = 10, flags = "OUTLINE",
                          justifyH = "LEFT", justifyV = "TOP", color = white(1) },
                time  = { x = 0, y = 5, w = 160, h = 10, size = 8, flags = "OUTLINE",
                          justifyH = "RIGHT", justifyV = "TOP", color = white(1) },
                icon  = { x = 0, y = 0, w = 10, h = 10 },
            },
            -- 光環預設關。框體上方是施法條（y 10~20）與團隊標記，所以兩排都放下面：
            -- 減益緊貼框底（底緣 = 血條 20 ＋ 魔力條 10 = -30），增益接在它下面。
            -- 減益限一排（6 顆 × 20 = 框寬），換行就會壓到增益那排。
            debuffs = { enabled = false, x = 0, y = -31, w = 19, h = 19,
                        maxCount = 6, perRow = 6, growth = "LRTB", spacing = 1,
                        onlyMine = false, filterMode = "all",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            buffs  = { enabled = false, x = 0, y = -51, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 52, y = 12, w = 16, h = 16, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitFocusTargetDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = 360, y = -115, w = 70, h = 30, fadeOutOfRange = true },
        elements = {
            hpbar = { enabled = true, x = 0, y = 0, w = 70, h = 20, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 17, y = 14, w = 70, h = 50, size = 8,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      -- 治療預估仍然關著（跟護盾是不同的勾選）
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：全部單位一致（疊加層只對 cache.assist 的單位畫，
                      -- 敵人身上本來就不會出現，開著不會多花什麼）
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -20, w = 70, h = 10, level = 0,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 0,-20）
                          textDef{ pattern = "[curmp]/[maxmp]", x = 0, y = -1, w = 70, h = 10,
                                   size = 8, justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 0.6, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 0, y = 14, w = 70, h = 50, size = 10,
                         justifyH = "CENTER", justifyV = "MIDDLE" },
            },
            -- 光環預設關。排法跟旁邊的專注目標一樣（兩排都在框下方），兩個框的光環才會對齊；
            -- 框寬 70 ⇒ 一排 3 顆，減益限一排免得壓到增益。
            -- 減益走 bossrole：理由同目標的目標（這個位置通常是坦或補的目標）。
            debuffs = { enabled = false, x = 0, y = -31, w = 19, h = 19,
                        maxCount = 3, perRow = 3, growth = "LRTB", spacing = 1,
                        onlyMine = false, filterMode = "bossrole",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            buffs  = { enabled = false, x = 0, y = -51, w = 19, h = 19,
                       maxCount = 6, perRow = 3, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 27, y = 10, w = 16, h = 16, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitPetDefaults()
    return {
        enabled = true,
        frame = frameDef{ x = -470, y = -225, w = 120, h = 50, fadeOutOfRange = false },
        elements = {
            -- 3D 頭像：層級照玩家框那套三明治（mp 0 / hp 背景 2 / 頭像 3 / hp 前景 4），
            -- 底色 alpha 0 去背、血條前景半透明，模型才透得出來。
            -- 尺寸與座標是寵物框自己的（120 寬），不是跟玩家共用設定。
            -- 條寬 119 不是 120：跟目標的目標框同一個理由——底下那排光環
            -- 6 顆 × 19 ＋ 5 個 1px 間距 = 119，條跟光環整排等寬（使用者定案，見 v6 遷移）。
            -- 頭像夾在血條裡，寬度跟著條走。
            portrait = { enabled = true, x = 0, y = 0, w = 119, h = 40, mode = "3d",
                         bg = { r = 0.165, g = 0.165, b = 0.165, a = 0 }, level = 3,
                         modelAlpha = 1, zoom = 1, rotation = 0,
                         modelOffsetX = 0, modelOffsetY = 0,
                         fallback2D = true,
                         -- 形狀與外框（水墨樣式：圓形＋圓相，Elements/Portrait.lua）；新鍵由 MergeDefaults 補
                         shape = "square", ring = "none" },
            hpbar = { enabled = true, x = 0, y = 0, w = 119, h = 40, level = 4, bgLevel = 2, lossAlpha = 0.9,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 0, y = 15, w = 120, h = 40,
                                   justifyH = "RIGHT", justifyV = "BOTTOM" },
                          textDef{ pattern = "[curhp]/[maxhp]", x = -1, y = 2, w = 120, h = 40, size = 10,
                                   justifyH = "RIGHT", justifyV = "BOTTOM",
                                   color = { r = 0.851, g = 0.851, b = 0.851, a = 1 } },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.5, bgAlpha = 1, border = true,
                      -- 治療預估仍然關著（跟護盾是不同的勾選，要的話在單位→血條打開）
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：目標框有、Cell 也有，寵物沒理由沒有。
                      -- 自己的寵物 cache.assist 為真，過得了疊加層的 assist 閘門
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -40, w = 119, h = 10, level = 0,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 0,-40）
                          textDef{ pattern = "[curmp]/[maxmp]", x = 0, y = 40, w = 120, h = 50, size = 10,
                                   justifyH = "CENTER", justifyV = "BOTTOM", level = 11 },
                      },
                      colorMethod = "class", bgColorMethod = "classreactiondark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 3, y = -3, w = 120, h = 12, size = 13 },
                textDef{ pattern = "[level] [class:creaturetype]", x = 3, y = -18, w = 108, h = 10, size = 10 },
                textDef{ pattern = L["[gray_if_dead:Dead]"], x = 0, y = -2, w = 120, h = 40, size = 10,
                         justifyH = "CENTER", justifyV = "BOTTOM" },
            },
            castbar = {
                enabled = true, x = 0, y = 0, w = 119, h = 40, level = 12, timeFormat = "remainTotal",
                showInterruptState = false, showCompleteFlash = true, fadeTime = 0.5, interruptHold = 0.4, showSpark = false, barAlpha = 1, showInterruptReady = false, showImportantCast = false,
                showCastTarget = false,
                castTarget = { x = 0, y = -2, w = 116, h = 40, size = 9, flags = "OUTLINE",
                              justifyH = "RIGHT", justifyV = "MIDDLE",
                              color = { r = 1, g = 0.82, b = 0.4, a = 1 } },
                showShield = false, shieldStyle = "blizzard", shieldScale = 1.2, shieldOffsetX = 0, shieldOffsetY = 0,
                bg = black(0.5),
                spell = { x = 34, y = 5, w = 120, h = 50, size = 12, flags = "OUTLINE",
                          justifyH = "LEFT", justifyV = "MIDDLE",
                          color = { r = 1, g = 0.5, b = 0.2, a = 1 } },
                time  = { x = 0, y = -26, w = 120, h = 12, size = 12, flags = "OUTLINE",
                          justifyH = "CENTER", justifyV = "MIDDLE", color = white(1) },
                icon  = { x = 10, y = -11, w = 20, h = 20 },
            },
            -- 光環 19×19。減益在框上方離框體 1；增益在框底（血條 40 ＋ 魔力條 10 = -50）往下留 4：
            -- 層數的頂緣高出圖示 4（stackY = 4），留 1 的話數字會壓在框體上（v28；同目標框的留法）
            buffs  = { enabled = true, x = 0, y = -54, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            debuffs = { enabled = true, x = 0, y = 1, w = 19, h = 19,
                        maxCount = 12, perRow = 6, growth = "LRBT", spacing = 1,
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60, filterMode = "all",
                        blacklist = satedBlacklist() },
            -- 小圖示：寵物框原本沒有這個元件，永恆版才為了快樂度表情加上（獵人寵物，
            -- 不高興會掉傷害 ⇒ 預設開）。正式服整個不建，設定頁也不會多一顆「圖示」。
            -- 位置在框內右上角：名字靠左、血量數字靠右下，這一角是空的。
            icons = ns.IS_FOREVER and {
                enabled = true,
                -- showWhen：always 一律顯示／content 滿足以下才顯示／unhappy 不高興才顯示
                happiness = { enabled = true, x = 102, y = 0, w = 15, h = 15, level = ICON_LEVEL,
                              showWhen = "content" },
            } or nil,
        },
    }
end

------------------------------------------------------------
-- 寵物的目標（pettarget）
--
-- 「我的寵物在打誰／在扛誰」。跟 targettarget／focustarget 同一種角色，
-- 但**樣式跟著寵物框走**（使用者指定）：同樣 120 寬、條寬 119、同一組
-- 底色與 alpha，擺在寵物框正上方時看起來就是同一組東西的上下兩截。
--
-- 幾個跟寵物框不一樣的地方，都是「這個單位不是我們的」造成的：
--   * 魔力條走 power 不走 class：寵物框的 class 上色是「主人的職業色」，
--     套到一隻隨便的怪身上沒有意義（見 Core/Cache.lua 的 pet 分支）。
--   * 沒有 3D 頭像與施法條：跟另外兩個 <unit>target 框對齊，那兩個也沒有。
--   * 高度 30（血條 20 ＋ 魔力條 10），不是寵物框的 50。
--
-- 預設位置：寵物框正上方。寵物框中心 y = -225、高 50 ⇒ 上緣在 -200，
-- 而**寵物自己的減益列從上緣往上長**（elements.debuffs y = 1，19 高）
-- ⇒ 那一排佔到 -180。所以這個框的下緣放 -178（留 2px），
-- 中心 = -178 + 15 = -163。x 跟寵物框同一欄。
--
-- 預設不啟用（使用者指定）：需要的人自己去「單位 → 寵物的目標」打開。
local function UnitPetTargetDefaults()
    return {
        enabled = false,
        frame = frameDef{ x = -470, y = -163, w = 120, h = 30, fadeOutOfRange = false },
        elements = {
            -- 條寬 119 不是 120：跟寵物框同一個理由——底下那排光環
            -- 6 顆 × 19 ＋ 5 個 1px 間距 = 119，條跟光環整排等寬
            hpbar = { enabled = true, x = 0, y = 0, w = 119, h = 20, level = 4, lossAlpha = 0.9,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 0, y = 0, w = 116, h = 20, size = 11,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.5, bgAlpha = 1, border = true,
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：全部單位一致（疊加層只對 cache.assist 的單位畫，
                      -- 敵人身上本來就不會出現，開著不會多花什麼）
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -20, w = 119, h = 10, level = 0,
                      texts = {},
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 3, y = 0, w = 90, h = 20, size = 11,
                         justifyH = "LEFT", justifyV = "MIDDLE" },
            },
            -- 光環預設關（列表在這裡是為了讓設定面板長出那兩個切換鈕）。
            -- ⚠ 增益列往下長（y = -31），開起來會跟**寵物框自己的減益列**
            --   疊在一起——兩排都在這兩個框中間那段空白。要開的話把其中一邊
            --   的 y 挪開，或把這個框往上搬。
            buffs  = { enabled = false, x = 0, y = -31, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "all" },
            debuffs = { enabled = false, x = 0, y = 1, w = 19, h = 19,
                        maxCount = 12, perRow = 6, growth = "LRBT", spacing = 1,
                        onlyMine = false, filterMode = "all",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 54, y = 10, w = 15, h = 15, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
-- 隊伍（party1-4 共用一份設定，同 boss；不含自己，團隊交給團隊框）
--
-- 外觀是目標框同一套語言的縮小版（使用者選定）：3D 頭像鋪滿整框當底、半透明
-- 職業色血條疊在上面、能量條往左下錯開露一截。數字照目標框的比例縮：
-- 目標框 200×50、能量條錯 8 ⇒ 這裡 168×36、錯 5。
--
-- 預設不啟用（使用者指定）。啟用之後才建框、才藏暴雪隊伍框（Core/HideBlizzard.lua），
-- 所以新鍵由 MergeDefaults 補就好，不必遷移：舊設定檔補進來的也是 enabled = false。
--
-- 顯示條件預設「只在小隊」：進團隊 party1-4 依然存在（unit watch 照樣顯示），
-- 要靠這層閘藏起來，團隊交給團隊框。
--
-- 位置：畫面左側、玩家框（-300, -225）的左上方，第一格中心 (-560, 180)（使用者指定），
-- 往下長，整組跟玩家框（-300, -225）不重疊。
-- 格距**自動算**（autoSpacing，使用者指定；算法見 Core/UnitFrame.lua 的 ns.AutoStackStep）：
--   這一格往下占到哪（框高 36、能量條露到 41、增益開著就到 65）
--   ＋ 下一格往上占到哪（減益開著就是框頂上方 24）
--   ＋ stackGap（設定頁的「間距」＝剩下的空隙，預設 4）
--   預設（減益開、增益關）＝ 41 ＋ 24 ＋ 4 ＝ 69；兩排都開 93；兩排都關 45。
-- spacing = 93 只是 autoSpacing 關掉時的備用值（目前沒有開關可以關）。
local function UnitPartyDefaults()
    return {
        enabled = false,
        frame = frameDef{ x = -560, y = 180, w = 168, h = 36, growth = "DOWN", spacing = 93,
                          autoSpacing = true, stackGap = 4,
                          hSpacing = 10, fadeOutOfRange = true, visGroup = "party",
                          -- 隊伍包含自己（Core/PartySelf.lua）：預設關；開了之後預設自己排第一、單人時不顯示。
                          -- 新鍵由 MergeDefaults 補，不遷移。隊伍的目標條（自己那格也有一條）看的也是這三個鍵
                          includeSelf = false, selfFirst = true, selfWhenSolo = false },
        elements = {
            -- 層級嚴格遞增（同目標框）：mp 條 0 / mp 框 1 / 血條背景 2 / 3D 頭像 3（去背）/ 血條前景 4
            -- （背景若跟 mp 框同層，mp 的黑框會浮上來透過半透明前景露出）
            portrait = { enabled = true, x = 0, y = 0, w = 168, h = 36, mode = "3d",
                         bg = { r = 0.165, g = 0.165, b = 0.165, a = 0 }, level = 3,
                         modelAlpha = 1, zoom = 1, rotation = 0,
                         modelOffsetX = 0, modelOffsetY = 0,
                         fallback2D = true,
                         -- 形狀與外框（水墨樣式：圓形＋圓相，Elements/Portrait.lua）；新鍵由 MergeDefaults 補
                         shape = "square", ring = "none" },
            hpbar = { enabled = true, x = 0, y = 0, w = 168, h = 36, level = 4, bgLevel = 2, lossAlpha = 0.9,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）：右側、垂直置中
                          textDef{ pattern = "[perchp]%", x = -2, y = 0, w = 168, h = 36, size = 13,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid", bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.5, bgAlpha = 1, border = true,
                      showHealPrediction = true, showAbsorb = true,
                      healPredictionAlpha = 0.35,
                      healPredictionFollowBar = false, healPredictionColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            -- 能量條：跟血條同尺寸、往左下錯開 5（目標框是 8），只露出左緣與下緣一截
            mpbar = { enabled = true, x = -5, y = -5, w = 168, h = 36, level = 0,
                      texts = {},   -- 小框不放能量數字（空表＝玩家的選擇，MergeDefaults 不補）
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            -- 框層文字：名字（靠左、**上下置中**，使用者指定；讓出左邊的職責圖示）、狀態（底部置中）。
            -- 不放等級與種族職業：隊友等級一樣、職業看血條顏色就知道
            texts = {
                textDef{ pattern = "[name]", x = 19, y = 0, w = 110, h = 36, size = 13, justifyV = "MIDDLE" },
                -- 狀態（超出距離／離線／死亡／鬼魂…）：跟目標框同一條 key，九個語系早就有翻譯
                textDef{ pattern = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"],
                         x = 0, y = 2, w = 168, h = 36, size = 11,
                         justifyH = "CENTER", justifyV = "BOTTOM", level = 10 },
            },
            -- 施法條預設關。打開的話跟目標框一樣蓋在血條／頭像那塊（填充半透明＋前緣亮點），
            -- 不往框外長 —— 往下長會壓到下一格（格距只有 50）。
            -- 隊友是友方：不畫「不可打斷」灰、不換斷法就緒色、不標重要法術（那些是給敵方看的）
            castbar = {
                enabled = false, x = 0, y = 0, w = 168, h = 36, level = 12,
                bg = black(0.8), timeFormat = "remainTotal",
                showInterruptState = false, showCompleteFlash = true, fadeTime = 0.5, interruptHold = 0.4,
                showSpark = true, barAlpha = 0.3,
                showInterruptReady = false, showImportantCast = false, classColorBar = false,
                showCastTarget = false,
                castTarget = { x = 0, y = -2, w = 164, h = 36, size = 10, flags = "OUTLINE",
                               justifyH = "RIGHT", justifyV = "MIDDLE",
                               color = { r = 1, g = 0.82, b = 0.4, a = 1 } },
                showShield = false, shieldStyle = "blizzard", shieldScale = 1.2, shieldOffsetX = 0, shieldOffsetY = 0,
                spell = { x = 24, y = -2, w = 140, h = 36, size = 11, flags = "OUTLINE",
                          justifyH = "LEFT", justifyV = "MIDDLE", color = white(1) },
                time  = { x = -2, y = -24, w = 168, h = 12, size = 10, flags = "OUTLINE",
                          justifyH = "RIGHT", justifyV = "MIDDLE", color = white(1) },
                icon  = { x = 4, y = -10, w = 16, h = 16 },
            },
            -- 光環跟目標框同一套（使用者指定）：減益在框**上方**往上長（v42 起預設關，位置讓給重要減益）、增益在框**下方**。
            -- 對齊照目標框的規則：減益排對血條（框）、增益排對往左下錯開的能量條。
            -- 兩排都是 8 × 20 ＋ 7 間距 ＝ 167，剛好是條寬 168 減 1px 邊框：
            --   減益 x = 0、y = 4：離框頂 4，右緣 167（血條 0..168）
            --   增益 x = -5、y = -45：跟能量條同一個左緣（使用者指定），右緣 162（能量條 -5..163）；
            --                       框底 -36、能量條往下露到 -41，再留 4（同目標框 58 → 62）
            -- 減益 bossrole（isBossOrRoleAura）：首領技能與職責相關的減益——「這個隊友現在中了什麼該注意的」。
            -- 增益預設開、只看自己放的全部增益（2026-12-04 使用者定案，DB v40）：隊伍框要回答的是
            -- 「我放在這個隊友身上的東西還在不在」（持續恢復、外部減傷）。以前是預設關＋重大減傷。
            buffs  = { enabled = true, x = -5, y = -45, w = 20, h = 20,
                       maxCount = 8, perRow = 8, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60,
                       onlyMine = true, filterMode = "raidcombat" },
            -- 篩選 2026-12-07 起預設「全部」（DB v43，使用者同意遷移）：以前是「首領與職責」，而那一類現在全由重要減益顯示
            -- （excludeImportant 會把它扣掉）⇒ 打開減益列是空的。改成全部＝「重要減益沒顯示的其餘減益」。
            -- 減益列 2026-12-06 起預設關（DB v42，使用者同意遷移）：位置讓給下面的「重要減益」。
            -- 鍵與數字照舊留著，玩家自己打開就是原本那一排
            -- excludeImportant（只有隊伍框有）：重要減益開著時，這一排扣掉它已經顯示的類別（Core/AuraRecords.lua 的 ExcludeImportant）。
            --   新鍵、MergeDefaults 補成開，不遷移。⚠ 篩選模式 bossrole 而重要減益的首領職責也開著 ⇒ 這一排是空的（那一類全在重要減益那排）
            debuffs = { enabled = false, x = 0, y = 4, w = 20, h = 20,
                        maxCount = 8, perRow = 8, growth = "LRBT", spacing = 1,
                        onlyMine = false, filterMode = "all", excludeImportant = true,
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = true, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            -- 重要減益（只有隊伍框有這個鍵 ⇒ 別的單位設定頁不會出現這一頁）：
            -- 照成熟團隊框中央「重要減益」的做法，五類各一組 AuraGroup、宣告順序＝優先權、組與組互斥
            -- （Core/AuraRecords.lua 的 ImportantRecords）。num 是第一個有東西的類別的上限，其餘每類各多一顆，
            -- 五類全開最多 num ＋ 4 顆（AuraRecords.GroupBudget）。
            -- 位置＝原本減益列的位置（框上方、x 0、y 4、往右長、往上長）。
            -- centerOn：「以幾顆為準置中」—— 0 ＝ x 就是整排的左緣（跟減益列一樣）；n ≥ 1 ＝ x 是前 n 顆的中點，
            --   其餘往右長（12.1 讀不到實際顆數，真正的置中做不到，見 Elements/Auras.lua 的 AnchorContainer）。
            -- growth 只認 LRTB／LRBT：y 是整排的頂緣（往下長）或底緣（往上長）。
            -- 樣式套用時 x／y／w／h／growth 會對齊那款樣式的減益列（Core/Styles/Assemble.lua 的 PlaceAuraRows）
            important = { enabled = true, x = 0, y = 4, w = 20, h = 20, num = 3, spacing = 2,
                          centerOn = 0, growth = "LRBT", border = 2,
                          cats = { bossRole = true, priority = true, cc = true, raid = true, dispel = true },
                          short = false, shortSeconds = 8, limit = false, limitSeconds = 60,
                          bossBadge = true, dispelBadge = true,
                          showStack = true, stackSize = 10,
                          stackAnchor = "TOP", stackX = 0, stackY = 4,
                          durationText = true, durationThreshold = 60 },
            -- 減傷（預設關）：重大減傷與外部減傷兩組（互斥）。框內右緣、垂直置中、往左長：
            --   x ＝ 框寬 168 − 2 ＝ 166（往左長 ⇒ x 是整排的右緣）、y ＝ −(36 − 18) / 2 ＝ −9
            -- 樣式套用時照那款的框大小重算（同上 PlaceAuraRows）
            defensives = { enabled = false, x = 166, y = -9, w = 12, h = 18, num = 2, spacing = 1,
                           growth = "RLTB", big = true, ext = true,
                           showStack = false, stackSize = 10,
                           stackAnchor = "TOP", stackX = 0, stackY = 4,
                           durationText = true, durationThreshold = 60 },
            -- 小圖示比照目標框縮小：團標在框上緣正中、隊長在左上角外緣。
            -- 職責圖示（坦／補／輸出）只有隊伍框有這個鍵，在名字左邊（名字的 x 已經讓出來）
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 76, y = 8,  w = 16, h = 16, level = ICON_LEVEL },
                      leader     = { enabled = true, x = 5,  y = 8,  w = 10, h = 10, level = ICON_LEVEL },
                      -- 職責圖示跟名字同一條中線：(36 − 14) / 2 = 11
                      role       = { enabled = true, x = 3,  y = -11, w = 14, h = 14, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
-- 隊伍的目標（party1-4target 共用一份設定；預設不啟用，使用者指定）
--
-- 樣式比照目標的目標，但更短：一條 90×22 的小長方形（血條 16 ＋ 能量條 7，共用 1px）。
-- 沒有頭像、沒有光環 —— 它回答的只有「這個隊友現在在打誰／補誰」。
--
-- 位置：**錨定在對應的那一格隊伍框上**（frame.anchor，見 Core/UnitFrame.lua）：第 n 格貼隊伍第 n 格的
-- 右側、頂緣對齊、留 4。隊伍框搬家、改格距、換樣式，這一排都自己跟著走（使用者指定）。
-- frame.x/y／growth／spacing 只在「不錨定」或隊伍框沒啟用時才用得到，值是照隊伍框預設位置
-- 算出來的同一個地方：隊伍框中心 (-560, 180)、168×36 ⇒ 右緣 -476、頂 198；留 4 ⇒ 左緣 -472、
-- 中心 x = -472 + 45 = -427；頂對齊 ⇒ 中心 y = 198 − 11 = 187；格距同隊伍框 93。
local function UnitPartyTargetDefaults()
    return {
        enabled = false,
        frame = frameDef{ x = -427, y = 187, w = 90, h = 22, growth = "DOWN", spacing = 93,
                          hSpacing = 10, fadeOutOfRange = true, visGroup = "party",
                          anchor = { on = true, to = "party", point = "TOPLEFT", relPoint = "TOPRIGHT", x = 4, y = 0 } },
        elements = {
            hpbar = { enabled = true, x = 0, y = 0, w = 90, h = 16, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT
                          textDef{ pattern = "[perchp]%", x = -3, y = 0, w = 90, h = 16, size = 10,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid",
                      bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            -- 能量條 y = -15：疊在血條最下面那 1px 上，底 -22 ＝ 框底
            mpbar = { enabled = true, x = 0, y = -15, w = 90, h = 7, level = 0,
                      texts = {},
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            -- 名字寬 52：90 − 3 − 35（留給「100%」）
            texts = {
                textDef{ pattern = "[name]", x = 3, y = 0, w = 52, h = 16, size = 10,
                         justifyH = "LEFT", justifyV = "MIDDLE" },
            },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 38, y = 7, w = 14, h = 14, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitBossDefaults()
    return {   -- boss1-5 共用；boss1 在 frame.x/y，其餘依 growth/spacing 排
        -- 使用者實地調好的版面（2026-08-16 從 SavedVariables 原樣收進來，含位置）。
        -- 我們自己畫首領框、暴雪的已隱藏，所以位置與暴雪首領框無關。
        enabled = true,
        frame = frameDef{ x = 499, y = 319, w = 220, h = 32, growth = "DOWN", spacing = 80,
                         hSpacing = 10, fadeOutOfRange = true, targetHighlight = true },
        elements = {
            portrait = { enabled = true, x = 37, y = 50, w = 66, h = 66, mode = "3d",
                         bg = { r = 0, g = 0, b = 0, a = 0 },
                         modelAlpha = 1, zoom = 1, rotation = 0, level = 0, fallback2D = true,
                         -- 形狀與外框（水墨樣式：圓形＋圓相，Elements/Portrait.lua）；新鍵由 MergeDefaults 補
                         shape = "square", ring = "none" },
            hpbar = { enabled = true, x = 36, y = 0, w = 184, h = 14, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 36,0）
                          textDef{ pattern = "[perchp]%", x = 0, y = 10, w = 184, h = 22, size = 16,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      showHealPrediction = false, healPredictionFollowBar = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      healPredictionColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      -- 吸收盾獨立細條（C6）：預設關，開了就是血條外多一條
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            -- 自己掛在首領身上的減益（DoT／減速／破甲…）。
            --
            -- 版面：右緣對齊框架（x = 220 就是三條 bar 的右緣），往左長。
            -- 首領框的版面已經很滿 —— 頭像佔左上 x 37..103、名字在 y 13 附近、
            -- 血量% 靠右、三條 bar 佔 y 0..-36 —— 唯一連續的空白是
            -- 「頭像右邊、名字上面」那條，所以放在 y = 20、往左往上長。
            -- ⚠ growth 用 RLBT 不是 LRTB：從右緣往左長，圖示變多時往左延伸，
            -- 右緣永遠貼齊框架；用 LR 的話右緣會隨數量浮動，看起來就沒對齊。
            -- perRow 6 × 18px = 113 寬，左端落在 107，離頭像右緣（103）還有 4。
            --
            -- onlyMine 是這個元件的重點：首領身上別人的減益幾十個，
            -- 只有自己掛的才是「我該不該補」的資訊。
            debuffs = { enabled = true, x = 220, y = 10, w = 18, h = 18,
                        maxCount = 12, perRow = 6, growth = "RLBT", spacing = 1,
                        onlyMine = true, filterMode = "all",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = true, durationThreshold = 60 },
            -- 增益（預設關，使用者指定）：框**左側外面**一排，從右往左長（RLTB：x 釘的是整排右緣）。
            --   大小 23 見方 ＝ 血條＋能量條的高度（血條 0..-14、能量條 -13..-23，共用 1px ⇒ 23），
            --   y = 0 跟血條頂對齊、底落在能量條底。
            --   x = 12：團隊標記在 14..38（24 寬），再往左讓 2 才不會壓到標記。
            -- 顯示全部：首領身上的增益本來就少，而且多半就是要注意的那個（狂暴、護盾、易傷免疫）。
            buffs  = { enabled = false, x = 12, y = 0, w = 23, h = 23,
                       maxCount = 6, perRow = 6, growth = "RLTB", spacing = 1,
                       onlyMine = false, filterMode = "all",
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = true, durationThreshold = 60 },
            mpbar = { enabled = true, x = 36, y = -13, w = 184, h = 10, level = 4,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 36,-13）
                          textDef{ pattern = "[percmp]%", x = 0, y = -1, w = 184, h = 10, size = 10,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 40, y = 13, w = 160, h = 14, size = 18,
                         justifyH = "LEFT", justifyV = "MIDDLE", level = 10 },
                -- 狀態（超出距離／已標記／離線／死亡／靈魂）。置中壓在血條上，
                -- 跟目標框同一套寫法 —— key 也是同一條，9 個語系早就有翻譯了
                textDef{ pattern = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"],
                         x = 36, y = 0, w = 184, h = 14, size = 13,
                         justifyH = "CENTER", justifyV = "MIDDLE", level = 10 },
            },
            -- y = -25：能量條底在 -23，施法條**不跟它共用邊線**、留 2px 縫。
            -- 血條／能量條互疊 1px 是故意的（共用邊線），但施法條不能跟進：
            -- 選取邊框／滑鼠高亮是從血條＋能量條的外緣往外長的細線（見 Core/UnitFrame.lua
            -- 的 PlaceOutsideBody），2px 的白框要整條落在縫裡；施法條在覆蓋層、比細線高，
            -- 縫不夠就會在唱法時把白框底線吃掉一截。（v21 從 -22 挪到 -24：那時邊框畫在框體內、
            -- 層級高於施法條，-22 會從施法條上邊線劃過；v31 隨邊框外移再挪到 -25。）
            castbar = {
                enabled = true, x = 36, y = -25, w = 184, h = 14, level = 12,
                timeFormat = "remainTotal", showInterruptState = true,
                showCompleteFlash = true, fadeTime = 0.5, interruptHold = 0.4,
                showSpark = false, barAlpha = 1, showInterruptReady = true, showImportantCast = true,
                -- 首領對誰施法：條只有 14 高，字放在條**下方**才不會跟時間撞
                showCastTarget = false,
                castTarget = { x = 0, y = -16, w = 184, h = 12, size = 11, flags = "OUTLINE",
                               justifyH = "RIGHT", justifyV = "TOP",
                               color = { r = 1, g = 0.82, b = 0.4, a = 1 } },
                showShield = true, shieldStyle = "blizzard", shieldScale = 1.4,
                shieldOffsetX = 0, shieldOffsetY = 0,
                bg = black(0.7), border = true,
                spell = { x = 18, y = 0, w = 130, h = 14, size = 14, flags = "OUTLINE",
                          justifyH = "LEFT", justifyV = "MIDDLE", color = white(1) },
                time  = { x = 0, y = 0, w = 180, h = 14, size = 12, flags = "OUTLINE",
                          justifyH = "RIGHT", justifyV = "MIDDLE", color = white(1) },
                icon  = { x = 0, y = 0, w = 14, h = 14 },
            },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 14, y = 10, w = 24, h = 24, level = 10 } },
        },
    }
end

------------------------------------------------------------
-- 首領的目標（boss1-5target 共用一份設定，同 boss）
--
-- 「這隻首領正在打誰」——實戰上就是「坦有沒有接住」。跟 boss 一樣一份設定
-- 帶五個框，第 2 格起依 growth/spacing 排（見 ns.MULTI_UNIT_KEYS）。
--
-- **樣式參考首領框，但沒有 3D 頭像**（使用者指定）。另一個跟著來的差別：
-- 首領框的版面是「左邊 36 讓給頭像、名字擺在血條**上方**的表頭」，那整套
-- 排法存在的理由就是那顆頭像；頭像拿掉之後照抄只會留下一片空白，所以這裡
-- 改用其他 <unit>target 框那種「名字與血量都壓在條上」的緊湊版。
-- 留下來的是首領框的**數值**：血條 14 高、能量條 10 高、同一組顏色與 alpha。
--
-- 位置：首領框右手邊（使用者指定）。首領框中心 x = 499、寬 220 ⇒ 右緣 609，
-- 留 2px ⇒ 這個框左緣 611、中心 x = 671。垂直對齊上緣：首領框中心 y = 319、
-- 高 32 ⇒ 上緣 335，本框高 24 ⇒ 中心 y = 323。spacing 跟首領框同樣是 80，
-- 兩排才會一列對一列。
-- ⚠ 首領框那組座標本來就是照 16:9 ＋ 較低 UI 縮放的畫面調的（右緣 609 已經
--   很靠邊），再往右擺 120 寬在「UI 縮放 1.0 的 16:9」上會出畫面。預設關著，
--   而且設定頁與編輯模式都拖得動，需要的人自己挪。
--
-- 預設不啟用（使用者指定）。
local function UnitBossTargetDefaults()
    return {
        enabled = false,
        frame = frameDef{ x = 671, y = 323, w = 120, h = 24, growth = "DOWN", spacing = 80,
                          hSpacing = 10, fadeOutOfRange = true },
        elements = {
            -- 條寬 119 不是 120：底下那排光環 6 顆 × 19 ＋ 5 個 1px 間距 = 119
            hpbar = { enabled = true, x = 0, y = 0, w = 119, h = 14, level = 4,
                      texts = {   -- 座標相對血條 TOPLEFT（血條在 0,0）
                          textDef{ pattern = "[perchp]%", x = 0, y = 0, w = 116, h = 14, size = 11,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "classreaction", bgColorMethod = "solid",
                      bgColor = { r = 0.12, g = 0.12, b = 0.12, a = 1 },
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 0.4, bgAlpha = 1, border = true,
                      showHealPrediction = false,
                      healPredictionAlpha = 0.35,   -- 沒有預設值時滑桿顯示 min(0.1)，實際卻是 0.35
                      -- 護盾：全部單位一致（疊加層只對 cache.assist 的單位畫）。
                      -- 首領的目標多半是自己人，這條特別有用。
                      showAbsorb = true, absorbColor = { r = 1, g = 1, b = 1, a = 0.4 },
                      absorbReverseFill = true,
                      showOvershield = true, overshieldGlowReverse = false,
                      absorbBarPosition = "none", absorbBarHeight = 4, absorbBarGap = 1,
                      absorbBarColor = { r = 0.6, g = 0.85, b = 1, a = 1 },
                      overshieldColor = { r = 1, g = 1, b = 1, a = 1 },
                      showHealAbsorb = true, healAbsorbColor = { r = 1, g = 0.1, b = 0.1, a = 1 },
                      showMaxHealthLoss = true, maxHealthLossColor = { r = 0.4, g = 0.05, b = 0.05, a = 1 } },
            mpbar = { enabled = true, x = 0, y = -14, w = 119, h = 10, level = 0,
                      texts = {   -- 座標相對能量條 TOPLEFT（能量條在 0,-14）
                          textDef{ pattern = "[percmp]%", x = 0, y = 0, w = 116, h = 10, size = 9,
                                   justifyH = "RIGHT", justifyV = "MIDDLE" },
                      },
                      colorMethod = "power", bgColorMethod = "powerdark",
                      barColor = { r = 0.8, g = 0.8, b = 0.8, a = 1 },
                      barAlpha = 1, bgAlpha = 1, border = true },
            texts = {
                textDef{ pattern = "[name]", x = 3, y = 0, w = 80, h = 14, size = 11,
                         justifyH = "LEFT", justifyV = "MIDDLE" },
                -- 狀態（超出距離／已標記／離線／死亡／靈魂）。跟首領框同一條 key，
                -- 九個語系早就有翻譯了
                textDef{ pattern = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"],
                         x = 0, y = 0, w = 119, h = 14, size = 10,
                         justifyH = "CENTER", justifyV = "MIDDLE", level = 11 },
            },
            -- 光環：上下各一排，**預設都關**（使用者指定）。
            -- 打開之後預設只顯示「副本裡重大的那些」，不是全部（使用者指定）：
            --   增益 bigdef  ＝ BIG_DEFENSIVE，坦身上的大型防禦技能
            --   減益 bossrole＝ isBossOrRoleAura，首領技能與職責相關的減益
            -- 12.1 的過濾一律交給引擎，插件讀不到光環內容（見 Elements/Auras.lua）。
            -- ⚠ 這兩排連同框體一共占 24 ＋ 19 ＋ 19 ＝ 62 高，比 spacing 80 小，
            --   所以五格排下來不會互相壓到。改 spacing 時要一起看。
            buffs  = { enabled = false, x = 0, y = -25, w = 19, h = 19,
                       maxCount = 12, perRow = 6, growth = "LRTB", spacing = 1,
                       showStack = true, stackSize = 10,
                       stackAnchor = "TOP", stackX = 0, stackY = 4,
                       durationText = false, durationThreshold = 60, filterMode = "bigdef" },
            debuffs = { enabled = false, x = 0, y = 1, w = 19, h = 19,
                        maxCount = 12, perRow = 6, growth = "LRBT", spacing = 1,
                        onlyMine = false, filterMode = "bossrole",
                        showStack = true, stackSize = 10,
                        stackAnchor = "TOP", stackX = 0, stackY = 4,
                        durationText = false, durationThreshold = 60,
                        blacklist = satedBlacklist() },
            icons = { enabled = true,
                      raidtarget = { enabled = true, x = 54, y = 8, w = 16, h = 16, level = ICON_LEVEL } },
        },
    }
end

------------------------------------------------------------
local function UnitTotemDefaults()
    return {   -- 樣式 A 圖示膠囊列（使用者定案）
        enabled = true,
        style = "capsule",
        -- 座標語意與資源條同一組：TOPLEFT 對玩家框 BOTTOMLEFT（往下是負的），
        -- 玩家框搬家就自己跟著走。
        -- 版面：框底 →6→ 魔力條(y=-6, 6 高) →2→ 資源條(y=-14, 6 高) →5→ 召喚物(y=-25)
        -- follow：左緣與 Y 的起算點跟著哪條走（同資源條；圖示大小不跟），資源條不在就往上遞補。
        -- y = -17 從能量條底邊起算（v26），＝以前的框底 -25
        frame = { follow = "mpbar", x = 8, y = -17, iconSize = 28, spacing = 4, growth = "RIGHT", scale = 100 },
        colors = "accent",       -- "accent" | "element"
        swapEarthFire = true,
        showTimeText = true,     -- 圖示上的剩餘秒數
    }
end

function DB.BuildDefaults()
    local defaults = {
        schemaVersion = ns.DB_VERSION,

        global = GlobalDefaults(),

        units = {
            player             = UnitPlayerDefaults(),
            target             = UnitTargetDefaults(),
            targettarget       = UnitTargetTargetDefaults(),
            targettargettarget = UnitTargetTargetTargetDefaults(),
            focus              = UnitFocusDefaults(),
            focustarget        = UnitFocusTargetDefaults(),
            pet                = UnitPetDefaults(),
            pettarget          = UnitPetTargetDefaults(),
            party              = UnitPartyDefaults(),
            partytarget        = UnitPartyTargetDefaults(),
            boss               = UnitBossDefaults(),
            bosstarget         = UnitBossTargetDefaults(),
            totem              = UnitTotemDefaults(),
        },

        minimap = { hide = false, angle = 200 },
        optionsWindow = { x = 0, y = 0 },
    }
    for _, udb in pairs(defaults.units) do
        local els = type(udb) == "table" and udb.elements
        if type(els) == "table" then
            for _, name in ipairs(FILL_DIRECTION_ELEMENTS) do
                local e = els[name]
                if type(e) == "table" and e.fillDirection == nil then
                    e.fillDirection = "ltr"
                end
            end
            -- 形狀樣式（斜切／膠囊，Core/Shapes.lua）的新鍵，同上一次補給每個單位。新鍵由 MergeDefaults 補、不遷移：
            --   條  shape "rect"｜"slant"｜"pill"、shapeFlip（斜切鏡像成「\」）、shadow "none"｜"soft"
            --   頭像 shapeFlip、shadow、ringWidth（白圈每邊比頭像大多少；shape 與 ring 本來就在字面表裡）
            -- 預設值＝矩形、不鏡像、沒有陰影 ⇒ 跟加這幾個鍵以前一模一樣
            -- 1b（像素、新粗獷）再加，一樣不遷移：
            --   條  segments（shape "segments" 的格數，預設 10）、outline（粗外框，版面單位，0 ＝ 照舊 1px 邊）、
            --       shadowOffset（shadow "hard" 往右下偏多少，預設 3）
            --   頭像 outline、shadowOffset 同上；inset（模型與 2D 圖往內縮，0 ＝ 鋪滿）。ring 多一種 "pixel"（像素框，外擴 ringWidth）
            -- 2（霓虹、紋章）再加，一樣不遷移：
            --   血條 spark（填充遠端的亮點＋上緣亮線，Elements/Health.lua；預設關）
            --   外框色 outlineColor（條、頭像、文字底板）不放預設值：nil ＝ 照舊 borderColor，樣式要的時候自己給
            for _, name in ipairs({ "hpbar", "mpbar" }) do
                local e = els[name]
                if type(e) == "table" then
                    if e.shape == nil then e.shape = "rect" end
                    if e.shapeFlip == nil then e.shapeFlip = false end
                    if e.shadow == nil then e.shadow = "none" end
                    if e.segments == nil then e.segments = 10 end
                    if e.outline == nil then e.outline = 0 end
                    if e.shadowOffset == nil then e.shadowOffset = 3 end
                    if name == "hpbar" and e.spark == nil then e.spark = false end
                end
            end
            -- 光環倒數「依剩餘時間上色」（Elements/Auras.lua 綁 ColorCurve、點列表是 Core/AuraRecords.lua 的
            -- DurationColorPoints）：每個單位、每個光環元件都是同一組預設，在這裡補一次、不在各單位的字面表抄。
            -- 新鍵由 MergeDefaults 補、不遷移。顏色表的形狀跟設定頁色塊一致（{ r, g, b }）
            for _, name in ipairs(ns.AURA_ELEMENTS) do
                local e = els[name]
                if type(e) == "table" then
                    if e.durationColor == nil then e.durationColor = true end
                    if e.durationColors == nil then
                        e.durationColors = {
                            normal = { r = 1, g = 1, b = 1 },
                            warn   = { enabled = true, seconds = 10, r = 1, g = 1, b = 0 },
                            crit   = { enabled = true, seconds = 3,  r = 1, g = 0, b = 0 },
                        }
                    end
                end
            end
            local p = els.portrait
            if type(p) == "table" then
                if p.shapeFlip == nil then p.shapeFlip = false end
                if p.shadow == nil then p.shadow = "none" end
                if p.ringWidth == nil then p.ringWidth = 2 end
                if p.outline == nil then p.outline = 0 end
                if p.shadowOffset == nil then p.shadowOffset = 3 end
                if p.inset == nil then p.inset = 0 end
            end
        end
    end
    -- 「某某的目標」不提供驅散類型邊框（理由見 Elements/DispelHighlight.lua 的 IsOn）：預設值統一寫成關，
    -- 不靠每個單位的 frameDef 各自記得寫
    for key in pairs(ns.INDIRECT_UNIT_KEYS or {}) do
        local u = defaults.units[key]
        if u and u.frame then u.frame.dispelHighlight = false end
    end
    -- 「某某的目標」預設貼在主框上：貼法從上面寫的預設位置換算（見 ANCHOR_PAIRS 上面的說明）。
    -- 預設版面每一組都在 ANCHOR_MAX_GAP 之內、首領兩排的排法相同 ⇒ 全部 on。
    -- 寵物 → 玩家不走換算：換算會挑「左側＝頂緣對齊」，寵物框高跟玩家框不同的樣式就不置中，
    -- 改用寫死的 DB.PET_ANCHOR（右緣中點貼左緣中點），三種樣式也都是這一份
    for _, pair in ipairs(ANCHOR_PAIRS) do
        local me, host = defaults.units[pair[1]], defaults.units[pair[2]]
        if me and host then
            if pair[1] == "pet" then
                me.frame.anchor = ns.MiliUIDB.DeepCopy(DB.PET_ANCHOR)
            else
                me.frame.anchor = DB.ComputeAnchor(me.frame, host.frame, pair[2], defaults.global.scale,
                    ns.MULTI_UNIT_KEYS and ns.MULTI_UNIT_KEYS[pair[1]] and ns.MULTI_UNIT_KEYS[pair[2]])
            end
        end
    end
    return defaults
end

-- 條要不要反向填充（fillDirection：ltr 從左到右／rtl 從右到左）。
-- 缺鍵或不認得的值一律當從左到右 —— 那是加這個選項之前的樣子。
function ns.FillReversed(edb)
    return edb ~= nil and edb.fillDirection == "rtl"
end

------------------------------------------------------------
-- 明確 nil-merge：只補 nil、不覆蓋使用者值（共用層 Libs/MiliUIDB.lua 的 userSized，
-- 契約見 MiliUI/Libs/MiliUIDB/README.md）
------------------------------------------------------------
-- ⚠ 長度由設定檔自己決定的陣列：**不補洞**。
-- MergeDefaults 不分陣列與雜湊，`dst[4] == nil` 就整條補一份預設進去。對 texts 來說
-- 那是錯的：匯入一份條目較少的設定檔（對方版本較舊，或他自己刪過），補洞會讓框上
-- 多出幾行他沒設定過的文字 ⇒ 匯入的版面重現不出來。
-- 只列真正可變長度的鍵 —— 色票（reaction[1..10] 之類）是固定長度的陣列，仍要照補，
-- 否則缺項就永遠補不回來。
-- 判斷只看鍵名、不看深度：elements.texts（框層）與 v22 起的 elements.hpbar.texts／
-- elements.mpbar.texts（條自己的文字）都叫 texts，三個一起享有「不補洞」。
-- ⚠ **空表也算玩家的選擇**（v22 起）：設定頁可以刪條目，刪光的清單是 {}，以前的寫法
-- （cur[1] ~= nil 才算）會在下次載入把整串預設補回來 ⇒ 刪不掉。v22 遷移也靠這條：
-- 舊設定檔沒有任何血量文字時，它替 hpbar 建一張空的 texts，不能被補成預設那兩條。
-- 只有表**不存在**（新設定檔、加這個鍵之前的設定檔）才整串補預設。
local USER_SIZED_ARRAYS = { texts = true }
local MERGE_OPTS = { userSized = USER_SIZED_ARRAYS }

local MiliUIDB = ns.MiliUIDB
local function MergeDefaults(dst, src)
    MiliUIDB.MergeDefaults(dst, src, MERGE_OPTS)
end
DB.MergeDefaults = MergeDefaults

-- 遷移常用工具：走訪每個單位的某個元件表（含 nil 安全）
-- 用法：DB.EachElement(db, "castbar", function(cb, unitKey) ... end)
function DB.EachElement(db, elementName, fn)
    for unitKey, udb in pairs(db.units or {}) do
        local e = type(udb) == "table" and type(udb.elements) == "table" and udb.elements[elementName]
        if type(e) == "table" then fn(e, unitKey) end
    end
end

------------------------------------------------------------
-- 遷移
--
-- 分兩層：
--   帳號層  改的是 SV 的結構本身（例如 v2 的「單一設定 → 具名設定檔」），
--           只能在 DB.Migrate 裡做一次
--   設定檔層 改的是「一份設定檔的內容」，寫進 PROFILE_MIGRATIONS
--
-- 拆開的理由：**匯入字串**帶著自己的 schemaVersion，可能比目前舊。那一份要補遷移，
-- 但不能把帳號層的 schemaVersion 降下去——那會讓遷移在**所有**設定檔上重跑一次，
-- 而 v4 那步會把別人刻意選的「觀察者」圖示改成「放大鏡」。別份設定檔不該被一次匯入影響。
-- 見 Options/Tab_Share.lua 的 Share.Import。
--
-- 通則不變：只動「還是舊預設值」的欄位（值閘），使用者調過的不碰。
------------------------------------------------------------
-- [版本號] = 把一份設定檔補到那個版本要做的事。加條目時 ns.DB_VERSION 一起 bump。
-- v42 用：隊伍框的減益列（開著的那種）還是不是原廠。判準見 PROFILE_MIGRATIONS[42] 上面的說明
local function PartyDebuffsStock(party, d)
    if (d.filterMode ~= nil and d.filterMode ~= "bossrole") or (d.onlyMine ~= nil and d.onlyMine ~= false) then return false end
    -- 白名單：有任何一個打勾的 ID 就算動過
    if d.whitelist ~= nil then
        if type(d.whitelist) ~= "table" then return false end
        for _, on in pairs(d.whitelist) do
            if on then return false end
        end
    end
    -- 黑名單：一字不差是原廠那七顆（移除過的會記成 false，見 SATED_DEBUFFS 上面的說明）
    if d.blacklist ~= nil then
        if type(d.blacklist) ~= "table" then return false end
        local stock = satedBlacklist()
        for id, on in pairs(d.blacklist) do
            if on ~= true or not stock[id] then return false end
        end
        for id in pairs(stock) do
            if d.blacklist[id] ~= true then return false end
        end
    end
    -- 版面的比較基準
    local ref
    local base = type(party.styleBase) == "table" and type(party.styleBase.elements) == "table"
                 and party.styleBase.elements.debuffs
    if type(base) == "table" then
        ref = base
    elseif type(party.style) == "string" and ns.Styles and ns.Styles.Base then
        local ok, u = pcall(ns.Styles.Base, "party", party.style, party.styleOpts)
        ref = ok and type(u) == "table" and type(u.elements) == "table" and u.elements.debuffs or nil
        if type(ref) ~= "table" then return false end          -- 算不出來就當動過，不碰
    else
        ref = { x = 0, y = 4, w = 20, h = 20, maxCount = 8, perRow = 8, growth = "LRBT" }   -- v41 的原廠預設
    end
    for _, k in ipairs({ "x", "y", "w", "h", "maxCount", "perRow", "growth" }) do
        local v, r = d[k], ref[k]
        if v ~= nil and v ~= r then
            if not (type(v) == "number" and type(r) == "number" and math.abs(v - r) < 1e-6) then return false end
        end
    end
    return true
end

local PROFILE_MIGRATIONS = {

    -- v13：滑鼠移過的高亮邊框（frame level 20）壓在團隊標記等小圖示上頭 —— 那些圖示
    -- 故意突出框體上緣，邊框的頂線就從圖示中間劃過去。小圖示是浮在框上的徽章，本來
    -- 就該蓋過邊框，所以一律提到 ICON_LEVEL（21）。
    -- 首領框不在這步：使用者點名的是玩家／目標／目標的目標／專注目標／專注目標的目標。
    --
    -- ⚠ 版本號**跳過 12**，不是打錯。開發期間有一版把 DB_VERSION 推到 12 之後整包
    -- 丟掉，本機 SV 的 schemaVersionSeen 已經記著 12。DB.Migrate 的起點取
    -- max(schemaVersion, schemaVersionSeen)，用 12 的話這步會被當成「早就跑過」直接
    -- 跳過，而且是靜默的 —— 遊戲裡看起來就是「改了預設值卻沒生效」。
    --
    -- 值閘：只動還等於舊預設的層級。圖示的 level 沒開放給使用者調（Options 只給
    -- 顯示開關與位置尺寸），所以正常情況下都會命中。
    [13] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        -- 舊預設：團標 5（專注目標兩隻是 6）、其餘 10
        local OLD = {
            raidtarget = { [5] = true, [6] = true },
            status     = { [10] = true },
            leader     = { [10] = true },
            pvp        = { [10] = true },
        }
        for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget" }) do
            local udb = units[unit]
            local icons = type(udb) == "table" and type(udb.elements) == "table"
                          and udb.elements.icons
            if type(icons) == "table" then
                for kind, olds in pairs(OLD) do
                    local idb = icons[kind]
                    if type(idb) == "table" and olds[idb.level] then
                        idb.level = ICON_LEVEL
                    end
                end
            end
        end
    end,

    -- v10：文字預設從 5 提到 10（v9）之後，施法條的 6／7 就落到文字**底下**了 ——
    -- 唱法時遮不住底下的名字與血量數字，兩層字疊在一起。施法條本來就是覆蓋層，
    -- 層級應該高於文字。一律提到 12（文字用 10、少數 11）。
    -- 順帶把明寫 level = 6 的文字提到 10：那些會被血條的遮罩（level 4 → 遮罩 7）蓋暗。
    -- 值閘：只動「還等於舊預設」的那些數字，自己調過的一個都不碰。
    -- v11：玩家／目標的施法條 52 → 50。高度對齊血條——施法條蓋的是血條／頭像
    -- 那塊，52 會在魔力條沒墊到的那一側露出 2（玩家的魔力條右移 8、目標左移 8）。
    -- 值閘：只動還等於舊預設 52 的，自己調過高度的不碰。
    -- ⚠ 不能補進 v6：v6 已隨 1.1.0 發佈，跑過的設定檔不會重跑。
    [11] = function(profile)
        for _, unit in ipairs({ "player", "target" }) do
            local udb = profile.units and profile.units[unit]
            local cb = type(udb) == "table" and type(udb.elements) == "table"
                       and udb.elements.castbar
            if type(cb) == "table" and cb.h == 52 then cb.h = 50 end
        end
    end,

    [10] = function(profile)
        for _, udb in pairs(profile.units or {}) do
            if type(udb) == "table" and type(udb.elements) == "table" then
                local cb = udb.elements.castbar
                if type(cb) == "table" and (cb.level == 6 or cb.level == 7) then
                    cb.level = 12
                end
                local ts = udb.elements.texts
                if type(ts) == "table" then
                    for _, t in ipairs(ts) do
                        if type(t) == "table" and t.level == 6 then t.level = 10 end
                    end
                end
            end
        end
    end,

    -- v9：首領框補上「超出距離／死亡…」狀態文字（原本只有目標框有）。
    -- ⚠ 一定要配遷移：MergeDefaults 對 texts 這種長度由設定檔決定的陣列**不補洞**
    -- （v7 那次改的），所以光加進 BuildDefaults，既有設定檔一條都不會多出來。
    -- 值閘用「有沒有任何一條的 pattern 含 gray_if_oor」判斷，不比對在地化字串
    -- —— 玩家換過客戶端語系的話，比字面值會判錯。
    [9] = function(profile)
        -- (a) 所有單位：文字的預設層級 5 → 10。
        -- 5 會被超出距離的暗色遮罩（最高 9）蓋住，也會被施法條（6）蓋住。
        -- 值閘：只動「還等於舊預設 5」的，自己調過層級的一條都不碰。
        for _, udb in pairs(profile.units or {}) do
            local ts = type(udb) == "table" and type(udb.elements) == "table"
                       and udb.elements.texts
            if type(ts) == "table" then
                for _, t in ipairs(ts) do
                    if type(t) == "table" and t.level == 5 then t.level = 10 end
                end
            end
        end

        -- (b) 首領框補上狀態文字
        local boss = profile.units and profile.units.boss
        local texts = boss and boss.elements and boss.elements.texts
        if type(texts) ~= "table" then return end
        for _, t in ipairs(texts) do
            if type(t) == "table" and type(t.pattern) == "string"
               and t.pattern:find("gray_if_oor", 1, true) then
                return                      -- 已經有了（或使用者自己加過）
            end
        end
        texts[#texts + 1] = textDef{
            pattern = L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"],
            x = 36, y = 0, w = 184, h = 14, size = 13,
            justifyH = "CENTER", justifyV = "MIDDLE", level = 10 }
    end,

    -- v8：暗色層 0.55 太深，預設調成 0.35。
    -- ⚠ oorDim 在 v7 就已經被 MergeDefaults 補進每一份設定檔了 ⇒ 光改 BuildDefaults
    -- 對已經載入過的人完全沒用（MergeDefaults 只補 nil）。所以要配這條。
    -- 值閘：只動「還等於 v7 舊預設」的那些，自己拉過滑桿的一個都不碰。
    [8] = function(profile)
        local g = profile.global
        if type(g) ~= "table" then return end
        if type(g.oorDim) == "number" and math.abs(g.oorDim - 0.55) < 0.001 then
            g.oorDim = 0.35
        end
    end,

    -- v7：超出距離的預設表現從「整個框降 alpha」改成「疊一層暗色」。
    --
    -- oorStyle 是全新的鍵，MergeDefaults 本來就會把新預設補給所有設定檔 ——
    -- 所以這條遷移**不是**為了保留舊樣子，而是為了認出「刻意調過的人」：
    -- 動過 oorAlpha 就代表他對淡出的強度有意見、是有意識選過的，那份留在 fade。
    -- 沒動過的（絕大多數）直接吃新預設，那正是這次要修的畫面。
    [7] = function(profile)
        local g = profile.global
        if type(g) ~= "table" then return end
        if g.oorStyle ~= nil then return end          -- 已經有值就別碰
        if type(g.oorAlpha) == "number" and math.abs(g.oorAlpha - 0.45) > 0.001 then
            g.oorStyle = "fade"
        end
    end,

    -- v3：觀察按鈕的圖示改用自製圖，樣式代號跟著換名。
    -- 暴雪的 atlas 在 Midnight 被拿掉了（微型選單重畫），留著舊值只會退成備援圖示。
    [3] = function(profile)
        local RENAME = { character = "inspector", magnifier = "glass", question = "round" }
        for _, udb in pairs(profile.units or {}) do
            local e = type(udb) == "table" and type(udb.elements) == "table" and udb.elements.inspect
            if type(e) == "table" and RENAME[e.style] then e.style = RENAME[e.style] end
        end
    end,

    -- v4：觀察按鈕預設改成「純放大鏡、不要外框」。值閘——只動仍等於 v3 預設的欄位，
    -- 自己調過樣式／邊框／底色的人不碰。
    [4] = function(profile)
        for _, udb in pairs(profile.units or {}) do
            local e = type(udb) == "table" and type(udb.elements) == "table" and udb.elements.inspect
            if type(e) == "table" then
                if e.style == "inspector" then e.style = "glass" end
                if e.border == true then e.border = false end
                if e.iconPadding == 2 then e.iconPadding = 0 end
                local c = e.bgColor
                if type(c) == "table" and c.r == 0 and c.g == 0 and c.b == 0 and c.a == 0.6 then
                    c.a = 0
                end
            end
        end
    end,

    -- v5：施法條配色改成對齊 Platynator 名條（見 BuildDefaults 的 colors 區塊）。
    --
    -- 值閘：只換「還等於舊預設」的那幾個色，自己調過顏色的人一個都不碰。
    -- 沒有這一步的話改預設值等於白改 —— MergeDefaults 只補 nil，舊設定檔裡已經
    -- 存著舊顏色，改了 BuildDefaults 也不會生效。
    [5] = function(profile)
        local colors = profile.global and profile.global.colors
        if type(colors) ~= "table" then return end
        local function repaint(key, or_, og, ob, nr, ng, nb)
            local c = colors[key]
            if type(c) == "table" and c.r == or_ and c.g == og and c.b == ob then
                c.r, c.g, c.b = nr, ng, nb
            end
        end
        repaint("cast",             1,    0.7,  0,   0.906, 0.424, 0.2)
        repaint("channel",          0,    1,    0,   0.906, 0.424, 0.2)
        repaint("fail",             1,    0,    0,   1,     0.204, 0.145)
        repaint("notInterruptible", 0.53, 0.53, 0.53, 0.529, 0.529, 0.529)
        repaint("interruptReady",   0.20, 0.85, 1,   1,     0.741, 0)
    end,

    -- v6：光環貼齊框架。
    --
    -- 目標框的增益整排原本被推到 x = -10，比魔力條左緣還多出去 2。增益貼在框底下、
    -- 上緣挨著魔力條，對齊的基準就是魔力條左緣（-8）——不是血條左緣。
    -- 框上方那排減益沒有魔力條，維持對齊血條左緣的 0。
    --
    -- 間距則是反過來讓減益跟著增益走——「框體底緣」不是框架底緣，魔力條還往下露
    -- 一截（目標框 8），所以增益的間距一直比減益小。舊值 4 對 8，減益改成跟增益等距。
    --
    -- 目標的目標框、寵物框整組換成使用者實地調好的版面（2026-08-19 從 SavedVariables 收進來）：
    -- 血條／魔力條（寵物還有頭像、施法條）120 → 119、光環 20 → 19，因為 6 顆 × 19 ＋ 5 × 1 = 119
    -- 剛好跟條等寬；上下間距各 1（目標的目標：增益 -32 → -31、減益 5 → 1；
    -- 寵物：增益 -52 → -51、減益 5 → 1）。
    --
    -- 值閘：只動仍等於舊預設的那個值，自己拉過位置的不碰。
    [6] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end

        local function gate(tbl, key, old, new)
            if type(tbl) == "table" and tbl[key] == old then tbl[key] = new end
        end

        local t = type(units.target) == "table" and units.target.elements
        if type(t) == "table" then
            gate(t.buffs, "x", -10, -8)
            gate(t.debuffs, "y", 8, 4)
        end

        local tt = type(units.targettarget) == "table" and units.targettarget.elements
        if type(tt) == "table" then
            gate(tt.hpbar, "w", 120, 119)
            gate(tt.mpbar, "w", 120, 119)
            gate(tt.buffs, "w", 20, 19)
            gate(tt.buffs, "h", 20, 19)
            gate(tt.buffs, "y", -32, -31)
            gate(tt.debuffs, "w", 20, 19)
            gate(tt.debuffs, "h", 20, 19)
            gate(tt.debuffs, "y", 5, 1)
            -- 2 是這一步定案前的過渡值（沒發佈過，只有本機的設定檔跑到），一併收掉
            gate(tt.debuffs, "y", 2, 1)
        end

        local pet = type(units.pet) == "table" and units.pet.elements
        if type(pet) == "table" then
            gate(pet.portrait, "w", 120, 119)
            gate(pet.hpbar, "w", 120, 119)
            gate(pet.mpbar, "w", 120, 119)
            gate(pet.castbar, "w", 120, 119)
            gate(pet.buffs, "w", 20, 19)
            gate(pet.buffs, "h", 20, 19)
            gate(pet.buffs, "y", -52, -51)
            gate(pet.debuffs, "w", 20, 19)
            gate(pet.debuffs, "h", 20, 19)
            gate(pet.debuffs, "y", 5, 1)
            gate(pet.debuffs, "y", 2, 1)   -- 同上，過渡值
        end
    end,

    -- v14：玩家框的增益／減益版面比照目標框。
    --
    -- 舊預設是沒調過的佔位值：兩排都放 y = -52（同時開會完全疊在一起）、圖示 17
    -- 配一排 16 顆（17×16 ＋ 15 = 287，比 200 的框寬了快一半）。
    -- 新版是實地調出來的：兩排都是 8 顆 × 24；增益靠齊魔力條／資源條左緣（x = 8）、
    -- 放在框下那疊的下面（y = -77），減益在框上往上長、對血條左緣（x = 0、y = 4）。
    --
    -- 值閘：只動仍等於舊預設的那個值，自己拉過的不碰。
    [14] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local p = type(units.player) == "table" and units.player.elements
        if type(p) ~= "table" then return end

        local function gate(tbl, key, old, new)
            if type(tbl) == "table" and tbl[key] == old then tbl[key] = new end
        end

        gate(p.buffs, "x", 0, 8)
        gate(p.buffs, "y", -52, -77)
        gate(p.buffs, "w", 17, 24)
        gate(p.buffs, "h", 17, 24)
        gate(p.buffs, "perRow", 16, 8)
        gate(p.buffs, "maxCount", 32, 16)

        gate(p.debuffs, "y", -52, 4)
        gate(p.debuffs, "w", 17, 24)
        gate(p.debuffs, "h", 17, 24)
        gate(p.debuffs, "perRow", 16, 8)
        gate(p.debuffs, "maxCount", 40, 16)
        gate(p.debuffs, "growth", "LRTB", "LRBT")
    end,

    -- v15：移除「血量漸層」兩個上色方式。
    --
    -- 它們要先把血量百分比抽成明文才能內插，而受限單位（副本／M+／團隊）抽不出來
    -- ⇒ 顏色凍在上一個值，或者從沒抽到過就一路顯示滿血色。也就是最需要看血條顏色
    -- 的場合反而是壞的，而且沒有辦法只靠換算法救 —— 明文本身就拿不到。
    --
    -- 取代品是新的「閾值上色」（一般分頁），概念不同：它不是漸層，而是「低於某個
    -- 百分比就換色」，判斷交給引擎，所以受限單位也成立。
    -- 這裡把舊值換成純綠 —— 單一顏色裡它最接近原本的血條外觀。
    [15] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" then
                for _, edb in pairs(els) do
                    if type(edb) == "table" then
                        for _, key in ipairs({ "colorMethod", "bgColorMethod" }) do
                            local v = edb[key]
                            if v == "hpthreshold" then
                                edb[key] = "hpgreen"
                            elseif v == "hpthresholddark" then
                                edb[key] = "hpgreendark"
                            end
                        end
                    end
                end
            end
        end
    end,

    -- v16：收掉開發期間短暫存在過的 "healthcolor"。
    --
    -- v15 有一版把血量漸層換成可自訂顏色點的「血量顏色」，但那條路的曲線 x 軸吃的是
    -- 原生 0~1 的血量比例、不是 0~100，設定值餵進去全部落在第一個點上（實測：野外
    -- 整條血條恆為第一個點的顏色）。概念本身也不對——真正要的是「低於某個百分比才
    -- 換色」，那已經改成一般分頁的「閾值上色」。
    --
    -- ⚠ 這一步不能併回 v15：本機的設定檔已經跑過舊版 v15、schemaVersion 停在 15，
    -- 改寫 v15 對它不會重跑。而 Colors.Get 對認不得的方式會退回「隱藏」⇒ 血條直接
    -- 消失。所以必須是新的一步。
    [16] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" then
                for _, edb in pairs(els) do
                    if type(edb) == "table" then
                        for _, key in ipairs({ "colorMethod", "bgColorMethod" }) do
                            if edb[key] == "healthcolor" then edb[key] = "hpgreen" end
                        end
                    end
                end
            end
        end
    end,

    -- v17：玩家框與目標框的魔力文字往下 —— 實地調出來的位置。
    --   [curmp]/[maxmp]  y = -10 → -14
    --   [percmp]%        y = -48 → -51
    -- 只動這兩個單位：其餘單位的魔力文字是另一套版面（寬度、對齊都不同），
    -- 沒有一起調過。
    --
    -- 文字是陣列，所以用 pattern 認人而不是用索引 —— 使用者可能加過、刪過、
    -- 搬過條目，索引完全不可靠。
    -- 值閘：只動仍等於舊預設的那個 y，自己拉過位置的不碰。
    [17] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local MOVES = {
            ["[curmp]/[maxmp]"] = { old = -10, new = -14 },
            ["[percmp]%"]       = { old = -48, new = -51 },
        }
        for _, unitKey in ipairs({ "player", "target" }) do
            local udb = units[unitKey]
            local texts = type(udb) == "table" and udb.elements and udb.elements.texts
            if type(texts) == "table" then
                for _, t in ipairs(texts) do
                    local move = type(t) == "table" and MOVES[t.pattern]
                    if move and t.y == move.old then t.y = move.new end
                end
            end
        end
    end,

    -- v18：觀察按鈕的層級提到施法條之上。舊預設 8 在施法條（12，子框到 16）底下，
    -- 唱法時整顆被蓋住點不到。
    -- 條件閘用「壓不壓得過那個單位的施法條」判斷，不是只比舊預設：自己調過但仍在
    -- 施法條底下的一樣是點不到，一起抬；已經在上面的不碰。
    [18] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local e = type(els) == "table" and els.inspect
            if type(e) == "table" then
                local cb = type(els.castbar) == "table" and els.castbar.level
                local top = (tonumber(cb) or 12) + 4
                if type(e.level) ~= "number" or e.level <= top then e.level = top + 1 end
            end
        end
    end,

    -- v19：顯示條件從「單選主模式 AND 每個隱藏開關」換成「顯示時機（OR）＋限制條件（優先）」。
    --
    -- 舊模型組不出最常見的那句需求：「戰鬥中**或**有目標時顯示」。玩家勾了
    -- 「只在戰鬥中」＋「沒有目標時隱藏」，戰鬥中一丟目標框就整個不見。
    --
    -- ⚠ 這是**結構轉換**，不是換預設值 ⇒ 不套「只動舊預設值」的值閘：舊鍵這一版就
    -- 不存在了，不搬過來就等於把使用者調好的條件全部清成「一直顯示」。
    --
    -- ⚠ **唯一的語意變化**：`inCombat` ＋「沒有目標／沒有敵對目標時隱藏」。
    -- 舊的是「戰鬥 AND 目標」、新的是「戰鬥 OR 目標」——這正是這次要修的東西。
    -- 其餘組合語意不變（例如 outOfCombat ＋ 無目標藏 ⇒
    -- `[combat] hide; [@target,exists] show; hide`，還是「脫戰 AND 有目標」）。
    [19] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        -- 這幾個框「存在」本身就代表你有目標（不然單位不存在、unit watch 早就把它藏了），
        -- 對它們設「有目標才顯示」是純空轉的驅動 ⇒ 不搬過去。
        -- 「有敵對目標」對它們仍然有意義（分得出友方目標與敵方目標），所以照搬。
        local TARGET_DERIVED = {
            target = true, targettarget = true, targettargettarget = true,
        }
        -- 需要單位名，所以走 pairs 拿 key
        for unitKey, udb in pairs(units) do
            local f = type(udb) == "table" and udb.frame
            if type(f) == "table" then
                local mode = f.visibility
                if mode == "inCombat" then
                    f.visShowCombat = true
                elseif mode == "outOfCombat" then
                    f.visHideCombat = true
                elseif mode == "inGroup" then
                    f.visGroup = "group"
                elseif mode == "inParty" then
                    f.visGroup = "party"
                elseif mode == "inRaid" then
                    f.visGroup = "raid"
                elseif mode == "solo" then
                    f.visGroup = "solo"
                end
                -- 舊的兩個開關互斥（DriverSpec 也是 elseif），敵對優先
                if f.visHideNoEnemy then
                    f.visShowEnemy = true
                elseif f.visHideNoTarget and not TARGET_DERIVED[unitKey] then
                    f.visShowTarget = true
                end
                f.visibility, f.visHideNoTarget, f.visHideNoEnemy = nil, nil, nil
            end
        end
    end,

    -- v20（2026-10-16）：長條材質從自帶的 TukTex 換成套組自製的 MiliUI Satin，token "tuktex" → "satin"。
    -- 值閘：存檔裡是舊 token 才換；玩家選了 LSM 別的材質不碰（Media.lua 留著 "tuktex" 別名，遷移前也畫得出）
    [20] = function(profile)
        local g = profile.global
        if type(g) == "table" and g.barTexture == "tuktex" then g.barTexture = "satin" end
    end,

    -- v21（2026-10-25）：首領框施法條 y -22 → -24。
    -- 舊值跟能量條底（-23）共用一列邊線，而目標邊框／滑鼠高亮／驅散邊框（貼血條＋
    -- 能量條、層級高於施法條）的底線正好落在那一列 ⇒ 唱法時白框劃過施法條與圖示上緣。
    -- 值閘：只動還是 -22 的，自己拉過位置的不碰。
    [21] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local boss = type(units.boss) == "table" and units.boss.elements
        local cb = type(boss) == "table" and boss.castbar
        if type(cb) == "table" and cb.y == -22 then cb.y = -24 end
    end,

    -- v22（2026-10-30）：血量／能量文字改成「屬於條」。elements.texts 只留框層文字（名字、
    -- 等級、狀態、種族職業），血條、能量條各自有 texts，座標相對條的元件框 TOPLEFT ——
    -- 條搬到哪，文字跟到哪（以前搬條要再一條一條搬文字）。
    --
    -- 分類用 tag 引擎的依賴桶（Tags.GetBuckets），**不比字面**：pattern 可能被玩家改過、
    -- 被翻譯過（狀態文字的 key 帶在地化字樣），還可能是 [class:curhp] 這種帶色的寫法 ——
    -- 比字面只認得預設那幾條。桶是渲染本來就在用的同一份解析，判斷跟「這條字什麼時候
    -- 會重畫」一致：
    --   只有 health 桶 → 血條；只有 power 桶 → 能量條；
    --   兩個都有（[curhp] / [curmp] 寫在同一條）或都沒有 → 留在框層，不替玩家拆。
    -- 搬家時座標扣掉條的 x/y，畫面位置不變。停用的條目照搬（它的 pattern 一樣說明它屬於誰）。
    --
    -- ⚠ 這是**結構轉換**，不套值閘：每一條都要分類，不管值是不是預設。
    -- ⚠ 條有表就一定替它建 texts（可以是空表）：MergeDefaults 對**不存在**的 texts 會整串補
    -- 預設，玩家原本沒有血量文字的話，不建空表就會憑空多出預設那兩條（見 USER_SIZED_ARRAYS）。
    -- 條的表不存在就不搬（留在框層）—— 沒有地方可以錨。
    -- ns.Tags 為 nil（載入順序出錯）就整步不做：留在原地至少畫得出來，搬錯就是位置跑掉。
    -- 匯入舊字串走同一支（DB.MigrateProfile），不必另寫。
    [22] = function(profile)
        local Tags = ns.Tags
        if not (Tags and Tags.GetBuckets) then return end
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local texts = type(els) == "table" and els.texts
            if type(texts) == "table" then
                local hp = type(els.hpbar) == "table" and els.hpbar or nil
                local mp = type(els.mpbar) == "table" and els.mpbar or nil
                if hp and type(hp.texts) ~= "table" then hp.texts = {} end
                if mp and type(mp.texts) ~= "table" then mp.texts = {} end
                local keep = {}
                for _, t in ipairs(texts) do
                    local dest
                    if type(t) == "table" then
                        local ok, b = pcall(Tags.GetBuckets, type(t.pattern) == "string" and t.pattern or "")
                        b = ok and type(b) == "table" and b or {}
                        if b.health and not b.power then
                            dest = hp
                        elseif b.power and not b.health then
                            dest = mp
                        end
                    end
                    if dest then
                        t.x = (tonumber(t.x) or 0) - (tonumber(dest.x) or 0)
                        t.y = (tonumber(t.y) or 0) - (tonumber(dest.y) or 0)
                        dest.texts[#dest.texts + 1] = t
                    else
                        keep[#keep + 1] = t
                    end
                end
                -- 原地改寫（不換表）：保持相對順序，也不留洞
                wipe(texts)
                for i, t in ipairs(keep) do texts[i] = t end
            end
        end
    end,

    -- v23（2026-11-28）：「某某的目標」五個框預設貼在主框上（frame.anchor）。
    -- 預設值多了 anchor 這張表，光靠 MergeDefaults 補的話，搬過框的玩家會被補上「預設位移」，
    -- 小框當場跳到主框旁邊的預設位置 ⇒ 這裡先照他**現在**兩個框的位置換算出等價的貼法寫進去
    -- （DB.ComputeAnchor，跟預設值同一支），畫面上的位置不變，只是之後會跟著主框走。
    -- 離得很遠、或首領兩排排法不同的，換算結果是 on = false（維持各走各的）。
    -- 這是結構轉換、而且換算本身保位置，不套值閘；已經有 anchor 表的不動。
    -- 舊設定檔可能缺整個單位或缺欄位（那個單位／欄位是後來才加的）：缺的拿預設值補進來算，
    -- 因為 MergeDefaults 接著補上的就是那些值。frame.x/y 不動（關掉錨定時的退路）。
    [23] = function(profile)
        MigrateAnchors(profile, { targettarget = "target", targettargettarget = "targettarget",
                                  focustarget = "focus", pettarget = "pet", bosstarget = "boss" })
    end,

    -- v24（2026-11-28）：「某某的目標」六個框的驅散類型邊框整個拿掉（使用者定案）。
    -- 功能本身在戰鬥中不可靠（換目標之後光環容器重掃不了，邊框停在上一個目標，見
    -- Elements/DispelHighlight.lua 的 IsOn），選項也從設定頁移除了 ⇒ 存檔一律寫成關。
    -- 不套值閘：不是「改預設值」，是功能下架；留著 true 的話匯出／之後若再開放都會帶著錯的狀態。
    [24] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for key in pairs(ns.INDIRECT_UNIT_KEYS or {}) do
            local f = type(units[key]) == "table" and units[key].frame
            if type(f) == "table" then f.dispelHighlight = false end
        end
    end,

    -- v25（2026-11-29）：玩家框底下那一疊（魔力小條、資源條、召喚物）的左緣與寬度改成跟著目標走
    -- （各自的 follow，見 Core/UnitFrame.lua 的 ns.FollowSpan）。預設值多了 follow = "mpbar"，
    -- 光靠 MergeDefaults 補的話，自己調過位置或寬度的玩家會被改成跟隨、他的數字失效 ⇒ 這裡先寫明：
    --   位置與寬度還等於舊預設（x = 8、寬 200；召喚物只看 x = 8）→ "mpbar"
    --     能量條也還在預設位置的話算出來一模一樣；能量條被搬過／改過寬度的話會跟著對齊（這是要的）
    --   改過的 → "none"，維持他自己的數字
    -- 已經有 follow 的不動。x／寬度的數字一律不改（切到「不對齊」時用得到）。
    [25] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local els = type(units.player) == "table" and units.player.elements
        if type(els) == "table" then
            local m = els.manabar
            if type(m) == "table" and m.follow == nil then
                m.follow = ((m.x == nil or m.x == 8) and (m.w == nil or m.w == 200)) and "mpbar" or "none"
            end
            local c = els.classpower
            if type(c) == "table" and c.follow == nil then
                c.follow = ((c.x == nil or c.x == 8) and (c.totalw == nil or c.totalw == 200)) and "mpbar" or "none"
            end
        end
        local tf = type(units.totem) == "table" and units.totem.frame
        if type(tf) == "table" and tf.follow == nil then
            tf.follow = (tf.x == nil or tf.x == 8) and "mpbar" or "none"
        end

        -- 同一版順便改的預設值（使用者實地調定，2026-11-29）：玩家／目標能量條上的「目前／最大」數字
        -- y -6 → -3、字級 12 → 10。值閘：只動還等於舊預設的那一格，兩個欄位各自判斷
        -- （只改過字級的人，y 照樣跟新預設走）。認文字靠 pattern——改過 pattern 的就是自訂的，不動。
        for _, key in ipairs({ "player", "target" }) do
            local mp = type(units[key]) == "table" and type(units[key].elements) == "table"
                and units[key].elements.mpbar
            local texts = type(mp) == "table" and mp.texts
            if type(texts) == "table" then
                for _, t in ipairs(texts) do
                    if type(t) == "table" and t.pattern == "[curmp]/[maxmp]" then
                        if t.y == -6 then t.y = -3 end
                        if t.size == 12 then t.size = 10 end
                    end
                end
            end
        end
    end,

    -- v26（2026-11-30）：玩家框底下那一疊的 Y 改成從「對齊的那條的底邊」起算（以前一律從框底）。
    -- 原因：經典樣式的能量條凸出框底 8，精簡條／頭像卡的能量條就在框底 ⇒ 同一個 y 在後兩款
    -- 離能量條多出 8，資源條看起來飄在半空（實際回報）。見 Core/UnitFrame.lua 的 ns.FollowSpan。
    --
    -- 轉換只做在對齊中（follow 不是 "none"）的元件，不對齊的照舊從框底算、數字不動：
    --   * y 還等於舊預設（魔力小條 -6、資源條 -14、召喚物 -25）→ 換成新預設（2／-6／-17）。
    --     經典樣式看起來完全一樣（新值就是舊值扣掉那 8）；已經套了精簡條／頭像卡的會貼回該有的距離
    --     ——那正是這次要修的。
    --   * y 是玩家自己調的 → 扣掉他**現在**對齊的那條的底邊位移，畫面位置不變。
    -- 換算用的框高與條的位置缺欄位時拿預設值補（同 v23）。
    [26] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local d = DB.BuildDefaults()
        local pdb = type(units.player) == "table" and units.player or d.units.player
        -- 目標底邊相對框底的位移（同 ns.FollowSpan 的第三個回傳值；這裡不能叫它：Core/UnitFrame.lua 比 DB 晚載入）
        local function Bottom(follow)
            if not follow or follow == "none" then return nil end
            local els = type(pdb.elements) == "table" and pdb.elements or {}
            local dels = d.units.player.elements
            local fh = tonumber(type(pdb.frame) == "table" and pdb.frame.h) or d.units.player.frame.h
            local function Bar(name)
                local e, de = els[name], dels[name]
                if type(e) ~= "table" or e.enabled == false then return nil end
                local w = tonumber(e.w) or (de and de.w) or 0
                if w <= 0 then return nil end
                return (tonumber(e.y) or (de and de.y) or 0) - (tonumber(e.h) or (de and de.h) or 0) + fh
            end
            if follow == "mpbar" then
                local b = Bar("mpbar")
                if b then return b end
                follow = "hpbar"
            end
            if follow == "hpbar" then
                local b = Bar("hpbar")
                if b then return b end
            end
            return 0
        end
        local function Convert(t, oldDefault, newDefault)
            if type(t) ~= "table" then return end
            local b = Bottom(t.follow)
            if not b then return end
            local y = tonumber(t.y)
            if y == nil or y == oldDefault then
                t.y = newDefault
            else
                t.y = y - b
            end
        end
        local els = type(units.player) == "table" and units.player.elements
        if type(els) == "table" then
            Convert(els.manabar, -6, 2)
            Convert(els.classpower, -14, -6)
        end
        Convert(type(units.totem) == "table" and units.totem.frame, -25, -17)
    end,

    -- v27（2026-11-30）：**所有**有施法條的單位（玩家／目標／專注目標／寵物／首領／隊伍），時間格式預設
    -- 「已過 / 總長」→「剩餘 / 總長」（使用者定案：唱法時要看的是還剩多久）。值閘：只動還等於舊預設的。
    -- ⚠ 這條發佈過兩版：第一版（364e4d032）只有前三個單位，同一天使用者要求把後三個也併進 v27。
    --   在那幾分鐘內更新並登入過的存檔，後三個單位不會被補到（版本閘已經過了）——使用者知情。
    [27] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, key in ipairs({ "player", "target", "focus", "pet", "boss", "party" }) do
            local els = type(units[key]) == "table" and units[key].elements
            local cb = type(els) == "table" and els.castbar
            if type(cb) == "table" and cb.timeFormat == "elapsedTotal" then
                cb.timeFormat = "remainTotal"
            end
        end
    end,

    -- v28（2026-11-30）：寵物框下方的增益列，跟框底的間距 1 → 4（使用者回報：層數的數字頂緣高出圖示 4，
    -- 留 1 會壓在框體上；目標框留的就是 4）。三種樣式都改了，舊值都是「-(框高 + 1)」：
    -- 經典 -51（框高 50）、精簡條 -28（27）、頭像卡 -37（36）⇒ 值閘照存檔裡**現在的框高**算，
    -- 只動還等於舊值的那一格（自己調過 y 或框高的不碰）。缺欄位拿經典預設補（框高 50、y 交給 MergeDefaults）。
    [28] = function(profile)
        local units = profile.units
        local pet = type(units) == "table" and units.pet
        if type(pet) ~= "table" then return end
        local buffs = type(pet.elements) == "table" and pet.elements.buffs
        if type(buffs) ~= "table" or buffs.y == nil then return end
        local h = tonumber(type(pet.frame) == "table" and pet.frame.h) or 50
        if buffs.y == -(h + 1) then buffs.y = -(h + 4) end
    end,

    -- v29（2026-11-30）：寵物框也可以貼在玩家框上（使用者要求：寵物的框架分頁沒有錨定選項）。
    -- 做法同 v23：照現在兩個框的位置換算等價的貼法，畫面位置不變；離玩家框超過 ANCHOR_MAX_GAP 的
    -- 換算結果是 on = false（維持各走各的，選項照樣出現、可以自己打開）。
    -- 已經有 anchor 表的（套了頭像卡的寵物框，樣式自己帶，見 Core/Styles.lua 的 STYLE_ANCHOR）不動。
    [29] = function(profile)
        MigrateAnchors(profile, { pet = "player" })
    end,

    -- v30（2026-11-30）：錨定改成任意兩個點（使用者定案：每個單位都能選貼哪個框、用雙九宮格選點）。
    --   frame.anchor 的 side（四側）→ point／relPoint，無損：DB.LEGACY_SIDES 就是舊版執行期用的那四組點，
    --   x／y 不變 ⇒ 畫面位置一模一樣。frame.point／relPoint（不錨定時貼畫面的哪一點）交給 MergeDefaults 補 CENTER，
    --   等於以前的行為，這裡不必寫。
    --   寵物框值閘：貼法還是舊預設（左側、x −10、y 0）或舊頭像卡那份（左側、x −10、y −4）的，
    --   換成新的 DB.PET_ANCHOR（右緣中點貼左緣中點 ⇒ 垂直置中）。經典樣式兩框等高，位置不變；
    --   精簡條／頭像卡寵物框比玩家框矮，會從頂緣對齊變成置中（這正是要改的）。玩家拖過、關掉、換過目標的不碰。
    --   不是表的 anchor（舊版不該出現，防呆）不碰。冪等：已經沒有 side 的表跳過轉換，值閘比的是轉換後的點。
    [30] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local a = type(udb) == "table" and type(udb.frame) == "table" and udb.frame.anchor
            if type(a) == "table" and a.side ~= nil then
                local pts = DB.LEGACY_SIDES[a.side] or DB.LEGACY_SIDES.RIGHT
                if a.point == nil then a.point = pts[1] end
                if a.relPoint == nil then a.relPoint = pts[2] end
                a.side = nil
            end
        end
        local pet = type(units.pet) == "table" and type(units.pet.frame) == "table" and units.pet.frame.anchor
        if type(pet) == "table" and pet.on and pet.to == "player"
                and pet.point == "TOPRIGHT" and pet.relPoint == "TOPLEFT"
                and tonumber(pet.x) == -10 and (tonumber(pet.y) == 0 or tonumber(pet.y) == -4) then
            for k, v in pairs(DB.PET_ANCHOR) do pet[k] = v end
        end
    end,

    -- v31（2026-12-01）：選取邊框／滑鼠高亮改畫在框體外、驅散高亮改成框外光暈
    --（見 Core/UnitFrame.lua 的 HIGHLIGHT_LEVEL 上面那段；施法條回到覆蓋層、用層級蓋住文字）。
    --   * global.dispelHighlightSize（框內邊框的粗細）不再使用 ⇒ 刪掉；新的 dispelGlowSize 交給 MergeDefaults 補。
    --     意義換了（粗細 1～4 → 光暈寬度），不換算，一律從新預設開始。
    --   * 首領施法條跟框體的縫 1 → 2：2px 的選取邊框往外長之後要放得下。
    --     值閘：經典 y == -24（框高 32）、其餘樣式 y == -(框高 + 1)（Core/Styles/Assemble.lua 的 BossFix），
    --     都只往下挪 1；自己調過 y 或框高的不碰。
    [31] = function(profile)
        if type(profile.global) == "table" then profile.global.dispelHighlightSize = nil end
        local units = profile.units
        local boss = type(units) == "table" and units.boss
        local els = type(boss) == "table" and boss.elements
        local cb = type(els) == "table" and els.castbar
        if type(cb) ~= "table" or type(cb.y) ~= "number" then return end
        local h = tonumber(type(boss.frame) == "table" and boss.frame.h)
        if cb.y == -24 and (h == nil or h == 32) then
            cb.y = -25
        elseif h and cb.y == -(h + 1) then
            cb.y = -(h + 2)
        end
    end,

    -- v32（2026-12-01）：掛牌樣式的名牌與「%」小籤層級 10 → 17，唱法時留在施法條上面
    --（使用者定案；施法條 v31 起回到覆蓋層 12、子框到 16，文字 10 會被它蓋住）。
    -- 只動套用中的樣式是掛牌（udb.style，Core/Styles/Assemble.lua 套用時寫的）的單位；值閘：有底板、
    -- pattern 是名字（框層文字）或百分比（血條文字）、層級還是 10。
    [32] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local function Raise(list, pattern)
            if type(list) ~= "table" then return end
            for _, t in ipairs(list) do
                if type(t) == "table" and t.box and t.pattern == pattern and (t.level == nil or t.level == 10) then
                    t.level = 17
                end
            end
        end
        for _, udb in pairs(units) do
            if type(udb) == "table" and udb.style == "plaque" and type(udb.elements) == "table" then
                Raise(udb.elements.texts, "[name]")
                local hp = udb.elements.hpbar
                if type(hp) == "table" then Raise(hp.texts, "[perchp]%") end
            end
        end
    end,

    -- v33（2026-12-01）：兩款剛發佈的形狀樣式改了版面，已套用的存檔補上（值閘：只動還是舊值的欄位）。
    --   膠囊（pill）：血條不再伸進頭像底下（使用者回報：殘血看起來是空的、滑鼠框從頭像上劃過）。
    --     左緣 28（大框）／20（窄框、隊伍）→ 50／36，寬照右緣不動扣回去（192 → 170、130 → 114、140 → 124）；
    --     頭像在右的框血條本來就從 0 起，只改寬。目前血量（大框）的文字 x ±24 → ±8（讓開圓頭）。頭像層級 5 → 3。
    --   像素（pixel）：頭像圖往內縮一格（inset ＝ 像素框粗細），斜面亮線才不會被頭像蓋掉。
    [33] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local PILL = { [220] = { old = 28, new = 50, w = 192 }, [150] = { old = 20, new = 36, w = 130 },
                       [160] = { old = 20, new = 36, w = 140 } }
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" and udb.style == "pill" then
                local W = type(udb.frame) == "table" and tonumber(udb.frame.w)
                local rule = W and PILL[W]
                local hp = els.hpbar
                if rule and type(hp) == "table" and hp.w == rule.w and (hp.x == rule.old or hp.x == 0) then
                    local d = rule.new - rule.old
                    if hp.x == rule.old then hp.x = rule.new end
                    hp.w = rule.w - d
                    for _, t in ipairs(type(hp.texts) == "table" and hp.texts or {}) do
                        if type(t) == "table" and t.pattern == "[curhp]" and (t.x == 24 or t.x == -24) then
                            t.x = t.x > 0 and 8 or -8
                        end
                    end
                end
                local p = els.portrait
                if type(p) == "table" and p.shape == "circle" and p.level == 5 then p.level = 3 end
            elseif type(els) == "table" and udb.style == "pixel" then
                local p = els.portrait
                if type(p) == "table" and p.ring == "pixel" and (p.inset == nil or p.inset == 0) then
                    p.inset = tonumber(p.ringWidth) or 2
                end
            end
        end
    end,

    -- v34（2026-12-01）：膠囊、水彩的施法條改成兩端圓頭、浮在名字那一行上方（寵物、隊伍只蓋名字那一行），
    -- 位置是使用者指定的，已套用這兩款的單位也要跟上（使用者要求遷移）。排法見 Core/Styles.lua 的 Styles.RoundCastbar。
    -- 只動套用中的樣式是這兩款的單位（udb.style），新的值一律從 Styles.Build 拿（跟重新套用一模一樣）：
    --   施法條：值閘＝矩形還是 v33 時樣式給的那個（下表 OLD）⇒ 位置、大小、形狀、填充透明度、火花、陰影、外框，
    --     以及圖示／法術名／秒數／施法目標的位置、大小、對齊。開關、底色、上色（保留清單那幾個）與文字的顏色、字型旗標不碰。
    --     首領的矩形沒變（施法條本來就在框下方），只補形狀、圓形圖示與秒數讓開圓頭。
    --   減益列（玩家、目標）：還在預設的 (0, 4) ⇒ 讓到施法條之上（新版給的 x／y）。
    --   團標（膠囊的玩家、目標）：x 還是 31／169 ⇒ 新版讓開施法條左緣的 28／172。
    -- Styles 在 DB 之後載入；遷移跑在 DB.Init（ADDON_LOADED）與匯入時，那時已經載好了。拿不到就整步跳過。
    [34] = function(profile)
        local units = profile.units
        local Styles = ns.Styles
        if type(units) ~= "table" or not (Styles and Styles.Build) then return end
        -- [樣式][單位] ＝ v33 時樣式給的施法條矩形 { x, y, w, h }（離線從舊版 Styles.Build 量的）
        local OLD = {
            pill = { player = { 50, -2, 170, 40 }, target = { 0, -2, 170, 40 }, focus = { 0, 16, 150, 14 },
                     pet = { 36, 0, 114, 30 }, party = { 36, 0, 124, 30 }, boss = { 0, -48, 170, 14 } },
            watercolor = { player = { 52, -3, 162, 37 }, target = { 6, -3, 162, 37 }, focus = { 0, 16, 150, 14 },
                           pet = { 6, -1, 108, 28 }, party = { 36, -1, 118, 28 }, boss = { 6, -48, 162, 14 } },
        }
        local OLD_RAID_X = { player = 31, target = 169 }
        local CB_KEYS = { "x", "y", "w", "h", "shape", "barAlpha", "showSpark", "shadow", "outline", "outlineColor" }
        local PART_KEYS = { "x", "y", "w", "h", "size", "justifyH", "justifyV", "shape", "ringWidth" }
        local function Copy(dst, src, keys)
            for _, k in ipairs(keys) do
                local v = src[k]
                if type(v) == "table" then v = MiliUIDB.DeepCopy(v) end
                dst[k] = v
            end
        end
        for unitKey, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local old = type(els) == "table" and OLD[udb.style] and OLD[udb.style][unitKey]
            local new = old and Styles.Build(unitKey, udb.style, udb.styleOpts)
            local nels = type(new) == "table" and new.elements
            if type(nels) == "table" then
                local cb, ncb = els.castbar, nels.castbar
                if type(cb) == "table" and type(ncb) == "table"
                        and cb.x == old[1] and cb.y == old[2] and cb.w == old[3] and cb.h == old[4] then
                    Copy(cb, ncb, CB_KEYS)
                    for _, part in ipairs({ "icon", "spell", "time", "castTarget" }) do
                        if type(ncb[part]) == "table" then
                            if type(cb[part]) ~= "table" then cb[part] = {} end
                            Copy(cb[part], ncb[part], PART_KEYS)
                        end
                    end
                end
                if unitKey == "player" or unitKey == "target" then
                    local d, nd = els.debuffs, nels.debuffs
                    if type(d) == "table" and type(nd) == "table" and d.y == 4 and (d.x == nil or d.x == 0) then
                        d.x, d.y = nd.x, nd.y
                    end
                    local rt = udb.style == "pill" and type(els.icons) == "table" and els.icons.raidtarget
                    local nrt = type(nels.icons) == "table" and nels.icons.raidtarget
                    if type(rt) == "table" and type(nrt) == "table" and rt.x == OLD_RAID_X[unitKey] then
                        rt.x = nrt.x
                    end
                end
            end
        end
    end,

    -- v35（2026-12-02）：頭像「拿不到就退 2D」（portrait.fallback2D）預設改成開——12.1 副本小怪拿不到 3D 模型時改畫 2D，
    -- 不再空著（使用者：「用到 3D 頭像的樣式都要勾選，全部統一勾選也不是不行」，並同意遷移）。
    -- 已存的設定檔裡是 false 的一律改成 true：以前的預設就是 false，存檔分不出「沒動過」與「刻意關掉」，使用者選了全部打開。
    -- nil 不用管（MergeDefaults 會補新的預設 true）。頭像是 2D 模式時這個開關本來就不作用，全開沒有副作用
    [35] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local p = type(els) == "table" and els.portrait
            if type(p) == "table" and p.fallback2D == false then p.fallback2D = true end
        end
    end,

    -- v36（2026-12-02）：鬥陣特攻（六角頭像，ow2）的大框（玩家／目標／首領）加百分比
    --（使用者要求，並指定要遷移：「ow 的都預設開啟」）。浮空款在數字那一行的右端（血條的文字）、底板款在名牌右端
    --（框層文字兩條：數字＋「%」，名牌的右內距跟著讓開）。窄框與隊伍的百分比本來就在名牌上、矩形頭像那一款（ow）
    -- 的大數字本來就是百分比，都不用動。
    -- 只動套用中的樣式是 ow2 的單位（udb.style）；新條目從 Styles.Build 拿（跟重新套用一模一樣，浮空／底板照 styleOpts）、
    -- 接在各自清單的最後面（不動既有條目的順序）。
    -- 值閘：三個文字清單（框層／血條／能量條）裡已經有任何 [perchp] 就整個單位不動——玩家自己加過一條的照他的，不疊第二條。
    --   名牌的右內距只在還是樣式給的舊值（比新值小）時才改。
    -- 冪等：加完之後就有 [perchp] 了。Styles 在 DB 之後載入，拿不到就整步跳過（同 v34）。
    [36] = function(profile)
        local units = profile.units
        local Styles = ns.Styles
        if type(units) ~= "table" or not (Styles and Styles.Build) then return end
        local function IsPct(t)
            return type(t) == "table" and type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) ~= nil
        end
        local function HasPct(list)
            for _, t in ipairs(type(list) == "table" and list or {}) do
                if IsPct(t) then return true end
            end
            return false
        end
        local function IsPlate(t)
            return type(t) == "table" and t.box and t.boxStyle == "chip" and type(t.pattern) == "string"
                and t.pattern:find("[name", 1, true) ~= nil
        end
        -- 新版清單裡的百分比條目（[perchp]，以及緊跟在它後面的那條「%」）接到存檔的清單後面；回傳有沒有加
        local function Append(dst, src)
            local added = false
            for i, t in ipairs(type(src) == "table" and src or {}) do
                local prev = src[i - 1]
                if IsPct(t) or (type(t) == "table" and t.pattern == "%" and IsPct(prev)) then
                    dst[#dst + 1] = MiliUIDB.DeepCopy(t)
                    added = true
                end
            end
            return added
        end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            if type(hp) == "table" and not (HasPct(els.texts) or HasPct(hp.texts)
                    or HasPct(type(els.mpbar) == "table" and els.mpbar.texts)) then
                local new = Styles.Build(unitKey, "ow2", udb.styleOpts)
                local nels = type(new) == "table" and new.elements
                if type(nels) == "table" then
                    if type(hp.texts) ~= "table" then hp.texts = {} end
                    if type(nels.hpbar) == "table" then Append(hp.texts, nels.hpbar.texts) end
                    if type(els.texts) ~= "table" then els.texts = {} end
                    if Append(els.texts, nels.texts) then
                        -- 百分比放到名牌上了 ⇒ 名字讓開它
                        local npad
                        for _, t in ipairs(nels.texts) do
                            if IsPlate(t) then npad = tonumber(t.boxPadR) end
                        end
                        for _, t in ipairs(els.texts) do
                            if IsPlate(t) and npad and (tonumber(t.boxPadR) or 0) < npad then t.boxPadR = npad end
                        end
                    end
                end
            end
        end
    end,

    -- v37（2026-12-04）：鬥陣特攻（六角頭像，ow2）大框（玩家／目標／首領）數字那一行的兩條小字各縮 1 號——
    -- 「 / [maxhp]」10 ⇒ 9、右端的「[perchp]%」11 ⇒ 10（使用者實機截圖：「/ 100萬100%」兩條相碰，要求改預設值並遷移）。
    -- 兩條都是 justifyV BOTTOM、文字框照字級算（Styles 的 OwHex.Row：框高 ＝ 1.35 × 字級、下緣 ＝ 基線 ＋ 0.2 × 字級）⇒
    --   字級少 d：框高少 1.35d、y（相對血條頂，正的往上）少 1.15d，基線不動；百分比靠右對齊、框寬跟字級等比例，右緣不動。
    -- 用存檔自己的值加減（不從 Styles.Build 拿）⇒ 玩家挪過位置的照他的位置縮。
    -- 值閘：只動套用中樣式是 ow2 的單位、pattern 一字不差、字級還是樣式給的舊值的那一條；改過字級的不動。冪等（改完字級就不符了）
    [37] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local function Shrink(t, from, to, right)
            if tonumber(t.size) ~= from then return end
            local d = from - to
            t.size = to
            if tonumber(t.h) then t.h = t.h - 1.35 * d end
            if tonumber(t.y) then t.y = t.y - 1.15 * d end
            if right and tonumber(t.w) then
                local nw = t.w * to / from
                if tonumber(t.x) then t.x = t.x + (t.w - nw) end
                t.w = nw
            end
        end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.justifyV == "BOTTOM" then
                    if t.pattern == " / [maxhp]" then Shrink(t, 10, 9, false)
                    elseif t.pattern == "[perchp]%" and t.justifyH == "RIGHT" then Shrink(t, 11, 10, true) end
                end
            end
        end
    end,

    -- v38（2026-12-04）：同一條百分比（ow2 大框數字那一行右端的「[perchp]%」）再往右挪 2（使用者指定；千萬級的最大血量
    -- 只隔 2.4，挪完 4.4）。v37 已經推上 master，所以另開一版。x 直接 ＋2（相對位移）⇒ 玩家挪過位置的照他的位置再挪 2。
    -- 值閘：樣式是 ow2、pattern 一字不差、靠右＋BOTTOM、字級是 v37 之後的 10（改過字級的 v37 沒動、這裡也不動）。
    -- 只靠版本號保證跑一次（值上分不出挪過沒有）
    [38] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.pattern == "[perchp]%" and t.justifyH == "RIGHT" and t.justifyV == "BOTTOM"
                        and tonumber(t.size) == 10 and tonumber(t.x) then
                    t.x = t.x + 2
                end
            end
        end
    end,

    -- v39（2026-12-04）：同一行定案（使用者看出圖選的）——右端的「[perchp]%」10 ⇒ 11 號、「 / [maxhp]」往大數字靠 3
    -- （文字框左緣 −3、寬 ＋3，右緣不動）。百分比的換算同 v37 反過來：框高 ＋1.35、y ＋1.15、框寬等比例、右緣不動。
    -- 一樣用存檔自己的值加減（玩家挪過的照他的位置）。
    -- 值閘：樣式是 ow2、pattern 一字不差、對齊沒改、字級還是 v37 之後的值（百分比 10、最大血量 9）；改過字級的不動。
    -- 百分比改完字級就不符了（冪等）；最大血量那條值上分不出挪過沒有，靠版本號保證只跑一次（同 v38）
    [39] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.justifyV == "BOTTOM" then
                    if t.pattern == "[perchp]%" and t.justifyH == "RIGHT" and tonumber(t.size) == 10 then
                        t.size = 11
                        if tonumber(t.h) then t.h = t.h + 1.35 end
                        if tonumber(t.y) then t.y = t.y + 1.15 end
                        if tonumber(t.w) then
                            local nw = t.w * 11 / 10
                            if tonumber(t.x) then t.x = t.x - (nw - t.w) end
                            t.w = nw
                        end
                    elseif t.pattern == " / [maxhp]" and t.justifyH == "LEFT" and tonumber(t.size) == 9
                            and tonumber(t.x) then
                        t.x = t.x - 3
                        if tonumber(t.w) then t.w = t.w + 3 end
                    end
                end
            end
        end
    end,

    -- v40（2026-12-04，使用者定案＋同意遷移）：隊伍框的增益列預設「關、重大減傷」→「開、全部、只看自己放的」。
    -- 值閘：三個欄位都還是舊預設（enabled == false、filterMode == "bigdef"、onlyMine 沒設過）才整組換新。
    -- 動過任何一個的不碰——但 onlyMine 是這版才有預設值的鍵，舊存檔裡是 nil，不處理的話 MergeDefaults
    -- 會把它補成 true（等於替調過的人打開「只看自己的」）⇒ 明寫成 false，維持他原本看到的樣子。
    [40] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local b = type(party) == "table" and type(party.elements) == "table" and party.elements.buffs
        if type(b) ~= "table" then return end
        if b.enabled == false and b.filterMode == "bigdef" and b.onlyMine == nil then
            b.enabled, b.filterMode, b.onlyMine = true, "all", true
        elseif b.onlyMine == nil then
            b.onlyMine = false
        end
    end,

    -- v41（2026-12-05，使用者定案＋要求遷移）：全新預設的樣式從經典改成鬥陣特攻（六角頭像）＋施法條不重疊
    -- （Styles.FRESH_STYLE），「之前沒自己改過的」舊設定檔也換過去。判定與換法在 Core/Styles/Assemble.lua 的
    -- Styles.AdoptFresh：只看長相、整份一起判、位置／顏色／開關／光環過濾照留。這步不是值閘型——
    -- 餵它「還是原廠經典」的設定檔本來就會整份換掉。
    [41] = function(profile)
        if ns.Styles and ns.Styles.AdoptFresh then ns.Styles.AdoptFresh(profile.units) end
    end,

    -- v42（2026-12-06，使用者同意遷移）：隊伍框新增「重要減益」（預設開、位置就是原本減益列的位置），
    -- 減益列改成預設關。還是原廠的減益列跟著關掉，免得同一個減益在兩排各出現一次。
    -- 值閘（全部成立才關）：開著、過濾「首領與職責」、沒勾只看自己的、白名單空、黑名單就是原廠的疲勞名單，
    -- 而且 x／y／w／h／maxCount／perRow／growth 等於「這個單位樣式基準裡的減益列」（udb.styleBase，見
    -- Core/Styles/Rebase.lua）；有樣式卻還沒有基準的舊存檔照那款樣式現算一份；沒套過樣式的比 v41 的原廠預設值。
    -- 缺的鍵算原廠（之後 MergeDefaults 補進來的就是原廠值）。動過任何一項 ⇒ 不動（兩排都顯示是玩家接受的結果）。
    -- 位置以外的新元件不用寫：重要減益的鍵由 MergeDefaults 補（套過樣式的，啟用設定檔時 Styles.Rebase 先照樣式擺好位置）
    [42] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local els = type(party) == "table" and type(party.elements) == "table" and party.elements
        local d = els and els.debuffs
        if type(d) ~= "table" then return end
        if d.enabled == true and PartyDebuffsStock(party, d) then
            d.enabled = false
            return
        end
        -- 動過的（含自己把減益列關掉的）：減益列原封不動，而重要減益預設就落在減益列的位置上
        -- ⇒ 兩排會疊在同一個地方。所以這種存檔的重要減益先關著，玩家要用再自己開（與挪位置）。
        -- 只寫 enabled：其餘的鍵由 Styles.Rebase（套過樣式的照樣式擺）與 MergeDefaults 補
        if type(els.important) ~= "table" then els.important = {} end
        if els.important.enabled == nil then els.important.enabled = false end
    end,

    -- v43（2026-12-07，使用者同意遷移）：隊伍框減益列的篩選預設從「首領與職責」改成「全部」。
    -- v42 起那一類由重要減益顯示、減益列又預設「不重複顯示重要減益」⇒ 篩選還停在「首領與職責」的減益列打開就是空的。
    -- 值閘：篩選還是舊預設、沒關掉「不重複顯示」、重要減益沒被關掉（v42 對動過減益列的存檔會把它關著——
    -- 那種存檔的減益列照玩家原本的樣子，不碰）。
    [43] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local els = type(party) == "table" and type(party.elements) == "table" and party.elements
        local d = els and els.debuffs
        if type(d) ~= "table" or d.filterMode ~= "bossrole" or d.excludeImportant == false then return end
        if type(els.important) == "table" and els.important.enabled == false then return end
        d.filterMode = "all"
    end,

    -- v44（2026-12-07，使用者同意遷移）：隊伍框增益列的篩選預設從「全部」改成「團隊框增益」（RAID_IN_COMBAT，
    -- 見 Elements/Auras.lua 的 FILTER_MODES）——配「只顯示我上的」就只剩補師要看的那幾顆，長效團隊增益不再佔位置。
    -- 值閘（還是 v40 的預設才換）：篩選「全部」、勾著只看自己放的、白名單與黑名單都沒有打勾的 ID。動過任一項 ⇒ 不動。
    [44] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local b = type(party) == "table" and type(party.elements) == "table" and party.elements.buffs
        if type(b) ~= "table" or b.filterMode ~= "all" or b.onlyMine ~= true then return end
        for _, key in ipairs({ "whitelist", "blacklist" }) do
            local list = b[key]
            if list ~= nil then
                if type(list) ~= "table" then return end
                for _, on in pairs(list) do
                    if on then return end
                end
            end
        end
        b.filterMode = "raidcombat"
    end,
}

-- 把一份設定檔從 fromVersion 補到目前版本。fromVersion 認不出來就當最舊的（1）跑全套。
-- 每步各自 pcall（共用層 MiliUIDB.Migrate），炸掉的那步略過、其他步照跑。
-- 錯誤不彈視窗（玩家處理不了，而且設定檔多的話登入時一份一次），但**記進 ns.errors**，`/muf debug` 看得到——
-- 以前給的是空函式，某一步在某種存檔上炸掉的話誰都不會知道，症狀只剩「改了預設值卻沒生效」。
-- 離線測試（Tests/Migration_test.lua）靠同一張表確認整條鏈沒有任何一步拋錯。
local function RecordStepError(version, err)
    ns.errors = ns.errors or {}
    tinsert(ns.errors, ("DB 遷移 v%s 失敗：%s"):format(tostring(version), tostring(err)))
end
function DB.MigrateProfile(profile, fromVersion)
    if type(profile) ~= "table" then return end
    MiliUIDB.Migrate(profile, PROFILE_MIGRATIONS, tonumber(fromVersion) or 1, ns.DB_VERSION, RecordStepError)
end

-- 帳號層＋設定檔層的遷移。DB.Init 的版本閘（MiliUIDB.Versioned）只在存檔版本較舊時叫這支：
-- from ＝ 存檔的 schemaVersion，seen ＝ max(from, schemaVersionSeen)。
function DB.Migrate(db, from, seen)
    -- 帳號層：v2 單一帳號設定 → 具名設定檔。舊 SV 的 global/units 直接搬進「預設」。
    if from < 2 then
        if db.global or db.units then
            db.profiles = db.profiles or {}
            db.profiles[DB.DEFAULT_PROFILE] = { global = db.global, units = db.units }
            db.global, db.units = nil, nil
        end
    end

    -- 設定檔層：每一份都補到目前版本。
    -- ⚠ 起點取 max(目前版本, 曾經看過的最高版本)。跑過新版又退版、之後再升回來時，
    -- 那幾步遷移已經在這份 SV 上生效過了 —— 再跑一次會把使用者在新版刻意調回去的
    -- 值又改掉（值閘只認「還等於舊預設」，認不出「使用者剛剛才改回舊預設的樣子」）。
    -- seen 由 MiliUIDB.Versioned 算好傳進來。
    for _, profile in pairs(db.profiles or {}) do
        DB.MigrateProfile(profile, seen)
    end
end

------------------------------------------------------------
-- 設定檔
--
-- SV 結構：
--   MiliUI_UnitFrames_DB = {
--       schemaVersion, minimap, optionsWindow,     -- 帳號層，不跟設定檔走
--       profiles    = { ["預設"] = { global=, units= } },
--       profileKeys = { ["米利 - 世界之樹"] = "預設" },   -- 每角色指標
--   }
--
-- ns.db 仍然是一張**扁平的表**（.global/.units/.minimap/.optionsWindow），
-- 所有既有讀取點都不用改。刻意不用 metatable proxy：ns.db.global 落在熱路徑上，
-- 不值得為了換設定檔多付一次 __index。
--
-- 換設定檔一律 ReloadUI：uf.db、Options 的各種 refresher 全都抓著舊表的參照，
-- 就地換指標要逐一補正，而換設定檔是罕見的刻意操作——重載最乾淨，也跟既有的
-- 「匯入並重載」一致。
------------------------------------------------------------
-- ⚠ 這是存進 SV 的 key，**不要翻譯**：翻了之後換客戶端語系就對不上，
-- 使用者會看到一份空白設定。顯示名稱由 Options 那邊翻（共用／角色專屬／自訂）。
DB.DEFAULT_PROFILE = "Default"

local function CharKey()
    return (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?")
end
DB.CharKey = CharKey

-- 全新設定檔的內容（第一次安裝、從預設值新增、全部恢復預設、單位恢復預設都走這支）：預設值 ＋ 樣式層的種子
-- （Styles.Fresh：Styles.FRESH_STYLE＋施法條不重疊，2026-12-05 使用者定案）。BuildDefaults 本身不動，舊存檔補鍵照舊、不遷移。
-- Styles 比這支檔晚載入，執行期才拿
function DB.BuildFresh()
    local d = DB.BuildDefaults()
    if ns.Styles and ns.Styles.Fresh then ns.Styles.Fresh(d.units) end
    return d
end

function DB.Init()
    MiliUI_UnitFrames_DB = type(MiliUI_UnitFrames_DB) == "table" and MiliUI_UnitFrames_DB or {}
    local db = MiliUI_UnitFrames_DB
    -- 版本號閘（共用層 MiliUIDB.Versioned）：
    --   沒有 schemaVersion → 當全新，直接寫成目前版本、不跑遷移
    --   較舊 → DB.Migrate(db, from, seen)，之後寫成目前版本
    --   較新（或開發期版本號被重置）→ 對齊到目前版本，之後的遷移才跑得到。
    --     ⚠ 但要記住「這份 SV 其實看過第幾版」（schemaVersionSeen）。只把版本壓回來的話，
    --     日後升回新版時那幾步遷移會**再跑一次** —— 而值閘型的遷移（例如把某個舊預設值
    --     換成新的）會把使用者在新版刻意改回去的設定又改掉。這跟 Share.Import 那次踩的是
    --     同一種「值閘在錯誤的時機重跑」。
    -- 走完之後把「看過的最高版本」推到目前版本，供下次降版／升版比對。
    MiliUIDB.Versioned(db, ns.DB_VERSION, function(from, seen) DB.Migrate(db, from, seen) end)

    db.profiles = db.profiles or {}
    db.profileKeys = db.profileKeys or {}
    -- 角色 → 職業。設定檔清單要用職業色顯示「角色-伺服器」，而別隻角色的職業
    -- 沒有 API 可查，只能靠每隻角色登入時自己記一筆。
    -- ⚠ 存在帳號層而不是設定檔裡：設定檔會被深拷貝／重新灌種子，放進去會被帶錯。
    db.charClasses = db.charClasses or {}
    db.charClasses[CharKey()] = ns.playerClass
    local key = CharKey()
    local name = db.profileKeys[key]
    if type(name) ~= "string" or not db.profiles[name] then
        name = DB.DEFAULT_PROFILE
        db.profileKeys[key] = name
    end
    if not db.profiles[name] then
        local fresh = DB.BuildFresh()
        db.profiles[name] = { global = fresh.global, units = fresh.units }
    end

    local defaults = DB.BuildDefaults()
    MergeDefaults(db, { minimap = defaults.minimap, optionsWindow = defaults.optionsWindow })
    return DB.Activate(name)
end

------------------------------------------------------------
-- 啟用一份設定檔
--
-- 補齊預設值 → 重指 ns.db → 記下名字。登入與換設定檔走同一支，兩條路不會漂掉。
--
-- ⚠ MergeDefaults 一定要在這裡跑，不能只在登入時對「目前這一份」跑：別份設定檔
-- 可能是在某個鍵加進 BuildDefaults **之前**建立的，直接切過去會缺鍵。
------------------------------------------------------------
function DB.Activate(name)
    local db = MiliUI_UnitFrames_DB
    local p = db.profiles and db.profiles[name]
    if not p then return nil end
    -- 樣式改過數字的話，套用過那款樣式、沒動過那格的單位在這裡跟上（Core/Styles/Rebase.lua）。
    -- ⚠ 要在 MergeDefaults 之前（理由見那支檔頭）。Styles 比這支檔晚載入，執行期才拿
    -- 插件版本沒變就整段跳過（p.styleSig）
    if ns.Styles and ns.Styles.RebaseProfile then ns.Styles.RebaseProfile(p) end
    local defaults = DB.BuildDefaults()
    MergeDefaults(p, { global = defaults.global, units = defaults.units })
    ns.db = { global = p.global, units = p.units,
              minimap = db.minimap, optionsWindow = db.optionsWindow }
    ns.profileName = name
    return ns.db
end

------------------------------------------------------------
-- 三種設定檔
--   共用      key = "Default"，所有角色的預設，不給刪
--   角色專屬  key = "char:<角色> - <伺服器>"，第一次選才建立，內容從共用複製一份
--   自訂      使用者自己命名的
-- 「角色專屬」用保留前綴而不是另開一張表：這樣切換／刪除／匯出匯入全部共用同一
-- 套邏輯，不用到處寫特例。
------------------------------------------------------------
local CHAR_PREFIX = "char:"

function DB.CharProfileKey()
    return CHAR_PREFIX .. CharKey()
end

function DB.IsCharProfile(name)
    return type(name) == "string" and name:sub(1, #CHAR_PREFIX) == CHAR_PREFIX
end

-- 深拷貝：兩份設定檔絕不能共用同一張子表（共用層 Libs/MiliUIDB.lua）
local DeepCopy = MiliUIDB.DeepCopy

-- "char:米利 - 世界之樹" → "米利 - 世界之樹"（顯示層要用）
function DB.CharProfileOwner(name)
    if not DB.IsCharProfile(name) then return nil end
    return name:sub(#CHAR_PREFIX + 1)
end

-- 那隻角色的職業（沒登入過就查不到，回 nil）
function DB.CharClass(charKey)
    local db = MiliUI_UnitFrames_DB
    return db and db.charClasses and db.charClasses[charKey]
end

-- 寫入角色專屬那份。seed 只接受這三種，**沒有預設值**——來源一律由使用者在
-- 切換前的選擇彈窗指定（見 Tab_Share），這裡不替他猜。
--   "current"  目前正在用的那份（眼前看到的樣子）
--   "shared"   共用那份
--   "fresh"    全新預設值
-- ⚠ 會覆蓋既有內容，呼叫端必須先問過。
function DB.SeedCharProfile(seed)
    local db = MiliUI_UnitFrames_DB
    local key = DB.CharProfileKey()
    if seed == "fresh" then
        local d = DB.BuildFresh()
        db.profiles[key] = { global = d.global, units = d.units }
        return key
    end
    local src
    if seed == "shared" then
        src = db.profiles[DB.DEFAULT_PROFILE]
    elseif seed == "current" then
        src = db.profiles[ns.profileName]
    end
    if not src then return nil end
    db.profiles[key] = DeepCopy(src)
    return key
end

-- 全部列出來，包含**別隻角色**的角色專屬——刻意的：想直接切去用別人調好的版面，
-- 或是從別人那份複製一份出來，都靠這個。切過去之後兩邊共用同一張表，改動互相看得到。
function DB.ListProfiles()
    local out = {}
    for name in pairs(MiliUI_UnitFrames_DB.profiles or {}) do out[#out + 1] = name end
    table.sort(out)
    return out
end

------------------------------------------------------------
-- 換設定檔
--
-- 以前一律 ReloadUI，理由是「uf.db 與設定面板都抓著舊表的參照」。那是真的，
-- 但參照可以重新指過去（ns.RebindProfile），不必整個重載。
--
-- ⚠⚠ 只有一種情況非重載不可：**兩份設定檔「啟用的單位」不一樣**。
-- Core/HideBlizzard.lua 是**單向**的 —— 它把暴雪的框 reparent 進隱藏容器並解掉事件，
-- 沒有還原路徑。所以：
--   切到「停用了某個單位」的設定檔 → 我們的框藏起來、暴雪的框仍然藏著 ⇒ 那一格全空
--   切到「多啟用一個單位」的設定檔 → 沒重跑 HideBlizzard ⇒ 兩個框疊在一起
-- 這兩種只有重載乾淨。其餘（純版面／顏色／文字差異）一律走即時切換。
------------------------------------------------------------
local function EnabledUnitSet(profile)
    local set = {}
    for key, udb in pairs((profile or {}).units or {}) do
        if type(udb) == "table" and udb.enabled then set[key] = true end
    end
    return set
end

-- 切到 name 需不需要重載。Tab_Share 拿它決定確認視窗要怎麼寫。
-- ⚠ 自己補預設值再比：設定面板會在 SwitchProfile **之前**問這支，而目標設定檔
-- 可能是在某個鍵加進 BuildDefaults 之前建立的 —— 缺鍵會被誤判成「這個單位沒啟用」，
-- 於是每次切換都說要重載。補一次是冪等的，只是多算一份預設值，很便宜。
function DB.WouldReload(name)
    local db = MiliUI_UnitFrames_DB
    local target = db and db.profiles and db.profiles[name]
    if not target then return true end
    local defaults = DB.BuildDefaults()
    MergeDefaults(target, { global = defaults.global, units = defaults.units })
    local current = db.profiles[ns.profileName]
    if not current then return true end
    local a, b = EnabledUnitSet(current), EnabledUnitSet(target)
    for k in pairs(a) do if not b[k] then return true end end
    for k in pairs(b) do if not a[k] then return true end end
    return false
end

-- 戰鬥中兩條路都不該走（spawn／SetParent 受保護，ReloadUI 更不該在戰鬥中丟）。
-- 整個延後，不做「一半即時一半排隊」——那會留下難推理的中間狀態。
local pendingProfile
local profileWatcher = CreateFrame("Frame")
profileWatcher:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local name = pendingProfile
    pendingProfile = nil
    if name then DB.SwitchProfile(name) end
end)

function DB.SwitchProfile(name)
    local db = MiliUI_UnitFrames_DB
    if not (db.profiles and db.profiles[name]) then return false end
    -- 先補滿目標的預設值：WouldReload 要拿 enabled 比較，缺鍵會比出假差異
    local defaults = DB.BuildDefaults()
    MergeDefaults(db.profiles[name], { global = defaults.global, units = defaults.units })

    db.profileKeys[CharKey()] = name        -- 這一步永遠要做（重載後靠它認得回來）
    if name == ns.profileName then
        -- ⚠ 早退之前要把排隊中的取消掉。戰鬥中先選了 B（排隊）、又改回目前這份 A：
        -- 因為延後期間沒 Activate 過，ns.profileName 仍是 A ⇒ 走到這裡直接 return，
        -- 但 pendingProfile 還是 B ⇒ 脫戰瞬間跳到使用者已經放棄的那一份，
        -- 而 profileKeys 已經寫回 A，兩者就此不一致（下次登入又變回 A）。
        if pendingProfile then
            pendingProfile = nil
            profileWatcher:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
        return true
    end

    if InCombatLockdown() then
        pendingProfile = name
        profileWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return true
    end

    if DB.WouldReload(name) then
        ReloadUI()
        return true
    end
    DB.Activate(name)
    ns.RebindProfile()
    return true
end

-- copyFrom = nil 代表從預設值建立
function DB.CreateProfile(name, copyFrom)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then return false, "empty" end
    if DB.IsCharProfile(name) then return false, "reserved" end   -- char: 是保留前綴
    local db = MiliUI_UnitFrames_DB
    if db.profiles[name] then return false, "exists" end
    if copyFrom then
        local src = db.profiles[copyFrom]
        if not src then return false, "nosource" end
        db.profiles[name] = DeepCopy(src)
    else
        local defaults = DB.BuildFresh()
        db.profiles[name] = { global = defaults.global, units = defaults.units }
    end
    return true
end

-- 刪掉指定那份，指著它的角色改回共用。共用本身不給刪。
function DB.DeleteProfile(name)
    local db = MiliUI_UnitFrames_DB
    if name == DB.DEFAULT_PROFILE or not db.profiles[name] then return false end
    db.profiles[name] = nil
    -- 指著它的角色全部改回預設，不然下次登入會看到空白設定
    for k, v in pairs(db.profileKeys) do
        if v == name then db.profileKeys[k] = DB.DEFAULT_PROFILE end
    end
    return true
end

-- boss1-5 共用 units.boss；其餘直取
function ns.GetUnitDB(unitKey)
    return ns.db and ns.db.units[unitKey]
end

------------------------------------------------------------
-- 恢復預設
------------------------------------------------------------
-- 單一單位（含 totem）：原地 wipe 再灌預設。必須原地——各 uf.db / Options 都抓著這張表的參照
function DB.ResetUnit(unitKey)
    local defaults = DB.BuildFresh().units[unitKey]
    local live = ns.db and ns.db.units[unitKey]
    if not (defaults and live) then return false end
    wipe(live)
    MergeDefaults(live, defaults)
    return true
end

-- 全域樣式（global 區塊）
function DB.ResetGlobal()
    local defaults = DB.BuildDefaults().global
    wipe(ns.db.global)
    MergeDefaults(ns.db.global, defaults)
end

-- 目前這份設定檔全部恢復預設後重載。
-- ⚠ 只動這一份，其他設定檔與帳號層（小地圖、視窗位置）不碰——有設定檔系統之後，
-- 「重置」把整個帳號炸掉太超過了。
function DB.ResetAll()
    local db = MiliUI_UnitFrames_DB
    local name = db and db.profileKeys and db.profileKeys[CharKey()]
    if db and name and db.profiles then
        local defaults = DB.BuildFresh()
        db.profiles[name] = { global = defaults.global, units = defaults.units }
    end
    ReloadUI()
end
