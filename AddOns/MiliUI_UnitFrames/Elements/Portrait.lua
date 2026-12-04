------------------------------------------------------------
-- 頭像：3D PlayerModel；拿不到就不畫（明確選 2D 模式才畫 2D）
-- 圓形頭像（shape = "circle"，水墨／膠囊樣式）一律畫 2D、套圓形遮罩，外面可以再加一圈圓相（ring = "enso"）或白圈（ring = "white"）
-- 斜切頭像（shape = "slant"，斜切樣式）同理一律畫 2D、掛斜切端蓋（Core/Shapes.lua），外框改畫斜切的襯底
-- 盾形頭像（shape = "shield"，紋章樣式）同理一律畫 2D、掛一張盾形遮罩（整張拉到頭像矩形），外框是同一張盾形的襯底
-- 外框色 outlineColor（{r,g,b,a}｜"unit" ＝ 跟著血條填充色）：給了就取代 borderColor（只對襯底畫的外框：粗外框、斜切、盾形）
-- 任何形狀都可以墊一層柔和陰影（shadow = "soft"）或硬陰影（shadow = "hard"，往右下偏 shadowOffset、不透明度 shadowAlpha）
-- 粗外框（outline > 0，新粗獷）：照頭像的形狀畫外擴 outline 的襯底（方形＝矩形、圓形＝圓）；圖內縮（inset）：
--   模型與 2D 圖往內縮、底色不縮 ⇒ 露出來的那圈就是底色。像素框（ring = "pixel"，像素樣式）：Core/Shapes.lua 的
--   PixelFrame 繞著頭像畫（外擴 ringWidth、內填透明），方形頭像照樣可以 3D
-- 印章框（ring = "seal"，朱印樣式）：方形頭像外面一張朱色印章（Media.CRAFT_SEAL），畫法同圓相；方形頭像照樣可以 3D
-- 六角頭像（shape = "hex"，鬥陣特攻樣式）：同盾形的路線（2D、底色與 2D 圖掛一張六角遮罩）；
--   六角框（ring = "hex"）：頭像外面一圈六角環＋框外柔光，色 ringColor（"unit" ＝ 跟著血條填充色）
--   ⚠「非方形頭像一律 2D」的唯一例外：六角 ＋ mode "3d" ＋ popout > 0（鬥陣特攻 2）⇒ 走 3D 模型、頭頂凸出六角框
--     （OW 原作的英雄頭像那樣）。PlayerModel 不能掛遮罩，靠模型框的錨點切：見 Build 的「頭頂凸出」那一節（UsesModel）
-- 3D 鏡頭：縮放／旋轉／平移照頭像設定；raceCam ＝ true 再照種族×性別表蓋（RACE_CAM 那一節，校正指令 /muf cam）
--
-- 12.1 副本裡的敵人／首領是受限身分，SetUnit 拿不到模型。首領戰有合法後門：
-- Encounter Journal 的 EJ_GetCreatureInfo(index, encounterID) 回的 displayInfo 是明文
-- （暴雪冒險指南就是用它畫模型），ENCOUNTER_START 給 encounterID →
-- boss1..N 對應該戰第 1..N 隻生物；目標／專注若明文確定是 bossN 也套同一顆。
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

------------------------------------------------------------
-- 遭遇戰 displayID 表
------------------------------------------------------------
local encounterDisplays = {}      -- [index] = displayID（ENCOUNTER_START 建，ENCOUNTER_END 清）
local encounterActive = false

-- ENCOUNTER_START 給的是 DungeonEncounterID（DBM 那套），EJ 吃的是 JournalEncounterID，
-- 兩套 ID 空間不同 → 用玩家所在地圖找冒險指南 instance，列舉遭遇戰、比對第 7 個回傳值
-- dungeonEncounterID 來換算
local function JournalEncounterFromDungeon(dungeonEncounterID)
    if not (EJ_GetEncounterInfoByIndex and C_Map and C_Map.GetBestMapForUnit) then return nil end
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return nil end
    local jInst
    if EJ_GetInstanceForMap then
        local ok, id = pcall(EJ_GetInstanceForMap, mapID)
        if ok and id and id > 0 then jInst = id end
    end
    if not jInst and C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap then
        local ok, id = pcall(C_EncounterJournal.GetInstanceForGameMap, mapID)
        if ok and id and id > 0 then jInst = id end
    end
    if not jInst then return nil end
    if EJ_SelectInstance then pcall(EJ_SelectInstance, jInst) end
    for i = 1, 40 do
        local ok, name, _, jEnc, _, _, _, dungeonEnc = pcall(EJ_GetEncounterInfoByIndex, i, jInst)
        if not ok or not name then break end
        if dungeonEnc == dungeonEncounterID then return jEnc end
    end
    return nil
end

local lastEncounterDebug = ""
local function BuildEncounterDisplays(dungeonEncounterID)
    wipe(encounterDisplays)
    if not (EJ_GetCreatureInfo and dungeonEncounterID) then return end
    local jEnc = JournalEncounterFromDungeon(dungeonEncounterID)
    lastEncounterDebug = ("dungeonEnc=%s journalEnc=%s"):format(
        tostring(dungeonEncounterID), tostring(jEnc))
    if not jEnc then return end
    for i = 1, 9 do
        local ok, _, _, _, displayInfo = pcall(EJ_GetCreatureInfo, i, jEnc)
        if not ok then break end
        if displayInfo == nil then break end
        if type(displayInfo) == "number" and displayInfo > 0 then
            tinsert(encounterDisplays, displayInfo)
        end
    end
end

-- ⚠ 常數表放檔案層級：下面那個迴圈每次頭像更新都跑，現配 "boss"..i 等於
-- 每次五顆字串，而 UNIT_PORTRAIT_UPDATE 在戰鬥中會反覆來（同檔下方有註記）
local BOSS_TOKENS = { "boss1", "boss2", "boss3", "boss4", "boss5" }

-- 這個單位在遭遇戰裡對應到哪顆 displayID（nil = 沒有）
local function EncounterDisplayFor(uf)
    if not encounterActive or #encounterDisplays == 0 then return nil end
    local idx = uf.bossIndex
    if not idx then
        -- 目標／專注：明文確定是 bossN 才套（UnitIsUnit 可能回秘密值 → 跳過）
        for i = 1, #BOSS_TOKENS do
            local m = UnitIsUnit(uf.unit, BOSS_TOKENS[i])
            if not ns.IsSecret(m) and m then idx = i; break end
        end
    end
    if not idx then return nil end
    -- 生物數少於首領框數時（例如三個附加單位共用一種模型）退到第一隻
    return encounterDisplays[idx] or encounterDisplays[1]
end

local function RefreshEncounterFrames()
    for _, unit in ipairs({ "boss1", "boss2", "boss3", "boss4", "boss5", "target", "focus" }) do
        local uf = ns.frames[unit]
        if uf and uf:IsVisible() and uf.elements.portrait then
            local edb = uf.db.elements.portrait
            if edb and edb.enabled ~= false then
                ns.Elements.portrait.update(uf, edb, "unitchanged")
            end
        end
    end
end

-- 給 /muf debug 看
-- ⚠ 診斷用快照：ENCOUNTER_END 會清掉 encounterActive 與 encounterDisplays，
-- 所以「打完再下 /muf debug」原本什麼都看不到 —— 而那正是唯一能好好打指令的時機。
-- 這裡另存一份不會被清的，代價只有一張小表。
local lastSnapshot = { active = false, n = 0, ids = "", dbg = "", when = "從未" }

local function Snapshot(phase)
    lastSnapshot.active = encounterActive
    lastSnapshot.n = #encounterDisplays
    lastSnapshot.ids = table.concat(encounterDisplays, ", ")
    lastSnapshot.dbg = lastEncounterDebug
    lastSnapshot.when = phase
end

function ns.GetEncounterDisplays()
    return encounterActive, encounterDisplays, lastEncounterDebug
end

-- 給 /muf debug 用：打完架之後仍讀得到開戰當下的狀況
function ns.GetEncounterSnapshot()
    return lastSnapshot
end

ns.Events.Register("ENCOUNTER_START", "portrait_ej", function(encounterID)
    encounterActive = true
    BuildEncounterDisplays(encounterID)
    Snapshot("ENCOUNTER_START")
    RefreshEncounterFrames()
end)
-- ⚠⚠ **ENCOUNTER_START 那一刻 bossN 的 unit token 還不存在。**
-- 所以那次 RefreshEncounterFrames 跑到目標框時，UnitIsUnit("target","boss1") 是 false
-- ⇒ 解不出 displayID ⇒ 掉回一般路徑被身分閘擋下 ⇒ 空白，而且不會再有第二次機會。
-- boss1-5 框沒事，是因為它們有 uf.bossIndex，根本不需要問 UnitIsUnit。
--
-- INSTANCE_ENCOUNTER_ENGAGE_UNIT 才是「boss token 可用了」的訊號，但 Core/Events.lua
-- 的 SPECIAL 只拿它刷 boss1-5，目標／專注不在內 —— 補這一條就是補那次重試。
--
-- （以前會好是**巧合**：identity 還沒拆桶之前，UNIT_FLAGS／UNIT_FACTION／
--   GROUP_ROSTER_UPDATE 這些事件都會順手全量重畫目標框，開戰後撞上一次就出現了。
--   拆桶把那些事件收斂成只重畫該重畫的東西，那個意外的重試也就跟著消失。
--   ——「以前是好的，哪次優化改掉的」指的就是這裡。）
ns.Events.Register("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "portrait_ej_engage", RefreshEncounterFrames)

ns.Events.Register("ENCOUNTER_END", "portrait_ej_end", function()
    -- 先拍照再清：清完就沒東西可看了
    Snapshot("ENCOUNTER_END（清除前）")
    encounterActive = false
    wipe(encounterDisplays)
    RefreshEncounterFrames()
end)
ns.Events.Register("PLAYER_ENTERING_WORLD", "portrait_ej_pew", function()
    encounterActive = false
    wipe(encounterDisplays)
end)

------------------------------------------------------------
-- 這個頭像走不走 3D 模型：mode "3d" 而且是方形；或六角 ＋ popout > 0（頭頂凸出框外，見 Build 的「頭頂凸出」那一節）。
-- 其餘不是方形的頭像（圓形、斜切、盾形、沒有 popout 的六角）一律走 2D：PlayerModel 不能套遮罩，3D 模型畫在圓裡／斜切裡
-- 會露出方形的邊
------------------------------------------------------------
local function UsesModel(edb)
    if type(edb) ~= "table" or edb.mode ~= "3d" then return false end
    local shape = edb.shape or "square"
    if shape == "square" then return true end
    return shape == "hex" and (tonumber(edb.popout) or 0) > 0
end

------------------------------------------------------------
-- 種族×性別鏡頭表（頭像設定 raceCam ＝ true 才查；鬥陣特攻 2 給。沒設 ＝ 照舊只用頭像設定的值）
--
-- 窄的模型框（六角頭像的頭頂凸出）對構圖很挑：同一組縮放／上下，牛頭人的頭頂出框、地精的頭縮在六角底。
-- 3D 頭像的鏡頭 —— SetPortraitZoom（zoom）、SetPosition 的左右（x）與上下（y）、SetCamDistanceScale（dist）——
-- 與模型框寬（width ＝ 模型框寬 ÷ 頭像寬，只有六角頭頂凸出的模型框吃，見 AnchorImages／Shapes.HexModelBox）
-- 每一欄各自照這個順序找值，找到就停：
--   1. 帳號層存檔 MiliUI_UnitFrames_DB.raceCam[種族][性別]（/muf cam 校正寫進去；跟 maxHPLog 同層、不進設定檔、不用遷移）
--   2. 程式內建 RACE_CAM[種族][性別]
--   3. 頭像設定的 zoom／modelOffsetX／modelOffsetY；dist 沒地方設 ＝ 1（暴雪預設）；width ＝ Shapes.HEX_MODEL_W（1）
-- 只對玩家角色（UnitIsPlayer 是 true）：種族 ＝ UnitRace 的第二個回傳（英文 token，例 "Tauren"、"Scourge"）、
-- 性別 ＝ UnitSex（2 ＝ 體型 1、3 ＝ 體型 2）。示範模型、首領的冒險指南模型（SetDisplayInfo）不是單位 ⇒ 不查。
-- 形態另開 key（CAM_FORMS）：龍希爾的人形（DracthyrVisage）、狼人的人形（WorgenHuman）跟本體是兩顆完全不同的模型，
--   UnitRace 分不出來 ⇒ 模型載完之後看模型檔編號（GetModelFileID）；是秘密值、nil、還沒載好 ⇒ 用種族本身的 key。
--   載好的那一刻再套一次鏡頭（ApplyCamera 掛的 OnModelLoaded）。德魯伊形態、暗影形態那類變身不另外處理
-- 遊戲內編輯介面：Options/RaceCam.lua（/muf cam 不帶參數開），玩家自己逐種族調、改了立刻套到畫面上的頭像（存檔 ＞ 內建）；範例模型、1:1 的六角預覽、滑桿、匯出鏡頭表
-- ⚠ 12.1 秘密值：UnitIsPlayer／UnitRace／UnitSex 任何一個是秘密值或 nil ⇒ 不查表、整組退回第 3 層。
--   拿秘密字串當 key 查表會直接報錯（.claude/notes/wow-secret-key-table-lookup.md），秘密布林也不能拿來判斷
--   ⇒ 先問 ns.IsSecret、是明文才比較
------------------------------------------------------------
-- [種族 token] = { [性別] = { zoom = , x = , y = , dist = , width = } }，只寫要蓋的欄位。
-- 待實機校正：目前是空的 ⇒ 全部種族走樣式給的通用值（鬥陣特攻 2：zoom 0.9、上下 −0.05）。
-- 校正流程：/muf cam 系列調到滿意（存檔）→ /muf cam dump 印出整張存檔表 → 貼到這裡
local RACE_CAM = {
}
local CAM_KEYS = { "zoom", "x", "y", "dist", "width" }
local CAM_SEX = { [2] = "體型 1", [3] = "體型 2" }
-- 形態：[種族 token] = { [模型檔編號] = 形態的 key }（wago.tools 的 CreatureDisplayInfo／CreatureModelData，2026-12-01）。
-- 龍希爾人形的兩個體型 105328／105213 ⇒ 4395382／4220448；狼人人形 ＝ 人類的模型 1011653／1000764
local CAM_FORMS = {
    Dracthyr = { [4395382] = "DracthyrVisage", [4220448] = "DracthyrVisage" },
    Worgen   = { [1011653] = "WorgenHuman",    [1000764] = "WorgenHuman" },
}

-- 玩家角色的種族 token（形態另開的 key，見 CAM_FORMS）與性別；不是玩家、或任何一個讀到秘密值／nil ⇒ nil（呼叫端退回頭像設定）。
-- model：這個單位的 PlayerModel（判形態用；沒給或還沒載好 ⇒ 不判形態）
local function CamIdentity(unit, model)
    -- 單位 token 本身也可能是秘密字串（12.1：事件 arg1 之類），丟給 Unit API 會被擋 ⇒ 先問
    if ns.IsSecret(unit) or type(unit) ~= "string" then return nil end
    local isPlayer = UnitIsPlayer(unit)
    if ns.IsSecret(isPlayer) or not isPlayer then return nil end
    local _, race = UnitRace(unit)
    if ns.IsSecret(race) or type(race) ~= "string" then return nil end
    local sex = UnitSex(unit)
    if ns.IsSecret(sex) or type(sex) ~= "number" then return nil end
    local forms = CAM_FORMS[race]
    if forms and model and model.GetModelFileID then
        local ok, fid = pcall(model.GetModelFileID, model)
        if ok and not ns.IsSecret(fid) and type(fid) == "number" and forms[fid] then race = forms[fid] end
    end
    return race, sex
end

local function SavedRaceCam(race, sex, create)
    local db = MiliUI_UnitFrames_DB
    if type(db) ~= "table" then return nil end
    if type(db.raceCam) ~= "table" then
        if not create then return nil end
        db.raceCam = {}
    end
    local r = db.raceCam[race]
    if type(r) ~= "table" then
        if not create then return nil end
        r = {}
        db.raceCam[race] = r
    end
    if type(r[sex]) ~= "table" and create then r[sex] = {} end
    return type(r[sex]) == "table" and r[sex] or nil
end

-- 生效的鏡頭值與每一欄的來源（"存檔"／"內建"／"設定"）。race ＝ nil ⇒ 全部「設定」
local function ResolveCam(edb, race, sex)
    local saved = race and SavedRaceCam(race, sex)
    local built = race and type(RACE_CAM[race]) == "table" and RACE_CAM[race][sex] or nil
    local base = { zoom = edb.zoom or 1, x = edb.modelOffsetX or 0, y = edb.modelOffsetY or 0, dist = 1,
                   width = ns.Shapes.HEX_MODEL_W }
    local out, src = {}, {}
    for _, k in ipairs(CAM_KEYS) do
        if type(saved) == "table" and tonumber(saved[k]) then
            out[k], src[k] = tonumber(saved[k]), "存檔"
        elseif type(built) == "table" and tonumber(built[k]) then
            out[k], src[k] = tonumber(built[k]), "內建"
        else
            out[k], src[k] = base[k], "設定"
        end
    end
    return out, src
end

------------------------------------------------------------
-- 空白模型自我修復（兩個實地追出來的坑）
--   * 世界轉場（載入畫面）會把 PlayerModel 的狀態清掉，同一個 guid 也不會重畫
--   * Show 後的重畫可能早於模型串流完成 → SetUnit 落空、之後沒有任何事件跟進
-- PORTRAITS_UPDATED 是客戶端「頭像資源串流完成」的訊號，用它補畫**還是空的**模型
------------------------------------------------------------
local function HealBlankModels()
    for _, uf in pairs(ns.frames) do
        local f = uf.elements and uf.elements.portrait
        local edb = uf.db and uf.db.elements and uf.db.elements.portrait
        -- 走 2D 的頭像（不是方形、也不是凸出的六角，見 UsesModel）模型永遠是空的，不算「空白」
        if f and f.model and edb and edb.enabled ~= false and UsesModel(edb) and uf:IsVisible() then
            local fid = f.model.GetModelFileID and f.model:GetModelFileID()
            if fid == nil then    -- 還是空的才重畫，已載入的不動（避免串流時反覆重載）
                f.modelKey = nil  -- ⚠ 一定要清：不清的話 update 會被「來源沒變」擋板短路
                ns.Elements.portrait.update(uf, edb, "unitchanged")
            end
        end
    end
end

ns.Events.Register("PORTRAITS_UPDATED", "portrait_heal", HealBlankModels)
ns.Events.Register("PLAYER_ENTERING_WORLD", "portrait_heal_pew", function()
    C_Timer.After(1, HealBlankModels)
end)

------------------------------------------------------------
-- 被視窗蓋住時藏起 3D 模型
--
-- 3D 模型不吃 2D 那套疊層規則：LOW 的 PlayerModel 照樣會疊在 HIGH 的 ModelScene
-- 上面（坐騎面板、幻化面板實測，fstack 兩邊的 frame level 都停在 <3>）。
-- 試過而且**無效**的：SetFrameStrata、SetFrameLevel、SetModelDrawLayer("BORDER")。
-- 實測唯一有效的是把模型的 alpha 歸零。
--
-- 判準是「視窗矩形有沒有蓋到頭像」，不是「這個視窗裡有沒有 3D 模型」——視窗真的
-- 蓋住頭像時，頭像本來就該看不見，會看到只是因為那個穿透。這樣就不必維護一張
-- 「哪些官方視窗有模型」的清單，之後新增的視窗也自動涵蓋。
--
-- ⚠ 用 alpha 不用 Hide()：PlayerModel 隱藏時會丟掉模型（見下面 Update 的註解），
--   Hide/Show 一輪等於關窗之後重新串流、閃一格。
------------------------------------------------------------
local STRATA_ORDER = {
    BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4,
    DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

local occluders = {}            -- [frame] = true；有沒有真的蓋到每次現算
local occlusionPending = false

-- 框在螢幕上的矩形（實體像素）。
-- ⚠ GetRect() 回的是**框自己座標系**的數字，而單位框有 SetScale ⇒ 兩邊都要各自
--   乘上 effective scale 才能比。直接拿 GetRect 相比，在縮放不是 1 的框上會算錯。
local function ScreenRect(f)
    if not f:IsVisible() then return nil end
    if f.IsRectValid and not f:IsRectValid() then return nil end
    local l, b, w, h = f:GetRect()
    if not l then return nil end
    local s = f:GetEffectiveScale()
    return l * s, b * s, w * s, h * s
end

-- 12.1.7：GetFrameStrata 對帶 FrameStrata 秘密面向的框回秘密字串，拿去查表會直接報錯
-- ⇒ 秘密就用預設值（跟「查不到這個 strata」同一條路）
local function StrataRank(frame, default)
    local strata = frame:GetFrameStrata()
    if issecretvalue and issecretvalue(strata) then return default end
    return STRATA_ORDER[strata] or default
end

local function IsCovered(f)
    local al, ab, aw, ah = ScreenRect(f)
    if not al then return false end
    local mine = StrataRank(f, 2)
    for panel in pairs(occluders) do
        -- 只有真的比我們高的層級才算遮擋：使用者可以把整組框調到 HIGH／DIALOG，
        -- 那時候框在視窗上面是他要的，頭像不該跟著消失
        if StrataRank(panel, 0) > mine then
            local bl, bb, bw, bh = ScreenRect(panel)
            if bl and al < bl + bw and bl < al + aw and ab < bb + bh and bb < ab + ah then
                return true
            end
        end
    end
    return false
end

-- ⚠ 這裡是 model alpha 的**唯一寫入點**，使用者設的模型透明度也一定要從這裡出去。
-- 在 Build 裡另外 SetAlpha 一次是行不通的：任何一次遮擋重算都會把它蓋回 1
-- （開一次背包、關一次設定面板就還原），而症狀是「滑桿有時候有效有時候沒效」。
--
-- 「血量不滿時不淡出」開著時（uf.hurtAlpha）框體 alpha 是秘密值，模型不會跟著淡，
-- 所以改成模型忽略父框、自己走同一條曲線（兩端都乘上模型透明度）。
-- 其餘時候一律還回跟隨父框，別讓 IgnoreParentAlpha 殘留（預覽高亮、距離淡出都靠繼承）。
local function ApplyOcclusion(uf)
    local f = uf.elements and uf.elements.portrait
    if not (f and f.model) then return end
    local m, ma = f.model, f.modelAlpha or 1
    if IsCovered(f) then
        m:SetAlpha(0)
        return
    end
    if uf.hurtAlpha and not uf.isPreview then
        m:SetIgnoreParentAlpha(true)
        if ns.Visibility.SetHurtAlpha(m, uf.unit, (ns.db.global.oocAlpha or 0.5) * ma, ma) then return end
    end
    m:SetIgnoreParentAlpha(false)
    m:SetAlpha(ma)
end
ns.ApplyPortraitAlpha = ApplyOcclusion

local function RefreshOcclusion()
    occlusionPending = false
    for _, uf in pairs(ns.frames) do ApplyOcclusion(uf) end
    -- 預覽孿生錨在真實框的位置上，設定面板一樣會蓋到它們
    if ns.Preview and ns.Preview.EachTwin then ns.Preview.EachTwin(ApplyOcclusion) end
end

-- ShowUIPanel 當下視窗還沒排好版（GetRect 拿到的是舊值或空的），隔一格再算。
-- 同一格內重複呼叫只會算一次。
local function ScheduleOcclusion()
    if occlusionPending then return end
    occlusionPending = true
    C_Timer.After(0, RefreshOcclusion)
end
ns.ScheduleOcclusion = ScheduleOcclusion

-- 官方視窗幾乎都走 UIPanel 系統（角色、收藏、幻化、冒險指南、試穿…），掛那兩個
-- 全域函式就夠。**刻意不對暴雪的框 HookScript**：hooksecurefunc 一個全域函式是
-- 最小的 taint 接觸面。關窗的各種路徑（關閉鈕／ESC／被別的面板擠掉／進戰鬥自動
-- 關）最後都會走到 HideUIPanel。
if type(ShowUIPanel) == "function" then
    hooksecurefunc("ShowUIPanel", function(frame)
        if frame then occluders[frame] = true end
        ScheduleOcclusion()
    end)
end
if type(HideUIPanel) == "function" then
    hooksecurefunc("HideUIPanel", ScheduleOcclusion)
end

-- 不走 UIPanel 的視窗自己註冊（目前只有本插件的設定面板）。這是我們自己的框，
-- 掛 OnShow/OnHide 沒有 taint 疑慮。
function ns.WatchOccluder(frame)
    if not frame or occluders[frame] then return end
    occluders[frame] = true
    frame:HookScript("OnShow", ScheduleOcclusion)
    frame:HookScript("OnHide", ScheduleOcclusion)
    ScheduleOcclusion()
end

-- 模型與 2D 圖的錨點（Build 擺；ApplyCamera 換了模型框寬再擺一次）。f.imgDims ＝ Build 記的 { ins, pop, w, h }（換算後）。
-- 值變了才重錨（0 ＝ 鋪滿，切回來不殘留）；模型只改錨點、不 Hide（PlayerModel 隱藏會丟模型，見 Update）
--   頭頂凸出（pop > 0）：模型框照 Shapes.HexModelBox，寬 ＝ f.camModelW（種族鏡頭表的 width；nil ＝ 樣式預設 HEX_MODEL_W）
local function AnchorImages(f)
    local d = f.imgDims
    if not d then return end
    local ma, mb = 0, 0
    if d.pop > 0 then
        ma, mb = ns.Shapes.HexModelBox(d.w, d.h, f.camModelW)
    end
    local anchorKey = d.ins .. ":" .. d.pop .. ":" .. ma .. ":" .. mb
    if f.imgAnchor == anchorKey then return end
    for _, obj in ipairs({ f.model, f.tex2d }) do
        obj:ClearAllPoints()
        if obj == f.model and d.pop > 0 then
            obj:SetPoint("TOPLEFT", f, "TOP", -ma, d.pop)
            obj:SetPoint("BOTTOMRIGHT", f, "TOP", ma, -mb)
        elseif d.ins > 0 then
            obj:SetPoint("TOPLEFT", f, "TOPLEFT", d.ins, -d.ins)
            obj:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -d.ins, d.ins)
        else
            obj:SetAllPoints(f)
        end
    end
    f.imgAnchor = anchorKey
end

local function Build(uf, edb)
    local f = uf.elements.portrait or ns.CreateElementBase(uf, "portrait", "Frame", "BackdropTemplate")
    ns.ApplyElementBase(uf, f, edb)
    -- 層級：非方形頭像（圓形／斜切／盾形）是擺在條旁邊的「畫」，不進視覺框體，滑鼠框／選取框的細線
    -- 不該從它上面劃過去（2026-12-01 使用者：「白框層級在頭像之下」）⇒ 至少墊到細線之上（HIGHLIGHT_LEVEL ＋ 1 ＝ 20），
    -- 仍在覆蓋層（21 起：文字、施法條、小圖示）底下。方形頭像照設定（經典的頭像要夾在血條之間）。
    -- 下面模型、邊框、圓相、像素框的層級都從這個 lvl 起算
    local lvl = edb.level or 2
    if edb.shape ~= nil and edb.shape ~= "square" then
        lvl = math.max(lvl, (ns.HIGHLIGHT_LEVEL or 19) + 1)
        f:SetFrameLevel(lvl)
    end
    -- 頭像也是資源 ping（玩家框只有名字字形是一般 ping），見 ArmPingReceiver
    ns.ArmPingReceiver(uf, f, uf.unitKey == "player" and "player-resource" or "unit")
    f.modelKey = nil        -- 設定可能改了模式／示範 ID，下次 Update 一律重載

    if not f.bg then
        f.bg = f:CreateTexture(nil, "BACKGROUND")
        f.bg:SetAllPoints(f)
    end
    f.bg:SetTexture(Media.BarTexture(ns.db.global.barTexture))
    local c = edb.bg or { r = 0.165, g = 0.165, b = 0.165, a = 1 }
    if edb.bgColor == "unit" then
        -- 底色跟著血條填充色、不透明度 bgAlpha（鬥陣特攻 2 第五版：單位色 0.25，六角裡淡淡一層、模型浮在上面）：
        -- 登記進單位色（同六角環），血條上色那一處一起刷；色值只傳不讀
        local a = tonumber(edb.bgAlpha) or 0.25
        ns.Shapes.RegisterUnitTint(uf, "portraitBg", { f.bg }, a)
        f.bg:SetShown(a > 0)
    else
        ns.Shapes.RegisterUnitTint(uf, "portraitBg", nil)
        -- 底色 alpha 0 = 去背（3D 模型直接浮在畫面上，首領框的「突出」效果靠這個）
        f.bg:SetVertexColor(c.r, c.g, c.b, c.a or 1)
        f.bg:SetShown((c.a or 1) > 0)
    end

    -- 1px 邊框（只有明寫 border = true 才畫）。預設值沒有這個鍵：經典版面的頭像墊在血條
    -- 底下、邊框由血條畫，頭像自己再畫一圈會從半透明的填充透出來。頭像卡樣式
    -- （Core/Styles.lua）的頭像在條外面，才需要自己的邊框。
    -- 疊在模型之上（模型在 edb.level），同血條邊框的畫法（Media.ApplyBorder 走 P.Pixel）
    -- 圓形／斜切頭像不畫（方框套在圓上只會露出四個角；圓形的外框是下面的圓相／白圈，斜切的外框是襯底）
    local shape = edb.shape or "square"
    local circle = shape == "circle"
    local slant = shape == "slant"
    local shield = shape == "shield"
    local hex = shape == "hex"
    -- 粗外框（outline > 0）取代 1px 邊框（不看 border：新粗獷的頭像 border ＝ false、外框全靠它）
    local outline = ns.Shapes.OutlineOf(edb)
    if edb.border == true and shape == "square" and outline <= 0 then
        if not f.borderFrame then
            f.borderFrame = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.borderFrame:SetAllPoints(f)
        end
        f.borderFrame:SetFrameLevel(lvl + 1)
        Media.ApplyBorder(f.borderFrame, edb.borderColor)
        f.borderFrame:Show()
    elseif f.borderFrame then
        f.borderFrame:Hide()
    end

    if not f.model then
        f.model = CreateFrame("PlayerModel", nil, f)
        f.model:SetAllPoints(f)
    end
    f.model:SetFrameLevel(lvl)
    -- 模型自己的透明度：這裡只存值，實際寫入在 ApplyOcclusion（見那支上方的說明），
    -- Build 結尾的 ScheduleOcclusion 會把它套下去。
    -- 跟血條的 barAlpha 是兩件事 —— 淡掉的是模型本身，血條顏色完全不受影響。
    -- 有了它，「血條要亮」跟「看得到模型」才不必搶同一個滑桿：填充拉到不透明、
    -- 缺血暗化調低，模型改用這個壓下去就好。
    f.modelAlpha = edb.modelAlpha or 1
    f.zoom = edb.zoom or 1                    -- 1 = 特寫臉，0 = 全身
    -- 旋轉存「度」（設定面板直觀），套用時轉弧度。
    -- 0 = 正面朝鏡頭；±25 左右是側身 3/4 視角；180 會看到背面
    f.rotation = math.rad(edb.rotation or 0)
    -- 模型在框內的平移（側身之後常會偏一邊，用這個推回來）。
    -- 模型空間 x=前後、y=左右、z=上下。實測：**+y 在畫面上就是往右**（不用取負），
    -- 所以設定值直接對應直覺方向：正 = 往右／往上
    f.modelX = edb.modelOffsetX or 0
    f.modelY = edb.modelOffsetY or 0

    if not f.tex2d then
        f.tex2d = f:CreateTexture(nil, "ARTWORK")
        f.tex2d:SetAllPoints(f)
        f.tex2d:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end
    f.tex2d:Hide()

    -- 圖內縮（inset，版面單位，新粗獷）：模型與 2D 圖各邊往內縮，底色（f.bg）照舊鋪滿 ⇒ 露出一圈底色。
    -- 值變了才重錨（0 ＝ 鋪滿，切回來不殘留；沒用過的框不動模型的錨點）；模型只改錨點、不 Hide
    -- （PlayerModel 隱藏會丟模型，見 Update）
    ------------------------------------------------------------
    -- 頭頂凸出（popout，版面單位；鬥陣特攻 2：六角 ＋ 3D ＋ popout > 0，見 UsesModel）
    --
    -- 2D 頭像（SetPortraitTexture）是圓形底圖，凸出去只會是一個圓泡泡；3D 模型的背景透明，才做得出「頭冒出框外」。
    -- PlayerModel 不能掛遮罩 ⇒ 用**模型框的錨點**切出形狀（第五版 2026-12-01，實機：模型太大塞滿六角、肩膀蓋掉框、帽子被切平、
    -- 右肩被模型框右緣切出直線；改照「窄模型框＋框拆前後」的做法）：
    --   左右 ＝ 頭像中心左右各 a ＝ 頭像寬 × HEX_MODEL_W ÷ 2（第五版 0.7；2026-12-02 使用者改成 1：兩條直邊落在前面那段環的側邊底下）
    --     種族鏡頭表可以逐種族×體型改（width；見 RACE_CAM 那一節、AnchorImages）
    --   上緣 ＝ 頭像矩形頂往上 popout（頭從六角頂的「∧」前面冒出去）
    --   下緣 ＝ 模型框兩個下角藏在環帶外側 1/4 的那一列（Shapes.HexModelBox：寬 1 時大框 0.811 × 頭像高）：
    --     一刀水平切在六角下半，刀口的兩端壓在環底下、兩側在 V 形底板後面、中間被等級牌蓋住（Core/Styles/Ow.lua 的 OwHex.Core）
    -- 底色照舊掛六角整張遮罩、畫在頭像矩形裡（樣式給單位色 0.25：bgColor "unit"，見上面）。
    -- 環拆前後：頂上的「∧」在模型後面（頭擋在框前面）、兩條側邊與下面的「V」在模型前面（見六角框那一節）；等級牌是文字覆蓋層，壓在最上面。
    -- 上緣要高：模型框透明的地方看不見，但頭（帽子、角、髮型）碰到模型框上緣就被切平 ⇒ 樣式給 popout ≈ 0.45 × 六角外框高
    -- （Core/Styles/Ow.lua 的 OwHex.SPEC）。
    -- 鏡頭：樣式給 zoom 0.9、上下 −0.05（通用值），raceCam 開著再照種族×性別表蓋（見下面的 CameraFor）；構圖未實機，
    -- 玩家可以在頭像設定的縮放、位移調，或 /muf cam 逐種族校正
    -- 模型的其餘行為（永遠 Show、ClearModel、SetPortraitZoom／Rotation／Position、遮擋時 alpha 歸零）全部照舊，只改錨點。
    -- 玩家改成 2D 或 popout 0 ⇒ UsesModel 是 false、走 2D，模型回到鋪滿（下面的錨點 key 會變）
    ------------------------------------------------------------
    local ins = ns.P.Scale(math.max(0, tonumber(edb.inset) or 0))
    local pop = (hex and UsesModel(edb)) and ns.P.Scale(tonumber(edb.popout) or 0) or 0
    -- 頭頂凸出時三層**嚴格分開**：頭像框自己（L：底色、六角框的「∧」）＜ 模型 L＋1 ＜ 六角框其餘（hexRingFrame L＋2）。
    -- ⚠ 不要讓模型跟頭像框同層：2026-12-01 實機（三輪都這樣），「∧」掛在頭像框的 OVERLAY、模型也是 L ⇒「∧」整條畫在模型上面，
    --   頭永遠被框蓋住。「同層時子框一定畫在父框貼圖之上」不成立（同層前後不保證，技能 miliui-uf-style-workflow 的 2.5）。
    --   參考的 Quafe UI 也是 後框 ＋0 ＜ 模型 ＋1 ＜ 前框 ＋2，沒有任何兩者同層
    f.model:SetFrameLevel(pop > 0 and (lvl + 1) or lvl)
    -- 模型框寬：種族鏡頭表的 width（ApplyCamera 認出種族後記在 f.camModelW、再擺一次）；這個頭像沒開 raceCam ⇒ 樣式預設
    if not edb.raceCam then f.camModelW = nil end
    f.imgDims = f.imgDims or {}
    f.imgDims.ins, f.imgDims.pop = ins, pop
    f.imgDims.w, f.imgDims.h = ns.P.Scale(edb.w or 10), ns.P.Scale(edb.h or 10)
    AnchorImages(f)

    -- 圓形頭像（水墨樣式）：底色與 2D 圖套圓形遮罩。模型不套 —— PlayerModel 不能加遮罩，
    -- 所以圓形一律走 2D（見 Update）。遮罩建一次，切回方形時拿掉（f.circleOn 記現在有沒有掛）
    if circle then
        if not f.circleMask then
            f.circleMask = f:CreateMaskTexture()
            f.circleMask:SetTexture(Media.CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            f.circleMask:SetAllPoints(f)
        end
        if not f.circleOn then
            f.bg:AddMaskTexture(f.circleMask)
            f.tex2d:AddMaskTexture(f.circleMask)
            f.circleOn = true
        end
    elseif f.circleOn then
        f.bg:RemoveMaskTexture(f.circleMask)
        f.tex2d:RemoveMaskTexture(f.circleMask)
        f.circleOn = false
    end

    -- 斜切頭像（斜切樣式）：底色與 2D 圖掛斜切端蓋（Core/Shapes.lua；頭像在右的框 shapeFlip ＝ 鏡像「\」）。
    -- 盾形頭像（紋章樣式）、六角頭像（鬥陣特攻）：同兩張掛一張整張遮罩（Shapes.Mask，SetAllPoints 頭像；左右對稱，鏡像不用翻）。
    -- 都不是就拿掉（Mask 對 "rect" 是全部拿掉）
    local h = ns.P.Scale(edb.h or 10)
    f.shapeArt = f.shapeArt or {}
    ns.Shapes.Mask(f.shapeArt, f, (slant or shield or hex) and shape or "rect", edb.shapeFlip, { f.bg, f.tex2d }, h)
    -- 襯底與陰影畫在頭像自己的框上（BACKGROUND −7／−8，底色在 0）：
    --   斜切／盾形＋外框（border = true）⇒ 每邊外擴一圈邊框粗細的同形襯底當外框（粗細、顏色同方形頭像的邊框：
    --     全域邊框粗細，edb.borderColor 沒設就是全域邊框色，預設黑）
    --   粗外框（outline > 0）⇒ 粗細改照 outline，方形也畫（新粗獷）；盾形的襯底是同一張盾形遮罩拉到外擴後的矩形（紋章）
    --   外框色 outlineColor：表 ＝ 那個色、"unit" ＝ 登記進單位色（key "portraitOutline"）；沒設照舊 borderColor
    --   shadow = "soft" ⇒ 柔和陰影（圓形：寬＝高 ⇒ 中段寬 0 ＝ 正圓）；"hard" ⇒ 硬陰影（襯底外輪廓往右下偏 shadowOffset）
    -- 圓形頭像的襯底與硬陰影走膠囊的端蓋：寬＝高的膠囊就是正圓
    local t = outline
    if t <= 0 and (slant or shield or hex) and edb.border == true then t = Media.BorderInset() end
    local soft, hard = edb.shadow == "soft", edb.shadow == "hard"
    if t > 0 or soft or hard then
        local g = ns.db.global
        local color, unitColor = ns.Shapes.OutlineColor(edb, edb.borderColor or g.borderColor)
        ns.Shapes.Backing(f.shapeArt, f, {
            region = f, w = ns.P.Scale(edb.w or 10), h = h,
            shape = (slant and "slant") or (circle and "pill") or (shield and "shield") or (hex and "hex") or "rect",
            flip = edb.shapeFlip,
            t = t, color = color, shadow = soft,
            -- 硬陰影的不透明度 shadowAlpha（鬥陣特攻 0.45；沒設＝1，新粗獷的不透明黑影照舊）
            hard = hard, offset = ns.Shapes.ShadowOffset(edb), alpha = edb.shadowAlpha,
            uf = uf, tintKey = "portraitOutline", unitColor = unitColor,
        })
    else
        ns.Shapes.ClearBacking(f.shapeArt)
        ns.Shapes.RegisterUnitTint(uf, "portraitOutline", nil)
    end

    -- 白圈（ring = "white"，膠囊樣式）：白色純色貼圖套圓形遮罩，每邊比頭像大 ringWidth（預設 2），墊在頭像底色下面
    -- （BACKGROUND −6：陰影 −8 ＜ 白圈 −6 ＜ 底色 0）⇒ 露出來的那一圈就是白圈。只對圓形頭像有意義
    if circle and edb.ring == "white" then
        local rw = ns.P.Scale(tonumber(edb.ringWidth) or 2)
        if not f.whiteRing then
            f.whiteRing = Media.NoSnap(f:CreateTexture(nil, "BACKGROUND", nil, -6))
            f.whiteRing:SetTexture(Media.WHITE8X8)
            f.whiteRingMask = f:CreateMaskTexture()
            f.whiteRingMask:SetTexture(Media.CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            f.whiteRingMask:SetAllPoints(f.whiteRing)
            f.whiteRing:AddMaskTexture(f.whiteRingMask)
        end
        f.whiteRing:ClearAllPoints()
        f.whiteRing:SetPoint("TOPLEFT", f, "TOPLEFT", -rw, rw)
        f.whiteRing:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", rw, -rw)
        f.whiteRing:SetVertexColor(1, 1, 1, 1)
        f.whiteRing:Show()
    elseif f.whiteRing then
        f.whiteRing:Hide()
    end

    -- 圓相（ink-enso.png，水墨樣式）：圓形頭像外面一圈毛筆畫的圓。
    -- 頭像半徑 R ＝ 短邊 ÷ 2 要蓋到圓相的內緣（M.INK_ENSO.inner ＝ 內緣半徑 ÷ 半邊），
    -- 所以圓相畫成 2R ÷ inner 見方、中心對齊頭像中心 ⇒ 凸出頭像 R × (outer ÷ inner − 1) ≈ 0.386R。
    -- 它是畫、不是框體：不進視覺框體（Core/UnitFrame.lua 的 BodyBounds）、不吃滑鼠。
    -- 層級＝頭像＋1：疊在頭像（與框外的驅散光暈）前面。顏色＝這個框的墨色（frame.inkColor），不透明
    -- 印章（craft-seal.png，朱印樣式，ring = "seal"）：同一套畫法（同一個子框、同一張貼圖），差別只有
    --   邊長 ＝ 頭像短邊 ÷ (M.CRAFT_SEAL.inner ＋ Shapes.SEAL_OVERLAP)：頭像比印章開口每邊大 2.5%，方形頭像的角藏進印泥
    --     （開口的內角是圓的）。例：頭像 39 ⇒ 39 ÷ 0.8482 ≈ 46 ＝ 大框框高，印章 0.05..45.95 剛好貼滿
    --   顏色 ＝ 這個框的朱色（frame.inkAccent，同朱墨），不透明；印章左右對稱，不翻
    --   頭像是方形 ⇒ 模型照單位預設可以 3D：印章框在頭像＋1 的子框，疊在模型上面
    local ring = edb.ring
    if ring == "enso" or ring == "seal" then
        local seal = ring == "seal"
        if not f.ringFrame then
            f.ringFrame = CreateFrame("Frame", nil, f)
            f.ringFrame:EnableMouse(false)
            f.ringTex = Media.NoSnap(f.ringFrame:CreateTexture(nil, "ARTWORK"))
            f.ringTex:SetAllPoints(f.ringFrame)
        end
        f.ringFrame:SetFrameLevel(lvl + 1)
        local short = math.min(tonumber(edb.w) or 10, tonumber(edb.h) or 10)
        local side
        if seal then
            side = ns.P.Scale(short / (Media.CRAFT_SEAL.inner + ns.Shapes.SEAL_OVERLAP))
        else
            side = ns.P.Scale(short / Media.INK_ENSO.inner)        -- 2R ÷ inner，R ＝ 短邊 ÷ 2
        end
        f.ringFrame:ClearAllPoints()
        f.ringFrame:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.ringFrame:SetSize(side, side)
        f.ringTex:SetTexture(seal and Media.CRAFT_SEAL.file or Media.INK_ENSO.file)
        -- 圓相：頭像在右的框（目標側）水平翻過來，筆觸的起收跟墨跡同一個方向（一般貼圖，texcoord 翻得動）
        if edb.ringFlip and not seal then f.ringTex:SetTexCoord(1, 0, 0, 1) else f.ringTex:SetTexCoord(0, 1, 0, 1) end
        local fdb = uf.db.frame
        local c = fdb and (seal and fdb.inkAccent or fdb.inkColor)
        if type(c) ~= "table" then c = seal and ns.DB.INK_ACCENT or ns.DB.INK_COLOR end
        f.ringTex:SetVertexColor(c.r or 0, c.g or 0, c.b or 0, 1)
        f.ringFrame:Show()
    elseif f.ringFrame then
        f.ringFrame:Hide()
    end

    -- 像素框（ring = "pixel"，像素樣式）：Core/Shapes.lua 的 PixelFrame 繞著頭像畫，外擴 ringWidth（＝ 面板的 p），
    -- 內填透明 ⇒ 只有缺角黑框（在頭像外面那一圈）與斜面（壓在頭像最外面 p 那一圈上）。
    -- 層級＝頭像＋1 的子框：要壓在模型上（模型是頭像層級的子框，畫在頭像自己的貼圖之上）。不吃滑鼠、不進視覺框體
    if edb.ring == "pixel" then
        if not f.pixelRing then
            f.pixelRing = CreateFrame("Frame", nil, f)
            f.pixelRing:EnableMouse(false)
            f.pixelRing:SetAllPoints(f)
            f.pixelRingArt = {}
        end
        f.pixelRing:SetFrameLevel(lvl + 1)
        local p = ns.P.Scale(tonumber(edb.ringWidth) or 2)
        ns.Shapes.PixelFrame(f.pixelRingArt, f.pixelRing, f, { p = p, out = p })
        f.pixelRing:Show()
    elseif f.pixelRing then
        f.pixelRing:Hide()
    end

    ------------------------------------------------------------
    -- 六角頭像框（ring = "hex"，鬥陣特攻樣式）：環 ＋ 框外柔光，尺寸照 Shapes.HexRingSize（中心對齊頭像）：
    --   環 ＝ 頭像矩形每邊少 HEX_OVERLAP 再 ÷ HEX_RING_INNER ⇒ 環的內緣壓進頭像的六角邊 0.5（不露縫，同印章的 SEAL_OVERLAP）
    --   柔光 ＝ 環的外六角每邊外擴 HEX_GLOW_PAD × 環高，alpha HEX_GLOW_ALPHA
    -- 圖都是灰階／白 ＋ alpha，頂點色 ＝ ringColor：表 ＝ 那個色；"unit" ＝ 跟著血條填充色（單位色登記 "portraitRing"／
    --   "portraitGlow"，Core/Shapes.lua 的 RegisterUnitTint；秘密色只傳不讀）；沒設 ＝ 白
    -- 環拆成前後兩段（同一張圖用 texcoord 切，第五版 2026-12-01）：切線 ＝ 外六角頂上兩條斜邊結束、兩條垂直邊開始的那一列
    --   （外框高 × HEX_RING_BACK ＝ 1/4；環圖上下貼齊外六角，texcoord 0..0.25 就是頂上的「∧」）：
    --   頭頂凸出（3D ＋ popout，見上面的 pop）⇒ 三層嚴格分開：**「∧」畫在頭像框自己（L）的 OVERLAY**、模型在 **L＋1**、
    --     **其餘（兩條垂直邊＋下面的「V」）在 L＋2 的子框** ⇒ 冒出去的頭擋在「∧」前面、其他地方照樣看得到框；
    --     ⚠ 模型不能跟頭像框同層（同層前後不保證；2026-12-01 實機三輪「∧」都畫在頭上，就是同層造成的）。
    --     前框壓在模型上：肩膀萬一碰到側邊也被框擋住、
    --     模型框下緣那一刀的兩端藏在「V」底下（第四版切在水平中線，側邊的上半在模型後面 ⇒ 肩膀把框蓋掉）
    --   2D（或 popout 0）⇒ 兩段都在 ＋ 1 的子框（整圈壓在 2D 圖上，同以前）。「∧」有兩張貼圖（父框一張、子框一張），
    --     照模式只顯示一張 ⇒ 換樣式／改模式時兩邊都擺對、不殘留（冪等）
    --   柔光在一個**層級 1 的子框**：頭像框被墊到細線之上（≈ 20），光畫在頭像框自己的 BACKGROUND 的話會蓋在旁邊的橘條、
    --   底板、條的邊上；子框可以比父框低 ⇒ 光墊到驅散光暈（2）、裝飾與條底下，只在空的地方透出來
    -- 不吃滑鼠、不進視覺框體（BodyBounds 只收方形頭像）
    ------------------------------------------------------------
    if edb.ring == "hex" then
        local Shapes = ns.Shapes
        if not f.hexRingFrame then
            f.hexRingFrame = CreateFrame("Frame", nil, f)
            f.hexRingFrame:EnableMouse(false)
            f.hexRingFrame:SetAllPoints(f)
            local back = Shapes.HEX_RING_BACK
            local function Piece(host, top)
                local t = Media.NoSnap(host:CreateTexture(nil, "OVERLAY", nil, 7))
                t:SetTexture(Shapes.HEXRING_FILE)
                if top then t:SetTexCoord(0, 1, 0, back) else t:SetTexCoord(0, 1, back, 1) end
                return t
            end
            f.hexRingBackUnder = Piece(f, true)                 -- 「∧」，在模型後面（頭頂凸出時用）
            f.hexRingBackOver = Piece(f.hexRingFrame, true)     -- 「∧」，在模型前面（2D 時用）
            f.hexRingFront = Piece(f.hexRingFrame, false)       -- 側邊＋「V」，一律在前面
            -- V 形底板（只在頭頂凸出時）：前框那一層、環的底下一個 sublevel ⇒ 蓋住模型框的長方形下緣，切線變成跟六角下緣平行的 V
            f.hexPlate = Media.NoSnap(f.hexRingFrame:CreateTexture(nil, "OVERLAY", nil, 6))
            f.hexPlate:SetTexture(Shapes.HEXPLATE_FILE)
            f.hexGlowFrame = CreateFrame("Frame", nil, f)
            f.hexGlowFrame:EnableMouse(false)
            f.hexGlowFrame:SetAllPoints(f)
            f.hexGlow = Media.NoSnap(f.hexGlowFrame:CreateTexture(nil, "BACKGROUND"))
            f.hexGlow:SetTexture(Shapes.HEXGLOW_FILE)
        end
        f.hexGlowFrame:SetFrameLevel(1)
        -- 頭頂凸出（3D）時模型在 L＋1 ⇒ 前框要 L＋2，嚴格壓在模型上面（理由見「頭頂凸出」那一節的 SetFrameLevel）；2D 時 L＋1 就夠
        f.hexRingFrame:SetFrameLevel(pop > 0 and (lvl + 2) or (lvl + 1))
        local rw, rh, gw, gh = Shapes.HexRingSize(ns.P.Scale(edb.w or 10), h)
        local back = Shapes.HEX_RING_BACK
        -- 切線在頭像中心往上 rh × (0.5 − back)：「∧」的下緣、其餘的上緣都貼這一點（共用同一個點，接縫不錯位）
        local cut = rh * (0.5 - back)
        local rings = { f.hexRingBackUnder, f.hexRingBackOver, f.hexRingFront }
        for i, t in ipairs(rings) do
            t:ClearAllPoints()
            if i < 3 then
                t:SetPoint("BOTTOM", f, "CENTER", 0, cut)
                t:SetSize(rw, rh * back)
            else
                t:SetPoint("TOP", f, "CENTER", 0, cut)
                t:SetSize(rw, rh * (1 - back))
            end
        end
        -- V 形底板：同環的矩形（同一張畫布）、中心對齊；頂點色白（灰階畫在圖裡，不跟單位色）
        f.hexPlate:ClearAllPoints()
        f.hexPlate:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.hexPlate:SetSize(rw, rh)
        f.hexPlate:SetVertexColor(1, 1, 1, 1)
        f.hexPlate:SetShown(pop > 0)
        f.hexRingBackUnder:SetShown(pop > 0)
        f.hexRingBackOver:SetShown(pop <= 0)
        f.hexRingFront:Show()
        f.hexGlow:ClearAllPoints()
        f.hexGlow:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.hexGlow:SetSize(gw, gh)
        local rc = edb.ringColor
        if rc == "unit" then
            -- 立刻套上一次血條的色（沒有就先中灰），之後血條上色那一處一起刷（三段都登記：藏著的那張也跟著，切換時不用重刷）
            Shapes.RegisterUnitTint(uf, "portraitRing", rings, 1)
            Shapes.RegisterUnitTint(uf, "portraitGlow", { f.hexGlow }, Shapes.HEX_GLOW_ALPHA)
        else
            Shapes.RegisterUnitTint(uf, "portraitRing", nil)
            Shapes.RegisterUnitTint(uf, "portraitGlow", nil)
            local c = type(rc) == "table" and rc or { r = 1, g = 1, b = 1 }
            for _, t in ipairs(rings) do t:SetVertexColor(c.r or 1, c.g or 1, c.b or 1, c.a or 1) end
            f.hexGlow:SetVertexColor(c.r or 1, c.g or 1, c.b or 1, Shapes.HEX_GLOW_ALPHA)
        end
        f.hexRingFrame:Show()
        f.hexGlowFrame:Show()
    elseif f.hexRingFrame then
        f.hexRingBackUnder:Hide()
        f.hexRingFrame:Hide()
        f.hexGlowFrame:Hide()
        ns.Shapes.RegisterUnitTint(uf, "portraitRing", nil)
        ns.Shapes.RegisterUnitTint(uf, "portraitGlow", nil)
    end

    f:Show()
    ScheduleOcclusion()     -- 位置／大小可能剛改過，重算一次遮擋
end

-- 印布林值：12.1 的 Unit API 可能回秘密值，tostring 出來會是 <secret boolean>
local function Probe(v)
    if ns.IsSecret(v) then return "secret" end
    return tostring(v)
end

-- 套鏡頭：縮放、旋轉、平移；raceCam 開著再照種族×性別表（見 RACE_CAM 那一節）。camUnit ＝ 模型是 SetUnit 這個單位來的
-- （示範模型、冒險指南模型給 nil ⇒ 不查表）。距離只在 raceCam 開著時才寫（沒開的頭像照舊一次都不碰）；
-- 寫過又關掉 ⇒ 寫回 1（換樣式時不殘留）。
-- sample ＝ 種族鏡頭表的範例（Options/RaceCam.lua 的預覽：uf.camSample ＝ { display, key, sex }）⇒ 直接用它的 key／體型查表。
-- raceCam 開著的模型記下這次的參數（f.camState），並掛一次 OnModelLoaded：形態（CAM_FORMS）要等模型載完才分得出來，
-- 載好那一刻照同一組參數再套一次；/muf cam 與編輯介面改值時也拿它重套（CamRepaint）
local function ApplyCamera(f, edb, camUnit, sample)
    local zoom, x, y = f.zoom or 1, f.modelX or 0, f.modelY or 0
    local dist
    if edb and edb.raceCam then
        local race, sex
        if sample then
            race, sex = sample.key, sample.sex
        else
            race, sex = CamIdentity(camUnit, f.model)
        end
        local c = ResolveCam(edb, race, sex)
        zoom, x, y, dist = c.zoom, c.x, c.y, c.dist
        -- 模型框寬：跟樣式預設一樣就記 nil（錨點跟沒開 raceCam 時同一組）；變了才重擺（AnchorImages 自己也比對 key）
        local mw = (c.width ~= ns.Shapes.HEX_MODEL_W) and c.width or nil
        if f.camModelW ~= mw then
            f.camModelW = mw
            AnchorImages(f)
        end
        local st = f.camState or {}
        st.edb, st.unit, st.sample = edb, camUnit, sample
        f.camState = st
        if not f.camHooked and f.model.HasScript and f.model:HasScript("OnModelLoaded") then
            f.camHooked = true
            f.model:HookScript("OnModelLoaded", function()
                local s = f.camState
                if s and s.edb and s.edb.raceCam then ApplyCamera(f, s.edb, s.unit, s.sample) end
            end)
        end
    else
        f.camState = nil
        if f.camModelW then
            f.camModelW = nil
            AnchorImages(f)
        end
    end
    pcall(f.model.SetPortraitZoom, f.model, zoom)
    pcall(f.model.SetRotation, f.model, f.rotation or 0)
    pcall(f.model.SetPosition, f.model, 0, x, y)
    if dist or f.camDistSet then
        if f.model.SetCamDistanceScale then pcall(f.model.SetCamDistanceScale, f.model, dist or 1) end
        f.camDistSet = dist ~= nil and dist ~= 1 or nil
    end
end

local function Update(uf, edb, bucket)
    local f = uf.elements.portrait
    if not f then return end
    -- 框重新顯示／換單位都會走到這裡：視窗開著時新冒出來的框也要算遮擋
    ScheduleOcclusion()
    local unit = uf.isPreview and "player" or uf.unit
    -- ⚠ UNIT_MODEL_CHANGED **不是**「模型換了」的可靠訊號：實測增強薩滿在戰鬥中
    -- 每幾秒就來一次（武器附魔／光效那類純視覺變化也會推它）。而任何一次
    -- SetUnit 都會讓模型重新串流、空一兩幀 ⇒ 肉眼可見的閃爍。
    --   戰鬥外  照樣強制重載：換裝／幻化才吃得到，站著偶爾閃一下沒人在意
    --   戰鬥中  完全不碰模型，交給下面的 key 比對。玩家的變身有算進 key，
    --           所以變身照樣會換模型（那一次閃是應該的，模型真的變了）
    -- UNIT_PORTRAIT_UPDATE（portrait 桶）在 3D 模式下沒事要做，一律不清 key。
    if bucket == "model" and not InCombatLockdown() then f.modelKey = nil end

    -- 不是方形的頭像（圓形、斜切、盾形、沒有 popout 的六角）一律走下面的 2D：PlayerModel 不能套遮罩，3D 模型畫在圓裡／斜切裡
    -- 會露出方形的邊（模型照規矩 ClearModel 不 Hide，見 2D 那一段）。六角 ＋ popout 走 3D（見 UsesModel、Build 的「頭頂凸出」）
    if UsesModel(edb) then
        -- ⚠ PlayerModel 在**隱藏時會丟掉模型**（實地追出來的：載入畫面隱藏框架後，
        -- 對隱藏的 model 呼叫 SetUnit 會落空、之後 Show 出來就是永久空白——這正是
        -- 「一個目標沒模型之後，所有目標都沒模型」的成因）。
        -- 對策：model 永遠保持 Show，拿不到就 ClearModel（清空＝看不見，效果等同隱藏）
        f.model:Show()
        f.tex2d:Hide()

        local ok
        -- 預覽：敵對示範單位（目標／專注／首領）用示範模型（預設薩拉塔斯 131474）
        -- 種族鏡頭表的範例（Options/RaceCam.lua）：那個種族、那個體型的範例模型（同示範模型走 SetDisplayInfo）。
        --   displayID 要挑同種族的 NPC（烘好的貼圖），不能拿 ChrModel 的那一個：玩家種族的貼圖是自訂外觀當場合成的，
        --   直接 SetDisplayInfo 只有模型、整隻是白色剪影（2026-12-02 實機）
        local sample = uf.camSample
        local demoID = (sample and sample.display)
            or (uf.isPreview and not uf.cache.pc and (ns.db.global.previewBossDisplayID or 131474))
        -- 真實遭遇戰：EJ 給的首領 displayID（受限身分下唯一拿得到 3D 的路）
        local ejID = not uf.isPreview and EncounterDisplayFor(uf)
        -- 鏡頭照種族查表只對 SetUnit 來的模型（示範／冒險指南模型不是單位，見 ApplyCamera）
        local camUnit = not (demoID and demoID > 0) and not ejID and unit or nil

        ------------------------------------------------------------
        -- 同一個來源就不要重載模型。
        -- ClearModel + SetUnit 會把模型整個重讀，是這個元件最貴的動作；而它掛在
        -- identity 全量刷新上，identity 又是被 UNIT_FLAGS / UNIT_FACTION /
        -- GROUP_ROSTER_UPDATE 這些跟「換人」無關的事件推動的（體檢報告 P2）——
        -- 不擋的話進出一次戰鬥就重載一次模型。
        -- 比不出來（GUID 是秘密或拿不到）就回 nil = 照舊重載，失敗方向朝正確。
        ------------------------------------------------------------
        local key
        if demoID and demoID > 0 then
            key = "d" .. demoID
        elseif ejID then
            key = "e" .. ejID
        else
            local guid = UnitGUID(unit)
            if guid ~= nil and not ns.IsSecret(guid) then
                key = guid
                -- 變身（德魯伊型態、幽魂之狼…）不換 GUID，但模型整個不一樣。
                -- 型態進 key，戰鬥中變身照樣重載，而武器光效那種不會。
                if uf.baseUnit == "player" and GetShapeshiftFormID then
                    key = key .. ":" .. tostring(GetShapeshiftFormID())
                end
            end
        end
        if key and key == f.modelKey then
            -- 模型已經在上面了，只重套鏡頭參數（設定可能剛改過）。
            -- ⚠ 這裡**絕對不要**再呼叫 SetUnit「順便刷新一下」。試過了：即使不做
            -- ClearModel，光是 SetUnit 到同一個單位也會讓模型重新串流、空一兩幀
            -- ⇒ 一樣閃。想避免閃就只有一條路：不要碰模型。
            ApplyCamera(f, edb, camUnit, sample)
            return
        end

        if demoID and demoID > 0 then
            pcall(f.model.ClearModel, f.model)
            ok = pcall(f.model.SetDisplayInfo, f.model, demoID)
            f.lastDisplayID, f.lastDisplaySrc = demoID, "demo"
        elseif ejID then
            pcall(f.model.ClearModel, f.model)
            ok = pcall(f.model.SetDisplayInfo, f.model, ejID)
            -- 供 /muf debug 追「EJ 有給 ID 但畫不出來」與「根本沒拿到 ID」的差別
            f.lastDisplayID, f.lastDisplaySrc = ejID, "EJ"
            f.lastDisplayOK = ok
        else
            -- 可用 = 已連線且可見。SetUnit 對載不進來的單位不會清空，
            -- 而是留上一個模型或退回預設（widget 就叫 PlayerModel，預設是玩家自己）
            local avail = UnitIsConnected(unit) and UnitIsVisible(unit)
            if ns.IsSecret(avail) then avail = true end
            -- 12.1 受限身分單位（副本裡的敵人）拿不到模型；UnitName 是不是秘密 = 直接探針
            if avail and ns.IsSecret(UnitName(unit)) then avail = false end
            if avail then
                pcall(f.model.ClearModel, f.model)
                local pok, ret = pcall(f.model.SetUnit, f.model, unit)
                ok = pok and ret ~= false
                -- 失敗原因留給 /muf debug：「載不到」在受限身分以外還有別的可能
                -- （轉場中、模型還在串流），分不出來就只能猜
                if not ok then
                    f.modelFailWhy = pok and "SetUnit 回 false（還在串流？）" or "SetUnit 出錯"
                end
            else
                ok = false
                f.modelFailWhy = ("不可用（連線=%s 可見=%s 名字secret=%s）"):format(
                    Probe(UnitIsConnected(unit)), Probe(UnitIsVisible(unit)),
                    tostring(ns.IsSecret(UnitName(unit))))
            end
        end

        -- ⚠ 這個數字有兩種來源，查閃爍時一定要分開看（/muf debug 兩個都印）：
        --   載得到 → 真的重串流了一次模型，只有這種會在畫面上閃
        --   載不到 → 12.1 受限身分（副本裡的敵人）給不出模型，頭像本來就是空的；
        --            而且 key latch 不上，之後每次刷新都會再試一次 ⇒ 數字照樣一直跳，
        --            但畫面上什麼事都沒發生。副本裡數字衝高幾乎都是這一種。
        f.modelReloads = (f.modelReloads or 0) + 1
        f.modelLastBucket = bucket

        if ok then
            -- ⚠ 這裡**無條件**記 key，曾經加過「GetModelFileID 非 nil 才記」的閘，拿掉了。
            -- 理由不是那個 API 壞掉——實測 SetUnit 的模型回得出 fileID（/muf debug 看得到）
            -- ——而是：
            --   1. 多餘。「SetUnit 回成功但模型還在串流」那個情境（登入當下）本來就由
            --      HealBlankModels 收，它會先清 key 再重畫，PEW 後 1 秒的計時器夠可靠。
            --   2. 有反效果的風險。首領框走 SetDisplayInfo，那條路回不回得出 fileID
            --      沒驗證過；若回 nil，加了閘就永遠 latch 不上 → 每次刷新都重載。
            f.modelKey = key
            ApplyCamera(f, edb, camUnit, sample)
        else
            f.modelKey = nil        -- 沒載成功，下次要再試
            f.modelBlanks = (f.modelBlanks or 0) + 1
            f.modelFailBucket = bucket
            -- 拿不到就清空（不 Hide！）
            pcall(f.model.ClearModel, f.model)
            -- 副本小怪是受限身分，SetUnit 不會報錯也不會退回玩家，就是給不出東西
            -- （實測 ok=true / modelFileID=nil）。但 2D 是 C 端自己解單位的，
            -- 同一隻怪 SetPortraitTexture 拿得到（暴雪原生目標框走的就是這條）。
            -- 預設打開（2026-12-02 使用者改的：用到 3D 頭像的樣式都要勾；原本預設關、「寧可空著也不要 2D」），不要的逐單位關
            if edb.fallback2D then
                pcall(SetPortraitTexture, f.tex2d, unit)
                f.tex2d:SetShown(f.tex2d:GetTexture() ~= nil)
            end
        end
        -- 六角頭像（3D 頭頂凸出）的 V 形底板只在模型真的載到時才顯示：它是用來蓋住模型框長方形的下緣。
        -- 模型載不到、退回 2D（fallback2D）時 2D 圖整張裁在六角裡，底板會把臉的下半蓋掉一塊 ⇒ 藏起來
        -- （使用者 2026-12-02：「留意退 2D 的時候要六角形放進裡面」；設定頁直接選 2D 時 Build 本來就不顯示底板）
        if f.hexPlate and edb.ring == "hex" then f.hexPlate:SetShown(ok and true or false) end
        return
    end

    -- 明確選 2D 模式（或不是方形的頭像）才畫 2D。
    -- ⚠ 清空而不是 Hide：這個檔案上方立過規矩「model 永遠保持 Show，拿不到就
    -- ClearModel()，絕不 Hide」—— 對隱藏中的 model 呼叫 SetUnit 會落空，之後
    -- Show 出來就永久空白。清空的 model 不畫任何東西，視覺結果跟 Hide 一樣。
    pcall(f.model.ClearModel, f.model)
    f.modelKey = nil
    if pcall(SetPortraitTexture, f.tex2d, unit) then
        f.tex2d:Show()
    else
        f.tex2d:Hide()
    end
end

ns.RegisterElement{
    name = "portrait",
    order = 10,
    buckets = { "portrait", "model" },   -- 換人另走 unitchanged
    build = Build,
    update = Update,
}

------------------------------------------------------------
-- 鏡頭表的存取（給 /muf cam 與 Options/RaceCam.lua 的編輯介面）
--
-- 重畫分兩種：
--   CamRepaint  只重套鏡頭（ApplyCamera，照 f.camState 記的那組參數）：拖滑桿時每一格都叫，模型不重載 ⇒ 不閃
--   CamRefresh  清 modelKey 再叫 update（同 HealBlankModels，不另寫載入路徑）：文字指令、還原用
-- 兩支都涵蓋真實框與設定頁的預覽孿生（Options/Preview.lua），只動開了 raceCam、走 3D 的頭像
------------------------------------------------------------
local CAM_SET = { zoom = true, x = true, y = true, dist = true, width = true }

local function EachCamPortrait(fn)
    local n = 0
    local function visit(uf)
        local f = uf.elements and uf.elements.portrait
        local edb = uf.db and uf.db.elements and uf.db.elements.portrait
        if f and f.model and edb and edb.enabled ~= false and edb.raceCam and UsesModel(edb) then
            fn(uf, f, edb)
            n = n + 1
        end
    end
    for _, uf in pairs(ns.frames) do visit(uf) end
    if ns.Preview and ns.Preview.EachTwin then ns.Preview.EachTwin(visit) end
    return n
end

local function CamRefresh()
    return EachCamPortrait(function(uf, f, edb)
        f.modelKey = nil
        ns.Elements.portrait.update(uf, edb, "unitchanged")
    end)
end

local function CamRepaint()
    return EachCamPortrait(function(_, f, edb)
        -- 模型還沒載上（modelKey 是 nil）的不碰：下次載入時本來就會照新值套
        local st = f.camState
        if f.modelKey and st then ApplyCamera(f, edb, st.unit, st.sample) end
    end)
end

local function CamNum(v)
    return (("%.3f"):format(v):gsub("0+$", ""):gsub("%.$", ""))
end

-- 整張存檔表 ⇒ 可以直接蓋掉上面 RACE_CAM 那一段的 Lua（一行一個種族，key 照字母排）。存檔是空的 ⇒ nil
local function CamDumpLines()
    local t = type(MiliUI_UnitFrames_DB) == "table" and MiliUI_UnitFrames_DB.raceCam
    if type(t) ~= "table" then return nil end
    local races = {}
    for race in pairs(t) do
        if type(race) == "string" then races[#races + 1] = race end
    end
    table.sort(races)
    local lines = {}
    for _, race in ipairs(races) do
        local parts = {}
        for _, sex in ipairs({ 2, 3, 1 }) do
            local e = type(t[race]) == "table" and t[race][sex]
            if type(e) == "table" then
                local kv = {}
                for _, k in ipairs(CAM_KEYS) do
                    if tonumber(e[k]) then kv[#kv + 1] = k .. " = " .. CamNum(tonumber(e[k])) end
                end
                if #kv > 0 then parts[#parts + 1] = ("[%d] = { %s }"):format(sex, table.concat(kv, ", ")) end
            end
        end
        local key = race:match("^[%a_][%w_]*$") and race or ("[%q]"):format(race)
        if #parts > 0 then lines[#lines + 1] = ("    %s = { %s },"):format(key, table.concat(parts, ", ")) end
    end
    return #lines > 0 and lines or nil
end

-- 清掉一個種族×體型的存檔（種族那層空了一起拿掉）
local function CamClear(race, sex)
    local all = type(MiliUI_UnitFrames_DB) == "table" and MiliUI_UnitFrames_DB.raceCam
    local r = type(all) == "table" and all[race]
    if type(r) ~= "table" then return end
    r[sex] = nil
    if next(r) == nil then all[race] = nil end
end

-- 編輯介面用（Options/RaceCam.lua）。key ＝ 種族 token 或形態的 key，sex ＝ 2／3
ns.RaceCamData = {
    KEYS = CAM_KEYS,
    -- 生效的值與來源（"存檔"／"內建"／"設定"），edb ＝ 第 3 層用的頭像設定
    Resolve = function(edb, key, sex) return ResolveCam(edb or {}, key, sex) end,
    -- 這一欄寫進存檔（只寫這一欄，其餘照內建／設定）
    Set = function(key, sex, field, v)
        if not CAM_SET[field] or type(v) ~= "number" then return end
        local e = SavedRaceCam(key, sex, true)
        if e then e[field] = v end
    end,
    Clear = CamClear,
    -- 有沒有存檔：sex 給了只看那個體型
    HasSaved = function(key, sex)
        local all = type(MiliUI_UnitFrames_DB) == "table" and MiliUI_UnitFrames_DB.raceCam
        local r = type(all) == "table" and all[key]
        if type(r) ~= "table" then return false end
        if sex then return type(r[sex]) == "table" and next(r[sex]) ~= nil end
        for _, e in pairs(r) do
            if type(e) == "table" and next(e) ~= nil then return true end
        end
        return false
    end,
    -- 「匯出鏡頭表」：整段 RACE_CAM（含頭尾），存檔是空的就是一張空表
    DumpText = function()
        local lines = CamDumpLines() or {}
        table.insert(lines, 1, "local RACE_CAM = {")
        lines[#lines + 1] = "}"
        return table.concat(lines, "\n")
    end,
    Repaint = CamRepaint,
    Refresh = CamRefresh,
    -- 這個單位的種族 key（形態看那個框上的模型）與體型；不是玩家角色、秘密值 ⇒ nil。編輯介面開窗時先選它（目標 ＞ 自己）
    Identity = function(unit)
        local uf = ns.frames[unit]
        local f = uf and uf.elements and uf.elements.portrait
        return CamIdentity(unit, f and f.model)
    end,
    -- 畫面上（真實框，不含預覽孿生）正在吃種族鏡頭的頭像：{ [key] = { [sex] = true } }。
    -- 編輯介面標「畫面上」用：拉這些種族體型的滑桿，畫面上的頭像會跟著動
    OnScreen = function()
        local out = {}
        for _, uf in pairs(ns.frames) do
            local f = uf.elements and uf.elements.portrait
            local edb = uf.db and uf.db.elements and uf.db.elements.portrait
            local st = f and f.camState
            if st and st.unit and not st.sample and f.modelKey and edb and edb.enabled ~= false and edb.raceCam
                and UsesModel(edb) then
                local key, sex = CamIdentity(st.unit, f.model)
                if key then
                    out[key] = out[key] or {}
                    out[key][sex] = true
                end
            end
        end
        return out
    end,
}

------------------------------------------------------------
-- /muf cam：逐種族×體型校正鏡頭（寫帳號層存檔 MiliUI_UnitFrames_DB.raceCam，見 RACE_CAM 那一節）
--   /muf cam                 開編輯介面（Options/RaceCam.lua）
--   /muf cam info            印對象的種族／體型與每一欄生效的值（來源：存檔／內建／設定）
--   /muf cam zoom 0.8        寫進存檔（欄：zoom 縮放、x 左右、y 上下、dist 鏡頭距離倍數、width 模型框寬 ÷ 頭像寬），立刻重畫
--   /muf cam reset           清掉這個種族體型的存檔
--   /muf cam dump            整張存檔表印成可以直接貼進 RACE_CAM 的 Lua
-- 對象：目標是玩家角色就用目標，否則自己。讀到秘密值（受限內容裡的目標）同「不是玩家」⇒ 改用自己
------------------------------------------------------------
function ns.PortraitCam(args)
    local p = print
    local head = ns.PREFIX_COLOR .. "[米利頭像]|r "
    local cmd, val = (args or ""):match("^(%S*)%s*(.-)$")
    if cmd == "" then
        if ns.RaceCamUI and ns.RaceCamUI.Open then
            ns.RaceCamUI.Open()
            return
        end
        cmd = "info"
    end
    if cmd == "dump" then
        local lines = CamDumpLines()
        if not lines then
            p(head .. "鏡頭存檔是空的（還沒用 /muf cam 校正過）")
            return
        end
        p(head .. "鏡頭存檔（貼進 Elements/Portrait.lua 的 RACE_CAM）：")
        for _, line in ipairs(lines) do p(line) end
        return
    end

    if cmd ~= "info" and cmd ~= "reset" and not CAM_SET[cmd] then
        p(head .. "用法：/muf cam［info］［zoom｜x｜y｜dist｜width <數字>］［reset］［dump］；不帶參數開編輯介面")
        return
    end

    -- 對象：目標是玩家角色就用目標，否則自己（CamIdentity 對秘密值／不是玩家回 nil）。
    -- 形態（龍希爾人形、狼人人形）看那個框上的模型（框沒開 3D 就判不出形態，照種族本身）
    local function ModelOf(u)
        local uf = ns.frames[u]
        local f = uf and uf.elements and uf.elements.portrait
        return f and f.model
    end
    local unit, race, sex = "target", CamIdentity("target", ModelOf("target"))
    if not race then unit, race, sex = "player", CamIdentity("player", ModelOf("player")) end
    if not race then
        p(head .. "讀不到種族／體型（秘密值或不是玩家角色），鏡頭照頭像設定")
        return
    end
    local who = unit == "target" and "目標" or "自己"
    local raceName = UnitRace(unit)
    if ns.IsSecret(raceName) or type(raceName) ~= "string" then raceName = race end
    local label = ("%s：%s（%s）%s"):format(who, raceName, race, CAM_SEX[sex] or ("性別 " .. sex))

    if cmd == "reset" then
        CamClear(race, sex)
        local n = CamRefresh()
        p(head .. ("鏡頭存檔已清掉 —— %s；重畫 %d 個頭像"):format(label, n))
        return
    end

    if CAM_SET[cmd] then
        local v = tonumber(val)
        local positive = cmd == "dist" or cmd == "width"
        if not v or (positive and v <= 0) then
            p(head .. ("要給數字：/muf cam %s <數字>%s"):format(cmd, positive and "（大於 0）" or ""))
            return
        end
        local e = SavedRaceCam(race, sex, true)
        if not e then return end
        e[cmd] = v
        local n = CamRefresh()
        p(head .. ("%s ＝ %s 寫進存檔 —— %s；重畫 %d 個頭像"):format(cmd, CamNum(v), label, n))
        return
    end

    -- info：印目前生效的值。拿第一個開了 raceCam 的頭像的設定當第 3 層（樣式都給同一組；沒有就用 1／0／0）
    local edb
    for _, uf in pairs(ns.frames) do
        local e = uf.db and uf.db.elements and uf.db.elements.portrait
        if type(e) == "table" and e.raceCam and e.enabled ~= false then edb = e break end
    end
    p(head .. "鏡頭 —— " .. label)
    if not edb then
        p("  目前沒有頭像開了種族鏡頭（raceCam，鬥陣特攻 2 樣式會開）；下面的「設定」照預設 1／0／0 算")
        edb = {}
    end
    local c, src = ResolveCam(edb, race, sex)
    for _, k in ipairs(CAM_KEYS) do
        p(("  %-5s %s（%s）"):format(k, CamNum(c[k]), src[k]))
    end
    p("  改：/muf cam zoom 0.8、/muf cam x 0.02、/muf cam y -0.1、/muf cam dist 1.1、/muf cam width 0.8；清掉：/muf cam reset；匯出：/muf cam dump；介面：/muf cam")
end
