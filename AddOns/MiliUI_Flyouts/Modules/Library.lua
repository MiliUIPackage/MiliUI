------------------------------------------------------------
-- 「你的彈出列」的資料與操作（頁面 Options/Tab_Flyouts.lua、右鍵視窗的同步那一列 Options/SyncBox.lua、
-- 放下後的小框 Options/SyncPrompt.lua 都只畫這裡給的東西；決策 J-10～J-14）
--
-- 資料在 Core/Store.lua（帳號層清單＋每角色的使用記錄）。這支把它整理成「一列一筆」：狀態、誰在同步、能不能放到列上，
-- 並包住每一種操作的閘（戰鬥中、這個角色用不了、已經在用）與之後的重排與廣播。
--
-- 廣播：LibraryChanged（任何操作之後；頁面開著就重畫）、PromptChanged（放下後的小框出現／收掉）
--
-- 公開
--   Library.PROMPT_SECS                          放下後的小框幾秒沒選就收掉（＝獨立）
--   Library.Chars() → { { key, me, name, count }… }   第一筆一定是這個角色；其後是存檔裡有彈出列的其他角色
--   Library.Rows(key?) → { row… }                某個角色的彈出列（沒給＝這個角色）
--        row = { fly, id, label, icon, count, state, others = { 角色鍵… }, synced, canUse, why?, canPlace, placeWhy?,
--                canDetach, canSync, src?, recent? }
--        state（這個角色）："on"（掛在列上，含主列別頁）| "off"（在用、但不在快捷列上）| "idle"（沒在用）
--        state（別的角色的）："other"
--   Library.CharName(key, plain?) → 名字（帶職業色；plain＝不帶）；Library.NameList(keys, max?) → 文字, 截掉了沒
--   Library.CanUse(fly) → ok, why                這個角色能不能用它的主動作（別的職業的技能、沒有的巨集／坐騎…）
--   Library.SyncInfo(fly, key?) → info           { others, synced, canDetach, canSync, src, srcUsers }（key 那個角色的角度）
--   Library.Place(fly) → bool                    放到列上（拖曳與按鈕同一條）。別的角色的＝先照「獨立」複製一份，
--                                                放成了問一次要不要改成同步（小框）
--   Library.Detach(fly) → bool                   我這邊改成獨立
--   Library.SyncWith(fly, target, confirmed?) → ok | false, "confirm"|err   改成跟 target 同步（內容不同要先確認）
--   Library.SyncWithSource(fly, confirmed?)      跟複製來源同步
--   Library.AskSync(fly, target?, after?)        UI 的入口：內容一樣直接做，不一樣先 ns.Confirm；做成了叫 after()
--   Library.Copy(fly) → fly                      複製一份（不用）
--   Library.Delete(fly)                          從清單刪掉（UI 先確認，見 Library.DeleteText）
--   Library.DeleteText(fly) → text, note, warn   刪除確認框的三句
--   Library.prompt                               放下後的小框目前問的 { fly, src, host, token } | nil
--   Library.Choose(choice)                       小框的選擇："sync" | "separate"
------------------------------------------------------------
local _, ns = ...

local Library = {}
ns.Library = Library

local L, A, Secret = ns.L, ns.Actions, ns.Secret
local ipairs, pairs, type, tostring = ipairs, pairs, type, tostring

Library.PROMPT_SECS = 8

local function Changed()
    ns.Fire("LibraryChanged")
end

local function Busy()
    if InCombatLockdown() then
        ns.Warn(L["Can't change settings during combat"])
        return true
    end
    return not ns.store
end

------------------------------------------------------------
-- 角色名
------------------------------------------------------------
local function ClassHex(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor and Secret.SafeCall(C_ClassColor.GetClassColor, class))
        or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if not (c and c.r) then return nil end
    local f = math.floor
    return ("%02x%02x%02x"):format(f(c.r * 255 + 0.5), f(c.g * 255 + 0.5), f(c.b * 255 + 0.5))
end

function Library.CharName(key, plain)
    local c = ns.db and ns.db.chars[key]
    local name = type(c) == "table" and type(c.name) == "string" and c.name or nil
    if not name then return L["Unknown character"] end
    name = name:match("^(.-) %- ") or name          -- 「名字 - 伺服器」只留名字
    local hex = not plain and ClassHex(c.class)
    return hex and ("|cff" .. hex .. name .. "|r") or name
end

-- 一串角色名（「、」或「, 」接）：超過 max 個截掉、後面寫「+N」，回傳有沒有截
function Library.NameList(keys, max)
    max = max or 2
    local parts = {}
    for i, k in ipairs(keys) do
        if i > max then break end
        parts[i] = Library.CharName(k)
    end
    local text = table.concat(parts, L[", "])
    if #keys > max then return L["%s +%d"]:format(text, #keys - max), true end
    return text, false
end

------------------------------------------------------------
-- 這個角色用不用得了它的主動作
------------------------------------------------------------
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return Secret.SafeCall(fn, ...)
end

function Library.CanUse(fly)
    if fly.auto then
        if ns.Auto and ns.Auto.Available(fly.auto) then return true end
        if ns.AutoRules.IsMage(fly.auto) then return false, L["Only mages can use that one."] end
        return false, L["That custom flyout was deleted."]
    end
    local e = fly.main
    local k = e.kind
    if k == "spell" then
        local known
        if IsPlayerSpell then known = Secret.ToBool((Call(IsPlayerSpell, e.id))) end
        if not known and IsSpellKnown then known = Secret.ToBool((Call(IsSpellKnown, e.id))) end
        if not known and C_SpellBook and C_SpellBook.IsSpellKnown then known = Secret.ToBool((Call(C_SpellBook.IsSpellKnown, e.id))) end
        -- 三支都不在（離線、或改版拿掉了）：當成可以，拿不起來時 Trash.Place 會說明
        if known == nil and not (IsPlayerSpell or IsSpellKnown or (C_SpellBook and C_SpellBook.IsSpellKnown)) then return true end
        if not known then return false, L["This character doesn't know this spell."] end
    elseif k == "macro" then
        if not A.MacroIndex(e) then return false, L["This character doesn't have this macro."] end
    elseif k == "mount" then
        if e.id ~= A.RANDOM_MOUNT and C_MountJournal and C_MountJournal.GetMountInfoByID then
            -- 第 11 個回傳值（isCollected）：Secret.SafeCall 最多只帶 10 個回傳值，這裡自己 pcall 全拿（審查 K-5）
            local res = { pcall(C_MountJournal.GetMountInfoByID, e.id) }
            local collected = res[1] and res[12]
            if Secret.ToBool(collected) == false then return false, L["This character hasn't collected this mount."] end
        end
    elseif k == "battlepet" then
        if C_PetJournal and C_PetJournal.GetPetInfoByPetID and not Call(C_PetJournal.GetPetInfoByPetID, e.id) then
            return false, L["This character doesn't have this pet."]
        end
    elseif k == "equipmentset" then
        if A.Gone(e) then return false, L["This character doesn't have this equipment set."] end
    end
    return true
end

------------------------------------------------------------
-- 一列的資料
------------------------------------------------------------
local function Label(fly)
    return ns.Trash.Label(fly)
end

local function Icon(fly, key)
    -- 這個角色在用的：跟快捷列上宿主的疊圖同一套（「顯示上次用的」畫上次那顆、自訂圖；1.9.0 對照 C3，決策 M-6）
    local st, HO = ns.store, ns.HostOverlay
    if HO and key == st.me and st:UseOf(fly) then
        local tex = HO.Texture(HO.Want(fly))
        if tex then return tex end
    end
    if fly.auto and ns.Auto then return ns.Auto.Texture(fly.auto) end
    if fly.hostIcon == "custom" and fly.icon then return fly.icon end
    return A.Icon(fly.main)
end

-- 這個角色在用的那一個現在的狀態："on"（掛著或主列別頁睡著）| "off"（在用、但不在快捷列上）
local function MyState(fly)
    local f = ns.Layout.IndexOf(fly)
    if not f then return "off" end
    local why = ns.Layout.rt.why[f]
    if (ns.Root.frame and ns.Root.Get("host" .. f)) or why == "asleep" or why == "carried" then return "on" end
    return "off"
end

-- 正在游標上、還沒放成的那一份（頁面拉出來的）：同步、改成獨立、複製、刪除都先不給（決策 K-2）
local function OnCursor(fly)
    return (ns.store and ns.store:Pending(fly)) or (ns.Follow.carry[fly] and ns.Follow.carry[fly].place) or nil
end
Library.OnCursor = OnCursor

-- 這個角色已經在用的、跟 fly 同一種的（自動：同一個代號；一般：同一個 main，法術比基礎）——放上去就是兩份同 main（決策 K-3、K-7）
local function SameInUse(fly)
    local key = not fly.auto and ns.Follow.KeyOf(fly.main)
    for _, other in ipairs(ns.Store.Active()) do
        if other ~= fly then
            if fly.auto then
                if other.auto == fly.auto then return other end
            elseif not other.auto and ns.Follow.KeyOf(other.main) == key then
                return other
            end
        end
    end
end

function Library.SyncInfo(fly, key)
    local st = ns.store
    key = key or st.me
    local users = st:Users(fly.id)
    local others = {}
    for _, k in ipairs(users) do if k ~= key then others[#others + 1] = k end end
    local mine = st:UseOf(fly) ~= nil
    local src = fly.src and st:Get(fly.src)
    local info = { others = others, synced = #others > 0 and (key ~= st.me or mine) }
    if key == st.me then
        local busy = OnCursor(fly)
        info.busy = busy and true or nil
        info.canDetach = not busy and mine and #others > 0
        info.canSync = not busy and mine and src ~= nil and not fly.auto and not src.auto and not st:UseOf(src) and #others == 0
        if src then
            info.src = src
            local su = st:Users(src.id)
            if #su == 0 and src.owner then su = { src.owner } end
            info.srcUsers = su
        end
    end
    return info
end

local function Row(fly, key, state)
    local st = ns.store
    local info = Library.SyncInfo(fly, key)
    local ok, why = Library.CanUse(fly)
    local r = {
        fly = fly, id = fly.id, label = Label(fly), icon = Icon(fly, key), count = #(fly.entries or {}), state = state,
        others = info.others, synced = info.synced, canUse = ok, why = why,
        canDetach = info.canDetach, canSync = info.canSync, src = info.src, srcUsers = info.srcUsers,
        onCursor = info.busy, canEdit = not info.busy,
    }
    local same = not st:UseOf(fly) and SameInUse(fly)
    -- 放到列上：這個角色沒在用（或在用但不在列上）、用得了、沒有同一種已經在用、脫戰
    if not ok then
        r.canPlace, r.placeWhy = false, why
    elseif r.onCursor then
        r.canPlace, r.placeWhy = false, L["It's on your cursor now: put it on an action bar."]
    elseif key == st.me and state == "on" then
        r.canPlace, r.placeWhy = false, L["It's already on your action bars."]
    elseif key ~= st.me and st:UseOf(fly) then
        r.canPlace, r.placeWhy = false, L["You're already using this one."]
    elseif same and fly.auto then
        r.canPlace, r.placeWhy = false, L["You're already using this kind."]
    elseif same then
        r.canPlace, r.placeWhy = false, L["You already have a flyout on this spell in use."]
    elseif InCombatLockdown() then
        r.canPlace, r.placeWhy = false, L["Can't change settings during combat"]
    else
        r.canPlace = true
    end
    return r
end

function Library.Rows(key)
    local st = ns.store
    if not st then return {} end
    key = key or st.me
    local out = {}
    if key ~= st.me then
        for _, fly in ipairs(st:Mine(key)) do out[#out + 1] = Row(fly, key, "other") end
        return out
    end
    -- 這個角色：在用的（照使用順序）→ 沒在用的：最近拿掉的（新的在前）→ 其餘自己的（照編號，新的在前）
    local seen = {}
    for _, fly in ipairs(ns.Store.Active()) do
        seen[fly] = true
        out[#out + 1] = Row(fly, key, MyState(fly))
    end
    for _, r in ipairs(st:Recent()) do
        local fly = st:Get(r.id)
        if fly and not seen[fly] then
            seen[fly] = true
            local row = Row(fly, key, "idle")
            row.recent = r.t
            out[#out + 1] = row
        end
    end
    local rest = {}
    for _, fly in ipairs(st:Mine(key)) do
        if not seen[fly] then rest[#rest + 1] = fly end
    end
    table.sort(rest, function(a, b) return a.id > b.id end)
    for _, fly in ipairs(rest) do out[#out + 1] = Row(fly, key, "idle") end
    return out
end

function Library.Chars()
    local st = ns.store
    if not st then return {} end
    local out = { { key = st.me, me = true, name = Library.CharName(st.me), count = #Library.Rows(st.me) } }
    for _, key in ipairs(st:Characters()) do
        out[#out + 1] = { key = key, name = Library.CharName(key), count = #st:Mine(key) }
    end
    return out
end

------------------------------------------------------------
-- 操作
------------------------------------------------------------
function Library.Place(fly)
    if Busy() or not fly then return false end
    local st = ns.store
    local ok, why = Library.CanUse(fly)
    if not ok then ns.Warn(why); return false end
    if OnCursor(fly) then ns.Warn(L["It's on your cursor now: put it on an action bar."]); return false end
    local same = not st:UseOf(fly) and SameInUse(fly)
    if same then
        ns.Warn(fly.auto and L["You're already using this kind."] or L["You already have a flyout on this spell in use."])
        return false
    end
    -- 自動彈出列：走 Auto 自己的拿取路徑（這個角色在用的 → 自己的那一份 → 都沒有才建；巨集也是這個角色自己的）。一律獨立、不問（決策 K-3）
    if fly.auto then return ns.Auto.Pickup(fly.auto) end
    -- 「我的」：在用的（失聯）、我建立的、或在我的最近拿掉的（別人建、我同步用過又拿掉的那份也算）——接回同一個 id、不問（決策 K-8）
    local mine = st:UseOf(fly) ~= nil or fly.owner == st.me or st:RecentOf(fly) ~= nil
    if mine then return ns.Trash.Place(fly) end
    if A.CursorKind() then
        ns.Warn(L["Your cursor is already holding something. Put it on a bar or clear it first."])
        return false
    end
    -- 別的角色的：先照「獨立」複製一份接上（不選、進戰鬥、重載都不會留下半套狀態；決策 J-12）；放成了再問一次要不要改成同步
    local copy = st:Copy(fly.id)
    local done = ns.Trash.Place(copy, { ask = fly.id, temp = true })
    if not done and st:Get(copy.id) and st:UserCount(copy) == 0 then st:Delete(copy.id) end
    Changed()
    return done
end

-- 游標上拿著的那一份不給動（決策 K-2）
local function Held(fly)
    if fly and OnCursor(fly) then
        ns.Warn(L["It's on your cursor now: put it on an action bar."])
        return true
    end
end

function Library.Detach(fly)
    if Busy() or Held(fly) then return false end
    local copy, err = ns.store:Detach(fly)
    if not copy then return false, err end
    ns.Layout.All("detach")
    ns.Print(L["%s is now separate on this character. Other characters keep theirs."]:format(Label(copy)))
    Changed()
    return true
end

-- 我這份改成跟 target 同步。內容不一樣而且沒確認過：回 false, "confirm"（UI 用 Library.AskSync 先問）
function Library.SyncWith(fly, target, confirmed)
    if Busy() or Held(fly) then return false end
    local st = ns.store
    if type(target) == "number" then target = st:Get(target) end
    if not target then return false, "missing" end
    if not confirmed and not ns.Store.SameContent(fly, target) then return false, "confirm" end
    local ok, err = st:SyncWith(fly, target)
    if not ok then return false, err end
    ns.Layout.All("sync")
    Changed()
    return true
end

function Library.SyncWithSource(fly, confirmed)
    return Library.SyncWith(fly, fly.src, confirmed)
end

-- UI 的入口：內容一樣就直接做；不一樣先確認（講清楚：改用對方的內容、我原本那份留在清單裡）
function Library.AskSync(fly, target, after)
    target = target or (fly.src and ns.store:Get(fly.src))
    if not target then return false end
    local ok, err = Library.SyncWith(fly, target)
    if ok and after then after() end
    if ok or err ~= "confirm" then return ok end
    if not ns.Confirm then return false end
    local info = Library.SyncInfo(target)
    local users = #info.others > 0 and info.others or { target.owner }
    ns.Confirm.Show({
        text = L["Sync this flyout with %s?"]:format((Library.NameList(users, 3))),
        note = L["This character switches to their version of the flyout: its icons, keys, name and look. Where it sits on your bars stays the same. Your current version stays in Your flyouts."],
        accept = L["Sync"],
        onAccept = function()
            if Library.SyncWith(fly, target, true) and after then after() end
        end,
    })
    return false, "asked"
end

function Library.Copy(fly)
    if Busy() or Held(fly) then return nil end
    local copy = ns.store:Copy(fly.id)
    Changed()
    return copy
end

-- 刪掉這個自動彈出列時要一併拿下的動作格（1.9.0 對照 F1，決策 M-5）：只管這個角色自己的，而且刪掉之後這個角色就沒有同一種在用
-- （有另一份在用時，列上那支巨集是它的宿主，不能動）。沒有要拿的回 nil
local function MacroSlots(fly)
    local st, Auto = ns.store, ns.Auto
    if not (fly.auto and Auto and fly.owner == st.me) then return nil end
    local used = Auto.UsedBy(fly.auto)
    if used and used ~= fly then return nil end
    local slots = Auto.MacroSlots(fly.auto)
    return #slots > 0 and slots or nil
end

function Library.DeleteText(fly)
    local st = ns.store
    local text = L["Delete \"%s\"?"]:format(Label(fly))
    local others = st:Others(fly.id)
    local note
    if #others > 0 then
        note = L["%s also use this flyout. It disappears from their bars too."]:format((Library.NameList(others, 99)))
    end
    if MacroSlots(fly) then
        local m = L["Its macro comes off your action bars too."]
        note = note and (note .. "\n" .. m) or m
    end
    return text, note, L["This can't be undone."]
end

function Library.Delete(fly)
    if Busy() or Held(fly) then return false end
    local st = ns.store
    local mine = st:UseOf(fly) ~= nil
    local slots = MacroSlots(fly)
    -- 拿下巨集要游標空著（不然 PickupAction 會跟游標上的東西交換）：先講、什麼都不動
    if slots and A.CursorKind() then
        ns.Warn(L["Your cursor is already holding something. Put it on a bar or clear it first."])
        return false
    end
    if not st:Delete(fly.id) then return false end
    -- 先刪再拿：之後的動作格與游標事件到的時候，這一份已經不在，不會被當成拿在手上或丟掉
    if slots and ns.Auto.TakeOffBars(slots) > 0 then mine = true end
    if mine then ns.Layout.All("delete") end
    Changed()
    return true
end

------------------------------------------------------------
-- 放下後的小框（決策 J-12）：別的角色的彈出列照「獨立」接上之後問一次。不選（PROMPT_SECS 秒）、進戰鬥＝獨立
------------------------------------------------------------
Library.prompt = nil
local token = 0

-- ★小框擺哪（決策 K-10）：按鈕的上、下、右、左依序試，第一個在畫面內、又不蓋到別顆看得到的動作按鈕的就用它；
-- 都會蓋到就用第一個在畫面內的（再不行就上方）。座標都是 UIParent 單位；rects＝{ { 中心x, 中心y, 寬, 高 }… }（同 Drop.Overlaps）
local SPOTS = { "TOP", "BOTTOM", "RIGHT", "LEFT" }
function Library.PromptSpot(hx, hy, hw, hh, w, h, sw, sh, rects)
    local GAP = 6
    local first
    for _, side in ipairs(SPOTS) do
        local cx, cy = hx, hy
        if side == "TOP" then cy = hy + hh / 2 + GAP + h / 2
        elseif side == "BOTTOM" then cy = hy - hh / 2 - GAP - h / 2
        elseif side == "RIGHT" then cx = hx + hw / 2 + GAP + w / 2
        else cx = hx - hw / 2 - GAP - w / 2 end
        local inside = cx - w / 2 >= 0 and cy - h / 2 >= 0 and cx + w / 2 <= sw and cy + h / 2 <= sh
        if inside then
            if not ns.Drop.Overlaps(cx, cy, w, h, rects) then return cx, cy, side end
            first = first or { cx, cy, side }
        end
    end
    if first then return first[1], first[2], first[3] end
    return hx, hy + hh / 2 + GAP + h / 2, "TOP"
end

local function Close(why)
    if not Library.prompt then return end
    Library.prompt = nil
    ns.Fire("PromptChanged", why)
end
Library.ClosePrompt = Close

function Library.Choose(choice)
    local p = Library.prompt
    if not p then return false end
    if choice ~= "sync" then Close("separate"); return true end
    if InCombatLockdown() then Close("combat"); return false end
    local st = ns.store
    local copy, src = p.fly, st:Get(p.src)
    Close("sync")
    if not (src and st:UseOf(copy)) then return false end
    local ok = st:SyncWith(copy, src)
    if not ok then return false end
    -- 剛剛為了「先照獨立接上」複製的那份：沒人用了就收掉（它跟來源一模一樣，留著只是清單裡多一筆）
    if #st:Users(copy.id) == 0 then st:Delete(copy.id) end
    ns.Layout.All("sync")
    Changed()
    return true
end

ns.RegisterCallback("Placed", "Library", function(fly, place)
    Changed()
    if not (place and place.ask) or InCombatLockdown() then return end
    local f = ns.Layout.IndexOf(fly)
    local host = f and ns.Root.Get("host" .. f)
    token = token + 1
    local mine = token
    Library.prompt = { fly = fly, src = place.ask, host = host, token = mine }
    ns.Fire("PromptChanged", "show")
    C_Timer.After(Library.PROMPT_SECS, function()
        if Library.prompt and Library.prompt.token == mine then Close("timeout") end
    end)
end)

ns.RegisterCallback("CombatStarting", "Library", function() Close("combat") end)
ns.RegisterCallback("TrashChanged", "Library", Changed)
