------------------------------------------------------------
-- 即時預覽：畫面實地孿生框架
-- 與真實框共用同一套元件 builder；差別只在 isPreview 旗標與全假 cache
-- （明文假數字 → 百分比算術、平滑動畫全部合法，完全不碰秘密值）
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local UnitPowerType, UnitPowerMax = UnitPowerType, UnitPowerMax
local IsSecret = ns.IsSecret

ns.Preview = {}
local Preview = ns.Preview

local twins = {}         -- [unitKey] = { uf, ... }（boss 有 3 個、party 有 4 個）
-- 隊伍裡的自己那格（frame.includeSelf，Core/PartySelf.lua）：[unitKey] = uf（party、partytarget 各一顆）。
-- ⚠ 不放進 twins[unitKey] 的清單：Preview.TwinOf("party", n) 對 n＝1..4 一定要回隊友那四格，
--   隊伍的目標的錨定配對（ns.AnchorHost）靠它；插進去的話每一格都錯開一位
local selfTwins = {}
local OpenTwinsFor       -- 前置宣告：Rebuild 要用，實體在下面「開關」那一節
local ticker
local isOpen = false
local suppressedReal = false
-- 設定面板開著＝孿生可以點（切選單）也可以拖（改位置）。編輯模式開的預覽不算：
-- 那邊自己蓋 EditModeSystemSelectionTemplate，藍色選取框會吃掉滑鼠。
local interactive = false

------------------------------------------------------------
-- 試穿（樣式快速選擇，見 Core/Styles.lua 與 Core/Styles/）
--
-- overrides[unitKey] ＝ 一張臨時的單位設定表（樣式 ＋ 玩家的保留欄位），**不是**存檔那張。
-- 有 override 的單位，孿生的 uf.db 指到它；真實框與存檔在試穿期間完全不動。
-- 所有「重指 uf.db」的地方一律走 TwinDB，不要直接寫 ns.GetUnitDB。
--
-- 拖曳：試穿中的孿生照樣能拖，而且**寫回存檔**的 frame.x/y（SavedFrameDB）。
--   位置在保留清單裡（樣式不改位置），寫進臨時表的話放開就丟了；寫存檔、再由 Rebuild
--   把保留欄位從存檔重抄一次進臨時表，孿生就停在放開的地方，套用之後也還在那裡。
--   （另一個選項「試穿中不能拖」要在三個掛勾點各加一道閘，而且玩家試穿時想挪一下看位置
--   是很自然的動作，擋掉反而像壞了。）
------------------------------------------------------------
local overrides = {}       -- [unitKey] = 臨時設定表
local overrideTags = {}    -- [unitKey] = 樣式 id（設定頁拿來標「試穿中」那張卡）
local staleTwins = {}      -- [unitKey] = true：脫下試穿時沒能重建（戰鬥中／預覽沒開），下次開窗補

local function TwinDB(unitKey)
    return overrides[unitKey] or ns.GetUnitDB(unitKey)
end

-- 隊伍框的自動步距要看隊伍的目標正在用哪一份（ns.StackCompanionDB）：試穿中是臨時表
function Preview.TwinDBOf(unitKey) return TwinDB(unitKey) end

-- 拖曳寫回的永遠是存檔（理由見上）
-- 錨定在別的單位框上的（隊伍的目標）回的是 frame.anchor：拖的是貼上去之後的位移（ns.DragDB）
local function SavedFrameDB(uf)
    local udb = ns.GetUnitDB(uf.unitKey)
    return udb and ns.DragDB(uf, udb.frame)
end

-- 錨定找宿主用：這個 unitKey 的第 index 顆孿生（ns.AnchorHost）。index 是隊友的編號（token 裡的數字），不是排第幾格
function Preview.TwinOf(unitKey, index)
    local list = twins[unitKey]
    return list and list[index or 1] or nil
end

-- 自己那格的孿生（沒勾「包含自己」⇒ nil）
function Preview.SelfTwinOf(unitKey)
    local me = selfTwins[unitKey]
    return me and me.selfWanted and me or nil
end

-- 這個 unitKey 的所有孿生（隊友那幾格＋自己那格，自己那格不管有沒有勾都算進來：重指 db、重建要一起做）
local function TwinsWithSelf(unitKey)
    local me = selfTwins[unitKey]
    if not me then return twins[unitKey] or {} end
    local out = {}
    for i, uf in ipairs(twins[unitKey] or {}) do out[i] = uf end
    out[#out + 1] = me
    return out
end

-- 多格單位只有排在第一格的才能拖（拖了整組跟著走）；自由排列時每一格各拖各的（ns.StackDragDB）。
-- getter 每次現算：自己那格排第一、還是接在最後，設定面板開著時就能改，掛勾時的那一格之後可能已經不是第一格了。
-- 回 nil ＝ 這一格不能拖（ns.AttachDrag 會略過）。寫回的永遠是存檔
local function FirstSlotDB(uf)
    local udb = ns.GetUnitDB(uf.unitKey)
    return udb and ns.StackDragDB(uf, udb.frame)
end

-- 貼在別的孿生上的孿生重新定位一次。孿生是照 ns.db.units 的 pairs 順序建的，
-- 貼人的那一排可能比宿主早建（當下找不到宿主、退回畫面座標）；宿主補建之後也要重貼
local function ReanchorTwins()
    for _, list in pairs(twins) do
        for _, uf in ipairs(list) do
            local a = uf.db and uf.db.frame and uf.db.frame.anchor
            if type(a) == "table" and a.on then ns.ApplyFramePosition(uf) end
        end
    end
end

------------------------------------------------------------
-- 假資料
------------------------------------------------------------
local FAKE_BASE = {
    player       = { name = L["Mili"],     pc = true,  reaction = 5, level = 80 },
    target       = { name = L["Training Dummy"], pc = false, reaction = 2, level = 82,
                     creaturetype = L["Mechanical"], classificationKey = "elite" },
    targettarget = { name = L["Mili"],     pc = true,  reaction = 5, level = 80 },
    -- 目標的目標的目標：打怪時是「目標 → 坦 → 坦在打的那隻」，所以套回敵對那組，
    -- 疊在目標的目標（玩家那組）上方剛好一眼分得出是兩格
    targettargettarget = { name = L["Training Dummy"], pc = false, reaction = 2, level = 82,
                           creaturetype = L["Mechanical"] },
    focus        = { name = L["Training Dummy"], pc = false, reaction = 2, level = 81 },
    focustarget  = { name = L["Mili"],     pc = true,  reaction = 5, level = 80 },
    -- ⚠ 寵物是「玩家控制但**不是**玩家」：isPlayer 要明寫 false。
    -- 這個差別正是上色路徑的分岔點（真玩家吃 classFile、寵物吃 ownerClass），
    -- 以前 isPlayer 直接等於 pc，預覽顯示職業色、真實框卻是白的 —— bug 就這樣被藏住。
    pet          = { name = L["Pet"],     pc = true,  isPlayer = false,
                     reaction = 5, level = 80, creaturetype = L["Beast"] },
    -- 寵物的目標：通常是寵物正在打的怪，所以套目標框那組假資料（敵對、非玩家）
    pettarget    = { name = L["Training Dummy"], pc = false, reaction = 2, level = 80,
                     creaturetype = L["Mechanical"] },
    boss         = { name = L["Boss"],     pc = false, reaction = 2, level = 83,
                     classificationKey = "worldboss" },
    -- 首領的目標：實戰上幾乎都是坦，所以套玩家那組假資料
    bosstarget   = { name = L["Mili"],     pc = true,  reaction = 5, level = 80 },
    -- 隊伍的目標：隊友打的多半是敵人（示範用敵對色，跟旁邊隊伍框的職業色分得開）
    partytarget  = { name = L["Target"],   pc = false, reaction = 2, level = 80 },
    -- 隊伍：四格各不相同，真正的內容在下面的 PARTY_SLOTS
    party        = { name = L["Mili"],     pc = true,  reaction = 5, level = 80 },
}

------------------------------------------------------------
-- 依格數覆寫（目前只有隊伍框）
--
-- 一份設定多個框的單位，假資料預設是同一份（首領三格長一樣沒關係，看的是排列）。
-- 隊伍框不行：使用者要在預覽裡同時看到「職責圖示、職業色、半血、死亡」各長什麼樣，
-- 四格一樣就等於只看到一種狀態。所以每格一組：坦（滿血）／補（82%）／輸出（45%）／
-- 輸出（死亡）。名字直接用暴雪的職業名（十二個語系都是官方譯名，不必進語系表）。
--
-- 這幾格的血量**固定不動**（previewFixed）：Tick 的掉血補血循環會讓「死亡」那格復活、
-- 「滿血」那格掉血，四種狀態就對不上了。
-- 就位確認（readyCheck）同理：三種圖各放一格，最後一格不放（留一格乾淨的框對樣式）
------------------------------------------------------------
local PARTY_SLOTS = {
    { classFile = "WARRIOR", role = "TANK",    hp = 100, powertype = 1, maxmp = 100, readyCheck = "ready" },   -- 怒氣
    { classFile = "PRIEST",  role = "HEALER",  hp = 82, readyCheck = "waiting" },
    { classFile = "MAGE",    role = "DAMAGER", hp = 45, readyCheck = "notready" },
    { classFile = "DRUID",   role = "DAMAGER", hp = 0 },
}
-- 自己那格（frame.includeSelf）：用玩家本人的名字與職業、滿血（使用者要對的是「自己排在哪一格」，
-- 名字一看就認得出是自己）。職責照目前專精，讀不到退「輸出」。名字是自己的、脫戰明文
PARTY_SLOTS.self = function()
    local role = "DAMAGER"
    local spec = GetSpecialization and GetSpecialization()
    if spec and GetSpecializationRole then
        local r = GetSpecializationRole(spec)
        if type(r) == "string" and not IsSecret(r) and r ~= "NONE" then role = r end
    end
    local name = UnitName("player")
    if IsSecret(name) or type(name) ~= "string" then name = nil end
    return { classFile = ns.playerClass, role = role, hp = 100, name = name, readyCheck = "ready" }
end
local SLOT_OVERRIDES = { party = PARTY_SLOTS }

-- 每個 unitKey 預覽幾格（沒列的多格單位是 3 格）
local TWIN_COUNT = { party = 4, partytarget = 4 }

-- 玩家框的範例資源要跟本人一致：以前所有單位一律「魔力 15萬/25萬」，暗牧（瘋狂 0～100）
-- 看到的範例就跟實際框對不上，顏色也是法力藍。玩家本人的資源型態與上限脫戰是明文
-- （預覽開不了戰鬥），其他單位還是假魔力。上限讀不到（秘密／0）時非魔力一律退 100：
-- 怒氣／能量／集中／瘋狂／惡魔之怒這些本來就是 100 刻度。
local FAKE_MANA_MAX = 250000
local function PlayerPowerFields()
    local ptype = UnitPowerType("player")
    if IsSecret(ptype) or type(ptype) ~= "number" then ptype = 0 end
    local max = UnitPowerMax("player", ptype)
    if IsSecret(max) or type(max) ~= "number" or max <= 0 then
        max = (ptype == 0) and FAKE_MANA_MAX or 100
    end
    return ptype, max
end

local function ApplyPowerFields(cache, unitKey)
    local ptype, max = 0, FAKE_MANA_MAX
    if unitKey == "player" then ptype, max = PlayerPowerFields() end
    cache.powertype = ptype
    cache.previewValues.maxmp = max
    cache.previewValues.curmp = math.floor(max * cache.previewMP / 100)
    return ptype
end

-- 套用依格數覆寫（見 PARTY_SLOTS）。血量四個欄位要一起改：條吃 previewHP、
-- 文字吃 previewValues、上色吃 frachp、狀態文字吃 dead
local FAKE_MAX_HP = 1650000
local function ApplySlot(cache, slot)
    local file = slot.classFile
    local name = slot.name or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or file
    cache.name, cache.firstname, cache.fullname = name, name, name
    cache.classFile = file
    cache.class = name
    cache.race = ""
    cache.previewRole = slot.role
    cache.previewReadyCheck = slot.readyCheck
    cache.previewFixed = true
    local hp = slot.hp
    cache.previewHP = hp
    cache.frachp = hp / 100
    cache.perchp = hp
    cache.previewValues.curhp = math.floor(FAKE_MAX_HP * hp / 100)
    cache.previewValues.perchp = hp
    cache.dead = (hp == 0)
    if slot.powertype then
        cache.powertype = slot.powertype
        cache.previewValues.maxmp = slot.maxmp
        cache.previewValues.curmp = math.floor(slot.maxmp * cache.previewMP / 100)
    end
    if cache.dead then
        cache.previewMP, cache.fracmp, cache.percmp = 0, 0, 0
        cache.previewValues.curmp, cache.previewValues.percmp = 0, 0
    end
end

local function BuildFakeCache(unitKey, stackIndex)
    local base = FAKE_BASE[unitKey] or FAKE_BASE.player
    local cls = ns.db.global.classification
    -- isPlayer 預設跟 pc 一樣，但可以個別覆寫（寵物就是 pc=true / isPlayer=false）
    local isPlayer = base.isPlayer
    if isPlayer == nil then isPlayer = base.pc end
    local cache = {
        name = base.name,
        classFile = isPlayer and ns.playerClass or nil,
        class = isPlayer and (UnitClass("player")) or "",
        race = isPlayer and (UnitRace("player")) or "",
        creaturetype = base.creaturetype or "",
        pc = base.pc,
        isPlayer = isPlayer,
        -- 玩家控制但不是玩家 → 吃主人的職業色，跟真實框同一條路（見 Core/Cache.lua）
        ownerClass = (not isPlayer) and base.pc and ns.playerClass or nil,
        -- 寵物專精色：用玩家真的寵物專精（非獵人是 nil → 退主人職業色，同真實框）
        petSpec = (unitKey == "pet") and ns.Cache.PlayerPetSpec() or nil,
        reaction = base.reaction,
        level = base.level,
        classification = base.classificationKey and cls[base.classificationKey] or "",
        -- [group] 走字串 tag 的預覽路徑（cache[tag] 直取）。不給值的話預覽一片空白，
        -- 玩家沒辦法對位置 —— 真實框只有在團隊裡才畫得出來
        group = "3", group_label = (GROUP or "Group") .. " 3",
        -- 永恆版的三個字串 tag：預覽沒有姓氏；快樂度只有寵物框有（固定「高興」，同圖示）
        firstname = base.name, surname = "", fullname = base.name,
        happiness = (ns.IS_FOREVER and unitKey == "pet") and PET_HAPPINESS3 or "",
        powertype = 0,            -- 玩家框由下面 ApplyPowerFields 換成本人的資源
        dead = false, ghost = false, offline = false,
        afk = false, dnd = false, tapped = false,
        assist = base.pc, hostile = not base.pc, attackable = not base.pc,
        incombat = false,
        frachp = 0.75, perchp = 75, fracmp = 0.6, percmp = 60,
        previewHP = 75, previewMP = 60,
        previewValues = {
            curhp = 1234500, maxhp = 1650000,
            curmp = 150000, maxmp = FAKE_MANA_MAX,
            perchp = 75, percmp = 60,
            shields = 186000, healabsorbs = 92000,
        },
    }
    ApplyPowerFields(cache, unitKey)
    -- stackIndex 這裡是「第幾個隊友」（token 編號），自己那格傳 "self"
    local slots = SLOT_OVERRIDES[unitKey]
    local slot = slots and slots[stackIndex or 1]
    if type(slot) == "function" then slot = slot() end
    if slot then ApplySlot(cache, slot) end
    return cache
end

------------------------------------------------------------
-- 假光環（Auras 元件在預覽時不建容器，這裡鋪靜態圖示）
------------------------------------------------------------
local auraDemoStep = 0      -- 調光環時，預覽循環演示數量（見 DemoCount）

local FAKE_AURA_ICONS = {
    136085, 135987, 136078, 132333, 135932, 136048, 135953, 136105,
}

-- 假的剩餘秒數。刻意用長短不一的值：使用者要看的是「數字疊在圖示上會不會擠」，
-- 全部同一個數字看不出最寬的情況。
local FAKE_DURATIONS = { 42, 8, 118, 3, 27, 15 }
local FAKE_STACKS    = { 2, 12, 3, 0, 8, 5 }      -- 0 = 不顯示層數（留一個看沒層數的樣子）
-- ⚠ 第一個一定要有層數：演示序列的第一步只畫 1 個圖示，那時看不到數字的話，
-- 調層數位置就等於瞎調

-- ⚠ 這支要跟真的長一樣，否則「預覽」就失去意義 —— 使用者調的是尺寸與樣式，
-- 而真正的 AuraButton 是暴雪畫的、插件塞不進假資料，只能在這裡自己重現一份。
-- 兩件以前漏掉的：
--   1. **生長方向只認了「往上」**，不認右到左。首領框的減益用 RLBT（右緣對齊框架、
--      往左長），舊寫法會從 x=220 往**右**排，整排飛到框外面去
--   2. 沒有秒數與層數。那正是使用者要在預覽裡看的東西
-- 演示用的數量序列：1 個 → 幾個 → 剛好一列 → 換行。
-- ⚠ 這是「生長方向」那個選項的**說明方式**。「左→右，往上」到底是什麼意思、
-- x/y 釘的又是哪一角，用文字寫再清楚都不如讓它演一次 —— 數量從 1 長到換行，
-- 哪一邊不動、往哪個方向長，一眼就看得出來。
local function DemoCount(edb, elementName)
    -- 一排式（重要減益、減傷）：1 → 2 → 3 顆（演示「以幾顆為準置中」怎麼長；真的那排五類全出現才會多到換行）
    if ns.AURA_ROW and ns.AURA_ROW[elementName] then
        local seq = { 1, 2, 3 }
        return math.min(seq[(auraDemoStep % #seq) + 1], math.max(1, edb.num or 3))
    end
    local perRow = math.max(1, edb.perRow or 8)
    local seq = { 1, math.min(3, perRow), perRow, perRow + 2 }
    local n = seq[(auraDemoStep % #seq) + 1]
    return math.max(1, math.min(n, edb.maxCount or 40, 12))
end

local function BuildFakeAuras(uf, elementName, edb, countOverride)
    uf.fakeAuras = uf.fakeAuras or {}
    local list = uf.fakeAuras[elementName]
    if not list then
        list = {}
        uf.fakeAuras[elementName] = list
    end
    -- 停用：把已經畫出來的假圖示全部藏掉（漏這步就會「取消勾選卻卡著不消失」）
    if not edb or edb.enabled == false then
        for _, b in ipairs(list) do b:Hide() end
        return
    end

    local w, h = edb.w or 20, edb.h or 20
    local gap  = edb.spacing or 0
    local perRow = math.max(1, edb.perRow or 8)
    local count = countOverride or math.min(perRow, 6)
    -- 一排式（重要減益、減傷）：num 顆一排；平常示範 3 顆（減傷 2 顆）就好
    local isRow = ns.AURA_ROW and ns.AURA_ROW[elementName]
    if isRow then
        perRow = math.max(1, edb.num or 3)
        count = countOverride or math.min(perRow, elementName == "defensives" and 2 or 3)
    end
    -- 左緣：「以幾顆為準置中」跟真的那顆同一支算法（Core/AuraRecords.lua 的 CenterShift）
    local x0 = edb.x or 0

    -- 錨點角與真的那顆一致（見 Elements/Auras.lua 的 AnchorContainer）：
    -- 往上長就用 BOTTOM 邊釘原點，往左長就用 RIGHT 邊
    local g = edb.growth or "LRTB"
    local growUp   = g:find("BT") ~= nil
    local growLeft = g:find("RL") ~= nil       -- ⚠ 用 find 不是 sub(1,2)：TBRL／BTRL 的水平方向在第 3-4 碼
    local vert     = g:sub(1, 1) == "T" or g:sub(1, 1) == "B"
    local corner = (growUp and "BOTTOM" or "TOP") .. (growLeft and "RIGHT" or "LEFT")
    -- 只有往右長的橫排會置中（同 Elements/Auras.lua 的 AnchorContainer）；沒有 centerOn 鍵的元件 CenterShift 是 0
    if isRow and not growLeft and not vert and ns.AuraRecords then
        x0 = x0 - ns.AuraRecords.CenterShift(edb)
    end

    for i = 1, count do
        local b = list[i]
        if not b then
            -- Button 而不是 Frame：圖示要能點（跳到對應的增益／減益分頁）
            b = CreateFrame("Button", nil, uf, "BackdropTemplate")
            -- 同真實光環：外框 1 實體像素（Elements/Auras.lua 的 BORDER），圖示關像素貼齊
            local px = ns.P.Pixel(1)
            b.icon = ns.Media.NoSnap(b:CreateTexture(nil, "ARTWORK"))
            b.icon:SetPoint("TOPLEFT", px, -px)
            b.icon:SetPoint("BOTTOMRIGHT", -px, px)
            b.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
            b.dur = b:CreateFontString(nil, "OVERLAY")
            b.dur:SetPoint("CENTER", b, "CENTER", 0, 0)
            b.stack = b:CreateFontString(nil, "OVERLAY")
            -- 光環排在框外（上面或下面），是「這個元件在哪裡」最直觀的靶。
            -- elementName 對每一條 list 都是固定的（表是 uf.fakeAuras[elementName]），
            -- 所以抓進 closure 是安全的。
            b:RegisterForClicks("LeftButtonUp")
            b:SetScript("OnClick", function(self)
                if ns.WasDragging(self) then return end
                if ns.Options and ns.Options.FocusUnitElement then
                    ns.Options.FocusUnitElement(uf.unitKey, elementName)
                end
            end)
            -- 從圖示上拖曳＝搬整個框（不然框底下那排光環會變成拖不動的死角）。只有第一格能拖（FirstSlotDB 現算）
            ns.AttachDrag(b, uf, function() return FirstSlotDB(uf) end, function()
                ns.ApplySettings(uf.unitKey)
            end)
            b:EnableMouse(interactive)
            list[i] = b
        end
        b:SetSize(w, h)
        -- 層級跟真的那顆一樣墊在條上面（真的掛在 holder 12 底下的容器 13、按鈕 14，Elements/Auras.lua）：
        -- 重要減益、減傷擺在框裡，不墊的話被血條（4）蓋住
        -- 一排式元件指定了層級（edb.level，團隊風格的重要減益蓋在名字上）就照它：真的容器在那一層、按鈕再 +1
        b:SetFrameLevel((ns.AURA_ROW[elementName] and tonumber(edb.level) and tonumber(edb.level) + 1) or 14)
        b:SetBackdrop({ bgFile = "Interface\\BUTTONS\\WHITE8X8" })
        ns.Media.NoSnapBackdrop(b)
        if ns.AURA_KIND and ns.AURA_KIND[elementName] == "debuff" then
            b:SetBackdropColor(0.8, 0.1, 0.1, 1)
        else
            b:SetBackdropColor(0, 0, 0, 1)      -- 同真實增益：1px 黑框
        end
        b.icon:SetTexture(FAKE_AURA_ICONS[(i - 1) % #FAKE_AURA_ICONS + 1])

        -- 秒數：跟著 durationText 開關走。位置與字級都照抄真的那顆
        -- （Elements/Auras.lua 的 InitAuraButton）—— 置中、0.55 倍圖示高。
        -- ⚠ 這裡曾經是貼底邊、0.5 倍，跟實際長得不一樣，預覽就失去意義了。
        if edb.durationText then
            ns.Media.SetFont(b.dur, math.max(8, math.floor(h * 0.55)), "OUTLINE", ns.db.global.font)
            -- 寫法照全域的光環倒數格式（118 → "1:58"／"2m"），跟真的那顆一致
            local sec = FAKE_DURATIONS[(i - 1) % #FAKE_DURATIONS + 1]
            b.dur:SetText(ns.AuraPreviewDurationText and ns.AuraPreviewDurationText(sec) or tostring(sec))
            -- 顏色照真的那顆同一份點列表取（Core/AuraRecords.lua 的 DurationColorPoints／DurationColorAt），
            -- 不另寫判斷。只取顏色、不取 alpha：超過顯示門檻的假秒數照舊畫出來（看得到數字疊在圖示上的寬度），
            -- 顏色是那一段沿用的一般色
            local AR = ns.AuraRecords
            local r, g, bl = 1, 1, 1
            if AR and AR.DurationColorPoints then
                r, g, bl = AR.DurationColorAt(AR.DurationColorPoints(edb), sec)
            end
            b.dur:SetTextColor(r, g, bl)
            b.dur:Show()
        else
            b.dur:Hide()
        end

        local n = FAKE_STACKS[(i - 1) % #FAKE_STACKS + 1]
        if edb.showStack and n > 0 then
            ns.Media.SetFont(b.stack, edb.stackSize or 10, "OUTLINE", ns.db.global.font)
            -- 位置跟真的同一套（Elements/Auras.lua 的 InitAuraButton）：錨點是
            -- 「文字的哪一角貼到圖示的同一角」，偏移的正負方向隨錨點改變。
            -- ⚠ 每次都要重下 SetPoint，不能只在建立時設 —— 使用者就是要在這裡
            -- 一邊調錨點一邊看效果
            local a = edb.stackAnchor or "TOP"
            b.stack:ClearAllPoints()
            b.stack:SetPoint(a, b, a, edb.stackX or 0, edb.stackY or 4)
            b.stack:SetText(tostring(n))
            b.stack:Show()
        else
            b.stack:Hide()
        end

        -- 位移：沿主軸排，排滿 perRow 個就換一行（往次軸方向疊）。
        -- ⚠ 假光環一度沒有換行，perRow 設 6 卻把 8 個排成一直線 —— 而「換行」正是
        -- 生長方向那個選項要演示的一半。真的容器是靠 SetFlowLayoutMaximumLineSize
        -- 換行的，這裡要自己算。
        --   橫向主軸（LR/RL）：col 沿水平、row 往上或往下疊
        --   縱向主軸（TB/BT）：col 沿垂直、row 往左或往右疊
        local col = (i - 1) % perRow
        local row = math.floor((i - 1) / perRow)
        local stepW, stepH = w + gap, h + gap
        local dx, dy
        if vert then
            dy = (growUp and 1 or -1) * col * stepH
            dx = (growLeft and -1 or 1) * row * stepW
        else
            dx = (growLeft and -1 or 1) * col * stepW
            dy = (growUp and 1 or -1) * row * stepH
        end
        b:ClearAllPoints()
        b:SetPoint(corner, uf, "TOPLEFT", x0 + dx, (edb.y or 0) + dy)
        b:Show()
    end
    for i = count + 1, #list do list[i]:Hide() end
end

------------------------------------------------------------
-- 孿生生命週期
------------------------------------------------------------
-- 隊伍（與隊伍的目標）的孿生排第幾格：同真實框的算法（Core/PartySelf.lua），人數固定是四個假隊友。
-- index ＝ 第幾個隊友；isSelf ＝ 自己那格
local function PartyTwinStack(index, isSelf)
    local pdb = ns.GetUnitDB("party")
    local fdb = pdb and pdb.frame
    local inc = fdb and fdb.includeSelf == true
    local first = not (fdb and fdb.selfFirst == false)
    local key = isSelf and "partyplayer" or ("party" .. (index or 1))
    -- 依職責排格（frame.roleSlots）：四個假隊友的職責照 PARTY_SLOTS（坦／補／輸出／輸出），自己照目前專精；全部當作在場
    if fdb and fdb.roleSlots == true then
        local map = ns.PartySelf.RoleMap(inc, first, TWIN_COUNT.party, function(k)
            if k == "partyplayer" then return PARTY_SLOTS.self().role end
            local slot = PARTY_SLOTS[tonumber(k:match("%d"))]
            return slot and slot.role
        end, function() return true end, fdb.freeLayout == true)
        return map[key] or 1
    end
    return ns.PartySelf.StackIndex(key, inc, first, TWIN_COUNT.party) or 1
end
local PARTY_LAYOUT = { party = true, partytarget = true }

-- index：多格單位的第幾個（token 編號）；isSelf：隊伍裡的自己那格（index 給 nil）
local function SpawnTwin(unitKey, stackIndex, isSelf)
    local uf = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    uf.isPreview = true
    uf.unit = "player"           -- 安全 token；元件的預覽分支不會真的拿去查
    uf.unitKey = unitKey
    -- 同真實框（Core/UnitFrame.lua 的 SpawnUnitFrame）：錨定配對看 tokenIndex、排位看 stackIndex，
    -- bossIndex 只有首領本身才有
    uf.tokenIndex = stackIndex
    uf.selfSlot = isSelf or nil
    uf.stackIndex = stackIndex
    if PARTY_LAYOUT[unitKey] then uf.stackIndex = PartyTwinStack(stackIndex, isSelf) end
    if unitKey == "boss" then uf.bossIndex = stackIndex end
    uf.db = TwinDB(unitKey)
    uf.cache = BuildFakeCache(unitKey, isSelf and "self" or stackIndex)
    uf.elements = {}
    ns.ApplyFramePosition(uf)
    ns.BuildElements(uf)
    ns.ApplyTargetHighlight(uf)   -- 第一格示意「選中目標」的邊框
    for _, name in ipairs(ns.AURA_ELEMENTS) do
        BuildFakeAuras(uf, name, uf.db.elements and uf.db.elements[name])
    end
    ns.Refresh(uf, "unitchanged")
    uf:Hide()
    return uf
end

-- 自己那格只算有勾「包含自己」的（沒勾的藏著，不給它高亮、選取框、滑鼠）
local function EachTwin(fn)
    for unitKey, list in pairs(twins) do
        for _, uf in ipairs(list) do fn(uf, unitKey) end
    end
    for unitKey, me in pairs(selfTwins) do
        if me.selfWanted then fn(me, unitKey) end
    end
end
Preview.EachTwin = EachTwin

------------------------------------------------------------
-- 設定面板開著時的直接操作
--
-- 拖曳沿用編輯模式那套（ns.AttachDrag：游標差值、吸附、寫回 db.frame.x/y），
-- 差別只在這裡是孿生自己吃滑鼠，不蓋藍色選取框。
-- RegisterForDrag 與 OnClick 可以並存：暴雪自己分辨「有沒有拖過門檻」，
-- 拖過了就走 OnDragStart、沒拖就放手時走 OnClick，不必自己量距離。
------------------------------------------------------------
-- 錨在框**外面**的元件：它們是框的子物件，但畫在框體之外（資源條與魔力小條掛在
-- 框底下），所以父層的 EnableMouse 管不到它們，要一個一個開。
--   element ＝ 點下去跳到單位分頁的哪個元件（資源條也是玩家框的一顆 chip，不再有自己的分頁）
local OUTSIDE_ELEMENTS = {
    classpower = { element = "classpower" },
    manabar    = { element = "manabar" },
}

local function HookOutsideElement(uf, unitKey, region, target)
    if region.__optionsHooked then return end
    region.__optionsHooked = true
    -- 這兩個是 Frame 不是 Button，沒有 OnClick 可用
    region:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or ns.WasDragging(self) then return end
        if ns.Options.FocusUnitElement then
            ns.Options.FocusUnitElement(unitKey, target.element)
        end
    end)
    if not (uf.stackIndex and uf.stackIndex > 1) then
        ns.AttachDrag(region, uf, function() return SavedFrameDB(uf) end, function()
            ns.ApplySettings(unitKey)
        end)
    end
end

local function HookTwinMouse(uf, unitKey)
    if uf.__optionsHooked then return end
    uf.__optionsHooked = true
    uf:RegisterForClicks("LeftButtonUp")
    uf:SetScript("OnClick", function(self)
        if ns.WasDragging(self) then return end
        if ns.Options and ns.Options.FocusUnitElement then
            ns.Options.FocusUnitElement(unitKey)
        end
    end)
    -- 多格的單位（首領、隊伍）只有第一格可拖，跟編輯模式同一個規則（拖了整組跟著走）。
    -- 一律掛上、由 getter 現算是不是第一格：隊伍包含自己時哪一格排第一會跟著設定變
    ns.AttachDrag(uf, uf, function() return FirstSlotDB(uf) end, function()
        ns.ApplySettings(unitKey)
    end)
end

function Preview.ApplyInteractive()
    EachTwin(function(uf, unitKey)
        if interactive then HookTwinMouse(uf, unitKey) end
        uf:EnableMouse(interactive)
        -- 光環圖示是各自獨立的框，要一個一個開（它們排在框外面，不吃父層的設定）
        if uf.fakeAuras then
            for _, list in pairs(uf.fakeAuras) do
                for _, b in ipairs(list) do b:EnableMouse(interactive) end
            end
        end
        for ename, target in pairs(OUTSIDE_ELEMENTS) do
            local region = uf.elements and uf.elements[ename]
            if region then
                if interactive then HookOutsideElement(uf, unitKey, region, target) end
                region:EnableMouse(interactive)
            end
        end
    end)
end

function Preview.Rebuild(unitKey)
    if not isOpen then return end
    local list = twins[unitKey]
    if not list then
        -- 停用的單位開窗時不建孿生（見 OpenTwinsFor）；面板開著時才勾起來的，在這裡補建
        local udb = ns.GetUnitDB(unitKey)
        if not (udb and udb.enabled) then return end
        OpenTwinsFor(unitKey)
        list = twins[unitKey]
        if not list then return end
    end
    -- 試穿中：保留欄位（位置、縮放、顯示條件、顏色…）每次重建前從存檔重抄一次，
    -- 試穿期間拖曳孿生或改顏色寫的是存檔，孿生要跟著反映（見檔頭「試穿」那節）
    if overrides[unitKey] and ns.Styles then
        ns.Styles.CopyPreserved(overrides[unitKey], ns.GetUnitDB(unitKey), unitKey, overrideTags[unitKey])
    end
    -- 隊伍：自己那格要不要有、每一格排第幾，在重建之前先算好（位置照新的排法定）
    if PARTY_LAYOUT[unitKey] then Preview.SyncPartySelf() end
    for _, uf in ipairs(TwinsWithSelf(unitKey)) do
        uf.db = TwinDB(unitKey)
        ns.ApplyFramePosition(uf)
        ns.BuildElements(uf)
        ns.ApplyTargetHighlight(uf)   -- 第一格示意「選中目標」的邊框
        for _, name in ipairs(ns.AURA_ELEMENTS) do
            BuildFakeAuras(uf, name, uf.db.elements and uf.db.elements[name])
        end
        ns.Refresh(uf, "unitchanged", true)   -- force：設定重建不能被同幀去重吃掉
        if uf.db.enabled and (not uf.selfSlot or uf.selfWanted) then uf:Show() else uf:Hide() end
    end
    -- 隊伍框的排法變了：隊伍的目標那一排（不錨定時跟著宿主那一格的位移）也要重新定位
    if unitKey == "party" then
        for _, uf in ipairs(TwinsWithSelf("partytarget")) do ns.ApplyFramePosition(uf) end
    end
    -- 隊伍的目標變了（啟用、錨定、大小、光環列）：隊伍框直排的自動步距跟著變（ns.AutoStackStep），整排重新定位
    if unitKey == "partytarget" then
        for _, uf in ipairs(TwinsWithSelf("party")) do ns.ApplyFramePosition(uf) end
    end
    ReanchorTwins()     -- 這個單位的孿生可能剛補建：貼著它的那一排重貼
    -- 重建會沿用舊 alpha，重新套一次高亮才不會全部變回不透明
    if Preview.selectedKey then Preview.Highlight(Preview.selectedKey) end
    Preview.ApplyInteractive()   -- 這次重建可能長出新的光環圖示，補開滑鼠
end

-- 隊伍裡的自己那格：照「包含自己」補建／顯示／藏，並重算隊伍兩排每一格排第幾（不重新定位，呼叫端接著會做）。
-- 自己那格只在那個單位的孿生已經建了才建（停用的單位不建孿生，理由見 OpenTwinsFor）
function Preview.SyncPartySelf()
    local on = ns.PartySelf.On()
    for unitKey in pairs(PARTY_LAYOUT) do
        local list = twins[unitKey]
        if list then
            for i, uf in ipairs(list) do uf.stackIndex = PartyTwinStack(i, false) end
        end
        local udb = ns.GetUnitDB(unitKey)
        local want = on and list ~= nil and udb and udb.enabled and true or false
        local me = selfTwins[unitKey]
        if want and not me then
            me = SpawnTwin(unitKey, nil, true)
            selfTwins[unitKey] = me
        end
        if me then
            me.selfWanted = want
            me.stackIndex = PartyTwinStack(nil, true)
            if want and isOpen then me:Show() else me:Hide() end
        end
    end
end

-- 選中單位高亮：用「其他單位變淡」表示，不畫外框。
-- （原本畫職業色外框，但框架邊緣多半被血條蓋住、只在頭像凸出的那段露出來，
--   看起來像莫名其妙的彩色角落——首領框最明顯）
function Preview.Highlight(unitKey)
    Preview.selectedKey = unitKey
    EachTwin(function(uf, key)
        uf:SetBackdrop(nil)
        uf:SetAlpha(key == unitKey and 1 or 0.35)
    end)
end

------------------------------------------------------------
-- 試穿的進出口（資料與理由見檔頭「試穿」那節）
--
-- 停用中的單位沒有孿生（見 OpenTwinsFor）：override 照樣記著、設定頁照樣標「試穿中」，
-- 只是畫面上沒有東西可換；面板開著時把它啟用的話，Rebuild 補建孿生時就會穿上。
-- 每次變動都 Fire("PreviewOverrideChanged", unitKey)：設定頁的樣式卡靠它更新「試穿中」，
-- 包括不是設定頁自己清掉的那幾種（進編輯模式、換設定檔、關面板）。
------------------------------------------------------------
function Preview.SetOverride(unitKey, tbl, tag)
    if type(tbl) ~= "table" then return end
    overrides[unitKey] = tbl
    overrideTags[unitKey] = tag
    -- 面板沒開（戰鬥中開窗）時 Rebuild 是空轉：先把現有孿生指過去，下次開窗 OpenTwinsFor 也會照指
    for _, uf in ipairs(TwinsWithSelf(unitKey)) do uf.db = tbl end
    Preview.Rebuild(unitKey)
    ns.Fire("PreviewOverrideChanged", unitKey)
end

-- skipRebuild：呼叫端接著就會 ApplySettings（Fire SettingsApplied → Rebuild），不必先重建一次
function Preview.ClearOverride(unitKey, skipRebuild)
    if not overrides[unitKey] then return end
    overrides[unitKey] = nil
    overrideTags[unitKey] = nil
    for _, uf in ipairs(TwinsWithSelf(unitKey)) do uf.db = ns.GetUnitDB(unitKey) end
    if not skipRebuild then
        -- 戰鬥中（ESC 關面板）不能動孿生：底下帶著保護子物件，Show／Hide 會被封鎖（見 EditMode.lua）。
        -- 預覽沒開時 Rebuild 本來就空轉。兩種都記著，下次開窗 OpenTwinsFor 補重建，
        -- 不然孿生會穿著試穿的樣子出現
        if InCombatLockdown() or not isOpen then
            staleTwins[unitKey] = true
        else
            Preview.Rebuild(unitKey)
        end
    end
    ns.Fire("PreviewOverrideChanged", unitKey)
end

function Preview.ClearOverrides()
    local keys = {}
    for key in pairs(overrides) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do Preview.ClearOverride(key) end
end

-- 這個單位正在試穿哪個樣式（沒有＝nil）
function Preview.OverrideTag(unitKey)
    return overrides[unitKey] and overrideTags[unitKey] or nil
end

-- 換設定檔：臨時表是照舊那份的保留欄位組出來的。ProfileChanged 在 RebindProfile 逐單位
-- ApplySettings **之前**派送，清掉之後那一輪重建就直接讀新的設定檔
ns.RegisterCallback("ProfileChanged", "previewOverrides", function()
    Preview.ClearOverrides()
end)

------------------------------------------------------------
-- 假動畫（明文數字循環：掉血→補血→死亡→復活）
------------------------------------------------------------
local STATES = { -20, -30, -40, 50, -60, 0, 100, 0 }
local stateIndex = 1
local CAST_TOTAL = 3

-- 假施法：只在「單位分頁選到施法條」時才演示——施法條會蓋住頭像，
-- 調頭像／文字時它一直閃反而礙事
local function AttachFakeCast(uf)
    local cb = uf.elements.castbar
    if not cb then return end
    local edb = uf.db.elements and uf.db.elements.castbar
    if Preview.selectedElement ~= "castbar" or not (edb and edb.enabled) then
        cb:SetScript("OnUpdate", nil)
        cb:Hide()
        return
    end
    -- 每次都重掛：元件停用時 HideBar 會把 OnUpdate 拆掉，再啟用要接回來。
    -- ⚠ 但閉包只建一次留在 cb 上 —— 這支是 0.8 秒的 ticker 呼叫的，最多九個分身，
    -- 每次現配等於每秒十來顆閉包，而面板開著就一直跑。
    cb.previewElapsed = cb.previewElapsed or 0
    cb.bar:SetMinMaxValues(0, CAST_TOTAL)      -- 常數，不必每幀重設
    if not cb.previewFn then
        cb.previewFn = function(self, dt)
            local edb2 = uf.db.elements and uf.db.elements.castbar
            if not (edb2 and edb2.enabled) then self:Hide(); return end
            self.previewElapsed = (self.previewElapsed + dt) % CAST_TOTAL
            self.bar:SetValue(self.previewElapsed)
            -- 示範不可打斷盾牌：每輪施法的後半段顯示，方便調位置
            if self.shield then
                self.shield:SetShown(self.showShield and self.previewElapsed > CAST_TOTAL / 2)
            end
            -- 時間文字照使用者選的格式（跟真實條同一個 formatter）。
            -- 變了才寫：全幀率下這串字大多跟上一幀相同，而 SetText 每次都逼
            -- FontString 在 C 端重排（144fps × 九個分身）。
            local t = ns.CastbarFormatTime(edb2.timeFormat, self.previewElapsed, CAST_TOTAL)
            if t ~= self.__lastPreviewTime then
                self.__lastPreviewTime = t
                self.timeText:SetText(t)
            end
        end
    end
    cb:SetScript("OnUpdate", cb.previewFn)
end

local function Tick()
    stateIndex = stateIndex % #STATES + 1

    -- 正在調光環 ⇒ 讓數量循環，把生長方向演出來
    local auraSel = ns.AURA_ELEMENT_SET[Preview.selectedElement or ""] and Preview.selectedElement or nil
    if auraSel then auraDemoStep = auraDemoStep + 1 end

    EachTwin(function(uf, unitKey)
        -- 玩家換專精／變形（德魯伊熊→怒氣）資源型態就變，範例要跟著換：
        -- 一支 UnitPowerType 很便宜，直接在 ticker 裡對，不另外接事件
        if unitKey == "player" then
            local was = uf.cache.powertype
            if ApplyPowerFields(uf.cache, unitKey) ~= was then
                ns.Refresh(uf, "powertype")
                ns.Refresh(uf, "power")
            end
        end
        -- 固定狀態的格子（隊伍框的四格，見 PARTY_SLOTS）不跑掉血補血循環
        if not uf.cache.previewFixed then
            local hp = uf.cache.previewHP + STATES[stateIndex]
            if hp > 100 then hp = 100 elseif hp < 0 then hp = 0 end
            uf.cache.previewHP = hp
            uf.cache.frachp = hp / 100
            uf.cache.perchp = hp
            uf.cache.previewValues.curhp = math.floor(FAKE_MAX_HP * hp / 100)
            uf.cache.previewValues.perchp = hp
            uf.cache.dead = (hp == 0)

            ns.Refresh(uf, "health")
            ns.Refresh(uf, "death")
        end

        if auraSel then
            local aedb = uf.db.elements and uf.db.elements[auraSel]
            if aedb then BuildFakeAuras(uf, auraSel, aedb, DemoCount(aedb, auraSel)) end
        end

        -- 假施法（有 castbar 的單位）：靜態部分在這裡，填充由 OnUpdate 連續驅動
        local cb = uf.elements.castbar
        local edb = uf.db.elements and uf.db.elements.castbar
        if cb and edb and edb.enabled and Preview.selectedElement == "castbar" then
            cb.spellText:SetText(L["Demo Spell"])
            -- 施法目標（C4）：預覽用假名字，不然開了設定看不到位置對不對
            if cb.targetText then
                cb.targetText:SetText(cb.showCastTarget and L["Demo Target"] or "")
            end
            cb.icon:SetTexture(136048)
            local c = ns.db.global.colors.cast
            cb.bar:SetStatusBarColor(c.r, c.g, c.b, cb.barAlpha or 1)
            AttachFakeCast(uf)
            cb:Show()
        elseif cb then
            cb:SetScript("OnUpdate", nil)
            cb:Hide()
        end
    end)
end

-- 單位分頁切換元件時呼叫：只有選到施法條才演示假施法
function Preview.SetElement(elementKey)
    local wasAura = ns.AURA_ELEMENT_SET[Preview.selectedElement or ""] or false
    Preview.selectedElement = elementKey
    if not isOpen then return end
    -- 從光環切走：數量演示停在半途會讓人以為那就是設定值，恢復成固定數量
    if wasAura and not ns.AURA_ELEMENT_SET[elementKey or ""] then
        auraDemoStep = 0
        EachTwin(function(uf)
            local els = uf.db.elements
            if els then
                for _, name in ipairs(ns.AURA_ELEMENTS) do BuildFakeAuras(uf, name, els[name]) end
            end
        end)
    end
    EachTwin(function(uf)
        local cb = uf.elements and uf.elements.castbar
        if not cb then return end
        local edb = uf.db.elements and uf.db.elements.castbar
        if elementKey == "castbar" and edb and edb.enabled then
            cb.spellText:SetText(L["Demo Spell"])
            -- 施法目標（C4）：預覽用假名字，不然開了設定看不到位置對不對
            if cb.targetText then
                cb.targetText:SetText(cb.showCastTarget and L["Demo Target"] or "")
            end
            cb.icon:SetTexture(136048)
            local c = ns.db.global.colors.cast
            cb.bar:SetStatusBarColor(c.r, c.g, c.b, cb.barAlpha or 1)
            AttachFakeCast(uf)
            cb:Show()
        else
            cb:SetScript("OnUpdate", nil)
            cb:Hide()
        end
    end)
end

------------------------------------------------------------
-- 開關（引用計數：設定面板與編輯模式都會用，最後一個關閉才還原真實框）
------------------------------------------------------------
local users = {}

-- 脫戰還原真實框用的單一 watcher（見 Preview.Close 裡為什麼不現配）
local restorer = CreateFrame("Frame")
restorer:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    Preview.RestoreReal()
end)

-- 戰鬥中開面板時補開一次用的 watcher。跟 restorer 一樣是模組層級的單一顆
-- （frame 無法銷毀，不要在函式裡現配）。
local opener = CreateFrame("Frame")

-- 一個 unitKey 的孿生：建立 ＋ 顯示。
-- ⚠ 逐一隔離的對象就是它 —— Open 是面板 OnShow 呼叫的，任何一個 unitKey 拋錯
-- （例如匯入字串帶進來的假單位）都會讓真實框已經藏起來、孿生只建到一半，
-- 而且每次開面板重演一次。
-- ⚠ 停用的單位**不建**孿生：frame 刪不掉，建了就永久多幾顆藏著的框，Tick 還照樣每 0.8 秒
--   重畫它們。隊伍框預設關、一建就是四格，最明顯。面板開著時才勾起來的由 Preview.Rebuild 補建
--   （SettingsApplied 會帶它過去），看起來跟以前「建好藏著、勾了才顯示」一樣。
function OpenTwinsFor(unitKey)
    -- 已經有孿生的話要重指 uf.db：換設定檔若在戰鬥中被排隊，脫戰時面板可能已經關了
    -- ⇒ RebindProfile 觸發的 SettingsApplied 被 Preview 的 `if not isOpen` 吃掉，
    -- 下次開窗孿生就還顯示上一份設定檔。
    if twins[unitKey] then
        for _, uf in ipairs(TwinsWithSelf(unitKey)) do
            uf.db = TwinDB(unitKey)
        end
    end
    if not twins[unitKey] then
        local udb = ns.GetUnitDB(unitKey)
        if not (udb and udb.enabled) then return end
        if ns.MULTI_UNIT_KEYS[unitKey] then
            local list = {}
            for i = 1, TWIN_COUNT[unitKey] or 3 do list[i] = SpawnTwin(unitKey, i) end
            twins[unitKey] = list
        else
            twins[unitKey] = { SpawnTwin(unitKey) }
        end
    end
    for _, uf in ipairs(twins[unitKey]) do
        if uf.db.enabled then uf:Show() end
    end
    -- 隊伍：自己那格（勾了「包含自己」才有）與每一格排第幾
    if PARTY_LAYOUT[unitKey] then Preview.SyncPartySelf() end
    -- 上次脫下試穿時沒重建成（見 ClearOverride）：孿生的元件還是試穿的尺寸，照存檔重建一次
    if staleTwins[unitKey] then
        staleTwins[unitKey] = nil
        Preview.Rebuild(unitKey)
    end
end

local function DoOpen()
    isOpen = true
    suppressedReal = true

    -- 藏真實框（出戰鬥才走得到這裡）
    for unit, uf in pairs(ns.frames) do
        UnregisterUnitWatch(uf)
        uf:Hide()
    end

    -- 孿生：每個 unitKey 一個；首領顯示 3 個示意、隊伍 4 個（見 TWIN_COUNT）
    for unitKey in pairs(ns.db.units) do
        if unitKey ~= "totem" then
            xpcall(OpenTwinsFor, ns.ReportError, unitKey)
        end
    end

    ReanchorTwins()     -- 全部建完才貼得到宿主（建的順序不保證）

    if not ticker then
        ticker = C_Timer.NewTicker(0.8, Tick)
    end
    Tick()
end

-- 脫戰補開：戰鬥中開面板時一顆孿生都沒建，而 Rebuild 遇到 twins[k] == nil 一律
-- no-op ⇒ 打完架、遮罩解開了，選誰都還是沒有預覽，要關窗再開一次才正常。
opener:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if not next(users) then return end        -- 面板已經關了
    if not isOpen then return end             -- 已經被正常開過
    DoOpen()
    Preview.ApplyInteractive()
end)

function Preview.Open(user)
    -- 進編輯模式：試穿是設定頁的事，編輯模式的拖曳 getter 讀的是 uf.db.frame（EditMode.lua），
    -- 穿著臨時表進去的話拖完的位置寫進臨時表、放開就丟了 ⇒ 先脫掉
    if user == "editmode" then Preview.ClearOverrides() end
    users[user or "options"] = true
    interactive = users.options and true or false
    if isOpen then
        Preview.ApplyInteractive()
        return
    end
    if InCombatLockdown() then
        print("|cff4DD2FF" .. L["[MiliUI UF]"] .. "|r " ..
              L["Can't open the preview during combat; the real frames stay visible."])
        isOpen = true      -- 面板照開，只是不動真實框
        opener:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    DoOpen()
    Preview.ApplyInteractive()
end

function Preview.Close(user)
    -- 關設定面板＝放掉試穿（編輯模式可能還開著，同一批孿生要回到存檔的樣子）
    if (user or "options") == "options" then Preview.ClearOverrides() end
    users[user or "options"] = nil
    interactive = users.options and true or false
    if next(users) then
        Preview.ApplyInteractive()     -- 例如關掉設定面板但編輯模式還開著
        return
    end
    if not isOpen then return end
    isOpen = false
    opener:UnregisterAllEvents()       -- 戰鬥中開、還沒脫戰就關窗：取消補開
    Preview.selectedKey = nil
    EachTwin(function(uf) uf:SetAlpha(1) end)   -- 還原變淡的孿生，下次開窗才不會留著
    if ticker then ticker:Cancel(); ticker = nil end
    EachTwin(function(uf) uf:Hide() end)

    if suppressedReal then
        suppressedReal = false
        if InCombatLockdown() then
            -- 戰鬥中不能動 protected frame：出戰鬥再還原。
            -- ⚠ 用模組層級的單一 watcher，不要在這裡 CreateFrame ——
            -- WoW 的 frame 無法銷毀，每次「戰鬥中關掉設定面板」就會永久多一顆。
            restorer:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            Preview.RestoreReal()
        end
    end
end

function Preview.RestoreReal()
    for unit, uf in pairs(ns.frames) do
        -- 框鍵（ns.frames 的鍵）：隊伍裡的自己那格另外看「包含自己」，見 ns.FrameWanted
        if ns.FrameWanted(unit) then
            -- ⚠ 預覽期間真實框是 Hide 的，而對**隱藏中的** PlayerModel 呼叫 SetUnit
            -- 會落空（模型沒真的載上去），但回傳仍可能是成功 ⇒ modelKey 被 latch 住。
            -- 放回來之後就「key 相符 → 早退 → 永遠不再 SetUnit」＝ 3D 頭像永久空白，
            -- 要換一次目標或等 PORTRAITS_UPDATED 才會好。
            -- 這裡清掉 key，強迫下面那次 unitchanged 重載一次模型。
            -- （在這裡清而不是在 Portrait 加可見性守衛：那個元件的載入時序很敏感，
            --   守衛一旦誤判就是頭像永遠不畫，比現在的症狀更糟。）
            local p = uf.elements and uf.elements.portrait
            if p then p.modelKey = nil end
            -- 真正的玩家框 Show、其餘（含隊伍裡的自己那格）交給 unit watch
            ns.ShowRealFrame(uf)
            if uf:IsVisible() then
                ns.Refresh(uf, "unitchanged")
            end
        end
    end
    -- 顯示閘與淡出：預覽期間狀態可能已經變了（開著設定面板打完一場架），
    -- 而閘框跟 unit watch 是兩件獨立的事 —— 放回真實框之後要重算一次
    ns.Visibility.Refresh()
end

function Preview.IsOpen()
    return isOpen
end

-- 設定套用 → 同步孿生
ns.RegisterCallback("SettingsApplied", "preview", function(unitKey)
    Preview.Rebuild(unitKey)
end)
