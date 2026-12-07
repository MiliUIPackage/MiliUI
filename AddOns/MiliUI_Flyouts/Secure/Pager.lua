------------------------------------------------------------
-- 換頁狀態驅動器：主快捷列（ActionButton1..12）換頁／變形／潛行／載具／覆蓋列時，
-- 戰鬥中也即時把「不屬於這一頁」的 flyout 卸下、把屬於這一頁的掛上（地雷 18）。
--
-- 驅動器的值只是觸發器（Snippets.PAGER_DRIVER：每種狀況一個不同的值），頁碼由 root 的 page 子程序
-- 用動作列 API 算（順序同 Bars.PageFor）。_onstate 跑在 pager 自己身上，經 frameref 叫 root 的子程序，
-- 所以狀態全在 root。
--
-- 公開函式
--   Pager.Init()       建 pager、註冊驅動器（只能脫戰）。第一次佈置出 ≥1 個 flyout 時由 Layout 叫（決策 R1-3：
--                      沒建任何 flyout 的玩家不掛驅動器）；驅動器另外追寵物對戰（決策 R1-5）
--   Pager.Refresh()    脫戰重算一次（佈置的最後叫）
------------------------------------------------------------
local _, ns = ...

local Pager = {}
ns.Pager = Pager

local S = ns.Snippets
local Root = ns.Root

function Pager.Init()
    if Pager.frame or not Root.frame then return end
    local p = CreateFrame("Frame", S.PAGER, UIParent, "SecureHandlerStateTemplate")
    p:SetFrameRef("root", Root.frame)
    p:SetAttribute("_onstate-page", S.PAGER_STATE)
    Pager.frame = p
    -- 永恆版若沒有狀態驅動器（存在性檢查），主列的 flyout 就只在脫戰佈置時跟頁
    if RegisterStateDriver then
        local ok = pcall(RegisterStateDriver, p, "page", S.PAGER_DRIVER)
        Pager.driver = ok
    end
end

function Pager.Refresh()
    return Root.Sub("page")
end

