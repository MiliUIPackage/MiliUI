------------------------------------------------------------
-- Modules/Model.lua（提示右上角的 3D 模型）的離線測試（不進 TOC）
--
--   lua AddOns/MiliUI_Tooltip/Tests/Model_test.lua
--
-- 覆蓋（2026-12-06 玩家回報：玩家和 NPC 都勾了顯示 3D 模型，有時候沒有顯示）：
-- SetUnit 只在 model 看得見時呼叫（第一次指上去 tooltip 還沒顯示 ⇒ 延到第一個可見幀）；
-- 直接換單位當下就載；SetUnit 回 false 隔一下重試、有上限；
-- 滑鼠離開後不再 SetUnit（不然會退回畫玩家自己）；不是 mouseover／受限身分不畫且有記錄；
-- PORTRAITS_UPDATED 時還是空的補一次、只補一次。
-- 2026-12-07 玩家回報（模型卡在某個角色、掛到非單位提示上；滑世界單位一半沒模型）：
-- 不畫的時候一律 Hide（Clear、放棄、不畫的分支）；世界游標的秘密 token 當 mouseover 畫；
-- GetUnit 給的是 "target"／"nameplate2" 這類別的 token 時就用那個 token 畫（頭像框上 mouseover 對不起來）。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local H = dofile(here .. "/helpers.lua")
H.here = here
local check, eq = H.check, H.eq

local function Visible(f)
    while f do
        if not f.shown then return false end
        f = f.parent
    end
    return true
end

local function Setup()
    local u = {   -- mouseover 的狀態，測試中途可改
        exists = true, visible = true, isPlayer = true, name = "Bob", guid = "Player-1-0001",
        setUnitRet = true, fileID = 12345,
        tokens = {},   -- mouseover 以外的 token → GUID（指著的單位同時是目標／有名條時，暴雪給的是這些）
    }
    local env = H.Env({
        UnitExists = function(unit)
            if unit == "mouseover" then return u.exists end
            return u.tokens[unit] ~= nil
        end,
        UnitIsVisible = function() return u.visible end,
        UnitIsPlayer = function() return u.isPlayer end,
        UnitName = function() return u.name end,
        UnitGUID = function(unit)
            if unit == "mouseover" then return u.exists and u.guid or nil end
            return u.tokens[unit]
        end,
        IsControlKeyDown = function() return false end,
        IsAltKeyDown = function() return false end,
    })
    local calls = {}   -- 每次 SetUnit：{ unit, visible }
    local models, watcher = {}, nil
    local createFrame = env.CreateFrame
    env.CreateFrame = function(kind, name, parent)
        local f = createFrame(kind, name, parent)
        if kind == "PlayerModel" then
            f.shown = true
            f.facing = 0
            f.SetFacing = function(self, v) self.facing = v end
            f.GetFacing = function(self) return self.facing end
            f.IsVisible = function(self) return Visible(self) end
            f.ClearModel = function(self) self.loaded = nil; self.clears = (self.clears or 0) + 1 end
            f.SetUnit = function(self, unit)
                calls[#calls + 1] = { unit = unit, visible = Visible(self) }
                if u.setUnitRet then self.loaded = unit end
                return u.setUnitRet
            end
            f.GetModelFileID = function(self) return self.loaded and u.fileID or nil end
            models[#models + 1] = f
        elseif kind == "Frame" and not watcher then
            watcher = f
        end
        return f
    end
    env.GameTooltip = H.Region("Frame", env.UIParent, "GameTooltip")
    local skin = H.Region("Frame", env.GameTooltip)
    skin.shown = false
    env.GameTooltip.shown = true
    local state = { skin = skin }
    local logs = {}
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        db = { unit = { player = { showModel = true }, npc = { showModel = true } } },
        Skin = {
            Get = function(tip) if tip == env.GameTooltip then return state end end,
            RaiseAccents = function() end,
        },
        logEnabled = true,
        Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
        Describe = function(v) return tostring(v) end,
        ReportError = function(e) error(e) end,
    }
    H.Load(env, ns, "Libs/MiliUIWidgets/Secret.lua")
    H.Load(env, ns, "Modules/Model.lua")
    local function Tick(dt)
        env.now = env.now + (dt or 0.016)
        local m = state.model
        if m and Visible(m) and m.scripts.OnUpdate then m.scripts.OnUpdate(m, dt or 0.016) end
    end
    return {
        env = env, ns = ns, u = u, calls = calls, state = state, skin = skin, logs = logs,
        watcher = watcher, Tick = Tick,
        Hover = function(unit) ns.Model.OnUnit(env.GameTooltip, state, unit or "mouseover") end,
        Clear = function() ns.Model.Clear(env.GameTooltip) end,
    }
end

local function AllVisible(calls)
    for _, c in ipairs(calls) do if not c.visible then return false end end
    return true
end

local function Logged(logs, needle)
    for _, l in ipairs(logs) do if l:find(needle, 1, true) then return true end end
    return false
end

-- 1. 第一次指上去：tooltip（skin）還沒顯示 ⇒ 不 SetUnit；第一個可見幀才載
do
    local t = Setup()
    t.Hover()
    eq("首次：顯示前不 SetUnit", #t.calls, 0)
    eq("首次：model 本身是 Show 的", t.state.model.shown, true)
    t.Tick()                      -- skin 還沒顯示：OnUpdate 不跑
    eq("首次：看不見時不跑", #t.calls, 0)
    t.skin.shown = true
    t.Tick()
    eq("首次：可見幀載一次", #t.calls, 1)
    eq("首次：載的是 mouseover", t.calls[1] and t.calls[1].unit, "mouseover")
    check("首次：SetUnit 時看得見", AllVisible(t.calls))
    t.Tick(); t.Tick()
    eq("首次：載好後不重載", #t.calls, 1)
end

-- 2. 直接換單位：OnTooltipCleared 的 Clear 清空並藏起來，OnUnit 先 Show 再當下就載
do
    local t = Setup()
    t.skin.shown = true
    t.Hover()
    eq("換人：第一個當下載", #t.calls, 1)
    t.Clear()
    eq("換人：Clear 會 Hide", t.state.model.shown, false)
    check("換人：Clear 有清模型", t.state.model.loaded == nil)
    t.u.guid = "Player-1-0002"
    t.Hover()
    eq("換人：再指上去會 Show", t.state.model.shown, true)
    eq("換人：第二個當下載", #t.calls, 2)
    check("換人：都在看得見時 SetUnit", AllVisible(t.calls))
end

-- 2b. 指過單位之後換成非單位的提示（任務日誌按鈕）：model 藏著，不會掛著上一個角色
do
    local t = Setup()
    t.skin.shown = true
    t.Hover()
    eq("非單位：先載好", #t.calls, 1)
    t.skin.shown = false          -- 提示藏起來（skin OnHide → Clear）
    t.Clear()
    t.skin.shown = true           -- 非單位提示顯示：沒有 OnUnit
    t.Tick()
    eq("非單位：model 藏著", t.state.model.shown, false)
    eq("非單位：不 SetUnit", #t.calls, 1)
end

-- 2c. 世界游標的提示：unit 是秘密 token ⇒ 當 mouseover 畫；mouseover 不在了才不畫
do
    local t = Setup()
    t.skin.shown = true
    t.Hover(H.SECRET)
    eq("秘密 token：當下載", #t.calls, 1)
    eq("秘密 token：載的是 mouseover", t.calls[1] and t.calls[1].unit, "mouseover")
    check("秘密 token：有記錄", Logged(t.logs, "秘密 token"))

    local t2 = Setup()
    t2.skin.shown = true
    t2.u.exists = false
    t2.Hover(H.SECRET)
    eq("秘密 token 沒有 mouseover：不 SetUnit", #t2.calls, 0)
end

-- 3. SetUnit 回 false：隔一下重試，有上限
do
    local t = Setup()
    t.skin.shown = true
    t.u.setUnitRet = false
    t.Hover()
    eq("重試：當下試一次", #t.calls, 1)
    t.Tick(0.1)
    eq("重試：間隔內不重試", #t.calls, 1)
    t.Tick(0.2)
    eq("重試：間隔到了再試", #t.calls, 2)
    t.u.setUnitRet = true
    t.Tick(0.3)
    eq("重試：第三次成功", #t.calls, 3)
    check("重試：成功後模型在", t.state.model.loaded == "mouseover")
    for _ = 1, 10 do t.Tick(0.3) end
    eq("重試：成功後不再試", #t.calls, 3)

    local t2 = Setup()
    t2.skin.shown = true
    t2.u.setUnitRet = false
    t2.Hover()
    for _ = 1, 20 do t2.Tick(0.3) end
    eq("重試：上限 4 次", #t2.calls, 4)
    check("重試：放棄有記錄", Logged(t2.logs, "放棄"))
    eq("重試：放棄後藏起來", t2.state.model.shown, false)
end

-- 4. 延後載入前滑鼠離開：不 SetUnit（不然會退回畫玩家自己）
do
    local t = Setup()
    t.Hover()
    t.u.exists = false
    t.skin.shown = true
    t.Tick()
    eq("離開：不 SetUnit", #t.calls, 0)
    check("離開：有記錄", Logged(t.logs, "不是同一個單位"))
    eq("離開：藏起來", t.state.model.shown, false)
    -- 換成別的單位（GUID 不同）也一樣
    local t2 = Setup()
    t2.Hover()
    t2.u.guid = "Creature-0-1"
    t2.skin.shown = true
    t2.Tick()
    eq("別人：不 SetUnit", #t2.calls, 0)
end

-- 5. token 不存在、受限身分、太遠：不畫，有記錄
do
    local t0 = Setup()
    t0.skin.shown = true
    t0.Hover("party1")            -- 沒有這個 token
    eq("token 不存在：不 SetUnit", #t0.calls, 0)
    check("token 不存在：有記錄", Logged(t0.logs, "不存在"))

    local t2 = Setup()
    t2.skin.shown = true
    t2.u.name = H.SECRET
    t2.Hover()
    eq("受限：不 SetUnit", #t2.calls, 0)
    check("受限：有記錄", Logged(t2.logs, "受限身分"))

    local t3 = Setup()
    t3.skin.shown = true
    t3.u.visible = false
    t3.Hover()
    eq("太遠：不 SetUnit", #t3.calls, 0)
    check("太遠：有記錄", Logged(t3.logs, "不可見"))
end

-- 5b. GetUnit 給的不是 "mouseover"：照那個 token 畫
--     （2026-12-07 實測記錄：世界上的玩家 "nameplate2"、選為目標的 NPC "target"）
for _, token in ipairs({ "nameplate2", "target", "party1" }) do
    local t = Setup()
    t.skin.shown = true
    t.u.tokens[token] = t.u.guid
    t.Hover(token)
    eq(token .. "：當下載", #t.calls, 1)
    eq(token .. "：載的是提示自己的 token", t.calls[1] and t.calls[1].unit, token)
end

-- 5c. 頭像框：mouseover 是別人（或沒有），提示是 "target" ⇒ 照樣畫 target
--     （2026-12-07 實測記錄：目標框的提示，跟 mouseover 比 GUID 比不到）
do
    local t = Setup()
    t.skin.shown = true
    t.u.tokens.target = "Creature-0-0002"
    t.u.exists = false
    t.Hover("target")
    eq("頭像框：當下載", #t.calls, 1)
    eq("頭像框：載的是 target", t.calls[1] and t.calls[1].unit, "target")
end

-- 5d. 名條在可見幀之前被回收給別的單位：不 SetUnit
do
    local t = Setup()
    t.u.tokens.nameplate2 = "Creature-0-0003"
    t.Hover("nameplate2")
    t.u.tokens.nameplate2 = "Creature-0-0004"
    t.skin.shown = true
    t.Tick()
    eq("名條回收：不 SetUnit", #t.calls, 0)
    check("名條回收：有記錄", Logged(t.logs, "不是同一個單位"))
    eq("名條回收：藏起來", t.state.model.shown, false)
end

-- 6. 設定關掉：NPC 關、玩家開 ⇒ 指 NPC 不畫
do
    local t = Setup()
    t.skin.shown = true
    t.ns.db.unit.npc.showModel = false
    t.u.isPlayer = false
    t.Hover()
    eq("NPC 關：不 SetUnit", #t.calls, 0)
end

-- 7. PORTRAITS_UPDATED：載成功但 fileID 還是 nil ⇒ 補一次，只補一次
do
    local t = Setup()
    t.skin.shown = true
    t.u.fileID = nil
    t.Hover()
    eq("補畫：先載一次", #t.calls, 1)
    local onEvent = t.watcher and t.watcher.scripts.OnEvent
    check("補畫：有掛事件", onEvent ~= nil)
    if onEvent then
        onEvent(t.watcher, "PORTRAITS_UPDATED")
        eq("補畫：補一次", #t.calls, 2)
        onEvent(t.watcher, "PORTRAITS_UPDATED")
        eq("補畫：不無限補", #t.calls, 2)
    end
    -- 有 fileID 的不補
    local t2 = Setup()
    t2.skin.shown = true
    t2.Hover()
    t2.watcher.scripts.OnEvent(t2.watcher, "PORTRAITS_UPDATED")
    eq("補畫：已載好不動", #t2.calls, 1)
end

H.finish("Model_test")
