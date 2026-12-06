------------------------------------------------------------
-- 設定檔遷移鏈（Core/Migrations.lua 的 PROFILE_MIGRATIONS）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/Migration_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 遊戲裡遷移只跑一次、錯了不報錯，壞掉的症狀是「某些玩家的設定怪怪的」。這裡守的是：
--   1. 版本號與遷移表對得上（加了步驟忘記 bump、bump 了沒寫步驟、用到作廢的 12 號）
--   2. 每一步在各種殘缺的存檔上都不拋錯（缺表、型別不對、空的）
--   3. 每一步都不會動到**現在的**預設值（值閘寫錯、或改了遷移忘了改 BuildDefaults）
--   4. 舊版本的真實預設存檔（fixtures/，make_fixture.sh 產的）補到現在：不拋錯、補完之後跟現在的預設值型別相容
--   5. 匯入與登入兩條路（MigrateProfile／Migrate）版本閘的行為
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns = Env.Load(here .. "/..")
local DB, MiliUIDB = ns.DB, ns.MiliUIDB
local DeepCopy, Diff = Env.DeepCopy, Env.Diff

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function head(list, n)
    local out = {}
    for i = 1, math.min(#list, n or 5) do out[#out + 1] = list[i] end
    return table.concat(out, "；") .. (#list > (n or 5) and ("…共 " .. #list .. " 筆") or "")
end

-- 遷移表是 Core/Migrations.lua 的 local，不為了測試多開一個出口：攔共用層的 Migrate 拿它收到的 steps
local STEPS
do
    local real = MiliUIDB.Migrate
    MiliUIDB.Migrate = function(target, steps, ...) STEPS = steps return real(target, steps, ...) end
    DB.MigrateProfile({}, ns.DB_VERSION)
    MiliUIDB.Migrate = real
end
check("拿得到遷移表", type(STEPS) == "table")

-- 跑整條鏈，回傳這次新增的錯誤
local function Chain(profile, from)
    local before = #ns.errors
    DB.MigrateProfile(profile, from)
    local errs = {}
    for i = before + 1, #ns.errors do errs[#errs + 1] = ns.errors[i] end
    return errs
end
local function Fresh()
    local d = DB.BuildDefaults()
    return { global = d.global, units = d.units }
end

------------------------------------------------------------
-- 1. 版本號
------------------------------------------------------------
do
    local max = 0
    for v, fn in pairs(STEPS) do
        check("步驟 " .. tostring(v) .. " 是函式", type(v) == "number" and type(fn) == "function")
        if type(v) == "number" and v > max then max = v end
    end
    check("最高的步驟＝ns.DB_VERSION", max == ns.DB_VERSION, "步驟到 " .. max .. "，DB_VERSION＝" .. tostring(ns.DB_VERSION))
    -- 12 是作廢的號碼（開發期推上去又丟掉，本機 SV 的 schemaVersionSeen 記過），見 Core/Migrations.lua v13 的註解
    check("12 號沒有被拿來用", STEPS[12] == nil)
    -- 13 之後不該再有空號：空號＝bump 了版本卻沒寫步驟（或步驟寫錯鍵）
    for v = 13, ns.DB_VERSION do check("步驟 " .. v .. " 存在", STEPS[v] ~= nil) end
end

------------------------------------------------------------
-- 2. 殘缺的存檔：每一步單獨跑都不拋錯
------------------------------------------------------------
do
    local function Broken()
        local list = {
            { "空表", {} },
            { "units 是空表", { global = {}, units = {} } },
            -- 「units 不是表」不測：登入與匯入（Share.Import）都先驗過 units 是表才會走到遷移
        }
        -- 每個單位只留外殼／元件全空／元件不是表／文字清單型別不對
        local shell, hollow, wrong, texts = { units = {} }, { units = {} }, { units = {} }, Fresh()
        for key, u in pairs(Fresh().units) do
            shell.units[key] = {}
            hollow.units[key] = { frame = {}, elements = {} }
            wrong.units[key] = { frame = "x", elements = {}, style = 5 }
            for name in pairs(type(u.elements) == "table" and u.elements or {}) do
                hollow.units[key].elements[name] = {}
                wrong.units[key].elements[name] = false
            end
        end
        for _, u in pairs(texts.units) do
            if type(u.elements) == "table" then
                for _, e in pairs(u.elements) do
                    if type(e) == "table" and e.texts ~= nil then e.texts = { false, 3, {}, { pattern = 9, x = "a" } } end
                end
                u.elements.texts = { {}, { pattern = "[name]" }, "x" }
            end
        end
        list[#list + 1] = { "單位只有外殼", shell }
        list[#list + 1] = { "元件全是空表", hollow }
        list[#list + 1] = { "元件不是表", wrong }
        list[#list + 1] = { "文字清單裡有怪東西", texts }
        return list
    end
    for v = 1, ns.DB_VERSION do
        if STEPS[v] then
            for _, case in ipairs(Broken()) do
                local ok, err = pcall(STEPS[v], case[2], v)
                check(("v%d 不拋錯：%s"):format(v, case[1]), ok, err)
            end
        end
    end
    for _, case in ipairs(Broken()) do
        local errs = Chain(case[2], 1)
        check("整條鏈不拋錯：" .. case[1], #errs == 0, head(errs))
    end
end

------------------------------------------------------------
-- 3. 每一步都不動現在的預設值
--
-- 值閘只認「還等於舊預設」，現在的預設值是新的那個 ⇒ 任何一步單獨跑在全新設定檔上都該是空操作。
-- 動到了通常是：改了遷移卻忘了一起改 BuildDefaults、或值閘比的是新值。
-- 例外登記在 CONVERTS：那一步是**座標換算**（對不等於舊預設的值一律換算），不是值閘型，
-- 餵它新座標系的值本來就會被再換一次——實際上版本閘保證它只會看到舊座標系的存檔。
------------------------------------------------------------
do
    local CONVERTS = {
        [26] = true,    -- 玩家框底下那一疊的 Y 改成從對齊的那條的底邊起算
        [41] = true,    -- 還是原廠經典的設定檔整份換成全新預設的樣式（裸預設值正是「原廠經典」）
    }
    -- 全新安裝的設定檔從 v41 起是鬥陣特攻（六角頭像），不是經典。41 以前的步驟是寫給當時的版面的，
    -- 拿它們去跑現在的全新設定檔沒有意義（實際上也跑不到：全新設定檔一建立就是目前版本），
    -- 還會因為數字剛好相同而誤中（v6 的寵物增益 y、v37／v39 的相對位移）。所以只查它之後加的步驟
    local FRESH_SINCE = 41
    for v = 1, ns.DB_VERSION do
        if STEPS[v] then
            local p = Fresh()
            local before = DeepCopy(p)
            local ok, err = pcall(STEPS[v], p, v)
            check(("v%d 在全新設定檔上不拋錯"):format(v), ok, err)
            local d = Diff(before, p)
            if CONVERTS[v] then
                check(("v%d 登記為換算型，確實有換算（沒有的話把它從 CONVERTS 拿掉）"):format(v), #d > 0)
            else
                check(("v%d 不動現在的預設值"):format(v), #d == 0, head(d))
            end
        end
    end
    -- 樣式層的種子（全新安裝實際拿到的那份）也一樣
    if DB.BuildFresh then
        for v = 1, ns.DB_VERSION do
            if STEPS[v] and not CONVERTS[v] and v > FRESH_SINCE then
                local f = DB.BuildFresh()
                local p = { global = f.global, units = f.units }
                local before = DeepCopy(p)
                pcall(STEPS[v], p, v)
                local d = Diff(before, p)
                check(("v%d 不動全新安裝的設定檔"):format(v), #d == 0, head(d))
            end
        end
    end
end

------------------------------------------------------------
-- 4. 舊版本的預設存檔補到現在
------------------------------------------------------------
do
    -- 補完預設值之後，跟現在的預設值逐鍵比型別。false 對上表／值是合法的（「玩家刪掉的預設條目」記成 false）
    local function TypeMismatch(cur, def, path, out)
        if type(def) ~= "table" then
            if cur ~= nil and cur ~= false and type(cur) ~= type(def) then
                out[#out + 1] = ("%s: %s，預設是 %s"):format(path, type(cur), type(def))
            end
            return
        end
        if type(cur) ~= "table" then
            if cur ~= false then out[#out + 1] = ("%s: %s，預設是 table"):format(path, type(cur)) end
            return
        end
        if path:find("%.texts$") then return end      -- 使用者自訂長度的清單，條目數不跟預設走
        for k, dv in pairs(def) do
            if cur[k] == nil then out[#out + 1] = path .. "." .. tostring(k) .. ": 缺鍵"
            else TypeMismatch(cur[k], dv, path .. "." .. tostring(k), out) end
        end
    end

    local FIXTURES = { 17, 19, 24 }
    for _, v in ipairs(FIXTURES) do
        local chunk = loadfile(here .. "/fixtures/defaults_v" .. v .. ".lua")
        check("樣本 v" .. v .. " 讀得到", chunk ~= nil)
        if chunk then
            local fx = chunk()
            local p = fx.profile
            local errs = Chain(p, fx.version)
            check(("v%d → v%d 不拋錯"):format(v, ns.DB_VERSION), #errs == 0, head(errs))
            local defaults = DB.BuildDefaults()
            DB.MergeDefaults(p, { global = defaults.global, units = defaults.units })
            local bad = {}
            TypeMismatch(p, { global = defaults.global, units = defaults.units }, "", bad)
            check(("v%d 補完跟現在的預設值型別相容"):format(v), #bad == 0, head(bad))
            -- 再跑一次整條鏈（等於匯入一份自稱是舊版、內容其實是新版的字串）也不能拋錯
            errs = Chain(p, fx.version)
            check(("v%d 補完再跑一次不拋錯"):format(v), #errs == 0, head(errs))
        end
    end
end

------------------------------------------------------------
-- 5. 版本閘
------------------------------------------------------------
do
    local p = Fresh()
    local before = DeepCopy(p)
    DB.MigrateProfile(p, ns.DB_VERSION)
    check("已經是最新版：什麼都不做", #Diff(before, p) == 0)
    DB.MigrateProfile(p, ns.DB_VERSION + 5)
    check("比現在還新：什麼都不做", #Diff(before, p) == 0)
    check("不是表：不拋錯", pcall(DB.MigrateProfile, nil, 1) and pcall(DB.MigrateProfile, "x", 1))

    -- 帳號層：每一份設定檔都從 seen 起跑；v2 以前的單一設定搬進具名設定檔
    local db = { global = { a = 1 }, units = {} }
    local ok, err = pcall(DB.Migrate, db, 1, 1)
    check("帳號層 v1 → 現在不拋錯", ok, err)
    check("v1 的單一設定搬進預設設定檔", type(db.profiles) == "table" and type(db.profiles[DB.DEFAULT_PROFILE]) == "table"
        and db.global == nil and db.units == nil)

    -- 遷移步驟拋錯：記進 ns.errors、不往外丟、後面的步驟照跑
    local real = MiliUIDB.Migrate
    local ranAfter = false
    MiliUIDB.Migrate = function(target, _, from, to, onError)
        return real(target, { [from + 1] = function() error("boom") end, [from + 2] = function() ranAfter = true end },
                    from, from + 2, onError)
    end
    local n = #ns.errors
    local okCall = pcall(DB.MigrateProfile, {}, 1)
    MiliUIDB.Migrate = real
    check("步驟拋錯不往外丟", okCall)
    check("步驟拋錯記進 ns.errors", #ns.errors == n + 1 and tostring(ns.errors[#ns.errors]):find("boom") ~= nil)
    check("拋錯之後的步驟照跑", ranAfter)
end

------------------------------------------------------------
-- 6. v40：隊伍框增益列的新預設
------------------------------------------------------------
do
    local function Party(buffs) return { units = { party = { elements = { buffs = buffs } } } } end
    local p = Party({ enabled = false, filterMode = "bigdef", w = 20 })
    STEPS[40](p, 40)
    local b = p.units.party.elements.buffs
    check("v40 沒動過的：開、全部、只看自己的", b.enabled == true and b.filterMode == "all" and b.onlyMine == true and b.w == 20)

    for name, old in pairs({
        ["自己打開過"]   = { enabled = true,  filterMode = "bigdef" },
        ["換過過濾模式"] = { enabled = false, filterMode = "extdef" },
    }) do
        p = Party(DeepCopy(old))
        STEPS[40](p, 40)
        b = p.units.party.elements.buffs
        check("v40 " .. name .. "：開關與過濾不動", b.enabled == old.enabled and b.filterMode == old.filterMode)
        check("v40 " .. name .. "：只看自己的明寫成關（不讓補預設值打開）", b.onlyMine == false)
    end
    p = Party({ enabled = false, filterMode = "bigdef", onlyMine = false })
    STEPS[40](p, 40)
    check("v40 只看自己的已經有值：整組不動", p.units.party.elements.buffs.enabled == false
        and p.units.party.elements.buffs.onlyMine == false)

    -- 舊版樣本走整條鏈＋補預設值之後，隊伍增益列等於現在的預設
    local fx = loadfile(here .. "/fixtures/defaults_v24.lua")()
    Chain(fx.profile, fx.version)
    local d = DB.BuildDefaults()
    DB.MergeDefaults(fx.profile, { global = d.global, units = d.units })
    b = fx.profile.units.party.elements.buffs
    local nb = d.units.party.elements.buffs
    check("v24 樣本補到現在：隊伍增益列跟新預設一樣", b.enabled == nb.enabled and b.filterMode == nb.filterMode and b.onlyMine == nb.onlyMine)
end

------------------------------------------------------------
-- 7. v41：還是原廠經典的設定檔換成全新預設的樣式
------------------------------------------------------------
do
    local Styles = ns.Styles
    local FRESH = Styles.FRESH_STYLE
    local function Classic()               -- 沒有 style 的老存檔
        local d = DB.BuildDefaults()
        return { global = d.global, units = d.units }
    end
    local function AllStyle(p, want)
        for _, key in ipairs(Styles.UNITS) do
            if p.units[key] and p.units[key].style ~= want then return false, key end
        end
        return true
    end

    check("全新設定檔就是新樣式", AllStyle({ units = DB.BuildFresh().units }, FRESH))

    local p = Classic()
    STEPS[41](p, 41)
    check("v41 裸預設值：整份換成新樣式", AllStyle(p, FRESH))
    check("v41 換完帶著基準與選項", type(p.units.player.styleBase) == "table"
        and type(p.units.player.styleOpts) == "table" and p.units.player.styleOpts.castbar == "separate")
    local f = DB.BuildFresh()
    check("v41 裸預設值換完＝全新安裝", #Diff(p.units, f.units) == 0, head(Diff(p.units, f.units)))

    -- 12-04 的全新安裝（經典＋施法條不重疊）也算原廠
    p = Classic()
    for _, key in ipairs(Styles.UNITS) do
        local u = Styles.Build(key, "classic", { castbar = "separate" })
        u.style, u.styleOpts = "classic", { castbar = "separate" }
        p.units[key] = u
    end
    STEPS[41](p, 41)
    check("v41 經典＋不重疊：整份換", AllStyle(p, FRESH))

    -- 位置、顏色、開關、光環過濾改過不算「改過」，而且換完照留
    p = Classic()
    p.units.player.frame.x, p.units.player.frame.y = 123, -45
    p.units.target.elements.hpbar.barColor = { r = 0.1, g = 0.2, b = 0.3, a = 1 }
    p.units.target.elements.debuffs.filterMode = "all"
    p.units.focus.enabled = false
    p.units.player.elements.castbar.enabled = false
    STEPS[41](p, 41)
    check("v41 只動過保留清單的：照換", AllStyle(p, FRESH))
    check("v41 位置照留", p.units.player.frame.x == 123 and p.units.player.frame.y == -45)
    check("v41 顏色與過濾照留", p.units.target.elements.hpbar.barColor.g == 0.2 and p.units.target.elements.debuffs.filterMode == "all")
    check("v41 開關照留", p.units.focus.enabled == false and p.units.player.elements.castbar.enabled == false)

    -- 版面改過任何一格 ⇒ 整份不動
    for name, touch in pairs({
        ["改過血條高度"] = function(q) q.units.player.elements.hpbar.h = q.units.player.elements.hpbar.h + 3 end,
        ["改過框寬"]     = function(q) q.units.target.frame.w = q.units.target.frame.w + 10 end,
        ["加過一條文字"] = function(q) local t = q.units.player.elements.texts t[#t + 1] = { pattern = "[name]", x = 0, y = 0 } end,
        ["套著別款樣式"] = function(q) q.units.pet.style = "slim" end,
    }) do
        p = Classic()
        touch(p)
        local before = DeepCopy(p)
        STEPS[41](p, 41)
        check("v41 " .. name .. "：整份不動", #Diff(before, p) == 0, head(Diff(before, p)))
    end

    -- 已經是新樣式的不再動；存檔缺單位（比它晚才有的框）一起補成新樣式
    p = { units = DB.BuildFresh().units }
    local before = DeepCopy(p)
    STEPS[41](p, 41)
    check("v41 已經是新樣式：不動", #Diff(before, p) == 0)
    p = Classic()
    p.units.party, p.units.partytarget = nil, nil
    STEPS[41](p, 41)
    check("v41 存檔缺的單位補成新樣式", p.units.party and p.units.party.style == FRESH and AllStyle(p, FRESH))

    -- 三份舊版樣本（原廠預設存檔）走整條鏈＋補預設值 ⇒ 每個單位都是新樣式。
    -- v24 要跟全新安裝一模一樣（基準也一樣）；v17／v19 只差保留清單裡當年的舊預設
    -- （資源條的 showText：後來改了預設值、沒寫遷移，那是玩家存檔裡的值，換樣式時照留）
    for _, v in ipairs({ 17, 19, 24 }) do
        local fx = loadfile(here .. "/fixtures/defaults_v" .. v .. ".lua")()
        local errs = Chain(fx.profile, fx.version)
        local d = DB.BuildDefaults()
        DB.MergeDefaults(fx.profile, { global = d.global, units = d.units })
        check(("v%d 原廠存檔補到現在：每個單位都是新樣式"):format(v), #errs == 0 and AllStyle(fx.profile, FRESH), head(errs))
        local diff = Diff(fx.profile.units, DB.BuildFresh().units)
        if v == 24 then
            check("v24 原廠存檔補到現在＝全新安裝", #diff == 0, head(diff))
        else
            check(("v%d 跟全新安裝只差保留清單裡的舊預設"):format(v), #diff <= 2, head(diff))
        end
    end
end

------------------------------------------------------------
-- 8. v42：隊伍框減益列還是原廠的就關掉（位置讓給重要減益）
------------------------------------------------------------
do
    local Styles = ns.Styles
    local SATED = { 57723, 57724, 80354, 95809, 160455, 264689, 390435 }
    local function Sated()
        local t = {}
        for _, id in ipairs(SATED) do t[id] = true end
        return t
    end
    -- v41 時的原廠減益列（沒套樣式）
    local function Stock()
        return { enabled = true, x = 0, y = 4, w = 20, h = 20, maxCount = 8, perRow = 8, growth = "LRBT", spacing = 1,
                 onlyMine = false, filterMode = "bossrole", showStack = true, stackSize = 10,
                 stackAnchor = "TOP", stackX = 0, stackY = 4, durationText = true, durationThreshold = 60,
                 blacklist = Sated() }
    end
    local function Party(d, extra)
        local u = { elements = { debuffs = d } }
        for k, v in pairs(extra or {}) do u[k] = v end
        return { units = { party = u } }
    end
    local function Run(p) STEPS[42](p, 42) return p.units.party.elements.debuffs end

    check("v42 沒套樣式的原廠減益列：關掉", Run(Party(Stock())).enabled == false)
    local d = Stock(); d.whitelist = {}
    check("v42 白名單是空表：照樣算原廠", Run(Party(d)).enabled == false)
    d = Stock(); d.blacklist = nil
    check("v42 黑名單缺鍵：算原廠", Run(Party(d)).enabled == false)
    d = Stock(); d.onlyMine, d.filterMode = nil, nil
    check("v42 過濾與只看自己的缺鍵：算原廠", Run(Party(d)).enabled == false)

    for name, touch in pairs({
        ["換過過濾模式"]   = function(q) q.filterMode = "all" end,
        ["勾了只看自己的"] = function(q) q.onlyMine = true end,
        ["白名單有東西"]   = function(q) q.whitelist = { [12345] = true } end,
        ["黑名單多一顆"]   = function(q) q.blacklist[12345] = true end,
        ["黑名單移除過"]   = function(q) q.blacklist[57723] = false end,
        ["挪過位置"]       = function(q) q.y = 6 end,
        ["改過大小"]       = function(q) q.w = 22 end,
        ["改過顆數"]       = function(q) q.maxCount = 6 end,
        ["改過每排"]       = function(q) q.perRow = 4 end,
        ["改過方向"]       = function(q) q.growth = "LRTB" end,
        ["本來就關著"]     = function(q) q.enabled = false end,
    }) do
        local q = Stock()
        touch(q)
        local before = DeepCopy(q)
        local p = Party(q)
        local after = Run(p)
        check("v42 " .. name .. "：不動", #Diff(before, after) == 0, head(Diff(before, after)))
        -- 減益列留著 ⇒ 重要減益先關（預設位置就是減益列的位置，兩排會疊在一起）
        local imp = p.units.party.elements.important
        check("v42 " .. name .. "：重要減益關著", type(imp) == "table" and imp.enabled == false)
    end
    do
        -- 原廠的：減益列關、遷移不寫重要減益（由預設值補成開）
        local p = Party(Stock())
        Run(p)
        check("v42 原廠減益列：不寫重要減益", p.units.party.elements.important == nil)
        -- 玩家（或之後的版本）已經有重要減益的設定：不蓋
        p = Party((function() local q = Stock(); q.w = 22; return q end)())
        p.units.party.elements.important = { enabled = true }
        Run(p)
        check("v42 已有重要減益設定：不蓋", p.units.party.elements.important.enabled == true)
    end

    -- 套過樣式：比的是樣式基準裡的減益列（精簡條的減益是 19×19，跟原廠 20 不一樣）
    local base = Styles.Base("party", "slim", nil)
    local sd = DeepCopy(base.elements.debuffs)
    sd.enabled, sd.onlyMine, sd.filterMode, sd.blacklist = true, false, "bossrole", Sated()
    check("v42 套著精簡條、減益列是那款的原樣：關掉",
        Run(Party(sd, { style = "slim", styleBase = DeepCopy(base) })).enabled == false)
    sd = DeepCopy(base.elements.debuffs)
    sd.enabled, sd.onlyMine, sd.filterMode, sd.blacklist = true, false, "bossrole", Sated()
    sd.w = 20
    check("v42 套著精簡條、減益列改過大小：不動",
        Run(Party(sd, { style = "slim", styleBase = DeepCopy(base) })).enabled == true)
    -- 有樣式卻沒有基準（Rebase 之前的舊存檔）：照那款現算
    sd = DeepCopy(base.elements.debuffs)
    sd.enabled, sd.onlyMine, sd.filterMode, sd.blacklist = true, false, "bossrole", Sated()
    check("v42 套著精簡條、沒有基準：照樣式現算後關掉", Run(Party(sd, { style = "slim" })).enabled == false)
    -- 經典大小的原廠列，卻套著精簡條（基準是 19）⇒ 不算原廠
    check("v42 尺寸跟樣式基準不一樣：不動", Run(Party(Stock(), { style = "slim", styleBase = DeepCopy(base) })).enabled == true)

    -- 壞存檔不拋錯
    for name, p in pairs({
        ["debuffs 是字串"] = { units = { party = { elements = { debuffs = "x" } } } },
        ["黑名單是字串"]   = Party((function() local q = Stock(); q.blacklist = "x"; return q end)()),
        ["白名單是數字"]   = Party((function() local q = Stock(); q.whitelist = 3; return q end)()),
        ["styleBase 壞掉"] = Party(Stock(), { style = "slim", styleBase = { elements = "x" } }),
        ["樣式 id 不認得"] = Party(Stock(), { style = "nope" }),
    }) do
        local ok, err = pcall(STEPS[42], p, 42)
        check("v42 壞存檔不拋錯：" .. name, ok, err)
    end

    -- 舊版原廠存檔走整條鏈＋補預設值：減益列關、重要減益開
    local fx = loadfile(here .. "/fixtures/defaults_v24.lua")()
    Chain(fx.profile, fx.version)
    local dd = DB.BuildDefaults()
    DB.MergeDefaults(fx.profile, { global = dd.global, units = dd.units })
    local els = fx.profile.units.party.elements
    check("v24 樣本補到現在：減益列關、重要減益開", els.debuffs.enabled == false and els.important
        and els.important.enabled == true)
end

------------------------------------------------------------
-- 9. v43：隊伍框減益列的篩選還是舊預設「首領與職責」就改成「全部」
------------------------------------------------------------
do
    local function P(d, imp)
        return { units = { party = { elements = { debuffs = d, important = imp } } } }
    end
    local function Run(p) STEPS[43](p, 43) return p.units.party.elements.debuffs.filterMode end
    check("v43 舊預設：改成全部", Run(P({ enabled = false, filterMode = "bossrole" })) == "all")
    check("v43 重要減益開著：改成全部", Run(P({ filterMode = "bossrole" }, { enabled = true })) == "all")
    check("v43 重要減益被關著（v42 動過的存檔）：不動", Run(P({ filterMode = "bossrole" }, { enabled = false })) == "bossrole")
    check("v43 關掉不重複顯示：不動", Run(P({ filterMode = "bossrole", excludeImportant = false })) == "bossrole")
    check("v43 玩家選了別的模式：不動", Run(P({ filterMode = "cc" })) == "cc")
    check("v43 缺鍵：不動（之後由預設值補成全部）", Run(P({})) == nil)
    for name, p in pairs({
        ["沒有 units"] = {}, ["party 是字串"] = { units = { party = "x" } },
        ["debuffs 是數字"] = { units = { party = { elements = { debuffs = 3 } } } },
        ["important 是字串"] = { units = { party = { elements = { debuffs = { filterMode = "bossrole" }, important = "x" } } } },
    }) do
        local ok, err = pcall(STEPS[43], p, 43)
        check("v43 壞存檔不拋錯：" .. name, ok, err)
    end
    -- v41 的原廠存檔走 v42 → v43：減益列關、篩選全部
    local p = P({ enabled = true, x = 0, y = 4, w = 20, h = 20, maxCount = 8, perRow = 8, growth = "LRBT",
                  onlyMine = false, filterMode = "bossrole" })
    STEPS[42](p, 42); STEPS[43](p, 43)
    local d = p.units.party.elements.debuffs
    check("v41 原廠 → v43：減益列關、篩選全部", d.enabled == false and d.filterMode == "all")
end

------------------------------------------------------------
-- 10. v44：隊伍框增益列還是舊預設（全部＋只看自己放的）就改成「團隊框增益」
------------------------------------------------------------
do
    local function P(b) return { units = { party = { elements = { buffs = b } } } } end
    local function Run(p) STEPS[44](p, 44) return p.units.party.elements.buffs.filterMode end
    check("v44 舊預設：換", Run(P({ enabled = true, filterMode = "all", onlyMine = true })) == "raidcombat")
    check("v44 空名單：照樣換", Run(P({ filterMode = "all", onlyMine = true, whitelist = {}, blacklist = { [1] = false } })) == "raidcombat")
    check("v44 沒勾只看自己放的：不動", Run(P({ filterMode = "all", onlyMine = false })) == "all")
    check("v44 選了別的模式：不動", Run(P({ filterMode = "bigdef", onlyMine = true })) == "bigdef")
    check("v44 白名單有東西：不動", Run(P({ filterMode = "all", onlyMine = true, whitelist = { [774] = true } })) == "all")
    check("v44 黑名單有東西：不動", Run(P({ filterMode = "all", onlyMine = true, blacklist = { [774] = true } })) == "all")
    check("v44 缺鍵：不動（之後由預設值補）", Run(P({})) == nil)
    for name, p in pairs({
        ["沒有 units"] = {}, ["buffs 是字串"] = { units = { party = { elements = { buffs = "x" } } } },
        ["白名單是數字"] = P({ filterMode = "all", onlyMine = true, whitelist = 3 }),
    }) do
        local ok, err = pcall(STEPS[44], p, 44)
        check("v44 壞存檔不拋錯：" .. name, ok, err)
    end
end

print(("Migration_test: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
