------------------------------------------------------------
-- ★純邏輯：flyout 的清單操作
--
-- ⚠⚠ 這支**不得呼叫任何 WoW API**（離線測試直接載入；Tests/Model_test.lua）。
--   要用到遊戲資料的判斷（基礎法術、背包有沒有、法術等級）一律由呼叫端傳函式進來。
--
-- 資料形狀（DESIGN.md §4）
--   entry = { kind, id, text?, key? }
--     kind  "spell"|"item"|"macro"|"mount"|"battlepet"|"equipmentset"|"outfit"
--     id    法術／物品／坐騎／外觀編號（number）；巨集＝名稱、寵物＝GUID、套裝＝名稱（string）
--     text  只有巨集有：巨集內文（同名巨集靠它分辨；很多人把巨集取名成一個空白）
--     key   這顆在這個 flyout 裡自己的挑選鍵（正規化過的鍵名，見 Keys.lua）
--   fly = { main = entry, slot = number?, entries = { entry, … }, shape?, auto?, … }
--     entries[1] 通常是 main 的複本（宿主自己的技能也是選單裡的一格）
--
-- 公開函式（簽章定案，後面階段照這個呼叫；DESIGN.md §3.1 有同一份摘要）
--   Model.MAX                                   每個 flyout 最多幾顆（12，含宿主那顆）
--   Model.KINDS                                 { kind = true }
--   Model.Valid(e) → bool                       種類與 id 型別對得上
--   Model.Copy(e, withKey) → entry              只拷 kind/id/text（withKey 才帶 key）
--   Model.Same(a, b, base?) → bool              身分相同；base(spellID)→基礎法術，給了就連基礎法術一起比
--   Model.Key(e) → string                       身分字串 "kind:id"（巨集再接 "#內文雜湊"）；當表的 key 用
--   Model.FlyKey(fly) → string                  flyout 的身分（main 的 Key，主列再接 "@格號"）
--   Model.Find(list, e, base?, skip?) → i|nil   清單裡第一顆身分相同的（skip＝跳過這個位置）
--   Model.New(main, add, base?) → fly|nil, err  以 main 新建〔main, add〕；err "same"|"invalid"
--   Model.EnsureMain(fly, base?) → bool         main 不在清單裡就補回第一格（回傳有沒有補）
--   Model.Add(fly, e, pos?, opts?) → ok, err, at
--        pos nil＝加在最後；opts = { base, auto }；err "invalid"|"auto"|"full"|"dupe"
--   Model.Replace(fly, i, e, opts?) → ok, err, old   新的佔第 i 格與它的鍵；old＝被換下的（不帶鍵）
--   Model.Swap(fly, i, j) → ok                  互換位置（鍵跟著圖示走；測試用：執行期的互換在片段 drop 與 Move.Result）
--   Model.Move(fly, from, to) → ok              拿出來插到 to（to 以「拿掉之後」的清單計；測試用）
--   Model.Remove(fly, i, have?, hide?) → removed|nil, dissolve
--        dissolve＝拿掉之後看得到的只剩 ≤1 顆，flyout 該整個解散（地雷：缺貨藏著時要看可見清單）
--   Model.WouldDissolve(fly, i, have?, hide?) → bool
--   Model.Visible(fly, have?, hide?) → { 原始索引… }
--        have(e) → true|false|nil（nil＝不知道，當成有）；hide＝true 時 have==false 的藏起來
--   Model.SetKey(fly, i, key) → prevOwner|nil   同一個 flyout 裡一個鍵只屬於一顆：舊主人失去它
--   Model.SortRanks(fly, rankOf) → changed      同一法術的各等級只在它們佔的格位之間依等級排
--        rankOf(e) → group, rank（group nil＝不參與；rank nil 退回 id 排）
--   Model.Dedupe(fly, base?) → removed          去掉後出現的重複（存檔壞掉時用）
--   Model.Canon(fly, base) → changed            法術換回基礎法術（base(id) 給了不同的正數才換；冪等；換完去重）
--   Model.Normalize(fly, base?) → bool          存檔來的資料清洗；false＝這筆壞到不能用（給了 base 就順手 Canon）
--   Model.Hash(s) → string                      8 位十六進位（巨集內文用）
------------------------------------------------------------
local _, ns = ...

local Model = {}
ns.Model = Model

local type, tostring, pairs, ipairs = type, tostring, pairs, ipairs
local tinsert, tremove, tsort = table.insert, table.remove, table.sort
local strbyte, format = string.byte, string.format

Model.MAX = 12

Model.KINDS = {
    spell = true, item = true, macro = true, mount = true,
    battlepet = true, equipmentset = true, outfit = true,
}

-- id 用哪種型別存：數字類／字串類。outfit 的 0 是「清除外觀」那個動作，合法
local NUMERIC = { spell = true, item = true, mount = true, outfit = true }

function Model.Valid(e)
    if type(e) ~= "table" or not Model.KINDS[e.kind] then return false end
    if NUMERIC[e.kind] then
        if type(e.id) ~= "number" or e.id ~= e.id then return false end   -- NaN
        if e.kind == "outfit" then return e.id >= 0 end
        return e.id > 0
    end
    if type(e.id) ~= "string" then return false end
    -- 巨集名稱可以是一個空白（玩家真的會這樣取），所以只擋空字串
    return e.id ~= ""
end

function Model.Copy(e, withKey)
    local c = { kind = e.kind, id = e.id, text = e.text }
    if withKey then c.key = e.key end
    return c
end

-- 巨集內文的雜湊（djb2）。只拿來組身分字串；比對身分仍然比整段內文。
-- 算術全程留在 2^37 以內，Lua 5.1 的 double 與 5.5 的整數都算得一樣
function Model.Hash(s)
    local h = 5381
    for i = 1, #s do
        h = (h * 33 + strbyte(s, i)) % 4294967296
    end
    return format("%08x", h)
end

function Model.Key(e)
    local k = e.kind .. ":" .. tostring(e.id)
    if e.kind == "macro" then k = k .. "#" .. Model.Hash(e.text or "") end
    return k
end

function Model.FlyKey(fly)
    local k = Model.Key(fly.main)
    if fly.slot then k = k .. "@" .. fly.slot end
    return k
end

function Model.Same(a, b, base)
    if a.kind ~= b.kind then return false end
    if a.kind == "macro" then
        return a.id == b.id and (a.text or "") == (b.text or "")
    end
    if a.id == b.id then return true end
    if a.kind == "spell" and base then
        local ba, bb = base(a.id), base(b.id)
        return ba ~= nil and ba == bb
    end
    return false
end

function Model.Find(list, e, base, skip)
    for i = 1, #list do
        if i ~= skip and Model.Same(list[i], e, base) then return i end
    end
end

function Model.New(main, add, base)
    if not (Model.Valid(main) and Model.Valid(add)) then return nil, "invalid" end
    if Model.Same(main, add, base) then return nil, "same" end
    return {
        main = Model.Copy(main),
        entries = { Model.Copy(main), Model.Copy(add) },
    }
end

function Model.EnsureMain(fly, base)
    if not fly.main then return false end
    if Model.Find(fly.entries, fly.main, base) then return false end
    tinsert(fly.entries, 1, Model.Copy(fly.main))
    -- 補回去讓清單超過上限時，犧牲最後一顆（main 是 flyout 的身分，不能丟）
    while #fly.entries > Model.MAX do tremove(fly.entries) end
    return true
end

local function clampPos(pos, n)
    if type(pos) ~= "number" then return n + 1 end
    pos = math.floor(pos)
    if pos < 1 then return 1 end
    if pos > n + 1 then return n + 1 end
    return pos
end

-- main 不在清單裡時要先補回第一格（地雷 9）：先判斷 dupe／full（把要補的 main 也算進去）再動清單——
-- 失敗時清單原封不動；補回之後玩家指定的位置往後挪一格（預覽上的「2、3 之間」補完還是 2、3 之間；審查 邏輯 低-2）
function Model.Add(fly, e, pos, opts)
    local base = opts and opts.base
    if not Model.Valid(e) then return false, "invalid" end
    if fly.auto then return false, "auto" end
    if Model.Find(fly.entries, e, base) then return false, "dupe" end
    local needMain = Model.Valid(fly.main) and not Model.Find(fly.entries, fly.main, base)
    if needMain and Model.Same(fly.main, e, base) then return false, "dupe" end
    if #fly.entries + (needMain and 1 or 0) >= Model.MAX then return false, "full" end
    if needMain then
        Model.EnsureMain(fly, base)
        if type(pos) == "number" then pos = pos + 1 end
    end
    local at = clampPos(pos, #fly.entries)
    tinsert(fly.entries, at, Model.Copy(e))
    return true, nil, at
end

function Model.Replace(fly, i, e, opts)
    local base = opts and opts.base
    local list = fly.entries
    if not Model.Valid(e) then return false, "invalid" end
    if fly.auto then return false, "auto" end
    if type(i) ~= "number" or not list[i] then return false, "invalid" end
    -- 放在它自己那一格上：什麼都不做（呼叫端只把游標清掉）
    if Model.Same(list[i], e, base) then return false, "self" end
    if Model.Find(list, e, base, i) then return false, "dupe" end
    local old = list[i]
    local new = Model.Copy(e)
    new.key = old.key
    list[i] = new
    return true, nil, Model.Copy(old)
end

function Model.Swap(fly, i, j)
    local list = fly.entries
    if not (list[i] and list[j]) then return false end
    list[i], list[j] = list[j], list[i]
    return true
end

function Model.Move(fly, from, to)
    local list = fly.entries
    if not list[from] then return false end
    local e = tremove(list, from)
    tinsert(list, clampPos(to, #list), e)
    return true
end

function Model.Visible(fly, have, hide)
    local out = {}
    for i, e in ipairs(fly.entries) do
        if not (hide and have and have(e) == false) then out[#out + 1] = i end
    end
    return out
end

function Model.WouldDissolve(fly, i, have, hide)
    local left = 0
    for j, e in ipairs(fly.entries) do
        if j ~= i and not (hide and have and have(e) == false) then left = left + 1 end
    end
    return left <= 1
end

function Model.Remove(fly, i, have, hide)
    if not fly.entries[i] then return nil, false end
    local dissolve = Model.WouldDissolve(fly, i, have, hide)
    local removed = tremove(fly.entries, i)
    return removed, dissolve
end

function Model.SetKey(fly, i, key)
    local list = fly.entries
    if not list[i] then return nil end
    local prev
    if key ~= nil then
        for j, e in ipairs(list) do
            if j ~= i and e.key == key then e.key = nil; prev = j end
        end
    end
    list[i].key = key
    return prev
end

-- 同一法術的各等級（rankOf 給同一個 group）依等級排，但只在它們本來佔的那幾格之間換，
-- 其他格一動都不動 —— 玩家背熟的 1／2／3 不會因為學了新等級整排洗牌
function Model.SortRanks(fly, rankOf)
    local list = fly.entries
    local groups, order = {}, {}
    for i, e in ipairs(list) do
        local g, r = rankOf(e)
        if g ~= nil then
            local grp = groups[g]
            if not grp then grp = {}; groups[g] = grp; order[#order + 1] = g end
            grp[#grp + 1] = { pos = i, e = e, r = r, seq = #grp + 1 }
        end
    end
    local changed = false
    for _, g in ipairs(order) do
        local grp = groups[g]
        if #grp > 1 then
            local sorted = {}
            for k, it in ipairs(grp) do sorted[k] = it end
            tsort(sorted, function(a, b)
                local ra, rb = a.r, b.r
                if ra ~= nil and rb ~= nil and ra ~= rb then return ra < rb end
                if (ra == nil) ~= (rb == nil) then return ra ~= nil end   -- 有等級的排前面
                local ia, ib = a.e.id, b.e.id
                if type(ia) == type(ib) and ia ~= ib then return ia < ib end
                return a.seq < b.seq                                      -- 穩定
            end)
            for k, it in ipairs(grp) do
                if list[it.pos] ~= sorted[k].e then changed = true end
                list[it.pos] = sorted[k].e
            end
        end
    end
    return changed
end

function Model.Dedupe(fly, base)
    local list, removed, i = fly.entries, 0, 2
    while i <= #list do
        if Model.Find(list, list[i], base, nil) < i then
            tremove(list, i); removed = removed + 1
        else
            i = i + 1
        end
    end
    return removed
end

-- 法術身分校正（決策 H-2）：存檔與施放一律用基礎法術。舊存檔裡可能是變身後的編號（覆蓋狀態中拖進來的）——
-- 那不是版本遷移，是資料清洗：已經是基礎的不動，base 拿不到資料（回 nil 或原值）也不動，所以重跑幾次都一樣。
-- 換完可能跟清單裡原本的基礎那顆重複（玩家把 A 和變身後的 B 都放進來過）：照 Dedupe 留前面那顆
local function CanonOne(e, base)
    if type(e) ~= "table" or e.kind ~= "spell" or type(e.id) ~= "number" then return false end
    local b = base(e.id)
    if type(b) == "number" and b > 0 and b == b and b ~= e.id then e.id = b; return true end
    return false
end

function Model.Canon(fly, base)
    if type(base) ~= "function" or type(fly) ~= "table" then return false end
    local changed = CanonOne(fly.main, base)
    for _, e in ipairs(type(fly.entries) == "table" and fly.entries or {}) do
        if CanonOne(e, base) then changed = true end
    end
    if changed and type(fly.entries) == "table" then Model.Dedupe(fly) end
    return changed
end

-- 存檔來的資料：欄位型別不對就丟、超過上限就截。
-- 只剩一顆的 flyout 沒有意義（等於普通按鈕），回 false 讓呼叫端刪掉整筆
function Model.Normalize(fly, base)
    if type(fly) ~= "table" then return false end
    if type(fly.entries) ~= "table" then return false end
    if not Model.Valid(fly.main) then return false end
    fly.main = Model.Copy(fly.main)
    -- 手改壞的存檔可能有洞（{ nil, e }）：照數字鍵排序收，不用 ipairs（遇到洞就停，審查 邏輯 低-6）
    local keys = {}
    for k in pairs(fly.entries) do
        if type(k) == "number" and k >= 1 and k % 1 == 0 then keys[#keys + 1] = k end
    end
    tsort(keys)
    local clean = {}
    for _, k in ipairs(keys) do
        local e = fly.entries[k]
        if Model.Valid(e) and #clean < Model.MAX then
            local c = Model.Copy(e, true)
            if type(c.key) ~= "string" or c.key == "" then c.key = nil end
            if c.kind ~= "macro" or type(c.text) ~= "string" then
                c.text = (c.kind == "macro") and "" or nil
            end
            clean[#clean + 1] = c
        end
    end
    fly.entries = clean
    if fly.main.kind == "macro" and type(fly.main.text) ~= "string" then fly.main.text = "" end
    if type(fly.slot) ~= "number" then fly.slot = nil end
    if base then Model.Canon(fly, base) end
    Model.Dedupe(fly)
    -- 同一個鍵只屬於一顆：後面的讓出
    local seen = {}
    for _, e in ipairs(clean) do
        if e.key then
            if seen[e.key] then e.key = nil else seen[e.key] = true end
        end
    end
    if fly.auto then return true end          -- 自動 flyout 的內容執行期才填，空的也合法
    return #fly.entries >= 2
end
