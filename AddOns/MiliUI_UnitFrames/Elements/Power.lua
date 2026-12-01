------------------------------------------------------------
-- 能量條：原生 StatusBar 秘密值直通
------------------------------------------------------------
local _, ns = ...

local Media, Colors = ns.Media, ns.Colors
local IsSecret = ns.IsSecret

local UnitPower, UnitPowerMax = UnitPower, UnitPowerMax

local function Build(uf, edb)
    local f = uf.elements.mpbar or ns.CreateElementBase(uf, "mpbar", "Frame", "BackdropTemplate")
    ns.ApplyElementBase(uf, f, edb)
    -- 露出框外那截也要接 ping，見 ArmPingReceiver
    ns.ArmPingReceiver(uf, f, uf.unitKey == "player" and "player-resource" or "unit")

    local texture = Media.BarTexture(ns.db.global.barTexture)
    -- 形狀（斜切／膠囊／分格）與粗外框：內容鋪滿元件矩形、邊框改畫襯底（理由同 Elements/Health.lua）
    local shaped = ns.Shapes.IsShaped(edb.shape)
    local ownBorder = ns.Shapes.OwnsBorder(edb)
    local inset = (edb.border ~= false and not ownBorder) and Media.BorderInset() or 0

    -- 背景兩種擺法（同血條）：沒設 bgLevel → 貼在 f 自己的 BACKGROUND 層（保證在 bar 之下）；
    -- 有設 bgLevel → 獨立框。不能一律獨立框又同層，繪製順序不保證
    if not f.bgOnSelf then
        f.bgOnSelf = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND"))   -- 跟邊框相接：關像素貼齊
    end
    f.bgOnSelf:ClearAllPoints()
    f.bgOnSelf:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.bgOnSelf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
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
        f.bgOnSelf:Hide()
        f.bg = f.bgSeparate
    else
        f.bgFrame:Hide()
        f.bgOnSelf:Show()
        f.bg = f.bgOnSelf
    end
    f.bg:SetTexture(texture)

    if not f.bar then
        f.bar = CreateFrame("StatusBar", nil, f)
    end
    f.bar:ClearAllPoints()
    f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    f.bar:SetStatusBarTexture(texture)
    Media.NoSnap(f.bar)
    f.bar:SetFrameLevel(edb.level or 0)
    -- 填充方向（跟血條各自一個選項；能量條沒有貼著前緣的疊加層，翻條本身就好）
    f.bar:SetReverseFill(ns.FillReversed(edb))

    -- 邊框層級 = 元件層級 +1。預設版面裡 mp 條(0) 壓在頭像(2) 底下、
    -- 只露出右下 8px 的錯位邊，邊框層級一高過頭像就會從半透明血條底下透出來
    if edb.border ~= false and not ownBorder then
        if not f.borderFrame then
            f.borderFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.borderFrame:SetAllPoints(f)
        end
        f.borderFrame:SetFrameLevel((edb.level or 0) + 1)
        Media.ApplyBorder(f.borderFrame, edb.borderColor)
        f.borderFrame:Show()
    elseif f.borderFrame then
        f.borderFrame:Hide()
    end

    -- 形狀（Core/Shapes.lua）：兩張底色＋填充（f.bar 整個掃，含漸染疊層）都掛端蓋；襯底與陰影墊在最底下。
    -- 能量條常在 0 層（經典），沒有更低的層 ⇒ 退回畫在底色所在的框上，靠 sublevel 墊在底色下面。
    -- uf：外框色 outlineColor "unit" 要登記進這個框的單位色（同血條）
    local targets = { f.bgOnSelf, f.bgSeparate }
    ns.Shapes.Regions(f.bar, targets)
    ns.Shapes.ApplyBar(f, edb, targets, edb.bgLevel and f.bgFrame or f, uf)
    f.shapeOmbrePending = shaped and Media.IsOmbre() or nil

    ------------------------------------------------------------
    -- 前緣亮點（edb.spark，鬥陣特攻的能量條；沒設 ＝ 照舊）
    --
    -- 一個子框（層級 ＝ 能量條 ＋ 1，**不掛形狀遮罩**：亮點要凸出細條上下；樣式把能量條放在血條底下兩層，亮點才不會蓋到血條）上兩張貼圖，都錨在填充貼圖的前緣
    -- （從左往右 ＝ 右緣、反向 ＝ 左緣；只錨定、不讀位置，填充貼圖吃過秘密值）：
    --   柔光：Shapes.SHADOW_FILE（四邊留 PAD 的模糊圓）縮成 條高 × 3 ＋ 4 見方、中心在前緣，頂點色 ＝ 能量條的填充色、alpha 0.85
    --     （Update 上色那一處一起刷，秘密值只傳不讀）
    --   白芯：同一張圖縮成 3 × 2、白 alpha 0.95
    -- 值是 0 時填充貼圖寬 0、前緣就在條的起點 ⇒ 亮點停在起點（值讀不到、不能拿來判斷要不要藏），可以接受
    ------------------------------------------------------------
    if edb.spark then
        if not f.sparkFrame then
            f.sparkFrame = CreateFrame("Frame", nil, f)
            f.sparkFrame:EnableMouse(false)
            f.sparkFrame:SetAllPoints(f)
            f.sparkGlow = Media.NoSnap(f.sparkFrame:CreateTexture(nil, "ARTWORK", nil, 0))
            f.sparkGlow:SetTexture(ns.Shapes.SHADOW_FILE)
            f.sparkCore = Media.NoSnap(f.sparkFrame:CreateTexture(nil, "ARTWORK", nil, 1))
            f.sparkCore:SetTexture(ns.Shapes.SHADOW_FILE)
        end
        f.sparkFrame:SetFrameLevel((edb.level or 0) + 1)
        local tex = f.bar:GetStatusBarTexture()
        local edge = ns.FillReversed(edb) and "LEFT" or "RIGHT"
        local gs = ns.P.Scale((edb.h or 3) * 3 + 4)
        f.sparkGlow:ClearAllPoints()
        f.sparkGlow:SetPoint("CENTER", tex, edge, 0, 0)
        f.sparkGlow:SetSize(gs, gs)
        f.sparkCore:ClearAllPoints()
        f.sparkCore:SetPoint("CENTER", tex, edge, 0, 0)
        f.sparkCore:SetSize(ns.P.Scale(3), ns.P.Scale(2))
        f.sparkCore:SetVertexColor(1, 1, 1, 0.95)
        f.sparkFrame:Show()
    elseif f.sparkFrame then
        f.sparkFrame:Hide()
    end

    f:Show()
end

local function Update(uf, edb, bucket)
    local f = uf.elements.mpbar
    if not f then return end
    local unit = uf.unit

    local interp = ns.BarInterp()
    if uf.isPreview then
        f.bar:SetMinMaxValues(0, 100)
        f.bar:SetValue(uf.cache.previewMP or 60, interp)
    else
        local maxPower = UnitPowerMax(unit)
        -- 明文且 <=0（無能量的 NPC）→ 顯示空條；秘密值直接放行給 C
        if not IsSecret(maxPower) and (maxPower or 0) <= 0 then
            f.bar:SetMinMaxValues(0, 1)
            f.bar:SetValue(0)
        else
            f.bar:SetMinMaxValues(0, maxPower)
            f.bar:SetValue(UnitPower(unit), interp)
        end
    end

    local frac = uf.cache.fracmp
    local r, g, b, a = Colors.Get(edb.colorMethod, uf, edb, frac, "barColor", "barAlpha")
    ns.Media.PaintBar(f.bar:GetStatusBarTexture(), r, g, b, a)  -- 貼圖 API 吃秘密色（class 法）；漸染材質在這裡畫雙色
    -- 前緣亮點的柔光跟著同一組色（可能是秘密值：只傳不讀；見 Build 的 spark 那一節）
    if edb.spark and f.sparkGlow then f.sparkGlow:SetVertexColor(r, g, b, 0.85) end
    -- 有形狀的條＋漸染材質：疊層是剛剛那次 PaintBar 才建的，補掛端蓋（Build 之後只做一次）
    if f.shapeOmbrePending then
        f.shapeOmbrePending = nil
        ns.Shapes.Extend(f.shapeArt, ns.Shapes.Regions(f.bar))
    end
    r, g, b, a = Colors.Get(edb.bgColorMethod, uf, edb, frac, "bgColor", "bgAlpha")
    f.bg:SetVertexColor(r, g, b, a)
end

ns.RegisterElement{
    name = "mpbar",
    order = 30,
    -- reaction：能量條的上色法一樣吃得到陣營（首領框預設的 bgColorMethod 就是
    -- classreactiondark）。hpbar 為了同一件事早就訂了，這裡以前漏掉 ⇒ 中立 NPC
    -- 轉敵對時血條換色、能量條卻停在舊色，要等下一次能量變動才跟上
    buckets = { "power", "powertype", "reaction" },
    build = Build,
    update = Update,
}
