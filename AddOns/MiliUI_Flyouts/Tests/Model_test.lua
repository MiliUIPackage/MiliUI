-- Core/Model.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Model_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Model_test")
local check, eq = T.check, T.eq

-- 在「只有 Lua 標準函式庫」的環境載入：讀到任何 WoW 全域就會丟錯
local ns = Env.Load(Env.Pure(), { "Core/Model.lua" })
local M = ns.Model
check("載入後有 ns.Model", type(M) == "table")

local function S(id) return { kind = "spell", id = id } end
local function I(id) return { kind = "item", id = id } end
local function Mac(name, body) return { kind = "macro", id = name, text = body } end
local function ids(fly)
    local t = {}
    for i, e in ipairs(fly.entries) do t[i] = tostring(e.id) end
    return table.concat(t, ",")
end

------------------------------------------------------------
-- Valid
------------------------------------------------------------
check("Valid spell", M.Valid(S(133)))
check("Valid 外觀 0（清除外觀）", M.Valid({ kind = "outfit", id = 0 }))
check("Valid 巨集名一個空白", M.Valid(Mac(" ", "/cast x")))
check("拒 未知種類", not M.Valid({ kind = "flyout", id = 1 }))
check("拒 spell id 字串", not M.Valid({ kind = "spell", id = "133" }))
check("拒 spell id 0", not M.Valid(S(0)))
check("拒 NaN", not M.Valid(S(0 / 0)))
check("拒 巨集名空字串", not M.Valid(Mac("", "x")))
check("拒 寵物 GUID 數字", not M.Valid({ kind = "battlepet", id = 5 }))
check("拒 nil", not M.Valid(nil))
check("拒 外觀負數", not M.Valid({ kind = "outfit", id = -1 }))

------------------------------------------------------------
-- Same / Key / Hash
------------------------------------------------------------
check("同種同 id", M.Same(S(1), S(1)))
check("不同種", not M.Same(S(1), I(1)))
check("巨集同名不同內文＝不同", not M.Same(Mac("a", "x"), Mac("a", "y")))
check("巨集同名同內文", M.Same(Mac("a", "x"), Mac("a", "x")))
check("巨集 nil 內文當空字串", M.Same(Mac("a", nil), Mac("a", "")))
local base = function(id) return ({ [101] = 100, [102] = 100 })[id] or id end
check("基礎法術相同視為一樣", M.Same(S(101), S(102), base))
check("沒給 base 就不比基礎法術", not M.Same(S(101), S(102)))
check("物品不吃 base", not M.Same(I(101), I(102), base))
eq("Key spell", M.Key(S(42)), "spell:42")
check("Key 巨集帶雜湊", M.Key(Mac("a", "x")) ~= M.Key(Mac("a", "y")))
eq("Hash 長度 8", #M.Hash("hello world"), 8)
eq("Hash 穩定", M.Hash("abc"), M.Hash("abc"))
eq("Hash 空字串", M.Hash(""), "00001505")       -- 5381
eq("FlyKey 一般", M.FlyKey({ main = S(5) }), "spell:5")
eq("FlyKey 主列帶格號", M.FlyKey({ main = S(5), slot = 73 }), "spell:5@73")

------------------------------------------------------------
-- New / Add / 上限 / 去重
------------------------------------------------------------
local fly, err = M.New(S(1), S(2))
check("New 成功", fly ~= nil, err)
eq("New 內容", ids(fly), "1,2")
check("New 的 main 是複本", fly.main ~= fly.entries[1])
local _, e2 = M.New(S(1), S(1))
eq("New 同一顆", e2, "same")
local _, e3 = M.New(S(1), { kind = "spell", id = "x" })
eq("New 壞的", e3, "invalid")

local ok, why, at = M.Add(fly, S(3))
check("Add 加在最後", ok and at == 3 and ids(fly) == "1,2,3", why)
ok, why = M.Add(fly, S(2))
check("Add 重複被拒", not ok and why == "dupe")
ok, why, at = M.Add(fly, S(9), 1)
check("Add 插第 1 格", ok and at == 1 and ids(fly) == "9,1,2,3")
ok, why, at = M.Add(fly, S(8), 99)
check("Add 位置超出夾到最後", ok and at == 5)
ok, why, at = M.Add(fly, S(7), -3)
check("Add 位置太小夾到 1", ok and at == 1)
ok, why = M.Add(fly, { kind = "nope", id = 1 })
eq("Add 壞的", why, "invalid")
for id = 20, 40 do M.Add(fly, S(id)) end
eq("上限 12", #fly.entries, M.MAX)
ok, why = M.Add(fly, S(99))
eq("滿了", why, "full")
ok, why = M.Add({ main = S(1), entries = { S(1) }, auto = "food" }, S(2))
eq("自動 flyout 拒收", why, "auto")
-- 重複判定帶基礎法術
local f2 = M.New(S(101), S(5))
ok, why = M.Add(f2, S(102), nil, { base = base })
eq("同一基礎法術算重複", why, "dupe")

-- EnsureMain：main 被拖走後再加東西，先把 main 補回第一格（同類插件的地雷 9）
local f3 = { main = S(1), entries = { S(2), S(3) } }
ok = M.Add(f3, S(4))
check("Add 前補回 main", ok and ids(f3) == "1,2,3,4")
local f4 = { main = S(1), entries = {} }
for id = 2, 13 do f4.entries[#f4.entries + 1] = S(id) end
check("EnsureMain 滿的時候補 main", M.EnsureMain(f4) and #f4.entries == 12 and f4.entries[1].id == 1 and f4.entries[12].id == 12)
check("EnsureMain 已經在就不動", not M.EnsureMain(f4))

------------------------------------------------------------
-- Replace / Swap / Move
------------------------------------------------------------
local r = M.New(S(1), S(2)); M.Add(r, S(3))
r.entries[2].key = "F"
local old
ok, why, old = M.Replace(r, 2, I(50))
check("Replace 成功", ok and ids(r) == "1,50,3", why)
eq("Replace 新的接手鍵", r.entries[2].key, "F")
check("Replace 回傳舊的（不帶鍵）", old and old.id == 2 and old.key == nil)
ok, why = M.Replace(r, 2, S(3))
eq("Replace 成另一格已有的", why, "dupe")
ok, why = M.Replace(r, 2, I(50))
eq("Replace 成自己", why, "self")
ok, why = M.Replace(r, 9, S(77))
eq("Replace 不存在的格", why, "invalid")
ok, why = M.Replace(r, "2", S(77))
eq("Replace 索引不是數字", why, "invalid")

local sw = M.New(S(1), S(2)); M.Add(sw, S(3)); sw.entries[1].key = "Q"
check("Swap", M.Swap(sw, 1, 3) and ids(sw) == "3,2,1" and sw.entries[3].key == "Q")
check("Swap 不存在", not M.Swap(sw, 1, 9))
check("Move 往後", M.Move(sw, 1, 3) and ids(sw) == "2,1,3")
check("Move 往前", M.Move(sw, 3, 1) and ids(sw) == "3,2,1")
check("Move 越界夾住", M.Move(sw, 1, 50) and ids(sw) == "2,1,3")
check("Move 不存在", not M.Move(sw, 9, 1))

------------------------------------------------------------
-- Visible / Remove / 解散（缺貨藏著時看可見清單：地雷 8）
------------------------------------------------------------
local v = M.New(S(1), I(10)); M.Add(v, I(11)); M.Add(v, S(2))
local have = function(e) if e.kind == "item" then return e.id == 11 end return true end
local vis = M.Visible(v, have, true)
eq("Visible 藏缺貨", table.concat(vis, ","), "1,3,4")
eq("Visible 不藏", #M.Visible(v, have, false), 4)
eq("Visible 沒給 have", #M.Visible(v, nil, true), 4)
local unknown = function() return nil end
eq("have 回 nil 當成有", #M.Visible(v, unknown, true), 4)

local d = M.New(S(1), S(2))
local removed, dis = M.Remove(d, 2)
check("剩一顆就解散", removed and removed.id == 2 and dis)
local d2 = M.New(S(1), I(10)); M.Add(d2, S(2))
check("WouldDissolve：拿掉 S2 後只剩 S1＋缺貨物品 → 解散", M.WouldDissolve(d2, 3, have, true))
check("WouldDissolve：不藏就不解散", not M.WouldDissolve(d2, 3, have, false))
local _, dis2 = M.Remove(d2, 3, have, true)
check("Remove 回報解散", dis2)
local nr, nd = M.Remove(d2, 9)
check("Remove 不存在", nr == nil and nd == false)

------------------------------------------------------------
-- SetKey：一個鍵只屬於一顆
------------------------------------------------------------
local k = M.New(S(1), S(2)); M.Add(k, S(3))
eq("SetKey 沒有舊主人", M.SetKey(k, 1, "Q"), nil)
eq("SetKey 搶走", M.SetKey(k, 3, "Q"), 1)
check("舊主人失去鍵", k.entries[1].key == nil and k.entries[3].key == "Q")
M.SetKey(k, 3, nil)
eq("SetKey 清掉", k.entries[3].key, nil)
eq("SetKey 不存在", M.SetKey(k, 9, "Z"), nil)

------------------------------------------------------------
-- SortRanks：只在同一法術佔的格位之間排
------------------------------------------------------------
-- 「火球」三個等級散在 1、3、5；中間 2、4 是別的東西
local rk = { main = S(303), entries = { S(303), I(9), S(301), I(8), S(302) } }
local rankOf = function(e)
    if e.kind == "spell" and e.id >= 300 and e.id < 400 then return "火球", e.id - 300 end
end
check("SortRanks 有變", M.SortRanks(rk, rankOf))
eq("SortRanks 結果", ids(rk), "301,9,302,8,303")
check("SortRanks 第二次沒變", not M.SortRanks(rk, rankOf))
-- 沒等級數字的退回 id，有等級的排前面
local rk2 = { main = S(9), entries = { S(9), S(7), S(8) } }
M.SortRanks(rk2, function(e) return "g", (e.id == 9) and 1 or nil end)
eq("有等級的在前，其餘照 id", ids(rk2), "9,7,8")
local rk3 = { main = S(1), entries = { S(1), S(2) } }
check("沒有群組就不動", not M.SortRanks(rk3, function() return nil end))

------------------------------------------------------------
-- Dedupe / Normalize（存檔壞掉）
------------------------------------------------------------
local dd = { main = S(1), entries = { S(1), S(2), S(1), Mac("m", "a"), Mac("m", "a"), Mac("m", "b") } }
eq("Dedupe 去掉兩筆", M.Dedupe(dd), 2)
eq("Dedupe 結果", ids(dd), "1,2,m,m")

local bad = {
    main = { kind = "spell", id = 1, junk = true },
    slot = "x",
    entries = { S(1), "garbage", { kind = "spell" }, S(2), S(2), I(3), Mac("m", nil) },
}
bad.entries[4].key = "Q"
bad.entries[6].key = "Q"
bad.entries[1].key = ""
check("Normalize 留得下", M.Normalize(bad))
eq("Normalize 清掉壞的與重複", ids(bad), "1,2,3,m")
check("Normalize main 去雜欄位", bad.main.junk == nil)
check("Normalize slot 型別不對清掉", bad.slot == nil)
eq("Normalize 巨集補空內文", bad.entries[4].text, "")
check("Normalize 空字串鍵清掉", bad.entries[1].key == nil)
check("Normalize 重複的鍵後者讓出", bad.entries[2].key == "Q" and bad.entries[3].key == nil)
check("Normalize 只剩一顆＝不能用", not M.Normalize({ main = S(1), entries = { S(1) } }))
check("Normalize main 壞了", not M.Normalize({ main = { kind = "x" }, entries = { S(1), S(2) } }))
check("Normalize 不是表", not M.Normalize("x"))
check("Normalize entries 不是表", not M.Normalize({ main = S(1), entries = 5 }))
check("Normalize 自動 flyout 空的也行", M.Normalize({ main = Mac("x", "#mfly food"), entries = {}, auto = "food" }))
local many = { main = S(1), entries = {} }
for id = 1, 20 do many.entries[id] = S(id) end
M.Normalize(many)
eq("Normalize 截到 12", #many.entries, 12)
check("Normalize 非巨集的 text 清掉", (function()
    local t = { main = S(1), entries = { S(1), { kind = "spell", id = 2, text = "x" } } }
    M.Normalize(t); return t.entries[2].text == nil
end)())

T.done()
