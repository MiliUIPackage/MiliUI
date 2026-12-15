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

local Item = YUI.API.Item or {}
YUI.API.Item = Item

local Legacy = YUI.WOW_API

local function FirstNonNil(...)
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if value ~= nil then
            return value
        end
    end
    return nil
end

local function NormalizeInfo(itemName, itemLink, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType, expansionID, setID, isCraftingReagent, itemDescription)
    if not itemName then return nil end

    return {
        name = itemName,
        link = itemLink,
        quality = itemQuality,
        level = itemLevel,
        minLevel = itemMinLevel,
        type = itemType,
        subType = itemSubType,
        stackCount = itemStackCount,
        equipLoc = itemEquipLoc,
        texture = itemTexture,
        sellPrice = sellPrice,
        classID = classID,
        subclassID = subclassID,
        bindType = bindType,
        expansionID = expansionID,
        setID = setID,
        isCraftingReagent = isCraftingReagent,
        description = itemDescription,
    }
end

local function GetInfoFromCItem(itemInfo)
    if not C_Item or not C_Item.GetItemInfo then return nil end
    return NormalizeInfo(C_Item.GetItemInfo(itemInfo))
end

local function GetInfoFromGlobal(itemInfo)
    if not GetItemInfo then return nil end
    return NormalizeInfo(GetItemInfo(itemInfo))
end

function Item.GetInfo(itemInfo)
    if not itemInfo then return nil end

    if YUI.IsRetail then
        return GetInfoFromCItem(itemInfo) or GetInfoFromGlobal(itemInfo)
    end

    if YUI.IsMists then
        return GetInfoFromGlobal(itemInfo) or GetInfoFromCItem(itemInfo)
    end

    if YUI.IsWrath then
        return GetInfoFromGlobal(itemInfo) or GetInfoFromCItem(itemInfo)
    end

    return GetInfoFromGlobal(itemInfo) or GetInfoFromCItem(itemInfo)
end

local function NormalizeStackSize(stackSize)
    stackSize = tonumber(stackSize)
    if stackSize and stackSize > 0 then
        return math.floor(stackSize + 0.5)
    end
    return nil
end

local function GetMaxStackSizeFromCItemByID(itemInfo)
    if not C_Item or not C_Item.GetItemMaxStackSizeByID then return nil end
    local ok, stackSize = pcall(C_Item.GetItemMaxStackSizeByID, itemInfo)
    if ok then
        return NormalizeStackSize(stackSize)
    end
    return nil
end

local function GetMaxStackSizeFromGlobalInfo(itemInfo)
    if not GetItemInfo then return nil end
    local ok, itemName, itemLink, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount = pcall(GetItemInfo, itemInfo)
    if ok and itemName then
        return NormalizeStackSize(itemStackCount)
    end
    return nil
end

function Item.GetMaxStackSize(itemInfo)
    if not itemInfo then return nil end

    local stackSize = GetMaxStackSizeFromCItemByID(itemInfo)
    if stackSize then return stackSize end

    local info = Item.GetInfo(itemInfo)
    stackSize = info and NormalizeStackSize(info.stackCount)
    if stackSize then return stackSize end

    return GetMaxStackSizeFromGlobalInfo(itemInfo)
end

local function GetInfoInstantFromCItem(itemInfo)
    if not C_Item or not C_Item.GetItemInfoInstant then return nil end
    return C_Item.GetItemInfoInstant(itemInfo)
end

local function GetInfoInstantFromGlobal(itemInfo)
    if not GetItemInfoInstant then return nil end
    return GetItemInfoInstant(itemInfo)
end

function Item.GetInfoInstant(itemInfo)
    if not itemInfo then return nil end

    if YUI.IsRetail then
        local itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID = GetInfoInstantFromCItem(itemInfo)
        if itemID then
            return itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID
        end
        return GetInfoInstantFromGlobal(itemInfo)
    end

    if YUI.IsMists then
        local itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID = GetInfoInstantFromGlobal(itemInfo)
        if itemID then
            return itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID
        end
        return GetInfoInstantFromCItem(itemInfo)
    end

    if YUI.IsWrath then
        local itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID = GetInfoInstantFromGlobal(itemInfo)
        if itemID then
            return itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID
        end
        return GetInfoInstantFromCItem(itemInfo)
    end

    local itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID = GetInfoInstantFromGlobal(itemInfo)
    if itemID then
        return itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID
    end
    return GetInfoInstantFromCItem(itemInfo)
end

function Item.GetName(itemInfo)
    local info = Item.GetInfo(itemInfo)
    return info and info.name or nil
end

function Item.GetNameByID(itemInfo)
    if not itemInfo then return nil end

    if C_Item and C_Item.GetItemNameByID then
        local name = C_Item.GetItemNameByID(itemInfo)
        if name then return name end
    end

    return Item.GetName(itemInfo)
end

local function GetSpellFromCItem(itemInfo)
    if not C_Item or not C_Item.GetItemSpell then return nil end
    return C_Item.GetItemSpell(itemInfo)
end

local function GetSpellFromGlobal(itemInfo)
    if not GetItemSpell then return nil end
    return GetItemSpell(itemInfo)
end

-- Carried bags only, in stable bag/slot order. Restricted fields are omitted.
function Item.ReadCarriedSlots()
    local api, security = C_Container, YUI.API.Security
    if not (api and api.GetContainerNumSlots and api.GetContainerItemInfo and security) then return nil end
    local result = {}
    for bag = 0, 4 do
        local ok, slots = pcall(api.GetContainerNumSlots, bag)
        slots = ok and security.SafeNumber(slots) or nil
        if not slots or slots < 0 or slots > 200 then return nil end
        for slot = 1, slots do
            local read, info = pcall(api.GetContainerItemInfo, bag, slot)
            if not read or security.IsSecretValue(info) then return nil end
            if info ~= nil and not security.CanAccessTable(info) then return nil end
            if info ~= nil then
                local id, count = security.SafeNumber(info.itemID), security.SafeNumber(info.stackCount)
                if not id or not count then return nil end
                if count > 0 then
                    result[#result + 1] = { bag = bag, slot = slot, itemID = id, count = count,
                        locked = security.SafeBoolean(info.isLocked) ~= false }
                end
            end
        end
    end
    return result
end

function Item.GetSpell(itemInfo)
    if not itemInfo then return nil end

    if YUI.IsRetail then
        local name, spellID = GetSpellFromCItem(itemInfo)
        if spellID then return name, spellID end
        return GetSpellFromGlobal(itemInfo)
    end

    local name, spellID = GetSpellFromGlobal(itemInfo)
    if spellID then return name, spellID end
    return GetSpellFromCItem(itemInfo)
end

local useEffectDurationCache = Item.useEffectDurationCache or {}
Item.useEffectDurationCache = useEffectDurationCache

local function IsSecretValue(value)
    local Security = YUI.API and YUI.API.Security
    return Security and Security.IsSecretValue
        and Security.IsSecretValue(value) == true
end

function Item.GetCursorItemID()
    local security = YUI.API.Security
    if not (security and security.SafeCall and security.SafeString and security.SafeNumber) then return nil end
    local ok, kind, itemID = security.SafeCall("Item.GetCursorItemID", _G.GetCursorInfo)
    if not ok or security.SafeString(kind) ~= "item" then return nil end
    -- Preserve public item-cursor presence even when its ID is unavailable.
    if IsSecretValue(itemID) or type(itemID) ~= "number" then return nil, true end
    itemID = security.SafeNumber(itemID)
    if type(itemID) == "number" and itemID > 0 and itemID < math.huge and itemID % 1 == 0 then
        return itemID, true
    end
    return nil, true
end

-- Read-only eligibility. The protected drop must remain in a native secure handler.
function Item.CanFeedPetFromCursor()
    if not YUI.IsForever then return false, "unsupported-client" end
    local security, unit, spell = YUI.API.Security, YUI.API.Unit, YUI.API.Spell
    if not (security and security.SafeCall and security.SafeBoolean and security.InCombatLockdown
        and unit and unit.Exists and unit.IsDead and spell and spell.GetKnownState
        and C_Spell and type(C_Spell.IsSpellUsable) == "function"
        and C_PetInfo and type(C_PetInfo.CanPetEatItem) == "function"
        and C_Item and type(C_Item.DropItemOnUnit) == "function") then
        return false, "unavailable"
    end
    if security.InCombatLockdown() then return false, "in-combat" end
    local itemID = Item.GetCursorItemID()
    if not itemID then return false, "no-item" end
    if not unit.Exists("pet") then return false, "no-pet" end
    if unit.IsDead("pet") then return false, "pet-dead" end
    if spell.GetKnownState(6991) ~= true then return false, "not-learned" end
    if type(_G.SpellIsTargeting) == "function" then
        local ok, targeting = security.SafeCall("Item.FeedPet targeting", _G.SpellIsTargeting)
        if not ok or security.SafeBoolean(targeting) ~= false then return false, "targeting" end
    end
    local ok, usable = security.SafeCall("Item.FeedPet usability", C_Spell.IsSpellUsable, 6991)
    if not ok or security.SafeBoolean(usable) ~= true then return false, "unusable" end
    local canEat
    ok, canEat = security.SafeCall("Item.FeedPet food", C_PetInfo.CanPetEatItem, itemID)
    if not ok or security.SafeBoolean(canEat) ~= true then return false, "cannot-eat" end
    return true, "ready"
end

local ITEM_CLASS = Enum and Enum.ItemClass or {}
local KNOWABLE_ITEM_CLASSES = {
    [ITEM_CLASS.Consumable or 0] = true,
    [ITEM_CLASS.Weapon or 2] = true,
    [ITEM_CLASS.Armor or 4] = true,
    [ITEM_CLASS.ItemEnhancement or 8] = true,
    [ITEM_CLASS.Recipe or 9] = true,
    [ITEM_CLASS.Miscellaneous or 15] = true,
    [ITEM_CLASS.Battlepet or 17] = true,
}
local PET_KNOWN_PREFIX = type(ITEM_PET_KNOWN) == "string"
    and ITEM_PET_KNOWN:match("^[^%(（]+") or nil

local function IsPetSpeciesCollected(speciesID)
    local petJournal = C_PetJournal
    if not speciesID or not petJournal or type(petJournal.GetNumCollectedInfo) ~= "function" then
        return false, false
    end

    local numCollected = petJournal.GetNumCollectedInfo(speciesID)
    if numCollected == nil then
        return false, false
    end
    return numCollected > 0, true
end

local function GetPetSpeciesFromItem(itemID)
    local petJournal = C_PetJournal
    if not petJournal or type(petJournal.GetPetInfoByItemID) ~= "function" then
        return nil
    end
    return select(13, petJournal.GetPetInfoByItemID(itemID))
end

local function GetKnownMountState(itemID)
    local mountJournal = C_MountJournal
    if not mountJournal
        or type(mountJournal.GetMountFromItem) ~= "function"
        or type(mountJournal.GetMountInfoByID) ~= "function"
    then
        return nil
    end

    local mountID = mountJournal.GetMountFromItem(itemID)
    if not mountID then
        return nil
    end

    local name, _, _, _, _, _, _, _, _, _, isCollected = mountJournal.GetMountInfoByID(mountID)
    if not name then
        return false, false
    end
    return isCollected == true, true
end

local function GetKnownToyState(itemID)
    if not C_ToyBox or type(C_ToyBox.GetToyInfo) ~= "function" or type(PlayerHasToy) ~= "function" then
        return nil
    end
    if not C_ToyBox.GetToyInfo(itemID) then
        return nil
    end
    return PlayerHasToy(itemID) == true, true
end

local function GetKnownHeirloomState(itemID)
    if not C_Heirloom
        or type(C_Heirloom.IsItemHeirloom) ~= "function"
        or type(C_Heirloom.PlayerHasHeirloom) ~= "function"
    then
        return nil
    end
    if not C_Heirloom.IsItemHeirloom(itemID) then
        return nil
    end
    return C_Heirloom.PlayerHasHeirloom(itemID) == true, true
end

local function GetKnownTransmogSetState(itemInfo)
    if not C_Item or type(C_Item.GetItemLearnTransmogSet) ~= "function" then
        return nil
    end

    local setID = C_Item.GetItemLearnTransmogSet(itemInfo)
    if not setID then
        return nil
    end
    if not C_TransmogSets or type(C_TransmogSets.GetSetInfo) ~= "function" then
        return false, false
    end

    local setInfo = C_TransmogSets.GetSetInfo(setID)
    if not setInfo then
        return false, false
    end
    if setInfo.collected == true then
        return true, true
    end
    local collection = C_TransmogCollection
    local hasByAppearance = collection
        and type(collection.PlayerHasTransmogItemModifiedAppearance) == "function"
    local hasByItem = collection and type(collection.PlayerHasTransmogByItemInfo) == "function"
    if not C_Transmog or type(C_Transmog.GetAllSetAppearancesByID) ~= "function"
        or not hasByAppearance and not hasByItem
    then
        return false, true
    end

    local appearances = C_Transmog.GetAllSetAppearancesByID(setID)
    if not appearances then
        return false, false
    end
    for i = 1, #appearances do
        local appearance = appearances[i]
        local isCollected
        if appearance and appearance.itemModifiedAppearanceID and hasByAppearance then
            isCollected = collection.PlayerHasTransmogItemModifiedAppearance(appearance.itemModifiedAppearanceID)
        elseif appearance and appearance.itemID and hasByItem then
            isCollected = collection.PlayerHasTransmogByItemInfo(appearance.itemID)
        end
        if isCollected ~= true then
            return false, true
        end
    end
    return #appearances > 0, true
end

local function GetKnownAppearanceState(itemInfo, classID)
    local isEquipment = classID == (ITEM_CLASS.Weapon or 2)
        or classID == (ITEM_CLASS.Armor or 4)
    local isCosmetic = C_Item and type(C_Item.IsCosmeticItem) == "function"
        and C_Item.IsCosmeticItem(itemInfo) == true
    if not isEquipment and not isCosmetic then
        return nil
    end
    if not C_TransmogCollection
        or type(C_TransmogCollection.PlayerHasTransmogByItemInfo) ~= "function"
    then
        return nil
    end
    return C_TransmogCollection.PlayerHasTransmogByItemInfo(itemInfo) == true, true
end

local function CanReadTooltipTable(value)
    if IsSecretValue(value) or type(value) ~= "table" then return false end
    local security = YUI.API.Security
    if security and security.CanAccessTable then
        local accessible = security.CanAccessTable(value)
        return accessible == true or accessible == nil and not canaccesstable
    end
    return not canaccesstable
end

local function PublicTooltipRGB(color)
    if not CanReadTooltipTable(color) then return nil end
    local r, g, b = color.r, color.g, color.b
    if IsSecretValue(r) or IsSecretValue(g) or IsSecretValue(b)
        or type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    return r, g, b
end

local function IsRedTooltipColor(color)
    local r, g, b = PublicTooltipRGB(color)
    if not r then return nil end
    return r > 0.9 and g < 0.2 and b < 0.2
end

local function ReadTooltipCollectionState(itemInfo, isRecipe)
    if not C_TooltipInfo or type(C_TooltipInfo.GetHyperlink) ~= "function" then
        return false, not isRecipe
    end

    local ok, data = pcall(C_TooltipInfo.GetHyperlink, itemInfo)
    if not ok or not CanReadTooltipTable(data) then
        return false, false
    end
    local lines = data.lines
    if not CanReadTooltipTable(lines) or (isRecipe and #lines < 2) then
        return false, false
    end

    local lineTypes = Enum and Enum.TooltipDataLineType
    local requirementTypes = Enum and Enum.TooltipDataUsageRequirementType
    local knownRequirement = requirementTypes and requirementTypes.NotAlreadyKnown
    local scanRequirements = isRecipe and lineTypes and lineTypes.UsageRequirement ~= nil
    local resolved, blocked = true, false
    for i = 1, #lines do
        local line = lines[i]
        if CanReadTooltipTable(line) then
            local lineType = isRecipe and line.type
            if isRecipe and IsSecretValue(lineType) then
                resolved, scanRequirements = false, false
            elseif lineTypes and lineType and (lineType == lineTypes.NestedBlock or i > 1 and lineType == lineTypes.ItemName) then
                -- An embedded item starts its own tooltip. The recipe's Use line can precede its requirements.
                break
            end
            local text = line.leftText
            if IsSecretValue(text) then
                resolved = false
            elseif type(text) == "string" then
                if type(COLLECTED) == "string" and text == COLLECTED then
                    return true, true
                end
                if type(ITEM_SPELL_KNOWN) == "string" and text == ITEM_SPELL_KNOWN then
                    return true, true
                end
                if PET_KNOWN_PREFIX and PET_KNOWN_PREFIX ~= "" and text:find(PET_KNOWN_PREFIX, 1, true) then
                    return true, true
                end
            end

            if scanRequirements and lineType == lineTypes.UsageRequirement then
                local red = IsRedTooltipColor(line.leftColor)
                if red == nil then
                    resolved = false
                elseif red then
                    local requirement = line.requirementType
                    if IsSecretValue(requirement) then
                        resolved = false
                    elseif knownRequirement ~= nil and requirement == knownRequirement then
                        return true, true
                    else
                        blocked = true
                    end
                end
            end
        else
            resolved, scanRequirements = false, false
        end
    end
    if isRecipe then return false, resolved, blocked end
    return false, true
end

-- Returns "known", "unusable", false for a neutral icon, or nil for unreadable data.
function Item.RecipeLearningState(link, requirementsOnly)
    if IsSecretValue(link) or type(link) ~= "string" then return nil end
    local known, resolved, blocked = ReadTooltipCollectionState(link, true)
    if known then return "known" end
    if not resolved then return nil end
    if blocked then return "unusable" end
    -- A banked recipe can fail the use action even when its learning requirements are met.
    if requirementsOnly then return false end
    if type(IsUsableItem) ~= "function" and not (C_Item and type(C_Item.IsUsableItem) == "function") then return nil end
    local ok, usable, insufficientResource = pcall(Item.IsUsable, link)
    if not ok or IsSecretValue(usable) or IsSecretValue(insufficientResource) or type(usable) ~= "boolean" then return nil end
    if not usable and insufficientResource ~= true then return "unusable" end
    return false
end

-- Returns known, resolved without allocating a result table. `resolved == false`
-- means item or collection data is not ready and callers should not cache it.
function Item.IsKnownCollectible(itemInfo)
    if itemInfo == nil or IsSecretValue(itemInfo) then
        return false, false
    end

    local linkType, linkID
    if type(itemInfo) == "string" then
        linkType, linkID = itemInfo:match("|H(%a+):(%d+)")
        linkID = tonumber(linkID)
    elseif type(itemInfo) == "number" then
        linkType, linkID = "item", itemInfo
    end

    if linkType == "battlepet" then
        return IsPetSpeciesCollected(linkID)
    end
    if linkType ~= "item" or not linkID then
        return false, true
    end

    local itemID, _, _, _, _, classID = Item.GetInfoInstant(itemInfo)
    if not itemID or classID == nil then
        return false, false
    end

    local known, resolved = GetKnownMountState(itemID)
    if known ~= nil then return known, resolved end

    known, resolved = GetKnownToyState(itemID)
    if known ~= nil then return known, resolved end

    local speciesID = GetPetSpeciesFromItem(itemID)
    if speciesID then
        return IsPetSpeciesCollected(speciesID)
    end

    known, resolved = GetKnownHeirloomState(itemID)
    if known ~= nil then return known, resolved end

    known, resolved = GetKnownTransmogSetState(itemInfo)
    if known ~= nil then return known, resolved end

    known, resolved = GetKnownAppearanceState(itemInfo, classID)
    if known ~= nil then return known, resolved end

    if not KNOWABLE_ITEM_CLASSES[classID] then
        return false, true
    end
    return ReadTooltipCollectionState(itemInfo)
end

local DURATION_PATTERNS = {
    { "([%d%.]+)%s*秒", 1 },
    { "([%d%.]+)%s*seconds?", 1 },
    { "([%d%.]+)%s*secs?", 1 },
    { "([%d%.]+)%s*分钟", 60 },
    { "([%d%.]+)%s*分鐘", 60 },
    { "([%d%.]+)%s*minutes?", 60 },
    { "([%d%.]+)%s*mins?", 60 },
}

local function ReadPublicTooltipLines(reader, value, minLines)
    if not (value and type(reader) == "function") then return end
    local ok, data = pcall(reader, value)
    if not (ok and CanReadTooltipTable(data)) then return end
    local lines = data.lines
    if CanReadTooltipTable(lines) and (not minLines or #lines >= minLines) then return lines end
end

local function PublicItemLineType(line, index, types, security)
    if not CanReadTooltipTable(line) then return end
    local kind = security.SafeNumber(line.type)
    return kind, kind ~= nil and (kind == types.NestedBlock or index > 1 and kind == types.ItemName)
end

-- Read only the main item's typed Use line, without populating a GameTooltip.
function Item.GetPublicUseText(itemID)
    local api = C_TooltipInfo
    local types = Enum and Enum.TooltipDataLineType
    local security = YUI.API.Security
    if IsSecretValue(itemID) or type(itemID) ~= "number"
        or not (api and types and types.ItemSpellTriggerOnUse and security) then return end
    local lines = ReadPublicTooltipLines(api.GetItemByID, itemID)
    if not lines then return end
    for index = 1, math.min(#lines, 64) do
        local line = lines[index]
        local kind, boundary = PublicItemLineType(line, index, types, security)
        if boundary or kind == nil then break end
        if kind == types.ItemSpellTriggerOnUse then
            local text = security.SafeString(line.leftText)
            if text and text ~= "" then return text end
        end
    end
end

-- Native tooltip data only. This does not populate a GameTooltip or invoke
-- item-tooltip display hooks. Intended for on-demand detail panels.
function Item.GetPublicTooltipDetails(itemID, link)
    local api = C_TooltipInfo
    local types = Enum and Enum.TooltipDataLineType
    local requirements = Enum and Enum.TooltipDataUsageRequirementType
    local security = YUI.API.Security
    if not (api and types and security) then return end

    local lines = ReadPublicTooltipLines(api.GetHyperlink, security.SafeString(link))
        or ReadPublicTooltipLines(api.GetItemByID, security.SafeNumber(itemID))
    if not lines then return end

    local effects, restrictions, levelText, levelBlocked
    for index = 1, math.min(#lines, 64) do
        local line = lines[index]
        local kind, boundary = PublicItemLineType(line, index, types, security)
        if boundary then break end
        if kind then
            local text = security.SafeString(line.leftText)
            if text and text ~= "" then
                if kind == types.ItemSpellTriggerOnUse or kind == types.ItemSpellTriggerOnEquip
                    or kind == types.ItemSpellTriggerOnProc then
                    effects = effects or {}
                    effects[#effects + 1] = text
                elseif kind == types.UsageRequirement then
                    local blocked = IsRedTooltipColor(line.leftColor)
                    if requirements and requirements.Level ~= nil
                        and security.SafeNumber(line.requirementType) == requirements.Level then
                        levelText, levelBlocked = text, blocked
                    elseif blocked then
                        restrictions = restrictions or {}
                        restrictions[#restrictions + 1] = text
                    end
                end
            end
        end
    end
    return effects, restrictions, levelText, levelBlocked
end

-- Read the body, item level and unique-equipped line without running item-tooltip hooks.
function Item.GetPublicEquipmentTooltipLines(itemID, link, guid)
    local api = C_TooltipInfo
    local types = Enum and Enum.TooltipDataLineType
    local security = YUI.API.Security
    if not (api and types and security) then return end

    local lines = ReadPublicTooltipLines(api.GetItemByGUID, security.SafeString(guid), 2)
        or ReadPublicTooltipLines(api.GetHyperlink, security.SafeString(link), 2)
        or ReadPublicTooltipLines(api.GetItemByID, security.SafeNumber(itemID), 2)
    if not lines then return end

    local details, itemLevel, uniqueEquipped
    local uniqueLabel = security.SafeString(_G.ITEM_UNIQUE_EQUIPPABLE)
    for index = 2, math.min(#lines, 64) do
        local line = lines[index]
        local kind, boundary = PublicItemLineType(line, index, types, security)
        if boundary then break end
        -- Plain, untyped lines carry base stats and some effect text.
        if kind == nil and CanReadTooltipTable(line) and not IsSecretValue(line.type) and line.type == nil then
            kind = types.None
        end
        local isEffect = kind == types.ItemSpellTriggerOnUse or kind == types.ItemSpellTriggerOnEquip
            or kind == types.ItemSpellTriggerOnProc
        if kind ~= nil and (isEffect or kind == types.None or kind == types.ItemLevel or kind == types.ItemUpgradeLevel
            or kind == types.ItemEnchantmentPermanent or kind == types.GemSocketEnchantment or kind == types.UsageRequirement
            or kind == types.ErrorLine or kind == types.DisabledLine) then
            local text = security.SafeString(line.leftText)
            if text and text:find("%S") then
                local r, g, b = PublicTooltipRGB(line.leftColor)
                if not r then r, g, b = PublicTooltipRGB(NORMAL_FONT_COLOR) end
                local detail = { text = text, r = r, g = g, b = b }
                local rightText = security.SafeString(line.rightText)
                if rightText and rightText ~= "" then
                    detail.rightText = rightText
                    local rr, rg, rb = PublicTooltipRGB(line.rightColor)
                    if not rr then rr, rg, rb = PublicTooltipRGB(NORMAL_FONT_COLOR) end
                    detail.rightR, detail.rightG, detail.rightB = rr, rg, rb
                end
                if kind == types.ItemLevel then
                    itemLevel = itemLevel or detail
                elseif not uniqueEquipped and (kind == types.None or kind == types.UsageRequirement)
                    and uniqueLabel and uniqueLabel ~= "" and text:find(uniqueLabel, 1, true) == 1 then
                    uniqueEquipped = detail
                else
                    details = details or {}
                    details[#details + 1] = detail
                end
            end
        end
    end
    return details, itemLevel, uniqueEquipped
end

local function ParseUseEffectDuration(text)
    if IsSecretValue(text) or type(text) ~= "string" or text == "" then
        return nil
    end
    text = string.lower(text)
    for index = 1, #DURATION_PATTERNS do
        local pattern = DURATION_PATTERNS[index]
        local value = tonumber(string.match(text, pattern[1]))
        if value and value > 0 then return value * pattern[2] end
    end
    return nil
end

local function ReadTooltipDuration(data)
    local lines = type(data) == "table" and data.lines or nil
    for index = 1, #(type(lines) == "table" and lines or {}) do
        local line = lines[index]
        local duration = ParseUseEffectDuration(
            type(line) == "table" and line.leftText or nil
        )
        if duration then return duration end
    end
    return nil
end

function Item.GetUseEffectDurationSeconds(itemID, spellID, unit, slot)
    if IsSecretValue(itemID) or IsSecretValue(spellID) then return nil end
    itemID = tonumber(itemID)
    spellID = tonumber(spellID)
    if not itemID or itemID <= 0 or not spellID or spellID <= 0 then
        return nil
    end

    slot = tonumber(slot)
    local cacheSlot = (slot == 13 or slot == 14) and slot or nil
    local cached = cacheSlot and useEffectDurationCache[cacheSlot]
    if cached and cached.itemID == itemID and cached.spellID == spellID then
        return cached.duration
    end

    local duration
    if C_Spell and C_Spell.GetSpellDescription then
        duration = ParseUseEffectDuration(C_Spell.GetSpellDescription(spellID))
    end
    if not duration and C_TooltipInfo and C_TooltipInfo.GetSpellByID then
        duration = ReadTooltipDuration(C_TooltipInfo.GetSpellByID(spellID))
    end
    if not duration and C_TooltipInfo then
        if unit and slot and C_TooltipInfo.GetInventoryItem then
            duration = ReadTooltipDuration(
                C_TooltipInfo.GetInventoryItem(unit, slot)
            )
        elseif C_TooltipInfo.GetItemByID then
            duration = ReadTooltipDuration(C_TooltipInfo.GetItemByID(itemID))
        end
    end
    if duration and cacheSlot then
        useEffectDurationCache[cacheSlot] = {
            itemID = itemID,
            spellID = spellID,
            duration = duration,
        }
    end
    return duration
end

function Item.IsDataCachedByID(itemInfo)
    if not itemInfo then return false end

    if C_Item and C_Item.IsItemDataCachedByID then
        local cached = C_Item.IsItemDataCachedByID(itemInfo)
        if IsSecretValue(cached) or type(cached) ~= "boolean" then return nil end
        return cached
    end

    return Item.GetInfo(itemInfo) ~= nil
end

local function GetIconFromCItem(itemInfo)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemInfo)
    end
    return nil
end

local function GetIconFromGlobal(itemInfo)
    if GetItemIcon then
        local icon = GetItemIcon(itemInfo)
        if icon then return icon end
    end

    local icon = select(5, Item.GetInfoInstant(itemInfo))
    if icon then return icon end

    local info = GetInfoFromGlobal(itemInfo)
    return info and info.texture or nil
end

function Item.GetIcon(itemInfo)
    if not itemInfo then return nil end

    if YUI.IsRetail then
        return GetIconFromCItem(itemInfo) or GetIconFromGlobal(itemInfo)
    end

    if YUI.IsMists then
        return GetIconFromGlobal(itemInfo) or GetIconFromCItem(itemInfo)
    end

    if YUI.IsWrath then
        return GetIconFromGlobal(itemInfo) or GetIconFromCItem(itemInfo)
    end

    return GetIconFromGlobal(itemInfo) or GetIconFromCItem(itemInfo)
end

local function GetDetailedLevelFromCItem(itemInfo)
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        return C_Item.GetDetailedItemLevelInfo(itemInfo)
    end
    return nil
end

local function GetDetailedLevelFromGlobal(itemInfo)
    if GetDetailedItemLevelInfo then
        return GetDetailedItemLevelInfo(itemInfo)
    end
    return nil
end

function Item.GetLevel(itemInfo)
    if not itemInfo then return 0 end

    local detailedLevel
    if YUI.IsRetail then
        detailedLevel = GetDetailedLevelFromCItem(itemInfo) or GetDetailedLevelFromGlobal(itemInfo)
    elseif YUI.IsMists then
        detailedLevel = GetDetailedLevelFromGlobal(itemInfo) or GetDetailedLevelFromCItem(itemInfo)
    elseif YUI.IsWrath then
        detailedLevel = GetDetailedLevelFromGlobal(itemInfo) or GetDetailedLevelFromCItem(itemInfo)
    else
        detailedLevel = GetDetailedLevelFromGlobal(itemInfo) or GetDetailedLevelFromCItem(itemInfo)
    end

    if detailedLevel then return detailedLevel end

    local info = Item.GetInfo(itemInfo)
    return info and info.level or 0
end

function Item.GetEquipLoc(itemInfo)
    local info = Item.GetInfo(itemInfo)
    return info and info.equipLoc or nil
end

function Item.GetCount(itemInfo, includeBank, includeUses, includeReagentBank, includeAccountBank)
    if not itemInfo then return 0 end

    if YUI.IsRetail then
        if C_Item and C_Item.GetItemCount then
            return C_Item.GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank, includeAccountBank)
        end
        if GetItemCount then
            return GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank, includeAccountBank)
        end
        return 0
    end

    if YUI.IsMists or YUI.IsWrath then
        if GetItemCount then
            return GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank)
        end
        if C_Item and C_Item.GetItemCount then
            return C_Item.GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank)
        end
        return 0
    end

    if GetItemCount then
        return GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank)
    end
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(itemInfo, includeBank, includeUses, includeReagentBank)
    end
    return 0
end

local function NormalizeCooldown(startTime, duration, isEnabled)
    if startTime == nil and duration == nil and isEnabled == nil then
        return nil
    end
    local security = YUI.API.Security
    local secret = security and security.IsSecretValue and security.IsSecretValue(isEnabled)
    if not secret and type(isEnabled) == "number" then isEnabled = isEnabled ~= 0 end

    return {
        startTime = startTime or 0,
        duration = duration or 0,
        isEnabled = FirstNonNil(isEnabled, true),
    }
end

local function GetCooldownFromCItem(itemInfo)
    if C_Item and C_Item.GetItemCooldown then
        return NormalizeCooldown(C_Item.GetItemCooldown(itemInfo))
    end
    return nil
end

local function GetCooldownFromContainer(itemInfo)
    if type(itemInfo) == "number" and C_Container and C_Container.GetItemCooldown then
        return NormalizeCooldown(C_Container.GetItemCooldown(itemInfo))
    end
    return nil
end

local function GetCooldownFromGlobal(itemInfo)
    if GetItemCooldown then
        return NormalizeCooldown(GetItemCooldown(itemInfo))
    end
    return nil
end

function Item.GetCooldown(itemInfo)
    if not itemInfo then return nil end

    if YUI.IsRetail then
        return GetCooldownFromCItem(itemInfo) or GetCooldownFromContainer(itemInfo) or GetCooldownFromGlobal(itemInfo)
    end

    if YUI.IsMists then
        return GetCooldownFromContainer(itemInfo) or GetCooldownFromGlobal(itemInfo) or GetCooldownFromCItem(itemInfo)
    end

    if YUI.IsWrath then
        return GetCooldownFromContainer(itemInfo) or GetCooldownFromGlobal(itemInfo) or GetCooldownFromCItem(itemInfo)
    end

    return GetCooldownFromGlobal(itemInfo) or GetCooldownFromContainer(itemInfo) or GetCooldownFromCItem(itemInfo)
end

function Item.ReadItemCooldown(itemInfo, target)
    target = target or {}
    itemInfo = tonumber(itemInfo)
    if not itemInfo or itemInfo <= 0 or itemInfo ~= math.floor(itemInfo) then
        return target, false, "invalid-item"
    end

    local Security = YUI.API and YUI.API.Security
    local IsSecretValue = Security and Security.IsSecretValue
    local icon = Item.GetIcon(itemInfo)
    local cooldown = Item.GetCooldown(itemInfo)
    local startTime = cooldown and cooldown.startTime
    local duration = cooldown and cooldown.duration
    local isEnabled = cooldown and cooldown.isEnabled
    local secret = false
    if IsSecretValue then
        secret = IsSecretValue(icon)
            or IsSecretValue(startTime)
            or IsSecretValue(duration)
            or IsSecretValue(isEnabled)
    end

    if secret then
        local changed = target.cooldownResolved ~= false or target.itemID ~= itemInfo
            or target.icon ~= nil
            or target.startTime ~= 0
            or target.duration ~= 0
            or target.isEnabled ~= false
            or target.available ~= true
            or target.secret ~= true
        target.itemID = itemInfo
        target.icon = nil
        target.startTime = 0
        target.duration = 0
        target.isEnabled = false
        target.available = true
        target.secret = true
        target.cooldownResolved = false
        return target, changed
    end

    local cooldownResolved = type(startTime) == 'number' and type(duration) == 'number'
        and isEnabled ~= nil
    startTime = startTime or 0
    duration = duration or 0
    if isEnabled == nil then isEnabled = true end
    local available = icon ~= nil
    local changed = target.cooldownResolved ~= cooldownResolved or target.itemID ~= itemInfo
        or target.icon ~= icon
        or target.startTime ~= startTime
        or target.duration ~= duration
        or target.isEnabled ~= isEnabled
        or target.available ~= available
        or target.secret ~= false

    target.itemID = itemInfo
    target.icon = icon
    target.startTime = startTime
    target.duration = duration
    target.isEnabled = isEnabled
    target.available = available
    target.secret = false
    target.cooldownResolved = cooldownResolved
    return target, changed
end

function Item.GetQualityColor(quality)
    if not quality then return 1, 1, 1, "ffffffff" end

    if C_Item and C_Item.GetItemQualityColor then
        return C_Item.GetItemQualityColor(quality)
    end

    if GetItemQualityColor then
        return GetItemQualityColor(quality)
    end

    return 1, 1, 1, "ffffffff"
end

function Item.IsUsable(itemInfo)
    if not itemInfo then return false, false end

    if YUI.IsRetail then
        if C_Item and C_Item.IsUsableItem then
            return C_Item.IsUsableItem(itemInfo)
        end
        if IsUsableItem then
            return IsUsableItem(itemInfo)
        end
        return false, false
    end

    if YUI.IsMists or YUI.IsWrath then
        if IsUsableItem then
            return IsUsableItem(itemInfo)
        end
        if C_Item and C_Item.IsUsableItem then
            return C_Item.IsUsableItem(itemInfo)
        end
        return false, false
    end

    if IsUsableItem then
        return IsUsableItem(itemInfo)
    end
    if C_Item and C_Item.IsUsableItem then
        return C_Item.IsUsableItem(itemInfo)
    end
    return false, false
end

function Item.IsEquippable(itemInfo)
    if not itemInfo then return false end

    if C_Item and C_Item.IsEquippableItem then
        return C_Item.IsEquippableItem(itemInfo)
    end

    if IsEquippableItem then
        return IsEquippableItem(itemInfo)
    end

    return false
end

function Item.IsEquipped(itemInfo)
    if not itemInfo then return false end

    if C_Item and C_Item.IsEquippedItem then
        return C_Item.IsEquippedItem(itemInfo)
    end

    if IsEquippedItem then
        return IsEquippedItem(itemInfo)
    end

    return false
end

function Item.IsKeystoneByID(itemInfo)
    if not itemInfo then return false end

    if C_Item and C_Item.IsItemKeystoneByID then
        return C_Item.IsItemKeystoneByID(itemInfo)
    end

    return false
end

function Item.EquipByName(itemInfo, target)
    if not itemInfo then return nil end

    if C_Item and C_Item.EquipItemByName then
        return C_Item.EquipItemByName(itemInfo, target)
    end

    if EquipItemByName then
        return EquipItemByName(itemInfo, target)
    end

    return nil
end

function Item.RequestLoadDataByID(itemInfo)
    if not itemInfo then return nil end

    if C_Item and C_Item.RequestLoadItemDataByID then
        return C_Item.RequestLoadItemDataByID(itemInfo)
    end

    return nil
end

-- Each owner supplies its own requests table and clears an entry once it has
-- complete data or no longer carries the item. A later collection may retry once.
function Item.RequestDataWithRetry(itemID, requests)
    if not (C_Item and type(C_Item.RequestLoadItemDataByID) == "function") then return end
    local request = requests[itemID]
    if request and (request.waiting or request.attempts >= 2) then return end
    request = request or { attempts = 0 }
    request.attempts = request.attempts + 1
    request.waiting = true
    requests[itemID] = request
    if not pcall(Item.RequestLoadDataByID, itemID) then request.waiting = false end
end

function Item.GetInventoryItemLink(unit, slot)
    if GetInventoryItemLink then
        return GetInventoryItemLink(unit, slot)
    end
    return nil
end

function Item.GetInventoryItemTexture(unit, slot)
    if GetInventoryItemTexture then
        return GetInventoryItemTexture(unit, slot)
    end
    return nil
end

function Item.GetInventoryItemQuality(unit, slot)
    if GetInventoryItemQuality then
        return GetInventoryItemQuality(unit, slot)
    end
    return nil
end

function Item.GetInventoryItemDurability(slot)
    if GetInventoryItemDurability then
        return GetInventoryItemDurability(slot)
    end
    return nil, nil
end

function Item.GetInventoryItemID(unit, slot)
    if GetInventoryItemID then
        return GetInventoryItemID(unit, slot)
    end
    return nil
end

-- Public temporary-enchantment state. nil means the API/data was unavailable.
function Item.ReadWeaponEnchant(slot, target)
    target = type(target) == "table" and target or {}
    local security = YUI.API.Security
    local api = _G.C_PaperDollInfo
    local has, remaining, charges, enchantID
    if api and type(api.GetTemporaryEnchantmentInfo) == "function" then
        local ok, info = pcall(api.GetTemporaryEnchantmentInfo, slot)
        if not ok then return nil end
        if security.IsSecretValue and security.IsSecretValue(info) then return nil end
        if info ~= nil and not security.CanAccessTable(info) then return nil end
        if info then
            has, remaining, charges, enchantID = true, info.remainingTimeMs, info.chargesRemaining, info.enchantID
        else has = false end
    elseif type(_G.GetWeaponEnchantInfo) == "function" then
        local ok, main, mainTime, mainCharges, mainID, off, offTime, offCharges, offID = pcall(_G.GetWeaponEnchantInfo)
        if not ok then return nil end
        if slot == 16 then has, remaining, charges, enchantID = main, mainTime, mainCharges, mainID
        elseif slot == 17 then has, remaining, charges, enchantID = off, offTime, offCharges, offID
        else return nil end
    else return nil end
    target.hasEnchant = security.SafeBoolean(has)
    if target.hasEnchant == nil then return nil end
    target.remainingMS, target.charges, target.enchantID = security.SafeNumber(remaining), security.SafeNumber(charges), security.SafeNumber(enchantID)
    return target
end

-- Forever 1.60.1.71037: BuffFrame reads both enchant types and converts timeLeft from ms.
-- Caller-owned buffers. nil return indicates unsupported or unavailable data.
function Item.ReadWeaponEnchants(slot, target)
    local item, enums, security = _G.C_Item, _G.Enum, YUI.API.Security
    local slots, kinds = enums and enums.WeaponSlot, enums and enums.ItemEnchantType
    local weaponSlot = slots and (slot == 16 and slots.MainHand or slot == 17 and slots.OffHand)
    if not (item and item.GetWeaponEnchantInfo and kinds and type(weaponSlot) == "number") then return nil, false end
    local ok, entries = pcall(item.GetWeaponEnchantInfo, weaponSlot)
    if not ok or type(entries) ~= "table" or not security.CanAccessTable(entries) then return nil, true end

    local imbue, temporary = target.imbue, target.temporary
    imbue.hasEnchant, imbue.enchantID, imbue.remainingMS = false, nil, nil
    temporary.hasEnchant, temporary.enchantID, temporary.remainingMS = false, nil, nil
    local incomplete
    for _, info in pairs(entries) do
        if type(info) == "table" and security.CanAccessTable(info) then
            local kind = security.SafeNumber(info.enchantType)
            local hasEnchant = security.SafeBoolean(info.hasEnchant)
            local result = kind == kinds.Imbue and imbue or kind == kinds.Temporary and temporary
            if result and hasEnchant ~= false then
                result.hasEnchant = hasEnchant
                result.enchantID = security.SafeNumber(info.enchantID)
                result.remainingMS = security.SafeNumber(info.timeLeft)
            elseif not kind and hasEnchant ~= false then
                incomplete = true
            end
        else
            incomplete = true
        end
    end
    if incomplete then
        if imbue.hasEnchant == false then imbue.hasEnchant = nil end
        if temporary.hasEnchant == false then temporary.hasEnchant = nil end
    end
    return target, true
end

-- Forever 1.60.1.70235: character/client ammo capability.
-- true/false means confirmed capability; nil means unavailable/restricted data.
function Item.GetAmmoCapability()
    if YUI.IsForever ~= true then return false, false end
    local paperDoll = _G.C_PaperDollInfo
    if not (paperDoll and paperDoll.AmmoNeeded and _G.UnitUsesAmmo) then
        return nil, false
    end
    local security = YUI.API.Security
    local isSecret = security and security.IsSecretValue or _G.issecretvalue
    local needed = paperDoll.AmmoNeeded()
    if isSecret and isSecret(needed) then return nil, true end
    if type(needed) ~= "boolean" then return nil, false end
    if needed == false then return false, false end
    local usesAmmo = _G.UnitUsesAmmo("player")
    if isSecret and isSecret(usesAmmo) then return nil, true end
    if type(usesAmmo) ~= "boolean" then return nil, false end
    return usesAmmo, false
end

-- Selected ammo identity plus carried count; no bag scan.
-- Reuses the caller's state and never forwards restricted values.
function Item.ReadEquippedAmmo(target)
    target = target or {}
    local security = YUI.API.Security
    local isSecret = security and security.IsSecretValue or _G.issecretvalue
    local paperDoll = _G.C_PaperDollInfo
    local itemID, icon, count, slotID
    local supported, secret = Item.GetAmmoCapability()
    local status = supported == false and "unsupported" or "unknown"
    if supported == true and paperDoll and paperDoll.GetInventorySlotInfo
        and _G.GetInventoryItemID
        and (_G.GetItemCount or (_G.C_Item and _G.C_Item.GetItemCount)) then
        slotID = paperDoll.GetInventorySlotInfo("AmmoSlot")
        if isSecret and isSecret(slotID) then
            slotID, secret = nil, true
        elseif type(slotID) == "number" and slotID >= 0 then
            itemID = Item.GetInventoryItemID("player", slotID)
            if isSecret and isSecret(itemID) then
                itemID, secret = nil, true
            elseif itemID == nil or itemID == 0 then
                itemID, status = nil, "missing"
            elseif type(itemID) == "number" and itemID > 0 then
                icon = Item.GetInventoryItemTexture("player", slotID)
                count = Item.GetCount(itemID, false, false, false, false)
                if isSecret and (isSecret(icon) or isSecret(count)) then
                    itemID, icon, count, secret = nil, nil, nil, true
                elseif type(count) == "number" and count >= 0 then
                    status = "selected"
                else
                    count = nil
                end
            else
                itemID = nil
            end
        else
            slotID = nil
        end
    end
    local resolved = status ~= "unknown"
    local changed = target.itemID ~= itemID or target.icon ~= icon
        or target.slotID ~= slotID or target.displayCount ~= count
        or target.ammoStatus ~= status or target.resolved ~= resolved
        or target.secret ~= secret
    target.itemID, target.icon, target.slotID = itemID, icon, slotID
    target.displayCount, target.ammoStatus = count, status
    target.resolved, target.secret = resolved, secret
    return target, changed
end

function Item.GetInventoryCooldown(unit, slot)
    if not GetInventoryItemCooldown then return nil end
    return NormalizeCooldown(GetInventoryItemCooldown(unit, slot))
end

local function ReadInventorySlotCooldown(
    unit,
    slot,
    target,
    activeOnly,
    refreshItemData
)
    target = target or {}
    local Security = YUI.API and YUI.API.Security
    local IsSecretValue = Security and Security.IsSecretValue

    local itemID = GetInventoryItemID and GetInventoryItemID(unit, slot)
    local icon = GetInventoryItemTexture and GetInventoryItemTexture(unit, slot)
    local startTime, duration, isEnabled
    if GetInventoryItemCooldown then
        startTime, duration, isEnabled = GetInventoryItemCooldown(unit, slot)
    end

    local secret = false
    if IsSecretValue then
        secret = IsSecretValue(itemID)
            or IsSecretValue(icon)
            or IsSecretValue(startTime)
            or IsSecretValue(duration)
            or IsSecretValue(isEnabled)
    end

    if secret then
        local changed = target.secret ~= true or target.available ~= false
        if activeOnly then
            changed = changed
                or target.equipped ~= false
                or target.isOnUse ~= false
                or target.itemDataPending ~= false
        end
        target.itemID = nil
        target.icon = nil
        target.startTime = 0
        target.duration = 0
        target.isEnabled = false
        target.available = false
        target.secret = true
        if activeOnly then
            target.equipped = false
            target.isOnUse = false
            target.itemDataPending = false
            target.requestedItemID = nil
        end
        return target, changed
    end

    startTime = startTime or 0
    duration = duration or 0
    if isEnabled == nil then isEnabled = true end
    local equipped = itemID ~= nil
    local isOnUse = false
    local itemDataPending = false
    if activeOnly and equipped then
        local classify = target.itemID ~= itemID
            or target.isOnUse == nil
            or refreshItemData == true
        if classify then
            local _, spellID = Item.GetSpell(itemID)
            isOnUse = type(spellID) == "number" and spellID > 0
            if not isOnUse and not Item.IsDataCachedByID(itemID) then
                itemDataPending = true
                if target.requestedItemID ~= itemID then
                    target.requestedItemID = itemID
                    Item.RequestLoadDataByID(itemID)
                end
            else
                target.requestedItemID = nil
            end
        else
            isOnUse = target.isOnUse == true
            itemDataPending = target.itemDataPending == true
        end
    elseif activeOnly then
        target.requestedItemID = nil
    end
    local available = equipped and (not activeOnly or isOnUse)
    local changed = target.itemID ~= itemID
        or target.icon ~= icon
        or target.startTime ~= startTime
        or target.duration ~= duration
        or target.isEnabled ~= isEnabled
        or target.available ~= available
        or target.secret ~= false
    if activeOnly then
        changed = changed
            or target.equipped ~= equipped
            or target.isOnUse ~= isOnUse
            or target.itemDataPending ~= itemDataPending
    end

    target.itemID = itemID
    target.icon = icon
    target.startTime = startTime
    target.duration = duration
    target.isEnabled = isEnabled
    target.available = available
    target.secret = false
    if activeOnly then
        target.equipped = equipped
        target.isOnUse = isOnUse
        target.itemDataPending = itemDataPending
    end
    return target, changed
end

function Item.ReadInventorySlotCooldown(unit, slot, target)
    return ReadInventorySlotCooldown(unit, slot, target, false, false)
end

function Item.ReadActiveInventorySlotCooldown(unit, slot, target, refreshItemData)
    return ReadInventorySlotCooldown(
        unit,
        slot,
        target,
        true,
        refreshItemData == true
    )
end

Legacy.GetItemIcon = Item.GetIcon
Legacy.GetItemName = Item.GetName
Legacy.GetItemNameByID = Item.GetNameByID
Legacy.GetItemSpell = Item.GetSpell
Legacy.GetItemUseEffectDurationSeconds = Item.GetUseEffectDurationSeconds
Legacy.GetItemMaxStackSize = Item.GetMaxStackSize
Legacy.GetItemLevel = Item.GetLevel
Legacy.GetItemCount = Item.GetCount
Legacy.GetItemCooldownInfo = Item.GetCooldown
Legacy.ReadItemCooldown = Item.ReadItemCooldown
Legacy.GetItemQualityColor = Item.GetQualityColor
Legacy.IsUsableItem = Item.IsUsable
Legacy.IsEquippableItem = Item.IsEquippable
Legacy.IsEquippedItem = Item.IsEquipped
Legacy.IsItemKeystoneByID = Item.IsKeystoneByID
Legacy.EquipItemByName = Item.EquipByName
Legacy.GetInventoryItemLink = Item.GetInventoryItemLink
Legacy.GetInventoryItemTexture = Item.GetInventoryItemTexture
Legacy.GetInventoryItemQuality = Item.GetInventoryItemQuality
Legacy.GetInventoryItemDurability = Item.GetInventoryItemDurability
Legacy.GetInventoryItemID = Item.GetInventoryItemID
Legacy.GetInventoryCooldown = Item.GetInventoryCooldown
Legacy.ReadInventorySlotCooldown = Item.ReadInventorySlotCooldown
