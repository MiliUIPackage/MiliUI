-- 離線跑 MiliUI_UnitFrames 的資料層，輸出 JSON 給 muf_render.py／muf_scene.py 畫。
--
-- 用法（在插件資料夾裡跑，或第一個參數給插件路徑）：
--   lua muf_dump.lua <AddOns/MiliUI_UnitFrames> <樣式,樣式…> <單位,單位…>
--
-- 有選項的樣式（Styles.OPTIONS，套用時彈窗挑的變體）：樣式寫成 `id:值`（例 `ow:panel`）⇒ 把 { variant = 值 } 當 choices
-- 傳給 builder（輸出的 style 欄位寫成 id 接值，例 owpanel）。只寫 id ＝ choices 是 nil（builder 用預設值）。
--   Styles.Build 還沒把 choices 傳給 builder 的版本：載入 Core/Styles.lua 時把 `fn(u, unitKey)` 改成多帶一個
--   MUF_OFFLINE_CHOICES（只改這份離線載入的原始碼，遊戲裡的檔案不動）；已經會傳的版本就直接當 Build 的第三個參數給
--
-- 跑的是**實際的**程式：Core/Media、DB、Styles、UnitFrame（BodyBounds／FollowSpan）、Ink、Shapes（斜率與陰影常數、印章的重疊量）、Elements/Texts。
-- 魔獸的 API 一律用「什麼都回自己」的假物件頂著（只為了讓檔案載得進來；我們只呼叫純設定表運算的函式）。
-- 新的 Core 檔如果有純運算要給出圖用，加進下面的 FILES。
local root, styles, units = arg[1], arg[2], arg[3]
assert(root and styles and units, "用法：lua muf_dump.lua <插件資料夾> <樣式,…> <單位,…>")

-- 萬用假物件：任何欄位、呼叫、算術都回得出東西，載入時碰到的 API 不會炸
local any
any = setmetatable({}, {
    __index = function() return any end, __call = function() return any end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
    __div = function() return 0 end, __unm = function() return 0 end, __concat = function() return "" end,
    __lt = function() return false end, __le = function() return false end, __len = function() return 0 end,
})
setmetatable(_G, { __index = function() return any end })
tinsert, tremove = table.insert, table.remove
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strsplit = function(sep, s) local out = {} for p in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = p end return table.unpack(out) end
GetLocale = function() return "zhTW" end
InCombatLockdown = function() return false end
issecretvalue = function() return false end

local ns = {}
ns.L = setmetatable({}, { __index = function(_, k) return k end })
local function DeepCopy(t) if type(t) ~= "table" then return t end local r = {} for k, v in pairs(t) do r[k] = DeepCopy(v) end return r end
ns.MiliUIDB = { DeepCopy = DeepCopy }
ns.P = setmetatable({ Scale = function(v) return v end, Pixel = function(v) return v end }, { __index = function() return any end })
ns.RegisterCallback, ns.Fire, ns.RegisterElement = function() end, function() end, function() end
ns.MULTI_UNIT_KEYS = { party = true, boss = true, partytarget = true, bosstarget = true }
ns.INDIRECT_UNIT_KEYS = {}
ns.frames = {}

-- 存檔來回檢查要用真的 MergeDefaults（nil-merge、texts 陣列照存檔條目數）：載入插件自己帶的那份共用層，蓋掉上面的假的
do
    local f = loadfile(root .. "/Libs/MiliUIDB.lua")
    if f then pcall(f, "MiliUI_UnitFrames", ns) end
end

local FILES = { "Core/Media.lua", "Core/DB.lua", "Core/Styles.lua", "Core/UnitFrame.lua", "Core/Ink.lua", "Core/Shapes.lua",
                "Elements/Texts.lua" }
-- 載入期間 ns 上別的檔案才建的表（ns.Events…）也回假物件；載完拿掉，之後查不到就是 nil
setmetatable(ns, { __index = function() return any end })
-- Core/Styles.lua 的 builder 呼叫：還沒傳 choices 的版本補一個（見檔頭）。rawget：_G 查不到的會回萬用假物件
local function LoadStyles(path)
    local fh = io.open(path, "rb")
    if not fh then return nil end
    local src = fh:read("a")
    fh:close()
    local patched, n = src:gsub("([^%w_])fn%(u, unitKey%)", "%1fn(u, unitKey, rawget(_G, \"MUF_OFFLINE_CHOICES\"))")
    if n == 0 and styles:find(":", 1, true) then
        io.stderr:write("（Styles.Build 的 builder 呼叫寫法變了：choices 改當 Styles.Build 的第三個參數傳）\n")
    end
    return load(patched, "@" .. path)
end

for _, file in ipairs(FILES) do
    -- 檔案不存在（舊版本還沒有這支）就跳過；載入出錯只警告，出圖少了它的部分
    local f
    if file == "Core/Styles.lua" then f = LoadStyles(root .. "/" .. file) else f = loadfile(root .. "/" .. file) end
    if f then
        local ok, err = pcall(f, "MiliUI_UnitFrames", ns)
        if not ok then io.stderr:write("載入 " .. file .. " 失敗（出圖少了它的部分）：" .. tostring(err) .. "\n") end
    end
end
setmetatable(ns, nil)
ns.db = { global = {}, units = {} }

-- 掛在框下方的兩條，位置照 Core/UnitFrame.lua 的 ns.BelowRect（同一套 FollowSpan／ManaBarLayout）。
-- 魔力小條另外帶長相（ManaBarLayout 的 look：雙胞胎照抄能量條的形狀、外框、陰影），出圖照同一套畫。
-- reserved ＝ 這個角色會不會出現魔力小條（ns.ManaReserved）：資源條要不要替它往下讓
local function BelowRect(u, name, rows, reserved)
    if not ns.BelowRect then return nil end
    local db = DeepCopy(u)
    if db.elements[name] then db.elements[name].enabled = true end
    local x1, y1, x2, y2 = ns.BelowRect(db, name, rows, reserved)
    if not x1 then return nil end
    local rec = { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
    if name == "manabar" and ns.ManaBarLayout then
        local L = ns.ManaBarLayout(db)
        local fh = tonumber(u.frame.h) or 0
        -- 畫的是條本身的矩形（外框由出圖的 bar_under 往外畫），ns.BelowRect 回的是含外框的框體
        rec = { x = L.x, y = -fh + L.top, w = L.w, h = L.h, twin = L.twin,
                fillDirection = u.elements.manabar.fillDirection }
        rec.x1, rec.y1, rec.x2, rec.y2 = rec.x, rec.y, rec.x + rec.w, rec.y - rec.h
        for k, v in pairs(L.look or {}) do rec[k] = v end
    end
    return rec
end

-- 玩家框的四種資源組合（只有玩家框掛魔力小條／資源條）：
--   none 只有能量條（多數職業）／mana 能量條＋魔力小條（元素薩、平衡德、暗影牧…）／
--   cp 能量條＋資源條、沒有魔力小條（增強薩、盜賊…）／both 三條都有
local CASES = { none = {}, mana = { manabar = true }, cp = { classpower = true }, both = { manabar = true, classpower = true } }
local function Bodies(u)
    if not ns.BodyBounds then return nil end
    local out = {}
    for case, on in pairs(CASES) do
        local db = DeepCopy(u)
        local els = {}
        for _, name in ipairs({ "manabar", "classpower" }) do
            if db.elements[name] then db.elements[name].enabled = on[name] and true or false end
            els[name] = { IsShown = function() return on[name] == true end, rowCount = 1 }
        end
        -- 有魔力小條的組合＝會出現魔力小條的角色（ns.ManaReserved：魔力小條開著而且顯示中）
        local l, t, r, b = ns.BodyBounds({ db = db, elements = els })
        out[case] = { l = l, t = t, r = r, b = b }
    end
    return out
end

local function enc(v)
    local t = type(v)
    if t == "table" then
        local isArr = next(v) == nil or v[1] ~= nil
        local parts = {}
        if isArr then
            for i = 1, #v do parts[#parts + 1] = enc(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        for k, x in pairs(v) do
            if type(x) ~= "function" then parts[#parts + 1] = string.format("%q:%s", tostring(k), enc(x)) end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then return string.format("%q", v)
    elseif t == "number" then return string.format("%.4f", v)
    elseif t == "boolean" then return tostring(v)
    else return "null" end
end

-- 存檔來回：套用樣式是整張表換掉（當下照 Build 的樣子畫），下次載入時 MergeDefaults 把預設值有、這張表沒有的鍵補回來。
-- 樣式寫 `x = nil` 想拿掉某個預設有值的鍵，/reload 之後就被補回預設 ⇒ 出圖跟套用當下都正常、重載後才壞
-- （2026-12-01 實機：像素的血條 bgLevel 寫 nil、重載後補回 2，底色框跟填充同層 ⇒ 隊伍框整條看不到填充）。
-- 要拿掉就寫 false。這裡把補回來的鍵列成警告（stderr），出圖照常。
local function RoundTripWarnings(u, defaults, path, out)
    for k, dv in pairs(defaults) do
        local uv = u[k]
        local here = path .. "." .. tostring(k)
        if uv == nil then
            -- 陣列（texts）照存檔條目數、不補條目（USER_SIZED_ARRAYS），數字鍵不算
            if type(k) ~= "number" then out[#out + 1] = here .. " ＝ nil，重載後補回 " .. tostring(type(dv) == "table" and "{…}" or dv) end
        elseif type(uv) == "table" and type(dv) == "table" and k ~= "texts" then
            RoundTripWarnings(uv, dv, here, out)
        end
    end
end

local out = {}
for spec in styles:gmatch("[^,]+") do
    -- `id:值` ⇒ choices ＝ { variant ＝ 值 }（見檔頭）；輸出的 style 欄位寫成 id 接值（ow:panel ⇒ owpanel，檔名用得上）
    local sid, val = spec:match("^([^:]+):(.+)$")
    sid = sid or spec
    local choices = val and { variant = val } or nil
    rawset(_G, "MUF_OFFLINE_CHOICES", choices)
    local label = val and (sid .. val) or sid
    for uk in units:gmatch("[^,]+") do
        local u = ns.Styles.Build(uk, sid, choices)
        local defaults = u and ns.DB and ns.DB.BuildDefaults and ns.DB.BuildDefaults().units[uk]
        if type(defaults) == "table" then
            local warn = {}
            RoundTripWarnings(u, defaults, uk, warn)
            for _, w in ipairs(warn) do io.stderr:write("⚠ 存檔來回（" .. label .. "）：" .. w .. "\n") end
        end
        if u then
            local e = u.elements
            local rec = { style = label, unit = uk, frame = u.frame, hpbar = e.hpbar, mpbar = e.mpbar,
                          portrait = e.portrait, texts = e.texts, debuffs = e.debuffs, buffs = e.buffs,
                          castbar = e.castbar and { x = e.castbar.x, y = e.castbar.y, w = e.castbar.w, h = e.castbar.h },
                          anchor = u.frame.anchor }
            if ns.Ink and ns.Ink.Geometry then rec.ink = ns.Ink.Geometry(u) end
            -- 形狀樣式的常數（Core/Shapes.lua）：出圖照同一組數字畫端蓋、襯底、陰影（舊版本沒有這支就不帶）
            if ns.Shapes and ns.Shapes.SLANT_K then
                rec.shapes = { k = ns.Shapes.SLANT_K, pad = ns.Shapes.SHADOW_PAD, dy = ns.Shapes.SHADOW_DY,
                               alpha = ns.Shapes.SHADOW_ALPHA, stripe = ns.Shapes.STRIPE_W,
                               -- 第二批：分格遮罩的分母、硬陰影的預設偏移、像素面板的內填色（舊版本沒有就是 nil、出圖用預設）
                               segden = ns.Shapes.SEG_DEN, hard = ns.Shapes.HARD_OFFSET, pixfill = ns.Shapes.PIXEL_FILL,
                               -- 第三批：燕尾端蓋寬 ÷ 高、霓虹面板的內填色／掃描線／光暈（舊版本沒有就是 nil、出圖用預設）
                               forkk = ns.Shapes.FORK_K, neonfill = ns.Shapes.NEON_FILL, neonscan = ns.Shapes.NEON_SCAN_ALPHA,
                               neonglow = ns.Shapes.NEON_GLOW_W, neonglowa = ns.Shapes.NEON_GLOW_ALPHA,
                               -- 第四批：印章框的開口比例與重疊量（Core/Media.lua 的 CRAFT_SEAL、Core/Shapes.lua 的 SEAL_OVERLAP）
                               sealinner = ns.Media and ns.Media.CRAFT_SEAL and ns.Media.CRAFT_SEAL.inner,
                               sealover = ns.Shapes.SEAL_OVERLAP,
                               -- 第五批（鬥陣特攻）：斜格遮罩的寬高比清單（Shapes.PIPS，出圖照同一套挑法挑 shape-pips-*.png）
                               pips = ns.Shapes.PIPS }
            end
            if uk == "player" then
                -- 資源條兩份：沒有魔力小條的角色（增強薩）照原位、有的（貓德）替魔力小條讓位
                rec.below = { manabar = BelowRect(u, "manabar", 1), classpower = BelowRect(u, "classpower", 1, false),
                              classpower_both = BelowRect(u, "classpower", 1, true) }
                rec.bodies = Bodies(u)
            else
                local b = Bodies(u)
                rec.bodies = b and { none = b.none }
            end
            out[#out + 1] = rec
        end
    end
end
print(enc(out))
