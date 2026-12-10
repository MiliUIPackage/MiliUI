------------------------------------------------------------
-- 從列上拿掉、放回列上（決策 R2-1 的精神，資料模型被 J-2／J-8 取代）
--
-- 彈出列是帳號層的清單（Core/Store.lua）：從列上拿掉＝**這個角色不再用它**，清單裡還在，不會遺失。
-- 會讓這個角色不再用的兩條路，另外記進這個角色的「最近拿掉的」（chars[…].recent，新的在前、最多 Store.RECENT_MAX）：
--   discard    按鈕上的技能被丟掉（Follow 判定，Layout.Resolve 叫）
--   dissolved  拖到只剩一顆而解散（脫戰 Move、戰鬥中片段解散後脫戰讀回）——彈出列的內容留在解散前的樣子（決策 J-8）
-- 自動彈出列不記（它的巨集一放回列上就會被 Auto.Adopt 接回這個角色原本那一份）。
--
-- 怎麼回來
--   /mfly undo、「你的彈出列」頁（沒在用的那一群，最近拿掉的排最上面）：放到列上（Trash.Place）
--   自動接回：只給 discard 的、10 分鐘內、同一個技能再出現在**看得到的**列上、而且這個角色沒有同身分的彈出列在用——
--   接回一次；接回之後又被丟掉的那筆不再自動接（玩家兩次都把它丟掉＝真的不要了）。設定可關（autoBack）。
--
-- 公開函式
--   Trash.Push(fly, why)                      這個角色不再用它、記進最近拿掉的、聊天印一行（含怎麼放回去）
--   Trash.List() → { item… }                  最近拿掉的（新的在前；item = { id, t, why, again?, fly }）
--   Trash.Label(fly) → string                 給玩家看的名字（自訂名稱，沒有就技能名）
--   Trash.Place(fly, place?) → bool           放到列上：開始用它；技能已經在列上就接上，不然拿到游標上（Follow.Place）
--                                             place＝{ fresh?, ask? }（Library 傳，見 Follow.Place）
--   Trash.Restore(i) → bool                   放回第 i 筆最近拿掉的（脫戰）
--   Trash.Undo() → bool                       放回最新的一筆（/mfly undo）
--   Trash.ReturnKeys() → { [Follow.KeyOf] = true }   還能自動接回的（Follow 判斷「這格值不值得整理」用；有快取）
--   Trash.AutoReturn(scan)                    佈置時（Layout.Resolve 之前）：列上出現了就接回
--   Trash.Invalidate()                        「自動接回」開關改了、清單變了
--   Trash.WINDOW                              自動接回的時限（秒）
------------------------------------------------------------
local _, ns = ...

local Trash = {}
ns.Trash = Trash

local A, L = ns.Actions, ns.L
local ipairs, type = ipairs, type

Trash.WINDOW = 600

-- 這次登入自動接回過的（Follow.KeyOf(main)）：它再被丟掉時那筆記成 again，不再自動接回（審查 F3-1：不用含格號的鍵）
local back = {}
local cache, cacheUntil       -- ReturnKeys 的快取與它到期的時間（最早一筆過時限的時候）

local function Now() return (time and time()) or 0 end

local function Invalidate()
    cache, cacheUntil = nil, nil
end
Trash.Invalidate = Invalidate

function Trash.List()
    local st = ns.store
    if not st then return {} end
    local out = {}
    for _, r in ipairs(st:Recent()) do
        out[#out + 1] = { id = r.id, t = r.t, why = r.why, again = r.again, fly = st:Get(r.id) }
    end
    return out
end

function Trash.Label(fly)
    if type(fly.name) == "string" and fly.name ~= "" then return fly.name end
    if fly.auto and ns.Auto then return ns.Auto.Name(fly.auto) end
    return ns.Secret.PlainText(A.Name(fly.main)) or "?"
end

local function Eligible(p, item, now)
    return p and p.autoBack ~= false and item.why == "discard" and not item.again and now - item.t <= Trash.WINDOW
end

function Trash.Push(fly, why)
    local st = ns.store
    if not st then return end
    local key = ns.Follow.KeyOf(fly.main) or ""
    local now = Now()
    -- 自動彈出列不記（決策 J-5）：直接不再用
    if fly.auto then st:Drop(fly); return end
    st:Drop(fly, why, now, back[key])
    back[key] = nil
    Invalidate()
    local item = { why = why, t = now, again = nil }
    local label, n = Trash.Label(fly), #fly.entries
    if Eligible(ns.profile, item, now) then
        ns.Print(L["Took the flyout on %s (%d icons) off your bars. Put the spell back on a bar within 10 minutes to bring it back, or type /mfly undo."]:format(label, n))
    else
        ns.Print(L["Took the flyout on %s (%d icons) off your bars. It's still in Your flyouts; type /mfly undo to put it back."]:format(label, n))
    end
    if ns.Diag then ns.Diag.Note("removed", why .. " " .. fly.main.kind .. " n=" .. n) end
    ns.Fire("TrashChanged")
end

function Trash.ReturnKeys()
    local now = Now()
    if cache and (not cacheUntil or now <= cacheUntil) then return cache end
    cache, cacheUntil = {}, nil
    local p = ns.profile
    for _, item in ipairs(Trash.List()) do
        if item.fly and Eligible(p, item, now) then
            local k = ns.Follow.KeyOf(item.fly.main)
            if k then cache[k] = true end
            local until_ = item.t + Trash.WINDOW
            if not cacheUntil or until_ < cacheUntil then cacheUntil = until_ end
        end
    end
    return cache
end

-- 同身分比的是 main（Follow.KeyOf），不比主列格號：這個角色已經有同一個技能的彈出列在用，再接回一個就是重複（審查 F3-1）
local function HasFly(key)
    for _, fly in ipairs(ns.Store.Active()) do
        if ns.Follow.KeyOf(fly.main) == key then return true end
    end
    return false
end

-- 看得到的那幾顆裡有沒有放著它（只放在藏起來的列上不算「回到列上」，同丟棄的判定，地雷 15）
local function Shown(cands)
    for _, c in ipairs(cands or {}) do
        if c.shown then return true end
    end
    return false
end

-- 佈置中途（Layout.Resolve 之前、脫戰）：還能自動接回的，它的技能又出現在看得到的列上了就接回。
-- 主列格號、宿主框名不帶：照放的那一格重新認
function Trash.AutoReturn(scan)
    local st = ns.store
    if not st then return end
    local keys = Trash.ReturnKeys()
    if not next(keys) then return end
    local now = Now()
    local list = Trash.List()
    for i = #list, 1, -1 do
        local item = list[i]
        local k = item.fly and Eligible(ns.profile, item, now) and ns.Follow.KeyOf(item.fly.main)
        if k and Shown(scan[k]) and not HasFly(k) then
            st:Add(item.id)
            Invalidate()
            back[k] = true
            local fly = item.fly
            ns.Print(L["The flyout on %s is back. To remove it for good, take it off the bar again."]:format(Trash.Label(fly)))
            if ns.Feedback then ns.Layout.Later(function() ns.Feedback.Done(fly, "new") end) end
            ns.Fire("TrashChanged")
        end
    end
end

-- 放到列上（決策 J-10）：開始用 → 整套佈置（技能已經在看得到的按鈕上就直接接上）→ 沒接上就把 main 拿到游標上，
-- 交給 Follow 當成拿在手上判定（放成＝接上；沒放成：這次才開始用的當作沒發生）
function Trash.Place(fly, place)
    local st = ns.store
    if not (st and fly) then return false end
    if InCombatLockdown() then
        ns.Warn(L["Can't change settings during combat"])
        return false
    end
    -- 游標上已經有東西（例：上一個拉出來的還沒放）：講真正的原因、什麼都不動（決策 K-13）
    if A.CursorKind() then
        ns.Warn(L["Your cursor is already holding something. Put it on a bar or clear it first."])
        return false
    end
    place = place or {}
    if not st:UseOf(fly) then
        -- 拿掉時在主快捷列：那一格現在還放著它就沿用格號（別頁或變形中，Follow 掃不到目前這頁以外的格子；審查 F3-5）
        local r, fields = st:RecentOf(fly)
        if r and r.slot then
            local e = A.FromAction(r.slot)
            if e and ns.Follow.KeyOf(e) == ns.Follow.KeyOf(fly.main) then fields = { slot = r.slot } end
        end
        -- 還沒放成：使用記錄帶 pend（存檔；重載時登入清洗退掉）、最近拿掉的那筆先留著（決策 K-1、K-4）
        if not st:Add(fly.id, fields, { temp = place.temp or nil, ask = place.ask }) then return false end
        place.fresh = true
    end
    Invalidate()
    ns.Fire("TrashChanged")
    ns.Layout.All("place")
    local f = ns.Layout.IndexOf(fly)
    local why = f and ns.Layout.rt.why[f]
    local host = f and ns.Root.Get("host" .. f)
    local b = host and _G[host]
    if f and ((b and b:IsVisible()) or why == "asleep") then
        st:Settle(fly)
        if ns.Feedback then ns.Feedback.Done(fly, "new") end
        ns.Fire("Placed", fly, place)
        return true
    end
    if not A.Pickup(fly.main) then
        -- 主動作這個角色拿不起來：這次才開始用的退掉（最近拿掉的那筆原樣、為這次複製的整筆刪；決策 K-1）
        if place.fresh then st:Unplace(fly); ns.Layout.All("place") end
        ns.Warn(L["Couldn't pick up its main action, so it can't go on your bars."])
        return false
    end
    ns.Follow.Place(fly, place)
    ns.Print(L["It's on your cursor now: put it on an action bar."])
    return true
end

function Trash.Restore(i)
    local item = Trash.List()[i]
    if not (item and item.fly) then return false end
    local ok = Trash.Place(item.fly)
    if ok then ns.Print(L["Restored the flyout on %s."]:format(Trash.Label(item.fly))) end
    return ok
end

function Trash.Undo()
    if #Trash.List() == 0 then
        ns.Print(L["Nothing to bring back."])
        return false
    end
    return Trash.Restore(1)
end
