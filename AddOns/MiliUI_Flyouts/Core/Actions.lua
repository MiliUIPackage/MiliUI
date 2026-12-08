------------------------------------------------------------
-- 動作種類層：一顆圖示（entry）跟遊戲之間的所有對話都在這裡
--
-- 種類：spell／item（玩具執行期判斷，存檔仍是 item）／macro／mount／battlepet／equipmentset／outfit
--
-- 12.x 規則（技能 wow-121-migration、.claude/notes/wow-121-secret-values.md）：
--   * 當傳遞者不當讀取者：冷卻、數量、可用性可能是秘密值 —— 能原封不動交給 C 端的
--     （Cooldown:SetCooldownFromDurationObject、FontString:SetText）就交，**不比較、不算術**。
--   * 要拿來比較／當 key 的（身分、編號）一律先過 ns.Secret；是秘密就當作「讀不到」。
--   * 可用性是秘密 → 當成可用；射程是秘密 → 當成不知道（nil）。
--   * 這支不在戰鬥中讀宿主按鈕（12.2 的 DenyTaintedAccessInCombatLockdown）；FromAction 讀的是
--     動作格（C 端資料），不是按鈕框。
-- 永恆版與正式服的差異一律用存在性檢查（API 在不在），不看版本號。
--
-- 公開函式（DESIGN.md §3.4 有同一份摘要）
--   A.KINDS_IN_COMBAT                    { spell, item, macro }：戰鬥中片段查得到名字與施放方式的
--   A.Accepts(kind, inCombat) → bool
--   A.FromCursor() → entry|nil, reason   reason: "empty"|"unsupported"|"secret"
--   A.CursorKind() → 原始種類字串|nil     游標上有沒有東西（給「+」格判斷，不建 entry）
--   A.FromAction(slot) → entry|nil, reason
--   A.BaseSpell(spellID) → baseID|nil
--   A.Same(a, b) → bool                  Model.Same＋基礎法術
--   A.IsToy(e) → bool
--   A.SpellOf(e) → spellID|nil           這顆代表的法術（巨集＝它目前施放的、坐騎＝召喚法術）
--   A.ItemOf(e) → itemID|nil
--   A.Icon(e) → 圖示（永遠有值，拿不到給問號）
--   A.Name(e) → 名稱|nil                 可能是秘密字串：只交給 SetText，不比較
--   A.Cooldown(e, sp?, it?) → "duration", obj | "time", start, duration, modRate | nil
--   A.Charges(e, sp?) → durationObj|nil       充能的回復冷卻（只有法術）
--   A.Count(e, sp?) → text|nil                右下角數字（可能是秘密：交給 SetText，外面包 pcall）
--   A.Usable(e, sp?, it?) → usable, noMana    nil＝不知道（呼叫端當可用）
--   A.InRange(e, unit, sp?, it?) → true|false|nil
--     sp／it：呼叫端先算好的 SpellOf／ItemOf（false＝沒有；nil＝這裡自己算）——一顆圖示一次重畫只解析一次（效能審查 H1）
--   A.Have(e) → true|false|nil           背包裡有沒有（「隱藏沒有的物品」用；玩具＝擁有就算有）
--   A.Rank(e) → group|nil, rank|nil      Model.SortRanks 的 rankOf
--   A.Tooltip(tip, e) → bool
--   A.Pickup(e) → bool                   拿到游標上（脫戰；寵物在戰鬥中本來就拿不起來）
--   A.Attributes(e) → { 屬性名 = 值 }     entry 的 secure 施法屬性（type 與對應的值）
--   A.ATTRS                              Attributes 可能寫的全部屬性名（換內容前要先全部清掉）
--   A.MacroIndex(e) → index|nil, unique  依名稱＋內文找巨集；unique＝這個名字只有一支（查表，見下）
--   A.InvalidateMacros()                 巨集表變了（UPDATE_MACROS、我們自己建／改／刪巨集之後）
--   A.EachMacro(fn)                      fn(編號, 名稱, 圖示, 內文) 回真就停；一般巨集再角色巨集（Auto 也走這支，範圍只算一次）
--   A.MacroSlots() → 一般幾支, 角色幾支, 一般上限, 角色上限
--   A.RejectText(reason) → 給玩家看的句子
------------------------------------------------------------
local _, ns = ...

local A = {}
ns.Actions = A

local Secret = ns.Secret
local Plain, PlainNum = Secret.PlainText, Secret.PlainNumber
local SafeCall = Secret.SafeCall
local type, tonumber, tostring, pcall = type, tonumber, tostring, pcall
local match = string.match

local KIND_ICON = ns.Media.KIND_ICON
local QUESTION = ns.Media.QUESTION

-- 「隨機最愛坐騎」那個動作：游標與動作格回報的是這個固定的 mountActionID（wiki 記載，未實機）
A.RANDOM_MOUNT = 268435455

A.KINDS_IN_COMBAT = { spell = true, item = true, macro = true }

function A.Accepts(kind, inCombat)
    if not ns.Model.KINDS[kind] then return false end
    if inCombat then return A.KINDS_IN_COMBAT[kind] == true end
    return true
end

------------------------------------------------------------
-- 小工具
------------------------------------------------------------
local function has(t, k) return type(t) == "table" and type(t[k]) == "function" end

local function MacroInfo(index)
    if not GetMacroInfo then return end
    local name, icon, body = GetMacroInfo(index)
    return Plain(name), icon, Plain(body)
end

function A.BaseSpell(spellID)
    spellID = PlainNum(spellID)
    if not spellID then return end
    local base
    if has(C_SpellBook, "FindBaseSpellByID") then
        base = SafeCall(C_SpellBook.FindBaseSpellByID, spellID)
    elseif FindBaseSpellByID then
        base = SafeCall(FindBaseSpellByID, spellID)
    end
    return PlainNum(base) or spellID
end

function A.Same(a, b)
    return ns.Model.Same(a, b, A.BaseSpell)
end


------------------------------------------------------------
-- 讀身分：游標、動作格
------------------------------------------------------------
-- 套裝：游標／動作格給的可能是名稱也可能是編號（兩邊文件都沒寫死），兩種都認，存名稱
local function EquipSetName(v)
    if type(v) == "string" then return Plain(v) end
    v = PlainNum(v)
    if v and has(C_EquipmentSet, "GetEquipmentSetInfo") then
        return Plain((SafeCall(C_EquipmentSet.GetEquipmentSetInfo, v)))
    end
end

function A.CursorKind()
    if not GetCursorInfo then return end
    local kind = GetCursorInfo()
    return Plain(kind)
end

function A.FromCursor()
    if not GetCursorInfo then return nil, "empty" end
    local kind, a, b, c = GetCursorInfo()
    kind = Plain(kind)
    if not kind then return nil, "empty" end
    if kind == "spell" then
        -- "spell", 法術書索引, 書種, spellID, baseSpellID
        local id = PlainNum(c)
        if b == "pet" then return nil, "pet" end
        if not id then return nil, "secret" end
        return { kind = "spell", id = id }
    elseif kind == "item" then
        local id = PlainNum(a)
        if not id then return nil, "secret" end
        return { kind = "item", id = id }
    elseif kind == "macro" then
        local name, _, body = MacroInfo(a)
        if not name then return nil, "secret" end
        return { kind = "macro", id = name, text = body or "" }
    elseif kind == "mount" then
        local id = PlainNum(a)
        if not id then return nil, "secret" end
        return { kind = "mount", id = id }
    elseif kind == "battlepet" then
        local guid = Plain(a)
        if not guid then return nil, "secret" end
        return { kind = "battlepet", id = guid }
    elseif kind == "equipmentset" then
        local name = EquipSetName(a)
        if not name then return nil, "secret" end
        return { kind = "equipmentset", id = name }
    elseif kind == "outfit" then
        local id = PlainNum(a)
        if not id then return nil, "secret" end
        return { kind = "outfit", id = id }
    end
    return nil, "unsupported"
end

function A.FromAction(slot)
    if not GetActionInfo then return nil, "empty" end
    -- 「穿著的裝備」那個外觀動作：動作格回報的種類不可靠，另外問（同類插件踩過的地雷 11）
    if has(C_ActionBar, "IsEquippedGearOutfitAction") and SafeCall(C_ActionBar.IsEquippedGearOutfitAction, slot) == true then
        return { kind = "outfit", id = 0 }
    end
    local kind, id, sub = GetActionInfo(slot)
    kind = Plain(kind)
    if not kind then return nil, "empty" end
    if kind == "spell" then
        if sub == "assistedcombat" then return nil, "unsupported" end
        id = PlainNum(id)
        if not id then return nil, "secret" end
        return { kind = "spell", id = id }
    elseif kind == "item" then
        id = PlainNum(id)
        if not id then return nil, "secret" end
        return { kind = "item", id = id }
    elseif kind == "macro" then
        local idx = A.MacroIndexOfAction(slot, id, sub)
        local name, _, body = MacroInfo(idx)
        if not name then return nil, "secret" end
        return { kind = "macro", id = name, text = body or "" }
    elseif kind == "summonmount" then
        id = PlainNum(id)
        if not id then return nil, "secret" end
        return { kind = "mount", id = id }
    elseif kind == "summonpet" then
        id = Plain(id)
        if not id then return nil, "secret" end
        return { kind = "battlepet", id = id }
    elseif kind == "equipmentset" then
        local name = EquipSetName(id)
        if not name then return nil, "secret" end
        return { kind = "equipmentset", id = name }
    elseif kind == "outfit" then
        id = PlainNum(id)
        if not id then return nil, "secret" end
        return { kind = "outfit", id = id }
    end
    return nil, "unsupported"
end

------------------------------------------------------------
-- 巨集
--
-- 巨集索引快取（效能審查 H1）：原本每次查詢都把帳號＋角色共 150 格逐一 GetMacroInfo（每格兩條字串），
-- 一顆巨集圖示一次重畫要查 4～6 次 ⇒ 改成第一次用到時掃一次、建「名稱＋內文 → 編號」與「名稱 → 編號清單」，
-- 之後查表。UPDATE_MACROS（玩家在巨集視窗改了，Layout_Events 與 Auto 收到就清）與我們自己建／改／刪巨集之後清掉；另外每次查都順手比一次
-- 巨集數量（一次 C 呼叫），數量變了也重建——不依賴事件一定先到
------------------------------------------------------------
local function MacroSlots()
    local acc, char = 0, 0
    if GetNumMacros then acc, char = GetNumMacros() end
    return acc or 0, char or 0, MAX_ACCOUNT_MACROS or 120, MAX_CHARACTER_MACROS or 30
end
A.MacroSlots = MacroSlots

function A.EachMacro(fn)
    if not GetMacroInfo then return end
    local acc, char, maxAcc = MacroSlots()
    for i = 1, acc do
        local name, icon, body = MacroInfo(i)
        if fn(i, name, icon, body) then return end
    end
    for i = maxAcc + 1, maxAcc + char do
        local name, icon, body = MacroInfo(i)
        if fn(i, name, icon, body) then return end
    end
end

local macroCache        -- { acc, char, byBody = { [名稱 \0 內文] = 編號 }, byName = { [名稱] = { 編號… } } }

function A.InvalidateMacros() macroCache = nil end

local function MacroTable()
    local acc, char = MacroSlots()
    local c = macroCache
    if c and c.acc == acc and c.char == char then return c end
    c = { acc = acc, char = char, byBody = {}, byName = {} }
    A.EachMacro(function(i, name, _, body)
        if name then
            local key = name .. "\0" .. (body or "")
            if not c.byBody[key] then c.byBody[key] = i end
            local list = c.byName[name]
            if not list then list = {}; c.byName[name] = list end
            list[#list + 1] = i
        end
    end)
    macroCache = c
    return c
end

function A.MacroIndex(e)
    if type(e.id) ~= "string" then return nil, false end
    local c = MacroTable()
    local list = c.byName[e.id]
    return c.byBody[e.id .. "\0" .. (e.text or "")], list ~= nil and #list == 1
end

-- 動作格上的巨集是哪一支（A2 修正）。
-- ⚠ GetActionInfo 對巨集的 id **不一定是巨集編號**：子類型是 "spell" 時是巨集目前施放的法術編號
--   （暴雪 ActionButton.lua 拿它跟法術編號比），會隨巨集條件變。所以有子類型時改用格子上的名稱找：
--   同名只有一支就是它；有好幾支同名的，取目前施放的法術跟 id 相同的那支（還分不出來就第一支）。
--   沒有子類型時照舊當成巨集編號。實機待驗（DESIGN §11）。
function A.MacroIndexOfAction(slot, id, sub)
    id = PlainNum(id)
    sub = Plain(sub)
    if id and (sub == nil or sub == "") then return id end
    local text
    if has(C_ActionBar, "GetActionText") then text = SafeCall(C_ActionBar.GetActionText, slot)
    elseif GetActionText then text = SafeCall(GetActionText, slot) end
    text = Plain(text)
    if not text then return id end
    local list = MacroTable().byName[text]
    if not list then return id end
    if #list == 1 or not (id and GetMacroSpell) then return list[1] end
    for _, i in ipairs(list) do
        if PlainNum((SafeCall(GetMacroSpell, i))) == id then return i end
    end
    return list[1]
end

local function MacroSpell(e)
    local idx = A.MacroIndex(e)
    if not idx or not GetMacroSpell then return end
    return PlainNum((SafeCall(GetMacroSpell, idx)))
end

local function MacroItem(e)
    local idx = A.MacroIndex(e)
    if not idx or not GetMacroItem then return end
    local _, link = SafeCall(GetMacroItem, idx)
    link = Plain(link)
    return link and tonumber(match(link, "item:(%d+)"))
end

------------------------------------------------------------
-- 這顆代表什麼
------------------------------------------------------------
function A.IsToy(e)
    return e.kind == "item" and PlayerHasToy ~= nil and SafeCall(PlayerHasToy, e.id) == true
end

local function MountInfo(id)
    if not has(C_MountJournal, "GetMountInfoByID") then return end
    return SafeCall(C_MountJournal.GetMountInfoByID, id)
end

local function PetInfo(guid)
    if not has(C_PetJournal, "GetPetInfoTableByPetID") then return end
    local info = SafeCall(C_PetJournal.GetPetInfoTableByPetID, guid)
    return type(info) == "table" and info or nil
end

local function OutfitInfo(id)
    if id == 0 or not has(C_TransmogOutfitInfo, "GetOutfitInfo") then return end
    local info = SafeCall(C_TransmogOutfitInfo.GetOutfitInfo, id)
    return type(info) == "table" and info or nil
end

local function EquipSetID(name)
    if not has(C_EquipmentSet, "GetEquipmentSetID") then return end
    return PlainNum((SafeCall(C_EquipmentSet.GetEquipmentSetID, name)))
end

function A.SpellOf(e)
    if e.kind == "spell" then return e.id end
    if e.kind == "macro" then return MacroSpell(e) end
    if e.kind == "mount" then
        local _, spellID = MountInfo(e.id)
        return PlainNum(spellID)
    end
end

function A.ItemOf(e)
    if e.kind == "item" then return e.id end
    if e.kind == "macro" then return MacroItem(e) end
end

function A.Icon(e)
    local icon
    local k = e.kind
    if k == "spell" then
        icon = has(C_Spell, "GetSpellTexture") and SafeCall(C_Spell.GetSpellTexture, e.id)
    elseif k == "item" then
        icon = has(C_Item, "GetItemIconByID") and SafeCall(C_Item.GetItemIconByID, e.id)
    elseif k == "macro" then
        local idx = A.MacroIndex(e)
        if idx then
            local _, tex = MacroInfo(idx)
            icon = tex
        end
    elseif k == "mount" then
        if e.id == A.RANDOM_MOUNT then
            icon = "Interface\\Icons\\Achievement_GuildPerk_MountUp"
        else
            local _, _, tex = MountInfo(e.id)
            icon = tex
        end
    elseif k == "battlepet" then
        local info = PetInfo(e.id)
        icon = info and info.icon
    elseif k == "equipmentset" then
        local id = EquipSetID(e.id)
        if id then
            local _, tex = SafeCall(C_EquipmentSet.GetEquipmentSetInfo, id)
            icon = tex
        end
    elseif k == "outfit" then
        local info = OutfitInfo(e.id)
        icon = info and info.icon
    end
    -- 圖示是 fileID 或路徑；秘密值不拿來判斷有沒有（比較會炸），直接交出去（SetTexture 吃得下）
    if Secret.IsSecret(icon) then return icon end
    if icon == nil or icon == false or icon == 0 then
        return KIND_ICON[k] or QUESTION
    end
    return icon
end

function A.Name(e)
    local k = e.kind
    if k == "spell" then
        return has(C_Spell, "GetSpellName") and SafeCall(C_Spell.GetSpellName, e.id) or nil
    elseif k == "item" then
        return has(C_Item, "GetItemNameByID") and SafeCall(C_Item.GetItemNameByID, e.id) or nil
    elseif k == "macro" then
        -- 空白名稱的巨集用它施放的東西當名字（地雷 3）
        if Plain(e.id) and match(e.id, "%S") then return e.id end
        local sp = MacroSpell(e)
        if sp then return A.Name({ kind = "spell", id = sp }) end
        local it = MacroItem(e)
        if it then return A.Name({ kind = "item", id = it }) end
        local line = e.text and match(e.text, "[^\n]*[%w][^\n]*")
        return line or e.id
    elseif k == "mount" then
        return (MountInfo(e.id))
    elseif k == "battlepet" then
        local info = PetInfo(e.id)
        return info and (info.customName or info.name) or nil
    elseif k == "equipmentset" then
        return e.id
    elseif k == "outfit" then
        if e.id == 0 then return TRANSMOG_OUTFIT_CLEAR or ns.L["Clear outfit"] end
        local info = OutfitInfo(e.id)
        return info and info.name or nil
    end
end

------------------------------------------------------------
-- 狀態：冷卻、充能、數量、可用、射程、有沒有
------------------------------------------------------------
local function SpellCooldown(id)
    if has(C_Spell, "GetSpellCooldownDuration") then
        local d = SafeCall(C_Spell.GetSpellCooldownDuration, id)
        if d then return "duration", d end
    end
    if has(C_Spell, "GetSpellCooldown") then
        local info = SafeCall(C_Spell.GetSpellCooldown, id)
        if type(info) == "table" then return "time", info.startTime, info.duration, info.modRate end
    end
end

local function ItemCooldown(id)
    if has(C_Item, "GetItemCooldown") then
        local start, dur = SafeCall(C_Item.GetItemCooldown, id)
        if start ~= nil then return "time", start, dur, 1 end
    end
end

-- 呼叫端給的 sp／it：false＝沒有、nil＝自己算
local function SP(e, sp) if sp == nil then return A.SpellOf(e) end return sp or nil end
local function IT(e, it) if it == nil then return A.ItemOf(e) end return it or nil end

function A.Cooldown(e, sp, it)
    if e.kind == "item" then return ItemCooldown(e.id) end
    sp = SP(e, sp)
    if sp then return SpellCooldown(sp) end
    if e.kind == "macro" then
        it = IT(e, it)
        if it then return ItemCooldown(it) end
    end
    -- 寵物、套裝、外觀不畫冷卻
end

function A.Charges(e, sp)
    sp = (e.kind == "spell" or e.kind == "macro") and SP(e, sp)
    if sp and has(C_Spell, "GetSpellChargeDuration") then
        return SafeCall(C_Spell.GetSpellChargeDuration, sp)
    end
end

-- 物品：只有消耗品或可堆疊的才顯示數量（裝備顯示「1」沒有意義）
local function ItemShowsCount(id)
    if has(C_Item, "IsConsumableItem") and SafeCall(C_Item.IsConsumableItem, id) == true then return true end
    if has(C_Item, "GetItemMaxStackSizeByID") then
        local n = PlainNum((SafeCall(C_Item.GetItemMaxStackSizeByID, id)))
        if n and n > 1 then return true end
    end
    return false
end

function A.Count(e, sp)
    if e.kind == "item" and not A.IsToy(e) then
        if not ItemShowsCount(e.id) or not has(C_Item, "GetItemCount") then return end
        -- 可能是秘密：不比較、不 > 999 換星號（那要讀值），原樣交給 SetText
        return SafeCall(C_Item.GetItemCount, e.id, false, true)
    end
    sp = (e.kind == "spell" or e.kind == "macro") and SP(e, sp)
    if sp and has(C_Spell, "GetSpellDisplayCount") then
        return SafeCall(C_Spell.GetSpellDisplayCount, sp)
    end
end

function A.Usable(e, sp, it)
    local k = e.kind
    local usable, noMana
    if k == "item" then
        if A.IsToy(e) then
            if has(C_ToyBox, "IsToyUsable") then usable = SafeCall(C_ToyBox.IsToyUsable, e.id) end
        elseif has(C_Item, "IsUsableItem") then
            usable, noMana = SafeCall(C_Item.IsUsableItem, e.id)
        end
    elseif k == "spell" or k == "macro" then
        sp = SP(e, sp)
        if sp and has(C_Spell, "IsSpellUsable") then
            usable, noMana = SafeCall(C_Spell.IsSpellUsable, sp)
        elseif k == "macro" then
            it = IT(e, it)
            if it and has(C_Item, "IsUsableItem") then usable, noMana = SafeCall(C_Item.IsUsableItem, it) end
        end
    elseif k == "mount" then
        if e.id ~= A.RANDOM_MOUNT and has(C_MountJournal, "GetMountUsabilityByID") then
            usable = SafeCall(C_MountJournal.GetMountUsabilityByID, e.id, true)
        end
    elseif k == "battlepet" then
        if has(C_PetJournal, "PetIsSummonable") then usable = SafeCall(C_PetJournal.PetIsSummonable, e.id) end
    elseif k == "equipmentset" then
        usable = EquipSetID(e.id) ~= nil
    elseif k == "outfit" then
        if e.id == 0 then usable = true else
            local info = OutfitInfo(e.id)
            usable = info ~= nil and not Secret.SafeValue(info.isDisabled, false)
        end
    end
    return Secret.ToBool(usable), Secret.ToBool(noMana)
end

function A.InRange(e, unit, sp, it)
    unit = unit or "target"
    sp = (e.kind == "spell" or e.kind == "macro") and SP(e, sp)
    if sp and has(C_Spell, "IsSpellInRange") then
        return Secret.ToBool((SafeCall(C_Spell.IsSpellInRange, sp, unit)))
    end
    it = IT(e, it)
    -- 物品射程戰鬥中不查（受保護）
    if it and not InCombatLockdown() and has(C_Item, "IsItemInRange") then
        return Secret.ToBool((SafeCall(C_Item.IsItemInRange, it, unit)))
    end
end

function A.Have(e)
    if e.kind ~= "item" then return true end
    if A.IsToy(e) then return true end   -- 玩具不在背包裡（地雷 5）
    if not has(C_Item, "GetItemCount") then return nil end
    local n = PlainNum((SafeCall(C_Item.GetItemCount, e.id, false, true)))
    if n == nil then return nil end
    return n > 0
end

function A.Rank(e)
    local sp = A.SpellOf(e)
    if not sp then return end
    local name = has(C_Spell, "GetSpellName") and Plain((SafeCall(C_Spell.GetSpellName, sp)))
    if not name then return end
    local sub = has(C_Spell, "GetSpellSubtext") and Plain((SafeCall(C_Spell.GetSpellSubtext, sp)))
    local rank = sub and tonumber(match(sub, "(%d+)"))
    return name, rank or sp
end

------------------------------------------------------------
-- 提示
------------------------------------------------------------
function A.Tooltip(tip, e)
    local k = e.kind
    -- 失敗（資料還沒到、版本差異）就退到下一種畫法；錯誤記進診斷，不印（審查 2-7）
    local function call(method, ...)
        if type(tip[method]) ~= "function" then return false end
        local ok, err = pcall(tip[method], tip, ...)
        if not ok and ns.Diag then ns.Diag.Note("tooltip", method .. ": " .. tostring(err)) end
        return ok
    end
    if k == "spell" then return call("SetSpellByID", e.id, false, false, true) end   -- 第四個參數：顯示等級副標
    if k == "item" then
        if A.IsToy(e) and call("SetToyByItemID", e.id) then return true end
        return call("SetItemByID", e.id)
    end
    if k == "mount" then
        local sp = A.SpellOf(e)
        if sp and call("SetMountBySpellID", sp) then return true end
        if sp then return call("SetSpellByID", sp) end
    elseif k == "battlepet" then
        if call("SetCompanionPet", e.id) then return true end
    elseif k == "equipmentset" then
        if call("SetEquipmentSet", e.id) then return true end
    elseif k == "macro" then
        local sp = MacroSpell(e)
        if sp then return call("SetSpellByID", sp) end
        local it = MacroItem(e)
        if it then return call("SetItemByID", it) end
    end
    -- 其餘（外觀、拿不到資料的）：只寫名稱（ClearLines＋AddLine，戰鬥中也會走到這裡，ns.TipText）
    local name = A.Name(e)
    if name and type(tip.AddLine) == "function" then
        ns.TipText(tip, name, 1, 1, 1)
        return true
    end
    return false
end

------------------------------------------------------------
-- 拿到游標上（脫戰）
------------------------------------------------------------
local function MountDisplayIndex(id)
    if not (has(C_MountJournal, "GetNumDisplayedMounts") and has(C_MountJournal, "GetDisplayedMountID")) then return end
    if id == A.RANDOM_MOUNT then return 0 end
    local n = PlainNum((SafeCall(C_MountJournal.GetNumDisplayedMounts))) or 0
    for i = 1, n do
        if PlainNum((SafeCall(C_MountJournal.GetDisplayedMountID, i))) == id then return i end
    end
end

local function Pick(e)
    local k = e.kind
    if k == "spell" then
        if has(C_Spell, "PickupSpell") then return (pcall(C_Spell.PickupSpell, e.id)) end
    elseif k == "item" then
        -- 玩具要從玩具箱拿，遊戲才知道它是玩具（地雷 6）
        if A.IsToy(e) and has(C_ToyBox, "PickupToyBoxItem") then return (pcall(C_ToyBox.PickupToyBoxItem, e.id)) end
        if has(C_Item, "PickupItem") then return (pcall(C_Item.PickupItem, e.id)) end
    elseif k == "macro" then
        local idx = A.MacroIndex(e)
        if idx and PickupMacro then return (pcall(PickupMacro, idx)) end
    elseif k == "mount" then
        -- 日誌的 Pickup 收的是「目前篩選下的顯示索引」：玩家篩掉的坐騎拿不起來（未實機）
        local idx = MountDisplayIndex(e.id)
        if idx and has(C_MountJournal, "Pickup") then return (pcall(C_MountJournal.Pickup, idx)) end
    elseif k == "battlepet" then
        if has(C_PetJournal, "PickupPet") then return (pcall(C_PetJournal.PickupPet, e.id)) end
    elseif k == "equipmentset" then
        local id = EquipSetID(e.id)
        if id then return (pcall(C_EquipmentSet.PickupEquipmentSet, id)) end
    elseif k == "outfit" then
        if e.id ~= 0 and has(C_TransmogOutfitInfo, "PickupOutfit") then
            return (pcall(C_TransmogOutfitInfo.PickupOutfit, e.id))
        end
    end
    return false
end

-- 拿不起來（日誌篩掉的坐騎、巨集被刪、API 擋下）：呼叫端照「沒拿到」處理；這裡只記進診斷（審查 2-7）
function A.Pickup(e)
    local ok = Pick(e)
    if not ok and ns.Diag then ns.Diag.Note("pickup", tostring(e.kind)) end
    return ok
end

------------------------------------------------------------
-- secure 施法屬性
--
-- 回傳一張「屬性名 → 值」的表，由 Secure/Frames 寫進 entry（脫戰）。
-- 寫之前要先把 A.ATTRS 全部清成 nil，不然換種類時舊屬性還在（例：上一顆是 item，
-- 這顆是 spell，殘留的 item 屬性不會被用到，但 /mfly debug 會看得很困惑）。
------------------------------------------------------------
A.ATTRS = { "type", "spell", "item", "toy", "macro", "macrotext", "equipmentset", "action", "outfit-index" }

function A.Attributes(e)
    local k = e.kind
    if k == "spell" then
        return { type = "spell", spell = e.id }
    elseif k == "item" then
        if A.IsToy(e) then return { type = "toy", toy = e.id } end
        return { type = "item", item = "item:" .. e.id }
    elseif k == "macro" then
        -- 同名只有一支就用名稱（巨集被搬位置也照樣找得到）；有同名的用編號
        local idx, unique = A.MacroIndex(e)
        if not idx then return nil end
        return { type = "macro", macro = unique and e.id or idx }
    elseif k == "mount" then
        if e.id == A.RANDOM_MOUNT then
            return { type = "macro", macrotext = "/run C_MountJournal.SummonByID(0)" }
        end
        -- 坐騎的召喚法術直接施放就是叫坐騎，不必經過名稱
        local sp = A.SpellOf(e)
        if not sp then return nil end
        return { type = "spell", spell = sp }
    elseif k == "battlepet" then
        return { type = "macro", macrotext = "/summonpet " .. e.id }
    elseif k == "equipmentset" then
        return { type = "equipmentset", equipmentset = e.id }
    elseif k == "outfit" then
        if e.id == 0 then return { type = "outfit", action = "clear" } end
        local info = OutfitInfo(e.id)
        local index = info and PlainNum(info.playerFacingOutfitIndex)
        if not index then return nil end
        return { type = "outfit", action = "change", ["outfit-index"] = index }
    end
end

------------------------------------------------------------
-- 拒收的句子
------------------------------------------------------------
function A.RejectText(reason)
    local L = ns.L
    if reason == "combat" then
        return L["Mounts, pets, equipment sets and outfits can only be added out of combat."]
    elseif reason == "full" then
        return L["This flyout is full."]
    elseif reason == "dupe" then
        return L["That's already in this flyout."]
    elseif reason == "auto" then
        return L["This flyout fills itself."]
    elseif reason == "secret" then
        return L["The game won't tell add-ons what that is right now. Try again out of combat."]
    elseif reason == "pet" then
        return L["Pet abilities can't go in a flyout."]
    elseif reason == "autohost" then
        return L["An automatic flyout's button can't go inside another flyout."]
    end
    return L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."]
end
