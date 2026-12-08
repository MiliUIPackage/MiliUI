------------------------------------------------------------
-- 佈置的時機：登入就緒序、片段回呼、會影響佈置的遊戲事件、脫戰結算、登出存檔
-- （Modules/Layout.lua 管「怎麼排」，這支管「什麼時候排」；拆開是為了單檔行數與 local 上限）
--
-- 公開
--   Layout.Later(fn, a, b, c)     延一幀（片段回呼裡要動屬性的一律走這個）
--   Layout.Soon(reason)           0.2 秒合併的整套重排
--   Layout.OnClickOutside()       「點選單外面就關閉」的判斷（測試直接叫）
------------------------------------------------------------
local _, ns = ...

local Layout = ns.Layout
local Root, Frames, Model, A = ns.Root, ns.Frames, ns.Model, ns.Actions
local rt = Layout.rt
local pairs, ipairs, next = pairs, ipairs, next

------------------------------------------------------------
-- 登入就緒序：先用上次的方向與縮放排（layout 階段），之後 0.25 秒一次只發佈按鈕幾何，
-- 有變才整套重排；沒變而且是實測＝穩定，就停（最多 3 秒；戰鬥中也照樣計次，不會轉到脫戰，效能審查 L2）
------------------------------------------------------------
local poll = ns.Metro.New(0.25, ns.ReportError)
local tries, stable = 0, 0

local function SaveLaid()
    local char = Layout.CharRecord()
    if not char then return end
    if type(char.laid) ~= "table" then char.laid = {} end
    for f = 1, rt.nfly do
        local name = Root.Get("host" .. f)
        if name then
            local bw = Root.Get("bw-" .. name)
            char.laid[name] = { way = Root.Get("way-" .. name), scale = bw and bw / ns.Shape.M.BASE or nil }
        end
    end
end

local function Finish()
    poll.Remove("ready")
    ns.ready = true
    SaveLaid()
    Layout.SaveChar(true)
    ns.Fire("Ready")
end

local function ReadyTick()
    tries = tries + 1
    if InCombatLockdown() then
        if tries >= 12 then Finish() end
        return
    end
    local w0 = Root.writes
    local real = Layout.PublishButtons()
    if Root.writes ~= w0 then
        Layout.All("ready")
        stable = 0
    elseif real then
        stable = stable + 1
    end
    if stable >= 1 or tries >= 12 then Finish() end
end

ns.OnStart("layout", function()
    Layout.All("login")
    poll.Add("ready", 0.25, ReadyTick)
end)

------------------------------------------------------------
-- 「點選單外面就關閉」（DESIGN §6.1，決策 D8）：只在脫戰、只在選單開著時聽 GLOBAL_MOUSE_DOWN。
-- 「外面」＝滑鼠下的框不是我們這個 flyout 的（選單與它的子孫：圖示、尾端「+」、轉向握把、讓位的空位格；grip；
-- 宿主；「+」放置格）。IsMouseOver 只看框自己的矩形、不含子孫，握把與尾端「+」都在選單矩形外，所以要沿父框往上找
-- （審查 secure H2）
------------------------------------------------------------
local function Foci()
    if GetMouseFoci then return GetMouseFoci() end
    if GetMouseFocus then return { GetMouseFocus() } end
end

local function Ours(frame, set, host)
    local plate = ns.Drop and ns.Drop.plate
    for _ = 1, 16 do
        if not frame then return false end
        -- 禁用框（商城等）連 GetParent 都不能叫：當成外面（審查 N6）
        if frame.IsForbidden and frame:IsForbidden() then return false end
        if frame == set.menu or frame == set.grip or frame == set.tail or (host and frame == host) or (plate and frame == plate) then
            return true
        end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end

function Layout.OnClickOutside()
    if InCombatLockdown() then return end
    local f = Root.Get("open")
    local set = f and Frames.Get(f)
    if not set then return end
    if set.menu:IsMouseOver() or set.grip:IsMouseOver() or set.tail:IsMouseOver() then return end
    if ns.Turn and ns.Turn.IsMouseOver and ns.Turn.IsMouseOver() then return end
    local host = rt.host[f] and _G[rt.host[f]]
    if host and host:IsMouseOver() then return end
    local list = Foci()
    if list then
        for _, focus in ipairs(list) do
            if Ours(focus, set, host) then return end
        end
    end
    Root.Sub("shut")
end

local outside = CreateFrame("Frame")
outside:SetScript("OnEvent", function() Layout.OnClickOutside() end)

------------------------------------------------------------
-- 自動收起的暫停旗標（片段的 beat 讀 acpause；決策 G-6）。脫戰插件看得到、片段看不到的幾件事：
-- 選單內拖曳、改方向（拖著或滑在小把手上）、設定視窗或圖示視窗開著。游標上有東西（carrying）、快速鍵位綁定模式
-- （binding）、按住宿主鍵（st-held）片段自己就讀得到，不重複放進來。
-- 只在脫戰寫；進戰鬥當下 Root 清掉（戰鬥中那些狀態都已經收掉了）。在狀態變的那幾個點叫，不輪詢。
-- 一律延一幀再算（同一幀叫幾次只算一次）：有些呼叫點在片段回呼裡（OnShut 收拖曳、藏小把手），那裡不寫屬性
------------------------------------------------------------
local holdQueued = false
local function ApplyHold()
    holdQueued = false
    if InCombatLockdown() or not Root.frame then return end
    local iw = ns.IconWindow and ns.IconWindow.Frame and ns.IconWindow.Frame()
    local hold = (ns.Move and ns.Move.Active())
        or (ns.Turn and (ns.Turn.Active() or ns.Turn.IsMouseOver()))
        or (ns.Options and ns.Options.IsShown and ns.Options.IsShown())
        or (iw and iw:IsShown())
    Root.Set("acpause", hold and true or nil)
end

function Layout.SyncHold()
    if holdQueued then return end
    holdQueued = true
    C_Timer.After(0, ApplyHold)
end

------------------------------------------------------------
-- 片段回呼
-- ⚠ 跑在片段執行的中途：這裡**不能同步**再 Execute 進受限環境（同一個 header 的工作環境還在用；
--   Tests/restricted.lua 會把它當錯誤），也順便把我們的 Lua 移出暴雪的點擊派送 ⇒ 會動屬性的一律延一幀
------------------------------------------------------------
local function Later(fn, a, b, c)
    C_Timer.After(0, function() xpcall(fn, ns.ReportError, a, b, c) end)
end
Layout.Later = Later

ns.OnStart("secure", function()
    Root.On("OnHome", function(f, name)
        -- 戰鬥中掛上：換頁睡醒（原因是 asleep）不算「有事」，其他（拿起後放下）要脫戰結算
        if InCombatLockdown() and rt.why[f] ~= "asleep" then rt.combatDirty = true end
        rt.host[f] = name
        rt.why[f] = nil
        local fly = rt.fly[f]
        if fly then rt.hostOf[fly] = name end
    end)
    Root.On("OnUnhome", function(f, _, why)
        if InCombatLockdown() and why ~= "asleep" then rt.combatDirty = true end
        rt.host[f] = nil
        rt.why[f] = why
        local fly = rt.fly[f]
        -- 睡著（別頁）的記憶留著：醒來、重載都還認得它掛哪顆
        if fly and why ~= "asleep" then rt.hostOf[fly] = nil end
    end)
    Root.On("OnOpen", function()
        if ns.profile and ns.profile.closeOutside and not InCombatLockdown() then
            outside:RegisterEvent("GLOBAL_MOUSE_DOWN")
        end
    end)
    Root.On("OnShut", function()
        outside:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    Root.On("OnChanged", function(f)
        if InCombatLockdown() then
            rt.dirty[f] = true
            rt.combatDirty = true
            return
        end
        -- 脫戰時片段路徑改了內容（拖放法術／物品／巨集）：下一幀讀回、重發佈這一個
        Later(function(ff)
            local fly = rt.fly[ff]
            local r = Layout.Harvest(ff)
            if r == "deleted" then Layout.All("deleted")
            elseif r == "changed" and rt.fly[ff] == fly then Layout.One(ff) end
        end, f)
    end)
    Root.On("OnRefused", function(f, why)
        -- 空的自動彈出列不開空框（片段 show）：說明跟宿主的灰圖、提示同一句
        -- 一般彈出列也會一顆都看不到：東西全用完、又開著「隱藏用完的物品」（審查 F3-4）
        local fly = rt.fly[f]
        if why == "empty" and fly and fly.auto and ns.Auto then
            ns.Warn(ns.Auto.EmptyText(fly.auto))
        elseif why == "empty" then
            ns.Warn(ns.L["None of these in your bags."])
        else
            ns.Warn(A.RejectText(why))
        end
    end)
    Root.On("OnPicked", function(f, i)
        local fly = rt.fly[f]
        local e = Layout.EntryAt(f, i)
        local char = Layout.CharRecord()
        if not (fly and e and char) then return end
        if type(char.last) ~= "table" then char.last = {} end
        local key = Layout.FlyKey(fly)
        local old = char.last[key]
        -- 同一顆連續用：不換表（施放的熱路徑上不配置，效能審查 L1）
        if type(old) == "table" and Model.Valid(old) and Model.Same(old, e) then return end
        char.last[key] = Model.Copy(e)
    end)
end)

------------------------------------------------------------
-- 會影響佈置的遊戲事件（合併；戰鬥中由 Root.Guard 記 pending）
------------------------------------------------------------
local queued = false
local function Soon(reason)
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        Layout.All(reason)
    end)
end
Layout.Soon = Soon

local function HasMacros()
    for _, fly in ipairs(ns.profile and ns.profile.flyouts or {}) do
        for _, e in ipairs(fly.entries) do
            if e.kind == "macro" then return true end
        end
        if fly.main.kind == "macro" then return true end
    end
    return false
end

-- 格線顯示／隱藏後重算層級：只排 0.2 秒那一次（拿起與放下各一對事件，合併成一次，效能審查 L3）
local relevelQueued = false
local function Relevel()
    relevelQueued = false
    if InCombatLockdown() then return end
    Layout.PublishButtons()
    for f = 1, rt.nfly do if rt.host[f] then Root.Sub("place", f) end end
end

local bindQueued = false
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1)
    if ns.dormant or not ns.started then return end
    if event == "UPDATE_BINDINGS" then
        -- 我們自己每次開合都會觸發（覆蓋綁定）：沒有 flyout、或戰鬥中直接不看（效能審查 M1）。
        -- 戰鬥中玩家改不了綁定（綁定 API 戰鬥中被擋），所以也不必記「脫戰要結算」——記了等於每場戰鬥都整套重排
        if rt.nfly == 0 or InCombatLockdown() then return end
        if bindQueued then return end
        bindQueued = true
        C_Timer.After(0.2, function()
            bindQueued = false
            if not InCombatLockdown() and Layout.KeysChanged() then Layout.All("bindings") end
        end)
    elseif event == "UPDATE_MACROS" then
        A.InvalidateMacros()
        if HasMacros() then Soon(event) end
    elseif event == "CVAR_UPDATE" then
        if arg1 == "enableMouseoverCast" or arg1 == "lockActionBars" then
            C_Timer.After(0, function()
                Root.Guard("globals", function() if ns.profile then Layout.PublishGlobals(ns.profile) end end)
            end)
        end
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        -- 拖技能時格線會把按鈕的層級打亂（地雷 39）；格線事件在拿起動作的流程裡同步派送，當下不做事
        if not InCombatLockdown() and rt.nfly > 0 and not relevelQueued then
            relevelQueued = true
            C_Timer.After(0.2, Relevel)
        end
    elseif event == "PLAYER_LOGOUT" then
        -- 戰鬥中的變動撐過登出與重載（決策 R1-7）：讀回自己框上的屬性、只改 Lua 表
        for f in pairs(rt.dirty) do Layout.Harvest(f, true) end
        Layout.SaveChar(true)
    else
        -- UI 縮放、解析度：沒有 flyout 時不必排（「+」格的方向在拿起東西時現算）
        if rt.nfly > 0 then Soon(event) end
    end
end)

-- 脫戰結算：戰鬥中的結果收尾（讀回內容、拿在手上的判定、失聯的重找）。
-- 走 Root 的 CombatEnded（排在片段狀態 reset 與 pending 結算之後）：pending 裡的整套佈置剛跑過就不重來；
-- 戰鬥中什麼都沒發生（換頁睡醒不算）也不重來（效能審查 M3）
ns.RegisterCallback("OptionsShown", "LayoutHold", function() Layout.SyncHold() end)
ns.RegisterCallback("OptionsHidden", "LayoutHold", function() Layout.SyncHold() end)

ns.RegisterCallback("CombatEnded", "Layout", function(flushed)
    Layout.SyncHold()
    -- 戰鬥中打開、還開著的選單：「點外面就關閉」脫戰才聽得到（審查 1-14）
    if Root.Get("open") and ns.profile and ns.profile.closeOutside then outside:RegisterEvent("GLOBAL_MOUSE_DOWN") end
    -- 戰鬥中宿主格的事件只記格號；這裡比便宜的身分（巨集看名稱），真的換了才算有事（審查 N4：滑鼠指向巨集換圖示不算）
    local slotsChanged = ns.Follow.CombatSlotsChanged()
    if flushed and flushed.layout then return end
    if not ns.profile then return end
    if rt.combatDirty or slotsChanged or next(rt.dirty) or next(ns.Follow.carry) then Layout.All("combat") end
    rt.combatDirty = false
end)

ns.OnStart("layout", function()
    for _, e in ipairs({ "UPDATE_BINDINGS", "UPDATE_MACROS", "CVAR_UPDATE", "PLAYER_LOGOUT",
        "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Exit", function() Soon("editmode") end, Layout)
    end
    -- 切設定檔：自動彈出列先算好新設定檔的內容、再整套重排一次。不靠兩個訂閱者的先後（ns.Fire 用 pairs，
    -- 順序不保證；審查 1-4）——Auto 不自己訂 ProfileChanged，由這裡依序叫
    ns.RegisterCallback("ProfileChanged", "Layout", function()
        if ns.Auto and ns.Auto.OnProfile then ns.Auto.OnProfile() end
        Layout.All("profile")
    end)
end)
