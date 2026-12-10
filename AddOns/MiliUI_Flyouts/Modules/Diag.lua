------------------------------------------------------------
-- 診斷：/mfly debug 的全文、被擋動作監看、跨登入的小記錄（DESIGN §6.7）
--
-- 這支插件的毛病多半是「不報錯但畫面不對」（宿主沒掛上、鍵沒綁、戰鬥中加入沒寫回），事後重現不了，
-- 所以：被擋的動作與幾件關鍵事件記進 SavedVariables（db.diag，最近 60 行），/mfly debug 把現況與記錄一起交出來。
--
-- ⚠ 隱私：輸出**不含角色名與伺服器**——設定檔只寫種類（own／class／default／custom），不寫名稱
--   （角色自己的那份就叫「名字 - 伺服器」，自訂名稱也可能是玩家打的任何字）；不印可能是秘密的值。
--   診斷字串不進語系檔（開發用，套組慣例）。
--
-- 公開函式
--   Diag.Note(kind, text)        記一行（跟上一行相同只累計次數）；存進 db.diag
--   Diag.Lines() → { 行… }       /mfly debug 的全文（設定視窗「關於」頁的複製框也用這份）
--   Diag.Summary() → 一行        聊天框印的摘要
--   Diag.blocked                 這次登入被擋的動作 { { t, what, func, combat }… }（記憶體）
------------------------------------------------------------
local ADDON, ns = ...

local Diag = {}
ns.Diag = Diag

local MAX_NOTES = 60
local MAX_BLOCKED = 20
Diag.blocked = {}

local function Store()
    local db = ns.db
    if not db then return nil end
    if type(db.diag) ~= "table" then db.diag = {} end
    return db.diag
end

function Diag.Note(kind, text)
    local list = Store()
    if not list then return end
    local line = tostring(kind) .. ": " .. tostring(text)
    local last = list[#list]
    if last and last.line == line then
        last.n = (last.n or 1) + 1
        return
    end
    list[#list + 1] = { line = line, t = (time and time()) or 0 }
    while #list > MAX_NOTES do table.remove(list, 1) end
end

------------------------------------------------------------
-- 被擋動作：只記點名我們的（共用層 Errors 也會印一行，這裡多記時間與戰鬥狀態，並存進記錄）
------------------------------------------------------------
local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_ACTION_BLOCKED")
watch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
watch:SetScript("OnEvent", function(_, event, addonName, func)
    if addonName ~= ADDON then return end
    local combat = InCombatLockdown() and true or false
    local rec = { t = GetTime and GetTime() or 0, what = event == "ADDON_ACTION_FORBIDDEN" and "FORBIDDEN" or "BLOCKED",
                  func = tostring(func), combat = combat }
    local b = Diag.blocked
    b[#b + 1] = rec
    while #b > MAX_BLOCKED do table.remove(b, 1) end
    Diag.Note(rec.what, rec.func .. (combat and " (combat)" or ""))
end)

------------------------------------------------------------
-- 全文
------------------------------------------------------------
local function ProfileKind(mgr)
    local name = mgr:ActiveName()
    if name == mgr.env.charName() then return "own" end
    if name == mgr.env.className() then return "class" end
    if name == ns.Profiles.DEFAULT then return "default" end
    return "custom"
end

local NON_DEFAULT_SKIP = { flyouts = true }

local function Changed(p)
    local def = ns.DB.ProfileDefaults()
    local out = {}
    for k, v in pairs(p) do
        if not NON_DEFAULT_SKIP[k] then
            if type(v) == "table" then
                if k == "spotKeys" then out[#out + 1] = "spotKeys" end
            elseif def[k] ~= v then
                out[#out + 1] = k .. "=" .. tostring(v)
            end
        end
    end
    table.sort(out)
    return table.concat(out, " ")
end

-- 主列格號（這個角色的使用記錄）；同步的人數（不印角色名，§6.14）
local function SlotText(fly)
    local slot = ns.Layout.SlotOf(fly)
    return slot and ("  slot=" .. slot) or ""
end

local function Users(fly)
    local n = ns.store and #ns.store:Users(fly.id) or 0
    return n > 1 and ("  sync=" .. n) or ""
end

local function FlyLine(f, fly)
    local Root, rt = ns.Root, ns.Layout.rt
    local kinds, own = {}, 0
    for _, e in ipairs(fly.entries) do
        kinds[e.kind] = (kinds[e.kind] or 0) + 1
        if e.key then own = own + 1 end
    end
    local parts = {}
    for k, n in pairs(kinds) do parts[#parts + 1] = k .. "×" .. n end
    table.sort(parts)
    local host = Root.Get("host" .. f)
    return ("  %d. id=%s%s  main=%s  [%s]  shown=%s/%d  host=%s  why=%s  shape=%s  ownKeys=%d%s%s%s"):format(
        f, tostring(fly.id), Users(fly), fly.main.kind, table.concat(parts, " "), tostring(Root.Get("count" .. f) or 0), #fly.entries,
        tostring(host or "-"), tostring(rt.why[f] or "-"), tostring(Root.Get("shape" .. f) or "auto"), own,
        fly.auto and ("  auto=" .. fly.auto) or "", SlotText(fly),
        Root.Get("open") == f and "  OPEN" or "")
end

function Diag.Lines()
    local out = {}
    local function add(s) out[#out + 1] = s end
    local version, build, _, iface = "?", "?", nil, "?"
    if GetBuildInfo then version, build, _, iface = GetBuildInfo() end
    add(("MiliUI_Flyouts v%s  game %s (%s) iface %s  %s%s%s"):format(ns.VERSION, tostring(version), tostring(build),
        tostring(iface), GetLocale and GetLocale() or "?", ns.IS_FOREVER and "  forever" or "",
        ns.dormant and "  DORMANT" or ""))
    local w, h = 0, 0
    if GetPhysicalScreenSize then w, h = GetPhysicalScreenSize() end
    add(("screen %sx%s  uiScale %.2f  combat=%s  class=%s  level=%s"):format(tostring(w), tostring(h),
        UIParent and UIParent:GetEffectiveScale() or 0, tostring(InCombatLockdown() and true or false),
        tostring(ns.playerClass), tostring(ns.Secret.PlainNumber(UnitLevel and UnitLevel("player")) or "?")))
    if ns.dormant then return out end
    local mgr = ns.Profiles and ns.Profiles.mgr
    local p = ns.profile
    if mgr and p then
        local count = 0
        for _ in pairs(ns.db.profiles) do count = count + 1 end
        add(("profile=%s (%d total)  flyouts=%d  mixes=%d  hints=%s  barsLocked=%s"):format(ProfileKind(mgr), count,
            #ns.Store.Active(), #ns.db.mixes.list, tostring(ns.db.hints), tostring(ns.Bars.Locked())))
        add("changed: " .. (Changed(p) ~= "" and Changed(p) or "(defaults)"))
    end
    if not ns.Root or not ns.Root.frame then
        add("secure root not built")
        return out
    end
    local Root = ns.Root
    add(("ready=%s  pools=%d  open=%s  pager=%s  binding=%s"):format(tostring(ns.ready), ns.Frames.count,
        tostring(Root.Get("open")), tostring(ns.Pager.driver), tostring(Root.Get("binding"))))
    if p then
        local total, synced = 0, 0
        for id in pairs(ns.db.flyouts or {}) do
            total = total + 1
            if ns.store and ns.store:Synced(id) then synced = synced + 1 end
        end
        add(("list: %d in account  %d synced  %d not used here  recent=%d"):format(total, synced,
            total - #ns.Store.Active(), ns.Trash and #ns.Trash.List() or 0))
        for f, fly in ipairs(ns.Store.Active()) do add(FlyLine(f, fly)) end
    end
    local bad, total, failed = 0, 0, {}
    for key, ok in pairs(Root.wraps) do
        total = total + 1
        if not ok then bad = bad + 1; failed[#failed + 1] = key end
    end
    table.sort(failed)
    add(("wraps: %d ok, %d failed%s"):format(total - bad, bad, bad > 0 and (" (" .. table.concat(failed, ", ") .. ")") or ""))
    local pend = Root.Pending()
    add("pending: " .. (#pend > 0 and table.concat(pend, ", ") or "-"))
    local carried = 0
    for _ in pairs(ns.Follow.carry) do carried = carried + 1 end
    if carried > 0 then add("carried: " .. carried) end
    local open = Root.Get("open")
    if open then
        local keys = {}
        for j = 1, Root.Get("pkn" .. open) or 0 do
            keys[#keys + 1] = tostring(Root.Get("pk" .. open .. "_" .. j)) .. ">" .. tostring(Root.Get("pe" .. open .. "_" .. j))
        end
        add("pick keys: " .. table.concat(keys, " "))
    end
    add("blocked this session: " .. #Diag.blocked)
    for _, b in ipairs(Diag.blocked) do
        add(("  %.1f %s %s%s"):format(b.t, b.what, b.func, b.combat and " (combat)" or ""))
    end
    add("errors: " .. #ns.errors)
    for i, err in ipairs(ns.errors) do add(("  %d. %s"):format(i, err)) end
    local notes = Store() or {}
    add("log: " .. #notes)
    for _, n in ipairs(notes) do
        add("  " .. (date and date("%m-%d %H:%M", n.t) or tostring(n.t)) .. " " .. n.line .. ((n.n or 1) > 1 and (" ×" .. n.n) or ""))
    end
    return out
end

function Diag.Summary()
    local p = ns.profile
    local pend = ns.Root and ns.Root.frame and #ns.Root.Pending() or 0
    return ("v%s  flyouts=%d  pending=%d  blocked=%d  errors=%d%s"):format(ns.VERSION, p and #ns.Store.Active() or 0, pend,
        #Diag.blocked, #ns.errors, ns.dormant and "  DORMANT" or "")
end

-- 戰鬥中排隊的事有沒有結算（「戰鬥中加入的東西脫戰後不見了」之類的回報要看這個）
ns.RegisterCallback("CombatEnded", "Diag", function(flushed)
    if not flushed then return end
    local keys = {}
    for k in pairs(flushed) do keys[#keys + 1] = tostring(k) end
    if #keys > 0 then
        table.sort(keys)
        Diag.Note("flushed", table.concat(keys, ","))
    end
end)
