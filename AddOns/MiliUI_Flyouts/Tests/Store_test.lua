-- Core/Store.lua 的離線測試（不進 TOC）：帳號層清單＋每角色的使用記錄（決策 J-1～J-8）
--   lua AddOns/MiliUI_Flyouts/Tests/Store_test.lua
-- 兩個角色綁在同一份 sv 上（A、B），驗各自一份、同步、改成獨立、改回同步、刪除、懸空記錄的清洗
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Store_test")
local check, eq = T.check, T.eq

local ns = Env.Load(Env.Pure(), { "Core/Model.lua", "Core/Store.lua" })
local Store, Model = ns.Store, ns.Model

local function S(id) return { kind = "spell", id = id } end
local function Fly(a, b) return Model.New(S(a), S(b)) end
local function ids(list)
    local t = {}
    for i, f in ipairs(list) do t[i] = tostring(f.id) end
    return table.concat(t, ",")
end

------------------------------------------------------------
-- 建立、使用、拿掉
------------------------------------------------------------
local sv = { chars = {} }
local A = Store.Bind(sv, "A")
local B = Store.Bind(sv, "B")
eq("空的", #A:List(), 0)
local f1 = A:Create(Fly(1, 2), { host = "ActionButton3", slot = 3 })
eq("編號從 1 起", f1.id, 1)
eq("擁有者＝建立的角色", f1.owner, "A")
eq("A 在用", ids(A:List()), "1")
eq("使用記錄帶格號", A:UseOf(f1).slot, 3)
eq("宿主框名", A:UseOf(f1).host, "ActionButton3")
B:Rebuild()
eq("只出現在放過的角色：B 沒有（決策 J-1 第 3 點）", #B:List(), 0)
eq("B 的清單頁看得到 A 的", ids(B:Mine("A")), "1")
eq("B 看到的其他角色", table.concat(B:Characters(), ","), "A")
eq("A 自己看其他角色：沒有", #A:Characters(), 0)

-- 拿掉＝不再用，清單裡還在
check("拿掉", A:Drop(f1, "discard", 100))
eq("A 不再用", #A:List(), 0)
check("清單裡還在", A:Get(1) == f1)
eq("最近拿掉的", A:Recent()[1].id, 1)
eq("最近拿掉的記下格號", A:Recent()[1].slot, 3)
eq("A 的頁面仍列著（自己建立的）", ids(A:Mine()), "1")
A:Add(1, { slot = 3 })
eq("再用：最近拿掉的那筆清掉", #A:Recent(), 0)

------------------------------------------------------------
-- (a) 拿別的角色的來用：獨立（Copy 再 Add）或同步（Add 同一個 id）——Library.Place／Choose 走的就是這兩條
------------------------------------------------------------
local copy = B:Copy(1)
B:Add(copy.id)
check("獨立：新的 id", copy.id ~= 1)
eq("獨立：擁有者是 B", copy.owner, "B")
eq("獨立：記來源", copy.src, 1)
check("獨立：內容是深拷貝", copy.entries ~= f1.entries and copy.entries[2].id == 2)
copy.entries[2].id = 99
eq("獨立：改 B 的不影響 A", f1.entries[2].id, 2)
eq("沒人跟 1 同步", A:Synced(1), false)
B:Drop(copy)
B:Add(1)
check("同步：同一個 id", B:List()[1] == f1)
eq("同步：誰在用", table.concat(A:Users(1), ","), "A,B")
check("同步：A 看得到", A:Synced(f1))
eq("Others（A 的角度）", table.concat(A:Others(1), ","), "B")
check("已經在用：Add 回原本那筆、不重複", B:Add(1) == B:UseOf(1) and #B:List() == 1)
f1.name = "火"
eq("同步：一邊改內容另一邊就是新內容", B:Get(B:List()[1].id).name, "火")

-- 主列格號互不影響（決策 J-2：格號跟角色）
B:UseOf(f1).slot = 27
eq("A 的格號", A:UseOf(f1).slot, 3)
eq("B 的格號", B:UseOf(f1).slot, 27)
A:UseOf(f1).last = S(2)
eq("上次用的也是每角色", B:UseOf(f1).last, nil)

------------------------------------------------------------
-- (b) 改成獨立：只有我這邊換成複本，其他人不受影響
------------------------------------------------------------
local mine = B:Detach(f1)
check("B 得一份複本", mine and mine.id ~= 1)
eq("複本記來源", mine.src, 1)
eq("B 的格號留著", B:UseOf(mine).slot, 27)
eq("A 照用原本那份", table.concat(A:Users(1), ","), "A")
eq("B 用複本", table.concat(A:Users(mine.id), ","), "B")
local _, e2 = A:Detach(f1)
eq("只有自己在用：本來就獨立", e2, "alone")

------------------------------------------------------------
-- (c) 改回跟來源同步：以對方為準、使用記錄留著、原本那份留在清單
------------------------------------------------------------
B:UseOf(mine).last = S(99)                -- 只在 B 那份裡才有的一顆
mine.entries[2] = S(99)
check("內容不一樣", not Store.SameContent(mine, f1))
check("改回同步", B:SyncWith(mine, f1))
eq("B 現在用 1", ids(B:List()), "1")
eq("B 的格號留著", B:UseOf(f1).slot, 27)
eq("上次用的在新內容裡沒有：清掉", B:UseOf(f1).last, nil)
check("B 原本那份留在清單", B:Get(mine.id) == mine)
eq("沒人用它", #B:Users(mine.id), 0)
eq("B 的頁面：在用的在前、自己建立沒在用的照編號在後", ids(B:Mine()), "1," .. copy.id .. "," .. mine.id)
eq("已經在用 target：拒絕", select(2, B:SyncWith(mine, f1)), "already")
eq("自己跟自己：拒絕", select(2, B:SyncWith(f1, f1)), "same")
local auto = A:Create({ auto = "food", main = { kind = "macro", id = "食物", text = "#mfly:food" }, entries = {} })
eq("自動彈出列不能同步", select(2, A:SyncWith(f1, auto)), "auto")
eq("自動彈出列不能同步（反過來也是）", select(2, A:SyncWith(auto, f1)), "auto")

------------------------------------------------------------
-- (d) 刪除：所有角色的使用記錄、最近拿掉的一起清；從它複製來的不再有來源
------------------------------------------------------------
local before = sv.nextFly
check("刪除", A:Delete(1))
eq("清單裡沒了", A:Get(1), nil)
eq("A 不再用", A:UseOf(1), nil)
B:Rebuild()
eq("B 的使用記錄也清了", B:UseOf(1), nil)
eq("複本的來源清掉", mine.src, nil)
local f9 = A:Create(Fly(7, 8))
check("編號不重用", f9.id == before)

------------------------------------------------------------
-- 載入清洗：懸空的使用記錄（被別的角色刪掉）、重複、壞的型別；舊模型的每角色欄位
------------------------------------------------------------
local sv2 = {
    nextFly = 2,
    flyouts = { [5] = Fly(1, 2), [6] = "junk", [7] = { main = S(1), entries = { S(1) } } },
    chars = {
        A = { use = { { id = 5, slot = "x", host = 3 }, { id = 5 }, { id = 404 }, "junk" },
              recent = { { id = 5, t = 1, why = "discard" }, { id = 404, t = 1, why = "discard" }, { id = 5, t = 1, why = "??" } },
              hosts = { x = 1 }, last = { y = 2 } },
        B = "junk",
    },
}
Store.Clean(sv2, function(f) if type(f) == "table" and Model.Normalize(f) then return f end end)
eq("壞的彈出列丟掉", sv2.flyouts[6], nil)
eq("一顆的丟掉", sv2.flyouts[7], nil)
eq("id 寫回記錄", sv2.flyouts[5].id, 5)
eq("編號修正到最大之後", sv2.nextFly, 6)
eq("使用記錄：懸空的、重複的、壞的丟掉", #sv2.chars.A.use, 1)
eq("型別壞的欄位清掉", sv2.chars.A.use[1].slot, nil)
eq("最近拿掉的：懸空的、原因不認得的丟掉", #sv2.chars.A.recent, 1)
eq("舊模型的 hosts 丟掉（決策 J-7）", sv2.chars.A.hosts, nil)
eq("舊模型的 last 丟掉", sv2.chars.A.last, nil)
local C = Store.Bind(sv2, "A")
eq("清洗後綁定：A 在用 5", ids(C:List()), "5")

-- 最近拿掉的上限
local sv3 = { chars = {} }
local D = Store.Bind(sv3, "D")
for i = 1, Store.RECENT_MAX + 3 do
    local f = D:Create(Fly(i, i + 100))
    D:Drop(f, "dissolved", i)
end
eq("最近拿掉的最多 RECENT_MAX 筆", #D:Recent(), Store.RECENT_MAX)
eq("新的在前", D:Recent()[1].t, Store.RECENT_MAX + 3)
D:Drop(D:Get(1))
eq("沒給原因的拿掉不記", #D:Recent(), Store.RECENT_MAX)

-- SameContent 不看 id／owner／src
local x, y = Fly(1, 2), Fly(1, 2)
x.id, y.id, x.owner, y.owner = 1, 2, "A", "B"
check("內容一樣", Store.SameContent(x, y))
y.shape = { side = "TOP" }
check("形狀不一樣就不一樣", not Store.SameContent(x, y))

------------------------------------------------------------
-- 還沒放成（pend，決策 K-1／K-4）：最近拿掉的那筆先留著；放成才清；沒放成原樣；重載時登入清洗退掉
------------------------------------------------------------
do
    local sv4 = { chars = {} }
    local P = Store.Bind(sv4, "P")
    local f = P:Create(Fly(1, 2), { slot = 5 })
    P:Drop(f, "discard", 10)
    eq("拿掉：最近拿掉的有它", #P:Recent(), 1)
    P:Add(f.id, nil, {})
    check("pend：在用", P:UseOf(f) ~= nil and P:Pending(f) ~= nil)
    eq("pend：最近拿掉的那筆先留著", P:RecentOf(f) and P:RecentOf(f).slot, 5)
    P:Unplace(f)
    eq("沒放成：不再用", P:UseOf(f), nil)
    eq("沒放成：最近拿掉的那筆原樣（含格號）", P:RecentOf(f) and P:RecentOf(f).slot, 5)
    check("沒放成：清單裡還在", P:Get(f.id) == f)
    P:Add(f.id, nil, {})
    P:Settle(f)
    eq("放成：pend 清掉", P:Pending(f), nil)
    eq("放成：最近拿掉的那筆清掉", P:RecentOf(f), nil)
    -- temp：為了這次放置複製的那份，沒放成整筆刪
    local src = P:Create(Fly(3, 4))
    local tmp = P:Copy(src.id)
    P:Add(tmp.id, nil, { temp = true, ask = src.id })
    P:Unplace(tmp)
    eq("temp 沒放成：整筆刪", P:Get(tmp.id), nil)
    -- 拿在游標上時重載：登入清洗退掉（temp 整筆刪、其餘只是不再用、最近拿掉的原樣）
    P:Drop(f, "discard", 20)
    P:Add(f.id, nil, {})
    local tmp2 = P:Copy(src.id)
    P:Add(tmp2.id, nil, { temp = true, ask = src.id })
    Store.Clean(sv4, function(x) return x end)
    local P2 = Store.Bind(sv4, "P")
    eq("重載：pend 的退掉（不在用）", P2:UseOf(f.id), nil)
    eq("重載：最近拿掉的那筆還在", P2:RecentOf(f.id) and P2:RecentOf(f.id).t, 20)
    eq("重載：temp 的整筆刪", P2:Get(tmp2.id), nil)
    check("重載：沒 pend 的照用", P2:UseOf(src.id) ~= nil)
    -- UserCount 快取：改動後失效
    local Q = Store.Bind(sv4, "Q")
    eq("人數", P2:UserCount(src.id), 1)
    Q:Add(src.id)
    P2:Rebuild()
    eq("人數：改動後重算", P2:UserCount(src.id), 2)
    check("Synced 走快取", P2:Synced(src.id))
end

T.done()
