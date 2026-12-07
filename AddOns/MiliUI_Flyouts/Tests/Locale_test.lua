-- Locales/*.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Locale_test.lua
--
-- 檢查：每個語系檔在自己的客戶端載入得了、只在自己的客戶端生效、key 都是 zhTW 有的、
-- 格式符（%s %d）跟英文原句一致、|c 與 |r 配對、TOC 有列全部語系檔、esES 也守 esMX。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Locale_test")
local check, eq = T.check, T.eq

local LOCALES = { "zhTW", "zhCN", "koKR", "jaJP", "deDE", "frFR", "esES", "ruRU" }

local function LoadFor(clientLocale)
    local env = Env.WoW({ locale = clientLocale })
    local ns = Env.Load(env, { "Locales/Locale.lua" })
    local raw = {}
    -- 換成記錄寫入的表，才分得出「翻了」跟「退回 key」
    ns.L = setmetatable(raw, { __index = function(_, k) return k end })
    for _, loc in ipairs(LOCALES) do Env.Load(env, { "Locales/" .. loc .. ".lua" }, ns) end
    return raw, ns
end

local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end
local function specs(s)
    local out = {}
    for spec in s:gsub("%%%%", ""):gmatch("%%[%-%+ #0]*%d*%.?%d*[sdifgxXqc]") do out[#out + 1] = spec end
    return table.concat(out, ",")
end
local function pipes(s)
    local _, c = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    local _, r = s:gsub("|r", "")
    return c, r
end

-- 基準：zhTW
local base = LoadFor("zhTW")
check("zhTW 有翻譯", count(base) > 10)
eq("插件名稱", base["MiliUI Flyouts"], "米利的彈出快捷列")
for _, k in ipairs({ "Apply", "Okay", "Cancel", "Can't change settings during combat" }) do
    check("zhTW 有共用層契約 key " .. k, base[k] ~= nil)
end

-- enUS：不載入任何翻譯，查不到回 key
local en, enNS = LoadFor("enUS")
eq("enUS 沒有任何條目", count(en), 0)
eq("enUS 退回原句", enNS.L["MiliUI Flyouts"], "MiliUI Flyouts")

for _, loc in ipairs(LOCALES) do
    local t = LoadFor(loc)
    check(loc .. " 有條目", count(t) > 0)
    for k, v in pairs(t) do
        check(loc .. " 的 key 在 zhTW 也有：" .. k, base[k] ~= nil)
        eq(loc .. " 格式符與原句一致：" .. k, specs(v), specs(k))
        local c, r = pipes(v)
        eq(loc .. " |c 與 |r 配對：" .. k, c, r)
        check(loc .. " 譯文不是空字串：" .. k, type(v) == "string" and v ~= "")
    end
    for k in pairs(base) do
        check(loc .. " 沒漏翻：" .. k, t[k] ~= nil)
    end
end

-- 檔案守衛：deDE 客戶端只吃 deDE 的
local de = LoadFor("deDE")
eq("deDE 只用德文", de["Cancel"], "Abbrechen")
-- esMX 共用 esES
local mx = LoadFor("esMX")
eq("esMX 用 esES 的", mx["Cancel"], "Cancelar")
-- 不在名單上的語系（ptBR）退回英文
eq("ptBR 退回英文", count(LoadFor("ptBR")), 0)

-- TOC 列了全部語系檔，而且 Locale.lua 排在最前面
local toc = assert(io.open(Env.ROOT .. "/MiliUI_Flyouts.toc")):read("a")
local first = toc:find("\nLocales\\Locale.lua", 1, true)
check("TOC 有 Locale.lua", first ~= nil)
for _, loc in ipairs(LOCALES) do
    local pos = toc:find("\nLocales\\" .. loc .. ".lua", 1, true)
    check("TOC 有 " .. loc, pos ~= nil and pos > first)
end
check("語系檔排在 Core\\Init.lua 之前", toc:find("\nLocales\\ruRU.lua", 1, true) < toc:find("\nCore\\Init.lua", 1, true))

-- A4：原始碼裡每個 L["…"] 在 zhTW 都有（掃 TOC 列的所有 .lua；Tests 不算），而且官方用語
local toc2 = assert(io.open(Env.ROOT .. "/MiliUI_Flyouts.toc")):read("a")
local used, missing = 0, {}
for line in toc2:gmatch("[^\r\n]+") do
    if line:match("%.lua$") and not line:match("^#") and not line:match("^Locales") then
        local src = assert(io.open(Env.ROOT .. "/" .. line:gsub("\\", "/"))):read("a")
        for key in src:gmatch('L%["(.-[^\\])"%]') do
            used = used + 1
            local k = key:gsub('\\"', '"')
            if base[k] == nil then missing[#missing + 1] = k end
        end
    end
end
check("原始碼用到的 key 不少", used > 150, used)
eq("原始碼用到的 key 在 zhTW 都有", #missing, 0, missing[1])
eq("精煉藥劑（官方譯名）", base["Flasks"], "精煉藥劑")
eq("快捷列用語（「鍵」在按鍵頁指按鍵，這裡寫按鈕，審查 語系 3）", base["Match the action button"], "跟快捷列按鈕一樣大")
-- R1：官方名稱以 GlobalStrings 為準（審查 語系 1、2）
check("zhTW 快速按鍵設定模式（QUICK_KEYBIND_MODE）", base["Only Blizzard's own action bars can hold flyouts. Keys for each icon: the Keys tab, or Blizzard's Quick Keybind mode (hover an icon and press a key). Type /mfly help for chat commands."]:find("快速按鍵設定模式", 1, true) ~= nil)
eq("zhTW 造型設定（TRANSMOG_OUTFIT_*）", base["Clear outfit"], "清除造型設定")
do
    local all = {}
    for k, v in pairs(base) do all[#all + 1] = v end
    local joined = table.concat(all, "\n")
    check("zhTW 不再出現「外觀方案」", not joined:find("外觀方案", 1, true))
    check("zhTW 不再出現「快速鍵位綁定」", not joined:find("快速鍵位綁定", 1, true))
end
local cn = LoadFor("zhCN")
eq("簡中：合劑", cn["Flasks"], "合剂")
eq("簡中：配置文件", cn["Profiles"], "配置文件")

T.done()
