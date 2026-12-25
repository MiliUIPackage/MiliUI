---@class Cell
local Cell = select(2, ...)
local L = Cell.L
---@class CellFuncs
local F = Cell.funcs
---@type CellIndicatorFuncs
local I = Cell.iFuncs

Cell.vars.playerFaction = UnitFactionGroup("player")

-------------------------------------------------
-- game version
-------------------------------------------------
Cell.isAsian = LOCALE_zhCN or LOCALE_zhTW or LOCALE_koKR

-- 2026-08-11: this fork is RETAIL ONLY. Every Classic support file (TOCs, Core_*,
-- UnitButton_*, per-flavour defaults and loaders) has been deleted; the flavour flags are
-- pinned so the ~156 remaining `if Cell.isVanilla ...` branches are unreachable dead code
-- rather than a live code path nobody tests. Fold them out opportunistically when touching
-- the surrounding code -- do NOT reintroduce a Classic branch.
Cell.isRetail = true
Cell.isVanilla = false
Cell.isTBC = false
Cell.isWrath = false
Cell.isCata = false
Cell.isMists = false

-- fix from MiliUI: 《魔獸世界：永恆》（WoW Forever，遊戲型別 camelot）。它跟正式服是同一套 Mainline
-- 程式碼、同一套 12.1 秘密值與戰鬥封鎖規則，所以照樣走 isRetail 這條路；差別只在遊戲內容
-- （1.x 世界、九職、沒有專精、法術每一階各有 spellID、角色有姓氏沒伺服器）。WOW_PROJECT_CAMELOT
-- 只在永恆客戶端定義，正式服是 nil。⚠ 不要用 GetBuildInfo 或 Interface 版本判永恆：它的 build 是
-- 1.60.1／16001，任何「build >= 12xxxx 才算 Midnight」的寫法在永恆都會誤判成舊客戶端。
-- 永恆專屬的分流一律讀這個旗標；詳見 .claude/notes/wow-forever-vs-retail-api.md、wow-cell-neergy-fork.md。
Cell.isForever = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (WOW_PROJECT_FOREVER ~= nil and WOW_PROJECT_ID == WOW_PROJECT_FOREVER) or false

-- still real version checks WITHIN retail, keep them honest
-- (永恆的 build 是 1.60.1，但秘密值規則跟 Midnight 一樣，直接算 Midnight；正式服這行跟原本等價)
Cell.isMidnight = Cell.isForever or select(4, GetBuildInfo()) >= 120000
Cell.isTWW = LE_EXPANSION_LEVEL_CURRENT == LE_EXPANSION_WAR_WITHIN

-------------------------------------------------
-- 12.0+ API compatibility shims
-------------------------------------------------
-- IsEncounterInProgress moved to C_InstanceEncounter namespace in 12.0
if not IsEncounterInProgress and C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress then
    IsEncounterInProgress = C_InstanceEncounter.IsEncounterInProgress
end

if Cell.isRetail then
    Cell.flavor = "retail"
elseif Cell.isMists then
    Cell.flavor = "mists"
elseif Cell.isCata then
    Cell.flavor = "cata"
elseif Cell.isWrath then
    Cell.flavor = "wrath"
elseif Cell.isTBC then
    Cell.flavor = "tbc"
elseif Cell.isVanilla then
    Cell.flavor = "vanilla"
end

-------------------------------------------------
-- class
-------------------------------------------------
local localizedClass
if Cell.isRetail then
    localizedClass = LocalizedClassList()
else
    localizedClass = {}
    FillLocalizedClassList(localizedClass)
end

local sortedClasses = {}
local classFileToID = {}
local classIDToFile = {}

do
    -- WARRIOR = 1,
    -- PALADIN = 2,
    -- HUNTER = 3,
    -- ROGUE = 4,
    -- PRIEST = 5,
    -- DEATHKNIGHT = 6,
    -- SHAMAN = 7,
    -- MAGE = 8,
    -- WARLOCK = 9,
    -- MONK = 10,
    -- DRUID = 11,
    -- DEMONHUNTER = 12,
    -- EVOKER = 13,
    --! GetNumClasses returns the highest class ID (NOT IN CLASSIC)
    local highestClassID = GetNumClasses()
    if highestClassID < 11 then highestClassID = 11 end
    for i = 1, highestClassID do
        local classFile, classID = select(2, GetClassInfo(i))
        if classFile and classID == i then
            tinsert(sortedClasses, classFile)
            classFileToID[classFile] = i
            classIDToFile[i] = classFile
        end
    end
    sort(sortedClasses)
end

function F.GetClassID(classFile)
    return classFileToID[classFile]
end

function F.GetLocalizedClassName(classFileOrID)
    if type(classFileOrID) == "string" then
        return localizedClass[classFileOrID] or classFileOrID
    elseif type(classFileOrID) == "number" and classIDToFile[classFileOrID] then
        return localizedClass[classIDToFile[classFileOrID]] or classFileOrID
    end
    return ""
end

function F.IterateClasses()
    local i = 0
    return function()
        i = i + 1
        if i <= GetNumClasses() then
            return sortedClasses[i], classFileToID[sortedClasses[i]], i
        end
    end
end

function F.GetSortedClasses()
    return F.Copy(sortedClasses)
end

-------------------------------------------------
-- Classic
-------------------------------------------------
if Cell.isCata then
    function F.GetActiveTalentInfo()
        local which = GetActiveTalentGroup() == 1 and L["Primary Talents"] or L["Secondary Talents"]
        return which, Cell.vars.playerSpecIcon, Cell.vars.playerSpecName
    end

elseif Cell.isWrath or Cell.isTBC or Cell.isVanilla then
    function F.GetActiveTalentInfo()
        local which = GetActiveTalentGroup() == 1 and L["Primary Talents"] or L["Secondary Talents"]

        local maxPoints = 0
        local specName, specIcon, specFileName

        for i = 1, GetNumTalentTabs() do
            local id, name, description, icon, pointsSpent, background = GetTalentTabInfo(i)
            if pointsSpent > maxPoints then
                maxPoints = pointsSpent
                specIcon = icon
                specName = name
            -- elseif pointsSpent == maxPoints then
            --     specIcon = 132148
            end
        end

        return which, specIcon or 134400, specName or L["No Spec"]
    end
end

-- local specRoles = {
--     ["DeathKnightBlood"] = "DAMAGER",
--     ["DeathKnightFrost"] = "TANK",
--     ["DeathKnightUnholy"] = "DAMAGER",

--     ["DruidRestoration"] = "HEALER",
--     ["DruidBalance"] = "DAMAGER",
--     -- ["DruidFeralCombat"] = nil,

--     ["HunterBeastMastery"] = "DAMAGER",
--     ["HunterSurvival"] = "DAMAGER",
--     ["HunterMarksmanship"] = "DAMAGER",

--     ["MageFrost"] = "DAMAGER",
--     ["MageArcane"] = "DAMAGER",
--     ["MageFire"] = "DAMAGER",

--     ["PaladinHoly"] = "HEALER",
--     ["PaladinCombat"] = "DAMAGER",
--     ["PaladinProtection"] = "TANK",

--     ["PriestShadow"] = "DAMAGER",
--     ["PriestHoly"] = "HEALER",
--     ["PriestDiscipline"] = "HEALER",

--     ["RogueCombat"] = "DAMAGER",
--     ["RogueSubtlety"] = "DAMAGER",
--     ["RogueAssassination"] = "DAMAGER",

--     ["ShamanElementalCombat"] = "DAMAGER",
--     ["ShamanEnhancement"] = "DAMAGER",
--     ["ShamanRestoration"] = "HEALER",

--     ["WarlockSummoning"] = "DAMAGER",
--     ["WarlockDestruction"] = "DAMAGER",
--     ["WarlockCurses"] = "DAMAGER",

--     ["WarriorArms"] = "DAMAGER",
--     ["WarriorFury"] = "DAMAGER",
--     ["WarriorProtection"] = "TANK",
-- }

-- function F.GetPlayerRole()

-- end

-------------------------------------------------
-- color
-------------------------------------------------
function F.ConvertRGB(r, g, b, desaturation)
    if not desaturation then desaturation = 1 end
    r = r / 255 * desaturation
    g = g / 255 * desaturation
    b = b / 255 * desaturation
    return r, g, b
end

function F.ConvertRGB_256(r, g, b)
    return floor(r * 255), floor(g * 255), floor(b * 255)
end

function F.ConvertRGBToHEX(r, g, b)
    local result = ""

    for key, value in pairs({r, g, b}) do
        local hex = ""

        while(value > 0)do
            local index = math.fmod(value, 16) + 1
            value = math.floor(value / 16)
            hex = string.sub("0123456789ABCDEF", index, index) .. hex
        end

        if(string.len(hex) == 0)then
            hex = "00"

        elseif(string.len(hex) == 1)then
            hex = "0" .. hex
        end

        result = result .. hex
    end

    return result
end

function F.ConvertHEXToRGB(hex)
    hex = hex:gsub("#","")
    return tonumber("0x"..hex:sub(1,2)), tonumber("0x"..hex:sub(3,4)), tonumber("0x"..hex:sub(5,6))
end

-- https://wowpedia.fandom.com/wiki/ColorGradient
-- function F.ColorGradient(perc, r1,g1,b1, r2,g2,b2, r3,g3,b3)
--     perc = perc or 1
--     if perc >= 1 then
--         return r3, g3, b3
--     elseif perc <= 0 then
--         return r1, g1, b1
--     end

--     local segment, relperc = math.modf(perc * 2)
--     local rr1, rg1, rb1, rr2, rg2, rb2 = select((segment * 3) + 1, r1,g1,b1, r2,g2,b2, r3,g3,b3)

--     return rr1 + (rr2 - rr1) * relperc, rg1 + (rg2 - rg1) * relperc, rb1 + (rb2 - rb1) * relperc
-- end

function F.ColorGradient(perc, c1, c2, c3, lowBound, highBound)
    local r1, g1, b1 = c1[1], c1[2], c1[3]
    local r2, g2, b2 = c2[1], c2[2], c2[3]
    local r3, g3, b3 = c3[1], c3[2], c3[3]

    lowBound = lowBound or 0
    highBound = highBound or 1
    perc = perc or 1

    if perc >= highBound then
        return r3, g3, b3
    elseif perc <= lowBound then
        return r1, g1, b1
    end

    perc = (perc - lowBound) / (highBound - lowBound)

    local segment, relperc = math.modf(perc * 2)
    local rr1, rg1, rb1, rr2, rg2, rb2 = select((segment * 3) + 1, r1,g1,b1, r2,g2,b2, r3,g3,b3)

    return rr1 + (rr2 - rr1) * relperc, rg1 + (rg2 - rg1) * relperc, rb1 + (rb2 - rb1) * relperc
end

function F.ColorThreshold(perc, c1, c2, c3, lowBound, highBound, useThresholdColor)
    if useThresholdColor then
        return F.ColorGradient(perc, c1, c2, c3, lowBound, highBound)
    end

    lowBound = lowBound or 0
    highBound = highBound or 1
    perc = perc or 1

    if perc >= highBound then
        return c3[1], c3[2], c3[3]
    elseif perc >= lowBound then
        return c2[1], c2[2], c2[3]
    else
        return c1[1], c1[2], c1[3]
    end
end

--! From ColorPickerAdvanced by Feyawen-Llane
--[[ Convert RGB to HSV ---------------------------------------------------
    Inputs:
        r = Red [0, 1]
        g = Green [0, 1]
        b = Blue [0, 1]
    Outputs:
        H = Hue [0, 360]
        S = Saturation [0, 1]
        B = Brightness [0, 1]
]]--
function F.ConvertRGBToHSB(r, g, b)
    local colorMax = max(max(r, g), b)
    local colorMin = min(min(r, g), b)
    local delta = colorMax - colorMin
    local H, S, B

    -- WoW's LUA doesn't handle floating point numbers very well (Somehow 1.000000 != 1.000000   WTF?)
    -- So we do this weird conversion of, Number to String back to Number, to make the IF..THEN work correctly!
    colorMax = tonumber(format("%f", colorMax))
    r = tonumber(format("%f", r))
    g = tonumber(format("%f", g))
    b = tonumber(format("%f", b))

    if (delta > 0) then
        if (colorMax == r) then
            H = 60 * (((g - b) / delta) % 6)
        elseif (colorMax == g) then
            H = 60 * (((b - r) / delta) + 2)
        elseif (colorMax == b) then
            H = 60 * (((r - g) / delta) + 4)
        end

        if (colorMax > 0) then
            S = delta / colorMax
        else
            S = 0
        end

        B = colorMax
    else
        H = 0
        S = 0
        B = colorMax
    end

    if (H < 0) then
        H = H + 360
    end

    return H, S, B
end

--[[ Convert HSB to RGB ---------------------------------------------------
    Inputs:
        h = Hue [0, 360]
        s = Saturation [0, 1]
        b = Brightness [0, 1]
    Outputs:
        R = Red [0,1]
        G = Green [0,1]
        B = Blue [0,1]
]]--
function F.ConvertHSBToRGB(h, s, b)
    local chroma = b * s
    local prime = (h / 60) % 6
    local X = chroma * (1 - abs((prime % 2) - 1))
    local M = b - chroma
    local R, G, B

    if (0 <= prime) and (prime < 1) then
        R = chroma
        G = X
        B = 0
    elseif (1 <= prime) and (prime < 2) then
        R = X
        G = chroma
        B = 0
    elseif (2 <= prime) and (prime < 3) then
        R = 0
        G = chroma
        B = X
    elseif (3 <= prime) and (prime < 4) then
        R = 0
        G = X
        B = chroma
    elseif (4 <= prime) and (prime < 5) then
        R = X
        G = 0
        B = chroma
    elseif (5 <= prime) and (prime < 6) then
        R = chroma
        G = 0
        B = X
    else
        R = 0
        G = 0
        B = 0
    end

    R = R + M
    G = G + M
    B =  B + M

    return R, G, B
end

function F.InvertColor(r, g, b)
    return 1 - r, 1 - g, 1 - b
end

-------------------------------------------------
-- number
-------------------------------------------------
function F.Round(num, numDecimalPlaces)
    if numDecimalPlaces and numDecimalPlaces >= 0 then
        local mult = 10 ^ numDecimalPlaces
        num = num * mult
        if num >= 0 then
            return floor(num + 0.5) / mult
        else
            return ceil(num - 0.5) / mult
        end
    end

    if num >= 0 then
        return floor(num + 0.5)
    else
        return ceil(num - 0.5)
    end
end

local symbol_1K, symbol_10K, symbol_1B
if LOCALE_zhCN then
    symbol_1K, symbol_10K, symbol_1B = "千", "万", "亿"
elseif LOCALE_zhTW then
    symbol_1K, symbol_10K, symbol_1B = "千", "萬", "億"
elseif LOCALE_koKR then
    symbol_1K, symbol_10K, symbol_1B = "천", "만", "억"
end

local abs = math.abs

if Cell.isAsian then
    function F.FormatNumber(n)
        if abs(n) >= 100000000 then
            return F.Round(n / 100000000, 2) .. symbol_1B
        elseif abs(n) >= 10000 then
            return F.Round(n / 10000, 1) .. symbol_10K
        else
            return n
        end
    end
else
    function F.FormatNumber(n)
        if abs(n) >= 1000000000 then
            return F.Round(n / 1000000000, 2) .. "B"
        elseif abs(n) >= 1000000 then
            return F.Round(n / 1000000, 2) .. "M"
        elseif abs(n) >= 1000 then
            return F.Round(n / 1000, 1) .. "K"
        else
            return n
        end
    end
end

-------------------------------------------------
-- string
-------------------------------------------------
function F.UpperFirst(str, lowerOthers)
    if lowerOthers then
        str = strlower(str)
    end
    return (str:gsub("^%l", string.upper))
end

function F.SplitToNumber(sep, str)
    if not str then return end

    local ret = {strsplit(sep, str)}
    for i, v in ipairs(ret) do
        ret[i] = tonumber(v) or ret[i] -- keep non number
    end
    return unpack(ret)
end

local function Chsize(char)
    if not char then
        return 0
    elseif char > 240 then
        return 4
    elseif char > 225 then
        return 3
    elseif char > 192 then
        return 2
    else
        return 1
    end
end

function F.Utf8sub(str, startChar, numChars)
    if not str then return "" end
    local startIndex = 1
    while startChar > 1 do
        local char = string.byte(str, startIndex)
        startIndex = startIndex + Chsize(char)
        startChar = startChar - 1
    end

    local currentIndex = startIndex

    while numChars > 0 and currentIndex <= #str do
        local char = string.byte(str, currentIndex)
        currentIndex = currentIndex + Chsize(char)
        numChars = numChars -1
    end
    return str:sub(startIndex, currentIndex - 1)
end

function F.FitWidth(fs, text, alignment)
    fs:SetText(text)

    if fs:IsTruncated() then
        for i = 1, string.utf8len(text) do
            if strlower(alignment) == "right" then
                fs:SetText("..."..string.utf8sub(text, i))
            else
                fs:SetText(string.utf8sub(text, i).."...")
            end

            if not fs:IsTruncated() then
                break
            end
        end
    end
end

-------------------------------------------------
-- table
-------------------------------------------------
function F.Getn(t)
    local count = 0
    for _ in next, t do
        count = count + 1
    end
    return count
end

function F.GetIndex(t, e)
    for i, v in pairs(t) do
        if e == v then
            return i
        end
    end
    return nil
end

function F.GetKeys(t)
    local keys = {}
    for k in pairs(t) do
        tinsert(keys, k)
    end
    return keys
end

function F.Copy(t)
    local newTbl = {}
    for k, v in pairs(t) do
        if type(v) == "table" then
            newTbl[k] = F.Copy(v)
        else
            newTbl[k] = v
        end
    end
    return newTbl
end

-------------------------------------------------
-- fix from MiliUI: remaining-time colour bands as LISTS (buff rect / buff block)
--
-- A colours table used to hold exactly one "remaining < N%" band and one "remaining < N sec"
-- band, at two fixed slots ({enabled, threshold, colour} each; rect 2/3, block 3/4). Now
-- there can be several of each:
--     colors.timeBands = { pct = { {en, fraction, col}, ... }, sec = { {en, seconds, col}, ... } }
-- The list is the source of truth once it exists. The two old slots stay, pointing at the
-- first row of each list (or a disabled placeholder), for every reader that only knows the
-- old shape -- and a colours table WITHOUT the list (an old export, a debuff indicator, a
-- bar) reads as "one band per slot", so nothing has to be converted before it can be shown.
-- No order between rows: within a type the smaller threshold is the more urgent one, and
-- between types it is always seconds > Pandemic > percent.
-------------------------------------------------
F.TIME_BAND_MAX = 4 -- rows per type

function F.EnsureTimeBands(colors, pctIdx, secIdx)
    if type(colors) ~= "table" then return nil end
    local tb = colors.timeBands
    if type(tb) ~= "table" then
        tb = { pct = {}, sec = {} }
        if type(colors[pctIdx]) == "table" then tb.pct[1] = colors[pctIdx] end
        if type(colors[secIdx]) == "table" then tb.sec[1] = colors[secIdx] end
        colors.timeBands = tb
    end
    if type(tb.pct) ~= "table" then tb.pct = {} end
    if type(tb.sec) ~= "table" then tb.sec = {} end
    -- the old slots follow the first row (same table: a saved copy is re-linked here)
    colors[pctIdx] = tb.pct[1] or { false, 0.5, { 1, 1, 0, 1 } }
    colors[secIdx] = tb.sec[1] or { false, 3, { 1, 0, 0, 1 } }
    return tb
end

local function ActiveBands(rows, slot, default)
    local out = {}
    if type(rows) ~= "table" then rows = { slot } end
    for _, b in ipairs(rows) do
        if type(b) == "table" and b[1] and type(b[3]) == "table" then
            local thr = tonumber(b[2]) or default
            if thr > 0 then out[#out + 1] = { thr = thr, color = b[3] } end
        end
    end
    table.sort(out, function(a, b) return a.thr < b.thr end)
    return out
end

-- the ENABLED bands of each type as { thr =, color = }, smallest threshold (= most urgent) first
function F.GetTimeBands(colors, pctIdx, secIdx)
    if type(colors) ~= "table" then return {}, {} end
    local tb = type(colors.timeBands) == "table" and colors.timeBands or nil
    return ActiveBands(tb and tb.pct, colors[pctIdx], 0.5), ActiveBands(tb and tb.sec, colors[secIdx], 3)
end

function F.TContains(t, v)
    for _, value in pairs(t) do
        if value == v then return true end
    end
    return false
end

function F.TInsert(t, v)
    local i, done = 1
    repeat
        if not t[i] then
            t[i] = v
            done = true
        end
        i = i + 1
    until done
end

function F.TInsertIfNotExists(t, ...)
    local n = select("#", ...)
    if n == 0 then return end

    if n == 1 then
        local v = ...
        if not F.TContains(t, v) then
            tinsert(t, v)
        end
    else
        local values = F.ConvertTable(t, true)
        for i = 1, n do
            local v = select(i, ...)
            if not values[v] then
                tinsert(t, v)
            end
        end
        values = nil
    end

end

function F.TRemove(t, v)
    for i = #t, 1, -1 do
        if t[i] == v then
            table.remove(t, i)
        end
    end
end

function F.TMergeOverwrite(...)
    local n = select("#", ...)
    if n == 0 then return {} end

    local temp = F.Copy(...)
    for i = 2, n do
        local t = select(i, ...)
        for k, v in pairs(t) do
            temp[k] = v
        end
    end
    return temp
end

function F.RemoveElementsExceptKeys(tbl, ...)
    local keys = {}

    for i = 1, select("#", ...) do
        local k = select(i, ...)
        keys[k] = true
    end

    for k in pairs(tbl) do
        if not keys[k] then
            tbl[k] = nil
        end
    end
end

function F.RemoveElementsByKeys(tbl, ...)
    for i = 1, select("#", ...) do
        local k = select(i, ...)
        tbl[k] = nil
    end
end

function F.Sort(t, k1, order1, k2, order2, k3, order3)
    table.sort(t, function(a, b)
        if a[k1] ~= b[k1] then
            if order1 == "ascending" then
                return a[k1] < b[k1]
            else -- "descending"
                return a[k1] > b[k1]
            end
        elseif k2 and order2 and a[k2] ~= b[k2] then
            if order2 == "ascending" then
                return a[k2] < b[k2]
            else -- "descending"
                return a[k2] > b[k2]
            end
        elseif k3 and order3 and a[k3] ~= b[k3] then
            if order3 == "ascending" then
                return a[k3] < b[k3]
            else -- "descending"
                return a[k3] > b[k3]
            end
        end
    end)
end

function F.StringToTable(s, sep, convertToNum)
    local t = {}
    for i, v in pairs({string.split(sep, s)}) do
        v = strtrim(v)
        if v ~= "" then
            if convertToNum then
                v = tonumber(v)
                if v then tinsert(t, v) end
            else
                tinsert(t, v)
            end
        end
    end
    return t
end

function F.TableToString(t, sep)
    return table.concat(t, sep)
end

function F.ConvertTable(t, value)
    local temp = {}
    for k, v in ipairs(t) do
        temp[v] = value or k
    end
    return temp
end

function F.ConvertSpellTable(t, convertIdToName)
    if not convertIdToName then
        return F.ConvertTable(t)
    end

    local temp = {}
    for k, v in ipairs(t) do
        local name = F.GetSpellInfo(v)
        if name then
            temp[name] = k
        end
    end
    return temp
end

function F.ConvertSpellTable_WithColor(t, convertIdToName)
    local temp = {}
    for k, st in ipairs(t) do
        local index

        if convertIdToName then
            index = F.GetSpellInfo(st[1])
        else
            index = st[1]
        end

        if index then
            temp[index] = {k, st[2]}
        end
    end
    return temp
end

function F.ConvertSpellTable_WithClass(t)
    local temp = {}
    for class, ct in pairs(t) do
        for _, id in ipairs(ct) do
            local name = F.GetSpellInfo(id)
            if name then
                temp[id] = true
            end
        end
    end
    return temp
end

function F.ConvertSpellDurationTable(t, convertIdToName)
    local temp = {}
    for _, v in ipairs(t) do
        local id, duration = strsplit(":", v)
        local name = F.GetSpellInfo(id)
        if name then
            if convertIdToName then
                temp[name] = tonumber(duration)
            else
                temp[tonumber(id)] = tonumber(duration)
            end
        end
    end
    return temp
end

function F.ConvertSpellDurationTable_WithClass(t)
    local temp = {}
    for class, ct in pairs(t) do
        for k, v in ipairs(ct) do
            local id, duration = strsplit(":", v)
            local name, icon = F.GetSpellInfo(id)
            if name then
                temp[tonumber(id)] = {tonumber(duration), icon}
            end
        end
    end
    return temp
end

function F.CheckTableRemoved(previous, after)
    local aa = {}
    local ret = {}

    for k,v in pairs(previous) do aa[v] = true end
    for k,v in pairs(after) do aa[v] = nil end

    for k,v in pairs(previous) do
        if aa[v] then
            tinsert(ret, v)
        end
    end
    return ret
end

function F.FilterInvalidSpells(t)
    if not t then return end
    for i = #t, 1, -1 do
        local spellId
        if type(t[i]) == "number" then
            spellId = t[i]
        else -- table
            spellId = t[i][1]
        end
        if not F.GetSpellInfo(spellId) then
            tremove(t, i)
        end
    end
end

-------------------------------------------------
-- general
-------------------------------------------------
-- function F.GetRealmName()
--     return string.gsub(GetRealmName(), " ", "")
-- end

function F.UnitFullName(unit)
    if not unit or not UnitIsPlayer(unit) then return end

    -- fix from MiliUI: read UnitName directly instead of going through GetUnitName. 12.1 hands
    -- back a SECRET name and realm for players whose identity is restricted (eg. a target outside
    -- the group), and GetUnitName tests `server ~= ""` -- Blizzard's code, but running on our
    -- tainted stack, so the comparison is blamed on Cell.
    -- A full name only exists to be a lookup key (nicknames, supporters, blacklist), and a secret
    -- can never be a key, so an unreadable identity has no full name: return nil.
    local name, server = UnitName(unit)
    if not name or F.IsSecretValue(name) or F.IsSecretValue(server) then return end

    if server and server ~= "" then
        return name.."-"..server
    end

    server = GetNormalizedRealmName()
    --? server might be nil in some cases?
    if server then
        name = name.."-"..server
    end

    return name
end

-- fix from MiliUI: Cell.vars.guids / Cell.vars.names (guid / name -> unit) are shared by every
-- unit button, but a button used to erase "its" entry unconditionally when it hid or was handed
-- another unit. Entries are only (re)written when a button sees its own guid change, so whenever
-- the erasing button was not the one that wrote last, the member vanished from the map for good:
-- joining a group (the party / raid button registers the player, then the solo button hides and
-- erases it), party <-> raid conversion, a header re-sort racing the 0.5s tick. Everything
-- routed through the map then skipped that member until a reload -- the target counter never
-- showing on some frames, nicknames, guid-routed updates.
-- Erase only what is stale: an entry whose unit still is that very guid / name stays.
function F.ReleaseUnitIdentity(b)
    local guid, name = b.__unitGuid, b.__unitName
    b.__unitGuid, b.__unitName = nil, nil
    if b.isSpotlight then return end

    if guid then
        local unit = Cell.vars.guids[guid]
        local now = unit and UnitGUID(unit)
        if not (F.IsValueNonSecret(now) and now == guid) then
            Cell.vars.guids[guid] = nil
        end
    end

    if name then
        local unit = Cell.vars.names[name]
        -- same format as GetUnitName(unit, true), read directly so a secret never gets compared
        local n, server
        if unit then n, server = UnitName(unit) end
        if F.IsValueNonSecret(n) and F.IsValueNonSecret(server) and n then
            if server and server ~= "" then n = n.."-"..server end
        else
            n = nil
        end
        if n ~= name then
            Cell.vars.names[name] = nil
        end
    end
end

-- fix from MiliUI: 《魔獸世界：永恆》的角色有姓氏、沒有伺服器。UnitName 的第二個回傳在永恆是姓氏、
-- 在正式服是伺服器名 ⇒ 正式服一律回 nil；沒姓氏（NPC、空字串）也回 nil。
-- 受限單位的姓氏可能是秘密字串：只判 nil、明文才比空字串，秘密的原樣交回（串接與 SetText 都吃秘密字串）。
-- 這裡只取資料，要不要顯示由 F.AppendSurname 在畫的時候判斷。
function F.UnitSurname(unit)
    if not Cell.isForever or not unit then return end
    local _, surname = UnitName(unit)
    if surname == nil then return end
    if F.IsValueNonSecret(surname) and surname == "" then return end
    return surname
end

-- fix from MiliUI: 名字後面接姓氏（「一般 → 其他」的「名字顯示姓氏」，預設開；鍵不存在也算開）。
-- 跟 MiliUI_UnitFrames 的 [name] 同一套規則：名＋空格＋姓（暴雪自己的顯示也是空格）。
-- name／surname 都可能是秘密字串，直接串接，不做比較。
function F.AppendSurname(name, surname)
    if name == nil or surname == nil then return name end
    if CellDB and CellDB["general"] and CellDB["general"]["showSurname"] == false then return name end
    return name .. " " .. surname
end

function F.ToShortName(fullName)
    if not fullName then return "" end
    local shortName = strsplit("-", fullName)
    return shortName
end

function F.FormatTime(s)
    if s >= 3600 then
        return "%dh", ceil(s / 3600)
    elseif s >= 60 then
        return "%dm", ceil(s / 60)
    end
    return "%ds", floor(s)
end

-- function F.SecondsToTime(seconds)
--     local m = seconds / 60
--     local s = seconds % 60
--     return format("%d:%02d", m, s)
-- end

local SEC = _G.SPELL_DURATION_SEC
local MIN = _G.SPELL_DURATION_MIN

local PATTERN_SEC
local PATTERN_MIN
if strfind(SEC, "1f") then
    PATTERN_SEC = "%.0"
elseif strfind(SEC, "2f") then
    PATTERN_SEC = "%.00"
end
if strfind(MIN, "1f") then
    PATTERN_MIN = "%.0"
elseif strfind(MIN, "2f") then
    PATTERN_MIN = "%.00"
end

function F.SecondsToTime(seconds)
    if seconds > 60 then
        return gsub(format(MIN, seconds / 60), PATTERN_MIN, "")
    else
        return gsub(format(SEC, seconds), PATTERN_SEC, "")
    end
end

-------------------------------------------------
-- unit buttons
-------------------------------------------------
local combinedHeader = "CellRaidFrameHeader0"
local separatedHeaders = {"CellRaidFrameHeader1", "CellRaidFrameHeader2", "CellRaidFrameHeader3", "CellRaidFrameHeader4", "CellRaidFrameHeader5", "CellRaidFrameHeader6", "CellRaidFrameHeader7", "CellRaidFrameHeader8"}

-- REVIEW:
-- Cell.clickCastFrames = {}
-- Cell.clickCastFrameQueue = {}

-- function F.RegisterFrame(frame)
--     Cell.clickCastFrames[frame] = true
--     Cell.clickCastFrameQueue[frame] = true  -- put into queue
--     Cell.Fire("UpdateQueuedClickCastings")
-- end

-- function F.UnregisterFrame(frame)
--     Cell.clickCastFrames[frame] = nil       -- ignore
--     Cell.clickCastFrameQueue[frame] = false -- mark for only cleanup
--     Cell.Fire("UpdateQueuedClickCastings")
-- end

function F.IterateAllUnitButtons(func, updateCurrentGroupOnly, updateQuickAssists, skipShared)
    -- solo
    if not updateCurrentGroupOnly or (updateCurrentGroupOnly and Cell.vars.groupType == "solo") then
        for _, b in pairs(Cell.unitButtons.solo) do
            func(b)
        end
    end

    -- party
    if not updateCurrentGroupOnly or (updateCurrentGroupOnly and Cell.vars.groupType == "party") then
        for index, b in pairs(Cell.unitButtons.party) do
            if index ~= "units" then
                func(b)
            end
        end

        -- fix from MiliUI: party targets. Same condition as the party buttons they hang off
        -- -- they only exist while the party frame does -- so indicators, click-castings and
        -- appearance updates reach them like any other Cell unit button.
        -- NOT in F.IterateSharedUnitButtons: that one is for buttons which outlive the group
        -- (npc, spotlight), and these do not.
        for _, b in pairs(Cell.unitButtons.partyTarget) do
            func(b)
        end
    end

    -- raid
    if not updateCurrentGroupOnly or (updateCurrentGroupOnly and Cell.vars.groupType == "raid") then
        if not updateCurrentGroupOnly or Cell.vars.currentLayoutTable.main.combineGroups then
            for _, b in ipairs(Cell.unitButtons.raid[combinedHeader]) do
                func(b)
            end
        end

        if not updateCurrentGroupOnly or not Cell.vars.currentLayoutTable.main.combineGroups then
            for _, header in ipairs(separatedHeaders) do
                for _, b in ipairs(Cell.unitButtons.raid[header]) do
                    func(b)
                end
            end
        end

        -- arena pet
        for _, b in pairs(Cell.unitButtons.arena) do
            func(b)
        end
    end

    -- group pet
    if not updateCurrentGroupOnly or Cell.vars.groupType == "raid" or Cell.vars.groupType == "party" then
        for index, b in pairs(Cell.unitButtons.pet) do
            if index ~= "units" then
                func(b)
            end
        end
    elseif F.ArePetsInPetFrame() then
        -- fix from MiliUI: solo with compact pets -- the first one is the only one there can be
        func(Cell.unitButtons.pet[1])
    end

    if not skipShared then
        -- npc
        for _, b in ipairs(Cell.unitButtons.npc) do
            func(b)
        end

        -- spotlight
        for _, b in pairs(Cell.unitButtons.spotlight) do
            func(b)
        end
    end

    if Cell.isRetail and updateQuickAssists then
        for i = 1, 40 do
            func(Cell.unitButtons.quickAssist[i])
        end
    end
end

function F.IterateSharedUnitButtons(func)
    -- npc
    for _, b in ipairs(Cell.unitButtons.npc) do
        func(b)
    end

    -- spotlight
    for _, b in pairs(Cell.unitButtons.spotlight) do
        func(b)
    end
end

-- The button a unit has in the current group's own frames.
-- fix from MiliUI: one copy instead of three, and it asks where the pets are first -- the
-- button beside a member still answers to its pet's unit while the pet frame is the one
-- showing it (compact or detached pets).
local function GetNormalButton(unit)
    if F.ArePetsInPetFrame() then
        local button = Cell.unitButtons.pet.units[unit]
        if button then return button end
    end

    if Cell.vars.groupType == "raid" then
        if Cell.vars.inBattleground == 5 then
            return Cell.unitButtons.raid.units[unit] or Cell.unitButtons.npc.units[unit] or Cell.unitButtons.arena[unit]
        else
            return Cell.unitButtons.raid.units[unit] or Cell.unitButtons.npc.units[unit] or Cell.unitButtons.pet.units[unit]
        end
    elseif Cell.vars.groupType == "party" then
        return Cell.unitButtons.party.units[unit] or Cell.unitButtons.npc.units[unit]
    else -- solo
        return Cell.unitButtons.solo[unit] or Cell.unitButtons.npc.units[unit]
    end
end

function F.GetUnitButtonByUnit(unit, getSpotlights, getQuickAssist)
    if not unit then return end

    local normal, spotlights, quickAssist

    normal = GetNormalButton(unit)

    if getSpotlights then
        spotlights = {}
        for _, b in pairs(Cell.unitButtons.spotlight) do
            -- Spotlight frames can be bound to "boss1"/"target"/"focus", so this pairing hits
            -- the 12.1 rule that UnitIsUnit returns a SECRET boolean whenever either side is a
            -- unit you may not identify -- and testing a secret boolean is a hard error.
            -- Doubt counts as a match, same as F.HandleUnitButton below: a spurious refresh of
            -- a spotlight frame costs nothing (it re-reads its own unit anyway), a missed one
            -- leaves the frame stale until the next event.
            if b.unit then
                local isMatch = UnitIsUnit(b.unit, unit)
                if not F.IsValueNonSecret(isMatch) or isMatch then
                    tinsert(spotlights, b)
                end
            end
        end
    end

    if getQuickAssist then
        quickAssist = Cell.unitButtons.quickAssist.units[unit]
    end

    return normal, spotlights, quickAssist
end

function F.GetUnitButtonByGUID(guid, getSpotlights, getQuickAssist)
    return F.GetUnitButtonByUnit(Cell.vars.guids[guid], getSpotlights, getQuickAssist)
end

function F.GetUnitButtonByName(name, getSpotlights, getQuickAssist)
    return F.GetUnitButtonByUnit(Cell.vars.names[name], getSpotlights, getQuickAssist)
end

-- Cheap "does Cell draw this unit at all?" test.
--
-- For hot event handlers that hear about EVERY unit in the world. F.HandleUnitButton answers
-- the same question but pays for it: a UnitIsUnit C call per spotlight button, every time.
-- This resolves the normal-button maps (pure table lookups) and only reports "maybe" when a
-- spotlight is actually bound to something -- deciding whether that spotlight matches is the
-- cost we are trying to avoid, so the caller does the real work in that case, exactly as before.
--
-- Never answers false where HandleUnitButton would have done something, which is what makes it
-- safe to use as an early return.
function F.HasUnitButton(unit)
    if not unit then return false end

    local normal
    normal = GetNormalButton(unit)
    if normal then return true end

    -- guarded: this is a general utility now, and a caller could reach it before the spotlight
    -- table exists (HandleUnitButton below only ever runs well after setup, so it does not)
    local spotlights = Cell.unitButtons.spotlight
    if spotlights then
        for _, b in pairs(spotlights) do
            if b.states and b.states.unit then return true end
        end
    end
    return false
end

function F.HandleUnitButton(type, unit, func, ...)
    if not unit then return end

    if type == "guid" then
        unit = Cell.vars.guids[unit]
    elseif type == "name" then
        unit = Cell.vars.names[unit]
    end

    if not unit then return end

    local handled, normal

    normal = GetNormalButton(unit)

    if normal then
        func(normal, ...)
        handled = true
    end

    for _, b in pairs(Cell.unitButtons.spotlight) do
        if b.states.unit then
            local isMatch = UnitIsUnit(b.states.unit, unit)
            -- UnitIsUnit may return a secret boolean on Midnight; treat secret as true
            if not F.IsValueNonSecret(isMatch) or isMatch then
                func(b, ...)
                handled = true
            end
        end
    end

    return handled
end

function F.UpdateTextWidth(fs, text, width, relativeTo)
    if not text or not width then return end

    -- Midnight: text may be a secret string (e.g. NPC names); cannot do Lua string
    -- operations on secrets. SetText is C-level and handles secrets directly.
    if not F.IsValueNonSecret(text) then
        fs:SetText(text)
        return
    end

    if width == "unlimited" then
        fs:SetText(text)
    elseif width[1] == "percentage" then
        local percent = width[2] or 0.75
        local relW = relativeTo:GetWidth()
        -- Midnight: relativeTo/fs dimensions may be secret; skip truncation loop
        if not F.IsValueNonSecret(relW) then
            fs:SetText(text)
        else
            local width = relW - 2
            for i = string.utf8len(text), 0, -1 do
                fs:SetText(string.utf8sub(text, 1, i))
                local fsW = fs:GetWidth()
                if not F.IsValueNonSecret(fsW) then break end
                if fsW / width <= percent then
                    break
                end
            end
        end
    elseif width[1] == "length" then
        if string.len(text) == string.utf8len(text) then -- en
            fs:SetText(string.utf8sub(text, 1, width[2]))
        else -- non-en
            fs:SetText(string.utf8sub(text, 1, width[3]))
        end
    end
end

function F.GetMarkEscapeSequence(index)
    index = index - 1
    local left, right, top, bottom
    local coordIncrement = 64 / 256
    left = mod(index , 4) * coordIncrement
    right = left + coordIncrement
    top = floor(index / 4) * coordIncrement
    bottom = top + coordIncrement
    return string.format("|TInterface\\TargetingFrame\\UI-RaidTargetingIcons:0:0:0:0:64:64:%d:%d:%d:%d|t", left*64, right*64, top*64, bottom*64)
end

-- local scriptObjects = {}
-- local frame = CreateFrame("Frame")
-- frame:RegisterEvent("PLAYER_REGEN_DISABLED")
-- frame:RegisterEvent("PLAYER_REGEN_ENABLED")
-- frame:SetScript("OnEvent", function(self, event)
--     if event == "PLAYER_REGEN_ENABLED" then
--         for _, obj in pairs(scriptObjects) do
--             obj:Show()
--         end
--     else
--         for _, obj in pairs(scriptObjects) do
--             obj:Hide()
--         end
--     end
-- end)
-- function F.SetHideInCombat(obj)
--     tinsert(scriptObjects, obj)
-- end

-------------------------------------------------
-- anchor moving with combat release (fix from MiliUI)
-------------------------------------------------
-- 被 secure 框錨定（或本身 secure）的 anchor 在戰鬥中屬保護框，拖曳中進戰必須趕在
-- lockdown 生效前（PLAYER_REGEN_DISABLED 當下）強制 StopMovingOrSizing，
-- 否則 anchor 會黏著游標且整場戰鬥都無法釋放
local movingAnchor, movingOnStop

function F.StartAnchorMoving(anchor, onStop)
    if InCombatLockdown() then return end
    anchor:StartMoving()
    anchor:SetUserPlaced(false)
    movingAnchor, movingOnStop = anchor, onStop
end

function F.StopAnchorMoving()
    if not movingAnchor then return end
    local anchor, onStop = movingAnchor, movingOnStop
    movingAnchor, movingOnStop = nil, nil
    anchor:StopMovingOrSizing()
    if onStop then onStop() end
end

local combatRelease = CreateFrame("Frame")
combatRelease:RegisterEvent("PLAYER_REGEN_DISABLED")
combatRelease:SetScript("OnEvent", function()
    F.StopAnchorMoving()
end)

-------------------------------------------------
-- global functions
-------------------------------------------------
local UnitGUID = UnitGUID
local GetNumGroupMembers = GetNumGroupMembers
local GetRaidRosterInfo = GetRaidRosterInfo
local IsInRaid = IsInRaid
local IsInGroup = IsInGroup
local UnitIsPlayer = UnitIsPlayer
local UnitIsUnit = UnitIsUnit
local UnitInParty = UnitInParty
local UnitInRaid = UnitInRaid
local UnitPlayerOrPetInParty = UnitPlayerOrPetInParty
local UnitPlayerOrPetInRaid = UnitPlayerOrPetInRaid
local UnitClass = UnitClass
local UnitClassBase = UnitClassBase
local UnitName = UnitName
local UnitIsGroupLeader = UnitIsGroupLeader
local UnitIsGroupAssistant = UnitIsGroupAssistant
local UnitInPartyIsAI = UnitInPartyIsAI or function() end

-------------------------------------------------
-- frame colors
-------------------------------------------------
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
function F.GetClassColor(class)
    class = F.Desecret(class) -- 12.1: a secret class can be neither compared nor used as a key
    if class and class ~= "" and RAID_CLASS_COLORS[class] then
        if CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] then
            return CUSTOM_CLASS_COLORS[class].r, CUSTOM_CLASS_COLORS[class].g, CUSTOM_CLASS_COLORS[class].b
        else
            return RAID_CLASS_COLORS[class]:GetRGB()
        end
    else
        return 1, 1, 1
    end
end

function F.GetClassColorStr(class)
    class = F.Desecret(class)
    if class and class ~= "" and RAID_CLASS_COLORS[class] then
        if CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] then
            return "|c"..CUSTOM_CLASS_COLORS[class].colorStr
        else
            return "|c"..RAID_CLASS_COLORS[class].colorStr
        end
    else
        return "|cffffffff"
    end
end

function F.GetUnitClassColor(unit, class, guid)
    class = class or select(2, UnitClass(unit))
    guid = guid or UnitGUID(unit)

    if UnitIsPlayer(unit) or UnitInPartyIsAI(unit) then -- player
        return F.GetClassColor(class)
    elseif F.IsPet(guid, unit) then -- pet
        return 0.5, 0.5, 1
    else -- npc / vehicle
        return 0, 1, 0.2
    end
end


function F.GetPowerColor(unit)
    local r, g, b, t
    -- https://wow.gamepedia.com/API_UnitPowerType
    local powerType, powerToken, altR, altG, altB = UnitPowerType(unit)
    t = powerType

    local info = PowerBarColor[powerToken]
    if powerType == 0 then -- MANA
        info = {r=0, g=0.5, b=1} -- default mana color is too dark!
    elseif powerType == 13 then -- INSANITY
        info = {r=0.6, g=0.2, b=1}
    end

    if info then
        --The PowerBarColor takes priority
        r, g, b = info.r, info.g, info.b
    else
        if not altR then
            -- Couldn't find a power token entry. Default to indexing by power type or just mana if  we don't have that either.
            info = PowerBarColor[powerType] or PowerBarColor["MANA"]
            r, g, b = info.r, info.g, info.b
        else
            r, g, b = altR, altG, altB
        end
    end
    return r, g, b, t
end

function F.GetPowerBarColor(unit, class)
    local r, g, b, lossR, lossG, lossB, t
    r, g, b, t = F.GetPowerColor(unit)

    if not Cell.loaded then
        return r, g, b, r*0.2, g*0.2, b*0.2, t
    end

    if CellDB["appearance"]["powerColor"][1] == "power_color_dark" then
        lossR, lossG, lossB = r, g, b
        r, g, b = r*0.2, g*0.2, b*0.2
    elseif CellDB["appearance"]["powerColor"][1] == "class_color" then
        r, g, b = F.GetClassColor(class)
        lossR, lossG, lossB = r*0.2, g*0.2, b*0.2
    elseif CellDB["appearance"]["powerColor"][1] == "custom" then
        r, g, b = unpack(CellDB["appearance"]["powerColor"][2])
        lossR, lossG, lossB = r*0.2, g*0.2, b*0.2
    else
        lossR, lossG, lossB = r*0.2, g*0.2, b*0.2
    end
    return r, g, b, lossR, lossG, lossB, t
end

function F.GetHealthBarColor(percent, isDeadOrGhost, r, g, b)
    if not Cell.loaded then
        return r, g, b, r*0.2, g*0.2, b*0.2
    end

    local barR, barG, barB, lossR, lossG, lossB
    percent = percent or 1

    -- bar
    if percent == 1 and Cell.vars.useFullColor then
        barR = CellDB["appearance"]["fullColor"][2][1]
        barG = CellDB["appearance"]["fullColor"][2][2]
        barB = CellDB["appearance"]["fullColor"][2][3]
    else
        if CellDB["appearance"]["barColor"][1] == "class_color" then
            barR, barG, barB = r, g, b
        elseif CellDB["appearance"]["barColor"][1] == "class_color_dark" then
            barR, barG, barB = r*0.2, g*0.2, b*0.2
        elseif CellDB["appearance"]["barColor"][1] == "threshold1" then
            local c = CellDB["appearance"]["colorThresholds"]
            barR, barG, barB = F.ColorThreshold(percent, c[1], c[2], c[3], c[4], c[5], c[6])
        elseif CellDB["appearance"]["barColor"][1] == "threshold2" then
            local c = CellDB["appearance"]["colorThresholds"]
            if percent >= c[5] then
                barR, barG, barB = r, g, b -- full: class color
            else
                barR, barG, barB = F.ColorThreshold(percent, c[1], c[2], {r, g, b}, c[4], c[5], c[6])
            end
        elseif CellDB["appearance"]["barColor"][1] == "threshold3" then
            local c = CellDB["appearance"]["colorThresholds"]
            if percent >= c[5] then
                barR, barG, barB = r*0.2, g*0.2, b*0.2 -- full: class color
            else
                barR, barG, barB = F.ColorThreshold(percent, c[1], c[2], {r*0.2, g*0.2, b*0.2}, c[4], c[5], c[6])
            end
        else
            barR = CellDB["appearance"]["barColor"][2][1]
            barG = CellDB["appearance"]["barColor"][2][2]
            barB = CellDB["appearance"]["barColor"][2][3]
        end
    end

    -- loss
    if isDeadOrGhost and Cell.vars.useDeathColor then
        lossR = CellDB["appearance"]["deathColor"][2][1]
        lossG = CellDB["appearance"]["deathColor"][2][2]
        lossB = CellDB["appearance"]["deathColor"][2][3]
    else
        if CellDB["appearance"]["lossColor"][1] == "class_color" then
            lossR, lossG, lossB = r, g, b
        elseif CellDB["appearance"]["lossColor"][1] == "class_color_dark" then
            lossR, lossG, lossB = r*0.2, g*0.2, b*0.2
        elseif CellDB["appearance"]["lossColor"][1] == "threshold1" then
            local c = CellDB["appearance"]["colorThresholdsLoss"]
            lossR, lossG, lossB = F.ColorThreshold(percent, c[1], c[2], c[3], c[4], c[5], c[6])
        elseif CellDB["appearance"]["lossColor"][1] == "threshold2" then
            local c = CellDB["appearance"]["colorThresholdsLoss"]
            if isDeadOrGhost or percent <= c[4] then
                lossR, lossG, lossB = r, g, b  -- dead: class color
            else
                lossR, lossG, lossB = F.ColorThreshold(percent, {r, g, b}, c[2], c[3], c[4], c[5], c[6])
            end
        elseif CellDB["appearance"]["lossColor"][1] == "threshold3" then
            local c = CellDB["appearance"]["colorThresholdsLoss"]
            if isDeadOrGhost or percent <= c[4] then
                lossR, lossG, lossB = r*0.2, g*0.2, b*0.2  -- dead: class color
            else
                lossR, lossG, lossB = F.ColorThreshold(percent, {r*0.2, g*0.2, b*0.2}, c[2], c[3], c[4], c[5], c[6])
            end
        else
            lossR = CellDB["appearance"]["lossColor"][2][1]
            lossG = CellDB["appearance"]["lossColor"][2][2]
            lossB = CellDB["appearance"]["lossColor"][2][3]
        end
    end

    return barR, barG, barB, lossR, lossG, lossB
end

-- fix from MiliUI: 12.x 受限單位（副本／M+／團隊／PvP）的血量百分比是秘密值，插件端讀不到,
-- UnitButton 那邊只好把 states.healthPercent 釘成 0 —— 於是 F.GetHealthBarColor 的每一條
-- 閾值分支都永遠落在同一段, 顏色不會變。解法是不要自己挑段：把整組設定翻成一條 ColorCurve,
-- 交給 calc:EvaluateCurrentHealthPercent() 在引擎端求值, 回來的顏色直接餵給貼圖。
--
-- 參數：
--   curve      既有的 ColorCurve 物件（會先 ClearPoints 再重填）
--   mode       barColor[1] / lossColor[1]。threshold1/2/3 走三段, 其餘一律整條同色
--   c          colorThresholds / colorThresholdsLoss：{c1, c2, c3, lowBound, highBound, gradient}
--              （第 6 欄 true ＝漸層。F.ColorThreshold 的參數名 useThresholdColor 語意是反的）
--   cr,cg,cb   threshold 模式下是該單位的職業色（明文）；其餘模式下就是整條的顏色
--   isLoss     損失血量那條。threshold2/3 的職業色在 loss 是落在低段, 在 bar 是落在高段
--   fullColor  滿血顏色 {r,g,b}, 只有 bar 會傳
--
-- 段的語意跟上面 F.GetHealthBarColor 的明文邏輯逐條對齊（設定頁的預覽還走那條路）。
--
-- ⚠ 曲線的 x 軸是 0~1 的血量比例, 不是 0~100。
local CURVE_EPS = 0.0005
local curveXs, curveCs, curveN = {}, {}, 0

-- 點的 x 必須嚴格遞增。同一個 x 上「後來的點」才是對的（明文邏輯是由上往下第一個命中的分支
-- 決勝, 疊到曲線上就是後寫的蓋前面的）, 所以推新點之前先把 x 不小於它的舊點退掉；
-- 退掉的 x 比較大時連 x 一起沿用, 免得 lowBound == highBound 那種退化情形把換段點挪回去。
local function CurvePush(x, color)
    if x < 0 then x = 0 elseif x > 1 then x = 1 end
    while curveN > 0 and curveXs[curveN] >= x do
        if curveXs[curveN] > x then x = curveXs[curveN] end
        curveN = curveN - 1
    end
    curveN = curveN + 1
    curveXs[curveN], curveCs[curveN] = x, color
end

function F.BuildHealthColorCurve(curve, mode, c, cr, cg, cb, isLoss, fullColor)
    if not (curve and CreateColor) then return false end

    local isThreshold = mode == "threshold1" or mode == "threshold2" or mode == "threshold3"

    -- 三段的顏色
    local s1, s2, s3
    if mode == "threshold1" then
        s1, s2, s3 = c[1], c[2], c[3]
    elseif mode == "threshold2" or mode == "threshold3" then
        local m = mode == "threshold3" and 0.2 or 1
        local class = {cr * m, cg * m, cb * m}
        if isLoss then
            s1, s2, s3 = class, c[2], c[3]
        else
            s1, s2, s3 = c[1], c[2], class
        end
    else
        -- class_color / class_color_dark / custom：顏色不隨血量變, 呼叫端已經算好給我們。
        -- 這裡還是要一條曲線, 因為 fullColor（滿血換色）同樣得由引擎判斷 percent 是不是 1。
        s1 = {cr, cg, cb}
        s2, s3 = s1, s1
    end

    local low, high, gradient = 0, 1, false
    if isThreshold and c then
        low = c[4] or 0
        high = c[5] or 1
        gradient = c[6] and true or false
    end

    curveN = 0
    curve:ClearPoints()

    -- loss 的 threshold2/3 明文是「percent <= lowBound → 段1（職業色）」, 是 <=；
    -- 其餘每一條的換段點都是 >=。差這一個等號, 把換段點往上挪一個 eps 就對齊了。
    local lowIsInclusive = isLoss and (mode == "threshold2" or mode == "threshold3")

    if gradient then
        -- 對應 F.ColorGradient：[0,low] 段1、(low,high) 兩段線性內插經過段2、[high,1] 段3
        if curve.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Linear then
            curve:SetType(Enum.LuaCurveType.Linear)
        end
        local xHigh = high
        -- fullColor 要獨佔 x=1, 段3的終點得讓一格出來
        if fullColor and xHigh > 1 - CURVE_EPS then xHigh = 1 - CURVE_EPS end
        if xHigh <= low then
            -- 上下界重疊：明文那邊 perc >= highBound 與 perc <= lowBound 兩個檢查各自先攔截,
            -- 中段根本不會出現, 整體退化成一個換段點
            local xSwitch = lowIsInclusive and (xHigh + CURVE_EPS) or xHigh
            CurvePush(0, s1)
            CurvePush(xSwitch - CURVE_EPS, s1)
            CurvePush(xSwitch, s3)
        else
            CurvePush(0, s1)
            CurvePush(low, s1)
            CurvePush((low + high) / 2, s2)
            CurvePush(xHigh, s3)
        end
        CurvePush(fullColor and (1 - CURVE_EPS) or 1, s3)
    else
        -- 對應 F.ColorThreshold 的非漸層分支：>= high 段3、>= low 段2、其餘段1
        if curve.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
            curve:SetType(Enum.LuaCurveType.Step)
        end
        local xLow = lowIsInclusive and (low + CURVE_EPS) or low
        CurvePush(0, s1)
        CurvePush(xLow, s2)
        CurvePush(high, s3)
    end

    if fullColor then CurvePush(1, fullColor) end

    for i = 1, curveN do
        local col = curveCs[i]
        curve:AddPoint(curveXs[i], CreateColor(col[1], col[2], col[3], 1))
    end
    return true
end

-------------------------------------------------
-- units
-------------------------------------------------
function F.GetNumSubgroupMembers(group)
    local n = 0
    for i = 1, GetNumGroupMembers() do
        local name, _, subgroup = GetRaidRosterInfo(i)
        if subgroup == group then
            n = n + 1
        end
    end
    return n
end

function F.GetUnitsInSubGroup(group)
    local units = {}
    for i = 1, GetNumGroupMembers() do
        -- name, rank, subgroup, level, class, fileName, zone, online, isDead, role, isML, combatRole = GetRaidRosterInfo(raidIndex)
        local name, _, subgroup = GetRaidRosterInfo(i)
        if subgroup == group then
            tinsert(units, "raid"..i)
        end
    end
    return units
end

function F.GetRaidInfoByName(fullName)
    for i = 1, GetNumGroupMembers() do
        -- rank: Returns 2 if the raid member is the leader of the raid, 1 if the raid member is promoted to assistant, and 0 otherwise.
        local name, rank, subgroup = GetRaidRosterInfo(i)
        if name == fullName then
            return i, subgroup, rank
        end
    end
end

function F.GetRaidInfoBySubgroupIndex(group, index)
    local currentIndex = 0
    for i = 1, GetNumGroupMembers() do
        local name, rank, subgroup = GetRaidRosterInfo(i)
        if subgroup == group then
            currentIndex = currentIndex + 1
            if currentIndex == index then
                return i, name, rank -- found
            end
        elseif subgroup > group and currentIndex ~= 0 then
            return -- nil if not found
        end
    end
end

function F.GetPetUnit(playerUnit)
    if Cell.vars.groupType == "party" then
        if playerUnit == "player" then
            return "pet"
        else
            return "partypet"..select(3, strfind(playerUnit, "^party(%d+)$"))
        end
    elseif Cell.vars.groupType == "raid" then
        return "raidpet"..select(3, strfind(playerUnit, "^raid(%d+)$"))
    else
        return "pet"
    end
end

function F.GetPlayerUnit(petUnit)
    if petUnit == "pet" then
        return "player"
    else
        return petUnit:gsub("pet", "")
    end
end

-- fix from MiliUI: health bar colour of a compact pet: the owner's class, a step darker so a
-- row of pets reads as belonging to the row of people above it and not as more people
function F.GetPetChipColor(petUnit)
    if not F.IsValueNonSecret(petUnit) then return 0.5, 0.5, 1 end
    local owner = F.GetPlayerUnit(petUnit) -- gsub: keep the count out of UnitClass
    local r, g, b = F.GetClassColor(select(2, UnitClass(owner)))
    return r * 0.62, g * 0.62, b * 0.62
end

function F.IterateGroupMembers()
    local groupType = IsInRaid() and "raid" or "party"
    local numGroupMembers = GetNumGroupMembers()
    local i

    if groupType == "party" then
        i = 0
        numGroupMembers = numGroupMembers - 1
    else
        i = 1
    end

    return function()
        local ret
        if i == 0 then
            ret = "player"
        elseif i <= numGroupMembers and i > 0 then
            ret = groupType .. i
        end
        i = i + 1
        return ret
    end
end

function F.IterateGroupPets()
    local groupType = IsInRaid() and "raid" or "party"
    local numGroupMembers = GetNumGroupMembers()
    local i = groupType == "party" and 0 or 1

    return function()
        local ret
        if i == 0 and groupType == "party" then
            ret = "pet"
        elseif i <= numGroupMembers and i > 0 then
            ret = groupType .. "pet" .. i
        end
        i = i + 1
        return ret
    end
end

function F.GetGroupType()
    if IsInRaid() then
        return "raid"
    elseif IsInGroup() then
        return "party"
    else
        return "solo"
    end
end

function F.UnitInGroup(unit, ignorePets)
    if ignorePets then
        -- 12.1: UnitInRaid returns a secret boolean for identity-restricted units, and every
        -- caller of UnitInGroup boolean-tests the result -- normalise it here.
        return UnitIsUnit(unit, "player") or UnitInParty(unit) or F.ToBool(UnitInRaid(unit)) or UnitInPartyIsAI(unit)
    else
        return UnitIsUnit(unit, "player") or UnitIsUnit(unit, "pet") or UnitPlayerOrPetInParty(unit) or UnitPlayerOrPetInRaid(unit) or UnitInPartyIsAI(unit)
    end
end

-- UnitTokenFromGUID
function F.GetTargetUnitID(target)
    if UnitIsUnit(target, "player") then
        return "player"
    elseif UnitIsUnit(target, "pet") then
        return "pet"
    end

    if not F.UnitInGroup(target) then return end

    if UnitIsPlayer(target) or UnitInPartyIsAI(target) then
        for unit in F.IterateGroupMembers() do
            if UnitIsUnit(target, unit) then
                return unit
            end
        end
    else
        for unit in F.IterateGroupPets() do
            if UnitIsUnit(target, unit) then
                return unit
            end
        end
    end
end

function F.GetTargetPetID(target)
    if UnitIsUnit(target, "player") then
        return "pet"
    end

    if not F.UnitInGroup(target) then return end

    if UnitIsPlayer(target) or UnitInPartyIsAI(target) then
        for unit in F.IterateGroupMembers() do
            if UnitIsUnit(target, unit) then
                return F.GetPetUnit(unit)
            end
        end
    end
end

-- https://wowpedia.fandom.com/wiki/UnitFlag
local OBJECT_AFFILIATION_MINE = 0x00000001
local OBJECT_AFFILIATION_PARTY = 0x00000002
local OBJECT_AFFILIATION_RAID = 0x00000004

function F.IsFriend(unitFlags)
    if not unitFlags then return false end
    return (bit.band(unitFlags, OBJECT_AFFILIATION_MINE) ~= 0) or (bit.band(unitFlags, OBJECT_AFFILIATION_RAID) ~= 0) or (bit.band(unitFlags, OBJECT_AFFILIATION_PARTY) ~= 0)
end

function F.IsPlayer(guid)
    if guid and F.IsValueNonSecret(guid) then
        return string.find(guid, "^Player")
    end
end

function F.IsPet(guid, unit)
    if unit and F.IsValueNonSecret(unit) then
        return strfind(unit, "pet%d*$")
    end
    if guid and F.IsValueNonSecret(guid) then
        return string.find(guid, "^Pet")
    end
end

function F.IsNPC(guid)
    if guid and F.IsValueNonSecret(guid) then
        return string.find(guid, "^Creature")
    end
end

function F.IsVehicle(guid)
    if guid and F.IsValueNonSecret(guid) then
        return string.find(guid, "^Vehicle")
    end
end

function F.GetTargetUnitInfo()
    if UnitIsUnit("target", "player") then
        return "player", UnitName("player"), UnitClassBase("player")
    elseif UnitIsUnit("target", "pet") then
        return "pet", UnitName("pet")
    end
    if not F.UnitInGroup("target") then return end

    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if UnitIsUnit("target", "raid"..i) then
                return "raid"..i, UnitName("raid"..i), UnitClassBase("raid"..i)
            end
            if UnitIsUnit("target", "raidpet"..i) then
                return "raidpet"..i, UnitName("raidpet"..i)
            end
        end
    elseif IsInGroup() then
        for i = 1, GetNumGroupMembers()-1 do
            if UnitIsUnit("target", "party"..i) then
                return "party"..i, UnitName("party"..i), UnitClassBase("party"..i)
            end
            if UnitIsUnit("target", "partypet"..i) then
                return "partypet"..i, UnitName("partypet"..i)
            end
        end
    end
end

function F.HasPermission(isPartyMarkPermission)
    if isPartyMarkPermission and IsInGroup() and not IsInRaid() then return true end
    return UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))
end

-------------------------------------------------
-- LibSharedMedia
-------------------------------------------------
Cell.vars.texture = "Interface\\AddOns\\Cell\\Media\\statusbar.tga"
Cell.vars.emptyTexture = "Interface\\AddOns\\Cell\\Media\\empty.tga"
Cell.vars.whiteTexture = "Interface\\AddOns\\Cell\\Media\\white.tga"

local LSM = LibStub("LibSharedMedia-3.0", true)
LSM:Register("statusbar", "Cell ".._G.DEFAULT, Cell.vars.texture)
-- Cell's DEFAULT texture is "MiliUI Satin" (Appearance_Defaults): the MiliUI pack's own bar texture
-- (Media/miliui_satin.png, generated by the pack's miliui-satin-texture skill; same file every MiliUI addon
-- ships). Bundle + self-register it so the default resolves without depending on the other addons being
-- installed. LSM:Register no-ops if another addon already registered the name (identical file), never overrides.
LSM:Register("statusbar", "MiliUI Satin", [[Interface\AddOns\Cell\Media\miliui_satin.png]])
-- MiliUI (2026-11-13): "MiliUI Ombre" -- the file itself is a dark-left / bright-right grey gradient; the
-- "denser left, plain right" look is layered on top by F.PaintOmbreFill below (unit button health / power fills).
LSM:Register("statusbar", "MiliUI Ombre", [[Interface\AddOns\Cell\Media\miliui_ombre.png]])
LSM:Register("font", "Visitor", [[Interface\Addons\Cell\Media\Fonts\visitor.ttf]], 255)

function F.GetBarTexture()
    --! update Cell.vars.texture for further use in UnitButton_OnLoad
    if LSM:IsValid("statusbar", CellDB["appearance"]["texture"]) then
        Cell.vars.texture = LSM:Fetch("statusbar", CellDB["appearance"]["texture"])
    else
        Cell.vars.texture = "Interface\\AddOns\\Cell\\Media\\statusbar.tga"
    end
    return Cell.vars.texture
end

function F.GetBarTextureByName(name)
    if LSM:IsValid("statusbar", name) then
        return LSM:Fetch("statusbar", name)
    end
    return "Interface\\AddOns\\Cell\\Media\\statusbar.tga"
end

-- MiliUI: texture dropdowns follow the pack-wide naming rule (roster vendored at Libs/MiliUIMedia.lua, shared by
-- every MiliUI addon): the pack's own textures are listed first, in roster order, and show a localized name on
-- Chinese clients ("米利UI: 緞面"). The SAVED value stays the LSM name ("MiliUI Satin") -- only the dropdown text
-- is localized, so existing profiles and shared layouts keep resolving.
-- names: a copy of LSM:List("statusbar"); whatever the caller put first ("Cell Default") follows the pack's textures.
function F.SortBarTextureNames(names)
    local own, rest = Cell.MiliMedia.TextureItems(names)
    local sorted = {}
    for _, item in ipairs(own) do tinsert(sorted, item.value) end
    for _, item in ipairs(rest) do tinsert(sorted, item.value) end
    return sorted
end

-- LSM name -> the text shown in a texture dropdown (dropdown:SetSelected matches on this text, not on the LSM name)
function F.GetBarTextureLabel(name)
    return Cell.MiliMedia.TextureLabel(name)
end

-- MiliUI (2026-11-13): "MiliUI Ombre" bar texture -- the fill is a denser shade of its colour on the left and the
-- plain colour on the right. Built from layered textures, no colour arithmetic: the stack (4 textures + a mask that
-- follows the fill) lives in the pack's shared Libs/MiliUIMedia.lua (MM.OmbrePaint). Colours are only handed to
-- textures, so secret components work too; the gradient is pinned to the whole bar, a shorter fill just crops it.
--
-- F.PaintOmbreFill(bar, allow, r, g, b, a) -> true when the stack took the paint; false = the caller paints
-- the way it always did (and any stack left from earlier is put away). It declines when:
--   * allow is false -- the caller's colour is not a single colour (Cell's own by-health "threshold*" modes)
--   * the appearance texture is not "MiliUI Ombre"
--   * the bar is vertical (the stack is horizontal only)
-- Lives here, not in UnitButton.lua, because that file sits on Lua's 200-local ceiling.
do
    local OMBRE_NAME = "MiliUI Ombre"

    function F.IsOmbreTexture()
        return CellDB and CellDB["appearance"] and CellDB["appearance"]["texture"] == OMBRE_NAME or false
    end

    function F.PaintOmbreFill(bar, allow, r, g, b, a)
        local MM = Cell.MiliMedia
        if not (MM and MM.OmbrePaint) then return false end
        if allow and F.IsOmbreTexture() then
            -- the bar keeps the plain colour for GetStatusBarColor readers (plain values only; secrets go
            -- straight to the textures)
            if not (issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or issecretvalue(a))) then
                bar:SetStatusBarColor(r, g, b, a or 1)
            end
            if MM.OmbrePaint(bar, r, g, b, a) then return true end
        end
        MM.OmbreClear(bar)
        return false
    end

    -- Plain single-colour fill of a health / power StatusBar, ombre included. The unit buttons' power bar and
    -- the Appearance tab's preview buttons paint through this (the unit buttons' health bar has its own
    -- SetBarColor in UnitButton.lua, which calls F.PaintOmbreFill the same way).
    function F.PaintBarFill(bar, isHealth, r, g, b, a)
        local allow = true
        if isHealth then -- Cell's own by-health gradient modes keep their colouring
            allow = not strfind(CellDB["appearance"]["barColor"][1], "^threshold")
        end
        if not F.PaintOmbreFill(bar, allow, r, g, b, a) then
            bar:SetStatusBarColor(r, g, b, a or 1)
        end
    end

    -- the bar was turned (B.SetOrientation): a vertical bar drops the stack (its fill keeps the plain colour)
    function F.RefreshOmbreFill(bar)
        local MM = Cell.MiliMedia
        if MM and MM.OmbreClear and bar:GetOrientation() == "VERTICAL" then MM.OmbreClear(bar) end
    end
end

function F.GetFont(font)
    if font and LSM:IsValid("font", font) then
        return LSM:Fetch("font", font)
    elseif type(font) == "string" and strfind(strlower(font), ".ttf$") then
        return font
    else
        if CellDB["appearance"]["useGameFont"] then
            return GameFontNormal:GetFont()
        else
            return "Interface\\AddOns\\Cell\\Media\\Fonts\\Accidental_Presidency.ttf"
        end
    end
end

local defaultFontName = "Cell ".._G.DEFAULT
local defaultFont
function F.GetFontItems()
    if CellDB["appearance"]["useGameFont"] then
        defaultFont = GameFontNormal:GetFont()
    else
        defaultFont = "Interface\\AddOns\\Cell\\Media\\Fonts\\Accidental_Presidency.ttf"
    end

    local items = {}
    local fonts, fontNames

    -- if LSM then
        fonts, fontNames = F.Copy(LSM:HashTable("font")), F.Copy(LSM:List("font"))
        -- insert default font
        tinsert(fontNames, 1, defaultFontName)
        fonts[defaultFontName] = defaultFont

        for _, name in pairs(fontNames) do
            tinsert(items, {
                ["text"] = name,
                ["font"] = fonts[name],
                -- ["onClick"] = function()
                --     CellDB["appearance"]["font"] = name
                --     Cell.Fire("UpdateAppearance", "font")
                -- end,
            })
        end
    -- else
    --     fontNames = {defaultFontName}
    --     fonts = {[defaultFontName] = defaultFont}

    --     tinsert(items, {
    --         ["text"] = defaultFontName,
    --         ["font"] = defaultFont,
    --         -- ["onClick"] = function()
    --         --     CellDB["appearance"]["font"] = defaultFontName
    --         --     Cell.Fire("UpdateAppearance", "font")
    --         -- end,
    --     })
    -- end
    return items, fonts, defaultFontName, defaultFont
end

-------------------------------------------------
-- texture
-------------------------------------------------
function F.GetTexCoord(width, height)
    -- ULx,ULy, LLx,LLy, URx,URy, LRx,LRy
    local texCoord = {0.12, 0.12, 0.12, 0.88, 0.88, 0.12, 0.88, 0.88}
    local aspectRatio = width / height

    local xRatio = aspectRatio < 1 and aspectRatio or 1
    local yRatio = aspectRatio > 1 and 1 / aspectRatio or 1

    for i, coord in ipairs(texCoord) do
        local aspectRatio = (i % 2 == 1) and xRatio or yRatio
        texCoord[i] = (coord - 0.5) * aspectRatio + 0.5
    end

    return texCoord
end

-- function F.RotateTexture(tex, degrees)
--     local angle = math.rad(degrees)
--     local cos, sin = math.cos(angle), math.sin(angle)
--     tex:SetTexCoord((sin - cos), -(cos + sin), -cos, -sin, sin, -cos, 0, 0)
-- end

-- https://wowpedia.fandom.com/wiki/Applying_affine_transformations_using_SetTexCoord
local s2 = sqrt(2)
local function CalculateCorner(degrees)
    local r = math.rad(degrees)
    return 0.5 + math.cos(r) / s2, 0.5 + math.sin(r) / s2
end
function F.RotateTexture(texture, degrees)
    local LRx, LRy = CalculateCorner(degrees + 45)
    local LLx, LLy = CalculateCorner(degrees + 135)
    local ULx, ULy = CalculateCorner(degrees + 225)
    local URx, URy = CalculateCorner(degrees - 45)

    texture:SetTexCoord(ULx, ULy, LLx, LLy, URx, URy, LRx, LRy)
end

-- wow atlases
local wowAtlases = {
    "playerpartyblip",
    "Artifacts-PerkRing-WhiteGlow",
    "AftLevelup-WhiteIconGlow",
    "LootBanner-IconGlow",
    "AftLevelup-WhiteStarBurst",
    "ChallengeMode-WhiteSpikeyGlow",
    "UI-QuestPoiCampaign-OuterGlow",
    "vignettekill",
    "PetJournal-FavoritesIcon",
    "dungeonskull",
    "questnormal",
    "questturnin",
    "bags-icon-addslots",
    "communities-chat-icon-plus",
    "communities-chat-icon-minus",
}

-- wow textures
local wowTextures = {

}

-- shapes
local shapes = {
    "circle_blurred",
    "circle_filled",
    "circle_thin",
    "circle",
    "heart_filled",
    "heart",
    "rhombus",
    "rhombus_filled",
    "square_filled",
    "square",
    "star_filled",
    "star",
    "starburst_filled",
    "starburst",
    "triangle_filled",
    "triangle",
}

-- weakauras
local powaTextures = {
    9, 10, 12, 13, 14, 15, 21, 22, 25, 27, 29,
    37, 38, 39, 40, 41, 42, 43, 44,
    49, 51, 52, 53, 58, 78, 118, 84,
    96, 97, 98, 99, 100, 114, 115, 116, 132, 138, 143
}

function F.GetTextures()
    local builtIns = #wowAtlases + #wowTextures + #shapes

    local t = {}

    -- wow atlases
    for _, wa in pairs(wowAtlases) do
        tinsert(t, wa)
    end

    -- wow textures
    for _, wt in pairs(wowTextures) do
        tinsert(t, wt)
    end

    -- built-ins
    for _, s in pairs(shapes) do
        tinsert(t, "Interface\\AddOns\\Cell\\Media\\Shapes\\"..s..".tga")
    end

    -- add weakauras textures
    if WeakAuras then
        builtIns = builtIns + #powaTextures
        for _, powa in pairs(powaTextures) do
            tinsert(t, "Interface\\AddOns\\WeakAuras\\PowerAurasMedia\\Auras\\Aura"..powa..".tga")
        end
    end

    -- customs
    for _, path in pairs(CellDB["customTextures"]) do
        tinsert(t, path)
    end

    return builtIns, t
end

function F.GetDefaultRoleIcon(role)
    if not role or role == "NONE" then return "" end
    return "Interface\\AddOns\\Cell\\Media\\Roles\\Default_" .. role
end

function F.GetDefaultRoleIconEscapeSequence(role, size)
    if not role or role == "NONE" then return "" end
    return "|TInterface\\AddOns\\Cell\\Media\\Roles\\Default_" .. role .. ":" .. (size or 0) .. "|t"
end

-------------------------------------------------
-- frame
-------------------------------------------------
function F.GetMouseFocus()
    if GetMouseFoci then
        return GetMouseFoci()[1]
    else
        return GetMouseFocus()
    end
end

-------------------------------------------------
-- instance
-------------------------------------------------
function F.GetInstanceName()
    if IsInInstance() then
        local name = GetInstanceInfo()
        if not name then name = GetRealZoneText() end
        return name
    else
        local mapID = C_Map.GetBestMapForUnit("player")
        if type(mapID) ~= "number" or mapID < 1 then
            return ""
        end

        local info = MapUtil.GetMapParentInfo(mapID, Enum.UIMapType.Continent, true)
        if info then
            return info.name, info.mapID
        end

        return ""
    end
end

-------------------------------------------------
-- spell
-------------------------------------------------
-- https://wow.gamepedia.com/UIOBJECT_GameTooltip
-- local function EnumerateTooltipLines_helper(...)
--     for i = 1, select("#", ...) do
--        local region = select(i, ...)
--        if region and region:GetObjectType() == "FontString" then
--           local text = region:GetText() -- string or nil
--           print(region:GetName(), text)
--        end
--     end
-- end

-- https://wowpedia.fandom.com/wiki/Patch_10.0.2/API_changes
local lines = {}
function F.GetSpellTooltipInfo(spellId)
    wipe(lines)

    local name, icon = F.GetSpellInfo(spellId)
    if not name then return end

    local data = C_TooltipInfo.GetSpellByID(spellId)
    for i, line in ipairs(data.lines) do
        TooltipUtil.SurfaceArgs(line)
        -- line.leftText
        -- line.rightText
    end

    return name, icon, table.concat(lines, "\n")
end

if Cell.isRetail or Cell.isMists then
    local GetSpellInfo = C_Spell.GetSpellInfo
    local GetSpellTexture = C_Spell.GetSpellTexture
    function F.GetSpellInfo(spellId)
        if not spellId then return end
        -- fix from MiliUI: 永恆（WoW Forever）的點擊施法可以降階，綁定存成 "spellId:rank"（跟經典服同一個
        -- 格式；F.GetRankSuffix 那組 helper 見下面的永恆區塊）。正式服的綁定永遠是數字，不會進這一段，
        -- 回傳值也維持兩個。
        local rank
        if Cell.isForever and type(spellId) == "string" then
            -- 只認 "數字:數字"；法術名也可能帶冒號（真言術：盾），不能用 strsplit 硬拆
            local id, r = spellId:match("^(%d+):(%d+)$")
            if id then
                spellId, rank = tonumber(id), tonumber(r)
            end
        end
        local info = GetSpellInfo(spellId)
        if not info then return end

        if not info.iconID then -- when?
            info.iconID = GetSpellTexture(spellId)
        end

        if rank then
            return info.name, info.iconID, rank
        end
        return info.name, info.iconID
    end
else
    local GetSpellInfo = GetSpellInfo
    function F.GetSpellInfo(spellId)
        if not spellId then return end
        local rank
        spellId, rank = strsplit(":", spellId)
        local name, _, icon = GetSpellInfo(spellId)
        return name, icon, tonumber(rank)
    end
end

if Cell.isWrath or Cell.isTBC or Cell.isVanilla then
    local GetSpellInfo = GetSpellInfo
    local GetNumSpellTabs = GetNumSpellTabs
    local GetSpellTabInfo = GetSpellTabInfo
    local GetSpellBookItemName = GetSpellBookItemName

    local MATCH_PATTERN, FORMAT_PATTERN = "Rank (%d+)", "Rank %d"
    if LOCALE_deDE or LOCALE_frFR then
        MATCH_PATTERN = "Rang (%d+)"
        FORMAT_PATTERN = "Rang %d"
    elseif LOCALE_esES or LOCALE_esMX then
        MATCH_PATTERN = "Rango (%d+)"
        FORMAT_PATTERN = "Rango %d"
    -- elseif LOCALE_itIT then -- not supported in classic
    --     MATCH_PATTERN = "Grado (%d+)"
    --     FORMAT_PATTERN = "Grado %d"
    elseif LOCALE_koKR then
        MATCH_PATTERN = "(%d+) 레벨"
        FORMAT_PATTERN = "%d 레벨"
    elseif LOCALE_ptBR then
        MATCH_PATTERN = "Grau (%d+)"
        FORMAT_PATTERN = "Grau %d"
    elseif LOCALE_ruRU then
        MATCH_PATTERN = "Уровень (%d+)"
        FORMAT_PATTERN = "Уровень %d"
    elseif LOCALE_zhCN then
        MATCH_PATTERN = "等级 (%d+)"
        FORMAT_PATTERN = "等级 %d"
    elseif LOCALE_zhTW then
        MATCH_PATTERN = "等級 (%d+)"
        FORMAT_PATTERN = "等級 %d"
    end

    FORMAT_PATTERN = "(" .. FORMAT_PATTERN .. ")"

    function F.GetRankSuffix(rank)
        return FORMAT_PATTERN:format(rank)
    end

    function F.GetMaxSpellRank(spellId)
        local spellName = select(1, GetSpellInfo(spellId))
        if not spellName then return end

        local maxRank = 0
        local bookType = BOOKTYPE_SPELL

        local totalSpells = 0
        for tab = 1, GetNumSpellTabs() do
            local name, texture, offset, numSpells = GetSpellTabInfo(tab)
            totalSpells = totalSpells + numSpells
        end

        -- local spellSubText
        for i = 1, totalSpells do
            local name, subText = GetSpellBookItemName(i, bookType)
            if name == spellName and subText then
                local rank = tonumber(subText:match(MATCH_PATTERN))
                -- spellSubText = subText
                if rank and rank > maxRank then
                    maxRank = rank
                end
            end
        end

        -- if spellSubText then
        --     print("----------------------------------------------")
        --     print(spellSubText, MATCH_PATTERN, tonumber(spellSubText:match(MATCH_PATTERN)))
        --     print("Max Rank of " .. spellName .. ": " .. maxRank)
        --     print("----------------------------------------------")
        -- else
        --     print("Rank info not found: " .. spellName)
        -- end

        return maxRank
    end
end

-------------------------------------------------
-- 施放的 spellID → 掛在身上的光環 spellID
-------------------------------------------------
-- fix from MiliUI: 光環容器的 includeSpellIDs 只認「光環」的 ID，沒有名字比對。玩家從法術書／法術名加進
-- 清單的多半是施放（或天賦）的 ID，有些法術掛在自己和隊友身上的又是不同 ID，只列一個就是「加了卻不顯示」。
-- 這張表把清單裡的 ID 補成完整的一組；清單本身（存檔）不動，設定頁看到的還是玩家加的那一條。
--   F.ExpandAuraIDs(ids)   → {[id]=true} 集合補上對應的光環 ID，回新表（永恆那邊另外補各階）
-- 只管玩家自訂的清單（含「治療者」）與快速施法；內建的減傷／外部減傷／爆發技自己在
-- Defaults/Indicator_DefaultSpells.lua 用巢狀表寫對應，不走這裡。
-- 資料取自 12.1.7.71423 的 SpellEffect／TraitDefinition（查法見 .claude/notes/wow-cast-id-vs-aura-id.md）。
-- 多列一個死 ID 沒有代價（配不到東西），漏一個就是那個法術不顯示。
if not Cell.isForever then
    local AURA_IDS = {
        -- druid
        [33763] = {188550}, -- 生命之花 - Lifebloom
        [102351] = {102352}, -- 塞納里奧結界 - Cenarion Ward
        [391888] = {391891}, -- 適應蟲群 - Adaptive Swarm
        [474750] = {474754}, -- 共生關係 - Symbiotic Relationship（474750 掛在隊友身上、474754 在德魯伊自己身上）
        [474754] = {474750},

        -- evoker
        [355936] = {355941, 376788}, -- 夢境之息 - Dream Breath
        [382614] = {355941, 376788}, -- 夢境之息（Font of Magic）
        [359816] = {363502}, -- 夢境飛翔 - Dream Flight
        [360827] = {1289618}, -- 極熾鱗片 - Blistering Scales
        [360995] = {409895}, -- 翠綠之擁 - Verdant Embrace
        [366155] = {367364}, -- 逆轉 - Reversion（回音版）
        [370888] = {370889}, -- 雙生守護者 - Twin Guardian
        [373270] = {373267}, -- 生命守縛 - Lifebind
        [373861] = {373862}, -- 時空異象 - Temporal Anomaly
        [377509] = {378001}, -- 夢境投影 - Dream Projection（PvP）
        [395152] = {395296}, -- 黯黑力量 - Ebon Might（395296 在自己身上）
        [406732] = {406789}, -- 空間悖論 - Spatial Paradox（406789 在隊友身上）
        [409311] = {410089}, -- 先見 - Prescience
        [409676] = {409678}, -- 時空庇護 - Chrono Ward
        [410261] = {410263}, -- 煉獄的祝福 - Inferno's Blessing
        [410685] = {410686}, -- 共生之花 - Symbiotic Bloom
        [444016] = {445740}, -- 引燃 - Enkindle

        -- monk
        [115151] = {119611, 448430, 1238851}, -- 回生迷霧 - Renewing Mist
        [119611] = {448430, 1238851},
        [115175] = {1260617}, -- 舒和之霧 - Soothing Mist
        [122280] = {467281}, -- 飲中作樂 - Healing Elixir
        [406139] = {1260681}, -- 氣繭 - Chi Cocoon
        [406220] = {1260681},
        [450508] = {450769}, -- 和諧守護 - Aspect of Harmony
        [450529] = {1292922}, -- 聚合 - Coalescence
        [450867] = {450805}, -- 純淨精神 - Purified Spirit

        -- paladin
        [148039] = {395180, 388536}, -- 信念屏障 - Barrier of Faith（148039 只在聖騎士自己身上，吸收盾是另外兩個）
        [156322] = {461432}, -- 永恆之火 - Eternal Flame
        [200652] = {200654}, -- 提爾救贖 - Tyr's Deliverance
        [1241275] = {200654},
        [431377] = {431381}, -- 曙光 - Dawnlight
        [432459] = {432496}, -- 神聖堅盾 - Holy Bulwark
        [432472] = {432502}, -- 神聖武器 - Sacred Weapon
        [1241714] = {1241717}, -- 純潔屏障 - Seraphic Barrier
        [1244878] = {1244893, 1245369}, -- 救世信標 - Beacon of the Savior

        -- priest
        [17] = {1246768, 1300008}, -- 真言術：盾 - Power Word: Shield（天賦「確保安全」給的、開展視野版）
        [33076] = {41635}, -- 癒合禱言 - Prayer of Mending
        [81749] = {194384}, -- 贖罪 - Atonement
        [453845] = {453846}, -- 鳴響能量 - Resonant Energy
        [1253593] = {1300009}, -- 虛無之盾 - Void Shield（開展視野版）

        -- shaman
        [974] = {383648}, -- 大地之盾 - Earth Shield
        [207401] = {207400}, -- 先祖活力 - Ancestral Vigor
        [375982] = {375986}, -- 原初震波 - Primordial Wave
        [382021] = {382024}, -- 大地生命武器 - Earthliving Weapon
    }

    function F.ExpandAuraIDs(ids)
        if type(ids) ~= "table" then return ids end
        local out = {}
        for id, v in pairs(ids) do
            out[id] = v
        end
        for id in pairs(ids) do
            local auras = AURA_IDS[id]
            if auras then
                for _, auraId in ipairs(auras) do
                    if out[auraId] == nil then out[auraId] = true end
                end
            end
        end
        return out
    end
end

-------------------------------------------------
-- 永恆（WoW Forever）：法術階數
-------------------------------------------------
-- fix from MiliUI: 永恆的法術每一階各有自己的 spellID，法術書也還是 Classic 式的「等級 N」副標。
-- 這組 helper 只在永恆定義（正式服 F.GetRankSuffix／F.GetMaxSpellRank 維持 nil，跟原本只有經典服那段
-- 才有一樣）：
--   F.GetRankSuffix(rank)       → "(等級 N)"，點擊施法用「法術名(等級 N)」施放降階（經典服同法）
--   F.GetMaxSpellRank(spellId)  → 玩家法術書裡同名法術的最高階數；單階法術 0；不在法術書（還沒學）nil
--   F.GetSameNameSpellIDs(id)   → 玩家法術書裡所有同名法術的 spellID（光環容器只認 ID，每一階都要餵）
--   F.GetSpellRankSuffix(id)    → 清單顯示用的灰字 " (R1)"，沒有階數回 ""
--   F.ExpandSpellRanks(ids)     → 把 {[id]=true} 集合補上同名各階（容器 includeSpellIDs 用），回新表
-- 法術書掃描走 C_SpellBook（永恆是 Mainline API，GetNumSpellTabs 那組舊函式不存在），只看玩家自己已學的
-- （Enum.SpellBookItemType.Spell；法術書裡「將來會學」的 FutureSpell 不算），結果以法術名快取；
-- SPELLS_CHANGED 重掃，內容真的變了（學到新法術／新的一階）才把指示器重推一次，容器才會認得新階的 ID。
if Cell.isForever then
    local locale = GetLocale()
    local MATCH_PATTERN, FORMAT_PATTERN = "Rank (%d+)", "Rank %d"
    if locale == "deDE" or locale == "frFR" then
        MATCH_PATTERN, FORMAT_PATTERN = "Rang (%d+)", "Rang %d"
    elseif locale == "esES" or locale == "esMX" then
        MATCH_PATTERN, FORMAT_PATTERN = "Rango (%d+)", "Rango %d"
    elseif locale == "itIT" then
        MATCH_PATTERN, FORMAT_PATTERN = "Grado (%d+)", "Grado %d"
    elseif locale == "koKR" then
        MATCH_PATTERN, FORMAT_PATTERN = "(%d+) 레벨", "%d 레벨"
    elseif locale == "ptBR" then
        MATCH_PATTERN, FORMAT_PATTERN = "Grau (%d+)", "Grau %d"
    elseif locale == "ruRU" then
        MATCH_PATTERN, FORMAT_PATTERN = "Уровень (%d+)", "Уровень %d"
    elseif locale == "zhCN" then
        MATCH_PATTERN, FORMAT_PATTERN = "等级 (%d+)", "等级 %d"
    elseif locale == "zhTW" then
        MATCH_PATTERN, FORMAT_PATTERN = "等級 (%d+)", "等級 %d"
    end
    FORMAT_PATTERN = "(" .. FORMAT_PATTERN .. ")"

    function F.GetRankSuffix(rank)
        return FORMAT_PATTERN:format(rank)
    end

    local SPELL_TYPE = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
    local BANK = (Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0

    -- 法術名 → { ids = {spellID, ...}, ranks = {[spellID] = 階數 or false}, maxRank = N }
    local byName = {}
    local scanned = false
    local lastSig

    local function RankOf(subText)
        if type(subText) ~= "string" or not F.IsValueNonSecret(subText) then return nil end
        return tonumber(subText:match(MATCH_PATTERN) or subText:match("(%d+)"))
    end

    local function Signature()
        -- 法術書內容的簡單指紋：同名群數 ＋ 總 ID 數（學新法術／新的一階都會變）
        local groups, total = 0, 0
        for _, entry in pairs(byName) do
            groups = groups + 1
            total = total + #entry.ids
        end
        return groups .. ":" .. total
    end

    local function Scan()
        wipe(byName)
        scanned = true
        if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
            for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
                local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
                if lineInfo then
                    local offset, count = lineInfo.itemIndexOffset or 0, lineInfo.numSpellBookItems or 0
                    for i = offset + 1, offset + count do
                        local item = C_SpellBook.GetSpellBookItemInfo(i, BANK)
                        if item and type(item.spellID) == "number" and not item.isOffSpec
                            and (not SPELL_TYPE or item.itemType == SPELL_TYPE) then
                            local name = item.name
                            if type(name) == "string" and F.IsValueNonSecret(name) then
                                local entry = byName[name]
                                if not entry then
                                    entry = { ids = {}, ranks = {}, maxRank = 0 }
                                    byName[name] = entry
                                end
                                if entry.ranks[item.spellID] == nil then
                                    tinsert(entry.ids, item.spellID)
                                    local rank = RankOf(item.subName) or false
                                    entry.ranks[item.spellID] = rank
                                    if rank and rank > entry.maxRank then entry.maxRank = rank end
                                end
                            end
                        end
                    end
                end
            end
        end
        lastSig = Signature()
    end

    local function Lookup(spellId)
        if not scanned then Scan() end
        local name = F.GetSpellInfo(spellId)
        if not name then return nil end
        return byName[name]
    end

    function F.GetMaxSpellRank(spellId)
        local entry = Lookup(spellId)
        if not entry then return nil end
        return entry.maxRank
    end

    local EMPTY = {}
    function F.GetSameNameSpellIDs(spellId)
        local entry = Lookup(spellId)
        return entry and entry.ids or EMPTY
    end

    function F.GetSpellRankSuffix(spellId)
        if not (spellId and C_Spell and C_Spell.GetSpellSubtext) then return "" end
        local ok, subText = pcall(C_Spell.GetSpellSubtext, spellId)
        local rank = ok and RankOf(subText)
        if rank then
            return " |cff888888(R" .. rank .. ")|r"
        end
        return ""
    end

    -- 施放的法術跟掛在身上的增益不是同一個 spellID 的法術：法術書裡只有施放的那個，玩家從法術書／
    -- 名稱加進清單的也是那個，而容器只認增益的 ID ⇒ 清單裡有同組任何一個，就把整組都餵進去。
    -- 取自 1.60.1.71427 的 SpellEffect／SkillLineAbility。施放＝光環的 HoT（野性痊癒、激流、聖光誓言）不用列，
    -- 各階從法術書補。同一個客戶端裡還留著探索賽季的生命之花 408124／大地之盾 408514 等，永恆學不到，不列。
    local AURA_GROUPS = {
        -- 癒合禱言 - Prayer of Mending：施放（等級 1～3）、增益（等級 1～3，可疊 5 層）
        { 401859, 1240826, 1240827, 401877, 1240848, 1240849 },
        -- 應變計畫 - Contingency Plan：守護（施放＝光環，等級 1～5）；血量掉到 35% 觸發吸收盾與持續治療，各自另有 ID
        { 1277462, 1277634, 1277638, 1277639, 1277640,
          1277463, 1277464, 1277465, 1277467, 1277466,
          1277456, 1277457, 1277458, 1277459, 1277460 },
        -- 聖光戒備 - Light's Vigil：施放（等級 1～3）、隊友身上的增益（等級 1～3）
        { 1310911, 1311590, 1311595, 1310909, 1311593, 1311597 },
    }
    local auraGroupOf = {}
    for _, group in ipairs(AURA_GROUPS) do
        for _, id in ipairs(group) do auraGroupOf[id] = group end
    end

    function F.ExpandSpellRanks(ids)
        if type(ids) ~= "table" then return ids end
        local out = {}
        for id, v in pairs(ids) do out[id] = v end
        for id in pairs(ids) do
            if type(id) == "number" then
                for _, rankId in ipairs(F.GetSameNameSpellIDs(id)) do
                    if out[rankId] == nil then out[rankId] = true end
                end
                local group = auraGroupOf[id]
                if group then
                    for _, auraId in ipairs(group) do
                        if out[auraId] == nil then out[auraId] = true end
                    end
                end
            end
        end
        return out
    end
    -- 正式服那支的同名入口（上面「施放的 spellID → 掛在身上的光環 spellID」），呼叫端不用分版本
    F.ExpandAuraIDs = F.ExpandSpellRanks

    local refreshTimer
    local rankFrame = CreateFrame("Frame")
    rankFrame:RegisterEvent("SPELLS_CHANGED")
    rankFrame:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
        local before = lastSig
        Scan()
        -- 還沒有人查過（before 是 nil）＝沒有東西是照舊資料建的，不用重推
        if not before or before == lastSig or not Cell.loaded then return end
        if InCombatLockdown() then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        if refreshTimer then refreshTimer:Cancel() end
        refreshTimer = C_Timer.NewTimer(1, function()
            refreshTimer = nil
            if InCombatLockdown() then
                rankFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
                return
            end
            F.Log("layout", "|cffff7777SPELLS_CHANGED (Forever ranks):|r UpdateIndicators")
            Cell.Fire("UpdateIndicators")
        end)
    end)
end

if C_Spell.GetSpellCooldown then
    local GetSpellCooldown = C_Spell.GetSpellCooldown
    F.GetSpellCooldown = function(spellId)
        local info = GetSpellCooldown(spellId)
        if info then
            return info.startTime, info.duration
        end
    end
else
    F.GetSpellCooldown = function(spellId)
        local start, duration = GetSpellCooldown(spellId)
        return start, duration
    end
end

function F.IsSpellReady(spellId)
    local start, duration = F.GetSpellCooldown(spellId)
    if start == 0 or duration == 0 then
        return true
    else
        local _, gcd = F.GetSpellCooldown(61304) --! check gcd
        if duration == gcd then -- spell ready
            return true
        else
            local cdLeft = start + duration - GetTime()
            return false, cdLeft
        end
    end
end

-------------------------------------------------
-- macro
-------------------------------------------------
local mc = CreateFrame("Frame")
mc:RegisterEvent("UPDATE_MACROS")

local macroIndices = {}
mc:SetScript("OnEvent", function()
    wipe(macroIndices)

    local global, perChar = GetNumMacros()
    for i = 1, global do
        tinsert(macroIndices, i)
    end
    for i = 1, perChar do
        tinsert(macroIndices, 120 + i)
    end
end)

function F.GetMacroIndices()
    return macroIndices
end

-------------------------------------------------
-- auras
-------------------------------------------------
-- name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId, canApplyAura, isBossDebuff, castByPlayer, nameplateShowAll, timeMod = UnitAura
-- NOTE: FrameXML/AuraUtil.lua
-- AuraUtil.FindAura(predicate, unit, filter, predicateArg1, predicateArg2, predicateArg3)
-- predicate(predicateArg1, predicateArg2, predicateArg3, ...)
local function predicate(...)
    local idToFind = ...
    local id = select(13, ...)
    return idToFind == id
end

--! By NAME, for the handful of statuses whose curated lists are names rather than ids
--! (drink, soulstone). ⚠ There used to be call sites for an `F.FindAuraByName` that was
--! never written -- guarded with `F.FindAuraByName and ...`, so they silently evaluated to
--! nil forever and the status they were meant to clear could never clear.
--! pcall'd: aura access Lua-errors while auras are secret, and every caller here is a
--! "is it still there?" check that must degrade to "cannot tell", not to an error.
function F.FindAuraByName(unit, type, name)
    if not (unit and name) then return nil end
    if Cell.isMidnight and F.IsAuraRestricted() then return nil end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit,
        name, type == "BUFF" and "HELPFUL" or "HARMFUL")
    if not ok or aura == nil then return nil end
    --! 12.1: GetAuraDataBySpellName is SecretWhenUnitAuraRestricted -- while restricted it
    --! answers with a SECRET table rather than nil, and a secret is truthy, so every name
    --! "exists". That is how DRINKING survived a whole fight on 2026-10-29: the restricted
    --! gate above was dead (see F.IsAuraRestricted) and this read as "still drinking".
    --! The gate now works; this catches the per-aura case (spells flagged always-secret).
    if F.IsSecretTable(aura) or not F.IsAuraNonSecret(aura) then return nil end
    return aura
end

function F.FindAuraById(unit, type, spellId)
    -- 12.0+: skip when aura data is restricted (secret values)
    if Cell.isMidnight and F.IsAuraRestricted() then return nil end
    if type == "BUFF" then
        return AuraUtil.FindAura(predicate, unit, "HELPFUL", spellId)
    else
        return AuraUtil.FindAura(predicate, unit, "HARMFUL", spellId)
    end
end

if Cell.isRetail then
    function F.FindDebuffByIds(unit, spellIds)
        -- Midnight 12.0.0+: aura fields are secret during restricted contexts
        if Cell.isMidnight and F.IsAuraRestricted() then return {} end
        local debuffs = {}
        AuraUtil.ForEachAura(unit, "HARMFUL", nil, function(name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId)
            -- Guard: spellId may be secret even when IsAuraRestricted is false
            if not F.IsValueNonSecret(spellId) then return end
            if spellIds[spellId] then
                debuffs[spellId] = I.CheckDebuffType(debuffType, spellId)
            end
        end)
        return debuffs
    end

    function F.FindAuraByDebuffTypes(unit, types)
        -- Midnight 12.0.0+: aura fields are secret during restricted contexts
        if Cell.isMidnight and F.IsAuraRestricted() then return {} end
        local debuffs = {}
        AuraUtil.ForEachAura(unit, "HARMFUL", nil, function(name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId)
            -- Guard: spellId/debuffType may be secret even when IsAuraRestricted is false
            if not F.IsValueNonSecret(spellId) or not F.IsValueNonSecret(debuffType) then return end
            if types == "all" or types[debuffType] then
                debuffs[spellId] = I.CheckDebuffType(debuffType, spellId)
            end
        end)
        return debuffs
    end
else
    function F.FindDebuffByIds(unit, spellIds)
        local debuffs = {}
        for i = 1, 40 do
            local name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId = UnitDebuff(unit, i)
            if not name then
                break
            end

            if spellIds[spellId] then
                debuffs[spellId] = I.CheckDebuffType(debuffType, spellId)
            end
        end
        return debuffs
    end

    function F.FindAuraByDebuffTypes(unit, types)
        local debuffs = {}
        for i = 1, 40 do
            local name, icon, count, debuffType, duration, expirationTime, source, isStealable, nameplateShowPersonal, spellId = UnitDebuff(unit, i)
            if not name then
                break
            end

            if types == "all" or types[debuffType] then
                debuffs[spellId] = I.CheckDebuffType(s, spellId)
            end
        end
        return debuffs
    end
end

-------------------------------------------------
-- OmniCD
-------------------------------------------------
function F.UpdateOmniCDPosition(frame)
    if OmniCD and OmniCD[1].db and OmniCD[1].db.position.uf == frame then
        C_Timer.After(0.5, function()
            OmniCD[1].Party:UpdatePosition()
        end)
    end
end

-------------------------------------------------
-- LibGetFrame
-------------------------------------------------
local frame_priorities = {}
local inited_priorities = {}
local modified_priorities = {}
local spotlightPriorityEnabled
local quickAssistPriorityEnabled

function F.UpdateFramePriority()
    wipe(frame_priorities)
    wipe(modified_priorities)
    spotlightPriorityEnabled = nil
    quickAssistPriorityEnabled = nil

    for i, t  in pairs(CellDB["general"]["framePriority"]) do
        if t[2] then
            if t[1] == "Main" then
                tinsert(frame_priorities, i, "^CellNormalUnitFrame$")
            elseif t[1] == "Spotlight" then
                tinsert(frame_priorities, i, "^CellSpotlightUnitFrame$")
                spotlightPriorityEnabled = true
            else
                tinsert(frame_priorities, i, "^CellQuickAssistUnitFrame$")
                quickAssistPriorityEnabled = true
            end
        else
            tinsert(frame_priorities, i, "^CellPlaceholder$")
        end
    end

    -- fix from MiliUI: 原本丟整張表給 DevTools_Dump；記錄只收字串，改成攤平成一行
    F.Debug("FramePriority:", table.concat(frame_priorities, ", "))
end

function Cell.GetUnitFramesForLGF(unit, frames, priorities)
    frames = frames or {}

    local normal, spotlights, quickAssist = F.GetUnitButtonByUnit(unit, spotlightPriorityEnabled, quickAssistPriorityEnabled)

    if normal then
        frames[normal.widgets.highLevelFrame] = "CellNormalUnitFrame"
    end

    if spotlights then
        -- for _, spotlight in pairs(spotlights) do
        --     if not strfind(spotlight.unit, "target$") and spotlight.widgets and spotlight.widgets.highLevelFrame then
        --         frames[spotlight.widgets.highLevelFrame] = "CellSpotlightUnitFrame"
        --         break
        --     end
        -- end
        --! just use the first (can be "XXtarget", whatever)
        if spotlights[1] then
            frames[spotlights[1].widgets.highLevelFrame] = "CellSpotlightUnitFrame"
        end
    end

    if quickAssist then
        frames[quickAssist] = "CellQuickAssistUnitFrame"
    end

    if not inited_priorities[priorities] then
        inited_priorities[priorities] = true
        for i = 1, 3 do
            tinsert(priorities, i, "^CellPlaceholder$")
        end
    end

    if not modified_priorities[priorities] then
        modified_priorities[priorities] = true
        for i, p in ipairs(frame_priorities) do
            priorities[i] = p
        end
    end

    return frames
end

-------------------------------------------------
-- range check
-------------------------------------------------
local UnitIsVisible = UnitIsVisible
local UnitInRange = UnitInRange
local UnitCanAssist = UnitCanAssist
local UnitCanAttack = UnitCanAttack
local UnitCanCooperate = UnitCanCooperate
local IsSpellInRange = C_Spell.IsSpellInRange
local IsItemInRange = C_Item.IsItemInRange
local CheckInteractDistance = CheckInteractDistance
local UnitIsDead = UnitIsDead
local IsSpellKnownOrOverridesKnown = IsSpellKnownOrOverridesKnown
-- local GetSpellTabInfo = GetSpellTabInfo
-- local GetNumSpellTabs = GetNumSpellTabs
-- local GetSpellBookItemName = GetSpellBookItemName
-- local BOOKTYPE_SPELL = BOOKTYPE_SPELL
local IsSpellBookKnown = C_SpellBook.IsSpellKnown

local function IsSpellKnown(spellId)
    return IsSpellKnownOrOverridesKnown(spellId) or IsSpellBookKnown(spellId)
end

local UnitInSamePhase
if Cell.isRetail then
    UnitInSamePhase = function(unit)
        -- 12.1: UnitPhaseReason is secret for identity-restricted units; assume same phase
        return not F.Desecret(UnitPhaseReason(unit))
    end
else
    UnitInSamePhase = UnitInPhase
end

local playerClass = UnitClassBase("player")

-- fix from MiliUI: 永恆（WoW Forever）走 isRetail 這條路，但法術是 1.x 的 —— 測距法術選經典服那組
-- （一級就會的：治療之觸／聖光術／次級治療術／治療波；火球術／懲擊／閃電箭／暗影箭），
-- 正式服的選擇不變。
local friendSpells = {
    -- ["DEATHKNIGHT"] = 47541,
    -- ["DEMONHUNTER"] = ,
    ["DRUID"] = (Cell.isForever or Cell.isWrath or Cell.isTBC or Cell.isVanilla) and 5185 or 8936, -- 治疗之触 / 愈合
    -- FIXME: [361469 活化烈焰] 会被英雄天赋 [431443 时序烈焰] 替代，但它而且有问题
    -- IsSpellInRange 始终返回 nil
    ["EVOKER"] = 355913, -- 翡翠之花
    -- ["HUNTER"] = 136,
    ["MAGE"] = 1459, -- 奥术智慧 / 奥术光辉
    ["MONK"] = 116670, -- 活血术
    ["PALADIN"] = (Cell.isRetail and not Cell.isForever) and 19750 or 635, -- 圣光闪现 / 圣光术
    ["PRIEST"] = (Cell.isForever or Cell.isWrath or Cell.isTBC or Cell.isVanilla) and 2050 or 2061, -- 次级治疗术 / 快速治疗
    -- ["ROGUE"] = Cell.isWrath and 57934,
    ["SHAMAN"] = (Cell.isRetail and not Cell.isForever) and 8004 or 331, -- 治疗之涌 / 治疗波
    ["WARLOCK"] = 5697, -- 无尽呼吸
    -- ["WARRIOR"] = 3411, -- 援护
}

local deadSpells = {
    ["EVOKER"] = 361227, -- resurrection range, need separately for evoker
}

local petSpells = {
    ["HUNTER"] = 136,
}

local harmSpells = {
    ["DEATHKNIGHT"] = 47541, -- 凋零缠绕
    ["DEMONHUNTER"] = 185123, -- 投掷利刃
    ["DRUID"] = 5176, -- 愤怒
    -- FIXME: [361469 活化烈焰] 会被英雄天赋 [431443 时序烈焰] 替代，但它而且有问题
    -- IsSpellInRange 始终返回 nil
    ["EVOKER"] = 362969, -- 碧蓝打击
    ["HUNTER"] = 75, -- 自动射击
    ["MAGE"] = (Cell.isRetail and not Cell.isForever) and 116 or 133, -- 寒冰箭 / 火球术
    ["MONK"] = 117952, -- 碎玉闪电
    ["PALADIN"] = 20271, -- 审判
    ["PRIEST"] = (Cell.isRetail and not Cell.isForever) and 589 or 585, -- 暗言术：痛 / 惩击
    ["ROGUE"] = 1752, -- 影袭
    ["SHAMAN"] = (Cell.isRetail and not Cell.isForever) and 188196 or 403, -- 闪电箭
    ["WARLOCK"] = Cell.isForever and 686 or 234153, -- 暗影箭（永恆）/ 吸取生命
    ["WARRIOR"] = 355, -- 嘲讽
}

-- local friendItems = {
--     ["DEATHKNIGHT"] = 34471,
--     ["DEMONHUNTER"] = 34471,
--     ["DRUID"] = 34471,
--     ["EVOKER"] = 1180, -- 30y
--     ["HUNTER"] = 34471,
--     ["MAGE"] = 34471,
--     ["MONK"] = 34471,
--     ["PALADIN"] = 34471,
--     ["PRIEST"] = 34471,
--     ["ROGUE"] = 34471,
--     ["SHAMAN"] = 34471,
--     ["WARLOCK"] = 34471,
--     ["WARRIOR"] = 34471,
-- }

local harmItems = {
    ["DEATHKNIGHT"] = 28767, -- 40y
    ["DEMONHUNTER"] = 28767, -- 40y
    ["DRUID"] = 28767, -- 40y
    ["EVOKER"] = 24268, -- 25y
    ["HUNTER"] = 28767, -- 40y
    ["MAGE"] = 28767, -- 40y
    ["MONK"] = 28767, -- 40y
    ["PALADIN"] = 835, -- 30y
    ["PRIEST"] = 28767, -- 40y
    ["ROGUE"] = 28767, -- 40y
    ["SHAMAN"] = 28767, -- 40y
    ["WARLOCK"] = 28767, -- 40y
    ["WARRIOR"] = 28767, -- 40y
}

-- local FindSpellIndex
-- if C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
--     FindSpellIndex = function(spellName)
--         if not spellName or spellName == "" then return end
--         return C_SpellBook.FindSpellBookSlotForSpell(spellName)
--     end
-- else
--     local function GetNumSpells()
--         local _, _, offset, numSpells = GetSpellTabInfo(GetNumSpellTabs())
--         return offset + numSpells
--     end

--     FindSpellIndex = function(spellName)
--         if not spellName or spellName == "" then return end
--         for i = 1, GetNumSpells() do
--             local spell = GetSpellBookItemName(i, BOOKTYPE_SPELL)
--             if spell == spellName then
--                 return i
--             end
--         end
--     end
-- end

local UnitInSpellRange
if C_Spell and C_Spell.IsSpellInRange then
    UnitInSpellRange = function(spellName, unit)
        local r = IsSpellInRange(spellName, unit)
        if not F.IsValueNonSecret(r) then return nil end
        return r and true or false
    end
else
    UnitInSpellRange = function(spellName, unit)
        local result = IsSpellInRange(spellName, unit)
        if not F.IsValueNonSecret(result) then return nil end
        return result == 1
    end
end

local rc = CreateFrame("Frame")
rc:RegisterEvent("SPELLS_CHANGED")

local spell_friend, spell_pet, spell_harm, spell_dead
CELL_RANGE_CHECK_FRIENDLY = {}
CELL_RANGE_CHECK_HOSTILE = {}
CELL_RANGE_CHECK_DEAD = {}
CELL_RANGE_CHECK_PET = {}

local function LoadSpellName(spellID, callback)
    if spellID and IsSpellKnown(spellID) then
        local spell = Spell:CreateFromSpellID(spellID)
        spell:ContinueOnSpellLoad(function()
            callback(spell:GetSpellName())
            -- print("Loaded spell for range check:", spellID, spell:GetSpellName())
        end)
    else
        callback(nil)
    end
end

local function SPELLS_CHANGED()
    local friend_id = CELL_RANGE_CHECK_FRIENDLY[playerClass] or friendSpells[playerClass]
    local harm_id = CELL_RANGE_CHECK_HOSTILE[playerClass] or harmSpells[playerClass]
    local dead_id = CELL_RANGE_CHECK_DEAD[playerClass] or deadSpells[playerClass]
    local pet_id = CELL_RANGE_CHECK_PET[playerClass] or petSpells[playerClass]

    LoadSpellName(friend_id, function(name) spell_friend = name end)
    LoadSpellName(harm_id, function(name) spell_harm = name end)
    LoadSpellName(dead_id, function(name) spell_dead = name end)
    LoadSpellName(pet_id, function(name) spell_pet = name end)

    -- F.Debug(
    --     "[RANGE CHECK]",
    --     "\nfriend:", spell_friend or "nil",
    --     "\npet:", spell_pet or "nil",
    --     "\nharm:", spell_harm or "nil",
    --     "\ndead:", spell_dead or "nil"
    -- )
end

local timer
local function DELAYED_SPELLS_CHANGED()
    if timer then timer:Cancel() end
    timer = C_Timer.NewTimer(1, SPELLS_CHANGED)
end

rc:SetScript("OnEvent", DELAYED_SPELLS_CHANGED)

-- Second return (12.1): when the only answer left is UnitInRange's SECRET boolean, it is
-- handed back untouched as `secretInRange` and the first return stays the old "don't know =
-- in range" true, so callers that only read the first value behave exactly as before. A
-- caller that can apply it without reading it (SetAlphaFromBoolean) should. -- fix from MiliUI
function F.IsInRange(unit, check)
    local visible = UnitIsVisible(unit)
    if not F.IsValueNonSecret(visible) or not visible then
        return false
    end

    if UnitIsUnit("player", unit) then
        return true

    elseif not check and F.UnitInGroup(unit) then
        -- NOTE: UnitInRange only works with group players/pets
        --! but not available for PLAYER PET when SOLO
        local inRange, checked = UnitInRange(unit)
        -- Midnight 12.0.0+: UnitInRange returns secret booleans during restricted contexts
        if not F.IsValueNonSecret(checked) then
            return F.IsInRange(unit, true)
        end
        if not checked then
            return F.IsInRange(unit, true)
        end
        return inRange

    else
        local secretInRange
        if UnitCanAssist("player", unit) then -- or UnitCanCooperate("player", unit)
            -- Precautionary, not a confirmed 12.1 crash: neither of these is on the
            -- SecretWhenUnitIdentityRestricted list, but this branch is the NON-group path, so
            -- the unit is by definition one whose identity can be restricted. A boolean test on
            -- a secret boolean is a hard error, and nothing here is worth erroring over -- treat
            -- "unreadable" as "don't rule the unit out" and let the range probes below decide.
            -- (F.ToBool is no use here: it folds "secret" and "false" into the same nil.)
            local connected, samePhase = UnitIsConnected(unit), UnitInSamePhase(unit)
            if (F.IsValueNonSecret(connected) and not connected)
                or (F.IsValueNonSecret(samePhase) and not samePhase) then
                return false
            end

            -- fix from MiliUI: UnitInSpellRange answers nil when it cannot tell (secret, or the
            -- Evoker spell that never answers -- see friendSpells). Returning that nil made the
            -- caller treat the unit as in range; fall through to UnitInRange instead.
            local spellRange
            if UnitIsDead(unit) then
                if spell_dead then
                    spellRange = UnitInSpellRange(spell_dead, unit)
                end
            elseif spell_friend then
                spellRange = UnitInSpellRange(spell_friend, unit)
            end
            if spellRange ~= nil then return spellRange end

            local inRange, checked = UnitInRange(unit)
            -- Midnight 12.0.0+: UnitInRange returns secret booleans during restricted contexts
            if not F.IsValueNonSecret(checked) then
                -- Unreadable: keep it for the caller (second return), then try pet/interact below
                secretInRange = inRange
            elseif checked then
                return inRange
            end

            if UnitIsUnit(unit, "pet") and spell_pet then
                -- no spell_friend, use spell_pet
                return UnitInSpellRange(spell_pet, unit)
            end

        elseif UnitCanAttack("player", unit) then
            if UnitIsDead(unit) then
                return CheckInteractDistance(unit, 4) -- 28 yards
            elseif spell_harm then
                return UnitInSpellRange(spell_harm, unit)
            end
            return IsItemInRange(harmItems[playerClass], unit)
        end

        if not InCombatLockdown() then
            return CheckInteractDistance(unit, 4) -- 28 yards
        end

        return true, secretInRange
    end
end

-------------------------------------------------
-- RangeCheck debug
-------------------------------------------------
local debug = CreateFrame("Frame", "CellRangeCheckDebug", CellParent, "BackdropTemplate")
debug:SetBackdrop({bgFile = Cell.vars.whiteTexture})
debug:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
debug:SetBackdropBorderColor(0, 0, 0, 1)
debug:SetPoint("LEFT", 300, 0)
debug:Hide()

debug.text = debug:CreateFontString(nil, "OVERLAY")
debug.text:SetFont(GameFontNormal:GetFont(), 13, "")
debug.text:SetShadowColor(0, 0, 0)
debug.text:SetShadowOffset(1, -1)
debug.text:SetJustifyH("LEFT")
debug.text:SetSpacing(5)
debug.text:SetPoint("LEFT", 5, 0)

local function GetResult1()
    local inRange, checked = UnitInRange("target")

    return "UnitID: " .. (F.GetTargetUnitID("target") or "target") ..
        "\n|cffffff00F.IsInRange:|r " .. (F.IsInRange("target") and "true" or "false") ..
        "\nUnitInRange: " .. (checked and "checked" or "unchecked") .. " " .. (inRange and "true" or "false") ..
        "\nUnitIsVisible: " .. (UnitIsVisible("target") and "true" or "false") ..
        "\n\nUnitCanAssist: " .. (UnitCanAssist("player", "target") and "true" or "false") ..
        "\nUnitCanCooperate: " .. (UnitCanCooperate("player", "target") and "true" or "false") ..
        "\nUnitCanAttack: " .. (UnitCanAttack("player", "target") and "true" or "false") ..
        "\n\nUnitIsConnected: " .. (UnitIsConnected("target") and "true" or "false") ..
        "\nUnitInSamePhase: " .. (UnitInSamePhase("target") and "true" or "false") ..
        "\nUnitIsDead: " .. (UnitIsDead("target") and "true" or "false") ..
        "\n\nspell_friend: " .. (spell_friend and (spell_friend .. " " .. (UnitInSpellRange(spell_friend, "target") and "true" or "false")) or "none") ..
        "\nspell_dead: " .. (spell_dead and (spell_dead .. " " .. (UnitInSpellRange(spell_dead, "target") and "true" or "false")) or "none") ..
        "\nspell_pet: " .. (spell_pet and (spell_pet .. " " .. (UnitInSpellRange(spell_pet, "target") and "true" or "false")) or "none") ..
        "\nspell_harm: " .. (spell_harm and (spell_harm .. " " .. (UnitInSpellRange(spell_harm, "target") and "true" or "false")) or "none")
end

local function GetResult2()
    if UnitCanAttack("player", "target") then
        return "IsItemInRange: " .. (IsItemInRange(harmItems[playerClass], "target") and "true" or "false") ..
            "\nCheckInteractDistance(28y): " .. (CheckInteractDistance("target", 4) and "true" or "false")
    else
        return "IsItemInRange: " .. (InCombatLockdown() and "notAvailable" or (IsItemInRange(harmItems[playerClass], "target") and "true" or "false")) ..
            "\nCheckInteractDistance(28y): " .. (InCombatLockdown() and "notAvailable" or (CheckInteractDistance("target", 4) and "true" or "false"))
    end
end

debug:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed >= 0.25 then
        self.elapsed = 0
        local result = GetResult1() .. "\n\n" .. GetResult2()
        result = string.gsub(result, "none", "|cffabababnone|r")
        result = string.gsub(result, "true", "|cff00ff00true|r")
        result = string.gsub(result, "false", "|cffff0000false|r")
        result = string.gsub(result, " checked", " |cff00ff00checked|r")
        result = string.gsub(result, "unchecked", "|cffff0000unchecked|r")

        debug.text:SetText("|cffff0066Cell Range Check (Target)|r\n\n" .. result)

        debug:SetSize(debug.text:GetStringWidth() + 10, debug.text:GetStringHeight() + 20)
    end
end)

debug:SetScript("OnEvent", function()
    if not UnitExists("target") then
        debug:Hide()
        return
    end

    debug:Show()
end)

SLASH_CELLRC1 = "/cellrc"
function SlashCmdList.CELLRC()
    if debug:IsEventRegistered("PLAYER_TARGET_CHANGED") then
        debug:UnregisterEvent("PLAYER_TARGET_CHANGED")
        debug:Hide()
    else
        debug:RegisterEvent("PLAYER_TARGET_CHANGED")
        if UnitExists("target") then
            debug:Show()
        end
    end
end

---------------------------------------------------------------------
-- spec data
---------------------------------------------------------------------
if Cell.isMists then

end

-------------------------------------------------
-- Secret value utilities (Patch 12.0.0+)
-------------------------------------------------
-- issecretvalue() and hasanysecretvalues() are native WoW APIs available in 12.0.0+.
-- Convention: these globals are ONLY referenced inside Utils.lua wrapper implementations.
-- All other files use F.IsValueNonSecret(), F.HasAnySecretValues(), etc.

-- Varargs check: returns true if ANY argument is a secret value.
-- Wraps the global hasanysecretvalues() with a Cell.isMidnight guard.
function F.HasAnySecretValues(...)
    if not Cell.isMidnight then return false end
    if not hasanysecretvalues then return false end
    return hasanysecretvalues(...)
end

--! fix from MiliUI: `GetRestrictedActionStatus` / `Enum.RestrictedActionType` do not exist
--! in the shipped client (Blizzard_APIDocumentationGenerated has neither), so the guard
--! below used to be DEAD -- it answered false in every boss fight, and every caller
--! believed auras were readable exactly when they were not. The real predicate is
--! C_Secrets.ShouldAurasBeSecret, the same gate UnitButton_UpdateAuras bails on, so
--! "restricted" now means one thing everywhere. (C_RestrictedActions.IsAddOnRestrictionActive
--! is the per-type form; auras go secret for Combat / Encounter / ChallengeMode / PvPMatch.)
function F.IsAuraRestricted()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        return C_Secrets.ShouldAurasBeSecret() == true
    end
    return false
end

function F.IsCooldownRestricted()
    if C_Secrets and C_Secrets.ShouldCooldownsBeSecret then
        return C_Secrets.ShouldCooldownsBeSecret() == true
    end
    return false
end

-- Per-aura non-secret check: returns true if the aura's fields are real (non-secret) values.
-- On Midnight 12.0.0+, Blizzard flags certain spells as non-secret; their auraInfo fields
-- (spellId, expirationTime, duration, etc.) return real values instead of secrets.
-- If spellId is readable (non-secret), ALL fields for this aura are non-secret.
function F.IsAuraNonSecret(auraInfo)
    if not Cell.isMidnight then return true end
    if not issecretvalue then return true end
    return not issecretvalue(auraInfo.spellId)
end

-- Proactive check: queries whether a spell ID will produce secret aura values.
-- Uses C_Secrets.ShouldSpellAuraBeSecret() if available (Midnight 12.0.0+).
-- Returns true if the spell's aura data will be non-secret (readable).
function F.IsSpellAuraNonSecret(spellId)
    if not Cell.isMidnight then return true end
    if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
        return not C_Secrets.ShouldSpellAuraBeSecret(spellId)
    end
    return false -- assume secret if API unavailable
end

-- Generic check: returns true if a given value is NOT a secret value.
-- Works for any return value from WoW APIs that may produce secrets on Midnight 12.0.0+.
function F.IsValueNonSecret(val)
    if not Cell.isMidnight then return true end
    if not issecretvalue then return true end
    return not issecretvalue(val)
end

-- Inverse of F.IsValueNonSecret: returns true if the value IS a secret value.
-- Call sites in UnitButton/Indicators/Utilities reference this name (see CHANGELOG r276-beta).
function F.IsSecretValue(val)
    if not Cell.isMidnight then return false end
    if not issecretvalue then return false end
    return issecretvalue(val) == true
end

-- Patch 12.1.0: UnitClass/UnitClassBase/UnitRace/UnitGroupRolesAssigned/UnitInRaid/
-- UnitIsGroupLeader/UnitIsGroupAssistant/UnitPhaseReason return secrets when the unit's
-- identity is restricted (not player-controlled and not in the party/raid -- ie. boss/npc/
-- enemy units). UnitIsCharmed/UnitIsPossessed return secrets whenever auras are secret.
--
-- Note that `secret or "DEFAULT"` does NOT work as a fallback: boolean tests on non-boolean
-- secrets are legal, so the secret is truthy and the fallback never fires. Guard explicitly.

-- Secret (or nil) -> default. Use before comparing a value or using it as a table key.
function F.Desecret(val, default)
    if val == nil then return default end
    if not Cell.isMidnight then return val end
    if issecretvalue and issecretvalue(val) then return default end
    return val
end

-- Secret boolean -> nil, otherwise plain true/nil. Boolean tests on secret BOOLEANS are a
-- hard Lua error, so any API returning a secret boolean must go through this.
function F.ToBool(val)
    if Cell.isMidnight and issecretvalue and issecretvalue(val) then return nil end
    if val then return true end
    return nil
end

-- True if the table is secret, or if indexing it would produce secrets / error.
function F.IsSecretTable(t)
    if type(t) ~= "table" then return false end
    if not Cell.isMidnight then return false end
    if issecrettable and issecrettable(t) then return true end
    if canaccesstable and not canaccesstable(t) then return true end
    return false
end

-- 12.1: while auras are secret (combat / encounter / M+ / PvP match) the UNIT_AURA payload is
-- fully secret. The payload table itself is still indexable, but `isFullUpdate` is a secret
-- BOOLEAN -- a boolean test on it is an immediate Lua error -- and addedAuras /
-- updatedAuraInstanceIDs / removedAuraInstanceIDs are secret TABLES, so iterating them errors.
-- Returns false when the payload cannot be diffed.
function F.CanDiffAuraPayload(info)
    if info == nil then return false end
    if not Cell.isMidnight then return true end
    if F.IsSecretValue(info.isFullUpdate) then return false end
    if F.IsSecretTable(info.addedAuras) then return false end
    if F.IsSecretTable(info.updatedAuraInstanceIDs) then return false end
    if F.IsSecretTable(info.removedAuraInstanceIDs) then return false end
    return true
end