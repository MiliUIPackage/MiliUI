---@class Cell
local Cell = select(2, ...)
_G.Cell = Cell

---@class Cell
---@field defaults table
---@field frames table
---@field vars table
---@field snippetVars table
---@field funcs CellFuncs
---@field iFuncs CellIndicatorFuncs
---@field bFuncs CellUnitButtonFuncs
---@field uFuncs CellUtilityFuncs
---@field animations CellAnimations

Cell.defaults = {}
Cell.frames = {}
Cell.vars = {}
Cell.snippetVars = {}
Cell.funcs = {}
Cell.iFuncs = {}
Cell.bFuncs = {}
Cell.uFuncs = {}
Cell.animations = {}

---@class CellFuncs
local F = Cell.funcs
local I = Cell.iFuncs
---@type PixelPerfectFuncs
local P = Cell.pixelPerfectFuncs
local L = Cell.L

-- sharing version check
Cell.MIN_VERSION = 275
Cell.MIN_CLICKCASTINGS_VERSION = 275
Cell.MIN_LAYOUTS_VERSION = 275
Cell.MIN_INDICATORS_VERSION = 275
Cell.MIN_DEBUFFS_VERSION = 275
Cell.MIN_QUICKASSIST_VERSION = 275

-- Patch 12.0.0+ Secret Value Testing CVars (use in-game to force restrictions):
-- /run SetCVar("secretCombatRestrictionsForced", 1)
-- /run SetCVar("secretEncounterRestrictionsForced", 1)
-- /run SetCVar("secretChallengeModeRestrictionsForced", 1)
-- /run SetCVar("secretPvPMatchRestrictionsForced", 1)
-- Reset: /run SetCVar("secretCombatRestrictionsForced", 0)

-- fix from MiliUI: 原本看的是全域 debugMode，整個套組沒有人設它，所有 F.Debug 都是死的。
-- 改接除錯主控台（Modules/General/DebugConsole.lua）的「其他」分類。
-- 有明確歸屬的呼叫點直接寫 F.Log("<分類>", ...)；table 參數只記 "<table>"，不再 dump；
-- 不再執行 function 參數。
-- F.Log 先放一支空的佔位，主控台那支檔案載入後會蓋掉；萬一它沒載入，呼叫點也不會因此報錯。
function F.Log() end

function F.Debug(...)
    F.Log("misc", ...)
end

function F.Print(msg)
    print("|cFFFF3030[Cell]|r " .. msg)
end

--------------------------------------------------
-- CellParent
--------------------------------------------------
local CellParent = CreateFrame("Frame", "CellParent", UIParent)
CellParent:SetAllPoints(UIParent)
CellParent:SetFrameLevel(0)

-------------------------------------------------
-- layout
-------------------------------------------------
local delayedLayoutGroupType
local delayedFrame = CreateFrame("Frame")
delayedFrame:SetScript("OnEvent", function()
    delayedFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    F.UpdateLayout(delayedLayoutGroupType)
end)

function F.UpdateLayout(layoutGroupType)
    if InCombatLockdown() then
        F.Log("layout", "|cFF7CFC00F.UpdateLayout(\""..layoutGroupType.."\") DELAYED")
        delayedLayoutGroupType = layoutGroupType
        delayedFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        F.Log("layout", "|cFF7CFC00F.UpdateLayout(\""..layoutGroupType.."\")")

        if CellDB["layoutAutoSwitch"][Cell.vars.playerClass][Cell.vars.playerSpecID] then
            Cell.vars.layoutAutoSwitchBy = "spec"
            Cell.vars.layoutAutoSwitch = CellDB["layoutAutoSwitch"][Cell.vars.playerClass][Cell.vars.playerSpecID]
        else
            Cell.vars.layoutAutoSwitchBy = "role"
            Cell.vars.layoutAutoSwitch = CellDB["layoutAutoSwitch"]["role"][Cell.vars.playerSpecRole]
        end

        local layout = Cell.vars.layoutAutoSwitch[layoutGroupType]
        Cell.vars.layoutGroupType = layoutGroupType

        if layout == "hide" then
            Cell.vars.isHidden = true
            Cell.vars.currentLayout = "default"
            Cell.vars.currentLayoutTable = CellDB["layouts"]["default"]
        else
            Cell.vars.isHidden = false
            Cell.vars.currentLayout = layout
            Cell.vars.currentLayoutTable = CellDB["layouts"][layout]
        end

        F.IterateAllUnitButtons(function(b)
            b._indicatorsReady = nil
        end, true)

        Cell.Fire("UpdateLayout", layout)
        Cell.Fire("UpdateIndicators")
    end
end

local bgMaxPlayers = {
    [2197] = 40, -- 科尔拉克的复仇
}

-- layout auto switch
local instanceType
local function PreUpdateLayout()
    if not (Cell.vars.playerSpecID and Cell.vars.playerSpecRole) then return end

    if instanceType == "pvp" then
        local name, _, _, _, _, _, _, id = GetInstanceInfo()
        if bgMaxPlayers[id] then
            if bgMaxPlayers[id] <= 15 then
                Cell.vars.inBattleground = 15
                F.UpdateLayout("battleground15")
            else
                Cell.vars.inBattleground = 40
                F.UpdateLayout("battleground40")
            end
        else
            Cell.vars.inBattleground = 15
            F.UpdateLayout("battleground15")
        end
    elseif instanceType == "arena" then
        Cell.vars.inBattleground = 5 -- treat as bg 5
        F.UpdateLayout("arena")
    else
        Cell.vars.inBattleground = false
        if Cell.vars.groupType == "solo" then
            F.UpdateLayout("solo")
        elseif Cell.vars.groupType == "party" then
            F.UpdateLayout("party")
        else -- raid
            if Cell.vars.inMythic then
                F.UpdateLayout("raid_mythic")
            elseif Cell.vars.inInstance then
                F.UpdateLayout("raid_instance")
            else
                F.UpdateLayout("raid_outdoor")
            end
        end
    end
end
Cell.RegisterCallback("GroupTypeChanged", "Core_GroupTypeChanged", PreUpdateLayout)
Cell.RegisterCallback("SpecChanged", "Core_SpecChanged", PreUpdateLayout)
Cell.RegisterCallback("LayoutAutoSwitchChanged", "Core_LayoutAutoSwitchChanged", PreUpdateLayout)

-------------------------------------------------
-- events
-------------------------------------------------
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("VARIABLES_LOADED")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
-- eventFrame:RegisterEvent("LOADING_SCREEN_DISABLED")

-- function eventFrame:LOADING_SCREEN_DISABLED()
--     if not InCombatLockdown() and not UnitAffectingCombat("player") then
--         F.Debug("|cffbbbbbbLOADING_SCREEN_DISABLED: |cffff7777collectgarbage")
--         collectgarbage("collect")
--     end
-- end

function eventFrame:VARIABLES_LOADED()
    SetCVar("predictedHealth", 1)
end

local IsInRaid = IsInRaid
local IsInGroup = IsInGroup
local GetNumGroupMembers = GetNumGroupMembers
local GetRaidRosterInfo = GetRaidRosterInfo
local UnitGUID = UnitGUID
-- local IsInBattleGround = C_PvP.IsBattleground -- NOTE: can't get valid value immediately after PLAYER_ENTERING_WORLD
local GetAddOnMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata

-- local cellLoaded, omnicdLoaded
function eventFrame:ADDON_LOADED(arg1)
    if arg1 == "Cell" then
        -- cellLoaded = true
        eventFrame:UnregisterEvent("ADDON_LOADED")

        if type(CellDB) ~= "table" then CellDB = {} end
        if type(CellDBBackup) ~= "table" then CellDBBackup = {} end

        if type(CellDB["optionsFramePosition"]) ~= "table" then CellDB["optionsFramePosition"] = {} end

        if type(CellDB["indicatorPreview"]) ~= "table" then
            CellDB["indicatorPreview"] = {
                ["scale"] = 2,
                ["showAll"] = false,
            }
        end

        if type(CellDB["customTextures"]) ~= "table" then CellDB["customTextures"] = {} end

        if type(CellDB["snippets"]) ~= "table" then CellDB["snippets"] = {} end
        if not CellDB["snippets"][0] then CellDB["snippets"][0] = F.GetDefaultSnippet() end

        Cell.vars.playerClass, Cell.vars.playerClassID = UnitClassBase("player")

        -- general --------------------------------------------------------------------------------
        if type(CellDB["general"]) ~= "table" then
            CellDB["general"] = {
                ["enableTooltips"] = false,
                ["hideTooltipsInCombat"] = true,
                ["tooltipsPosition"] = {"BOTTOMLEFT", "Default", "TOPLEFT", 0, 15},
                ["hideBlizzardParty"] = true,
                ["hideBlizzardRaid"] = true,
                ["hideBlizzardRaidManager"] = true,
                ["locked"] = false,
                ["fadeOut"] = false,
                ["menuPosition"] = "top_bottom",
                ["alwaysUpdateAuras"] = false,
                ["framePriority"] = {
                    {"Main", true},
                    {"Spotlight", false},
                    {"Quick Assist", false},
                },
                ["useCleuHealthUpdater"] = false,
                ["translit"] = false,
                -- fix from MiliUI: 永恆的名字顯示姓氏（正式服沒有姓氏，這個鍵沒有作用）。
                -- 讀的地方一律 `~= false`，舊存檔沒有這個鍵也算開
                ["showSurname"] = true,
            }
        end
        Cell.vars.alwaysUpdateAuras = CellDB["general"]["alwaysUpdateAuras"]

        -- nicknames ------------------------------------------------------------------------------
        if type(CellDB["nicknames"]) ~= "table" then
            CellDB["nicknames"] = {
                ["mine"] = "",
                ["sync"] = false,
                ["custom"] = false,
                ["list"] = {},
                ["blacklist"] = {},
            }
        end

        -- tools ----------------------------------------------------------------------------------
        if type(CellDB["tools"]) ~= "table" then
            CellDB["tools"] = {
                ["battleResTimer"] = {true, false, {}},
                ["buffTracker"] = {false, "left-to-right", 32, {}, {}},
                ["deathReport"] = {false, 10},
                ["readyAndPull"] = {false, "text_button", {"default", 7}, {}},
                ["marks"] = {false, false, "both_h", {}},
                ["fadeOut"] = false,
            }
        end

        -- fix from MiliUI: click-casting hints is newer than the block above, so it has
        -- to be topped up separately or existing databases never get it. Per KEY, not per
        -- table: options added after the tool shipped would otherwise never reach anyone
        -- who already has the table.
        -- The VALUES live with the tool (Utilities/ClickCastingHints.lua) so that this and
        -- its "restore defaults" button cannot disagree about what default means.
        do
            if type(CellDB["tools"]["clickCastingHints"]) ~= "table" then
                CellDB["tools"]["clickCastingHints"] = {}
            end
            local t = CellDB["tools"]["clickCastingHints"]
            local d = Cell.defaults.clickCastingHints

            -- fix from MiliUI: one-off migration off the old drag-and-magnet model. That one
            -- stored `anchor` (an {x, y} offset from CellAnchorFrame, or false for "dragged
            -- away"), `myAnchor` (which corner of the bar the offset described) and ONE
            -- `orientation`. The new one stores a side + direction + gap PER GROUP TYPE and
            -- computes the position from where the unit buttons actually are.
            --
            -- ⚠ The gate is "no `attach` key in a table that already has something in it".
            -- A brand-new database is an empty table and gets the defaults from the loops
            -- below, so it must not take this branch. Deliberately NOT a dbRevision bump:
            -- this is one tool's own key, and Cell's revision carries migrations that have
            -- nothing to do with it.
            if t["attach"] == nil and next(t) ~= nil then
                local a = t["anchor"]
                local hasOffset = type(a) == "table" and type(a[1]) == "number" and type(a[2]) == "number"
                local oldOrientation = type(t["orientation"]) == "string" and t["orientation"] or nil

                -- Still on the shipped placement: there is nothing of the player's to carry
                -- over, so take the new defaults. Both historical offsets count -- {-13, -17}
                -- was the default with myAnchor TOPRIGHT, {-139, -17} the older one that
                -- described the TOPLEFT corner.
                local untouched = t["snap"] == true and hasOffset
                    and (oldOrientation == nil or oldOrientation == "right-to-left")
                    and a[2] == -17 and (a[1] == -13 or a[1] == -139)

                if not untouched then
                    -- They arranged this themselves. Keep the direction they picked in BOTH
                    -- contexts -- there was only one setting, so there is no way to tell
                    -- which group type they had in mind -- and let the new side and gap
                    -- defaults fill in underneath (the per-key top-up below does that).
                    if oldOrientation then
                        t["attach"] = {
                            ["party"] = {["orientation"] = oldOrientation},
                            ["raid"] = {["orientation"] = oldOrientation},
                        }
                    end

                    if t["snap"] ~= true or a == false then
                        -- already free-standing (snap off, or anchor == false, which is what
                        -- the old model wrote when the bar was dragged away): `position` is
                        -- still a valid screen position, so leave it exactly as it is
                        t["snap"] = false
                    elseif hasOffset then
                        -- Snapped to an offset of their own. It CANNOT be turned into a
                        -- screen position here: the offset is relative to CellAnchorFrame
                        -- and nothing has a resolvable rect at ADDON_LOADED. So hand the old
                        -- numbers to the tool, which replays the SetPoint once it does have
                        -- one, saves the result as an ordinary free position and drops this
                        -- key (ClickCastingHints.lua's ConsumeLegacyAnchor). The bar stays
                        -- put; it just stops following Cell until they tick the box again.
                        t["legacyAnchor"] = {a[1], a[2], type(t["myAnchor"]) == "string" and t["myAnchor"] or "TOPLEFT"}
                        t["snap"] = false
                    end
                    -- anything left (snap on, anchor unreadable) is not a state the old model
                    -- could write. There is no position of theirs to preserve, so leave the
                    -- attachment on and let the new defaults place the bar.
                end

                t["anchor"] = nil
                t["myAnchor"] = nil
                t["orientation"] = nil
            end

            for key, value in pairs(d) do
                if type(value) ~= "table" and type(t[key]) ~= type(value) then
                    t[key] = value
                end
            end

            if type(t["position"]) ~= "table" then t["position"] = {} end

            -- attach is nested two deep: top up PER CONTEXT and then per key, so a context
            -- or an option added after the tool shipped still reaches a database that
            -- already has the other one -- and so the migration above can write just the
            -- direction and let the rest arrive here.
            if type(t["attach"]) ~= "table" then t["attach"] = {} end
            for context, values in pairs(d["attach"]) do
                if type(t["attach"][context]) ~= "table" then t["attach"][context] = {} end
                for key, value in pairs(values) do
                    if type(t["attach"][context][key]) ~= type(value) then
                        t["attach"][context][key] = value
                    end
                end
            end

            if type(t["keyLabels"]) ~= "table" then t["keyLabels"] = {} end
            for key, value in pairs(d["keyLabels"]) do
                if type(t["keyLabels"][key]) ~= "string" then t["keyLabels"][key] = value end
            end
        end

        -- fix from MiliUI: party targets, topped up per key for the same reason as above.
        -- The VALUES live with the tool (Utilities/PartyTargets.lua).
        do
            if type(CellDB["tools"]["partyTargets"]) ~= "table" then
                CellDB["tools"]["partyTargets"] = {}
            end
            local t = CellDB["tools"]["partyTargets"]
            local d = Cell.defaults.partyTargets
            F.MigratePartyTargets(t) -- before the top-up: it tells an old database by what is missing
            for key, value in pairs(d) do
                if type(value) ~= "table" and type(t[key]) ~= type(value) then t[key] = value end
            end

            -- colours are a nested table: top up PER COLOUR, so a palette added after the
            -- tool shipped still reaches a database that already has the others
            if type(t["colors"]) ~= "table" then t["colors"] = {} end
            for key, value in pairs(d["colors"]) do
                if type(t["colors"][key]) ~= "table" then t["colors"][key] = F.Copy(value) end
            end
        end

        -- spellRequest ---------------------------------------------------------------------------
        if type(CellDB["spellRequest"]) ~= "table" then
            local POWER_INFUSION, POWER_INFUSION_ICON = F.GetSpellInfo(10060)
            local INNERVATE, INNERVATE_ICON = F.GetSpellInfo(29166)

            CellDB["spellRequest"] = {
                ["enabled"] = false,
                ["checkIfExists"] = true,
                ["knownSpellsOnly"] = true,
                ["freeCooldownOnly"] = true,
                ["replyCooldown"] = true,
                ["responseType"] = "me",
                ["timeout"] = 10,
                -- ["replyAfterCast"] = nil,
                ["sharedIconOptions"] = {
                    "beat", -- [1] animation
                    27, -- [2] size
                    "BOTTOMRIGHT", -- [3] anchor
                    "BOTTOMRIGHT", -- [4] anchorTo
                    0, -- [5] x
                    0, -- [6] y
                },
                ["spells"] = {
                    {
                        ["spellId"] = 10060,
                        ["buffId"] = 10060,
                        ["keywords"] = POWER_INFUSION,
                        ["icon"] = POWER_INFUSION_ICON,
                        ["type"] = "icon",
                        ["iconColor"] = {1, 1, 0, 1},
                        ["glowOptions"] = {
                            "pixel", -- [1] glow type
                            {
                                {1,1,0,1}, -- [1] color
                                0, -- [2] x
                                0, -- [3] y
                                9, -- [4] N
                                0.25, -- [5] frequency
                                8, -- [6] length
                                2 -- [7] thickness
                            } -- [2] glowOptions
                        },
                        ["isBuiltIn"] = true
                    },
                    {
                        ["spellId"] = 29166,
                        ["buffId"] = 29166,
                        ["keywords"] = INNERVATE,
                        ["icon"] = INNERVATE_ICON,
                        ["type"] = "icon",
                        ["iconColor"] = {0, 1, 1, 1},
                        ["glowOptions"] = {
                            "pixel", -- [1] glow type
                            {
                                {0, 1, 1, 1}, -- [1] color
                                0, -- [2] x
                                0, -- [3] y
                                9, -- [4] N
                                0.25, -- [5] frequency
                                8, -- [6] length
                                2 -- [7] thickness
                            } -- [2] glowOptions
                        },
                        ["isBuiltIn"] = true
                    },
                },
            }
        end

        -- dispelRequest --------------------------------------------------------------------------
        if type(CellDB["dispelRequest"]) ~= "table" then
            CellDB["dispelRequest"] = {
                ["enabled"] = false,
                ["dispellableByMe"] = true,
                ["responseType"] = "all",
                ["timeout"] = 10,
                ["debuffs"] = {},
                ["type"] = "text",
                ["textOptions"] = {
                    "A",
                    {1, 1, 1, 1}, -- [1] color
                    32, -- [2] size
                    "TOPLEFT", -- [3] anchor
                    "TOPLEFT", -- [4] anchorTo
                    -1, -- [5] x
                    5, -- [6] y
                },
                ["glowOptions"] = {
                    "shine", -- [1] glow type
                    {
                        {1, 0, 0.4, 1}, -- [1] color
                        0, -- [2] x
                        0, -- [3] y
                        9, -- [4] N
                        0.5, -- [5] frequency
                        2, -- [6] scale
                    } -- [2] glowOptions
                }
            }
        end

        -- quickAssist ----------------------------------------------------------------------------
        if type(CellDB["quickAssist"]) ~= "table" then CellDB["quickAssist"] = {} end

        -- quickCast ------------------------------------------------------------------------------
        if type(CellDB["quickCast"]) ~= "table" then CellDB["quickCast"] = {} end
        -- remove unused quick cast table
        for c, ct in pairs(CellDB["quickCast"]) do
            for s, st in pairs(ct) do
                if not st["enabled"] and st["outerBuff"] == 0 and st["innerBuff"] == 0 then
                    ct[s] = nil
                end
            end
            if F.Getn(ct) == 0 then
                CellDB["quickCast"][c] = nil
            end
        end

        -- appearance -----------------------------------------------------------------------------
        if type(CellDB["appearance"]) ~= "table" then
            CellDB["appearance"] = F.Copy(Cell.defaults.appearance)
        end
        -- fix from MiliUI: appearance keys added after a save was made. Keyed on the key being
        -- absent, not on Cell's revision, so it needs no version bump and an import of an
        -- older profile is topped up the same way on its reload.
        if type(CellDB["appearance"]["maxHealthLoss"]) ~= "table" then
            CellDB["appearance"]["maxHealthLoss"] = F.Copy(Cell.defaults.appearance["maxHealthLoss"])
        end

        -- color ---------------------------------------------------------------------------------
        if CellDB["appearance"]["accentColor"] then -- version < r103
            if CellDB["appearance"]["accentColor"][1] == "custom" then
                Cell.OverrideAccentColor(CellDB["appearance"]["accentColor"][2])
            end
        end

        -- click-casting --------------------------------------------------------------------------
        if type(CellDB["clickCastings"]) ~= "table" then CellDB["clickCastings"] = {} end

        if type(CellDB["clickCastings"][Cell.vars.playerClass]) ~= "table" then
            CellDB["clickCastings"][Cell.vars.playerClass] = {
                -- fix from MiliUI: default to a profile per spec, not a shared one
                ["useCommon"] = false,
                ["smartResurrection"] = "disabled",
                ["alwaysTargeting"] = {
                    ["common"] = "disabled",
                },
                ["common"] = {
                    {"type1", "target"},
                    {"type2", "togglemenu"},
                },
            }

            -- add resurrections for "common"
            for _, t in pairs(F.GetResurrectionClickCastings(Cell.vars.playerClass)) do
                tinsert(CellDB["clickCastings"][Cell.vars.playerClass]["common"], t)
            end

            -- https://wow.gamepedia.com/SpecializationID
            local specs = {}
            if Cell.isForever then
                -- fix from MiliUI: 永恆（WoW Forever）沒有專精，GetNumSpecializationsForClassID 這個全域也
                -- 不存在（Blizzard_DeprecatedSpecialization 不載入）；唯一的「專精」key 是負的 classID，
                -- 見 UpdateSpecVars
                tinsert(specs, -Cell.vars.playerClassID)
            else
                local specID
                --! GetNumSpecializations / GetSpecializationInfo returns NOTHING at this time
                for i = 1, GetNumSpecializationsForClassID(Cell.vars.playerClassID) do
                    specID = GetSpecializationInfoForClassID(Cell.vars.playerClassID, i)
                    tinsert(specs, specID)
                end
                specID = GetSpecializationInfoForClassID(Cell.vars.playerClassID, 5)
                tinsert(specs, specID) -- "Initial" (no spec)
            end

            for _, specID in pairs(specs) do
                CellDB["clickCastings"][Cell.vars.playerClass]["alwaysTargeting"][specID] = "disabled"
                CellDB["clickCastings"][Cell.vars.playerClass][specID] = {
                    {"type1", "target"},
                    {"type2", "togglemenu"},
                }
                -- add resurrections for each spec
                for _, t in pairs(F.GetResurrectionClickCastings(Cell.vars.playerClass)) do
                    tinsert(CellDB["clickCastings"][Cell.vars.playerClass][specID], t)
                end
            end
        end
        -- fix from MiliUI: 永恆（WoW Forever）的「專精」key 是負的 classID（見 UpdateSpecVars）。在正式服
        -- 建立、被玩家複製到永恆 WTF 的 CellDB 沒有這個 key，「每個專精獨立設定檔」一開就會對 nil 迭代；
        -- 這裡補成跟首次啟動一樣的預設（選目標／開選單＋復活術）。
        if Cell.isForever then
            local cc = CellDB["clickCastings"][Cell.vars.playerClass]
            local key = -Cell.vars.playerClassID
            if type(cc[key]) ~= "table" then
                cc[key] = {
                    {"type1", "target"},
                    {"type2", "togglemenu"},
                }
                for _, t in pairs(F.GetResurrectionClickCastings(Cell.vars.playerClass)) do
                    tinsert(cc[key], t)
                end
            end
            if type(cc["alwaysTargeting"]) == "table" and cc["alwaysTargeting"][key] == nil then
                cc["alwaysTargeting"][key] = "disabled"
            end
        end
        Cell.vars.clickCastings = CellDB["clickCastings"][Cell.vars.playerClass]

        -- layouts --------------------------------------------------------------------------------
        if type(CellDB["layouts"]) ~= "table" then
            CellDB["layouts"] = {
                ["default"] = F.Copy(Cell.defaults.layout)
            }
        end

        -- layoutAutoSwitch -----------------------------------------------------------------------
        if type(CellDB["layoutAutoSwitch"]) ~= "table" then
            CellDB["layoutAutoSwitch"] = {
                ["role"] = {
                    ["TANK"] = F.Copy(Cell.defaults.layoutAutoSwitch),
                    ["HEALER"] = F.Copy(Cell.defaults.layoutAutoSwitch),
                    ["DAMAGER"] = F.Copy(Cell.defaults.layoutAutoSwitch),
                }
            }
        end

        if type(CellDB["layoutAutoSwitch"][Cell.vars.playerClass]) ~= "table" then
            CellDB["layoutAutoSwitch"][Cell.vars.playerClass] = {}
        end

        -- dispelBlacklist ------------------------------------------------------------------------
        if type(CellDB["dispelBlacklist"]) ~= "table" then
            CellDB["dispelBlacklist"] = I.GetDefaultDispelBlacklist()
        end
        Cell.vars.dispelBlacklist = F.ConvertTable(CellDB["dispelBlacklist"])

        -- debuffBlacklist ------------------------------------------------------------------------
        if type(CellDB["debuffBlacklist"]) ~= "table" then
            CellDB["debuffBlacklist"] = I.GetDefaultDebuffBlacklist()
        end
        Cell.vars.debuffBlacklist = F.ConvertTable(CellDB["debuffBlacklist"])

        -- bigDebuffs -----------------------------------------------------------------------------
        if type(CellDB["bigDebuffs"]) ~= "table" then
            CellDB["bigDebuffs"] = I.GetDefaultBigDebuffs()
        end
        Cell.vars.bigDebuffs = F.ConvertTable(CellDB["bigDebuffs"])

        -- debuffTypeColor ------------------------------------------------------------------------
        if type(CellDB["debuffTypeColor"]) ~= "table" then
            I.ResetDebuffTypeColor()
        end


        -- defensives/externals -------------------------------------------------------------------
        if type(CellDB["defensives"]) ~= "table" then CellDB["defensives"] = {["disabled"]={}, ["custom"]={}} end
        if type(CellDB["externals"]) ~= "table" then CellDB["externals"] = {["disabled"]={}, ["custom"]={}} end
        if type(CellDB["offensives"]) ~= "table" then CellDB["offensives"] = {["disabled"]={}, ["custom"]={}} end

        -- raid debuffs ---------------------------------------------------------------------------
        if type(CellDB["raidDebuffs"]) ~= "table" then CellDB["raidDebuffs"] = {} end
        -- CellDB["raidDebuffs"] = {
        --     [instanceId] = {
        --         ["general"] = {
        --             [spellId] = {order, glowType, glowColor},
        --         },
        --         [bossId] = {
        --             [spellId] = {order, glowType, glowColor},
        --         },
        --     }
        -- }

        -- if type(CellDB["cleuAuras"]) ~= "table" then CellDB["cleuAuras"] = {} end
        -- I.UpdateCleuAuras(CellDB["cleuAuras"])

        -- if type(CellDB["cleuGlow"]) ~= "table" then
        --     CellDB["cleuGlow"] = {"Pixel", {{0, 1, 1, 1}, 9, 0.25, 8, 2}}
        -- end

        -- targetedSpells -------------------------------------------------------------------------
        if type(CellDB["targetedSpellsList"]) ~= "table" then
            CellDB["targetedSpellsList"] = I.GetDefaultTargetedSpellsList()
        end
        Cell.vars.targetedSpellsList = F.ConvertTable(CellDB["targetedSpellsList"])

        if type(CellDB["targetedSpellsGlow"]) ~= "table" then
            CellDB["targetedSpellsGlow"] = I.GetDefaultTargetedSpellsGlow()
        end
        Cell.vars.targetedSpellsGlow = CellDB["targetedSpellsGlow"]

        -- crowdControls --------------------------------------------------------------------------
        if type(CellDB["crowdControls"]) ~= "table" then CellDB["crowdControls"] = {["disabled"]={}, ["custom"]={}} end

        -- actions --------------------------------------------------------------------------------
        if type(CellDB["actions"]) ~= "table" then
            CellDB["actions"] = I.GetDefaultActions()
        end
        Cell.vars.actions = I.ConvertActions(CellDB["actions"])

        -- misc -----------------------------------------------------------------------------------
        Cell.version = GetAddOnMetadata("Cell", "version")
        Cell.versionNum = tonumber(string.match(Cell.version, "%d+"))
        F.Revise()
        F.CheckWhatsNew()
        F.RunSnippets()

        -- validation -----------------------------------------------------------------------------
        -- validate layout
        for _, roleOrClass in pairs(CellDB["layoutAutoSwitch"]) do
            for _, t in pairs(roleOrClass) do
                for groupType, layout in pairs(t) do
                    if layout ~= "hide" and not CellDB["layouts"][layout] then
                        t[groupType] = "default"
                    end
                end
            end
        end

        Cell.loaded = true
        Cell.Fire("AddonLoaded")
    end

    -- omnicd -------------------------------------------------------------------------------------
    -- if arg1 == "OmniCD" then
    --     omnicdLoaded = true

    --     local E = OmniCD[1]
    --     tinsert(E.unitFrameData, 1, {
    --         [1] = "Cell",
    --         [2] = "CellPartyFrameMember",
    --         [3] = "unitid",
    --         [4] = 1,
    --     })

    --     local function UnitFrames()
    --         if not E.customUF.optionTable.Cell then
    --             E.customUF.optionTable.Cell = "Cell"
    --             E.customUF.optionTable.enabled.Cell = {
    --                 ["delay"] = 1,
    --                 ["frame"] = "CellPartyFrameMember",
    --                 ["unit"] = "unitid",
    --             }
    --         end
    --     end
    --     hooksecurefunc(E, "UnitFrames", UnitFrames)
    -- end

    -- if cellLoaded and omnicdLoaded then
    --     eventFrame:UnregisterEvent("ADDON_LOADED")
    -- end
end

Cell.vars.raidSetup = {
    ["TANK"]={["ALL"]=0},
    ["HEALER"]={["ALL"]=0},
    ["DAMAGER"]={["ALL"]=0},
}

function eventFrame:GROUP_ROSTER_UPDATE(skipFallbackUpdate)
    if IsInRaid() then
        if Cell.vars.groupType ~= "raid" then
            Cell.vars.groupType = "raid"
            F.Log("group", "|cffffbb77GroupTypeChanged:|r raid")
            Cell.Fire("GroupTypeChanged", "raid")
        end

        -- reset raid setup
        for _, t in pairs(Cell.vars.raidSetup) do
            for class in pairs(t) do
                if class == "ALL" then
                    t["ALL"] = 0
                else
                    t[class] = nil
                end
            end
        end

        -- update guid & raid setup
        for i = 1, GetNumGroupMembers() do
            -- update raid setup
            local _, _, _, _, _, class, _, _, _, _, _, role = GetRaidRosterInfo(i)
            if not role or role == "NONE" then role = "DAMAGER" end
            -- update ALL
            Cell.vars.raidSetup[role]["ALL"] = Cell.vars.raidSetup[role]["ALL"] + 1
            -- update for each class
            if class then
                if not Cell.vars.raidSetup[role][class] then
                    Cell.vars.raidSetup[role][class] = 1
                else
                    Cell.vars.raidSetup[role][class] = Cell.vars.raidSetup[role][class] + 1
                end
            end
        end

        -- update Cell.unitButtons.raid.units
        for i = GetNumGroupMembers()+1, 40 do
            Cell.unitButtons.raid.units["raid"..i] = nil
            _G["CellRaidFrameMember"..i] = nil
        end
        F.UpdateRaidSetup()

        -- update Cell.unitButtons.party.units
        Cell.unitButtons.party.units["player"] = nil
        Cell.unitButtons.party.units["pet"] = nil
        Cell.unitButtons.party.units["target"] = nil -- fix from MiliUI: party targets
        for i = 1, 4 do
            Cell.unitButtons.party.units["party"..i] = nil
            Cell.unitButtons.party.units["partypet"..i] = nil
            Cell.unitButtons.party.units["party"..i.."target"] = nil -- fix from MiliUI
        end

    elseif IsInGroup() then
        if Cell.vars.groupType ~= "party" then
            Cell.vars.groupType = "party"
            F.Log("group", "|cffffbb77GroupTypeChanged:|r party")
            Cell.Fire("GroupTypeChanged", "party")
        end

        -- update Cell.unitButtons.raid.units
        for i = 1, 40 do
            Cell.unitButtons.raid.units["raid"..i] = nil
            _G["CellRaidFrameMember"..i] = nil
        end

        -- update Cell.unitButtons.party.units
        for i = GetNumGroupMembers(), 4 do
            Cell.unitButtons.party.units["party"..i] = nil
            Cell.unitButtons.party.units["partypet"..i] = nil
            Cell.unitButtons.party.units["party"..i.."target"] = nil -- fix from MiliUI
        end

    else
        if Cell.vars.groupType ~= "solo" then
            Cell.vars.groupType = "solo"
            F.Log("group", "|cffffbb77GroupTypeChanged:|r solo")
            Cell.Fire("GroupTypeChanged", "solo")
        end

        -- update Cell.unitButtons.raid.units
        for i = 1, 40 do
            Cell.unitButtons.raid.units["raid"..i] = nil
            _G["CellRaidFrameMember"..i] = nil
        end

        -- update Cell.unitButtons.party.units
        Cell.unitButtons.party.units["player"] = nil
        Cell.unitButtons.party.units["pet"] = nil
        Cell.unitButtons.party.units["target"] = nil -- fix from MiliUI: party targets
        for i = 1, 4 do
            Cell.unitButtons.party.units["party"..i] = nil
            Cell.unitButtons.party.units["partypet"..i] = nil
            Cell.unitButtons.party.units["party"..i.."target"] = nil -- fix from MiliUI
        end
    end

    if Cell.vars.hasPermission ~= F.HasPermission() or Cell.vars.hasPartyMarkPermission ~= F.HasPermission(true) then
        Cell.vars.hasPermission = F.HasPermission()
        Cell.vars.hasPartyMarkPermission = F.HasPermission(true)
        Cell.Fire("PermissionChanged")
        F.Log("group", "|cffbb00bbPermissionChanged")
    end

    if not skipFallbackUpdate then
        CellDB.fallbackGroupType = Cell.vars.groupType
    end
end

local inInstance

local function UpdateFallbackGroupType()
    if IsInRaid() then
        CellDB.fallbackGroupType = "raid"
    elseif IsInGroup() then
        CellDB.fallbackGroupType = "party"
    else
        CellDB.fallbackGroupType = "solo"
    end

    if Cell.vars.groupType ~= CellDB.fallbackGroupType then
        Cell.vars.groupType = CellDB.fallbackGroupType
        F.Log("group", "|cffffbb77GroupTypeChanged:|r", Cell.vars.groupType, "(fallback validation)")
        Cell.Fire("GroupTypeChanged", Cell.vars.groupType)
    end
end

function eventFrame:PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
    -- eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
    F.Log("group", "|cffbbbbbb=== PLAYER_ENTERING_WORLD ===")
    Cell.vars.inMythic = false

    local isIn, iType = IsInInstance()
    instanceType = iType
    Cell.vars.inInstance = isIn
    Cell.vars.instanceType = iType

    C_Timer.After(1, UpdateFallbackGroupType)

    if isIn then
        F.Log("group", "|cffff1111*** Entered Instance:|r", iType)
        Cell.Fire("EnterInstance", iType)

        --! NOTE: for PLAYER_LOGIN/PLAYER_ENTERING_WORLD(initial) event, IsInRaid/IsInGroup always return false
        if (isInitialLogin or isReloadingUi) and CellDB.fallbackGroupType then
            F.Log("group", "|cffff1111*** Fallback:|r", Cell.vars.groupType, "->", CellDB.fallbackGroupType, CellDB.fallbackInMythic)
            Cell.vars.groupType = CellDB.fallbackGroupType
            Cell.vars.inMythic = CellDB.fallbackInMythic
            CellDB.fallbackGroupType = nil
            CellDB.fallbackInMythic = nil
            Cell.Fire("GroupTypeChanged", Cell.vars.groupType)
        else
            PreUpdateLayout()
        end
        inInstance = true

        -- NOTE: delayed check mythic raid
        if iType == "raid" and Cell.vars.groupType == "raid" then
            C_Timer.After(0.5, function()
                local difficultyID, difficultyName = select(3, GetInstanceInfo()) --! can't get difficultyID, difficultyName immediately after entering an instance
                Cell.vars.inMythic = difficultyID == 16
                CellDB.fallbackInMythic = Cell.vars.inMythic

                if Cell.vars.inMythic and Cell.vars.layoutGroupType ~= "raid_mythic" then
                    F.Log("group", "|cffff1111*** Switch to Mythic Raid layout|r")
                    Cell.Fire("EnterInstance", iType)
                    PreUpdateLayout()
                end
            end)
        else
            Cell.vars.inMythic = nil
        end

    elseif inInstance then -- left insntance
        F.Log("group", "|cffff1111*** Left Instance|r")
        Cell.Fire("LeaveInstance")
        PreUpdateLayout()
        inInstance = false

        if not InCombatLockdown() and not UnitAffectingCombat("player") then
            F.Log("group", "|cffbbbbbb--- LeftInstance: |cffff7777collectgarbage")
            collectgarbage("collect")
        end
    end

    -- fix from MiliUI: no first-run "create a Healers indicator?" popup -- the row is part of
    -- the layout template now (Defaults/Layout_Defaults.lua). `/cell healers` still opens it.
end

-- REVIEW:
-- local function RegisterGlobalClickCastings()
--     ClickCastFrames = ClickCastFrames or {}

--     if ClickCastFrames then
--         for frame, options in pairs(ClickCastFrames) do
--             F.RegisterFrame(frame)
--         end
--     end

--     ClickCastFrames = setmetatable({}, {__newindex = function(t, k, v)
--         if v == nil or v == false then
--             F.UnregisterFrame(k)
--         else
--             F.RegisterFrame(k)
--         end
--     end})

--     F.IterateAllUnitButtons(function (b)
--         ClickCastFrames[b] = true
--     end)
-- end

local function UpdateSpecVars()
    -- fix from MiliUI: 永恆（WoW Forever）沒有專精系統。playerSpecID 是整支 Cell 的存檔 key（點擊施法的
    -- 分專精設定檔、快速協助、快速施法、版面自動切換），要一個登入當下就拿得到、永遠不變、而且不會跟
    -- 別的職業撞的數字 → 用負的 classID（正式服的 specID 都是正數，不會撞；CellDB 是整個帳號共用的，
    -- 快速協助直接拿 specID 當 key，所以不能用 0 這種跨職業共用的值）。名稱／圖示顯示「沒有專精」；
    -- 角色只信隊伍指派的 UnitGroupRolesAssigned，沒指派就當 DAMAGER —— 主天賦樹推不出可靠的角色
    -- （德魯伊第三棵在 1.x 是恢復、正式服是守護者），而且全域 GetSpecialization 在永恆是 nil
    -- （Blizzard_DeprecatedSpecialization 不載入）。指派變了由 PLAYER_ROLES_ASSIGNED 再跑一次。
    if Cell.isForever then
        Cell.vars.playerSpecID = -Cell.vars.playerClassID
        Cell.vars.playerSpecName = L["No Spec"]
        Cell.vars.playerSpecIcon = 134400
        local role = F.Desecret(UnitGroupRolesAssigned("player"))
        if role ~= "TANK" and role ~= "HEALER" then role = "DAMAGER" end
        Cell.vars.playerSpecRole = role
        return
    end
    Cell.vars.playerSpecID, Cell.vars.playerSpecName, _, Cell.vars.playerSpecIcon, Cell.vars.playerSpecRole = GetSpecializationInfo(GetSpecialization())
    if not Cell.vars.playerSpecName or Cell.vars.playerSpecName == "" then
        Cell.vars.playerSpecName = L["No Spec"]
        Cell.vars.playerSpecIcon = 134400
    end
end

function eventFrame:PLAYER_LOGIN()
    F.Log("group", "|cffbbbbbb=== PLAYER_LOGIN ===")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    eventFrame:RegisterEvent("UI_SCALE_CHANGED")
    if Cell.isForever then
        -- fix from MiliUI: 永恆沒有專精，playerSpecRole 來自隊伍指派（見 UpdateSpecVars），指派變了要重算
        eventFrame:RegisterEvent("PLAYER_ROLES_ASSIGNED")
        -- ⚠ 這裡不要主動呼叫 eventFrame:ACTIVE_TALENT_GROUP_CHANGED()。它會當場 Fire("SpecChanged") →
        -- PreUpdateLayout → F.UpdateLayout，而這個時間點 Cell.vars.groupType／playerNameShort 都還沒設
        -- （在下面才設），UpdateIndicators 拿 nil 當 activeLayouts 的 key 直接報錯，PLAYER_LOGIN 後半整段
        -- 跟著不跑（2026-11-05 永恆實機：UnitButton「table index is nil」＋ Nicknames 連鎖報錯）。
        -- 第一次 UpdateSpecVars 由下面那行無條件的 UpdateSpecVars() 負責（永恆給 playerSpecID = -classID），
        -- 接著 GROUP_ROSTER_UPDATE(true) 照正式服的順序排版面，不需要另外補事件。
    end

    Cell.vars.playerNameShort = GetUnitName("player")
    Cell.vars.playerNameFull = F.UnitFullName("player")

    --! init bgMaxPlayers
    -- Midnight 12.0.0 removed GetBattlegroundInfo; guard for compatibility
    if GetBattlegroundInfo then
        for i = 1, GetNumBattlegroundTypes() do
            local bgName, _, _, _, _, _, bgId, maxPlayers = GetBattlegroundInfo(i)
            if bgId then
                bgMaxPlayers[bgId] = maxPlayers
            end
        end
    end

    Cell.vars.playerGUID = UnitGUID("player")

    -- update spec vars
    UpdateSpecVars()

    --! init Cell.vars.currentLayout and Cell.vars.currentLayoutTable
    eventFrame:GROUP_ROSTER_UPDATE(true)
    -- REVIEW: register unitframes for click casting
    -- RegisterGlobalClickCastings()
    -- update click-castings
    Cell.Fire("UpdateClickCastings")
    -- update indicators
    -- Cell.Fire("UpdateIndicators") -- NOTE: already update in GROUP_ROSTER_UPDATE -> GroupTypeChanged -> F.UpdateLayout
    -- update texture and font
    Cell.Fire("UpdateAppearance")
    Cell.UpdateOptionsFont(CellDB["appearance"]["optionsFontSizeOffset"], CellDB["appearance"]["useGameFont"])
    Cell.UpdateAboutFont(CellDB["appearance"]["optionsFontSizeOffset"])
    -- update tools
    Cell.Fire("UpdateTools")
    -- update quick assist
    -- Cell.Fire("UpdateQuickAssist") -- NOTE: update in GroupTypeChanged/SpecChanged
    -- update quick cast
    Cell.Fire("UpdateQuickCast")
    -- update raid debuff list
    Cell.Fire("UpdateRaidDebuffs")
    -- hide blizzard
    if CellDB["general"]["hideBlizzardParty"] then F.HideBlizzardParty() end
    if CellDB["general"]["hideBlizzardRaid"] then F.HideBlizzardRaid() end
    if CellDB["general"]["hideBlizzardRaidManager"] then F.HideBlizzardRaidManager() end
    -- lock & menu
    Cell.Fire("UpdateMenu")
    -- update CLEU health
    Cell.Fire("UpdateCLEU")
    -- update builtIns and customs
    I.UpdateDefensives(CellDB["defensives"])
    I.UpdateExternals(CellDB["externals"])
    I.UpdateOffensives(CellDB["offensives"])
    I.UpdateCrowdControls(CellDB["crowdControls"])
    -- update pixel perfect
    Cell.Fire("UpdatePixelPerfect")
    -- update LGF
    F.UpdateFramePriority()
end

local function UpdatePixels()
    if not InCombatLockdown() then
        F.Log("layout", "UI_SCALE_CHANGED: ", UIParent:GetScale(), CellParent:GetEffectiveScale())
        Cell.Fire("UpdatePixelPerfect")
        Cell.Fire("UpdateAppearance", "scale")
    end
end

local updatePixelsTimer
local function DelayedUpdatePixels()
    if updatePixelsTimer then
        updatePixelsTimer:Cancel()
    end
    updatePixelsTimer = C_Timer.NewTimer(1, UpdatePixels)
end

function eventFrame:UI_SCALE_CHANGED()
    DelayedUpdatePixels()
end

hooksecurefunc(UIParent, "SetScale", DelayedUpdatePixels)

-------------------------------------------------
-- ACTIVE_TALENT_GROUP_CHANGED
-------------------------------------------------
local checkSpecFrame = CreateFrame("Frame")
checkSpecFrame:SetScript("OnEvent", function()
    eventFrame:ACTIVE_TALENT_GROUP_CHANGED()
end)

-- ACTIVE_TALENT_GROUP_CHANGED fires twice
-- PLAYER_SPECIALIZATION_CHANGED fires when level up
-- ACTIVE_PLAYER_SPECIALIZATION_CHANGED only fires when player manually change spec
-- NOTE: ACTIVE_TALENT_GROUP_CHANGED fires before PLAYER_LOGIN, but can't GetSpecializationInfo before PLAYER_LOGIN
local prevSpec
function eventFrame:ACTIVE_TALENT_GROUP_CHANGED()
    -- not in combat
    if InCombatLockdown() then
        checkSpecFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end

    --  fires twice
    local spec
    if Cell.isForever then
        -- fix from MiliUI: 永恆（WoW Forever）沒有專精。全域 GetSpecialization 是 nil
        -- （Blizzard_DeprecatedSpecialization 不載入），C_SpecializationInfo 版回的是主天賦樹索引、
        -- 沒點天賦時是 nil；這裡只拿它當「有沒有變」的訊號，nil 收成 0 讓第一次一定跟 prevSpec 不同，
        -- UpdateSpecVars 才會跑
        local CSI = C_SpecializationInfo
        spec = (CSI and CSI.GetSpecialization and CSI.GetSpecialization()) or 0
    else
        spec = GetSpecialization()
    end
    if prevSpec ~= spec then
        prevSpec = spec
        F.Log("group", "|cffbbbbbb=== ACTIVE_TALENT_GROUP_CHANGED ===")

        -- update spec vars
        UpdateSpecVars()

        if not Cell.vars.playerSpecID or Cell.vars.playerSpecID == 0 then
            -- NOTE: when join in battleground, spec auto switched, during loading, can't get info from GetSpecializationInfo, until PLAYER_ENTERING_WORLD
            prevSpec = nil
            checkSpecFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
            F.Log("group", "|cffffbb77SpecChanged:|r FAILED")
        else
            checkSpecFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
            checkSpecFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
            F.Log("group", "|cffffbb77SpecChanged:|r", Cell.vars.playerSpecID, Cell.vars.playerSpecRole)
            if not CellDB["clickCastings"][Cell.vars.playerClass]["useCommon"] then
                Cell.Fire("UpdateClickCastings")
            end
            Cell.Fire("SpecChanged", Cell.vars.playerSpecID, Cell.vars.playerSpecRole)
        end
    end
end

-- fix from MiliUI: 永恆（WoW Forever）專用（PLAYER_LOGIN 只在永恆註冊）。隊伍裡的角色指派變了，
-- playerSpecRole 跟著變，版面自動切換（依角色）才會換到對的版面。
function eventFrame:PLAYER_ROLES_ASSIGNED()
    if not Cell.isForever then return end
    if InCombatLockdown() then
        -- 脫戰後走 ACTIVE_TALENT_GROUP_CHANGED 那條重算；prevSpec 清掉它才會真的跑 UpdateSpecVars
        prevSpec = nil
        checkSpecFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local before = Cell.vars.playerSpecRole
    UpdateSpecVars()
    if Cell.vars.playerSpecRole ~= before then
        F.Log("group", "|cffffbb77RoleChanged:|r", Cell.vars.playerSpecRole)
        Cell.Fire("SpecChanged", Cell.vars.playerSpecID, Cell.vars.playerSpecRole)
    end
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    self[event](self, ...)
end)

-------------------------------------------------
-- slash command
-------------------------------------------------
SLASH_CELL1 = "/cell"
function SlashCmdList.CELL(msg, editbox)
    local command, rest = msg:match("^(%S*)%s*(.-)$")
    command = strlower(command or "")
    -- fix from MiliUI: /cell aura forwards the untouched text -- spell names and links are case-sensitive
    local rawRest = rest or ""
    rest = strlower(rest or "")

    -- fix from MiliUI: a bare /cell opens the options (it used to print the command list, which
    -- is not what somebody typing the addon's name is after). The list moved to /cell cmd.
    if command == "" or command == "options" or command == "option" or command == "opt" then
        F.ShowOptionsFrame()

    elseif command == "healers" then
        F.FirstRun()

    elseif command == "debug" then
        -- fix from MiliUI: 除錯主控台
        F.ToggleDebugConsole()

    elseif command == "aura" then
        -- fix from MiliUI: 光環容器除錯工具，/cab 的正式入口（/cab 保留當簡寫）
        SlashCmdList["CELLAURACONTAINER"](rawRest)

    elseif command == "rescale" then
        CellDB["appearance"]["scale"] = P.GetRecommendedScale()
        ReloadUI()

    elseif command == "reset" then
        if rest == "position" then
            Cell.frames.anchorFrame:ClearAllPoints()
            Cell.frames.anchorFrame:SetPoint("TOPLEFT", CellParent, "CENTER")
            Cell.vars.currentLayoutTable["position"] = {}
            P.ClearPoints(Cell.frames.readyAndPullFrame)
            Cell.frames.readyAndPullFrame:SetPoint("TOPRIGHT", CellParent, "CENTER")
            CellDB["tools"]["readyAndPull"][4] = {}
            P.ClearPoints(Cell.frames.raidMarksFrame)
            Cell.frames.raidMarksFrame:SetPoint("BOTTOMRIGHT", CellParent, "CENTER")
            CellDB["tools"]["marks"][4] = {}
            P.ClearPoints(Cell.frames.buffTrackerFrame)
            Cell.frames.buffTrackerFrame:SetPoint("BOTTOMLEFT", CellParent, "CENTER")
            CellDB["tools"]["buffTracker"][4] = {}
            -- fix from MiliUI: click-casting hints. Unlike the tools above, this one has no
            -- position of its own until somebody unticks "attach" -- attached, it is
            -- computed from where the unit buttons are. So "reset position" throws the
            -- stored free position away AND turns the attachment back on: the alternative
            -- is leaving the bar detached in the middle of the screen, which is the state a
            -- reset is supposed to rescue the player from.
            CellDB["tools"]["clickCastingHints"]["position"] = {}
            CellDB["tools"]["clickCastingHints"]["legacyAnchor"] = nil
            CellDB["tools"]["clickCastingHints"]["snap"] = true
            Cell.Fire("UpdateTools", "clickCastingHints")

        elseif rest == "all" then
            Cell.frames.anchorFrame:ClearAllPoints()
            Cell.frames.anchorFrame:SetPoint("TOPLEFT", CellParent, "CENTER")
            Cell.frames.readyAndPullFrame:ClearAllPoints()
            Cell.frames.readyAndPullFrame:SetPoint("TOPRIGHT", CellParent, "CENTER")
            Cell.frames.raidMarksFrame:ClearAllPoints()
            Cell.frames.raidMarksFrame:SetPoint("BOTTOMRIGHT", CellParent, "CENTER")
            Cell.frames.buffTrackerFrame:ClearAllPoints()
            Cell.frames.buffTrackerFrame:SetPoint("BOTTOMLEFT", CellParent, "CENTER")
            -- fix from MiliUI: click-casting hints
            Cell.frames.clickCastingHintsFrame:ClearAllPoints()
            Cell.frames.clickCastingHintsFrame:SetPoint("TOPLEFT", CellParent, "CENTER")
            CellDB = nil
            ReloadUI()

        elseif rest == "layouts" then
            CellDB["layouts"] = nil
            ReloadUI()

        elseif rest == "clickcastings" then
            CellDB["clickCastings"] = nil
            ReloadUI()

        elseif rest == "raiddebuffs" then
            CellDB["raidDebuffs"] = nil
            ReloadUI()

        elseif rest == "snippets" then
            CellDB["snippets"] = {}
            CellDB["snippets"][0] = F.GetDefaultSnippet()
            ReloadUI()

        elseif rest == "quickassist" then
            CellDB["quickAssist"][Cell.vars.playerSpecID] = nil
            ReloadUI()
        end

    elseif command == "report" then
        rest = tonumber(rest:format("%d"))
        if rest and rest >= 0 and rest <= 40 then
            if rest == 0 then
                F.Print(L["Cell will report all deaths during a raid encounter."])
            else
                F.Print(string.format(L["Cell will report first %d deaths during a raid encounter."], rest))
            end
            CellDB["tools"]["deathReport"][2] = rest
            Cell.Fire("UpdateTools", "deathReport")
        else
            F.Print(L["A 0-40 integer is required."])
        end

    -- elseif command == "buff" then
    --     rest = tonumber(rest:format("%d"))
    --     if rest and rest > 0 then
    --         CellDB["tools"]["buffTracker"][3] = rest
    --         F.Print(string.format(L["Buff Tracker icon size is set to %d."], rest))
    --         Cell.Fire("UpdateTools", "buffTracker")
    --     else
    --         F.Print(L["A positive integer is required."])
    --     end

    else
        -- "cmd" / "command", and anything unrecognised (a typo should get the list, not the options)
        F.Print(L["Available slash commands"]..":\n"..
            "|cFFFFB5C5/cell|r, |cFFFFB5C5/cell options|r, |cFFFFB5C5/cell opt|r: "..L["show Cell options frame"]..".\n"..
            "|cFFFFB5C5/cell cmd|r, |cFFFFB5C5/cell command|r: "..L["show this command list"]..".\n"..
            "|cFFFFB5C5/cell healers|r: "..L["create a \"Healers\" indicator"]..".\n"..
            "|cFFFFB5C5/cell rescale|r: "..strlower(L["Apply Recommended Scale"])..".\n"..
            "|cFFFFB5C5/cell debug|r: "..L["toggle the debug console"]..".\n"..
            "|cFFFFB5C5/cell aura|r: "..L["aura display diagnostics (inspect, gate, test...)"]..".\n"..
            "|cFFFF7777"..L["These \"reset\" commands below affect all your characters in this account"]..".|r\n"..
            "|cFFFFB5C5/cell reset position|r: "..L["reset Cell position"]..".\n"..
            "|cFFFFB5C5/cell reset layouts|r: "..L["reset all Layouts and Indicators"]..".\n"..
            "|cFFFFB5C5/cell reset clickcastings|r: "..L["reset all Click-Castings"]..".\n"..
            "|cFFFFB5C5/cell reset raiddebuffs|r: "..L["reset all Raid Debuffs"]..".\n"..
            "|cFFFFB5C5/cell reset snippets|r: "..L["reset all Code Snippets"]..".\n"..
            "|cFFFFB5C5/cell reset quickassist|r: "..L["reset Quick Assist for current spec"]..".\n"..
            "|cFFFFB5C5/cell reset all|r: "..L["reset all Cell settings"].."."
        )
    end
end

function Cell_OnAddonCompartmentClick()
    F.ShowOptionsFrame()
end

-------------------------------------------------
-- fix from MiliUI: hand Cell's file-local functions to the boss-trace recorder
-- (MiliUI/Options/BossTrace.lua, function-level mode; see AD._TraceProbe in AuraDisplay.lua).
--
-- Cell loads before MiliUI, so the probe does not exist yet while these files run -- hence
-- PLAYER_LOGIN. Its own frame, not eventFrame:PLAYER_LOGIN: nothing here may be able to
-- interrupt the login sequence. A no-op unless the recorder is on with function-level tracing.
-------------------------------------------------
do
    local probeFrame = CreateFrame("Frame")
    probeFrame:RegisterEvent("PLAYER_LOGIN")
    probeFrame:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        self:SetScript("OnEvent", nil)
        local probe = _G.MiliUITraceProbe
        if type(probe) ~= "table" or type(probe.Wanted) ~= "function" then return end
        local ok, wanted = pcall(probe.Wanted)
        if not (ok and wanted) then return end
        for _, m in ipairs({ Cell.AuraDisplay, Cell.bFuncs }) do
            if type(m) == "table" and type(m._TraceProbe) == "function" then
                pcall(m._TraceProbe, probe)
            end
        end
    end)
end
