------------------------------------------------------------
-- 追蹤模式（決策 R2-4）：/mfly trace 開關、/mfly trace show 看記錄
--
-- 目的：第一次實機若「按住放開不關」「巨集彈出列掛不上」「第一次點擊被吃掉」，使用者貼出這份記錄就能判斷是哪個
-- 引擎假設不成立（DESIGN §5.5）。所以記的是「實際收到的事件序列」與「片段與插件各自看到的狀態」：
--   片段側  每個殼開頭讀一次 root 的 trace 屬性，開著才 CallMethod("OnTrace", 殼名, …)：哪個框、哪個按鍵名、down／up、
--           片段算的動作格身分（受限版 GetActionInfo）、entry 的身分與施放種類、bind 綁了幾個鍵、page 算的頁碼…
--   插件側  同一筆再補插件看到的：open／held／hkey／carry／setdown 等跨呼叫狀態、插件側（不受限）的動作格身分與
--           發佈的 lead、選單上那一格插件以為是什麼；另外聽全域滑鼠按下放開、游標、動作格、進出戰鬥、開合與掛卸
-- 記錄是環狀緩衝（MAX 行），只在記憶體；開關跨重載保留（db.trace），重載後的第一下點擊也追得到。
-- **不含角色名與伺服器**：只有框名、鍵名、法術／物品／巨集編號。
--
-- ⚠ 關著時零成本：片段多讀一個屬性就早退；插件側一個接收者、一個事件都不留（Root.Off、UnregisterAllEvents）。
-- ⚠ 接收者跑在片段執行中途：只讀屬性、只記字串，不動任何屬性（同 DESIGN §5.4）。
--
-- 公開函式
--   Trace.on                     開著沒
--   Trace.Start(silent?) → bool  打開（脫戰；戰鬥中改不了 root 的屬性）
--   Trace.Stop()
--   Trace.Lines() → { 行… }      表頭（版本、遊戲設定、綁定摘要）＋記錄；設定視窗「關於」頁的複製框也放這份
--   Trace.Add(text)              記一行（其他模組要補記也走這裡；關著時什麼都不做）
--   Trace.MAX
------------------------------------------------------------
local _, ns = ...

local Trace = {}
ns.Trace = Trace

local Root, Secret = ns.Root, ns.Secret
local format, tostring, type = string.format, tostring, type

Trace.MAX = 400
Trace.on = false

local buf, head, count = {}, 0, 0
local t0 = 0

local function S(v)
    if v == nil then return "-" end
    if Secret.IsSecret(v) then return "<secret>" end
    if v == true then return "1" end
    if v == false then return "0" end
    return tostring(v)
end

function Trace.Add(text)
    if not Trace.on then return end
    head = head % Trace.MAX + 1
    buf[head] = format("%7.2f %s", (GetTime and GetTime() or 0) - t0, text)
    if count < Trace.MAX then count = count + 1 end
end

-- 跨呼叫狀態一次寫成一段（片段剛改完、還沒交還的當下）
local function State()
    return format("open=%s held=%s/%s carry=%s sd=%s ate=%s sus=%s armed=%s", S(Root.Get("open")), S(Root.Get("st-held")),
        S(Root.Get("st-hkey")), S(Root.Get("st-carry")), S(Root.Get("st-setdown")), S(Root.Get("st-ate")),
        S(Root.Get("st-sus")), S(Root.Get("st-armed")))
end

-- 插件側（不受限）看到的動作格身分
local function PluginIdent(slot)
    if not (slot and GetActionInfo) then return "-" end
    local k, id, sub = GetActionInfo(slot)
    return S(ns.Layout.LeadOf(Secret.PlainText(k), Secret.PlainNumber(id) or Secret.PlainText(id), Secret.PlainText(sub)))
end

-- 選單上第 i 格插件以為是什麼
local function PluginEntry(name)
    local f, i = string.match(name or "", "(%d+)_(%d+)$")
    f, i = tonumber(f), tonumber(i)
    local fly = f and ns.Layout.rt.fly[f]
    local orig = fly and (ns.Layout.rt.vis[f] or {})[i]
    local e = orig and fly.entries[orig]
    return e and ns.Layout.IdentOf(e) or "-"
end

local SHELL = {}
SHELL.host = function(name, button, down, slot, sid)
    local f = Root.Get("host-" .. name)
    -- id＝帳號層清單的編號（決策 J-1；f 只是這個角色這次佈置的順序）
    local fly = f and ns.Layout.rt.fly[f]
    return format("host %s %s %s slot=%s snippet=%s plugin=%s f=%s id=%s lead=%s | %s", S(name), S(button), down and "down" or "up",
        S(slot), S(sid), PluginIdent(slot), S(f), S(fly and fly.id), S(f and Root.Get("lead" .. f)), State())
end
SHELL.hostpost = function(name, message, down, moved, carry)
    return format("  host-post %s msg=%s %s moved=%s carry=%s", S(name), S(message), down and "down" or "up", S(moved), S(carry))
end
SHELL.grip = function(name, button, down, held, hkey)
    return format("grip %s %s %s held=%s/%s | %s", S(name), S(button), down and "down" or "up", S(held), S(hkey), State())
end
SHELL.entry = function(name, button, down, ident, kind, held, armed)
    return format("entry %s %s %s snippet=%s type=%s plugin=%s held=%s armed=%s | %s", S(name), S(button),
        down and "down" or "up", S(ident), S(kind), PluginEntry(name), S(held), S(armed), State())
end
SHELL.entrypost = function(name, message, down, held)
    return format("  entry-post %s msg=%s %s held=%s", S(name), S(message), down and "down" or "up", S(held))
end
SHELL.bind = function(a, b, open, held, hkey)
    if a == "petbattle" then return "  bind: petbattle (nothing bound)" end
    return format("  bind: hostKeys=%s pickKeys=%s open=%s held=%s/%s", S(a), S(b), S(open), S(held), S(hkey))
end
SHELL.page = function(p, pb, nb, changed)
    return format("page %s petbattle=%s nobars=%s changed=%s", S(p), S(pb), S(nb), S(changed))
end
SHELL.settle = function(name, id, g, c, moved)
    return format("  settle %s ident=%s hosted=%s carry=%s moved=%s", S(name), S(id), S(g), S(c), S(moved))
end

local function OnTrace(kind, ...)
    local fn = SHELL[kind]
    if fn then
        Trace.Add(fn(...))
    else
        local parts = { "shell", S(kind) }
        for i = 1, select("#", ...) do parts[#parts + 1] = S((select(i, ...))) end
        Trace.Add(table.concat(parts, " "))
    end
end

-- 插件側的回呼（開合、掛卸、內容變動、拒收、施放）
local RECV = {
    OnTrace = OnTrace,
    OnOpen = function(f) Trace.Add("  -> open " .. S(f)) end,
    OnShut = function(f) Trace.Add("  -> shut " .. S(f)) end,
    OnHome = function(f, name) Trace.Add("  -> home " .. S(f) .. " " .. S(name)) end,
    OnUnhome = function(f, name, why) Trace.Add("  -> unhome " .. S(f) .. " " .. S(name) .. " " .. S(why)) end,
    OnChanged = function(f, why, i) Trace.Add("  -> changed " .. S(f) .. " " .. S(why) .. " " .. S(i)) end,
    OnRefused = function(f, why) Trace.Add("  -> refused " .. S(f) .. " " .. S(why)) end,
    OnPicked = function(f, i) Trace.Add("  -> picked " .. S(f) .. " #" .. S(i)) end,
}

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, a1)
    if event == "GLOBAL_MOUSE_DOWN" or event == "GLOBAL_MOUSE_UP" then
        Trace.Add((event == "GLOBAL_MOUSE_DOWN" and "mouse down " or "mouse up ") .. S(a1))
    elseif event == "CURSOR_CHANGED" then
        Trace.Add("cursor " .. S(ns.Actions.CursorKind()))
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        Trace.Add("slot " .. S(a1) .. " " .. PluginIdent(a1))
    elseif event == "PLAYER_REGEN_DISABLED" then
        Trace.Add("combat on")
    elseif event == "PLAYER_REGEN_ENABLED" then
        Trace.Add("combat off")
    end
end)
local EVENTS = { "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP", "CURSOR_CHANGED", "ACTIONBAR_SLOT_CHANGED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

function Trace.Start(silent)
    if Trace.on then return true end
    if not Root.frame or InCombatLockdown() then
        if not silent then ns.Warn(ns.L["Can't change settings during combat"]) end
        return false
    end
    Trace.on = true
    if ns.db then ns.db.trace = true end
    wipe(buf); head, count = 0, 0
    t0 = GetTime and GetTime() or 0
    for m, fn in pairs(RECV) do Root.On(m, fn) end
    for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
    Root.Set("trace", true)
    Trace.Add("trace on")
    if not silent then ns.Print(ns.L["Trace is on. Do what goes wrong, then type /mfly trace show."]) end
    return true
end

function Trace.Stop()
    if not Trace.on then return end
    if InCombatLockdown() then
        ns.Warn(ns.L["Can't change settings during combat"])
        return
    end
    Trace.Add("trace off")
    Trace.on = false
    if ns.db then ns.db.trace = false end
    for m, fn in pairs(RECV) do Root.Off(m, fn) end
    ev:UnregisterAllEvents()
    Root.Set("trace", nil)
    ns.Print(ns.L["Trace is off. What it recorded stays until you turn it on again or reload."])
end

local function CVar(name)
    local v = C_CVar and C_CVar.GetCVar and Secret.SafeCall(C_CVar.GetCVar, name)
    return S(Secret.PlainText(v))
end

function Trace.Lines()
    local out = {}
    local version, build = "?", "?"
    if GetBuildInfo then version, build = GetBuildInfo() end
    out[1] = format("MiliUI_Flyouts trace  v%s  game %s (%s)  %s  keyDown=%s heldSpell=%s locked=%s  lines=%d%s",
        S(ns.VERSION), S(version), S(build), GetLocale and GetLocale() or "?", CVar("ActionButtonUseKeyDown"),
        CVar("ActionButtonUseKeyHeldSpell"), S(ns.Bars.Locked()), count, Trace.on and "" or "  (off)")
    -- 綁定摘要：每個掛著的宿主與它的鍵、開著的那個的挑選鍵計畫
    if Root.frame then
        for f = 1, ns.Layout.rt.nfly do
            local name = Root.Get("host" .. f)
            out[#out + 1] = format("  #%d host=%s keys=%s count=%s lead=%s", f, S(name), S(name and Root.Get("bkeys-" .. name)),
                S(Root.Get("count" .. f)), S(Root.Get("lead" .. f)))
        end
        local open = Root.Get("open")
        if open then
            local keys = {}
            for j = 1, Root.Get("pkn" .. open) or 0 do
                keys[#keys + 1] = S(Root.Get("pk" .. open .. "_" .. j)) .. ">" .. S(Root.Get("pe" .. open .. "_" .. j))
            end
            out[#out + 1] = "  pick keys: " .. table.concat(keys, " ")
        end
    end
    local start = (count < Trace.MAX) and 1 or (head % Trace.MAX + 1)
    for k = 0, count - 1 do
        out[#out + 1] = buf[(start - 1 + k) % Trace.MAX + 1]
    end
    return out
end

function Trace.Show()
    if count == 0 then
        ns.Print(ns.L["The trace is empty. Type /mfly trace to turn it on first."])
        return
    end
    ns.Print(ns.L["%d trace lines are in /mfly > About, ready to copy."]:format(count))
    ns.OpenOptions("about")
end

function Trace.HasLines() return count > 0 end

ns.OnStart("ui", function()
    if ns.db and ns.db.trace then Trace.Start(true) end
end)
