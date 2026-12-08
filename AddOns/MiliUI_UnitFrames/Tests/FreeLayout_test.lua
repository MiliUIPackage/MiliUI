------------------------------------------------------------
-- 隊伍框自由排列（frame.freeLayout／frame.slots，Core/UnitFrame.lua 的 ns.FreeSlot／ns.SeedFreeSlots／
-- ns.StackDragDB）離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/FreeLayout_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. 打開自由排列、補齊座標之後，每一格貼的位置跟打開前（直線排法）一樣 ⇒ 畫面不跳（四個方向、含自動步距與縮放）
--   2. 補齊之後各格獨立：改第 1 格的 frame.x/y 其他格不動；改某一格只動那一格
--   3. 哪一格能拖、寫回哪張表（ns.StackDragDB）：沒開只有第 1 格；開了每一格拿到自己的表；整組錨定時第 2 格起不能拖
--   4. 自己接在最後的戰鬥中歸位座標表（PS.SlotTable）讀的是同一份座標
--   5. frame.slots 是從 1 連續的陣列（匯出字串與存檔都當一般陣列）
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")

local UI_EFF = 0.71
local PHYS = UI_EFF * 1.40625
local function SnapUI(v) return math.floor(v * PHYS + 0.5) / PHYS end

local G
local ns
ns, G = Env.Load(here .. "/..", {
    want = { "PartySelf" },
    setup = function(_, n)
        n.P.Scale = SnapUI
        n.P.Pixel = function(v) return v / PHYS end
    end,
})
local PS = ns.PartySelf

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end

local ready = type(ns.FreeSlot) == "function" and type(ns.SeedFreeSlots) == "function"
    and type(ns.StackDragDB) == "function" and type(ns.ApplyFramePosition) == "function"
check("載得到自由排列的函式", ready)
if not ready then
    print(("FreeLayout_test: %d passed, %d failed"):format(passed, failed))
    os.exit(1)
end

local UIParent = {
    GetEffectiveScale = function() return UI_EFF end,
    GetWidth = function() return 1920 / 1.40625 end,
    GetHeight = function() return 1080 / 1.40625 end,
}
G.UIParent = UIParent
G.InCombatLockdown = function() return false end
G.PixelUtil = {
    GetNearestPixelSize = function(v, eff)
        local k = eff * 1.40625
        return math.max(1, math.floor(v * k + 0.5)) / k
    end,
}

local Frame = {}
Frame.__index = Frame
function Frame:SetScale(s) self.scale = s end
function Frame:GetScale() return self.scale or 1 end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetPoint(p, rel, rp, x, y)
    self.points = self.points or {}
    self.points[#self.points + 1] = { p, rel, rp, x, y }
end
function Frame:SetFrameStrata() end
function Frame:GetParent() return self.parent end
function Frame:IsProtected() return true end
local function NewFrame(t) return setmetatable(t or {}, Frame) end

local function Setup(growth, auto, scale)
    ns.db = { global = { scale = 100, strata = "LOW" }, units = {} }
    ns.db.units.party = {
        enabled = true,
        frame = {
            w = 92, h = 48, x = -137, y = -211, scale = scale,
            growth = growth, spacing = 61, hSpacing = 4,
            autoSpacing = auto, stackGap = 5,
            includeSelf = true, selfFirst = false, freeLayout = false,
        },
        elements = {
            hpbar = { enabled = true, y = 0, h = 40 },
            debuffs = { enabled = true, y = 22, h = 18, maxCount = 3, perRow = 3, growth = "LRBT", spacing = 2 },
        },
    }
    ns.db.units.partytarget = { enabled = false, frame = { w = 92, h = 24, x = 300, y = -100 }, elements = {} }
    ns.frames = {}
    ns.KEY_TOKENS = { party = { "party1", "party2", "party3", "party4" },
                      partytarget = { "party1target", "party2target", "party3target", "party4target" },
                      boss = { "boss1", "boss2", "boss3", "boss4", "boss5" } }
    local uf = NewFrame({ db = ns.db.units.party, frameKey = "party1", unitKey = "party", tokenIndex = 1 })
    return uf, ns.db.units.party.frame
end

local function Applied(uf, idx)
    uf.stackIndex = idx
    ns.ApplyFramePosition(uf)
    local pt = uf.points[#uf.points]
    return pt[4], pt[5]
end

local function Near(a, b) return math.abs(a - b) < 1e-9 end

------------------------------------------------------------
-- 1. 打開不跳
------------------------------------------------------------
for _, c in ipairs({ { "DOWN", false, 100 }, { "UP", false, 100 }, { "RIGHT", false, 100 }, { "LEFT", false, 100 },
                     { "DOWN", true, 100 }, { "RIGHT", false, 150 }, { "DOWN", false, 50 } }) do
    local uf, fdb = Setup(c[1], c[2], c[3])
    local before = {}
    for idx = 1, 5 do before[idx] = { Applied(uf, idx) } end
    fdb.freeLayout = true
    ns.SeedFreeSlots(uf)
    local tag = ("%s auto=%s scale=%d"):format(c[1], tostring(c[2]), c[3])
    check(tag .. "：slots 是 1～4 的連續陣列", #fdb.slots == 4 and fdb.slots[1] and fdb.slots[4] and fdb.slots[5] == nil)
    for idx = 1, 5 do
        local x, y = Applied(uf, idx)
        check(("%s：第 %d 格打開後位置不變"):format(tag, idx), Near(x, before[idx][1]) and Near(y, before[idx][2]),
              ("%.4f,%.4f vs %.4f,%.4f"):format(x, y, before[idx][1], before[idx][2]))
    end
end

------------------------------------------------------------
-- 2. 各格獨立
------------------------------------------------------------
do
    local uf, fdb = Setup("DOWN", false, 100)
    fdb.freeLayout = true
    ns.SeedFreeSlots(uf)
    local before = {}
    for idx = 1, 5 do before[idx] = { Applied(uf, idx) } end
    fdb.x, fdb.y = fdb.x + 200, fdb.y + 50
    local x1, y1 = Applied(uf, 1)
    check("第 1 格跟著 frame.x/y 走", not Near(x1, before[1][1]) and not Near(y1, before[1][2]))
    for idx = 2, 5 do
        local x, y = Applied(uf, idx)
        check(("拖第 1 格，第 %d 格不動"):format(idx), Near(x, before[idx][1]) and Near(y, before[idx][2]))
    end
    ns.FreeSlot(fdb, 3).x = ns.FreeSlot(fdb, 3).x + 300
    for idx = 2, 5 do
        local x, y = Applied(uf, idx)
        if idx == 3 then
            check("改第 3 格只動第 3 格", x > before[3][1] + 299 and Near(y, before[3][2]))
        else
            check(("改第 3 格，第 %d 格不動"):format(idx), Near(x, before[idx][1]) and Near(y, before[idx][2]))
        end
    end
    -- 關掉：回到直線排法（照新的 frame.x/y），座標留著
    fdb.freeLayout = false
    check("關掉後 FreeSlot 回 nil", ns.FreeSlot(fdb, 3) == nil)
    check("關掉後座標還在", type(fdb.slots[2]) == "table")
    local x3 = Applied(uf, 3)
    check("關掉後第 3 格回直線位置", Near(x3, x1), ("%.4f vs %.4f"):format(x3, x1))
    -- 已經寫過的格子再補一次不會被蓋掉
    fdb.freeLayout = true
    local keep = fdb.slots[2].x
    ns.SeedFreeSlots(uf)
    check("補齊不蓋掉已有的座標", fdb.slots[2].x == keep)
end

------------------------------------------------------------
-- 3. 拖曳寫回哪張表
------------------------------------------------------------
do
    local uf, fdb = Setup("DOWN", false, 100)
    uf.stackIndex = 1
    check("沒開：第 1 格寫 frame", ns.StackDragDB(uf, fdb) == fdb)
    uf.stackIndex = 3
    check("沒開：第 3 格不能拖", ns.StackDragDB(uf, fdb) == nil)
    check("沒開：不會偷寫 slots", fdb.slots == nil)
    fdb.freeLayout = true
    local sl = ns.StackDragDB(uf, fdb)
    check("開了：第 3 格拿到自己的表", type(sl) == "table" and sl == fdb.slots[2] and sl == ns.FreeSlot(fdb, 3))
    check("開了：那張表查得到所屬的 frame 表", ns.SlotOwner[sl] == fdb)
    check("開了：拖之前四格都補齊", #fdb.slots == 4)
    uf.stackIndex = 1
    check("開了：第 1 格還是寫 frame", ns.StackDragDB(uf, fdb) == fdb)
    -- 整組錨定在別的多格單位上（第 n 格貼第 n 格）：錨定優先
    local host3 = NewFrame({ db = { frame = {} }, frameKey = "boss3", unitKey = "boss" })
    ns.frames.boss3 = host3
    ns.frames.boss1 = NewFrame({ db = { frame = {} }, frameKey = "boss1", unitKey = "boss" })
    fdb.anchor = { on = true, to = "boss", point = "TOP", relPoint = "BOTTOM", x = 0, y = -2 }
    uf.stackIndex, uf.tokenIndex = 3, 3
    check("錨定中：第 3 格不能拖", ns.StackDragDB(uf, fdb) == nil)
    ns.ApplyFramePosition(uf)
    check("錨定中：貼的是宿主不是自由座標", uf.points[#uf.points][2] == host3)
    uf.stackIndex, uf.tokenIndex = 1, 1
    check("錨定中：第 1 格寫 anchor", ns.StackDragDB(uf, fdb) == fdb.anchor)
end

------------------------------------------------------------
-- 4. 戰鬥中歸位的座標表讀同一份
------------------------------------------------------------
do
    local uf, fdb = Setup("DOWN", false, 100)
    local me = NewFrame({ db = ns.db.units.party, frameKey = "partyplayer", unitKey = "party", selfSlot = true })
    ns.frames.partyplayer = me
    fdb.freeLayout = true
    ns.SeedFreeSlots(me)
    ns.FreeSlot(fdb, 4).x = 432
    ns.FreeSlot(fdb, 4).y = 17
    ns.ApplyFramePosition(me)
    local t = PS.SlotTable(me, "partyplayer")
    for c = 0, 4 do
        local x, y = Applied(me, c + 1)
        check(("隊友 %d 人：座標表＝ApplyFramePosition"):format(c), t[c].mode == "s" and t[c].x == x and t[c].y == y)
    end
end

print(("FreeLayout_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
