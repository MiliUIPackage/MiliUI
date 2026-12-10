------------------------------------------------------------
-- 對外入口：/mfly 指令、插件收納選單、米利UI選單、給其他插件的 API
--
--   /mfly                 開設定視窗（說明頁）
--   /mfly help            指令一覽
--   /mfly debug           聊天印摘要＋全文（不含角色名與伺服器；設定視窗「關於」頁可全選複製）
--   /mfly profile [名稱]  列出／切換設定檔
--   /mfly undo            把最近從列上拿掉的彈出列放回列上（決策 R2-1、J-2）
--   /mfly trace [on|off|show]   追蹤模式：開關（不帶參數＝切換）、把記錄放到「關於」頁（決策 R2-4）
--   /mfly <種類>          自動 flyout 拿到游標上：food drink potions elixirs flasks scrolls bandages portals teleports，
--                         或各語系的種類名、自訂組合的名稱
-- 名稱沒有跟同類插件的 /ff、/flyouts 撞（決策 D1）。
-- 戰鬥中 /reload 的延後期間（ns.started 還是 false）：會讀設定檔或開視窗的指令先說明「戰鬥結束後才啟動」（審查 N3）
--
-- 給其他插件（換皮、按鍵接管）：全域 MiliUIFlyoutsAPI
--   API.Watch(fn) → 取消函式      每次排版完成叫 fn(reason)（保護呼叫：對方出錯不影響我們）
--   API.FlyoutOf(按鈕名) → info|nil   info = { index, id, synced, count, open, auto, gripName, menuName }（只讀的複本；
--                                     id＝帳號層清單的編號、synced＝有別的角色跟它同步，決策 J-1／J-3）
--   API.KeyTarget(按鈕名, 鍵) → 點擊目標框名, 按鍵名 | nil   會接管按鍵的插件把宿主的鍵導過來用
--   API.Toggle(按鈕名) → bool     脫戰開關那顆的選單（戰鬥中 false：插件 Lua 動不了保護框）
--   API.IsOpen() → 按鈕名|nil
--   API.version
------------------------------------------------------------
local _, ns = ...

local L = ns.L

-- 還沒啟動（戰鬥中 /reload 的延後期間）或休眠中：說明為什麼，不無聲早退
local function NotReady()
    if ns.dormant then ns.PrintConflict(); return true end
    if not ns.started then ns.Print(L["MiliUI Flyouts starts once this fight is over."]); return true end
    return false
end

function ns.OpenOptions(tabId)
    if NotReady() then return end
    if ns.Options and ns.Options.Open then ns.Options.Open(tabId) end
end

-- 插件收納選單（小地圖旁）
function _G.MiliUIFlyouts_OnAddonCompartmentClick()
    ns.OpenOptions()
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。
-- 直接往全域表塞：兩邊沒有相依宣告、載入順序不保證，玩家也可能沒裝本體
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "flyouts",
    text    = L["MiliUI Flyouts"],
    icon    = ns.Media.ADDON_ICON,
    order   = 27,
    OnClick = function() ns.OpenOptions() end,
}

------------------------------------------------------------
-- 給其他插件的 API
------------------------------------------------------------
local API = { version = ns.VERSION }
_G.MiliUIFlyoutsAPI = API

local watchers, nextWatch = {}, 0
function API.Watch(fn)
    if type(fn) ~= "function" then return function() end end
    nextWatch = nextWatch + 1
    local key = "api" .. nextWatch
    watchers[key] = fn
    return function() watchers[key] = nil end
end

ns.RegisterCallback("Laid", "API", function(reason)
    for _, fn in pairs(watchers) do
        local ok, err = pcall(fn, reason)
        if not ok and ns.DEBUG then ns.Debug("api watcher: " .. tostring(err)) end
    end
end)

local function IndexOf(name)
    if not (ns.Root and ns.Root.frame) or type(name) ~= "string" then return nil end
    return ns.Root.Get("host-" .. name)
end

function API.FlyoutOf(name)
    local f = IndexOf(name)
    if not f then return nil end
    local fly = ns.Layout.rt.fly[f]
    return {
        index = f, id = fly and fly.id or nil, synced = (fly and ns.store and ns.store:Synced(fly)) or false,   -- 人數有快取（Store:UserCount，決策 K-12）
        count = ns.Root.Get("count" .. f) or 0, open = ns.Root.Get("open") == f,
        auto = fly and fly.auto or nil,
        gripName = ns.Snippets.GRIP .. f, menuName = ns.Snippets.MENU .. f,
    }
end

function API.KeyTarget(name, key)
    local f = IndexOf(name)
    if not f then return nil end
    -- 宿主的鍵實際點的是 grip，按鍵名＝鍵名（決策 A2-5）
    return ns.Snippets.GRIP .. f, ns.Keys.Normalize(key) or key
end

function API.Toggle(name)
    local f = IndexOf(name)
    if not f or InCombatLockdown() then return false end
    if ns.Root.Get("open") == f then return ns.Root.Sub("shut", f) end
    return ns.Root.Sub("show", f)
end

function API.IsOpen()
    local f = ns.Root and ns.Root.frame and ns.Root.Get("open")
    return f and ns.Root.Get("host" .. f) or nil
end

------------------------------------------------------------
-- /mfly
------------------------------------------------------------
local function Debug()
    if ns.Diag then
        ns.Print(ns.Diag.Summary())
        for _, line in ipairs(ns.Diag.Lines()) do print("  " .. line) end
        ns.Print(L["The same report is in /mfly > About, ready to copy."])
        return
    end
    ns.Print("v" .. ns.VERSION .. (ns.dormant and "  DORMANT" or ""))
    if #ns.errors == 0 then
        print("  " .. L["No errors recorded"])
    else
        for i, err in ipairs(ns.errors) do print(("  %d. %s"):format(i, err)) end
    end
end

local function Help()
    ns.Print(L["Commands:"])
    print("  /mfly — " .. L["open settings"])
    print("  /mfly profile <name> — " .. L["switch profile"])
    print("  /mfly undo — " .. L["put back the flyout you last took off your bars"])
    print("  /mfly food | drink | potions | elixirs | flasks | scrolls | bandages | portals | teleports — "
        .. L["put that automatic flyout on your cursor"])
    print("  /mfly debug — " .. L["status for bug reports"])
    print("  /mfly trace — " .. L["record clicks and key presses for a bug report (/mfly trace show to see it)"])
end

local function TraceCmd(arg)
    local T = ns.Trace
    if not T then return end
    arg = strlower(arg or "")
    if arg == "show" then T.Show()
    elseif arg == "on" then T.Start()
    elseif arg == "off" then T.Stop()
    elseif T.on then T.Stop()
    else T.Start() end
end

SLASH_MILIUIFLYOUTS1 = "/mfly"
SLASH_MILIUIFLYOUTS2 = "/miliuiflyouts"
SlashCmdList.MILIUIFLYOUTS = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    local lower = strlower(cmd or "")
    if lower == "debug" then
        Debug()
    elseif lower == "help" or lower == "?" then
        Help()
    elseif NotReady() then
        return
    elseif lower == "undo" then
        if ns.Trash then ns.Trash.Undo() end
    elseif lower == "trace" then
        TraceCmd(rest)
    elseif lower == "profile" then
        if rest == "" then
            local list = {}
            for _, n in ipairs(ns.Profiles.mgr:List()) do list[#list + 1] = ns.Profiles.DisplayName(n) end
            ns.Print(L["Profiles:"] .. " " .. table.concat(list, ", "))
        elseif ns.Profiles.Do("Use", rest == L["Default"] and ns.Profiles.DEFAULT or rest) then
            ns.Print(L["Now using profile: %s"]:format(ns.Profiles.DisplayName(ns.Profiles.mgr:ActiveName())))
        end
    elseif lower == "" then
        ns.OpenOptions()
    else
        local code = ns.Auto and ns.Auto.FromSlash(msg)
        if code then
            if not ns.Auto.Available(code) then
                ns.Print(L["Only mages can use that one."])
            else
                ns.Auto.Pickup(code)
            end
        else
            ns.OpenOptions()
        end
    end
end
