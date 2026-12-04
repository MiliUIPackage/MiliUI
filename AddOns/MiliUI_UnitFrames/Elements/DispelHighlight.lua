------------------------------------------------------------
-- 驅散類型高亮
--
-- 友方單位身上有魔法／詛咒／疾病／中毒／流血減益時，框體外面亮一圈該類型顏色的光暈；
-- 敵方單位改看激怒。光暈貼同一個視覺框體（血條＋能量條），整圈畫在框體**外面**、
-- 內緣最濃往外淡掉（Media.BuildOuterGlow）。開關在每單位的 frame.dispelHighlight，
-- 顏色與光暈寬度在全域。
--
-- 層級壓到最底（ns.DISPEL_HIGHLIGHT_LEVEL ＝ 2，只在底板之上）：光暈在框體外、跟條不重疊，
-- 框外的光環列、施法條、觀察鈕、名字一律疊在它前面，它不會蓋到任何東西。
-- 2026-12-01 以前是畫在框體內的 2px 邊框、層級 20：施法條蓋在框上的單位唱法時會把邊框
-- 吃掉，施法條只好留在邊框底下、改用透明度藏字（玩家看到的是字直接消失）。
--
-- ⚠⚠ 12.1 插件讀不到「身上有沒有這種減益」，所以這裡**一次都不問**：
--   每一種類型一個 AddAuraSlot（candidateFilters.includeDispelTypes 只放那一種），
--   邊框直接畫在那個 slot 的按鈕上。有沒有光環由引擎決定按鈕顯不顯示，
--   邊框跟著按鈕出現／消失 —— 而那個 slot 只可能裝那一種類型，所以顏色在建立時
--   就知道，不必讀 dispelName、也不必把色表交給引擎（AddDispelTypeTexture）。
--   includeDispelTypes 不在引擎的身分閘裡（那道閘只管 spellID 過濾），首領戰照樣有效。
--
-- 限制（都是上面那個做法的必然結果，不是沒做完）：
--   * 同時中好幾種時，五個 slot 的按鈕疊在同一個層級，誰畫在上面不保證。
--   * 按鈕子樹裡的 OnUpdate 不跑（onUpdateMode 被關掉並往下傳）。動畫群組只能在 initializeFrame 裡建，
--     戰鬥中連 IsPlaying 都讀不到（forbidden）——戰鬥中停不了，換速度也只能整顆容器重建。
--     「會呼吸的光暈」因此掛在子樹**外面**：holder 外再包一層我們自己的 frame（st.wraps[側]，每側一層），
--     動畫群組跑在那一層的 alpha 上，子樹照常吃父層 alpha。2026-12-01 探針實測（_MiliGlowProbe 的 C）：
--     戰鬥中照樣在跑、沒有封鎖；設定一改就能 Play／Stop，不必換容器。
--   * 顏色與寬度在初始化時烘進按鈕，之後整棵子樹碰不得 ⇒ 改了只能換一顆新容器，
--     而舊容器刪不掉（frame 無法銷毀，只能藏著）。所以設定面板開著時先不重建，
--     等真實框重新顯示才建（顏色拖曳每一格都會套一次設定）。
--
-- 敵我分流：友方看減益類型、敵方看激怒。
--   * 敵人身上的中毒／流血多半是自己上的（毒藥、流血技能），不分流的話目標框會一直亮。
--   * 友方的激怒是自己人的增益（狂怒戰士的激怒），玩家框會一直亮。
--   * 既不可攻擊也不可協助的單位（暫時打不了的首領、中立 NPC）兩邊都不亮。
-- 兩組各一顆容器、各掛一個 holder，holder 外各包一層 wrap，用 wrap 上的動畫切換（DH.Update、NewHold）。
-- ⚠ 不用 Hide：holder 底下有受保護的 intrinsic 容器，戰鬥中藏它會跳封鎖視窗；
--   alpha 不是受保護的操作。判斷依據是 cache.attackable（UnitCanAttack 是明文）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local Media = ns.Media

local DH = {}
ns.DispelHighlight = DH

-- key 就是引擎的 dispelName（見 Core/DB.lua 的 dispelColors），直接拿去當 includeDispelTypes
local DEBUFF_TYPES = { "Magic", "Curse", "Disease", "Poison", "Bleed" }
local ENRAGE_TYPES = { "Enrage" }
-- 設定頁色塊與測試輪播的順序
DH.TYPE_ORDER = { "Magic", "Curse", "Disease", "Poison", "Bleed", "Enrage" }
-- ⚠ L 的 key 要寫成字面字串（語系稽核與九個語系檔都靠它對照），不要 L[key]
local TYPE_LABELS = {
    Magic   = L["Magic"],
    Curse   = L["Curse"],
    Disease = L["Disease"],
    Poison  = L["Poison"],
    Bleed   = L["Bleed"],
    Enrage  = L["Enrage"],
}

-- DB 缺鍵時的備援，跟 Core/DB.lua 的預設值同值
local FALLBACK = {
    Magic   = { r = 0.2, g = 0.6, b = 1,   a = 1 },
    Curse   = { r = 0.6, g = 0,   b = 1,   a = 1 },
    Disease = { r = 0.6, g = 0.4, b = 0,   a = 1 },
    Poison  = { r = 0,   g = 0.6, b = 0,   a = 1 },
    Bleed   = { r = 1,   g = 0.2, b = 0.6, a = 1 },
    Enrage  = { r = 0.8, g = 0,   b = 0,   a = 1 },
}

-- 每種類型一張 candidateFilters，建一次共用（引擎收下時會自己複製一份）
local CANDIDATES = {}
for key in pairs(FALLBACK) do
    CANDIDATES[key] = { includeDispelTypes = { [key] = true } }
end

local LEVEL = ns.DISPEL_HIGHLIGHT_LEVEL or 2

-- 呼吸：亮 → 暗 PULSE_PERIOD 秒、BOUNCE 來回（一個週期 2 倍，1.2 秒）。最暗不到 0，警示不會整個消失。
-- 使用者看過探針的 0.9（週期 1.8 秒）之後要「稍快」：它是負面狀態的警示，不是裝飾
local PULSE_PERIOD = 0.6
local PULSE_LOW = 0.3

-- 動畫群組掛在我們自己的 frame 上（不是 AuraButton 子樹裡）：Play／Stop／IsPlaying 戰鬥中都能用
local function NewPulse(frame)
    local ag = frame:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(PULSE_LOW)
    a:SetDuration(PULSE_PERIOD)
    a:SetSmoothing("IN_OUT")
    ag:SetLooping("BOUNCE")
    return ag
end

-- 停下來時動畫的 alpha 自動還原成 1（沒有 SetToFinalAlpha）
local function SetPulse(ag, on)
    if not ag then return end
    if on then
        if not ag:IsPlaying() then ag:Play() end
    elseif ag:IsPlaying() then
        ag:Stop()
    end
end

local function PulseOn()
    return ns.db.global.dispelGlowPulse ~= false
end

-- 「藏」用的動畫：alpha 0 → 0 一直重播，把這一側壓在全透明。
--
-- 為什麼不直接 SetAlpha(0)：2026-12-05 實機（副本、戰鬥中）`/muf debug` 讀到目標框分流＝只看激怒，
-- 減益那一側的 holder GetAlpha 卻還是 1、藍色光暈照亮——holder 上的 SetAlpha(0) 沒有留下來
-- （holder 底下是受保護的 intrinsic 容器；是引擎把它寫回去還是根本沒收，沒查到，Lua 這邊沒有別人動它）。
-- 而呼吸（外層框的 Alpha 動畫）在同一個畫面上是有效的 ⇒ 顯示與否也改由**外層框的動畫**決定，
-- 不再依賴 holder 自己的 alpha。SetAlpha 照樣下（兩邊講的是同一個值），哪一條生效都對。
local function NewHold(frame)
    local ag = frame:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(0)
    a:SetDuration(1)
    ag:SetLooping("REPEAT")
    return ag
end

-- 一側（減益／激怒）亮不亮。wrap ＝ 那一側 holder 外面那層我們自己的 frame
local function SetSideShown(wrap, shown)
    if shown then
        SetPulse(wrap.hold, false)
        wrap:SetAlpha(1)
        SetPulse(wrap.breath, PulseOn())
    else
        SetPulse(wrap.breath, false)
        wrap:SetAlpha(0)
        SetPulse(wrap.hold, true)
    end
end

local function ColorOf(key)
    local t = ns.db.global.dispelColors
    local c = (type(t) == "table" and type(t[key]) == "table") and t[key] or FALLBACK[key]
    return c.r or 1, c.g or 1, c.b or 1, c.a or 1
end
DH.ColorOf = ColorOf

-- 光暈寬度（版面單位）。它是尺寸不是髮絲線 ⇒ 走 P.Scale（跟著 UI 縮放），不走 P.Pixel
local function GlowWidth()
    return ns.P.Scale(tonumber(ns.db.global.dispelGlowSize) or 6)
end

-- 烘進按鈕的東西：顏色與光暈寬度。寬度用換算後的值，UI 縮放變了也算數。
local function Signature(width)
    local parts = { tostring(width) }
    for _, key in ipairs(DH.TYPE_ORDER) do
        parts[#parts + 1] = ("%.3f,%.3f,%.3f,%.3f"):format(ColorOf(key))
    end
    return table.concat(parts, "|")
end

-- ⚠ 「某某的目標」一律不畫（使用者定案，2026-11-28）：這種 token 沒有自己的光環事件，換人之後
--   要靠 Hide/Show 光環容器才會重掃，而戰鬥中不能對容器 Hide/Show（Elements/Auras.lua 的 Bounce
--   只能記帳到脫戰）⇒ 戰鬥中一換目標，邊框就停在上一個目標的結果，顏色亂上（實際回報）。
--   不可靠的資訊不如不給：選項拿掉（Options/Tab_Unit.lua）、存檔 v24 一律寫成關、這裡再擋一道
--   （匯入的舊字串、手改的存檔都過不了）。
local function IsOn(uf)
    if ns.INDIRECT_UNIT_KEYS[uf.unitKey] then return false end
    return uf.db and uf.db.frame and uf.db.frame.dispelHighlight ~= false
end

------------------------------------------------------------
-- holder 貼視覺框體（跟滑鼠高亮同一個矩形）；光暈畫在它外面一圈
------------------------------------------------------------
local function PlaceOnBody(f, uf)
    local l, t, r, b = ns.BodyBounds(uf)
    local S = ns.P.Scale
    uf.bodyKey = nil        -- 見 Core/UnitFrame.lua 的 ns.RefreshBodyBounds
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", uf, "TOPLEFT", S(l), S(t))
    f:SetPoint("BOTTOMRIGHT", uf, "TOPLEFT", S(r), S(b))
end

------------------------------------------------------------
-- slot 按鈕的外觀 —— 只能在 initializeFrame 內呼叫（之後整棵子樹 forbidden）
--
-- 八張貼圖拼框外光暈（Media.BuildOuterGlow），不用 BackdropTemplate：它靠 OnSizeChanged
-- 排九宮格，而按鈕子樹裡的腳本不跑。
-- 這裡跑在暴雪的 frame 建立堆疊裡（執行一定是被污染的），所以一次 CreateColor 都
-- 不做，顏色是呼叫端先算好的四個數字。
------------------------------------------------------------
local function InitSlotButton(button, container, width, r, g, b, a)
    -- 按鈕整片蓋在單位框上：吃到滑鼠的話中減益期間點不到框（補師點框施法直接失效）、
    -- 滑鼠高亮與提示也出不來。三道都下，任一支哪天被鎖住還有另外兩道
    pcall(button.EnableMouse, button, false)
    pcall(button.SetMouseClickEnabled, button, false)
    pcall(button.SetMouseMotionEnabled, button, false)
    -- 位置與層級各自隔離：哪天其中一個被鎖起來，代價是「位置／層級不對」，
    -- 不是整圈光暈沒畫（按鈕預設就是容器 +1 ＝ LEVEL，層級失敗照樣對）
    pcall(function()
        button:ClearAllPoints()
        button:SetAllPoints(container)
    end)
    pcall(button.SetFrameLevel, button, LEVEL)

    -- 按鈕本身（框體範圍）什麼都不畫，光暈全在它外面
    Media.BuildOuterGlow(button, width, r, g, b, a)
end

-- 建立順序照 Elements/Auras.lua：SetUnit 在 slot 之前、SetEnabled 最後
local function BuildContainer(uf, holder, types, filter, width)
    local c = CreateFrame("AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    c:SetFrameLevel(holder:GetFrameLevel())
    c:SetAllPoints(holder)
    c:SetUnit(uf.unit)
    for _, key in ipairs(types) do
        local r, g, b, a = ColorOf(key)
        -- AddAuraSlot 當場就建按鈕、同步跑 initializeFrame
        c:AddAuraSlot(key, filter, {
            candidateFilters = CANDIDATES[key],
            initializeFrame = function(button)
                -- ⚠ 一定要隔離：錯誤逃出去會打斷暴雪那一整批 frame 建立
                xpcall(InitSlotButton, ns.ReportError, button, c, width, r, g, b, a)
            end,
        })
    end
    if c.SetEnabled then pcall(c.SetEnabled, c, true) end
    return c
end

------------------------------------------------------------
-- holder 與容器生命週期
------------------------------------------------------------
local KINDS = { "debuff", "enrage" }
local pendingBuild = {}

-- holder 重新顯示（框出現、重新啟用）時補踢容器：容器建立時框若還沒顯示，
-- SetEnabled 註冊不到光環事件，之後就永遠空白。
-- ⚠ 這是 RegisterUnitWatch 從安全端觸發的 OnShow，只記帳、工作延到下一幀，
--   而且一定走 Bounce（有戰鬥閘），不能直接 Hide/Show 容器。
local function OnHolderShow(uf, kind)
    local st = uf.dispelHL
    local e = st and st.entries[kind]
    if not e then return end
    if IsOn(uf) then
        ns.AuraKit.Bounce(e.container, e.tag)
    else
        ns.AuraKit.Quiet(e.container)
    end
end

local function EnsureState(uf)
    local st = uf.dispelHL
    if st then return st end
    st = { entries = {}, builds = 0 }
    -- 每一側各一層 wrap（我們自己的普通 frame，不在 AuraButton 子樹裡）：呼吸與「藏」的動畫都掛在它上面，
    -- holder 是它的子框。以前是兩個 holder 共用一層呼吸、各自用 SetAlpha 分流——分流那半實機無效（見 NewHold）
    st.wraps = {}
    for _, kind in ipairs(KINDS) do
        local wrap = CreateFrame("Frame", nil, uf)
        wrap:SetAllPoints(uf)
        wrap:SetFrameLevel(LEVEL - 1)
        wrap:EnableMouse(false)
        wrap.breath = NewPulse(wrap)
        wrap.hold = NewHold(wrap)
        st.wraps[kind] = wrap
        local h = CreateFrame("Frame", nil, wrap)
        -- holder 與容器本身什麼都不畫；畫東西的按鈕在 LEVEL（框外光暈，壓在最底）
        h:SetFrameLevel(LEVEL - 1)
        h:EnableMouse(false)
        h:HookScript("OnShow", function() ns.Defer(OnHolderShow, uf, kind) end)
        st[kind] = h
    end
    uf.dispelHL = st
    return st
end

local function TryBuild(uf)
    local st = uf.dispelHL
    if not (st and st.dirty) or not IsOn(uf) then return end
    -- 戰鬥中建 AuraContainer 會不可攔截地報錯，脫戰再建
    if InCombatLockdown() then
        pendingBuild[uf] = true
        return
    end
    -- 設定面板／編輯模式開著時真實框是藏的，而顏色拖曳每一格都套一次設定 ⇒ 每格
    -- 換一顆刪不掉的容器。等預覽關掉、真實框重畫時（Update 會叫到這裡）再建。
    if ns.Preview and ns.Preview.IsOpen and ns.Preview.IsOpen() then return end

    -- 舊的藏起來就好（刪不掉）
    for kind, e in pairs(st.entries) do
        ns.AuraKit.Quiet(e.container)
        st.entries[kind] = nil
    end
    -- 不管成敗都算建過：失敗的話重試也只是再多留幾顆壞掉的容器，錯誤給 /muf debug 看
    st.dirty = false
    st.builtSig = st.wantSig
    st.builds = st.builds + 1

    local width = GlowWidth()
    local ok, err = pcall(function()
        st.entries.debuff = { container = BuildContainer(uf, st.debuff, DEBUFF_TYPES, "HARMFUL", width),
                              tag = uf.unit .. "/dispel" }
        st.entries.enrage = { container = BuildContainer(uf, st.enrage, ENRAGE_TYPES, "HELPFUL", width),
                              tag = uf.unit .. "/enrage" }
    end)
    if not ok then
        DH.lastError = tostring(err)
        return
    end
    for _, e in pairs(st.entries) do e.container:Show() end
end

------------------------------------------------------------
-- 入口（Core/UnitFrame.lua 呼叫）
------------------------------------------------------------

-- 套設定：spawn 與 ApplySettings（後者保證不在戰鬥中）
function DH.Apply(uf)
    if uf.isPreview then return end
    local kit = ns.AuraKit
    if not IsOn(uf) or not (kit and kit.Detect().auraContainer) then
        local st = uf.dispelHL
        if st then
            for _, e in pairs(st.entries) do kit.Quiet(e.container) end
            st.debuff:Hide()
            st.enrage:Hide()
            for _, wrap in pairs(st.wraps) do
                SetPulse(wrap.breath, false)
                SetPulse(wrap.hold, false)
            end
        end
        return
    end

    local st = EnsureState(uf)
    -- 位置每次都重下：holder 是自己的普通 frame，改了血條／能量條的位置尺寸就要跟
    PlaceOnBody(st.debuff, uf)
    PlaceOnBody(st.enrage, uf)
    st.wantSig = Signature(GlowWidth())
    if st.builtSig ~= st.wantSig then st.dirty = true end
    TryBuild(uf)
    st.debuff:Show()
    st.enrage:Show()
    st.side = nil           -- 呼吸開關可能剛改過：強制照現況重下一次
    DH.Update(uf)
end

-- 敵我切換（unitchanged／reaction 桶），順便補建延後的容器
function DH.Update(uf)
    local st = uf.dispelHL
    if not st or not IsOn(uf) then return end
    if st.dirty then TryBuild(uf) end
    -- 三種情況，不是兩種：可攻擊 ⇒ 看激怒；**可協助**而且不可攻擊 ⇒ 看減益類型；兩個都不是 ⇒ 都不亮。
    -- 2026-12-04 以前只看「可不可攻擊」，不可攻擊就當友方 ⇒ 首領暫時打不了的那幾秒（轉階段、無敵、
    -- 開戰前）目標框亮起玩家上在它身上的魔法減益的藍色光暈（團本實機回報）。
    local c = uf.cache
    local attack = c and c.attackable and true or false
    local assist = c and c.assist and not attack and true or false
    local side = attack and "enrage" or (assist and "debuff" or "none")
    if st.side ~= side then
        st.side = side
        SetSideShown(st.wraps.debuff, side == "debuff")
        SetSideShown(st.wraps.enrage, side == "enrage")
    end
end

-- 進出載具：容器綁著建立時的單位，要重綁
function DH.SetUnit(uf, unit)
    local st = uf.dispelHL
    if not st then return end
    for kind, e in pairs(st.entries) do
        pcall(e.container.SetUnit, e.container, unit)
        e.tag = unit .. (kind == "debuff" and "/dispel" or "/enrage")
        if IsOn(uf) then
            ns.AuraKit.Bounce(e.container, e.tag)
        else
            ns.AuraKit.Quiet(e.container)
        end
    end
end

-- 動態 token 換人（事件對照表在 Elements/Auras.lua）
ns.AuraKit.AddRepoker(function(uf)
    local st = uf.dispelHL
    if not st then return end
    local on = IsOn(uf)
    for _, e in pairs(st.entries) do
        if on then
            ns.AuraKit.Bounce(e.container, e.tag)
        else
            ns.AuraKit.Quiet(e.container)
        end
    end
end)

-- 視覺框體變了（魔力小條／資源條出現或消失，見 Core/UnitFrame.lua 的 ns.RefreshBodyBounds）：
-- holder 重貼。holder 底下有受保護的容器，戰鬥中受保護就記下來、脫戰再貼
-- （同 ns.RestackBelow 的寫法）。設定頁測試用的那圈是我們自己的 frame，隨時可以貼。
local pendingPlace = {}
function DH.Reposition(uf)
    local st = uf.dispelHL
    if st and IsOn(uf) then
        if InCombatLockdown() and (st.debuff:IsProtected() or st.enrage:IsProtected()) then
            pendingPlace[uf] = true
        else
            PlaceOnBody(st.debuff, uf)
            PlaceOnBody(st.enrage, uf)
        end
    end
    local f = uf.dispelTest
    if f and f:IsShown() then PlaceOnBody(f, uf) end
end

ns.Events.Register("PLAYER_REGEN_ENABLED", "dispelhl_build", function()
    for uf in pairs(pendingBuild) do
        pendingBuild[uf] = nil
        DH.Update(uf)
    end
    for uf in pairs(pendingPlace) do
        pendingPlace[uf] = nil
        DH.Reposition(uf)
    end
end)

------------------------------------------------------------
-- 設定頁「測試」：面板開著時真實框是藏的，輪播六種顏色在預覽孿生上
-- （孿生沒有光環容器；光暈走跟真實框同一支 Media.BuildOuterGlow、同一個層級與矩形，
-- 只差在它是我們自己的 frame、可以換色，另外加一行類型名稱）
------------------------------------------------------------
local TEST_STEP = 0.8
local testTicker
local testFrames = {}

-- 連按、或換一個單位再按：上一輪的計時器與光暈都要收掉，不然前一個單位的
-- 光暈會一直掛著（計時器被取消了，沒人去藏它）
local function StopTest()
    if testTicker then
        testTicker:Cancel()
        testTicker = nil
    end
    for i = #testFrames, 1, -1 do
        local f = testFrames[i]
        f:Hide()
        f.labelHost:Hide()
        testFrames[i] = nil
    end
end

function DH.Test(unitKey, seconds)
    local P = ns.Preview
    if not (P and P.IsOpen and P.IsOpen() and P.EachTwin) then return end
    StopTest()

    local frames = testFrames
    P.EachTwin(function(uf, key)
        if key ~= unitKey then return end
        local width = GlowWidth()
        local f = uf.dispelTest
        if not f then
            f = CreateFrame("Frame", nil, uf)
            f:EnableMouse(false)
            f.glow = Media.BuildOuterGlow(f, width, 1, 1, 1, 1)
            f.pulse = NewPulse(f)       -- 跟真實框同一支呼吸（真實框掛在 holder 外那層，這裡就是 f 自己）
            -- 名稱要讀得到：光暈壓在最底，字另外掛一層在覆蓋層的最上面；
            -- 掛 uf 不掛 f，字才不會跟著呼吸
            f.labelHost = CreateFrame("Frame", nil, uf)
            f.labelHost:SetAllPoints(f)
            f.label = f.labelHost:CreateFontString(nil, "OVERLAY")
            uf.dispelTest = f
        end
        f:SetFrameLevel(LEVEL)
        f.labelHost:SetFrameLevel(ns.OverlayLevel(22))
        f.label:ClearAllPoints()
        f.label:SetPoint("BOTTOM", f, "TOP", 0, width + 2)
        PlaceOnBody(f, uf)
        f.width = width
        f.label:SetFont(Media.Font(ns.db.global.font), 12, "OUTLINE")
        SetPulse(f.pulse, PulseOn())
        frames[#frames + 1] = f
    end)
    if #frames == 0 then return end

    local total = math.max(1, math.ceil((seconds or 5) / TEST_STEP))
    local step = 0
    local function Paint()
        step = step + 1
        local key = DH.TYPE_ORDER[(step - 1) % #DH.TYPE_ORDER + 1]
        local r, g, b, a = ColorOf(key)
        for _, f in ipairs(frames) do
            Media.PaintGlow(f.glow, f.width, r, g, b, a)
            f.label:SetText(TYPE_LABELS[key])
            f.label:SetTextColor(r, g, b)
            f:Show()
            f.labelHost:Show()
        end
    end
    Paint()
    testTicker = C_Timer.NewTicker(TEST_STEP, function()
        if step >= total then
            StopTest()
        else
            Paint()
        end
    end)
end
