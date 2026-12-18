------------------------------------------------------------
-- 「圖示樣式」分頁：光環圖示的 1px 邊框
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local tab, scroll, refreshers

local function RefreshAll()
    if not refreshers then return end
    for _, fn in ipairs(refreshers) do fn() end
end

-- 厚度即時套用；開關只在啟動時讀一次（hook 是單向的），要重載才生效
local function Apply()
    ns.Skin.Apply()
end

local VIS_FAIL = {
    combat  = L["Can't change settings during combat"],
    editing = L["Close Edit Mode first, then try again."],
    preset  = L["Blizzard's preset layouts can't be changed. Save a copy of the layout in Edit Mode first."],
    missing = L["This game version has no visibility setting for that frame."],
}

local function BuildControls()
    return {
        { type = "header", label = L["Icon skin"] },
        { type = "toggle", key = "enabled", label = L["Frame the aura icons"] },
        { type = "text",   label = L["Draws a thin border around the buff and debuff icons, matching the rest of the MiliUI package. Weapon enchants get a purple border. Debuffs with a dispel type get a border in that type's colour, replacing Blizzard's own border art."] },
        { type = "slider", key = "inset", label = L["Border thickness"],
          min = 1, max = 4, step = 1 },
        { type = "toggle", key = "dispelIcon", label = L["Show the dispel type icon"] },
        { type = "text",   label = L["A small icon on the corner of a debuff shows whether it is magic, a curse, a disease, a poison or a bleed."] },
        { type = "slider", key = "dispelIconSize", label = L["Dispel icon size"],
          min = ns.DB.LIMITS.dispelIconSize[1], max = ns.DB.LIMITS.dispelIconSize[2], step = 1 },
        { type = "text",   label = L["To change the spacing between icons, use the icon padding setting on the buff and debuff frames in Edit Mode."] },

        -- 這兩顆不存我們的 DB：讀寫都是暴雪編輯模式那一筆「顯示」設定（Modules/Visibility.lua）
        { type = "header", label = L["Hide frames"] },
        { type = "toggle", key = "buffs",   vis = true, label = L["Hide buffs"] },
        { type = "toggle", key = "debuffs", vis = true, label = L["Hide debuffs"] },
        { type = "text",   label = L["These two switches change Blizzard's own Edit Mode visibility setting for each frame, so the game itself hides it. Unchecking sets the frame back to always shown."] },
    }
end

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["Icon skin"])
    local ctx = ns.Controls.MakeCtx(function() return ns.db.skin end, Apply)
    local get, set = ctx.get, ctx.set
    ctx.get = function(spec)
        if spec.vis then return ns.Visibility.IsHidden(spec.key) end
        return get(spec)
    end
    ctx.set = function(spec, v)
        if spec.vis then
            local ok, why = ns.Visibility.SetHidden(spec.key, v)
            if not ok then
                ns.Print(VIS_FAIL[why] or VIS_FAIL.missing)
            else
                -- 暴雪重讀版面要一點時間；過一下還沒照做就問要不要重載
                local which = spec.key
                C_Timer.After(0.5, function()
                    if not InCombatLockdown() and not ns.Visibility.Applied(which) then
                        ns.Options.AskReload()
                    end
                    RefreshAll()
                end)
            end
            -- 改不了的時候把勾選彈回實際的值（這一幀控件自己還在處理點擊）
            C_Timer.After(0, RefreshAll)
            return
        end
        set(spec, v)
        -- 邊框開關只在啟動時掛勾一次：跟這一場實際跑的不一樣才問，改回原樣不問
        if spec.key == "enabled" and (v and true or false) ~= ns.Skin.running then
            ns.Options.AskReload()
        end
    end
    local _
    _, refreshers = ns.Options.BuildScrollBody(scroll, BuildControls(), ctx)
end

ns.RegisterCallback("ShowOptionsTab", "skinTab", function(id)
    if id ~= "skin" then
        if tab then tab:Hide() end
        return
    end
    Init()
    RefreshAll()
    tab:Show()
end)

ns.RegisterCallback("SettingsChanged", "skinTab", function()
    if tab and tab:IsShown() then RefreshAll() end
end)
