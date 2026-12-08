-- Tests/restricted.lua（受限環境 harness）的示範與自我測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Restricted_test.lua
--
-- A2 的 Snippets_test 會照這裡的寫法測真的片段；這支用假片段把 harness 每一項能力走一遍，
-- 同時證明 harness 本身照暴雪原始碼的規則在擋。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local R = dofile(here .. "/restricted.lua")
local T = Env.Suite("Restricted_test")
local check, eq, throws = T.check, T.eq, T.throws

------------------------------------------------------------
-- 1. 片段的編譯規則
------------------------------------------------------------
check("一般片段編得過", R.Check("local a = 1\nif a ~= 2 then owner:Show() end"))
check("拒 function 關鍵字", not R.Check("local f = function() end"))
check("連字串裡的 function 也拒（遊戲照原字串比對）", not R.Check("local s = 'function'"))
check("拒直接建表", not R.Check("local t = {}"))
check("拒 goto", not R.Check("goto done\n::done::"))
check("拒 //", not R.Check("local a = 7 // 2"))
check("拒位元 &", not R.Check("local a = 1 & 2"))
check("拒位元 ~", not R.Check("local a = ~1"))
check("拒 <<", not R.Check("local a = 1 << 2"))
check("拒 <const>", not R.Check("local a <const> = 1"))
check("字串裡的 | 不算位元運算", R.Check("local s = '|cffff0000x|r'"))
check("註解裡的 // 不算", R.Check("local a = 1 -- a // b"))
check("~= 不算位元運算", R.Check("local a = (1 ~= 2)"))
check("簽章字元檢查", not R.Check("return", "self,(x)"))
local ok, err = R.Check("local = 1")
check("語法錯誤回報", not ok and err ~= nil)

------------------------------------------------------------
-- 2. 世界、header、子程序、跨片段共用的環境
------------------------------------------------------------
local W = R.New({ state = { "held", "picked" } })
local root = W:Frame("TestRoot", { header = true })
local menu = W:Frame("TestMenu", { header = true, shown = false })
local entry = W:Frame("TestEntry1", { button = true, parent = menu })
local host = W:Frame("ActionButton1", { button = true })
local plain = W:Frame("PlainFrame", { protected = false })

root:SetFrameRef("menu", menu)
root:SetAttribute("sub-open", [[
    local f = ...
    local m = owner:GetFrameRef("menu")
    m:Show()
    owner:SetAttribute("open", f)
    held = f
]])
root:SetAttribute("sub-shut", [[
    owner:GetFrameRef("menu"):Hide()
    owner:SetAttribute("open", nil)
    held = nil
]])
root:Execute([[ owner:RunAttribute("sub-open", 3) ]])
check("子程序 Show 了 menu", menu.shown)
eq("子程序寫 attribute", root.attrs.open, 3)
eq("環境全域跨片段保留", W:Peek(root, "held"), 3)
check("statehidden 跟著清", menu.attrs.statehidden == nil)
root:Execute([[ if held == 3 then owner:RunAttribute("sub-shut") end ]])
check("另一個片段讀到同一張環境", not menu.shown and root.attrs.open == nil)
eq("statehidden 設上", menu.attrs.statehidden, true)

------------------------------------------------------------
-- 3. 白名單：沒列名的全域丟錯、宣告過的 state 可讀寫
------------------------------------------------------------
throws("讀非白名單全域（GetTime）", function() root:Execute("local t = GetTime()") end, "GetTime")
throws("讀非白名單全域（CreateFrame）", function() root:Execute("local f = CreateFrame") end, "CreateFrame")
throws("寫沒宣告的環境全域（漏了 local）", function() root:Execute("armed = 1") end, "armed")
root:Execute([[ picked = strmatch("spell:123", "^(%a+):") ]])
eq("白名單字串函式可用＋state 寫入", W:Peek(root, "picked"), "spell")
root:Execute([[ owner:SetAttribute("split", select(2, strsplit(";", "a;b;c"))) ]])
eq("strsplit", root.attrs.split, "b")
root:Execute([[ local t = newtable(1, 2, 3); owner:SetAttribute("n", #t) ]])
eq("newtable", root.attrs.n, 3)
-- 戰鬥中插件 Lua 不能 Execute（會記違規），所以用狀態驅動器那條遊戲端的路徑來跑
local probe = W:Frame("Probe", { header = true })
probe.attrs["_onstate-c"] = [[ self:SetAttribute("ic", PlayerInCombat() and true or false) ]]
W:SetCombat(true)
W:SetState(probe, "c", 1)
eq("PlayerInCombat 跟著世界", probe.attrs.ic, true)
eq("（這條路徑不算違規）", #W.violations, 0)
W:SetCombat(false)
-- 受限環境的 GetActionInfo 對坐騎只給種類（暴雪 scrubActionInfo）
W.api.GetActionInfo = function(slot)
    if slot == 1 then return "spell", 133, "spell" end
    return "summonmount", 777
end
root:Execute([[
    local k, id = GetActionInfo(1); owner:SetAttribute("a1", k .. ":" .. tostring(id))
    local k2, id2 = GetActionInfo(2); owner:SetAttribute("a2", k2 .. ":" .. tostring(id2))
]])
eq("法術有編號", root.attrs.a1, "spell:133")
eq("坐騎只有種類", root.attrs.a2, "summonmount:nil")
root:Execute([[ owner:SetAttribute("ty", type(owner)) ]])
eq("handle 的 type 是 userdata", root.attrs.ty, "userdata")

------------------------------------------------------------
-- 4. handle 的參數檢查
------------------------------------------------------------
throws("SetAttribute 拒 table", function() root:Execute([[ owner:SetAttribute("t", newtable()) ]]) end, "Invalid attribute value")
throws("SetAttribute 拒底線開頭", function() root:Execute([[ owner:SetAttribute("_x", 1) ]]) end, "Invalid attribute name")
root:Execute([[ owner:SetAttribute("h", owner:GetFrameRef("menu")) ]])
check("SetAttribute 收 handle", W.frameOf[root.attrs.h] == menu)
eq("GetAttribute 讀不到底線開頭", (function() root.attrs._secret = 1; root:Execute([[ owner:SetAttribute("r", tostring(owner:GetAttribute("_secret"))) ]]); return root.attrs.r end)(), "nil")
root:SetFrameRef("plain", plain)
throws("SetPoint 對象必須是保護框", function()
    root:Execute([[ owner:GetFrameRef("menu"):SetPoint("TOP", owner:GetFrameRef("plain"), "BOTTOM", 0, 0) ]])
end, "Invalid relative frame handle")
throws("SetPoint 錨點名稱檢查", function() root:Execute([[ owner:GetFrameRef("menu"):SetPoint("MIDDLE") ]]) end, "Invalid point")
throws("SetPoint 不認得的字串", function() root:Execute([[ owner:GetFrameRef("menu"):SetPoint("TOP", "UIParent") ]]) end, "Invalid relative frame id")
root:SetFrameRef("host", host)
root:Execute([[
    local m = owner:GetFrameRef("menu")
    m:ClearAllPoints()
    m:SetPoint("BOTTOM", owner:GetFrameRef("host"), "TOP", 0, 4)
]])
eq("SetPoint 錨到保護框", menu.points[1][2], host)
eq("SetPoint 位移", menu.points[1][5], 4)
root:Execute([[ owner:GetFrameRef("menu"):SetPoint("CENTER", "$parent", 10, 20) ]])
eq("$parent 沒有父框＝畫面", menu.points[2][2], "$screen")
eq("數字位移的簡寫", menu.points[2][4], 10)
throws("SetParent 對象必須是保護框", function() root:Execute([[ owner:GetFrameRef("menu"):SetParent(owner:GetFrameRef("plain")) ]]) end, "SetParent")
throws("SetBindingClick 目標名不能有冒號", function() root:Execute([[ owner:SetBindingClick(true, "1", "A:B") ]]) end, "click target")
throws("handle 沒有的方法", function() root:Execute([[ owner:SetScript("OnClick") ]]) end, "SetScript")

------------------------------------------------------------
-- 5. 綁定：片段內 SetBindingClick／ClearBindings，按鍵 → 點擊 entry → 照屬性施放
------------------------------------------------------------
entry.attrs.type = "spell"
entry.attrs.spell = 133
root:SetFrameRef("entry1", entry)
root:Execute([[
    owner:ClearBindings()
    owner:SetBindingClick(true, "1", owner:GetFrameRef("entry1"), "Key")
    owner:SetBindingClick(true, "ESCAPE", "TestRoot", "close")
]])
eq("綁定清單", W:BindingsOf(root), "1>TestEntry1:Key ESCAPE>TestRoot:close")
check("按 1 點到 entry", W:Press("1", true))
eq("施放記錄", W.actions[1] and W.actions[1].spell, 133)
eq("用的虛擬按鍵", W.actions[1] and W.actions[1].button, "Key")
check("沒綁的鍵", not W:Press("2", true))
root:Execute([[ owner:ClearBindings() ]])
eq("ClearBindings", W:BindingsOf(root), "")

------------------------------------------------------------
-- 6. WrapScript：前置 → 原 handler → 後置
------------------------------------------------------------
local hostClicks = 0
host.onClick = function() hostClicks = hostClicks + 1 end
root:WrapScript(host, "OnClick", [[
    if owner:GetAttribute("host-" .. self:GetName()) and not down then
        owner:RunAttribute("sub-open", 1)
        return false
    end
    if button == "RightButton" then return "LeftButton", "swapped" end
    return nil, "plain"
]], [[
    owner:SetAttribute("post", message .. ":" .. button)
]])
W:Click(host, "LeftButton", false)
eq("沒掛 flyout：原 handler 照跑", hostClicks, 1)
eq("後置收到 message", root.attrs.post, "plain:LeftButton")
root:SetAttribute("host-ActionButton1", 1)
W:Click(host, "LeftButton", false)
eq("前置回 false：原 handler 不跑", hostClicks, 1)
check("前置開了選單", menu.shown)
root.attrs.host = nil
root:SetAttribute("host-ActionButton1", nil)
W:Click(host, "RightButton", false)
eq("前置換按鍵、後置看到換過的", root.attrs.post, "swapped:LeftButton")
-- 包兩層：後包的在外層、先跑
root:WrapScript(host, "OnClick", [[ owner:SetAttribute("order", "outer"); return nil, "o" ]],
    [[ owner:SetAttribute("order", owner:GetAttribute("order") .. ">outerpost") ]])
W:Click(host, "LeftButton", false)
eq("兩層包裝的順序", root.attrs.order, "outer>outerpost")

------------------------------------------------------------
-- 7. CallMethod：插件那側的函式；出錯不中斷片段
------------------------------------------------------------
local got
root.OnOpened = function(self, f, tbl) got = { f = f, tbl = tbl } end
root.Broken = function() error("boom") end
root:Execute([[
    owner:CallMethod("OnOpened", 7, newtable(1))
    owner:CallMethod("Broken")
    owner:CallMethod("Missing")
    owner:SetAttribute("after", true)
]])
eq("CallMethod 傳參數", got and got.f, 7)
eq("CallMethod 的 table 參數被 scrub 掉", got and got.tbl, nil)
eq("CallMethod 記錄", W.calls[1].method, "OnOpened")
eq("插件函式出錯記成 soft error", #W.softErrors, 2)
eq("片段繼續跑", root.attrs.after, true)

------------------------------------------------------------
-- 8. 拖放：前置的回傳決定游標與原 handler
------------------------------------------------------------
local dropped = 0
host.OnReceiveDrag = function() dropped = dropped + 1 end
root:WrapScript(host, "OnReceiveDrag", [[
    if kind == "spell" and select(2, ...) == 999 then return "clear" end
    if kind == "mount" then return false end
    if kind == "item" then return "message", value end
]], [[ owner:SetAttribute("dropmsg", message) ]])
W.cursor = { "spell", 5, "spell", 999 }
W:Drag(host, "OnReceiveDrag")
check("回 clear：游標清空、原 handler 不跑", W.cursor == nil and dropped == 0)
W.cursor = { "mount", 1 }
W:Drag(host, "OnReceiveDrag")
check("回 false：取消", dropped == 0 and W.cursor[1] == "mount")
W.cursor = { "item", 6948 }
W:Drag(host, "OnReceiveDrag")
check("回 message：原 handler 照跑、後置收到", dropped == 1 and root.attrs.dropmsg == 6948)
W.cursor = { "macro", 3 }
W:Drag(host, "OnReceiveDrag")
eq("回 nil：照常", dropped, 2)
root:WrapScript(host, "OnDragStart", [[ return "clear", "spell", 133 ]])
W.cursor = { "item", 1 }
W:Drag(host, "OnDragStart")
check("回 clear＋新種類：換成新東西（游標照遊戲的法術形狀）", W.cursor and W.cursor[1] == "spell" and W.cursor[4] == 133)

------------------------------------------------------------
-- 9. 狀態驅動器（換頁）
------------------------------------------------------------
local pager = W:Frame("TestPager", { header = true })
pager:SetFrameRef("root", root)
pager:SetAttribute("_onstate-page", [[ self:GetFrameRef("root"):RunAttribute("sub-open", newstate) ]])
W:SetState(pager, "page", 5)
eq("_onstate 經 frameref 叫 root 的子程序", root.attrs.open, 5)
eq("子程序用的是 root 的環境", W:Peek(root, "held"), 5)

-- _onattributechanged
local watcher = W:Frame("Watcher", { header = true })
watcher.attrs._onattributechanged = [[ if name == "go" then self:SetAttribute("seen", value) end ]]
watcher:SetAttribute("go", "yes")
eq("_onattributechanged", watcher.attrs.seen, "yes")

------------------------------------------------------------
-- 10. 戰鬥鎖：插件 Lua 動保護框被擋，片段照做
------------------------------------------------------------
W:SetCombat(true)
root:SetAttribute("fromLua", 1)
root:SetFrameRef("x", host)
menu:Show()
root:WrapScript(entry, "OnClick", "return")
root:Execute("owner:SetAttribute('fromSnippetViaExecute', 1)")
eq("戰鬥中違規四筆以上", #W.violations >= 4, true)
eq("戰鬥中插件 SetAttribute 沒生效", root.attrs.fromLua, nil)
check("戰鬥中 WrapScript 沒包上", entry.wraps.OnClick == nil)
plain:SetAttribute("ok", 1)
eq("非保護框照常", plain.attrs.ok, 1)
local before = #W.violations
W:Click(host, "LeftButton", false)   -- 片段在戰鬥中照跑
root:SetAttribute("host-ActionButton1", nil)
eq("片段裡改屬性不算違規", #W.violations, before + 1)   -- +1 是上一行插件自己的 SetAttribute
W:SetCombat(false)

T.done()
