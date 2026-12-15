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

YUI.DB = YUI.DB or {}
local DB = YUI.DB

local SCHEMA_VERSION = 2
local MIGRATION_KEY = "legacyToV2"
local NATIVE_INTERFACE_MIGRATION_KEY = "nativeInterfaceV2"
local NATIVE_INTERFACE_MIGRATION_VERSION = 3

local APPEARANCE_LEGACY_KEYS = {
    elvUI = "YUISkins",
    eqolUnitFrames = "YUISkins_EQoL",
    eqolPowerBorder = "YUISkins_EQoLPowerBorder",
    shadow = "YUISkins_Shadow",
    noise = "YUISkins_Noise",
    lightMode = "YUISkins_LightMode",
}

local YBAR_TELEPORTS_LEGACY_KEYS = {
    "hearthstoneMode",
    "customHearthstone",
}

local YBAR_SIZE_LEGACY_KEYS = {
    "fontSize",
    "iconSize",
    "iconSpacing",
}

local LEGACY_COMPONENT_KEY_MAP = {
    AuctionHelper = "AuctionHelper",
    ChatBar = "ChatBar",
    ElvUIAdapter = "ElvUIAdapter",
    NDuiAdapter = "NDuiAdapter",
    EQoLAdapter = "EQoLAdapter",
    MasqueSupport = "MasqueSupport",
    YDamageMeter = "YDamageMeter",
    RaidOptimization = "RaidOptimization",
    SXMusic = "SXMusic",
    SyncFriendlyNameplates = "SyncFriendlyNameplates",
    GameMenuButtons = "GameMenuButtons",
    LoginCheck = "LoginCheck",
    MapPos = "MapPosition",
    MapPosition = "MapPosition",
    MinimapCollection = "MinimapCollection",
    TabChat = "TabChat",
    TradeEnhancement = "TradeEnhancement",
}

local LEGACY_CONFIG_ALLOWLIST = {
    ChatBar_Config = {
        style = true,
        direction = true,
        reverse = true,
        width = true,
        height = true,
        spacing = true,
        autoHide = true,
        blockTexture = true,
        blockShadow = true,
        notifyPosition = true,
        maskWhisperName = true,
        iconOffsetX = true,
        iconOffsetY = true,
        font = true,
        locked = true,
        channels = true,
        pos = true,
    },
    MinimapCollection_Config = {
        iconSize = true,
        showOnMouseOver = true,
        expandMode = true,
        mainIconVisibility = true,
        panelPosition = true,
        panelBackground = true,
        spacingX = true,
        spacingY = true,
        mainIconSize = true,
        mainIconOffset = true,
    },
    ElvUIAdapter_Config = {
        disablePetFrame = true,
        tooltip_itemLevel = true,
        hideSellPrice = true,
        roleIcon = true,
    },
    EQoLAdapter_Config = {
        uiScale = true,
        enableScale = true,
        hideXPBar = true,
        hideRepBar = true,
        ufHealthTextSize = true,
        centerMinimapZoneText = true,
        worldMapScale = true,
        fixTopCenterWidget = true,
        topCenterOffsetY = true,
        enableQueueStatus = true,
        queueStatusSize = true,
        queueStatusAnchor = true,
        queueStatusOffsetX = true,
        queueStatusOffsetY = true,
        hideMinimapZoom = true,
        hideBlizzardRaidManager = true,
        enableShiftFocus = true,
        autoAdaptBelowMinimapWidget = true,
        adaptUFHeight = true,
    },
    LoginCheck_Config = {
        Welcome = true,
        CVar = true,
        DataVersion = true,
        LoadOutdatedAddOns = true,
        CheckAddonConflict = true,
        AutoMatchProfile = true,
        Installer = true,
        EditModeSwitch = true,
    },
    MasqueSupport_Config = {
        blizzardActionBars = true,
        blizzardAuras = true,
    },
    RaidOptimization_Config = {
        DisableElvUIPortrait = true,
    },
    SXMusic_Config = {
        builtin = true,
        custom = true,
        channel = true,
        customRows = true,
    },
    TradeEnhancement_Config = {
        tradeWhisper = true,
        autoBag = true,
        merchantFrame = true,
        autoDelete = true,
        batchBuy = true,
        batchBuyMaxQuantity = 999,
        batchBuyPriceWarningGold = 10000,
    },
}

local LEGACY_COMPONENT_TABLE_CONFIG_MAP = {
    ChatBar = "ChatBar_Config",
    MinimapCollection = "MinimapCollection_Config",
    ElvUIAdapter = "ElvUIAdapter_Config",
    EQoLAdapter = "EQoLAdapter_Config",
    LoginCheck = "LoginCheck_Config",
    MasqueSupport = "MasqueSupport_Config",
    RaidOptimization = "RaidOptimization_Config",
    SXMusic = "SXMusic_Config",
    TradeEnhancement = "TradeEnhancement_Config",
}

local LEGACY_YBOX_HANDLED_ELSEWHERE = {
    YUISkins = true,
    YUISkins_EQoL = true,
    YUISkins_EQoLPowerBorder = true,
    YUISkins_Shadow = true,
    YUISkins_Noise = true,
    YUISkins_LightMode = true,
    RoleIcon = true,
}

local function CopyValue(value, seen)
    if type(value) ~= "table" then
        return value
    end

    seen = seen or {}
    if seen[value] then
        return seen[value]
    end

    local result = {}
    seen[value] = result
    for key, item in pairs(value) do
        result[CopyValue(key, seen)] = CopyValue(item, seen)
    end
    return result
end

local function EnsureTable(parent, key)
    if type(parent[key]) ~= "table" then
        parent[key] = {}
    end
    return parent[key]
end

local function AddStats(stats, key, amount)
    stats[key] = (stats[key] or 0) + (amount or 1)
end

local function SetMissing(target, key, value, stats)
    if type(target) ~= "table" or key == nil or value == nil then
        return false
    end

    if target[key] == nil then
        target[key] = CopyValue(value)
        AddStats(stats, "fields")
        return true
    end

    if target[key] ~= value then
        AddStats(stats, "conflicts")
    end
    return false
end

local function CopyAllowedConfig(source, target, allowlist, stats)
    if type(source) ~= "table" or type(target) ~= "table" or type(allowlist) ~= "table" then
        return false
    end

    local copied = false
    for key, value in pairs(source) do
        if allowlist[key] then
            if SetMissing(target, key, value, stats) then
                copied = true
            end
        else
            AddStats(stats, "unmapped")
        end
    end
    return copied
end

local function MigrateLegacyComponents(profile, stats)
    local ybox = profile.YBox
    if type(ybox) ~= "table" then
        return
    end

    local components = EnsureTable(profile, "Components")
    local copied = 0
    for key, value in pairs(ybox) do
        local componentKey = LEGACY_COMPONENT_KEY_MAP[key]
        local configAllowlist = LEGACY_CONFIG_ALLOWLIST[key]

        if key == "HideErrorMessages" then
            local config = EnsureTable(components, "UtilityTools_Config")
            local hideErrors = EnsureTable(config, "hideErrors")
            if SetMissing(hideErrors, "enabled", type(value) == "table" or value == true, stats) then
                copied = copied + 1
            end
            if SetMissing(components, "UtilityTools", true, stats) then
                copied = copied + 1
            end
        elseif componentKey then
            if type(value) == "table" then
                local configKey = LEGACY_COMPONENT_TABLE_CONFIG_MAP[key]
                local allowlist = configKey and LEGACY_CONFIG_ALLOWLIST[configKey]
                if allowlist then
                    local target = EnsureTable(components, configKey)
                    if CopyAllowedConfig(value, target, allowlist, stats) then
                        copied = copied + 1
                    end
                end
            end
            if SetMissing(components, componentKey, type(value) == "table" or value == true, stats) then
                copied = copied + 1
            end
        elseif configAllowlist then
            local target = EnsureTable(components, key)
            if CopyAllowedConfig(value, target, configAllowlist, stats) then
                copied = copied + 1
            end
        elseif key == "RoleIcon" then
            local target = EnsureTable(components, "ElvUIAdapter_Config")
            if SetMissing(target, "roleIcon", value == true, stats) then
                copied = copied + 1
            end
        elseif not LEGACY_YBOX_HANDLED_ELSEWHERE[key] then
            AddStats(stats, "unmapped")
        end
    end

    profile.YBox = nil
    AddStats(stats, "profilesWithLegacy")
    AddStats(stats, "containers")
    if copied == 0 and (stats.unmapped or 0) == 0 then
        AddStats(stats, "conflicts")
    end
end

local function GetLegacyBoolean(profile, components, legacyKey)
    if type(components) == "table" and components[legacyKey] ~= nil then
        return components[legacyKey] == true, true
    end
    if type(profile.YBox) == "table" and profile.YBox[legacyKey] ~= nil then
        return profile.YBox[legacyKey] == true, true
    end
    if profile[legacyKey] ~= nil then
        return profile[legacyKey] == true, true
    end
    return nil, false
end

local function MigrateAppearance(profile, stats)
    local components = type(profile.Components) == "table" and profile.Components or nil
    local pendingSkins = {}
    local hasSkinLegacy = false

    for key, legacyKey in pairs(APPEARANCE_LEGACY_KEYS) do
        local value, found = GetLegacyBoolean(profile, components, legacyKey)
        if found then
            pendingSkins[key] = value
            hasSkinLegacy = true
        end
    end

    local hasDetailsSyncLegacy = profile.PluginSkins_DetailsSpecSync ~= nil
    if not hasSkinLegacy and not hasDetailsSyncLegacy then
        return
    end

    local appearance = EnsureTable(profile, "Appearance")
    if hasSkinLegacy then
        local skins = EnsureTable(appearance, "skins")
        for key, value in pairs(pendingSkins) do
            SetMissing(skins, key, value, stats)
        end
    end

    if profile.PluginSkins_DetailsSpecSync ~= nil then
        local scopes = EnsureTable(appearance, "classSpecIconScopes")
        SetMissing(scopes, "details_spec_sync", profile.PluginSkins_DetailsSpecSync == true, stats)
    end
end

local function MigrateYBar(profile, stats)
    local ybar = profile.YBar
    if type(ybar) ~= "table" then
        local hasLegacy = false
        if profile.YBar_Enable ~= nil then
            hasLegacy = true
        end
        for _, key in ipairs(YBAR_TELEPORTS_LEGACY_KEYS) do
            if profile[key] ~= nil then
                hasLegacy = true
                break
            end
        end
        if not hasLegacy then
            for _, key in ipairs(YBAR_SIZE_LEGACY_KEYS) do
                if profile[key] ~= nil then
                    hasLegacy = true
                    break
                end
            end
        end
        if not hasLegacy then
            return
        end
        ybar = EnsureTable(profile, "YBar")
    end

    if profile.YBar_Enable ~= nil then
        SetMissing(ybar, "enable", profile.YBar_Enable == true, stats)
    end

    local teleports = EnsureTable(ybar, "Teleports")
    local talents = EnsureTable(ybar, "Talents")

    for _, key in ipairs(YBAR_TELEPORTS_LEGACY_KEYS) do
        if profile[key] ~= nil then
            SetMissing(teleports, key, profile[key], stats)
        end
    end

    for _, key in ipairs(YBAR_SIZE_LEGACY_KEYS) do
        if profile[key] ~= nil then
            SetMissing(teleports, key, profile[key], stats)
            SetMissing(talents, key, profile[key], stats)
        end
    end
end

local function MigrateTradeEnhancement(profile, stats)
    if profile.TradeWhisper == nil and profile.TradeAutoBag == nil then
        return
    end

    local components = EnsureTable(profile, "Components")
    local config = EnsureTable(components, "TradeEnhancement_Config")
    if profile.TradeWhisper ~= nil then
        SetMissing(config, "tradeWhisper", profile.TradeWhisper == true, stats)
    end
    if profile.TradeAutoBag ~= nil then
        SetMissing(config, "autoBag", profile.TradeAutoBag == true, stats)
    end
end

function DB:NormalizeLegacyProfile(profile, stats)
    if type(profile) ~= "table" then
        return nil
    end

    stats = stats or {}
    AddStats(stats, "profiles")

    MigrateAppearance(profile, stats)
    MigrateYBar(profile, stats)
    MigrateTradeEnhancement(profile, stats)
    MigrateLegacyComponents(profile, stats)

    return stats
end

local function ResolveSavedVariables(db, savedVariableName)
    if type(db) == "table" and type(db.sv) == "table" then
        return db.sv
    end
    if savedVariableName and _G and type(_G[savedVariableName]) == "table" then
        return _G[savedVariableName]
    end
    return nil
end

local function GetLocaleText(key, fallback, ...)
    local text = fallback
    if YUI.Locale and YUI.Locale.Get then
        local locale = YUI.Locale:Get("Core")
        if type(locale) == "table" and locale[key] then
            text = locale[key]
        end
    end

    if select("#", ...) > 0 then
        return string.format(text, ...)
    end
    return text
end

local function PrintMigration(key, fallback, ...)
    if YUI.Print then
        YUI:Print(GetLocaleText(key, fallback, ...))
    elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ffffYUI|r " .. GetLocaleText(key, fallback, ...))
    elseif print then
        print("YUI " .. GetLocaleText(key, fallback, ...))
    end
end

function DB:MigrateSavedVariablesToV2(db, savedVariableName)
    local sv = ResolveSavedVariables(db, savedVariableName)
    if type(sv) ~= "table" then
        return nil
    end

    if type(sv.global) ~= "table" then
        sv.global = {}
    end
    local global = sv.global
    if type(global._yuiMigrations) ~= "table" then
        global._yuiMigrations = {}
    end

    if global._yuiDBSchemaVersion == SCHEMA_VERSION and global._yuiMigrations[MIGRATION_KEY] == true then
        return {
            skipped = true,
            schema = SCHEMA_VERSION,
        }
    end

    local stats = {
        profiles = 0,
        fields = 0,
        containers = 0,
        conflicts = 0,
        profilesWithLegacy = 0,
        unmapped = 0,
    }

    if type(sv.profiles) == "table" then
        for _, profile in pairs(sv.profiles) do
            self:NormalizeLegacyProfile(profile, stats)
        end
    end

    global._yuiDBSchemaVersion = SCHEMA_VERSION
    global._yuiMigrations[MIGRATION_KEY] = true

    if stats.fields > 0 or stats.containers > 0 then
        PrintMigration("db.migration.legacy_v2.start", "检测到旧版本 YUI 配置，正在迁移。")
        PrintMigration("db.migration.legacy_v2.done", "旧版本 YUI 配置迁移完成：%d 个配置文件，%d 个设置项。", stats.profiles, stats.fields)
        if stats.conflicts > 0 or stats.unmapped > 0 then
            PrintMigration("db.migration.legacy_v2.partial", "部分旧设置可能无法完全复原。")
        end
    end

    stats.schema = SCHEMA_VERSION
    return stats
end

local function ResolveLegacyYActionBarVisibility(profile, key)
    local actionBar = type(profile.YActionBar) == "table" and profile.YActionBar or nil
    if not (actionBar and actionBar.enabled == true) then return false end
    local blizzardUI = type(actionBar.blizzardUI) == "table" and actionBar.blizzardUI or nil
    return not (blizzardUI and blizzardUI[key] == "show")
end

local function ResolveLegacyUtilityOption(profile, key)
    if YUI.IsRetail ~= true then return false end
    local components = type(profile.Components) == "table" and profile.Components or nil
    if components and components.UtilityTools == false then return false end
    local utility = components and type(components.UtilityTools_Config) == "table"
        and components.UtilityTools_Config or nil
    local native = utility and type(utility.nativeInterface) == "table"
        and utility.nativeInterface or nil
    return native and native[key] == true or false
end

local COMMON_NATIVE_INTERFACE_KEYS = {
    "hideStatusTrackingBars",
    "hideMicroMenu",
    "manageBagsBar",
}

local RETAIL_NATIVE_INTERFACE_KEYS = {
    "hideBuffCollapseButton",
    "manageTopCenterWidget",
    "managePowerBarWidget",
    "suppressSupertrackTutorial",
}

local RETAIL_NATIVE_INTERFACE_LEGACY_KEYS = {
    hideBuffCollapseButton = "hideBuffCollapseButton",
    manageTopCenterWidget = "topCenterWidget",
    managePowerBarWidget = "powerBarWidget",
}

local COMMON_NATIVE_INTERFACE_ALLOWED = {
    tooltipInstantHide = true,
    hideStatusTrackingBars = true,
    hideMicroMenu = true,
    bagsBarVisibility = true,
    manageBagsBar = true,
    _migrationVersion = true,
}

local RETAIL_NATIVE_INTERFACE_ALLOWED = {
    tooltipInstantHide = true,
    hideStatusTrackingBars = true,
    hideMicroMenu = true,
    bagsBarVisibility = true,
    manageBagsBar = true,
    hideBuffCollapseButton = true,
    manageTopCenterWidget = true,
    managePowerBarWidget = true,
    suppressSupertrackTutorial = true,
    _migrationVersion = true,
}

local function NativeSocialFontSize(config)
    local size = type(config) == "table" and rawget(config, "socialFontSize")
    if type(size) == "number" and size >= 11 and size <= 18 and size == math.floor(size) then return size end
    return 14
end

local function IsNormalizedNativeInterfaceConfig(config)
    if type(config) ~= "table"
        or config._migrationVersion ~= NATIVE_INTERFACE_MIGRATION_VERSION
        or type(rawget(config, "manageBagsBar")) ~= "boolean" then
        return false
    end
    for _, key in ipairs(COMMON_NATIVE_INTERFACE_KEYS) do
        if type(config[key]) ~= "boolean" then return false end
    end
    if config.tooltipInstantHide ~= nil and type(config.tooltipInstantHide) ~= "boolean" then return false end
    if config.bagsBarVisibility ~= "auto" and config.bagsBarVisibility ~= "hide"
        and config.bagsBarVisibility ~= "show" then return false end
    if YUI.IsForever == true and type(config.fixBagSortButton) ~= "boolean" then return false end
    if YUI.IsForever == true and type(config.fixProfessionsIcon) ~= "boolean" then return false end
    if YUI.IsForever == true and type(config.questLootSparkles) ~= "boolean" then return false end
    if YUI.IsForever == true and type(config.hideRaidManager) ~= "boolean" then return false end
    if YUI.IsForever == true and type(config.manageErrorMessages) ~= "boolean" then return false end
    if YUI.IsForever == true and (type(rawget(config, "friendsEnhancementEnabled")) ~= "boolean"
        or type(rawget(config, "characterEnhancementEnabled")) ~= "boolean"
        or type(rawget(config, "socialListCompact")) ~= "boolean"
        or type(rawget(config, "currentGameFirst")) ~= "boolean"
        or rawget(config, "socialFontSize") ~= NativeSocialFontSize(config)
        or type(rawget(config, "characterBottomTabs")) ~= "boolean") then return false end
    if YUI.IsRetail == true then
        for _, key in ipairs(RETAIL_NATIVE_INTERFACE_KEYS) do
            if type(config[key]) ~= "boolean" then return false end
        end
    end
    local expected = YUI.IsRetail == true
        and RETAIL_NATIVE_INTERFACE_ALLOWED or COMMON_NATIVE_INTERFACE_ALLOWED
    for key in pairs(config) do
        local foreverField = YUI.IsForever == true and (key == "compactBetaReporter"
            or key == "windowMovement" or key == "fixBagSortButton" or key == "fixProfessionsIcon" or key == "questLootSparkles"
            or key == "hideRaidManager" or key == "manageErrorMessages"
            or key == "friendsEnhancementEnabled" or key == "characterEnhancementEnabled"
            or key == "socialListCompact" or key == "currentGameFirst" or key == "socialFontSize" or key == "characterBottomTabs")
        if expected[key] ~= true and not foreverField then return false end
    end
    return true
end

local function NativeInterfaceConfigsEqual(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    for key, value in pairs(left) do
        if right[key] ~= value then return false end
    end
    for key, value in pairs(right) do
        if left[key] ~= value then return false end
    end
    return true
end

local function BuildNativeInterfaceCandidate(profile)
    if YUI.CoreMode ~= "suite" or YUI.IsMists == true or type(profile) ~= "table" then
        return nil, nil, "not-applicable"
    end

    local components = type(profile.Components) == "table" and profile.Components or nil
    local current = components and components.NativeInterface_Config or nil
    if IsNormalizedNativeInterfaceConfig(current) then return current, current end
    local candidate = {}
    -- Retain the former component field until MouseEnhancement can migrate it.
    if type(current) == "table" and type(current.tooltipInstantHide) == "boolean" then
        candidate.tooltipInstantHide = current.tooltipInstantHide
    end
    -- Persisted choices take precedence over newly introduced profile defaults.
    local mode = type(current) == "table" and rawget(current, "bagsBarVisibility") or nil
    if mode == "auto" or mode == "hide" or mode == "show" then
        candidate.bagsBarVisibility = mode
    elseif type(current) == "table" and type(current.hideBagsBar) == "boolean" then
        candidate.bagsBarVisibility = current.hideBagsBar and "auto" or "show"
    elseif type(profile.YActionBar) == "table" then
        candidate.bagsBarVisibility = ResolveLegacyYActionBarVisibility(profile, "bagsBar") and "auto" or "show"
    else
        candidate.bagsBarVisibility = "auto"
    end
    for _, key in ipairs(COMMON_NATIVE_INTERFACE_KEYS) do
        if key == "manageBagsBar" then
            candidate[key] = type(current) ~= "table" or rawget(current, key) ~= false
        elseif type(current) == "table" and type(current[key]) == "boolean" then
            candidate[key] = current[key]
        else
            candidate[key] = ResolveLegacyYActionBarVisibility(profile, key == "hideStatusTrackingBars"
                and "statusTrackingBars" or key == "hideMicroMenu" and "microMenu" or "bagsBar")
        end
    end
    if YUI.IsRetail == true then
        for _, key in ipairs(RETAIL_NATIVE_INTERFACE_KEYS) do
            if type(current) == "table" and type(current[key]) == "boolean" then
                candidate[key] = current[key]
            elseif key == "suppressSupertrackTutorial" then
                candidate[key] = true
            else
                candidate[key] = ResolveLegacyUtilityOption(profile, RETAIL_NATIVE_INTERFACE_LEGACY_KEYS[key])
            end
        end
    end
    candidate._migrationVersion = NATIVE_INTERFACE_MIGRATION_VERSION
    if YUI.IsForever == true then
        candidate.fixBagSortButton = not (type(current) == "table" and current.fixBagSortButton == false)
        candidate.fixProfessionsIcon = not (type(current) == "table" and current.fixProfessionsIcon == false)
        candidate.questLootSparkles = not (type(current) == "table" and current.questLootSparkles == false)
        candidate.hideRaidManager = type(current) == "table" and current.hideRaidManager == true or false
        candidate.manageErrorMessages = type(current) == "table" and current.manageErrorMessages == true or false
        candidate.friendsEnhancementEnabled = type(current) ~= "table" or rawget(current, "friendsEnhancementEnabled") ~= false
        candidate.characterEnhancementEnabled = type(current) ~= "table" or rawget(current, "characterEnhancementEnabled") ~= false
        candidate.socialListCompact = type(current) ~= "table" or rawget(current, "socialListCompact") ~= false
        candidate.currentGameFirst = type(current) ~= "table" or rawget(current, "currentGameFirst") ~= false
        candidate.socialFontSize = NativeSocialFontSize(current)
        local bottomTabs = type(current) == "table" and rawget(current, "characterBottomTabs")
        if type(current) == "table" and type(bottomTabs) == "boolean" then
            candidate.characterBottomTabs = bottomTabs
        else
            local equipment = components and components.CharacterEquipmentInfo_Config
            candidate.characterBottomTabs = not (type(equipment) == "table" and rawget(equipment, "foreverBottomTabs") == false)
        end
    end
    if YUI.IsForever == true and type(current) == "table" then
        for _, key in ipairs({ "compactBetaReporter", "windowMovement" }) do
            candidate[key] = current[key]
        end
    end
    return candidate, current
end

local function CommitNativeInterfaceCandidate(profile, candidate)
    local components = type(profile.Components) == "table" and profile.Components or nil
    if not components then
        components = {}
        profile.Components = components
    end
    components.NativeInterface_Config = candidate
end

function DB:NormalizeNativeInterfaceProfile(profile)
    local candidate, current, reason = BuildNativeInterfaceCandidate(profile)
    if not candidate then return false, reason end
    if NativeInterfaceConfigsEqual(current, candidate) then
        return true, "already-migrated"
    end

    CommitNativeInterfaceCandidate(profile, candidate)
    return true, "migrated"
end

function DB:MigrateNativeInterfaceV1(db, savedVariableName)
    if YUI.CoreMode ~= "suite" or YUI.IsMists == true or savedVariableName ~= "YUI_DB" then
        return { skipped = true, reason = "not-applicable" }
    end
    local sv = ResolveSavedVariables(db, savedVariableName)
    if type(sv) ~= "table" then return nil, "saved-variables-unavailable" end
    sv.global = type(sv.global) == "table" and sv.global or {}
    sv.global._yuiMigrations = type(sv.global._yuiMigrations) == "table"
        and sv.global._yuiMigrations or {}
    if sv.global._yuiMigrations[NATIVE_INTERFACE_MIGRATION_KEY] == true then
        return { skipped = true, migration = NATIVE_INTERFACE_MIGRATION_KEY }
    end

    local stats = { profiles = 0, migrated = 0 }
    local pending = {}
    if type(sv.profiles) == "table" then
        for _, profile in pairs(sv.profiles) do
            if type(profile) == "table" then
                stats.profiles = stats.profiles + 1
                local candidate, current, reason = BuildNativeInterfaceCandidate(profile)
                if not candidate then return nil, reason end
                if not NativeInterfaceConfigsEqual(current, candidate) then
                    pending[#pending + 1] = { profile = profile, candidate = candidate }
                end
            end
        end
    end
    for _, item in ipairs(pending) do
        CommitNativeInterfaceCandidate(item.profile, item.candidate)
    end
    stats.migrated = #pending
    sv.global._yuiMigrations[NATIVE_INTERFACE_MIGRATION_KEY] = true
    return stats
end

local function GetForeverCharacterNames()
    if not YUI.IsForever or not RegionalUniqueNamesEnabled or not RegionalUniqueNamesEnabled()
        or not UnitNameUnmodified then
        return nil
    end
    local first, surname = UnitNameUnmodified("player")
    if issecretvalue and (issecretvalue(first) or issecretvalue(surname)) then return nil end
    if type(first) ~= "string" or first == "" or type(surname) ~= "string" or surname == "" then return nil end
    return first .. " " .. surname, first
end

local characterPreferenceGroups = { "sound", "consolePreferences" }

local function VisitCharacterSections(sv, visit)
    if type(sv.char) == "table" then visit(sv.char, true) end
    if type(sv.namespaces) == "table" then
        for _, namespace in pairs(sv.namespaces) do
            if type(namespace) == "table" and type(namespace.char) == "table" then visit(namespace.char) end
        end
    end
    if type(sv.global) == "table" then
        for _, field in ipairs(characterPreferenceGroups) do
            local group = rawget(sv.global, field)
            if type(group) == "table" and type(group.characters) == "table" then visit(group.characters) end
        end
    end
end

local function MatchesLegacyCharacterKey(key, fullName, firstName)
    local name = type(key) == "string" and key:match("^(.-) %- .*$")
    return name and (name == fullName or name == firstName)
end

local function FindLegacyCharacterKeys(sv, fullName, firstName)
    local keys = {}
    local function Collect(section)
        if type(section) ~= "table" then return end
        for key in pairs(section) do
            if MatchesLegacyCharacterKey(key, fullName, firstName) then keys[key] = true end
        end
    end
    Collect(sv.profileKeys)
    Collect(sv.yuiProfileKeys)
    VisitCharacterSections(sv, Collect)
    return keys
end

local function RestoreEmptyList(source, target, apply)
    if type(source) ~= "table" or next(source) == nil or type(target) ~= "table" or next(target) then
        return false
    end
    if apply then
        for key, value in pairs(source) do target[key] = CopyValue(value) end
    end
    return true
end

local function RecoverCharacterFields(sv, sourceKey, targetKey, apply, manual)
    local changed = false
    VisitCharacterSections(sv, function(section, rootChar)
        if changed and not apply then return end
        local source, target = rawget(section, sourceKey), rawget(section, targetKey)
        if type(source) ~= "table" or (target ~= nil and type(target) ~= "table") then return end
        if manual and rootChar and target then
            -- These modules can create empty lists before Settings opens.
            changed = RestoreEmptyList(rawget(source, "ymapKnownFlightsForever"), rawget(target, "ymapKnownFlightsForever"), apply) or changed
            local oldItems = rawget(source, "YActionBarQuestItems")
            local currentItems = rawget(target, "YActionBarQuestItems")
            if type(oldItems) == "table" and type(currentItems) == "table" then
                changed = RestoreEmptyList(rawget(oldItems, "pins"), rawget(currentItems, "pins"), apply) or changed
            end
        end
        for field, value in pairs(source) do
            if not target or rawget(target, field) == nil then
                changed = true
                if not apply then return end
                if not target then
                    target = {}
                    section[targetKey] = target
                end
                target[field] = CopyValue(value)
            end
        end
    end)
    return changed
end

function DB:PrepareForeverCharacterRecovery(sv)
    if type(sv) ~= "table" then return nil end
    local fullName = GetForeverCharacterNames()
    if not fullName then return nil end

    -- AceDB writes Default during New, so an existing binding must be checked first.
    if type(sv.profileKeys) == "table" and sv.profileKeys[fullName] ~= nil then return nil end
    local profile = self:FindPersistedProfileName(sv, fullName)
    if profile then return { sv = sv, key = fullName, profile = profile } end

    -- Automatic recovery requires an exact full name and one old slot in this DB.
    local keys = FindLegacyCharacterKeys(sv, fullName)
    local legacyKey = next(keys)
    if not legacyKey or next(keys, legacyKey) then return nil end
    return { sv = sv, key = fullName, legacyKey = legacyKey, profile = self:FindPersistedProfileName(sv, legacyKey) }
end

function DB:ApplyForeverCharacterRecovery(db, recovery)
    if db.sv ~= recovery.sv or db.keys.char ~= recovery.key then return end
    if recovery.profile then db:SetProfile(recovery.profile) end
    if recovery.legacyKey then
        RecoverCharacterFields(db.sv, recovery.legacyKey, recovery.key, true)
    end
end

local function GetLegacyRecoveryContext(db)
    local savedVariableName = db and DB.databaseSavedVariables[db]
    if not savedVariableName or type(db.sv) ~= "table" or _G[savedVariableName] ~= db.sv then return nil end
    local fullName, firstName = GetForeverCharacterNames()
    if not fullName or db.keys.char ~= fullName then return nil end
    return db.sv, fullName, firstName
end

function DB:GetForeverLegacyCharacters(db)
    local candidates = {}
    local sv, fullName, firstName = GetLegacyRecoveryContext(db)
    if sv then
        for key in pairs(FindLegacyCharacterKeys(sv, fullName, firstName)) do
            if RecoverCharacterFields(sv, key, fullName, false, true) then
                candidates[#candidates + 1] = { key = key, profile = self:FindPersistedProfileName(sv, key) }
            end
        end
        table.sort(candidates, function(a, b) return a.key < b.key end)
    end
    return candidates
end

function DB:RecoverForeverLegacyCharacter(db, legacyKey)
    local sv, fullName, firstName = GetLegacyRecoveryContext(db)
    if not sv or not MatchesLegacyCharacterKey(legacyKey, fullName, firstName) then return false end
    return RecoverCharacterFields(sv, legacyKey, fullName, true, true)
end

function DB:MigrateSavedVariables(db, savedVariableName)
    local legacy = self:MigrateSavedVariablesToV2(db, savedVariableName)
    local native, nativeError = self:MigrateNativeInterfaceV1(db, savedVariableName)
    return {
        legacy = legacy,
        nativeInterface = native,
        nativeInterfaceError = nativeError,
    }
end

function DB:NormalizeImportedProfile(data, sourcePrefix)
    if type(data) ~= "table" then
        return nil, {
            error = "invalid_data",
        }
    end

    local isLegacy = sourcePrefix == "!YUI:"
    local profile = data
    if sourcePrefix == "!YUI-v2:" then
        if type(data.profile) ~= "table" then
            return nil, {
                error = "invalid_profile",
            }
        end
        profile = data.profile
    elseif type(data.profile) == "table" and data.schema == SCHEMA_VERSION then
        profile = data.profile
    end

    local stats = {}
    if isLegacy or type(profile.YBox) == "table" then
        self:NormalizeLegacyProfile(profile, stats)
    end
    if YUI.CoreMode == "suite" and YUI.IsMists ~= true then
        self:NormalizeNativeInterfaceProfile(profile)
    end

    return profile, {
        legacy = isLegacy,
        schema = SCHEMA_VERSION,
        stats = stats,
    }
end
