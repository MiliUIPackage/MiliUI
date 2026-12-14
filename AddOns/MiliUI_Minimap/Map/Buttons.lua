------------------------------------------------------------
-- 插件按鈕收納（取代 MBB）
--
-- 地圖旁那一圈第三方插件的圓鈕全部收走，分成兩個去處：
--
--   收納袋 (bag)   按一顆鈕才展開的格狀面板 —— 大多數按鈕都住這裡
--   常駐排 (pin)   永遠看得見的一條，貼著地圖某一邊 —— 玩家釘上去的那幾顆
--
-- 「釘出來」不是可有可無的裝飾：有些按鈕**本身就是讀數**（收件匣有沒有信、
-- 大秘境計時、拍賣掃描進度），把它們收進要點一下才看得到的袋子等於廢掉那顆按鈕。
-- 所以每顆按鈕都能單獨選「留在地圖上」。
--
-- ── 為什麼是「永久 reparent」而不是「藏起來再另外畫一份」 ──────────────
--
-- Ellesmere 走的是「把按鈕留在小地圖上、alpha 歸零、開面板時再借過去」，
-- 代價是要跟插件本身搶 Show/Hide：LibDBIcon 之類的函式庫會定時重新 Show 自己的
-- 圖示，所以那邊得掛 Show/Hide 掛勾、記錄「插件本來想不想顯示」、還要在面板開著
-- 的時候凍結那份紀錄。三段狀態機，每一段都有「面板開著時例外」。
--
-- 這裡選另一條：**搬進我們的容器就不還了**，只是容器有兩種。
-- 一旦不是 Minimap 的子框，插件再怎麼 Show 都只是「在我們的容器裡顯示」，
-- 完全不用搶 —— 而「留在地圖上」也不必走回頭路，換個容器就好。
--
-- ⚠ 戰鬥中不能 reparent／Hide 受保護的框，而且是**靜默**失敗（不丟 Lua 錯誤）。
--   所有掃描與搬移都閘在 InCombatLockdown 外面，戰鬥中排程等出戰鬥。
------------------------------------------------------------
local _, ns = ...

ns.Buttons = {}
local Buttons = ns.Buttons
local S = ns.Style
local P = ns.P
local W = ns.W

local bag, pin
local zone                    -- 常駐排那一條的「放置區」（拖曳時、或袋子開著但還沒釘任何東西時才出現）
local collected = {}          -- 陣列，依 db.btnOrder 排序（沒排過的照標籤 A-Z 接在後面）；元素是 frame
local isCollected = {}        -- [frame] = true
local scanQueued = false
local layoutQueued = false
local firedBag, firedPin       -- 上次 BagCountChanged 廣播出去的兩個數字（見 Layout）
local lastBagAnchor           -- 收納袋上一次開在哪一格（版面變了要照同一格重新定位）
local PlaceBag                -- 前置宣告：Layout 要叫，定義在「收納袋的開啟方向」段

-- 拖曳的狀態（見檔尾「拖曳」段）。放在檔頭是因為 MouseInPopup 也要讀
local drag = {}

------------------------------------------------------------
-- 不收的東西
--
-- 判準是「這顆按鈕代表**一個插件**嗎」。不是的就別收：
--   * 暴雪自己的功能鈕已經在 Skin.lua 排進地圖四角了
--   * 插件隔間是「所有插件的選單」，不是某一個插件的按鈕
--   * 地圖圖釘（HandyNotes、TomTom…）數量可以上百，而且它們是**地圖內容**
------------------------------------------------------------
local BLACKLIST = {
    MinimapZoomIn = true, MinimapZoomOut = true,
    MinimapBackdrop = true, MinimapCluster = true,
    GameTimeFrame = true,
    ExpansionLandingPageMinimapButton = true,
    AddonCompartmentFrame = true,
    MiniMapMailFrame = true,
    MiniMapTracking = true,
    QueueStatusMinimapButton = true,
    MinimapZoneTextButton = true,
    TimeManagerClockButton = true,
}

local PIN_PATTERNS = {
    "^HandyNotes", "^TomTom", "^HereBeDragons", "^Questie",
    "^GatherMate", "^Routes", "^pin", "^Pin", "^POI",
}

local function IsMapPin(name)
    for _, pat in ipairs(PIN_PATTERNS) do
        if name:match(pat) then return true end
    end
    return false
end

------------------------------------------------------------
-- 圓框裝飾
--
-- 第三方按鈕多半是「方形圖示 ＋ 一圈暴雪的金色圓框」。圓框在方形格子裡看起來
-- 就是一顆一顆的貼紙，所以拆掉，只留圖示本身。
--
-- 用**貼圖本體**（fileID 與路徑兩種都比）認，不用欄位名 —— 各家把那張圖放在
-- `.border` / `.Border` / 匿名 region 都有，認欄位名一定會漏。
------------------------------------------------------------
local JUNK_ID = {
    [136430] = true,   -- MiniMap-TrackingBorder
    [136467] = true,   -- UI-Minimap-Background
    [136477] = true,   -- UI-Minimap-ZoomButton-Highlight
}
local JUNK_PATH = {
    "Minimap\\MiniMap%-TrackingBorder",
    "Minimap\\UI%-Minimap%-Background",
    "Minimap\\UI%-Minimap%-ZoomButton%-Highlight",
}

local function IsJunk(region)
    if not region or not region.IsObjectType or not region:IsObjectType("Texture") then
        return false
    end
    local id = region.GetTextureFileID and region:GetTextureFileID()
    if id and JUNK_ID[id] then return true end
    local path = region.GetTexture and region:GetTexture()
    if type(path) == "string" then
        for _, pat in ipairs(JUNK_PATH) do
            if path:match(pat) then return true end
        end
    end
    return false
end

------------------------------------------------------------
-- 拆掉圖示上的遮罩
--
-- 帶遮罩的貼圖一改 TexCoord 就拋錯（Cannot set tex coords when texture has mask）。
-- 圓形遮罩跟上面那圈金色圓框是同一套造型 —— 我們要的是方形圖示，所以是**拆掉**
-- 而不是「有遮罩就跳過裁切」：跳過的話格子裡會留一顆圓的。
--
-- 遮罩有兩種，拆法不同：
--   * MaskTexture 物件（`AddMaskTexture`）：數得出來，逐張 `RemoveMaskTexture`。
--   * 舊式 `Texture:SetMask(檔案)`：**沒有 getter**，`GetNumMaskTextures` 也看不到它，
--     事前認不出來。但清得掉：餵**空字串**（不是 nil —— 參數是非 nilable 的字串，
--     nil 會直接拋參數錯）。認不出來所以無條件清，貼圖本體與錨點都不受影響。
------------------------------------------------------------
local function StripMask(tex)
    if tex.GetNumMaskTextures and tex.RemoveMaskTexture then
        for i = tex:GetNumMaskTextures(), 1, -1 do
            local mask = tex:GetMaskTexture(i)
            if mask then tex:RemoveMaskTexture(mask) end
        end
    end
    if tex.SetMask then tex:SetMask("") end
end

------------------------------------------------------------
-- 把一顆按鈕整成方形圖示
--
-- ⚠ **不做快照、不寫還原路徑。** 搬進來就不還了（見檔頭），留一份還原資料只是
--   讓每顆按鈕多帶一張表，而且那條路永遠不會被走到。要還原請 /reload ——
--   插件重新載入時會自己把圖示建回小地圖上。
------------------------------------------------------------
local function Normalize(btn)
    for _, region in ipairs({ btn:GetRegions() }) do
        if IsJunk(region) then
            region:SetAlpha(0)
            region:Hide()
        end
    end
    local hl = btn.GetHighlightTexture and btn:GetHighlightTexture()
    if hl and IsJunk(hl) then hl:SetTexture(nil) end

    ------------------------------------------------------------
    -- 找出「哪一張才是圖示」
    --
    -- ⚠ **不能無條件退回 `GetNormalTexture()`。** 有一類按鈕的 normal texture
    --   就是那圈暴雪圓框本身，圖示則是另一張子貼圖 —— 把圓框當圖示拉滿整格再
    --   裁 8%，結果是一張灰色的環蓋在整顆按鈕上，而且我們還把它提到 OVERLAY。
    --   那正是「圖示好像被上了一個遮罩」的第二個來源。
    --   退回之前先確認它不是我們認得的裝飾。
    ------------------------------------------------------------
    local icon = btn.icon or btn.Icon
    if not icon and btn.GetNormalTexture then
        local nt = btn:GetNormalTexture()
        if nt and not IsJunk(nt) then icon = nt end
    end
    if icon and icon.SetTexCoord then
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        -- ⚠ 往**上**提到 OVERLAY，不要壓到 ARTWORK。
        --   我們只拆得掉認得出來的暴雪圓框（JUNK_ID / JUNK_PATH）；自帶造型的
        --   插件會有一張我們不認識的裝飾貼圖留在 ARTWORK 上，把圖示壓下去等於
        --   讓那張貼圖蓋在圖示上面 —— 症狀就是「圖示像被上了一層遮罩」。
        --   提上來最壞情況只是裝飾被圖示蓋住，那正是我們要的結果。
        icon:SetDrawLayer("OVERLAY")
        -- 裁掉 8%：多數插件的圖示是整張方圖再蓋一個圓框，直接鋪滿會看到四個角落
        -- 的雜訊。8% 是「圓框內切正方形」的近似，跟暴雪自己的圖示裁法一致。
        --
        -- ⚠ **先拆遮罩再裁，而且這兩步擺最後、後面不要再接東西。** 帶遮罩的貼圖
        --   不收 SetTexCoord（見 StripMask）。這兩行摸的是別人貼圖上我們看不到的狀態，
        --   是整支 Normalize 裡唯一可能拋錯的地方；拋錯由 Scan 的逐顆隔離接住，
        --   擺最後的意思是「拋了也只少裁這一刀」—— 鋪滿與提層都已經做完。
        StripMask(icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

------------------------------------------------------------
-- 找出一顆按鈕的「圖示」貼圖（給設定頁的清單用）
--
-- 四條路，一條比一條寬：
--   1. `.icon` / `.Icon` 欄位（LibDBIcon 與多數插件）
--   2. normal texture，而且不是我們認得的暴雪圓框
--   3. 按鈕自己的 region 裡第一張「顯示中、有圖、不是圓框」的貼圖
--      （MiliUI_CharacterNotes 那種匿名 CreateTexture 的寫法）
--   4. 再往下一層子框找同樣的東西（Plumber 的資料片按鈕把貼圖全放在 VisualContainer 裡）
-- 找不到就回 nil，清單那列不畫圖示 —— 不要猜。
--
-- ⚠ 這支跟 Normalize 的判定**刻意不共用**：Normalize 會把找到的貼圖重錨、裁 8%，
--   對第 3、4 條路找到的貼圖（自訂圖集切片、住在子框裡）那樣做會把畫面弄壞；
--   清單只是**抄一份**來顯示，寬鬆一點沒有代價。
------------------------------------------------------------
local function HasImage(tex)
    if not tex or not tex.IsObjectType or not tex:IsObjectType("Texture") then return false end
    if IsJunk(tex) or not tex:IsShown() then return false end
    local atlas = tex.GetAtlas and tex:GetAtlas()
    if atlas and atlas ~= "" then return true end
    local file = tex:GetTexture()
    return file ~= nil and file ~= ""
end

local function FirstImageIn(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if HasImage(region) then return region end
    end
end

function Buttons.FindIcon(btn)
    local icon = btn.icon or btn.Icon
    if HasImage(icon) then return icon end
    if btn.GetNormalTexture then
        local nt = btn:GetNormalTexture()
        if HasImage(nt) then return nt end
    end
    icon = FirstImageIn(btn)
    if icon then return icon end
    for _, child in ipairs({ btn:GetChildren() }) do
        icon = FirstImageIn(child)
        if icon then return icon end
    end
end

------------------------------------------------------------
-- 把一顆按鈕的圖示抄到別的貼圖上（設定頁的晶片、拖曳時跟著游標的替身）
--
-- 圖集（atlas）與檔案兩種都要接；座標也要抄 —— 有些插件的圖示是一張大圖裡的
-- 一小塊（Plumber），套我們的 8% 裁切會切到別的東西。整張圖（0..1）的才裁。
-- 收進來的按鈕已經被 Normalize 裁過 8%，那種會走「照抄座標」那條，結果一樣。
-- 找不到圖示回 false，呼叫端自己決定要藏還是畫底色 —— 不要猜。
------------------------------------------------------------
function Buttons.CopyIcon(dst, btn)
    local icon = Buttons.FindIcon(btn)
    local atlas = icon and icon.GetAtlas and icon:GetAtlas()
    if atlas and atlas ~= "" then
        dst:SetTexCoord(0, 1, 0, 1)
        dst:SetAtlas(atlas)
        return true
    end
    if not icon then return false end
    local ulx, uly, llx, lly, urx, ury, lrx, lry = icon:GetTexCoord()
    local whole = ulx == 0 and uly == 0 and llx == 0 and lly == 1
        and urx == 1 and ury == 0 and lrx == 1 and lry == 1
    dst:SetTexture(icon:GetTexture())
    if whole then
        dst:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        dst:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
    end
    return true
end

------------------------------------------------------------
-- 名字與標籤
--
-- 名字是**設定的鍵**（存進 SavedVariables 的 pinned 表），所以一定要用 frame
-- 的名字而不是排序後的索引 —— 索引會隨著「今天載了哪些插件」變動。
------------------------------------------------------------
local function Label(btn)
    local name = btn:GetName() or ""
    return (name:gsub("^LibDBIcon1?0?_", "")
                :gsub("^Lib_GPI_Minimap_", "")
                :gsub("_?MinimapButton$", "")
                :gsub("_?MinimapFrame$", ""))
end
Buttons.Label = Label

local function IsPinned(btn)
    local name = btn:GetName()
    return name and ns.DB.Get().pinned[name] == true
end

------------------------------------------------------------
-- 順序
--
-- 玩家拖過的順序存在 `db.btnOrder`（frame 名字的陣列）。**一張表管兩個容器**：
-- 收納袋與常駐排各自照「誰在表裡比較前面」排，跨容器的先後沒有意義、也不必維護。
-- 一顆按鈕從袋子拖到常駐排，名字在表裡的位置換掉就好，不用兩張表互相搬。
--
-- 沒出現在表裡的（從沒拖過、剛裝的插件）排在所有排過的後面，彼此之間照標籤 A-Z ——
-- 所以從沒拖過的玩家看到的跟以前一模一樣。
-- 表裡**留著今天沒載入的插件的名字**：停用一陣子再開回來，順序還在。
------------------------------------------------------------
local function SortCollected()
    local rank = {}
    for i, name in ipairs(ns.DB.Get().btnOrder) do rank[name] = i end
    local huge = math.huge
    table.sort(collected, function(a, b)
        local na, nb = a:GetName(), b:GetName()
        local ra, rb = rank[na] or huge, rank[nb] or huge
        if ra ~= rb then return ra < rb end
        local la, lb = Label(a):lower(), Label(b):lower()
        if la ~= lb then return la < lb end
        -- 兩個插件取出一樣的標籤時用名字分先後，比較函式才是嚴格的
        return na < nb
    end)
end

-- 兩個容器各自排哪些、什麼順序（含插件自己藏起來的，LayoutInto 只排顯示中的）。
--
--   Arranged()             照存檔：平常的排版
--   Arranged(btn, p, k)    「這一刻放開的話」：btn 從原處拿掉，插在 p 那邊第 k 顆顯示中的按鈕前面
--                          （k 不算 btn 自己；k ≥ 顯示中的顆數＝排最後）
--
-- ⚠ 拖曳的預覽（Layout）與放下的存檔（MoveTo）**都走這一支**：畫面上看到的就是會存下來的，
--   放開時什麼都不會再移動（見拖曳段原則①）。兩邊各寫一份插入邏輯的話，總有一天會差一格。
local function Arranged(btn, toPinned, k)
    local lists = { [false] = {}, [true] = {} }
    local shown = 0
    for _, b in ipairs(collected) do
        if b ~= btn then
            local p = IsPinned(b) and true or false
            local list = lists[p]
            if btn and p == toPinned and b:IsShown() then
                if shown == k then list[#list + 1] = btn end
                shown = shown + 1
            end
            list[#list + 1] = b
        end
    end
    if btn and shown <= k then
        local list = lists[toPinned]
        list[#list + 1] = btn
    end
    return lists[false], lists[true]
end

------------------------------------------------------------
-- 掃描
------------------------------------------------------------
local function Qualifies(child)
    if isCollected[child] then return false end
    if child == bag or child == pin then return false end
    local name = child:GetName()
    if not name then return false end            -- 沒名字的多半是圖釘或內部框
    if BLACKLIST[name] then return false end
    if IsMapPin(name) then return false end
    if name:match("^MiliUIMinimap") then return false end

    -- 套組自己的小地圖鈕（各插件的 Libs/MiliUIMinimapButton.lua）帶記號，直接認、不用猜
    if child.miliuiMinimapButton == true then return true end

    -- LibDBIcon 的圖示有時是 Frame 不是 Button（函式庫版本差異）
    if child:IsObjectType("Button") then
        -- 尾巴是數字的多半是「同一個插件的第 N 個內部框」，不是主按鈕
        if name:match("%d+$") and not name:match("^LibDBIcon") then return false end
        return (child:GetWidth() or 0) >= 18
    end
    return name:match("^LibDBIcon") ~= nil
end

-- 插件自己開關圖示（LibDBIcon 的「隱藏小地圖按鈕」）時要重排，否則格子會留洞。
-- ⚠ 掛勾裡**只排程**，不要直接 Layout：Show/Hide 在戰鬥中也會被呼叫，
--   而且一次設定變更可能連續打十幾發。
local hooked = {}
local function HookVisibility(btn)
    if hooked[btn] then return end
    hooked[btn] = true
    -- ⚠ **只有顯示狀態真的變了才排重排。** 不少插件每個事件（甚至每幀）都會對
    --   自己的圖示叫一次 `Show()`，而那多半是「本來就顯示著」的重複呼叫 ——
    --   無條件排程等於把整條更新鏈（Layout → BagCountChanged → Bar.Update →
    --   掃全部好友）掛上每一幀。`_miliShown` 由 Layout 寫入，見那裡的註解。
    -- ⚠ 計數要放在**提前 return 之前**。第一輪剖析只在 QueueLayout 裡計數，
    --   於是「掛勾一秒被叫一千次但每次都提前 return」這種情況在報告上是
    --   **完全隱形的** —— 而那正是最可疑的一種：掛勾的執行頻率由別人決定，
    --   而執行期間的配置會被歸帳到我們頭上。
    hooksecurefunc(btn, "Show", function(self)
        ns.Count("hook:btn.Show")
        if self._miliShown then return end
        Buttons.QueueLayout()
    end)
    hooksecurefunc(btn, "Hide", function(self)
        ns.Count("hook:btn.Hide")
        if self._miliShown == false then return end
        Buttons.QueueLayout()
    end)
end

------------------------------------------------------------
-- 收下一顆按鈕
--
-- ⚠ **步驟的順序是契約**：登記 → 搬進容器 → 掛勾 → 整形。
--   Scan 是逐顆隔離的，這支半路拋錯的話，拋錯之前做完的就是那顆按鈕的最終狀態
--   （已經登記了，下一輪掃描不會再來一次）。所以「收下」這件事要先整件做完，
--   會因為**別人的貼圖處在我們沒見過的狀態**而拋錯的整形擺最後 ——
--   整形失敗的按鈕照樣在袋子裡、照樣跟著排版與重排，只是圖示沒整好。
--   反過來排（整形在掛勾前面）的話，失敗的那顆會是搬進來了卻沒掛勾的半成品：
--   插件開關它的時候格子不會重排。
------------------------------------------------------------
local function Collect(child)
    if not Qualifies(child) then return end
    isCollected[child] = true
    collected[#collected + 1] = child
    child:ClearAllPoints()
    -- ⚠ 收下的當場就搬進容器，不要等 Layout。Layout 只排「顯示中」的那些，
    --   插件自己關掉的按鈕會一直留在 Minimap 底下、而且**已經沒有錨點**
    --   （上一行剛清掉）—— 那種框一旦被插件 Show 回來就會出現在畫面左下角
    --   的原點上。先安置好，Layout 再管排哪一格。
    child:SetParent(IsPinned(child) and pin or bag)
    -- 有些按鈕自己會拖曳（LibDBIcon 的 minimapPos）。在格子裡沒有意義，
    -- 而且會被拖到容器外面再也找不回來。
    if child.SetMovable then child:SetMovable(false) end
    if child.RegisterForDrag then child:RegisterForDrag() end
    HookVisibility(child)
    Normalize(child)
end

function Buttons.Scan()
    ns.Count("Buttons.Scan")
    if not bag then return end
    if InCombatLockdown() then Buttons.Queue(); return end

    -- ⚠ 逐顆隔離：按鈕之間不能連坐（跟 Libs/Callbacks.lua 的 ns.Fire 同一條）。
    --   這裡摸的全是**別人的框**，什麼狀態都可能；沒隔離的時候一顆拋錯＝整輪掃描
    --   中斷 —— 子框順序排在它後面的全部沒收、這一輪也不排版，而錯誤訊息只會
    --   指向拋錯的那一顆，看不出其他按鈕是被它拖下水的。
    --   錯誤照常經 ns.ReportError 報出去，不吞；收下之後才拋的每顆只會報一次
    --   （它已經登記了，下一輪不會再進 Collect）。
    local before = #collected
    for _, child in ipairs({ Minimap:GetChildren() }) do
        xpcall(Collect, ns.ReportError, child)
    end

    -- 看「清單有沒有變長」而不是 Collect 有沒有跑完：半路拋錯的那顆也已經收下了，
    -- 一樣要排序、一樣要通知設定頁。
    if #collected > before then
        SortCollected()
        ns.Fire("ButtonsChanged")
    end
    Buttons.Layout()
end

function Buttons.Queue()
    if scanQueued then return end
    scanQueued = true
    local f = ns.scanWaiter
    if not f then
        f = CreateFrame("Frame")
        f:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            scanQueued = false
            ns.Safe(Buttons.Scan)
        end)
        ns.scanWaiter = f
    end
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
end

function Buttons.QueueLayout()
    ns.Count("Buttons.QueueLayout")
    if layoutQueued then return end
    layoutQueued = true
    C_Timer.After(0, function()
        layoutQueued = false
        ns.Safe(Buttons.Layout)
    end)
end

-- 設定頁用：目前收到的按鈕清單
function Buttons.List()
    return collected
end

function Buttons.Counts()
    return (bag and bag.count) or 0, (pin and pin.count) or 0
end

------------------------------------------------------------
-- 排版
--
-- 兩個容器共用一支排版：差別只有「幾欄」與「錨在哪」。
------------------------------------------------------------
local PAD = 4

-- 常駐排貼哪一邊 → { 容器的錨點, 相對 holder 的哪一角, x, y, 橫向? }
local PIN_SIDES = {
    top    = { "BOTTOMLEFT",  "TOPLEFT",     0,  1, true  },
    bottom = { "TOPLEFT",     "BOTTOMLEFT",  0, -1, true  },
    left   = { "TOPRIGHT",    "TOPLEFT",    -1,  0, false },
    right  = { "TOPLEFT",     "TOPRIGHT",    1,  0, false },
}

-- 回傳「排進去幾顆」。cols = 0 代表不限欄（單排）。
local function LayoutInto(parent, list, cols, size, gap)
    local shown = 0
    for _, btn in ipairs(list) do
        -- ⚠ 用 IsShown 不是 IsVisible：收納袋關著的時候整組都不可見，
        --   IsVisible 會讓每顆都被判定成隱藏、格子全空。
        if btn:IsShown() then
            local col, row
            if cols > 0 then
                col = shown % cols
                row = math.floor(shown / cols)
            else
                col, row = shown, 0
            end
            -- 父層沒變就不要重設：SetParent 會重算整條繼承鏈，
            -- 而 Layout 是每次插件開關圖示都會跑的。
            if btn:GetParent() ~= parent then btn:SetParent(parent) end
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", parent, "TOPLEFT",
                PAD + col * (size + gap), -(PAD + row * (size + gap)))
            btn:SetSize(size, size)

            ------------------------------------------------------------
            -- ⚠⚠ **reparent 不會把 strata 帶過來。**
            --
            --   frame 只有在「自己沒設過 strata」時才跟著父層走。LibDBIcon 會把
            --   它建的每顆按鈕**明確**釘在 MEDIUM，所以搬進 HIGH 的收納袋之後，
            --   按鈕還留在 MEDIUM —— 而收納袋的**底色貼圖**在 HIGH，
            --   於是那張底整片畫在圖示上面。
            --
            --   使用者看到的症狀是「圖示好像被上了一層遮罩」，而那層遮罩
            --   **就是我們自己的面板底**。`/framestack` 一看就穿幫：
            --     HIGH   → MiliUIMinimapButtonBag / .Center
            --     MEDIUM → LibDBIcon10_XXX
            --   同一個袋子裡沒被蓋到的那幾顆，剛好是自己就設成 HIGH 的按鈕。
            --
            --   `SetFixedFrameStrata/Level` 要先解掉，不然上面兩行是靜默無效的。
            ------------------------------------------------------------
            if btn.SetFixedFrameStrata then btn:SetFixedFrameStrata(false) end
            if btn.SetFixedFrameLevel then btn:SetFixedFrameLevel(false) end
            btn:SetFrameStrata(parent:GetFrameStrata())
            btn:SetFrameLevel(parent:GetFrameLevel() + 2)
            shown = shown + 1
        end
    end
    return shown
end

local function SizeContainer(frame, count, cols, size, gap, horizontal)
    if count == 0 then
        frame:SetSize(1, 1)
        return
    end
    local c, r
    if cols > 0 then
        c = math.min(cols, count)
        r = math.ceil(count / cols)
    elseif horizontal then
        c, r = count, 1
    else
        c, r = 1, count
    end
    frame:SetSize(c * size + (c - 1) * gap + PAD * 2,
                  r * size + (r - 1) * gap + PAD * 2)
end

-- 常駐排的方位（存檔裡不認得的值一律當預設的「下方」，跟 DB 預設一致）
local function PinSide(db)
    local s = db.pinSide
    return PIN_SIDES[s] and s or "bottom"
end

local function PinHorizontal()
    return PIN_SIDES[PinSide(ns.DB.Get())][5]
end

------------------------------------------------------------
-- 收納袋的尺寸
--
-- 跟常駐排不一樣的兩件事：
--   * **空的也要有大小。** 全部釘出去之後袋子還是要打得開 —— 那是把按鈕拖回來的地方。
--     給一整列的寬、一格的高，中間寫「拖回這裡就收進袋子」。
--   * 底下可能多一行說明（還沒拖過東西的玩家才有，見拖曳段的 dragLearned）。
--     說明在的時候寬度撐到滿欄，不然只有兩三顆的袋子會把一句話折成五行。
------------------------------------------------------------
local function SizeBag(count, cols, size, gap)
    local fullW = cols * size + (cols - 1) * gap + PAD * 2
    local w, h
    if count == 0 then
        w, h = fullW, size + PAD * 2
    else
        local c, r = math.min(cols, count), math.ceil(count / cols)
        w = c * size + (c - 1) * gap + PAD * 2
        h = r * size + (r - 1) * gap + PAD * 2
    end
    bag.empty:SetShown(count == 0)
    bag.empty:SetSize(fullW - PAD * 2, size)
    local hint = not ns.DB.Get().dragLearned
    bag.hint:SetShown(hint)
    if hint then
        w = math.max(w, fullW)
        bag.hint:SetWidth(w - PAD * 2)
        h = h + bag.hint:GetStringHeight() + PAD
    end
    bag:SetSize(w, h)
end

------------------------------------------------------------
-- 放置區：常駐排「可以放東西的那一整條」
--
-- 常駐排本身只有內容那麼長、沒東西時根本不顯示 —— 拿它當拖曳的目標，空的時候
-- 就沒地方放。所以另外一條 zone：跟常駐排同一個起點、拉滿地圖那一邊的全長、
-- 厚度一列。它只在兩種時候出現：
--   * 拖曳中：告訴玩家「放這裡會固定」，游標進去就亮起來
--   * 袋子開著、但還沒釘任何東西：空的一條寫著「拖到這裡：固定顯示」——
--     這是「拖出去＝固定」唯一看得到的入口，沒有它玩家不會知道可以拖
-- 其餘時候藏著，平常的畫面跟以前一模一樣。
--
-- ⚠ 起點必須跟常駐排的錨點**完全一致**（同一個參照框、同一個位移）：
--   拖曳段算「插在第幾顆前面」是拿 zone 的左上角當常駐排的左上角在算。
------------------------------------------------------------
local function PlaceZone(db, size)
    local rowH = size + PAD * 2
    local g = P.Scale(3)
    local side = PinSide(db)
    zone:ClearAllPoints()
    if side == "top" then
        zone:SetPoint("BOTTOMLEFT", ns.holder, "TOPLEFT", 0, g)
        zone:SetPoint("BOTTOMRIGHT", ns.holder, "TOPRIGHT", 0, g)
        zone:SetHeight(rowH)
    elseif side == "left" then
        zone:SetPoint("TOPRIGHT", ns.holder, "TOPLEFT", -g, 0)
        zone:SetPoint("BOTTOMRIGHT", ns.holder, "BOTTOMLEFT", -g, 0)
        zone:SetWidth(rowH)
    elseif side == "right" then
        zone:SetPoint("TOPLEFT", ns.holder, "TOPRIGHT", g, 0)
        zone:SetPoint("BOTTOMLEFT", ns.holder, "BOTTOMRIGHT", g, 0)
        zone:SetWidth(rowH)
    else
        local above = (ns.infoBar and ns.infoBar:IsShown()) and ns.infoBar or ns.holder
        zone:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -g)
        zone:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -g)
        zone:SetHeight(rowH)
    end
end

-- 放置區的顯示與上色。狀態只換明暗、色相永遠是職業色（miliui-color-states）
--
-- 袋子開著就一直顯示（MouseInPopup 要拿它的矩形當「游標還在整理範圍裡」），
-- 只是有釘東西又沒在拖的時候整塊透明 —— 那時候畫出來只會在常駐排後面多一條框。
local function RefreshZone()
    if not zone then return end
    local open = bag and bag:IsShown()
    local empty = not pin or (pin.count or 0) == 0
    local show = drag.btn or open
    zone:SetShown(show and true or false)
    if not show then return end
    S.SetEdge(zone, S.WHITE)    -- 邊寬照 zone 自己的有效縮放，變了才重下
    local r, g, b = S.Accent()
    if drag.btn then
        zone:SetBackdropBorderColor(r, g, b, 1)
        zone:SetBackdropColor(r, g, b, drag.toPinned == true and 0.30 or 0.12)
    elseif empty then
        zone:SetBackdropBorderColor(r, g, b, 0.5)
        zone:SetBackdropColor(1, 1, 1, 0.04)
    else
        zone:SetBackdropBorderColor(0, 0, 0, 0)
        zone:SetBackdropColor(0, 0, 0, 0)
    end
    -- 直的那條（左／右）只有一格寬，塞不下字
    zone.text:SetShown(empty and PinHorizontal())
end

function Buttons.Layout()
    ns.Count("Buttons.Layout")
    if not bag or not ns.holder then return end
    if InCombatLockdown() then return end        -- reparent 會被封鎖；出戰鬥時 Scan 會補
    local db = ns.DB.Get()
    local size = P.Scale(db.btnSize)
    local gap  = P.Scale(db.btnGap)

    -- 分兩堆。順序沿用 collected 的排序（玩家拖過的順序，沒拖過的照 A-Z）。
    -- 拖曳中有目標的話排成「這一刻放開的話」的樣子（預覽，見拖曳段原則①）
    local bagList, pinList
    if drag.btn and drag.toPinned ~= nil then
        bagList, pinList = Arranged(drag.btn, drag.toPinned, drag.k)
    else
        bagList, pinList = Arranged()
    end

    local cols = math.max(1, db.btnColumns)
    local nBag = LayoutInto(bag, bagList, cols, size, gap)
    SizeBag(nBag, cols, size, gap)
    -- 記下每顆按鈕**這次排版時的顯示狀態**，Show/Hide 掛勾靠它判斷「版面會不會變」
    for _, btn in ipairs(collected) do btn._miliShown = btn:IsShown() end

    bag.count = nBag

    ------------------------------------------------------------
    -- 常駐排：單排（橫或直），不折行
    --
    -- 不折行是刻意的 —— 常駐排會**永遠佔著畫面**，讓它長成兩行等於默許玩家
    -- 把二十顆都釘出來，那就回到我們要解決的問題本身了。
    -- 釘太多就會超出地圖邊界，那個難看正是「你釘太多了」的訊號。
    ------------------------------------------------------------
    local sideKey = PinSide(db)
    local side = PIN_SIDES[sideKey]
    local horizontal = side[5]
    local nPin = LayoutInto(pin, pinList, horizontal and 0 or 1, size, gap)
    SizeContainer(pin, nPin, 0, size, gap, horizontal)
    pin:ClearAllPoints()
    if sideKey == "bottom" and ns.infoBar and ns.infoBar:IsShown() then
        -- ⚠ 地圖正下方是**社交列**的位置，直接貼 holder 的底會疊在它上面。
        --   有社交列就接在它下面，沒有才貼地圖。（PlaceZone 跟著同一條規則）
        pin:SetPoint("TOPLEFT", ns.infoBar, "BOTTOMLEFT", 0, -P.Scale(3))
    else
        pin:SetPoint(side[1], ns.holder, side[2], P.Scale(side[3] * 3), P.Scale(side[4] * 3))
    end
    pin:SetShown(nPin > 0)
    pin.count = nPin

    PlaceZone(db, size)
    RefreshZone()
    -- 袋子開著的時候版面變了（尺寸、方位、社交列開關）：照同一格重新定位
    if bag:IsShown() then PlaceBag(lastBagAnchor) end

    -- ⚠ 只在數字真的變了才廣播。這條廣播的下游是「掃一遍全部好友」，
    --   而 Layout 可能被每幀觸發（見 HookVisibility）—— 無條件 Fire 等於
    --   把最貴的那支掛上每一幀。
    -- 拖曳中的預覽不廣播：社交列與設定頁只認放下之後的結果，比的也是上次廣播出去的數字
    if not drag.btn and (nBag ~= firedBag or nPin ~= firedPin) then
        firedBag, firedPin = nBag, nPin
        ns.Fire("BagCountChanged")
    end
end

------------------------------------------------------------
-- 釘住／取消釘住
------------------------------------------------------------
function Buttons.SetPinned(name, pinned)
    if not name then return end
    ns.DB.Get().pinned[name] = pinned or nil
    ns.Safe(Buttons.Layout)
end

function Buttons.GetPinned(name)
    return name and ns.DB.Get().pinned[name] == true
end

------------------------------------------------------------
-- 搬到某個容器的第幾格（拖曳放下時走這支）
--
-- slot：在目的地**顯示中**的按鈕裡（不算正在搬的這顆）插在第幾顆前面，0 起算；
-- 等於顯示中的顆數就是排最後。藏著的按鈕（插件自己關掉圖示的）不佔格子，
-- 但在順序表裡照樣有位置 —— 跟著前後鄰居走，之後被 Show 回來時還在原處附近。
--
-- ⚠ 2026-12-14 起釘選的主要入口是拖曳（設定頁的兩區是第二條路）。以前的
--   「釘選按鈕到○○」那句話整個拿掉了：方位改在設定頁點地圖的四邊，
--   不用再讀一句話去想像按鈕會出現在哪。
------------------------------------------------------------
function Buttons.MoveTo(name, toPinned, slot)
    local db = ns.DB.Get()
    local moving
    for _, b in ipairs(collected) do
        if b:GetName() == name then moving = b; break end
    end
    if not moving then return end
    toPinned = toPinned and true or false
    local bagList, pinList = Arranged(moving, toPinned, slot)
    local dest, other = bagList, pinList
    if toPinned then dest, other = pinList, bagList end
    db.pinned[name] = toPinned or nil

    -- 新的順序表：目的地照新排法、另一邊照舊。
    -- 表裡今天沒收到的名字（停用中的插件）**留在原本的鄰居後面**，不是全部丟到最後 ——
    -- 不然停用期間拖過任何一顆，那個插件開回來就排到最後面去了。
    -- 作法：舊表裡每個缺席的名字掛在它前面最近的「在場」名字後面，重建時跟著那個名字走。
    local present = {}
    for _, b in ipairs(collected) do present[b:GetName()] = true end
    local lead, after, prev = {}, {}, nil
    for _, n in ipairs(db.btnOrder) do
        if present[n] then
            prev = n
        elseif prev then
            after[prev] = after[prev] or {}
            table.insert(after[prev], n)
        else
            lead[#lead + 1] = n
        end
    end
    local order, seen = {}, {}
    local function Push(n)
        if n and not seen[n] then
            seen[n] = true
            order[#order + 1] = n
            for _, a in ipairs(after[n] or {}) do
                if not seen[a] then
                    seen[a] = true
                    order[#order + 1] = a
                end
            end
        end
    end
    for _, n in ipairs(lead) do Push(n) end
    for _, b in ipairs(dest) do Push(b:GetName()) end
    for _, b in ipairs(other) do Push(b:GetName()) end
    db.btnOrder = order

    SortCollected()
    ns.Safe(Buttons.Layout)
    ns.Fire("ButtonsChanged")
end

-- 設定頁「恢復字母順序」：清掉順序表，全部回到 A-Z（釘不釘不變）
function Buttons.ResetOrder()
    ns.DB.Get().btnOrder = {}
    SortCollected()
    ns.Safe(Buttons.Layout)
    ns.Fire("ButtonsChanged")
end

function Buttons.HasCustomOrder()
    return #ns.DB.Get().btnOrder > 0
end

------------------------------------------------------------
-- 收納袋的開啟方向
--
-- 小地圖預設在畫面右上角，面板往左下長才不會出畫面。但地圖是可以搬的，
-- 所以方向**每次開啟時算**：地圖在螢幕右半就往左開，左半就往右開。
-- 寫死方向的話，把地圖搬到左邊的人會看到面板一半在畫面外。
------------------------------------------------------------
-- 常駐排在下方時，袋子要讓出那一條 —— 不讓的話一開袋子就整片蓋住釘出來的按鈕
-- （兩個都從社交列下緣往下長；2026-12-14 畫提案時才發現）。
-- 讓的是「一整列」而不是「現在有幾顆」：空的時候那條是「拖到這裡」的放置區，
-- 而且釘一顆、收一顆的時候袋子不會上下跳。
-- zone 跟著地圖的整體縮放、袋子掛 UIParent，兩邊單位不同，換算到袋子自己的單位。
local function BagClearance()
    local db = ns.DB.Get()
    if PinSide(db) ~= "bottom" or not zone then return 0 end
    local rowH = P.Scale(db.btnSize) + PAD * 2
    return (P.Scale(3) + rowH) * zone:GetEffectiveScale() / bag:GetEffectiveScale()
end

-- anchor = 社交列裡那一格（沒有的話退回整條社交列，再退回地圖）
function PlaceBag(anchor)
    anchor = anchor or ns.infoBar or ns.holder
    if not anchor then return end
    lastBagAnchor = anchor
    bag:ClearAllPoints()
    -- GetCenter 是 anchor 自己縮放下的單位（社交列有整體縮放），換成 UIParent 的才能跟螢幕寬比
    local cx = anchor:GetCenter()
    if cx then cx = cx * anchor:GetEffectiveScale() / UIParent:GetEffectiveScale() end
    local mid = (GetScreenWidth() or 1920) / 2
    local y = -P.Scale(3) - BagClearance()
    -- 往下開（社交列在地圖下面，往上開會蓋住地圖），左右靠螢幕的哪一半決定：
    -- 寫死方向的話，把地圖搬到左邊的人會看到袋子一半在畫面外。
    if cx and cx > mid then
        bag:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, y)
    else
        bag:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
    end
end

function Buttons.IsOpen()
    return bag and bag:IsShown() or false
end

-- 開（已經開著就只是重新定位）。社交列點那一格時走這支；
-- 「游標離開就關」的判定在 Panel/Bar.lua 的 Hover 段，不在這裡。
function Buttons.Open(anchor)
    if not bag then return end
    -- 收進來的按鈕裡若有 secure 的（有些插件的小地圖鈕是 SecureActionButton），
    -- 袋子就連坐成保護框，戰鬥中 Show/SetPoint 都會被封鎖 —— 那就不開，出戰鬥再說。
    if InCombatLockdown() and bag:IsProtected() then return end
    if not bag:IsShown() then
        Buttons.Scan()      -- 開的那一刻補掃一次：晚載入的插件才收得到
    end
    PlaceBag(anchor)
    bag:Show()
    -- ⚠ 提示跟袋子**開在同一個位置**（都是從那一格的下緣往下長），而提示是
    --   TOOLTIP 層、袋子是 HIGH 層 ⇒ 提示的不透明底會整片蓋在圖示上，
    --   看起來就像那排圖示被上了一層灰紗。開袋子的當下先把提示收掉。
    ns.Tip.Close()
end

-- 開關（/mmap bag 用：沒有格子可以滑的時候，袋子要能用指令開、再用指令關）
function Buttons.Toggle(anchor)
    if not bag then return end
    if bag:IsShown() then bag:Hide(); return end
    Buttons.Open(anchor)
end

function Buttons.Close()
    if not bag then return end
    if InCombatLockdown() and bag:IsProtected() then return end
    bag:Hide()
end

------------------------------------------------------------
-- 「游標停在袋子開出來的東西上」
--
-- 袋子裡的第三方按鈕按下去大多會開自己的選單，而那些選單**不是袋子的子框**。
-- 游標移過去，在「滑過就開、離開就關」的判定裡就等於離開了袋子 —— 袋子一收，
-- 選單的錨點（那顆按鈕）跟著不見，選單也就沒了。**移過去點的那一下永遠點不到。**
--
-- 認不了名字：各家用的下拉函式庫不同（LibUIDropDownMenu、暴雪那套新選單、
-- 自己畫的框都有人用），列白名單一定會漏。所以認**關係**：
--
--   1. 從游標所在的框往上走**父鏈與錨點鏈**，走得回袋子 ⇒ 是袋子裡的按鈕開的。
--      （選單多半 `SetPoint(..., 那顆按鈕, ...)`，或乾脆掛在按鈕底下。）
--   2. 走不回來 —— 錨在游標上的選單就是這種 —— 退到第二條：那個框**站在袋子
--      之上**就算。袋子在 HIGH，選單一律 DIALOG 以上，一般的介面沒那麼高。
--      多留住的那幾個誤判沒有代價：游標移開就照常關。
--
-- ⚠ 只在袋子開著、而且游標已經不在格子也不在袋子上的那幾幀才會被問到
--   （Panel/Bar.lua 的 watcher 問完前兩題才問這題），不是每幀的常駐成本。
------------------------------------------------------------
local STRATA_RANK = {
    BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4,
    DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}
local MAX_HOP = 8      -- 鏈走這麼多層還沒走回袋子就當它不是（也順便擋掉環）

local function FromBag(frame, hop)
    if type(frame) ~= "table" or not frame.GetParent then return false end
    if frame == bag then return true end
    -- 走到共同祖先就收工：再往上每一個框都「是 UIParent 的後代」，沒有分辨力
    if frame == UIParent or frame == WorldFrame then return false end
    hop = (hop or 0) + 1
    if hop > MAX_HOP then return false end

    if FromBag(frame:GetParent(), hop) then return true end

    if frame.GetNumPoints then
        for i = 1, frame:GetNumPoints() do
            -- ⚠ pcall＋SafeValue：GetPoint 是有人覆寫過的函式（Cell 就有一支
            --   回傳秘密字串的版本），而錨點在 12.1 可能是秘密值 —— 拿去比較會炸。
            local ok, _, rel = pcall(frame.GetPoint, frame, i)
            rel = ok and ns.Secret.SafeValue(rel, nil) or nil
            if type(rel) == "table" and rel ~= frame and FromBag(rel, hop) then
                return true
            end
        end
    end
    return false
end

local function AboveBag(frame)
    if not frame.GetFrameStrata or not frame.GetFrameLevel then return false end
    -- ⚠ 鋪滿螢幕的框不算。選單函式庫幾乎都會在選單底下鋪一張「點外面就關掉」的
    --   透明大鈕（我們自己的 ContextMenu 也有一張），那種鈕站在最上層又蓋滿整個
    --   畫面 —— 把它當成選單的話，游標不管移到哪裡都「還在選單上」，袋子就再也
    --   關不掉了。選單本身不可能有那麼大。
    local w, h = frame:GetWidth(), frame:GetHeight()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if w and h and sw and sh and w >= sw * 0.9 and h >= sh * 0.9 then return false end
    -- 12.1.7：GetFrameStrata 對帶 FrameStrata 秘密面向的框回秘密字串，拿去查表會直接報錯
    -- ⇒ 秘密就當成「不在袋子上面」（袋子照常收，失敗方向安全）
    local fs, bs = frame:GetFrameStrata(), bag:GetFrameStrata()
    if issecretvalue and (issecretvalue(fs) or issecretvalue(bs)) then return false end
    local a = STRATA_RANK[fs] or 0
    local b = STRATA_RANK[bs] or 0
    if a ~= b then return a > b end
    return (frame:GetFrameLevel() or 0) > (bag:GetFrameLevel() or 0)
end

function Buttons.MouseInPopup()
    if not bag or not bag:IsShown() then return false end
    -- 拖曳中（或按住了還沒拖遠）一律算還在：游標要離開袋子去常駐排放東西，
    -- 這時候把袋子收掉等於拖到一半東西不見了
    if drag.btn or drag.press then return true end
    -- 常駐排與放置區在袋子開著時是同一套「整理」的一部分（拖進拖出、排順序）。
    -- zone 在袋子開著時一律顯示（有釘東西時是透明的，見 RefreshZone）：拖到那排的空白處
    -- 放開之後，游標底下可能沒有任何按鈕，不算進來的話袋子 0.35 秒後就自己收掉。
    if pin and pin:IsShown() and pin:IsMouseOver() then return true end
    if zone and zone:IsShown() and zone:IsMouseOver() then return true end
    -- 常駐排在上／左／右時，從袋子（社交列底下）過去要穿過整張地圖 —— 地圖與社交列也算
    if ns.holder and ns.holder:IsMouseOver() then return true end
    if ns.infoBar and ns.infoBar:IsShown() and ns.infoBar:IsMouseOver() then return true end
    local foci = GetMouseFoci and GetMouseFoci()
    if not foci then
        local one = GetMouseFocus and GetMouseFocus()
        foci = one and { one } or nil
    end
    if not foci then return false end
    for _, f in ipairs(foci) do
        if type(f) == "table" and f.GetParent and f ~= UIParent and f ~= WorldFrame then
            if FromBag(f) or AboveBag(f) then return true end
        end
    end
    return false
end

------------------------------------------------------------
-- 拖曳：排順序、固定、收回（2026-12-14）
--
-- 收納袋開著的時候，按住任何一顆（袋子裡的或常駐排上的）往外拖：
--   拖到袋子裡        → 收進袋子，落在游標那一格（本來就在袋子裡＝排順序）
--   拖到常駐排那一條  → 固定顯示，落在游標那一格（本來就在那排＝排順序）
--   其他地方          → 放開什麼都不變
-- 袋子關著不能拖：拖曳是「整理」，打開袋子就是進入整理。常駐排平常只是一排按鈕。
--
-- ── 兩條原則 ──────────────────────────────────────────────
--
-- ① **拖的過程中，畫面就是放開後的結果。**
--    游標在哪一格，拖的那顆就（淡淡的）排在那一格、其他的讓開；離開袋子與那一條就回原位。
--    放開只是把它變回不透明 —— 什麼都不再移動。預覽跟存檔走同一支 Arranged，
--    「看到的」與「放下去的」不可能對不上。
--    目標是「游標在第幾格」不是「插在哪條縫」：預覽裡那一格永遠就在游標底下，
--    所以不會在兩格之間來回跳，放開時游標底下也一定是剛拖的那顆。
--
-- ② **拖曳中，拖的那顆點不下去；其他東西不理滑鼠。**
--    ⚠⚠ 暴雪把一次按住綁在**按下的那個框**上：放開一定回到它，上面蓋什麼都一樣。
--      （2026-12-14 實機：第二版鋪了全螢幕吃滑鼠的遮罩想接住放開，BugSack、MDT、MCDM、MUF
--      放開照樣打開。）而原則①讓它放開時正好就在游標底下 —— 不擋就是一次點擊。
--    ⇒ 開始拖的那一刻把它「抬起來」（Lift）：Button 停用（OnClick 不送 —— 第一版實機驗過）
--      ＋關掉它的滑鼠點擊（有些插件在 OnMouseUp 開選單，停用的 Button 照樣收得到 OnMouseUp）；
--      收尾才放回去（Land）。只碰「這一顆、這一次拖曳」，不必知道每顆按鈕自己怎麼判點擊。
--    遮罩（shield）管的是另一件事：拖的路上游標掃過的別顆按鈕不跳提示、社交列的格子不開名單。
--    ⚠ 收尾要等**那一下放開派送出去之後**。這裡靠 OnUpdate 輪詢，看到鍵已放開時放開事件可能
--      還沒派送（第一版實機：輪詢當場重排完，那一下才送到）—— 當下就放回去，它就被點到。
--      所以看到放開的**下一幀**才收尾。
--
-- ── 為什麼自己偵測拖曳、不用按鈕的 OnDragStart ─────────────────
--
-- 那些按鈕是別人的。LibDBIcon 在 `Refresh`／`Unlock`（玩家在那個插件的設定裡切
-- 「鎖定小地圖按鈕」就會叫）時會把**它自己的** OnDragStart 重新 SetScript 回去，
-- 而那支會把按鈕沿著小地圖的圓周拖走、SetPoint 到 Minimap 上 —— 直接從格子裡被拔出來。
-- Collect 裡 `RegisterForDrag()` 清掉拖曳，就是為了讓那支永遠觸發不了。
-- 所以這裡**不碰按鈕的任何腳本**：袋子開著的期間每幀看一次左鍵有沒有按著、
-- 按下那一刻游標底下是哪顆收進來的按鈕，按著移動超過門檻才算開始拖。
-- 沒拖遠就放開＝普通的點擊，照常交給那個插件（那時候還沒有遮罩）。
--
-- ── 走過的路（2026-12-14，別走回去） ─────────────────
-- 第一版：原處留一顆變淡的、跟著游標的替身、縫裡畫一條插入線，**放開才重排** ——
--   放開的瞬間整片遞補、游標底下換成了別顆（使用者：「放開之後不是我剛剛拖曳的按鈕，好混亂」）；
--   放開也被當成點擊，補了「停用 0.1 秒」的計時器、共用層的「按下記錄＋過期時間」。
-- 第二版：原則①＋「遮罩接住放開」，拆掉停用 —— 但放開根本不會落到遮罩上（見原則②），全部都會打開。
-- 現在：原則①＋抬起來的那顆在**收尾那一刻**放回去（不是計時器），共用層的點擊走暴雪 OnClick。
--
-- 成本：只在袋子開著時跑，每幀一次 IsMouseButtonDown；拖曳中游標換格子的那一幀才重排。
-- ⚠ 戰鬥中排不了版（reparent 會被靜默封鎖，見檔頭）：不開始拖；拖到一半進戰鬥就沒有目標
--   （放開什麼都不變），出戰鬥再照存檔排回來。遮罩是我們自己的框，戰鬥中照樣收得掉；
--   抬起來的那顆若是受保護的框，等出戰鬥才放回去。
------------------------------------------------------------
local DRAG_START = 8            -- 按著移動超過這麼多（游標座標）才算開始拖；再小會把手抖當成拖
local ghost, shield             -- 跟著游標的替身、拖曳中的遮罩（Build 裡建）
local wasDown = false
local watch = CreateFrame("Frame")
watch:Hide()

-- 游標底下是哪一顆收進來的按鈕（往上走幾層父框：有些按鈕吃滑鼠的是圖示所在的子框）
-- ⚠ 走到之後還要確認游標**真的在那顆按鈕的矩形裡**：有些插件把自己的選單掛在小地圖鈕
--   底下（見 MouseInPopup 的註解），在選單裡拖滑桿、點選項時手抖，往上走也會走到那顆鈕 ——
--   不擋的話玩家只是在操作選單，按鈕順序卻被悄悄搬了。
local function ButtonUnderCursor()
    local foci = GetMouseFoci and GetMouseFoci()
    if not foci then
        local one = GetMouseFocus and GetMouseFocus()
        foci = one and { one } or nil
    end
    if not foci then return end
    for _, f in ipairs(foci) do
        local cur = f
        for _ = 1, 4 do
            if type(cur) ~= "table" then break end
            if isCollected[cur] then
                if cur:IsMouseOver() then return cur end
                break
            end
            if not cur.GetParent then break end
            cur = cur:GetParent()
        end
    end
end

-- 游標座標換成某個框自己的座標（從左上角量，往右往下為正）；不在框裡回 nil
local function LocalPoint(frame, x, y)
    if not frame or not frame:IsVisible() then return end
    local l, b, w, h = frame:GetRect()
    if not l then return end
    local s = frame:GetEffectiveScale()
    local fx, fy = x / s - l, y / s - b
    if fx < 0 or fy < 0 or fx > w or fy > h then return end
    return fx, h - fy
end

-- 一個容器裡顯示中、不算 except 的有幾顆
local function ShownCount(pinned, except)
    local n = 0
    for _, b in ipairs(collected) do
        if b ~= except and b:IsShown() and (IsPinned(b) and true or false) == pinned then n = n + 1 end
    end
    return n
end

-- 沿一個方向量，游標在第幾格（0 起算）。格子照 LayoutInto 排：從 PAD 起每 step 一格，
-- 縫的一半歸前一格、一半歸後一格
local function CellAt(along, step, gap)
    return math.floor((along - PAD + gap / 2) / step)
end

-- 抬起來／放回去（原則②）。只記、只還原我們自己改掉的：本來就被插件停用的按鈕不碰。
-- 受保護的框（收進來的偶爾有 secure 的）戰鬥中改不了 —— 那種等出戰鬥再放回去。
local lifted = {}               -- [frame] = { enable = bool, click = bool, mouse = bool }：我們改掉了哪幾樣
local landing = CreateFrame("Frame")

local function Lift(btn)
    if lifted[btn] then return end
    local r = {}
    if btn.IsEnabled and btn.Disable and btn:IsEnabled() then
        r.enable = true
        btn:Disable()
    end
    if btn.SetMouseClickEnabled and btn.IsMouseClickEnabled then
        if btn:IsMouseClickEnabled() then
            r.click = true
            btn:SetMouseClickEnabled(false)
        end
    elseif btn:IsMouseEnabled() then
        r.mouse = true
        btn:EnableMouse(false)
    end
    lifted[btn] = r
end

local function Land(btn)
    local r = lifted[btn]
    if not r then return end
    if InCombatLockdown() and btn:IsProtected() then
        landing:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    lifted[btn] = nil
    if r.enable then btn:Enable() end
    if r.click then btn:SetMouseClickEnabled(true) end
    if r.mouse then btn:EnableMouse(true) end
end

landing:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    for btn in pairs(lifted) do
        if btn ~= drag.btn then ns.Safe(Land, btn) end
    end
end)

local function Clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- 游標現在指著哪裡：回 (要不要固定, 落在第幾格)；哪裡都不是回 nil（＝放開什麼都不變）
-- 格數照「放進來之後」算：目標容器裡其他顯示中的 n 顆＋拖的這顆 —— 跟預覽畫出來的一樣多
local function Aim(x, y)
    local db = ns.DB.Get()
    local size, gap = P.Scale(db.btnSize), P.Scale(db.btnGap)
    local step = size + gap
    -- 先問袋子：它站在 HIGH，畫面上蓋在其他東西上面
    local lx, ly = LocalPoint(bag, x, y)
    if lx then
        local n = ShownCount(false, drag.btn)
        local cols = math.max(1, db.btnColumns)
        local r = Clamp(CellAt(ly, step, gap), 0, math.ceil((n + 1) / cols) - 1)
        local c = Clamp(CellAt(lx, step, gap), 0, cols - 1)
        return false, math.min(r * cols + c, n)
    end
    -- 再問常駐排那一條。zone 的左上角就是常駐排的左上角（PlaceZone 的契約）
    lx, ly = LocalPoint(zone, x, y)
    if lx then
        local n = ShownCount(true, drag.btn)
        return true, Clamp(CellAt(PinHorizontal() and lx or ly, step, gap), 0, n)
    end
end

-- 換目標：照「這一刻放開的話」重排（Layout 看 drag.toPinned／drag.k，見 Arranged）。
-- 目標沒變就什麼都不做 —— 重排只發生在游標換格子的那一幀。
local function Retarget(toPinned, k)
    if toPinned == drag.toPinned and k == drag.k then return end
    drag.toPinned, drag.k = toPinned, k
    if InCombatLockdown() then
        RefreshZone()           -- 排不了版：畫面停在原樣，收尾時排隊等出戰鬥
        return
    end
    ns.Safe(Buttons.Layout)     -- 會順手 RefreshZone（放置區的亮度跟著目標換）
end

local function Follow()
    local x, y = GetCursorPosition()
    local ui = UIParent:GetEffectiveScale()
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / ui, y / ui)
    -- 袋子被收掉（ESC）、進了戰鬥：沒有目標。遮罩照樣接著，等那一下放開
    if InCombatLockdown() or not bag:IsShown() then
        Retarget(nil, nil)
    else
        Retarget(Aim(x, y))
    end
end

local function Begin(btn)
    drag.press = nil
    drag.btn = btn
    drag.fromPinned = IsPinned(btn) and true or false
    -- 原位：在自己那一邊、不算它自己的第幾顆。「放回原位」就是目標等於這兩個值
    local k = 0
    for _, b in ipairs(collected) do
        if b == btn then break end
        if b:IsShown() and (IsPinned(b) and true or false) == drag.fromPinned then k = k + 1 end
    end
    drag.fromK = k
    drag.toPinned, drag.k, drag.up = nil, nil, nil
    -- 拖的那顆在它（預覽中）的格子裡變淡：看得出「它會落在這裡」
    -- 12.x：帶秘密面向的框 GetAlpha 會回秘密值，那種就還原成 1（失敗方向安全：只是不夠淡）
    local a = btn:GetAlpha()
    if issecretvalue and issecretvalue(a) then a = 1 end
    drag.alpha = a
    btn:SetAlpha(0.3)
    Lift(btn)                   -- 這一次按住的放開會回到它：從現在起它點不下去（原則②）
    if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
    shield:Show()

    local ui = UIParent:GetEffectiveScale()
    local w = (btn:GetWidth() or 24) * btn:GetEffectiveScale() / ui
    ghost:SetSize(w, w)
    S.RefreshTooltipSkin(ghost)
    local px = S.Pixel(ghost, 1)
    ghost.icon:ClearAllPoints()
    ghost.icon:SetPoint("TOPLEFT", ghost, "TOPLEFT", px, -px)
    ghost.icon:SetPoint("BOTTOMRIGHT", ghost, "BOTTOMRIGHT", -px, px)
    ghost.icon:SetShown(Buttons.CopyIcon(ghost.icon, btn))
    ghost:Show()
    Follow()
end

-- 收尾：放開已經派送完才叫，見 Tick
local function Finish()
    local btn, toPinned, k = drag.btn, drag.toPinned, drag.k
    local home = toPinned == drag.fromPinned and k == drag.fromK
    drag.btn, drag.toPinned, drag.k, drag.up = nil, nil, nil, nil
    shield:Hide()
    ghost:Hide()
    btn:SetAlpha(drag.alpha or 1)
    Land(btn)                   -- 那一下放開已經派送完（被停用的它吃掉了），放回去
    if not bag:IsShown() then watch:Hide() end
    local name = btn:GetName()
    if InCombatLockdown() then
        -- 預覽可能停在半路：出戰鬥照存檔排回來
        RefreshZone()
        Buttons.Queue()
    elseif toPinned == nil or home or not name then
        -- 沒有目標、放回原位：存檔不動（不要因為拖了一下就把整張順序表寫死）
        ns.Safe(Buttons.Layout)
    else
        -- 拖成功過一次就知道怎麼用了，袋子底下那行說明收掉（MoveTo 的重排會量到）
        ns.DB.Get().dragLearned = true
        Buttons.MoveTo(name, toPinned, k)    -- 跟預覽同一支 Arranged：畫面不會再動
    end
end

local function Tick()
    local down = IsMouseButtonDown("LeftButton")
    if drag.btn then
        if down then
            drag.up = nil
            Follow()
        elseif drag.up then
            Finish()
        else
            drag.up = true      -- 放開事件這一幀可能還沒派送：拖的那顆再停用一幀，等它送完
        end
    elseif down then
        if not wasDown then
            -- 剛按下：記住按在哪一顆（戰鬥中不收 —— 排不了版）
            drag.press = (bag:IsShown() and not InCombatLockdown()) and ButtonUnderCursor() or nil
            if drag.press then drag.sx, drag.sy = GetCursorPosition() end
        elseif drag.press then
            local x, y = GetCursorPosition()
            if math.abs(x - drag.sx) + math.abs(y - drag.sy) > DRAG_START then
                Begin(drag.press)
            end
        end
    else
        drag.press = nil
    end
    wasDown = down
end
watch:SetScript("OnUpdate", function() ns.Safe(Tick) end)

------------------------------------------------------------
-- 開關鈕的圖示：3×3 的小方塊
--
-- 零資產、跟著職業色走，而且它長得就像「一袋按鈕」—— 比任何一張暴雪內建圖示
-- 都更說得清楚這顆鈕是幹嘛的。用 9 張 texture 而不是一張 PNG 的理由是
-- **它要能染色**（SetVertexColor 吃職業色），而且尺寸改了不會糊。
------------------------------------------------------------
function Buttons.BuildIcon(btn, size)
    if not btn.dots then
        btn.dots = {}
        for i = 1, 9 do
            btn.dots[i] = btn:CreateTexture(nil, "ARTWORK")
        end
    end
    local d = math.max(1, P.Scale(math.floor(size / 6)))
    local gap = math.max(1, P.Pixel(1))
    local span = d * 3 + gap * 2
    local x0 = (size - span) / 2
    for i = 1, 9 do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local t = btn.dots[i]
        t:SetSize(d, d)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", btn, "TOPLEFT", x0 + col * (d + gap), -(x0 + row * (d + gap)))
        t:SetColorTexture(1, 1, 1, 1)
    end
end

function Buttons.TintIcon(btn, alpha)
    if not btn.dots then return end
    -- 關掉職業色就用白 —— **跟「公會」「好友」那兩個標籤同一個色**（S.TEXT）。
    -- 這裡不另外開一個自訂色：整條社交列只有兩種身分（標籤色與強調色），
    -- 多一個顏色來源就是多一個會跟其他兩格對不起來的地方。
    local r, g, b
    if ns.DB.Get().btnAccentIcon == false then
        r, g, b = S.TEXT[1], S.TEXT[2], S.TEXT[3]
    else
        r, g, b = S.Accent()
    end
    for _, t in ipairs(btn.dots) do t:SetVertexColor(r, g, b, alpha) end
end

------------------------------------------------------------
-- 右鍵選單
--
-- 只列入口，不列每顆按鈕的釘選開關 —— 那份清單住在設定頁的「插件按鈕」分頁，
-- 因為它會長到二三十列，而選單超過一螢幕就沒人點得動。
-- 入口的字講「要做什麼」（整理插件按鈕），不講「會跑到哪」—— 以前那句
-- 「釘選按鈕到社交列下方」要玩家先知道社交列是什麼（2026-12-14 使用者回報沒人聽過）。
------------------------------------------------------------
local function ShowMenu(anchor)
    local items = {}
    if _G.MiliUI and _G.MiliUI.OpenOptions then
        items[#items + 1] = {
            text = ns.L["MiliUI settings"],
            onClick = function() _G.MiliUI.OpenOptions() end,
        }
        items[#items + 1] = { isSeparator = true }
    end
    items[#items + 1] = {
        text = ns.L["Organize addon buttons"],
        onClick = function() ns.Options.Open("buttons") end,
    }
    items[#items + 1] = {
        text = ns.L["Minimap settings"],
        onClick = function() ns.Options.Open("map") end,
    }
    W.Menu.Show(items, anchor)
end

------------------------------------------------------------
-- 建框
------------------------------------------------------------
local function Build()
    if bag then return end

    bag = CreateFrame("Frame", "MiliUIMinimapButtonBag", UIParent, "BackdropTemplate")
    bag:SetFrameStrata("HIGH")
    bag:SetClampedToScreen(true)
    -- 吃滑鼠：袋子是點開之後游標停在上面操作的面板，點到圖示之間的縫
    -- 不該穿到世界去（會變成點地面／取消選取）。
    bag:EnableMouse(true)
    bag:Hide()
    -- ⚠ 收納袋用**提示皮**（不透明 0.133），不是 HUD 面板皮（半透明 0.8）。
    --   它是「彈出來給人看內容」的表面，判準跟滑過去的名單同一條
    --   （見 .claude/notes/project-miliui-hud-skin.md）。
    --   半透明的後果實測過：小地圖的地形從面板底下透上來，斜斜一道亮痕橫過整排
    --   圖示，看起來就像每顆圖示都被蓋了一層紗。
    S.ApplyTooltipSkin(bag)
    W.CloseOnEscape(bag)
    -- 拖曳的偵測只在袋子開著時跑（見「拖曳」段）
    bag:SetScript("OnShow", function()
        -- 從「按著的狀態」開始算的話，開袋子那一下會被當成一次按下
        wasDown = IsMouseButtonDown("LeftButton")
        drag.press = nil
        watch:Show()
        RefreshZone()
    end)
    bag:SetScript("OnHide", function()
        drag.press = nil
        -- 拖到一半袋子被收掉（ESC）：沒有目標了，但手還按著 ——
        -- 遮罩與輪詢要留到那一下放開（拖曳段原則②），收尾時才停
        if drag.btn then Retarget(nil, nil) else watch:Hide() end
        RefreshZone()
        W.Menu.Hide()
    end)
    ns.buttonBag = bag

    -- 底下那行教學（還沒拖過東西的玩家才看得到，SizeBag 決定顯不顯示）
    bag.hint = bag:CreateFontString(nil, "OVERLAY")
    S.SetFont(bag.hint, 11)
    bag.hint:SetPoint("BOTTOMLEFT", bag, "BOTTOMLEFT", PAD, PAD)
    bag.hint:SetJustifyH("LEFT")
    bag.hint:SetTextColor(unpack(S.TEXT_DIM))
    bag.hint:SetText(ns.L["Drag an icon to reorder it, or onto the strip by the map to keep it shown"])
    -- 全部釘出去之後的空袋子：它還是「拖回來就收進去」的地方
    bag.empty = bag:CreateFontString(nil, "OVERLAY")
    S.SetFont(bag.empty, 11)
    bag.empty:SetPoint("TOPLEFT", bag, "TOPLEFT", PAD, -PAD)
    bag.empty:SetJustifyH("CENTER")
    bag.empty:SetJustifyV("MIDDLE")
    bag.empty:SetTextColor(unpack(S.TEXT_DIM))
    bag.empty:SetText(ns.L["Drag here to put it back"])
    bag.empty:Hide()

    -- 常駐排是**透明的**：它貼在地圖邊上，再畫一層底跟框只會多出一個方塊，
    -- 而那些按鈕本來就各自有圖示，看得出來是一排東西。
    pin = CreateFrame("Frame", "MiliUIMinimapPinnedButtons", ns.overlay)
    -- ⚠ 明確設 strata。它掛在 overlay 底下（跟著小地圖走，LOW），但收進來的按鈕
    --   原本多半是 MEDIUM —— 底下那行會把它們統一拉成跟容器一樣，
    --   所以容器自己要先站在一個「在地圖之上」的層，不然釘出來的按鈕會被
    --   地圖上的其他東西壓住。
    pin:SetFrameStrata("MEDIUM")
    pin:Hide()
    ns.pinnedRow = pin

    -- 放置區（見 PlaceZone）。跟常駐排同一層：釘出來的按鈕在 +2，畫在它的底色上面。
    -- 不吃滑鼠 —— 判斷游標在不在上面靠 IsMouseOver（只看幾何），它只是一塊顏色。
    zone = CreateFrame("Frame", "MiliUIMinimapPinZone", ns.overlay, "BackdropTemplate")
    zone:SetFrameStrata("MEDIUM")
    zone:SetFrameLevel(pin:GetFrameLevel())
    zone:EnableMouse(false)
    zone:Hide()
    zone.text = zone:CreateFontString(nil, "OVERLAY")
    S.SetFont(zone.text, 11)
    zone.text:SetPoint("CENTER")
    zone.text:SetTextColor(unpack(S.TEXT_DIM))
    zone.text:SetText(ns.L["Drag here to keep it shown"])

    -- 拖曳中的遮罩（拖曳段原則②）：蓋滿畫面、吃滑鼠、什麼都不畫 —— 拖的路上別的東西不理滑鼠。
    -- （接不住那一下放開：放開綁在按下的那顆上，擋點擊的是 Lift）
    -- ⚠ 只錨 UIParent、底下不掛任何別人的框：錨在受保護的框上會被連坐成保護框，
    --   戰鬥中就收不掉了 —— 一張收不掉的全螢幕吃滑鼠框等於整個介面點不動。
    shield = CreateFrame("Frame", nil, UIParent)
    shield:SetFrameStrata("TOOLTIP")
    shield:SetAllPoints(UIParent)
    shield:EnableMouse(true)
    shield:Hide()

    -- 拖曳的替身：掛 UIParent、TOOLTIP 層，蓋在一切上面（遮罩也是）；不吃滑鼠
    ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetFrameLevel(shield:GetFrameLevel() + 10)
    ghost:EnableMouse(false)
    ghost:SetAlpha(0.9)
    ghost:Hide()
    S.ApplyTooltipSkin(ghost)
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
end

------------------------------------------------------------
-- 開關鈕住在**社交列**（Panel/Bar.lua 的一格），不是這裡。
--
-- 理由是版面：這顆鈕本來擺在地圖上方外側，於是地圖上下各長出一條東西
-- —— 上面一顆孤零零的鈕、下面一條社交列。收進社交列之後地圖只有下方一條，
-- 而那條本來就是「地圖旁邊的一排小東西」該待的地方。
--
-- 這裡只負責把「怎麼畫那顆鈕」與「按下去要做什麼」開放出去：
--   Buttons.BuildIcon / Buttons.TintIcon / Buttons.Open / Buttons.Close / Buttons.ShowMenu
------------------------------------------------------------
Buttons.ShowMenu = ShowMenu

-- ⚠ 三格都沒選「插件按鈕」的話袋子就沒有入口了。逃生口是 `/mmap bag`
--   （設定頁那一行說明就是在講這件事）。刻意不做「沒入口就自動長一顆鈕回來」
--   —— 那會讓同一顆鈕有兩個可能的位置，玩家更找不到。

------------------------------------------------------------
-- 套用設定
------------------------------------------------------------
function Buttons.Apply()
    ns.Count("Buttons.Apply")
    local db = ns.DB.Get()
    if not ns.overlay then return end       -- Skin 還沒建好，SkinApplied 會再叫一次

    if not db.buttonBag then
        -- ⚠ 關掉收納功能只是把**袋子**收起來，已經搬進來的按鈕不會回到地圖上
        --   （frame 搬過去就沒有還原路徑，見檔頭）。要完全交還請 /reload。
        if bag then bag:Hide() end
        if pin then pin:Hide() end
        if zone then zone:Hide() end
        return
    end

    Build()
    S.RefreshTooltipSkin(bag)
    -- 字型設定可能剛換過
    S.SetFont(bag.hint, 11)
    S.SetFont(bag.empty, 11)
    S.SetFont(zone.text, 11)
    -- 順序表可能被整個換掉（「還原所有設定」會清空 btnOrder）—— 不重排的話袋子跟設定頁
    -- 還是舊的順序，下一次拖曳又把舊順序寫回存檔。Scan 只在掃到新按鈕時才排。
    SortCollected()
    Buttons.Scan()
end

------------------------------------------------------------
-- 事件
--
-- 插件是陸續載入的，而且不少是 LoadOnDemand（開背包、開拍賣才註冊圖示），
-- 所以掃描不能只做一次。ADDON_LOADED 收斂成一次延後掃描：
-- 登入時那一波有上百個事件，每一個都掃一遍 Minimap 的子框是純浪費。
------------------------------------------------------------
ns.RegisterCallback("SkinApplied", "Buttons", function() ns.Safe(Buttons.Apply) end)
ns.RegisterCallback("ConfigChanged", "Buttons", function() ns.Safe(Buttons.Apply) end)
ns.RegisterCallback("AccentChanged", "Buttons", function()
    if bag then S.RefreshTooltipSkin(bag) end
    RefreshZone()
end)

ns.RegisterCallback("Init", "Buttons", function()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("ADDON_LOADED")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    local pending
    ev:SetScript("OnEvent", function()
        if pending then return end
        pending = true
        C_Timer.After(2, function()
            pending = false
            ns.Safe(Buttons.Scan)
        end)
    end)
end)
