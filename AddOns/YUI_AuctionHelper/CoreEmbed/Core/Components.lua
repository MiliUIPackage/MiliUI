do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.loadCore then
        return
    end
end
local ADDON_NAME, YUI = ...
YUI = YUI or _G.YUI
if not YUI then return end

local Components = YUI.Components or {}
YUI.Components = Components
YUI.YBox = Components -- Legacy runtime API alias.

Components.registry = Components.registry or {}
Components.order = Components.order or {}
Components.features = Components.features or {}
Components.initializedFeatures = Components.initializedFeatures or {}
Components.initializedFeatureStates = Components.initializedFeatureStates or {}
Components.initializedFeatureErrors = Components.initializedFeatureErrors or {}

local TOOLBOX_ENABLED_KEY = "__toolboxEnabled"
local TOOLBOX_SNAPSHOT_KEY = "__toolboxSnapshot"
local function CoreText(key, fallback)
    local Locale = YUI.Locale
    local value = Locale and Locale.Resolve and Locale:Resolve("Core", key)
    if type(value) == "string" and value ~= "" and value ~= key then
        return value
    end
    return fallback or key
end

local function ResolveComponentText(component, field)
    if not component then return nil end

    local Locale = YUI.Locale
    local id = component.id
    local namespace = component.localeNamespace or id
    local key = field == "description"
        and (component.descriptionKey or "feature.description")
        or (component.nameKey or "feature.name")

    if Locale and Locale.Resolve then
        local value = namespace and Locale:Resolve(namespace, key)
        if value == nil and namespace and component[field .. "Key"] == nil then
            value = Locale:Resolve(namespace, field)
        end
        if value == nil and id then
            value = Locale:Resolve("Core", "component." .. id .. "." .. field)
        end
        if type(value) == "string" and value ~= "" then
            return value
        end
    end

    if field == "description" then
        return component.description or ""
    end
    return component.displayName or component.name or id
end

Components.TAGS = Components.TAGS or {
    "全部",
    "实用功能",
    "交易社交",
    "插件适配",
    "美化皮肤",
    "战斗辅助",
    "系统修正",
}

local FEATURE_META = {
    SXMusic = { tags = { "战斗辅助" }, settingsMode = "inline", order = 100, sourceRoot = "Components\\SXMusic", assetFolders = { "Components\\SXMusic\\Media" }, modSwitchImage = "modswitch\\sxmusic-bg.png", modSwitchImageCrop = false },
    MythicPlusTools = { tags = { "战斗辅助" }, settingsMode = "inline", order = 101, sourceRoot = "Components\\MythicPlusTools", modSwitchImage = "modswitch\\mythicplustools-bg.png", modSwitchImageCrop = false },
    FocusHelper = { tags = { "战斗辅助" }, settingsMode = "inline", default = false, order = 102, sourceRoot = "Components\\FocusHelper", versions = { "forever", "mainline", "mists", "wrath" }, modSwitchImage = "modswitch\\focushelper-bg.png", modSwitchImageCrop = false },
    ClassExtraMonitor = { tags = { "战斗辅助" }, settingsMode = "inline", default = false, order = 103, sourceRoot = "Components\\ClassExtraMonitor", versions = { "mainline" }, modSwitchImage = "modswitch\\classextramonitor-bg.png", modSwitchImageCrop = false },

    LagTolerance = { tags = { "战斗辅助" }, settingsMode = "inline", default = false, order = 200, sourceRoot = "Components\\LagTolerance", modSwitchImage = "modswitch\\lagtolerance-bg.png", modSwitchImageCrop = false },
    SpellAlert = { tags = { "战斗辅助" }, settingsMode = "inline", default = false, order = 200.5, sourceRoot = "Components\\SpellAlert", assetFolders = { "Components\\SpellAlert\\Media" }, versions = { "forever", "mainline", "mists", "wrath" }, modSwitchImage = "modswitch\\spellalert-bg.png", modSwitchImageCrop = false },
    CombatCue = { tags = { "战斗辅助" }, settingsMode = "inline", order = 201, sourceRoot = "Components\\CombatCue", assetFolders = { "Components\\CombatCue\\Media" }, modSwitchImage = "modswitch\\combatcue-bg.png", modSwitchImageCrop = false },
    CombatEnhancement = { tags = { "战斗辅助" }, settingsMode = "inline", default = false, order = 202, sourceRoot = "Components\\CombatEnhancement", assetFolders = { "Components\\CombatEnhancement\\Media" }, versions = { "forever", "mainline", "wrath" }, modSwitchImage = "modswitch\\combatenhancement-bg.png", modSwitchImageCrop = false },

    GameMenuButtons = { tags = { "实用功能" }, settingsMode = "toggleOnly", order = 300, sourceRoot = "Components\\GameMenuButtons", modSwitchImage = "modswitch\\gamemenubuttons-bg.png", modSwitchImageCrop = false },
    LoginCheck = { tags = { "实用功能" }, settingsMode = "inline", order = 301, sourceRoot = "Components\\LoginCheck", modSwitchImage = "modswitch\\logincheck-bg.png", modSwitchImageCrop = false },
    MinimapCollection = { tags = { "实用功能", "美化皮肤" }, settingsMode = "inline", order = 302, sourceRoot = "Components\\MinimapCollection", modSwitchImage = "modswitch\\minimapcollection-bg.png", modSwitchImageCrop = false },
    MapPosition = { tags = { "实用功能" }, settingsMode = "toggleOnly", order = 303, sourceRoot = "Components\\MapPosition", modSwitchImage = "modswitch\\mapposition-bg.png", modSwitchImageCrop = false },
    TradeEnhancement = { tags = { "实用功能" }, settingsMode = "inline", order = 304, sourceRoot = "Components\\TradeEnhancement", modSwitchImage = "modswitch\\tradeenhancement-bg.png", modSwitchImageCrop = false },
    UtilityTools = { tags = { "实用功能" }, settingsMode = "inline", default = true, order = 305, sourceRoot = "Components\\UtilityTools", versions = { "forever", "mainline", "mists", "wrath" }, modSwitchImage = "modswitch\\utilitytools-bg.png", modSwitchImageCrop = false },
    AutoGossip = { tags = { "实用功能" }, settingsMode = "inline", default = true, order = 305.5, sourceRoot = "Components\\AutoGossip", assetFolders = { "Components\\AutoGossip\\Media" }, versions = { "mainline", "mists", "wrath", "forever" }, modSwitchImage = "modswitch\\autogossip-bg.png", modSwitchImageCrop = false },
    MouseEnhancement = { tags = { "实用功能" }, settingsMode = "inline", default = true, order = 306, sourceRoot = "Components\\MouseEnhancement", assetFolders = { "Components\\MouseEnhancement\\Media" }, versions = { "forever", "mainline", "mists", "wrath" }, modSwitchImage = "modswitch\\mouseenhancement-bg.png", modSwitchImageCrop = false },
    CharacterEquipmentInfo = { tags = { "实用功能" }, settingsMode = "inline", order = 307, sourceRoot = "Components\\CharacterEquipmentInfo", assetFolders = { "Components\\CharacterEquipmentInfo\\Media" }, modSwitchImage = "modswitch\\characterequipmentinfo-bg.png", modSwitchImageCrop = false, versions = { "forever", "mainline", "wrath" } },
    CharacterStatsPanel = { tags = { "实用功能" }, settingsMode = "inline", default = true, order = 307.5, sourceRoot = "Components\\CharacterStatsPanel", assetFolders = { "Components\\CharacterStatsPanel\\Media" }, modSwitchImage = "modswitch\\characterstatspanel-bg.png", modSwitchImageCrop = false, versions = { "forever", "mainline", "wrath" } },

    AuctionHelper = { tags = { "实用功能" }, settingsMode = "toggleOnly", standalone = true, order = 400, sourceRoot = "Components\\AuctionHelper", modSwitchImage = "modswitch\\auctionhelper-bg.png", modSwitchImageCrop = false },
    ChatBar = { tags = { "交易社交" }, settingsMode = "inline", order = 401, sourceRoot = "Components\\ChatBar", modSwitchImage = "modswitch\\chatbar-bg.png", modSwitchImageCrop = false },
    WhisperManager = { tags = { "交易社交" }, settingsMode = "inline", default = true, order = 402, sourceRoot = "Components\\WhisperManager", versions = { "forever", "mainline", "mists", "wrath" }, modSwitchImage = "modswitch\\whispermanager-bg.png", modSwitchImageCrop = false },
    SocialEnhancement = { tags = { "交易社交" }, settingsMode = "inline", default = true, order = 403, sourceRoot = "Components\\SocialEnhancement", assetFolders = { "Components\\SocialEnhancement\\Media" }, versions = { "forever", "mainline", "wrath" }, modSwitchImage = "modswitch\\socialenhancement-bg.png", modSwitchImageCrop = false },
    MailAssistant = { tags = { "交易社交" }, settingsMode = "inline", default = true, order = 404, sourceRoot = "Components\\MailAssistant", assetFolders = { "Components\\MailAssistant\\Media" }, versions = { "forever", "mainline" }, modSwitchImage = "modswitch\\mailassistant-bg.png", modSwitchImageCrop = false },

    ElvUIAdapter = { tags = { "插件适配", "美化皮肤" }, settingsMode = "inline", order = 500, sourceRoot = "Components\\ElvUIAdapter", modSwitchImage = "modswitch\\elvuiadapter-bg.png", modSwitchImageCrop = false },
    NDuiAdapter = { tags = { "插件适配", "美化皮肤" }, settingsMode = "toggleOnly", order = 501, sourceRoot = "Components\\NDuiAdapter", modSwitchImage = "modswitch\\nduiadapter-bg.png", modSwitchImageCrop = false },
    EQoLAdapter = { tags = { "插件适配" }, settingsMode = "inline", order = 502, sourceRoot = "Components\\EQoLAdapter", modSwitchImage = "modswitch\\eqoladapter-bg.png", modSwitchImageCrop = false },
    EllesmereUIEnhancement = { tags = { "插件适配", "美化皮肤" }, settingsMode = "inline", default = true, order = 503, sourceRoot = "Components\\EllesmereUIEnhancement", assetFolders = { "Components\\EllesmereUIEnhancement\\Media" }, versions = { "mainline", "forever" }, modSwitchImage = "modswitch\\ellesmereuienhancement-bg.png", modSwitchImageCrop = false },
    MasqueSupport = { tags = { "美化皮肤", "插件适配" }, settingsMode = "inline", order = 504, sourceRoot = "Components\\MasqueSupport", modSwitchImage = "modswitch\\masquesupport-bg.png", modSwitchImageCrop = false },
    TalentFrameEnhancement = { tags = { "实用功能" }, settingsMode = "toggleOnly", default = true, order = 505, sourceRoot = "Components\\TalentFrameEnhancement", modSwitchImage = "modswitch\\talentframeenhancement-bg.png", modSwitchImageCrop = false },

    FixWrathKeyDown = { tags = { "系统修正" }, settingsMode = "toggleOnly", order = 601, sourceRoot = "Components\\FixWrathKeyDown", modSwitchImage = "modswitch\\fixwrathkeydown-bg.png", modSwitchImageCrop = false },
    ForbiddenNamePlates = { tags = { "插件适配" }, settingsMode = "toggleOnly", order = 602, sourceRoot = "Components\\ForbiddenNamePlates", modSwitchImage = "modswitch\\forbiddennameplates-bg.png", modSwitchImageCrop = false },

    RaidOptimization = { tags = { "战斗辅助" }, settingsMode = "toggleOnly", order = 701, sourceRoot = "Components\\RaidOptimization", modSwitchImage = "modswitch\\raidoptimization-bg.png", modSwitchImageCrop = false },
    YDamageMeter = { tags = { "美化皮肤", "战斗辅助" }, settingsMode = "inline", order = 702, sourceRoot = "Components\\YDamageMeter", modSwitchImage = "modswitch\\ydamagemeter-bg.png", modSwitchImageCrop = false },
}


local function CopyArray(value, fallback)
    local result = {}
    if type(value) == "table" then
        for _, item in ipairs(value) do
            if item ~= nil then
                result[#result + 1] = item
            end
        end
    end
    if #result == 0 and fallback then
        for _, item in ipairs(fallback) do
            result[#result + 1] = item
        end
    end
    return result
end

local function HasTag(component, tag)
    if tag == nil or tag == "" or tag == "全部" then
        return true
    end
    for _, item in ipairs(component.tags or {}) do
        if item == tag then
            return true
        end
    end
    return false
end

local function SortComponents(a, b)
    local orderA = a.order or 9999
    local orderB = b.order or 9999
    if orderA ~= orderB then
        return orderA < orderB
    end
    local nameA = ResolveComponentText(a, "name") or ""
    local nameB = ResolveComponentText(b, "name") or ""
    if nameA ~= nameB then
        return nameA < nameB
    end
    return (a.id or "") < (b.id or "")
end

local function IsToolboxControlledComponent(component)
    return component and (component.kind == "component" or component.toolboxManaged == true)
        and (component.standalone ~= true or component.toolboxManaged == true)
end

local function ForEachToolboxComponent(owner, callback)
    if not owner or type(callback) ~= "function" then return end
    for _, id in ipairs(owner.order or {}) do
        local component = owner.registry and owner.registry[id]
        if IsToolboxControlledComponent(component) then
            callback(id, component)
        end
    end
end

local function Normalize(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
        return nil
    end

    def.displayName = def.displayName or def.name or def.id
    def.name = def.name or def.displayName
    def.description = def.description or ""
    def.tags = CopyArray(def.tags, {"实用功能"})
    def.settingsMode = def.settingsMode or (def.GetOptions and "inline" or "toggleOnly")
    def.kind = def.kind or "component"
    def.storageKey = def.storageKey or def.id
    def.isBeta = def.isBeta == true
    return def
end

function Components:Register(def)
    def = Normalize(def)
    if not def then
        return nil
    end

    local existing = self.registry[def.id]
    self.registry[def.id] = def
    if not existing then
        self.order[#self.order + 1] = def.id
    end
    return def
end

function Components:Get(id)
    return self.registry[id]
end

function Components:GetDisplayName(component)
    if type(component) == "string" then
        component = self.registry[component]
    end
    return ResolveComponentText(component, "name")
end

function Components:GetToolboxDisplayName(component)
    if type(component) == "string" then
        component = self.registry[component]
    end
    if not component then return nil end

    local Locale = YUI.Locale
    local id = component.id
    if Locale and Locale.Resolve and id then
        local value = Locale:Resolve("Core", "component." .. id .. ".toolbox_name")
        if type(value) == "string" and value ~= "" then
            return value
        end
    end

    return ResolveComponentText(component, "name")
end

function Components:GetDescription(component)
    if type(component) == "string" then
        component = self.registry[component]
    end
    return ResolveComponentText(component, "description")
end

function Components:GetAll(tag)
    local items = {}
    for _, id in ipairs(self.order) do
        local component = self.registry[id]
        if component and HasTag(component, tag) then
            items[#items + 1] = component
        end
    end
    table.sort(items, SortComponents)
    return items
end

function Components:GetTags()
    return self.TAGS
end

function Components:IsEnabled(component)
    if type(component) == "string" then
        component = self.registry[component]
    end
    if not component then
        return false
    end
    if type(component.getEnabled) == "function" then
        local ok, enabled = pcall(component.getEnabled, component)
        if ok then
            return enabled == true
        end
        return false
    end
    return component.defaultEnabled ~= false
end

function Components:SetEnabled(component, enabled)
    if type(component) == "string" then
        component = self.registry[component]
    end
    if not component then
        return false
    end
    enabled = enabled == true
    if type(component.setEnabled) == "function" then
        local ok = pcall(component.setEnabled, component, enabled)
        return ok == true
    end
    component.defaultEnabled = enabled
    return true
end

local function NormalizeEffectiveState(value, reason, tone)
    if type(value) == "table" then
        if value.effective == false then
            return {
                effective = false,
                reason = value.reason or value.message or reason or CoreText("component.inactive", "该组件当前未生效。"),
                tone = value.tone or tone or "warning",
                kind = value.kind,
                controller = value.controller,
                featureKey = value.featureKey,
                featureLabel = value.featureLabel,
                partial = value.partial == true,
                status = value.status,
                matches = value.matches,
            }
        end
        return {
            effective = true,
            reason = value.reason or value.message,
            tone = value.tone or tone,
            kind = value.kind,
            controller = value.controller,
            featureKey = value.featureKey,
            featureLabel = value.featureLabel,
            partial = value.partial == true,
            status = value.status,
            matches = value.matches,
        }
    end

    if value == false then
        return {
            effective = false,
            reason = reason or CoreText("component.inactive", "该组件当前未生效。"),
            tone = tone or "warning",
        }
    end

    return { effective = true }
end

-- Cold, read-only summary supplied by the component; never build its settings UI.
function Components:GetSubFeatureStates(component)
    if type(component) == "string" then component = self.registry[component] end
    if not component then return nil end
    local feature = component.feature or component
    local resolver = component.GetSubFeatureStates or feature.GetSubFeatureStates
    if type(resolver) ~= "function" then return nil end
    local ok, rows = pcall(resolver, feature, component)
    if not ok or type(rows) ~= "table" then return nil, true end
    return rows
end

function Components:GetEffectiveState(component)
    if type(component) == "string" then
        component = self.registry[component]
    end
    if not component then
        return { effective = false, reason = CoreText("component.not_found", "组件不存在。"), tone = "danger" }
    end

    local feature = component.feature or component
    local resolver = component.getEffectiveState or component.GetEffectiveState
    if type(resolver) ~= "function" and type(feature) == "table" then
        resolver = feature.getEffectiveState or feature.GetEffectiveState
    end
    if type(resolver) ~= "function" then
        return { effective = true }
    end

    local ok, value, reason, tone = pcall(resolver, feature, component)
    if not ok then
        return {
            effective = false,
            reason = "组件状态检查失败：" .. tostring(value),
            tone = "danger",
        }
    end

    return NormalizeEffectiveState(value, reason, tone)
end

local function MergeMissing(target, source)
    if type(target) ~= "table" or type(source) ~= "table" or target == source then
        return
    end
    for key, value in pairs(source) do
        if target[key] == nil then
            target[key] = value
        end
    end
end

local function CopyDefaultValue(value)
    if type(value) ~= "table" then
        return value
    end

    local result = {}
    for key, item in pairs(value) do
        result[key] = CopyDefaultValue(item)
    end
    return result
end

local function FillDefaults(target, defaults)
    if type(target) ~= "table" or type(defaults) ~= "table" then
        return target
    end

    for key, value in pairs(defaults) do
        if target[key] == nil then
            target[key] = CopyDefaultValue(value)
        elseif type(target[key]) == "table" and type(value) == "table" then
            FillDefaults(target[key], value)
        end
    end
    return target
end

local function EnsureStore(productId)
    local profile
    if YUI.DB and YUI.DB.GetProfile then
        profile = YUI.DB:GetProfile(productId or YUI.ProductId or "suite")
    end

    if type(profile) ~= "table" then
        return nil
    end

    local store = profile.Components
    if type(store) ~= "table" then
        store = {}
        profile.Components = store
    end

    local legacyStore = profile.YBox
    if legacyStore ~= nil then
        if type(legacyStore) == "table" then
            MergeMissing(store, legacyStore)
        end
        profile.YBox = nil
    end

    return store
end

-- Isolated configuration for cold consumers. Does not migrate or initialize storage.
function Components:CopyConfigSnapshot(configKey, defaults, productId)
    local profile = YUI.DB and YUI.DB.GetProfile and YUI.DB:GetProfile(productId or YUI.ProductId or "suite")
    if type(profile) ~= "table" then return nil end
    local store = profile.Components
    local raw = type(store) == "table" and store[configKey]
    if type(raw) ~= "table" and type(profile.YBox) == "table" then raw = profile.YBox[configKey] end
    return FillDefaults(CopyDefaultValue(type(raw) == "table" and raw or {}), defaults)
end

-- Configuration truth only: absence/errors must not become a disabled state.
function Components:GetConfiguredEnableState(key)
    local component = self.registry[key]
    local feature = component and component.feature
    if not feature or not (YUI.DB and YUI.DB.GetProfile) then return "unknown" end
    local ok, profile = pcall(YUI.DB.GetProfile, YUI.DB, component.product or YUI.ProductId or "suite")
    if not ok or type(profile) ~= "table" then return "unknown" end
    local store, legacy = profile.Components, profile.YBox
    if (store ~= nil and type(store) ~= "table") or (legacy ~= nil and type(legacy) ~= "table") then return "unknown" end
    local master = store and store[TOOLBOX_ENABLED_KEY]
    if master == nil then master = legacy and legacy[TOOLBOX_ENABLED_KEY] end
    if IsToolboxControlledComponent(component) and master == false then return "disabled" end
    local enabled = store and store[key]
    if enabled == nil then enabled = legacy and legacy[key] end
    if enabled == nil then enabled = feature.default end
    if enabled == false then return "disabled" end
    if enabled == true then return "enabled" end
    return "unknown"
end

function Components:GetStore(productId)
    return EnsureStore(productId or YUI.ProductId or "suite")
end

function Components:EnsureConfig(configKey, defaults, productId)
    if type(configKey) ~= "string" or configKey == "" then
        return nil
    end

    local store = self:GetStore(productId)
    if not store then
        return nil
    end

    if type(store[configKey]) ~= "table" then
        store[configKey] = {}
    end

    return FillDefaults(store[configKey], defaults), store
end

function Components:GetStoreValue(key, default, productId)
    if type(key) ~= "string" or key == "" then
        return default
    end

    local store = self:GetStore(productId)
    if store and store[key] ~= nil then
        return store[key]
    end
    return default
end

function Components:SetStoreValue(key, value, productId)
    if type(key) ~= "string" or key == "" then
        return false
    end

    local store = self:GetStore(productId)
    if not store then
        return false
    end

    store[key] = value
    return true
end

local function GetFeatureEnabled(key, feature)
    local store = EnsureStore(feature and feature.product)
    if store and store[key] ~= nil then
        return store[key] == true
    end
    return feature and feature.default == true
end

local function RefreshAutoRepairState(key)
    -- Shared Core must also support product scripts that predate provider-aware repair.
    if key == "TradeEnhancement" and YUI.AutoRepair and YUI.AutoRepair.RefreshEnabledState then
        YUI.AutoRepair:RefreshEnabledState()
    end
end

local function InitializeFeature(key, feature)
    if not key or not feature then
        return false
    end

    local store = EnsureStore(feature and feature.product)
    if not store then
        return false
    end

    if type(feature.migrate) == "function" then
        local migrated, err = pcall(feature.migrate, store, feature.product)
        if not migrated then
            Components.initializedFeatureErrors[key] = tostring(err)
            return false
        end
    end

    local isEnabled = store[key]
    if isEnabled == nil then
        isEnabled = feature.default == true
        store[key] = isEnabled
    else
        isEnabled = isEnabled == true
    end

    if Components.initializedFeatures[key] and Components.initializedFeatureStates[key] == isEnabled then
        return false
    end

    if feature.callback then
        local traceRecord
        if YUI.Trace and YUI.Trace.Begin then
            traceRecord = YUI.Trace:Begin("Modules", "Component:" .. tostring(key), isEnabled and "enabled" or "disabled", {
                moduleId = "component:" .. tostring(key),
                phase = isEnabled and "enabled" or "disabled",
                durationKind = "sync",
                blocking = true,
            })
        end
        local success, err = pcall(feature.callback, isEnabled)
        if traceRecord and YUI.Trace and YUI.Trace.Finish then
            YUI.Trace:Finish(traceRecord, success and "ok" or "error", success and nil or err)
        end
        if not success then
            Components.initializedFeatureErrors[key] = tostring(err)
            print("|cffff0000YUI Component Error:|r Feature '" .. (feature.name or key) .. "' failed: " .. tostring(err))
            return false
        end
    end

    Components.initializedFeatures[key] = true
    Components.initializedFeatureStates[key] = isEnabled
    Components.initializedFeatureErrors[key] = nil
    RefreshAutoRepairState(key)
    return true
end

local function RegisterComponentBridge(key, feature)
    if not Components.Register then
        return
    end

    local meta = FEATURE_META[key] or {}
    local settingsMode = feature.settingsMode or meta.settingsMode
    if not settingsMode then
        settingsMode = feature.GetOptions and "inline" or "toggleOnly"
    end
    local modSwitchImageCrop = feature.modSwitchImageCrop
    if modSwitchImageCrop == nil then
        modSwitchImageCrop = meta.modSwitchImageCrop
    end
    local isBeta = feature.isBeta
    if isBeta == nil then
        isBeta = meta.isBeta
    end

    Components:Register({
        id = key,
        kind = "component",
        displayName = feature.name or key,
        description = feature.description or "",
        localeNamespace = feature.localeNamespace or key,
        nameKey = feature.nameKey,
        descriptionKey = feature.descriptionKey,
        tags = CopyArray(feature.tags or meta.tags, { Components.TAGS[2] }),
        settingsMode = settingsMode,
        standalone = feature.standalone ~= nil and feature.standalone or meta.standalone,
        toolboxManaged = feature.toolboxManaged == true,
        product = feature.product or meta.product or YUI.ProductId or "suite",
        order = meta.order or feature.order,
        storageKey = feature.storageKey or key,
        sourceRoot = feature.sourceRoot or meta.sourceRoot,
        versions = feature.versions or feature.version or meta.versions,
        mediaBundles = CopyArray(feature.mediaBundles or meta.mediaBundles),
        assetFolders = CopyArray(feature.assetFolders or meta.assetFolders),
        modSwitchImage = feature.modSwitchImage or meta.modSwitchImage,
        modSwitchImageCrop = modSwitchImageCrop,
        modSwitchImageTexCoords = feature.modSwitchImageTexCoords or meta.modSwitchImageTexCoords,
        modSwitchImageInset = feature.modSwitchImageInset or meta.modSwitchImageInset,
        isBeta = isBeta == true,
        feature = feature,
        GetOptions = feature.GetOptions,
        getEnabled = function()
            return GetFeatureEnabled(key, feature)
        end,
        setEnabled = function(_, enabled)
            return Components:SetFeatureEnabled(key, enabled)
        end,
        openSettings = function()
            if not YUI.Settings then return end
            if YUI.Settings.OpenComponentFeature then
                YUI.Settings:OpenComponentFeature(key)
            elseif YUI.Settings.OpenYBoxFeature then
                YUI.Settings:OpenYBoxFeature(key)
            end
        end,
    })
end

function Components:RegisterFeature(key, options)
    if type(key) ~= "string" or key == "" or type(options) ~= "table" then
        return nil
    end

    if YUI.Debug then
        YUI:Debug(string.format("Components | RegisterFeature | %s | %s", key, options.name or key))
    end
    if self.features[key] then
        local existing = self.features[key]
        if self._featuresInitialized then
            InitializeFeature(key, existing)
        end
        return existing
    end

    if options.default == nil then
        options.default = false
    end
    options.id = options.id or key
    options.storageKey = options.storageKey or key

    local meta = FEATURE_META[key]
    if meta then
        options.tags = options.tags or CopyArray(meta.tags)
        options.settingsMode = options.settingsMode or meta.settingsMode
        options.standalone = options.standalone ~= nil and options.standalone or meta.standalone
        if options.toolboxManaged == nil then
            options.toolboxManaged = meta.toolboxManaged == true
        end
        options.product = options.product or meta.product or YUI.ProductId or "suite"
        options.order = meta.order or options.order
        options.sourceRoot = options.sourceRoot or meta.sourceRoot
        options.versions = options.versions or meta.versions
        options.mediaBundles = options.mediaBundles or CopyArray(meta.mediaBundles)
        options.assetFolders = options.assetFolders or CopyArray(meta.assetFolders)
        options.modSwitchImage = options.modSwitchImage or meta.modSwitchImage
        if options.modSwitchImageCrop == nil then
            options.modSwitchImageCrop = meta.modSwitchImageCrop
        end
        options.modSwitchImageTexCoords = options.modSwitchImageTexCoords or meta.modSwitchImageTexCoords
        options.modSwitchImageInset = options.modSwitchImageInset or meta.modSwitchImageInset
        if options.isBeta == nil then
            options.isBeta = meta.isBeta == true
        end
    end

    self.features[key] = options
    RegisterComponentBridge(key, options)
    if self._featuresInitialized then
        InitializeFeature(key, options)
    end
    return options
end

function Components:InitializeFeatures()
    local traceRecord
    if YUI.Trace and YUI.Trace.Begin then
        traceRecord = YUI.Trace:Begin("Login", "Components:InitializeFeatures", nil, {
            moduleId = "YUI.Components",
            phase = "InitializeFeatures",
            durationKind = "sync",
            blocking = true,
        })
    end

    self._featuresInitialized = true

    for key, feature in pairs(self.features) do
        InitializeFeature(key, feature)
    end

    if traceRecord and YUI.Trace and YUI.Trace.Finish then
        YUI.Trace:Finish(traceRecord, "ok")
    end
end

function Components:Initialize()
    return self:InitializeFeatures()
end

function Components:SetFeatureEnabled(key, enable, options)
    local feature = self.features[key]
    if not feature then
        return false
    end

    enable = enable == true
    if YUI.Debug then
        YUI:Debug(string.format("Components | SetFeatureEnabled | %s | %s", key, enable and "enabled" or "disabled"))
    end

    local store = EnsureStore(feature and feature.product)
    if store then
        store[key] = enable
        local meta = FEATURE_META[key] or {}
        local toolboxManaged = feature and feature.toolboxManaged == true
        if enable and (toolboxManaged or (feature.standalone ~= true and meta.standalone ~= true)) then
            store[TOOLBOX_ENABLED_KEY] = true
        end
    end

    if feature.callback then
        local success, err = pcall(feature.callback, enable)
        if not success then
            self.initializedFeatureErrors[key] = tostring(err)
            print("|cffff0000YUI Component Error:|r Feature '" .. (feature.name or key) .. "' failed: " .. tostring(err))
        else
            self.initializedFeatures[key] = true
            self.initializedFeatureStates[key] = enable
            self.initializedFeatureErrors[key] = nil
        end
    else
        self.initializedFeatures[key] = true
        self.initializedFeatureStates[key] = enable
        self.initializedFeatureErrors[key] = nil
    end

    RefreshAutoRepairState(key)
    if feature.requiresReload and not (type(options) == "table" and options.suppressReload == true)
        and YUI.Settings and YUI.Settings.ShowReload then
        YUI.Settings:ShowReload()
    end
    return true
end

function Components:IsToolboxEnabled(productId)
    local store = EnsureStore(productId or "suite")
    if store and store[TOOLBOX_ENABLED_KEY] ~= nil then
        return store[TOOLBOX_ENABLED_KEY] == true
    end
    return true
end

function Components:SetToolboxEnabled(enabled, productId)
    local store = EnsureStore(productId or "suite")
    if not store then
        return false
    end

    enabled = enabled == true
    store[TOOLBOX_ENABLED_KEY] = enabled

    if enabled then
        local snapshot = type(store[TOOLBOX_SNAPSHOT_KEY]) == "table" and store[TOOLBOX_SNAPSHOT_KEY] or nil
        ForEachToolboxComponent(self, function(id, component)
            local nextEnabled
            if snapshot and snapshot[id] ~= nil then
                nextEnabled = snapshot[id] == true
            elseif component.feature then
                nextEnabled = component.feature.default == true
            else
                nextEnabled = component.default == true or component.defaultEnabled == true
            end
            self:SetEnabled(component, nextEnabled)
        end)
    else
        local snapshot = {}
        ForEachToolboxComponent(self, function(id, component)
            snapshot[id] = self:IsEnabled(component) == true
        end)
        store[TOOLBOX_SNAPSHOT_KEY] = snapshot
        ForEachToolboxComponent(self, function(_, component)
            self:SetEnabled(component, false)
        end)
    end

    return true
end

if YUI.Event then
    YUI.Event:On("YUI_DB_READY", function()
        if YUI.Trace and YUI.Trace.Measure then
            YUI.Trace:Measure("Framework", "Components store", function()
                EnsureStore(YUI.ProductId or "suite")
            end, nil, {
                moduleId = "YUI.Components",
                phase = "EnsureStore",
            })
        else
            EnsureStore(YUI.ProductId or "suite")
        end
    end, Components, {
        priority = 8000,
        traceName = "Components:EnsureStore",
        moduleId = "YUI.Components",
        phase = "YUI_DB_READY",
    })

    YUI.Event:Once("YUI_LOGIN_READY", function()
        Components:InitializeFeatures()
    end, Components, {
        priority = -100,
        traceName = "Components:InitializeFeatures(login)",
        moduleId = "YUI.Components",
        phase = "YUI_LOGIN_READY",
    })

    YUI.Event:Once("YUI_WORLD_READY", function()
        Components:InitializeFeatures()
    end, Components, {
        priority = -100,
        traceName = "Components:InitializeFeatures(world)",
        moduleId = "YUI.Components",
        phase = "YUI_WORLD_READY",
    })
end
