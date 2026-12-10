------------------------------------------------------------
-- 圖示上顯示什麼：圖示、冷卻（含充能）、明暗、數量、射程、鍵位文字（對照表 §5）
--
-- 12.x 秘密值（技能 wow-121-migration）：當傳遞者不當讀取者。冷卻走 duration 物件
-- （SetCooldownFromDurationObject 吃秘密），起始／長度的舊路徑包 pcall、失敗就清掉；數量原樣交給 SetText
-- （包 pcall）；可用性與射程是秘密 → Actions 已經換成 nil（當可用／不知道）。
-- 12.2：SetDesaturated 不收秘密布林 —— 這裡只傳明文（A.Have 的結果）。
--
-- 成本（DESIGN §7）：
--   * 冷卻類高頻事件**只在有選單開著時註冊**，關了就取消；事件不直接畫，標記後下一幀合併畫一次
--     （按鍵的施法會同步派送事件，直接在 OnEvent 裡畫等於跑在暴雪的 secure 堆疊裡，入口 2）。
--     只有宿主疊圖（選單關著）時只聽疊圖用得到的那幾個（冷卻、充能、背包冷卻與數量；效能審查 M6）
--   * 射程 0.2 秒一次，掛在 ns.Metro 上、跟選單可見度綁在一起（沒開就沒有 ticker）
--   * 熱路徑（Update／Range）不配置 table、不做字串格式化；一顆圖示一次只解析一次「代表的法術／物品」
--     （巨集要查巨集表，效能審查 H1）
--   * 關著的選單不畫：掛上、內容變了只記「過期」，打開時（OnOpen 本來就整組重畫）才畫（效能審查 M4）
--
-- 戰鬥中不讀宿主：這裡只碰自己的框與動作的資料（Actions），選單上有什麼看 entry 的屬性（Layout.EntryAt）。
--
-- 公開函式
--   Display.Refresh(f)         重畫第 f 個的圖示與鍵位文字（內容或鍵變了）
--   Display.Update(f)          冷卻／明暗／數量（狀態變了）
--   Display.Range(f)           射程
--   Display.KeyText(key) → s   鍵的短名（遊戲的 GetBindingText 短版）
--   Display.PaintCooldown(cd, how, a, b, c)／Display.PaintCount(fs, text)   冷卻轉圈與數量字（宿主疊圖也用）
--   Display.SetWatch(key, on)  A3：選單關著也要聽冷卻類事件的理由（"host"＝有宿主在疊「上次用的」）；全部沒有才取消
--   Display.TEXT_SCALE         選單裡的字相對快捷列字型物件的字級比例（＝ICON／BASE＝30／45；決策 I-5）
--   Display.SyncFonts() → fonts   鍵位字與數量字用的兩個字型物件（{ hotkey, count }）：照快捷列的字型物件重抄、字級 × TEXT_SCALE；
--                              來源沒變就什麼都不做。建框、每次 Refresh（打開）、每次佈置完、設定頁示意都會叫
--
-- A3：
--   * 超出射程整顆染色（profile.rangeTint，預設關）：射程本來就在輪詢，染色只是多一個 SetVertexColor。
--     **不偷看快捷列按鈕的顏色**（同類做法會去讀列上按鈕的圖示顏色來模仿）：那要在戰鬥中讀暴雪按鈕的狀態，
--     正是 12.2 會拒絕、我們整支插件都避開的事（決策 A3-9）
--   * 「隱藏沒有的物品」執行期：背包變了（BAG_UPDATE_DELAYED，只在有 flyout 會受影響時註冊）重算可見清單，
--     有變的那幾個 Layout.One；戰鬥中改不了選單 → 灰掉留著，脫戰結算時整套重排（Layout 的 CombatEnded）
--
-- 1.4／1.5 對照的 bug 批（DECISIONS H 節）：
--   * 圖示每次 Paint 都重設（不只 Refresh）：會變身的法術顯示目前的覆蓋、巨集的圖隨條件變；開著時多聽
--     SPELL_UPDATE_ICON／MODIFIER_STATE_CHANGED／UPDATE_SHAPESHIFT_FORM（換目標本來就聽），疊圖時聽 SPELL_UPDATE_ICON（H-2）
--   * 開著的選單裡有「物品資料還沒到」的：請伺服器送、只在這段期間聽到貨事件，到齊就取消（H-4）
--   * 套裝被刪或改名（A.Gone）：灰掉；有套裝的彈出列才聽 EQUIPMENT_SETS_CHANGED（H-7）
------------------------------------------------------------
local _, ns = ...

local Display = {}
ns.Display = Display

local A, Root, Frames, Layout = ns.Actions, ns.Root, ns.Frames, ns.Layout
local P = ns.P
local pcall, type = pcall, type
local MAX = ns.Model.MAX

local USABLE   = { 1, 1, 1 }
local NO_MANA  = { 0.5, 0.5, 1 }
local UNUSABLE = { 0.4, 0.4, 0.4 }
local OUT_OF_RANGE = { 0.8, 0.1, 0.1 }
local RANGE_DOT = RANGE_INDICATOR or "●"

local open                   -- 開著的是第幾個（OnOpen／OnShut 維護）

------------------------------------------------------------
-- 鍵位字與數量字的字型（決策 I-5）
--
-- 選單座標裡圖示固定 30、整個選單 SetScale（大小 100%＝跟快捷列按鈕一樣大＝縮放 1.5，決策 A2-3）。
-- 字直接掛快捷列的字型物件（給 45 的按鈕用的字級）的話，會被同一個 1.5 放大：預設大小下是快捷列的 1.5 倍。
-- 所以自己建兩個字型物件，從快捷列那兩個抄（字型、旗標、陰影、顏色），字級 × 30／45：
--   選單 100% 時實際像素＝快捷列；選單調大調小時字跟圖示等比縮放（除的是固定比例，不是目前的縮放）。
-- 別的插件全域換了快捷列字型物件：下一次 SyncFonts（打開選單、佈置、外觀重套）就跟上——比對來源的
-- 字型／字級／旗標／陰影，有變才重抄。FontString 一建好就 SetFontObject（先有字型才 SetText）。
-- 冷卻倒數數字是 Cooldown 內建的，這裡不管（決策 I-5 末段：要實機確認）。
------------------------------------------------------------
Display.TEXT_SCALE = ns.Shape.M.ICON / ns.Shape.M.BASE
-- 字距角落的位移（快捷列按鈕單位，100% 時的像素）：換成選單座標要乘同一個比例，距離才不會變 1.5 倍
local HOTKEY_X, HOTKEY_Y, COUNT_X, COUNT_Y = 1, 2, 1, 2
-- 來源字型物件拿不到時的後備（暴雪 FontStyles：NumberFontNormalSmall 12、NumberFontNormal 14，都描邊）
local FONT_SRC = { hotkey = ns.Media.HOTKEY_FONT, count = ns.Media.COUNT_FONT }
local FONT_FALLBACK = { hotkey = 12, count = 14 }
local fonts, fontSig = {}, {}

local function Sig(src)
    if not (src and src.GetFont) then return nil end
    local path, size, flags = src:GetFont()
    if not (path and size) then return nil end
    local sx, sy = 0, 0
    if src.GetShadowOffset then sx, sy = src:GetShadowOffset() end
    local r, g, b, a = 0, 0, 0, 0
    if src.GetShadowColor then r, g, b, a = src:GetShadowColor() end
    local tr, tg, tb = 1, 1, 1
    if src.GetTextColor then tr, tg, tb = src:GetTextColor() end
    return table.concat({ tostring(path), size, tostring(flags), sx or 0, sy or 0, r or 0, g or 0, b or 0, a or 0,
        tr or 1, tg or 1, tb or 1 }, "|"), path, size, flags
end

function Display.SyncFonts()
    local k = Display.TEXT_SCALE
    for which, srcName in pairs(FONT_SRC) do
        local f = fonts[which]
        if not f then
            f = CreateFont("MiliUIFlyouts_" .. which .. "Font")
            fonts[which] = f
        end
        local src = _G[srcName]
        local sig, path, size, flags = Sig(src)
        if not sig then
            sig, path, size, flags = "fallback", ns.Media.Font(), FONT_FALLBACK[which], "OUTLINE"
            src = nil
        end
        if fontSig[which] ~= sig then
            fontSig[which] = sig
            if src and f.CopyFontObject then f:CopyFontObject(src) end   -- 陰影、顏色、對齊一起抄
            f:SetFont(path, size * k, flags or "")
        end
    end
    return fonts
end

------------------------------------------------------------
-- 建框上的東西（每顆 entry 一次）
------------------------------------------------------------
local function Build(e)
    local icon = P.NoSnap(e:CreateTexture(nil, "ARTWORK"))
    icon:SetAllPoints(e)
    e.mfIcon = icon

    local cd = CreateFrame("Cooldown", nil, e, "CooldownFrameTemplate")
    cd:SetAllPoints(e)
    cd:SetDrawBling(false)
    cd:SetDrawEdge(false)
    cd:SetSwipeColor(0, 0, 0, 0.64)
    e.mfCooldown = cd

    -- 充能回復：只畫邊緣那條線（跟暴雪快捷列一樣），不蓋住圖示
    local ch = CreateFrame("Cooldown", nil, e, "CooldownFrameTemplate")
    ch:SetAllPoints(e)
    ch:SetDrawSwipe(false)
    ch:SetDrawBling(false)
    ch:SetDrawEdge(true)
    ch:SetHideCountdownNumbers(true)
    e.mfCharge = ch

    -- 文字在美術層（冷卻轉圈之上）
    local art = Frames.Art(e)
    art:SetFrameLevel(e:GetFrameLevel() + 3)
    -- 鍵位文字與數量放在 OVERLAY 最上層（7）：原生外觀的框（6）與「取代」標記的白色薄膜（5）不會壓到字（審查 外觀 3）
    -- 字型＝快捷列同一套、字級 × TEXT_SCALE（決策 I-5）；位移是選單座標，跟著乘同一個比例
    local fo = Display.SyncFonts()
    local k = Display.TEXT_SCALE
    local hk = art:CreateFontString(nil, "OVERLAY")
    hk:SetFontObject(fo.hotkey)
    hk:SetDrawLayer("OVERLAY", 7)
    hk:SetPoint("TOPRIGHT", art, "TOPRIGHT", -HOTKEY_X * k, -HOTKEY_Y * k)
    hk:SetPoint("TOPLEFT", art, "TOPLEFT", HOTKEY_X * k, -HOTKEY_Y * k)
    hk:SetJustifyH("RIGHT")
    hk:SetWordWrap(false)
    if hk.SetMaxLines then hk:SetMaxLines(1) end
    e.mfHotkey = hk

    local count = art:CreateFontString(nil, "OVERLAY")
    count:SetFontObject(fo.count)
    count:SetDrawLayer("OVERLAY", 7)
    count:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -COUNT_X * k, COUNT_Y * k)
    count:SetJustifyH("RIGHT")
    e.mfCount = count
end

Display.BuildEntry = Build

------------------------------------------------------------
-- 鍵位文字
------------------------------------------------------------
function Display.KeyText(key)
    if not key then return "" end
    if GetBindingText then
        local ok, text = pcall(GetBindingText, key, true)
        if ok and type(text) == "string" then return text end
    end
    return key
end

function Display.Refresh(f)
    local set = Frames.Get(f)
    if not set then return end
    Display.SyncFonts()   -- 快捷列字型被換過就在打開時跟上（沒變只是比對一次）
    local n = Root.Get("count" .. f) or 0
    for i = 1, MAX do
        local e = set.entries[i]
        if i <= n then
            local entry = Layout.EntryAt(f, i)
            e.mfEntry = entry
            -- 圖示在 Paint 裡畫（狀態變了也要跟著換：變身、巨集條件）
            if not entry then e.mfIcon:SetTexture(ns.Media.QUESTION) end
            local key = Root.Get("ek" .. f .. "_" .. i)
            e.mfKey = key
            e.mfHotkey:SetText(Display.KeyText(key))
            e.mfHotkey:SetTextColor(0.75, 0.75, 0.75)
        else
            e.mfEntry = nil
        end
    end
    Display.Update(f)
end

-- 設定頁示意的一顆（Skin.Sample 的 entry）：圖示與鍵位文字的畫法同 Refresh，狀態是明文的假資料
function Display.SampleEntry(e, icon, key, state)
    Display.SyncFonts()
    e.mfIcon:SetTexture(icon)
    e.mfHotkey:SetText(Display.KeyText(key))
    e.mfHotkey:SetTextColor(0.75, 0.75, 0.75)
    e.mfCount:SetText("")
    e.mfCooldown:Clear()
    e.mfCharge:Clear()
    e.mfHave, e.mfUsable, e.mfNoMana, e.mfOOR = true, true, false, false
    Display.Tint(e)
    e.mfIcon:SetDesaturated(false)
    if ns.Skin then ns.Skin.Mark(e, state == "mark") end
    e:SetButtonState(state == "down" and "PUSHED" or "NORMAL")
end

------------------------------------------------------------
-- 狀態
------------------------------------------------------------
-- 冷卻轉圈與數量字（選單裡的圖示與宿主疊圖共用，HostOverlay 也叫這兩支）：
-- 冷卻可能是 duration 物件（秘密值安全）或明文時間；數量可能是秘密字串，交給 SetText、失敗就留白
local function SetCooldown(cd, how, a, b, c)
    if how == "duration" and a and cd.SetCooldownFromDurationObject then
        if pcall(cd.SetCooldownFromDurationObject, cd, a) then return end
    elseif how == "time" then
        if pcall(cd.SetCooldown, cd, a, b, c) then return end
    end
    cd:Clear()
end
Display.PaintCooldown = SetCooldown

function Display.PaintCount(fs, text)
    if text == nil or not pcall(fs.SetText, fs, text) then fs:SetText("") end
end

-- 物品資料（名稱、能不能堆疊、是不是消耗品）還沒快取：請伺服器送一次（同一個編號只請一次），回傳「還在等」
local requested = {}
local function Waiting(id)
    if not (id and C_Item and C_Item.IsItemDataCachedByID) then return false end
    local ok, cached = pcall(C_Item.IsItemDataCachedByID, id)
    if not ok or cached ~= false then return false end
    if not requested[id] and C_Item.RequestLoadItemDataByID then
        requested[id] = true
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return true
end

-- 回傳這顆的物品資料是不是還沒到（呼叫端決定要不要聽到貨事件）
local function Paint(e)
    local entry = e.mfEntry
    if not entry then return false end
    -- 這顆代表的法術／物品先解析一次，各個狀態查詢共用（false＝沒有，nil 才會叫 Actions 自己算）
    local sp, it = A.SpellOf(entry) or false, A.ItemOf(entry) or false
    e.mfIcon:SetTexture(A.Icon(entry, sp or nil))
    SetCooldown(e.mfCooldown, A.Cooldown(entry, sp, it))
    local ch = A.Charges(entry, sp)
    if ch then SetCooldown(e.mfCharge, "duration", ch) else e.mfCharge:Clear() end
    Display.PaintCount(e.mfCount, A.Count(entry, sp))
    local usable, noMana = A.Usable(entry, sp, it)
    local have = A.Have(entry)
    if A.Gone(entry) then have = false end      -- 套裝被刪或改名：跟用完的物品一樣灰掉（H-7）
    e.mfHave, e.mfUsable, e.mfNoMana = have, usable, noMana
    Display.Tint(e)
    e.mfIcon:SetDesaturated(have == false)
    return Waiting(it or nil)
end

-- 明暗：沒有／不可用 > 超出射程（開了整顆染色才有）> 缺能量 > 可用
function Display.Tint(e)
    local col = USABLE
    if e.mfHave == false or e.mfUsable == false then col = UNUSABLE
    elseif e.mfOOR and ns.profile and ns.profile.rangeTint then col = OUT_OF_RANGE
    elseif e.mfNoMana then col = NO_MANA end
    e.mfIcon:SetVertexColor(col[1], col[2], col[3])
end

local DataWatch     -- 下面定義（要用到事件框）

function Display.Update(f)
    local set = Frames.Get(f)
    if not set then return end
    local n = Root.Get("count" .. f) or 0
    local waiting = false
    for i = 1, n do
        if Paint(set.entries[i]) then waiting = true end
    end
    DataWatch(waiting and open == f)
end

function Display.Range(f)
    local set = Frames.Get(f)
    if not set then return end
    local n = Root.Get("count" .. f) or 0
    for i = 1, n do
        local e = set.entries[i]
        local entry = e.mfEntry
        if entry then
            local inRange = A.InRange(entry, "target", A.SpellOf(entry) or false, A.ItemOf(entry) or false)
            local hk = e.mfHotkey
            local oor = (inRange == false)
            if oor ~= (e.mfOOR or false) then
                e.mfOOR = oor
                Display.Tint(e)
            end
            if inRange == false then
                if not e.mfKey then hk:SetText(RANGE_DOT) end
                hk:SetTextColor(1, 0.1, 0.1)
            else
                if not e.mfKey then hk:SetText("") end
                hk:SetTextColor(0.75, 0.75, 0.75)
            end
        end
    end
end

------------------------------------------------------------
-- 只在選單開著時：事件、射程
------------------------------------------------------------
local HOT_EVENTS = {
    "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_USES",
    "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "ACTIONBAR_UPDATE_COOLDOWN", "PLAYER_TARGET_CHANGED",
    -- 圖示會變：法術變身（SPELL_UPDATE_ICON）、巨集條件（修飾鍵、形態；換目標上面已經有）（H-2）
    "SPELL_UPDATE_ICON", "MODIFIER_STATE_CHANGED", "UPDATE_SHAPESHIFT_FORM",
}
-- 只有宿主疊圖（選單關著）時：疊圖只畫冷卻、數量與圖示
local WATCH_EVENTS = { SPELL_UPDATE_COOLDOWN = true, SPELL_UPDATE_CHARGES = true, BAG_UPDATE_COOLDOWN = true, BAG_UPDATE_DELAYED = true,
    SPELL_UPDATE_ICON = true }
local DATA_EVENTS = { "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }

local stale = {}             -- [f] = true：關著的時候內容／鍵變了，打開時要整組重畫（OnOpen 本來就會）
local dirty, rangeDirty, scheduled = false, false, false
local poll = ns.Metro.New(0.2, ns.ReportError)
local watch = {}

local function Flush()
    scheduled = false
    if next(watch) and dirty and ns.HostOverlay then ns.HostOverlay.UpdateCooldowns() end
    if not open then dirty, rangeDirty = false, false; return end
    if dirty then dirty = false; Display.Update(open) end
    if rangeDirty then rangeDirty = false; Display.Range(open) end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    -- 換目標：射程要重算，巨集的圖也可能跟著目標條件變
    if event == "PLAYER_TARGET_CHANGED" then rangeDirty = true end
    dirty = true
    if not scheduled then
        scheduled = true
        C_Timer.After(0, Flush)
    end
end)

-- 要聽的那一組：選單開著＝全部；只有疊圖＝WATCH_EVENTS；都沒有＝不聽
local listening = "none"
local function Listen()
    local want = (open ~= nil and "all") or (next(watch) ~= nil and "watch") or "none"
    if want == listening then return end
    listening = want
    for _, e in ipairs(HOT_EVENTS) do
        local on = want == "all" or (want == "watch" and WATCH_EVENTS[e])
        if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
end

-- 物品資料到貨事件：只在開著的選單裡有還沒到的物品時聽（到齊、關掉就取消）
local dataOn = false
function DataWatch(on)
    on = on and true or false
    if on == dataOn then return end
    dataOn = on
    for _, e in ipairs(DATA_EVENTS) do
        if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
end

function Display.SetWatch(key, on)
    watch[key] = on and true or nil
    Listen()
end

local function RangeTick() if open then Display.Range(open) end end

local function OnOpen(f)
    open = f
    stale[f] = nil
    Display.Refresh(f)
    Display.Range(f)
    Listen()
    poll.Add("range", 0.2, RangeTick)
end

local function OnShut(f)
    if open ~= f then return end
    open = nil
    Listen()
    DataWatch(false)
    poll.Remove("range")
end

-- 開著的才畫，關著的記過期
local function Touch(f)
    if open == f then Display.Refresh(f) else stale[f] = true end
end

ns.RegisterCallback("FramesCreated", "Display", function(_, set)
    for i = 1, MAX do Build(set.entries[i]) end
end)

ns.OnStart("secure", function()
    Root.On("OnOpen", OnOpen)
    Root.On("OnShut", OnShut)
    -- 內容或鍵變了：開著的重畫、關著的記過期（片段回呼在戰鬥中也會來，這裡只畫自己的框；戰鬥中換頁掛上
    -- 不會把關著的選單整組白畫一遍）
    Root.On("OnChanged", Touch)
    Root.On("OnHome", Touch)
    -- 片段 place 把 entry 墊到 520 以上；冷卻是普通子框，跟著對齊（不然會掉到圖示底下看不到）
    Root.On("OnPlaced", function(f)
        local set = Frames.Get(f)
        if not set then return end
        local n = Root.Get("count" .. f) or 0
        for i = 1, math.min(n + 1, MAX) do
            local e = set.entries[i]
            local lv = e:GetFrameLevel()
            e.mfCooldown:SetFrameLevel(lv + 1)
            e.mfCharge:SetFrameLevel(lv + 2)
        end
    end)
end)

------------------------------------------------------------
-- 「隱藏沒有的物品」執行期（A3）
------------------------------------------------------------
local bagEv = CreateFrame("Frame")
local bagQueued = false

local function SameList(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

-- 自動 flyout 不在這裡算：它的內容整份由 Auto 依背包重算（同一個事件 Auto 也在聽），兩邊各排一次重排是白工
-- （效能審查 M7）
local function CheckLacking()
    bagQueued = false
    local p = ns.profile
    if not (p and p.hideLacking) then return end
    local rt = Layout.rt
    for f = 1, rt.nfly do
        local fly = rt.fly[f]
        if fly and not fly.auto then
            local vis = ns.Model.Visible(fly, A.Have, true)
            if not SameList(vis, rt.vis[f] or {}) then
                -- 戰鬥中 Root.Guard 記成 pending（脫戰結算）；灰掉留著的樣子 Paint 已經畫了
                Layout.One(f)
            end
        end
    end
end

bagEv:SetScript("OnEvent", function()
    if open then dirty = true end
    if not bagQueued then
        bagQueued = true
        C_Timer.After(0.2, CheckLacking)
    end
end)

-- 套裝被刪、改名、新建（H-7）：開著的重畫、關著的記過期、疊圖重畫圖示。只有彈出列裡有套裝時才聽
local setEv = CreateFrame("Frame")
setEv:SetScript("OnEvent", function()
    for g = 1, Layout.rt.nfly do if open ~= g then stale[g] = true end end
    dirty = true
    if not scheduled then
        scheduled = true
        C_Timer.After(0, Flush)
    end
end)

local function HasSets()
    local p = ns.profile
    for _, fly in ipairs(p and p.flyouts or {}) do
        for _, e in ipairs(fly.entries) do
            if e.kind == "equipmentset" then return true end
        end
    end
    return false
end

-- 有沒有 flyout 會因為背包變動而改變可見清單（有「隱藏沒有的」或自動，而且裡面有物品）
local function NeedsBag()
    local p = ns.profile
    if not (p and p.hideLacking) then return false end
    for _, fly in ipairs(p.flyouts) do
        if not fly.auto then
            for _, e in ipairs(fly.entries) do
                if e.kind == "item" then return true end
            end
        end
    end
    return false
end

-- 佈置完：開著的重畫、其餘記過期；單一 flyout（"one"）只碰它自己（效能審查 M4）
ns.RegisterCallback("Laid", "Display", function(reason, f)
    Display.SyncFonts()
    local rt = Layout.rt
    if reason == "one" and f then
        Touch(f)
    else
        for g = 1, rt.nfly do Touch(g) end
    end
    if NeedsBag() then bagEv:RegisterEvent("BAG_UPDATE_DELAYED") else bagEv:UnregisterEvent("BAG_UPDATE_DELAYED") end
    if HasSets() then setEv:RegisterEvent("EQUIPMENT_SETS_CHANGED") else setEv:UnregisterEvent("EQUIPMENT_SETS_CHANGED") end
end)
