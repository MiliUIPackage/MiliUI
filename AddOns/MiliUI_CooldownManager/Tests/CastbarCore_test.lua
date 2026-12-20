------------------------------------------------------------
-- 施法條共用核心（Modules/CastbarCore.lua）的離線測試（不進 TOC）
--
--   lua  AddOns/MiliUI_CooldownManager/Tests/CastbarCore_test.lua
--
-- 覆蓋：
--   1. 純函式：Width／SampleSize、StateColor（明文與秘密布林、曲線串接被擋時放掉斷法就緒色、兩條各一份保險）、
--      ReadCast（施法／引導／蓄力旗標只認明文 true／沒在唱）、ReadTiming（秘密與明文、施法與引導）、DurationTotal（秘密總長不落地）、
--      Elapsed、CastGone、FadeStep
--   2. 兩條施法條的實際流程（Init → 明文開唱 → 每幀 → 推條 → 唱完淡出 → 收條；秘密模式開唱 → 10Hz 計時 → 收條；
--      引導推條；被打斷；設定套用；設定頁樣本）各跑一輪，並確認核心裡兩支都會叫的函式**兩支各被叫到至少一次**
--      ——核心改壞了兩條一起壞，這支會在兩條上各報一次
-- 假的框照 CastbarSample_test.lua：大寫開頭的鍵一律當方法（SetX 記下參數、GetX 讀回來、CreateX 回另一個假物件）。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end
local unpack = table.unpack or unpack

------------------------------------------------------------
-- 假物件
------------------------------------------------------------
local Mock
local frames = {}            -- 所有 CreateFrame 建出來的框（找事件框、畫面上那條用）
local function Method(k)
    if k == "SetScript" then
        return function(self, name, fn) self._scripts[name] = fn end
    elseif k == "GetScript" then
        return function(self, name) return self._scripts[name] end
    elseif k == "GetStatusBarTexture" then
        return function(self)
            self._fill = self._fill or Mock("FillTex")
            return self._fill
        end
    elseif k:match("^Create") then
        return function() return Mock(k) end
    elseif k == "SetSize" then
        return function(self, w, h) self._w, self._h = w, h end
    elseif k == "GetFrameLevel" then
        return function() return 1 end
    elseif k == "Show" then
        return function(self) self._shown = true end
    elseif k == "Hide" then
        return function(self) self._shown = false end
    elseif k == "SetShown" then
        return function(self, v) self._shown = v and true or false end
    elseif k == "IsShown" or k == "IsVisible" then
        return function(self) return self._shown ~= false end
    elseif k == "IsPlaying" then
        return function(self) return self._playing or false end
    elseif k == "Play" or k == "Restart" then
        return function(self) self._playing = true end
    elseif k == "Stop" then
        return function(self) self._playing = false; self._paused = nil end
    elseif k == "Pause" then
        return function(self) self._playing = false; self._paused = true end
    elseif k == "SetAlphaFromBoolean" then
        return function(self, flag, a, b) self._set.SetAlpha = { flag and a or b } end
    elseif k == "GetTotalDuration" then
        return function(self) return self._total end
    elseif k == "IsEventRegistered" then
        return function() return false end
    elseif k:match("^Set") or k:match("^Clear") or k:match("^Enable") or k:match("^Register") or k:match("^Unregister") or k == "HookScript" then
        return function(self, ...) self._set[k] = { ... } end
    elseif k:match("^Get") then
        return function(self)
            local v = self._set["S" .. k:sub(2)]
            if v then return unpack(v) end
            return nil
        end
    end
    return function() end
end
Mock = function(kind, parent)
    return setmetatable({ _kind = kind, _parent = parent, _set = {}, _scripts = {} }, { __index = function(t, k)
        if type(k) == "string" and k:match("^%u") then
            local fn = Method(k)
            rawset(t, k, fn)
            return fn
        end
        return nil
    end })
end
local function Arg(obj, method, i) return obj._set[method] and obj._set[method][i or 1] end

------------------------------------------------------------
-- 秘密值：一個帶標記的表（IsSecret 認得它）。v ＝ 底下的值（曲線用）
------------------------------------------------------------
local SecretMT = { __concat = function(a, b)       -- 秘密字串可以串接（結果還是秘密）
    local function v(x) return type(x) == "table" and "<s>" or tostring(x) end
    return v(a) .. v(b)
end }
local function Secret(v) return setmetatable({ v = v }, SecretMT) end
local function IsSecret(v) return getmetatable(v) == SecretMT end

------------------------------------------------------------
-- 環境
------------------------------------------------------------
local now = 100
local cast, chan              -- UnitCastingInfo／UnitChannelInfo 的回傳（陣列；nil ＝ 沒在唱）
local secrets = false
local durObj                  -- Unit*Duration 回的 duration 物件
local tickers, timers = {}, {}
local evalBlock               -- 設了就讓曲線對這個條件、且底色已經是秘密數字時拋錯（模擬串接被擋）

local env = setmetatable({}, { __index = _G })
env._G = env
env.GetTime = function() return now end
env.CreateFrame = function(kind, _, parent)
    local m = Mock(kind, parent)
    frames[#frames + 1] = m
    return m
end
env.C_Timer = {
    After = function(_, fn) timers[#timers + 1] = fn end,
    NewTicker = function(_, fn)
        local tk = { fn = fn }
        function tk:Cancel() self.cancelled = true end
        tickers[#tickers + 1] = tk
        return tk
    end,
}
local function Ret(t) if t then return unpack(t, 1, 10) end end
env.UnitCastingInfo = function() return Ret(cast) end
env.UnitChannelInfo = function() return Ret(chan) end
env.UnitCastingDuration = function() return durObj end
env.UnitChannelDuration = function() return durObj end
env.UnitEmpoweredChannelDuration = function() return durObj end
env.C_Secrets = { HasSecretRestrictions = function() return secrets end }
env.C_CurveUtil = { EvaluateColorValueFromBoolean = function(c, a, b)
    if evalBlock and rawequal(c, evalBlock) and IsSecret(b) then error("blocked") end
    local v = c
    if IsSecret(c) then v = c.v end
    return Secret(v and a or b)
end }
env.Enum = { StatusBarTimerDirection = { RemainingTime = "Remaining", ElapsedTime = "Elapsed" } }
env.GetUnitEmpowerStageDuration = function() return 500 end
env.GetUnitEmpowerHoldAtMaxTime = function() return 1000 end
env.IsPlayerSpell = function() return false end
env.UnitHasVehicleUI = function() return false end
env.GetNetStats = function() return 0, 0, 40, 60 end
env.InCombatLockdown = function() return false end
env.hooksecurefunc = function() end
env.UnitName = function(u) return "名-" .. tostring(u) end
env.UnitClassBase = function() return "MAGE" end
env.UnitExists = function(u) return u == "focus" end
env.UnitIsDeadOrGhost = function() return false end
env.UnitCanAttack = function() return true end
env.C_ClassColor = { GetClassColor = function() return { GetRGB = function() return 0.1, 0.2, 0.3 end } end }
env.C_Spell = {
    GetSpellName = function(id) return "spell" .. id end,
    GetSpellTexture = function(id) return "tex" .. id end,
}
env.C_Texture = { GetAtlasInfo = function() return {} end }

local cfgs = {
    castbar = { enabled = true, texture = "Anim", height = 20, width = 0,
        colors = { cast = { r = 0.1, g = 0.2, b = 0.3 } } },
    focuscast = { enabled = true, texture = "Anim", height = 18, width = 250,
        colors = { cd = { r = 0, g = 1, b = 0 }, interrupted = { r = 0.5, g = 0.5, b = 0.5 } } },
}
local FX = { Anim = { { kind = "scroll", tex = "a", period = 3 },
                      { kind = "flip", tex = "b", cols = 2, rows = 2, frames = 4, time = 1, pause = 0.5 } } }
local panels = {}
local ns = {
    L = setmetatable({}, { __index = function(_, k) return k end }),
    IsSecret = IsSecret,
    playerClass = "MAGE",
    DB = { ConfigTable = function(k) return cfgs[k] end },
    P = { Scale = function(v) return v end, Pixel = function(v) return v end },
    Setting = function() return nil end,
    FillReversed = function(cfg) return cfg.fillDirection == "rtl" end,
    Bars = {
        AutoWidth = function(k) return k == "castbar" and 222 or 0 end,
        SetPanelSize = function(k, w, h) panels[k] = { w, h } end,
        RegisterPanel = function(k, spec) panels[k .. ".min"] = { spec.minSize() }; return Mock("Container") end,
        Request = function() end,
        ApplyStructure = function(k) panels[k .. ".structure"] = (panels[k .. ".structure"] or 0) + 1 end,
    },
    Style = { Accent = function() return 0.4, 0.5, 0.6 end },
    Shape = { ShadowOf = function() return 3, 0.5 end, EdgeShadow = function() end },
    Interrupt = { IsReady = function() return false, true end, SpellID = function() return 2139 end },
    Events = { Register = function() end, Unregister = function() end },
    RegisterCallback = function() end,
    Fire = function() end,
    Defer = function(fn, ...) fn(...) end,
    ReportError = function(e) check("處理器不該報錯", false, e) end,
    Guard = function(fn) return fn end,
    Write = function(bf, fn) fn(bf) end,
    Visibility = { Apply = function() end, Current = function() return 1 end },
    Media = {
        SetFont = function() end,
        Texture = function(t) return "tex-" .. tostring(t) end,
        BorderInset = function() return 1 end,
        ThemeOutline = function() return "OUTLINE" end,
        ElementFont = function() return "font" end,
        IsFx = function(t) return FX[t] ~= nil end,
        FxLayers = function(t) return FX[t] end,
    },
    MiliUIGlow = setmetatable({}, { __index = function() return function() return true end end }),
}

local function Load(rel)
    local path = here .. "/../" .. rel
    local chunk, err
    if setfenv then
        chunk, err = loadfile(path)
        if chunk then setfenv(chunk, env) end
    else
        chunk, err = loadfile(path, "t", env)
    end
    assert(chunk, err)
    chunk("MiliUI_CooldownManager", ns)
end

Load("Modules/CastbarCore.lua")
local Core = ns.CastbarCore

------------------------------------------------------------
-- 1. 純函式
------------------------------------------------------------
do
    eq("Width：設了就用", Core.Width({ width = 180 }, "castbar"), 180)
    eq("Width：沒設跟自動寬", Core.Width({ width = 0 }, "castbar"), 222)
    eq("Width：自動寬也沒有 ⇒ 200", Core.Width({}, "focuscast"), 200)
    eq("Width：自動寬比最小寬度窄 ⇒ 最小寬度", Core.Width({ width = 0, minWidth = 300 }, "castbar"), 300)
    eq("Width：自動寬比最小寬度寬 ⇒ 自動寬", Core.Width({ width = 0, minWidth = 100 }, "castbar"), 222)
    eq("Width：自己設了寬 ⇒ 不看最小寬度", Core.Width({ width = 180, minWidth = 300 }, "castbar"), 180)
    local w, h = Core.MinSize(nil, "castbar")
    check("MinSize：沒有設定表 ⇒ 自動寬、高 20", w == 222 and h == 20, w .. "x" .. h)
    w, h = Core.SampleSize({ width = 500, height = 40 }, "castbar", 300, 24)
    check("SampleSize：寬縮到可用、高夾上限", w == 300 and h == 24, w .. "x" .. h)
    w, h = Core.SampleSize({ width = 50, height = 2 }, "castbar", 300, 24)
    check("SampleSize：寬至少 80、高至少 6", w == 80 and h == 6, w .. "x" .. h)

    -- StateColor：明文
    local chain = { ok = true }
    local r, g, b = Core.StateColor(chain, 0.1, 0.2, 0.3, true, true, nil, 0.1, 0.2, 0.3, nil, nil)
    check("StateColor：明文就緒、沒設色、預設傳底色 ⇒ 不染", r == 0.1 and g == 0.2 and b == 0.3)
    r, g, b = Core.StateColor(chain, 0.1, 0.2, 0.3, true, true, nil, 1, 0.741, 0, nil, nil)
    check("StateColor：明文就緒、沒設色、預設傳黃 ⇒ 黃", r == 1 and g == 0.741 and b == 0)
    r, g, b = Core.StateColor(chain, 0.1, 0.2, 0.3, true, nil, { r = 1, g = 0, b = 0 }, 0, 0, 0, nil, nil)
    check("StateColor：沒有斷法（has ＝ nil）⇒ 斷法就緒整段跳過", r == 0.1)
    r, g, b = Core.StateColor(chain, 0.1, 0.2, 0.3, true, true, { r = 1, g = 0, b = 0 }, 0, 0, 0, true, nil)
    check("StateColor：明文不可打斷蓋過就緒 ⇒ 灰", r == 0.529 and g == 0.529 and b == 0.529)
    r = Core.StateColor(chain, 0.1, 0.2, 0.3, false, true, { r = 1, g = 0, b = 0 }, 0, 0, 0, false, { r = 0, g = 0, b = 1 })
    eq("StateColor：都不是 ⇒ 底色", r, 0.1)
    -- 秘密布林：只餵曲線，回的是秘密數字
    r, g, b = Core.StateColor(chain, 0.1, 0.2, 0.3, Secret(true), true, { r = 1, g = 0, b = 0 }, 0, 0, 0, Secret(false), { r = 0, g = 0, b = 1 })
    check("StateColor：秘密就緒＋秘密可打斷 ⇒ 秘密數字、照曲線是就緒色", IsSecret(r) and IsSecret(r.v) and r.v.v == 1)
    -- 串接被擋：放掉斷法就緒色、保住不可打斷色，而且之後不再問斷法就緒
    local ni = Secret(true)
    evalBlock = ni
    r = Core.StateColor(chain, 0.1, 0.2, 0.3, Secret(true), true, { r = 1, g = 0, b = 0 }, 0, 0, 0, ni, { r = 0, g = 0, b = 1 })
    check("StateColor：串接被擋 ⇒ 保險燒斷", chain.ok == false)
    check("StateColor：串接被擋 ⇒ 不可打斷色直接蓋在底色上", IsSecret(r) and r.v == 0)
    evalBlock = nil
    r = Core.StateColor(chain, 0.1, 0.2, 0.3, true, true, { r = 1, g = 0, b = 0 }, 0, 0, 0, nil, nil)
    eq("StateColor：保險燒斷之後斷法就緒不再染", r, 0.1)
    local other = { ok = true }
    r = Core.StateColor(other, 0.1, 0.2, 0.3, true, true, { r = 1, g = 0, b = 0 }, 0, 0, 0, nil, nil)
    eq("StateColor：保險一條一份（另一條照染）", r, 1)

    -- ReadCast
    cast, chan = { "火球術", nil, "t1", 1000, 3000, false, "g1", false, 133 }, nil
    local name, tex, notInt, s4, s5, sid, isChannel, isEmp, castID, stages = Core.ReadCast("player")
    check("ReadCast：施法", name == "火球術" and tex == "t1" and notInt == false and s4 == 1000 and s5 == 3000
        and sid == 133 and isChannel == false and isEmp == false and castID == "g1" and stages == nil)
    cast, chan = nil, { "暴風雪", nil, "t2", 1000, 4000, false, true, 10, false, 0 }
    name, tex, notInt, s4, s5, sid, isChannel, isEmp, castID = Core.ReadCast("player")
    check("ReadCast：引導", name == "暴風雪" and notInt == true and sid == 10 and isChannel == true and isEmp == false and castID == nil)
    chan = { "火焰之息", nil, "t3", 1000, 4000, false, false, 11, Secret(true), 3 }
    local _
    name, _, _, _, _, _, isChannel, isEmp, _, stages = Core.ReadCast("player")
    check("ReadCast：蓄力旗標是秘密 ⇒ 當一般引導", isChannel == true and isEmp == false and stages == 3)
    chan[9] = true
    isEmp = select(8, Core.ReadCast("player"))
    eq("ReadCast：明文蓄力", isEmp, true)
    chan = nil
    eq("ReadCast：沒在唱 ⇒ nil", Core.ReadCast("player"), nil)

    -- ReadTiming
    durObj = Mock("Duration")
    cast = { "火球術", nil, "t1", 1000, 5000 }
    local found, a, bb, dur, ch, emp = Core.ReadTiming("player", true)
    check("ReadTiming：秘密施法 ⇒ 新的起訖＋duration 物件", found and a == 1000 and bb == 5000 and dur == durObj and ch == false and emp == false)
    found, a, bb, dur = Core.ReadTiming("player", false)
    check("ReadTiming：明文施法 ⇒ 只有起訖", found and a == 1000 and bb == 5000 and dur == nil)
    cast, chan = nil, { "暴風雪", nil, "t2", 2000, 6000, false, false, 10, true }
    found, a, bb, dur, ch, emp = Core.ReadTiming("player", true)
    check("ReadTiming：秘密蓄力引導", found and a == 2000 and dur == durObj and ch == true and emp == true)
    chan = nil
    eq("ReadTiming：沒在唱 ⇒ false", (Core.ReadTiming("player", true)), false)

    -- DurationTotal、Elapsed、CastGone、FadeStep
    local d = Mock("Duration"); d._total = 2.5
    eq("DurationTotal：總長讀不到 ⇒ 問 duration", Core.DurationTotal(d, 0), 2.5)
    eq("DurationTotal：已經有總長 ⇒ 不問", Core.DurationTotal(d, 1), 1)
    d._total = Secret(2.5)
    eq("DurationTotal：秘密總長不落地", Core.DurationTotal(d, 0), 0)
    eq("Elapsed：明文時間軸", Core.Elapsed({ tStart = 90 }, 100), 10)
    eq("Elapsed：照自己開唱的時刻", Core.Elapsed({ localStart = 97 }, 100), 3)
    eq("CastGone：知道總長、還沒超過", Core.CastGone({ total = 2 }, "player", 2.2), false)
    eq("CastGone：知道總長、超過 0.3 秒", Core.CastGone({ total = 2 }, "player", 2.31), true)
    cast = { "x" }
    eq("CastGone：不知道總長、還在唱", Core.CastGone({ total = 0 }, "player", 99), false)
    cast = nil
    eq("CastGone：不知道總長、不唱了", Core.CastGone({ total = 0 }, "player", 99), true)
    local fr, hid = Mock("Frame"), 0
    now = 100.15
    Core.FadeStep(fr, { fadeStart = 100 }, function() hid = hid + 1 end)
    check("FadeStep：淡出一半", math.abs(Arg(fr, "SetAlpha") - 0.5) < 1e-9 and hid == 0)
    now = 100.4
    Core.FadeStep(fr, { fadeStart = 100 }, function() hid = hid + 1 end)
    eq("FadeStep：到時間收條", hid, 1)
    now = 100
end

------------------------------------------------------------
-- 2. 兩條施法條的實際流程：核心函式包一層計數（誰叫的記在 who），再載入兩支
------------------------------------------------------------
local who
local calls = { cb = {}, fc = {} }
local function Wrap(tbl, prefix)
    for k, v in pairs(tbl) do
        if type(v) == "function" then
            tbl[k] = function(...)
                if who then calls[who][prefix .. k] = (calls[who][prefix .. k] or 0) + 1 end
                return v(...)
            end
        end
    end
end
Wrap(Core, "")
Wrap(Core.Fx, "Fx.")
Load("Modules/Castbar.lua")
Load("Modules/FocusCastbar.lua")
local CB, FC = ns.Castbar, ns.FocusCastbar

-- 公開介面照舊指向核心（設定頁、別的模組用的那幾個）
check("ns.Castbar 的純函式照舊在", CB.FormatTime == Core.FormatTime and CB.Truncate == Core.Truncate and CB.Fx == Core.Fx
    and CB.FxHost == Core.FxHost and CB.SetFillTexture == Core.SetFillTexture and CB.PaintFill == Core.PaintFill
    and CB.IsFx == Core.IsFx and CB.TimerDir == Core.TimerDir and CB.SecretsActive == Core.SecretsActive
    and CB.BLIZZARD_TEXTURE == "blizzard" and CB.FillTexture == Core.FillTexture)

local function EventFrame(from)
    for i = from, #frames do
        if frames[i]._scripts.OnEvent then return frames[i] end
    end
end
local function Bar(from)
    for i = from, #frames do
        local p = frames[i]._parent
        if p and p._kind == "Container" then return frames[i] end
    end
end
local function RunTickers()
    for _, tk in ipairs(tickers) do if not tk.cancelled then tk.fn() end end
end
local function RunTimers()
    local t = timers; timers = {}
    for _, fn in ipairs(t) do fn() end
end

-- 一條施法條跑一輪。M ＝ 模組、unit ＝ 事件的單位、S ＝ 模組的狀態表
local function Drive(tag, M, key, unit)
    who = tag
    local from = #frames + 1
    M.Init()
    local ev, f = EventFrame(from), Bar(from)
    local S = M.state
    local function Fire(event, ...) ev._scripts.OnEvent(ev, event, ...) end
    check(tag .. "：面板最小尺寸", panels[key .. ".min"] ~= nil and panels[key .. ".min"][2] == cfgs[key].height)
    check(tag .. "：版面告訴面板尺寸", panels[key] ~= nil and panels[key][2] == cfgs[key].height)
    check(tag .. "：動畫材質 ⇒ 效果層兩層", #f.fxActive == 2)

    -- 明文開唱 → 每幀 → 推條 → 唱完淡出 → 收條
    secrets = false
    now = 100
    cast, chan = { "火球術", nil, "t1", 100000, 102000, false, "g1", false, 133 }, nil
    Fire("UNIT_SPELLCAST_START", unit, "g1", 133)
    check(tag .. "：明文開唱 ⇒ 顯示、施法中", f._shown == true and S.castState == 1 and S.total == 2)
    now = 101
    f._scripts.OnUpdate(f, 0.06)
    eq(tag .. "：每幀照明文時間軸填", Arg(f.bar, "SetValue"), 0.5)
    cast[5] = 103000
    Fire("UNIT_SPELLCAST_DELAYED", unit)
    eq(tag .. "：推條 ⇒ 總長跟著變", S.total, 3)
    Fire("UNIT_SPELLCAST_STOP", unit)
    eq(tag .. "：唱完 ⇒ 淡出", S.castState, 3)
    now = now + 0.15
    f._scripts.OnUpdate(f, 0.15)
    check(tag .. "：淡出中 alpha 往下", math.abs(Arg(f, "SetAlpha") - 0.5) < 1e-9)
    now = now + 0.2
    f._scripts.OnUpdate(f, 0.2)
    check(tag .. "：淡完 ⇒ 收條", S.castState == nil and f._shown == false)
    cast = nil

    -- 明文模式的填充方向：一般引導往空退、蓄力（也是引導）往滿填——兩條、兩種模式都是這條規則
    for _, c in ipairs({ { "引導", false, "UNIT_SPELLCAST_CHANNEL_START", 1 }, { "蓄力", true, "UNIT_SPELLCAST_EMPOWER_START", 0 } }) do
        now = 300
        chan = { "測試法術", nil, "t3", 300000, 302000, false, false, 357208, c[2], c[2] and 3 or nil }
        Fire(c[3], unit, nil, 357208)
        eq(tag .. "：明文" .. c[1] .. "開唱的起始值", Arg(f.bar, "SetValue"), c[4])
        now = 300.5
        f._scripts.OnUpdate(f, 0.06)
        local v1 = Arg(f.bar, "SetValue")
        now = 301
        f._scripts.OnUpdate(f, 0.06)
        local v2 = Arg(f.bar, "SetValue")
        if c[2] then
            check(tag .. "：明文蓄力往滿填", v1 > 0 and v2 > v1 and v2 < 1)
            -- 滿階後的保持時間（這裡 1 秒）算進總長：2 秒蓄滿之後條還在，推條重讀時也照加
            eq(tag .. "：明文蓄力的總長含保持時間", S.total, 3)
            now = 302.5
            f._scripts.OnUpdate(f, 0.06)
            check(tag .. "：蓄滿後按住 ⇒ 條還在", S.castState == 2 and f._shown == true)
            chan[5] = 303000
            Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", unit)
            eq(tag .. "：蓄力推條 ⇒ 總長仍含保持時間", S.total, 4)
            -- 分階的線：三階各 0.5 秒 ⇒ 三條都落在條內，兩支施法條都畫（專注條的分身也畫好）
            local shown = 0
            for _, t in ipairs(f.markPool or {}) do if t._shown then shown = shown + 1 end end
            eq(tag .. "：明文蓄力 ⇒ 三條分階線", shown, 3)
            if f.twin then
                local tw = 0
                for _, t in ipairs(f.twin.markPool or {}) do if t._shown then tw = tw + 1 end end
                eq(tag .. "：分身也畫好分階線", tw, 3)
            end
        else
            check(tag .. "：明文引導往空退", v1 < 1 and v2 < v1 and v2 > 0)
        end
        chan = nil
        Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit)
        now = now + 1
        f._scripts.OnUpdate(f, 1)
        local left = 0
        for _, t in ipairs(f.markPool or {}) do if t._shown then left = left + 1 end end
        eq(tag .. "：" .. c[1] .. "收條 ⇒ 條上沒有線", left, 0)
    end

    -- 秘密模式：總長從 duration 物件來、10Hz 計時、超過總長收條
    secrets = true
    durObj = Mock("Duration"); durObj._total = 2
    cast = { Secret("暗影箭"), nil, "t2", Secret(1), Secret(2), false, "g2", Secret(false), Secret(686) }
    now = 200
    Fire("UNIT_SPELLCAST_START", unit, "g2", 686)
    check(tag .. "：秘密開唱 ⇒ 秘密模式、總長從 duration 物件", S.castSecret == true and S.total == 2)
    eq(tag .. "：秘密開唱 ⇒ 計時交給引擎", Arg(f.bar, "SetTimerDuration"), durObj)
    eq(tag .. "：一般施法照已唱方向", Arg(f.bar, "SetTimerDuration", 3), "Elapsed")
    now = 201
    RunTickers()
    eq(tag .. "：10Hz 計時 ⇒ 還在唱", S.castState, 1)
    now = 202.4
    RunTickers()
    check(tag .. "：超過總長 0.3 秒 ⇒ 收條（STOP 漏掉也收）", S.castState == nil)
    -- 總長讀不到：靠「這個單位不唱了」收條
    durObj = Mock("Duration")
    Fire("UNIT_SPELLCAST_START", unit, "g2", 686)
    eq(tag .. "：總長讀不到", S.total, 0)
    RunTickers()
    eq(tag .. "：還在唱 ⇒ 不收", S.castState, 1)
    cast = nil
    RunTickers()
    eq(tag .. "：不唱了 ⇒ 收條", S.castState, nil)

    -- 秘密模式的引導推條：重新拿 duration 物件、方向照引導
    chan = { Secret("暴風雪"), nil, "t3", Secret(1), Secret(2), false, Secret(false), Secret(10), false, 0 }
    durObj = Mock("Duration"); durObj._total = 3
    Fire("UNIT_SPELLCAST_CHANNEL_START", unit)
    local d2 = Mock("Duration")
    durObj = d2
    Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", unit)
    check(tag .. "：引導推條 ⇒ 新的 duration、剩餘方向", Arg(f.bar, "SetTimerDuration") == d2 and Arg(f.bar, "SetTimerDuration", 3) == "Remaining")
    -- 被打斷：凍結效果層、停留後淡出
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit, nil, nil, "kicker")
    eq(tag .. "：被打斷 ⇒ 停留", S.castState, 4)
    check(tag .. "：被打斷 ⇒ 效果層凍結", f.fxActive[1].group._paused == true)
    RunTimers()
    eq(tag .. "：停留完 ⇒ 淡出", S.castState, 3)
    now = now + 1
    f._scripts.OnUpdate(f, 1)
    eq(tag .. "：淡完 ⇒ 收條", S.castState, nil)
    chan = nil
    secrets = false

    -- 同一幀連發好幾組引導開始／結束（伐許尼克一招八組，2026-12-11）：下一幀只照最後一次開唱畫一次、震一次。
    -- 逐則處理的話是八次整條重畫＋八次震動，實機一幀凍住一秒多
    if M.BatchStart then
        local realDefer, queue = ns.Defer, {}
        ns.Defer = function(fn, ...) queue[#queue + 1] = { fn = fn, n = select("#", ...), ... } end
        local function Flush()
            local list = queue
            queue = {}
            for _, job in ipairs(list) do job.fn(unpack(job, 1, job.n)) end
        end
        cfgs[key].shakeMode = "kick"
        local g = f.twin
        local plays, rawPlay = 0, g.shake.Play
        g.shake.Play = function(self) plays = plays + 1; rawPlay(self) end
        now = now + 10
        chan = { "瘟疫泡沫", nil, "t4", now * 1000, (now + 3) * 1000, false, false, 10, false, 0 }
        local reads = calls[tag].ReadCast or 0
        for i = 1, 8 do
            Fire("UNIT_SPELLCAST_CHANNEL_START", unit)
            if i < 8 then Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit) end
        end
        eq(tag .. "：連發 ⇒ 十五則事件只排一件延後工作", #queue, 1)
        eq(tag .. "：連發 ⇒ 事件當下不畫", (calls[tag].ReadCast or 0) - reads, 0)
        Flush()
        eq(tag .. "：連發八次開唱 ⇒ 只畫一次", (calls[tag].ReadCast or 0) - reads, 1)
        eq(tag .. "：連發八次開唱 ⇒ 只震一次", plays, 1)
        check(tag .. "：連發 ⇒ 畫的是最後那次（引導中、分身在震）", S.castState == 2 and f.twinOn == true and g.shake._playing == true)
        -- 下一幀又是新的一批：照常處理（不是「排過一次就不再排」）
        Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit)
        eq(tag .. "：下一批照常排", #queue, 1)
        Flush()
        check(tag .. "：引導結束 ⇒ 淡出、分身收掉", S.castState == 3 and f.twinOn == false and g.shake._playing == false)
        -- 同一批裡開唱在前、結束在後：開唱照畫（讀到的是當下狀態），結束照收
        now = now + 10
        f._scripts.OnUpdate(f, 10)
        eq(tag .. "：淡完 ⇒ 收條", S.castState, nil)
        chan = { "瘟疫泡沫", nil, "t4", now * 1000, (now + 3) * 1000, false, false, 10, false, 0 }
        reads = calls[tag].ReadCast or 0
        Fire("UNIT_SPELLCAST_CHANNEL_START", unit)
        Fire("UNIT_SPELLCAST_CHANNEL_STOP", unit)
        Flush()
        check(tag .. "：同一批開唱後結束 ⇒ 畫一次、接著淡出", (calls[tag].ReadCast or 0) - reads == 1 and S.castState == 3)
        now = now + 10
        f._scripts.OnUpdate(f, 10)
        g.shake.Play = rawPlay
        chan = nil
        cfgs[key].shakeMode = nil
        ns.Defer = realDefer
        RunTimers()                    -- 震動的計時器收乾淨（都已作廢）
    end

    -- 設定套用、設定頁樣本
    cfgs[key].texture = "Flat"
    M.Apply()
    eq(tag .. "：套用 ⇒ 結構重排", panels[key .. ".structure"] ~= nil, true)
    eq(tag .. "：換成一般材質 ⇒ 效果層收掉", #f.fxActive, 0)
    local s = M.CreateSample(Mock("parent"))
    s:Refresh(150)
    check(tag .. "：樣本寬縮到可用寬", s._w == 150)
    who = nil
end

Drive("cb", CB, "castbar", "player")
Drive("fc", FC, "focuscast", "focus")

-- 兩支都會叫到的核心函式：兩支各被叫到至少一次
local BOTH = {
    "NoSnap", "Plain", "SecretsActive", "TimerDir", "FormatTime", "Truncate", "PaintFill", "IsFx", "FxHost",
    "Fx.Play", "Fx.Stop", "Fx.Pause", "Fx.Tint",
    "Width", "MinSize", "PanelSize", "SampleSize", "ApplyPanel",
    "BuildBody", "NewSpark", "NewTextFrame", "NewText",
    "IconBox", "LayoutIcon", "LayoutBody", "LayoutLevels", "EdgeShadows", "LayoutFonts", "LayoutTextAnchors", "LayoutSpark", "LayoutFx",
    "Colors", "C", "StateColor",
    "ReadCast", "CastDuration", "DurationTotal", "ReadTiming", "Elapsed", "CastGone", "FadeStep",
}
for _, name in ipairs(BOTH) do
    check("核心 " .. name .. "：玩家施法條走到", (calls.cb[name] or 0) > 0)
    check("核心 " .. name .. "：專注目標施法條走到", (calls.fc[name] or 0) > 0)
end
-- 只有玩家施法條用的：讓位（FlowAlpha）、法術名查表（PlainStr）
check("核心 Fx.Alpha：玩家施法條走到（效果層讓位）", (calls.cb["Fx.Alpha"] or 0) > 0)
check("核心 PlainStr：玩家施法條走到（刻度查表）", (calls.cb["PlainStr"] or 0) > 0)
-- 每一個核心函式都有人叫（內部的 FxSetup 之類由 LayoutFx 帶到，上面已經驗過效果層兩層）
for k, v in pairs(Core) do
    if type(v) == "function" and not (k == "FillTexture" or k == "SetFillTexture") then
        check("核心 " .. k .. "：有人叫", ((calls.cb[k] or 0) + (calls.fc[k] or 0)) > 0)
    end
end

print(("CastbarCore_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
