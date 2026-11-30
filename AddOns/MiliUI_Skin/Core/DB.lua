------------------------------------------------------------
-- 設定資料：預設值、nil-merge
--
-- 這包的設定只有兩層：總開關 ＋ 每個視窗一個開關。
--
-- ⚠ **設定變更一律需要 /reload 才生效，沒有「還原」路徑。** 這是刻意的：
--   要還原就得記住每個暴雪區域原本的 alpha／顏色／材質，而那份紀錄一旦跟暴雪
--   改版對不上，還原出來的會是「既不是原樣也不是皮」的第三種狀態。少一條還原
--   路徑，就少一整類只在特定順序下才重現的 bug。
--
-- ⚠ MergeDefaults 只補 nil：發佈後要改任何預設值，都得配一條遷移（版本閘＋值閘）。
--   PoC 階段還沒有發佈過，所以這裡還沒有遷移段。
------------------------------------------------------------
local _, ns = ...

ns.DB = {}
local DB = ns.DB

ns.DB_VERSION = 1

local function BuildDefaults()
    return {
        schemaVersion = ns.DB_VERSION,
        optionsWindow = { x = 0, y = 0 },
        -- 總開關。關掉之後 /reload 就一份配方都不套。
        enabled = true,
        -- 任務／對話走暴雪內建的「任務文字對比」深色檔（CVar `questTextContrast = 4`）。
        -- 實作在 `Skins/Quest.lua` 的事件框，**不是**某一份配方的 apply ——
        -- 它跟「任務視窗有沒有上皮」是兩件事，而且關掉時要有人把 CVar 還原。
        questDarkText = true,
        -- 記住玩家原本的 `questTextContrast`。`false` ＝ 還沒記過（只記第一次）。
        questContrastSaved = false,
        -- 背景走「直接建在暴雪框上的貼圖」那條路（第六輪）。
        -- ⚠ 這是一個**安全閥**，不是玩家設定，所以不放進設定視窗：
        --   萬一某個視窗的底跑掉、或是位置不對，把它設成 false 再 /reload，
        --   所有面板／內嵌框／進度條的底就整批退回第五輪的子框 overlay。
        regionBackdrop = true,
        -- 一次性重錨版面根框（Engine.ShiftRoot）。false ＝ 整批關掉，回到暴雪原本的位置
        relayout = true,
        -- 每個視窗一個開關。key 與 Engine.Register 的 key 一致。
        windows = {
            gossip      = true,
            character   = true,
            achievement = true,
            quest       = true,
            mail        = true,
            friends     = true,
            -- 收藏視窗有四份配方（外框＋坐騎／玩具箱＋傳家寶／寵物／外觀），
            -- 共用這一個 key —— 玩家看到的是一個視窗
            collections = true,
            -- 地城與團隊：外框／地城搜尋／團隊搜尋／預組隊伍／玩家對玩家／傳奇鑰石
            -- 全部共用這一個 key（後三塊住在隨需載入的暴雪插件裡，走 Register 的 parts）
            pve         = true,
            merchant    = true,
            -- 拍賣場與專業：兩個視窗都貼著「需要硬體事件」的動作（出價／直購／
            -- 建立拍賣／製作／接單／套用專精變更），所以各自獨立一個開關 ——
            -- 玩家一遇到「按了沒反應」就該先關掉對應的那一項。
            auctionhouse = true,
            professions  = true,
            dressup     = true,
            itemupgrade = true,
            addonlist   = true,
            -- 冒險指南（隨需載入 Blizzard_EncounterJournal）
            encounterjournal = true,
            -- 宏偉寶庫（隨需載入 Blizzard_WeeklyRewards）。選取／領取獎勵在
            -- 受保護、吃硬體事件的路徑上 ⇒ 跟下面那兩個特許視窗同一條，
            -- 各自獨立一個開關，出事先關這個。
            weeklyrewards = true,
            -- 第十一輪：天賦與法術書（原本 C 級，只換框、零腳本按鈕，見
            -- Skins/PlayerSpells.lua 檔頭）＋ 探究／世界副本的難度選擇視窗。
            -- 兩個都貼著受限的動作（提交天賦、切換專精、傳送進副本）⇒ 各自獨立一個開關。
            playerspells = true,
            delvespicker = true,
            -- 第十二輪（2026-09-23）：做法照成熟同類實作的範圍、樣式套這包的；
            -- 會送出受保護／受限請求的按鈕全部零腳本。各自一個開關，出事先關對應那一項。
            communities = true,
            calendar = true,
            macro = true,
            trainer = true,
            trade = true,
            inspect = true,
            socketing = true,
            iteminteraction = true,
            loot = true,
            delvescompanion = true,
            transmog = true,
            customerorders = true,
            playerchoice = true,
            -- 第十三輪：做法照成熟同類實作；就位確認是唯一開越界白名單的一份（Skins/ReadyCheck.lua 檔頭）
            worldmap = true,
            settings = true,
            lootroll = true,
            loothistory = true,
            loottoast = true,
            bntoast = true,
            menu = true,
            readycheck = true,
            -- 第五輪的兩個特許視窗（只做純視覺、零 hook 進點擊路徑）。
            -- 預設開，但它們是整包唯一「按鈕通往受保護動作」的兩個視窗 ——
            -- 玩家一遇到「按了沒反應」就該先關掉這兩項，所以各自獨立一個開關。
            popup       = true,
            gamemenu    = true,
        },
        -- 「伴隨元件」—— 套組內建、固定掛在暴雪視窗上的**別家**插件的元件
        -- （STYLE.md ③）。實作一支一個檔，住在 `ThirdParty/`。
        --
        -- ⚠ key 與 `Engine.AddCompanion` 的 `addonKey`（以及
        --   `Engine.AddCompanionTabs` 的第三個參數）一致。
        -- ⚠ 這幾個開關跟視窗開關是「而且」的關係：host 視窗關掉、或這裡關掉，
        --   都不跑。預設全開 —— 玩家沒裝那支插件的時候本來就是靜默跳過，
        --   開著不會有任何代價。
        thirdparty = {
            postal              = true,
            auctionator         = true,
            premadegroupsfilter = true,
            raiderio            = true,
            mapster             = true,
            appearancetooltip   = true,
        },
        -- 永恆版背包列的正式服樣式（Bars/BagsBar.lua）：圓形背包鈕＋收納箭頭。
        -- 編輯模式點「背包」的設定視窗裡勾選；collapsed 是收納箭頭目前的狀態；
        -- collapseAll＝收納時連箭袋／彈藥包、材料包、鑰匙圈一起收（預設只收一般背包）。
        bagsBar = {
            retailStyle = true,
            collapsed   = false,
            collapseAll = false,
        },
        -- ⚠ `extras`（角色面板的自建功能：屬性清單的排序／收合／隱藏／配色、稱號搜尋、畫面顯示屬性）
        --   2026-10-15 整組搬到 MiliUI_QoL（`MiliUI_QoL_DB.charSheet`）。這裡**不再補預設值**，
        --   但舊存檔裡的 `db.extras` 留著不刪——QoL 第一次載入時從這張表搬走（它只讀不寫）。
        --   MergeDefaults 不碰它認不得的 key，所以什麼都不用做。
    }
end
DB.BuildDefaults = BuildDefaults

-- nil-merge：只補缺的鍵，不動玩家已有的值（共用層 Libs/MiliUIDB.lua，行為與原本那份相同）
local MergeDefaults = ns.MiliUIDB.MergeDefaults

------------------------------------------------------------
-- 啟動
--
-- SavedVariables 的名字登記在 .claude/scripts/check_lua.py 的 ALLOWED_GLOBAL_WRITES。
------------------------------------------------------------
function DB.Init()
    if type(MiliUI_Skin_DB) ~= "table" then
        MiliUI_Skin_DB = {}
    end
    local db = MiliUI_Skin_DB

    -- （`db.extras` 的 hud rev 1／rev 2 與 statsShowRating 遷移段 2026-10-15 隨自建功能搬去
    --   MiliUI_QoL：它搬那張表時自己補跑。這裡對 `db.extras` 一個字都不碰。）
    MergeDefaults(db, BuildDefaults())
    db.schemaVersion = ns.DB_VERSION
    ns.db = db
    return db
end

------------------------------------------------------------
-- 永恆版（WoW Forever）的視窗狀態：[key] = "disabled" | "absent"
--
-- `Engine.Register` 在永恆登記配方時照配方的 `forever` 欄位填進來；**正式服永遠是空表**
-- （填表的那一行在 `ns.IS_FOREVER` 後面）。
--   "disabled"  目標面板被 Camelot 版整檔取代、retail 的子區塊路徑不能信 ⇒ `IsWindowEnabled`
--               回 false，之後走的是跟「玩家在設定裡關掉」完全同一條路；設定頁那一列變暗、點不動
--   "absent"    目標插件在永恆不載入（或載入但視窗永遠不開）⇒ 這裡不管（不載入的，引擎等不到
--               ADDON_LOADED 自己停在 waiting-addon；載入了就照常對同一套框套皮），只給設定頁把那一列藏起來
------------------------------------------------------------
DB.forever = {}

------------------------------------------------------------
-- 這個視窗現在該不該套？（總開關 ＋ 個別開關）
-- 沒有 ns.db 表示還沒到 PLAYER_LOGIN，一律當成「還不能套」。
------------------------------------------------------------
function DB.IsWindowEnabled(key)
    local db = ns.db
    if not db or not db.enabled then return false end
    if DB.forever[key] == "disabled" then return false end
    return db.windows[key] ~= false
end

------------------------------------------------------------
-- 這支第三方插件的伴隨元件現在該不該套？（總開關 ＋ 它自己的開關）
--
-- ⚠ `db.thirdparty` 不存在時當成「開」：`MergeDefaults` 只補 nil，這張表是後來
--   才加的，理論上一定補得到；真的沒有也不該讓整批伴隨元件靜靜地消失。
--   總開關那一關仍然照走。
------------------------------------------------------------
function DB.IsThirdPartyEnabled(key)
    local db = ns.db
    if not db or not db.enabled then return false end
    local t = db.thirdparty
    if not t then return true end
    return t[key] ~= false
end
