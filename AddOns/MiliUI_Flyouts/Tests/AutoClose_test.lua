-- 自動收起（決策 G-4～G-7）的測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/AutoClose_test.lua
-- 心跳：harness 的單位監看（restricted.lua 的 W:UnitWatchTick()＝管理器的一拍，遊戲是 0.2 秒）。
-- 預設 5 秒＝25 拍；登記當下管理器同步檢查一次（第 1 拍），之後再 24 拍關。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("AutoClose_test")
local check, eq = T.check, T.eq

local function World(setup)
    local g = G.New()
    g.bar[61] = { "spell", 100 }
    g.keys["MULTIACTIONBAR1BUTTON1"] = { "F" }
    if setup then setup(g) end
    local ns = g.Boot()
    local p = ns.profile
    p.flyouts[1] = ns.Model.New({ kind = "spell", id = 100 }, { kind = "spell", id = 133 })
    ns.Layout.All("t"); g.RunTimers()
    return g, ns, g.W, g.root, p
end

local HOST = "MultiBarBottomLeftButton1"
local function Open(g, W) W:Click(g.buttons[HOST], "LeftButton", false) end
local function Ticks(W, n) for _ = 1, n do W:UnitWatchTick() end end
local function Beat(W) return W.frames.MiliUIFlyoutsBeat end
local function Calls(W, method)
    local n = 0
    for _, c in ipairs(W.calls) do if c.method == method then n = n + 1 end end
    return n
end

------------------------------------------------------------
-- 預設值、清洗（不寫遷移：既有設定檔缺這欄由預設補上）
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    eq("預設 5 秒", p.autoClose, 5)
    eq("發佈成 25 拍", root.attrs.acticks, 25)
    local q = { autoClose = 99 }
    ns.DB.NormalizeProfile(q)
    eq("超過上限夾到 10", q.autoClose, 10)
    local r = {}
    ns.DB.NormalizeProfile(r)
    eq("舊設定檔沒有這欄：補成預設", r.autoClose, 5)
    check("心跳框建好、登記了 root 的參照", Beat(W) ~= nil and root.attrs["frameref-beat"] ~= nil)
    eq("沒有選單開著：沒有任何心跳", next(W.watch), nil)
    eq("沒有選單開著：從沒登記過", W.watchRegs, 0)
end

------------------------------------------------------------
-- 滑鼠不在上面：數滿才關；中途移回來重算；在選單／尾端／箭頭／按鈕上都不關
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    Open(g, W)
    eq("開了", root.attrs.open, 1)
    check("開著才登記心跳", W.watch[Beat(W)] == true)
    eq("心跳框疊在按鈕上", Beat(W).points[1] and Beat(W).points[1][2], g.buttons[HOST])
    Ticks(W, 23)
    eq("還差一拍：還開著", root.attrs.open, 1)
    Ticks(W, 1)
    eq("數滿 25 拍：關了", root.attrs.open, nil)
    eq("關掉就取消登記", next(W.watch), nil)
    local calls = W.watchCalls
    Ticks(W, 50)
    eq("關掉後心跳真的停了（沒有再被叫）", W.watchCalls, calls)

    -- 滑鼠在選單、尾端「+」、箭頭、按鈕上：不關
    local set = ns.Frames.Get(1)
    for _, spot in ipairs({ { "選單", set.menu }, { "尾端「+」", set.tail }, { "箭頭", set.grip }, { "按鈕", Beat(W) } }) do
        Open(g, W)
        W.mouse[spot[2]] = { 0.5, 0.5 }
        Ticks(W, 60)
        eq("滑鼠在" .. spot[1] .. "上：不關", root.attrs.open, 1)
        W.mouse[spot[2]] = nil
        Ticks(W, 24)
        eq("離開" .. spot[1] .. "：從頭數，24 拍還開著", root.attrs.open, 1)
        Ticks(W, 1)
        eq("離開" .. spot[1] .. "：第 25 拍關", root.attrs.open, nil)
    end

    -- 中途移回來：重算
    Open(g, W)
    Ticks(W, 20)
    W.mouse[set.menu] = { 0.5, 0.5 }
    Ticks(W, 1)
    W.mouse[set.menu] = nil
    Ticks(W, 20)
    eq("中途移回來過：重新數（20 拍還開著）", root.attrs.open, 1)
    Ticks(W, 5)
    eq("重新數滿：關", root.attrs.open, nil)
    eq("沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- 按住按鈕的鍵：不倒數；放開才從頭數
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    W:Press("F", true)
    eq("按住：開著", root.attrs.open, 1)
    eq("按住中", root.attrs["st-held"], 1)
    Ticks(W, 60)
    eq("按住不放：不關", root.attrs.open, 1)
    W:Press("F", false)
    eq("沒挑就放開：選單留著", root.attrs.open, 1)
    Ticks(W, 24)
    eq("放開後從頭數：24 拍還開著", root.attrs.open, 1)
    Ticks(W, 1)
    eq("數滿：關", root.attrs.open, nil)
end

------------------------------------------------------------
-- 暫停：插件的 acpause（拖曳、改方向、設定視窗／圖示視窗）、游標上有東西、快速鍵位綁定模式
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    for _, flag in ipairs({ "acpause", "carrying", "binding" }) do
        Open(g, W)
        ns.Root.Set(flag, true)
        Ticks(W, 60)
        eq(flag .. "：暫停中不關", root.attrs.open, 1)
        ns.Root.Set(flag, nil)
        Ticks(W, 25)
        eq(flag .. "：恢復後數滿才關", root.attrs.open, nil)
    end
    -- 插件側：設定視窗開著 → acpause；關掉 → 清掉；進戰鬥當下清掉
    ns.Options = ns.Options or {}
    local shown = true
    local oldShown = ns.Options.IsShown
    ns.Options.IsShown = function() return shown end
    ns.Fire("OptionsShown"); g.RunTimers()
    eq("設定視窗開著：acpause", root.attrs.acpause, true)
    shown = false
    ns.Fire("OptionsHidden"); g.RunTimers()
    eq("設定視窗關掉：清掉", root.attrs.acpause, nil)
    shown = true
    ns.Fire("OptionsShown"); g.RunTimers()
    g.Fire("PLAYER_REGEN_DISABLED")
    eq("進戰鬥當下清掉 acpause", root.attrs.acpause, nil)
    g.SetCombat(true)
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("脫戰：設定視窗還開著就補回", root.attrs.acpause, true)
    shown = false
    ns.Fire("OptionsHidden"); g.RunTimers()
    ns.Options.IsShown = oldShown
end

------------------------------------------------------------
-- 戰鬥中：開在戰鬥中、關也在戰鬥中（片段做，插件 Lua 不碰保護框）
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    g.Fire("PLAYER_REGEN_DISABLED")
    g.SetCombat(true)
    W:Press("F", true); W:Press("F", false)
    eq("戰鬥中開了", root.attrs.open, 1)
    check("戰鬥中也登記心跳", W.watch[Beat(W)] == true)
    -- 用鍵開：登記當下那一拍還在按住（歸零），放開後 25 拍
    Ticks(W, 24)
    eq("戰鬥中 24 拍還開著", root.attrs.open, 1)
    Ticks(W, 1)
    eq("戰鬥中數滿：關", root.attrs.open, nil)
    eq("戰鬥中選單框藏了", ns.Frames.Get(1).menu.shown, false)
    eq("戰鬥中沒有違規", #W.violations, 0, W.violations[1])
    eq("戰鬥中關掉也取消登記", next(W.watch), nil)
    check("關閉鍵的綁定拿掉了", not W:BindingsOf(root):find("ESCAPE", 1, true), W:BindingsOf(root))
    g.SetCombat(false); g.Fire("PLAYER_REGEN_ENABLED"); g.RunTimers()
    eq("沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- 功能設 0：從不登記
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    p.autoClose = 0
    ns.Layout.PublishGlobals(p)
    eq("設 0：不發佈拍數", root.attrs.acticks, nil)
    Open(g, W)
    eq("設 0：照常開", root.attrs.open, 1)
    eq("設 0：沒登記心跳", next(W.watch), nil)
    eq("設 0：從頭到尾沒登記過", W.watchRegs, 0)
    Ticks(W, 100)
    eq("設 0：不會自己關", root.attrs.open, 1)
    -- 開著的時候關掉功能：下一拍自己停（這裡改成開著時打開功能、再關掉）
    p.autoClose = 2
    ns.Layout.PublishGlobals(p)
    ns.Root.Sub("shut"); Open(g, W)
    check("設 2：開了就登記", W.watch[Beat(W)] == true)
    p.autoClose = 0
    ns.Layout.PublishGlobals(p)
    Ticks(W, 1)
    eq("開著時關掉功能：下一拍取消登記", next(W.watch), nil)
    eq("開著時關掉功能：不關選單", root.attrs.open, 1)
end

------------------------------------------------------------
-- 逾時關閉跟 Esc 關閉：同一條路、同樣的狀態、同樣的回呼
------------------------------------------------------------
do
    local function Snapshot(root)
        local out = {}
        for k, v in pairs(root.attrs) do
            if type(v) ~= "table" and not k:match("^rs%-") and not k:match("^sub%-") then out[#out + 1] = k .. "=" .. tostring(v) end
        end
        table.sort(out)
        return table.concat(out, ";")
    end
    local g, ns, W, root, p = World()
    Open(g, W)
    local shut0 = Calls(W, "OnShut")
    W:Press("ESCAPE", true); W:Press("ESCAPE", false)
    eq("Esc 關了", root.attrs.open, nil)
    local afterEsc, bindEsc = Snapshot(root), W:BindingsOf(root)
    local escShut = Calls(W, "OnShut") - shut0
    Open(g, W)
    local shut1 = Calls(W, "OnShut")
    Ticks(W, 24)
    eq("逾時關了", root.attrs.open, nil)
    eq("逾時與 Esc：root 屬性完全一樣", Snapshot(root), afterEsc)
    eq("逾時與 Esc：綁定一樣", W:BindingsOf(root), bindEsc)
    eq("逾時與 Esc：OnShut 一樣叫一次", Calls(W, "OnShut") - shut1, escShut)
    eq("兩種都取消了心跳", next(W.watch), nil)
end

------------------------------------------------------------
-- 換開另一個選單：心跳跟著新的那個、從頭數；追蹤模式記一行
------------------------------------------------------------
do
    local g, ns, W, root, p = World(function(g) g.bar[62] = { "spell", 200 } end)
    p.flyouts[2] = ns.Model.New({ kind = "spell", id = 200 }, { kind = "spell", id = 233 })
    ns.Layout.All("t"); g.RunTimers()
    Open(g, W)
    Ticks(W, 20)
    W:Click(g.buttons.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("換開第二個", root.attrs.open, 2)
    eq("心跳框跟到第二顆按鈕", Beat(W).points[1] and Beat(W).points[1][2], g.buttons.MultiBarBottomLeftButton2)
    Ticks(W, 20)
    eq("換開之後從頭數", root.attrs.open, 2)
    root.attrs.trace = true
    local before = #W.calls
    Ticks(W, 10)
    eq("數滿關", root.attrs.open, nil)
    local traced = false
    for i = before + 1, #W.calls do
        local c = W.calls[i]
        if c.method == "OnTrace" and c.args[1] == "autoclose" then traced = true end
    end
    check("追蹤模式記下是逾時關的", traced)
    root.attrs.trace = nil
end

------------------------------------------------------------
-- 片段：每支編得過（5.1、沒有大括號／function）
------------------------------------------------------------
do
    local R = dofile(here .. "/restricted.lua")
    local g, ns = World()
    for _, name in ipairs({ "zone", "arm", "beat", "shut", "show", "place" }) do
        check("片段 " .. name .. " 編得過", R.Check(ns.Snippets.SUBS[name]))
    end
    check("心跳框的殼編得過", R.Check(ns.Snippets.BEAT_STATE, "self,stateid,newstate"))
end

T.done()
