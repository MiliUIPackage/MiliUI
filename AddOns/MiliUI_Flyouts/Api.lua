------------------------------------------------------------
-- 對外入口：/mfly 指令、插件收納選單、米利UI選單
--
--   /mfly                開設定視窗（A4 之前先印一行說明）
--   /mfly help           指令一覽
--   /mfly debug          版本、狀態、最近的錯誤（不含角色名與伺服器）
--   /mfly profile <名稱> 切換設定檔（設定視窗做好之前的後門；名稱照列表打）
--   /mfly new|skin|dump  A2 實機測試用的暫時指令（TODO(A4) 移除或併入 debug）
--
-- 名稱沒有跟同類插件的 /ff、/flyouts 撞（決策 D1）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

-- TODO(A4)：設定視窗（Options/Panel.lua）做好之後改成 ns.Options.Open(tabId)
function ns.OpenOptions(tabId)
    if ns.Options and ns.Options.Open then
        ns.Options.Open(tabId)
        return
    end
    ns.Print(L["The settings window isn't available yet."])
end

-- 插件收納選單（小地圖旁）
function _G.MiliUIFlyouts_OnAddonCompartmentClick()
    ns.OpenOptions()
end

-- 米利UI選單（ESC 選單「米利UI設定」滑過展開）的項目。
-- 直接往全域表塞：兩邊沒有相依宣告、載入順序不保證，玩家也可能沒裝本體
MiliUI_MenuEntries = MiliUI_MenuEntries or {}
MiliUI_MenuEntries[#MiliUI_MenuEntries + 1] = {
    key     = "flyouts",
    text    = L["MiliUI Flyouts"],
    icon    = ns.Media.ADDON_ICON,
    order   = 27,
    OnClick = function() ns.OpenOptions() end,
}

------------------------------------------------------------
-- /mfly debug（最小版；A4 的 Diag 會接手並加上每顆按鈕的包裝成敗、待辦、被擋動作）
-- 只描述「有沒有」與數量，不印角色名、伺服器與可能是秘密的值
------------------------------------------------------------
local function Debug()
    local build = select(2, GetBuildInfo())
    ns.Print("v" .. ns.VERSION .. "  build " .. tostring(build)
        .. (ns.IS_FOREVER and "  forever" or "")
        .. (ns.dormant and "  DORMANT" or "")
        .. "  combat=" .. tostring(InCombatLockdown() and true or false))
    local mgr = ns.Profiles.mgr
    if mgr then
        local p = ns.profile
        local name = mgr:ActiveName()
        local kind = (name == mgr.env.charName() and "own") or (name == mgr.env.className() and "class")
            or (name == ns.Profiles.DEFAULT and "default") or "custom"
        local count = 0
        for _ in pairs(ns.db.profiles) do count = count + 1 end
        print(("  profile=%s (%d total)  flyouts=%d  skin=%s  size=%s"):format(
            kind, count, p and #p.flyouts or 0, p and p.skin or "?", p and tostring(p.size) or "?"))
        if p then
            for i, fly in ipairs(p.flyouts) do
                print(("  %d. %s  entries=%d%s%s"):format(i, fly.main.kind, #fly.entries,
                    fly.slot and ("  slot=" .. fly.slot) or "", fly.auto and ("  auto=" .. fly.auto) or ""))
            end
        end
    end
    if #ns.errors == 0 then
        print("  " .. L["No errors recorded"])
    else
        for i, err in ipairs(ns.errors) do print(("  %d. %s"):format(i, err)) end
    end
end

------------------------------------------------------------
-- TODO(A4) 移除或併入 debug：A2 實機測試用的暫時指令（開發用，輸出不進語系檔，同 /mfly debug 的慣例）
--   /mfly new <按鈕名> <spell|item|macro> <id…>   以該按鈕現有動作為 main 建立（脫戰）
--   /mfly skin <black|class|blizzard>
--   /mfly dump                                   目前 flyout 與掛載狀態
------------------------------------------------------------
local function DevNew(rest)
    if InCombatLockdown() then ns.Print(L["Can't change settings during combat"]); return end
    local name, kind, ids = rest:match("^(%S+)%s+(%a+)%s+(.+)$")
    if not name then ns.Print("/mfly new <ActionButton1> <spell|item|macro> <id ...>"); return end
    local b = _G[name]
    if not (b and ns.Bars.Info(name)) then ns.Print("not a supported action button: " .. name); return end
    local slot = ns.Bars.Slot(b)
    local main, why = slot and ns.Actions.FromAction(slot)
    if not main then ns.Print("that button has nothing usable (" .. tostring(why) .. ")"); return end
    local p = ns.profile
    local fly
    for tok in ids:gmatch("%S+") do
        local e
        if kind == "spell" or kind == "item" then
            local id = tonumber(tok)
            if id then e = { kind = kind, id = id } end
        elseif kind == "macro" then
            local idx = GetMacroIndexByName and GetMacroIndexByName(tok)
            local mname, _, body = idx and idx > 0 and GetMacroInfo(idx)
            if mname then e = { kind = "macro", id = mname, text = body or "" } end
        end
        if not e then
            ns.Print("skipped: " .. tok)
        elseif not fly then
            local err
            fly, err = ns.Model.New(main, e, ns.Actions.BaseSpell)
            if not fly then ns.Print("skipped " .. tok .. ": " .. tostring(err)) end
        else
            local ok, err = ns.Model.Add(fly, e, nil, { base = ns.Actions.BaseSpell })
            if not ok then ns.Print("skipped " .. tok .. ": " .. tostring(err)) end
        end
    end
    if not fly then return end
    if ns.Bars.IsPaged(name) then fly.slot = slot end
    p.flyouts[#p.flyouts + 1] = fly
    ns.Layout.All("new")
    ns.Print(("flyout %d on %s: %d entries"):format(#p.flyouts, name, #fly.entries))
end

local function DevSkin(rest)
    local s = strlower(strtrim(rest or ""))
    if not ns.DB.SKINS[s] then ns.Print("/mfly skin <black|class|blizzard>"); return end
    ns.profile.skin = s
    ns.Skin.ApplyAll()
    for f = 1, ns.Layout.rt.nfly do ns.Display.Refresh(f) end
    ns.Print("skin = " .. ns.Skin.Current())
end

local function DevDump()
    local rt, Root = ns.Layout.rt, ns.Root
    local p = ns.profile
    ns.Print(("flyouts=%d  pools=%d  open=%s  ready=%s  combat=%s  pager=%s"):format(
        p and #p.flyouts or 0, ns.Frames.count, tostring(Root.Get("open")), tostring(ns.ready),
        tostring(InCombatLockdown() and true or false), tostring(ns.Pager.driver)))
    if p then
        for f, fly in ipairs(p.flyouts) do
            print(("  %d. %s  host=%s  why=%s  shown=%s/%d  shape=%s  slot=%s  lead=%s  keys=%s"):format(
                f, ns.Model.Key(fly.main), tostring(Root.Get("host" .. f)), tostring(rt.why[f]),
                tostring(Root.Get("count" .. f)), #fly.entries, tostring(Root.Get("shape" .. f) or "auto"),
                tostring(fly.slot), tostring(Root.Get("lead" .. f)), tostring(Root.Get("pkn" .. f))))
        end
    end
    local bad, total = 0, 0
    for _, ok in pairs(Root.wraps) do
        total = total + 1
        if not ok then bad = bad + 1 end
    end
    print(("  wraps: %d ok, %d failed"):format(total - bad, bad))
    local pend = Root.Pending()
    if #pend > 0 then print("  pending: " .. table.concat(pend, ", ")) end
    for k in pairs(ns.Follow.carry) do print("  carried: " .. ns.Model.Key(k.main)) end
end

local function Help()
    ns.Print(L["Commands:"])
    print("  /mfly — " .. L["open settings"])
    print("  /mfly profile <name> — " .. L["switch profile"])
    print("  /mfly debug — " .. L["status for bug reports"])
end

SLASH_MILIUIFLYOUTS1 = "/mfly"
SLASH_MILIUIFLYOUTS2 = "/miliuiflyouts"
SlashCmdList.MILIUIFLYOUTS = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = strlower(cmd or "")
    if cmd == "debug" then
        Debug()
    elseif cmd == "new" then
        if not ns.dormant then DevNew(rest) end
    elseif cmd == "skin" then
        if not ns.dormant then DevSkin(rest) end
    elseif cmd == "dump" then
        if not ns.dormant then DevDump() end
    elseif cmd == "help" or cmd == "?" then
        Help()
    elseif cmd == "profile" then
        if ns.dormant then return end
        if rest == "" then
            local list = {}
            for _, n in ipairs(ns.Profiles.mgr:List()) do list[#list + 1] = ns.Profiles.DisplayName(n) end
            ns.Print(L["Profiles:"] .. " " .. table.concat(list, ", "))
        elseif ns.Profiles.Do("Use", rest == L["Default"] and ns.Profiles.DEFAULT or rest) then
            ns.Print(L["Now using profile: %s"]:format(ns.Profiles.DisplayName(ns.Profiles.mgr:ActiveName())))
        end
    else
        ns.OpenOptions()
    end
end
