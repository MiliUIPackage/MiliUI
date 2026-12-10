-- 設定介面背後的邏輯（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Options_test.lua
-- 一、圖示視窗的「確定才套用／取消還原」：草稿（Draft）不碰存檔、Commit 一次寫回；來源四種、提示、方向、鍵
-- 二、Confirm：同時只一扇（開新的＝舊的取消）、Enter／按鈕確定、輸入驗證失敗不關
-- 三、設定檔頁的選單內容（mgr:Choices／CanRename）
-- 四、/mfly debug 的全文不含角色名與伺服器（照 TOC 跑在受限環境 harness 上）
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local T = Env.Suite("Options_test")
local check, eq = T.check, T.eq

local env = Env.WoW({ locale = "enUS" })
local ns = { L = Env.PlainL(), ReportError = function(e) error(e, 0) end, OnStart = function() end }
ns.Secret = nil
Env.Load(env, { "Libs/MiliUIWidgets/Secret.lua", "Core/Model.lua", "Core/Keys.lua", "Core/Shape.lua", "Core/AutoRules.lua",
    "Libs/MiliUIDB.lua", "Core/DB.lua", "Options/IconWindow.lua", "Options/Confirm.lua" }, ns)
local IW, Confirm = ns.IconWindow, ns.Confirm

------------------------------------------------------------
-- 一、圖示視窗草稿
------------------------------------------------------------
local function Fly()
    return {
        main = { kind = "spell", id = 1 },
        entries = { { kind = "spell", id = 1 }, { kind = "spell", id = 2, key = "Q" }, { kind = "spell", id = 3 } },
        name = "Old", tipMode = "name",
    }
end

local fly = Fly()
local d = IW.Draft(fly, { 1, 2, 3 })
eq("草稿：名稱", d.name, "Old")
eq("草稿：來源預設", d.source, "default")
eq("草稿：鍵", d.keys[2], "Q")
d.name, d.tipMode, d.tip = "New name", "text", "hello"
d.source, d.icon = "custom", 12345
IW.SetDraftKey(d, 3, "Q")
eq("改草稿不碰存檔：名稱", fly.name, "Old")
eq("改草稿不碰存檔：鍵", fly.entries[2].key, "Q")
check("同一個鍵在草稿裡只給一顆", d.keys[2] == false and d.keys[3] == "Q")
d.shape = { side = "LEFT", run = "LEFT", mid = false }

-- 取消＝丟掉草稿：存檔原封不動
local snapshot = Fly()
check("取消：什麼都沒變", fly.name == snapshot.name and fly.tipMode == snapshot.tipMode and fly.entries[2].key == "Q" and fly.icon == nil)

local ops = IW.Commit(fly, d)
eq("確定：名稱", fly.name, "New name")
eq("確定：提示模式", fly.tipMode, "text")
eq("確定：提示文字", fly.tip, "hello")
check("確定：自訂圖＋關掉上次用的", fly.icon == 12345 and fly.hostIcon == "custom" and fly.showLast == false)
check("確定：鍵換手", fly.entries[2].key == nil and fly.entries[3].key == "Q")
eq("確定：方向", fly.shape and fly.shape.side, "LEFT")
check("要重排", ops.layout)

-- 名稱清洗：引號、| 拿掉、16 字
d = IW.Draft(fly, { 1, 2, 3 })
d.name = '"Quote|d" ' .. string.rep("長", 30)
d.tip = string.rep("x", 300)
IW.Commit(fly, d)
check("名稱拿掉引號與 |", not fly.name:find('"', 1, true) and not fly.name:find("|", 1, true))
eq("名稱 16 字", ns.AutoRules.Utf8Len(fly.name), 16)
eq("提示 200 字", #fly.tip, 200)

-- 來源：上次用的、選單裡某一顆、原本的、還原
d = IW.Draft(fly, { 1, 2, 3 })
eq("草稿認得自訂圖", d.source, "custom")
d.source = "last"
IW.Commit(fly, d)
check("上次用的", fly.hostIcon == "last" and fly.showLast == nil)
d = IW.Draft(fly, { 1, 2, 3 })
eq("草稿認得上次用的", d.source, "last")
d.source, d.entry = "entry", 2
ops = IW.Commit(fly, d)
eq("選單裡某一顆：交給 UseEntry（真的換格）", ops.useEntry, 2)
d = IW.Draft(fly, { 1, 2, 3 })
d.source = "default"
IW.Commit(fly, d)
check("原本的：拿掉自訂圖與覆寫", fly.hostIcon == nil and fly.icon == nil and fly.showLast == nil)
d = IW.Draft(fly, { 1, 2, 3 })
d.restore, d.source = true, "default"
ops = IW.Commit(fly, d)
check("還原預設圖示：交給 RestoreFirst", ops.restore)
d = IW.Draft(fly, { 1, 2, 3 })
d.shape = nil
ops = IW.Commit(fly, d)
check("方向改回自動", fly.shape == nil and ops.layout)
d = IW.Draft(fly, { 1, 2, 3 })
ops = IW.Commit(fly, d)
check("沒改方向與鍵：不重排", not ops.layout)
d = IW.Draft(fly, { 1, 2, 3 })
d.tipMode = "bogus"
IW.Commit(fly, d)
eq("壞的提示模式不收", fly.tipMode, nil)

-- 自動 flyout：鍵不收（跟著格位）
local auto = Fly()
auto.auto = "food"
d = IW.Draft(auto, { 1, 2, 3 })
IW.SetDraftKey(d, 1, "Z")
IW.Commit(auto, d)
eq("自動 flyout 的鍵不收", auto.entries[1].key, nil)

-- 圖示搜尋
check("檔名比對（不分大小寫）", IW.Match("INV_Misc_Food_15", "food"))
-- 設定視窗戰鬥中不蓋遮罩的做法（決策 A4-3）靠骨架「有 panel.combatMask 欄位才蓋」：骨架改了這裡就紅，
-- 比只寫在 DECISIONS 裡容易被看到（審查 外觀 二-10）
do
    local f = io.open(here .. "/../Libs/MiliUIWidgets/Window.lua")
    local src = f and f:read("a") or ""
    if f then f:close() end
    check("共用骨架仍以 panel.combatMask 欄位判斷要不要蓋遮罩", src:find("if not panel or not panel.combatMask then return end", 1, true) ~= nil)
    check("共用骨架仍支援 resolveTab（每次開停在上次的分頁）", src:find("spec.resolveTab(tabId, currentTab)", 1, true) ~= nil)
end
check("不符", not IW.Match("Spell_Fire", "food"))
check("空字串全收", IW.Match(1234, ""))
check("數字圖示比對編號", IW.Match(1234, "1234"))

------------------------------------------------------------
-- 二、Confirm 單例
------------------------------------------------------------
local fakeText = ""
local errorShown
Confirm.Build = function()
    return {
        input = { GetText = function() return fakeText end },
        error = { SetText = function(_, t) errorShown = t end, Show = function() end },
        Layout = function() end, Hide = function() end,
    }
end
local log = {}
Confirm.Show({ text = "A", onAccept = function() log[#log + 1] = "A ok" end, onCancel = function() log[#log + 1] = "A cancel" end })
eq("開著一扇", Confirm.current and Confirm.current.text, "A")
Confirm.Show({ text = "B", onAccept = function() log[#log + 1] = "B ok" end, onCancel = function() log[#log + 1] = "B cancel" end })
eq("開新的：舊的取消", log[1], "A cancel")
eq("只剩新的", Confirm.current.text, "B")
Confirm.Accept()
eq("確定", log[2], "B ok")
eq("確定後關掉", Confirm.current, nil)
Confirm.Accept()
eq("沒開著時確定什麼都不做", #log, 2)
local got
Confirm.Show({ text = "name", input = { text = "", validate = function(v) if v == "" then return "empty" end end },
    onAccept = function(v) got = v end })
fakeText = "   "
Confirm.Accept()
check("驗證失敗：不關、顯示原因", Confirm.current ~= nil and errorShown == "empty")
fakeText = "  Hello  "
Confirm.Accept()
eq("輸入值去頭尾空白", got, "Hello")
Confirm.Show({ text = "C", onCancel = function() log[#log + 1] = "C cancel" end })
Confirm.Cancel()
eq("取消", log[#log], "C cancel")
eq("取消後關掉", Confirm.current, nil)

------------------------------------------------------------
-- 三、設定檔頁的選單
------------------------------------------------------------
local penv = Env.WoW({ locale = "enUS" })
local pns = Env.Load(penv, { "Libs/MiliUIWidgets/Secret.lua", "Libs/MiliUIDB.lua", "Core/Model.lua", "Core/Keys.lua",
    "Core/Shape.lua", "Core/AutoRules.lua", "Core/DB.lua", "Core/Profiles.lua" })
pns.L = Env.PlainL()
local sv = { profiles = {}, chars = {}, moved = {} }
local mgr = pns.Profiles.Bind(sv, {
    charKey = function() return "me" end, charName = function() return "Me - Realm" end,
    className = function() return "Mage" end, inCombat = function() return false end,
    newProfile = function() return { flyouts = {} } end,
})
mgr:ActiveName()
local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end
check("切換清單列固定三個", has(mgr:Choices("use"), "Mage") and has(mgr:Choices("use"), "Default"))
check("還沒建的不能拿來複製", not has(mgr:Choices("copyfrom"), "Mage"))
mgr:Create("Raid")
check("新建後切過去", mgr:ActiveName() == "Raid")
check("複製來源列自己的、不列目前這份", has(mgr:Choices("copyfrom"), "Me - Realm") and not has(mgr:Choices("copyfrom"), "Raid"))
check("刪除清單不列角色自己的", not has(mgr:Choices("delete"), "Me - Realm") and has(mgr:Choices("delete"), "Raid"))
check("自訂的可以改名", mgr:CanRename())
mgr:Use("Default")
check("內建的不能改名", not mgr:CanRename())

------------------------------------------------------------
-- 四、/mfly debug 不含角色名與伺服器
------------------------------------------------------------
local G = dofile(here .. "/game.lua")
local g = G.New()
g.bar[61] = { "spell", 100 }
local gns = g.Boot()
local p = gns.profile
g.F[1] = { main = { kind = "spell", id = 100 }, entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 200, key = "Q" } } }
gns.Layout.All("test")
g.RunTimers()
gns.Profiles.Do("Copy", "Mili - Shadowmoon custom")
local text = table.concat(gns.Diag.Lines(), "\n")
check("全文有內容", #gns.Diag.Lines() > 5)
check("不含伺服器", not text:find("Shadowmoon", 1, true))
check("不含角色顯示名", not text:find("Mili - ", 1, true))
check("設定檔只寫種類", text:find("profile=custom", 1, true) ~= nil)
check("有每個 flyout 一行", text:find("1. id=1  main=spell", 1, true) ~= nil)
gns.Diag.Note("test", "one")
gns.Diag.Note("test", "one")
local notes = gns.db.diag
eq("相同的記錄只累計次數", notes[#notes].n, 2)
check("摘要", gns.Diag.Summary():find("flyouts=1", 1, true) ~= nil)

T.done()
