------------------------------------------------------------
-- 離線測試共用：把 MiliUI_UnitFrames 的資料層（Media／DB／Styles／Tags）載進純 Lua。
-- 不進 TOC，遊戲不會載入。
--
--   local Env = dofile(here .. "/env.lua")
--   local ns = Env.Load(addonRoot)      -- addonRoot ＝ AddOns/MiliUI_UnitFrames（或某個舊版本解出來的資料夾）
--   local ns, G = Env.Load(addonRoot, opts)   -- opts 全部可省，省略時行為跟不帶 opts 一模一樣：
--     opts.setup(G, ns)  載入任何檔案之前呼叫：要在檔案層就被 local 抓走的假 API（issecretvalue、C_StringUtil…）放這裡
--     opts.want          額外要載的 Core 檔名清單（照 TOC 順序插進去，例如 { "Secret" }）
--     opts.before        Core 之前要載的檔（相對路徑，例如共用層 "Libs/MiliUIWidgets/Secret.lua"）
--     opts.after         Core 之後要載的檔（例如 "Elements/ClassPower.lua"、"Options/Tab_Share.lua"）
--   before／after 跟 Core 一樣在「ns 查不到的欄位回假物件」的期間載入
--
-- 魔獸的 API 一律用「什麼都回自己」的假物件頂著（只為了讓檔案載得進來；測試只呼叫純設定表運算的函式）。
-- 做法跟 .claude/skills/miliui-uf-style-workflow/scripts/muf_dump.lua 同一套。
------------------------------------------------------------
local Env = {}

-- Core 的載入順序直接讀 TOC：樣式檔拆檔、改名之後這裡不用跟著改。只收資料層需要的那幾支。
-- UnitFrame／Ink／Shapes：樣式的 builder 執行時要用它們的純運算（斜率、墨跡幾何、框體範圍），跟 muf_dump.lua 載的是同一批
-- Migrations：設定檔遷移（2026-12-07 從 DB.lua 拆出來；舊版本的 TOC 沒有這一行，照 TOC 讀就自動不載）
local WANT = { Media = true, DB = true, Migrations = true, Tags = true, UnitFrame = true, Ink = true, Shapes = true }
local function CoreFiles(root, extra)
    local out = {}
    local f = io.open(root .. "/MiliUI_UnitFrames.toc")
    if not f then return out end
    for line in f:lines() do
        local path = line:gsub("\r", ""):gsub("\\", "/")
        -- 樣式檔：Core/Styles.lua 與 Core/Styles/ 底下各支
        local name = path:match("^Core/([%w_]+)%.lua$") or path:match("^Core/(Styles/[%w_]+)%.lua$")
        if name and (WANT[name] or (extra and extra[name]) or name:find("^Styles")) then out[#out + 1] = path end
    end
    f:close()
    return out
end

function Env.Load(root, opts)
    opts = opts or {}
    local any
    any = setmetatable({}, {
        __index = function() return any end, __call = function() return any end,
        __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
        __div = function() return 0 end, __unm = function() return 0 end, __concat = function() return "" end,
        __lt = function() return false end, __le = function() return false end, __len = function() return 0 end,
    })
    local G = setmetatable({}, { __index = function(_, k)
        local v = rawget(_G, k)
        if v ~= nil then return v end
        return any
    end })
    G._G = G
    G.tinsert, G.tremove = table.insert, table.remove
    G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    G.GetLocale = function() return "zhTW" end
    G.InCombatLockdown = function() return false end
    G.issecretvalue = function() return false end
    G.UnitName = function() return "Tester" end
    G.GetRealmName = function() return "Realm" end
    G.geterrorhandler = function() return function(msg) error(msg, 0) end end

    local ns = { errors = {}, frames = {} }
    ns.L = setmetatable({}, { __index = function(_, k) return k end })
    ns.P = setmetatable({ Scale = function(v) return v end, Pixel = function(v) return v end },
                        { __index = function() return any end })
    ns.RegisterCallback, ns.Fire, ns.RegisterElement = function() end, function() end, function() end
    local init = io.open(root .. "/Core/Init.lua")
    if init then
        ns.DB_VERSION = tonumber(init:read("*a"):match("ns%.DB_VERSION%s*=%s*(%d+)"))
        init:close()
    end

    if opts.setup then opts.setup(G, ns) end

    local function Run(path, optional)
        -- 5.1 用 setfenv、5.2 以後 loadfile 第三個參數給環境（本機與 CI 的 lua 版本不一定一樣）
        local chunk, err = loadfile(root .. "/" .. path, "t", G)
        if not chunk then
            if optional then return end
            error(err, 0)
        end
        if setfenv then setfenv(chunk, G) end
        chunk("MiliUI_UnitFrames", ns)
    end
    Run("Libs/MiliUIDB.lua", true)          -- 共用層（舊版本沒有這支，DB.lua 自己帶 MergeDefaults）
    -- 載入期間 ns 上別的檔案才建的表（ns.Events…）也回假物件；載完拿掉，之後查不到就是 nil
    setmetatable(ns, { __index = function() return any end })
    for _, path in ipairs(opts.before or {}) do Run(path) end
    local extra
    for _, name in ipairs(opts.want or {}) do extra = extra or {}; extra[name] = true end
    for _, path in ipairs(CoreFiles(root, extra)) do Run(path) end
    for _, path in ipairs(opts.after or {}) do Run(path) end
    setmetatable(ns, nil)
    -- 第二個回傳值＝插件看到的全域環境（要模擬登入就先在這裡放 MiliUI_UnitFrames_DB：沒放的話它是假物件）
    return ns, G
end

function Env.DeepCopy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = Env.DeepCopy(v) end
    return r
end

-- 兩張表逐鍵比對，回傳差異清單（"路徑: 舊 -> 新"）
function Env.Diff(a, b, path, out)
    out = out or {}
    path = path or ""
    if type(a) ~= "table" or type(b) ~= "table" then
        if a ~= b then out[#out + 1] = path .. ": " .. tostring(a) .. " -> " .. tostring(b) end
        return out
    end
    for k in pairs(a) do Env.Diff(a[k], b[k], path .. "." .. tostring(k), out) end
    for k in pairs(b) do
        if a[k] == nil then out[#out + 1] = path .. "." .. tostring(k) .. ": nil -> " .. tostring(b[k]) end
    end
    return out
end

-- 純資料表 → Lua 原始碼（鍵排序，輸出穩定）
function Env.Serialize(v)
    local t = type(v)
    if t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(x, y)
            if type(x) == type(y) then return x < y end
            return type(x) == "number"
        end)
        local parts = {}
        for _, k in ipairs(keys) do
            local ks = type(k) == "number" and ("[" .. k .. "]") or ("[" .. ("%q"):format(k) .. "]")
            parts[#parts + 1] = ks .. "=" .. Env.Serialize(v[k])
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return (("%q"):format(v):gsub("\\\n", "\\n"))
    end
    return tostring(v)
end

return Env
