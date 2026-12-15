-- 啟動序的煙霧測試（不進 TOC）：照 TOC 順序載入（設定介面那幾支 UI 檔除外），
-- 送一次 PLAYER_LOGIN，檢查 DB／設定檔／ns.OnStart 階段順序／衝突閘／首次提示／斜線指令。
--   lua AddOns/MiliUI_Flyouts/Tests/Init_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Init_test")
local check, eq = T.check, T.eq

-- 從 TOC 讀載入清單：測試跟著 TOC 走，TOC 改了這裡不用跟著改
local UI_ONLY = {
    ["Libs\\MiliUIWidgets\\Env.lua"] = true, ["Libs\\MiliUIWidgets\\Widgets.lua"] = true,
    ["Libs\\MiliUIWidgets\\ContextMenu.lua"] = true, ["Libs\\MiliUIWidgets\\Controls.lua"] = true,
    ["Libs\\MiliUIWidgets\\Window.lua"] = true, ["Libs\\MiliUIWidgets\\BlizzOptions.lua"] = true,
}
local files = {}
for raw in io.lines(Env.ROOT .. "/MiliUI_Flyouts.toc") do
    local line = raw:gsub("%s*%[%w+ [^%]]*%]", "")   -- 語系檔後面的 [AllowLoadTextLocale …]；檔案自己有守衛，測試照載
    -- Secure／Modules 會建保護框、包按鈕，這支的假 frame 撐不住；它們的載入與 TOC 順序由 Layout_test 驗
    if line:match("%.lua$") and not line:match("^#") and not UI_ONLY[line] and not line:match("^Options\\")
        and not line:match("^Secure\\") and not line:match("^Modules\\") then
        files[#files + 1] = (line:gsub("\\", "/"))
    end
end
check("TOC 讀到檔案", #files >= 15)

local function Boot(opts)
    local env = Env.WoW(opts)
    env.SlashCmdList = {}
    env.MiliUI_MenuEntries = nil
    env.GetBuildInfo = function() return "12.1.7", "70000", "Dec 1 2026", 120107 end
    env.PixelUtil = { GetNearestPixelSize = function(n) return n end }
    local ns = Env.Load(env, files)
    return env, ns
end

------------------------------------------------------------
-- 一般啟動
------------------------------------------------------------
local env, ns = Boot({ locale = "zhTW", guid = "Player-1-AAA", name = "米利", realm = "暗影之月", class = "法師" })
local order = {}
ns.OnStart("ui", function() order[#order + 1] = "ui" end)
ns.OnStart("secure", function() order[#order + 1] = "secure" end)
ns.OnStart("data", function() order[#order + 1] = "data" end)
ns.OnStart("layout", function() order[#order + 1] = "layout1" end)
ns.OnStart("layout", function() error("壞掉的模組") end)
ns.OnStart("layout", function() order[#order + 1] = "layout2" end)
local initFired = false
ns.RegisterCallback("Init", "test", function() initFired = true end)
check("未知階段丟錯", not pcall(ns.OnStart, "later", function() end))

check("登入前沒有 ns.db", ns.db == nil)
local boot = env.__frames[#env.__frames]   -- Init.lua 建的最後一個 frame 是 boot（Errors 的 watcher 在前）
check("boot 註冊 PLAYER_LOGIN", boot.events.PLAYER_LOGIN)
boot:Fire("PLAYER_LOGIN")
check("DB 建好", type(env.MiliUI_Flyouts_DB) == "table" and ns.db == env.MiliUI_Flyouts_DB)
eq("設定檔", ns.Profiles.mgr:ActiveName(), "米利 - 暗影之月")
check("ns.profile", ns.profile and ns.profile.skin == "black")
eq("階段順序（同階段照登記順序，壞掉的不連坐）", table.concat(order, ","), "data,secure,layout1,layout2,ui")
eq("壞掉的模組記進錯誤表", #ns.errors, 1)
check("Init 廣播", initFired)
check("ns.started", ns.started and not ns.dormant)
local late = false
ns.OnStart("ui", function() late = true end)
check("啟動後才登記的當場跑", late)
check("登出 PLAYER_LOGIN", not boot.events.PLAYER_LOGIN)
-- 首次提示：5 秒後一行，之後不再
eq("排了一個計時器", #env.__timers, 1)
env.__timers[1].fn()
check("首次提示印出", env.__printed[#env.__printed]:find("/mfly", 1, true) ~= nil)
check("記成看過", ns.db.seen == true)

-- 斜線指令與對外入口
check("/mfly", env.SLASH_MILIUIFLYOUTS1 == "/mfly" and env.SLASH_MILIUIFLYOUTS2 == "/miliuiflyouts")
local n = #env.__printed
env.SlashCmdList.MILIUIFLYOUTS("")
check("沒載設定視窗時 /mfly 不報錯也不印", #env.__printed == n)
env.SlashCmdList.MILIUIFLYOUTS("debug")
check("debug 不印角色名", not table.concat(env.__printed, "\n"):find("米利 - 暗影之月", 1, true))
env.SlashCmdList.MILIUIFLYOUTS("profile Default")
eq("profile 指令切換", ns.Profiles.mgr:ActiveName(), "Default")
env.SlashCmdList.MILIUIFLYOUTS("profile")
check("profile 不帶名字列出清單（Default 顯示成譯名）", env.__printed[#env.__printed]:find("預設", 1, true) ~= nil)
env.SlashCmdList.MILIUIFLYOUTS("help")
check("收納選單函式", type(env.MiliUIFlyouts_OnAddonCompartmentClick) == "function")
check("米利UI選單項目", env.MiliUI_MenuEntries and env.MiliUI_MenuEntries[1].key == "flyouts")
check("全域命名空間", env.MiliUIFlyouts == ns)

-- 第二次登入：不再提示
local env2, ns2 = Boot({ guid = "Player-1-AAA" })
env2.MiliUI_Flyouts_DB = env.MiliUI_Flyouts_DB
env2.__frames[#env2.__frames]:Fire("PLAYER_LOGIN")
eq("看過就不再排提示", #env2.__timers, 0)
eq("同一角色記得用 Default", ns2.Profiles.mgr:ActiveName(), "Default")

------------------------------------------------------------
-- 衝突閘：同類插件已載入就整支休眠
------------------------------------------------------------
local env3, ns3 = Boot({ loaded = { FallensFlyouts = true } })
local ran = false
ns3.OnStart("data", function() ran = true end)
env3.__frames[#env3.__frames]:Fire("PLAYER_LOGIN")
check("休眠", ns3.dormant and ns3.started)
check("模組一個都不啟動", not ran)
check("沒有綁設定檔", ns3.Profiles.mgr == nil)
check("聊天說明為什麼", env3.__printed[#env3.__printed]:find("1.0.0", 1, true) ~= nil or env3.__printed[#env3.__printed]:find("standing down", 1, true) ~= nil)
local after = false
ns3.OnStart("ui", function() after = true end)
check("休眠時晚登記的也不跑", not after)
env3.SlashCmdList.MILIUIFLYOUTS("profile Default")
check("休眠時 profile 指令不動作", ns3.Profiles.mgr == nil)

T.done()
