------------------------------------------------------------
-- 圖示樣式：光環圖示加上套組風格的 1px 邊框
--
-- ⚠⚠ 2026-08-28 第二次換做法，動手前先讀完這段歷史。
--
-- 第一代（外觀樣式引擎 + 鏡射圖示）：藏掉暴雪的 Icon、自畫一張、掛勾 SetTexture
-- 跟著換圖。12.1 光環受限時（首領戰／M+／PvP）材質值是秘密值，污染端既讀不出
-- 也餵不進，鏡射永遠停在樣板預設圖 —— 也就是紅問號，而且零報錯。
--
-- 第二代（外觀樣式引擎 + 交出真 Icon）：修掉了問號，但要維持一整串活動零件：
-- 包裝框、四個區塊搬家、排版後重錨 hook、引擎本身、玩家挑的任意皮膚。
-- 每個零件都是一個潛在的靜默失效面（減益驅散色被 ReSkin 蓋掉就是實例）。
--
-- 現在（第三代）：不用引擎了。一張 1px 邊框貼圖錨在 Icon 四周、疊在下層，
-- 純色直角，跟套組其他部分同一套視覺語言。
--
-- 污染紀律（這支檔案的存在理由就是把接觸面縮到最小）：
--  * 只建自己的區塊，只呼叫純 setter。不藏、不搬、不鏡射任何暴雪的東西。
--  * 邊框錨在 `btn.Icon` 上 —— 暴雪排版怎麼搬 Icon，邊框自動跟著，
--    所以完全不需要排版 hook，也永遠不讀幾何（12.1 幾何是秘密數字）。
--  * 唯一的一個值判斷（附魔與否）讀 `btn.auraType`：表欄位讀取永遠合法，
--    但比較之前要過 `issecretvalue` 護欄 —— 秘密值一比較就崩潰。
--  * 減益的驅散類型色：類型受限時是秘密值，讀、比較、查表都不行，但**可以轉手**——
--    把它接成暴雪的 atlas 名交給自己的貼圖，由引擎去找圖。細節見下面「減益的驅散類型」。
------------------------------------------------------------
local _, ns = ...

ns.Skin = {}
local Skin = ns.Skin

-- 一般光環黑框；武器附魔染紫（原本的橘金外框藝術跟增益邊框太像）
local BORDER_COLOR  = { 0, 0, 0 }
local ENCHANT_COLOR = { 0.75, 0, 1 }

-- ns.db.skin。hook 是熱路徑，抓成 upvalue（Init 時接上）。
-- ⚠ DB.ResetAll 只覆寫表的內容、不換表，upvalue 才不會指到舊表。
local SKN

-- 邊框厚度設定（設定頁寫的是 px）
local function Inset()
    return (SKN and SKN.inset) or 2
end

-- 把厚度換成「n 個實體像素」的框架單位（P.Pixel 的語意）。基準是**按鈕自己的**有效縮放：
-- 光環框吃編輯模式「圖示大小」的 SetScale，照 UIParent 換算的話實際粗細＝縮放倍的像素、時有時無。
-- 只讀縮放（不是錨點幾何），pcall＋秘密護欄；讀不到退 P.Pixel。
-- 規則全文：.claude/notes/wow-1px-border-rules.md
local GetPixelFactor = PixelUtil.GetPixelToUIUnitFactor
local function BorderPx(btn)
    local n = math.floor(Inset() + 0.5)
    if n <= 0 then return 0 end
    local ok, scale = pcall(btn.GetEffectiveScale, btn)
    if ok and type(scale) == "number" and not (issecretvalue and issecretvalue(scale)) and scale > 0 then
        return n * GetPixelFactor() / scale
    end
    return ns.P.Pixel(n)
end

local function AnchorBorder(border, icon, inset)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", icon, "TOPLEFT", -inset, inset)
    border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", inset, -inset)
end

------------------------------------------------------------
-- ⚠⚠ 圖示間隔做過又撤掉了（2026-08-28），不要再做。
--
-- 當時的做法是寫 `AuraContainer.iconPadding` ＋ 呼叫 `UpdateGridLayout()`
-- 蓋過編輯模式。結果：我們寫的值帶污染 → 暴雪排版讀它、整段執行帶污染 →
-- 排版尾端的 UpdateSize 把污染寫進編輯模式管理層的共用狀態 → 團隊框架
-- 在同一片狀態下更新、讀秘密血量做比較 → CompactUnitFrame 每次血量更新
-- 都炸（"attempt to compare local 'health' ... while execution tainted
-- by 'MiliUI_AuraEnhance'"，實測 336 次）。
--
-- 12.1 的判準：**到處都在比較秘密值，執行污染流到哪、哪裡就炸**——
-- 「下游沒有保護框」不再是安全線，暴雪會讀的欄位一個都不能寫。
-- 間隔請玩家在編輯模式調（增益／減益框的「圖示間距」），那條是安全端。
------------------------------------------------------------

-- 光環按鈕 → 邊框貼圖。按鈕池只長不消（暴雪 frame 刪不掉），一顆只建一次。
local borders = {}
-- 光環按鈕 → 上次套用的厚度（框架單位）。每輪重算、變了才重錨：縮放在登入後才定、
-- 編輯模式也會改，只在建立時算一次會停在錯的值
local borderPx = {}

local _issecret = issecretvalue
local _issecrettable = issecrettable

------------------------------------------------------------
-- 減益的驅散類型：框線取類型色、右上角放類型小圖示
--
-- 2026-12-19 用探針在 12.1.7 實機走過一輪（五人副本，含首領戰）：
--   × 讀 buttonInfo.debuffType 查色表       —— 有類型時是秘密值
--   × DebuffBorder:GetAtlas()               —— 秘密值，設過一次秘密圖之後脫戰也還是
--   × C_UnitAuras.GetAuraDispelTypeColor    —— 受限時一律被拒
--   × AuraUtil.SetAuraBorderColor(自己的貼圖, 類型) —— cannot be indexed with secret keys
--   × SetTexture(自己的檔案路徑 .. 類型)     —— Cannot set texture to a secret string value
--   ○ SetAtlas(暴雪的圖名前綴 .. 類型)       —— 秘密字串可以串接（結果仍是秘密），SetAtlas 收
--
-- 所以整件事是「轉手」：類型是什麼我們從頭到尾不知道，只把它接成 atlas 名交給引擎。
-- 暴雪的美術圖剛好照類型命名：
--   邊框  ui-debuff-border-<類型>-noicon
--   小圖示 RaidFrame-Icon-Debuff<類型>
-- atlas 名不分大小寫（類型是 "Magic"，圖名裡是 "magic"，實機照樣找得到）。
--
-- 框線沒有純色 atlas 可用，做法是把整張邊框圖放大到 DISPEL_ART 那麼大，放進一個
-- 會裁切子物件的小框（＝一條邊），讓圖內 (DISPEL_U, DISPEL_V) 那一點——下緣色帶的
-- 正中央——落在小框中心。色帶放大後約 30 單位高，一條邊只有幾個像素，取到的就是純色。
-- 五種類型的圖版面相同，所以不必知道是哪一種也對得準。裁切框的邊緣對齊像素，
-- 不走遮罩（遮罩的邊會被抗鋸齒，1px 看起來是虛的）。
--
-- 無類型的減益 debuffType 是**明文 nil**（受限時也是，探針 700 次），可以直接判斷：
-- 維持黑框、不放小圖示。
--
-- ⚠ 靠的是暴雪的命名習慣，不是保證。哪次改版圖改名或重畫，結果是「畫不出來／顏色取偏」
--   而且不報錯——所以先用明文檢查這幾張圖都在、尺寸一致（DispelAvailable），不在就整組
--   退回「黑框＋保留暴雪自己的 DebuffBorder」。色帶位置變了檢查不出來，要靠眼睛。
------------------------------------------------------------
local BORDER_PREFIX, BORDER_SUFFIX = "ui-debuff-border-", "-noicon"
local GLYPH_PREFIX = "RaidFrame-Icon-Debuff"
local DISPEL_TYPES = { "Magic", "Curse", "Disease", "Poison", "Bleed" }
local DISPEL_KNOWN = {}
for _, t in ipairs(DISPEL_TYPES) do DISPEL_KNOWN[t] = true; DISPEL_KNOWN[t:lower()] = true end

local DISPEL_ART = 2000            -- 邊框圖放大後的邊長（按鈕自己的座標單位）
local DISPEL_U, DISPEL_V = 0.5, 0.885   -- 色帶中心在圖內的位置（v 由上往下），探針實機量的
local GLYPH_X, GLYPH_Y = -2, -2    -- 小圖示中心相對圖示右上角

-- 秘密類型那條路的成功／失敗次數（/maura debug 會印）。首領戰分開記：
-- 探針階段首領戰裡沒遇到有類型的減益，這一格要靠實際遊玩補上。
Skin.stats = { ok = 0, fail = 0, encOk = 0, encFail = 0 }

-- 那幾張暴雪圖還在不在。只在第一次用到時查一次（明文、與受限無關）。
local dispelOK
local function DispelAvailable()
    if dispelOK ~= nil then return dispelOK end
    local ok, res = pcall(function()
        local w, h
        for _, t in ipairs(DISPEL_TYPES) do
            local b = C_Texture.GetAtlasInfo(BORDER_PREFIX .. t:lower() .. BORDER_SUFFIX)
            local g = C_Texture.GetAtlasInfo(GLYPH_PREFIX .. t)
            if not b or not g then return false end
            w, h = w or b.width, h or b.height
            if b.width ~= w or b.height ~= h then return false end
        end
        return true
    end)
    dispelOK = (ok and res) and true or false
    return dispelOK
end
Skin.DispelAvailable = DispelAvailable

-- 減益按鈕 → { [1..4] = { f = 裁切框, tex = 放大的邊框圖 }, gf = 小圖示的框, glyph = 貼圖,
--              last = 上次畫的明文類型（秘密的不記、每輪重畫：秘密值不能比較） }
local dispelSets = {}

local function NewDispelSet(btn)
    local set = {}
    for i = 1, 4 do
        local f = CreateFrame("Frame", nil, btn)
        f:SetClipsChildren(true)
        f:Hide()
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetSize(DISPEL_ART, DISPEL_ART)
        tex:SetPoint("CENTER", f, "CENTER", (0.5 - DISPEL_U) * DISPEL_ART, (DISPEL_V - 0.5) * DISPEL_ART)
        set[i] = { f = f, tex = tex }
    end
    set.gf = CreateFrame("Frame", nil, btn)
    set.gf:SetFrameLevel(set[1].f:GetFrameLevel() + 1)
    set.gf:SetPoint("CENTER", btn.Icon, "TOPRIGHT", GLYPH_X, GLYPH_Y)
    set.gf:Hide()
    set.glyph = set.gf:CreateTexture(nil, "ARTWORK")
    set.glyph:SetAllPoints(set.gf)
    return set
end

-- 四條邊＝圖示往外 px 的那一圈，跟黑框露出來的位置完全重合（有類型時蓋在它上面）
local function AnchorDispelSet(set, icon, px)
    for i = 1, 4 do set[i].f:ClearAllPoints() end
    set[1].f:SetPoint("TOPLEFT", icon, "TOPLEFT", -px, px)
    set[1].f:SetPoint("BOTTOMRIGHT", icon, "TOPRIGHT", px, 0)
    set[2].f:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -px, 0)
    set[2].f:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", px, -px)
    set[3].f:SetPoint("TOPLEFT", icon, "TOPLEFT", -px, 0)
    set[3].f:SetPoint("BOTTOMRIGHT", icon, "BOTTOMLEFT", 0, 0)
    set[4].f:SetPoint("TOPLEFT", icon, "TOPRIGHT", 0, 0)
    set[4].f:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", px, 0)
end

local function HideDispelSet(set)
    for i = 1, 4 do set[i].f:Hide() end
    set.gf:Hide()
    set.last = nil
end

-- dt 可能是秘密字串：只串接、只餵 SetAtlas，不比較不查表
local function DrawDispelSet(set, dt)
    local border = BORDER_PREFIX .. dt .. BORDER_SUFFIX
    for i = 1, 4 do
        set[i].tex:SetAtlas(border, false)
        set[i].tex:SetSize(DISPEL_ART, DISPEL_ART)
        set[i].f:Show()
    end
    if SKN.dispelIcon then
        local size = SKN.dispelIconSize or 14
        set.gf:SetSize(size, size)
        set.glyph:SetAtlas(GLYPH_PREFIX .. dt, false)
        set.gf:Show()
    else
        set.gf:Hide()
    end
end

-- 這顆減益的類型。回傳 dt, isSecret；沒類型／讀不到回 nil。
--  * 真的減益讀 buttonInfo.debuffType：明文要在已知清單裡才算（擋掉空字串與沒有圖的類型），
--    秘密值驗不了，原樣交出去（圖不存在的話 SetAtlas 只是畫不出東西，黑框照舊）。
--  * 編輯模式的範例減益沒有 buttonInfo，從暴雪剛設的邊框圖名把類型拆回來（那裡一定是明文）。
local function DispelType(btn)
    if btn.isExample then
        local border = btn.DebuffBorder
        if not border then return nil end
        local ok, atlas = pcall(border.GetAtlas, border)
        if not ok or type(atlas) ~= "string" or (_issecret and _issecret(atlas)) then return nil end
        local t = atlas:lower():match("^ui%-debuff%-border%-(%a+)%-")
        return DISPEL_KNOWN[t] and t or nil
    end
    local info = btn.buttonInfo
    if type(info) ~= "table" then return nil end
    if _issecrettable and _issecrettable(info) then return nil end
    local t = info.debuffType
    if _issecret and _issecret(t) then return t, true end
    if t == nil or not DISPEL_KNOWN[t] then return nil end
    return t
end

-- 每輪 UpdateAuraButtons 之後對每顆減益跑一次
local function ApplyDispel(btn, px, pxChanged)
    local blizz = btn.DebuffBorder
    if not blizz then return end
    if not DispelAvailable() then
        blizz:SetAlpha(1)
        return
    end

    local set = dispelSets[btn]
    local dt, isSecret = DispelType(btn)
    -- isSecret 要先判：秘密值連跟 nil 比較都不行
    if not isSecret and dt == nil then
        if set then HideDispelSet(set) end
        blizz:SetAlpha(0)
        return
    end

    if not set then
        set = NewDispelSet(btn)
        dispelSets[btn] = set
        pxChanged = true
    end
    if pxChanged then AnchorDispelSet(set, btn.Icon, px) end

    if isSecret then
        set.last = nil
        local stats = Skin.stats
        local enc = IsEncounterInProgress and IsEncounterInProgress()
        if pcall(DrawDispelSet, set, dt) then
            stats.ok = stats.ok + 1
            if enc then stats.encOk = stats.encOk + 1 end
            blizz:SetAlpha(0)
        else
            -- 轉手被拒：這顆退回暴雪自己的邊框
            stats.fail = stats.fail + 1
            if enc then stats.encFail = stats.encFail + 1 end
            HideDispelSet(set)
            blizz:SetAlpha(1)
        end
    else
        if set.last ~= dt then
            DrawDispelSet(set, dt)
            set.last = dt
        end
        blizz:SetAlpha(0)
    end
end

-- 這顆按鈕現在是不是武器附魔。
-- 表欄位讀取永遠合法；比較之前先驗秘密值 —— 萬一哪天 auraType 變成秘密，
-- 退成黑框，而不是整條 hook 鏈崩潰。
local function IsTempEnchant(btn)
    local t = btn.auraType
    if t == nil then return false end
    if _issecret and _issecret(t) then return false end
    return t == "TempEnchant"
end

local function ApplyFrames(frames, isDebuff)
    for i = 1, #frames do
        local btn = frames[i]
        -- 私人光環的錨點框也在這份清單裡，它的 Icon 是 Frame 不是 Texture。
        -- GetTexture 只當型別探針（看欄位在不在，不呼叫）。
        if btn.Icon and btn.Icon.GetTexture and not btn.isAuraAnchor then
            local border = borders[btn]
            if not border then
                -- 裁掉圖示素材烤在圖裡的內建斜邊框，1px 框才會像 Cell 一樣乾淨。
                -- 0.12/0.88 是套組標準裁切（Cell、MiliUI_UnitFrames 同值）。
                -- 純 setter、常數進場；暴雪的光環路徑不會重設 TexCoord，設一次就好。
                btn.Icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)

                -- Icon 在 BACKGROUND 層級 0（AuraButtonArtTemplate），邊框墊在 -1
                -- 自己的貼圖關像素貼齊：厚度不是整數框架單位，貼齊開著會被捨入成 0／2px
                border = ns.P.NoSnap(btn:CreateTexture(nil, "BACKGROUND", nil, -1))
                borders[btn] = border

                -- 附魔的橘金外框藝術不再需要（1px 紫框取代）。用 alpha 藏：
                -- Show/Hide 歸暴雪管、我們不跟它搶，alpha 它不會動，藏一次就永久有效
                if btn.TempEnchantBorder then
                    btn.TempEnchantBorder:SetAlpha(0)
                end
            end

            local px = BorderPx(btn)
            local pxChanged = borderPx[btn] ~= px
            if pxChanged then
                borderPx[btn] = px
                AnchorBorder(border, btn.Icon, px)
            end

            -- 顏色每輪重判：按鈕是回收再用的，種類（減益→附魔）會變
            local c = IsTempEnchant(btn) and ENCHANT_COLOR or BORDER_COLOR
            border:SetColorTexture(c[1], c[2], c[3])
            -- 減益：有類型的話四條取色的邊蓋在黑框上，暴雪那圈外框藝術用 alpha 收掉
            -- （Show/Hide 歸暴雪管，alpha 它不會動）
            if isDebuff then ApplyDispel(btn, px, pxChanged) end
        end
    end
end

-- 設定改變時把新厚度套到既有的邊框上（設定頁的 apply 就是它）。
-- 純 setter 重錨自己的貼圖，所以厚度不用重載；開關才需要（hook 是單向的）。
local debuffHook
function Skin.Apply()
    for btn, border in pairs(borders) do
        local px = BorderPx(btn)
        borderPx[btn] = px
        AnchorBorder(border, btn.Icon, px)
        local set = dispelSets[btn]
        if set then
            AnchorDispelSet(set, btn.Icon, px)
            set.last = nil      -- 小圖示開關／大小變了，明文的也要重畫
        end
    end
    -- 從設定頁呼叫（不在暴雪的堆疊裡），直接重跑一輪減益
    if debuffHook then debuffHook(DebuffFrame) end
end

local function MakeHook(isDebuff)
    return function(self)
        ApplyFrames(self.auraFrames, isDebuff)
        if self.exampleAuraFrames then
            ApplyFrames(self.exampleAuraFrames, isDebuff)
        end
    end
end

------------------------------------------------------------
-- 啟動
--
-- ⚠ 開關只在啟動時看一次，改完要重載介面。停用時不跑任何還原：那時候
--   什麼都還沒建，也就沒有東西要收。
------------------------------------------------------------
ns.RegisterCallback("Init", "skin", function()
    SKN = ns.db.skin
    -- 這一場實際有沒有掛勾（設定頁拿它判斷改完要不要問重載）
    Skin.running = SKN.enabled and true or false
    if not SKN.enabled then return end

    local buffHook = MakeHook(false)
    debuffHook = MakeHook(true)
    hooksecurefunc(BuffFrame, "UpdateAuraButtons", buffHook)
    hooksecurefunc(BuffFrame, "OnEditModeEnter", buffHook)
    hooksecurefunc(DebuffFrame, "UpdateAuraButtons", debuffHook)
    hooksecurefunc(DebuffFrame, "OnEditModeEnter", debuffHook)
end)
