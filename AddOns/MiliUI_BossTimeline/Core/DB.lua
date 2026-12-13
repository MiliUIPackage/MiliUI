------------------------------------------------------------
-- 設定資料：預設值 ＋ nil-merge
--
-- ⚠ MergeDefaults 只補 nil：發佈後要改任何預設值，都得配一條遷移（版本閘＋值閘）。
--   發佈前可以直接改。遷移寫在 DB.Init 裡，一條一個版本閘。
--
-- 版面（長度、時間範圍、圖示大小、文字放哪邊）直式橫式**各存一份**：同一個玩家常常
-- 直式擺在螢幕側邊、橫式擺在角色腳下，兩邊合適的尺寸差很多，共用一組數字等於每次切換
-- 都要重調。樣式（字型、描邊、顏色、邊框）兩邊共用 —— 那是「長相」，跟擺法無關。
------------------------------------------------------------
local _, ns = ...

ns.DB = {}
local DB = ns.DB

local function Color(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1 }
end

local function BuildDefaults()
    return {
        schemaVersion = ns.DB_VERSION,
        optionsWindow = { x = 0, y = 0 },
        -- 小地圖按鈕（Options/Minimap.lua）：show 開關、angle 在小地圖圈上的角度
        minimap = { show = true, angle = 215 },
        -- 設定視窗開著時，畫面上的時間軸也用假資料跑（看得到實際位置與大小、可以直接拖）
        previewOnScreen = true,
        seenIntro = false,           -- 第一次開設定視窗的導覽看過了沒
        showAdvanced = false,        -- 一般分頁的進階設定展開了沒

        display = {
            enabled      = true,     -- 用本插件的畫法
            hideBlizzard = true,     -- 本插件的畫法開著時把暴雪那一條藏起來（只藏畫面，資料與音效照舊）
            orientation  = "vertical",
            x = 320, y = 60,         -- 相對 UIParent CENTER 的偏移
            scale = 1,
            -- 什麼時候顯示：always＝有東西就畫；instance＝只在副本裡（野外首領、世界任務不畫）
            visibility = "always",
            oocAlpha   = 1,          -- 戰鬥外的透明度（戰鬥中一律 1）
            -- 誰放上去的才畫：暴雪的首領技能／自己的自訂時間軸／其他插件（全域，不分場景）
            -- ⚠ 2026-12-04 曾短暫有 dbm／bigwigs／exboss／mrt 四個鍵（全域勾選），之後又有過 external[場景][來源] 的勾選表；
            --   舊存檔殘留的都不讀、不遷移
            sources = { blizzard = true, mine = true, other = true },
            -- 外部來源（Timeline/Sources.lua）：每個場景可以多選，DBM／BigWigs／EXBoss 自己的計時或 MRT 統計的預測
            --   sourceOn[格][來源]   勾了沒＝願意用，對應插件有安裝才生效（MRT 是預測，預設不勾；trash 沒有 mrt）
            --   sourceOrder[格]      玩家排的順序（不含 MRT，它永遠最後）：同一個技能合併時採用前面那個的時間。
            --                        讀的時候一律過 Sources.Order（缺項、重複、認不得的都會整理掉）
            --   raid     團隊副本，以及五人副本以外的所有地方（野外、探究、事件）
            --   dungeon  五人副本的首領
            --   trash    五人副本的小怪計時
            -- ⚠ v2 以前是 sourcePick[格] ＝ auto／none／單一來源（一格一個下拉），見 MigrateV3
            sourceOn = {
                raid    = { bigwigs = true, dbm = true, exboss = true, mrt = false },
                dungeon = { bigwigs = true, dbm = true, exboss = true, mrt = false },
                trash   = { bigwigs = true, dbm = true, exboss = true },
            },
            sourceOrder = {
                raid    = { "bigwigs", "dbm", "exboss" },
                dungeon = { "exboss", "bigwigs", "dbm" },
                trash   = { "exboss", "dbm", "bigwigs" },
            },
            -- 藏 DBM／BigWigs 原本的計時條（一個開關管兩家）：時間軸啟用、那個插件有裝、
            -- 而且目前場景至少有一格用到外部來源（不必是它自己）才藏，見 Sources.HideWanted
            -- ⚠ 2026-12-05 以前是 hideNative = { dbm, bigwigs }：舊存檔殘留的不讀、不遷移
            hideNativeBars = true,
            -- 外部來源的列改顯示遊戲的法術名稱（有明文法術 ID 且查得到才換；計數接在後面「法術名 (N)」）
            originalNames = false,

            -- 版面：直式／橫式／計時條各一份（見檔頭）
            --   length    軸長（px）
            --   window    軸的另一端代表幾秒後；更遠的事件先不畫，進範圍才滑進來
            --   flip      false＝「現在」在下面（直式）／左邊（橫式），事件往那邊走
            --   textSide  "after"＝名稱在圖示右邊（直式）／下面（橫式）；"before" 反過來
            vertical = {
                length = 320, window = 30, iconSize = 30, spacing = 2,
                flip = false, textSide = "after", showName = true,
            },
            horizontal = {
                length = 420, window = 30, iconSize = 30, spacing = 2,
                flip = false, textSide = "after", showName = false,
            },

            -- 計時條：長度＝條寬、圖示大小＝條高、flip＝由下往上排（最快到的在最下面）、
            -- textSide 不用（名稱在條裡面）
            bars = {
                length = 220, window = 30, iconSize = 22, spacing = 2,
                flip = false, textSide = "after", showName = true,
            },
            bar = {
                texture = "default",
                color   = Color(0.25, 0.55, 0.9, 1),
                bgColor = Color(0, 0, 0, 0.5),
            },

            icon = {
                border        = true,               -- 方框：1px 硬邊
                borderColor   = Color(0, 0, 0, 1),
                useEventColor = false,              -- 邊框改用暴雪給這個技能的顏色（DBM 之類設過的也算）
                zoom          = true,               -- 裁掉圖示原本的圓角外框
                indicators    = true,               -- 坦克／治療／致命之類的小圖示
            },
            name = {
                font = "default", size = 12, outline = "OUTLINE", shadow = false,
                color = Color(1, 1, 1, 1),
                showOwner = false,                  -- 非暴雪的條在名稱前標出是哪個插件加的（預設關）
            },
            countdown = {
                show = true,
                font = "default", size = 13, outline = "OUTLINE",
                color = Color(1, 1, 1, 1),
                decimals = true,                    -- 剩 3 秒以內顯示到小數一位
            },
            highlight = {
                time  = 5,                          -- 剩幾秒內算「快到了」
                color = Color(1, 0.25, 0.25, 1),    -- 快到時的邊框色
                countdownColor = Color(1, 0.82, 0, 1),
            },
            track = {
                show = true, thickness = 2, color = Color(1, 1, 1, 0.25),
                ticks = true,                       -- 每 5 秒一格刻度，10 的倍數標數字
                background = false, bgColor = Color(0, 0, 0, 0.35),
            },
        },

        -- 自訂時間軸：[encounterID] = 首領（結構見 Plans/Plans.lua 檔頭）
        --   name       首領名稱（顯示用）
        --   journal    冒險指南首領 ID（頭像用，選填）
        --   display    模型 displayInfo（選填，找到一次就存）
        --   instance   冒險指南副本 ID（側欄分組用，選填）
        --   profiles = { [profileID] = { id, name, difficulties, active, entries, mrtVariant, source, author, createdAt, updatedAt } }
        -- entries 每一條：{ t, lead, spell, icon, text, sound, soundWhen, tts, warn, warnDur, noTimeline, roles, class, anchor, enabled }
        --   （全部欄位的意思見 Plans/Plans.lua 的 SaveEntry）
        --   t     開戰後第幾秒「發生」（不是出現在時間軸的時間）
        --   lead  提前幾秒放上時間軸（＝這一條在時間軸上倒數多久）
        --   icon  fileID（數字）；spell 有填就用法術圖示、text 空白就用法術名稱
        -- ⚠ v1 是 plans[encounterID]（一隻首領一份），DB.Init 遷移成這個結構
        bosses = {},

        -- 上一次打這隻首領時，時間軸上出現過什麼（給編輯器當唯讀參考）
        -- [encounterID] = { name, difficulty, events = { { t, d, src, owner, text } } }
        --   暴雪的事件名稱與圖示在戰鬥中是秘密值，存不下來 —— 只記得「第幾秒有一個暴雪事件」
        recorded = {},

        -- 首領技能各自的設定（Plans/Abilities.lua）：
        -- [encounterEventID] = { color, highlight, soundHighlight, soundCast, hide, spell }
        abilities = {},

        -- 語音播報（Scheduler.Speak；提示的朗讀與首領技能的語音都走這一組）
        --   voice   C_VoiceChat.GetTtsVoices() 的 voiceID；nil／""＝遊戲預設
        --           （C_TTSSettings.GetVoiceOptionID(Enum.TtsVoiceType.Standard)）。
        --           設定頁的下拉把「遊戲預設」存成 nil；"" 是保險（下拉的值原樣存進來時）
        --   rate    語速 -10～10（0＝正常）
        --   volume  音量 0～100
        -- 全域一組而不是每條提示各設：語音是「聽得習慣」的東西，一場裡換來換去反而聽不出是誰在講
        tts = { voice = nil, rate = 0, volume = 100 },

        -- 自訂首領警告（Timeline/Warnings.lua）：提示設了警告等級（entry.warn）才會用
        --   enabled        總開關；關掉時有等級的提示也不顯示警告（音效、朗讀照舊）
        --   blizzardSound  顯示時連暴雪該嚴重度的警告音一起播（那條提示自己選了音效就不播，免得疊兩聲）
        warnings = { enabled = true, blizzardSound = true },

        -- 戰鬥中認首領技能（Timeline/Identify.lua）：DBM 的回呼、MRT 對時間
        identify = { dbm = true, mrt = true },
        -- 首領技能分頁手動加過的首領：[encounterID] = 名稱
        abilityBosses = {},

        -- 自訂時間軸分頁：要不要列出參考列（MRT 的整場時間軸、上一場的紀錄）、側欄展開沒、上次看到哪
        --   instance  側欄目前的副本（冒險指南副本 ID，或 "other"＝其他首領）
        --   boss／difficulty／profile  上次看的首領戰 ID／難度分頁／設定檔 ID（都可能是 nil）
        planView = { mrt = true, recorded = true, mode = "timeline", sidebar = true, section = "abilities" },

        -- 最近一場首領戰（手動輸入首領戰 ID 時帶入用）
        lastEncounter = nil,

        -- 上次寫進檔案的時間（time()；PLAYER_LOGOUT 時記，DB.MarkSaved）。不是設定，只給 /mbt check 的存檔診斷看
        savedAt = nil,
    }
end
DB.BuildDefaults = BuildDefaults

-- nil-merge：只補缺的鍵，不動玩家已有的值（共用層 Libs/MiliUIDB.lua，行為與原本那份相同）
local MergeDefaults = ns.MiliUIDB.MergeDefaults

function DB.Init()
    -- 存檔診斷（/mbt check）：這次登入有沒有從檔案讀回存檔、上次是什麼時候寫的。
    -- 玩家回報「每次重載設定都重置」時分得出兩種情況：檔案沒讀到（寫不進去或讀不回來，多半是環境）
    -- 還是讀到了卻被改掉（插件的問題）。要在下面補空表之前看
    local fromDisk = type(MiliUI_BossTimeline_DB) == "table"
    ns.saveCheck = {
        fromDisk = fromDisk,
        savedAt  = fromDisk and tonumber(MiliUI_BossTimeline_DB.savedAt) or nil,
    }
    if not fromDisk then
        MiliUI_BossTimeline_DB = {}
    end
    local db = MiliUI_BossTimeline_DB
    MergeDefaults(db, BuildDefaults())
    -- 遷移要在 MergeDefaults 之後：新存檔的 schemaVersion 由預設值補成目前版本，不會誤跑；
    -- 舊存檔的 schemaVersion 是舊值（MergeDefaults 只補 nil）
    local from = db.schemaVersion or 1
    if from < 2 then DB.MigrateV2(db) end
    if from < 3 then DB.MigrateV3(db) end
    db.schemaVersion = ns.DB_VERSION
    ns.db = db
    return db
end

------------------------------------------------------------
-- v1 → v2：plans[encounterID]（一隻首領一份時間軸，難度是它的欄位）→ bosses[encounterID].profiles
--
-- 每隻舊首領變成一份「我的設定」：生效狀態照舊（enabled）、難度照舊（0＝全部 → nil）。
-- 舊表搬到 db.plansV1Backup 留一版當保險（下個版本可刪），db.plans 清掉。
-- 冪等：已經有 plansV1Backup（遷移過）或沒有 plans 就什麼都不做；同一隻首領已經有
-- 「從 v1 搬來」的設定檔也跳過，不會重複。
------------------------------------------------------------
function DB.MigrateV2(db)
    local old = db.plans
    if type(old) ~= "table" then
        db.plans = nil
        return
    end
    db.bosses = type(db.bosses) == "table" and db.bosses or {}
    local now = time()
    -- profileID 要全域唯一：同一秒建好幾份，只靠亂數可能撞
    local used = {}
    for _, boss in pairs(db.bosses) do
        for pid in pairs(type(boss) == "table" and boss.profiles or {}) do used[pid] = true end
    end
    for encID, plan in pairs(old) do
        if type(encID) == "number" and type(plan) == "table" then
            local boss = db.bosses[encID]
            if not boss then
                boss = { name = plan.name, journal = plan.journal, display = plan.display, profiles = {} }
                db.bosses[encID] = boss
            end
            boss.profiles = boss.profiles or {}
            local done = false
            for _, p in pairs(boss.profiles) do
                if p.migratedV1 then done = true end
            end
            if not done then
                local id
                repeat
                    id = "p" .. now .. "_" .. math.random(1000, 9999)
                until not used[id]
                used[id] = true
                local diff = tonumber(plan.difficulty) or 0
                boss.profiles[id] = {
                    id           = id,
                    name         = ns.L["My plan"],
                    difficulties = diff ~= 0 and { [diff] = true } or nil,
                    active       = plan.enabled ~= false,
                    entries      = type(plan.entries) == "table" and CopyTable(plan.entries) or {},
                    mrtVariant   = plan.mrtVariant,
                    source       = "local",
                    createdAt    = now,
                    updatedAt    = now,
                    migratedV1   = true,
                }
            end
        end
    end
    -- 保險：下個版本可刪（連同這一行）。條目是複本，之後改設定檔不會動到備份
    db.plansV1Backup = db.plansV1Backup or old
    db.plans = nil
end

------------------------------------------------------------
-- v2 → v3：外部來源從一格一個下拉（display.sourcePick[格]）改成每格多選＋順序（sourceOn／sourceOrder）
--
-- 跑在 MergeDefaults 之後，sourceOn 已經是預設值（三個即時來源全勾、MRT 不勾）：
--   auto（或認不得的）  維持預設＝全勾（跟以前「挑第一個有安裝的」比，多裝的那幾家現在會一起顯示並合併）
--   none               全部不勾
--   指定某一個          只勾它（以前「沒安裝就往下退」的行為不留：玩家明確只選了它）
-- 順序不動（預設就是以前自動時的順序）。冪等：sourcePick 搬完就清掉，沒有就什麼都不做。
------------------------------------------------------------
function DB.MigrateV3(db)
    local d = db.display
    if type(d) ~= "table" then return end
    local old = d.sourcePick
    d.sourcePick = nil
    if type(old) ~= "table" or type(d.sourceOn) ~= "table" then return end
    for cell, on in pairs(d.sourceOn) do
        local v = old[cell]
        if type(on) == "table" and (v == "none" or (type(v) == "string" and on[v] ~= nil)) then
            for src in pairs(on) do on[src] = (src == v) end
        end
    end
end

-- 登出與 /reload 時（PLAYER_LOGOUT，存檔寫進檔案之前）記下時間，下次登入 /mbt check 印得出「上次寫入」。
-- 寫全域那張而不是 ns.db：/mbt reset 換了一張新表再重載，要記在真正會寫進檔案的那張上
function DB.MarkSaved()
    if type(MiliUI_BossTimeline_DB) == "table" then
        MiliUI_BossTimeline_DB.savedAt = time()
    end
end

-- 目前方向的版面那一份
function DB.Layout()
    local d = ns.db.display
    return d[d.orientation] or d.vertical
end

-- 只還原外觀，位置、自訂時間軸、紀錄都留著
function DB.ResetStyle()
    if not ns.db then return end
    local keep = ns.db.display
    local fresh = CopyTable(BuildDefaults().display)
    fresh.x, fresh.y = keep.x, keep.y
    fresh.orientation = keep.orientation
    ns.db.display = fresh
    -- 整張 display 換掉了（外部來源的選擇、藏原條也回到預設）：轉接器與藏原條跟著重新判斷
    if ns.Sources then ns.Sources.Refresh() end
end

function DB.ResetAll()
    MiliUI_BossTimeline_DB = {}
    ReloadUI()
end
