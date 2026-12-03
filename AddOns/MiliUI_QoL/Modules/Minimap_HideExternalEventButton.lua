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
local ev = CreateFrame("Frame")

local function Apply()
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
            hidden:Hide()
        end
        if btn:GetParent() ~= hidden then btn:SetParent(hidden) end
    elseif hidden and btn:GetParent() == hidden then
        -- 只還原「我們搬走的」；從來沒搬過就一根手指都不碰
        btn:SetParent(bd)
    end
end

ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then ev:UnregisterEvent(event) end
    Apply()
end)
ev:RegisterEvent("PLAYER_LOGIN")

------------------------------------------------------------
-- 對內 API（給 Options/Controls.lua 用；走 ns，不開全域）
------------------------------------------------------------
ns.HideExternalEventButton = {
    -- 這個客戶端有沒有那顆按鈕（沒有就不列設定）
    Exists     = function() return Button() ~= nil end,
    IsEnabled  = IsEnabled,
    SetEnabled = function(v)
        if not ns.db then return end
        ns.db.hideExternalEventButton = v and true or false
        Apply()
    end,
}
