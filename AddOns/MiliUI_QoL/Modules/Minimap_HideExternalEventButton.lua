------------------------------------------------------------
-- MiliUI_QoL: 隱藏小地圖上的外部活動連結按鈕（MinimapBackdrop.ExternalEventURLButton）
--
-- 國服客戶端的小地圖邊上有一顆點了會開外部活動網頁的按鈕，玩家想把它藏起來。
-- 其他地區的客戶端沒有這個框（或永遠不顯示），查不到就整支不做事。
--
-- ## 做法：reparent 到隱藏框，其餘一律不碰
--
--   * **不 Hide()**：按鈕自己的 Refresh 會依活動狀態 Show／Hide，比誰後叫到 Show 打不完。
--     搬到看不見的父層底下，它愛怎麼 Show 都畫不出來、也吃不到滑鼠。
--   * **不解事件**：UnregisterAllEvents 是單向的，取消勾選時還不回去（不知道原本登記了哪些）。
--     那幾個事件很少來，留著的成本可以忽略。
--   * **不寫它的欄位**（例如把 UpdateTransform 換成空函式）：暴雪框上寫欄位＝之後暴雪自己
--     呼叫到就帶著 taint 跑；而且回呼註冊時抓的是函式參照，事後換欄位通常也掐不斷。
--
-- 讀寫於 MiliUI_QoL_DB.hideExternalEventButton（boolean，預設 true；nil 視為 true）。
-- ⚠ 沒有國服客戶端可以實機驗證，按鈕的結構是照玩家提供的框名寫的。
------------------------------------------------------------
local _, ns = ...
if ns.legacyCore then return end

local function Button()
    local bd = _G.MinimapBackdrop
    local btn = bd and bd.ExternalEventURLButton
    if not btn or type(btn.SetParent) ~= "function" then return nil end
    if btn.IsForbidden and btn:IsForbidden() then return nil end
    return btn, bd
end

local function IsEnabled()
    -- 預設開啟：沒設過（nil）也算勾選，只有明確存成 false 才顯示按鈕
    return not ns.db or ns.db.hideExternalEventButton ~= false
end

local hidden            -- 隱藏用的父層，用到才建
local hooked            -- 已經掛過 SetParent 的那顆按鈕
local queued            -- 已經排了一次下一幀的 Apply
local returns = 0       -- 被別人搬回去、我們又搬走的次數（/mqol debug 看）
local ev = CreateFrame("Frame")
local Apply

-- 掛勾與事件都走這裡：**只排程，不當場動手**。SetParent 的掛勾跑在呼叫者的堆疊裡
-- （可能是暴雪的安全流程），在裡面同步再搬一次等於把我們的 taint 帶進去。
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Apply()
    end)
end

function Apply()
    local btn, bd = Button()
    if not btn then return end
    -- 普通框戰鬥中也能搬；萬一哪一版把它做成保護框，就等脫戰
    if InCombatLockdown() and btn:IsProtected() then
        ev:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if IsEnabled() then
        if not hidden then
            hidden = CreateFrame("Frame")
        end
        -- 每次都補一次：父層要是被誰 Show 起來，底下的按鈕就整顆現形
        hidden:Hide()
        -- 玩家回報（2026-12-10，國服）：出副本／過讀取畫面之後按鈕會自己回來，要取消再
        -- 勾選才藏得住＝有人在那之後把它搬離了隱藏父層。暴雪這一版的原始碼裡找不到
        -- 是誰（國服的版本可能不同），所以不猜來源：掛 SetParent，被搬走就排一次補搬。
        if hooked ~= btn then
            hooked = btn
            hooksecurefunc(btn, "SetParent", function(_, parent)
                if hidden and parent ~= hidden and IsEnabled() then
                    returns = returns + 1
                    Queue()
                end
            end)
        end
        if btn:GetParent() ~= hidden then btn:SetParent(hidden) end
    elseif hidden and btn:GetParent() == hidden then
        -- 只還原「我們搬走的」；從來沒搬過就一根手指都不碰
        btn:SetParent(bd)
    end
end

ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then ev:UnregisterEvent(event) end
    if event == "PLAYER_LOGIN" then Apply() else Queue() end
end)
ev:RegisterEvent("PLAYER_LOGIN")
-- 保險：每次過讀取畫面、活動連結狀態變動（按鈕自己的 Refresh 就是聽這個）都對一次帳。
-- 沒有那顆按鈕的客戶端 Apply 第一行就回去了。活動事件只有帶這個系統的版本才有，
-- 登記不存在的事件會報錯，所以包起來。
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "EXTERNAL_EVENT_URL_CHANGED")

------------------------------------------------------------
-- 對內 API（給 Options/Controls.lua 用；走 ns，不開全域）
------------------------------------------------------------
ns.HideExternalEventButton = {
    -- 這個客戶端有沒有那顆按鈕（沒有就不列設定）
    Exists     = function() return Button() ~= nil end,
    -- /mqol debug 用：按鈕現在掛在誰底下、看不看得到、被搬回去幾次
    DebugLine  = function()
        local btn, bd = Button()
        if not btn then return nil end
        local parent = btn:GetParent()
        local where = parent == hidden and "hidden" or parent == bd and "MinimapBackdrop"
            or (parent and (parent.GetName and parent:GetName() or tostring(parent))) or "nil"
        return ("eventButton: enabled=%s parent=%s shown=%s visible=%s hiddenShown=%s returns=%d"):format(
            tostring(IsEnabled()), where, tostring(btn:IsShown()), tostring(btn:IsVisible()),
            tostring(hidden and hidden:IsShown() or false), returns)
    end,
    IsEnabled  = IsEnabled,
    SetEnabled = function(v)
        if not ns.db then return end
        ns.db.hideExternalEventButton = v and true or false
        Apply()
    end,
}
