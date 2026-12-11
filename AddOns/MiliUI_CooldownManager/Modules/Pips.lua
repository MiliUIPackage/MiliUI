------------------------------------------------------------
-- 自訂格子：玩家自己加的「法術充能／光環層數」列，一組一列（獨立面板，容器 MiliUICDM_Bar_pips）
--
-- 資料與樣式都借資源條的：
--   * 清單：profile.resources.customRows[specID]（每個專精一份，設定頁在資源條頁）
--   * 樣式：列距、格距、材質、填充方向、填充透明度、邊框粗細／顏色、寬度（0 ＝ 核心技能第一列）一律讀
--     profile.resources，不另開一組；**列高與顏色是每一列自己的**（entry.height／entry.color）
--   * 自己的只有 profile.pips：enabled、pos、anchor、fadeWithEssential、loadConditions、strata
-- 預設跟著核心技能下方（anchor TOP → essential BOTTOM），輔助技能也是：同一邊的自動排開
-- （Core/Layout.lua 的 StackTarget），格子在內、輔助在外 ⇒ 核心 → 自訂格子 → 輔助。
-- 沒有任何一列時面板收合（Bars 的 collapsible 面板：不佔位，輔助改貼核心），輔助就跟原本
-- 一樣貼在核心下方 1px；有列時輔助自動往下讓。
--
--   charges  法術充能。每格由下往上：
--              底色貼圖（BACKGROUND）
--              閘門 StatusBar（透明）：SetMinMaxValues(i-2, i-1)＋SetValue(目前充能數) ——
--                充能數 ≥ i-1 時是滿的，否則是空的
--              裁切框（SetClipsChildren）錨在閘門的**填充貼圖**上：閘門滿 ＝ 跟格子一樣大、空 ＝ 寬 0
--                ├ 回充條 StatusBar（錨在**格子**上、被裁切不是被壓扁）：SetTimerDuration(回充的 duration
--                │  物件)，引擎平滑填滿；顏色 ＝ 這一列的暗版
--                └ 秒數：一顆不畫扇形的 Cooldown（SetCooldownFromDurationObject 同一個物件），只留倒數字
--              填色 StatusBar：SetMinMaxValues(i-1, i)＋SetValue(目前充能數)，滿的格子蓋住下面全部
--            ⇒ 第 i 格已滿：填色蓋住；第 i 格是「下一格」（充能數 = i-1）：閘門滿、回充條看得到、平滑長；
--              更後面的空格：閘門空、什麼都沒有。全程不讀充能數（秘密值照樣對）。
--            ⚠ 閘門的填充貼圖幾何是秘密的（SetValue(秘密值)），錨在它上面的框會被傳染 ⇒ 只有裁切框錨在它上面，
--              裁切框底下的東西一律錨回格子；裁切框與它的子孫不讀任何幾何（GetWidth／GetSize／IsShown）。
--   stacks   光環層數。**引擎寫**：一顆單格 AuraContainer（Modules/AuraBar.lua），initializeFrame 裡把一條
--            整列寬的 StatusBar 交給按鈕的 SetApplicationBar ⇒ 引擎在安全端寫層數，首領戰／M+ 裡
--            GetPlayerAuraBySpellID 回 nil 也照樣對。格子外觀（暗底、黑邊、分隔）是另外畫的裝飾。
--            容器還沒建好（戰鬥中登入、建失敗）時退回明文路徑：GetPlayerAuraBySpellID().applications 直接餵
--            每格的 SetValue（讀不到整列半透明）。
--
-- 門檻換色（entry.thresholds ＝ { { at = N, color }, … }，最多 5 段，2026-12-11）：值 ≥ N 時已滿的格子整段換成那一段的
-- 顏色，跟資源條聖能／氣漩武器的「≥N 換色」同一種效果；好幾段都成立時門檻最高的贏。Lua 一律不比較（秘密值照樣對）：
--   格子路徑（充能列、層數列的明文退路）：每段一組「閘門＋裁切框＋每格一條色條」，跟 Core/StackGate.lua 的層數換色
--            同一招 —— 閘門 SetMinMaxValues(N-1, N)＋SetValue(值)、裁切框錨在閘門的填充貼圖上（值 ≥ N 時整列大、
--            否則寬 0），色條錨在格子上、SetMinMaxValues(i-1, i)＋SetValue(值)（只蓋住已滿的格子）。
--            門檻由低到高、層級由低到高疊 ⇒ 高的贏由繪製順序決定。每格的邊框搬到色條上面一層（cell.top）。
--   引擎路徑（層數列）：一顆按鈕只能交一條 ApplicationBar ⇒ 每段一顆自己的持有框＋容器（AuraBar 的 tier spec：
--            minApplications ＝ N，層數 < N 時引擎把那條藏起來），層級一樣由低到高往上墊；列上的邊框裝飾墊到它們上面。
--            引擎不認 minApplications（12.1.5 以前）就不畫（AuraBar.MinApplicationsSupported）。
--
-- 每列的顯示時機（entry.showWhen）：
--   always           一直顯示（預設）
--   active           charges：回充中（充能不滿）才顯示 —— GetSpellCharges().isActive 是明文布林（NeverSecret），
--                             讀不到時退回 GetSpellChargeDuration():IsZero()（秘密布林）餵 SetAlphaFromBoolean
--                    stacks：有這個光環才顯示 —— 裝飾與填色都建在按鈕子樹裡，按鈕只在有光環時顯示
--   activeOrCombat   charges 限定：回充中或戰鬥中
--   不是 always 的列照樣**佔位**（秘密值下不知道它現在顯不顯示）：面板高度只看有幾列。
--
-- 12.1 秘密值：值一律只轉手、不比較不算術（`x and v or 0` 這種會把秘密值當布林的式子一律改寫成 if）。
-- 格子一律錨在列上（不串在前一格）：SetValue(秘密值) 會讓填色條的幾何變秘密，錨在它身上的框會被傳染。
--
-- 保護：層數列的 AuraContainer 是受保護的 intrinsic，保護沿父層往上傳到列、面板 ⇒ 戰鬥中面板是保護框時
-- 不重排（記旗標、脫戰補做），只重畫值；面板容器的寫入本來就走 ns.Write。
--
-- 事件（SPELL_UPDATE_CHARGES／COOLDOWN、UNIT_AURA、進出戰鬥）只在真的有那一種列時才註冊，處理器只標髒、
-- 下一幀做（ns.Defer）。清單／格數／尺寸變了（專精、天賦、法術書、設定）才重排。
------------------------------------------------------------
local _, ns = ...

-- 關掉貼圖的像素貼齊（Core/Media.lua 的 ns.NoSnap；離線測試沒載 Media 時是空操作）
local function NoSnap(t) if ns.NoSnap then ns.NoSnap(t) end return t end

ns.Pips = {}
local Pips = ns.Pips

local R = ns.Resources
local RC = ns.ResCond
local MAX_SEGMENTS = RC.MAX_SEGMENTS
local SOLID = "Interface\\BUTTONS\\WHITE8X8"
local Plain = R.Plain

local KEY = "pips"
-- 回充條由空長到滿（經過的時間）
local ELAPSED = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime or 0

-- 自己的設定（位置、錨定、開關、淡出）與借來的樣式／清單（資源條那張表）
local function Cfg() return ns.DB and ns.DB.ConfigTable(KEY) end
local function StyleCfg() return ns.DB and ns.DB.ConfigTable("resources") end
Pips.Cfg, Pips.StyleCfg = Cfg, StyleCfg

------------------------------------------------------------
-- 清單與「要建哪些列」
--
--   resources.customRows[specID] = { { kind = "charges"|"stacks", spellID, max, color, height, text, showTime, enabled,
--                                       thresholds }, … }
--   thresholds = { { at = N, color = { r, g, b, a } }, … }：門檻換色（Pips.CleanThresholds／Pips.Thresholds），沒存 ＝ 不換色
--   height 沒存 ＝ CUSTOM_DEFAULT_HEIGHT（不跟資源條的列高走）
--   text = { show, size, font, outline, mode }：這一列自己的數字（充能＝回充秒數、層數＝引擎寫的層數；
--   層數列的 mode 選印層數／秒數／兩者，Pips.TextMode）；
--   沒存 ＝ 充能列看舊欄位 showTime、層數列不顯示；size 0 ＝ 照列高、font／outline "INHERIT" ＝ 跟資源條／主題
--   （Pips.TextStyle）
--
-- 清單的讀寫與規劃都是純函式（吃 cfg、specID 與一個查詢 probe），離線測試得到。
-- cfg 是**資源條的設定表**（清單存在那裡）。
------------------------------------------------------------
local CUSTOM_KINDS = { charges = true, stacks = true }
Pips.CUSTOM_KINDS = CUSTOM_KINDS
Pips.CUSTOM_DEFAULT_STACKS = 5
Pips.CUSTOM_DEFAULT_HEIGHT = 8
Pips.HEIGHT_MIN, Pips.HEIGHT_MAX = 2, 30

-- 純函式：這一列的高（沒存、壞資料 → 預設；超出範圍夾回來）
function Pips.CustomHeight(entry)
    local h = math.floor(tonumber(type(entry) == "table" and entry.height) or Pips.CUSTOM_DEFAULT_HEIGHT)
    return math.max(Pips.HEIGHT_MIN, math.min(Pips.HEIGHT_MAX, h))
end

-- 數字：每一列自己的（entry.text），不跟資源條的「長條上顯示數值」走
Pips.TEXT_SIZE_MIN, Pips.TEXT_SIZE_MAX = 6, 30

-- 純函式：這一列的數字 → show, size, font token, outline token
--   show     text.show 布林；沒存 ⇒ 充能列看舊欄位 showTime（預設開）、層數列預設關
--   size     text.size；0／沒存／壞值 ⇒ 照列高（max(8, 列高−4)）；其餘夾在 TEXT_SIZE_MIN～MAX
--   font     text.font；沒存／空字串 ⇒ "INHERIT"（跟資源條的 textFont → 通用字型）
--   outline  text.outline；沒存 ⇒ "INHERIT"（跟主題的描邊）；其餘原樣回（呼叫端用 Media.Outline 驗）
function Pips.TextStyle(entry, height)
    local e = type(entry) == "table" and entry or {}
    local t = type(e.text) == "table" and e.text or {}
    local show
    if type(t.show) == "boolean" then
        show = t.show
    elseif e.kind == "charges" then
        show = e.showTime ~= false
    else
        show = false
    end
    local size = math.floor(tonumber(t.size) or 0)
    if size <= 0 then
        size = math.max(8, (tonumber(height) or Pips.CUSTOM_DEFAULT_HEIGHT) - 4)
    else
        size = math.max(Pips.TEXT_SIZE_MIN, math.min(Pips.TEXT_SIZE_MAX, size))
    end
    local font = (type(t.font) == "string" and t.font ~= "" and t.font ~= "INHERIT") and t.font or "INHERIT"
    local outline = (type(t.outline) == "string" and t.outline ~= "INHERIT") and t.outline or "INHERIT"
    return show, size, font, outline
end

-- 純函式：層數列的文字內容（entry.text.mode）：stacks（沒存＝這個）／time／stacksTime／timeStacks，
-- 值跟資源條的 R.AuraText 同一組。充能列沒有這個選項（一律回充秒數）
function Pips.TextMode(entry)
    local t = type(entry) == "table" and type(entry.text) == "table" and entry.text or nil
    local v = t and t.mode
    local modes = ns.Resources and ns.Resources.AURA_TEXT_MODES
    if modes and modes[v] then return v end
    return "stacks"
end

-- 門檻換色（entry.thresholds）：最多幾段、門檻的上限（同 Core/StackGate.lua 的層數換色）
Pips.MAX_THRESHOLDS = 5
Pips.THRESHOLD_MAX_AT = 99

-- 純函式：門檻值（整數 1～99）；壞值 nil
function Pips.ThresholdAt(v)
    if type(v) ~= "number" or v ~= v then return nil end
    v = math.floor(v)
    if v < 1 then return nil end
    return math.min(Pips.THRESHOLD_MAX_AT, v)
end

-- 純函式：thresholds 清洗（存檔前、引擎讀之前都過這支）：丟掉壞資料、門檻由低到高、同門檻留第一筆、最多 MAX_THRESHOLDS 段。
-- 回新表 { { at, color = { r, g, b, a } }, … }；一段都沒有回 nil
function Pips.CleanThresholds(list)
    if type(list) ~= "table" then return nil end
    local tmp, seen = {}, {}
    for _, e in ipairs(list) do
        local at = type(e) == "table" and Pips.ThresholdAt(e.at) or nil
        local c = at and RC.ValidColor(e.color)
        if c and not seen[at] then
            seen[at] = true
            tmp[#tmp + 1] = { at = at, color = { r = c.r, g = c.g, b = c.b, a = tonumber(c.a) or 1 } }
        end
    end
    table.sort(tmp, function(a, b) return a.at < b.at end)
    for i = Pips.MAX_THRESHOLDS + 1, #tmp do tmp[i] = nil end
    if tmp[1] == nil then return nil end
    return tmp
end

-- 純函式：這一列實際要畫的門檻（清洗過、門檻超過格數的丟掉：永遠到不了）；沒有回 nil
function Pips.Thresholds(entry, numSeg)
    local list = Pips.CleanThresholds(type(entry) == "table" and entry.thresholds or nil)
    if not list then return nil end
    local n = tonumber(numSeg) or 0
    local out = {}
    for _, t in ipairs(list) do
        if t.at <= n then out[#out + 1] = t end
    end
    if out[1] == nil then return nil end
    return out
end

-- 純函式：明文值 value 落在哪一段（門檻 ≤ value 的最高那段）→ 顏色；都沒到 nil。
-- 遊戲裡不走這支（值可能是秘密，靠閘門的幾何），給設定頁的預覽與離線測試對語意
function Pips.ThresholdColor(list, value)
    if type(list) ~= "table" or type(value) ~= "number" then return nil end
    local hit
    for _, t in ipairs(list) do
        if type(t) == "table" and type(t.at) == "number" and value >= t.at then hit = t.color end
    end
    return hit
end

-- 這個專精的清單；create ＝ 沒有就建（寫入用），否則沒有回 nil
function Pips.CustomRowList(cfg, specID, create)
    if type(cfg) ~= "table" or specID == nil then return nil end
    local all = cfg.customRows
    if type(all) ~= "table" then
        if not create then return nil end
        all = {}
        cfg.customRows = all
    end
    local list = all[specID]
    if type(list) ~= "table" then
        if not create then return nil end
        list = {}
        all[specID] = list
    end
    return list
end

-- 同一個專精裡已經有同種類、同法術的列 → 它的位置
function Pips.FindCustomRow(cfg, specID, kind, spellID)
    for i, e in ipairs(Pips.CustomRowList(cfg, specID) or {}) do
        if type(e) == "table" and e.kind == kind and e.spellID == spellID then return i end
    end
    return nil
end

function Pips.AddCustomRow(cfg, specID, entry)
    if type(entry) ~= "table" or not CUSTOM_KINDS[entry.kind] then return nil end
    local list = Pips.CustomRowList(cfg, specID, true)
    if not list then return nil end
    list[#list + 1] = entry
    return #list
end

-- 刪掉第 i 筆；清單空了就把這個專精的鍵拿掉（存檔不留空表）
function Pips.RemoveCustomRow(cfg, specID, i)
    local list = Pips.CustomRowList(cfg, specID)
    if not (list and type(i) == "number" and list[i] ~= nil) then return false end
    table.remove(list, i)
    if list[1] == nil then cfg.customRows[specID] = nil end
    return true
end

------------------------------------------------------------
-- 推薦清單：新增格子的輸入彈窗裡那顆下拉，選了就帶入法術 ID（層數列連上限一起）
--   class 必填；spec 有寫 ＝ 只給那個專精（術士這種天賦專屬的），沒寫 ＝ 整個職業；
--   requires 有寫 ＝ 那個天賦（法術 ID）學了才推薦（英雄天賦這種跨專精的）
------------------------------------------------------------
local CUSTOM_RECOMMENDED = {
    PALADIN = {
        { kind = "charges", spellID = 190784 },                     -- 神性戰馬
    },
    DEATHKNIGHT = {
        { kind = "charges", spellID = 444347, requires = 444010 },   -- 死亡戰騎（技能；英雄天賦「死亡戰騎」444010 才有）
        { kind = "charges", spellID = 49576 },                      -- 死亡之握（點了兩次充能的天賦才有）
        { kind = "charges", spellID = 48265, spec = 251 },          -- 死神逼近（冰霜）
        { kind = "stacks", spellID = 195181, max = 10, spec = 250 }, -- 骸骨之盾（血魄）
    },
    EVOKER = {
        { kind = "charges", spellID = 358267 },                     -- 盤旋
        { kind = "stacks", spellID = 359618, max = 2, spec = 1467 }, -- 龍能爆發（湮滅）
        { kind = "stacks", spellID = 369299, max = 2, spec = 1468 }, -- 龍能爆發（恩護）
    },
    HUNTER = {
        { kind = "stacks", spellID = 260242, max = 2, spec = 254 },  -- 精準射擊（射擊）
    },
    MAGE = {
        { kind = "stacks", spellID = 44544, max = 2, spec = 64 },    -- 冰霜之指（冰霜）
    },
    MONK = {
        { kind = "charges", spellID = 109132 },                     -- 迅空翻
        { kind = "charges", spellID = 115008 },                     -- 真氣飛龍穿（天賦，取代迅空翻；沒點就靜默跳過）
        { kind = "stacks", spellID = 202090, max = 4, spec = 270 },  -- 僧院教義（織霧）
    },
    PRIEST = {
        { kind = "stacks", spellID = 114255, max = 2, spec = 257 },  -- 光之澎湃（神聖）
    },
    SHAMAN = {
        { kind = "stacks", spellID = 191634, max = 2, spec = 262 },  -- 風暴守護者（元素）
        { kind = "stacks", spellID = 53390, max = 2, spec = 264 },   -- 治療之潮（恢復）
    },
    WARLOCK = {
        { kind = "stacks", spellID = 264173, max = 4, spec = 266 },  -- 魔能之核（惡魔學）
        { kind = "stacks", spellID = 296553, max = 10, spec = 266 }, -- 狂野小鬼（惡魔學）
        { kind = "stacks", spellID = 117828, max = 2, spec = 267 },  -- 爆燃（毀滅；點閃燃是 4）
    },
}
Pips.CUSTOM_RECOMMENDED = CUSTOM_RECOMMENDED

-- 純函式：這個職業／專精、這種列能推薦哪些。用不了的一律靜默跳過（不顯示、不佔位）：
--   別的專精的、這個專精已經加過的、法術不存在的（probe.exists）、要求的天賦沒學的（probe.talent）、
--   充能列：沒學會（probe.known）或現在沒有充能（probe.hasCharges，換天賦會變）
function Pips.CustomRecommendations(cfg, classFile, specID, kind, probe)
    local out = {}
    local list = CUSTOM_RECOMMENDED[classFile]
    if type(list) ~= "table" or specID == nil then return out end
    probe = probe or {}
    for _, r in ipairs(list) do
        local ok = r.kind == kind
            and (r.spec == nil or r.spec == specID)
            and not Pips.FindCustomRow(cfg, specID, r.kind, r.spellID)
            and (not probe.exists or probe.exists(r.spellID))
            and (not r.requires or not probe.talent or probe.talent(r.requires))
        if ok and kind == "charges" then
            ok = (not probe.known or probe.known(r.spellID))
                and (not probe.hasCharges or probe.hasCharges(r.spellID))
        end
        if ok then out[#out + 1] = r end
    end
    return out
end

local function ClampSegments(n)
    n = math.floor(tonumber(n) or 0)
    if n < 1 then return nil end
    return math.min(MAX_SEGMENTS, n)
end
Pips.ClampSegments = ClampSegments

-- 純函式：一筆的格數（不管學了沒）。充能上限：API 讀得到就用它（天賦會改），讀不到才退回存檔的 max、再退 2；
-- 層數：存檔的 max、沒存 CUSTOM_DEFAULT_STACKS。設定頁的門檻上限也照這支
function Pips.EntrySegments(e, probe)
    if type(e) ~= "table" then return nil end
    if e.kind == "charges" then
        local m = probe and probe.maxCharges and type(e.spellID) == "number" and probe.maxCharges(e.spellID)
        return ClampSegments(m) or ClampSegments(e.max) or 2
    end
    return ClampSegments(e.max) or Pips.CUSTOM_DEFAULT_STACKS
end

-- 純函式：這個專精實際要建哪些自訂列。
--   probe.known(spellID)      → 充能法術學了沒（stacks 不問：沒有光環 ＝ 全空，列照顯示）
--   probe.maxCharges(spellID) → 明文的充能上限或 nil（讀不到／秘密值）
-- 回傳 { { index, entry, kind, spellID, numSeg }, … }，順序照清單；壞資料、enabled = false、
-- 未學會的充能法術都不建
function Pips.PlanCustomRows(cfg, specID, probe)
    local out = {}
    local list = Pips.CustomRowList(cfg, specID)
    if not list then return out end
    probe = probe or {}
    for i, e in ipairs(list) do
        if type(e) == "table" and CUSTOM_KINDS[e.kind] and type(e.spellID) == "number" and e.enabled ~= false then
            local n
            if e.kind ~= "charges" or not probe.known or probe.known(e.spellID) then
                n = Pips.EntrySegments(e, probe)
            end
            if n then
                out[#out + 1] = { index = i, entry = e, kind = e.kind, spellID = e.spellID, numSeg = n,
                                  showWhen = Pips.ShowWhen(e), height = Pips.CustomHeight(e),
                                  thresholds = Pips.Thresholds(e, n) }
            end
        end
    end
    return out
end

-- 顯示時機：每種列開放哪幾種（設定頁的下拉照這張表；順序＝選單順序）
local SHOW_WHEN = {
    charges = { "always", "active", "activeOrCombat" },
    stacks  = { "always", "active" },
}
Pips.SHOW_WHEN = SHOW_WHEN

-- 純函式：這一筆實際生效的顯示時機（沒存、壞資料、這種列不開放的值 → always）
function Pips.ShowWhen(entry)
    local v = type(entry) == "table" and entry.showWhen
    local kinds = type(entry) == "table" and SHOW_WHEN[entry.kind]
    if type(v) ~= "string" or not kinds then return "always" end
    for _, k in ipairs(kinds) do if k == v then return v end end
    return "always"
end

-- 純函式：充能列這一次的透明度。
--   mode      always | active | activeOrCombat
--   isActive  GetSpellCharges().isActive（明文布林；讀不到 nil）
--   inCombat  明文
--   base      平常的透明度（讀不到值時 0.5）
-- 回傳數字 ＝ 直接 SetAlpha；回傳 nil ＝ Lua 決定不了，呼叫端改用引擎（duration:IsZero() 餵 SetAlphaFromBoolean）
function Pips.ChargeAlpha(mode, isActive, inCombat, base)
    if mode ~= "active" and mode ~= "activeOrCombat" then return base end
    if mode == "activeOrCombat" and inCombat then return base end
    if isActive == true then return base end
    if isActive == false then return 0 end
    return nil
end

-- 純函式：第 i 格的填色條與閘門的 min／max（SetValue 目前充能數）。
--   填色 (i-1, i)：充能數 ≥ i 滿、≤ i-1 空
--   閘門 (i-2, i-1)：充能數 ≥ i-1 滿（這一格是「下一格」或已經滿了）、≤ i-2 空（還輪不到）
function Pips.FillRange(i) return i - 1, i end
function Pips.GateRange(i) return i - 2, i - 1 end

-- 純函式：容器高度 ＝ 各列高加總＋列距（heights 是每列的高；沒有列 ＝ 0：輔助技能貼回核心下方）
function Pips.PanelHeight(heights, gap)
    if type(heights) ~= "table" or heights[1] == nil then return 0 end
    local sum = 0
    for _, h in ipairs(heights) do sum = sum + h end
    return sum + (#heights - 1) * gap
end

-- 遊戲裡的 probe：學了沒（兩支 API 過 pcall；秘密值當學了，API 都不在也當學了）與
-- 充能上限（明文才收，順手記下來，秘密值下沿用上次的明文值）
local lastChargeMax = {}

local function CustomKnown(id)
    local book = C_SpellBook
    local any = false
    for _, fn in ipairs({ book and book.IsSpellKnown, book and book.IsSpellInSpellBook }) do
        if fn then
            any = true
            local ok, v = pcall(fn, id)
            if ok then
                if ns.IsSecret(v) then return true end
                if v then return true end
            end
        end
    end
    return not any
end

local function CustomMaxCharges(id)
    local fn = C_Spell and C_Spell.GetSpellCharges
    if fn then
        local ok, info = pcall(fn, id)
        if ok and type(info) == "table" then
            local ok2, m = pcall(function() return info.maxCharges end)
            if ok2 then m = Plain(m) else m = nil end
            if m and m > 0 then
                lastChargeMax[id] = m
                return m
            end
        end
    end
    return lastChargeMax[id]
end

local gameProbe = { known = CustomKnown, maxCharges = CustomMaxCharges }
Pips.gameProbe = gameProbe

-- 推薦清單用的 probe：充能看「現在」有沒有（不吃 lastChargeMax 的舊值 —— 換掉天賦後那是過期的）
Pips.recommendProbe = {
    known = CustomKnown,
    -- 天賦學了沒：被動天賦只有 IsPlayerSpell 準，IsSpellKnown 一起問；任一個明文 true 就算（讀不到當沒學：推薦寧缺勿濫）
    talent = function(id)
        for _, fn in ipairs({ _G.IsPlayerSpell or false, C_SpellBook and C_SpellBook.IsSpellKnown or false }) do
            if fn then
                local ok, v = pcall(fn, id)
                if ok and not ns.IsSecret(v) and v == true then return true end
            end
        end
        return false
    end,
    exists = function(id)
        local fn = C_Spell and C_Spell.GetSpellInfo
        if not fn then return true end
        local ok, info = pcall(fn, id)
        return ok and type(info) == "table"
    end,
    hasCharges = function(id)
        local fn = C_Spell and C_Spell.GetSpellCharges
        if not fn then return true end
        local ok, info = pcall(fn, id)
        return ok and type(info) == "table"
    end,
}

-- 自訂列的顏色：存檔的色 → 職業色
local function CustomColor(entry)
    local c = RC.ValidColor(entry and entry.color)
    if c then return c.r, c.g, c.b end
    local r, g, b = ns.Style.Accent()
    return r, g, b
end
Pips.CustomColor = CustomColor

-- 自訂列的目前值（原始值，可能是秘密值）、回充的 duration 物件、回充中（明文布林或 nil）。讀不到回 nil
local function CustomValue(plan)
    if plan.kind == "stacks" then return R.AuraStacks(plan.spellID), nil, nil end
    local fn = C_Spell and C_Spell.GetSpellCharges
    local cur, active
    if fn then
        local ok, info = pcall(fn, plan.spellID)
        if ok and type(info) == "table" then
            local ok2, v, a = pcall(function() return info.currentCharges, info.isActive end)
            if ok2 then
                cur = v
                -- isActive 是 NeverSecret；保險起見照樣驗過明文才收
                if type(a) == "boolean" and not ns.IsSecret(a) then active = a end
            end
        end
    end
    local dfn = C_Spell and C_Spell.GetSpellChargeDuration
    local dur
    if dfn then
        local ok, d = pcall(dfn, plan.spellID)
        if ok then dur = d end
    end
    return cur, dur, active
end
Pips.CustomValue = CustomValue

------------------------------------------------------------
-- 框
------------------------------------------------------------
local container, root
local customRows = {}           -- 池化的列（frame 刪不掉；格子懶建）
local pendingRelayout = false   -- 戰鬥中面板是保護框、該重排的時候記在這裡

-- 充能格（見檔頭的層次）。層數格只用底色與填色（明文退路）
local function MakeCustomCell(row)
    local cell = CreateFrame("Frame", nil, row)
    -- 底、回充條、填色跟 1px 邊相接：不貼齊
    cell.bg = NoSnap(cell:CreateTexture(nil, "BACKGROUND"))
    cell.bg:SetTexture(SOLID)
    cell.bg:SetAllPoints(cell)
    -- 閘門：透明，只拿它的填充貼圖當裁切框的錨點
    cell.gate = CreateFrame("StatusBar", nil, cell)
    cell.gate:SetAllPoints(cell)
    cell.gate:SetStatusBarTexture(SOLID)
    local gt = cell.gate:GetStatusBarTexture()
    if gt then gt:SetVertexColor(0, 0, 0, 0) end
    cell.clip = CreateFrame("Frame", nil, cell)
    cell.clip:SetClipsChildren(true)
    if gt then
        cell.clip:SetPoint("TOPLEFT", gt, "TOPLEFT", 0, 0)
        cell.clip:SetPoint("BOTTOMRIGHT", gt, "BOTTOMRIGHT", 0, 0)
    end
    -- 回充條：錨在格子上（被裁切，不是被壓扁）
    cell.rc = CreateFrame("StatusBar", nil, cell.clip)
    cell.rc:SetAllPoints(cell)
    cell.rc:SetStatusBarTexture(SOLID)
    NoSnap(cell.rc)
    -- 秒數：不畫扇形的 Cooldown，只留倒數字
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, cell.clip, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints(cell)
        if cd.SetDrawSwipe then cd:SetDrawSwipe(false) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
        -- ⚠ 先給字型（像素字型、跟數值文字同一套）；樣式在 LayoutCustomRow 依列高重套
        if fs then ns.Media.SetPixelFont(fs, 8, "OUTLINE") end
        cell.cd = cd
    end
    cell.bar = CreateFrame("StatusBar", nil, cell)
    cell.bar:SetAllPoints(cell)
    cell.bar:SetStatusBarTexture(SOLID)
    NoSnap(cell.bar)
    -- 邊框自己一層：門檻換色的色條疊在填色上面，邊框要再壓在色條上面（層級在 LayoutCustomRow）
    cell.top = CreateFrame("Frame", nil, cell)
    cell.top:SetAllPoints(cell)
    cell.edges = R.Edges(cell.top)
    cell:Hide()
    return cell
end

-- 層級（相對於格子）：填色 +4、門檻第 k 段 +4+k、邊框在最上面
local TIER_LV = 4
local TOP_LV = TIER_LV + Pips.MAX_THRESHOLDS + 1
-- 引擎路徑：列上的邊框裝飾墊到門檻容器上面（主容器的條在 列+4、第 k 段的條在 列+5+k；層數文字是主條 +10）
local DECOR_LV = 12

-- 門檻換色的一段（格子路徑，見檔頭）：閘門與裁切框掛在列上，色條懶建在裁切框底下
local function MakeTier(row)
    local tier = { bars = {} }
    tier.gate = CreateFrame("StatusBar", nil, row)
    tier.gate:SetAllPoints(row)
    tier.gate:SetStatusBarTexture(SOLID)
    local gt = tier.gate:GetStatusBarTexture()
    if gt then gt:SetVertexColor(0, 0, 0, 0) end
    tier.clip = CreateFrame("Frame", nil, row)
    tier.clip:SetClipsChildren(true)
    -- ⚠ 閘門餵過秘密值之後填充貼圖的幾何是秘密的：只有裁切框錨在它上面，色條一律錨回格子、不讀任何幾何
    if gt then
        tier.clip:SetPoint("TOPLEFT", gt, "TOPLEFT", 0, 0)
        tier.clip:SetPoint("BOTTOMRIGHT", gt, "BOTTOMRIGHT", 0, 0)
    end
    tier.ok = gt ~= nil
    return tier
end

local function HideCellTiers(row, from)
    local tiers = row.tiers
    if not tiers then return end
    for k = from, #tiers do
        tiers[k].gate:Hide()
        tiers[k].clip:Hide()
    end
end

-- 格子路徑的門檻：照 plan.thresholds 排版（值在 UpdateCustomRow 餵）。回傳實際排了幾段
local function LayoutCellTiers(row, plan, tex, alpha, lv)
    local list = plan.thresholds
    local n = list and #list or 0
    row.tiers = row.tiers or {}
    local shown = 0
    for k = 1, n do
        local th = list[k]
        local tier = row.tiers[k]
        if not tier then
            tier = MakeTier(row)
            row.tiers[k] = tier
        end
        if tier.ok then
            shown = k
            tier.gate:SetFrameLevel(lv + TIER_LV)
            tier.gate:SetMinMaxValues(th.at - 1, th.at)
            tier.clip:SetFrameLevel(lv + TIER_LV + k)
            local c = th.color
            for i = 1, plan.numSeg do
                local b = tier.bars[i]
                if not b then
                    b = CreateFrame("StatusBar", nil, tier.clip)
                    NoSnap(b)
                    tier.bars[i] = b
                end
                b:SetFrameLevel(lv + TIER_LV + k)
                b:ClearAllPoints()
                b:SetAllPoints(row.cells[i])
                b:SetStatusBarTexture(tex)
                b:SetMinMaxValues(Pips.FillRange(i))
                local t = b:GetStatusBarTexture()
                if t then t:SetVertexColor(c.r, c.g, c.b, (c.a or 1) * alpha) end
                b:Show()
            end
            for i = plan.numSeg + 1, #tier.bars do tier.bars[i]:Hide() end
            tier.gate:Show()
            tier.clip:Show()
        else
            tier.gate:Hide()
            tier.clip:Hide()
        end
    end
    HideCellTiers(row, n + 1)
    row.tierCount = shown
    return shown
end

-- 引擎路徑的門檻：一段一顆持有框（AuraBar.New），from 之後的收起來
local function HideEngineTiers(row, from)
    local hs = row.abTiers
    if not (hs and ns.AuraBar) then return end
    for k = from, #hs do ns.AuraBar.HideContainer(hs[k]) end
end

local function OnAuraRegen() Pips.Mark(true) end

local function MakeCustomRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.cells = {}                    -- 懶建：要幾格建幾格（frame 刪不掉，建了就留著重用）
    row.ab, row.abDecor, row.engine = false, false, false   -- 引擎寫層數的持有框／裝飾（懶建）
    row:Hide()
    return row
end

local function HideCells(row, from)
    for i = from, #row.cells do
        local cell = row.cells[i]
        if cell.cd then cell.cd:Clear() end
        cell:Hide()
        -- 陰影框掛在列上（層級＝列 − 1），格子藏了它不會跟著藏
        if ns.Shape then ns.Shape.HideEdgeShadow(cell) end
    end
end

-- 層數列：引擎寫的那條（AuraBar）。回傳 true ＝ 用引擎；false ＝ 退回明文格子
-- 這一列的數字（Pips.TextStyle 解成遊戲端的值）：show, 字級（UIParent 座標）, 字型 token, 描邊旗標
local function RowText(plan, style)
    local show, size, font, outline = Pips.TextStyle(plan.entry, plan.height)
    local token = ns.Media.ElementFont(font, ns.Media.ElementFont(style.textFont, ns.Setting(nil, "font")))
    local flags = (outline == "INHERIT") and ns.Media.ThemeOutline() or ns.Media.Outline(outline)
    return show, size, token, flags
end
Pips.RowText = RowText                -- 設定頁的預覽框（Options/ResourcePreview.lua）用同一支

-- 持有框的層級：戰鬥中保護框寫不得（重排本來就延到脫戰，這裡只是保險）
local function SetHolderLevel(h, lv)
    if InCombatLockdown() and ns.IsProtectedFrame and ns.IsProtectedFrame(h) then return end
    h:SetFrameLevel(lv)
end

-- 引擎路徑的門檻（主容器 ready 之後才叫）：第 k 段的持有框墊在 列+1+k，每段的條比主條高 ⇒ 高的贏
local function LayoutEngineTiers(row, plan, W, n, tex, alpha, reversed, mask, count)
    row.abTiers = row.abTiers or {}
    local base = row:GetFrameLevel() or 1
    local list = plan.thresholds
    for k = 1, count do
        local th = list[k]
        local h = row.abTiers[k]
        if not h then
            h = ns.AuraBar.New(row, OnAuraRegen)
            row.abTiers[k] = h
        end
        SetHolderLevel(h, base + 1 + k)
        local c = th.color
        local status = ns.AuraBar.Apply(h, {
            spellIDs = { plan.spellID }, max = n, texture = tex, color = { r = c.r, g = c.g, b = c.b },
            alpha = alpha * (tonumber(c.a) or 1), reversed = reversed, mask = mask,
            tier = { at = th.at, step = W / n },
        })
        h.tierStatus = status
        if status ~= "ready" then ns.AuraBar.HideContainer(h) end
    end
    HideEngineTiers(row, count + 1)
end

local function LayoutStackEngine(row, plan, style, W, H, gap, r, g, b, alpha, reversed, tex, count)
    if not ns.AuraBar then return false end
    row.ab = row.ab or ns.AuraBar.New(row, OnAuraRegen)
    SetHolderLevel(row.ab, (row:GetFrameLevel() or 1) + 1)
    local n = plan.numSeg
    -- 門檻換色要幾段（引擎不認 minApplications 就不畫）
    local tiers = (plan.thresholds and ns.AuraBar.MinApplicationsSupported and ns.AuraBar.MinApplicationsSupported())
        and #plan.thresholds or 0
    local geom = {
        W = W, H = H, n = n, gap = gap, segW = (W - gap * (n - 1)) / n, reversed = reversed, segments = true,
        dim = ns.Resources.DimArray(style), px = R.DecorPx(style), edge = R.EdgeArray(style),
        bgTex = ns.Resources.BgTexture(style), shadow = R.ShadowArray(style),
    }
    local inside = plan.showWhen == "active"
    -- 透明格距：格距 > 0 時填色貼圖掛遮罩把格距挖掉（AuraBar.MaskPlan），裝飾就不畫分隔
    local mask = gap > 0 and { period = geom.segW + gap, gap = gap, pixel = ns.P.Pixel(1) } or nil
    geom.mask = mask ~= nil
    local status = ns.AuraBar.Apply(row.ab, {
        spellIDs = { plan.spellID }, max = n, texture = tex, color = { r = r, g = g, b = b }, alpha = alpha,
        reversed = reversed, inside = inside and geom or nil, mask = mask,
        count = count,          -- 層數文字（引擎寫；樣式進簽章，改了換容器、戰鬥中等脫戰）
        -- 「有光環才顯示」的裝飾在按鈕子樹裡：有門檻時邊框墊到門檻的條上面（主條 +8，層數文字是 +10）
        decorUp = (inside and tiers > 0) and 8 or nil,
    })
    row.engineStatus = status
    if status ~= "ready" then
        ns.AuraBar.HideContainer(row.ab)
        ns.AuraBar.HideRowDecor(row)
        HideEngineTiers(row, 1)
        return false
    end
    if inside then
        ns.AuraBar.HideRowDecor(row)
    else
        ns.AuraBar.RowDecor(row, geom, (row:GetFrameLevel() or 1) + DECOR_LV)
    end
    LayoutEngineTiers(row, plan, W, n, tex, alpha, reversed, mask, tiers)
    return true
end

-- style：資源條的設定表（樣式照它）
local function LayoutCustomRow(row, plan, style, W, H)
    local numSeg = plan.numSeg
    row:SetSize(W, H)
    row:SetAlpha(1)
    local reversed = ns.FillReversed(style)
    local tex = ns.Media.Texture(style.texture)
    local gap = ns.P.Pixel(tonumber(style.segmentSpacing) or 1)     -- 引擎列（裝飾自己處理 0 間距）
    local r, g, b = CustomColor(plan.entry)
    local alpha = tonumber(style.barAlpha) or 1
    local charges = plan.kind == "charges"
    local showText, fontSize, font, outline = RowText(plan, style)

    row.engine = false
    if not charges then
        -- 層數文字交給引擎（SetApplicationCount）：字級換成實體像素（按鈕子樹裡的 FontString 忽略父層縮放）
        local count
        if showText then
            local scale = UIParent:GetEffectiveScale()
            if not scale or scale <= 0 then scale = 1 end
            count = { font = ns.Media.Font(font), size = fontSize * scale, outline = outline,
                      mode = Pips.TextMode(plan.entry), decimals = 0, off = { R.TextOffset(style) } }
        end
        row.engine = LayoutStackEngine(row, plan, style, W, H, gap, r, g, b, alpha, reversed, tex, count)
        if row.engine then
            HideCells(row, 1)
            HideCellTiers(row, 1)
            row.tierCount = 0
            return
        end
    else
        if row.ab then ns.AuraBar.HideContainer(row.ab) end
        if ns.AuraBar then ns.AuraBar.HideRowDecor(row) end
        HideEngineTiers(row, 1)
    end

    local fmt = ns.Text and ns.Text.PlainFormatter and ns.Text.PlainFormatter(0)
    -- 邊框粗細／顏色照資源條的全域外觀（自訂格子沒有逐列外觀）
    local bt, bc = R.BorderSize(style), R.BorderColor(style)
    local spx, sa = R.ShadowOf(style)        -- 邊緣陰影：每格一圈，陰影框是列的子框（層級＝列 − 1）
    for i = 1, numSeg do
        local cell = row.cells[i]
        if not cell then
            cell = MakeCustomCell(row)
            row.cells[i] = cell
        end
        local x, segW = R.SegCell(W, numSeg, style.segmentSpacing, i, bt)
        R.PaintEdges(cell.edges, bt, bc)
        if ns.Shape then ns.Shape.EdgeShadow(row, cell, spx, sa) end
        cell:SetSize(segW, H)
        cell:ClearAllPoints()
        if reversed then
            cell:SetPoint("TOPRIGHT", row, "TOPRIGHT", -x, 0)
        else
            cell:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
        end
        -- 層級每次重排都重設：父層的 strata／level 可能被結構套用改過
        local lv = cell:GetFrameLevel()
        cell.bg:SetTexture(ns.Resources.BgTexture(style))
        local dc, da = ns.Resources.DimColor(nil, style)
        cell.bg:SetVertexColor(dc.r, dc.g, dc.b, da)
        cell.gate:SetFrameLevel(lv + 1)
        cell.clip:SetFrameLevel(lv + 1)
        cell.rc:SetFrameLevel(lv + 2)
        cell.bar:SetFrameLevel(lv + TIER_LV)
        cell.top:SetFrameLevel(lv + TOP_LV)
        cell.bar:SetStatusBarTexture(tex)
        cell.bar:SetMinMaxValues(Pips.FillRange(i))
        local t = cell.bar:GetStatusBarTexture()
        if t then t:SetVertexColor(r, g, b, alpha) end
        if charges then
            cell.gate:SetMinMaxValues(Pips.GateRange(i))
            cell.clip:Show()
            -- 回充條：這一列顏色的暗版，往下一格的方向長
            cell.rc:SetStatusBarTexture(tex)
            cell.rc:SetReverseFill(reversed)
            local rt = cell.rc:GetStatusBarTexture()
            if rt then rt:SetVertexColor(r * 0.5, g * 0.5, b * 0.5, alpha) end
            local cd = cell.cd
            if cd then
                cd:SetFrameLevel(lv + 3)
                if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(not showText) end
                local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
                if fs then
                    ns.Media.SetPixelFont(fs, fontSize, outline, font)
                    fs:SetTextColor(1, 1, 1, 1)
                    fs:ClearAllPoints()
                    fs:SetPoint("CENTER", cell, "CENTER", R.TextOffset(style))
                end
                if fmt and cd.SetCountdownFormatter then pcall(cd.SetCountdownFormatter, cd, fmt) end
                if cd.SetCountdownMillisecondsThreshold then pcall(cd.SetCountdownMillisecondsThreshold, cd, 0) end
                cd:Show()
            end
        else
            -- 層數的明文退路：沒有回充
            cell.clip:Hide()
            if cell.cd then cell.cd:Clear() end
        end
        cell:Show()
    end
    HideCells(row, numSeg + 1)
    -- 門檻換色（充能列與層數的明文退路）：層級照格子的（格子都是列的子框，同一層）
    LayoutCellTiers(row, plan, tex, alpha, row.cells[1] and row.cells[1]:GetFrameLevel() or ((row:GetFrameLevel() or 1) + 1))
end

-- 充能列的顯示時機：Lua 決定得了就 SetAlpha，決定不了（isActive 讀不到）交給引擎
local function ApplyChargeAlpha(row, plan, base, dur, isActive)
    -- 設定模式（Options/LiveEdit.lua 的 Showcase）：充能列照「一直顯示」畫，玩家打開設定看得到它的樣子
    --（層數列做不到：整列在 AuraButton 子樹裡，引擎依光環在不在決定）
    local mode = plan.showWhen
    if ns.LiveEdit and ns.LiveEdit.Showcase and ns.LiveEdit.Showcase() then mode = "always" end
    local a = Pips.ChargeAlpha(mode, isActive, InCombatLockdown() and true or false, base)
    if a then
        row:SetAlpha(a)
        return
    end
    -- duration:IsZero() 是秘密布林：取得可以、測試不行 ⇒ 直接餵 SetAlphaFromBoolean
    local zero
    if dur and dur.IsZero then
        local ok, z = pcall(dur.IsZero, dur)
        if ok then zero = z end
    end
    -- 秘密值連跟 nil 比都會拋錯：先問是不是秘密值
    if (ns.IsSecret(zero) or zero ~= nil) and row.SetAlphaFromBoolean and pcall(row.SetAlphaFromBoolean, row, zero, 0, base) then return end
    row:SetAlpha(base)             -- 什麼都讀不到：寧可顯示
end

local function UpdateCustomRow(row)
    local plan = row.plan
    if not plan then return end
    local charges = plan.kind == "charges"
    if row.engine then
        -- 層數由引擎寫；顯不顯示也是按鈕自己的事（active 時裝飾在按鈕子樹裡）
        row.valueState = "engine"
        row:SetAlpha(1)
        return
    end
    local cur, dur, isActive = CustomValue(plan)
    -- 只看型別（type() 回真實型別，不讀值）：秘密數字照樣是 "number"
    local readable = type(cur) == "number"
    local vs = "unreadable"
    if readable then
        if ns.IsSecret(cur) then vs = "secret" else vs = "plain" end
    end
    row.valueState = vs
    local base = readable and 1 or 0.5
    if charges then
        ApplyChargeAlpha(row, plan, base, dur, isActive)
    elseif plan.showWhen == "active" then
        -- 層數的明文退路：有沒有這個光環（表的真假，不讀內容）
        local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
        local has = false
        if get then
            local ok, aura = pcall(get, plan.spellID)
            has = ok and aura ~= nil
        end
        row:SetAlpha(has and base or 0)
    else
        row:SetAlpha(base)
    end
    for i = 1, plan.numSeg do
        local cell = row.cells[i]
        -- ⚠ 不能寫 `readable and cur or 0`：`or` 要判斷 cur 的真假，秘密值當布林用會拋錯
        if readable then cell.bar:SetValue(cur) else cell.bar:SetValue(0) end   -- 引擎決定這格亮多少，秘密值照樣對
        if charges then
            if readable then cell.gate:SetValue(cur) else cell.gate:SetValue(-1) end
            local cd = cell.cd
            if dur then
                cell.rc:Show()
                pcall(cell.rc.SetTimerDuration, cell.rc, dur, nil, ELAPSED)
                if cd then pcall(cd.SetCooldownFromDurationObject, cd, dur, true) end
            else
                cell.rc:Hide()
                if cd then cd:Clear() end
            end
        end
    end
    -- 門檻換色：每段的閘門與色條餵同一個值（秘密值原樣轉手；讀不到 ⇒ 閘門關、色條空）
    local tiers, nt = row.tiers, row.tierCount or 0
    for k = 1, nt do
        local tier = tiers[k]
        if readable then tier.gate:SetValue(cur) else tier.gate:SetValue(-1) end
        for i = 1, plan.numSeg do
            local b = tier.bars[i]
            if readable then b:SetValue(cur) else b:SetValue(0) end
        end
    end
end

------------------------------------------------------------
-- 重排與重畫
------------------------------------------------------------
local customShown = 0
local laidOut = false            -- 排過版了沒（false ＝ 下一次 Update 一定重排）
local customHas = { charges = false, stacks = false, combat = false }
local SyncEvents                 -- 定義在事件那一段（前置宣告）

local function HideRows(from)
    for i = from, #customRows do
        local row = customRows[i]
        row:Hide()
        row.plan, row.valueState, row.engine = nil, nil, false
        HideCells(row, 1)
        HideCellTiers(row, 1)
        row.tierCount = 0
        if row.ab and ns.AuraBar then ns.AuraBar.HideContainer(row.ab) end
        HideEngineTiers(row, 1)
        if ns.AuraBar then ns.AuraBar.HideRowDecor(row) end
    end
end

-- 層數列的 AuraContainer 讓面板變成保護框：戰鬥中不能 SetSize／SetPoint／Show／Hide 列 ⇒ 記旗標、脫戰補
local function MustDefer()
    return InCombatLockdown() and root ~= nil and ns.IsProtectedFrame and ns.IsProtectedFrame(root)
end

local function OnRegenRelayout()
    ns.Events.Unregister("PLAYER_REGEN_ENABLED", "pips_relayout")
    if pendingRelayout then
        pendingRelayout = false
        Pips.Mark(true)
    end
end

local function DeferRelayout()
    pendingRelayout = true
    ns.Events.Register("PLAYER_REGEN_ENABLED", "pips_relayout", OnRegenRelayout)
end

local function Relayout(style, W)
    local heights = {}
    local gap = ns.P.Scale(tonumber(style.rowSpacing) or 1)
    W = ns.P.Scale(W)
    local plans = Pips.PlanCustomRows(style, ns.specID, gameProbe)
    customHas.charges, customHas.stacks, customHas.combat = false, false, false
    local prev
    for i, plan in ipairs(plans) do
        local row = customRows[i]
        if not row then
            row = MakeCustomRow(root)
            customRows[i] = row
        end
        row.plan = plan
        local H = ns.P.Scale(plan.height)
        heights[i] = H
        customHas[plan.kind] = true
        if plan.showWhen == "activeOrCombat" then customHas.combat = true end
        row:ClearAllPoints()
        if prev then
            row:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -gap)
        else
            row:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
        end
        prev = row
        row:Show()
        LayoutCustomRow(row, plan, style, W, H)
        if row.ab and ns.AuraBar then ns.AuraBar.KickPending(row.ab) end
        if row.abTiers and ns.AuraBar then
            for _, h in ipairs(row.abTiers) do ns.AuraBar.KickPending(h) end
        end
    end
    HideRows(#plans + 1)
    customShown = #plans
    SyncEvents()
    -- 顯示時機不是 always 的列照樣佔位（秘密值下不知道它現在顯不顯示）
    ns.Bars.SetPanelSize(KEY, W, Pips.PanelHeight(heights, gap))
end

local function UpdateRows()
    for i = 1, customShown do
        local ok, err = xpcall(UpdateCustomRow, ns.ReportError, customRows[i])
        if not ok then Pips.lastError = err end
    end
end

-- force：重排（清單、格數、尺寸設定、寬度都可能變了）。不給 ＝ 只重畫值（充能／光環事件走這條）
function Pips.Update(force)
    if not root then return end
    local cfg, style = Cfg(), StyleCfg()
    if not cfg or cfg.enabled == false or not style then
        if MustDefer() then DeferRelayout() return end
        HideRows(1)
        customShown = 0
        customHas.charges, customHas.stacks, customHas.combat = false, false, false
        SyncEvents()
        laidOut = false
        -- 關著也收合：跟著這裡的輔助技能改貼核心下方
        ns.Bars.SetPanelSize(KEY, ns.P.Scale(R.Width(style, KEY)), 0)
        return
    end
    if force or not laidOut then
        if MustDefer() then
            DeferRelayout()
        else
            Relayout(style, R.Width(style, KEY))
            laidOut = true
        end
    end
    UpdateRows()
end

------------------------------------------------------------
-- 事件：只標髒，下一幀做
------------------------------------------------------------
local dirtyRelayout, dirtyValues, armed = false, false, false

local function Flush()
    armed = false
    local re, va = dirtyRelayout, dirtyValues
    dirtyRelayout, dirtyValues = false, false
    if re then
        Pips.Update(true)
    elseif va then
        Pips.Update(false)
    end
end

-- relayout：true ＝ 重算清單與重排；其他 ＝ 只重畫值
local function Mark(relayout)
    if relayout then dirtyRelayout = true else dirtyValues = true end
    if not armed then
        armed = true
        ns.Defer(Flush)
    end
end
Pips.Mark = Mark

-- 清單可能變的事件（法術學會／忘掉、天賦改了充能上限、換專精、進世界）
local RELAYOUT_EVENTS = {
    SPELLS_CHANGED = true, PLAYER_TALENT_UPDATE = true, TRAIT_CONFIG_UPDATED = true,
    PLAYER_SPECIALIZATION_CHANGED = true, PLAYER_ENTERING_WORLD = true,
}
-- 值的事件（很密）：只在有那一種列時才註冊
local CHARGE_EVENTS = { SPELL_UPDATE_CHARGES = true, SPELL_UPDATE_COOLDOWN = true }
local COMBAT_EVENTS = { PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true }

local evFrame
local evCharges, evAura, evCombat = false, false, false

local function OnEvent(_, event)
    Mark(RELAYOUT_EVENTS[event] == true)
end

-- 重排時對一次帳：充能列 → SPELL_UPDATE_CHARGES／COOLDOWN；層數列 → UNIT_AURA（player，明文退路用；
-- 引擎寫的列不需要，但容器可能還沒建好）；「不滿或戰鬥中」→ 進出戰鬥
SyncEvents = function()
    if not evFrame then return end
    local wantCharges = customHas.charges and true or false
    if wantCharges ~= evCharges then
        evCharges = wantCharges
        for e in pairs(CHARGE_EVENTS) do
            if wantCharges then evFrame:RegisterEvent(e) else evFrame:UnregisterEvent(e) end
        end
    end
    local wantAura = customHas.stacks and true or false
    if wantAura ~= evAura then
        evAura = wantAura
        if wantAura then evFrame:RegisterUnitEvent("UNIT_AURA", "player") else evFrame:UnregisterEvent("UNIT_AURA") end
    end
    local wantCombat = customHas.combat and true or false
    if wantCombat ~= evCombat then
        evCombat = wantCombat
        for e in pairs(COMBAT_EVENTS) do
            if wantCombat then evFrame:RegisterEvent(e) else evFrame:UnregisterEvent(e) end
        end
    end
end

local function RegisterEvents()
    if evFrame then return end
    evFrame = CreateFrame("Frame")
    evFrame:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    for _, e in ipairs({ "SPELLS_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "PLAYER_ENTERING_WORLD" }) do
        evFrame:RegisterEvent(e)
    end
    evFrame:SetScript("OnEvent", OnEvent)
end

------------------------------------------------------------
-- 初始化（ns.StartEngine：Resources 之後）
------------------------------------------------------------
local function MinSize()
    local style = StyleCfg() or {}
    return R.Width(style, KEY), Pips.CUSTOM_DEFAULT_HEIGHT
end

function Pips.Init()
    if container then return end
    container = ns.Bars.RegisterPanel(KEY, {
        anchorPoint = "TOP",                  -- 貼在核心技能下方、往下長，列數增減時上緣不動
        collapsible = true,                   -- 沒有列 ＝ 收合（不佔位，後面的接到上一層）
        minSize     = MinSize,
        relayout    = function() Pips.Update(true) end,
    })
    root = CreateFrame("Frame", nil, container)
    root:SetAllPoints(container)
    RegisterEvents()
    ns.RegisterCallback("FirstRowWidthChanged", KEY, function()
        local style = StyleCfg()
        if style and (tonumber(style.width) or 0) <= 0 then Mark(true) end
    end)
    ns.RegisterCallback("ProfileChanged", KEY, function() Mark(true) end)
    -- 進出設定模式：充能列的顯示時機照範例／照真的重畫（只重畫值）
    ns.RegisterCallback("ShowcaseChanged", KEY, function() Mark(false) end)
    ns.RegisterCallback("SpecChanged", KEY, function() Mark(true) end)
    Pips.Update(true)
end

-- 設定頁改了值（資源條頁：清單、樣式、這裡的位置／錨定／淡出）：重排＋結構＋ alpha
function Pips.Apply()
    if not container then return end
    Pips.Update(true)
    if InCombatLockdown() then ns.Bars.Request(KEY, "structure") else ns.Bars.ApplyStructure(KEY) end
    if ns.Visibility then ns.Visibility.Apply(KEY) end
end

------------------------------------------------------------
-- 除錯
------------------------------------------------------------
-- 第 i 列的框（除錯與冒煙用；不是公開 API）
function Pips.RowFrame(i)
    if type(i) ~= "number" or i < 1 or i > customShown then return nil end
    return customRows[i]
end

local function AnchorText(cfg)
    local a = type(cfg) == "table" and cfg.anchor
    if type(a) == "table" and type(a.to) == "string" then
        return ("錨 %s %s→%s (%s, %s)"):format(a.to, tostring(a.point), tostring(a.relPoint), tostring(a.x), tostring(a.y))
    end
    local pos = type(cfg) == "table" and type(cfg.pos) == "table" and cfg.pos or {}
    return ("位置 %s (%s, %s)"):format(tostring(pos.point), tostring(pos.x), tostring(pos.y))
end

local SHOW_TEXT = { always = "一直", active = "作用中", activeOrCombat = "作用中或戰鬥" }

function Pips.DebugLines()
    local out = {}
    if not container then
        out[1] = "  自訂格子：沒有初始化"
        return out
    end
    local cfg, style = Cfg(), StyleCfg()
    local specID = ns.specID
    local list = Pips.CustomRowList(style, specID)
    local h = container.GetHeight and container:GetHeight()
    local lc = type(cfg) == "table" and type(cfg.loadConditions) == "table" and cfg.loadConditions or {}
    out[#out + 1] = ("  自訂格子：%s  專精 %s  清單 %d 筆  顯示 %d 列  高 %s  %s  alpha %s  載入條件 騎乘藏 %s／只在戰鬥 %s  事件 充能 %s／光環 %s／戰鬥 %s%s")
        :format((cfg and cfg.enabled ~= false) and "開" or "關", tostring(specID), list and #list or 0, customShown,
                tostring(Plain(h)), AnchorText(cfg), tostring(ns.Visibility and ns.Visibility.Current(KEY)),
                lc.hideMounted and "是" or "否", lc.onlyCombat and "是" or "否",
                evCharges and "開" or "關", evAura and "開" or "關", evCombat and "開" or "關",
                pendingRelayout and "  （戰鬥中，重排延到脫戰）" or "")
    -- 清單裡每一筆都印（沒建列的寫原因）
    for i, e in ipairs(list or {}) do
        local row
        for j = 1, customShown do
            if customRows[j].plan and customRows[j].plan.index == i then row = customRows[j] end
        end
        local kind = type(e) == "table" and tostring(e.kind) or "?"
        local id = type(e) == "table" and tostring(e.spellID) or "?"
        if row then
            -- 值是不是秘密：用上一次更新時記的狀態（只看型別與 issecretvalue，不讀值）
            local vs = row.valueState
            local state = vs == "secret" and "秘密" or vs == "plain" and "明文" or vs == "unreadable" and "讀不到"
                or vs == "engine" and "引擎寫" or "—"
            local extra = ""
            if row.plan.kind == "stacks" and row.ab and ns.AuraBar then
                local bound = ns.AuraBar.Bound(row.ab)
                extra = ("  容器 %s／交條 %s"):format(tostring(row.engineStatus),
                    bound == true and "是" or bound == false and "失敗" or "未知")
            end
            -- 門檻換色：每段走哪條路（引擎：容器狀態；格子：有沒有排上）
            local th = row.plan.thresholds
            if th then
                local parts = {}
                for k, t in ipairs(th) do
                    local st
                    if row.engine then
                        local th_h = row.abTiers and row.abTiers[k]
                        if not (ns.AuraBar.MinApplicationsSupported and ns.AuraBar.MinApplicationsSupported()) then
                            st = "引擎不支援"
                        else
                            st = th_h and tostring(th_h.tierStatus) or "—"
                        end
                    else
                        st = (k <= (row.tierCount or 0)) and "格子" or "—"
                    end
                    parts[#parts + 1] = ("≥%d %s"):format(t.at, st)
                end
                extra = extra .. "  門檻 " .. table.concat(parts, "／")
            end
            out[#out + 1] = ("    自訂 %d. %-7s spellID %s  ×%d  高 %d  值 %s  顯示 %s%s")
                :format(i, kind, id, row.plan.numSeg, row.plan.height, state, SHOW_TEXT[row.plan.showWhen] or "?", extra)
            if row.plan.kind == "stacks" and row.ab and ns.AuraBar and ns.AuraBar.DebugLines then
                for _, line in ipairs(ns.AuraBar.DebugLines(row.ab, { e.spellID })) do out[#out + 1] = line end
            end
        else
            local why
            if type(e) ~= "table" or not CUSTOM_KINDS[e.kind] or type(e.spellID) ~= "number" then why = "壞資料"
            elseif cfg and cfg.enabled == false then why = "自訂格子關著"
            elseif e.enabled == false then why = "關閉"
            elseif e.kind == "charges" and not CustomKnown(e.spellID) then why = "法術未學會"
            else why = "沒有建列" end
            out[#out + 1] = ("    （自訂 %d. %s spellID %s）%s"):format(i, kind, id, why)
        end
    end
    return out
end
