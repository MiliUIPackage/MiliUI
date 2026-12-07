-- 設定介面的冒煙測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/OptionsSmoke_test.lua
-- 設定視窗、圖示視窗、確認框都是「第一次開才建」，遊戲外沒有地方跑得到它們——拼錯一個欄位名，
-- 玩家第一次按 /mfly 就是一串錯誤。這支先照 TOC 把插件跑在受限環境 harness 上（Tests/game.lua），
-- 再把共用層與 Options/ 載進同一個命名空間，用「什麼方法都吃」的萬用假框把每一頁、每一扇視窗都建一次、點幾下，
-- 只驗**不拋錯**（畫面對不對要實機看，DESIGN §11）。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("OptionsSmoke_test")
local check, eq = T.check, T.eq

local g = G.New()
g.bar[61] = { "spell", 100 }
g.bar[62] = { "spell", 200 }
local env = g.env
local ns = g.Boot()
ns.profile.flyouts[1] = { main = { kind = "spell", id = 100 },
    entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 300, key = "Q" }, { kind = "spell", id = 400 } } }
ns.Layout.All("smoke")
g.RunTimers()

------------------------------------------------------------
-- 萬用假框：Get*Width/Height 等回數字、Is*/Has* 回 false、其他 Get* 回 nil、其餘大寫方法回另一個假物件
------------------------------------------------------------
local made = 0
local NUM = { GetScale = 1, GetEffectiveScale = 1, GetFrameLevel = 5, GetVerticalScroll = 0, GetNumPoints = 0,
    GetValue = 0, GetCursorPosition = 0, GetNumLetters = 0, GetMaxLetters = 0 }
local Mock
Mock = function()
    made = made + 1
    local state = { text = "" }
    return setmetatable({}, { __index = function(self, k)
        if type(k) ~= "string" then return nil end
        if NUM[k] then return function() return NUM[k] end end
        if k == "ScrollBar" then local sb = Mock(); rawset(self, k, sb); return sb end
        if k:match("^Get.*Width$") or k:match("^Get.*Height$") or k == "GetLeft" or k == "GetTop" or k == "GetRight" or k == "GetBottom" then
            return function() return 10 end
        end
        if k == "GetText" then return function() return state.text end end
        if k == "SetText" then return function(_, t) state.text = t; if type(t) ~= "string" and t ~= nil and type(t) ~= "number" then error("SetText 收到 " .. type(t)) end end end
        if k == "GetChecked" then return function() return state.checked end end
        if k == "SetChecked" then return function(_, v) state.checked = v end end
        if k == "IsShown" or k == "IsVisible" then return function() return state.shown ~= false end end
        if k == "Show" then return function() state.shown = true; local s = rawget(self, "__scripts"); if s and s.OnShow then s.OnShow(self) end end end
        if k == "Hide" then return function() state.shown = false; local s = rawget(self, "__scripts"); if s and s.OnHide then s.OnHide(self) end end end
        if k == "SetShown" then return function(_, on) state.shown = on and true or false end end
        if k == "SetScript" then return function(_, name, fn)
            local s = rawget(self, "__scripts") or {}
            rawset(self, "__scripts", s)
            s[name] = fn
        end end
        if k == "GetScript" then return function(_, name) local s = rawget(self, "__scripts"); return s and s[name] end end
        if k == "HookScript" then return function(_, name, fn)
            local s = rawget(self, "__scripts") or {}
            rawset(self, "__scripts", s)
            local old = s[name]
            s[name] = old and function(...) old(...); fn(...) end or fn
        end end
        if k:match("^Is") or k:match("^Has") or k:match("^Can") then return function() return false end end
        if k:match("^Get") then return function() return nil end end
        if k:match("^%u") then return function() return Mock() end end
        return nil
    end })
end
local function Fire(frame, script, ...)
    local s = rawget(frame, "__scripts")
    if s and s[script] then s[script](frame, ...) end
end

env.CreateFrame = function() return Mock() end
env.CreateFont = function() return Mock() end
env.UISpecialFrames = {}
env.UnitLevel = function() return 80 end
env.GetScreenWidth = function() return 1920 end
env.GetScreenHeight = function() return 1080 end
env.IsAltKeyDown = function() return false end
env.IsControlKeyDown = function() return false end
env.IsShiftKeyDown = function() return false end
env.hooksecurefunc = env.hooksecurefunc
env.Settings = { RegisterCanvasLayoutCategory = function() return {} end, RegisterAddOnCategory = function() end, OpenToCategory = function() end }
env.GameFontNormal, env.GameFontHighlight, env.GameFontNormalSmall = Mock(), Mock(), Mock()
env.STANDARD_TEXT_FONT = "font"
env.GetCVar = function() return nil end
env.C_AddOns.GetAddOnMetadata = function() return "1.0.0" end
env.IconDataProviderMixin = { GetNumIcons = function() return 4 end,
    GetIconByIndex = function(_, i) return ({ "INV_Misc_QuestionMark", "INV_Misc_Food_15", 12345, "Spell_Fire" })[i] end,
    Release = function() end }
env.IconDataProviderExtraType = { Spellbook = 2 }
env.CreateAndInitFromMixin = function(mixin) return setmetatable({}, { __index = mixin }) end
env.GetBindingText = function(k) return k end
env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
env.CUSTOM_CLASS_COLORS = nil

local UI = {
    "Libs/MiliUIWidgets/Env.lua", "Libs/MiliUIWidgets/Widgets.lua", "Libs/MiliUIWidgets/ContextMenu.lua",
    "Libs/MiliUIWidgets/Controls.lua", "Libs/MiliUIWidgets/Window.lua", "Libs/MiliUIWidgets/BlizzOptions.lua",
}
for line in io.lines(Env.ROOT .. "/MiliUI_Flyouts.toc") do
    if line:match("^Options\\") then UI[#UI + 1] = (line:gsub("\\", "/")) end
end
local ok, err = pcall(Env.Load, env, UI, ns)
check("共用層與 Options 載入不報錯", ok, err)
if not ok then T.done() return end

local function Try(label, fn, ...)
    local okk, e = pcall(fn, ...)
    check(label, okk, e)
    eq(label .. "：沒有記到錯誤", #ns.errors, 0, ns.errors[#ns.errors])
end

Try("開設定視窗（說明頁）", ns.OpenOptions)
for _, id in ipairs({ "general", "keys", "auto", "profiles", "about", "guide" }) do
    Try("切到分頁 " .. id, ns.Options.Open, id)
end
Try("設定檔切換後重畫", function() ns.Profiles.Do("Use", "Default"); ns.Options.RefreshEverything() end)
Try("戰鬥中重畫（反灰）", function()
    g.SetCombat(true)
    ns.Options.RefreshEverything()
    g.SetCombat(false)
    ns.Options.RefreshEverything()
end)
Try("確認框", function()
    ns.Confirm.Show({ text = "x", onAccept = function() end })
    ns.Confirm.Show({ text = "y", input = { text = "a", max = 16 }, onAccept = function() end })
    ns.Confirm.Accept()
end)
Try("按鍵擷取：開始、按鍵、取消", function()
    local got
    ns.Options.CaptureKey("label", function(k) got = k end)
    ns.Options.CancelCapture()
    ns.Options.CaptureKey("label", function(k) got = k end)
    check("擷取中", ns.Options.Capturing())
end)
Try("圖示視窗", function()
    ns.Profiles.Do("Use", ns.Profiles.mgr.env.charName())
    ns.Layout.All("smoke")
    g.RunTimers()
    ns.IconWindow.Open(1)
end)
Try("圖示視窗：確定", ns.IconWindow.Accept)
Try("自訂組合的圖示視窗", function()
    ns.Auto.CreateMix({ "food" })
    ns.IconWindow.OpenMix("mix1")
    ns.IconWindow.Close()
end)
Try("關掉設定視窗", function() ns.Options.panel:Hide() end)
check("假框有建（確實跑過建框流程）", made > 100, made)

for i, e in ipairs(ns.errors) do print("ERR", i, e) end
T.done()
