------------------------------------------------------------
-- 3D 模型：兩個槽，玩家／NPC 各自兩個開關，可以只開一個或兩個都開（2026-12-07 使用者選的方案）
--   body  全身，提示右上角（showModel）
--   face  頭部特寫，疊在新版排版的方形頭像上（portraitModel；只有新版排版畫單位時才有地方畫，
--         host＝面板，見 Model.SetHost）。底下墊一層底色，**載好才顯示**——載入中、載不出來
--         （重試放棄、單位走了）都是整個藏起來，露出面板原本的 2D 頭像。鏡頭照 MUF 3D 頭像的
--         預設（SetPortraitZoom 1、正面）。
-- 設定頁預覽：玩家那頁走真管線（SetUnit("player")）照常進 OnUnit；NPC 那頁是假資料、沒有單位，
-- 改由 Options/Preview.lua 叫 Model.ShowSample 畫範例模型（SetDisplayInfo），同一套槽、同一個 Load。
--
-- 兩個槽都放在 skin 上（自有框）。UnitFrames（Elements/Portrait.lua）的教訓照搬：
--   * 12.1 受限身分單位 SetUnit 會退回顯示玩家自己 → 先探針
--     IsSecret(UnitName(unit))，拿不到就什麼都不畫。
--   * **PlayerModel 看不見的時候 SetUnit 會落空**，之後 Show 出來是空白。
--     看不見有兩種：model 自己 Hide 了，或父層（skin＝tooltip、face 的底色框）還沒顯示。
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
--   * **同一個單位的提示重跑，模型不重載**。暴雪會對同一個單位一直重跑提示：資料更新（TOOLTIP_DATA_UPDATE
--     → RefreshData）、暴雪頭像框每 0.2 秒的 UnitFrame_UpdateTooltip、我們自己的 tip:Show()（目標行、重排）。
--     每次都是 OnTooltipCleared → post-call 同一個呼叫堆疊。舊寫法 OnTooltipCleared 當場清空、post-call 再
--     SetUnit，而**對同一個單位再 SetUnit 也會重新串流、空一兩幀**（.claude/notes/wow-playermodel-setunit-restreams.md）
--     ⇒ 2026-12-08 玩家回報：指著自己的時候全身和頭像都持續閃、不會停（自己的提示重跑得特別勤），別人正常。
--     ⇒ OnTooltipCleared／提示藏起來走 Model.Release：先不清，下一幀還沒被認領才清（同 Panel.Release）；
--       post-call 進來是同一個來源（同 GUID；指著自己再加變身型態，變身不換 GUID）就沿用已載好的（或正在等的）模型。
--   * **全身模型凸在提示上緣外，要算進原生的夾邊範圍**（Panel/Native.lua 的 UpdateClamp，Model.Overhang 給凸出量）：
--     不然提示貼到螢幕上緣時模型上半截出畫面。模型框一 Show 就算（載入中也算——等載好才預留的話，載完那一刻
--     整張提示往下跳一截）；Release 排著（內容換掉、下一幀才清）不算，換成物品提示時才不會多讓一幀。
--     開關、換宿主、清掉都叫一次 Reclamp。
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
local BODY_SIZE = 100
local BODY_X, BODY_Y = 8, -16 -- 全身的右下角貼在提示右上角往右 8、往下 16（往上凸出 BODY_SIZE + BODY_Y）
local BODY_FACING = -0.25     -- 全身微側身
local FACE_BG = 0.08          -- 頭像槽的底色（同面板徽章的底，Panel.LOOK.BADGE_BG）

local function Log(fmt, ...)
    if ns.logEnabled then ns.Log("Model " .. fmt, ...) end
end

-- 全身模型開關／換宿主之後請原生重算夾邊範圍（檔頭）。面板模組在離線測試裡不一定在
local function Reclamp(tip, state)
    local native = ns.Panel and ns.Panel.Native
    if native and native.UpdateClamp and tip and state then native.UpdateClamp(tip, state) end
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

-- 自己的變身型態（沒變身 0）。變身不換 GUID 但模型完全不同，指著自己時併進來源比對
local function SelfForm()
    local f = GetShapeshiftFormID and S.SafeCall(GetShapeshiftFormID)
    if type(f) ~= "number" or S.IsSecret(f) then return 0 end
    return f
end

-- 兩個來源是不是同一個（見檔頭「重跑不重載」）：範例模型比 displayID；單位比 GUID＋變身型態，GUID 拿不到一律當不同
local function SameSource(a, b)
    if a.display or b.display then return a.display == b.display end
    return a.guid ~= nil and a.guid == b.guid and a.form == b.form
end

local function FileID(model)
    if not model.GetModelFileID then return nil end
    local ok, fid = pcall(model.GetModelFileID, model)
    if not ok or S.IsSecret(fid) then return nil end
    return fid
end

-- 槽：{ kind, model, holder（face 才有：底色框，model 夾在裡面）, bg, want, loaded, unit, guid, form, display, heals,
--       gaveUp（重試到上限放棄的那個來源） }
-- want：{ unit, guid, form } 畫單位；{ display } 畫範例模型（預覽的假 NPC，沒有單位可驗）
-- body 的 model 同時記在 state.model、face 的底色框記在 state.modelFace（Skin.RaiseAccents 抬層級認這兩個欄位）
local function Slots(state)
    local slots = state.modelSlots
    if not slots then
        slots = { body = { kind = "body" }, face = { kind = "face" } }
        state.modelSlots = slots
    end
    return slots
end

-- 槽最外層那顆框（藏／顯示都對它）
local function Outer(slot)
    return slot.holder or slot.model
end

local function Camera(slot)
    local model = slot.model
    if slot.kind == "face" then
        if model.SetPortraitZoom then pcall(model.SetPortraitZoom, model, 1) end
        if model.SetPosition then pcall(model.SetPosition, model, 0, 0, 0) end
        model:SetFacing(0)
    else
        model:SetFacing(BODY_FACING)
    end
end

local function Place(state)
    local slots = Slots(state)
    local body = slots.body.model
    if body then
        body:ClearAllPoints()
        body:SetPoint("BOTTOMRIGHT", state.modelHost or state.skin, "TOPRIGHT", BODY_X, BODY_Y)
    end
    local face = slots.face.holder
    local icon = state.modelHost and state.modelHost.icon
    if face and icon then
        -- 掛在面板底下：面板藏起來（退回舊版排版、下一幀才拆的空檔）頭像就跟著藏，不會飄在原地。
        -- 換 parent 會重設層級 ⇒ 呼叫端接著 Skin.RaiseAccents
        if face:GetParent() ~= state.modelHost then face:SetParent(state.modelHost) end
        face:ClearAllPoints()
        face:SetAllPoints(icon)
    end
end

-- 清空並藏起來（⚠ 一定要藏：ClearModel 清不乾淨，見檔頭）
local function ClearSlot(slot)
    slot.want, slot.loaded, slot.unit, slot.guid, slot.form, slot.display = nil, nil, nil, nil, nil, nil
    slot.gaveUp = nil
    if slot.model then
        slot.model:ClearModel()
        Outer(slot):Hide()
    end
end

-- 真的載模型。只在 model 看得見時叫（Start 當下看得見，或 OnUpdate 的第一個可見幀）
local function Load(slot)
    local model, want = slot.model, slot.want
    if not (model and want) then return end
    -- 還是同一個單位才載（理由見檔頭）。換了別的單位暴雪會重新 SetUnit → Clear 會先把 want 清掉，
    -- 這裡擋的是「滑鼠已經離開、提示還在淡出」、名條被回收。範例模型沒有單位，不驗
    if not want.display and (not S.SafeBool(UnitExists, want.unit) or PlainGuid(want.unit) ~= want.guid) then
        Log("%s 放棄：%s 已經不是同一個單位", slot.kind, want.unit)
        ClearSlot(slot)
        Reclamp(slot.tip, slot.state)
        return
    end
    want.tries = want.tries + 1
    model:ClearModel()
    local pok, ret
    if want.display then
        pok, ret = pcall(model.SetDisplayInfo, model, want.display)
    else
        pok, ret = pcall(model.SetUnit, model, want.unit)
    end
    if pok and ret ~= false then
        Camera(slot)
        slot.want = nil
        slot.unit, slot.guid, slot.form, slot.display = want.unit, want.guid, want.form, want.display
        slot.heals, slot.loaded = want.heals, true
        if slot.bg then slot.bg:Show() end      -- face：載好才蓋掉底下的 2D 頭像
        Log("%s SetUnit 成功（第 %d 次）fileID=%s", slot.kind, want.tries, tostring(FileID(model)))
        return
    end
    model:ClearModel()
    if want.tries >= RETRY_MAX then
        Log("%s 放棄：SetUnit %s，試了 %d 次", slot.kind, pok and "回 false" or "出錯", want.tries)
        ClearSlot(slot)
        slot.gaveUp = want      -- 這一輪同一個來源重跑不再重試（見 Start）；提示真的換掉（Release 沒人認領）才清
        Reclamp(slot.tip, slot.state)
    else
        Log("%s SetUnit %s（第 %d 次），%.2f 秒後再試", slot.kind, pok and "回 false" or "出錯", want.tries, RETRY_INTERVAL)
        want.nextTry = GetTime() + RETRY_INTERVAL
    end
end

local function Ensure(tip, state, slot)
    if slot.model then return slot.model end
    local model
    if slot.kind == "face" then
        -- 底色在外框、model 在裡面高一層：3D 模型不吃同層的貼圖順序（wow-3d-model-ignores-strata）
        local holder = CreateFrame("Frame", nil, state.skin)
        local bg = holder:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(holder)
        bg:SetColorTexture(FACE_BG, FACE_BG, FACE_BG, 1)
        model = CreateFrame("PlayerModel", nil, holder)
        model:SetAllPoints(holder)
        slot.holder, slot.bg = holder, bg
        state.modelFace = holder
        holder:Hide()
    else
        model = CreateFrame("PlayerModel", nil, state.skin)
        model:SetSize(BODY_SIZE, BODY_SIZE)
        state.model = model
        model:Hide()
    end
    slot.model = model
    slot.tip, slot.state = tip, state      -- 載入失敗（OnUpdate 裡）清掉時要重算夾邊範圍
    Camera(slot)
    Place(state)
    -- 建好先藏著，要畫才 Show（見檔頭）。OnUpdate 只在 model 顯示＋看得見時跑
    model:SetScript("OnUpdate", function(self, elapsed)
        local want = slot.want
        if want and GetTime() >= want.nextTry then
            Load(slot)
        end
        if slot.kind == "body" and slot.loaded and (IsControlKeyDown() or IsAltKeyDown()) then
            self:SetFacing(self:GetFacing() + math.pi * elapsed)
        end
    end)
    Skin.RaiseAccents(tip)
    return model
end

-- want：{ unit, guid, form } 或 { display }（見 Slots 上面的註解）
local function Start(tip, state, slot, want)
    local model = Ensure(tip, state, slot)
    -- 同一個來源的提示重跑（見檔頭）：已經載好、或正在等著載 ⇒ 沿用，不碰模型。
    -- token 換成這次的（同一隻可能這次給 "target"、下次給 "mouseover"），之後重試／補救用新的
    local pending = slot.want
    if (slot.loaded and SameSource(slot, want)) or (pending and SameSource(pending, want)) then
        if pending then pending.unit = want.unit else slot.unit = want.unit end
        Outer(slot):Show()
        model:Show()
        Log("%s 同一個來源重跑，沿用%s", slot.kind, pending and "正在等的" or "已載好的模型")
        return
    end
    -- 同一個來源剛放棄過（重試到上限）：重跑不再從頭試，藏著露出 2D 頭像。不然提示重跑得勤的時候每次都再試四次
    if slot.gaveUp and SameSource(slot.gaveUp, want) then return end
    -- 先 Show：SetUnit 要等 model 看得見（見檔頭）。face 的底色等載好才顯示
    if slot.bg then slot.bg:Hide() end
    Outer(slot):Show()
    model:Show()
    model:ClearModel()
    slot.loaded, slot.unit, slot.guid, slot.form, slot.display = nil, nil, nil, nil, nil
    slot.gaveUp = nil
    want.tries, want.heals, want.nextTry = 0, want.heals or 0, 0
    slot.want = want
    if model:IsVisible() then
        Load(slot)
    else
        Log("%s：tooltip 還沒顯示，等第一個可見幀再 SetUnit", slot.kind)
    end
end

-- 全身模型往提示上緣外凸出多少（提示的座標單位）。設定頁預覽靠它把預覽提示往下讓，不然模型疊到上面那排按鈕
function Model.BodyOverhang()
    return BODY_SIZE + BODY_Y
end

-- 全身模型露在提示矩形外的那一塊，給原生的夾邊範圍用（檔頭）：回「量的框, 左, 右, 上, 下」，單位是量的框自己的。
-- 量的框是模型本身：它的父層是 skin、只是錨在面板上，尺寸與位移照的是它自己的有效縮放，不是宿主的。
-- 往上 BODY_SIZE + BODY_Y、往右 BODY_X。宿主比 BODY_SIZE − BODY_X 窄時左邊也會凸出——單位面板最窄
-- UNIT_MIN_W（250）、舊樣式的單位提示實際上也不會窄到那樣，不算
function Model.Overhang(state)
    if not state or state.modelReleasing then return nil end
    local slots = state.modelSlots
    local body = slots and slots.body.model
    if not body or not body:IsShown() then return nil end
    return body, 0, BODY_X, BODY_SIZE + BODY_Y, 0
end

-- 重繪面板顯示單位時：全身貼面板的右上角、頭像槽疊在面板的頭像上（host＝面板；nil＝貼回 skin、頭像槽沒地方畫）。
-- 模型不吃父層 alpha，父層留在 skin 就好
function Model.SetHost(tip, host)
    local state = Skin.Get(tip)
    if not state or state.modelHost == host then return end
    state.modelHost = host
    local slots = Slots(state)
    if not host then ClearSlot(slots.face) end
    if slots.body.model or slots.face.model then
        Place(state)
        Skin.RaiseAccents(tip)
    end
    Reclamp(tip, state)      -- 宿主換了，縮放可能不同
end

-- 這顆 tooltip 要不要畫模型：滑鼠提示本人，和設定頁的預覽（預覽走真管線 SetUnit("player")，畫的就是實際的樣子）
local function Drawable(tip)
    return tip == GameTooltip or (tip ~= nil and tip == _G.MiliUITip_Preview)
end

-- 這次 post-call 認領了模型：作廢排著的 Release（見 Model.Release）。底下不畫的分支自己 Clear
local function Claim(state)
    state.modelReleaseToken = (state.modelReleaseToken or 0) + 1
    state.modelReleasing = nil
end

function Model.OnUnit(tip, state, unit)
    if not Drawable(tip) then return end
    if not ns.db then return end
    Claim(state)
    local P, N = ns.db.unit.player, ns.db.unit.npc
    -- 四個開關都關著就整個不進來：這支是「要不要畫」的派發器，
    -- 設定關了也會被每個單位提示呼叫一次，先擋掉省去後面的判斷
    if not (P.showModel or P.portraitModel or N.showModel or N.portraitModel) then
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
    local cfg = S.SafeBool(UnitIsPlayer, unit) and P or N
    -- 頭像槽只在新版排版畫這個單位時有地方畫（host＝面板）
    local wantBody = cfg.showModel and true or false
    local wantFace = (cfg.portraitModel and state.modelHost and state.modelHost.icon) and true or false
    if not (wantBody or wantFace) then Model.Clear(tip) return end

    -- 受限身分探針：名字是秘密 ⇒ SetUnit 會退回畫玩家自己，寧可不畫
    local name = S.SafeCall(UnitName, unit)
    if S.IsSecret(name) then
        Log("不畫：受限身分（名字是秘密值）")
        Model.Clear(tip)
        return
    end

    local slots, guid = Slots(state), PlainGuid(unit)
    -- 指著自己：變身型態併進來源（見 SelfForm）。別的單位問不到型態，只比 GUID
    local form = (guid ~= nil and guid == PlainGuid("player")) and SelfForm() or nil
    if wantBody then Start(tip, state, slots.body, { unit = unit, guid = guid, form = form }) else ClearSlot(slots.body) end
    if wantFace then Start(tip, state, slots.face, { unit = unit, guid = guid, form = form }) else ClearSlot(slots.face) end
    Reclamp(tip, state)
end

-- 設定頁預覽的假 NPC（沒有單位）：照 cfg 的兩個開關畫範例模型。要在面板顯示之後叫（頭像槽貼面板的頭像）
function Model.ShowSample(tip, cfg, displayID)
    if not Drawable(tip) or not cfg then return end
    local state = Skin.Get(tip)
    if not state then return end
    Claim(state)
    local slots = Slots(state)
    local wantFace = cfg.portraitModel and state.modelHost and state.modelHost.icon
    if cfg.showModel then Start(tip, state, slots.body, { display = displayID }) else ClearSlot(slots.body) end
    if wantFace then Start(tip, state, slots.face, { display = displayID }) else ClearSlot(slots.face) end
    Reclamp(tip, state)
end

function Model.Clear(tip)
    local state = Skin.Get(tip)
    if not state then return end
    local slots = Slots(state)
    state.modelReleasing = nil
    ClearSlot(slots.body)
    ClearSlot(slots.face)
    Reclamp(tip, state)
end

-- 內容被清掉（OnTooltipCleared）、提示藏起來（skin OnHide）：先不清，下一幀還沒被 OnUnit／ShowSample 認領才清
-- （見檔頭「重跑不重載」；同 Panel.Release／Panel.OnSkinHide）。
-- 代價：從單位換成非單位的提示，上一個模型多留 1 幀（面板也是），看不出來
function Model.Release(tip)
    local state = Skin.Get(tip)
    local slots = state and state.modelSlots
    if not slots then return end
    local active = false
    for _, slot in pairs(slots) do
        -- 放棄過的槽是藏著的，也要排：下一次再指同一隻要重新試
        if slot.gaveUp or (slot.model and Outer(slot):IsShown()) then active = true end
    end
    if not active then return end
    Claim(state)
    -- 排著要清的模型不佔夾邊範圍（檔頭）：換成物品提示時那一幀就不必讓；同一個單位重跑會在同一幀認領（Claim 清掉旗標）再算回來
    state.modelReleasing = true
    Reclamp(tip, state)
    local token = state.modelReleaseToken
    C_Timer.After(0, function()
        if state.modelReleaseToken ~= token then return end    -- 同一幀被認領了
        Log("Release：下一幀沒人認領 ⇒ 清掉")
        Model.Clear(tip)
    end)
end

-- 頭像資源串流完成：載成功但還是空的（fileID nil）再補一次
local function Heal()
    for _, tip in ipairs({ GameTooltip, _G.MiliUITip_Preview }) do
        local state = Skin.Get(tip)
        if state and state.modelSlots then
            for _, slot in pairs(state.modelSlots) do
                local model = slot.model
                if model and slot.loaded and model:IsVisible() and FileID(model) == nil
                    and (slot.heals or 0) < HEAL_MAX then
                    Log("%s PORTRAITS_UPDATED：模型還是空的，補 SetUnit", slot.kind)
                    local heals = slot.heals or 0
                    slot.loaded = nil
                    slot.want = { unit = slot.unit, guid = slot.guid, form = slot.form, display = slot.display,
                                  tries = 0, heals = heals + 1, nextTry = 0 }
                    Load(slot)
                end
            end
        end
    end
end

local watcher = CreateFrame("Frame")
-- 永恆版沒有這個事件的話 RegisterEvent 會報錯 ⇒ pcall，沒有就少一道補救
if pcall(watcher.RegisterEvent, watcher, "PORTRAITS_UPDATED") then
    watcher:SetScript("OnEvent", function()
        xpcall(Heal, ns.ReportError)
    end)
end
