------------------------------------------------------------
-- 3D 模型（tooltip 右上角）
--
-- 放在 skin 上（自有框）。UnitFrames（Elements/Portrait.lua）的教訓照搬：
--   * 12.1 受限身分單位 SetUnit 會退回顯示玩家自己 → 先探針
--     IsSecret(UnitName(unit))，拿不到就什麼都不畫。
--   * **PlayerModel 看不見的時候 SetUnit 會落空**，之後 Show 出來是空白。
--     看不見有兩種：model 自己 Hide 了，或父層（skin＝tooltip）還沒顯示。
--     ⇒ 要畫的時候先 Show，真正的 SetUnit 延到 model 看得見的那一幀（OnUpdate 只在
--       看得見時跑）。
--     2026-12-06 玩家回報「勾了 3D 模型，有時候沒有顯示」：舊寫法每次換單位都先被
--     OnTooltipCleared 的 Clear 藏起來、再對藏著的 model SetUnit；第一次指上去時
--     tooltip 本身也還沒顯示。
--   * **不畫的時候要 Hide，不能只靠 ClearModel**。12-06 一度改成「永遠 Show、清空只
--     ClearModel」，結果 2026-12-07 玩家回報：滑過某個角色之後，任務日誌按鈕這種非單位的
--     提示、別的 NPC 的提示上面都掛著那個角色的模型——ClearModel 清不乾淨（為什麼沒抓到，
--     可能是 SetUnit 綁的是 "mouseover" 這個 token、引擎之後照它重讀）。藏起來就什麼都不會畫；
--     下一次要畫照上一條先 Show 再等可見幀，不會踩到「藏著 SetUnit」。
--   * **畫的是提示自己的 token（DrawToken），不是 "mouseover"**。GetUnit 的 token 不代表游標下：
--     游標下那一隻身上有別的 token 就給別的——是目標給 "target"、有名條給 "nameplateN"、是隊友給
--     "party1"，都沒有才是 "mouseover"（2026-12-07 實測記錄：滑世界上的玩家拿到 "nameplate2"、
--     滑選為目標的 NPC 拿到 "target"）。8 月起的舊寫法只認字面值 "mouseover"，有名條的、選為目標的
--     全部不畫——玩家回報「滑過 NPC／怪／玩家有一半沒模型」的大宗是這條。
--     同一天先改成「跟 mouseover 比 GUID」也不行：指在頭像框上時 mouseover 跟框上的單位對不起來
--     （實測記錄：目標框的提示 "target"，GUID 比不到）。⇒ token 是什麼就 SetUnit 什麼。
--     頭像框／團隊框上也畫是 2026-12-07 使用者決定的，不要再加條件擋掉。
--   * token 也可能是**秘密字串**（世界游標的提示，.claude/notes/wow-121-unit-api-secrets.md），
--     不能拿去 SetUnit 也比不了 GUID ⇒ mouseover 存在就畫 "mouseover"（世界游標的提示就是游標下那一隻）。
--   * SetUnit 回 false（模型還在串流、剛轉場）也算失敗，隔一下再試幾次；
--     PORTRAITS_UPDATED（頭像資源串流完成）時還是空的再補一次。
--   * 每次試之前確認 token 還是同一個 GUID：滑鼠離開後 mouseover 是空的（SetUnit 會退回畫玩家自己）、
--     名條會被回收給別的單位。
-- 為什麼沒畫，/mtip log 會記（Log 的「Model」開頭那幾行）。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret
local Skin = ns.Skin

ns.Model = {}
local Model = ns.Model

local MOUSEOVER = "mouseover"
local RETRY_INTERVAL = 0.25   -- SetUnit 失敗後隔多久再試
local RETRY_MAX = 4           -- 一次滑鼠指向最多試幾次
local HEAL_MAX = 1            -- 一次滑鼠指向，PORTRAITS_UPDATED 最多補幾次

local function Log(fmt, ...)
    if ns.logEnabled then ns.Log("Model " .. fmt, ...) end
end

-- 明文 GUID；秘密或拿不到回 nil
local function PlainGuid(unit)
    local g = S.SafeCall(UnitGUID, unit)
    if g == nil or S.IsSecret(g) then return nil end
    return g
end

-- 要拿哪個 token 去 SetUnit（檔頭）：明文的就用它；秘密的（世界游標）換 "mouseover"，mouseover 不在了回 nil
-- （Bar.lua、ReadUnit.lua 同一招）
local function DrawToken(unit)
    if S.IsSecret(unit) then
        if S.SafeBool(UnitExists, MOUSEOVER) then return MOUSEOVER end
        return nil
    end
    if type(unit) ~= "string" or unit == "" then return nil end
    return unit
end

local function FileID(model)
    if not model.GetModelFileID then return nil end
    local ok, fid = pcall(model.GetModelFileID, model)
    if not ok or S.IsSecret(fid) then return nil end
    return fid
end

local function Place(state)
    local model = state.model
    model:ClearAllPoints()
    model:SetPoint("BOTTOMRIGHT", state.modelHost or state.skin, "TOPRIGHT", 8, -16)
end

-- 真的載模型。只在 model 看得見時叫（OnUnit 當下看得見，或 OnUpdate 的第一個可見幀）
local function Load(state)
    local model, want = state.model, state.modelWant
    if not (model and want) then return end
    -- 還是同一個單位才載（理由見檔頭）。換了別的單位暴雪會重新 SetUnit → Clear 會先把 want 清掉，
    -- 這裡擋的是「滑鼠已經離開、提示還在淡出」、名條被回收
    if not S.SafeBool(UnitExists, want.unit) or PlainGuid(want.unit) ~= want.guid then
        Log("放棄：%s 已經不是同一個單位", want.unit)
        state.modelWant = nil
        model:Hide()
        return
    end
    want.tries = want.tries + 1
    model:ClearModel()
    local pok, ret = pcall(model.SetUnit, model, want.unit)
    if pok and ret ~= false then
        model:SetFacing(-0.25)
        state.modelWant = nil
        state.modelUnit = want.unit
        state.modelGuid = want.guid
        state.modelHeals = want.heals
        state.modelLoaded = true
        Log("SetUnit 成功（第 %d 次）fileID=%s", want.tries, tostring(FileID(model)))
        return
    end
    model:ClearModel()
    if want.tries >= RETRY_MAX then
        Log("放棄：SetUnit %s，試了 %d 次", pok and "回 false" or "出錯", want.tries)
        state.modelWant = nil
        model:Hide()
    else
        Log("SetUnit %s（第 %d 次），%.2f 秒後再試", pok and "回 false" or "出錯", want.tries, RETRY_INTERVAL)
        want.nextTry = GetTime() + RETRY_INTERVAL
    end
end

local function Ensure(state)
    if state.model then return state.model end
    local model = CreateFrame("PlayerModel", nil, state.skin)
    state.model = model
    model:SetSize(100, 100)
    model:SetFacing(-0.25)
    Place(state)
    -- 建好先藏著，OnUnit 要畫才 Show（見檔頭）。OnUpdate 只在 model 顯示＋看得見時跑
    model:Hide()
    model:SetScript("OnUpdate", function(self, elapsed)
        local want = state.modelWant
        if want and GetTime() >= want.nextTry then
            Load(state)
        end
        if state.modelLoaded and (IsControlKeyDown() or IsAltKeyDown()) then
            self:SetFacing(self:GetFacing() + math.pi * elapsed)
        end
    end)
    Skin.RaiseAccents(GameTooltip)
    return model
end

-- 重繪面板顯示單位時改貼面板的右上角（host＝面板；nil＝貼回 skin）。模型不吃父層 alpha，父層留在 skin 就好
function Model.SetHost(tip, host)
    local state = Skin.Get(tip)
    if not state or state.modelHost == host then return end
    state.modelHost = host
    if state.model then
        Place(state)
        Skin.RaiseAccents(tip)
    end
end

function Model.OnUnit(tip, state, unit)
    if tip ~= GameTooltip then return end
    if not ns.db then return end
    -- 兩邊的 3D 都關著就整個不進來：這支是「要不要畫」的派發器，
    -- 設定關了也會被每個單位提示呼叫一次，先擋掉省去後面的判斷
    if not (ns.db.unit.player.showModel or ns.db.unit.npc.showModel) then
        Model.Clear(tip)
        return
    end
    local token = DrawToken(unit)
    if not token then
        Log("不畫：unit=%s 是秘密 token，mouseover 也不在了", ns.Describe(unit))
        Model.Clear(tip)
        return
    end
    if S.IsSecret(unit) then Log("unit 是秘密 token（世界游標的提示）⇒ 畫 mouseover") end
    unit = token
    if not S.SafeBool(UnitExists, unit) or not S.SafeBool(UnitIsVisible, unit) then
        Log("不畫：單位不存在或不可見（太遠）")
        Model.Clear(tip)
        return
    end
    local isPlayer = S.SafeBool(UnitIsPlayer, unit)
    local show = (isPlayer and ns.db.unit.player.showModel)
        or (not isPlayer and ns.db.unit.npc.showModel)
    if not show then Model.Clear(tip) return end

    -- 受限身分探針：名字是秘密 ⇒ SetUnit 會退回畫玩家自己，寧可不畫
    local name = S.SafeCall(UnitName, unit)
    if S.IsSecret(name) then
        Log("不畫：受限身分（名字是秘密值）")
        Model.Clear(tip)
        return
    end

    local model = Ensure(state)
    model:Show()      -- 先 Show：SetUnit 要等 model 看得見（見檔頭）
    model:ClearModel()
    state.modelLoaded = nil
    state.modelUnit = nil
    state.modelGuid = nil
    state.modelWant = { unit = unit, guid = PlainGuid(unit), tries = 0, heals = 0, nextTry = 0 }
    if model:IsVisible() then
        Load(state)
    else
        Log("tooltip 還沒顯示，等第一個可見幀再 SetUnit")
    end
end

function Model.Clear(tip)
    local state = Skin.Get(tip)
    if not state then return end
    state.modelWant = nil
    state.modelLoaded = nil
    state.modelUnit = nil
    state.modelGuid = nil
    -- ⚠ 清完一定要藏：ClearModel 清不乾淨（見檔頭）
    if state.model then
        state.model:ClearModel()
        state.model:Hide()
    end
end

-- 頭像資源串流完成：載成功但還是空的（fileID nil）再補一次
local function Heal()
    local state = Skin.Get(GameTooltip)
    local model = state and state.model
    if not (model and state.modelLoaded and model:IsVisible()) then return end
    if FileID(model) ~= nil then return end
    local heals = state.modelHeals or 0
    if heals >= HEAL_MAX then return end
    Log("PORTRAITS_UPDATED：模型還是空的，補 SetUnit")
    state.modelLoaded = nil
    state.modelWant = { unit = state.modelUnit, guid = state.modelGuid, tries = 0, heals = heals + 1, nextTry = 0 }
    Load(state)
end

local watcher = CreateFrame("Frame")
-- 永恆版沒有這個事件的話 RegisterEvent 會報錯 ⇒ pcall，沒有就少一道補救
if pcall(watcher.RegisterEvent, watcher, "PORTRAITS_UPDATED") then
    watcher:SetScript("OnEvent", function()
        xpcall(Heal, ns.ReportError)
    end)
end
