------------------------------------------------------------
-- 設定資料：預設值、nil-merge、值域夾制
--
-- 存檔只放「玩家的意圖」（DESIGN.md §4）；執行期衍生物（宿主框名、隱藏後的可見清單、
-- 片段裡的狀態）不進存檔，所以登出時不必「還原」任何東西。
--
-- 層次
--   帳號層  dbVersion, profiles, chars, moved, hints, mixes, seen, optionsWindow
--   設定檔  DB.ProfileDefaults() 的形狀（flyouts 與外觀／行為選項）
--   角色    chars[角色鍵] = { profile, name, laid, last }（Core/Profiles.lua 管）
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
------------------------------------------------------------
local _, ns = ...

ns.DB = {}
local DB = ns.DB

local MergeDefaults = ns.MiliUIDB.MergeDefaults

DB.LIMITS = {
    size      = { 0.5, 2, 0.05 },   -- 選單大小 50%–200%，5% 一格
    backAlpha = { 0, 1, 0.05 },
}

DB.SKINS = { black = true, class = true, blizzard = true }

local function AccountDefaults()
    return {
        dbVersion = ns.DB_VERSION,
        profiles = {},
        chars = {},
        moved = {},
        hints = true,                       -- 提示底部的灰字操作說明（帳號層，不跟設定檔）
        mixes = { list = {}, next = 1 },    -- 自訂的自動 flyout（帳號層；A4）
        seen = false,                       -- 首次載入的那行聊天說明印過沒
        optionsWindow = { x = 0, y = 0 },
    }
end

function DB.ProfileDefaults()
    return {
        flyouts = {},
        size = 1,
        background = true,
        backAlpha = 1,
        skin = "black",
        hideLacking = false,     -- 手動 flyout 的缺貨物品預設灰掉留著（藏起來會讓人以為東西不見了）
        keepRanks = true,
        twice = false,           -- 開著時再按一次宿主的鍵＝用上次那顆
        showLast = false,        -- 宿主顯示上次用的那顆
        closeOutside = true,     -- 點選單外面就關（只在脫戰有效；決策 D8）
        rangeTint = false,       -- 超出射程時整顆圖示染紅（A3；預設跟暴雪快捷列一樣只染鍵位文字）
        -- spotKeys = nil：沒設＝預設 1 2 3 … - =（Keys.DEFAULT）
    }
end

local function Snap(v, lo, hi, step)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if v < lo then v = lo elseif v > hi then v = hi end
    return math.floor(v / step + 0.5) * step
end

function DB.NormalizeProfile(p)
    local def = DB.ProfileDefaults()
    for key, lim in pairs(DB.LIMITS) do
        p[key] = Snap(p[key], lim[1], lim[2], lim[3]) or def[key]
    end
    if not DB.SKINS[p.skin] then p.skin = def.skin end
    for _, key in ipairs({ "background", "hideLacking", "keepRanks", "twice", "showLast", "closeOutside", "rangeTint" }) do
        if type(p[key]) ~= "boolean" then p[key] = def[key] end
    end

    if type(p.flyouts) ~= "table" then p.flyouts = {} end
    local clean = {}
    for _, fly in ipairs(p.flyouts) do
        if ns.Model.Normalize(fly) then
            for _, e in ipairs(fly.entries) do
                e.key = e.key and ns.Keys.Normalize(e.key) or nil
            end
            if fly.shape ~= nil and not ns.Shape.Valid(fly.shape) then fly.shape = nil end
            clean[#clean + 1] = fly
        end
    end
    p.flyouts = clean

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
    if type(db.mixes) ~= "table" or type(db.mixes.list) ~= "table" then
        db.mixes = { list = {}, next = 1 }
    end
    db.dbVersion = ns.DB_VERSION
    ns.db = db
    return db
end
