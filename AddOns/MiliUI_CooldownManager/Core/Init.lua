------------------------------------------------------------
-- MiliUI_CooldownManager 命名空間、共用出口、登入流程
--
-- 這支放的是「每個模組都會用、而且規則一定要一致」的東西：
--   ns.Guard(fn)        掛勾本體的 xpcall 包裝
--   ns.Defer(fn, ...)   延到下一幀（同一幀多次只排一次 C_Timer）
--   ns.Write(frame, fn) 容器層寫入的**唯一出口**（戰鬥中碰保護框就記帳）
--   ns.Events           事件註冊表（登入完成後才開始派送）
--   互斥偵測            舊的冷卻管理器插件同時載入時，本插件整個不初始化
------------------------------------------------------------
local ADDON, ns = ...

-- 永恆版（WoW Forever，遊戲型別 camelot）：WOW_PROJECT_CAMELOT 只在永恆載入時才定義，
-- 正式服是 nil。詳見 .claude/notes/wow-forever-vs-retail-api.md
ns.IS_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (WOW_PROJECT_FOREVER ~= nil and WOW_PROJECT_ID == WOW_PROJECT_FOREVER) or false

local L = ns.L          -- Locales\Locale.lua 在 TOC 排在本檔之前

ns.ADDON_NAME   = ADDON
ns.VERSION      = C_AddOns.GetAddOnMetadata(ADDON, "Version") or "dev"
-- 聊天前綴與暴雪設定頁標題共用，跟 TOC 的 [冷卻] 標籤同色
ns.PREFIX_COLOR = "|cff00FFFF"

-- player token 不受 12.1 身分限制，讀職業是安全的
ns.playerClass  = select(2, UnitClass("player"))

-- 秘密值判斷統一走共用層（Libs/MiliUIWidgets/Secret.lua），不要各自宣告 issecretvalue
ns.IsSecret = ns.Secret.IsSecret

function ns.Print(msg)
    print(ns.PREFIX_COLOR .. L["[MiliUI CDM]"] .. "|r " .. tostring(msg))
end

------------------------------------------------------------
-- 錯誤收集與封鎖動作攔截（共用層 Libs/MiliUIWidgets/Errors.lua）
--
-- ns.ReportError 是**內部逐項隔離**用的處理器（xpcall 的第二個參數）：錯誤記進
-- ns.errors 給除錯看，同時轉給全域 errorhandler。封鎖動作（ADDON_ACTION_BLOCKED）
-- 不是 Lua error、pcall 攔不住，共用層另外聽事件並印一行。
------------------------------------------------------------
ns.Errors.Install(function(line)
    print(ns.PREFIX_COLOR .. L["[MiliUI CDM]"] .. "|r |cffff5555" .. line .. "|r")
end)

------------------------------------------------------------
-- ns.Guard(fn) → 包好的函式
--
-- 所有 hooksecurefunc／HookScript 的本體都要包這層：我們的掛勾跑在暴雪那一批
-- 呼叫裡面，拋錯會中斷暴雪後面的處理（一條檢視器排版排到一半）。
-- 處理器在**呼叫當下**才取 geterrorhandler()，錯誤照常進玩家裝的錯誤收集器。
--
-- 回傳值照 xpcall：ok, ...。掛勾不看回傳值，要用的地方自己接。
------------------------------------------------------------
--
-- 探針（MiliUI 本體的首領戰記錄器，函式級開著才有）：掛勾沒有進入點可查，包裝函式
-- 逐顆交進記錄器的名冊，標籤是「誰包的」那一行。只登記，包裝本身不變。
------------------------------------------------------------
local traceProbe = _G.MiliUITraceProbe
if type(traceProbe) ~= "table" or type(traceProbe.Wanted) ~= "function" or not traceProbe.Wanted() then
    traceProbe = nil
end

local guardSeen = 0

function ns.Guard(fn)
    local wrapped = function(...)
        return xpcall(fn, geterrorhandler(), ...)
    end
    if traceProbe and guardSeen < 4000 then           -- 名冊留著強參照：有上限，免得誰在熱路徑上包
        guardSeen = guardSeen + 1
        -- 標籤也要在 pcall 裡取：探針拋錯不能讓 Guard 失敗（那等於掛勾沒裝上）。
        -- pcall 自己佔一層堆疊，所以是 3 不是 2（Site → pcall → Guard → 包的人）。
        local ok, site = pcall(traceProbe.Site, 3)
        if not ok or type(site) ~= "string" or (issecretvalue and issecretvalue(site)) then site = "?" end
        pcall(traceProbe.AddFunc, wrapped, "MCDM.Guard@" .. site)
    end
    return wrapped
end

------------------------------------------------------------
-- ns.Defer(fn, ...)：下一幀執行
--
-- 同一幀排進來的全部併成一次 C_Timer.After(0)，逐項隔離（一個拋錯不連坐）。
-- 參數在排進來的當下就存起來 —— ⚠ 不要把秘密值排進來再在下一幀拿去比較，
-- 延後不會讓秘密值變明文。
------------------------------------------------------------
local deferQueue, deferArmed = {}, false

local function FlushDefer()
    deferArmed = false
    local list = deferQueue
    deferQueue = {}
    for i = 1, #list do
        local job = list[i]
        xpcall(job.fn, ns.ReportError, unpack(job, 1, job.n))
    end
end

if traceProbe then pcall(traceProbe.AddFunc, FlushDefer, "MCDM.FlushDefer") end

function ns.Defer(fn, ...)
    deferQueue[#deferQueue + 1] = { fn = fn, n = select("#", ...), ... }
    if not deferArmed then
        deferArmed = true
        C_Timer.After(0, FlushDefer)
    end
end

------------------------------------------------------------
-- ns.Write(frame, fn [, key])：容器層寫入的唯一出口
--
-- 容器的 SetPoint／SetSize／Show／Hide 全部經過這裡：
--   * 不在戰鬥          → 立刻做
--   * 戰鬥中、框不在保護鏈上 → 立刻做
--   * 戰鬥中、框在保護鏈上   → 記帳，PLAYER_REGEN_ENABLED 一次補做
--
-- 為什麼要判保護：光環格的持有框是 secure 框，而**保護是沿錨點鏈往上傳的**——
-- 一條容器只要底下錨了一顆保護框，容器自己就變成保護框，戰鬥中動它會被擋。
-- 判斷用 frame:IsProtected()，包 pcall；讀不到（拋錯或回秘密值）一律當保護，
-- 寧可晚一點套，也不要讓暴雪跳「動作被封鎖」。
--
-- key（選用）：同一個框、同一個 key 的帳只留最後一筆。例如同一場戰鬥裡改了三次
-- 位置，脫戰只需要套最後那次；不給 key 的每筆都照順序補做。
------------------------------------------------------------
local writeQueue, writeIndex = {}, {}

local function IsProtectedFrame(frame)
    local ok, protected = pcall(frame.IsProtected, frame)
    if not ok then return true end
    if ns.IsSecret(protected) then return true end
    return protected and true or false
end
ns.IsProtectedFrame = IsProtectedFrame

local writeWatcher = CreateFrame("Frame")
writeWatcher:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local list = writeQueue
    writeQueue, writeIndex = {}, {}
    for i = 1, #list do
        local job = list[i]
        if not job.dead then
            xpcall(job.fn, ns.ReportError, job.frame)
        end
    end
end)

function ns.Write(frame, fn, key)
    if not frame then return end
    if not (InCombatLockdown() and IsProtectedFrame(frame)) then
        xpcall(fn, ns.ReportError, frame)
        return true
    end
    local job = { frame = frame, fn = fn }
    if key ~= nil then
        local byFrame = writeIndex[frame]
        if not byFrame then byFrame = {}; writeIndex[frame] = byFrame end
        local old = byFrame[key]
        if old then old.dead = true end      -- 舊的作廢，新的排到最後（順序＝最後的意圖）
        byFrame[key] = job
    end
    writeQueue[#writeQueue + 1] = job
    writeWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    return false
end

-- 目前記帳中的筆數（除錯用）
function ns.PendingWrites()
    local n = 0
    for i = 1, #writeQueue do
        if not writeQueue[i].dead then n = n + 1 end
    end
    return n
end

------------------------------------------------------------
-- 事件註冊表
--
-- ns.Events.Register(event, key, fn [, unit])
--   key 讓同一事件的重複註冊可以覆蓋（模組重新初始化不會疊 handler）。
--   fn 收到的是事件參數（不含事件名），逐項 xpcall 隔離。
--   unit 給了就走 RegisterUnitEvent（C 端過濾，不讓全團的事件都進 Lua）。
--
-- ⚠ 登入完成（ns.Events.Start）之前只登記、不向引擎註冊：互斥偵測成立時
--   整支插件不初始化，事件也不該派送到還沒建好的模組上。
------------------------------------------------------------
ns.Events = {}
local Events = ns.Events
local handlers, units = {}, {}
local started = false

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for _, fn in pairs(list) do
        xpcall(fn, ns.ReportError, ...)
    end
end)

-- 客戶端不認得的事件名 RegisterEvent 會拋錯：pcall 接住、記下來（/mcdm debug 不印，除錯時看 Events.unknown），
-- 不讓一個事件名拖垮 Events.Start 裡其餘事件的註冊
Events.unknown = {}
local function Arm(event)
    local ok
    if units[event] then
        ok = pcall(eventFrame.RegisterUnitEvent, eventFrame, event, units[event])
    else
        ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
    if not ok then Events.unknown[event] = true end
end

function Events.Register(event, key, fn, unit)
    handlers[event] = handlers[event] or {}
    handlers[event][key] = fn
    if unit then units[event] = unit end
    if started then Arm(event) end
end

function Events.Unregister(event, key)
    local list = handlers[event]
    if not list then return end
    list[key] = nil
    if next(list) == nil then
        handlers[event] = nil
        if started then eventFrame:UnregisterEvent(event) end
    end
end

function Events.Start()
    if started then return end
    started = true
    for event in pairs(handlers) do Arm(event) end
end

------------------------------------------------------------
-- 專精：spells 表以 specID 為鍵，設定檔也可以綁專精（見 Core/DB.lua）
--
-- 永恆版沒有專精：C_SpecializationInfo.GetSpecialization() 回的是主天賦樹（1～3，還沒點天賦時 nil），
-- GetSpecializationInfo 回的 id 不在我們任何一張專精表裡，而且主天賦樹會跟著點數分配變（升級途中、重洗天賦）。
-- 決定（只在 ns.IS_FOREVER 走，正式服照舊）：
--   * specIndex 照放主天賦樹：暴雪冷卻管理器自己的版面標籤就是 classID×10＋它（Catalog.SpecTag 要對得上），
--     「設定檔綁專精」也照它（雙天賦切換時換設定檔）；沒點天賦 ＝ nil，跟正式服「還沒有專精」同一條路
--   * specID（spells[]、自訂項目專精層、資源列開關、自訂列／自訂格子清單的 key）一律用**職業層的固定 key**：
--     負的 classID（不會撞到正式服的 specID，型別照舊是數字）。登入時天賦還沒載入、1～9 級沒有天賦、
--     重洗天賦都拿得到，排好的版面也不會因為某一棵多點了一點就整張換掉
-- 全域 GetSpecialization 在永恆要靠本體補（本體沒開就是 nil）⇒ 直接問 C_SpecializationInfo
------------------------------------------------------------
function ns.RefreshSpec()
    if ns.IS_FOREVER then
        local CSI = C_SpecializationInfo
        local idx = CSI and CSI.GetSpecialization and CSI.GetSpecialization() or nil
        ns.specIndex = (type(idx) == "number" and idx > 0) and idx or nil
        local classID = select(3, UnitClass("player"))
        ns.specID = type(classID) == "number" and -classID or nil
        return
    end
    local idx = GetSpecialization and GetSpecialization()
    ns.specIndex = idx
    ns.specID = idx and GetSpecializationInfo(idx) or nil
end

------------------------------------------------------------
-- 互斥偵測
--
-- 另一支冷卻管理器插件同樣會認領重錨暴雪的四條檢視器；兩支同時跑，檢視器會被兩邊
-- 輪流拉走，而且兩邊都在暴雪框上掛勾，taint 面加倍。所以不做「並存模式」：
-- 偵測到就彈窗讓玩家二選一，本插件在這次登入裡**什麼都不初始化**。
--
-- 資料夾名是功能上的識別字（IsAddOnLoaded／DisableAddOn 要用），顯示給玩家看的
-- 名稱一律從對方 TOC 的 Title 讀，不寫進語系檔。
------------------------------------------------------------
local CONFLICT_ADDON   = "Ayije_CDM"
local CONFLICT_FOLDERS = { "Ayije_CDM", "Ayije_CDM_Options" }

local function ConflictLoaded()
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, CONFLICT_ADDON)
    return ok and loaded and true or false
end

-- OptionalDeps 保證它（若有啟用）比我們先載入，檔案層就判得出來
ns.conflict = ConflictLoaded()

-- 顯示名：對方 TOC 的 Title 拿掉色碼與「[冷卻]」這種分類標籤，再補上資料夾名。
-- 標籤拿掉之後中文標題只剩「冷卻管理器」，跟暴雪的冷卻管理器、跟我們自己都分不出來，
-- 所以括號裡一定帶資料夾名（玩家在插件列表的說明欄看得到它）。
local function AddOnTitle(folder)
    -- 沒安裝時（設定檔頁也會叫）有的客戶端版本會拋錯，包起來
    local ok, title = pcall(C_AddOns.GetAddOnMetadata, folder, "Title")
    if not ok or type(title) ~= "string" or title == "" then return folder end
    title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    title = title:gsub("^%s*%[[^%]]*%]%s*", "")
    if title == "" or title == folder then return folder end
    return L["%s (%s)"]:format(title, folder)
end

local function ConflictTitle() return AddOnTitle(CONFLICT_ADDON) end

ns.ConflictTitle = ConflictTitle

-- EnableAddOn／DisableAddOn 的 character 參數要傳 GUID（暴雪插件列表就是傳 UnitGUID）。
-- 傳角色名字有的角色會靜默無效 —— 停用沒生效、重載後又偵測到衝突，彈窗無限循環。
local function AddOnCharacter()
    local ok, guid = pcall(UnitGUID, "player")
    if ok and type(guid) == "string" and not (ns.IsSecret and ns.IsSecret(guid)) and guid ~= "" then return guid end
    return UnitName("player")
end
ns.AddOnCharacter = AddOnCharacter

-- 停用一律是**全帳號**（DisableAddOn 不帶 character ＝ 所有角色）。三個呼叫端都是帳號層的決定：
-- 互斥彈窗的二選一（改用本插件 → 停對方；保留對方 → 停本插件）、登入時停掉已從套組移除的
-- 舊天空騎術插件。以前只停目前這隻角色，結果每換一隻角色彈窗都再跳一次，第二次起的第一顆
-- 按鈕是「重新匯入」，一按就把上一隻調好的匯入設定檔覆寫回 Ayije 的版本。
-- 保險照留：全帳號呼叫後確認目前這隻真的關了，還沒關就再補一次帶 GUID 的角色層級停用
-- —— 這裡沒生效的代價是重載後又偵測到衝突、彈窗無限循環。
local function DisableAddOns(folders)
    local who = AddOnCharacter()
    for _, name in ipairs(folders) do
        pcall(C_AddOns.DisableAddOn, name)
        local ok, state = pcall(C_AddOns.GetAddOnEnableState, name, who)
        if ok and type(state) == "number" and state > 0 then
            pcall(C_AddOns.DisableAddOn, name, who)
        end
    end
end

-- 留下本插件的選項（停用的不是本插件自己）時，舊的天空騎術插件也一起停用（見下面「舊的天空騎術插件」）
local function DisableAndReload(folders)
    local list, keepsUs = {}, true
    for _, name in ipairs(folders) do
        list[#list + 1] = name
        if name == ADDON then keepsUs = false end
    end
    if keepsUs and ns.falconLoaded then list[#list + 1] = ns.FALCON_FOLDER end
    DisableAddOns(list)
    ReloadUI()
end
ns.DisableAndReload = DisableAndReload

-- 二選一彈窗。不用共用層的 W.CreateChoicePopup，原因有二：
--
-- 1. 那支會把彈窗登記進 UISpecialFrames（按 ESC 關）。暴雪的 CloseAllWindows 會把清單裡的
--    框全部 Hide，而它在登入過程裡不只一個觸發點（UIParent 的 OnShow、PLAYER_CONTROL_LOST、
--    全螢幕面板）——PLAYER_LOGIN 開的彈窗會在玩家看到之前就被收掉，之後也不會再開，
--    結果就是「兩支同時開著卻沒有任何提示」。這是非選不可的決定，不給 ESC 關。
-- 2. 三個選項都會重載介面，玩家要先看懂每顆按鈕會發生什麼才按得下去。橫排按鈕塞不下說明，
--    所以改成直排：一顆按鈕、底下一行灰字講後果。直排的按鈕也不怕歐語的長字串溢出。
--
-- 對方的存檔裡有這隻角色的設定時，最上面多一顆主按鈕「匯入」（Core/Import.lua）：讀它的、
-- 寫我們的、停用它、重載；這時其餘按鈕都是一般樣式（一組按鈕只有一個主動作）。
local conflictPopup

local function BuildConflictPopup()
    local W, P = ns.W, ns.P
    local WIDTH, PAD, GAP, BTN_H = 460, 16, 12, 24
    local short = CONFLICT_ADDON
    local Import = ns.Import
    local canImport = Import and Import.Available and Import.Available()

    local choices = {}
    if canImport then
        local again = Import.Imported() ~= nil
        local desc = L["Copies every %s profile into a new profile here (your existing profiles are left alone), then turns it off."]:format(short)
        if again then desc = desc .. " " .. L["Importing again replaces the profiles made by the last import."] end
        choices[#choices + 1] = {
            text = again and L["Re-import and switch to MiliUI"] or L["Import and switch to MiliUI"],
            desc = desc, color = "primary",
            onClick = function()
                local ok, err = xpcall(Import.FromAyije, geterrorhandler())
                if not ok and err then ns.Print(tostring(err)) end
            end,
        }
    end
    choices[#choices + 1] = {
        text = canImport and L["Switch to MiliUI without importing"] or L["Switch to MiliUI Cooldown Manager"],
        desc = L["Turns off %s. MiliUI Cooldown Manager keeps its current settings."]:format(short),
        color = canImport and "normal" or "primary",
        onClick = function() DisableAndReload(CONFLICT_FOLDERS) end,
    }
    choices[#choices + 1] = {
        text = L["Keep %s"]:format(short),
        desc = L["Turns off MiliUI Cooldown Manager. To switch later, re-enable it in the AddOns list."],
        color = "normal",
        onClick = function() DisableAndReload({ ADDON }) end,
    }

    local mask = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    mask:SetAllPoints(UIParent)
    mask:SetFrameStrata("FULLSCREEN_DIALOG")
    mask:SetFrameLevel(400)
    mask:EnableMouse(true)
    mask:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    mask:SetBackdropColor(0.15, 0.15, 0.15, 0.7)
    mask:Hide()

    local popup = W.CreateFrame(nil, UIParent, WIDTH, 100)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(410)
    popup:SetBackdropBorderColor(W.Accent(1))
    popup:SetPoint("CENTER")

    local inner = WIDTH - PAD * 2
    local msg = popup:CreateFontString(nil, "OVERLAY")
    msg:SetFontObject(W.fontNormal)
    msg:SetPoint("TOPLEFT", PAD, -PAD)
    msg:SetWidth(inner)
    msg:SetJustifyH("LEFT")
    local text = L["%s and MiliUI Cooldown Manager both take over Blizzard's Cooldown Manager, so only one can stay enabled. Pick the one to keep; the UI reloads right after."]:format(ConflictTitle())
    -- 舊的天空騎術插件也還載著：不另外跳第二個彈窗（兩個疊在一起），併進這一個——
    -- 留下本插件的兩個選項本來就會重新載入，DisableAndReload 順手停用它
    if ns.falconLoaded then
        text = text .. "\n\n" .. L["%s is now part of MiliUI Cooldown Manager: keeping MiliUI turns it off too."]:format(AddOnTitle(ns.FALCON_FOLDER))
    end
    msg:SetText(text)

    local descs, prev = {}, msg
    for _, c in ipairs(choices) do
        local b = W.CreateButton(popup, c.text, c.color, inner, BTN_H)
        b:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -GAP)
        b:SetScript("OnClick", function()
            popup:Hide()
            c.onClick()
        end)
        local d = popup:CreateFontString(nil, "OVERLAY")
        d:SetFontObject(W.fontSmall)
        d:SetTextColor(0.6, 0.6, 0.6)
        d:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4)
        d:SetWidth(inner)
        d:SetJustifyH("LEFT")
        d:SetText(c.desc)
        descs[#descs + 1] = d
        prev = d
    end

    -- 高度在 OnShow 量（字串換行後的高度要等字型就緒才準）
    popup:SetScript("OnShow", function(self)
        W.RefreshEdge(self)   -- W.CreateFrame 掛的 1px 外框重算被這個 SetScript 蓋掉，自己補叫
        mask:Show()
        local h = PAD * 2 + (msg:GetStringHeight() or 0)
        for _, d in ipairs(descs) do
            h = h + GAP + BTN_H + 4 + (d:GetStringHeight() or 0)
        end
        P.Height(self, math.ceil(h))
    end)
    popup:SetScript("OnHide", function() mask:Hide() end)
    popup:Hide()
    return popup
end

function ns.ShowConflictPopup()
    if not ns.W then return end
    conflictPopup = conflictPopup or BuildConflictPopup()
    conflictPopup:Show()
end

------------------------------------------------------------
-- 舊的天空騎術插件（資料夾名 Falcon）
--
-- 它的功能已經做進本插件（Modules/Skyriding.lua），套組也已經拿掉它；但用解壓縮覆蓋安裝的玩家本機可能還留著
-- 舊資料夾。登入時它還是載入狀態 ⇒ 幫玩家停用（不立刻重新載入）＋跳一個提醒，這次登入的天空騎術面板
-- 不啟動（ns.falconBlocked：SR.Active 永遠 false、hideCdm 不作用），免得畫面上兩條一起出現。
-- 沒載入（資料夾不在、或已經停用）就什麼都不做。它的存檔不讀、不匯入。
--
-- 跟冷卻管理器的互斥彈窗同時成立時不另外跳，併進那個彈窗（見 BuildConflictPopup）。
-- 提醒視窗跟互斥彈窗一樣**不登記 UISpecialFrames**（理由見上面互斥彈窗的註解）。
------------------------------------------------------------
ns.FALCON_FOLDER = "Falcon"

local function FalconLoaded()
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, ns.FALCON_FOLDER)
    return ok and loaded and true or false
end

local falconNotice

local function BuildFalconNotice()
    local W, P = ns.W, ns.P
    local WIDTH, PAD, GAP, BTN_W, BTN_H = 420, 16, 12, 120, 24
    local popup = W.CreateFrame(nil, UIParent, WIDTH, 100)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(410)
    popup:SetBackdropBorderColor(W.Accent(1))
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 120)

    local msg = popup:CreateFontString(nil, "OVERLAY")
    msg:SetFontObject(W.fontNormal)
    msg:SetPoint("TOPLEFT", PAD, -PAD)
    msg:SetWidth(WIDTH - PAD * 2)
    msg:SetJustifyH("LEFT")
    msg:SetText(L["%s is now part of MiliUI Cooldown Manager, so it has been turned off for you. After reloading, MiliUI Cooldown Manager shows the skyriding bars instead; adjust their position and look in /mcdm → \"%s\"."]
        :format(AddOnTitle(ns.FALCON_FOLDER), ns.SkyridingTitle and ns.SkyridingTitle() or L["Skyriding"]))

    -- 主按鈕在右（重新載入）、一般按鈕在左（稍後）
    local reload = W.CreateButton(popup, L["Reload"], "primary", BTN_W, BTN_H)
    W.FitButton(reload, BTN_W, BTN_H)
    reload:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -PAD, PAD)
    reload:SetScript("OnClick", function() ReloadUI() end)
    local later = W.CreateButton(popup, L["Later"], "normal", BTN_W, BTN_H)
    W.FitButton(later, BTN_W, BTN_H)
    later:SetPoint("RIGHT", reload, "LEFT", -8, 0)
    later:SetScript("OnClick", function() popup:Hide() end)

    -- 高度在 OnShow 量（字串換行後的高度要等字型就緒才準）
    popup:SetScript("OnShow", function(self)
        W.RefreshEdge(self)   -- W.CreateFrame 掛的 1px 外框重算被這個 SetScript 蓋掉，自己補叫
        P.Height(self, math.ceil(PAD * 2 + (msg:GetStringHeight() or 0) + GAP + BTN_H))
    end)
    popup:Hide()
    return popup
end

function ns.ShowFalconNotice()
    if not ns.W then return end
    falconNotice = falconNotice or BuildFalconNotice()
    falconNotice:Show()
end

------------------------------------------------------------
-- 引擎啟動（登入流程在 DB 就緒之後叫一次）
--
-- 順序有意義：Catalog（知道每條該有哪些 id）→ Viewers（開始掛暴雪檢視器，退避重試）
-- → Custom（自訂項目的事件）→ Glow（觸發發光的 manager 掛勾）→ Sound（讀取畫面靜音、光環格音效登記）
-- → Keybinds（綁定事件）
-- → Bars（容器與排程；Viewers 就緒時它會收到 ViewersReady）
-- → Interrupt／Resources／Pips／CustomBars／Castbar／FocusCastbar（資源條、自訂格子、自訂列、施法條、專注目標施法條：在 Bars 上登記自己的面板容器）
--   （CustomBars 後面接 ProcDeck（觸發牌堆的事件與存檔、疊在格子上的畫法）→ ProcDeckRows（觸發牌堆的列：也是面板））
-- → Assist（戰鬥輔助的輪詢與醒目標示）→ AssistIcon（下一招圖示：也是面板）→ Skyriding（天空騎術：也是面板）
-- → Visibility（alpha；面板排在條後面，資源條要讀核心技能的 alpha）
-- → Cursor（跟著游標的群組：要讀 Visibility 剛套好的 alpha 決定掛不掛 OnUpdate）。
-- 每一步各自隔離，一支拋錯不會讓後面的不啟動。
--
-- 設定檔／專精換了：清樣式簽章、重讀目錄、全部重排、重套 alpha——沒有任何選項要 /reload。
------------------------------------------------------------
local ENGINE = { "Catalog", "Viewers", "Custom", "Glow", "Sound", "Keybinds", "Bars",
                 "Interrupt", "Resources", "Pips", "CustomBars", "ProcDeck", "ProcDeckRows", "Castbar", "FocusCastbar", "Assist", "AssistIcon", "Skyriding", "MountSpecial",
                 "Visibility", "Cursor" }

local function RestyleAll(reason)
    if ns.Decorate then ns.Decorate.InvalidateAll() end
    if ns.Catalog then ns.Catalog.Refresh(reason) end
    if ns.Bars then
        if reason == "profile" and ns.Bars.OnProfileChanged then
            ns.Bars.OnProfileChanged()
        else
            ns.Bars.RelayoutAll(reason)
        end
    end
    if ns.Visibility then ns.Visibility.ApplyAll() end
end
ns.RestyleAll = RestyleAll

-- 引擎有一步起不來：把暴雪的冷卻管理器還給暴雪（半套的引擎會把 item 停在畫面外、沒有路徑放回來），
-- 聊天框印一行。只做一次（Viewers 的延後安裝失敗也走這裡）。
function ns.EngineFailed(names)
    ns.engineFailed = ns.engineFailed or {}
    for _, n in ipairs(names or {}) do ns.engineFailed[#ns.engineFailed + 1] = n end
    if ns.released then return end
    if ns.Bars and ns.Bars.ReleaseAll then
        xpcall(ns.Bars.ReleaseAll, ns.ReportError, "engine")
    end
    ns.Print(L["Failed to start (%s). Blizzard's Cooldown Manager has been handed back; type /mcdm debug for the error."]
        :format(table.concat(ns.engineFailed, ", ")))
end

function ns.StartEngine()
    local failed = {}
    for _, name in ipairs(ENGINE) do
        local mod = ns[name]
        if mod and mod.Init then
            local ok = xpcall(mod.Init, ns.ReportError)
            if not ok then failed[#failed + 1] = name end
        end
    end
    ns.RegisterCallback("ProfileChanged", "engine", function() RestyleAll("profile") end)
    ns.RegisterCallback("SpecChanged", "engine", function() RestyleAll("spec") end)
    if #failed > 0 then ns.EngineFailed(failed) end
end

------------------------------------------------------------
-- 登入流程
------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    -- 首領戰記錄器的函式級掃描：全域表掃不到我們的私有命名空間，登入時交出去（只登記）
    if traceProbe and traceProbe.AddRoot then pcall(traceProbe.AddRoot, "MCDM", ns) end
    ns.conflict = ns.conflict or ConflictLoaded()
    -- PLAYER_LOGIN 時每支插件都載完了，不必靠 OptionalDeps 排順序
    ns.falconLoaded = FalconLoaded()
    if ns.conflict then
        -- 其餘初始化全部不跑：沒有 DB、沒有事件、沒有掛勾
        ns.ShowConflictPopup()
        return
    end

    ns.RefreshSpec()
    local ok = xpcall(ns.DB.Init, ns.ReportError)
    if not ok then return end
    if ns.Diag then xpcall(ns.Diag.Attach, ns.ReportError, _G.MiliUI_CooldownManager_DB) end
    ns.Events.Start()
    ns.ready = true
    ns.Fire("Loaded")
    if ns.falconLoaded then
        ns.falconBlocked = true
        DisableAddOns({ ns.FALCON_FOLDER })
    end
    ns.StartEngine()
    if ns.falconBlocked then ns.ShowFalconNotice() end
end)
