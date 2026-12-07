------------------------------------------------------------
-- 佈置（Settle）：把存檔、Model／Keys／Bars 的結果發佈成 root 的屬性，再叫片段的子程序排到框上
--
-- 分工：幾何（place）、挑選鍵（keys）、綁定（bind）、掛卸（home／unhome）、換頁（page）在執行期只有
-- 片段那一份；這裡只負責「輸入」——每顆按鈕的尺寸／自動方向／鍵、每個 flyout 的內容與 main、全域旗標——
-- 然後 Root.Sub 叫子程序。戰鬥中片段改過的內容（加入、拖出、換位、解散）脫戰時由 Harvest 讀回存檔。
--
-- 時機（DESIGN §7：沒有常駐 ticker）
--   登入：layout 階段先排一次（用上次記下的方向與縮放：chars[…].laid，地雷 22），之後 0.25 秒一次
--         重排到結果穩定（最多 3 秒），穩定了就停、記下 laid
--   之後：Follow 的事件、設定檔切換、按鍵變動（合併）、滑鼠指向施法／鎖定快捷列的設定、編輯模式結束、
--         格線顯示／隱藏（只重算層級）、脫戰結算
--
-- 公開函式
--   Layout.All(reason) → bool          整套（戰鬥中記 pending 回 false）
--   Layout.One(f) → bool               單一 flyout（內容或形狀變了）
--   Layout.Harvest(f) → "kept"|"changed"|"deleted"|nil   把框上的內容讀回存檔（脫戰）
--   Layout.Shut()                      關掉開著的選單（脫戰）
--   Layout.EntryAt(f, i) → entry|nil   第 f 個 flyout 選單上第 i 格是什麼（給 Display）
--   Layout.IdentOf(e) → string         片段用的身分（spell:1、item:2、macro:<編號>、mount:3…）
--   Layout.rt                          執行期狀態（host、vis、byIdent、hostSlot、lostKeys、pageSlot…）
--   ★純函式（Tests/Layout_test.lua）：
--   Layout.LeadOf(kind, id, sub) → string        動作格身分（跟片段 ident 同一套）
--   Layout.LeadFromEntry(e) → string|nil         main 不在列上時預期的動作格身分
--   Layout.MenuLevel(levels) → number            同 strata 所有快捷鍵（含文字層 500）之上 +20
--   Layout.Merge(full, vis, newVis) → list       「隱藏沒有的」藏著的那幾顆放回原位
--   Layout.KeyList(keys) → ";A;B;"|nil
--   Layout.FromIdent(ident, macroInfo) → entry|nil
------------------------------------------------------------
local _, ns = ...

local Layout = {}
ns.Layout = Layout

local Model, Keys, Shape, Bars, A = ns.Model, ns.Keys, ns.Shape, ns.Bars, ns.Actions
local Root, Frames, Snippets = ns.Root, ns.Frames, ns.Snippets
local Secret = ns.Secret
local pairs, ipairs, type, tostring, tonumber, wipe = pairs, ipairs, type, tostring, tonumber, wipe
local max, floor = math.max, math.floor
local concat = table.concat
local match = string.match

local rt = {
    fly = {},        -- [f] = 存檔裡的 flyout
    host = {},       -- [f] = 按鈕名（片段回呼維護）
    hostOf = {},     -- [flyout 表] = 按鈕名（編號會因刪除位移，Follow 認表不認編號）
    why = {},        -- [f] = 沒掛著的原因
    vis = {},        -- [f] = { 原始索引… }（選單上第 i 格是 fly.entries[vis[i]]）
    byIdent = {},    -- [f] = { [ident] = entry }
    dirty = {},      -- [f] = true：片段改過內容，脫戰要 Harvest
    hostSlot = {},   -- [動作格] = f（掛著的宿主那一格）
    pageSlot = {},   -- [動作格] = f（主快捷列的 flyout 認的絕對格號）
    lostKeys = {},   -- [Follow.KeyOf(main)] = true（失聯的）
    nfly = 0,
}
Layout.rt = rt

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function Layout.LeadOf(kind, id)
    if not kind then return nil end
    if kind == "macro" or id == nil then return kind end
    return kind .. ":" .. tostring(id)
end

-- main 沒有掛在任何按鈕上時，片段用來認它的動作格身分（受限環境對坐騎等只給種類，地雷 12）
local LEAD_KIND = { mount = "summonmount", battlepet = "summonpet", equipmentset = "equipmentset", macro = "macro" }
function Layout.LeadFromEntry(e)
    if not e then return nil end
    local k = LEAD_KIND[e.kind]
    if k then return k end
    return e.kind .. ":" .. tostring(e.id)
end

-- 快捷鍵文字層（TextOverlayContainer）寫死 level 500，選單要蓋過相鄰按鈕的鍵位文字（地雷 38）
function Layout.MenuLevel(levels)
    local top = 500
    for _, l in ipairs(levels) do if l > top then top = l end end
    return top + 20
end

function Layout.Merge(full, vis, newVis)
    local hidden, isVis = {}, {}
    for _, i in ipairs(vis or {}) do isVis[i] = true end
    for i = 1, #full do
        if not isVis[i] then hidden[#hidden + 1] = i end
    end
    local out = {}
    for i, e in ipairs(newVis) do out[i] = e end
    for _, i in ipairs(hidden) do
        local at = i
        if at > #out + 1 then at = #out + 1 end
        table.insert(out, at, full[i])
    end
    return out
end

function Layout.KeyList(keys)
    if not keys or #keys == 0 then return nil end
    return ";" .. concat(keys, ";") .. ";"
end

-- 片段的身分字串 → 存檔用的 entry。macroInfo(index) → name, body
function Layout.FromIdent(ident, macroInfo)
    local kind, id = match(ident or "", "^(%a+):(.+)$")
    if kind == "spell" or kind == "item" or kind == "mount" or kind == "outfit" then
        id = tonumber(id)
        if not id then return nil end
        return { kind = kind, id = id }
    elseif kind == "macro" then
        -- ⚠ 不能寫成 `macroInfo and macroInfo(…)`：and 會把第二個回傳值截掉（.claude/notes/wow-lua-and-or-pitfalls.md）
        if not macroInfo then return nil end
        local name, body = macroInfo(tonumber(id))
        if not name then return nil end
        return { kind = "macro", id = name, text = body or "" }
    elseif kind == "battlepet" or kind == "equipmentset" then
        return { kind = kind, id = id }
    end
end

------------------------------------------------------------
-- entry 的屬性
------------------------------------------------------------
local function Bool(fn, ...)
    if type(fn) ~= "function" then return nil end
    return Secret.ToBool((Secret.SafeCall(fn, ...))) or nil
end

function Layout.IdentOf(e)
    if e.kind == "macro" then
        local idx = A.MacroIndex(e)
        if idx then return "macro:" .. idx end
        return "macro#" .. Model.Hash((e.id or "") .. "\n" .. (e.text or ""))
    end
    return e.kind .. ":" .. tostring(e.id)
end

local scratch = {}
local function EntryAttrs(e)
    wipe(scratch)
    local attrs = A.Attributes(e)
    if attrs then for k, v in pairs(attrs) do scratch[k] = v end end
    scratch.ident = Layout.IdentOf(e)
    scratch.ekey = e.key
    if e.kind == "spell" then
        local base = A.BaseSpell(e.id)
        if base and base ~= e.id then scratch.alias = "spell:" .. base end
        scratch.help = Bool(C_Spell and C_Spell.IsSpellHelpful, e.id)
        scratch.harm = Bool(C_Spell and C_Spell.IsSpellHarmful, e.id)
        if Bool(C_Spell and C_Spell.IsPressHoldReleaseSpell, e.id) then
            scratch.typerelease = "spell"
            scratch.pressAndHoldAction = true
        end
    elseif e.kind == "item" then
        scratch.help = Bool(C_Item and C_Item.IsHelpfulItem, e.id)
        scratch.harm = Bool(C_Item and C_Item.IsHarmfulItem, e.id)
    elseif e.kind == "mount" then
        scratch.help = nil
    end
    return scratch
end

local ATTR_NAMES = {}
for a in Snippets.ENTRY_ATTRS:gmatch("[^;]+") do ATTR_NAMES[#ATTR_NAMES + 1] = a end

local function WriteEntry(btn, attrs)
    for _, a in ipairs(ATTR_NAMES) do
        local v = attrs and attrs[a]
        if btn:GetAttribute(a) ~= v then btn:SetAttribute(a, v) end
    end
end

------------------------------------------------------------
-- 全域與按鈕
------------------------------------------------------------
local function CharRecord()
    local mgr = ns.Profiles.mgr
    return mgr and mgr:Char()
end

local function PublishGlobals(p)
    Root.Set("size", p.size)
    Root.Set("twice", p.twice or nil)
    local mc = C_CVar and C_CVar.GetCVarBool and Secret.SafeCall(C_CVar.GetCVarBool, "enableMouseoverCast")
    Root.Set("mousecast", mc == true or nil)
    local mod = GetModifiedClick and Secret.PlainText((Secret.SafeCall(GetModifiedClick, "MOUSEOVERCAST")))
    Root.Set("mousemod", (mod and mod ~= "NONE") or nil)
    Root.Set("barslocked", Bars.Locked() or nil)
    Root.Set("defkeys", Layout.KeyList(Keys.DEFAULT))
    Root.Set("ckeys", Layout.KeyList(Keys.CLOSE))
    for i = 1, Model.MAX do
        Root.Set("spot" .. i, p.spotKeys and p.spotKeys[i] or nil)
    end
end

-- 每條列算一次方向（拿第一顆存在的按鈕問鄰居），不是每顆都問
local function BarVertical()
    local out = {}
    for _, bar in ipairs(Bars.LIST) do
        for i = 1, Bars.N do
            local b = _G[bar.prefix .. i]
            if b then out[bar.prefix] = Bars.IsVertical(b); break end
        end
    end
    return out
end

local wrapped = false
local function WrapButtons()
    if wrapped or InCombatLockdown() then return end
    wrapped = true
    local S = Snippets
    Bars.Each(function(b)
        Root.Wrap(b, "OnClick", S.HOST_CLICK_PRE, S.HOST_CLICK_POST)
        Root.Wrap(b, "OnDragStart", S.HOST_DRAG_PRE, S.HOST_DRAG_POST)
        Root.Wrap(b, "OnReceiveDrag", S.HOST_DROP_PRE, S.HOST_DROP_POST)
    end)
end
Layout.WrapButtons = WrapButtons

-- 回傳這次的幾何是不是全部都是實測（就緒判斷用）
local function PublishButtons()
    local vert = BarVertical()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local char = CharRecord()
    local laid = char and char.laid
    local real = true
    local levels = {}
    Bars.Each(function(b, name, bar)
        Root.Ref("b-" .. name, b)
        Root.Set("paged-" .. name, bar.paged or nil)
        Root.Set("bkeys-" .. name, Layout.KeyList(Bars.HostKeys(name)))
        if not bar.paged then Root.Set("slot-" .. name, Bars.Slot(b)) end
        local x, y, w, h = Bars.Center(b)
        local rec = laid and laid[name]
        if x and w and w > 0 then
            Root.Set("bw-" .. name, w)
            Root.Set("bh-" .. name, h)
            Root.Set("way-" .. name, Shape.Id(Shape.Auto(vert[bar.prefix], x, y, sw, sh)))
        elseif rec then
            real = false
            Root.Set("bw-" .. name, rec.scale and rec.scale * Shape.M.BASE or nil)
            Root.Set("bh-" .. name, rec.scale and rec.scale * Shape.M.BASE or nil)
            Root.Set("way-" .. name, rec.way)
        end
        local lv = Secret.PlainNumber(b:GetFrameLevel())
        if lv then levels[#levels + 1] = lv end
        local tc = b.TextOverlayContainer
        lv = tc and tc.GetFrameLevel and Secret.PlainNumber(tc:GetFrameLevel())
        if lv then levels[#levels + 1] = lv end
    end)
    Root.Set("mlevel", Layout.MenuLevel(levels))
    return real
end

------------------------------------------------------------
-- flyout
------------------------------------------------------------
local function HideLacking(p, fly)
    return p.hideLacking or fly.auto ~= nil
end

local publishedPages = {}

local function PublishFly(f, fly, p)
    local set = Frames.Ensure(f)
    if not set then return end
    -- 同一法術的各等級維持等級順序（只在它們佔的格位之間調；對照表 §9.1、地雷 7）。
    -- 只有永恆版有多等級：正式服的子標題不是等級，排了反而會打亂玩家自己的順序（決策 A3-11）
    if p.keepRanks and ns.IS_FOREVER and not fly.auto then Model.SortRanks(fly, A.Rank) end
    local hide = HideLacking(p, fly)
    local vis = Model.Visible(fly, A.Have, hide)
    rt.vis[f] = vis
    local by = rt.byIdent[f] or {}
    wipe(by)
    rt.byIdent[f] = by
    for i = 1, Model.MAX do
        local orig = vis[i]
        local e = orig and fly.entries[orig]
        if e then
            local attrs = EntryAttrs(e)
            by[attrs.ident] = e
            WriteEntry(set.entries[i], attrs)
        else
            WriteEntry(set.entries[i], nil)
        end
    end
    Root.Set("count" .. f, #vis)
    Root.Set("shape" .. f, Shape.Valid(fly.shape) and Shape.Id(fly.shape) or nil)
    Root.Set("auto" .. f, fly.auto and true or nil)
    Root.Set("slot" .. f, fly.slot)
    Root.Set("gone" .. f, nil)
    if fly.slot then
        Root.Set("page-" .. fly.slot, f)
        publishedPages[fly.slot] = f
        rt.pageSlot[fly.slot] = f
    end
    Root.Sub("rehold", f)
end

local function ClearFly(f)
    if not Frames.Get(f) then return end
    if Root.Get("host" .. f) then Root.Sub("unhome", f, "reset") end
    Root.Set("count" .. f, 0)
    Root.Set("lead" .. f, nil)
    Root.Set("slot" .. f, nil)
    Root.Set("shape" .. f, nil)
    Root.Set("auto" .. f, nil)
    Root.Set("gone" .. f, nil)
    Root.Set("lastid" .. f, nil)
    local set = Frames.Get(f)
    for i = 1, Model.MAX do WriteEntry(set.entries[i], nil) end
    rt.fly[f], rt.vis[f], rt.why[f] = nil, nil, nil
end

-- 宿主決定好之後：main 的動作格身分（片段比對用）
local function PublishLead(f, fly, name)
    local lead
    local b = name and _G[name]
    local slot = b and Bars.Slot(b)
    if slot and GetActionInfo then
        local kind, id = GetActionInfo(slot)
        lead = Layout.LeadOf(Secret.PlainText(kind), Secret.PlainNumber(id) or Secret.PlainText(id))
    end
    Root.Set("lead" .. f, lead or Layout.LeadFromEntry(fly.main))
end

local function Delete(fly)
    local list = ns.profile and ns.profile.flyouts
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fly then table.remove(list, i) end
    end
end
Layout.Delete = Delete

------------------------------------------------------------
-- Harvest：戰鬥中（或脫戰的片段路徑）改過的內容讀回存檔
------------------------------------------------------------
local function MacroInfo(index)
    if not (index and GetMacroInfo) then return end
    local name, _, body = GetMacroInfo(index)
    return Secret.PlainText(name), Secret.PlainText(body)
end

function Layout.Harvest(f)
    if InCombatLockdown() then rt.dirty[f] = true; return nil end
    rt.dirty[f] = nil
    local fly = rt.fly[f]
    if not fly then return nil end
    if Root.Get("gone" .. f) then
        Delete(fly)
        return "deleted"
    end
    local n = Root.Get("count" .. f) or 0
    local by = rt.byIdent[f] or {}
    local newVis, same = {}, (n == #(rt.vis[f] or {}))
    for i = 1, n do
        local btn = Frames.Entry(f, i)
        local ident = btn and btn:GetAttribute("ident")
        local e = ident and by[ident]
        if e then
            e = Model.Copy(e)
        else
            e = Layout.FromIdent(ident, MacroInfo)
            same = false
        end
        if e then
            e.key = btn:GetAttribute("ekey")
            newVis[#newVis + 1] = e
            local old = fly.entries[(rt.vis[f] or {})[i] or 0]
            if not old or not Model.Same(old, e) then same = false end
        end
    end
    if same then return "kept" end
    fly.entries = Layout.Merge(fly.entries, rt.vis[f], newVis)
    if not Model.Normalize(fly) then
        Delete(fly)
        return "deleted"
    end
    return "changed"
end

------------------------------------------------------------
-- 整套／單一
------------------------------------------------------------
-- 每個 flyout 的宿主。丟掉的（Follow 判定 discard）從存檔刪除；結果以 flyout 表為鍵，刪除造成的編號位移不影響
local function Resolve(p)
    local scan = ns.Follow.Scan()
    local taken, out = {}, {}
    local keep = {}
    for _, fly in ipairs(p.flyouts) do
        local name, why, cand = ns.Follow.Resolve(fly, scan, taken)
        if why ~= "discard" then
            keep[#keep + 1] = fly
            if name then
                taken[name] = fly
                -- 搬到主快捷列＝認那一頁的那一格；搬離＝不分頁（對照表 §2.5）
                if cand then
                    if cand.paged then fly.slot = cand.slot else fly.slot = nil end
                end
            end
            out[fly] = { name = name, why = why }
        end
    end
    if #keep ~= #p.flyouts then
        wipe(p.flyouts)
        for i, fly in ipairs(keep) do p.flyouts[i] = fly end
    end
    return out
end

local function Settle(reason)
    local p = ns.profile
    if not p or not Root.frame then return end
    WrapButtons()
    -- 片段改過、還沒讀回的先讀回
    for f in pairs(rt.dirty) do Layout.Harvest(f) end
    PublishGlobals(p)
    local real = PublishButtons()
    local res = Resolve(p)
    wipe(rt.fly)
    wipe(rt.hostSlot)
    wipe(rt.pageSlot)
    wipe(rt.lostKeys)
    local old = publishedPages
    publishedPages = {}
    local n = #p.flyouts
    for f, fly in ipairs(p.flyouts) do
        rt.fly[f] = fly
        PublishFly(f, fly, p)
    end
    for slot in pairs(old) do
        if not publishedPages[slot] then Root.Set("page-" .. slot, nil) end
    end
    local top = max(n, rt.nfly)
    rt.nfly = n
    Root.Set("nfly", n)
    for f = 1, n do
        local fly = p.flyouts[f]
        local r = res[fly]
        local name = r and r.name
        rt.why[f] = r and r.why
        PublishLead(f, fly, name)
        if name then
            Root.Sub("home", f, name)
            local b = _G[name]
            local slot = b and Bars.Slot(b)
            if slot then rt.hostSlot[slot] = f end
        else
            if Root.Get("host" .. f) then Root.Sub("unhome", f, rt.why[f] or "lost") end
            Root.Sub("keys", f)
            if rt.why[f] == "lost" then
                local k = ns.Follow.KeyOf(fly.main)
                if k then rt.lostKeys[k] = true end
            end
        end
    end
    for f = n + 1, top do ClearFly(f) end
    if ns.Pager and ns.Pager.frame then ns.Pager.Refresh() end
    Root.Sub("bind")
    ns.Fire("Laid", reason)
    return real
end

function Layout.All(reason)
    local real
    local ok = Root.Guard("layout", function() real = Settle(reason) end)
    return ok, real
end

function Layout.One(f)
    -- 單一 flyout 的內容或形狀變了：flyout 數量沒變時只重發佈它自己，其餘不動
    return Root.Guard("layout", function()
        local p = ns.profile
        local fly = p and p.flyouts[f]
        if not fly or rt.fly[f] ~= fly or #p.flyouts ~= rt.nfly then
            Settle("one")
            return
        end
        PublishGlobals(p)
        PublishFly(f, fly, p)
        local name = rt.host[f]
        if name then Root.Sub("home", f, name) else Root.Sub("keys", f) end
        Root.Sub("bind")
        ns.Fire("Laid", "one", f)
    end)
end

function Layout.Shut()
    if not InCombatLockdown() and Root.Get("open") then Root.Sub("shut") end
end

function Layout.EntryAt(f, i)
    local vis = rt.vis[f]
    local fly = rt.fly[f]
    local btn = Frames.Entry(f, i)
    local ident = btn and btn:GetAttribute("ident")
    if not ident then return nil end
    local by = rt.byIdent[f]
    local e = by and by[ident]
    if e then return e end
    -- 戰鬥中片段新收的：照身分現場組一個（只拿來畫圖示，不寫存檔）
    e = Layout.FromIdent(ident, MacroInfo)
    if e and by then by[ident] = e end
    return e, fly, vis
end

------------------------------------------------------------
-- 登入就緒序：先用上次的方向與縮放排，之後 0.25 秒一次到穩定（最多 3 秒）
------------------------------------------------------------
local poll = ns.Metro.New(0.25, ns.ReportError)
local tries, lastSig, stable = 0, nil, 0

local function Signature()
    local parts = {}
    for f = 1, rt.nfly do
        local name = Root.Get("host" .. f) or "-"
        parts[#parts + 1] = name .. "@" .. tostring(name ~= "-" and Root.Get("bw-" .. name) or "")
    end
    return concat(parts, ";")
end

local function SaveLaid()
    local char = CharRecord()
    if not char then return end
    char.laid = char.laid or {}
    for f = 1, rt.nfly do
        local name = Root.Get("host" .. f)
        if name then
            local bw = Root.Get("bw-" .. name)
            char.laid[name] = { way = Root.Get("way-" .. name), scale = bw and bw / Shape.M.BASE or nil }
        end
    end
end

local function ReadyTick()
    if InCombatLockdown() then return end
    tries = tries + 1
    local _, real = Layout.All("ready")
    local sig = Signature()
    if sig == lastSig and real then stable = stable + 1 else stable = 0 end
    lastSig = sig
    if stable >= 1 or tries >= 12 then
        poll.Remove("ready")
        ns.ready = true
        SaveLaid()
        ns.Fire("Ready")
    end
end

ns.OnStart("layout", function()
    Layout.All("login")
    poll.Add("ready", 0.25, ReadyTick)
end)

------------------------------------------------------------
-- 片段回呼
------------------------------------------------------------
local function OnClickOutside()
    if InCombatLockdown() then return end
    local f = Root.Get("open")
    local set = f and Frames.Get(f)
    if not set then return end
    if set.menu:IsMouseOver() or set.grip:IsMouseOver() then return end
    local host = rt.host[f] and _G[rt.host[f]]
    if host and host:IsMouseOver() then return end
    Root.Sub("shut")
end

local outside = CreateFrame("Frame")
outside:SetScript("OnEvent", OnClickOutside)

-- ⚠ 片段回呼（CallMethod）跑在片段執行的中途：這裡**不能同步**再 Execute 進受限環境
--   （同一個 header 的工作環境還在用），也順便把我們的 Lua 移出暴雪的點擊派送 ⇒ 會動屬性的一律延一幀
local function Later(fn, a, b, c)
    C_Timer.After(0, function() xpcall(fn, ns.ReportError, a, b, c) end)
end
Layout.Later = Later

ns.OnStart("secure", function()
    Root.On("OnHome", function(f, name)
        rt.host[f] = name
        rt.why[f] = nil
        local fly = rt.fly[f]
        if fly then rt.hostOf[fly] = name end
    end)
    Root.On("OnUnhome", function(f, _, why)
        rt.host[f] = nil
        rt.why[f] = why
        local fly = rt.fly[f]
        if fly then rt.hostOf[fly] = nil end
    end)
    Root.On("OnOpen", function()
        -- 點選單外面就關閉（DESIGN §6.1，決策 D8）：只在脫戰、只在選單開著時聽
        if ns.profile and ns.profile.closeOutside and not InCombatLockdown() then
            outside:RegisterEvent("GLOBAL_MOUSE_DOWN")
        end
    end)
    Root.On("OnShut", function()
        outside:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    Root.On("OnChanged", function(f)
        if InCombatLockdown() then
            rt.dirty[f] = true
            return
        end
        -- 脫戰時片段路徑改了內容（拖放法術／物品／巨集）：下一幀讀回、重發佈這一個
        Later(function(ff)
            local fly = rt.fly[ff]
            local r = Layout.Harvest(ff)
            if r == "deleted" then Layout.All("deleted")
            elseif r == "changed" and rt.fly[ff] == fly then Layout.One(ff) end
        end, f)
    end)
    Root.On("OnRefused", function(_, why)
        ns.Warn(A.RejectText(why))
    end)
    Root.On("OnPicked", function(f, i)
        local fly = rt.fly[f]
        local e = Layout.EntryAt(f, i)
        local char = CharRecord()
        if fly and e and char then
            char.last = char.last or {}
            char.last[Model.FlyKey(fly)] = Model.Copy(e)
        end
    end)
    -- A3 的 Drop／Move 接手後（Layout.takeover）這四個讓開，避免同一次放下做兩次
    Root.On("OnDropRequest", function(f, where, i) if not Layout.takeover then Later(Layout.DropFromCursor, f, where, i) end end)
    Root.On("OnEntryPlace", function(f, i) if not Layout.takeover then Later(Layout.DropFromCursor, f, "center", i) end end)
    Root.On("OnTailClick", function(f)
        if not Layout.takeover and A.CursorKind() then Later(Layout.DropFromCursor, f, "tail", 0) end
    end)
    Root.On("OnDragRequest", function(f, i) if not Layout.takeover then Later(Layout.TakeOut, f, i) end end)
end)

------------------------------------------------------------
-- 脫戰的拖放（片段收不了的種類：坐騎、寵物、套裝、外觀；以及游標有東西時點一下）
-- A3 的 Drop／Move 會接手整個脫戰拖放體驗；這裡是讓 A2 就能完整使用的最小版
------------------------------------------------------------
function Layout.DropFromCursor(f, where, i)
    if InCombatLockdown() then return end
    local fly = rt.fly[f]
    if not fly then return end
    local e, why = A.FromCursor()
    if not e then
        if why ~= "empty" then ns.Warn(A.RejectText(why)) end
        return
    end
    local vis = rt.vis[f] or {}
    local orig = vis[i]
    local ok, err, old
    local opts = { base = A.BaseSpell }
    if where == "center" and orig then
        ok, err, old = Model.Replace(fly, orig, e, opts)
        if err == "self" then ClearCursor(); return end
    elseif where == "before" and orig then
        ok, err = Model.Add(fly, e, orig, opts)
    elseif where == "after" and orig then
        ok, err = Model.Add(fly, e, orig + 1, opts)
    else
        ok, err = Model.Add(fly, e, nil, opts)
    end
    if not ok then
        ns.Warn(A.RejectText(err))
        return
    end
    ClearCursor()
    if old then A.Pickup(old) end
    Layout.One(f)
end

function Layout.TakeOut(f, i)
    if InCombatLockdown() then return end
    local fly = rt.fly[f]
    local orig = fly and (rt.vis[f] or {})[i]
    if not orig or fly.auto then return end
    local p = ns.profile
    local removed, dissolve = Model.Remove(fly, orig, A.Have, HideLacking(p, fly))
    if not removed then return end
    A.Pickup(removed)
    if dissolve then
        Delete(fly)
        Layout.All("dissolved")
    else
        Layout.One(f)
    end
end

------------------------------------------------------------
-- 會影響佈置的遊戲事件（合併；戰鬥中由 Root.Guard 記 pending）
------------------------------------------------------------
local queued = false
local function Soon(reason)
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        Layout.All(reason)
    end)
end
Layout.Soon = Soon

-- 宿主的鍵有沒有變。⚠ 我們自己的優先覆蓋綁定（每次開合都重綁）也會觸發 UPDATE_BINDINGS，
-- 不能一收到就整套重排（會變成「開選單 → 重排 → 重綁 → 又收到」的迴圈，地雷 25／26）。
-- GetBindingKey 只看一般綁定、不看覆蓋綁定，所以拿它跟已發佈的比就分得出來
function Layout.KeysChanged()
    local changed = false
    Bars.Each(function(_, name)
        if not changed and Layout.KeyList(Bars.HostKeys(name)) ~= Root.Get("bkeys-" .. name) then changed = true end
    end)
    return changed
end

local function HasMacros()
    for _, fly in ipairs(ns.profile and ns.profile.flyouts or {}) do
        for _, e in ipairs(fly.entries) do
            if e.kind == "macro" then return true end
        end
        if fly.main.kind == "macro" then return true end
    end
    return false
end

local function Relevel()
    if InCombatLockdown() then return end
    PublishButtons()
    for f = 1, rt.nfly do if rt.host[f] then Root.Sub("place", f) end end
end

local bindQueued = false
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1)
    if ns.dormant or not ns.started then return end
    if event == "UPDATE_BINDINGS" then
        if bindQueued then return end
        bindQueued = true
        C_Timer.After(0.2, function()
            bindQueued = false
            if Layout.KeysChanged() then Layout.All("bindings") end
        end)
    elseif event == "UPDATE_MACROS" then
        if HasMacros() then Soon(event) end
    elseif event == "CVAR_UPDATE" then
        if arg1 == "enableMouseoverCast" or arg1 == "lockActionBars" then
            C_Timer.After(0, function()
                Root.Guard("globals", function() if ns.profile then PublishGlobals(ns.profile) end end)
            end)
        end
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        -- 拖技能時格線會把按鈕的層級打亂（地雷 39）：下一幀與 0.2 秒後各對一次（格線事件在拿起動作的
        -- 流程裡同步派送，當下不做事）
        if not InCombatLockdown() and rt.nfly > 0 then
            C_Timer.After(0, Relevel)
            C_Timer.After(0.2, Relevel)
        end
    else
        Soon(event)
    end
end)

-- 脫戰結算：戰鬥中的結果收尾（讀回內容、拿在手上的判定、失聯的重找），整套重排一次。
-- 走 Root 的 CombatEnded（排在片段狀態 reset 與 pending 結算之後）；pending 裡的整套佈置剛跑過就不重來
ns.RegisterCallback("CombatEnded", "Layout", function(flushed)
    if flushed and flushed.layout then return end
    if ns.profile and (#ns.profile.flyouts > 0 or next(rt.dirty)) then Layout.All("combat") end
end)

ns.OnStart("layout", function()
    for _, e in ipairs({ "UPDATE_BINDINGS", "UPDATE_MACROS", "CVAR_UPDATE",
        "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Exit", function() Soon("editmode") end, Layout)
    end
    ns.RegisterCallback("ProfileChanged", "Layout", function() Layout.All("profile") end)
end)
