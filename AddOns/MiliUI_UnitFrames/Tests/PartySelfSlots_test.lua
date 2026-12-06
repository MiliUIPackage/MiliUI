------------------------------------------------------------
-- 隊伍包含自己、「自己接在最後」戰鬥中歸位的座標表（Core/PartySelf.lua 的 PS.SlotTable／PS.SlotAttributes／
-- SLOT_SNIPPET）離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/PartySelfSlots_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. growth 四個方向（直排另含自動步距、整框縮放 ≠ 100%）× selfFirst 關 × 現有隊友 0～4 人：
--      座標表那一格 ＝ 把 uf.stackIndex 設成 PS.StackIndex 再跑真的 ns.ApplyFramePosition 貼出來的位置（逐位元相同）
--   2. 同一組數字也對得上照規格直接寫的期望值（步距 × 第幾格，不從實作推）
--   3. 自己的目標條不錨定時一樣；錨在別的多格單位（首領）上時第 n＋1 格貼第 n＋1 隻首領
--   4. 屬性表餵進 snippet（假的 restricted self）跑出來的 SetPoint ＝ ns.ApplyFramePosition 的
--      （"$parent" 對 UIParent：單位框的父層是鋪滿 UIParent 的顯示閘）；人數 nil 不動作
--   5. 錨成一圈 ⇒ 整張回 nil（退回脫戰才歸位）
--   6. state driver 字串的人數順序（party4 先判）
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")

-- 1 UI 單位（UIParent）＝ PHYS 實體像素：不是整數，像素對齊才有東西可錯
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

local ready = type(PS) == "table" and type(PS.SlotTable) == "function" and type(PS.SlotAttributes) == "function"
    and type(ns.FramePlacement) == "function" and type(ns.ApplyFramePosition) == "function"
check("載得到 PartySelf／FramePlacement", ready)
if not ready then
    print(("PartySelfSlots_test: %d passed, %d failed"):format(passed, failed))
    os.exit(1)
end

------------------------------------------------------------
-- 假的魔獸環境：UIParent、PixelUtil、單位框
------------------------------------------------------------
local UIParent = {
    GetEffectiveScale = function() return UI_EFF end,
    GetWidth = function() return 1920 / 1.40625 end,                    -- 1365.33…（非整數）
    GetHeight = function() return 1080 / 1.40625 end,                   -- 768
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

local gate = NewFrame({ name = "gate" })     -- 顯示閘（鋪滿 UIParent）

local function PartyDB(growth, auto, scale)
    return {
        enabled = true,
        frame = {
            w = 92, h = 48, x = -137, y = -211, scale = scale,
            growth = growth, spacing = 61, hSpacing = 4,
            autoSpacing = auto, stackGap = 5,
            includeSelf = true, selfFirst = false,
        },
        elements = {
            hpbar = { enabled = true, y = 0, h = 40 },
            debuffs = { enabled = true, y = 22, h = 18, maxCount = 3, perRow = 3, growth = "LRBT", spacing = 2 },
        },
    }
end

local function TargetDB(anchored)
    return {
        enabled = true,
        frame = {
            w = 92, h = 24, x = 300, y = -100, growth = "DOWN", spacing = 70, hSpacing = 4,
            anchor = { on = anchored, to = "party", point = "TOP", relPoint = "BOTTOM", x = 0, y = -2 },
        },
        elements = {},
    }
end

local function Setup(growth, auto, scale, anchoredTarget, globalScale)
    ns.db = { global = { scale = globalScale or 100, strata = "LOW" }, units = {} }
    ns.db.units.party = PartyDB(growth, auto, scale)
    ns.db.units.partytarget = TargetDB(anchoredTarget)
    ns.frames = {}
    ns.KEY_TOKENS = { party = { "party1", "party2", "party3", "party4" },
                      partytarget = { "party1target", "party2target", "party3target", "party4target" },
                      boss = { "boss1", "boss2", "boss3", "boss4", "boss5" } }
    local me = NewFrame({ db = ns.db.units.party, frameKey = "partyplayer", unitKey = "party", selfSlot = true,
                          visGate = gate, parent = gate })
    local tg = NewFrame({ db = ns.db.units.partytarget, frameKey = "partyplayertarget", unitKey = "partytarget",
                          selfSlot = true, visGate = gate, parent = gate })
    ns.frames.partyplayer, ns.frames.partyplayertarget = me, tg
    return me, tg
end

-- 跑真的 ns.ApplyFramePosition（排在第 idx 格），回最後貼的那一點
local function Applied(uf, idx)
    uf.stackIndex = idx
    ns.ApplyFramePosition(uf)
    return uf.points[#uf.points], #uf.points
end

local function Same(a, b) return a == b end

------------------------------------------------------------
-- snippet：假的 restricted self
------------------------------------------------------------
local loader = loadstring or load
local snippetFn = loader("local self, stateid, newstate = ...\n" .. PS.SLOT_SNIPPET)
check("snippet 編得過", type(snippetFn) == "function")

local function RunSnippet(attrsList, refsList, newstate)
    local attrs, refs = {}, {}
    for _, a in ipairs(attrsList) do for k, v in pairs(a) do if v ~= false then attrs[k] = v end end end
    for _, r in ipairs(refsList) do for k, v in pairs(r) do if v then refs[k] = v end end end
    local self = {
        GetAttribute = function(_, k) return attrs[k] end,
        GetFrameRef = function(_, k) return refs[k] end,
    }
    snippetFn(self, "partycount", newstate)
end

-- snippet 的一次貼點換成 ApplyFramePosition 的語彙（"$parent" ＝ 顯示閘 ＝ 鋪滿 UIParent）
local function Normalize(pt, uf)
    if not pt then return nil end
    local rel = pt[2]
    if rel == "$parent" then rel = (uf.parent == gate) and UIParent or "?" end
    return { pt[1], rel, pt[3], pt[4], pt[5] }
end

local function PtStr(pt)
    if not pt then return "nil" end
    local rel = pt[2] == UIParent and "UIParent" or (type(pt[2]) == "table" and (pt[2].frameKey or pt[2].name or "?")) or tostring(pt[2])
    return ("%s,%s,%s,%.6f,%.6f"):format(tostring(pt[1]), rel, tostring(pt[3]), pt[4] or 0, pt[5] or 0)
end

local function SamePt(a, b)
    return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] and a[5] == b[5]
end

------------------------------------------------------------
-- 1＋2＋4. 方向 × 自動步距 × 縮放 × 人數
------------------------------------------------------------
local CASES = {
    { "DOWN", false, nil }, { "DOWN", true, nil }, { "UP", false, 130 }, { "UP", true, 130 },
    { "LEFT", false, nil }, { "RIGHT", false, 130 }, { "RIGHT", true, 85 },
}
for _, cs in ipairs(CASES) do
    local growth, auto, scale = cs[1], cs[2], cs[3]
    for _, gscale in ipairs({ 100, 90 }) do
        local tag0 = ("growth=%s auto=%s scale=%s 全域=%d"):format(growth, tostring(auto), tostring(scale), gscale)
        local me, tg = Setup(growth, auto, scale, false, gscale)
        -- 座標表要在 ApplyFramePosition 套過之後算（錨定位移照 GetScale）；不錨定的跟縮放現值無關，照樣先套一次
        Applied(me, 1); Applied(tg, 1)
        local t1 = PS.SlotTable(me, "partyplayer")
        local t2 = PS.SlotTable(tg, "partyplayertarget")
        check(tag0 .. " 座標表有五格", t1 and t2 and t1[0] and t1[4] and t2[0] and t2[4])
        local a1, r1 = PS.SlotAttributes(1, me, t1)
        local a2, r2 = PS.SlotAttributes(2, tg, t2)

        local s = (gscale / 100) * ((scale or 100) / 100)
        local fdb = ns.db.units.party.frame
        local stepX = (fdb.w + fdb.hSpacing) * s
        local stepY = (auto and ns.AutoStackStep(ns.db.units.party, ns.db.units.partytarget) or fdb.spacing) * s
        local base

        for c = 0, 4 do
            local tag = tag0 .. " 隊友=" .. c
            local idx = PS.StackIndex("partyplayer", true, false, c)
            check(tag .. " 自己排第人數＋1格", idx == c + 1, idx)
            for _, pair in ipairs({ { me, t1, "partyplayer" }, { tg, t2, "partyplayertarget" } }) do
                local uf, t, key = pair[1], pair[2], pair[3]
                local want = Applied(uf, PS.StackIndex(key, true, false, c))
                local e = t[c]
                local got = e and e.mode == "s" and { "BOTTOMLEFT", UIParent, "BOTTOMLEFT", e.x, e.y } or nil
                check(tag .. " " .. key .. " 座標表 ＝ ApplyFramePosition", SamePt(got, want),
                      PtStr(got) .. " vs " .. PtStr(want))
            end
            -- 照規格寫的期望：第 n＋1 格 ＝ 第 1 格 ＋ n × 步距（畫面單位；位移是框自己的單位 ⇒ × s 換回畫面）
            local e = t1[c]
            if c == 0 then base = { e.x * s, e.y * s } end
            local dx, dy = e.x * s - base[1], e.y * s - base[2]
            local wx, wy = 0, 0
            if growth == "RIGHT" then wx = c * stepX elseif growth == "LEFT" then wx = -c * stepX
            elseif growth == "UP" then wy = c * stepY else wy = -c * stepY end
            -- 像素對齊的捨入：每格各自對齊，誤差 < 1 實體像素
            check(tag .. " 步距照規格", math.abs(dx - wx) < 1 / PHYS + 1e-9 and math.abs(dy - wy) < 1 / PHYS + 1e-9,
                  ("d=(%.3f,%.3f) want (%.3f,%.3f)"):format(dx, dy, wx, wy))

            -- snippet：照屬性表貼出來的 ＝ ApplyFramePosition 貼的
            me.points, tg.points = {}, {}
            RunSnippet({ a1, a2 }, { r1, r2 }, c)
            local wantMe = Applied(NewFrame({ db = me.db, frameKey = me.frameKey, unitKey = me.unitKey, selfSlot = true,
                                              visGate = gate, parent = gate, scale = me.scale }), c + 1)
            -- 上面那行新建的框沒有 points 狀態干擾；snippet 的那一筆在 me.points 裡
            local snMe = Normalize(me.points[#me.points], me)
            check(tag .. " snippet 自己那格 ＝ ApplyFramePosition", SamePt(snMe, wantMe), PtStr(snMe) .. " vs " .. PtStr(wantMe))
            check(tag .. " snippet 只貼一點", #me.points == 1, #me.points)
            local snT = Normalize(tg.points[#tg.points], tg)
            local wantT = Applied(NewFrame({ db = tg.db, frameKey = tg.frameKey, unitKey = tg.unitKey, selfSlot = true,
                                             visGate = gate, parent = gate, scale = tg.scale }), c + 1)
            check(tag .. " snippet 目標條（不錨定）＝ ApplyFramePosition", SamePt(snT, wantT), PtStr(snT) .. " vs " .. PtStr(wantT))
        end
        -- 人數 nil（解除 driver 時清屬性）：不動作
        me.points, tg.points = {}, {}
        RunSnippet({ a1, a2 }, { r1, r2 }, nil)
        check(tag0 .. " 人數 nil 不動作", #me.points == 0 and #tg.points == 0)
    end
end

------------------------------------------------------------
-- 3. 目標條錨在自己那格：五種人數都貼自己那格、位移一樣（跟著走）
------------------------------------------------------------
do
    local me, tg = Setup("RIGHT", false, nil, true)
    Applied(me, 1); Applied(tg, 1)
    local t = PS.SlotTable(tg, "partyplayertarget")
    local ok = true
    for c = 0, 4 do
        local e = t[c]
        if not (e.mode == "h" and e.host == me and e.point == "TOP" and e.relPoint == "BOTTOM"
                and e.x == t[0].x and e.y == t[0].y) then ok = false end
    end
    check("目標條錨在自己那格：五種人數都貼它、位移相同", ok)
end

-- 隊伍框錨在首領上：自己那格排第 n＋1 格就貼第 n＋1 隻首領（同 ns.AnchorHost 的配對）
do
    local me = Setup("DOWN", false, nil, false)
    ns.db.units.party.frame.anchor = { on = true, to = "boss", point = "RIGHT", relPoint = "LEFT", x = -7, y = 3 }
    for i = 1, 5 do ns.frames["boss" .. i] = NewFrame({ frameKey = "boss" .. i, db = { frame = {} } }) end
    Applied(me, 1)
    local t = PS.SlotTable(me, "partyplayer")
    local a, r = PS.SlotAttributes(1, me, t)
    for c = 0, 4 do
        local e = t[c]
        local want = Applied(me, c + 1)
        check("錨在首領 隊友=" .. c .. " 貼第 " .. (c + 1) .. " 隻", e.mode == "h" and e.host == ns.frames["boss" .. (c + 1)])
        check("錨在首領 隊友=" .. c .. " ＝ ApplyFramePosition",
              SamePt({ e.point, e.host, e.relPoint, e.x, e.y }, want), PtStr(want))
        me.points = {}
        RunSnippet({ a }, { r }, c)
        check("錨在首領 隊友=" .. c .. " snippet ＝ ApplyFramePosition", SamePt(me.points[1], want),
              PtStr(me.points[1]) .. " vs " .. PtStr(want))
    end
end

------------------------------------------------------------
-- 5. 錨成一圈 ⇒ 整張回 nil；屬性表清空
------------------------------------------------------------
do
    local me = Setup("DOWN", false, nil, false)
    ns.db.units.party.frame.anchor = { on = true, to = "partytarget", point = "TOP", relPoint = "BOTTOM" }
    Applied(me, 1)
    check("錨成一圈 ⇒ nil", PS.SlotTable(me, "partyplayer", function() return true end) == nil)
    check("沒給 isLoop ⇒ 照算（貼自己的目標條）", (PS.SlotTable(me, "partyplayer") or {})[0] ~= nil)
    local a, r = PS.SlotAttributes(1, me, nil)
    local allClear = r.slot1 == false
    for _, v in pairs(a) do if v ~= false then allClear = false end end
    check("表是 nil ⇒ 屬性全清", allClear)
end

------------------------------------------------------------
-- 6. state driver：party4 先判（巨集取第一個成立的子句），最後是 0
------------------------------------------------------------
do
    local d = PS.SLOT_DRIVER
    local order = {}
    for n in d:gmatch("@party(%d),exists%] %d") do order[#order + 1] = tonumber(n) end
    check("state driver 由多到少", #order == 4 and order[1] == 4 and order[4] == 1, d)
    local okVals = true
    for n, v in d:gmatch("@party(%d),exists%] (%d)") do if n ~= v then okVals = false end end
    check("state driver 值＝token 編號", okVals, d)
    check("state driver 結尾 0", d:match(";%s*0%s*$") ~= nil, d)
end

print(("PartySelfSlots_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
