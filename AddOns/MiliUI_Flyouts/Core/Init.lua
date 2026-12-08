------------------------------------------------------------
-- MiliUI_Flyouts 命名空間與啟動流程
--
-- 這支插件把好幾個技能／物品／巨集疊在一顆快捷列按鈕上，點開成一排選單再挑。
-- 戰鬥中的開合、施法、加入、換位全部由脫戰時交給暴雪受限環境的片段在跑
-- （.claude/notes/wow-secure-flyout-pattern.md），插件 Lua 只負責脫戰佈置與事後畫外觀。
--
-- 啟動序（PLAYER_LOGIN，一次）：
--   1. ns.DB.Init()          SavedVariables 合併預設值、正規化
--      （戰鬥中登入＝戰鬥中 /reload：以下整段延到 PLAYER_REGEN_ENABLED）
--   2. 衝突閘：同類插件已載入 → 整支休眠（兩支會包同一批按鈕，誰吃到點擊不可預期）
--   3. ns.Profiles.Init()    綁定目前角色、決定用哪個設定檔
--   4. ns.OnStart 登記的函式依階段跑（見下），各自 xpcall 隔離
--   5. ns.Fire("Init")       給設定分頁等「只想知道啟動完了」的訂閱者
--
-- 階段（ns.STAGES，數字小的先跑；同階段照登記順序）：
--   data    資料層補完（例：自動 flyout 的種類表）—— 只碰 DB，不建框
--   secure  建 root（pager 與包宿主按鈕延到第一次佈置出 flyout）—— 只能脫戰（戰鬥中登入整段延後，見上）
--   layout  第一次佈置（A2）—— 用 chars[…].laid 先排出來，就緒重試在模組自己的 Metro 裡
--   ui      外觀、提示、「+」格等普通框（A3）
-- 為什麼分階段而不是照 TOC 順序叫：Modules 之間有前後依賴（佈置要等 root 建好、
-- 外觀要等佈置），TOC 順序是「定義」的順序，不該同時背負「啟動」的順序。
------------------------------------------------------------
local ADDON, ns = ...

-- 永恆版（WoW Forever，遊戲型別 camelot）：WOW_PROJECT_CAMELOT 只在永恆載入時才定義，
-- 正式服是 nil。詳見 .claude/notes/wow-forever-vs-retail-api.md
ns.IS_FOREVER = (WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
    or (WOW_PROJECT_FOREVER ~= nil and WOW_PROJECT_ID == WOW_PROJECT_FOREVER) or false

ns.ADDON_NAME = ADDON
ns.VERSION    = (C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"
ns.DB_VERSION = 1

-- player token 不受 12.1 身分限制，讀職業是安全的
ns.playerClass = select(2, UnitClass("player"))

-- 聊天前綴與設定視窗標題共用這一個色，跟 TOC 的 [彈出] 標籤同色（快捷列分類）
ns.PREFIX_COLOR = "|cff0099FF"

-- 除錯記錄的總閘。⚠ 呼叫端一律寫成 `if ns.DEBUG then ns.Debug(…) end`：
-- 參數（字串串接、format）在進函式之前就算好了，只在函式裡判斷等於沒省
ns.DEBUG = false

function ns.Print(...)
    print(ns.PREFIX_COLOR .. "[" .. ns.L["MiliUI Flyouts"] .. "]|r", ...)
end

function ns.Debug(...)
    print("|cff888888[mfly]|r", ...)
end

-- 紅字錯誤行（拒收、戰鬥中不能做）。畫面上方的紅字區會被戰鬥訊息洗掉，
-- 所以聊天也留一份；拖放的落點閃一下是 A3 的事
function ns.Warn(text)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, 0.25, 0.25)
    end
end

-- 游標位置（UIParent 座標）、游標下的框：Drop／Move／Turn／Layout_Events 共用（審查 2-5）
function ns.CursorXY()
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    if not (x and s and s > 0) then return nil end
    return x / s, y / s
end

function ns.MouseFoci()
    if GetMouseFoci then return GetMouseFoci() end
    if GetMouseFocus then return { GetMouseFocus() } end
end

-- 提示框的第一行：一律 ClearLines＋AddLine，不用 SetText（12.2 把 GameTooltip:SetText 標成保護函式，
-- 戰鬥中從插件呼叫會出事；審查 secure M7）。text 可能是秘密字串：AddLine 包 pcall，失敗就留空白一行
function ns.TipText(tip, text, r, g, b, wrap)
    tip:ClearLines()
    if text == nil or not pcall(tip.AddLine, tip, text, r or 1, g or 1, b or 1, wrap) then tip:AddLine(" ") end
end

-- 顯示我們自己叫出來的提示：先把提示框拉回 TOOLTIP 層再 Show。
-- 提示框的預設層本來就是 TOOLTIP，但實機（2026-12-09）看到「+」格的紅字說明被快捷列的圖示蓋住——
-- 提示框實際落在比快捷列按鈕還低的地方（owner 是我們那顆跟快捷列同層的框）。是誰把它降下去的沒查到，
-- 所以不賭：每次顯示都明確設回預設值。SetFrameStrata 對提示框不是保護函式；包 pcall 是防禁用物件。
function ns.TipShow(tip)
    if tip.SetFrameStrata then pcall(tip.SetFrameStrata, tip, "TOOLTIP") end
    tip:Show()
end

------------------------------------------------------------
-- 錯誤收集與封鎖動作攔截 —— 共用層 Libs/MiliUIWidgets/Errors.lua
--
-- 這支是真的會碰快捷列的插件：ADDON_ACTION_BLOCKED 點名我們時先懷疑自己
-- （.claude/notes/wow-actionbar-taint-blame.md）。攔截器記下來給 /mfly debug。
------------------------------------------------------------
ns.Errors.Install(function(line)
    ns.Print("|cffff5555" .. line .. "|r")
end)

------------------------------------------------------------
-- 啟動掛點
--
--   ns.OnStart(stage, fn)   stage 是 ns.STAGES 的名字之一；fn() 不收參數
--   ns.started              啟動跑完了沒（晚登記的直接當場跑，不會漏）
------------------------------------------------------------
ns.STAGES = { data = 1, secure = 2, layout = 3, ui = 4 }

local starters = {}
ns.started = false
ns.dormant = false

function ns.OnStart(stage, fn)
    local order = ns.STAGES[stage]
    if not order then error("MiliUI_Flyouts: unknown start stage " .. tostring(stage), 2) end
    if ns.started then
        if not ns.dormant then xpcall(fn, ns.ReportError) end
        return
    end
    starters[#starters + 1] = { order = order, seq = #starters + 1, fn = fn }
end

local function RunStarters()
    table.sort(starters, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.seq < b.seq
    end)
    for i = 1, #starters do
        xpcall(starters[i].fn, ns.ReportError)
    end
    starters = {}
end

------------------------------------------------------------
-- 衝突閘（決策 D2）
--
-- 同類插件跟我們都會用 WrapScript 包同一批動作按鈕的點擊處理器，兩層包裝誰先吃到點擊
-- 不可預期，而戰鬥中出事沒有補救的機會。所以偵測到就整支休眠，不建任何框。
-- 名單是資料：資料夾名稱，不是程式邏輯；顯示給玩家的名字從對方 TOC 讀。
------------------------------------------------------------
local CONFLICTS = { "FallensFlyouts" }

local function FindConflict()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return end
    for _, folder in ipairs(CONFLICTS) do
        if C_AddOns.IsAddOnLoaded(folder) then
            local title = C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(folder, "Title")
            return (type(title) == "string" and title ~= "") and title or folder
        end
    end
end

------------------------------------------------------------
-- 啟動
------------------------------------------------------------
-- ⚠ 戰鬥中 /reload：登入時可能已經在鎖定中，secure 階段的 SetAttribute／SetFrameRef 會被擋，而 Root.Init 只跑一次
--   ⇒ 整個啟動序延到脫戰（PLAYER_REGEN_ENABLED）才跑（審查 secure M3）。這段期間 ns.started 是 false，
--   各模組的事件處理器都會早退；玩家看到的是「這場戰鬥結束前 flyout 還沒出來」
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")

-- 衝突說明：登入印一次，之後每次想開設定（/mfly、收納區、米利UI選單）都再說一次——不然玩家只看到「點了沒反應」（審查 1-8）
function ns.PrintConflict()
    if not ns.conflict then return end
    ns.Print("|cffff5555" .. ns.L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."]:format(ns.conflict) .. "|r")
end

local function Start(self)
    local L = ns.L
    local other = FindConflict()
    if other then
        ns.dormant = true
        ns.started = true
        ns.conflict = other
        ns.PrintConflict()
        return
    end

    ns.Profiles.Init()
    RunStarters()
    ns.started = true
    ns.Fire("Init")

    -- 新手引導（需求 8）：不彈視窗，只在第一次載入時聊天說一行
    if not ns.db.seen then
        ns.db.seen = true
        C_Timer.After(5, function()
            ns.Print(L["Drag a spell over an action button and drop it on the + that appears to start a flyout. Type /mfly for help."])
        end)
    end
end

boot:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        ns.DB.Init()
        if InCombatLockdown() then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
    else
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    Start(self)
end)

_G.MiliUIFlyouts = ns
