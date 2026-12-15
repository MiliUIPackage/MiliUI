------------------------------------------------------------
-- 自動 flyout（對照表 §6、決策 D11）：內容由插件填（背包裡的消耗品、法師的傳送門／傳送、自訂組合），玩家不能增刪換位
--
-- 宿主是一支**通用巨集**：flyout 一定要掛在「快捷列上的一個動作」上（要能被拖、被放、被認），
-- 自動 flyout 沒有天然的宿主技能。巨集內文只有一行識別註解（AutoRules.Body，例「#mfly:food」），
-- 靠它認回巨集：玩家改了巨集名稱、在後面加了東西都認得（UPDATE_MACROS 時把 fly.main 對回去）。
--
-- 重整（Auto.Refresh）：背包、升級、法術變動（只有法師種類時）、物品資料到貨（只有欠帳時才註冊）、脫戰結算；
--   **沒有任何自動 flyout 時一個事件都不註冊**。內容有變才 Layout.One；戰鬥中算出新內容 → Root.Guard 記待辦脫戰結算。
--   一樣都沒有：宿主疊灰掉的種類圖示（HostOverlay.SetEmpty），提示寫「背包裡沒有」。
--   物品資料欠帳（GetItemInfo 第一次常是 nil）：記下編號、聽到貨事件，0.3 秒內到的合併成一次重整，清空就取消註冊。
-- 巨集（只在脫戰）：只用 C API，**巨集視窗的方法一個都不叫**（.claude/notes/wow-macroframe-select-taint.md）；
--   先建通用巨集，滿了改建角色專用；兩邊都滿了就明講
-- 公開函式
--   Auto.Available(code) → bool
--   Auto.Name(code) → 顯示名；Auto.Icon(code) → 圖示（巨集用的圖示名，或 fileID）；Auto.Texture(code) → SetTexture 可用的
--   Auto.EmptyText(code) → 提示「背包裡沒有」那一句
--   Auto.Pickup(code) → bool         建好巨集與 flyout 記錄、把巨集拿到游標上（設定頁的圖示、/mfly food）
--   Auto.FromSlash(word) → code|nil  英文代號或各語系的種類名
--   Auto.Mixes() → db.mixes.list；Auto.CreateMix(parts) → code|nil, err("max"|"empty"|"exists")
--   Auto.DeleteMix(code) → bool；Auto.SetLook(code, name, icon) → bool（改名換圖：巨集一起改）
--   Auto.PartName(part) → 成分的顯示名；Auto.PARTS() → 自訂組合可勾的成分
--   Auto.Refresh(reason, noLayout)；Auto.Content(code) → { entry… }；Auto.MacroOf(code) → index, name, icon, body
--   Auto.Adopt(scan) → bool          列上（看得到的按鈕）有 #mfly:代號 的巨集、這個角色卻沒在用這一種（別的角色建的帳號巨集
--                                    被拖上列、巨集清單晚到）：接上這個角色自己的那一份（沒有就建一份），不建巨集、不動游標
--                                    （審查 1-6、G-1；決策 J-5）。Layout.Resolve 之前叫
--   Auto.UsedBy(code) → fly|nil      這個角色在用的這一種
--   Auto.MacroSlots(code) → { slot… }  這個專精放著 #mfly:代號 巨集的動作格（含藏起來的列、別頁）
--   Auto.TakeOffBars(slots) → n      把那幾格拿下來（脫戰、游標空著；刪掉自動彈出列時用，決策 M-5）
--
-- 自動彈出列在清單裡（決策 J-5）：跟一般的一樣是帳號層清單的一筆，但**一律獨立、不能同步**——宿主巨集是每個角色自己的
--   （一般巨集滿了會改建角色專用巨集），內容是這個角色背包算出來的。每個角色每一種最多用一份。
------------------------------------------------------------
local _, ns = ...

local Auto = {}
ns.Auto = Auto

local R, Model, Root, A = ns.AutoRules, ns.Model, ns.Root, ns.Actions
local Secret = ns.Secret
local L = ns.L
local pairs, ipairs, type, tonumber, tostring, wipe = pairs, ipairs, type, tonumber, tostring, wipe

local ICON = {
    food = "INV_Misc_Food_15", drink = "INV_Drink_07", potion = "INV_Potion_54", elixir = "INV_Potion_08",
    flask = "INV_Alchemy_EndlessFlask_06", scroll = "INV_Scroll_03", bandage = "INV_Misc_Bandage_15",
    portal = "Spell_Arcane_PortalDalaran", teleport = "Spell_Arcane_TeleportDalaran",
}
local MIX_ICON = "INV_Misc_Bag_10"

-- 法師兩組 flyout 的**候選**編號（遊戲內建：陣營各一組）。查證（2026-12-08，wago.tools 的 SpellFlyout／SpellFlyoutItem 表）：
--   1  傳送（含 3567 傳送：奧格瑪＝部落）   8  傳送（含 3561 傳送：暴風城＝聯盟）
--   11 傳送門（含 11417 傳送門：奧格瑪）   12 傳送門（含 10059 傳送門：暴風城）
-- 陣營不寫死——哪一組 known 就排前面（AutoRules.SpellOrder）。編號是資料不是邏輯：執行期逐一用 GetFlyoutInfo 驗
-- （有這個 flyout、而且有格子才算），一個都驗不過就記進診斷（永恆版或改版換號時看得到，不會只是靜默的空清單）
local MAGE_FLYOUTS = { teleport = { 1, 8 }, portal = { 11, 12 } }
-- 「標準喝水」法術：飲料的使用法術圖示跟它一樣（食物與飲料同一個子分類，只能這樣分）
local DRINK_SPELL = 430

------------------------------------------------------------
-- 名稱、圖示
------------------------------------------------------------
local NAMES   -- 第一次用才建（L 要等語系檔載完）
local function Names()
    if NAMES then return NAMES end
    NAMES = {
        food = L["Food"], drink = L["Drink"], potion = L["Potions"], elixir = L["Elixirs"], flask = L["Flasks"],
        scroll = L["Scrolls"], bandage = L["Bandages"], portal = L["Portals"], teleport = L["Teleports"],
    }
    return NAMES
end

local function MixOf(code)
    for _, m in ipairs(ns.db and ns.db.mixes.list or {}) do
        if m.id == code then return m end
    end
end

function Auto.PartName(part)
    local n = Names()[part]
    if n then return n end
    local sub = tonumber(part and part:match("^c(%d+)$"))
    if sub and C_Item and C_Item.GetItemSubClassInfo then
        local name = Secret.PlainText((Secret.SafeCall(C_Item.GetItemSubClassInfo, R.CONSUMABLE, sub)))
        if name and name ~= "" then return name end
    end
    return part or "?"
end

function Auto.PARTS()
    local out = {}
    for _, k in ipairs(R.BUILTIN) do
        if Auto.Available(k) then out[#out + 1] = k end
    end
    for _, n in ipairs(R.EXTRA_SUBS) do out[#out + 1] = "c" .. n end
    return out
end

function Auto.Name(code)
    if R.IsMix(code) then
        local m = MixOf(code)
        if not m then return "?" end
        if type(m.name) == "string" and m.name ~= "" then return m.name end
        local names = {}
        for i, p in ipairs(m.parts) do names[i] = Auto.PartName(p) end
        return R.DefaultName(names)
    end
    return Names()[code] or tostring(code)
end

function Auto.Icon(code)
    if R.IsMix(code) then
        local m = MixOf(code)
        return m and m.icon or (m and m.parts[1] and ICON[m.parts[1]]) or MIX_ICON
    end
    return ICON[code] or MIX_ICON
end

-- 巨集存的圖示是名稱（不帶路徑）或 fileID；SetTexture 要完整路徑
function Auto.Texture(code)
    local icon = Auto.Icon(code)
    if type(icon) == "string" and not icon:find("\\", 1, true) then return "Interface\\Icons\\" .. icon end
    return icon
end

function Auto.EmptyText(code)
    if R.IsMage(code) then return L["You haven't learned any of these yet."] end
    return L["None of these in your bags."]
end

function Auto.Available(code)
    if R.IsMage(code) then return ns.playerClass == "MAGE" end
    if R.IsMix(code) then return MixOf(code) ~= nil end
    return R.IsBuiltin(code)
end

------------------------------------------------------------
-- 物品資料（靜態，查到完整的就快取；欠帳的另外記）
------------------------------------------------------------
local infoCache = {}
local debt = {}
local drinkIcon, drinkName

-- 兩個都拿不到（登入當下法術資料還沒好）不記成 false：下次再問，而且這次分出來的結果不進快取（ItemInfo）
local function DrinkRef()
    if not (drinkIcon or drinkName) and C_Spell then
        drinkIcon = C_Spell.GetSpellTexture and Secret.PlainNumber((Secret.SafeCall(C_Spell.GetSpellTexture, DRINK_SPELL))) or nil
        drinkName = C_Spell.GetSpellName and Secret.PlainText((Secret.SafeCall(C_Spell.GetSpellName, DRINK_SPELL))) or nil
    end
    return drinkIcon, drinkName
end

-- 物品資料到了沒（12.x 有這兩支就用：問「到了沒」並請伺服器送；沒有就只看 GetItemInfo 的回傳）
local function DataReady(id)
    if not (C_Item and C_Item.IsItemDataCachedByID) then return true end
    if C_Item.IsItemDataCachedByID(id) then return true end
    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return false
end

local function ItemInfo(id)
    local c = infoCache[id]
    if c then return c end
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
    classID, subClassID = Secret.PlainNumber(classID), Secret.PlainNumber(subClassID)
    -- 連分類都問不到（客戶端還不認得這個物品）：不能當成「不是消耗品」快取起來——那樣它這次登入永遠進不了清單
    if classID == nil then
        debt[id] = true
        DataReady(id)
        return nil
    end
    if classID ~= R.CONSUMABLE then
        c = { id = id, classID = classID }
        infoCache[id] = c
        return c
    end
    local _, _, _, ilvl, reqLevel = C_Item.GetItemInfo(id)
    ilvl, reqLevel = Secret.PlainNumber(ilvl), Secret.PlainNumber(reqLevel)
    local spellName, spellID
    if C_Item.GetItemSpell then spellName, spellID = C_Item.GetItemSpell(id) end
    spellID = Secret.PlainNumber(spellID)
    -- 資料還沒到（登入當下最常見：1.3.0 對照 G-2）：先不快取，記帳等物品資料事件。
    -- 只看 ilvl 不夠：GetItemInfo 有值時使用法術可能還沒到，飲料會被當成食物、而且被快取到下次重載
    local loaded = DataReady(id)      -- 先問（沒到就順便請伺服器送），再看 ilvl
    if ilvl == nil or not loaded then
        debt[id] = true
        return { id = id, classID = classID, subClassID = subClassID, hasUse = spellID ~= nil, kind = "item" }
    end
    local isDrink, sure = false, true
    if subClassID == R.SUB.fooddrink and spellID then
        local icon, name = DrinkRef()
        sure = (icon or name) and true or false
        local tex = C_Spell and C_Spell.GetSpellTexture and Secret.PlainNumber((Secret.SafeCall(C_Spell.GetSpellTexture, spellID)))
        isDrink = (icon and tex == icon) or (name and Secret.PlainText(spellName) == name) or false
    end
    c = { id = id, kind = "item", classID = classID, subClassID = subClassID, ilvl = ilvl, reqLevel = reqLevel or 0,
          hasUse = spellID ~= nil, drink = isDrink }
    if sure then infoCache[id] = c else debt[id] = true end
    return c
end

-- 背包掃描用的兩張表重用（每次撿東西、喝藥都會跑，效能審查 M7）；回傳的 ids 只在這次重整內用
-- → ids, ready。ready＝false：背包本身還沒載入（行囊永遠至少有格子，回 0 格＝登入當下還沒到；1.3.0 對照 G-2）。
--   這時的「空」不是真的空，呼叫端不拿它覆蓋現有內容
local bagIds, bagSeen = {}, {}
local function BagItems()
    local ids, seen = bagIds, bagSeen
    wipe(ids); wipe(seen)
    if not (C_Container and C_Container.GetContainerNumSlots) then return ids, true end
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    local ready = (Secret.PlainNumber(C_Container.GetContainerNumSlots(0)) or 0) > 0
    for bag = 0, last do
        local n = Secret.PlainNumber(C_Container.GetContainerNumSlots(bag)) or 0
        for slot = 1, n do
            local id = Secret.PlainNumber(C_Container.GetContainerItemID(bag, slot))
            if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
        end
    end
    return ids, ready
end

local level
local function PlayerLevel()
    return level or (UnitLevel and Secret.PlainNumber(UnitLevel("player")))
end

------------------------------------------------------------
-- 內容
------------------------------------------------------------
local mageWarned = false
local function MageSpells(code)
    local out = {}
    local ids = MAGE_FLYOUTS[code]
    if not (ids and GetFlyoutInfo and GetFlyoutSlotInfo) then return out end
    local flyouts = {}
    for _, fid in ipairs(ids) do
        local ok, _, _, numSlots, known = pcall(GetFlyoutInfo, fid)
        numSlots = ok and Secret.PlainNumber(numSlots) or nil
        if numSlots and numSlots > 0 then
            local slots = {}
            for i = 1, numSlots do
                local spellID, _, slotKnown = GetFlyoutSlotInfo(fid, i)
                spellID = Secret.PlainNumber(spellID)
                local isKnown = slotKnown and true or false
                if spellID and IsSpellKnown and not isKnown then isKnown = IsSpellKnown(spellID) and true or false end
                slots[#slots + 1] = { spellID = spellID, known = isKnown }
            end
            flyouts[#flyouts + 1] = { known = known and true or false, slots = slots }
        end
    end
    if #flyouts == 0 and ns.Diag and not mageWarned then
        mageWarned = true
        ns.Diag.Note("auto", "no mage flyout id validated for " .. tostring(code))
    end
    for _, sp in ipairs(R.SpellOrder(flyouts)) do out[#out + 1] = { kind = "spell", id = sp } end
    return out
end

-- 背包裡各成分的物品（排好序）
local function ByPart(bag, lv)
    local by = {}
    for _, id in ipairs(bag) do
        local info = ItemInfo(id)
        local part = info and R.Classify(info)
        if part and R.Fits(info, lv) then
            by[part] = by[part] or {}
            by[part][#by[part] + 1] = info
        end
    end
    for _, list in pairs(by) do table.sort(list, R.Less) end
    return by
end

-- by：這次重整已經分好類的背包（ByPart；同一次重整的每個自動 flyout 共用，不各自重分類，效能審查 M7）
local function Content(code, bag, lv, by)
    local list
    if R.IsMage(code) then
        list = MageSpells(code)
    elseif R.IsMix(code) then
        local m = MixOf(code)
        if not m then return nil end
        local base = by or ByPart(bag, lv)
        local mine = {}
        for k, v in pairs(base) do mine[k] = v end
        for _, p in ipairs(m.parts) do
            if R.IsMage(p) and ns.playerClass == "MAGE" then mine[p] = MageSpells(p) end
        end
        list = R.Deal(m.parts, mine, Model.MAX)
    else
        list = ((by or ByPart(bag, lv))[code]) or {}
    end
    local out = {}
    for i = 1, math.min(#list, Model.MAX) do out[i] = { kind = list[i].kind or "item", id = list[i].id } end
    return out
end

function Auto.Content(code)
    return Content(code, BagItems(), PlayerLevel()) or {}
end

local function SameEntries(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i].kind ~= b[i].kind or a[i].id ~= b[i].id then return false end
    end
    return true
end

------------------------------------------------------------
-- 巨集
------------------------------------------------------------
-- 巨集的走訪與範圍跟 Actions 共用一份（一般巨集、再從 MAX_ACCOUNT_MACROS+1 起的角色巨集；審查 2-5）
local EachMacro, MacroRange = A.EachMacro, A.MacroSlots
local autoMacros            -- 列得到的 #mfly 巨集 { [代號] = { { name, body }… } } | false（掃過、一支都沒有）| nil（要重掃）

function Auto.MacroOf(code)
    local idx, nm, ic, bd
    EachMacro(function(i, name, icon, body)
        if R.Parse(body) == code then idx, nm, ic, bd = i, name, icon, body; return true end
    end)
    return idx, nm, ic, bd
end

local function TakenNames()
    local t = {}
    EachMacro(function(_, name) if name then t[name] = true end end)
    return t
end

-- 巨集視窗開著時不動巨集：CreateMacro／EditMacro／DeleteMacro 可能當場派送 UPDATE_MACROS，暴雪的巨集視窗收到就重排、
-- 改選取，那條處理會跑在我們的呼叫底下（.claude/notes/wow-macroframe-select-taint.md；審查 secure M5）
function Auto.MacroWindowOpen()
    if MacroFrame and MacroFrame.IsShown and MacroFrame:IsShown() then
        ns.Warn(L["Close the macro window first."])
        return true
    end
    return false
end

local function CreateHostMacro(code)
    if InCombatLockdown() or not CreateMacro then return nil end
    if Auto.MacroWindowOpen() then return nil end
    local acc, char, maxAcc, maxChar = MacroRange()
    local name = R.MacroName(Auto.Name(code), TakenNames())
    local perChar
    if acc < maxAcc then perChar = nil
    elseif char < maxChar then perChar = true
    else
        ns.Warn(L["Your macro slots are full. Delete a macro to make room for this flyout's button."])
        ns.Print("|cffff5555" .. L["Your macro slots are full. Delete a macro to make room for this flyout's button."] .. "|r")
        if ns.Diag then ns.Diag.Note("macro", "slots full") end
        return nil
    end
    local ok, idx = pcall(CreateMacro, name, Auto.Icon(code), R.Body(code), perChar)
    if not ok or not idx then
        if ns.Diag then ns.Diag.Note("macro", "create failed for " .. tostring(code)) end
        ns.Warn(L["Couldn't create the macro for this flyout's button."])
        return nil
    end
    A.InvalidateMacros()
    autoMacros = nil
    return idx
end

------------------------------------------------------------
-- flyout 記錄
------------------------------------------------------------
local Active = ns.Store.Active

local function EachAutoFly(fn)
    for f, fly in ipairs(Active()) do
        if fly.auto then fn(fly, f) end
    end
end

-- 這個角色在用的這一種
local function RecordOf(code)
    local found
    EachAutoFly(function(fly) if fly.auto == code then found = found or fly end end)
    return found
end

-- 這個角色自己的這一種（沒在用的也算：從列上拿掉過、之後再放上去要接回原本那一份；決策 J-5）
local function OwnRecord(code)
    local st = ns.store
    if not st then return nil end
    local best
    for _, fly in pairs(st.sv.flyouts) do
        if fly.auto == code and fly.owner == st.me and (not best or fly.id < best.id) then best = fly end
    end
    return best
end

-- 開始用這一種：自己的那一份（沒有就建），main 指這支巨集
local function UseRecord(code, main)
    local st = ns.store
    local fly = RecordOf(code)
    if fly then fly.main = main; return fly end
    fly = OwnRecord(code)
    if fly then
        fly.main = main
        st:Add(fly.id)
    else
        fly = st:Create({ auto = code, main = main, entries = {} })
    end
    return fly
end

local function MainFor(code, name, body)
    return { kind = "macro", id = name, text = body or R.Body(code) }
end

function Auto.Pickup(code)
    if ns.dormant then return false end
    if InCombatLockdown() then ns.Warn(L["Can't change settings during combat"]); return false end
    if not Auto.Available(code) then return false end
    local idx, name, _, body = Auto.MacroOf(code)
    if not idx then
        idx = CreateHostMacro(code)
        if not idx then return false end
        local n, _, b = GetMacroInfo(idx)
        name, body = Secret.PlainText(n), Secret.PlainText(b)
        if not name then return false end
    end
    local fly = UseRecord(code, MainFor(code, name, body))
    fly.entries = Auto.Content(code)
    if ClearCursor then ClearCursor() end
    if PickupMacro then pcall(PickupMacro, idx) end
    ns.Layout.All("auto")
    return true
end

-- 英文代號，或各語系的種類名（「/mfly 食物」）
function Auto.FromSlash(word)
    if type(word) ~= "string" or word == "" then return nil end
    local w = word:lower()
    for _, code in ipairs(R.BUILTIN) do
        if w == code or w == code .. "s" or w == (Names()[code] or ""):lower() then return code end
    end
    for _, m in ipairs(ns.db and ns.db.mixes.list or {}) do
        if w == m.id or w == Auto.Name(m.id):lower() then return m.id end
    end
end

------------------------------------------------------------
-- 自訂組合
------------------------------------------------------------
function Auto.Mixes() return ns.db.mixes.list end

function Auto.CreateMix(parts)
    local list = ns.db.mixes.list
    local clean = {}
    for _, p in ipairs(parts or {}) do
        if R.IsPart(p) then clean[#clean + 1] = p end
    end
    if #clean == 0 then return nil, "empty" end
    local key = R.MixKey(clean)
    for _, m in ipairs(list) do
        if R.MixKey(m.parts) == key then return m.id, "exists" end
    end
    if #list >= R.MAX_MIXES then return nil, "max" end
    local n = tonumber(ns.db.mixes.next) or 1
    local code = "mix" .. n
    ns.db.mixes.next = n + 1
    list[#list + 1] = { id = code, parts = clean }
    return code
end

-- 清單裡的每一個彈出列（所有角色的）
local function EachRecord(fn)
    for _, fly in pairs(ns.db and type(ns.db.flyouts) == "table" and ns.db.flyouts or {}) do fn(fly) end
end

function Auto.DeleteMix(code)
    if InCombatLockdown() then ns.Warn(L["Can't change settings during combat"]); return false end
    if Auto.MacroWindowOpen() then return false end
    local list = ns.db.mixes.list
    for i = #list, 1, -1 do
        if list[i].id == code then table.remove(list, i) end
    end
    local idx = Auto.MacroOf(code)
    if idx and DeleteMacro then pcall(DeleteMacro, idx); A.InvalidateMacros(); autoMacros = nil end
    -- 指著它的自動彈出列（每個角色各一份）整筆從清單刪掉：組合不在了，那一份沒有內容可算
    local gone = {}
    EachRecord(function(fly) if fly.auto == code then gone[#gone + 1] = fly.id end end)
    for _, id in ipairs(gone) do ns.store:Delete(id) end
    ns.Layout.All("automix")
    return true
end

-- 改名換圖（圖示視窗「確定」時）：巨集一起改，所有設定檔裡認這支巨集的 flyout 的 main 跟著換
function Auto.SetLook(code, name, icon)
    if InCombatLockdown() then return false end
    if Auto.MacroWindowOpen() then return false end
    -- 圖示表給的是「INTERFACE\ICONS\名稱」或 fileID；巨集存名稱就好（跟暴雪巨集視窗存檔的形狀一樣）
    if type(icon) == "string" then icon = icon:gsub("^[Ii][Nn][Tt][Ee][Rr][Ff][Aa][Cc][Ee]\\[Ii][Cc][Oo][Nn][Ss]\\", "") end
    if R.IsMix(code) then
        local m = MixOf(code)
        if not m then return false end
        m.name = (type(name) == "string" and name ~= "") and name or nil
        m.icon = icon
    end
    local idx = Auto.MacroOf(code)
    if idx and EditMacro then
        local macroName = R.MacroName(Auto.Name(code), (function()
            local t = TakenNames()
            local _, cur = GetMacroInfo(idx)
            if cur then t[cur] = nil end
            return t
        end)())
        pcall(EditMacro, idx, macroName, icon or Auto.Icon(code))
        A.InvalidateMacros()
        autoMacros = nil
    end
    Auto.SyncMacros()
    return true
end

------------------------------------------------------------
-- 巨集同步：自動 flyout 的宿主巨集被改名／改內文；一般巨集改了內文（地雷 2）
------------------------------------------------------------
local snapshot

local function TakeSnapshot()
    local list = {}
    EachMacro(function(_, name, _, body) list[#list + 1] = { name = name, body = body } end)
    return R.Bodies(list)
end

local function Rewrite(e, edits)
    if e and e.kind == "macro" then
        for _, ed in ipairs(edits) do
            if e.id == ed.name and (e.text or "") == ed.old then e.text = ed.new; return true end
        end
    end
    return false
end

-- 清單裡有沒有任何彈出列用到巨集（巨集 entry 或自動 flyout）：都沒有就不必拍快照、不必掃（效能審查 L9）
local function AnyMacroUse()
    for _, fly in pairs(ns.db and type(ns.db.flyouts) == "table" and ns.db.flyouts or {}) do
        if fly.auto or (fly.main and fly.main.kind == "macro") then return true end
        for _, e in ipairs(fly.entries or {}) do if e.kind == "macro" then return true end end
    end
    return false
end

function Auto.SyncMacros()
    local changed = false
    -- 沒人用巨集：丟掉快照（之後第一次有人用時重拍，那一次不比對——新加進來的巨集本來就是最新的內文）
    if not AnyMacroUse() then snapshot = nil; return false end
    local now = TakeSnapshot()
    if snapshot then
        local edits = R.MacroEdits(snapshot, now)
        if #edits > 0 then
            EachRecord(function(fly)
                if not fly.auto then
                    if Rewrite(fly.main, edits) then changed = true end
                    for _, e in ipairs(fly.entries) do if Rewrite(e, edits) then changed = true end end
                    if fly.first and Rewrite(fly.first, edits) then changed = true end
                end
            end)
        end
    end
    snapshot = now
    -- 自動 flyout：認識別行，名稱／內文跟著巨集走。只動**這個角色自己的**那幾份（別的角色的角色專用巨集這裡看不到），
    -- 而且目前指著的那支巨集還在（同代號有好幾支：帳號一支、角色專用一支）就不換——一般巨集滿了改用角色專用巨集的角色，
    -- 不會因為別的角色後來建了帳號巨集就被改指過去、列上那顆變失聯（1.3.0 對照 G-1 留下的邊角；決策 J-5）
    local byCode, have = {}, {}
    EachMacro(function(_, name, _, body)
        local code = R.Parse(body)
        if code and name then
            if not byCode[code] then byCode[code] = { name = name, body = body } end
            have[code .. "\0" .. name .. "\0" .. (body or "")] = true
        end
    end)
    local me = ns.store and ns.store.me
    EachRecord(function(fly)
        local m = fly.auto and fly.owner == me and byCode[fly.auto]
        if m and m.name and not have[fly.auto .. "\0" .. tostring(fly.main.id) .. "\0" .. (fly.main.text or "")] then
            fly.main = MainFor(fly.auto, m.name, m.body)
            changed = true
        end
    end)
    return changed
end

------------------------------------------------------------
-- 重整
------------------------------------------------------------
local ev = CreateFrame("Frame")
local empty = {}            -- [fly 表] = 灰圖（空了）
local queued, debtQueued = false, false

local function PaintEmpty()
    local rt = ns.Layout.rt
    for f = 1, rt.nfly do
        local fly = rt.fly[f]
        if ns.HostOverlay then ns.HostOverlay.SetEmpty(f, fly and empty[fly] or nil) end
    end
end

-- 內容變了：只重排變了的那幾個（數量變了才整套，審查 2-2）
local function Apply(changed, removed, noLayout)
    if noLayout or not (removed or next(changed)) then PaintEmpty(); return end
    if removed then ns.Layout.All("auto"); return end
    for fly in pairs(changed) do
        local f = ns.Layout.IndexOf(fly)
        if f then ns.Layout.One(f) end
    end
    PaintEmpty()
end

-- noLayout：呼叫端接著自己會整套重排（切設定檔：Layout 的 ProfileChanged 就排在後面），不重排第二次（效能審查 L4）
function Auto.Refresh(reason, noLayout)
    if not ns.profile or ns.dormant then return end
    wipe(debt)
    local bag, ready = BagItems()
    local lv = PlayerLevel()
    local by
    local changed, removed = {}, false
    -- 組合被刪掉了、還指著它的記錄：從清單刪掉（對照表 §6.4）
    if not InCombatLockdown() then
        local gone = {}
        for _, fly in ipairs(Active()) do
            if fly.auto and R.IsMix(fly.auto) and not MixOf(fly.auto) then gone[#gone + 1] = fly.id end
        end
        for _, id in ipairs(gone) do ns.store:Delete(id); removed = true end
    end
    EachAutoFly(function(fly)
        -- 背包還沒載入：用到背包的不動（留著上次的內容，也不畫成「沒有」），等背包事件或進入世界再算
        if not ready and not R.IsMage(fly.auto) then return end
        if not by and not R.IsMage(fly.auto) then by = ByPart(bag, lv) end
        local new = Content(fly.auto, bag, lv, by) or {}
        empty[fly] = (#new == 0) and Auto.Texture(fly.auto) or nil
        if not SameEntries(new, fly.entries) then
            if InCombatLockdown() then
                -- 戰鬥中不能改選單：脫戰再算一次（那時的背包才是真的）
                Root.Guard("auto", function() Auto.Refresh("combat") end)
            else
                fly.entries = new
                changed[fly] = true
            end
        end
    end)
    -- 欠帳：兩種到貨事件都聽（GetItemInfo 的請求回 GET_ITEM_INFO_RECEIVED、RequestLoadItemDataByID 回
    -- ITEM_DATA_LOAD_RESULT；哪一個先到都一樣重整），清空就都取消
    if next(debt) then
        pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
        pcall(ev.RegisterEvent, ev, "ITEM_DATA_LOAD_RESULT")
    else
        ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        ev:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    end
    if InCombatLockdown() then PaintEmpty() else Apply(changed, removed, noLayout) end
    if ns.DEBUG then ns.Debug("auto refresh " .. tostring(reason) .. " removed=" .. tostring(removed)) end
end

local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; Auto.Refresh("event") end)
end

local function HasAuto(mageOnly)
    local any = false
    EachAutoFly(function(fly)
        if not mageOnly then any = true
        elseif R.IsMage(fly.auto) then any = true
        elseif R.IsMix(fly.auto) then
            local m = MixOf(fly.auto)
            for _, part in ipairs(m and m.parts or {}) do if R.IsMage(part) then any = true end end
        end
    end)
    return any
end

-- 只在真的有自動 flyout 時註冊（DESIGN §7）
local function Listen()
    local any = HasAuto(false)
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP" }) do
        if any then pcall(ev.RegisterEvent, ev, e) else ev:UnregisterEvent(e) end
    end
    if any and HasAuto(true) then pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED") else ev:UnregisterEvent("SPELLS_CHANGED") end
end

local macroQueued = false
local bagInCombat = false      -- 戰鬥中背包變過（脫戰才重整一次；什麼都沒變就不重整，效能審查 M3）
ev:SetScript("OnEvent", function(_, event, arg1)
    if ns.dormant or not ns.started then return end
    if event == "UPDATE_MACROS" then
        A.InvalidateMacros()
        autoMacros = nil
        -- 巨集視窗存檔時派送：當下只記，下一幀讀（.claude/notes/wow-121-addon-code-in-secure-stack.md 入口 2）
        if macroQueued then return end
        macroQueued = true
        C_Timer.After(0, function()
            macroQueued = false
            -- 待認領的 #mfly 巨集（巨集清單比登入佈置晚到、或剛建好）：也排一次佈置，讓 Adopt 看看列上有沒有它
            if Auto.SyncMacros() or Auto.AnyClaimable() then ns.Layout.Soon("macros") end
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        if arg1 and not debt[arg1] then return end
        if debtQueued then return end
        debtQueued = true
        C_Timer.After(0.3, function() debtQueued = false; Auto.Refresh("data") end)
    elseif event == "PLAYER_LEVEL_UP" then
        level = tonumber(arg1) or level
        Soon()
    else
        if event == "PLAYER_ENTERING_WORLD" then ev:UnregisterEvent(event) end
        if InCombatLockdown() then bagInCombat = true end
        Soon()
    end
end)

-- 登入（1.3.0 對照 G-2）：PLAYER_LOGIN 當下背包可能還沒載入、物品資料多半還沒到，而 BAG_UPDATE_DELAYED
-- 可能在我們註冊之前就發過了 ⇒ 登入那一次之外，進入世界（PLAYER_ENTERING_WORLD，一定在 PLAYER_LOGIN 之後）再算一次；
-- 物品資料欠帳由到貨事件補。進入世界聽一次就取消（之後換區域不必重算）
ns.OnStart("ui", function()
    snapshot = TakeSnapshot()
    pcall(ev.RegisterEvent, ev, "UPDATE_MACROS")
    if Auto.SyncMacros() then ns.Layout.All("macros") end
    Listen()
    pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
    if HasAuto(false) then Auto.Refresh("login") end
end)


------------------------------------------------------------
-- 認回列上的自動彈出列巨集（審查 1-6）
------------------------------------------------------------
-- 有沒有任何 #mfly 巨集（UPDATE_MACROS 之後重掃；沒有就整段不做）
local function AutoMacros()
    if autoMacros == nil then
        local t, any = {}, false
        EachMacro(function(_, name, _, body)
            local code = R.Parse(body)
            -- 同一個代號可能有好幾支（帳號一支、角色專用一支）：都記，Adopt 認列上放的那一支
            if code and name then
                t[code] = t[code] or {}
                t[code][#t[code] + 1] = { name = name, body = body }
                any = true
            end
        end)
        autoMacros = any and t or false
    end
    return autoMacros
end

-- 有沒有「認得、可用、這個角色卻還沒在用」的 #mfly 巨集（Follow 判斷動作格事件值不值得整理用；1.3.0 對照 G-1）。
-- AutoMacros 有快取（UPDATE_MACROS 才重掃），沒有任何 #mfly 巨集時一行就回
function Auto.AnyClaimable()
    local list = AutoMacros()
    if not list then return false end
    for code in pairs(list) do
        if Auto.Available(code) and not RecordOf(code) then return true end
    end
    return false
end

-- 這個動作格內容（A.FromAction 的結果）是不是一支待認領的 #mfly 巨集
function Auto.Claimable(e)
    if not (e and e.kind == "macro") then return false end
    local code = R.Parse(e.text)
    return code ~= nil and Auto.Available(code) and not RecordOf(code)
end

-- 只認看得到的按鈕（只在藏起來的列上不算：丟掉之後不會被認回、掛到看不到的那顆；F3-7a／Z2，決策 J-5）
local function Shown(cands)
    for _, c in ipairs(cands or {}) do if c.shown then return true end end
end

function Auto.Adopt(scan)
    local list = AutoMacros()
    if not (list and ns.store) then return false end
    local added = false
    for code, macros in pairs(list) do
        if Auto.Available(code) and not RecordOf(code) then
            for _, m in ipairs(macros) do
                local main = MainFor(code, m.name, m.body)
                if not RecordOf(code) and Shown(scan[ns.Follow.KeyOf(main)]) then
                    local fly = UseRecord(code, main)
                    fly.entries = Auto.Content(code)
                    added = true
                end
            end
        end
    end
    if added then Listen() end
    return added
end

------------------------------------------------------------
-- 刪掉自動彈出列時，列上的巨集一併拿下（1.9.0 對照 F1，決策 M-5）：看得到的列上留著 #mfly 巨集，下一次佈置 Adopt 就會
-- 照上面的規則認回一份新的（不認回又是按了沒反應的按鈕），玩家看到的是「刪了又冒出來」。
-- 掃這個專精的所有動作格：藏起來的列、主列別頁、變身列也算（那些一露出來同樣會被認回）。別的專精的列讀不到，不管
------------------------------------------------------------
local ACTION_SLOTS = 180

-- 這個角色在用的這一種（每種最多一份，決策 J-5）
function Auto.UsedBy(code)
    return RecordOf(code)
end

-- 放著 #mfly:代號 巨集的動作格（同一個代號的帳號巨集與角色專用巨集都算）
function Auto.MacroSlots(code)
    local out = {}
    if not (code and GetActionInfo) then return out end
    for slot = 1, ACTION_SLOTS do
        local e = A.FromAction(slot)
        if e and e.kind == "macro" and R.Parse(e.text) == code then out[#out + 1] = slot end
    end
    return out
end

-- 把那幾格拿下來（只在脫戰、游標要空著：拿起來的直接清掉，不留在游標上）→ 拿下幾格
function Auto.TakeOffBars(slots)
    if InCombatLockdown() or not (PickupAction and ClearCursor) or A.CursorKind() then return 0 end
    local n = 0
    for _, slot in ipairs(slots or {}) do
        PickupAction(slot)
        ClearCursor()
        n = n + 1
    end
    return n
end

ns.RegisterCallback("Laid", "Auto", function()
    Listen()
    PaintEmpty()
end)
ns.RegisterCallback("CombatEnded", "Auto", function(flushed)
    local had = bagInCombat
    bagInCombat = false
    if flushed and flushed.auto then return end   -- 戰鬥中算出新內容排的待辦剛跑過
    if had and HasAuto(false) then Soon() end
end)
