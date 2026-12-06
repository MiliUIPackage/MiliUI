------------------------------------------------------------
-- Core/DB.lua（啟用設定檔時的補預設值＋列版面健檢）的離線測試（不進 TOC）
--
--   lua AddOns/MiliUI_Tooltip/Tests/DB_test.lua
--
-- 覆蓋（2026-12-06 玩家回報：舊版排版拖過的職業、成就點數、所在區域，重載後跳回預設位置）：
-- 拖過的列版面重載兩次都留在原位（往前併列、拖空刪列、拖短的列）；NPC 同理；
-- 全新設定檔照預設列；存檔列裡沒有的新元素照預設列號補進去且只出現一次；
-- 元素設定（字串鍵）缺的欄位照樣補。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local H = dofile(here .. "/helpers.lua")
H.here = here
local check, eq = H.check, H.eq

local function Setup()
    local env = H.Env({
        UnitName = function() return "Test" end,
        GetRealmName = function() return "Realm" end,
    })
    env.tremove, env.tinsert = table.remove, table.insert
    local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
    H.Load(env, ns, "Libs/MiliUIDB.lua")
    H.Load(env, ns, "Core/DB.lua")
    return env, ns
end

local function Rows(el)
    local out = {}
    for r, row in ipairs(el) do out[r] = table.concat(row, ",") end
    return table.concat(out, " | ")
end

local function Remove(el, key)
    for _, row in ipairs(el) do
        for i = #row, 1, -1 do if row[i] == key then table.remove(row, i) end end
    end
    for r = #el, 1, -1 do if #el[r] == 0 then table.remove(el, r) end end
end

local function RowOf(el, key)
    for r, row in ipairs(el) do
        for _, k in ipairs(row) do if k == key then return r end end
    end
end

local function Count(el, key)
    local n = 0
    for _, row in ipairs(el) do
        for _, k in ipairs(row) do if k == key then n = n + 1 end end
    end
    return n
end

-- 存一份「拖過」的設定檔，啟用兩次（＝重載兩次），回傳啟用前後的列版面
local function Reload(edit, kind)
    local env, ns = Setup()
    local p = ns.DB.ProfileDefaults()
    edit(p.unit[kind or "player"].elements)
    local before = Rows(p.unit[kind or "player"].elements)
    env.MiliUI_Tooltip_DB = { profiles = { Default = p } }
    ns.DB.Activate("Default")
    ns.DB.Activate("Default")
    return before, Rows(p.unit[kind or "player"].elements), p
end

-- 1. 成就點數、所在區域往前併進裝等那一列（第 7、8 列被拖空刪掉）
do
    local before, after = Reload(function(el)
        el.zone.enable = true
        Remove(el, "achievementPoints"); Remove(el, "zone")
        for _, row in ipairs(el) do
            if row[1] == "itemLevel" then
                table.insert(row, "achievementPoints"); table.insert(row, "zone")
            end
        end
    end)
    eq("併列：重載後版面不變", after, before)
end

-- 2. 職業拖到名字那一列，第三列被拖短到只剩三塊、拖走的自成新列
do
    local before, after = Reload(function(el)
        Remove(el, "className")
        table.insert(el[1], 9, "className")
        for _, k in ipairs({ "gender", "isPlayer", "role", "moveSpeed" }) do Remove(el, k) end
        table.insert(el, { "gender", "isPlayer", "role", "moveSpeed" })
    end)
    eq("拖短的列：重載後版面不變", after, before)
end

-- 3. 列內換順序（長度不變）本來就沒事，順便守住
do
    local before, after = Reload(function(el)
        local row = el[3]
        table.remove(row, 5)                -- className
        table.insert(row, 1, "className")
    end)
    eq("列內換順序：重載後版面不變", after, before)
end

-- 4. NPC 也一樣
do
    local before, after = Reload(function(el)
        local last = el[#el]
        local key = last[#last]
        Remove(el, key)
        table.insert(el[1], 1, key)
    end, "npc")
    eq("NPC：重載後版面不變", after, before)
end

-- 5. 全新設定檔（空表）照預設列
do
    local env, ns = Setup()
    local p = {}
    env.MiliUI_Tooltip_DB = { profiles = { Default = p } }
    ns.DB.Activate("Default")
    local def = ns.DB.BuildDefaults().unit
    eq("全新：玩家列＝預設", Rows(p.unit.player.elements), Rows(def.player.elements))
    eq("全新：NPC 列＝預設", Rows(p.unit.npc.elements), Rows(def.npc.elements))
end

-- 6. 存檔列裡沒有的元素（新版本才加的）：補進預設那一列、只出現一次；元素設定也補上
do
    local _, _, p = Reload(function(el)
        Remove(el, "mount")
        el.mount = nil
    end)
    local el = p.unit.player.elements
    eq("新元素：出現一次", Count(el, "mount"), 1)
    eq("新元素：落在預設列號", RowOf(el, "mount"), 4)
    check("新元素：設定補上", type(el.mount) == "table" and el.mount.enable == true)
end

-- 7. 元素設定（字串鍵）缺的欄位照樣補，玩家改過的不動
do
    local _, _, p = Reload(function(el)
        el.zone.color = nil
        el.zone.enable = true
    end)
    local zone = p.unit.player.elements.zone
    eq("字串鍵：缺的補回預設", zone.color, "ffffff")
    eq("字串鍵：改過的不動", zone.enable, true)
end

H.finish("DB_test")
