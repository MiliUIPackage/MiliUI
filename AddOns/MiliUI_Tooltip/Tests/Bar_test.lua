------------------------------------------------------------
-- Core/Bar.lua（單位提示底下的血條）的離線測試（不進 TOC）
--
--   lua AddOns/MiliUI_Tooltip/Tests/Bar_test.lua
--
-- 覆蓋（2026-12-18）：血條離框一截、在框外，提示被夾到螢幕邊時會出畫面 ⇒ 凸出量交給原生的夾邊範圍一起蓋。
-- Bar.Overhang：顯示時回「條自己, 0, 0, 上, 下」（離框 gap＋條高＋外緣黑框），放上方時算上緣、沒顯示回 nil；
-- 條的顯示或位置變了的那一刻請原生重算（Panel.Native.UpdateClamp），輪詢重跑而沒變的時候不叫。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local H = dofile(here .. "/helpers.lua")
H.here = here
local check, eq = H.check, H.eq

local function Setup(position)
    local u = { engineBar = true }
    local env = H.Env({
        UnitClass = function() return "Mage", "MAGE" end,
        UnitHealth = function() return 50 end,
        UnitHealthMax = function() return 100 end,
        UnitHealthPercent = function() return 50 end,
        AbbreviateNumbers = function(n) return tostring(n) end,
        InCombatLockdown = function() return u.combat end,
        GetPhysicalScreenSize = function() return 1920, 1080 end,
    })
    local createFrame = env.CreateFrame
    env.CreateFrame = function(kind, name, parent)
        local f = createFrame(kind, name, parent)
        if kind == "StatusBar" then
            f.SetMinMaxValues = function() end
            f.SetValue = function(self, v) self.value = v end
            f.SetStatusBarTexture = function(self, t) self.statusTex = t end
            f.GetStatusBarTexture = function(self) return self.statusTex end
        end
        return f
    end
    env.GameTooltip = H.Tip(env, "GameTooltip", { { left = "Bob" } })
    local engineBar = H.Region("Frame", env.GameTooltip)
    engineBar.IsShown = function() return u.engineBar end
    env.GameTooltip.StatusBar = engineBar
    local skin = H.Region("Frame", env.GameTooltip)
    skin.shown = true
    local state = { skin = skin }
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        db = { statusbar = { enable = true, height = 4, position = position or "bottom", textFormat = "none",
            color = "auto", fontSize = 10 } },
        Media = { NoSnap = function(t) return t end, WHITE8X8 = "white", BarTexture = function() return "bar" end,
            Font = function() return "default.ttf" end,
            PaintBar = function(tex, r, g, b) if tex then tex.color = { r, g, b } end end },
        Skin = {
            Get = function(tip) if tip == env.GameTooltip then return state end end,
            Pixel = function() return 1 end,
            NeutralizeTemplateBar = function() end,
            RaiseAccents = function() end,
            Poll = function() end,
            Each = function(fn) fn(env.GameTooltip, state) end,
        },
        Colors = { UnitColor = function() return 0, 0.9, 0.1 end },
        ReportError = function(e) error(e) end,
    }
    H.Load(env, ns, "Libs/MiliUIWidgets/Secret.lua")
    H.Load(env, ns, "Libs/MiliUIWidgets/PixelPerfect.lua")
    H.Load(env, ns, "Core/Bar.lua")
    local reclamps = 0
    ns.Panel = { Native = { UpdateClamp = function(tip, st)
        if tip == env.GameTooltip and st == state then reclamps = reclamps + 1 end
    end } }
    return {
        env = env, ns = ns, u = u, state = state, tip = env.GameTooltip,
        reclamps = function() return reclamps end,
        Over = function()
            local ref, l, r, t, b = ns.Bar.Overhang(state)
            if not ref then return "none" end
            return ("%s %g,%g,%g,%g"):format(ref == state.bar and "bar" or "other", l, r, t, b)
        end,
    }
end

-- 1. 放下方：顯示時凸出下緣 gap 4＋條高 4＋黑框 1；開的當下重算、輪詢沒變不重算、收掉也重算
do
    local t = Setup("bottom")
    eq("下方：還沒畫過 ⇒ 沒有", t.Over(), "none")
    t.ns.Bar.Activate(t.tip, "mouseover")
    eq("下方：顯示 ⇒ 下緣凸出 9，量的是條自己", t.Over(), "bar 0,0,0,9")
    check("下方：開的當下請原生重算", t.reclamps() > 0, t.reclamps())
    local n = t.reclamps()
    t.ns.Bar.Refresh(t.tip)
    t.ns.Bar.Refresh(t.tip)
    eq("下方：輪詢重跑、沒變 ⇒ 不重算", t.reclamps(), n)
    t.ns.Bar.Deactivate(t.tip)
    eq("下方：收掉 ⇒ 不凸", t.Over(), "none")
    eq("下方：收掉時重算一次", t.reclamps(), n + 1)
    t.ns.Bar.Deactivate(t.tip)
    eq("下方：已經收掉再收 ⇒ 不重算", t.reclamps(), n + 1)
end

-- 2. 放上方：凸出上緣；條高改了 ⇒ 重排時跟著變、也重算
do
    local t = Setup("top")
    t.ns.Bar.Activate(t.tip, "mouseover")
    eq("上方：上緣凸出 9", t.Over(), "bar 0,0,9,0")
    local n = t.reclamps()
    t.ns.db.statusbar.height = 10
    t.ns.Bar.ApplySettings(t.tip)
    eq("上方：條高改成 10 ⇒ 凸出 15", t.Over(), "bar 0,0,15,0")
    check("上方：設定改了重算", t.reclamps() > n)
end

-- 3. 引擎沒給血條（沒血量的互動物）、戰鬥中隱藏：條不顯示就不凸，切換時重算
do
    local t = Setup("bottom")
    t.u.engineBar = false
    t.ns.Bar.Activate(t.tip, "mouseover")
    eq("引擎沒血條：不凸", t.Over(), "none")
    t.u.engineBar = true
    local n = t.reclamps()
    t.ns.Bar.OnEngineBar(t.tip)
    eq("引擎晚一步給血條：凸出", t.Over(), "bar 0,0,0,9")
    eq("引擎晚一步給血條：重算", t.reclamps(), n + 1)
    t.ns.db.statusbar.hideInCombat = true
    t.u.combat = true
    t.ns.Bar.Refresh(t.tip)
    eq("戰鬥中隱藏：不凸", t.Over(), "none")
    eq("戰鬥中隱藏：重算", t.reclamps(), n + 2)
end

-- 4. 關掉血條（設定）：收掉並重算
do
    local t = Setup("bottom")
    t.ns.Bar.Activate(t.tip, "mouseover")
    local n = t.reclamps()
    t.ns.db.statusbar.enable = false
    t.ns.Bar.ApplySettings(t.tip)
    eq("關掉血條：不凸", t.Over(), "none")
    check("關掉血條：重算", t.reclamps() > n)
end

H.finish("Bar_test")
