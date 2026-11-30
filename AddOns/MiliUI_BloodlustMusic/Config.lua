local addonName, ns = ...

----------------------------------------------------------------------
-- Localization (shared across all files)
----------------------------------------------------------------------
ns.L = LibStub("AceLocale-3.0"):GetLocale("MiliUI_BloodlustMusic")

ns.VERSION      = C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"
ns.PREFIX_COLOR = "|cff00FFFF"

-- 設定分頁的 callback 派送用（Libs/Callbacks.lua 的 xpcall 處理器）。
-- 訂閱者之間不能連坐，但也不能變成黑洞——照常轉給全域 errorhandler。
function ns.ReportError(err)
    local handler = geterrorhandler()
    if handler then handler(err) end
end

----------------------------------------------------------------------
-- Secret value helpers (12.1)
--
-- Since 12.1 nearly everything in an aura payload is a "secret value"
-- while auras are restricted (combat, encounters, M+, rated PvP).
-- Tainted (addon) code may store and pass secrets around, but any of the
-- following is an immediate Lua error:
--     arithmetic  •  comparison (==, <)  •  #length  •  table indexing
--     •  boolean test on a secret *boolean*
-- Every value we read out of an aura goes through these helpers first.
----------------------------------------------------------------------
local issecretvalue  = _G.issecretvalue
local canaccessvalue = _G.canaccessvalue
local issecrettable  = _G.issecrettable
local canaccesstable = _G.canaccesstable

-- True when `v` can be compared / measured / iterated safely.
local function Readable(v)
    if issecretvalue and issecretvalue(v) then return false end
    if canaccessvalue and not canaccessvalue(v) then return false end
    if type(v) == "table" then
        if issecrettable and issecrettable(v) then return false end
        if canaccesstable and not canaccesstable(v) then return false end
    end
    return true
end

-- Boolean test on a possibly-secret boolean is fatal, so route it here.
local function SafeBool(v, fallback)
    if not Readable(v) then return fallback end
    return not not v
end

-- Numbers we intend to do arithmetic / comparisons with.
local function SafeNumber(v, fallback)
    if not Readable(v) then return fallback end
    if type(v) ~= "number" then return fallback end
    return v
end

-- Anything else (names, icons, instance IDs). Secret or nil → fallback.
local function SafeValue(v, fallback)
    if not Readable(v) then return fallback end
    if v == nil then return fallback end
    return v
end

ns.Readable   = Readable
ns.SafeBool   = SafeBool
ns.SafeNumber = SafeNumber
ns.SafeValue  = SafeValue

----------------------------------------------------------------------
-- Lust spell ID lists
----------------------------------------------------------------------

-- BUFF IDs: the actual haste effect (~40s duration)
ns.LUST_BUFFS = {
    2825,    -- Bloodlust            (Shaman)
    32182,   -- Heroism              (Shaman)
    80353,   -- Time Warp            (Mage)
    264667,  -- Primal Rage          (Hunter pet)
    390386,  -- Fury of the Aspects  (Evoker)
    466904,  -- Harrier's Cry        (Hunter - Marksmanship)
    -- Drums (Leatherworking consumables, 15% haste)
    1243972, -- Void Touched Drums        (MidNight)
    444257,  -- Thunderous Drums          (TWW)
    381301,  -- Feral Hide Drums          (Dragonflight)
    309658,  -- Drums of Deathly Ferocity (Shadowlands)
    292686,  -- Mallet of Thunderous Skins(BfA)
}

-- DEBUFF IDs: exhaustion lockout (~10 min)
ns.LUST_DEBUFFS = {
    57723,   -- Exhaustion             (Heroism / Drums)
    57724,   -- Sated                  (Bloodlust)
    80354,   -- Temporal Displacement  (Time Warp)
    95809,   -- Insanity               (Hunter pet / Ancient Hysteria)
    390435,  -- Exhaustion             (Fury of the Aspects – Evoker)
    264689,  -- Fatigued               (Primal Rage / Drums)
}

-- Class → lust-caster mapping (used by Reminder to resolve player spell)
ns.LUST_CLASS_SPELLS = {
    { classID = "SHAMAN", spellID = 2825,   altSpellID = 32182 },  -- Bloodlust / Heroism
    { classID = "MAGE",   spellID = 80353  },                       -- Time Warp
    { classID = "EVOKER", spellID = 390386 },                       -- Fury of the Aspects
    { classID = "HUNTER", spellID = 264667, altSpellID = 466904 },  -- Primal Rage / Harrier's Cry
}

-- Debuff lasts 600s; remaining > this means the cast is recent enough to
-- still be inside the 40s buff window (login/reload-safe replay suppression).
ns.LUST_DEBUFF_FRESH_THRESHOLD = 540

----------------------------------------------------------------------
-- Music configuration
----------------------------------------------------------------------
ns.MUSIC_FILES = {
    { name = "Power of the Horde", path = "Interface\\AddOns\\MiliUI_BloodlustMusic\\Media\\power_of_the_horde.mp3" },
}
ns.MUSIC_DURATION     = 40
ns.MUSIC_MEDIA_PREFIX = "Interface\\AddOns\\MiliUI_BloodlustMusic\\Media\\"
ns.DEFAULT_CHANNEL    = "SFX"
ns.CHANNELS           = { "Master", "SFX", "Dialog" }

-- Sound engine boost values applied while lust music plays
ns.BOOST_NUM_CHANNELS = 128
ns.BOOST_CACHE_SIZE   = 134217728  -- 128 MB

----------------------------------------------------------------------
-- SavedVariables defaults
----------------------------------------------------------------------
ns.DB_DEFAULTS = {
    musicEnabled          = true,
    barEnabled            = true,
    playMode              = "random",   -- "random" | "sequential"
    channel               = ns.DEFAULT_CHANNEL,
    trackEnabled          = {},         -- [index] = true/false per built-in track
    customTracks          = {},         -- array of { name, enabled, path | lsm }（見 Music.lua）
    lastTrackIndex        = 0,
    barWidth              = 185,
    barHeight             = 10,
    barX                  = 0,
    barY                  = 300,
    reminderEnabled       = true,
    reminderSoundEnabled  = true,
    reminderSound         = 8457,
    reminderLustClassOnly = true,
    reminderDungeonPull   = true,
    reminderDebuffExpiry  = true,
    reminderDuration      = 5,
    reminderX             = 0,
    reminderY             = 360,
}

----------------------------------------------------------------------
-- Locale-aware font (used by both Music bar and Reminder text)
----------------------------------------------------------------------
-- 暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
ns.LOCALE_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

----------------------------------------------------------------------
-- Bar texture resolution: SharedMedia → DBM → fallback
----------------------------------------------------------------------
function ns.GetBarTexture()
    if C_AddOns.IsAddOnLoaded("SharedMedia") then
        return "Interface\\AddOns\\SharedMedia\\statusbar\\normTex"
    elseif C_AddOns.IsAddOnLoaded("DBM-StatusBarTimers") then
        return "Interface\\AddOns\\DBM-StatusBarTimers\\textures\\default.blp"
    end
    return "Interface\\Buttons\\WHITE8X8"
end

----------------------------------------------------------------------
-- Faction-based default lust name + icon (Alliance→Heroism, else Bloodlust)
----------------------------------------------------------------------
do
    local faction = UnitFactionGroup("player")
    if faction == "Alliance" then
        ns.DEFAULT_LUST_NAME = C_Spell.GetSpellName(32182) or "Heroism"
        ns.DEFAULT_LUST_ICON = "Interface\\Icons\\Ability_Shaman_Heroism"
    else
        ns.DEFAULT_LUST_NAME = C_Spell.GetSpellName(2825) or "Bloodlust"
        ns.DEFAULT_LUST_ICON = "Interface\\Icons\\Spell_Nature_Bloodlust"
    end
end
