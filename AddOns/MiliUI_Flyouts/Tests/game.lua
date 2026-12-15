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
--
-- R1 補的（審查指出底座跟遊戲不同、讓 bug 漏網的地方）：
--   * 計時器照延遲排：C_Timer.After(d, fn) 記到 g.now + d；g.Advance(dt) 推進時間、只跑到期的（照到期時間、同時到期照登記順序）；
--     g.RunTimers() 一路推進到沒有排著的（舊測試的「全部跑完」）。GetTime 回 g.now。
--   * 背包與玩具：g.bag[物品] = 數量（沒寫＝nil＝不知道，當成有）、g.toys[物品] = true；C_Item.GetItemCount／PlayerHasToy／
--     C_ToyBox 都照這兩張表 ——「隱藏沒有的物品」與玩具的路徑在整合測試裡真的跑得到。
--   * g.cursor 跟 harness 的 W.cursor 是同一個（片段拖出放上游標的，插件側的 GetCursorInfo 看得到）。
--   * 暴雪按鈕的點擊：g.casts＝交還給暴雪按鈕的點擊次數（按下放開都算）；g.fired＝真的會施放的那一下
--     （ActionButtonUseKeyDown 開：按下；關：放開，照 W.keyDownCVar）。
--   * 寵物對戰：g.petbattle = true 時受限環境的 SecureCmdOptionParse("[petbattle] …") 成立。
--
-- 1.4／1.5 對照的 bug 批（Review5_test）補的：
--   * 覆蓋法術：g.override[基礎] = 目前的覆蓋（C_Spell.GetOverrideSpell／C_SpellBook.FindBaseSpellByID 照它算；沒寫＝沒有覆蓋）
--   * 套裝：g.sets[名稱] = 編號（GetEquipmentSetID／GetEquipmentSetInfo；不在表裡＝被刪或改名）
--   * 坐騎日誌：g.mounts[坐騎編號] = { 名稱, 召喚法術, 圖示 }；SummonByID 記到 g.summoned
--   * 物品資料晚到：g.uncached[物品] = true 時 IsItemDataCachedByID 回 false、問不到是不是消耗品；
--     RequestLoadItemDataByID 記到 g.requested
--   * 背包載入：g.bagSlots（預設 16；0＝還沒載入）給 C_Container.GetContainerNumSlots
--   * 提示框照暴雪 TooltipDataHandler 的回傳：有資料 true；SetEquipmentSet 收到不是數字＝錯誤交給錯誤處理器
--     （記到 g.tipErrors）、回 nil；g.tipNoData[方法名] = true＝回 false 並把提示框藏起來（擁有者清掉）
--
-- 彈出列搬出設定檔（決策 J-1）之後補的：
--   * g.F：目前角色「在用的彈出列」的陣列視圖（讀＝Store.Active()；寫 g.F[i] = fly＝把 fly 登記進帳號清單（還沒有 id 的
--     編一個）並讓這個角色照這個順序用它們；g.F[i] = nil／table.remove(g.F, i)＝不再用。寫進去的 fly 帶著舊欄位 slot
--     的話搬到使用記錄）。給測試擺場景用，執行期程式不走這條。
--   * g.Use(fly) → 這個角色對它的使用記錄（host／slot／last）；g.Recent() → 最近拿掉的（每筆帶 fly）
--   * g.SetChar(guid, name, class)：Boot 之前換角色（同一份存檔的兩個角色，J 節的測試用）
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
    local g = { W = W, bar = {}, page = 1, keys = {}, timers = {}, tickers = {}, macros = {}, bag = {}, toys = {},
        now = 0, seq = 0, override = {}, sets = {}, mounts = {}, summoned = {}, uncached = {}, requested = {}, bagSlots = 16,
        tipErrors = 0, tipNoData = {}, tipCalls = {} }
    -- g.cursor ＝ W.cursor（同一個游標）
    setmetatable(g, {
        __index = function(_, k) if k == "cursor" then return W.cursor end end,
        __newindex = function(t, k, v) if k == "cursor" then W.cursor = v else rawset(t, k, v) end end,
    })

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
        After = function(d, fn)
            g.seq = g.seq + 1
            g.timers[#g.timers + 1] = { at = g.now + (tonumber(d) or 0), seq = g.seq, fn = fn }
        end,
        NewTicker = function(_, fn) local t = { fn = fn }; t.Cancel = function() t.dead = true end; g.tickers[#g.tickers + 1] = t; return t end,
    }
    env.GetTime = function() return g.now or 0 end
    -- 字型物件（決策 I-5）：記下 SetFont／CopyFontObject，GetFont 照記的回。快捷列那兩個照暴雪 FontStyles 的值；
    -- g.fonts[名字] 是 CreateFont 建的（插件自己的），g.SetFontObject 數 FontString 有沒有先拿到字型
    g.fonts = {}
    local function Font(name, path, size, flags)
        local f = { name = name, path = path, size = size, flags = flags, sx = 1, sy = -1, copies = 0, sets = 0 }
        function f:GetFont() return self.path, self.size, self.flags end
        function f:SetFont(p2, s2, fl) self.path, self.size, self.flags = p2, s2, fl; self.sets = self.sets + 1 end
        function f:GetShadowOffset() return self.sx, self.sy end
        function f:GetShadowColor() return 0, 0, 0, 1 end
        function f:GetTextColor() return 1, 1, 1, 1 end
        function f:CopyFontObject(src)
            self.path, self.size, self.flags = src:GetFont()
            self.sx, self.sy = src:GetShadowOffset()
            self.copies = self.copies + 1
            self.from = src.name
        end
        return f
    end
    g.Font = Font
    env.NumberFontNormal = Font("NumberFontNormal", "Fonts\\ARIALN.TTF", 14, "OUTLINE")
    env.NumberFontNormalSmallGray = Font("NumberFontNormalSmallGray", "Fonts\\ARIALN.TTF", 12, "OUTLINE")
    env.CreateFont = function(name)
        local f = Font(name)
        g.fonts[name] = f
        if name then env[name] = f end
        return f
    end
    -- 牆上時間（「最近拿掉的」記的時間）：跟著 g.now 走
    env.time = function() return 1700000000 + math.floor(g.now or 0) end
    env.RegisterStateDriver = function(frame, state, cond) frame.driver = { state, cond } end
    env.GetBindingKey = function(cmd) local k = g.keys[cmd]; if k then return table.unpack(k) end end
    env.GetBindingText = function(k) return k end
    env.GetActionInfo = function(slot) local a = g.bar[slot]; if a then return a[1], a[2], a[3] end end
    env.GetActionText = function(slot) local a = g.bar[slot]; return a and a.text or nil end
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
    local function BaseOf(id)
        for b, o in pairs(g.override) do if o == id then return b end end
        return id
    end
    env.C_Spell = {
        GetSpellTexture = function(id) return 1000 + id end,
        -- 游標：第四個值是目前的覆蓋、第五個是基礎（暴雪 GetCursorInfo 的 spell 形狀）
        PickupSpell = function(id) local b = BaseOf(id); g.cursor = { "spell", 1, "spell", g.override[b] or b, b } end,
        GetOverrideSpell = function(id) return g.override[id] or id end,
        GetSpellName = function(id) return "spell" .. id end,
    }
    env.C_SpellBook = { FindBaseSpellByID = function(id) return BaseOf(id) end }
    env.C_Item = {
        PickupItem = function(id) g.cursor = { "item", id } end,
        GetItemCount = function(id) return g.bag[id] end,
        IsItemDataCachedByID = function(id) return not g.uncached[id] end,
        RequestLoadItemDataByID = function(id) g.requested[id] = (g.requested[id] or 0) + 1 end,
        IsConsumableItem = function(id) if g.uncached[id] then return nil end return true end,
    }
    env.C_Container = {
        GetContainerNumSlots = function(bag) if bag == 0 then return g.bagSlots end return 0 end,
        GetContainerItemID = function() return nil end,
    }
    env.C_EquipmentSet = {
        GetEquipmentSetID = function(name) return g.sets[name] end,
        GetEquipmentSetInfo = function(id) for n, i in pairs(g.sets) do if i == id then return n, 5000 + id end end end,
    }
    env.C_MountJournal = {
        GetMountInfoByID = function(id) local m = g.mounts[id]; if m then return m[1], m[2], m[3] end end,
        SummonByID = function(id) g.summoned[#g.summoned + 1] = id end,
    }
    env.PlayerHasToy = function(id) return g.toys[id] == true end
    env.C_ToyBox = {
        IsToyUsable = function(id) return g.toys[id] == true end,
        PickupToyBoxItem = function(id) g.cursor = { "item", id }; g.pickedToy = id end,
    }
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
    -- 拿起那格的動作（游標本來要是空的：插件只在游標空著時叫，這裡不做「跟游標交換」；決策 M-5）
    env.PickupAction = function(slot)
        local old = g.bar[slot]
        g.bar[slot] = nil
        g.cursor = old and (old[1] == "spell" and { "spell", 1, "spell", old[2], old[2] } or { old[1], old[2] }) or nil
    end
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
    -- 照暴雪 TooltipDataHandler：有資料 true；沒資料 false 而且藏起來（擁有者清掉）；處理出錯交給錯誤處理器、回 nil
    local function Access(self, method, ok, line)
        g.tipCalls[#g.tipCalls + 1] = method
        if not ok then g.tipErrors = g.tipErrors + 1; return nil end
        if g.tipNoData[method] then self:Hide(); return false end
        self.lines = { line }
        return true
    end
    function tip:SetSpellByID(id, isPet, showSubtext, dontOverride)
        self.spellArgs = { id, isPet, showSubtext, dontOverride }
        return Access(self, "SetSpellByID", type(id) == "number", "spell:" .. tostring(id))
    end
    function tip:SetItemByID(id) return Access(self, "SetItemByID", type(id) == "number", "item:" .. tostring(id)) end
    function tip:SetEquipmentSet(id) return Access(self, "SetEquipmentSet", type(id) == "number", "set:" .. tostring(id)) end
    function tip:SetMountBySpellID(id) return Access(self, "SetMountBySpellID", type(id) == "number", "mount:" .. tostring(id)) end
    function tip:GetAnchorType() return "ANCHOR_RIGHT" end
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
    -- 修飾鍵：片段與插件側看同一份（g.mods）
    W.api.IsModifiedClick = function(what) return env.IsModifiedClick(what) end
    W.api.SecureCmdOptionParse = function(s)
        if g.petbattle and s:find("petbattle", 1, true) then return "1" end
        if g.possess and s:find("possessbar", 1, true) then return "1" end
    end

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
            if (down and W.keyDownCVar) or (not down and not W.keyDownCVar) then g.fired = (g.fired or 0) + 1 end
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

    -- 游標停在某處 dt 秒（預設 0.2）：先跑一次輪詢、推進時間、再跑一次（「+」格的停留時間）
    function g.Linger(dt)
        g.RunTickers()
        g.Advance(dt or 0.2)
        g.RunTickers()
    end

    -- 叫某個框某個 script 的掛勾（HookScript 疊起來的）與 SetScript 的本體
    function g.Hook(frame, script, ...)
        if frame.scripts and frame.scripts[script] then frame.scripts[script](frame, ...) end
        for _, fn in ipairs(frame.hooks and frame.hooks[script] or {}) do fn(frame, ...) end
    end

    -- 取出最早到期的一個（同時到期照登記順序）
    local function NextTimer(limit)
        local best, bi
        for i, t in ipairs(g.timers) do
            if (not limit or t.at <= limit) and (not best or t.at < best.at or (t.at == best.at and t.seq < best.seq)) then
                best, bi = t, i
            end
        end
        if bi then table.remove(g.timers, bi) end
        return best
    end

    -- 推進 dt 秒：只跑這段時間內到期的（跑的時候 GetTime 就是它的到期時間）
    function g.Advance(dt)
        local limit = g.now + (dt or 0)
        local n = 0
        while n < 500 do
            local t = NextTimer(limit)
            if not t then break end
            if t.at > g.now then g.now = t.at end
            t.fn()
            n = n + 1
        end
        g.now = limit
    end

    -- 一路推進到沒有排著的（照到期時間）
    function g.RunTimers()
        local n = 0
        while #g.timers > 0 and n < 500 do
            local t = NextTimer()
            if t.at > g.now then g.now = t.at end
            t.fn()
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

    -- 角色（UnitGUID／UnitName／UnitClass）：g.SetChar 在 Boot 之前改
    g.char = { guid = "Player-1-0000AAAA", name = "Mili", class = "MAGE" }
    function g.SetChar(guid, name, class) g.char = { guid = guid, name = name, class = class or "MAGE" } end

    local function Store() return g.ns.store end
    g.F = setmetatable({}, {
        __index = function(_, i) return g.ns.Store.Active()[i] end,
        __len = function() return #g.ns.Store.Active() end,
        __newindex = function(_, i, v)
            local st = Store()
            local cur, n = {}, #st.list
            for k, f in ipairs(st.list) do cur[k] = f end
            cur[i] = v
            local c = st:Char()
            local old = {}
            for _, u in ipairs(c.use) do old[u.id] = u end
            local use, seen = {}, {}
            for k = 1, math.max(n, i) do
                local f = cur[k]
                if f then
                    if not f.id or st.sv.flyouts[f.id] ~= f then st:New(f) end
                    if not seen[f.id] then
                        seen[f.id] = true
                        local u = old[f.id] or { id = f.id }
                        if f.slot then u.slot = f.slot; f.slot = nil end
                        use[#use + 1] = u
                    end
                end
            end
            c.use = use
            st:Rebuild()
        end,
    })
    function g.Use(fly) return Store():UseOf(fly) end
    function g.Recent()
        local out = {}
        for _, r in ipairs(Store():Recent()) do
            out[#out + 1] = { id = r.id, t = r.t, why = r.why, again = r.again, slot = r.slot, fly = Store():Get(r.id) }
        end
        return out
    end

    function g.Boot()
        local UI_ONLY = {
            ["Libs\\MiliUIWidgets\\Env.lua"] = true, ["Libs\\MiliUIWidgets\\Widgets.lua"] = true,
            ["Libs\\MiliUIWidgets\\ContextMenu.lua"] = true, ["Libs\\MiliUIWidgets\\Controls.lua"] = true,
            ["Libs\\MiliUIWidgets\\Window.lua"] = true, ["Libs\\MiliUIWidgets\\BlizzOptions.lua"] = true,
        }
        local files = {}
        for raw in io.lines(Env.ROOT .. "/MiliUI_Flyouts.toc") do
            local line = raw:gsub("%s*%[%w+ [^%]]*%]", "")   -- 語系檔後面的 [AllowLoadTextLocale …]；檔案自己有守衛，測試照載
            if line:match("%.lua$") and not line:match("^#") and not UI_ONLY[line] and not line:match("^Options\\") then
                files[#files + 1] = (line:gsub("\\", "/"))
            end
        end
        env.SlashCmdList = {}
        env.GetBuildInfo = function() return "12.1.7", "70000", "Dec 1 2026", 120107 end
        env.UnitGUID = function() return g.char.guid end
        env.UnitName = function() return g.char.name end
        env.UnitClass = function() return "Mage", g.char.class, 8 end
        g.ns = Env.Load(env, files)
        g.Fire("PLAYER_LOGIN")
        g.root = W.frames.MiliUIFlyoutsRoot
        return g.ns
    end

    return g
end

return G
