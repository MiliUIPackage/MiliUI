------------------------------------------------------------
-- ★純邏輯：自動 flyout 的分類、排序、發牌、預設名稱、宿主巨集的識別行
--
-- ⚠⚠ 這支**不得呼叫任何 WoW API**（Tests/Auto_test.lua 用純 Lua 環境載入）。
--   物品的分類、等級、使用法術、玩家等級全部由 Modules/Auto.lua 查好，包成普通 table 傳進來。
--
-- 為什麼拆成純函式：「這個物品算食物還是飲料」「十二格怎麼分給三種成分」「巨集還認不認得出來」
-- 這幾個判斷錯了，玩家看到的只是「選單裡少了一樣」——不報錯、事後也重現不了，只能離線先釘死。
--
-- 種類代號（存檔 fly.auto、斜線指令、巨集識別行共用；永遠英文）
--   內建  food drink potion elixir flask scroll bandage   ── 物品（消耗品分類＋子分類）
--         portal teleport                                 ── 法師（從遊戲內建的兩組 flyout 讀法術）
--   成分  c<n>  其他有使用效果的消耗品子分類（自訂組合才用得到；n＝子分類編號）
--   自訂  mix<n>  自訂組合（帳號層 db.mixes.list，最多 7 個）
--
-- 公開
--   R.ITEM_KINDS / R.MAGE_KINDS / R.BUILTIN（依顯示順序）/ R.MAX_MIXES / R.MAX_NAME
--   R.SUB                            消耗品子分類編號（Enum.ItemConsumableSubclass；正式服的值，wiki 確認過）
--   R.EXTRA_SUBS                     自訂組合可多勾的子分類（內建種類沒涵蓋到的）
--   R.IsBuiltin(code) / R.IsMix(code) / R.IsMage(code) / R.IsPart(code)
--   R.Classify(info) → 成分代號|nil  info = { classID, subClassID, drink（使用法術是喝水的那類）, hasUse }
--   R.Fits(info, level) → bool       需求等級不高於角色等級
--   R.Less(a, b) → bool              排序：物品等級高 → 需求等級高 → 編號大
--   R.Deal(parts, byPart, max?) → { info… }   自訂組合：輪流發牌、再依勾選順序把同成分排在一起
--   R.DefaultName(names, max?) → s   一種＝它；兩種且放得下＝「甲/乙」；其餘＝「甲 +N」；上限 16 字（不切壞 UTF-8）
--   R.Utf8Len(s) / R.Utf8Sub(s, n)
--   R.MixKey(parts) → s              成分集合的身分（勾一樣的組合不重複建）
--   R.Body(code) → 巨集內文           一行識別註解
--   R.Parse(body) → code|nil         從巨集內文認回種類（只看第一行；玩家在後面加東西也認得）
--   R.MacroName(base, taken) → s     被佔用就接「 2」「 3」…（巨集名稱上限 16 字）
--   R.SameIds(a, b) → bool
--   R.Bodies(list) → { [名稱] = { [內文] = 幾支 } }   巨集快照（地雷 2）
--   R.MacroEdits(before, after) → { {name, old, new}… }   同名底下剛好少一種內文、多一種內文＝改了內文
--   R.SpellOrder(flyouts) → { spellID… }   法師兩組：自己陣營那組（known）排前面、只列學會的、去重
------------------------------------------------------------
local _, ns = ...

local R = {}
ns.AutoRules = R

local type, ipairs, pairs, tostring, tonumber = type, ipairs, pairs, tostring, tonumber
local tsort, concat = table.sort, table.concat
local match, gmatch, sub, byte = string.match, string.gmatch, string.sub, string.byte

R.ITEM_KINDS = { "food", "drink", "potion", "elixir", "flask", "scroll", "bandage" }
R.MAGE_KINDS = { "portal", "teleport" }
R.BUILTIN = { "food", "drink", "potion", "elixir", "flask", "scroll", "bandage", "portal", "teleport" }
R.MAX_MIXES = 7
R.MAX_NAME = 16
R.MARKER = "#mfly:"

-- 消耗品（classID 0）的子分類。scroll 在正式服是「廢棄」的子分類 4，現行版本的卷軸多半被歸在「其他」——
-- 照分類判斷就是會空著（DESIGN §11）；不靠物品名稱猜，猜錯比空著更糟
R.CONSUMABLE = 0
R.SUB = { potion = 1, elixir = 2, flask = 3, scroll = 4, fooddrink = 5, bandage = 7 }
-- 內建種類沒涵蓋到的子分類：爆裂物與裝置 0、物品強化 6、其他 8、凡圖斯符文 9、輔助珍品 10、戰鬥珍品 11
R.EXTRA_SUBS = { 0, 6, 8, 9, 10, 11 }

local BUILTIN_SET, MAGE_SET = {}, {}
for _, k in ipairs(R.BUILTIN) do BUILTIN_SET[k] = true end
for _, k in ipairs(R.MAGE_KINDS) do MAGE_SET[k] = true end
local EXTRA_SET = {}
for _, n in ipairs(R.EXTRA_SUBS) do EXTRA_SET["c" .. n] = true end

local BY_SUB = {}
for kind, n in pairs(R.SUB) do BY_SUB[n] = kind end

function R.IsBuiltin(code) return BUILTIN_SET[code] == true end
function R.IsMage(code) return MAGE_SET[code] == true end
function R.IsMix(code) return type(code) == "string" and match(code, "^mix%d+$") ~= nil end
function R.IsPart(code) return BUILTIN_SET[code] == true or EXTRA_SET[code] == true end

------------------------------------------------------------
-- 分類與排序
------------------------------------------------------------
function R.Classify(info)
    if type(info) ~= "table" or info.classID ~= R.CONSUMABLE then return nil end
    local kind = BY_SUB[info.subClassID]
    if kind == "fooddrink" then return info.drink and "drink" or "food" end
    if kind then return kind end
    -- 其他子分類只收「按了會做事」的（沒有使用效果的是材料、任務物品之類）
    if info.hasUse and EXTRA_SET["c" .. tostring(info.subClassID)] then return "c" .. info.subClassID end
    return nil
end

function R.Fits(info, level)
    local req = info and tonumber(info.reqLevel) or 0
    return not level or req <= level
end

function R.Less(a, b)
    local ia, ib = a.ilvl or 0, b.ilvl or 0
    if ia ~= ib then return ia > ib end
    local ra, rb = a.reqLevel or 0, b.reqLevel or 0
    if ra ~= rb then return ra > rb end
    return (a.id or 0) > (b.id or 0)
end

-- parts：勾選順序；byPart[成分] = { info… }（已排好序）
-- 先輪流發牌（每一輪每種各拿一張，直到滿或都拿完），再照勾選順序把同成分的排在一起
function R.Deal(parts, byPart, max)
    max = max or 12
    local take, idx, total = {}, {}, 0
    for _, p in ipairs(parts) do take[p] = 0; idx[p] = 0 end
    local progress = true
    while total < max and progress do
        progress = false
        for _, p in ipairs(parts) do
            local list = byPart[p]
            if total < max and list and take[p] < #list then
                take[p] = take[p] + 1
                total = total + 1
                progress = true
            end
        end
    end
    -- 同一樣東西被兩種成分都收到（藥水同時勾了「藥水」與某個子分類）只留第一次
    local out, seen = {}, {}
    for _, p in ipairs(parts) do
        local list = byPart[p] or {}
        for i = 1, take[p] do
            local it = list[i]
            local key = (it.kind or "item") .. ":" .. tostring(it.id)
            if not seen[key] then seen[key] = true; out[#out + 1] = it end
        end
    end
    return out
end

------------------------------------------------------------
-- 名稱
------------------------------------------------------------
function R.Utf8Len(s)
    local n = 0
    for _ in gmatch(s or "", "[^\128-\191]") do n = n + 1 end
    return n
end

-- 前 n 個字（UTF-8 字元）；不會切在多位元組字的中間
function R.Utf8Sub(s, n)
    s = s or ""
    if n <= 0 then return "" end
    local count, i, len = 0, 1, #s
    while i <= len do
        local c = byte(s, i)
        local w = (c >= 240 and 4) or (c >= 224 and 3) or (c >= 192 and 2) or 1
        count = count + 1
        if count > n then return sub(s, 1, i - 1) end
        i = i + w
    end
    return s
end

function R.DefaultName(names, max)
    max = max or R.MAX_NAME
    local n = #names
    if n == 0 then return "" end
    local out
    if n == 1 then
        out = names[1]
    elseif n == 2 and R.Utf8Len(names[1]) + R.Utf8Len(names[2]) + 1 <= max then
        out = names[1] .. "/" .. names[2]
    else
        local tail = " +" .. (n - 1)
        out = R.Utf8Sub(names[1], max - #tail) .. tail
    end
    return R.Utf8Sub(out, max)
end

function R.MixKey(parts)
    local copy = {}
    for i, p in ipairs(parts) do copy[i] = p end
    tsort(copy)
    return concat(copy, "+")
end

------------------------------------------------------------
-- 宿主巨集
------------------------------------------------------------
function R.Body(code)
    return R.MARKER .. code
end

function R.Parse(body)
    if type(body) ~= "string" then return nil end
    local first = match(body, "^([^\n]*)")
    return first and match(first, "^#mfly:([%w_]+)%s*$") or nil
end

function R.MacroName(base, taken)
    base = R.Utf8Sub(base or "", R.MAX_NAME)
    if base == "" then base = "?" end
    if not taken[base] then return base end
    for i = 2, 99 do
        local tail = " " .. i
        local name = R.Utf8Sub(base, R.MAX_NAME - #tail) .. tail
        if not taken[name] then return name end
    end
    return base
end

function R.SameIds(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

------------------------------------------------------------
-- 巨集改了內文（地雷 2）：flyout 記的是「名稱＋內文」，玩家在巨集視窗改內文之後就對不上了。
-- 比對前後兩份快照：同一個名稱底下剛好少了一種內文、多了一種內文 ⇒ 那支被改了，存檔跟著換。
-- 少兩種多兩種（同名的好幾支一起改）分不出誰是誰，寧可不動
------------------------------------------------------------
function R.Bodies(list)
    local out = {}
    for _, m in ipairs(list) do
        if m.name and m.body then
            local t = out[m.name] or {}
            out[m.name] = t
            t[m.body] = (t[m.body] or 0) + 1
        end
    end
    return out
end

function R.MacroEdits(before, after)
    local edits = {}
    for name, old in pairs(before) do
        local new = after[name]
        if new then
            local gone, came = {}, {}
            for body, n in pairs(old) do
                if (new[body] or 0) < n then gone[#gone + 1] = body end
            end
            for body, n in pairs(new) do
                if (old[body] or 0) < n then came[#came + 1] = body end
            end
            if #gone == 1 and #came == 1 then
                edits[#edits + 1] = { name = name, old = gone[1], new = came[1] }
            end
        end
    end
    tsort(edits, function(a, b) return a.name < b.name end)
    return edits
end

-- flyouts＝{ { known, slots = { { spellID, known }… } }… }（遊戲內建兩組 flyout 的資料）
function R.SpellOrder(flyouts)
    local ordered = {}
    for _, fl in ipairs(flyouts) do if fl.known then ordered[#ordered + 1] = fl end end
    for _, fl in ipairs(flyouts) do if not fl.known then ordered[#ordered + 1] = fl end end
    local out, seen = {}, {}
    for _, fl in ipairs(ordered) do
        for _, s in ipairs(fl.slots or {}) do
            if s.known and s.spellID and not seen[s.spellID] then
                seen[s.spellID] = true
                out[#out + 1] = s.spellID
            end
        end
    end
    return out
end
