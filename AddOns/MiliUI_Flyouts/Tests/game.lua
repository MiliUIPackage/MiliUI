------------------------------------------------------------
-- 整合測試底座（不進 TOC）：把插件真的 Lua 模組（Root／Frames／Layout／Follow／Display／Skin／HostOverlay）
-- 跑在受限環境 harness（restricted.lua）上 —— CreateFrame 建出來的就是 harness 的框，片段照樣在白名單環境裡跑。
-- 用來抓「Layout 發佈的屬性名跟片段讀的對不上」這類只有串起來才看得到的錯。
--
--   local G = dofile(here .. "/game.lua")
--   local g = G.New()                       -- 世界：兩條列（ActionButton1..12 會換頁、MultiBarBottomLeftButton1..12）
--   g.bar[61] = { "spell", 100 }            -- 動作格內容（GetActionInfo）
--   g.Boot()                                -- 照 TOC 載入（設定介面那幾支除外）並送 PLAYER_LOGIN
--   g.ns.Layout.All("test")
--   g.SetCombat(true) / g.RunTimers() / g.Fire("PLAYER_REGEN_ENABLED")
--
-- 比遊戲寬鬆：貼圖、字、冷卻這些外觀物件都是「什麼方法都吃、什麼都不回」的空殼；只驗流程不驗畫面。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local R = dofile(here .. "/restricted.lua")

local G = {}

local NOOP = function() end
-- 外觀物件：任何方法都是空函式
local function Region()
    return setmetatable({}, { __index = function() return NOOP end })
end

-- harness 的 Frame 類別補上插件側會呼叫、但 harness 沒有的 widget 方法
local patched = false
local function PatchFrame(W)
    if patched then return end
    patched = true
    local F = getmetatable(W:Frame(nil, { protected = false })).__index
    F.GetFrameLevel = function(self) return self.level end
    F.SetFrameLevel = function(self, l) self.level = l end
    F.GetFrameStrata = function(self) return self.strata end
    F.SetFrameStrata = function(self, s) self.strata = s end
    F.GetWidth = function(self) return self.width end
    F.GetHeight = function(self) return self.height end
    F.SetSize = function(self, w, h) self.width, self.height = w, h end
    F.GetEffectiveScale = function(self) return self.scale end
    F.GetCenter = function(self) return self.x, self.y end
    F.IsVisible = function(self)
        local f = self
        while f do if not f.shown then return false end f = f.parent end
        return true
    end
    F.IsMouseOver = function(self) return self.mouseOver or false end
    F.GetParent = function(self) return self.parent end
    F.EnableMouse = function(self, on) self.mouse = on and true or false end
    F.SetAllPoints = function(self, rel) self.points = { { "ALL", rel } } end
    F.CreateTexture = function() return Region() end
    F.CreateFontString = function() return Region() end
    F.CreateLine = function() return Region() end
    F.CreateMaskTexture = function() return Region() end
    -- HookScript 照遊戲疊起來（同一個 script 可以有好幾個掛勾）；g.Hook(frame, script, …) 依序叫
    F.HookScript = function(self, k, fn)
        self.hooks = self.hooks or {}
        local list = self.hooks[k] or {}
        self.hooks[k] = list
        list[#list + 1] = fn
    end
    F.GetScript = function(self, k) return self.scripts and self.scripts[k] end
    F.EnableMouseWheel = function(self, on) self.wheel = on and true or false end
    F.SetScript = function(self, k, fn) self.scripts = self.scripts or {}; self.scripts[k] = fn end
    F.RegisterEvent = function(self, e) self.events = self.events or {}; self.events[e] = true end
    F.UnregisterEvent = function(self, e) if self.events then self.events[e] = nil end end
    F.UnregisterAllEvents = function(self) self.events = {} end
    F.SetAlpha = function(self, a) self.alpha = a end
    -- 沒補到的 widget 方法一律空函式；只認大寫開頭的名字（WoW 的方法），小寫的欄位（mfArt…）照常是 nil
    setmetatable(F, { __index = function(_, k)
        if type(k) == "string" and k:match("^%u") then return NOOP end
    end })
end

function G.New(opts)
    opts = opts or {}
    local W = R.New({ state = {} })
    PatchFrame(W)
    local g = { W = W, bar = {}, page = 1, keys = {}, cursor = nil, timers = {}, tickers = {}, macros = {} }

    local env = Env.WoW({ locale = "zhTW" })
    env._G = env
    g.env = env
    local UIParent = W:Frame("UIParent", { protected = false })
    UIParent.width, UIParent.height, UIParent.scale = 1920, 1080, 1
    env.UIParent = UIParent
    env.PixelUtil = {
        GetNearestPixelSize = function(n) return n end,
        GetPixelToUIUnitFactor = function() return 1 end,
    }
    env.GetPhysicalScreenSize = function() return 1920, 1080 end
    env.CreateFrame = function(kind, name, parent, template)
        template = template or ""
        local f = W:Frame(name, {
            protected = template:find("Secure") ~= nil,
            header = template:find("SecureHandler") ~= nil,
            button = (kind == "Button") or nil,
            parent = parent,
        })
        f.objectType = kind
        if name then env[name] = f end
        g.created = (g.created or 0) + 1
        return f
    end
    env.InCombatLockdown = function() return W.combat end
    env.C_Timer = {
        After = function(_, fn) g.timers[#g.timers + 1] = fn end,
        NewTicker = function(_, fn) local t = { fn = fn }; t.Cancel = function() t.dead = true end; g.tickers[#g.tickers + 1] = t; return t end,
    }
    env.GetTime = function() return g.now or 0 end
    env.RegisterStateDriver = function(frame, state, cond) frame.driver = { state, cond } end
    env.GetBindingKey = function(cmd) local k = g.keys[cmd]; if k then return table.unpack(k) end end
    env.GetBindingText = function(k) return k end
    env.GetActionInfo = function(slot) local a = g.bar[slot]; if a then return a[1], a[2], a[3] end end
    env.GetCursorInfo = function() if g.cursor then return table.unpack(g.cursor) end end
    env.ClearCursor = function() g.cursor = nil end
    env.GetMacroInfo = function(i) local m = g.macros[i]; if m then return m[1], m[2], m[3] end end
    env.GetNumMacros = function() return #g.macros, 0 end
    env.MAX_ACCOUNT_MACROS = 120
    env.GetCVarBool = function() return false end
    env.GetModifiedClick = function() return "NONE" end
    env.C_ActionBar = {
        GetActionBarPage = function() return g.page end,
        HasVehicleActionBar = function() return false end,
        HasOverrideActionBar = function() return false end,
        HasTempShapeshiftActionBar = function() return false end,
        HasBonusActionBar = function() return false end,
    }
    env.C_Spell = {
        GetSpellTexture = function(id) return 1000 + id end,
        PickupSpell = function(id) g.cursor = { "spell", 1, "spell", id, id } end,
    }
    env.C_Item = { PickupItem = function(id) g.cursor = { "item", id } end }
    env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }

    -- A3：游標位置、游標下的框、提示框、掛勾、EventRegistry、修飾鍵
    g.mx, g.my = 0, 0
    env.GetCursorPosition = function() return g.mx, g.my end
    env.GetMouseFoci = function() return { g.focus } end
    env.IsModifiedClick = function(what) return g.mods and g.mods[what] or false end
    env.IsAltKeyDown = function() return g.alt or false end
    env.IsControlKeyDown = function() return g.ctrl or false end
    env.IsShiftKeyDown = function() return g.shift or false end
    env.IsMetaKeyDown = function() return false end
    env.SHIFT_KEY_TEXT = "Shift"
    env.PlaceAction = function(slot)
        local c = g.cursor
        local old = g.bar[slot]
        if c then g.bar[slot] = { c[1] == "spell" and "spell" or c[1], c[1] == "spell" and c[4] or c[2] } end
        g.cursor = old and (old[1] == "spell" and { "spell", 1, "spell", old[2], old[2] } or { old[1], old[2] }) or nil
    end
    env.hooksecurefunc = function(t, name, fn)
        if type(t) == "string" then t, name, fn = env, t, name end
        local orig = t[name]
        t[name] = function(...)
            local r = table.pack(orig(...))
            fn(...)
            return table.unpack(r, 1, r.n)
        end
    end
    local tip = { lines = {}, shown = false }
    function tip:SetOwner(owner) self.owner = owner; self.lines = {}; self.shown = false end
    function tip:GetOwner() return self.owner end
    function tip:IsOwned(o) return self.owner == o end
    function tip:SetText(t) self.lines = { t } end
    function tip:AddLine(t) self.lines[#self.lines + 1] = t end
    function tip:ClearLines() self.lines = {} end
    function tip:Show() self.shown = true end
    function tip:Hide() self.shown = false; self.owner = nil end
    function tip:IsShown() return self.shown end
    function tip:SetSpellByID(id) self.lines = { "spell:" .. id }; return true end
    function tip:SetItemByID(id) self.lines = { "item:" .. id }; return true end
    function tip:SetAction(slot) local a = g.bar[slot]; self.lines = { a and (a[1] .. ":" .. tostring(a[2])) or "" }; return a ~= nil end
    env.GameTooltip = tip
    g.tip = tip
    local registry = {}
    env.EventRegistry = {
        RegisterCallback = function(_, event, fn, owner)
            registry[event] = registry[event] or {}
            table.insert(registry[event], { fn = fn, owner = owner })
        end,
        TriggerEvent = function(_, event, ...)
            for _, c in ipairs(registry[event] or {}) do c.fn(c.owner, ...) end
        end,
    }

    -- 受限環境那一側的 API 跟插件側看到同一份資料
    W.api.GetActionInfo = env.GetActionInfo
    W.api.GetActionBarPage = function() return g.page end
    W.api.HasVehicleActionBar = function() return false end
    W.api.HasOverrideActionBar = function() return false end
    W.api.HasTempShapeshiftActionBar = function() return false end
    W.api.HasBonusActionBar = function() return false end
    W.api.IsSpellHelpful = function() return false end
    W.api.IsSpellHarmful = function() return false end
    W.api.IsPressHoldReleaseSpell = function() return false end

    -- 暴雪的快捷列按鈕（排成橫列：x 往右、y 固定在下方）
    g.buttons = {}
    local function Button(name, slot, x, y)
        local b = W:Frame(name, { button = true })
        b.width, b.height, b.x, b.y = 45, 45, x, y
        b.action = slot
        -- 快捷鍵文字層：暴雪寫死 level 500
        local tc = W:Frame(nil, { protected = false, parent = b })
        tc.level = 500
        b.TextOverlayContainer = tc
        b.onClick = function(self, button, down)
            g.casts = (g.casts or 0) + 1
        end
        env[name] = b
        g.buttons[name] = b
        return b
    end
    for i = 1, 12 do Button("ActionButton" .. i, i, 500 + i * 48, 60) end
    for i = 1, 12 do Button("MultiBarBottomLeftButton" .. i, 60 + i, 500 + i * 48, 110) end

    function g.SetPage(p)
        g.page = p
        for i = 1, 12 do g.buttons["ActionButton" .. i].action = (p - 1) * 12 + i end
    end

    function g.SetCombat(on) W:SetCombat(on) end

    -- 跑一次所有還活著的 ticker（Metro）
    function g.RunTickers()
        for _, t in ipairs(g.tickers) do if not t.dead then t.fn() end end
    end

    -- 叫某個框某個 script 的掛勾（HookScript 疊起來的）與 SetScript 的本體
    function g.Hook(frame, script, ...)
        if frame.scripts and frame.scripts[script] then frame.scripts[script](frame, ...) end
        for _, fn in ipairs(frame.hooks and frame.hooks[script] or {}) do fn(frame, ...) end
    end

    function g.RunTimers()
        local n = 0
        while #g.timers > 0 and n < 50 do
            local list = g.timers
            g.timers = {}
            for _, fn in ipairs(list) do fn() end
            n = n + 1
        end
    end

    -- 送事件給所有註冊了它的框（含 Init 的 boot、各模組的 ev）
    function g.Fire(event, ...)
        for _, f in pairs(W.frames) do
            if f.events and f.events[event] and f.scripts and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
        for _, f in ipairs(g.anon or {}) do
            if f.events and f.events[event] and f.scripts and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end

    -- 匿名框（CreateFrame 不給名字）也要收得到事件
    local mk = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
        local f = mk(kind, name, parent, template)
        if not name then g.anon = g.anon or {}; g.anon[#g.anon + 1] = f end
        return f
    end

    function g.Boot()
        local UI_ONLY = {
            ["Libs\\MiliUIWidgets\\Env.lua"] = true, ["Libs\\MiliUIWidgets\\Widgets.lua"] = true,
            ["Libs\\MiliUIWidgets\\ContextMenu.lua"] = true, ["Libs\\MiliUIWidgets\\Controls.lua"] = true,
            ["Libs\\MiliUIWidgets\\Window.lua"] = true, ["Libs\\MiliUIWidgets\\BlizzOptions.lua"] = true,
        }
        local files = {}
        for line in io.lines(Env.ROOT .. "/MiliUI_Flyouts.toc") do
            if line:match("%.lua$") and not line:match("^#") and not UI_ONLY[line] and not line:match("^Options\\") then
                files[#files + 1] = (line:gsub("\\", "/"))
            end
        end
        env.SlashCmdList = {}
        env.GetBuildInfo = function() return "12.1.7", "70000", "Dec 1 2026", 120107 end
        g.ns = Env.Load(env, files)
        g.Fire("PLAYER_LOGIN")
        g.root = W.frames.MiliUIFlyoutsRoot
        return g.ns
    end

    return g
end

return G
