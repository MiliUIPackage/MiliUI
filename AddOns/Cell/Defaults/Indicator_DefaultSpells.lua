local _, Cell = ...
local L = Cell.L
local I = Cell.iFuncs
local F = Cell.funcs

-------------------------------------------------
-- dispelBlacklist
-------------------------------------------------
-- suppress dispel highlight
local dispelBlacklist = {}

function I.GetDefaultDispelBlacklist()
    return dispelBlacklist
end

-------------------------------------------------
-- debuffBlacklist
-------------------------------------------------
local debuffBlacklist = {
    8326, -- 鬼魂 - Ghost
    160029, -- 正在复活 - Resurrecting
    255234, -- 图腾复生 - Totemic Revival
    225080, -- 复生 - Reincarnation
    57723, -- 筋疲力尽 - Exhaustion
    57724, -- 心满意足 - Sated
    80354, -- 时空错位 - Temporal Displacement
    264689, -- 疲倦 - Fatigued
    390435, -- 筋疲力尽 - Exhaustion
    206151, -- 挑战者的负担 - Challenger's Burden
    195776, -- 月羽疫病 - Moonfeather Fever
    352562, -- 起伏机动 - Undulating Maneuvers
    356419, -- 审判灵魂 - Judge Soul
    387847, -- 邪甲术 - Fel Armor
    213213, -- 伪装 - Masquerade
}

-- fix from MiliUI: 永恆（WoW Forever）只留客戶端認得的（鬼魂 8326 的 ID 跟 1.x 相同），其餘正式服
-- 減益在設定頁會列成「無效」
if Cell.isForever then
    for i = #debuffBlacklist, 1, -1 do
        if not F.GetSpellInfo(debuffBlacklist[i]) then
            tremove(debuffBlacklist, i)
        end
    end
end

function I.GetDefaultDebuffBlacklist()
    -- local temp = {}
    -- for i, id in pairs(debuffBlacklist) do
    --     temp[i] = F.GetSpellInfo(id)
    -- end
    -- return temp
    return debuffBlacklist
end

-------------------------------------------------
-- bigDebuffs
-------------------------------------------------
local bigDebuffs = {
    46392, -- 专注打击 - Focused Assault
    -----------------------------------------------
    240443, -- 爆裂 - Burst
    209858, -- 死疽溃烂 - Necrotic Wound
    240559, -- 重伤 - Grievous Wound
    -- 226512, -- 鲜血脓液（血池）
    -----------------------------------------------
    -- NOTE: Thundering Affix - Dragonflight Season 1
    -- 396369, -- 闪电标记
    -- 396364, -- 狂风标记
    -----------------------------------------------
    -- NOTE: Shrouded Affix - Shadowlands Season 4
    -- 373391, -- 梦魇
    -- 373429, -- 腐臭虫群
    -----------------------------------------------
    -- NOTE: Encrypted Affix - Shadowlands Season 3
    -- 尤型拆卸者
    -- 366297, -- 解构
    -- 366288, -- 猛力砸击
    -----------------------------------------------
    -- NOTE: Tormented Affix - Shadowlands Season 2
    -- 焚化者阿寇拉斯
    -- 355732, -- 融化灵魂
    -- 355738, -- 灼热爆破
    -- 凇心之欧罗斯
    -- 356667, -- 刺骨之寒
    -- 刽子手瓦卢斯
    -- 356925, -- 屠戮
    -- 356923, -- 撕裂
    -- 358973, -- 恐惧浪潮
    -- 粉碎者索苟冬
    -- 355806, -- 重压
    -- 358777, -- 痛苦之链
}

-- fix from MiliUI: 永恆（WoW Forever）同上，認不得的正式服減益拿掉
if Cell.isForever then
    for i = #bigDebuffs, 1, -1 do
        if not F.GetSpellInfo(bigDebuffs[i]) then
            tremove(bigDebuffs, i)
        end
    end
end

function I.GetDefaultBigDebuffs()
    return bigDebuffs
end

local summonDuration = {
    -- evoker
    [377509] = 6, -- 梦境投影（pvp）- Dream Projection

    -- monk
    [322118] = 25, -- 青龙下凡 - Invoke Yu'lon, the Jade Serpent

    -- shaman
    [108280] = 12, -- 治疗之潮图腾 - Healing Tide Totem
    [52042] = 15, -- 治疗之泉图腾 - Healing Stream Totem
}

do
    local temp = {}
    for id, duration in pairs(summonDuration) do
        -- fix from MiliUI: 永恆（WoW Forever）認不得正式服的 spellID，名字會是 nil（nil 不能當 key）
        local name = F.GetSpellInfo(id)
        if name then
            temp[name] = duration
        end
    end
    summonDuration = temp
end

function I.GetSummonDuration(spellName)
    return summonDuration[spellName]
end

-------------------------------------------------
-- 永恆（WoW Forever）：1.x 的減傷／外部減傷資料
-------------------------------------------------
-- fix from MiliUI: 下面 externals／defensives／offensives 三張表是正式服的法術；永恆是 1.x 的世界，
-- 多數 ID 客戶端認不得（設定頁會列成一排「無效」），而 1.x 的法術每一階各有 spellID、光環容器只認 ID，
-- 同一支法術要把每一階都列進去（別人身上的增益沒辦法從自己的法術書推出各階，只能手列）。
-- 這段只在永恆跑：先把 1.x 的條目併進去（既有主 ID 補別名、沒有的加新主 ID），再把客戶端認不得的
-- 法術整條拿掉。資料取自 NeeRgY/Cell r277.9.9 的永恆版（同一個 Cell 血統）。正式服完全不動。
local MergeForeverSpells, PruneUnknownSpells
local FOREVER_EXTERNALS, FOREVER_DEFENSIVES
if Cell.isForever then
    -- extra[class][id] = true（單一 ID）或 { [aliasId] = true, ... }（主 ID ＋ 各階／別名）
    MergeForeverSpells = function(base, extra)
        for class, spells in pairs(extra) do
            base[class] = base[class] or {}
            local target = base[class]
            for id, v in pairs(spells) do
                if type(v) == "table" then
                    local cur = target[id]
                    if type(cur) ~= "table" then
                        -- 原本是 true／false 或沒有：變成「主 ID ＋ 別名」的表
                        -- （主 ID 由 I.UpdateExternals 那邊照舊以 ID 登記，別名同名所以名字也會登記到）
                        cur = {}
                        target[id] = cur
                    end
                    for subId, trackByName in pairs(v) do
                        if cur[subId] == nil then cur[subId] = trackByName end
                    end
                elseif target[id] == nil then
                    target[id] = v
                end
            end
        end
    end

    -- 把客戶端認不得的法術（F.GetSpellInfo 回 nil）整條拿掉；別名表裡認不得的別名也拿掉
    PruneUnknownSpells = function(byClass)
        for class, spells in pairs(byClass) do
            for id, v in pairs(spells) do
                local keep = F.GetSpellInfo(id) and true or false
                if type(v) == "table" then
                    for subId in pairs(v) do
                        if F.GetSpellInfo(subId) then
                            keep = true
                        else
                            v[subId] = nil
                        end
                    end
                end
                if not keep then
                    spells[id] = nil
                end
            end
            if next(spells) == nil then
                byClass[class] = nil
            end
        end
    end

    FOREVER_EXTERNALS = {
        ["DRUID"] = {
            [29166] = true, -- 激活 - Innervate
        },
        ["PALADIN"] = {
            [1022] = { -- 保護祝福 - Blessing of Protection（第一階＝正式服 ID）
                [5599] = true, -- 第二階
                [10278] = true, -- 第三階
            },
            [6940] = { -- 犧牲祝福 - Blessing of Sacrifice
                [20729] = true, -- 第二階
            },
        },
        ["PRIEST"] = {
            [6346] = true, -- 防護恐懼結界 - Fear Ward
        },
    }

    FOREVER_DEFENSIVES = {
        ["DRUID"] = {
            [22842] = { -- 狂暴回復 - Frenzied Regeneration
                [22895] = true, -- 第二階
                [22896] = true, -- 第三階
            },
        },
        ["HUNTER"] = {
            [19263] = true, -- 威懾 - Deterrence
        },
        ["MAGE"] = {
            [11958] = true, -- 寒冰屏障 - Ice Block（1.x 的 ID）
            [11426] = { -- 寒冰護體 - Ice Barrier（第一階＝正式服 ID）
                [13031] = true, -- 第二階
                [13032] = true, -- 第三階
                [13033] = true, -- 第四階
            },
            [1463] = { -- 法力護盾 - Mana Shield
                [8494] = true,
                [8495] = true,
                [10191] = true,
                [10192] = true,
                [10193] = true,
            },
        },
        ["PALADIN"] = {
            [498] = { -- 聖佑術 - Divine Protection
                [5573] = true, -- 第二階
            },
            [642] = { -- 聖盾術 - Divine Shield
                [1020] = true, -- 第二階
            },
        },
        ["PRIEST"] = {
            [586] = { -- 漸隱術 - Fade
                [9578] = true,
                [9579] = true,
                [9592] = true,
                [10941] = true,
                [10942] = true,
            },
            [27827] = true, -- 救贖之魂 - Spirit of Redemption
        },
        ["ROGUE"] = {
            [1856] = { -- 消失 - Vanish
                [1857] = true, -- 第二階
                [11327] = true, -- 增益光環
                [11329] = true, -- 增益光環
            },
        },
        ["WARLOCK"] = {
            [6229] = { -- 暗影結界 - Shadow Ward
                [11739] = true,
                [11740] = true,
                [28610] = true,
            },
        },
        ["WARRIOR"] = {
            [12975] = { -- 破釜沉舟 - Last Stand
                [12976] = true, -- 第二階
            },
            [20230] = true, -- 反擊風暴 - Retaliation
        },
    }
end

-------------------------------------------------
-- externalCooldowns
-------------------------------------------------
-- fix from MiliUI: 巢狀表＝設定頁顯示的那一條，裡面是它掛在隊友身上的光環 ID。12.1 的光環容器只認數字 ID
-- （見下面 NumericKeysOf），光靠名字比對的項目在施放 ID ≠ 光環 ID 時永遠不顯示。
-- 查法見 .claude/notes/wow-cast-id-vs-aura-id.md。
local externals = { -- true: track by name, false: track by id
    ["DEATHKNIGHT"] = {
        [51052] = { -- 反魔法领域 - Anti-Magic Zone
            [145629] = true,
        },
    },

    ["DEMONHUNTER"] = {
        [196718] = { -- 黑暗 - Darkness
            [209426] = true,
        },
    },

    ["DRUID"] = {
        [102342] = true, -- 铁木树皮 - Ironbark
    },

    ["EVOKER"] = {
        [374227] = true, -- 微风 - Zephyr
        [357170] = true, -- 时间膨胀 - Time Dilation
        [363534] = true, -- 回溯 - Rewind
        [360995] = true, -- 翠绿拥抱 - Verdant Embrace
        [378441] = true, -- 时间停止 - Time Stop (pvp)
        [374348] = true, -- 新生光焰 - Renewing blaze
    },

    ["MAGE"] = {
        [198158] = { -- 群体隐形 - Mass Invisibility
            [414664] = true,
        },
        [414660] = { -- 群体屏障 - Mass Barrier
            [414661] = false, -- 寒冰护体 - Ice Barrier
            [414662] = false, -- 烈焰护体 - Blazing Barrier
            [414663] = false, -- 棱光护体 - Prismatic Barrier
            -- [11426] = false, -- 寒冰护体 (self)
            -- [235313] = false, -- 烈焰护体 (self)
            -- [235450] = false, -- 棱光护体 (self)
        },
    },

    ["MONK"] = {
        [116849] = true, -- 作茧缚命 - Life Cocoon
        [202248] = false, -- 偏转冥想 - Guided Meditation
    },

    ["PALADIN"] = {
        [1022] = true, -- 保护祝福 - Blessing of Protection
        [6940] = true, -- 牺牲祝福 - Blessing of Sacrifice
        [204018] = true, -- 破咒祝福 - Blessing of Spellwarding
        [1044] = true, -- 自由祝福 - Blessing of Freedom
        [31821] = true, -- 光环掌握 - Aura Mastery
        [210256] = true, -- 庇护祝福 - Blessing of Sanctuary
        [228050] = false, -- 圣盾术 (被遗忘的女王护卫) - Divine Shield
        -- [211210] = true, -- 提尔的保护
        -- [216328] = true, -- 光之优雅
    },

    ["PRIEST"] = {
        [33206] = true, -- 痛苦压制 - Pain Suppression
        [47788] = true, -- 守护之魂 - Guardian Spirit
        [10060] = true, -- 能量灌注 - Power Infusion
        [62618] = { -- 真言术：障 - Power Word: Barrier
            [81782] = true,
        },
        [213610] = true, -- 神圣守卫 - Holy Ward
        [197268] = true, -- 希望之光 - Ray of Hope
    },

    ["ROGUE"] = {
        [114018] = { -- 潜伏帷幕 - Shroud of Concealment
            [115834] = true,
        },
    },

    ["SHAMAN"] = {
        [98008] = { -- 灵魂链接图腾 - Spirit Link Totem
            [325174] = true,
        },
        [201633] = true, -- 大地之墙图腾 - Earthen Wall
        [8178] = true, -- 根基图腾 - Grounding Totem
        [383018] = true, -- 石肤图腾 - Stoneskin
    },

    ["WARRIOR"] = {
        [97462] = { -- 集结呐喊 - Rallying Cry
            [97463] = true,
        },
        [3411] = { -- 援护 - Intervene
            [147833] = true,
        },
        [213871] = true, -- 护卫 - Bodyguard
    },
}

if Cell.isForever then
    MergeForeverSpells(externals, FOREVER_EXTERNALS)
    PruneUnknownSpells(externals)
end

function I.GetExternals()
    return externals
end

local builtInExternals = {}
local customExternals = {}

local function UpdateExternals(id, trackByName)
    if trackByName then
        local name = F.GetSpellInfo(id)
        if name then
            builtInExternals[name] = true
        end
    end
    -- Also store by ID (in addition to name when trackByName is true)
    -- so IsExternalCooldown/IsDefensiveCooldown can match by ID directly
    builtInExternals[id] = true
end

function I.UpdateExternals(t)
    -- user disabled
    wipe(builtInExternals)
    for class, spells in pairs(externals) do
        for id, v in pairs(spells) do
            if not t["disabled"][id] then -- not disabled
                if type(v) == "table" then
                    builtInExternals[id] = true -- for I.IsExternalCooldown()
                    for subId, subTrackByName in pairs(v) do
                        UpdateExternals(subId, subTrackByName)
                    end
                else
                    UpdateExternals(id, v)
                end
            end
        end
    end

    -- user created
    wipe(customExternals)
    for _, id in pairs(t["custom"]) do
        -- local name = F.GetSpellInfo(id)
        -- if name then
        --     customExternals[name] = true
        -- end
        customExternals[id] = true
    end
end

local UnitIsUnit = UnitIsUnit
local bos = F.GetSpellInfo(6940) -- 牺牲祝福
function I.IsExternalCooldown(name, id, source, target)
    if not F.IsValueNonSecret(name) or not F.IsValueNonSecret(id) then return end
    if name == bos then
        if source and target then
            -- NOTE: hide bos on caster
            return not UnitIsUnit(source, target)
        else
            return true
        end
    else
        return builtInExternals[name] or builtInExternals[id] or customExternals[id]
    end
end

-------------------------------------------------
-- defensiveCooldowns
-------------------------------------------------
local defensives = { -- true: track by name, false: track by id
    ["DEATHKNIGHT"] = {
        [48707] = true, -- 反魔法护罩 - Anti-Magic Shell
        [48792] = true, -- 冰封之韧 - Icebound Fortitude
        [49028] = { -- 符文刃舞 - Dancing Rune Weapon
            [49028] = false, -- 施放技能
            [81256] = false, -- 玩家身上的 buff（招架 +30%，8 秒）
        },
        [55233] = true, -- 吸血鬼之血 - Vampiric Blood
        [49039] = false, -- 巫妖之躯 - Lichborne
        [194679] = true, -- 符文分流 - Rune Tap
    },

    ["DEMONHUNTER"] = {
        [196555] = true, -- 虚空行走 - Netherwalk
        [198589] = { -- 疾影 - Blur
            [212800] = true,
        },
        [187827] = false, -- 恶魔变形 - Metamorphosis（復仇；浩劫的 162264 沒有減傷效果，歸在爆發技）
    },

    ["DRUID"] = {
        [22812] = true, -- 树皮术 - Barkskin
        [61336] = true, -- 生存本能 - Survival Instincts
        [200851] = true, -- 沉睡者之怒 - Rage of the Sleeper
        [102558] = true, -- 化身：乌索克的守护者 - Incarnation: Guardian of Ursoc
        [22842] = true, -- 狂暴回复 - Frenzied Regeneration
    },

    ["EVOKER"] = {
        [363916] = true, -- 黑曜鳞片 - Obsidian Scales
        [374348] = { -- 新生光焰 - Renewing Blaze（374348 已是被動，身上的是 374349）
            [374349] = true,
        },
        [370960] = true, -- 翡翠交融 - Emerald Communion
        [431872] = false, -- 瞬息之隔 - Temporality (Chronowarden Hero Talent)
        [377088] = false, -- 活力迸射 - Rush of Vitality
    },

    ["HUNTER"] = {
        [186265] = true, -- 灵龟守护 - Aspect of the Turtle
        [264735] = true, -- 优胜劣汰 - Survival of the Fittest
    },

    ["MAGE"] = {
        [45438] = true, -- 寒冰屏障 - Ice Block
        [414658] = true, -- 深寒凝冰 - Ice Cold
        [113862] = false, -- 强化隐形术 - Greater Invisibility
        [55342] = false, -- 镜像（使用 CLEU 而非 UNIT_AURA） - Mirror Image
        [342246] = true, -- 操控时间 - Alter Time
    },

    ["MONK"] = {
        [115176] = false, -- 禅悟冥想 - Zen Meditation
        [115203] = true, -- 壮胆酒 - Fortifying Brew
        [120954] = false, -- 壮胆酒（酒仙实际增益，与 115203 同名，只配 ID） - Fortifying Brew
        [122278] = true, -- 躯不坏 - Dampen Harm
        [122783] = true, -- 散魔功 - Diffuse Magic
        [125174] = true, -- 业报之触 - Touch of Karma
        [443113] = true, -- 黑牛之力 - Strength of the Black Ox
    },

    ["PALADIN"] = {
        [498] = { -- 圣佑术 - Divine Protection
            [403876] = true, -- 懲戒專精的是另一個法術
        },
        [642] = true, -- 圣盾术 - Divine Shield
        [31850] = true, -- 炽热防御者 - Ardent Defender
        [86659] = { -- 远古列王守卫 - Guardian of Ancient Kings
            [86659] = false, -- 防护 buff 本体
            [212641] = false, -- 被遗忘的女王护卫（雕文版）
        },
        [205191] = true, -- 以眼还眼 - Eye for an Eye
        [389539] = true, -- 戒卫 - Sentinel
        [184662] = true, -- 复仇之盾 - Shield of Vengeance
    },

    ["PRIEST"] = {
        [47585] = true, -- 消散 - Dispersion
        [19236] = true, -- 绝望祷言 - Desperate Prayer
        [586] = true, -- 渐隐术 -- TODO: 373446 通透影像 - Fade
        [193065] = true, -- 防护圣光 - Protective Light
        [27827] = true, -- 救赎之魂 - Spirit of Redemption
    },

    ["ROGUE"] = {
        [1966] = true, -- 佯攻 - Feint
        [5277] = true, -- 闪避 - Evasion
        [31224] = false, -- 暗影斗篷 - Cloak of Shadows
    },

    ["SHAMAN"] = {
        [108271] = true, -- 星界转移 - Astral Shift
        [409293] = true, -- 掘地三尺 - Burrow (PVP)
        [114893] = { -- 石壁 - Stone Bulwark
            [462844] = true, -- 圖騰之後每次補的那一層
        },
        [381755] = true, -- Primordial Bond
    },

    ["WARLOCK"] = {
        [104773] = true, -- 不灭决心 - Unending Resolve
        [212295] = true, -- 虚空守卫 - Nether Ward (PVP)
        [108416] = true, -- 黑暗契约 - Dark Pact
    },

    ["WARRIOR"] = {
        [871] = true, -- 盾墙 - Shield Wall
        [12975] = true, -- 破釜沉舟 - Last Stand
        [23920] = true, -- 法术反射 - Spell Reflection
        [118038] = true, -- 剑在人在 - Die by the Sword
        [184364] = true, -- 狂怒回复 - Enraged Regeneration
    },
}

if Cell.isForever then
    MergeForeverSpells(defensives, FOREVER_DEFENSIVES)
    PruneUnknownSpells(defensives)
end

function I.GetDefensives()
    return defensives
end

local builtInDefensives = {}
local customDefensives = {}

local function UpdateDefensives(id, trackByName)
    if trackByName then
        local name = F.GetSpellInfo(id)
        if name then
            builtInDefensives[name] = true
        end
    end
    -- Also store by ID (in addition to name when trackByName is true)
    -- so IsExternalCooldown/IsDefensiveCooldown can match by ID directly
    builtInDefensives[id] = true
end

function I.UpdateDefensives(t)
    -- user disabled
    wipe(builtInDefensives)
    for class, spells in pairs(defensives) do
        for id, v in pairs(spells) do
            if not t["disabled"][id] then -- not disabled
                -- nested table = this is the entry shown in options, and these are the
                -- buff ids it can land as (same shape as externals). The 12.1 container
                -- path matches by NUMERIC id only (see NumericKeysOf), so a spell whose
                -- buff id differs from the listed one has to spell every id out here --
                -- track-by-name no longer covers it.
                if type(v) == "table" then
                    builtInDefensives[id] = true -- for I.IsDefensiveCooldown()
                    for subId, subTrackByName in pairs(v) do
                        UpdateDefensives(subId, subTrackByName)
                    end
                else
                    UpdateDefensives(id, v)
                end
            end
        end
    end

    -- user created
    wipe(customDefensives)
    for _, id in pairs(t["custom"]) do
        -- local name = F.GetSpellInfo(id)
        -- if name then
        --     customDefensives[name] = true
        -- end
        customDefensives[id] = true
    end
end

function I.IsDefensiveCooldown(name, id)
    if not F.IsValueNonSecret(name) or not F.IsValueNonSecret(id) then return end
    return builtInDefensives[name] or builtInDefensives[id] or customDefensives[id]
end

-------------------------------------------------
-- offensiveCooldowns
--
-- Burst windows, so a healer can see who is about to need throughput and a lead can see
-- whether the raid actually pressed on the pull. Same shape as externals/defensives: a
-- nested table means "this is the CAST, and these are the BUFF ids it can land as" (talent
-- variants and hero-talent renames), and every id ends up in the flat match set either way.
--
-- Base list carried over from the NeeRgY fork of Cell (github.com/NeeRgY/Cell), which
-- curated it for Midnight season 1. Same Cell lineage, so no new licensing question.
-------------------------------------------------
local offensives = { -- true: track by name, false: track by id
    ["DEATHKNIGHT"] = {
        [42650] = true, -- 亡者大軍 - Army of the Dead
        [51271] = true, -- 冰霜之柱 - Pillar of Frost
        [1249658] = { -- 辛達苟薩之息 - Breath of Sindragosa
            [152279] = true,
        },
    },

    ["DEMONHUNTER"] = {
        [1241937] = true, -- 靈魂獻祭 - Soul Immolation
        [191427] = { -- 惡魔變形 - Metamorphosis
            [162264] = true,
        },
        [1225789] = { -- 虛空惡魔變形 - Void Metamorphosis
            [1217607] = true,
        },
        [370965] = { -- 狩獵 - The Hunt
            [1246167] = true,
            [1259431] = true,
        },
    },

    ["DRUID"] = {
        [194223] = true, -- 天體結盟 - Celestial Alignment
        [106951] = true, -- 狂暴 - Berserk
        [102560] = true, -- 化身：伊露恩的選民 - Incarnation: Chosen of Elune
        [391528] = true, -- 眾靈召集 - Convoke the Spirits
        [202770] = true, -- 伊露恩之怒 - Fury of Elune
        [204066] = true, -- 月光束 - Lunar Beam
    },

    ["EVOKER"] = {
        [375087] = true, -- 巨龍之怒 - Dragonrage
        [442204] = { -- 萬古吐息 - Breath of Eons
            [403631] = true,
        },
        [357210] = { -- 深呼吸 - Deep Breath
            [433874] = true,
        },
    },

    ["HUNTER"] = {
        [288613] = true, -- 百發百中 - Trueshot
        [1250646] = true, -- 擊倒 - Takedown
        [1265063] = true, -- 血腥狂亂 - Bloody Frenzy
        [459808] = true, -- 悲鳴之箭 - Wailing Arrow
        [1261193] = true, -- 轟天雷 - Boomstick
        [1258344] = { -- 獸群奔騰 - Stampede
            [1258345] = true,
        },
    },

    ["MAGE"] = {
        [190319] = true, -- 燃燒 - Combustion
        [365350] = { -- 秘法湧動 - Arcane Surge
            [365362] = true,
        },
    },

    ["MONK"] = {
        [1249625] = true, -- 天頂 - Zenith
        [325153] = true, -- 爆裂酒桶 - Exploding Keg
    },

    ["PALADIN"] = {
        [1234189] = true, -- 處決判決 - Execution Sentence
    },

    ["PRIEST"] = {
        [194249] = true, -- 虛空形態 - Voidform
    },

    ["ROGUE"] = {
        [13750] = true, -- 腎上腺素急升 - Adrenaline Rush
        [121471] = true, -- 暗影之刃 - Shadow Blades
        [185422] = true, -- 暗影之舞 - Shadow Dance
        [51690] = true, -- 影分身 - Killing Spree
        [13877] = true, -- 剃刀亂舞 - Blade Flurry
        [394095] = { -- 弒君之刃 - Kingsbane
            [385627] = true,
        },
    },

    ["SHAMAN"] = {
        [466772] = true, -- 末日之風 - Doom Winds
        [191634] = true, -- 風暴看守者 - Stormkeeper
        [114050] = { -- 提升 - Ascendance
            [114051] = true,
            [1219480] = true,
        },
    },

    ["WARLOCK"] = {
        [265187] = true, -- 召喚惡魔暴君 - Summon Demonic Tyrant
        [205180] = true, -- 召喚暗黑凝視者 - Summon Darkglare
        [111685] = true, -- 召喚地獄火 - Summon Infernal
        [442726] = true, -- 惡意 - Malevolence
        [1257052] = true, -- 黑暗收割 - Dark Harvest
    },

    ["WARRIOR"] = {
        [107574] = true, -- 神威 - Avatar
        [1719] = true, -- 魯莽 - Recklessness
        [446035] = { -- 旋風斬 - Bladestorm
            [227847] = true,
        },
    },
}

if Cell.isForever then
    PruneUnknownSpells(offensives)
end

function I.GetOffensives()
    return offensives
end

local builtInOffensives = {}
local customOffensives = {}

local function UpdateOffensives(id, trackByName)
    if trackByName then
        local name = F.GetSpellInfo(id)
        if name then
            builtInOffensives[name] = true
        end
    end
    -- Also store by ID so I.IsOffensiveCooldown() can match by ID directly.
    builtInOffensives[id] = true
end

function I.UpdateOffensives(t)
    -- Tolerate a missing table: this key is newer than the rest of CellDB, so an old profile
    -- that reaches an option refresh before Revise has run would otherwise error here.
    if type(t) ~= "table" then t = {["disabled"] = {}, ["custom"] = {}} end
    t["disabled"] = t["disabled"] or {}
    t["custom"] = t["custom"] or {}

    -- user disabled
    wipe(builtInOffensives)
    for class, spells in pairs(offensives) do
        for id, v in pairs(spells) do
            if not t["disabled"][id] then -- not disabled
                if type(v) == "table" then
                    builtInOffensives[id] = true -- the cast itself, for I.IsOffensiveCooldown()
                    for subId, subTrackByName in pairs(v) do
                        UpdateOffensives(subId, subTrackByName)
                    end
                else
                    UpdateOffensives(id, v)
                end
            end
        end
    end

    -- user created
    wipe(customOffensives)
    for _, id in pairs(t["custom"]) do
        customOffensives[id] = true
    end
end

function I.IsOffensiveCooldown(name, id)
    if not F.IsValueNonSecret(name) or not F.IsValueNonSecret(id) then return end
    return builtInOffensives[name] or builtInOffensives[id] or customOffensives[id]
end

-------------------------------------------------
-- spell-ID sets for AuraContainer candidateFilters (12.1)
-- The match tables above are keyed by BOTH spell name and id (name keys exist for
-- trackByName spells), but candidateFilters.includeSpellIDs accepts NUMERIC keys only --
-- so strip the string keys. Filtering friendly-unit BUFFS by spell ID is allowed in 12.1
-- (the restriction only bans it for debuffs on friendly units), which is what lets the
-- defensive/external indicators keep Cell's curated + custom lists on the container path.
-------------------------------------------------
local function NumericKeysOf(...)
    local out = {}
    for i = 1, select("#", ...) do
        local src = select(i, ...)
        if type(src) == "table" then
            for k in pairs(src) do
                if type(k) == "number" then out[k] = true end
            end
        end
    end
    return out
end

function I.GetExternalSpellIDs()
    return NumericKeysOf(builtInExternals, customExternals)
end

function I.GetDefensiveSpellIDs()
    return NumericKeysOf(builtInDefensives, customDefensives)
end

function I.GetOffensiveSpellIDs()
    return NumericKeysOf(builtInOffensives, customOffensives)
end

function I.GetAllCooldownSpellIDs()
    return NumericKeysOf(builtInExternals, customExternals, builtInDefensives, customDefensives)
end

-------------------------------------------------
-- tankActiveMitigation
-------------------------------------------------
local tankActiveMitigations = {
    -- death knight
    -- 77535, -- 鲜血护盾
    195181, -- 白骨之盾 - Bone Shield

    -- demon hunter
    203819, -- 恶魔尖刺 - Demon Spikes

    -- druid
    192081, -- 铁鬃 - Ironfur

    -- monk
    215479, -- 酒醒入定 - Shuffle

    -- paladin
    132403, -- 正义盾击 - Shield of the Righteous

    -- warrior
    132404, -- 盾牌格挡 - Shield Block
}

-- fix from MiliUI: 改成迴圈組字串 —— 永恆（WoW Forever）認不得這些正式服 spellID，F.GetSpellInfo 回 nil，
-- 原本的「字串 .. nil」會在載入時就炸掉整支檔案。正式服組出來的字串、順序都跟原本一樣。
local tankActiveMitigationNames = {}
for _, t in ipairs({
    -- {"DEATHKNIGHT", 77535}, -- 鲜血护盾
    {"DEATHKNIGHT", 195181}, -- 白骨之盾
    {"DEMONHUNTER", 203819}, -- 恶魔尖刺
    {"DRUID", 192081}, -- 铁鬃
    {"MONK", 215479}, -- 酒醒入定
    {"PALADIN", 132403}, -- 正义盾击
    {"WARRIOR", 132404}, -- 盾牌格挡
}) do
    local name = F.GetSpellInfo(t[2])
    if name then
        tinsert(tankActiveMitigationNames, F.GetClassColorStr(t[1])..name.."|r")
    end
end

do
    local temp = {}
    for _, id in pairs(tankActiveMitigations) do
        -- temp[F.GetSpellInfo(id)] = true
        temp[id] = true
    end
    tankActiveMitigations = temp
end

function I.IsTankActiveMitigation(spellId)
    if not F.IsValueNonSecret(spellId) then return end
    return tankActiveMitigations[spellId]
end

function I.GetTankActiveMitigationString()
    return table.concat(tankActiveMitigationNames, ", ").."."
end

-------------------------------------------------
-- dispels
-------------------------------------------------
local dispellable = {}

function I.CanDispel(dispelType)
    if not dispelType then return end
    return dispellable[dispelType]
end

--! fix from MiliUI: tell whoever cares that the set CHANGED (Important Debuffs' dispel badge
--! bakes it into its containers). Compared against the last set, so the TRAIT_CONFIG_UPDATED
--! that also fires for profession points does not rebuild anything.
local lastDispellable = ""
local function NotifyDispellable()
    local keys = {}
    for k, v in pairs(dispellable) do
        if v then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local sig = table.concat(keys, ",")
    if sig ~= lastDispellable then
        lastDispellable = sig
        Cell.Fire("DispellableChanged")
    end
end

local dispelNodeIDs = {
    -- DRUID ----------------
        -- 102 - Balance
        [102] = {["Curse"] = 82241, ["Poison"] = 82241},
        -- 103 - Feral
        [103] = {["Curse"] = 82241, ["Poison"] = 82241},
        -- 104 - Guardian
        [104] = {["Curse"] = 82241, ["Poison"] = 82241},
        -- Restoration
        [105] = {["Curse"] = true, ["Magic"] = true, ["Poison"] = true},
    -------------------------

    -- EVOKER ---------------
        -- 1467 - Devastation
        [1467] = {["Curse"] = 93294, ["Disease"] = 93294, ["Poison"] = {93306, 93294}, ["Bleed"] = 93294},
        -- 1468	- Preservation
        [1468] = {["Curse"] = 93294, ["Disease"] = 93294, ["Magic"] = true, ["Poison"] = true, ["Bleed"] = 93294},
        -- 1473 - Augmentation
        [1473] = {["Curse"] = 93294, ["Disease"] = 93294, ["Poison"] = {93306, 93294}, ["Bleed"] = 93294},
    -------------------------

    -- MAGE -----------------
        -- 62 - Arcane
        [62] = {["Curse"] = 62116},
        -- 63 - Fire
        [63] = {["Curse"] = 62116},
        -- 64 - Frost
        [64] = {["Curse"] = 62116},
    -------------------------

    -- MONK -----------------
        -- 268 - Brewmaster
        [268] = {["Disease"] = 101090, ["Poison"] = 101090},
        -- 269 - Windwalker
        [269] = {["Disease"] = 101150, ["Poison"] = 101150},
        -- 270 - Mistweaver
        [270] = {["Disease"] = 101089, ["Magic"] = true, ["Poison"] = 101089},
    -------------------------

    -- PALADIN --------------
        -- 65 - Holy
        [65] = {["Disease"] = 81508, ["Magic"] = true, ["Poison"] = 81508, ["Bleed"] = 81616},
        -- 66 - Protection
        [66] = {["Disease"] = 81507, ["Poison"] = 81507, ["Bleed"] = 81616},
        -- 70 - Retribution
        [70] = {["Disease"] = 81507, ["Poison"] = 81507, ["Bleed"] = 81616},
    -------------------------

    -- PRIEST ---------------
        -- 256 - Discipline
        [256] = {["Disease"] = 82705, ["Magic"] = true},
        -- 257 - Holy
        [257] = {["Disease"] = 82705, ["Magic"] = true},
        -- 258 - Shadow
        [258] = {["Disease"] = 82704, ["Magic"] = 82699},
    -------------------------

    -- SHAMAN ---------------
        -- 262 - Elemental
        [262] = {["Curse"] = 103608, ["Poison"] = 103599},
        -- 263 - Enhancement
        [263] = {["Curse"] = 103608, ["Poison"] = 103599},
        -- 264 - Restoration
        [264] = {["Curse"] = 81073, ["Magic"] = true, ["Poison"] = 103599},
    -------------------------

    -- WARLOCK --------------
        -- 265 - Affliction
        -- [265] = {["Magic"] = function() return IsSpellKnown(89808, true) end},
        -- 266 - Demonology
        -- [266] = {["Magic"] = function() return IsSpellKnown(89808, true) end},
        -- 267 - Destruction
        -- [267] = {["Magic"] = function() return IsSpellKnown(89808, true) end},
    -------------------------
}

local eventFrame = CreateFrame("Frame")
--Whenever anything is committed to the configID, e.g. when saving talents, switching talent loadouts, spending profession points, etc

if Cell.isForever then
    -- fix from MiliUI: 永恆（WoW Forever）沒有天賦樹節點（C_ClassTalents 用不上），能不能驅散看法術書
    -- 有沒有學那支法術。1.x 的驅散：牧師 驅散魔法(527/988)／治療疾病(528)／驅除疾病(552)；
    -- 聖騎士 淨化(1152，毒＋疾病)／清潔術(4987，毒＋疾病＋魔法)；德魯伊 解除詛咒(2782)／治療中毒(8946)／
    -- 驅毒(2893)；薩滿 治療中毒(526)／治療疾病(2870)；法師 解除次級詛咒(475)；術士靠地獄獵犬的
    -- 吞噬魔法（19505 各階，寵物法術）。SPELLS_CHANGED／UNIT_PET 重算；跟正式服一樣延一秒合併。
    local FOREVER_DISPELS = {
        ["PRIEST"]  = { ["Magic"] = {527, 988}, ["Disease"] = {528, 552} },
        ["PALADIN"] = { ["Magic"] = {4987}, ["Poison"] = {1152, 4987}, ["Disease"] = {1152, 4987} },
        ["DRUID"]   = { ["Curse"] = {2782}, ["Poison"] = {8946, 2893} },
        ["SHAMAN"]  = { ["Poison"] = {526}, ["Disease"] = {2870} },
        ["MAGE"]    = { ["Curse"] = {475} },
    }
    local DEVOUR_MAGIC = {19505, 19731, 19734, 19736, 27276, 27277}
    local playerClass = UnitClassBase("player")

    local function Known(spellId, isPet)
        if isPet then return IsSpellKnown(spellId, true) end
        if IsPlayerSpell and IsPlayerSpell(spellId) then return true end
        return IsSpellKnown(spellId)
    end

    local function UpdateDispellable()
        wipe(dispellable)
        local t = FOREVER_DISPELS[playerClass]
        if t then
            for dispelType, ids in pairs(t) do
                for _, id in ipairs(ids) do
                    if Known(id) then
                        dispellable[dispelType] = true
                        break
                    end
                end
            end
        elseif playerClass == "WARLOCK" then
            for _, id in ipairs(DEVOUR_MAGIC) do
                if Known(id, true) then
                    dispellable["Magic"] = true
                    break
                end
            end
        end
        -- texplore(dispellable)
        NotifyDispellable()
    end

    local timer
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("SPELLS_CHANGED")
    if playerClass == "WARLOCK" then
        eventFrame:RegisterEvent("UNIT_PET")
    end
    eventFrame:SetScript("OnEvent", function(self, event, unit)
        if event == "UNIT_PET" and unit ~= "player" then return end
        if timer then timer:Cancel() end
        timer = C_Timer.NewTimer(1, UpdateDispellable)
    end)

elseif UnitClassBase("player") == "WARLOCK" then
    eventFrame:RegisterEvent("UNIT_PET")

    local timer
    eventFrame:SetScript("OnEvent", function(self, event, unit)
        if unit ~= "player" then return end

        if timer then
            timer:Cancel()
        end
        timer = C_Timer.NewTimer(1, function()
            -- update dispellable
            dispellable["Magic"] = IsSpellKnown(89808, true)
            -- texplore(dispellable)
            NotifyDispellable()
        end)

    end)
else
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    -- eventFrame:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")

    local function UpdateDispellable()
        -- update dispellable
        wipe(dispellable)
        local activeConfigID = C_ClassTalents.GetActiveConfigID()
        if activeConfigID and dispelNodeIDs[Cell.vars.playerSpecID] then
            for dispelType, value in pairs(dispelNodeIDs[Cell.vars.playerSpecID]) do
                if type(value) == "boolean" then
                    dispellable[dispelType] = value
                elseif type(value) == "table" then -- more than one trait
                    for _, v in pairs(value) do
                        local nodeInfo = C_Traits.GetNodeInfo(activeConfigID, v)
                        if nodeInfo and nodeInfo.activeRank ~= 0 then
                            dispellable[dispelType] = true
                            break
                        end
                    end
                else -- number: check node info
                    local nodeInfo = C_Traits.GetNodeInfo(activeConfigID, value)
                    if nodeInfo and nodeInfo.activeRank ~= 0 then
                        dispellable[dispelType] = true
                    end
                end
            end
        end

        -- texplore(dispellable)
        NotifyDispellable()
    end

    local timer

    eventFrame:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_ENTERING_WORLD" then
            eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        end

        if timer then timer:Cancel() end
        timer = C_Timer.NewTimer(1, UpdateDispellable)
    end)

    Cell.RegisterCallback("SpecChanged", "Dispellable_SpecChanged", function()
        if timer then timer:Cancel() end
        timer = C_Timer.NewTimer(1, UpdateDispellable)
    end)
end

-------------------------------------------------
-- drinking
-------------------------------------------------
local drinks = {
    170906, -- 食物和饮水 - Food & Drink
    167152, -- 进食饮水 - Refreshment
    430, -- 喝水 - Drink
    43182, -- 饮水 - Drink
    172786, -- 饮料 - Drink
    308433, -- 食物和饮料 - Food & Drink
    369162, -- 饮用 - Drink
    456574, -- 燧烬蜜露 - Cinder Nectar
    461063, -- 静默省思（土灵）- Quiet Contemplation (Earthen)
}

do
    local temp = {}
    for _, id in pairs(drinks) do
        -- fix from MiliUI: 永恆（WoW Forever）認不得正式服的 spellID，名字會是 nil（nil 不能當 key）；
        -- 1.x 的「喝水」是 430 各階，同名，一個 ID 認得就全部認得
        local name = F.GetSpellInfo(id)
        if name then
            temp[name] = true
        end
    end
    drinks = temp
end

function I.IsDrinking(name)
    if not F.IsValueNonSecret(name) then return end
    return drinks[name]
end

--! Ask the API directly instead of waiting for the buff scan to say so. The scan is what
--! sets the DRINKING status, and the scan is exactly what stops running when auras go
--! secret -- so the status outlives the aura and the row wears "DRINKING" for the rest of
--! the fight. One call per name, and only ever while that status is actually up.
--! Returns nil (not false) when the answer cannot be had -- restricted auras are "unknown",
--! and the caller decides what to do with unknown.
--! ⚠ "cannot be had" has to be decided HERE, before asking: F.IsAuraRestricted was a dead
--! check until 2026-10-30 (it polled an API that does not exist), and the name lookup it
--! was meant to guard returns a truthy secret table under restriction -- so this said
--! "true" for anyone wearing the status, and the status never came off during a fight.
function I.HasDrinkAura(unit)
    if not unit then return nil end
    if Cell.isMidnight and F.IsAuraRestricted() then return nil end
    for name in pairs(drinks) do
        if F.FindAuraByName(unit, "BUFF", name) then return true end
    end
    return false
end

-------------------------------------------------
-- healer
-------------------------------------------------
local spells =  {
    -- druid
    8936, -- 愈合 - Regrowth
    774, -- 回春术 - Rejuvenation
    155777, -- 回春术（萌芽） - Rejuvenation (Germination)
    33763, -- 生命绽放 - Lifebloom
    188550, -- 生命绽放 - Lifebloom
    48438, -- 野性成长 - Wild Growth
    102351, -- 塞纳里奥结界 - Cenarion Ward
    102352, -- 塞纳里奥结界 - Cenarion Ward
    391891, -- 激变蜂群 - Adaptive Swarm
    145205, -- 百花齐放 - Efflorescence
    383193, -- 林地护理 - Grove Tending
    439530, -- 共生绽华 - Symbiotic Blooms
    474754, -- 共生關係 - Symbiotic Relationship
    29166, -- 啟動 - Innervate
    -- 429224, -- 次级塞纳里奥结界 - Minor Cenarion Ward (removed in 12.0, Durability of Nature redesigned)

    -- evoker
    363502, -- 梦境飞行 - Dream Flight
    370889, -- 双生护卫 - Twin Guardian
    364343, -- 回响 - Echo
    355941, -- 梦境吐息 - Dream Breath
    376788, -- 梦境吐息（回响） - Dream Breath (Echo)
    366155, -- 逆转 - Reversion
    367364, -- 逆转（回响） - Reversion (Echo)
    373862, -- 时空畸体 - Temporal Anomaly
    378001, -- 梦境投影（pvp） - Dream Projection (pvp)
    373267, -- 缚誓生命 - Lifebind
    395296, -- 黑檀之力 (self) - Ebon Might
    395152, -- 黑檀之力 - Ebon Might
    360827, -- 炽火龙鳞 - Blistering Scales
    410089, -- 先知先觉 - Prescience
    406732, -- 空间悖论 (self) - Spatial Paradox
    406789, -- 空间悖论 - Spatial Paradox
    445740, -- 纵焰 - Enkindle
    409895, -- 精神之花 - Spiritbloom (Reverberations, Chronowarden Hero Talent)
    409678, -- 時空庇護 - Chrono Ward
    1291636, -- 時空屏障 - Temporal Barrier
    410263, -- 炼狱祝福 - Inferno's Blessing
    410686, -- 共生绽放 - Symbiotic Bloom
    413984, -- 流沙 - Shifting Sands

    -- monk
    119611, -- 复苏之雾 - Renewing Mist
    124682, -- 氤氲之雾 - Enveloping Mist
    325209, -- 氤氲之息 - Enveloping Breath
    406139, -- 真气之茧 - Chi Cocoon from Yu'lon
    406220, -- 真气之茧 - Chi Cocoon from Chi-Ji
    450769, -- 和谐化身 - Aspect of Harmony
    450805, -- 净化之魂 - Purified Spirit
    467281, -- 金创药 - Healing Elixir
    115175, -- 抚慰之雾 - Soothing Mist
    1292922, -- 聚合 - Coalescence

    -- paladin
    53563, -- 圣光道标 - Beacon of Light
    223306, -- 赋予信仰 - Bestow Faith
    148039, -- 信仰屏障 - Barrier of Faith
    156910, -- 信仰道标 - Beacon of Faith
    200025, -- 美德道标 - Beacon of Virtue
    287280, -- 圣光闪烁 - Glimmer of Light
    156322, -- 永恒之火 - Eternal Flame
    431381, -- 晨光 - Dawnlight
    -- ⚠ NeeRgY's fork commented these four out as "removed in 12.0"; I could not confirm it
    -- either way (wowhead still serves the pages, and LibOpenRaid never tracked them at all).
    -- Kept, because the cost is asymmetric: this list only feeds includeSpellIDs, so a dead ID
    -- is inert -- it matches nothing and the icon-preview builder skips a nil texture -- while
    -- a missing live ID is a HoT that silently never shows. Verify with the macro in the
    -- r288 Revise note before deleting.
    388013, -- 阳春祝福 - Blessing of Spring
    388007, -- 仲夏祝福 - Blessing of Summer
    388010, -- 暮秋祝福 - Blessing of Autumn
    388011, -- 凛冬祝福 - Blessing of Winter
    200654, -- 提尔的拯救 - Tyr's Deliverance
    1244893, -- 救世主道标 - Beacon of the Savior
    1245369, -- 救世信標（吸收） - Beacon of the Savior (absorb)
    1241717, -- 純潔屏障 - Seraphic Barrier
    432496, -- 神聖堅盾 - Holy Bulwark (Holy Armaments 護盾型態)
    432502, -- 神聖武器 - Sacred Weapon (Holy Armaments 武器型態)

    -- priest
    -- ⚠ Same unresolved question as the seasonal blessings above, in the other direction: we
    -- had Renew commented out as 12.0-removed, NeeRgY's fork has it live. Re-enabled on the
    -- same asymmetry -- an inert ID costs nothing, a missing Holy Priest HoT is very visible.
    139, -- 恢復 - Renew
    200829, -- 恳求 - Plea (added in 12.0, Disc)
    41635, -- 愈合祷言 - Prayer of Mending
    17, -- 真言术：盾 - Power Word: Shield
    194384, -- 救赎 - Atonement
    77489, -- 圣光回响 - Echo of Light
    372847, -- 光明之泉恢复 - Blessed Bolt
    -- 443526, -- 慰藉预兆 - Premonition of Solace (removed in 12.0)
    1253593, -- 虚空之盾 - Void Shield
    1300009, -- 虛無之盾-開展視野 - Void Shield (Unfolding Vision)
    453846, -- 鳴響能量 - Resonant Energy

    -- shaman
    974, -- 大地之盾 - Earth Shield
    383648, -- 大地之盾（天赋） - Earth Shield
    61295, -- 激流 - Riptide
    382024, -- 大地生命武器 - Earthliving Weapon
    375986, -- 始源之潮 - Primordial Wave
    207400, -- 先祖活力 - Ancestral Vigor
    444490, -- 源水气泡 - Hydrobubble
    -- 73920, -- 治疗之雨 - Healing Rain
    -- 456366, -- 治疗之雨 - Healing Rain
}

-- fix from MiliUI: 永恆（WoW Forever）把客戶端認不得的正式服法術拿掉，預設版面的「治療者」才不會列一排
-- 「無效」。玩家自己各階的 ID 不用列：光環容器那邊從法術書補（F.ExpandSpellRanks），回春術 774／
-- 癒合 8936／恢復 139／真言術：盾 17 的第一階 ID 跟正式服相同，都在這張表裡。
-- 其餘的在永恆是不同的 ID（同名也是），上面那張表濾完就沒了，要另外列：每個法術列一個 ID，其餘各階從
-- 法術書補、施放與增益不同 ID 的由 F.ExpandSpellRanks 的同組表補。
-- ⚠ 在 foreverHealerSpells 加新的一條，既有的「治療者」不會自己拿到：Revise.lua 的 miliuiForeverHealers
-- 是一次性的，要連同那邊的標記一起處理。
local foreverHealerSpells
if Cell.isForever then
    local temp = {}
    for _, id in ipairs(spells) do
        if F.GetSpellInfo(id) then
            tinsert(temp, id)
        end
    end
    foreverHealerSpells = {}
    for _, id in ipairs({
        1240848, -- 癒合禱言 - Prayer of Mending
        1277462, -- 應變計畫 - Contingency Plan
        408120, -- 野性痊癒 - Wild Growth
        408521, -- 激流 - Riptide
        1310909, -- 聖光戒備 - Light's Vigil
        1328548, -- 聖光誓言 - Oath of Light
    }) do
        if F.GetSpellInfo(id) then
            tinsert(foreverHealerSpells, id)
            tinsert(temp, id)
        end
    end
    spells = temp
end

-- The default Healers spell list. Revise reads it to top up an EXISTING Healers indicator --
-- the template only reaches layouts created after a spell is added here, so without that pass
-- anyone who already had the indicator would never see it.
function I.GetDefaultHealerSpells()
    return spells
end

-- fix from MiliUI: only the Forever-only part of that list, nil anywhere else (Revise.lua)
function I.GetForeverHealerSpells()
    return foreverHealerSpells
end

-- The "Healers" indicator (icons, top-right, own HoTs/shields). ONE builder for both places
-- that create it: the layout template below (Cell.defaults.layout, slot builtIns + 1 -- so a
-- fresh install and every layout made from "Default layout" carry it) and `/cell healers`
-- (F.FirstRun, for players who deleted it and want it back). The template is the source of
-- truth; the first-run prompt no longer fires on its own, which was what made new layouts
-- come out without the row that "default" had.
function I.NewHealersIndicator(indicatorName)
    return {
        --! nameKey, not a translated name: the string in `name` is the fallback, and
        --! I.GetIndicatorName localizes the KEY at display time. That keeps the row in
        --! the player's own language after a client language change, and keeps an
        --! exported profile from carrying one language into another client.
        ["name"] = "Healers",
        ["nameKey"] = "Healers",
        ["indicatorName"] = indicatorName,
        ["type"] = "icons",
        ["enabled"] = true,
        ["position"] = {"TOPRIGHT", "button", "TOPRIGHT", 0, 3},
        ["frameLevel"] = 5,
        ["size"] = {17, 17},
        ["num"] = 5,
        ["numPerLine"] = 5,
        ["orientation"] = "right-to-left",
        ["spacing"] = {1, 1}, -- was {2, 2}; see the miliuiIconsSpacingOne migration in Revise.lua
        ["font"] = {
            -- stack: size 8, anchored TOP (+0, +5)
            {"Cell ".._G.DEFAULT, 8, "Outline", false, "TOP", 0, 5, {1, 1, 1}},
            -- duration: size 11, anchored CENTER (+0, 0)
            {"Cell ".._G.DEFAULT, 11, "Outline", false, "CENTER", 0, 0, {1, 1, 1}},
        },
        ["showStack"] = true,
        ["showDuration"] = 60, -- only under 60s (true = always, false = never)
        ["showAnimation"] = true,
        -- 發光 section: off is timing "none", the type starts on a real one
        ["glowOptions"] = {"Normal", {0.95, 0.95, 0.32, 1}},
        ["glowTiming"] = "none",
        ["auraType"] = "buff",
        ["castBy"] = "me",
        -- Copy, not the shared table: without this the layout entry aliases the module
        -- local, so editing the indicator's spell list would edit the defaults too.
        ["auras"] = F.Copy(spells),
    }
end

function F.FirstRun()
    local icons = "\n\n"
    for i, id in pairs(spells) do
        local icon = select(2, F.GetSpellInfo(id))
        if icon then
            icons = icons .. "|T"..icon..":0|t"
            if i % 11 == 0 then
                icons = icons .. "\n"
            end
        end
    end

    local popup = Cell.CreateConfirmPopup(Cell.frames.anchorFrame, 200, L["Would you like Cell to create a \"Healers\" indicator (icons)?"]..icons, function(self)
        local currentLayoutTable = Cell.vars.currentLayoutTable

        local last = #currentLayoutTable["indicators"]
        local indicatorName -- ⚠ was a global write (and read) -- addon code must not leak names
        if currentLayoutTable["indicators"][last]["type"] == "built-in" then
            indicatorName = "indicator1"
        else
            indicatorName = "indicator"..(tonumber(strmatch(currentLayoutTable["indicators"][last]["indicatorName"], "%d+"))+1)
        end

        tinsert(currentLayoutTable["indicators"], I.NewHealersIndicator(indicatorName))
        Cell.Fire("UpdateIndicators", Cell.vars.currentLayout, indicatorName, "create", currentLayoutTable["indicators"][last+1])
        F.ReloadIndicatorList()
    end)
    popup:SetPoint("TOPLEFT")
    popup:Show()
end

-------------------------------------------------
-- cleuAuras
-------------------------------------------------
-- local cleuAuras = {}

-- function I.UpdateCleuAuras(t)
--     -- reset
--     wipe(cleuAuras)
--     -- insert
--     for _, c in pairs(t) do
--         local icon = select(2, F.GetSpellInfo(c[1]))
--         cleuAuras[c[1]] = {c[2], icon}
--     end
-- end

-- function I.CheckCleuAura(id)
--     return cleuAuras[id]
-- end

-------------------------------------------------
-- targetedSpells
-------------------------------------------------
local targetedSpells = {
    -- Cataclysm -------------------
    -- 格瑞姆巴托
    451971, -- 熔岩之拳
    451224, -- 暗影烈焰笼罩
    451364, -- 残忍打击
    451261, -- 大地之箭
    449444, -- 熔火乱舞
    450100, -- 碾碎

    -- Mists of Pandaria -----------
    -- 青龙寺 - Temple of the Jade Serpent
    106823, -- 翔龙猛袭 - Serpent Strike
    106841, -- 青龙猛袭 - Jade Serpent Strike

    -- Legion ----------------------
    -- 群星庭院 - Court of Stars
    211473, -- 暗影鞭笞 - Shadow Slash
    -- 英灵殿 - Halls of Valor
    193092, -- 放血扫击 - Bloodletting Sweep
    193659, -- 邪炽冲刺 - Felblaze Rush
    192018, -- 光明之盾 - Shield of Light
    196838, -- 血之气息 - Scent of Blood

    -- Battle for Azeroth ----------
    -- 围攻伯拉勒斯
    454438, -- 艾泽里特炸药
    272571, -- 窒息之水
    257063, -- 盐渍飞弹
    256709, -- 钢刃之歌
    -- 暴富矿区！！
    263628, -- 充能护盾
    -- 麦卡贡行动
    1215411, -- 刺破
    291928, -- 巨力震击
    292264, -- 巨力震击
    285152, -- 索敌击飞

    -- Shadowlands -----------------
    -- 通灵战潮 - Necrotic Wake
    320788, -- 冻结之缚 - Frozen Binds
    320596, -- 深重呕吐 - Heaving Retch
    338606, -- 病态凝视 - Morbid Fixation
    343556, -- 病态凝视 - Morbid Fixation
    333479, -- 吐疫
    -- 奈萨里奥的巢穴 - Castle Nathria
    344496, -- 震荡爆发 - Reverberating Eruption
    -- 赎罪大厅 - Halls of Atonement
    319941, -- 碎石之跃 - Stone Shattering Leap
    325535, -- 射击
    326829, -- 邪恶箭矢
    338003, -- 邪恶箭矢
    1235766, -- 致死打击
    1237071, -- 石拳
    322936, -- 粉碎砸击
    -- Mists of Tirna Scithe
    323057, -- 灵魂之箭
    321828, -- 拍手手
    322614, -- 心灵连接 - Mind Link
    463248, -- 排斥
    463217, -- 心能挥砍
    -- 彼界 - De Other Side
    320132, -- 暗影之怒 - Shadowfury
    332234, -- 挥发精油 - Essential Oil
    -- Spires of Ascenscion
    334053, -- 净化冲击波 - Purifying Blast
    317963, -- 知识烦扰 - Burden of Knowledge
    -- Sanguine Depths
    319713, -- 巨兽奔袭 - Juggernaut Rush
    -- 伤逝剧场 - Theater of Pain
    324079, -- 收割之镰 - Reaping Scythe
    333861, -- 回旋利刃 - Ricocheting Blade
    342675, -- 骨矛
    320644, -- 残酷连击
    323515, -- 仇恨打击
    1217138, -- 通灵箭
    -- Plaguefall
    -- 328429, -- 窒息勒压
    356924, -- 屠戮 - Carnage
    356666, -- 刺骨之寒 - Biting Cold
    -- 塔扎维什：琳彩天街
    352796, -- 代理打击
    357512, -- 狂暴冲锋
    347903, -- 垃圾邮件
    354297, -- 凌光箭
    353836, -- 凌光箭
    1240912, -- 穿刺
    350916, -- 安保猛击
    350101, -- 诅咒锁链
    355477, -- 强力脚踢
    -- 塔扎维什：索·莉亚的宏图
    355225, -- 水箭
    356843, -- 盐渍飞弹

    -- Dragonflight ----------------
    -- 化身巨龙牢窟 - Vault of the Incarnates
    375870, -- 致死石爪 - Mortal Stoneclaws
    395906, -- 电化之颌 - Electrified Jaws
    372158, -- 破甲一击 - Sundering Strike
    372056, -- 碾压 - Crush
    375580, -- 西风猛击 - Zephyr Slam
    376276, -- 震荡猛击 - Concussive Slam
    -- 亚贝鲁斯，焰影熔炉 - Aberrus, the Shadowed Crucible
    401022, -- 灾祸掠击 - Calamitous Strike
    407790, -- 身影碎离 - Sunder Shadow
    -- 阿梅达希尔，梦境之愿 - Amirdrassil, the Dream's Hope
    418637, -- 狂怒冲锋 - Furious Charge
    -- 红玉新生法池 - Ruby Life Pools
    372858, -- 灼热打击 - Searing Blows
    381512, -- 风暴猛击 - Stormslam
    -- 奈萨鲁斯 - Neltharus
    374533, -- 炽热挥舞 - Heated Swings
    377018, -- 熔火真金 - Molten Gold
    -- 蕨皮山谷 - Brackenhid Hollow
    381444, -- 野蛮冲撞 - Savage Charge
    373912, -- 腐朽打击 - Decaystrike
    -- 碧蓝魔馆 - Azure Vault
    374789, -- 注能打击 - Infused Strike
    372222, -- 奥术顺劈 - Arcane Cleave
    384978, -- 巨龙打击 - Dragon Strike
    391136, -- 肩部猛击 - Shoulder Slam
    -- 诺库德阻击战 - The Nokhud Offensive
    376827, -- 传导打击 - Conductive Strike
    376829, -- 雷霆打击 - Thunder Strike
    375937, -- 撕裂猛击 - Rending Strike
    375929, -- 野蛮打击 - Savage Strike
    376644, -- 钢铁之矛 - Iron Spear
    376865, -- 静电之矛 - Static Spear
    382836, -- 残杀 - Brutalize

    -- The War Within --------------
    -- 圣焰隐修院
    424420, -- 余烬冲击
    424414, -- 贯穿护甲
    427583, -- 忏悔
    447270, -- 掷矛
    448515, -- 神圣审判
    424421, -- 火球术
    444743, -- 连珠火球
    427357, -- 神圣惩击
    462859, -- 随意射击
    -- 艾拉-卡拉，回响之城
    439506, -- 钻地冲击
    434786, -- 蛛网箭
    438471, -- 贪食撕咬
    -- 矶石宝库
    429545, -- 噤声齿轮
    424888, -- 震地猛击
    459210, -- 暗影爪击
    428711, -- 火成岩锤
    -- 破晨号
    431491, -- 污邪斩击
    451119, -- 深渊轰击
    431303, -- 暗夜箭
    431333, -- 折磨射线
    451107, -- 迸发虫茧
    -- 尼鲁巴尔王宫
    459524, -- 致命之箭
    -- 暗焰裂口
    421277, -- 暗焰之锄
    427011, -- 暗影冲击
    422245, -- 穿岩凿
    422116, -- 鲁莽冲锋
    -- 燧酿酒庄
    432229, -- 醉酿投
    439031, -- 干杯勾拳
    436592, -- 点钞大炮
    440134, -- 蜂蜜料汁
    -- 驭雷栖巢
    445457, -- 湮灭波
    430109, -- 闪电箭
    430238, -- 虚空箭
    474031, -- 虚空碾压
    430805, -- 弧形虚空
    -- 水闸行动
    1213805, -- 射钉枪
    465595, -- 闪电箭
    468631, -- 鱼叉
    459779, -- 滚桶冲锋
    459799, -- 重击
    473690, -- 动能胶质炸药
    473351, -- 电气重碾
    469478, -- 淤泥之爪
    466190, -- 雷霆重拳
    1214468, -- 特技射击
    -- 奥尔达尼生态圆顶
    1229474, -- 啃噬
    1235368, -- 奥术猛袭
    1229510, -- 弧光震击
    1222815, -- 奥术箭
    1221483, -- 电弧能量
    1219482, -- 裂隙利爪
    1226111, -- 不稳定的喷发
}

function I.GetDefaultTargetedSpellsList()
    -- fix from MiliUI: 永恆（WoW Forever）沒有這些正式服地城法術，給空清單（不然設定頁一排「無效」）
    if Cell.isForever then return {} end
    return targetedSpells
end

function I.GetDefaultTargetedSpellsGlow()
    return {"Pixel", {0.95,0.95,0.32,1}, 9, 0.25, 8, 2}
end

-------------------------------------------------
-- Actions
-------------------------------------------------
local actions = {
    {
        6262, -- 治疗石 - Healthstone
        {"A", {0.4, 1, 0}},
    },
    {
        1234768, -- 銀月治療藥水 - Silvermoon Health Potion
        {"A", {1, 0.1, 0.1}},
    },
    {
        1236616, -- 潛能聖水 - Light's Potential
        {"C3", {1, 1, 0}},
    },
    {
        1295247, -- 濃縮版銀月城生命藥水 - Concentrated Silvermoon Health Potion
        {"A", {1, 0.1, 0.1}},
    },
    {
        1236648, -- 光融法力藥水 - Lightfused Mana Potion
        {"D", {0.2, 0.55, 1}},
    },
    {
        1263074, -- 阿曼尼萃取物 - Amani Extract
        {"A", {1, 0.4, 0.4}},
    },
    {
        1239479, -- 吞噬夢境藥水 - Potion of Devoured Dreams
        {"D", {0.6, 0.3, 1}},
    },
    {
        1236590, -- 基礎活力藥水 - Basic Rejuvenation Potion
        {"B", {0.3, 1, 0.75}},
    },
    {
        1295132, -- 流光藥劑 - Liquid Luster
        {"C3", {0.3, 0.85, 1}},
    },
    {
        1236998, -- 猛烈捨棄藥劑 - Draught of Rampant Abandon
        {"C3", {0.6, 0.2667, 1}},
    },
    {
        1262857, -- 強效治療藥水 - Potent Healing Potion
        {"A", {1, 0.1, 0.1}},
    },
    {
        1236994, -- 魯莽藥水 - Potion of Recklessness
        {"C3", {0.85, 0.35, 1}},
    },
}
-- ⚠ Seasonal. These are the CAST spell IDs, not item IDs -- the indicator watches the cast, so
-- an item ID here silently tracks nothing. Cross-check against Ayije_CDM/Modules/Racials.lua,
-- which carries the itemID/spellID pairs for the same consumables.
-- Midnight replaced TWW's 431416 (Algari Healing Potion) / 431932 (Tempered Potion).
-- The concentrated tier is a SEPARATE cast ID, not another rank of 1234768, so both have to be
-- listed: items 271883/271884 -> spell 1295247, items 241304/241305 -> spell 1234768.
--
-- Crafting quality does NOT change the cast id -- R1/R2/R3 of one potion share it (241304 and
-- 241305 both cast 1234768). A different NAME is what means a different id.
--
-- Colours are grouped by what the consumable does, so a glance at the animation tells you
-- which kind it was without reading the icon:
--   red      restores health          1234768 1295247 1262857, paler red 1263074 (HoT)
--   blue     restores mana            1236648, violet 1239479 (channelled, defenceless)
--   teal     restores both            1236590
--   yellow   Light's Potential        1236616
--   purple/magenta stat buffs         1236998 primary, 1236994 secondary, 1295132 versatility
--   green    Healthstone              6262
-- To confirm any id in game: Cell options -> Indicators -> Actions -> Debug Mode, then drink.


function I.GetDefaultActions()
    -- fix from MiliUI: 永恆（WoW Forever）沒有這些正式服藥水（會顯示成「?」圖示），預設空清單
    if Cell.isForever then return {} end
    return actions
end

function I.ConvertActions(db)
    local temp = {}
    for _, t in pairs(db) do
        temp[t[1]] = t[2]
    end
    return temp
end

-------------------------------------------------
-- crowdControls
-------------------------------------------------
local crowdControls = { -- true: track by name, false: track by id
    ["DEATHKNIGHT"] = {
        [47476] = true, -- 绞袭 - Strangulate (PVP)
        [91800] = true, -- 撕扯 - Gnaw
        [207167] = true, -- 致盲冰雨 - Blinding Sleet
        [210128] = true, -- 复苏 - Reanimation
        [221562] = true, -- 窒息 - Asphyxiate
        [287254] = false, -- 寒冬死神 - Dead of Winter
        [377048] = true, -- 绝对零度 - Absolute Zero
    },

    ["DEMONHUNTER"] = {
        [179057] = true, -- 混乱新星 - Chaos Nova
        [205630] = true, -- 伊利丹之握 - Illidan's Grasp
        [204490] = true, -- 沉默咒符 - Sigil of Silence
        [207684] = true, -- 悲苦咒符 - Sigil of Misery
        [211881] = true, -- 邪能爆发 - Fel Eruption
        [217832] = true, -- 禁锢 - Imprison
        -- [213491] = true, -- 恶魔践踏
    },

    ["DRUID"] = {
        [99] = true, -- 夺魂咆哮 - Incapacitating Roar
        [2637] = true, -- 休眠 - Hibernate
        [5211] = true, -- 蛮力猛击 - Mighty Bash
        [22570] = true, -- 割碎 - Maim
        [33786] = true, -- 旋风 - Cyclone
        [81261] = true, -- 日光术 - Solar Beam
        [127797] = true, -- 乌索尔旋风 - Ursol's Vortex
        [163505] = false, -- 斜掠 - Rake
        [209749] = true, -- 精灵虫群 - Faerie Swarm
        [202244] = true, -- 蛮力冲锋 - Overrun
        [410065] = false, -- 活性树脂 - Reactive Resin
    },

    ["EVOKER"] = {
        [360806] = true, -- 梦游 - Sleep Walk
        [372245] = true, -- 天空霸主 - Terror of the Skies
        [408544] = true, -- 震地猛击 - Seismic Slam
    },

    ["HUNTER"] = {
        [1513] = true, -- 恐吓野兽 - Scare Beast
        [3355] = true, -- 冰冻陷阱 - Freezing Trap
        [24394] = true, -- 胁迫 - Intimidation
        [117526] = true, -- 束缚射击 - Binding Shot
        [213691] = true, -- 驱散射击 - Scatter Shot
        [357021] = false, -- 连续震荡 - Consecutive Concussion
        [407032] = true, -- 粘稠焦油炸弹 - Sticky Tar Bomb
    },

    ["MAGE"] = {
        [118] = true, -- 变形术 - Polymorph
        [31661] = true, -- 龙息术 - Dragon's Breath
        [82691] = true, -- 冰霜之环 - Ring of Frost
        [383121] = true, -- 群体变形 - Mass Polymorph
        [389831] = false, -- 积雪 - Snowdrift
    },

    ["MONK"] = {
        [115078] = true, -- 分筋错骨 - Paralysis
        [119381] = true, -- 扫堂腿 - Leg Sweep
        [198909] = true, -- 赤精之歌 - Song of Chi-Ji
        [202274] = true, -- 热酿 - Hot Trub
        [202346] = true, -- 醉上加醉 - Double Barrel
        [233759] = true, -- 抓钩武器 - Grapple Weapon (PVP)
    },

    ["PALADIN"] = {
        [853] = true, -- 制裁之锤 - Hammer of Justice
        [10326] = true, -- 超度邪恶 - Turn Evil
        [20066] = true, -- 忏悔 - Repentance
        [105421] = true, -- 盲目之光 - Blinding Light
        [234299] = true, -- 制裁之拳 - Fist of Justice
        [255941] = false, -- 灰烬觉醒 - Wake of Ashes
    },

    ["PRIEST"] = {
        [605] = true, -- 精神控制 - Mind Control
        [8122] = true, -- 心灵尖啸 - Psychic Scream
        [9484] = true, -- 束缚亡灵 - Shackle Undead
        [15487] = true, -- 沉默 - Silence
        [64044] = true, -- 心灵惊骇 - Psychic Horror
        [88625] = true, -- 圣言术-罚 - Holy Word: Chastise
        -- [226943] = true, -- 心灵炸弹
    },

    ["ROGUE"] = {
        [408] = true, -- 肾击 - Kidney Shot
        [1776] = true, -- 凿击 - Gouge
        [1833] = true, -- 偷袭 - Cheap Shot
        [2094] = true, -- 致盲 - Blind
        [6770] = true, -- 闷棍 - Sap
        [207777] = true, -- 卸除武装 - Dismantle (PVP)
        [212183] = true, -- 烟雾弹 - Smoke Bomb
    },

    ["SHAMAN"] = {
        [51514] = true, -- 妖术 - Hex
        [77505] = true, -- 地震术 - Earthquake
        [118345] = true, -- 粉碎 - Pulverize
        [118905] = true, -- 静电充能 - Static Charge
        [197214] = true, -- 裂地术 - Sundering
        [305485] = true, -- 闪电磁索 - Lightning Lasso
    },

    ["WARLOCK"] = {
        [710] = true, -- 放逐术 - Banish
        [5484] = true, -- 恐惧嚎叫 - Howl of Terror
        [5782] = true, -- 恐惧 - Fear
        [6358] = true, -- 诱惑 - Seduction
        [6789] = true, -- 死亡缠绕 - Mortal Coil
        [22703] = true, -- 地狱火觉醒 - Infernal Awakening
        [30283] = true, -- 暗影之怒 - Shadowfury
        [89766] = true, -- 巨斧投掷 - Axe Toss
        [196364] = false, -- 痛苦无常 - Unstable Affliction
        [213688] = true, -- 邪能顺劈 - Fel Cleave
    },

    ["WARRIOR"] = {
        [5246] = true, -- 破胆怒吼 - Intimidating Shout
        [132168] = true, -- 震荡波 - Shockwave
        [132169] = true, -- 风暴之锤 - Storm Bolt
        [236077] = true, -- 缴械 - Disarm (PVP)
    },

    ["UNCATEGORIZED"] = {
        [20549] = true, -- 战争践踏 - War Stomp
        [107079] = true, -- 震山掌 - Quaking Palm
        [255723] = true, -- 蛮牛冲撞 - Bull Rush
        [287712] = true, -- 强力一击 - Haymaker
    }
}

function I.GetCrowdControls()
    return crowdControls
end

local builtInCrowdControls = {}
local customCrowdControls = {}

function I.UpdateCrowdControls(t)
    -- user disabled
    wipe(builtInCrowdControls)
    for class, spells in pairs(crowdControls) do
        for id, trackByName in pairs(spells) do
            if not t["disabled"][id] then -- not disabled
                if trackByName then
                    local name = F.GetSpellInfo(id)
                    if name then
                        builtInCrowdControls[name] = true
                    end
                else
                    builtInCrowdControls[id] = true
                end
            end
        end
    end

    -- user created
    wipe(customCrowdControls)
    for _, id in pairs(t["custom"]) do
        local name = F.GetSpellInfo(id)
        if name then
            customCrowdControls[name] = true
        end
    end
end

function I.IsCrowdControls(name, id)
    if not F.IsValueNonSecret(name) or not F.IsValueNonSecret(id) then return end
    return builtInCrowdControls[name] or builtInCrowdControls[id] or customCrowdControls[name]
end
