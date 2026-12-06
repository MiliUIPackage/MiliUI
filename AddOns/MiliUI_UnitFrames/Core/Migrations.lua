------------------------------------------------------------
-- 設定檔遷移（2026-12-07 從 Core/DB.lua 拆出來）
--
-- 這支檔的職責：把舊版本的存檔補到目前的 ns.DB_VERSION。
--   PROFILE_MIGRATIONS  設定檔層的每一步（[版本號] ＝ function(profile)）
--   DB.MigrateProfile   一份設定檔從某個版本補到現在（登入與匯入字串共用）
--   DB.Migrate          帳號層＋每一份設定檔（DB.Init 的版本閘叫的）
-- 預設值、MergeDefaults、設定檔的建立與切換留在 Core/DB.lua；這裡要用到的幾樣從 DB 上的內部入口拿
-- （DB.SatedBlacklist、DB.ANCHOR_PAIRS、DB.BuildDefaults、DB.ComputeAnchor…）。
-- TOC 排在 DB.lua 的下一行：載入時只建表，遷移在 DB.Init（PLAYER_LOGIN）與匯入時才跑，那時 Styles 等都載好了。
--
-- 加一步遷移時要做的事：
--   1. 在 PROFILE_MIGRATIONS 加 [新版本號]，Core/Init.lua 的 ns.DB_VERSION 一起 bump（版本號用過就不能回收，見 v13 的註解）
--   2. 值閘：只動「還等於舊預設」的欄位；結構轉換才不套（照下面各步的寫法，在註解寫清楚是哪一種）
--   3. 每一步要冪等、對殘缺的存檔（缺表、型別不對）不拋錯
--   4. **不要在遷移裡呼叫現行的樣式函式**（Styles.Build／Styles.Base…）拿數字：樣式日後改數字，舊遷移對舊存檔
--      算出來的結果就跟著變。要用樣式給的值就離線量好、凍成常數表（見 v34 的 V34_NEW、v42 的 PARTY_DEBUFFS_V42）。
--      同理，**「改成新預設」的那個新值寫成這一步自己的常數**，不要讀 Core/DB.lua 現行的預設常數或補欄位函式
--      （見 V13_ICON_LEVEL、V9_BOSS_STATUS、V30_SIDES／V30_PET_ANCHOR）：那些日後改了，這一步寫進舊存檔的值不該跟著變。
--      例外是「缺的欄位拿現在的預設值補進來算」（v23／v26／v29 的 DB.BuildDefaults）：MergeDefaults 接著補的
--      就是現在的預設值，照它算才對得上畫面，那幾處是故意讀現行值的。
--      v22 靠 Tags.GetBuckets 分類文字：解析器不複製進來，由 Tests/Tags_test.lua 釘住每個 tag 的桶
--      套過樣式的單位，樣式自己改數字由 Core/Styles/Rebase.lua 自動跟，不必寫遷移
--   5. 跑 Tests/Migration_test.lua（.claude/scripts/run_tests.sh／check-all.sh 會一起跑）：
--      版本號對得上、每一步在殘缺存檔上不拋錯、不動現在的預設值、舊版本預設存檔補得到現在
--
-- 遷移
--
-- 分兩層：
--   帳號層  改的是 SV 的結構本身（例如 v2 的「單一設定 → 具名設定檔」），
--           只能在 DB.Migrate 裡做一次
--   設定檔層 改的是「一份設定檔的內容」，寫進 PROFILE_MIGRATIONS
--
-- 拆開的理由：**匯入字串**帶著自己的 schemaVersion，可能比目前舊。那一份要補遷移，
-- 但不能把帳號層的 schemaVersion 降下去——那會讓遷移在**所有**設定檔上重跑一次，
-- 而 v4 那步會把別人刻意選的「觀察者」圖示改成「放大鏡」。別份設定檔不該被一次匯入影響。
-- 見 Options/Tab_Share.lua 的 Share.Import。
--
-- 通則不變：只動「還是舊預設值」的欄位（值閘），使用者調過的不碰。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local DB = ns.DB
local MiliUIDB = ns.MiliUIDB
-- Core/DB.lua 的內部入口（預設值那邊也在用，所以實作留在 DB.lua）
-- 以下四張是遷移當時寫進存檔的值，2026-12-07 從 Core/DB.lua 的現行常數凍結下來（那邊日後改，這裡不跟）：
local V13_ICON_LEVEL = 21           -- v13：小圖示提到的層級（當時的 ICON_LEVEL）
-- v9：首領框補的那條狀態文字，除了 pattern（走語系）以外的欄位＝當時 textDef 補完的結果。每次回一張新表
local function V9_BOSS_STATUS(pattern)
    return { pattern = pattern, x = 36, y = 0, w = 184, h = 14, size = 13,
             justifyH = "CENTER", justifyV = "MIDDLE", level = 10,
             enabled = true, flags = "OUTLINE", color = { r = 1, g = 1, b = 1, a = 1 } }
end
-- v30：四側 → 兩個點（當時的 DB.LEGACY_SIDES）、寵物框換上的新貼法（當時的 DB.PET_ANCHOR）
local V30_SIDES = {
    RIGHT  = { "TOPLEFT",    "TOPRIGHT" },
    LEFT   = { "TOPRIGHT",   "TOPLEFT" },
    TOP    = { "BOTTOMLEFT", "TOPLEFT" },
    BOTTOM = { "TOPLEFT",    "BOTTOMLEFT" },
}
local V30_PET_ANCHOR = { on = true, to = "player", point = "RIGHT", relPoint = "LEFT", x = -10, y = 0 }
local satedBlacklist = DB.SatedBlacklist
local ANCHOR_PAIRS = DB.ANCHOR_PAIRS

-- 舊設定檔補 frame.anchor（v23、v29 共用）：照玩家**現在**兩個框的位置換算出等價的貼法，
-- 畫面位置不變。已經有 anchor 表的不動；缺單位／缺欄位拿預設值補進來算（MergeDefaults 接著補的就是那些值）
local function MigrateAnchors(profile, hostOf)
    local units = profile.units
    if type(units) ~= "table" then return end
    local d = DB.BuildDefaults()
    local function View(key)
        local f = type(units[key]) == "table" and units[key].frame
        local df = d.units[key] and d.units[key].frame
        if type(df) ~= "table" then return nil end
        if type(f) ~= "table" then return df end
        local v = {}
        for _, k in ipairs({ "x", "y", "w", "h", "scale", "growth", "spacing", "hSpacing", "point", "relPoint" }) do
            if f[k] ~= nil then v[k] = f[k] else v[k] = df[k] end
        end
        return v
    end
    local gscale = type(profile.global) == "table" and profile.global.scale or d.global.scale
    for _, pair in ipairs(ANCHOR_PAIRS) do
        if hostOf[pair[1]] == pair[2] then
            local udb = units[pair[1]]
            local f = type(udb) == "table" and udb.frame
            if type(f) == "table" and f.anchor == nil then
                f.anchor = DB.ComputeAnchor(View(pair[1]), View(pair[2]), pair[2], gscale,
                    ns.MULTI_UNIT_KEYS and ns.MULTI_UNIT_KEYS[pair[1]] and ns.MULTI_UNIT_KEYS[pair[2]])
            end
        end
    end
end

-- v42 用：套著某款樣式的隊伍框，樣式給的減益列版面（2026-12-07 凍結：離線從提交 e6b983e91 的
-- Styles.Base("party", 樣式, 選項).elements.debuffs 量的，每款樣式 × 每種選項都跑過）。
-- 以前是遷移當下叫現行的 Styles.Base 現算——樣式日後改數字，這步對舊存檔的判斷就跟著變；凍起來之後固定。
-- [樣式] ＝ { 圖示大小（w ＝ h）, y, 施法條選「不重疊」（styleOpts.castbar ＝ "separate"）時的 y（nil ＝ 跟沒選一樣） }，
--   panelY ＝ 外觀選「底板」（styleOpts.variant ＝ "panel"）時的 y；maxCount／perRow 沒寫的是 8。
-- 每一款都是 x ＝ 0、growth ＝ "LRBT"。施法條的其他選擇（重疊、不顯示、沒選、認不得的值）與其他選項都不影響這七格。
-- 不在表裡的樣式 id ＝ 以前 Styles.Base 回 nil 的情況 ⇒ 呼叫端當動過、不碰。
local PARTY_DEBUFFS_V42 = {
    badge      = { 19, 4, 17 },
    banner     = { 19, 4, 17 },
    bignum     = { 19, 4, 17 },
    block      = { 19, 4, 17 },
    brutal     = { 19, 4, 21.4 },
    card       = { 20, 4, 17 },
    classic    = { 20, 4, 17 },
    gauge      = { 19, 4, 17 },
    herald     = { 19, 4, 18.8 },
    masthead   = { 19, 4, 17 },
    nameline   = { 19, 4, 17 },
    neon       = { 19, 4, 19 },
    ow         = { 19, 4, 18 },
    ow2        = { 19, 22, nil, panelY = 20 },
    panel      = { 19, 4, 17 },
    pill       = { 19, 4, nil },
    pixel      = { 19, 4, 17 },
    plaque     = { 19, 9, 22 },
    raid       = { 18, 16, nil, maxCount = 6, perRow = 6 },
    roster     = { 19, 4, 17 },
    seal       = { 19, 4, 17 },
    segmented  = { 19, 4, 17 },
    slant      = { 19, 4, 19 },
    slim       = { 19, 4, 17 },
    splash     = { 19, 7, 15 },
    stroke     = { 19, 7, 15 },
    tab        = { 19, 4, 17 },
    token      = { 18, 4, nil, maxCount = 6, perRow = 3 },
    twin       = { 19, 4, 17 },
    versus     = { 19, 4, 17 },
    wash       = { 19, 7, 15 },
    watercolor = { 19, 4, nil },
    zhu        = { 19, 7, 15 },
}
-- 樣式 id ＋ 存檔的 udb.styleOpts → 那七格（新表）；認不得的樣式回 nil。
-- 選項的讀法同 Styles.ResolveChoices：不是表、沒給、認不得的值都等於沒選
local function PartyDebuffsRef(style, opts)
    local row = PARTY_DEBUFFS_V42[style]
    if not row then return nil end
    local o = type(opts) == "table" and opts or {}
    local y = row[2]
    if row.panelY and o.variant == "panel" then y = row.panelY end
    if row[3] and o.castbar == "separate" then y = row[3] end
    return { x = 0, y = y, w = row[1], h = row[1], maxCount = row.maxCount or 8, perRow = row.perRow or 8, growth = "LRBT" }
end

-- v42 用：隊伍框的減益列（開著的那種）還是不是原廠。判準見 PROFILE_MIGRATIONS[42] 上面的說明
local function PartyDebuffsStock(party, d)
    if (d.filterMode ~= nil and d.filterMode ~= "bossrole") or (d.onlyMine ~= nil and d.onlyMine ~= false) then return false end
    -- 白名單：有任何一個打勾的 ID 就算動過
    if d.whitelist ~= nil then
        if type(d.whitelist) ~= "table" then return false end
        for _, on in pairs(d.whitelist) do
            if on then return false end
        end
    end
    -- 黑名單：一字不差是原廠那七顆（移除過的會記成 false，見 Core/DB.lua 的 SATED_DEBUFFS 上面的說明）
    if d.blacklist ~= nil then
        if type(d.blacklist) ~= "table" then return false end
        local stock = satedBlacklist()
        for id, on in pairs(d.blacklist) do
            if on ~= true or not stock[id] then return false end
        end
        for id in pairs(stock) do
            if d.blacklist[id] ~= true then return false end
        end
    end
    -- 版面的比較基準
    local ref
    local base = type(party.styleBase) == "table" and type(party.styleBase.elements) == "table"
                 and party.styleBase.elements.debuffs
    if type(base) == "table" then
        ref = base
    elseif type(party.style) == "string" then
        -- 有樣式卻還沒有基準：查 v42 定案時那款樣式給的版面（凍結的表，不叫現行的 Styles.Base，見 PARTY_DEBUFFS_V42）
        ref = PartyDebuffsRef(party.style, party.styleOpts)
        if type(ref) ~= "table" then return false end          -- 認不得的樣式就當動過，不碰
    else
        ref = { x = 0, y = 4, w = 20, h = 20, maxCount = 8, perRow = 8, growth = "LRBT" }   -- v41 的原廠預設
    end
    for _, k in ipairs({ "x", "y", "w", "h", "maxCount", "perRow", "growth" }) do
        local v, r = d[k], ref[k]
        if v ~= nil and v ~= r then
            if not (type(v) == "number" and type(r) == "number" and math.abs(v - r) < 1e-6) then return false end
        end
    end
    return true
end

-- v34 用：膠囊／水彩的新版施法條（2026-12-07 凍結：離線從提交 e6b983e91 的 Styles.Build(單位, 樣式, 選項) 量的）。
-- 以前是遷移當下叫現行的 Styles.Build——樣式日後改數字，這步對舊存檔寫進去的值就跟著變；凍起來之後固定。
-- ⚠ 數字是 12-07 當時樣式給的，不一定等於 v34 發佈（12-01）那天的；凍結的標準是「跟凍結前的程式對任何存檔的結果一模一樣」。
-- [樣式][單位]：castbar ＝ CB_KEYS 那幾格、icon／spell／time／castTarget ＝ PART_KEYS 那幾格（沒寫的鍵＝ nil，
--   遷移照樣把存檔那格清掉，跟以前拿 Build 的結果一樣）；debuffs ＝ 減益列的 x／y（玩家、目標）；
--   raidtargetX ＝ 團標的 x（膠囊的玩家、目標）。
-- 這兩款的施法條不能選「重疊」、也沒有自己的選項 ⇒ styleOpts 不影響這些格子（四種施法條選擇都量過，一樣）。
local V34_NEW = {
    pill = {
        player = {
            castbar    = { x = 50, y = 16, w = 170, h = 13, shape = "pill", barAlpha = 1, showSpark = false, shadow = "soft" },
            icon       = { x = 0, y = 0, w = 13, h = 13, shape = "circle", ringWidth = 1 },
            spell      = { x = 16, y = 0, w = 107.5, h = 13, size = 11, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -6.5, y = 0, w = 170, h = 13, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 170, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" },
            debuffs    = { x = 0, y = 20 },
            raidtargetX = 28,
        },
        target = {
            castbar    = { x = 23, y = 16, w = 147, h = 13, shape = "pill", barAlpha = 1, showSpark = false, shadow = "soft" },
            icon       = { x = 134, y = 0, w = 13, h = 13, shape = "circle", ringWidth = 1 },
            spell      = { x = 46.5, y = 0, w = 84.5, h = 13, size = 11, justifyH = "RIGHT", justifyV = "MIDDLE" },
            time       = { x = 6.5, y = 0, w = 147, h = 13, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 147, h = 12, size = 9, justifyH = "LEFT", justifyV = "BOTTOM" },
            debuffs    = { x = 0, y = 20 },
            raidtargetX = 172,
        },
        focus = {
            castbar    = { x = 0, y = 13, w = 114, h = 11, shape = "pill", barAlpha = 1, showSpark = false, shadow = "soft" },
            icon       = { x = 103, y = 0, w = 11, h = 11, shape = "circle", ringWidth = 1 },
            spell      = { x = 41.5, y = 0, w = 58.5, h = 11, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" },
            time       = { x = 5.5, y = 0, w = 114, h = 11, size = 9, justifyH = "LEFT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 114, h = 12, size = 9, justifyH = "LEFT", justifyV = "BOTTOM" },
        },
        pet = {
            castbar    = { x = 36, y = 0, w = 114, h = 12, shape = "pill", barAlpha = 1, showSpark = false },
            icon       = { x = 0, y = 0, w = 12, h = 12, shape = "circle", ringWidth = 1 },
            spell      = { x = 15, y = 0, w = 57, h = 12, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -6, y = 0, w = 114, h = 12, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 114, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" },
        },
        party = {
            castbar    = { x = 52, y = 0, w = 108, h = 12, shape = "pill", barAlpha = 1, showSpark = false },
            icon       = { x = 0, y = 0, w = 12, h = 12, shape = "circle", ringWidth = 1 },
            spell      = { x = 15, y = 0, w = 51, h = 12, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -6, y = 0, w = 108, h = 12, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 108, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" },
        },
        boss = {
            castbar    = { x = 0, y = -48, w = 170, h = 14, shape = "pill", barAlpha = 1, showSpark = false, shadow = "soft" },
            icon       = { x = 0, y = 0, w = 14, h = 14, shape = "circle", ringWidth = 1 },
            spell      = { x = 17, y = 0, w = 109, h = 14, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -7, y = 0, w = 170, h = 14, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = -3, y = 0, w = 170, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" },
        },
    },
    watercolor = {
        player = {
            castbar    = { x = 52, y = 16, w = 162, h = 13, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 0, y = 0, w = 13, h = 13, shape = "circle", ringWidth = 1 },
            spell      = { x = 16, y = 0, w = 99.5, h = 13, size = 11, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -6.5, y = 0, w = 162, h = 13, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 162, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" },
            debuffs    = { x = 0, y = 20 },
        },
        target = {
            castbar    = { x = 23, y = 16, w = 145, h = 13, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 132, y = 0, w = 13, h = 13, shape = "circle", ringWidth = 1 },
            spell      = { x = 46.5, y = 0, w = 82.5, h = 13, size = 11, justifyH = "RIGHT", justifyV = "MIDDLE" },
            time       = { x = 6.5, y = 0, w = 145, h = 13, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 145, h = 12, size = 9, justifyH = "LEFT", justifyV = "BOTTOM" },
            debuffs    = { x = 6, y = 20 },
        },
        focus = {
            castbar    = { x = 6, y = 13, w = 108, h = 11, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 97, y = 0, w = 11, h = 11, shape = "circle", ringWidth = 1 },
            spell      = { x = 41.5, y = 0, w = 52.5, h = 11, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" },
            time       = { x = 5.5, y = 0, w = 108, h = 11, size = 9, justifyH = "LEFT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 108, h = 12, size = 9, justifyH = "LEFT", justifyV = "BOTTOM" },
        },
        pet = {
            castbar    = { x = 6, y = -1.5, w = 108, h = 12, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 96, y = 0, w = 12, h = 12, shape = "circle", ringWidth = 1 },
            spell      = { x = 42, y = 0, w = 51, h = 12, size = 10, justifyH = "RIGHT", justifyV = "MIDDLE" },
            time       = { x = 6, y = 0, w = 108, h = 12, size = 9, justifyH = "LEFT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 108, h = 12, size = 9, justifyH = "LEFT", justifyV = "BOTTOM" },
        },
        party = {
            castbar    = { x = 50, y = -1.5, w = 104, h = 12, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 0, y = 0, w = 12, h = 12, shape = "circle", ringWidth = 1 },
            spell      = { x = 15, y = 0, w = 47, h = 12, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -6, y = 0, w = 104, h = 12, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = 0, y = 12, w = 104, h = 12, size = 9, justifyH = "RIGHT", justifyV = "BOTTOM" },
        },
        boss = {
            castbar    = { x = 6, y = -48, w = 162, h = 14, shape = "pill", barAlpha = 1, showSpark = false, outline = 1, outlineColor = { r = 1, g = 1, b = 1, a = 0.9 } },
            icon       = { x = 0, y = 0, w = 14, h = 14, shape = "circle", ringWidth = 1 },
            spell      = { x = 17, y = 0, w = 101, h = 14, size = 10, justifyH = "LEFT", justifyV = "MIDDLE" },
            time       = { x = -7, y = 0, w = 162, h = 14, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" },
            castTarget = { x = -3, y = 0, w = 162, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" },
        },
    },
}

-- v36 用：鬥陣特攻（六角頭像，ow2）大框的百分比條目（2026-12-07 凍結：離線從提交 e6b983e91 的
-- Styles.Build(單位, "ow2", 選項) 量的；以前是遷移當下叫現行的 Styles.Build，理由同 V34_NEW）。
-- [單位][外觀]：hpbar ＝ 新版血條文字清單裡的百分比條目、texts ＝ 新版框層文字清單裡的（[perchp] 與緊跟在它後面的「%」，
--   照清單順序）；plateR ＝ 框層有百分比時名牌（chip 底板的名字）的右內距。
-- 外觀照 styleOpts.variant：「底板」（panel）以外一律算浮空（同 Styles.ResolveChoices 的預設）；施法條選擇不影響（量過）。
-- 小數照 Build 算出來的原樣寫（多一位少一位都會跟以前的結果不一樣）。
local V36_PCT = {
    player = {
        float = {
            hpbar = {
                { pattern = "[perchp]%", x = 83.89027254265815, y = 14.649999999999999, w = 59.18, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "OUTLINE", level = 10, color = { r = 1, g = 1, b = 1, a = 1 }, enabled = true },
            },
        },
        panel = {
            texts = {
                { pattern = "[perchp]", x = 168.949, y = -10.364999999999998, w = 26.796, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
                { pattern = "%", x = 187.83, y = -14.159999999999998, w = 14.629999999999999, h = 10.395000000000001, size = 7.7, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
            },
            plateR = 36.85500000000002,
        },
    },
    target = {
        float = {
            hpbar = {
                { pattern = "[perchp]%", x = 83.89027254265814, y = 14.649999999999999, w = 59.18, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "OUTLINE", level = 10, color = { r = 1, g = 1, b = 1, a = 1 }, enabled = true },
            },
        },
        panel = {
            texts = {
                { pattern = "[perchp]", x = 108.05927254265816, y = -10.364999999999998, w = 26.796, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
                { pattern = "%", x = 126.94027254265816, y = -14.159999999999998, w = 14.629999999999999, h = 10.395000000000001, size = 7.7, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
            },
            plateR = 36.855000000000004,
        },
    },
    boss = {
        float = {
            hpbar = {
                { pattern = "[perchp]%", x = 83.89027254265814, y = 14.649999999999999, w = 59.18, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "OUTLINE", level = 10, color = { r = 1, g = 1, b = 1, a = 1 }, enabled = true },
            },
        },
        panel = {
            texts = {
                { pattern = "[perchp]", x = 108.05927254265816, y = -10.364999999999998, w = 26.796, h = 14.850000000000001, size = 11, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
                { pattern = "%", x = 126.94027254265816, y = -14.159999999999998, w = 14.629999999999999, h = 10.395000000000001, size = 7.7, justifyH = "RIGHT", justifyV = "BOTTOM", flags = "", level = 11, color = { r = 0.09, g = 0.1, b = 0.12, a = 1 }, enabled = true },
            },
            plateR = 36.855000000000004,
        },
    },
}

-- [版本號] = 把一份設定檔補到那個版本要做的事。加條目時 ns.DB_VERSION 一起 bump。
local PROFILE_MIGRATIONS = {

    -- v13：滑鼠移過的高亮邊框（frame level 20）壓在團隊標記等小圖示上頭 —— 那些圖示
    -- 故意突出框體上緣，邊框的頂線就從圖示中間劃過去。小圖示是浮在框上的徽章，本來
    -- 就該蓋過邊框，所以一律提到 ICON_LEVEL（21）。
    -- 首領框不在這步：使用者點名的是玩家／目標／目標的目標／專注目標／專注目標的目標。
    --
    -- ⚠ 版本號**跳過 12**，不是打錯。開發期間有一版把 DB_VERSION 推到 12 之後整包
    -- 丟掉，本機 SV 的 schemaVersionSeen 已經記著 12。DB.Migrate 的起點取
    -- max(schemaVersion, schemaVersionSeen)，用 12 的話這步會被當成「早就跑過」直接
    -- 跳過，而且是靜默的 —— 遊戲裡看起來就是「改了預設值卻沒生效」。
    --
    -- 值閘：只動還等於舊預設的層級。圖示的 level 沒開放給使用者調（Options 只給
    -- 顯示開關與位置尺寸），所以正常情況下都會命中。
    [13] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        -- 舊預設：團標 5（專注目標兩隻是 6）、其餘 10
        local OLD = {
            raidtarget = { [5] = true, [6] = true },
            status     = { [10] = true },
            leader     = { [10] = true },
            pvp        = { [10] = true },
        }
        for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget" }) do
            local udb = units[unit]
            local icons = type(udb) == "table" and type(udb.elements) == "table"
                          and udb.elements.icons
            if type(icons) == "table" then
                for kind, olds in pairs(OLD) do
                    local idb = icons[kind]
                    if type(idb) == "table" and olds[idb.level] then
                        idb.level = V13_ICON_LEVEL
                    end
                end
            end
        end
    end,

    -- v10：文字預設從 5 提到 10（v9）之後，施法條的 6／7 就落到文字**底下**了 ——
    -- 唱法時遮不住底下的名字與血量數字，兩層字疊在一起。施法條本來就是覆蓋層，
    -- 層級應該高於文字。一律提到 12（文字用 10、少數 11）。
    -- 順帶把明寫 level = 6 的文字提到 10：那些會被血條的遮罩（level 4 → 遮罩 7）蓋暗。
    -- 值閘：只動「還等於舊預設」的那些數字，自己調過的一個都不碰。
    -- v11：玩家／目標的施法條 52 → 50。高度對齊血條——施法條蓋的是血條／頭像
    -- 那塊，52 會在魔力條沒墊到的那一側露出 2（玩家的魔力條右移 8、目標左移 8）。
    -- 值閘：只動還等於舊預設 52 的，自己調過高度的不碰。
    -- ⚠ 不能補進 v6：v6 已隨 1.1.0 發佈，跑過的設定檔不會重跑。
    [11] = function(profile)
        for _, unit in ipairs({ "player", "target" }) do
            local udb = profile.units and profile.units[unit]
            local cb = type(udb) == "table" and type(udb.elements) == "table"
                       and udb.elements.castbar
            if type(cb) == "table" and cb.h == 52 then cb.h = 50 end
        end
    end,

    [10] = function(profile)
        for _, udb in pairs(profile.units or {}) do
            if type(udb) == "table" and type(udb.elements) == "table" then
                local cb = udb.elements.castbar
                if type(cb) == "table" and (cb.level == 6 or cb.level == 7) then
                    cb.level = 12
                end
                local ts = udb.elements.texts
                if type(ts) == "table" then
                    for _, t in ipairs(ts) do
                        if type(t) == "table" and t.level == 6 then t.level = 10 end
                    end
                end
            end
        end
    end,

    -- v9：首領框補上「超出距離／死亡…」狀態文字（原本只有目標框有）。
    -- ⚠ 一定要配遷移：MergeDefaults 對 texts 這種長度由設定檔決定的陣列**不補洞**
    -- （v7 那次改的），所以光加進 BuildDefaults，既有設定檔一條都不會多出來。
    -- 值閘用「有沒有任何一條的 pattern 含 gray_if_oor」判斷，不比對在地化字串
    -- —— 玩家換過客戶端語系的話，比字面值會判錯。
    [9] = function(profile)
        -- (a) 所有單位：文字的預設層級 5 → 10。
        -- 5 會被超出距離的暗色遮罩（最高 9）蓋住，也會被施法條（6）蓋住。
        -- 值閘：只動「還等於舊預設 5」的，自己調過層級的一條都不碰。
        for _, udb in pairs(profile.units or {}) do
            local ts = type(udb) == "table" and type(udb.elements) == "table"
                       and udb.elements.texts
            if type(ts) == "table" then
                for _, t in ipairs(ts) do
                    if type(t) == "table" and t.level == 5 then t.level = 10 end
                end
            end
        end

        -- (b) 首領框補上狀態文字
        local boss = profile.units and profile.units.boss
        local texts = boss and boss.elements and boss.elements.texts
        if type(texts) ~= "table" then return end
        for _, t in ipairs(texts) do
            if type(t) == "table" and type(t.pattern) == "string"
               and t.pattern:find("gray_if_oor", 1, true) then
                return                      -- 已經有了（或使用者自己加過）
            end
        end
        texts[#texts + 1] = V9_BOSS_STATUS(
            L["[gray_if_oor:Out of Range ][gray_if_tapped:Tapped ][gray_if_offline:Offline ][gray_if_dead:Dead ][gray_if_ghost:Ghost ]"])
    end,

    -- v8：暗色層 0.55 太深，預設調成 0.35。
    -- ⚠ oorDim 在 v7 就已經被 MergeDefaults 補進每一份設定檔了 ⇒ 光改 BuildDefaults
    -- 對已經載入過的人完全沒用（MergeDefaults 只補 nil）。所以要配這條。
    -- 值閘：只動「還等於 v7 舊預設」的那些，自己拉過滑桿的一個都不碰。
    [8] = function(profile)
        local g = profile.global
        if type(g) ~= "table" then return end
        if type(g.oorDim) == "number" and math.abs(g.oorDim - 0.55) < 0.001 then
            g.oorDim = 0.35
        end
    end,

    -- v7：超出距離的預設表現從「整個框降 alpha」改成「疊一層暗色」。
    --
    -- oorStyle 是全新的鍵，MergeDefaults 本來就會把新預設補給所有設定檔 ——
    -- 所以這條遷移**不是**為了保留舊樣子，而是為了認出「刻意調過的人」：
    -- 動過 oorAlpha 就代表他對淡出的強度有意見、是有意識選過的，那份留在 fade。
    -- 沒動過的（絕大多數）直接吃新預設，那正是這次要修的畫面。
    [7] = function(profile)
        local g = profile.global
        if type(g) ~= "table" then return end
        if g.oorStyle ~= nil then return end          -- 已經有值就別碰
        if type(g.oorAlpha) == "number" and math.abs(g.oorAlpha - 0.45) > 0.001 then
            g.oorStyle = "fade"
        end
    end,

    -- v3：觀察按鈕的圖示改用自製圖，樣式代號跟著換名。
    -- 暴雪的 atlas 在 Midnight 被拿掉了（微型選單重畫），留著舊值只會退成備援圖示。
    [3] = function(profile)
        local RENAME = { character = "inspector", magnifier = "glass", question = "round" }
        for _, udb in pairs(profile.units or {}) do
            local e = type(udb) == "table" and type(udb.elements) == "table" and udb.elements.inspect
            if type(e) == "table" and RENAME[e.style] then e.style = RENAME[e.style] end
        end
    end,

    -- v4：觀察按鈕預設改成「純放大鏡、不要外框」。值閘——只動仍等於 v3 預設的欄位，
    -- 自己調過樣式／邊框／底色的人不碰。
    [4] = function(profile)
        for _, udb in pairs(profile.units or {}) do
            local e = type(udb) == "table" and type(udb.elements) == "table" and udb.elements.inspect
            if type(e) == "table" then
                if e.style == "inspector" then e.style = "glass" end
                if e.border == true then e.border = false end
                if e.iconPadding == 2 then e.iconPadding = 0 end
                local c = e.bgColor
                if type(c) == "table" and c.r == 0 and c.g == 0 and c.b == 0 and c.a == 0.6 then
                    c.a = 0
                end
            end
        end
    end,

    -- v5：施法條配色改成對齊 Platynator 名條（見 BuildDefaults 的 colors 區塊）。
    --
    -- 值閘：只換「還等於舊預設」的那幾個色，自己調過顏色的人一個都不碰。
    -- 沒有這一步的話改預設值等於白改 —— MergeDefaults 只補 nil，舊設定檔裡已經
    -- 存著舊顏色，改了 BuildDefaults 也不會生效。
    [5] = function(profile)
        local colors = profile.global and profile.global.colors
        if type(colors) ~= "table" then return end
        local function repaint(key, or_, og, ob, nr, ng, nb)
            local c = colors[key]
            if type(c) == "table" and c.r == or_ and c.g == og and c.b == ob then
                c.r, c.g, c.b = nr, ng, nb
            end
        end
        repaint("cast",             1,    0.7,  0,   0.906, 0.424, 0.2)
        repaint("channel",          0,    1,    0,   0.906, 0.424, 0.2)
        repaint("fail",             1,    0,    0,   1,     0.204, 0.145)
        repaint("notInterruptible", 0.53, 0.53, 0.53, 0.529, 0.529, 0.529)
        repaint("interruptReady",   0.20, 0.85, 1,   1,     0.741, 0)
    end,

    -- v6：光環貼齊框架。
    --
    -- 目標框的增益整排原本被推到 x = -10，比魔力條左緣還多出去 2。增益貼在框底下、
    -- 上緣挨著魔力條，對齊的基準就是魔力條左緣（-8）——不是血條左緣。
    -- 框上方那排減益沒有魔力條，維持對齊血條左緣的 0。
    --
    -- 間距則是反過來讓減益跟著增益走——「框體底緣」不是框架底緣，魔力條還往下露
    -- 一截（目標框 8），所以增益的間距一直比減益小。舊值 4 對 8，減益改成跟增益等距。
    --
    -- 目標的目標框、寵物框整組換成使用者實地調好的版面（2026-08-19 從 SavedVariables 收進來）：
    -- 血條／魔力條（寵物還有頭像、施法條）120 → 119、光環 20 → 19，因為 6 顆 × 19 ＋ 5 × 1 = 119
    -- 剛好跟條等寬；上下間距各 1（目標的目標：增益 -32 → -31、減益 5 → 1；
    -- 寵物：增益 -52 → -51、減益 5 → 1）。
    --
    -- 值閘：只動仍等於舊預設的那個值，自己拉過位置的不碰。
    [6] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end

        local function gate(tbl, key, old, new)
            if type(tbl) == "table" and tbl[key] == old then tbl[key] = new end
        end

        local t = type(units.target) == "table" and units.target.elements
        if type(t) == "table" then
            gate(t.buffs, "x", -10, -8)
            gate(t.debuffs, "y", 8, 4)
        end

        local tt = type(units.targettarget) == "table" and units.targettarget.elements
        if type(tt) == "table" then
            gate(tt.hpbar, "w", 120, 119)
            gate(tt.mpbar, "w", 120, 119)
            gate(tt.buffs, "w", 20, 19)
            gate(tt.buffs, "h", 20, 19)
            gate(tt.buffs, "y", -32, -31)
            gate(tt.debuffs, "w", 20, 19)
            gate(tt.debuffs, "h", 20, 19)
            gate(tt.debuffs, "y", 5, 1)
            -- 2 是這一步定案前的過渡值（沒發佈過，只有本機的設定檔跑到），一併收掉
            gate(tt.debuffs, "y", 2, 1)
        end

        local pet = type(units.pet) == "table" and units.pet.elements
        if type(pet) == "table" then
            gate(pet.portrait, "w", 120, 119)
            gate(pet.hpbar, "w", 120, 119)
            gate(pet.mpbar, "w", 120, 119)
            gate(pet.castbar, "w", 120, 119)
            gate(pet.buffs, "w", 20, 19)
            gate(pet.buffs, "h", 20, 19)
            gate(pet.buffs, "y", -52, -51)
            gate(pet.debuffs, "w", 20, 19)
            gate(pet.debuffs, "h", 20, 19)
            gate(pet.debuffs, "y", 5, 1)
            gate(pet.debuffs, "y", 2, 1)   -- 同上，過渡值
        end
    end,

    -- v14：玩家框的增益／減益版面比照目標框。
    --
    -- 舊預設是沒調過的佔位值：兩排都放 y = -52（同時開會完全疊在一起）、圖示 17
    -- 配一排 16 顆（17×16 ＋ 15 = 287，比 200 的框寬了快一半）。
    -- 新版是實地調出來的：兩排都是 8 顆 × 24；增益靠齊魔力條／資源條左緣（x = 8）、
    -- 放在框下那疊的下面（y = -77），減益在框上往上長、對血條左緣（x = 0、y = 4）。
    --
    -- 值閘：只動仍等於舊預設的那個值，自己拉過的不碰。
    [14] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local p = type(units.player) == "table" and units.player.elements
        if type(p) ~= "table" then return end

        local function gate(tbl, key, old, new)
            if type(tbl) == "table" and tbl[key] == old then tbl[key] = new end
        end

        gate(p.buffs, "x", 0, 8)
        gate(p.buffs, "y", -52, -77)
        gate(p.buffs, "w", 17, 24)
        gate(p.buffs, "h", 17, 24)
        gate(p.buffs, "perRow", 16, 8)
        gate(p.buffs, "maxCount", 32, 16)

        gate(p.debuffs, "y", -52, 4)
        gate(p.debuffs, "w", 17, 24)
        gate(p.debuffs, "h", 17, 24)
        gate(p.debuffs, "perRow", 16, 8)
        gate(p.debuffs, "maxCount", 40, 16)
        gate(p.debuffs, "growth", "LRTB", "LRBT")
    end,

    -- v15：移除「血量漸層」兩個上色方式。
    --
    -- 它們要先把血量百分比抽成明文才能內插，而受限單位（副本／M+／團隊）抽不出來
    -- ⇒ 顏色凍在上一個值，或者從沒抽到過就一路顯示滿血色。也就是最需要看血條顏色
    -- 的場合反而是壞的，而且沒有辦法只靠換算法救 —— 明文本身就拿不到。
    --
    -- 取代品是新的「閾值上色」（一般分頁），概念不同：它不是漸層，而是「低於某個
    -- 百分比就換色」，判斷交給引擎，所以受限單位也成立。
    -- 這裡把舊值換成純綠 —— 單一顏色裡它最接近原本的血條外觀。
    [15] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" then
                for _, edb in pairs(els) do
                    if type(edb) == "table" then
                        for _, key in ipairs({ "colorMethod", "bgColorMethod" }) do
                            local v = edb[key]
                            if v == "hpthreshold" then
                                edb[key] = "hpgreen"
                            elseif v == "hpthresholddark" then
                                edb[key] = "hpgreendark"
                            end
                        end
                    end
                end
            end
        end
    end,

    -- v16：收掉開發期間短暫存在過的 "healthcolor"。
    --
    -- v15 有一版把血量漸層換成可自訂顏色點的「血量顏色」，但那條路的曲線 x 軸吃的是
    -- 原生 0~1 的血量比例、不是 0~100，設定值餵進去全部落在第一個點上（實測：野外
    -- 整條血條恆為第一個點的顏色）。概念本身也不對——真正要的是「低於某個百分比才
    -- 換色」，那已經改成一般分頁的「閾值上色」。
    --
    -- ⚠ 這一步不能併回 v15：本機的設定檔已經跑過舊版 v15、schemaVersion 停在 15，
    -- 改寫 v15 對它不會重跑。而 Colors.Get 對認不得的方式會退回「隱藏」⇒ 血條直接
    -- 消失。所以必須是新的一步。
    [16] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" then
                for _, edb in pairs(els) do
                    if type(edb) == "table" then
                        for _, key in ipairs({ "colorMethod", "bgColorMethod" }) do
                            if edb[key] == "healthcolor" then edb[key] = "hpgreen" end
                        end
                    end
                end
            end
        end
    end,

    -- v17：玩家框與目標框的魔力文字往下 —— 實地調出來的位置。
    --   [curmp]/[maxmp]  y = -10 → -14
    --   [percmp]%        y = -48 → -51
    -- 只動這兩個單位：其餘單位的魔力文字是另一套版面（寬度、對齊都不同），
    -- 沒有一起調過。
    --
    -- 文字是陣列，所以用 pattern 認人而不是用索引 —— 使用者可能加過、刪過、
    -- 搬過條目，索引完全不可靠。
    -- 值閘：只動仍等於舊預設的那個 y，自己拉過位置的不碰。
    [17] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local MOVES = {
            ["[curmp]/[maxmp]"] = { old = -10, new = -14 },
            ["[percmp]%"]       = { old = -48, new = -51 },
        }
        for _, unitKey in ipairs({ "player", "target" }) do
            local udb = units[unitKey]
            local texts = type(udb) == "table" and udb.elements and udb.elements.texts
            if type(texts) == "table" then
                for _, t in ipairs(texts) do
                    local move = type(t) == "table" and MOVES[t.pattern]
                    if move and t.y == move.old then t.y = move.new end
                end
            end
        end
    end,

    -- v18：觀察按鈕的層級提到施法條之上。舊預設 8 在施法條（12，子框到 16）底下，
    -- 唱法時整顆被蓋住點不到。
    -- 條件閘用「壓不壓得過那個單位的施法條」判斷，不是只比舊預設：自己調過但仍在
    -- 施法條底下的一樣是點不到，一起抬；已經在上面的不碰。
    [18] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local e = type(els) == "table" and els.inspect
            if type(e) == "table" then
                local cb = type(els.castbar) == "table" and els.castbar.level
                local top = (tonumber(cb) or 12) + 4
                if type(e.level) ~= "number" or e.level <= top then e.level = top + 1 end
            end
        end
    end,

    -- v19：顯示條件從「單選主模式 AND 每個隱藏開關」換成「顯示時機（OR）＋限制條件（優先）」。
    --
    -- 舊模型組不出最常見的那句需求：「戰鬥中**或**有目標時顯示」。玩家勾了
    -- 「只在戰鬥中」＋「沒有目標時隱藏」，戰鬥中一丟目標框就整個不見。
    --
    -- ⚠ 這是**結構轉換**，不是換預設值 ⇒ 不套「只動舊預設值」的值閘：舊鍵這一版就
    -- 不存在了，不搬過來就等於把使用者調好的條件全部清成「一直顯示」。
    --
    -- ⚠ **唯一的語意變化**：`inCombat` ＋「沒有目標／沒有敵對目標時隱藏」。
    -- 舊的是「戰鬥 AND 目標」、新的是「戰鬥 OR 目標」——這正是這次要修的東西。
    -- 其餘組合語意不變（例如 outOfCombat ＋ 無目標藏 ⇒
    -- `[combat] hide; [@target,exists] show; hide`，還是「脫戰 AND 有目標」）。
    [19] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        -- 這幾個框「存在」本身就代表你有目標（不然單位不存在、unit watch 早就把它藏了），
        -- 對它們設「有目標才顯示」是純空轉的驅動 ⇒ 不搬過去。
        -- 「有敵對目標」對它們仍然有意義（分得出友方目標與敵方目標），所以照搬。
        local TARGET_DERIVED = {
            target = true, targettarget = true, targettargettarget = true,
        }
        -- 需要單位名，所以走 pairs 拿 key
        for unitKey, udb in pairs(units) do
            local f = type(udb) == "table" and udb.frame
            if type(f) == "table" then
                local mode = f.visibility
                if mode == "inCombat" then
                    f.visShowCombat = true
                elseif mode == "outOfCombat" then
                    f.visHideCombat = true
                elseif mode == "inGroup" then
                    f.visGroup = "group"
                elseif mode == "inParty" then
                    f.visGroup = "party"
                elseif mode == "inRaid" then
                    f.visGroup = "raid"
                elseif mode == "solo" then
                    f.visGroup = "solo"
                end
                -- 舊的兩個開關互斥（DriverSpec 也是 elseif），敵對優先
                if f.visHideNoEnemy then
                    f.visShowEnemy = true
                elseif f.visHideNoTarget and not TARGET_DERIVED[unitKey] then
                    f.visShowTarget = true
                end
                f.visibility, f.visHideNoTarget, f.visHideNoEnemy = nil, nil, nil
            end
        end
    end,

    -- v20（2026-10-16）：長條材質從自帶的 TukTex 換成套組自製的 MiliUI Satin，token "tuktex" → "satin"。
    -- 值閘：存檔裡是舊 token 才換；玩家選了 LSM 別的材質不碰（Media.lua 留著 "tuktex" 別名，遷移前也畫得出）
    [20] = function(profile)
        local g = profile.global
        if type(g) == "table" and g.barTexture == "tuktex" then g.barTexture = "satin" end
    end,

    -- v21（2026-10-25）：首領框施法條 y -22 → -24。
    -- 舊值跟能量條底（-23）共用一列邊線，而目標邊框／滑鼠高亮／驅散邊框（貼血條＋
    -- 能量條、層級高於施法條）的底線正好落在那一列 ⇒ 唱法時白框劃過施法條與圖示上緣。
    -- 值閘：只動還是 -22 的，自己拉過位置的不碰。
    [21] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local boss = type(units.boss) == "table" and units.boss.elements
        local cb = type(boss) == "table" and boss.castbar
        if type(cb) == "table" and cb.y == -22 then cb.y = -24 end
    end,

    -- v22（2026-10-30）：血量／能量文字改成「屬於條」。elements.texts 只留框層文字（名字、
    -- 等級、狀態、種族職業），血條、能量條各自有 texts，座標相對條的元件框 TOPLEFT ——
    -- 條搬到哪，文字跟到哪（以前搬條要再一條一條搬文字）。
    --
    -- 分類用 tag 引擎的依賴桶（Tags.GetBuckets），**不比字面**：pattern 可能被玩家改過、
    -- 被翻譯過（狀態文字的 key 帶在地化字樣），還可能是 [class:curhp] 這種帶色的寫法 ——
    -- 比字面只認得預設那幾條。桶是渲染本來就在用的同一份解析，判斷跟「這條字什麼時候
    -- 會重畫」一致：
    --   只有 health 桶 → 血條；只有 power 桶 → 能量條；
    --   兩個都有（[curhp] / [curmp] 寫在同一條）或都沒有 → 留在框層，不替玩家拆。
    -- 搬家時座標扣掉條的 x/y，畫面位置不變。停用的條目照搬（它的 pattern 一樣說明它屬於誰）。
    --
    -- ⚠ 這是**結構轉換**，不套值閘：每一條都要分類，不管值是不是預設。
    -- ⚠ 條有表就一定替它建 texts（可以是空表）：MergeDefaults 對**不存在**的 texts 會整串補
    -- 預設，玩家原本沒有血量文字的話，不建空表就會憑空多出預設那兩條（見 USER_SIZED_ARRAYS）。
    -- 條的表不存在就不搬（留在框層）—— 沒有地方可以錨。
    -- ns.Tags 為 nil（載入順序出錯）就整步不做：留在原地至少畫得出來，搬錯就是位置跑掉。
    -- 匯入舊字串走同一支（DB.MigrateProfile），不必另寫。
    [22] = function(profile)
        local Tags = ns.Tags
        if not (Tags and Tags.GetBuckets) then return end
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local texts = type(els) == "table" and els.texts
            if type(texts) == "table" then
                local hp = type(els.hpbar) == "table" and els.hpbar or nil
                local mp = type(els.mpbar) == "table" and els.mpbar or nil
                if hp and type(hp.texts) ~= "table" then hp.texts = {} end
                if mp and type(mp.texts) ~= "table" then mp.texts = {} end
                local keep = {}
                for _, t in ipairs(texts) do
                    local dest
                    if type(t) == "table" then
                        local ok, b = pcall(Tags.GetBuckets, type(t.pattern) == "string" and t.pattern or "")
                        b = ok and type(b) == "table" and b or {}
                        if b.health and not b.power then
                            dest = hp
                        elseif b.power and not b.health then
                            dest = mp
                        end
                    end
                    if dest then
                        t.x = (tonumber(t.x) or 0) - (tonumber(dest.x) or 0)
                        t.y = (tonumber(t.y) or 0) - (tonumber(dest.y) or 0)
                        dest.texts[#dest.texts + 1] = t
                    else
                        keep[#keep + 1] = t
                    end
                end
                -- 原地改寫（不換表）：保持相對順序，也不留洞
                wipe(texts)
                for i, t in ipairs(keep) do texts[i] = t end
            end
        end
    end,

    -- v23（2026-11-28）：「某某的目標」五個框預設貼在主框上（frame.anchor）。
    -- 預設值多了 anchor 這張表，光靠 MergeDefaults 補的話，搬過框的玩家會被補上「預設位移」，
    -- 小框當場跳到主框旁邊的預設位置 ⇒ 這裡先照他**現在**兩個框的位置換算出等價的貼法寫進去
    -- （DB.ComputeAnchor，跟預設值同一支），畫面上的位置不變，只是之後會跟著主框走。
    -- 離得很遠、或首領兩排排法不同的，換算結果是 on = false（維持各走各的）。
    -- 這是結構轉換、而且換算本身保位置，不套值閘；已經有 anchor 表的不動。
    -- 舊設定檔可能缺整個單位或缺欄位（那個單位／欄位是後來才加的）：缺的拿預設值補進來算，
    -- 因為 MergeDefaults 接著補上的就是那些值。frame.x/y 不動（關掉錨定時的退路）。
    [23] = function(profile)
        MigrateAnchors(profile, { targettarget = "target", targettargettarget = "targettarget",
                                  focustarget = "focus", pettarget = "pet", bosstarget = "boss" })
    end,

    -- v24（2026-11-28）：「某某的目標」六個框的驅散類型邊框整個拿掉（使用者定案）。
    -- 功能本身在戰鬥中不可靠（換目標之後光環容器重掃不了，邊框停在上一個目標，見
    -- Elements/DispelHighlight.lua 的 IsOn），選項也從設定頁移除了 ⇒ 存檔一律寫成關。
    -- 不套值閘：不是「改預設值」，是功能下架；留著 true 的話匯出／之後若再開放都會帶著錯的狀態。
    [24] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for key in pairs(ns.INDIRECT_UNIT_KEYS or {}) do
            local f = type(units[key]) == "table" and units[key].frame
            if type(f) == "table" then f.dispelHighlight = false end
        end
    end,

    -- v25（2026-11-29）：玩家框底下那一疊（魔力小條、資源條、召喚物）的左緣與寬度改成跟著目標走
    -- （各自的 follow，見 Core/UnitFrame.lua 的 ns.FollowSpan）。預設值多了 follow = "mpbar"，
    -- 光靠 MergeDefaults 補的話，自己調過位置或寬度的玩家會被改成跟隨、他的數字失效 ⇒ 這裡先寫明：
    --   位置與寬度還等於舊預設（x = 8、寬 200；召喚物只看 x = 8）→ "mpbar"
    --     能量條也還在預設位置的話算出來一模一樣；能量條被搬過／改過寬度的話會跟著對齊（這是要的）
    --   改過的 → "none"，維持他自己的數字
    -- 已經有 follow 的不動。x／寬度的數字一律不改（切到「不對齊」時用得到）。
    [25] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local els = type(units.player) == "table" and units.player.elements
        if type(els) == "table" then
            local m = els.manabar
            if type(m) == "table" and m.follow == nil then
                m.follow = ((m.x == nil or m.x == 8) and (m.w == nil or m.w == 200)) and "mpbar" or "none"
            end
            local c = els.classpower
            if type(c) == "table" and c.follow == nil then
                c.follow = ((c.x == nil or c.x == 8) and (c.totalw == nil or c.totalw == 200)) and "mpbar" or "none"
            end
        end
        local tf = type(units.totem) == "table" and units.totem.frame
        if type(tf) == "table" and tf.follow == nil then
            tf.follow = (tf.x == nil or tf.x == 8) and "mpbar" or "none"
        end

        -- 同一版順便改的預設值（使用者實地調定，2026-11-29）：玩家／目標能量條上的「目前／最大」數字
        -- y -6 → -3、字級 12 → 10。值閘：只動還等於舊預設的那一格，兩個欄位各自判斷
        -- （只改過字級的人，y 照樣跟新預設走）。認文字靠 pattern——改過 pattern 的就是自訂的，不動。
        for _, key in ipairs({ "player", "target" }) do
            local mp = type(units[key]) == "table" and type(units[key].elements) == "table"
                and units[key].elements.mpbar
            local texts = type(mp) == "table" and mp.texts
            if type(texts) == "table" then
                for _, t in ipairs(texts) do
                    if type(t) == "table" and t.pattern == "[curmp]/[maxmp]" then
                        if t.y == -6 then t.y = -3 end
                        if t.size == 12 then t.size = 10 end
                    end
                end
            end
        end
    end,

    -- v26（2026-11-30）：玩家框底下那一疊的 Y 改成從「對齊的那條的底邊」起算（以前一律從框底）。
    -- 原因：經典樣式的能量條凸出框底 8，精簡條／頭像卡的能量條就在框底 ⇒ 同一個 y 在後兩款
    -- 離能量條多出 8，資源條看起來飄在半空（實際回報）。見 Core/UnitFrame.lua 的 ns.FollowSpan。
    --
    -- 轉換只做在對齊中（follow 不是 "none"）的元件，不對齊的照舊從框底算、數字不動：
    --   * y 還等於舊預設（魔力小條 -6、資源條 -14、召喚物 -25）→ 換成新預設（2／-6／-17）。
    --     經典樣式看起來完全一樣（新值就是舊值扣掉那 8）；已經套了精簡條／頭像卡的會貼回該有的距離
    --     ——那正是這次要修的。
    --   * y 是玩家自己調的 → 扣掉他**現在**對齊的那條的底邊位移，畫面位置不變。
    -- 換算用的框高與條的位置缺欄位時拿預設值補（同 v23）。
    [26] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local d = DB.BuildDefaults()
        local pdb = type(units.player) == "table" and units.player or d.units.player
        -- 目標底邊相對框底的位移（同 ns.FollowSpan 的第三個回傳值；這裡不能叫它：Core/UnitFrame.lua 比 DB 晚載入）
        local function Bottom(follow)
            if not follow or follow == "none" then return nil end
            local els = type(pdb.elements) == "table" and pdb.elements or {}
            local dels = d.units.player.elements
            local fh = tonumber(type(pdb.frame) == "table" and pdb.frame.h) or d.units.player.frame.h
            local function Bar(name)
                local e, de = els[name], dels[name]
                if type(e) ~= "table" or e.enabled == false then return nil end
                local w = tonumber(e.w) or (de and de.w) or 0
                if w <= 0 then return nil end
                return (tonumber(e.y) or (de and de.y) or 0) - (tonumber(e.h) or (de and de.h) or 0) + fh
            end
            if follow == "mpbar" then
                local b = Bar("mpbar")
                if b then return b end
                follow = "hpbar"
            end
            if follow == "hpbar" then
                local b = Bar("hpbar")
                if b then return b end
            end
            return 0
        end
        local function Convert(t, oldDefault, newDefault)
            if type(t) ~= "table" then return end
            local b = Bottom(t.follow)
            if not b then return end
            local y = tonumber(t.y)
            if y == nil or y == oldDefault then
                t.y = newDefault
            else
                t.y = y - b
            end
        end
        local els = type(units.player) == "table" and units.player.elements
        if type(els) == "table" then
            Convert(els.manabar, -6, 2)
            Convert(els.classpower, -14, -6)
        end
        Convert(type(units.totem) == "table" and units.totem.frame, -25, -17)
    end,

    -- v27（2026-11-30）：**所有**有施法條的單位（玩家／目標／專注目標／寵物／首領／隊伍），時間格式預設
    -- 「已過 / 總長」→「剩餘 / 總長」（使用者定案：唱法時要看的是還剩多久）。值閘：只動還等於舊預設的。
    -- ⚠ 這條發佈過兩版：第一版（364e4d032）只有前三個單位，同一天使用者要求把後三個也併進 v27。
    --   在那幾分鐘內更新並登入過的存檔，後三個單位不會被補到（版本閘已經過了）——使用者知情。
    [27] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, key in ipairs({ "player", "target", "focus", "pet", "boss", "party" }) do
            local els = type(units[key]) == "table" and units[key].elements
            local cb = type(els) == "table" and els.castbar
            if type(cb) == "table" and cb.timeFormat == "elapsedTotal" then
                cb.timeFormat = "remainTotal"
            end
        end
    end,

    -- v28（2026-11-30）：寵物框下方的增益列，跟框底的間距 1 → 4（使用者回報：層數的數字頂緣高出圖示 4，
    -- 留 1 會壓在框體上；目標框留的就是 4）。三種樣式都改了，舊值都是「-(框高 + 1)」：
    -- 經典 -51（框高 50）、精簡條 -28（27）、頭像卡 -37（36）⇒ 值閘照存檔裡**現在的框高**算，
    -- 只動還等於舊值的那一格（自己調過 y 或框高的不碰）。缺欄位拿經典預設補（框高 50、y 交給 MergeDefaults）。
    [28] = function(profile)
        local units = profile.units
        local pet = type(units) == "table" and units.pet
        if type(pet) ~= "table" then return end
        local buffs = type(pet.elements) == "table" and pet.elements.buffs
        if type(buffs) ~= "table" or buffs.y == nil then return end
        local h = tonumber(type(pet.frame) == "table" and pet.frame.h) or 50
        if buffs.y == -(h + 1) then buffs.y = -(h + 4) end
    end,

    -- v29（2026-11-30）：寵物框也可以貼在玩家框上（使用者要求：寵物的框架分頁沒有錨定選項）。
    -- 做法同 v23：照現在兩個框的位置換算等價的貼法，畫面位置不變；離玩家框超過 ANCHOR_MAX_GAP 的
    -- 換算結果是 on = false（維持各走各的，選項照樣出現、可以自己打開）。
    -- 已經有 anchor 表的（套了頭像卡的寵物框，樣式自己帶，見 Core/Styles.lua 的 STYLE_ANCHOR）不動。
    [29] = function(profile)
        MigrateAnchors(profile, { pet = "player" })
    end,

    -- v30（2026-11-30）：錨定改成任意兩個點（使用者定案：每個單位都能選貼哪個框、用雙九宮格選點）。
    --   frame.anchor 的 side（四側）→ point／relPoint，無損：DB.LEGACY_SIDES 就是舊版執行期用的那四組點，
    --   x／y 不變 ⇒ 畫面位置一模一樣。frame.point／relPoint（不錨定時貼畫面的哪一點）交給 MergeDefaults 補 CENTER，
    --   等於以前的行為，這裡不必寫。
    --   寵物框值閘：貼法還是舊預設（左側、x −10、y 0）或舊頭像卡那份（左側、x −10、y −4）的，
    --   換成新的 DB.PET_ANCHOR（右緣中點貼左緣中點 ⇒ 垂直置中）。經典樣式兩框等高，位置不變；
    --   精簡條／頭像卡寵物框比玩家框矮，會從頂緣對齊變成置中（這正是要改的）。玩家拖過、關掉、換過目標的不碰。
    --   不是表的 anchor（舊版不該出現，防呆）不碰。冪等：已經沒有 side 的表跳過轉換，值閘比的是轉換後的點。
    [30] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local a = type(udb) == "table" and type(udb.frame) == "table" and udb.frame.anchor
            if type(a) == "table" and a.side ~= nil then
                local pts = V30_SIDES[a.side] or V30_SIDES.RIGHT
                if a.point == nil then a.point = pts[1] end
                if a.relPoint == nil then a.relPoint = pts[2] end
                a.side = nil
            end
        end
        local pet = type(units.pet) == "table" and type(units.pet.frame) == "table" and units.pet.frame.anchor
        if type(pet) == "table" and pet.on and pet.to == "player"
                and pet.point == "TOPRIGHT" and pet.relPoint == "TOPLEFT"
                and tonumber(pet.x) == -10 and (tonumber(pet.y) == 0 or tonumber(pet.y) == -4) then
            for k, v in pairs(V30_PET_ANCHOR) do pet[k] = v end
        end
    end,

    -- v31（2026-12-01）：選取邊框／滑鼠高亮改畫在框體外、驅散高亮改成框外光暈
    --（見 Core/UnitFrame.lua 的 HIGHLIGHT_LEVEL 上面那段；施法條回到覆蓋層、用層級蓋住文字）。
    --   * global.dispelHighlightSize（框內邊框的粗細）不再使用 ⇒ 刪掉；新的 dispelGlowSize 交給 MergeDefaults 補。
    --     意義換了（粗細 1～4 → 光暈寬度），不換算，一律從新預設開始。
    --   * 首領施法條跟框體的縫 1 → 2：2px 的選取邊框往外長之後要放得下。
    --     值閘：經典 y == -24（框高 32）、其餘樣式 y == -(框高 + 1)（Core/Styles/Assemble.lua 的 BossFix），
    --     都只往下挪 1；自己調過 y 或框高的不碰。
    [31] = function(profile)
        if type(profile.global) == "table" then profile.global.dispelHighlightSize = nil end
        local units = profile.units
        local boss = type(units) == "table" and units.boss
        local els = type(boss) == "table" and boss.elements
        local cb = type(els) == "table" and els.castbar
        if type(cb) ~= "table" or type(cb.y) ~= "number" then return end
        local h = tonumber(type(boss.frame) == "table" and boss.frame.h)
        if cb.y == -24 and (h == nil or h == 32) then
            cb.y = -25
        elseif h and cb.y == -(h + 1) then
            cb.y = -(h + 2)
        end
    end,

    -- v32（2026-12-01）：掛牌樣式的名牌與「%」小籤層級 10 → 17，唱法時留在施法條上面
    --（使用者定案；施法條 v31 起回到覆蓋層 12、子框到 16，文字 10 會被它蓋住）。
    -- 只動套用中的樣式是掛牌（udb.style，Core/Styles/Assemble.lua 套用時寫的）的單位；值閘：有底板、
    -- pattern 是名字（框層文字）或百分比（血條文字）、層級還是 10。
    [32] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local function Raise(list, pattern)
            if type(list) ~= "table" then return end
            for _, t in ipairs(list) do
                if type(t) == "table" and t.box and t.pattern == pattern and (t.level == nil or t.level == 10) then
                    t.level = 17
                end
            end
        end
        for _, udb in pairs(units) do
            if type(udb) == "table" and udb.style == "plaque" and type(udb.elements) == "table" then
                Raise(udb.elements.texts, "[name]")
                local hp = udb.elements.hpbar
                if type(hp) == "table" then Raise(hp.texts, "[perchp]%") end
            end
        end
    end,

    -- v33（2026-12-01）：兩款剛發佈的形狀樣式改了版面，已套用的存檔補上（值閘：只動還是舊值的欄位）。
    --   膠囊（pill）：血條不再伸進頭像底下（使用者回報：殘血看起來是空的、滑鼠框從頭像上劃過）。
    --     左緣 28（大框）／20（窄框、隊伍）→ 50／36，寬照右緣不動扣回去（192 → 170、130 → 114、140 → 124）；
    --     頭像在右的框血條本來就從 0 起，只改寬。目前血量（大框）的文字 x ±24 → ±8（讓開圓頭）。頭像層級 5 → 3。
    --   像素（pixel）：頭像圖往內縮一格（inset ＝ 像素框粗細），斜面亮線才不會被頭像蓋掉。
    [33] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local PILL = { [220] = { old = 28, new = 50, w = 192 }, [150] = { old = 20, new = 36, w = 130 },
                       [160] = { old = 20, new = 36, w = 140 } }
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            if type(els) == "table" and udb.style == "pill" then
                local W = type(udb.frame) == "table" and tonumber(udb.frame.w)
                local rule = W and PILL[W]
                local hp = els.hpbar
                if rule and type(hp) == "table" and hp.w == rule.w and (hp.x == rule.old or hp.x == 0) then
                    local d = rule.new - rule.old
                    if hp.x == rule.old then hp.x = rule.new end
                    hp.w = rule.w - d
                    for _, t in ipairs(type(hp.texts) == "table" and hp.texts or {}) do
                        if type(t) == "table" and t.pattern == "[curhp]" and (t.x == 24 or t.x == -24) then
                            t.x = t.x > 0 and 8 or -8
                        end
                    end
                end
                local p = els.portrait
                if type(p) == "table" and p.shape == "circle" and p.level == 5 then p.level = 3 end
            elseif type(els) == "table" and udb.style == "pixel" then
                local p = els.portrait
                if type(p) == "table" and p.ring == "pixel" and (p.inset == nil or p.inset == 0) then
                    p.inset = tonumber(p.ringWidth) or 2
                end
            end
        end
    end,

    -- v34（2026-12-01）：膠囊、水彩的施法條改成兩端圓頭、浮在名字那一行上方（寵物、隊伍只蓋名字那一行），
    -- 位置是使用者指定的，已套用這兩款的單位也要跟上（使用者要求遷移）。排法見 Core/Styles.lua 的 Styles.RoundCastbar。
    -- 只動套用中的樣式是這兩款的單位（udb.style），新的值照上面的 V34_NEW（原本是當下叫 Styles.Build 拿、跟重新套用一模一樣；
    -- 2026-12-07 凍成常數，結果不變）：
    --   施法條：值閘＝矩形還是 v33 時樣式給的那個（下表 OLD）⇒ 位置、大小、形狀、填充透明度、火花、陰影、外框，
    --     以及圖示／法術名／秒數／施法目標的位置、大小、對齊。開關、底色、上色（保留清單那幾個）與文字的顏色、字型旗標不碰。
    --     首領的矩形沒變（施法條本來就在框下方），只補形狀、圓形圖示與秒數讓開圓頭。
    --   減益列（玩家、目標）：還在預設的 (0, 4) ⇒ 讓到施法條之上（新版給的 x／y）。
    --   團標（膠囊的玩家、目標）：x 還是 31／169 ⇒ 新版讓開施法條左緣的 28／172。
    [34] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        -- [樣式][單位] ＝ v33 時樣式給的施法條矩形 { x, y, w, h }（離線從舊版 Styles.Build 量的）
        local OLD = {
            pill = { player = { 50, -2, 170, 40 }, target = { 0, -2, 170, 40 }, focus = { 0, 16, 150, 14 },
                     pet = { 36, 0, 114, 30 }, party = { 36, 0, 124, 30 }, boss = { 0, -48, 170, 14 } },
            watercolor = { player = { 52, -3, 162, 37 }, target = { 6, -3, 162, 37 }, focus = { 0, 16, 150, 14 },
                           pet = { 6, -1, 108, 28 }, party = { 36, -1, 118, 28 }, boss = { 6, -48, 162, 14 } },
        }
        local OLD_RAID_X = { player = 31, target = 169 }
        local CB_KEYS = { "x", "y", "w", "h", "shape", "barAlpha", "showSpark", "shadow", "outline", "outlineColor" }
        local PART_KEYS = { "x", "y", "w", "h", "size", "justifyH", "justifyV", "shape", "ringWidth" }
        local function Copy(dst, src, keys)
            for _, k in ipairs(keys) do
                local v = src[k]
                if type(v) == "table" then v = MiliUIDB.DeepCopy(v) end
                dst[k] = v
            end
        end
        for unitKey, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local old = type(els) == "table" and OLD[udb.style] and OLD[udb.style][unitKey]
            local new = old and V34_NEW[udb.style][unitKey]
            if type(new) == "table" then
                local cb = els.castbar
                if type(cb) == "table" and cb.x == old[1] and cb.y == old[2] and cb.w == old[3] and cb.h == old[4] then
                    Copy(cb, new.castbar, CB_KEYS)
                    for _, part in ipairs({ "icon", "spell", "time", "castTarget" }) do
                        if type(cb[part]) ~= "table" then cb[part] = {} end
                        Copy(cb[part], new[part], PART_KEYS)
                    end
                end
                if unitKey == "player" or unitKey == "target" then
                    local d, nd = els.debuffs, new.debuffs
                    if type(d) == "table" and type(nd) == "table" and d.y == 4 and (d.x == nil or d.x == 0) then
                        d.x, d.y = nd.x, nd.y
                    end
                    local rt = udb.style == "pill" and type(els.icons) == "table" and els.icons.raidtarget
                    if type(rt) == "table" and new.raidtargetX ~= nil and rt.x == OLD_RAID_X[unitKey] then
                        rt.x = new.raidtargetX
                    end
                end
            end
        end
    end,

    -- v35（2026-12-02）：頭像「拿不到就退 2D」（portrait.fallback2D）預設改成開——12.1 副本小怪拿不到 3D 模型時改畫 2D，
    -- 不再空著（使用者：「用到 3D 頭像的樣式都要勾選，全部統一勾選也不是不行」，並同意遷移）。
    -- 已存的設定檔裡是 false 的一律改成 true：以前的預設就是 false，存檔分不出「沒動過」與「刻意關掉」，使用者選了全部打開。
    -- nil 不用管（MergeDefaults 會補新的預設 true）。頭像是 2D 模式時這個開關本來就不作用，全開沒有副作用
    [35] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, udb in pairs(units) do
            local els = type(udb) == "table" and udb.elements
            local p = type(els) == "table" and els.portrait
            if type(p) == "table" and p.fallback2D == false then p.fallback2D = true end
        end
    end,

    -- v36（2026-12-02）：鬥陣特攻（六角頭像，ow2）的大框（玩家／目標／首領）加百分比
    --（使用者要求，並指定要遷移：「ow 的都預設開啟」）。浮空款在數字那一行的右端（血條的文字）、底板款在名牌右端
    --（框層文字兩條：數字＋「%」，名牌的右內距跟著讓開）。窄框與隊伍的百分比本來就在名牌上、矩形頭像那一款（ow）
    -- 的大數字本來就是百分比，都不用動。
    -- 只動套用中的樣式是 ow2 的單位（udb.style）；新條目照上面的 V36_PCT（浮空／底板照 styleOpts；原本是當下叫 Styles.Build 拿、
    -- 跟重新套用一模一樣，2026-12-07 凍成常數，結果不變）、接在各自清單的最後面（不動既有條目的順序）。
    -- 值閘：三個文字清單（框層／血條／能量條）裡已經有任何 [perchp] 就整個單位不動——玩家自己加過一條的照他的，不疊第二條。
    --   名牌的右內距只在還是樣式給的舊值（比新值小）時才改。
    -- 冪等：加完之後就有 [perchp] 了。
    [36] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local function IsPct(t)
            return type(t) == "table" and type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) ~= nil
        end
        local function HasPct(list)
            for _, t in ipairs(type(list) == "table" and list or {}) do
                if IsPct(t) then return true end
            end
            return false
        end
        local function IsPlate(t)
            return type(t) == "table" and t.box and t.boxStyle == "chip" and type(t.pattern) == "string"
                and t.pattern:find("[name", 1, true) ~= nil
        end
        -- 新版的百分比條目（V36_PCT 裡已經挑好的：[perchp]，以及緊跟在它後面的那條「%」）接到存檔的清單後面；回傳有沒有加
        local function Append(dst, src)
            local added = false
            for _, t in ipairs(type(src) == "table" and src or {}) do
                dst[#dst + 1] = MiliUIDB.DeepCopy(t)
                added = true
            end
            return added
        end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            if type(hp) == "table" and not (HasPct(els.texts) or HasPct(hp.texts)
                    or HasPct(type(els.mpbar) == "table" and els.mpbar.texts)) then
                local opts = type(udb.styleOpts) == "table" and udb.styleOpts or {}
                local new = V36_PCT[unitKey][opts.variant == "panel" and "panel" or "float"]
                if type(hp.texts) ~= "table" then hp.texts = {} end
                Append(hp.texts, new.hpbar)
                if type(els.texts) ~= "table" then els.texts = {} end
                if Append(els.texts, new.texts) then
                    -- 百分比放到名牌上了 ⇒ 名字讓開它（新版名牌的右內距）
                    local npad = new.plateR
                    for _, t in ipairs(els.texts) do
                        if IsPlate(t) and npad and (tonumber(t.boxPadR) or 0) < npad then t.boxPadR = npad end
                    end
                end
            end
        end
    end,

    -- v37（2026-12-04）：鬥陣特攻（六角頭像，ow2）大框（玩家／目標／首領）數字那一行的兩條小字各縮 1 號——
    -- 「 / [maxhp]」10 ⇒ 9、右端的「[perchp]%」11 ⇒ 10（使用者實機截圖：「/ 100萬100%」兩條相碰，要求改預設值並遷移）。
    -- 兩條都是 justifyV BOTTOM、文字框照字級算（Styles 的 OwHex.Row：框高 ＝ 1.35 × 字級、下緣 ＝ 基線 ＋ 0.2 × 字級）⇒
    --   字級少 d：框高少 1.35d、y（相對血條頂，正的往上）少 1.15d，基線不動；百分比靠右對齊、框寬跟字級等比例，右緣不動。
    -- 用存檔自己的值加減（不從 Styles.Build 拿）⇒ 玩家挪過位置的照他的位置縮。
    -- 值閘：只動套用中樣式是 ow2 的單位、pattern 一字不差、字級還是樣式給的舊值的那一條；改過字級的不動。冪等（改完字級就不符了）
    [37] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        local function Shrink(t, from, to, right)
            if tonumber(t.size) ~= from then return end
            local d = from - to
            t.size = to
            if tonumber(t.h) then t.h = t.h - 1.35 * d end
            if tonumber(t.y) then t.y = t.y - 1.15 * d end
            if right and tonumber(t.w) then
                local nw = t.w * to / from
                if tonumber(t.x) then t.x = t.x + (t.w - nw) end
                t.w = nw
            end
        end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.justifyV == "BOTTOM" then
                    if t.pattern == " / [maxhp]" then Shrink(t, 10, 9, false)
                    elseif t.pattern == "[perchp]%" and t.justifyH == "RIGHT" then Shrink(t, 11, 10, true) end
                end
            end
        end
    end,

    -- v38（2026-12-04）：同一條百分比（ow2 大框數字那一行右端的「[perchp]%」）再往右挪 2（使用者指定；千萬級的最大血量
    -- 只隔 2.4，挪完 4.4）。v37 已經推上 master，所以另開一版。x 直接 ＋2（相對位移）⇒ 玩家挪過位置的照他的位置再挪 2。
    -- 值閘：樣式是 ow2、pattern 一字不差、靠右＋BOTTOM、字級是 v37 之後的 10（改過字級的 v37 沒動、這裡也不動）。
    -- 只靠版本號保證跑一次（值上分不出挪過沒有）
    [38] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.pattern == "[perchp]%" and t.justifyH == "RIGHT" and t.justifyV == "BOTTOM"
                        and tonumber(t.size) == 10 and tonumber(t.x) then
                    t.x = t.x + 2
                end
            end
        end
    end,

    -- v39（2026-12-04）：同一行定案（使用者看出圖選的）——右端的「[perchp]%」10 ⇒ 11 號、「 / [maxhp]」往大數字靠 3
    -- （文字框左緣 −3、寬 ＋3，右緣不動）。百分比的換算同 v37 反過來：框高 ＋1.35、y ＋1.15、框寬等比例、右緣不動。
    -- 一樣用存檔自己的值加減（玩家挪過的照他的位置）。
    -- 值閘：樣式是 ow2、pattern 一字不差、對齊沒改、字級還是 v37 之後的值（百分比 10、最大血量 9）；改過字級的不動。
    -- 百分比改完字級就不符了（冪等）；最大血量那條值上分不出挪過沒有，靠版本號保證只跑一次（同 v38）
    [39] = function(profile)
        local units = profile.units
        if type(units) ~= "table" then return end
        for _, unitKey in ipairs({ "player", "target", "boss" }) do
            local udb = units[unitKey]
            local els = type(udb) == "table" and udb.style == "ow2" and udb.elements
            local hp = type(els) == "table" and els.hpbar
            for _, t in ipairs(type(hp) == "table" and type(hp.texts) == "table" and hp.texts or {}) do
                if type(t) == "table" and t.justifyV == "BOTTOM" then
                    if t.pattern == "[perchp]%" and t.justifyH == "RIGHT" and tonumber(t.size) == 10 then
                        t.size = 11
                        if tonumber(t.h) then t.h = t.h + 1.35 end
                        if tonumber(t.y) then t.y = t.y + 1.15 end
                        if tonumber(t.w) then
                            local nw = t.w * 11 / 10
                            if tonumber(t.x) then t.x = t.x - (nw - t.w) end
                            t.w = nw
                        end
                    elseif t.pattern == " / [maxhp]" and t.justifyH == "LEFT" and tonumber(t.size) == 9
                            and tonumber(t.x) then
                        t.x = t.x - 3
                        if tonumber(t.w) then t.w = t.w + 3 end
                    end
                end
            end
        end
    end,

    -- v40（2026-12-04，使用者定案＋同意遷移）：隊伍框的增益列預設「關、重大減傷」→「開、全部、只看自己放的」。
    -- 值閘：三個欄位都還是舊預設（enabled == false、filterMode == "bigdef"、onlyMine 沒設過）才整組換新。
    -- 動過任何一個的不碰——但 onlyMine 是這版才有預設值的鍵，舊存檔裡是 nil，不處理的話 MergeDefaults
    -- 會把它補成 true（等於替調過的人打開「只看自己的」）⇒ 明寫成 false，維持他原本看到的樣子。
    [40] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local b = type(party) == "table" and type(party.elements) == "table" and party.elements.buffs
        if type(b) ~= "table" then return end
        if b.enabled == false and b.filterMode == "bigdef" and b.onlyMine == nil then
            b.enabled, b.filterMode, b.onlyMine = true, "all", true
        elseif b.onlyMine == nil then
            b.onlyMine = false
        end
    end,

    -- v41（2026-12-05，使用者定案＋要求遷移）：全新預設的樣式從經典改成鬥陣特攻（六角頭像）＋施法條不重疊
    -- （Styles.FRESH_STYLE），「之前沒自己改過的」舊設定檔也換過去。判定與換法在 Core/Styles/Assemble.lua 的
    -- Styles.AdoptFresh：只看長相、整份一起判、位置／顏色／開關／光環過濾照留。這步不是值閘型——
    -- 餵它「還是原廠經典」的設定檔本來就會整份換掉。
    -- ⚠ 這步**刻意跟著現行樣式走**（叫現行的 Styles.AdoptFresh，沒有凍成常數；2026-12-07 拆檔時評估過）：
    --   它拿每個單位的整份設定表跟「經典的原樣」（DB.BuildDefaults 加上經典樣式，三種選項）逐格比，比中了就整份換成
    --   Styles.FRESH_STYLE 現在 Build 出來的十二個單位 ⇒ 要凍等於把經典與鬥陣特攻（六角頭像）兩款樣式的整份輸出
    --   （連同全部預設值）複製一份進這支檔，幾千格數字，而且之後預設值每補一個鍵都要跟著改。
    --   代價：日後改經典的版面數字、預設值、保留清單（PRESERVE）、FRESH_STYLE 或六角頭像那款的數字，舊存檔跑到這步的
    --   判斷與換上去的長相都會跟著變（換上去的是「當下的全新預設」，這也是這步本來的語意）。
    [41] = function(profile)
        if ns.Styles and ns.Styles.AdoptFresh then ns.Styles.AdoptFresh(profile.units) end
    end,

    -- v42（2026-12-06，使用者同意遷移）：隊伍框新增「重要減益」（預設開、位置就是原本減益列的位置），
    -- 減益列改成預設關。還是原廠的減益列跟著關掉，免得同一個減益在兩排各出現一次。
    -- 值閘（全部成立才關）：開著、過濾「首領與職責」、沒勾只看自己的、白名單空、黑名單就是原廠的疲勞名單，
    -- 而且 x／y／w／h／maxCount／perRow／growth 等於「這個單位樣式基準裡的減益列」（udb.styleBase，見
    -- Core/Styles/Rebase.lua）；有樣式卻還沒有基準的舊存檔照那款樣式查一份（PARTY_DEBUFFS_V42，2026-12-07 凍結；以前是當下叫 Styles.Base 現算）；沒套過樣式的比 v41 的原廠預設值。
    -- 缺的鍵算原廠（之後 MergeDefaults 補進來的就是原廠值）。動過任何一項 ⇒ 不動（兩排都顯示是玩家接受的結果）。
    -- 位置以外的新元件不用寫：重要減益的鍵由 MergeDefaults 補（套過樣式的，啟用設定檔時 Styles.Rebase 先照樣式擺好位置）
    [42] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local els = type(party) == "table" and type(party.elements) == "table" and party.elements
        local d = els and els.debuffs
        if type(d) ~= "table" then return end
        if d.enabled == true and PartyDebuffsStock(party, d) then
            d.enabled = false
            return
        end
        -- 動過的（含自己把減益列關掉的）：減益列原封不動，而重要減益預設就落在減益列的位置上
        -- ⇒ 兩排會疊在同一個地方。所以這種存檔的重要減益先關著，玩家要用再自己開（與挪位置）。
        -- 只寫 enabled：其餘的鍵由 Styles.Rebase（套過樣式的照樣式擺）與 MergeDefaults 補
        if type(els.important) ~= "table" then els.important = {} end
        if els.important.enabled == nil then els.important.enabled = false end
    end,

    -- v43（2026-12-07，使用者同意遷移）：隊伍框減益列的篩選預設從「首領與職責」改成「全部」。
    -- v42 起那一類由重要減益顯示、減益列又預設「不重複顯示重要減益」⇒ 篩選還停在「首領與職責」的減益列打開就是空的。
    -- 值閘：篩選還是舊預設、沒關掉「不重複顯示」、重要減益沒被關掉（v42 對動過減益列的存檔會把它關著——
    -- 那種存檔的減益列照玩家原本的樣子，不碰）。
    [43] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local els = type(party) == "table" and type(party.elements) == "table" and party.elements
        local d = els and els.debuffs
        if type(d) ~= "table" or d.filterMode ~= "bossrole" or d.excludeImportant == false then return end
        if type(els.important) == "table" and els.important.enabled == false then return end
        d.filterMode = "all"
    end,

    -- v44（2026-12-07，使用者同意遷移）：隊伍框增益列的篩選預設從「全部」改成「團隊框增益」（RAID_IN_COMBAT，
    -- 見 Elements/Auras.lua 的 FILTER_MODES）——配「只顯示我上的」就只剩補師要看的那幾顆，長效團隊增益不再佔位置。
    -- 值閘（還是 v40 的預設才換）：篩選「全部」、勾著只看自己放的、白名單與黑名單都沒有打勾的 ID。動過任一項 ⇒ 不動。
    [44] = function(profile)
        local party = type(profile.units) == "table" and profile.units.party
        local b = type(party) == "table" and type(party.elements) == "table" and party.elements.buffs
        if type(b) ~= "table" or b.filterMode ~= "all" or b.onlyMine ~= true then return end
        for _, key in ipairs({ "whitelist", "blacklist" }) do
            local list = b[key]
            if list ~= nil then
                if type(list) ~= "table" then return end
                for _, on in pairs(list) do
                    if on then return end
                end
            end
        end
        b.filterMode = "raidcombat"
    end,
}

-- 把一份設定檔從 fromVersion 補到目前版本。fromVersion 認不出來就當最舊的（1）跑全套。
-- 每步各自 pcall（共用層 MiliUIDB.Migrate），炸掉的那步略過、其他步照跑。
-- 錯誤不彈視窗（玩家處理不了，而且設定檔多的話登入時一份一次），但**記進 ns.errors**，`/muf debug` 看得到——
-- 以前給的是空函式，某一步在某種存檔上炸掉的話誰都不會知道，症狀只剩「改了預設值卻沒生效」。
-- 離線測試（Tests/Migration_test.lua）靠同一張表確認整條鏈沒有任何一步拋錯。
local function RecordStepError(version, err)
    ns.errors = ns.errors or {}
    tinsert(ns.errors, ("DB 遷移 v%s 失敗：%s"):format(tostring(version), tostring(err)))
end
function DB.MigrateProfile(profile, fromVersion)
    if type(profile) ~= "table" then return end
    MiliUIDB.Migrate(profile, PROFILE_MIGRATIONS, tonumber(fromVersion) or 1, ns.DB_VERSION, RecordStepError)
end

-- 帳號層＋設定檔層的遷移。DB.Init 的版本閘（MiliUIDB.Versioned）只在存檔版本較舊時叫這支：
-- from ＝ 存檔的 schemaVersion，seen ＝ max(from, schemaVersionSeen)。
function DB.Migrate(db, from, seen)
    -- 帳號層：v2 單一帳號設定 → 具名設定檔。舊 SV 的 global/units 直接搬進「預設」。
    if from < 2 then
        if db.global or db.units then
            db.profiles = db.profiles or {}
            db.profiles[DB.DEFAULT_PROFILE] = { global = db.global, units = db.units }
            db.global, db.units = nil, nil
        end
    end

    -- 設定檔層：每一份都補到目前版本。
    -- ⚠ 起點取 max(目前版本, 曾經看過的最高版本)。跑過新版又退版、之後再升回來時，
    -- 那幾步遷移已經在這份 SV 上生效過了 —— 再跑一次會把使用者在新版刻意調回去的
    -- 值又改掉（值閘只認「還等於舊預設」，認不出「使用者剛剛才改回舊預設的樣子」）。
    -- seen 由 MiliUIDB.Versioned 算好傳進來。
    for _, profile in pairs(db.profiles or {}) do
        DB.MigrateProfile(profile, seen)
    end
end
