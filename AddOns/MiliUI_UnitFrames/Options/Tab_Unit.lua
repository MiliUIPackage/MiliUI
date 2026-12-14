------------------------------------------------------------
-- 「單位」分頁
--   左欄：單位清單
--   右上：元件切換列（框架 / 頭像 / 血條 / …）—— 一次只看一個元件的設定
--   右下：該元件的表單（Controls 引擎）
-- 分層方式：先挑對象，再挑部位，才不會一整面牆的拉桿。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W, Controls, Specs = ns.W, ns.Controls, ns.Specs
local PosSize, Pos = Specs.PosSize, Specs.Pos

-- ⚠ L 的 key 就是英文原文（Locales/Locale.lua 查不到就回傳 key），而且必須以**單一字面
-- 字串**直接寫在 L[...] 裡：拆段串接或先存變數再查表，九個語系檔（和 locale_audit）都會
-- 對不上而且不報錯（靜默退成英文）。
local TAG_SYNTAX_HELP = L["Syntax: [name] [level] [curhp] [maxhp] [perchp] [curmp] [maxmp] [percmp] [shields] [healabsorbs] (blank when there is no shield), [shields_short] [healabsorbs_short] (abbreviated), [class] [race] [creaturetype] [classification], [group] [group_label] (raid group as a number / with the label, blank outside a raid); conditional coloring [gray_if_dead:Dead], [class:name], [difficulty:level]."]

-- 永恆版才有值的 tag，另起一段說明：只在永恆版列，正式服的玩家不必看到用不到的語法
local TAG_SYNTAX_HELP_FOREVER = L["Forever only: [name] includes the surname unless you turn that off under Global style; [firstname] [surname] [fullname] always give the name alone / the surname alone / both; [happiness] (your hunter pet's mood as text) and [happiness:happiness] (colored by mood); the conditions unhappy / content / happy, e.g. [gray_if_happy:happiness]."]

local UNIT_LIST = {
    { key = "player",       label = L["Player"] },
    { key = "target",       label = L["Target"] },
    { key = "targettarget", label = L["Target of Target"] },
    { key = "targettargettarget", label = L["Target of Target of Target"] },
    { key = "focus",        label = L["Focus"] },
    { key = "focustarget",  label = L["Focus Target"] },
    { key = "pet",          label = L["Pet"] },
    { key = "pettarget",    label = L["Pet Target"] },
    { key = "party",        label = L["Party"] },
    { key = "partytarget",  label = L["Party Target"] },
    { key = "boss",         label = L["Boss"] },
    { key = "bosstarget",   label = L["Boss Target"] },
}

local FILL_DIRECTION_ITEMS = Specs.FILL_DIRECTION_ITEMS

-- 元件切換列（依 DB 有沒有該元件決定要不要出現）
local ELEMENT_LIST = {
    { key = "frame",      label = L["Frame"] },
    { key = "portrait",   label = L["Portrait"] },
    { key = "hpbar",      label = L["Health bar"] },
    { key = "mpbar",      label = L["Power bar"] },
    { key = "manabar",    label = L["Mana bar"] },
    -- 資源條（只有玩家框有這欄；表單內容在 Options/Tab_Resource.lua 的 ResourceForm）
    { key = "classpower", label = L["Resource bars"] },
    -- 召喚物（圖騰／雕像／生命綻放）：資料在 ns.db.units.totem，不是玩家的元件，但框掛在
    -- 玩家框底下、跟資源條同一組座標，所以一樣擺在玩家的 chip 列（內容在 Options/Tab_Totem.lua）
    { key = "totem",      label = L["Summons"] },
    { key = "castbar",    label = L["Cast bar"] },
    { key = "buffs",      label = L["Buffs"] },
    { key = "debuffs",    label = L["Debuffs"] },
    -- 重要減益與減傷：只有隊伍框的預設值有這兩個鍵（其他單位不出現）
    { key = "important",  label = L["Important debuffs"] },
    { key = "defensives", label = L["Defensives"] },
    { key = "icons",      label = L["Icons"] },
    { key = "inspect",    label = L["Inspect"] },
    { key = "texts",      label = L["Text"] },
}

------------------------------------------------------------
-- 左欄與 chip 列的尺寸
--
-- 兩排的字都是會被翻譯的，而兩邊都沒有多的橫向空間可以拿：左欄右邊就是分隔線，
-- 再過去那 520 的表單寬是照最擠的一列量到的極限（見 Libs/MiliUIWidgets/Env.lua）。
-- 所以兩排都改成「橫的放不下就往下長」：單位鈕字換行、按鈕長高，chip 整顆換到下一排。
--
-- 左欄寬度照中文最長的那顆「目標的目標的目標」（8 個字）一行放得下來定（使用者指定）：
-- 原本按鈕 106 寬會換成兩行，加 28 ⇒ 134。這 28 是把整個視窗加寬換來的（Options/Panel.lua 的
-- PANEL_W 700 → 728），分隔線與右邊整塊一起往右推，表單區的 520 不變。歐語更長的照舊換行。
------------------------------------------------------------
local UNIT_COL_EXTRA = 28
local UNIT_BTN_W, UNIT_BTN_H, UNIT_BTN_GAP = 106 + UNIT_COL_EXTRA, 24, 4
local UNIT_BTN_X, UNIT_BTN_TOP = 12, -14

local CHIP_H         = 20
local CHIP_MIN_W     = 40      -- 兩個中文字的下限
local CHIP_TEXT_PAD  = 16      -- chip 的字左右各留一半
local CHIP_GAP_X     = 3
local CHIP_GAP_Y     = 3
local CHIP_ROW_PAD   = 2       -- chipRow 比 chip 本身高出來的那一點（單排＝20+2＝22）
local CHIP_ROW_X     = 140 + UNIT_COL_EXTRA     -- chipRow 左緣離分頁左緣
local CHIP_ROW_R     = 12      -- chipRow 右緣離分頁右緣
-- 換排的門檻比 chipRow 本身寬一點：最後一顆可以伸進右邊留白的這幾 px 再換排。
-- 繁中全展開 544 / 548 是剛好卡邊的，字寬的估算只要差 4px 就會變成兩排 —— 而改成
-- 換排之前，多那幾 px 只是伸進 12px 的留白、肉眼看不出來。留 4px 不碰視窗邊框。
local CHIP_ROW_SLACK = 8

local tab, scroll
local currentUnit, currentElement = "player", "frame"
local elementChips = {}
local chipHighlight
local panels = {}          -- [unitKey .. "/" .. elementKey] = { frame, refreshers, height }

-- 這個單位的這個元件要不要出現在 chip 列（RefreshChips、FocusUnitElement、設定搜尋共用）：
--   DB 有這欄 且 這個職業真的有註冊該元件（職業資源條只對六個職業註冊，
--   薩滿看到卻調了沒反應會很困惑）
--   資源條另外要「這個專精（型態）有副資源可顯示」—— 沒有的話整顆 chip 不出現。
--   候選清單會變（換專精／型態／天賦），變的時候 ClassPower.lua 的 Reevaluate 會
--   Fire("ResourceCandidatesChanged")，見檔案底部的訂閱
--   召喚物不是元件（資料在 units.totem）：只在玩家單位、而且這個職業會放東西進圖騰欄位
--   （ns.TOTEM_CLASSES，Elements/Totems.lua 是唯一來源；別的職業調了沒反應）才出現
local function ElementVisible(els, key, unitKey)
    if key == "frame" then return true end
    if key == "totem" then
        return unitKey == "player" and ns.TOTEM_CLASSES ~= nil and ns.TOTEM_CLASSES[ns.playerClass] == true
               and type(ns.db.units.totem) == "table"
    end
    if not els or els[key] == nil or ns.Elements[key] == nil then return false end
    if key == "classpower" then
        return ns.ResourceCandidates ~= nil and #ns.ResourceCandidates() > 0
    end
    return true
end

------------------------------------------------------------
-- 各元件的表單 spec
------------------------------------------------------------
-- 自由排列的「排回一直線」鈕：把每一格的座標丟掉、照方向與間距從第一格重新排（Core/UnitFrame.lua 的 ns.SeedFreeSlots）。
-- ⚠ 同下面的測試鈕：要宣告在 FrameSpecs 之前（寫在後面的話 FrameSpecs 抓到的是同名全域 nil）
-- 沒開自由排列時沒有東西可重排 ⇒ 變暗點不動。custom 列的 refresh 只在開面板時跑，所以另外聽 SettingsApplied
-- （開關被點之後會來）；面板重建時同一個鍵蓋掉上一顆按鈕的處理器
local function FreeLayoutSeed(unitKey, reset)
    local udb = ns.GetUnitDB(unitKey)
    if not (udb and udb.frame) then return end
    if reset then udb.frame.slots = {} end
    ns.SeedFreeSlots({ db = udb, unitKey = unitKey })
end
local function FreeLayoutResetRow(unitKey)
    return function(parent, x, y)
        local btn = W.CreateButton(parent, L["Line up again"], "normal", 200, 22)
        btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
        btn:SetScript("OnClick", function()
            local udb = ns.GetUnitDB(unitKey)
            if not (udb and udb.frame and udb.frame.freeLayout) then return end
            FreeLayoutSeed(unitKey, true)
            ns.ApplySettings(unitKey)
        end)
        local function Update()
            local udb = ns.GetUnitDB(unitKey)
            local on = udb and udb.frame and udb.frame.freeLayout and true or false
            btn:SetEnabled(on)
            btn:SetAlpha(on and 1 or 0.4)
        end
        Update()
        ns.RegisterCallback("SettingsApplied", "freeLayoutReset_" .. unitKey, function(key)
            if key == unitKey then Update() end
        end)
        return 30, Update
    end
end

-- 驅散類型高亮的「測試」鈕：真的去中減益才看得到太麻煩，而且設定面板開著時真實框
-- 是藏著的 ⇒ 在預覽孿生上把六種顏色輪播一遍（Elements/DispelHighlight.lua 的 DH.Test）。
-- ⚠ 要宣告在 FrameSpecs 之前：local 寫在後面的話，FrameSpecs 裡抓到的是同名全域 nil
local DISPEL_TEST_SECONDS = 5
local function DispelTestRow(unitKey)
    return function(parent, x, y)
        local btn = W.CreateButton(parent, L["Test for %d seconds"]:format(DISPEL_TEST_SECONDS), "normal", 200, 22)
        btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
        btn:SetScript("OnClick", function()
            ns.DispelHighlight.Test(unitKey, DISPEL_TEST_SECONDS)
        end)
        return 30
    end
end

------------------------------------------------------------
-- 「顯示時機」開放給哪些單位
--
-- 這三個時機問的是「你手上有沒有那個東西」，所以只對**單位一直存在**的框有意義：
-- 玩家框與寵物框不會因為沒目標而消失，需要一個條件來決定要不要出現。
-- 目標／目標的目標這一串框則是「存在＝你已經有目標」（unit watch 管的），
-- 再加一條「有目標才顯示」是純空轉的驅動 —— 但「有敵對目標」對它們仍然有意義
-- （分得出友方目標與敵方目標），所以那條照開。
--
-- ⚠ 沒開放的單位若**現值是 true**（v19 遷移從舊設定帶過來的）照樣要列出來，
-- 不然那個狀態就沒有介面關得掉。表單清單是開分頁時建一次、之後快取重用，
-- 所以關掉之後那一列要換分頁才會消失 —— 可接受，不為它加重建邏輯。
local SHOW_WHEN_UNITS = {
    visShowTarget = { player = true, pet = true },
    visShowEnemy  = { player = true, pet = true, target = true,
                      targettarget = true, targettargettarget = true },
    visShowFocus  = { player = true, pet = true },
}

local function ShowWhenToggle(list, unitKey, fdb, key, label)
    if SHOW_WHEN_UNITS[key][unitKey] or (fdb and fdb[key]) then
        tinsert(list, { type = "toggle", root = "frame", key = key, label = label })
    end
end

------------------------------------------------------------
-- 位置：錨定到哪個框（frame.anchor）＋ 雙九宮格 ＋ 位移
--
-- 「錨定到」下拉：第一項「無（畫面）」，其餘是別的 MUF 單位框（候選規則見 AnchorCandidates）。
-- 雙九宮格（共用層 W.CreateAnchorPicker）：錨定中讀寫 anchor.point／relPoint，選「無」時讀寫
-- frame.point／relPoint（框的哪一點貼畫面的哪一點）。位移只出現一組：錨定中是 anchor.x／y，
-- 「無」就是原本的「位置」（frame.x／y）。錨定中的備用位置（宿主沒生出來時用）收起來不顯示。
--
-- 切換時的位置規則（使用者定案）：
--   無 → 單位、單位 A → 單位 B：照兩個框**現在**的畫面矩形換算等價貼法（DB.AnchorBetween），畫面位置不變
--   單位 → 無：把現在的畫面位置寫回 frame.x／y（照 frame.point／relPoint 量），畫面位置不變
--   「無」時改九宮格：x／y 跟著換算，畫面位置不變（換的只是解析度／UI 縮放改變時黏著哪一邊）
--   錨定時改九宮格：x／y 不動，框照新的兩個點貼過去（同 MiliUI_CooldownManager；示意圖才是真的）
-- 矩形一律照設定值純算（ns.UnitScreenRect），不讀框的即時幾何。
------------------------------------------------------------
local ANCHOR_NONE = "__none"

-- 九個點的名字（錨定語境：「上緣中點」「左上角」比單字「上」「左上」清楚）
local ANCHOR_POINT_NAMES = {
    TOPLEFT     = L["top-left corner"],
    TOP         = L["top edge midpoint"],
    TOPRIGHT    = L["top-right corner"],
    LEFT        = L["left edge midpoint"],
    CENTER      = L["center"],
    RIGHT       = L["right edge midpoint"],
    BOTTOMLEFT  = L["bottom-left corner"],
    BOTTOM      = L["bottom edge midpoint"],
    BOTTOMRIGHT = L["bottom-right corner"],
}

local function ActiveAnchor(unitKey)
    local udb = ns.GetUnitDB(unitKey)
    local a = udb and udb.frame and udb.frame.anchor
    if type(a) == "table" and a.on and type(a.to) == "string" and a.to ~= unitKey then return a end
    return nil
end

-- 表單結構跟著「錨不錨、錨誰」變（九宮格的目標名、位移列綁哪張表）：建表時記下來，變了就重建
local function AnchorSig(unitKey)
    local a = ActiveAnchor(unitKey)
    return a and ("on:" .. a.to) or "off"
end

-- fromKey 順著（開著的）錨定鏈往上走，會不會走到 targetKey
local function ChainReaches(fromKey, targetKey)
    local seen, key = {}, fromKey
    while key and not seen[key] do
        if key == targetKey then return true end
        seen[key] = true
        local a = ActiveAnchor(key)
        key = a and a.to or nil
    end
    return false
end

-- 候選：排除自己、排除會錨成一圈的（目標直接或間接錨在自己身上）；
-- 多格單位只能選另一個多格單位（第 n 格貼第 n 格），單格單位什麼都能選（選到多格的＝貼第 1 格）
local function AnchorCandidates(unitKey)
    local items = { { text = L["None (screen)"], value = ANCHOR_NONE } }
    local multi = ns.MULTI_UNIT_KEYS[unitKey]
    for _, u in ipairs(UNIT_LIST) do
        local key = u.key
        if key ~= unitKey and type(ns.db.units[key]) == "table"
                and (not multi or ns.MULTI_UNIT_KEYS[key])
                and not ChainReaches(key, unitKey) then
            tinsert(items, { text = u.label, value = key })
        end
    end
    -- 存檔裡已經錨著、但照規則不該出現的（匯入的設定檔…）也列出來，下拉才顯示得出現值
    local a = ActiveAnchor(unitKey)
    if a then
        local found = false
        for _, it in ipairs(items) do if it.value == a.to then found = true break end end
        if not found then tinsert(items, { text = ns.UNIT_LABELS[a.to] or a.to, value = a.to }) end
    end
    return items
end

local function FrameName(key)
    return L["%s frame"]:format(ns.UNIT_LABELS[key] or key)
end

-- 框架表單現在那一份的所有控件重讀一次（「無」時改九宮格會連 x／y 一起改，位移那兩格要跟上）。
-- 不重建：只是值變了，結構沒變
local function RefreshFramePanel(unitKey)
    local p = panels[unitKey .. "/frame"]
    if p then for _, fn in ipairs(p.refreshers) do fn() end end
end

-- 「錨定到」換了：位置不變的換算（規則見這一節開頭）
local function SetAnchorTarget(unitKey, value)
    if InCombatLockdown() then return end
    local udb = ns.GetUnitDB(unitKey)
    local f = udb and udb.frame
    if type(f) ~= "table" then return end
    -- 選回同一個：什麼都不做（不然會照換算重挑一組點，蓋掉玩家自己選的九宮格）
    local now = ActiveAnchor(unitKey)
    if (now and now.to or ANCHOR_NONE) == (value or ANCHOR_NONE) then return end
    local cur = ns.UnitScreenRect(unitKey)
    if not cur then return end
    local DB = ns.DB
    local pw, ph = UIParent:GetWidth(), UIParent:GetHeight()
    -- 備用位置（不錨定、或宿主沒生出來時用）一律寫成現在的位置：切回「無」或宿主不在時都不會跳
    local sp, sr = DB.ScreenPoints(f)
    local fx, fy = DB.OffsetFor(cur, sp, DB.ScreenRect(pw, ph), sr)
    f.x, f.y = DB.Round2(fx), DB.Round2(fy)
    if value == ANCHOR_NONE or value == nil then
        if type(f.anchor) == "table" then f.anchor.on = false end
    else
        local host = ns.UnitScreenRect(value)
        if not host then return end
        local p, r, x, y = DB.AnchorBetween(cur, host)
        local a = type(f.anchor) == "table" and f.anchor or {}
        a.on, a.to, a.point, a.relPoint, a.x, a.y, a.side = true, value, p, r, x, y, nil
        f.anchor = a
    end
    -- 表單結構變了：延一幀重建（現在還在下拉的處理器裡，不能當場拆它的父框）
    ns.Options.RebuildUnitPanel(unitKey, "frame", true)
end

-- 九宮格點了
local function SetAnchorPoints(unitKey, point, relPoint)
    if InCombatLockdown() then return end
    local udb = ns.GetUnitDB(unitKey)
    local f = udb and udb.frame
    if type(f) ~= "table" then return end
    local DB = ns.DB
    local a = ActiveAnchor(unitKey)
    if a then
        -- 錨定中：位移不動，框照新的兩個點貼過去
        a.point, a.relPoint, a.side = point, relPoint, nil
    else
        -- 不錨定：換算位移，畫面位置不變
        local cur = ns.UnitScreenRect(unitKey)
        local pw, ph = UIParent:GetWidth(), UIParent:GetHeight()
        f.point, f.relPoint = point, relPoint
        if cur then
            local x, y = DB.OffsetFor(cur, point, DB.ScreenRect(pw, ph), relPoint)
            f.x, f.y = DB.Round2(x), DB.Round2(y)
        end
    end
    ns.ApplySettings(unitKey)
    RefreshFramePanel(unitKey)
end

local function AnchorPickerRow(unitKey)
    return { type = "custom", label = L["Anchor points"], build = function(parent, x, y, width)
        local a = ActiveAnchor(unitKey)
        local screen = a == nil
        local selfName = FrameName(unitKey)
        local targetName = screen and L["Screen"] or FrameName(a.to)
        local function SizeOf(key)
            local u = ns.GetUnitDB(key)
            local fdb = u and u.frame or {}
            local sc = (tonumber(fdb.scale) or 100) / 100
            return { (tonumber(fdb.w) or 100) * sc, (tonumber(fdb.h) or 30) * sc }
        end
        local picker = W.CreateAnchorPicker(parent, {
            width = width,
            selfName = selfName,
            selfTitle = L["%s's"]:format(selfName),
            targetName = targetName,
            targetTitle = L["%s's"]:format(targetName),
            targetIsScreen = screen,
            selfSize = function() return SizeOf(unitKey) end,
            targetSize = function()
                if screen then return { UIParent:GetWidth(), UIParent:GetHeight() } end
                return SizeOf(a.to)
            end,
            joinText = L["sits on →"],
            pointNames = ANCHOR_POINT_NAMES,
            sentence = function(p, r)
                return L["%s sits on %s."]:format(
                    L["%s's %s"]:format(selfName, ANCHOR_POINT_NAMES[p] or p),
                    L["%s's %s"]:format(targetName, ANCHOR_POINT_NAMES[r] or r))
            end,
            get = function()
                local cur = ActiveAnchor(unitKey)
                if cur then return ns.DB.AnchorPoints(cur) end
                local u = ns.GetUnitDB(unitKey)
                return ns.DB.ScreenPoints(u and u.frame)
            end,
            set = function(p, r) SetAnchorPoints(unitKey, p, r) end,
        })
        picker:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 6)
        return picker.height + 12, function()
            picker:SetEnabled(not InCombatLockdown())
            picker:Refresh()
        end
    end }
end

local function PositionSpecs(unitKey)
    local a = ActiveAnchor(unitKey)
    local list = {
        { type = "dropdown", label = L["Anchor to"],
          items = function() return AnchorCandidates(unitKey) end,
          get = function() local cur = ActiveAnchor(unitKey) return cur and cur.to or ANCHOR_NONE end,
          set = function(v) SetAnchorTarget(unitKey, v) end },
        { type = "text", label = L["Pick another unit frame to stick this one to; it then moves with that frame. Party and boss frames can only follow another party or boss unit, each frame following its matching one. Switching keeps the frame where it is on screen."] },
        AnchorPickerRow(unitKey),
    }
    if a then
        tinsert(list, { type = "text", label = L["Changing the points moves this frame to the new spot; the offset stays the same."] })
        tinsert(list, { type = "numbers", root = "frame", sub = "anchor", label = L["Offset"],
                        fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } })
        tinsert(list, { type = "text", label = L["Measured from the point picked on that frame. Dragging the frame adjusts it too."] ..
                                         L["Click into a number box and use the mouse wheel to nudge it (Shift for ×10)."] })
    else
        tinsert(list, { type = "text", label = L["Changing the points keeps the frame where it is; they decide which part of the screen it holds on to when the resolution or UI scale changes."] })
        tinsert(list, { type = "numbers", root = "frame", label = L["Position"], fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } })
        tinsert(list, { type = "text", label = L["Measured from the point picked on the screen. You can also drag the frame in Edit Mode."] ..
                                         L["Click into a number box and use the mouse wheel to nudge it (Shift for ×10)."] })
    end
    return list
end

local function FrameSpecs(unitKey)
    local list = {
        { type = "toggle", root = "unit", key = "enabled", label = L["Enable this unit frame"] },
        { type = "text", label = L["Blizzard's own frame does not come back on its own after disabling; /reload is needed"] },
        { type = "header", label = L["Position and size"] },
    }
    for _, spec in ipairs(PositionSpecs(unitKey)) do tinsert(list, spec) end
    tinsert(list, { type = "numbers", root = "frame", label = L["Size"], fields = { { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } })
    tinsert(list, { type = "slider", root = "frame", key = "scale", label = L["Scale (%)"], min = 50, max = 200, step = 1 })
    tinsert(list, { type = "text", label = L["100 is the original size, multiplied by the global scale on the General tab. Everything on the frame scales with it, including the resource and mana bars anchored below; the frame grows around its center, so the position stays put."] })
    local udb = ns.GetUnitDB(unitKey)
    -- ⚠ 「啟用此單位框」與它的說明永遠是表單的頭兩列（使用者指定）：其他東西一律插在它們後面。
    --   放在樣式那一節底下的話，那個勾選看起來像是樣式的一部分。
    local at = 3
    -- 隊伍框預設關，而且一開就會藏掉暴雪的隊伍框：啟用開關底下接著講清楚它是什麼、什麼時候出現
    if unitKey == "party" then
        tinsert(list, at, { type = "text", label = L["Off by default. Shows the other members of a 5-player party, plus yourself when Include yourself is on; hidden in raids. Turning it on hides the default party frames."] })
        at = at + 1
    end
    -- 樣式快速選擇（Options/StylePicker.lua）：啟用開關（與隊伍那行說明）之後，每個單位框都有
    local picker = ns.Options.StylePicker
    if picker and ns.Styles and ns.Styles.Supports(unitKey) then
        for i, spec in ipairs(picker.Specs(unitKey)) do
            tinsert(list, at + i - 1, spec)
        end
    end
    if ns.MULTI_UNIT_KEYS[unitKey] then
        -- 同一節（方向／間距）首領與隊伍共用，只有標題換
        tinsert(list, { type = "header", label = (unitKey == "party" or unitKey == "partytarget") and L["Party member layout"] or L["Multiple boss layout"] })
        -- 隊伍框包含自己（Core/PartySelf.lua）：三個開關都存在隊伍框這一份，隊伍的目標照它（自己那格也有目標條）
        if unitKey == "party" then
            local INCLUDE_SELF = { root = "frame", key = "includeSelf" }
            tinsert(list, { type = "toggle", root = "frame", key = "includeSelf", label = L["Include yourself"] })
            tinsert(list, { type = "text", label = L["Adds a slot for you. With Party Target on, your slot gets a target bar too."] })
            tinsert(list, { type = "toggle", root = "frame", key = "selfFirst", requires = INCLUDE_SELF,
                            label = L["Put yourself first"] })
            tinsert(list, { type = "text", label = L["Off: your slot follows the last party member and moves as people join or leave (out of combat)."] })
            tinsert(list, { type = "toggle", root = "frame", key = "selfWhenSolo", requires = INCLUDE_SELF,
                            label = L["Show yourself when not in a group"] })
            tinsert(list, { type = "text", label = L["Your slot (and its target bar) stays up while solo; still hidden in raids."] })
        end
        -- 依職責排格（只有隊伍框有這個鍵，Core/PartySelf.lua 的 PS.RoleSlots）
        if unitKey == "party" then
            tinsert(list, { type = "toggle", root = "frame", key = "roleSlots", label = L["Arrange by role"] })
            tinsert(list, { type = "text", label = L["Tank first, then healer, then damage dealers. With Free layout on, the slots are fixed instead: slot 1 is the tank, slot 2 the healer, slots 3 to 5 damage dealers, and a slot stays empty when nobody fills it. Frames move when you are out of combat."] })
        end
        -- 自由排列（只有隊伍框有這個鍵，Core/UnitFrame.lua 的 ns.FreeSlot）：開了之後方向與間距不作用 ⇒ 那三列變暗。
        -- 打開的當下把每一格寫成現在直線排法的位置（畫面不跳，之後各拖各的）；關掉不丟座標，再打開就回到上次擺的
        local LINE_ONLY
        if unitKey == "party" then
            LINE_ONLY = { root = "frame", key = "freeLayout", invert = true }
            tinsert(list, { type = "toggle", root = "frame", key = "freeLayout", label = L["Free layout"],
                            set = function(v)
                                local u = ns.GetUnitDB(unitKey)
                                u.frame.freeLayout = v and true or false
                                if v then FreeLayoutSeed(unitKey, false) end
                            end })
            tinsert(list, { type = "text", label = L["Each slot is placed on its own: drag any slot in Edit Mode or with this window open. Slots start where the line layout put them; direction and spacing below stop applying."] })
            tinsert(list, { type = "custom", label = "", build = FreeLayoutResetRow(unitKey), h = 30 })
        end
        tinsert(list, { type = "dropdown", root = "frame", key = "growth", label = L["Grow direction"], requires = LINE_ONLY,
                        items = { { text = L["Downward"], value = "DOWN" }, { text = L["Upward"], value = "UP" },
                                  { text = L["Rightward"], value = "RIGHT" }, { text = L["Leftward"], value = "LEFT" } } })
        local auto = udb and udb.frame and udb.frame.autoSpacing
        if auto then
            -- 自動步距（隊伍框）：框高與有開的光環列自動算，這裡調的只是剩下的空隙（ns.AutoStackStep）
            tinsert(list, { type = "slider", root = "frame", key = "stackGap", label = L["Spacing"], min = 0, max = 60, requires = LINE_ONLY })
        else
            tinsert(list, { type = "slider", root = "frame", key = "spacing", label = L["Spacing"], min = 20, max = 120, requires = LINE_ONLY })
        end
        -- 橫排的間距另存一份（hSpacing＝格與格之間的空隙），理由見 ns.ApplyFramePosition
        tinsert(list, { type = "slider", root = "frame", key = "hSpacing", label = L["Horizontal gap"], min = 0, max = 100, requires = LINE_ONLY })
        if auto then
            tinsert(list, { type = "text", label = L["When stacking up or down, room for the frame and for whichever buff and debuff rows are turned on is added automatically; Spacing is the empty space left between them. Horizontal gap is the empty space between frames when laid out left or right."] })
        else
            tinsert(list, { type = "text", label = L["Spacing is used when stacking up or down, measured from one frame's top to the next. Horizontal gap is the empty space between frames when laid out left or right."] })
        end
    end
    ------------------------------------------------------------
    -- 顯示條件
    --
    -- 一句話規則：任一「限制條件」不符 ⇒ 藏；否則任一「顯示時機」成立 ⇒ 顯示；
    -- 顯示時機全不勾 ⇒ 一直顯示。（產生巨集字串的地方在 Core/Visibility.lua）
    ------------------------------------------------------------
    local fdb = ns.GetUnitDB(unitKey).frame
    tinsert(list, { type = "header", label = L["When to show"] })
    tinsert(list, { type = "text", label = L["Any one of these is enough to show the frame; with none checked it always shows."] })
    tinsert(list, { type = "toggle", root = "frame", key = "visShowCombat",
                    label = L["In combat"] })
    ShowWhenToggle(list, unitKey, fdb, "visShowTarget", L["With a target"])
    ShowWhenToggle(list, unitKey, fdb, "visShowEnemy", L["With a hostile target"])
    ShowWhenToggle(list, unitKey, fdb, "visShowFocus", L["With a focus target"])

    tinsert(list, { type = "header", label = L["Restrictions"] })
    tinsert(list, { type = "text", label = L["These take priority: if any one of them does not match, the frame is hidden."] })
    tinsert(list, { type = "toggle", root = "frame", key = "visHideMounted",
                    label = L["Hide while mounted"] })
    tinsert(list, { type = "text", label = L["Druid travel, aquatic and flight forms count as mounted."] })
    tinsert(list, { type = "toggle", root = "frame", key = "visHideCombat",
                    label = L["Hide in combat"] })
    tinsert(list, { type = "toggle", root = "frame", key = "visOnlyInstances",
                    label = L["Only in instances"] })
    tinsert(list, { type = "text", label = L["Dungeons, raids, scenarios, arenas and battlegrounds."] })
    tinsert(list, { type = "dropdown", root = "frame", key = "visGroup", label = L["Group"], items = {
        { text = L["Any"],              value = "any" },
        { text = L["Solo only"],        value = "solo" },
        { text = L["In a group"],       value = "group" },
        { text = L["In a party only"],  value = "party" },
        { text = L["In a raid only"],   value = "raid" },
    } })
    tinsert(list, { type = "text", label = L["Hidden frames stop updating entirely, so conditions cost nothing while they hide the frame."] })
    -- 只開放玩家框：墊底按鈕的 unit 固定是框自己的 token，其他框（目標、首領…）藏著時
    -- 點下去選的是「現在的目標」之類的東西，沒有意義；寵物框單位可能不存在。
    if unitKey == "player" then
        tinsert(list, { type = "toggle", root = "frame", key = "clickWhenHidden",
                        label = L["Clickable while hidden"] })
        tinsert(list, { type = "text", label = L["Clicking its usual spot still targets you."] })
    end

    ------------------------------------------------------------
    -- 淡出與高亮
    ------------------------------------------------------------
    tinsert(list, { type = "header", label = L["Fade"] })
    -- 玩家框不給超出距離：自己永遠在距離內，勾了也不會有任何效果
    local hasRange = unitKey ~= "player"
    if hasRange then
        tinsert(list, { type = "toggle", root = "frame", key = "fadeOutOfRange",
                        label = L["Fade when out of range"] })
        tinsert(list, { type = "text", label = L["Fades the whole frame when the unit is beyond your reach. Transparency is set globally under General."] })
    end
    tinsert(list, { type = "toggle", root = "frame", key = "fadeOutOfCombat",
                    label = L["Fade out of combat"] })
    tinsert(list, { type = "text", label = L["Fades the whole frame while you are not in combat. Transparency is set globally under General."] })
    if hasRange then
        tinsert(list, { type = "text", label = L["With both on, whichever is more transparent wins."] })
    end
    -- 脫戰淡出的例外：子標題靠右對齊標籤欄，讀起來是「脫戰淡出」底下的一組；
    -- 沒勾脫戰淡出時兩個例外沒有作用 ⇒ requires 讓它們變暗點不動
    local OOC_FADE = { root = "frame", key = "fadeOutOfCombat" }
    tinsert(list, { type = "header", label = L["Out of combat exceptions"], nested = true })
    tinsert(list, { type = "toggle", root = "frame", key = "oocShowWhenHurt", requires = OOC_FADE,
                    label = L["Stay visible while health is not full"] })
    tinsert(list, { type = "text", label = L["The frame stays fully visible until health is back to full. Needs the health bar."] })
    tinsert(list, { type = "toggle", root = "frame", key = "oocShowWithTarget", requires = OOC_FADE,
                    label = L["Stay visible while you have a target"] })
    tinsert(list, { type = "text", label = L["With both on and out-of-combat transparency at 0, the frame only shows in combat, with a target, or while health is not full."] })

    tinsert(list, { type = "header", label = L["Backdrop"] })
    tinsert(list, { type = "toggle", root = "frame", key = "panel", label = L["Backdrop panel"] })
    tinsert(list, { type = "text", label = L["Fills the frame rectangle with translucent black and a 1px border in your class color."] })
    -- 底板的樣式（Core/UnitFrame.lua 的 ns.ApplyPanel）：一般＝上面那句說的；像素＝缺角黑框＋深紫內填＋斜面（像素樣式）；
    -- 霓虹＝兩個角切角的深色內填＋掃描線＋跟著血條色的外框與光暈（霓虹樣式；切角大小與方向由樣式給、不開放）
    tinsert(list, { type = "dropdown", root = "frame", key = "panelStyle", label = L["Backdrop style"], items = {
        { text = L["HUD"],   value = "hud" },
        { text = L["Pixel"], value = "pixel" },
        { text = L["Neon"],  value = "neon" },
    } })
    tinsert(list, { type = "slider", root = "frame", key = "panelAlpha", label = L["Backdrop opacity"], min = 0, max = 1, step = 0.05 })

    -- 框後面的墨跡（Core/Ink.lua）。值就是水墨樣式的 id；四款水墨樣式會打開，其他樣式也能自己加。
    -- 水彩（水彩樣式）也是這一格：整張上血條的填充色、不用墨色。
    -- 朱色給朱墨與印章頭像框（朱印樣式）用：表單的 requires 只支援勾選、只看真假，比不了「ink 是不是 zhu」⇒ 不閘，用一行灰字講
    tinsert(list, { type = "header", label = L["Ink"] })
    tinsert(list, { type = "dropdown", root = "frame", key = "ink", label = L["Ink"], items = {
        { text = L["None"],          value = "none" },
        { text = L["Ink splash"],    value = "splash" },
        { text = L["Ink wash"],      value = "wash" },
        { text = L["Vermilion ink"], value = "zhu" },
        { text = L["Single stroke"], value = "stroke" },
        { text = L["Watercolor"],    value = "watercolor" },
    } })
    tinsert(list, { type = "text", label = L["Brush-stroke art behind the frame. The four ink styles turn it on; it can be added to any other style too."] })
    tinsert(list, { type = "slider", root = "frame", key = "inkAlpha", label = L["Ink opacity"], min = 0, max = 1, step = 0.05 })
    -- 透明度走上面的滑桿，色票不給 alpha（兩個地方調同一件事會互相打架）
    tinsert(list, { type = "color", root = "frame", key = "inkColor", label = L["Ink color"], hasAlpha = false })
    tinsert(list, { type = "color", root = "frame", key = "inkAccent", label = L["Accent color"], hasAlpha = false })
    tinsert(list, { type = "text", label = L["The accent color is used by Vermilion ink and the Seal portrait frame. Watercolor follows the health bar color instead of the ink color."] })

    tinsert(list, { type = "header", label = L["Mouseover"] })
    tinsert(list, { type = "toggle", root = "frame", key = "highlight",
                    label = L["Highlight border"] })
    tinsert(list, { type = "text", label = L["Draws a border around the frame while the cursor is over it. Color and thickness are set globally under General."] })
    -- 目標框自己永遠是目標，這個選項對它沒有意義
    if unitKey ~= "target" then
        tinsert(list, { type = "toggle", root = "frame", key = "targetHighlight",
                        label = L["Target border"] })
        tinsert(list, { type = "text", label = L["Draws a border around the health and power bars while this unit is your target. Color and thickness are set globally under General."] })
    end

    -- 驅散類型高亮（Elements/DispelHighlight.lua）。跟滑鼠高亮一樣是框外的提示（v31 起是會呼吸的光暈），
    -- 所以緊接在它後面
    -- 「某某的目標」沒有這一節：那些框上這個功能整個不提供（理由見 Elements/DispelHighlight.lua 的 IsOn）
    if not ns.INDIRECT_UNIT_KEYS[unitKey] then
        tinsert(list, { type = "header", label = L["Debuff type highlight"] })
        tinsert(list, { type = "toggle", root = "frame", key = "dispelHighlight",
                        label = L["Color by type"] })
        tinsert(list, { type = "text", label = L["While the unit has a Magic, Curse, Disease, Poison or Bleed debuff, a pulsing glow in that type's color appears around the outside of the frame. Hostile units show Enrage instead. Colors, glow size and pulsing are set globally under General."] })
        tinsert(list, { type = "custom", label = "", build = DispelTestRow(unitKey) })
    end

    tinsert(list, { type = "header", label = L["Reset"] })
    tinsert(list, { type = "button", label = L["Restore defaults"], text = L["Restore everything for this unit"], color = "red",
                    confirm = L["Restore every setting for \"%s\" to its default?"]
                              :format(ns.UNIT_LABELS[unitKey] or unitKey),
                    onClick = function()
                        ns.DB.ResetUnit(unitKey)
                        -- 試穿中按恢復預設：孿生要回到（剛恢復的）存檔，不是繼續穿著樣式
                        ns.Preview.ClearOverride(unitKey, true)
                        ns.ApplySettings(unitKey)
                    end })
    tinsert(list, { type = "text", label = L["Resets only this unit (position, elements, text). Other units and global styling are untouched."] })
    return list
end

------------------------------------------------------------
-- 文字清單（框層 elements.texts／血條 hpbar.texts／能量條 mpbar.texts，見 Elements/Texts.lua）
--
-- 三個清單同一套表單：每條八個控件＋「刪除」，清單尾端一顆「新增文字」。
-- spec 的定址：框層 sub = "texts", index = i；條 sub = 條名, sub2 = "texts", index = i
-- （Controls.Resolve 照 sub → sub2 → index 一層層往下取，見 BuildPanel 的 ctx）。
--
-- 新增／刪除改的是條目**數**，表單結構跟著變 ⇒ 走 ApplySettings，由底部的
-- SettingsApplied 比對條數、丟掉快取重建（見 TextCountOf）。
------------------------------------------------------------
-- 清單的設定陣列。create：條的表在但 texts 缺 → 建一張空的
local function TextArray(unitKey, listName, create)
    local udb = ns.GetUnitDB(unitKey)
    local els = udb and udb.elements
    if type(els) ~= "table" then return nil end
    local owner = els
    if listName ~= "texts" then
        owner = els[listName]
        if type(owner) ~= "table" then return nil end
    end
    if type(owner.texts) ~= "table" then
        if not create then return nil end
        owner.texts = {}
    end
    return owner.texts
end

-- 面板快取記的條數：每個面板只記**自己那個清單**的（其他元件的面板不記）
local TEXT_PANEL_LISTS = { texts = true, hpbar = true, mpbar = true }
local function TextCountOf(unitKey, listName)
    local arr = TextArray(unitKey, listName)
    return arr and #arr or 0
end

-- 文字底板的樣式（Elements/Texts.lua）：一般（半透明黑底＋1px 邊）／斜切（斜切樣式的名牌）／
-- 粗框、粗框（深）（新粗獷的白底名牌與黑底數字牌：粗黑框＋硬陰影，字色與描邊照這條文字自己的設定）
-- 緞帶（紋章的名字底板：燕尾兩端、深色的單位色、外框；外框色由樣式給、不開放）
-- 宣紙（朱印的名條：撕邊的米色宣紙、保留紙色；字色照這條文字自己的設定。右側內距 boxPadR 由樣式給、不開放）
local BOX_STYLE_ITEMS = {
    { text = L["Plain"],       value = "plain" },
    { text = L["Slanted"],     value = "slant" },
    { text = L["Bold"],        value = "brutal" },
    { text = L["Bold (dark)"], value = "brutalDark" },
    { text = L["Ribbon"],      value = "ribbon" },
    { text = L["Rice paper"],  value = "paper" },
}

local function TextListSpecs(list, unitKey, listName)
    local sub, sub2 = listName, nil
    if listName ~= "texts" then sub2 = "texts" end
    local count = TextCountOf(unitKey, listName)
    for i = 1, count do
        tinsert(list, { type = "header", label = L["Text %d"]:format(i) })
        tinsert(list, { type = "toggle", sub = sub, sub2 = sub2, index = i, key = "enabled", label = L["Show"] })
        tinsert(list, { type = "input", sub = sub, sub2 = sub2, index = i, key = "pattern", label = L["Content"] })
        tinsert(list, { type = "numbers", sub = sub, sub2 = sub2, index = i, label = L["Position and size"],
                        fields = { { key = "x", label = "X" }, { key = "y", label = "Y" }, { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } })
        tinsert(list, { type = "slider", sub = sub, sub2 = sub2, index = i, key = "size", label = L["Font size"], min = 6, max = 32 })
        tinsert(list, { type = "dropdown", sub = sub, sub2 = sub2, index = i, key = "flags", label = L["Outline"], items = Specs.FLAGS_ITEMS })
        tinsert(list, { type = "dropdown", sub = sub, sub2 = sub2, index = i, key = "justifyH", label = L["Horizontal align"], items = Specs.JUSTIFY_H_ITEMS })
        tinsert(list, { type = "dropdown", sub = sub, sub2 = sub2, index = i, key = "justifyV", label = L["Vertical align"], items = Specs.JUSTIFY_V_ITEMS })
        -- 過長直接裁掉（Elements/Texts.lua 的 entry.clip；長相，不進保留清單）
        tinsert(list, { type = "toggle", sub = sub, sub2 = sub2, index = i, key = "clip", label = L["Cut off long text"] })
        tinsert(list, { type = "text", label = L["Text that doesn't fit is cut off at the edge, without shrinking the font or adding an ellipsis. Keeps a row of frames side by side at the same font size."] })
        tinsert(list, { type = "color", sub = sub, sub2 = sub2, index = i, key = "color", label = L["Color"] })
        tinsert(list, { type = "toggle", sub = sub, sub2 = sub2, index = i, key = "box", label = L["Backing box"] })
        tinsert(list, { type = "toggle", sub = sub, sub2 = sub2, index = i, key = "boxAccent", label = L["Class-colored box border"] })
        -- 底板樣式（Elements/Texts.lua 的 boxStyle）：沒勾底板時沒有作用。表單的 requires 只支援勾選
        -- （共用層 Libs/MiliUIWidgets/Controls.lua），下拉閘不了 ⇒ 緊接在底板兩個勾選後面，讀得出是它們的一部分。
        -- 舊條目沒有這個鍵（nil ＝ 一般），下拉要顯示「一般」⇒ 自己帶 get／set
        tinsert(list, { type = "dropdown", label = L["Box style"], items = BOX_STYLE_ITEMS,
                        get = function()
                            local arr = TextArray(unitKey, listName)
                            local e = arr and arr[i]
                            return (type(e) == "table" and e.boxStyle) or "plain"
                        end,
                        set = function(v)
                            local arr = TextArray(unitKey, listName)
                            local e = arr and arr[i]
                            if type(e) == "table" then e.boxStyle = v end
                        end })
        tinsert(list, { type = "button", label = "", text = L["Delete"], color = "red",
                        confirm = L["Delete text %d?"]:format(i),
                        onClick = function()
                            -- 點下去當下重拿陣列：面板快取的是 spec，不是那張表
                            local arr = TextArray(unitKey, listName)
                            if arr and arr[i] then
                                tremove(arr, i)
                                ns.ApplySettings(unitKey)
                            end
                        end })
    end
    tinsert(list, { type = "button", label = "", text = L["Add text"],
                    onClick = function()
                        local arr = TextArray(unitKey, listName, true)
                        if not arr then return end
                        -- 新條目蓋滿它所屬的那塊（框層＝整個框、條＝那條），置中，內容留空給玩家填
                        local udb = ns.GetUnitDB(unitKey)
                        local box = (listName == "texts") and udb.frame or udb.elements[listName]
                        arr[#arr + 1] = ns.DB.TextDef{
                            pattern = "", x = 0, y = 0,
                            w = (box and tonumber(box.w)) or 100, h = (box and tonumber(box.h)) or 12,
                            size = 10, justifyH = "CENTER", justifyV = "MIDDLE", level = 10,
                        }
                        ns.ApplySettings(unitKey)
                    end })
end

-- 條自己的文字：接在 BarSpecs 尾端
local function BarTextSpecs(list, name, unitKey)
    tinsert(list, { type = "header", label = L["Text"] })
    tinsert(list, { type = "text", label = TAG_SYNTAX_HELP })
    if ns.IS_FOREVER then tinsert(list, { type = "text", label = TAG_SYNTAX_HELP_FOREVER }) end
    tinsert(list, { type = "text", label = L["Coordinates are relative to this bar's top-left corner; the text moves with the bar."] })
    TextListSpecs(list, unitKey, name)
end

-- 閾值上色那一整區的插入點。它只有血條有，但位置要緊接在「顏色」小節之後
-- （語意上它就是上色的一部分），而那一段在 BarSpecs 的共用清單裡 ——
-- 所以先擺一個佔位符，收尾時再依 isHP 換成真的或拿掉。
local THRESHOLD_MARKER = {}

-- 血量門檻那一列：按鈕寫著目前筆數，點開是編輯器（Options/HealthThresholds.lua）
local function ThresholdRow(unitKey)
    return function(parent, x, y)
        local btn = W.CreateButton(parent, L["Health thresholds"], "normal", 200, 22)
        btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
        local function UpdateText()
            btn:SetText(L["Health thresholds"] .. "  (" .. ns.HealthThresholds.Count(unitKey) .. ")")
        end
        btn:SetScript("OnClick", function()
            ns.HealthThresholds.Open(unitKey, UpdateText)
        end)
        return 30, UpdateText
    end
end

-- 仇恨提醒的「測試」鈕：真的去拉怪才看得到效果太麻煩，而且設定面板開著時
-- 真實框是藏著的 ⇒ 亮在預覽孿生上（Elements/HealthThreat.lua 的 HT.Test）
local THREAT_TEST_SECONDS = 5
local function ThreatTestRow(unitKey)
    return function(parent, x, y)
        local btn = W.CreateButton(parent, L["Test for %d seconds"]:format(THREAT_TEST_SECONDS), "normal", 200, 22)
        btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
        btn:SetScript("OnClick", function()
            ns.HealthThreat.Test(unitKey, THREAT_TEST_SECONDS)
        end)
        return 30
    end
end

-- 仇恨提醒那一節。只給玩家框：UnitThreatSituation 對敵人一律回 nil，
-- 對友方目標雖然有意義，但「目標框在閃」讀起來像是目標出事，不是自己
local function ThreatSpecs(name, unitKey)
    return {
        { type = "header", label = L["Aggro warning"] },
        { type = "toggle", sub = name, key = "threatWarn", label = L["Warn when a mob is attacking you"] },
        { type = "text", label = L["The health bar turns the warning color and flashes while any mob is attacking you. Only the fill changes, so your health stays readable."] },
        { type = "toggle", sub = name, key = "threatSkipTank", label = L["Not in a tank specialization"] },
        { type = "toggle", sub = name, key = "threatFlash", label = L["Flash"] },
        { type = "color", sub = name, key = "threatColor", label = L["Warning color"] },
        { type = "text", label = L["The warning color has its own opacity: the player frame's fill is translucent to show the 3D portrait, and red at that opacity gets lost in the model."] },
        { type = "custom", label = "", build = ThreatTestRow(unitKey) },
        -- 三個勾選切滿所有情況（判斷在 Elements/HealthThreat.lua 的 ScopeOK），全勾＝任何時候
        -- 子標題靠右對齊標籤欄：它是「仇恨提醒」底下的一組，不這樣讀起來像另一個獨立的小節
        { type = "header", label = L["When to warn"], nested = true },
        { type = "toggle", sub = name, key = "threatInInstance", label = L["In instances"] },
        { type = "toggle", sub = name, key = "threatInGroup", label = L["In a group"] },
        { type = "toggle", sub = name, key = "threatSolo", label = L["Solo in the open world"] },
        { type = "text", label = L["Warns when you are in any of the ticked situations. Solo in the open world, being attacked is normal, so that one is off by default. Instances are dungeons, raids, scenarios, arenas and battlegrounds."] },
    }
end

------------------------------------------------------------
-- 上色方式的色塊列
--
-- 下拉的名字只講得出**範圍**（「所有玩家」「僅友方玩家」），講不出看起來會是什麼樣。
-- 這一列拿四個代表性的假單位跑一次真正的 Colors.Get，把結果畫成色塊：玩家改過全域
-- 色票或自訂色，這裡就跟著變，不會像寫死的說明文字那樣過期。
--
-- 四個單位是「最小可分辨集合」——任兩種上色方式至少有一格顏色不同：
--   友方玩家 vs 敵方玩家   分開「所有玩家」與「僅友方玩家」
--   敵方玩家 vs 敵對小怪   分開「所有單位」與「所有玩家」
--   自己的寵物             三種職業色模式下都是主人的職業色（最常被問的一格）
--
-- ⚠ 兩個玩家格刻意用**同一個職業**（玩家自己的）：差別要落在「職業色 vs 敵我色」，
-- 用兩個不同職業的話玩家會以為那格在演職業本身。
-- ⚠ 小怪那格明寫 classFile = "WARRIOR"。真實框對非玩家一律是 nil（Cache.lua 清掉的），
-- 顏色來自 ClassRGB 最後那段 UnitClassBase —— 而那段在 isPreview 時直接 return nil，
-- 預覽演不出來。塞 classFile 讓「所有單位」演得出假職業，其餘方式照樣走 isPlayer 分支。
------------------------------------------------------------
local swatchRows = {}          -- [表單 frame] = { Refresh, ... }（見底下的 SettingsApplied）
local SWATCH_W, SWATCH_H = 14, 14
local SWATCH_GAP  = 6          -- 色塊與它的標籤之間
local SWATCH_PAD  = 14         -- 格與格之間
local SWATCH_ROW_H = 20

-- 秘密值進不了預覽（假 cache 全是明文），但上色法是使用者自由指定的，防禦成本又是零
local function SwatchRGB(method, uf, edb, choiceKey)
    local ok, r, g, b, a = pcall(ns.Colors.Get, method, uf, edb, uf.cache.frachp, choiceKey, nil)
    if not ok or type(r) ~= "number" then return nil end
    return r, g, b, (type(a) == "number" and a or 1)
end

local function SwatchUnits()
    local cls = ns.playerClass
    local base = { level = 80, powertype = 0, frachp = 0.75, perchp = 75,
                   dead = false, ghost = false, offline = false, afk = false,
                   dnd = false, tapped = false, incombat = false }
    local function cache(over)
        local t = {}
        for k, v in pairs(base) do t[k] = v end
        for k, v in pairs(over) do t[k] = v end
        return t
    end
    return {
        { label = L["Friendly player"], cache = cache({ isPlayer = true, pc = true, classFile = cls,
              reaction = 5, assist = true, hostile = false, attackable = false }) },
        { label = L["Enemy player"], cache = cache({ isPlayer = true, pc = true, classFile = cls,
              reaction = 2, assist = false, hostile = true, attackable = true }) },
        { label = L["Enemy NPC"], cache = cache({ isPlayer = false, pc = false, classFile = "WARRIOR",
              reaction = 2, assist = false, hostile = true, attackable = true }) },
        -- petSpec 用玩家**真的**寵物專精：不是獵人（或沒叫寵物）就是 nil，
        -- 色塊演的是退回主人職業色 —— 跟真實框會畫出來的一樣
        { label = L["Your pet"], cache = cache({ isPlayer = false, pc = true, ownerClass = cls,
              petSpec = ns.Cache.PlayerPetSpec(),
              reaction = 5, assist = true, hostile = false, attackable = false }) },
    }
end

-- methodKey/choiceKey：要演哪一個下拉（前景 colorMethod/barColor、背景 bgColorMethod/bgColor）
local function ColorSwatchRow(unitKey, name, methodKey, choiceKey)
    return function(parent, x, y, width)
        local units = SwatchUnits()
        local cells = {}
        -- 欄寬照**實際字寬**算，不用固定值：「友方玩家」四個中文字擠得下的欄寬，
        -- 換成德文的 Verbündeter Spieler 會被裁掉一半。排不下就換行（可用寬度是
        -- Controls 傳進來的，跟說明文字同一條右界）。
        local px, py, lines = x, y - 3, 1
        for i, u in ipairs(units) do
            local slot = ns.Media.NoSnap(parent:CreateTexture(nil, "ARTWORK"))
            slot:SetSize(SWATCH_W, SWATCH_H)
            -- 深底當 1px 外框，色塊內縮一格疊上去。alpha 0（「隱藏」）時看到的是
            -- 空的深色格子，而不是一整列憑空消失的東西。
            slot:SetColorTexture(0, 0, 0, 0.6)

            local tex = ns.Media.NoSnap(parent:CreateTexture(nil, "OVERLAY"))
            local bpx = ns.P.Pixel(1)   -- 外框 1 實體像素（px 是上面的 x 游標，別撞名）
            tex:SetPoint("TOPLEFT", slot, "TOPLEFT", bpx, -bpx)
            tex:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -bpx, bpx)

            local fs = parent:CreateFontString(nil, "OVERLAY")
            fs:SetFontObject(W.fontSmall)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            fs:SetText(u.label)
            fs:SetPoint("LEFT", slot, "RIGHT", SWATCH_GAP, 0)

            local cellW = SWATCH_W + SWATCH_GAP + math.ceil(fs:GetStringWidth()) + SWATCH_PAD
            if i > 1 and (px - x) + cellW - SWATCH_PAD > (width or 360) then
                px, py, lines = x, py - SWATCH_ROW_H, lines + 1
            end
            slot:SetPoint("TOPLEFT", parent, "TOPLEFT", px, py)
            px = px + cellW

            cells[i] = { tex = tex, uf = { isPreview = true, unit = "player", cache = u.cache } }
        end

        local function Refresh()
            local udb = ns.GetUnitDB(unitKey)
            local edb = udb and udb.elements and udb.elements[name]
            local method = edb and edb[methodKey]
            for _, cell in ipairs(cells) do
                local r, g, b, a = SwatchRGB(method, cell.uf, edb, choiceKey)
                if r then
                    cell.tex:SetColorTexture(r, g, b, a)
                else
                    cell.tex:SetColorTexture(0, 0, 0, 0)
                end
            end
        end
        Refresh()
        -- ⚠ 一個表單裡有兩列（前景、背景）而 parent 是同一個 frame ⇒ 要存成串列。
        -- 直接 swatchRows[parent] = Refresh 的話後面那列會把前面那列蓋掉，
        -- 症狀是「背景的色塊會動、前景的不會」。
        local bucket = swatchRows[parent]
        if not bucket then
            bucket = {}
            swatchRows[parent] = bucket
        end
        tinsert(bucket, Refresh)
        return lines * SWATCH_ROW_H + 4, Refresh
    end
end

-- 色塊要跟著設定變，而「改了什麼」的入口不只一個：下拉、自訂色的即時回呼、
-- 恢復預設、換設定檔 —— 全部都會走到 ns.ApplySettings，所以掛在它的回呼上一次收乾淨，
-- 不必去改共用層的 Controls（那支是可以逐字複製到別的插件的）。
-- 只刷現在看得到的那幾列（同時只有一個面板是顯示的 ⇒ 最多兩列），其餘留給下次顯示時
-- 的 refresher。表單 frame 刪不掉，被 InvalidatePanels 丟掉參照的那些會永遠 Hidden ⇒
-- 這裡自然跳過，不必自己清表。
ns.RegisterCallback("SettingsApplied", "unitTabSwatches", function()
    for frame, bucket in pairs(swatchRows) do
        if frame:IsShown() then
            for _, fn in ipairs(bucket) do fn() end
        end
    end
end)

-- 條的形狀、陰影（Core/Shapes.lua）；頭像的陰影共用同一份
local BAR_SHAPE_ITEMS = {
    { text = L["Rectangle"], value = "rect" },
    { text = L["Slanted"],   value = "slant" },
    { text = L["Capsule"],   value = "pill" },
    { text = L["Segmented"], value = "segments" },
    -- 毛筆（朱印）：一筆毛筆的整張遮罩、沒有外框；起筆在哪一端跟著上面的填充方向（Core/Shapes.lua 的 BarFlip），不另外開放
    { text = L["Brush stroke"], value = "brush" },
    -- 斜格（鬥陣特攻）：10 格「/」平行四邊形的整張遮罩（Core/Shapes.lua 的 pips）。格數固定 10、畫在圖裡，
    -- 下面的「格數」滑桿只對「分格」有作用（同其他形狀：表單的 requires 比不了下拉值，滑桿照舊留著）
    { text = L["Slanted segments"], value = "pips" },
}
local SHADOW_ITEMS = {
    { text = L["None"], value = "none" },
    { text = L["Soft"], value = "soft" },
    { text = L["Hard"], value = "hard" },
}

local function BarSpecs(name, isHP, unitKey)
    local list = {
        { type = "toggle", sub = name, key = "enabled", label = L["Show"] },
        { type = "header", label = L["Position and size"] },
        PosSize(name),
        { type = "dropdown", sub = name, key = "fillDirection", label = L["Fill direction"], items = FILL_DIRECTION_ITEMS },
        { type = "header", label = L["Color"] },
        { type = "text", label = L["The four class-color methods form a ladder: each step down, fewer units get class color and the rest fall back to reaction color. Mobs get a class from Blizzard's own creature data (melee = warrior, casters = mage), not a real one."] },
        { type = "dropdown", sub = name, key = "colorMethod", label = L["Foreground"], items = Specs.ColorMethodItems(unitKey) },
        { type = "custom", label = "", build = ColorSwatchRow(unitKey, name, "colorMethod", "barColor") },
        { type = "slider", sub = name, key = "barAlpha", label = L["Foreground opacity"], min = 0, max = 1, step = 0.05 },
        { type = "text", label = L["The fill is blended over whatever sits below it — the background, and the 3D portrait when it is sandwiched in between — so anything under 1 darkens the color. This is the slider to raise if the bar looks dull; to keep seeing the model, fade it under Portrait > Model opacity rather than paying for it here."] },
        { type = "dropdown", sub = name, key = "bgColorMethod", label = L["Background"], items = Specs.ColorMethodItems(unitKey) },
        { type = "custom", label = "", build = ColorSwatchRow(unitKey, name, "bgColorMethod", "bgColor") },
        { type = "slider", sub = name, key = "bgAlpha", label = L["Background opacity"], min = 0, max = 1, step = 0.05 },
        { type = "color", sub = name, key = "barColor", label = L["Custom foreground color"], hasAlpha = false },
        { type = "color", sub = name, key = "bgColor", label = L["Custom background color"], hasAlpha = false },
        { type = "text", label = L["Custom colors only apply when \"Custom color\" is picked above."] },
        THRESHOLD_MARKER,
        { type = "header", label = L["Layer"] },
        { type = "slider", sub = name, key = "level", label = L["Foreground layer"], min = 0, max = 15, step = 1 },
        { type = "slider", sub = name, key = "bgLevel", label = L["Background layer"], min = 0, max = 15, step = 1 },
        { type = "text", label = L["With the background below the portrait layer and the foreground above it, the 3D portrait sits inside the health bar and the model shows through the missing-health area."] },
        -- 形狀與陰影（Core/Shapes.lua）：斜切／膠囊的條兩端掛端蓋、邊框改畫襯底；分格掛一張 REPEAT 遮罩（格數只對分格有作用：
        -- 表單的 requires 只支援勾選、比不了下拉值，緊接在形狀下面讀得出是它的一部分）；陰影任何形狀都可以開。
        -- 斜切的鏡像（shapeFlip，「\」）由樣式給、不開放：在這裡自己選斜切的是「/」
        -- 外框粗細（outline）：0 ＝ 照舊的 1px 邊（下面「邊框」那一節）；> 0 改畫這個粗細的外框（矩形也是），取代 1px 邊
        { type = "header", label = L["Style"] },
        { type = "dropdown", sub = name, key = "shape", label = L["Shape"], items = BAR_SHAPE_ITEMS },
        { type = "slider", sub = name, key = "segments", label = L["Segment count"], min = 2, max = 20, step = 1 },
        { type = "dropdown", sub = name, key = "shadow", label = L["Shadow"], items = SHADOW_ITEMS },
        { type = "slider", sub = name, key = "outline", label = L["Outline thickness"], min = 0, max = 4, step = 0.5 },
        { type = "header", label = L["Border"] },
        { type = "toggle", sub = name, key = "border", label = L["Show border"] },
    }
    if isHP then
        -- 尾端亮點（Elements/Health.lua 的 spark，霓虹樣式）：接在外框粗細後面、同一節「樣式」裡
        for i, spec in ipairs(list) do
            if spec.key == "outline" then
                tinsert(list, i + 1, { type = "toggle", sub = name, key = "spark", label = L["Fill spark"] })
                break
            end
        end
    end
    if isHP then
        -- 說明緊接在填充方向下拉後面（PosSize 之後那一格，見上面的清單）
        for i, spec in ipairs(list) do
            if spec.key == "fillDirection" then
                tinsert(list, i + 1, { type = "text", label = L["Missing-health darkening, heal prediction, absorb shield, heal absorb and the overshield glow all flip to the other side with it."] })
                break
            end
        end
        tinsert(list, { type = "header", label = L["Tick marks"] })
        tinsert(list, { type = "slider", sub = name, key = "ticks", label = L["Segments"], min = 0, max = 20, step = 1 })
        tinsert(list, { type = "text", label = L["Splits the bar into this many equal segments with thin lines. 0 = no lines."] })
        tinsert(list, { type = "header", label = L["Missing health"] })
        tinsert(list, { type = "slider", sub = name, key = "lossAlpha", label = L["Missing health darkening"], min = 0, max = 1, step = 0.05 })
        tinsert(list, { type = "text", label = L["Lays translucent black over the missing-health area. Without it, frames with a 3D portrait give no visible health edge. 0 = no darkening."] })
        tinsert(list, { type = "header", label = L["Overlays"] })
        tinsert(list, { type = "toggle", sub = name, key = "showHealPrediction", label = L["Heal prediction"] })
        tinsert(list, { type = "color", sub = name, key = "healPredictionColor", label = L["Prediction color"] })
        tinsert(list, { type = "toggle", sub = name, key = "healPredictionFollowBar", label = L["Prediction follows bar color"] })
        tinsert(list, { type = "slider", sub = name, key = "healPredictionAlpha", label = L["Opacity when following"], min = 0.1, max = 1, step = 0.05 })
        tinsert(list, { type = "text", label = L["Grows from the leading edge of the health into the missing part."] })
        tinsert(list, { type = "toggle", sub = name, key = "showAbsorb", label = L["Absorb shield"] })
        tinsert(list, { type = "color", sub = name, key = "absorbColor", label = L["Absorb shield color"] })
        tinsert(list, { type = "toggle", sub = name, key = "absorbReverseFill", label = L["Absorb shield reverse fill"] })
        tinsert(list, { type = "text", label = L["On: grows back from the empty end, reading like extra health (default). Off: overlays the health from the start of the bar."] })
        tinsert(list, { type = "toggle", sub = name, key = "showOvershield", label = L["Overshield glow"] })
        tinsert(list, { type = "color", sub = name, key = "overshieldColor", label = L["Overshield glow color"] })
        tinsert(list, { type = "toggle", sub = name, key = "overshieldGlowReverse", label = L["Glow on other end"] })
        tinsert(list, { type = "text", label = L["When the absorb exceeds full health, the bar edge lights up, by default at the full-health end. Tick to move it to the other end."] })
        tinsert(list, { type = "header", label = L["Standalone absorb bar"] })
        tinsert(list, { type = "dropdown", sub = name, key = "absorbBarPosition", label = L["Position"], items = {
            { text = L["Off"], value = "none" },
            { text = L["Above the health bar"], value = "above" },
            { text = L["Below the health bar"], value = "below" },
        } })
        tinsert(list, { type = "slider", sub = name, key = "absorbBarHeight", label = L["Height"], min = 1, max = 16, step = 1 })
        tinsert(list, { type = "slider", sub = name, key = "absorbBarGap", label = L["Gap from the health bar"], min = 0, max = 10, step = 1 })
        tinsert(list, { type = "color", sub = name, key = "absorbBarColor", label = L["Color"] })
        tinsert(list, { type = "text", label = L["A separate thin bar for the absorb, instead of overlaying the health. With a large shield at full health the overlay whites out the whole bar; this keeps the health readable. Both can be on at once, and unlike the overlay this one also works on enemies."] })
        tinsert(list, { type = "header", label = L["Heal absorb"] })
        tinsert(list, { type = "toggle", sub = name, key = "showHealAbsorb", label = L["Heal absorb"] })
        tinsert(list, { type = "color", sub = name, key = "healAbsorbColor", label = L["Heal absorb color"] })
        tinsert(list, { type = "text", label = L["Some debuffs eat the healing you receive: that much healing has to land before any of it restores health. The amount is drawn in this color from the empty end of the bar, on top of everything else."] })
        tinsert(list, { type = "header", label = L["Max health reduction"] })
        tinsert(list, { type = "toggle", sub = name, key = "showMaxHealthLoss", label = L["Max health reduction"] })
        tinsert(list, { type = "color", sub = name, key = "maxHealthLossColor", label = L["Max health reduction color"] })
        tinsert(list, { type = "text", label = L["Debuffs that lower maximum health, such as some dungeon trash. The health bar shortens by the same share and the lost part is drawn in this color, so a full bar no longer hides it."] })
    end

    for i = #list, 1, -1 do
        if list[i] == THRESHOLD_MARKER then
            if isHP then
                list[i] = { type = "header", label = L["Threshold coloring"] }
                tinsert(list, i + 1, { type = "toggle", sub = name, key = "thresholdEnabled",
                                       label = L["Recolor below a threshold"] })
                tinsert(list, i + 2, { type = "text", label = L["Overrides whichever coloring method you picked above: once health drops below a threshold, the bar switches to that threshold's color. The game decides which side of the line the unit is on, so it also works on units whose health the addon can't read (dungeons, Mythic+, raids)."] })
                tinsert(list, i + 3, { type = "custom", label = "", build = ThresholdRow(unitKey) })
                -- 仇恨提醒緊接在閾值上色後面：兩個都是「狀態蓋過原本的上色」
                if unitKey == "player" then
                    for k, spec in ipairs(ThreatSpecs(name, unitKey)) do
                        tinsert(list, i + 3 + k, spec)
                    end
                end
            else
                tremove(list, i)
            end
        end
    end
    -- 這條自己的文字（血量／能量數字），放最後：條目數不定，擺中間會把後面的小節推得忽上忽下
    BarTextSpecs(list, name, unitKey)
    return list
end

local function PortraitSpecs()
    return {
        { type = "toggle", sub = "portrait", key = "enabled", label = L["Show"] },
        { type = "header", label = L["Position and size"] },
        PosSize("portrait"),
        { type = "header", label = L["Style"] },
        -- 形狀與外框（Elements/Portrait.lua）：水墨樣式是圓形＋圓相、紋章是盾形、鬥陣特攻（六角頭像）是六角形＋六角框。
        -- 圓形／斜切／盾形一律畫 2D（六角形開了頭頂凸出才畫 3D），所以放在「方式」前面。
        -- ⚠ 樣式會用到的形狀與外框都要列在這裡：不在清單裡的值選單顯示成第一項，玩家換掉之後就選不回來
        { type = "dropdown", sub = "portrait", key = "shape", label = L["Shape"],
          items = { { text = L["Square"], value = "square" }, { text = L["Circle"], value = "circle" },
                    { text = L["Slanted"], value = "slant" }, { text = L["Shield"], value = "shield" },
                    { text = L["Hexagon"], value = "hex" } } },
        -- 白圈（膠囊樣式）只對圓形頭像有作用；像素框（像素樣式）給方形頭像，外擴的粗細照 ringWidth；
        -- 印章（朱印樣式）給方形頭像，朱色照「墨跡」那一節的朱色
        { type = "dropdown", sub = "portrait", key = "ring", label = L["Ring"],
          items = { { text = L["None"], value = "none" }, { text = L["Ensō ring"], value = "enso" },
                    { text = L["White ring"], value = "white" }, { text = L["Pixel frame"], value = "pixel" },
                    { text = L["Seal"], value = "seal" }, { text = L["Hexagon"], value = "hex" } } },
        { type = "dropdown", sub = "portrait", key = "shadow", label = L["Shadow"], items = SHADOW_ITEMS },
        -- 粗外框與圖內縮（新粗獷）：外框 > 0 取代下面的 1px 邊框；內縮＝模型與 2D 圖往內縮、底色不縮（露出一圈底色）
        { type = "slider", sub = "portrait", key = "outline", label = L["Outline thickness"], min = 0, max = 4, step = 0.5 },
        { type = "slider", sub = "portrait", key = "inset", label = L["Image inset"], min = 0, max = 6, step = 0.5 },
        { type = "text", label = L["Circle portraits always use the 2D image: 3D models can't be clipped to a circle."] },
        { type = "dropdown", sub = "portrait", key = "mode", label = L["Mode"],
          items = { { text = L["3D model"], value = "3d" }, { text = L["2D image"], value = "2d" } } },
        { type = "toggle", sub = "portrait", key = "fallback2D", label = L["Fall back to 2D"] },
        { type = "text", label = L["Enemies inside 12.1 instances have restricted identity and their 3D model can't be fetched (in practice it doesn't error, it just returns nothing). When this is on (the default), the 2D portrait is drawn instead. The client resolves 2D portraits itself, so even trash works. It's the same one Blizzard's own frames use. Turn it off to leave the portrait empty."] },
        { type = "color", sub = "portrait", key = "bg", label = L["Backdrop color"] },
        { type = "text", label = L["Drop the background opacity to 0 for no backdrop, leaving the 3D model floating on screen. That's the boss frame default."] },
        -- 頭像自己的 1px 邊框（Elements/Portrait.lua，只有 true 才畫）：頭像卡樣式會打開它
        { type = "toggle", sub = "portrait", key = "border", label = L["Show border"] },
        { type = "slider", sub = "portrait", key = "modelAlpha", label = L["Model opacity"], min = 0, max = 1, step = 0.05 },
        { type = "text", label = L["Fades the 3D model itself, and it is what lets the health bar be bright. Without it the only ways to keep the model from shouting are a translucent bar fill and heavy missing-health darkening — both of which cost you bar color. Turn this down instead, then raise the fill opacity and lower the darkening."] },
        { type = "slider", sub = "portrait", key = "zoom", label = L["3D zoom"], min = 0, max = 1, step = 0.05 },
        { type = "text", label = L["1 = close-up on the face, 0 = full body; around 0.6 shows down to the shoulders."] },
        { type = "slider", sub = "portrait", key = "rotation", label = L["3D rotation (degrees)"], min = -180, max = 180, step = 5 },
        { type = "text", label = L["0 faces the camera; around ±25 gives a three-quarter view, and setting player and target to opposite values makes them look at each other. 180 shows the back."] },
        { type = "slider", sub = "portrait", key = "modelOffsetX", label = L["Model horizontal"], min = -100, max = 100, step = 5, scale = 100 },
        { type = "slider", sub = "portrait", key = "modelOffsetY", label = L["Model vertical"], min = -100, max = 100, step = 5, scale = 100 },
        { type = "text", label = L["Rotated models often sit off to one side; use these two to push it back to the middle (positive = right / up)."] },
        -- 種族鏡頭表（Options/RaceCam.lua，同 /muf cam）：頭像開了 raceCam（鬥陣特攻 2）時，上面三條會被逐種族的值蓋過
        { type = "button", label = "", text = L["Race camera table"], width = 140,
          onClick = function() if ns.RaceCamUI then ns.RaceCamUI.Open() end end },
        { type = "text", label = L["Portraits with the race camera (the hexagon style) use a camera per race and body type that overrides the three values above. Tune it in the race camera table."] },
        { type = "slider", sub = "portrait", key = "level", label = L["Layer"], min = 0, max = 15, step = 1 },
        { type = "text", label = L["A layer above the health bar (4) makes the portrait float over it for a cut-out look."] },
    }
end


local function ManaBarSpecs()
    return {
        { type = "toggle", sub = "manabar", key = "enabled", label = L["Show"] },
        { type = "text", label = L["A small mana bar that only appears when mana isn't the main resource (cat, bear, elemental, shadow priest)."] },
        { type = "header", label = L["Position and size"] },
        -- 左緣與寬度跟著哪條走、沒顯示的往上遞補（Core/UnitFrame.lua 的 ns.FollowSpan／ns.StackShift）
        { type = "dropdown", sub = "manabar", key = "follow", label = L["Align to"],
          items = { { text = L["Power bar"], value = "mpbar" }, { text = L["Health bar"], value = "hpbar" },
                    { text = L["Whole frame"], value = "frame" }, { text = L["Not aligned (my own numbers)"], value = "none" } } },
        { type = "text", label = L["The left edge and width come from the bar picked here, and Y is measured down from that bar's bottom edge, so this stays lined up when you change styles or bar sizes. The X and width below are only used when it is set to not aligned; Y is then measured from the bottom of the frame."] },
        -- 對齊的那條有形狀／外框／陰影或很細時變成它的雙胞胎（Core/UnitFrame.lua 的 ns.ManaBarLayout）
        { type = "text", label = L["It also matches that bar's look: if the bar has a shape, an outline or a shadow, or is thinner than 6, the mana bar copies its look, is never taller than it and sits below it with the same gap the style leaves between the health and power bars (the resource bars below move along). Thick plain bars keep the original strip that overlaps their bottom edge."] },
        PosSize("manabar"),
        { type = "dropdown", sub = "manabar", key = "fillDirection", label = L["Fill direction"], items = FILL_DIRECTION_ITEMS },
        { type = "text", label = L["Same coordinate meaning as the resource bars: Y starts at the bottom edge of the frame, negative goes down."] ..
                                 L["By default it sits just above the resource bars (frame bottom > 6 > mana bar > 2 > resource bars) so the two never overlap."] },
        { type = "header", label = L["Color and appearance"] },
        { type = "color", sub = "manabar", key = "color", label = L["Foreground color"] },
        { type = "text", label = L["Left empty it uses the global mana blue, the same color the power bar uses for mana."] },
        { type = "slider", sub = "manabar", key = "barAlpha", label = L["Fill opacity"], min = 0.1, max = 1, step = 0.05 },
        { type = "slider", sub = "manabar", key = "bgAlpha", label = L["Background opacity"], min = 0, max = 1, step = 0.05 },
        { type = "toggle", sub = "manabar", key = "border", label = L["Show border"] },
        { type = "text", label = L["Looks like a resource bar row: a background plus a 1px black edge all round. The border eats 1px top and bottom, so a height of 5 or more is recommended."] },
        { type = "header", label = L["Layer"] },
        { type = "slider", sub = "manabar", key = "level", label = L["Layer"], min = 0, max = 15, step = 1 },
    }
end

local function TextStyleSpecs(sub, sub2, label)
    return {
        { type = "header", label = label },
        { type = "numbers", sub = sub, sub2 = sub2, label = L["Position and size"],
          fields = { { key = "x", label = "X" }, { key = "y", label = "Y" }, { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } },
        { type = "slider", sub = sub, sub2 = sub2, key = "size", label = L["Font size"], min = 6, max = 32 },
        { type = "dropdown", sub = sub, sub2 = sub2, key = "flags", label = L["Outline"], items = Specs.FLAGS_ITEMS },
        { type = "dropdown", sub = sub, sub2 = sub2, key = "justifyH", label = L["Horizontal align"], items = Specs.JUSTIFY_H_ITEMS },
        { type = "color", sub = sub, sub2 = sub2, key = "color", label = L["Color"] },
    }
end

local function CastbarSpecs()
    local list = {
        -- 關掉之後暴雪原生的施法條會在下次 /reload 回來（Core/HideBlizzard.lua 的閘看
        -- 「我們的施法條實際建出來沒有」）。沿用單位框那顆開關同一句提示，不多開語系 key
        { type = "toggle", sub = "castbar", key = "enabled", label = L["Show"] },
        { type = "text", label = L["Blizzard's own frame does not come back on its own after disabling; /reload is needed"] },
        { type = "header", label = L["Position and size"] },
        PosSize("castbar"),
        { type = "dropdown", sub = "castbar", key = "fillDirection", label = L["Fill direction"], items = FILL_DIRECTION_ITEMS },
        { type = "header", label = L["Appearance"] },
        { type = "color", sub = "castbar", key = "bg", label = L["Background color"] },
        { type = "text", label = L["Only the background is per unit. The fill color is shared by every cast bar and lives under General > Cast bar colors, where casting, channeling and empowered each get their own — that is the one to change if the fill and the background read too much alike."] },
        { type = "slider", sub = "castbar", key = "barAlpha", label = L["Fill opacity"], min = 0.1, max = 1, step = 0.05 },
        { type = "text", label = L["Only the colored fill; the icon and text stay fully readable, and the background has its own opacity in the color above. Turn it down and the 3D portrait shows through while casting — on the player and target the cast bar sits exactly on top of the portrait."] },
        { type = "toggle", sub = "castbar", key = "border", label = L["Show border"] },
        { type = "toggle", sub = "castbar", key = "showInterruptState", label = L["Show non-interruptible"] },
        { type = "dropdown", sub = "castbar", key = "shieldStyle", label = L["Shield style"], items = ns.Media.SHIELD_STYLES },
        { type = "text", label = L["When on, non-interruptible casts turn gray and show a shield on the icon. Off by default for you and your pet, since whether your own cast can be interrupted is meaningless."] },
        { type = "toggle", sub = "castbar", key = "showSpark", label = L["Spark at the leading edge"] },
        { type = "text", label = L["A bright dot that rides the front of the fill. Off by default."] },
        { type = "toggle", sub = "castbar", key = "classColorBar", label = L["Use the class color for the fill"] },
        { type = "text", label = L["One color for casting, channeling and empowered alike, taken from the unit's class (pets use their owner's). On your own frame the cast bar sits on top of the portrait next to the health and power bars, and a single hue reads much calmer than three. The tints below still layer on top."] },
        { type = "toggle", sub = "castbar", key = "showImportantCast", label = L["Tint important spells"] },
        { type = "text", label = L["Which spells count as important is decided by the game itself, not by a list this addon maintains — the same call the Platynator nameplates use. The color lives under General > Cast bar colors. Ranked below \"interrupt ready\" and \"non-interruptible\"."] },
        { type = "toggle", sub = "castbar", key = "showInterruptReady", label = L["Tint while your interrupt is ready"] },
        { type = "text", label = L["Tints the bar while your own interrupt is off cooldown — one glance tells you whether a cast is worth stopping. The color lives under General > Cast bar colors. A non-interruptible cast still wins and stays gray. Off for you and your pet."] },
        { type = "toggle", sub = "castbar", key = "showCompleteFlash", label = L["Color on finish"] },
        { type = "slider", sub = "castbar", key = "fadeTime", label = L["Fade time (seconds)"], min = 0.1, max = 1.5, step = 0.05 },
        { type = "slider", sub = "castbar", key = "interruptHold", label = L["Interrupt hold (seconds)"], min = 0, max = 2, step = 0.1 },
        { type = "text", label = L["A finished cast turns completion yellow, a failed one failure red, then fades out."] ..
                                 L["Channels and empowered casts don't change color when they run out, they just fade; they were always going to finish, so recoloring looks wrong."] ..
                                 L["With this off, a finished cast keeps its color too. An interrupted cast shows the interrupter on a red bar, holds for the given seconds, then fades."] },
        { type = "dropdown", sub = "castbar", key = "timeFormat", label = L["Time format"], items = {
            { text = L["Remaining / total (0.3/1.5)"], value = "remainTotal" },
            { text = L["Elapsed / total (1.2/1.5)"], value = "elapsedTotal" },
            { text = L["Remaining (0.3)"],           value = "remain" },
            { text = L["Elapsed (1.2)"],           value = "elapsed" },
        } },
        { type = "text", label = L["In restricted content (instances, combat) the seconds on an enemy cast are a secret value, so you may get a moving bar with no number. That's a 12.1 limitation."] },
        { type = "header", label = L["Icon"] },
        { type = "numbers", sub = "castbar", sub2 = "icon", label = L["Position and size"],
          fields = { { key = "x", label = "X" }, { key = "y", label = "Y" }, { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } },
        { type = "toggle", sub = "castbar", key = "showShield", label = L["Non-interruptible shield"] },
        { type = "text", label = L["Shows a shield in front of the icon when a cast can't be interrupted. In restricted content that flag is a secret value, so the game drives the shield straight from the secret boolean and the addon never reads it."] },
        { type = "slider", sub = "castbar", key = "shieldScale", label = L["Shield size (× icon)"], min = 0.5, max = 1.5, step = 0.05 },
        { type = "numbers", sub = "castbar", label = L["Shield offset"],
          fields = { { key = "shieldOffsetX", label = "X" }, { key = "shieldOffsetY", label = "Y" } } },
    }
    tinsert(list, { type = "header", label = L["Cast target"] })
    tinsert(list, { type = "toggle", sub = "castbar", key = "showCastTarget", label = L["Show who the cast is aimed at"] })
    tinsert(list, { type = "text", label = L["The name of the caster's current target. Useful on the focus and boss frames for spotting a tank swap or a fixate. Only available for units the game gives a target token for (player, pet, target, focus, boss), and in restricted content the name may be unavailable."] })
    for _, s in ipairs(TextStyleSpecs("castbar", "spell", L["Spell name"])) do tinsert(list, s) end
    for _, s in ipairs(TextStyleSpecs("castbar", "time", L["Time"])) do tinsert(list, s) end
    for _, s in ipairs(TextStyleSpecs("castbar", "castTarget", L["Cast target"])) do tinsert(list, s) end
    return list
end

-- 黑名單／白名單那一列：兩顆按鈕各寫著目前筆數，點開是同一個挑選視窗（Options/AuraBlacklist.lua）
local function BlacklistRow(unitKey, name)
    return function(parent, x, y)
        local function Make(listKey, label, anchor)
            local btn = W.CreateButton(parent, label, "normal", 150, 22)
            if anchor then
                btn:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
            else
                btn:SetPoint("LEFT", parent, "TOPLEFT", x, y - 15)
            end
            local function UpdateText()
                local edb = ns.GetUnitDB(unitKey).elements[name]
                btn:SetText(label .. "  (" .. ns.AuraBlacklist.Count(edb, listKey) .. ")")
            end
            btn:SetScript("OnClick", function()
                ns.AuraBlacklist.Open(unitKey, name, UpdateText, listKey)
            end)
            return btn, UpdateText
        end
        local black, UpdateBlack = Make("blacklist", L["Blacklist"])
        local _, UpdateWhite = Make("whitelist", L["Whitelist"], black)
        return 30, function() UpdateBlack() UpdateWhite() end
    end
end

-- 友方單位的減益，引擎只准用 ID 過濾標記 NeverSecret 的法術（疲勞、自律這類）。
-- 玩家／寵物／隊友永遠是友方 ⇒ 挑選視窗直接把過濾不了的灰掉（Options/AuraBlacklist.lua）；
-- 目標／專注目標這些**執行期**才知道是敵是友，所以全部放行，只在說明裡註明。
local FRIENDLY_ONLY_UNITS = { player = true, pet = true, party = true }
ns.AURA_FRIENDLY_ONLY_UNITS = FRIENDLY_ONLY_UNITS

local EXCLUDE_MARKER = {}       -- 佔位，有重要減益的單位（隊伍框）的減益列換成「不重複顯示重要減益」，其餘拿掉
local BLACKLIST_MARKER = {}     -- 佔位，下面換成黑名單那一列（減益另加說明）
local CANCEL_MARKER = {}        -- 佔位，玩家／目標框的增益換成右鍵取消，其餘單位拿掉
local CANCEL_UNITS = { player = true, target = true }

-- 「文字」那一節：層數與倒數。四個光環元件共用這一份（增益／減益列多一行層數錨點的說明：
-- 那兩排的層數位置是玩家常調的，一排式的元件預設貼角落）
-- 倒數上色：顏色表的形狀跟色塊控件一致（{ r, g, b }，警告／緊急兩段同一張表另帶 enabled、seconds），
-- 路徑是 elements[name].durationColors[段名]，第三層用 index（SafeResolve 只是逐層查表，字串鍵也成立）。
-- 點列表與邊界規則在 Core/AuraRecords.lua 的 DurationColorPoints
local function AuraTextRows(list, name, anchorNote)
    local COLOR_ON = { sub = name, key = "durationColor" }
    tinsert(list, { type = "header", label = L["Text"] })
    tinsert(list, { type = "toggle", sub = name, key = "showStack", label = L["Show stacks"] })
    tinsert(list, { type = "slider", sub = name, key = "stackSize", label = L["Stack font size"], min = 6, max = 20 })
    tinsert(list, { type = "dropdown", sub = name, key = "stackAnchor", label = L["Stack anchor"], items = Specs.ANCHOR_ITEMS })
    tinsert(list, { type = "numbers", sub = name, label = L["Stack offset"],
                    fields = { { key = "stackX", label = "X" }, { key = "stackY", label = "Y" } } })
    if anchorNote then
        tinsert(list, { type = "text", label = L["The anchor is which corner of the number sits on the same corner of the icon, so which way the offset pushes depends on it: from the top left, positive X goes right and negative Y goes down."] })
    end
    tinsert(list, { type = "toggle", sub = name, key = "durationText", label = L["Show countdown"] })
    tinsert(list, { type = "slider", sub = name, key = "durationThreshold", label = L["Show within seconds"], min = 5, max = 600, step = 5 })
    tinsert(list, { type = "text", label = L["The countdown is drawn by the game (12.1 addons can't read the remaining seconds); changing this rebuilds the icons."] })
    tinsert(list, { type = "toggle", sub = name, key = "durationColor", label = L["Color by time left"],
                    requires = { sub = name, key = "durationText" } })
    tinsert(list, { type = "color", sub = name, sub2 = "durationColors", key = "normal", label = L["Normal"], hasAlpha = false })
    tinsert(list, { type = "toggle", sub = name, sub2 = "durationColors", index = "warn", key = "enabled",
                    label = L["Warning"], requires = COLOR_ON })
    tinsert(list, { type = "slider", sub = name, sub2 = "durationColors", index = "warn", key = "seconds",
                    label = L["Time left below (seconds)"], min = 1, max = 60 })
    tinsert(list, { type = "color", sub = name, sub2 = "durationColors", key = "warn", label = L["Warning color"], hasAlpha = false })
    tinsert(list, { type = "toggle", sub = name, sub2 = "durationColors", index = "crit", key = "enabled",
                    label = L["Urgent"], requires = COLOR_ON })
    tinsert(list, { type = "slider", sub = name, sub2 = "durationColors", index = "crit", key = "seconds",
                    label = L["Time left below (seconds)"], min = 1, max = 60 })
    tinsert(list, { type = "color", sub = name, sub2 = "durationColors", key = "crit", label = L["Urgent color"], hasAlpha = false })
    tinsert(list, { type = "text", label = L["The game colors the countdown by the time left: the normal color, then the warning color, then the urgent color as it runs out. With both on, the one with fewer seconds wins near the end. Changing these rebuilds the icons."] })
end

local function AuraSpecs(name, unitKey)
    local list = {
        { type = "toggle", sub = name, key = "enabled", label = L["Show"] },
        { type = "header", label = L["Position and layout"] },
        Pos(name),
        { type = "numbers", sub = name, label = L["Icon size"], fields = { { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } },
        { type = "dropdown", sub = name, key = "growth", label = L["Grow direction"], items = Specs.GROWTH_ITEMS },
        { type = "slider", sub = name, key = "perRow", label = L["Per row"], min = 1, max = 20 },
        { type = "slider", sub = name, key = "maxCount", label = L["Max count"], min = 1, max = 40 },
        { type = "slider", sub = name, key = "spacing", label = L["Spacing"], min = 0, max = 10 },
        { type = "header", label = L["Filter"] },
        -- 模式清單的唯一來源在 Elements/Auras.lua（ns.AuraFilterItems）
        { type = "dropdown", sub = name, key = "filterMode", label = L["Show only"],
          items = function() return ns.AuraFilterItems(name) end },
        { type = "toggle", sub = name, key = "onlyMine", label = L["Only show my own"] },
        { type = "text", label = L["Filtering is done by the game, not by a spell list — 12.1 addons can't read aura contents. The two settings stack: \"dispellable by me\" plus \"only my own\" shows only what you applied and can remove. Changing either rebuilds the icons."] },
        EXCLUDE_MARKER,
        BLACKLIST_MARKER,
        CANCEL_MARKER,
    }

    for i = #list, 1, -1 do
        if list[i] == BLACKLIST_MARKER then
            local rows = { { type = "custom", label = "", build = BlacklistRow(unitKey, name) } }
            rows[#rows + 1] = { type = "text", label = L["With anything on the whitelist, only those auras are shown and everything else is hidden — handy for watching just the few DoTs you need to keep up. Empty it to go back to normal. The blacklist still applies on top."] }
            if name == "debuffs" then
                rows[#rows + 1] = { type = "text", label = FRIENDLY_ONLY_UNITS[unitKey]
                    and L["On friendly units the game only lets you hide debuffs that are never kept secret, like Bloodlust exhaustion. The rest are greyed out in the list."]
                    or L["On friendly units the game only lets you hide debuffs that are never kept secret, like Bloodlust exhaustion. On enemies any debuff can be hidden."] }
            end
            tremove(list, i)
            for j = #rows, 1, -1 do tinsert(list, i, rows[j]) end
        elseif list[i] == EXCLUDE_MARKER then
            tremove(list, i)
            -- 只有設定表裡有重要減益元件的單位（隊伍框，Core/DB.lua）才有這個鍵（Core/AuraRecords.lua 的 ExcludeImportant）
            local udb = ns.GetUnitDB(unitKey)
            if name == "debuffs" and type(udb) == "table" and type(udb.elements) == "table"
                    and type(udb.elements.important) == "table" then
                tinsert(list, i, { type = "text", label = L["While Important Debuffs is on, this row leaves out the kinds that row already shows, so the same debuff is never drawn twice. If this row is set to show only one of those kinds, it stays empty."] })
                tinsert(list, i, { type = "toggle", sub = name, key = "excludeImportant", label = L["Don't repeat important debuffs"] })
            end
        elseif list[i] == CANCEL_MARKER then
            tremove(list, i)
            -- 別人身上的增益取消不了，只有玩家框與目標框有這個鍵（Core/DB.lua）
            if name == "buffs" and CANCEL_UNITS[unitKey] then
                tinsert(list, i, { type = "text", label = L["Some buffs can't be cancelled; the \"Cancelable by right-click\" filter shows only the ones that can. Changing this rebuilds the icons."] })
                if unitKey == "target" then
                    tinsert(list, i, { type = "text", label = L["Only works when you are targeting yourself."] })
                end
                tinsert(list, i, { type = "toggle", sub = name, key = "rightClickCancel", label = L["Right-click to cancel"] })
            end
        end
    end
    AuraTextRows(list, name, true)
    return list
end

------------------------------------------------------------
-- 重要減益（隊伍框）：一排小圖示、五類各一組（Core/AuraRecords.lua）
-- 層數與倒數那幾列跟增益／減益列同一套（AuraTextRows，Elements/Auras.lua 的 BuildStyle 共用）
------------------------------------------------------------

local function ImportantSpecs()
    local list = {
        { type = "toggle", sub = "important", key = "enabled", label = L["Show"] },
        { type = "text", label = L["The debuffs that matter most on this party member, one row: boss mechanics, priority debuffs, crowd control, raid debuffs and debuffs you can dispel. The game decides what belongs where; addons can't read aura contents in 12.1."] },
        { type = "header", label = L["Position and layout"] },
        Pos("important"),
        { type = "numbers", sub = "important", label = L["Icon size"], fields = { { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } },
        { type = "dropdown", sub = "important", key = "growth", label = L["Grow direction"], items = {
            { text = L["Left to right, downward"], value = "LRTB" },
            { text = L["Left to right, upward"], value = "LRBT" },
        } },
        { type = "slider", sub = "important", key = "num", label = L["Icon count"], min = 1, max = 6 },
        { type = "slider", sub = "important", key = "spacing", label = L["Spacing"], min = 0, max = 10 },
        { type = "slider", sub = "important", key = "border", label = L["Border width"], min = 1, max = 3 },
        { type = "slider", sub = "important", key = "centerOn", label = L["Center on the first"], min = 0, max = 6 },
        { type = "text", label = L["0 keeps X as the left edge of the row. 1 puts the first icon's center on X and the rest grow to the right; 2 centers the first two, and so on. The game doesn't tell addons how many icons are showing, so the row can't re-center itself."] },
        { type = "header", label = L["Categories"] },
        { type = "toggle", sub = "important", sub2 = "cats", key = "bossRole", label = L["Boss and role debuffs"] },
        { type = "text", label = L["Debuffs the game marks as boss mechanics or as aimed at a role (tank, healer)."] },
        { type = "toggle", sub = "important", sub2 = "cats", key = "priority", label = L["Priority debuffs"] },
        { type = "text", label = L["Debuffs the game marks as high priority."] },
        { type = "toggle", sub = "important", sub2 = "cats", key = "cc", label = L["Crowd control"] },
        { type = "text", label = L["Stuns, fears, silences and other effects that stop the player from acting."] },
        { type = "toggle", sub = "important", sub2 = "cats", key = "raid", label = L["Raid debuffs"] },
        { type = "text", label = L["Debuffs the game's own raid frames would show."] },
        { type = "toggle", sub = "important", sub2 = "cats", key = "dispel", label = L["Dispellable by me"] },
        { type = "text", label = L["Debuffs your current specialization can remove."] },
        { type = "text", label = L["The order above is the priority: a debuff that fits several categories shows once, in the first one."] },
        { type = "header", label = L["Duration"] },
        { type = "toggle", sub = "important", key = "short", label = L["Short unmarked debuffs"] },
        { type = "slider", sub = "important", key = "shortSeconds", label = L["At most (seconds)"], min = 2, max = 30 },
        { type = "text", label = L["Debuffs from NPCs that the game doesn't mark at all but run out within this many seconds (bomb markers and the like). Always one icon, shown first."] },
        { type = "toggle", sub = "important", key = "limit", label = L["Hide long boss and priority debuffs"] },
        { type = "slider", sub = "important", key = "limitSeconds", label = L["Longer than (seconds)"], min = 10, max = 600, step = 5 },
        { type = "text", label = L["Only affects boss/role and priority debuffs. Debuffs without a duration are hidden too while this is on; crowd control and dispellable debuffs always show."] },
        { type = "header", label = L["Badges"] },
        { type = "toggle", sub = "important", key = "bossBadge", label = L["Boss badge (!)"] },
        { type = "text", label = L["A yellow ! in the top-left corner of boss and role debuffs."] },
        { type = "toggle", sub = "important", key = "dispelBadge", label = L["Dispel badge (+)"] },
        { type = "text", label = L["A white + in the top-right corner of debuffs your current specialization can remove. Follows spec and talent changes (out of combat)."] },
    }
    -- 兩個秒數滑桿不閘：表單的 requires 只支援勾選，滑桿下面的灰字講清楚它跟哪個勾選走
    AuraTextRows(list, "important")
    tinsert(list, { type = "text", label = L["The icon count is the limit for the first category that has something; every other category adds at most one more, so with all five showing the row holds up to the icon count + 4."] })
    tinsert(list, { type = "text", label = L["If the regular Debuffs row is also on, it leaves out the kinds shown here (Don't repeat important debuffs, on its page)."] })
    return list
end

-- 減傷（隊伍框）：重大減傷、外部減傷兩組
local function DefensiveSpecs()
    local list = {
        { type = "toggle", sub = "defensives", key = "enabled", label = L["Show"] },
        { type = "text", label = L["Defensive cooldowns on this party member, as the game marks them. The two lists don't overlap."] },
        { type = "header", label = L["Position and layout"] },
        Pos("defensives"),
        { type = "numbers", sub = "defensives", label = L["Icon size"], fields = { { key = "w", label = L["Width"] }, { key = "h", label = L["Height"] } } },
        { type = "dropdown", sub = "defensives", key = "growth", label = L["Grow direction"], items = Specs.GROWTH_ITEMS },
        { type = "slider", sub = "defensives", key = "num", label = L["Icon count"], min = 1, max = 6 },
        { type = "slider", sub = "defensives", key = "spacing", label = L["Spacing"], min = 0, max = 10 },
        { type = "header", label = L["Categories"] },
        { type = "toggle", sub = "defensives", key = "big", label = L["Major defensives"] },
        { type = "toggle", sub = "defensives", key = "ext", label = L["External defensives"] },
    }
    AuraTextRows(list, "defensives")
    tinsert(list, { type = "text", label = L["The icon count is the limit for the first list that has something; the other adds at most one more."] })
    return list
end

local function IconSpecs(els)
    local list = {}
    local defs = {
        { key = "raidtarget", label = L["Raid target marker"] },
        { key = "status",     label = L["Status (combat / resting)"] },
        { key = "leader",     label = L["Leader"] },
        { key = "pvp",        label = "PvP" },
        -- 只有玩家／目標的預設值有 group 鍵，其他單位不會出現這一節
        { key = "group",      label = L["Group number"] },
        -- 只有隊伍框的預設值有 role 鍵。標籤用暴雪的全域字串（「職責」），十二個語系都是官方用語
        { key = "role",       label = _G.ROLE or "Role" },
        -- 只有隊伍框的預設值有 readycheck 鍵。標籤同上，用暴雪的全域字串（「就位確認」）
        { key = "readycheck", label = _G.READY_CHECK or "Ready Check" },
        -- 永恆版的寵物框才有（預設值本身就只在永恆版建）；forever 這道閘是擋「從永恆版匯入的設定檔」
        { key = "happiness",  label = L["Pet happiness"], forever = true },
    }
    for _, d in ipairs(defs) do
        if els.icons[d.key] and (not d.forever or ns.IS_FOREVER) then
            tinsert(list, { type = "header", label = d.label })
            tinsert(list, { type = "toggle", sub = "icons", sub2 = d.key, key = "enabled", label = L["Show"] })
            if d.key == "group" then
                tinsert(list, { type = "text", label = L["Shows the raid group number. Hidden outside a raid, or when the unit isn't in your raid."] })
            elseif d.key == "readycheck" then
                tinsert(list, { type = "text", label = L["Shows each member's answer during a ready check and keeps the result up for 10 seconds after it ends. Anyone who never answered is marked not ready."] })
            elseif d.key == "happiness" then
                tinsert(list, { type = "text", label = L["Shows your hunter pet's mood. An unhappy pet deals less damage."] })
                tinsert(list, { type = "dropdown", sub = "icons", sub2 = d.key, key = "showWhen", label = L["Show when"], items = {
                    { text = L["Always"], value = "always" },
                    { text = L["Content or unhappy"], value = "content" },
                    { text = L["Unhappy only"], value = "unhappy" },
                } })
            end
            -- 只有玩家框的 status 有這兩個鍵，其他單位不會冒出無效選項
            if els.icons[d.key].restAnimated ~= nil then
                tinsert(list, { type = "toggle", sub = "icons", sub2 = d.key, key = "restAnimated",
                                label = L["Animated zzZ while resting"] })
                tinsert(list, { type = "toggle", sub = "icons", sub2 = d.key, key = "combatBlizzard",
                                label = L["Blizzard combat icon"] })
                tinsert(list, { type = "text", label = L["Uses the game's own 16x16 icon; the size below has no effect."] })
            end
            tinsert(list, PosSize("icons", nil, d.key))
            if d.key == "group" then
                tinsert(list, { type = "slider", sub = "icons", sub2 = d.key, key = "size",
                                label = L["Font size"], min = 6, max = 24, step = 1 })
            end
        end
    end
    return list
end

local function InspectSpecs()
    return {
        { type = "toggle", sub = "inspect", key = "enabled", label = L["Show"] },
        { type = "text", label = L["A small button on the frame that opens the inspect window. Only players can be inspected, so it only shows up on them."] },
        { type = "toggle", sub = "inspect", key = "hideInCombat", label = L["Hide during combat"] },
        { type = "header", label = L["Position and size"] },
        PosSize("inspect"),
        { type = "header", label = L["Appearance"] },
        { type = "dropdown", sub = "inspect", key = "style", label = L["Icon"], items = ns.INSPECT_STYLE_ITEMS },
        { type = "color", sub = "inspect", key = "bgColor", label = L["Background color"] },
        { type = "toggle", sub = "inspect", key = "border", label = L["Show border"] },
        { type = "slider", sub = "inspect", key = "alpha", label = L["Opacity"], min = 0.1, max = 1, step = 0.05 },
        { type = "slider", sub = "inspect", key = "iconPadding", label = L["Icon padding"], min = 0, max = 6, step = 1 },
        { type = "header", label = L["Layer"] },
        { type = "slider", sub = "inspect", key = "level", label = L["Layer"], min = 0, max = 20, step = 1 },
        { type = "text", label = L["It has to sit above the health bar and the cast bar to stay clickable; 17 is the default."] },
    }
end

-- 框層文字（名字／等級／狀態…）。血量與能量數字從 v22 起屬於各自的條（BarTextSpecs）
local function TextsSpecs(unitKey)
    local list = {
        { type = "text", label = L["Health and power numbers are set under their own bars (Health bar / Power bar)."] },
        { type = "text", label = TAG_SYNTAX_HELP },
    }
    if ns.IS_FOREVER then tinsert(list, { type = "text", label = TAG_SYNTAX_HELP_FOREVER }) end
    TextListSpecs(list, unitKey, "texts")
    return list
end

local function SpecsFor(unitKey, elementKey)
    local udb = ns.GetUnitDB(unitKey)
    local els = udb.elements
    if elementKey == "frame" then return FrameSpecs(unitKey) end
    if elementKey == "portrait" then return PortraitSpecs() end
    if elementKey == "hpbar" then return BarSpecs("hpbar", true, unitKey) end
    if elementKey == "mpbar" then return BarSpecs("mpbar", false, unitKey) end
    if elementKey == "manabar" then return ManaBarSpecs() end
    if elementKey == "castbar" then return CastbarSpecs() end
    if elementKey == "buffs" then return AuraSpecs("buffs", unitKey) end
    if elementKey == "debuffs" then return AuraSpecs("debuffs", unitKey) end
    if elementKey == "important" then return ImportantSpecs() end
    if elementKey == "defensives" then return DefensiveSpecs() end
    if elementKey == "icons" then return IconSpecs(els) end
    if elementKey == "inspect" then return InspectSpecs() end
    -- 資源條的控件清單跟著專精走、每次現算（Options/Tab_Resource.lua）
    if elementKey == "classpower" then return ns.Options.ResourceForm.Controls() end
    if elementKey == "totem" then return ns.Options.TotemForm.Controls end
    if elementKey == "texts" then return TextsSpecs(unitKey) end
    return {}
end

------------------------------------------------------------
-- 面板生成
------------------------------------------------------------
-- Controls.Resolve 的 nil 安全版（共用層那支假設每一層都在）。
-- 文字條目是 sub → sub2 → index 三層：刪掉條目之後，按鈕會對**舊的**（已藏起來的）
-- 面板再跑一次 refreshers，那時 texts[i] 已經不在；條的 texts 表也可能還沒建。
-- 缺哪一層就回 nil（get 回 nil、set 不寫），不替玩家建表 —— 建表只走「新增文字」。
local function SafeResolve(tbl, spec)
    if spec.sub then tbl = type(tbl) == "table" and tbl[spec.sub] or nil end
    if spec.sub2 then tbl = type(tbl) == "table" and tbl[spec.sub2] or nil end
    if spec.index then tbl = type(tbl) == "table" and tbl[spec.index] or nil end
    return type(tbl) == "table" and tbl or nil
end

local function BuildPanel(unitKey, elementKey)
    local udb = ns.GetUnitDB(unitKey)
    local content = CreateFrame("Frame", nil, scroll.child)
    content:SetPoint("TOPLEFT")
    content:SetSize(520, 1)

    local ctx = {
        get = function(spec)
            -- spec 自己帶 get／set 的（「錨定到」下拉：值不是單一欄位、寫的時候要換算）優先
            if spec.get then return spec.get() end
            local root = (spec.root == "unit" and udb)
                or (spec.root == "frame" and udb.frame)
                or udb.elements
            local t = SafeResolve(root, spec)
            return t and t[spec.key]
        end,
        set = function(spec, v)
            if spec.set then spec.set(v) return end
            local root = (spec.root == "unit" and udb)
                or (spec.root == "frame" and udb.frame)
                or udb.elements
            local t = SafeResolve(root, spec)
            if t then t[spec.key] = v end
        end,
        apply = function() ns.ApplySettings(unitKey) end,
    }
    -- 資源條用自己的 ctx：三態的 followAyije、色塊自建表、apply 先 Reevaluate 與結構性重建
    -- （見 Options/Tab_Resource.lua）。通用 ctx 少任何一件都會壞
    if elementKey == "classpower" then ctx = ns.Options.ResourceForm.ctx end
    -- 召喚物的 root 是 ns.db.units.totem，不在這個單位的 udb 底下（見 Options/Tab_Totem.lua）
    if elementKey == "totem" then ctx = ns.Options.TotemForm.ctx end

    local height, refreshers, rows = Controls.Build(content, SpecsFor(unitKey, elementKey), ctx, 4, -8, 520)
    content:SetHeight(height + 24)
    content:Hide()
    -- textCount：文字表單的**結構**是 build 當下依條目數生的，記下來才比對得出
    -- 「新增／刪除／恢復預設之後條目數變了」（見底部的 SettingsApplied）。
    -- 每個面板只記自己的清單：框層文字面板記 texts、血條面板記 hpbar.texts、能量條記 mpbar.texts
    -- 框架表單的樣式那一節依「單位有沒有啟用」多一行說明（停用時試穿沒有畫面），
    -- 記下建表當下的狀態，啟用開關一動就重建（見底部的 SettingsApplied）。
    -- 只有有樣式那一節的單位要記，其他單位的啟用開關維持原本「不重建」的行為。
    -- ⚠ 不寫成 cond and (x and true or false) or nil：停用時那個 false 會被 or 吃成 nil
    local enabledAtBuild
    if elementKey == "frame" and ns.Styles and ns.Styles.Supports(unitKey) then
        enabledAtBuild = udb.enabled and true or false
    end
    return { frame = content, refreshers = refreshers, height = height + 24,
             rows = rows,
             textCount = TEXT_PANEL_LISTS[elementKey] and TextCountOf(unitKey, elementKey) or nil,
             enabledAtBuild = enabledAtBuild,
             -- 框架表單的位置那一節照「錨不錨、錨誰」長（見 PositionSpecs）：記下來，變了就重建
             anchorSig = elementKey == "frame" and AnchorSig(unitKey) or nil }
end

------------------------------------------------------------
-- 表單快取失效
--
-- 表單的**結構**是 build 當下依 DB 生出來的（文字表單照條目數生，見 TextListSpecs），
-- 之後就一直重用。所以「恢復預設」把文字條目數改掉之後，快取住的那份會停在舊的條數
-- ——多的殘留、少的看不到。設定套用時把那個單位的表單全部丟掉，下次進去重建。
--
-- 只丟該單位的（`unitKey/*`），別的單位沒必要重建。
------------------------------------------------------------
local function InvalidatePanels(unitKey)
    local prefix = unitKey .. "/"
    for id, p in pairs(panels) do
        if id:sub(1, #prefix) == prefix then
            p.frame:Hide()     -- frame 無法銷毀，丟掉參照＋藏起來就好
            panels[id] = nil
        end
    end
end

-- 只丟單一面板（資源條換專精／條件編輯器增刪列時用，別的元件沒必要跟著重建）
local function InvalidatePanel(unitKey, elementKey)
    local id = unitKey .. "/" .. elementKey
    local p = panels[id]
    if p then
        p.frame:Hide()         -- frame 無法銷毀，丟掉參照＋藏起來就好
        panels[id] = nil
    end
end

-- 資源條面板建表時記下的簽章還對不對（專精／型態／主資源／跟隨冷卻管理器，
-- 見 Tab_Resource.lua 的 Signature）。其他面板一律當成新鮮的
local function PanelStale(id)
    local p = panels[id]
    if not (p and p.sig) then return false end
    return p.sig ~= ns.Options.ResourceForm.Signature()
end

local function ShowPanel(unitKey, elementKey)
    for _, p in pairs(panels) do p.frame:Hide() end
    local id = unitKey .. "/" .. elementKey
    -- 資源條：控件清單跟著專精走，簽章不同就丟掉重建（取代原本資源分頁的 specSig 比對）
    if PanelStale(id) then InvalidatePanel(unitKey, elementKey) end
    if not panels[id] then
        -- 記下建表當下的簽章，之後顯示前比對（見 PanelStale）
        local sig = elementKey == "classpower" and ns.Options.ResourceForm.Signature() or nil
        panels[id] = BuildPanel(unitKey, elementKey)
        panels[id].sig = sig
    end
    local p = panels[id]
    for _, fn in ipairs(p.refreshers) do fn() end
    p.frame:Show()
    scroll:SetContentHeight(p.height)
    scroll:SetVerticalScroll(0)
    -- 召喚物：沒放東西時框是空的，調位置等於對著空氣調 → 選到這顆 chip 就填四個示範召喚物，
    -- 選別的就收（分頁切走、關窗分別在底部的 ShowOptionsTab 與 Panel.lua 的 OnHide 收）
    if ns.TotemsSetPreview then
        ns.TotemsSetPreview(unitKey == "player" and elementKey == "totem")
    end
end

-- chip 列換排的門檻寬度（含 CHIP_ROW_SLACK）。chipRow 是左右兩個錨點夾出來的 ⇒ 版面還沒解析時 GetWidth()
-- 可能回 0，退回由視窗寬算出來的同一個值（就是那兩個錨點的算式）
local function ChipRowWidth()
    local w = tab.chipRow:GetWidth()
    if type(w) ~= "number" or w < 1 then
        w = (ns.Options.PANEL_W or 728) - CHIP_ROW_X - CHIP_ROW_R
    end
    return w + CHIP_ROW_SLACK
end

-- 元件切換列：依單位有的元件重排 chip
local function RefreshChips(unitKey)
    local els = ns.GetUnitDB(unitKey).elements
    for _, chip in ipairs(elementChips) do
        -- 規則見 ElementVisible（資源條另看這個專精有沒有副資源）。
        -- ⚠ 每次都現算，不留「上次的可見狀態」：分頁關著時換專精，下次 ShowOptionsTab →
        -- SelectUnit → 這裡拿到的就是新的候選清單（Reevaluate 已經清掉快取）
        chip:SetShown(ElementVisible(els, chip.id, unitKey))
    end
    -- 一排放不下就換到下一排。⚠ chipRow 的**高度不在這裡動** —— 它在 Init 就照
    -- 「全部 chip 都出現」需要的排數留好了。不同單位的 chip 數不一樣，高度跟著算
    -- 的話每換一個單位底下整張表單就上下彈一次。
    W.FlowLayout(tab.chipRow, elementChips, ChipRowWidth(), CHIP_GAP_X, CHIP_GAP_Y, CHIP_H)
    -- 目前選的元件這個單位沒有 → 退回框架
    local ok = false
    for _, chip in ipairs(elementChips) do
        if chip.id == currentElement and chip:IsShown() then ok = true end
    end
    if not ok then currentElement = "frame" end
    for _, chip in ipairs(elementChips) do
        if chip.id == currentElement then chipHighlight(chip) end
    end
end

local function SelectUnit(unitKey)
    -- 換單位＝放掉試穿（樣式卡只屬於那一個單位的表單；切走之後孿生還穿著的話，
    -- 看起來就像那個單位的設定被改了）
    if unitKey ~= currentUnit then ns.Preview.ClearOverrides() end
    currentUnit = unitKey
    RefreshChips(unitKey)
    ShowPanel(unitKey, currentElement)
    ns.Preview.Highlight(unitKey)
    ns.Preview.SetElement(currentElement)
end

local function SelectElement(elementKey)
    currentElement = elementKey
    ShowPanel(currentUnit, elementKey)
    -- 只有選到施法條時預覽才演示假施法（它會蓋住頭像，調別的元件時很礙事）
    ns.Preview.SetElement(elementKey)
end

------------------------------------------------------------
-- 從預覽點進來（點孿生框＝選單位，點孿生框上的光環圖示＝連元件一起選）
--
-- ⚠ 不能只呼叫 SelectUnit：按鈕群組的高亮是掛在**按鈕自己的 OnClick** 上的
-- （見 W.CreateButtonGroup），從外面呼叫的話表單會換、左欄卻還亮著上一個單位，
-- 看起來像點錯了。兩排高亮都要自己補。
------------------------------------------------------------
function ns.Options.FocusUnitElement(unitKey, elementKey)
    local udb = ns.GetUnitDB(unitKey)
    if not udb then return end

    -- 先把選擇寫進狀態，再開分頁。
    -- Options.Open 一定會派送 ShowOptionsTab，而本頁的處理器就是照 currentUnit /
    -- currentElement 把兩排高亮與表單一次擺好 —— 先開再改的話會多閃一次舊的那頁。
    -- 這個單位沒有該元件時就不換（RefreshChips 本來也會退回「框架」）。
    if elementKey and ElementVisible(udb.elements, elementKey, unitKey) then
        currentElement = elementKey
    end
    -- 點別的單位的孿生＝換單位，同 SelectUnit 放掉試穿（之後的 SelectUnit 看到的已經是同一個單位）
    if unitKey ~= currentUnit then ns.Preview.ClearOverrides() end
    currentUnit = unitKey

    -- 面板可能停在別的分頁；帶 tabId 就不會被當成「再按一次＝關閉」
    ns.Options.Open("units")
end

------------------------------------------------------------
-- 左欄單位鈕的縱向排版
--
-- ⚠ y 是**累加**的，不是 -14 - (i-1)*28：名字放不下的語系會換行、按鈕跟著長高
-- （義大利文的「目標的目標的目標」要 233px、三行），後面那幾顆得往下讓位。
-- 字放得下的語系（中韓最長 104px）WrapButton 回 24，位置與高度跟原本逐位元相同。
--
-- 跑兩次：Init 建完一次，分頁真的顯示出來之後再一次。第一次是在**還沒顯示**的框上量的，
-- 而量高度（GetStringHeight）在版面解析前可能回 0 —— 那種情況 WrapButton 會整個收手
-- 退回不換行（寧可字溢出，也不要換了行卻沒長高、第二行畫到下一顆身上），所以要有第二次。
-- WrapButton 可以重複呼叫，結果不會累加；順便讓「換了介面字型」之後的寬度也重新算過。
------------------------------------------------------------
local function LayoutUnitButtons()
    local y = UNIT_BTN_TOP
    for _, b in ipairs(tab._unitButtons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", UNIT_BTN_X, y)
        y = y - (W.WrapButton(b, UNIT_BTN_W, UNIT_BTN_H) + UNIT_BTN_GAP)
    end
end

------------------------------------------------------------
-- 分頁本體
------------------------------------------------------------
local function Init()
    if tab then return end
    tab = ns.Options.NewTabFrame()

    -- 左欄單位清單
    local unitButtons = {}
    for i, info in ipairs(UNIT_LIST) do
        local b = W.CreateButton(tab, info.label, "accent-hover", UNIT_BTN_W, UNIT_BTN_H)
        b.id = info.key
        unitButtons[i] = b
    end
    tab._unitHighlight = W.CreateButtonGroup(unitButtons, SelectUnit)
    tab._unitButtons = unitButtons
    LayoutUnitButtons()

    -- 分隔線
    local sep = ns.Media.NoSnap(tab:CreateTexture(nil, "ARTWORK"))   -- 1px 線：關像素貼齊
    sep:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    sep:SetVertexColor(0, 0, 0, 1)
    sep:SetPoint("TOPLEFT", 128 + UNIT_COL_EXTRA, -10)
    sep:SetPoint("BOTTOMLEFT", 128 + UNIT_COL_EXTRA, 10)
    sep:SetWidth(ns.P.Pixel(1))

    -- 右上：元件切換列
    local chipRow = CreateFrame("Frame", nil, tab)
    chipRow:SetPoint("TOPLEFT", CHIP_ROW_X, -14)
    chipRow:SetPoint("RIGHT", -CHIP_ROW_R, 0)
    chipRow:SetHeight(CHIP_H + CHIP_ROW_PAD)
    tab.chipRow = chipRow
    for _, info in ipairs(ELEMENT_LIST) do
        local chip = W.CreateButton(chipRow, info.label, "accent-hover", 46, CHIP_H)
        chip.id = info.key
        -- 寬度依文字自適應（中文 2-4 字）
        chip:SetWidth(math.max(CHIP_MIN_W, chip:GetFontString():GetStringWidth() + CHIP_TEXT_PAD))
        tinsert(elementChips, chip)
    end
    chipHighlight = W.CreateButtonGroup(elementChips, SelectElement)

    -- chipRow 的高度只算這一次，照「13 顆全部出現」需要的排數留（FlowRows 吃的是
    -- 整個 elementChips，這時還沒有任何一顆被 RefreshChips 藏起來）。
    -- 高度改跟著目前單位算的話，切單位時 chipLine 與底下整張表單會上下彈；
    -- chip 少的單位底下空一排，穩定比緊湊重要。單排時 20+2＝22，與原本相同。
    -- 例外：只有玩家框才有的三顆（魔力條、資源條、召喚物）跟只有隊伍框才有的兩顆（重要減益、減傷）
    -- 永遠不會同時出現 ⇒ 兩組各扣掉另一組算一次、取大的。全部一起算的話，繁中原本剛好一排的玩家框
    -- 會被那兩顆擠成兩排，每個單位的表單都往下多空一排
    local PLAYER_ONLY = { manabar = true, classpower = true, totem = true }
    local PARTY_ONLY = { important = true, defensives = true }
    local function Without(skip)
        local out = {}
        for _, chip in ipairs(elementChips) do
            if not skip[chip.id] then out[#out + 1] = chip end
        end
        return out
    end
    local chipRows = math.max(W.FlowRows(Without(PARTY_ONLY), ChipRowWidth(), CHIP_GAP_X),
                              W.FlowRows(Without(PLAYER_ONLY), ChipRowWidth(), CHIP_GAP_X))
    chipRow:SetHeight(chipRows * CHIP_H + (chipRows - 1) * CHIP_GAP_Y + CHIP_ROW_PAD)

    -- 切換列下方一條淡線
    local chipLine = ns.Media.NoSnap(tab:CreateTexture(nil, "ARTWORK"))
    chipLine:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    chipLine:SetVertexColor(1, 1, 1, 0.08)
    chipLine:SetPoint("TOPLEFT", chipRow, "BOTTOMLEFT", 0, -6)
    chipLine:SetPoint("TOPRIGHT", chipRow, "BOTTOMRIGHT", 0, -6)
    chipLine:SetHeight(ns.P.Pixel(1))

    -- 右下：表單卷軸
    local scrollHolder = CreateFrame("Frame", nil, tab)
    scrollHolder:SetPoint("TOPLEFT", chipRow, "BOTTOMLEFT", 0, -12)
    scrollHolder:SetPoint("BOTTOMRIGHT", -8, 10)
    scroll = W.CreateScrollFrame(scrollHolder)
end

------------------------------------------------------------
-- 表單快取失效（E5）
--
-- 文字表單（框層文字分頁、血條／能量條分頁尾端）是照條目數生出來的，之後一直重用。
-- 「恢復預設」「新增文字」「刪除」把條目數改掉之後，快取住的那份會停在舊的條數
-- —— 多的殘留、少的看不到。
--
-- ⚠ 只在條目數**真的變了**時丟。ApplySettings 是每動一個控件都會跑的，
-- 無條件重建會把輸入焦點與捲動位置弄掉。
-- 註冊放在檔案底部：InvalidatePanels 與 ShowPanel 都要在 scope 裡（宣告在下面的
-- local function 從上面呼叫會拿到全域 nil）。
------------------------------------------------------------
-- 換設定檔：每個面板的 ctx 都把**那一份**設定檔的 udb 捕捉在 closure 裡，
-- 換過去之後那些 closure 還在寫舊表 —— 症狀是「切了設定檔，面板上的數字沒變，
-- 而且一動就改到舊的那份」。全部丟掉重建。
ns.RegisterCallback("ProfileChanged", "unitTabPanels", function()
    for id, p in pairs(panels) do
        p.frame:Hide()      -- frame 無法銷毀，丟參照＋藏起來
        panels[id] = nil
    end
    if tab and tab:IsShown() and currentUnit then
        ShowPanel(currentUnit, currentElement)
    end
end)

ns.RegisterCallback("SettingsApplied", "unitTabPanels", function(unitKey)
    -- 三個帶文字清單的面板（框層文字／血條／能量條）各比各的條數
    local changed = false
    for listName in pairs(TEXT_PANEL_LISTS) do
        local p = panels[unitKey .. "/" .. listName]
        if p and p.textCount ~= TextCountOf(unitKey, listName) then changed = true end
    end
    -- 框架表單：啟用狀態跟建表時不同（樣式那一節的「停用中」說明要出現／消失）
    local fp = panels[unitKey .. "/frame"]
    local udb = ns.GetUnitDB(unitKey)
    if fp and fp.enabledAtBuild ~= nil and udb and fp.enabledAtBuild ~= (udb.enabled and true or false) then
        changed = true
    end
    -- 框架表單：錨定的目標換了（下拉、恢復預設、匯入…）⇒ 位置那一節要換一組列。
    -- 走延一幀的重建：這裡常常還在下拉／按鈕自己的處理器裡，不能當場拆它的父框
    if not changed and fp and fp.anchorSig and fp.anchorSig ~= AnchorSig(unitKey) then
        ns.Options.RebuildUnitPanel(unitKey, "frame", true)
    end
    if not changed then return end
    InvalidatePanels(unitKey)
    -- 現在顯示的那份可能剛被丟掉 → 立刻重建，不然分頁會空著等使用者亂點。
    -- 捲動位置要留著：「新增文字」在清單最底下，重建跳回頂端的話新條目就在畫面外。
    -- 內容高度要等版面解析才更新，所以下一幀再捲回去
    if tab and tab:IsShown() and currentUnit == unitKey then
        local pos = scroll:GetVerticalScroll()
        ShowPanel(currentUnit, currentElement)
        C_Timer.After(0, function()
            local range = scroll:GetVerticalScrollRange() or 0
            scroll:SetVerticalScroll(math.min(pos, range))
        end)
    end
end)

ns.RegisterCallback("ShowOptionsTab", "unitTab", function(id)
    if id ~= "units" then
        if tab then tab:Hide() end
        if ns.TotemsSetPreview then ns.TotemsSetPreview(false) end   -- 停在召喚物時切走分頁
        ns.Preview.ClearOverrides()      -- 切分頁＝放掉試穿（樣式卡在這一頁）
        return
    end
    Init()
    tab:Show()
    -- 顯示出來之後再排一次左欄：Init 那一次是在還沒顯示的框上量的（見 LayoutUnitButtons）
    LayoutUnitButtons()
    for _, b in ipairs(tab._unitButtons) do
        if b.id == currentUnit then tab._unitHighlight(b) end
    end
    SelectUnit(currentUnit)
end)

------------------------------------------------------------
-- 資源條面板的重建與 chip 重算
--
-- 兩個來源，合併成**同一個延一幀的工作**：
--   * ResourceCandidatesChanged（ClassPower.lua 的 Reevaluate 尾端）：換專精／型態／天賦，
--     以及資源表單自己的 ctx.apply（它一定先跑 Reevaluate）。chip 要不要出現、
--     面板簽章對不對，都在這裡重算。
--   * ns.Options.RebuildUnitPanel：條件編輯器舉手的結構性重建（簽章看不出來）。
-- 合併的理由：「還原預設」那種一次同時改到簽章又舉手的操作，分開排兩個 timer 會重建兩次
-- （每次都留一個孤兒 frame）。
--
-- ⚠ 一定要延一幀：ctx.apply 是在控件自己的 OnClick 裡跑的，當場重建等於在處理器裡
-- 把它的父框丟掉。
-- 分頁關著時：chip 與簽章不必管 —— ShowOptionsTab → SelectUnit → RefreshChips／ShowPanel
-- 本來就會現算、比對；只有「舉手要重建」的面板要先丟掉（規則列數變了，簽章比不出來）。
------------------------------------------------------------
local forcedPanels = {}       -- [id] = { unitKey, elementKey, keepScroll }
local flushPending = false
local candidatesChanged = false

-- 丟掉面板快取並（若正顯示）立刻重建；keepScroll 時把捲動位置放回去
local function RebuildNow(unitKey, elementKey, keepScroll)
    local showing = tab and tab:IsShown() and currentUnit == unitKey and currentElement == elementKey
    local offset = (showing and keepScroll and scroll) and scroll:GetVerticalScroll() or 0
    InvalidatePanel(unitKey, elementKey)
    if not showing then return end
    ShowPanel(unitKey, elementKey)
    -- ⚠ 要再延一幀才設得準：內容高度剛換過，這一幀 GetVerticalScrollRange 還是舊值，
    -- 直接設會被舊的上限夾掉（新內容比較短時就會夾出一個看起來隨機的位置）
    if offset > 0 then
        C_Timer.After(0, function()
            scroll:SetVerticalScroll(math.min(offset, scroll:GetVerticalScrollRange() or 0))
        end)
    end
end

local function Flush()
    flushPending = false
    local changed = candidatesChanged
    candidatesChanged = false

    local forced = forcedPanels
    forcedPanels = {}

    if changed and tab and tab:IsShown() and currentUnit == "player" then
        -- chip 列：資源條那顆可能剛出現／消失。目前選的正是它而它被藏掉 ⇒ RefreshChips
        -- 會退回「框架」，表單與預覽要跟著換（之後的 RebuildNow 看它已經不在顯示，只丟快取）
        local before = currentElement
        RefreshChips("player")
        if currentElement ~= before then
            ShowPanel("player", currentElement)
            ns.Preview.SetElement(currentElement)
        elseif currentElement == "classpower" and PanelStale("player/classpower") then
            -- 簽章變了（換專精／型態、跟隨切換）：併進同一批重建，同一幀只建一次
            forced["player/classpower"] = { "player", "classpower", true }
        end
    end

    for _, req in pairs(forced) do
        RebuildNow(req[1], req[2], req[3])
    end
end

local function ScheduleFlush()
    if flushPending then return end
    flushPending = true
    C_Timer.After(0, Flush)
end

-- 給 Tab_Resource 的結構性重建用（條件編輯器增刪列、還原預設、從冷卻管理器複製）
function ns.Options.RebuildUnitPanel(unitKey, elementKey, keepScroll)
    local id = unitKey .. "/" .. elementKey
    local req = forcedPanels[id]
    forcedPanels[id] = { unitKey, elementKey, keepScroll or (req and req[3]) or false }
    ScheduleFlush()
end

------------------------------------------------------------
-- 套用／復原樣式之後（Core/Styles/Assemble.lua 的 Finish）
--
-- 一次換掉的是整個單位的設定：尺寸、文字條數、元件開關全部可能變。走同一套失效機制：
--   * 這幾個單位**其他**的快取面板直接丟（下次點進去重建；範圍是全部單位時全部都丟）
--   * 正在顯示的那一份走 RebuildUnitPanel 延一幀重建 —— 套用鈕就在這份表單裡，
--     當場丟掉等於在按鈕的 OnClick 裡把它的父框拆掉
------------------------------------------------------------
ns.RegisterCallback("StyleApplied", "unitTabPanels", function(unitKeys)
    local showing = tab and tab:IsShown() and currentUnit and (currentUnit .. "/" .. currentElement) or nil
    local rebuildShowing = false
    for _, key in ipairs(unitKeys or {}) do
        local prefix = key .. "/"
        for id, p in pairs(panels) do
            if id:sub(1, #prefix) == prefix then
                if id == showing then
                    rebuildShowing = true
                else
                    p.frame:Hide()     -- frame 無法銷毀，丟掉參照＋藏起來就好
                    panels[id] = nil
                end
            end
        end
    end
    if rebuildShowing then
        ns.Options.RebuildUnitPanel(currentUnit, currentElement, true)
    end
end)

ns.RegisterCallback("ResourceCandidatesChanged", "unitTabChips", function()
    -- Reevaluate 在戰鬥中也會跑（UNIT_MAXPOWER、天賦），分頁沒開著就連 timer 都不排
    if not (tab and tab:IsShown()) then return end
    candidatesChanged = true
    ScheduleFlush()
end)

------------------------------------------------------------
-- 設定搜尋（Options/Search.lua）
--
-- 列舉的是 spec 表本身，所以「單位 × 元件」每一種組合都進得了索引，
-- 不必先把那些分頁建出來（這一頁有 7 個單位 × 最多 11 個元件，
-- 靠「開過才收得到」的做法等於幾乎搜不到東西）。
--
-- 元件的可見性判斷跟 RefreshChips 同一套（ElementVisible）：DB 有這欄、這個職業真的有
-- 註冊該元件，資源條另外要這個專精有副資源。
-- 資源條的控件清單跟著專精走，所以每次列舉都現算（SpecsFor → ResourceForm.Controls，
-- 不快取；索引本身會在 SettingsApplied／ProfileChanged 時失效重建）。跳過去時建出來的
-- 面板 spec 是另一批 table，Search.Reveal 靠內容鍵（type/sub/sub2/key/label）對列。
------------------------------------------------------------
ns.Search.Register("units", {
    label = L["Units"],
    enumerate = function(add)
        for _, u in ipairs(UNIT_LIST) do
            local udb = ns.GetUnitDB(u.key)
            local els = udb and udb.elements
            if els then
                for _, e in ipairs(ELEMENT_LIST) do
                    if ElementVisible(els, e.key, u.key) then
                        add(SpecsFor(u.key, e.key), u.label .. " › " .. e.label,
                            { unit = u.key, element = e.key })
                    end
                end
            end
        end
    end,
    jump = function(payload, spec)
        if not payload then return end
        Init()
        -- 走跟使用者自己點一樣的路徑：SelectUnit 會重排 chip、切面板、同步預覽
        currentElement = payload.element
        SelectUnit(payload.unit)
        for _, b in ipairs(tab._unitButtons) do
            if b.id == payload.unit then tab._unitHighlight(b) end
        end
        local p = panels[payload.unit .. "/" .. payload.element]
        if p then ns.Search.Reveal(scroll, p.frame, p.rows, spec) end
    end,
})
