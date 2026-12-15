do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.productEnabled then
        return
    end
end
-------------------------------------------------------------------------------
--- YUI 拍卖行购买助手
--- 用于快速搜索和购买拍卖行物品
-------------------------------------------------------------------------------

local ADDON_NAME, addonNs = ...
local ns = _G.YUI or addonNs
local YUI = ns
local GUI2 = ns.GUI2
local Components = ns.Components
local L = ns.Locale and ns.Locale:Get("AuctionHelper") or setmetatable({}, { __index = function(_, key) return tostring(key) end })
local OWNED_LABEL = ns.Locale and ns.Locale.Resolve and ns.Locale:Resolve("Core", "common.owned") or "Owned"
local PRODUCT_ID = ns.GetAddonProductId and ns:GetAddonProductId(ADDON_NAME, "auction_helper")
    or ns.ProductId or "auction_helper"
local TOOLBOX_MANAGED = PRODUCT_ID == "suite" or PRODUCT_ID == "toolbox"
local FOREVER_CATALOG = ns.IsForever and ns.AuctionHelperForeverData
-- 无限服数据未加载时不回退到正式服物品。
if ns.IsForever and not FOREVER_CATALOG then return end

-- 缓存全局函数
local GetItemIcon = GetItemIcon or C_Item.GetItemIconByID
local GetItemCount = YUI.API.Item.GetCount
local C_AuctionHouse = C_AuctionHouse

-------------------------------------------------------------------------------
-- DB Abstraction
-------------------------------------------------------------------------------
local DB = {}
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local DEFAULT_ITEM_FONT = LSM and LSM.GetDefault and LSM:GetDefault("font") or "default"
local DEFAULT_DB = {
    defaultCollapsed = false,
    recipeTrackingEnabled = true,
    recipeHighestOnly = false,
    showTagText = true,
    categoryStyle = "background",
    themeStyle = "auto",
    browseResultsFontSizeEnabled = false,
    browseResultsMoneyFontSizeEnabled = false,
    browseResultsFontSize = 16,
    tagFont = DEFAULT_ITEM_FONT,
    quantityFont = DEFAULT_ITEM_FONT,
    quantityFontSize = 11,
}

local ITEM_BUTTON_SIZE, ITEM_SPACING = 36, 4
local function ClampQuantityFontSize(value)
    value = tonumber(value) or 11
    if value ~= value then value = 11 end
    return math.max(8, math.min(18, math.floor(value + 0.5)))
end

local BROWSE_RESULTS_FONT_SIZE_MIN = 14
local BROWSE_RESULTS_FONT_SIZE_MAX = 16
local BROWSE_RESULTS_FONT_SIZE_DEFAULT = 16

local function ClampBrowseResultsFontSize(value)
    value = tonumber(value) or BROWSE_RESULTS_FONT_SIZE_DEFAULT
    value = math.floor(value + 0.5)
    if value < BROWSE_RESULTS_FONT_SIZE_MIN then return BROWSE_RESULTS_FONT_SIZE_MIN end
    if value > BROWSE_RESULTS_FONT_SIZE_MAX then return BROWSE_RESULTS_FONT_SIZE_MAX end
    return value
end

local function GetProfile()
    if ns.DB and ns.DB.GetProfile then
        local profile = ns.DB:GetProfile(PRODUCT_ID)
        if type(profile) == "table" then
            return profile
        end
    end
    return nil
end

function DB:Get()
    local profile = GetProfile()
    if type(profile) ~= "table" then
        return DEFAULT_DB
    end
    if type(profile.AuctionHelper) ~= "table" then
        profile.AuctionHelper = {}
    end
    for key, value in pairs(DEFAULT_DB) do
        if profile.AuctionHelper[key] == nil then
            profile.AuctionHelper[key] = value
        end
    end
    profile.AuctionHelper.browseResultsFontSize = ClampBrowseResultsFontSize(profile.AuctionHelper.browseResultsFontSize)
    profile.AuctionHelper.browseResultsFontSizeEnabled = profile.AuctionHelper.browseResultsFontSizeEnabled == true
    profile.AuctionHelper.browseResultsMoneyFontSizeEnabled = profile.AuctionHelper.browseResultsMoneyFontSizeEnabled == true
    profile.AuctionHelper.quantityFontSize = ClampQuantityFontSize(profile.AuctionHelper.quantityFontSize)
    profile.AuctionHelper.recipeTrackingEnabled = profile.AuctionHelper.recipeTrackingEnabled ~= false
    profile.AuctionHelper.recipeHighestOnly = profile.AuctionHelper.recipeHighestOnly == true
    if type(profile.AuctionHelper.tagFont) ~= "string" or profile.AuctionHelper.tagFont == "" or profile.AuctionHelper.tagFont == "default" then profile.AuctionHelper.tagFont = DEFAULT_ITEM_FONT end
    if type(profile.AuctionHelper.quantityFont) ~= "string" or profile.AuctionHelper.quantityFont == "" or profile.AuctionHelper.quantityFont == "default" then profile.AuctionHelper.quantityFont = DEFAULT_ITEM_FONT end
    return profile.AuctionHelper
end

local function ResolveItemFont(value)
    if value == "default" then value = DEFAULT_ITEM_FONT end
    if value == "damage" and DAMAGE_TEXT_FONT then return DAMAGE_TEXT_FONT end
    if value == "standard" and STANDARD_TEXT_FONT then return STANDARD_TEXT_FONT end
    if type(value)=="string" and (value:find("\\",1,true) or value:find("/",1,true)) then return value end
    return (LSM and (LSM:Fetch("font", value, true) or LSM:Fetch("font", DEFAULT_ITEM_FONT, true))) or GUI2.Fonts.normal
end

local function ApplyItemFont(text, value, size)
    local path = ResolveItemFont(value)
    if not text.yuiAuctionFontShadow then
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
        text.yuiAuctionFontShadow = true
    end
    local oldPath, oldSize, oldFlags = text:GetFont()
    if oldPath == path and oldSize == size and oldFlags == "OUTLINE" then return false end
    local ok, applied = pcall(text.SetFont, text, path, size, "OUTLINE")
    if not ok or applied == false then text:SetFont(GUI2.Fonts.normal, size, "OUTLINE") end
    return true
end

local function ApplyQuantityFont(text, db)
    db = db or DB:Get()
    return ApplyItemFont(text, db.quantityFont, db.quantityFontSize)
end

local function FitQuantityText(text)
    text:SetScale(1)
    local width = text:GetStringWidth()
    if width > ITEM_BUTTON_SIZE - 2 then text:SetScale((ITEM_BUTTON_SIZE - 2) / width) end
end

function DB:IsEnabled()
    if Components and Components.GetStoreValue then
        local isEnabled = Components:GetStoreValue("AuctionHelper", nil, PRODUCT_ID)
        if isEnabled ~= nil then return isEnabled == true end
    end
    if Components and Components.features and Components.features["AuctionHelper"] then
        return Components.features["AuctionHelper"].default == true
    end
    return false
end

local DATA = FOREVER_CATALOG and FOREVER_CATALOG.data or {
    {
        key = "buffs",
        nameKey = "category.buffs",
        bgColor = "CC6600",
        rows = {
            {
                { id = {241320, 241321}, tagKey = "tag.versatility" },
                { id = {241326, 241327}, tagKey = "tag.critical" },
                { id = {241322, 241323}, tagKey = "tag.mastery" },
                { id = {241324, 241325}, tagKey = "tag.haste" },
                { id = {259085}, tagKey = "tag.rune" },
                { id = {272195, 272194}, tagKey = "tag.raid" },
            },
            {
                { id = {243735, 243736}, tagKey = "tag.healing" },
                { id = {243733, 243734}, tagKey = "tag.stats" },
                { id = {243737, 243738}, tagKey = "tag.damage" },
                { id = {237369, 237367}, tagKey = "tag.blunt" },
                { id = {237371, 237370}, tagKey = "tag.blade" },
                { id = {237373, 237372}, tagKey = "tag.finesse" },
            }
        }
    },
    {
        key = "food",
        nameKey = "category.food",
        bgColor = "339933",
        rows = {
            {
                { id = 255845, tagKey = "tag.primary" },
                { id = 255846, tagKey = "tag.primary" },
                { id = 275264, tagKey = "tag.secondary" },
                { id = 275265, tagKey = "tag.secondary" },
                { id = 275266, tagKey = "tag.secondary" },
                { id = 242272, tagKey = "tag.secondary" },
                { id = 242273, tagKey = "tag.secondary" },
            },
            {
                { id = 242275, tagKey = "tag.primary" },
                { id = 255848, tagKey = "tag.secondary" },
                { id = 242274, tagKey = "tag.secondary" },
                { id = 242277, tagKey = "tag.haste" },
                { id = 242286, tagKey = "tag.haste" },
                { id = 242278, tagKey = "tag.critical" },
                { id = 242283, tagKey = "tag.critical" },
                { id = 242287, tagKey = "tag.critical" },
            },
            {
                { id = 242276, tagKey = "tag.versatility" },
                { id = 242280, tagKey = "tag.versatility" },
                { id = 242284, tagKey = "tag.versatility" },
                { id = 242281, tagKey = "tag.mastery" },
                { id = 242285, tagKey = "tag.mastery" },
                -- { id = 242291, tagKey = "tag.mastery_vers" },
                -- { id = 242293, tagKey = "tag.haste_vers" },
                { id = 242299, tagKey = "tag.speed" },
                { id = 242298, tagKey = "tag.speed" },
                { id = 242289, tagKey = "tag.meat" },
            }
        }
    },
    {
        key = "potions",
        nameKey = "category.potions",
        bgColor = "8E44AD",
        rows = {
            {
                { id = { 241308, 241309 }, tagKey = "tag.primary" },
                { id = { 241288, 241289 }, tagKey = "tag.secondary" },
                { id = { 271887, 271886 }, tagKey = "tag.versatility" },
                { id = { 271890, 271889 }, tagKey = "tag.shadow_damage" },
                { id = { 241296, 241297 }, tagKey = "tag.damage" },
                { id = { 241286, 241287 }, tagKey = "tag.shield" },
                { id = { 241292, 241293 }, tagKey = "tag.primary" },
            },
            {
                { id = { 271884, 271883 }, tagKey = "tag.health" },
                { id = { 241304, 241305 }, tagKey = "tag.health" },
                { id = 241299, tagKey = "tag.health" },
                { id = { 241300, 241301 }, tagKey = "tag.mana" },
                { id = { 241294, 241295 }, tagKey = "tag.mana" },
                { id = { 241306, 241307 }, tagKey = "tag.serum" },
                { id = { 241338, 241339 }, tagKey = "tag.slow_fall" },
                { id = { 241302, 241303 }, tagKey = "tag.invisible" },
            }
        }
    },
    {
        key = "diamonds",
        nameKey = "category.diamonds",
        bgColor = "2266AA",
        rows = {
            {
                { id = {240968, 240969}, tagKey = "tag.mana" },
                { id = {240970, 240971}, tagKey = "tag.armor" },
                { id = {240966, 240967}, tagKey = "tag.crit_effect" },
                { id = {240982, 240983}, tagKey = "tag.primary" },
            }
        }
    },
    {
        key = "bloodstones",
        nameKey = "category.bloodstones",
        bgColor = "CC3333",
        rows = {
            {
                { id = 241142, tagKey = "tag.resolve" },
                { id = 241143, tagKey = "tag.perception" },
                { id = 241144, tagKey = "tag.tenacity" },
            }
        }
    },
    {
        key = "high_gems",
        nameKey = "category.high_gems",
        bgColor = "CC6600",
        rows = {
            { 
                { id = {240903,240904}, tagKey = "tag.critical", enUSShortTagKey = "tag.critical_short" },
                { id = {240907,240908}, tagKey = "tag.crit_mastery" },
                { id = {240905,240906}, tagKey = "tag.crit_haste" },
                { id = {240909,240910}, tagKey = "tag.crit_vers" },
                { id = {240895,240896}, tagKey = "tag.mastery", enUSShortTagKey = "tag.mastery_short" },
                { id = {240897,240898}, tagKey = "tag.mastery_crit" },
                { id = {240899,240900}, tagKey = "tag.mastery_haste" },
                { id = {240901,240902}, tagKey = "tag.mastery_vers" },
            },
            { 
                { id = {240887,240888}, tagKey = "tag.haste", enUSShortTagKey = "tag.haste_short" },
                { id = {240889,240890}, tagKey = "tag.haste_crit" },
                { id = {240891,240892}, tagKey = "tag.haste_mastery" },
                { id = {240893,240894}, tagKey = "tag.haste_vers" },
                { id = {240911,240912}, tagKey = "tag.versatility", enUSShortTagKey = "tag.versatility_short" },
                { id = {240913,240914}, tagKey = "tag.vers_crit" },
                { id = {240917,240918}, tagKey = "tag.vers_mastery" },
                { id = {240915,240916}, tagKey = "tag.vers_haste" },
            },
        }
    },
    {
        key = "low_gems",
        nameKey = "category.low_gems",
        bgColor = "339933",
        rows = {
            { 
                { id = {240871,240872}, tagKey = "tag.critical", enUSShortTagKey = "tag.critical_short" },
                { id = {240875,240876}, tagKey = "tag.crit_mastery" },
                { id = {240873,240874}, tagKey = "tag.crit_haste" },
                { id = {240877,240878}, tagKey = "tag.crit_vers" },
                { id = {240863,240864}, tagKey = "tag.mastery", enUSShortTagKey = "tag.mastery_short" },
                { id = {240865,240866}, tagKey = "tag.mastery_crit" },
                { id = {240867,240868}, tagKey = "tag.mastery_haste" },
                { id = {240869,240870}, tagKey = "tag.mastery_vers" },
            },
            { 
                { id = {240855,240856}, tagKey = "tag.haste", enUSShortTagKey = "tag.haste_short" },
                { id = {240857,240858}, tagKey = "tag.haste_crit" },
                { id = {240859,240860}, tagKey = "tag.haste_mastery" },
                { id = {240861,240862}, tagKey = "tag.haste_vers" },
                { id = {240879,240880}, tagKey = "tag.versatility", enUSShortTagKey = "tag.versatility_short" },
                { id = {240881,240882}, tagKey = "tag.vers_crit" },
                { id = {240885,240886}, tagKey = "tag.vers_mastery" },
                { id = {240883,240884}, tagKey = "tag.vers_haste" },
            },
        }
    },
    {
        key = "enchant_weapon",
        nameKey = "category.enchant_weapon",
        bgColor = "9933CC",
        rows = {
            {
                { id = {244028, 244029}, tagKey = "tag.primary" },
                { id = {273072, 273071}, tagKey = "tag.secondary" },
                { id = {243970, 243971}, tagKey = "tag.critical" },
                { id = {244030, 244031}, tagKey = "tag.mastery" },
                { id = {243972, 243973}, tagKey = "tag.haste" },
                { id = {244001, 244000}, tagKey = "tag.versatility" },
                { id = {243998, 243999}, tagKey = "tag.damage" },
                { id = {243996, 243997}, tagKey = "tag.healing" },
            },
            {
                { id = {243968, 243969}, tagKey = "tag.bleed" },
                { id = {244026, 244027}, tagKey = "tag.flame" },
                { id = {257745, 257746}, tagKey = "tag.eagle_eye" },
                { id = {257747, 257748}, tagKey = "tag.cat_eye" },
                { id = {257749, 257750}, tagKey = "tag.poison" },
                { id = {257751, 257752}, tagKey = "tag.shock" },
            }
        }
    },
    {
        key = "enchant_helm",
        nameKey = "category.enchant_helm",
        bgColor = "9933CC",
        rows = {
            {
                { id = {243980, 243981}, tagKey = "tag.speed" },
                { id = {243950, 243951}, tagKey = "tag.leech" },
                { id = {244006, 244007}, tagKey = "tag.avoidance" },
                { id = {243978, 243979}, tagKey = "tag.speed" },
                { id = {243948, 243949}, tagKey = "tag.leech" },
                { id = {244004, 244005}, tagKey = "tag.avoidance" },
            }
        }
    },
    {
        key = "enchant_shoulder",
        nameKey = "category.enchant_shoulder",
        bgColor = "9933CC",
        rows = {
            {
                { id = {243962, 243963}, tagKey = "tag.speed" },
                { id = {244020, 244021}, tagKey = "tag.leech" },
                { id = {243990, 243991}, tagKey = "tag.avoidance" },
                { id = {243960, 243961}, tagKey = "tag.speed" },
                { id = {244018, 244019}, tagKey = "tag.leech" },
                { id = {243988, 243989}, tagKey = "tag.avoidance" },
            }
        }
    },
    {
        key = "enchant_chest",
        nameKey = "category.enchant_chest",
        bgColor = "9933CC",
        rows = {
            {
                { id = {243976, 243977}, tagKey = "tag.primary" },
                { id = {243974, 243975}, tagKey = "tag.agility" },
                { id = {243946, 243947}, tagKey = "tag.strength" },
                { id = {244002, 244003}, tagKey = "tag.intellect" },
            }
        }
    },
    {
        key = "enchant_legs",
        nameKey = "category.enchant_legs",
        bgColor = "9933CC",
        rows = {
            {
                { id = {244642, 244643}, tagKey = "tag.armor" },
                { id = {244640, 244641}, tagKey = "tag.stamina" },
                { id = {244644, 244645}, tagKey = "tag.lesser" },
                { id = {240154, 240155}, tagKey = "tag.mana" },
                { id = {240094, 240095}, tagKey = "tag.stamina" },
                { id = {240156, 240157}, tagKey = "tag.lesser" },
            }
        }
    },
    {
        key = "enchant_boots",
        nameKey = "category.enchant_boots",
        bgColor = "9933CC",
        rows = {
            {
                { id = {244008, 244009}, tagKey = "tag.speed" },
                { id = {243982, 243983}, tagKey = "tag.leech" },
                { id = {243952, 243953}, tagKey = "tag.avoidance" },
            }
        }
    },
    {
        key = "enchant_gloves",
        nameKey = "category.enchant_gloves",
        bgColor = "9933CC",
        rows = {
            {
                { id = 34330, tagKey = "tag.stamina" },
            }
        }
    },
    {
        key = "enchant_ring",
        nameKey = "category.enchant_ring",
        bgColor = "9933CC",
        rows = {
            {
                { id = {243986, 243987}, tagKey = "tag.critical" },
                { id = {243958, 243959}, tagKey = "tag.mastery" },
                { id = {244014, 244015}, tagKey = "tag.haste" },
                { id = {244016, 244017}, tagKey = "tag.versatility" },
                { id = {243956, 243957}, tagKey = "tag.crit_effect" },
            },
            {
                { id = {243984, 243985}, tagKey = "tag.critical" },
                { id = {243954, 243955}, tagKey = "tag.mastery" },
                { id = {244010, 244011}, tagKey = "tag.haste" },
                { id = {244012, 244013}, tagKey = "tag.versatility" },
            }
        }
    },
    {
        key = "enchant_tool",
        nameKey = "category.enchant_tool",
        bgColor = "9933CC",
        rows = {
            {
                { id = {244024, 244025}, tagKey = "tag.ingenuity" },
                { id = {243966, 243967}, tagKey = "tag.resourcefulness" },
                { id = {243994, 243995}, tagKey = "tag.multicraft" },
                { id = {243964, 243965}, tagKey = "tag.perception" },
                { id = {244022, 244023}, tagKey = "tag.skill" },
                { id = {243992, 243993}, tagKey = "tag.finesse" },
            }
        }
    },
    {
        key = "other",
        nameKey = "category.other",
        bgColor = "607D8B",
        rows = {
            {
                { id = 244639, tagKey = "tag.bloodlust" },
                -- { id = 219905, tagKey = "tag.bloodlust" },
                { id = {248486, 269586}, tagKey = "tag.battle_res" },
                { id = 132514, tagKey = "tag.repair" },
                { id = 260232, tagKey = "tag.key"},
                { id = {245799, 245800}, tagKey = "tag.silvermoon" },
                { id = {245793, 245794}, tagKey = "tag.singularity"},
                { id = {245795, 245796}, tagKey = "tag.harai" },
                { id = {245797, 245798}, tagKey = "tag.aman" },
            }
        }
    },
    {
        key = "missive_gear",
        nameKey = "category.missive_gear",
        bgColor = "339933",
        rows = {
            {
                { id = {245789, 245790}, tagKey = "tag.crit_mastery" },
                { id = {245785, 245786}, tagKey = "tag.crit_haste" },
                { id = {245791, 245792}, tagKey = "tag.crit_vers" },
                { id = {245783, 245784}, tagKey = "tag.haste_mastery" },
                { id = {245781, 245782}, tagKey = "tag.haste_vers" },
                { id = {245787, 245788}, tagKey = "tag.mastery_vers" },
            }
        }
    },
    {
        key = "missive_tool",
        nameKey = "category.missive_tool",
        bgColor = "008B8B",
        rows = {
            {
                { id = {245820, 245821}, tagKey = "tag.speed" },
                { id = {245818, 245819}, tagKey = "tag.multicraft" },
                { id = {245814, 245815}, tagKey = "tag.ingenuity" },
                { id = {245826, 245827}, tagKey = "tag.skill" },
                { id = {245816, 245817}, tagKey = "tag.resourcefulness" },
                { id = {245824, 245825}, tagKey = "tag.perception" },
                { id = {245822, 245823}, tagKey = "tag.finesse" },
            }
        }
    },
    {
        key = "embellishments",
        nameKey = "category.embellishments",
        bgColor = "8E44AD",
        rows = {
            {
                { id = {244603, 244604}, tagKey = "tag.mount" },
                { id = {244607, 244608}, tagKey = "tag.spore" },
                { id = {244674, 244675}, tagKey = "tag.devour" },
                { id = {240166, 240167}, tagKey = "tag.duskweave" },
                { id = {240164, 240165}, tagKey = "tag.dawnweave" },
                { id = {251489, 251490}, tagKey = "tag.jewel" },
                
            },
            {
                { id = {245871, 245872}, tagKey = "tag.blood" },
                { id = {245875, 245876}, tagKey = "tag.hunt" },
                { id = {245877, 245878}, tagKey = "tag.decay" },
                { id = {245873, 245874}, tagKey = "tag.void" },
                { id = {248130}, tagKey = "tag.clear" },
                { id = {273060, 273059}, tagKey = "tag.hunter" },
            }
        }
    },
    {
        key = "engineering_gears",
        nameKey = "category.engineering_gears",
        bgColor = "2266AA",
        rows = {
            {
                { id = {244697, 244698}, tagKey = "tag.critical" },
                { id = {244699, 244700}, tagKey = "tag.haste" },
                { id = {244703, 244704}, tagKey = "tag.versatility" },
                { id = {244701, 244702}, tagKey = "tag.mastery" },
            }
        }
    },
}

local TABS = FOREVER_CATALOG and FOREVER_CATALOG.tabs or {
    { nameKey = "tab.consumables.name", icon = "consumable", categories = {"buffs", "food", "potions", "other"} },
    { nameKey = "tab.gems.name", icon = "gem", categories = {"diamonds", "bloodstones", "high_gems", "low_gems"} },
    { nameKey = "tab.enchants.name", icon = "enchant", categories = {"enchant_weapon", "enchant_helm", "enchant_shoulder", "enchant_chest", "enchant_legs", "enchant_boots", "enchant_gloves", "enchant_ring", "enchant_tool"} },
    { nameKey = "tab.crafting.name", icon = "crafting", categories = {"missive_gear", "missive_tool", "embellishments", "engineering_gears"} },
}

local Profiles = ns.AuctionHelperProfiles
if Profiles and Profiles.SetOfficialProfiles then
    Profiles:SetOfficialProfiles({
        {
            id = FOREVER_CATALOG and FOREVER_CATALOG.id or "recommended",
            revision = FOREVER_CATALOG and FOREVER_CATALOG.revision or 3,
            nameKey = FOREVER_CATALOG and FOREVER_CATALOG.nameKey or "profile.official_recommended",
            fallbackName = FOREVER_CATALOG and FOREVER_CATALOG.fallbackName or "12.1 Recommended List",
            data = DATA,
            tabs = TABS,
        },
    })
end

local function GetDefaultProfileName()
    return L["profile.default_name"]
end

local function GetShoppingFaction()
    local unitAPI = FOREVER_CATALOG and ns.API.Unit
    return unitAPI and unitAPI.UnitFactionGroup and unitAPI.UnitFactionGroup("player") or nil
end

local function GetVisibleShoppingRow(row, faction)
    if not FOREVER_CATALOG then return row end
    local visible = {}
    for _, item in ipairs(row) do
        local ids = item.ids or item.id
        local primaryID = type(ids) == "table" and ids[1] or ids
        local requiredFaction = FOREVER_CATALOG.itemFactions[primaryID]
        if not requiredFaction or requiredFaction == faction then
            visible[#visible + 1] = item
        end
    end
    return visible
end

local function CreateEditorConfig(onChanged, ownerFrame)
    return {
        getDB = function()
            return DB:Get()
        end,
        getDefaultName = GetDefaultProfileName,
        onChanged = onChanged,
        ownerFrame = ownerFrame,
    }
end

local function OpenShoppingEditor()
    local editor = ns.AuctionHelperEditor
    if not editor or type(editor.Open) ~= "function" then return false end
    editor:Open(CreateEditorConfig())
    return true
end

local previousSlashHandler = ns.HandleSlashCommand
function ns:HandleSlashCommand(msg)
    local command = tostring(msg or ""):match("^%s*(%S+)")
    if command and command:lower() == "shopping" then
        OpenShoppingEditor()
        return true
    end
    if previousSlashHandler then
        return previousSlashHandler(self, msg)
    end
    return false
end

local function GetActiveShoppingProfile()
    if not Profiles then return nil end
    return Profiles:GetActive(DB:Get(), GetDefaultProfileName())
end

local function ResolveEntryText(entry, field, keyField)
    if Profiles and Profiles.ResolveText then
        return Profiles:ResolveText(entry, field, keyField, L)
    end
    if type(entry) ~= "table" then return "" end
    return entry[field] or (entry[keyField] and L[entry[keyField]]) or ""
end

local DEFAULT_TAB_SHORT_KEYS = {
    ["tab.consumables.name"] = FOREVER_CATALOG and "forever.tab.consumables.short" or "tab.consumables.short",
    ["tab.gems.name"] = "tab.gems.short",
    ["tab.enchants.name"] = "tab.enchants.short",
    ["tab.crafting.name"] = "tab.crafting.short",
    ["forever.tab.elixirs.name"] = "forever.tab.elixirs.short",
    ["forever.tab.enhancements.name"] = "forever.tab.enhancements.short",
    ["forever.tab.materials.name"] = "forever.tab.materials.short",
    ["forever.tab.supplies.name"] = "forever.tab.supplies.short",
}

local function BuildTabLabel(tab)
    local text = ResolveEntryText(tab, "name", "nameKey")
    local shortKey = tab and DEFAULT_TAB_SHORT_KEYS[tab.nameKey]
    if shortKey then text = L[shortKey] end
    local preset = Profiles and Profiles:GetIconPreset(tab and tab.icon)
    if preset and preset.atlas then
        return ("|A:%s:16:16:0:1|a %s"):format(preset.atlas, text)
    end
    return text
end

local function ApplyOptionalFont(fontString, context)
    local appearance = ns.AuctionHelperAppearance
    return appearance and appearance:ApplyFont(fontString, context) or false
end

local function ParseHexColor(hex)
    if not hex then return 0.2, 0.4, 0.8, 0.8 end
    hex = hex:gsub("#", "")
    local r = tonumber(hex:sub(1, 2), 16) or 51
    local g = tonumber(hex:sub(3, 4), 16) or 102
    local b = tonumber(hex:sub(5, 6), 16) or 204
    return r / 255, g / 255, b / 255, 0.8
end

local browseResultsFontHooksInstalled = false
local browseResultsFontRefreshScheduled = false
local auctionHelperFeatureActive = false
local browseResultsFontTargets = setmetatable({}, { __mode = "k" })

local function IsBrowseResultsFontFeatureEnabled()
    if not (YUI.IsRetail or YUI.IsForever) or not auctionHelperFeatureActive or not DB:IsEnabled() then
        return false
    end

    return DB:Get().browseResultsFontSizeEnabled == true
end

local function GetBrowseResultsFontSize()
    return ClampBrowseResultsFontSize(DB:Get().browseResultsFontSize)
end

local function IsAuctionMoneyDisplayFrame(frame)
    return frame
        and frame.useAuctionHouseCopperValue == true
        and type(frame.SetAmount) == "function"
        and type(frame.GetAmount) == "function"
end

local function IsInsideAuctionMoneyDisplay(object)
    local parent = object and object.GetParent and object:GetParent()
    local depth = 0
    while parent and depth < 8 do
        if IsAuctionMoneyDisplayFrame(parent) then
            return true
        end

        parent = parent.GetParent and parent:GetParent()
        depth = depth + 1
    end

    return false
end

local function RememberOriginalFont(fontString, targetType)
    if fontString.yuiAuctionHelperOriginalFontSize ~= nil then
        if browseResultsFontTargets[fontString] == nil then
            browseResultsFontTargets[fontString] = targetType or "text"
        end
        return
    end

    local font, size, flags = fontString:GetFont()
    fontString.yuiAuctionHelperOriginalFont = font
    fontString.yuiAuctionHelperOriginalFontSize = tonumber(size) or BROWSE_RESULTS_FONT_SIZE_MIN
    fontString.yuiAuctionHelperOriginalFontFlags = flags
    browseResultsFontTargets[fontString] = targetType or "text"
end

local function SetFontStringSize(fontString, size, targetType)
    if not (fontString and fontString.GetFont and fontString.SetFont) then
        return
    end

    RememberOriginalFont(fontString, targetType)

    local font = fontString.yuiAuctionHelperOriginalFont
    local flags = fontString.yuiAuctionHelperOriginalFontFlags
    if not font then
        font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end

    fontString:SetFont(font, size, flags)
end

local function RestoreBrowseResultsFontSize(targetType)
    local targets = {}
    for fontString, storedType in pairs(browseResultsFontTargets) do
        if not targetType or storedType == targetType then
            targets[#targets + 1] = fontString
        end
    end

    for i = 1, #targets do
        local fontString = targets[i]
        if fontString and fontString.SetFont then
            local font = fontString.yuiAuctionHelperOriginalFont or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
            local size = fontString.yuiAuctionHelperOriginalFontSize or BROWSE_RESULTS_FONT_SIZE_MIN
            local flags = fontString.yuiAuctionHelperOriginalFontFlags
            fontString:SetFont(font, size, flags)
            fontString.yuiAuctionHelperOriginalFont = nil
            fontString.yuiAuctionHelperOriginalFontSize = nil
            fontString.yuiAuctionHelperOriginalFontFlags = nil
        end
        browseResultsFontTargets[fontString] = nil
    end
end

local function ApplyBrowseResultsFontSizeToObject(object, size, seen, depth, includeMoneyDisplay)
    if not object or seen[object] or (depth and depth > 8) then
        return
    end
    seen[object] = true

    if object.IsObjectType and object:IsObjectType("FontString") then
        local isMoneyFontString = IsInsideAuctionMoneyDisplay(object)
        if includeMoneyDisplay or not isMoneyFontString then
            SetFontStringSize(object, size, isMoneyFontString and "money" or "text")
        end
        return
    end

    if object.GetNumRegions and object.GetRegions then
        for i = 1, object:GetNumRegions() do
            ApplyBrowseResultsFontSizeToObject(select(i, object:GetRegions()), size, seen, (depth or 0) + 1, includeMoneyDisplay)
        end
    end

    if object.GetNumChildren and object.GetChildren then
        for i = 1, object:GetNumChildren() do
            local child = select(i, object:GetChildren())
            if includeMoneyDisplay or not IsAuctionMoneyDisplayFrame(child) then
                ApplyBrowseResultsFontSizeToObject(child, size, seen, (depth or 0) + 1, includeMoneyDisplay)
            end
        end
    end
end

local function HasInitializedScrollBoxView(scrollBox)
    if not scrollBox then return false end
    if type(scrollBox.HasView) == "function" then
        return scrollBox:HasView() == true
    end
    if type(scrollBox.GetView) == "function" then
        return scrollBox:GetView() ~= nil
    end
    return false
end

local function ForEachInitializedScrollBoxFrame(scrollBox, callback)
    if type(callback) ~= "function"
        or type(scrollBox and scrollBox.ForEachFrame) ~= "function"
        or not HasInitializedScrollBoxView(scrollBox) then
        return false
    end
    scrollBox:ForEachFrame(callback)
    return true
end

local function ApplyBrowseResultsFontSize()
    if not IsBrowseResultsFontFeatureEnabled() then
        RestoreBrowseResultsFontSize()
        return
    end

    local browseResultsFrame = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
    local itemList = browseResultsFrame and browseResultsFrame.ItemList
    if not itemList then
        return
    end

    local size = GetBrowseResultsFontSize()
    local includeMoneyDisplay = DB:Get().browseResultsMoneyFontSizeEnabled == true
    local seen = {}

    if not includeMoneyDisplay then
        RestoreBrowseResultsFontSize("money")
    end

    if itemList.HeaderContainer then
        ApplyBrowseResultsFontSizeToObject(itemList.HeaderContainer, size, seen, 0, includeMoneyDisplay)
    end

    ForEachInitializedScrollBoxFrame(itemList.ScrollBox, function(frame)
        ApplyBrowseResultsFontSizeToObject(frame, size, seen, 0, includeMoneyDisplay)
    end)
end

local function RunScheduledBrowseResultsFontRefresh()
    browseResultsFontRefreshScheduled = false
    ApplyBrowseResultsFontSize()
end

local function ScheduleBrowseResultsFontRefresh()
    if browseResultsFontRefreshScheduled then
        return
    end

    browseResultsFontRefreshScheduled = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0, RunScheduledBrowseResultsFontRefresh)
    else
        RunScheduledBrowseResultsFontRefresh()
    end
end

local function InstallBrowseResultsFontHooks()
    if browseResultsFontHooksInstalled or not (YUI.IsRetail or YUI.IsForever) then
        return
    end

    local browseResultsFrame = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
    local itemList = browseResultsFrame and browseResultsFrame.ItemList
    if not itemList then
        return
    end

    browseResultsFontHooksInstalled = true

    local scrollBox = itemList.ScrollBox
    local events = ScrollBoxListMixin and ScrollBoxListMixin.Event
    if scrollBox and scrollBox.RegisterCallback and events then
        if events.OnAcquiredFrame then
            scrollBox:RegisterCallback(events.OnAcquiredFrame, ScheduleBrowseResultsFontRefresh, itemList)
        end
        if events.OnInitializedFrame then
            scrollBox:RegisterCallback(events.OnInitializedFrame, ScheduleBrowseResultsFontRefresh, itemList)
        end
        if events.OnDataRangeChanged then
            scrollBox:RegisterCallback(events.OnDataRangeChanged, ScheduleBrowseResultsFontRefresh, itemList)
        end
    end

    if type(hooksecurefunc) == "function" then
        if itemList.RefreshScrollFrame then
            hooksecurefunc(itemList, "RefreshScrollFrame", ScheduleBrowseResultsFontRefresh)
        end
        if browseResultsFrame.UpdateBrowseResults then
            hooksecurefunc(browseResultsFrame, "UpdateBrowseResults", ScheduleBrowseResultsFontRefresh)
        end
        if browseResultsFrame.SetupTableBuilder then
            hooksecurefunc(browseResultsFrame, "SetupTableBuilder", ScheduleBrowseResultsFontRefresh)
        end
    end

    ScheduleBrowseResultsFontRefresh()
end

local function CreateUI()
    if ns.AuctionHelperFrame then return end
    
    local parent = AuctionHouseFrame
    if not parent then return end

    local helperWidth = 360
    local contentInset = 5
    local contentWidth = helperWidth - (contentInset * 2)
    local scrollBarReservedWidth = 20
    local itemColumns = 8
    local itemButtonSize = ITEM_BUTTON_SIZE
    local itemSpacing = ITEM_SPACING
    local itemGridWidth = (itemColumns * itemButtonSize) + ((itemColumns - 1) * itemSpacing)
    local itemGridInset = 10
    
    -- Forward declarations to ensure visibility across closures
    local RebuildTabContents
    local RebuildTabs
    local CreateTabContent
    local UpdateCounts
    local allItemButtons = {}
    local tabContentFrames = {}
    local tabWidget
    local selectedTabIndex = 1
    local shoppingFaction
    
    local db = DB:Get()
    local appearance = ns.AuctionHelperAppearance
    local optionalSkin = appearance:Resolve(db.themeStyle, { blizzardWindow = "auctionhouse" })
    local isSkinEnabled = appearance:IsDark(optionalSkin)
    local appearanceTexts = {}

    local function CreateAuctionText(parentFrame, text, sizeKey, colorKey, justifyH)
        local fontString = GUI2:CreateText(parentFrame, text, sizeKey, colorKey, justifyH)
        ApplyOptionalFont(fontString, optionalSkin)
        appearanceTexts[#appearanceTexts + 1] = fontString
        return fontString
    end
    
    local f = GUI2:CreateFrame(parent, { name = "YUI_AuctionHelperFrame" })
    f:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, 0)
    f:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", 2, 0)
    f:SetWidth(helperWidth)
    f:SetFrameLevel(parent:GetFrameLevel() + 20)
    appearance:Register(f, { blizzardWindow = "auctionhouse", themeProvider = function() return DB:Get().themeStyle end,
        nativeBorderOverflow = true, role = "helper" })
    
    ns.AuctionHelperFrame = f
    local search = ns.AuctionHelperSearch:Create(f, parent, function()
        return auctionHelperFeatureActive and DB:IsEnabled()
    end)
    
    -- Animation Group
    local iconSize = 14
    local btnSize = 16
    local animGroup = f:CreateAnimationGroup()
    local trans = animGroup:CreateAnimation("Translation")
    trans:SetDuration(0.2)
    trans:SetSmoothing("OUT")
    animGroup.trans = trans
    local alpha = animGroup:CreateAnimation("Alpha")
    alpha:SetDuration(0.2)
    alpha:SetSmoothing("OUT")
    animGroup.alpha = alpha
    f.animGroup = animGroup

    -- Expand Button (Attached to AuctionHouseFrame when collapsed)
    local expandBtn = GUI2:CreateButtonFrame(parent, { template = "BackdropTemplate" })
    expandBtn:SetFrameLevel(parent:GetFrameLevel() + 20)
    expandBtn:SetSize(20, 40)
    expandBtn:SetPoint("TOPLEFT", parent, "TOPRIGHT", 0, 0)
    expandBtn:Hide()
    
    if isSkinEnabled then
        GUI2:CreateBackdrop(expandBtn)
    else
        expandBtn:SetBackdrop({
            bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 }
        })
        expandBtn:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
        expandBtn:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
    end
    
    local expandIcon = GUI2:CreateTexture(expandBtn, { layer = "ARTWORK" })
    expandIcon:SetSize(iconSize, iconSize)
    expandIcon:SetPoint("CENTER")
    expandIcon:SetAtlas("uitools-icon-chevron-right")
    expandIcon:SetVertexColor(0.7, 0.7, 0.7)
    
    expandBtn:SetScript("OnEnter", function(self)
        expandIcon:SetVertexColor(1, 0.82, 0)
        if isSkinEnabled then
            local chrome = self.backdrop or self
            GUI2:SetBorderColor(chrome, "color.border.accent")
            chrome:SetBackdropColor(0.2, 0.2, 0.2, 1)
        else
            self:SetBackdropBorderColor(1, 0.82, 0, 1)
            self:SetBackdropColor(0.2, 0.2, 0.2, 0.9)
        end
    end)
    expandBtn:SetScript("OnLeave", function(self)
        expandIcon:SetVertexColor(0.7, 0.7, 0.7)
        if isSkinEnabled then
            local chrome = self.backdrop or self
            GUI2:SetBorderColor(chrome, "color.border.default")
            chrome:SetBackdropColor(GUI2:GetColor("color.control.bg"))
        else
            self:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
            self:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
        end
    end)
    
    local function SetHelperPosition(offset)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", parent, "TOPRIGHT", offset, 0)
        f:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", offset, 0)
    end

    local collapsing = false
    expandBtn:SetScript("OnClick", function()
        expandBtn:Hide()
        f:Show()
        SetHelperPosition(-48)
        
        animGroup.trans:SetOffset(50, 0) 
        animGroup.alpha:SetFromAlpha(0)
        animGroup.alpha:SetToAlpha(1)
        animGroup:SetScript("OnFinished", function()
            SetHelperPosition(2)
        end)
        animGroup:Play()
    end)

    -- Close Button
    local closeBtn = GUI2:CreateButtonFrame(f, { template = "BackdropTemplate" })
    closeBtn:SetSize(btnSize, btnSize)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    
    closeBtn:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8"})
    closeBtn:SetBackdropColor(0, 0, 0, 0)
    
    local closeIcon = GUI2:CreateTexture(closeBtn, { layer = "ARTWORK" })
    closeIcon:SetSize(iconSize, iconSize)
    closeIcon:SetPoint("CENTER")
    closeIcon:SetAtlas("uitools-icon-close")
    closeIcon:SetVertexColor(0.7, 0.7, 0.7)
    
    closeBtn:SetScript("OnEnter", function(self)
        closeIcon:SetVertexColor(1, 1, 1)
        self:SetBackdropColor(1, 0.2, 0.2, 0.5)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["tooltip.close"])
        GameTooltip:Show()
    end)
    closeBtn:SetScript("OnLeave", function(self)
        closeIcon:SetVertexColor(0.7, 0.7, 0.7)
        self:SetBackdropColor(0, 0, 0, 0)
        YUI.HideGameTooltip()
    end)
    
    closeBtn:SetScript("OnClick", function() 
        f:Hide() 
    end)
    
    -- Info/Settings Button
    local settingsBtn = GUI2:CreateButtonFrame(f, { template = "BackdropTemplate" })
    settingsBtn:SetSize(btnSize, btnSize)
    settingsBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    
    settingsBtn:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8"})
    settingsBtn:SetBackdropColor(0, 0, 0, 0)

    local settingsIcon = GUI2:CreateTexture(settingsBtn, { layer = "ARTWORK" })
    settingsIcon:SetSize(iconSize+2, iconSize+2)
    settingsIcon:SetPoint("CENTER")
    settingsIcon:SetAtlas("Warfronts-BaseMapIcons-Empty-Workshop-Minimap")

    settingsBtn:SetScript("OnEnter", function(self)
        settingsIcon:SetVertexColor(1, 1, 1)
        self:SetBackdropColor(0.2, 0.2, 0.2, 0.5)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["tooltip.settings"])
        GameTooltip:Show()
    end)
    settingsBtn:SetScript("OnLeave", function(self)
        settingsIcon:SetVertexColor(0.7, 0.7, 0.7)
        self:SetBackdropColor(0, 0, 0, 0)
        YUI.HideGameTooltip()
    end)
    
    -- Settings Frame
    local settingsFrame = GUI2:CreateFrame(f)
    f.settingsFrame = settingsFrame
    settingsFrame:SetWidth(300)
    settingsFrame:SetPoint("TOPLEFT", f, "TOPRIGHT", 2, 0)
    settingsFrame:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 2, 0)
    settingsFrame:Hide()
    settingsFrame:SetFrameLevel(f:GetFrameLevel() + 5)
    appearance:Register(settingsFrame, { blizzardWindow = "auctionhouse", themeProvider = function() return DB:Get().themeStyle end,
        nativeBorderOverflow = true, role = "settings" })

    -- Settings Close Button
    local sCloseBtn = GUI2:CreateButtonFrame(settingsFrame, { template = "BackdropTemplate" })
    sCloseBtn:SetSize(btnSize, btnSize)
    sCloseBtn:SetPoint("TOPRIGHT", -4, -4)
    
    sCloseBtn:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8"})
    sCloseBtn:SetBackdropColor(0, 0, 0, 0)
    
    local sCloseIcon = GUI2:CreateTexture(sCloseBtn, { layer = "ARTWORK" })
    sCloseIcon:SetSize(iconSize, iconSize)
    sCloseIcon:SetPoint("CENTER")
    sCloseIcon:SetAtlas("uitools-icon-close")
    sCloseIcon:SetVertexColor(0.7, 0.7, 0.7)
    
    sCloseBtn:SetScript("OnEnter", function(self)
        sCloseIcon:SetVertexColor(1, 1, 1)
        self:SetBackdropColor(1, 0.2, 0.2, 0.5) -- Red hover
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["tooltip.close_settings"])
        GameTooltip:Show()
    end)
    sCloseBtn:SetScript("OnLeave", function(self)
        sCloseIcon:SetVertexColor(0.7, 0.7, 0.7)
        self:SetBackdropColor(0, 0, 0, 0)
        YUI.HideGameTooltip()
    end)
    
    sCloseBtn:SetScript("OnClick", function() 
        settingsFrame:Hide() 
    end)
    
    settingsBtn:SetScript("OnClick", function()
        if settingsFrame:IsShown() then
            settingsFrame:Hide()
        else
            settingsFrame:Show()
        end
    end)

    -- Initialize DB
    local db = DB:Get()

    -- Settings UI
    local sTitle = CreateAuctionText(settingsFrame, L["settings.title"], 14)
    sTitle:SetPoint("TOP", 0, -5)
    appearance:Register(settingsFrame, {
        blizzardWindow = "auctionhouse",
        themeProvider = function() return DB:Get().themeStyle end,
        heading = sTitle,
        nativeBorderOverflow = true,
        headingColorKey = "color.text.accent",
        role = "settings",
    })
    
    local settingsScroll = GUI2:CreateScrollFrame(settingsFrame, { child = false })
    settingsScroll:SetPoint("TOPLEFT", 0, -30)
    settingsScroll:SetPoint("BOTTOMRIGHT", 0, 6)
    local settingsContent = GUI2:CreateFrame(settingsScroll)
    settingsContent:SetWidth(300)
    settingsScroll:SetScrollChild(settingsContent)
    if settingsScroll.ScrollBar then
        local bar = settingsScroll.ScrollBar
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", settingsScroll, "TOPRIGHT", -2, -2)
        bar:SetPoint("BOTTOMRIGHT", settingsScroll, "BOTTOMRIGHT", -2, 2)
        bar:SetWidth(8)
    end
    local settingsLabels = {}
    local function StyleSettingLabel(label)
        ApplyOptionalFont(label, optionalSkin)
        local font = label:GetFont()
        label:SetFont(font or GUI2.Fonts.normal, 14, "")
        label:SetTextColor(1, 1, 1)
        label:SetShadowColor(0, 0, 0, 0)
        label:SetShadowOffset(0, 0)
    end
    local function RegisterSettingLabel(label)
        settingsLabels[#settingsLabels + 1] = label
        label.RefreshTheme = StyleSettingLabel
        StyleSettingLabel(label)
    end
    local function StyleSettingsControl(widget)
        local label = widget.label or widget.text
        if not label then return end
        RegisterSettingLabel(label)
        -- 只包装此面板实例，禁用控件及主题刷新不改变 label 的白色样式。
        for _, method in ipairs({ "SetDisabled", "RefreshTheme" }) do
            local base = widget[method]
            if base then
                widget[method] = function(control, ...)
                    local result = base(control, ...)
                    StyleSettingLabel(label)
                    return result
                end
            end
        end
    end
    local function RefreshItemFonts()
        local current = DB:Get()
        for _, button in ipairs(allItemButtons) do
            if button.tagText then ApplyItemFont(button.tagText, current.tagFont, 12) end
            ApplyQuantityFont(button.count, current)
            FitQuantityText(button.count)
        end
        if f.recipeTracker then f.recipeTracker:Schedule() end
    end
    f.RefreshFontStyle = RefreshItemFonts
    local yPos = -10

    local function SetTagTextVisibility(show)
        for _, btn in ipairs(allItemButtons) do
            if btn.tagText then
                if show then
                    btn.tagText:Show()
                else
                    btn.tagText:Hide()
                end
            end
        end
    end

    local editor = ns.AuctionHelperEditor
    if editor and editor.CreateSettingsSection then
        local editorConfig = CreateEditorConfig(function()
            selectedTabIndex = 1
            RebuildTabContents()
        end, f)
        editorConfig.styleLabel = RegisterSettingLabel
        yPos = editor:CreateSettingsSection(
            settingsContent,
            editorConfig,
            yPos
        )
    end

    local function AlignSettingsSwitch(widget)
        if not widget then return end
        StyleSettingsControl(widget)
        widget:SetWidth(272)
        if widget.text then
            widget.text:ClearAllPoints()
            widget.text:SetPoint("LEFT", widget, "LEFT", 0, 0)
        end
        if widget.switch then
            widget.switch:ClearAllPoints()
            widget.switch:SetPoint("RIGHT", widget, "RIGHT", 0, 0)
        end
    end
    
    -- 1. Default Collapsed
    local collapseSwitch = GUI2:CreateSwitch(settingsContent, {
        label = L["settings.default_collapsed"],
        default = db.defaultCollapsed,
        onText = L["settings.yes"],
        offText = L["settings.no"],
        onColor = {0.2, 0.6, 0.2},
        offColor = {0.5, 0.5, 0.5},
        width = 64,
        onChange = function(widget, value)
            db.defaultCollapsed = value
        end
    })
    collapseSwitch:SetPoint("TOPLEFT", 14, yPos)
    AlignSettingsSwitch(collapseSwitch)
    yPos = yPos - 30

    local recipeTracker = ns.AuctionHelperRecipeTracker
    local hasRecipeTracking = recipeTracker and recipeTracker:IsAvailable()
    if hasRecipeTracking then
        local trackingSwitch = GUI2:CreateSwitch(settingsContent, {
            label = L["settings.recipe_tracking_enabled"],
            default = db.recipeTrackingEnabled,
            onText = L["settings.yes"],
            offText = L["settings.no"],
            onColor = {0.2, 0.6, 0.2},
            offColor = {0.5, 0.5, 0.5},
            width = 64,
            onChange = function(_, value)
                db.recipeTrackingEnabled = value == true
                if f.recipeTracker then f.recipeTracker:RefreshEnabled() end
            end,
        })
        trackingSwitch:SetPoint("TOPLEFT", 14, yPos)
        AlignSettingsSwitch(trackingSwitch)
        yPos = yPos - 30
    end

    RebuildTabContents = function()
        if RebuildTabs then RebuildTabs(selectedTabIndex) end
    end

    -- 2. Show Tag Text
    local tagSwitch = GUI2:CreateSwitch(settingsContent, {
        label = L["settings.show_tags"],
        default = db.showTagText,
        onText = L["settings.yes"],
        offText = L["settings.no"],
        onColor = {0.2, 0.6, 0.2},
        offColor = {0.5, 0.5, 0.5},
        width = 64,
        onChange = function(widget, value)
            db.showTagText = value
            SetTagTextVisibility(value)
        end
    })
    tagSwitch:SetPoint("TOPLEFT", 14, yPos)
    AlignSettingsSwitch(tagSwitch)
    yPos = yPos - 35

    -- 3. Browse Results Font Size
    local function AddFontSetting(labelKey, dbKey)
        local label = CreateAuctionText(settingsContent, L[labelKey], 14)
        label:SetPoint("TOPLEFT", 14, yPos)
        RegisterSettingLabel(label)
        local dropdown
        if TOOLBOX_MANAGED and GUI2.FontStyle and GUI2.Form.CreateFontStyle then
            dropdown=GUI2.Form:CreateFontStyle(settingsContent,{key="auction_text:"..dbKey,width=132})
        else
        dropdown = GUI2.Form:CreateLSMFontDropdown(settingsContent, {
            width = 132,
            value = db[dbKey],
            onChange = function(_, value)
                db[dbKey] = value
                RefreshItemFonts()
            end,
        })
        end
        dropdown:SetPoint("TOPRIGHT", settingsContent, "TOPRIGHT", -14, yPos + 4)
        yPos = yPos - 35
    end
    AddFontSetting("settings.tag_font", "tagFont")
    AddFontSetting("settings.quantity_font", "quantityFont")
    if not (TOOLBOX_MANAGED and GUI2.FontStyle and GUI2.Form.CreateFontStyle) then
    local quantitySlider = GUI2:CreateSlider(settingsContent, {
        label = L["settings.quantity_font_size"], value = db.quantityFontSize,
        min = 8, max = 18, step = 1, width = 272, inputWidth = 36,
        labelWidth = 140, inline = true,
        onChange = function(_, value)
            db.quantityFontSize = ClampQuantityFontSize(value)
            RefreshItemFonts()
        end,
    })
    quantitySlider:SetPoint("TOPLEFT", 14, yPos)
    StyleSettingsControl(quantitySlider)
    yPos = yPos - 35

    end

    local browseFontSizeSlider
    local browseMoneyFontSizeSwitch
    local browseFontSizeSwitch = GUI2:CreateSwitch(settingsContent, {
        label = L["settings.browse_results_font_size_enabled"],
        default = db.browseResultsFontSizeEnabled,
        onText = L["settings.yes"],
        offText = L["settings.no"],
        onColor = {0.2, 0.6, 0.2},
        offColor = {0.5, 0.5, 0.5},
        width = 64,
        onChange = function(widget, value)
            db.browseResultsFontSizeEnabled = value == true
            if browseFontSizeSlider and browseFontSizeSlider.SetDisabled then
                browseFontSizeSlider:SetDisabled(not db.browseResultsFontSizeEnabled)
            end
            if browseMoneyFontSizeSwitch and browseMoneyFontSizeSwitch.SetDisabled then
                browseMoneyFontSizeSwitch:SetDisabled(not db.browseResultsFontSizeEnabled)
            end
            if db.browseResultsFontSizeEnabled then
                InstallBrowseResultsFontHooks()
            end
            ApplyBrowseResultsFontSize()
        end
    })
    browseFontSizeSwitch:SetPoint("TOPLEFT", 14, yPos)
    AlignSettingsSwitch(browseFontSizeSwitch)
    yPos = yPos - 30

    browseMoneyFontSizeSwitch = GUI2:CreateSwitch(settingsContent, {
        label = L["settings.browse_results_money_font_size_enabled"],
        default = db.browseResultsMoneyFontSizeEnabled,
        onText = L["settings.yes"],
        offText = L["settings.no"],
        onColor = {0.2, 0.6, 0.2},
        offColor = {0.5, 0.5, 0.5},
        width = 64,
        disabled = not db.browseResultsFontSizeEnabled,
        onChange = function(widget, value)
            db.browseResultsMoneyFontSizeEnabled = value == true
            if db.browseResultsFontSizeEnabled then
                ApplyBrowseResultsFontSize()
            else
                RestoreBrowseResultsFontSize("money")
            end
        end
    })
    browseMoneyFontSizeSwitch:SetPoint("TOPLEFT", 14, yPos)
    AlignSettingsSwitch(browseMoneyFontSizeSwitch)
    yPos = yPos - 30

    if TOOLBOX_MANAGED and GUI2.FontStyle and GUI2.Form.CreateFontStyle then
        local label=CreateAuctionText(settingsContent,L["settings.browse_results_font_size"],14)
        label:SetPoint("TOPLEFT",14,yPos);RegisterSettingLabel(label)
        browseFontSizeSlider=GUI2.Form:CreateFontStyle(settingsContent,{key="auction_text:browse",width=132})
        browseFontSizeSlider:SetDisabled(not db.browseResultsFontSizeEnabled)
        browseFontSizeSlider:SetPoint("TOPRIGHT",settingsContent,"TOPRIGHT",-14,yPos+4)
    else
    browseFontSizeSlider = GUI2:CreateSlider(settingsContent, {
        label = L["settings.browse_results_font_size"],
        value = db.browseResultsFontSize,
        min = BROWSE_RESULTS_FONT_SIZE_MIN,
        max = BROWSE_RESULTS_FONT_SIZE_MAX,
        step = 1,
        width = 272,
        inputWidth = 36,
        labelWidth = 140,
        inline = true,
        disabled = not db.browseResultsFontSizeEnabled,
        onChange = function(widget, value)
            db.browseResultsFontSize = ClampBrowseResultsFontSize(value)
            if db.browseResultsFontSizeEnabled then
                ScheduleBrowseResultsFontRefresh()
            end
        end
    })
    end
    if not (TOOLBOX_MANAGED and GUI2.FontStyle and GUI2.Form.CreateFontStyle) then browseFontSizeSlider:SetPoint("TOPLEFT", 14, yPos) end
    StyleSettingsControl(browseFontSizeSlider)
    yPos = yPos - 35
    
    -- 4. Category Style
    local styleLabel = CreateAuctionText(settingsContent, L["settings.category_style"], 14)
    styleLabel:SetPoint("TOPLEFT", 14, yPos)
    RegisterSettingLabel(styleLabel)
    
    local styleDropdown = GUI2:CreateDropdown(settingsContent, {
        options = {
            { text = L["settings.style.text"], value = "text" },
            { text = L["settings.style.background"], value = "background" }
        },
        default = db.categoryStyle,
        width = 132,
        onChange = function(widget, value)
            db.categoryStyle = value
            RebuildTabContents()
        end
    })
    styleDropdown:SetPoint("TOPRIGHT", settingsContent, "TOPRIGHT", -14, yPos + 4)

    yPos = yPos - 35
    
    -- 5. Theme Style
    local themeLabel = CreateAuctionText(settingsContent, L["settings.theme_style"], 14)
    themeLabel:SetPoint("TOPLEFT", 14, yPos)
    RegisterSettingLabel(themeLabel)
    
    local themeDropdown = GUI2:CreateDropdown(settingsContent, {
        options = {
            { text = L["settings.theme.auto"], value = "auto" },
            { text = L["settings.theme.native"], value = "native" },
            { text = L["settings.theme.dark"], value = "dark" }
        },
        default = db.themeStyle,
        width = 132,
        onChange = function(widget, value)
            if db.themeStyle ~= value then
                db.themeStyle = value
                
                local Settings = YUI.Settings
                if Settings and Settings.ShowConfirmPopup then
                    Settings:ShowConfirmPopup(L["settings.reload_prompt"], ReloadUI, {
                        titleText = L["settings.reload_title"],
                        acceptText = L["settings.yes"],
                        cancelText = L["settings.no"],
                        acceptTone = "danger",
                    })
                end
            end
        end
    })
    themeDropdown:SetPoint("TOPRIGHT", settingsContent, "TOPRIGHT", -14, yPos + 4)
    settingsContent:SetHeight(-yPos + 36)
    
    -- Collapse Button
    local collapseBtn = GUI2:CreateButtonFrame(f, { template = "BackdropTemplate" })
    collapseBtn:SetSize(btnSize, btnSize)
    collapseBtn:SetPoint("TOPLEFT", 4, -4)
    
    collapseBtn:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8x8"})
    collapseBtn:SetBackdropColor(0, 0, 0, 0)
    
    local collapseIcon = GUI2:CreateTexture(collapseBtn, { layer = "ARTWORK" })
    collapseIcon:SetSize(iconSize, iconSize)
    collapseIcon:SetPoint("CENTER")
    collapseIcon:SetAtlas("uitools-icon-chevron-left")
    collapseIcon:SetVertexColor(0.7, 0.7, 0.7)

    local function RefreshHeaderButtons()
        local native = optionalSkin and optionalSkin.source == "native"
        local insetX, insetY = native and 10 or 4, native and 3 or 4
        collapseBtn:ClearAllPoints()
        collapseBtn:SetPoint("TOPLEFT", insetX, -insetY)
        closeBtn:ClearAllPoints()
        closeBtn:SetPoint("TOPRIGHT", -insetX, -insetY)
        sCloseBtn:ClearAllPoints()
        sCloseBtn:SetPoint("TOPRIGHT", -insetX, -insetY)
    end
    RefreshHeaderButtons()
    
    collapseBtn:SetScript("OnEnter", function(self)
        collapseIcon:SetVertexColor(1, 0.82, 0)
        self:SetBackdropColor(0.2, 0.2, 0.2, 0.8)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["tooltip.collapse"])
        GameTooltip:Show()
    end)
    collapseBtn:SetScript("OnLeave", function(self)
        collapseIcon:SetVertexColor(0.7, 0.7, 0.7)
        self:SetBackdropColor(0, 0, 0, 0)
        YUI.HideGameTooltip()
    end)
    
    collapseBtn:SetScript("OnClick", function()
        -- Force reset backdrop color before animation to avoid stuck color
        collapseIcon:SetVertexColor(0.7, 0.7, 0.7)
        collapseBtn:SetBackdropColor(0, 0, 0, 0)
        YUI.HideGameTooltip()

        collapsing = true
        animGroup.trans:SetOffset(-50, 0) -- Slide out to left
        animGroup.alpha:SetFromAlpha(1)
        animGroup.alpha:SetToAlpha(0)
        animGroup:SetScript("OnFinished", function()
            collapsing = false
            f:Hide()
            expandBtn:Show()
        end)
        animGroup:Play()
    end)
    
    local function ShowDefaultPanel()
        if f:IsShown() or expandBtn:IsShown() then return end
        if DB:Get().defaultCollapsed then
            expandBtn:Show()
        else
            f:Show()
            f:SetAlpha(1)
        end
        SetHelperPosition(2)
    end

    -- Hook OnShow to ensure frame visibility on re-open
    parent:HookScript("OnShow", function()
        if DB:IsEnabled() then ShowDefaultPanel() end
    end)

    parent:HookScript("OnHide", function()
        f:Hide()
        settingsFrame:Hide()
        expandBtn:Hide()
    end)
    
    local title = CreateAuctionText(f, L["title.short"], 14)

    title:SetPoint("TOP", 0, -5)
    appearance:Register(f, {
        blizzardWindow = "auctionhouse",
        themeProvider = function() return DB:Get().themeStyle end,
        heading = title,
        nativeBorderOverflow = true,
        headingColorKey = "color.text.accent",
        role = "helper",
    })
    
    -- Tab Container
    local tabContainer = GUI2:CreateFrame(f)
    tabContainer:SetPoint("TOPLEFT", contentInset + itemGridInset, -35)
    tabContainer:SetWidth(itemGridWidth)
    tabContainer:SetHeight(24)
    
    local scrollFrame = GUI2:CreateScrollFrame(f)
    scrollFrame:SetPoint("TOPLEFT", contentInset, -65) -- Shift down for Tabs
    scrollFrame:SetPoint("BOTTOMRIGHT", -(contentInset + scrollBarReservedWidth), contentInset)
    
    -- Cache item buttons to update counts
    -- initialized at top
    -- allItemButtons = {}
    -- tabContentFrames = {} 

    CreateTabContent = function(tabIndex, tabData)
        local container = GUI2:CreateFrame(scrollFrame)
        container:SetWidth(contentWidth)
        
        local yOffset = 5
        local xOffset_1st = itemGridInset
        local buttonSize = itemButtonSize
        local spacing = itemSpacing
        local categoryEdgeInset = itemGridInset
        
        local db = DB:Get()
        
        local sourceData = {}
        if tabData.data then
             sourceData = tabData.data
        elseif type(tabData.categories) == "table"
            and type(tabData.categories[1]) == "table" then
             sourceData = tabData.categories
        else
             for _, catKey in ipairs(tabData.categories) do
                 for _, d in ipairs(DATA) do
                     if d.key == catKey then
                         table.insert(sourceData, d)
                         break
                     end
                 end
             end
        end

        for _, cat in ipairs(sourceData) do
            local catTitle = CreateAuctionText(
                container,
                ResolveEntryText(cat, "name", "nameKey"),
                14
            )
            
            if db.categoryStyle == "background" then
                catTitle:SetTextColor(1, 1, 1)
                catTitle:SetPoint("TOPLEFT", categoryEdgeInset, -yOffset - 2)
                catTitle:SetWidth(itemGridWidth)
                catTitle:SetJustifyH("CENTER")
                
                local titleBg = GUI2:CreateTexture(container, { layer = "BACKGROUND" })
                titleBg:SetPoint("TOP", catTitle, "TOP", 0, 4)
                titleBg:SetPoint("BOTTOM", catTitle, "BOTTOM", 0, -4)
                titleBg:SetPoint("LEFT", categoryEdgeInset, 0)
                titleBg:SetWidth(itemGridWidth)
                
                local categoryColor = cat.color or cat.bgColor
                if categoryColor then
                    local r, g, b, a = ParseHexColor(categoryColor)
                    titleBg:SetColorTexture(r, g, b, a)
                else
                    titleBg:SetColorTexture(0.2, 0.4, 0.8, 0.8)
                end
                catTitle.bg = titleBg
            else
                catTitle:SetPoint("TOPLEFT", xOffset_1st, -yOffset)
                catTitle:SetTextColor(1, 1, 1)
            end
            
            yOffset = yOffset + 24
            
            for _, row in ipairs(cat.rows) do
                local xOffset = xOffset_1st
                for _, item in ipairs(GetVisibleShoppingRow(row, shoppingFaction)) do
                    local itemIDs = item.ids or item.id
                    if type(itemIDs) ~= "table" then itemIDs = {itemIDs} end
                    local primaryID = itemIDs[1]
    
                    C_Item.RequestLoadItemDataByID(primaryID)
    
                    local btn = GUI2:CreateButtonFrame(container, { template = "BackdropTemplate" })
                    btn:SetSize(buttonSize, buttonSize)
                    btn:SetPoint("TOPLEFT", xOffset, -yOffset)
                    
                    GUI2:CreateBorder(btn, 0, 0, 0, 1)
                    
                    local icon = GUI2:CreateTexture(btn, { layer = "ARTWORK" })
                    icon:SetAllPoints()
                    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    btn.icon = icon
                    
                    if item.tag or item.tagKey then
                        local tagKey = item.tagKey
                        if item.enUSShortTagKey and ns.Locale and ns.Locale.Current and ns.Locale:Current() == "enUS" then
                            tagKey = item.enUSShortTagKey
                        end

                        local tagText = item.tag or L[tagKey]
                        if ns.Locale and ns.Locale.Current and ns.Locale:Current() == "enUS" and type(tagText) == "string" and tagText:len() > 6 then
                            tagText = tagText:sub(1, 6)
                        end

                        local tag = GUI2:CreateText(btn, tagText, 12)
                        tag:SetFont(GUI2.Fonts.normal, 12, "OUTLINE")
                        ApplyItemFont(tag, db.tagFont, 12)
                        tag:SetPoint("TOP", 0, -2)
                        tag:SetJustifyH("CENTER")
                        if tag.SetWordWrap then
                            tag:SetWordWrap(false)
                        end
                        tag:SetShadowOffset(1, -1)
                        tag:SetTextColor(1, 0.82, 0)
                        btn.tagText = tag
                        
                        -- Apply Tag Text Visibility
                        if not db.showTagText then
                            tag:Hide()
                        end
                    end
                    
                    local count = GUI2:CreateText(btn, "", 11)
                    ApplyQuantityFont(count, db)
                    count:SetPoint("BOTTOMRIGHT", -1, 1)
                    count:SetJustifyH("RIGHT")
                    btn.count = count
                    
                    btn.itemIDs = itemIDs
                    btn.primaryID = primaryID
                    table.insert(allItemButtons, btn)
                    
                    local texture = GetItemIcon(primaryID)
                    icon:SetTexture(texture)
                    
                    btn:SetScript("OnEnter", function(self)
                        GUI2:SetBorderColor(self, "color.border.accent")
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetItemByID(self.primaryID)
                        GameTooltip:AddLine(OWNED_LABEL .. " " .. (self.ownedCount or 0), 1, 1, 1)
                        search:AddTooltip(self, GameTooltip)
                        GameTooltip:Show()
                    end)
                    
                    btn:SetScript("OnLeave", function(self)
                        GUI2:SetBorderColor(self, "color.border.default")
                        YUI.HideGameTooltip()
                    end)
                    
                    btn:SetScript("OnClick", function(self)
                        search:Start(self)
                    end)
                    
                    xOffset = xOffset + buttonSize + spacing
                end
                yOffset = yOffset + buttonSize + spacing
            end
            yOffset = yOffset + 10
        end
        
        container:SetHeight(yOffset)
        return container
    end

    local function SelectTab(index)
        if #tabContentFrames == 0 then return end
        search:Cancel()
        selectedTabIndex = math.max(1, math.min(index or 1, #tabContentFrames))

        for tabIndex, content in ipairs(tabContentFrames) do
            local selected = tabIndex == selectedTabIndex
            if selected then
                content:Show()
                scrollFrame:SetScrollChild(content)
                local contentHeight = content:GetHeight()
                local scrollHeight = scrollFrame:GetHeight()
                local scrollBar = scrollFrame.ScrollBar
                    or (scrollFrame.GetName and scrollFrame:GetName()
                        and _G[scrollFrame:GetName() .. "ScrollBar"])
                if contentHeight <= scrollHeight then
                    content:SetWidth(contentWidth)
                    if scrollBar then
                        scrollBar:Hide()
                        scrollBar:SetAlpha(0)
                    end
                    scrollFrame:SetPoint("BOTTOMRIGHT", -contentInset, contentInset)
                    scrollFrame:EnableMouseWheel(false)
                else
                    content:SetWidth(contentWidth - scrollBarReservedWidth)
                    if scrollBar then
                        scrollBar:Show()
                        scrollBar:SetAlpha(1)
                    end
                    scrollFrame:SetPoint(
                        "BOTTOMRIGHT",
                        -(contentInset + scrollBarReservedWidth),
                        contentInset
                    )
                    scrollFrame:EnableMouseWheel(true)
                end
            elseif content then
                content:Hide()
            end
        end
    end

    RebuildTabs = function(preferredIndex)
        search:Cancel()
        for _, frame in ipairs(tabContentFrames) do
            frame:Hide()
            frame:SetParent(nil)
        end
        if tabWidget then
            tabWidget:Hide()
            tabWidget:SetParent(nil)
            tabWidget = nil
        end
        wipe(tabContentFrames)
        wipe(allItemButtons)

        local profile = GetActiveShoppingProfile()
        local sourceTabs = profile and profile.tabs or TABS
        shoppingFaction = GetShoppingFaction()
        local tabItems = {}
        for tabIndex, tabData in ipairs(sourceTabs) do
            tabItems[tabIndex] = {
                text = BuildTabLabel(tabData),
                value = tabIndex,
            }

            local content = CreateTabContent(tabIndex, tabData)
            content:Hide()
            tabContentFrames[tabIndex] = content
        end

        selectedTabIndex = math.max(1, math.min(preferredIndex or 1, #tabItems))
        local accent = optionalSkin and optionalSkin.accent
        local compactForeverTabs = FOREVER_CATALOG and #tabItems == 5
        tabWidget = GUI2.Form:CreateUnderlineTabs(tabContainer, {
            width = itemGridWidth,
            height = 24,
            items = tabItems,
            value = selectedTabIndex,
            overflow = "scroll",
            contentAlignment = (#tabItems <= 4 or compactForeverTabs) and "CENTER" or "LEFT",
            gap = 4,
            itemPaddingX = compactForeverTabs and 3 or 8,
            minItemWidth = 54,
            indicatorOffsetY = -2,
            indicatorHeight = 3,
            indicatorColor = accent,
            selectedColor = accent,
            hoverColor = accent,
            arrowColor = { 0.78, 0.78, 0.78, 1 },
            arrowHoverColor = accent,
            arrowDisabledColor = { 0.35, 0.35, 0.35, 1 },
            onChange = function(_, value)
                SelectTab(value)
            end,
        })
        tabWidget:SetPoint("LEFT", tabContainer, "LEFT", 0, 0)
        for _, button in ipairs(tabWidget.buttons) do
            ApplyOptionalFont(button.text, optionalSkin)
        end
        tabWidget:Relayout()
        SelectTab(selectedTabIndex)
        if UpdateCounts then UpdateCounts() end
    end

    RebuildTabs(1)
    
    UpdateCounts = function()
        if not auctionHelperFeatureActive or not DB:IsEnabled() or not f:IsVisible() then return end

        local current = DB:Get()
        for _, btn in ipairs(allItemButtons) do
            local total = 0
            for _, id in ipairs(btn.itemIDs) do
                total = total + GetItemCount(id, true)
            end
            
            if btn.ownedCount ~= total then
                if total > 0 then
                    btn.count:SetText(total)
                    btn.icon:SetDesaturated(false)
                    btn.icon:SetVertexColor(1, 1, 1)
                else
                    btn.count:SetText("")
                    btn.icon:SetVertexColor(0.3, 0.3, 0.3)
                end
                btn.ownedCount = total
                ApplyQuantityFont(btn.count, current)
                FitQuantityText(btn.count)
            end
        end
    end
    
    -- Initial visibility based on defaultCollapsed setting
    if db.defaultCollapsed then
        f:Hide()
        expandBtn:Show()
    end

    function f:UpdateCounts()
        UpdateCounts()
    end
    function f:RefreshShoppingProfile()
        selectedTabIndex = 1
        RebuildTabs(1)
    end
    ns.AuctionHelperRefreshShoppingProfile = function()
        if ns.AuctionHelperFrame and ns.AuctionHelperFrame.RefreshShoppingProfile then
            ns.AuctionHelperFrame:RefreshShoppingProfile()
        end
    end

    local function RefreshOptionalAppearance()
        local previousSource = optionalSkin and optionalSkin.source
        local previousAccent = optionalSkin and optionalSkin.accent
        optionalSkin = appearance:Refresh(f) or optionalSkin
        appearance:Refresh(settingsFrame)
        isSkinEnabled = appearance:IsDark(optionalSkin)
        RefreshHeaderButtons()
        for _, fontString in ipairs(appearanceTexts) do
            ApplyOptionalFont(fontString, optionalSkin)
            if fontString.yuiAuctionAfterFont then fontString:yuiAuctionAfterFont() end
            fontString.yuiAuctionFontShadow = nil
        end
        for _, label in ipairs(settingsLabels) do StyleSettingLabel(label) end
        if tabWidget then
            for _, button in ipairs(tabWidget.buttons) do
                ApplyOptionalFont(button.text, optionalSkin)
            end
            local accent = optionalSkin and optionalSkin.accent
            local accentChanged = previousAccent ~= accent
            if previousAccent and accent then
                accentChanged = previousAccent[1] ~= accent[1]
                    or previousAccent[2] ~= accent[2]
                    or previousAccent[3] ~= accent[3]
                    or previousAccent[4] ~= accent[4]
            end
            if previousSource ~= optionalSkin.source or accentChanged or shoppingFaction ~= GetShoppingFaction() then
                RebuildTabs(selectedTabIndex)
            else
                tabWidget:RefreshTheme()
                tabWidget:Relayout()
            end
        end
        RefreshItemFonts()
    end

    local countUpdateHandle
    function f:StartCountUpdates()
        if countUpdateHandle or not auctionHelperFeatureActive or not DB:IsEnabled() or not self:IsVisible() then return end
        -- 聚合背包变化；关闭拍卖行或收起助手后不再统计。
        countUpdateHandle = YUI.Event:On("BAG_UPDATE_DELAYED", "UpdateCounts", self)
        UpdateCounts()
    end
    function f:StopCountUpdates()
        if countUpdateHandle then
            YUI.Event:Off(countUpdateHandle)
            countUpdateHandle = nil
        end
    end
    f:SetScript("OnShow", function()
        RefreshOptionalAppearance()
        f:StartCountUpdates()
    end)
    f:SetScript("OnHide", function() f:StopCountUpdates() end)

    if ns.IsForever then
        local listUI, listFrame, loadHandle, displaced

        local function SyncShoppingList()
            if not auctionHelperFeatureActive or not DB:IsEnabled() or not parent:IsVisible() then return end
            local docked = false
            if listFrame and listFrame:IsVisible() then
                local _, anchor, edge = listFrame:GetPoint(1)
                docked = anchor == parent and edge == "TOPRIGHT"
            end

            if docked and not displaced then
                if collapsing or expandBtn:IsShown() then
                    displaced = "collapsed"
                else
                    displaced = f:IsShown() and "expanded" or "closed"
                end
                animGroup:Stop()
                collapsing = false
                SetHelperPosition(2)
                f:SetAlpha(1)
                f:Hide()
                expandBtn:Hide()
                if displaced == "expanded" then YUI:Print(L["notice.shopping_list_folded"]) end
            elseif not docked and displaced then
                local previous = displaced
                displaced = nil
                if previous == "expanded" then
                    f:Show()
                elseif previous == "collapsed" then
                    expandBtn:Show()
                end
            end
        end

        local function ObserveShoppingList()
            if not auctionHelperFeatureActive or not parent:IsVisible() then return end
            local window = _G.PolestarAuctionBuys
            if window and window ~= listFrame then
                listFrame = window
                window:HookScript("OnShow", SyncShoppingList)
                window:HookScript("OnHide", SyncShoppingList)
            end
            SyncShoppingList()
        end

        local function ConnectShoppingList()
            local addon = _G.Polestar
            local ui = addon and addon.UI and addon.UI.AuctionBuys
            if not ui or type(ui.Show) ~= "function" then return end
            if listUI ~= ui then
                listUI = ui
                -- 购买清单首次显示时才创建，也可能在已显示时重新停靠。
                hooksecurefunc(ui, "Show", ObserveShoppingList)
            end
            ObserveShoppingList()
            return true
        end

        local function StopWaitingForShoppingList()
            if not loadHandle then return end
            YUI.Event:Off(loadHandle)
            loadHandle = nil
        end

        local function StartShoppingListWatch()
            if not auctionHelperFeatureActive or not parent:IsVisible() then return end
            if ConnectShoppingList() then
                StopWaitingForShoppingList()
            elseif not loadHandle and C_AddOns.GetAddOnInfo and C_AddOns.GetAddOnInfo("Polestar") then
                loadHandle = YUI.Event:On("ADDON_LOADED", function(_, name)
                    if name == "Polestar" then
                        StopWaitingForShoppingList()
                        ConnectShoppingList()
                    end
                end, f)
            end
        end

        function f:ShowForFeature()
            if not parent:IsVisible() then return end
            if not displaced then ShowDefaultPanel() end
            StartShoppingListWatch()
        end

        function f:StopShoppingListWatch()
            StopWaitingForShoppingList()
            displaced = nil
            animGroup:Stop()
            collapsing = false
            expandBtn:Hide()
            settingsFrame:Hide()
        end

        parent:HookScript("OnShow", StartShoppingListWatch)
        parent:HookScript("OnHide", f.StopShoppingListWatch)
        StartShoppingListWatch()
    end
    
    f:StartCountUpdates()
    InstallBrowseResultsFontHooks()
    if hasRecipeTracking then
        f.recipeTracker = recipeTracker:Create({
            helper = f,
            settings = settingsFrame,
            settingsButton = settingsBtn,
            auctionHouse = parent,
            createText = CreateAuctionText,
            themeProvider = function() return DB:Get().themeStyle end,
            isEnabled = function() return DB:IsEnabled() and DB:Get().recipeTrackingEnabled end,
            getHighestOnly = function() return DB:Get().recipeHighestOnly end,
            setHighestOnly = function(value) DB:Get().recipeHighestOnly = value == true end,
            itemSize = ITEM_BUTTON_SIZE,
            itemSpacing = ITEM_SPACING,
            applyQuantityFont = function(text) return ApplyQuantityFont(text, db) end,
        })
    end
end

ns.Components:RegisterFeature("AuctionHelper", {
    name = L["feature.name"],
    description = L["feature.description"],
    product = PRODUCT_ID,
    standalone = true,
    toolboxManaged = TOOLBOX_MANAGED,
    transfer = {
        dataRoot = "profile",
        dataPaths = { "AuctionHelper" },
    },
    default = true,
    callback = function(enable)
        auctionHelperFeatureActive = enable == true
        if enable then
            -- 如果已经创建了 Frame，则直接显示
            if ns.AuctionHelperFrame then
                local frame = ns.AuctionHelperFrame
                if frame.ShowForFeature then frame:ShowForFeature() else frame:Show() end
                frame:StartCountUpdates()
                InstallBrowseResultsFontHooks()
                return
            end

            -- 否则注册事件监听加载
            if ns.AuctionHelperLoadHandle then
                YUI.Event:Off(ns.AuctionHelperLoadHandle)
            end
            ns.AuctionHelperLoadHandle = YUI.Event:On("ADDON_LOADED", function(_, addon)
                if addon == "Blizzard_AuctionHouseUI" then
                    CreateUI()
                    YUI.Event:Off(ns.AuctionHelperLoadHandle)
                    ns.AuctionHelperLoadHandle = nil
                end
            end)
            
            if C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then
                CreateUI()
                if ns.AuctionHelperLoadHandle then
                    YUI.Event:Off(ns.AuctionHelperLoadHandle)
                    ns.AuctionHelperLoadHandle = nil
                end
            end
        else
            auctionHelperFeatureActive = false
            RestoreBrowseResultsFontSize()
            if ns.AuctionHelperEditor
                and ns.AuctionHelperEditor.window
                and ns.AuctionHelperEditor.window:IsShown() then
                ns.AuctionHelperEditor:Close()
            end
            if ns.AuctionHelperFrame then
                local frame = ns.AuctionHelperFrame
                if frame.StopShoppingListWatch then frame:StopShoppingListWatch() end
                frame:Hide()
                frame:StopCountUpdates()
            end
            if ns.AuctionHelperLoadHandle then
                YUI.Event:Off(ns.AuctionHelperLoadHandle)
                ns.AuctionHelperLoadHandle = nil
            end
        end
    end
})

if TOOLBOX_MANAGED and GUI2.FontStyle and GUI2.FontStyle.RegisterConfig then
    local style=GUI2.FontStyle
    style:RegisterConfig("auction_text", {
        label=function() return L["feature.name"] end,
        get=function() local profile=GetProfile();return profile and profile.AuctionHelper,profile end,
        refresh=function(db)
            local frame=ns.AuctionHelperFrame
            if frame and frame.RefreshFontStyle then frame:RefreshFontStyle() end
            if db.browseResultsFontSizeEnabled then InstallBrowseResultsFontHooks();ScheduleBrowseResultsFontRefresh() end
        end,
        targets={
            {id="tagFont",label=function() return L["settings.tag_font"] end,fields={font="tagFont"},defaults=DEFAULT_DB,fontPath=ResolveItemFont},
            {id="quantityFont",label=function() return L["settings.quantity_font"] end,fields={font="quantityFont",size="quantityFontSize"},defaults=DEFAULT_DB,fontPath=ResolveItemFont,minSize=8,maxSize=18},
            {id="browse",label=function() return L["settings.browse_results_font_size"] end,fields={size="browseResultsFontSize"},defaults=DEFAULT_DB,minSize=BROWSE_RESULTS_FONT_SIZE_MIN,maxSize=BROWSE_RESULTS_FONT_SIZE_MAX},
        },
    })
end
