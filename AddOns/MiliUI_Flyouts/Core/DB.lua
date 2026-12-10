------------------------------------------------------------
-- 設定資料：預設值、nil-merge、值域夾制
--
-- 存檔只放「玩家的意圖」（DESIGN.md §4）；執行期衍生物（宿主框名、隱藏後的可見清單、
-- 片段裡的狀態）不進存檔，所以登出時不必「還原」任何東西。
--
-- 層次
--   帳號層  dbVersion, profiles, chars, moved, hints, mixes, seen, taught（第一次建立後教過下一步沒）, trace（追蹤模式）,
--           diag, optionsWindow, optionsTab（上次看的設定分頁）
--   chars[角色鍵]  profile, name, laid, last, hosts（每個 flyout 上次掛在哪顆，[FlyKey][第幾個同身分的] = 按鈕名）
--   設定檔  DB.ProfileDefaults() 的形狀（flyouts 與外觀／行為選項）＋ trash（最近移除，新的在前，最多 DB.TRASH_MAX 筆）
--   角色    chars[角色鍵]（Core/Profiles.lua 管）
--
-- ⚠ MergeDefaults 只補 nil：發佈後要改任何預設值，都得配一條遷移，而**寫遷移之前要先問使用者**
--   （.claude/notes/feedback-ask-before-migration.md）。新插件沒有舊資料，現在不寫遷移表。
--
-- 公開函式
--   DB.Init() → db                  PLAYER_LOGIN 時叫一次；設好 ns.db
--   DB.ProfileDefaults() → table    一份全新設定檔的內容（Profiles 建新檔、清空時用）
--   DB.NormalizeProfile(p) → p      值域夾制＋flyout 清洗（壞掉的 flyout 整筆丟掉）
--   DB.LIMITS                       滑桿範圍：設定頁與正規化共用
--   DB.SKINS                        { black = true, class = true, blizzard = true }
--   DB.TRASH_MAX                    「最近移除」每個設定檔留幾筆（決策 R2-1）
--   DB.CleanFly(fly) → fly|nil      一筆 flyout 的清洗（設定檔與最近移除共用）
--   DB.AutoCloseSecs(p) → 秒        自動收起實際生效的秒數（0＝關）：開關 autoCloseOn 與秒數 autoClose 合起來算（決策 I-2）
--   DB.AUTOCLOSE_DEFAULT            秒數的預設（玩家打開開關而秒數是舊存檔的 0 時，寫成這個）
------------------------------------------------------------
local _, ns = ...

ns.DB = {}
local DB = ns.DB

local MergeDefaults = ns.MiliUIDB.MergeDefaults

DB.LIMITS = {
    -- 選單大小。存的是「相對遊戲內建彈出列」的倍率：1＝內建那麼大、1.5＝跟快捷列按鈕一樣大（圖示 30 → 按鈕 45）。
    -- 設定頁顯示成「相對快捷列按鈕」的百分比（1.5 → 100%），範圍 50%–150%；0.025 一格讓兩種基準都落在格點上
    size      = { 0.75, 2.25, 0.025 },
    backAlpha = { 0, 1, 0.05 },
    -- 選單開著、滑鼠不在它身上幾秒就自動收起（決策 G-4）。開關另存 autoCloseOn（決策 I-2）；
    -- 下限維持 0：早先的存檔用 0 代表「關」，夾成 1 會把它變成「開、1 秒」（照舊解讀，不遷移）
    autoClose = { 0, 10, 1 },
}

DB.SKINS = { black = true, class = true, blizzard = true }
DB.TRASH_MAX = 5
local TRASH_WHY = { discard = true, dissolved = true }

local function AccountDefaults()
    return {
        dbVersion = ns.DB_VERSION,
        profiles = {},
        chars = {},
        moved = {},
        hints = true,                       -- 提示底部的灰字操作說明（帳號層，不跟設定檔）
        mixes = { list = {}, next = 1 },    -- 自訂的自動 flyout（帳號層；A4）
        seen = false,                       -- 首次載入的那行聊天說明印過沒
        taught = false,                     -- 第一次建好彈出列時教過「點按鈕、再按數字」沒
        trace = false,                      -- 追蹤模式（/mfly trace）：開著跨重載保留，記錄本身只在記憶體
        optionsWindow = { x = 0, y = 0 },
    }
end

function DB.ProfileDefaults()
    return {
        flyouts = {},
        size = 1.5,   -- 預設跟快捷列按鈕一樣大（設定頁的 100%）
        background = true,
        backAlpha = 1,
        skin = "black",
        hideLacking = false,     -- 手動 flyout 的缺貨物品預設灰掉留著（藏起來會讓人以為東西不見了）
        keepRanks = true,
        twice = false,           -- 開著時再按一次宿主的鍵＝用上次那顆
        showLast = false,        -- 宿主顯示上次用的那顆
        closeOutside = true,     -- 點選單外面就關（只在脫戰有效；決策 D8）
        rangeTint = false,       -- 超出射程時整顆圖示染紅（A3；預設跟暴雪快捷列一樣只染鍵位文字）
        autoBack = true,         -- 丟掉按鈕上的技能後 10 分鐘內放回列上：彈出列自動接回（一次；決策 R2-1）
        autoClose = 5,           -- 自動收起的秒數。既有設定檔沒有這欄：MergeDefaults／NormalizeProfile 補成 5，不寫遷移
        autoCloseOn = true,      -- 自動收起的開關（關掉時秒數留著；決策 I-2）。舊存檔的 autoClose = 0 仍算「關」：見 DB.AutoCloseSecs
        -- spotKeys = nil：沒設＝預設 1 2 3 … - =（Keys.DEFAULT）
    }
end

DB.AUTOCLOSE_DEFAULT = 5

-- 自動收起實際生效的秒數：開關沒關、秒數大於 0 才有效。讀的地方（發佈屬性、設定頁的勾選）一律走這支，
-- 早先存檔裡的 autoClose = 0（當時的「關」）照樣解讀成關，不必改寫存檔
function DB.AutoCloseSecs(p)
    if not p or p.autoCloseOn == false then return 0 end
    local s = tonumber(p.autoClose) or 0
    return s > 0 and s or 0
end

local function Snap(v, lo, hi, step)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if v < lo then v = lo elseif v > hi then v = hi end
    return math.floor(v / step + 0.5) * step
end

-- 宿主的自訂（圖示視窗寫、HostOverlay／Tooltip 讀；DESIGN §4）。存檔壞掉時：型別不對就清掉、長度照視窗的上限截
DB.NAME_MAX = 16
DB.TIP_MAX = 200
DB.TIP_MODES = { name = true, text = true }
DB.HOST_ICONS = { last = true, entry = true, custom = true }

-- 自動 flyout 的代號：內建種類或 mixN（AutoRules 載入在 DB 之後也沒關係：這裡在 Init 時才叫）
function DB.ValidAuto(code)
    local R = ns.AutoRules
    return type(code) == "string" and R ~= nil and (R.IsBuiltin(code) or R.IsMix(code))
end

-- 名稱與提示文字的清洗（引號、| 會被當成跳脫碼或把巨集字串截斷；視窗與存檔共用）
function DB.CleanText(s, max)
    if type(s) ~= "string" then return nil end
    s = s:gsub("[|\"]", ""):gsub("[\r\n]", " ")
    s = s:match("^%s*(.-)%s*$")
    if s == "" then return nil end
    return ns.AutoRules and ns.AutoRules.Utf8Sub(s, max) or s
end

function DB.NormalizeLook(fly)
    fly.name = DB.CleanText(fly.name, DB.NAME_MAX)
    fly.tip = DB.CleanText(fly.tip, DB.TIP_MAX)
    if not DB.TIP_MODES[fly.tipMode] then fly.tipMode = nil end
    if not DB.HOST_ICONS[fly.hostIcon] then fly.hostIcon = nil end
    local icon = fly.icon
    if not ((type(icon) == "number" and icon > 0) or (type(icon) == "string" and icon ~= "")) then fly.icon = nil end
    if fly.showLast ~= nil and type(fly.showLast) ~= "boolean" then fly.showLast = nil end
    if fly.first ~= nil and not ns.Model.Valid(fly.first) then fly.first = nil end
    if fly.first then fly.first = ns.Model.Copy(fly.first) end
    if fly.hostIcon == "entry" and not fly.first then fly.hostIcon = nil end
    if fly.hostIcon == "custom" and not fly.icon then fly.hostIcon = nil end
end

function DB.CleanFly(fly)
    if type(fly) ~= "table" then return nil end
    if fly.auto ~= nil and not DB.ValidAuto(fly.auto) then return nil end
    -- 法術身分校正（決策 H-2）：清洗時順手換回基礎法術；載入當下拿不到法術資料就不動，佈置時再校正一次
    if not ns.Model.Normalize(fly, ns.Actions and ns.Actions.BaseSpell) then return nil end
    DB.NormalizeLook(fly)
    for _, e in ipairs(fly.entries) do
        e.key = e.key and ns.Keys.Normalize(e.key) or nil
    end
    if fly.shape ~= nil and not ns.Shape.Valid(fly.shape) then fly.shape = nil end
    return fly
end

function DB.NormalizeProfile(p)
    local def = DB.ProfileDefaults()
    for key, lim in pairs(DB.LIMITS) do
        p[key] = Snap(p[key], lim[1], lim[2], lim[3]) or def[key]
    end
    if not DB.SKINS[p.skin] then p.skin = def.skin end
    for _, key in ipairs({ "background", "hideLacking", "keepRanks", "twice", "showLast", "closeOutside", "rangeTint", "autoBack", "autoCloseOn" }) do
        if type(p[key]) ~= "boolean" then p[key] = def[key] end
    end

    if type(p.flyouts) ~= "table" then p.flyouts = {} end
    local clean = {}
    for _, fly in ipairs(p.flyouts) do
        fly = DB.CleanFly(fly)
        if fly then clean[#clean + 1] = fly end
    end
    p.flyouts = clean

    -- 最近移除：每筆 { fly, t, why, again? }；壞掉的丟、超過上限的丟（新的在前）
    if p.trash ~= nil then
        local list = {}
        if type(p.trash) == "table" then
            for _, item in ipairs(p.trash) do
                if type(item) == "table" and type(item.t) == "number" and TRASH_WHY[item.why] and #list < DB.TRASH_MAX then
                    local fly = type(item.fly) == "table" and item.fly.auto == nil and DB.CleanFly(item.fly)
                    if fly then
                        list[#list + 1] = { fly = fly, t = item.t, why = item.why, again = item.again == true or nil }
                    end
                end
            end
        end
        p.trash = #list > 0 and list or nil
    end

    if p.spotKeys ~= nil then
        if type(p.spotKeys) ~= "table" then
            p.spotKeys = nil
        else
            local keys, any = {}, false
            for i = 1, ns.Model.MAX do
                local k = ns.Keys.Normalize(p.spotKeys[i])
                keys[i] = k
                if k then any = true end
            end
            p.spotKeys = any and keys or nil
        end
    end
    return p
end

function DB.Init()
    MiliUI_Flyouts_DB = MiliUI_Flyouts_DB or {}
    local db = MiliUI_Flyouts_DB
    MergeDefaults(db, AccountDefaults())

    -- 子表被手改或別的插件寫壞時，nil-merge 補不回來（值不是 nil）
    for _, key in ipairs({ "profiles", "chars", "moved" }) do
        if type(db[key]) ~= "table" then db[key] = {} end
    end
    -- 每角色的執行期記錄（上次的方向與縮放、上次用的、宿主框名）：型別不對的丟掉，就緒前的佈置才不會
    -- 讀到數字當表索引（審查 邏輯 低-6）
    for key, rec in pairs(db.chars) do
        if type(rec) ~= "table" then
            db.chars[key] = nil
        else
            if type(rec.laid) ~= "table" then rec.laid = nil else
                for name, l in pairs(rec.laid) do
                    if type(name) ~= "string" or type(l) ~= "table" or (l.scale ~= nil and type(l.scale) ~= "number")
                        or (l.way ~= nil and type(l.way) ~= "string") then
                        rec.laid[name] = nil
                    end
                end
            end
            if type(rec.last) ~= "table" then rec.last = nil else
                for k, e in pairs(rec.last) do
                    if type(k) ~= "string" or not ns.Model.Valid(e) then rec.last[k] = nil end
                end
            end
            if type(rec.hosts) ~= "table" then rec.hosts = nil else
                for k, list in pairs(rec.hosts) do
                    if type(k) ~= "string" or type(list) ~= "table" then rec.hosts[k] = nil else
                        for i, name in pairs(list) do
                            if type(i) ~= "number" or type(name) ~= "string" then list[i] = nil end
                        end
                    end
                end
            end
        end
    end
    if type(db.mixes) ~= "table" or type(db.mixes.list) ~= "table" then
        db.mixes = { list = {}, next = 1 }
    end
    -- 自訂組合：代號、成分壞掉的整筆丟（Auto 的重整會順手清掉還指著它的 flyout）
    local R, mixes = ns.AutoRules, {}
    for _, m in ipairs(db.mixes.list) do
        if type(m) == "table" and R.IsMix(m.id) and type(m.parts) == "table" and #mixes < R.MAX_MIXES then
            local parts = {}
            for _, part in ipairs(m.parts) do if R.IsPart(part) then parts[#parts + 1] = part end end
            if #parts > 0 then
                m.parts = parts
                m.name = DB.CleanText(m.name, DB.NAME_MAX)
                if not (type(m.icon) == "number" or (type(m.icon) == "string" and m.icon ~= "")) then m.icon = nil end
                mixes[#mixes + 1] = m
            end
        end
    end
    db.mixes.list = mixes
    if type(db.mixes.next) ~= "number" then db.mixes.next = #mixes + 1 end
    for _, key in ipairs({ "hints", "seen", "taught", "trace" }) do
        if type(db[key]) ~= "boolean" then db[key] = key == "hints" end
    end
    db.dbVersion = ns.DB_VERSION
    ns.db = db
    return db
end
