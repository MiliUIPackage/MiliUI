------------------------------------------------------------
-- 佈置的純函式（不碰 WoW API；Tests/Layout_test.lua、Review2_test.lua 直接測）
-- Modules/Layout.lua 從這張表接著加遊戲端的函式（ns.Layout 在這裡建）
--
--   Layout.SAFE_ACTION_TYPES                     受限環境的 GetActionInfo 只對這幾種給編號
--   Layout.LeadOf(kind, id, sub) → string        動作格身分（跟片段 ident 同一套規則：受限環境只給種類的、一鍵輔助、巨集）
--   Layout.LeadFromEntry(e) → string|nil         main 不在列上時預期的動作格身分
--   Layout.SpellLeads(base, cur) → ";spell:A;spell:B;"   會變身的法術：片段 match 另外認的身分（決策 H-2）
--   Layout.MenuLevel(levels) → number            同 strata 所有快捷鍵（含文字層 500）之上 +20
--   Layout.Merge(full, vis, newVis) → list       「隱藏沒有的」藏著的那幾顆放回原位
--   Layout.KeyList(keys) → ";A;B;"|nil
--   Layout.FromIdent(ident, macroInfo) → entry|nil
--   Layout.TightSides(rects) → { [名] = ";TOP;LEFT;"|nil }   rects＝{ [名] = { x, y, w, h } }（UIParent 座標、中心＋尺寸）：
--                                                那幾邊有別顆按鈕近到會被 grip 伸出去的半截蓋到
------------------------------------------------------------
local _, ns = ...

local Layout = {}
ns.Layout = Layout

local ipairs, pairs, tostring, tonumber = ipairs, pairs, tostring, tonumber
local concat = table.concat
local match = string.match

-- 受限環境的 GetActionInfo 只對這幾種給編號（暴雪 RestrictedEnvironment 的 safeActionTypes，照抄）；
-- 插件側（不受限）拿得到編號也要照同一套丟掉，不然發佈的 lead 跟片段算的永遠對不上（審查 secure B1）
Layout.SAFE_ACTION_TYPES = { spell = true, companion = true, item = true, macro = true, flyout = true, outfit = true }
local SAFE = Layout.SAFE_ACTION_TYPES

function Layout.LeadOf(kind, id, sub)
    if not kind then return nil end
    -- 一鍵輔助：受限版給的是「目前建議的法術」，一直在變
    if sub == "assistedcombat" then return "assistedcombat" end
    if not SAFE[kind] then return kind end
    if kind == "macro" then
        -- 沒有子類型時編號是巨集編號（穩定）；帶 spell／item 子類型時是會隨條件變的法術／物品編號
        if id ~= nil and (sub == nil or sub == "") then return "macro:" .. tostring(id) end
        return "macro"
    end
    if id == nil then return kind end
    return kind .. ":" .. tostring(id)
end

-- main 沒有掛在任何按鈕上時，片段用來認它的動作格身分（受限環境對坐騎等只給種類，地雷 12；
-- 巨集不知道會落在哪個子類型，只認「是巨集」——片段的 match 對它寬鬆比對）
local LEAD_KIND = { mount = "summonmount", battlepet = "summonpet", equipmentset = "equipmentset", macro = "macro" }
function Layout.LeadFromEntry(e)
    if not e then return nil end
    local k = LEAD_KIND[e.kind]
    if k then return k end
    return e.kind .. ":" .. tostring(e.id)
end

function Layout.SpellLeads(base, cur)
    if not base then return nil end
    local s = ";spell:" .. tostring(base) .. ";"
    if cur and cur ~= base then s = s .. "spell:" .. tostring(cur) .. ";" end
    return s
end

-- 快捷鍵文字層（TextOverlayContainer）寫死 level 500，選單要蓋過相鄰按鈕的鍵位文字（地雷 38）
function Layout.MenuLevel(levels)
    local top = 500
    for _, l in ipairs(levels) do if l > top then top = l end end
    return top + 20
end

function Layout.Merge(full, vis, newVis)
    local hidden, isVis = {}, {}
    for _, i in ipairs(vis or {}) do isVis[i] = true end
    for i = 1, #full do
        if not isVis[i] then hidden[#hidden + 1] = i end
    end
    local out = {}
    for i, e in ipairs(newVis) do out[i] = e end
    for _, i in ipairs(hidden) do
        local at = i
        if at > #out + 1 then at = #out + 1 end
        table.insert(out, at, full[i])
    end
    return out
end

function Layout.KeyList(keys)
    if not keys or #keys == 0 then return nil end
    return ";" .. concat(keys, ";") .. ";"
end

-- 片段的身分字串 → 存檔用的 entry。macroInfo(index) → name, body
function Layout.FromIdent(ident, macroInfo)
    local kind, id = match(ident or "", "^(%a+):(.+)$")
    if kind == "spell" or kind == "item" or kind == "mount" or kind == "outfit" then
        id = tonumber(id)
        if not id then return nil end
        return { kind = kind, id = id }
    elseif kind == "macro" then
        -- ⚠ 不能寫成 `macroInfo and macroInfo(…)`：and 會把第二個回傳值截掉（.claude/notes/wow-lua-and-or-pitfalls.md）
        if not macroInfo then return nil end
        local name, body = macroInfo(tonumber(id))
        if not name then return nil end
        return { kind = "macro", id = name, text = body or "" }
    elseif kind == "battlepet" or kind == "equipmentset" then
        return { kind = kind, id = id }
    end
end

-- 哪幾邊緊貼著別顆看得到的按鈕（grip 伸出去的那半截會蓋到它、吃掉它的點擊，審查 1-7）：
-- 那幾邊的 grip 縮進宿主裡（片段 place 讀 gt-<名>）。O(n²)，只在有按鈕的位置／大小／顯示變了時重算
local GRIP_OUT = ns.Snippets.GRIPG.SHORT / 2

local function Near(a, b, side)
    local ax1, ax2, ay1, ay2 = a[1] - a[3] / 2, a[1] + a[3] / 2, a[2] - a[4] / 2, a[2] + a[4] / 2
    local bx1, bx2, by1, by2 = b[1] - b[3] / 2, b[1] + b[3] / 2, b[2] - b[4] / 2, b[2] + b[4] / 2
    if side == "TOP" or side == "BOTTOM" then
        local reach = a[3] * GRIP_OUT + 1          -- 上下邊：grip 短邊跟著宿主的寬（片段 place 同一條）
        if not (bx1 < ax2 - 1 and bx2 > ax1 + 1) then return false end
        local gap = (side == "TOP") and (by1 - ay2) or (ay1 - by2)
        return gap > -a[4] / 2 and gap < reach
    end
    if not (by1 < ay2 - 1 and by2 > ay1 + 1) then return false end
    local reach = a[4] * GRIP_OUT + 1              -- 左右邊：跟著宿主的高
    local gap = (side == "RIGHT") and (bx1 - ax2) or (ax1 - bx2)
    return gap > -a[3] / 2 and gap < reach
end

local SIDES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
function Layout.TightSides(rects)
    local out = {}
    for na, a in pairs(rects) do
        local s
        for _, side in ipairs(SIDES) do
            for nb, b in pairs(rects) do
                if nb ~= na and Near(a, b, side) then s = (s or ";") .. side .. ";"; break end
            end
        end
        out[na] = s
    end
    return out
end

