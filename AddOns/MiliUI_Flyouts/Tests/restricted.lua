------------------------------------------------------------
-- 受限環境 harness：在離線 Lua 裡模擬暴雪 RestrictedExecution（不進 TOC）
--
--   local R = dofile(<本檔路徑>)
--   local W = R.New({ state = { "held", "picked" } })   -- state＝片段允許讀寫的環境全域（DESIGN §5.3）
--   local root = W:Frame("Root", { header = true })
--   root:SetAttribute("sub-x", "owner:SetAttribute('x', 1)")
--   root:Execute("owner:RunAttribute('sub-x')")
--
-- 照抄的來源（2026-12-08，Gethe/wow-ui-source live 分支，Blizzard_RestrictedAddOnEnvironment）：
--   RestrictedEnvironment.lua   白名單（RESTRICTED_FUNCTIONS_SCOPE、DIRECT_MACRO_CONDITIONAL_NAMES、ENV.*）
--   RestrictedExecution.lua     片段建構規則（"function" 與 { } 一律拒絕、簽章字元）、rtable 函式、
--                               環境＝白名單 → 工作環境 → control 的查找順序
--   RestrictedInfrastructure.lua 工作環境「每個 header 一張」，內含 _G（自己）與 owner（header 的 handle）
--   RestrictedFrames.lua        handle 方法與它們的參數檢查（SetAttribute 拒 "_" 開頭與非純量、SetPoint 的
--                               "$parent"/"$screen"/"$cursor"、SetParent／SetPoint 的對象必須是保護框…）
--   SecureHandlers.lua          WrapScript 的派送：OnClick 前置回 false＝取消、回字串＝換按鍵、第二回傳值
--                               ≠ nil 才跑後置；拖放前置回 false／"message"／其他種類＝放到游標上
-- ⚠⚠ 已對原始碼確認（DESIGN §5.3 原本標「未驗證」的那條）：RunAttribute 的子程序與 WrapScript 的殼
--   **共用同一張工作環境**（都是 GetManagedEnvironment(header)），所以環境全域跨片段、跨呼叫都在。
--   這個 harness 照此模擬；設計上仍然只把它當「暫存」，跨片段要共享的狀態走 attribute。
--
-- 比遊戲嚴格的地方（故意的，抓得到寫錯）：
--   * 讀寫「不在白名單、也不在 state 宣告清單」的全域直接丟錯（遊戲裡讀到的是 nil，靜默壞掉）。
--   * Lua 5.1 語法掃描：goto、//、位元運算子、<const>／<close> 擋下（本機 Lua 5.5 編得過，遊戲裡是語法錯誤）。
--   * 戰鬥中插件 Lua 對保護框做 SetAttribute／SetFrameRef／Execute／WrapScript／Show／Hide／SetPoint
--     記一筆 W.violations 並且不執行。
--   * CallMethod 的接收者（插件 Lua）在片段執行中途又同步 Execute（Root.Run／Root.Sub）＝重入：丟錯（記進
--     W.softErrors 與 W.reentry）。DESIGN §3.7 明令接收者要延一幀，這裡讓違反的測試直接紅。
-- 跟遊戲對齊的地方（R1 補）：
--   * 拖放前置回「種類, 值」放上游標時照 GetCursorInfo 的形狀放（法術五個值、物品／巨集兩個），拖出後原樣放回測得到。
--   * 蓄力法術（pressAndHoldAction）：按下施放、放開走「放開」路徑（W.actions 記 release = true）。
-- 比遊戲寬鬆的地方：handle 是 table（遊戲是 userdata）；字串 metatable 沒有換掉；沒有 taint 概念。
------------------------------------------------------------
local R = {}

------------------------------------------------------------
-- 白名單（照抄，順序同原始碼）
------------------------------------------------------------
R.LUA_NAMES = {
    "math", "string", "select", "tonumber", "tostring", "rawtype",
    "format", "gmatch", "gsub", "strbyte", "strchar", "strcmputf8i", "strconcat", "strfind", "strjoin",
    "strlen", "strlenutf8", "strlower", "strmatch", "strrep", "strrev", "strsplit", "strsub", "strtrim", "strupper",
    "abs", "acos", "asin", "atan", "atan2", "ceil", "cos", "deg", "exp", "floor", "frexp", "ldexp",
    "log", "log10", "max", "min", "mod", "rad", "random", "sin", "tan",
}
R.MACRO_CONDITIONALS = {
    "SecureCmdOptionParse",
    "GetShapeshiftForm", "IsStealthed",
    "UnitExists", "UnitIsDead", "UnitIsGhost",
    "UnitPlayerOrPetInParty", "UnitPlayerOrPetInRaid",
    "IsRightAltKeyDown", "IsLeftAltKeyDown", "IsAltKeyDown",
    "IsRightControlKeyDown", "IsLeftControlKeyDown", "IsControlKeyDown",
    "IsLeftShiftKeyDown", "IsRightShiftKeyDown", "IsShiftKeyDown",
    "IsModifierKeyDown", "IsModifiedClick",
    "GetMouseButtonClicked",
    "IsMounted", "IsSwimming", "IsSubmerged", "IsFlying", "IsFlyableArea", "IsAdvancedFlyableArea", "IsDrivableArea",
    "IsIndoors", "IsOutdoors", "CanExitVehicle",
}
R.ENV_API = {
    "FindSpellBookSlotBySpellID", "GetActionBarPage", "GetBindingKey", "GetBonusBarIndex", "GetBonusBarOffset",
    "GetMultiCastTotemSpells", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex", "GetVehicleBarIndex",
    "HasAction", "HasBonusActionBar", "HasExtraActionBar", "HasOverrideActionBar", "HasTempShapeshiftActionBar",
    "HasVehicleActionBar", "IsHarmfulItem", "IsHelpfulItem", "IsPressHoldReleaseSpell", "IsSpellHarmful",
    "IsSpellHelpful", "UnitTargetsVehicleInRaidUI",
    "GetActionInfo", "IsGamePadEnabled", "GetGamePadState", "PlayerCanAttack", "PlayerCanAssist",
    "PlayerIsChanneling", "PlayerPetSummary", "PlayerInCombat", "PlayerInGroup", "UnitHasVehicleUI",
    "GetTransmogOutfitIndex",
    "print", "RegisterStateDriver", "UnregisterStateDriver", "RegisterAttributeDriver", "UnregisterAttributeDriver",
    "RegisterUnitWatch", "UnregisterUnitWatch", "UnitWatchRegistered",
}
R.RTABLE_NAMES = { "newtable", "copytable", "pairs", "ipairs", "next", "unpack", "wipe", "tinsert", "tremove", "type", "rtgsub", "table" }

-- 受限環境裡 GetActionInfo 對這些種類才給編號，其他（坐騎 summonmount、寵物 summonpet、套裝…）只給種類
R.SAFE_ACTION_TYPES = { spell = true, companion = true, item = true, macro = true, flyout = true, outfit = true }

------------------------------------------------------------
-- 片段檢查：照 BuildRestrictedClosure 的規則，再加 5.1 語法掃描
------------------------------------------------------------
local function StripCode(src)
    -- 去掉長字串／長註解、一般註解、字串字面，只留程式本體給 5.1 掃描用
    src = src:gsub("%-%-%[(=*)%[.-%]%1%]", " ")
    src = src:gsub("%[(=*)%[.-%]%1%]", " \"\" ")
    src = src:gsub("%-%-[^\n]*", " ")
    src = src:gsub("\\.", "")
    src = src:gsub("\"[^\"\n]*\"", "\"\"")
    src = src:gsub("'[^'\n]*'", "''")
    return src
end

local FORBIDDEN_51 = {
    { "goto%s+[%a_]", "goto" },
    { "//", "整數除法 //" },
    { "<<", "位元運算 <<" }, { ">>", "位元運算 >>" },
    { "&", "位元運算 &" }, { "|", "位元運算 |" },
    { "~[^=]", "位元運算 ~" }, { "~$", "位元運算 ~" },
    { "<%s*const%s*>", "<const>" }, { "<%s*close%s*>", "<close>" },
    { "::[%a_][%w_]*::", "goto 標籤" },
}

function R.Check(body, signature)
    signature = signature or "self,..."
    if type(body) ~= "string" then return false, "片段不是字串" end
    -- 遊戲照原字串比對（連字串、註解裡的也算）
    if body:match("function") then return false, "The function keyword is not permitted" end
    if body:match("[{}]") then return false, "Direct table creation is not permitted" end
    if not signature:match("^[a-zA-Z_0-9, ]*[.]*$") then return false, "Signature contains invalid characters" end
    local code = StripCode(body)
    for _, rule in ipairs(FORBIDDEN_51) do
        if code:find(rule[1]) then return false, "Lua 5.1 沒有的語法：" .. rule[2] end
    end
    local fn, err = load("return function(" .. signature .. ") " .. body .. "\nend", "snippet", "t", {})
    if not fn then return false, err end
    return true
end

------------------------------------------------------------
-- 字串函式（WoW 全域版；這裡自己實作）
------------------------------------------------------------
local function strsplit(sep, s, limit)
    local out, start, n = {}, 1, 0
    while true do
        n = n + 1
        if limit and n >= limit then out[#out + 1] = s:sub(start); break end
        local i, j = s:find(sep, start, true)
        if not i then out[#out + 1] = s:sub(start); break end
        out[#out + 1] = s:sub(start, i - 1)
        start = j + 1
    end
    return table.unpack(out)
end
local function strtrim(s, chars)
    chars = chars and ("[" .. chars:gsub("%p", "%%%0") .. "]") or "%s"
    return (s:gsub("^" .. chars .. "+", ""):gsub(chars .. "+$", ""))
end
local function strjoin(sep, ...) return table.concat({ ... }, sep) end
local function strconcat(...) return table.concat({ ... }) end

local STRING_FNS = {
    format = string.format, gmatch = string.gmatch, gsub = string.gsub, strbyte = string.byte,
    strchar = string.char, strfind = string.find, strlen = string.len, strlower = string.lower,
    strmatch = string.match, strrep = string.rep, strrev = string.reverse, strsub = string.sub,
    strupper = string.upper, strsplit = strsplit, strtrim = strtrim, strjoin = strjoin, strconcat = strconcat,
    strlenutf8 = function(s) local n = 0; for _ in s:gmatch("[^\128-\191]") do n = n + 1 end return n end,
    strcmputf8i = function(a, b) a, b = a:lower(), b:lower(); return a < b and -1 or (a > b and 1 or 0) end,
    abs = math.abs, acos = math.acos, asin = math.asin, atan = math.atan, atan2 = math.atan,
    ceil = math.ceil, cos = math.cos, deg = math.deg, exp = math.exp, floor = math.floor,
    frexp = function(x) return x, 0 end, ldexp = function(m, e) return m * 2 ^ e end,
    log = math.log, log10 = function(x) return math.log(x, 10) end, max = math.max, min = math.min,
    mod = math.fmod, rad = math.rad, random = math.random, sin = math.sin, tan = math.tan,
    math = math, string = string, select = select, tonumber = tonumber, tostring = tostring, rawtype = type,
}

------------------------------------------------------------
-- 世界
------------------------------------------------------------
local World = {}
World.__index = World

function R.New(opts)
    opts = opts or {}
    local W = setmetatable({
        combat = false,
        keyDownCVar = true,    -- ActionButtonUseKeyDown（遊戲預設開）
        api = {},              -- 白名單 API 的假實作：W.api.GetActionInfo = function(slot) … end
        frames = {},           -- 名字 → frame
        handles = {},          -- frame → handle
        frameOf = {},          -- handle → frame
        envs = {},             -- header frame → 工作環境
        bindings = {},         -- owner frame → { [key] = { target, button, priority } }
        calls = {},            -- CallMethod 記錄 { frame=, method=, args= }
        actions = {},          -- SecureActionButton 照屬性施放的記錄
        violations = {},       -- 戰鬥中插件 Lua 對保護框的違規
        softErrors = {},       -- CallMethod 裡插件函式的錯（遊戲是 SoftError，不中斷片段）
        printed = {},
        cursor = nil,          -- { kind, value, … }
        mouse = {},            -- frame → { x, y }（GetMousePosition 的回傳，0..1）
        state = {},
        reentry = {},          -- CallMethod 接收者裡同步 Execute 的記錄
        inMethod = 0,
    }, World)
    for _, name in ipairs(opts.state or {}) do W.state[name] = true end
    W.api.PlayerInCombat = function() return W.combat end
    -- 單位監看（照 SecureStateDriver.lua 抄：RegisterUnitWatch／UnregisterUnitWatch／UnitWatchRegistered）。
    -- 受限環境的版本收 handle、轉成框交給管理器；登記當下同步檢查一次；之後每一拍由測試叫 W:UnitWatchTick()
    -- （遊戲是管理器的 OnUpdate 每 0.2 秒，遇到換目標、修飾鍵等事件提早一拍）
    W.watch = {}                 -- frame → asState
    W.unitExists = function(unit) return unit == "player" end
    W.watchCalls = 0             -- 登記／取消登記被叫了幾次（測試看「關掉後真的停了」）
    W.watchRegs = 0              -- 其中「登記」幾次（功能關掉時一次都不該有）
    local function frameOf(h) return (type(h) == "table" and W.frameOf[h]) or h end
    W.api.RegisterUnitWatch = function(h, asState)
        local f = frameOf(h)
        W.watchCalls = W.watchCalls + 1
        W.watchRegs = W.watchRegs + 1
        W.watch[f] = asState and true or false
        W:UpdateUnitWatch(f, W.watch[f])
    end
    W.api.UnregisterUnitWatch = function(h)
        W.watchCalls = W.watchCalls + 1
        W.watch[frameOf(h)] = nil
    end
    W.api.UnitWatchRegistered = function(h) return W.watch[frameOf(h)] ~= nil end
    W.api.print = function(...) W.printed[#W.printed + 1] = table.concat({ ... }, " ") end
    return W
end

function World:SetCombat(on) self.combat = on and true or false end

-- SecureStateDriverManager_UpdateUnitWatch：狀態模式只在值不同時寫 state-unitexists；否則 Show／Hide＋statehidden。
-- 管理器是暴雪的 secure 程式碼：直接寫屬性（不經插件側的戰鬥守門）
function World:UpdateUnitWatch(f, doState)
    local unit = f.attrs.unit
    local exists = unit and self.unitExists(unit) or false
    if doState then
        if f.attrs["state-unitexists"] ~= exists then
            f.attrs["state-unitexists"] = exists
            f:AttributeChanged("state-unitexists", exists)
        end
    else
        f.shown = exists and true or false
        f.attrs.statehidden = (not exists) or nil
        f:AttributeChanged("statehidden", f.attrs.statehidden)
    end
end

-- 管理器的一拍：照登記表逐一檢查（遊戲是 pairs 走訪，過程中被取消登記的照樣不會再被叫到）
function World:UnitWatchTick()
    local list = {}
    for f in pairs(self.watch) do list[#list + 1] = f end
    for _, f in ipairs(list) do
        local doState = self.watch[f]
        if doState ~= nil then self:UpdateUnitWatch(f, doState) end
    end
    return #list
end

function World:Violate(frame, what)
    self.violations[#self.violations + 1] = (frame.name or "?") .. ":" .. what
end

local function isHandle(W, v) return type(v) == "table" and W.frameOf[v] ~= nil end

-- 片段邊界上的 scrub：table／function 變 nil（handle 例外）
local function scrub(W, ...)
    local n, out = select("#", ...), {}
    for i = 1, n do
        local v = select(i, ...)
        local t = type(v)
        if t == "table" and not isHandle(W, v) then v = nil
        elseif t == "function" or t == "thread" or t == "userdata" then v = nil end
        out[i] = v
    end
    return table.unpack(out, 1, n)
end

------------------------------------------------------------
-- 受限環境本體（每個 header 一張工作環境）
------------------------------------------------------------
function World:Env(header)
    local env = self.envs[header]
    if env then return env end
    local W = self
    local working = { _G = nil, owner = self:Handle(header) }
    local base = {}
    for k, v in pairs(STRING_FNS) do base[k] = v end
    for _, name in ipairs(R.MACRO_CONDITIONALS) do
        base[name] = function(...) local f = W.api[name]; if f then return f(...) end return nil end
    end
    for _, name in ipairs(R.ENV_API) do
        base[name] = function(...)
            local f = W.api[name]
            if not f then return nil end
            if name == "GetActionInfo" then
                -- 照暴雪 scrubActionInfo：一鍵輔助給「目前建議的法術」（W.assistedSpell，會變）、safe 種類照給、其他只給種類
                local kind, id, sub = f(...)
                if kind == "spell" and sub == "assistedcombat" then return kind, W.assistedSpell, sub end
                if kind and not R.SAFE_ACTION_TYPES[kind] then return kind end
                return kind, id, sub
            end
            return f(...)
        end
    end
    base.newtable = function(...) return { ... } end
    base.copytable = function(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end
    base.pairs, base.ipairs, base.next, base.unpack = pairs, ipairs, next, table.unpack
    base.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    base.tinsert, base.tremove = table.insert, table.remove
    base.type = function(v) if isHandle(W, v) then return "userdata" end return type(v) end
    base.rtgsub = string.gsub
    base.table = { maxn = function(t) return #t end, insert = table.insert, remove = table.remove,
        sort = table.sort, concat = table.concat, wipe = base.wipe, new = base.newtable }

    env = setmetatable({}, {
        __index = function(_, k)
            local v = base[k]
            if v ~= nil then return v end
            v = working[k]
            if v ~= nil then return v end
            if k == "control" then return W.control end
            if k == "_G" then return working end
            if W.state[k] then return nil end
            error("受限環境沒有這個名字：" .. tostring(k), 2)
        end,
        __newindex = function(_, k, v)
            if not (W.state[k] or k == "owner") then
                error("片段寫了沒宣告的環境全域：" .. tostring(k) .. "（漏了 local，或要加進 state 清單）", 2)
            end
            working[k] = v
        end,
    })
    self.envs[header] = env
    self.working = self.working or {}
    self.working[header] = working
    return env
end

-- 讀某個 header 的環境全域（測試斷言用）
function World:Peek(header, name)
    local w = self.working and self.working[header]
    return w and w[name]
end

function World:Exec(header, selfFrame, control, signature, body, ...)
    if type(body) ~= "string" then return end
    local ok, err = R.Check(body, signature)
    if not ok then error("片段編不過：" .. tostring(err), 2) end
    -- 環境跟著 header 走（遊戲是 setfenv 到同一張受限環境、執行時切工作環境），這裡每次照 header 載入
    local env = self:Env(header)
    local fn = assert(load("return function(" .. signature .. ") " .. body .. "\nend", "snippet", "t", env))()
    local prev = self.control
    self.control = control
    local results = table.pack(pcall(fn, self:Handle(selfFrame), scrub(self, ...)))
    self.control = prev
    if not results[1] then error("片段執行錯誤：" .. tostring(results[2]), 2) end
    return scrub(self, table.unpack(results, 2, results.n))
end

------------------------------------------------------------
-- frame（插件 Lua 這一側看到的物件）
------------------------------------------------------------
local Frame = {}
Frame.__index = Frame

function World:Frame(name, o)
    o = o or {}
    local f = setmetatable({
        W = self, name = name, attrs = {}, shown = o.shown ~= false,
        protected = o.protected ~= false, objectType = o.type or (o.button and "Button") or "Frame",
        header = o.header or false, parent = o.parent, children = {},
        points = {}, wraps = {}, width = o.width or 36, height = o.height or 36, scale = 1, alpha = 1,
        level = 1, strata = "MEDIUM", mouse = true, enabled = true,
    }, Frame)
    if o.parent then table.insert(o.parent.children, f) end
    if name then self.frames[name] = f end
    return f
end

function World:Handle(frame)
    local h = self.handles[frame]
    if h then return h end
    h = setmetatable({}, { __index = function(_, k)
        local m = R.HANDLE[k]
        if not m then error("handle 沒有這個方法：" .. tostring(k), 2) end
        return m
    end, __metatable = "handle" })
    self.handles[frame] = h
    self.frameOf[h] = frame
    return h
end

function Frame:GetName() return self.name end
function Frame:IsShown() return self.shown end
function Frame:GetAttribute(k) return self.attrs[k] end
function Frame:IsProtected() return self.protected end

local function guarded(self, what)
    if self.W.combat and self.protected then self.W:Violate(self, what); return false end
    return true
end

function Frame:SetAttribute(k, v)
    if not guarded(self, "SetAttribute(" .. tostring(k) .. ")") then return end
    self.attrs[k] = v
    self:AttributeChanged(k, v)
end

function Frame:AttributeChanged(k, v)
    local body = self.attrs["_onattributechanged"]
    if body and k ~= "_onattributechanged" then
        self.W:Exec(self, self, self.W:Handle(self), "self,name,value", body, k, v)
    end
    -- SecureHandlerStateTemplate：state-<id> 每次被寫都跑 _onstate-<id>（SecureHandler_StateOnAttributeChanged；
    -- 引擎每次 SetAttribute 都發 OnAttributeChanged，不比值有沒有變）
    local id = type(k) == "string" and k:match("^state%-(.+)")
    local sb = id and self.attrs["_onstate-" .. id]
    if sb then
        self.W:Exec(self, self, self.W:Handle(self), "self,stateid,newstate", sb, id, v)
    end
end

function Frame:SetFrameRef(label, other)
    if not guarded(self, "SetFrameRef") then return end
    self.attrs["frameref-" .. label] = self.W:Handle(other)
end

function Frame:Execute(body)
    if not self.header then error("Execute 只有 SecureHandler 模板才有") end
    if self.W.inMethod > 0 then
        local msg = "CallMethod 接收者裡同步 Execute（要延一幀）：" .. tostring(body):sub(1, 60)
        self.W.reentry[#self.W.reentry + 1] = msg
        error(msg, 2)
    end
    if not guarded(self, "Execute") then return end
    return self.W:Exec(self, self, self.W:Handle(self), "self", body)
end

function Frame:WrapScript(target, script, pre, post)
    if not self.header then error("WrapScript 只有 SecureHandler 模板才有") end
    if self.W.combat then self.W:Violate(self, "WrapScript"); return end
    if not target.protected then error("WrapScript 的對象必須是保護框") end
    target.wraps[script] = target.wraps[script] or {}
    table.insert(target.wraps[script], { header = self, pre = pre, post = post })
    -- 遊戲：包上之後那個 script 換成暴雪的包裝函式（每次新的閉包）；Root.Wrap 拿它確認包成功
    target.scripts = target.scripts or {}
    target.scripts[script] = function() end
end

function Frame:Show() if guarded(self, "Show") then self.shown = true end end
function Frame:Hide() if guarded(self, "Hide") then self.shown = false end end
function Frame:SetPoint(...) if guarded(self, "SetPoint") then table.insert(self.points, { ... }) end end
function Frame:ClearAllPoints() if guarded(self, "ClearAllPoints") then self.points = {} end end

------------------------------------------------------------
-- handle 方法（片段這一側）
------------------------------------------------------------
local H = {}
R.HANDLE = H

local function F(h)
    for _, W in pairs(R.worlds) do
        local f = W.frameOf[h]
        if f then return f, W end
    end
    error("不是有效的 frame handle")
end
R.worlds = setmetatable({}, { __mode = "k" })
local origNew = R.New
function R.New(opts)
    local W = origNew(opts)
    R.worlds[W] = W
    return W
end

local POINTS = { TOP = true, BOTTOM = true, LEFT = true, RIGHT = true, CENTER = true,
    TOPLEFT = true, BOTTOMLEFT = true, TOPRIGHT = true, BOTTOMRIGHT = true }

function H:GetName() return (F(self)).name end
function H:GetID() return (F(self)).id or 0 end
function H:IsShown() return (F(self)).shown end
function H:IsVisible()
    local f = F(self)
    while f do if not f.shown then return false end f = f.parent end
    return true
end
function H:GetWidth() return (F(self)).width end
function H:GetHeight() return (F(self)).height end
function H:GetScale() return (F(self)).scale end
function H:GetEffectiveScale() return (F(self)).scale end
function H:GetRect() local f = F(self); return f.x or 0, f.y or 0, f.width, f.height end
function H:GetFrameLevel() return (F(self)).level end
function H:GetFrameStrata() return (F(self)).strata end
function H:IsMouseEnabled() return (F(self)).mouse end
function H:GetObjectType() return (F(self)).objectType end
function H:IsObjectType(t) return (F(self)).objectType == t end
function H:IsProtected() return (F(self)).protected end
function H:GetAttribute(name)
    if type(name) ~= "string" or name:match("^_") then return nil end
    local f, W = F(self)
    local v = f.attrs[name]
    if isHandle(W, v) then return v end
    return (scrub(W, v))
end
function H:GetFrameRef(label)
    if type(label) ~= "string" then return nil end
    local f, W = F(self)
    local v = f.attrs["frameref-" .. label]
    if isHandle(W, v) then return v end
end
function H:GetParent()
    local f, W = F(self)
    return f.parent and W:Handle(f.parent) or nil
end
function H:GetChildren()
    local f, W = F(self)
    local out = {}
    for _, c in ipairs(f.children) do if c.protected then out[#out + 1] = W:Handle(c) end end
    return table.unpack(out)
end
function H:GetMousePosition()
    local f, W = F(self)
    local m = W.mouse[f]
    if m then return m[1], m[2] end
end
-- 只看框自己的矩形（不看顯示與否：暴雪的 CheckUnderMouse 只拿 GetRect）；recursive 照暴雪
-- RF_CheckUnderMouse：只看保護而且看得到的子框（暴雪那支遇到第一個不中的子框就只往它底下找，這裡照抄）
local function underMouse(W, f, recursive)
    if W.mouse[f] ~= nil then return true end
    if not recursive then return false end
    for _, c in ipairs(f.children) do
        local vis = true
        local p = c
        while p do if not p.shown then vis = false; break end p = p.parent end
        if c.protected and vis then
            if W.mouse[c] ~= nil then return true end
            return underMouse(W, c, true)
        end
    end
    return false
end
function H:IsUnderMouse(recursive) local f, W = F(self); return underMouse(W, f, recursive) end
function H:GetNumPoints() return #(F(self)).points end
function H:GetPoint(i) local p = (F(self)).points[i or 1]; if p then return table.unpack(p) end end

local function setAttr(f, name, value)
    f.attrs[name] = value
    f:AttributeChanged(name, value)
end
function H:Show(skipAttr) local f, W = F(self); f.shown = true; if not skipAttr then f.attrs.statehidden = nil end end
function H:Hide(skipAttr) local f, W = F(self); f.shown = false; if not skipAttr then f.attrs.statehidden = true end end
function H:SetID(id) (F(self)).id = tonumber(id) or 0 end
function H:SetWidth(w) (F(self)).width = tonumber(w) end
function H:SetHeight(h) (F(self)).height = tonumber(h) end
function H:SetScale(s) (F(self)).scale = tonumber(s) end
function H:SetAlpha(a) (F(self)).alpha = tonumber(a) end
function H:SetFrameLevel(l) (F(self)).level = tonumber(l) end
function H:SetFrameStrata(s) (F(self)).strata = tostring(s) end
function H:EnableMouse(on) (F(self)).mouse = on and true or false end
function H:Raise() end
function H:Lower() end
function H:RegisterAutoHide() end
function H:UnregisterAutoHide() end
function H:Disable()
    local f = F(self)
    if f.objectType ~= "Button" then error("Frame is not a Button") end
    f.enabled = false
end
function H:Enable()
    local f = F(self)
    if f.objectType ~= "Button" then error("Frame is not a Button") end
    f.enabled = true
end
function H:ClearAllPoints() (F(self)).points = {} end
function H:SetPoint(point, rel, relpoint, x, y)
    local f, W = F(self)
    if type(relpoint) == "number" then relpoint, x, y = nil, relpoint, x end
    if relpoint == nil then relpoint = point end
    if x == nil and y == nil then x, y = 0, 0 else x, y = tonumber(x), tonumber(y) end
    if not POINTS[point] then error("Invalid point '" .. tostring(point) .. "'") end
    if not POINTS[relpoint] then error("Invalid relative point '" .. tostring(relpoint) .. "'") end
    if not (x and y) then error("Invalid offset") end
    local target
    if isHandle(W, rel) then
        target = W.frameOf[rel]
        if not target.protected then error("Invalid relative frame handle") end
    elseif rel == nil or rel == "$screen" then target = "$screen"
    elseif rel == "$cursor" then target = "$cursor"
    elseif rel == "$parent" then target = f.parent or "$screen"
    else error("Invalid relative frame id '" .. tostring(rel) .. "'") end
    table.insert(f.points, { point, target, relpoint, x, y })
end
function H:SetAllPoints(rel)
    local f, W = F(self)
    if isHandle(W, rel) and not W.frameOf[rel].protected then error("Invalid relative frame handle") end
    f.points = { { "ALL", rel } }
end
function H:SetAttribute(name, value)
    local f, W = F(self)
    if type(name) ~= "string" or name:match("^_") then error("Invalid attribute name") end
    local t = type(value)
    if t ~= "string" and t ~= "nil" and t ~= "number" and t ~= "boolean" and not isHandle(W, value) then
        error("Invalid attribute value")
    end
    setAttr(f, name, value)
end
function H:SetParent(h)
    local f, W = F(self)
    local parent
    if h ~= nil then
        if not isHandle(W, h) then error("Invalid frame handle for SetParent") end
        parent = W.frameOf[h]
        if not parent.protected then error("Invalid frame handle for SetParent") end
    end
    if f.parent then
        for i, c in ipairs(f.parent.children) do if c == f then table.remove(f.parent.children, i) break end end
    end
    f.parent = parent
    if parent then table.insert(parent.children, f) end
end
function H:ClearBindings() local f, W = F(self); W.bindings[f] = nil end
function H:ClearBinding(key) local f, W = F(self); if W.bindings[f] then W.bindings[f][key] = nil end end
function H:SetBindingClick(priority, key, name, button)
    local f, W = F(self)
    if isHandle(W, name) then name = W.frameOf[name].name end
    if type(name) ~= "string" or name:match(":") then error("Invalid click target name") end
    if button ~= nil and type(button) ~= "string" then error("Invalid button name") end
    W.bindings[f] = W.bindings[f] or {}
    W.bindings[f][key] = { target = name, button = button, priority = priority and true or false }
end
function H:SetBinding(priority, key, action)
    local f, W = F(self)
    if action ~= nil and type(action) ~= "string" then error("Invalid binding action") end
    W.bindings[f] = W.bindings[f] or {}
    W.bindings[f][key] = action and { action = action, priority = priority and true or false } or nil
end
function H:Run(body, ...)
    local f, W = F(self)
    return W:Exec(f, f, self, "self,...", body, ...)
end
function H:RunFor(other, body, ...)
    local f, W = F(self)
    return W:Exec(f, other and W.frameOf[other] or f, self, "self,...", body, ...)
end
function H:RunAttribute(attr, ...)
    local f, W = F(self)
    if type(attr) ~= "string" then error("Invalid snippet attribute") end
    local body = f.attrs[attr]
    if type(body) ~= "string" then error("Invalid snippet body") end
    return W:Exec(f, f, self, "self,...", body, ...)
end
function H:CallMethod(method, ...)
    local f, W = F(self)
    if type(method) ~= "string" then error("Method name must be a string") end
    local args = table.pack(scrub(W, ...))
    W.calls[#W.calls + 1] = { frame = f.name, method = method, args = args }
    local fn = f[method]
    if type(fn) ~= "function" then
        W.softErrors[#W.softErrors + 1] = "Invalid method '" .. method .. "'"
        return
    end
    W.inMethod = W.inMethod + 1
    local ok, err = pcall(fn, f, table.unpack(args, 1, args.n))
    W.inMethod = W.inMethod - 1
    if not ok then W.softErrors[#W.softErrors + 1] = tostring(err) end
end

------------------------------------------------------------
-- 派送：點擊、拖放、狀態驅動器
------------------------------------------------------------
-- SecureActionButton 照屬性施放（只記錄）。
-- 哪一下施放照暴雪 SecureActionButton_OnClick：插件的按鈕拿不到「這是滑鼠」的旗標，所以
-- useOnKeyDown 屬性（沒設就看 CVar ActionButtonUseKeyDown，W.keyDownCVar，預設開）對滑鼠鍵盤一樣生效；
-- pressAndHoldAction 強制按下施放；放開時走 releasePressAndHoldAction（照 typerelease 再做一次，記 release = true）
local function DefaultClick(W, f, button, down)
    local t = f.attrs.type
    local onDown = f.attrs.useOnKeyDown
    if onDown == nil then onDown = W.keyDownCVar end
    local hold = f.attrs.pressAndHoldAction
    if hold then onDown = true end
    if t and ((down and onDown) or (not down and not onDown)) then
        W.actions[#W.actions + 1] = { frame = f.name, button = button, down = down, type = t,
            spell = f.attrs.spell, item = f.attrs.item, macro = f.attrs.macro, macrotext = f.attrs.macrotext, toy = f.attrs.toy,
            unit = f.attrs.unit, selfcast = f.attrs.checkselfcast }
    elseif t and hold and not down then
        W.actions[#W.actions + 1] = { frame = f.name, button = button, down = false, type = f.attrs.typerelease or t,
            spell = f.attrs.spell, release = true }
    end
    if f.onClick then f.onClick(f, button, down) end
end

local function eligible(W, f) return (not W.combat) or f.protected end

function World:Click(f, button, down)
    button = button or "LeftButton"
    local wraps = f.wraps.OnClick or {}
    local function run(level, btn)
        local w = wraps[level]
        if not w then return DefaultClick(self, f, btn, down) end
        local message, newbutton
        if eligible(self, f) then
            newbutton, message = self:Exec(w.header, f, self:Handle(w.header), "self,button,down", w.pre, btn, down)
            if newbutton == false then return end
            if newbutton then btn = tostring(newbutton) end
        end
        run(level - 1, btn)
        if w.post and message ~= nil then
            self:Exec(w.header, f, self:Handle(w.header), "self,message,button,down", w.post, message, btn, down)
        end
    end
    run(#wraps, button)
end

-- 按鍵：找綁定（優先綁定先），轉成對目標框的點擊（按下與放開各一次）
function World:Binding(key)
    local found
    for owner, map in pairs(self.bindings) do
        local b = map[key]
        if b and (not found or (b.priority and not found.priority)) then found = b end
    end
    return found
end

function World:Press(key, down)
    local b = self:Binding(key)
    if not b or not b.target then return false end
    local f = self.frames[b.target]
    if not f then return false end
    self:Click(f, b.button or "LeftButton", down)
    return true
end

local function pickupAny(W, kind, target, ...)
    if kind == "clear" then
        -- "clear" 之後的三個值是下一個要放上游標的東西（PickupAny 的同一套規則）
        W.cursor = nil
        if target == nil then return end
        return pickupAny(W, target, ...)
    end
    if kind == nil then return end
    -- 遊戲的 PickupAny 照種類拿起來，之後 GetCursorInfo 是那個種類自己的形狀
    if kind == "spell" then W.cursor = { "spell", 1, "spell", target, target }
    elseif kind == "item" or kind == "macro" then W.cursor = { kind, target }
    else W.cursor = { kind, target, ... } end
end

-- script＝"OnDragStart"|"OnReceiveDrag"；游標內容在 W.cursor = { kind, value, … }
function World:Drag(f, script, button)
    button = button or "LeftButton"
    local wraps = f.wraps[script] or {}
    local function run(level)
        local w = wraps[level]
        if not w then
            if f[script] then f[script](f, button) end
            return
        end
        local message
        if eligible(self, f) then
            local c = self.cursor or {}
            local pt, target, x1, x2, x3 = self:Exec(w.header, f, self:Handle(w.header), "self,button,kind,value,...",
                w.pre, button, table.unpack(c))
            if pt == false then return end
            if pt == "message" then message = target
            elseif pt then pickupAny(self, pt, target, x1, x2, x3); return end
        end
        run(level - 1)
        if w.post and message ~= nil then
            self:Exec(w.header, f, self:Handle(w.header), "self,message,button", w.post, message, button)
        end
    end
    run(#wraps)
end

-- 狀態驅動器換值：跑 _onstate-<id>（自己的環境，control＝自己）
function World:SetState(f, stateid, newstate)
    f.attrs["state-" .. stateid] = newstate
    local body = f.attrs["_onstate-" .. stateid]
    if body then self:Exec(f, f, self:Handle(f), "self,stateid,newstate", body, stateid, newstate) end
end

-- 測試斷言用：某個 owner 目前的綁定，排序後的字串 "KEY>目標:按鍵 …"
function World:BindingsOf(owner)
    local map, out = self.bindings[owner] or {}, {}
    for k, b in pairs(map) do
        out[#out + 1] = k .. ">" .. tostring(b.target or b.action) .. (b.button and (":" .. b.button) or "")
    end
    table.sort(out)
    return table.concat(out, " ")
end

return R
