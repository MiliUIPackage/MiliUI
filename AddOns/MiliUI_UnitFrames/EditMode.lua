------------------------------------------------------------
-- 編輯模式整合（wow-editmode-draggable 技能配方）
-- 進編輯模式 → 用預覽孿生代替真實框（不動 secure frame），
-- 孿生蓋 EditModeSystemSelectionTemplate 藍色選取框可拖曳，
-- 位置寫回 db 的 CENTER 偏移。拖曳用游標差值累加（R4：全程不讀框架幾何，
-- 避免秘密值幾何污染的疑慮）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local isInEditMode = false

------------------------------------------------------------
-- 吸附到格線（C11 修正版）
--
-- ⚠⚠ **不要自己畫格線。** 暴雪的編輯模式本來就有一套，而且做得更完整：
--   Blizzard_EditMode/Shared/EditModeManager.lua 的 `EditModeGridMixin`
--   —— 同樣從螢幕中心往外畫，面板上有「顯示格線」勾選框與間距滑桿，
--   中心線還有自己的顏色。
-- 第一版在上面又疊了一層白格線，結果就是兩套格線交錯、畫面一團亂。
--
-- 這裡只補暴雪**沒有**做到的那一塊：`EditModeMagnetismManager` 只服務暴雪自己
-- 註冊的那些系統，我們的框是自訂的、拖曳是自己用游標差值算的，它管不到。
-- 所以吸附要自己做，但參數一律讀暴雪的設定，不另外開一組。
------------------------------------------------------------
local DEFAULT_SPACING = 32

local function GridSpacing()
    local mgr = EditModeManagerFrame
    if not mgr then return DEFAULT_SPACING end
    -- 帳號設定是權威來源（面板載入時就灌好了，不必等格線顯示過）
    local ok, v = pcall(function()
        return mgr:GetAccountSettingValue(Enum.EditModeAccountSetting.GridSpacing)
    end)
    if ok and type(v) == "number" and v > 0 then return v end
    local grid = mgr.Grid
    if grid and type(grid.gridSpacing) == "number" and grid.gridSpacing > 0 then
        return grid.gridSpacing
    end
    return DEFAULT_SPACING
end

-- 吸附的開關是**我們自己的**，預設關。
--
-- ⚠ 不要拿暴雪的 `IsSnapEnabled()` 當閘門：那個開關是給暴雪自己的框用的，
-- 使用者可能為了別的目的打開它，結果我們的框莫名其妙跟著跳格 —— 沒開過任何
-- 相關設定卻看到「怪怪的」行為，是最難回報也最難查的那種問題。
-- 間距倒是照讀暴雪的，那是格線畫在哪裡的事實來源，另開一個只會對不上。
local function Snap(v)
    local on = ns.db and ns.db.global.snapToGrid or false
    if IsShiftKeyDown() then on = not on end     -- 暫時反轉：微調一兩格時好用
    if not on then return v end
    local step = GridSpacing()
    return math.floor(v / step + 0.5) * step
end

------------------------------------------------------------
-- 游標差值拖曳
--
-- 拖曳全程不讀框架幾何（R4：避開秘密值幾何污染的疑慮），只累加游標位移。
--   handle     實際吃滑鼠的框。編輯模式是藍色選取框，設定面板是孿生自己
--   frame      要跟著動的那個框
--   applyPoint 這個系統自己的定位方式（不給就是 CENTER 對 UIParent CENTER）。
--              召喚物錨在玩家框左下角，用預設那套會把 CENTER 偏移寫進 TOPLEFT 語意的欄位
--
-- ⚠⚠ getFDB 是 **getter 不是表**。掛勾只建一次就長期留在框上、永遠不重建，所以任何
-- 在這裡被 closure 抓住的設定表都會過期：DB.Activate 換設定檔時會重建 ns.db，profile
-- 的子表是不同物件，而 RebindProfile 只重指 uf.db、管不到這個 closure。症狀是「框在
-- 畫面上動了，但 ApplySettings 重套後又彈回原位」＝看起來像拖不動，實際上座標寫進了
-- 上一份設定檔。
------------------------------------------------------------
function ns.AttachDrag(handle, frame, getFDB, onMoved, applyPoint)
    if handle.__miliDragHooked then return end
    handle.__miliDragHooked = true
    handle:RegisterForDrag("LeftButton")

    local baseX, baseY, startCX, startCY

    -- nx/ny 是「畫面上（UIParent 單位）的位移」，而 SetPoint 的位移量是**被錨定的框
    -- 自己的**單位，會被它的 scale 乘一次 ⇒ 縮放 150% 的框不除回去的話，游標移 100
    -- 像素框會跑 150 像素（拖曳時框一路跑在游標前面，放手才彈回正確位置）。
    local function Place(nx, ny)
        if applyPoint then
            applyPoint(nx, ny)
            return
        end
        -- 錨定在別的單位框上（getFDB 回的是 frame.anchor，見 ns.DragDB；只有 anchor 表有 to）：
        -- 拖的是貼上去之後的位移
        local fdb = getFDB()
        if fdb and fdb.to ~= nil and ns.AnchorHost then
            local host = ns.AnchorHost(frame, fdb)
            if host and ns.SetAnchoredPoint(frame, fdb, host, nx, ny) then return end
        end
        -- 不錨定：照 frame.point／relPoint 貼畫面（跟 ns.ApplyFramePosition 同一套點，不然拖的時候會跳）。
        -- 位移一樣是畫面單位，游標差值直接累加就對
        if ns.SetScreenPoint then
            -- 自由排列的那一格（{ x, y }）沒有 point／relPoint：照它所屬的 frame 表（ns.StackDragDB 記的）
            ns.SetScreenPoint(frame, (fdb and ns.SlotOwner and ns.SlotOwner[fdb]) or fdb, nx, ny)
            return
        end
        local s = frame:GetScale()
        if not s or s <= 0 then s = 1 end
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", nx / s, ny / s)
    end

    handle:SetScript("OnDragStart", function(self)
        local fdb = getFDB()
        -- getter 回 nil ＝ 這一格現在不能拖（多格單位只有排第一的能拖，而隊伍包含自己時哪一格排第一會變，
        -- 見 Options/Preview.lua 的 FirstSlotDB）。baseX 留 nil，OnDragStop 自己會略過
        if not fdb then return end
        baseX, baseY = fdb.x or 0, fdb.y or 0
        startCX, startCY = GetCursorPosition()
        self:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale()
            -- 拖曳過程就吸附，放手才吸的話手感會「跳一下」
            Place(Snap(baseX + (cx - startCX) / scale), Snap(baseY + (cy - startCY) / scale))
        end)
    end)
    handle:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if not baseX then return end        -- 沒有進行中的拖曳（見下面的 OnHide）
        local cx, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        local fdb = getFDB()
        if fdb then
            -- 寫回的值必須跟拖曳時看到的位置一致，所以這裡也要過同一個 Snap
            fdb.x = math.floor(Snap(baseX + (cx - startCX) / scale) + 0.5)
            fdb.y = math.floor(Snap(baseY + (cy - startCY) / scale) + 0.5)
        end
        baseX, baseY, startCX, startCY = nil, nil, nil, nil
        self.__miliDragEnd = GetTime()
        if onMoved then onMoved() end
    end)

    -- 拖到一半離開編輯模式／關掉設定面板時只會 Hide，OnDragStop 不會來 ⇒ OnUpdate
    -- 留著、baseX/startCX 也留著。下次再拖就會拿上一輪的基準算，框瞬間跳位。
    -- ⚠ 用 HookScript：EditModeSystemSelectionTemplate 自己可能有 OnHide，SetScript 會蓋掉。
    handle:HookScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        baseX, baseY, startCX, startCY = nil, nil, nil, nil
    end)
end

-- 剛剛放開的那一下是拖曳嗎？
-- 拖完放手時 OnClick / OnMouseUp 照樣會來（暴雪不會因為拖過就吃掉點擊），
-- 不擋的話「把框拖到新位置」會順便觸發「跳到這個元件的分頁」。
function ns.WasDragging(handle)
    local t = handle and handle.__miliDragEnd
    return t ~= nil and (GetTime() - t) < 0.15
end

------------------------------------------------------------
-- 選取框（編輯模式專用的藍色外框 ＋ 系統名稱）
------------------------------------------------------------
local function AttachSelection(frame, label, getFDB, onMoved, applyPoint)
    if frame.editSelection then return frame.editSelection end

    local sel = CreateFrame("Frame", nil, frame, "EditModeSystemSelectionTemplate")
    -- ⚠⚠ 模板的 XML 綁了 OnMouseDown → EditModeManagerFrame:SelectSystem(self.parent)。
    --   我們不是真的 Edit Mode 系統，讓它跑下去＝暴雪去讀我們寫的 self.parent，那條
    --   執行流程就帶著本插件的 taint 掃過**每一個**已註冊系統（動作條也在內），
    --   當下不報錯，等戰鬥中動作條按鈕 SetAttribute／SetShown 被封鎖才爆出來。
    --   點一下不拖曳的行為改成 no-op。
    sel:SetScript("OnMouseDown", function() end)
    sel:SetAllPoints()
    sel:Hide()
    sel.system = {
        GetSystemName = function() return label end,
    }
    ns.AttachDrag(sel, frame, getFDB, onMoved, applyPoint)

    frame.editSelection = sel
    return sel
end

------------------------------------------------------------
-- 進出編輯模式
--
-- ⚠⚠ 這裡有戰鬥閘，因為**暴雪不會在進戰鬥時關掉編輯模式** —— 整場戰鬥都進得去
--   （頭像右鍵選單 →「編輯模式」）也出得來（ESC／關閉鈕），EditModeManager 根本
--   沒有 PLAYER_REGEN 的處理。所以下面這段一定會在戰鬥鎖定中被呼叫到。
--   而預覽孿生雖然是普通 Button，底下卻帶著保護子物件 ⇒ **隱式保護**：戰鬥中從
--   插件 Lua 對孿生（以及錨在孿生上的選取框）呼叫 EnableMouse／Hide／Show 一律被封鎖。
--   2026-09-18 的 taint.log 記了 9 筆封鎖全算在本插件頭上（下面兩圈 EachTwin 的
--   EnableMouse、Preview.Close 的 Hide、Preview.ApplyInteractive 的 EnableMouse），
--   入口都是 UpdateEditModeState。
--   → 戰鬥中不做事，改掛一張單，脫戰再照**當下**的 isInEditMode 重跑一次。
------------------------------------------------------------
local UpdateEditModeState      -- 前置宣告：下面的 watcher 處理器要呼叫它

-- 戰鬥事件的單一 watcher（frame 無法銷毀，不要在函式裡現配）。
local combatWatcher = CreateFrame("Frame")

local function EnterPreview()
    ns.Preview.Open("editmode")
    -- 孿生蓋選取框。一份設定多個框的（首領、隊伍）只有第一格可拖，拖了整組跟著走；
    -- 例外是自由排列（frame.freeLayout）：每一格各有選取框、各拖各的。哪一格能拖、寫回哪張表都在 ns.StackDragDB。
    -- 「第一格」看 stackIndex（畫面上的第一格）：隊伍包含自己、自己排第一時是自己那格的孿生（EachTwin 有帶它）
    ns.Preview.EachTwin(function(uf, unitKey)
        local idx = uf.stackIndex or 1
        if idx > 1 and not uf.db.frame.freeLayout then return end
        if not uf.db.enabled then return end
        local label = ns.UNIT_LABELS[unitKey] or unitKey
        if idx > 1 then label = label .. " " .. idx end
        -- 自由排列＋依職責排格：格子是固定的職責格（Core/PartySelf.lua）⇒ 直接寫職責，玩家才知道拖的是誰的位置。
        -- 字用暴雪的全域字串（各語系官方譯名）
        if unitKey == "party" and uf.db.frame.freeLayout and uf.db.frame.roleSlots then
            local role = (idx == 1 and TANK) or (idx == 2 and HEALER) or (DAMAGER and (DAMAGER .. " " .. (idx - 2)))
            if role then label = (ns.UNIT_LABELS[unitKey] or unitKey) .. " - " .. role end
        end
        -- getter 現算：選取框掛上之後排法可能被設定面板改掉（那一格不再能拖就回 nil）。
        -- ⚠ 選取框只建一次，名稱是建的當下那一格；自己那格跟著人數換格時名稱不會跟（只是標示）
        local sel = AttachSelection(uf, L["MiliUI UF: "] .. label,
            function()
                return ns.StackDragDB(uf, uf.db.frame)
            end, function()
            ns.ApplySettings(unitKey)     -- 同步第 2 格以後（boss2-5、party2-4）與孿生
        end)
        uf:EnableMouse(true)
        sel:ShowHighlighted()
    end)
    -- 圖騰（真實框本身就不是 secure，可直接拖；顯示假內容供瞄準）
    local totem = ns.totemFrame
    if totem and ns.db.units.totem.enabled then
        local sel = AttachSelection(totem, L["MiliUI UF: Summons"],
            function() return ns.db.units.totem.frame end, function()
            -- 拖過＝玩家要自己擺：關掉左緣跟隨與遞補，不然放手之後又被算回去
            ns.db.units.totem.frame.follow = "none"
            if ns.TotemsApplySettings then ns.TotemsApplySettings() end
        end, ns.TotemsAnchorTo)
        totem:Show()      -- 框本身固定四格寬，選取框直接蓋得準
        sel:ShowHighlighted()
    end
end

-- ⚠ 這支要冪等：沒開預覽時也可能被叫到（脫戰重跑、進戰鬥的鬆手窗口）。
--   Preview.Close 沒開就早退、EachTwin 只走已存在的孿生、圖騰那段有 editSelection 閘。
local function ExitPreview()
    ns.Preview.EachTwin(function(uf)
        if uf.editSelection then uf.editSelection:Hide() end
        uf:EnableMouse(false)
    end)
    -- 設定面板可能還開著（兩邊共用同一批孿生）：上面那圈把滑鼠一律關掉了，
    -- 收尾時讓 Preview 依它自己的狀態決定要不要再打開。
    -- ⚠ 要放在 Preview.Close 之後——Close 會重算那個狀態。
    local totem = ns.totemFrame
    if totem and totem.editSelection then
        totem.editSelection:Hide()
        -- ⚠ 不能只 Hide 就走。註解原本寫「有圖騰在場的話 Poll 會再拉起來」，但 Poll
        -- 只由 PLAYER_TOTEM_UPDATE / PLAYER_ENTERING_WORLD / PLAYER_REGEN_ENABLED 推
        -- ⇒ 地上已經有圖騰時進出編輯模式，框會消失到下次重放圖騰或進副本才回來。
        -- TotemsApplySettings 結尾會 Poll()，讓它自己決定該顯示還是隱藏。
        if ns.TotemsApplySettings then
            ns.TotemsApplySettings()
        else
            totem:Hide()
        end
    end
    ns.Preview.Close("editmode")
    ns.Preview.ApplyInteractive()
end

combatWatcher:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- 進戰鬥的**強制鬆手窗口**：這一刻 InCombatLockdown() 還是 false，動保護框
        -- 還來得及。編輯模式開著就趁現在收掉預覽，讓玩家用真實單位框打這場架，
        -- 而不是抱著一排假孿生。
        -- ⚠ 一定要是自己這顆 frame 上的 SetScript("OnEvent")＋同步跑完，**不能**走
        --   ns.Events／ns.Defer —— 那些會延一幀，落地時鎖定早就生效了，等於白做。
        -- ⚠ 不動 isInEditMode：那個旗標要一直反映暴雪的真實狀態（人還在編輯模式裡）。
        if not isInEditMode then return end
        if not (ns.Preview and ns.Preview.IsOpen()) then return end
        ExitPreview()
        self:RegisterEvent("PLAYER_REGEN_ENABLED")    -- 脫戰若還在編輯模式就把預覽接回來
    else
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        UpdateEditModeState()
    end
end)
combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")

function UpdateEditModeState()
    if not ns.db then return end

    if InCombatLockdown() then
        combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    -- 能走到這裡就表示這一輪已經真的套用了，取消還沒發作的重試（免得晚一步又翻一次）
    combatWatcher:UnregisterEvent("PLAYER_REGEN_ENABLED")

    if isInEditMode then
        EnterPreview()
    else
        ExitPreview()
    end
end

------------------------------------------------------------
-- 三層 hook（防載入順序）
------------------------------------------------------------
local editModeHooked = false
local function HookEditMode()
    if editModeHooked then return end
    if not EditModeManagerFrame then return end
    editModeHooked = true
    -- ⚠ HookScript 是後掛勾：跑到我們時暴雪的 EnterEditMode／ExitEditMode（動作條那段
    --   也在內）已經做完 ⇒ 動作條被封鎖的那樁不是從這裡流出去的，真正的管道是
    --   AttachSelection 裡被 no-op 化的 OnMouseDown。
    --   同步跑或延一幀在這裡沒有實質差別，維持同步單純因為現在這樣是實測過的行為。
    --   編輯模式**戰鬥中照樣進得去也出得來**，所以真正的戰鬥防線在
    --   UpdateEditModeState 的閘（見上面），不在這兩個 hook。
    EditModeManagerFrame:HookScript("OnShow", function()
        isInEditMode = true
        UpdateEditModeState()
    end)
    EditModeManagerFrame:HookScript("OnHide", function()
        isInEditMode = false
        UpdateEditModeState()
    end)
    if EditModeManagerFrame:IsShown() then
        isInEditMode = true
        UpdateEditModeState()
    end
end

HookEditMode()                                       -- Tier 1：檔案層
if not editModeHooked and EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_EditMode", HookEditMode)   -- Tier 2
end
ns.RegisterCallback("Loaded", "editmode", HookEditMode)                  -- Tier 3
