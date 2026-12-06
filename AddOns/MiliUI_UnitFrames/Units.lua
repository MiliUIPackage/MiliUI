------------------------------------------------------------
-- 進場：初始化 DB、spawn 所有單位框
------------------------------------------------------------
local _, ns = ...

-- 各種 <unit>target 都沒有自己的單位事件，UNIT_TARGET 之外加輪詢當保險。
-- ⚠ 常數表放檔案層級：這個回呼一秒跑兩次，寫成 ipairs({...}) 等於每次現配一張表
-- ⚠ 迴圈只在「這些框至少有一個顯示中」時才掛上（SyncWatch），所以首領的目標框
--   預設關著時這五筆完全不花錢。
-- ⚠ targettargettarget 在這裡**不只是保險**：「目標的目標換目標」沒有任何事件，
--   這個輪詢是那一半唯一的換人偵測（最多慢 0.5 秒）。
local INDIRECT_UNITS = {
    "targettarget", "targettargettarget", "focustarget", "pettarget",
    "boss1target", "boss2target", "boss3target", "boss4target", "boss5target",
    "party1target", "party2target", "party3target", "party4target",
}
local INDIRECT_KEY = "watch_indirect"

-- 換人偵測用 GUID，不要用名字：
--   * 名字會撞（同一批小怪全都同名），GUID 不會
--   * 名字是秘密值時 Desecret 後兩邊都變成空字串，永遠比不出變化 —— 那是
--     **fail closed**，框會停在上一個單位。失敗方向要朝「重畫」而不是「不動」。
--
-- GUID 自己也可能是秘密（受限身分單位）。那種情況比不出來，只能一律當作換人了；
-- 但 ns.Refresh(uf,"unitchanged") 是全量重畫（會彈光環容器、重載 3D 模型），
-- 每 0.5 秒來一次太貴 → 秘密時降到每 SECRET_EVERY 次輪詢才重畫一次。
--
-- ⚠ 這個節流**不會**因為 identity 拆桶（info／reaction 分兩組讀）而變得不必要 ——
-- 曾經在註解裡這樣寫過，是錯的。拆桶省的是 cache 重讀那幾個 API，而這裡付的是
-- unitchanged 的全量重畫（光環容器 Hide/Show、模型重新串流），兩件事無關。
-- 主要路徑仍然是 UNIT_TARGET 事件（已改走 RegisterUnitEvent 綁 target+focus），
-- 這整段只是保險。
local SECRET_EVERY = 4          -- ×0.5s = 2 秒

local function UnitChanged(uf, unit)
    local guid
    if UnitExists(unit) then guid = UnitGUID(unit) end     -- UnitExists 回明文布林
    local old = uf.lastGuid
    if ns.IsSecret(guid) or ns.IsSecret(old) then
        uf.lastGuid = guid
        uf.secretTicks = (uf.secretTicks or 0) + 1
        if uf.secretTicks < SECRET_EVERY then return false end
        uf.secretTicks = 0
        return true
    end
    uf.secretTicks = 0
    if guid ~= old then
        uf.lastGuid = guid
        return true
    end
    return false
end

local function WatchIndirect()
    for _, unit in ipairs(INDIRECT_UNITS) do
        local uf = ns.frames[unit]
        if uf and uf:IsVisible() and UnitChanged(uf, unit) then
            ns.Refresh(uf, "unitchanged", nil, "poll")
        end
    end
end

------------------------------------------------------------
-- 看門狗（**只記錄、不修**）：目標／專注框
--
-- 「換目標之後名字／頭像停在上一個單位、血條卻是新的」這個症狀，本質是那次
-- unitchanged 重畫被漏掉。事件路徑上有三個可能的漏點（見 Core/Init.lua 的
-- ns.LogRefresh 說明），從程式碼推不出是哪一個，要靠實際發作時的時間線。
--
-- 這裡每 0.5 秒拿現在的 GUID 跟「最後一次 unitchanged 畫的是誰」比，對不上而且
-- **連續兩次**都對不上（排掉事件還在下一幀路上的那半秒）就記一筆 WATCHDOG，
-- 帶上畫的是誰、現在是誰。玩家回報時 /muf debug 貼出來，這一行就是鐵證。
--
-- ⚠ 刻意不在這裡補畫。補了症狀就消失、根因永遠找不到（見 feedback：治本不治標）。
--   哪天確定根因修掉了，這段可以整個拿掉。
-- ⚠ GUID 是秘密值時比不出來（受限身分單位），只能放過；那種情況時間線上會
--   看到 UC 那行的 guid=<secret>。
------------------------------------------------------------
local DIRECT_UNITS = { "target", "focus" }
local DIRECT_KEY = "watch_direct"

local function WatchDirect()
    for _, unit in ipairs(DIRECT_UNITS) do
        local uf = ns.frames[unit]
        local j = uf and uf.lastUC
        if uf and j and uf:IsVisible() and UnitExists(unit) then
            local now = ns.LogStr(UnitGUID(unit))
            if now ~= "<secret>" and j.guid ~= "<secret>" and now ~= j.guid then
                uf.wdStrikes = (uf.wdStrikes or 0) + 1
                if uf.wdStrikes == 2 then
                    uf.wdMiss = (uf.wdMiss or 0) + 1
                    uf.wdLastT = GetTime()
                    ns.LogRefresh("|cffff5555WATCHDOG|r %s 換了單位但沒重畫：畫的是 %s(%s)，現在 guid=%s 名字=%s",
                        unit, j.name, j.guid, now, ns.LogStr(UnitName(unit)))
                end
            else
                uf.wdStrikes = 0
            end
        end
    end
end

-- 沒有任何一個框顯示就把輪詢卸掉，ticker 才停得下來
local function SyncWatch(units, key, fn)
    for _, unit in ipairs(units) do
        local uf = ns.frames[unit]
        if uf and uf:IsShown() then
            ns.Metro.Add(key, 0.5, fn)
            return
        end
    end
    ns.Metro.Remove(key)
end

local function SyncIndirectWatch() SyncWatch(INDIRECT_UNITS, INDIRECT_KEY, WatchIndirect) end
-- 看門狗預設不跑：2026-09 那次回報之後三個月沒再發作，不值得每個玩家每半秒比一次 GUID。
-- 要抓的時候 `/muf watch` 打開（記在帳號層 SV 的 watchdog，重載後還在），發作後 `/muf debug` 的時間線才會有 WATCHDOG 那幾行。
function ns.WatchdogOn()
    local db = MiliUI_UnitFrames_DB
    return type(db) == "table" and db.watchdog == true
end
local function SyncDirectWatch()
    if not ns.WatchdogOn() then ns.Metro.Remove(DIRECT_KEY) return end
    SyncWatch(DIRECT_UNITS, DIRECT_KEY, WatchDirect)
end
-- 切換（Api.lua 的 /muf watch）。回傳切換後的狀態
function ns.ToggleWatchdog()
    local db = MiliUI_UnitFrames_DB
    if type(db) ~= "table" then return false end
    db.watchdog = (db.watchdog ~= true) or nil       -- 關＝拿掉鍵，不留 false 在存檔裡
    for _, unit in ipairs(DIRECT_UNITS) do
        local uf = ns.frames[unit]
        if uf then uf.wdStrikes = 0 end
    end
    SyncDirectWatch()
    return db.watchdog == true
end

-- 延後執行的本體寫成具名函式：換目標很頻繁，包在 HookScript 裡現做 closure
-- 等於每次 OnShow 都生一個新物件。ns.Defer 收 (fn, ...)，框直接當參數傳。
local function OnIndirectShown(uf)
    -- OnShow 本身就會全量重畫，順手把比對基準歸零，
    -- 免得第一次輪詢拿舊單位的 GUID 比出一次多餘的重畫
    uf.lastGuid, uf.secretTicks = nil, 0
    SyncIndirectWatch()
end

local function OnDirectShown(uf)
    uf.wdStrikes = 0
    SyncDirectWatch()
end

-- 框可能是登入後才被啟用（設定裡打開）才生出來的，所以掛勾要能重跑；
-- 每個框自己記一個旗標避免疊上去
local function HookIndirectWatch()
    for _, unit in ipairs(INDIRECT_UNITS) do
        local uf = ns.frames[unit]
        if uf and not uf.indirectHooked then
            uf.indirectHooked = true
            -- ⚠ 單位框的 Show/Hide 由暴雪的 secure 端（RegisterUnitWatch／狀態驅動）呼叫，
            --   這裡同步跑等於把 taint 灌進那條執行流程 → 一律丟到下一幀
            uf:HookScript("OnShow", function(self) ns.Defer(OnIndirectShown, self) end)
            uf:HookScript("OnHide", function() ns.Defer(SyncIndirectWatch) end)
        end
    end
    SyncIndirectWatch()

    for _, unit in ipairs(DIRECT_UNITS) do
        local uf = ns.frames[unit]
        if uf and not uf.directHooked then
            uf.directHooked = true
            uf:HookScript("OnShow", function(self) ns.Defer(OnDirectShown, self) end)
            uf:HookScript("OnHide", function() ns.Defer(SyncDirectWatch) end)
        end
    end
    SyncDirectWatch()
end

ns.RegisterCallback("SettingsApplied", "watch_indirect", HookIndirectWatch)

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    ns.DB.Init()
    ns.Events.Start()

    -- 逐一隔離：單一單位 spawn 失敗不能拖垮其餘單位與後面的初始化
    -- 走框鍵清單（含隊伍裡的自己那格，見 Core/Init.lua 的 ns.FRAME_KEYS）
    for _, unit in ipairs(ns.FRAME_KEYS) do
        xpcall(ns.SpawnUnitFrame, ns.ReportError, unit)
    end

    -- 記下 spawn 當下的像素換算基準：之後有效縮放變了，RepositionAll 會整組重套（見下面）
    ns.builtPixel = ns.P.Pixel(1)

    -- LSM 可能比我們晚載入，這裡補登記一次（自己的材質不靠它，這只是分享出去）
    if ns.Media.RegisterSharedMedia then ns.Media.RegisterSharedMedia() end

    -- 顯示條件／淡出的初次套用。PLAYER_ENTERING_WORLD 也會做同一件事，但那是
    -- 「登入時它一定排在 PLAYER_LOGIN 後面」的假設——明寫一次就不用賭載入順序
    ns.Visibility.Refresh()

    ns.Fire("Loaded")     -- 圖騰等獨立模組在 DB 就緒後初始化

    -- ⚠ 一定要排在 spawn 迴圈與 Fire("Loaded") **之後**：HideBlizzard 的每道閘都要
    -- 看「我們的框真的生出來了沒有」，而圖騰框是 "Loaded" 才建的。提前跑會讓
    -- 圖騰那一段永遠不執行，也會讓 spawn 失敗的單位被藏掉暴雪框而空一格。
    ns.HideBlizzardFrames()

    -- 各種 <unit>target 的輪詢保險：掛在這幾個框的顯示狀態上
    HookIndirectWatch()
end)

------------------------------------------------------------
-- 載具：進出載具時玩家框改顯示 vehicle、寵物框改顯示 player（暴雪原生框的行為）。
-- 隊伍裡的自己那格（partyplayer）跟真正的玩家框一樣換成 vehicle（沒生出來是 nil，EvalActiveUnit 自己略過）。
-- 用專屬 frame + RegisterUnitEvent 綁 player，不佔全域事件桶。
-- UNIT_PET 也要聽：載具是掛在寵物欄位上的。
------------------------------------------------------------
local vehicleWatch = CreateFrame("Frame")
vehicleWatch:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
vehicleWatch:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
vehicleWatch:RegisterUnitEvent("UNIT_PET", "player")
vehicleWatch:SetScript("OnEvent", function()
    ns.EvalActiveUnit(ns.frames.player)
    ns.EvalActiveUnit(ns.frames.partyplayer)
    ns.EvalActiveUnit(ns.frames.pet)
end)

------------------------------------------------------------
-- 解析度／UI 縮放變動：像素對齊的錨點是拿 UIParent 尺寸算出來的，
-- 尺寸一變就得整組重算，否則所有框會集體偏掉
------------------------------------------------------------
-- 1px 邊框／內縮的實體像素（Media.BorderInset 等）是 Build 時換算、烤進錨點與 backdrop 的：
-- 有效縮放真的變了（登入後才定、改 UI 縮放、別人 SetScale 了 UIParent）就整組重套一次設定。
-- 只比 P.Pixel(1)，資訊列內縮那種只改尺寸不改縮放的不會觸發。
-- ⚠ 光環按鈕的外框烤在 initializeFrame 裡、只能重建容器（舊的刪不掉），這裡不動它
-- ns.builtPixel 在登入 spawn 完記下（見上面的 loader）
local function RebuildIfPixelChanged()
    local px = ns.P.Pixel(1)
    if ns.builtPixel == nil or px == ns.builtPixel then
        ns.builtPixel = px
        return
    end
    ns.builtPixel = px
    local done = {}
    for _, uf in pairs(ns.frames) do
        local key = uf.unitKey
        if key and not done[key] then
            done[key] = true
            ns.ApplySettings(key)
        end
    end
    if ns.TotemsApplySettings then ns.TotemsApplySettings() end
end

local function RepositionAll()
    if InCombatLockdown() then ns.needReposition = true; return end
    for _, uf in pairs(ns.frames) do
        ns.ApplyFramePosition(uf)
    end
    -- 預覽孿生是同一套算法：面板開著時 UIParent 變了，孿生跟真實框一樣會錯開
    if ns.Preview and ns.Preview.EachTwin then
        ns.Preview.EachTwin(ns.ApplyFramePosition)
    end
    RebuildIfPixelChanged()
end
ns.Events.Register("UI_SCALE_CHANGED", "reposition_scale", RepositionAll)
ns.Events.Register("DISPLAY_SIZE_CHANGED", "reposition_display", RepositionAll)

-- ⚠⚠ 上面兩個事件漏了第三種來源：**有人改了 UIParent 的錨點**，兩個事件都不發。
-- 資訊列停靠在上／下緣時會把 UIParent 內縮一條（見 notes 的 wow-uiparent-inset-dock），
-- 暴雪的 UpdateUIParentPosition（Mac 瀏海、除錯列）也會。ApplyFramePosition 把
-- 「當下的 UIParent 寬高 / 2」烘進左下角錨點，內縮之前定位的框就停在舊的中心上：
-- 上緣縮 26 ⇒ 中心下移 13，那些框卻沒動，比預覽孿生與其他錨在中央的框高 13。
-- 登入時單位框跟資訊列誰先跑不保證，實際症狀是「開 /muf 預覽整排往下偏，
-- 關掉之後只有改過設定的那一格（重跑過定位）停在預覽的位置」。
-- 延到下一幀：改錨點時引擎同步派送 OnSizeChanged，那條流程是資訊列的 secure snippet，
-- 不能在裡面動我們的 secure 單位框（notes 入口 6）。一次內縮會連發好幾次，併成一次。
local sizeQueued = false
local function FlushSizeChanged()
    sizeQueued = false
    RepositionAll()
end
UIParent:HookScript("OnSizeChanged", function()
    if sizeQueued then return end
    sizeQueued = true
    C_Timer.After(0, FlushSizeChanged)
end)
ns.Events.Register("PLAYER_REGEN_ENABLED", "reposition_regen", function()
    if ns.needReposition then
        ns.needReposition = nil
        RepositionAll()
    end
end)
