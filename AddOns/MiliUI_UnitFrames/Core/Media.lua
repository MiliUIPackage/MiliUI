------------------------------------------------------------
-- 媒體：字型（在地化）、材質、1px 邊框工具
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local MEDIA_PATH = "Interface\\AddOns\\MiliUI_UnitFrames\\Media\\"

-- 預設字型＝暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

ns.Media = {}
local M = ns.Media

M.WHITE8X8 = "Interface\\BUTTONS\\WHITE8X8"

-- token → 實際路徑；"DEFAULT" = 在地化字型。之後可接 LSM。
function M.Font(token)
    if not token or token == "DEFAULT" then return DEFAULT_FONT end
    -- LibSharedMedia 可選整合（有裝其他插件帶 LSM 才會有）
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local path = LSM:Fetch("font", token, true)
        if path then return path end
    end
    return DEFAULT_FONT
end

------------------------------------------------------------
-- 內建材質：檔案自己帶、註冊也自己做
--
-- 「satin」＝套組自製的長條材質 MiliUI Satin（Media/miliui_satin.png，技能 miliui-satin-texture 的腳本畫的，
-- 五支插件各帶一份同一張圖；2026-10-16 取代原本自帶的 TukTex）。解析一律先查自己的表，查不到才去問 LSM；
-- 同時把自己的材質登記進 LSM，讓別的插件的材質選單也看得到。兩個方向都不依賴外人。
-- 舊 token "tuktex" 當別名（v20 值閘遷移會把存檔改成 "satin"，別名是給匯入的舊字串與遷移跑到之前用的）。
------------------------------------------------------------
M.TEXTURES = {
    satin  = MEDIA_PATH .. "miliui_satin.png",
    tuktex = MEDIA_PATH .. "miliui_satin.png",   -- 舊 token 別名
    ombre  = MEDIA_PATH .. "miliui_ombre.png",   -- MiliUI Ombre（漸染）：這張是左暗右亮的灰階底，「左濃右原色」是疊層（M.PaintBar）
}

-- 血條疊加層用的貼圖，四個檔案原封不動從 Cell/Media 複製過來
-- （吸收盾／溢盾光暈／治療吸收全部照 Cell 的樣式，不再用暴雪團隊框那張）
M.SHIELD_TEXTURE      = MEDIA_PATH .. "shield"
M.OVERSHIELD_TEXTURE  = MEDIA_PATH .. "overshield"
M.OVERSHIELD_R_TEXTURE = MEDIA_PATH .. "overshield_reversed"
M.DEFAULT_TEXTURE = M.TEXTURES.satin

------------------------------------------------------------
-- 框外光暈（驅散類型高亮，Elements/DispelHighlight.lua）
--
-- 貼圖 Media/glow-edge.png ＝ MiliUI_CooldownManager 的 Media/shadow-edge.png 原檔複製
-- （技能 miliui-cdm-shape-masks 的腳本畫的；白色、只有 alpha 漸層 ⇒ SetVertexColor 染色）。
-- 128×16 八格，順序與朝向照暴雪 SharedXML/Backdrop.lua 的 textureUVs，排法同 MCDM 的
-- Core/Shape.lua（邊緣陰影）：四個角固定 w 見方、四條直邊夾在兩角之間沿長度拉長，
-- **八張全部畫在 host 矩形外面那一圈**，內緣最濃、往外淡掉，host 本身不蓋任何東西。
--
-- 不套 BackdropTemplate、自己建八張貼圖：驅散高亮建在 AuraButton 的 initializeFrame 裡，
-- 那裡不能掛 script，BackdropTemplate 靠 OnSizeChanged 排九宮格。這支只做
-- CreateTexture／SetTexture／SetTexCoord／SetVertexColor／SetSize／SetPoint，不讀任何值、
-- 不 CreateColor —— initializeFrame 裡可以叫。
------------------------------------------------------------
M.GLOW_EDGE_TEXTURE = MEDIA_PATH .. "glow-edge.png"

local GLOW_CS, GLOW_CE = 0.0625, 0.9375
local GLOW_UV = {
    TopLeftCorner     = { 0.5078125, GLOW_CS, 0.5078125, GLOW_CE, 0.6171875, GLOW_CS, 0.6171875, GLOW_CE },
    TopRightCorner    = { 0.6328125, GLOW_CS, 0.6328125, GLOW_CE, 0.7421875, GLOW_CS, 0.7421875, GLOW_CE },
    BottomLeftCorner  = { 0.7578125, GLOW_CS, 0.7578125, GLOW_CE, 0.8671875, GLOW_CS, 0.8671875, GLOW_CE },
    BottomRightCorner = { 0.8828125, GLOW_CS, 0.8828125, GLOW_CE, 0.9921875, GLOW_CS, 0.9921875, GLOW_CE },
    TopEdge           = { 0.2578125, GLOW_CE, 0.3671875, GLOW_CE, 0.2578125, GLOW_CS, 0.3671875, GLOW_CS },
    BottomEdge        = { 0.3828125, GLOW_CE, 0.4921875, GLOW_CE, 0.3828125, GLOW_CS, 0.4921875, GLOW_CS },
    LeftEdge          = { 0.0078125, GLOW_CS, 0.0078125, GLOW_CE, 0.1171875, GLOW_CS, 0.1171875, GLOW_CE },
    RightEdge         = { 0.1328125, GLOW_CS, 0.1328125, GLOW_CE, 0.2421875, GLOW_CS, 0.2421875, GLOW_CE },
}
-- 角：{ 名稱, 自己的哪一點, 貼 host 的哪一點 } —— 角整塊落在 host 外側的那個象限
local GLOW_CORNERS = {
    { "TopLeftCorner",     "BOTTOMRIGHT", "TOPLEFT" },
    { "TopRightCorner",    "BOTTOMLEFT",  "TOPRIGHT" },
    { "BottomLeftCorner",  "TOPRIGHT",    "BOTTOMLEFT" },
    { "BottomRightCorner", "TOPLEFT",     "BOTTOMRIGHT" },
}
-- 直邊：{ 名稱, TOPLEFT 錨哪個角, 那個角的哪一點, BOTTOMRIGHT 錨哪個角, 那個角的哪一點 }
local GLOW_EDGES = {
    { "TopEdge",    "TopLeftCorner",    "TOPRIGHT",   "TopRightCorner",    "BOTTOMLEFT" },
    { "BottomEdge", "BottomLeftCorner", "TOPRIGHT",   "BottomRightCorner", "BOTTOMLEFT" },
    { "LeftEdge",   "TopLeftCorner",    "BOTTOMLEFT", "BottomLeftCorner",  "TOPRIGHT" },
    { "RightEdge",  "TopRightCorner",   "BOTTOMLEFT", "BottomRightCorner", "TOPRIGHT" },
}

-- host 外面一圈寬 w（版面單位）的光暈。回傳八張貼圖的陣列（給 PaintGlow 換色用）。
-- anchor（選填）：光暈貼著哪個矩形畫（預設 host 自己）。貼圖一樣建在 host 上，只是四個角改錨 anchor 的四個角
-- （霓虹面板：光暈貼在外框的外緣，見 Core/Shapes.lua 的 NeonPanel）
function M.BuildOuterGlow(host, w, r, g, b, a, anchor)
    anchor = anchor or host
    local corner, list = {}, {}
    local function Piece(name)
        local t = host:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(M.GLOW_EDGE_TEXTURE)
        t:SetTexCoord(unpack(GLOW_UV[name]))
        t:SetVertexColor(r, g, b, a or 1)
        M.NoSnap(t)
        list[#list + 1] = t
        return t
    end
    for _, c in ipairs(GLOW_CORNERS) do
        local t = Piece(c[1])
        t:SetSize(w, w)
        t:SetPoint(c[2], anchor, c[3], 0, 0)
        corner[c[1]] = t
    end
    for _, e in ipairs(GLOW_EDGES) do
        local t = Piece(e[1])
        t:SetPoint("TOPLEFT", corner[e[2]], e[3], 0, 0)
        t:SetPoint("BOTTOMRIGHT", corner[e[4]], e[5], 0, 0)
    end
    return list
end

-- 換色／換寬（只給我們自己的 frame 用：AuraButton 子樹建完就碰不得）
function M.PaintGlow(list, w, r, g, b, a)
    for i, t in ipairs(list) do
        t:SetVertexColor(r, g, b, a or 1)
        if i <= #GLOW_CORNERS then t:SetSize(w, w) end
    end
end

------------------------------------------------------------
-- 水墨樣式的貼圖（潑墨／水墨／朱墨／一筆，Core/Ink.lua 與 Core/Styles.lua）
--
-- 白色剪影＋alpha，遊戲裡 SetVertexColor 上色（墨色、朱色都是設定值，不在圖裡）。
-- 貼圖與下面的數字都由技能 miliui-ink-textures 的腳本產生，不要手改。
--
-- M.INK[樣式 id]（frame.ink 的值）：墨跡怎麼貼到框上（Core/Ink.lua 的 Geometry）
--   files   一到兩張貼圖；朱墨兩層（底層 ink-wash 上朱色、上層 ink-wash-core 上墨色）
--   hx／ex  貼圖裡「起筆（頭像中心）」與「血條遠端」的 x（0..1，從左往右）；ex 之後那段是拖出血條外的筆尾
--   my      「名字行頂 ～ 能量條底」那一帶的中線落在貼圖的哪個 y（0..1，從上往下）
--   aspect  貼圖的高 ÷ 寬
--   k       垂直拉伸：原比例畫上去主幹太細、蓋不住名字＋兩條，所以壓扁的反方向拉高
-- M.INK_ENSO：圓相頭像框（正方形）
--   inner   內緣半徑 ÷ 半邊：圓形頭像的半徑要蓋到這裡，內緣毛邊才不會露出底下的空隙
--   outer   筆觸外緣 ÷ 半邊：圓相凸出頭像 R × (outer ÷ inner − 1)，排版拿它讓位
------------------------------------------------------------
-- 由 .claude/skills/miliui-ink-textures/scripts/build.py 產生；重產貼圖後整段照貼
M.INK = {
    splash = { files = { MEDIA_PATH .. "ink-splash.png" },
               hx = 0.2054, ex = 0.6022, my = 0.4975, aspect = 0.3301, k = 1.15 },
    wash   = { files = { MEDIA_PATH .. "ink-wash.png" },
               hx = 0.0869, ex = 0.7007, my = 0.4206, aspect = 0.2051, k = 1.15 },
    zhu    = { files = { MEDIA_PATH .. "ink-wash.png", MEDIA_PATH .. "ink-wash-core.png" },
               hx = 0.0869, ex = 0.7007, my = 0.4206, aspect = 0.2051, k = 1.15 },
    stroke = { files = { MEDIA_PATH .. "ink-stroke.png" },
               hx = 0.0494, ex = 0.7146, my = 0.4453, aspect = 0.0742, k = 1.7 },
}
M.INK_ENSO = { file = MEDIA_PATH .. "ink-enso.png", inner = 0.7000, outer = 0.9701 }

------------------------------------------------------------
-- 朱印、水彩樣式的貼圖（Core/Styles.lua 的 Craft 那一節）
--
-- 貼圖與下面這一段由技能 miliui-uf-craft-textures 的腳本產生，不要手改。⚠ 不要併進上面的 M.INK 那段：
-- 那段是 miliui-ink-textures 的 build.py「整段照貼」的，水彩這一筆寫在那裡會在下次重產時被洗掉。
--   M.CRAFT_SEAL   印章頭像框（頭像的 ring = "seal"，Elements/Portrait.lua）。白色剪影、遊戲裡上朱色（frame.inkAccent）；
--                  inner ＝ 印章開口寬 ÷ 整張寬（頭像要比開口大一點才不露縫，見 Core/Shapes.lua 的 SEAL_OVERLAP）
--   M.CRAFT_PAPER  宣紙名條（文字底板 boxStyle = "paper"，Elements/Texts.lua）。**保留紙色**，不上色
--   M.CRAFT_BRUSH  毛筆條的整張遮罩（條的 shape = "brush"，Core/Shapes.lua 的 WHOLE_FILE）：[鏡像] ＝ 檔，true 是預先翻好的
--                  （MaskTexture 的 SetTexCoord 翻轉實機無效，.claude/notes/wow-masktexture-texcoord-flip.md）
--   M.INK.watercolor  水彩暈染（frame.ink = "watercolor"，Core/Ink.lua）：欄位同上面的 M.INK，多三個——
--                  color "unit" ＝ 整張上血條的填充色（單位色登記，顏色只傳不讀）；alphaScale ＝ 不透明度再乘這個；
--                  small ＝ 沒有圓形頭像時（「某某的目標」）改用的小一號貼圖與它的錨點：bleed ＝ 貼圖左緣在條左緣往左多少
--                  （沒給 ＝ 墨跡的 4）、flip ＝ 整張水平翻過來貼（錨點量的是翻過來之後的圖）。數字的理由在 build.py
------------------------------------------------------------
-- 由 .claude/skills/miliui-uf-craft-textures/scripts/build.py 產生；重產貼圖後整段照貼
M.CRAFT_SEAL = { file = MEDIA_PATH .. "craft-seal.png", inner = 0.7574 }   -- inner：開口寬 ÷ 整張寬
M.CRAFT_PAPER = { file = MEDIA_PATH .. "craft-paper.png", aspect = 0.1992 }
-- 毛筆條的整張遮罩：[鏡像] ＝ 檔（true ＝ 預先翻好的那張）。濃墨主幹佔寬 88%
M.CRAFT_BRUSH = { [false] = MEDIA_PATH .. "craft-brush.png", [true] = MEDIA_PATH .. "craft-brush-r.png" }
-- 水彩暈染（frame.ink = "watercolor"）：color "unit" ＝ 跟著血條填充色；small ＝ 沒有圓形頭像時換用的小張
M.INK.watercolor = { files = { MEDIA_PATH .. "craft-watercolor.png" }, color = "unit", alphaScale = 0.78,
                    hx = 0.14, ex = 0.8, my = 0.5, aspect = 0.3477, k = 0.79,
                    small = { file = MEDIA_PATH .. "craft-watercolor-small.png",
                              hx = 0, ex = 0.8, my = 0.5, aspect = 0.2773, k = 1.3, bleed = 8, flip = true } }

-- 圓形遮罩（圓形頭像、樣式庫示意圖的圓頭像）：暴雪原生頭像框用的那一張
M.CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- 登記到 LSM 用的顯示名。加前綴是因為 LSM **撞名會被拒絕**，而且失敗是靜默的；
-- 套組其他插件也登記同一個名字＝同一張圖，誰先到都一樣
local LSM_NAME = "MiliUI Satin"

local lsmDone = false
function M.RegisterSharedMedia()
    if lsmDone then return end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not LSM then return end        -- 沒裝就算了，我們本來就不靠它
    lsmDone = true
    for _, def in ipairs({
        { "statusbar", LSM_NAME, M.TEXTURES.satin },
        { "statusbar", "MiliUI Ombre", M.TEXTURES.ombre },
    }) do
        pcall(LSM.Register, LSM, def[1], def[2], def[3])
    end
end
M.RegisterSharedMedia()               -- LSM 若比我們晚載入，Units.lua 會在登入時再叫一次

-- statusbar 材質 token → 路徑
function M.BarTexture(token)
    if not token then return M.DEFAULT_TEXTURE end
    local own = M.TEXTURES[token]
    if own then return own end
    if token == LSM_NAME then return M.TEXTURES.satin end   -- 別人選了我們登記的名字
    if token == "MiliUI Ombre" then return M.TEXTURES.ombre end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local path = LSM:Fetch("statusbar", token, true)
        if path then return path end
    end
    return M.DEFAULT_TEXTURE
end

------------------------------------------------------------
-- 漸染（MiliUI Ombre）：長條左端是更濃的顏色、右端是原色
--
-- **用材質疊出來，不算顏色**：疊層（四張貼圖＋一張跟著填充走的遮罩）在共用的 Libs/MiliUIMedia.lua（MM.OmbrePaint），
-- 這裡只負責「這條是不是漸染」與把條交過去。顏色只是傳給貼圖 ⇒ 秘密分量照樣能用；
-- 漸層固定在整條上，條縮短只是右邊被裁掉。直向的條不疊（MM.OmbrePaint 回 false ⇒ 照舊單色）。
-- miliui_ombre.png 本身是左暗右亮的灰階漸層（登記進 LibSharedMedia 的就是它），疊層蓋在它上面。
------------------------------------------------------------
local OMBRE_NAME = "MiliUI Ombre"

function M.IsOmbre()
    local token = ns.db and ns.db.global and ns.db.global.barTexture
    return token == "ombre" or token == OMBRE_NAME
end

-- 長條填充貼圖的上色統一走這支：選了漸染就交給疊層，否則照舊 SetVertexColor（順手把疊層收掉）。
function M.PaintBar(tex, r, g, b, a)
    if not tex then return end
    local MM = ns.MiliMedia
    local bar = MM and MM.OmbrePaint and tex.GetParent and tex:GetParent()
    if bar then
        if M.IsOmbre() and MM.OmbrePaint(bar, r, g, b, a) then return end
        MM.OmbreClear(bar)
    end
    tex:SetVertexColor(r, g, b, a)
end

------------------------------------------------------------
-- 設定面板的下拉選單項
--
-- ⚠ 一定要是**函式**、不能是檔案層的常數表：LibSharedMedia 可能比我們晚載入，
-- 而且別的插件會一路註冊到 PLAYER_LOGIN 之後。表單引擎支援 items 傳函式
-- （見 Options/Controls.lua），開分頁那一刻才求值才列得全。
------------------------------------------------------------
-- 米利的材質永遠排最上面、中文客戶端顯示「米利UI: 緞面」（名冊、譯名、順序在 Libs/MiliUIMedia.lua，全套組同一套規則）；
-- LSM 的接在後面。自己帶檔的那張不靠 LSM 也列得出來，存的是 token "satin"；
-- LSM 清單裡的 LSM_NAME 是我們自己登記出去的同一個檔，名冊會把它併成同一項、不會出現兩筆。
function M.BarTextureItems()
    local list
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local ok, got = pcall(LSM.List, LSM, "statusbar")
        if ok and type(got) == "table" then list = got end
    end
    local items, rest = ns.MiliMedia.TextureItems(list, { [LSM_NAME] = "satin", [OMBRE_NAME] = "ombre" }, nil, M.BarTexture)
    for i = 1, #rest do
        if not M.TEXTURES[rest[i].value] then items[#items + 1] = rest[i] end
    end
    return items
end

function M.FontItems()
    local items = { { text = L["Default (follows client language)"], value = "DEFAULT" } }
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM then
        local ok, list = pcall(LSM.List, LSM, "font")
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                items[#items + 1] = { text = name, value = name }
            end
        end
    end
    return items
end

-- 套字型：fs, size, flags（"OUTLINE" 等）
function M.SetFont(fs, size, flags, fontToken)
    fs:SetFont(M.Font(fontToken), size or 12, flags or "")
end

-- 疊在長條上的小字用：字級先乘 UIParent 縮放、區域本身忽略父層縮放 →
-- 字形直接落在實體像素格上。小字級（9-10）不這樣做會糊成一團
function M.SetPixelFont(fs, size, flags, fontToken)
    local scale = UIParent:GetEffectiveScale()
    if not scale or scale <= 0 then scale = 1 end
    fs:SetFont(M.Font(fontToken), (size or 12) * scale, flags or "")
    if fs.SetIgnoreParentScale then fs:SetIgnoreParentScale(true) end
end

-- 不可打斷盾牌貼圖。內建四款高解析 PNG（取自 Platynator 的 DPI144 資產，
-- 複製進本插件 Media 才不會被上游更新洗掉），外加暴雪內建 atlas。
M.SHIELD_STYLES = {
    { text = L["Shield (Blizzard HD)"], value = "blizzard" },
    { text = L["Shield (Gradient)"],         value = "gradient" },
    { text = L["Shield (Soft)"],         value = "soft" },
    { text = L["Shield (Bold)"],         value = "gw2" },
    { text = L["Blizzard Built-in (Nameplate)"],   value = "atlas" },
}
local SHIELD_FILES = {
    blizzard = MEDIA_PATH .. "shield-blizzard.png",
    gradient = MEDIA_PATH .. "shield-gradient.png",
    soft     = MEDIA_PATH .. "shield-soft.png",
    gw2      = MEDIA_PATH .. "shield-gw2.png",
}
function M.SetShieldTexture(tex, style)
    style = style or "blizzard"
    if style == "atlas" then
        tex:SetTexture(nil)
        tex:SetAtlas("nameplates-InterruptShield")
        return
    end
    tex:SetTexture(SHIELD_FILES[style] or SHIELD_FILES.blizzard)
end

-- SetJustifyV 只吃 TOP/MIDDLE/BOTTOM；舊設定值慣用 "CENTER"，統一重映射
-- （不映射會直接 Lua error，而且炸在 build 迴圈裡）
function M.JustifyV(v)
    if v == "CENTER" then return "MIDDLE" end
    return v or "TOP"
end

-- 1px 細邊框：backdrop 純白貼圖上黑色。edgeOnly 時不填背景。
-- borderSize 讀 global 設定（預設 1）。
function M.ApplyBorder(frame, borderColor, borderSize)
    local size = borderSize or (ns.db and ns.db.global.borderSize) or 1
    if size <= 0 then
        if frame.SetBackdrop then frame:SetBackdrop(nil) end
        return
    end
    frame:SetBackdrop({ edgeFile = M.WHITE8X8, edgeSize = M.BorderInset(size) })
    M.NoSnapBackdrop(frame)
    local c = borderColor or (ns.db and ns.db.global.borderColor) or { r = 0, g = 0, b = 0, a = 1 }
    frame:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
end

-- 邊框實際佔掉的厚度（版面單位）。
-- ⚠ 內容內縮一定要用這個、不能直接用 borderSize：backdrop 的 edgeSize 走 P.Pixel
-- （把 N 個實體像素換算回版面單位），在 Retina／UI 縮放 > 1 的機器上 P.Pixel(1) < 1，
-- 內容卻內縮整整 1 → 邊框內緣和內容外緣對不上，中間露出一圈次像素縫（實測：Mac 上
-- 血條四周有一條若隱若現的細縫）。兩邊都用這個值就永遠貼齊。
function M.BorderInset(borderSize)
    local size = borderSize or (ns.db and ns.db.global.borderSize) or 1
    if size <= 0 then return 0 end
    return ns.P.Pixel(size)
end

-- 關像素貼齊（共用層 P.NoSnap）：框停在小數座標時引擎會把每張貼圖各自捨入，1px 邊
-- 整條變 0 或 2、底／填充跟邊差一格。邊框、跟邊相接的底／填充／圖示、StatusBar 一律過這支；
-- 只用在自己建的物件上。規則：.claude/notes/wow-1px-border-rules.md
function M.NoSnap(obj) return ns.P.NoSnap(obj) end
-- BackdropTemplate 的九張貼圖（SetBackdrop 之後才存在）
function M.NoSnapBackdrop(frame) return ns.P.NoSnapBackdrop(frame) end
