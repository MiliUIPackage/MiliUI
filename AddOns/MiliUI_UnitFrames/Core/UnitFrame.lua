------------------------------------------------------------
-- 單位框工廠與刷新主流程
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

------------------------------------------------------------
-- 元件基座（建立容器 / 套用外觀）
------------------------------------------------------------
-- 建立元件容器：掛在 uf 底下、TOPLEFT 相對定位
function ns.CreateElementBase(uf, name, frameType, template)
    local f = CreateFrame(frameType or "Frame", nil, uf, template or "BackdropTemplate")
    f.ename = name
    uf.elements[name] = f
    return f
end

-- 套用基本版面：尺寸/位置/層級全部來自設定，絕不回讀
-- 尺寸與位移都對齊實體像素：設定值是「版面單位」，在 Retina／UI 縮放不是 1 的機器上
-- 會落在半個實體像素上，元件邊緣就會糊掉、1px 細線變成忽粗忽細。四捨五入到最近的
-- 實體像素邊界（位移量最多動半個實體像素，肉眼看不出來，但邊緣會變乾淨）。
local Scale = function(v) return ns.P.Scale(v or 0) end

-- overlay = true：覆蓋層元件（觀察按鈕），層級要墊到邊框之上，見下面 ns.OverlayLevel
function ns.ApplyElementBase(uf, f, edb, overlay)
    f:SetSize(Scale(edb.w or 10), Scale(edb.h or 10))
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", uf, "TOPLEFT", Scale(edb.x or 0), Scale(edb.y or 0))
    local level = edb.level or 3
    f:SetFrameLevel(overlay and ns.OverlayLevel(level) or level)
    if f.pingReceiver then f.pingReceiver:SetFrameLevel(f:GetFrameLevel() + 1) end   -- 跟著元件層級走
    f:SetAlpha(edb.alpha or 1)
end

-- 游標是否在 FontString 實際畫出來的字形範圍內（不是文字框的矩形——預設版面的名字框是
-- 200×50 整片蓋住框體）。字形範圍用 GetStringWidth/GetStringHeight 依 justify 推回去，
-- 上下左右各放 4 個版面單位當容錯。只給玩家框用，玩家框的錨定鏈沒有秘密值。
local function CursorOverGlyphs(fs)
    local l, b, w, h = fs:GetRect()
    if not l then return false end
    local sw, sh = fs:GetStringWidth(), fs:GetStringHeight()
    if not sw or sw <= 0 then return false end
    local jh, jv = fs:GetJustifyH(), fs:GetJustifyV()
    local gl = (jh == "RIGHT" and (l + w - sw)) or (jh == "CENTER" and (l + (w - sw) / 2)) or l
    local gb = (jv == "TOP" and (b + h - sh)) or (jv == "MIDDLE" and (b + (h - sh) / 2)) or b
    local x, y = GetCursorPosition()
    local s = fs:GetEffectiveScale()
    x, y = x / s, y / s
    local pad = 4
    return x >= gl - pad and x <= gl + sw + pad and y >= gb - pad and y <= gb + sh + pad
end

-- Ping 接收器：一顆從 PingableUnitFrameTemplate 建出來的子框，蓋滿 host。
--
-- 為什麼是子框、為什麼不能 Mixin：暴雪 PingManager 用 securecallfunction 叫接收器的
-- GetIsPingable / GetAllowRadialWheel / GetTargetInfo 再 securecopy 結果。那次執行只要讀到
-- 插件寫的欄位（Mixin() 塞進去的方法、mixin 內部讀的 self.unit），就變成污染執行，UnitGUID
-- 回的秘密 GUID 成了污染的秘密值，securecopy 當場硬錯、ping 監聽器卡死 —— 症狀是副本裡
-- ping 敵對目標框直接報錯（友方與野外怪的 GUID 是明文，平常測不到）。EUI 實測三輪才定下來的
-- 規矩：mixin 與 ping-receiver 屬性都要由 XML 模板在建框時裝上，框上不能有 unit 欄位（mixin
-- 讀 self.unit or self:GetAttribute("unit")，欄位缺席就退到屬性，屬性是 C 端儲存不帶 taint），
-- 三個方法不能覆寫。uf.unit 全插件都在用不能拿掉，所以接收器另開一顆乾淨的子框。
--
-- 為什麼每個元件各一顆：魔力條、職業資源條會露出 uf 矩形之外（見 notes「視覺框體不等於框架」），
-- 游標在露出的那截時 frame stack 裡沒有 uf，只有元件。
--
-- 滑鼠：只開移動、不開點擊 —— 點擊照舊穿到底下的 uf；移動事件用 SetPropagateMouseMotion 往下傳，
-- 疊在 uf 上的那部分 uf 照樣收到 OnEnter/OnLeave，高亮與提示不變。
--
-- role：
--   "unit"            模板原樣，一個方法都不碰（所有非玩家框）
--   "player-resource" 玩家框的血條／魔力條／頭像／資源列／框底：資源 ping（播報血量，治療者
--                     連法力），不開輪盤。不照暴雪拿頭像當一般 ping 區：我們的頭像是 3D、
--                     常常整片蓋住框體，那樣資源 ping 會很難點到。
--   "player-name"     玩家框的名字文字框：游標在**字形範圍**內＝一般 ping、可開輪盤，GUID 固定
--                     玩家本人；字形範圍外（文字框其餘那片，預設 200×50）＝資源 ping。這顆在
--                     最上層，所以框內大部分 ping 其實都是它在答。
-- ⚠ 後兩種會覆寫方法（污染執行），只因為玩家 GUID 永遠明文才安全。其他框絕對不能照抄。
function ns.ArmPingReceiver(uf, host, role)
    if host.pingReceiver then return host.pingReceiver end
    if uf.isPreview then return end
    local ok, r = pcall(CreateFrame, "Frame", nil, host, "PingableUnitFrameTemplate")
    if not ok or not r then return end
    r:SetAllPoints(host)
    r:SetFrameLevel(host:GetFrameLevel() + (host == uf and 0 or 1))
    r:SetMouseClickEnabled(false)
    r:SetMouseMotionEnabled(true)
    r:SetPropagateMouseMotion(true)
    r:SetAttribute("unit", uf.unit)
    if role == "player-resource" then
        function r:GetAllowRadialWheel() return false end
        function r:GetTargetInfo() return { guid = UnitGUID("player"), isPlayerResource = true } end
    elseif role == "player-name" then
        local fs = host.fontstring
        local function overName()
            local ok, over = pcall(CursorOverGlyphs, fs)   -- 算錯不能把暴雪的 securecall 炸掉
            return ok and over or false
        end
        function r:GetAllowRadialWheel() return overName() end
        function r:GetTargetInfo()
            return { guid = UnitGUID("player"), isPlayerResource = not overName() }
        end
    end
    host.pingReceiver = r
    uf.pingReceivers = uf.pingReceivers or {}
    uf.pingReceivers[#uf.pingReceivers + 1] = r
    return r
end

------------------------------------------------------------
-- 刷新
------------------------------------------------------------
-- 12.1 教訓：dispatch 迴圈一律逐一隔離——一個元件拋錯不能拖垮同迴圈的其他元件
-- （錯誤照常進 BugSack，鏈路繼續跑）
--
-- 效能上量過了，不要再拿出來討論：xpcall 相對裸呼叫每次多約 0.035 µs（+26%），
-- 而單單「重畫一次目標框的八條文字」就要 8.8 µs。這裡的成本是雜訊，
-- 換到的錯誤隔離值錢得多。
local function SafeUpdate(def, uf, edb, bucket)
    xpcall(def.update, ns.ReportError, uf, edb, bucket)
end

------------------------------------------------------------
-- 同幀去重
--
-- UNIT_HEALTH / UNIT_MAXHEALTH / UNIT_ABSORB_AMOUNT_CHANGED /
-- UNIT_HEAL_ABSORB_AMOUNT_CHANGED 全部對到 health 桶，同一幀四個都來就會跑四次
-- 完整的 health 更新（cache 消毒 ＋ 血條計算器 ＋ 目標框八條文字 tag）。
-- 一幀一個世代編號，同一 (框, 桶) 在同一幀只跑一次。
--
-- ⚠⚠ **「遊戲狀態一幀之內不會變」是錯的假設，帶「值」的事件一定要 force。**
-- 這段原本的理由寫著「我們每次都是重讀當下的值，所以併掉中間那幾次不會漏資訊」——
-- 那在單封包幀成立，在**多封包幀不成立**：高負載時（團滅、一堆人同幀掉血）客戶端會在
-- 同一個渲染幀裡連續處理多個伺服器封包、每處理一批就派送一次事件，而 GetTime() 整幀
-- 凍結不動。同幀第二波派送命中戳記被跳過 ⇒ 那一波帶進來的新血量根本沒有被讀到。
--
-- 平常無所謂（下一個 UNIT_HEALTH 會補救），**死亡是終點狀態**：之後血量不再變動，
-- 永遠等不到下一個事件 ⇒ 被秒殺的人血條就停在死前那格，一直到放靈魂／復活／reload。
-- 死亡文字走的是即時的 UnitIsDeadOrGhost，所以會是對的 ——「**字對條錯**」就是指紋。
--
-- 所以 Core/Events.lua 的 FORCE_EVENT 對 UNIT_HEALTH / UNIT_MAXHEALTH 傳 force=true：
-- 戳記照寫、只是不吃它跳過。常態幀的刷新次數完全不變（血量路徑刷完戳記已寫入，同幀
-- 其餘的 absorb 事件照樣命中跳過），多刷的只有「同幀多波派送、而且資料真的變了」那一刻。
-- Cell 在 ae8ae5852 修的是同一條，見 .claude/notes/wow-gettime-stamp-multipacket.md。
------------------------------------------------------------
local paintGen, lastGenTime = 0, 0

local function Gen()
    local now = GetTime()
    if now ~= lastGenTime then
        paintGen = paintGen + 1
        lastGenTime = now
    end
    return paintGen
end

-- 給 /muf debug 的時間線用：同一個 gen 就是同一幀
function ns.PaintGen() return paintGen end

-- unitchanged 的重畫日誌：記「畫的當下看到的是誰」。事後畫面上的字跟現在的目標
-- 對不起來時，拿這筆跟現在的 GUID 比，就分得出「畫的時候就是舊單位」與
-- 「換人之後根本沒畫」。只在 unitchanged 才跑，成本可忽略。
local function JournalUnitChanged(uf, src, gen)
    local unit = uf.unit
    local guid, name
    if uf.isPreview then
        guid, name = "preview", "preview"
    else
        guid = ns.LogStr(UnitGUID(unit))
        name = ns.LogStr(UnitName(unit))
    end
    local j = uf.lastUC
    if not j then j = {}; uf.lastUC = j end
    j.t, j.gen, j.src, j.guid, j.name = GetTime(), gen, src, guid, name
    j.n = (j.n or 0) + 1
    ns.LogRefresh("UC %s src=%s gen=%d name=%s guid=%s", uf.baseUnit or unit, src, gen, name, guid)
end

-- force = 跳過去重（設定套用要保證畫下去，不能被同幀稍早的刷新吃掉）
-- src   = 這次重畫是誰觸發的（只給 unitchanged 的時間線用，見 ns.LogRefresh）
function ns.Refresh(uf, bucket, force, src)
    do
        local stamps = uf.paintStamps
        if not stamps then stamps = {}; uf.paintStamps = stamps end
        local gen = Gen()
        -- ⚠ 只有「跳過」那一步吃 force，戳記維護**兩條路都要跑**。
        -- 以前整段包在 `if not force` 裡，於是強制重畫既不清戳記也不留戳記：
        -- 同幀稍早畫過的 health／info 戳記還在 ⇒ 換人之後那幾個桶當幀都被擋掉，
        -- 血條與文字停在**上一個單位**的值。
        if not force and stamps[bucket] == gen then
            if bucket == "unitchanged" then
                uf.ucSkipStamp = (uf.ucSkipStamp or 0) + 1
                ns.LogRefresh("UC-skip(同幀去重) %s src=%s gen=%d", uf.baseUnit or uf.unit, src or "?", gen)
            end
            return
        end
        -- 換人是全量重畫，不能被同幀稍早的數值重畫蓋掉 → 先清掉所有戳記
        if bucket == "unitchanged" then
            wipe(stamps)
            JournalUnitChanged(uf, src or "?", gen)
        end
        stamps[bucket] = gen
    end

    if not uf.isPreview then          -- 預覽孿生的 cache 由 Preview 模組維護（全假資料）
        -- ⚠ 這裡以前是裸呼叫，是整條 Refresh 上唯一沒有隔離的一步。Cache.Update 會碰
        -- 受限單位的 Unit API（那些在某些情境會直接拋錯），一拋就等於這個框當次的
        -- **所有**元件都不更新 —— 比「某個欄位讀不到」嚴重得多。
        xpcall(ns.Cache.Update, ns.ReportError, uf, bucket)
        -- 驅散類型高亮不是元件（開關在 frame 區塊，跟滑鼠高亮一樣），不走下面的派發：
        -- 它只需要知道「現在是敵是友」，那是 cache 的 attackable，換人與陣營變動才會變
        if (bucket == "unitchanged" or bucket == "reaction") and uf.dispelHL then
            xpcall(ns.DispelHighlight.Update, ns.ReportError, uf)
        end
        -- 選中目標的邊框：框換了單位（首領換人、boss2 頂上來）就要重問一次
        if bucket == "unitchanged" and uf.targetHLOn then
            xpcall(ns.UpdateTargetHighlight, ns.ReportError, uf)
        end
    end
    if bucket == "unitchanged" then
        -- 只有這個桶跑所有元件：框現在看的是另一個單位，每個元件都要重接
        for _, def in ipairs(ns.ElementOrder) do
            local edb = uf.db.elements and uf.db.elements[def.name]
            if edb and edb.enabled ~= false and uf.elements[def.name] and def.update then
                SafeUpdate(def, uf, edb, "unitchanged")
            end
        end
        return
    end
    local members = ns.BucketMembers[bucket]
    if not members then return end
    for _, def in ipairs(members) do
        local edb = uf.db.elements and uf.db.elements[def.name]
        if edb and edb.enabled ~= false and uf.elements[def.name] then
            SafeUpdate(def, uf, edb, bucket)
        end
    end
end

------------------------------------------------------------
-- 換單位 token（進出載具）
--
-- 暴雪的 secure 端在 toggleForVehicle 開著時會自己把「點擊要打誰」換掉，
-- 那是讀取時計算（SecureButton_GetModifiedUnit），不需要寫任何受保護屬性，
-- 所以戰鬥中也成立。這裡處理的是**顯示面**：把 uf.unit 換掉再全量重畫。
--
-- 暴雪的規則是 player ↔ pet 對調：進載具後玩家框的 modified unit 會變成 "pet"
-- （載具坐在寵物欄），寵物框的變成 "player"。所以玩家框那邊要再翻譯成 "vehicle"。
------------------------------------------------------------
local function ResolveUnit(uf)
    if not (SecureButton_GetUnit and SecureButton_GetModifiedUnit) then return uf.baseUnit end
    local real = SecureButton_GetUnit(uf)
    local mod  = SecureButton_GetModifiedUnit(uf)
    if real == "playerpet" then real = "pet" end
    if mod == "playerpet" then mod = "pet" end
    if mod == "playertarget" then mod = "target" end
    -- real 不是 pet 卻被解成 pet ⇒ 這個框現在站的是載具
    if mod == "pet" and real ~= "pet" then mod = "vehicle" end
    return mod or real or uf.baseUnit
end

function ns.EvalActiveUnit(uf)
    if not uf then return end
    local resolved = ResolveUnit(uf)
    if not resolved or resolved == uf.unit then return end
    -- ⚠ 不要認一個還不存在的單位。進載具時 "vehicle" 在轉場**開始**就解得出來，
    -- 但那時還查不到資料，認下去會畫出一片空白，而之後每個載具事件都會因為
    -- resolved == uf.unit 而 no-op，整趟車就一直空著。留著舊 token 讓它在下一個
    -- 轉場邊緣再試一次，那次才有真資料。base unit 例外——它必須永遠認得下去。
    if resolved ~= uf.baseUnit and not UnitExists(resolved) then return end

    uf.unit = resolved
    uf.cache.unit = resolved
    -- 接收器只認 unit 屬性（不能有欄位，見 ArmPingReceiver），載具切換要跟著改。
    -- 子框不是 secure 框，戰鬥中 SetAttribute 不受保護。
    if uf.pingReceivers then
        for i = 1, #uf.pingReceivers do uf.pingReceivers[i]:SetAttribute("unit", resolved) end
    end
    -- 有自己存一份 unit 的元件要跟著換（castbar、光環容器）
    for _, def in ipairs(ns.ElementOrder) do
        if def.setunit and uf.elements[def.name] then
            xpcall(def.setunit, ns.ReportError, uf, resolved)
        end
    end
    if uf.dispelHL then
        xpcall(ns.DispelHighlight.SetUnit, ns.ReportError, uf, resolved)
    end
    -- ⚠ force：換單位一定要畫下去。同一幀稍早只要有人跑過 unitchanged（OnShow 的
    -- RegisterUnitWatch 重畫、顯示閘、輪詢的換人偵測都會），去重就會把這次整個吃掉
    -- ⇒ uf.unit 已經是 "vehicle"，cache 卻還是上一個單位的（載具期間玩家框顯示
    -- 自己的名字／職業色，而頭像已經換成載具 —— 那個「有時候好有時候壞」就是這裡）。
    -- 換單位是新資訊，同幀稍早的任何一次重畫都不可能已經涵蓋它。
    ns.Refresh(uf, "unitchanged", true, "vehicle")
end

function ns.RefreshAll(bucket, src)
    for _, uf in pairs(ns.frames) do
        if uf:IsVisible() then
            ns.Refresh(uf, bucket or "unitchanged", nil, src or "all")
        end
    end
end

------------------------------------------------------------
-- OnShow 的全量刷新要延到下一幀（taint 隔離）
--
-- ⚠⚠ RegisterUnitWatch 的顯示是暴雪**從 secure 端**做的：
--
--   -- Blizzard_RestrictedAddOnEnvironment/SecureStateDriver.lua:83
--   local function SecureStateDriverManager_UpdateUnitWatch(frame, doState)
--       ...
--       if exists then
--           frame:Show()                            ← 我們的 OnShow 在這裡同步跑
--           frame:SetAttribute("statehidden", nil)  ← 下一行當場被封鎖
--
-- 在 OnShow 裡直接呼叫 ns.Refresh，等於把 MiliUI_UnitFrames 的 taint 灌進暴雪
-- 那條執行流程。而外層是 `for frame in pairs(unitExistsWatchers)` 的迴圈 ——
-- 染一次之後**後面每一個 watcher**（包含別的插件的單位框）的 statehidden
-- 都跟著被封鎖，真正的污染點根本不在被點名的那支插件的堆疊裡。
--
-- 2026-08-30 taint.log 實測（3 分半的樣本）：這條走了 60 次，
-- 期間 SetAttribute 被封鎖 40 次。這也是「MiliUI_UnitFrames 完全不碰快捷列
-- 卻被 ADDON_ACTION_BLOCKED 點名」的來源，見 .claude/notes/wow-actionbar-taint-blame.md。
--
-- 丟到下一幀就完全脫離那條堆疊。單位「剛出現」延一幀沒有視覺差別。
-- 用共用旗標而不是每次 Show 都排一個 closure：切目標很頻繁。
------------------------------------------------------------
local showDirty, showWork, showFlushQueued = {}, {}, false

local function FlushShowRefresh()
    showFlushQueued = false
    -- 先把待辦收成陣列再跑：Refresh 途中若有東西被 Show，改的是 showDirty 而不是
    -- 正在走訪的容器
    local n = 0
    for uf in pairs(showDirty) do
        showDirty[uf] = nil
        n = n + 1
        showWork[n] = uf
    end
    for i = 1, n do
        local uf = showWork[i]
        showWork[i] = nil
        -- 這一幀之內可能又被藏回去（快速切目標、或顯示閘關起來）：藏了就不用畫，
        -- 閘框重新顯示時它自己的 OnShow 會補一次全量重畫
        if uf:IsVisible() then
            ns.Refresh(uf, "unitchanged", nil, "show")
        else
            uf.ucSkipHidden = (uf.ucSkipHidden or 0) + 1
            ns.LogRefresh("UC-skip(show 時已不可見) %s", uf.baseUnit or uf.unit)
        end
    end
end

local function QueueShowRefresh(uf)
    -- 時間線：OnShow 是暴雪從安全端叫的，跟 PLAYER_TARGET_CHANGED 的 flush 可能差一幀。
    -- 換目標後名字停在舊單位時，看這一行跟 evt 那幾行的先後就知道是哪條路漏了。
    ns.LogRefresh("show-queued %s", uf.baseUnit or uf.unit)
    showDirty[uf] = true
    if not showFlushQueued then
        showFlushQueued = true
        C_Timer.After(0, FlushShowRefresh)
    end
end

------------------------------------------------------------
-- 位置：CENTER 對 CENTER 偏移；一份設定多個框（boss1-5、party1-4…）依 growth/spacing
-- （橫排是 hSpacing）疊排，第幾格看 uf.stackIndex
------------------------------------------------------------
-- 在指定的 effective scale 上對齊實體像素。
-- ⚠ 不能用 ns.P.Scale：它一律拿 UIParent 的縮放去湊整數像素，框架自己 SetScale 之後
-- 框內一單位長度已經不是 UIParent 的一單位了 —— 用錯縮放去湊，湊出來的邊緣照樣糊。
local function SnapAt(v, effScale)
    if not v or v == 0 then return 0 end
    return PixelUtil.GetNearestPixelSize(v, effScale)
end

------------------------------------------------------------
-- 最終縮放倍率 = 全域縮放 × 這個框自己的縮放（兩個都是百分比）
--
-- ⚠ 兩層**相乘**，不是「全域一拉就把每個單位的值改寫成一樣」。改寫的話：
--   * 使用者為某幾個框刻意調過的差異（例如首領框小一點）會在第一次拉全域時全部消失，
--     而且拉回 100 也救不回來 —— 那是破壞性的，不是可逆的設定。
--   * 兩個控制項會搶同一個欄位，「誰後寫誰贏」是最難跟使用者解釋的行為。
-- 相乘之後兩者語意分層：全域是「整套 UI 放大多少」，個別是「這個框相對其他框的修正」，
-- 各調各的、永遠不衝突。
--
-- 這也是圖騰／召喚物框的入口（它不是單位框，但一樣吃全域縮放）。
------------------------------------------------------------
function ns.FrameScale(fdb)
    local g = tonumber(ns.db and ns.db.global and ns.db.global.scale) or 100
    local u = tonumber(fdb and fdb.scale) or 100
    local s = (g / 100) * (u / 100)
    if s <= 0 then s = 1 end
    return s
end

------------------------------------------------------------
-- 錨定在別的單位框上（frame.anchor）
--
-- frame.anchor = { on, to = 另一個單位的 DB key, point = 自己的點, relPoint = 宿主的點, x, y }
--   ⇔ SetPoint(point, 宿主, relPoint, x, y)。九個點任選（設定頁的雙九宮格，v30 起；以前只有四側，
--     舊存檔的 side 由 v30 遷移換成等價的兩個點，見 Core/DB.lua 的 DB.LEGACY_SIDES）。
--   * 每個單位都可以選貼哪個框（設定頁「錨定到」）；預設值帶的是「某某的目標」→ 主框、寵物 → 玩家，
--     樣式帶的見 Core/Styles.lua 的 STYLE_ANCHOR。「不錨定」是 on = false（to 留著當上次選的）——
--     寫成 anchor = false 的話下次登入 MergeDefaults 會把預設那張表補回來。沒有這張表的單位也是不錨定。
--   * 多格對多格是「第 n 格貼第 n 格」（stackIndex 對 ns.KEY_TOKENS 的第 n 個），所以宿主的
--     格距、方向、樣式怎麼改，這一排都自己跟著走，不必再算一次 growth／spacing。
--     單格貼多格＝貼第 1 格。多格只能貼多格（設定頁的候選規則）。
--   * x／y 是貼上去之後的位移，單位跟 frame.x/y 一樣是畫面（UIParent）單位。
--   * 宿主找不到（那個單位沒啟用、沒生出來）就退回 frame.x/y 的畫面座標 —— 不會消失。
--   * 宿主藏著（沒有那個隊友）照樣錨得上去：藏著的框有矩形。
-- 兩邊都是 protected 單位按鈕、錨定只在脫戰時做（ApplyFramePosition 的戰鬥閘），不會多出保護問題。
------------------------------------------------------------

-- 這個框現在要貼的宿主框（真實框找真實框、預覽孿生找孿生）；不錨定或找不到回 nil
-- 配對用的是 uf.tokenIndex（token 裡的數字：party3target → 3），**不是** stackIndex（排第幾格）：
-- 隊伍包含自己、自己排第一時 party1 在第 2 格，但 party1target 還是要貼 party1。
-- 自己那格的目標條（selfSlot、沒有 tokenIndex）貼自己那格。
-- 單格貼多格＝貼「畫面上的第 1 格」：自己排第一時是自己那格，不然是第 1 個 token
-- （ns.UnitScreenRect 量的就是 frame.x/y 那一格，兩邊要對得上）。
local SELF_FRAME_OF = { party = "partyplayer", partytarget = "partyplayertarget" }
local function SelfHost(key, preview)
    if preview then
        return ns.Preview and ns.Preview.SelfTwinOf and ns.Preview.SelfTwinOf(key) or nil
    end
    local fk = SELF_FRAME_OF[key]
    return fk and ns.frames[fk] or nil
end

-- stackIdx（可省）：照「排在第幾格」配對時改用這個數字，不讀 uf.stackIndex。只有自己那格會用到（它沒有 token 編號）——
-- 戰鬥中歸位的座標表要預先算「隊友 n 人時自己排第 n＋1 格」各自貼誰（Core/PartySelf.lua 的 PS.SlotTable）
function ns.AnchorHost(uf, a, stackIdx)
    if type(a) ~= "table" or not a.on or type(a.to) ~= "string" then return nil end
    if not uf or a.to == uf.unitKey then return nil end
    local host
    if uf.selfSlot and SELF_FRAME_OF[a.to] then
        host = SelfHost(a.to, uf.isPreview)
    else
        -- 自己那格貼到隊伍以外的多格單位（少見）：沒有 token 編號，照它排在第幾格配對
        local idx = uf.tokenIndex or stackIdx or uf.stackIndex or 1
        if uf.isPreview then
            host = ns.Preview and ns.Preview.TwinOf and ns.Preview.TwinOf(a.to, idx)
        else
            local tokens = ns.KEY_TOKENS[a.to]
            host = tokens and ns.frames[tokens[idx]]
        end
        -- 單格（沒有 tokenIndex）貼多格：自己那格排在第 1 格時改貼它
        if not uf.tokenIndex and not uf.selfSlot and idx == 1 then
            local me = SelfHost(a.to, uf.isPreview)
            if me and me.stackIndex == 1 and not (host and host.stackIndex == 1) then host = me end
        end
    end
    if host and host ~= uf then return host end
    return nil
end

-- 拖曳要寫回哪張表：錨定中（而且宿主找得到）寫 anchor 的 x/y，不然寫 frame 的 x/y。
-- 兩張表都有 x／y 欄位，拖曳那套游標差值的算法不必分兩份（見 EditMode.lua 的 ns.AttachDrag）；
-- 分辨拿到的是哪一張看有沒有 to（只有 anchor 表有）
function ns.DragDB(uf, fdb)
    local a = fdb and fdb.anchor
    if ns.AnchorHost(uf, a) then return a end
    return fdb
end

-- 錨定的位移：nx／ny 是畫面單位，SetPoint 的位移是框自己的單位 ⇒ 除回框現在的 scale（GetScale）
local function AnchoredOffsets(uf, nx, ny)
    local s = uf:GetScale()
    if not s or s <= 0 then s = 1 end
    return ns.P.Scale(nx or 0) / s, ns.P.Scale(ny or 0) / s
end

-- 貼到宿主上；成功回 true
function ns.SetAnchoredPoint(uf, a, host, nx, ny)
    local point, relPoint = ns.DB.AnchorPoints(a)
    local ox, oy = AnchoredOffsets(uf, nx, ny)
    uf:ClearAllPoints()
    -- pcall：錨成一圈（宿主反過來依賴這個框）時 SetPoint 會拋錯，退回畫面座標
    local ok = pcall(uf.SetPoint, uf, point, host, relPoint, ox, oy)
    if not ok then uf:ClearAllPoints() end
    return ok
end

-- 不錨定時貼到畫面上（拖曳中的即時定位用；ApplyFramePosition 另有對齊實體像素的版本）。
-- nx／ny 是畫面單位：框的 point 貼畫面的 relPoint 再位移 (nx, ny)
function ns.SetScreenPoint(uf, fdb, nx, ny)
    local point, relPoint = ns.DB.ScreenPoints(fdb)
    local s = uf:GetScale()
    if not s or s <= 0 then s = 1 end
    uf:ClearAllPoints()
    uf:SetPoint(point, UIParent, relPoint, (nx or 0) / s, (ny or 0) / s)
end

------------------------------------------------------------
-- 設定頁用的純換算：某個單位（第 1 格）現在在畫面上的矩形，{ 左, 底, 寬, 高 }（相對畫面中心）
--
-- 「錨定到」切換、改不錨定時的九宮格都要「畫面位置不變」，所以要知道框現在在哪。
-- **不讀框的即時幾何**（設定面板開著時真實框藏著、預覽孿生可能在試穿，而且拖曳那套刻意不讀幾何），
-- 照設定值用 UIParent 的寬高純算：錨定鏈一路往上解（宿主自己也可能貼在別人身上），
-- 宿主不在（沒啟用也沒生出來）或錨成一圈就照執行期的退路用 frame.x/y。
-- 對齊實體像素的那一點捨入不算（< 1 像素）。
------------------------------------------------------------
-- 宿主那個單位的框執行期找得到嗎（ns.AnchorHost 找得到＝真實框生出來了；設定面板開著時看孿生）
function ns.AnchorHostAvailable(key)
    local tokens = ns.KEY_TOKENS[key]
    if not tokens then return false end
    if ns.frames[tokens[1]] then return true end
    if ns.Preview and ns.Preview.TwinOf and ns.Preview.TwinOf(key, 1) then return true end
    local udb = ns.db and ns.db.units and ns.db.units[key]
    return type(udb) == "table" and udb.enabled and true or false
end

function ns.UnitScreenRect(key, seen)
    local udb = ns.db and ns.db.units and ns.db.units[key]
    local f = type(udb) == "table" and udb.frame
    if type(f) ~= "table" then return nil end
    local g = (tonumber(ns.db.global and ns.db.global.scale) or 100) / 100
    if g <= 0 then g = 1 end
    local pw, ph = UIParent:GetWidth(), UIParent:GetHeight()
    local a = f.anchor
    seen = seen or {}
    seen[key] = true
    if type(a) == "table" and a.on and type(a.to) == "string" and a.to ~= key and not seen[a.to]
            and ns.AnchorHostAvailable(a.to) then
        local host = ns.UnitScreenRect(a.to, seen)
        if host then
            local _, vw, vh = ns.DB.FrameScaleOf(f, g)
            local point, relPoint = ns.DB.AnchorPoints(a)
            return ns.DB.PlaceRect(vw, vh, point, host, relPoint, tonumber(a.x) or 0, tonumber(a.y) or 0)
        end
    end
    return ns.DB.ScreenFrameRect(f, g, pw, ph)
end

-- 宿主那個單位的框剛生出來／剛重建：貼著它的框重新定位一次（原本可能退回畫面座標了）
function ns.ReanchorDependents(hostKey)
    if InCombatLockdown() then return end
    for _, other in pairs(ns.frames) do
        local a = other.db and other.db.frame and other.db.frame.anchor
        if type(a) == "table" and a.on and a.to == hostKey and other.unitKey ~= hostKey then
            ns.ApplyFramePosition(other)
        end
    end
end

------------------------------------------------------------
-- 玩家框底下那一疊（魔力小條 → 資源條 → 召喚物）：左緣與寬度跟著誰、沒顯示的往上遞補
--
-- 這三樣本來就錨在玩家框左下角（框搬家會跟著走），寫死的是「左緣 x = 8、寬 200」——
-- 那兩個數字只在經典樣式對得上（剛好是往右下錯位的能量條）。換樣式、改條寬就對不齊了。
-- 所以改成從目標算（各元件的 follow 欄位，使用者定案 2026-11-29）：
--   "mpbar"  跟能量條（預設：經典樣式算出來就是 x = 8、寬 200，跟以前一模一樣）
--   "hpbar"  跟血條
--   "frame"  跟整個框
--   "none"   不跟，用元件自己的 x／寬度（那兩個數字一直留著，切回來不會不見）
-- 目標那條停用時依序退回：能量條 → 血條 → 整個框。
-- 召喚物是四顆圖示不是一條條：只對齊左緣，圖示大小照自己的設定。
--
-- Y 也從目標起算：元件的 y 是「對齊的那條的底邊」往下的距離（不對齊時才是框底往下）。
--
-- 遞補：三樣各有自己的 y（對齊的那條底邊往下：魔力小條 +2、資源條 -6、召喚物 -17）。資源條不在時
-- 召喚物往上補它的位置；魔力小條不在則**都不動**（見 ns.StackShift）。
-- 只有 follow 不是 "none" 的召喚物才補，而且只往上補（資源條的位置要在它上面）——
-- 玩家把它搬去別處（例如框的上方）的話，位置關係不是「一疊」，不該被拉走。
------------------------------------------------------------
-- 回傳：左緣 x、寬度、目標底邊相對「框底」的位移（框內單位，往下為負）。不跟隨回 nil。
-- 第三個值是 Y 的起算點：經典樣式的能量條凸出框底 8（回 -8），精簡條／頭像卡的能量條就在
-- 框底（回 0）。元件的 y 從這裡起算，所以「離對齊的那條多遠」在每個樣式都一樣
-- （以前一律從框底起算 ⇒ 同一個 y 在精簡條／頭像卡離能量條多出 8，實際回報）。
-- 第四、五個值給魔力小條用（ns.ManaBarLayout）：實際對齊的是哪條（"mpbar"｜"hpbar"；對齊整個框是 nil），
-- 以及起算點有沒有被底板墊到面板底下（floored ＝ true 時起算點不是那條的底邊）。
function ns.FollowSpan(udb, follow)
    if not follow or follow == "none" or type(udb) ~= "table" then return nil end
    local els, fdb = udb.elements or {}, udb.frame or {}
    local fh = tonumber(fdb.h) or 0
    -- 開了底板（frame.panel）的框：條收在面板裡面、離面板底邊還有一段內距，照條底起算的話
    -- 魔力小條會落在那段內距裡、黏在面板的邊框上（實機回報）。面板才是看得到的框體 ⇒ 起算點改成
    -- 面板底邊再往下 PANEL_GAP：魔力小條（y = 2）的上緣離面板 2，跟其他樣式壓著能量條底 2 是同一個節奏
    local PANEL_GAP = 4
    local function Floor(b)
        if fdb.panel and b > -PANEL_GAP then return -PANEL_GAP, true end
        return b, false
    end
    local function Bar(name)
        local e = els[name]
        if type(e) == "table" and e.enabled ~= false and (tonumber(e.w) or 0) > 0 then
            -- 條底在框內座標是 y − h（框頂為 0、往下為負），框底是 −fh ⇒ 相對框底 = y − h + fh
            local b, floored = Floor((tonumber(e.y) or 0) - (tonumber(e.h) or 0) + fh)
            return tonumber(e.x) or 0, tonumber(e.w), b, name, floored
        end
    end
    if follow == "mpbar" then
        local x, w, b, name, floored = Bar("mpbar")
        if x then return x, w, b, name, floored end
        follow = "hpbar"
    end
    if follow == "hpbar" then
        local x, w, b, name, floored = Bar("hpbar")
        if x then return x, w, b, name, floored end
    end
    local b, floored = Floor(0)
    return 0, tonumber(fdb.w) or 200, b, nil, floored
end

local function Following(edb)
    return type(edb) == "table" and edb.follow ~= nil and edb.follow ~= "none"
end

------------------------------------------------------------
-- 魔力小條跟著對齊的那條的「長相」走（2026-12-01 實機回報：元素薩的魔力小條疊在膠囊／水彩的元能條上）
--
-- 以前魔力小條只跟對齊的那條拿左緣、寬度與 y 的起算點，長相永遠是「底色＋四邊 1px 黑邊」、y ＝ 2 壓著那條底 2。
-- 這只在**夠厚、有 1px 邊的矩形條**上對（壓的那 2 是兩條共用一道黑邊）；碰到下面幾種就疊成一坨：
--   * 形狀條（膠囊、斜切、分格、毛筆）、粗外框、陰影：方塊壓在圓頭／斜邊／外框上
--   * 細條（刊頭、大數字 3，名牌、名字分頁 4…）：壓 2 等於把那條的填充吃掉大半
--   * 小條比那條還粗（膠囊的能量條 4、魔力小條 6）
-- 所以對齊某條（follow 是 mpbar／hpbar）時分兩種：
--   沿用：那條是「矩形、1px 邊、沒外框、沒陰影」而且高 ≥ LEGACY_MIN_H ⇒ 一切照舊（自己的 y／h、四邊黑邊）。
--     經典、精簡條、頭像卡就是這種（使用者 2026-12-01：這三款已經調好，不要動）。
--   雙胞胎：其餘 ⇒ 魔力小條是那條的雙胞胎——
--     長相：形狀、斜切方向、分格數、外框粗細與顏色、陰影照抄那條（自己的「顯示邊框」仍然有效；那條沒邊框就也沒有）
--     高度：不超過那條（min(自己的 h, 那條的 h)）
--     位置：1px 邊的矩形細條只共用一道邊（最多壓 1，同那條壓血條的 1）；其餘不壓，隔「這個樣式血條與能量條之間的縫」
--       （ManaRhythm，夾在 RHYTHM_MIN..RHYTHM_MAX）。自己的 y 比這個低就照自己的
--     斜切：左緣順著斜邊往外挪 K ×（那條底邊到小條底邊的距離），三條的斜邊落在同一條線上
--   開了底板（起算點被墊到面板底下，FollowSpan 的 floored）：本來就不壓，位置照自己的 y，只換長相與高度。
-- 雙胞胎占的位置跟原本那格（自己的 y／h）不一樣：形狀條往下多長一截、細條反而變薄 ⇒ 底下的資源條與召喚物整組跟著挪，
-- 跟魔力小條實際的底緣維持原本的距離（ManaBarLayout 的 extra、ns.BelowShift；細條變薄時往上收，不然三條都有時
-- 資源條離魔力小條 4、光暈框不到它）。只在這個角色會出現魔力小條時挪（ns.ManaReserved），
-- 沒有魔力小條的職業什麼都不動（2026-11-29 的定案，見下面的 ns.StackShift）。
--
-- 照設定值算、不讀 frame 的幾何（同 BodyBounds）；離線出圖（技能 miliui-uf-style-workflow）也呼叫這一支。
------------------------------------------------------------
local LEGACY_MIN_H = 6
local RHYTHM_MIN, RHYTHM_MAX = 2, 4
local BELOW_JOIN_GAP = 2        -- 掛在框下方的條離框體多近算「相連」（BodyBounds）

-- 這個樣式血條與能量條之間的縫（版面單位）：能量條在血條下方、左右有重疊才算，否則 RHYTHM_MIN
local function ManaRhythm(els)
    local hp, mp = els.hpbar, els.mpbar
    if type(hp) == "table" and type(mp) == "table" and hp.enabled ~= false and mp.enabled ~= false then
        local hx, hw = tonumber(hp.x) or 0, tonumber(hp.w) or 0
        local mx, mw = tonumber(mp.x) or 0, tonumber(mp.w) or 0
        local g = ((tonumber(hp.y) or 0) - (tonumber(hp.h) or 0)) - (tonumber(mp.y) or 0)
        if g >= 0 and mx < hx + hw and hx < mx + mw then
            return math.min(RHYTHM_MAX, math.max(RHYTHM_MIN, g))
        end
    end
    return RHYTHM_MIN
end

-- 回傳 L（版面單位）：
--   x, w     左緣與寬（框內座標）
--   top, h   上緣相對**框底**（TOPLEFT 錨在框的 BOTTOMLEFT 用的那個 y，往下為負）與高
--   look     nil ＝ 原本的長相（底色＋四邊黑邊）；否則是丟給 Shapes.ApplyBar 的那幾個鍵（雙胞胎、那條有形狀／外框／陰影時）
--   twin     true ＝ 雙胞胎（長相可能還是原本的：1px 邊的矩形細條）
--   outline  外框粗細（框體要往外撐，同 BodyBounds 的血條／能量條）
--   pad      硬陰影往下拖多少（不是框體，但底下的資源條要讓開）
--   join     離框體多近算相連（BodyBounds）：雙胞胎不壓的時候 ＝ 那個縫
--   extra    比原本那格多往下長多少（負的＝變薄、往上收）：底下的資源條、召喚物要挪的量（往下為正）
function ns.ManaBarLayout(udb)
    local els = type(udb) == "table" and udb.elements
    local e = type(els) == "table" and els.manabar
    if type(e) ~= "table" then return nil end
    local ownY, ownH = tonumber(e.y) or 0, tonumber(e.h) or 6
    local fx, fw, fb, name, floored = ns.FollowSpan(udb, e.follow)
    local L = { x = fx or tonumber(e.x) or 0, w = fw or tonumber(e.w) or 200, h = ownH,
                outline = 0, pad = 0, join = BELOW_JOIN_GAP, extra = 0 }
    local y = ownY          -- 上緣相對起算點（fb）
    local bar = name and els[name]
    if type(bar) == "table" then
        local Shapes = ns.Shapes
        local shape = Shapes.Normalize(bar.shape)
        local o = math.max(0, tonumber(bar.outline) or 0)
        local shadow = bar.shadow == "soft" or bar.shadow == "hard"
        local plain = shape == "rect" and o == 0 and not shadow and bar.border ~= false
        local bh = tonumber(bar.h) or 0
        if not (plain and bh >= LEGACY_MIN_H) then
            L.twin = true
            if bh > 0 and bh < L.h then L.h = bh end
            local top
            if plain then
                top = 1
            else
                local g = ManaRhythm(els)
                top = -g
                L.join = math.max(BELOW_JOIN_GAP, g)
                L.outline = o
                if bar.shadow == "hard" then L.pad = tonumber(bar.shadowOffset) or Shapes.HARD_OFFSET end
                L.look = {
                    shape = shape, shapeFlip = bar.shapeFlip, segments = bar.segments,
                    -- shadowAlpha：硬陰影的不透明度（鬥陣特攻 0.45；沒設＝1）
                    shadow = bar.shadow, shadowOffset = bar.shadowOffset, shadowAlpha = bar.shadowAlpha,
                    outline = bar.outline, outlineColor = bar.outlineColor, borderColor = bar.borderColor,
                    border = e.border ~= false and bar.border ~= false,
                }
            end
            if not floored and top < y then y = top end
            if shape == "slant" and not floored then
                -- 那條的底邊（框內座標，框頂 0）到小條底邊的距離；斜邊 x ＝ K·y，往下走一段 d ⇒ 左緣往外挪 K·d
                local fh = tonumber(udb.frame and udb.frame.h) or 0
                local d = ((tonumber(bar.y) or 0) - bh) - (-fh + (fb or 0) + y - L.h)
                L.x = L.x + (bar.shapeFlip and 1 or -1) * Shapes.SLANT_K * d
            end
        end
    end
    L.top = (fb or 0) + y
    if L.twin then L.extra = (ownY - ownH) - (y - L.h - L.outline - L.pad) end
    return L
end

-- 這個角色會不會出現魔力小條（底下那疊要不要替它讓位）。
-- 德魯伊一律算（變形一變魔力小條就出現／消失，戰鬥中挪不動受保護的資源條，不如一直讓著）；
-- 牧師、薩滿看現在有沒有顯示（只跟專精走，換專精一定在戰鬥外）
function ns.ManaReserved(uf)
    local f = uf and uf.elements and uf.elements.manabar
    local e = uf and uf.db and uf.db.elements and uf.db.elements.manabar
    if not (f and type(e) == "table" and e.enabled ~= false) then return false end
    return ns.playerClass == "DRUID" or f:IsShown()
end

-- 掛在框下方、對齊 follow 的東西（資源條、召喚物）要往下讓多少：魔力小條對齊同一條、而且這個角色會出現它才讓。
-- reserved ＝ ns.ManaReserved 的結果（純設定運算的版本由呼叫端給，離線出圖用）。第二個回傳是魔力小條的 L
local function ShiftFor(udb, follow, reserved)
    local e = udb.elements and udb.elements.manabar
    if not (reserved and Following(e) and follow == e.follow) then return 0, nil end
    local L = ns.ManaBarLayout(udb)
    return L and L.extra or 0, L
end
function ns.BelowShift(uf, follow)
    if not (uf and uf.db) then return 0 end
    return (ShiftFor(uf.db, follow, ns.ManaReserved(uf)))
end

-- which = "classpower"｜"totem"：這個元件要往上補多少（框內單位，≥ 0）
--
-- 使用者定案（2026-11-29）：**沒有魔力小條時什麼都不動** —— 多數職業平常就沒有魔力小條，
-- 補位等於把資源條整個往上搬 8，那不是「補空格」而是改了大家看慣的位置。
-- 所以只剩一種遞補：資源條不在（這個專精沒有、或被關掉）時，召喚物補到資源條的位置。
-- 回傳值可以是負的：魔力小條變成雙胞胎、往下多長一截時，召喚物跟資源條一起往下讓（ns.BelowShift，變薄時反過來往上收）。
function ns.StackShift(uf, which)
    if which ~= "totem" or not (uf and uf.db) then return 0 end
    local els = uf.db.elements or {}
    local cp = els.classpower
    local cf = uf.elements.classpower
    local cpShown = cf ~= nil and cf:IsShown() and type(cp) == "table" and cp.enabled ~= false
        and (cf.rowCount or 0) > 0
    local tdb = ns.db.units.totem
    local tfdb = tdb and tdb.frame
    if not (tfdb and tonumber(tfdb.y) and Following(tfdb)) then return 0 end
    local down = ns.BelowShift(uf, tfdb.follow)
    if cpShown or type(cp) ~= "table" or not tonumber(cp.y) then return -down end
    -- 兩邊的 y 各自從自己對齊的那條的底邊起算，換成同一個基準（框底）再比（兩邊都先扣掉替魔力小條讓的那段）
    local _, _, cb = ns.FollowSpan(uf.db, cp.follow)
    local _, _, tb = ns.FollowSpan(uf.db, tfdb.follow)
    local cpY = tonumber(cp.y) + (cb or 0) - ns.BelowShift(uf, cp.follow)
    local tY = tonumber(tfdb.y) + (tb or 0) - down
    if cpY > tY then return cpY - tY - down end
    return -down
end

-- 把資源條擺到該在的位置（左緣跟隨；它自己不遞補）。Elements/ClassPower.lua 的 Build 與這裡的重排共用
function ns.PlaceClassPower(uf)
    local f = uf.elements.classpower
    local edb = uf.db.elements and uf.db.elements.classpower
    if not (f and type(edb) == "table") then return end
    -- y 從對齊的那條的底邊起算（不對齊時從框底，fb 是 nil）
    -- 魔力小條變成雙胞胎時跟著它實際的底緣挪（ns.BelowShift）
    local fx, _, fb = ns.FollowSpan(uf.db, edb.follow)
    local x = fx or edb.x or 0
    local y = (edb.y or 0) + (fb or 0) - ns.BelowShift(uf, edb.follow)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", uf, "BOTTOMLEFT", ns.P.Scale(x), ns.P.Scale(y))
end

-- 資源條列數變了（出現／消失）：召喚物重新遞補一次；順便把資源條照目前的跟隨目標重擺。
-- ⚠ 資源條上掛著接 ping 的子框，可能讓它在戰鬥中受保護（保護往父層傳）⇒ 受保護就延到脫戰。
local restackPending
function ns.RestackBelow(uf)
    if not uf or uf.unitKey ~= "player" then return end
    local f = uf.elements.classpower
    if f then
        if InCombatLockdown() and f:IsProtected() then
            restackPending = restackPending or {}
            restackPending[uf] = true
        else
            ns.PlaceClassPower(uf)
        end
    end
    -- 召喚物框只有一顆、跟著真實的玩家框（預覽孿生不管它）
    if not uf.isPreview and ns.TotemsApplyPosition then ns.TotemsApplyPosition() end
end
ns.Events.Register("PLAYER_REGEN_ENABLED", "restack_below", function()
    if not restackPending then return end
    local list = restackPending
    restackPending = nil
    for uf in pairs(list) do ns.RestackBelow(uf) end
end)

------------------------------------------------------------
-- 直排步距自動算（frame.autoSpacing，目前只有隊伍框開）
--
-- 步距 ＝ 這一格往下占到哪裡 ＋ 下一格往上占到哪裡 ＋ frame.stackGap（玩家設的「剩下的空隙」）。
-- 「占到哪裡」只算框本身、血條／能量條（能量條可能往下露一截）、以及**有開的**增益／減益列：
-- 關掉增益就扣掉增益那一排的高度，關掉減益也一樣（使用者指定），不必自己回來調格距。
-- 小圖示（隊長、團標）不算：它們跨在框頂上是刻意的，本來就蓋在光環列上。
-- 頭像的頭頂凸出框頂（六角頭像 ＋ 3D ＋ popout，鬥陣特攻 2，Elements/Portrait.lua）算：3D 模型框的上緣 ＝ 頭像頂往上 popout，
--   減益列關掉的時候它就是這一格往上占到的最高處（不算的話下一格的頭會疊到上一格的框底）。其餘頭像不算（都在框裡）。
-- 貼在每一格上方或下方的「隊伍的目標」（啟用、錨在隊伍框上、跟格子同一欄）連同它自己的光環列也算（CompanionSpan）；
--   貼在左右側的不算。
-- 全部是未縮放的框內單位，呼叫端再乘縮放。
--
-- 光環塊的範圍照 Elements/Auras.lua 的錨點語意：往上長（growth 帶 BT）時 y 是塊的**底**，
-- 否則 y 是塊的頂；先直後橫（T／B 開頭）時排數與每排顆數對調。
------------------------------------------------------------
-- 一排式的光環（重要減益、減傷，ns.AURA_ROW）只算一排：顆數讀不到，多出來的換行是少見情況，
-- 不為它撐大每一格的步距。往左長（RL）的 x 是右緣，但這裡只管上下，不影響
local function RowSpan(e)
    local g = e.growth or "LRTB"
    local first = g:sub(1, 1)
    local h = tonumber(e.h) or 0
    if first == "T" or first == "B" then       -- 直排：一排 num 顆往上／往下
        local n = math.max(1, tonumber(e.num) or 1)
        local sp = tonumber(e.spacing) or 0
        h = n * (h + sp) - sp
    end
    local y = tonumber(e.y) or 0
    if g:find("BT", 1, true) then return y + h, y end
    return y, y - h
end

local function AuraSpan(e, name)
    if type(e) ~= "table" or e.enabled == false then return nil end
    if ns.AURA_ROW and ns.AURA_ROW[name] then return RowSpan(e) end
    local n = math.max(1, math.min(tonumber(e.maxCount) or 1, 40))
    local per = math.max(1, tonumber(e.perRow) or n)
    local g = e.growth or "LRTB"
    local first = g:sub(1, 1)
    local lines = (first == "T" or first == "B") and math.min(n, per) or math.ceil(n / per)
    local sp = tonumber(e.spacing) or 0
    local height = lines * ((tonumber(e.h) or 0) + sp) - sp
    local y = tonumber(e.y) or 0
    if g:find("BT", 1, true) then return y + height, y end       -- 頂, 底
    return y, y - height
end

-- 一格往上、往下占到哪裡（框內單位、框頂 0、往下為負）：框本身、條、浮在框頂上的施法條、有開的光環列、頭頂凸出
local function BodySpan(udb)
    local fdb, els = udb.frame or {}, udb.elements or {}
    local top, bottom = 0, -(tonumber(fdb.h) or 30)     -- 框本身：頂 0、底 -h
    for _, name in ipairs({ "hpbar", "mpbar" }) do
        local e = els[name]
        if type(e) == "table" and e.enabled ~= false then
            local y = tonumber(e.y) or 0
            top = math.max(top, y)
            bottom = math.min(bottom, y - (tonumber(e.h) or 0))
        end
    end
    -- 有開的施法條浮在框頂上方（套用樣式時選「浮在框上方」，Core/Styles/Assemble.lua 的 FloatCastbar）：條頂（含粗外框）也算。
    -- 減益列開著的時候它已經搬到條的上面、這段不起作用；關掉減益列時靠這段，條才不會伸進上一格。
    -- 只看框頂上方：蓋在框上的施法條（y ≤ 0，原本的排法）照舊不算
    local cb = els.castbar
    if type(cb) == "table" and cb.enabled ~= false and (tonumber(cb.y) or 0) > 0 then
        top = math.max(top, (tonumber(cb.y) or 0) + math.max(0, tonumber(cb.outline) or 0))
    end
    -- 光環列一律照 ns.AURA_ELEMENTS（Core/DB.lua）：框內的列 max／min 不會撐開，只有凸出框外的才算
    for _, name in ipairs(ns.AURA_ELEMENTS or { "buffs", "debuffs" }) do
        local t, b = AuraSpan(els[name], name)
        if t then
            top = math.max(top, t)
            bottom = math.min(bottom, b)
        end
    end
    local p = els.portrait
    if type(p) == "table" and p.enabled ~= false and p.shape == "hex" and p.mode == "3d" then
        local pop = tonumber(p.popout) or 0
        if pop > 0 then top = math.max(top, (tonumber(p.y) or 0) + pop) end
    end
    return top, bottom
end

-- 貼在這一格上方或下方的「某某的目標」（隊伍的目標，frame.anchor 錨在隊伍框上）：它也占這一欄，
-- 不算的話直排時它會壓到下一格（團隊風格、頭像方塊的目標條貼每一格正下方）。
-- 照錨定幾何實算（同 ns.SetAnchoredPoint：point 貼宿主的 relPoint 再位移 x/y），換成宿主的框內單位：
--   * x/y 是畫面單位 ⇒ ÷ 宿主的縮放；它自己的長度是它自己的單位 ⇒ × (它的縮放 ÷ 宿主的縮放)
--   * 跟宿主左右錯開（貼在側邊、斜角）⇒ 不在這一欄裡、撞不到下一格 ⇒ 不算
--   * 算的是它整個占的範圍：框、條、它自己開著的光環列（同 BodySpan）
-- 只在它啟用而且錨在這個宿主上時才算；cdb 是 nil（呼叫端拿不到）＝ 照舊。回傳宿主框內單位的頂、底
local function CompanionSpan(udb, cdb, hostKey)
    if type(cdb) ~= "table" or not cdb.enabled or type(cdb.frame) ~= "table" then return nil end
    local a = cdb.frame.anchor
    if type(a) ~= "table" or not a.on or a.to ~= hostKey then return nil end
    local hf, cf = udb.frame or {}, cdb.frame
    local W, H = tonumber(hf.w) or 100, tonumber(hf.h) or 30
    local sp, sc = ns.FrameScale(hf), ns.FrameScale(cf)
    local k = sc / sp
    local point, relPoint = ns.DB.AnchorPoints(a)
    local FX, FY = ns.DB.PointFX, ns.DB.PointFY
    local cw, ch = (tonumber(cf.w) or 100) * k, (tonumber(cf.h) or 30) * k
    -- 宿主上的那一點（左緣 0、框頂 0、往下為負）＋ 位移
    local ax = W * FX(relPoint) + (tonumber(a.x) or 0) / sp
    local ay = -H * (1 - FY(relPoint)) + (tonumber(a.y) or 0) / sp
    local left = ax - cw * FX(point)
    if left >= W or left + cw <= 0 then return nil end
    local ctop = ay + ch * (1 - FY(point))         -- 它的框頂（宿主單位）
    local t, b = BodySpan(cdb)
    return ctop + t * k, ctop + b * k
end
ns.StackCompanionSpan = CompanionSpan

-- 多格單位 → 可能貼在每一格上下的那個單位（「隊伍的目標」）
local STACK_COMPANION = { party = "partytarget" }
ns.STACK_COMPANION = STACK_COMPANION

-- cdb：貼在每一格旁邊的那個單位（STACK_COMPANION）的設定表。呼叫端給：真實框給存檔、預覽孿生給它正在用的那份（試穿中＝試穿的）。
-- 不給（nil）＝ 不算它，跟以前一樣
function ns.AutoStackStep(udb, cdb)
    local fdb = udb.frame
    local top, bottom = BodySpan(udb)
    local ct, cb = CompanionSpan(udb, cdb, "party")
    if ct then
        top = math.max(top, ct)
        bottom = math.min(bottom, cb)
    end
    return (top - bottom) + (tonumber(fdb.stackGap) or 4)
end

-- 這個框算自動步距時該拿哪一份「貼在旁邊的單位」設定：真實框 ＝ 存檔；預覽孿生 ＝ 預覽那份（試穿中是試穿的臨時表）
function ns.StackCompanionDB(uf)
    local key = uf and STACK_COMPANION[uf.unitKey]
    if not key then return nil end
    if uf.isPreview then
        local P = ns.Preview
        return P and P.TwinDBOf and P.TwinDBOf(key) or nil
    end
    return ns.GetUnitDB and ns.GetUnitDB(key) or nil
end

------------------------------------------------------------
-- 這個框排在第 idx 格時要怎麼貼（純計算，不動框）。ns.ApplyFramePosition 照它貼；
-- 隊伍裡的自己那格戰鬥中歸位的座標表（Core/PartySelf.lua 的 PS.SlotTable）也照它算 ⇒ 兩條路算式只有這一份。
-- 回 { s, w, h, sx, sy, host, point, relPoint, hx, hy }：
--   s／w／h   縮放與（框自己單位的）寬高，跟第幾格無關
--   sx／sy    不錨定：框的 BOTTOMLEFT 貼 UIParent 的 BOTTOMLEFT 的位移（框自己的單位）
--   host…     錨定且宿主找得到時才有：SetPoint(point, host, relPoint, hx, hy)；錨不上（一圈）時呼叫端退回 sx／sy
-- ⚠ 錨定的位移照框**現在的** GetScale 除（同 ns.SetAnchoredPoint）⇒ 要在 SetScale(s) 之後呼叫
------------------------------------------------------------
-- 直線排法（growth／spacing）第 idx 格的畫面座標（跟 frame.x/y 同一套語意）。cdb 見 ns.AutoStackStep
local function LineXY(udb, cdb, idx, s)
    local fdb = udb.frame
    local x, y = fdb.x or 0, fdb.y or 0
    if idx and idx > 1 then
        -- 間距也跟著縮放：不跟的話放大後整疊首領框會互相重疊，
        -- 縮小後又散開一大片 —— 使用者要的是「整組一起變大」而不是「每格變大」。
        local n = idx - 1
        local growth = fdb.growth
        if growth == "RIGHT" or growth == "LEFT" then
            -- 橫排：間距是「格與格之間的空隙」，步距＝框寬＋空隙。不沿用直排的 spacing
            -- （那是上一格頂到下一格頂的距離，預設 80，比首領框寬 220 小得多 ⇒
            -- 切成橫排當場疊成一團）。寬度與空隙都是未縮放單位，一起乘 s。
            local step = ((fdb.w or 100) + (fdb.hSpacing or 10)) * s
            x = x + (growth == "RIGHT" and n or -n) * step
        else
            -- autoSpacing：步距照框與有開的光環列自動算，設定的只是剩下的空隙（見 ns.AutoStackStep）
            -- 貼在每一格上下的隊伍的目標也算進去（ns.StackCompanionDB：真實框拿存檔、預覽拿試穿的那份）
            local spacing = (fdb.autoSpacing and ns.AutoStackStep(udb, cdb) or fdb.spacing or 47) * s
            if growth == "UP" then
                y = y + n * spacing
            else
                y = y - n * spacing
            end
        end
    end
    return x, y
end

------------------------------------------------------------
-- 自由排列（frame.freeLayout，目前只有隊伍框有這個鍵）：每一格各自擺，不照 growth／spacing 排
--
--   frame.slots[n] = { x, y } ＝ **第 n＋1 格**的畫面座標，語意跟 frame.x/y 完全一樣（同一組 point／relPoint）。
--   第 1 格就是 frame.x/y 本身（別的單位貼「隊伍框」貼的是它，ns.UnitScreenRect 量的也是它）。
--   ⚠ 索引差 1 是故意的：表從 1 連續到 4，存檔與匯出字串（CBOR）都當一般陣列，不會出現缺 [1] 的稀疏表。
--   讀寫一律走 ns.FreeSlot，別處不要自己算索引。
--   * 「第幾格」是 uf.stackIndex（畫面上排第幾），不是 token：包含自己、誰排第一的規則照舊（Core/PartySelf.lua）。
--   * 各格互相獨立：拖第 1 格不會帶著其他格走。所以拖之前要先把四格都寫成現在直線排法的位置（ns.SeedFreeSlots）——
--     沒寫過的格子是照 frame.x/y 現算的，第 1 格一動它們就跟著跑。
--   * 整組錨定在別的多格單位上時（第 n 格貼第 n 格）錨定優先，自由排列不作用。
--   * 沒寫過的格子退回直線排法的位置 ⇒ 剛打開時畫面不會跳。
------------------------------------------------------------
function ns.FreeSlot(fdb, idx)
    if not (fdb and fdb.freeLayout and idx and idx > 1) then return nil end
    local sl = type(fdb.slots) == "table" and fdb.slots[idx - 1]
    return type(sl) == "table" and sl or nil
end

-- 最多幾格（隊伍四個隊友＋自己）
local FREE_SLOTS = 5

-- 把還沒寫過的格子寫成直線排法現在的位置。uf：算直線位置用它正在用的那份設定（預覽孿生試穿中＝試穿的）；
-- fdb：要寫進去的那份 frame 表（存檔），不給就是 uf.db.frame
function ns.SeedFreeSlots(uf, fdb)
    fdb = fdb or uf.db.frame
    if type(fdb.slots) ~= "table" then fdb.slots = {} end
    local s = ns.FrameScale(uf.db.frame)
    local cdb = ns.StackCompanionDB(uf)
    for idx = 2, FREE_SLOTS do
        if type(fdb.slots[idx - 1]) ~= "table" then
            local x, y = LineXY(uf.db, cdb, idx, s)
            -- 不取整數：步距乘過縮放可以是半格（61 × 50%），取整數的話打開的當下那幾格會跳一下。拖過之後才是整數
            fdb.slots[idx - 1] = { x = x, y = y }
        end
    end
end

-- 多格單位的這一格拖曳要寫回哪張表（nil ＝ 這一格不能拖）。fdb ＝ 要寫的那份 frame 表（存檔）
--   第 1 格              照 ns.DragDB（錨定中寫 anchor、不然寫 frame）；拖了整組跟著走
--   第 2 格起            只有自由排列（而且沒有整組錨定在別人身上）才能拖，寫那一格自己的 { x, y }
-- 自由排列時先補齊四格（理由見上）。那一格的表沒有 point／relPoint ⇒ 記在 ns.SlotOwner，ns.AttachDrag 貼畫面時查它
ns.SlotOwner = setmetatable({}, { __mode = "k" })
function ns.StackDragDB(uf, fdb)
    if not fdb then return nil end
    local idx = uf.stackIndex or 1
    local free = fdb.freeLayout and not ns.AnchorHost(uf, fdb.anchor)
    if free then ns.SeedFreeSlots(uf, fdb) end
    if idx <= 1 then return ns.DragDB(uf, fdb) end
    if not free then return nil end
    local sl = fdb.slots[idx - 1]
    ns.SlotOwner[sl] = fdb
    return sl
end

function ns.FramePlacement(uf, idx)
    local fdb = uf.db.frame
    -- 整框縮放：設定值是百分比（全域 × 個別，見 ns.FrameScale），w/h/元件座標全部維持
    -- 「未縮放」的語意，放大縮小交給 SetScale ⇒ 調縮放不會動到任何一個既有數字。
    local s = ns.FrameScale(fdb)
    local x, y = LineXY(uf.db, ns.StackCompanionDB(uf), idx, s)
    -- 自由排列：這一格有自己的座標就用它（沒寫過的退回上面的直線位置）
    local sl = ns.FreeSlot(fdb, idx)
    if sl then x, y = tonumber(sl.x) or x, tonumber(sl.y) or y end
    -- 單位框自己也要對齊實體像素：它沒對齊的話，底下所有元件再怎麼對齊都白搭。
    --
    -- ⚠ 不能直接 CENTER 對 CENTER 再 P.Scale 偏移量：P.Scale 只會把「長度」湊成整數
    -- 實體像素，管不到起算點。UIParent 的中心本身就可能落在半個像素上，框寬又是奇數
    -- 像素時左右邊緣還會各再偏半格 → 邊緣糊掉。
    -- 改成從 UIParent 的 BOTTOMLEFT 起算：那是螢幕原點 (0,0)，保證在像素邊界上，
    -- 把左下角座標對齊之後，寬高又都是整數像素 ⇒ 四邊全部落在邊界。
    -- 設定值語意不變（仍是「框中心相對畫面中心的偏移」），只是換算後再錨定。
    --
    -- 縮放之後還要多注意兩件事：
    --   * 尺寸是框自己的單位，要用**框自己的** effective scale 湊整數像素（見 SnapAt）
    --   * SetPoint 的位移量也是框自己的單位，會被 scale 乘一次 ⇒ 算好畫面上的
    --     位移之後要再除回去，否則 150% 的框會連位置一起被推到 1.5 倍遠。
    local eff = UIParent:GetEffectiveScale() * s
    local w, h = SnapAt(fdb.w or 100, eff), SnapAt(fdb.h or 30, eff)
    local pl = { s = s, w = w, h = h }
    -- 不錨定：框的 point 貼畫面的 relPoint 再位移 x/y（預設兩個 CENTER＝框中心相對畫面中心）。
    -- 照樣換算成左下角相對 UIParent 左下角（理由見上面那段），只是要算的那一點一般化了：
    --   左下 x ＝ 畫面寬 × FX(relPoint) ＋ x − 框寬 × FX(point)，y 同理
    local pw, ph = UIParent:GetWidth(), UIParent:GetHeight()
    local vw, vh = w * s, h * s          -- 畫面上（UIParent 單位）的實際大小
    local point, relPoint = ns.DB.ScreenPoints(fdb)
    local FX, FY = ns.DB.PointFX, ns.DB.PointFY
    pl.sx = ns.P.Scale(pw * FX(relPoint) + x - vw * FX(point)) / s
    pl.sy = ns.P.Scale(ph * FY(relPoint) + y - vh * FY(point)) / s
    -- 錨定在別的單位框上（見上面 frame.anchor 的說明）：貼得上去就不走畫面座標
    local a = fdb.anchor
    local host = ns.AnchorHost(uf, a, idx)
    if host then
        pl.host = host
        pl.point, pl.relPoint = ns.DB.AnchorPoints(a)
        pl.hx, pl.hy = AnchoredOffsets(uf, a.x, a.y)
    end
    return pl
end

function ns.ApplyFramePosition(uf)
    if InCombatLockdown() then return end   -- uf 是 protected frame（SetScale 也受保護）
    uf:SetScale(ns.FrameScale(uf.db.frame))
    local pl = ns.FramePlacement(uf, uf.stackIndex)
    uf:SetSize(pl.w, pl.h)
    local placed = false
    if pl.host then
        uf:ClearAllPoints()
        -- pcall：錨成一圈（宿主反過來依賴這個框）時 SetPoint 會拋錯，退回畫面座標（同 ns.SetAnchoredPoint）
        placed = pcall(uf.SetPoint, uf, pl.point, pl.host, pl.relPoint, pl.hx, pl.hy)
    end
    if not placed then
        uf:ClearAllPoints()
        uf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pl.sx, pl.sy)
    end
    uf:SetFrameStrata(ns.db.global.strata or "LOW")
    -- 「隱藏時仍可點擊」的墊底按鈕照抄這裡算出來的位置（沒開過選項就沒有這顆）
    if uf.visCatcher then ns.Visibility.PlaceCatcher(uf) end
    -- 隊伍裡的自己那格（與它的目標條）：位置的算式／設定可能變了 ⇒ 戰鬥中歸位的座標表下一幀重寫（Core/PartySelf.lua）
    if uf.selfSlot and not uf.isPreview and ns.PartySelf and ns.PartySelf.QueueSlotSync then
        ns.PartySelf.QueueSlotSync()
    end
end

------------------------------------------------------------
-- 淡出（超出距離 ＋ 脫戰）
--
-- 超出距離要輪詢（沒有「距離變了」的事件），掛在既有的 Metro 上不另開 ticker——
-- Metro.Bind 會跟著框架的可見度上下，框藏起來就不輪詢。脫戰淡出吃事件，不需要輪詢。
--
-- ⚠ 兩種淡出**不可以各自 SetAlpha**：後設的會蓋掉前設的（先設 0.45 再設 1 ⇒ 永遠不淡）。
-- 一律交給 ns.Visibility.ApplyAlpha 算完再設一次，它取兩者最低。
------------------------------------------------------------
function ns.ApplyFrameFade(uf)
    -- ⚠ key 用 baseUnit：進載具後 uf.unit 變 "vehicle"，這時若重跑 ApplySettings
    -- 會註冊 range_vehicle，而舊的 range_player 沒人 Unbind（Unbind 只認新 key）
    -- ⇒ 留一個孤兒項目在 metroEntries 裡繼續每 0.2 秒跑
    -- ⚠ 再用框鍵（frameKey）不用 token：隊伍裡自己那格的目標條畫的也是 target，用 token 會跟真正的目標框
    --   搶同一個 Metro 項目（後綁的蓋掉先綁的，另一個框的淡出就停了）。一般框的 frameKey 就是 token，鍵不變
    local key = "range_" .. (uf.frameKey or uf.baseUnit or uf.unit)
    -- 玩家框永遠在距離內（設定頁也不給這個選項），舊存檔勾過的 true 在這裡失效，免得白輪詢
    if uf.isPreview or not uf.db.frame.fadeOutOfRange or (uf.baseUnit or uf.unit) == "player" then
        ns.Metro.Unbind(uf, key)
    else
        -- ⚠ Metro.Bind 跟的是 IsShown，被顯示條件閘框藏起來的框（IsShown 真、IsVisible 假）
        --   照樣在輪詢。最明顯的是隊伍框進團隊：party1-4 仍然存在、unit watch 照顯示，
        --   只是被「只在小隊」藏住 ⇒ 整場團隊四格白輪詢。藏著就不算，閘框重新顯示時
        --   OnGateShown 會補套一次透明度（Core/Visibility.lua）。
        uf.rangeFn = uf.rangeFn or function()
            if uf:IsVisible() then
                ns.Visibility.ApplyAlpha(uf)
                -- 走遠到看不見／走回來沒有事件，光環的身分閘借這一輪重判（Elements/Auras.lua）
                if uf.auraGates and ns.AuraGateRefresh then ns.AuraGateRefresh(uf) end
            end
        end
        -- ⚠ 距離沒有事件可訂閱（WoW 不發「距離變了」），只能輪詢 ⇒ **間隔就是延遲**。
        -- 0.3 秒時肉眼看得出遮罩／淡出慢半拍（實測回報）。收到 0.15：
        -- 探針是 IsSpellInRange 這種便宜的 C 呼叫，而且只掛在「有開淡出且正在顯示」
        -- 的框上（Metro.Bind 跟著可見度上下），成本可以接受。
        -- ⚠ Core/Range.lua 的快取 TTL 必須比這個短，否則等於沒收緊。
        ns.Metro.Bind(uf, key, 0.15, uf.rangeFn)
    end
    -- 不管有沒有掛輪詢都要套一次：關掉淡出時要把 alpha 還原，不然會卡在半透明
    uf.appliedAlpha = nil       -- 設定可能剛改過 oorAlpha／oocAlpha，強迫重設
    ns.Visibility.ApplyAlpha(uf)
end

------------------------------------------------------------
-- 滑鼠移過高亮
--
-- 一圈細邊框，層級要壓過光環容器的 holder（12），不然滑到有光環的框上時高亮會被
-- 光環蓋掉一角。EnableMouse(false)：它蓋在框上，吃到滑鼠就會把單位框的點擊擋掉。
------------------------------------------------------------
-- 三種「框住整個框」的提示都畫在視覺框體（血條＋能量條）的**外面**（2026-12-01 定案）：
--   * 滑鼠高亮、選取邊框：細線，從框體邊緣往外長自己的粗細（ns.PlaceOutsideBody）。
--   * 驅散類型：框外的光暈（Elements/DispelHighlight.lua），層級壓到最底，誰都可以疊在它前面。
-- 這樣三者都跟框體內的東西不重疊 ⇒ 施法條可以回到覆蓋層、用層級把底下的名字與血量數字
-- 蓋住，邊框與光暈在唱法時照樣完整。（10-18 到 12-01 之間是反過來：邊框畫在框體內、
-- 施法條只好留在邊框底下，蓋到的文字改成整個透明，玩家看到的是「字直接消失」。）
--
-- 細線的層級高過使用者能調的上限（條的層級滑桿是 0-15）與光環按鈕最高的文字層
-- （holder 12 → 容器 13 → 按鈕 14 → 文字 17）：框外靠得很近的光環列不會壓到線。
--
-- 覆蓋層：文字／施法條／觀察按鈕／小圖示**一律墊在細線之上**（使用者定案 2026-10-18：
-- 選取邊框、滑鼠高亮都不准壓到文字與觀察鈕）。這幾個元件設定裡的 level 是覆蓋層
-- **內部**的相對順序（文字 10／11 < 施法條 12（子框到 16）< 觀察鈕 17 < 小圖示 21），
-- 實際 frame level 一律經 ns.OverlayLevel 加上 OVERLAY_LEVEL_BASE —— 設定值不動、設定檔不用遷移。
-- 施法條在文字之上 ⇒ 唱法時字墊在施法條半透明的底色下面（透出約兩成），就是「被蓋住」。
local HIGHLIGHT_LEVEL = 19
-- 非方形頭像（圓形／斜切／盾形）要疊在細線上面（Elements/Portrait.lua），讀這個數
ns.HIGHLIGHT_LEVEL = HIGHLIGHT_LEVEL
-- 驅散光暈（holder 在它下面一層）。在框體外、只有底板與墨跡（level 0，Core/Ink.lua）在它底下；
-- 框體內的條跟它不重疊，所以多低都不會被條擋到
ns.DISPEL_HIGHLIGHT_LEVEL = 2
-- ⚠ 21 是寫死的：設定檔裡的覆蓋層 level 都是相對它存的，改了等於整層重排
ns.OVERLAY_LEVEL_BASE = 21
function ns.OverlayLevel(level)
    return ns.OVERLAY_LEVEL_BASE + (level or 0)
end

------------------------------------------------------------
-- 高亮貼的是「視覺框體」，不是框架矩形
--
-- 這兩個常常不一樣，貼框架的話邊線會落在空的地方。首領框最明顯：框是 220×32，
-- 但血條與能量條都從 x = 36 起（左邊那 36 是留給 3D 頭像與團標的空白）⇒ 左邊憑空
-- 多一條直線；而框底 -32 落在施法條（-22..-36）中間 ⇒ 底線從施法條上橫劃過去。
-- 玩家／目標框則是反過來：魔力條刻意往側邊與下方各露 8（見 notes 的「視覺框體」），
-- 那一截整個被框在高亮外面。
--
-- **收血條與能量條**，再加上**正在顯示、而且跟框體相連**的魔力小條與資源條（掛在框下方、玩家框才有，
-- 見 Elements/ClassPower.lua）。前兩條是「框顯示著就一定看得到」的部分；後兩條會隨專精／型態／
-- 主資源出現或消失，所以照它們**現在**顯不顯示來收，變了由 ns.RefreshBodyBounds 重貼
-- （使用者定案 2026-12-01：元素薩的魔力小條貼在能量條下面，光暈與滑鼠框要把它一起框進來；
-- 不收的話它層級比光暈高，光暈底邊整條被它蓋掉）。
-- 「相連」＝跟目前的框體縫 ≤ BELOW_JOIN_GAP，一條一條接（能量條 → 魔力小條 → 資源條）：
-- 增強薩沒有魔力小條，氣旋武器的資源條離能量條 6 ⇒ 是另一塊、不收（光暈 6 剛好落在那段縫裡）；
-- 元素薩的魔力小條壓著能量條底 2 ⇒ 收，它下面隔 2 的資源條也接得上。開了底板就再把框架矩形收進來（見下）。
-- 其餘元件都不收，各有各的理由：
--   * 施法條**沒在唱法時是隱藏的**（見 Elements/Castbar.lua）。把它保留的位置收進來，
--     九成時間高亮底下就多出一條空的長條，反而變鬆。首領框的施法條在能量條下方
--     留 2px 縫（y = -25），剛好放得下往外長的 2px 選取邊框；施法條在覆蓋層、比細線高，
--     縫不夠的話唱法時會把白框底線吃掉一截（v21 從 -22 挪到 -24、v31 再挪到 -25）。
--     （順帶一提，專注／目標的目標的施法條本來就在**框外上方**、寵物與專注的目標那條
--     甚至比框還寬 —— 收進來會鬆掉一大塊。）
--   * 頭像**只收有外框、而且跟條相接的**（掛牌、橫幅、頭像方塊：整塊疊在條的正上方，跟條是同一塊；
--     使用者 2026-12-01 指定掛牌與橫幅要框進來）。頭像卡／徽章／對戰的頭像在條旁邊隔 2，是另一塊；
--     沒外框的是浮在框上的模型（經典首領框的頭像整個在框上方 50），都不收。
--     掛牌／橫幅的施法條剛好蓋住頭像＋條，收進來之後它在框體內，唱法時細線不會被吃掉。
--     **圓形頭像一律不收**（就算玩家打開外框）：圓形頭像跟條之間隔著圓相，不是同一塊
--     （水墨四款，使用者指定光暈與滑鼠框只框條；圓相與框後面的墨跡也都是畫、不是框體）。
--     **斜切頭像同理不收**（斜切樣式：頭像與條之間隔著速度線，外框是斜的、貼不上矩形的細線）——只收方形的。
--     **盾形頭像**（紋章）也不收：下半是弧線收尖，貼不上矩形的細線。
--     框的裝飾（frame.decor，速度線、像素愛心）也是畫，不收。
--     新粗獷的頭像（粗外框、border ＝ false）跟條隔 9、像素的頭像整個在面板裡（面板本來就收），都不另外收。
--   * 條的粗外框（outline，新粗獷）算條的一部分：條的矩形每邊外擴 outline 再比；條的硬陰影是畫，不收。
--   * 文字只收**有底板（entry.box）、跟條等高、而且排在條旁邊**的（名冊的名字塊；使用者 2026-12-01 指定）。
--     「旁邊」＝跟條（＋頭像）左右重疊不超過 2。疊在條上、只凸出一點點的小牌不收（掛牌的「%」牌：
--     收了整個框往外撐 4，那一側的光暈跟條之間空一條，實機回報）；從條上方凸出去的名牌（掛牌、
--     名牌標籤）也不收，收了整個框會被撐高一截。
--   * 文字的 FontString 矩形跟字面對不起來（首領名字 18pt 塞在 14 高的框裡），
--     拿它當邊界一樣會從字上劃過。
--   * 光環、團標、召喚物本來就**故意**突出框體。
------------------------------------------------------------
local BODY_ELEMENTS = { "hpbar", "mpbar" }

-- 掛在框下方的兩條：TOPLEFT 錨在框的 BOTTOMLEFT，位置算法跟 Elements/ClassPower.lua 的
-- Build／ns.PlaceClassPower／Relayout 同一套（ns.FollowSpan）。照設定值算、不讀 frame 的幾何：
-- 框可能錨在別的框上，幾何讀起來不一定是明文。回傳框內座標（頂 0、往下為負），不顯示就 nil
-- 魔力小條的位置與大小照 ns.ManaBarLayout（雙胞胎的外框算條的一部分，同上面的血條／能量條往外撐）；
-- 第五個回傳是相連門檻：魔力小條是雙胞胎、隔著樣式的縫時 ＝ 那個縫；資源條替有硬陰影的魔力小條讓開時多算陰影那段。
-- 純設定運算（離線出圖也叫這支）：rows ＝ 資源條列數（0 ＝ 沒有資源），reserved ＝ ns.ManaReserved 的結果
local BELOW_ELEMENTS = { "manabar", "classpower" }      -- 順序＝由上往下接
function ns.BelowRect(udb, name, rows, reserved)
    local e = udb.elements and udb.elements[name]
    if type(e) ~= "table" or e.enabled == false then return nil end
    local fh = tonumber(udb.frame.h) or 0
    if name == "manabar" then
        local L = ns.ManaBarLayout(udb)
        local o, top = L.outline, -fh + L.top
        return L.x - o, top + o, L.x + L.w + o, top - L.h - o, L.join
    end
    local n = rows or 0
    if n <= 0 then return nil end
    local fx, fw, fb = ns.FollowSpan(udb, e.follow)
    local shift, L = ShiftFor(udb, e.follow, reserved)
    local x = fx or tonumber(e.x) or 0
    local top = -fh + (tonumber(e.y) or 0) + (fb or 0) - shift
    local w = fw or tonumber(e.totalw) or 200
    local h = n * (tonumber(e.h) or 6) + (n - 1) * (tonumber(e.rowSpacing) or 2)
    return x, top, x + w, top - h, BELOW_JOIN_GAP + (L and L.pad or 0)
end
local function BelowBarRect(uf, name)
    local f = uf.elements and uf.elements[name]
    if not (f and f:IsShown()) then return nil end
    -- 資源條的列數是 Relayout 記的；0 列＝這個專精／型態沒有資源
    return ns.BelowRect(uf.db, name, name == "classpower" and (f.rowCount or 0) or nil, ns.ManaReserved(uf))
end

local function BodyBounds(uf)
    local l, t, r, b
    for _, name in ipairs(BODY_ELEMENTS) do
        local e = uf.db.elements and uf.db.elements[name]
        if e and e.enabled ~= false then
            -- 元件座標語意：TOPLEFT 對框架 TOPLEFT，往下為負（見 ApplyElementBase）。
            -- 粗外框（outline，新粗獷，Core/Shapes.lua）畫在條的矩形外面、是條的一部分 ⇒ 框體每邊跟著外擴，
            -- 細線與光暈貼在黑框外面、不壓在黑框上。硬陰影是畫，不收。沒設＝0（照舊）
            local o = math.max(0, tonumber(e.outline) or 0)
            local x1, y1 = (e.x or 0) - o, (e.y or 0) + o
            local x2, y2 = (e.x or 0) + (e.w or 0) + o, (e.y or 0) - (e.h or 0) - o
            if not l or x1 < l then l = x1 end
            if not t or y1 > t then t = y1 end
            if not r or x2 > r then r = x2 end
            if not b or y2 < b then b = y2 end
        end
    end
    -- 兩條都關掉就退回框架矩形，至少還有東西可以貼
    if not l then l, t, r, b = 0, 0, uf.db.frame.w or 0, -(uf.db.frame.h or 0) end
    -- 有外框、貼著條的頭像（矩形相交或共用邊；理由見上面）。只收方形（圓形、斜切、盾形不收，同上）
    local p = uf.db.elements and uf.db.elements.portrait
    if type(p) == "table" and p.enabled ~= false and p.border == true and (p.shape or "square") == "square" then
        local x1, y1 = p.x or 0, p.y or 0
        local x2, y2 = x1 + (p.w or 0), y1 - (p.h or 0)
        if x1 <= r and l <= x2 and y2 <= t and b <= y1 then
            if x1 < l then l = x1 end
            if y1 > t then t = y1 end
            if x2 > r then r = x2 end
            if y2 < b then b = y2 end
        end
    end
    -- 有底板、跟條等高而且排在條旁邊的文字塊（理由見上面）。比的是條（＋頭像）的範圍，不是一路擴大後的
    local els = uf.db.elements
    if type(els) == "table" and ns.TEXT_LISTS and ns.TextListDB then
        local bl, bt, br, bb = l, t, r, b
        for _, list in ipairs(ns.TEXT_LISTS) do
            local texts, bar = ns.TextListDB(els, list)
            if type(texts) == "table" and not (bar and bar.enabled == false) then
                -- 條的文字座標相對條 ⇒ 加回條的 x/y 換成框座標
                local ox, oy = 0, 0
                if bar then ox, oy = bar.x or 0, bar.y or 0 end
                for _, tx in ipairs(texts) do
                    if type(tx) == "table" and tx.box and tx.enabled ~= false then
                        local x1, y1 = ox + (tx.x or 0), oy + (tx.y or 0)
                        local x2, y2 = x1 + (tx.w or 0), y1 - (tx.h or 0)
                        local fullHeight = math.abs(y1 - bt) <= 1 and math.abs(y2 - bb) <= 1
                        local overlap = math.min(x2, br) - math.max(x1, bl)     -- 負的＝中間有縫
                        if fullHeight and overlap >= 0 and overlap <= 2 then
                            if x1 < l then l = x1 end
                            if x2 > r then r = x2 end
                        end
                    end
                end
            end
        end
    end
    -- 開了底板（frame.panel，鋪滿框架矩形、自己有一圈職業色邊）⇒ 底板就是看得到的框，
    -- 一起收進來：細線與光暈貼在底板外面，而不是夾在底板裡、條的旁邊。
    -- 這幾款樣式（底板、儀表）的施法條剛好等於框架矩形，收進來之後它整條在框體內，
    -- 唱法時不會把細線吃掉（v31 一起看過的，2026-12-01）。
    -- ⚠ 要排在下面「相連」判斷之前：魔力小條掛在底板下方 2，跟條本身隔了底板的內距
    if uf.db.frame.panel then
        local fw, fh = uf.db.frame.w or 0, uf.db.frame.h or 0
        if 0 < l then l = 0 end
        if 0 > t then t = 0 end
        if fw > r then r = fw end
        if -fh < b then b = -fh end
    end
    for _, name in ipairs(BELOW_ELEMENTS) do
        local x1, y1, x2, y2, join = BelowBarRect(uf, name)
        if x1 then
            -- 跟目前的框體之間的縫（重疊時是 0）：水平、垂直各算一次取大的
            local dx = math.max(l - x2, x1 - r, 0)
            local dy = math.max(y2 - t, b - y1, 0)
            if math.max(dx, dy) <= (join or BELOW_JOIN_GAP) then
                if x1 < l then l = x1 end
                if y1 > t then t = y1 end
                if x2 > r then r = x2 end
                if y2 < b then b = y2 end
            end
        end
    end
    return l, t, r, b
end
-- 驅散光暈也貼同一個視覺框體（光暈畫在它外面一圈）
ns.BodyBounds = BodyBounds

-- 把 f 擺成「框體往外撐 edge」的矩形：backdrop 的邊（edgeSize ＝ edge）就整條落在框體外面，
-- 內緣貼齊條的外緣。edge 要跟 SetBackdrop 的 edgeSize 是同一個值（Media.BorderInset 換算後的）。
-- 記在 f.edge，視覺框體變了（ns.RefreshBodyBounds）照同一個值重貼。
function ns.PlaceOutsideBody(f, uf, edge)
    local l, t, r, b = BodyBounds(uf)
    edge = edge or 0
    f.edge = edge
    uf.bodyKey = nil        -- 有人照新的框體重貼過了：下一次 RefreshBodyBounds 不准拿舊 key 早退
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", uf, "TOPLEFT", Scale(l) - edge, Scale(t) + edge)
    f:SetPoint("BOTTOMRIGHT", uf, "TOPLEFT", Scale(r) + edge, Scale(b) - edge)
end

-- 視覺框體變了（魔力小條／資源條出現或消失）：細線與驅散光暈重貼。
-- 呼叫點：Elements/ClassPower.lua 兩條的 OnShow／OnHide 與資源條列數變化。值沒變就不動。
-- 細線是我們自己的普通 frame，戰鬥中照貼；驅散光暈的 holder 底下有受保護的容器，
-- 戰鬥中受保護就延到脫戰（Elements/DispelHighlight.lua 的 DH.Reposition）。
function ns.RefreshBodyBounds(uf)
    if not (uf and uf.db and uf.db.frame) then return end
    local l, t, r, b = BodyBounds(uf)
    local key = l .. "," .. t .. "," .. r .. "," .. b
    if uf.bodyKey == key then return end
    if uf.highlight and uf.highlight.edge then ns.PlaceOutsideBody(uf.highlight, uf, uf.highlight.edge) end
    if uf.targetHL and uf.targetHL.edge then ns.PlaceOutsideBody(uf.targetHL, uf, uf.targetHL.edge) end
    if ns.DispelHighlight and ns.DispelHighlight.Reposition then ns.DispelHighlight.Reposition(uf) end
    uf.bodyKey = key        -- 最後才記：上面的重貼會把它清掉
end

-- 自己的職業色（HUD 皮的那圈邊）。player token 不受 12.1 身分限制
local accent
function ns.AccentColor()
    if not accent then
        local c = ns.playerClass and C_ClassColor and C_ClassColor.GetClassColor(ns.playerClass)
        accent = c and { r = c.r, g = c.g, b = c.b, a = 1 } or { r = 1, g = 1, b = 1, a = 1 }
    end
    return accent
end

-- 框的底板（frame.panel，預設關）：整個框矩形鋪半透明黑底＋1px 自己職業色的邊，就是套組的 HUD 皮。
-- 層級 0：在所有元件底下（元件層級從 0 起，開底板的樣式要把能量條墊到 2，見 Core/Styles/Layout.lua 的面板）
-- frame.panelStyle（預設 "hud"＝上面那種）："pixel" ＝ 像素面板（Core/Shapes.lua 的 PixelFrame：缺角黑框＋深紫內填＋斜面，
--   粗細 frame.panelPixel 版面單位，內填的 alpha 照 panelAlpha）；"neon" ＝ 霓虹面板（Core/Shapes.lua 的 NeonPanel：
--   兩個角切角（frame.panelChamfer，panelFlip ＝ 右上＋左下）的深色內填＋掃描線＋單位色外框＋框外光暈）。
--   切換時把其他款的東西藏起來（霓虹的外框與光暈一併從單位色拿掉）
function ns.ApplyPanel(uf)
    local fdb = uf.db.frame
    if not fdb.panel then
        if uf.panel then
            uf.panel:Hide()
            if uf.panel.neonArt and ns.Shapes then ns.Shapes.ClearNeonPanel(uf.panel.neonArt, uf) end
        end
        return
    end
    local p = uf.panel
    if not p then
        p = CreateFrame("Frame", nil, uf, "BackdropTemplate")
        p:SetAllPoints(uf)
        p:EnableMouse(false)
        p.bg = Media.NoSnap(p:CreateTexture(nil, "BACKGROUND"))
        p.bg:SetAllPoints(p)
        uf.panel = p
    end
    p:SetFrameLevel(0)
    local alpha = tonumber(fdb.panelAlpha) or 0.6
    local style = ns.Shapes and fdb.panelStyle or "hud"
    if style ~= "pixel" and p.pixelArt then ns.Shapes.HidePixelFrame(p.pixelArt) end
    if style ~= "neon" and p.neonArt then ns.Shapes.ClearNeonPanel(p.neonArt, uf) end
    if style == "pixel" then
        p:SetBackdrop(nil)
        p.bg:Hide()
        p.pixelArt = p.pixelArt or {}
        local c = ns.Shapes.PIXEL_FILL
        ns.Shapes.PixelFrame(p.pixelArt, p, p, { p = Scale(tonumber(fdb.panelPixel) or 2), out = 0,
                                                 fill = { r = c.r, g = c.g, b = c.b, a = alpha } })
    elseif style == "neon" then
        p:SetBackdrop(nil)
        p.bg:Hide()
        p.neonArt = p.neonArt or {}
        ns.Shapes.NeonPanel(p.neonArt, p, uf, {
            c = Scale(tonumber(fdb.panelChamfer) or 6), t = Media.BorderInset(), flip = fdb.panelFlip == true,
            alpha = alpha, w = Scale(fdb.w or 0), h = Scale(fdb.h or 0),
        })
    else
        p.bg:SetColorTexture(0, 0, 0, alpha)
        p.bg:Show()
        Media.ApplyBorder(p, ns.AccentColor())
    end
    p:Show()
end

function ns.ApplyHighlight(uf)
    local on = uf.db.frame.highlight ~= false
    uf.highlightOn = on
    if not on then
        if uf.highlight then uf.highlight:Hide() end
        return
    end
    local hl = uf.highlight
    if not hl then
        hl = CreateFrame("Frame", nil, uf, "BackdropTemplate")
        hl:SetFrameLevel(HIGHLIGHT_LEVEL)
        hl:EnableMouse(false)
        uf.highlight = hl
    end
    -- ⚠ 錨點每次都要重下，不能只在建立時做一次：改了任何一條 bar 的位置／尺寸，
    -- 視覺框體就跟著變了。線畫在框體外面（見 HIGHLIGHT_LEVEL 上面那段）
    local g = ns.db.global
    local edge = Media.BorderInset(g.highlightSize or 1)
    ns.PlaceOutsideBody(hl, uf, edge)
    local c = g.highlightColor or { r = 1, g = 1, b = 1, a = 0.7 }
    hl:SetBackdrop({ edgeFile = Media.WHITE8X8, edgeSize = edge })
    Media.NoSnapBackdrop(hl)
    hl:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 0.7)
    hl:Hide()      -- 顯示與否由 OnEnter/OnLeave 決定
end

------------------------------------------------------------
-- 選中目標的邊框（開關在每單位的 frame.targetHighlight，預設只有首領框開）
--
-- 跟滑鼠高亮貼同一個視覺框體（血條＋能量條），預設白色、粗一格，滑鼠移過的細框
-- 疊在上面也分得出「我現在選的是哪隻」。打首領切目標時要一眼看出來。
--
-- ⚠ 「這個框是不是我的目標」**不能 if**：UnitIsUnit 對身分受限的單位回秘密布林
-- （見 notes 的 wow-121-unit-api-secrets）。框一律 Show，alpha 交給
-- SetAlphaFromBoolean 由 C 端決定 —— 不用分明文／秘密兩條路，也不會 fail-open
-- 整排全亮。
------------------------------------------------------------
function ns.UpdateTargetHighlight(uf)
    local th = uf.targetHL
    if not (th and uf.targetHLOn) then return end
    if uf.isPreview then
        -- 預覽：第一格當示意（假資料，沒有真的目標可問）
        th:SetAlpha((uf.stackIndex or 1) == 1 and 1 or 0)
        return
    end
    local same = UnitIsUnit(uf.unit, "target")
    if th.SetAlphaFromBoolean then
        th:SetAlphaFromBoolean(same, 1, 0)
    else
        th:SetAlpha((not ns.IsSecret(same) and same) and 1 or 0)
    end
end

function ns.ApplyTargetHighlight(uf)
    local on = uf.db.frame.targetHighlight == true and uf.baseUnit ~= "target"
    uf.targetHLOn = on
    if not on then
        if uf.targetHL then uf.targetHL:Hide() end
        return
    end
    local th = uf.targetHL
    if not th then
        th = CreateFrame("Frame", nil, uf, "BackdropTemplate")
        th:SetFrameLevel(HIGHLIGHT_LEVEL)
        th:EnableMouse(false)
        uf.targetHL = th
    end
    local g = ns.db.global
    local edge = Media.BorderInset(g.targetHighlightSize or 2)
    ns.PlaceOutsideBody(th, uf, edge)
    local c = g.targetHighlightColor or { r = 1, g = 1, b = 1, a = 1 }
    th:SetBackdrop({ edgeFile = Media.WHITE8X8, edgeSize = edge })
    Media.NoSnapBackdrop(th)
    th:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
    th:Show()
    ns.UpdateTargetHighlight(uf)
end

-- 換目標：事件經 ns.Events 的佇列派送，已經脫離按鍵的 secure 堆疊（見 Core/Events.lua）
ns.Events.Register("PLAYER_TARGET_CHANGED", "target_highlight", function()
    for _, uf in pairs(ns.frames) do
        if uf.targetHLOn then ns.UpdateTargetHighlight(uf) end
    end
end)

------------------------------------------------------------
-- 滑鼠感應範圍擴大到整個視覺框體（只給首領框）
--
-- 首領框的框架矩形只有 220×32（兩條 bar ＋ 施法條上半），名字與 3D 頭像都畫在
-- 框**上方**，游標停在頭像或名字上時既不亮高亮、也點不到。把 hit rect 往外撐到
-- 「頭像／血條／能量條／施法條／文字」的聯集，整塊看起來是首領框的地方都能
-- 滑鼠移過高亮、點擊選取。
--
-- 光環刻意不收：光環按鈕自己吃滑鼠（提示），收進來也輪不到 uf。
-- ⚠ SetHitRectInsets 對 protected frame 戰鬥中被擋；呼叫點（spawn／ApplySettings）
--   本來就保證不在戰鬥，這裡再閘一次。
------------------------------------------------------------
local HIT_EXPAND_UNITS = { boss = true }
local HIT_ELEMENTS = { "portrait", "hpbar", "mpbar", "castbar" }

function ns.ApplyHitArea(uf)
    if uf.isPreview or not HIT_EXPAND_UNITS[uf.unitKey] then return end
    if InCombatLockdown() then return end
    local fw, fh = uf.db.frame.w or 0, uf.db.frame.h or 0
    local l, t, r, b = 0, 0, fw, -fh
    -- ox/oy：條的文字座標相對條（見 Elements/Texts.lua），加回條的 x/y 換成框座標
    local function add(e, ox, oy)
        if type(e) ~= "table" or e.enabled == false then return end
        local x1, y1 = (ox or 0) + (e.x or 0), (oy or 0) + (e.y or 0)
        local x2, y2 = x1 + (e.w or 0), y1 - (e.h or 0)
        if x1 < l then l = x1 end
        if y1 > t then t = y1 end
        if x2 > r then r = x2 end
        if y2 < b then b = y2 end
    end
    local els = uf.db.elements or {}
    for _, name in ipairs(HIT_ELEMENTS) do add(els[name]) end
    for _, list in ipairs(ns.TEXT_LISTS) do
        local texts, bar = ns.TextListDB(els, list)
        -- 條停用時它的文字整個藏著，不算進感應範圍
        if texts and not (bar and bar.enabled == false) then
            local ox, oy = 0, 0
            if bar then ox, oy = bar.x or 0, bar.y or 0 end
            for _, e in ipairs(texts) do add(e, ox, oy) end
        end
    end
    uf:SetHitRectInsets(Scale(l), Scale(fw - r), Scale(-t), Scale(fh + b))
end

------------------------------------------------------------
-- 建構元件（冪等；設定變更後整組重跑）
------------------------------------------------------------
function ns.BuildElements(uf)
    -- 框的底板跟著元件一起重畫（真實框與預覽孿生都走這裡）；炸了不擋元件
    xpcall(ns.ApplyPanel, ns.ReportError, uf)
    -- 框後面的墨跡（Core/Ink.lua）同上
    xpcall(ns.ApplyInk, ns.ReportError, uf)
    -- 框的裝飾（frame.decor，斜切樣式的速度線，Core/Shapes.lua）同上。unit 色等下面血條上色時才跟上
    xpcall(ns.ApplyDecor, ns.ReportError, uf)
    for _, def in ipairs(ns.ElementOrder) do
        local edb = uf.db.elements and uf.db.elements[def.name]
        if edb then
            if edb.enabled ~= false then
                -- 逐一隔離：一個元件 build 炸掉，其他元件照常建
                xpcall(def.build, ns.ReportError, uf, edb)
            elseif uf.elements[def.name] then
                -- disable 也要隔離：跟上面的 build 同一個迴圈，一支拋錯會讓後面的
                -- 元件整批不重建（而它們的設定已經被判定為「要停用」）
                if def.disable then xpcall(def.disable, ns.ReportError, uf) end
                uf.elements[def.name]:Hide()
            end
        elseif uf.elements[def.name] then
            -- 設定表裡整個沒有這個元件、框上卻已經建過：設定表被整張換掉了（套用／復原樣式，
            -- Core/Styles/Assemble.lua 的 Styles.Build —— 專注目標的頭像卡借了一個頭像元件，換回經典時那一欄消失）。
            -- 跟停用同一條路收掉；Refresh 的派發看不到 edb 也不會再更新它
            if def.disable then xpcall(def.disable, ns.ReportError, uf) end
            uf.elements[def.name]:Hide()
        end
    end
end

------------------------------------------------------------
-- Spawn
------------------------------------------------------------
------------------------------------------------------------
-- 右鍵選單：交給暴雪的安全動作 "togglemenu"，經一顆隱藏代理鈕轉送
--
-- ⚠⚠ **不要自己開整份選單，已試過兩次都失敗。**
-- 自己算出選單類型再呼叫 UnitPopup_OpenMenu 會開出正確的選單，但整份選單帶著
-- 我們的 taint ⇒ 保護項目（設為專注目標 FocusUnit…）按下去跳「嘗試進行 Blizzard UI
-- 專屬動作，遭到封鎖」的強制彈窗，還會建議玩家關掉插件；包 securecallfunction
-- 也救不回來（2026-08-26 實測）。安全開啟是保護項目能動的唯一路。
--
-- ⚠ 暴雪那支安全動作有個引擎端缺陷：它靠
--     UnitIsUnit(unit, "player") / "vehicle" / "pet" → … → UnitIsPlayer(unit)
-- 決定選單種類，而 12.1 的 UnitIsUnit 對**身分受限**的單位回秘密布林（受限＝
-- 不是你控制的、也不在你隊伍／團隊裡；離線／不同區的隊友資料沒串流過來也算），
-- 判斷在走到「這是玩家」之前就被前面某一條吃掉 —— 症狀是跳出寵物選單。
-- 這改不了，只能事後補救（見下面的後掛勾）。
------------------------------------------------------------
local PET_MENUS = { PET = true, OTHERPET = true, OTHERBATTLEPET = true }

-- 會被誤判的 token。刻意用白名單：寵物家族的 token（pet / partypetN / raidpetN）
-- 開寵物選單是對的，不能碰。
--
-- 為什麼剛好是這幾個：SECURE_ACTIONS.togglemenu 先拿 token 字串分類，比中就結束——
-- partyN / bossN / focus / arenaN 都在那一段早退出，**一次 UnitIsUnit 都不呼叫**。
-- 比不中的才會掉進 UnitIsUnit 鏈，而 TARGET 的判斷排在寵物家族**後面**，所以
-- target / targettarget / focustarget 是會被誤判的那幾個。
-- （focus 其實早退出、不會誤判，留著是防其他分類路徑。）
local MENU_FIX_TOKENS = {
    target = true, targettarget = true, focus = true, focustarget = true,
    -- pettarget／targettargettarget 跟 targettarget 同一類：指向不固定，字串分類
    -- 比不中就會掉進 UnitIsUnit 鏈被誤判。（"pet" 本身不在這裡——它開寵物選單是對的。）
    pettarget = true,
    targettargettarget = true,
}

-- 該重開哪一種選單。raidN / partyN 直接從 token 推；target 這類指向不固定的
-- token 用 GUID 對照隊伍名冊 —— 隊友／團友的 GUID 就算離線、不同區也讀得到。
-- 分 PARTY / RAID_PLAYER 而不是一律 PLAYER，差別就是「開除隊伍成員」那幾項
-- 在不在選單裡（實際回報的場景正是要踢離線隊友：PLAYER 選單根本沒有踢人項目，
-- 看起來就是「選單無法踢掉他」）。
local function MenuWhichFor(lu, guid)
    if lu:match("^raid%d+$") then return "RAID_PLAYER" end
    if lu:match("^party%d+$") then return "PARTY" end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if ns.Desecret(UnitGUID("raid" .. i)) == guid then return "RAID_PLAYER" end
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            if ns.Desecret(UnitGUID("party" .. i)) == guid then return "PARTY" end
        end
    end
    return "PLAYER"
end

------------------------------------------------------------
-- 重開的那份選單帶著 taint，有幾個項目**一定**壞，開著只會炸或污染：
--   設為專注目標／跟隨   保護函式，點了跳 FORBIDDEN（前一版實測）
--   標記目標圖示         子選單每顆勾選都比較 GetRaidTargetIndex —— 12.1 是秘密數字，
--                        tainted 執行一比就炸（LUA_WARNING UnitPopupSharedButtonMixins
--                        2489 ＋ fontString nil 連鎖，整片子選單壞掉、警告刷屏）；
--                        就算畫得出來，SetRaidTarget 也是保護函式
--   檢視房屋             tainted 跑 HouseListFrame:InitWithContextData 會把房屋清單
--                        污染到底：之後連安全選單開的「拜訪房屋」都被擋，直到重登
--   悄悄話             tainted 的 ChatFrameUtil.SendTell → ActivateChat 會在我們的堆疊上寫
--                        LAST_ACTIVE_CHAT_EDIT_BOX，之後按 R 回覆秘密名字就炸、一路髒到
--                        /reload（wow-121-chat-reply-secret-taint）；安全選單裡的那顆沒事
-- 全部灰掉。reopenUnit 閘保證只動我們重開的那一份，正常的安全選單一個不碰。
-- （ModifyMenu 的回呼是在 UnitPopup_OpenMenu **裡面**同步跑的，旗標包住呼叫就夠。）
------------------------------------------------------------
local reopenUnit

-- 「複製角色名稱」的替代品：CopyToClipboard 是**保護函式**（實測 FORBIDDEN，
-- 訊息就點名它），tainted 選單裡點暴雪那顆必被封鎖，名字給得再全也沒用。
-- 改開一個 Blizzard 風格的彈窗、名字反白 —— 剪貼簿我們寫不進去，
-- 但玩家自己 Ctrl+C 不受任何限制。
local COPY_POPUP = "MILIUIUF_COPY_NAME"
StaticPopupDialogs[COPY_POPUP] = {
    text = COPY_CHARACTER_NAME,
    button1 = OKAY,
    hasEditBox = true,
    editBoxWidth = 260,
    OnShow = function(self, data)
        -- 12.x 的 StaticPopup 欄位是大寫 EditBox（舊版小寫 editBox），兩個都認
        local eb = self.EditBox or self.editBox
        if not eb then return end
        eb:SetText(data or "")
        eb:HighlightText()
        eb:SetFocus()
    end,
    -- 唯讀：使用者一改就還原（跟共用層複製框同一套語意）
    EditBoxOnTextChanged = function(self)
        local data = self:GetParent().data
        if self:GetText() ~= (data or "") then
            self:SetText(data or "")
            self:HighlightText()
        end
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    EditBoxOnEnterPressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- 遞迴走訪：像「複製角色名稱」這種項目藏在「其他選項」**子選單**裡，
-- 只掃第一層根本碰不到它。
local function GreyBrokenItems(desc)
    for _, d in desc:EnumerateElementDescriptions() do
        if d.SetEnabled then
            local ok, text = pcall(MenuUtil.GetElementText, d)
            if ok and text and (text == SET_FOCUS or text == FOLLOW
                    or text == RAID_TARGET_ICON or text == UNIT_VIEW_HOUSES
                    or text == COPY_CHARACTER_NAME or text == WHISPER) then
                d:SetEnabled(false)
            end
        end
        if d.EnumerateElementDescriptions then
            GreyBrokenItems(d)
        end
    end
end

local function ModifyReopenedMenu(owner, rootDescription, contextData)
    if not reopenUnit then return end
    if not contextData or contextData.unit ~= reopenUnit then return end
    GreyBrokenItems(rootDescription)
    -- 名字讀得到才補我們自己的那顆（讀不到＝連給玩家 Ctrl+C 的內容都沒有）。
    -- 這份選單本來就是 tainted 的，加一般按鈕沒有額外代價。
    local name = contextData.name
    if name and rootDescription.CreateButton then
        rootDescription:CreateButton(COPY_CHARACTER_NAME, function()
            StaticPopup_Show(COPY_POPUP, nil, nil, name)
        end)
    end
end

local menuFixInstalled = false
local function InstallMenuClassifierFix()
    if menuFixInstalled or type(UnitPopup_OpenMenu) ~= "function" then return end
    menuFixInstalled = true

    -- 只註冊我們可能重開的三種（見 MenuWhichFor 的回傳值）
    if Menu and Menu.ModifyMenu and MenuUtil and MenuUtil.GetElementText then
        Menu.ModifyMenu("MENU_UNIT_PLAYER", ModifyReopenedMenu)
        Menu.ModifyMenu("MENU_UNIT_PARTY", ModifyReopenedMenu)
        Menu.ModifyMenu("MENU_UNIT_RAID_PLAYER", ModifyReopenedMenu)
    end

    -- 後掛勾補救：平常完全不介入（選單維持全安全），只有開出來的是寵物家族選單、
    -- 而那個單位的 GUID 又明明是 Player- 開頭時，才重開一次正確的。taint 只沾到
    -- 那一個本來就是錯的選單實例。
    -- ⚠ GUID 是秘密值就放棄（不同隊的路人多半如此）。救得回來的是「GUID 讀得到、
    --    但引擎那條 UnitIsUnit 鏈誤判」—— 離線／不同區的隊友正是這種。
    -- ⚠⚠ 重開一定要傳**全新的 context 表**：UnitPopup_OpenMenu 會就地把
    --    playerLocation/accountInfo 塞進去，而入口又斷言那些欄位是 nil ⇒
    --    重用第一次那張表會直接 assertion failed。
    local reopening = false
    hooksecurefunc("UnitPopup_OpenMenu", function(which, contextData)
        if reopening then return end
        if not PET_MENUS[which] then return end
        local unit = contextData and contextData.unit
        if type(unit) ~= "string" then return end
        local lu = unit:lower()
        -- ⚠ Cell 有自己的一份（Cell/RaidFrames/UnitPopupFix.lua，同一套邏輯），載入時會
        --   豎起 CellUnitPopupClassifierFix。兩份都救的話會各重開一次、開出兩層選單。
        --   這種掛勾**只看 token 不看是誰的框**，而兩邊用的是同一組 token（Cell 的
        --   Spotlight 框可以被指到 target/focus 那幾個），沒辦法按插件切一半，所以
        --   Cell 在就整組讓給它，Cell 不在才由我們接。
        if _G.CellUnitPopupClassifierFix then return end
        -- ⚠⚠ raidN / partyN 不是死碼，別清掉：**我們自己沒有團隊框**，隊伍框（party1-4）
        --   預設也關著，這兩條是為了別人的團隊／隊伍框（沒有 Cell 的安裝、或暴雪原生框）。
        --   raidN 在 SECURE_ACTIONS.togglemenu 沒有早退出分支，跟 target 一樣會走完整條
        --   UnitIsUnit 鏈而被誤判成寵物。（我們自己的 partyN 在字串分類那段就早退出了。）
        -- bossNtarget 跟 targettarget 同一類（指向不固定）。bossN **本身**不在裡面：
        -- 它在字串分類那段就早退出了，而且首領也不會是玩家。
        if not (MENU_FIX_TOKENS[lu] or lu:match("^raid%d+$") or lu:match("^party%d+$")
                or lu:match("^boss%dtarget$") or lu:match("^party%dtarget$")) then
            return
        end
        local guid = UnitGUID(unit)
        if ns.IsSecret(guid) then return end          -- 判不出來就不動
        if type(guid) ~= "string" or not guid:find("^Player%-") then return end
        -- 名字讀得到就放進 context：餵給我們自己補的那顆「複製角色名稱」
        -- （暴雪那顆在 tainted 選單裡點了必被封鎖，一律灰掉——見上面）。
        -- 隊友（含離線）的名字是明文；讀不到（秘密值）就不補、也不長我們那顆。
        local ctx = { unit = unit }
        local n, realm = (UnitNameUnmodified or UnitName)(unit)
        n = ns.Desecret(n)
        if n then
            realm = ns.Desecret(realm)
            ctx.name = (realm and realm ~= "" and (n .. "-" .. realm)) or n
        end
        -- 手把介面模式的選單貼在 ownerFrame 旁邊，沒給就是 UIParent ⇒ 會跑到螢幕角落。
        -- 鍵鼠模式跟游標走、用不到，就不帶（這個掛勾是全域的，ownerFrame 可能是暴雪的框）
        if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then
            ctx.ownerFrame = contextData.ownerFrame
        end
        reopening = true
        reopenUnit = unit
        UnitPopup_OpenMenu(MenuWhichFor(lu, guid), ctx)
        reopenUnit = nil
        reopening = false
    end)
end

------------------------------------------------------------
-- 這個框鍵現在該不該有框：那個單位啟用；隊伍裡的自己那格（與它的目標條）另外要隊伍框啟用、
-- 勾了「包含自己」（Core/PartySelf.lua）。spawn、套用設定、關預覽放回真實框共用這一支
------------------------------------------------------------
function ns.FrameWanted(frameKey)
    local udb = ns.GetUnitDB(ns.UNIT_KEYS[frameKey])
    if not (udb and udb.enabled) then return false end
    if ns.SELF_TOKEN[frameKey] then return ns.PartySelf.On() end
    return true
end

-- 讓真實框接手顯示：真正的玩家框一直顯示，其餘交給 unit watch（單位存在才顯示）。
-- 隊伍裡的自己那格畫的也是 player，但它要跟著隊伍框的顯示條件與停用走，一樣交給 unit watch
-- （player 永遠存在 ⇒ 實際效果是一直顯示，藏它的是外層閘框）
function ns.ShowRealFrame(uf)
    if uf.frameKey == "player" then
        uf:Show()
    else
        RegisterUnitWatch(uf, false)
    end
end

------------------------------------------------------------
-- 把一顆 secure 單位按鈕的右鍵接到安全選單（隱藏代理鈕 ＋ 巨集 /click，理由見 ns.SpawnUnitFrame
-- 裡那段說明）。單位框與「隱藏時仍可點擊」的墊底按鈕（Core/Visibility.lua）共用這一支——
-- 墊底按鈕原本只接左鍵，框藏著時右鍵沒反應（切換 PvP、重置副本都在那份選單裡）。
-- 只能在脫戰呼叫（建 secure 框、寫屬性）。
------------------------------------------------------------
function ns.AttachUnitMenu(frame, proxyName, vehicleSwap)
    local proxy = CreateFrame("Button", proxyName, frame, "SecureActionButtonTemplate")
    -- ⚠ 一定要有錨點，而且要跟父框一樣大：togglemenu 拿代理鈕當選單的 ownerFrame，手把介面模式下選單
    --   不跟游標、改貼在 ownerFrame 旁邊（Blizzard_Menu 的 OpenContextMenu → FrameUtil.GetScreenQuadrant）。
    --   沒錨點的框 GetCenter() 是 nil，一算就報錯，選單整個不出現（玩家回報：只有手把模式右鍵沒反應）。
    --   鍵鼠模式的選單跟游標走，不讀這個框，所以以前看不出來
    proxy:SetAllPoints(frame)
    proxy:SetAlpha(0)
    proxy:RegisterForClicks("AnyUp")
    proxy:EnableMouse(false)                  -- 只吃 /click，不吃真滑鼠（它蓋著整個框，點擊要落到父框）
    -- secure 解析是按「按鈕後綴」查 type（RightButton→type2），裸 type 不保證備援，
    -- 每個後綴都設
    proxy:SetAttribute("type", "togglemenu")
    for i = 1, 5 do proxy:SetAttribute("type" .. i, "togglemenu") end
    proxy:SetAttribute("useparent-unit", true)     -- 單位跟著父框，載具切換也跟
    -- 跟父框一致：右鍵選單在載具上開的是載具的
    if vehicleSwap then proxy:SetAttribute("toggleForVehicle", true) end
    -- 不管「按鍵按下時施放」CVar 設哪邊都在放開那一下執行（/click 送的是放開邊緣）
    proxy:SetAttribute("useOnKeyDown", false)
    frame:SetAttribute("*type2", "macro")
    frame:SetAttribute("*macrotext2", "/click " .. proxyName)
    InstallMenuClassifierFix()                 -- 只裝一次，第一個框生成時順便
    return proxy
end

-- unit 是**框鍵**（ns.FRAME_KEYS 裡的一個）；一般框就是 token，隊伍裡的自己那格是 partyplayer／partyplayertarget
function ns.SpawnUnitFrame(unit)
    if ns.frames[unit] then return ns.frames[unit] end
    local unitKey = ns.UNIT_KEYS[unit]
    local udb = ns.GetUnitDB(unitKey)
    if not udb or not ns.FrameWanted(unit) then return end
    local selfToken = ns.SELF_TOKEN[unit]
    local token = selfToken or unit
    -- 載具切換（toggleForVehicle）：除了隊伍裡自己的目標條（單位 target，沒有載具可換）全部開。
    -- 隊伍裡的自己那格（partyplayer）跟真正的玩家框一樣跟載具：點擊對調、副 token 的事件（Core/Events.lua）、
    -- vehicleWatch（Units.lua）都照顧它，顯示面同樣由 ns.EvalActiveUnit 跟上
    local vehicleSwap = (selfToken == nil) or (selfToken == "player")

    local uf = CreateFrame("Button", ns.GLOBAL_NAMES[unit], UIParent,
                           "SecureUnitButtonTemplate,BackdropTemplate")
    uf.unit = token
    uf.baseUnit = token         -- 載具切換會改 uf.unit，這個永遠是原始 token
    uf.frameKey = unit          -- ns.frames 的鍵（見 Core/Init.lua 的 ns.SELF_TOKEN）
    uf.selfSlot = selfToken and true or nil
    uf.unitKey = unitKey
    uf.db = udb
    uf.cache = { unit = token }
    uf.elements = {}
    if ns.MULTI_UNIT_KEYS[unitKey] then
        -- 配對用的 token 編號："boss3"、"boss3target"、"party3" 都取得到 3（錨定時第 n 格貼第 n 格，ns.AnchorHost）
        uf.tokenIndex = tonumber(unit:match("(%d)"))
        -- 排在第幾格（版面用）：首領照 token；隊伍看「包含自己」怎麼排（Core/PartySelf.lua）
        if unitKey == "party" or unitKey == "partytarget" then
            uf.stackIndex = ns.PartySelf.IndexFor(unit)
        else
            uf.stackIndex = uf.tokenIndex
        end
    end
    -- 「第幾隻首領」只給 bossN 本身（頭像拿它對地城手冊的 displayID）。
    -- bossNtarget 指的是首領在打的人、partyN 是隊友，都不能帶這個欄位
    if unit:match("^boss%d$") then
        uf.bossIndex = uf.stackIndex
    end
    -- 隊伍的目標框：隊友換目標的事件只在這種框真的存在時才註冊（見 Core/Events.lua）
    if unitKey == "partytarget" then ns.Events.WatchPartyTargets() end

    uf:RegisterForClicks("AnyUp")
    uf:SetAttribute("*type1", "target")
    -- 右鍵不直接掛 type2="togglemenu"：12.0.7 起 SecureUnitButton_OnClick 的
    -- menu/togglemenu 動作被 ClickBindings 閘住 —— 帳號少了「右鍵→開啟選單」那條
    -- 互動綁定（被點擊施法設定洗掉、或本來就沒有）的話，動作**靜默丟棄**，症狀是
    -- 「右鍵沒反應」而且只有部分玩家中。SecureActionButton_OnClick 沒有這道閘，
    -- 所以右鍵轉成巨集 /click 到一顆隱藏代理鈕，由代理跑 togglemenu（一樣是安全開啟）。
    -- 閘的判準是 C_ClickBindings.GetBindingType(button, modifiers) 回不回 None
    -- （SecureTemplates.lua 的 expectBinding 那三行），**沒有按鍵編號豁免**——平常
    -- 救到右鍵的是帳號還留著原廠互動綁定，不是「它是第 2 鍵」。
    -- ⚠ 更正（2026-08-27 實測）：type="click" 委派其實也能繞過去，但 clickbutton
    --   **必須傳 frame 物件**——SECURE_ACTIONS.click 會對它呼叫 HasAccessConstraints()
    --   與 HasAnyForbiddenAspects()，傳按鈕**名字串**才會炸。這裡原本記成「12.1 的
    --   click 動作壞掉」，錯在當初傳的是名字串（跟隔壁 macrotext 同一個變數）。
    --   兩條路都通，這裡維持巨集：macrotext 建框時寫死一次就結束，不像 clickbutton
    --   那樣每次重套點擊施法都要重鋪（而且戰鬥中鋪不了會退回被閘住的直接動作），
    --   也少那兩道引擎檢查。Cell 走的是 clickbutton 那條，見它的 ClickCastings.lua。
    ns.AttachUnitMenu(uf, ns.GLOBAL_NAMES[unit] .. "MenuProxy", vehicleSwap)
    uf:SetAttribute("unit", token)
    -- Ping：uf 本體不掛 mixin 也不設 ping-receiver，接收器全是模板原樣的子框，見 ns.ArmPingReceiver
    ns.ArmPingReceiver(uf, uf, unitKey == "player" and "player-resource" or "unit")
    -- 載具：讓 secure 端在點擊時自己把 player ↔ pet 對調（讀取時計算，不寫屬性，
    -- 所以戰鬥中也有效）。顯示面由 ns.EvalActiveUnit 跟上，見那裡的說明。
    -- ⚠ 三件事要一起：toggleForVehicle（點擊）、副 token 的事件（Core/Events.lua 的 SECONDARY_TOKEN）、
    --   vehicleWatch 的 EvalActiveUnit（Units.lua）。只開這個的話點下去選的是載具、畫面卻還是自己
    if vehicleSwap then uf:SetAttribute("toggleForVehicle", true) end
    -- secure 端搬動 unit 屬性時同步顯示面
    -- ⚠ 這個掛勾也會被 RegisterUnitWatch 的 SetAttribute("statehidden") 從安全端
    --   叫到，工作一律丟到下一幀（同 OnShow 的 QueueShowRefresh）
    uf:HookScript("OnAttributeChanged", function(self, attr)
        if attr == "unit" or attr == "toggleForVehicle" then
            ns.Defer(ns.EvalActiveUnit, self)
        end
    end)

    -- Clique / 點擊施法整合
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[uf] = true

    -- ⚠⚠ 腳本要在 BuildElements **之前**設好。
    -- SetScript 是「取代」，HookScript 是「包在現有的外面」。元件建構裡有東西會
    -- HookScript OnShow（Metro.Bind 靠它在框顯示時把輪詢加回來），先 Hook 再
    -- SetScript 的話那個 hook 會被整個蓋掉——症狀是輪詢永遠掛不上、超出距離的
    -- 文字凍結在選目標那一刻，而且完全不報錯。實際踩過。
    uf:SetScript("OnShow", function(self)
        -- 單位出現時（RegisterUnitWatch 驅動）全量刷新。
        -- ⚠ 不可以在這裡同步跑 —— Show() 是暴雪 secure 端呼叫的，見上面
        -- QueueShowRefresh 那段的說明。
        QueueShowRefresh(self)
    end)

    -- 滑鼠提示與高亮（走暴雪的單位提示）。OnEnter/OnLeave 不是受保護腳本，
    -- 掛在 SecureUnitButton 上安全。
    -- ⚠ 高亮要在提示的 early return **之前**：關掉提示的人一樣要看得到高亮。
    uf:SetScript("OnEnter", function(self)
        if self.highlightOn and self.highlight then self.highlight:Show() end
        if not ns.db.global.showTooltip then return end
        if ns.db.global.tooltipHideInCombat and InCombatLockdown() then return end
        -- 定位走預設錨點（跟暴雪單位框的 UnitFrame_UpdateTooltip 一樣）：提示插件（MiliUI_Tooltip 等）
        -- 掛在 GameTooltip_SetDefaultAnchor 上改位置，寫死 ANCHOR_RIGHT 會繞過它們的錨點設定
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        if not GameTooltip:SetUnit(self.unit) then
            GameTooltip:Hide()
        end
    end)
    uf:SetScript("OnLeave", function(self)
        if self.highlight then self.highlight:Hide() end
        GameTooltip:Hide()
    end)

    -- 顯示閘（兩層，見 Core/Visibility.lua）：單位框改當它的子物件
    -- （藏父層 = 藏單位框，不跟 unit watch 搶）。
    -- ⚠ 一定要在 ApplyFramePosition 之前換好父層，位置才是換完之後才下的
    -- （SetParent 對錨點的影響不必去賭）。SetParent 對 secure 框在戰鬥中不合法，
    -- 而 spawn 只會發生在 PLAYER_LOGIN 與設定套用，兩邊都保證不在戰鬥。
    ns.Visibility.CreateGate(uf)

    ns.ApplyFramePosition(uf)
    ns.BuildElements(uf)
    ns.ApplyHighlight(uf)
    ns.ApplyTargetHighlight(uf)
    ns.ApplyHitArea(uf)
    -- 隔離：裡面建 AuraContainer，一炸不能拖垮整個 spawn（後面還有淡出與 unit watch）
    xpcall(ns.DispelHighlight.Apply, ns.ReportError, uf)
    ns.ApplyFrameFade(uf)

    -- 真正的玩家框（框鍵 player）一直顯示；隊伍裡的自己那格也是 player，但走 unit watch（見 ns.ShowRealFrame）
    if unit == "player" then
        uf:Show()
        ns.Refresh(uf, "unitchanged", nil, "spawn")
    else
        uf:Hide()
        RegisterUnitWatch(uf, false)
    end

    ns.frames[unit] = uf
    -- 單位事件走這個 token 專屬的 tracker（C 端過濾）
    ns.Events.AttachUnit(uf)
    return uf
end

------------------------------------------------------------
-- 換設定檔之後把活著的東西重新指到新表上
--
-- `ns.db` 由 DB.Activate 換掉了，這裡負責的是「還抓著舊表參照的人」。
-- 逐一盤點過的清單（改動這個插件時新增任何長命的 db 參照，記得回來補）：
--   uf.db          spawn 時存的（Core/UnitFrame.lua）→ 這裡重指
--   預覽孿生       Options/Preview.lua 自己存一份 → 它訂閱 SettingsApplied，
--                  下面的 ApplySettings 會帶它重指，不必特別處理
--   設定面板       Options/Tab_Unit.lua 的 panels 快取把 udb 捕捉在 ctx 的 closure
--                  裡，而它只在「文字條目數變了」時才丟快取 → 訂閱 ProfileChanged
--   其餘分頁       Tab_General／Tab_Resource／Tab_Totem 都是每次現查 ns.db，安全
--   圖騰           Totems 的 GetDB() 也是現查，安全
--
-- ⚠ 這支**不處理「啟用的單位集合變了」**——那種情況 DB.SwitchProfile 會改走
-- ReloadUI，理由見那裡（HideBlizzard 是單向的）。
------------------------------------------------------------
function ns.RebindProfile()
    for _, uf in pairs(ns.frames) do
        uf.db = ns.GetUnitDB(uf.unitKey)
    end
    ns.Fire("ProfileChanged")
    -- 每個 unitKey 重套一次（ApplySettings 內含 BuildElements ＋ 全量重畫，
    -- 並且會 Fire SettingsApplied 帶動預覽與顯示條件）。boss1-5 共用一個 key，去重。
    local seen = {}
    for _, unit in ipairs(ns.UNITS) do
        local key = ns.UNIT_KEYS[unit]
        if key and not seen[key] then
            seen[key] = true
            ns.ApplySettings(key)
        end
    end
    if ns.TotemsApplySettings then ns.TotemsApplySettings() end
end

------------------------------------------------------------
-- 設定套用入口（設定 UI 唯一入口；戰鬥中排隊）
------------------------------------------------------------
local pendingApply = {}
local applyWatcher = CreateFrame("Frame")
applyWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
applyWatcher:SetScript("OnEvent", function()
    for unitKey in pairs(pendingApply) do
        pendingApply[unitKey] = nil
        ns.ApplySettings(unitKey)
    end
end)

-- 暴雪原生施法條要藏的單位（Core/HideBlizzard.lua 的施法條閘只管這兩格）。castbarHandled[unit] ＝ 這次登入已經在
-- 「施法條建出來了」的狀態下叫過 ns.HideBlizzardFrames（它是單向的：藏了就不會再放出來 ⇒ 叫一次就夠，
-- 不用每個滑桿刻度的 ApplySettings 都重跑一整輪）
local BLIZZ_CASTBAR_UNITS = { player = true, pet = true }
local castbarHandled = {}

-- 一個框鍵的套用（ApplySettings 的迴圈本體）。wanted ＝ 這個框鍵現在該不該有框（ns.FrameWanted）
local function ApplyFrameKey(unit, previewOpen)
    local uf = ns.frames[unit]
    if ns.FrameWanted(unit) then
        if not uf then
            uf = ns.SpawnUnitFrame(unit)
            -- 登入後才啟用的單位：HideBlizzard 只在登入跑過，那時這格還沒生出來
            -- （閘看 Spawned），不補跑就是暴雪原生框跟我們的框疊在一起直到 /reload
            if uf then ns.HideBlizzardFrames() end
            -- 預覽開著時真實框由 Preview 管：剛生出來的先藏，關窗 RestoreReal 再放出
            if uf and previewOpen then
                UnregisterUnitWatch(uf)
                uf:Hide()
            end
        elseif uf then
            ns.ApplyFramePosition(uf)
            ns.BuildElements(uf)
            -- 施法條剛建出來（設定頁「施法條 ⇒ 顯示」打開、或套用樣式時在彈窗選了重疊／不重疊）⇒ 補藏暴雪原生的那條。
            -- 以前 HideBlizzardFrames 只在登入（與單位框中途生出來）時跑：登入時施法條是關的，那時暴雪的施法條沒被藏，
            -- 之後再打開我們的，兩條疊在一起直到 /reload。它是冪等的、戰鬥中會自己排到脫戰（不過 ApplySettings 本身
            -- 戰鬥中就延後了）。反過來（關掉我們的）暴雪的不會回來，照舊要 /reload（單向，見 Core/HideBlizzard.lua）
            if BLIZZ_CASTBAR_UNITS[unit] and uf.elements.castbar and not castbarHandled[unit] then
                castbarHandled[unit] = true
                ns.HideBlizzardFrames()
            end
            ns.ApplyHighlight(uf)
            ns.ApplyTargetHighlight(uf)
            ns.ApplyHitArea(uf)
            xpcall(ns.DispelHighlight.Apply, ns.ReportError, uf)
            ns.ApplyFrameFade(uf)
            -- 預覽開啟時真實框由 Preview 管顯示，這裡不搶（關窗時 RestoreReal 還原）
            if not previewOpen then ns.ShowRealFrame(uf) end
            -- 一律重畫（不再只在可見時）：顏色、文字內容這些是在 update 才套用的，
            -- 只 build 不 refresh 會出現「改了下拉選單沒反應、動別的設定才一起生效」
            -- force：設定套用必須畫下去，不能被同幀稍早的刷新去重掉
            ns.Refresh(uf, "unitchanged", true, "settings")
        end
    elseif uf then
        -- 停用（或隊伍裡的自己那格關掉了）：不再註冊 unit watch、藏起來。框刪不掉，留著等下次勾回來
        UnregisterUnitWatch(uf)
        uf:Hide()
    end
end

function ns.ApplySettings(unitKey)
    if InCombatLockdown() then
        pendingApply[unitKey] = true
        return
    end
    local previewOpen = ns.Preview and ns.Preview.IsOpen and ns.Preview.IsOpen()
    for _, unit in ipairs(ns.FRAME_KEYS) do
        if ns.UNIT_KEYS[unit] == unitKey then
            ApplyFrameKey(unit, previewOpen)
        end
    end
    -- 自己那格的目標條在隊伍的目標底下，但有沒有它看的是**隊伍框**的「包含自己」⇒ 隊伍框套用時也要跟上
    if unitKey == "party" then ApplyFrameKey("partyplayertarget", previewOpen) end
    -- 隊伍框的排列（包含自己、自己排第幾）：每一格排第幾重算一次、全部重新定位
    -- （隊伍的目標不錨定時跟著宿主那一格的位移，所以兩邊任一邊套用都整組重排）
    if unitKey == "party" or unitKey == "partytarget" then ns.PartySelf.Restack(true) end
    -- 這個單位的框可能剛生出來（登入後才啟用）：貼著它的框原本退回了畫面座標，重貼一次
    ns.ReanchorDependents(unitKey)
    -- 玩家框的條寬／位置變了：底下那一疊（資源條、召喚物）照新的目標重排
    if unitKey == "player" and ns.frames.player then ns.RestackBelow(ns.frames.player) end
    ns.Fire("SettingsApplied", unitKey)
end
