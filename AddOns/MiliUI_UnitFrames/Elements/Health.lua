------------------------------------------------------------
-- 血條：HealPredictionCalculator 驅動，秘密值直通 C API
--
-- 三條疊加層（治療預估／吸收盾／治療吸收）的結構、材質、演算法、預設顏色
-- **全部照 Cell/RaidFrames/UnitButton.lua 的 Midnight 路徑**，材質檔複製進本插件 Media。
-- 各自的坑寫在下面對應位置，動之前先讀。
------------------------------------------------------------
local _, ns = ...

local Media, Colors = ns.Media, ns.Colors

local UnitHealth, UnitHealthMax = UnitHealth, UnitHealthMax
local UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction
local GetUnitTotalModifiedMaxHealthPercent = GetUnitTotalModifiedMaxHealthPercent

-- 疊加層貼圖統一走 Media（檔案是從 Cell/Media 複製過來的那四張）

local function EnsureCalc(uf)
    if not uf.hpCalc and CreateUnitHealPredictionCalculator then
        -- 血量／吸收盾／治療吸收共用這顆。
        --
        -- ⚠⚠ **一個 clamp 都不要設。** 這裡原本設了 SetMaximumHealthMode 與
        -- SetDamageAbsorbClampMode，結果 `GetHealAbsorbs()` 回垃圾——沒有任何 debuff
        -- 卻把整條血條鋪滿紅條紋。共用的這顆一定要全裸建立：
        -- **clamp 設定會污染同一顆計算器的其他讀取**（血量／吸收盾／治療吸收都靠它）。
        -- 要 clamp 就自己另外開一顆。
        uf.hpCalc = CreateUnitHealPredictionCalculator()
    end
    return uf.hpCalc
end

-- 治療預估**另開一顆**計算器：
-- clamp/overflow 設定不會污染上面那顆共用的（血量／吸收盾／治療吸收都靠它）
local function EnsureHealCalc(uf)
    if not uf.healCalc and CreateUnitHealPredictionCalculator then
        uf.healCalc = CreateUnitHealPredictionCalculator()
    end
    return uf.healCalc
end

-- 疊在血條邊緣的延伸條（治療預估/吸收盾共用）
local function EnsureOverlayBar(f, key, level)
    -- ⚠ 層級每次都要重套，不能只在建立當下設。edb.level 改了（匯入別人的設定檔、
    -- 或未來的遷移）而這幾條還鎖在舊值的話，血條會升到護盾條上面把它蓋掉。
    -- absorbStrip 與 borderFrame 都是每次 build 重設的，只有這幾條原本是例外。
    if f[key] then
        f[key]:SetFrameLevel(level)
        return f[key]
    end
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetFrameLevel(level)
    -- ⚠ 新建的 StatusBar 預設是「顯示中、min0 max1 value1」＝整條滿格。
    -- 沒有人主動 Hide 的話，還沒被賦值就會整片蓋在扣血區上（預覽的治療預估就是
    -- 這樣把扣血區染成另一個顏色的）。建立當下先藏起來，要顯示的人自己 Show。
    bar:Hide()
    f[key] = bar
    return bar
end

------------------------------------------------------------
-- 疊加層的三段取值：秘密值算術要靠 pcall 逃逸，但**函式一定要是現成的**
-- ——這三段落在每次血量更新上，寫成 pcall(function() … end) 等於每個
-- UNIT_HEALTH 都新配三顆 closure。需要的東西一律走參數。
--
-- 各自的坑（順序、多回傳值、clamp）寫在呼叫點上方，動之前先讀那段。
------------------------------------------------------------
-- 溢盾光暈：開關的語意是「換到另一端」。預設在滿血那端（從左到右＝右緣），
-- 條反向時兩邊一起對調，兩張貼圖本來就是左右各一張、方向已經畫好。
-- isClamped 是秘密布林（真實框）或明文 true（預覽示範）
local function ApplyGlow(f, edb, isClamped)
    local glowOn = edb.showOvershield ~= false
    local gR = (edb.overshieldGlowReverse and true or false) ~= ns.FillReversed(edb)
    ns.SetOvershieldGlow(f.overShieldGlow,  glowOn and not gR, isClamped)
    ns.SetOvershieldGlow(f.overShieldGlowR, glowOn and gR,     isClamped)
end

local function ApplyAbsorb(f, edb, calc, unit, maxHP)
    local _, isClamped = calc:GetDamageAbsorbs()
    local total = UnitGetTotalAbsorbs(unit)
    local reverse = edb.absorbReverseFill ~= false     -- 預設反向
    local shown  = reverse and f.shieldbarR or f.shieldbar
    local hidden = reverse and f.shieldbar or f.shieldbarR
    hidden:Hide()
    shown:SetMinMaxValues(0, maxHP)
    shown:SetValue(total)
    shown:Show()
    ApplyGlow(f, edb, isClamped)
end

-- 吸收盾獨立細條（C6）：跟上面那條疊加層互不相干，貼在血條上／下緣外側。
--
-- 疊加層是「蓋在血量上」的讀法，滿血又有大盾時整條白掉、看不出還剩多少血；
-- 細條把盾拆出來單獨一條，血量本身不受影響。兩個可以同時開。
--
-- ⚠ 這條**不吃 `overlaysOK` 那道敵對單位閘**：它只用 `UnitGetTotalAbsorbs`，
-- 那是直接 API，不是會對敵對單位回垃圾的 HealPrediction 計算器。
-- 所以敵人身上的盾也顯示得出來（疊加層做不到的事）。
local function ApplyAbsorbStrip(f, unit, maxHP)
    local total = UnitGetTotalAbsorbs(unit)
    f.absorbStrip:SetMinMaxValues(0, maxHP)
    f.absorbStrip:SetValue(total)
    f.absorbStrip:Show()
end

local function ApplyHealAbsorb(f, calc, maxHP)
    -- ⚠⚠ **一定要先落地成單一變數**。getter 跟 GetDamageAbsorbs 一樣回兩個值
    -- （量, isClamped），而 Lua 在「最後一個參數位置」會把多回傳值全部展開 →
    -- `SetValue(calc:GetHealAbsorbs())` 實際上是 `SetValue(量, isClamped)`，
    -- 第二個參數在 12.x 是**插值模式**，等於餵了一個秘密布林進去 → 整條被鋪滿。
    local healAbsorbs = calc:GetHealAbsorbs()
    f.healAbsorbBar:SetMinMaxValues(0, maxHP)
    f.healAbsorbBar:SetValue(healAbsorbs)
    f.healAbsorbBar:Show()
end

local function ApplyHealPrediction(f, hcalc, unit)
    -- ⚠ clamp **每次更新都要重設**——UnitGetDetailedHealPrediction 會把計算器
    -- 重新灌值，建立時設一次是沒用的。少了 MissingHealth clamp，GetIncomingHeals
    -- 會回沒有上限的量，把整條剩餘血量填滿（那條「沒人補我卻整片白」的假預估）。
    if hcalc.SetIncomingHealClampMode then
        hcalc:SetIncomingHealClampMode(0)              -- 0 = MissingHealth
    end
    if hcalc.SetIncomingHealOverflowPercent then
        hcalc:SetIncomingHealOverflowPercent(1.0)
    end
    UnitGetDetailedHealPrediction(unit, "player", hcalc)
    -- 同上：先落地截斷多回傳值，別直接串進 SetValue
    local incMax = hcalc:GetMaximumHealth()
    local incoming = hcalc:GetIncomingHeals()
    f.incbar:SetMinMaxValues(0, incMax)
    f.incbar:SetValue(incoming)
    f.incbar:Show()
end

-- 疊加層一律「錨在血量前緣、往扣血那側延伸」，超出的部分由 clip 容器裁掉。
-- 從左到右時前緣是填充貼圖的右緣、往右長；反向時是左緣、往左長。
-- ⚠ 只收斂這一行，不要把整段版面收進來：兩個呼叫點的**第二個錨點**本來就不一樣
-- （lossbar 撐到容器另一端的下角、治療預估對齊條高之後給固定寬），硬塞進同一支
-- helper 會改掉它們的行為。這裡統一的是「錨在哪」這個共通決定。
local function AnchorToFillEdge(obj, hpTex, reversed)
    obj:ClearAllPoints()
    if reversed then
        obj:SetPoint("TOPRIGHT", hpTex, "TOPLEFT", 0, 0)
    else
        obj:SetPoint("TOPLEFT", hpTex, "TOPRIGHT", 0, 0)
    end
end

------------------------------------------------------------
-- 斜的前緣（edb.edgeCut，鬥陣特攻的斜格血條；條的形狀是「/」的斜切或斜格才生效）
--
-- 前緣是一條跟斜格同斜率的「/」，殘血那一格是小一號的平行四邊形。做法是**補**、不是切：
--   StatusBar 在「長過去的那一端」讓出 c ＝ K × 條高（FitBar），前緣外面接一塊 c 寬、同材質同色的楔形（EdgeWedge），
--   楔形掛一張斜切端蓋，只留斜邊內側那個三角 ⇒ 填充＋楔形的前緣，頂端在 起點 ＋ c ＋ 值 × (W − c)、底端再往回 c。
--   值 0 時斜邊剛好疊在條起點的斜端上（楔形整個在斜格遮罩外）、值 1 時剛好疊在終點的斜端上 ⇒ **顯示的比例就是血量比例**。
--   ⚠ 不要改回「把填充的前緣切掉一個三角」：那樣斜邊頂端永遠比血量少 c（大框約全長 3%），3% 以下的殘血整條看起來是空的
--     （2026-12-01 驗收時離線出圖抓到的）。
--   從左往右長：楔形在填充右緣外，端蓋用「/」的右端（CAP_FILE.slant[false][2]，右下三角透明 ⇒ 留左上）
--   從右往左長：楔形在填充左緣外，端蓋用「/」的左端（[1]，左上三角透明 ⇒ 留右下）
-- 填充、兩條吸收盾、治療吸收（各自的 StatusBar）都這樣做；楔形的顏色：填充的在 ApplyColors 跟著填充上色（秘密值只傳不讀），
--   疊加層的是它們固定的設定色。
-- 貼著前緣的疊加層：扣血暗化（clip 的貼圖，在填充 StatusBar 底下）不用動——楔形蓋在它上面；治療預估（在填充之上）
--   的近端掛一張反方向的端蓋（從左往右：左端 [1]），斜邊正好跟楔形的斜邊互補、不露縫。它的遠端維持直的（再切就是第三張遮罩）。
-- 只錨定、不讀位置：填充貼圖吃過秘密值，幾何讀不得（同尾端亮點 spark 的做法）。
-- 遮罩建在貼圖自己所在的框上（GetParent），每張貼圖一張、記在 f.edgeCutArt[key] ＝ { tex, mask, on }。
-- ⚠ 一張貼圖最多兩張遮罩：斜格一張（Shapes.Mask）＋ 端蓋一張 ＝ 2（填充本身不掛端蓋，只有斜格那一張）。
-- 冪等：edgeCut 關掉（換樣式）時楔形藏起來、遮罩拿掉，StatusBar 回到鋪滿 clip
------------------------------------------------------------
local function EdgeCutMask(f, key, tex, anchor, leftEnd, cw, on)
    f.edgeCutArt = f.edgeCutArt or {}
    local e = f.edgeCutArt[key]
    if e and (not on or e.tex ~= tex) then
        if e.on then pcall(e.tex.RemoveMaskTexture, e.tex, e.mask) end
        e.on = false
        e.mask:Hide()
        -- 貼圖換了一顆：舊遮罩留在舊的框上藏著，在新貼圖的框上另建（只是關掉 ⇒ tex 是 nil，留著那一筆下次直接掛回去）
        if tex ~= nil and e.tex ~= tex then
            e = nil
            f.edgeCutArt[key] = nil
        end
    end
    if not (on and tex and tex.AddMaskTexture and tex.GetParent and anchor) then return end
    if not e then
        local host = tex:GetParent()
        if not (host and host.CreateMaskTexture) then return end
        e = { tex = tex, mask = host:CreateMaskTexture(), on = false }
        f.edgeCutArt[key] = e
    end
    local m = e.mask
    m:SetTexture(ns.Shapes.CAP_FILE.slant[false][leftEnd and 1 or 2], "CLAMPTOWHITE", "CLAMPTOWHITE")
    m:SetTexCoord(0, 1, 0, 1)           -- 一律不翻（MaskTexture 的 SetTexCoord 翻轉無效，用預先翻好的圖）
    m:ClearAllPoints()
    if leftEnd then
        m:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
        m:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
    else
        m:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 0)
        m:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
    end
    m:SetWidth(cw)
    m:Show()
    if not e.on then
        tex:AddMaskTexture(m)
        e.on = true
    end
end

-- StatusBar 鋪滿 clip，但在「長過去的那一端」讓出 cw（斜的前緣用；cw ＝ 0 ＝ 鋪滿，同 SetAllPoints）。rev ＝ 從右往左長
local function FitBar(sb, clip, rev, cw)
    sb:ClearAllPoints()
    if rev then
        sb:SetPoint("TOPLEFT", clip, "TOPLEFT", cw, 0)
        sb:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", 0, 0)
    else
        sb:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, 0)
        sb:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", -cw, 0)
    end
end

-- 前緣外的楔形（見上面那一節）：建在 sb 自己身上（跟填充貼圖同框、同層；一個在前緣內、一個在前緣外，不重疊）。
-- file ＝ 跟填充同一張材質；顏色由呼叫端上。on ＝ false ⇒ 藏起來、端蓋拿掉。回傳楔形貼圖（關掉時 nil）
local function EdgeWedge(f, key, sb, rev, cw, on, file)
    f.edgeWedges = f.edgeWedges or {}
    local w = f.edgeWedges[key]
    if not (on and sb) then
        if w then w:Hide() end
        EdgeCutMask(f, key, nil, nil, false, 0, false)
        return nil
    end
    if not w or w:GetParent() ~= sb then
        if w then w:Hide() end
        w = Media.NoSnap(sb:CreateTexture(nil, "ARTWORK"))
        f.edgeWedges[key] = w
    end
    w:SetTexture(file)
    w:SetTexCoord(0, 1, 0, 1)
    local tex = sb:GetStatusBarTexture()
    w:ClearAllPoints()
    if rev then
        w:SetPoint("TOPRIGHT", tex, "TOPLEFT", 0, 0)
        w:SetPoint("BOTTOMRIGHT", tex, "BOTTOMLEFT", 0, 0)
    else
        w:SetPoint("TOPLEFT", tex, "TOPRIGHT", 0, 0)
        w:SetPoint("BOTTOMLEFT", tex, "BOTTOMRIGHT", 0, 0)
    end
    w:SetWidth(cw)
    w:Show()
    EdgeCutMask(f, key, w, w, rev, cw, true)
    return w
end

------------------------------------------------------------
-- 最大生命值損失（debuff 把血量上限壓低的那一截）
--
-- 上限被壓低之後 UnitHealthMax 跟著變小，血條以新上限為滿 —— 看起來還是滿血，
-- 玩家完全不知道自己少了一截。暴雪的玩家／目標／隊伍／團隊框都有「暫時最大生命值
-- 損失」條（Blizzard_UnitFrame 的 TempMaxHealthLossMixin），做法是血條寬度縮成
-- (1 − 損失比例)、空出來那段畫暗色。這裡照同一個版面：
--
--   **縮的是 f.clip，不是 f.bar。** 吸收盾、治療吸收、扣血暗化、溢盾光暈、背景
--   全部錨在 clip 上，縮 clip 等於整組跟著縮，一條都不用各自改；只縮 f.bar 的話
--   吸收盾（SetAllPoints clip、從空端長回來）會長進損失段裡。
--   損失段 f.maxLoss 錨在 clip 的遠端外側，clip 一動它自己就跟上。
--
-- 資料：`GetUnitTotalModifiedMaxHealthPercent(unit)`，0～1 的損失比例（暴雪註明
-- 「只畫損失、不畫增加」，把值 Clamp 到 0～1，這裡照做）。12.1 的 API 文件在這支函式上**沒有任何
-- 秘密標記**（對照 UnitHealth 是 SecretReturns），所以它是少數能拿來算版面的血量值。
-- 保險起見照樣驗 IsSecret：哪天改成秘密就退成「不畫」，不會炸在算術上。
--
-- 觸發：UNIT_MAX_HEALTH_MODIFIERS_CHANGED（"maxhploss" 桶，見 Core/Events.lua 為什麼
-- 不看它的 arg1）＋換人。事件 payload 裡其實帶著同一個比例，但文件標了
-- SecretPayloads，一律不讀、當下重問 API。
------------------------------------------------------------
-- 損失段遠端那 1px 分隔線：跟「扣血」的暗化區分開，讀起來是「條在這裡結束」
local MAX_LOSS_DIVIDER_COLOR = { r = 1, g = 1, b = 1, a = 0.8 }
-- 預覽示範用的損失比例（跟吸收盾 12%／治療吸收 8% 一樣只是展示）
local PREVIEW_MAX_LOSS = 0.15

-- clip 框的遠端內縮 f.maxLossW；損失段的顯示跟著同一個值走
local function LayoutClip(f)
    local inset, lost = f.inset or 0, f.maxLossW or 0
    f.clip:ClearAllPoints()
    if f.fillReversed then
        f.clip:SetPoint("TOPLEFT", f, "TOPLEFT", inset + lost, -inset)
        f.clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    else
        f.clip:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
        f.clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(inset + lost), inset)
    end
    if f.maxLoss then f.maxLoss:SetShown(lost > 0) end
end

-- 比例 → 像素寬度。值沒變就不重排（換人每次都會問一次，大多數時候是 0 → 0）。
-- 回傳「版面有沒有動」，實機記錄只記有變化的那幾次
local function SetMaxHealthLoss(f, pct)
    f.maxLossPct = pct
    local lost = 0
    if pct > 0 then
        local w = f.innerW or 0
        lost = ns.P.Scale(w * pct)
        -- 至少留 1px 給血條：clip 寬度歸零的話錨點會退化
        local keep = ns.P.Pixel(1)
        if lost > w - keep then lost = w - keep end
        if lost < 0 then lost = 0 end
    end
    if lost == f.maxLossW then return false end
    f.maxLossW = lost
    LayoutClip(f)
    return true
end

-- 讀比例。回傳明文 0～1；讀不到（沒這支 API／拋錯／秘密值）一律當 0。
-- 原始結果記在 f.maxLossRaw 給 /muf debug 看，「沒畫出來」時分得出是哪一種
local function ReadMaxHealthLoss(f, unit)
    if not GetUnitTotalModifiedMaxHealthPercent then
        f.maxLossRaw = "no-api"
        return 0
    end
    local ok, v = pcall(GetUnitTotalModifiedMaxHealthPercent, unit)
    if not ok then
        f.maxLossRaw = "error"
        return 0
    end
    if ns.IsSecret(v) then
        f.maxLossRaw = "secret"
        return 0
    end
    if type(v) ~= "number" then
        f.maxLossRaw = type(v)
        return 0
    end
    f.maxLossRaw = v
    if v <= 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local function UpdateMaxHealthLoss(uf, f, edb)
    if not edb.showMaxHealthLoss then return false end
    f.maxLossReads = (f.maxLossReads or 0) + 1
    return SetMaxHealthLoss(f, ReadMaxHealthLoss(f, uf.unit))
end

------------------------------------------------------------
-- 實機記錄（/muf maxhp 印出）
--
-- 事件每來一次、或換人時寬度有變就記一行，連同當下情境（副本類型／戰鬥／首領戰／M+）。
-- 為什麼要自己記：debuff 常常在玩家打指令之前就掉了，事後看當下狀態只會是 0；
-- 而「首領戰或 M+ 裡 API 會不會變秘密」正是要驗的事，情境一定要跟著值一起記。
--
-- 存在帳號層 SV（MiliUI_UnitFrames_DB.maxHPLog，跟 charClasses 同層、不進設定檔），
-- /reload 或登出就寫進 WTF，不必截圖。環狀只留最近 MAXHP_LOG_MAX 行。
------------------------------------------------------------
local MAXHP_LOG_MAX = 60

local function LogContext()
    local _, instType = IsInInstance()
    local ctx = instType or "?"
    if InCombatLockdown() then ctx = ctx .. ",戰鬥" end
    if IsEncounterInProgress and IsEncounterInProgress() then ctx = ctx .. ",首領戰" end
    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive
        and C_ChallengeMode.IsChallengeModeActive() then
        ctx = ctx .. ",M+"
    end
    return ctx
end

local function LogMaxHealthLoss(uf, f, src)
    if uf.isPreview then return end
    local db = MiliUI_UnitFrames_DB
    if type(db) ~= "table" then return end
    local log = db.maxHPLog
    if type(log) ~= "table" then log = {}; db.maxHPLog = log end
    -- 記錄本身絕對不能擋到繪製：情境 API 在受限內容裡拋錯就只記「?」
    local okCtx, ctx = pcall(LogContext)
    tinsert(log, ("%s %s(%s) %s raw=%s pct=%.3f 寬=%.1f/%.1f [%s]"):format(
        date("%m-%d %H:%M:%S"), uf.baseUnit or "?", uf.unit or "?", src,
        tostring(f.maxLossRaw), f.maxLossPct or 0, f.maxLossW or 0, f.innerW or 0,
        okCtx and ctx or "?"))
    while #log > MAXHP_LOG_MAX do tremove(log, 1) end
end

local function Build(uf, edb)
    local f = uf.elements.hpbar or ns.CreateElementBase(uf, "hpbar", "Frame", "BackdropTemplate")
    ns.ApplyElementBase(uf, f, edb)
    -- 露出框外那截也要接 ping，見 ArmPingReceiver
    ns.ArmPingReceiver(uf, f, uf.unitKey == "player" and "player-resource" or "unit")

    local texture = Media.BarTexture(ns.db.global.barTexture)
    -- 形狀（斜切／膠囊／分格，Core/Shapes.lua）：矩形的 1px 邊框改成墊在底下的襯底（分格不畫），內容不內縮（鋪滿元件矩形，
    -- 襯底每邊外擴 1 實體像素露出來當邊框）。內縮的話上下邊會變成 2px、斜邊／圓頭卻沒有邊。
    -- 粗外框（outline > 0，新粗獷）同理：矩形條也改畫外擴的襯底、藏掉 backdrop 的邊（ownBorder）
    local shaped = ns.Shapes.IsShaped(edb.shape)
    local ownBorder = ns.Shapes.OwnsBorder(edb)
    -- 內縮量必須等於邊框「實際畫出來」的厚度，見 Media.BorderInset 的說明
    local inset = (edb.border ~= false and not ownBorder) and Media.BorderInset() or 0

    -- 內容一律裝在內縮的 clip 框裡：治療預估/吸收盾往右延伸時被 clip 框裁掉，
    -- 永遠蓋不到外圈 1px 邊框（不然血沒滿時右邊框會被 overlay 吃掉）
    if not f.clip then
        f.clip = CreateFrame("Frame", nil, f)
        f.clip:SetClipsChildren(true)
    end
    -- clip 的錨點由 LayoutClip 設（遠端要扣掉最大生命值損失那一截），下面填充方向
    -- 與內容寬度都算好之後才呼叫
    f.clip:SetFrameLevel(edb.level or 4)

    -- 背景兩種擺法：
    --   沒設 bgLevel → 貼在 clip 框自己的 BACKGROUND 層（同一框內，保證在填充之下）
    --   有設 bgLevel → 獨立 bgFrame 放在該層，可做「前景 > 3D 頭像 > 背景」三明治
    -- ⚠ 不能一律用獨立框再把層級設成跟血條相同：同層繪製順序不保證，
    --   後建立的背景框會蓋在填充上、不透明底色直接吃掉血條（實測踩到）
    if not f.bgInClip then
        f.bgInClip = Media.NoSnap(f.clip:CreateTexture(nil, "BACKGROUND"))
        f.bgInClip:SetAllPoints(f.clip)
    end
    if not f.bgFrame then
        f.bgFrame = CreateFrame("Frame", nil, f)
        f.bgSeparate = Media.NoSnap(f.bgFrame:CreateTexture(nil, "BACKGROUND"))
        f.bgSeparate:SetAllPoints(f.bgFrame)
    end
    f.bgFrame:ClearAllPoints()
    f.bgFrame:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.bgFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    if edb.bgLevel then
        f.bgFrame:SetFrameLevel(edb.bgLevel)
        f.bgFrame:Show()
        f.bgInClip:Hide()
        f.bg = f.bgSeparate
    else
        f.bgFrame:Hide()
        f.bgInClip:Show()
        f.bg = f.bgInClip
    end
    f.bg:SetTexture(texture)

    if not f.bar then
        f.bar = CreateFrame("StatusBar", nil, f.clip)
    end
    -- 錨點每次重設：斜的前緣（edgeCut）讓出長過去那一端的 c，關掉時回到鋪滿 clip（FitBar，cutW 在下面算）
    f.bar:SetStatusBarTexture(texture)
    Media.NoSnap(f.bar)      -- 填充跟邊框相接：關像素貼齊（Media.NoSnap）
    f.bar:SetFrameLevel(edb.level or 4)
    -- 填充方向。⚠ 下面所有「貼著血量前緣」或「從條的某一端長」的疊加層都要跟著翻，
    -- 漏一個就會長在錯的那端：扣血暗化、治療預估、兩條吸收盾、治療吸收、
    -- 溢盾光暈（在 ApplyAbsorb）、吸收盾獨立細條
    local reversed = ns.FillReversed(edb)
    f.bar:SetReverseFill(reversed)
    -- 仇恨提醒的閃爍動畫掛在 f.bar 上（Elements/HealthThreat.lua）
    ns.HealthThreat.Build(uf, f, edb)

    EnsureCalc(uf)

    -- 用「對齊後」的外框尺寸算內容區，才跟 ApplyElementBase 實際設下去的一致
    local innerW = ns.P.Scale(edb.w or 10) - inset * 2
    local innerH = ns.P.Scale(edb.h or 10) - inset * 2
    local hpTex = f.bar:GetStatusBarTexture()
    -- 斜的前緣（edgeCut，見 EdgeWedge 那一節）：c ＝ K × 條高（內容高；形狀條不內縮 ⇒ 就是條高）。
    -- 只對斜格生效：矩形或圓頭的條滿血時楔形的三角補不滿終點那一端；斜切條本身就掛兩張端蓋，楔形再加一張就是三張
    local edgeCut = edb.edgeCut == true and ns.Shapes.Normalize(edb.shape) == "pips"
    local cutW = edgeCut and ns.Shapes.SLANT_K * innerH or 0
    FitBar(f.bar, f.clip, reversed, cutW)

    ------------------------------------------------------------
    -- 最大生命值損失段：錨在 clip 遠端的**外側**，所以掛在 f 上不掛 clip
    -- （掛進 clip 會被自己裁掉）。層級跟 clip 相同：兩者不重疊，而三明治版面裡
    -- 這段要壓在 3D 頭像之上、不透出模型。
    -- 寬度、inset、方向都存在 f 上，事件來時 SetMaxHealthLoss 只需要比例。
    ------------------------------------------------------------
    f.inset, f.innerW, f.fillReversed = inset, innerW, reversed
    if edb.showMaxHealthLoss then
        local m = f.maxLoss
        if not m then
            m = CreateFrame("Frame", nil, f)
            m.fill = Media.NoSnap(m:CreateTexture(nil, "ARTWORK"))
            m.fill:SetAllPoints(m)
            m.fill:SetTexture(Media.WHITE8X8)
            m.divider = Media.NoSnap(m:CreateTexture(nil, "OVERLAY"))
            m.divider:SetTexture(Media.WHITE8X8)
            m:Hide()
            f.maxLoss = m
        end
        m:SetFrameLevel(edb.level or 4)
        m:ClearAllPoints()
        m.divider:ClearAllPoints()
        if reversed then
            m:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
            m:SetPoint("BOTTOMRIGHT", f.clip, "BOTTOMLEFT", 0, 0)
            m.divider:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, 0)
            m.divider:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 0, 0)
        else
            m:SetPoint("TOPLEFT", f.clip, "TOPRIGHT", 0, 0)
            m:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
            m.divider:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
            m.divider:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 0, 0)
        end
        m.divider:SetWidth(ns.P.Pixel(1))
        local c = edb.maxHealthLossColor or { r = 0.4, g = 0.05, b = 0.05, a = 1 }
        m.fill:SetVertexColor(c.r, c.g, c.b, c.a or 1)
        local dc = MAX_LOSS_DIVIDER_COLOR
        m.divider:SetVertexColor(dc.r, dc.g, dc.b, dc.a)
        -- 寬度／方向可能剛改過：用上次讀到的比例重算一次（換人的全量重畫緊接著會重讀）
        f.maxLossW = nil
        SetMaxHealthLoss(f, f.maxLossPct or 0)
    else
        f.maxLossPct, f.maxLossW = 0, 0
        LayoutClip(f)
    end

    -- 扣血暗化層：從填充前緣鋪到條的另一端的半透明黑（貼在 clip 框上，位於頭像之上、
    -- overlay 條之下）。三明治版面裡 3D 模型太搶眼，沒這層「模型」和「模型＋40% 職業色」
    -- 幾乎看不出差別；蓋暗扣血區之後分界才明顯
    if not f.loss then
        f.loss = Media.NoSnap(f.clip:CreateTexture(nil, "ARTWORK"))
        f.loss:SetTexture(Media.WHITE8X8)
    end
    local lossA = edb.lossAlpha or 0
    if lossA > 0 then
        -- 斜的前緣不用動它：它是 clip 的貼圖、在填充 StatusBar 底下，楔形蓋在它上面（見 EdgeWedge 那一節）
        AnchorToFillEdge(f.loss, hpTex, reversed)
        if reversed then
            f.loss:SetPoint("BOTTOMLEFT", f.clip, "BOTTOMLEFT", 0, 0)
        else
            f.loss:SetPoint("BOTTOMRIGHT", f.clip, "BOTTOMRIGHT", 0, 0)
        end
        local lc = edb.lossColor or { r = 0, g = 0, b = 0 }
        f.loss:SetVertexColor(lc.r or 0, lc.g or 0, lc.b or 0, lossA)
        f.loss:Show()
    else
        f.loss:Hide()
    end

    ------------------------------------------------------------
    -- 空格上緣亮線（edb.pipRim ＝ alpha，鬥陣特攻的斜格血條；沒設或 ≤ 0 ＝ 不畫）
    --
    -- clip 上一張白色貼圖，貼 clip 的上緣、高 1 實體像素（P.Pixel(1)），加進下面形狀的 targets ⇒ 跟著斜格遮罩切成一格一格。
    -- 疊層：ARTWORK sublevel 1 ＝ 底色（BACKGROUND）與扣血暗化（f.loss，同框 ARTWORK 0）之上、填充（f.bar 是 clip 的子框，
    -- 畫在 clip 所有貼圖上面）之下 ⇒ 只有空格看得到。計畫原本寫 BACKGROUND 1，但那樣會被扣血暗化（玩家框預設 0.9 黑）
    -- 蓋掉、空格的亮線幾乎看不見。底色要在 clip 裡（樣式給 bgLevel ＝ false），獨立底色框的話亮線照樣在、只是蓋在底色框上
    ------------------------------------------------------------
    local rimA = tonumber(edb.pipRim) or 0
    if rimA > 0 then
        if not f.pipRim then
            f.pipRim = Media.NoSnap(f.clip:CreateTexture(nil, "ARTWORK", nil, 1))
            f.pipRim:SetTexture(Media.WHITE8X8)
        end
        local rim = f.pipRim
        rim:ClearAllPoints()
        rim:SetPoint("TOPLEFT", f.clip, "TOPLEFT", 0, 0)
        rim:SetPoint("TOPRIGHT", f.clip, "TOPRIGHT", 0, 0)
        rim:SetHeight(ns.P.Pixel(1))
        rim:SetVertexColor(1, 1, 1, math.min(1, rimA))
        rim:Show()
    elseif f.pipRim then
        f.pipRim:Hide()
    end

    ------------------------------------------------------------
    -- 三條疊加層（治療預估／吸收盾／治療吸收）的結構、材質與方向
    --
    -- 吸收盾有兩條，一次只顯示一條：
    --   shieldbar   跟血量同向，從條的起點蓋在血量上
    --   shieldbarR  跟血量反向，從條的**空的那一端**長回來 —— 讀起來像「額外的血」，預設用這條
    -- （從左到右時就是「左端往右」與「右端往左」；條反向時兩者的實際方向一起對調）
    -- 兩條都 SetAllPoints 整條血條（不是錨在血量前緣），值直接餵未裁切的總吸收量。
    -- 溢盾光暈是獨立貼圖，貼在條的左右邊緣，靠 isClamped 秘密布林驅動。
    ------------------------------------------------------------
    local shieldC = edb.absorbColor or { r = 1, g = 1, b = 1, a = 0.4 }
    if edb.showAbsorb then
        for _, key in ipairs({ "shieldbar", "shieldbarR" }) do
            local sb = EnsureOverlayBar(f.clip, key, (edb.level or 4) + 1)
            f[key] = sb          -- ⚠ EnsureOverlayBar 存在 f.clip 上，這裡要掛回 f
            -- 斜的前緣：長過去那一端讓出 cutW（楔形補在前緣外，見 EdgeWedge 那一節）；沒開 ＝ 鋪滿 clip
            FitBar(sb, f.clip, (key == "shieldbarR") ~= reversed, cutW)
            sb:SetStatusBarTexture(Media.SHIELD_TEXTURE)
            Media.NoSnap(sb)
            sb:SetReverseFill((key == "shieldbarR") ~= reversed)
            sb:SetStatusBarColor(shieldC.r, shieldC.g, shieldC.b, shieldC.a or 0.4)
            sb:Hide()
        end
    else
        if f.shieldbar then f.shieldbar:Hide() end
        if f.shieldbarR then f.shieldbarR:Hide() end
    end

    -- 溢盾光暈（overshield / overshield_reversed 兩張）：4px / 8px 寬的邊緣貼圖
    -- ⚠ 光暈要自己一個容器，不能直接當 f.clip 的貼圖。護盾條是 f.clip 底下的
    -- **frame**（level+1），而 frame 永遠畫在父層的貼圖之上、跟 draw layer 無關 ⇒
    -- 光暈會被護盾條整個蓋掉。而「溢盾」的前提就是一定有盾（預設的反向填充還剛好
    -- 從同一邊長過來），等於這個光暈永遠看不見。
    if not f.overShieldGlow then
        local gf = CreateFrame("Frame", nil, f.clip)
        gf:SetAllPoints(f.clip)
        f.overShieldFrame  = gf
        f.overShieldGlow   = gf:CreateTexture(nil, "OVERLAY")
        f.overShieldGlowR  = gf:CreateTexture(nil, "OVERLAY")
    end
    f.overShieldFrame:SetFrameLevel((edb.level or 4) + 2)   -- 護盾條是 +1，要壓在它上面
    f.overShieldGlow:SetTexture(Media.OVERSHIELD_TEXTURE)
    f.overShieldGlow:ClearAllPoints()
    f.overShieldGlow:SetPoint("TOPRIGHT", f.clip, "TOPRIGHT", 0, 0)
    f.overShieldGlow:SetPoint("BOTTOMRIGHT", f.clip, "BOTTOMRIGHT", 0, 0)
    f.overShieldGlow:SetWidth(ns.P.Scale(4))
    f.overShieldGlowR:SetTexture(Media.OVERSHIELD_R_TEXTURE)
    f.overShieldGlowR:ClearAllPoints()
    f.overShieldGlowR:SetPoint("TOPLEFT", f.clip, "TOPLEFT", 0, 0)
    f.overShieldGlowR:SetPoint("BOTTOMLEFT", f.clip, "BOTTOMLEFT", 0, 0)
    f.overShieldGlowR:SetWidth(ns.P.Scale(8))
    local ogc = edb.overshieldColor or { r = 1, g = 1, b = 1, a = 1 }
    f.overShieldGlow:SetVertexColor(ogc.r, ogc.g, ogc.b, ogc.a or 1)
    f.overShieldGlowR:SetVertexColor(ogc.r, ogc.g, ogc.b, ogc.a or 1)
    f.overShieldGlow:Hide()
    f.overShieldGlowR:Hide()

    -- 治療吸收：跟血量反向填充、蓋在最上層（預設紅 1/0.1/0.1）
    if edb.showHealAbsorb then
        local hab = EnsureOverlayBar(f.clip, "healAbsorbBar", (edb.level or 4) + 3)
        f.healAbsorbBar = hab
        FitBar(hab, f.clip, not reversed, cutW)      -- 同吸收盾（斜的前緣讓出 cutW）
        hab:SetReverseFill(not reversed)
        hab:SetStatusBarTexture(Media.SHIELD_TEXTURE)
        Media.NoSnap(hab)
        local c = edb.healAbsorbColor or { r = 1, g = 0.1, b = 0.1, a = 1 }
        hab:SetStatusBarColor(c.r, c.g, c.b, c.a or 1)
    elseif f.healAbsorbBar then
        f.healAbsorbBar:Hide()
    end

    -- 治療預估：錨在血量前緣往扣血那側長（用血條材質不用條紋）。
    -- 反向時它自己也要反向填充，值才會從貼著前緣的那一端長出去
    if edb.showHealPrediction then
        local ib = EnsureOverlayBar(f.clip, "incbar", (edb.level or 4) + 2)
        f.incbar = ib
        -- 斜的前緣：近端照舊貼填充貼圖的前緣，下面掛一張反方向的端蓋、跟楔形的斜邊互補（見 EdgeWedge 那一節）。
        -- 遠端（它自己的前緣）維持直的：再切就是第三張遮罩
        AnchorToFillEdge(ib, hpTex, reversed)
        if reversed then
            ib:SetPoint("BOTTOMRIGHT", hpTex, "BOTTOMLEFT", 0, 0)
        else
            ib:SetPoint("BOTTOMLEFT", hpTex, "BOTTOMRIGHT", 0, 0)
        end
        ib:SetWidth(innerW)
        ib:SetReverseFill(reversed)
        ib:SetStatusBarTexture(texture)
        Media.NoSnap(ib)
    elseif f.incbar then
        f.incbar:Hide()
    end

    ------------------------------------------------------------
    -- 吸收盾獨立細條（C6）
    --
    -- ⚠ 掛在 `f` 上而**不是** `f.clip`：clip 框會把伸出去的部分裁掉，
    --   細條整條都在血條外面，掛進 clip 等於完全看不見。
    -- 不畫底軌：沒盾的時候 StatusBar 值為 0 就是空的，自然隱形
    --   （畫了底軌反而變成一條永遠存在的空槽）。
    ------------------------------------------------------------
    local stripPos = edb.absorbBarPosition or "none"
    if stripPos == "above" or stripPos == "below" then
        if not f.absorbStrip then
            f.absorbStrip = CreateFrame("StatusBar", nil, f)
            f.absorbStrip:Hide()
        end
        local sb = f.absorbStrip
        sb:SetFrameLevel((edb.level or 4) + 1)
        sb:SetStatusBarTexture(texture)
        Media.NoSnap(sb)
        sb:SetReverseFill(reversed)          -- 跟血條同向，上下兩條讀起來才是同一把尺
        sb:SetHeight(ns.P.Scale(edb.absorbBarHeight or 4))
        local gap = ns.P.Scale(edb.absorbBarGap or 1)
        sb:ClearAllPoints()
        if stripPos == "above" then
            sb:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, gap)
            sb:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, gap)
        else
            sb:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -gap)
            sb:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -gap)
        end
        local sc = edb.absorbBarColor or { r = 0.6, g = 0.85, b = 1, a = 1 }
        sb:SetStatusBarColor(sc.r, sc.g, sc.b, sc.a or 1)
    elseif f.absorbStrip then
        f.absorbStrip:Hide()
    end

    -- 刻度線（edb.ticks＝把條切成幾格，預設 0 不畫）：固定位置的 1px 直線，跟血量無關、不碰秘密值。
    -- 層級同邊框（元件 +1）：壓在填充上、文字（覆蓋層）之下。線寬走 P.Pixel、貼圖關像素貼齊
    local segs = math.floor(tonumber(edb.ticks) or 0)
    if segs >= 2 then
        if not f.tickFrame then
            f.tickFrame = CreateFrame("Frame", nil, f)
            f.tickFrame:SetAllPoints(f)
            f.ticks = {}
        end
        f.tickFrame:SetFrameLevel((edb.level or 4) + 1)
        local barW = ns.P.Scale(edb.w or 10)
        local px = ns.P.Pixel(1)
        for i = 1, segs - 1 do
            local t = f.ticks[i]
            if not t then
                t = Media.NoSnap(f.tickFrame:CreateTexture(nil, "OVERLAY"))
                t:SetColorTexture(0, 0, 0, 0.75)
                f.ticks[i] = t
            end
            t:SetWidth(px)
            t:ClearAllPoints()
            t:SetPoint("TOP", f, "TOPLEFT", barW * i / segs, -inset)
            t:SetPoint("BOTTOM", f, "BOTTOMLEFT", barW * i / segs, inset)
            t:Show()
        end
        for i = segs, #f.ticks do f.ticks[i]:Hide() end
        f.tickFrame:Show()
    elseif f.tickFrame then
        f.tickFrame:Hide()
    end

    ------------------------------------------------------------
    -- 尾端亮點（edb.spark，霓虹樣式）：填充的遠端一條白色亮線＋外面一圈柔光，填充上緣再一條 1 實體像素的白線。
    -- 全部錨在填充貼圖（GetStatusBarTexture）上：血量是秘密值也跟得上（只錨定、不讀位置），反向填充換到左緣。
    --   亮線：1 單位寬、白、上下貼齊填充，貼在遠端內側（從左往右填＝右緣）
    --   柔光：3 單位寬、白 alpha 0.5，中心對齊亮線；shape-shadow-soft.png 只取正中那一列（tc 上下都 0.5）＝ 左右淡出的橫向剖面
    --   上緣線：1 實體像素（P.Pixel）、白 alpha 0.45，從填充的左上角拉到右上角
    -- 畫在 f.bar 自己的 OVERLAY（填充與漸染疊層在 ARTWORK 之上）⇒ 形狀遮罩照樣掛得到（下面 Shapes.Regions(f.bar) 會掃到）、
    -- 超出距離的暗色層（Core/Visibility.lua，血條 ＋3）也蓋得到；在 clip 裡，滿血時伸出遠端的那半截柔光被裁掉
    ------------------------------------------------------------
    if edb.spark then
        if not f.spark then
            f.sparkGlow = Media.NoSnap(f.bar:CreateTexture(nil, "OVERLAY", nil, 1))
            f.sparkGlow:SetTexture(ns.Shapes.SHADOW_FILE)
            f.sparkGlow:SetTexCoord(0, 1, 0.5, 0.5)
            f.spark = Media.NoSnap(f.bar:CreateTexture(nil, "OVERLAY", nil, 2))
            f.spark:SetTexture(Media.WHITE8X8)
            f.sparkLine = Media.NoSnap(f.bar:CreateTexture(nil, "OVERLAY", nil, 3))
            f.sparkLine:SetTexture(Media.WHITE8X8)
        end
        local edge = reversed and "LEFT" or "RIGHT"
        local sp = f.spark
        sp:ClearAllPoints()
        sp:SetPoint("TOP" .. edge, hpTex, "TOP" .. edge, 0, 0)
        sp:SetPoint("BOTTOM" .. edge, hpTex, "BOTTOM" .. edge, 0, 0)
        sp:SetWidth(ns.P.Scale(1))
        sp:SetVertexColor(1, 1, 1, 1)
        local gl = f.sparkGlow
        gl:ClearAllPoints()
        gl:SetPoint("TOP", sp, "TOP", 0, 0)
        gl:SetPoint("BOTTOM", sp, "BOTTOM", 0, 0)
        gl:SetWidth(ns.P.Scale(3))
        gl:SetVertexColor(1, 1, 1, 0.5)
        local ln = f.sparkLine
        ln:ClearAllPoints()
        ln:SetPoint("TOPLEFT", hpTex, "TOPLEFT", 0, 0)
        ln:SetPoint("TOPRIGHT", hpTex, "TOPRIGHT", 0, 0)
        ln:SetHeight(ns.P.Pixel(1))
        ln:SetVertexColor(1, 1, 1, 0.45)
        sp:Show(); gl:Show(); ln:Show()
    elseif f.spark then
        f.spark:Hide(); f.sparkGlow:Hide(); f.sparkLine:Hide()
    end

    -- 邊框層級 = 元件層級 +1；邊框 1px 在外緣、bar/overlay 都內縮 1px，
    -- 彼此不重疊，所以不需要墊高到 overlay 之上。有形狀或粗外框的條不畫矩形邊框（改畫襯底，見下面）
    if edb.border ~= false and not ownBorder then
        if not f.borderFrame then
            f.borderFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.borderFrame:SetAllPoints(f)
        end
        f.borderFrame:SetFrameLevel((edb.level or 4) + 1)
        Media.ApplyBorder(f.borderFrame, edb.borderColor)
        f.borderFrame:Show()
    elseif f.borderFrame then
        f.borderFrame:Hide()
    end

    ------------------------------------------------------------
    -- 斜的前緣（edgeCut，見 EdgeWedge 那一節）：填充、兩條吸收盾、治療吸收各接一塊楔形；治療預估的近端掛反方向的端蓋。
    -- 要排在下面收形狀 targets 之前：楔形也要跟著斜格切（填充的楔形在 f.bar 上，Shapes.Regions 會收到；
    -- 疊加層的楔形在各自的 StatusBar 上，下面明列）。長的方向：填充與 shieldbar 照 reversed，shieldbarR 與治療吸收反過來
    -- （見上面建它們的那幾段）。不寫成 `x and reversed or not reversed`：reversed 是 false 時會掉到 or 後面（and/or 地雷）
    ------------------------------------------------------------
    local wedges = {}
    f.fillWedge = EdgeWedge(f, "wedge:fill", f.bar, reversed, cutW, edgeCut, texture)
    for _, key in ipairs({ "shieldbar", "shieldbarR", "healAbsorbBar" }) do
        local sb = f[key]
        local rev, shown, c
        if key == "shieldbar" then rev = reversed else rev = not reversed end
        if key == "healAbsorbBar" then
            shown = edb.showHealAbsorb
            c = edb.healAbsorbColor or { r = 1, g = 0.1, b = 0.1, a = 1 }
        else
            shown = edb.showAbsorb
            c = shieldC
        end
        local w = EdgeWedge(f, "wedge:" .. key, sb, rev, cutW, (edgeCut and shown and sb) and true or false,
                            Media.SHIELD_TEXTURE)
        if w then
            w:SetVertexColor(c.r, c.g, c.b, c.a or 1)
            wedges[#wedges + 1] = w
        end
    end
    if f.incbar then
        EdgeCutMask(f, "incbar", f.incbar:GetStatusBarTexture(), f.incbar, not reversed, cutW,
                    (edgeCut and edb.showHealPrediction) and true or false)
    end

    ------------------------------------------------------------
    -- 形狀（Core/Shapes.lua）：條矩形裡畫的**每一張**貼圖都掛端蓋，漏一張缺血那段就露方角。
    -- 各張在不同的框上（clip、獨立底色框、各個 StatusBar、溢盾光暈框、最大生命值損失段、刻度線框），
    -- Shapes.Mask 照每張貼圖的 GetParent 各建一組遮罩。f.bar 用 Shapes.Regions 整個掃：填充貼圖＋漸染材質的疊層
    -- （Libs/MiliUIMedia.lua 的 MM.OmbrePaint，掛在條自己身上；第一次上色才建，見 ApplyColors 的補掛）。
    -- 刻度線照樣掛（線的兩端落在斜邊／圓頭外面就被裁掉）。襯底與陰影畫在元件框底下的子框，不在 clip 裡（會被裁掉）。
    -- 分格（shape "segments"）同一份清單：每張貼圖掛同一張 REPEAT 遮罩，格距整條挖空（含底色 ⇒ 透出底下的面板）。
    -- 矩形條也跑一次：剛從斜切換回矩形時把遮罩拿掉、襯底藏起來（粗外框與硬陰影矩形條也有）
    ------------------------------------------------------------
    -- 斜格（shape "pips"）：同一份清單掛一張整張遮罩（Shapes.ApplyBar 給了 w，照寬高比挑檔）；空格亮線（pipRim）一起切
    local targets = { f.bgInClip, f.bgSeparate, f.loss, f.overShieldGlow, f.overShieldGlowR }
    if f.pipRim then targets[#targets + 1] = f.pipRim end
    ns.Shapes.Regions(f.bar, targets)
    for _, key in ipairs({ "shieldbar", "shieldbarR", "healAbsorbBar", "incbar" }) do
        local sb = f[key]
        if sb then targets[#targets + 1] = sb:GetStatusBarTexture() end
    end
    for _, w in ipairs(wedges) do targets[#targets + 1] = w end
    if f.maxLoss then
        targets[#targets + 1] = f.maxLoss.fill
        targets[#targets + 1] = f.maxLoss.divider
    end
    for _, t in ipairs(f.ticks or {}) do targets[#targets + 1] = t end
    -- 底色在獨立框（bgLevel）時，0 層的條退回畫在那個框上；clip 會裁掉外擴的襯底，不能當宿主。
    -- uf：外框色 outlineColor "unit"（襯底跟著血條填充色）要登記進這個框的單位色
    ns.Shapes.ApplyBar(f, edb, targets, edb.bgLevel and f.bgFrame or nil, uf)
    -- 漸染疊層要等第一次上色才建：記一下，ApplyColors 上完色補掛一次
    f.shapeOmbrePending = shaped and Media.IsOmbre() or nil

    -- 吸收盾獨立細條在條的上／下緣外側，不在條的矩形裡：照它自己的矩形套同一個形狀（跟條等寬 ⇒ 分格的節距也一樣）
    if f.absorbStrip then
        f.absorbStripArt = f.absorbStripArt or {}
        ns.Shapes.Mask(f.absorbStripArt, f.absorbStrip, shaped and edb.shape or "rect", ns.Shapes.BarFlip(edb),
                       { f.absorbStrip:GetStatusBarTexture() }, ns.P.Scale(edb.absorbBarHeight or 4),
                       ns.P.Scale(edb.w or 10), edb.segments)
    end

    f:Show()
end

local function ApplyColors(uf, f, edb)
    -- 上色：cache.frachp 是明文，colormethod 全明文運算
    local frac = uf.cache.frachp
    local r, g, b, a = Colors.Get(edb.colorMethod, uf, edb, frac, "barColor", "barAlpha")
    -- 閾值上色蓋在最後：不管上面選的是哪一種，血量低於門檻就換成門檻色。
    -- 只套在血條前景 —— 背景／能量條／施法條跟著變只會讓畫面更吵。
    r, g, b, a = Colors.Threshold(uf, edb, r, g, b, a)
    -- 用貼圖的 SetVertexColor 而不是 SetStatusBarColor：職業色可能是秘密分量
    -- （C_ClassColor 管道），貼圖 API 吃秘密值
    local tex = f.bar:GetStatusBarTexture()
    if f.threatActive then
        -- 仇恨提醒比血量門檻更急，蓋在它上面。透明度用警示色自己的 ——
        -- 玩家框的填充預設只有 0.5（要透出 3D 頭像），沿用的話紅色會被模型吃掉一半
        local tc = edb.threatColor or { r = 1, g = 0.1, b = 0.1, a = 0.8 }
        tex:SetVertexColor(tc.r, tc.g, tc.b, tc.a or 0.8)
        if f.fillWedge then f.fillWedge:SetVertexColor(tc.r, tc.g, tc.b, tc.a or 0.8) end
        -- 登記了「跟著血條」的貼圖（框的裝飾 color "unit"、霓虹面板的外框與光暈、outlineColor "unit" 的外框、緞帶底板，
        -- Core/Shapes.lua 的單位色登記）跟著填充**實際上的**色走。沒有登記也要叫：色要記下來，之後才建的貼圖沿用
        ns.Shapes.TintUnitDecor(uf, tc.r, tc.g, tc.b)
    else
        Media.PaintBar(tex, r, g, b, a)      -- 選了漸染材質就畫雙色漸層，否則就是 SetVertexColor
        -- 斜的前緣的楔形（EdgeWedge）：同一組色、純色（漸染材質時前緣那一小塊是起點色，不跟漸層）
        if f.fillWedge then f.fillWedge:SetVertexColor(r, g, b, a) end
        -- 同上：同一組 r,g,b（可能是秘密值，只傳不讀），不另外算一次
        ns.Shapes.TintUnitDecor(uf, r, g, b)
    end
    -- 有形狀的條＋漸染材質：疊層是剛剛那次 PaintBar 才建的，補掛端蓋（Build 之後只做一次）
    if f.shapeOmbrePending then
        f.shapeOmbrePending = nil
        ns.Shapes.Extend(f.shapeArt, ns.Shapes.Regions(f.bar))
    end
    -- 治療預估：預設白色 25% 的「幽靈層」——壓在暗化層上呈淡亮灰，跟真實血量（職業色）
    -- 一眼可分；跟血條同色的話會像血條淡淡延伸，扣血區就看不出是扣的（實測被嫌）。
    -- healPredictionFollowBar = true 可切回跟隨血條色（跟的是原本的色，不跟仇恨紅）
    if edb.showHealPrediction and f.incbar then
        if edb.healPredictionFollowBar == true then
            f.incbar:GetStatusBarTexture():SetVertexColor(r, g, b, edb.healPredictionAlpha or 0.35)
        else
            local c = edb.healPredictionColor or { r = 1, g = 1, b = 1, a = 0.25 }
            f.incbar:GetStatusBarTexture():SetVertexColor(c.r, c.g, c.b, c.a or 0.25)
        end
    end
    r, g, b, a = Colors.Get(edb.bgColorMethod, uf, edb, frac, "bgColor", "bgAlpha")
    f.bg:SetVertexColor(r, g, b, a)
end

local function Update(uf, edb, bucket)
    local f = uf.elements.hpbar
    if not f then return end

    -- 仇恨事件只換顏色與閃爍，血量不必重讀（計算器那段是整支最貴的部分）
    -- 狀態沒變就連顏色都不用重套：脫戰／換專精的保險會把**每個**框都推一次，
    -- 而除了玩家框，其他框根本沒開這個功能
    if bucket == "threat" then
        -- 計數給 /muf debug：戰鬥中這個數字不動 ＝ 仇恨事件根本沒進來
        f.threatBucketN = (f.threatBucketN or 0) + 1
        local was = f.threatActive
        if ns.HealthThreat.Update(uf, f, edb) ~= was then
            ApplyColors(uf, f, edb)
        end
        return
    end
    -- 最大生命值損失的事件只動版面，血量與顏色不必重讀。
    -- 上限被壓低時 UNIT_MAXHEALTH 另外會來，血條的值由 health 桶那一波負責
    if bucket == "maxhploss" then
        f.maxLossEvents = (f.maxLossEvents or 0) + 1
        if not uf.isPreview then
            UpdateMaxHealthLoss(uf, f, edb)
            LogMaxHealthLoss(uf, f, edb.showMaxHealthLoss and "事件" or "事件(開關關)")
        end
        return
    end
    -- health／info 桶沿用上次的仇恨狀態：它們一秒來很多次，而仇恨不會因為掉血改變。
    -- 其餘（換人、陣營／隊伍、生死）都可能改變「該不該亮」，順手重算
    if bucket ~= "health" and bucket ~= "info" then
        ns.HealthThreat.Update(uf, f, edb)
    end

    local unit = uf.unit

    -- 吸收盾細條的開關是「位置」不是布林（none / above / below）。
    -- ⚠ 這個閘一定要有：Build 在 none 時只是把既有的細條 Hide 起來，框還在——
    -- 下面兩處若只看 f.absorbStrip 存不存在就 Show，關掉之後下一個血量事件就會把它
    -- 拉回來，症狀是「取消勾選沒有用」。另外三條疊加層各自吃 edb.showXxx，同一件事。
    local stripOn = edb.absorbBarPosition == "above" or edb.absorbBarPosition == "below"

    local interp = ns.BarInterp()
    if uf.isPreview then
        -- 預覽：明文假資料（同樣走原生平滑）；順便示範吸收盾 12% / 治療吸收 8%
        f.bar:SetMinMaxValues(0, 100)
        f.bar:SetValue(uf.cache.previewHP or 75, interp)
        if edb.showAbsorb and f.shieldbar then
            local reverse = edb.absorbReverseFill ~= false
            local shown  = reverse and f.shieldbarR or f.shieldbar
            local hidden = reverse and f.shieldbar or f.shieldbarR
            if hidden then hidden:Hide() end
            shown:SetMinMaxValues(0, 100); shown:SetValue(12); shown:Show()
            -- 溢盾光暈：假資料（血 75%＋盾 12%）永遠不會溢出，照真實條件的話預覽裡
            -- 一次都不亮，玩家切「光暈換到另一端」看不到任何變化（實際被這樣回報過）。
            -- 預覽一律點亮，示範的是「亮在哪一端」，跟上面的盾、底下的治療吸收一樣是展示用。
            ApplyGlow(f, edb, true)
        elseif f.overShieldGlow then
            f.overShieldGlow:Hide()
            f.overShieldGlowR:Hide()
        end
        if edb.showHealAbsorb and f.healAbsorbBar then
            f.healAbsorbBar:SetMinMaxValues(0, 100); f.healAbsorbBar:SetValue(8); f.healAbsorbBar:Show()
        end
        -- 治療預估：從血量前緣往右長，示範用短短一截就好（太長會把整個扣血區蓋掉，
        -- 看起來像扣血區換了顏色）
        if edb.showHealPrediction and f.incbar then
            f.incbar:SetMinMaxValues(0, 100); f.incbar:SetValue(12); f.incbar:Show()
        end
        if stripOn and f.absorbStrip then
            f.absorbStrip:SetMinMaxValues(0, 100); f.absorbStrip:SetValue(35); f.absorbStrip:Show()
        end
        if edb.showMaxHealthLoss then SetMaxHealthLoss(f, PREVIEW_MAX_LOSS) end
    else
        -- 最大生命值損失：換人／生死／陣營這些桶順手重問一次（一支 C 呼叫）。
        -- health／info 不問 —— 那兩個一秒來很多次，而上限變動有自己的事件
        if bucket ~= "health" and bucket ~= "info" then
            if UpdateMaxHealthLoss(uf, f, edb) then LogMaxHealthLoss(uf, f, bucket) end
        end
        -- 治療預估／吸收盾 overlay 只對「可協助」的單位畫：計算器對敵對單位回的
        -- 預估與吸收值都是垃圾（副本兩次實測：連 Platynator 同款設定也整條滿，
        -- 把扣血區染成粉紫／灰藍）。敵人的護盾要顯示得另找可靠來源，不是這顆計算器。
        --
        -- ⚠ 但「不可信」只涵蓋**預估與吸收那幾個 getter**，不含血量本體：
        -- 2026-08-18 對敵對目標實測，`GetMaximumHealth`／`GetCurrentHealth`
        -- 與全域 `UnitHealthMax`／`UnitHealth` 完全相同（700335／584104）。
        -- 所以下面改走全域取血量是**等價替換**，不是為了繞開什麼問題。
        local overlaysOK = uf.cache.assist

        ------------------------------------------------------------
        -- 血量本身走哪條路
        --
        -- 主計算器只有兩個疊加層真的需要：吸收盾要它的 `isClamped`（溢盾光暈），
        -- 治療吸收要 `GetHealAbsorbs`。治療預估用的是**另一顆** hcalc，
        -- 吸收盾獨立細條只用全域 API —— 兩者都不必動到這顆。
        -- 而那兩個疊加層又都只對可協助的單位畫，所以**敵對的目標／首領框完全用不到它**。
        --
        -- 用不到就別叫：`UnitGetDetailedHealPrediction` ＋ 兩個 getter 實測是
        -- 全域 `UnitHealthMax`／`UnitHealth` 的 **7.5–8 倍**（`/muf bench`，2026-08-18）。
        -- ⚠ 兩條路等價的前提是**一個 clamp mode 都沒設**（見 EnsureCalc）。實測驗過：
        -- 掉血到 439066／滿血 609040、身上還有 154339 的盾，calc 與全域四個數字
        -- 完全相同（`/muf secret` 的讀出板就是為了這件事做的）。
        -- 哪天有人給那顆計算器設 clamp，這個等價就沒了，這段要跟著改。
        ------------------------------------------------------------
        local needCalc = overlaysOK and (edb.showAbsorb or edb.showHealAbsorb)
        local calc = needCalc and uf.hpCalc or nil
        local maxHP, curHP
        if calc and UnitGetDetailedHealPrediction then
            -- ⚠ 第二個參數（healer）**一定要傳 "player"**，不能傳 nil。
            -- 原本照 Platynator 名條的寫法傳 nil，結果 `calc:GetHealAbsorbs()` 回垃圾
            -- ——沒有任何 debuff 卻把整條血條鋪滿紅條紋。同一台機器上其他團隊框同時
            -- 是正常的，差別只有這個參數。
            UnitGetDetailedHealPrediction(unit, "player", calc)
            maxHP = calc:GetMaximumHealth()
            curHP = calc:GetCurrentHealth()
        else
            calc = nil          -- 沒有 API 時也要清掉，下面用它當「能不能問計算器」的閘
            maxHP = UnitHealthMax(unit)
            curHP = UnitHealth(unit)
        end
        -- 原生 StatusBar 方法：C 端吃秘密值。絕不用 SmoothStatusBarMixin。
        f.bar:SetMinMaxValues(0, maxHP)
        f.bar:SetValue(curHP, interp)
        -- 脫戰淡出的「血不滿時不淡」例外：借這波血量事件判，不另收事件
        ns.Visibility.CheckHurt(uf)

        ------------------------------------------------------------
        -- 吸收盾
        --
        -- ⚠⚠ **不要用 `calc:GetDamageAbsorbs()` 的第一個回傳**：那是被裁切過的量。
        -- 裁切的上界是**缺少的血量**（maxHP − curHP），不是剩餘血量 —— 2026-08-18
        -- 實測拿到剛好的證據：滿血 609040、目前 593001（缺 16039），未裁切的總吸收
        -- 是 63428，而 calc 回的正是 **16039**。所以滿血時它等於 0，護盾會整個消失
        -- （這就是「滿血不顯示護盾」的 bug）。
        -- 要餵**未裁切**的 `UnitGetTotalAbsorbs(unit)` —— 它是秘密值，
        -- 但 StatusBar:SetValue 吃得下。
        -- 第二個回傳 `isClamped` 是秘密布林，溢出（overshield）時為真 →
        -- 只拿來驅動光暈的 SetAlphaFromBoolean，永遠不去讀它。
        ------------------------------------------------------------
        if edb.showAbsorb and f.shieldbar then
            if overlaysOK and calc and UnitGetTotalAbsorbs then
                pcall(ApplyAbsorb, f, edb, calc, unit, maxHP)
            else
                f.shieldbar:Hide()
                if f.shieldbarR then f.shieldbarR:Hide() end
                if f.overShieldGlow then f.overShieldGlow:Hide() end
                if f.overShieldGlowR then f.overShieldGlowR:Hide() end
            end
        end

        -- 治療吸收：走計算器的 GetHealAbsorbs（每次更新前都要重灌計算器，
        -- 我們上面那行 UnitGetDetailedHealPrediction 已經做了同一件事）
        if edb.showHealAbsorb and f.healAbsorbBar then
            if overlaysOK and calc then
                pcall(ApplyHealAbsorb, f, calc, maxHP)
            else
                f.healAbsorbBar:Hide()
            end
        end
        -- 吸收盾獨立細條：故意放在 overlaysOK 之外，理由見 ApplyAbsorbStrip
        if stripOn and f.absorbStrip and UnitGetTotalAbsorbs then
            if not pcall(ApplyAbsorbStrip, f, unit, maxHP) then
                f.absorbStrip:Hide()
            end
        end
        -- 治療預估（12.x Midnight 路徑）。clamp 每次都要重設，理由見
        -- ApplyHealPrediction。全域 UnitGetIncomingHeals 是**前 Midnight**
        -- 的舊路徑，12.x 別用。
        if edb.showHealPrediction and f.incbar then
            local hcalc = EnsureHealCalc(uf)
            if overlaysOK and hcalc and UnitGetDetailedHealPrediction then
                pcall(ApplyHealPrediction, f, hcalc, unit)
            else
                f.incbar:Hide()
            end
        end
    end

    ApplyColors(uf, f, edb)
end

ns.RegisterElement{
    name = "hpbar",
    order = 20,
    -- reaction：陣營／旗標會改上色法的結果（classreaction 讀 cache.reaction）
    -- info：難度色（methods.difficulty）讀的是 cache.level，只在 info 桶重讀 ——
    --       少了它，選「難度色」的人升級或目標變等級時顏色不會更新
    -- threat：仇恨提醒（Elements/HealthThreat.lua），只換色不重讀血量
    -- maxhploss：最大生命值被 debuff 壓低／恢復，只重排損失段
    buckets = { "health", "death", "reaction", "info", "threat", "maxhploss" },
    build = Build,
    update = Update,
}
