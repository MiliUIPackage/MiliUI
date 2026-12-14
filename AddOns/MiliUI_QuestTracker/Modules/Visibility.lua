------------------------------------------------------------
-- 什麼時候該把清單摺起來
--
-- 兩個來源疊在一起：
--   * 手動 —— 玩家自己點標題列。這是一個明確的意圖，所以存檔，重載之後還在。
--   * 自動 —— 情境條件（團本首領戰之類）。這是暫時狀態，離開該情境就自己展開，
--             永遠不寫進存檔，否則玩家會發現「打完王之後清單再也回不來」。
--
-- 自動摺疊期間手動展開叫做「偷看」：這一趟保持展開，但**下一次**自動條件重新
-- 成立時再摺一次。沒有這層的話只有兩種都不好的行為——手動展開被下一幀的自動
-- 條件立刻摺回去（按鈕像壞的），或是偷看一次就永久關掉自動摺疊。
--
-- ⚠ 自動摺疊期間的點擊**一律只動偷看、不寫存檔**：展開＝開始偷看、再摺起來＝偷看結束。
--   2026-12-14 實機回報：進探究自動摺起、偷看打開再關上，出來之後清單一直摺著——
--   舊寫法把「偷看完順手摺回去」記成了手動摺疊。手動摺疊的存檔只在沒有自動條件時才改，
--   進情境前是什麼，出情境就回到什麼。
--
-- 摺著的時候要不要把場景那一段留著（visibility.keepScenario，「保留事件進度」）
-- 也在這裡判，怎麼留是 Core/Tracker.lua 的事（部分摺疊）。
------------------------------------------------------------
local _, ns = ...

ns.Visibility = {}
local V = ns.Visibility
local T = ns.Tracker

local folded      = false   -- 目前實際狀態
local autoActive  = false   -- 上一次算出來的自動條件
local peeking     = false   -- 自動摺疊期間玩家手動展開了

-- GetInstanceInfo 每次評估都問一遍太浪費（戰鬥開始／結束都會走到這裡），
-- 而副本類型只在換區域時會變
local instanceType = "none"
local inEncounter  = false

local function RefreshInstanceType()
    instanceType = select(2, GetInstanceInfo()) or "none"
end

-- 坐載具：只認**有載具快捷列**的那種（UnitHasVehicleUI）。
-- 不用 UnitInVehicle：雙人坐騎的乘客座、計程車式的護送載具也算「在載具上」，
-- 那時候清單沒有理由收；要讓位的是開砲台、駕駛任務載具這種畫面被載具 UI 佔掉的情況。
-- 明文 true 才算（秘密值／API 不在／拋錯 ＝ 不成立）。
local function InVehicle()
    if not UnitHasVehicleUI then return false end
    local ok, v = pcall(UnitHasVehicleUI, "player")
    if not ok or ns.Secret.IsSecret(v) then return false end
    return v == true
end

-- walk-in 隊伍：C_PartyInfo.IsPartyWalkIn（MiliUI_QoL 的探究標記鈕同一個判斷）。
-- ⚠ 不要用 C_DelvesUI.HasActiveDelve(mapID)：在探究裡重新登入時它會失準。
-- 明文 true 才算
local function WalkIn()
    if not (C_PartyInfo and C_PartyInfo.IsPartyWalkIn) then return false end
    local ok, v = pcall(C_PartyInfo.IsPartyWalkIn)
    if not ok or ns.Secret.IsSecret(v) then return false end
    return v == true
end

-- 探究 ＝ 副本類型是 "scenario"（探究回報的是 scenario、難度 208，不是 party——所以
-- 「地城副本中」管不到它，另開一條）**而且**是 walk-in 隊伍。
-- ⚠ 只看 IsPartyWalkIn 會出本後一直摺著（2026-12-14 實機回報：進探究／時光地城，出來還是摺著）。
--   離開探究那一刻它還回 true（Plumber 為此強制延後 0.5 秒、MiliUI_DamageMeters 延 1 秒），
--   隊伍還在的話可能更久。副本類型在 PLAYER_ENTERING_WORLD 當下就換回 "none"，
--   拿它當閘就不必賭那支什麼時候才變回 false
local function InDelve()
    return instanceType == "scenario" and WalkIn()
end

local function ComputeAuto()
    local v = ns.db and ns.db.visibility
    if not v then return false end

    if v.combat and InCombatLockdown() then return true end
    if v.arena and instanceType == "arena" then return true end
    if v.battleground and instanceType == "pvp" then return true end
    if v.raid and instanceType == "raid" then return true end
    if v.raidBoss and instanceType == "raid" and inEncounter then return true end
    if v.dungeon and instanceType == "party" then return true end
    if v.delve and InDelve() then return true end
    if v.vehicle and InVehicle() then return true end
    if v.mythicPlus then
        -- 面板模組用副本資訊判斷（打完鑰石到出副本之前都算），跟面板同一個口徑；
        -- 它還沒載入時退回 IsChallengeModeActive
        if ns.MythicPlus and ns.MythicPlus.IsInChallenge() then return true end
        if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive
           and C_ChallengeMode.IsChallengeModeActive() then
            return true
        end
    end
    return false
end

-- 摺著的時候場景那一段要不要留著（Core/Tracker.lua 的部分摺疊會問這支）。
-- 鑰石中而且計時面板開著時照樣整份摺：面板已經有首領清單，暴雪的鑰石區塊再留一份就重複了。
-- 面板關著的人則留暴雪自己的鑰石區塊
local function KeepScenario()
    local v = ns.db and ns.db.visibility
    if not (v and v.keepScenario) then return false end
    local mp = ns.db.mythicPlus
    if mp and mp.enabled and ns.MythicPlus and ns.MythicPlus.IsInChallenge() then
        return false
    end
    return T.HasTopContent()
end

function V.IsFolded() return folded end

-- 報告用：問 player 一次，秘密值印 <secret>
local function Probe(fn)
    if not fn then return "nil" end
    local ok, v = pcall(fn, "player")
    if not ok then return "error" end
    if ns.Secret.IsSecret(v) then return "<secret>" end
    return tostring(v)
end

-- /mquest debug 用：條件＝開關/現況（現況不管開沒開都照實印）
function V.DiagLines()
    local v = ns.db and ns.db.visibility or {}
    local function f(on, now) return (on and "on" or "off") .. "/" .. tostring(now and true or false) end
    return {
        ("auto=%s peeking=%s manual=%s instanceType=%s inEncounter=%s"):format(
            tostring(autoActive), tostring(peeking), tostring(ns.db and ns.db.folded or false),
            tostring(instanceType), tostring(inEncounter)),
        ("vehicle=%s (UnitHasVehicleUI=%s UnitInVehicle=%s) combat=%s"):format(
            f(v.vehicle, InVehicle()), Probe(UnitHasVehicleUI), Probe(UnitInVehicle),
            f(v.combat, InCombatLockdown())),
        ("delve=%s (walkIn=%s) keepScenario=%s (topContent=%s partial=%s)"):format(
            f(v.delve, InDelve()), tostring(WalkIn()), f(v.keepScenario, KeepScenario()),
            tostring(T.HasTopContent()), tostring(T.IsPartial())),
    }
end

function V.Evaluate()
    if not ns.db then return end
    local auto = ComputeAuto()

    -- 自動條件翻轉就結束偷看：「不成立→成立」是新的一次自動摺疊；「成立→不成立」
    -- 是情境結束，偷看只在自動摺疊期間有意義，留著會蓋掉玩家原本的手動摺疊
    if auto ~= autoActive then peeking = false end
    autoActive = auto

    -- 偷看蓋過一切（包括進情境前就手動摺著的）：這一趟要看就給看
    local want = (ns.db.folded or auto) and not peeking
    if want == folded then
        -- 摺疊沒變，但場景內容／「保留事件進度」可能變了（進出事件、改設定）
        T.RefreshKeep()
        return
    end
    folded = want
    T.SetHidden(folded)
    ns.Fire("FoldChanged", folded)
end

function V.ToggleManualFold()
    if not ns.db then return end
    if autoActive then
        -- 自動摺疊期間：只切換偷看，存檔不動（見檔頭）。摺著＝開始偷看，展開中＝偷看結束
        peeking = folded
    elseif folded then
        ns.db.folded = false
        peeking = false
    else
        ns.db.folded = true
        peeking = false
    end
    V.Evaluate()
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
ns.RegisterCallback("Init", "visibility", function()
    RefreshInstanceType()
    T.SetKeepTopProvider(KeepScenario)

    local evt = CreateFrame("Frame")
    for _, e in ipairs({
        "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "ENCOUNTER_START", "ENCOUNTER_END",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET",
        -- 場景開始／換階段／結束：探究判斷與「保留事件進度」都要重看一次
        "SCENARIO_UPDATE", "SCENARIO_COMPLETED",
        -- 載具 UI 的換上／換下。UNIT_ENTERED_VEHICLE 在轉場「開始」就送出，那一刻
        -- UnitHasVehicleUI 不保證已經是終值，所以快捷列換好的這個再問一次
        "UPDATE_VEHICLE_ACTIONBAR",
    }) do
        evt:RegisterEvent(e)
    end
    -- walk-in 隊伍狀態變了（進出探究）。舊版本沒有這個事件，對不存在的事件 RegisterEvent 會拋錯
    if C_EventUtils and C_EventUtils.IsEventValid and C_EventUtils.IsEventValid("WALK_IN_DATA_UPDATE") then
        evt:RegisterEvent("WALK_IN_DATA_UPDATE")
    end
    evt:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
    evt:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
    evt:SetScript("OnEvent", function(_, event)
        if event == "ENCOUNTER_START" then
            inEncounter = true
        elseif event == "ENCOUNTER_END" then
            inEncounter = false
        elseif event == "PLAYER_ENTERING_WORLD" then
            -- 漏掉的 ENCOUNTER_END（傳送出去、斷線重連）會讓旗標卡在 true，
            -- 之後整趟都摺著。換場景一律清乾淨
            inEncounter = false
            RefreshInstanceType()
            -- 過圖那一刻 IsPartyWalkIn 不保證已經是終值（探究裡重登尤其），晚一點再問一次
            T.Defer("walkInFold", V.Evaluate, 1)
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            RefreshInstanceType()
        elseif event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
            -- 轉場還沒完成時讀到的值可能是舊的，晚一點再補一次（同 key 合併）
            T.Defer("vehicleFold", V.Evaluate, 0.3)
        end
        V.Evaluate()
    end)

    -- 存檔裡摺著就先摺起來。⚠ 直接呼叫 Evaluate 而不是等事件：登入時
    -- PLAYER_ENTERING_WORLD 已經在我們註冊之前派送過了
    if ns.db.folded then
        folded = false          -- 逼 Evaluate 看到狀態有變，真的去執行隱藏
        V.Evaluate()
    end
    -- 在探究裡登入／重載：同上，PLAYER_ENTERING_WORLD 那條補問輪不到我們，這裡自己排一次
    T.Defer("walkInFold", V.Evaluate, 1)
end)

ns.RegisterCallback("Apply", "visibility", function()
    V.Evaluate()
end)
