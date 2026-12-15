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

local Profession = YUI.API.Profession or {}
YUI.API.Profession = Profession

local Legacy = YUI.WOW_API
local lower = string.lower
local ipairs = ipairs
local tableInsert = table.insert

local MINING_SKILL_LINE_ID = 186
local SMELTING_SPELL_ID = 2656

local EXTRA_SPELL_BY_SKILL_LINE = {
    [182] = 2383, -- Herbalism tracking
    [MINING_SKILL_LINE_ID] = SMELTING_SPELL_ID,
}

local professionInfoTable = nil

-- Forever 1.60.1.70862: SkillLineAttributes exposes public rank/modifier fields.
-- No legacy name matching: an unknown or restricted skill remains unknown.
function Profession.GetSkillLineRank(skillLineID)
    if not (C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID) then return nil end
    local security = YUI.API.Security
    if not (security and security.SafeNumber) then return nil end
    local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, skillLineID)
    if not ok or security.IsSecretValue(info) or type(info) ~= "table" then return nil end
    local rank = security.SafeNumber(info.rank)
    if not rank then return nil end
    local temporary = security.SafeNumber(info.tempPoints) or 0
    local modifier = security.SafeNumber(info.modifier) or 0
    return rank + temporary + modifier, security.SafeNumber(info.maxRank)
end

local function GetSpellNameAndIcon(spellID)
    if not spellID then return nil end

    if GetSpellInfo then
        local spellName, _, iconID = GetSpellInfo(spellID)
        return spellName, iconID
    end

    if C_Spell and C_Spell.GetSpellName then
        local spellName = C_Spell.GetSpellName(spellID)
        local iconID = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID) or nil
        return spellName, iconID
    end

    return nil
end

local function GetSpellName(spellID)
    return GetSpellNameAndIcon(spellID)
end

local function IsSameProfessionLabel(skillName, professionLabel)
    if not skillName or not professionLabel then return false end
    return skillName == professionLabel or lower(skillName) == lower(professionLabel)
end

local function GetSkillLineProfessions()
    if not GetNumSkillLines or not GetSkillLineInfo then
        return nil, nil, nil, nil, nil, nil
    end

    local professions = {
        first = nil,
        second = nil,
        cooking = nil,
        firstAid = nil,
        fishing = nil,
    }

    for skillIndex = 1, GetNumSkillLines() do
        local skillName, isHeader, _, _, _, _, _, isAbandonable = GetSkillLineInfo(skillIndex)

        if skillName and not isHeader then
            if isAbandonable then
                if not professions.first then
                    professions.first = skillIndex
                else
                    professions.second = skillIndex
                end
            elseif IsSameProfessionLabel(skillName, PROFESSIONS_COOKING) then
                professions.cooking = skillIndex
            elseif IsSameProfessionLabel(skillName, PROFESSIONS_FIRST_AID) then
                professions.firstAid = skillIndex
            elseif IsSameProfessionLabel(skillName, PROFESSIONS_FISHING) then
                professions.fishing = skillIndex
            end
        end
    end

    return professions.first, professions.second, nil, professions.fishing, professions.cooking, professions.firstAid
end

function Profession.GetProfessions()
    if YUI.IsRetail then
        if GetProfessions then
            return GetProfessions()
        end
        return nil, nil, nil, nil, nil, nil
    end

    if YUI.IsMists then
        if GetProfessions then
            return GetProfessions()
        end
        return GetSkillLineProfessions()
    end

    if YUI.IsWrath then
        return GetSkillLineProfessions()
    end

    if GetProfessions then
        return GetProfessions()
    end
    return GetSkillLineProfessions()
end

function Profession.GetClassicProfessionInfoMap()
    if professionInfoTable ~= nil then return professionInfoTable end

    professionInfoTable = {}
    local professionMap = {
        { spellIds = { 3273, 3274, 7924, 10846, 27028, 45542, 74559, 110406, 158741, 195113 }, skillLine = 129, texture = 135966 },
        { spellIds = { 2018, 3100, 3538, 9785, 29844, 51300, 76666, 110396, 158737, 195097 }, skillLine = 164, texture = 136241 },
        { spellIds = { 2108, 3104, 3811, 10662, 32549, 51302, 81199, 110423, 158752, 195119 }, skillLine = 165, texture = 133611 },
        { spellIds = { 2259, 3101, 3464, 11611, 28596, 51304, 80731, 105206 }, skillLine = 171, texture = 136240 },
        { spellIds = { 9134 }, extraSpellId = 2383, skillLine = 182, texture = 136246 },
        { spellIds = { 32606, 2575, 2576, 3564, 10248 }, extraSpellId = SMELTING_SPELL_ID, skillLine = MINING_SKILL_LINE_ID, texture = 136248 },
        { spellIds = { 4036, 4037, 4038, 12656, 30350, 51306, 82774, 110403, 158739, 195112 }, skillLine = 202, texture = 136243 },
        { spellIds = { 7411, 7412, 7413, 13920, 28029, 51313, 74258, 110400, 158716, 195096 }, skillLine = 333, texture = 136244 },
        { spellIds = { 7620 }, skillLine = 356, texture = 136245 },
        { spellIds = { 2550, 3102, 3413, 18260, 33359, 51296, 88053, 104381, 158765, 195128 }, skillLine = 185, texture = 133971 },
        { spellIds = { 3908, 3909, 3910, 12180, 26790, 51309, 75156, 110426, 158758, 195126 }, skillLine = 197, texture = 136249 },
        { spellIds = { 8613 }, skillLine = 393, texture = 134366 },
    }

    tableInsert(professionMap, { spellIds = { 25229, 25230, 28894, 28895, 28897, 51311, 73318, 110420, 158750, 195116 }, skillLine = 755, texture = 134071 })
    tableInsert(professionMap, { spellIds = { 45357, 45358, 45359, 45360, 45361, 45363, 86008, 110417, 158748, 195115 }, skillLine = 773, texture = 237171 })
    tableInsert(professionMap, { spellIds = { 78670, 89721, 89722, 89718, 89720, 89719, 88961 }, skillLine = 794, texture = 441139 })

    for _, prof in ipairs(professionMap) do
        for _, spellID in ipairs(prof.spellIds) do
            local spellName, iconID = GetSpellNameAndIcon(spellID)

            if spellName and (not prof.texture or prof.texture == iconID) then
                professionInfoTable[spellName] = prof
                break
            end
        end
    end

    return professionInfoTable
end

local function GetProfessionInfoFromGlobal(index, includeExtraSpell)
    if not GetProfessionInfo then return nil end

    local skillName, texture, skillRank, skillMaxRank, _, _, skillLine = GetProfessionInfo(index)
    local extraSpellId = includeExtraSpell and EXTRA_SPELL_BY_SKILL_LINE[skillLine] or nil
    return skillLine, skillName, skillRank, skillMaxRank, texture, extraSpellId
end

local function GetProfessionInfoFromSkillLine(index)
    if not GetSkillLineInfo then return nil end

    local skillName, _, _, skillRank, _, _, skillMaxRank = GetSkillLineInfo(index)
    local info = Profession.GetClassicProfessionInfoMap()[skillName] or {}
    return info.skillLine, skillName, skillRank, skillMaxRank, info.texture, info.extraSpellId
end

function Profession.GetProfessionInfo(index)
    if not index then return nil end

    if YUI.IsForever then
        return GetProfessionInfoFromGlobal(index, true)
    end

    if YUI.IsRetail then
        return GetProfessionInfoFromGlobal(index, false)
    end

    if YUI.IsMists then
        return GetProfessionInfoFromGlobal(index, true) or GetProfessionInfoFromSkillLine(index)
    end

    if YUI.IsWrath then
        return GetProfessionInfoFromSkillLine(index)
    end

    return GetProfessionInfoFromGlobal(index, true) or GetProfessionInfoFromSkillLine(index)
end

function Profession.GetOpenName(name, skillLineID, extraSpellId, preferExtraSpell)
    if YUI.IsRetail then
        return name
    end

    if YUI.IsMists or YUI.IsWrath then
        local fallback = skillLineID == MINING_SKILL_LINE_ID and "Smelting" or name

        if extraSpellId and (preferExtraSpell or skillLineID == MINING_SKILL_LINE_ID) then
            return GetSpellName(extraSpellId) or fallback
        end

        return fallback
    end

    return name
end

-- 从 Forever 已学专业的实际法术书条目解析动作，优先制作入口。
function Profession.GetProfessionSpellID(index)
    if not YUI.IsForever or not index or not GetProfessionInfo or not C_SpellBook
        or not C_SpellBook.GetSpellBookItemInfo or not Enum or not Enum.SpellBookSpellBank then return nil end
    local _, _, _, _, count, offset = GetProfessionInfo(index)
    if (issecretvalue and (issecretvalue(count) or issecretvalue(offset)))
        or type(count) ~= "number" or type(offset) ~= "number" then return nil end
    local fallback
    for slot = offset + 1, offset + count do
        local info = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
        local spellID = info and info.spellID
        if spellID and not (issecretvalue and issecretvalue(spellID)) and type(spellID) == "number"
            and Enum.SpellBookItemType and info.itemType == Enum.SpellBookItemType.Spell then
            fallback = fallback or spellID
            if C_TradeSkillUI and C_TradeSkillUI.CanTradeSkillShowCraftingUI
                and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spellID) then return spellID end
        end
    end
    return fallback
end

local function ToggleRetailProfessionFrame(skillLineID)
    if not skillLineID or not C_TradeSkillUI or not C_TradeSkillUI.OpenTradeSkill then
        return nil
    end

    local isShown = ProfessionsFrame and ProfessionsFrame:IsShown()
    if isShown and C_TradeSkillUI.GetBaseProfessionInfo then
        local info = C_TradeSkillUI.GetBaseProfessionInfo()
        if info and info.professionID == skillLineID then
            if C_TradeSkillUI.CloseTradeSkill then
                C_TradeSkillUI.CloseTradeSkill()
            elseif ProfessionsFrame then
                HideUIPanel(ProfessionsFrame)
            end
            return true
        end
    end

    return C_TradeSkillUI.OpenTradeSkill(skillLineID)
end

local function ToggleClassicProfessionFrame(name)
    if CastSpellByName and name then
        return CastSpellByName(name)
    end
    return nil
end

function Profession.ToggleProfessionFrame(name, skillLineID)
    if YUI.IsRetail then
        return ToggleRetailProfessionFrame(skillLineID)
    end

    if YUI.IsMists then
        return ToggleClassicProfessionFrame(name)
    end

    if YUI.IsWrath then
        return ToggleClassicProfessionFrame(name)
    end

    if C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill and skillLineID then
        return C_TradeSkillUI.OpenTradeSkill(skillLineID)
    end
    return ToggleClassicProfessionFrame(name)
end

-- Forever 1.60.1.70938: recipe 1229737 creates item 279981 from one Simple Wood.
-- Bag-only, public counts; unknown/restricted values remain nil. No scans or polling.
function Profession.ReadCampfire(target)
    if not YUI.IsForever then return nil end
    target = target or {}
    local security, item = YUI.API.Security, YUI.API.Item
    if not (security and security.SafeNumber and security.IsSecretValue and security.SafeBoolean) then return nil end
    local function Count(id)
        if not (item and item.GetCount and security and security.SafeNumber) then return nil end
        local count = security.SafeNumber(item.GetCount(id, false, false, false, false))
        return count and count >= 0 and count or nil
    end
    target.recipeID, target.itemID = 1229737, 279981
    target.woodID, target.toolID, target.required = 4470, 4471, 1
    target.wood, target.kits, target.tools = Count(4470), Count(279981), Count(4471)
    target.learned = false
    local p1, p2, p3, p4, p5, p6, p7 = Profession.GetProfessions()
    for _, index in pairs({p1, p2, p3, p4, p5, p6, p7}) do
        if security.SafeNumber(Profession.GetProfessionInfo(index)) == 185 then target.learned = true; break end
    end
    -- Recipe-window data is context-dependent and can report unlearned before cooking opens.
    -- The spell adapter reads player knowledge independently of the active profession window.
    local spell = YUI.API.Spell
    target.recipeLearned = nil
    if spell and spell.IsKnown then target.recipeLearned = security.SafeBoolean(spell.IsKnown(target.recipeID)) end
    target.recipeRestricted = target.recipeLearned == nil
    target.canCraft = target.learned and target.recipeLearned == true
        and target.wood ~= nil and target.wood >= target.required
        and target.tools ~= nil and target.tools > 0 or false
    return target
end

-- Bind this description to a native secure macro host before the hardware click.
-- Calling the protected APIs from an addon callback (including pcall) is not equivalent.
function Profession.GetCampfireCraftAction()
    if not YUI.IsForever then return nil end
    local trade = C_TradeSkillUI
    if not trade or not trade.OpenTradeSkill or not trade.CraftRecipe then return nil end
    return {kind = "macro", macrotext = "/run if C_TradeSkillUI.OpenTradeSkill(185) then C_TradeSkillUI.CraftRecipe(1229737,1) end"}
end

Legacy.GetProfessions = Profession.GetProfessions
Legacy.GetWrathProfessionInfo = Profession.GetClassicProfessionInfoMap
Legacy.GetProfessionInfo = Profession.GetProfessionInfo
Legacy.GetProfessionOpenName = Profession.GetOpenName
Legacy.ToggleProfessionFrame = Profession.ToggleProfessionFrame
