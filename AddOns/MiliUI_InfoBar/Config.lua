local addonName, ns = ...

-- 永恆版（WoW Forever，遊戲型別 camelot）：WOW_PROJECT_CAMELOT 只在永恆載入時才定義，
-- 正式服是 nil。詳見 .claude/notes/wow-forever-vs-retail-api.md
ns.IS_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (WOW_PROJECT_FOREVER ~= nil and WOW_PROJECT_ID == WOW_PROJECT_FOREVER) or false

----------------------------------------------------------------------
-- Localization (shared across all files)
----------------------------------------------------------------------
ns.L = LibStub("AceLocale-3.0"):GetLocale("MiliUI_InfoBar")

ns.VERSION      = C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"
ns.PREFIX_COLOR = "|cff00FFFF"

-- 設定分頁的 callback 派送用（Libs/Callbacks.lua 的 xpcall 處理器）。
-- 訂閱者之間不能連坐，但也不能變成黑洞——照常轉給全域 errorhandler。
function ns.ReportError(err)
    local handler = geterrorhandler()
    if handler then handler(err) end
end

----------------------------------------------------------------------
-- Locale-aware font（條上的文字與微型按鈕的字母備援共用）
----------------------------------------------------------------------
-- 暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
ns.LOCALE_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- 內建字型清單（BUILTIN_FONTS）的存檔值是拉丁客戶端的路徑。ruRU 客戶端這幾支沒有西里爾字母，
-- 解析時換成暴雪在俄文客戶端用的 _CYR 版（Arial Narrow 本身就有西里爾，不用換）。
-- 只換「畫的那一刻」、存檔值不動：下拉的選中項照舊對得上，存檔同步到別的語系也還是原本那支
local CYR_FONTS = GetLocale() == "ruRU" and {
    ["fonts\\frizqt__.ttf"] = "Fonts\\FRIZQT___CYR.TTF",
    ["fonts\\skurri.ttf"]   = "Fonts\\SKURRI_CYR.TTF",
    ["fonts\\morpheus.ttf"] = "Fonts\\MORPHEUS_CYR.TTF",
} or nil
local function ClientFontPath(path)
    return CYR_FONTS and CYR_FONTS[(path:lower():gsub("/", "\\"))] or path
end

----------------------------------------------------------------------
-- 條上文字的字型與描邊（玩家可選；滑過面板跟著用同一支字型）
--
-- db.font：""＝在地化字型；含路徑分隔符的是內建字型路徑；其餘是 LibSharedMedia 名稱。
-- 微型按鈕的字母備援、彈窗這些不是「條上的字」，照舊用 LOCALE_FONT。
----------------------------------------------------------------------
local function LSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

-- 只快取查到的：註冊字型的插件可能比我們晚載入，記了 nil 就永遠退成預設
local fontCache = {}

function ns.FontPath()
    local token = ns.GetDB and ns.GetDB().font
    if type(token) ~= "string" or token == "" then return ns.LOCALE_FONT end
    if token:find("[\\/]") then return ClientFontPath(token) end
    local cached = fontCache[token]
    if cached then return cached end
    local lsm = LSM()
    local path = lsm and lsm:Fetch("font", token, true)
    if path then
        fontCache[token] = path
        return path
    end
    return ns.LOCALE_FONT
end

-- 描邊選項：跟 MiliUI_CooldownManager 同一套五選一（值就是 SetFont 的 flags）
ns.OUTLINE_ITEMS = {
    { text = ns.L["OUTLINE_NONE"],       value = "" },
    { text = ns.L["OUTLINE_NORMAL"],     value = "OUTLINE" },
    { text = ns.L["OUTLINE_THICK"],      value = "THICKOUTLINE" },
    -- 單色＝關掉反鋸齒：像素字體用（一般字型選了邊緣會有鋸齒）
    { text = ns.L["OUTLINE_MONO"],       value = "MONOCHROME,OUTLINE" },
    { text = ns.L["OUTLINE_MONO_THICK"], value = "MONOCHROME,THICKOUTLINE" },
}
local OUTLINE_VALID = {}
for _, it in ipairs(ns.OUTLINE_ITEMS) do OUTLINE_VALID[it.value] = true end

function ns.FontFlags()
    local o = ns.GetDB and ns.GetDB().outline
    return (type(o) == "string" and OUTLINE_VALID[o]) and o or ""
end

-- 設定頁的字型清單。⚠ 一定要是函式：LibSharedMedia 可能比我們晚載入，
-- 開分頁那一刻才求值才列得全。
local BUILTIN_FONTS = {
    { text = "Friz Quadrata", value = "Fonts\\FRIZQT__.TTF" },
    { text = "Arial Narrow",  value = "Fonts\\ARIALN.TTF" },
    { text = "Skurri",        value = "Fonts\\skurri.TTF" },
    { text = "Morpheus",      value = "Fonts\\MORPHEUS.TTF" },
}

function ns.FontItems()
    local items = { { text = ns.L["FONT_DEFAULT"], value = "" } }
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

----------------------------------------------------------------------
-- 區塊註冊表
--
-- 這張表同時決定：預設排序（order）、設定分頁的小節順序、以及語系 key
-- （L["BLOCK_<大寫 key>"]）。實作在 Core/Blocks.lua 與 Core/MicroMenu.lua，
-- 兩邊用 ns.Blocks[key] 對上。
--
-- poll 欄位只是宣告「這個區塊要輪詢」讓設定頁能標註成本，實際的輪詢
-- 項目由區塊自己在 Enable 時掛進 ns.Poll —— 沒有啟用中的輪詢區塊時
-- ticker 整支不存在（Metro 的行為）。
--
-- 外部插件掛進來的方塊（Core/Plugins.lua）在執行期接到這張表的尾巴，
-- key 一律帶 "ext_" 前綴，不會跟這裡的撞名。
----------------------------------------------------------------------
ns.BLOCK_DEFS = {
    { key = "ilvl",       order = 10,  enabled = true  },
    { key = "durability", order = 20,  enabled = true  },
    { key = "mounts",     order = 25,  enabled = false },
    { key = "micromenu",  order = 30,  enabled = true  },
    { key = "spec",       order = 40,  enabled = true  },
    { key = "lootspec",   order = 50,  enabled = true  },
    { key = "warband",    order = 55,  enabled = true  },
    { key = "readycheck", order = 57,  enabled = true  },
    { key = "gold",       order = 60,  enabled = false },
    { key = "clock",      order = 70,  enabled = false, poll = true },
    { key = "fps",        order = 80,  enabled = false, poll = true },
    { key = "ms",         order = 90,  enabled = false, poll = true },
    { key = "cpu",        order = 100, enabled = false, poll = true },
    { key = "mem",        order = 110, enabled = false, poll = true },
    { key = "location",   order = 120, enabled = false },
}

-- 永恆版：這兩塊的內容永恆一樣都沒有，整塊不進註冊表 ⇒ 不建實例、不進版面、
-- 「區塊」看板也不列（下面的存檔預設照這張表生，連存檔格都不會有）。
--   lootspec ＝ 擲骰天賦：永恆沒有專精，就沒有拾取專精。
--   warband  ＝ 戰隊資訊：方塊是鑰石、面板是大寶庫／探究懸賞圖／鍍金儲物箱／虛無之核，
--               永恆沒有 M+、大寶庫、探究。資料層 Core/Warband.lua 照跑（API 回空不會錯）。
-- 天賦（spec）留著：顯示主天賦樹名，見 Core/Blocks.lua。
if ns.IS_FOREVER then
    local FOREVER_SKIP = { lootspec = true, warband = true }
    for i = #ns.BLOCK_DEFS, 1, -1 do
        if FOREVER_SKIP[ns.BLOCK_DEFS[i].key] then table.remove(ns.BLOCK_DEFS, i) end
    end
end

----------------------------------------------------------------------
-- 配色 preset
--
-- ⚠ PACK_GRAY 要跟 MiliUI_DamageMeters（Core/DB.lua 的 DARK_BG）與聊天視窗
-- 是**同一個灰**——那邊的註解寫明了「並排時要是同一個灰，各寫各的日後會悄悄
-- 分岔」。改這個值之前先去看那邊。
--
-- preset 本身不存進 DB：存的只有 bgColor / edgeColor，設定頁的下拉是拿現在的
-- 顏色回頭比對出來的。這樣「選了 preset 再手動微調顏色」不會出現
-- 「下拉說是套組標準、顏色其實是別的」這種對不起來的狀態。
----------------------------------------------------------------------
local PACK_GRAY = 0x1A / 255   -- 0.102

ns.COLOR_PRESETS = {
    -- 跟套組其他視窗並排時同一個底：半透明，框線同色所以看不出框
    { id = "pack",  bg = { r = PACK_GRAY, g = PACK_GRAY, b = PACK_GRAY, a = 0.8 },
                    edge = { r = PACK_GRAY, g = PACK_GRAY, b = PACK_GRAY, a = 0.8 } },
    -- 不透明的純色底，遊戲畫面完全透不出來
    { id = "solid", bg = { r = 0.115, g = 0.115, b = 0.115, a = 1 },
                    edge = { r = 0.115, g = 0.115, b = 0.115, a = 1 } },
}

----------------------------------------------------------------------
-- SavedVariables defaults
----------------------------------------------------------------------
local blockDefaults = {}
for _, def in ipairs(ns.BLOCK_DEFS) do
    blockDefaults[def.key] = { enabled = def.enabled, order = def.order }
end
-- 延遲區塊放哪一條："world"（戰鬥／施法看這個）| "home"（聊天／拍賣）
blockDefaults.ms.source = "world"

ns.DB_DEFAULTS = {
    enabled      = true,
    -- x / y 刻意不放預設：nil = 玩家沒拖過，位置是畫面正上方置中
    -- （Core/Bar.lua 的 ApplyDefaultPosition）。MergeDefaults 只補 nil 欄位，
    -- 放了預設值反而把「沒拖過」這個狀態蓋掉。
    height       = 26,
    fontSize     = 12,
    font         = "",          -- ""＝在地化字型（見上面的 ns.FontPath）
    outline      = "",          -- SetFont flags，選項見 ns.OUTLINE_ITEMS；預設不描邊（條有底色）
    -- 停靠：貼在畫面上緣／下緣並填滿整寬（Core/Bar.lua 的 ApplyInset）。
    -- "none" = 自由擺放（預設）。dockPush = 停靠時把 UIParent 往內縮一條，
    -- 錨在那個邊的所有東西自動讓開；關掉就只是蓋在上面。
    dock         = "none",
    dockPush     = true,
    dockAlign    = "center",    -- 停靠時內容靠哪邊："center" | "left" | "right"
    blockGap     = 0,           -- 區塊間距；0 = 整條融成一長條（無間距也無隔線）
    -- 底色與框線色。預設＝上面 COLOR_PRESETS 的 pack，兩者同色＝看不出有框。
    -- 這兩格才是真正的設定值；「配色」下拉是從它們**推導**出來的，不另外存。
    bgColor      = { r = PACK_GRAY, g = PACK_GRAY, b = PACK_GRAY, a = 0.8 },
    edgeColor    = { r = PACK_GRAY, g = PACK_GRAY, b = PACK_GRAY, a = 0.8 },
    -- 文字強調色：數值那半的顏色（標籤那半固定是灰的）。
    -- "custom" 用 textColor，"class" 用玩家職業色。
    textColorMode = "custom",
    textColor     = { r = 1, g = 1, b = 1, a = 1 },
    iconStyle    = "mono",      -- "mono"（去飽和＋滑過職業色）| "blizzard"（官方彩色）
    hideBlizzard = true,        -- 用 secure hider 藏暴雪那排（只在 micromenu 區塊啟用時生效）
    blocks       = blockDefaults,
    -- 微型按鈕逐顆開關。商店與客服預設關：兩顆都不是「遊戲進行中需要一眼看到」
    -- 的東西，要用的人自己打開。
    micro = {
        char = true, prof = true, spell = true, ach = true, quest = true,
        guild = true, lfg = true, housing = true, pet = true, journal = true,
        menu = true, shop = false, help = false,
    },
    -- 戰隊資訊的記錄（Core/Warband.lua）。這是**資料**不是設定：
    -- ResetDB 會整包留著，migration 印記也在這裡（nil = 還沒查過 MiliUI_DB）。
    warband = {
        characters = {},
    },
    -- 戰隊表格的寶庫欄要看哪一軌（點那欄的表頭循環）：
    -- "total"（預設，已解鎖/總格數）| "raid" | "mplus" | "world"。
    -- ⚠ 刻意**不放進 db.warband**：那張表是資料、ResetDB 整包留著，模式是設定，
    --   放進去會變成「還原預設值」還原不掉。
    warbandVaultMode = "total",
    -- 坐騎（Core/Mounts.lua）。⚠ **只能有這兩格空表**：分類是有序陣列，
    -- 而 MergeDefaults 是遞迴合併、會按索引把陣列補回來——種子放這裡的話，
    -- 玩家刪掉第 2 個分類之後每次登入又會冒出來。種子改在 Mounts.lua 裡種，
    -- 用 profile.version 當印記。
    mounts = {
        shared = {},
        chars  = {},
    },
    -- 修裝。hidden 是修裝按鈕（Core/Repair.lua）：存「玩家把哪幾筆關掉了」，
    -- key 是 "kind:id" 字串、值恆為 true —— **預設全開**，所以這裡只要一張空表。
    -- 反過來存「要顯示哪些」的話，之後新增一個修裝道具就不會自己出現。
    -- auto／guild 是自動修裝（Core/AutoRepair.lua，2026-09-19 從本體搬過來）：
    -- 預設開，公會金庫預設關——花的是公會的錢，要不要用得由玩家自己說。
    -- 同一張表裡還會多一個 migration 印記（nil ＝ 還沒查過 MiliUI_DB），以及
    -- coreSync（上次登入本體在不在；本體在的時候 auto／guild 只是本體設定的鏡像）。
    repair = {
        hidden = {},
        auto   = true,
        guild  = false,
    },
    -- 確認倒數（Core/ReadyCheck.lua）。三顆鍵各自一個動作＋自己的倒數秒數，
    -- 預設沿用快捷聊天列那顆開怪鈕的配置（左：就位確認、中：5 秒、右：10 秒）。
    -- action = "none" | "readycheck" | "countdown" | "cancel"
    -- onlyInGroup = 平常不顯示，在隊伍／團隊裡才出現
    readycheck = {
        onlyInGroup = true,
        left   = { action = "readycheck", seconds = 10 },
        middle = { action = "countdown",  seconds = 5  },
        right  = { action = "countdown",  seconds = 10 },
    },
}

-- 永恆版多兩顆微型按鈕（法術書、Legacy；Core/MicroMenu.lua 的永恆按鈕組），預設開。
-- 沒放預設的話 db.micro 裡是 nil ＝ 被當成關掉，一進遊戲就看不到。
if ns.IS_FOREVER then
    ns.DB_DEFAULTS.micro.spellbook = true
    ns.DB_DEFAULTS.micro.legacy = true
end
