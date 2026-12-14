------------------------------------------------------------
-- 小圖示：團隊標記 / 狀態（戰鬥/休息）/ 隊長 / PvP / 小隊編號 / 職責（隊伍框）/ 就位確認（隊伍框）/ 寵物快樂度（永恆版）
-- 團隊標記 index 可能是秘密值 → SetRaidTargetIconTexture 吃秘密值（C 端）
------------------------------------------------------------
local _, ns = ...

local ToBool = ns.ToBool
local Media = ns.Media
local format = string.format

-- PvP 圖示的陣營貼圖。只有這幾張，路徑寫死成常數不必每次串接。
-- ⚠ 中立（還沒選邊的熊貓人）UnitFactionGroup 回 "Neutral"，但暴雪沒有
-- UI-PVP-Neutral 這張圖 —— 自由混戰用的是 FFA。
local PVP_TEXTURE = {
    Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance",
    Horde    = "Interface\\TargetingFrame\\UI-PVP-Horde",
    FFA      = "Interface\\TargetingFrame\\UI-PVP-FFA",
    Neutral  = "Interface\\TargetingFrame\\UI-PVP-FFA",
}

local STATE_ICON = "Interface\\CharacterFrame\\UI-StateIcon"

------------------------------------------------------------
-- 休息 zzZ 用暴雪 PlayerFrame 的動畫（PlayerRestLoop）：
--   atlas UI-HUD-UnitFrame-Player-Rest-Flipbook，整張 360×420＝6 行 7 列、
--   每格 60×60 共 42 格，1.5 秒循環
-- 逐格動畫一律走 FlipBook 動畫型別。12.1 已經拿掉 AnimateTexCoords 全域，
-- 用它每幀報錯（見 LibCustomGlow 那次）
--
-- 戰鬥圖示兩種可選（設定 combatBlizzard）：
--   預設 UI-StateIcon 的交叉刀劍，形狀清楚，缺點是留白多 → 放大補回來
--   內建 UI-HUD-UnitFrame-Player-CombatIcon（PlayerFrame 的 AttackIcon）
--        只有 16×16，暴雪是 useAtlasSize 原尺寸貼、靠整數像素對齊才看得清楚；
--        縮到 14×14 這種非整數比例就糊成一塊藍方塊。所以這個模式一律畫原尺寸，
--        不吃小圖示的寬高設定
------------------------------------------------------------
local REST_ATLAS   = "UI-HUD-UnitFrame-Player-Rest-Flipbook"
local COMBAT_ATLAS = "UI-HUD-UnitFrame-Player-CombatIcon"
local REST_ROWS, REST_COLS, REST_FRAMES, REST_DURATION = 7, 6, 42, 1.5

-- 各張圖的留白不一樣，放大倍率分開給，目標是「看得到的圖案」一樣大：
--   zzZ 每格 60×60 但暴雪只畫 30×30，四周都是 z 飄出去的動作留白
--   UI-StateIcon 的刀劍在自己那格裡約留兩成白
local OVERSIZE = { restanim = 1.5, combat = 1.35 }

-- 預覽用的假團隊標記：每個單位給不同號碼，一眼分得出是哪一格
local PREVIEW_MARK = {
    player = 1, target = 8, targettarget = 2, targettargettarget = 4, focus = 7,
    focustarget = 3, pet = 6, pettarget = 4, boss = 8, bosstarget = 5, party = 2, partytarget = 3,
}

------------------------------------------------------------
-- 職責圖示（坦／補／輸出），只有隊伍框的預設值有這組鍵
--
-- 圖用暴雪團隊框同一組 atlas（UnitFrameUtil 的 GetMicroIconForRole 回的就是這三張）。
-- ⚠ UnitGroupRolesAssigned 在「單位身分受限」時回秘密字串（notes 的 wow-121-unit-api-secrets）。
--   隊友依定義不受限（受限＝不是你控制的、也不在你隊伍／團隊裡），正常是明文；
--   但秘密字串**不能當 table key**，所以一律先 Desecret：讀不到就當沒有職責、不畫，
--   不去猜一個（猜錯比不畫更誤導）。換職責會發 GROUP_ROSTER_UPDATE → reaction 桶，不必另掛事件。
------------------------------------------------------------
local ROLE_ATLAS = {
    TANK    = "roleicon-tiny-tank",
    HEALER  = "roleicon-tiny-healer",
    DAMAGER = "roleicon-tiny-dps",
}

------------------------------------------------------------
-- 就位確認（只有隊伍框的預設值有這組鍵；隊伍裡的自己那格也是隊伍框、畫 player）
--
-- 照暴雪團隊框（CompactUnitFrame_UpdateReadyCheck／_FinishReadyCheck）的流程：
--   READY_CHECK、READY_CHECK_CONFIRM ⇒ 每一格重讀自己單位的 GetReadyCheckStatus
--   READY_CHECK_FINISHED ⇒ 還在等的人改畫「沒準備好」，結果停 RC_STAY 秒再一起收掉；
--                          停留期間不重讀（確認結束後 API 已經沒有狀態可讀，重讀就等於提早收掉）
-- 圖用暴雪團隊框同一組 atlas（READY_CHECK_*_TEXTURE_RAID），這版遊戲沒有就退舊的 RaidFrame 貼圖。
--
-- ⚠ 三個事件都**不讀 arg1**：12.1 的 READY_CHECK／READY_CHECK_CONFIRM 會帶秘密的單位／名字
--   （notes 的 wow-121-unit-api-secrets，Cell 實測過），拿來比對就是硬錯。每一格只問自己的單位，
--   arg1 本來就沒有資訊。事件走 ns.Events.Register（全域事件延一幀才處理），不在暴雪的派送流程裡同步跑。
-- ⚠ GetReadyCheckStatus 沒有進暴雪的 API 文件（沒標秘密），仍一律先 Desecret：讀不到就當沒有狀態、不畫。
------------------------------------------------------------
local READY_ATLAS = {
    ready    = "UI-LFG-ReadyMark-Raid",
    notready = "UI-LFG-DeclineMark-Raid",
    waiting  = "UI-LFG-PendingMark-Raid",
}
local READY_TEXTURE = {
    ready    = "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting  = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
-- 確認結束後結果停多久（暴雪團隊框是 CUF_READY_CHECK_DECAY_TIME 11 秒、就位確認視窗 DEFAULT_READY_CHECK_STAY_TIME 10 秒）
local RC_STAY = 10

------------------------------------------------------------
-- 小隊編號小框（只有玩家／目標的預設值有這組鍵）
--
-- 字樣用暴雪的 GROUP 全域字串（zhTW「小隊」），跟團隊面板、原生玩家框
-- 同一個詞，十二個語系都是官方譯名，不必進我們的語系表。
-- 外觀是 HUD 皮的底色（0x1A 灰、0.8）＋全域邊框色＋白字，跟框本身的邊框一致。
------------------------------------------------------------
local GROUP_BG = { r = 0.102, g = 0.102, b = 0.102, a = 0.8 }
local GROUP_FORMAT = "%s %d"
local PREVIEW_GROUP = 3

-- 獵人寵物快樂度（永恆版）：跟暴雪寵物框同一組 atlas（PetHappinessIndicatorMixin）。
-- 只畫圖不接滑鼠：接了會搶走單位按鈕的點擊與滑鼠提示
local HAPPINESS_ATLAS = { "UI-PetMad", "UI-PetNeutral", "UI-PetHappiness" }

-- 顯示條件（設定 showWhen）→ 最高到哪個快樂度還顯示。沒列到的值（含 always）＝一律顯示
local HAPPINESS_MAX = { content = 2, unhappy = 1 }

local atlasCache = {}
local function AtlasInfo(name)
    local v = atlasCache[name]
    if v == nil then
        v = (C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)) or false
        atlasCache[name] = v
    end
    return v or nil
end

local function StopRestAnim(holder)
    if holder and holder.restAnim then holder.restAnim:Stop() end
end

-- 就位確認結束後的停留計時器：非 nil ＝ 確認已經結束、每一格停在最後的結果，等計時器一起收
local rcStayTimer

local function ReadyStatus(unit)
    local s = unit and GetReadyCheckStatus and ns.Desecret(GetReadyCheckStatus(unit), nil)
    return s and READY_ATLAS[s] and s or nil
end

-- status nil ＝ 收掉。holder.rcStatus 記著畫的是哪一種（結束時要知道誰還在等）
local function PaintReady(holder, status)
    holder.rcStatus = status
    if not status then
        holder:Hide()
        return
    end
    local atlas = READY_ATLAS[status]
    if AtlasInfo(atlas) then
        holder.tex:SetAtlas(atlas)
    else
        holder.tex:SetTexture(READY_TEXTURE[status])
        holder.tex:SetTexCoord(0, 1, 0, 1)
    end
    holder:Show()
end

local function EnsureRestAnim(holder)
    if holder.restAnim then return holder.restAnim end
    local ag = holder:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local fb = ag:CreateAnimation("FlipBook")
    fb:SetChildKey("tex")          -- 對應 holder.tex，同暴雪的 childKey="RestTexture"
    fb:SetOrder(1)
    fb:SetSmoothing("NONE")
    fb:SetDuration(REST_DURATION)
    fb:SetFlipBookRows(REST_ROWS)
    fb:SetFlipBookColumns(REST_COLS)
    fb:SetFlipBookFrames(REST_FRAMES)
    fb:SetFlipBookFrameWidth(0)    -- 0 = 由列/行數自動推算
    fb:SetFlipBookFrameHeight(0)
    holder.restAnim = ag
    return ag
end

-- 狀態圖示三種畫法，切換時錨點／貼圖／texcoord 全部要重設：
-- flipbook 停下來會把 texcoord 留在最後一格，不重設就會殘留半個 zzZ
local function SetStatusMode(holder, idb, mode)
    if holder.statusMode == mode then return end
    holder.statusMode = mode

    local info = (mode == "combatblz") and AtlasInfo(COMBAT_ATLAS)
    local k = OVERSIZE[mode]
    holder.tex:ClearAllPoints()
    if info then
        holder.tex:SetPoint("CENTER")
        holder.tex:SetSize(info.width, info.height)   -- 原尺寸，不過 P.Scale
    elseif k then
        holder.tex:SetPoint("CENTER")
        holder.tex:SetSize(ns.P.Scale((idb.w or 16) * k), ns.P.Scale((idb.h or 16) * k))
    else
        holder.tex:SetAllPoints(holder)
    end

    if mode == "restanim" then
        holder.tex:SetAtlas(REST_ATLAS)
    elseif mode == "combatblz" then
        holder.tex:SetAtlas(COMBAT_ATLAS)
    elseif mode == "combat" then
        holder.tex:SetTexture(STATE_ICON)
        holder.tex:SetTexCoord(0.5, 1, 0, 0.484)
    else                                    -- "rest"：沒有 flipbook 時的靜態 zzZ
        holder.tex:SetTexture(STATE_ICON)
        holder.tex:SetTexCoord(0, 0.5, 0, 0.421875)
    end
end

local function EnsureIcon(uf, key, layer)
    uf.iconTextures = uf.iconTextures or {}
    local holder = uf.iconTextures[key]
    if not holder then
        holder = CreateFrame("Frame", nil, uf.elements.icons)
        holder.tex = holder:CreateTexture(nil, layer or "OVERLAY")
        holder.tex:SetAllPoints(holder)
        uf.iconTextures[key] = holder
    end
    return holder
end

local function PlaceIcon(uf, holder, idb)
    holder:SetSize(ns.P.Scale(idb.w or 16), ns.P.Scale(idb.h or 16))
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", uf, "TOPLEFT", ns.P.Scale(idb.x or 0), ns.P.Scale(idb.y or 0))
    -- 覆蓋層：墊到邊框之上（見 Core/UnitFrame.lua 的 ns.OverlayLevel）
    holder:SetFrameLevel(ns.OverlayLevel(idb.level or 10))
end

-- 每種小圖示：啟用 → 建立/定位；停用 → 既有 holder 一定要藏（不然取消勾選不會消失）
local function SetupIcon(uf, key, idb, texture, extraGate)
    local on = idb and idb.enabled and (extraGate ~= false)
    if on then
        local h = EnsureIcon(uf, key)
        PlaceIcon(uf, h, idb)
        if texture then h.tex:SetTexture(texture) end
        StopRestAnim(h)
        h.statusMode = nil   -- 尺寸／設定可能剛改過，強迫 Update 重套一次畫法
        h:Hide()      -- 先藏，Update 依狀態決定顯示
        h.disabled = nil
    elseif uf.iconTextures and uf.iconTextures[key] then
        StopRestAnim(uf.iconTextures[key])
        uf.iconTextures[key]:Hide()
        uf.iconTextures[key].disabled = true
    end
end

-- 小隊編號是「底框＋字」不是貼圖，holder 自己建，其餘（位置／層級／停用就藏）比照 SetupIcon
local function SetupGroup(uf, idb)
    local h = uf.iconTextures and uf.iconTextures.group
    if not (idb and idb.enabled) then
        if h then
            h:Hide()
            h.disabled = true
        end
        return
    end
    if not h then
        uf.iconTextures = uf.iconTextures or {}
        h = CreateFrame("Frame", nil, uf.elements.icons, "BackdropTemplate")
        h.bg = Media.NoSnap(h:CreateTexture(nil, "BACKGROUND"))   -- 跟邊框相接：關像素貼齊
        h.bg:SetTexture(Media.WHITE8X8)
        h.text = h:CreateFontString(nil, "OVERLAY")
        h.text:SetAllPoints(h)
        h.text:SetJustifyH("CENTER")
        h.text:SetJustifyV("MIDDLE")
        h.text:SetWordWrap(false)
        h.text:SetTextColor(1, 1, 1, 1)
        uf.iconTextures.group = h
    end
    PlaceIcon(uf, h, idb)
    -- 邊框有畫就要內縮，內縮量一律問 BorderInset（直接寫 1 會在 Retina 露縫）
    Media.ApplyBorder(h)
    local inset = Media.BorderInset()
    h.bg:ClearAllPoints()
    h.bg:SetPoint("TOPLEFT", inset, -inset)
    h.bg:SetPoint("BOTTOMRIGHT", -inset, inset)
    h.bg:SetVertexColor(GROUP_BG.r, GROUP_BG.g, GROUP_BG.b, GROUP_BG.a)
    -- ⚠ 字型一定要在 Update 的 SetText 之前設好（沒字型的 FontString SetText 是硬錯）
    Media.SetFont(h.text, idb.size or 11, "", ns.db.global.font)
    h:Hide()
    h.disabled = nil
end

local function Build(uf, edb)
    -- ⚠ 登記 uf.elements.icons（Refresh 派發閘門），同 Texts 的教訓
    if not uf.elements.icons then
        local holder = CreateFrame("Frame", nil, uf)
        holder:SetAllPoints(uf)
        uf.elements.icons = holder
    end
    uf.elements.icons:Show()
    SetupIcon(uf, "raidtarget", edb.raidtarget, "Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    -- 貼圖不在這裡設：SetStatusMode 會依戰鬥／休息挑圖，先塞一張只會馬上被換掉
    SetupIcon(uf, "status", edb.status, nil, uf.unitKey == "player")
    SetupIcon(uf, "leader", edb.leader, "Interface\\GroupFrame\\UI-Group-LeaderIcon")
    SetupIcon(uf, "pvp", edb.pvp, nil)
    SetupIcon(uf, "role", edb.role, nil)
    SetupIcon(uf, "readycheck", edb.readycheck, nil)
    SetupGroup(uf, edb.group)
    -- 快樂度：預設值每個設定檔都帶著（匯入匯出不分版本），但只有永恆版的寵物框真的建
    SetupIcon(uf, "happiness", edb.happiness, nil, ns.IS_FOREVER and uf.unitKey == "pet")
end

local function Update(uf, edb, bucket)
    if not uf.iconTextures then return end
    local preview = uf.isPreview
    local unit = preview and "player" or uf.unit

    local rt = uf.iconTextures.raidtarget
    if rt and not rt.disabled and edb.raidtarget and edb.raidtarget.enabled then
        -- 預覽查的是玩家自己的狀態：沒被標記就什麼都不畫，等於對著空氣調位置
        -- → 有開就一律畫出來，團標每個單位給不同號碼比較好認
        local index = preview and (PREVIEW_MARK[uf.unitKey] or 1) or GetRaidTargetIndex(unit)
        if index ~= nil then                          -- nil-ness 對秘密值可讀
            SetRaidTargetIconTexture(rt.tex, index)   -- C 端吃秘密 index
            rt:Show()
        else
            rt:Hide()
        end
    end

    local st = uf.iconTextures.status
    if st and not st.disabled and edb.status and edb.status.enabled then
        if UnitAffectingCombat("player") then
            StopRestAnim(st)
            local blz = edb.status.combatBlizzard and AtlasInfo(COMBAT_ATLAS)
            SetStatusMode(st, edb.status, blz and "combatblz" or "combat")
            st:Show()
        elseif IsResting() or preview then           -- 預覽沒在戰鬥就畫 zzZ，總得看得到
            -- 動畫版：設定關掉、或這版遊戲沒這張 atlas 時退回靜態 zzZ
            local animate = edb.status.restAnimated ~= false and AtlasInfo(REST_ATLAS)
            SetStatusMode(st, edb.status, animate and "restanim" or "rest")
            st:Show()
            if animate then
                local ag = EnsureRestAnim(st)
                if not ag:IsPlaying() then ag:Play() end
            else
                StopRestAnim(st)
            end
        else
            StopRestAnim(st)
            st:Hide()
        end
    end

    local ld = uf.iconTextures.leader
    if ld and not ld.disabled and edb.leader and edb.leader.enabled then
        -- 預覽：多格的單位（隊伍框）只在第一格示意，四格都戴皇冠看起來像錯誤
        if (preview and (uf.stackIndex or 1) == 1)
                or (not preview and ToBool(UnitIsGroupLeader(unit))) then   -- 12.1 秘密 boolean → ToBool
            ld:Show()
        else
            ld:Hide()
        end
    end

    local pvp = uf.iconTextures.pvp
    if pvp and not pvp.disabled and edb.pvp and edb.pvp.enabled then
        local faction = ns.Desecret(UnitFactionGroup(unit), nil) or (preview and "Alliance")
        if faction and (preview or ToBool(UnitIsPVP(unit))) then
            -- 兩條完整路徑寫成常數：這條路徑每次 reaction 桶更新都會重建字串，
            -- 而 GROUP_ROSTER_UPDATE 會把全部 11 個框掃一遍。
            -- 中立（未選邊的熊貓人）沒有 UI-PVP-Neutral 這張圖，暴雪慣例是走 FFA。
            pvp.tex:SetTexture(PVP_TEXTURE[faction] or PVP_TEXTURE.FFA)
            pvp.tex:SetTexCoord(0, 0.62, 0, 0.62)
            pvp:Show()
        else
            pvp:Hide()
        end
    end

    -- 職責：預覽吃假資料（每格不同，見 Options/Preview.lua），真實框問暴雪
    local ro = uf.iconTextures.role
    if ro and not ro.disabled and edb.role and edb.role.enabled then
        local role
        if preview then
            role = uf.cache.previewRole or "DAMAGER"
        else
            role = ns.Desecret(UnitGroupRolesAssigned(unit), nil)
        end
        local atlas = role and ROLE_ATLAS[role]
        if atlas and AtlasInfo(atlas) then
            ro.tex:SetAtlas(atlas)
            ro:Show()
        else
            ro:Hide()
        end
    end

    -- 就位確認：預覽吃假資料（每格不同，見 Options/Preview.lua），真實框問暴雪。
    -- 結束後的停留期間不重讀，重畫留著的結果（重建元件時 SetupIcon 會先藏起來）
    local rc = uf.iconTextures.readycheck
    if rc and not rc.disabled and edb.readycheck and edb.readycheck.enabled then
        if preview then
            PaintReady(rc, uf.cache.previewReadyCheck)
        elseif rcStayTimer then
            PaintReady(rc, rc.rcStatus)
        else
            PaintReady(rc, ReadyStatus(uf.baseUnit or unit))
        end
    end

    -- 小隊編號：換小隊只發 GROUP_ROSTER_UPDATE，那個事件推 reaction 桶，所以不必另掛事件。
    -- 取值與秘密值處理見 Core/Cache.lua 的 RaidGroup；秘密的小隊號照樣餵得進 format／SetText。
    local gp = uf.iconTextures.group
    if gp and not gp.disabled and edb.group and edb.group.enabled then
        local subgroup = preview and PREVIEW_GROUP or ns.Cache.RaidGroup(uf)
        if subgroup ~= nil then
            gp.text:SetText(format(GROUP_FORMAT, GROUP or "Group", subgroup))
            gp:Show()
        else
            gp:Hide()
        end
    end

    -- 寵物快樂度：UNIT_HAPPINESS 推 info 桶（Core/Events.lua），換寵物走 unitchanged
    local hp = uf.iconTextures.happiness
    if hp and not hp.disabled and edb.happiness and edb.happiness.enabled then
        local mood = ns.Cache.PetHappiness(uf)
        local max = HAPPINESS_MAX[edb.happiness.showWhen] or 3
        -- 預覽固定是「高興」，套了條件就永遠看不到 ⇒ 改畫條件內最高的那張，位置才對得到
        if preview and mood then mood = max end
        local atlas = mood and mood <= max and HAPPINESS_ATLAS[mood]
        if atlas then
            hp.tex:SetAtlas(atlas)
            hp:Show()
        else
            hp:Hide()
        end
    end
end

ns.RegisterElement{
    name = "icons",
    order = 70,
    -- reaction：隊長圖示與小隊編號吃 GROUP_ROSTER_UPDATE、PvP 圖示吃 UNIT_FACTION，
    -- 都在 reaction 桶。其餘（團標／戰鬥休息／就位確認）自己掛事件
    -- info：寵物快樂度（永恆版）
    buckets = { "reaction", "info" },
    build = Build,
    update = Update,
}

-- 團隊標記與玩家狀態的全域事件（只重畫 icons 元件，不做全量刷新）
local function UpdateIconsOnly(uf)
    if not (uf and uf.iconTextures and uf:IsVisible()) then return end
    local edb = uf.db.elements.icons
    if edb and edb.enabled ~= false then Update(uf, edb, "unitchanged") end
end

ns.Events.Register("RAID_TARGET_UPDATE", "icons", function()
    for _, uf in pairs(ns.frames) do
        UpdateIconsOnly(uf)
    end
end)
-- 玩家自己的狀態：真正的玩家框，加上隊伍裡的自己那格（也畫 player，見 Core/Init.lua 的 ns.SELF_TOKEN；沒生出來是 nil）
ns.Events.Register("PLAYER_REGEN_DISABLED", "icons_combat", function()
    UpdateIconsOnly(ns.frames.player)
    UpdateIconsOnly(ns.frames.partyplayer)
end)
ns.Events.Register("PLAYER_REGEN_ENABLED", "icons_combat2", function()
    UpdateIconsOnly(ns.frames.player)
    UpdateIconsOnly(ns.frames.partyplayer)
end)
ns.Events.Register("PLAYER_UPDATE_RESTING", "icons_rest", function()
    UpdateIconsOnly(ns.frames.player)
    UpdateIconsOnly(ns.frames.partyplayer)
end)

-- 就位確認（流程與「不讀 arg1」的理由見檔頭 READY_ATLAS 那一段）。
-- 藏著的框也照畫：holder 跟著框一起藏，框之後顯示出來就是對的狀態，不必等下一次事件
local function EachReadyHolder(fn)
    for _, uf in pairs(ns.frames) do
        local h = uf.iconTextures and uf.iconTextures.readycheck
        if h and not h.disabled then fn(uf, h) end
    end
end

-- 問 baseUnit：載具切換會把 uf.unit 換成載具，就位確認是問人（暴雪團隊框問的也是 frame.unit 不是 displayedUnit）
local function RepaintReady(uf, h)
    PaintReady(h, ReadyStatus(uf.baseUnit or uf.unit))
end

ns.Events.Register("READY_CHECK", "icons_readycheck", function()
    -- 上一次的結果還停在畫面上時又開一次：停留作廢，從頭讀
    if rcStayTimer then
        rcStayTimer:Cancel()
        rcStayTimer = nil
    end
    EachReadyHolder(RepaintReady)
end)
ns.Events.Register("READY_CHECK_CONFIRM", "icons_readycheck2", function()
    if rcStayTimer then return end              -- 已經結束：結果定案，不再改
    EachReadyHolder(RepaintReady)
end)
ns.Events.Register("READY_CHECK_FINISHED", "icons_readycheck3", function()
    if rcStayTimer then rcStayTimer:Cancel() end
    -- 到最後都沒回應的人＝沒準備好（暴雪團隊框同一條規則）
    EachReadyHolder(function(_, h)
        if h.rcStatus == "waiting" then PaintReady(h, "notready") end
    end)
    rcStayTimer = C_Timer.NewTimer(RC_STAY, function()
        rcStayTimer = nil
        EachReadyHolder(RepaintReady)
    end)
end)
