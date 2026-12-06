------------------------------------------------------------
-- 多組光環元件的「宣告什麼」：records（每組的 filter 字串＋candidateFilters）與預算
--
-- 純函式、不碰魔獸 API（離線測試 Tests/AuraRecords_test.lua 直接跑這支）。
-- 建容器、樣式、換人重掃在 Elements/Auras.lua；這裡只回答「這份設定要宣告哪幾組、每組最多幾顆」。
--
-- 為什麼要一個元件好幾組：12.1 讀不到光環內容，過濾只能交給引擎，而 filter token 不能 OR
-- （「控場或團隊減益」做不到）⇒ 一類一個 AuraGroup。組與組之間**不去重**，所以：
--   * 宣告順序＝優先權，每一組都要用否定把前面**有宣告**的類別減掉（互斥）
--   * ⚠ 只能否定有宣告的。否定沒開的類別是聯集語意下的「再扣掉一塊」，會把本來該顯示的吃掉
--   * 跨組沒有總量控制（maxFrameCount 是每組的、換行預算不是上限）⇒ 預算自己切（GroupBudget）
-- 完整詞彙與規則見 .claude/notes 的 wow-121-aura-filter-vocabulary。
--
-- 被客戶端拒絕的 filter ＝ 那一組靜默全空。valid(f) 由呼叫端給（Elements/Auras.lua 的 ValidFilter，
-- 拒絕的會記進 ns.auraRejectedFilters 給 /muf debug），這裡負責逐級退回：
--   * 先單獨問每個類別自己的 token 認不認得；不認得的類別當作沒開——它沒宣告，別的組也就不否定它
--   * 串好否定鏈之後整條再問一次，還被拒就剪掉那一組（絕不退成裸 HARMFUL／HELPFUL：那是「全部顯示」）
-- valid 是 nil ＝ 全部接受（離線測試）。
------------------------------------------------------------
local _, ns = ...

local AR = {}
ns.AuraRecords = AR

local TOKEN_CC   = "CROWD_CONTROL"
local TOKEN_DISP = "RAID_PLAYER_DISPELLABLE"
AR.TOKEN_CC, AR.TOKEN_DISP = TOKEN_CC, TOKEN_DISP

local function Accept(valid, f)
    if not valid then return true end
    return valid(f) and true or false
end

local function Seconds(v)
    v = tonumber(v)
    if v and v > 0 then return v end
    return nil
end

------------------------------------------------------------
-- 重要減益（照成熟團隊框中央「重要減益」的分法，宣告順序＝優先權）
--
--   #  key        filter                                               candidateFilters
--   1  short      HARMFUL|!CROWD_CONTROL|!RAID|!RAID_PLAYER_DISPELLABLE   首領職責 false、重要 false、玩家施放 false、maxDuration＝短秒數；固定 1 顆
--   2  bossrole   HARMFUL                                              isBossOrRoleAura true（＋時長上限）；首領「!」角標
--   3  priority   HARMFUL                                              isPriorityAura true（＋時長上限），首領職責有宣告才加 isBossOrRoleAura false
--   4  cc         HARMFUL|CROWD_CONTROL                                減掉有宣告的 2／3
--   5  raid       HARMFUL|RAID（cc 有宣告加 |!CROWD_CONTROL）            同上
--   6  dispel     HARMFUL|RAID_PLAYER_DISPELLABLE（cc 加 |!CROWD_CONTROL、raid 加 |!RAID）  同上
--
-- * short（預設關）放最前面是為了排序不是為了份量：它抓的是「暴雪沒標旗標、而且快結束」的東西（炸彈標記那種），
--   固定一顆，不搶首領職責那組的 num。它否定**所有**類別（不管開沒開）＝「完全沒有旗標」；只算 NPC 施放的
--   （isFromPlayerOrPlayerPet = false），PvP 時敵方玩家的短緩速、DoT 不會擠進來。
-- * 時長上限（limit）只套首領職責／重要兩組：控場與驅散類不管多長都要看到，而且很多可驅散的減益沒有持續時間
--   （maxDuration 會把永久光環整個藏掉）。
-- * cats 缺鍵＝開（跟預設值一致）；short／limit 缺鍵＝關。
------------------------------------------------------------
function AR.ImportantRecords(edb, valid)
    edb = type(edb) == "table" and edb or {}
    local cats = type(edb.cats) == "table" and edb.cats or {}
    local function on(k) return cats[k] ~= false end

    -- 每個 token 類別先單獨問一次（逐級退回的第一級）：不認得 ⇒ 當作沒開
    local ccOK   = Accept(valid, "HARMFUL|" .. TOKEN_CC)
    local raidOK = Accept(valid, "HARMFUL|RAID")
    local dispOK = Accept(valid, "HARMFUL|" .. TOKEN_DISP)

    local bossRole = on("bossRole")
    local priority = on("priority")
    local cc       = on("cc") and ccOK
    local raid     = on("raid") and raidOK
    local disp     = on("dispel") and dispOK
    local short    = edb.short == true
    local limit    = edb.limit == true and Seconds(edb.limitSeconds) or nil

    local records = {}

    if short then
        -- 否定全部三個 token（不管開沒開）；認不得的 token 不能寫進去，否則整條被拒
        local f = "HARMFUL"
            .. (ccOK and ("|!" .. TOKEN_CC) or "")
            .. (raidOK and "|!RAID" or "")
            .. (dispOK and ("|!" .. TOKEN_DISP) or "")
        records[#records + 1] = {
            key = "short", filter = f, budget = 1,
            cand = { isBossOrRoleAura = false, isPriorityAura = false,
                     isFromPlayerOrPlayerPet = false, maxDuration = Seconds(edb.shortSeconds) or 8 },
            -- filter 裡減掉了「我能驅散的」⇒ 這組永遠不會有可驅散的，「+」角標不畫
            noDispelBadge = dispOK or nil,
        }
    end

    -- 有宣告才能被下面減掉（否定沒宣告的會吃掉該顯示的）
    local bossDeclared = false
    if bossRole then
        bossDeclared = true
        records[#records + 1] = {
            key = "bossrole", filter = "HARMFUL",
            cand = { isBossOrRoleAura = true, maxDuration = limit },
            -- 首領「!」：這一組只裝得到首領／職責減益，所以角標不用讀光環，建按鈕時看是哪一組就好
            badge = edb.bossBadge ~= false or nil,
        }
    end

    local priorityDeclared = false
    if priority then
        priorityDeclared = true
        local cf = { isPriorityAura = true, maxDuration = limit }
        if bossDeclared then cf.isBossOrRoleAura = false end
        records[#records + 1] = { key = "priority", filter = "HARMFUL", cand = cf }
    end

    -- 減掉上面有宣告的兩組（每次新表，不能共用：引擎拿著它）
    local function notImportant()
        local cf = {}
        if bossDeclared then cf.isBossOrRoleAura = false end
        if priorityDeclared then cf.isPriorityAura = false end
        return next(cf) and cf or nil
    end

    if cc then
        records[#records + 1] = { key = "cc", filter = "HARMFUL|" .. TOKEN_CC, cand = notImportant() }
    end
    if raid then
        -- 同時帶 RAID 的控場留在控場那組
        records[#records + 1] = { key = "raid", filter = "HARMFUL|RAID" .. (cc and ("|!" .. TOKEN_CC) or ""),
                                  cand = notImportant() }
    end
    if disp then
        records[#records + 1] = {
            key = "dispel",
            filter = "HARMFUL|" .. TOKEN_DISP .. (cc and ("|!" .. TOKEN_CC) or "") .. (raid and "|!RAID" or ""),
            cand = notImportant(),
        }
    end

    -- 第二級：串好的整條再問一次，被拒的剪掉
    local out = {}
    for _, rec in ipairs(records) do
        if Accept(valid, rec.filter) then out[#out + 1] = rec end
    end
    return out
end

------------------------------------------------------------
-- 減益列扣掉重要減益已經認領的類別（照成熟團隊框的做法：同一個單位的「重要減益」開著時，
-- 原本那排減益把重要減益**有宣告**的類別減掉，同一個減益不會畫兩次）
--
-- ImportantClaims(imp, valid)：重要減益現在認領了哪幾類 —— 直接拿 ImportantRecords 的宣告結果
--   （類別開著、token 認得、整條沒被拒），所以兩邊的定義不會走鐘。重要減益沒有／停用 ⇒ nil（什麼都不扣：
--   它沒顯示的東西還扣的話，那些減益就從框上整個消失）。
--   ⚠ 開了時長上限（limit）時首領職責／重要兩類**不扣**：那兩組只認領「夠短的」，而「夠短」減不掉（沒有 minDuration），
--     整類扣掉的話超過上限的那些兩邊都不顯示 ⇒ 寧可讓短的畫兩次（看得見勝過消失）。短減益那組（short）同理扣不掉。
--
-- DebuffExclusion(mode, claims)：要加在減益列上的否定
--   控場 ⇒ filter 加 |!CROWD_CONTROL；團隊 ⇒ |!RAID；驅散 ⇒ |!RAID_PLAYER_DISPELLABLE
--   首領職責 ⇒ candidateFilters isBossOrRoleAura = false；重要 ⇒ isPriorityAura = false
--   減益列的篩選模式（Elements/Auras.lua 的 FILTER_MODES）本身就是其中一類、而那一類又被認領了 ⇒ 這一排邏輯上就是空集合
--   （它只顯示那一類，而那一類全在重要減益那排）。這種情況**不寫**自相矛盾的 filter（「只要可驅散的」又「不要可驅散的」
--   ——被拒或靜默全空都分不出原因），直接回 false ＝ 不宣告任何組、不建容器。設定頁的灰字講清楚這個行為。
--   沒有要扣的 ⇒ nil。
--
-- ExcludeImportant(filter, cand, mode, claims, valid)：把上面的否定套到減益列已經組好的那一組（Elements/Auras.lua 的 BuildFilter）
--   逐級退回：整條（filter ＋ 否定）被拒 ⇒ 退回不扣的那條（呼叫端那條本身已經走過自己的退回階梯，最後一級是裸 HARMFUL）。
--   少扣看得見（重複），全空看不見。candidateFilters 的兩個 false 跟字串無關，照加（引擎端求值、沒有「被拒」這回事）。
--   回傳 filter, cand；空集合回 nil。cand 一律新建（呼叫端的可能是共用常數表）
------------------------------------------------------------
-- 減益列篩選模式 → 它本身是哪一類（Elements/Auras.lua 的 FILTER_MODES；all 不是任何一類）
local MODE_CATEGORY = { cc = "cc", dispellable = "dispel", priority = "priority", bossrole = "bossRole" }
AR.MODE_CATEGORY = MODE_CATEGORY

function AR.ImportantClaims(imp, valid)
    if type(imp) ~= "table" or imp.enabled == false then return nil end
    local have = {}
    for _, rec in ipairs(AR.ImportantRecords(imp, valid)) do have[rec.key] = true end
    local limited = imp.limit == true and Seconds(imp.limitSeconds) ~= nil
    local claims = {
        bossRole = have.bossrole and not limited or false,
        priority = have.priority and not limited or false,
        cc       = have.cc or false,
        raid     = have.raid or false,
        dispel   = have.dispel or false,
    }
    for _, v in pairs(claims) do
        if v then return claims end
    end
    return nil
end

function AR.DebuffExclusion(mode, claims)
    if type(claims) ~= "table" then return nil end
    local own = MODE_CATEGORY[mode or "all"]
    if own and claims[own] then return false end
    local neg = ""
    if claims.cc then neg = neg .. "|!" .. TOKEN_CC end
    if claims.raid then neg = neg .. "|!RAID" end
    if claims.dispel then neg = neg .. "|!" .. TOKEN_DISP end
    local cand
    if claims.bossRole then cand = cand or {}; cand.isBossOrRoleAura = false end
    if claims.priority then cand = cand or {}; cand.isPriorityAura = false end
    if neg == "" and not cand then return nil end
    return { neg = neg, cand = cand }
end

function AR.ExcludeImportant(filter, cand, mode, claims, valid)
    local ex = AR.DebuffExclusion(mode, claims)
    if ex == false then return nil end
    if not ex then return filter, cand end
    local f = filter
    if ex.neg ~= "" and Accept(valid, filter .. ex.neg) then f = filter .. ex.neg end
    local out = cand
    if ex.cand then
        out = {}
        for k, v in pairs(cand or {}) do out[k] = v end
        for k, v in pairs(ex.cand) do out[k] = v end
    end
    return f, out
end

------------------------------------------------------------
-- 減傷：重大減傷、外部減傷兩組（互斥：外部那組減掉重大）。只開一個就只有那一組、不帶否定。
-- ⚠ 被拒絕時絕不退成裸 HELPFUL（那會顯示全部增益）：退到沒有就回空表，呼叫端不建容器。
------------------------------------------------------------
function AR.DefensiveRecords(edb, valid)
    edb = type(edb) == "table" and edb or {}
    local records = {}
    local big = edb.big ~= false and Accept(valid, "HELPFUL|BIG_DEFENSIVE")
    if big then
        records[#records + 1] = { key = "big", filter = "HELPFUL|BIG_DEFENSIVE" }
    end
    if edb.ext ~= false then
        local f = "HELPFUL|EXTERNAL_DEFENSIVE" .. (big and "|!BIG_DEFENSIVE" or "")
        if Accept(valid, f) then
            records[#records + 1] = { key = "ext", filter = f }
        end
    end
    return records
end

------------------------------------------------------------
-- 預算：一組最多幾顆（AddAuraGroup 的 maxFrameCount）
--
-- 宣告順序就是優先權 ⇒ 第一個**成功加入的彈性組**拿整份 num，其餘每組 1 顆（「我有東西」的那一顆）。
-- num 3、五類 ⇒ 3,1,1,1,1，最多 7 顆；平分（每組 ceil(3/5) = 1）的話常見情況（三個首領減益、別的都沒有）
-- 反而只顯示得出一顆。寫死份量的組（short ＝ 1）拿自己的、也不佔「第一個」的位置。
-- 只有一組的話整份給它（含 short 單獨開的情況）。
--   flexIndex  這一組在「已成功加入的彈性組」裡排第幾（含自己）
--   total      這次要宣告幾組（records 的筆數）
------------------------------------------------------------
function AR.GroupBudget(num, rec, flexIndex, total)
    num = math.max(1, math.floor(tonumber(num) or 3))
    if (total or 1) <= 1 then return num end
    if rec and rec.budget then return rec.budget end
    return flexIndex == 1 and num or 1
end

-- 全部都加得進去時的預算（測試與 /muf debug 用；實際建容器照加入結果逐組算）
function AR.Budgets(records, num)
    local out, flex = {}, 0
    for i, rec in ipairs(records) do
        if not rec.budget then flex = flex + 1 end
        out[i] = AR.GroupBudget(num, rec, rec.budget and (flex + 1) or flex, #records)
    end
    return out
end

------------------------------------------------------------
-- records 的內容簽章（容器重建的判斷）：filter 字串與 candidateFilters 在宣告時就烘死、沒有 setter，
-- 內容一變就要整顆容器重建。表的內容要排序後序列化（pairs 的順序不保證，同一份算出來不能不一樣）
------------------------------------------------------------
local function Ser(v)
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
    end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. Ser(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
end
AR.Serialize = Ser

function AR.RecordsKey(records)
    local parts = {}
    for i, rec in ipairs(records) do
        parts[i] = table.concat({ tostring(rec.key), tostring(rec.filter), Ser(rec.cand),
                                  tostring(rec.budget), tostring(rec.badge), tostring(rec.noDispelBadge) }, "#")
    end
    return table.concat(parts, ";")
end

------------------------------------------------------------
-- 一排的幾何（真的容器與設定頁預覽共用，兩邊算法不會走鐘）
------------------------------------------------------------
-- 「以幾顆為準置中」：整排左緣比 x 往左多少。0 ＝ x 就是左緣；n ＝ x 是前 n 顆的中點
function AR.CenterShift(edb)
    local n = math.floor(tonumber(edb.centerOn) or 0)
    if n <= 0 then return 0 end
    local w, sp = tonumber(edb.w) or 20, tonumber(edb.spacing) or 0
    return (n * w + (n - 1) * sp) / 2
end

-- 換行預算（主軸像素）：num 顆剛好一排，多半顆的餘裕免得捨入誤差就換行
function AR.LineBudget(num, main, spacing)
    num = math.max(1, tonumber(num) or 1)
    return num * main + math.max(0, num - 1) * (spacing or 0) + main * 0.5
end

------------------------------------------------------------
-- 倒數文字「依剩餘時間上色」：設定 → ColorCurve 的點列表
--
-- 12.1 插件讀不到剩餘秒數，顏色只能交給引擎：SetDurationText 的 textColor 綁一條 ColorCurve、
-- 引擎拿 RemainingDuration 去取樣。同一條曲線同時做兩件事——
--   * 顏色階梯：0～短門檻＝那一段的色、…、最長門檻～顯示門檻＝一般色
--   * 「剩 N 秒內才顯示」：超過顯示門檻 alpha 0（以前 BuildDurationAlphaCurve 的那段）
-- 階梯用「門檻、門檻＋0.01 各一點」寫（曲線是線性內插，兩點夾出一道幾乎垂直的邊）。
--
-- 回傳 { { 秒數, r, g, b, a }, … }（秒數遞增），或 nil ＝ 不必綁顏色（沒上色、也沒有顯示門檻 ⇒ 白字常駐，跟以前一樣）。
-- 純函式，不碰魔獸 API：建曲線在 Elements/Auras.lua、設定頁預覽用 DurationColorAt 照同一份點列表取色。
--
-- 規則：
--   * durationColor 關 ⇒ 只剩白字＋顯示門檻（跟加這個功能以前一模一樣）
--   * warn／crit 各自可關；秒數不是正數也當沒開
--   * 門檻小的那段管靠近 0 的那一截（crit ≥ warn 時：0～warn＝警告色、warn～crit＝緊急色）；
--     秒數一樣只留一段，緊急優先
--   * 段落門檻 ≥ 顯示門檻 ⇒ 截在顯示門檻，「隱藏」那段照樣生效；整段落在門檻外的段落丟掉
--   * 沒有顯示門檻 ⇒ 最後一段（一般色）一路延伸，不隱藏
------------------------------------------------------------
local STEP = 0.01               -- 階梯兩點的間距
local FAR = 86400               -- 曲線最右端（以前那條就是門檻＋一天）

AR.DURATION_COLOR_DEFAULTS = {
    normal = { 1, 1, 1 },
    warn   = { 1, 1, 0 },
    crit   = { 1, 0, 0 },
}

local function Channel(v, fallback)
    v = tonumber(v)
    if not v or v ~= v then return fallback end
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

-- 顏色表的形狀跟設定頁色塊一致（{ r =, g =, b = }，另有 a 不用）；缺鍵、型別不對就退回預設色
local function RGB(c, def)
    if type(c) ~= "table" then return def[1], def[2], def[3] end
    return Channel(c.r, def[1]), Channel(c.g, def[2]), Channel(c.b, def[3])
end

function AR.DurationColorPoints(edb)
    edb = type(edb) == "table" and edb or {}
    local threshold = Seconds(edb.durationThreshold)
    local on = edb.durationColor and true or false
    if not on and not threshold then return nil end

    local D = AR.DURATION_COLOR_DEFAULTS
    local colors = on and type(edb.durationColors) == "table" and edb.durationColors or {}
    local nr, ng, nb = 1, 1, 1
    if on then nr, ng, nb = RGB(colors.normal, D.normal) end

    -- 有開的段落，照秒數排（一樣秒數：緊急在前，後面那段被丟掉）
    local tiers = {}
    if on then
        for rank, name in ipairs({ "crit", "warn" }) do
            local t = colors[name]
            local sec = type(t) == "table" and t.enabled ~= false and Seconds(t.seconds)
            if sec then
                local r, g, b = RGB(t, D[name])
                tiers[#tiers + 1] = { sec = sec, rank = rank, r = r, g = g, b = b }
            end
        end
        table.sort(tiers, function(a, b)
            if a.sec ~= b.sec then return a.sec < b.sec end
            return a.rank < b.rank
        end)
    end

    -- 段落：{ 上界（nil ＝ 無限）, r, g, b }，由近 0 往外
    local segs, lower = {}, 0
    for _, t in ipairs(tiers) do
        local upper = t.sec
        if threshold and upper > threshold then upper = threshold end
        if upper > lower then
            segs[#segs + 1] = { upper, t.r, t.g, t.b }
            lower = upper
        end
    end
    -- 一般色那段：有顯示門檻就到門檻為止（前面的段落已經吃到門檻就沒有這段），沒有就無限延伸
    if threshold then
        if threshold > lower then segs[#segs + 1] = { threshold, nr, ng, nb } end
    else
        segs[#segs + 1] = { nil, nr, ng, nb }
    end

    local pts = {}
    local first = segs[1]
    pts[1] = { 0, first[2], first[3], first[4], 1 }
    for i, s in ipairs(segs) do
        local upper = s[1]
        if upper then
            pts[#pts + 1] = { upper, s[2], s[3], s[4], 1 }
            local nxt = segs[i + 1]
            if nxt then
                pts[#pts + 1] = { upper + STEP, nxt[2], nxt[3], nxt[4], 1 }
            else
                -- 最後一段的上界就是顯示門檻：過了它隱藏（顏色沿用，只有 alpha 變 0）
                pts[#pts + 1] = { upper + STEP, s[2], s[3], s[4], 0 }
                pts[#pts + 1] = { upper + FAR, s[2], s[3], s[4], 0 }
            end
        else
            -- 沒有顯示門檻：一路延伸到上一段的門檻＋一天（曲線過了最後一點就夾住）
            local prev = segs[i - 1]
            pts[#pts + 1] = { (prev and prev[1] or 0) + FAR, s[2], s[3], s[4], 1 }
        end
    end
    return pts
end

-- 曲線在 x 秒的值（線性內插、兩端夾住），回傳 r, g, b, a。設定頁預覽用，跟引擎取樣同一份點列表
function AR.DurationColorAt(points, x)
    if type(points) ~= "table" or not points[1] then return 1, 1, 1, 1 end
    x = tonumber(x) or 0
    local p = points[1]
    if x <= p[1] then return p[2], p[3], p[4], p[5] end
    for i = 2, #points do
        local q = points[i]
        if x <= q[1] then
            local span = q[1] - p[1]
            local k = span > 0 and (x - p[1]) / span or 1
            return p[2] + (q[2] - p[2]) * k, p[3] + (q[3] - p[3]) * k,
                   p[4] + (q[4] - p[4]) * k, p[5] + (q[5] - p[5]) * k
        end
        p = q
    end
    return p[2], p[3], p[4], p[5]
end

-- 點列表的指紋（曲線快取鍵）：每一點的秒數與四個色值全部進去
function AR.DurationPointsKey(points)
    if type(points) ~= "table" then return "" end
    local parts = {}
    for i, p in ipairs(points) do
        parts[i] = ("%s,%s,%s,%s,%s"):format(p[1], p[2], p[3], p[4], p[5])
    end
    return table.concat(parts, ";")
end
