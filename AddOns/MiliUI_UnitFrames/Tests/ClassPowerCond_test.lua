------------------------------------------------------------
-- 資源條的條件規則（Elements/ClassPower.lua 的 BuildCondState／EvalLeaf／EvalCheck／FirstMatch／
-- ResolveConditions）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/ClassPowerCond_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 這段每秒跑好幾次、而且「跟隨冷卻管理器」時吃的是別支插件的資料：壞規則要當不成立、絕不拋錯，
-- 拋一次就是整條資源條當場消失。這裡守的是：
--   1. 狀態怎麼從 cur／max 算出來（百分比、滿、專精、上限 0）
--   2. 六種比較符 × 每種變數、布林變數、型別不對的葉子
--   3. and 群組、空群組、深度上限、自我參照不會爆堆疊
--   4. 第一條成立的贏、target（整條／第 N 格）
--   5. 規則從哪來（自己的／跟隨 MiliUI_CooldownManager／跟隨舊來源）
--   6. 秘密值：這幾支只吃明文，秘密在上游 GetValue 就被 Desecret 成 0（走 /muf debug 的出口整條驗）
-- 函式是 file-local，ClassPower.lua 為了這支測試掛了 ns.ClassPowerCond 出口（只掛參照）。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")

-- 假的秘密值：比較、算術、取長度都直接炸（跟遊戲裡一樣），只有 issecretvalue 認得它
local SecretMT = {}
local function boom() error("對秘密值做了運算", 2) end
for _, k in ipairs({ "__lt", "__le", "__add", "__sub", "__mul", "__div", "__unm", "__len", "__concat", "__index" }) do
    SecretMT[k] = boom
end
local function Secret() return setmetatable({}, SecretMT) end

local ns, G = Env.Load(here .. "/..", {
    setup = function(G)
        G.issecretvalue = function(v) return getmetatable(v) == SecretMT end
    end,
    before = { "Libs/MiliUIWidgets/Secret.lua" },
    want = { "Secret" },
    after = { "Elements/ClassPower.lua" },
})

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
-- 呼叫不能拋錯；回傳 (沒拋錯, 第一個回傳值, 第二個回傳值)
local function safe(fn, ...)
    local ok, a, b = pcall(fn, ...)
    if not ok then return false, a end
    return true, a, b
end

local C = ns.ClassPowerCond
check("拿得到 ns.ClassPowerCond 出口", type(C) == "table" and type(C.EvalCheck) == "function")
if type(C) ~= "table" then
    print("ClassPowerCond: " .. passed .. " passed, " .. failed .. " failed")
    os.exit(1)
end

-- 專精：BuildCondState 借 ResourceCandidates 的第二個回傳值
local SPEC = 262
ns.ResourceCandidates = function() return {}, SPEC end

-- 直接組一份狀態（不經 BuildState，方便逐變數測）
local function State(t)
    return {
        powerValue = t.v or 0, powerPercent = t.p or 0, powerFull = t.full or false,
        spec = t.spec or 0, pipRecharging = t.rech or false,
    }
end

------------------------------------------------------------
-- 1. BuildCondState
------------------------------------------------------------
do
    local s = C.BuildState(30, 120)
    check("BuildState：powerValue＝目前值", s.powerValue == 30, s.powerValue)
    check("BuildState：powerPercent＝cur/max×100", s.powerPercent == 25, s.powerPercent)
    check("BuildState：沒滿 ⇒ powerFull＝false", s.powerFull == false)
    check("BuildState：專精取自 ResourceCandidates", s.spec == SPEC, s.spec)
    check("BuildState：pipRecharging 一律先歸 false", s.pipRecharging == false)

    s = C.BuildState(5, 5)
    check("BuildState：cur＝max ⇒ 滿、100%", s.powerFull == true and s.powerPercent == 100)
    s = C.BuildState(7, 5)
    check("BuildState：cur 超過 max 也算滿", s.powerFull == true)

    s = C.BuildState(10, 0)
    check("BuildState：上限 0 ⇒ 百分比 0、不算滿（不除以零）", s.powerPercent == 0 and s.powerFull == false)
    s = C.BuildState(10, nil)
    check("BuildState：上限 nil ⇒ 百分比 0、不算滿", s.powerPercent == 0 and s.powerFull == false)
    s = C.BuildState(nil, 10)
    check("BuildState：目前值 nil ⇒ 當 0", s.powerValue == 0 and s.powerPercent == 0)

    local a = C.BuildState(1, 2)
    local b = C.BuildState(2, 2)
    check("BuildState：回傳同一張 scratch 表（熱路徑零配置）", a == b)

    ns.ResourceCandidates = function() return {}, nil end
    check("BuildState：讀不到專精 ⇒ spec＝0", C.BuildState(1, 2).spec == 0)
    ns.ResourceCandidates = function() return {}, SPEC end
end

------------------------------------------------------------
-- 2. EvalLeaf：每種比較符 × 數值變數
------------------------------------------------------------
do
    local CASES = {   -- cmp, 小於時, 等於時, 大於時（狀態值 對 規則值 10）
        { ">=", false, true,  true  },
        { ">",  false, false, true  },
        { "<=", true,  true,  false },
        { "<",  true,  false, false },
        { "==", false, true,  false },
        { "~=", true,  false, true  },
    }
    check("比較符清單跟 ns.RESOURCE_CMP_LIST 一致（六個）", #ns.RESOURCE_CMP_LIST == 6)
    local VARS = {
        powerValue = function(x) return State({ v = x }) end,
        powerPercent = function(x) return State({ p = x }) end,
        spec = function(x) return State({ spec = x }) end,
    }
    for var, mk in pairs(VARS) do
        for _, c in ipairs(CASES) do
            local leaf = { var = var, cmp = c[1], value = 10 }
            local got = { C.EvalLeaf(leaf, mk(9)), C.EvalLeaf(leaf, mk(10)), C.EvalLeaf(leaf, mk(11)) }
            check(("EvalLeaf：%s %s 10（9／10／11）"):format(var, c[1]),
                got[1] == c[2] and got[2] == c[3] and got[3] == c[4],
                tostring(got[1]) .. "/" .. tostring(got[2]) .. "/" .. tostring(got[3]))
        end
    end
    -- 小數百分比
    check("EvalLeaf：powerPercent 吃小數（33.3 >= 33）", C.EvalLeaf({ var = "powerPercent", cmp = ">=", value = 33 }, State({ p = 100 / 3 })) == true)
end

------------------------------------------------------------
-- 2b. EvalLeaf：always、布林變數、壞葉子
------------------------------------------------------------
do
    local s = State({ v = 3, full = true, rech = false })
    check("EvalLeaf：always 永遠成立", C.EvalLeaf({ var = "always" }, s) == true)
    check("EvalLeaf：always 不看 cmp／value", C.EvalLeaf({ var = "always", cmp = "??", value = "x" }, s) == true)

    check("EvalLeaf：powerFull=true 對滿", C.EvalLeaf({ var = "powerFull", value = true }, s) == true)
    check("EvalLeaf：powerFull=false 對滿 ⇒ 不成立", C.EvalLeaf({ var = "powerFull", value = false }, s) == false)
    check("EvalLeaf：powerFull=false 對沒滿 ⇒ 成立", C.EvalLeaf({ var = "powerFull", value = false }, State({})) == true)
    check("EvalLeaf：powerFull 的 value 不是布林 ⇒ 不成立", C.EvalLeaf({ var = "powerFull", value = 1 }, s) == false)
    check("EvalLeaf：powerFull 不看 cmp（cmp 寫 ~= 照樣是相等）", C.EvalLeaf({ var = "powerFull", cmp = "~=", value = true }, s) == true)

    check("EvalLeaf：pipRecharging=true 對回充中", C.EvalLeaf({ var = "pipRecharging", value = true }, State({ rech = true })) == true)
    check("EvalLeaf：pipRecharging=true 對沒回充 ⇒ 不成立", C.EvalLeaf({ var = "pipRecharging", value = true }, s) == false)
    check("EvalLeaf：pipRecharging 的 value 是字串 ⇒ 不成立", C.EvalLeaf({ var = "pipRecharging", value = "true" }, State({ rech = true })) == false)

    local bad = {
        { "不在白名單的 cmp", { var = "powerValue", cmp = "=>", value = 1 } },
        { "cmp 是 nil", { var = "powerValue", value = 1 } },
        { "value 是字串數字", { var = "powerValue", cmp = ">=", value = "1" } },
        { "value 是 nil", { var = "powerValue", cmp = ">=" } },
        { "value 是布林", { var = "powerPercent", cmp = "==", value = true } },
        { "不認得的變數", { var = "mana", cmp = ">=", value = 0 } },
        { "var 是 nil", { cmp = ">=", value = 0 } },
        { "cmp 是表", { var = "powerValue", cmp = {}, value = 0 } },
    }
    for _, b in ipairs(bad) do
        local ok, r = safe(C.EvalLeaf, b[2], s)
        check("EvalLeaf：" .. b[1] .. " ⇒ 不成立、不拋錯", ok and r == false, r)
    end
end

------------------------------------------------------------
-- 3. EvalCheck：群組、深度
------------------------------------------------------------
do
    local s = State({ v = 5, p = 50 })
    local T = { var = "always" }
    local F = { var = "powerValue", cmp = ">", value = 99 }
    local function And(...) return { op = "and", children = { ... } } end

    check("EvalCheck：單一葉子直接求值", C.EvalCheck(T, s, 1) == true and C.EvalCheck(F, s, 1) == false)
    check("EvalCheck：and 全成立 ⇒ 成立", C.EvalCheck(And(T, T, T), s, 1) == true)
    check("EvalCheck：and 有一條不成立 ⇒ 不成立", C.EvalCheck(And(T, F, T), s, 1) == false)
    check("EvalCheck：空 children ⇒ 成立（照來源的語意）", C.EvalCheck({ op = "and", children = {} }, s, 1) == true)
    check("EvalCheck：children 不是表 ⇒ 不成立", C.EvalCheck({ op = "and", children = "x" }, s, 1) == false)
    check("EvalCheck：children 缺 ⇒ 不成立", C.EvalCheck({ op = "and" }, s, 1) == false)
    check("EvalCheck：任何非 nil 的 op 都當 and（or 也一樣要全成立）",
        C.EvalCheck({ op = "or", children = { T, F } }, s, 1) == false
        and C.EvalCheck({ op = "OR", children = { T, T } }, s, 1) == true)
    check("EvalCheck：op 是 false ⇒ 當葉子看（沒有 var ⇒ 不成立）",
        C.EvalCheck({ op = false, children = { T } }, s, 1) == false)
    check("EvalCheck：巢狀群組", C.EvalCheck(And(T, And(T, And(T, T))), s, 1) == true)
    check("EvalCheck：巢狀群組裡有一條不成立", C.EvalCheck(And(T, And(T, And(T, F))), s, 1) == false)

    for _, v in ipairs({ "x", 3, true }) do
        local ok, r = safe(C.EvalCheck, v, s, 1)
        check("EvalCheck：節點是 " .. type(v) .. " ⇒ 不成立、不拋錯", ok and r == false, r)
    end
    local ok, r = safe(C.EvalCheck, And(T, "壞", T), s, 1)
    check("EvalCheck：children 裡混了非表 ⇒ 整組不成立、不拋錯", ok and r == false, r)

    -- 深度：從 1 起算，> MAX_DEPTH 不成立
    check("深度上限是 4", C.MAX_DEPTH == 4, C.MAX_DEPTH)
    local function Wrap(node, n) for _ = 1, n do node = And(node) end return node end
    check("EvalCheck：葉子在第 4 層 ⇒ 照常求值", C.EvalCheck(Wrap(T, 3), s, 1) == true)
    check("EvalCheck：葉子在第 5 層 ⇒ 超過上限、不成立", C.EvalCheck(Wrap(T, 4), s, 1) == false)
    check("EvalCheck：起始深度已超過 ⇒ 連葉子都不成立", C.EvalCheck(T, s, 5) == false)

    local loop = { op = "and" }
    loop.children = { loop }
    ok, r = safe(C.EvalCheck, loop, s, 1)
    check("EvalCheck：自我參照的群組 ⇒ 不爆堆疊、不成立", ok and r == false, r)
end

------------------------------------------------------------
-- 4. FirstMatch：順序、target、壞規則
------------------------------------------------------------
do
    local s = State({ v = 3, p = 60 })
    local A = { alpha = 0.1 }
    local B = { alpha = 0.2 }
    local Cc = { alpha = 0.3 }
    local function R(check_, ov, target) return { check = check_, overrides = ov, target = target } end
    local yes = { var = "always" }
    local no = { var = "powerValue", cmp = "<", value = 0 }

    check("FirstMatch：空規則 ⇒ nil", C.FirstMatch({}, s, nil) == nil)
    local ov, i = C.FirstMatch({ R(no, A), R(yes, B), R(yes, Cc) }, s, nil)
    check("FirstMatch：第一條成立的贏（回傳 overrides 與序號）", ov == B and i == 2, tostring(i))
    ov, i = C.FirstMatch({ R(yes, A), R(yes, B) }, s, nil)
    check("FirstMatch：兩條都成立時取前面那條", ov == A and i == 1)
    check("FirstMatch：都不成立 ⇒ nil", C.FirstMatch({ R(no, A), R(no, B) }, s, nil) == nil)

    -- 序號照原表位置算（前面被跳過的壞規則也算一格）
    ov, i = C.FirstMatch({ "壞", 42, R(yes, A) }, s, nil)
    check("FirstMatch：非表的規則跳過，序號仍是原位置", ov == A and i == 3, tostring(i))
    ov, i = C.FirstMatch({ R(yes, nil), R(yes, "x"), R(yes, B) }, s, nil)
    check("FirstMatch：overrides 缺或不是表 ⇒ 跳過", ov == B and i == 3, tostring(i))
    ov, i = C.FirstMatch({ { overrides = A }, R(yes, B) }, s, nil)
    check("FirstMatch：check 缺 ⇒ 跳過", ov == B and i == 2)
    ov, i = C.FirstMatch({ R({ op = "and", children = {} }, A) }, s, nil)
    check("FirstMatch：check 是空群組 ⇒ 成立", ov == A)

    -- target
    local rules = { R(yes, A, 2), R(yes, B) }
    ov, i = C.FirstMatch(rules, s, nil)
    check("FirstMatch(index=nil)：只看整條的規則，跳過指定格子的", ov == B and i == 2)
    ov, i = C.FirstMatch(rules, s, 2)
    check("FirstMatch(index=2)：target=2 的規則適用", ov == A and i == 1)
    ov, i = C.FirstMatch(rules, s, 3)
    check("FirstMatch(index=3)：target=2 不適用、整條的規則適用", ov == B and i == 2)
    ov = C.FirstMatch({ R(yes, A, "2") }, s, 2)
    check("FirstMatch：target 是字串 ⇒ 兩種都不成立、整條規則跳過", ov == nil)
    ov = C.FirstMatch({ R(yes, A, "2") }, s, nil)
    check("FirstMatch：target 是字串、index=nil ⇒ 也跳過", ov == nil)

    local ok = safe(C.FirstMatch, { R({ var = "powerValue", cmp = ">=", value = {} }, A), R(5, B), R(yes, Cc) }, s, nil)
    check("FirstMatch：一堆壞規則混在一起不拋錯", ok)
end

------------------------------------------------------------
-- 5. ResolveConditions：規則從哪來
------------------------------------------------------------
do
    local own = { { check = { var = "always" }, overrides = {} } }
    local edb = { conditions = { Rage = own, Energy = {}, Focus = "x" } }
    check("Resolve：不跟隨 ⇒ 回自己那張（同一張表、不複製）", C.Resolve("Rage", edb, false) == own)
    check("Resolve：自己沒設 ⇒ nil", C.Resolve("ComboPoints", edb, false) == nil)
    check("Resolve：空陣列 ⇒ nil（走沒有條件的快路徑）", C.Resolve("Energy", edb, false) == nil)
    check("Resolve：不是表 ⇒ nil", C.Resolve("Focus", edb, false) == nil)
    check("Resolve：edb 是 nil ⇒ nil", C.Resolve("Rage", nil, false) == nil)
    check("Resolve：edb 沒有 conditions ⇒ nil", C.Resolve("Rage", {}, false) == nil)

    -- 跟隨：兩個來源都沒有 ⇒ 沒有條件（不退回自己的）
    G.MiliUI_CooldownManager, G.Ayije_CDM = nil, nil
    check("Resolve：跟隨但兩個來源都不在 ⇒ nil（不退回自己的）", C.Resolve("Rage", edb, true) == nil)

    local theirs = { { check = { var = "always" }, overrides = { alpha = 0.5 } } }
    local asked
    G.MiliUI_CooldownManager = {
        GetResourceColors = function(key) return { color = { r = 1, g = 1, b = 1 } } end,
        GetResourceConditions = function(key) asked = key return key == "Rage" and theirs or nil end,
    }
    G.Ayije_CDM = { GetBarSetting = function() return { { check = { var = "always" }, overrides = {} } } end }
    check("Resolve：跟隨 MiliUI_CooldownManager ⇒ 用它的規則", C.Resolve("Rage", edb, true) == theirs and asked == "Rage")
    check("Resolve：MiliUI_CooldownManager 在答但這個資源沒規則 ⇒ nil（不往舊來源問）", C.Resolve("Energy", edb, true) == nil)

    G.MiliUI_CooldownManager.GetResourceConditions = function() return {} end
    check("Resolve：它回空表 ⇒ nil", C.Resolve("Rage", edb, true) == nil)
    G.MiliUI_CooldownManager.GetResourceConditions = function() error("上游改壞了") end
    local ok, r = safe(C.Resolve, "Rage", edb, true)
    check("Resolve：它的 API 拋錯 ⇒ nil、不拋錯", ok and r == nil)

    -- MiliUI_CooldownManager 沒在答（GetResourceColors 回 nil）⇒ 問舊來源
    G.MiliUI_CooldownManager.GetResourceColors = function() return nil end
    local ay = { { check = { var = "always" }, overrides = { alpha = 0.7 } } }
    local gotKey, gotField
    G.Ayije_CDM = { GetBarSetting = function(self, key, field) gotKey, gotField = key, field return ay end }
    check("Resolve：MiliUI_CooldownManager 沒在答 ⇒ 用舊來源的規則", C.Resolve("Rage", edb, true) == ay
        and gotKey == "Rage" and gotField == "conditions")
    G.Ayije_CDM = { GetBarSetting = function() error("boom") end }
    ok, r = safe(C.Resolve, "Rage", edb, true)
    check("Resolve：舊來源拋錯 ⇒ nil、不拋錯", ok and r == nil)
    G.MiliUI_CooldownManager, G.Ayije_CDM = nil, nil
end

------------------------------------------------------------
-- 6. 秘密值：整條走 /muf debug 的出口（ns.ResourceConditionDebug）
--    GetValue 會把 UnitPower／UnitPowerMax 先過 Desecret，秘密 ⇒ 0；條件求值只看到明文
------------------------------------------------------------
do
    check("假秘密值被 ns.IsSecret 認得", ns.IsSecret(Secret()) == true and ns.IsSecret(5) == false)
    G.C_AddOns = { IsAddOnLoaded = function() return false end }   -- 沒裝冷卻管理器 ⇒ 不跟隨
    local edb = { conditions = { Rage = {
        { check = { var = "powerValue", cmp = "<=", value = 0 }, overrides = { alpha = 0.3 } },
        { check = { var = "powerPercent", cmp = ">=", value = 50 }, overrides = { alpha = 1 } },
    } } }
    ns.db = { units = { player = { elements = { classpower = edb } } } }

    local cur, max = 60, 100
    G.UnitPower = function() return cur end
    G.UnitPowerMax = function() return max end
    local ok, n, src, idx = pcall(ns.ResourceConditionDebug, "Rage")
    check("ResourceConditionDebug：明文 60/100 ⇒ 命中第 2 條（>=50%）", ok and n == 2 and idx == 2 and src == "自己",
        tostring(n) .. "/" .. tostring(src) .. "/" .. tostring(idx))

    cur, max = Secret(), Secret()
    ok, n, src, idx = pcall(ns.ResourceConditionDebug, "Rage")
    check("ResourceConditionDebug：秘密值不拋錯（上游先 Desecret）", ok, n)
    check("ResourceConditionDebug：秘密值當 0 ⇒ 命中第 1 條（<=0）", ok and idx == 1, tostring(idx))

    cur, max = 80, Secret()
    ok, n, src, idx = pcall(ns.ResourceConditionDebug, "Rage")
    check("ResourceConditionDebug：只有上限是秘密 ⇒ 上限當 0、百分比 0、沒命中任何一條", ok and idx == nil, tostring(idx))
    ns.db = nil
end

print("ClassPowerCond: " .. passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
