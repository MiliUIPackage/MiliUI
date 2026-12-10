------------------------------------------------------------
-- 「跟著技能走」的插件側（脫戰）：flyout 認的是 main 這個動作，不是格子（對照表 §2.5）
--
-- 戰鬥中的換掛由片段做（Snippets 的 settle／page）；這裡管脫戰，以及脫戰結算時把戰鬥中的結果收尾。
-- 全事件驅動，沒有常駐 ticker（DESIGN §7）：
--   ACTIONBAR_SLOT_CHANGED  只有「變的那格是宿主而且身分真的換了」「有 flyout 拿在手上」「變成某個失聯 flyout 的 main」
--                           才排一次 0.1 秒後的整理（滑鼠指向巨集每換一個單位就觸發一次、編號跟著變，地雷 49：
--                           比的是便宜的身分 Layout.SlotSig——種類＋編號、巨集看名稱——不是「有沒有事件」，效能審查 H2）
--   CURSOR_CHANGED          拿在手上的 main 離開游標 → 0.2 秒後判定：放到列上了（掛過去）還是丟掉了（刪除，地雷 13）
--   PLAYER_REGEN_ENABLED    由 Layout 的結算整套重佈置（這裡的 Resolve 會收尾戰鬥中拿在手上的）
--
-- 判定（Follow.Resolve）
--   主快捷列的 flyout（這個角色的 use.slot，Layout.SlotOf）：那一格還是 main → 目前頁就掛，別頁就「睡著」；那格換了東西＝被搬走，照一般規則找
--   一般：目前的宿主看得到而且還放著 main → 留著；否則照 Follow.Pick 挑（同技能兩顆只掛一顆，地雷 14、15）
--   宿主的格子變了、游標上正是 main → 「拿在手上」：記下當時還有哪些按鈕放著它（放下時優先排除，地雷 14）
--   都找不到 → 「失聯」：資料留著、不顯示，之後出現就掛回去
--
-- 公開函式
--   Follow.KeyOf(e) → string                     比對用的身分（法術用基礎法術）
--   Follow.Pick(cands, current, exclude, taken) → cand|nil      ★純函式
--   Follow.AfterDrop(cands, exclude, hostHidden, taken) → cand|nil  ★純函式：nil＝丟棄
--   Follow.Scan() → { [key] = { cand… } }        cand = { name, shown, paged, slot, bar }
--   Follow.Resolve(fly, scan, taken, remembered) → name|nil, why, cand, moved
--        remembered＝這個角色記下的上次宿主框名（use.host，決策 R1-1／J-2）：執行期沒有 hostOf 時（剛重載、剛建）當目前的宿主
--        moved＝這次的結果算不算「玩家把它搬了」（拿在手上放下、或原本就知道它在哪）：Layout 只在這時改主列格號
--        why 多一種 "unplaced"：從「你的彈出列」頁拿到游標上、沒放到列上就放掉了（Layout 靜靜地讓這個角色不再用它）
--   Follow.carry[fly]                            拿在手上的記錄 { exclude, hidden, t, combat, place? }（以 flyout 表為鍵：
--                                                刪除會讓編號位移）。place＝從頁面拿起來的（Follow.Place 設）：
--                                                { fresh＝這次才開始用（沒放成就不再用）, ask＝從別的角色那份複製來的來源 id,
--                                                  temp＝這份是為了這次放置才複製的（沒放成就從清單刪掉） }
--   Follow.Place(fly, place)                     頁面把它的 main 拿到游標上之後叫：之後照「拿在手上」判定放到哪
--   Follow.landed[fly] = place                   放成了（佈置完 Layout 廣播 "Placed"，同步小框靠它）
--   Follow.CombatSlotsChanged() → bool           戰鬥中記下的宿主格，脫戰比便宜的身分：真的換了沒（一次性，讀完清掉）
--   Follow.DISCARD_DELAY = 0.2、Follow.SLOT_DELAY = 0.1
------------------------------------------------------------
local _, ns = ...

local Follow = {}
ns.Follow = Follow

local Model, Bars, A = ns.Model, ns.Bars, ns.Actions
local pairs, ipairs, type, next, wipe = pairs, ipairs, type, next, wipe

-- 游標上的 main 不見之後等多久才判定（放到列上的動作格事件 0.1 秒合併後會先到，搬家不會被當成丟掉）
Follow.DISCARD_DELAY = 0.2
Follow.SLOT_DELAY = 0.1
Follow.carry = {}
Follow.landed = {}
Follow.dropped = {}       -- [fly] = place：從頁面拿起來、沒放成（Layout 照 place.temp 決定只是不用、還是連複本一起收掉）

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
-- 挑宿主。cands 照列的順序；current＝目前的宿主名；exclude＝{ [名]=true }（拿起時就放著同技能的）；
-- taken＝{ [名]=f }（已經掛了別的 flyout）
--   1. 目前的宿主看得到 → 不動
--   2. 看得到、不在排除名單
--   3. 看得到（排除名單裡的也行：還有別顆看得到的放著同一技能就留下）
--   4. 目前的宿主（藏著也原地等，不亂跳）
--   5. 任何一顆（整條列藏著的情況）
function Follow.Pick(cands, current, exclude, taken)
    if not cands then return nil end
    exclude, taken = exclude or {}, taken or {}
    local function free(c) return not taken[c.name] or c.name == current end
    for _, c in ipairs(cands) do
        if c.name == current and c.shown then return c end
    end
    for _, c in ipairs(cands) do
        if c.shown and not exclude[c.name] and free(c) then return c end
    end
    for _, c in ipairs(cands) do
        if c.shown and free(c) then return c end
    end
    for _, c in ipairs(cands) do
        if c.name == current then return c end
    end
    for _, c in ipairs(cands) do
        if free(c) then return c end
    end
    return nil
end

-- 游標上的 main 不見之後：放到哪了？（地雷 13、14、15）
--   放到一顆新的、看得到的按鈕 → 掛過去
--   還有別顆看得到的放著同技能 → 留下來掛那顆
--   宿主那整條列本來就藏著 → 任何一顆都算
--   都沒有 → nil（丟掉了，刪除）
function Follow.AfterDrop(cands, exclude, hostHidden, taken)
    if not cands then return nil end
    exclude, taken = exclude or {}, taken or {}
    for _, c in ipairs(cands) do
        if c.shown and not exclude[c.name] and not taken[c.name] then return c end
    end
    for _, c in ipairs(cands) do
        if c.shown and not taken[c.name] then return c end
    end
    if hostHidden then
        for _, c in ipairs(cands) do
            if not taken[c.name] then return c end
        end
    end
    return nil
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
-- 比對用的身分：法術用基礎法術（天賦覆蓋後動作格回報的編號可能不同）
function Follow.KeyOf(e)
    if not e then return nil end
    if e.kind == "spell" then return "spell:" .. tostring(A.BaseSpell(e.id) or e.id) end
    return Model.Key(e)
end

-- 一次掃完名單上的按鈕（只讀動作格，不讀按鈕的欄位以外的東西；脫戰）
function Follow.Scan()
    local out = {}
    Bars.Each(function(b, name, bar)
        local slot = Bars.Slot(b)
        if not slot then return end
        local e = A.FromAction(slot)
        local k = e and Follow.KeyOf(e)
        if not k then return end
        local list = out[k]
        if not list then list = {}; out[k] = list end
        list[#list + 1] = { name = name, shown = b:IsVisible() and true or false, paged = bar.paged == true, slot = slot, bar = bar }
    end)
    return out
end

local function Holds(slot, key)
    local e = slot and A.FromAction(slot)
    return e ~= nil and Follow.KeyOf(e) == key
end

local function HostHidden(name)
    local b = name and _G[name]
    return b ~= nil and not b:IsVisible()
end

-- → 宿主名 | nil, 原因（"asleep"|"carried"|"lost"|"discard"）, cand, moved
function Follow.Resolve(fly, scan, taken, remembered)
    local key = Follow.KeyOf(fly.main)
    local rt = ns.Layout.rt
    local current = rt.hostOf[fly] or remembered
    local carry = Follow.carry[fly]

    -- 拿在手上：游標上還是它就繼續等；離開游標了就判定放到哪
    if carry then
        local cur = A.FromCursor()
        if cur and Follow.KeyOf(cur) == key then return nil, "carried" end
        local c = Follow.AfterDrop(scan[key], carry.exclude, carry.hidden, taken)
        Follow.carry[fly] = nil
        if not c then
            -- 從頁面拿起來的：這次才開始用的＝當作沒發生；本來就在用（失聯）的照舊失聯
            if carry.place then
                if carry.place.fresh then Follow.dropped[fly] = carry.place; return nil, "unplaced" end
                return nil, "lost"
            end
            return nil, "discard"
        end
        if carry.place then Follow.landed[fly] = carry.place end
        return c.name, nil, c, true
    end

    local slot = ns.Layout.SlotOf(fly)
    if slot then
        if Holds(slot, key) then
            local page, idx = Bars.SplitSlot(slot)
            if Bars.CurrentPage() == page then
                local name = "ActionButton" .. idx
                if _G[name] then return name, nil, { name = name, paged = true, slot = slot, shown = true } end
            end
            return nil, "asleep"
        end
    end

    -- 目前的宿主格子變了，游標上正是 main：拿在手上
    if current then
        local b = _G[current]
        local slot = b and Bars.Slot(b)
        if not Holds(slot, key) then
            local cur = A.FromCursor()
            if cur and Follow.KeyOf(cur) == key then
                local ex = {}
                for _, c in ipairs(scan[key] or {}) do ex[c.name] = true end
                Follow.carry[fly] = { exclude = ex, hidden = HostHidden(current), t = GetTime() }
                return nil, "carried"
            end
        end
    end

    local c = Follow.Pick(scan[key], current, nil, taken)
    -- moved（Layout 只在這時改共用存檔的主列格號）：
    --   * 真的換了一顆（知道它原本在哪、現在不在那）——照記憶找到同一顆不算搬（共用設定檔的另一個角色重載時，
    --     不能把共用存檔的主列格號清掉，審查 N1）
    --   * 還沒有格號、找到的是主快捷列：記上（失聯後放回主列、還原後放上去；沒有格號換頁時會被當成別頁的）
    if c then return c.name, nil, c, (current ~= nil and c.name ~= current) or (slot == nil and c.paged) end
    return nil, "lost"
end

-- 「你的彈出列」頁把 main 拿到游標上之後：當成拿在手上，放開時照 AfterDrop 判定（決策 J-10）。
-- 排除名單＝現在就放著它的按鈕（要放到「新的」那一顆才算放成）
function Follow.Place(fly, place)
    local key = Follow.KeyOf(fly.main)
    local ex = {}
    for _, c in ipairs(Follow.Scan()[key] or {}) do ex[c.name] = true end
    Follow.carry[fly] = { exclude = ex, hidden = false, t = GetTime(), place = place or {} }
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local pendingSlot, pendingCursor = false, false

local function RunCheck()
    pendingSlot = false
    if InCombatLockdown() then return end
    ns.Layout.All("follow")
end

local function Schedule(delay)
    if pendingSlot then return end
    pendingSlot = true
    C_Timer.After(delay, RunCheck)
end

-- 這一格的變動值不值得整理一次
local function Interesting(slot)
    local rt = ns.Layout.rt
    if next(Follow.carry) then return true end
    if not slot or slot == 0 then return true end
    -- 宿主格、主列 flyout 認的格：身分真的換了才算（滑鼠指向巨集換圖示不算）
    if rt.hostSlot[slot] or rt.pageSlot[slot] then
        local old = rt.slotSig[slot]
        return old == nil or ns.Layout.SlotSig(slot) ~= old
    end
    -- 失聯的 main、剛丟掉還接得回來的（最近移除）、還沒有記錄的自動彈出列巨集（別的角色建的、從巨集視窗拖出來的，
    -- 1.3.0 對照 G-1）出現在這一格：要整理（佈置時 Auto.Adopt／Trash.AutoReturn 會接上）
    local back = ns.Trash and ns.Trash.ReturnKeys()
    local claim = ns.Auto and ns.Auto.AnyClaimable()
    if next(rt.lostKeys) or (back and next(back)) or claim then
        local e = A.FromAction(slot)
        local k = e and Follow.KeyOf(e)
        if k and (rt.lostKeys[k] or (back and back[k])) then return true end
        if claim and ns.Auto.Claimable(e) then return true end
    end
    return false
end

-- ⚠ 動作格與游標事件可能在暴雪的 secure 流程裡同步派送（拿起動作、放下動作）：處理器裡一行都不做事，
--   只記下格號、排到下一幀（.claude/notes/wow-121-addon-code-in-secure-stack.md 入口 2）
local slots, slotsQueued = {}, false

local function InspectSlots()
    slotsQueued = false
    if InCombatLockdown() then wipe(slots); return end
    local hit = false
    for slot in pairs(slots) do
        if not hit and Interesting(slot) then hit = true end
        slots[slot] = nil
    end
    if hit then Schedule(Follow.SLOT_DELAY) end
end

local function OnCursor()
    if InCombatLockdown() or not next(Follow.carry) or pendingCursor then return end
    pendingCursor = true
    C_Timer.After(Follow.DISCARD_DELAY, function()
        pendingCursor = false
        if not InCombatLockdown() then ns.Layout.All("drop") end
    end)
end

-- 戰鬥中宿主格的變動：只記格號（GetActionInfo 戰鬥中可以叫，但判斷留到脫戰一次做）
local combatSlots = {}
function Follow.CombatSlotsChanged()
    if not next(combatSlots) then return false end
    local rt = ns.Layout.rt
    local hit = false
    for slot in pairs(combatSlots) do
        if slot == 0 then hit = true
        elseif not hit then
            local old = rt.slotSig[slot]
            if old == nil or ns.Layout.SlotSig(slot) ~= old then hit = true end
        end
    end
    wipe(combatSlots)
    return hit
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1)
    if ns.dormant or not ns.profile then return end
    local back = ns.Trash and ns.Trash.ReturnKeys()
    -- 一個彈出列都沒有時多半不必看——除非有待認領的自動彈出列巨集：玩家第一次把它放上列，就是靠這裡發現的（G-1）
    if #ns.Store.Active() == 0 and not (back and next(back)) and not (ns.Auto and ns.Auto.AnyClaimable()) then return end
    if InCombatLockdown() then
        -- 戰鬥中宿主那格變了（片段當場跟過去了）：記格號，脫戰時比過才決定要不要整套結算（審查 N4）
        local rt = ns.Layout.rt
        if event == "ACTIONBAR_SLOT_CHANGED" and (not arg1 or arg1 == 0 or rt.hostSlot[arg1] or rt.pageSlot[arg1]) then
            combatSlots[arg1 or 0] = true
        end
        return
    end
    if event == "ACTIONBAR_SLOT_CHANGED" then
        slots[arg1 or 0] = true
        if not slotsQueued then
            slotsQueued = true
            C_Timer.After(0, InspectSlots)
        end
    elseif event == "CURSOR_CHANGED" then
        -- 拿在手上的 main 離開游標：0.2 秒後判定（放到列上的動作格事件會先到，搬家不會被當成丟掉）
        C_Timer.After(0, OnCursor)
    end
end)

-- 進戰鬥（鎖定前最後窗口）：排著還沒跑的整理當場做完，最後跟一次
ns.RegisterCallback("CombatStarting", "Follow", function()
    if pendingSlot or pendingCursor then
        pendingSlot, pendingCursor = false, false
        ns.Layout.All("combat-start")
    end
end)

ns.OnStart("layout", function()
    ev:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    ev:RegisterEvent("CURSOR_CHANGED")
end)

-- 片段回呼：戰鬥中被拿起來的（settle 的 "carried"）記下來，脫戰結算時照 AfterDrop 收尾
ns.OnStart("secure", function()
    ns.Root.On("OnUnhome", function(f, _, why)
        local fly = ns.Layout.rt.fly[f]
        if fly and why == "carried" and InCombatLockdown() then
            Follow.carry[fly] = Follow.carry[fly] or { exclude = {}, hidden = false, t = GetTime(), combat = true }
        end
    end)
    ns.Root.On("OnHome", function(f)
        local fly = ns.Layout.rt.fly[f]
        if fly and InCombatLockdown() then Follow.carry[fly] = nil end
    end)
end)
