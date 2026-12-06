------------------------------------------------------------
-- MiliUI_QoL: 骰裝彈窗加強資訊（需求／貪婪擲骰彈窗 GroupLootFrame1..4）
--
-- 在暴雪**原生**的骰裝彈窗上疊四樣資訊。彈窗本身完全照暴雪原樣：不接管、不換位、
-- 不藏、不做替身、選完照樣收起（使用者定案：「不介入視窗，降低風險」）。
--   1. 按鈕人數  需求／貪婪／塑形／放棄四顆按鈕右下角，目前選了這一項的人數（0 不顯示）
--   2. 滑過名單  滑過按鈕時，在暴雪原本的提示後面接上選了這一項的人與點數
--   3. 倒數秒數  倒數條中間的剩餘秒數（≥60 秒顯示 m:ss）
--   4. 擲骰飄字  隊友擲骰時從彈窗右側飛出點數與名字
-- 四個開關各自獨立、沒有總開關；全關＝事件不聽、覆蓋層不建（建過就收起來）。
-- 讀寫於 MiliUI_QoL_DB.groupLootRoll（新模組，預設值在 Core/DB.lua 的 BuildDefaults）。
--
-- 做法參考 SanctuaryUI_GroupLoot（第三方，只借做法、程式重寫成我們的慣例）：
--   RollHistory.lua  rollID ↔ 拾取歷史的比對（score／Resolve）、選項分類
--   GroupLoot.lua    擲骰飄字的動態（createThrowEffects／updateThrows／PlayThrows）——
--                    **拿掉了整張框左右震的 kickCard／recoil**，條底改成 HUD 面板皮的純色
--
-- 暴雪原始碼出處（12.1 live，Gethe/wow-ui-source）：
--   Blizzard_UIPanels_Game/Mainline/GroupLootFrame.xml
--     LootRollButtonTemplate：OnEnter ＝ SetOwner(ANCHOR_RIGHT) ＋ 標題 ＋ 停用原因 ＋ Show；
--       OnClick ＝ RollOnLoot
--     GroupLootFrameBaseTemplate：Timer（StatusBar，最大值＝rollTime 毫秒）、NeedRollAnim
--     MKBGroupLootFrameTemplate：LootButtonContainer（useParentLevel）底下
--       NeedButton／PassButton／GreedButton／TransmogButton（塑形鈕疊在貪婪鈕同一個位置）
--     GroupLootFrame1..4：parent UIParent、toplevel、DIALOG
--   Blizzard_UIPanels_Game/Mainline/GroupLootFrame.lua
--     GroupLootContainer_OpenNewFrame：寫 frame.rollID／rollTime
--     GroupLootContainer_AddFrame／RemoveFrame：frame:Show()／Hide() 之後緊接
--       GroupLootContainer_Update → layoutParent:Layout()（跟額外快捷鍵同一個受管容器）
--     GroupLootFrame_SetupItemDisplay：Timer:SetFrameLevel(框 − 1)；canTransmog 時藏貪婪鈕、顯示塑形鈕
--     GroupLootFrame_OnUpdate：Timer:SetValue(GetLootRollTimeLeft(rollID))（毫秒）
--     GroupLootFrame_StartNeedAnimation：主天賦需求後藏四顆按鈕、播 5 秒點數動畫再收框
--   Blizzard_FrameXML/Mainline/LootHistory.lua:63-90  拾取歷史提示列出哪些人的規則（飄字過濾照抄）
--   Blizzard_APIDocumentationGenerated/LootHistoryDocumentation.lua
--     GetSortedInfoForDrop／GetSortedDropsForEncounter：SecretArguments = AllowedWhenUntainted
--     EncounterLootDropRollState：NeedMainSpec 0／NeedOffSpec 1／Transmog 2／Greed 3／NoRoll 4／Pass 5
--
------------------------------------------------------------
-- ## 跟暴雪框的接觸面（[[wow-121-addon-code-in-secure-stack]]：暴雪框的欄位一個都不寫）
--
-- | 對象 | 動作 |
-- |---|---|
-- | `GroupLootFrame1..4` | 讀 `IsShown()`、`GetFrameLevel()`、`rollID`（秘密就當作沒有）；以它為 parent 建一個**不吃滑鼠**的覆蓋子框（層級＝框＋10，在按鈕之上），飄字也在這個子框裡 |
-- | `.LootButtonContainer.Need／Greed／Transmog／PassButton` | 讀 `IsShown()`、當錨點；`HookScript("OnEnter")` 後置勾（只往 GameTooltip 加行再 Show）。不動 OnClick |
-- | `.Timer` | 只當錨點 |
-- | `.NeedRollAnim` | 讀 `IsShown()`：顯示中（主天賦需求的 5 秒動畫）就藏人數與秒數 |
-- | `GroupLootContainer` | **一根手指都不碰** |
-- | `GameTooltip` | 滑過按鈕、而且暴雪已經 SetOwner 給那顆按鈕時：`AddLine`／`AddDoubleLine` ＋ `Show`（重算尺寸） |
--
-- 不寫任何暴雪框的欄位、不 SetScript 暴雪框、不 hooksecurefunc、不 Hide/Show 暴雪框、不改按鈕狀態。
--
-- ⚠ 覆蓋子框**不掛 OnShow／OnHide**（計畫原本寫「子框 OnHide 清佇列、停動畫」，改掉了）：
--   子框的 OnShow／OnHide 會在 GroupLootContainer_AddFrame／RemoveFrame 的 frame:Show()／Hide()
--   裡**同步**執行，緊接著的 GroupLootContainer_Update → layoutParent:Layout() 就跑在我們的
--   污染下——那是 UIParentBottomManagedFrameContainer，額外快捷鍵也在裡面。
--   所以只用子框自己的 OnUpdate（父框藏起來就不跑）：每幀比對 rollID，換了一筆（或重新出現）
--   就先清掉上一筆的人數、秒數、飄字。彈窗收起後飄字跟著父框不見，下次出現時一定是新的
--   rollID ⇒ 第一幀就清乾淨。
-- ⚠ 事件當下不碰框：事件處理器只記帳（記 rollID 與時間、把拾取歷史的事件排進佇列），
--   重畫走 C_Timer.After(0, …)。START_LOOT_ROLL 是 UIParent 開框的同一個事件，
--   CANCEL_LOOT_ROLL 可能在 RollOnLoot 的流程裡派送。
-- ⚠ MiliUI_Skin 的 Skins/LootRoll.lua 契約是「四顆按鈕 0 個 HookScript」——那是換皮配方的契約；
--   這裡是 QoL 的功能，需要滑過名單，只掛 OnEnter 後置勾、不動點擊。兩者可以並存：
--   Skin 的底在框的 −2 層，我們的覆蓋層在 +10。
--
-- 手把模式（InputUtil.IsGamepadUIEnabled()）暴雪用另一套框（GamepadGroupLootRollFrame），
-- 這裡整個不做事。永恆版不另外標 retailOnly：C_LootHistory.GetSortedInfoForDrop、
-- GetLootRollTimeLeft、GroupLootFrame1 任一不在就整個不做事。
------------------------------------------------------------
local _, ns = ...
local L = ns.L
local S = ns.Secret

local IsSecret    = S.IsSecret
local PlainNumber = S.PlainNumber
local PlainText   = S.PlainText
local ToBool      = S.ToBool
local SafeCall    = S.SafeCall

local RI = {}
ns.GroupLootRollInfo = RI

------------------------------------------------------------
-- 常數（視覺數字是 2026-12-06 與使用者定稿的，見檔頭的功能清單）
------------------------------------------------------------
local NUM_FRAMES     = 4
local OVERLAY_LEVEL  = 10       -- 覆蓋層＝框＋10（按鈕在框＋1，Skin 的底在 −2）
local TICK           = 0.1      -- 秒數、按鈕顯隱、NeedRollAnim 的節流
local COUNT_SIZE     = 14
local COUNT_X        = 0        -- 錨在按鈕 BOTTOMRIGHT；y 往上 2，貪婪鈕那顆才不超出框底
local COUNT_Y        = 2
local SECONDS_SIZE   = 14
local SECONDS_Y      = 1        -- CENTER 對 Timer 的 CENTER，往上 1（底邊不超出框）
local MAX_ROWS       = 15       -- 名單最多幾行，超過的收成「還有 N 人」
local PASS_SPLIT     = 10       -- 放棄超過這個人數改兩欄
local MATCH_WINDOW   = 10       -- 比對：drop.startTime 與 START 當下的歷史時間差（秒）
local RECORD_TTL     = 600      -- roll 紀錄最多留多久（秒；沒在顯示才收）
local START_GRACE    = 2        -- 剛建的紀錄不拿「不在進行中清單」收掉（事件與清單可能差一幀）

-- 擲骰飄字（照 SanctuaryUI 的動態，數字照抄）
local LANES          = 3        -- 最多同時 3 條
local LANE_W, LANE_H = 152, 21
local LANE_LIFE      = 0.77     -- 一條飛多久
local DIE_SIZE       = 18
local POINTS_SIZE    = 14
local NAME_SIZE      = 12
local NAME_W         = 90
local STRIP_GRAY     = 0.102    -- HUD 面板皮的純色底，不要漸層
local STRIP_ALPHA    = 0.8
local QUEUE_MAX      = 40

local GRAY = { 0.6, 0.6, 0.6 }
local DASH_GRAY = { 0.5, 0.5, 0.5 }
local THROW_COLOR = {
    need     = { 1, 0.75, 0.34 },
    greed    = { 0.97, 0.83, 0.50 },
    transmog = { 0.78, 0.56, 1 },
}
local DIE_ATLAS = {
    need     = "lootroll-toast-icon-need-up",
    greed    = "lootroll-toast-icon-greed-up",
    transmog = "lootroll-toast-icon-transmog-up",
}
local DIE_FALLBACK = "Interface\\Buttons\\UI-GroupLoot-Dice-Up"
local SPARK_TEX    = "Interface\\CastingBar\\UI-CastingBar-Spark"

-- 拾取歷史的選項狀態 → 按鈕類別
local RS = Enum and Enum.EncounterLootDropRollState or {}
local ST_NEED_MAIN = RS.NeedMainSpec or 0
local ST_NEED_OFF  = RS.NeedOffSpec  or 1
local ST_TRANSMOG  = RS.Transmog     or 2
local ST_GREED     = RS.Greed        or 3
local ST_NOROLL    = RS.NoRoll       or 4
local ST_PASS      = RS.Pass         or 5

local CAT_OF = {
    [ST_NEED_MAIN] = "need", [ST_NEED_OFF] = "need",
    [ST_TRANSMOG]  = "transmog",
    [ST_GREED]     = "greed",
    [ST_PASS]      = "pass",
    -- NoRoll（還沒選）不算任何一類
}

-- 按鈕的 parentKey → 類別
local BUTTONS = {
    { key = "NeedButton",     cat = "need" },
    { key = "GreedButton",    cat = "greed" },
    { key = "TransmogButton", cat = "transmog" },
    { key = "PassButton",     cat = "pass" },
}

------------------------------------------------------------
-- 設定
------------------------------------------------------------
local fallbackCfg
local function Cfg()
    local c = ns.db and ns.db.groupLootRoll
    if type(c) == "table" then return c end
    -- ns.db 在自己的 ADDON_LOADED 才有；那之前不會有人叫到這裡，萬一有就給一份預設值，不碰存檔
    fallbackCfg = fallbackCfg or ns.DB.BuildDefaults().groupLootRoll
    return fallbackCfg
end

------------------------------------------------------------
-- 字型（照 MiliUI_QuestTracker/Core/Media.lua 的 FontItems／Font／ClientFontPath）
------------------------------------------------------------
-- "" ＝ 暴雪當前客戶端的標準字型（依語系設好；寫死 FRIZQT__ 在中韓會變方框）
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- 內建字型清單的存檔值是拉丁客戶端的路徑；ruRU 畫的那一刻換成 _CYR 版（存檔值不動）
local CYR_FONTS = GetLocale() == "ruRU" and {
    ["fonts\\frizqt__.ttf"] = "Fonts\\FRIZQT___CYR.TTF",
    ["fonts\\skurri.ttf"]   = "Fonts\\SKURRI_CYR.TTF",
    ["fonts\\morpheus.ttf"] = "Fonts\\MORPHEUS_CYR.TTF",
} or nil
local function ClientFontPath(path)
    return CYR_FONTS and CYR_FONTS[(path:lower():gsub("/", "\\"))] or path
end

local function LSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

-- LSM 名 → 路徑。**只快取問到的**：註冊那支字型的插件可能比我們晚載入，記了 nil 就永遠退成預設
local fontCache = {}
local function FontPath(token)
    if type(token) ~= "string" or token == "" then return DEFAULT_FONT end
    if token:find("[\\/]") then return ClientFontPath(token) end
    local cached = fontCache[token]
    if cached then return cached end
    local lsm = LSM()
    if lsm then
        local path = lsm:Fetch("font", token, true)
        if path then
            fontCache[token] = path
            return path
        end
    end
    return DEFAULT_FONT
end

local BUILTIN_FONTS = {
    { text = "Friz Quadrata", value = "Fonts\\FRIZQT__.TTF" },
    { text = "Arial Narrow",  value = "Fonts\\ARIALN.TTF" },
    { text = "Skurri",        value = "Fonts\\skurri.TTF" },
    { text = "Morpheus",      value = "Fonts\\MORPHEUS.TTF" },
}

-- ⚠ 一定要是函式：LibSharedMedia 可能比我們晚載入、別的插件一路註冊到 PLAYER_LOGIN 之後，
--   開分頁那一刻才求值才列得全
local function FontItems()
    local items = { { text = L["Use Blizzard's font"], value = "" } }
    local lsm = LSM()
    if lsm then
        local ok, list = pcall(lsm.List, lsm, "font")
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                items[#items + 1] = { text = name, value = name }
            end
            return items
        end
    end
    for _, f in ipairs(BUILTIN_FONTS) do items[#items + 1] = f end
    return items
end

-- 描邊五選一：跟角色面板 HUD 是同一張表（Modules/CharacterStatsSettings.lua 的
-- X.HUD_OUTLINE_ITEMS）。那支排在本檔之後，所以執行期才拿；拿不到就用同一組 value 的備份
local OUTLINE_FALLBACK = {
    { text = L["None"],                     value = "" },
    { text = L["Outline"],                  value = "OUTLINE" },
    { text = L["Thick outline"],            value = "THICKOUTLINE" },
    -- 單色＝關掉反鋸齒：像素字型用
    { text = L["Monochrome outline"],       value = "MONOCHROME,OUTLINE" },
    { text = L["Monochrome thick outline"], value = "MONOCHROME,THICKOUTLINE" },
}
local OUTLINE_VALID = {}
for _, it in ipairs(OUTLINE_FALLBACK) do OUTLINE_VALID[it.value] = true end

local function OutlineItems()
    local X = ns.CharSheet
    return X and X.HUD_OUTLINE_ITEMS or OUTLINE_FALLBACK
end

local function OutlineFlags()
    local o = Cfg().outline
    return (type(o) == "string" and OUTLINE_VALID[o]) and o or ""
end

-- SetFont 失敗（LSM 給的路徑壞了）回 false：退回預設字型，FontString 才不會沒字型
local function SetFontSafe(fs, path, size, flags)
    if fs:SetFont(path, size, flags) == false then
        fs:SetFont(DEFAULT_FONT, size, flags)
    end
end

------------------------------------------------------------
-- 資料：rollID ↔ 拾取歷史
--
-- 暴雪沒有 API 從 rollID 查到拾取歷史的哪一筆，照 SanctuaryUI RollHistory.lua 的比對法：
--   START_LOOT_ROLL 記下物品連結與當下的拾取歷史時間 → 在拾取歷史裡找同 itemID 的掉落打分
--   （完整連結相同加分、drop.startTime 差 ≤10 秒、已經 final 而且在這筆 roll 出現前就 final 的不要），
--   **平手就不配**，配上之後綁定不再換。
-- 秘密值：API 回來的表先整份抄成明文（NormalizeDrop），任何欄位是秘密就當作沒有。
--   GetSortedInfoForDrop／GetSortedDropsForEncounter 是 AllowedWhenUntainted ⇒ 參數一律先過
--   PlainNumber，秘密就不呼叫。首領戰中整份讀不到＝什麼都不畫，原生彈窗照常。
--
-- 省事規則：手上沒有任何一筆 roll 在追的時候，拾取歷史的事件不處理（存的那份直接作廢）；
-- 下次有 roll 時再整份讀一次（Hydrate）。
------------------------------------------------------------
local canaccesstable = _G.canaccesstable
local EMPTY = {}

local function Readable(t)
    if type(t) ~= "table" or IsSecret(t) then return false end
    if canaccesstable and not canaccesstable(t) then return false end
    return true
end

-- 連結 → "item:..." 那一段（比對「完整連結相同」用）、itemID
local function ItemKey(link)
    if type(link) ~= "string" then return end
    return link:match("|H(item:[^|]+)|h") or link:match("^(item:.+)$")
end

local function ItemIDOf(key)
    return key and tonumber(key:match("^item:(%d+)"))
end

local function NormalizeRoll(r)
    if not Readable(r) then return end
    return {
        state    = PlainNumber(r.state),
        name     = PlainText(r.playerName),
        guid     = PlainText(r.playerGUID),
        class    = PlainText(r.playerClass),
        roll     = PlainNumber(r.roll),
        isSelf   = ToBool(r.isSelf) == true,
        isWinner = ToBool(r.isWinner) == true,
    }
end

-- EncounterLootDropInfo → 我們自己的明文表；物品讀不到就整筆不要
local function NormalizeDrop(raw)
    if not Readable(raw) then return end
    local linkKey = ItemKey(PlainText(raw.itemHyperlink))
    local itemID = ItemIDOf(linkKey)
    if not itemID then return end
    local d = {
        key       = PlainNumber(raw.lootListKey),
        linkKey   = linkKey,
        itemID    = itemID,
        startTime = PlainNumber(raw.startTime),
        duration  = PlainNumber(raw.duration),
        rolls     = {},
    }
    local final = ToBool(raw.allPassed) == true
    local winner = raw.winner
    if Readable(winner) then
        final = true
        d.winnerRoll = PlainNumber(winner.roll)
    end
    local infos = raw.rollInfos
    if Readable(infos) then
        for _, r in ipairs(infos) do
            local n = NormalizeRoll(r)
            if n then
                d.rolls[#d.rolls + 1] = n
                if n.isWinner then final = true end
            end
        end
    end
    d.final = final
    return d
end

local function Normalize(raw)
    local ok, d = pcall(NormalizeDrop, raw)
    if ok then return d end
end

-- byItem[itemID][encounterID..":"..lootListKey] = { key, drop, link, final, finalSeen }
-- encounters[encounterID][lootListKey] = itemID（換掉／移除時找得到舊的那一格）
local byItem, encounters = {}, {}
local hydrated = false

local function StoreClear()
    byItem, encounters = {}, {}
    hydrated = false
end

-- live：事件帶來的更新（第一次看到 final 的時間才記得準）；Hydrate 整份讀的是 false
local function ReplaceDrop(encounterID, lootListKey, d, live)
    local entries = encounters[encounterID]
    if not entries then
        entries = {}
        encounters[encounterID] = entries
    end
    local key = encounterID .. ":" .. lootListKey
    local item = d and d.itemID
    local old = entries[lootListKey]
    if old and old ~= item then
        local bucket = byItem[old]
        if bucket then
            bucket[key] = nil
            if not next(bucket) then byItem[old] = nil end
        end
    end
    entries[lootListKey] = item
    if not item then return end
    local bucket = byItem[item]
    if not bucket then
        bucket = {}
        byItem[item] = bucket
    end
    local prev = bucket[key]
    local finalSeen = prev and prev.finalSeen
    if live and d.final and not finalSeen then finalSeen = GetTime() end
    bucket[key] = { key = key, drop = d, link = d.linkKey, final = d.final, finalSeen = finalSeen }
end

local function UpdateEncounter(encounterID, live)
    local api = C_LootHistory
    if not (api and api.GetSortedDropsForEncounter) then return end
    local raw = SafeCall(api.GetSortedDropsForEncounter, encounterID)
    if not Readable(raw) then return end
    local seen = {}
    for _, rd in ipairs(raw) do
        local d = Normalize(rd)
        if d and d.key then
            seen[d.key] = true
            ReplaceDrop(encounterID, d.key, d, live)
        end
    end
    for lootListKey in pairs(encounters[encounterID] or EMPTY) do
        if not seen[lootListKey] then ReplaceDrop(encounterID, lootListKey, nil) end
    end
end

local function UpdateDrop(encounterID, lootListKey)
    local api = C_LootHistory
    local d = Normalize(SafeCall(api.GetSortedInfoForDrop, encounterID, lootListKey))
    if d then
        ReplaceDrop(encounterID, d.key or lootListKey, d, true)
    else
        UpdateEncounter(encounterID, true)
    end
end

-- 整份讀一次。讀不到（受限）就不蓋章，下次再試
local function Hydrate()
    local api = C_LootHistory
    if not (api and api.GetAllEncounterInfos) then return end
    local infos = SafeCall(api.GetAllEncounterInfos)
    if not Readable(infos) then return end
    hydrated = true
    for _, e in ipairs(infos) do
        local id = Readable(e) and PlainNumber(e.encounterID)
        if id then UpdateEncounter(id, false) end
    end
end

------------------------------------------------------------
-- roll 紀錄
------------------------------------------------------------
-- rolls[rollID] = {
--   id, linkKey, itemID,
--   capturedAt  建檔的 GetTime()
--   observedAt  建檔當下的拾取歷史時間
--   started     START_LOOT_ROLL 當下的拾取歷史時間（沒收到 START 就是 nil）
--   seenStart   有沒有收到 START_LOOT_ROLL（/reload 後才看到的是 false：第一份名單只建基準）
--   finished    收到 CANCEL_LOOT_ROLL／CANCEL_ALL_LOOT_ROLLS
--   key         綁定的拾取歷史那一筆（配上就不換）
--   seen        飄字已處理過的人（GUID 或名字）
-- }
local rolls = {}

local function HistTime()
    local api = C_LootHistory
    if not (api and api.GetLootHistoryTime) then return end
    return PlainNumber((SafeCall(api.GetLootHistoryTime)))
end

local function FillLink(roll)
    if roll.itemID or not GetLootRollItemLink then return end
    local key = ItemKey(PlainText((SafeCall(GetLootRollItemLink, roll.id))))
    local itemID = ItemIDOf(key)
    if itemID then roll.linkKey, roll.itemID = key, itemID end
end

local function NewRoll(id, fromStart)
    local r = { id = id, capturedAt = GetTime(), observedAt = HistTime(), seenStart = fromStart and true or false }
    if fromStart then r.started = r.observedAt end
    FillLink(r)
    rolls[id] = r
    return r
end

local function EnsureRoll(id)
    return rolls[id] or NewRoll(id, false)
end

local function DropOf(roll)
    if not (roll.key and roll.itemID) then return end
    local bucket = byItem[roll.itemID]
    local entry = bucket and bucket[roll.key]
    return entry and entry.drop
end

local function Score(roll, entry)
    -- 已經 final 的：只有「在這筆 roll 建檔之後才看到它變 final」的還算數
    if entry.final and not (entry.finalSeen and entry.finalSeen >= roll.capturedAt) then return end
    local d = entry.drop
    local score = (roll.linkKey and entry.link == roll.linkKey) and 20 or 10
    local started = d.startTime
    if started and roll.started then
        local diff = math.abs(roll.started - started)
        if diff > MATCH_WINDOW then return end
        score = score + MATCH_WINDOW - diff
    elseif started and roll.observedAt then
        -- /reload 後才看到的：只能確認掉落時間大致包住建檔那一刻
        if started > roll.observedAt + 3 then return end
        local dur = d.duration
        if dur and dur > 0 and started + dur < roll.observedAt - 3 then return end
    end
    if not entry.final then score = score + 2 end
    return score
end

-- 替還沒綁定的 roll 找拾取歷史的那一筆。平手不配；兩筆 roll 搶同一筆也都不配
local function ResolveAll()
    local pending = false
    for _, r in pairs(rolls) do
        if not r.key and r.itemID then pending = true; break end
    end
    if not pending then return end
    if not hydrated then Hydrate() end

    local used = {}
    for _, r in pairs(rolls) do
        if r.key then used[r.key] = true end
    end
    local proposals, claims = {}, {}
    for id, r in pairs(rolls) do
        if not r.key and r.itemID then
            local best, bestScore, tied
            for key, entry in pairs(byItem[r.itemID] or EMPTY) do
                local v = not used[key] and Score(r, entry)
                if v then
                    if not bestScore or v > bestScore then
                        best, bestScore, tied = entry, v, false
                    elseif v == bestScore then
                        tied = true
                    end
                end
            end
            if best and not tied then
                proposals[id] = best
                claims[best.key] = (claims[best.key] or 0) + 1
            end
        end
    end
    for id, entry in pairs(proposals) do
        if claims[entry.key] == 1 then rolls[id].key = entry.key end
    end
end

-- 收掉沒在顯示、而且已經結束（或不在進行中清單、或太舊）的紀錄
local function PruneRolls(displayed)
    local active
    if GetActiveLootRollIDs then
        local ids = SafeCall(GetActiveLootRollIDs)
        if Readable(ids) then
            active = {}
            for _, v in ipairs(ids) do
                local id = PlainNumber(v)
                if not id then active = nil; break end   -- 有一個讀不到就整份不信
                active[id] = true
            end
        end
    end
    local now = GetTime()
    for id, r in pairs(rolls) do
        if not displayed[id] then
            local age = now - r.capturedAt
            if r.finished or age > RECORD_TTL or (active and not active[id] and age > START_GRACE) then
                rolls[id] = nil
            end
        end
    end
end

------------------------------------------------------------
-- 統計與名單
------------------------------------------------------------
local myGUID

local function CountVotes(drop)
    local n = { need = 0, greed = 0, transmog = 0, pass = 0 }
    for _, r in ipairs(drop.rolls) do
        local cat = r.state and CAT_OF[r.state]
        if cat then n[cat] = n[cat] + 1 end
    end
    return n
end

local function ShortName(name)
    if Ambiguate then return Ambiguate(name, "short") end
    return name
end

local function ClassColored(text, class)
    local c = class and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or RAID_CLASS_COLORS[class])
    if not c then return text end
    if type(c.colorStr) == "string" then return "|c" .. c.colorStr .. text .. "|r" end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), text)
end

-- 職業色名字；副天賦需求用暴雪自己的格式字串（LOOT_HISTORY_OFF_SPEC_FMT，名字後面一段灰字，
-- 拾取歷史提示同一個；ruRU 是 %1$s 寫法，WoW 的 format 吃得下）
local function DisplayName(r)
    local s = ClassColored(ShortName(r.name), r.class)
    if r.state == ST_NEED_OFF then
        local fmt = type(LOOT_HISTORY_OFF_SPEC_FMT) == "string" and LOOT_HISTORY_OFF_SPEC_FMT or "%s |cff808080*|r"
        local ok, out = pcall(string.format, fmt, s)
        if ok and type(out) == "string" then s = out end
    end
    return s
end

-- 有點數的由高到低，其餘照名字
local function VoterOrder(a, b)
    if a.roll and b.roll then
        if a.roll ~= b.roll then return a.roll > b.roll end
    elseif a.roll or b.roll then
        return a.roll ~= nil
    end
    return a.short < b.short
end

local function Voters(drop, cat)
    local list = {}
    for _, r in ipairs(drop.rolls) do
        if r.name and r.state and CAT_OF[r.state] == cat then
            list[#list + 1] = { r = r, short = ShortName(r.name), roll = (r.roll and r.roll > 0) and r.roll or nil }
        end
    end
    table.sort(list, VoterOrder)
    return list
end

-- 飄字：照暴雪拾取歷史提示的規則（LootHistory.lua:63-90）。名單已排序，第一筆的狀態是 top；
-- 只飛 state <= top 而且 state < NoRoll 的人；多件保護的怪狀態（有 winner、自己不是 winner、
-- 點數比 winner 高）跳過。自己不飛（主天賦需求暴雪自己會播點數動畫；其餘選完彈窗就收了）。
-- 每人只處理一次：第一次看到他做了選擇（state 不是 NoRoll）就記進 seen，當下不合格的以後也不飛。
local function NewThrows(drop, seen, out)
    local first = drop.rolls[1]
    local top = first and first.state
    for _, r in ipairs(drop.rolls) do
        local st = r.state
        local who = r.guid or r.name
        if st and who and st ~= ST_NOROLL and not seen[who] then
            seen[who] = true
            local isSelf = r.isSelf or (myGUID ~= nil and r.guid == myGUID)
            local skip = drop.winnerRoll and not r.isWinner and r.roll and r.roll > drop.winnerRoll
            if not isSelf and not skip and r.name and top and st <= top and st < ST_NOROLL then
                out[#out + 1] = {
                    name   = ShortName(r.name),
                    points = (r.roll and r.roll > 0) and r.roll or nil,
                    cat    = CAT_OF[st] or "need",
                }
            end
        end
    end
    return out
end

------------------------------------------------------------
-- 覆蓋層
------------------------------------------------------------
local overlays = {}
local active = false

local function Gamepad()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end

local atlasOK = {}
local function SetDie(tex, cat)
    local atlas = DIE_ATLAS[cat] or DIE_ATLAS.need
    if atlasOK[atlas] == nil then
        atlasOK[atlas] = (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)) and true or false
    end
    if atlasOK[atlas] then tex:SetAtlas(atlas) else tex:SetTexture(DIE_FALLBACK) end
end

local function CreateLane(ov)
    local lane = CreateFrame("Frame", nil, ov)
    lane:SetSize(LANE_W, LANE_H)
    lane:EnableMouse(false)

    local strip = lane:CreateTexture(nil, "BACKGROUND")
    strip:SetAllPoints()
    strip:SetColorTexture(STRIP_GRAY, STRIP_GRAY, STRIP_GRAY, STRIP_ALPHA)

    local die = lane:CreateTexture(nil, "ARTWORK")
    die:SetPoint("LEFT", 3, 0)
    die:SetSize(DIE_SIZE, DIE_SIZE)
    SetDie(die, "need")
    lane.die = die
    lane.spin = die:CreateAnimationGroup()
    lane.turn = lane.spin:CreateAnimation("Rotation")
    lane.turn:SetOrigin("CENTER", 0, 0)
    lane.turn:SetSmoothing("OUT")

    lane.points = lane:CreateFontString(nil, "OVERLAY")
    lane.points:SetPoint("LEFT", die, "RIGHT", 4, 0)
    lane.name = lane:CreateFontString(nil, "OVERLAY")
    lane.name:SetPoint("LEFT", lane.points, "RIGHT", 6, 0)
    lane.name:SetWidth(NAME_W)
    lane.name:SetJustifyH("LEFT")
    lane.name:SetWordWrap(false)

    lane.spark = lane:CreateTexture(nil, "OVERLAY")
    lane.spark:SetTexture(SPARK_TEX)
    lane.spark:SetPoint("CENTER", die, "CENTER")
    lane.spark:SetBlendMode("ADD")

    lane:Hide()
    return lane
end

local function ApplyFonts(ov)
    local path, flags = FontPath(Cfg().font), OutlineFlags()
    for _, fs in pairs(ov.countText) do SetFontSafe(fs, path, COUNT_SIZE, flags) end
    if ov.secondsText then SetFontSafe(ov.secondsText, path, SECONDS_SIZE, flags) end
    for _, lane in ipairs(ov.lanes) do
        SetFontSafe(lane.points, path, POINTS_SIZE, flags)
        SetFontSafe(lane.name, path, NAME_SIZE, flags)
    end
end

local function StopThrows(ov)
    wipe(ov.queue)
    ov.throwing = false
    ov.heat, ov.lastThrow, ov.launchDelay = nil, nil, 0
    for _, lane in ipairs(ov.lanes) do
        lane.spin:Stop()
        lane.elapsed = nil
        lane:Hide()
    end
end

-- 每幀（只在有飄字時）：空的條從佇列拿一筆發射；在飛的往外滑（三次方 ease-out）、上下回彈、淡出
local function UpdateThrows(ov, dt)
    local playing = false
    ov.launchDelay = math.max(0, (ov.launchDelay or 0) - dt)
    for i, lane in ipairs(ov.lanes) do
        if not lane.elapsed and #ov.queue > 0 and ov.launchDelay == 0 then
            local t = table.remove(ov.queue, 1)
            ov.launchDelay = 0.20 - 0.09 * t.strength
            ov.spinDir = -(ov.spinDir or 1)      -- 骰子左右輪流轉（原本跟著框的震動方向，震動拿掉了）
            local c = THROW_COLOR[t.cat] or THROW_COLOR.need
            lane.strength = t.strength
            lane.elapsed = 0
            SetDie(lane.die, t.cat)
            lane.points:SetText(t.points and tostring(t.points) or "")
            lane.points:SetTextColor(c[1], c[2], c[3])
            lane.spark:SetVertexColor(c[1], c[2], c[3])
            lane.name:SetText(t.name)
            lane.name:SetTextColor(1, 1, 1)
            lane:SetAlpha(0.85)
            lane:Show()
            lane.spin:Stop()
            lane.turn:SetDegrees(ov.spinDir * (t.strength >= 0.5 and 720 or 360))
            lane.turn:SetDuration(0.48 - 0.10 * t.strength)
            lane.spin:Play()
            playing = true
        end
        if lane.elapsed then
            lane.elapsed = lane.elapsed + dt
            local t = lane.elapsed
            if t >= LANE_LIFE then
                lane.elapsed = nil
                lane:Hide()
            else
                playing = true
                local s = lane.strength
                local rise = math.min(1, t / 0.18)
                local fade = math.min(1, (LANE_LIFE - t) / 0.24)
                local travel = 1 - (1 - rise) ^ 3
                local rebound = math.sin(math.pi * rise) * (8 + 6 * s)
                lane:SetAlpha((0.85 + 0.15 * rise) * fade)
                lane:ClearAllPoints()
                lane:SetPoint("LEFT", ov, "RIGHT", 4 + (22 + 15 * s) * travel, 24 - i * LANE_H + rebound)
                lane.spark:SetSize(12 + (28 + 14 * s) * travel, 20 + 10 * travel)
                lane.spark:SetAlpha((1 - math.min(1, t / 0.32)) * 0.88)
            end
        end
    end
    if not playing and #ov.queue == 0 then ov.throwing = false end
end

-- 排進佇列。heat：短時間內連續來的越後面越「用力」（飛得遠、轉兩圈、發射間隔短），照 SanctuaryUI
local function PlayThrows(ov, list)
    if #list == 0 then return end
    local now = GetTime()
    local elapsed = ov.lastThrow and math.max(0, now - ov.lastThrow) or 0
    local heat = (ov.heat or 0) * math.exp(-elapsed / 0.48)
    for _, t in ipairs(list) do
        t.strength = math.min(1, heat / 2.4)
        heat = math.min(3.4, heat + 1)
        if #ov.queue < QUEUE_MAX then ov.queue[#ov.queue + 1] = t end
    end
    ov.heat, ov.lastThrow = heat, now
    ov.throwing = true
end

local function SecondsText(ms)
    local s = math.ceil(ms / 1000)
    if s >= 60 then return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
    return tostring(s)
end

-- 人數與秒數的顯隱（Paint 之後、以及每 TICK 跟著按鈕顯隱／NeedRollAnim／剩餘時間走）
local function UpdateVisuals(ov)
    local c = Cfg()
    local host = ov.host
    local anim = host.NeedRollAnim and host.NeedRollAnim:IsShown() and true or false
    local counts = (c.counts and not anim) and ov.counts or nil
    for cat, fs in pairs(ov.countText) do
        local n = counts and counts[cat] or 0
        if n > 0 and ov.buttons[cat]:IsShown() then
            if fs.shownN ~= n then
                fs:SetText(n)
                fs.shownN = n
            end
            fs:Show()
        else
            fs:Hide()
        end
    end

    local sec = ov.secondsText
    if sec then
        local txt
        if c.seconds and not anim and ov.rollID then
            local left = PlainNumber((SafeCall(GetLootRollTimeLeft, ov.rollID)))
            if left and left > 0 then txt = SecondsText(left) end
        end
        if txt then
            if sec.shownText ~= txt then
                sec:SetText(txt)
                sec.shownText = txt
            end
            sec:Show()
        else
            sec:Hide()
        end
    end
end

-- 清掉上一筆（換了 roll、彈窗收起、功能關掉）
local function Blank(ov)
    ov.rollID, ov.counts = nil, nil
    for _, fs in pairs(ov.countText) do fs:Hide() end
    if ov.secondsText then ov.secondsText:Hide() end
    StopThrows(ov)
end

-- 資料有變（或換了一筆）：重算人數、處理新的擲骰
local function Paint(ov)
    local roll = ov.rollID and rolls[ov.rollID]
    local drop = roll and DropOf(roll)
    ov.counts = drop and CountVotes(drop) or nil
    if drop then
        -- 沒收到 START_LOOT_ROLL 的（/reload 後才看到）第一份名單只建基準、不播
        local had = roll.seen ~= nil
        roll.seen = roll.seen or {}
        local list = NewThrows(drop, roll.seen, {})
        if (had or roll.seenStart) and Cfg().throws then PlayThrows(ov, list) end
    end
    UpdateVisuals(ov)
end

-- 彈窗換了一筆（或重新出現）：清掉上一筆、認領這一筆
local function Adopt(ov, id)
    Blank(ov)
    ov.rollID = id
    ov.acc = 0
    -- 框被點一下會提層（toplevel）：覆蓋層跟著維持在框＋10
    local lvl = PlainNumber(ov.host:GetFrameLevel())
    if lvl and ov:GetFrameLevel() ~= lvl + OVERLAY_LEVEL then ov:SetFrameLevel(lvl + OVERLAY_LEVEL) end
    FillLink(EnsureRoll(id))
end

-- 覆蓋層自己的 OnUpdate：父框（暴雪的彈窗）藏起來就不跑。這是我們唯一掛在框上的腳本
local function OverlayOnUpdate(ov, dt)
    local id = PlainNumber(ov.host.rollID)
    if id ~= ov.rollID then
        if id and not Gamepad() then
            Adopt(ov, id)
            ResolveAll()
            Paint(ov)
        elseif ov.rollID then
            Blank(ov)
        end
    end
    if ov.throwing then UpdateThrows(ov, dt) end
    ov.acc = (ov.acc or 0) + dt
    if ov.acc < TICK then return end
    ov.acc = 0
    if ov.rollID then UpdateVisuals(ov) end
end

------------------------------------------------------------
-- 滑過名單：暴雪的 OnEnter 跑完之後（SetOwner＋標題＋停用原因＋Show）往後接
------------------------------------------------------------
local function AddVoterLines(drop, cat, n)
    GameTooltip:AddLine(L["Selected: %d"]:format(n), GRAY[1], GRAY[2], GRAY[3])
    local list = Voters(drop, cat)
    if cat == "pass" then
        -- 放棄：只有名字，超過 10 人改兩欄
        local total = #list
        if total <= PASS_SPLIT then
            for i = 1, total do GameTooltip:AddLine(DisplayName(list[i].r), 1, 1, 1) end
        else
            local shown = math.min(total, MAX_ROWS * 2)
            local rows = math.ceil(shown / 2)
            for i = 1, rows do
                local right = (i + rows <= shown) and DisplayName(list[i + rows].r) or ""
                GameTooltip:AddDoubleLine(DisplayName(list[i].r), right, 1, 1, 1, 1, 1, 1)
            end
            if total > shown then
                GameTooltip:AddLine(L["%d more"]:format(total - shown), GRAY[1], GRAY[2], GRAY[3])
            end
        end
        return
    end
    -- 需求／貪婪／塑形：一人一行，左名字（職業色）右點數；還沒有點數的「—」
    local shown = math.min(#list, MAX_ROWS)
    for i = 1, shown do
        local v = list[i]
        if v.roll then
            GameTooltip:AddDoubleLine(DisplayName(v.r), tostring(v.roll), 1, 1, 1, 1, 1, 1)
        else
            GameTooltip:AddDoubleLine(DisplayName(v.r), "—", 1, 1, 1, DASH_GRAY[1], DASH_GRAY[2], DASH_GRAY[3])
        end
    end
    if #list > shown then
        GameTooltip:AddLine(L["%d more"]:format(#list - shown), GRAY[1], GRAY[2], GRAY[3])
    end
end

local function OnButtonEnter(ov, cat, btn)
    if not active or not Cfg().voters or Gamepad() then return end
    -- 暴雪的 OnEnter 剛把提示交給這顆按鈕；不是（別的插件搶走了）就不加
    if not GameTooltip:IsOwned(btn) then return end
    local id = PlainNumber(ov.host.rollID)
    local roll = id and rolls[id]
    local drop = roll and DropOf(roll)
    if not drop then return end
    local n = CountVotes(drop)[cat]
    if not n or n == 0 then return end
    AddVoterLines(drop, cat, n)
    GameTooltip:Show()
end

local function BuildOverlay(index)
    local host = _G["GroupLootFrame" .. index]
    local box = host and host.LootButtonContainer
    if not box then return end

    local ov = CreateFrame("Frame", nil, host)
    ov:SetAllPoints(host)
    ov:EnableMouse(false)
    ov:SetFrameLevel(host:GetFrameLevel() + OVERLAY_LEVEL)
    ov.host = host
    ov.buttons, ov.countText = {}, {}
    ov.queue, ov.lanes = {}, {}
    ov.acc = 0

    for _, b in ipairs(BUTTONS) do
        local btn = box[b.key]
        if btn then
            ov.buttons[b.cat] = btn
            local fs = ov:CreateFontString(nil, "OVERLAY")
            fs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", COUNT_X, COUNT_Y)
            fs:SetTextColor(1, 1, 1)
            fs:Hide()
            ov.countText[b.cat] = fs
            local cat = b.cat
            btn:HookScript("OnEnter", function(self) OnButtonEnter(ov, cat, self) end)
        end
    end

    if host.Timer then
        local fs = ov:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("CENTER", host.Timer, "CENTER", 0, SECONDS_Y)
        fs:SetTextColor(1, 1, 1)
        fs:Hide()
        ov.secondsText = fs
    end

    for i = 1, LANES do ov.lanes[i] = CreateLane(ov) end

    ApplyFonts(ov)        -- FontString 要先有字型才能 SetText
    ov:SetScript("OnUpdate", OverlayOnUpdate)
    return ov
end

local built = false
local function BuildOverlays()
    if built then return end
    built = true
    for i = 1, NUM_FRAMES do
        local ov = BuildOverlay(i)
        if ov then overlays[#overlays + 1] = ov end
    end
end

------------------------------------------------------------
-- 事件：當下只記帳，重畫排到下一幀
------------------------------------------------------------
local ev = CreateFrame("Frame")
local histQueue = {}
local flushQueued = false

local EVENTS = {
    "START_LOOT_ROLL", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS",
    "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER", "LOOT_HISTORY_CLEAR_HISTORY",
}

-- 拾取歷史的事件：同一次 flush 裡同一筆只讀一次；CLEAR 之後整份重讀
local function ProcessHistory()
    if #histQueue == 0 then return end
    local done = {}
    for _, q in ipairs(histQueue) do
        local kind = q[1]
        if kind == "clear" then
            StoreClear()
            done = {}
            for _, r in pairs(rolls) do r.key = nil end
        elseif hydrated then
            local tag = kind .. ":" .. q[2] .. ":" .. (q[3] or "")
            if not done[tag] then
                done[tag] = true
                if kind == "drop" then UpdateDrop(q[2], q[3]) else UpdateEncounter(q[2], true) end
            end
        end
        -- 還沒 hydrate：這些更新跳過，下面整份讀的時候就包含了
    end
    wipe(histQueue)
end

local function Flush()
    flushQueued = false
    if not active then
        wipe(histQueue)
        return
    end
    local pad = Gamepad()

    -- 目前顯示中的彈窗先建檔（/reload 後才看到的沒收到 START_LOOT_ROLL）
    local displayed = {}
    for _, ov in ipairs(overlays) do
        if ov.host:IsShown() then
            local id = PlainNumber(ov.host.rollID)
            if id then
                displayed[id] = true
                EnsureRoll(id)
            end
        end
    end
    PruneRolls(displayed)

    if not next(rolls) then
        -- 手上沒有在追的 roll：拾取歷史不必跟，作廢，下次有 roll 再整份讀
        if hydrated or next(encounters) then StoreClear() end
        wipe(histQueue)
    else
        ProcessHistory()
        if not hydrated then Hydrate() end
        for _, r in pairs(rolls) do FillLink(r) end
        ResolveAll()
    end

    for _, ov in ipairs(overlays) do
        local id = (not pad and ov.host:IsShown()) and PlainNumber(ov.host.rollID) or nil
        if id then
            if id ~= ov.rollID then Adopt(ov, id) end
            Paint(ov)
        elseif ov.rollID then
            Blank(ov)
        end
    end
end

local function QueueFlush()
    if flushQueued then return end
    flushQueued = true
    C_Timer.After(0, Flush)
end

ev:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "START_LOOT_ROLL" then
        local id = PlainNumber(a1)
        if id then
            local r = rolls[id]
            if not r or r.finished then
                NewRoll(id, true)
            elseif not r.seenStart then
                r.seenStart = true
                r.started = r.started or HistTime()
            end
        end
    elseif event == "CANCEL_LOOT_ROLL" then
        local id = PlainNumber(a1)
        local r = id and rolls[id]
        if r then r.finished = true end
    elseif event == "CANCEL_ALL_LOOT_ROLLS" then
        for _, r in pairs(rolls) do r.finished = true end
    else
        -- 拾取歷史：沒有在追的 roll 就直接作廢存的那份，不排隊也不重畫
        if not next(rolls) then
            if hydrated or next(encounters) then StoreClear() end
            return
        end
        if event == "LOOT_HISTORY_UPDATE_DROP" then
            local enc, key = PlainNumber(a1), PlainNumber(a2)
            if enc and key then
                histQueue[#histQueue + 1] = { "drop", enc, key }
            elseif enc then
                histQueue[#histQueue + 1] = { "enc", enc }
            end
        elseif event == "LOOT_HISTORY_UPDATE_ENCOUNTER" then
            local enc = PlainNumber(a1)
            if enc then histQueue[#histQueue + 1] = { "enc", enc } end
        elseif event == "LOOT_HISTORY_CLEAR_HISTORY" then
            histQueue[#histQueue + 1] = { "clear" }
        end
    end
    QueueFlush()
end)

------------------------------------------------------------
-- 開關
------------------------------------------------------------
local started = false     -- Init（PLAYER_LOGIN）之後才動

local function Supported()
    return (C_LootHistory and C_LootHistory.GetSortedInfoForDrop and GetLootRollTimeLeft
        and _G.GroupLootFrame1) and true or false
end

local function WantActive()
    local c = Cfg()
    return (c.counts or c.voters or c.seconds or c.throws) and true or false
end

-- 設定一改就呼叫；叫幾次都沒有副作用。改完立刻重畫目前開著的彈窗
function RI.Apply()
    if not started then return end
    local want = Supported() and WantActive()
    if want and not active then
        BuildOverlays()
        for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
        active = true
        for _, ov in ipairs(overlays) do ov:Show() end
    elseif not want and active then
        ev:UnregisterAllEvents()
        active = false
        wipe(rolls)
        wipe(histQueue)
        StoreClear()
        for _, ov in ipairs(overlays) do
            Blank(ov)
            ov:Hide()
        end
    end
    if not active then return end
    local throws = Cfg().throws
    for _, ov in ipairs(overlays) do
        ApplyFonts(ov)
        if not throws then StopThrows(ov) end
    end
    Flush()
end

------------------------------------------------------------
-- 對內 API（給 Options/Controls.lua 用；走 ns，不開全域）
------------------------------------------------------------
local TOGGLES = { counts = true, voters = true, seconds = true, throws = true }

function RI.Get(key)
    return Cfg()[key]
end

function RI.Set(key, v)
    local c = Cfg()
    if TOGGLES[key] then
        c[key] = v and true or false
    elseif key == "font" then
        c.font = type(v) == "string" and v or ""
    elseif key == "outline" then
        c.outline = (type(v) == "string" and OUTLINE_VALID[v]) and v or ""
    else
        return
    end
    RI.Apply()
end

RI.FontItems = FontItems
RI.OutlineItems = OutlineItems

ns.RegisterCallback("Init", "GroupLootRollInfo", function()
    myGUID = PlainText(UnitGUID("player"))
    started = true
    RI.Apply()
end)
