do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.loadCore then
        return
    end
end
local _, YUI = ...

YUI.API = YUI.API or {}
YUI.WOW_API = YUI.WOW_API or {}

local PaperDoll = YUI.API.PaperDoll or {}
YUI.API.PaperDoll = PaperDoll

local Item = YUI.API.Item
local Security = YUI.API.Security

local ITEM_SECONDARY_STAT_RULES = {
    { id = "haste", key = "ITEM_MOD_HASTE_RATING_SHORT", priority = 1 },
    { id = "crit", key = "ITEM_MOD_CRIT_RATING_SHORT", priority = 2 },
    { id = "versatility", key = "ITEM_MOD_VERSATILITY", priority = 3 },
    { id = "mastery", key = "ITEM_MOD_MASTERY_RATING_SHORT", priority = 4 },
}
local EQUIPMENT_SECONDARY_STAT_IDS = { "crit", "haste", "mastery", "versatility" }

if YUI.IsForever or YUI.IsWrath then
    ITEM_SECONDARY_STAT_RULES = {
        { id = "haste", key = "ITEM_MOD_HASTE_RATING_SHORT", priority = 1 },
        { id = "crit", key = "ITEM_MOD_CRIT_RATING_SHORT", priority = 2 },
        { id = "hit", key = "ITEM_MOD_HIT_RATING_SHORT", priority = 3 },
        { id = "expertise", key = "ITEM_MOD_EXPERTISE_RATING_SHORT", priority = 4 },
    }
    EQUIPMENT_SECONDARY_STAT_IDS = { "crit", "haste", "hit", "expertise" }
end

local ENCHANTABLE_SLOT_KEYS = {
    head = true,
    shoulder = true,
    chest = true,
    legs = true,
    feet = true,
    finger1 = true,
    finger2 = true,
    mainhand = true,
    offhand = true,
}

local WEAPON_SLOT_KEYS = {
    mainhand = true,
    offhand = true,
}

local SOCKET_ADDABLE_SLOT_KEYS = {
    head = true,
    wrist = true,
    waist = true,
}

-- Midnight Season 2 starts at Adventurer 1/6 (item level 266). Keep the
-- seasonal threshold beside the slot rule so a future season only updates
-- one value instead of spreading item-level checks through the scanner.
local SOCKET_ADDABLE_MIN_ITEM_LEVEL = 266
local SOCKET_ADDABLE_MIN_CRAFTED_ITEM_LEVEL = 299

local EMPTY_SOCKET_PREFIX = "EMPTY_SOCKET_"
local CRAFTED_QUALITY_ATLAS_PREFIX = "|A:Professions-ChatIcon-Quality-Tier"

local function IsSecretValue(value)
    local security = (YUI.API and YUI.API.Security) or Security
    if security and type(security.IsSecretValue) == "function" then
        local ok, secret = pcall(security.IsSecretValue, value)
        if ok then return secret == true end
    end

    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if ok then return secret == true end
    end

    return false
end

local function ContainsSecretValue(value)
    if IsSecretValue(value) then return true end
    if type(value) ~= "table" then return false end

    for _, nested in pairs(value) do
        if IsSecretValue(nested) then return true end
    end

    return false
end

local function SafeCall(func, ...)
    if type(func) ~= "function" then return nil, false end
    local ok, value, second, third, fourth = pcall(func, ...)
    if not ok then return nil, false end
    return value, true, second, third, fourth
end

local function ClearRecord(record)
    if type(record) ~= "table" then return end
    for key in pairs(record) do
        record[key] = nil
    end
end

local function ResetRecordArray(records)
    records = records or {}
    local pool = records._pool
    if type(pool) ~= "table" then
        pool = {}
        records._pool = pool
    end
    for index = #records, 1, -1 do
        records[index] = nil
    end
    for index = 1, #pool do
        ClearRecord(pool[index])
    end
    return records, pool
end

local function AcquireRecord(records, pool, index)
    local record = pool[index]
    if type(record) ~= "table" then
        record = {}
        pool[index] = record
    else
        ClearRecord(record)
    end
    records[index] = record
    return record
end

local function ResolveSlot(slotName, fallbackID, fallbackTexture)
    local slotID, texture
    if type(GetInventorySlotInfo) == "function" then
        local resolvedID, ok, resolvedTexture = SafeCall(GetInventorySlotInfo, slotName)
        if ok then
            slotID = resolvedID
            texture = resolvedTexture
        end
    end

    return {
        name = slotName,
        slotID = slotID or fallbackID,
        texture = texture or fallbackTexture,
    }
end

local SLOT_DEFINITIONS = {
    { key = "head", labelKey = "slot.head", slot = ResolveSlot("HeadSlot", 1) },
    { key = "neck", labelKey = "slot.neck", slot = ResolveSlot("NeckSlot", 2) },
    { key = "shoulder", labelKey = "slot.shoulder", slot = ResolveSlot("ShoulderSlot", 3) },
    { key = "back", labelKey = "slot.back", slot = ResolveSlot("BackSlot", 15) },
    { key = "chest", labelKey = "slot.chest", slot = ResolveSlot("ChestSlot", 5) },
    { key = "wrist", labelKey = "slot.wrist", slot = ResolveSlot("WristSlot", 9) },
    { key = "hands", labelKey = "slot.hands", slot = ResolveSlot("HandsSlot", 10) },
    { key = "waist", labelKey = "slot.waist", slot = ResolveSlot("WaistSlot", 6) },
    { key = "legs", labelKey = "slot.legs", slot = ResolveSlot("LegsSlot", 7) },
    { key = "feet", labelKey = "slot.feet", slot = ResolveSlot("FeetSlot", 8) },
    { key = "finger1", labelKey = "slot.finger1", slot = ResolveSlot("Finger0Slot", 11) },
    { key = "finger2", labelKey = "slot.finger2", slot = ResolveSlot("Finger1Slot", 12) },
    { key = "trinket1", labelKey = "slot.trinket1", slot = ResolveSlot("Trinket0Slot", 13) },
    { key = "trinket2", labelKey = "slot.trinket2", slot = ResolveSlot("Trinket1Slot", 14) },
    { key = "mainhand", labelKey = "slot.mainhand", slot = ResolveSlot("MainHandSlot", 16) },
    { key = "offhand", labelKey = "slot.offhand", slot = ResolveSlot("SecondaryHandSlot", 17) },
}

if YUI.IsForever or YUI.IsWrath then
    SLOT_DEFINITIONS[#SLOT_DEFINITIONS + 1] = { key = "ranged", labelKey = "slot.ranged", slot = ResolveSlot("RangedSlot", 18) }
end

local SLOT_BY_KEY = {}
for _, definition in ipairs(SLOT_DEFINITIONS) do
    SLOT_BY_KEY[definition.key] = definition
end

function PaperDoll.GetSlotDefinitions()
    return SLOT_DEFINITIONS
end

function PaperDoll.GetSlotDefinition(key)
    return SLOT_BY_KEY[key]
end

local slotDisplayScanner
local function ReadLegacySlotTooltip(unit, slotID, link, bag)
    if not CreateFrame then return nil end
    if not slotDisplayScanner then
        if InCombatLockdown and InCombatLockdown() then return nil end
        slotDisplayScanner = CreateFrame("GameTooltip", "YUISlotDisplayScanner", UIParent, "GameTooltipTemplate")
    end
    local scanner = slotDisplayScanner
    scanner:SetOwner(UIParent, "ANCHOR_NONE")
    scanner:ClearLines()
    local ok
    if bag ~= nil then ok = pcall(scanner.SetBagItem, scanner, bag, slotID)
    elseif unit and slotID then ok = pcall(scanner.SetInventoryItem, scanner, unit, slotID)
    else ok = pcall(scanner.SetHyperlink, scanner, link) end
    local data = { lines = {} }
    if ok then
        for index = 1, scanner:NumLines() do
            local region = _G["YUISlotDisplayScannerTextLeft" .. index]
            local text = region and region:GetText()
            if not IsSecretValue(text) then data.lines[#data.lines + 1] = { leftText = text } end
        end
    end
    scanner:Hide()
    return ok and data or nil
end

-- Cold, visible-slot reader. Reuses caller storage; restricted fields are omitted.
-- Durability is player-only: the inventory API has no unit argument.
function PaperDoll.ReadSlotDisplay(unit, slotID, link, target, bag, tooltipData)
    target = target or {}
    target.link, target.level, target.quality, target.enchant, target.durability = nil, nil, nil, nil, nil
    target.itemID, target.pending = nil, false
    target.pendingItems = target.pendingItems or {}
    for key in pairs(target.pendingItems) do target.pendingItems[key] = nil end
    target.gems = target.gems or {}
    for index = #target.gems, 1, -1 do target.gems[index] = nil end
    if IsSecretValue(unit) or IsSecretValue(slotID) or IsSecretValue(link) then return target end
    if not link and unit and slotID then
        link = select(1, SafeCall(GetInventoryItemLink, unit, slotID))
    end
    if IsSecretValue(link) or type(link) ~= "string" then return target end
    target.link = link
    target.itemID = tonumber(link:match("item:(%d+)"))
    local info = select(1, SafeCall(Item and Item.GetInfo, link))
    if not IsSecretValue(info) and type(info) == "table" then
        if not IsSecretValue(info.level) and type(info.level) == "number" and info.level > 0 then target.level = info.level end
        if not IsSecretValue(info.quality) and type(info.quality) == "number" then target.quality = info.quality end
    end
    local level = select(1, SafeCall(Item and Item.GetLevel, link))
    if not IsSecretValue(level) and type(level) == "number" and level > 0 then target.level = level end
    target.pending = target.level == nil
    local tooltip = _G.C_TooltipInfo
    local data = tooltipData
    if not data and tooltip then
        if bag ~= nil then
            data = select(1, SafeCall(tooltip.GetBagItem, bag, slotID))
        elseif unit and slotID then
            data = select(1, SafeCall(tooltip.GetInventoryItem, unit, slotID))
        else
            data = select(1, SafeCall(tooltip.GetHyperlink, link))
        end
    end
    if not data and (not tooltip or type(tooltip.GetInventoryItem) ~= "function") then
        data = ReadLegacySlotTooltip(unit, slotID, link, bag)
    end
    if not IsSecretValue(data) and type(data) == "table" and not IsSecretValue(data.lines)
        and type(data.lines) == "table" then
        if TooltipUtil and type(TooltipUtil.SurfaceArgs) == "function" then pcall(TooltipUtil.SurfaceArgs, data) end
        local enchantType = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
        local enchantPrefix, enchantSuffix
        if type(ENCHANTED_TOOLTIP_LINE) == "string" then
            enchantPrefix, enchantSuffix = ENCHANTED_TOOLTIP_LINE:match("^(.-)%%s(.-)$")
        end
        for _, line in ipairs(data.lines) do
            if not IsSecretValue(line) and type(line) == "table" then
                local text, kind, enchantID = line.leftText, line.type, line.enchantID
                if not IsSecretValue(text) and type(text) == "string" then
                    local enchantText
                    if enchantPrefix and (enchantPrefix ~= "" or enchantSuffix ~= "") then
                        local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                        if plain:sub(1, #enchantPrefix) == enchantPrefix
                            and (enchantSuffix == "" or plain:sub(-#enchantSuffix) == enchantSuffix) then
                            enchantText = plain:sub(#enchantPrefix + 1, enchantSuffix == "" and -1 or -#enchantSuffix - 1)
                        end
                    end
                    if (not IsSecretValue(enchantID) and type(enchantID) == "number" and enchantID > 0)
                        or (enchantType and not IsSecretValue(kind) and kind == enchantType) then
                        target.enchant = enchantText or text
                    elseif enchantText then
                        target.enchant = enchantText
                    end
                end
                local icon, socket = line.gemIcon, line.socketType
                if #target.gems < 4 then
                    if not IsSecretValue(icon) and (type(icon) == "number" or type(icon) == "string") then
                        target.gems[#target.gems + 1] = icon
                    elseif not IsSecretValue(socket) and type(socket) == "string" and socket:match("^%a+$") then
                        target.gems[#target.gems + 1] = "Interface\\ItemSocketingFrame\\UI-EmptySocket-" .. socket
                    end
                end
            end
        end
    else
        target.pending = true
    end
    -- Older tooltips expose text only. Preserve socket order and resolve filled gems.
    if #target.gems == 0 then
        local itemAPI = _G.C_Item or {}
        local stats = select(1, SafeCall(itemAPI.GetItemStats or _G.GetItemStats, link))
        if not IsSecretValue(stats) and type(stats) == "table" then
            for _, color in ipairs({ "META", "RED", "YELLOW", "BLUE", "PRISMATIC", "COGWHEEL", "HYDRAULIC" }) do
                local count = stats["EMPTY_SOCKET_" .. color]
                if not IsSecretValue(count) and type(count) == "number" then
                    for _ = 1, math.min(4 - #target.gems, count) do
                        target.gems[#target.gems + 1] = "Interface\\ItemSocketingFrame\\UI-EmptySocket-" .. color
                    end
                end
            end
        end
        for index = 1, 4 do
            local _, okGem, gemLink = SafeCall(itemAPI.GetItemGem or _G.GetItemGem, link, index)
            if okGem and not IsSecretValue(gemLink) and type(gemLink) == "string" then
                local gem = select(1, SafeCall(Item and Item.GetInfo, gemLink))
                if not IsSecretValue(gem) and type(gem) == "table" and not IsSecretValue(gem.texture) and gem.texture then
                    target.gems[index] = gem.texture
                else
                    target.pending = true
                    local gemID = tonumber(gemLink:match("item:(%d+)"))
                    if gemID then target.pendingItems[gemID] = true end
                end
            end
        end
    end
    local current, ok, maximum
    if bag ~= nil then
        current, ok, maximum = SafeCall(C_Container and C_Container.GetContainerItemDurability, bag, slotID)
    elseif unit == "player" and slotID then
        current, ok, maximum = SafeCall(GetInventoryItemDurability, slotID)
    end
    if ok and not IsSecretValue(current) and not IsSecretValue(maximum)
        and type(current) == "number" and type(maximum) == "number" and maximum > 0 then
        target.durability = math.max(0, math.min(1, current / maximum))
    end
    return target
end

function PaperDoll.ReadFlyoutDisplay(location, target)
    if IsSecretValue(location) then return PaperDoll.ReadSlotDisplay(nil, nil, nil, target) end
    local unit, slot, bag, link
    if type(location) == "number" and location >= 0 and location < (_G.EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION or 0xFFFFFFFD) then
        if type(EquipmentManager_GetLocationData) == "function" then
            local info, ok = SafeCall(EquipmentManager_GetLocationData, location)
            if ok and type(info) == "table" and not ContainsSecretValue(info) then
                if info.isBags then bag, slot = info.bag, info.slot
                elseif info.isPlayer or info.isBank then unit, slot = "player", info.slot end
            end
        elseif type(EquipmentManager_UnpackLocation) == "function" then
            local ok, player, bank, bags, inventorySlot, bagID = pcall(EquipmentManager_UnpackLocation, location)
            if ok and not IsSecretValue(player) and not IsSecretValue(bank) and not IsSecretValue(bags)
                and not IsSecretValue(inventorySlot) and not IsSecretValue(bagID) then
                if bags then bag, slot = bagID, inventorySlot
                elseif player or bank then unit, slot = "player", inventorySlot end
            end
        end
    elseif type(location) == "table" then
        if location.IsBagAndSlot and location:IsBagAndSlot() then bag, slot = location:GetBagAndSlot()
        elseif location.IsEquipmentSlot and location:IsEquipmentSlot() then unit, slot = "player", location:GetEquipmentSlot() end
    end
    if bag ~= nil then link = select(1, SafeCall(C_Container and C_Container.GetContainerItemLink, bag, slot)) end
    return PaperDoll.ReadSlotDisplay(unit, slot, link, target, bag)
end

local function NormalizeItemInfo(link)
    if not link or not Item or type(Item.GetInfo) ~= "function" then
        return nil
    end

    local info = Item.GetInfo(link)
    if type(info) ~= "table" then return nil end

    local normalized = {
        name = info.name,
        icon = info.texture,
        quality = info.quality,
        level = info.level,
        itemID = info.itemID,
        classID = info.classID,
        equipLoc = info.equipLoc,
        expansionID = info.expansionID,
    }

    for key, value in pairs(normalized) do
        if IsSecretValue(value) then
            normalized[key] = nil
        end
    end

    return normalized
end

local function GetQualityID(name, fallback)
    local itemQuality = _G.Enum and _G.Enum.ItemQuality
    if itemQuality and itemQuality[name] ~= nil then
        return itemQuality[name]
    end
    return fallback
end

local TRACK_QUALITY = {
    myth = GetQualityID("Legendary", 5),
    hero = GetQualityID("Epic", 4),
    champion = GetQualityID("Rare", 3),
    veteran = GetQualityID("Uncommon", 2),
    adventurer = GetQualityID("Common", 1),
    explorer = GetQualityID("Poor", 0),
}

local SOCKET_ADDABLE_MIN_TRACK_MAX_LEVEL = {
    [TRACK_QUALITY.adventurer] = 282,
    [TRACK_QUALITY.veteran] = 295,
    [TRACK_QUALITY.champion] = 308,
    [TRACK_QUALITY.hero] = 321,
    [TRACK_QUALITY.myth] = 334,
}

local TRACK_QUALITY_BY_STRING_ID = {
    [972] = TRACK_QUALITY.veteran,
    [973] = TRACK_QUALITY.champion,
    [974] = TRACK_QUALITY.hero,
    [975] = TRACK_QUALITY.myth,
}

local TRACK_QUALITY_RULES = {
    { quality = TRACK_QUALITY.myth, names = { "mythic", "myth", "神话", "神話" } },
    { quality = TRACK_QUALITY.hero, names = { "hero", "英雄" } },
    { quality = TRACK_QUALITY.champion, names = { "champion", "勇士" } },
    { quality = TRACK_QUALITY.veteran, names = { "veteran", "老兵", "精兵" } },
    { quality = TRACK_QUALITY.adventurer, names = { "adventurer", "冒险者", "冒險者" } },
    { quality = TRACK_QUALITY.explorer, names = { "explorer", "探险者", "探險者" } },
}

local function ResolveTrackQuality(trackString, trackStringID)
    if type(trackStringID) == "number" and not IsSecretValue(trackStringID) then
        local quality = TRACK_QUALITY_BY_STRING_ID[trackStringID]
        if quality ~= nil then return quality end
    end
    if type(trackString) ~= "string" or IsSecretValue(trackString) then return nil end

    local normalized = string.lower(trackString)
    for _, rule in ipairs(TRACK_QUALITY_RULES) do
        for _, name in ipairs(rule.names) do
            if string.find(normalized, name, 1, true) then
                return rule.quality
            end
        end
    end
end

local function NormalizeItemUpgradeInfo(itemInfo)
    local cItem = _G.C_Item
    if not cItem or type(cItem.GetItemUpgradeInfo) ~= "function" then
        return nil
    end

    local info, ok = SafeCall(cItem.GetItemUpgradeInfo, itemInfo)
    if not ok or type(info) ~= "table" then return nil end

    local normalized = {
        currentLevel = info.currentLevel,
        maxLevel = info.maxLevel,
        maxItemLevel = info.maxItemLevel,
        trackString = info.trackString,
        trackStringID = info.trackStringID,
    }
    local secret = ContainsSecretValue(normalized)
    for key, value in pairs(normalized) do
        if IsSecretValue(value) then normalized[key] = nil end
    end

    if type(normalized.currentLevel) ~= "number"
        or normalized.currentLevel <= 0
        or type(normalized.maxLevel) ~= "number"
        or normalized.maxLevel <= 0
    then
        return nil
    end

    normalized.available = true
    normalized.secret = secret
    normalized.quality = ResolveTrackQuality(normalized.trackString, normalized.trackStringID)
    return normalized
end

local function ReadRawItemStats(link)
    local cItem = _G.C_Item
    if not cItem or type(cItem.GetItemStats) ~= "function" or not link then
        return nil, "unsupported"
    end

    local stats, ok = SafeCall(cItem.GetItemStats, link)
    if not ok or stats == nil then return nil, "pending" end
    if IsSecretValue(stats) then return nil, "secret" end
    if type(stats) ~= "table" then return nil, "unsupported" end
    return stats, "ready"
end

local function ReadTooltipData(unit, slotID, link)
    local tooltipInfo = _G.C_TooltipInfo
    if YUI.IsWrath and (not tooltipInfo or type(tooltipInfo.GetInventoryItem) ~= "function") then
        local data = ReadLegacySlotTooltip(unit, slotID, link)
        return data, data and "ready" or "pending"
    end
    if not tooltipInfo then return nil, "unsupported" end

    local data, ok
    if unit and slotID and type(tooltipInfo.GetInventoryItem) == "function" then
        data, ok = SafeCall(tooltipInfo.GetInventoryItem, unit, slotID)
    elseif link and type(tooltipInfo.GetHyperlink) == "function" then
        data, ok = SafeCall(tooltipInfo.GetHyperlink, link)
    else
        return nil, "unsupported"
    end
    if not ok or data == nil then return nil, "pending" end
    if IsSecretValue(data) then return nil, "secret" end
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil, "pending"
    end

    local tooltipUtil = _G.TooltipUtil
    if tooltipUtil and type(tooltipUtil.SurfaceArgs) == "function" then
        pcall(tooltipUtil.SurfaceArgs, data)
    end
    return data, "ready"
end

local function ReadTooltipItemStats(data, rawStats)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil, "pending"
    end

    local stats = {}
    for lineIndex = 1, #data.lines do
        local line = data.lines[lineIndex]
        local text = type(line) == "table" and line.leftText or nil
        if IsSecretValue(text) then return nil, "secret" end
        if type(text) == "string" then
            local compact = string.gsub(text, "[,%s]", "")
            for ruleIndex = 1, #ITEM_SECONDARY_STAT_RULES do
                local rule = ITEM_SECONDARY_STAT_RULES[ruleIndex]
                local label = _G[rule.key]
                if type(label) == "string" and label ~= "" then
                    label = string.gsub(label, "%s", "")
                    local labelStart = string.find(compact, label, 1, true)
                    local prefix = labelStart and string.sub(compact, 1, labelStart - 1) or nil
                    local value = prefix and string.match(prefix, "%+(%d+)$") or nil
                    value = value and tonumber(value) or nil
                    if value and value > 0 then
                        stats[rule.key] = (stats[rule.key] or 0) + value
                    end
                end
            end
        end
    end

    if type(rawStats) == "table" then
        for key, value in pairs(rawStats) do
            if type(key) == "string" and string.find(key, EMPTY_SOCKET_PREFIX, 1, true) == 1 then
                stats[key] = value
            end
        end
    end
    return stats, "ready"
end

local function ReadItemStats(unit, slotID, link)
    local tooltipData, tooltipState = ReadTooltipData(unit, slotID, link)
    if tooltipState ~= "ready" then return nil, tooltipState, tooltipData end

    local rawStats, rawState = ReadRawItemStats(link)
    if rawState == "secret" then return nil, "secret", tooltipData end
    if YUI.IsForever then
        if ContainsSecretValue(rawStats) then return nil, "secret", tooltipData end
        return rawStats, rawState, tooltipData
    end
    local stats, state = ReadTooltipItemStats(tooltipData, rawStats)
    return stats, state, tooltipData
end

local function ReadCraftedQuality(link)
    local tradeSkill = _G.C_TradeSkillUI
    if not tradeSkill
        or type(tradeSkill.GetItemCraftedQualityByItemInfo) ~= "function"
        or type(link) ~= "string"
        or not string.find(link, CRAFTED_QUALITY_ATLAS_PREFIX, 1, true)
    then
        return nil
    end

    local quality, ok = SafeCall(tradeSkill.GetItemCraftedQualityByItemInfo, link)
    if not ok or IsSecretValue(quality) or type(quality) ~= "number" or quality <= 0 then
        return nil
    end
    return quality
end

local function ReadSecondaryStats(stats, target)
    local records, pool = ResetRecordArray(target)
    if type(stats) ~= "table" then return records end

    local count = 0
    for index = 1, #ITEM_SECONDARY_STAT_RULES do
        local rule = ITEM_SECONDARY_STAT_RULES[index]
        local value = stats[rule.key]
        if type(value) == "number" and not IsSecretValue(value) and value > 0 then
            count = count + 1
            local record = AcquireRecord(records, pool, count)
            record.id = rule.id
            record.value = value
            record.priority = rule.priority
        end
    end

    for index = 2, count do
        local record = records[index]
        local insertAt = index
        while insertAt > 1 do
            local previous = records[insertAt - 1]
            if previous.value > record.value
                or (previous.value == record.value and previous.priority < record.priority)
            then
                break
            end
            records[insertAt] = previous
            insertAt = insertAt - 1
        end
        records[insertAt] = record
    end

    for index = count, 5, -1 do
        records[index] = nil
    end
    return records
end

local function ParseEnchantID(link)
    if type(link) ~= "string" or IsSecretValue(link) then return nil end
    local raw = string.match(link, "item:%-?%d+:([^:]*):")
    if raw == nil or raw == "" then return nil end
    local enchantID = tonumber(raw)
    if not enchantID or enchantID < 0 then return nil end
    return enchantID
end

local function IsEnchantableSlot(definition, itemInfo)
    local key = definition and definition.key
    -- Forever enchant eligibility is not inferred from Retail slot/season rules.
    if YUI.IsForever or YUI.IsWrath then return false end
    if not ENCHANTABLE_SLOT_KEYS[key] then return false end

    local itemQuality = _G.Enum and _G.Enum.ItemQuality
    local artifactQuality = itemQuality and itemQuality.Artifact or 6
    if itemInfo and itemInfo.quality == artifactQuality and WEAPON_SLOT_KEYS[key] then
        return false
    end

    if key == "offhand" then
        local itemClass = _G.Enum and _G.Enum.ItemClass
        local weaponClass = itemClass and itemClass.Weapon or 2
        return itemInfo and itemInfo.classID == weaponClass or false
    end

    return true
end

local function ReadPermanentEnchantState(unit, slotID, link, data)
    if not data then data = select(1, ReadTooltipData(unit, slotID, link)) end
    if not data then return nil end

    local lines = data.lines
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local lineTypes = _G.Enum and _G.Enum.TooltipDataLineType
    local permanentEnchantType = lineTypes and (
        lineTypes.ItemEnchantmentPermanent or lineTypes.ItemEnchant
    ) or 15
    for index = 1, #lines do
        local line = lines[index]
        local lineType = type(line) == "table" and line.type or nil
        if not IsSecretValue(lineType) and lineType == permanentEnchantType then
            return true
        end
    end
    return false
end

local function ReadSocketCounts(link, stats)
    local cItem = _G.C_Item
    local totalSockets, totalKnown = 0, false
    if cItem and type(cItem.GetItemNumSockets) == "function" then
        local value, ok = SafeCall(cItem.GetItemNumSockets, link)
        if ok and type(value) == "number" and not IsSecretValue(value) and value >= 0 then
            totalSockets = math.floor(value + 0.5)
            totalKnown = true
        end
    end

    if not totalKnown and type(stats) == "table" then
        for key, value in pairs(stats) do
            if type(key) == "string"
                and string.find(key, EMPTY_SOCKET_PREFIX, 1, true) == 1
                and type(value) == "number"
                and not IsSecretValue(value)
                and value > 0
            then
                totalSockets = totalSockets + math.floor(value + 0.5)
            end
        end
        totalKnown = true
    end

    if totalSockets == 0 then return 0, 0, 0, totalKnown end
    if not cItem then
        return totalSockets, 0, 0, false
    end

    local filledSockets = 0
    if type(cItem.GetItemGemID) == "function" then
        for index = 1, totalSockets do
            local gemID, ok = SafeCall(cItem.GetItemGemID, link, index)
            if not ok or IsSecretValue(gemID) then
                return totalSockets, filledSockets, 0, false
            end
            if type(gemID) == "number" and gemID > 0 then
                filledSockets = filledSockets + 1
            end
        end
    elseif type(cItem.GetItemGem) == "function" then
        for index = 1, totalSockets do
            local gemName, ok, gemLink = SafeCall(cItem.GetItemGem, link, index)
            if not ok then return totalSockets, filledSockets, 0, false end
            if not IsSecretValue(gemName)
                and not IsSecretValue(gemLink)
                and (gemName ~= nil or gemLink ~= nil)
            then
                filledSockets = filledSockets + 1
            end
        end
    else
        return totalSockets, 0, 0, false
    end
    return totalSockets, filledSockets, math.max(0, totalSockets - filledSockets), true
end

local function ReadAddedSocketCount(link)
    local cItem = _G.C_Item
    if not cItem or type(cItem.GetItemNumAddedSockets) ~= "function" then return nil end
    local value, ok = SafeCall(cItem.GetItemNumAddedSockets, link)
    if not ok or type(value) ~= "number" or IsSecretValue(value) or value < 0 then
        return nil
    end
    return math.floor(value + 0.5)
end

local function IsCurrentSeasonSocketCandidate(itemInfo, upgrade, craftedQuality)
    if type(itemInfo) ~= "table"
        or type(itemInfo.level) ~= "number"
        or itemInfo.level < SOCKET_ADDABLE_MIN_ITEM_LEVEL
    then
        return false
    end

    if type(upgrade) == "table" then
        local minimumMaxLevel = SOCKET_ADDABLE_MIN_TRACK_MAX_LEVEL[upgrade.quality]
        if type(minimumMaxLevel) == "number" then
            return type(upgrade.maxItemLevel) == "number"
                and upgrade.maxItemLevel >= minimumMaxLevel
        end
    end

    return type(craftedQuality) == "number"
        and craftedQuality > 0
        and itemInfo.level >= SOCKET_ADDABLE_MIN_CRAFTED_ITEM_LEVEL
end

local function ReadAddableSocketCount(
    definition,
    itemInfo,
    upgrade,
    craftedQuality,
    totalSockets,
    addedSockets,
    socketKnown
)
    local key = definition and definition.key
    if not YUI.IsRetail
        or not SOCKET_ADDABLE_SLOT_KEYS[key]
        or type(itemInfo) ~= "table"
        or type(itemInfo.expansionID) ~= "number"
        or not IsCurrentSeasonSocketCandidate(itemInfo, upgrade, craftedQuality)
        or socketKnown ~= true
        or totalSockets > 0
        or (type(addedSockets) == "number" and addedSockets > 0)
    then
        return 0
    end

    local currentExpansion
    if type(GetExpansionLevel) == "function" then
        local value, ok = SafeCall(GetExpansionLevel)
        if ok and type(value) == "number" and not IsSecretValue(value) then
            currentExpansion = value
        end
    end
    currentExpansion = currentExpansion or _G.LE_EXPANSION_LEVEL_CURRENT
    if type(currentExpansion) ~= "number" or itemInfo.expansionID ~= currentExpansion then
        return 0
    end
    return 1
end

local function ReadEnhancementStatus(
    unit,
    slotID,
    link,
    definition,
    itemInfo,
    stats,
    upgrade,
    craftedQuality,
    tooltipData,
    target
)
    target = target or {}
    ClearRecord(target)

    if not link or IsSecretValue(link) then return target end

    local enchantID = ParseEnchantID(link)
    local enchantable = IsEnchantableSlot(definition, itemInfo)
    local hasEnchant
    if enchantable then
        hasEnchant = ReadPermanentEnchantState(unit, slotID, link, tooltipData)
        if hasEnchant == nil and enchantID ~= nil then
            hasEnchant = enchantID > 0
        end
    end
    target.enchantable = enchantable
    target.enchantKnown = hasEnchant ~= nil
    target.enchantID = enchantID
    target.hasEnchant = hasEnchant
    target.missingEnchant = enchantable and hasEnchant == false or false

    local totalSockets, filledSockets, emptySockets, socketKnown = ReadSocketCounts(link, stats)
    local addedSockets = ReadAddedSocketCount(link)
    local addableSockets = ReadAddableSocketCount(
        definition,
        itemInfo,
        upgrade,
        craftedQuality,
        totalSockets,
        addedSockets,
        socketKnown
    )
    target.totalSockets = totalSockets
    target.filledSockets = filledSockets
    target.emptySockets = emptySockets
    target.addedSockets = addedSockets
    target.addableSockets = addableSockets
    target.socketKnown = socketKnown
    target.missing = target.missingEnchant or emptySockets > 0 or addableSockets > 0
    target.available = target.enchantKnown or socketKnown or type(stats) == "table"
    return target
end

local FOREVER_SUMMARY_RULES = {
    str = { "ITEM_MOD_STRENGTH_SHORT" },
    agi = { "ITEM_MOD_AGILITY_SHORT" },
    int = { "ITEM_MOD_INTELLECT_SHORT" },
    spell_power = { "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" },
    attack_power = { "ITEM_MOD_ATTACK_POWER_SHORT" },
    ranged_attack_power = { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT" },
    crit = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT" },
    haste = { "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_HASTE_MELEE_RATING_SHORT", "ITEM_MOD_HASTE_RANGED_RATING_SHORT", "ITEM_MOD_HASTE_SPELL_RATING_SHORT" },
    sta = { "ITEM_MOD_STAMINA_SHORT" },
    spirit = { "ITEM_MOD_SPIRIT_SHORT" },
    armor = { "RESISTANCE0_NAME", "ITEM_MOD_ARMOR_SHORT" },
    ap = { "ITEM_MOD_ATTACK_POWER_SHORT" },
    rap = { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" },
    healing = { "ITEM_MOD_SPELL_HEALING_DONE_SHORT" },
    mp5 = { "ITEM_MOD_MANA_REGENERATION_SHORT" },
    defense = { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" },
    block_value = { "ITEM_MOD_BLOCK_VALUE_SHORT" },
    expertise = { "ITEM_MOD_EXPERTISE_RATING_SHORT" },
    hit_melee = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT" },
    hit_ranged = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT" },
    hit_spell = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT" },
    crit_melee = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT" },
    crit_ranged = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT" },
    crit_spell = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT" },
    sp_holy = { "ITEM_MOD_HOLY_DAMAGE_DONE_SHORT" },
    sp_fire = { "ITEM_MOD_FIRE_DAMAGE_DONE_SHORT" },
    sp_frost = { "ITEM_MOD_FROST_DAMAGE_DONE_SHORT" },
    sp_shadow = { "ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT" },
    sp_arcane = { "ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT" },
    sp_nature = { "ITEM_MOD_NATURE_DAMAGE_DONE_SHORT" },
}
local FOREVER_ADDITIVE_SUMMARY = {
    rap = true, hit_melee = true, hit_ranged = true, hit_spell = true,
    crit_melee = true, crit_ranged = true, crit_spell = true,
}
local FOREVER_SCHOOL_SUMMARY_IDS = { "sp_holy", "sp_fire", "sp_frost", "sp_shadow", "sp_arcane", "sp_nature" }

local FOREVER_SUMMARY_PROFILES = {
    WARRIOR = { primary = { "str" }, power = { "attack_power" } },
    PALADIN = { primary = { "str", "int" }, power = { "spell_power", "attack_power" } },
    HUNTER = { primary = { "agi" }, power = { "ranged_attack_power" } },
    ROGUE = { primary = { "agi" }, power = { "attack_power" } },
    PRIEST = { primary = { "int" }, power = { "spell_power" } },
    SHAMAN = { primary = { "str", "int" }, power = { "spell_power", "attack_power" } },
    MAGE = { primary = { "int" }, power = { "spell_power" } },
    WARLOCK = { primary = { "int" }, power = { "spell_power" } },
    DRUID = { primary = { "str", "agi", "int" }, power = { "spell_power", "attack_power" } },
}

function PaperDoll.GetEquipmentSummaryProfile(classToken)
    if not YUI.IsForever or IsSecretValue(classToken) then return nil end
    return FOREVER_SUMMARY_PROFILES[classToken]
end

function PaperDoll.ReadEquipmentSlot(unit, definition, target)
    target = target or {}
    definition = definition or {}
    local slot = definition.slot or definition
    local slotID = slot.slotID or definition.slotID

    target.key = definition.key or target.key
    target.slotID = slotID
    target.link = nil
    target.itemID = nil
    target.icon = slot.texture
    target.quality = nil
    target.name = nil
    target.level = nil
    target.upgrade = nil
    target.secondaryStats = ResetRecordArray(target.secondaryStats)
    target.craftedQuality = nil
    target.statsKnown = false
    target.statsUnavailable = false
    target.statsSecret = false
    target.summaryStats = target.summaryStats or {}
    for key in pairs(target.summaryStats) do target.summaryStats[key] = nil end
    target.slotDisplay = nil
    target.enhancement = ReadEnhancementStatus(
        nil,
        nil,
        nil,
        definition,
        nil,
        nil,
        nil,
        nil,
        nil,
        target.enhancement
    )
    target.available = false
    target.pending = false
    target.secret = false

    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or not unit or not slotID then
        return target
    end

    local link
    if Item and type(Item.GetInventoryItemLink) == "function" then
        link = Item.GetInventoryItemLink(unit, slotID)
    elseif type(GetInventoryItemLink) == "function" then
        link = GetInventoryItemLink(unit, slotID)
    end

    if IsSecretValue(link) then
        target.secret = true
        return target
    end

    target.link = link
    if not link then
        return target
    end

    local itemID
    if Item and type(Item.GetInventoryItemID) == "function" then
        itemID = Item.GetInventoryItemID(unit, slotID)
    elseif type(GetInventoryItemID) == "function" then
        itemID = GetInventoryItemID(unit, slotID)
    end
    if not IsSecretValue(itemID) then
        target.itemID = itemID
    end

    local icon
    if Item and type(Item.GetInventoryItemTexture) == "function" then
        icon = Item.GetInventoryItemTexture(unit, slotID)
    elseif type(GetInventoryItemTexture) == "function" then
        icon = GetInventoryItemTexture(unit, slotID)
    end
    if not IsSecretValue(icon) then
        target.icon = icon or target.icon
    end

    local quality
    if Item and type(Item.GetInventoryItemQuality) == "function" then
        quality = Item.GetInventoryItemQuality(unit, slotID)
    elseif type(GetInventoryItemQuality) == "function" then
        quality = GetInventoryItemQuality(unit, slotID)
    end
    if not IsSecretValue(quality) then
        target.quality = quality
    end

    local info = NormalizeItemInfo(link)
    if info then
        target.name = info.name
        target.icon = info.icon or target.icon
        target.quality = target.quality or info.quality
        target.level = info.level
        target.itemID = target.itemID or info.itemID
    end

    target.upgrade = YUI.IsRetail and NormalizeItemUpgradeInfo(link) or nil
    if YUI.IsRetail and (not target.upgrade or target.upgrade.quality == nil) then
        target.craftedQuality = ReadCraftedQuality(link)
    end

    target.available = true
    target.pending = target.name == nil or not target.level or target.level <= 0
    if not target.pending then
        local itemStats, itemStatsState, tooltipData = ReadItemStats(unit, slotID, link)
        target.statsKnown = itemStatsState == "ready"
        target.statsUnavailable = itemStatsState == "unsupported"
        target.statsSecret = itemStatsState == "secret"
        target.pending = itemStatsState == "pending"
        if target.statsKnown then
            if YUI.IsForever then
                for id, keys in pairs(FOREVER_SUMMARY_RULES) do
                    local value = 0
                    for _, key in ipairs(keys) do
                        local amount = itemStats[key]
                        if type(amount) == "number" then
                            value = FOREVER_ADDITIVE_SUMMARY[id] and value + amount or math.max(value, amount)
                        end
                    end
                    target.summaryStats[id] = value
                end
                -- Generic spell power applies to every school; school-only bonuses stay separate.
                for _, id in ipairs(FOREVER_SCHOOL_SUMMARY_IDS) do
                    target.summaryStats[id] = target.summaryStats[id] + target.summaryStats.spell_power
                end
                -- Damage-only legacy modifiers must not become a healing bonus.
                local universalSpellPower = itemStats.ITEM_MOD_SPELL_POWER_SHORT
                if type(universalSpellPower) == "number" then
                    target.summaryStats.healing = math.max(target.summaryStats.healing, universalSpellPower)
                end
                target._slotDisplay = PaperDoll.ReadSlotDisplay(unit, slotID, link, target._slotDisplay, nil, tooltipData)
                target.slotDisplay = target._slotDisplay
            end
            target.secondaryStats = ReadSecondaryStats(itemStats, target.secondaryStats)
            target.enhancement = ReadEnhancementStatus(
                unit,
                slotID,
                link,
                definition,
                info,
                itemStats,
                target.upgrade,
                target.craftedQuality,
                tooltipData,
                target.enhancement
            )
        end
    end
    target.secret = target.statsSecret or ContainsSecretValue(target)
    return target
end

function PaperDoll.ReadEquipment(unit, target)
    target = target or {}
    target.unit = unit
    target.available = (YUI.IsRetail == true or YUI.IsForever == true or YUI.IsWrath == true) and type(unit) == "string"
    target.slots = target.slots or {}

    if not target.available then
        for index, definition in ipairs(SLOT_DEFINITIONS) do
            target.slots[index] = target.slots[index] or {}
            target.slots[index].key = definition.key
            target.slots[index].available = false
            target.slots[index].pending = false
            target.slots[index].secret = false
        end
        return target
    end

    for index, definition in ipairs(SLOT_DEFINITIONS) do
        target.slots[index] = PaperDoll.ReadEquipmentSlot(
            unit,
            definition,
            target.slots[index]
        )
    end

    return target
end

function PaperDoll.ReadEquipmentSummaryTotals(equipment, target)
    target = target or {}
    target.values = target.values or {}
    for id in pairs(FOREVER_SUMMARY_RULES) do target.values[id] = nil end
    target.complete, target.pending, target.available = false, false, false
    if not YUI.IsForever or type(equipment) ~= "table" or not equipment.available then return target end
    local unavailable = false
    for _, slot in ipairs(equipment.slots or {}) do
        if slot.secret or slot.statsSecret or slot.statsUnavailable then
            unavailable = true
        elseif slot.available then
            if slot.pending then target.pending = true
            elseif not slot.statsKnown or not slot.summaryStats then unavailable = true end
        end
    end
    if unavailable or target.pending then return target end
    for id in pairs(FOREVER_SUMMARY_RULES) do
        local total, known = 0, true
        for _, slot in ipairs(equipment.slots or {}) do
            if slot.available then
                local value = slot.summaryStats[id]
                if IsSecretValue(value) or type(value) ~= "number" then known = false
                else total = total + value end
            end
        end
        if known then target.values[id] = total end
    end
    target.complete, target.available = true, true
    return target
end

function PaperDoll.ReadEquipmentSecondaryTotals(equipment, target)
    target = target or {}
    target.values = target.values or {}
    for index = 1, #EQUIPMENT_SECONDARY_STAT_IDS do
        target.values[EQUIPMENT_SECONDARY_STAT_IDS[index]] = nil
    end
    target.available = false
    target.complete = false
    target.pending = false
    target.secret = false

    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or type(equipment) ~= "table"
        or equipment.available ~= true or type(equipment.slots) ~= "table"
    then
        return target
    end

    local crit, haste, mastery, versatility = 0, 0, 0, 0
    local unavailable = false
    for index = 1, #SLOT_DEFINITIONS do
        local slot = equipment.slots[index]
        if type(slot) == "table" and (slot.secret == true or slot.statsSecret == true) then
            target.secret = true
        elseif type(slot) == "table" and slot.available == true then
            if slot.pending == true or slot.statsKnown ~= true then
                if slot.statsUnavailable == true then
                    unavailable = true
                else
                    target.pending = true
                end
            else
                for statIndex = 1, #(slot.secondaryStats or {}) do
                    local record = slot.secondaryStats[statIndex]
                    local value = type(record) == "table" and record.value or nil
                    if type(value) == "number" and not IsSecretValue(value) then
                        if record.id == "crit" then
                            crit = crit + value
                        elseif record.id == "haste" then
                            haste = haste + value
                        elseif record.id == EQUIPMENT_SECONDARY_STAT_IDS[3] then
                            mastery = mastery + value
                        elseif record.id == EQUIPMENT_SECONDARY_STAT_IDS[4] then
                            versatility = versatility + value
                        end
                    elseif IsSecretValue(value) then
                        target.secret = true
                    end
                end
            end
        end
    end

    target.available = not unavailable and not target.secret
    target.complete = target.available and not target.pending
    if target.complete then
        target.values.crit = crit
        target.values.haste = haste
        target.values[EQUIPMENT_SECONDARY_STAT_IDS[3]] = mastery
        target.values[EQUIPMENT_SECONDARY_STAT_IDS[4]] = versatility
    end
    return target
end

function PaperDoll.RequestItemData(itemID)
    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or not itemID or not Item then return false end
    if type(Item.RequestLoadDataByID) ~= "function" then return false end
    local ok = pcall(Item.RequestLoadDataByID, itemID)
    return ok == true
end

function PaperDoll.ReadAverageItemLevel(unit)
    unit = unit or "player"
    if unit == "player" and type(GetAverageItemLevel) == "function" then
        local ok, overall, equipped, pvp = pcall(GetAverageItemLevel)
        if ok then
            local overallSecret = IsSecretValue(overall)
            local equippedSecret = IsSecretValue(equipped)
            return {
                available = overallSecret or equippedSecret or overall ~= nil or equipped ~= nil,
                overall = overall,
                equipped = equipped,
                pvp = pvp,
                secret = overallSecret or equippedSecret or IsSecretValue(pvp),
            }
        end
    end

    local paperDollInfo = _G.C_PaperDollInfo
    if paperDollInfo and type(paperDollInfo.GetInspectItemLevel) == "function" then
        local value, ok = SafeCall(paperDollInfo.GetInspectItemLevel, unit)
        if ok then
            local secret = IsSecretValue(value)
            return {
                available = secret or value ~= nil,
                equipped = value,
                secret = secret,
            }
        end
    end

    return { available = false, reason = "unavailable" }
end

local CR_VERSATILITY = 29
local STAT_DEFINITIONS = {
    { id = "ilvl", category = "summary", percent = false },
    { id = "str", category = "primary", percent = false },
    { id = "agi", category = "primary", percent = false },
    { id = "int", category = "primary", percent = false },
    { id = "sta", category = "primary", percent = false },
    { id = "crit", category = "secondary", percent = true },
    { id = "haste", category = "secondary", percent = true },
    { id = "mastery", category = "secondary", percent = true },
    { id = "versatility", category = "secondary", percent = true },
    { id = "armor", category = "defense", percent = false },
    { id = "dodge", category = "defense", percent = true },
    { id = "parry", category = "defense", percent = true },
    { id = "block", category = "defense", percent = true },
    { id = "stagger", category = "defense", percent = true },
}

if YUI.IsForever or YUI.IsWrath then
    local definitions = {}
    for _, definition in ipairs(STAT_DEFINITIONS) do
        if definition.id ~= "mastery" and definition.id ~= "versatility" and definition.id ~= "stagger" then
            definitions[#definitions + 1] = definition
        end
    end
    definitions[#definitions + 1] = { id = "spirit", category = "primary", percent = false }
    definitions[#definitions + 1] = { id = "hit", category = "secondary", percent = true }
    definitions[#definitions + 1] = { id = "expertise", category = "secondary", percent = true }
    definitions[#definitions + 1] = { id = "attack_power", category = "other", percent = false }
    definitions[#definitions + 1] = { id = "spell_power", category = "other", percent = false }
    definitions[#definitions + 1] = { id = "manaregen", category = "other", percent = false }
    STAT_DEFINITIONS = definitions
end

local STAT_BY_ID = {}
for _, definition in ipairs(STAT_DEFINITIONS) do
    STAT_BY_ID[definition.id] = definition
end

function PaperDoll.GetStatDefinitions()
    return STAT_DEFINITIONS
end

local function ReadUnitStat(index, unit)
    if type(UnitStat) ~= "function" then return nil end
    local _, value = UnitStat(unit or "player", index)
    return value
end

local function ReadVersatility(unit)
    unit = unit or "player"
    if unit ~= "player" then return nil end

    local hasReader = type(GetCombatRatingBonus) == "function"
        or type(GetVersatilityBonus) == "function"
    if not hasReader then return nil end

    local bonus = type(GetCombatRatingBonus) == "function"
        and GetCombatRatingBonus(CR_VERSATILITY) or 0
    local bonusAgainst = type(GetVersatilityBonus) == "function"
        and GetVersatilityBonus(CR_VERSATILITY) or 0
    if IsSecretValue(bonus) or IsSecretValue(bonusAgainst) then
        return {
            isSecretCombo = true,
            v1 = bonus,
            v2 = bonusAgainst,
        }
    end
    if type(bonus) ~= "number" or type(bonusAgainst) ~= "number" then
        return nil
    end
    return bonus + bonusAgainst
end

local function ReadStagger(unit)
    unit = unit or "player"
    if type(UnitClass) == "function" then
        local _, classToken = UnitClass(unit)
        if classToken ~= "MONK" then return 0 end
    end

    local paperDollInfo = _G.C_PaperDollInfo
    if paperDollInfo and type(paperDollInfo.GetStaggerPercentage) == "function" then
        local value, ok = SafeCall(paperDollInfo.GetStaggerPercentage, unit)
        if ok and value ~= nil then return value end
    end

    if type(UnitStagger) == "function" and type(UnitHealthMax) == "function" then
        local stagger = UnitStagger(unit)
        local maximum = UnitHealthMax(unit)
        if stagger == nil or maximum == nil then return nil end
        if IsSecretValue(stagger) or IsSecretValue(maximum) then
            return stagger
        end
        if maximum > 0 then
            return stagger / maximum * 100
        end
    end

    return unit == "player" and 0 or nil
end

local STAT_READERS = {
    ilvl = function(unit)
        local info = PaperDoll.ReadAverageItemLevel(unit or "player")
        return info and info.available and (info.equipped or info.overall) or nil
    end,
    str = function(unit) return ReadUnitStat(1, unit) end,
    agi = function(unit) return ReadUnitStat(2, unit) end,
    int = function(unit) return ReadUnitStat(4, unit) end,
    sta = function(unit) return ReadUnitStat(3, unit) end,
    crit = function(unit)
        if unit ~= "player" then return nil end
        if type(GetCritChance) == "function" then return GetCritChance() end
        return nil
    end,
    haste = function(unit)
        if unit ~= "player" then return nil end
        if type(GetHaste) == "function" then return GetHaste() end
        return nil
    end,
    mastery = function(unit)
        if unit ~= "player" then return nil end
        if type(GetMasteryEffect) == "function" then return GetMasteryEffect() end
        return nil
    end,
    versatility = ReadVersatility,
    armor = function(unit)
        if type(UnitArmor) == "function" then
            local _, effective = UnitArmor(unit or "player")
            return effective
        end
        return nil
    end,
    dodge = function(unit)
        if unit == "player" and type(GetDodgeChance) == "function" then
            return GetDodgeChance()
        end
        if type(UnitDodgeChance) == "function" then return UnitDodgeChance(unit) end
        return nil
    end,
    parry = function(unit)
        if unit == "player" and type(GetParryChance) == "function" then
            return GetParryChance()
        end
        if type(UnitParryChance) == "function" then return UnitParryChance(unit) end
        return nil
    end,
    block = function(unit)
        if unit == "player" and type(GetBlockChance) == "function" then
            return GetBlockChance()
        end
        if type(UnitBlockChance) == "function" then return UnitBlockChance(unit) end
        return nil
    end,
    stagger = ReadStagger,
}

if YUI.IsForever then
    -- Match Camelot's native summary without doing arithmetic on restricted values.
    local function PublicNumber(callback, ...)
        local value, ok = SafeCall(callback, ...)
        if not ok or IsSecretValue(value) or type(value) ~= "number" then return nil end
        return value
    end
    local function Maximum(a, b, c)
        if a == nil or b == nil or c == nil then return nil end
        return math.max(a, b, c)
    end
    local function Hit(rating, modifier)
        if rating == nil then return nil end
        local bonus, extra = PublicNumber(GetCombatRatingBonus, rating), PublicNumber(modifier)
        if bonus == nil or extra == nil then return nil end
        return bonus + extra
    end
    STAT_READERS.attack_power = function(unit)
        local base, ok, positive, negative = SafeCall(UnitAttackPower, unit)
        if not ok or IsSecretValue(base) or IsSecretValue(positive) or IsSecretValue(negative)
            or type(base) ~= "number" or type(positive) ~= "number" or type(negative) ~= "number" then return nil end
        return base + positive + negative
    end
    STAT_READERS.spell_power = function(unit)
        if unit ~= "player" then return nil end
        local maximum = 0
        for school = 2, 7 do
            local value = PublicNumber(GetSpellBonusDamage, school)
            if value == nil then return nil end
            maximum = math.max(maximum, value)
        end
        return maximum
    end
    STAT_READERS.manaregen = function(unit)
        if unit ~= "player" then return nil end
        local base, ok, casting = SafeCall(GetManaRegen)
        if not ok or IsSecretValue(casting) or type(casting) ~= "number" then return nil end
        return casting * 5
    end
    STAT_READERS.spirit = function(unit) return ReadUnitStat(5, unit) end
    STAT_READERS.crit = function(unit)
        if unit ~= "player" then return nil end
        return Maximum(PublicNumber(GetCritChance), PublicNumber(GetRangedCritChance), PublicNumber(GetSpellCritChance))
    end
    STAT_READERS.haste = function(unit)
        if unit ~= "player" then return nil end
        local ranged, ok, ammo = SafeCall(GetRangedHaste)
        if not ok or IsSecretValue(ranged) or IsSecretValue(ammo)
            or type(ranged) ~= "number" or type(ammo) ~= "number" then return nil end
        return Maximum(PublicNumber(GetMeleeHaste), ranged + ammo, PublicNumber(UnitSpellHaste, unit))
    end
    STAT_READERS.hit = function(unit)
        if unit ~= "player" then return nil end
        return Maximum(Hit(CR_HIT_MELEE, GetHitModifier), Hit(CR_HIT_RANGED, GetRangedHitModifier), Hit(CR_HIT_SPELL, GetSpellHitModifier))
    end
    STAT_READERS.expertise = function(unit)
        if unit ~= "player" then return nil end
        local melee, ok, offhand, ranged = SafeCall(GetExpertise)
        if not ok or IsSecretValue(melee) or IsSecretValue(offhand) or IsSecretValue(ranged)
            or type(melee) ~= "number" or type(offhand) ~= "number" or type(ranged) ~= "number" then return nil end
        return Maximum(melee, offhand, ranged)
    end
end

if YUI.IsForever then
    -- Forever 1.60.1.70938, wow-ui-source @ bebcb6bf309cf41b41bd74f8ca651e6a105b2676:
    -- Camelot/PaperDollFrameStats.lua:171-209, 341-451, 519-678, 681-719;
    -- Camelot/PaperDollFrame.lua:611-706, 868-904, 1231-1255;
    -- UnitDocumentation.lua:682-697 (main/off/ranged attack speeds).
    -- This reader is separate from STAT_READERS: legacy summaries keep their semantics.
    local function Restriction(value)
        -- The native predicate is checked directly so a failed check stays unavailable.
        local security = (YUI.API and YUI.API.Security) or Security
        local predicate = type(issecretvalue) == "function" and issecretvalue
            or (security and security.IsSecretValue)
        if type(predicate) == "function" then
            local ok, secret = pcall(predicate, value)
            if ok and type(secret) == "boolean" then return secret end
            return nil
        end
        return false
    end

    local function IsPublic(value)
        return Restriction(value) == false
    end

    local function Number(value)
        local restricted = Restriction(value)
        if restricted == true then return nil, true end
        if restricted ~= false or type(value) ~= "number" then return nil end
        return value
    end

    -- Return the declared number unchanged for the display path.
    local function ReadNumber(callback, index, ...)
        if type(callback) ~= "function" then return nil end
        return (select(index, callback(...)))
    end

    local function Sum(first, second)
        local left, leftRestricted = Number(first)
        local right, rightRestricted = Number(second)
        if (left == nil and not leftRestricted) or (right == nil and not rightRestricted) then return nil end
        if leftRestricted or rightRestricted then return nil, "restricted" end
        return left + right
    end

    local function SumTwo(callback, ...)
        if type(callback) ~= "function" then return nil end
        return Sum(callback(...))
    end

    local function AttackPower(callback, unit)
        if type(callback) ~= "function" then return nil end
        local base, positive, negative = callback(unit)
        local subtotal, mode = Sum(base, positive)
        if subtotal == nil then return nil, mode end
        return Sum(subtotal, negative)
    end

    local function Hit(rating, modifier)
        rating = Number(rating)
        if rating == nil then return nil end
        return Sum(ReadNumber(GetCombatRatingBonus, 1, rating), ReadNumber(modifier, 1))
    end

    local function ManaRegen(index)
        local raw = ReadNumber(GetManaRegen, index)
        local value, restricted = Number(raw)
        if restricted then return raw, "per_second" end
        if value ~= nil then return value * 5 end
    end

    -- Forever 1.60.1.71139: Camelot/PaperDollFrame.lua:1074-1102 takes the
    -- minimum of the six magical schools (Lua indices 2 through 7).
    local function SpellPower()
        if type(GetSpellBonusDamage) ~= "function" then return nil end
        local minimum
        for school = 2, 7 do
            local value, restricted = Number(GetSpellBonusDamage(school))
            if restricted then return nil, "restricted" end
            if value == nil then return nil end
            minimum = minimum and math.min(minimum, value) or value
        end
        return minimum
    end

    local readers = {
        str = function(unit) return ReadNumber(UnitStat, 2, unit, 1) end,
        agi = function(unit) return ReadNumber(UnitStat, 2, unit, 2) end,
        sta = function(unit) return ReadNumber(UnitStat, 2, unit, 3) end,
        int = function(unit) return ReadNumber(UnitStat, 2, unit, 4) end,
        spirit = function(unit) return ReadNumber(UnitStat, 2, unit, 5) end,
        ap = function(unit) return AttackPower(UnitAttackPower, unit) end,
        rap = function(unit) return AttackPower(UnitRangedAttackPower, unit) end,
        healing = function() return ReadNumber(GetSpellBonusHealing, 1) end,
        sp_all = SpellPower,
        sp_holy = function() return ReadNumber(GetSpellBonusDamage, 1, 2) end,
        sp_fire = function() return ReadNumber(GetSpellBonusDamage, 1, 3) end,
        sp_nature = function() return ReadNumber(GetSpellBonusDamage, 1, 4) end,
        sp_frost = function() return ReadNumber(GetSpellBonusDamage, 1, 5) end,
        sp_shadow = function() return ReadNumber(GetSpellBonusDamage, 1, 6) end,
        sp_arcane = function() return ReadNumber(GetSpellBonusDamage, 1, 7) end,
        hit_melee = function() return Hit(CR_HIT_MELEE, GetHitModifier) end,
        hit_offhand = function() return Hit(CR_HIT_MELEE, GetOffhandHitModifier) end,
        hit_ranged = function() return Hit(CR_HIT_RANGED, GetRangedHitModifier) end,
        hit_spell = function() return Hit(CR_HIT_SPELL, GetSpellHitModifier) end,
        crit_melee = function() return ReadNumber(GetCritChance, 1) end,
        crit_ranged = function() return ReadNumber(GetRangedCritChance, 1) end,
        crit_spell = function() return ReadNumber(GetSpellCritChance, 1) end,
        haste_melee = function() return ReadNumber(GetMeleeHaste, 1) end,
        haste_ranged = function() return SumTwo(GetRangedHaste) end,
        haste_spell = function(unit) return ReadNumber(UnitSpellHaste, 1, unit) end,
        expertise = function() return ReadNumber(GetExpertise, 1) end,
        expertise_off = function() return ReadNumber(GetExpertise, 2) end,
        hp = function(unit) return ReadNumber(UnitHealthMax, 1, unit) end,
        mana = function(unit) return ReadNumber(UnitPowerMax, 1, unit, 0) end,
        armor = function(unit) return ReadNumber(UnitArmor, 2, unit) end,
        defense = function(unit)
            local value, mode = SumTwo(UnitDefenseSkill, unit)
            if value == nil then return nil, mode end
            return math.max(0, value)
        end,
        dodge = function() return ReadNumber(GetDodgeChance, 1) end,
        parry = function() return ReadNumber(GetParryChance, 1) end,
        block = function() return ReadNumber(GetBlockChance, 1) end,
        block_value = function() return ReadNumber(GetShieldBlock, 1) end,
        -- UnitResistance takes zero-based Damageclass values, unlike GetSpellBonusDamage.
        -- Its third result is the effective resistance used by the native character pane.
        res_arcane = function(unit) return ReadNumber(UnitResistance, 3, unit, 6) end,
        res_fire = function(unit) return ReadNumber(UnitResistance, 3, unit, 2) end,
        res_frost = function(unit) return ReadNumber(UnitResistance, 3, unit, 4) end,
        res_nature = function(unit) return ReadNumber(UnitResistance, 3, unit, 3) end,
        res_shadow = function(unit) return ReadNumber(UnitResistance, 3, unit, 5) end,
        regen_cast = function() return ManaRegen(2) end,
        regen_idle = function() return ManaRegen(1) end,
        piercing = function() return ReadNumber(GetSpellPenetration, 1) end,
        armorpen = function() return ReadNumber(GetArmorPenetration, 1) end,
        main_speed = function(unit) return ReadNumber(UnitAttackSpeed, 1, unit) end,
        off_speed = function(unit) return ReadNumber(UnitAttackSpeed, 2, unit) end,
        ranged_speed = function(unit) return ReadNumber(UnitAttackSpeed, 3, unit) end,
        -- Raw damage bounds, without display rounding, clamping or DPS conversion.
        main_damage_min = function(unit) return ReadNumber(UnitDamage, 1, unit) end,
        main_damage_max = function(unit) return ReadNumber(UnitDamage, 2, unit) end,
        off_damage_min = function(unit) return ReadNumber(UnitDamage, 3, unit) end,
        off_damage_max = function(unit) return ReadNumber(UnitDamage, 4, unit) end,
        ranged_damage_min = function(unit) return ReadNumber(UnitRangedDamage, 2, unit) end,
        ranged_damage_max = function(unit) return ReadNumber(UnitRangedDamage, 3, unit) end,
    }

    local unitReaders = {
        str = true, agi = true, sta = true, int = true, spirit = true,
        ap = true, rap = true, hp = true, mana = true, armor = true, defense = true,
        res_arcane = true, res_fire = true, res_frost = true, res_nature = true, res_shadow = true,
        haste_spell = true, main_speed = true, off_speed = true, ranged_speed = true,
        main_damage_min = true, main_damage_max = true, off_damage_min = true, off_damage_max = true,
        ranged_damage_min = true, ranged_damage_max = true,
    }

    local weaponSkills = {
        Sword1H = 43, Axe1H = 44, Bows = 45, Guns = 46, Mace1H = 54,
        Sword2H = 55, Staff = 136, Mace2H = 160, Axe2H = 172, Dagger = 173,
        Thrown = 176, Crossbow = 226, Wand = 228, Polearm = 229, Unarmed = 162,
    }

    local function WeaponSkill(slot, field)
        local form = Number(ReadNumber(GetShapeshiftForm, 1))
        if form == nil or type(UnitClass) ~= "function" then return nil end
        local _, class = UnitClass("player")
        if not IsPublic(class) or type(class) ~= "string" then return nil end
        local skillID
        if form ~= 0 and class == "DRUID" then
            skillID = 3014
        else
            if type(GetInventoryItemID) ~= "function" then return nil end
            local itemID = GetInventoryItemID("player", slot)
            if not IsPublic(itemID) then return nil end
            if itemID == nil then
                -- An empty main hand uses the native unarmed skill. Other empty slots have none.
                if slot ~= 16 then return nil end
                skillID = 162
            else
                if Number(itemID) == nil then return nil end
                local itemAPI = _G.C_Item
                if not itemAPI or type(itemAPI.GetItemInfoInstant) ~= "function" then return nil end
                local _, _, _, _, _, classID, subclassID = itemAPI.GetItemInfoInstant(itemID)
                classID, subclassID = Number(classID), Number(subclassID)
                if classID == nil or subclassID == nil then return nil end
                local enums = _G.Enum
                local weaponClass = enums and enums.ItemClass and Number(enums.ItemClass.Weapon)
                local subclasses = enums and enums.ItemWeaponSubclass
                if weaponClass == nil or classID ~= weaponClass or not subclasses then return nil end
                for name, id in pairs(weaponSkills) do
                    local subclass = Number(subclasses[name])
                    if subclass ~= nil and subclassID == subclass then
                        skillID = id
                        break
                    end
                end
            end
        end
        local skillAPI = _G.C_SkillInfo
        if not skillID or not skillAPI or type(skillAPI.GetSkillLineInfoByID) ~= "function" then return nil end
        local info = skillAPI.GetSkillLineInfoByID(skillID)
        if not IsPublic(info) or type(info) ~= "table" then return nil end
        return info[field]
    end

    -- Each skill field remains numeric/nil, rather than returning a tooltip or a table.
    for prefix, slot in pairs({ main = 16, off = 17, ranged = 18 }) do
        for suffix, field in pairs({ rank = "rank", modifier = "modifier", max = "maxRank" }) do
            local weaponSlot, skillField = slot, field
            readers[prefix .. "_skill_" .. suffix] = function() return WeaponSkill(weaponSlot, skillField) end
        end
    end

    -- Public numbers by default; percentages are percentage points, regen is mana per 5 seconds.
    -- The opt-in display path returns raw values with "secret" or "per_second" for native
    -- formatting, or nil with "restricted" when the total requires Lua arithmetic.
    -- Global player APIs are never reused for another unit.
    -- No events, caches or result tables are created by this on-demand reader.
    function PaperDoll.ReadForeverStat(id, unit, forDisplay)
        if not IsPublic(id) or type(id) ~= "string" or not IsPublic(unit) then return nil end
        if unit == nil then unit = "player" end
        if type(unit) ~= "string" or unit == "" then return nil end
        local reader = readers[id]
        if not reader or (unit ~= "player" and not unitReaders[id]) then return nil end
        local value, ok, mode = SafeCall(reader, unit)
        if not ok then return nil end
        local numeric, restricted = Number(value)
        if forDisplay then
            if restricted then return value, mode or "secret" end
            return numeric, mode
        end
        return numeric
    end
end

function PaperDoll.ReadStatRecord(id, unit, target)
    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or type(unit) ~= "string" then
        return nil
    end

    local definition = STAT_BY_ID[id]
    local reader = STAT_READERS[id]
    if not definition or not reader then return nil end

    local value, ok = SafeCall(reader, unit)
    if not ok or (not IsSecretValue(value) and value == nil) then return nil end

    target = target or {}
    target.id = id
    target.value = value
    target.percent = definition.percent == true
    target.category = definition.category
    target.secret = ContainsSecretValue(value)
    return target
end

function PaperDoll.ReadStat(id, unit)
    unit = unit or "player"
    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or type(unit) ~= "string" then
        return nil
    end

    local reader = STAT_READERS[id]
    if not STAT_BY_ID[id] or not reader then return nil end
    local value, ok = SafeCall(reader, unit)
    if ok then return value end
    return nil
end

function PaperDoll.ReadCurrentStats(unit, target)
    target = target or {}
    target.unit = unit or "player"
    target.values = target.values or {}

    if not (YUI.IsRetail or YUI.IsForever or YUI.IsWrath) or type(target.unit) ~= "string" then
        target.available = false
        target.reason = "unsupported"
        return target
    end

    local available = false
    for _, definition in ipairs(STAT_DEFINITIONS) do
        local record = PaperDoll.ReadStatRecord(
            definition.id,
            target.unit,
            target.values[definition.id]
        )
        target.values[definition.id] = record
        if record and definition.category ~= "summary" then
            available = true
        end
    end
    target.available = available
    target.reason = available and nil or "unavailable"
    return target
end

YUI.WOW_API.GetPaperDollSlotDefinitions = PaperDoll.GetSlotDefinitions
YUI.WOW_API.ReadPaperDollEquipment = PaperDoll.ReadEquipment
YUI.WOW_API.ReadPaperDollStats = PaperDoll.ReadCurrentStats
