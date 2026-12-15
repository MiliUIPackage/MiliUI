local addonName, Cell = ...

-- number of built-in indicators
-- ⚠ This is the built-in/custom SPLIT POINT, not just a count: everything at a HIGHER index in
-- layout["indicators"] is treated as a user-created indicator (I.ResetCustomIndicatorTables,
-- Copy, Import). Adding a built-in without bumping this makes the new entry get parsed as a
-- custom one, and it dies on the missing ["auras"] field. Keep it == the number of built-in
-- entries in Cell.defaults.layout.indicators (the template carries ONE custom entry after them,
-- the Healers row -- see the tinsert at the bottom of this file).
Cell.defaults.builtIns = 30

-- Important Debuffs duration options: the value used when the layout has none saved.
-- Read by the container config, the debuff row and the options widget -- one table, so
-- "absent" cannot mean three different numbers.
Cell.defaults.importantDebuffSeconds = { short = 8, limit = 60 }

-- the pack's pink for the Pandemic (無損刷新) fill on buff rects / blocks. NewPandemicColor()
-- hands out a FRESH {enabled, {r,g,b,a}} each time: the colour picker writes into the table it
-- is given, so a shared default would bleed from one indicator into the next.
Cell.defaults.pandemicColor = { 1, 0.425, 0.916, 1 }
function Cell.defaults.NewPandemicColor()
    local c = Cell.defaults.pandemicColor
    return { false, { c[1], c[2], c[3], c[4] } }
end

Cell.defaults.indicatorIndices = {
    ["nameText"] = 1,
    ["statusText"] = 2,
    ["healthText"] = 3,
    ["powerText"] = 4,
    ["healthThresholds"] = 5,
    ["statusIcon"] = 6,
    ["roleIcon"] = 7,
    ["leaderIcon"] = 8,
    ["combatIcon"] = 9,
    ["readyCheckIcon"] = 10,
    ["playerRaidIcon"] = 11,
    ["targetRaidIcon"] = 12,
    ["aggroBlink"] = 13,
    ["aggroBar"] = 14,
    ["aggroBorder"] = 15,
    ["shieldBar"] = 16,
    ["externalCooldowns"] = 17,
    ["defensiveCooldowns"] = 18,
    ["allCooldowns"] = 19,
    ["tankActiveMitigation"] = 20,
    ["dispels"] = 21,
    ["debuffs"] = 22,
    ["raidDebuffs"] = 23,
    ["privateAuras"] = 24,
    ["targetedSpells"] = 25,
    ["targetCounter"] = 26,
    ["crowdControls"] = 27,
    ["actions"] = 28,
    ["missingBuffs"] = 29,
    -- ⚠ These indices ARE the positions in layout["indicators"]. A new built-in only ever goes
    -- on the END -- inserting in the middle renumbers every saved layout out from under itself.
    -- Removing one (AoE Healing, 2026-08-24) is only safe because the validation pass in
    -- Revise.lua re-indexes saved layouts BY NAME, plus a one-shot strip for the stale slot.
    ["offensiveCooldowns"] = 30,
}

Cell.defaults.layout = {
    -- ["syncWith"] = "layoutName",
    ["main"] = {
        ["combineGroups"] = false,
        ["sortByRole"] = false,
        ["roleOrder"] = {"TANK", "HEALER", "DAMAGER"},
        ["hideSelf"] = false,
        ["size"] = {100, 50},
        ["position"] = {},
        ["powerSize"] = 2,
        ["orientation"] = "vertical",
        ["anchor"] = "TOPLEFT",
        ["spacingX"] = 3,
        ["spacingY"] = 3,
        ["maxColumns"] = 8,
        ["unitsPerColumn"] = 5,
        ["groupSpacing"] = 0,
    },
    ["pet"] = {
        ["soloEnabled"] = true,
        ["partyEnabled"] = true,
        ["partyDetached"] = false,
        ["raidEnabled"] = false,
        ["compact"] = true, -- fix from MiliUI: small chips docked to the group (PetFrame.lua)
        ["sameSizeAsMain"] = true,
        ["sameArrangementAsMain"] = true,
        ["size"] = {100, 50},
        ["position"] = {},
        ["powerSize"] = 2,
        ["orientation"] = "vertical",
        ["anchor"] = "TOPLEFT",
        ["spacingX"] = 3,
        ["spacingY"] = 3,
    },
    ["npc"] = {
        ["enabled"] = true,
        ["separate"] = false,
        ["sameSizeAsMain"] = true,
        ["sameArrangementAsMain"] = true,
        ["size"] = {100, 50},
        ["position"] = {},
        ["powerSize"] = 2,
        ["orientation"] = "vertical",
        ["anchor"] = "TOPLEFT",
        ["spacingX"] = 3,
        ["spacingY"] = 3,
    },
    ["spotlight"] = {
        ["enabled"] = false,
        ["hidePlaceholder"] = false,
        ["units"] = {},
        ["sameSizeAsMain"] = true,
        ["sameArrangementAsMain"] = true,
        ["size"] = {100, 50},
        ["position"] = {},
        ["powerSize"] = 2,
        ["orientation"] = "vertical",
        ["anchor"] = "TOPLEFT",
        ["spacingX"] = 3,
        ["spacingY"] = 3,
    },
    -- ["npc"] = {true, false, {}, false, {66, 46}}, -- npcEnabled, separateNpc, position, sizeEnabled, size
    -- ["pet"] = {true, false, {}, false, {66, 46}}, -- partyPetsEnabled, raidPetsEnabled, raidPetsPosition, sizeEnabled, size
    -- ["spotlight"] = {false, {}, {}, false, {66, 46}}, -- enabled, units, position, sizeEnabled, size
    ["barOrientation"] = {"horizontal", false},
    ["groupFilter"] = {true, true, true, true, true, true, true, true},
    ["powerFilters"] = {
        ["DEATHKNIGHT"] = {["TANK"] = true, ["DAMAGER"] = true},
        ["DEMONHUNTER"] = {["TANK"] = true, ["DAMAGER"] = true},
        ["DRUID"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
        ["EVOKER"] = {["DAMAGER"] = true, ["HEALER"] = true},
        ["HUNTER"] = true,
        ["MAGE"] = true,
        ["MONK"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
        ["PALADIN"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
        ["PRIEST"] = {["DAMAGER"] = true, ["HEALER"] = true},
        ["ROGUE"] = true,
        ["SHAMAN"] = {["DAMAGER"] = true, ["HEALER"] = true},
        ["WARLOCK"] = true,
        ["WARRIOR"] = {["TANK"] = true, ["DAMAGER"] = true},
        ["PET"] = true,
        ["VEHICLE"] = true,
        ["NPC"] = true,
    },
    ["indicators"] = {
        {
            ["name"] = "Name Text",
            ["indicatorName"] = "nameText",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"CENTER", "healthBar", "CENTER", 0, 0},
            ["frameLevel"] = 1,
            ["font"] = {"Cell ".._G.DEFAULT, 13, "None", true},
            ["color"] = {"custom_color", {1, 1, 1}},
            ["vehicleNamePosition"] = {"TOP", 0},
            ["textWidth"] = {"percentage", 1},
            ["showGroupNumber"] = false,
        }, -- 1
        {
            ["name"] = "Status Text",
            ["indicatorName"] = "statusText",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"BOTTOM", 0, "justify"},
            ["frameLevel"] = 30,
            ["font"] = {"Cell ".._G.DEFAULT, 11, "None", true},
            ["showTimer"] = true,
            ["showBackground"] = true,
            ["colors"] = {
                ["AFK"] = {1, 0.19, 0.19, 1},
                ["OFFLINE"] = {1, 0.19, 0.19, 1},
                ["DEAD"] = {1, 0.19, 0.19, 1},
                ["GHOST"] = {1, 0.19, 0.19, 1},
                ["FEIGN"] = {1, 1, 0.12, 1},
                ["DRINKING"] = {0.12, 0.75, 1, 1},
                ["PENDING"] = {1, 1, 0.12, 1},
                ["ACCEPTED"] = {0.12, 1, 0.12, 1},
                ["DECLINED"] = {1, 0.19, 0.19, 1},
            },
        }, -- 2
        {
            ["name"] = "Health Text",
            ["indicatorName"] = "healthText",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"TOP", "button", "CENTER", 0, -6},
            ["frameLevel"] = 2,
            ["font"] = {"Cell ".._G.DEFAULT, 10, "None", true},
            ["format"] = {
                ["health1"] = {
                    ["format"] = "effective_percent",
                    ["color"] = {"custom_color", {1, 1, 1}},
                    ["hideIfEmptyOrFull"] = false,
                },
                ["health2"] = {
                    ["format"] = "none",
                    ["color"] = {"custom_color", {1, 1, 1}},
                    ["hideIfEmptyOrFull"] = false,
                    ["delimiter"] = " ",
                },
                ["shields"] = {
                    ["format"] = "none",
                    ["color"] = {"custom_color", {0, 1, 0}},
                    ["delimiter"] = "+",
                },
                ["healAbsorbs"] = {
                    ["format"] = "none",
                    ["color"] = {"custom_color", {1, 0, 0}},
                    ["delimiter"] = "-",
                },
            },
        }, -- 3
        {
            ["name"] = "Power Text",
            ["indicatorName"] = "powerText",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"BOTTOMRIGHT", "button", "BOTTOMRIGHT", 0, 3},
            ["frameLevel"] = 2,
            ["font"] = {"Cell ".._G.DEFAULT, 10, "None", true},
            ["color"] = {"custom_color", {1, 1, 1}},
            ["format"] = "number",
            ["hideIfEmptyOrFull"] = true,
            ["filters"] = {
                ["DEATHKNIGHT"] = {["TANK"] = true, ["DAMAGER"] = true},
                ["DEMONHUNTER"] = {["TANK"] = true, ["DAMAGER"] = true},
                ["DRUID"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
                ["EVOKER"] = {["DAMAGER"] = true, ["HEALER"] = true},
                ["HUNTER"] = true,
                ["MAGE"] = true,
                ["MONK"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
                ["PALADIN"] = {["TANK"] = true, ["DAMAGER"] = true, ["HEALER"] = true},
                ["PRIEST"] = {["DAMAGER"] = true, ["HEALER"] = true},
                ["ROGUE"] = true,
                ["SHAMAN"] = {["DAMAGER"] = true, ["HEALER"] = true},
                ["WARLOCK"] = true,
                ["WARRIOR"] = {["TANK"] = true, ["DAMAGER"] = true},
                ["PET"] = true,
                ["VEHICLE"] = true,
                ["NPC"] = true,
            },
        }, -- 4
        {
            ["name"] = "Health Thresholds",
            ["indicatorName"] = "healthThresholds",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["thickness"] = 1,
            ["thresholds"] = {
                {0.35, {1, 0, 0, 1}},
            },
        }, -- 5
        {
            ["name"] = "Status Icon",
            ["indicatorName"] = "statusIcon",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"TOP", "button", "TOP", 0, -3},
            ["frameLevel"] = 10,
            ["size"] = {18, 18},
        }, -- 6
        {
            ["name"] = "Role Icon",
            ["indicatorName"] = "roleIcon",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["hideDamager"] = false,
            ["position"] = {"TOPLEFT", "button", "TOPLEFT", 0, 0},
            ["size"] = {11, 11},
            ["roleTexture"] = {"default", "Interface\\AddOns\\ElvUI\\Core\\Media\\Textures\\Tank.tga", "Interface\\AddOns\\ElvUI\\Core\\Media\\Textures\\Healer.tga", "Interface\\AddOns\\ElvUI\\Core\\Media\\Textures\\DPS.tga"},
            ["frameLevel"] = 5,
        }, -- 7
        {
            ["name"] = "Leader Icon",
            ["indicatorName"] = "leaderIcon",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["hideInCombat"] = true,
            ["position"] = {"TOPLEFT", "button", "TOPLEFT", 1, -10},
            ["size"] = {11, 11},
        }, -- 8
        {
            ["name"] = "Combat Icon",
            ["indicatorName"] = "combatIcon",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"BOTTOMRIGHT", "button", "BOTTOMRIGHT", 4, -4},
            ["frameLevel"] = 5,
            ["size"] = {16, 16},
            ["onlyEnableNotInCombat"] = true,
        }, -- 9
        {
            ["name"] = "Ready Check Icon",
            ["indicatorName"] = "readyCheckIcon",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"CENTER", "button", "CENTER", 0, 0},
            ["frameLevel"] = 100,
            ["size"] = {16, 16},
        }, -- 10
        {
            ["name"] = "Raid Icon (player)",
            ["indicatorName"] = "playerRaidIcon",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"TOP", "button", "TOP", 0, 3},
            ["frameLevel"] = 5,
            ["size"] = {14, 14},
            ["alpha"] = 0.77,
        }, -- 11
        {
            ["name"] = "Raid Icon (target)",
            ["indicatorName"] = "targetRaidIcon",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"TOP", "button", "TOP", -14, 3},
            ["frameLevel"] = 5,
            ["size"] = {14, 14},
            ["alpha"] = 0.77,
        }, -- 12
        {
            ["name"] = "Aggro (blink)",
            ["indicatorName"] = "aggroBlink",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"TOPLEFT", "button", "TOPLEFT", 0, 0},
            ["frameLevel"] = 7,
            ["size"] = {11, 11},
        }, -- 13
        {
            ["name"] = "Aggro (bar)",
            ["indicatorName"] = "aggroBar",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"BOTTOMLEFT", "button", "TOPLEFT", 0, -1},
            ["frameLevel"] = 1,
            ["size"] = {20, 4},
        }, -- 14
        {
            ["name"] = "Aggro (border)",
            ["indicatorName"] = "aggroBorder",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["frameLevel"] = 3,
            ["thickness"] = 2,
        }, -- 15
        {
            ["name"] = "Shield Bar",
            ["indicatorName"] = "shieldBar",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"BOTTOMLEFT", nil, "BOTTOMLEFT", 0, 0},
            ["frameLevel"] = 5,
            ["height"] = 4,
            ["color"] = {1, 1, 0, 1},
            ["onlyShowOvershields"] = false,
        }, -- 16
        {
            ["name"] = "External Cooldowns",
            ["indicatorName"] = "externalCooldowns",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"RIGHT", "button", "RIGHT", 2, 5},
            ["frameLevel"] = 10,
            ["size"] = {12, 20},
            ["showDuration"] = 60, -- only under 60s
            ["showAnimation"] = true,
            ["num"] = 2,
            ["orientation"] = "right-to-left",
            ["font"] = {
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            -- 發光 section: off is timing "none", the type starts on a real one (same on the
            -- other three cooldown rows)
            ["glowOptions"] = {"Normal", {0.95, 0.95, 0.32, 1}},
            ["glowTiming"] = "none",
        }, -- 17
        {
            ["name"] = "Defensive Cooldowns",
            ["indicatorName"] = "defensiveCooldowns",
            ["type"] = "built-in",
            ["enabled"] = true,
            -- ⚠ This row sits INSIDE the frame, mirroring External Cooldowns on the right: its
            -- left edge pokes 2px past the button's left edge and it grows rightward, inward.
            -- LEFT-to-LEFT is already the edge that faces the frame, so the row doesn't move
            -- when the icon count changes. Do not re-pin it RIGHT-to-LEFT: that throws the whole
            -- row outside the frame, on top of the neighbouring cell (see Revise.lua).
            ["position"] = {"LEFT", "button", "LEFT", -2, 5},
            ["frameLevel"] = 10,
            ["size"] = {12, 20},
            ["showDuration"] = 60, -- only under 60s
            ["showAnimation"] = true,
            ["num"] = 2,
            ["orientation"] = "left-to-right",
            ["font"] = {
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["glowOptions"] = {"Normal", {0.95, 0.95, 0.32, 1}},
            ["glowTiming"] = "none",
        }, -- 18
        {
            ["name"] = "Externals + Defensives",
            ["indicatorName"] = "allCooldowns",
            ["type"] = "built-in",
            ["enabled"] = false,
            -- same place, same reasoning as Defensive Cooldowns above
            ["position"] = {"LEFT", "button", "LEFT", -2, 5},
            ["frameLevel"] = 10,
            ["size"] = {12, 20},
            ["showDuration"] = false,
            ["showAnimation"] = true,
            ["num"] = 2,
            ["orientation"] = "left-to-right",
            ["font"] = {
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["glowOptions"] = {"Normal", {0.95, 0.95, 0.32, 1}},
            ["glowTiming"] = "none",
        }, -- 19
        {
            ["name"] = "Tank Active Mitigation",
            ["indicatorName"] = "tankActiveMitigation",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"TOPLEFT", "button", "TOPLEFT", 10, 0},
            ["frameLevel"] = 5,
            ["size"] = {20, 6},
            ["color"] = {"class_color", {0.25, 1, 0}},
        }, -- 20
        {
            ["name"] = "Dispels",
            ["indicatorName"] = "dispels",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"BOTTOMRIGHT", "button", "BOTTOMRIGHT", 0, 4},
            ["frameLevel"] = 15,
            ["size"] = {12, 12},
            ["filters"] = {
                ["dispellableByMe"] = true,
                ["Curse"] = true,
                ["Disease"] = true,
                ["Magic"] = true,
                ["Poison"] = true,
                ["Bleed"] = true,
            },
            ["highlightType"] = "gradient-half",
            ["iconStyle"] = "blizzard",
            ["orientation"] = "right-to-left",
        }, -- 21
        {
            ["name"] = "Debuffs",
            ["indicatorName"] = "debuffs",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"BOTTOMLEFT", "button", "BOTTOMLEFT", 1, 4},
            ["frameLevel"] = 5,
            ["size"] = {15, 15},
            ["showDuration"] = 60, -- only under 60s
            ["showAnimation"] = true,
            ["showTooltip"] = false,
            ["enableBlacklistShortcut"] = false,
            ["num"] = 4,
            ["font"] = {
                -- stack: size 8, anchored TOP (+0, +4)
                {"Cell ".._G.DEFAULT, 8, "Outline", false, "TOP", 0, 4, {1, 1, 1}},
                -- duration: size 11
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["dispellableByMe"] = false,
            -- subtract whatever the Important Debuffs display is claiming, so the same
            -- aura is never drawn in both places. Reads that indicator's five category
            -- toggles live; does nothing while it is disabled.
            ["excludeImportant"] = true,
            ["orientation"] = "left-to-right",
        }, -- 22
        {
            ["name"] = "Important Debuffs",
            ["indicatorName"] = "raidDebuffs",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["position"] = {"CENTER", "button", "CENTER", 0, 3},
            ["frameLevel"] = 20,
            ["size"] = {22, 22},
            ["border"] = 2,
            ["num"] = 3,
            ["showDuration"] = 60, -- only under 60s
            -- 12.1: each toggle adds or drops one Blizzard-side AuraGroup. All five on by
            -- default -- the point of the indicator is "one debuff that matters, whichever
            -- kind it is". See BuildRecords in RaidFrames/AuraDisplay.lua.
            ["filters"] = {
                ["bossRole"] = true,     -- candidateFilters.isBossOrRoleAura
                ["priority"] = true,     -- candidateFilters.isPriorityAura
                ["crowdControl"] = true, -- HARMFUL|CROWD_CONTROL
                ["raid"] = true,         -- HARMFUL|RAID
                ["dispellable"] = true,  -- HARMFUL|RAID_PLAYER_DISPELLABLE
                -- The two duration options are OFF, and absent = off (unlike the five above):
                -- unflagged NPC debuffs up to shortSeconds long (bombs and the like)
                ["short"] = false,
                -- drop boss/role + priority debuffs longer than limitSeconds
                ["limit"] = false,
                -- shortSeconds / limitSeconds: absent = Cell.defaults.importantDebuffSeconds
            },
            -- yellow "!" (1px black outline) in the top-left corner of every boss/role debuff icon
            ["bossBadge"] = true,
            -- white "+" (1px black outline) in the top-right corner of every debuff this spec can dispel
            ["dispelBadge"] = true,
            ["font"] = {
                -- stack: size 9, anchored TOP (+0, +5)
                {"Cell ".._G.DEFAULT, 9, "Outline", false, "TOP", 0, 5, {1, 1, 1}},
                -- duration: size 12 (Midnight renders the countdown centered on the icon)
                {"Cell ".._G.DEFAULT, 12, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["onlyShowTopGlow"] = false,
            ["orientation"] = "left-to-right",
            ["showTooltip"] = false,
        }, -- 23
        {
            ["name"] = "Private Auras",
            ["indicatorName"] = "privateAuras",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"TOP", "button", "TOP", 0, 3},
            ["frameLevel"] = 25,
            ["size"] = {18, 18},
            ["privateAuraOptions"] = {true, false},
        }, -- 24
        {
            ["name"] = "Targeted Spells",
            ["indicatorName"] = "targetedSpells",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["showAllSpells"] = false,
            ["displayMode"] = "Both",
            ["position"] = {"TOPLEFT", "button", "TOPLEFT", -4, 4},
            ["frameLevel"] = 50,
            ["size"] = {20, 20},
            ["border"] = 2,
            ["num"] = 1,
            ["font"] = {"Cell ".._G.DEFAULT, 12, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
            ["orientation"] = "left-to-right",
        }, -- 25
        {
            ["name"] = "Target Counter",
            ["indicatorName"] = "targetCounter",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"TOP", "button", "TOP", 0, 5},
            ["frameLevel"] = 15,
            ["font"] = {"Cell ".._G.DEFAULT, 15, "Outline", false},
            ["color"] = {1, 0.1, 0.1},
            ["filters"] = {
                ["outdoor"] = false,
                ["pve"] = false,
                ["pvp"] = true,
            },
        }, -- 26
        {
            ["name"] = "Crowd Controls",
            ["indicatorName"] = "crowdControls",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"CENTER", "button", "CENTER", 0, 0},
            ["frameLevel"] = 20,
            ["size"] = {22, 22},
            ["border"] = 2,
            ["num"] = 3,
            ["showDuration"] = true,
            ["font"] = {
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["dispellableByMe"] = false,
            ["orientation"] = "left-to-right",
        }, -- 27
        {
            ["name"] = "Actions",
            ["indicatorName"] = "actions",
            ["type"] = "built-in",
            ["enabled"] = true,
            ["speed"] = 1,
        }, -- 28
        {
            ["name"] = "Missing Buffs",
            ["indicatorName"] = "missingBuffs",
            ["type"] = "built-in",
            ["enabled"] = false,
            ["position"] = {"BOTTOMRIGHT", "button", "BOTTOMRIGHT", 0, 4},
            ["frameLevel"] = 10,
            ["size"] = {13, 13},
            ["orientation"] = "right-to-left",
        }, -- 29
        {
            -- Off by default: it is a raid-lead / analysis tool, not something every healer
            -- wants competing with the defensive row for space on the frame.
            ["name"] = "Offensive Cooldowns",
            ["indicatorName"] = "offensiveCooldowns",
            ["type"] = "built-in",
            ["enabled"] = false,
            -- Geometry tuned in-game rather than guessed: a wide, short pair of icons
            -- hanging just under the top edge, centred, so it reads as its own row instead
            -- of crowding the defensive column down the left side.
            ["position"] = {"CENTER", "button", "TOP", 0, -7},
            ["frameLevel"] = 10,
            ["size"] = {22, 12},
            ["showDuration"] = 60, -- only under 60s
            ["showAnimation"] = true,
            ["num"] = 2,
            ["orientation"] = "left-to-right",
            ["font"] = {
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "TOPRIGHT", 2, 1, {1, 1, 1}},
                {"Cell ".._G.DEFAULT, 11, "Outline", false, "BOTTOMRIGHT", 2, -1, {1, 1, 1}},
            },
            ["glowOptions"] = {"Normal", {0.95, 0.95, 0.32, 1}},
            ["glowTiming"] = "none",
        }, -- 30
    },
}

-- fix from MiliUI: the Healers row ships IN the template (slot builtIns + 1, a custom indicator
-- like any the player makes), instead of being offered by a first-run popup that only ever
-- added it to the layout current at that moment. That popup left every layout created later
-- from "Default layout" without the row "default" had -- the raid layout silently lost the
-- healer's own HoTs/shields. Built by the same function `/cell healers` uses.
tinsert(Cell.defaults.layout.indicators, Cell.iFuncs.NewHealersIndicator("indicator1"))

Cell.defaults.layoutAutoSwitch = {
    ["solo"] = "default",
    ["party"] = "default",
    ["raid_outdoor"] = "default",
    ["raid_instance"] = "default",
    ["raid_mythic"] = "default",
    ["arena"] = "default",
    ["battleground15"] = "default",
    ["battleground40"] = "default",
}