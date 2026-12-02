------------------------------------------------------------
-- 種族鏡頭表的編輯介面（/muf cam 不帶參數；設定頁「頭像」那一節也有一顆按鈕）
--
-- 鬥陣特攻（六角頭像）的 3D 頭像框很窄，同一組鏡頭換個種族構圖就跑掉（見 Elements/Portrait.lua 的 RACE_CAM）。
-- 這扇視窗是**給玩家用的**（2026-12-02 使用者：「改動要及時 apply 到實際頭像上，玩家可以自行調整所有種族的 cam 位置」）：
--   一個種族、一個體型地調，值當場寫進帳號層存檔（MiliUI_UnitFrames_DB.raceCam，蓋過內建 RACE_CAM），
--   畫面上同種族同體型的頭像跟著動（ns.RaceCamData.Repaint，拖滑桿每一格都套）。
--   開窗先選畫面上那個人的種族（目標是玩家角色就目標，否則自己；原本一律開在清單第一個「人類」，不是人類的玩家
--   拉了滑桿看不到自己的頭像動）；清單與欄標題標出「畫面上」有的種族體型。
--   「匯出鏡頭表」把整張存檔印成 Lua：分享給別人、或寫回內建的 RACE_CAM 當新的預設。
--
-- 版面（數字見下面的常數）：
--   上：標題（可拖）＋ 關閉鈕；一行灰字說明
--   左：種族清單（28 列，在地名；有存過值的列尾一個小點）。點一列 ⇒ 右邊換成那個種族
--   右：「體型 1」「體型 2」兩欄，每欄一顆 1:1 的六角頭像預覽 ＋ 五條滑桿（3D 鏡頭／左右／上下／距離／模型寬度）＋「還原」＋「換範例」
--   下：「匯出鏡頭表」＋「關閉」；匯出的 Lua 開在視窗裡的複製框
--
-- 預覽＝**真的頭像元件**（feedback：預覽要走實際的繪製函式）：
--   每欄一個迷你單位框（uf.isPreview），db 只放鬥陣特攻 2 玩家大框那一份的頭像（Styles.Build("player", "ow2")）
--   與等級牌那一條文字，照真實框的流程 ns.BuildElements → ns.Refresh：頭像走 Elements/Portrait.lua 的 Build／Update
--   （六角底色、「∧」在模型後面、模型 L＋1、前框與 V 形底板 L＋2、柔光、等級牌全部是同一批函式畫的），
--   鏡頭走同一支 ApplyCamera（存檔 ＞ 內建 ＞ 頭像設定）。樣本只餵假狀態：
--     uf.camSample ＝ { display ＝ 範例模型的 displayID（SetDisplayInfo，同種族 NPC，見 RACES）、key ＝ 種族／形態、sex ＝ 2／3 }
--     假 cache（等級 ＝ 玩家等級）、單位色 ＝ 玩家職業色（Shapes.TintUnitDecor，同血條上色那一處）
--   1:1：預覽框的有效縮放 ＝ UIParent × 玩家框的縮放（ns.FrameScale，同 Core/UnitFrame.lua 的 ApplyFramePosition），
--     跟視窗自己的縮放無關（SetScale ＝ 目標有效縮放 ÷ 父框有效縮放）⇒ 視窗裡的六角跟畫面上的玩家框一樣大
--
-- ⚠ 層級：頭像元件的層級是**絕對值**（柔光 1、頭像框 ≈ 20、模型 21、前框 22、等級牌 43），不跟著父框走。
--   所以這扇視窗不開 toplevel（不用 W.CreateTitleBar）、面板本身墊在 level 0：toplevel 會把整扇視窗併成一層、
--   點一下 Raise 就把面板底抬到預覽上面（.claude/notes/wow-toplevel-flattens-child-strata.md）。
--   跟樣式庫一樣掛 UIParent、strata FULLSCREEN（蓋在設定視窗上面）。複製框開在 level 100 以上，蓋住預覽；
--   3D 模型不吃 2D 的疊層（.claude/notes/wow-3d-model-ignores-strata.md）⇒ 複製框開著時預覽的 alpha 歸零
-- 戰鬥中照常可用：全是自己的框，不碰受保護的東西
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W
local P = ns.P

ns.RaceCamUI = {}
local UI = ns.RaceCamUI

------------------------------------------------------------
-- 種族（wago.tools 的 ChrRaces／ChrRaceXChrModel／ChrModel，2026-12-01）
--   key ＝ UnitRace 的第二個回傳（形態另開 key，執行期看模型檔編號，見 Elements/Portrait.lua 的 CAM_FORMS）
--   race ＝ C_CreatureInfo.GetRaceInfo 的 raceID（拿在地名，不用翻）；form ＝ 形態（名字 ＝ 本體在地名 ＋「（人形）」）
--   d ＝ 體型 1／體型 2 各四個範例 displayID（SetDisplayInfo；「換範例」輪流）。
--     ⚠ 不能用 ChrModel 的 displayID：玩家種族的貼圖是自訂外觀當場合成的，那個 displayID 只有模型、整隻白色剪影（2026-12-02 實機）。
--     改挑**同種族的 NPC**（貼圖烘好的）：wago.tools 的 CreatureDisplayInfo／CreatureDisplayInfoExtra／NpcModelItemSlotDisplayInfo
--     （2026-12-02），條件 ＝ 模型檔跟玩家同一顆（CreatureModelData.FileDataID ＝ ChrModel 那顆 ⇒ 鏡頭一樣）、有烘焙貼圖、
--     縮放 1、不分職業、沒有頭盔（看得到頭）、沒有肩甲與披風、有上衣；照編號排好後平均挑四個（不要四個都是同一批 NPC）。
--     龍希爾龍形兩個體型是同一顆模型，女性只有一個合格 ⇒ 用男性的補滿；狼人人形 ＝ 人類的模型、人類的 NPC
-- 順序：照 raceID（＝ 暴雪開放的先後：經典十族、狼人、熊貓人、同盟種族、龍希爾、土靈、哈拉尼爾），
--   形態緊接在本體後面（狼人 → 狼人（人形）、龍希爾 → 龍希爾（人形））：調形態時要拿本體對照
------------------------------------------------------------
local RACES = {
    { key = "Human",              race = 1,  d = { { 1288, 9285, 33798, 81867 },     { 176, 18276, 47219, 85897 } } },
    { key = "Orc",                race = 2,  d = { { 1139, 6006, 29951, 53894 },     { 1319, 17666, 35236, 64994 } } },
    { key = "Dwarf",              race = 3,  d = { { 115, 3921, 22446, 45152 },      { 1286, 9264, 35125, 70310 } } },
    { key = "NightElf",           race = 4,  d = { { 1285, 7026, 33564, 72169 },     { 1700, 9249, 29799, 69946 } } },
    { key = "Scourge",            race = 5,  d = { { 1027, 3676, 16794, 61624 },     { 1029, 4123, 24199, 62986 } } },
    { key = "Tauren",             race = 6,  d = { { 1624, 4542, 18183, 46328 },     { 1905, 10092, 29330, 64916 } } },
    { key = "Gnome",              race = 7,  d = { { 1832, 16448, 34985, 77450 },    { 3106, 28432, 77662, 77816 } } },
    { key = "Troll",              race = 8,  d = { { 1976, 6590, 29648, 67502 },     { 1882, 15570, 37682, 81884 } } },
    { key = "Goblin",             race = 9,  d = { { 6882, 13356, 35555, 86940 },    { 7175, 31896, 49042, 119916 } } },
    { key = "BloodElf",           race = 10, d = { { 15515, 18982, 43034, 136696 },  { 15510, 18910, 56617, 136769 } } },
    { key = "Draenei",            race = 11, d = { { 16199, 18328, 52484, 61231 },   { 16200, 18555, 53364, 62115 } } },
    { key = "Worgen",             race = 22, d = { { 30234, 33489, 36785, 88791 },   { 32751, 35337, 46676, 90791 } } },
    { key = "WorgenHuman",        race = 22, form = true,
                                             d = { { 1288, 9285, 33798, 81867 },     { 176, 18276, 47219, 85897 } } },
    { key = "Pandaren",           race = 24, d = { { 39601, 40982, 42631, 44681 },   { 39791, 42235, 44024, 45352 } } },
    { key = "Nightborne",         race = 27, d = { { 81832, 82781, 83223, 93430 },   { 82257, 83040, 85804, 108865 } } },
    { key = "HighmountainTauren", race = 28, d = { { 81642, 82732, 91655, 93423 },   { 82140, 82820, 91707, 126399 } } },
    { key = "VoidElf",            race = 29, d = { { 80975, 83232, 136387, 136407 }, { 82409, 91615, 136384, 136409 } } },
    { key = "LightforgedDraenei", race = 30, d = { { 76952, 82587, 91743, 138687 },  { 76700, 82586, 91740, 129326 } } },
    { key = "ZandalariTroll",     race = 31, d = { { 76996, 80539, 82606, 86905 },   { 77576, 80540, 82604, 86098 } } },
    { key = "KulTiran",           race = 32, d = { { 78957, 82852, 85898, 88758 },   { 77936, 84743, 87611, 91495 } } },
    { key = "DarkIronDwarf",      race = 34, d = { { 81228, 93413, 123376, 123651 }, { 79872, 92343, 123377, 123649 } } },
    { key = "Vulpera",            race = 35, d = { { 78401, 80609, 84409, 85744 },   { 79314, 80707, 85321, 93385 } } },
    { key = "MagharOrc",          race = 36, d = { { 86336, 92334, 111814, 139686 }, { 86337, 91659, 93434, 127212 } } },
    { key = "Mechagnome",         race = 37, d = { { 90806, 91210, 91706, 92921 },   { 90797, 91208, 91937, 94028 } } },
    -- 龍希爾（喚能師）：龍形兩個體型是同一顆模型
    { key = "Dracthyr",           race = 52, d = { { 104619, 106246, 108575, 110676 }, { 109261, 106048, 108452, 110646 } } },
    { key = "DracthyrVisage",     race = 52, form = true,
                                             d = { { 111221, 112798, 112800, 136498 }, { 111206, 112797, 114071, 140386 } } },
    { key = "EarthenDwarf",       race = 84, d = { { 114851, 117778, 120299, 120935 }, { 117678, 120553, 121186, 121791 } } },
    -- ⚠ token 的拼法就是 Harronir（不是 Haranir）
    { key = "Harronir",           race = 86, d = { { 117242, 131738, 137832, 139569 }, { 117243, 131636, 137354, 139829 } } },
}
local SEXES = { 2, 3 }          -- UnitSex：2 ＝ 體型 1、3 ＝ 體型 2

local FIELDS = {
    { k = "zoom", label = L["3D zoom"],          lo = 0,   hi = 1, step = 0.01 },
    { k = "x",    label = L["Model horizontal"], lo = -1,  hi = 1, step = 0.01 },
    { k = "y",    label = L["Model vertical"],   lo = -1,  hi = 1, step = 0.01 },
    { k = "dist", label = L["Camera distance"],  lo = 0.5, hi = 2, step = 0.05 },
    -- 模型框寬 ÷ 頭像寬（預設 Shapes.HEX_MODEL_W ＝ 1，2026-12-02 使用者改的）：兩條直邊落在環的側邊底下。
    -- 上限 1.1：兩條直邊還在環的外緣以內（隊伍框 18.11 對外緣 18.19 是最緊的一個 ⇒ 不到 1.15）；下緣往上收到 1.1 也還在
    -- 等級牌頂以下（Core/Shapes.lua 的 HexModelBox）
    { k = "width", label = L["Model width"],     lo = 0.4, hi = 1.1, step = 0.01 },
}

-- 版面（視窗單位）
local PAD      = 14
local LIST_W   = 170          -- 左邊清單（含捲動條 20）
local ROW_H    = 22
local COL_W    = 236          -- 右邊一欄
local GAP      = 12
local WIN_W    = PAD + LIST_W + GAP + 2 * COL_W + GAP + PAD     -- 14 ＋ 170 ＋ 12 ＋ 472 ＋ 12 ＋ 14 ＝ 694
local HINT_Y   = 36           -- 灰字的頂（標題 22 ＋ 留白）；內容從灰字底下 8 起（灰字幾行照語系量，見 Open）
local BOTTOM   = 44           -- 底下按鈕列
local LABEL_W  = 70           -- 滑桿左邊的字
local SL_ROW   = 26           -- 一條滑桿佔的高
local BTN_H    = 22
local SLOT_PAD = 6            -- 預覽格上下各留

local win, list, cols, exportBox
local current = RACES[1]
local onScreen = {}           -- ns.RaceCamData.OnScreen() 的結果：{ [key] = { [sex] = true } }，RefreshList 時更新

local function RaceName(r)
    local info = C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(r.race)
    local n = info and info.raceName or r.key
    if r.form then n = L["%s (human form)"]:format(n) end
    return n
end

------------------------------------------------------------
-- 預覽用的頭像設定：鬥陣特攻 2 玩家大框那一份（頭像 ＋ 等級牌）。
-- 迷你框的大小 ＝ 六角外框（頭像矩形與六角同心：外框寬 ＝ 2 × 頭像 x ＋ 頭像寬，高同理）。
-- 每次開窗重算（樣式的數字改過也跟得上），回傳 db 與頭頂凸出框頂的量（預覽格要留的上緣）
------------------------------------------------------------
local function TemplateDB()
    local u = ns.Styles and ns.Styles.Build("player", "ow2")
    local p = u and u.elements and u.elements.portrait
    if type(p) ~= "table" then return nil end
    local badge
    for _, t in ipairs(u.elements.texts or {}) do
        if type(t) == "table" and t.pattern == "[level]" then badge = t end
    end
    local px, py = tonumber(p.x) or 0, -(tonumber(p.y) or 0)
    local hw, hh = 2 * px + (p.w or 0), 2 * py + (p.h or 0)
    local db = { frame = { w = hw, h = hh, panel = false }, elements = { portrait = p, texts = { badge } } }
    -- 頭頂凸出框頂 ＝ popout −（頭像頂離框頂）；柔光每邊凸出 0.1 × 外框高（Core/Shapes.lua 的 HEX_GLOW_PAD）
    local prot = math.max(0, (tonumber(p.popout) or 0) - py)
    local glow = (ns.Shapes.HEX_GLOW_PAD or 0.1) * hh
    return db, hw, hh, prot, glow
end

-- 預覽框的縮放：有效縮放 ＝ UIParent × 玩家框的縮放（1:1，見檔頭）
local function PreviewScale(parent)
    local udb = ns.GetUnitDB and ns.GetUnitDB("player")
    local s = ns.FrameScale(udb and udb.frame)
    local pe = parent:GetEffectiveScale()
    if not pe or pe <= 0 then return s end
    return UIParent:GetEffectiveScale() * s / pe
end

local function PlayerLevel()
    local lv = UnitLevel("player")
    if ns.IsSecret(lv) or type(lv) ~= "number" or lv <= 0 then return 80 end
    return lv
end

------------------------------------------------------------
-- 一欄：預覽 ＋ 滑桿 ＋ 還原
------------------------------------------------------------
local function Portrait(col)
    local uf = col.uf
    return uf and uf.elements and uf.elements.portrait, uf and uf.db and uf.db.elements and uf.db.elements.portrait
end

-- 換種族（模型換）：同 Update 的「換人」──displayID 不同 key 就不同、自己重載
-- 只改鏡頭（拖滑桿）：key 一樣 ⇒ Update 走「只重套鏡頭」那條，不閃
local function PaintPreview(col)
    local f, edb = Portrait(col)
    if not (f and edb) then return end
    ns.Elements.portrait.update(col.uf, edb, "portrait")
end

local function SyncSliders(col)
    local _, edb = Portrait(col)
    local c = ns.RaceCamData.Resolve(edb, current.key, col.sex)
    for _, s in ipairs(col.sliders) do s:SetValue(c[s.field]) end
    col.revert:SetEnabled(ns.RaceCamData.HasSaved(current.key, col.sex))
end

-- 欄標題：「體型 1」；畫面上有這個種族這個體型的頭像 ⇒ 後面接灰字「畫面上」（拉這一欄的滑桿，那些頭像會跟著動）
local function PaintHead(col)
    local name = col.sex == 2 and L["Body type 1"] or L["Body type 2"]
    local here = onScreen[current.key] and onScreen[current.key][col.sex]
    col.head:SetText(here and (name .. "  |cff999999" .. L["On screen"] .. "|r") or name)
end

local RefreshList, SetSample     -- 前向宣告

-- commit ＝ 放開滑桿／數字框按 Enter（W.CreateSlider 的 afterChange）：值跟現在生效的一樣就不寫
-- （只是點一下滑桿，不該把內建／設定的值抄進存檔、亮起「有存過」的小點）
local function OnField(col, field, v, commit)
    if type(v) ~= "number" then return end
    if commit then
        local _, edb = Portrait(col)
        local c = ns.RaceCamData.Resolve(edb, current.key, col.sex)
        if c[field] == v then return end
    end
    ns.RaceCamData.Set(current.key, col.sex, field, v)
    PaintPreview(col)
    ns.RaceCamData.Repaint()        -- 畫面上同種族同體型的頭像跟著動（只重套鏡頭，不重載模型）
    col.revert:SetEnabled(true)
    RefreshList()
end

local function BuildColumn(parent, index)
    local col = { sex = SEXES[index], sliders = {}, sample = 1 }
    local x = PAD + LIST_W + GAP + (index - 1) * COL_W
    col.x = x

    col.head = parent:CreateFontString(nil, "OVERLAY")
    col.head:SetFontObject(W.fontNormal)
    PaintHead(col)

    -- 預覽格：視窗自己的底色上再墊一塊深一點的（畫在面板 level 0 的貼圖上，預覽元件全部在它上面）
    col.slotBg = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    col.slotBg:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    col.slotBg:SetVertexColor(0, 0, 0, 0.35)
    col.slot = CreateFrame("Frame", nil, parent)

    for i, fd in ipairs(FIELDS) do
        local label = parent:CreateFontString(nil, "OVERLAY")
        label:SetFontObject(W.fontSmall)
        label:SetJustifyH("LEFT")
        label:SetWidth(LABEL_W)
        label:SetText(fd.label)
        local s = W.CreateSlider(parent, fd.lo, fd.hi, COL_W - LABEL_W - 4, fd.step,
            function(v) OnField(col, fd.k, v) end,
            function(v) OnField(col, fd.k, v, true) end)
        s.field, s.label = fd.k, label
        col.sliders[i] = s
    end

    col.revert = W.CreateButton(parent, L["Revert"], "normal", 80, BTN_H)
    W.FitButton(col.revert, 80, BTN_H)
    col.revert:SetScript("OnClick", function()
        ns.RaceCamData.Clear(current.key, col.sex)
        SyncSliders(col)
        PaintPreview(col)
        ns.RaceCamData.Repaint()
        RefreshList()
    end)
    -- 換範例：同種族同體型的下一個 NPC（RACES 的 d，四個輪流）；範例長得怪（造型、髮型擋臉）時換一個對照
    col.next = W.CreateButton(parent, L["Next sample"], "normal", 80, BTN_H)
    W.FitButton(col.next, 80, BTN_H)
    col.next:SetScript("OnClick", function()
        col.sample = col.sample + 1
        SetSample(col)
    end)
    return col
end

-- 排一欄（預覽格高照縮放算，所以每次開窗都重排）
local function LayoutColumn(parent, col, top, slotH)
    col.head:ClearAllPoints()
    col.head:SetPoint("TOPLEFT", parent, "TOPLEFT", col.x, -top)
    local y = top + 20
    col.slot:ClearAllPoints()
    col.slot:SetPoint("TOPLEFT", parent, "TOPLEFT", col.x, -y)
    P.Size(col.slot, COL_W, slotH)
    col.slotBg:ClearAllPoints()
    col.slotBg:SetAllPoints(col.slot)
    y = y + slotH + 8
    for _, s in ipairs(col.sliders) do
        s.label:ClearAllPoints()
        s.label:SetPoint("LEFT", parent, "TOPLEFT", col.x, -(y + 10))
        s:ClearAllPoints()
        s:SetPoint("LEFT", parent, "TOPLEFT", col.x + LABEL_W + 4, -(y + 10))
        y = y + SL_ROW
    end
    col.revert:ClearAllPoints()
    col.revert:SetPoint("TOPLEFT", parent, "TOPLEFT", col.x, -(y + 4))
    col.next:ClearAllPoints()
    col.next:SetPoint("LEFT", col.revert, "RIGHT", 6, 0)
    return y + 4 + BTN_H
end

------------------------------------------------------------
-- 預覽（真的頭像元件，見檔頭）
------------------------------------------------------------
local function EnsurePreview(col, db, hw, hh, prot)
    local uf = col.uf
    if not uf then
        uf = CreateFrame("Frame", nil, col.slot)
        uf.isPreview = true
        uf.unit = "player"            -- 安全 token；範例走 SetDisplayInfo，不會拿去查
        uf.unitKey = "player"
        uf.elements = {}
        uf.cache = { pc = true, isPlayer = true, name = "", level = PlayerLevel() }
        col.uf = uf
    end
    uf.db = db
    uf.cache.level = PlayerLevel()
    local k = PreviewScale(col.slot)
    uf:SetScale(k)
    uf:SetSize(hw, hh)
    uf:ClearAllPoints()
    -- 頭頂凸出的那一截留在格子裡。位移是預覽框自己的單位（會再乘 k）⇒ 格子的留白 SLOT_PAD（視窗單位）先除回去
    uf:SetPoint("TOP", col.slot, "TOP", 0, -(prot + SLOT_PAD / k))
    -- 單位色（六角框、柔光、底色）＝ 玩家職業色：先記下再建（登記時就上這個色），建完再刷一次
    local c = ns.AccentColor()
    ns.Shapes.TintUnitDecor(uf, c.r, c.g, c.b)
    ns.BuildElements(uf)
    ns.Shapes.TintUnitDecor(uf, c.r, c.g, c.b)
    uf:Show()
end

SetSample = function(col)
    local uf = col.uf
    if not uf then return end
    local list = current.d[col.sex == 2 and 1 or 2]
    if col.sample > #list then col.sample = 1 end
    uf.camSample = { display = list[col.sample], key = current.key, sex = col.sex }
    local f = Portrait(col)
    if f then f.modelKey = nil end     -- 視窗關過（模型被藏起來就丟了）或換了種族：一律重載
    ns.Refresh(uf, "unitchanged", true)
end

------------------------------------------------------------
-- 清單
------------------------------------------------------------
local function PaintRow(row)
    local sel = row.race == current
    if sel then
        row.bg:SetVertexColor(W.Accent(0.45))
        row.bg:Show()
    elseif row.hot then
        row.bg:SetVertexColor(1, 1, 1, 0.08)
        row.bg:Show()
    else
        row.bg:Hide()
    end
end

local function SelectRace(r)
    if current ~= r then
        for _, col in ipairs(cols) do col.sample = 1 end
    end
    current = r
    win.raceTitle:SetText(RaceName(r))
    for _, col in ipairs(cols) do
        SyncSliders(col)
        SetSample(col)
    end
    RefreshList()
end

local function BuildRow(row)
    row:EnableMouse(true)
    row.bg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.bg:SetAllPoints()
    row.bg:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    row.bg:Hide()
    row.text = row:CreateFontString(nil, "OVERLAY")
    row.text:SetFontObject(W.fontNormal)
    row.text:SetPoint("LEFT", 8, 0)
    row.text:SetPoint("RIGHT", -16, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    -- 畫面上有這個種族（任一體型）：名字後面接灰字「畫面上」（同欄標題）
    row.tag = row:CreateFontString(nil, "OVERLAY")
    row.tag:SetFontObject(W.fontSmall)
    row.tag:SetTextColor(0.6, 0.6, 0.6)
    row.tag:SetPoint("RIGHT", -16, 0)
    row.tag:SetText(L["On screen"])
    -- 有存過值：列尾一個職業色小點
    row.dot = row:CreateTexture(nil, "OVERLAY")
    row.dot:SetTexture("Interface\\BUTTONS\\WHITE8X8")
    row.dot:SetSize(P.Scale(5), P.Scale(5))
    row.dot:SetPoint("RIGHT", -7, 0)
    row.dot:SetVertexColor(W.Accent(1))
    row:SetScript("OnEnter", function(self) self.hot = true PaintRow(self) end)
    row:SetScript("OnLeave", function(self) self.hot = false PaintRow(self) end)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and self.race and self.race ~= current then SelectRace(self.race) end
    end)
end

local function UpdateRow(row, r)
    row.race = r
    row.text:SetText(RaceName(r))
    row.dot:SetShown(ns.RaceCamData.HasSaved(r.key))
    local here = onScreen[r.key] ~= nil
    row.tag:SetShown(here)
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", 8, 0)
    if here then row.text:SetPoint("RIGHT", row.tag, "LEFT", -4, 0) else row.text:SetPoint("RIGHT", -16, 0) end
    PaintRow(row)
end

RefreshList = function()
    onScreen = ns.RaceCamData.OnScreen()
    if list then list:Update(RACES, UpdateRow) end
    for _, col in ipairs(cols or {}) do PaintHead(col) end
end

-- 清單捲到選中的那一列（置中；開窗時選的是畫面上那個人的種族，可能在清單下半）
local function ScrollToCurrent()
    local sc = list and list.scroll
    if not sc then return end
    for i, r in ipairs(RACES) do
        if r == current then
            local want = (i - 1) * ROW_H - (sc:GetHeight() - ROW_H) / 2
            sc:SetVerticalScroll(math.max(0, math.min(want, sc:GetVerticalScrollRange() or 0)))
            return
        end
    end
end

------------------------------------------------------------
-- 匯出鏡頭表：視窗裡的複製框（level 100 起，蓋在預覽上；開著時預覽 alpha 歸零，理由見檔頭）
------------------------------------------------------------
local function ShowPreviews(on)
    for _, col in ipairs(cols) do
        if col.uf then col.uf:SetAlpha(on and 1 or 0) end
    end
end

local function BuildExport(parent)
    local w, h = WIN_W - 80, 300
    local mask = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    mask:SetAllPoints(parent)
    mask:SetFrameLevel(100)
    mask:EnableMouse(true)
    mask:SetBackdrop({ bgFile = "Interface\\BUTTONS\\WHITE8X8" })
    mask:SetBackdropColor(0.15, 0.15, 0.15, 0.7)
    mask:Hide()

    local box = W.CreateFrame(nil, mask, w, h)
    box:SetFrameLevel(110)
    box:SetBackdropBorderColor(W.Accent(1))
    box:SetPoint("CENTER")

    local title = box:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(W.fontTitle)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText(L["Export (Ctrl+C to copy)"])

    local copy = W.CreateCopyBox(box, w - 28, h - 92, function() return ns.RaceCamData.DumpText() end, L["Copy"])
    copy:SetPoint("TOPLEFT", 14, -40)

    local close = W.CreateButton(box, CLOSE, "normal", 80, BTN_H)
    W.FitButton(close, 80, BTN_H)
    close:SetPoint("BOTTOMRIGHT", -14, 12)
    close:SetScript("OnClick", function() mask:Hide() end)

    mask:SetScript("OnShow", function()
        copy:Refresh()
        ShowPreviews(false)
    end)
    mask:SetScript("OnHide", function() ShowPreviews(true) end)
    mask.copy = copy
    return mask
end

------------------------------------------------------------
-- 視窗
------------------------------------------------------------
local function Build()
    win = W.CreateFrame("MiliUIUF_RaceCam", UIParent, WIN_W, 400)
    win:SetFrameStrata("FULLSCREEN")
    win:SetFrameLevel(0)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:SetBackdropBorderColor(W.Accent(1))
    win:SetPoint("CENTER")
    win:Hide()

    -- 標題（拖這一條移動視窗；不用 W.CreateTitleBar：它會開 toplevel，理由見檔頭）
    local head = CreateFrame("Frame", nil, win)
    head:EnableMouse(true)
    head:SetPoint("TOPLEFT", PAD, -8)
    P.Size(head, WIN_W - 2 * PAD - 28, 22)
    local title = W.CreateSectionTitle(head, L["Race camera table"], WIN_W - 2 * PAD - 28)
    title:SetPoint("TOPLEFT", 0, 0)
    W.MakeDragHandle(head, win, function() win:SetFrameLevel(0) end)

    local x = W.CreateButton(win, "", "red", 20, 20)
    x:SetPoint("TOPRIGHT", -6, -6)
    local xt = x:CreateTexture(nil, "OVERLAY")
    xt:SetTexture("Interface\\Buttons\\UI-StopButton")
    xt:SetSize(12, 12)
    xt:SetPoint("CENTER")
    x:SetScript("OnClick", function() win:Hide() end)

    local hint = win:CreateFontString(nil, "OVERLAY")
    win.hint = hint
    hint:SetFontObject(W.fontSmall)
    hint:SetPoint("TOPLEFT", PAD, -HINT_Y)
    hint:SetWidth(WIN_W - 2 * PAD)
    hint:SetJustifyH("LEFT")
    hint:SetSpacing(2)
    hint:SetText(L["Each race and body type has its own 3D camera for the hexagon portrait. Pick a race on the left and drag the sliders: changes are saved right away and every portrait of that race and body type follows at once. The window opens on your target (or yourself); races shown on screen are marked."])

    list = W.CreateRowList(win, LIST_W, 200, ROW_H, BuildRow)

    win.raceTitle = win:CreateFontString(nil, "OVERLAY")
    win.raceTitle:SetFontObject(W.fontTitle)

    cols = { BuildColumn(win, 1), BuildColumn(win, 2) }

    local gen = W.CreateButton(win, L["Export camera table"], "normal", 120, BTN_H)
    W.FitButton(gen, 120, BTN_H)
    gen:SetPoint("BOTTOMLEFT", PAD + LIST_W + GAP, 12)
    local close = W.CreateButton(win, CLOSE, "normal", 80, BTN_H)
    W.FitButton(close, 80, BTN_H)
    close:SetPoint("BOTTOMRIGHT", -PAD, 12)
    close:SetScript("OnClick", function() win:Hide() end)

    exportBox = BuildExport(win)
    gen:SetScript("OnClick", function() exportBox:Show() end)

    win:SetScript("OnHide", function() exportBox:Hide() end)
    W.CloseOnEscape(win)
    -- 蓋住畫面上的單位框時，它們的 3D 頭像會穿透過來：登記成遮擋來源（同設定視窗、樣式庫）
    if ns.WatchOccluder then ns.WatchOccluder(win) end
end

-- 開窗（已開著就關）。每次開都重排：玩家框的縮放、樣式的數字可能改過
function UI.Open()
    if not win then Build() end
    if win:IsShown() then
        win:Hide()
        return
    end
    local db, hw, hh, prot, glow = TemplateDB()
    if not db then return end
    win:Show()
    win:SetFrameLevel(0)
    -- 內容的頂 ＝ 灰字底下 8（灰字幾行看語系，當場量；量不到先當兩行）
    local hintH = win.hint:GetStringHeight()
    if not hintH or hintH <= 0 then hintH = 28 end
    local top = math.ceil(HINT_Y + hintH + 8)
    win.raceTitle:ClearAllPoints()
    win.raceTitle:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + LIST_W + GAP, -top)
    -- 預覽格高 ＝（頭頂凸出 ＋ 六角外框高 ＋ 底下的柔光）× 預覽框對視窗的縮放 ＋ 上下各留 SLOT_PAD
    local k = PreviewScale(win)
    local slotH = math.ceil((prot + hh + glow) * k + 2 * SLOT_PAD)
    local bottom = top
    for _, col in ipairs(cols) do bottom = LayoutColumn(win, col, top + 24, slotH) end
    local winH = bottom + 12 + BOTTOM
    P.Size(win, WIN_W, winH)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -top)
    P.Size(list, LIST_W, winH - top - BOTTOM - 8)
    for _, col in ipairs(cols) do EnsurePreview(col, db, hw, hh, prot) end
    exportBox:Hide()
    ShowPreviews(true)
    -- 開在畫面上那個人的種族：目標是玩家角色就目標，否則自己（讀不到 ⇒ 照上次選的）
    local key = ns.RaceCamData.Identity("target")
    if not key then key = ns.RaceCamData.Identity("player") end
    for _, r in ipairs(RACES) do
        if r.key == key then
            current = r
            break
        end
    end
    SelectRace(current)
    -- 捲動範圍要等清單內容高度生效（下一幀）才量得到
    C_Timer.After(0, ScrollToCurrent)
end

-- 換目標：重標「畫面上」（目標框的模型載好、記下鏡頭狀態要一點時間 ⇒ 晚一下再量）。不自動換選中的種族：正在調的不被打斷
ns.Events.Register("PLAYER_TARGET_CHANGED", "racecam_onscreen", function()
    if win and win:IsShown() then C_Timer.After(0.3, RefreshList) end
end)
