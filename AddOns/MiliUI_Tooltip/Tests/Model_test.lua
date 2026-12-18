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
-- 2026-12-07 加頭像槽（face，新版排版的方形頭像改畫 3D）：只在有面板（host）時畫、底色載好才顯示、
-- 放棄或面板退場就藏起來露出 2D 頭像；跟全身各自開關。設定頁預覽的假 NPC 走 ShowSample（範例模型）。
-- 2026-12-08 玩家回報（指著自己時全身和頭像持續閃、不會停）：同一個單位的提示重跑（OnTooltipCleared → Release、
-- post-call 同一幀進來）沿用已載好／正在等的模型、不再 SetUnit；沒人認領下一幀才清；換人、自己變身照常重載。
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
        form = nil,    -- 自己的變身型態（GetShapeshiftFormID）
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
        GetShapeshiftFormID = function() return u.form end,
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
            f.SetPortraitZoom = function(self, z) self.zoom = z end
            f.SetDisplayInfo = function(self, id)
                calls[#calls + 1] = { display = id, visible = Visible(self) }
                self.loaded = "display:" .. id
            end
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
        for _, m in ipairs(models) do
            if Visible(m) and m.scripts.OnUpdate then m.scripts.OnUpdate(m, dt or 0.016) end
        end
    end
    -- 新版排版的面板（host）：只要有 icon 讓頭像槽貼
    local panel = H.Region("Frame", env.UIParent)
    panel.shown = true            -- OnUnit／ShowSample 跑的時候面板已經顯示了（Panel/Try.lua 先 Show 再 HostAccents）
    panel.icon = H.Region("Texture", panel)
    local function Face() return state.modelSlots and state.modelSlots.face end
    return {
        env = env, ns = ns, u = u, calls = calls, state = state, skin = skin, logs = logs,
        watcher = watcher, Tick = Tick, panel = panel, Face = Face, models = models,
        Hover = function(unit) ns.Model.OnUnit(env.GameTooltip, state, unit or "mouseover") end,
        Clear = function() ns.Model.Clear(env.GameTooltip) end,
        -- OnTooltipCleared／skin OnHide（Skin.ClearTransient）走的是這支：延一幀才清
        Release = function() ns.Model.Release(env.GameTooltip) end,
        NextFrame = function() env.FlushTimers() end,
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

-- 8. 頭像槽：只開頭像、有面板 ⇒ 疊在面板頭像上畫；底色載好才顯示；SetUnit 的單位跟全身一樣
do
    local t = Setup()
    t.skin.shown = true
    t.ns.db.unit.player.showModel = false
    t.ns.db.unit.player.portraitModel = true
    t.ns.Model.SetHost(t.env.GameTooltip, t.panel)
    t.Hover()
    local face = t.Face()
    check("頭像：建了槽", face and face.model ~= nil)
    eq("頭像：當下載", #t.calls, 1)
    eq("頭像：全身沒建", t.state.model, nil)
    check("頭像：貼在面板的頭像上", face and face.holder.points[1] and face.holder.points[1][2] == t.panel.icon)
    eq("頭像：掛在面板底下", face and face.holder.parent, t.panel)
    eq("頭像：底色框顯示", face and face.holder.shown, true)
    eq("頭像：載好後底色顯示", face and face.bg.shown, true)
    eq("頭像：特寫鏡頭", face and face.model.zoom, 1)
    t.Clear()
    eq("頭像：Clear 藏起來", face.holder.shown, false)
end

-- 9. 頭像槽：沒有面板（舊版排版）不畫；面板退場（SetHost nil）就藏
do
    local t = Setup()
    t.skin.shown = true
    t.ns.db.unit.player.showModel = false
    t.ns.db.unit.player.portraitModel = true
    t.Hover()
    eq("沒面板：不 SetUnit", #t.calls, 0)

    local t2 = Setup()
    t2.skin.shown = true
    t2.ns.db.unit.player.portraitModel = true      -- 全身也開著
    t2.ns.Model.SetHost(t2.env.GameTooltip, t2.panel)
    t2.Hover()
    eq("兩個都開：載兩次", #t2.calls, 2)
    eq("兩個都開：全身顯示", t2.state.model.shown, true)
    eq("兩個都開：頭像顯示", t2.Face().holder.shown, true)
    t2.ns.Model.SetHost(t2.env.GameTooltip, nil)
    eq("面板退場：頭像藏起來", t2.Face().holder.shown, false)
    eq("面板退場：全身照舊", t2.state.model.shown, true)
end

-- 10. 頭像槽：SetUnit 一直失敗 ⇒ 放棄後整個藏起來（露出 2D 頭像）；試的期間底色不蓋
do
    local t = Setup()
    t.skin.shown = true
    t.ns.db.unit.player.showModel = false
    t.ns.db.unit.player.portraitModel = true
    t.ns.Model.SetHost(t.env.GameTooltip, t.panel)
    t.u.setUnitRet = false
    t.Hover()
    local face = t.Face()
    eq("頭像重試：底色還沒蓋", face.bg.shown, false)
    for _ = 1, 20 do t.Tick(0.3) end
    eq("頭像重試：上限 4 次", #t.calls, 4)
    eq("頭像重試：放棄後藏起來", face.holder.shown, false)
end

-- 11. NPC 只開頭像、玩家只開全身：照單位類型挑
do
    local t = Setup()
    t.skin.shown = true
    t.u.isPlayer = false
    t.ns.db.unit.player.showModel = true
    t.ns.db.unit.npc.showModel = false
    t.ns.db.unit.npc.portraitModel = true
    t.ns.Model.SetHost(t.env.GameTooltip, t.panel)
    t.Hover()
    eq("NPC 頭像：載一次", #t.calls, 1)
    eq("NPC 頭像：全身沒建", t.state.model, nil)
    eq("NPC 頭像：頭像顯示", t.Face().holder.shown, true)
end

-- 12. 預覽的假 NPC：ShowSample 照設定畫範例模型（SetDisplayInfo），沒有單位也不驗單位
do
    local t = Setup()
    t.skin.shown = true
    t.u.exists = false                               -- 游標下沒東西也照畫
    local cfg = { showModel = true, portraitModel = true }
    t.ns.Model.SetHost(t.env.GameTooltip, t.panel)
    t.ns.Model.ShowSample(t.env.GameTooltip, cfg, 16074)
    eq("範例：兩個槽各載一次", #t.calls, 2)
    eq("範例：全身是範例模型", t.calls[1] and t.calls[1].display, 16074)
    eq("範例：全身顯示", t.state.model.shown, true)
    eq("範例：頭像顯示", t.Face().holder.shown, true)
    eq("範例：頭像底色顯示", t.Face().bg.shown, true)
    eq("範例：沒 SetUnit", t.calls[1] and t.calls[1].unit, nil)

    local t2 = Setup()
    t2.skin.shown = true
    t2.ns.Model.ShowSample(t2.env.GameTooltip, { showModel = false, portraitModel = true }, 16074)
    eq("範例沒面板：頭像不畫", #t2.calls, 0)
end

-- 13. 同一個單位的提示重跑（資料更新／頭像框 0.2 秒／我們自己的 Show）：Release＋同一幀 OnUnit ⇒ 沿用，不重載、不藏
do
    local t = Setup()
    t.skin.shown = true
    t.ns.db.unit.player.portraitModel = true
    t.ns.Model.SetHost(t.env.GameTooltip, t.panel)
    t.Hover()
    eq("重跑：先載兩個槽", #t.calls, 2)
    local body, face = t.state.model, t.Face()
    local bodyClears, faceClears = body.clears, face.model.clears
    for _ = 1, 10 do
        t.Release()
        t.Hover()
        t.NextFrame()
        t.Tick(0.2)
    end
    eq("重跑：不再 SetUnit", #t.calls, 2)
    eq("重跑：全身沒被清", body.clears, bodyClears)
    eq("重跑：頭像沒被清", face.model.clears, faceClears)
    eq("重跑：全身一直顯示", body.shown, true)
    eq("重跑：頭像一直顯示", face.holder.shown, true)
    eq("重跑：頭像底色一直蓋著", face.bg.shown, true)
    check("重跑：有記錄", Logged(t.logs, "同一個來源重跑"))
end

-- 13b. 同一隻換了 token（這次 "target"、下次 "mouseover"）：還是沿用，token 換成新的
do
    local t = Setup()
    t.skin.shown = true
    t.u.tokens.target = t.u.guid
    t.Hover("target")
    eq("換 token：先載一次", #t.calls, 1)
    t.Release()
    t.Hover("mouseover")
    t.NextFrame()
    eq("換 token：不重載", #t.calls, 1)
    eq("換 token：記成新的 token", t.state.modelSlots.body.unit, "mouseover")
end

-- 14. Release 之後換成非單位的提示（沒有 OnUnit）：下一幀才清，而且一定清
do
    local t = Setup()
    t.skin.shown = true
    t.Hover()
    t.Release()
    eq("沒人認領：當幀還在", t.state.model.shown, true)
    t.NextFrame()
    eq("沒人認領：下一幀藏起來", t.state.model.shown, false)
    check("沒人認領：模型清掉", t.state.model.loaded == nil)
    -- 再指同一個人：重新載（藏過了，不能沿用）
    t.Hover()
    eq("沒人認領：再指上去重新載", #t.calls, 2)
end

-- 14b. 提示收起來（skin OnHide → Release）：下一幀清掉，不會掛到下一次顯示
do
    local t = Setup()
    t.skin.shown = true
    t.Hover()
    t.skin.shown = false
    t.Release()
    t.NextFrame()
    eq("收起來：藏起來", t.state.model.shown, false)
end

-- 15. Release＋同一幀換成別人：照常重載；排著的清除不會把新的清掉
do
    local t = Setup()
    t.skin.shown = true
    t.Hover()
    t.Release()
    t.u.guid = "Player-1-0002"
    t.Hover()
    eq("換人：重載", #t.calls, 2)
    t.NextFrame()
    eq("換人：下一幀還顯示", t.state.model.shown, true)
    eq("換人：下一幀還是載好的", t.state.model.loaded, "mouseover")
end

-- 16. 指著自己：變身不換 GUID ⇒ 型態併進來源，變身就重載、沒變就沿用；別人不問型態
do
    local t = Setup()
    t.skin.shown = true
    t.u.tokens.player = t.u.guid
    t.Hover("player")
    eq("自己：先載一次", #t.calls, 1)
    t.Release(); t.Hover("player"); t.NextFrame()
    eq("自己：沒變身沿用", #t.calls, 1)
    t.u.form = 1                                    -- 變熊
    t.Release(); t.Hover("player"); t.NextFrame()
    eq("自己：變身重載", #t.calls, 2)
    t.Release(); t.Hover("player"); t.NextFrame()
    eq("自己：同一型態沿用", #t.calls, 2)

    local t2 = Setup()
    t2.skin.shown = true
    t2.u.tokens.player = "Player-1-9999"            -- 自己是別人
    t2.Hover()
    t2.u.form = 1
    t2.Release(); t2.Hover(); t2.NextFrame()
    eq("別人：不看自己的型態", #t2.calls, 1)
end

-- 17. 正在重試中（SetUnit 回 false）又重跑：不重置次數，上限照算
do
    local t = Setup()
    t.skin.shown = true
    t.u.setUnitRet = false
    t.Hover()
    for _ = 1, 20 do
        t.Release(); t.Hover(); t.NextFrame()
        t.Tick(0.3)
    end
    eq("重試中重跑：上限還是 4 次", #t.calls, 4)
    -- 提示真的換掉（沒人認領）之後再指同一隻：重新試
    t.Release(); t.NextFrame()
    t.Hover()
    eq("放棄後換過提示：再指上去重新試", #t.calls, 5)
end

-- 18. 預覽的假 NPC 重畫（設定改了）：同一個範例模型沿用
do
    local t = Setup()
    t.skin.shown = true
    local cfg = { showModel = true }
    t.ns.Model.ShowSample(t.env.GameTooltip, cfg, 16074)
    t.Release()
    t.ns.Model.ShowSample(t.env.GameTooltip, cfg, 16074)
    t.NextFrame()
    eq("範例重畫：不重載", #t.calls, 1)
    eq("範例重畫：還顯示", t.state.model.shown, true)
end

-- 19. 全身模型凸在提示上緣外 ⇒ 進原生的夾邊範圍（2026-12-18）。Model.Overhang 給凸出量，開關的當下請原生重算
do
    local t = Setup()
    t.skin.shown = true
    local reclamps = 0
    t.ns.Panel = { Native = { UpdateClamp = function(tip, state)
        if tip == t.env.GameTooltip and state == t.state then reclamps = reclamps + 1 end
    end } }
    local function Over()
        local ref, l, r, top, b = t.ns.Model.Overhang(t.state)
        if not ref then return "none" end
        return ("%s %g,%g,%g,%g"):format(ref == t.state.model and "model" or "other", l, r, top, b)
    end
    eq("凸出：還沒畫過 ⇒ 沒有", Over(), "none")
    t.u.setUnitRet = false               -- 先讓它載不出來：載入中也要算
    t.Hover()
    eq("凸出：模型一 Show 就算（載入中也算），量的是模型自己", Over(), "model 0,8,84,0")
    check("凸出：開的當下請原生重算", reclamps > 0, reclamps)

    -- 同一個單位重跑：Release 排著的那一刻不算，同一幀認領回來又算
    local n = reclamps
    t.Release()
    eq("凸出：Release 排著 ⇒ 不算", Over(), "none")
    check("凸出：Release 也請原生重算", reclamps > n)
    t.Hover()
    eq("凸出：同一幀認領 ⇒ 又算", Over(), "model 0,8,84,0")
    t.NextFrame()
    eq("凸出：認領之後下一幀沒被清", Over(), "model 0,8,84,0")

    -- 載不出來放棄 ⇒ 模型藏起來、不再算，也要請原生重算
    n = reclamps
    for _ = 1, 5 do t.Tick(0.3) end
    eq("凸出：放棄之後不算", Over(), "none")
    check("凸出：放棄時（OnUpdate 裡）請原生重算", reclamps > n)

    -- 換成非單位的提示：Release 沒人認領 ⇒ 下一幀清掉
    t.u.setUnitRet = true
    t.u.guid = "Player-1-0009"
    t.Hover()
    eq("凸出：換人載好", Over(), "model 0,8,84,0")
    t.Release(); t.NextFrame()
    eq("凸出：沒人認領 ⇒ 清掉、不算", Over(), "none")

    -- 只開頭像槽：全身沒畫，不凸
    local t2 = Setup()
    t2.skin.shown = true
    t2.ns.db.unit.player = { showModel = false, portraitModel = true }
    t2.ns.Model.SetHost(t2.env.GameTooltip, t2.panel)
    t2.Hover()
    eq("凸出：只開頭像槽 ⇒ 沒有", (t2.ns.Model.Overhang(t2.state)), nil)
end

H.finish("Model_test")
