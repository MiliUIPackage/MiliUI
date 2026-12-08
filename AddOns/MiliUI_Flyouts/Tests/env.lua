------------------------------------------------------------
-- 離線測試的共用底座（不進 TOC，遊戲不會載入）
--
--   local Env = dofile(<本檔路徑>)
--   local T = Env.Suite("Model_test")          -- T.check(name, cond, detail) / T.eq(name, got, want) / T.done()
--   local env = Env.Pure()                      -- 只有 Lua 標準函式庫；讀到其他全域就丟錯
--   local env = Env.WoW({ locale = "zhTW", combat = false, … })   -- 最小 WoW stub
--   local ns = Env.Load(env, { "Core/Model.lua", … })              -- 照順序載入，模擬 `local ADDON, ns = ...`
--
-- ⚠ check_lua.py 會掃這裡：stub 一律放進環境表，不寫裸全域。
-- ⚠ 本機是 Lua 5.5、遊戲是 5.1：用 load 的第四個參數給環境（5.1 才用 setfenv）。
------------------------------------------------------------
local Env = {}

local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
-- 測試從 Tests/ 底下跑：插件根目錄是上一層
Env.ROOT = here .. "/.."

------------------------------------------------------------
-- 迷你測試框架：每支結尾印 `名字: N passed, M failed`（run_tests.sh 認這一行）
------------------------------------------------------------
function Env.Suite(name)
    local T = { passed = 0, failed = 0 }
    function T.check(label, cond, detail)
        if cond then
            T.passed = T.passed + 1
        else
            T.failed = T.failed + 1
            print("FAIL  " .. label .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
        end
    end
    function T.eq(label, got, want)
        T.check(label, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
    end
    function T.near(label, got, want, eps)
        eps = eps or 1e-6
        T.check(label, type(got) == "number" and math.abs(got - want) <= eps,
            "got " .. tostring(got) .. ", want " .. tostring(want))
    end
    -- 期待拋錯；pattern 給了就比對錯誤訊息
    function T.throws(label, fn, pattern)
        local ok, err = pcall(fn)
        T.check(label, not ok and (pattern == nil or tostring(err):find(pattern, 1, true) ~= nil),
            ok and "沒有拋錯" or tostring(err))
    end
    function T.done()
        print(("%s: %d passed, %d failed"):format(name, T.passed, T.failed))
        if T.failed > 0 then os.exit(1) end
    end
    return T
end

------------------------------------------------------------
-- 嚴格的純 Lua 環境：拿來證明「這支不碰 WoW API」
------------------------------------------------------------
local STD = {
    type = type, pairs = pairs, ipairs = ipairs, next = next, select = select,
    tostring = tostring, tonumber = tonumber, error = error, assert = assert,
    pcall = pcall, xpcall = xpcall, setmetatable = setmetatable, getmetatable = getmetatable,
    rawget = rawget, rawset = rawset, rawequal = rawequal, unpack = table.unpack,
    math = math, string = string, table = table,
}

function Env.Pure()
    local env = {}
    return setmetatable(env, {
        __index = function(_, k)
            local v = STD[k]
            if v == nil then error("純邏輯檔讀了非標準全域 " .. tostring(k), 2) end
            return v
        end,
    })
end

------------------------------------------------------------
-- 最小 WoW stub。opts：
--   locale   GetLocale() 的回傳（預設 "enUS"）
--   combat   InCombatLockdown()（可之後改 env.__combat）
--   guid / name / realm / class / classToken   玩家資料
--   secret   issecretvalue 判斷用的 sentinel 表（見 Env.SECRET）
------------------------------------------------------------
Env.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

local function NewFakeFrame()
    local f = { scripts = {}, events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:UnregisterEvent(e) self.events[e] = nil end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:HookScript(k, fn) self.scripts[k] = fn end
    function f:Fire(event, ...) local h = self.scripts.OnEvent; if h then h(self, event, ...) end end
    return f
end

function Env.WoW(opts)
    opts = opts or {}
    local env = {}
    env.__combat = opts.combat or false
    env.__printed = {}
    env.__timers = {}
    env.__frames = {}
    local api = {
        GetLocale = function() return opts.locale or "enUS" end,
        InCombatLockdown = function() return env.__combat end,
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
            env.__printed[#env.__printed + 1] = table.concat(parts, " ")
        end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
        strlower = string.lower,
        tinsert = table.insert,
        unpack = table.unpack,
        issecretvalue = function(v) return rawequal(v, Env.SECRET) end,
        UnitGUID = function() return opts.guid or "Player-1-0000AAAA" end,
        UnitName = function() return opts.name or "Mili", nil end,
        GetRealmName = function() return opts.realm or "Shadowmoon" end,
        UnitClass = function() return opts.class or "Mage", opts.classToken or "MAGE", 8 end,
        CreateFrame = function()
            local f = NewFakeFrame()
            env.__frames[#env.__frames + 1] = f
            return f
        end,
        C_Timer = { After = function(sec, fn) env.__timers[#env.__timers + 1] = { sec = sec, fn = fn } end },
        C_AddOns = {
            GetAddOnMetadata = function() return "1.0.0" end,
            IsAddOnLoaded = function(name) return opts.loaded and opts.loaded[name] or false end,
        },
        geterrorhandler = function() return function(e) error(e, 0) end end,
    }
    return setmetatable(env, { __index = function(_, k)
        local v = api[k]
        if v ~= nil then return v end
        return _G[k]
    end })
end

------------------------------------------------------------
-- 照順序載入插件檔（路徑相對插件根目錄）
------------------------------------------------------------
function Env.Load(env, files, ns)
    ns = ns or {}
    for _, rel in ipairs(files) do
        local chunk, err = loadfile(Env.ROOT .. "/" .. rel, "t", env)
        if not chunk then error("載入失敗 " .. rel .. "：" .. tostring(err), 2) end
        chunk("MiliUI_Flyouts", ns)
    end
    return ns
end

-- 給大多數測試用的語系表：查不到回 key（跟 Locales/Locale.lua 同一個行為）
function Env.PlainL()
    return setmetatable({}, { __index = function(_, k) return k end })
end

return Env
