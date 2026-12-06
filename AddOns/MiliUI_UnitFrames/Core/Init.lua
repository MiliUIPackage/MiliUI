------------------------------------------------------------
-- MiliUI_UnitFrames 命名空間與常數
------------------------------------------------------------
local ADDON, ns = ...

-- 永恆版（WoW Forever，遊戲型別 camelot）：WOW_PROJECT_CAMELOT 只在永恆載入時才定義，
-- 正式服是 nil。詳見 .claude/notes/wow-forever-vs-retail-api.md
ns.IS_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (WOW_PROJECT_FOREVER ~= nil and WOW_PROJECT_ID == WOW_PROJECT_FOREVER) or false

local L = ns.L          -- Locales\Locale.lua 在 TOC 排在本檔之前

ns.ADDON_NAME  = ADDON
ns.VERSION     = C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"
ns.DB_VERSION  = 44          -- schemaVersion，遷移鏈用（DB.Migrate 加條目時一起 bump）
                             -- ⚠ 沒有 12：開發期間推到 12 又整包丟掉，本機 SV 的
                             -- schemaVersionSeen 記著 12，重用會讓那步遷移被靜默跳過

-- 支援的單位（spawn 順序）
ns.UNITS = {
    "player", "target", "targettarget", "targettargettarget",
    "focus", "focustarget", "pet", "pettarget",
    "party1", "party2", "party3", "party4",
    "party1target", "party2target", "party3target", "party4target",
    "boss1", "boss2", "boss3", "boss4", "boss5",
    "boss1target", "boss2target", "boss3target", "boss4target", "boss5target",
}

-- unit token → DB key（boss1-5 共用一份設定，boss1-5target、party1-4 也是）
ns.UNIT_KEYS = {
    player = "player", target = "target", targettarget = "targettarget",
    targettargettarget = "targettargettarget",
    focus = "focus", focustarget = "focustarget",
    pet = "pet", pettarget = "pettarget",
    party1 = "party", party2 = "party", party3 = "party", party4 = "party",
    party1target = "partytarget", party2target = "partytarget",
    party3target = "partytarget", party4target = "partytarget",
    boss1 = "boss", boss2 = "boss", boss3 = "boss", boss4 = "boss", boss5 = "boss",
    boss1target = "bosstarget", boss2target = "bosstarget", boss3target = "bosstarget",
    boss4target = "bosstarget", boss5target = "bosstarget",
}

-- 一份設定對應多個框的單位（框自己帶 stackIndex＝token 裡的數字，第 2 格起依 growth/spacing 排）。
-- 設定面板的「多個首領的排列」那一節、預覽的多顆孿生、SpawnUnitFrame 的 stackIndex
-- 都問這張表 —— 以前是三處各寫一次 `unitKey == "boss"`，加第二個就得三處都記得改。
-- ⚠ 版面用途（排位／預覽第一格／編輯模式只有第一格可拖）一律讀 stackIndex。
--   uf.bossIndex 只有 bossN 本身才有，語意是「這是第幾隻首領」（頭像拿它對地城手冊的
--   displayID，見 Elements/Portrait.lua）——隊友框絕不能有，不然打首領時隊友頭像會換成首領。
ns.MULTI_UNIT_KEYS = { boss = true, bosstarget = true, party = true, partytarget = true }

-- 「某某的目標」：token 是 <別的單位>target，指向誰不固定、而且**沒有自己的單位事件**。
-- 驅散類型邊框在這些框上整個不提供（見 Elements/DispelHighlight.lua 的 IsOn）。
ns.INDIRECT_UNIT_KEYS = {
    targettarget = true, targettargettarget = true, focustarget = true,
    pettarget = true, partytarget = true, bosstarget = true,
}

-- DB key → 這個 key 底下的 token（照 ns.UNITS 的順序；多格單位第 n 個就是第 n 格）。
-- 錨定用：「隊伍的目標第 3 格」要找「隊伍第 3 格」的框（見 Core/UnitFrame.lua 的 ns.AnchorHost）
ns.KEY_TOKENS = {}
for _, unit in ipairs(ns.UNITS) do
    local key = ns.UNIT_KEYS[unit]
    ns.KEY_TOKENS[key] = ns.KEY_TOKENS[key] or {}
    tinsert(ns.KEY_TOKENS[key], unit)
end

------------------------------------------------------------
-- 隊伍框裡「自己那一格」（frame.includeSelf）與它的目標條
--
-- 這兩格畫的單位是 player／target，跟真正的玩家框、目標框是**同一個 token**。
-- 而 ns.frames、事件追蹤器、Metro 輪詢鍵全部拿「框鍵」當索引 ⇒ 不能沿用 token 當鍵，
-- 否則第二個 player 框會把真正的玩家框蓋掉（資源條、載具切換、施法條全跟著錯位）。
-- 所以分兩個欄位：
--   uf.frameKey  在 ns.frames 裡的鍵（partyplayer／partyplayertarget；一般框＝token 本身）
--   uf.baseUnit  畫的是誰（player／target），所有 Unit API 照舊讀這個
--   uf.selfSlot  true ＝ 這是隊伍裡的自己那格（或它的目標條），「真正的玩家框才有」的東西都要擋它
-- ⚠ 不放進 ns.UNITS：ns.KEY_TOKENS 是照 ns.UNITS 建的，錨定配對「隊伍的目標第 n 格貼隊伍第 n 格」
--   靠它；自己那格插進去的話後面每一格都錯開一位，目標條就貼到別的隊友身上。
--   要「所有框鍵」的地方（spawn、套用設定、除錯列表）改走 ns.FRAME_KEYS。
------------------------------------------------------------
ns.SELF_TOKEN = { partyplayer = "player", partyplayertarget = "target" }
-- 反查：這個 token 的事件還要多刷哪一個框鍵（Core/Events.lua 的 RefreshUnit）
ns.SELF_TWIN = { player = "partyplayer", target = "partyplayertarget" }
ns.UNIT_KEYS.partyplayer = "party"
ns.UNIT_KEYS.partyplayertarget = "partytarget"

-- 所有框鍵（spawn 順序）：自己那格排在隊友四格後面、它的目標條排在隊友的目標條後面
ns.FRAME_KEYS = {}
for _, unit in ipairs(ns.UNITS) do
    tinsert(ns.FRAME_KEYS, unit)
    if unit == "party4" then tinsert(ns.FRAME_KEYS, "partyplayer") end
    if unit == "party4target" then tinsert(ns.FRAME_KEYS, "partyplayertarget") end
end

-- 全域框架名（其他插件靠這些名字整合，例如 MiliUI Focuser）
ns.GLOBAL_NAMES = {
    partyplayer = "MiliUIUF_PartyPlayer", partyplayertarget = "MiliUIUF_PartyPlayerTarget",
    player = "MiliUIUF_Player", target = "MiliUIUF_Target",
    targettarget = "MiliUIUF_TargetTarget", targettargettarget = "MiliUIUF_TargetTargetTarget",
    focus = "MiliUIUF_Focus", focustarget = "MiliUIUF_FocusTarget",
    pet = "MiliUIUF_Pet", pettarget = "MiliUIUF_PetTarget",
    party1 = "MiliUIUF_Party1", party2 = "MiliUIUF_Party2",
    party3 = "MiliUIUF_Party3", party4 = "MiliUIUF_Party4",
    party1target = "MiliUIUF_Party1Target", party2target = "MiliUIUF_Party2Target",
    party3target = "MiliUIUF_Party3Target", party4target = "MiliUIUF_Party4Target",
    boss1 = "MiliUIUF_Boss1", boss2 = "MiliUIUF_Boss2", boss3 = "MiliUIUF_Boss3",
    boss4 = "MiliUIUF_Boss4", boss5 = "MiliUIUF_Boss5",
    boss1target = "MiliUIUF_Boss1Target", boss2target = "MiliUIUF_Boss2Target",
    boss3target = "MiliUIUF_Boss3Target", boss4target = "MiliUIUF_Boss4Target",
    boss5target = "MiliUIUF_Boss5Target",
}

-- 單位顯示名（設定介面用）
ns.UNIT_LABELS = {
    player = L["Player"], target = L["Target"], targettarget = L["Target of Target"],
    targettargettarget = L["Target of Target of Target"],
    focus = L["Focus"], focustarget = L["Focus Target"],
    pet = L["Pet"], pettarget = L["Pet Target"], party = L["Party"], partytarget = L["Party Target"],
    boss = L["Boss"], bosstarget = L["Boss Target"], totem = L["Summons"],
}

ns.frames = {}          -- [unitToken] = uf
ns.playerClass = select(2, UnitClass("player"))   -- player token 不受 12.1 身分限制，安全

-- 聊天前綴與暴雪設定頁標題共用，跟 TOC 的 [頭像] 標籤同色
ns.PREFIX_COLOR = "|cff4DD2FF"

-- 環狀 log：只留最近 max 筆，每筆帶 GetTime 戳記（%1000 讓數字短一點）。
-- ⚠ 參數裡可能有秘密值：string.format 遇到秘密值會拋錯，所以包 pcall，
--   炸了就退回印 fmt 本身，log 函式自己絕對不能拋錯。
local function RingLog(list, max, fmt, ...)
    local ok, line = pcall(string.format, fmt, ...)
    tinsert(list, ("[%.2f] %s"):format(GetTime() % 1000, ok and line or fmt))
    if #list > max then tremove(list, 1) end
end

-- 點擊／開窗流程 log（抓「點小地圖鈕沒開起來」用），/muf debug 印出
ns.clickLog = {}
function ns.LogClick(fmt, ...)
    RingLog(ns.clickLog, 40, fmt, ...)
end

------------------------------------------------------------
-- 重畫時間線
--
-- 抓「換目標之後名字／頭像停在上一個單位」這類問題用。那類症狀的本質是
-- 「unitchanged 那次全量重畫沒有跑」，而它可能在三個地方被吃掉：
-- RefreshUnit 的可見度閘、同幀戳記去重、延到下一幀的事件 flush。三處各自
-- 記一行，加上「重畫當下看到的是誰」，事後就能對出是哪一道閘。
--
-- 只記 unitchanged 相關（換目標／顯示／閘框／輪詢／事件排程），數值桶不記——
-- 那些每秒幾十次，記了只會把有用的行擠掉。
------------------------------------------------------------
ns.refreshLog = {}
function ns.LogRefresh(fmt, ...)
    RingLog(ns.refreshLog, 60, fmt, ...)
end

-- 秘密值印不出來，記 log 時一律先過這層：秘密 → "<secret>"，nil → "nil"
function ns.LogStr(v)
    if v == nil then return "nil" end
    if ns.IsSecret(v) then return "<secret>" end
    return tostring(v)
end

------------------------------------------------------------
-- 錯誤收集與封鎖動作攔截
--
-- 兩件事都在共用層 Libs/MiliUIWidgets/Errors.lua：
--   ns.ReportError  xpcall 的訊息處理器。三道守衛，其中一道是「err 本身可能是
--                   秘密字串」—— tostring(secret) 是禁止操作，而這支處理器最常
--                   被秘密值流過的那條路徑叫到。
--   封鎖動作攔截    「嘗試進行 Blizzard UI 專屬動作，遭到封鎖」那個彈窗來自
--                   ADDON_ACTION_FORBIDDEN，**pcall 攔不住**（不是 Lua error，
--                   是引擎事件）。事件會點名是哪個插件的哪個函式。
--
-- ⚠ ns.trace 是我們自己在做敏感操作前留的麵包屑（見 Core/Events.lua 的 Reg）。
--   事件發生時它是 nil ⇒ **不是我們自己呼叫的**，是暴雪的程式碼跑在被我們染過的
--   東西上 —— 那一句就能把「我方 bug」和「taint 傳染」分開。共用層會一起印出來。
------------------------------------------------------------
ns.Errors.Install(function(line)
    print(ns.PREFIX_COLOR .. "[米利頭像]|r |cffff5555" .. line .. "|r")
end)

------------------------------------------------------------
-- 溢盾光暈：用秘密布林開關貼圖，但**不讀它**
--
-- `calc:GetDamageAbsorbs()` 的第二個回傳 isClamped 在吸收量溢出滿血時為真，
-- 它是秘密值不能 if。`SetAlphaFromBoolean(bool, 1, 0)` 由 C 端決定 alpha，
-- 貼圖保持 Shown、靠透明度隱藏。
------------------------------------------------------------
function ns.SetOvershieldGlow(glow, enabled, isClamped)
    if not glow then return end
    if enabled and isClamped ~= nil and glow.SetAlphaFromBoolean then
        glow:Show()
        glow:SetAlphaFromBoolean(isClamped, 1, 0)
    else
        glow:Hide()
    end
end

_G.MiliUIUF = ns
