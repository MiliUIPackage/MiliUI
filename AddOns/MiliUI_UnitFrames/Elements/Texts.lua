------------------------------------------------------------
-- 文字元件：每條一個 fontstring，tag 引擎驅動
-- 更新依賴由 Tags.GetBuckets() 解析（不再 strmatch 猜）
--
-- 三個清單（v22 起，見 Core/Migrations.lua 的 PROFILE_MIGRATIONS[22]）：
--   texts  elements.texts         框層文字（名字／等級／狀態…），座標相對單位框 TOPLEFT
--   hpbar  elements.hpbar.texts   血條自己的文字，座標相對**血條元件框** TOPLEFT
--   mpbar  elements.mpbar.texts   能量條自己的文字，座標相對**能量條元件框** TOPLEFT
-- 條搬到哪，條的文字跟到哪；條停用（或元件框不存在）時那條的文字一起藏。
--
-- 三個清單的文字框**全部掛在同一個覆蓋層 holder（uf.elements.texts）底下**，只有錨點
-- 不同：層級一律走 ns.OverlayLevel（墊到滑鼠／選取邊框之上），也不吃條的 alpha。
-- 改 parent 的話這兩件事都會跟著條走，條的 level 0–6 會把文字壓到邊框底下。
--
-- 存放：框層 uf.textFrames[i]；條 uf.barTextFrames[清單名][i]。
-- 外部（/muf debug、ApplyHitArea）一律經 ns.TextFramesOf(uf, 清單名) 拿，不要自己猜表名。
------------------------------------------------------------
local _, ns = ...

local Media, Tags = ns.Media, ns.Tags

-- 走訪順序固定：施法條遮字、/muf debug 都照這個順序列
local LISTS = { "texts", "hpbar", "mpbar" }
ns.TEXT_LISTS = LISTS

-- 清單 → 條目陣列（沒有就 nil）、條的 edb（框層是 nil）
local function ListDB(edbs, list)
    if type(edbs) ~= "table" then return nil end
    if list == "texts" then
        return type(edbs.texts) == "table" and edbs.texts or nil, nil
    end
    local bar = edbs[list]
    if type(bar) ~= "table" then return nil end
    return type(bar.texts) == "table" and bar.texts or nil, bar
end
ns.TextListDB = ListDB

-- 清單的文字框存放表。create = true 時缺表就建。
local function FramesOf(uf, list, create)
    if list == "texts" then
        if create and not uf.textFrames then uf.textFrames = {} end
        return uf.textFrames
    end
    local all = uf.barTextFrames
    if not all then
        if not create then return nil end
        all = {}
        uf.barTextFrames = all
    end
    local t = all[list]
    if not t and create then
        t = {}
        all[list] = t
    end
    return t
end
function ns.TextFramesOf(uf, list) return FramesOf(uf, list, false) end

-- 清單目前有沒有在畫：框層永遠有；條要啟用而且元件框已經建出來
local function ListAnchor(uf, list, bar)
    if list == "texts" then return uf end
    if not bar or bar.enabled == false then return nil end
    return uf.elements[list]
end

------------------------------------------------------------
-- 單行＋名字自動縮字
--
-- 所有文字一律單行（SetWordWrap(false)）：以前文字框夠高就會自動折成兩行（頭像卡的名字框
-- 35 高，「7 亡靈衛兵薩爾坦」折成兩行壓到別的字）。單行放不下時引擎自己截斷加「…」。
--
-- 含名字標籤的條目再多一步：放不下先把字級往下縮（最多縮到 FIT_MIN_RATIO、不低於 FIT_MIN_SIZE），
-- 縮到底還是放不下才交給引擎截斷。只做名字：名字只在換單位／info 桶重畫，血量那種每次事件
-- 都重畫的文字不值得每次量寬＋SetFont。
--
-- ⚠ 量寬用獨立的量尺，不量畫面上那顆：FontString 只要 SetText 過一次秘密字串，之後
--   GetStringWidth 永遠回秘密值（副本裡名字是秘密）。量尺只收明文；秘密名字不縮、照原字級
--   交給引擎截斷（寬度拿不到，沒得算）。
--
-- entry.clip（預設 nil ＝ 上面那套）：放不下的部分**直接裁掉**——不縮字、不加刪節號。
--   給一排並列的格子用（團隊風格的名字）：每格自己縮字的話一排字級不一樣，很醜；刪節號又吃掉一個字的位置。
--   做法：文字框裡墊一層開了 SetClipsChildren 的裁切框（範圍 ＝ 字原本可用的那塊，扣掉底板內距），
--   字串掛在它的子框上、**只錨一個點、不給寬度** ⇒ FontString 照字的實際長度展開（沒有寬度上限就不會截斷加「…」），
--   超出裁切框的部分由引擎裁掉。錨點照對齊方式：靠左錨左緣（從右邊裁）、靠右錨右緣（從左邊裁）、置中錨中心（兩邊裁）；
--   上下照 justifyV 錨頂／中線／底。
--   秘密字串（副本裡的名字）照樣成立：整個過程不量字寬、不讀回任何尺寸，排版與裁切都是引擎做的。
--   字串掛在裁切框的**子框**上而不是裁切框自己身上：不賭引擎對 frame 自己的貼圖／字裁不裁（子框一定裁）。
------------------------------------------------------------
local FIT_MIN_RATIO, FIT_MIN_SIZE = 0.7, 8
-- 新粗獷底板（boxStyle "brutal"／"brutalDark"，見 BuildOne）：粗框預設 1.5、硬陰影往右下 3（版面單位）、框與陰影黑色
local BRUTAL_OUTLINE, BRUTAL_SHADOW = 1.5, 3
local BRUTAL_INK = { r = 0, g = 0, b = 0, a = 1 }
-- 緞帶底板（boxStyle "ribbon"，見 BuildOne）：外框預設 0.9（版面單位）、單位色上面疊的黑 0.45
local RIBBON_OUTLINE, RIBBON_SHADE = 0.9, 0.45
-- 小籤底板（boxStyle "chip"，鬥陣特攻的等級白籤）：近白的底
local CHIP_BG = { r = 0.96, g = 0.96, b = 0.95 }
-- 小牌（boxStyle "badge"，鬥陣特攻嵌在六角頭像底部尖角上的等級牌）：深色底＋淺色 1 實體像素邊
local BADGE_BG = { r = 0.16, g = 0.18, b = 0.24 }
local BADGE_EDGE = { r = 0.86, g = 0.88, b = 0.92, a = 1 }
local NAME_TAGS = { "[name", "[firstname", "[fullname", "[surname" }

local function HasNameTag(pattern)
    if type(pattern) ~= "string" then return false end
    for _, tag in ipairs(NAME_TAGS) do
        if pattern:find(tag, 1, true) then return true end
    end
    return false
end

local ruler
local function MeasureAt(text, size, flags)
    if not ruler then
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(1, 1)
        holder:SetPoint("BOTTOMLEFT")
        holder:SetAlpha(0)
        ruler = holder:CreateFontString(nil, "OVERLAY")
        ruler:SetPoint("TOPLEFT")
        ruler:SetWordWrap(false)
    end
    Media.SetFont(ruler, size, flags, ns.db.global.font)
    ruler:SetText(text)
    local w = ruler.GetUnboundedStringWidth and ruler:GetUnboundedStringWidth() or ruler:GetStringWidth()
    if ns.IsSecret(w) or type(w) ~= "number" then return nil end
    return w
end

-- text：Tags.Render 回傳的那一串（可能是秘密）
local function FitName(f, entry, text)
    if not f.fitName then return end
    local fs = f.fontstring
    local base = entry.size or 12
    local size = base
    local avail = f:GetWidth()
    -- 有底板的條目字往內縮（見 BuildOne）：可用寬度要扣掉兩邊的內距
    if f.boxPad and not ns.IsSecret(avail) and type(avail) == "number" then avail = avail - f.boxPad end
    if text ~= nil and not ns.IsSecret(text) and text ~= ""
        and not ns.IsSecret(avail) and type(avail) == "number" and avail > 0 then
        local w = MeasureAt(text, base, entry.flags)
        if w and w > avail then
            local min = math.max(FIT_MIN_SIZE, math.floor(base * FIT_MIN_RATIO + 0.5))
            if min > base then min = base end
            -- 字寬大致跟字級成正比：先照比例跳到估計值，再一級一級往下確認
            size = math.max(min, math.min(base, math.floor(base * avail / w)))
            while size > min do
                local w2 = MeasureAt(text, size, entry.flags)
                if not w2 or w2 <= avail then break end
                size = size - 1
            end
        end
    end
    if f.fitSize ~= size then
        Media.SetFont(fs, size, entry.flags, ns.db.global.font)
        f.fitSize = size
    end
end

local function BuildOne(uf, frames, anchor, entry, index)
    local f = frames[index]
    if not f then
        -- 掛在 holder 底下（holder 有登記進 uf.elements，Refresh 的派發閘門才看得到）。
        -- 條的文字也一樣掛這裡，只改錨點 —— 理由見檔頭
        f = CreateFrame("Frame", nil, uf.elements.texts)
        f.fontstring = f:CreateFontString(nil, "ARTWORK")
        f.fontstring:SetAllPoints(f)
        f.fontstring:SetWordWrap(false)     -- 單行；放不下由引擎截斷（見上面「單行＋名字自動縮字」）
        frames[index] = f
    end
    f:SetSize(ns.P.Scale(entry.w or 100), ns.P.Scale(entry.h or 12))
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", anchor, "TOPLEFT", ns.P.Scale(entry.x or 0), ns.P.Scale(entry.y or 0))
    -- 覆蓋層：墊到滑鼠／選取邊框之上（見 Core/UnitFrame.lua 的 ns.OverlayLevel）
    f:SetFrameLevel(ns.OverlayLevel(entry.level or 10))

    -- 玩家框：含 [name] 的文字條目掛「名字接收器」——字形範圍內一般 ping、其餘資源 ping。
    -- 三個清單一律套用（玩家可能把 [name] 寫進血條的文字裡）。
    -- 條目改了 pattern 之後不再含 [name] 就把接收器藏起來（藏起來的框不在 frame stack 裡）。
    -- 層級每次 Build 都重設，接收器要跟著（它得在所有元件接收器之上才輪得到它答）。
    if uf.unitKey == "player" and not uf.isPreview then
        local isName = type(entry.pattern) == "string" and entry.pattern:find("[name]", 1, true) ~= nil
        if isName then ns.ArmPingReceiver(uf, f, "player-name") end
        if f.pingReceiver then
            f.pingReceiver:SetShown(isName)
            f.pingReceiver:SetFrameLevel(f:GetFrameLevel() + 1)
        end
    end

    local fs = f.fontstring
    -- 底板（entry.box，預設沒有）：文字框的矩形鋪半透明黑底＋1px 邊框，字左右各內縮 3
    -- （entry.boxPadL 再多讓左邊，給壓在底板左端的小圖示）。邊框預設是全域邊框色，
    -- entry.boxAccent＝自己的職業色（HUD 皮的那圈邊）。底板跟文字同一層（覆蓋層），
    -- 所以只適合放在不壓條的位置（條的上方、旁邊）。
    -- entry.boxStyle（nil／"plain"＝上面那種；"slant"＝斜切樣式的名牌，Core/Shapes.lua）：
    --   底板掛斜切端蓋（照文字框的矩形，entry.boxFlip ＝ 鏡像「\」）、**不畫邊框**；
    --   左端（鏡像時右端）一條 Shapes.STRIPE_W 寬的強調色斜條（boxAccent 開著用自己的職業色，否則邊框色），
    --   一樣掛斜切端蓋：斜條的矩形寬 ＝ 端蓋寬 ＋ 4，兩端各掛一張 ⇒ 兩條平行斜邊、水平距離 4。
    --   字在斜條那一側多讓「端蓋寬 ＋ boxPadL」（斜切的這兩個內距都算在斜條那一側，鏡像時在右）。
    -- entry.boxStyle "brutal"／"brutalDark"（新粗獷的名牌與數字牌）：白底／黑底（boxAlpha 沒設 ＝ 不透明）、
    --   黑色粗框（entry.boxOutline，版面單位，預設 BRUTAL_OUTLINE）、黑色硬陰影往右下偏 BRUTAL_SHADOW（Core/Shapes.lua 的
    --   Backing：外框是外擴的襯底、陰影是外輪廓往右下偏，都畫在文字框自己的 BACKGROUND −7／−8，框外也畫得到）。
    --   不畫原本的 1px 邊。字色與描邊由條目自己的 color／flags 決定（白底要配黑字、flags ""，樣式自己給）
    -- entry.boxStyle "ribbon"（紋章的名字緞帶）：底板兩端掛燕尾端蓋（Core/Shapes.lua 的 fork，端蓋寬 ＝ FORK_K × 底板高），
    --   色 ＝ 單位色（跟著血條填充色，Shapes.RegisterUnitTint）；上面疊一層同形狀的黑色 RIBBON_SHADE ⇒ 深色的單位色
    --   （秘密色不能做算術，要變暗只能疊一層）。外框：同形狀的襯底、外擴 entry.boxOutline（預設 RIBBON_OUTLINE）。
    --   字在兩端各多讓一個端蓋寬（V 字缺口伸進來那麼深），置中才不會壓到缺口。
    -- entry.outlineColor（{r,g,b,a}｜"unit"）：襯底畫的外框（粗框底板、緞帶）的顏色；沒設＝粗框黑、緞帶照全域邊框色
    -- 單位色登記的 key ＝ 這個文字框（一個框一組：緞帶的底＋unit 色的外框）
    -- entry.boxStyle "paper"（朱印的宣紙名條）：底板鋪 Media.CRAFT_PAPER（撕邊的米色宣紙），**保留紙色**（頂點色白、alpha 1），
    --   不畫邊框、不掛遮罩、沒有襯底（紙的撕邊就是邊）。字色與描邊由條目自己的 color／flags 給（樣式給墨色＋flags ""）
    -- entry.boxStyle "chip"（鬥陣特攻的等級小籤）：近白的底（CHIP_BG，boxAlpha 沒設 ＝ 不透明）掛斜切端蓋（照文字框的矩形，
    --   entry.boxFlip ＝ 鏡像，樣式一律不給 ⇒「/」）、不畫邊框、沒有強調色斜條。字色與描邊由條目給（樣式給深色字、flags ""）；
    --   內距由條目的 boxPad 給（樣式給 0、字置中：兩端的端蓋讓出一樣寬，置中就是置中，不另外讓）
    --   名牌用法（鬥陣特攻的白底斜名牌）：justifyH LEFT、boxPadL ＝ 端蓋寬（字讓開左斜邊）、boxPadR 讓開右斜邊與同一行的百分比
    -- entry.boxStyle "badge"（鬥陣特攻的等級小牌）：不透明深色底（BADGE_BG，boxAlpha 沒設 ＝ 不透明）＋淺色 1px 邊
    --   （Media.ApplyBorder 給色，粗細走全域邊框粗細 ＝ P.Pixel）、矩形、不掛遮罩。字色與描邊由條目給（樣式給白字、flags ""）
    -- entry.boxPadR（預設 nil ＝ 照 boxPad）：右側內距另外給。宣紙名條整行鋪滿、同一行的遠端還壓著百分比，
    --   名字要讓出百分比的寬：頭像在左的框讓右邊（boxPadR），頭像在右的框讓左邊（既有的 boxPadL）
    local padL, padR = 0, 0
    local slantBox = entry.box and entry.boxStyle == "slant"
    local brutalBox = entry.box and (entry.boxStyle == "brutal" or entry.boxStyle == "brutalDark")
    local ribbonBox = entry.box and entry.boxStyle == "ribbon"
    local paperBox = entry.box and entry.boxStyle == "paper"
    local chipBox = entry.box and entry.boxStyle == "chip"
    local badgeBox = entry.box and entry.boxStyle == "badge"
    local tint = {}            -- 這個框要跟著血條上色的貼圖（最後一次登記）
    if entry.box then
        if not f.boxBg then
            f.boxBg = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND"))
            f.boxBg:SetAllPoints(f)
            f.boxBorder = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.boxBorder:SetAllPoints(f)
        end
        if ribbonBox then
            -- 白色貼圖 × 頂點色（下面登記進單位色時換成單位色）；上面疊一層黑
            f.boxBg:SetTexture(Media.WHITE8X8)
            tint[#tint + 1] = f.boxBg
            if not f.boxShade then
                f.boxShade = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND", nil, 2))
                f.boxShade:SetAllPoints(f)
            end
            f.boxShade:SetColorTexture(0, 0, 0, RIBBON_SHADE)
            f.boxShade:Show()
        elseif paperBox then
            -- 宣紙：貼圖本身就是紙色，頂點色白、不透明（上一次是緞帶的話頂點色還是單位色，這裡一起換回白）
            f.boxBg:SetTexture(Media.CRAFT_PAPER.file)
            f.boxBg:SetTexCoord(0, 1, 0, 1)
            f.boxBg:SetVertexColor(1, 1, 1, 1)
        else
            -- 上一次是緞帶的話底板的頂點色還是單位色：換回白（SetColorTexture 的色會跟頂點色相乘）
            f.boxBg:SetVertexColor(1, 1, 1, 1)
            if brutalBox then
                local v = entry.boxStyle == "brutalDark" and 0 or 1
                f.boxBg:SetColorTexture(v, v, v, tonumber(entry.boxAlpha) or 1)
            elseif chipBox then
                f.boxBg:SetColorTexture(CHIP_BG.r, CHIP_BG.g, CHIP_BG.b, tonumber(entry.boxAlpha) or 1)
            elseif badgeBox then
                f.boxBg:SetColorTexture(BADGE_BG.r, BADGE_BG.g, BADGE_BG.b, tonumber(entry.boxAlpha) or 1)
            else
                f.boxBg:SetColorTexture(0, 0, 0, tonumber(entry.boxAlpha) or 0.68)
            end
        end
        f.boxBg:Show()
        if slantBox or brutalBox or ribbonBox or paperBox or chipBox then
            f.boxBorder:Hide()
        elseif badgeBox then
            Media.ApplyBorder(f.boxBorder, BADGE_EDGE)
            f.boxBorder:Show()
        else
            Media.ApplyBorder(f.boxBorder, entry.boxAccent and ns.AccentColor() or nil)
            f.boxBorder:Show()
        end
        -- 內距預設 3；entry.boxPad 可以改（置中的數字小籤給 0：框只比字寬一點，再內縮就被截成「1…」）。
        -- 左 ＝ boxPad ＋ boxPadL；右 ＝ boxPadR（沒給就是 boxPad）
        local pad = ns.P.Scale(tonumber(entry.boxPad) or 3)
        padL = pad + ns.P.Scale(tonumber(entry.boxPadL) or 0)
        padR = tonumber(entry.boxPadR) and ns.P.Scale(tonumber(entry.boxPadR)) or pad
    elseif f.boxBg then
        f.boxBg:Hide()
        f.boxBorder:Hide()
    end
    if f.boxShade and not ribbonBox then f.boxShade:Hide() end
    -- 斜切／燕尾底板的端蓋（都不是就把端蓋拿掉）；緞帶的黑色疊層掛同一組；小籤（chip）同斜切的端蓋
    local boxH = ns.P.Scale(entry.h or 12)
    if f.boxBg then
        f.boxArt = f.boxArt or {}
        local boxShape = ((slantBox or chipBox) and "slant") or (ribbonBox and "fork") or "rect"
        ns.Shapes.Mask(f.boxArt, f, boxShape, entry.boxFlip, ribbonBox and { f.boxBg, f.boxShade } or { f.boxBg }, boxH)
    end
    if ribbonBox then
        -- 字讓開兩端的燕尾缺口
        local cw = ns.Shapes.CapWidth("fork", boxH)
        padL, padR = padL + cw, padR + cw
    end
    if slantBox then
        local Shapes = ns.Shapes
        local cw = Shapes.CapWidth("slant", boxH)
        local flip = entry.boxFlip and true or false
        if not f.boxStripe then
            -- 底板在 BACKGROUND 0、斜條在它上面一個 sublevel，字在 ARTWORK
            f.boxStripe = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND", nil, 1))
            f.boxStripe:SetTexture(Media.WHITE8X8)
            f.boxStripeArt = {}
        end
        local st = f.boxStripe
        st:ClearAllPoints()
        if flip then
            st:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
            st:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        else
            st:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
            st:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        end
        st:SetWidth(cw + ns.P.Scale(Shapes.STRIPE_W))
        local c = entry.boxAccent and ns.AccentColor() or (ns.db.global.borderColor or { r = 0, g = 0, b = 0, a = 1 })
        st:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, c.a or 1)
        Shapes.Mask(f.boxStripeArt, st, "slant", flip, { st }, boxH)
        st:Show()
        -- 字讓開斜條那一端：上面算好的 padL ＝ 內距 ＋ boxPadL，再加端蓋寬；鏡像時整份搬到右邊、左邊只留內距
        if flip then
            padL, padR = padR, padL + cw
        else
            padL = padL + cw
        end
    elseif f.boxStripe then
        f.boxStripe:Hide()
    end
    -- 新粗獷底板的粗框與硬陰影、緞帶的燕尾外框（都不是就藏起來）。外框色 entry.outlineColor 優先
    if brutalBox or ribbonBox then
        f.boxBackArt = f.boxBackArt or {}
        local g = ns.db.global
        local color, unitColor = ns.Shapes.OutlineColor(entry,
            brutalBox and BRUTAL_INK or (g.borderColor or BRUTAL_INK))
        local outline = tonumber(entry.boxOutline) or (brutalBox and BRUTAL_OUTLINE or RIBBON_OUTLINE)
        local b = ns.Shapes.Backing(f.boxBackArt, f, {
            region = f, w = ns.P.Scale(entry.w or 100), h = boxH, shape = brutalBox and "rect" or "fork",
            t = ns.P.Scale(outline), color = color,
            hard = brutalBox, offset = ns.P.Scale(BRUTAL_SHADOW),
        })
        if unitColor and b and outline > 0 then tint[#tint + 1] = b.under end
    elseif f.boxBackArt then
        ns.Shapes.ClearBacking(f.boxBackArt)
    end
    -- 跟著血條上色的（緞帶的底、unit 色的外框）一次登記；沒有就把這個框拿掉
    ns.Shapes.RegisterUnitTint(uf, f, tint)
    f.boxPad = (padL + padR > 0) and (padL + padR) or nil
    fs:ClearAllPoints()
    local clip = entry.clip and true or false
    if clip then
        -- 裁切（見檔頭「entry.clip」）：裁切框 ＝ 字原本可用的那塊；字串掛在它的子框上、只錨一個點
        if not f.clipFrame then
            f.clipFrame = CreateFrame("Frame", nil, f)
            f.clipFrame:SetClipsChildren(true)
            f.clipInner = CreateFrame("Frame", nil, f.clipFrame)
            f.clipInner:SetAllPoints(f.clipFrame)
        end
        local cf = f.clipFrame
        cf:ClearAllPoints()
        cf:SetPoint("TOPLEFT", f, "TOPLEFT", padL, 0)
        cf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -padR, 0)
        -- 高一層：底板貼圖在文字框自己身上，字要穩穩疊在它上面（同層的兩個框前後不保證）
        cf:SetFrameLevel(f:GetFrameLevel() + 1)
        f.clipInner:SetFrameLevel(f:GetFrameLevel() + 1)
        cf:Show()
        fs:SetParent(f.clipInner)
        local jh, jv = entry.justifyH or "LEFT", Media.JustifyV(entry.justifyV)
        local v = (jv == "TOP" and "TOP") or (jv == "BOTTOM" and "BOTTOM") or ""
        local h = (jh == "RIGHT" and "RIGHT") or (jh == "CENTER" and "") or "LEFT"
        local point = (v .. h ~= "") and (v .. h) or "CENTER"
        fs:SetPoint(point, f.clipInner, point, 0, 0)
        -- 寬高 0 ＝ 不設上限（照字展開）：沒有寬度上限就不會被截斷加「…」
        fs:SetSize(0, 0)
    else
        if f.clipFrame then
            -- 之前開過裁切：字串搬回文字框、裁切框收起來
            fs:SetParent(f)
            f.clipFrame:Hide()
        end
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", padL, 0)
        fs:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -padR, 0)
    end
    Media.SetFont(fs, entry.size, entry.flags, ns.db.global.font)
    fs:SetJustifyH(entry.justifyH or "LEFT")
    fs:SetJustifyV(Media.JustifyV(entry.justifyV))
    local c = entry.color or { r = 1, g = 1, b = 1, a = 1 }
    fs:SetTextColor(c.r, c.g, c.b, c.a or 1)

    -- 解析依賴桶（build 時做一次）
    f.buckets = Tags.GetBuckets(entry.pattern)
    f:Show()
    -- 立刻重畫：字型／對齊／顏色改完若沒跟著一次 render，畫面不會更新
    -- （FontString 換 justify 後要重設文字才會重新排版）
    -- ⚠ 「重設」要真的換過內容：SetText 給跟現在一樣的字是空操作，不會重新排版。實機框的字常常沒變
    --   （滿血的「100%」、名字）⇒ 對齊改了畫面卻停在舊的對齊；預覽的假血量一直在跳所以看不出來
    --   （2026-12-02：新增文字預設置中，改成靠右後預覽靠右、實機還在置中）。先清空再畫。
    --   只在這裡（設定套用）做，Update 那條每次事件的路不必。
    fs:SetText("")
    -- 裁切的條目不縮字（見檔頭「entry.clip」）
    f.fitName = HasNameTag(entry.pattern) and not clip
    f.fitSize = entry.size or 12        -- 上面的 SetFont 剛把字級設回設定值
    FitName(f, entry, Tags.Render(uf, fs, entry.pattern, entry))
    return f
end

-- 建一個清單；回傳這個清單需不需要 metro 輪詢
local function BuildList(uf, edbs, list)
    local entries, bar = ListDB(edbs, list)
    local anchor = entries and ListAnchor(uf, list, bar)
    local frames = FramesOf(uf, list, anchor ~= nil)
    uf.textFrameMaxes = uf.textFrameMaxes or {}
    local max = uf.textFrameMaxes[list] or 0
    local needMetro = false
    local count = 0
    if anchor then
        count = #entries
        for i, entry in ipairs(entries) do
            if entry.enabled ~= false then
                local f = BuildOne(uf, frames, anchor, entry, i)
                if max < i then max = i end
                if f.buckets.metro then needMetro = true end
            elseif frames[i] then
                frames[i]:Hide()
            end
        end
        uf.textFrameMaxes[list] = max
    end
    -- 多出來的舊框（設定刪條目後）藏掉；條停用時整個清單都藏（count = 0）。
    -- ⚠ 不能用 #frames：BuildOne 只對啟用的條目建框，停用第 1 條時
    -- frames[1] 是 nil ⇒ 那張表有洞、`#` 的結果未定義，這個迴圈可能一格都不跑，
    -- 刪掉條目後的舊框就永遠藏不掉。每個清單自己記最大索引。
    if frames then
        for i = count + 1, max do
            local f = frames[i]
            if f then f:Hide() end
        end
    end
    return needMetro
end

local function Build(uf, edb)
    -- ⚠ 一定要登記 uf.elements.texts：Refresh 的派發閘門靠它判斷元件存在，
    -- 漏掉的話 build 會跑但 update 永遠不會被呼叫（實測踩過：文字全滅零錯誤）
    if not uf.elements.texts then
        local holder = CreateFrame("Frame", nil, uf)
        holder:SetAllPoints(uf)
        uf.elements.texts = holder
    end
    uf.elements.texts:Show()      -- 元件曾被停用（holder Hide）再啟用要拉回來
    -- edb 就是 elements.texts（框層清單）；條的清單從 uf.db.elements 拿。
    -- order 40 排在 hpbar(20)／mpbar(30) 之後，條的元件框此時已經建好、位置也套好了
    local edbs = uf.db.elements
    local needMetro = false
    for _, list in ipairs(LISTS) do
        if BuildList(uf, edbs, list) then needMetro = true end
    end

    -- 有 oor 這類 metro 依賴的文字（三個清單任一）→ 掛共用輪詢。
    -- 用 Bind 而不是 Add：項目跟著框架可見度上下，框藏起來就卸掉，
    -- 沒有任何框需要輪詢時整顆 ticker 才停得下來
    -- ⚠ 預覽孿生框的 uf.unit 一律是 "player"（安全 token），key 會撞到真實玩家框，
    -- 所以預覽完全不碰 metro——它本來就有自己的 ticker 在演
    if not uf.isPreview then
        -- key 用框鍵（一般框＝baseUnit），理由同 Core/UnitFrame.lua 的 range key（載具會留孤兒項目；
        -- 隊伍裡自己那格的目標條也畫 target，用 token 會跟真正的目標框搶同一個項目）
        local metroKey = "texts_" .. (uf.frameKey or uf.baseUnit or uf.unit)
        if needMetro then
            -- Update 自己從 uf.db.elements 重拿三個清單，第二個參數只是派發閘門的慣例；
            -- 不能因為框層清單不在就跳過（oor 可能寫在條的文字裡）
            -- 藏在顯示條件閘框底下的框（IsShown 真、IsVisible 假）不畫，理由同
            -- Core/UnitFrame.lua 的 range 輪詢；閘框重新顯示時會補一次全量重畫
            uf.metroTextsFn = uf.metroTextsFn or function()
                if not uf:IsVisible() then return end
                ns.Elements.texts.update(uf, uf.db.elements.texts, "metro")
            end
            ns.Metro.Bind(uf, metroKey, 0.5, uf.metroTextsFn)
        else
            ns.Metro.Unbind(uf, metroKey)
        end
    end
end

local function UpdateList(uf, edbs, list, bucket)
    local frames = FramesOf(uf, list, false)
    if not frames then return end
    local entries = ListDB(edbs, list)
    if not entries then return end
    for i, entry in ipairs(entries) do
        local f = frames[i]
        -- f:IsShown() 同時擋掉「條停用 ⇒ 整個清單藏起來」的情況
        if f and entry.enabled ~= false and f:IsShown() then
            if bucket == "unitchanged" or f.buckets[bucket] then
                FitName(f, entry, Tags.Render(uf, f.fontstring, entry.pattern, entry))
                -- 追「別人的資料跑進這個框」用：記下這次渲染當下的單位與身分判定。
                -- 事後 /muf debug 比對「畫面上的字」與「畫它時看的是誰」，
                -- 就知道是渲染錯了還是根本沒重畫。兩個欄位賦值，成本可忽略。
                f.lastUnit = uf.unit
                f.lastIsPlayer = uf.cache.isPlayer
                f.lastBucket = bucket
                -- 跟 uf.lastUC（最後一次 unitchanged）與 evt 時間線對時用
                f.lastT = GetTime()
                f.lastGen = ns.PaintGen()
            end
        end
    end
end

-- edb（框層清單）只是派發閘門給的；三個清單一律從 uf.db.elements 重拿
local function Update(uf, edb, bucket)
    local edbs = uf.db.elements
    for _, list in ipairs(LISTS) do
        UpdateList(uf, edbs, list, bucket)
    end
end

ns.RegisterElement{
    name = "texts",
    order = 40,
    -- info：名字／等級／分類；reaction：條件上色與狀態文字
    buckets = { "health", "power", "powertype", "death", "metro", "info", "reaction" },
    build = Build,
    update = Update,
}
