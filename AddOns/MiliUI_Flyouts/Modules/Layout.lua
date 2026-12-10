------------------------------------------------------------
-- 佈置（Settle）：把存檔、Model／Keys／Bars 的結果發佈成 root 的屬性，再叫片段的子程序排到框上
--
-- 分工：幾何（place）、挑選鍵（keys）、綁定（bind）、掛卸（home／unhome）、換頁（page）在執行期只有
-- 片段那一份；這裡只負責「輸入」——每顆按鈕的尺寸／自動方向／鍵、每個 flyout 的內容與 main、全域旗標——
-- 然後 Root.Sub 叫子程序。戰鬥中片段改過的內容（加入、拖出、換位、解散）脫戰時由 Harvest 讀回存檔。
--
-- 時機（DESIGN §7：沒有常駐 ticker）——事件與就緒序在 Modules/Layout_Events.lua
--   登入：layout 階段先排一次（用上次記下的方向與縮放：chars[…].laid，地雷 22），之後 0.25 秒一次
--         看按鈕幾何有沒有變（只發佈按鈕，沒變不重排），穩定了就停、記下 laid
--   之後：Follow 的事件、設定檔切換、按鍵變動（合併）、滑鼠指向施法／鎖定快捷列的設定、編輯模式結束、
--         格線顯示／隱藏（只重算層級）、脫戰結算（戰鬥中真的有事發生才做）
--
-- 沒建任何 flyout 的玩家（決策 R1-3）：不包動作按鈕、不掛換頁驅動器 —— 第一次佈置出 ≥1 個 flyout 時才做。
--   新建只會發生在脫戰（「+」格、自動 flyout、斜線指令都是脫戰），Settle 本身也只在脫戰跑（戰鬥中走 Root.Guard），
--   所以「第一次需要」時一定來得及包。
--
-- 宿主框名（決策 R1-1）：每角色記在 chars[…].hosts[FlyKey][第幾個同身分的 flyout] = 按鈕名（不進設定檔：
--   設定檔可能被列配置不同的角色共用）。挑宿主時當「目前的宿主」用，同一個技能放兩顆時才不會跳顆。
--
-- 公開函式
--   Layout.All(reason) → bool          整套（戰鬥中記 pending 回 false）
--   Layout.One(f) → bool               單一 flyout（內容或形狀變了）；戰鬥中＝排一次整套（同一個 pending key，
--                                      不會蓋掉已經排著的整套，脫戰也一定先讀回戰鬥中的變動）
--   Layout.Edit(fly, fn, opts) → fn 的回傳   改存檔的單一入口：脫戰檢查 → fn(fly) → 照 opts 重排整套或只排這一個、
--                                      順手記帳（新建的宿主框名）與成功回饋（opts = { all, reason, host, feedback, at }）
--   Layout.IndexOf(fly) → f|nil        這個 flyout 表現在是第幾個（刪除會讓編號位移，存著表的呼叫端用它找回來）
--   Layout.Harvest(f, force) → "kept"|"changed"|"deleted"|nil   把框上的內容讀回存檔（脫戰；force＝登出時戰鬥中也讀）
--   Layout.FlyKey(fly) → string        Model.FlyKey 的快取版（main／slot 沒變就不重算，巨集內文雜湊很貴）
--   Layout.SaveChar(prune)             記下這個角色的宿主框名（chars[…].hosts）；prune＝順手清掉 last／laid 的孤兒
--   Layout.Shut()                      關掉開著的選單（脫戰）
--   （A2 的脫戰最小拖放 DropFromCursor／TakeOut 在 A4 拿掉：Drop／Move 全權接手，決策 A4-8）
--   Layout.EntryAt(f, i) → entry|nil   第 f 個 flyout 選單上第 i 格是什麼（給 Display；戰鬥中新收的現場組一個）
--   Layout.Delete(fly, why?, snap?)    從設定檔拿掉；why（"discard"|"dissolved"）＝進「最近移除」（snap＝要存的樣子，預設 fly 本身）
--   Layout.IdentOf(e) → string         片段用的身分（spell:1、item:2、macro:<編號>、mount:3…）
--   Layout.rt                          執行期狀態（host、vis、byIdent、hostSlot、lostKeys、pageSlot…）
--   ★純函式在 Modules/Layout_Rules.lua（LeadOf、LeadFromEntry、MenuLevel、Merge、KeyList、FromIdent、TightSides）
------------------------------------------------------------
local _, ns = ...

local Layout = ns.Layout      -- Layout_Rules.lua 建的（純函式在那邊）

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
    slotSig = {},    -- [動作格] = 便宜的身分（GetActionInfo 種類＋編號／巨集名）：Follow 判斷「格子真的換了沒」
    combatDirty = false,   -- 戰鬥中有沒有發生需要脫戰整套結算的事（沒有就不結算，效能審查 M3）
    nfly = 0,
}
Layout.rt = rt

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
        -- e.id 是基礎法術（身分與施放；決策 H-2）。別名＝目前的覆蓋：戰鬥中拖進來的是覆蓋那個編號時，片段照樣認得是同一顆。
        -- 增益／傷害／蓄力照目前的覆蓋問（滑鼠指向施法施放的是它）
        local cur = A.Current(e.id) or e.id
        if cur ~= e.id then scratch.alias = "spell:" .. cur end
        scratch.help = Bool(C_Spell and C_Spell.IsSpellHelpful, cur)
        scratch.harm = Bool(C_Spell and C_Spell.IsSpellHarmful, cur)
        if Bool(C_Spell and C_Spell.IsPressHoldReleaseSpell, cur) then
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
        if btn:GetAttribute(a) ~= v then
            btn:SetAttribute(a, v)
            Root.writes = Root.writes + 1
        end
    end
end

------------------------------------------------------------
-- 全域與按鈕
------------------------------------------------------------
-- 這個角色的記錄（chars[角色鍵]）；HostOverlay／Layout_Events 也用這一支
local function CharRecord()
    local mgr = ns.Profiles.mgr
    return mgr and mgr:Char()
end
Layout.CharRecord = CharRecord

-- FlyKey 快取：巨集 main 的 FlyKey 要逐 byte 算內文雜湊，施放一次就要查一次（效能審查 L1）。
-- 用弱表掛在 flyout 表上（不寫進存檔的表），main 表、編號、內文、格號都沒變才用舊的
local fkCache = setmetatable({}, { __mode = "k" })
function Layout.FlyKey(fly)
    local m = fly.main
    local c = fkCache[fly]
    if c and c.main == m and c.id == (m and m.id) and c.text == (m and m.text) and c.slot == fly.slot then return c.key end
    local key = Model.FlyKey(fly)
    fkCache[fly] = { main = m, id = m and m.id, text = m and m.text, slot = fly.slot, key = key }
    return key
end

local function PublishGlobals(p)
    Root.Set("size", p.size)
    Root.Set("twice", p.twice or nil)
    -- 自動收起：秒 → 心跳拍數（0＝關掉：不發佈，片段連登記都不做）。開關與秒數合起來算（決策 I-2）
    local ac = ns.DB.AutoCloseSecs(p)
    Root.Set("acticks", ac > 0 and ac * Snippets.BEATS_PER_SEC or nil)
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

-- 對暴雪動作按鈕的包裝：第一次有 flyout 時才包（決策 R1-3）。Settle 只在脫戰跑，所以來得及。
-- 全部刪光之後到下次重載前仍包著（拆要 UnwrapScript，殼在零 flyout 時只多一次屬性讀取就交還，不值得拆）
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
function Layout.Wrapped() return wrapped end      -- 測試用

-- 宿主的鍵：每顆按鈕記下兩個綁定指令的原始回傳（前三個），UPDATE_BINDINGS 時逐一比原始值，不建表不組字串（效能審查 M1）
local keyRec = {}       -- [按鈕名] = { cmd, click, [1..6] = 上次的原始值 }
local function RawKeys(rec)
    if not GetBindingKey then return end
    local a1, a2, a3 = GetBindingKey(rec.cmd)
    local b1, b2, b3 = GetBindingKey(rec.click)
    return a1, a2, a3, b1, b2, b3
end

-- 哪幾邊緊貼著別顆看得到的按鈕（Layout.TightSides，Layout_Rules.lua）：按鈕的位置／大小／顯示變了才重算
local geo, tight = {}, {}
local geoDirty = true

local function Geo(name, x, y, w, h, shown)
    local g = geo[name]
    if not shown or not x then
        if g then geo[name] = nil; geoDirty = true end
        return
    end
    if not g then g = {}; geo[name] = g; geoDirty = true end
    if g[1] ~= x or g[2] ~= y or g[3] ~= w or g[4] ~= h then
        g[1], g[2], g[3], g[4] = x, y, w, h
        geoDirty = true
    end
end

-- 回傳這次的幾何是不是全部都是實測（就緒判斷用）
-- 宿主的寬高（自己單位）、strata、level 也在這裡發佈成屬性：片段戰鬥中不讀宿主 handle（審查 secure M6）
-- 宿主的鍵：兩個綁定指令各查一次（RawKeys），原始值記下來給 KeysChanged 比、正規化後發佈（同一批不查兩遍，審查 2-2）
local function PublishButtons()
    local vert = BarVertical()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local char = CharRecord()
    local laid = char and char.laid
    local real = true
    local levels = {}
    local Plain, PlainNum = Secret.PlainText, Secret.PlainNumber
    Bars.Each(function(b, name, bar, idx)
        Root.Ref("b-" .. name, b)
        Root.Set("paged-" .. name, bar.paged or nil)
        local rec = keyRec[name]
        if not rec then
            rec = { cmd = bar.command .. idx, click = "CLICK " .. name .. ":LeftButton" }
            keyRec[name] = rec
        end
        rec[1], rec[2], rec[3], rec[4], rec[5], rec[6] = RawKeys(rec)
        Root.Set("bkeys-" .. name, Layout.KeyList(Bars.KeysOf(rec[1], rec[2], rec[3], rec[4], rec[5], rec[6])))
        if not bar.paged then Root.Set("slot-" .. name, Bars.Slot(b)) end
        local x, y, w, h = Bars.Center(b)
        Geo(name, x, y, w, h, b:IsVisible())
        local lr = type(laid) == "table" and type(laid[name]) == "table" and laid[name] or nil
        if x and w and w > 0 then
            Root.Set("bw-" .. name, w)
            Root.Set("bh-" .. name, h)
            Root.Set("way-" .. name, Shape.Id(Shape.Auto(vert[bar.prefix], x, y, sw, sh)))
        elseif lr then
            real = false
            local sc = type(lr.scale) == "number" and lr.scale or nil
            Root.Set("bw-" .. name, sc and sc * Shape.M.BASE or nil)
            Root.Set("bh-" .. name, sc and sc * Shape.M.BASE or nil)
            Root.Set("way-" .. name, type(lr.way) == "string" and lr.way or nil)
        end
        local gw, gh = PlainNum(b:GetWidth()), PlainNum(b:GetHeight())
        if gw and gw > 0 then Root.Set("gw-" .. name, gw) end
        if gh and gh > 0 then Root.Set("gh-" .. name, gh) end
        Root.Set("bs-" .. name, Plain(b:GetFrameStrata()))
        local lv = PlainNum(b:GetFrameLevel())
        if lv then levels[#levels + 1] = lv end
        Root.Set("bl-" .. name, lv)
        local tc = b.TextOverlayContainer
        lv = tc and tc.GetFrameLevel and PlainNum(tc:GetFrameLevel())
        if lv then levels[#levels + 1] = lv end
    end)
    Root.Set("mlevel", Layout.MenuLevel(levels))
    if geoDirty then
        geoDirty = false
        tight = Layout.TightSides(geo)
    end
    Bars.Each(function(_, name) Root.Set("gt-" .. name, tight[name]) end)
    return real
end
Layout.PublishButtons = PublishButtons
Layout.PublishGlobals = PublishGlobals

-- 宿主的鍵有沒有變。⚠ 我們自己的優先覆蓋綁定（每次開合都重綁）也會觸發 UPDATE_BINDINGS，
-- 不能一收到就整套重排（會變成「開選單 → 重排 → 重綁 → 又收到」的迴圈，地雷 25／26）。
-- GetBindingKey 只看一般綁定、不看覆蓋綁定，所以拿它跟上次發佈時的原始值比就分得出來
function Layout.KeysChanged()
    for _, rec in pairs(keyRec) do
        local a1, a2, a3, b1, b2, b3 = RawKeys(rec)
        if a1 ~= rec[1] or a2 ~= rec[2] or a3 ~= rec[3] or b1 ~= rec[4] or b2 ~= rec[5] or b3 ~= rec[6] then
            return true
        end
    end
    return false
end

------------------------------------------------------------
-- flyout
------------------------------------------------------------
local function HideLacking(p, fly)
    return p.hideLacking or fly.auto ~= nil
end

local publishedPages = {}

-- 上次用的那顆（chars.last）在不在選單裡：在的話換算成片段的身分，「連按兩次」重載後照樣用得到、
-- 編號被刪除位移後也不會指到別的 flyout 的那顆（審查 邏輯 低-3）
local function LastIdent(fly, vis)
    local char = CharRecord()
    local last = char and type(char.last) == "table" and char.last[Layout.FlyKey(fly)]
    if type(last) ~= "table" or not Model.Valid(last) then return nil end
    for i = 1, #vis do
        local e = fly.entries[vis[i]]
        if e and A.Same(e, last) then return Layout.IdentOf(e) end
    end
end

-- 法術的身分校正（決策 H-2）：舊存檔、或載入當下法術資料還沒到而沒換成的，在拿得到資料的這一次換回基礎法術。
-- 冪等（已經是基礎的不動；拿不到資料時 BaseSpell 回原值＝不動）。main 換了 FlyKey 就換了：這個角色的「上次用的」
-- 與宿主框名跟著搬過去（別的角色的舊鍵登入就緒時被當孤兒清掉，損失只是一次「上次用的」）
local function Canon(fly)
    if fly.auto then return end
    local oldKey = Layout.FlyKey(fly)
    if not Model.Canon(fly, A.BaseSpell) then return end
    local newKey = Layout.FlyKey(fly)
    local char = CharRecord()
    if not char or newKey == oldKey then return end
    for _, field in ipairs({ "last", "hosts" }) do
        local t = type(char[field]) == "table" and char[field]
        if t and t[oldKey] ~= nil and t[newKey] == nil then t[newKey], t[oldKey] = t[oldKey], nil end
    end
end

local function PublishFly(f, fly, p)
    local set = Frames.Ensure(f)
    if not set then return end
    Canon(fly)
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
    -- 戰鬥中最多能看得到幾顆：藏著的（隱藏沒有的物品）脫戰會放回原位，也佔存檔的位子（審查 邏輯 中-3）
    Root.Set("cap" .. f, Model.MAX - (#fly.entries - #vis))
    Root.Set("lastid" .. f, LastIdent(fly, vis))
    Root.Set("shape" .. f, Shape.Valid(fly.shape) and Shape.Id(fly.shape) or nil)
    Root.Set("auto" .. f, fly.auto and true or nil)
    Root.Set("slot" .. f, fly.slot)
    -- 主列的法術 main：那一格現在放的確實是它（基礎法術相同）才讓換頁時「兩邊都是法術就認」（決策 H-2）
    local held = fly.slot and fly.main.kind == "spell" and A.FromAction(fly.slot)
    Root.Set("anyspell" .. f, (held and held.kind == "spell" and A.Same(held, fly.main)) or nil)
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
    Root.Set("cap" .. f, nil)
    Root.Set("lead" .. f, nil)
    Root.Set("leads" .. f, nil)
    Root.Set("anyspell" .. f, nil)
    Root.Set("slot" .. f, nil)
    Root.Set("shape" .. f, nil)
    Root.Set("auto" .. f, nil)
    Root.Set("gone" .. f, nil)
    Root.Set("lastid" .. f, nil)
    local set = Frames.Get(f)
    for i = 1, Model.MAX do WriteEntry(set.entries[i], nil) end
    rt.fly[f], rt.vis[f], rt.why[f] = nil, nil, nil
end

-- 宿主決定好之後：main 的動作格身分（片段比對用）。
-- main 是法術時另外發佈 leads<f>：基礎法術與目前的覆蓋（動作格回報的是哪一個要看當下有沒有變身；決策 H-2）
local function PublishLead(f, fly, name)
    local lead
    local b = name and _G[name]
    local slot = b and Bars.Slot(b)
    if slot and GetActionInfo then
        local kind, id, sub = GetActionInfo(slot)
        lead = Layout.LeadOf(Secret.PlainText(kind), Secret.PlainNumber(id) or Secret.PlainText(id), Secret.PlainText(sub))
    end
    Root.Set("lead" .. f, lead or Layout.LeadFromEntry(fly.main))
    local leads
    if fly.main.kind == "spell" then
        local base = A.BaseSpell(fly.main.id) or fly.main.id
        leads = Layout.SpellLeads(base, A.Current(base))
    end
    Root.Set("leads" .. f, leads)
end

-- why（"discard"＝按鈕上的技能被丟掉、"dissolved"＝剩一顆解散）：進「最近移除」（決策 R2-1）；snap＝要存的樣子
-- （脫戰拖到剩一顆時，存拿掉那一顆之前的）。沒給 why 的（自訂組合被刪了）不進
local function Delete(fly, why, snap)
    local list = ns.profile and ns.profile.flyouts
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fly then table.remove(list, i) end
    end
    if why and ns.Trash then ns.Trash.Push(snap or fly, why) end
end
Layout.Delete = Delete

function Layout.IndexOf(fly)
    for f = 1, rt.nfly do
        if rt.fly[f] == fly then return f end
    end
end

------------------------------------------------------------
-- Harvest：戰鬥中（或脫戰的片段路徑）改過的內容讀回存檔
------------------------------------------------------------
local function MacroInfo(index)
    if not (index and GetMacroInfo) then return end
    local name, _, body = GetMacroInfo(index)
    return Secret.PlainText(name), Secret.PlainText(body)
end

-- force：登出時（可能還在戰鬥中）也讀 —— 讀自己框上的屬性戰鬥中是允許的，這裡只改 Lua 表、不寫框（決策 R1-7）
function Layout.Harvest(f, force)
    if InCombatLockdown() and not force then rt.dirty[f] = true; return nil end
    rt.dirty[f] = nil
    local fly = rt.fly[f]
    if not fly then return nil end
    if Root.Get("gone" .. f) then
        Delete(fly, "dissolved")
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
    local before = ns.Trash and ns.Trash.Copy(fly)
    fly.entries = Layout.Merge(fly.entries, rt.vis[f], newVis)
    if not Model.Normalize(fly) then
        Delete(fly, "dissolved", before)
        return "deleted"
    end
    return "changed"
end

------------------------------------------------------------
-- 整套／單一
------------------------------------------------------------
-- 每個 flyout 的宿主。丟掉的（Follow 判定 discard）從存檔刪除；結果以 flyout 表為鍵，刪除造成的編號位移不影響
-- 「上次掛在哪顆」：這個角色記下的宿主框名（chars.hosts，同 FlyKey 的照出現順序）
local function Remembered(p)
    local char = CharRecord()
    local mem = char and type(char.hosts) == "table" and char.hosts
    local out, occ = {}, {}
    for _, fly in ipairs(p.flyouts) do
        local key = Layout.FlyKey(fly)
        occ[key] = (occ[key] or 0) + 1
        local list = mem and type(mem[key]) == "table" and mem[key]
        local name = list and list[occ[key]]
        if type(name) == "string" and Bars.Info(name) then out[fly] = name end
    end
    return out
end

-- 掃一次列上有什麼：先讓「列上有、設定檔沒有」的接上（自動彈出列的巨集補記錄、剛丟掉又放回來的接回），再逐一挑宿主
local function Resolve(p)
    local scan = ns.Follow.Scan()
    if ns.Auto and ns.Auto.Adopt then ns.Auto.Adopt(p, scan) end
    if ns.Trash then ns.Trash.AutoReturn(p, scan) end
    local taken, out = {}, {}
    local keep = {}
    local mem = Remembered(p)
    for _, fly in ipairs(p.flyouts) do
        local name, why, cand, moved = ns.Follow.Resolve(fly, scan, taken, mem[fly])
        if why == "discard" then
            if ns.Trash then ns.Trash.Push(fly, "discard") end
        else
            keep[#keep + 1] = fly
            if name then
                taken[name] = fly
                -- 搬到主快捷列＝認那一頁的那一格；搬離＝不分頁（對照表 §2.5）。
                -- 只在「真的搬了」（這個角色知道它原本在哪、或剛從手上放下）時改：設定檔可能被列配置不同的角色共用，
                -- 被動找到別處不改共用存檔的格號（審查 邏輯 低-5）
                if cand and moved then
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

-- 便宜的動作格身分（Follow 判斷「宿主那格真的換了沒」用）：種類＋編號；巨集用格子上的名稱
-- （滑鼠指向巨集每換一個單位就發 ACTIONBAR_SLOT_CHANGED，編號會跟著變、名稱不會，地雷 49）
function Layout.SlotSig(slot)
    if not (slot and GetActionInfo) then return nil end
    local kind, id = GetActionInfo(slot)
    kind = Secret.PlainText(kind)
    if not kind then return "" end
    if kind == "macro" then
        local fn = (C_ActionBar and C_ActionBar.GetActionText) or GetActionText
        local text = fn and Secret.PlainText((Secret.SafeCall(fn, slot)))
        return "macro:" .. tostring(text)
    end
    return kind .. ":" .. tostring(Secret.PlainNumber(id) or Secret.PlainText(id))
end

-- 整套佈置（Settle）分四段，per-flyout 的兩段逐筆 xpcall（審查 2-1）：一筆資料或一次 API 例外只讓那一個
-- flyout 掛不上（rt.why[f] = "error"、記進診斷），其餘照常；最後的換頁、綁定、存角色記錄、Laid 廣播一定會跑
local function Guarded(f, step, fn, ...)
    local ok, err = xpcall(fn, function(e) ns.ReportError(e); return e end, ...)
    if not ok then
        rt.why[f] = "error"
        if ns.Diag then ns.Diag.Note("settle", step .. " #" .. f .. ": " .. tostring(err)) end
    end
    return ok
end

-- 1. 讀回：片段改過、還沒讀回的內容；戰鬥中片段改過的主列格號（拿起、放到主快捷列）是權威值（審查 邏輯 低-4）
local function Reap()
    for f in pairs(rt.dirty) do Layout.Harvest(f) end
    for f, fly in pairs(rt.fly) do
        local s = Root.Get("slot" .. f)
        if s ~= fly.slot and Frames.Get(f) then fly.slot = s end
    end
end

-- 2. 發佈：全域、按鈕、每個 flyout 的內容（回傳 flyDirty[f]：這個 flyout 的輸入有沒有變）
local function PublishAll(p)
    local w0 = Root.writes
    PublishGlobals(p)
    local real = PublishButtons()
    local globalDirty = Root.writes ~= w0
    local res = Resolve(p)
    wipe(rt.fly)
    wipe(rt.hostSlot)
    wipe(rt.pageSlot)
    wipe(rt.lostKeys)
    wipe(rt.slotSig)
    local old = publishedPages
    publishedPages = {}
    local flyDirty = {}
    for f, fly in ipairs(p.flyouts) do
        rt.fly[f] = fly
        rt.why[f] = nil
        local w1 = Root.writes
        Guarded(f, "publish", PublishFly, f, fly, p)
        flyDirty[f] = Root.writes ~= w1
    end
    for slot in pairs(old) do
        if not publishedPages[slot] then Root.Set("page-" .. slot, nil) end
    end
    return res, flyDirty, globalDirty, real
end

-- 3. 掛卸：每個 flyout 照 Resolve 的結果掛上或卸下
local function HomeOne(f, fly, r, dirty)
    local name = r and r.name
    rt.why[f] = r and r.why
    local w2 = Root.writes
    PublishLead(f, fly, name)
    if name then
        -- 宿主沒換、這個 flyout 與全域的輸入都沒變：不必重掛（keys／place／OnHome 的扇出全省，效能審查 M4）
        if dirty or Root.writes ~= w2 or Root.Get("host" .. f) ~= name then
            Root.Sub("home", f, name)
        end
        rt.hostOf[fly] = name
        local b = _G[name]
        local slot = b and Bars.Slot(b)
        if slot then
            rt.hostSlot[slot] = f
            rt.slotSig[slot] = Layout.SlotSig(slot)
        end
    else
        if Root.Get("host" .. f) then Root.Sub("unhome", f, rt.why[f] or "lost") end
        Root.Sub("keys", f)
        if rt.why[f] == "lost" then
            local k = ns.Follow.KeyOf(fly.main)
            if k then rt.lostKeys[k] = true end
        end
    end
end

-- 4. 收尾：清掉多出來的編號、換頁、綁定、角色記錄、廣播
local function Finish(n, top, reason)
    for f = n + 1, top do ClearFly(f) end
    for slot in pairs(rt.pageSlot) do rt.slotSig[slot] = Layout.SlotSig(slot) end
    if ns.Pager and ns.Pager.frame then ns.Pager.Refresh() end
    Root.Sub("bind")
    Layout.SaveChar()
    ns.Fire("Laid", reason)
end

local function Settle(reason)
    local p = ns.profile
    if not p or not Root.frame then return end
    rt.combatDirty = false
    Reap()
    local res, flyDirty, globalDirty, real = PublishAll(p)
    local n = #p.flyouts
    -- 第一次有 flyout 才包動作按鈕、掛換頁驅動器（決策 R1-3）：接回／補記錄可能在 Resolve 裡才多出第一個
    if n > 0 then
        WrapButtons()
        if ns.Pager and not ns.Pager.frame then ns.Pager.Init() end
    end
    local top = max(n, rt.nfly)
    rt.nfly = n
    Root.Set("nfly", n)
    for f = 1, n do
        local fly = p.flyouts[f]
        if rt.why[f] ~= "error" then
            Guarded(f, "home", HomeOne, f, fly, res[fly], globalDirty or flyDirty[f])
        elseif Root.Get("host" .. f) then
            Root.Sub("unhome", f, "error")
        end
    end
    Finish(n, top, reason)
    return real
end

-- ⚠ 整套與單一共用 pending key "layout"：戰鬥中排著的永遠是**整套**（單一在戰鬥中也排整套），
--   所以脫戰 Flush 跑過 "layout" 就代表戰鬥中的變動已經讀回、拿在手上的已經判定（審查 secure M2／邏輯 高-1）
function Layout.All(reason)
    local real
    local ok = Root.Guard("layout", function() real = Settle(reason) end)
    return ok, real
end

function Layout.One(f)
    if InCombatLockdown() then return Layout.All("one") end
    -- 單一 flyout 的內容或形狀變了：flyout 數量沒變時只重發佈它自己，其餘不動
    return Root.Guard("layout", function()
        local p = ns.profile
        local fly = p and p.flyouts[f]
        if not fly or rt.fly[f] ~= fly or #p.flyouts ~= rt.nfly or next(rt.dirty) then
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

------------------------------------------------------------
-- 改存檔的單一入口（審查 2-3）：各模組改了 flyout 的內容、形狀、鍵，都經這裡叫重排——漏叫一次就是「改了沒反應」
--   fn(fly) 在脫戰時跑（戰鬥中紅字、不跑、回 false）；之後
--     opts.all 或 flyout 數量變了（新建、解散）→ 整套；否則只排這一個（它已不在設定檔裡也排整套）
--     opts.host：新建時玩家放的那一顆（同一個技能放兩顆時不能讓 Follow 挑列順序第一顆，審查 邏輯 高-2）
--     opts.feedback（"new"|"add"）＋opts.at（第幾顆）：成功回饋（決策 R2-2）
------------------------------------------------------------
function Layout.Edit(fly, fn, opts)
    opts = opts or {}
    local p = ns.profile
    if not p then return false end
    if InCombatLockdown() then
        ns.Warn(ns.L["Can't change settings during combat"])
        return false
    end
    local before = #p.flyouts
    local r1, r2, r3 = fn(fly)
    if r1 == false then return r1, r2, r3 end
    if opts.host and fly then rt.hostOf[fly] = opts.host end
    local f = fly and Layout.IndexOf(fly)
    if opts.all or not f or #p.flyouts ~= before then Layout.All(opts.reason or "edit") else Layout.One(f) end
    if opts.feedback and ns.Feedback and fly then ns.Feedback.Done(fly, opts.feedback, opts.at) end
    return r1, r2, r3
end

-- 這個角色的宿主框名（chars.hosts）：重建成「目前設定檔的 flyout」那一份（刪掉的、換了 main 的不留）；
-- 沒掛著的（睡著、失聯）保留舊記錄。prune（登入就緒、登出時各一次）：last／laid 只留還用得到的（效能審查 L7）——
-- last 看所有設定檔（切回別的設定檔時上次用的還在），laid 看這次記下的宿主
function Layout.SaveChar(prune)
    local p, char = ns.profile, CharRecord()
    if not (p and char) then return end
    local old = type(char.hosts) == "table" and char.hosts or {}
    local hosts, occ = {}, {}
    for _, fly in ipairs(p.flyouts) do
        local key = Layout.FlyKey(fly)
        occ[key] = (occ[key] or 0) + 1
        local k = occ[key]
        local name = rt.hostOf[fly] or (type(old[key]) == "table" and old[key][k]) or nil
        if type(name) == "string" then
            hosts[key] = hosts[key] or {}
            hosts[key][k] = name
        end
    end
    char.hosts = hosts
    if not prune then return end
    if type(char.last) == "table" then
        local keep = {}
        for _, prof in pairs(ns.db and ns.db.profiles or {}) do
            for _, fly in ipairs(type(prof) == "table" and type(prof.flyouts) == "table" and prof.flyouts or {}) do
                if type(fly) == "table" and fly.main then keep[Layout.FlyKey(fly)] = true end
            end
        end
        for key in pairs(char.last) do if not keep[key] then char.last[key] = nil end end
    end
    if type(char.laid) == "table" then
        local used = {}
        for _, list in pairs(hosts) do for _, name in pairs(list) do used[name] = true end end
        for f = 1, rt.nfly do
            local name = Root.Get("host" .. f)
            if name then used[name] = true end
        end
        for name in pairs(char.laid) do if not used[name] then char.laid[name] = nil end end
    end
end

-- 只有選單大小變了：發佈 size、重排掛著的（不必整套 Settle；大小滑桿每動一格都會走到，審查 2-2）
function Layout.Resize()
    local p = ns.profile
    if InCombatLockdown() or not (p and Root.frame) then return false end
    Root.Set("size", p.size)
    for f = 1, rt.nfly do
        if Root.Get("host" .. f) then Root.Sub("place", f) end
    end
    ns.Fire("Laid", "size")
    return true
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

