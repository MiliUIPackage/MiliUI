------------------------------------------------------------
-- 媒體：在地化字型、長條材質、職業色
--
-- 零資產檔：材質只用暴雪內建的 WHITE8X8，字型走暴雪內建路徑，圖示用暴雪的
-- 專精 fileID 與職業 sprite。有裝 LibSharedMedia 就多開放玩家自己的字型／材質。
------------------------------------------------------------
local _, ns = ...

ns.Media = {}
local M = ns.Media

M.WHITE8X8 = "Interface\\Buttons\\WHITE8X8"

-- 關像素貼齊（共用層 P.NoSnap／P.NoSnapBackdrop）：自己畫的 1px 邊、細線、跟邊框相接的底／填充／圖示
-- 停在小數座標時會被引擎捨入成 0 或 2px。只用在自己建的物件上
M.NoSnap = ns.P.NoSnap
M.NoSnapBackdrop = ns.P.NoSnapBackdrop

-- 預設字型＝暴雪當前客戶端的標準字型 STANDARD_TEXT_FONT（Blizzard_Fonts_Shared 依語系設好：
-- zhTW blei00d、zhCN ARKai_T、koKR 2002、ruRU FRIZQT___CYR、其餘 FRIZQT__）。不要自己照語系挑——
-- 寫死 FRIZQT__ 在中文／韓文會變方框、在俄文變錯字。全域是 nil 才退回 FRIZQT__
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
M.DEFAULT_FONT = DEFAULT_FONT

local function LSM()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end
M.LSM = LSM

-- token → 字型路徑；nil / "default" = 在地化字型
--
-- 解出來的路徑記一份：Win.SetFont 是每列每次重排都會叫的，選了 LSM 字型時
-- 每次都要 LibStub ＋ Fetch 一趟。**只快取問到的**，問不到不記 ——
-- 註冊那支字型的插件可能比我們晚載入，記了 nil 就永遠退成預設字型。
local _fontCache = {}

function M.Font(token)
    if not token or token == "default" or token == "DEFAULT" then return DEFAULT_FONT end
    local cached = _fontCache[token]
    if cached then return cached end
    local lsm = LSM()
    if lsm then
        local path = lsm:Fetch("font", token, true)
        if path then
            _fontCache[token] = path
            return path
        end
    end
    return DEFAULT_FONT
end

------------------------------------------------------------
-- 內建材質：檔案自己帶、註冊也自己做（做法與 MiliUI_UnitFrames 一致）
--
-- satin 是套組共用的預設長條材質 MiliUI Satin（Media/miliui_satin.png，技能 miliui-satin-texture 的腳本畫的），
-- 跟頭像框架用的是同一個檔（md5 相同）；2026-10-16 取代自帶的 TukTex，舊 token "tuktex" 當別名（v6 值閘遷移）。
-- **自己帶一份而不是指到 MiliUI_UnitFrames 的路徑**：這些插件是單體發佈的，
-- 玩家可能只裝這一支，指過去就會是一條空白的條。
--
-- 解析順序一律「先查自己的表、查不到才問 LSM」：token 若只存在於 LSM，
-- 那個註冊它的插件一被移除或改名，這裡就會撲空。
------------------------------------------------------------
local MEDIA_PATH = "Interface\\AddOns\\MiliUI_DamageMeters\\Media\\"

M.TEXTURES = {
    satin  = MEDIA_PATH .. "miliui_satin.png",
    tuktex = MEDIA_PATH .. "miliui_satin.png",   -- 舊 token 別名
    ombre  = MEDIA_PATH .. "miliui_ombre.png",   -- MiliUI Ombre（漸染）：這張是左暗右亮的灰階底，「左濃右原色」是疊層（M.PaintBar）
}
M.DEFAULT_TEXTURE = M.TEXTURES.satin

-- 登記到 LSM 用的顯示名。加前綴是因為 LSM **撞名會被拒絕**，而且失敗是靜默的。
-- 跟 MiliUI_UnitFrames 用同一個名字是刻意的：兩邊是同一張圖，共用一個條目
-- 才不會在別人的材質選單裡出現兩筆長得一樣的東西。誰先載入誰註冊成功，
-- 另一邊靜默失敗——但兩邊解析 token 都走自己的 M.TEXTURES，不受影響。
local LSM_NAME = "MiliUI Satin"
M.LSM_NAME = LSM_NAME
-- 漸染也登記出去（別的插件選到它只會拿到那張直向明暗的圖；雙色漸層是 M.PaintBar 畫的）
local OMBRE_NAME = "MiliUI Ombre"

local lsmDone = false
function M.RegisterSharedMedia()
    if lsmDone then return end
    local lsm = LSM()
    if not lsm then return end        -- 沒裝就算了，我們本來就不靠它
    lsmDone = true
    pcall(lsm.Register, lsm, "statusbar", LSM_NAME, M.TEXTURES.satin)
    pcall(lsm.Register, lsm, "statusbar", OMBRE_NAME, M.TEXTURES.ombre)
end
M.RegisterSharedMedia()               -- LSM 若比我們晚載入，登入時會再叫一次

-- token → 長條材質路徑
function M.BarTexture(token)
    if not token then return M.DEFAULT_TEXTURE end
    if token == "solid" then return M.WHITE8X8 end
    local own = M.TEXTURES[token]
    if own then return own end
    if token == LSM_NAME then return M.TEXTURES.satin end   -- 別人選了我們登記的名字
    if token == OMBRE_NAME then return M.TEXTURES.ombre end
    local lsm = LSM()
    if lsm then
        local path = lsm:Fetch("statusbar", token, true)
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
-- 「這條是不是漸染」看**那條長條實際套的材質**：吃設定值（token "ombre"／登記名）
-- 或解析後的路徑（Win.ApplyBarStyle 記在 bar._texPath 的那個）都行，不去讀某個全域設定。
function M.IsOmbre(token)
    return token == "ombre" or token == OMBRE_NAME or token == M.TEXTURES.ombre
end

-- 長條填充貼圖的上色統一走這支：token 是漸染就交給疊層，否則照舊 SetVertexColor（順手把疊層收掉）。
function M.PaintBar(tex, r, g, b, a, token)
    if not tex then return end
    local MM = ns.MiliMedia
    local bar = MM and MM.OmbrePaint and tex.GetParent and tex:GetParent()
    if bar then
        if M.IsOmbre(token) and MM.OmbrePaint(bar, r, g, b, a) then return end
        MM.OmbreClear(bar)
    end
    tex:SetVertexColor(r, g, b, a)
end

------------------------------------------------------------
-- 設定面板的材質／字型清單
--
-- ⚠ 一定要是**函式**、不能是檔案層的常數表：LibSharedMedia 可能比我們晚載入，
-- 而且別的插件會一路註冊到 PLAYER_LOGIN 之後。開分頁那一刻才求值才列得全。
------------------------------------------------------------
-- 米利的材質永遠排最上面、中文客戶端顯示「米利UI: 緞面」（名冊、譯名、順序在 Libs/MiliUIMedia.lua，全套組同一套規則）
-- → 純色 → LSM 的。自己帶檔的那張不靠 LSM 也列得出來，存的是 token "satin"；
-- LSM 清單裡的 LSM_NAME 是我們自己登記出去的同一個檔，名冊會把它併成同一項、不會出現兩筆。
function M.BarTextureItems()
    local list
    local lsm = LSM()
    if lsm then
        local ok, got = pcall(lsm.List, lsm, "statusbar")
        if ok and type(got) == "table" then list = got end
    end
    local items, rest = ns.MiliMedia.TextureItems(list, { [LSM_NAME] = "satin", [OMBRE_NAME] = "ombre" }, nil, M.BarTexture)
    items[#items + 1] = { text = ns.L["Solid"], value = "solid" }
    for i = 1, #rest do
        if not M.TEXTURES[rest[i].value] then items[#items + 1] = rest[i] end
    end
    return items
end

function M.FontItems()
    local items = { { text = ns.L["Default (localized)"], value = "default" } }
    local lsm = LSM()
    if lsm then
        local ok, list = pcall(lsm.List, lsm, "font")
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                items[#items + 1] = { text = name, value = name }
            end
        end
    end
    return items
end

------------------------------------------------------------
-- 職業色
--
-- ⚠ classFile 在 12.1 可能是秘密值。查表前一律先擋——
--   RAID_CLASS_COLORS[secret] 會丟 "cannot be indexed with secret keys"。
--   拿不到就回 nil，讓呼叫端自己決定退什麼色（不要在這裡偷偷退成盜賊黃）。
------------------------------------------------------------
local issecret = ns.Secret.IsSecret
M.IsSecret = issecret

function M.ClassColor(classFile)
    if not classFile or classFile == "" or issecret(classFile) then return nil end
    local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[classFile])
        or RAID_CLASS_COLORS[classFile]
    if not c then return nil end
    return c.r, c.g, c.b
end

-- 玩家自己的職業色 = 這支插件的強調色（跟 MiliUIWidgets 的 Env.Accent 同一個來源）
local ar, ag, ab = 0.7, 0.7, 0.7
do
    local r, g, b = M.ClassColor(ns.playerClass)
    if r then ar, ag, ab = r, g, b end
end

function M.Accent()
    return ar, ag, ab
end

-- 自訂職業色插件（例如 Cell）在載入後會改 CUSTOM_CLASS_COLORS；重新取一次
-- 並通知各視窗重畫，玩家不必 /reload
function M.RefreshAccent()
    local r, g, b = M.ClassColor(ns.playerClass)
    if r then ar, ag, ab = r, g, b end
    ns.Fire("ColorsChanged")
end
