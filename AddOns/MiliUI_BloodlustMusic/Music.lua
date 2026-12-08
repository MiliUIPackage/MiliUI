local addonName, ns = ...

----------------------------------------------------------------------
-- Imports from Config.lua
----------------------------------------------------------------------
local L                         = ns.L
local LUST_BUFFS                = ns.LUST_BUFFS
local LUST_DEBUFFS              = ns.LUST_DEBUFFS
local LUST_DEBUFF_FRESH_THRESHOLD = ns.LUST_DEBUFF_FRESH_THRESHOLD
local MUSIC_FILES               = ns.MUSIC_FILES
local MUSIC_DURATION            = ns.MUSIC_DURATION
local MUSIC_MEDIA_PREFIX        = ns.MUSIC_MEDIA_PREFIX
local DEFAULT_CHANNEL           = ns.DEFAULT_CHANNEL
local BOOST_NUM_CHANNELS        = ns.BOOST_NUM_CHANNELS
local BOOST_CACHE_SIZE          = ns.BOOST_CACHE_SIZE
local DB_DEFAULTS               = ns.DB_DEFAULTS
local DEFAULT_LUST_NAME         = ns.DEFAULT_LUST_NAME
local DEFAULT_LUST_ICON         = ns.DEFAULT_LUST_ICON
local Readable                  = ns.Readable
local SafeBool                  = ns.SafeBool
local SafeNumber                = ns.SafeNumber
local SafeValue                 = ns.SafeValue

----------------------------------------------------------------------
-- Debug
----------------------------------------------------------------------
local debugMode = false

local function DebugPrint(...)
    if debugMode then
        print("|cffff8800[BLM Debug]|r", ...)
    end
end
ns.DebugPrint = DebugPrint

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local db
local lastPlayTime          = 0
local activeLustSpellID     = nil
local activeLustExpiration  = nil
local activeLustDuration    = nil
local lustDetected          = false
local trackedDebuffInstanceID = nil
local barFrame, barStatusBar, barIcon, barText, barTimeText, barSpark
local barTestTimer          = nil
local testBarShowing        = false
local isInEditMode          = false

----------------------------------------------------------------------
-- 自訂曲目的路徑（同 MiliUI_CooldownManager 的自訂語音）
--
-- 一筆自訂曲目是下面兩種之一：
--   path  Interface 之後的相對路徑（放插件資料夾外，更新插件才不會被洗掉）
--   lsm   LibSharedMedia 的音效名：播放當下才查，提供它的插件沒啟用就跳過
----------------------------------------------------------------------
local TRACK_ROOT           = "Interface\\"
local MUSIC_MEDIA_RELATIVE = (MUSIC_MEDIA_PREFIX:gsub("^Interface\\", ""))

-- 舊存檔的 filename（Media 資料夾裡的檔名）→ path。換完指向同一個檔：字串跟舊版拼出來的
-- 一字不差，所以這裡不做正規化。沒取名字的舊曲目原本顯示檔名，補進 name 才不會變成顯示整段路徑。
-- filename 清掉就是「換過了」的記號，重跑不會重複加前綴
local function MigrateCustomTracks(sv)
    if type(sv.customTracks) ~= "table" then return end
    for _, t in ipairs(sv.customTracks) do
        if type(t) == "table" and type(t.filename) == "string" then
            if t.filename ~= "" then
                if not t.path then t.path = MUSIC_MEDIA_RELATIVE .. t.filename end
                if not t.name or t.name == "" then t.name = t.filename end
            end
            t.filename = nil
        end
    end
end

-- 玩家填的路徑 → Interface 之後的相對路徑（反斜線、去掉頭尾空白與開頭的 Interface\）。
-- 整段絕對路徑（…\_retail_\Interface\…）一樣只留 Interface 之後那截。
-- 只填檔名＝舊用法，照舊找 Media 資料夾。只收 .ogg／.mp3（PlaySoundFile 只播這兩種）。
-- 不合法回 nil, 原因（"empty"｜"ext"）
local function NormalizeTrackPath(input)
    if type(input) ~= "string" then return nil, "empty" end
    local p = input:gsub("^%s+", ""):gsub("%s+$", "")
    p = p:gsub("^[\"']+", ""):gsub("[\"']+$", "")       -- 從檔案總管複製時常帶引號
    p = p:gsub("/", "\\"):gsub("\\+", "\\")
    local low = "\\" .. p:lower()
    local _, cut = low:find("\\interface\\", 1, true)
    if cut then p = p:sub(cut) end                       -- low 前面多墊了一個反斜線：cut 剛好是 p 裡的下一個字
    p = p:gsub("^\\+", "")
    if p == "" then return nil, "empty" end
    local ext = (p:match("%.([^.\\]+)$") or ""):lower()
    if ext ~= "ogg" and ext ~= "mp3" then return nil, "ext" end
    if not p:find("\\", 1, true) then p = MUSIC_MEDIA_RELATIVE .. p end
    return p
end

-- 一筆自訂曲目此刻要播的路徑（LSM 可能回檔案編號）；播不了回 nil
local function CustomTrackPath(t)
    if t.lsm then
        local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
        if not lsm then return nil end
        local ok, path = pcall(lsm.Fetch, lsm, "sound", t.lsm, true)
        return ok and path or nil
    end
    if t.path and t.path ~= "" then return TRACK_ROOT .. t.path end
    return nil
end

local function TrackDisplayName(t)
    if t.name and t.name ~= "" then return t.name end
    return t.lsm or t.path or "?"
end

----------------------------------------------------------------------
-- DB init
----------------------------------------------------------------------
local function InitDB()
    if not MiliUI_BloodlustMusic_DB then MiliUI_BloodlustMusic_DB = {} end
    db = MiliUI_BloodlustMusic_DB

    for k, v in pairs(DB_DEFAULTS) do
        if db[k] == nil then
            if type(v) == "table" then
                db[k] = {}
                for kk, vv in pairs(v) do db[k][kk] = vv end
            else
                db[k] = v
            end
        end
    end

    for i = 1, #MUSIC_FILES do
        if db.trackEnabled[i] == nil then
            db.trackEnabled[i] = true
        end
    end

    MigrateCustomTracks(db)
end
ns.InitDB = InitDB
ns.GetDB  = function() return db end

----------------------------------------------------------------------
-- Track list builders (built-in + custom)
----------------------------------------------------------------------
local function BuildAllTracks()
    local all = {}
    for i, t in ipairs(MUSIC_FILES) do
        all[#all + 1] = {
            source  = "builtin",
            index   = i,
            name    = t.name,
            path    = t.path,
            enabled = db.trackEnabled[i] ~= false,
        }
    end
    if db.customTracks then
        for i, t in ipairs(db.customTracks) do
            all[#all + 1] = {
                source  = "custom",
                index   = i,
                name    = TrackDisplayName(t),
                path    = CustomTrackPath(t),
                lsm     = t.lsm,
                enabled = t.enabled ~= false,
            }
        end
    end
    return all
end

local function GetEnabledTracks()
    local tracks = {}
    for _, t in ipairs(BuildAllTracks()) do
        if t.enabled and t.path then
            tracks[#tracks + 1] = t
        end
    end
    return tracks
end

----------------------------------------------------------------------
-- SoundSession: shared save/mute/boost/play/restore lifecycle.
-- Used for both main lust playback and settings preview, removing the
-- ~80 lines of parallel state that existed before.
----------------------------------------------------------------------
local END_WATCH_INTERVAL = 0.5

-- 這支 handle 的聲音播完了嗎。讀不到一律當還在播（最壞就是照舊等到 duration 才還原音量）
local function SoundEnded(handle)
    if not (C_Sound and C_Sound.IsPlaying) then return false end
    local ok, playing = pcall(C_Sound.IsPlaying, handle)
    return ok and Readable(playing) and playing == false
end

----------------------------------------------------------------------
-- 播放期間改動的音效 CVar（靜音音樂／環境音、加大聲道數與快取）
--
-- CVar 會寫進 Config.wtf：播放中 /reload、登出、斷線或當機，沒走到還原就會永久留在我們的值。
-- 所以「要還原成什麼」在改動的當下就寫進存檔 db.pendingSoundRestore（整張表只有帳號層，
-- 沒有設定檔切換／重設），還原完清掉；登入時還留著＝上次沒還原，補還原一次。
--
-- 兩個 session（正式播放與設定頁試聽）可能重疊：改動只做一次，第一個開始時記原值、
-- 最後一個結束時還原。後來的 session 不重記，存檔裡永遠是玩家真正的原值。
--
-- 只還原「目前仍是我們設下的值」的欄位：玩家中途或兩次登入之間自己改了，就尊重玩家的值。
-- 欄位缺席＝原本就是 0（只有非 0 才記，避免把先前靜音的狀態鎖存），不動。
----------------------------------------------------------------------
local SOUND_CVARS = {
    { key = "music",    cvar = "Sound_MusicVolume",         ours = 0 },
    { key = "ambience", cvar = "Sound_AmbienceVolume",      ours = 0 },
    { key = "channels", cvar = "Sound_NumChannels",         ours = BOOST_NUM_CHANNELS },
    { key = "cache",    cvar = "Sound_MaxCacheSizeInBytes", ours = BOOST_CACHE_SIZE },
}

local overrideHolders = 0     -- 目前握著改動的 session 數
local overrideSaved   = nil   -- 本次改動前的原值（存檔的記憶體副本，db 不在時也還原得了）

-- 照 saved 還原：只動有記、而且目前仍是我們的值的欄位
local function RestoreSoundCVars(saved)
    if type(saved) ~= "table" then return end
    for _, c in ipairs(SOUND_CVARS) do
        local orig = tonumber(saved[c.key])
        if orig and tonumber(GetCVar(c.cvar)) == c.ours then
            SetCVar(c.cvar, orig)
        end
    end
end

-- 上次沒走到還原（reload／登出／斷線／當機）留下的待還原值：補還原並清掉。
-- 只在沒有 session 握著改動時做；登入時與每次開始改動前都會叫
local function RecoverPendingSound()
    if overrideHolders > 0 or not db then return end
    local pending = db.pendingSoundRestore
    if pending == nil then return end
    db.pendingSoundRestore = nil
    RestoreSoundCVars(pending)
end

local function AcquireSoundOverride()
    if overrideHolders > 0 then          -- 已經改過了：只多算一個，不重記原值
        overrideHolders = overrideHolders + 1
        return
    end

    -- 登入時已補還原過；這裡再叫一次是保險：遺留值還在就先還原，
    -- 才不會把上次留下的 0／BOOST 當成原值記下
    RecoverPendingSound()
    overrideHolders = 1

    local saved = {}
    local curMusic    = tonumber(GetCVar("Sound_MusicVolume")) or 0
    local curAmbience = tonumber(GetCVar("Sound_AmbienceVolume")) or 0
    if curMusic    > 0 then saved.music    = curMusic    end
    if curAmbience > 0 then saved.ambience = curAmbience end
    saved.channels = tonumber(GetCVar("Sound_NumChannels")) or 64
    saved.cache    = tonumber(GetCVar("Sound_MaxCacheSizeInBytes")) or 0

    overrideSaved = saved
    if db then
        local copy = {}
        for k, v in pairs(saved) do copy[k] = v end
        db.pendingSoundRestore = copy   -- 先寫存檔再改 CVar
    end

    SetCVar("Sound_MusicVolume",    0)
    SetCVar("Sound_AmbienceVolume", 0)
    SetCVar("Sound_NumChannels",       BOOST_NUM_CHANNELS)
    SetCVar("Sound_MaxCacheSizeInBytes", BOOST_CACHE_SIZE)
end

local function ReleaseSoundOverride()
    if overrideHolders <= 0 then return end
    overrideHolders = overrideHolders - 1
    if overrideHolders > 0 then return end
    RestoreSoundCVars(overrideSaved)
    overrideSaved = nil
    if db then db.pendingSoundRestore = nil end
end

local function NewSoundSession()
    local self = {
        handle           = nil,
        holdsOverride    = false,   -- 這個 session 有沒有握著音效 CVar 的改動
        restoreTimer     = nil,
        endWatcher       = nil,
    }

    function self:Stop()
        if self.handle then
            StopSound(self.handle)
            self.handle = nil
        end
        if self.holdsOverride then
            self.holdsOverride = false
            ReleaseSoundOverride()
        end
        if self.restoreTimer then
            self.restoreTimer:Cancel()
            self.restoreTimer = nil
        end
        if self.endWatcher then
            self.endWatcher:Cancel()
            self.endWatcher = nil
        end
    end

    -- watchEnd：聲音可能比 duration 短（LSM 裡多半是一兩秒的音效）⇒ 播完就還原音量，
    -- 不然遊戲音樂會白白靜音到 duration 結束。onEnded 只在這種提早結束時呼叫。
    -- 內建與路徑曲目不開這個，維持固定 duration
    function self:Play(path, channel, duration, watchEnd, onEnded)
        self:Stop()

        AcquireSoundOverride()
        self.holdsOverride = true

        local ok, handle = PlaySoundFile(path, channel)
        if not ok then
            self:Stop()  -- restore immediately, don't leave audio muted
            return false
        end
        self.handle = handle
        self.restoreTimer = C_Timer.NewTimer(duration, function() self:Stop() end)
        if watchEnd and handle then
            self.endWatcher = C_Timer.NewTicker(END_WATCH_INTERVAL, function()
                if SoundEnded(handle) then
                    self.handle = nil   -- 已經停了，不必 StopSound
                    self:Stop()
                    if onEnded then onEnded() end
                end
            end)
        end
        return true
    end

    function self:IsPlaying() return self.handle ~= nil end

    return self
end

local mainSession    = NewSoundSession()
local previewSession = NewSoundSession()

----------------------------------------------------------------------
-- Main playback
----------------------------------------------------------------------
local function StopMusic()
    mainSession:Stop()
    lastPlayTime = 0
end

local function PlayLustMusic()
    if not db.musicEnabled then return end

    -- 40s hard cooldown prevents double-fire (and double volume save).
    -- Set the timestamp before attempting to play, so a failed attempt
    -- doesn't let the next UNIT_AURA retry-spam us.
    local currentTime = GetTime()
    if (currentTime - lastPlayTime) < 40 then return end
    lastPlayTime = currentTime
    if mainSession:IsPlaying() then return end

    local tracks = GetEnabledTracks()
    if #tracks == 0 then return end

    local track
    if db.playMode == "random" then
        track = tracks[math.random(#tracks)]
    else
        local nextPos = (db.lastTrackIndex or 0) + 1
        if nextPos > #tracks or nextPos < 1 then nextPos = 1 end
        track = tracks[nextPos]
        db.lastTrackIndex = nextPos
    end

    if mainSession:Play(track.path, db.channel or DEFAULT_CHANNEL, MUSIC_DURATION, track.lsm ~= nil) then
        print(string.format(L["MSG_MUSIC_PLAYING"], track.name))
    end
end

----------------------------------------------------------------------
-- Preview (settings panel)
----------------------------------------------------------------------
local function StopPreview()
    previewSession:Stop()
end

local function PreviewTrack(source, index, onEnded)
    local path, name, isLSM
    if source == "builtin" then
        local t = MUSIC_FILES[index]
        if t then path, name = t.path, t.name end
    elseif source == "custom" then
        local t = db and db.customTracks and db.customTracks[index]
        if t then
            path, name = CustomTrackPath(t), TrackDisplayName(t)
            isLSM = t.lsm ~= nil
        end
    end
    if not path or path == "" then return false end

    local channel = (db and db.channel) or DEFAULT_CHANNEL
    if previewSession:Play(path, channel, MUSIC_DURATION, isLSM, onEnded) then
        return true, name
    end
    return false, name
end

----------------------------------------------------------------------
-- Countdown bar (DBT-style: text above bar, icon outside-left)
----------------------------------------------------------------------
local barFont    = ns.LOCALE_FONT
local barTexture = ns.GetBarTexture()

-- Layout constants (used by both CreateBarFrame and UpdateBarSize)
local TEXT_OVERLAP   = 4
local ICON_EXTRA     = 14   -- iconSize = barHeight + ICON_EXTRA
local FRAME_VPADDING = 10   -- extra frame height above bar (for text overlap)
local FRAME_HPADDING = 4    -- gap between icon and bar

-- 1px 黑框：實體像素（P.Pixel；寫死 1 在 1440p 以上是 2px），圖示／條身的內縮用同一個值。
-- 條在檔案載入時就建（給編輯模式找），那時 UI 縮放還沒定 ⇒ 每次顯示前（UpdateBarSize）重算，
-- 跟上次一樣就不動；框、圖示、條身都關像素貼齊。規則全文：.claude/notes/wow-1px-border-rules.md
local BORDER_BACKDROP_BG = "Interface\\Buttons\\WHITE8X8"
local barBorderPx = 0

local function SetPixelBackdrop(f, px, br, bg, bb, ba)
    f:SetBackdrop({ bgFile = BORDER_BACKDROP_BG, edgeFile = BORDER_BACKDROP_BG, edgeSize = px })
    ns.P.NoSnapBackdrop(f)
    f:SetBackdropColor(br, bg, bb, ba)
    f:SetBackdropBorderColor(0, 0, 0, 1)
end

local function LayoutBarBorders()
    if not barFrame then return barBorderPx end
    local px = ns.P.Pixel(1)
    if barBorderPx == px then return px end
    barBorderPx = px
    local iconBorder, barBorder = barFrame.iconBorder, barFrame.barBorder
    SetPixelBackdrop(iconBorder, px, 0, 0, 0, 1)
    SetPixelBackdrop(barBorder, px, 0, 0, 0, 0.5)
    barIcon:ClearAllPoints()
    barIcon:SetPoint("TOPLEFT",     iconBorder, "TOPLEFT",      px, -px)
    barIcon:SetPoint("BOTTOMRIGHT", iconBorder, "BOTTOMRIGHT", -px,  px)
    barStatusBar:ClearAllPoints()
    barStatusBar:SetPoint("TOPLEFT",     barBorder, "TOPLEFT",      px, -px)
    barStatusBar:SetPoint("BOTTOMRIGHT", barBorder, "BOTTOMRIGHT", -px,  px)
    return px
end

local function ComputeFrameSize(bw, bh)
    local iconSize = bh + ICON_EXTRA
    return bw + iconSize + FRAME_HPADDING, iconSize + FRAME_VPADDING, iconSize
end

-- Bar OnUpdate throttle accumulator (only update text/color at ~10 Hz;
-- remaining value at %.1f precision updates at most 10×/sec anyway).
local barUpdateAccum = 0

local function CreateBarFrame()
    if barFrame then return end

    local bw = (db and db.barWidth)  or DB_DEFAULTS.barWidth
    local bh = (db and db.barHeight) or DB_DEFAULTS.barHeight
    local bx = (db and db.barX)      or DB_DEFAULTS.barX
    local by = (db and db.barY)      or DB_DEFAULTS.barY

    local fw, fh, iconSize = ComputeFrameSize(bw, bh)

    barFrame = CreateFrame("Frame", "MiliUI_BloodlustMusicBar", UIParent)
    barFrame:SetSize(fw, fh)
    barFrame:SetPoint("CENTER", UIParent, "CENTER", bx, by)
    barFrame:SetFrameStrata("MEDIUM")
    barFrame:SetFrameLevel(10)
    barFrame:Hide()

    -- Icon + 1px border
    local iconBorder = CreateFrame("Frame", nil, barFrame, "BackdropTemplate")
    iconBorder:SetSize(iconSize, iconSize)
    iconBorder:SetPoint("BOTTOMLEFT", barFrame, "BOTTOMLEFT", 0, 0)
    -- backdrop 與圖示內縮在 LayoutBarBorders 設

    barIcon = ns.P.NoSnap(iconBorder:CreateTexture(nil, "ARTWORK"))
    barIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    barIcon:SetTexture(DEFAULT_LUST_ICON)
    barFrame.iconBorder = iconBorder

    -- Bar container + 1px border
    local barBorder = CreateFrame("Frame", nil, barFrame, "BackdropTemplate")
    barBorder:SetPoint("BOTTOMLEFT",  iconBorder, "BOTTOMRIGHT", 2, 0)
    barBorder:SetPoint("BOTTOMRIGHT", barFrame,   "BOTTOMRIGHT", 0, 0)
    -- backdrop、條身內縮與高度（bh＋上下兩條邊）在 LayoutBarBorders／UpdateBarSize 設
    barFrame.barBorder = barBorder

    barStatusBar = CreateFrame("StatusBar", nil, barBorder)
    barStatusBar:SetStatusBarTexture(barTexture)
    ns.P.NoSnap(barStatusBar)   -- 填充貼圖跟 1px 框相接，一起不貼齊
    barStatusBar:SetStatusBarColor(0.345, 0.545, 1, 1)
    barStatusBar:SetMinMaxValues(0, 1)
    barStatusBar:SetValue(1)

    local px = LayoutBarBorders()
    barBorder:SetHeight(bh + 2 * px)

    barSpark = barStatusBar:CreateTexture(nil, "OVERLAY")
    barSpark:SetSize(12, bh * 3)
    barSpark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    barSpark:SetBlendMode("ADD")
    barSpark:SetPoint("CENTER", barStatusBar:GetStatusBarTexture(), "RIGHT", 0, 0)

    -- Text overlay (higher frame level so text sits above bar)
    local textOverlay = CreateFrame("Frame", nil, barFrame)
    textOverlay:SetAllPoints(barFrame)
    textOverlay:SetFrameLevel(barBorder:GetFrameLevel() + 10)

    barText = textOverlay:CreateFontString(nil, "OVERLAY")
    barText:SetFont(barFont, 15, "OUTLINE")
    barText:SetPoint("BOTTOMLEFT", barBorder, "TOPLEFT", 4, -TEXT_OVERLAP)
    barText:SetJustifyH("LEFT")
    barText:SetWordWrap(false)
    barText:SetText(DEFAULT_LUST_NAME)

    barTimeText = textOverlay:CreateFontString(nil, "OVERLAY")
    barTimeText:SetFont(barFont, 18, "OUTLINE")
    barTimeText:SetPoint("RIGHT", barBorder, "RIGHT", -4, 8)
    barTimeText:SetJustifyH("RIGHT")
    barTimeText:SetTextColor(1, 1, 1)
    barTimeText:SetText("40.0")

    barText:SetPoint("RIGHT", barTimeText, "LEFT", -2, 0)

    -- 編輯模式拖曳（Libs/MiliUIEditMode.lua）：選取框、手動拖曳、格線吸附、戰鬥閘都在共用層；
    -- 這裡只給「放手怎麼存」（CENTER 偏移）與「中斷怎麼放回」
    barFrame:SetMovable(true)
    barFrame:SetUserPlaced(false)
    barFrame:SetClampedToScreen(true)
    local EM = ns.MiliUIEditMode
    EM.Attach(barFrame, {
        name    = function() return L["ADDON_TITLE"] end,
        enabled = function() return db and db.barEnabled end,
        save    = function(f)
            local x, y = EM.CenterOffset(f)
            if x then db.barX, db.barY = x, y end
            ns.UpdateBarPosition()
        end,
        restore = function() ns.UpdateBarPosition() end,
    })

    -- OnUpdate: ratio every frame (cheap GPU redraw), text+color at 10 Hz
    barFrame:SetScript("OnUpdate", function(self, dt)
        if not activeLustExpiration then
            if barTestTimer then return end
            if isInEditMode then return end
            self:Hide()
            return
        end

        local remaining = activeLustExpiration - GetTime()
        if remaining <= 0 then
            self:Hide()
            activeLustSpellID    = nil
            activeLustExpiration = nil
            activeLustDuration   = nil
            barUpdateAccum       = 0
            return
        end

        local ratio = remaining / (activeLustDuration or 40)
        barStatusBar:SetValue(ratio)

        barUpdateAccum = barUpdateAccum + dt
        if barUpdateAccum >= 0.1 then
            barUpdateAccum = 0
            barTimeText:SetText(string.format("%.1f", remaining))
            -- Blue → darker blue as time runs out
            local r = 0.15  + 0.195 * ratio
            local g = 0.385 + 0.16  * ratio
            barStatusBar:SetStatusBarColor(r, g, 1, 1)
        end
    end)
end

local function UpdateBarPosition()
    if not barFrame then return end
    barFrame:ClearAllPoints()
    local bx = (db and db.barX) or DB_DEFAULTS.barX
    local by = (db and db.barY) or DB_DEFAULTS.barY
    barFrame:SetPoint("CENTER", UIParent, "CENTER", bx, by)
end

local function UpdateBarSize()
    if not barFrame then return end
    local bw = (db and db.barWidth)  or DB_DEFAULTS.barWidth
    local bh = (db and db.barHeight) or DB_DEFAULTS.barHeight
    local fw, fh, iconSize = ComputeFrameSize(bw, bh)
    barFrame:SetSize(fw, fh)
    if barFrame.iconBorder then barFrame.iconBorder:SetSize(iconSize, iconSize) end
    local px = LayoutBarBorders()   -- 顯示前都會經過這裡：1px 邊重算
    if barFrame.barBorder  then barFrame.barBorder:SetHeight(bh + 2 * px) end
    if barSpark            then barSpark:SetSize(12, bh * 3) end
end

-- 進出編輯模式：樣板內容與顯示／隱藏。選取框的亮／收由共用層（Libs/MiliUIEditMode.lua）管
local function UpdateEditModeState()
    if isInEditMode then
        if not (db and db.barEnabled) then
            if barFrame then barFrame:Hide() end
            return
        end
        CreateBarFrame()
        barStatusBar:SetValue(0.7)
        barText:SetText(DEFAULT_LUST_NAME)
        barTimeText:SetText("30.0")
        barIcon:SetTexture(DEFAULT_LUST_ICON)
        UpdateBarPosition()
        UpdateBarSize()
        barFrame:Show()
    else
        if not barFrame then return end
        if not activeLustSpellID then
            barFrame:Hide()
        end
    end
end

----------------------------------------------------------------------
-- 編輯模式進出訊號：共用層負責三重掛勾與登入保底，狀態改變時（下一幀）通知這裡
----------------------------------------------------------------------
ns.MiliUIEditMode.OnChange("music", function(active)
    isInEditMode = active
    UpdateEditModeState()
end)

CreateBarFrame()  -- create eagerly so EditMode can find it

----------------------------------------------------------------------
-- Bar show / test
----------------------------------------------------------------------
local function ShowBar(spellID, spellName, spellIcon, duration, expirationTime)
    if not db.barEnabled then return end
    CreateBarFrame()

    -- The OnUpdate handler does arithmetic on these every frame, so they
    -- must never be secret — a lust window is 40s, which is a perfectly
    -- good stand-in when the real numbers are unreadable. Sanitising the
    -- texture/name here too keeps a secret "aspect" off the widgets,
    -- which would otherwise stick until SetToDefaults().
    activeLustSpellID    = SafeValue(spellID, nil)
    activeLustDuration   = SafeNumber(duration, 40)
    activeLustExpiration = SafeNumber(expirationTime, GetTime() + activeLustDuration)
    barUpdateAccum       = 0.1  -- force immediate text/color update on first frame

    barIcon:SetTexture(SafeValue(spellIcon, DEFAULT_LUST_ICON))
    barText:SetText(SafeValue(spellName, DEFAULT_LUST_NAME))
    barStatusBar:SetValue(1)
    barTimeText:SetText(string.format("%.0f", activeLustDuration))

    UpdateBarPosition()
    UpdateBarSize()
    barFrame:Show()
end

local function HideTestBar()
    testBarShowing = false
    if barTestTimer then barTestTimer:Cancel(); barTestTimer = nil end
    activeLustSpellID    = nil
    activeLustExpiration = nil
    activeLustDuration   = nil
    if barFrame then barFrame:Hide() end
    if ns.testBarBtnRef then ns.testBarBtnRef:SetText(L["TEST_BAR"]) end
end

local function ShowTestBar()
    if testBarShowing then HideTestBar(); return end

    CreateBarFrame()
    activeLustSpellID    = 2825
    activeLustDuration   = 40
    activeLustExpiration = GetTime() + 40
    barUpdateAccum       = 0.1

    barIcon:SetTexture(DEFAULT_LUST_ICON)
    barText:SetText(DEFAULT_LUST_NAME)
    barStatusBar:SetValue(1)
    barTimeText:SetText("40")

    UpdateBarPosition()
    UpdateBarSize()
    barFrame:Show()
    testBarShowing = true
    if ns.testBarBtnRef then ns.testBarBtnRef:SetText(L["HIDE_BAR"]) end

    if barTestTimer then barTestTimer:Cancel() end
    barTestTimer = C_Timer.NewTimer(40, HideTestBar)
end

----------------------------------------------------------------------
-- Lust detection helpers
----------------------------------------------------------------------
-- The spell ID we return is our own loop variable, never `aura.spellId`,
-- so it is always readable. Everything read off the aura itself is secret
-- while auras are restricted and gets sanitised here, once, at the source.
--
-- `lastDebuffSpellID` is the one that hit last time. While the lockout is
-- up (ten minutes) every player aura change lands here, and asking for
-- that one first turns up to six lookups into one.
local lastDebuffSpellID
local function ScanForLustDebuff()
    if lastDebuffSpellID then
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(lastDebuffSpellID)
        if aura then
            return lastDebuffSpellID,
                   SafeValue(aura.name, DEFAULT_LUST_NAME),
                   SafeNumber(aura.expirationTime, nil),
                   SafeValue(aura.auraInstanceID, nil)
        end
        lastDebuffSpellID = nil
    end
    for _, spellID in ipairs(LUST_DEBUFFS) do
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
        if aura then
            lastDebuffSpellID = spellID
            return spellID,
                   SafeValue(aura.name, DEFAULT_LUST_NAME),
                   SafeNumber(aura.expirationTime, nil),
                   SafeValue(aura.auraInstanceID, nil)
        end
    end
    return nil
end

local LUST_BUFF_SET = {}
for _, spellID in ipairs(LUST_BUFFS) do LUST_BUFF_SET[spellID] = true end

local function GetLustBuffInfo()
    for _, spellID in ipairs(LUST_BUFFS) do
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
        if aura then
            return spellID,
                   SafeValue(aura.name, DEFAULT_LUST_NAME),
                   SafeValue(aura.icon, DEFAULT_LUST_ICON),
                   SafeNumber(aura.duration, nil),
                   SafeNumber(aura.expirationTime, nil)
        end
    end
    return nil
end

-- `whenUnreadable` is the answer to use when the expiration timestamp was
-- secret, because the right guess differs per caller:
--   • UNIT_AURA  → assume FRESH; the full-update / grace-period guard is
--                  what actually blocks loading-screen replays, and
--                  guessing "stale" would mute every in-combat lust.
--   • login scan → assume STALE; anything already up at login is by
--                  definition not a cast we should announce.
local function IsDebuffFresh(expirationTime, whenUnreadable)
    if expirationTime == nil then return whenUnreadable end
    if expirationTime <= 0 then return false end
    return (expirationTime - GetTime()) > LUST_DEBUFF_FRESH_THRESHOLD
end

-- UNIT_AURA payload filtering.
--
-- We only ever ask one question of the payload: "is this event definitely
-- none of our business?" — if so we return early and skip the scan.
--
-- The payload is only usable when it is plainly readable. In 12.1 the
-- lists themselves become secret tables while auras are restricted, so
-- `#addedAuras` and `id == trackedID` are both fatal there. Any unreadable
-- field therefore answers "can't skip" and we fall through to a full scan
-- — correctness first, the saving is just an out-of-combat optimisation.
--
-- Even when readable we can't tell *which* aura was added (`spellId` on
-- addedAuras entries is secret), so any addition means scan. Removals are
-- matched against our own tracked instance ID. Pure updates (stack /
-- refresh) are what actually get skipped, and they are the bulk of them.
local function CanSkipUpdate(updateInfo)
    local added = updateInfo.addedAuras
    if not Readable(added) then return false end
    if added and #added > 0 then return false end

    local removed = updateInfo.removedAuraInstanceIDs
    if not Readable(removed) then return false end
    if removed and trackedDebuffInstanceID then
        for _, id in ipairs(removed) do
            if not Readable(id) then return false end
            if id == trackedDebuffInstanceID then return false end
        end
    end

    return true
end

----------------------------------------------------------------------
-- UNIT_AURA: main detection + bar refresh
----------------------------------------------------------------------
-- Playback suppression window: set on login / zone changes so that
-- re-detecting an existing exhaustion debuff after a loading screen
-- never replays the music. A real lust cast never lands this early.
local suppressPlayUntil = 0
local SUPPRESS_GRACE = 5

-- The scan itself. `isFullUpdate` is true only when every UNIT_AURA that
-- led here was a full update (see OnUnitAura below).
local function ProcessAura(isFullUpdate)
    if debugMode then
        DebugPrint("UNIT_AURA relevant, lustDetected=", lustDetected, "inCombat=", InCombatLockdown())
    end

    local debuffID, _, debuffExpiration, debuffInstanceID = ScanForLustDebuff()

    if debuffID and not lustDetected then
        -- First time we see the debuff. Could be a fresh cast, or a stale
        -- exhaustion left over from before we started watching (reload after
        -- a wipe). Mark detected either way so we don't keep re-entering;
        -- only play music/bar when fresh.
        lustDetected              = true
        trackedDebuffInstanceID   = debuffInstanceID

        if not IsDebuffFresh(debuffExpiration, true) then
            DebugPrint("Stale lust debuff, suppressing playback")
            return
        end

        local buffID, buffName, buffIcon, buffDuration, buffExpiration = GetLustBuffInfo()

        -- Login / loading-screen re-detection: sync state, restore the
        -- countdown bar if the buff is genuinely still running, but never
        -- start the music.
        if isFullUpdate or GetTime() < suppressPlayUntil then
            DebugPrint("Lust detected during full update / grace period, music suppressed")
            if buffID then
                ShowBar(buffID, buffName or DEFAULT_LUST_NAME, buffIcon or DEFAULT_LUST_ICON,
                        buffDuration or 40, buffExpiration or (GetTime() + 40))
            end
            return
        end

        DebugPrint("Lust TRIGGERED via debuff", debuffID)

        local displayName       = buffName or DEFAULT_LUST_NAME
        local displayIcon       = buffIcon or DEFAULT_LUST_ICON
        local displayDuration   = buffDuration or 40
        local displayExpiration = buffExpiration or (GetTime() + 40)
        local displaySpellID    = buffID or debuffID

        PlayLustMusic()
        ShowBar(displaySpellID, displayName, displayIcon, displayDuration, displayExpiration)

    elseif debuffID and lustDetected then
        -- Already tracking. Update instance ID (in case debuff was refreshed)
        -- and try to upgrade bar with real buff info when it becomes readable.
        trackedDebuffInstanceID = debuffInstanceID
        -- The only thing left to learn is the real buff, and only while the
        -- bar is still showing the debuff as a stand-in. Once we have it —
        -- or the 40s window is over and the buff is gone — the eleven buff
        -- lookups can only miss, on every aura change for ten minutes.
        if not activeLustExpiration or LUST_BUFF_SET[activeLustSpellID]
           or GetTime() >= activeLustExpiration then
            return
        end
        local buffID, buffName, buffIcon, buffDuration, buffExpiration = GetLustBuffInfo()
        if buffID and activeLustSpellID ~= buffID then
            activeLustSpellID    = buffID
            activeLustDuration   = buffDuration or 40
            activeLustExpiration = buffExpiration or (GetTime() + activeLustDuration)
            if barFrame and barFrame:IsShown() then
                barIcon:SetTexture(buffIcon or DEFAULT_LUST_ICON)
                barText:SetText(buffName or DEFAULT_LUST_NAME)
            end
        end

    elseif not debuffID and lustDetected then
        -- Debuff gone (rare within 40s, but handle). Bar auto-hides when
        -- remaining <= 0 via OnUpdate; music continues its full 40s.
        DebugPrint("Lust debuff gone, resetting state")
        lustDetected            = false
        trackedDebuffInstanceID = nil
        activeLustSpellID       = nil
        activeLustExpiration    = nil
        activeLustDuration      = nil
    end
end

-- Several auras landing on the player in one frame (pull, big raid
-- cooldowns) each raise their own UNIT_AURA. The scan only looks at the
-- aura state as it is *now*, so one run after the last of them answers for
-- all: the first relevant event schedules it for the next frame and the
-- rest of the batch just piggyback. The music starts a frame later, which
-- nobody can hear.
--
-- Full vs incremental is the one thing taken from the payloads: the batch
-- counts as a full update only if every event in it was one, so a real
-- cast that shares a frame with a full update still plays.
local auraPending, auraAllFull = false, true

local function FlushAura()
    local allFull = auraAllFull
    auraPending, auraAllFull = false, true
    ProcessAura(allFull)
end

local function OnUnitAura(_, updateInfo)
    -- No unit check: the event is registered for "player" only, and in 12.1
    -- the token itself can be a secret string that must not be compared.

    -- Full updates fire at login/zone-in; a genuine new lust cast always
    -- arrives as an incremental addedAuras payload. Treat full updates
    -- (and a missing payload) as state-sync only — never playback.
    --
    -- 12.1: `isFullUpdate` is a secret boolean whenever auras are
    -- restricted, and boolean-testing a secret boolean is a hard error —
    -- this line is what used to crash. When it's unreadable we assume
    -- incremental: full updates only really happen around loading
    -- screens, and the PLAYER_ENTERING_WORLD grace window below already
    -- covers those. Guessing "full" instead would mute every lust cast
    -- in combat, i.e. all of them.
    local isFullUpdate = (updateInfo == nil) or SafeBool(updateInfo.isFullUpdate, false)

    -- Fast path: bail out on pure stack/refresh updates.
    if not isFullUpdate and CanSkipUpdate(updateInfo) then return end

    if not isFullUpdate then auraAllFull = false end
    if auraPending then return end
    auraPending = true
    C_Timer.After(0, FlushAura)
end

----------------------------------------------------------------------
-- Event frame + slash commands
----------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
-- 只看自己：引擎在 C 層先濾掉隊友與名條的光環事件，不讓它們進 Lua
eventFrame:RegisterUnitEvent("UNIT_AURA", "player")

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        InitDB()
        RecoverPendingSound()   -- 上次播放中斷（斷線／當機）留下的音效 CVar：靜靜還原

        SLASH_MILIUI_BLM1 = "/blm"
        SLASH_MILIUI_BLM2 = "/bloodlustmusic"
        SlashCmdList["MILIUI_BLM"] = function(input)
            input = strtrim(input or ""):lower()
            if input == "test" then
                PlayLustMusic()
                ShowTestBar()
            elseif input == "bar" then
                ShowTestBar()
            elseif input == "stop" then
                StopMusic()
                StopPreview()
            elseif input == "reminder" then
                if ns.ShowReminder then ns.ShowReminder() end
            elseif input == "debug" then
                debugMode = not debugMode
                print("|cffff8800[BLM]|r Debug mode:", debugMode and "|cff00ff00ON|r" or "|cffff0000OFF|r")
                if debugMode then
                    print("|cffff8800[BLM]|r lustDetected=", tostring(lustDetected), "activeLustSpellID=", tostring(activeLustSpellID))
                    print("|cffff8800[BLM]|r db.musicEnabled=", tostring(db and db.musicEnabled), "db.barEnabled=", tostring(db and db.barEnabled))
                    local did = ScanForLustDebuff()
                    print("|cffff8800[BLM]|r Current lust debuff:", tostring(did))
                    local bid, bn = GetLustBuffInfo()
                    print("|cffff8800[BLM]|r Current lust buff:", tostring(bid), tostring(bn))
                end
            else
                if _G.MiliUI_OpenBloodlustMusicSettings then
                    _G.MiliUI_OpenBloodlustMusicSettings()
                end
            end
        end

        CreateBarFrame()

        -- At login: figure out if we're already inside a lust window.
        --   buff active                  → show bar, suppress re-trigger
        --   stale debuff (>9 min old)    → mark detected so no replay
        --   fresh debuff but no buff yet → let UNIT_AURA handle on next tick
        C_Timer.After(1, function()
            local buffID, name, icon, duration, expirationTime = GetLustBuffInfo()
            if buffID then
                lustDetected = true
                local debuffID, _, _, instID = ScanForLustDebuff()
                if instID then trackedDebuffInstanceID = instID end
                ShowBar(buffID, name or DEFAULT_LUST_NAME, icon or DEFAULT_LUST_ICON,
                        duration or 40, expirationTime or (GetTime() + 40))
            else
                local dbID, _, dbExpiration, dbInstID = ScanForLustDebuff()
                if dbID and not IsDebuffFresh(dbExpiration, false) then
                    lustDetected            = true
                    trackedDebuffInstanceID = dbInstID
                    DebugPrint("Login: stale lust debuff, suppressing replay")
                end
            end
        end)

    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Fires at login and after every loading screen (zone/instance
        -- change). Auras re-detected within this window are pre-existing,
        -- not a fresh cast — block music for a few seconds.
        suppressPlayUntil = GetTime() + SUPPRESS_GRACE

    elseif event == "UNIT_AURA" then
        if db then OnUnitAura(...) end

    elseif event == "PLAYER_LOGOUT" then
        -- /reload 與登出：還在播的先停，把音效 CVar 還原。這時 SetCVar 有沒有寫進 Config.wtf
        -- 無法保證，所以待還原值留在存檔不清：下次登入若 CVar 已是原值，補還原只會清掉它
        local pending = db and db.pendingSoundRestore
        mainSession:Stop()
        previewSession:Stop()
        if db then db.pendingSoundRestore = pending end
    end
end)

----------------------------------------------------------------------
-- Namespace exports
----------------------------------------------------------------------
ns.UpdateBarPosition = UpdateBarPosition
ns.UpdateBarSize     = UpdateBarSize
ns.ShowTestBar       = ShowTestBar
ns.HideTestBar       = HideTestBar
ns.ShowBar           = ShowBar
ns.StopPreview       = StopPreview
ns.PreviewTrack      = PreviewTrack
ns.IsPreviewPlaying  = function() return previewSession:IsPlaying() end
ns.NormalizeTrackPath = NormalizeTrackPath
ns.TrackDisplayName   = TrackDisplayName
ns.GetBarFrame       = function() return barFrame end
