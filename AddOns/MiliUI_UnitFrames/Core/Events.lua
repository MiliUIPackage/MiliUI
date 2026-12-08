------------------------------------------------------------
-- 事件引擎：事件 → 刷新桶 對照集中在這裡，單一 frame 分派
-- Metro：共用 ticker（tot/focustarget 換人偵測、施法條秘密模式等）
------------------------------------------------------------
local _, ns = ...

ns.Events = {}
-- 共用層的 Libs/MiliUIWidgets/Metro.lua 先載入、已經放了 ns.Metro.New；這裡往同一張表
-- 加 Add／Remove／Bind，不整張換掉（換掉會讓共用層那支變成死碼）
ns.Metro = ns.Metro or {}

local eventFrame = CreateFrame("Frame")

------------------------------------------------------------
-- 單位事件 → 刷新桶
--
-- ⚠ 這裡的分桶就是效能本身。以前 UNIT_FACTION / UNIT_FLAGS / UNIT_MODEL_CHANGED
-- 這些通通對到 identity，而 identity 會跑**所有**元件——包含彈光環容器（強制整組
-- 重掃）和重載 3D 模型。等於進出一次戰鬥、改一次 PvP 旗標就付一次全量重畫。
--
--   unitchanged  這個框現在看的是**另一個單位**了 → 全量（只有這個桶跑所有元件）
--   info         名字／等級／分類 → 只有文字
--   reaction     陣營／旗標 → 只有顏色與狀態文字
--   portrait     模型換了 → 只有頭像
--   health / power / powertype / death   數值類，照舊
--   metro        輪詢（超出距離）
------------------------------------------------------------
local UNIT_EVENT_BUCKET = {
    UNIT_HEALTH = "health",
    UNIT_MAXHEALTH = "health",
    UNIT_HEAL_PREDICTION = "health",
    UNIT_ABSORB_AMOUNT_CHANGED = "health",
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = "health",
    -- 最大生命值被 debuff 壓低／恢復 → 只重排血條的損失段（Elements/Health.lua）。
    -- ⚠ 這個事件在 TrackerOnEvent 裡**不看 arg1**，理由見 NO_ROUTE_EVENT
    UNIT_MAX_HEALTH_MODIFIERS_CHANGED = "maxhploss",
    -- ⚠ 自然回復／衰減時 UNIT_POWER_UPDATE **兩秒才來一次**（只有花費與回滿會即時送），
    -- 只掛它的症狀是「貓德／盜賊等能量時條和數字每兩秒跳一格」。平滑的那條是
    -- FREQUENT；暴雪自己的玩家框更狠，是每幀輪詢 UnitPower。
    -- UPDATE 不拿掉：它在 FORCE_EVENT 裡當「回滿」這個終點狀態的保底，理由見那裡。
    UNIT_POWER_FREQUENT = "power",
    UNIT_POWER_UPDATE = "power",
    UNIT_MAXPOWER = "power",
    UNIT_DISPLAYPOWER = "powertype",
    UNIT_CONNECTION = "death",
    UNIT_NAME_UPDATE = "info",
    UNIT_LEVEL = "info",
    UNIT_CLASSIFICATION_CHANGED = "info",
    UNIT_FACTION = "reaction",
    UNIT_FLAGS = "reaction",
    -- ⚠ 這兩個語意不同，不可以合併：
    --   model    模型真的換了（變身／幻化／變形術）→ 3D 要重載
    --   portrait 頭像貼圖該更新（主要是 2D 那條路）→ 3D **不可以**重載，
    --            這個事件在戰鬥中會反覆來，每次重載就是肉眼可見的閃爍
    UNIT_MODEL_CHANGED = "model",
    UNIT_PORTRAIT_UPDATE = "portrait",
    -- 仇恨狀態（UnitThreatSituation 的 0-3/nil）變了 → 只有血條的仇恨提醒。
    -- 帶的是自己這個 token（暴雪的 PlayerFrame 也是比對 unit == "player"），
    -- 不是怪的 token —— 那是 UNIT_THREAT_LIST_UPDATE，這裡用不到。
    UNIT_THREAT_SITUATION_UPDATE = "threat",
}

-- ⚠⚠ 這幾個事件**不吃同幀去重**（戳記照寫，只是不吃它跳過）。
--
-- 它們帶的是「值」本身，而且對應的狀態可能是**終點**：死亡之後血量不再變動，
-- 同幀第二波派送被戳記擋掉就永遠等不到下一次補救，血條會停在死前那一格。
-- 完整理由寫在 Core/UnitFrame.lua 的「同幀去重」那段。
--
-- 只列帶值的：absorb 家族（UNIT_ABSORB_AMOUNT_CHANGED 等）**刻意不列** ——
-- 護盾會持續產生事件，過期一幀下一幀就自我修復，而它們正是同幀重複派送的大宗，
-- 去重省下來的就是它們。
--
-- 身分事件同理（EUI 的引擎把這組叫 IDENTITY_EVENTS，一樣繞過戳記）：名字／等級／
-- 分類都是終點狀態，換人之後 UNIT_NAME_UPDATE 只會來一次，同幀被 info 戳記擋掉
-- 就永遠停在舊名字。這三個事件一場戰鬥來不了幾次，多畫一次的成本可以忽略。
--
-- 仇恨也是：怪死掉那一幀常常連續來「3 → nil」兩波，第二波被擋掉就停在「亮」，
-- 閃到下一個仇恨事件或脫戰才熄。一場戰鬥來沒幾次，同樣不值得去重。
--
-- 能量刻意拆兩半：UNIT_POWER_FREQUENT **吃去重** —— 回能時低幀數下一幀來好幾次，
-- 而且下一點能量馬上又會來，過期一幀自我修復。UNIT_POWER_UPDATE **不吃** —— 它只在
-- 花費、回滿、以及回能中每兩秒才來，量很小，而「回滿」是終點狀態：之後不再有任何
-- 能量事件，同幀最後那一波 FREQUENT 被擋掉的話條就停在 99。UPDATE 在回滿時必送，
-- 放它繞過戳記就是那一格的保底。UNIT_MAXPOWER 比照 UNIT_MAXHEALTH。
local FORCE_EVENT = {
    UNIT_HEALTH = true,
    UNIT_MAXHEALTH = true,
    UNIT_POWER_UPDATE = true,
    UNIT_MAXPOWER = true,
    UNIT_NAME_UPDATE = true,
    UNIT_LEVEL = true,
    UNIT_CLASSIFICATION_CHANGED = true,
    UNIT_THREAT_SITUATION_UPDATE = true,
    -- debuff 掉了那一波就是終點（之後不會再來），被擋掉的話損失段會一直掛著
    UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}

-- ⚠ 這幾個事件**不拿 arg1 路由**。12.1 的 API 文件把它們標成 SecretPayloads，
-- 而 unit token 本身就可能是秘密字串（READY_CHECK 實測過）：拿來 `~=` 比對，或當
-- 下面 census 的 table key，都是 tainted 程式碰秘密值的硬錯誤。
-- RegisterUnitEvent 已經在 C 端濾過 token，進得來的就是這顆 tracker 註冊的單位；
-- 唯一的誤差是副 token（寵物框也收 player 的），多重讀一次自己的單位而已，不會讀錯人。
--
-- ⚠ 而且這幾個**延一幀才處理**，不在 OnEvent 裡同步重畫。文件標了 SynchronousEvent，
-- 我們無法證明它永遠不會在暴雪的 secure 流程裡被派送（入口 2：按 Tab 的 TargetUnit、
-- 按技能的 UseAction 都會同步派送事件，見 .claude/notes/wow-121-addon-code-in-secure-stack.md）。
-- 同步跑的話整條按鍵流程會被染成我們的。它是低頻事件、只動版面，延一幀沒有視覺差別。
-- 同一幀來好幾次只排一次（複合 token 的 tracker 實測一次變化收到 4 次）：
-- 處理時讀的是 API 的當下值，排幾次結果都一樣。
local NO_ROUTE_EVENT = {
    UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}

local function FlushNoRoute(tracker, event)
    tracker.noRoutePending[event] = nil
    local uf = tracker.uf
    if uf and uf:IsVisible() then
        ns.Refresh(uf, UNIT_EVENT_BUCKET[event], FORCE_EVENT[event])
    end
end

local RefreshFrame

-- unitToken 是**單位**（事件帶來的 token）。同一個 token 可能有兩個框在畫：隊伍裡的自己那格
-- （partyplayer）畫 player、它的目標條畫 target（見 Core/Init.lua 的 ns.SELF_TWIN）⇒ 兩個框都刷。
-- 自己那格沒生出來時 ns.frames 查不到，多一次查表而已
local function RefreshUnit(unitToken, bucket, force, src)
    RefreshFrame(unitToken, bucket, force, src)
    local twin = ns.SELF_TWIN[unitToken]
    if twin then RefreshFrame(twin, bucket, force, src) end
end

-- 刷一個框鍵（ns.frames 的鍵）
function RefreshFrame(unitToken, bucket, force, src)
    local uf = ns.frames[unitToken]
    if not uf then return end
    if uf:IsVisible() then
        ns.Refresh(uf, bucket, force, src)
    elseif bucket == "unitchanged" then
        -- 這裡是「換目標之後停在舊單位」三個可能的漏點之一：事件延到下一幀才處理，
        -- 處理時框剛好不可見（unit watch 的顯示最多慢 0.2 秒）就整次略過，
        -- 之後全靠 OnShow 補畫。記下來，時間線上就看得到有沒有補到。
        uf.ucSkipHidden = (uf.ucSkipHidden or 0) + 1
        ns.LogRefresh("UC-skip(不可見) %s src=%s shown=%s gate=%s/%s", unitToken, src or "?",
            tostring(uf:IsShown()), tostring(uf.visDriver and uf.visDriver:IsShown()),
            tostring(uf.visGate and uf.visGate:IsShown()))
    end
end

------------------------------------------------------------
-- 每個 unit token 一顆 tracker frame
--
-- 全域 RegisterEvent 的語意是「**每一個**單位的事件都送進 Lua，我們才判斷關不關
-- 自己的事」。20 人團隊戰裡 raid1-20、寵物、名條、首領的 UNIT_HEALTH 全部都會來，
-- 而我們只在乎 11 個 token —— 九成以上是白工。RegisterUnitEvent 讓客戶端在 C 端
-- 就過濾掉。
--
-- 副 token 在**註冊期**就一起收：玩家框同時收 player 與 vehicle、
-- 寵物框同時收 pet 與 player。這樣進出載具時 uf.unit 換掉就好，事件完全不用重註冊。
------------------------------------------------------------
-- 鍵是**框鍵**：隊伍裡的自己那格（partyplayer）跟真正的玩家框一樣跟載具，也收 vehicle
local SECONDARY_TOKEN = { player = "vehicle", partyplayer = "vehicle", pet = "player" }
local trackers = {}

-- ⚠ 副 token 的事件要**擋掉**。上面那段讓一顆 tracker 同時收兩個 token，好處是
-- 載具切換不必重註冊；代價是**沒在載具裡的時候**，寵物框照樣收得到 player 的事件
-- （寵物框註冊的是 pet + player）。少了這道閘就是「玩家每次掉血都讓寵物框跑一次
-- 完整 health 重畫」——cache 消毒＋血條計算器＋所有訂閱 health 桶的文字 tag，
-- 而那次重畫讀的是 pet，跟事件毫無關係。獵人／術士／邪騎／法師整場戰鬥都在付。
--
-- ⚠⚠ 閘只在 `uf.unit == uf.baseUnit`（框正在畫它原本的單位）時生效，不是無條件
-- 比對 uf.unit。這個保守版本當初是為了避開「不確定引擎用哪個 token 派送」而寫的，
-- 日常情況（99% 的時間）該擋的全擋掉，一旦框被重新對應到別的 token 就整個放行。
--
-- ⚠⚠ **不要收緊成單純的 `unit ~= uf.unit`。** 註解原本留著「哪天實測確認過就可以
-- 收緊」的問號，2026-08-20 在有載具 UI 的載具上量到答案了 ——
-- 下面那張 census 印出來是 `player=player×2,vehicle×4`、`pet=pet×4,player×2`：
-- **兩個 token 都會派送**，而且技能可能掛在 "player" 上報，即使框已經被對應成
-- "vehicle"。收緊等於把 player 那半全部擋掉，玩家框整趟車不更新。
--
-- 這不是假想的故障：Elements/Castbar.lua 的施法條閘當初就是寫成嚴格比對，症狀是
-- 「在載具上施法，施法條長在寵物框（那格這時畫的是你自己）」，玩家框永遠空的。
-- 那邊的修法是把「框在畫誰」跟「這條在畫誰的施法」拆成兩個欄位，見那支的
-- AcceptCastEvent；這裡則是維持全放行——刷新讀的是 uf.unit，多跑幾次不會讀錯單位。
local function TrackerOnEvent(self, event, unit)
    local uf = self.uf
    if not (uf and uf:IsVisible()) then return end
    if NO_ROUTE_EVENT[event] then
        -- 這裡只記帳，理由見 NO_ROUTE_EVENT。arg1 一個位元組都不碰（連傳進 Defer 都不傳）
        local pending = self.noRoutePending
        if not pending then pending = {}; self.noRoutePending = pending end
        if not pending[event] then
            pending[event] = true
            ns.Defer(FlushNoRoute, self, event)
        end
        return
    end
    if uf.unit == uf.baseUnit then
        -- 一般情況（99% 的時間）：只理會這個框正在畫的那個 token
        if unit ~= uf.unit then return end
    else
        -- 框被重新對應（載具）：兩個 token 都放行，並記下**實際**收到的是哪一個。
        -- 這張表就是「上面那道閘能不能收緊」的唯一證據，`/muf debug` 印得出來：
        --   只出現 vehicle ⇒ 引擎按實際 token 派送，閘可以收緊成單純的 unit ~= uf.unit
        --   出現 player    ⇒ 收緊會把載具中的事件擋掉，保守版本是必要的
        -- 只在被重新對應時才配置，日常路徑一個位元組都不花。
        local census = uf.tokenCensus
        if not census then census = {}; uf.tokenCensus = census end
        census[unit] = (census[unit] or 0) + 1
    end
    local bucket = UNIT_EVENT_BUCKET[event]
    if bucket then ns.Refresh(uf, bucket, FORCE_EVENT[event]) end
end

-- 單位框生出來時呼叫（SpawnUnitFrame）
-- ⚠ tracker 用**框鍵**（uf.frameKey）當索引、註冊的是 token（uf.baseUnit）。隊伍裡的自己那格與真正的
--   玩家框都畫 player：各自一顆 tracker、各自 RegisterUnitEvent("player")，C 端照樣兩顆都送 ⇒
--   「player 的單位事件同時刷新兩個框」不必另外分派。用 token 當索引的話後生的那個會把 t.uf 搶走，
--   真正的玩家框從此收不到任何單位事件。
-- 副 token（載具）也照框鍵查：真正的玩家框與隊伍裡的自己那格收 vehicle（兩者都開 toggleForVehicle，見
-- SpawnUnitFrame）；自己的目標條（target）不收。
function ns.Events.AttachUnit(uf)
    local token = uf.baseUnit
    local key = uf.frameKey or token
    local t = trackers[key]
    if t then t.uf = uf; return end
    t = CreateFrame("Frame")
    t.uf = uf
    t:SetScript("OnEvent", TrackerOnEvent)
    trackers[key] = t
    local secondary = SECONDARY_TOKEN[key]
    for event in pairs(UNIT_EVENT_BUCKET) do
        -- 麵包屑同 Reg()：ADDON_ACTION_FORBIDDEN 不會說是哪個事件
        ns.trace = "RegisterUnitEvent(" .. event .. ")"
        if secondary then
            pcall(t.RegisterUnitEvent, t, event, token, secondary)
        else
            pcall(t.RegisterUnitEvent, t, event, token)
        end
        ns.trace = nil
    end
end

------------------------------------------------------------
-- 註冊簿
--
-- ⚠ 這一段必須排在 SPECIAL／SCOPED／Start 之前：Lua 的 local 只對「宣告之後」的
-- 程式碼可見，宣告在下面的話上面那些函式體會抓到同名的**全域 nil** 而靜默失效
-- （這個 repo 已經踩過兩次：Tags 的 _CSU、Totems 的 previewOn）。
------------------------------------------------------------
-- callback key 查表算一次就好。原本每次派發都現串 "EVENT_" .. event，
-- 而 UNIT_AURA 這種在團隊戰是每秒數百次的量。
local FIRE_KEY = setmetatable({}, { __index = function(t, event)
    local k = "EVENT_" .. event
    t[event] = k
    return k
end })

local externalEvents = {}      -- [event] 註冊在全域 eventFrame 上的
local unitScoped = {}          -- [event] 有任何 token 走過 unit 範圍註冊（不可再上全域，會雙送）
local unitRegistered = {}      -- [event.."/"..token] 這個組合註冊過了
local unitFrames = {}          -- unit token → frame

-- 麵包屑：ADDON_ACTION_FORBIDDEN 只會告訴我們「Frame:RegisterEvent()」，
-- 不會說是哪個事件。註冊前先記下來，攔截器就能指名（見 Core/Init.lua）
local function Reg(event)
    ns.trace = "RegisterEvent(" .. tostring(event) .. ")"
    pcall(eventFrame.RegisterEvent, eventFrame, event)
    ns.trace = nil
end

local SCOPED        -- 前置宣告：UnitReg 的處理器要查它，實體定義在 SPECIAL 後面

-- 只關心特定單位的事件走這裡：RegisterUnitEvent 讓客戶端在 C 端就過濾掉，
-- 不相干的單位根本不會進 Lua。全域 RegisterEvent 是「每個單位都送進來、
-- 我們才判斷關不關自己的事」，團隊戰差距很大。
--
-- 同一個 token 的所有事件共用一顆 frame。處理器同時服務兩種來源：
-- SCOPED 的內部邏輯（有定義才跑）與外部訂閱者的 callback。
local function DispatchScoped(ev, unit, ...)
    local def = SCOPED[ev]
    if def then def.fn(unit) end
    ns.Fire(FIRE_KEY[ev], unit, ...)
end

local function UnitReg(event, token, token2)
    local f = unitFrames[token]
    if not f then
        f = CreateFrame("Frame")
        -- 只記帳，工作延到下一幀（UNIT_TARGET 會在 TargetUnit 的 secure 流程裡
        -- 同步派送）—— 見下面 ns.Defer 的說明
        f:SetScript("OnEvent", function(_, ...) ns.Defer(DispatchScoped, ...) end)
        unitFrames[token] = f
    end
    ns.trace = "RegisterUnitEvent(" .. tostring(event) .. ")"
    pcall(f.RegisterUnitEvent, f, event, token, token2)
    ns.trace = nil
    return f
end

------------------------------------------------------------
-- 隊伍框（party1-4）換人
--
-- partyN 指到誰由名冊順序決定：有人離隊，後面的人整排往前遞補，框**保持顯示**
-- 卻換了一個人 —— RegisterUnitWatch 不會 Hide/Show（token 一直存在），沒有
-- OnShow 可以補畫，唯一的訊號是 GROUP_ROSTER_UPDATE。
--
-- ⚠ 不能每次 GROUP_ROSTER_UPDATE 都推 unitchanged：這個事件很吵（換職責、換拾取方式、
--   隊友上下線都會來），而 unitchanged 是全量重畫（重載 3D 頭像、彈光環容器），
--   無差別推就是每次都閃一下。只有 GUID 真的換了才推；隊長圖示／職責圖示這些
--   「人沒換、狀態變了」的由上面那行 reaction 桶負責。
-- GUID 讀不到（秘密值，理論上隊友不會，見 notes 的 wow-121-unit-api-secrets）就當作換人了：
--   失敗方向朝「重畫」，不朝「停在上一個人」（同 Units.lua 的 UnitChanged）。
-- 換人之後光環容器與驅散高亮也要重戳（Elements/Auras.lua 訂 PartyUnitChanged），
-- 理由同目標框：動態 token 換人，容器不會自己重解析。
--
-- 隊伍框沒啟用時 ns.frames.partyN 全是 nil，這裡四次查表就結束，不讀任何 API。
------------------------------------------------------------
local PARTY_TOKENS = { "party1", "party2", "party3", "party4" }

local function RefreshPartyMembers()
    for i = 1, #PARTY_TOKENS do
        local token = PARTY_TOKENS[i]
        local uf = ns.frames[token]
        if uf then
            local guid
            if UnitExists(token) then guid = UnitGUID(token) end     -- UnitExists 回明文布林
            local changed
            if ns.IsSecret(guid) or ns.IsSecret(uf.rosterGuid) then
                changed = true
            else
                changed = guid ~= uf.rosterGuid
            end
            uf.rosterGuid = guid
            if changed and guid ~= nil then
                RefreshUnit(token, "unitchanged", nil, "roster")
                if uf:IsVisible() then ns.Fire("PartyUnitChanged", uf) end
            end
        end
    end
end

-- 非單位事件（沒有 unit 參數，或參數不是「這個框在看的單位」）走全域 frame。
-- 這些都是低頻事件，留在全域沒有成本問題。
local SPECIAL = {
    PLAYER_TARGET_CHANGED = function()
        RefreshUnit("target", "unitchanged", nil, "ptc")
        RefreshUnit("targettarget", "unitchanged", nil, "ptc")
        RefreshUnit("targettargettarget", "unitchanged", nil, "ptc")
    end,
    PLAYER_FOCUS_CHANGED = function()
        RefreshUnit("focus", "unitchanged", nil, "pfc")
        RefreshUnit("focustarget", "unitchanged", nil, "pfc")
    end,
    -- 首領上場／換階段。首領的目標框也要推：bossNtarget 指到誰完全跟著 bossN 走，
    -- 而它自己沒有任何事件。
    INSTANCE_ENCOUNTER_ENGAGE_UNIT = function()
        for i = 1, 5 do
            RefreshUnit("boss" .. i, "unitchanged", nil, "engage")
            RefreshUnit("boss" .. i .. "target", "unitchanged", nil, "engage")
        end
    end,
    -- 隊伍組成變了：影響的是隊長圖示與陣營色，不是「換人」。
    -- ⚠ 要刷**所有**框不是只刷玩家：隊長圖示畫在每個框上（目標、目標的目標、寵物都可能
    -- 是隊友），只刷玩家的話別人的隊長圖示會停在舊狀態，直到那個框因為別的原因重畫。
    GROUP_ROSTER_UPDATE = function()
        ns.RefreshAll("reaction")
        RefreshPartyMembers()
    end,
    -- 隊長換人。GROUP_ROSTER_UPDATE **不涵蓋這個**——組成沒變、只是權杖換人時
    -- 只會發這一個事件。同樣走 reaction 桶（隊長圖示在裡面）
    PARTY_LEADER_CHANGED = function()
        ns.RefreshAll("reaction")
    end,
    PLAYER_ENTERING_WORLD = function()
        ns.RefreshAll("unitchanged", "pew")
    end,
    -- 生死狀態。
    -- ⚠ 這三個是**全域**事件，不是 UNIT_ 事件，所以不會經過上面那張 unit 事件表。
    -- 少了它們的症狀是：跑屍復活之後「靈魂」字樣不會消失 —— cache.ghost 其實已經
    -- 被 UNIT_HEALTH 那條路更新了，但顯示「靈魂」的文字訂閱的是 **death 桶**，
    -- 而 death 桶只有 UNIT_CONNECTION 會推，所以那顆文字根本沒有重畫的機會。
    -- 三個都收：PLAYER_DEAD（倒地）、PLAYER_UNGHOST（從靈魂變回活人）、
    -- PLAYER_ALIVE（放棄屍體變靈魂，以及登入時）。都是罕見事件，成本可以忽略。
    -- 一律 force：生死是終點狀態，被同幀稍早的重畫吃掉就等不到下一次了（同 FORCE_EVENT）。
    PLAYER_DEAD = function()
        RefreshUnit("player", "death", true)
    end,
    PLAYER_ALIVE = function()
        RefreshUnit("player", "death", true)
    end,
    PLAYER_UNGHOST = function()
        RefreshUnit("player", "death", true)
    end,
    -- AFK／DND。不是 UNIT_ 事件，不確定 RegisterUnitEvent 吃不吃，留在全域比較保險
    PLAYER_FLAGS_CHANGED = function(unit)
        RefreshUnit(unit, "reaction")
    end,
    -- UNIT_PET：寵物換了（arg 是主人）。
    -- 寵物的目標框也要跟著重畫：換了一隻寵物，"pettarget" 指向的當然是另一個單位，
    -- 而 UNIT_TARGET 只在**寵物自己換目標**時才發。
    UNIT_PET = function(unit)
        if unit == "player" then
            RefreshUnit("pet", "unitchanged", nil, "unit_pet")
            RefreshUnit("pettarget", "unitchanged", nil, "unit_pet")
        end
    end,
    -- 寵物專精（寵物專精色）。叫出寵物時專精資料不保證比 UNIT_PET 早到，這個是補救點。
    -- 只換顏色 ⇒ reaction 桶（專精在 Cache 的 flag 組重讀，血條與能量條都訂閱它），
    -- 不走 unitchanged：那會重載 3D 頭像，叫寵物時連閃兩次。
    -- force：同一次 flush 裡稍早若有別的事件推過 reaction，那次讀的是舊專精。
    PET_SPECIALIZATION_CHANGED = function()
        RefreshUnit("pet", "reaction", true, "petspec")
    end,
}

------------------------------------------------------------
-- 有 unit 參數、但我們只在乎少數 token 的事件
--
-- UNIT_TARGET 以前掛在全域 eventFrame 上，也就是 20 人團隊裡**每一個人**換目標都會
-- 進 Lua，我們才判斷是不是 target／focus —— 九成以上是白工，正好是這個檔案在別處
-- 用 RegisterUnitEvent 避掉的那件事。
--
-- 這顆 frame 同時做兩件事：跑我們自己的邏輯，以及 ns.Fire 給外部訂閱者（光環模組要用）。
-- 所以 ns.Events.Register("UNIT_TARGET", …) 不可以再把它掛上全域 —— 由下面
-- unitScoped 的守衛擋掉。
------------------------------------------------------------
-- ⚠ tokens 可以超過兩個：`RegisterUnitEvent` 一次最多吃兩個 token，所以 Start()
-- 是**兩個一組**分批註冊的（見那裡）。每一組自成一顆 frame，不會重複派送。
local TARGET_FRAME_OF = {
    target = "targettarget", focus = "focustarget", pet = "pettarget",
}
for i = 1, 5 do TARGET_FRAME_OF["boss" .. i] = "boss" .. i .. "target" end
for i = 1, 4 do TARGET_FRAME_OF["party" .. i] = "party" .. i .. "target" end

SCOPED = {
    UNIT_TARGET = {
        -- ⚠ 這裡的順序決定下面怎麼兩個一組分批註冊，但**分組本身沒有意義** ——
        -- 純粹是 RegisterUnitEvent 一次只吃兩個 token 的產物，派送時只看 unit 參數。
        tokens = { "target", "focus", "pet", "boss1", "boss2", "boss3", "boss4", "boss5" },
        fn = function(unit)
            local key = TARGET_FRAME_OF[unit]
            if key then RefreshUnit(key, "unitchanged", nil, "unit_target") end
            -- 目標換目標＝目標的目標換人，它的目標（也就是這一格）當然跟著換。
            -- ⚠ 反過來「目標的目標換目標」**沒有事件**（targettarget 不是引擎派送的
            --   token），那一半全靠 Units.lua 的 INDIRECT_UNITS 輪詢。
            if unit == "target" then
                RefreshUnit("targettargettarget", "unitchanged", nil, "unit_target")
            end
        end,
    },
}

-- 獵人寵物的快樂度（永恆版）。事件只在永恆版登記：正式服不保證有這個事件名，
-- 註冊不存在的事件是硬錯。info 桶＝文字 tag（[happiness] 與三個條件）＋小圖示。
-- force：同一次 flush 裡稍早若有別的事件推過 info，那次讀的是舊快樂度。
if ns.IS_FOREVER then
    SPECIAL.UNIT_HAPPINESS = function()
        RefreshUnit("pet", "info", true, "happiness")
    end
end

-- ⚠⚠ 旗標要在**檔案載入期**就立起來，不能等 Events.Start()。
-- 各元件模組是在自己被載入時（也就是 PLAYER_LOGIN 之前）就呼叫 ns.Events.Register 的，
-- 那一刻 unitScoped 若還是空的，UNIT_TARGET 會先被掛上全域 frame，等 Start 再掛一次
-- unit 範圍 ⇒ 同一個事件送兩次，callback 全部跑兩遍。
-- 實際註冊仍然留在 Start（跟 SPECIAL 一致），這裡只先立旗標。
for event in pairs(SCOPED) do unitScoped[event] = true end

------------------------------------------------------------
-- 全域 frame 的派送要延到下一幀（taint 隔離）
--
-- ⚠⚠ 這裡的事件有一部分是**在暴雪的 secure 執行流程裡同步派送**的：
--
--   TARGETNEARESTENEMY:2     → TargetNearestEnemy()  ─┐
--   TURNORACTION:4           → TurnOrActionStop()    ─┼→ PLAYER_TARGET_CHANGED
--   MULTIACTIONBAR4BUTTON9:2 → UseAction()           ─┘
--
-- 也就是「按 Tab 選目標」「右鍵轉向點怪」「按技能」這三個最常按的動作。在這個
-- handler 裡同步跑 RefreshUnit／ns.Fire，等於把 MiliUI_UnitFrames 的 taint 灌進
-- 那條按鍵的 secure 執行流程 —— 2026-08-30 的 taint.log：一分鐘內 119 次，
-- 期間暴雪的 SetTexture 被封鎖 62 次。
--
-- 跟 Core/UnitFrame.lua 的 OnShow 是同一類問題（我們的 Lua 跑在暴雪的 secure
-- 堆疊裡面），同一招處理：丟到下一幀就完全脫離那條堆疊。那邊實測有效
-- （SecureStateDriverManager 那條從 60 筆歸零、SetAttribute 封鎖從 40 次歸零）。
--
-- 幾個刻意的決定：
--   * **不去重**。UNIT_PET / PLAYER_FLAGS_CHANGED / UNIT_PORTRAIT_UPDATE 的參數是
--     unit token，同一幀來兩次很可能是**不同單位**，去重會吃掉一筆。這張表上的
--     事件本來就低頻（檔案上方那句「留在全域沒有成本問題」），照單全收最安全。
--   * 參數整包留著（`n` ＋ unpack）而不是只存第一個。目前只有兩個 handler 吃參數、
--     而且都只吃第一個，但 externalEvents 是開放註冊的，寫死 arg1 會在未來某支
--     元件註冊「要第二個參數」的事件時**靜默**壞掉。
--   * 雙緩衝：flush 途中若有 handler 又觸發事件，新的進另一個桶，不會蓋掉正在跑的。
------------------------------------------------------------
local qA, qB = {}, {}
local queue, queueN, queueQueued = qA, 0, false

-- 延後派送的筆數（`/muf debug` 印每秒幾筆）。每筆配置一張小表：這兩條路刻意不做物件池——
-- 高頻的單位事件（血量、能量、光環）走各框自己的 tracker 或綁 token，根本不經過這裡；
-- 會進來的是換目標、施法、顯示隱藏這類低頻事件，回收表省不到東西，卻要在 taint 隔離這段最敏感的
-- 程式裡多一種「表被重用」的出錯方式。哪天這裡的數字真的衝到每秒上百筆，再回頭看是誰沒綁 token。
local stats = { global = 0, deferred = 0, since = GetTime(), byEvent = {} }
ns.Events.stats = stats

-- 這幾個是「換單位」的來源，進時間線（ns.LogRefresh）。收到與 flush 各記一行，
-- 中間隔了幾幀、flush 當下目標框可不可見，全部看得到。其餘全域事件不記。
local JOURNAL_EVENT = {
    PLAYER_TARGET_CHANGED = "PTC",
    PLAYER_FOCUS_CHANGED = "PFC",
    INSTANCE_ENCOUNTER_ENGAGE_UNIT = "ENGAGE",
    -- UNIT_PET 刻意不記：它是全域註冊，團隊裡任何人換寵物都會來，會把時間線洗掉
}

local function FlushGlobalEvents()
    queueQueued = false
    local run, n = queue, queueN
    queue = (run == qA) and qB or qA
    queueN = 0
    for i = 1, n do
        local a = run[i]
        run[i] = nil
        local event = a.event
        local tag = JOURNAL_EVENT[event]
        if tag then
            local tf = ns.frames.target
            ns.LogRefresh("evt %s flush 延遲=%.3fs 批次=%d/%d 目標框可見=%s", tag,
                GetTime() - a.t, i, n, tostring(tf and tf:IsVisible()))
        end
        local special = SPECIAL[event]
        -- ⚠ 逐筆隔離（同 FlushDeferred）。這個迴圈以前是裸呼叫：同一批裡排前面的
        -- 一筆拋錯，後面的整批就靜默丟掉 —— 而 C_Timer 裡的錯誤在 scriptErrors 關著
        -- 時完全無聲。PLAYER_TARGET_CHANGED 被這樣吃掉一次，目標框就停在上一個單位。
        if special then xpcall(special, ns.ReportError, unpack(a, 1, a.n)) end
        if externalEvents[event] then
            ns.Fire(FIRE_KEY[event], unpack(a, 1, a.n))
        end
    end
end

-- 全域 frame：SPECIAL 的內部邏輯 ＋ 有人訂閱的外掛事件
eventFrame:SetScript("OnEvent", function(_, event, ...)
    -- 這裡**只做記帳**，真正的工作在下一幀 —— 見上面那段的說明
    local a = { n = select("#", ...), ... }
    a.event = event
    a.t = GetTime()
    stats.global = stats.global + 1
    stats.byEvent[event] = (stats.byEvent[event] or 0) + 1
    if JOURNAL_EVENT[event] then
        ns.LogRefresh("evt %s 收到", JOURNAL_EVENT[event])
    end
    queueN = queueN + 1
    queue[queueN] = a
    if not queueQueued then
        queueQueued = true
        C_Timer.After(0, FlushGlobalEvents)
    end
end)

------------------------------------------------------------
-- 通用「丟到下一幀」
--
-- 給那些**不走全域 eventFrame**、但一樣可能在暴雪的 secure 流程裡被同步呼叫的入口用：
--   * unit 範圍的事件 frame（UnitReg）：UNIT_TARGET 在 TargetUnit 流程裡同步派送
--   * 施法條的事件 frame（Elements/Castbar.lua）：UNIT_SPELLCAST_FAILED 在 UseAction
--     裡同步派送（技能按不出去的那一下）、UNIT_TARGET 在按 Tab 選目標時同步派送
--   * OnAttributeChanged／OnShow／OnHide 掛在 secure 單位框上的 HookScript：
--     RegisterUnitWatch 的 Show()／SetAttribute("statehidden") 從安全端呼叫
-- 2026-09-05：8/30 只把全域 frame 延了，這幾個入口漏掉，戰鬥中快捷列按鈕的
-- SetAttribute 照樣被封鎖、記在我們頭上。
--
-- 規矩同上面那段：不去重、參數整包留著、雙緩衝。每筆各自 xpcall 隔離，
-- 一筆炸掉不能拖垮同一幀後面的。
------------------------------------------------------------
local dA, dB = {}, {}
local dq, dqN, dqQueued = dA, 0, false

local function FlushDeferred()
    dqQueued = false
    local run, n = dq, dqN
    dq = (run == dA) and dB or dA
    dqN = 0
    for i = 1, n do
        local a = run[i]
        run[i] = nil
        xpcall(a.fn, ns.ReportError, unpack(a, 1, a.n))
    end
end

function ns.Defer(fn, ...)
    local a = { n = select("#", ...), ... }
    a.fn = fn
    stats.deferred = stats.deferred + 1
    dqN = dqN + 1
    dq[dqN] = a
    if not dqQueued then
        dqQueued = true
        C_Timer.After(0, FlushDeferred)
    end
end

------------------------------------------------------------
-- 隊伍的目標框（party1-4target）：隊友換目標的 UNIT_TARGET
--
-- ⚠ party1-4 **不放進 SCOPED.UNIT_TARGET 的 tokens**：那張表是 Start 無條件註冊的，
--   放進去等於每個玩家（包含沒開隊伍的目標框的人）在五人隊伍裡都要收隊友每一次換目標。
--   隊伍的目標框預設關，所以改成「框真的生出來才註冊」（Core/UnitFrame.lua 的 SpawnUnitFrame 呼叫）。
--   派送走同一顆 UnitReg frame → DispatchScoped → SCOPED.UNIT_TARGET.fn → TARGET_FRAME_OF。
-- 事件之外還有 Units.lua 的 INDIRECT_UNITS 輪詢當保險（隊友遞補換人那種沒有事件的情況）。
------------------------------------------------------------
local partyTargetWatched = false
function ns.Events.WatchPartyTargets()
    if partyTargetWatched then return end
    partyTargetWatched = true
    UnitReg("UNIT_TARGET", "party1", "party2")
    UnitReg("UNIT_TARGET", "party3", "party4")
    for i = 1, 4 do unitRegistered["UNIT_TARGET/party" .. i] = true end
end

function ns.Events.Start()
    -- UNIT_EVENT_BUCKET 的事件**不在這裡註冊**：它們走 ns.Events.AttachUnit 的
    -- per-token tracker。同時上全域會被送兩次。
    for event in pairs(SPECIAL) do Reg(event) end

    -- unit 範圍的內部事件：C 端就把不相干的單位過濾掉。
    -- ⚠ RegisterUnitEvent 一次最多兩個 token，所以兩個一組分批註冊。UnitReg 的
    --   frame 是拿**該組第一個** token 當鍵，各組一顆 frame、過濾範圍不重疊 ⇒
    --   不會有同一個事件被送兩次的問題。
    for event, def in pairs(SCOPED) do
        for i = 1, #def.tokens, 2 do
            UnitReg(event, def.tokens[i], def.tokens[i + 1])
        end
        unitScoped[event] = true
        for _, token in ipairs(def.tokens) do
            unitRegistered[event .. "/" .. token] = true
        end
    end
end

------------------------------------------------------------
-- 外掛事件（元件模組用：ClassPower / Visibility / Portrait 等）
------------------------------------------------------------
-- unitToken 給了就走 C 端過濾。
--
-- ⚠ 兩個容易踩的點：
--   1. 去重的鍵要含 token。以前只用 event 當鍵，同一個事件想再綁**第二個 token**
--      就會整個被略過 —— 註冊靜默失敗、那個 token 的事件永遠不會進來。
--   2. 已經有 unit 範圍註冊的事件**不可以再上全域**：全域那顆會把每個單位的事件都
--      送進來，對已經被 scope 過的 token 就是雙送。所以走全域那條要先看 unitScoped。
--      （UNIT_TARGET 就是這種：Events.Start 已經綁好 target+focus 並且會 ns.Fire，
--        光環模組那邊照樣 ns.Events.Register 不傳 token，callback 一樣收得到。）
function ns.Events.Register(event, key, fn, unitToken)
    ns.RegisterCallback(FIRE_KEY[event], key, fn)
    if unitToken then
        local id = event .. "/" .. unitToken
        if not unitRegistered[id] then
            unitRegistered[id] = true
            unitScoped[event] = true
            UnitReg(event, unitToken)
        end
    elseif not externalEvents[event] then
        if unitScoped[event] then
            -- 這個事件已經被 unit 範圍註冊過，不可以再上全域（會雙送）。
            --
            -- ⚠⚠ **SCOPED 裡的事件是正常情況，不要警告。** 那張表綁好 token 之後，
            -- 它的 OnEvent 會照樣 ns.Fire 給所有訂閱者 ⇒ 不傳 token 的訂閱者一樣
            -- 收得到（上面那段註解本來就寫明了，UNIT_TARGET 就是這樣設計的）。
            -- 我一度在這裡無條件記一筆「收不到其他單位的事件」，結果 /muf debug 上
            -- 冒出兩條指著光環模組的假警報 —— 會誤導的診斷比靜默更糟。
            --
            -- 真正值得記的只有另一種：**別的模組臨時用 token 註冊**，把這個事件變成
            -- unit 範圍，於是後來不傳 token 的訂閱者只收得到那個 token。那才是意外。
            if not SCOPED[event] then
                -- 走 ns.errors 不走 ns.ReportError：這是給開發者的線索、不是玩家的
                -- 問題，不該在登入時彈錯誤視窗。`/muf debug` 讀得到。
                tinsert(ns.errors, ("Events.Register: %s 已被 %s 之外的 token 註冊，key=%s 的全域訂閱只收得到那個 token")
                    :format(tostring(event), "SCOPED", tostring(key)))
            end
            return
        end
        externalEvents[event] = true
        Reg(event)
    end
end

------------------------------------------------------------
-- Metro：共用 0.1s ticker，依 key 節流
------------------------------------------------------------
local metroEntries = {}
local metroTicker

-- ⚠ 逐項隔離：這是裸迴圈 dispatch，一支拋錯會讓該次 tick 剩下的項目全部不跑。
-- 症狀是「某個框的文字壞掉之後，所有框的超出距離淡出跟著凍結」，而且每 0.1 秒
-- 重演一次。UnitFrame 的三處 dispatch 已經是這樣防的，這裡是同一類的最後一個缺口。
local function MetroTick()
    for _, entry in pairs(metroEntries) do
        entry.elapsed = entry.elapsed + 0.1
        if entry.elapsed >= entry.interval then
            entry.elapsed = 0
            xpcall(entry.fn, ns.ReportError)
        end
    end
end

-- ⚠ 既有項目只更新欄位、不重置 elapsed：Add 會被重複呼叫（Bind 每次 OnShow
-- 都會叫一次），每次都歸零的話間隔長的項目永遠等不到觸發
function ns.Metro.Add(key, interval, fn)
    local e = metroEntries[key]
    if e then
        e.interval, e.fn = interval, fn
    else
        metroEntries[key] = { interval = interval, elapsed = 0, fn = fn }
    end
    if not metroTicker then
        metroTicker = C_Timer.NewTicker(0.1, MetroTick)
    end
end

function ns.Metro.Remove(key)
    metroEntries[key] = nil
    if metroTicker and not next(metroEntries) then
        metroTicker:Cancel()
        metroTicker = nil
    end
end

-- 把一個輪詢項目綁在框架的可見度上：框藏起來就卸下，整張表空了 ticker 才停得掉。
-- 沒有這層的話一個永久項目就會讓 0.1 秒的 ticker 從登入轉到登出。
-- OnShow/OnHide 只掛一次（Build 是冪等的，會被重跑）。
function ns.Metro.Bind(uf, key, interval, fn)
    local bound = uf.metroBound
    if not bound then bound = {}; uf.metroBound = bound end
    local function sync()
        if uf:IsShown() then
            ns.Metro.Add(key, interval, fn)
        else
            ns.Metro.Remove(key)
        end
    end
    bound[key] = sync
    if not uf.metroHooked then
        uf.metroHooked = true
        local function syncAll()
            for _, s in pairs(uf.metroBound) do s() end
        end
        -- Show()/Hide() 是 RegisterUnitWatch 從安全端呼叫的，掛勾裡不做事，丟到下一幀
        uf:HookScript("OnShow", function() ns.Defer(syncAll) end)
        uf:HookScript("OnHide", function() ns.Defer(syncAll) end)
    end
    sync()
end

-- 給 /muf debug：輪詢項目有沒有真的掛上去
function ns.Metro.Debug()
    local out = {}
    for key, e in pairs(metroEntries) do
        out[#out + 1] = ("%s(%.1fs)"):format(key, e.interval or 0)
    end
    table.sort(out)
    return out, metroTicker ~= nil
end

function ns.Metro.Unbind(uf, key)
    if uf.metroBound then uf.metroBound[key] = nil end
    ns.Metro.Remove(key)
end
