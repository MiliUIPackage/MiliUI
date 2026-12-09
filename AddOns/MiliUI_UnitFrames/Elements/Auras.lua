------------------------------------------------------------
-- 光環（buffs / debuffs / important / defensives）：12.1 路線 A —— AuraContainer intrinsic
-- 骨架沿用自己寫過的 12.1 轉接層，實戰驗證過
--
-- 元件清單在 Core/DB.lua 的 ns.AURA_ELEMENTS；每個元件一份規格（檔尾 ELEMENT_SPECS）：
--   buffs／debuffs     一個模式一組 AuraGroup（下面「篩選模式」那段說的「單位框天生單選」）
--   important          重要減益：五類各一組、互斥、預算切給各組（隊伍框才有，Core/AuraRecords.lua）
--   defensives         減傷：重大／外部兩組
-- 宣告哪幾組（records）與每組幾顆（預算）是 Core/AuraRecords.lua 的純函式；這支負責建容器與樣式。
--
-- 鐵律：
--   * 樣式只能在 initializeFrame 內做（之後 AuraButton 變 forbidden）
--   * 絕不從按鈕回讀尺寸（回傳秘密值），尺寸一律來自設定
--   * maximumLineSize 是主軸像素預算 = 顆數 ×（尺寸＋間距）
--   * 容器建好外觀就烘死，設定變更 → 簽章比對 → 重建
--   * 插件永遠拿不回剩餘秒數；倒數顯示全部交出 widget 讓暴雪驅動
--   * 「剩 N 秒才顯示數字」與「依剩餘時間上色」同一條 ColorCurve（alpha＋顏色階梯，暴雪端取樣 RemainingDuration）
------------------------------------------------------------
local _, ns = ...

-- ⚠ 要在 FILTER_MODES／MODE_LABELS 之前宣告：那些表在檔案層就求值，
-- 宣告寫在後面會抓到同名的全域 nil，標籤全變空字串而且不報錯
local L = ns.L

local Media = ns.Media
local AR = ns.AuraRecords

------------------------------------------------------------
-- 篩選模式
--
-- 12.1 讀不到光環內容，所以過濾只能交給引擎。兩個管道：
--   token  filter 字串裡的一段（"HARMFUL|CROWD_CONTROL"），`|` 串接、`!` 否定
--   cand   candidateFilters 表，引擎端求值 —— 有些概念沒有對應的 token，只能走這裡
-- 完整詞彙與六條硬規則見 .claude/notes 的 wow-121-aura-filter-vocabulary。
--
-- ✅ **布林型 candidateFilters 對敵對單位正常運作**（2026-08-28 首領戰實測）：
--    同一個容器，「全部」顯示首領的 4 顆增益，切成「可偷取或驅散」
--    （`{ isStealable = true }`）就變空 —— 差別只有那個 payload，所以引擎確實採用了它，
--    首領的增益本來就沒有可偷取的。**不需要為這幾個模式補身分閘。**
--    ⚠ wow-121-identity-gate-failopen 那篇的 fail-open 只講 `include/excludeSpellIDs`，
--      而且觀察全部來自「友方隊友」情境，不要外推到這裡。
--    ⚠ 還沒驗的是黑名單（`excludeSpellIDs`）在敵對單位的增益列上會不會被靜默忽略。
--
-- ⚠⚠ 這裡刻意設計成**一個模式只對應一個 AuraGroup**。想「多個類別同時顯示」的話：
-- token 不能 OR ⇒ 一類一個 group ⇒ 要手工維護互斥否定鏈（而且只能否定**已啟用**的
-- 類別，否定沒啟用的會吃掉本來該顯示的光環）；再加上跨 group 沒有任何總量 API
-- （maxFrameCount 是每 group 的，SetFlowLayoutMaximumLineSize 是**換行**預算不是上限，
-- 超過只會多疊一列）⇒ 還得自己切預算，切錯就是靜默漏顯示。做完整那一套的實作
-- 動輒上千行，絕大部分都是在付這兩筆帳。
-- 團隊框需要那套（它問的是「這個隊友身上最重要的**那一個**」，天生多類別競爭）；
-- 單位框不需要（它問的是「這個目標身上我在乎的**那一類**」，天生單選）。
-- 單一 group ⇒ maxCount 全額給它，互斥與預算兩個問題都不存在。
--
-- ⚠ `IMPORTANT` 這個 token 沒有定論（有的實作認為它只標 HELPFUL，也有實作拿它配
-- HARMFUL 出貨），所以「重要」走 candidateFilter `isPriorityAura`，兩邊都不得罪。
-- ⚠ 友方單位的減益禁止 ID 過濾，只有標記 NeverSecret 的法術例外。黑名單在
-- 那一欄只收 NeverSecret 的（設定視窗用 C_Secrets.GetSpellAuraSecrecy 事先擋），
-- 所以不會變成「有時有用有時沒用」。
------------------------------------------------------------
local FILTER_MODES = {
    all         = {},
    -- 增益
    stealable   = { cand = { isStealable = true } },
    cancelable  = { token = "CANCELABLE" },
    bigdef      = { token = "BIG_DEFENSIVE" },
    extdef      = { token = "EXTERNAL_DEFENSIVE" },
    -- 「戰鬥中團隊框會顯示的」：暴雪自己的團隊框挑增益用的旗標（逐法術手標）。配「只顯示我上的」就是補師要看的那幾顆
    -- （持續恢復、護盾），耐力、印記這類長效團隊增益不在裡面。隊伍框的預設（v44）。
    -- ⚠ 這個 token 配 HELPFUL|PLAYER 在我們這裡還沒實機用過：被拒的話 BuildFilter 會退回「全部」（少過濾看得見、全空看不見）
    raidcombat  = { token = "RAID_IN_COMBAT" },
    -- 減益
    dispellable = { token = "RAID_PLAYER_DISPELLABLE" },
    cc          = { token = "CROWD_CONTROL" },
    priority    = { cand = { isPriorityAura = true } },
    bossrole    = { cand = { isBossOrRoleAura = true } },
}

-- 下拉選單的內容與順序（設定面板用）。"all" 一律排第一。
local MODE_ORDER = {
    buffs   = { "all", "raidcombat", "stealable", "cancelable", "bigdef", "extdef" },
    debuffs = { "all", "dispellable", "cc", "priority", "bossrole" },
}

local MODE_LABELS = {
    all         = L["All"],
    stealable   = L["Stealable or purgeable"],
    cancelable  = L["Cancelable by right-click"],
    bigdef      = L["Major defensives"],
    extdef      = L["External defensives"],
    raidcombat  = L["Raid frame buffs"],
    dispellable = L["Dispellable by me"],
    cc          = L["Crowd control"],
    priority    = L["Important"],
    bossrole    = L["Boss and role auras"],
}

-- 設定面板呼叫（Options/Tab_Unit.lua）。模式清單只有這裡一份。
function ns.AuraFilterItems(elementName)
    local items = {}
    -- 不認得的元件照它的種類（ns.AURA_KIND）給增益或減益那一份
    local order = MODE_ORDER[elementName]
        or (ns.AURA_KIND and ns.AURA_KIND[elementName] == "debuff" and MODE_ORDER.debuffs)
        or MODE_ORDER.buffs
    for _, key in ipairs(order) do
        items[#items + 1] = { text = MODE_LABELS[key] or key, value = key }
    end
    return items
end

------------------------------------------------------------
-- filter 字串組裝
--
-- ⚠ 被客戶端拒絕的 filter 字串是**靜默全空** —— 容器建得起來、事件也收得到，
-- 就是一顆光環都不進來，看起來跟「插件壞了」一模一樣。所以兩件事缺一不可：
--   ① 記下被拒的字串（/muf debug 印得出來）
--   ② 逐級退回，絕不整組放棄（少顯示看得見，全空看不見）
------------------------------------------------------------
ns.auraRejectedFilters = {}

local function ValidFilter(f)
    -- 沒有這支 API 的話別擋（讓引擎自己決定），只有明確說「不合法」才算數
    if not (AuraUtil and AuraUtil.IsValidFilterString) then return true end
    local ok, valid = pcall(AuraUtil.IsValidFilterString, f)
    if ok and valid then return true end
    ns.auraRejectedFilters[f] = (ns.auraRejectedFilters[f] or 0) + 1
    return false
end

------------------------------------------------------------
-- 黑名單／白名單 → candidateFilters.excludeSpellIDs／includeSpellIDs
--
-- 插件端讀不到光環內容，所以「不要顯示這幾顆」只能把法術 ID 交給引擎。
-- ⚠ 引擎對「友方單位的**減益**」禁止 ID 過濾（反自動化），只有標記 NeverSecret
-- 的法術例外 —— 疲勞、自律這類長駐噪音剛好都是（預設名單見 Core/DB.lua 的 SATED_DEBUFFS）。
-- 增益、以及敵方身上的減益則不受限。
------------------------------------------------------------

-- 存檔裡的名單 → 交給引擎的 ID 集合，沒有就回 nil。
-- 一律新建：存檔裡的名單帶 false（移除過的預設條目，見 Core/DB.lua 的 SATED_DEBUFFS），
-- 也不能讓引擎拿著 SV 本體。
local function IDSet(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for id, on in pairs(list) do
        if on then out[id] = true end
    end
    return next(out) and out or nil
end

-- 白名單 → candidateFilters.includeSpellIDs：名單有東西就只顯示名單裡的
-- （「只想盯幾顆要補的 DoT」）。限制跟黑名單同一條：友方單位的減益只認 NeverSecret。
-- ⚠ 名單是空的 ⇒ **不送這個欄位**（等於沒開白名單），不是送一張空表 ——
-- 空的 includeSpellIDs 引擎怎麼解讀沒驗過，而「清空名單就恢復原狀」也是設定頁寫給玩家的行為。
-- ⚠ 兩張名單同時有東西時一起送：白名單決定範圍，黑名單在那個範圍裡再扣。
-- 秘密值：名單是玩家自己填的明文法術 ID，比對在暴雪安全端做
-- （AuraContainerUtil.DoesAuraPassCandidateFilters），我們的 Lua 從頭到尾不碰光環的 spellId。
-- 引擎准不准比對看 CanApplyIdentityCandidateFilters（2026-11-20 對過 live 原始碼）：
--   * 敵方單位的減益（首領、敵對目標）、友方的增益 ⇒ 准，白名單完整生效
--   * 友方單位的減益 ⇒ 只准 NeverSecret；**不准比對的光環在有白名單時一律被拒**
--     （fail-closed，不會變成全部顯示）——跟黑名單「不准就照樣顯示」方向相反
local function WithLists(cand, edb)
    local ex, inc = IDSet(edb.blacklist), IDSet(edb.whitelist)
    if not (ex or inc) then return cand end
    -- ⚠ 不能直接往 mode.cand 上加：那是 FILTER_MODES 裡的共用常數表，
    -- 改下去會污染每一個用到同一個模式的單位。一律複製一份新的。
    local out = {}
    if cand then
        for k, v in pairs(cand) do out[k] = v end
    end
    out.excludeSpellIDs = ex        -- 格式：[spellID] = true
    out.includeSpellIDs = inc
    return out
end

-- 回傳 filter 字串 ＋ candidateFilters（可能是 nil）
--
-- 模式與「只顯示我上的」是**可以疊的**（`HARMFUL|CROWD_CONTROL|PLAYER` 仍然是
-- 一個 group）。onlyMine 保留成獨立勾選而不是併進模式清單，除了能疊之外，
-- 也讓既有設定檔不必遷移。
local function BuildFilter(baseFilter, edb)
    local mode = FILTER_MODES[edb.filterMode or "all"] or FILTER_MODES.all
    local f = baseFilter
    if mode.token then f = f .. "|" .. mode.token end
    if edb.onlyMine then f = f .. "|PLAYER" end
    if ValidFilter(f) then return f, WithLists(mode.cand, edb) end

    -- 退回階梯。模式的 token 被拒 ⇒ 那個模式整個做不到，cand 那一半也不送
    -- （兩半是同一個概念，只送一半會得到一個沒人要求過的結果）。
    -- 黑名單／白名單跟模式無關，兩層退回都要帶著。
    if edb.onlyMine then
        local withPlayer = baseFilter .. "|PLAYER"
        if ValidFilter(withPlayer) then return withPlayer, WithLists(nil, edb) end
    end
    return baseFilter, WithLists(nil, edb)
end

------------------------------------------------------------
-- 能力偵測
------------------------------------------------------------
local caps = { build = select(4, GetBuildInfo()) or 0 }
local MIN_BUILD = 120100

local function Detect()
    if caps.detected then return caps end
    caps.detected = true
    -- 永恆版的 Interface 是 16001（小於 120100），但跑的是同一套 12.1 光環引擎
    -- （Blizzard_AuraContainer 一字不差）⇒ 不吃版本閘，照樣往下實測模板在不在。
    -- 少了這條，永恆上整片光環列與驅散高亮都會靜默不建
    if caps.build < MIN_BUILD and not ns.IS_FOREVER then return caps end
    local ok, frame = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    if not ok or not frame then return caps end
    frame:Hide()
    caps.auraContainer = type(frame.AddAuraGroup) == "function"
    caps.flowLayout = type(frame.SetFlowLayoutAnchorPoint) == "function"
    return caps
end

------------------------------------------------------------
-- 倒數格式：NumericRule 分段（出貨插件驗證過的寫法）
--   <1 秒    小數（"0.4"）—— 少了這段，秒段的 min=1 會讓最後一整秒都卡在 "1"
--   <91 秒   純數字（"27"）
--   ≥91 秒   "Nm"（分數向上取整，2m32s → "3m"，跟暴雪自己的框架一致）
--   >5400 秒 "Nh"（分數會超過 90 就改印時；照字面放 5401 的話 (5400, 5401) 那一秒印 "91m"）
-- 時間格式（global.auraTimeFormat，玩家回報 2026-10-21：想跟暴雪自己的倒數一樣）：
--   "minutes"  上面那四段
--   "mmss"     （預設）60 秒起印分:秒（先照秒段往下取成整秒，再拆成分（捨去）與秒（餘數））、
--              121 秒起改回整分鐘（"3m"，無條件進位）⇒ 2:00 還是分:秒；時那段照舊。
--              秒段往下取 ⇒ 顯示到 n 就換的點照字面放 60／121（往上取才要退一秒）
-- ⚠ 向上取整要做在規則層（step = 60／3600、rounding = Up）再用 components 的 div 取商。
--   以前寫在 components 上（{ div = 60, rounding = up }、沒給 step）：API 文件說 rounding 是「step 的取法」，
--   沒有 step 就不取 ⇒ 商數交給 %d 截掉，1:59 印成 "1m"（2026-10-21 冷卻管理器的玩家回報，同一個寫法）。
--   文件也沒講 div 的商是整數還是帶小數，先進位成 60 的倍數，兩種解讀除出來都一樣
-- 不用 SecondsFormatter：它的三種縮寫在中文全都輸出「秒」，設計上沒有無單位出口
-- 小數段的 step 0.1 ＋ "%.1f" 抄自 Platynator 的施法時間與 Ayije_CDM 的冷卻文字；
-- 沿用 Down 取整（跟秒段一致），所以最後一格是 "0.0"，不會先跳一下 "1.0"
------------------------------------------------------------
local TIME_FORMATS = { minutes = true, mmss = true }
-- 不認得的值（壞掉的存檔、匯入字串）一律當預設的 "mmss"
local function TimeFormatOf(v) return TIME_FORMATS[v] and v or "mmss" end

local formatters = {}           -- [時間格式] = formatter（建不起來記 false）
do
    local R = Enum and Enum.NumericRuleFormatRounding
    local down, up = R and R.Down or nil, R and R.Up or nil

    -- 整包重建：斷點加進去就收不回來，要退掉小數段只能換一顆新的 formatter
    local function Build(tenths, mmss)
        local f = C_StringUtil.CreateNumericRuleFormatter()
        if tenths then
            f:AddBreakpoint({ threshold = 0, step = 0.1, rounding = down, format = "%.1f" })
        end
        f:AddBreakpoint({ threshold = tenths and 1 or 0, step = 1, rounding = down, min = 1, format = "%d" })
        if mmss then
            f:AddBreakpoint({ threshold = 60, step = 1, rounding = down, format = "%d:%02d",
                              components = { { div = 60, step = 1, rounding = down },
                                             { mod = 60, step = 1, rounding = down } } })
        end
        f:AddBreakpoint({ threshold = mmss and 121 or 91, step = 60, rounding = up, format = "%dm",
                          components = { { div = 60 } } })
        f:AddBreakpoint({ threshold = 5400.0001, step = 3600, rounding = up, format = "%dh",
                          components = { { div = 3600 } } })
        return f
    end

    -- 兩種格式在載入時一次建好：InitAuraButton 跑在暴雪的 initializeFrame 裡（污染的執行流程），
    -- 那裡只查表、不建東西（同 DurationCurve 的顧慮）
    for tf in pairs(TIME_FORMATS) do
        formatters[tf] = false
        if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
            local mmss = tf == "mmss"
            local ok, formatter = pcall(Build, true, mmss)
            -- 客戶端要是不吃 0.1 的 step，退回整秒；整顆 formatter 掉了會換成暴雪自己那套
            -- 帶單位的格式，那個更難看
            if not ok or not formatter then ok, formatter = pcall(Build, false, mmss) end
            if ok and formatter then formatters[tf] = formatter end
        end
    end
end

local function DurationFormatter(timeFormat)
    return formatters[TimeFormatOf(timeFormat)] or nil
end

-- 設定頁預覽的假秒數照同一套寫法印（明文整數，不經引擎；Options/Preview.lua）
function ns.AuraPreviewDurationText(sec)
    local tf = TimeFormatOf(ns.db and ns.db.global and ns.db.global.auraTimeFormat)
    if sec > 5400 then return ("%dh"):format(math.ceil(sec / 3600)) end
    if sec >= (tf == "mmss" and 121 or 91) then return ("%dm"):format(math.ceil(sec / 60)) end
    if tf == "mmss" and sec >= 60 then return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end
    return tostring(sec)
end

-- 倒數文字的 ColorCurve：「依剩餘時間上色」的顏色階梯＋「剩餘低於門檻秒數才顯示」的 alpha 階梯，同一條曲線
-- （引擎取樣 RemainingDuration）。點列表是 Core/AuraRecords.lua 的 DurationColorPoints（純函式，設定頁預覽也用它）。
--
-- ⚠⚠ 這個**絕對不能在 initializeFrame 裡呼叫**。那個 callback 跑在暴雪
-- Blizzard_AuraContainerFrameProviders 的 CreateFrame 裡（securecallfunction 內），
-- 執行流程一定是被我們污染的，而 `CreateColor()` 會走到
-- `ColorMixin:OnLoad` → `self:SetRGBA(...)`：
--
--   Blizzard_SharedXMLBase/Color.lua:10: attempted to index a table that cannot be
--   accessed while tainted (execution tainted by 'MiliUI_UnitFrames')
--
-- 所以做兩件事：
--   1. **快取**。曲線只跟點列表有關（每一點的秒數與四個色值全進快取鍵），同一個設定全部按鈕共用一顆。
--   2. 由呼叫端在容器建立時（正常的插件路徑，不在暴雪的 frame 建立堆疊裡）先
--      WarmDurationCurves 一次；初始化裡就只是查表，一次 CreateColor 都不做。
-- CreateColor／AddPoint 另外包 pcall：哪天暴雪把更多表鎖起來，代價是「退回白字／沒有淡出」，
-- 不是整顆按鈕建到一半斷掉。
local curveCache = {}

-- 建好（或查快取）回傳曲線；建不出來回 nil。warm ＝ 這次是乾淨路徑上的預熱，可以真的建；
-- 不是預熱（initializeFrame 裡）就只查表，沒有的話不在那裡建
local function DurationCurve(points, warm)
    if not points then return nil end
    local key = AR.DurationPointsKey(points)
    local hit = curveCache[key]
    if hit ~= nil then return hit or nil end          -- false = 建過但失敗，不要重試
    if not warm then return nil end

    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then
        curveCache[key] = false
        return nil
    end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then
        curveCache[key] = false
        return nil
    end
    local added = pcall(function()
        for _, p in ipairs(points) do
            curve:AddPoint(p[1], CreateColor(p[2], p[3], p[4], p[5]))
        end
    end)
    if not added then
        curveCache[key] = false
        return nil
    end
    curveCache[key] = curve
    return curve
end

-- 在乾淨的插件路徑上先把曲線建好放進快取，讓 initializeFrame 只需要查表。
-- 上色那條建不出來時要退回的白字曲線（只有顯示門檻）也一起建
local function WarmDurationCurves(style)
    if not (style and style.showDuration) then return end
    DurationCurve(style.durationPoints, true)
    DurationCurve(style.durationFallbackPoints, true)
end

------------------------------------------------------------
-- 「我能驅散哪幾種」（重要減益的「+」角標用）
--
-- 角標本身不讀光環：四張白貼圖交給 AddDispelTypeTexture，色表把我能驅散的學派畫成白／黑、
-- 其餘**每一個**學派都列成全透明（漏列的學派會保留引擎自己的學派色 ⇒ 不能驅散的也冒出一個彩色「+」）。
-- 色表在綁定時複製進按鈕 ⇒ 學派集合是容器簽章的一部分，換專精／天賦（集合真的變了）就脫戰重建。
--
-- 正式服：專精固定給的學派 ＋ 天賦節點（照成熟團隊框的對照表，節點 ID 是暴雪天賦樹的 nodeID，
--   activeRank > 0 ＝ 點了）。術士靠寵物的燒灼魔法（寵物法術書）。
-- 永恆版：沒有天賦節點，看法術書有沒有那支驅散法術（1.x 的法術 ID）。
-- 事件一來延一秒合併再算（天賦一次存檔會連發好幾個事件；專業點數也會發 TRAIT_CONFIG_UPDATED，
-- 所以只有集合真的變了才重建）。
------------------------------------------------------------
local DISPEL_NAMES = { "Magic", "Curse", "Disease", "Poison", "Bleed" }

-- [specID] = { [學派] = true（專精固定有）| 天賦 nodeID | { nodeID, … }（任一點了就有） }
local DISPEL_NODES = {
    [102]  = { Curse = 82241, Poison = 82241 },                         -- 德魯伊 平衡
    [103]  = { Curse = 82241, Poison = 82241 },                         -- 德魯伊 野性
    [104]  = { Curse = 82241, Poison = 82241 },                         -- 德魯伊 守護
    [105]  = { Curse = true, Magic = true, Poison = true },             -- 德魯伊 恢復
    [1467] = { Curse = 93294, Disease = 93294, Poison = { 93306, 93294 }, Bleed = 93294 },               -- 喚能師 毀滅
    [1468] = { Curse = 93294, Disease = 93294, Magic = true, Poison = true, Bleed = 93294 },              -- 喚能師 守護
    [1473] = { Curse = 93294, Disease = 93294, Poison = { 93306, 93294 }, Bleed = 93294 },               -- 喚能師 增輝
    [62]   = { Curse = 62116 }, [63] = { Curse = 62116 }, [64] = { Curse = 62116 },                      -- 法師
    [268]  = { Disease = 101090, Poison = 101090 },                     -- 武僧 釀酒
    [269]  = { Disease = 101150, Poison = 101150 },                     -- 武僧 御風
    [270]  = { Disease = 101089, Magic = true, Poison = 101089 },       -- 武僧 織霧
    [65]   = { Disease = 81508, Magic = true, Poison = 81508, Bleed = 81616 },                           -- 聖騎士 神聖
    [66]   = { Disease = 81507, Poison = 81507, Bleed = 81616 },        -- 聖騎士 防護
    [70]   = { Disease = 81507, Poison = 81507, Bleed = 81616 },        -- 聖騎士 懲戒
    [256]  = { Disease = 82705, Magic = true },                         -- 牧師 戒律
    [257]  = { Disease = 82705, Magic = true },                         -- 牧師 神聖
    [258]  = { Disease = 82704, Magic = 82699 },                        -- 牧師 暗影
    [262]  = { Curse = 103608, Poison = 103599 },                       -- 薩滿 元素
    [263]  = { Curse = 103608, Poison = 103599 },                       -- 薩滿 增強
    [264]  = { Curse = 81073, Magic = true, Poison = 103599 },          -- 薩滿 恢復
}
-- 永恆版（1.x）：[職業] = { [學派] = { 法術 ID, … } }，學到任一支就算
local FOREVER_DISPELS = {
    PRIEST  = { Magic = { 527, 988 }, Disease = { 528, 552 } },
    PALADIN = { Magic = { 4987 }, Poison = { 1152, 4987 }, Disease = { 1152, 4987 } },
    DRUID   = { Curse = { 2782 }, Poison = { 8946, 2893 } },
    SHAMAN  = { Poison = { 526 }, Disease = { 2870 } },
    MAGE    = { Curse = { 475 } },
}
local SINGE_MAGIC = 89808                                   -- 術士寵物：燒灼魔法（正式服）
local DEVOUR_MAGIC = { 19505, 19731, 19734, 19736, 27276, 27277 }   -- 永恆版地獄獵犬：吞噬魔法各階

local myDispelKey               -- nil ＝ 還沒算過；"" ＝ 不能驅散任何學派；否則 "Curse,Magic" 這種排序過的字串

local function SpellKnown(id, pet)
    local CSB = C_SpellBook
    local bank = pet and Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet or nil
    if pet and not bank then return false end
    if CSB and CSB.IsSpellKnownOrInSpellBook then
        local ok, v = pcall(CSB.IsSpellKnownOrInSpellBook, id, bank)
        if ok and v then return true end
    end
    if CSB and CSB.IsSpellKnown then
        local ok, v = pcall(CSB.IsSpellKnown, id, bank)
        if ok and v then return true end
    end
    return false
end

local function CurrentSpecID()
    local CSI = C_SpecializationInfo
    local idx = (CSI and CSI.GetSpecialization and CSI.GetSpecialization())
        or (GetSpecialization and GetSpecialization())
    if not idx then return nil end
    return (CSI and CSI.GetSpecializationInfo and CSI.GetSpecializationInfo(idx))
        or (GetSpecializationInfo and GetSpecializationInfo(idx))
end

local function NodeActive(configID, nodeID)
    if not (C_Traits and C_Traits.GetNodeInfo) then return false end
    local ok, info = pcall(C_Traits.GetNodeInfo, configID, nodeID)
    return ok and type(info) == "table" and (tonumber(info.activeRank) or 0) > 0
end

local function ComputeDispelKey()
    local set = {}
    local class = ns.playerClass or (UnitClassBase and UnitClassBase("player"))
    if ns.IS_FOREVER then
        for school, ids in pairs(FOREVER_DISPELS[class] or {}) do
            for _, id in ipairs(ids) do
                if SpellKnown(id) then set[school] = true; break end
            end
        end
        if class == "WARLOCK" then
            for _, id in ipairs(DEVOUR_MAGIC) do
                if SpellKnown(id, true) then set.Magic = true; break end
            end
        end
    elseif class == "WARLOCK" then
        if SpellKnown(SINGE_MAGIC, true) then set.Magic = true end
    else
        local nodes = DISPEL_NODES[CurrentSpecID() or 0]
        local configID = nodes and C_ClassTalents and C_ClassTalents.GetActiveConfigID
            and C_ClassTalents.GetActiveConfigID()
        if nodes and configID then
            for school, v in pairs(nodes) do
                if v == true then
                    set[school] = true
                elseif type(v) == "number" then
                    if NodeActive(configID, v) then set[school] = true end
                elseif type(v) == "table" then
                    for _, node in ipairs(v) do
                        if NodeActive(configID, node) then set[school] = true; break end
                    end
                end
            end
        end
    end
    local keys = {}
    for _, school in ipairs(DISPEL_NAMES) do
        if set[school] then keys[#keys + 1] = school end
    end
    return table.concat(keys, ",")
end

-- 簽章與樣式用的那一份。第一次問的時候當場算（登入時天賦可能還沒好，那就是 ""，一秒後的事件會補上）
local function DispelKey()
    if myDispelKey == nil then
        local ok, key = pcall(ComputeDispelKey)
        myDispelKey = ok and key or ""
    end
    return myDispelKey
end

-- 集合真的變了 ⇒ 有重要減益的單位整個重套設定（ns.ApplySettings 自己有戰鬥閘，戰鬥中會排到脫戰）
local dispelTimer
local function RecheckDispel()
    dispelTimer = nil
    local ok, key = pcall(ComputeDispelKey)
    if not ok then return end
    local was = myDispelKey
    myDispelKey = key
    if was == nil or was == key or not (ns.db and ns.db.units and ns.ApplySettings) then return end
    for unitKey, udb in pairs(ns.db.units) do
        local imp = type(udb) == "table" and udb.enabled and type(udb.elements) == "table" and udb.elements.important
        if type(imp) == "table" and imp.enabled ~= false and imp.dispelBadge ~= false then
            ns.ApplySettings(unitKey)
        end
    end
end
local function QueueDispelCheck()
    if dispelTimer then dispelTimer:Cancel() end
    dispelTimer = C_Timer.NewTimer(1, RecheckDispel)
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "TRAIT_CONFIG_UPDATED", "PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED" }) do
    ns.Events.Register(ev, "auras_dispel_" .. ev, QueueDispelCheck)
end
-- 術士換寵物＝換有沒有燒灼魔法（綁 player token，理由同下面的 auras_repoke_up）
ns.Events.Register("UNIT_PET", "auras_dispel_pet", function(unit)
    if unit == "player" then QueueDispelCheck() end
end, "player")
ns.AuraDispelKey = DispelKey        -- /muf debug

-- 「+」的兩張色表（外框黑、本體白；不能驅散的學派全透明）。CreateColor 只能在乾淨的插件路徑上建
-- （initializeFrame 裡建會撞上「被污染時不給存取」的 ColorMixin，見 DurationCurve 上面那段），
-- 所以照學派集合快取、由建容器的那條路先建好。建不出來回 nil ⇒ 不畫「+」
local badgeMapCache = {}
local function DispelBadgeMaps(key)
    local hit = badgeMapCache[key]
    if hit ~= nil then return hit or nil end
    if not CreateColor then badgeMapCache[key] = false; return nil end
    local ok, maps = pcall(function()
        local mine = {}
        for school in key:gmatch("[^,]+") do mine[school] = true end
        local clear, ink, white = CreateColor(1, 1, 1, 0), CreateColor(0, 0, 0, 1), CreateColor(1, 1, 1, 1)
        local inkMap, whiteMap = {}, {}
        for _, school in ipairs(DISPEL_NAMES) do
            inkMap[school] = mine[school] and ink or clear
            whiteMap[school] = mine[school] and white or clear
        end
        return { ink = inkMap, white = whiteMap }
    end)
    badgeMapCache[key] = ok and maps or false
    return ok and maps or nil
end

------------------------------------------------------------
-- 角標（重要減益）：首領「!」與可驅散「+」
--
-- 都是純色貼圖、以實體像素為單位畫（這個尺寸的點陣圖「!」縮放後會糊成一坨）。尺寸以 22 寬的圖示為準、
-- 跟著圖示等比例（不小於最小值）。貼在 TextFrame 的 ARTWORK 層：圖示之上、倒數文字（OVERLAY）之下。
-- px ＝ 一個實體像素的 UI 單位，由建容器的那條路照**單位框自己的**有效縮放算好傳進來（不從按鈕讀任何東西）。
------------------------------------------------------------
local BADGE_FILL = { 1, 0.82, 0 }       -- 「!」：暴雪 NORMAL_FONT_COLOR 那個黃
local BADGE_INK  = { 0, 0, 0 }          -- 1px 黑邊
--               { 基準, 最小 }（實體像素）
local GLYPH = { inset = { 1, 1 }, edge = { 1, 1 }, w = { 2, 2 }, h = { 6, 4 }, gap = { 1, 1 } }
local PLUS  = { inset = { 1, 1 }, edge = { 1, 1 }, arm = { 6, 4 }, thick = { 2, 2 } }

local function BadgeTex(host, sub, r, g, b)
    local t = Media.NoSnap(host:CreateTexture(nil, "ARTWORK", nil, sub))
    t:SetColorTexture(r, g, b, 1)
    return t
end

-- 首領「!」：左上角。只畫在首領職責那一組的按鈕上（那組只裝得到首領／職責減益，不用讀光環）
local function DrawBossBadge(host, anchorTo, iconSize, px)
    local k = ((iconSize or 22) / px) / 22
    local function P(part) return math.max(part[2], math.floor(part[1] * k + 0.5)) * px end
    local inset, edge, w, h, gap = P(GLYPH.inset), P(GLYPH.edge), P(GLYPH.w), P(GLYPH.h), P(GLYPH.gap)
    local barEdge = BadgeTex(host, 1, BADGE_INK[1], BADGE_INK[2], BADGE_INK[3])
    local dotEdge = BadgeTex(host, 1, BADGE_INK[1], BADGE_INK[2], BADGE_INK[3])
    local bar = BadgeTex(host, 2, BADGE_FILL[1], BADGE_FILL[2], BADGE_FILL[3])
    local dot = BadgeTex(host, 2, BADGE_FILL[1], BADGE_FILL[2], BADGE_FILL[3])
    barEdge:SetPoint("TOPLEFT", anchorTo, "TOPLEFT", inset, -inset)
    barEdge:SetSize(w + 2 * edge, h + 2 * edge)
    bar:SetPoint("TOPLEFT", barEdge, "TOPLEFT", edge, -edge)
    bar:SetSize(w, h)
    -- 兩個外框疊在一起：黃條與黃點之間剛好隔 gap 的黑，不是兩層外框
    dotEdge:SetPoint("TOPLEFT", barEdge, "TOPLEFT", 0, -(h + gap))
    dotEdge:SetSize(w + 2 * edge, w + 2 * edge)
    dot:SetPoint("TOPLEFT", dotEdge, "TOPLEFT", edge, -edge)
    dot:SetSize(w, w)
end

-- 可驅散「+」：右上角。四張白貼圖交給引擎依學派上色（色表見 DispelBadgeMaps），引擎自己決定顯不顯示。
-- 貼圖生來是藏的：萬一綁定被拒，不能變成每顆圖示上一個常駐的白「+」
local function DrawDispelBadge(auraButton, host, anchorTo, iconSize, px, maps)
    local E = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    local k = ((iconSize or 22) / px) / 22
    local function Even(part) return math.max(part[2], 2 * math.floor(part[1] * k / 2 + 0.5)) end
    local inset = math.max(PLUS.inset[2], math.floor(PLUS.inset[1] * k + 0.5))
    local edge = math.max(PLUS.edge[2], math.floor(PLUS.edge[1] * k + 0.5))
    local arm, thick = Even(PLUS.arm), Even(PLUS.thick)
    if thick >= arm then arm = thick + 2 end
    local c = (inset + edge + arm / 2) * px
    local function Piece(sub, w, h, map)
        local t = Media.NoSnap(host:CreateTexture(nil, "ARTWORK", nil, sub))
        t:SetColorTexture(1, 1, 1, 1)
        t:Hide()
        t:SetPoint("CENTER", anchorTo, "TOPRIGHT", -c, -c)
        t:SetSize(w * px, h * px)
        pcall(auraButton.AddDispelTypeTexture, auraButton, t, {
            style = E and E.PreserveAsset or nil, showIcon = false,
            showWhenHarmful = true, showWhenHelpful = false, customDispelColorMap = map,
        })
    end
    Piece(3, arm + 2 * edge, thick + 2 * edge, maps.ink)
    Piece(3, thick + 2 * edge, arm + 2 * edge, maps.ink)
    Piece(4, arm, thick, maps.white)
    Piece(4, thick, arm, maps.white)
end

------------------------------------------------------------
-- AuraButton 外觀（三層：外框 → 掃描 → 內縮圖示 → 文字）
-- 只能在 initializeFrame 內呼叫
-- rec ＝ 這顆按鈕所屬那一組的 record（角標看它：首領「!」只在首領職責那組、「+」不畫在減掉可驅散的那組）
------------------------------------------------------------
local BORDER = 1                              -- 實體像素（ns.P.Pixel）；P.Scale(1) 在 1440p 以上是 2px 以上
local TRACK_COLOR = { 0, 0, 0, 1 }            -- swipe 底下的黑色軌道
local SPENT_COLOR = { 0.18, 0.18, 0.18 }      -- 驅散色外框被灰色吃掉
local BUFF_BORDER_COLOR = { 0, 0, 0, 1 }      -- 1px 黑框（增益不靠顏色分類，跟減益的驅散色區隔）

local function InitAuraButton(auraButton, style, sizeW, sizeH, rec)
    sizeH = sizeH or sizeW
    auraButton:SetIgnoringChildrenForBounds(true)
    auraButton:SetSize(sizeW, sizeH)
    -- 滑鼠提示：光環內容是秘密值，插件畫不出提示 —— 開 motion 讓 AuraButton 自己顯示暴雪的光環提示
    -- （AuraButtonTooltip，跟單位提示的 GameTooltip 是兩顆）。跟著一般設定的「顯示單位提示／戰鬥中隱藏」走
    local function ArmTooltip()
        if auraButton.SetHideTooltipInCombat then
            pcall(auraButton.SetHideTooltipInCombat, auraButton, style.tipHideInCombat and true or false)
        end
        if auraButton.SetTooltipAnchorPoint then
            pcall(auraButton.SetTooltipAnchorPoint, auraButton, "ANCHOR_RIGHT")
        end
    end
    if style.noMouse then
        -- 蓋在單位框上的光環（重要減益、減傷、收進框內的增益）：點擊一律不收（補師點框施法要穿過去）。
        -- 移動事件：開著才有光環提示，但圖示會把框的 OnEnter 搶走（高亮、單位提示、mouseover 施法全斷）⇒
        -- 一定要配 SetPropagateMouseMotion 往下傳，兩個一起成立才開。那支戰鬥中對任何框都封鎖
        -- （HasRestrictions，封鎖不是 Lua error、pcall 攔不住）⇒ 戰鬥中建的按鈕不開，維持整顆不收滑鼠
        pcall(auraButton.SetMouseClickEnabled, auraButton, false)
        local hover = false
        if style.tooltips and not InCombatLockdown() and auraButton.SetPropagateMouseMotion then
            hover = pcall(auraButton.SetPropagateMouseMotion, auraButton, true)
        end
        if hover then
            hover = pcall(auraButton.SetMouseMotionEnabled, auraButton, true)
        end
        if hover then
            ArmTooltip()
        else
            pcall(auraButton.EnableMouse, auraButton, false)
            pcall(auraButton.SetMouseMotionEnabled, auraButton, false)
        end
    else
        -- 右鍵取消：交給 AuraButton 內建的 OnClick（暴雪安全端呼叫 CancelAuraByInstanceID）。
        -- 插件只登記「哪個鍵會取消」，碰不到 auraInstanceID（秘密值），也不掛自己的 OnClick。
        -- 沒開的框維持不收點擊，免得光環圖示吃掉底下的點選。
        local cancelOn = false
        if style.cancelClick and auraButton.SetCancelAuraButtons then
            cancelOn = pcall(auraButton.SetCancelAuraButtons, auraButton, "RightButtonUp")
        end
        auraButton:SetMouseClickEnabled(cancelOn)
        if style.tooltips then
            pcall(auraButton.SetMouseMotionEnabled, auraButton, true)
            ArmTooltip()
        else
            pcall(auraButton.SetMouseMotionEnabled, auraButton, false)
        end
    end

    -- 底層外框
    local borderTex = Media.NoSnap(auraButton:CreateTexture(nil, "BACKGROUND"))   -- 外框與圖示關像素貼齊
    borderTex:SetAllPoints(auraButton)
    auraButton.Border = borderTex

    if style.dispelBorder and auraButton.AddDispelTypeTexture then
        -- 驅散色在底框，掃描用灰色由上吃掉（SetSwipeColor 給不了逐光環的驅散色，
        -- 兩層對調繞過限制）
        -- 12.1.5 刪掉了 SetAuraBorder；它在 12.1.0 只是 Clear ＋ AddDispelTypeTexture，
        -- 直接呼叫後者兩版都通。12.1.5 起同一張貼圖 Add 兩次會拋錯 —— 這裡每次都是
        -- 剛建的新貼圖、且只在 initializeFrame 跑一次（樣式改了走簽章重建整顆容器），
        -- 所以不必先 ClearDispelTypeTextures。
        borderTex:SetColorTexture(1, 1, 1, 1)
        auraButton:AddDispelTypeTexture(borderTex, {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle
                and Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset or nil,
            showIcon = false,
            showAlways = true,
        })
    else
        local c = style.borderColor or TRACK_COLOR
        borderTex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    end

    -- 中層：Cooldown 交給暴雪驅動
    local cooldown
    if auraButton.SetDurationCooldown then
        cooldown = CreateFrame("Cooldown", nil, auraButton, "CooldownFrameTemplate")
        cooldown:SetAllPoints(auraButton)
        cooldown:SetSwipeTexture(Media.WHITE8X8)
        if style.dispelBorder then
            cooldown:SetSwipeColor(SPENT_COLOR[1], SPENT_COLOR[2], SPENT_COLOR[3])
            cooldown:SetReverse(true)
        else
            local c = style.swipeColor or style.borderColor or { 1, 1, 1, 1 }
            cooldown:SetSwipeColor(c[1], c[2], c[3])
        end
        cooldown:SetHideCountdownNumbers(true)
        cooldown:SetDrawSwipe(true)
        cooldown:SetDrawEdge(false)
        cooldown:SetDrawBling(false)
        cooldown.noCooldownCount = true
        auraButton.Cooldown = cooldown
        auraButton:SetDurationCooldown(cooldown)
    end

    -- 上層：內縮圖示（露出底下那層當外框；內縮量對齊實體像素，邊寬才會每邊一致）
    -- style.border（重要減益的「邊框寬度」，實體像素）＋ style.px（照單位框自己的縮放算的一個實體像素）
    -- 只有一排式的元件有；增益／減益列照舊 1px、照 UIParent 換算
    local b = style.border and style.px and (style.border * style.px) or ns.P.Pixel(BORDER)
    local iconFrame = CreateFrame("Frame", nil, auraButton)
    iconFrame:SetPoint("TOPLEFT", auraButton, "TOPLEFT", b, -b)
    iconFrame:SetPoint("BOTTOMRIGHT", auraButton, "BOTTOMRIGHT", -b, b)
    if cooldown then
        iconFrame:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    end
    auraButton.IconFrame = iconFrame

    local textFrame = CreateFrame("Frame", nil, auraButton)
    textFrame:SetAllPoints(auraButton)
    textFrame:SetFrameLevel(iconFrame:GetFrameLevel() + 1)
    auraButton.TextFrame = textFrame

    local icon = Media.NoSnap(iconFrame:CreateTexture(nil, "ARTWORK"))
    icon:SetAllPoints(iconFrame)
    icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    auraButton.Icon = icon
    auraButton:SetIcon(icon)

    -- 倒數文字
    if style.showDuration then
        local duration = textFrame:CreateFontString(nil, "OVERLAY")
        local fsize = style.durationFontSize or math.max(8, math.floor(sizeH * 0.55))
        duration:SetFont(Media.Font(ns.db.global.font), fsize, "OUTLINE")
        duration:SetTextColor(1, 1, 1)
        duration:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
        auraButton.Duration = duration
        if auraButton.SetDurationText then
            local formatter = DurationFormatter(style.timeFormat)
            local prop = Enum and Enum.DurationTextBindingProperty
                and Enum.DurationTextBindingProperty.RemainingDuration
            -- 曲線只查快取（建容器時 WarmDurationCurves 預熱過）。上色那條建不出來 ⇒ 退回白字＋顯示門檻那條
            local curve = prop and DurationCurve(style.durationPoints)
            local fallback = prop and DurationCurve(style.durationFallbackPoints)
            if curve == fallback then fallback = nil end      -- 同一條（沒開上色）就不必再試一次
            if not curve then curve, fallback = fallback, nil end
            local function Options(c)
                local o = formatter and { textFormatter = formatter } or {}
                if c then o.textColor = { curve = c, property = prop } end
                return next(o) and o or nil
            end
            -- ⚠ 備援也要包 pcall。這裡是 initializeFrame，整段跑在暴雪
            -- Blizzard_AuraContainerFrameProviders 的 CreateFrame 裡面（樣式只能在
            -- 這裡做，之後 AuraButton 就 forbidden 了），所以執行流程一定是被我們
            -- 污染的 —— 而 SetDurationText 內部會走到 CreateColor()，12.1 的
            -- ColorMixin 是「被污染時不給存取」的表：
            --
            --   Blizzard_SharedXMLBase/Color.lua:10: attempted to index a table that
            --   cannot be accessed while tainted (execution tainted by 'MiliUI_UnitFrames')
            --
            -- 主要路徑本來就有 pcall，備援卻是裸的 ⇒ 它一炸就把整個 InitAuraButton
            -- 從中間截斷，後面的層數文字完全沒建（錯誤 locals 裡沒有 Count 就是指紋）。
            -- 備援的意義是「主要的壞了還能撐住」，它自己不設防等於白做。
            -- 兩條都失敗就是沒有倒數文字 —— 難看，但至少按鈕是完整的。
            -- 三級退回：上色曲線 → 白字曲線（只有顯示門檻）→ 不帶任何選項。倒數本身絕不能因為顏色而整個消失
            if not pcall(auraButton.SetDurationText, auraButton, duration, Options(curve))
                    and not (fallback and pcall(auraButton.SetDurationText, auraButton, duration, Options(fallback))) then
                pcall(auraButton.SetDurationText, auraButton, duration)
            end
        end
    end

    -- 層數（絕不傳 formatter —— 暴雪會在 Lua 對秘密層數跑 FormatNumber 炸掉整個容器）
    if style.showStack then
        local stack = textFrame:CreateFontString(nil, "OVERLAY")
        stack:SetFont(Media.Font(ns.db.global.font), style.stackFontSize or 10, "OUTLINE")
        stack:SetTextColor(1, 1, 1)
        -- 位置可調。錨點是「文字的哪一角貼到按鈕的同一角」，所以偏移的正負方向
        -- 會隨錨點改變（TOPLEFT 要往右下推 = x 正、y 負；BOTTOMRIGHT 反之）。
        -- 備援值要跟 DB 預設一致，否則哪天真的漏了鍵，會安靜地退回舊版面
        local a = style.stackAnchor or "TOP"
        stack:SetPoint(a, auraButton, a, style.stackX or 0, style.stackY or 4)
        auraButton.Count = stack
        if auraButton.SetApplicationCount then
            auraButton:SetApplicationCount(stack)
        end
    end

    -- 角標（重要減益）。各自隔離：角標畫壞的代價是「少一個記號」，不是後面整顆按鈕沒建完
    if style.px and style.px > 0 then
        if rec and rec.badge then
            pcall(DrawBossBadge, textFrame, auraButton, sizeH, style.px)
        end
        if style.dispelMaps and not (rec and rec.noDispelBadge) and auraButton.AddDispelTypeTexture then
            pcall(DrawDispelBadge, auraButton, textFrame, auraButton, sizeH, style.px, style.dispelMaps)
        end
    end
end

------------------------------------------------------------
-- growth 字串 → flow layout 方向
------------------------------------------------------------
local GROWTH = {
    LRTB = { vertical = false, growLeft = false, growUp = false },
    LRBT = { vertical = false, growLeft = false, growUp = true },
    RLTB = { vertical = false, growLeft = true,  growUp = false },
    RLBT = { vertical = false, growLeft = true,  growUp = true },
    TBLR = { vertical = true,  growLeft = false, growUp = false },
    TBRL = { vertical = true,  growLeft = true,  growUp = false },
    BTLR = { vertical = true,  growLeft = false, growUp = true },
    BTRL = { vertical = true,  growLeft = true,  growUp = true },
}

-- ⚠ 每個 setter 各自 pcall：Axis／GrowthDirection 內部會驗列舉值，共用一個 pcall 的話一支出錯，
-- 後面的（錨點、換行預算）全部靜默沒套上
-- spec.lineBudget（像素）有給就用它當換行預算（一排式的元件，AuraRecords.LineBudget）；
-- 沒給照舊「每排顆數 ×（尺寸＋間距）」
local function ApplyFlowLayout(container, spec)
    if container.SetFlowLayoutAnchorPoint then
        local vertical = spec.growUp and "BOTTOM" or "TOP"
        local horizontal = spec.growLeft and "RIGHT" or "LEFT"
        pcall(container.SetFlowLayoutAnchorPoint, container, vertical .. horizontal)
    end
    if container.SetFlowLayoutAxis and AnchorUtil and AnchorUtil.FlowLayoutAxis then
        pcall(container.SetFlowLayoutAxis, container, spec.vertical
            and AnchorUtil.FlowLayoutAxis.Vertical
            or AnchorUtil.FlowLayoutAxis.Horizontal)
    end
    if container.SetFlowLayoutGrowthDirection and AnchorUtil and AnchorUtil.FlowDirection then
        local dir = AnchorUtil.FlowDirection
        pcall(container.SetFlowLayoutGrowthDirection, container,
            spec.growLeft and dir.Left or dir.Right,
            spec.growUp and dir.Up or dir.Down)
    end
    if container.SetFlowLayoutMaximumLineSize then
        local budget = spec.lineBudget
        if not budget and spec.perLine then budget = spec.perLine * (spec.size + spec.spacing) end
        if budget then pcall(container.SetFlowLayoutMaximumLineSize, container, budget) end
    end
end

------------------------------------------------------------
-- 容器生命週期
------------------------------------------------------------
-- ⚠ x / y **刻意不在簽章裡**：位置是用 container:SetPoint 套的，可以就地重下。
-- 簽章不符就得重建整顆容器，而暴雪的 frame 刪不掉（舊的只是被 Hide、永久留著）——
-- 把位置放進來等於「挪一格就永久多一顆容器 ＋ maxCount 顆 AuraButton」。
-- 其餘欄位是在 AddAuraGroup / initializeFrame 當下烘死的，沒有 setter，只能重建。
-- 黑名單／白名單的指紋。
-- ⚠ 一定要排序：pairs 的順序不保證，同一份名單每次算出來的字串可能不同
-- ⇒ 每次套設定都白重建一顆容器（而重建的舊容器刪不掉，只是被藏起來）。
local blScratch = {}
local function ListKey(list)
    local ex = IDSet(list)
    if not ex then return "" end
    wipe(blScratch)
    for id in pairs(ex) do blScratch[#blScratch + 1] = id end
    table.sort(blScratch)
    return table.concat(blScratch, ",")
end

-- records（Core/AuraRecords.lua）與 style（BuildStyle）都在 AddAuraGroup／initializeFrame 當下烘死：
--   records  每組的 key／filter／candidateFilters（排序後序列化）／預算／角標 ⇒ AuraRecords.RecordsKey
--   style    滑鼠全關、邊框寬、可驅散「+」的學派集合（換專精／天賦變了就要重建，見 DispelKey）
-- 一排式元件的設定鍵（num、centerOn 以外）也全部列進來；centerOn 跟 x／y 一樣只動錨點，不進簽章
local function BuildSignature(edb, records, style)
    return table.concat({
        AR.RecordsKey(records), tostring(edb.num), tostring(edb.border), tostring(edb.level),
        tostring(style.noMouse), tostring(style.tooltips), tostring(style.tipHideInCombat),
        tostring(style.dispelKey), tostring(style.px),
        tostring(edb.w), tostring(edb.h),
        tostring(edb.maxCount), tostring(edb.perRow), tostring(edb.growth),
        tostring(edb.spacing), tostring(edb.showStack), tostring(edb.stackSize),
        tostring(edb.durationText), tostring(edb.durationThreshold),
        -- 倒數的顏色曲線在 initializeFrame 裡綁定，同樣只能整顆重建（顏色表排序後序列化）
        tostring(edb.durationColor), AR.Serialize(edb.durationColors),
        -- ⚠ 層數的位置也要在簽章裡：它是在 initializeFrame 裡 SetPoint 的，
        -- 之後整棵子樹就碰不得了 ⇒ 只能整顆容器重建。漏了這三個鍵的症狀是
        -- 「改了層數位置沒反應，動別的設定才一起生效」（跟 filterMode 同一個坑）
        tostring(edb.stackAnchor), tostring(edb.stackX), tostring(edb.stackY),
        -- ⚠ filterMode 一定要在簽章裡：filter 字串在 AddAuraGroup 宣告時就固定、
        -- 沒有 setter，只能換整顆容器。漏了這個鍵的症狀是「改了下拉沒反應，
        -- 動別的設定才一起生效」。
        tostring(edb.onlyMine), tostring(edb.filterMode), tostring(ns.db.global.font),
        -- 倒數的時間格式（全域）：formatter 在 initializeFrame 裡綁定，同樣只能整顆重建
        TimeFormatOf(ns.db.global.auraTimeFormat),
        -- 黑名單走 candidateFilters，同樣是宣告時就固定、沒有 setter（見 filterMode）
        ListKey(edb.blacklist), ListKey(edb.whitelist),
        -- 右鍵取消也是在 initializeFrame 裡登記的
        tostring(edb.rightClickCancel),
    }, "|")
end

------------------------------------------------------------
-- 換人重掃
--
-- 動態 token（target / focus / bossN / partyN）在框架保持顯示的情況下換人，容器不會自己重解析。
-- ⚠ 從插件端呼叫 `UpdateAllAuras` **只設得到髒旗標，推不動私有端的處理器**
-- （實測結論）——真正跨得過分界的是 Hide/Show：
-- intrinsic 的 OnShow 跑在安全端，會從那裡重掃一次。
-- 戰鬥中不彈（受保護的 intrinsic 擋 Hide），先設髒旗標記下來，脫戰再補彈一次。
------------------------------------------------------------
local pendingBounce = {}
local pendingHide = {}

local function HideShow(c) c:Hide(); c:Show() end

local function Kick(c)
    pcall(HideShow, c)      -- 現成函式：Kick 落在每次換目標上，別在這裡現配 closure
    if c.SetEnabled then pcall(c.SetEnabled, c, true) end
end

-- tag 由呼叫端在建容器時算一次存起來（見 entry.tag），這裡不再現串字串——
-- Bounce 落在每次換目標上，只為了 /muf debug 的一行紀錄而每次組字串不划算。
-- how 也一律用常數，不做串接。
local function Bounce(c, tag)
    if not c then return end
    pendingHide[c] = nil    -- 要彈就不會是要收，兩張延後表不能同時記著同一個容器
    local how
    if InCombatLockdown() then
        pendingBounce[c] = true
        local dirty = c.UpdateAllAuras and pcall(c.UpdateAllAuras, c) or false
        how = dirty and "combat/dirty" or "combat/nodirty"
    else
        pendingBounce[c] = nil
        Kick(c)
        how = "bounce"
    end
    if tag then
        ns.auraPokeLog = ns.auraPokeLog or {}
        ns.auraPokeLog[tag] = how
    end
end

------------------------------------------------------------
-- 「這個元件現在該不該在畫面上」的唯一真相
--
-- ⚠ 容器有好幾條 Show 的路（換目標、進出載具、框重新顯示、脫戰補彈）**全部繞過
-- ns.Refresh 的 enabled 閘門** —— 那些是直接掛的事件與 script handler。少一道判斷，
-- 取消勾選之後只要任何一條路跑過一次，Bounce 的 Show() 就把容器放回來，
-- 而且從此每次都復活 ⇒ 這個元件再也關不掉。所以每一條路都要過這裡。
------------------------------------------------------------
local function IsEnabled(uf, elementName)
    local edb = uf.db and uf.db.elements and uf.db.elements[elementName]
    return edb ~= nil and edb.enabled ~= false
end

-- 收掉容器。
-- ⚠ 戰鬥中不能對 intrinsic 下 Hide：會被判成「Blizzard UI 專屬動作」跳封鎖視窗，
-- 而且那不是 Lua error、pcall 攔不住。所以跟 Bounce 一樣先記下來、脫戰再收。
-- 順手清掉 pendingBounce 是必要的——不清的話脫戰時的補彈會把剛關掉的容器又放回來。
local function Quiet(c)
    if not c then return end
    pendingBounce[c] = nil
    if InCombatLockdown() then
        pendingHide[c] = true
    else
        pendingHide[c] = nil
        pcall(c.Hide, c)
    end
end

ns.Events.Register("PLAYER_REGEN_ENABLED", "auras_bounce_replay", function()
    -- 先收後彈：兩張表互斥（見 Bounce / Quiet），順序只是保險
    for c in pairs(pendingHide) do
        pendingHide[c] = nil
        pcall(c.Hide, c)
    end
    for c in pairs(pendingBounce) do
        pendingBounce[c] = nil
        Kick(c)
    end
end)

------------------------------------------------------------
-- 換人重掃：哪個事件換掉了哪幾個框
--
-- 動態 token 的框保持顯示時換人，容器不會自己重掃（見 Bounce 上面的說明），
-- 所以要直接掛事件主動彈。「事件 → 受影響的框」這張對照只寫這一份：
-- 光環列（下面 MakeElement）與驅散類型高亮（Elements/DispelHighlight.lua）都掛
-- 在這裡，加新的單位框只要改一處。
------------------------------------------------------------
local repokers = {}

local function RepokeFrame(uf)
    if not uf then return end
    for i = 1, #repokers do repokers[i](uf) end
end

-- 直接掛事件，不只靠 identity 桶派發（框架剛顯示那一瞬間 IsVisible 可能還是 false，
-- 派發會被閘門擋掉，光環就停在上一個單位）
ns.Events.Register("PLAYER_TARGET_CHANGED", "auras_repoke_t", function()
    RepokeFrame(ns.frames.target)
    -- 隊伍裡自己那格的目標條（畫 target，見 Core/Init.lua 的 ns.SELF_TOKEN；沒生出來是 nil）
    RepokeFrame(ns.frames.partyplayertarget)
    RepokeFrame(ns.frames.targettarget)
    RepokeFrame(ns.frames.targettargettarget)
end)
ns.Events.Register("PLAYER_FOCUS_CHANGED", "auras_repoke_f", function()
    RepokeFrame(ns.frames.focus)
    RepokeFrame(ns.frames.focustarget)
end)
ns.Events.Register("UNIT_TARGET", "auras_repoke_ut", function(unit)
    if unit == "target" then
        RepokeFrame(ns.frames.targettarget)
        -- 目標換目標，目標的目標的目標也跟著換人（反方向沒有事件，見 Core/Events.lua）
        RepokeFrame(ns.frames.targettargettarget)
    elseif unit == "focus" then
        RepokeFrame(ns.frames.focustarget)
    elseif unit == "pet" then
        RepokeFrame(ns.frames.pettarget)
    elseif unit and (unit:match("^boss%d$") or unit:match("^party%d$")) then
        -- 隊友換目標：隊伍的目標框保持顯示、換了一個單位。不重戳的話光環容器（含驅散類型
        -- 邊框）停在上一個目標的結果 —— 症狀是邊框顏色亂上（實際回報）。
        -- 隊友的 UNIT_TARGET 只在隊伍的目標框生出來時才註冊（Core/Events.lua 的 WatchPartyTargets）
        RepokeFrame(ns.frames[unit .. "target"])
    end
end)
-- 換寵物＝ "pettarget" 換人，但 UNIT_TARGET 不會發（那隻寵物沒換目標）。
-- 只看自己的寵物 ⇒ 綁 "player" token（Core/Interrupt.lua 也是這樣綁）。不綁 token 的話結果看載入順序：
-- 排在 Interrupt 後面＝全域註冊被擋掉、只剩 player（剛好是要的，但 /muf debug 會記一條警告）；
-- 排在前面＝上全域，player 的 UNIT_PET 從全域與 unit 範圍各送一次
ns.Events.Register("UNIT_PET", "auras_repoke_up", function(unit)
    if unit == "player" then RepokeFrame(ns.frames.pettarget) end
end, "player")
ns.Events.Register("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "auras_repoke_b", function()
    for i = 1, 5 do
        RepokeFrame(ns.frames["boss" .. i])
        RepokeFrame(ns.frames["boss" .. i .. "target"])
    end
end)
-- 隊友遞補（partyN 換了一個人、框保持顯示）。「誰換了」由 Core/Events.lua 的
-- RefreshPartyMembers 比 GUID 判斷，這裡只接它的通知 ⇒ 不另外掛 GROUP_ROSTER_UPDATE，
-- 隊伍框沒啟用時這個回呼永遠不會被叫到。
ns.RegisterCallback("PartyUnitChanged", "auras_repoke_p", function(uf)
    RepokeFrame(uf)
    -- 那一格換了人，「他的目標」當然也換了（這種換法沒有 UNIT_TARGET）
    local unit = uf and (uf.baseUnit or uf.unit)
    if unit then RepokeFrame(ns.frames[unit .. "target"]) end
end)

-- 給同樣用 AuraContainer 的其他模組（Elements/DispelHighlight.lua）。
-- 戰鬥閘與延後重播只有這一套，別在別處另寫一份 Hide/Show。
ns.AuraKit = {
    Detect = Detect,
    Bounce = Bounce,
    Quiet  = Quiet,
    AddRepoker = function(fn) repokers[#repokers + 1] = fn end,
}

-- 容器定位：錨點角依生長方向（往上長要用 BOTTOM 邊釘原點）。
-- 建立時與「簽章相符但位置變了」時共用同一支，兩邊算法不會走鐘。
-- 一排式往右長的元件（重要減益）有「以幾顆為準置中」（centerOn）：x 是前 n 顆的中點，左緣往左推
-- AuraRecords.CenterShift。⚠ 這不是真的置中：12.1 讀不到現在實際配到幾顆，引擎也不提供置中
-- （錨點給 CENTER 會被接受，但實際是第一顆對準那個點、其餘往右長，見 wow-121-aura-containers）。
local function AnchorContainer(container, uf, edb, spec)
    local g = GROWTH[edb.growth or "LRTB"] or GROWTH.LRTB
    local point = (g.growUp and "BOTTOM" or "TOP") .. (g.growLeft and "RIGHT" or "LEFT")
    local x = edb.x or 0
    if spec and spec.center and not g.growLeft and not g.vertical then x = x - AR.CenterShift(edb) end
    pcall(container.ClearAllPoints, container)
    pcall(container.SetPoint, container, point, uf, "TOPLEFT", x, edb.y or 0)
end

------------------------------------------------------------
-- 身分閘（重要減益）
--
-- 引擎解析不了的單位（離線、不在你的世界裡——別的位面／分流、開放世界離太遠）會把整份 candidateFilters
-- 一起丟掉。重要減益的每一組都靠它（首領職責／重要兩組的旗標、下面幾組「減掉上面已認領的」false 旗標），
-- 丟掉之後五組各自退成近乎裸 HARMFUL ⇒ 同一個減益在這一排畫好幾次（成熟團隊框實際回報過的指紋）。
-- 所以那種單位的這一排先藏起來：明確的、非秘密的「離線」或「看不見」才藏；拿不準（秘密值、pcall 失敗）一律照顯示。
-- 回來的那一刻引擎不會自己重掃（光環沒變），要主動彈一次（Bounce，戰鬥中延到脫戰）。
-- ⚠ 藏的是我們自己包在容器外面的那一層（alpha），不是容器：戰鬥中對 intrinsic 或它的父層下 Hide 會跳封鎖。
-- 訊號：換人（unitchanged）、UNIT_CONNECTION（death 桶）、UNIT_FLAGS／UNIT_FACTION（reaction 桶，換位面常伴隨）。
-- 開放世界走遠了沒有事件，要等下一個上面的事件才藏得起來；這個缺口刻意不補（不為它掛輪詢）。
------------------------------------------------------------
local function IsSecretValue(v) return issecretvalue ~= nil and issecretvalue(v) end

local function GateHidden(unit)
    if type(unit) ~= "string" or unit == "player" then return false end
    local okE, exists = pcall(UnitExists, unit)
    if not okE or IsSecretValue(exists) or not exists then return false end
    local okC, conn = pcall(UnitIsConnected, unit)
    if okC and not IsSecretValue(conn) and conn == false then return true end
    local okV, vis = pcall(UnitIsVisible, unit)
    if okV and not IsSecretValue(vis) and vis == false then return true end
    return false
end

local function GateFrame(uf, name, holder)
    uf.auraGates = uf.auraGates or {}
    local g = uf.auraGates[name]
    if not g then
        g = CreateFrame("Frame", nil, holder)
        g:SetAllPoints(holder)
        g:SetFrameLevel(holder:GetFrameLevel())
        uf.auraGates[name] = g
    end
    return g
end

local function ApplyGate(uf, name)
    local entry = uf.auraContainers and uf.auraContainers[name]
    local g = uf.auraGates and uf.auraGates[name]
    if not (entry and g) then return end
    -- gateNeeded == false：這一排送的是裸 filter（增益列選「全部」又沒勾只看自己的、沒有名單），引擎丟不丟都一樣 ⇒ 不藏
    local hide = entry.gateNeeded ~= false and GateHidden(uf.unit)
    local was = entry.gateHidden
    entry.gateHidden = hide
    g:SetAlpha(hide and 0 or 1)
    -- 藏著的那段時間引擎解析的是丟掉 candidateFilters 的結果；回來時重掃一次
    if was and not hide and IsEnabled(uf, name) then Bounce(entry.container, entry.tag) end
end

-- 開放世界走遠／走回來沒有事件：距離輪詢（Core/UnitFrame.lua 的 rangeFn，有開超出距離淡出的框才有）每一輪順手問一次。
-- 只在「藏不藏」變了才動手；平常就是三個便宜的 C 呼叫
function ns.AuraGateRefresh(uf)
    local gates = uf.auraGates
    if not gates then return end
    local hide = GateHidden(uf.unit)
    if hide == uf.auraGateSeen then return end
    uf.auraGateSeen = hide
    for name in pairs(gates) do ApplyGate(uf, name) end
end

------------------------------------------------------------
-- 戰後補彈（一排式元件）
--
-- 光環秘密的那段時間（整場戰鬥／首領戰／傳奇鑰石），引擎只在光環「有變動」時重新解析；那段時間掉的光環
-- 偶爾會留一顆圖示到戰後，之後又沒有變動可以修正它（成熟團隊框的實際回報：戰後中央一排卡著一顆控場）。
-- 脫戰一秒後把看得見的重要減益／減傷彈一次（看不見的會在重新顯示時自己重掃）。只有這次戰鬥裡光環
-- 曾經是秘密的才做：一般小怪戰光環不秘密，引擎每次變動都重掃，彈了是白做。
------------------------------------------------------------
local sawSecretAuras = false
local function NoteSecret()
    local fn = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if not fn then return end
    local ok, v = pcall(fn)
    if ok and v == true then sawSecretAuras = true end
end
ns.Events.Register("PLAYER_REGEN_DISABLED", "auras_row_secret", NoteSecret)
ns.Events.Register("ENCOUNTER_START", "auras_row_secret_enc", NoteSecret)

-- 戰鬥中要建的一排式容器（戰鬥中不建容器），脫戰補建：[uf] = { [元件名] = Build }
local pendingRowBuild = {}

local function SettleRows()
    if InCombatLockdown() then return end
    for _, uf in pairs(ns.frames or {}) do
        local list = uf.auraContainers
        if list then
            for name, e in pairs(list) do
                if ns.AURA_ROW[name] and IsEnabled(uf, name) and not e.gateHidden
                        and e.container:IsVisible() then
                    Kick(e.container)
                end
            end
        end
    end
end

ns.Events.Register("PLAYER_REGEN_ENABLED", "auras_row_regen", function()
    -- 先補建戰鬥中被擋下的（用當下的設定；那段時間設定可能又改過）
    for uf, names in pairs(pendingRowBuild) do
        pendingRowBuild[uf] = nil
        for name, build in pairs(names) do
            local edb = uf.db and uf.db.elements and uf.db.elements[name]
            if edb and edb.enabled ~= false then xpcall(build, ns.ReportError, uf, edb) end
        end
    end
    NoteSecret()
    if not sawSecretAuras then return end
    sawSecretAuras = false
    C_Timer.After(1, SettleRows)
end)

------------------------------------------------------------
-- 建容器
------------------------------------------------------------
local function CreateContainer(uf, spec, edb, records, style)
    -- 容器掛中介 holder（不直接依附會被 Hide 的東西；也墊高層級蓋過血條）
    local holder = uf.auraHost
    if not holder then
        holder = CreateFrame("Frame", nil, uf)
        holder:SetAllPoints(uf)
        holder:SetFrameLevel(12)
        uf.auraHost = holder
    end
    -- 有身分閘的元件多包一層我們自己的 frame（閘用它的 alpha，見 ApplyGate）
    local parent = spec.gated and GateFrame(uf, spec.name, holder) or holder

    local w, h, sp = edb.w or 20, edb.h or 20, edb.spacing or 0
    local g = GROWTH[edb.growth or "LRTB"] or GROWTH.LRTB
    local flow = {
        vertical = g.vertical, growLeft = g.growLeft, growUp = g.growUp,
        size = g.vertical and h or w,
        spacing = sp,
        perLine = edb.perRow or 8,
    }
    -- 一排式：num 顆剛好一排（多半顆的餘裕），多出來的換到下一排
    local num = spec.row and (edb.num or 3) or (edb.maxCount or 16)
    if spec.row then flow.lineBudget = AR.LineBudget(num, flow.size, sp) end

    local container = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    container:SetSize(1, 1)
    container:SetFrameLevel(holder:GetFrameLevel() + 1)
    -- 一排式元件可以指定層級（edb.level；nil ＝ 照舊 13）：團隊風格的重要減益要蓋在名字上面（文字層在 31 起）。
    -- 按鈕與它的子層都是相對容器往上疊的，所以只動容器這一層；進簽章（按鈕的層級在建立時就定了）
    if spec.row and tonumber(edb.level) then container:SetFrameLevel(tonumber(edb.level)) end
    AnchorContainer(container, uf, edb, spec)
    -- 建立順序：SetUnit 在 AddAuraGroup 之前、SetEnabled 最後。這是在這台機器上實跑過的。
    -- （別處看到的「unit last」順序是配合分階段建構器的，照搬到這裡會壞。）
    container:SetUnit(uf.unit)
    ApplyFlowLayout(container, flow)

    -- ⚠ 曲線一定要在這裡先建好。initializeFrame 裡呼叫 CreateColor 會撞上
    -- 「被污染時不給存取」的 ColorMixin —— 見 DurationCurve 上面那段。
    WarmDurationCurves(style)

    -- 逐組宣告。某一組被拒（AddAuraGroup 拋錯）⇒ 記下來、跳過，其餘照加：一組做不到不能把整排拖下水。
    -- 預算照「成功加入的」算（AuraRecords.GroupBudget）：最上面那組被拒的話，下一組接手整份 num
    local added, flexAdded = 0, 0
    for _, rec in ipairs(records) do
        local layout = {
            elementWidth = w,
            elementHeight = h,
            elementSpacing = sp,
            lineSpacing = sp,
        }
        -- 多組時組與組之間不要另外留縫（不給的話引擎用它自己的預設）
        if spec.row then layout.groupSpacing = 0 end
        local ok, err = pcall(container.AddAuraGroup, container, rec.key, rec.filter, {
            -- flexAdded ＋ 1 ＝ 這一組在已成功加入的彈性組裡排第幾（寫死份量的組不看這個數）
            maxFrameCount = AR.GroupBudget(num, rec, flexAdded + 1, #records),
            -- 有些篩選概念沒有對應的 filter token，只能走這裡（引擎端求值，不必讀秘密值）。
            -- nil 就是不過濾，所以模式是 "all" 時直接傳 nil 沒問題。
            candidateFilters = rec.cand,
            layout = layout,
            initializeFrame = function(auraButton)
                -- ⚠ 整段要隔離。這個 callback 跑在暴雪 Blizzard_AuraContainerFrameProviders
                -- 的 CreateFrame → CreateFrameBatch 裡面，錯誤逃出去會把**整批** frame 的
                -- 建立一起打斷，不是只有這一顆按鈕。而 12.1 一直在追加「被污染時不給存取」
                -- 的表（ColorMixin 就是一張），初始化裡每個裸的暴雪 API 呼叫都是一顆地雷 ——
                -- InitAuraButton 裡的 AddDispelTypeTexture / SetDurationCooldown / SetIcon /
                -- SetApplicationCount 都還是裸的。
                -- 這道閘的代價是「那顆按鈕外觀不完整」，比「整批光環不出來」便宜太多。
                xpcall(InitAuraButton, ns.ReportError, auraButton, style, w, h, rec)
            end,
        })
        if ok then
            added = added + 1
            if not rec.budget then flexAdded = flexAdded + 1 end
        else
            ns.auraGroupErrors = ns.auraGroupErrors or {}
            ns.auraGroupErrors[(uf.unit or "?") .. "/" .. spec.name .. "/" .. tostring(rec.key)] = tostring(err)
        end
    end
    if added == 0 then
        -- 一組都沒加進去：這顆容器什麼都不會顯示，收起來（刪不掉）、不登記
        pcall(container.Hide, container)
        return nil, "no aura group accepted"
    end

    -- ⚠ 絕對不要對 container 掛 script handler：AuraContainer 是 forbidden intrinsic，
    -- `HookScript` 直接丟「cannot replace a forbidden script handler」，而這裡包在 pcall
    -- 裡 ⇒ 整個容器建立失敗、外面看起來只是「光環沒出來」。重新可見時要重下 SetEnabled，
    -- 改掛在 holder（我們自己建的普通 Frame）上。
    if container.SetEnabled then
        pcall(container.SetEnabled, container, true)
    end
    if not holder.__kickHooked then
        holder.__kickHooked = true
        local function OnHolderShow()
            -- 容器建立時框架若還沒可見，SetEnabled 註冊不到光環事件，
            -- 之後就永遠空白 → 真的顯示出來時補踢一次。
            -- ⚠ 一定要走 Bounce 不能直接 Kick：這個 OnShow 是 RegisterUnitWatch 從
            -- **安全端**觸發的，戰鬥中換目標就會在戰鬥中跑到這裡；對 intrinsic 下 Hide()
            -- 會被判成「Blizzard UI 專屬動作」跳封鎖視窗（而且 pcall 攔不住，那不是
            -- Lua error）。Bounce 有戰鬥閘，會改成設髒旗標、脫戰再補彈。
            -- ⚠ 這個 OnShow 落在**每次換目標**上：既不現配空表，也不現串字串。
            -- e.tag 在建容器時就算好了（見 Bounce 上面的說明），直接用。
            if uf.auraContainers then
                -- 表的 key 就是元件名，直接拿來問 DB。這條路是「框重新顯示」
                -- （顯示條件重算、關預覽、/reload），關掉的元件不能跟著被放回來。
                for name, e in pairs(uf.auraContainers) do
                    if IsEnabled(uf, name) then
                        Bounce(e.container, e.tag)
                    else
                        Quiet(e.container)
                    end
                end
            end
        end
        -- 掛勾裡只記帳：OnShow 是從安全端來的，工作丟到下一幀（ns.Defer）
        holder:HookScript("OnShow", function() ns.Defer(OnHolderShow) end)
    end
    return container
end

-- 外觀規格：initializeFrame 裡要用的東西全部在這裡（乾淨的插件路徑）先算好，回呼裡只查表
local function BuildStyle(spec, edb, uf)
    local s
    if spec.kind == "debuff" then
        s = {
            dispelBorder = true,
            showDuration = edb.durationText and true or false,
            showStack = edb.showStack and true or false,
            stackFontSize = edb.stackSize or 10,
            stackAnchor = edb.stackAnchor, stackX = edb.stackX, stackY = edb.stackY,
            timeFormat = TimeFormatOf(ns.db.global.auraTimeFormat),
        }
    else
        s = {
            borderColor = BUFF_BORDER_COLOR,
            -- 只有玩家框與目標框的預設值有這個鍵。目標框開著也無妨：取消的是按鈕當下
            -- 綁的單位，目標是別人時暴雪端自己拒絕，插件不用（也不能）逐次判斷
            cancelClick = edb.rightClickCancel and true or false,
            showDuration = edb.durationText and true or false,
            showStack = edb.showStack and true or false,
            stackFontSize = edb.stackSize or 10,
            stackAnchor = edb.stackAnchor, stackX = edb.stackX, stackY = edb.stackY,
            timeFormat = TimeFormatOf(ns.db.global.auraTimeFormat),
        }
    end
    -- 倒數的顏色曲線（點列表，Core/AuraRecords.lua）：上色那條，與建不出來時退回的白字那條（只有顯示門檻，
    -- 就是加上色以前的那條）。兩者都可能是 nil（沒上色也沒門檻 ⇒ 白字常駐、不綁顏色）
    if s.showDuration then
        s.durationPoints = AR.DurationColorPoints(edb)
        s.durationFallbackPoints = AR.DurationColorPoints({ durationThreshold = edb.durationThreshold })
    end
    -- 光環提示跟一般設定的單位提示同一組開關（設定頁那行說明寫的就是這個）；烘在按鈕裡 ⇒ 進簽章
    local g = ns.db and ns.db.global
    s.tooltips = not (g and g.showTooltip == false)
    s.tipHideInCombat = g and g.tooltipHideInCombat and true or false
    -- 蓋在框上的一排（重要減益、減傷）不收點擊、滑鼠移動往下傳給框（提示照開，見 InitAuraButton）；
    -- 增益／減益列由 noMouse 鍵決定（預設 nil ＝ 照舊）
    if spec.row or edb.noMouse == true then s.noMouse = true end
    if spec.row then
        -- 一個實體像素（照單位框自己的有效縮放：框可以有自己的縮放，見 wow-1px-border-rules 成因 ②）
        s.px = ns.P.Pixel(1, uf)
        s.border = math.max(1, math.min(3, math.floor(tonumber(edb.border) or 1)))
    end
    -- 可驅散「+」（只有重要減益有這個鍵）：學派集合是空的（這個專精什麼都不能驅散）就不畫
    if spec.name == "important" and edb.dispelBadge ~= false then
        local key = DispelKey()
        if key ~= "" then
            s.dispelMaps = DispelBadgeMaps(key)
            if s.dispelMaps then s.dispelKey = key end
        end
    end
    return s
end

local function MakeElement(spec)
    local elementName = spec.name

    local function Build(uf, edb)
        if not Detect().auraContainer then return end
        if uf.isPreview then return end     -- 預覽用靜態假圖示（Preview 模組）

        uf.auraContainers = uf.auraContainers or {}
        local entry = uf.auraContainers[elementName]
        local records = spec.records(edb, uf)
        local style = BuildStyle(spec, edb, uf)
        local signature = BuildSignature(edb, records, style)

        if entry and entry.signature == signature then
            -- 位置不在簽章裡，就地重下（見 BuildSignature 上面的說明）。
            -- ApplySettings 本身有戰鬥閘，所以這裡不會在戰鬥中對 intrinsic 動手。
            AnchorContainer(entry.container, uf, edb, spec)
            entry.container:Show()
            if spec.gated then ApplyGate(uf, elementName) end
            return
        end
        -- 一排式的元件守「戰鬥中不建容器」：先記下來，脫戰用當下的設定補建
        -- （增益／減益列照舊，它們從登入那條路就是這樣建的，行為不動）
        if spec.row and InCombatLockdown() then
            pendingRowBuild[uf] = pendingRowBuild[uf] or {}
            pendingRowBuild[uf][elementName] = Build
            return
        end
        if entry then
            -- 外觀烘死在 AuraButton 裡，簽章變了只能重建（frame 無法銷毀，舊的藏起來）
            entry.container:Hide()
            uf.auraContainers[elementName] = nil
            uf.elements[elementName] = nil
        end
        -- 一組都沒有（全部類別關掉、或 filter 全被拒）⇒ 不建：沒有 group 的容器什麼都不畫，
        -- 卻照樣佔一個 frame（刪不掉）
        if #records == 0 then return end

        local ok, container, why = pcall(CreateContainer, uf, spec, edb, records, style)
        if not ok or not container then
            ns.aurasLastError = elementName .. "：" .. tostring(ok and why or container)
            return
        end
        -- tag 在這裡算一次就好，Bounce 每次換目標都要用（見 Bounce 的說明）
        uf.auraContainers[elementName] = { container = container, signature = signature,
                                           filter = records[1].filter, hasCand = records[1].cand ~= nil,
                                           records = records,
                                           gateNeeded = not (#records == 1 and records[1].cand == nil
                                               and (records[1].filter == "HELPFUL" or records[1].filter == "HARMFUL")),
                                           tag = uf.unit .. "/" .. elementName }
        uf.elements[elementName] = container
        container:Show()
        if spec.gated then ApplyGate(uf, elementName) end
    end

    -- 換單位主動彈一次（見上面 Bounce 的說明）
    local function Repoke(uf)
        local entry = uf.auraContainers and uf.auraContainers[elementName]
        if not entry then return end
        -- ⚠ 下面四個事件是**直接掛的**，繞過 ns.Refresh 的 enabled 閘門（見 IsEnabled）
        if not IsEnabled(uf, elementName) then
            Quiet(entry.container)      -- 順手自癒：漏網的那次顯示在這裡收掉
            return
        end
        Bounce(entry.container, entry.tag)
        if spec.gated then ApplyGate(uf, elementName) end
    end

    local function Update(uf, edb, bucket)
        if bucket == "unitchanged" then
            Repoke(uf)
        elseif spec.gated then
            -- 離線／位面這類事件（death、reaction 桶）：只重判身分閘，不彈容器
            ApplyGate(uf, elementName)
        end
    end

    -- 換人時的事件在上面那張共用對照表（RepokeFrame）
    repokers[#repokers + 1] = Repoke

    local function Disable(uf)
        local entry = uf.auraContainers and uf.auraContainers[elementName]
        if entry then Quiet(entry.container) end
        if pendingRowBuild[uf] then pendingRowBuild[uf][elementName] = nil end
    end

    -- 容器建立時就綁死了單位（CreateContainer 的 SetUnit），換載具時要重綁。
    -- tag 也一起重算——它是給 /muf debug 認框用的，換了單位要跟著變。
    local function SetUnit(uf, unit)
        local entry = uf.auraContainers and uf.auraContainers[elementName]
        if not entry then return end
        -- 單位照樣重綁（關掉的元件之後重新勾選才會接到正確的單位），但不要彈出來
        pcall(entry.container.SetUnit, entry.container, unit)
        entry.tag = unit .. "/" .. elementName
        if not IsEnabled(uf, elementName) then
            Quiet(entry.container)
            return
        end
        Bounce(entry.container, entry.tag)
        if spec.gated then ApplyGate(uf, elementName) end
    end

    ns.RegisterElement{
        name = elementName,
        order = spec.order,
        -- 容器自驅動；unitchanged 時換單位。有身分閘的另外聽離線／旗標（UNIT_CONNECTION、UNIT_FLAGS…）
        buckets = spec.gated and { "death", "reaction" } or {},
        build = Build,
        update = Update,
        disable = Disable,
        setunit = SetUnit,
    }
end

------------------------------------------------------------
-- 元件規格（清單與種類的唯一來源在 Core/DB.lua 的 ns.AURA_ELEMENTS／AURA_KIND／AURA_ROW）
--   records(edb, uf)  這份設定要宣告的組（uf：要看同一個框別的元件設定的用，例如減益列扣掉重要減益）：{ { key, filter, cand, budget?, badge?, noDispelBadge? }, … }
--   row           一排式（num 顆、預算切給各組、換行預算 AuraRecords.LineBudget）
--   center        支援「以幾顆為準置中」（centerOn）
--   gated         掛身分閘（records 靠 candidateFilters 才互斥的那種，見 ApplyGate）
------------------------------------------------------------
local ELEMENT_SPECS = {
    buffs = {
        -- 身分閘：看不見／離線的隊友，引擎連 filter 字串裡的 PLAYER、RAID_IN_COMBAT 都判不了 ⇒ 整排變成「全部增益」
        -- （2026-12 玩家實機回報：副本外走遠的隊友，增益列與減傷列畫出同一批增益）。送裸 HELPFUL 的不必藏（gateNeeded）
        order = 60, gated = true,
        records = function(edb)
            local f, cand = BuildFilter("HELPFUL", edb)
            return { { key = "main", filter = f, cand = cand } }
        end,
    },
    debuffs = {
        order = 61,
        -- excludeImportant（只有隊伍框的預設值有，預設開）：同一個單位的重要減益開著時，扣掉它已經認領的類別
        -- （Core/AuraRecords.lua 的 ImportantClaims／ExcludeImportant）。重要減益的設定一變，這裡的 filter／cand 跟著變 ⇒
        -- 簽章（RecordsKey）變了就重建；重要減益關掉或停用 ⇒ 什麼都不扣，回到原本那條。
        -- 扣完是空集合（篩選模式那一類全在重要減益那排）⇒ 不宣告任何組、不建容器。
        -- 身分閘不掛在這一排：引擎丟掉 candidateFilters 的那種單位（離線、看不見），重要減益那排已經被閘藏起來，
        -- 這一排少了兩個 false 旗標只會「多顯示」首領職責／重要兩類——剛好補上被藏起來的那排，不會畫兩次。
        -- filter 字串裡的否定（控場／團隊／驅散）引擎照樣認 ⇒ 那段時間這三類兩邊都看不到；對象是離線或不在視野裡的人，接受。
        -- 反過來把這一排也閘掉的話，離線的人整排減益都看不到，不划算
        records = function(edb, uf)
            local f, cand = BuildFilter("HARMFUL", edb)
            local imp = edb.excludeImportant and uf and uf.db and uf.db.elements and uf.db.elements.important
            if imp then
                f, cand = AR.ExcludeImportant(f, cand, edb.filterMode, AR.ImportantClaims(imp, ValidFilter), ValidFilter)
                if not f then return {} end
            end
            return { { key = "main", filter = f, cand = cand } }
        end,
    },
    important = {
        order = 62, center = true, gated = true,
        records = function(edb) return AR.ImportantRecords(edb, ValidFilter) end,
    },
    defensives = {
        -- 同上：看不見的隊友兩組都退成「全部增益」，而且超過顆數上限
        order = 63, gated = true,
        records = function(edb) return AR.DefensiveRecords(edb, ValidFilter) end,
    },
}

for _, name in ipairs(ns.AURA_ELEMENTS) do
    local spec = ELEMENT_SPECS[name]
    if spec then
        spec.name = name
        spec.kind = ns.AURA_KIND[name]
        spec.row = ns.AURA_ROW[name] or nil
        MakeElement(spec)
    end
end
