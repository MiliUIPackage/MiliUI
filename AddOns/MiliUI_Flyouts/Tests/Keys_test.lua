-- Core/Keys.lua 的離線測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Keys_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Keys_test")
local check, eq = T.check, T.eq

local ns = Env.Load(Env.Pure(), { "Core/Keys.lua" })
local K = ns.Keys

local function join(t, n)
    local out = {}
    for i = 1, n do out[i] = tostring(t[i]) end
    return table.concat(out, " ")
end

------------------------------------------------------------
-- Normalize / Split / Prefix
------------------------------------------------------------
eq("小寫轉大寫", K.Normalize("q"), "Q")
eq("修飾鍵排序", K.Normalize("shift-ctrl-alt-x"), "ALT-CTRL-SHIFT-X")
eq("CONTROL 別名", K.Normalize("CONTROL-1"), "CTRL-1")
eq("CMD 別名＝META", K.Normalize("cmd-1"), "META-1")
eq("ALT-CTRL-SHIFT-META 全帶", K.Normalize("META-SHIFT-CTRL-ALT-F1"), "ALT-CTRL-SHIFT-META-F1")
eq("減號本身", K.Normalize("-"), "-")
eq("SHIFT-減號", K.Normalize("shift--"), "SHIFT--")
eq("等號", K.Normalize("="), "=")
eq("重複的修飾鍵", K.Normalize("SHIFT-SHIFT-1"), "SHIFT-1")
eq("單獨修飾鍵不算", K.Normalize("SHIFT"), nil)
eq("LSHIFT 不算", K.Normalize("LSHIFT"), nil)
eq("帶修飾的單獨修飾鍵也不算", K.Normalize("CTRL-LALT"), nil)
eq("左鍵不行", K.Normalize("BUTTON1"), nil)
eq("右鍵帶修飾也不行", K.Normalize("SHIFT-BUTTON2"), nil)
eq("側鍵可以", K.Normalize("button4"), "BUTTON4")
eq("滾輪可以", K.Normalize("ctrl-mousewheelup"), "CTRL-MOUSEWHEELUP")
eq("空字串", K.Normalize(""), nil)
eq("nil", K.Normalize(nil), nil)
eq("數字型別", K.Normalize(5), nil)
eq("只有前綴", K.Normalize("SHIFT-"), nil)
eq("非修飾鍵的前綴保留原樣", K.Normalize("NUMPAD-1"), "NUMPAD-1")
local mods, base = K.Split("alt-shift-q")
check("Split", mods.ALT and mods.SHIFT and not mods.CTRL and base == "Q")
eq("Prefix", K.Prefix("shift-alt-3"), "ALT-SHIFT-")
eq("Prefix 無修飾", K.Prefix("3"), "")
eq("Prefix 壞的", K.Prefix(nil), "")
check("HasModifier", K.HasModifier("CTRL-1") and not K.HasModifier("1"))
check("IsMouse", K.IsMouse("BUTTON5") and K.IsMouse("MOUSEWHEELDOWN") and not K.IsMouse("B"))
eq("預設 12 個", #K.DEFAULT, 12)
eq("關閉鍵", K.CLOSE[1], "ESCAPE")

------------------------------------------------------------
-- Assign：自己的 → 格位 → 預設同號 → 預設第一個沒人用的
------------------------------------------------------------
eq("全預設", join(K.Assign(4), 4), "1 2 3 4")
eq("12 顆", join(K.Assign(12), 12), "1 2 3 4 5 6 7 8 9 0 - =")
eq("0 顆", next(K.Assign(0)), nil)

-- 第 3 顆自己的鍵是 1：1 被佔，第 1 顆撿預設裡第一個沒人用的
eq("自己的鍵優先、被佔的撿空的",
    join(K.Assign(4, { nil, nil, "1" }), 4), "3 2 1 4")
-- 不能讓第 2 顆撿走 1 再害第 1 顆連鎖錯位：同號的先配完
eq("同號先配完再撿", join(K.Assign(3, { nil, "3" }), 3), "1 3 2")
-- 格位鍵
eq("格位鍵", join(K.Assign(3, nil, { "Q", "W", "E" }), 3), "Q W E")
eq("格位鍵缺幾格", join(K.Assign(3, nil, { "Q", nil, "E" }), 3), "Q 2 E")
eq("自己的鍵蓋過格位鍵（同一個鍵）",
    join(K.Assign(3, { nil, nil, "Q" }, { "Q", "W", "E" }), 3), "1 W Q")
-- 格位鍵的格子跟別顆自己的鍵撞：退回預設
eq("格位鍵被佔退回預設", join(K.Assign(2, { nil, "Q" }, { "Q" }), 2), "1 Q")
-- 鍵名正規化
eq("自己的鍵正規化", join(K.Assign(2, { "shift-q" }), 2), "SHIFT-Q 2")
eq("自己的鍵壞的當沒設", join(K.Assign(2, { "SHIFT" }), 2), "1 2")
-- 兩顆設了同一個自己的鍵：先到先得
eq("同一個自己的鍵先到先得（後者退回同號預設）", join(K.Assign(2, { "Q", "Q" }), 2), "Q 2")
-- 鍵集合（手把擴充點）
eq("自訂鍵集合", join(K.Assign(3, nil, nil, { "A", "B", "C" }), 3), "A B C")
-- 用完了：集合只有 2 個卻有 3 顆
local a = K.Assign(3, nil, nil, { "A", "B" })
check("鍵不夠時最後一顆是 nil", a[1] == "A" and a[2] == "B" and a[3] == nil)
-- 預設集合裡有人自己設走了好幾個
eq("撿剩下的", join(K.Assign(4, { nil, nil, "1", "2" }), 4), "3 4 1 2")

------------------------------------------------------------
-- Plan：修飾鍵版本、宿主鍵＝挑選鍵
------------------------------------------------------------
local function planStr(plan)
    local t = {}
    for _, p in ipairs(plan) do t[#t + 1] = p.key .. ">" .. p.index end
    return table.concat(t, " ")
end
local assigned = K.Assign(3)
local plan, shared = K.Plan(assigned, { "F" })
eq("宿主鍵沒修飾：只有原本的", planStr(plan), "1>1 2>2 3>3")
eq("沒有共用", next(shared), nil)

plan, shared = K.Plan(assigned, { "SHIFT-F" })
eq("宿主帶 SHIFT：加 SHIFT 版本", planStr(plan), "1>1 2>2 3>3 SHIFT-1>1 SHIFT-2>2 SHIFT-3>3")

plan = K.Plan(assigned, { "SHIFT-F", "ctrl-g", "SHIFT-H" })
eq("兩種修飾各一組、同前綴不重複",
    planStr(plan), "1>1 2>2 3>3 SHIFT-1>1 SHIFT-2>2 SHIFT-3>3 CTRL-1>1 CTRL-2>2 CTRL-3>3")

-- 本身已帶修飾鍵的挑選鍵不再加
plan = K.Plan({ "1", "ALT-2" }, { "SHIFT-F" })
eq("已帶修飾的不加", planStr(plan), "1>1 ALT-2>2 SHIFT-1>1")

-- 修飾鍵版本剛好是另一格的挑選鍵：不重複綁
plan = K.Plan({ "1", "SHIFT-1" }, { "SHIFT-F" })
eq("不跟既有挑選鍵撞", planStr(plan), "1>1 SHIFT-1>2")

-- 宿主的鍵就是第 1 格的挑選鍵（flyout 掛在「1」那顆上）
plan, shared = K.Plan(assigned, { "1" })
eq("宿主鍵＝挑選鍵記在 shared", shared["1"], 1)
eq("plan 不變", planStr(plan), "1>1 2>2 3>3")

-- 宿主 SHIFT-2、第 2 格是 2：修飾版本 SHIFT-2 也記成 shared
plan, shared = K.Plan(assigned, { "SHIFT-2" })
eq("修飾版本＝宿主鍵記在 shared", shared["SHIFT-2"], 2)
check("修飾版本仍在 plan 裡", planStr(plan):find("SHIFT-2>2", 1, true) ~= nil)

-- 有洞的 assigned（鍵用完了）
plan = K.Plan({ "A", nil, "C" }, {})
eq("跳過 nil", planStr(plan), "A>1 C>3")
plan = K.Plan({}, nil)
eq("空的", #plan, 0)
-- 宿主鍵寫法不正規也認得
plan, shared = K.Plan(K.Assign(2), { "shift-control-q", "2" })
eq("宿主鍵正規化後比對", shared["2"], 2)
check("修飾前綴正規化", planStr(plan):find("CTRL-SHIFT-1>1", 1, true) ~= nil)

-- 設定頁的按鍵擷取（A4）：鍵名正規化與拒收規則
local C = K.Capture
eq("ESC＝取消", C("ESCAPE"), "cancel")
eq("滑鼠左鍵＝取消", C("LeftButton"), "cancel")
eq("滑鼠右鍵＝取消", C("RightButton", false, true), "cancel")
eq("Backspace＝還原", C("BACKSPACE"), "clear")
eq("Delete＝還原", C("DELETE"), "clear")
eq("Shift-Backspace 是一般的鍵", C("BACKSPACE", false, false, true), "SHIFT-BACKSPACE")
eq("單獨的修飾鍵不算", C("LSHIFT", false, false, true), nil)
eq("單獨的 Ctrl 不算", C("RCTRL", false, true), nil)
eq("UNKNOWN 不算", C("UNKNOWN"), nil)
eq("一般鍵", C("Q"), "Q")
eq("小寫轉大寫", C("q"), "Q")
eq("修飾鍵順序固定", C("Q", true, true, true), "ALT-CTRL-SHIFT-Q")
eq("中鍵", C("MiddleButton"), "BUTTON3")
eq("側鍵", C("Button4", false, false, true), "SHIFT-BUTTON4")
eq("滾輪", C("MOUSEWHEELUP", false, true), "CTRL-MOUSEWHEELUP")
eq("Meta", C("F", false, false, false, true), "META-F")
eq("空字串", C(""), nil)
eq("非字串", C(nil), nil)

T.done()
