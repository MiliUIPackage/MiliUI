-- Secure/Snippets*.lua 的離線測試（不進 TOC）：在受限環境 harness 裡跑真的片段
--   lua AddOns/MiliUI_Flyouts/Tests/Snippets_test.lua
--
-- 涵蓋 DESIGN §8 列的每個情境：點宿主開／關、按鍵開＋挑選＋關、按住連挑放開關、連按兩次用上次的、ESC、
-- 戰鬥中加入（成功／滿了／重複／坐騎被拒）、戰鬥中拖出只剩一顆解散、換頁掛／卸、宿主被拖走換掛、
-- 放下後那一下點擊被吃掉；另外逐格比對 place 與 Shape.Layout、keys 與 Keys.Assign＋Plan。
-- 每個情境檢查屬性、綁定清單、CallMethod 記錄，戰鬥中的流程另外斷言插件側零違規。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local R = dofile(here .. "/restricted.lua")
local T = Env.Suite("Snippets_test")
local check, eq = T.check, T.eq

local ns = Env.Load(Env.Pure(), {
    "Core/Model.lua", "Core/Keys.lua", "Core/Shape.lua",
    "Secure/Snippets.lua", "Secure/Snippets_Edit.lua",
})
local S, Shape, Keys = ns.Snippets, ns.Shape, ns.Keys

------------------------------------------------------------
-- 0. 每支片段編得過（function／大括號／5.1 語法），簽章照 handler 種類
------------------------------------------------------------
local SIG = {
    HOST_CLICK_PRE = "self,button,down", HOST_CLICK_POST = "self,message,button,down",
    HOST_DRAG_PRE = "self,button,kind,value,...", HOST_DRAG_POST = "self,message,button",
    HOST_DROP_PRE = "self,button,kind,value,...", HOST_DROP_POST = "self,message,button",
    GRIP_CLICK_PRE = "self,button,down", GRIP_DROP_PRE = "self,button,kind,value,...",
    TAIL_CLICK_PRE = "self,button,down",
    ENTRY_CLICK_PRE = "self,button,down", ENTRY_CLICK_POST = "self,message,button,down",
    ENTRY_DRAG_PRE = "self,button,kind,value,...", ENTRY_DROP_PRE = "self,button,kind,value,...",
    PAGER_STATE = "self,stateid,newstate",
}
local nsubs = 0
for name, body in pairs(S.SUBS) do
    nsubs = nsubs + 1
    local ok, err = R.Check(body, "self,...")
    check("子程序編得過：" .. name, ok, err)
end
check("子程序數量", nsubs >= 20, nsubs)
for name, sig in pairs(SIG) do
    local ok, err = R.Check(S[name], sig)
    check("殼編得過：" .. name, ok, err)
end
eq("STATE 是空的（狀態全走屬性）", #S.STATE, 0)
-- 施放屬性要跟 Actions.ATTRS 一致（換內容時清得乾淨）
do
    local list = {}
    for a in S.ENTRY_ATTRS:gmatch("[^;]+") do list[a] = true end
    for _, a in ipairs({ "type", "spell", "item", "toy", "macro", "macrotext", "equipmentset", "action", "outfit-index" }) do
        check("ENTRY_ATTRS 含 " .. a, list[a])
    end
end
eq("幾何常數跟 Shape.M 一致", S.GEOM.ICON .. S.GEOM.GAP .. S.GEOM.LEAD .. S.GEOM.PAD .. S.GEOM.OVERLAP .. S.GEOM.BASE,
    Shape.M.ICON .. Shape.M.GAP .. Shape.M.LEAD .. Shape.M.PAD .. Shape.M.OVERLAP .. Shape.M.BASE)

------------------------------------------------------------
-- 世界：root、兩條列、快捷列內容、三組 flyout 框
------------------------------------------------------------
local function NewWorld()
    local W = R.New({ state = S.STATE })
    local X = { W = W, bar = {}, page = 1, frames = {}, sets = {} }
    local root = W:Frame(S.ROOT, { header = true })
    X.root = root
    for name, body in pairs(S.SUBS) do root:SetAttribute("sub-" .. name, body) end
    for m in ("OnOpen OnShut OnHome OnUnhome OnPlaced OnPicked OnChanged OnRefused OnHostMenu OnDropRequest OnDragRequest OnEntryPlace OnTailClick"):gmatch("%S+") do
        root[m] = function() end
    end
    root:SetAttribute("defkeys", ";1;2;3;4;5;6;7;8;9;0;-;=;")
    root:SetAttribute("ckeys", ";ESCAPE;")
    root:SetAttribute("size", 1)
    root:SetAttribute("mlevel", 520)

    W.api.GetActionInfo = function(slot)
        local a = X.bar[slot]
        if a then return a[1], a[2], a[3] end
    end
    W.api.GetActionBarPage = function() return X.page end
    W.api.HasVehicleActionBar = function() return false end
    W.api.HasOverrideActionBar = function() return false end
    W.api.HasTempShapeshiftActionBar = function() return false end
    W.api.HasBonusActionBar = function() return false end
    W.api.GetBonusBarOffset = function() return 0 end
    W.api.IsSpellHelpful = function(id) return id == 2061 end
    W.api.IsSpellHarmful = function(id) return id == 133 end
    W.api.IsPressHoldReleaseSpell = function() return false end
    W.api.IsHelpfulItem = function() return false end
    W.api.IsHarmfulItem = function() return false end

    -- 按鈕：主快捷列（會換頁）＋左下列
    local function AddButton(name, slot, paged)
        local b = W:Frame(name, { button = true })
        X.frames[name] = b
        root:SetFrameRef("b-" .. name, b)
        root:SetAttribute("bw-" .. name, 45)
        root:SetAttribute("bh-" .. name, 45)
        root:SetAttribute("way-" .. name, "TOP")
        root:SetAttribute("slot-" .. name, slot)
        if paged then root:SetAttribute("paged-" .. name, true) end
        b.width, b.height = 45, 45
        root:WrapScript(b, "OnClick", S.HOST_CLICK_PRE, S.HOST_CLICK_POST)
        root:WrapScript(b, "OnDragStart", S.HOST_DRAG_PRE, S.HOST_DRAG_POST)
        root:WrapScript(b, "OnReceiveDrag", S.HOST_DROP_PRE, S.HOST_DROP_POST)
        -- 暴雪按鈕的原 handler：點擊＝施放（或游標有東西時放下）、拖曳＝拿起、接收＝放下（交換）
        b.onClick = function(self, button, down)
            if X.cursorPlace and not down then
                local slot2 = root.attrs["slot-" .. name]
                local old = X.bar[slot2]
                X.bar[slot2] = X.cursorPlace
                X.cursorPlace = old
                return
            end
            X.casts[#X.casts + 1] = name .. ":" .. button .. ":" .. tostring(down)
        end
        b.OnDragStart = function()
            local slot2 = root.attrs["slot-" .. name]
            X.held = X.bar[slot2]
            X.bar[slot2] = nil
        end
        b.OnReceiveDrag = function()
            local slot2 = root.attrs["slot-" .. name]
            local old = X.bar[slot2]
            X.bar[slot2] = X.held
            X.held = old
        end
    end
    X.casts = {}
    for i = 1, 12 do AddButton("ActionButton" .. i, i, true) end
    for i = 1, 12 do AddButton("MultiBarBottomLeftButton" .. i, 60 + i, false) end

    for f = 1, 3 do
        local menu = W:Frame(S.MENU .. f, { shown = false })
        local grip = W:Frame(S.GRIP .. f, { button = true, shown = false })
        local tail = W:Frame(S.TAIL .. f, { button = true, parent = menu })
        grip.attrs.fly, tail.attrs.fly = f, f
        root:SetFrameRef("menu" .. f, menu)
        root:SetFrameRef("grip" .. f, grip)
        root:SetFrameRef("tail" .. f, tail)
        root:WrapScript(grip, "OnClick", S.GRIP_CLICK_PRE)
        root:WrapScript(grip, "OnReceiveDrag", S.GRIP_DROP_PRE)
        root:WrapScript(tail, "OnClick", S.TAIL_CLICK_PRE)
        root:WrapScript(tail, "OnReceiveDrag", S.GRIP_DROP_PRE)
        local set = { menu = menu, grip = grip, tail = tail, entries = {} }
        for i = 1, 12 do
            local e = W:Frame(S.ENTRY .. f .. "_" .. i, { button = true, parent = menu, shown = false })
            e.attrs.fly, e.attrs.idx = f, i
            e.attrs.useOnKeyDown = true
            root:SetFrameRef("e" .. f .. "_" .. i, e)
            root:WrapScript(e, "OnClick", S.ENTRY_CLICK_PRE, S.ENTRY_CLICK_POST)
            root:WrapScript(e, "OnDragStart", S.ENTRY_DRAG_PRE)
            root:WrapScript(e, "OnReceiveDrag", S.ENTRY_DROP_PRE)
            set.entries[i] = e
        end
        X.sets[f] = set
    end

    local pager = W:Frame(S.PAGER, { header = true })
    pager:SetFrameRef("root", root)
    pager:SetAttribute("_onstate-page", S.PAGER_STATE)
    X.pager = pager

    -- 插件側的動作（脫戰）：照 Layout 會做的發佈
    function X.Sub(name, ...)
        local args = ""
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            args = args .. ", " .. (type(v) == "string" and string.format("%q", v) or tostring(v))
        end
        return root:Execute("owner:RunAttribute(\"sub-" .. name .. "\"" .. args .. ")")
    end
    function X.SetEntry(f, i, kind, id)
        local e = X.sets[f].entries[i]
        for a in S.ENTRY_ATTRS:gmatch("[^;]+") do e.attrs[a] = nil end
        e.attrs.ident = kind .. ":" .. id
        if kind == "spell" then e.attrs.type, e.attrs.spell = "spell", id
        elseif kind == "item" then e.attrs.type, e.attrs.item = "item", "item:" .. id
        elseif kind == "macro" then e.attrs.type, e.attrs.macro = "macro", id
        else e.attrs.type = "spell"; e.attrs.spell = 999 end
        if kind == "spell" then
            e.attrs.help = W.api.IsSpellHelpful(id) or nil
            e.attrs.harm = W.api.IsSpellHarmful(id) or nil
        end
    end
    -- fly = { lead = "spell:1", entries = { {"spell", 1}, … }, host = 按鈕名, slot = 絕對格號? }
    function X.Publish(f, fly)
        root:SetAttribute("lead" .. f, fly.lead)
        root:SetAttribute("count" .. f, #fly.entries)
        root:SetAttribute("slot" .. f, fly.slot)
        root:SetAttribute("auto" .. f, fly.auto)
        root:SetAttribute("shape" .. f, fly.shape)
        if fly.slot then root:SetAttribute("page-" .. fly.slot, f) end
        for i, e in ipairs(fly.entries) do
            X.SetEntry(f, i, e[1], e[2])
            if e.key then X.sets[f].entries[i].attrs.ekey = e.key end
        end
        if (root.attrs.nfly or 0) < f then root:SetAttribute("nfly", f) end
        X.Sub("rehold", f)
        if fly.host then X.Sub("home", f, fly.host) else X.Sub("keys", f) end
        X.Sub("bind")
    end
    function X.Calls(method)
        local out = {}
        for _, c in ipairs(W.calls) do
            if c.method == method then out[#out + 1] = c end
        end
        return out
    end
    function X.LastCall(method)
        local list = X.Calls(method)
        return list[#list]
    end
    return X
end

------------------------------------------------------------
-- 1. 點宿主開／關（滑鼠左鍵放開切換；宿主自己的技能不施放）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133 }, { "item", 5512 } } })
    local host, set = X.frames.MultiBarBottomLeftButton1, X.sets[1]
    eq("掛上：host-<名>", root.attrs["host-MultiBarBottomLeftButton1"], 1)
    check("grip 顯示、parent 是宿主", set.grip.shown and set.grip.parent == host)
    W:Click(host, "LeftButton", true)
    check("按下不開", not set.menu.shown)
    W:Click(host, "LeftButton", false)
    check("放開開啟", set.menu.shown)
    eq("open", root.attrs.open, 1)
    eq("宿主技能沒施放", #X.casts, 0)
    eq("OnOpen 回呼", X.LastCall("OnOpen").args[1], 1)
    eq("開著：挑選鍵＋宿主沒有鍵＋ESC", W:BindingsOf(root),
        "1>MiliUIFlyoutsEntry1_1:Key 2>MiliUIFlyoutsEntry1_2:Key 3>MiliUIFlyoutsEntry1_3:Key ESCAPE>MiliUIFlyoutsGrip1:ESCAPE")
    check("前三格顯示、第四格藏", set.entries[3].shown and not set.entries[4].shown)
    W:Click(host, "LeftButton", true)
    W:Click(host, "LeftButton", false)
    check("再點一次關閉", not set.menu.shown and root.attrs.open == nil)
    eq("關著：沒有綁定", W:BindingsOf(root), "")
    W:Click(host, "RightButton", false)
    check("右鍵不開選單、不施放、通知插件", not set.menu.shown and #X.casts == 0 and X.LastCall("OnHostMenu") ~= nil)
    -- 游標上有東西（脫戰）：交還給遊戲
    root:SetAttribute("carrying", true)
    W:Click(host, "LeftButton", false)
    check("游標有東西：不開、原 handler 照跑", not set.menu.shown and #X.casts == 1)
    root:SetAttribute("carrying", nil)
    -- 沒有 flyout 的按鈕：照常施放
    W:Click(X.frames.MultiBarBottomLeftButton2, "LeftButton", false)
    eq("普通按鈕照常", #X.casts, 2)
end

------------------------------------------------------------
-- 2. 按鍵開＋挑選＋關；滑鼠點圖示（按下不施放、放開施放）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    root:SetAttribute("bkeys-MultiBarBottomLeftButton1", ";F;")
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133 }, { "spell", 2061 } } })
    local set = X.sets[1]
    eq("平時：宿主的鍵綁到 grip", W:BindingsOf(root), "F>MiliUIFlyoutsGrip1:F")
    W:Press("F", true)
    check("按下就開", set.menu.shown)
    eq("按住中", root.attrs["st-held"], 1)
    W:Press("F", false)
    check("放開後維持開著（沒挑過）", set.menu.shown and root.attrs["st-held"] == nil)
    W:Press("2", true)
    eq("按 2 施放第 2 格", W.actions[#W.actions] and W.actions[#W.actions].spell, 133)
    eq("鍵盤按下施放", set.entries[2].attrs.useOnKeyDown, true)
    check("按下時還沒關", set.menu.shown)
    W:Press("2", false)
    check("放開才關", not set.menu.shown)
    eq("上次用的", root.attrs.lastid1, "spell:133")
    eq("OnPicked", X.LastCall("OnPicked").args[2], 2)
    eq("關了：只剩宿主的鍵", W:BindingsOf(root), "F>MiliUIFlyoutsGrip1:F")
    -- 滑鼠
    X.Sub("show", 1)
    local n0 = #W.actions
    W:Click(set.entries[3], "LeftButton", true)
    eq("滑鼠按下不施放", #W.actions, n0)
    eq("armed", root.attrs["st-armed"], S.ENTRY .. "1_3")
    eq("滑鼠：useOnKeyDown 關", set.entries[3].attrs.useOnKeyDown, false)
    W:Click(set.entries[3], "LeftButton", false)
    eq("滑鼠放開施放", #W.actions, n0 + 1)
    check("滑鼠施放後關", not set.menu.shown)
    -- 按下在 3、放開在 2：不施放
    X.Sub("show", 1)
    W:Click(set.entries[3], "LeftButton", true)
    W:Click(set.entries[2], "LeftButton", false)
    eq("armed 對不上不施放", #W.actions, n0 + 1)
    -- 滑鼠指向施法：增益對可協助
    root:SetAttribute("mousecast", true)
    W.api.UnitExists = function(u) return u == "mouseover" end
    W.api.PlayerCanAssist = function() return true end
    W.api.PlayerCanAttack = function() return false end
    X.Sub("show", 1)
    W:Press("3", true)
    eq("增益法術對游標下可協助的單位", set.entries[3].attrs.unit, "mouseover")
    W:Press("3", false)
    X.Sub("show", 1)
    W:Press("2", true)
    eq("傷害法術、游標下是友方：不改目標", set.entries[2].attrs.unit, nil)
    W:Press("2", false)
    root:SetAttribute("mousemod", true)
    W.api.IsModifiedClick = function() return false end
    X.Sub("show", 1)
    W:Press("3", true)
    eq("要修飾鍵但沒按：不改", set.entries[3].attrs.unit, nil)
    W:Press("3", false)
end

------------------------------------------------------------
-- 3. 按住連挑、放開關；宿主的鍵同時是挑選鍵（地雷 24）；修飾鍵版本
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    root:SetAttribute("bkeys-MultiBarBottomLeftButton1", ";1;SHIFT-3;")
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133 }, { "spell", 2061 } } })
    local set = X.sets[1]
    eq("平時兩個宿主鍵", W:BindingsOf(root), "1>MiliUIFlyoutsGrip1:1 SHIFT-3>MiliUIFlyoutsGrip1:SHIFT-3")
    W:Press("1", true)
    check("按 1 開", set.menu.shown)
    local b = W:BindingsOf(root)
    check("按住期間 1 不是挑選鍵（還綁在 grip）", b:find("1>MiliUIFlyoutsGrip1:1", 1, true) ~= nil, b)
    check("修飾鍵版本：SHIFT-1 SHIFT-2（按鍵名 KeyMod：不做自我施法判斷）", b:find("SHIFT-1>MiliUIFlyoutsEntry1_1:KeyMod", 1, true) and b:find("SHIFT-2>MiliUIFlyoutsEntry1_2:KeyMod", 1, true), b)
    check("SHIFT-3 是挑選鍵（蓋過宿主的鍵）", b:find("SHIFT-3>MiliUIFlyoutsEntry1_3:KeyMod", 1, true), b)
    check("本來的鍵仍是 Key", b:find("2>MiliUIFlyoutsEntry1_2:Key ", 1, true), b)
    W:Press("2", true); W:Press("2", false)
    W:Press("3", true); W:Press("3", false)
    eq("按住中連挑兩顆", #W.actions, 2)
    check("挑完還開著", set.menu.shown)
    W:Press("1", false)
    check("放開宿主的鍵：挑過就關", not set.menu.shown)
    -- 沒挑過：放開後 1 變回挑選鍵
    W:Press("1", true)
    W:Press("1", false)
    check("沒挑過：維持開著", set.menu.shown)
    eq("1 變回第一格的挑選鍵", W:Binding("1").target, S.ENTRY .. "1_1")
    W:Press("1", true)
    eq("再按 1＝施放第一顆", W.actions[#W.actions].spell, 100)
    W:Press("1", false)
    check("非按住模式：放開關", not set.menu.shown)
end

------------------------------------------------------------
-- 4. 連按兩次用上次的；ESC 關
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    root:SetAttribute("bkeys-MultiBarBottomLeftButton1", ";F;")
    root:SetAttribute("twice", true)
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133 }, { "spell", 2061 } } })
    local set = X.sets[1]
    W:Press("F", true); W:Press("F", false)
    eq("還沒挑過：F 仍是開關", W:Binding("F").target, S.GRIP .. "1")
    W:Press("F", true)
    check("沒有上次的：再按一次關", not set.menu.shown)
    W:Press("F", false)
    W:Press("F", true); W:Press("F", false)
    W:Press("2", true); W:Press("2", false)
    W:Press("F", true); W:Press("F", false)
    eq("挑過之後：F 改綁上次那顆", W:Binding("F").target, S.ENTRY .. "1_2")
    local n0 = #W.actions
    W:Press("F", true)
    eq("再按一次＝施放上次的", W.actions[#W.actions].spell, 133)
    eq("只施放一次", #W.actions, n0 + 1)
    W:Press("F", false)
    check("施放後關", not set.menu.shown)
    -- ESC
    W:Press("F", true); W:Press("F", false)
    W:Press("ESCAPE", true)
    check("ESC 按下還沒關（關在放開，避免放開落到遊戲選單）", set.menu.shown)
    W:Press("ESCAPE", false)
    check("ESC 放開關閉", not set.menu.shown)
    eq("ESC 還給遊戲", W:Binding("ESCAPE"), nil)
end

------------------------------------------------------------
-- 5. 戰鬥中加入：成功（grip、tail、圖示之間、正中取代）／滿了／重複（含基礎法術）／坐騎被拒
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133 } } })
    local set = X.sets[1]
    W:SetCombat(true)
    -- 放在 grip（選單關著也可以）
    W.cursor = { "spell", 7, "spell", 2061, 2061 }
    W:Drag(set.grip, "OnReceiveDrag")
    eq("加在最後", root.attrs.count1, 3)
    eq("第 3 格是新的", set.entries[3].attrs.spell, 2061)
    eq("游標清空", W.cursor, nil)
    eq("holds", root.attrs.holds1, ";spell:100;spell:133;spell:2061;")
    eq("OnChanged add", X.LastCall("OnChanged").args[2], "add")
    eq("新的那顆查了增益性質", set.entries[3].attrs.help, true)
    -- 重複（同編號）
    W.cursor = { "spell", 8, "spell", 133, 133 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("重複被拒", X.LastCall("OnRefused").args[2], "dupe")
    eq("游標留著", W.cursor and W.cursor[1], "spell")
    eq("數量不變", root.attrs.count1, 3)
    -- 重複（天賦覆蓋：新法術的基礎法術已經在裡面）
    W.cursor = { "spell", 9, "spell", 4444, 133 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("基礎法術相同也算重複", X.LastCall("OnRefused").args[2], "dupe")
    -- 坐騎
    W.cursor = { "mount", 55 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("戰鬥中坐騎被拒", X.LastCall("OnRefused").args[2], "combat")
    -- 寵物技能
    W.cursor = { "spell", 3, "pet", 17253, 17253 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("寵物技能被拒（自己的拒收句）", X.LastCall("OnRefused").args[2], "pet")
    -- 插在兩顆之間：放在第 2 格靠第 1 格那側（往上排 → y 小的那側是前面）
    W:Click(set.grip, "LeftButton", true)
    check("戰鬥中點 grip 開", set.menu.shown)
    W.mouse[set.entries[2]] = { 0.5, 0.05 }   -- 兩端各 10%（Shape.EDGE）才是「之間」
    W.cursor = { "item", 5512 }
    W:Drag(set.entries[2], "OnReceiveDrag")
    eq("插入第 2 格", set.entries[2].attrs.ident, "item:5512")
    eq("原本第 2 格往後", set.entries[3].attrs.ident, "spell:133")
    eq("數量 4", root.attrs.count1, 4)
    check("位置跟著重排（第 4 格顯示）", set.entries[4].shown)
    -- 放開那一下的點擊被吃掉（地雷 54）
    local n0 = #W.actions
    W:Click(set.entries[2], "LeftButton", false)
    eq("放下後那一下不施放", #W.actions, n0)
    -- 巨集
    W.cursor = { "macro", 7 }
    W.mouse[set.entries[4]] = { 0.5, 0.95 }
    W:Drag(set.entries[4], "OnReceiveDrag")
    eq("巨集插在第 4 格之後", set.entries[5].attrs.ident, "macro:7")
    eq("巨集用編號施放", set.entries[5].attrs.macro, 7)
    -- 正中＝取代，舊的回到游標
    W.mouse[set.entries[3]] = { 0.5, 0.5 }
    W.cursor = { "spell", 11, "spell", 116, 116 }
    W:Drag(set.entries[3], "OnReceiveDrag")
    eq("取代第 3 格", set.entries[3].attrs.ident, "spell:116")
    eq("舊的回到游標（遊戲的游標形狀：法術五個值）", W.cursor and (W.cursor[1] .. ":" .. tostring(W.cursor[4])), "spell:133")
    eq("數量不變", root.attrs.count1, 5)
    -- 放在自己那一格：只清游標
    W.cursor = { "spell", 11, "spell", 116, 116 }
    W:Drag(set.entries[3], "OnReceiveDrag")
    check("放在自己那格：游標清掉、沒變", W.cursor == nil and set.entries[3].attrs.ident == "spell:116")
    -- 滿了
    for id = 200, 206 do
        W.cursor = { "spell", 1, "spell", id, id }
        W:Drag(set.tail, "OnReceiveDrag")
    end
    eq("加到 12 顆", root.attrs.count1, 12)
    W.cursor = { "spell", 1, "spell", 300, 300 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("滿了被拒", X.LastCall("OnRefused").args[2], "full")
    eq("插件側零違規", #W.violations, 0)
    eq("沒有 soft error", #W.softErrors, 0)
    -- 開著時新加的那顆有挑選鍵
    eq("第 12 格的鍵", root.attrs.ek1_12, "=")
    W:SetCombat(false)
    -- 脫戰的坐騎：交給插件
    root:SetAttribute("count1", 3)
    W.cursor = { "mount", 55 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("脫戰坐騎交給插件", X.LastCall("OnDropRequest").args[2], "tail")
    -- plugindrag 打開後脫戰的拖放讓給插件
    root:SetAttribute("plugindrag", true)
    local before = root.attrs.count1
    W.cursor = { "spell", 1, "spell", 400, 400 }
    W:Drag(set.tail, "OnReceiveDrag")
    eq("plugindrag：片段不動", root.attrs.count1, before)
end

------------------------------------------------------------
-- 6. 戰鬥中拖出：遞補、鍵跟格位；只剩一顆解散；拖出後放回正中＝互換；自動 flyout 不動
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1",
        entries = { { "spell", 100 }, { "spell", 133, key = "Q" }, { "spell", 2061 }, { "item", 5512 } } })
    local set = X.sets[1]
    eq("自己的鍵", root.attrs.ek1_2, "Q")
    eq("第 3 格用預設 3", root.attrs.ek1_3, "3")
    W:SetCombat(true)
    X.root.attrs.open = nil
    W:Drag(set.entries[2], "OnDragStart")
    eq("拖出的到游標上", W.cursor and (W.cursor[1] .. ":" .. tostring(W.cursor[4])), "spell:133")
    eq("數量 3", root.attrs.count1, 3)
    eq("後面的遞補", set.entries[2].attrs.ident, "spell:2061")
    eq("鍵跟著格位（Q 跟著拿走的那顆走）", root.attrs.ek1_2, "2")
    check("最後一格藏起來", not set.entries[4].shown)
    eq("holds 更新", root.attrs.holds1, ";spell:100;spell:2061;item:5512;")
    -- 放回同一個選單的正中＝互換（拖出的那顆回到原位、被放上的那顆…）
    W.mouse[set.entries[3]] = { 0.5, 0.5 }
    W.cursor = { "spell", 4, "spell", 133, 133 }
    W:Drag(set.entries[3], "OnReceiveDrag")
    -- 原本 [100, 133, 2061, 5512]，拖出 133、放到 5512 正中 ⇒ 兩顆換位置：[100, 5512, 2061, 133]
    eq("互換：放回來的佔被放上那顆的原位", set.entries[4].attrs.ident, "spell:133")
    eq("互換：被換下的回到拖出的位置", set.entries[2].attrs.ident, "item:5512")
    eq("互換不留在游標", W.cursor, nil)
    eq("數量 4", root.attrs.count1, 4)
    -- 快捷列鎖定：沒按修飾鍵拖不出來
    root.attrs.barslocked = true
    W.api.IsModifiedClick = function() return false end
    W:Drag(set.entries[2], "OnDragStart")
    eq("鎖定時拖不出來", root.attrs.count1, 4)
    W.api.IsModifiedClick = function(k) return k == "PICKUPACTION" end
    W:Drag(set.entries[4], "OnDragStart")
    eq("按著拿起修飾鍵就可以", root.attrs.count1, 3)
    root.attrs.barslocked = nil
    -- 拖到剩一顆：解散
    W:Drag(set.entries[3], "OnDragStart")
    eq("剩兩顆", root.attrs.count1, 2)
    W:Drag(set.entries[2], "OnDragStart")
    eq("解散", root.attrs.gone1, true)
    eq("卸下", root.attrs.host1, nil)
    eq("宿主不再掛著", root.attrs["host-MultiBarBottomLeftButton1"], nil)
    check("grip 藏起來", not set.grip.shown)
    eq("OnChanged dissolved", X.LastCall("OnChanged").args[2], "dissolved")
    check("最後拖出的那顆在游標上", W.cursor and W.cursor[1] == "item" and W.cursor[2] == 5512)
    -- 解散後點宿主＝普通按鈕
    local n0 = #X.casts
    W:Click(X.frames.MultiBarBottomLeftButton1, "LeftButton", false)
    eq("解散後點宿主照常施放", #X.casts, n0 + 1)
    eq("插件側零違規", #W.violations, 0)
    -- 自動 flyout
    W:SetCombat(false)
    X.bar[62] = { "macro", 9 }
    X.Publish(2, { lead = "macro", host = "MultiBarBottomLeftButton2", auto = true,
        entries = { { "item", 1 }, { "item", 2 } } })
    W:SetCombat(true)
    W:Drag(X.sets[2].entries[2], "OnDragStart")
    eq("自動 flyout 拖不出來", root.attrs.count2, 2)
    W.cursor = { "spell", 1, "spell", 5, 5 }
    W:Drag(X.sets[2].tail, "OnReceiveDrag")
    eq("自動 flyout 拒收", X.LastCall("OnRefused").args[2], "auto")
    W:SetCombat(false)
end

------------------------------------------------------------
-- 7. 換頁掛／卸（主快捷列每一頁是獨立的列）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[3] = { "spell", 100 }          -- 第 1 頁第 3 格
    X.bar[15] = { "spell", 100 }         -- 第 2 頁第 3 格也放同一個技能
    root:SetAttribute("bkeys-ActionButton3", ";3;")
    X.Publish(1, { lead = "spell:100", host = "ActionButton3", slot = 3,
        entries = { { "spell", 100 }, { "spell", 133 } } })
    eq("第 1 頁掛著", root.attrs["host-ActionButton3"], 1)
    W:SetCombat(true)
    X.page = 2
    W:SetState(X.pager, "page", "2")
    eq("換到第 2 頁：slot 更新", root.attrs["slot-ActionButton3"], 15)
    eq("別頁的 flyout 睡著（同技能也不掛）", root.attrs["host-ActionButton3"], nil)
    eq("卸下原因 asleep", X.LastCall("OnUnhome").args[3], "asleep")
    eq("鍵還給遊戲", W:BindingsOf(root), "")
    X.page = 1
    W:SetState(X.pager, "page", "1")
    eq("回到第 1 頁：掛回來", root.attrs["host-ActionButton3"], 1)
    eq("鍵綁回來", W:BindingsOf(root), "3>MiliUIFlyoutsGrip1:3")
    -- 那格的技能換掉了：不掛
    X.page = 2; W:SetState(X.pager, "page", "2")
    X.bar[3] = { "spell", 999 }
    X.page = 1; W:SetState(X.pager, "page", "1")
    eq("格子換了技能就不掛", root.attrs["host-ActionButton3"], nil)
    eq("插件側零違規", #W.violations, 0)
    -- 額外列（只在第 1 頁）
    X.bar[3] = { "spell", 100 }
    W.api.HasBonusActionBar = function() return true end
    W.api.GetBonusBarOffset = function() return 1 end
    W.api.GetBonusBarIndex = function() return 7 end
    W:SetState(X.pager, "page", "b1")
    eq("額外列的頁碼", root.attrs.page, 7)
    eq("額外列 slot", root.attrs["slot-ActionButton3"], 75)
    X.page = 3
    W:SetState(X.pager, "page", "3")
    eq("不在第 1 頁時額外列不算", root.attrs.page, 3)
    W:SetCombat(false)
end

------------------------------------------------------------
-- 8. 宿主被拖走換掛（地雷 19）、擠出來的跟著走（地雷 16）、點一下放下（地雷 20）、放下後點擊被吃掉（地雷 54）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    X.bar[62] = { "spell", 500 }
    X.bar[63] = { "spell", 600 }
    root:SetAttribute("bkeys-MultiBarBottomLeftButton1", ";F;")
    root:SetAttribute("bkeys-MultiBarBottomLeftButton3", ";G;")
    root:SetAttribute("bkeys-ActionButton5", ";5;")
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1", entries = { { "spell", 100 }, { "spell", 133 } } })
    X.Publish(2, { lead = "spell:600", host = "MultiBarBottomLeftButton3", entries = { { "spell", 600 }, { "spell", 601 } } })
    local A, B, C = X.frames.MultiBarBottomLeftButton1, X.frames.MultiBarBottomLeftButton2, X.frames.MultiBarBottomLeftButton3
    W:SetCombat(true)
    W:Drag(A, "OnDragStart")
    eq("拿起宿主：卸下", root.attrs.host1, nil)
    eq("拿在手上", root.attrs["st-carry"], 1)
    eq("卸下原因 carried", X.LastCall("OnUnhome").args[3], "carried")
    eq("宿主的鍵還給遊戲", W:BindingsOf(root), "G>MiliUIFlyoutsGrip2:G")
    W:Drag(B, "OnReceiveDrag")
    eq("放到 B：掛上", root.attrs.host1, "MultiBarBottomLeftButton2")
    eq("st-carry 清掉", root.attrs["st-carry"], nil)
    check("grip 換到 B", X.sets[1].grip.parent == B)
    -- B 原本的技能（500）被拿起來了，不是 flyout：沒事
    -- 放下後那一下點擊被吃掉
    W:Click(B, "LeftButton", false)
    check("放開那一下不開選單", not X.sets[1].menu.shown)
    W:Click(B, "LeftButton", true)
    W:Click(B, "LeftButton", false)
    check("之後正常點擊會開", X.sets[1].menu.shown)
    W:Click(B, "LeftButton", true)
    W:Click(B, "LeftButton", false)
    check("再點關", not X.sets[1].menu.shown)
    -- 把手上的 500 放到 C（C 掛著 flyout 2）：600 被擠出來，flyout 2 跟著走
    W:Drag(C, "OnReceiveDrag")
    eq("被擠出來的 flyout 卸下", root.attrs.host2, nil)
    eq("被擠出來的變成拿在手上", root.attrs["st-carry"], 2)
    eq("C 現在放 500", X.bar[63][2], 500)
    -- 點一下放下（地雷 20）：拿著 600 點 ActionButton5（主快捷列，會換頁）
    X.cursorPlace, X.held = X.held, nil
    W:Click(X.frames.ActionButton5, "LeftButton", true)
    W:Click(X.frames.ActionButton5, "LeftButton", false)
    eq("點一下放下：掛上", root.attrs.host2, "ActionButton5")
    eq("放到主快捷列：記下格號", root.attrs.slot2, 5)
    eq("page 對照", root.attrs["page-5"], 2)
    -- flyout 1 現在在 B（沒有鍵）；A 的 F 跟著格子留在 A，不跟 flyout 走
    eq("綁定跟著新宿主的鍵", W:BindingsOf(root), "5>MiliUIFlyoutsGrip2:5")
    -- 拿在手上但丟掉了（游標其實空了）：點**有 flyout 的**宿主，按下吃掉（不施放它的技能，審查 邏輯 中-1），
    -- 放開交還給遊戲（預設按下施放，放開不施放），之後自我修復
    W:Drag(X.frames.ActionButton5, "OnDragStart")
    eq("又拿起來", root.attrs["st-carry"], 2)
    X.cursorPlace = nil
    local n0 = #X.casts
    W:Click(B, "LeftButton", true)
    eq("按下被吃掉：宿主的技能沒施放", #X.casts, n0)
    W:Click(B, "LeftButton", false)
    eq("放開交還給遊戲", #X.casts, n0 + 1)
    check("交還的是放開那一下", (X.casts[#X.casts] or ""):find(":false$") ~= nil)
    -- R2（審查 N2）：按下被吃掉的那次只標「可疑」，再一次沒變動的放開才清掉
    eq("第一次沒放下：記號留著（可疑）", root.attrs["st-carry"], 2)
    W:Click(B, "LeftButton", true)
    W:Click(B, "LeftButton", false)
    eq("沒有放下任何東西：清掉 st-carry", root.attrs["st-carry"], nil)
    W:Click(B, "LeftButton", true)
    W:Click(B, "LeftButton", false)
    check("之後點宿主正常開關", X.sets[1].menu.shown)
    -- 鎖定快捷列拖不起來：格子沒變，什麼都不做
    W:Click(B, "LeftButton", true)
    W:Click(B, "LeftButton", false)
    local saved = B.OnDragStart
    B.OnDragStart = function() end
    W:Drag(B, "OnDragStart")
    eq("拖不起來就不卸", root.attrs.host1, "MultiBarBottomLeftButton2")
    B.OnDragStart = saved
    eq("插件側零違規", #W.violations, 0)
    eq("沒有 soft error", #W.softErrors, 0)
    W:SetCombat(false)
    -- 脫戰拖宿主：片段不管（交給插件）
    W:Drag(B, "OnDragStart")
    eq("脫戰拖走：片段不卸（插件的 Follow 做）", root.attrs.host1, "MultiBarBottomLeftButton2")
end

------------------------------------------------------------
-- 9. reset、shut 清狀態；unhome 開著的選單
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    root:SetAttribute("bkeys-MultiBarBottomLeftButton1", ";F;")
    X.Publish(1, { lead = "spell:100", host = "MultiBarBottomLeftButton1", entries = { { "spell", 100 }, { "spell", 133 } } })
    W:Press("F", true)
    root:SetAttribute("st-carry", 1)
    X.Sub("reset")
    for _, a in ipairs(S.ST) do check("reset 清 " .. a, root.attrs[a] == nil) end
    X.Sub("unhome", 1, "lost")
    check("unhome 關掉開著的選單", not X.sets[1].menu.shown and root.attrs.open == nil)
    eq("unhome 回呼帶原因", X.LastCall("OnUnhome").args[3], "lost")
    X.Sub("bind")
    eq("沒掛著就沒有綁定", W:BindingsOf(root), "")
end

------------------------------------------------------------
-- 10. place 跟 Shape.Layout 逐格一致（16 種形狀 × 1..12 顆 × 方／長方宿主 × 大小）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    local set = X.sets[1]
    local host = "MultiBarBottomLeftButton1"
    local bad = 0
    for _, dims in ipairs({ { 45, 45, 1 }, { 36, 36, 1.5 }, { 60, 40, 0.75 } }) do
        local bw, bh, size = dims[1], dims[2], dims[3]
        root:SetAttribute("bw-" .. host, bw)
        root:SetAttribute("bh-" .. host, bh)
        root:SetAttribute("size", size)
        for _, s in ipairs(Shape.LIST) do
            for n = 1, 12 do
                local ents = {}
                for i = 1, n do ents[i] = { "spell", 1000 + i } end
                root:SetAttribute("shape1", Shape.Id(s))
                X.Publish(1, { lead = "spell:100", host = host, entries = ents, shape = Shape.Id(s) })
                local scale = bw / 45 * size
                local m = Shape.Metrics(bw / scale, size)
                -- Metrics(宿主寬, 大小)：宿主寬以選單單位計＝45/size ⇒ 圖示 30
                -- 選單框不含「+」格（它在選單外側），所以比對 tail＝false 的版面
                local lay = Shape.Layout(s, n, m, bw / scale, bh / scale, false)
                local layT = Shape.Layout(s, n, m, bw / scale, bh / scale, true)
                local menu = set.menu
                local p = menu.points[1]
                local l, b = p[4], p[5]
                if math.abs(menu.scale - scale) > 1e-9 then bad = bad + 1 end
                if math.abs(l - lay.rect.l) > 1e-6 or math.abs(b - lay.rect.b) > 1e-6
                    or math.abs(menu.width - (lay.rect.r - lay.rect.l)) > 1e-6
                    or math.abs(menu.height - (lay.rect.t - lay.rect.b)) > 1e-6 then
                    bad = bad + 1
                    if bad < 4 then print("rect 不一致", Shape.Id(s), n, l, lay.rect.l, b, lay.rect.b) end
                end
                for k = 1, n do
                    local ep = set.entries[k].points[1]
                    local cx, cy = ep[4] + l, ep[5] + b
                    if math.abs(cx - lay.cells[k].x) > 1e-6 or math.abs(cy - lay.cells[k].y) > 1e-6 then
                        bad = bad + 1
                        if bad < 4 then print("格不一致", Shape.Id(s), n, k, cx, lay.cells[k].x, cy, lay.cells[k].y) end
                    end
                end
                -- 「+」格：非置中形狀跟 Layout(tail) 的第 n+1 格一致；置中形狀在第 n 格之後一格
                local tp = set.tail.points[1]
                local tx, ty = tp[4] + l, tp[5] + b
                local want
                if s.mid then
                    want = { x = lay.cells[n].x + lay.run.x * lay.step, y = lay.cells[n].y + lay.run.y * lay.step }
                else
                    want = layT.cells[n + 1]
                end
                if math.abs(tx - want.x) > 1e-6 or math.abs(ty - want.y) > 1e-6 then
                    bad = bad + 1
                    if bad < 4 then print("+ 格不一致", Shape.Id(s), n, tx, want.x, ty, want.y) end
                end
            end
        end
    end
    eq("place 與 Shape.Layout 逐格一致", bad, 0)
    eq("選單 strata 跟宿主", set.menu.strata, "MEDIUM")
    eq("選單 level", set.menu.level, 520)
    check("grip 墊過快捷鍵文字層（500）", set.grip.level >= 510)
    check("圖示墊在選單之上", set.entries[1].level == 522)
end

------------------------------------------------------------
-- 11. keys 跟 Keys.Assign＋Keys.Plan 逐案一致（隨機）
------------------------------------------------------------
do
    local X = NewWorld()
    local W, root = X.W, X.root
    X.bar[61] = { "spell", 100 }
    local host = "MultiBarBottomLeftButton1"
    local KEY_POOLS = { "1", "2", "3", "Q", "E", "SHIFT-1", "F", "-", "=", "ALT-2", "CTRL-SHIFT-Q", "BUTTON4" }
    local HOSTS = { {}, { "1" }, { "SHIFT-3" }, { "ALT-F", "SHIFT-F" }, { "CTRL-SHIFT-Q", "2" }, { "SHIFT--" } }
    math.randomseed(12345)
    local bad = 0
    for trial = 1, 300 do
        local n = math.random(1, 12)
        local own, spot = {}, {}
        local ents = {}
        for i = 1, n do
            ents[i] = { "spell", 2000 + i }
            if math.random() < 0.2 then own[i] = KEY_POOLS[math.random(#KEY_POOLS)]; ents[i].key = own[i] end
        end
        for i = 1, 12 do
            root.attrs["spot" .. i] = nil
            if math.random() < 0.15 then spot[i] = KEY_POOLS[math.random(#KEY_POOLS)]; root:SetAttribute("spot" .. i, spot[i]) end
        end
        local hk = HOSTS[math.random(#HOSTS)]
        root:SetAttribute("bkeys-" .. host, #hk > 0 and (";" .. table.concat(hk, ";") .. ";") or nil)
        for i = 1, 12 do X.sets[1].entries[i].attrs.ekey = nil end
        X.Publish(1, { lead = "spell:100", host = host, entries = ents })
        local asg = Keys.Assign(n, own, spot)
        local plan = Keys.Plan(asg, hk)
        local ok = (root.attrs.pkn1 == #plan)
        for j, p in ipairs(plan) do
            if root.attrs["pk1_" .. j] ~= p.key or root.attrs["pe1_" .. j] ~= p.index then ok = false end
        end
        for i = 1, n do if root.attrs["ek1_" .. i] ~= asg[i] then ok = false end end
        if not ok then
            bad = bad + 1
            if bad < 3 then print("keys 不一致", trial, n, table.concat(hk, ","), root.attrs.pkn1, #plan) end
        end
    end
    eq("keys 與 Keys.Assign＋Plan 一致（300 組）", bad, 0)
end

T.done()
