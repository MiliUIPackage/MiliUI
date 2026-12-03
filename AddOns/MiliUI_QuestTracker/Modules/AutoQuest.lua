------------------------------------------------------------
-- 自動接任務／自動交任務
--
-- 完整的一趟交任務是四段，少一段就會停在半路等玩家點：
--   GOSSIP_SHOW / QUEST_GREETING  選到那個任務
--   QUEST_PROGRESS                「繼續」
--   QUEST_COMPLETE                 領獎勵
-- 接任務則是 QUEST_DETAIL（＋護送類的 QUEST_ACCEPT_CONFIRM）。
--
-- ⚠ **刻意不處理 QUEST_AUTOCOMPLETE。** 那條要呼叫 ShowQuestComplete()，而它會跑
--    暴雪的任務完成面板流程 —— 包含 ShowUIPanel 與往世界地圖框寫 UIPanel 屬性。
--    從插件的執行環境跑一次，那份狀態之後每次開地圖都會被讀到，戰鬥中的地圖圖釘
--    就會開始被封鎖。追蹤器上本來就有暴雪自己的「自動完成」彈窗，玩家點一下即可，
--    而且點完之後底下的 QUEST_COMPLETE 照樣會幫他領獎勵。
--
-- ⚠ NPC 的 GUID 只在一個地方讀：延時接任務的名單（NPCIDFromUnit）。12.1 之後
--    GUID 可能是秘密值，所以讀到先過 IsSecret，秘密的當成「不知道是誰」⇒ 秒接；
--    **絕對不拿 GUID 本身當 table 的 key**（「cannot be indexed with secret keys」），
--    只拆出 npcID（數字）來查。12.1.7 的 GUID 混淆只動 serverID／spawnID，npcID 照拆。
--    「同一個 NPC 有多個任務就別亂挑」仍用「可接任務不只一個就不挑」表達，不必記住任何人。
------------------------------------------------------------
local _, ns = ...

ns.AutoQuest = {}
local AQ = ns.AutoQuest

local L = ns.L
local function Cfg() return ns.db and ns.db.automation end



------------------------------------------------------------
-- 事件追蹤（/mquest trace 開關，session 內有效、不存檔）
--
-- 「第一次必定失敗、第二次成功」這種**確定性**的症狀，猜是沒有用的 —— 要知道
-- 每一個事件當下的實際狀態，以及我們走了哪一條分支。開著它跑一次，把輸出貼回來。
------------------------------------------------------------
AQ.trace = false

local function Trace(fmt, ...)
    if not AQ.trace then return end
    local ok, line = pcall(string.format, fmt, ...)
    ns.Print("|cff88ccff[trace]|r " .. (ok and line or fmt))
end

-- 秘密值不能 tostring，任何從遊戲拿到的字串都先過這裡
local function Safe(v)
    if v == nil then return "nil" end
    if ns.Secret.IsSecret(v) then return "<secret>" end
    return tostring(v)
end

------------------------------------------------------------
-- 追蹤期間順便聽伺服器的紅字／黃字
--
-- ⚠ 這是一開始就該加的。伺服器拒絕一個動作時多半會送一則 UI_ERROR_MESSAGE
--   說原因（任務日誌滿了、不符合條件、已經接過…），而我們四輪都在猜「我們做錯
--   什麼」，完全沒去聽它有沒有直接講答案。
--
--   只在 trace 開著時註冊：UI_ERROR_MESSAGE 在戰鬥中很吵，平常不需要付這個派送成本。
local msgFrame

local function SetMessageCapture(on)
    if on then
        if not msgFrame then
            msgFrame = CreateFrame("Frame")
            msgFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
                -- arg1 是錯誤代碼、arg2 才是文字（UI_INFO_MESSAGE 同形）
                Trace("|cffff6666<%s>|r %s", event, Safe(arg2 or arg1))
            end)
        end
        msgFrame:RegisterEvent("UI_ERROR_MESSAGE")
        msgFrame:RegisterEvent("UI_INFO_MESSAGE")
    elseif msgFrame then
        msgFrame:UnregisterAllEvents()
    end
end
AQ.SetMessageCapture = SetMessageCapture

local function Paused()
    local c = Cfg()
    if not c then return true end
    return c.shiftSkip and IsShiftKeyDown()
end

------------------------------------------------------------
-- 「這個任務要花錢才能交」的守衛
--
-- 誤交一個要收金幣或貨幣的任務是**不可逆**的，所以這道閘預設開著。
-- 判斷方式跟暴雪面板看到的一致：需要的金錢直接問 API，需要的物品／貨幣則看
-- 進度頁上那幾格擺了什麼（那是唯讀，不會沾到任何東西）。
------------------------------------------------------------
local function QuestCostsSomething()
    if GetQuestMoneyToGet and (GetQuestMoneyToGet() or 0) > 0 then return true end
    for i = 1, 6 do
        local slot = _G["QuestProgressItem" .. i]
        if slot and slot:IsShown() and slot.type == "required" then
            if slot.objectType == "currency" then return true end
            if slot.objectType == "item" then
                -- 專業材料交出去跟花錢同一級：那些是拿去做東西的，不是任務道具
                local _, _, _, _, _, itemID = GetQuestItemInfo("required", i)
                if itemID then
                    local isReagent = select(17, C_Item.GetItemInfo(itemID))
                    if isReagent then return true end
                end
            end
        end
    end
    return false
end

local function CanTurnIn()
    local c = Cfg()
    if not c.autoTurnIn then return false end
    if Paused() then return false end
    if c.skipCostQuests and QuestCostsSomething() then return false end
    return true
end

local function CanAccept()
    local c = Cfg()
    if not c.autoAccept then return false end
    if Paused() then return false end
    return true
end

------------------------------------------------------------
-- 對話視窗
--
-- 對話選項裡出現帶顏色碼或角括號的項目時整個不動 —— 那是「跳過劇情」「換陣營」
-- 這類一按就回不去的特殊選項出現的場合，自動點任務很容易連帶把玩家推進去。
------------------------------------------------------------
local function GossipHasSpecialOption()
    if not (C_GossipInfo and C_GossipInfo.GetOptions) then return false end
    local options = C_GossipInfo.GetOptions()
    if type(options) ~= "table" then return false end
    for _, opt in ipairs(options) do
        local name = opt.name
        if type(name) == "string" and (name:find("|c", 1, true) or name:find("<", 1, true)) then
            return true
        end
    end
    return false
end

local function HandleGossip()
    if AQ.trace then
        local avail = C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests()
        local active = C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests()
        local opts = C_GossipInfo.GetOptions and C_GossipInfo.GetOptions()
        Trace("GOSSIP_SHOW  可接=%d 進行中=%d 對話選項=%d  autoAccept=%s preventMulti=%s shift=%s",
            avail and #avail or -1, active and #active or -1, opts and #opts or -1,
            Safe(Cfg().autoAccept), Safe(Cfg().preventMulti), Safe(IsShiftKeyDown()))
        if avail then
            for i, q in ipairs(avail) do
                Trace("   可接[%d] id=%s freq=%s trivial=%s",
                    i, Safe(q.questID), Safe(q.frequency), Safe(q.isTrivial))
            end
        end
    end

    if GossipHasSpecialOption() then
        Trace("GOSSIP：對話裡有帶色碼／角括號的選項 ⇒ 整個不動作")
        return
    end

    if CanTurnIn() and C_GossipInfo.GetActiveQuests then
        local active = C_GossipInfo.GetActiveQuests()
        if type(active) == "table" then
            for _, quest in ipairs(active) do
                if quest.isComplete and quest.questID then
                    C_GossipInfo.SelectActiveQuest(quest.questID)
                    return
                end
            end
        end
    end

    if CanAccept() and C_GossipInfo.GetAvailableQuests then
        local available = C_GossipInfo.GetAvailableQuests()
        if type(available) == "table" and #available > 0 then
            -- 不只一個可接時讓玩家自己挑：自動挑第一個等於幫他決定接哪一條
            if Cfg().preventMulti and #available > 1 then
                Trace("GOSSIP：可接任務有 %d 個 ⇒ 不自動挑（preventMulti）", #available)
                return
            end
            if available[1].questID then
                Trace("GOSSIP：SelectAvailableQuest(%s)", Safe(available[1].questID))
                C_GossipInfo.SelectAvailableQuest(available[1].questID)
            end
        end
    end
end

-- 舊式的多任務 NPC 走 QUEST_GREETING，那條路是索引不是 questID
local function HandleGreeting()
    if CanTurnIn() then
        for i = 1, (GetNumActiveQuests() or 0) do
            local _, isComplete = GetActiveTitle(i)
            if isComplete then
                SelectActiveQuest(i)
                return
            end
        end
    end
    if CanAccept() then
        local n = GetNumAvailableQuests() or 0
        if n > 0 then
            if Cfg().preventMulti and n > 1 then return end
            SelectAvailableQuest(1)
        end
    end
end

------------------------------------------------------------
-- 接受任務：預設秒接，名單上的 NPC 給的任務先等一下
--
-- 案例：週任「至暗之夜：阿塔烏特克寶庫」(98232) 立刻接**必定**失敗（任務視窗閃
-- 一下就關、沒進日誌），第二次才成功；放棄之後重演；手動點永遠第一次就成功。
--
-- 七輪實測打掉的六個假設 —— 每一條都不要再重走：
--   1. QuestGetAutoAccept() 殘留 —— 旗標兩次都是 false。
--   2. 對話／多選一的選取邏輯 —— 那條任務完全沒有 GOSSIP_SHOW，直接 QUEST_DETAIL。
--   3. 我們搶在暴雪的 QuestFrame 前面 —— 兩次的 QuestFrame:IsShown() 與接受鈕的
--      顯示／可按都是 true，延後一幀沒有改善。
--   4. 合成點擊 vs 硬體點擊 —— 等 3 秒之後我們自己按也會成功。
--   5. 獎勵資料還沒到 —— 失敗與成功那兩次的 GetNumQuestChoices /
--      GetNumQuestRewards / GetQuestMoneyToGet 完全一樣。
--   6. 任務資料非同步載入 —— QUEST_DATA_LOAD_RESULT 在 0.00 秒就回 success=true。
--
-- 客戶端看得到的東西兩次完全一致，唯一能改變結果的是時間：
--   0 / 0.25 秒 → 失敗        0.5 / 1 / 3 秒 → 成功
-- 也就是說有一個**只有伺服器知道的暖機**，客戶端沒有任何訊號可以事先判斷。
--
-- 形狀（2026-12-04 改版）：**認 NPC 不認任務。** 存檔裡有一張 NPC 名單
-- （automation.slowNPCs，內建＋玩家在設定頁自己加），名單上的 NPC 給的任務先等
-- acceptWait 秒再按，其餘 NPC 一律秒接。
--
--   之前是「秒接失敗就把 questID 記起來、下次先等」的逐條學習＋內建 questID 清單。
--   拿掉的理由：週任的 questID 會輪替，要蒐集好幾輪才湊得齊；發那些任務的 NPC
--   就那幾個，認 NPC 一筆就涵蓋。代價是名單外的 NPC 秒接失敗時不會自己學起來
--   —— 只提示玩家再對話一次（刻意不提示「把 NPC 加進名單」，使用者指定）。
--
--   為什麼不乾脆全部都等 0.5 秒：那是把少數任務的成本攤到每一條上。練等時一路
--   接幾十條任務，每條都慢半拍是看得出來的。
------------------------------------------------------------
-- 等待秒數的收斂範圍。
--
-- ⚠ **秒數是所有任務共用的，只有「哪些任務需要等」是逐條記的。**
--   延遲的成因是伺服器暖機／連線來回 —— 那是**玩家連線的性質**，不是某條任務的
--   性質，所以針對單一任務調整沒有意義。共用還有一個好處：任何一條任務學到的
--   教訓其他任務直接受惠，收斂快得多。
--
-- ⚠ 0.5 是在某一條連線上量出來的，不是普世常數，所以它只是起點與下限。
local BASE_WAIT = 0.5
local WAIT_STEP = 0.1
local MAX_WAIT  = 2.0
AQ.MIN_WAIT, AQ.MAX_WAIT = BASE_WAIT, MAX_WAIT

-- 按下去之後多久宣告「沒接到」。從**按下去**起算，跟前面等多久無關。
--
-- 判定本身不看計時器，看任務日誌：時間到了還不在日誌裡才算失敗。所以這個值
-- 只決定「多久之後告訴玩家」，不會因為調短就把成功誤判成失敗 —— 除非伺服器
-- 真的慢到超過這個時間，而那種情況本來就該把等待往上加，所以誤判的後果也是對的。
--
-- 0.5 秒是為了讓玩家**還站在 NPC 面前**的時候就知道要再點一次。訊息來得太晚，
-- 人已經走開了，那則提示就等於沒有。
local VERIFY_AFTER = 0.5

local pending   -- 等待中的 questID，用來擋掉過期的計時器

local function InLog(questID)
    return C_QuestLog and C_QuestLog.GetLogIndexForQuestID
        and C_QuestLog.GetLogIndexForQuestID(questID)
end

local function SlowNPCs()
    local c = Cfg(); return c and c.slowNPCs
end

-- 目前共用的等待秒數
local function Wait()
    local v = tonumber(Cfg() and Cfg().acceptWait) or BASE_WAIT
    return math.min(math.max(v, BASE_WAIT), MAX_WAIT)
end
AQ.Wait = Wait

------------------------------------------------------------
-- 從單位拆出 npcID。拿不到（沒有這個單位、是玩家、GUID 是秘密值）回 nil
--
-- GUID 形如 "Creature-0-<server>-<instance>-<zone>-<npcID>-<spawn>"。
-- 只收 Creature／Vehicle：會發任務的就這兩種，寵物與玩家不算。
------------------------------------------------------------
function AQ.NPCIDFromUnit(unit)
    local guid = UnitGUID(unit)
    if type(guid) ~= "string" or ns.Secret.IsSecret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    id = tonumber(id)
    return (id and id > 0) and id or nil
end

-- 正在對話的那個 NPC
--
-- ⚠ QUEST_DETAIL 當下的 "npc" 不一定是發任務的人（2026-12-04 實測）：
--   莉雅德倫女士 (256203) 的週任是「對話裡選任務 → 對話關閉 → 約 3 秒後伺服器才把
--   任務詳情推過來」，而且推來的是另一個 questID。那一刻 "npc" 已經拆不出 npcID
--   （對話早就關了），直接問就會判成「不在名單上」。
--   所以對話／招呼視窗打開時先把 NPC 記下來（RememberNPC），詳情頁問不到人時
--   在 NPC_MEMORY 秒內沿用它。問得到的時候永遠以當下的為準。
local NPC_MEMORY = 30
local lastNPC, lastNPCTime

local function RememberNPC()
    local id = AQ.NPCIDFromUnit("npc") or AQ.NPCIDFromUnit("questnpc")
    if id then lastNPC, lastNPCTime = id, GetTime() end
    Trace("   對話對象 npcID=%s", Safe(id))
end

local function CurrentNPC()
    local id = AQ.NPCIDFromUnit("npc") or AQ.NPCIDFromUnit("questnpc")
    if id then return id end
    if lastNPC and (GetTime() - lastNPCTime) <= NPC_MEMORY then
        Trace("   詳情頁問不到 NPC ⇒ 沿用 %.1fs 前對話的 %s", GetTime() - lastNPCTime, Safe(lastNPC))
        return lastNPC
    end
    return nil
end

local function NeedsWait(npcID)
    local db = SlowNPCs()
    return (npcID and db and db[npcID]) and true or false
end

------------------------------------------------------------
-- 名單的增刪（設定頁用）。被擋回來的內建預設值記在 dismissedNPCs，見 Core/DB.lua
------------------------------------------------------------
function AQ.AddNPC(npcID, name)
    local c = Cfg()
    npcID = tonumber(npcID)
    if not (c and npcID and npcID > 0 and npcID % 1 == 0) then return false end
    if type(name) ~= "string" or name == "" or ns.Secret.IsSecret(name) then name = nil end
    c.slowNPCs[npcID] = name or true
    -- 玩家自己加回來的，就不再是「不要」
    c.dismissedNPCs[npcID] = nil
    return true
end

function AQ.RemoveNPC(npcID)
    local c = Cfg()
    if not (c and npcID) then return end
    c.slowNPCs[npcID] = nil
    -- 記下「玩家不要這一筆」，否則下次登入內建名單會把它併回來
    c.dismissedNPCs[npcID] = true
end

------------------------------------------------------------
-- 沒有備註名稱的那幾筆（內建名單）顯示時跟客戶端問名字。
-- 用工具提示資料查：不建任何框、回的是該客戶端語系的名字。查不到（沒快取）回 nil，
-- 下次刷新再問；查到的記在記憶體裡，不寫回存檔（換語系才不會留著舊語系的名字）。
------------------------------------------------------------
local nameCache = {}
function AQ.NPCName(npcID)
    local db = SlowNPCs()
    local saved = db and db[npcID]
    if type(saved) == "string" then return saved end
    if nameCache[npcID] then return nameCache[npcID] end
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npcID))
    local line = ok and type(data) == "table" and data.lines and data.lines[1]
    local text = line and line.leftText
    if type(text) == "string" and text ~= "" and not ns.Secret.IsSecret(text) then
        nameCache[npcID] = text
        return text
    end
    return nil
end

-- 等過了還是沒接到 ⇒ 是等待時間不夠，把**共用的**秒數往上加
--
-- ⚠ 只有「這一次**真的等過**」才會進來。秒接失敗（名單外的 NPC）跟目前的秒數
--   夠不夠完全無關，不能拿來加時間 —— 拿錯證據調參數會讓這個值單調漂移。
local function Escalate(questID)
    local cur = Wait()
    if cur >= MAX_WAIT then
        -- 加到上限還是不行，代表成因不是等待時間。再加下去只是讓玩家更慢
        Trace("   %s 等到上限 %.2fs 還是沒接到 ⇒ 不再往上加", Safe(questID), MAX_WAIT)
        return
    end
    Cfg().acceptWait = math.min(MAX_WAIT, cur + WAIT_STEP)
    Trace("   %s 等了 %.2fs 還是沒接到 ⇒ 名單上的 NPC 改成等 %.2fs",
        Safe(questID), cur, Cfg().acceptWait)
end

local function ClickAccept(questID, why, waited)
    pending = nil
    local now = GetQuestID and GetQuestID() or 0
    if now ~= questID then
        -- 分辨兩種完全不同的情況，不然這行看起來一樣：
        --   已經在日誌裡 ⇒ 有人（多半是玩家自己）在我們之前接掉了
        --   不在日誌裡   ⇒ 視窗被關掉了（多半是玩家自己按 ESC）
        Trace("   questID 變成 %s（原本 %s，%s）⇒ 放棄，不亂接", Safe(now), Safe(questID),
            InLog(questID) and "已經有人接走了" or "視窗被關掉了")
        -- ⚠ **這裡的 return 一定要排在查勤前面。**
        --   玩家自己取消 ≠ 我們接失敗。搬到查勤後面的話，按 ESC 會變成「跳一則
        --   接失敗訊息 ＋ 把等待往上加 0.1 秒」—— 罵錯人，而且會把等待值養大。
        return
    end

    -- 走暴雪自己的 OnClick：它會處理 PVP 任務的確認彈窗那類我們不該自己拼的流程
    local btn = _G.QuestFrameAcceptButton
    if btn and btn:IsShown() and btn:IsEnabled() then
        Trace("   %s ⇒ 按下暴雪的接受鈕", why)
        btn:Click()
    else
        Trace("   %s ⇒ 接受鈕不可用，退回 AcceptQuest()", why)
        AcceptQuest()
    end

    -- 任務視窗在按下去之後就會關掉，所以名字要**現在**拿 —— 查勤的時候已經沒有了。
    -- 秘密字串不能進 format，先擋一次
    local title = GetTitleText and GetTitleText()
    if type(title) ~= "string" or title == "" or ns.Secret.IsSecret(title) then
        title = nil
    end

    -- ⚠ **沒有 questID 就不查勤。**（實測過：玩家存檔裡出現過 `[0] = true`。）
    --   查勤拿 questID 查日誌：`InLog(0)` 永遠是 nil，所以 0 一定被判成「沒接到」——
    --   接成功了照樣跳一則接失敗訊息罵玩家。
    --   QUEST_DETAIL 讀不到 ID 時退成 0 是刻意的（照樣按下去接），但那是
    --   「不知道這是哪一條」的意思 —— 不知道是哪一條，就沒有東西可以查。
    if questID == 0 then
        Trace("   沒有 questID ⇒ 接了但不查勤（沒有鑰匙可以查）")
        return
    end

    -- 查勤：按完看一眼任務日誌，沒進去就告訴玩家
    C_Timer.After(VERIFY_AFTER, function()
        if InLog(questID) then return end      -- 接到了，沒事
        if waited then Escalate(questID) end
        -- ⚠ 一定要講。任務視窗已經關掉、任務也沒進日誌，玩家如果不知道就這樣走了。
        --   帶上任務名稱才有意義 —— 只給一個編號等於要他自己去查
        ns.Print("|cffff9900" .. L["Couldn't accept \"%s\" — talk to the quest giver again."]
            :format(title or ("#" .. tostring(questID))) .. "|r")
    end)
end

local function AcceptWhenReady(questID)
    local npcID = CurrentNPC()
    if not NeedsWait(npcID) then
        Trace("   NPC %s 不在名單上 ⇒ 立刻接", Safe(npcID))
        ClickAccept(questID, "立刻", false)
        return
    end
    local delay = Wait()
    Trace("   NPC %s 在名單上 ⇒ 先等 %.2fs", Safe(npcID), delay)
    pending = questID
    C_Timer.After(delay, function()
        if pending ~= questID then return end
        ClickAccept(questID, ("等了 %.2fs"):format(delay), true)
    end)
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local function OnEvent(_, event)
    if not ns.db then return end

    -- 任務互動結束就把等待作廢。兩個作用：
    --   1. 計時器醒來時不會接到另一條任務
    --   2. **玩家在等待期間自己按 ESC 關掉視窗，我們就整個不動作** ——
    --      那是取消，不是接失敗，所以既不提示也不加等待時間
    if event == "QUEST_FINISHED" or event == "QUEST_ACCEPTED" then
        pending = nil
    end
    if AQ.trace and event ~= "GOSSIP_SHOW" and event ~= "QUEST_DETAIL" then
        Trace("%s  currentQuestID=%s", event, Safe(GetQuestID and GetQuestID()))
    end

    if event == "GOSSIP_SHOW" then
        RememberNPC()
        HandleGossip()

    elseif event == "QUEST_GREETING" then
        RememberNPC()
        HandleGreeting()

    elseif event == "QUEST_DETAIL" then
        if not CanAccept() then return end
        -- 遊戲已經幫忙接掉的（世界任務、飛過去自動觸發的那種）只要把視窗收起來，
        -- 再 AcceptQuest 一次會在聊天視窗留下一則沒有意義的錯誤。
        --
        -- ⚠ 但「是不是已經接了」要問**狀態**，不要問 QuestGetAutoAccept()。
        --   那支描述的是「上一次的任務詳情是不是遊戲自動接的」，而它不保證在
        --   「對話 → 選任務 → QUEST_DETAIL」這條路上被重設。讀到上一趟殘留的 true
        --   就會走 CloseQuest()：視窗關掉、任務沒接 —— 症狀正是「第一次沒接到、
        --   再點一次就成功」。
        --
        --   改問「這個任務現在在不在我的任務日誌裡」。GetQuestID() 在 QUEST_DETAIL
        --   當下有效（12.1 仍在），而任務日誌是當下的事實，不會殘留上一趟的狀態。
        --   萬一 GetQuestID() 回 0，判斷會落到「不在日誌裡」⇒ 照樣 AcceptQuest()。
        --   那是比較好的失敗方向：自動接任務寧可多按一次，也不要靜靜地不接。
        local questID = GetQuestID and GetQuestID() or 0
        local alreadyInLog = questID ~= 0
            and C_QuestLog and C_QuestLog.GetLogIndexForQuestID
            and C_QuestLog.GetLogIndexForQuestID(questID)
        local qf = _G.QuestFrame
        local accept = _G.QuestFrameAcceptButton
        Trace("QUEST_DETAIL id=%s 標題=%s 日誌索引=%s QuestFrame顯示=%s 接受鈕顯示=%s/可按=%s ⇒ %s",
            Safe(questID), Safe(GetTitleText and GetTitleText()), Safe(alreadyInLog),
            Safe(qf and qf:IsShown()),
            Safe(accept and accept:IsShown()), Safe(accept and accept:IsEnabled()),
            alreadyInLog and "CloseQuest" or "延後後按接受鈕")

        if alreadyInLog then
            CloseQuest()
            return
        end

        -- 多數任務立刻接；名單上的 NPC 給的先等一下。
        -- 為什麼是這個形狀（以及六條走不通的路），寫在「接受任務」那段的開頭
        AcceptWhenReady(questID)
    elseif event == "QUEST_ACCEPT_CONFIRM" then
        -- 隊友分享的護送任務會多問一次
        if not CanAccept() then return end
        Trace("QUEST_ACCEPT_CONFIRM ⇒ ConfirmAcceptQuest")
        ConfirmAcceptQuest()
        StaticPopup_Hide("QUEST_ACCEPT")

    elseif event == "QUEST_PROGRESS" then
        if not CanTurnIn() then return end
        if IsQuestCompletable and IsQuestCompletable() then
            CompleteQuest()
        end

    elseif event == "QUEST_COMPLETE" then
        if not CanTurnIn() then return end
        -- 有得選的時候絕對不要幫玩家選。GetNumQuestChoices() 是 0（沒有選擇獎勵）
        -- 或 1（只有一個，等於沒得選）才動手
        local choices = GetNumQuestChoices() or 0
        if choices <= 1 then
            GetQuestReward(choices)
        end
    end
end

------------------------------------------------------------
-- 跟 Leatrix Plus 撞車的偵測
--
-- Leatrix 的執行期設定表是檔案內的 local，外面拿不到，所以沒辦法「幫他關掉」，
-- 也沒辦法即時同步 —— 只能讀他的 SavedVariables。那份是登入當下的值，玩家在
-- 遊戲中改了要等下次 /reload 我們才看得到，所以文案要講清楚是登入時的狀態。
--
-- ⚠ 米利UI 套組已經不內附 Leatrix Plus（2026-08-29 移除），這段仍然要留著：
--   玩家自己裝回來時 LeaPlusDB 才會存在，沒裝就靜音（同
--   MiliUI_QoL/Modules/Merchant_Automation.lua 的判斷）。
------------------------------------------------------------
function AQ.LeatrixConflict()
    local db = _G.LeaPlusDB
    if type(db) ~= "table" then return nil end
    if db.AutomateQuests ~= "On" then return nil end
    local accept = db.AutoQuestRegular == "On"
        or db.AutoQuestDaily == "On"
        or db.AutoQuestWeekly == "On"
    local turnIn = db.AutoQuestCompleted == "On"
    if not (accept or turnIn) then return nil end
    return { accept = accept, turnIn = turnIn }
end

ns.RegisterCallback("Init", "autoquest", function()
    -- 共用秒數夾回範圍（/mquest delay 可以手動設到範圍外）
    Cfg().acceptWait = Wait()

    local evt = CreateFrame("Frame")
    for _, e in ipairs({
        "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_ACCEPT_CONFIRM",
        "QUEST_PROGRESS", "QUEST_COMPLETE",
        -- 下面這些我們沒有對應的分支，純粹是為了讓 /mquest trace 看得到完整時序：
        -- 「第一次失敗」很可能就發生在這幾個事件之間。
        -- ⚠ QUEST_REMOVED 是刻意加的：要排除「其實接到了、但馬上又被拿掉」這種
        --    可能 —— 那跟「根本沒接到」在畫面上長得一模一樣，但成因完全不同。
        "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_FINISHED", "GOSSIP_CLOSED",
    }) do
        evt:RegisterEvent(e)
    end
    evt:SetScript("OnEvent", OnEvent)

    -- 兩邊都開著的話會各自呼叫一次 AcceptQuest／GetQuestReward。第二次多半是
    -- 空包彈，但玩家看到的是「偶爾跳錯誤訊息」，不講他不會知道原因。
    -- 延後幾秒再說，不然會淹在登入時的一堆插件訊息裡
    C_Timer.After(8, function()
        local conflict = AQ.LeatrixConflict()
        if not conflict then return end
        local mine = Cfg()
        if not (mine.autoTurnIn or mine.autoAccept) then return end
        ns.Print("|cffff9900" .. ns.L["Leatrix Plus is also automating quests. Turn one of the two off, or they will both answer the same NPC."] .. "|r")
    end)
end)
