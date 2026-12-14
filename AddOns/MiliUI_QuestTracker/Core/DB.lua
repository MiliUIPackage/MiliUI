------------------------------------------------------------
-- 設定資料：預設值、nil-merge
--
-- ⚠ MergeDefaults 只補 nil：發佈後要改任何預設值，都得配一條遷移（版本閘＋值閘）。
------------------------------------------------------------
local _, ns = ...

ns.DB = {}
local DB = ns.DB

-- 滑桿範圍：設定頁與 DB 正規化共用，改一處兩邊一起動
DB.LIMITS = {
    headerSize    = { 8, 24 },
    titleSize     = { 8, 24 },
    objectiveSize = { 8, 24 },
    bgAlpha       = { 0, 1 },
    barWidth      = { 150, 400 },
}

local function BuildDefaults()
    return {
        schemaVersion = ns.DB_VERSION,
        optionsWindow = { x = 0, y = 0 },

        -- 位置。編輯模式本來就管著追蹤器的位置，但拖一次太麻煩，所以只要玩家
        -- 用搬家遮罩拖過一次，之後就由我們接管：`set` 之後每次載入／版面套用
        -- 都把它貼回這裡記的座標。右鍵遮罩＝清掉，位置交還給編輯模式。
        -- 座標是 point（TOPLEFT／TOPRIGHT，離得近的那一邊）相對 UIParent 同一角的
        -- 位移（y 為負）—— 追蹤器的內容往下長，用 CENTER 位移的話內容一多整條就會
        -- 自己往上飄；水平貼近邊，UIParent 寬度變了位置才不會漂。point 是 nil
        -- ＝舊格式（一律距左緣），Modules/Position.lua 套用時就地換掉。
        position = { set = false, x = 0, y = 0 },

        -- 玩家自己按標題列摺起來的狀態。存檔的理由：摺疊是一個明確的意圖
        -- （「我現在不想看任務」），重載之後自己彈回來等於把那個意圖丟掉。
        -- 自動條件造成的摺疊**不寫進這裡**，那是暫時狀態。
        folded = false,

        appearance = {
            -- 字型。"" = 沿用暴雪原本的字型（每個 FontString 原字型不見得相同）
            font          = "",
            outline       = "OUTLINE",   -- SetFont flags，選項見 Media.OUTLINE_ITEMS
            headerSize    = 15,
            titleSize     = 14,
            objectiveSize = 13,

            -- 文字顏色
            titleColor     = { r = 1.00, g = 0.91, b = 0.47 },  -- 任務標題（金）
            completedColor = { r = 0.25, g = 1.00, b = 0.35 },  -- 已完成（綠）
            focusColor     = { r = 0.87, g = 0.25, b = 1.00 },  -- 追蹤中（紫）
            objectiveColor = { r = 0.72, g = 0.72, b = 0.72 },  -- 目標行（灰）

            -- 目標進度（Modules/Skin.lua 的「目標進度」段）。
            -- 上色：帶 x/y 的目標行紅→黃→綠，暴雪判完成之後換 completedColor；沒有數字的行仍是 objectiveColor。
            -- 關著時打勾的行是白（Skin.ColorLine），其餘 objectiveColor
            -- 1.0.10 發佈時預設開，2026-10-15 改預設關 ⇒ 配 DB_VERSION 3 的遷移（見 Migrate）
            progressColor   = false,
            -- 行尾接「(38%)」。預設關：x/y 已經寫在行上，百分比是加碼的資訊
            progressPercent = false,

            -- 區段標題（任務／成就／專業…）。預設吃職業色，關掉才讀 headerColor
            headerUseClass = true,
            headerColor    = { r = 1.00, g = 1.00, b = 1.00 },

            -- 背景：純色直角，蓋在追蹤器後面。
            -- ⚠ 顏色與不透明度是**套組共用值**，不是這支自己挑的：0x1A ＋ 0.8 跟
            --   MiliUI_DamageMeters 的視窗底一模一樣（那邊的常數叫 DARK_BG）。
            --   要改就兩邊一起改，不然兩個視窗擺在一起會看得出色差。
            --   標題列則跟傷害統計的標題列一樣走**不透明**，見 Chrome.ApplyStyle。
            background = false,
            bgColor    = { r = 0.102, g = 0.102, b = 0.102 },
            bgAlpha    = 0.8,

            -- 1px 分隔線（標題列下緣＋每個區段標題下緣），吃強調色
            dividers = true,

            -- 剝掉暴雪的裝飾貼圖（羊皮紙、光暈、緞帶）
            stripArt = true,

            -- 用暴雪現成的 Crosshair_* atlas 在區塊右上角標任務類型
            questIcons = true,

            -- 暴雪的「所有目標」主標題列。我們自己有一條，預設把它藏起來
            hideBlizzardHeader = true,

            -- 點區段標題（任務／成就…）就收合那一段。做法是把原生 +/- 鈕的
            -- 點擊區撐到整條 header 寬，點擊仍然走暴雪自己的 OnClick
            clickHeaderToCollapse = true,
        },

        -- 音效（Modules/Sound.lua）。questComplete：false ＝ 無；"file:<檔案編號>" ＝ 遊戲內建語音；
        -- 其餘字串 ＝ LibSharedMedia 音效名。預設無：追蹤器本來就不出聲，要響是玩家自己選的
        sounds = {
            questComplete = false,
        },

        titleBar = {
            enabled   = true,
            showCount = true,
            -- 點標題列摺疊整份清單
            clickToFold = true,
        },

        -- 自動摺疊條件。全部是「暫時摺疊」，離開該情境就自己展開，
        -- 不會蓋掉玩家手動摺疊的狀態
        visibility = {
            raidBoss   = true,   -- 團本首領戰中
            -- 整趟團本副本／地城副本中：2026-12-14 從預設關改成預設開 ⇒ 配 DB_VERSION 4 的遷移（見 Migrate）
            raid       = true,
            arena      = false,
            battleground = false,
            dungeon    = true,
            -- 探究（C_PartyInfo.IsPartyWalkIn，見 Modules/Visibility.lua）。探究的副本類型是
            -- "scenario"，dungeon 管不到它。2026-12-14 新增、預設開，nil-merge 補上即可，不用遷移
            delve      = true,
            combat     = false,
            -- M+：預設開。鑰石中清單摺起來，原位讓給下面那塊計時面板。
            -- ⚠ 從 false 改成 true 是改預設值 ⇒ 配 DB_VERSION 2 的遷移（見 Migrate）
            mythicPlus = true,
            -- 坐載具（有載具快捷列的那種，見 Modules/Visibility.lua）。2026-10-13 新增、預設關，
            -- nil-merge 補成 false 即可，不用遷移
            vehicle    = false,

            -- 「保留事件進度」：摺著的時候場景／UI widget 那一段（地城首領、探究、戶外事件）
            -- 不跟著摺，照暴雪原本的樣子留在原位，只收它下面的模組（Core/Tracker.lua 的部分摺疊）。
            -- 鑰石中而且計時面板開著時照樣整份摺。2026-12-14 新增、預設開，nil-merge 補上即可
            keepScenario = true,
        },

        -- 傳奇鑰石計時面板（Modules/MythicPlus.lua）：鑰石中清單摺起來的位置放它。
        -- 尺寸是照著慣見的 M+ 計時面板抓的，字型與描邊跟著 appearance 走
        mythicPlus = {
            enabled      = true,
            tooltipCount = true,
            -- 文字靠哪一邊："RIGHT"（預設，追蹤器在右側）／"LEFT"（追蹤器擺左側用）
            align        = "RIGHT",
            timerSize    = 34,
            keySize      = 20,
            textSize     = 16,
            objectiveSize = 18,
            barHeight    = 10,
            -- 條的填充色（原本寫死；白色太淡看不清，玩家要求可改）
            timerColor   = { r = 0.592, g = 0.592, b = 0.592 },   -- 979797
            forcesColor  = { r = 0.733, g = 0.620, b = 0.133 },   -- BB9E22
            -- 打開鑰石視窗時自動把背包裡的鑰石放進去。2026-10-21 新增、預設關，
            -- nil-merge 補成 false 即可，不用遷移
            autoSlot     = false,
        },

        automation = {
            -- 預設開。安全網是底下那三個閘：有多個獎勵可選一律留給玩家、
            -- 要花金幣／貨幣／材料的不自動交、同一個 NPC 有多條可接就不亂挑。
            -- 標題列上的兩顆開關預設也顯示，隨時看得到現在是開是關
            autoTurnIn = true,
            autoAccept = true,
            -- 按住 Shift 暫停自動化（跟 Leatrix Plus 的預設方向一致）
            shiftSkip  = true,
            -- 同一個 NPC 有多個可接任務時不要亂挑，讓玩家自己選
            preventMulti = true,
            -- 要花金幣／貨幣才能交的任務不自動交（誤交會直接扣錢）
            skipCostQuests = true,
            -- 自動接任務：要先等一下再接的 NPC，以及共用的等待秒數。
            --
            -- 少數任務（至暗之夜那組週任等）在視窗跳出來的瞬間按接受會被伺服器丟掉，
            -- 客戶端沒有任何訊號可以事先判斷（六種都試過，記在 Modules/AutoQuest.lua）。
            -- 2026-12-04 起改成**認 NPC 不認任務**：名單上的 NPC 給的任務一律先等
            -- acceptWait 秒再接，其餘 NPC 秒接。原本逐條記 questID 的 slowQuests／
            -- dismissedSlow 已拿掉（Normalize 會把舊存檔裡的清掉）——週任的 questID
            -- 會輪替、要蒐集好幾輪，而發任務的 NPC 就那幾個。
            --
            -- ⚠ 秒數全部共用一個值：延遲的成因是伺服器暖機／連線來回，那是玩家連線的
            --   性質，不是某個 NPC 的性質。名單上的 NPC 等過還是沒接到時每次加 0.1 秒
            --   （上限 2 秒）。
            acceptWait = 0.5,

            -- npcID → 備註名稱（字串）或 true（沒有名稱，顯示時再跟遊戲問）
            -- ⚠ 存在帳號層級（TOC 是 SavedVariables 不是 PerCharacter）是刻意的。
            --
            -- 內建名單。MergeDefaults 對 table 是遞迴、對值只補 nil，所以玩家已經有的
            -- 原封不動（含他自己改過的備註）、沒有的才補上 —— 這裡加一行，所有玩家下次
            -- 登入就會收到；玩家手動移除過的由 dismissedNPCs 擋著不會被併回來。
            -- 內建的值一律寫 true、名稱留在註解：名稱由客戶端依語系自己查，
            -- 寫死字串的話非中文玩家會看到中文。依 ID 排序方便比對與去重。
            --   2026-12-04 第一批：256203
            slowNPCs = {
                [256203] = true,   -- 莉雅德倫女士（「至暗之夜」那組週任）
            },

            -- 玩家自己從名單移除過的 npcID。
            --
            -- ⚠ 沒有這張表的話，內建名單會出現「移除了、下次登入又冒出來」——
            --   nil-merge 分不出「玩家沒有過」跟「玩家刪掉了」，兩種都是 nil。
            --   玩家自己再加回來（或編輯成那個 ID）時要把這裡的紀錄清掉。
            dismissedNPCs = {},

            -- 標題列上的開關 chip
            showTurnInToggle = true,
            showAcceptToggle = true,
        },
    }
end
DB.BuildDefaults = BuildDefaults

-- nil-merge：只補缺的鍵，不動玩家已有的值（共用層 Libs/MiliUIDB.lua，行為與原本那份相同）
local MergeDefaults = ns.MiliUIDB.MergeDefaults

------------------------------------------------------------
-- 值域夾制：滑桿範圍改小之後，舊存檔可能帶著超出範圍的值
------------------------------------------------------------
local function Clamp(tbl, key, limits)
    local v = tonumber(tbl[key])
    if not v then
        tbl[key] = BuildDefaults().appearance[key]
        return
    end
    if v < limits[1] then tbl[key] = limits[1] end
    if v > limits[2] then tbl[key] = limits[2] end
end

local function Normalize(db)
    local au = db.automation
    if au then
        -- 逐條任務的延時清單已由 NPC 名單取代，舊存檔裡的直接丟掉
        au.slowQuests, au.dismissedSlow = nil, nil

        -- 玩家移除過的，不要讓 MergeDefaults 又把內建名單併回來。
        -- ⚠ 順序：一定要在 MergeDefaults **之後**跑
        if type(au.slowNPCs) ~= "table" then au.slowNPCs = {} end
        if type(au.dismissedNPCs) ~= "table" then au.dismissedNPCs = {} end
        for npcID in pairs(au.dismissedNPCs) do
            au.slowNPCs[npcID] = nil
        end
        -- 鍵只收正整數、值只收非空字串或 true（手改存檔的防呆）
        for npcID, v in pairs(au.slowNPCs) do
            if type(npcID) ~= "number" or npcID <= 0 or npcID % 1 ~= 0 then
                au.slowNPCs[npcID] = nil
            elseif not (type(v) == "string" and v ~= "") then
                au.slowNPCs[npcID] = true
            end
        end
    end

    local mp = db.mythicPlus
    if mp and mp.align ~= "LEFT" and mp.align ~= "RIGHT" then
        mp.align = "RIGHT"
    end

    local snd = db.sounds
    if snd and not (snd.questComplete == false or (type(snd.questComplete) == "string" and snd.questComplete ~= "")) then
        snd.questComplete = false
    end

    local a = db.appearance
    -- 描邊從開關改成五選一（2026-10-03）：舊存檔是布林，就地換成對應的 flags。
    -- 型別轉換不是改預設值，所以不走版本閘；不認得的值退回預設
    if a.outline == true then
        a.outline = "OUTLINE"
    elseif a.outline == false then
        a.outline = ""
    elseif not ns.Media.OUTLINE_VALID[a.outline] then
        a.outline = BuildDefaults().appearance.outline
    end
    Clamp(a, "headerSize",    DB.LIMITS.headerSize)
    Clamp(a, "titleSize",     DB.LIMITS.titleSize)
    Clamp(a, "objectiveSize", DB.LIMITS.objectiveSize)
    Clamp(a, "bgAlpha",       DB.LIMITS.bgAlpha)
end

------------------------------------------------------------
-- 預設值改動的遷移：版本閘＋值閘。
-- ⚠ 一定要在 MergeDefaults **之前**判版本：merge 之後 schemaVersion 會被補成最新，
--   舊存檔跟新存檔就分不出來了。全新存檔沒有 schemaVersion，直接跳過。
------------------------------------------------------------
local function Migrate(db)
    local from = db.schemaVersion
    if type(from) ~= "number" then return end

    -- v2（2026-09-05）：M+ 自動摺疊從預設關改成預設開 —— 內建計時面板上線後，
    -- 鑰石中要藏清單這件事由自己負責。
    -- 舊玩家如果沒動過這條就跟著新預設走；主動關過的（值是 false 但版本已是 2）不會再碰。
    if from < 2 then
        if type(db.visibility) == "table" then
            db.visibility.mythicPlus = true
        end
    end

    -- v3（2026-10-15）：目標進度上色從預設開改成預設關。1.0.10 上線時 nil-merge 補的 true
    -- 跟玩家自己勾的分不出來，一律跟新預設走；之後主動開的（版本已是 3）不會再碰。
    if from < 3 then
        if type(db.appearance) == "table" then
            db.appearance.progressColor = false
        end
    end

    -- v4（2026-12-14）：「整趟團隊副本」「地城副本中」從預設關改成預設開 —— 同時上線的
    -- 「保留事件進度」讓地城裡摺起來也看得到首領進度，摺清單就不再有代價。
    -- 舊存檔的 false 分不出是 nil-merge 補的還是玩家自己關的，一律跟新預設走（同 v2）；
    -- 之後主動關的（版本已是 4）不會再碰
    if from < 4 then
        if type(db.visibility) == "table" then
            db.visibility.raid = true
            db.visibility.dungeon = true
        end
    end
end

function DB.Init()
    MiliUI_QuestTracker_DB = MiliUI_QuestTracker_DB or {}
    local db = MiliUI_QuestTracker_DB
    Migrate(db)
    MergeDefaults(db, BuildDefaults())
    db.schemaVersion = ns.DB_VERSION
    Normalize(db)
    ns.db = db
    return db
end

------------------------------------------------------------
-- 還原預設值。⚠ 就地清空再重填，不能整個換掉 MiliUI_QuestTracker_DB ——
-- 各模組在 Init 時就抓著 ns.db 的參考了，換表等於它們全部還指著舊的那張。
------------------------------------------------------------
function DB.ResetAll()
    local db = ns.db
    if not db then return end
    wipe(db)
    MergeDefaults(db, BuildDefaults())
    db.schemaVersion = ns.DB_VERSION
    ns.Fire("SettingsChanged")
    ns.Fire("Apply")
end
