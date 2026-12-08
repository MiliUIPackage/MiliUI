------------------------------------------------------------
-- root：所有片段的 owner、所有屬性的家、片段回呼插件的入口、戰鬥閘
--
-- 屬性命名表在 Secure/Snippets.lua 檔頭（完整版 DESIGN.md §5.2）。
--
-- ⚠⚠ 戰鬥閘：會碰屬性／WrapScript／SetFrameRef／Execute／保護框幾何的插件函式一律走
--   Root.Guard(key, fn)：戰鬥中記成 pending（同 key 只留最後一個），PLAYER_REGEN_ENABLED 依登記順序結算。
--   Root.Set／Root.Ref／Root.Run／Root.Sub 自己也檢查戰鬥：戰鬥中直接回 false（呼叫端要自己決定要不要記 pending）。
-- ⚠ PLAYER_REGEN_DISABLED 是鎖定前最後窗口：在那裡**同步**收掉暫態屬性（carrying／binding／acpause），
--   並廣播 ns.Fire("CombatStarting") 讓各模組同步收拾（不能延一幀，延了就鎖住了）。
--
-- 公開函式
--   Root.Init()                        建 root、裝子程序（secure 階段；只能脫戰）
--   Root.frame                         root 框（MiliUIFlyoutsRoot）
--   Root.Set(name, value) → bool       值沒變不寫；戰鬥中回 false
--   Root.writes                        真的寫進屬性的次數（佈置用它判斷「這次有沒有東西變」，沒變就不重排）
--   Root.Get(name)                     讀屬性（讀自己的框，戰鬥中也可以）
--   Root.Ref(label, frame) → bool      SetFrameRef（同一個框只設一次）
--   Root.Run(body) → bool, ...         root:Execute
--   Root.Sub(name, ...) → bool         脫戰呼叫子程序（參數只收數字／字串／布林／nil，最多 4 個）
--   Root.Wrap(frame, script, pre, post) → ok   包住並記成敗（Root.wraps[名字:script]）
--   Root.Guard(key, fn) → bool         脫戰立刻跑回 true（xpcall：出錯回報、不往外丟）；戰鬥中記 pending 回 false
--   Root.Pending() → { key… }          還排著的戰鬥閘 key（/mfly debug）
--   Root.On(method, fn)                片段 owner:CallMethod(method, …) 的接收者（可多個，逐一 xpcall）
--   Root.Off(method, fn)               拿掉一個接收者（追蹤模式關掉時用：平時不留任何多餘的接收者）
------------------------------------------------------------
local _, ns = ...

local Root = {}
ns.Root = Root

local S = ns.Snippets
local InCombatLockdown, xpcall, type, select = InCombatLockdown, xpcall, type, select

Root.wraps = {}
Root.frame = nil
Root.writes = 0

------------------------------------------------------------
-- 片段回呼：owner:CallMethod("OnXxx", …) → root.OnXxx(root, …)
-- 暴雪那邊已經是 securecall(pcall, …) 包著跑（不會把 taint 帶回片段），這裡再逐一 xpcall，
-- 一個接收者出錯不影響其他接收者。只畫外觀與記帳，不回頭改屬性（戰鬥中會被擋）。
------------------------------------------------------------
local receivers = {}

local METHODS = {
    "OnOpen", "OnShut", "OnHome", "OnUnhome", "OnPlaced", "OnPicked", "OnChanged", "OnRefused",
    "OnHostMenu", "OnDropRequest", "OnDragRequest", "OnEntryPlace", "OnTailClick", "OnTrace",
}

function Root.On(method, fn)
    local list = receivers[method]
    if not list then
        list = {}
        receivers[method] = list
    end
    list[#list + 1] = fn
end

function Root.Off(method, fn)
    local list = receivers[method]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fn then table.remove(list, i) end
    end
end

local function Dispatch(method, ...)
    local list = receivers[method]
    if not list then return end
    for i = 1, #list do
        xpcall(list[i], ns.ReportError, ...)
    end
end

------------------------------------------------------------
-- 屬性
------------------------------------------------------------
function Root.Get(name)
    local f = Root.frame
    return f and f:GetAttribute(name)
end

function Root.Set(name, value)
    local f = Root.frame
    if not f or InCombatLockdown() then return false end
    if f:GetAttribute(name) ~= value then
        f:SetAttribute(name, value)
        Root.writes = Root.writes + 1
    end
    return true
end

local refs = {}
function Root.Ref(label, frame)
    local f = Root.frame
    if not f or not frame then return false end
    if refs[label] == frame then return true end
    if InCombatLockdown() then return false end
    f:SetFrameRef(label, frame)
    refs[label] = frame
    return true
end

function Root.Run(body)
    local f = Root.frame
    if not f or InCombatLockdown() then return false end
    f:Execute(body)
    return true
end

-- 子程序名與參數寫進 root 的固定屬性，再 Execute **同一條**字串：受限環境照字串快取編譯結果，
-- 參數拼進字串的話每一組（子程序, 參數）都是新字串、每次都要重編一次（效能審查 L5）
local CALL_BODY = [[
    local o = owner
    o:RunAttribute(o:GetAttribute("rs-call"), o:GetAttribute("rs-a1"), o:GetAttribute("rs-a2"),
        o:GetAttribute("rs-a3"), o:GetAttribute("rs-a4"))
]]
local ARG_TYPES = { number = true, string = true, boolean = true, ["nil"] = true }
local ARG_NAMES = { "rs-a1", "rs-a2", "rs-a3", "rs-a4" }

function Root.Sub(name, ...)
    local f = Root.frame
    if not f or InCombatLockdown() then return false end
    local n = select("#", ...)
    if n > #ARG_NAMES then error("Root.Sub: too many arguments", 2) end
    f:SetAttribute("rs-call", "sub-" .. name)
    for i = 1, #ARG_NAMES do
        local v = nil
        if i <= n then v = (select(i, ...)) end
        if not ARG_TYPES[type(v)] then error("Root.Sub: unsupported argument type " .. type(v), 2) end
        if f:GetAttribute(ARG_NAMES[i]) ~= v then f:SetAttribute(ARG_NAMES[i], v) end
    end
    f:Execute(CALL_BODY)
    return true
end

------------------------------------------------------------
-- WrapScript：包住並記成敗（暴雪的框在別的插件手上可能被改過，包不上就不包）
-- ⚠ pcall 只抓得到參數檢查：真正的檢查（有沒有那個 script、對象是不是保護框…）在暴雪的屬性變動處理器裡丟錯，
--   錯誤交給錯誤處理器、不會傳回這裡。所以再看一次結果：包成功時那個 script 會換成暴雪的包裝函式
--   （每次包都是新的閉包），沒換＝沒包上。讀自己記下的舊值比對，不寫暴雪的框
------------------------------------------------------------
function Root.Wrap(frame, script, pre, post)
    local f = Root.frame
    if not f or not frame or InCombatLockdown() then return false end
    local before = frame.GetScript and frame:GetScript(script)
    local ok = pcall(f.WrapScript, f, frame, script, pre, post)
    if ok and frame.GetScript then ok = frame:GetScript(script) ~= before end
    local name = frame.GetName and frame:GetName()
    Root.wraps[(name or "?") .. ":" .. script] = ok and true or false
    return ok
end

------------------------------------------------------------
-- 戰鬥閘
------------------------------------------------------------
local pending, order = {}, {}

-- 脫戰也包 xpcall：一次佈置裡某筆資料或某支 API 丟錯，回報出來就好，不往外丟到呼叫端
-- （呼叫端多半是事件處理器或片段回呼的延一幀，丟出去只會讓後面該做的收尾跟著不做，審查 2-1）
function Root.Guard(key, fn)
    if InCombatLockdown() then
        if not pending[key] then order[#order + 1] = key end
        pending[key] = fn
        return false
    end
    xpcall(fn, ns.ReportError)
    return true
end

function Root.Pending()
    local out = {}
    for i = 1, #order do out[i] = order[i] end
    return out
end

-- 回傳這次結算了哪些 key（{ [key] = true }），讓 CombatEnded 的訂閱者知道自己的 pending 已經跑過
local function Flush()
    local done = {}
    if #order == 0 then return done end
    local list, fns = order, pending
    order, pending = {}, {}
    for i = 1, #list do
        local fn = fns[list[i]]
        if fn then
            done[list[i]] = true
            xpcall(fn, ns.ReportError)
        end
    end
    return done
end

------------------------------------------------------------
-- 建立
------------------------------------------------------------
-- ⚠ 戰鬥中 /reload 時登入序會延到脫戰才跑（Core/Init.lua），這裡一定是脫戰
function Root.Init()
    if Root.frame then return Root.frame end
    local f = CreateFrame("Frame", S.ROOT, UIParent, "SecureHandlerBaseTemplate")
    f:Hide()
    for i = 1, #METHODS do
        local m = METHODS[i]
        f[m] = function(_, ...) Dispatch(m, ...) end
    end
    Root.frame = f
    for name, body in pairs(S.SUBS) do
        f:SetAttribute("sub-" .. name, body)
    end
    return f
end

------------------------------------------------------------
-- 進出戰鬥
------------------------------------------------------------
local cursorQueued = false
local function SyncCarrying()
    cursorQueued = false
    if not InCombatLockdown() then Root.Set("carrying", ns.Actions.CursorKind() ~= nil or nil) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("CURSOR_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    if ns.dormant or not Root.frame then return end
    if event == "CURSOR_CHANGED" then
        -- 游標上有東西（脫戰）：點宿主交還給遊戲（原生的放下／交換）、點圖示＝取代不施放。
        -- 戰鬥中改不了屬性，也用不到（進戰時已清掉，戰鬥中靠拖放）。
        -- 這個事件可能在暴雪的拿起／放下流程裡同步派送：排到下一幀再寫屬性
        if not InCombatLockdown() and not cursorQueued then
            cursorQueued = true
            C_Timer.After(0, SyncCarrying)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- 鎖定前最後窗口：同步做完。游標上有東西／綁定模式的旗標留著，戰鬥中點宿主會一直交還給遊戲
        Root.Set("carrying", nil)
        Root.Set("binding", nil)
        Root.Set("acpause", nil)   -- 自動收起的「先別關」：戰鬥中那些狀態都收掉了，不能讓它卡著（決策 G-6）
        ns.Fire("CombatStarting")
    else
        -- 戰鬥中的暫態（按住、拿在手上、剛放下…）一律清掉，再結算 pending
        Root.Sub("reset")
        Root.Set("carrying", ns.Actions.CursorKind() ~= nil or nil)
        ns.Fire("CombatEnded", Flush())
    end
end)

ns.OnStart("secure", Root.Init)
