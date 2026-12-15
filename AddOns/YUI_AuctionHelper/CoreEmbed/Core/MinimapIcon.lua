do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.productEnabled then
        return
    end
end
local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI

if not YUI then
    return
end

local MinimapIcon = YUI.MinimapIcon or {}
if MinimapIcon.RegisterLauncher then return end
local reuseRuntime = MinimapIcon.RefreshAll ~= nil
YUI.MinimapIcon = MinimapIcon

MinimapIcon.products = MinimapIcon.products or {}
MinimapIcon.launchers = MinimapIcon.launchers or {}
MinimapIcon.buttons = MinimapIcon.buttons or {}
MinimapIcon.compartmentRegistered = MinimapIcon.compartmentRegistered or {}

local DB_KEY = "YUI_MinimapIcon"
local DEFAULT_ANGLE = 225
local BUTTON_EDGE_OFFSET = 5
local FALLBACK_RADIUS = 80
local BUTTON_SIZE = 32
local DEFAULT_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local Security = YUI.API and YUI.API.Security

local MINIMAP_SHAPES = {
    ROUND = { true, true, true, true },
    SQUARE = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

local Locale = YUI.Locale and YUI.Locale.Get and YUI.Locale:Get("Core") or {}

local function T(key, fallback)
    local value = Locale and Locale[key]
    if value and value ~= "" then
        return value
    end
    return fallback or key
end

local function GetProductId(productOrId)
    if type(productOrId) == "table" then
        return productOrId.id
    end
    return productOrId
end

local function GetProduct(productOrId)
    if type(productOrId) == "table" then
        return productOrId
    end
    return MinimapIcon.products[productOrId] or (YUI.Products and YUI.Products[productOrId])
end

local function ProductHasSettings(product)
    return product
        and product.settings
        and product.settings.enabled == true
end

local function ShouldRegisterProduct(product)
    if not ProductHasSettings(product) or product.settings.minimapIcon ~= true then
        return false
    end

    if product.settings.mode == "suite" or YUI.CoreMode == "suite" then
        return false
    end

    if product.id and YUI.BlockedProducts and YUI.BlockedProducts[product.id] then
        return false
    end

    return true
end

local function GetProductTitle(product)
    if YUI.GetProductShortTitle then
        return YUI:GetProductShortTitle(product)
    end

    return (product and (product.shortTitle or product.title or product.id)) or "YUI"
end

local function GetProductIcon(product, preferSmall)
    if product then
        local logo = preferSmall and product.smallLogo or nil
        if not logo or logo == "" then
            logo = product.logo
        end
        if not logo or logo == "" then
            logo = nil
        end
        if logo then
            if logo:find("^Interface\\") or logo:find("^Interface/") then
                return logo
            end

            if YUI.Assets and YUI.Assets.Product then
                local resolved = YUI.Assets:Product(product.id, logo)
                if resolved and resolved ~= "" then
                    return resolved
                end
            end
        end
    end

    if YUI.Assets and YUI.Assets.Core then
        local resolved = YUI.Assets:Core("Icons\\logo_256.png")
        if resolved and resolved ~= "" then
            return resolved
        end
    end

    return DEFAULT_ICON
end

local function ApplyProductIcon(texture, product)
    if not texture then return end
    texture:SetTexture(GetProductIcon(product, true))
    if product and product.logoCrop == false then
        texture:SetTexCoord(0, 1, 0, 1)
    else
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function GetProfile(productId)
    if not (YUI.DB and YUI.DB.GetProfile) then
        return nil
    end

    return YUI.DB:GetProfile(productId)
end

local function GetDefaultAngle(productId)
    local text = tostring(productId or "")
    local hash = 0
    for i = 1, #text do
        hash = (hash + (string.byte(text, i) or 0) * i) % 72
    end
    return (DEFAULT_ANGLE + hash * 5) % 360
end

local function GetConfig(productId)
    local launcher = MinimapIcon.launchers[productId]
    local profile = GetProfile(launcher and launcher.productId or productId)
    if not profile then
        return nil
    end

    local cfg = profile[DB_KEY]
    if type(cfg) ~= "table" then
        cfg = {}
        profile[DB_KEY] = cfg
    end
    if launcher then
        if type(cfg.launchers) ~= "table" then cfg.launchers = {} end
        if type(cfg.launchers[productId]) ~= "table" then cfg.launchers[productId] = {} end
        cfg = cfg.launchers[productId]
    end

    if cfg.hidden == nil then
        cfg.hidden = false
    end

    if type(cfg.angle) ~= "number" then
        cfg.angle = GetDefaultAngle(productId)
    end

    return cfg
end

local function NormalizeAngle(angle)
    if type(angle) ~= "number" then
        angle = DEFAULT_ANGLE
    end

    angle = angle % 360
    if angle < 0 then
        angle = angle + 360
    end

    return angle
end

local function Atan2(y, x)
    if math.atan2 then
        return math.atan2(y, x)
    end

    if x > 0 then
        return math.atan(y / x)
    elseif x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    elseif x < 0 and y < 0 then
        return math.atan(y / x) - math.pi
    elseif x == 0 and y > 0 then
        return math.pi / 2
    elseif x == 0 and y < 0 then
        return -math.pi / 2
    end

    return 0
end

local function SafeNumber(value)
    if Security and Security.SafeNumber then
        return Security.SafeNumber(value)
    end
    return type(value) == "number" and value or nil
end

local function SafeString(value)
    if Security and Security.SafeString then
        return Security.SafeString(value)
    end
    return type(value) == "string" and value or nil
end

local function GetMinimapHalfExtent(method)
    if not Minimap or type(Minimap[method]) ~= "function" then
        return FALLBACK_RADIUS
    end

    local ok, value = pcall(Minimap[method], Minimap)
    value = ok and SafeNumber(value) or nil
    if not value or value <= 0 then
        return FALLBACK_RADIUS
    end

    return value * 0.5 + BUTTON_EDGE_OFFSET
end

local function GetCurrentMinimapShape()
    local provider = _G.GetMinimapShape
    if type(provider) ~= "function" then
        return "ROUND"
    end

    local ok, shape = pcall(provider)
    shape = ok and SafeString(shape) or nil
    if not shape then
        return "ROUND"
    end

    shape = string.upper(shape)
    if not MINIMAP_SHAPES[shape] then
        return "ROUND"
    end
    return shape
end

local function GetShapeQuadrant(x, y)
    local quadrant = 1
    if x < 0 then quadrant = quadrant + 1 end
    if y > 0 then quadrant = quadrant + 2 end
    return quadrant
end

local function ProjectToRectangleEdge(x, y, halfWidth, halfHeight)
    local absX, absY = math.abs(x), math.abs(y)
    local scaleX = absX > 0 and halfWidth / absX or math.huge
    local scaleY = absY > 0 and halfHeight / absY or math.huge
    local scale = math.min(scaleX, scaleY)
    return x * scale, y * scale
end

local function PositionButton(button, angle)
    if not button or not Minimap then
        return
    end

    local radians = math.rad(NormalizeAngle(angle))
    local x, y = math.cos(radians), math.sin(radians)
    local halfWidth = GetMinimapHalfExtent("GetWidth")
    local halfHeight = GetMinimapHalfExtent("GetHeight")
    local shape = MINIMAP_SHAPES[GetCurrentMinimapShape()]
    if shape[GetShapeQuadrant(x, y)] then
        x, y = x * halfWidth, y * halfHeight
    else
        x, y = ProjectToRectangleEdge(x, y, halfWidth, halfHeight)
    end

    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function SaveDragPosition(button)
    if not (button and button.productId and Minimap and GetCursorPosition) then
        return
    end

    local cfg = GetConfig(button.productId)
    if not cfg then
        return
    end

    local scale = Minimap:GetEffectiveScale() or 1
    local cursorX, cursorY = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    if not (cursorX and cursorY and centerX and centerY) then
        return
    end

    cursorX = cursorX / scale
    cursorY = cursorY / scale

    cfg.angle = NormalizeAngle(math.deg(Atan2(cursorY - centerY, cursorX - centerX)))
    PositionButton(button, cfg.angle)
end

local function OpenProductSettings(product)
    if not product then
        return
    end

    local entry = product.settings and product.settings.entry
    if YUI.Settings and YUI.Settings.OpenProduct then
        YUI.Settings:OpenProduct(product.id, entry)
    elseif YUI.OpenSettings then
        YUI:OpenSettings(entry)
    end
end

local function ShowButtonTooltip(button)
    if not (button and GameTooltip) then
        return
    end

    local launcher = MinimapIcon.launchers[button.productId]
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(launcher and launcher.title or GetProductTitle(GetProduct(button.productId)))
    GameTooltip:AddLine(launcher and launcher.clickHint or T("minimap_icon.tooltip.left_click", "Left-click to open settings."), 1, 1, 1)
    GameTooltip:AddLine(T("minimap_icon.tooltip.drag", "Drag to move this button."), 0.75, 0.75, 0.75)
    GameTooltip:Show()
end

local function HideTooltip()
    if GameTooltip then
        YUI.HideGameTooltip()
    end
end

local function StopDrag(button)
    if not (button and button._yuiMinimapDragging) then return false end
    button._yuiMinimapDragging = nil
    button:SetScript("OnUpdate", nil)
    button._yuiSuppressClick = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.15, function() button._yuiSuppressClick = nil end)
    end
    return true
end

local function HideButton(button)
    if not StopDrag(button) then button:SetScript("OnUpdate", nil) end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(button) then HideTooltip() end
    button:Hide()
end

local function OnButtonClick(button, mouseButton)
    if button._yuiSuppressClick then
        button._yuiSuppressClick = nil
        return
    end

    if mouseButton == "RightButton" then
        MinimapIcon:ResetPosition(button.productId)
        return
    end

    local launcher = MinimapIcon.launchers[button.productId]
    if launcher then
        if mouseButton == "LeftButton" and launcher.isEnabled() then launcher.onClick() end
    else
        OpenProductSettings(GetProduct(button.productId))
    end
end

local function OnDragUpdate(button)
    SaveDragPosition(button)
end

local function CreateButton(product)
    if not (product and product.id and Minimap and CreateFrame) then
        return nil
    end

    local name = "YUI_MinimapIcon_" .. tostring(product.id):gsub("[^%w_]", "_")
    local button = CreateFrame("Button", name, Minimap)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetMovable(false)
    button:EnableMouse(true)
    button:RegisterForClicks("AnyUp")
    button:RegisterForDrag("LeftButton")
    button.productId = product.id

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    ApplyProductIcon(icon, product)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    button.border = border

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(button)

    button:SetScript("OnClick", OnButtonClick)
    button:SetScript("OnEnter", ShowButtonTooltip)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnDragStart", function(self)
        self._yuiMinimapDragging = true
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        if StopDrag(self) then SaveDragPosition(self) end
    end)

    MinimapIcon.buttons[product.id] = button
    return button
end

function MinimapIcon:GetProduct(productId)
    return GetProduct(productId)
end

function MinimapIcon:GetConfig(productId)
    productId = GetProductId(productId)
    if not productId then
        return nil
    end

    return GetConfig(productId)
end

function MinimapIcon:IsShown(productId)
    productId = GetProductId(productId)
    local cfg = productId and GetConfig(productId)
    if not cfg then
        return false
    end

    return cfg.hidden ~= true
end

function MinimapIcon:SetShown(productId, shown)
    productId = GetProductId(productId)
    if not productId then
        return
    end

    local cfg = GetConfig(productId)
    if not cfg then
        return
    end

    cfg.hidden = not shown
    self:Refresh(productId)
end

function MinimapIcon:ResetPosition(productId)
    productId = GetProductId(productId)
    if not productId then
        return
    end

    local cfg = GetConfig(productId)
    if not cfg then
        return
    end

    cfg.angle = GetDefaultAngle(productId)
    self:Refresh(productId)
end

function MinimapIcon:Refresh(productId)
    productId = GetProductId(productId)
    local launcher = productId and self.launchers[productId]
    local product = launcher or (productId and GetProduct(productId))
    local button = productId and self.buttons[productId]
    local enabled = launcher and launcher.isEnabled() or (not launcher and ShouldRegisterProduct(product))
    if not enabled then
        if button then HideButton(button) end
        return
    end

    local cfg = GetConfig(productId)
    if not cfg then
        return
    end

    button = button or CreateButton(product)
    if not button then
        return
    end

    button.productId = productId
    if button.icon then
        ApplyProductIcon(button.icon, product)
    end

    PositionButton(button, cfg.angle)
    if cfg.hidden then
        HideButton(button)
    else
        button:Show()
    end
end

local function OnLauncherProfileChanged(_, _, database)
    local db = YUI.DB
    local products = db and db.databaseProducts and db.databaseProducts[database]
    if not products then return end

    for id, launcher in pairs(MinimapIcon.launchers) do
        if products[launcher.productId] then
            StopDrag(MinimapIcon.buttons[id])
            if type(launcher.onProfileChanged) == "function" then launcher.onProfileChanged() end
            MinimapIcon:Refresh(id)
        end
    end
end

local function EnsureLauncherProfileHook()
    if MinimapIcon.launcherProfileHookInstalled or type(YUI.OnProfileChanged) ~= "function" then return end
    if Security and Security.SafeHook then
        MinimapIcon.launcherProfileHookInstalled = Security.SafeHook(
            "MinimapIcon:OnProfileChanged", YUI, "OnProfileChanged", OnLauncherProfileChanged)
    elseif type(_G.hooksecurefunc) == "function" then
        MinimapIcon.launcherProfileHookInstalled = pcall(_G.hooksecurefunc, YUI, "OnProfileChanged", OnLauncherProfileChanged)
    end
end

function MinimapIcon:RegisterLauncher(launcher)
    if not (type(launcher) == "table" and launcher.id and launcher.productId and type(launcher.isEnabled) == "function"
        and type(launcher.onClick) == "function") then return false end
    if self.launchers[launcher.id] then return false end
    self.launchers[launcher.id] = launcher
    EnsureLauncherProfileHook()
    self:Refresh(launcher.id)
    return true
end

function MinimapIcon:RefreshAll()
    for productId in pairs(self.products) do self:Refresh(productId) end
    for id in pairs(self.launchers) do self:Refresh(id) end
end

local function OnMinimapGeometryChanged()
    MinimapIcon:RefreshAll()
end

local function EnsureMinimapGeometryHooks()
    if not Minimap then return end

    if not MinimapIcon.sizeHookInstalled and type(Minimap.HookScript) == "function" then
        local ok = pcall(Minimap.HookScript, Minimap, "OnSizeChanged", OnMinimapGeometryChanged)
        if ok then
            MinimapIcon.sizeHookInstalled = true
        end
    end

    if not MinimapIcon.maskHookInstalled and type(Minimap.SetMaskTexture) == "function" then
        local ok = false
        if Security and Security.SafeHook then
            ok = Security.SafeHook(
                "MinimapIcon:SetMaskTexture",
                Minimap,
                "SetMaskTexture",
                OnMinimapGeometryChanged
            )
        elseif type(_G.hooksecurefunc) == "function" then
            ok = pcall(_G.hooksecurefunc, Minimap, "SetMaskTexture", OnMinimapGeometryChanged)
        end
        if ok then
            MinimapIcon.maskHookInstalled = true
        end
    end
end

function MinimapIcon:RegisterProduct(product)
    if not (product and product.id) then
        return false
    end

    if not ShouldRegisterProduct(product) then
        return false
    end

    local productId = product.id
    local existing = self.products[productId]
    local button = self.buttons[productId]
    local needsRefresh = existing ~= product or not button

    self.products[product.id] = product
    if needsRefresh then
        self:Refresh(productId)
    end

    if self.enteredWorld then
        self:RegisterAddonCompartment(product)
    end

    return true
end

function MinimapIcon:RegisterAddonCompartment(product)
    if not (YUI.IsRetail and product and product.id) then
        return false
    end

    if self.compartmentRegistered[product.id] then
        return true
    end

    local frame = _G.AddonCompartmentFrame
    if not (frame and frame.RegisterAddon) then
        return false
    end

    local data = {
        text = GetProductTitle(product),
        icon = GetProductIcon(product, true),
        func = function()
            OpenProductSettings(product)
        end,
        funcOnEnter = function(menuButton)
            if not (menuButton and GameTooltip) then
                return
            end
            GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(GetProductTitle(product))
            GameTooltip:AddLine(T("minimap_icon.tooltip.left_click", "Left-click to open settings."), 1, 1, 1)
            GameTooltip:Show()
        end,
        funcOnLeave = HideTooltip,
    }

    frame:RegisterAddon(data)
    self.compartmentRegistered[product.id] = true
    return true
end

function MinimapIcon:RegisterAddonCompartments()
    for _, product in pairs(self.products) do
        self:RegisterAddonCompartment(product)
    end
end

function MinimapIcon:RegisterExistingProducts()
    if not YUI.Products then
        return
    end

    for _, product in pairs(YUI.Products) do
        self:RegisterProduct(product)
    end
end

local function OnPlayerEnteringWorld()
    MinimapIcon.enteredWorld = true
    EnsureMinimapGeometryHooks()
    MinimapIcon:RegisterExistingProducts()
    MinimapIcon:RefreshAll()
    MinimapIcon:RegisterAddonCompartments()
end

local function OnReadyRefresh()
    EnsureMinimapGeometryHooks()
    MinimapIcon:RegisterExistingProducts()
    MinimapIcon:RefreshAll()
    if MinimapIcon.enteredWorld then
        MinimapIcon:RegisterAddonCompartments()
    end
end

-- Embedded products can add launcher support to the minimap runtime that loaded first.
if not reuseRuntime then
    EnsureMinimapGeometryHooks()
    MinimapIcon:RegisterExistingProducts()

    if YUI.Event and YUI.Event.On then
        YUI.Event:On("YUI_DB_READY", OnReadyRefresh, MinimapIcon)
        YUI.Event:On("YUI_WORLD_READY", OnPlayerEnteringWorld, MinimapIcon)
    elseif YUI.Event and YUI.Event.Once then
        YUI.Event:Once("PLAYER_ENTERING_WORLD", OnPlayerEnteringWorld, MinimapIcon)
    elseif CreateFrame then
        local eventFrame = CreateFrame("Frame")
        eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        eventFrame:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
            OnPlayerEnteringWorld()
        end)
    end
end
