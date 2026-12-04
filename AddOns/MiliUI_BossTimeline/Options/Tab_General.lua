------------------------------------------------------------
-- 「一般」分頁：開關、要畫哪些來源、首領警告、語音播報、時間軸上現在有什麼
--
-- 首領警告與語音播報放在這裡而不是每條提示的編輯視窗：那是「長相／聲音」的全域設定
-- （警告畫在哪、用哪個語音念），每條提示只決定要不要用、用哪個等級、念什麼字。
--
-- 「現在有什麼」那一段是這支插件第二個用途的入口：看得到誰在往暴雪的時間軸寫東西。
-- 暴雪的首領技能名稱戰鬥中是秘密值，這裡不顯示（只算條數）；
-- 插件加的條（Script 來源）是明文，名稱、剩幾秒、哪個插件都列出來。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W
local S = ns.Secret

local tab, scroll, refreshers, ticker

local KIND_COLOR = {
    blizzard = "|cffff7f00",
    mine     = "|cff55ff55",
    other    = "|cff66ccff",
}
local EXTERNAL_COLOR = "|cffc8a0ff"     -- 外部來源（DBM／BigWigs／EXBoss／MRT）

-- 辨識結果是誰給的（rec.ident.source）
local function IdentLabel(source)
    if source == "mrt" then return L["MRT guess"] end
    return ns.Sources.LABEL[source] or source
end

local function RefreshAll()
    if not refreshers then return end
    for _, fn in ipairs(refreshers) do fn() end
end

local function Apply()
    -- 外部來源勾選改了：轉接器即時開關（關掉的那個來源清空）
    ns.Sources.Refresh()
    ns.Screen.Apply()
    if ns.Minimap then ns.Minimap.Apply() end
    RefreshAll()
end

------------------------------------------------------------
-- 時間軸現況（custom spec）
------------------------------------------------------------
local function LiveLines()
    local counts = { blizzard = 0, mine = 0, other = 0 }
    local rows = {}
    for id, rec in ns.Events.Iterate() do
        local kind = rec.kind
        if counts[kind] then
            counts[kind] = counts[kind] + 1
            -- 暴雪的只有認得出來（DBM／MRT）的才有明文名稱可列
            local name
            if kind == "blizzard" then
                name = rec.ident and (rec.ident.name .. "  |cff9d9d9d" .. IdentLabel(rec.ident.source) .. "|r")
            else
                name = S.PlainText(rec.name) or "?"
            end
            if name then
                local rem = S.PlainNumber(S.SafeCall(C_EncounterTimeline.GetEventTimeRemaining, id))
                local who = kind == "mine" and L["My custom timeline"]
                    or kind == "blizzard" and L["Blizzard"] or ns.Owners.Label(rec.owner)
                rows[#rows + 1] = {
                    rem = rem or 0,
                    text = ("%s%s|r  %s  |cff9d9d9d%s|r"):format(KIND_COLOR[kind], who,
                        name, rem and ("%.0fs"):format(rem) or ""),
                }
            end
        end
    end
    -- 外部來源：勾了的才列；被合併掉的（同一個技能已經有一條在畫）標灰字
    local SRC = ns.Sources
    local now = GetTime()
    local extCounts = {}
    SRC.Evaluate(ns.Screen.Filter)
    for _, rec in SRC.Iterate() do
        local src = rec.source
        extCounts[src] = (extCounts[src] or 0) + 1
        local rem = SRC.Remaining(rec, now)
        local merged = rec.alive and not rec.drawn
        rows[#rows + 1] = {
            rem = rem,
            text = ("%s%s|r  %s  |cff9d9d9d%s%s|r"):format(EXTERNAL_COLOR, SRC.LABEL[src] or src,
                S.PlainText(rec.name) or "?", ("%.0fs"):format(math.max(0, rem)),
                merged and ("  " .. L["merged"]) or ""),
        }
    end
    table.sort(rows, function(a, b) return a.rem < b.rem end)

    local lines = {}
    local head = ("%s%s|r %d   %s%s|r %d   %s%s|r %d"):format(
        KIND_COLOR.blizzard, L["Blizzard"], counts.blizzard,
        KIND_COLOR.mine, L["Mine"], counts.mine,
        KIND_COLOR.other, L["Other addons"], counts.other)
    for _, src in ipairs(SRC.ORDER) do
        if SRC.Running(src) then
            head = head .. ("   %s%s|r %d"):format(EXTERNAL_COLOR, SRC.LABEL[src], extCounts[src] or 0)
        end
    end
    lines[#lines + 1] = head

    -- 目前場景：哪些外部來源在這裡有勾、藏原條的狀態
    local here = {}
    for _, src in ipairs(SRC.ORDER) do
        if SRC.EnabledHere(src) then here[#here + 1] = SRC.LABEL[src] end
    end
    lines[#lines + 1] = L["Where you are: %s"]:format(SRC.SceneLabel()) .. "   |cff9d9d9d"
        .. L["Ticked here:"] .. " " .. (#here > 0 and table.concat(here, "、") or L["none"]) .. "|r"
    local hides = {}
    for _, src in ipairs(SRC.HIDE_ORDER) do
        local on, state = SRC.HideStatus(src)
        if on then hides[#hides + 1] = SRC.LABEL[src] .. " " .. SRC.HideStateLabel(state) end
    end
    if #hides > 0 then
        lines[#lines + 1] = "|cff9d9d9d" .. L["Hiding their own bars:"] .. " " .. table.concat(hides, "   ") .. "|r"
    end
    if #rows == 0 then
        lines[#lines + 1] = "|cff9d9d9d" .. L["Nothing named on the timeline right now."] .. "|r"
    else
        for i = 1, math.min(#rows, 8) do lines[#lines + 1] = rows[i].text end
    end

    -- 本次登入看過哪些插件寫時間軸
    local seen = {}
    for addon, n in pairs(ns.Owners.Seen()) do
        seen[#seen + 1] = ns.Owners.Label(addon) .. " x" .. n
    end
    table.sort(seen)
    lines[#lines + 1] = ""
    lines[#lines + 1] = L["Addons that wrote to the timeline since login:"] .. " "
        .. (#seen > 0 and table.concat(seen, "、") or ("|cff9d9d9d" .. L["none yet"] .. "|r"))
    return table.concat(lines, "\n")
end

local function BuildLive(parent, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontNormal)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(4)
    fs:SetText("")
    tab.liveText = fs
    return 200, function() fs:SetText(LiveLines()) end
end

-- 首領警告：三顆「試看看」（normal 鈕：示範動作，不是這一頁的主動作）
local function BuildWarningTry(parent, x, y)
    local prev
    for sev, label in ipairs({ L["Try minor"], L["Try medium"], L["Try critical"] }) do
        local b = W.CreateButton(parent, label, "normal", 80, 20)
        W.FitButton(b, 80, 20)
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        else
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
        end
        b:SetScript("OnClick", function() ns.Warnings.Preview(sev - 1) end)
        prev = b
    end
    return 28
end

-- 語音播報：試聽鈕
local function BuildVoiceTest(parent, x, y)
    local b = W.CreateButton(parent, L["Test voice"], "normal", 80, 20)
    W.FitButton(b, 80, 20)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
    b:SetScript("OnClick", function() ns.Scheduler.Speak(L["Sample reminder"]) end)
    return 28
end

-- 語音清單：開分頁那一刻才問（系統語音包可能後來才裝）；「遊戲預設」存成 nil（見 Build 的 nilAs）
local function VoiceItems()
    local items = { { text = L["Game default"], value = "" } }
    if C_VoiceChat and C_VoiceChat.GetTtsVoices then
        local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
        if ok and type(voices) == "table" then
            for _, v in ipairs(voices) do
                if type(v) == "table" and v.voiceID then
                    items[#items + 1] = { text = v.name or ("#" .. v.voiceID), value = v.voiceID }
                end
            end
        end
    end
    return items
end

local BASIC = {
    { type = "header", label = L["MiliUI Boss Timeline"] },
    { type = "toggle", sub = "display", key = "enabled", label = L["Draw the timeline with MiliUI"] },
    { type = "text", label = L["Off: Blizzard's timeline stays as it is. Custom timelines still run and still show which addon added what."] },
    { type = "toggle", sub = "display", key = "hideBlizzard", label = L["Hide Blizzard's timeline"],
      requires = { sub = "display", key = "enabled" } },
    { type = "text", label = L["Only the picture is hidden. Blizzard's sounds, and other addons' timeline sounds such as DBM countdowns, keep working."] },
    { type = "toggle", key = "previewOnScreen", label = L["Preview on screen while this window is open"] },
    { type = "toggle", sub = "minimap", key = "show", label = L["Show minimap button"] },
    { type = "text", label = L["Hidden? Type /mbt minimap to bring it back."] },

    { type = "header", label = L["When to show it"] },
    { type = "dropdown", sub = "display", key = "visibility", label = L["Show"], items = {
        { text = L["Whenever something is on the timeline"], value = "always" },
        { text = L["Only in dungeons and raids"],           value = "instance" },
    } },
    { type = "slider", sub = "display", key = "oocAlpha", label = L["Opacity out of combat"], min = 0, max = 1, step = 0.05 },
    { type = "text", label = L["The timeline never takes mouse clicks, so it won't get in the way of clicking the world behind it."] },

    { type = "header", label = L["Boss warnings"] },
    { type = "toggle", sub = "warnings", key = "enabled", label = L["Show my reminders as boss warnings"] },
    { type = "text", label = L["Reminders that have a warning level show in the same place and style as Blizzard's boss warnings (Edit Mode → Boss Warnings moves them). Only reminders you gave a level use this."] },
    { type = "toggle", sub = "warnings", key = "blizzardSound", label = L["Also play Blizzard's warning sound"],
      requires = { sub = "warnings", key = "enabled" } },
    { type = "custom", label = "", build = BuildWarningTry, h = 28 },

    { type = "header", label = L["Spoken reminders"] },
    { type = "dropdown", sub = "tts", key = "voice", label = L["Voice"], items = VoiceItems, nilAs = "" },
    { type = "slider", sub = "tts", key = "rate", label = L["Speech rate"], min = -10, max = 10, step = 1 },
    { type = "slider", sub = "tts", key = "volume", label = L["Volume"], min = 0, max = 100, step = 5 },
    { type = "custom", label = "", build = BuildVoiceTest, h = 28 },
    { type = "text", label = L["Used by every reminder that speaks. Each reminder can still have its own words."] },

    { type = "header", label = L["Show entries from"] },
    { type = "toggle", sub = "display", sub2 = "sources", key = "blizzard", label = L["Blizzard (boss abilities)"] },
    { type = "toggle", sub = "display", sub2 = "sources", key = "mine",     label = L["My custom timelines"] },
    { type = "toggle", sub = "display", sub2 = "sources", key = "other",    label = L["Other addons"] },
    { type = "text", label = L["Other addons: anything written into Blizzard's timeline by an addon, such as DiGua Voice. DBM and BigWigs only read the timeline, so they don't show up here."] },
    { type = "externalSources" },     -- DBM／BigWigs／EXBoss／MRT：標籤要看裝了沒，開分頁時才產生（見 Controls）

    { type = "header", label = L["On the timeline right now"] },
    { type = "custom", label = "", build = BuildLive },
    { type = "text", label = L["Blizzard hides boss ability names from addons during combat. The ones listed by name were recognized through DBM or the MRT timeline (Advanced, below)."] },
}

-- 進階：平常用不到、預設收起來（展開狀態記在存檔）
local ADVANCED = {
    { type = "header", label = L["Recognizing boss abilities in combat"] },
    { type = "toggle", sub = "identify", key = "dbm", label = L["Use DBM's recognition"] },
    { type = "text", label = L["When DBM recognizes a timeline entry, it announces the ability by name; this addon picks that up. Needs DBM with its boss modules."] },
    { type = "toggle", sub = "identify", key = "mrt", label = L["Guess from the MRT timeline"] },
    { type = "text", label = L["Matches the time into the fight against MRT's statistics for the same difficulty. Skipped when two abilities are too close to tell apart. DBM's answer wins when both are available."] },
    { type = "text", label = L["Recognized abilities are what make \"Hide\" (Bosses → Abilities) work, and let your last pull remember their names."] },
}

------------------------------------------------------------
-- 外部來源：依場景分開勾的一張表（列＝來源、欄＝團隊副本／地城首領／地城小怪）＋藏原條的兩個開關
-- 標籤後面標「未安裝」，所以每次建頁時才產生（插件可能比我們晚載入）
------------------------------------------------------------
local EXTERNAL_NOTES = {
    dbm     = L["DBM's own timers: boss abilities its modules know, trash abilities and the pull countdown."],
    bigwigs = L["BigWigs' own bars: boss abilities, the Blizzard timeline entries it mirrors, and the pull countdown."],
    exboss  = L["EXBoss's own timers, including trash abilities. An ability that is due but not cast yet stays as queued."],
    mrt     = L["A prediction from MRT's fight statistics for the same difficulty: each upcoming cast is placed at its usual time after the pull. Phase changes differ from pull to pull, so it drifts the further the fight goes."],
}
-- 插件名不翻
local EXTERNAL_LABELS = {
    dbm = "DBM", bigwigs = "BigWigs", exboss = "EXBoss", mrt = L["MRT timeline (prediction)"],
}
local CELL_LABELS = {
    raid    = L["Raids"],
    dungeon = L["Dungeon bosses"],
    trash   = L["Dungeon trash"],
}

local function WithInstalled(src, label)
    if not ns.Sources.Installed(src) then
        label = label .. " |cff9d9d9d(" .. L["not installed"] .. ")|r"
    end
    return label
end

local TABLE_ROW_H  = 26
local TABLE_HEAD_H = 22
local CELL_MIN_W   = 96      -- 欄寬下限：zhCN／zhTW 的欄標題比英文寬，實際照字寬再撐
local NAME_PAD     = 20

-- 表格（custom spec）：欄標題置中對齊各欄的勾選框；每格一個勾選，讀寫 display.external[場景][來源]
local function BuildSourceTable(parent, x, y, width, ctx)
    local SRC = ns.Sources
    local refresh = {}

    -- 先量字寬：第一欄放得下最長的來源名，其餘三欄放得下欄標題
    local function NewText(font)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(font)
        return fs
    end
    local names, nameW = {}, 0
    for _, src in ipairs(SRC.ORDER) do
        local fs = NewText(W.fontNormal)
        fs:SetText(WithInstalled(src, EXTERNAL_LABELS[src]))
        names[src] = fs
        nameW = math.max(nameW, fs:GetStringWidth() or 0)
    end
    nameW = math.ceil(nameW) + NAME_PAD
    local heads, cellW = {}, CELL_MIN_W
    for _, cell in ipairs(SRC.CELLS) do
        local fs = NewText(W.fontNormal)
        fs:SetText(CELL_LABELS[cell])
        heads[cell] = fs
        cellW = math.max(cellW, math.ceil(fs:GetStringWidth() or 0) + 16)
    end
    -- 寬度不夠就壓第一欄（名稱會換行），欄寬維持一樣、勾選框才對得齊
    local cells = #SRC.CELLS
    if nameW + cellW * cells > width then
        nameW = math.max(120, width - cellW * cells)
    end

    -- 欄標題：置中在各欄（＝勾選框的中心）
    for i, cell in ipairs(SRC.CELLS) do
        local fs = heads[cell]
        local cx = x + nameW + (i - 0.5) * cellW
        fs:SetWidth(cellW)
        fs:SetJustifyH("CENTER")
        fs:SetPoint("CENTER", parent, "TOPLEFT", cx, y - TABLE_HEAD_H / 2)
    end

    local rowY = y - TABLE_HEAD_H
    for _, src in ipairs(SRC.ORDER) do
        local mid = rowY - TABLE_ROW_H / 2
        local fs = names[src]
        fs:SetWidth(nameW - 8)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetPoint("LEFT", parent, "TOPLEFT", x, mid)
        for i, cell in ipairs(SRC.CELLS) do
            if SRC.HasCell(cell, src) then
                local spec = { sub = "display", sub2 = "external", index = cell, key = src }
                local cb = W.CreateCheckButton(parent, nil, function(checked)
                    ctx.set(spec, checked)
                    ctx.apply()
                end)
                cb:SetPoint("CENTER", parent, "TOPLEFT", x + nameW + (i - 0.5) * cellW, mid)
                refresh[#refresh + 1] = function()
                    cb:SetChecked(ctx.get(spec) and true or false)
                end
            end
        end
        rowY = rowY - TABLE_ROW_H
    end

    return TABLE_HEAD_H + TABLE_ROW_H * #SRC.ORDER + 4, function()
        for _, fn in ipairs(refresh) do fn() end
    end
end

local function ExternalControls(list)
    list[#list + 1] = { type = "text", label = L["Timers from other addons: tick where each one shows. The Raids column also covers everywhere outside dungeons: the open world, delves and events."] }
    list[#list + 1] = { type = "custom", build = BuildSourceTable }
    for _, src in ipairs(ns.Sources.ORDER) do
        list[#list + 1] = { type = "text", label = EXTERNAL_NOTES[src] }
    end
    list[#list + 1] = { type = "text", label = L["With several sources on, the same ability is merged into one entry, timed by the first of: Blizzard, BigWigs, DBM, EXBoss, MRT. A source whose addon isn't installed does nothing."] }

    -- 藏對方原本的計時條（EXBoss 不代藏，只給說明）
    list[#list + 1] = { type = "toggle", sub = "display", sub2 = "hideNative", key = "dbm",
        label = WithInstalled("dbm", L["Hide DBM's timer bars"]), requires = { sub = "display", key = "enabled" } }
    list[#list + 1] = { type = "text", label = L["Only while DBM is ticked above for where you are. Hides DBM's whole bar group, break and queue timers included. Don't use DBM's own \"hide bars\" option instead: then this timeline gets nothing from DBM either."] }
    list[#list + 1] = { type = "toggle", sub = "display", sub2 = "hideNative", key = "bigwigs",
        label = WithInstalled("bigwigs", L["Hide BigWigs' timer bars"]), requires = { sub = "display", key = "enabled" } }
    list[#list + 1] = { type = "text", label = L["Only while BigWigs is ticked above for where you are. Only the bars this timeline also shows are hidden (boss abilities, the pull countdown, the Blizzard timeline entries it mirrors); break and custom bars stay."] }
    list[#list + 1] = { type = "text", label = L["%s: its bars aren't hidden from here. Turn its timer bar display off in EXBoss's own settings."]:format(WithInstalled("exboss", "EXBoss")) }
end

local content
local Build

-- 「進階設定」展開／收起：整頁重建（共用層的表單沒有局部顯示隱藏）
local function BuildAdvancedToggle(parent, x, y)
    local b = W.CreateButton(parent, ns.db.showAdvanced and L["Hide advanced settings"] or L["Show advanced settings"], "normal", 140, 20)
    W.FitButton(b, 140, 20)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
    b:SetScript("OnClick", function()
        ns.db.showAdvanced = not ns.db.showAdvanced
        Build()
    end)
    return 28
end

local function Controls()
    local list = {}
    for _, c in ipairs(BASIC) do
        if c.type == "externalSources" then
            ExternalControls(list)
        else
            list[#list + 1] = c
        end
    end
    list[#list + 1] = { type = "space", h = 6 }
    list[#list + 1] = { type = "custom", label = "", build = BuildAdvancedToggle, h = 28 }
    if ns.db.showAdvanced then
        for _, c in ipairs(ADVANCED) do list[#list + 1] = c end
    end
    return list
end

Build = function()
    if content then content:Hide() end
    local ctx = ns.Options.MakeCtx(Apply)
    -- spec.nilAs：存檔裡 nil 的值在表單上當成什麼（語音下拉的「遊戲預設」＝""）；選回它就存回 nil。
    -- 共用層的下拉值原樣存，nil 對不到任何選項會顯示空白，所以在這一頁的 ctx 外面包一層
    local get, set = ctx.get, ctx.set
    ctx.get = function(spec)
        local v = get(spec)
        if v == nil and spec.nilAs ~= nil then return spec.nilAs end
        return v
    end
    ctx.set = function(spec, v)
        if spec.nilAs ~= nil and v == spec.nilAs then v = nil end
        set(spec, v)
    end
    content, refreshers = ns.Options.BuildScrollBody(scroll, Controls(), ctx)
    RefreshAll()
end

local function Init()
    if tab then return end
    tab, scroll = ns.Options.MakeFormTab(L["General"])
    Build()
end

local function StopTicker()
    if ticker then ticker:Cancel() ticker = nil end
end

ns.RegisterCallback("ShowOptionsTab", "generalTab", function(id)
    if id ~= "general" then
        if tab then tab:Hide() end
        StopTicker()
        return
    end
    Init()
    RefreshAll()
    tab:Show()
    -- 剩餘秒數每秒更新一次就夠（這只是清單，不是時間軸本身）
    StopTicker()
    ticker = C_Timer.NewTicker(1, function()
        if tab and tab:IsVisible() and tab.liveText then
            tab.liveText:SetText(LiveLines())
        else
            StopTicker()
        end
    end)
end)

ns.RegisterCallback("OptionsClosed", "generalTab", StopTicker)
