------------------------------------------------------------
-- 文字標籤引擎（Core/Tags.lua）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/Tags_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 這裡守的是：
--   1. GetBuckets：每種 token 的依賴桶（v22 遷移靠它把文字分給血條／能量條，桶錯了文字就搬錯家，
--      也決定文字什麼時候重畫）
--   2. 編譯快取：同一 pattern 只編譯一次
--   3. Render：字面值、裸 token、色彩 token、條件 token、特殊字元、沒登記的 token
--   4. 數字格式：萬／K／千分位、語系預設、設定變更才失效的快取、百分比小數
--   5. 秘密值：不比較、不算術，直接串接進結果交給 SetText
-- 秘密值用假物件模擬：比較／算術／取長度直接炸（跟遊戲裡一樣），串接得到新的秘密值；
-- string.format 換成「吃秘密值」的版本（C 端的 format 本來就吃）。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")

------------------------------------------------------------
-- 假秘密值
------------------------------------------------------------
local plain = setmetatable({}, { __mode = "k" })
local SecretMT = {}
local function boom() error("對秘密值做了運算", 2) end
for _, k in ipairs({ "__lt", "__le", "__add", "__sub", "__mul", "__div", "__unm", "__len", "__index", "__tostring" }) do
    SecretMT[k] = boom
end
local function Secret(v)
    local s = setmetatable({}, SecretMT)
    plain[s] = v
    return s
end
local function IsSecretFake(v) return getmetatable(v) == SecretMT end
local function Plain(v) if IsSecretFake(v) then return plain[v] end return v end
SecretMT.__concat = function(a, b) return Secret(tostring(Plain(a)) .. tostring(Plain(b))) end

local realFormat = string.format
local function SecretFormat(fmt, ...)
    local args, any = { ... }, false
    for i = 1, select("#", ...) do
        if IsSecretFake(args[i]) then any = true; args[i] = plain[args[i]] end
    end
    local s = realFormat(fmt, table.unpack(args, 1, select("#", ...)))
    if any then return Secret(s) end
    return s
end

------------------------------------------------------------
-- 載入（locale 可換：數字格式的語系預設）
------------------------------------------------------------
local function Load(locale)
    local callbacks = {}
    local ns, G = Env.Load(here .. "/..", {
        setup = function(G, ns)
            G.issecretvalue = IsSecretFake
            G.GetLocale = function() return locale end
            G.string = setmetatable({ format = SecretFormat }, { __index = string })
            G.C_StringUtil = {
                TruncateWhenZero = function(v)
                    if IsSecretFake(v) then return Secret(plain[v] == 0 and "" or tostring(plain[v])) end
                    return v == 0 and "" or tostring(v)
                end,
                RoundToNearestString = function(v) return Secret(tostring(math.floor(plain[v] + 0.5))) end,
            }
            G.CurveConstants = { ScaleTo100 = "CURVE100" }
            ns.RegisterCallback = function(event, owner, fn) callbacks[event] = fn end
        end,
        before = { "Libs/MiliUIWidgets/Secret.lua" },
        want = { "Secret" },
    })
    return ns, G, callbacks
end

local ns, G, callbacks = Load("zhTW")
local Tags = ns.Tags

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function keys(t)
    local out = {}
    for k in pairs(t or {}) do out[#out + 1] = tostring(k) end
    table.sort(out)
    return table.concat(out, ",")
end
local function show(s) return (tostring(Plain(s)):gsub("\n", "\\n"):gsub("|", "¦")) end

------------------------------------------------------------
-- 共用的假環境：色彩方法、Cache、單位 API、數字縮寫
------------------------------------------------------------
local methodHits = 0
local function Install(ns_, G_)
    local real = {
        class = function() return 1, 0, 0 end,
        reaction = function() return 0, 1, 0 end,
        classdark = function() return 0, 0, 1 end,
        power = function() return 0, 0, 1 end,
        difficulty = function() return 1, 1, 0 end,
        red = function() return 1, 0, 0 end,
        happiness = function() return 0, 1, 1 end,
        secretcolor = function() return Secret(1), Secret(0), Secret(0) end,
    }
    -- 每次查色彩方法都記一筆：編譯期與渲染期都會查，用來觀察「第二次沒再編譯」
    ns_.Colors = { methods = setmetatable({}, { __index = function(_, k) methodHits = methodHits + 1 return real[k] end }) }
    ns_.Cache = {
        IsOOR = function(uf) return uf.cache.oor end,
        PetHappiness = function(uf) return uf.cache.mood end,
        RaidGroup = function(uf) return uf.cache.subgroup end,
    }
    ns_.db = { global = {} }
    G_.GROUP = "小隊"
    G_.PET_HAPPINESS1, G_.PET_HAPPINESS2, G_.PET_HAPPINESS3 = "不高興", "滿足", "高興"
    G_.UnitName = function() return "米利", "暴風" end
    G_.UnitIsPlayer = function() return true end
    G_.UnitRace = function() return "人類" end
    G_.UnitClass = function() return "法師" end
    G_.UnitCreatureType = function() return "野獸" end
    G_.UnitHealth = function() return 123456 end
    G_.UnitHealthMax = function() return 200000 end
    G_.UnitPower = function() return 50 end
    G_.UnitPowerMax = function() return 100 end
    G_.UnitHealthPercent = function() return 61.73 end
    G_.UnitPowerPercent = function() return 50 end
    G_.UnitGetTotalAbsorbs = function() return 0 end
    G_.UnitGetTotalHealAbsorbs = function() return 0 end
    G_.AbbreviateNumbers = function(v) return "W" .. tostring(Plain(v)) end
    G_.AbbreviateLargeNumbers = function(v) return "K" .. tostring(Plain(v)) end
    G_.BreakUpLargeNumbers = function(v) return "R" .. tostring(Plain(v)) end
end
Install(ns, G)

-- 假 FontString：記下 SetText 收到的值
local function FS()
    local fs = { calls = 0 }
    function fs:SetText(v) self.text = v; self.calls = self.calls + 1 end
    return fs
end
local function UF(cache)
    return { unit = "target", cache = cache or {} }
end
local function R(pattern, cache, uf)
    uf = uf or UF(cache)
    local fs = FS()
    local ret = Tags.Render(uf, fs, pattern, nil)
    return fs.text, ret, fs
end

------------------------------------------------------------
-- 1. GetBuckets
------------------------------------------------------------
do
    check("GetBuckets(nil) ⇒ 空表", next(Tags.GetBuckets(nil)) == nil)
    check("GetBuckets(\"\") ⇒ 空表", next(Tags.GetBuckets("")) == nil)
    check("只有字面值 ⇒ 沒有任何桶", next(Tags.GetBuckets("HP: / 血量")) == nil)

    -- 裸 token 的桶（照 INFO_TAGS 註冊表）
    local BARE = {
        name = "info", level = "info", race = "info", class = "info", creaturetype = "info", classification = "info",
        firstname = "info", surname = "info", fullname = "info", happiness = "info",
        curhp = "health", maxhp = "health", perchp = "health",
        shields = "health", healabsorbs = "health", shields_short = "health", healabsorbs_short = "health",
        curmp = "power", maxmp = "power", percmp = "power",
        group = "reaction", group_label = "reaction",
    }
    for tag, bucket in pairs(BARE) do
        local b = Tags.GetBuckets("[" .. tag .. "]")
        check(("[%s] ⇒ 只有 %s 桶"):format(tag, bucket), keys(b) == bucket, keys(b))
    end

    check("沒登記的 token ⇒ 沒有桶", next(Tags.GetBuckets("[foo]")) == nil)
    check("特殊字元 [nl][%][lp][rp] ⇒ 沒有桶", next(Tags.GetBuckets("[nl][%][lp][rp]")) == nil)
    check("[dead] 這種條件名當裸 token ⇒ 沒有桶", next(Tags.GetBuckets("[dead]")) == nil)

    -- 色彩 token：色彩方法的桶 ＋ 內容的桶
    local COLORED = {
        ["[class:name]"] = "info,reaction",
        ["[reaction:level]"] = "info,reaction",
        ["[classreaction:curhp]"] = "health,reaction",
        ["[power:curmp]"] = "power,powertype",
        ["[power:perchp]"] = "health,powertype",
        ["[difficulty:level]"] = "info",
        ["[happiness:happiness]"] = "info",
        ["[red:curhp]"] = "health",              -- 不在 COLOR_BUCKETS 的色彩方法不加桶
        ["[class:HP]"] = "reaction",             -- 內容是字面值
    }
    for p, want in pairs(COLORED) do
        local b = Tags.GetBuckets(p)
        check(p .. " ⇒ " .. want, keys(b) == want, keys(b))
    end

    -- 條件 token
    local CONDS = {
        ["[red_if_dead:死亡]"] = "death",
        ["[red_if_ghost:鬼魂]"] = "death",
        ["[red_ifnot_alive:x]"] = "death",
        ["[gray_if_offline:離線]"] = "death",
        ["[gray_if_oor:name]"] = "info,metro",
        ["[red_if_combat:x]"] = "reaction",
        ["[class_if_pc:name]"] = "info,reaction",
        ["[reaction_if_npc:creaturetype]"] = "info,reaction",
        ["[red_if_hostile:x]"] = "reaction",
        ["[red_if_tapped:x]"] = "reaction",
        ["[red_if_afk:x]"] = "reaction",
        ["[red_if_dnd:x]"] = "reaction",
        ["[red_if_helpful:x]"] = "reaction",
        ["[red_if_attackable:x]"] = "reaction",
        ["[red_if_unhappy:x]"] = "info",
        ["[red_if_content:x]"] = "info",
        ["[red_if_happy:x]"] = "info",
        ["[power_ifnot_dead:curmp]"] = "death,power,powertype",
        ["[red_if_nosuchcond:x]"] = "",          -- 認不得的條件不加桶
    }
    for p, want in pairs(CONDS) do
        local b = Tags.GetBuckets(p)
        check(p .. " ⇒ " .. (want == "" and "（無）" or want), keys(b) == want, keys(b))
    end

    -- 混合 pattern：桶是聯集（v22 遷移看 health／power 是否單獨存在）
    check("[curhp] / [maxhp] ⇒ 只有 health（v22 會搬到血條）", keys(Tags.GetBuckets("[curhp] / [maxhp]")) == "health")
    check("[perchp]% 字面值不影響 ⇒ health", keys(Tags.GetBuckets("[perchp]%")) == "health")
    check("[curmp]（[percmp]%）⇒ 只有 power（v22 會搬到能量條）", keys(Tags.GetBuckets("[curmp]（[percmp]%）")) == "power")
    check("[curhp] [curmp] ⇒ health＋power（v22 留在框層）", keys(Tags.GetBuckets("[curhp] [curmp]")) == "health,power")
    check("[name] [level] ⇒ 只有 info", keys(Tags.GetBuckets("[name] [level]")) == "info")
    check("[class:name] [red_if_dead:死亡] [curhp] ⇒ 四個桶的聯集",
        keys(Tags.GetBuckets("[class:name] [red_if_dead:死亡] [curhp]")) == "death,health,info,reaction")
    check("[class:curhp]（帶色的血量）⇒ health＋reaction，沒有 power",
        keys(Tags.GetBuckets("[class:curhp]")) == "health,reaction")

    -- 括號邊界
    check("沒收尾的 [ ⇒ 當字面值、沒有桶", next(Tags.GetBuckets("[curhp")) == nil)
    check("[] 空 token ⇒ 沒有桶、不拋錯", pcall(Tags.GetBuckets, "a[]b") and next(Tags.GetBuckets("a[]b")) == nil)
    check("多個冒號 [a:b:curhp] ⇒ 最後一段是內容（health）", keys(Tags.GetBuckets("[red:x:curhp]")) == "health")

    -- 會隨單位狀態變的色彩方法都要有桶，暗色變體也要（2026-12-04 以前漏登記，陣營翻轉後文字顏色不會重畫）
    for _, m in ipairs({ "classdark", "reactiondark", "classreactiondark", "classfirst", "classfirstdark",
                         "reactionnpc", "reactionnpcdark", "petspec", "petspecdark" }) do
        check("[" .. m .. ":name] ⇒ info＋reaction", keys(Tags.GetBuckets("[" .. m .. ":name]")) == "info,reaction",
            keys(Tags.GetBuckets("[" .. m .. ":name]")))
    end
    check("[difficultydark:level] 有 info 桶", Tags.GetBuckets("[difficultydark:level]").info == true)
    check("[powerdark:curmp] ⇒ power＋powertype", Tags.GetBuckets("[powerdark:curmp]").powertype == true)
    -- 登記表對得上 Colors.methods：每個方法要嘛有桶、要嘛在固定色名單裡（新加色彩方法忘了登記會在這裡紅）
    local FIXED = { hpgreen = true, hpgreendark = true, hpred = true, hpreddark = true,
                    gray = true, solid = true, custom = true, hide = true }
    local missing = {}
    for m in pairs(ns.Colors.methods) do
        if not FIXED[m] and next(Tags.GetBuckets("[" .. m .. ":zz]")) == nil then missing[#missing + 1] = m end
    end
    table.sort(missing)
    check("每個會變的色彩方法都有登記桶", #missing == 0, table.concat(missing, ","))
end

------------------------------------------------------------
-- 2. 編譯快取
------------------------------------------------------------
do
    local a = Tags.GetBuckets("[name] 快取測試")
    local b = Tags.GetBuckets("[name] 快取測試")
    check("同一 pattern 兩次 GetBuckets ⇒ 同一張表（沒有重編）", a == b)
    check("不同 pattern ⇒ 不同表", Tags.GetBuckets("[level] 快取測試") ~= a)

    local p = "[class:name] 快取渲染"
    methodHits = 0
    R(p, {})
    local first = methodHits          -- 編譯查一次 ＋ 渲染查一次
    methodHits = 0
    R(p, {})
    local second = methodHits         -- 只剩渲染那一次
    check("第一次 Render 會編譯（查色彩方法 2 次）", first == 2, first)
    check("第二次 Render 不再編譯（只查 1 次）", second == 1, second)
    methodHits = 0
    Tags.GetBuckets(p)
    check("Render 過的 pattern 再問 GetBuckets 也不重編", methodHits == 0, methodHits)
end

------------------------------------------------------------
-- 3. Render：明文
------------------------------------------------------------
do
    local text, ret, fs = R("", {})
    check("空 pattern ⇒ SetText(\"\")、回傳 \"\"", text == "" and ret == "" and fs.calls == 1)
    text, ret = R(nil, {})
    check("nil pattern ⇒ SetText(\"\")", text == "")
    local ok, out = pcall(Tags.Render, UF({}), nil, "[name]", nil)
    check("fs 是 nil ⇒ 只回字串、不拋錯", ok and out == "米利", out)

    check("只有字面值 ⇒ 原樣", R("HP 血量", {}) == "HP 血量")
    check("[name] ⇒ UnitName", R("[name]", {}) == "米利")
    check("前後字面值照順序串接", R("<[name]>", {}) == "<米利>")
    check("[firstname] ⇒ 名字", R("[firstname]", {}) == "米利")
    check("[creaturetype] ⇒ UnitCreatureType", R("[creaturetype]", {}) == "野獸")
    check("[race] [class] 對玩家 ⇒ 種族職業", R("[race] [class]", {}) == "人類 法師")
    G.UnitIsPlayer = function() return false end
    check("[race] [class] 對非玩家 ⇒ 兩個都不輸出（不會印出寵物名）", R("[race]|[class]", {}) == "|")
    G.UnitIsPlayer = function() return true end

    check("[level] 讀 cache 數字 ⇒ 字串", R("Lv[level]", { level = 80 }) == "Lv80")
    check("[classification] 讀 cache 字串", R("[classification]", { classification = "菁英" }) == "菁英")
    check("（已知行為）沒登記的 token 原樣印出 token 名", R("[foo]", {}) == "foo")
    check("[] 空 token ⇒ 什麼都不印", R("a[]b", {}) == "ab")
    check("[nl] ⇒ 換行", R("A[nl]B", {}) == "A\nB")
    -- 特殊字元是字面值（2026-12-04 以前還是舊 gsub 管線的跳脫寫法，[%] 會印出兩個百分號）
    check("[%] ⇒ 一個百分號", R("[%]", {}) == "%", show(R("[%]", {})))
    check("[lp] ⇒ (", R("[lp]", {}) == "(", show(R("[lp]", {})))
    check("[rp] ⇒ )", R("[rp]", {}) == ")", show(R("[rp]", {})))
    -- 現況：條件名當裸 token 會讀 cache 的布林
    check("（現況）裸 [dead] 在 cache.dead=true 時印出 true", R("[dead]", { dead = true }) == "true")

    -- 色彩
    check("[class:name] ⇒ 色碼包起來", R("[class:name]", {}) == "|cffff0000米利|r", show(R("[class:name]", {})))
    check("[reaction:HP] 字面內容也上色", R("[reaction:HP]", {}) == "|cff00ff00HP|r")
    check("[red:level] 讀 cache", R("[red:level]", { level = 70 }) == "|cffff000070|r")
    check("[red:nl] 特殊字元也能上色", R("[red:nl]", {}) == "|cffff0000\n|r")
    check("認不得的色彩方法 ⇒ 整個 token 不輸出", R("a[nosuch:name]b", {}) == "ab")
    check("帶色、cache 值是空字串 ⇒ 不輸出", R("[red:classification]", { classification = "" }) == "")
    check("帶色、cache 值是 true ⇒ 印 token 名", R("[red:flag]", { flag = true }) == "|cffff0000flag|r")

    -- 條件
    check("_if_ 成立 ⇒ 輸出", R("[red_if_dead:死亡]", { dead = true }) == "|cffff0000死亡|r")
    check("_if_ 不成立 ⇒ 不輸出", R("[red_if_dead:死亡]", { dead = false }) == "")
    check("dead 不含鬼魂", R("[red_if_dead:死亡]", { dead = true, ghost = true }) == "")
    check("ghost 條件", R("[red_if_ghost:鬼魂]", { dead = true, ghost = true }) == "|cffff0000鬼魂|r")
    check("_ifnot_ 反過來：活著才輸出", R("[red_ifnot_dead:活著]", { dead = false }) == "|cffff0000活著|r"
        and R("[red_ifnot_dead:活著]", { dead = true }) == "")
    check("alive 條件", R("[red_if_alive:x]", { dead = nil }) == "|cffff0000x|r")
    check("pc／npc 看 isPlayer", R("[red_if_pc:P][red_if_npc:N]", { isPlayer = true }) == "|cffff0000P|r"
        and R("[red_if_pc:P][red_if_npc:N]", { isPlayer = false }) == "|cffff0000N|r")
    check("oor 走 Cache.IsOOR", R("[red_if_oor:遠]", { oor = true }) == "|cffff0000遠|r" and R("[red_if_oor:遠]", {}) == "")
    check("happy 走 Cache.PetHappiness", R("[red_if_happy:H]", { mood = 3 }) == "|cffff0000H|r" and R("[red_if_happy:H]", { mood = 2 }) == "")
    check("認不得的條件 + _if_ ⇒ 不輸出", R("[red_if_nosuch:x]", {}) == "")
    check("（現況）認不得的條件 + _ifnot_ ⇒ 輸出", R("[red_ifnot_nosuch:x]", {}) == "|cffff0000x|r")
    check("條件 token 的內容可以是秘密值 tag", R("[class_if_pc:name]", { isPlayer = true }) == "|cffff0000米利|r")
    check("條件裡的色彩方法不存在 ⇒ 不輸出（就算條件成立）", R("[nosuch_if_dead:x]", { dead = true }) == "")

    -- 團隊小隊、快樂度
    check("[group] 不在團隊 ⇒ 不輸出", R("G[group]", {}) == "G")
    check("[group] 在第 3 隊 ⇒ 3", R("[group]", { subgroup = 3 }) == "3")
    check("[group_label] ⇒ 暴雪 GROUP 字樣＋編號", R("[group_label]", { subgroup = 3 }) == "小隊 3")
    check("[happiness] ⇒ PET_HAPPINESS 全域字串", R("[happiness]", { mood = 2 }) == "滿足")
    check("[happiness] 沒有快樂度 ⇒ 不輸出", R("[happiness]", {}) == "")

    -- 正式服：surname 不輸出、fullname＝name
    ns.IS_FOREVER = nil
    check("正式服 [surname] ⇒ 不輸出（第二個回傳是伺服器名）", R("[surname]", {}) == "")
    check("正式服 [fullname] ⇒ 只有名字", R("[fullname]", {}) == "米利")
    -- 永恆版
    ns.IS_FOREVER = true
    check("永恆版 [fullname] ⇒ 名＋空格＋姓", R("[fullname]", {}) == "米利 暴風")
    check("永恆版 [name] 預設帶姓", R("[name]", {}) == "米利 暴風")
    ns.db.global.showSurname = false
    check("永恆版 showSurname=false ⇒ [name] 只有名字", R("[name]", {}) == "米利")
    check("永恆版 [surname]", R("[surname]", {}) == "暴風")
    G.UnitName = function() return "米利", "" end
    check("永恆版姓氏是空字串 ⇒ [fullname] 不多空格", R("[fullname]", {}) == "米利")
    G.UnitName = function() return "米利", "暴風" end
    ns.IS_FOREVER, ns.db.global.showSurname = nil, nil
end

------------------------------------------------------------
-- 4. 數字格式
------------------------------------------------------------
do
    local function Reset() callbacks.SettingsApplied() end
    check("登記了 SettingsApplied／ProfileChanged 讓數字格式快取失效",
        type(callbacks.SettingsApplied) == "function" and type(callbacks.ProfileChanged) == "function")

    ns.db.global.numberFormat = nil; Reset()
    check("zhTW 沒設 ⇒ NumberMode＝wan", Tags.NumberMode() == "wan")
    check("wan ⇒ AbbreviateNumbers", R("[curhp]", {}) == "W123456", show(R("[curhp]", {})))
    ns.db.global.numberFormat = "km"
    check("NumberMode 讀設定（km）", Tags.NumberMode() == "km")
    check("改了設定但沒發事件 ⇒ 仍是快取的格式（wan）", R("[curhp]", {}) == "W123456")
    callbacks.ProfileChanged()
    check("ProfileChanged 之後 ⇒ km（AbbreviateLargeNumbers）", R("[curhp]", {}) == "K123456")
    ns.db.global.numberFormat = "raw"; Reset()
    check("raw ⇒ BreakUpLargeNumbers", R("[maxhp]", {}) == "R200000")
    ns.db.global.numberFormat = "bogus"; Reset()
    check("認不得的設定值 ⇒ 退回語系預設（zhTW＝wan）", Tags.NumberMode() == "wan")
    ns.db = nil
    check("ns.db 還沒建好 ⇒ NumberMode 不拋錯、用語系預設", pcall(Tags.NumberMode) and Tags.NumberMode() == "wan")
    check("ns.db 還沒建好、只有字串 token ⇒ Render 不碰數字格式", pcall(Tags.Render, UF({}), nil, "[name]") )
    ns.db = { global = {} }

    -- 縮寫後的空白：「1.2 K」⇒「1.2K」，其他空白不動
    ns.db.global.numberFormat = "km"; Reset()
    G.AbbreviateLargeNumbers = function(v) return "1.2 K" end
    check("縮寫輸出「1.2 K」⇒ 拿掉單位前的空白", R("[curhp]", {}) == "1.2K")
    G.AbbreviateLargeNumbers = function(v) return "12 345" end
    check("（快取的是函式參照）換了全域但沒失效 ⇒ 還是舊的那支", R("[curhp]", {}) == "1.2K")
    Reset()
    check("不是單位前的空白保留", R("[curhp]", {}) == "12 345")
    G.AbbreviateLargeNumbers = function(v) return "K" .. tostring(Plain(v)) end
    Reset()

    check("[curmp]/[maxmp]", R("[curmp]/[maxmp]", {}) == "K50/K100")
    G.UnitGetTotalAbsorbs = function() return 3000 end
    check("[shields_short] 走縮寫", R("[shields_short]", {}) == "K3000")
    check("[shields] 有盾 ⇒ 數字字串", R("[shields]", {}) == "3000")
    G.UnitGetTotalAbsorbs = function() return 0 end
    check("[shields] 沒盾 ⇒ 空字串（TruncateWhenZero）", R("盾[shields]", {}) == "盾")
    check("[shields_short] 沒盾 ⇒ 顯示 0 的縮寫", R("[shields_short]", {}) == "K0")

    -- 百分比
    local got = {}
    G.UnitHealthPercent = function(u, pred, curve) got.hp = { u, pred, curve } return 61.73 end
    G.UnitPowerPercent = function(u, pt, unmod, curve) got.mp = { u, pt, unmod, curve, n = select("#", u, pt, unmod, curve) } return 49.5 end
    ns.db.global.percentDecimals = 0; Reset()
    check("[perchp] 取整", R("[perchp]%", {}) == "62%", show(R("[perchp]%", {})))
    check("[perchp] 傳 usePredicted＝true 與 ScaleTo100 曲線", got.hp[1] == "target" and got.hp[2] == true and got.hp[3] == "CURVE100")
    R("[percmp]", {})
    check("[percmp] 傳 powerType＝nil、unmodified＝false、曲線", got.mp[2] == nil and got.mp[3] == false and got.mp[4] == "CURVE100")
    ns.db.global.percentDecimals = 1; Reset()
    check("percentDecimals=1 ⇒ 一位小數", R("[perchp]", {}) == "61.7")
    ns.db.global.percentDecimals = nil; Reset()

    -- 預覽：不呼叫單位 API，讀 cache
    local uf = UF({ previewValues = { curhp = 777 }, name = "預覽名" })
    uf.isPreview = true
    G.UnitHealth = function() error("預覽不該呼叫 UnitHealth") end
    local ok, out = pcall(Tags.Render, uf, nil, "[name] [curhp] [maxhp]")
    check("預覽：字串讀 cache、數字讀 previewValues、缺的當 0", ok and out == "預覽名 K777 K0", show(out))
    uf.cache.name = nil
    check("預覽：cache 沒有名字 ⇒ 空字串", Tags.Render(uf, nil, "<[name]>") == "<>")
    G.UnitHealth = function() return 123456 end
end

-- 語系預設：非中文 ⇒ km
do
    local ns2, G2 = Load("enUS")
    Install(ns2, G2)
    check("enUS 沒設 ⇒ NumberMode＝km", ns2.Tags.NumberMode() == "km")
    check("enUS 沒設 ⇒ [curhp] 走 AbbreviateLargeNumbers", ns2.Tags.Render(UF({}), nil, "[curhp]") == "K123456")
    local ns3 = Load("zhCN")
    ns3.db = { global = {} }
    check("zhCN 沒設 ⇒ NumberMode＝wan", ns3.Tags.NumberMode() == "wan")
end

------------------------------------------------------------
-- 5. 秘密值：不比較、不算術，直接串接
------------------------------------------------------------
do
    callbacks.SettingsApplied()
    ns.db.global.numberFormat = "km"; callbacks.SettingsApplied()

    G.UnitName = function() return Secret("首領") end
    local text, ret, fs
    local ok, err = pcall(function() text, ret, fs = R("<[name]>", {}) end)
    check("秘密名字：不拋錯", ok, err)
    check("秘密名字：串接結果仍是秘密值", ok and IsSecretFake(text))
    check("秘密名字：內容照順序串進去", ok and Plain(text) == "<首領>", ok and show(text))
    check("秘密名字：SetText 收到的就是回傳值", ok and text == ret)

    ok, err = pcall(function() text = R("[class:name]", {}) end)
    check("秘密名字＋明文色碼：照樣上色", ok and Plain(text) == "|cffff0000首領|r", ok and show(text) or err)
    ok, err = pcall(function() text = R("[secretcolor:name]", {}) end)
    check("秘密的顏色分量 ⇒ 不做 *255、不上色，只輸出內容", ok and Plain(text) == "首領", ok and show(text) or err)
    G.UnitName = function() return "米利", "暴風" end

    -- 永恆版：秘密姓氏只判 nil、不跟空字串比
    ns.IS_FOREVER = true
    G.UnitName = function() return "米利", Secret("暴風") end
    ok, err = pcall(function() text = R("[fullname]", {}) end)
    check("永恆版秘密姓氏：不比較、直接串接", ok and Plain(text) == "米利 暴風", ok and show(text) or err)
    ns.IS_FOREVER = nil
    G.UnitName = function() return "米利", "暴風" end

    G.UnitHealth = function() return Secret(98765) end
    G.UnitHealthPercent = function() return Secret(42.4) end
    ok, err = pcall(function() text = R("[curhp] ([perchp]%)", {}) end)
    check("秘密血量／百分比：不拋錯", ok, err)
    check("秘密血量／百分比：縮寫與 format 交給 C 端、結果串接", ok and Plain(text) == "K98765 (42%)", ok and show(text))
    G.AbbreviateLargeNumbers = function(v) return Secret("1.2 K") end
    callbacks.SettingsApplied()
    ok, err = pcall(function() text = R("[curhp]", {}) end)
    check("秘密的縮寫輸出 ⇒ 不跑 gsub（空白留著）", ok and Plain(text) == "1.2 K", ok and show(text) or err)
    G.AbbreviateLargeNumbers = function(v) return "K" .. tostring(Plain(v)) end
    callbacks.SettingsApplied()
    G.UnitHealth = function() return 123456 end
    G.UnitHealthPercent = function() return 61.73 end

    G.UnitGetTotalAbsorbs = function() return Secret(0) end
    ok, err = pcall(function() text = R("盾[shields]", {}) end)
    check("秘密的吸收量 0 ⇒ TruncateWhenZero 給空（不由 Lua 判 0）", ok and Plain(text) == "盾", ok and show(text) or err)
    G.UnitGetTotalAbsorbs = function() return 0 end

    -- cache 裡的秘密值：明文路徑不碰它，整個 token 不輸出
    ok, err = pcall(function() text = R("a[classification]b", { classification = Secret("菁英") }) end)
    check("cache 裡的秘密值（不帶色）⇒ token 不輸出、不拋錯", ok and text == "ab", ok and show(text) or err)
    ok, err = pcall(function() text = R("a[red:level]b", { level = Secret(80) }) end)
    check("cache 裡的秘密值（帶色）⇒ token 不輸出、不拋錯", ok and text == "ab", ok and show(text) or err)
end

print("Tags: " .. passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
