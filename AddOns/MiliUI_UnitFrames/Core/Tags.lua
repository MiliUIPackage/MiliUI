------------------------------------------------------------
-- Text tag 引擎
-- 語法：[infotag]、[colortag:infotag]、[colortag_if_cond:文字]、
-- [colortag_ifnot_cond:文字]
--
-- 更新依賴不用 strmatch 猜，改由 GetBuckets() 解析
-- pattern 中的每個 token 查註冊表得出依賴桶集合。
--
-- 渲染（Tags.Render）：
--   pattern 編譯一次（Compile）成片段陣列、快取在 patternCache；每次重畫只走陣列（EmitToken），不再 gsub。
--   秘密值不消毒、不佔位：秘密數字交給 C 端格式化函式（吃秘密值）產字串，秘密字串原樣，
--   兩種都**直接串接**進結果再 SetText（串接秘密字串合法、SetText 吃秘密值）。
--   cache 裡的明文版只給比較與查表用。
------------------------------------------------------------
local _, ns = ...

ns.Tags = {}
local Tags = ns.Tags

local IsSecret = ns.IsSecret
local format, gsub, strmatch = string.format, string.gsub, string.match
local strfind = string.find
-- ⚠ 要宣告在 SECRET_TAGS 之前：那些 closure 用到它，宣告在後面會抓到 nil 全域而靜默失效
local _CSU = C_StringUtil

-- 字面值，不是 pattern 跳脫：結果是照順序串接後直接 SetText，不再過 gsub。
-- （2026-12-04 以前這三個還是舊 gsub 管線的跳脫寫法 "%%"／"%("／"%)"，[%] 會印出兩個百分號）
local specialchars = { nl = "\n", ["%"] = "%", lp = "(", rp = ")" }

------------------------------------------------------------
-- 註冊表
------------------------------------------------------------
-- 明文 info tag → cache 欄位（cache[tag] 直取）；桶依賴
local INFO_TAGS = {
    name = "info", level = "info", race = "info", class = "info",
    creaturetype = "info", classification = "info",
    perchp = "health", percmp = "power",   -- 佔位符路徑，仍列出供 GetBuckets 用
    curhp = "health", maxhp = "health", curmp = "power", maxmp = "power",
    shields = "health", healabsorbs = "health",
    shields_short = "health", healabsorbs_short = "health",
    -- 換小隊只會發 GROUP_ROSTER_UPDATE，那個事件推的是 reaction 桶（Core/Events.lua）
    group = "reaction", group_label = "reaction",
    -- 永恆版：姓氏跟名字同一個事件來；快樂度由 UNIT_HAPPINESS 推 info 桶（Core/Events.lua）
    firstname = "info", surname = "info", fullname = "info", happiness = "info",
}

-- 秘密值 tag：走「佔位符 → 最後串接」管線，值從不進 Lua 字串運算
--   kind = "number"  血量/能量（C 端縮寫）
--   kind = "percent" 百分比（string.format 取整）
--   kind = "string"  名字/種族/職業/生物類型 —— 12.1 對受限身分單位回秘密字串，
--                    但 SetText / 串接 / string.format 都吃秘密字串，直接放行即可；
--                    進 cache 被 Desecret 成空字串才是「副本裡看不到敵人名字」的原因
-- ⚠ 這個 local 必須宣告在 SECRET_TAGS **之前**：下面的 closure 抓的是 upvalue，
-- 放後面會抓到 nil 全域（跟 _CSU 同一個坑）。曲線物件是常數，每次 render 重查沒有意義。
local PERCENT_CURVE = CurveConstants and CurveConstants.ScaleTo100

-- 名＋姓（永恆版）。UnitName 的第二個回傳在永恆是姓氏、在正式服是伺服器名 ⇒ 正式服只回名字。
-- 受限單位的姓氏可能是秘密字串：只判 nil、明文才比空字串，其餘直接串接。
-- ⚠ 要宣告在 SECRET_TAGS 之前（同 _CSU）
local function FullName(u)
    local name, surname = UnitName(u)
    if name == nil or not ns.IS_FOREVER or surname == nil then return name end
    if not IsSecret(surname) and surname == "" then return name end
    return name .. " " .. surname
end

local SECRET_TAGS = {
    curhp = { kind = "number", fn = function(u) return UnitHealth(u) end },
    maxhp = { kind = "number", fn = function(u) return UnitHealthMax(u) end },
    curmp = { kind = "number", fn = function(u) return UnitPower(u) end },
    maxmp = { kind = "number", fn = function(u) return UnitPowerMax(u) end },
    -- ⚠ 第二個參數是 usePredicted，官方預設 true。這裡跟 Core/Cache.lua 的
    -- UpdateHealthFields **是兩條各自獨立的路**：那邊算的是上色與漸層用的
    -- cache.frachp，這邊才是玩家真正看到的 [perchp] 文字。改一邊沒用，
    -- 兩邊都要傳 true。
    -- 下面 percmp 的 false 是對的 —— 能量那支同一個位置是 unmodified。
    perchp = { kind = "percent",
               fn = function(u) return UnitHealthPercent(u, true, PERCENT_CURVE) end },
    -- powerType 傳 nil＝讓引擎解析該單位當前的資源。以前傳 UnitPowerType(u)，那個值
    -- 在受限單位上是秘密值，等於把秘密值塞進列舉參數的位置。
    percmp = { kind = "percent",
               fn = function(u) return UnitPowerPercent(u, nil, false, PERCENT_CURVE) end },
    -- 吸收盾／治療吸收數量：走全域 API，不用計算器。
    -- 無盾時用 C_StringUtil.TruncateWhenZero 讓它輸出空字串——這是官方的
    -- 「秘密數字為 0 就不顯示」管道，插件不必讀值（kind=string 直接串接）
    shields = { kind = "string", fn = function(u)
        if not (UnitGetTotalAbsorbs and _CSU and _CSU.TruncateWhenZero) then return "" end
        return format("%s", _CSU.TruncateWhenZero(UnitGetTotalAbsorbs(u) or 0))
    end },
    healabsorbs = { kind = "string", fn = function(u)
        if not (UnitGetTotalHealAbsorbs and _CSU and _CSU.TruncateWhenZero) then return "" end
        return format("%s", _CSU.TruncateWhenZero(UnitGetTotalHealAbsorbs(u) or 0))
    end },
    -- 縮寫版（吃「數字縮寫」設定；無盾時顯示 0）
    shields_short = { kind = "number", fn = function(u)
        return UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(u) or 0
    end },
    healabsorbs_short = { kind = "number", fn = function(u)
        return UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs(u) or 0
    end },
    -- 永恆版 [name] 預設帶姓氏（一般設定的 showSurname，使用者定案 2026-11-17）；
    -- 不管設定、只要名字的用 [firstname]
    name  = { kind = "string", fn = function(u)
        if ns.IS_FOREVER and ns.db.global.showSurname ~= false then return FullName(u) end
        return (UnitName(u))
    end },
    firstname = { kind = "string", fn = function(u) return (UnitName(u)) end },
    -- 姓氏（永恆版）。UnitName 的第二個回傳在永恆是姓氏、在正式服是伺服器名 ⇒ 正式服一律不輸出。
    -- 受限單位的姓氏可能是秘密字串：只判 nil、明文才比空字串，其餘直接串接。
    surname = { kind = "string", fn = function(u)
        if not ns.IS_FOREVER then return nil end
        local _, surname = UnitName(u)
        return surname
    end },
    -- 名＋姓，空格接（暴雪自己的顯示也是空格）。沒姓氏、或在正式服，就等於 [name]
    fullname = { kind = "string", fn = function(u) return FullName(u) end },
    -- 獵人寵物的快樂度字樣（暴雪的 PET_HAPPINESS1～3 全域字串，各語系都是官方譯名）。
    -- 只有永恆版的寵物框有值，其餘整個 token 不輸出
    happiness = { kind = "string", fn = function(u, uf)
        local mood = ns.Cache.PetHappiness(uf)
        return mood and _G["PET_HAPPINESS" .. mood] or nil
    end },
    -- ⚠ 種族／職業只對「真玩家」有意義。對寵物、載具、被控生物這類
    --   player-controlled 但非玩家的單位：UnitRace 回 nil，UnitClass 回的是
    --   「該單位的名字」——照抄會在種族欄印出寵物名。一律先閘掉。
    race  = { kind = "string", fn = function(u)
        if not ns.ToBool(UnitIsPlayer(u)) then return nil end
        return (UnitRace(u))
    end },
    class = { kind = "string", fn = function(u)
        if not ns.ToBool(UnitIsPlayer(u)) then return nil end
        return (UnitClass(u))
    end },
    creaturetype = { kind = "string", fn = function(u) return UnitCreatureType(u) end },
    -- 團隊小隊編號，不在團隊時整個 token 不輸出。
    -- ⚠ 一定要登記在這裡：不在任何一張表的 token 會掉進字面值路徑，印出「group」字樣。
    group = { kind = "string", fn = function(u, uf)
        local subgroup = ns.Cache.RaidGroup(uf)
        if subgroup == nil then return nil end
        return format("%d", subgroup)
    end },
    -- 帶字樣的版本（zhTW「小隊 3」），字樣是暴雪的 GROUP 全域字串，跟圖示元件的小框同一個詞。
    -- 前綴一定要由 tag 輸出：玩家自己寫在 pattern 裡的字面值，不在團隊時照樣會露出來。
    group_label = { kind = "string", fn = function(u, uf)
        local subgroup = ns.Cache.RaidGroup(uf)
        if subgroup == nil then return nil end
        return format("%s %d", GROUP or "Group", subgroup)
    end },
}

-- 條件（讀 cache 明文）
-- pc / npc 看的是「真玩家」（cache.isPlayer），不是 cache.pc（player-controlled）。
-- 寵物走 npc 分支才會顯示生物類型，不然種族／職業欄會空一片。
-- cache.pc 仍供染色用（寵物要吃主人的職業色）。
local conditions = {
    pc = function(uf) return uf.cache.isPlayer end,
    npc = function(uf) return not uf.cache.isPlayer end,
    dead = function(uf) return uf.cache.dead and not uf.cache.ghost end,
    ghost = function(uf) return uf.cache.ghost end,
    alive = function(uf) return not uf.cache.dead end,
    offline = function(uf) return uf.cache.offline end,
    oor = function(uf) return ns.Cache.IsOOR(uf) end,
    tapped = function(uf) return uf.cache.tapped end,
    afk = function(uf) return uf.cache.afk end,
    dnd = function(uf) return uf.cache.dnd end,
    combat = function(uf) return uf.cache.incombat end,
    helpful = function(uf) return uf.cache.assist end,
    hostile = function(uf) return uf.cache.hostile end,
    attackable = function(uf) return uf.cache.attackable end,
    -- 獵人寵物的快樂度（永恆版的寵物框才會成立）
    unhappy = function(uf) return ns.Cache.PetHappiness(uf) == 1 end,
    content = function(uf) return ns.Cache.PetHappiness(uf) == 2 end,
    happy = function(uf) return ns.Cache.PetHappiness(uf) == 3 end,
}
Tags.conditions = conditions

local CONDITION_BUCKETS = {
    dead = "death", ghost = "death", alive = "death", offline = "death",
    oor = "metro",
    -- 旗標類全部吃 reaction（陣營／PvP／AFK／戰鬥狀態）
    tapped = "reaction", pc = "reaction", npc = "reaction",
    afk = "reaction", dnd = "reaction", combat = "reaction",
    helpful = "reaction", hostile = "reaction", attackable = "reaction",
    unhappy = "info", content = "info", happy = "info",
}

-- ⚠ 每個會隨單位狀態變的色彩方法都要登記，**暗色變體也要**（Core/Colors.lua 的 methods；
--   hpgreen／hpred／gray／solid 是固定色，不必）。漏登記的症狀：那條字只在別的桶重畫時才換色
--   （陣營翻轉、換型態之後顏色停在舊的）。2026-12-04 以前暗色與 classfirst／reactionnpc／petspec 全漏。
local COLOR_BUCKETS = {
    class = "reaction", reaction = "reaction", classreaction = "reaction",
    classdark = "reaction", reactiondark = "reaction", classreactiondark = "reaction",
    classfirst = "reaction", classfirstdark = "reaction",
    reactionnpc = "reaction", reactionnpcdark = "reaction",
    petspec = "reaction", petspecdark = "reaction",       -- 寵物專精變了推的是 reaction 桶
    difficulty = "info", difficultydark = "info",         -- 難度色讀的是等級
    power = "powertype", powerdark = "powertype",
    happiness = "info",
}

------------------------------------------------------------
-- 編譯
--
-- pattern 只解析一次，結果快取在 patternCache（key 就是 pattern 字串）。
-- 以前每次 Render 都要跑最多 20 圈 gsub 找 token、再掃一次佔位符，而目標框有八條
-- 文字、其中數條訂閱 health 桶——等於每個血量事件都重跑一輪字串解析。
--
-- 編譯結果是一個陣列，元素只有兩種：
--   字串  → 原樣輸出的常數片段
--   表    → 一個 token：{ color=色彩方法名, cond=條件名, negate=, secret=info表, tag= }
--
-- 順帶把 \001N 佔位符那整套機制拿掉了：既然是照順序串接，秘密值可以直接串進去
-- （串接秘密字串合法），不必先塞佔位符再回填。少一個管線就少一類 bug。
------------------------------------------------------------
local patternCache = {}

local function CompileToken(token, buckets)
    local pat1, pat2 = strmatch(token, "(.+):(.+)")
    if not (pat1 and pat2) then
        -- 裸 token
        if INFO_TAGS[token] then buckets[INFO_TAGS[token]] = true end
        return { tag = token, secret = SECRET_TAGS[token] }
    end
    -- 色彩方法本身就叫這個名字（[class:name]）
    local clr, cond, negate = pat1, nil, nil
    if not ns.Colors.methods[pat1] then
        local c, cd = strmatch(pat1, "(.+)_if_(.+)")
        if c then
            clr, cond = c, cd
        else
            c, cd = strmatch(pat1, "(.+)_ifnot_(.+)")
            if c then clr, cond, negate = c, cd, true end
        end
    end
    if COLOR_BUCKETS[clr] then buckets[COLOR_BUCKETS[clr]] = true end
    if cond and CONDITION_BUCKETS[cond] then buckets[CONDITION_BUCKETS[cond]] = true end
    if INFO_TAGS[pat2] then buckets[INFO_TAGS[pat2]] = true end
    return { color = clr, cond = cond, negate = negate,
             tag = pat2, secret = SECRET_TAGS[pat2] }
end

local function Compile(pattern)
    local parts, buckets = {}, {}
    local pos, n = 1, #pattern
    while pos <= n do
        local s, e, token = pattern:find("%[(.-)%]", pos)
        if not s then break end
        if s > pos then parts[#parts + 1] = pattern:sub(pos, s - 1) end
        local part = CompileToken(token, buckets)
        parts[#parts + 1] = part
        if part.secret and part.secret.kind ~= "string" then parts.needsNumber = true end
        pos = e + 1
    end
    if pos <= n then parts[#parts + 1] = pattern:sub(pos) end
    parts.buckets = buckets
    return parts
end

local function GetCompiled(pattern)
    local c = patternCache[pattern]
    if not c then
        c = Compile(pattern)
        patternCache[pattern] = c
    end
    return c
end

function Tags.GetBuckets(pattern)
    if not pattern or pattern == "" then return {} end
    return GetCompiled(pattern).buckets
end

------------------------------------------------------------
-- 渲染
------------------------------------------------------------
-- 數字縮寫模式：設定優先；沒設就依語系（中文萬/億，其他 K/M）
local LOCALE = GetLocale()
function Tags.NumberMode()
    local mode = ns.db and ns.db.global.numberFormat
    if mode == "wan" or mode == "km" or mode == "raw" then return mode end
    if LOCALE == "zhTW" or LOCALE == "zhCN" then return "wan" end
    return "km"
end

-- 明文數字（cache 裡只有等級這類小數字）→ 字串；秘密的走 C 端取整
local function SafeNumStr(t)
    if IsSecret(t) then
        if _CSU and _CSU.RoundToNearestString then
            local s = _CSU.RoundToNearestString(t, 1)
            if s then return tostring(s) end
        end
        return ""
    end
    return tostring(t)
end

local function TextFormat(t)
    if type(t) ~= "number" then return tostring(t) end
    return SafeNumStr(t)
end

-- 秘密數字不能在 Lua 算術，縮寫一律交給暴雪 C 端函式：
--   wan = AbbreviateNumbers（依語系：萬/億）／km = AbbreviateLargeNumbers（K/M）
--   raw = BreakUpLargeNumbers（千分位、不縮寫）
-- 百分比用 string.format 取整（也吃秘密值）
-- ⚠ 結果只在 numberFormat / percentDecimals 改動時才會變，但這支原本是**每次
-- render 每條文字**都重推導一遍（一次查表 ＋ 最多三次字串比較）。快取起來，
-- 設定變更時失效即可。
local cachedAbbrev, cachedPctFmt
local function NumberFormatters()
    if not cachedAbbrev then
        local mode = Tags.NumberMode()
        cachedAbbrev = (mode == "wan" and AbbreviateNumbers)
            or (mode == "raw" and BreakUpLargeNumbers)
            or AbbreviateLargeNumbers or AbbreviateNumbers
        cachedPctFmt = (ns.db.global.percentDecimals or 0) > 0 and "%.1f" or "%.0f"
    end
    return cachedAbbrev, cachedPctFmt
end

local function InvalidateNumberFormatters()
    cachedAbbrev, cachedPctFmt = nil, nil
end
ns.RegisterCallback("SettingsApplied", "tags_numfmt", InvalidateNumberFormatters)
ns.RegisterCallback("ProfileChanged", "tags_numfmt", InvalidateNumberFormatters)

-- 一個 token 產出的片段（nil = 什麼都不輸出）
local function EmitToken(p, uf, edb, cache, abbrev, pctFmt)
    local r, g, b
    if p.color then
        local fn = ns.Colors.methods[p.color]
        if not fn then return nil end          -- 認不得的色彩方法 → 整個 token 不顯示
        if p.cond then
            local condfn = conditions[p.cond]
            local hit = condfn and condfn(uf)
            if p.negate then hit = not hit end
            if not hit then return nil end
        end
        r, g, b = fn(uf, edb, nil, nil, nil)
    end

    local body
    if p.secret then
        local v
        if uf.isPreview then
            if p.secret.kind == "string" then
                v = cache[p.tag] or ""
            else
                v = cache.previewValues and cache.previewValues[p.tag] or 0
            end
        else
            v = p.secret.fn(uf.unit, uf)
        end
        if v == nil then return nil end        -- 例：對非玩家單位查 UnitRace
        if p.secret.kind == "percent" then
            body = format(pctFmt, v)
        elseif p.secret.kind == "string" then
            body = v                           -- 秘密字串直接串接，不做任何字串運算
        else
            body = abbrev and abbrev(v) or v
            if not IsSecret(body) then
                -- 只有輸出裡真的有空白時才跑 gsub。這條落在每次血量／能量事件的
                -- 每個數值 token 上，而 zhTW 的「萬／億」輸出根本沒有空白 ⇒
                -- 幾乎永遠不命中，卻每次都配置結果字串與比對狀態。
                body = tostring(body)
                if strfind(body, " ", 1, true) then
                    body = gsub(body, " ([KMBTkmbt])", "%1")
                end
            end
        end
    elseif p.color then
        local itag = cache[p.tag] or specialchars[p.tag] or p.tag
        if itag == true then itag = p.tag end
        if itag == nil or itag == "" or IsSecret(itag) then return nil end
        body = TextFormat(itag)
    else
        local val = cache[p.tag] or specialchars[p.tag] or p.tag
        if IsSecret(val) then return nil end
        body = TextFormat(val)
    end

    -- 色碼要做 *255 算術，秘密職業色（C_ClassColor 管道）做不到 → 不上色
    if r and not IsSecret(r) then
        return format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) .. body .. "|r"
    end
    return body
end

-- fs 可為 nil（僅想取回字串時）；edb 供 colormethod 取 fontcolor alpha
function Tags.Render(uf, fs, pattern, edb)
    if not pattern or pattern == "" then
        if fs then fs:SetText("") end
        return ""
    end
    local parts = GetCompiled(pattern)
    local cache = uf.cache
    local abbrev, pctFmt
    if parts.needsNumber then abbrev, pctFmt = NumberFormatters() end

    local out = ""
    for i = 1, #parts do
        local p = parts[i]
        if type(p) == "string" then
            out = out .. p
        else
            local piece = EmitToken(p, uf, edb, cache, abbrev, pctFmt)
            if piece ~= nil then out = out .. piece end
        end
    end

    if fs then fs:SetText(out) end
    return out
end
