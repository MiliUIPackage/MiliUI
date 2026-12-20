------------------------------------------------------------
-- 施法條共用核心（ns.CastbarCore）
--
-- 玩家施法條（Modules/Castbar.lua）與專注目標施法條（Modules/FocusCastbar.lua）兩支**真正相同**的那一半：
-- 修一邊漏一邊的地方（秘密值的上色串接、施法資訊的讀法、duration 物件的挑法、零件與版面的共同段）只留一份。
-- 這支沒有自己的框、沒有自己的狀態、不註冊事件、載入時不建框；全部是收參數的函式：
--   h    一條施法條的框（畫面上那條、設定頁的樣本、專注目標施法條的震動分身）——零件掛在它身上（h.bar、h.iconFrame…）
--   st   那一條的施法狀態表（兩支各自的 S，或樣本自己的小表）：tStart／total／localStart／fadeStart…
--   cfg  那一條的設定表（兩支各自 Cfg() 讀出來的那份，呼叫端讀好傳進來）
--   key  面板 key（"castbar"／"focuscast"）：自動寬度、面板尺寸、結構重排用
--   chain 曲線串接保險的旗標表 { ok = true }：**兩支各一份**（一條被擋不連累另一條，跟搬進來之前一樣）
-- 核心從不讀兩支模組的 file-local 狀態；兩支呼叫核心，核心不回頭呼叫兩支。
--
-- 刻意沒有搬進來的（各自留在原檔）：
--   * 整支的顯示流程（StartDisplay／HideBar／EndFade／ShowInterrupted／SecretTick／PlainOnUpdate）：兩支的步驟穿插不同
--     （專注目標施法條每一步都要經 Each 畫到震動分身、還有發光／斷法圖示／施法目標；玩家施法條有刻度、延遲、蓄力分階、載具），
--     硬合就是「if 是專注條就…」。這裡只收它們裡面逐字相同的那幾段（讀施法資訊、挑 duration 物件、秘密模式的收條判斷、淡出一步、已唱秒數）
--   * 上色的「底色」：玩家施法條是施法／引導／蓄力分階／職業色，專注目標施法條是斷法冷卻中色——兩支各算，
--     之後的「斷法就緒 → 不可打斷」秘密布林串接才是共用的（StateColor）。效果層讓位（玩家，FlowAlpha）／染色（專注，Tint）也各自決定
--   * 打斷震動（玩家：暴雪那一下）與開唱震動（專注：分身），兩支的動畫組根本不同
--   * 兩支細節不同、看起來像其中一邊漏改的地方**照原樣各自保留**（例：明文模式下蓄力引導的填充方向，見 Modules/FocusCastbar.lua 的 PlainOnUpdate）
--
-- 純函式（時間文字、截字、材質、效果層）原本放在 Modules/Castbar.lua、專注目標施法條經 ns.Castbar 借用；
-- 現在住在這裡，ns.Castbar 上的同名欄位照舊指向同一支（公開介面不變）。
------------------------------------------------------------
local _, ns = ...

ns.CastbarCore = {}
local Core = ns.CastbarCore

local IsSecret = ns.IsSecret
local Eval = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean

local SOLID = "Interface\\BUTTONS\\WHITE8X8"
local FADE_TIME = 0.3
Core.SOLID = SOLID
Core.FADE_TIME = FADE_TIME
Core.PREVIEW_TIME = 10
Core.PREVIEW_ICON = "Interface\\Icons\\Spell_Nature_TimeStop"
Core.SAMPLE_TIME, Core.SAMPLE_HOLD = 3, 0.6           -- 設定頁內嵌樣本：一輪幾秒、滿了停幾秒

-- 關掉貼圖的像素貼齊（Core/Media.lua 的 ns.NoSnap；離線測試沒載 Media 時是空操作）
local function NoSnap(t) if ns.NoSnap then ns.NoSnap(t) end return t end
Core.NoSnap = NoSnap

local function Plain(v)
    if type(v) ~= "number" or IsSecret(v) then return nil end
    return v
end
Core.Plain = Plain

local function PlainStr(v)
    if type(v) ~= "string" or IsSecret(v) then return nil end
    return v
end
Core.PlainStr = PlainStr

function Core.SecretsActive()
    local S = C_Secrets
    if not (S and S.HasSecretRestrictions) then return false end
    local ok, v = pcall(S.HasSecretRestrictions)
    if not ok or IsSecret(v) then return true end      -- 讀不到就當受限（走 duration 物件那條）
    return v and true or false
end

function Core.TimerDir(isChannel, isEmpowered)
    if isChannel and not isEmpowered then
        return Enum.StatusBarTimerDirection.RemainingTime
    end
    return Enum.StatusBarTimerDirection.ElapsedTime
end

-- 時間文字（timeFormat）：
--   remainTotal 剩餘/總 0.3/1.5 ｜ elapsedTotal 已唱/總 1.2/1.5 ｜ remain 0.3 ｜ elapsed 1.2
-- 拿不到總長（total=0）時：含總長的格式退化成不含；剩餘算不出來就留白
function Core.FormatTime(fmt, elapsed, total)
    fmt = fmt or "remainTotal"
    if elapsed < 0 then elapsed = 0 end
    if total > 0 then
        if elapsed > total then elapsed = total end
        local remain = total - elapsed
        if fmt == "remainTotal" then return string.format("%.1f/%.1f", remain, total)
        elseif fmt == "elapsedTotal" then return string.format("%.1f/%.1f", elapsed, total)
        elseif fmt == "remain" then return string.format("%.1f", remain)
        else return string.format("%.1f", elapsed) end
    end
    if fmt == "elapsed" or fmt == "elapsedTotal" then
        return string.format("%.1f", elapsed)
    end
    return ""
end

-- 法術名截字（UTF-8 字元數）。秘密字串原樣回傳（不能取長度也不能切）
function Core.Truncate(s, n)
    n = tonumber(n) or 0
    if n <= 0 then return s end
    local p = PlainStr(s)
    if not p then return s end
    local count, i, len = 0, 1, #p
    while i <= len do
        count = count + 1
        if count > n then return p:sub(1, i - 1) .. "…" end
        local c = p:byte(i)
        i = i + ((c >= 240 and 4) or (c >= 224 and 3) or (c >= 192 and 2) or 1)
    end
    return p
end

------------------------------------------------------------
-- 填充材質
------------------------------------------------------------
local BLIZZARD_FILL_ATLAS = "UI-CastingBar-Filling-Standard"
Core.BLIZZARD_TEXTURE = "blizzard"

-- 純函式：材質 token → 填充用的 圖檔路徑, 圖集名（兩者擇一）
function Core.FillTexture(token)
    if token == Core.BLIZZARD_TEXTURE then return nil, BLIZZARD_FILL_ATLAS end
    return ns.Media.Texture(token), nil
end

-- 圖集查得到才用（名字打錯時 SetStatusBarTexture 不報錯、只會畫出缺圖的綠塊）
local function AtlasExists(atlas)
    local fn = C_Texture and C_Texture.GetAtlasInfo
    if not fn then return true end
    local ok, info = pcall(fn, atlas)
    return ok and info ~= nil
end

-- 換填充材質。⚠ 火花錨在填充貼圖上：呼叫端在這之後才下錨點
local function SetFillTexture(bar, token)
    local path, atlas = Core.FillTexture(token)
    if atlas and AtlasExists(atlas) then
        -- SetStatusBarTexture 收圖集名（暴雪自己的施法條就是這樣設）；不收的版本退回貼圖 SetAtlas
        local ok = pcall(bar.SetStatusBarTexture, bar, atlas)
        local tex = bar:GetStatusBarTexture()
        if not ok or not tex then
            bar:SetStatusBarTexture(SOLID)
            tex = bar:GetStatusBarTexture()
            if tex then pcall(tex.SetAtlas, tex, atlas, false) end
        end
        -- 去飽和成灰階漸層，顏色交給 ApplyColor 的 SetVertexColor
        if tex then tex:SetDesaturated(true) end
        NoSnap(bar)
        return
    end
    bar:SetStatusBarTexture(path or SOLID)
    local tex = bar:GetStatusBarTexture()
    if tex then tex:SetDesaturated(false) end
    NoSnap(bar)              -- 填充跟 1px 黑邊相接：不貼齊（換材質後再關一次；專注目標施法條也走這支）
end
Core.SetFillTexture = SetFillTexture

-- 填充貼圖上色：材質選了漸染（Core/Media.lua 的 M.PaintBar）就畫雙色漸層，否則就是 SetVertexColor。
-- r／g／b 可能是秘密數字（斷法就緒／不可打斷的染色）：PaintBar 自己先擋、是秘密就退單色。離線測試沒載 Media 時照舊。
-- 專注目標施法條也走這支
function Core.PaintFill(tex, token, r, g, b, a)
    local M = ns.Media
    if M and M.PaintBar then return M.PaintBar(tex, token, r, g, b, a) end
    tex:SetVertexColor(r, g, b, a)
end

-- 材質 token 是不是動畫材質（判定在 Core/Media.lua；離線測試沒載 Media 時一律不是）
function Core.IsFx(token)
    local M = ns.Media
    return (M and M.IsFx and M.IsFx(token)) and true or false
end

------------------------------------------------------------
-- 效果層（材質是動畫材質、animate 開著才用；2026-11-04 彩虹、11-06 改成通用）
--
-- StatusBar 自己管填充貼圖的座標，填充本身動不了 ⇒ 另外疊一層：裁切框 f.flowClip（SetClipsChildren）兩點錨在條的起點與
-- **填充貼圖的前緣**（跟火花同一招——錨在秘密尺寸的貼圖上沒問題，只要不讀幾何），框裡照 Core/Media.lua 的 M.FX[token].layers
-- 由下往上疊貼圖 ⇒ 效果只露出已填的那一截。全程引擎跑，沒有每幀 Lua，秘密模式照常。兩種層：
--   捲動（scroll）  整條寬、REPEAT 平鋪，循環的貼圖座標動畫往填充方向捲一整個週期（反向填充反著捲）；可加明暗來回（twinkle）；
--                   帶 vy 的同一個動畫裡直向也捲 vy 個貼圖高（花瓣飄落、天燈上升；直向也 REPEAT）
--   序列圖（flip）  FlipBook 換格；pause > 0 的在同一個循環裡接一段看不見的停頓（閃電：打一道、停一下）；
--                   overflow 的往條的上緣外多畫一截（火舌），裁切框跟著加高
-- 兩種層各用各的貼圖池（播過 FlipBook 的貼圖，座標不保證還原），序列圖再分「有停頓／連續」兩池（動畫組的組成不同）。
-- 速度：每個動畫的秒數除以 animSpeed（不靠動畫組的速度倍率）。
-- 狀態色要露出來時把這層壓透明，底下的填充貼圖照 ApplyColor 的顏色：不可打斷 → 裁切框的 alpha、斷法就緒 → host 的
-- alpha（兩個布林各管一層，秘密布林餵 SetAlphaFromBoolean、明文直接 SetAlpha）。打斷／失敗／收條時停動畫、藏層。
-- （上面這段「讓位」是玩家施法條的用法；專注目標施法條改成整層染色 Tint，見 Modules/FocusCastbar.lua 檔頭）
------------------------------------------------------------
-- 效果層的宿主 h：帶 flowClip／flowHost／fxScroll／fxFlip／fxActive 這幾欄的表。玩家施法條是 f 自己，
-- 設定頁的內嵌樣本（CB.CreateSample）另有一份 ⇒ 下面幾支都收 h，不直接摸 f／S
function Core.FxHost(h, bar)
    h.flowClip = CreateFrame("Frame", nil, bar)
    h.flowClip:SetClipsChildren(true)
    h.flowClip:Hide()
    h.flowHost = CreateFrame("Frame", nil, h.flowClip)
    h.flowHost:SetAllPoints(bar)
    h.fxBar = bar
    h.fxScroll, h.fxFlip = {}, {}
    h.fxActive = {}                     -- 這次版面用到的層（FxPlay／FxStop 走這張）
end

-- 這份設定要畫哪些效果層（不用 ＝ nil）
local function FxWanted(cfg)
    if cfg.animate == false then return nil end
    local M = ns.Media
    return M and M.FxLayers and M.FxLayers(cfg.texture) or nil
end

-- ⚠ CreateAnimation 的型別名是 "TextureCoord"，不是 XML 標籤的 "TextureCoordTranslation"（2026-11-04 實機：
-- 給後者客戶端不報錯、回一個一般 Animation，SetOffset 是 nil）。兩個都試，拿到有 SetOffset 的才算
local function ScrollLayer(h, i)
    local L = h.fxScroll[i]
    if L then return L end
    L = { tex = NoSnap(h.flowHost:CreateTexture(nil, "ARTWORK")) }
    L.group = L.tex:CreateAnimationGroup()
    L.group:SetLooping("REPEAT")
    for _, kind in ipairs({ "TextureCoord", "TextureCoordTranslation" }) do
        local ok, a = pcall(L.group.CreateAnimation, L.group, kind)
        if ok and type(a) == "table" and a.SetOffset then
            L.scroll = a
            break
        end
        pcall(L.group.RemoveAnimations, L.group)
    end
    L.twGroup = L.tex:CreateAnimationGroup()
    L.twGroup:SetLooping("BOUNCE")
    L.twinkle = L.twGroup:CreateAnimation("Alpha")
    L.twinkle:SetSmoothing("IN_OUT")
    h.fxScroll[i] = L
    return L
end

-- 序列圖層：FlipBook 換格；paused 的多兩段 Alpha（播放那段全亮、停頓那段看不見），做法照天空騎術的閃電
local function FlipLayer(h, i, paused)
    local key = (paused and "p" or "c") .. i
    local L = h.fxFlip[key]
    if L then return L end
    L = { tex = NoSnap(h.flowHost:CreateTexture(nil, "ARTWORK")) }
    L.group = L.tex:CreateAnimationGroup()
    L.group:SetLooping("REPEAT")
    L.flip = L.group:CreateAnimation("FlipBook")
    L.flip:SetOrder(1)
    if paused then
        L.lit = L.group:CreateAnimation("Alpha")
        L.lit:SetFromAlpha(1)
        L.lit:SetToAlpha(1)
        L.lit:SetOrder(1)
        L.dark = L.group:CreateAnimation("Alpha")
        L.dark:SetFromAlpha(0)
        L.dark:SetToAlpha(0)
        L.dark:SetOrder(2)
    end
    h.fxFlip[key] = L
    return L
end

local function FxHideAll(h)
    for _, L in pairs(h.fxScroll) do
        L.group:Stop()
        L.twGroup:Stop()
        L.tex:Hide()
    end
    for _, L in pairs(h.fxFlip) do
        L.group:Stop()
        L.tex:Hide()
    end
    for i = #h.fxActive, 1, -1 do h.fxActive[i] = nil end
end

-- 照 layers 把池裡的貼圖設好（不播放）。reversed ＝ 反向填充、barH ＝ 條身的高。
-- 回傳 成功與否, 往上多畫的高度；捲動動畫建不出來（舊客戶端）＝ 失敗、整層不用
local function FxSetup(h, layers, cfg, reversed, barH)
    FxHideAll(h)
    local bar = h.fxBar
    local speed = tonumber(cfg.animSpeed) or 1
    if speed < 0.25 then speed = 0.25 elseif speed > 4 then speed = 4 end
    local dir = reversed and 1 or -1
    local overflow, nScroll, nFlip = 0, 0, 0
    for n, def in ipairs(layers) do
        local L
        if def.kind == "flip" then
            nFlip = nFlip + 1
            local pause = tonumber(def.pause) or 0
            L = FlipLayer(h, nFlip, pause > 0)
            L.tex:SetTexture(def.tex)
            pcall(L.flip.SetFlipBookRows, L.flip, def.rows)
            pcall(L.flip.SetFlipBookColumns, L.flip, def.cols)
            pcall(L.flip.SetFlipBookFrames, L.flip, def.frames)
            pcall(L.flip.SetFlipBookFrameWidth, L.flip, 0)
            pcall(L.flip.SetFlipBookFrameHeight, L.flip, 0)
            L.flip:SetDuration(def.time / speed)
            if L.lit then
                L.lit:SetDuration(def.time / speed)
                L.dark:SetDuration(pause / speed)
            end
            local ov = (tonumber(def.overflow) or 0) * (barH or 0)
            if ov > overflow then overflow = ov end
            L.tex:ClearAllPoints()
            L.tex:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, ov)
            L.tex:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
            L.tw = false
        else
            nScroll = nScroll + 1
            L = ScrollLayer(h, nScroll)
            if not L.scroll then
                FxHideAll(h)
                return false, 0
            end
            -- 直向分量 vy（正＝往下飄）：貼圖座標往反方向移，畫面上的東西才往那邊走（跟橫向 dir 同一個道理）
            local vy = tonumber(def.vy) or 0
            L.tex:SetTexture(def.tex, "REPEAT", vy ~= 0 and "REPEAT" or "CLAMP")
            L.scroll:SetOffset(dir, -vy)
            L.scroll:SetDuration(def.period / speed)
            L.tex:ClearAllPoints()
            L.tex:SetAllPoints(bar)
            L.tw = def.twinkle and true or false
            if L.tw then
                L.twinkle:SetFromAlpha(def.alpha or 1)
                L.twinkle:SetToAlpha(def.twinkle.lo)
                L.twinkle:SetDuration(def.twinkle.period / speed)
            end
        end
        L.tex:SetDrawLayer("ARTWORK", n)
        L.tex:SetBlendMode(def.blend or "BLEND")
        L.alpha = def.alpha or 1              -- 這一層登記的 alpha（FxTint 染色時要一起帶，不然被洗成 1）
        L.tex:SetVertexColor(1, 1, 1, 1)
        L.tex:SetAlpha(L.alpha)               -- alpha 最後寫（貼圖的 SetAlpha 跟頂點色第四個參數是同一個值）
        L.tex:Show()
        h.fxActive[#h.fxActive + 1] = L
    end
    return true, overflow
end

-- 裁切框的前緣錨在填充貼圖 tex 上（換材質後貼圖是新的，跟火花一樣每次版面重下）；
-- 有往上竄的層（火舌）時裁切框的上緣跟著加高 overflow
local function FxAnchor(h, tex, reversed, overflow)
    h.flowClip:ClearAllPoints()
    if reversed then
        h.flowClip:SetPoint("TOPLEFT", tex, "TOPLEFT", 0, overflow)
        h.flowClip:SetPoint("BOTTOMRIGHT", h.fxBar, "BOTTOMRIGHT", 0, 0)
    else
        h.flowClip:SetPoint("TOPLEFT", h.fxBar, "TOPLEFT", 0, overflow)
        h.flowClip:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 0, 0)
    end
end

local function FxPlay(h)
    h.flowClip:Show()
    for _, L in ipairs(h.fxActive) do
        if not L.group:IsPlaying() then L.group:Play() end
        if L.tw and not L.twGroup:IsPlaying() then L.twGroup:Play() end
    end
end

local function FxStop(h)
    for _, L in ipairs(h.fxActive) do
        L.group:Stop()
        if L.twGroup then L.twGroup:Stop() end
    end
    h.flowClip:Hide()
end

-- 凍結：動畫停在當下那一格、整層照樣顯示。**收條前的過場（唱完的淡出、打斷的停留）用這支或乾脆照播，不要用 FxStop**——
-- Stop 會把貼圖座標歸零、再把層藏起來露出底下那張不會動的靜態填充，圖案的位置跟動畫當下不一樣，
-- 淡出那 0.3 秒看起來就是「跳回第一格閃一下」（2026-11-10 使用者回報）。Play 會從凍結的地方接著播
local function FxPause(h)
    for _, L in ipairs(h.fxActive) do
        L.group:Pause()
        if L.tw and L.twGroup then L.twGroup:Pause() end
    end
end

-- 一個旗標（nil／明文／秘密布林）→ 框的 alpha：真 ＝ 0（讓底下的狀態色露出來）、假或沒有 ＝ 1
local function FlowAlpha(frame, flag)
    if flag == nil then frame:SetAlpha(1) return end
    if IsSecret(flag) then
        if not (frame.SetAlphaFromBoolean and pcall(frame.SetAlphaFromBoolean, frame, flag, 0, 1)) then
            frame:SetAlpha(1)
        end
        return
    end
    frame:SetAlpha(flag and 0 or 1)
end

-- 效果層整層染色（專注目標施法條用：狀態色乘在動畫上，動畫照播）。r／g／b 可能是秘密數字：只交給 SetVertexColor，
-- 跟填充貼圖染色是同一招；各層自己的 alpha 照登記表帶回去（頂點色第四個參數就是貼圖的 alpha）
local function FxTint(h, r, g, b)
    for _, L in ipairs(h.fxActive) do
        L.tex:SetVertexColor(r, g, b, L.alpha or 1)
    end
end

-- 兩條施法條共用：同一套貼圖池、同一套畫法，宿主各一份（Core.FxHost）
Core.Fx = { Wanted = FxWanted, Setup = FxSetup, HideAll = FxHideAll, Anchor = FxAnchor,
            Play = FxPlay, Stop = FxStop, Pause = FxPause, Alpha = FlowAlpha, Tint = FxTint }

------------------------------------------------------------
-- 尺寸（全部來自設定，不讀框的幾何）
------------------------------------------------------------
-- 寬：沒設（≤ 0）就跟第一列的自動寬度，還是沒有就 200
function Core.Width(cfg, key)
    local w = tonumber(cfg.width) or 0
    if w <= 0 then
        w = ns.Bars and ns.Bars.AutoWidth and ns.Bars.AutoWidth(key) or 0
        if w <= 0 then w = 200 end
        local m = tonumber(cfg.minWidth) or 0      -- 最小寬度：只管自動寬（同 Resources 的 R.Width）
        if m > w then w = m end
    end
    return w
end

-- 面板的最小尺寸（ns.Bars.RegisterPanel 的 minSize）
function Core.MinSize(cfg, key)
    cfg = cfg or {}
    return Core.Width(cfg, key), tonumber(cfg.height) or 20
end

-- 畫面上那條的版面尺寸：換算過的寬高，順手告訴面板
function Core.PanelSize(cfg, key)
    local W, H = Core.Width(cfg, key), tonumber(cfg.height) or 20
    W, H = ns.P.Scale(W), ns.P.Scale(H)
    ns.Bars.SetPanelSize(key, W, H)
    return W, H
end

-- 設定頁內嵌樣本的尺寸：寬放不下縮到 maxW（至少 80）、高夾在 6～maxH（設定頁那一列的高是固定的）
function Core.SampleSize(cfg, key, maxW, maxH)
    local W, H = ns.P.Scale(Core.Width(cfg, key)), ns.P.Scale(tonumber(cfg.height) or 20)
    if maxW and W > maxW then W = maxW end
    if W < 80 then W = 80 end
    if H > maxH then H = maxH elseif H < 6 then H = 6 end
    return W, H
end

-- 設定頁改了值之後的結構重排與 alpha（戰鬥中排隊）
function Core.ApplyPanel(key)
    if InCombatLockdown() then ns.Bars.Request(key, "structure") else ns.Bars.ApplyStructure(key) end
    if ns.Visibility then ns.Visibility.Apply(key) end
end

------------------------------------------------------------
-- 零件（建在框 h 上；建立順序就是兩支原本的順序，呼叫端照順序叫）
------------------------------------------------------------
-- 圖示、條身（底色、StatusBar）、效果層
function Core.BuildBody(h)
    h.iconFrame = CreateFrame("Frame", nil, h, "BackdropTemplate")
    h.icon = NoSnap(h.iconFrame:CreateTexture(nil, "ARTWORK"))     -- 圖示、底跟 1px 黑邊相接：不貼齊
    h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    h.barHolder = CreateFrame("Frame", nil, h, "BackdropTemplate")
    h.bgTex = NoSnap(h.barHolder:CreateTexture(nil, "BACKGROUND"))
    h.bgTex:SetTexture(SOLID)
    h.bar = CreateFrame("StatusBar", nil, h.barHolder)
    h.bar:SetStatusBarTexture(SOLID)
    h.bar:SetMinMaxValues(0, 1)
    h.bar:SetValue(0)

    -- 效果層（見「效果層」）：裁切框 → host → 每一層一張貼圖；貼圖是池化的、用到才建，錨點與動畫在 Layout 設
    Core.FxHost(h, h.bar)
end

-- 火花：只建立、不錨定（錨點要對到填充貼圖，版面設完材質才錨）。parent 是蓋在效果層上面的那一層
-- （掛在條上會被效果層蓋掉半邊）
function Core.NewSpark(parent)
    local spark = parent:CreateTexture(nil, "OVERLAY")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:Hide()
    return spark
end

-- 文字層：蓋滿條身
function Core.NewTextFrame(h)
    h.textFrame = CreateFrame("Frame", nil, h)
    h.textFrame:SetAllPoints(h.barHolder)
    return h.textFrame
end

-- 一行字。⚠ 先給字型才能 SetText
function Core.NewText(parent, size, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    ns.Media.SetFont(fs, size, "OUTLINE")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
end

------------------------------------------------------------
-- 版面的共同段（W／H 是整條的寬高，呼叫端已經換算好）
------------------------------------------------------------
-- 1px 黑邊的方框＋裡面的圖示（施法圖示；專注目標施法條條尾的斷法圖示也是這個樣子）。位置與大小由呼叫端先下好
function Core.IconBox(frame, icon, edge)
    frame:SetBackdrop({ bgFile = SOLID, edgeFile = SOLID, edgeSize = edge })
    if ns.NoSnapBackdrop then ns.NoSnapBackdrop(frame) end
    frame:SetBackdropColor(0, 0, 0, 1)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", frame, "TOPLEFT", edge, -edge)
    icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -edge, edge)
end

-- 施法圖示：開著就是一個正方形（邊長 ＝ 條高）貼在 iconSide 那一邊。
-- 回傳 showIcon, iconW, gap（圖示與條的間距）, left（圖示在左）, edge（1px）
function Core.LayoutIcon(h, cfg, H)
    local showIcon = cfg.showIcon ~= false
    local iconW = showIcon and H or 0
    local gap = showIcon and ns.P.Scale(tonumber(cfg.iconGap) or 1) or 0
    local left = cfg.iconSide ~= "RIGHT"
    h.iconFrame:SetShown(showIcon)
    h.iconFrame:ClearAllPoints()
    h.iconFrame:SetSize(iconW > 0 and iconW or 1, H)
    h.iconFrame:SetPoint(left and "TOPLEFT" or "TOPRIGHT", h, left and "TOPLEFT" or "TOPRIGHT", 0, 0)
    local edge = ns.P.Pixel(1)
    Core.IconBox(h.iconFrame, h.icon, edge)
    return showIcon, iconW, gap, left, edge
end

-- 條身：外框（呼叫端已經下好大小與位置）的黑邊、底色、填充、材質、填充方向。回傳 inset, reversed
function Core.LayoutBody(h, cfg)
    -- 1px 黑邊畫在外框上；條與底色內縮同一個厚度（見 project-miliui-pixel-snapping）
    local inset = ns.Media.BorderInset(1)
    h.barHolder:SetBackdrop({ edgeFile = SOLID, edgeSize = inset })
    if ns.NoSnapBackdrop then ns.NoSnapBackdrop(h.barHolder) end
    h.barHolder:SetBackdropBorderColor(0, 0, 0, 1)
    h.bgTex:ClearAllPoints()
    h.bgTex:SetPoint("TOPLEFT", h.barHolder, "TOPLEFT", inset, -inset)
    h.bgTex:SetPoint("BOTTOMRIGHT", h.barHolder, "BOTTOMRIGHT", -inset, inset)
    local bg = cfg.bgColor or { r = 0.1, g = 0.1, b = 0.1, a = 0.8 }
    h.bgTex:SetVertexColor(bg.r or 0.1, bg.g or 0.1, bg.b or 0.1, bg.a or 0.8)
    h.bar:ClearAllPoints()
    h.bar:SetPoint("TOPLEFT", h.barHolder, "TOPLEFT", inset, -inset)
    h.bar:SetPoint("BOTTOMRIGHT", h.barHolder, "BOTTOMRIGHT", -inset, inset)
    SetFillTexture(h.bar, cfg.texture)
    local reversed = ns.FillReversed(cfg)
    h.bar:SetReverseFill(reversed)
    return inset, reversed
end

-- 層級：底 L → 條 L+1 → 效果層 L+2 → top（蓋在效果層上的那一層：火花等）L+3 → 文字 L+4；圖示 L+1。回傳 L
function Core.LayoutLevels(h, top)
    local lvl = h:GetFrameLevel()
    h.barHolder:SetFrameLevel(lvl)
    h.bar:SetFrameLevel(lvl + 1)
    h.flowClip:SetFrameLevel(lvl + 2)
    top:SetFrameLevel(lvl + 3)
    h.textFrame:SetFrameLevel(lvl + 4)
    h.iconFrame:SetFrameLevel(lvl + 1)
    return lvl
end

-- 邊緣陰影（Core/Shape.lua）：條身與圖示各一圈；陰影框都是 h 的子框、層級 h − 1 ⇒ 圖示那圈不會蓋到條身的黑邊。
-- 圖示藏著時只有條身一圈。extra／extraShown ＝ 另外一顆方框（專注目標施法條條尾的斷法圖示；沒有就 nil）
function Core.EdgeShadows(h, cfg, showIcon, extra, extraShown)
    local SH = ns.Shape
    if SH then
        local spx, sa = SH.ShadowOf(cfg.shadow, cfg.shadowSize, cfg.shadowAlpha)
        SH.EdgeShadow(h, h.barHolder, spx, sa)
        SH.EdgeShadow(h, h.iconFrame, showIcon and spx or nil, sa)
        if extra then SH.EdgeShadow(h, extra, extraShown and spx or nil, sa) end
    end
end

-- 名字（font／textSize）與時間（timeFont／timeTextSize）的字型，沒存字型 ＝ 跟隨通用字型。
-- also ＝ 跟名字同字型同大小的另一行（專注目標施法條「!」版的名字；沒有就 nil）。回傳 outline, nameFont（別的字要跟著用）
function Core.LayoutFonts(h, cfg, also)
    local general = ns.Setting(nil, "font")
    local outline = ns.Media.ThemeOutline()
    local nameFont = ns.Media.ElementFont(cfg.font, general)
    local nameSize = tonumber(cfg.textSize) or 12
    ns.Media.SetFont(h.nameText, nameSize, outline, nameFont)
    if also then ns.Media.SetFont(also, nameSize, outline, nameFont) end
    ns.Media.SetFont(h.timeText, tonumber(cfg.timeTextSize) or 12, outline, ns.Media.ElementFont(cfg.timeFont, general))
    return outline, nameFont
end

-- 名字與時間的錨點：固定在左右兩緣的垂直中線（y ＝ 0 就是被動置中），位移照設定
function Core.LayoutTextAnchors(h, cfg)
    local no = type(cfg.nameOffset) == "table" and cfg.nameOffset or {}
    local to = type(cfg.timeOffset) == "table" and cfg.timeOffset or {}
    h.timeText:ClearAllPoints()
    h.timeText:SetPoint("RIGHT", h.textFrame, "RIGHT", tonumber(to.x) or -4, tonumber(to.y) or 0)
    h.nameText:ClearAllPoints()
    h.nameText:SetPoint("LEFT", h.textFrame, "LEFT", tonumber(no.x) or 4, tonumber(no.y) or 0)
    h.nameText:SetPoint("RIGHT", h.timeText, "LEFT", -4, 0)
end

-- 火花：跟著填充前緣。錨點在 SetStatusBarTexture 之後才下，換材質時要重下。要不要顯示由呼叫端決定。
-- 回傳填充貼圖（效果層也錨在它上面；可能是 nil）
function Core.LayoutSpark(h, H, reversed)
    h.spark:SetSize(10, H * 2.2)
    h.spark:ClearAllPoints()
    local tex = h.bar:GetStatusBarTexture()
    if tex then h.spark:SetPoint("CENTER", tex, reversed and "LEFT" or "RIGHT", 0, 0) end
    return tex
end

-- 效果層：裁切框的前緣錨在填充貼圖上（換材質後貼圖是新的，跟火花一樣在版面重下）；
-- 有往上竄的層（火舌）時裁切框的上緣跟著加高。先停再設：動畫的秒數、方向可能都換了。
-- Setup 會把每一層的顏色設回白，狀態色由呼叫端接著上。casting ＝ 這一條正在唱：設好直接接著播。回傳開著沒有
function Core.LayoutFx(h, cfg, tex, reversed, barH, casting)
    FxStop(h)
    local layers = tex and FxWanted(cfg) or nil
    local okFx, overflow = false, 0
    if layers then okFx, overflow = FxSetup(h, layers, cfg, reversed, barH) else FxHideAll(h) end
    if okFx then
        FxAnchor(h, tex, reversed, overflow)
        if casting then FxPlay(h) end
    end
    return okFx
end

------------------------------------------------------------
-- 顏色
------------------------------------------------------------
function Core.Colors(cfg)
    return cfg and cfg.colors or {}
end

local function C(c, dr, dg, db)
    if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
    return dr, dg, db
end
Core.C = C

local function EvalTriple(cond, col, r, g, b)
    local cr, cg, cb = C(col, r, g, b)
    return Eval(cond, cr, r), Eval(cond, cg, g), Eval(cond, cb, b)
end

-- 狀態色的串接：底色 br／bg／bb → 斷法就緒（ready，可能是秘密布林：只餵曲線）蓋成 readyCol →
-- 不可打斷（ni：nil／明文／秘密布林，同樣只餵曲線）蓋成 niCol（沒設是灰 0.529）。回傳 r, g, b（可能是秘密數字：只交給 SetVertexColor）。
--   has          這個專精有沒有斷法（Interrupt.IsReady 的第二個回傳；沒問就傳 nil ⇒ 斷法就緒那段整段跳過）
--   rdr/rdg/rdb  明文「就緒」而 readyCol 沒設時的顏色（玩家施法條傳底色 ＝ 不染；專注目標施法條是黃）
--   chain        曲線串接的保險 { ok = true }：第一次被擋就永久放掉斷法就緒色，保住「不可打斷灰」。兩支各一份
function Core.StateColor(chain, br, bg, bb, ready, has, readyCol, rdr, rdg, rdb, ni, niCol)
    local r, g, b = br, bg, bb
    local tinted = false
    if chain.ok and has then
        if IsSecret(ready) then
            if Eval then
                local ok, rr, gg, b2 = pcall(EvalTriple, ready, readyCol, r, g, b)
                if ok then r, g, b = rr, gg, b2; tinted = true end
            end
        elseif ready then
            r, g, b = C(readyCol, rdr, rdg, rdb)
        end
    end
    if ni ~= nil then
        if IsSecret(ni) then
            if Eval then
                local ok, rr, gg, b2 = pcall(EvalTriple, ni, niCol, r, g, b)
                if ok then
                    r, g, b = rr, gg, b2
                elseif tinted then
                    chain.ok = false
                    r, g, b = EvalTriple(ni, niCol, br, bg, bb)
                end
            end
        elseif ni then
            r, g, b = C(niCol, 0.529, 0.529, 0.529)
        end
    end
    return r, g, b
end

------------------------------------------------------------
-- 施法資訊
------------------------------------------------------------
-- 這個單位在唱什麼（先問施法、沒有才問引導）。沒在唱 ⇒ nil。
-- 回傳 name, texture, notInt, s4, s5, spellID, isChannel, isEmpowered, castID（施法才有）, stages（引導才有）
-- 名字／圖示／notInt／spellID／起訖時間都可能是秘密值：這裡只比 nil、原封回傳；
-- 蓄力旗標可能是秘密布林：只有明文 true 才算（讀不到就當一般引導，顏色照引導色）
function Core.ReadCast(unit)
    local cName, _, cTex, cS4, cS5, _, cCastID, cNotInt, cSpellID = UnitCastingInfo(unit)
    local isCast = cName ~= nil
    local hName, hTex, hS4, hS5, hNotInt, hSpellID, hEmp, hStages
    if not isCast then
        local n, _, tex, s4, s5, _, ni, sid, emp, stages = UnitChannelInfo(unit)
        hName, hTex, hS4, hS5, hNotInt, hSpellID, hEmp, hStages = n, tex, s4, s5, ni, sid, emp, stages
    end
    local isChannel = (not isCast) and (hName ~= nil)
    if not (isCast or isChannel) then return nil end
    if isCast then
        return cName, cTex, cNotInt, cS4, cS5, cSpellID, false, false, cCastID, nil
    end
    local isEmpowered = (hEmp ~= nil and not IsSecret(hEmp) and hEmp) and true or false
    return hName, hTex, hNotInt, hS4, hS5, hSpellID, true, isEmpowered, nil, hStages
end

-- 秘密模式的計時來源：duration 物件（可能帶秘密值，原封轉交給 SetTimerDuration）。這個客戶端沒有對應的 API ⇒ nil
local function CastDuration(unit, isChannel, isEmpowered)
    local dur
    if isChannel then
        if isEmpowered and UnitEmpoweredChannelDuration then
            dur = UnitEmpoweredChannelDuration(unit, true)
        elseif UnitChannelDuration then
            dur = UnitChannelDuration(unit)
        end
    elseif UnitCastingDuration then
        dur = UnitCastingDuration(unit)
    end
    return dur
end
Core.CastDuration = CastDuration

-- 明文總長讀不到（total ≤ 0）時問 duration 物件。⚠ GetTotalDuration() 可能回秘密數字，落地前必檢查。回傳（可能沒變的）總長
function Core.DurationTotal(dur, total)
    if total <= 0 and dur.GetTotalDuration then
        local ok, t = pcall(dur.GetTotalDuration, dur)
        if ok and Plain(t) then return t end
    end
    return total
end

------------------------------------------------------------
-- 條上的刻度線（引導的每一跳、蓄力的分階）：一個宿主一個池（h.markPool），貼圖掛在呼叫端給的那一層
------------------------------------------------------------
local function Mark(h, layer, i)
    local pool = h.markPool
    if not pool then pool = {}; h.markPool = pool end
    local t = pool[i]
    if not t then
        t = NoSnap(layer:CreateTexture(nil, "OVERLAY", nil, 7))
        t:SetTexture(SOLID)
        pool[i] = t
    end
    return t
end

function Core.HideMarks(h, from)
    local pool = h and h.markPool
    if not pool then return end
    for i = from or 1, #pool do pool[i]:Hide() end
end

-- 第 i 條線畫在條上 p（0～1，沿填充方向從起點算）。barW／barH ＝ 填充區的寬高、reversed ＝ 反向填充
function Core.PlaceMark(h, layer, i, p, barW, barH, reversed, r, g, b, a)
    local t = Mark(h, layer, i)
    local x = barW * p
    if reversed then x = barW - x end
    t:ClearAllPoints()
    t:SetSize(ns.P.Pixel(1), barH)
    t:SetPoint("CENTER", layer, "LEFT", x, 0)
    t:SetVertexColor(r, g, b, a)
    t:Show()
end

-- 蓄力分階：回傳 每一階的終點（從開唱算的秒數）, 整段總長（含滿階後的保持時間）。
-- 不是蓄力、階數或哪一階讀不到（秘密值）⇒ 回 nil（整段不畫）
function Core.EmpowerStages(unit, numStages)
    local n = Plain(numStages)
    if not (n and n > 0 and GetUnitEmpowerStageDuration) then return nil end
    local pts, sum = {}, 0
    for i = 1, n do
        local ok, d = pcall(GetUnitEmpowerStageDuration, unit, i - 1)
        d = ok and Plain(d)
        if not d then return nil end
        if d > 0 then
            sum = sum + d / 1000
            pts[#pts + 1] = sum
        end
    end
    return pts, sum + Core.EmpowerHold(unit)
end

-- 蓄力滿階後還能按住多久（秒）。明文起訖時間不含這一段，兩支施法條都要自己加到結束時間上；
-- 讀不到（秘密值、API 不在）回 0。秘密模式不用加：CastDuration 拿的 duration 物件已經含了。
function Core.EmpowerHold(unit)
    if not GetUnitEmpowerHoldAtMaxTime then return 0 end
    local ok, h = pcall(GetUnitEmpowerHoldAtMaxTime, unit)
    h = ok and Plain(h)
    return h and h / 1000 or 0
end

-- 延遲／推條（DELAYED／CHANNEL_UPDATE／EMPOWER_UPDATE）：重讀起訖時間，秘密模式另外拿新的 duration 物件。
-- 回傳 found, s4, s5, dur, isChannel, isEmpowered（後三個只有秘密模式才有）；這個單位已經沒在唱 ⇒ false
function Core.ReadTiming(unit, secret)
    if secret then
        local castName = UnitCastingInfo(unit)
        if castName ~= nil then
            local dur = CastDuration(unit, false, false)
            local _, _, _, a, b = UnitCastingInfo(unit)
            return true, a, b, dur, false, false
        end
        local c1, _, _, c4, c5, _, _, _, c9 = UnitChannelInfo(unit)
        if c1 == nil then return false end
        local isEmpowered = (c9 ~= nil and not IsSecret(c9) and c9) and true or false
        return true, c4, c5, CastDuration(unit, true, isEmpowered), true, isEmpowered
    end
    local castName, _, _, cs4, cs5 = UnitCastingInfo(unit)
    if castName ~= nil then return true, cs4, cs5 end
    local c1, _, _, c4, c5 = UnitChannelInfo(unit)
    if c1 == nil then return false end
    return true, c4, c5
end

------------------------------------------------------------
-- 顯示流程的共同段（熱路徑：不配表、不建 closure）
------------------------------------------------------------
-- 已唱秒數：明文時間軸照開始時間，讀不到就照我們自己開唱的時刻
function Core.Elapsed(st, now)
    if st.tStart then return now - st.tStart end
    return now - (st.localStart or now)
end

-- 秘密模式的 10Hz 計時：這一條該收了嗎（STOP 事件漏掉也會收條）。知道總長 ⇒ 超過總長 0.3 秒；
-- 不知道 ⇒ 這個單位已經不在施法也不在引導
function Core.CastGone(st, unit, elapsed)
    if st.total > 0 then
        return elapsed > st.total + 0.3
    end
    return UnitCastingInfo(unit) == nil and UnitChannelInfo(unit) == nil
end

-- 淡出的一步（OnUpdate）：FADE_TIME 秒內 alpha 1 → 0，到了就叫 hide 收條
function Core.FadeStep(self, st, hide)
    local t = GetTime() - (st.fadeStart or 0)
    if t >= FADE_TIME then
        hide()
    else
        self:SetAlpha(1 - t / FADE_TIME)
    end
end

------------------------------------------------------------
-- 事件與除錯
------------------------------------------------------------
-- 兩條都聽的施法事件（玩家施法條另外聽 UNIT_SPELLCAST_SENT 量延遲）。唯讀
Core.CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_EMPOWER_UPDATE",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

-- castState → 除錯字樣
Core.STATE_NAME = { [1] = "施法", [2] = "引導", [3] = "淡出", [4] = "打斷停留" }
