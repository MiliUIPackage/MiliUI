------------------------------------------------------------
-- ★純邏輯：挑選鍵
--
-- ⚠⚠ 這支**不得呼叫任何 WoW API**（Tests/Keys_test.lua 直接載入）。
--   鍵的顯示文字（GetBindingText）、讀宿主的鍵（GetBindingKey）都在別處做，這裡只算。
--
-- 鍵名格式＝遊戲綁定字串：修飾鍵固定 ALT-CTRL-SHIFT-META 的順序，主鍵大寫
-- （"SHIFT-3"、"ALT-CTRL-F"、"BUTTON4"、"MOUSEWHEELUP"、"-"、"SHIFT--"）。
--
-- 公開函式（簽章定案；DESIGN.md §3.2 有同一份摘要）
--   Keys.DEFAULT                     { "1", …, "0", "-", "=" }：沒設格位鍵時的預設 12 個
--   Keys.CLOSE                       { "ESCAPE" }：選單開著時的關閉鍵（資料，手把之後加 PAD2）
--   Keys.MODS                        { "ALT", "CTRL", "SHIFT", "META" }（固定順序）
--   Keys.Split(key) → mods, base     mods 是 { ALT=true, … }；base 是主鍵；壞的回 nil
--   Keys.Normalize(key) → key|nil    大小寫、修飾鍵順序、CONTROL→CTRL；單獨修飾鍵／左右鍵／空字串回 nil
--   Keys.Prefix(key) → "ALT-SHIFT-"|""   修飾鍵前綴（已正規化）
--   Keys.HasModifier(key) → bool
--   Keys.IsMouse(key) → bool         BUTTONn／MOUSEWHEEL*（測試用：插件側沒有呼叫者，留著當鍵名規則的對照）
--   Keys.Assign(n, own, spot, set?) → assigned
--        n 顆圖示（只算看得到的）；own[i]＝第 i 顆自己的鍵；spot[i]＝設定檔的格位鍵；
--        set＝預設鍵集合（nil＝Keys.DEFAULT；手把之後傳另一組）
--        順序：自己的鍵 → 格位鍵 → 預設鍵 set[i] → set 裡第一個沒人用的。assigned[i] 可能是 nil（鍵用完了）
--   Keys.Plan(assigned, hostKeys) → plan, shared
--        plan＝{ { key=, index= }, … }：要綁成挑選鍵的完整清單，含修飾鍵版本
--          （宿主的鍵帶 SHIFT 時，SHIFT-1、SHIFT-2… 也挑得到；本身已帶修飾鍵的不再加；
--           已經是別格挑選鍵的組合不重複加）
--        shared＝{ [宿主鍵] = index }：宿主的鍵同時是挑選鍵的（按住期間只負責「按著」）
------------------------------------------------------------
local _, ns = ...

local Keys = {}
ns.Keys = Keys

local type, ipairs, pairs = type, ipairs, pairs
local upper, match, sub = string.upper, string.match, string.sub

Keys.DEFAULT = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }
Keys.CLOSE = { "ESCAPE" }
Keys.MODS = { "ALT", "CTRL", "SHIFT", "META" }

local MOD_ALIAS = { ALT = "ALT", CTRL = "CTRL", CONTROL = "CTRL", SHIFT = "SHIFT", META = "META", CMD = "META" }

-- 只有修飾鍵本身不能當挑選鍵（按 Shift 不該施法）
local MODIFIER_ONLY = {
    ALT = true, CTRL = true, SHIFT = true, META = true,
    LALT = true, RALT = true, LCTRL = true, RCTRL = true,
    LSHIFT = true, RSHIFT = true, LMETA = true, RMETA = true,
}

-- 滑鼠左右鍵是點圖示本身用的；綁成挑選鍵會讓點哪裡都變成施法
local FORBIDDEN = { BUTTON1 = true, BUTTON2 = true }

function Keys.Split(key)
    if type(key) ~= "string" or key == "" then return end
    local mods, rest = {}, upper(key)
    while true do
        local m, tail = match(rest, "^([A-Z]+)%-(.+)$")
        local alias = m and MOD_ALIAS[m]
        if not alias then break end
        mods[alias] = true
        rest = tail
    end
    -- 「SHIFT-」這種只有前綴、沒有主鍵的
    local dangling = match(rest, "^([A-Z]+)%-$")
    if rest == "" or (dangling and MOD_ALIAS[dangling]) then return end
    return mods, rest
end

local function Join(mods, base)
    local out = ""
    for _, m in ipairs(Keys.MODS) do
        if mods[m] then out = out .. m .. "-" end
    end
    return out .. base
end

function Keys.Normalize(key)
    local mods, base = Keys.Split(key)
    if not mods then return end
    if MODIFIER_ONLY[base] or FORBIDDEN[base] then return end
    return Join(mods, base)
end

function Keys.Prefix(key)
    local mods = Keys.Split(key)
    if not mods then return "" end
    return Join(mods, "")
end

function Keys.HasModifier(key)
    return Keys.Prefix(key) ~= ""
end

function Keys.IsMouse(key)
    local _, base = Keys.Split(key)
    if not base then return false end
    return match(base, "^BUTTON%d+$") ~= nil or sub(base, 1, 10) == "MOUSEWHEEL"
end

-- 設定頁的按鍵擷取（A4）：等待按鍵時收到的輸入 → 要做什麼
--   input：OnKeyDown 的鍵名（"A"、"F1"、"ESCAPE"、"LSHIFT"…）、OnMouseDown 的按鈕名（"LeftButton"、"Button4"…）
--          或滾輪（"MOUSEWHEELUP"／"MOUSEWHEELDOWN"）
--   → "cancel"（ESC、滑鼠左右鍵＝放棄）｜"clear"（Backspace／Delete，不帶修飾鍵）｜正規化過的鍵｜nil（不算數：單獨的修飾鍵）
-- 修飾鍵固定 ALT-CTRL-SHIFT-META 的順序（Normalize 負責）
local CAPTURE_MOUSE = { LeftButton = "cancel", RightButton = "cancel", MiddleButton = "BUTTON3" }
function Keys.Capture(input, alt, ctrl, shift, meta)
    if type(input) ~= "string" or input == "" then return nil end
    if input == "ESCAPE" then return "cancel" end
    local base = CAPTURE_MOUSE[input]
    if base == "cancel" then return "cancel" end
    if not base then
        local n = match(input, "^Button(%d+)$")
        base = n and ("BUTTON" .. n) or upper(input)
    end
    if base == "UNKNOWN" then return nil end
    if (base == "BACKSPACE" or base == "DELETE") and not (alt or ctrl or shift or meta) then return "clear" end
    local prefix = (alt and "ALT-" or "") .. (ctrl and "CTRL-" or "") .. (shift and "SHIFT-" or "") .. (meta and "META-" or "")
    return Keys.Normalize(prefix .. base)
end

function Keys.Assign(n, own, spot, set)
    set = set or Keys.DEFAULT
    own, spot = own or {}, spot or {}
    local assigned, taken = {}, {}
    local function take(i, k)
        if k and not taken[k] then assigned[i] = k; taken[k] = true; return true end
    end
    -- 1. 自己的鍵最優先
    for i = 1, n do take(i, Keys.Normalize(own[i])) end
    -- 2. 設定檔的格位鍵
    for i = 1, n do
        if not assigned[i] then take(i, Keys.Normalize(spot[i])) end
    end
    -- 3a. 預設鍵的同一格。先整排配完同號的，再讓被佔的去撿剩下的 ——
    --     不然第 2 格撿走「1」之後，第 1 格又得去撿別的，整排連鎖錯位
    for i = 1, n do
        if not assigned[i] then take(i, Keys.Normalize(set[i])) end
    end
    -- 3b. 被佔的：預設清單裡第一個沒人用的
    for i = 1, n do
        if not assigned[i] then
            for _, d in ipairs(set) do
                if take(i, Keys.Normalize(d)) then break end
            end
        end
    end
    return assigned
end

function Keys.Plan(assigned, hostKeys)
    local plan, used, shared = {}, {}, {}
    local host = {}
    for _, hk in ipairs(hostKeys or {}) do
        local k = Keys.Normalize(hk)
        if k then host[k] = true end
    end
    local n = 0
    for i in pairs(assigned) do if i > n then n = i end end
    for i = 1, n do
        local k = assigned[i]
        if k then
            plan[#plan + 1] = { key = k, index = i }
            used[k] = true
            if host[k] then shared[k] = i end
        end
    end
    -- 修飾鍵版本：每一種宿主鍵的修飾鍵前綴各一組
    local prefixes, seenPrefix = {}, {}
    for _, hk in ipairs(hostKeys or {}) do
        local p = Keys.Prefix(hk)
        if p ~= "" and not seenPrefix[p] then
            seenPrefix[p] = true
            prefixes[#prefixes + 1] = p
        end
    end
    for _, p in ipairs(prefixes) do
        for i = 1, n do
            local k = assigned[i]
            if k and not Keys.HasModifier(k) then
                local mk = Keys.Normalize(p .. k)
                if mk and not used[mk] then
                    plan[#plan + 1] = { key = mk, index = i }
                    used[mk] = true
                    -- 宿主的鍵剛好是某格的修飾鍵版本（宿主 SHIFT-1、第 1 格是 1）：
                    -- 跟「宿主鍵＝挑選鍵」同一種處理，按住期間只負責「按著」
                    if host[mk] then shared[mk] = i end
                end
            end
        end
    end
    return plan, shared
end
