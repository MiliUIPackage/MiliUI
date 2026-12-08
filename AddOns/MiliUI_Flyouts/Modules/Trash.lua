------------------------------------------------------------
-- 最近移除（決策 R2-1）：彈出列不再無聲消失
--
-- 新手最直覺的動作是把技能直接放到按鈕上——遊戲原生的替換把原本的技能換到游標上，右鍵一丟，整個彈出列
-- （12 顆內容、自己的鍵、名稱、圖示、方向）就沒了。所以「會讓彈出列消失」的三條路都改成先進每設定檔的清單：
--   discard    按鈕上的技能被丟掉（Follow 判定，Layout.Resolve 叫）
--   dissolved  拖到只剩一顆而解散（脫戰 Move、戰鬥中片段解散後脫戰讀回、存檔讀回後壞到不能用）
-- 刻意不進的：重置設定檔、刪自訂組合（都有確認框，玩家明說了「刪」）；自動彈出列（它的巨集一放回列上就會
-- 被 Auto.Adopt 重新認回來，內容本來就是插件填的，沒有玩家資料會丟）。
--
-- 怎麼回來
--   /mfly undo、設定視窗「一般」頁的清單：任何時候都能還原（清單有上限，最舊的會被擠掉）
--   自動接回：只給 discard 的、10 分鐘內、同一個技能再出現在列上、而且設定檔裡沒有同身分的彈出列——接回一次；
--   接回之後又被丟掉的那筆不再自動接（玩家兩次都把它丟掉＝真的不要了，不陰魂不散）。設定可關（autoBack）。
--
-- 存檔小：每筆只存 flyout 的資料（跟設定檔裡的同一個形狀）＋時間與原因；最多 DB.TRASH_MAX 筆。
--
-- 公開函式
--   Trash.Copy(fly) → fly                    只拷玩家資料（main、entries 含鍵、形狀、名稱、圖示、提示…）
--   Trash.Push(fly, why)                      進清單、聊天印一行（含怎麼還原）
--   Trash.List() → { item… }                  目前設定檔的清單（新的在前；item = { fly, t, why, again? }）
--   Trash.Label(fly) → string                 給玩家看的名字（自訂名稱，沒有就技能名）
--   Trash.Restore(i) → bool                   還原第 i 筆（脫戰）；技能不在列上就拿到游標上
--   Trash.Undo() → bool                       還原最新的一筆（/mfly undo）
--   Trash.ReturnKeys() → { [Follow.KeyOf] = true }   還能自動接回的（Follow 判斷「這格值不值得整理」用；有快取）
--   Trash.AutoReturn(p, scan)                 佈置時（Layout.Resolve 之前）：列上出現了就接回
--   Trash.WINDOW                              自動接回的時限（秒）
------------------------------------------------------------
local _, ns = ...

local Trash = {}
ns.Trash = Trash

local Model, A, L = ns.Model, ns.Actions, ns.L
local ipairs, type, tostring = ipairs, type, tostring

Trash.WINDOW = 600

-- 這次登入自動接回過的（Follow.KeyOf(main)）：它再被丟掉時那筆記成 again，不再自動接回。
-- 不用 FlyKey：接回時主列格號清掉、放上主快捷列又記上新的格號，FlyKey 會變，用它當鍵會認不出「接回過」
-- 而無限自動接回（審查 F3-1）
local back = {}
local cache, cacheUntil       -- ReturnKeys 的快取與它到期的時間（最早一筆過時限的時候）

local function Now() return (time and time()) or 0 end

local function Invalidate()
    cache, cacheUntil = nil, nil
end
Trash.Invalidate = Invalidate      -- 設定頁改了「自動接回」時叫

local FIELDS = { "slot", "name", "icon", "tipMode", "tip", "hostIcon", "showLast" }

function Trash.Copy(fly)
    local out = { main = Model.Copy(fly.main), entries = {} }
    for i, e in ipairs(fly.entries or {}) do out.entries[i] = Model.Copy(e, true) end
    for _, k in ipairs(FIELDS) do out[k] = fly[k] end
    if type(fly.shape) == "table" then out.shape = { side = fly.shape.side, run = fly.shape.run, mid = fly.shape.mid } end
    if fly.first then out.first = Model.Copy(fly.first) end
    return out
end

function Trash.List()
    local p = ns.profile
    return p and p.trash or {}
end

function Trash.Label(fly)
    if type(fly.name) == "string" and fly.name ~= "" then return fly.name end
    return ns.Secret.PlainText(A.Name(fly.main)) or "?"
end

local function Eligible(p, item, now)
    return p.autoBack ~= false and item.why == "discard" and not item.again and now - item.t <= Trash.WINDOW
end

function Trash.Push(fly, why)
    local p = ns.profile
    if not p or fly.auto then return end
    local key = ns.Follow.KeyOf(fly.main) or ""
    local item = { fly = Trash.Copy(fly), t = Now(), why = why, again = back[key] or nil }
    back[key] = nil
    p.trash = p.trash or {}
    table.insert(p.trash, 1, item)
    while #p.trash > ns.DB.TRASH_MAX do table.remove(p.trash) end
    Invalidate()
    local label, n = Trash.Label(fly), #fly.entries
    if Eligible(p, item, item.t) then
        ns.Print(L["Removed the flyout on %s (%d icons). Put it back on an action bar within 10 minutes to bring it back, or type /mfly undo."]:format(label, n))
    else
        ns.Print(L["Removed the flyout on %s (%d icons). Type /mfly undo to bring it back."]:format(label, n))
    end
    if ns.Diag then ns.Diag.Note("removed", why .. " " .. fly.main.kind .. " n=" .. n) end
    ns.Fire("TrashChanged")
end

function Trash.ReturnKeys()
    local now = Now()
    if cache and (not cacheUntil or now <= cacheUntil) then return cache end
    cache, cacheUntil = {}, nil
    local p = ns.profile
    if p and p.trash then
        for _, item in ipairs(p.trash) do
            if Eligible(p, item, now) then
                local k = ns.Follow.KeyOf(item.fly.main)
                if k then cache[k] = true end
                local until_ = item.t + Trash.WINDOW
                if not cacheUntil or until_ < cacheUntil then cacheUntil = until_ end
            end
        end
    end
    return cache
end

-- 同身分比的是 main（Follow.KeyOf），不比主列格號：同一個技能已經有彈出列，再接回一個就是重複（審查 F3-1）
local function HasFly(p, key)
    for _, fly in ipairs(p.flyouts) do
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

-- 主列格號那一格現在還放著它的 main（例：解散後換到別頁、變形中才還原）
local function HoldsMain(fly)
    local e = fly.slot and A.FromAction(fly.slot)
    return e ~= nil and ns.Follow.KeyOf(e) == ns.Follow.KeyOf(fly.main)
end

-- 放回設定檔：主列格號清掉，讓 Follow 照它現在在哪重新認（放到主快捷列會再記上那一頁的格號）。
-- keep（手動還原）：那一格還放著它就留著——清掉的話，不在目前這一頁的主列格子掃不到，會被當成不在列上、
-- 把技能拿到游標上（審查 F3-5）。自動接回不留：它是「放回列上」才觸發的，照放的那一格重新認
local function Insert(p, i, keep)
    local item = table.remove(p.trash, i)
    if #p.trash == 0 then p.trash = nil end
    Invalidate()
    local fly = item.fly
    if not (keep and HoldsMain(fly)) then fly.slot = nil end
    p.flyouts[#p.flyouts + 1] = fly
    ns.Fire("TrashChanged")
    return fly
end

-- 佈置中途（Layout.Resolve 之前、脫戰）：還能自動接回的，它的技能又出現在列上了就接回
function Trash.AutoReturn(p, scan)
    if not p.trash then return end
    local keys = Trash.ReturnKeys()
    if not next(keys) then return end
    local now = Now()
    for i = #p.trash, 1, -1 do
        local item = p.trash[i]
        local k = Eligible(p, item, now) and ns.Follow.KeyOf(item.fly.main)
        if k and Shown(scan[k]) and not HasFly(p, k) then
            local fly = Insert(p, i)
            back[k] = true
            ns.Print(L["The flyout on %s is back. To remove it for good, take it off the bar again."]:format(Trash.Label(fly)))
            if ns.Feedback then ns.Layout.Later(function() ns.Feedback.Done(fly, "new") end) end
        end
    end
end

function Trash.Restore(i)
    local p = ns.profile
    local item = p and p.trash and p.trash[i]
    if not item then return false end
    if InCombatLockdown() then
        ns.Warn(L["Can't change settings during combat"])
        return false
    end
    local fly = Insert(p, i, true)
    ns.Layout.All("restore")
    local f = ns.Layout.IndexOf(fly)
    local why = f and ns.Layout.rt.why[f]
    ns.Print(L["Restored the flyout on %s."]:format(Trash.Label(fly)))
    if f and (ns.Root.Get("host" .. f) or why == "asleep") then
        if ns.Feedback then ns.Feedback.Done(fly, "new") end
    elseif not A.CursorKind() and A.Pickup(fly.main) then
        -- 技能不在任何列上：拿到游標上，點一格就放好（放上去之後 Follow 照失聯的規則掛回）
        ns.Print(L["It's on your cursor now: put it on an action bar."])
    else
        ns.Print(L["Put it on an action bar to use it."])
    end
    return true
end

function Trash.Undo()
    if #Trash.List() == 0 then
        ns.Print(L["Nothing to bring back."])
        return false
    end
    return Trash.Restore(1)
end

ns.RegisterCallback("ProfileChanged", "Trash", function()
    wipe(back)
    Invalidate()
end)
