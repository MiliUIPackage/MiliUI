------------------------------------------------------------
-- 設定視窗：骨架在共用層（W.CreateOptionsWindow），這裡只寫差異。第一次開才建（DESIGN §6.5、§7）
--
-- 分頁：說明（第一頁）／一般／按鍵／自動／設定檔／關於；各分頁檔自己訂 ShowOptionsTab、懶初始化。
--
-- 戰鬥中（決策 A4-3）：共用骨架的戰鬥遮罩會蓋住整面；這支插件「戰鬥中能做什麼」本來就是設定頁要講的事，
-- 所以視窗照樣能開能看，只有會動 secure 狀態的控件反灰（表單 spec 的 requires = Options.PEACE），
-- 頂端一條紅字用共用層語系契約的「戰鬥中無法變更設定」。做法：骨架建完把我們自己面板上的 combatMask 欄位清掉
-- （骨架只在有這個欄位時才蓋遮罩），改聽 PLAYER_REGEN_* 自己重畫各分頁。
--
-- 公開
--   Options.Open(tabId)；Options.panel；Options.FORM_W
--   Options.MakeCtx(apply) → ctx      讀寫目前設定檔；虛擬鍵 "__peace"（脫戰）、"__back"（背景開著而且脫戰…見下）
--   Options.PEACE / Options.BACK      requires 用的 spec
--   Options.Refreshers(list)          登記一組 refresher：設定檔切換、進出戰鬥時重跑
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W

ns.Options = {}
local Options = ns.Options

local PANEL_W, PANEL_H = 700, 500
local FORM_W = 640

Options.FORM_W = FORM_W
Options.PEACE = { key = "__peace" }
Options.BACK = { key = "__back" }

-- 虛擬鍵：不在設定檔裡，給表單引擎的 requires 閘用
local PSEUDO = {
    __peace = function() return not InCombatLockdown() end,
    __back = function(p) return p.background ~= false end,
}

function Options.MakeCtx(apply)
    return {
        get = function(spec)
            local v = PSEUDO[spec.key]
            if v then return v(ns.profile or {}) end
            if spec.account then return ns.db[spec.key] end
            return ns.profile and ns.profile[spec.key]
        end,
        set = function(spec, value)
            if PSEUDO[spec.key] then return end
            if spec.account then ns.db[spec.key] = value; return end
            if ns.profile then ns.profile[spec.key] = value end
        end,
        apply = apply,
    }
end

-- refresher 清單：設定檔切換、進出戰鬥時要重畫的（各分頁登記自己的）
local lists = {}
function Options.Refreshers(list)
    lists[#lists + 1] = list
end
local function RefreshEverything()
    for _, list in ipairs(lists) do
        for _, fn in ipairs(list) do xpcall(fn, ns.ReportError) end
    end
end
Options.RefreshEverything = RefreshEverything

local banner
local function SyncCombat()
    if banner then banner:SetShown(InCombatLockdown()) end
    if Options.panel and Options.panel:IsShown() then RefreshEverything() end
end

local win = W.CreateOptionsWindow({
    name     = "MiliUIFlyouts_Options",
    width    = PANEL_W, height = PANEL_H, formW = FORM_W,
    title    = function() return ns.PREFIX_COLOR .. L["MiliUI Flyouts"] .. "|r  v" .. ns.VERSION end,
    position = function() return ns.db.optionsWindow end,
    tabMinW  = 74,
    tabs = {
        { id = "guide",    label = L["How to use"] },
        { id = "general",  label = L["General"] },
        { id = "keys",     label = L["Keys"] },
        { id = "auto",     label = L["Automatic"] },
        { id = "profiles", label = L["Profiles"] },
        { id = "about",    label = L["About"] },
    },
    defaultTab  = "guide",
    onSelectTab = function(id) ns.Fire("ShowOptionsTab", id) end,
    beforeOpen  = function() return ns.db ~= nil and not ns.dormant end,
    onShow = function()
        SyncCombat()
        ns.Fire("OptionsShown")
    end,
    onHide = function()
        ns.Fire("OptionsHidden")
    end,
    onBuilt = function(_, panel)
        Options.panel = panel
        -- 戰鬥遮罩改成頂端一條紅字（檔頭）
        panel.combatMask = nil
        banner = CreateFrame("Frame", nil, panel)
        banner:SetPoint("TOPLEFT", 4, -30)
        banner:SetPoint("TOPRIGHT", -4, -30)
        banner:SetHeight(20)
        banner:SetFrameLevel(panel:GetFrameLevel() + 150)
        local bg = banner:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.30, 0.05, 0.05, 0.92)
        local text = banner:CreateFontString(nil, "OVERLAY")
        text:SetFontObject(W.fontNormal)
        text:SetTextColor(1, 0.85, 0.85)
        text:SetPoint("CENTER")
        text:SetText(L["Can't change settings during combat"])
        banner:Hide()
        panel:HookScript("OnEvent", function() SyncCombat() end)
    end,
})

Options.NewTabFrame     = win.NewTabFrame
Options.MakeFormTab     = win.MakeFormTab
Options.BuildScrollBody = win.BuildScrollBody
Options.CurrentTab      = win.CurrentTab

function Options.Open(tabId)
    win.Open(tabId)
end

function Options.IsShown()
    return Options.panel ~= nil and Options.panel:IsShown()
end

ns.RegisterCallback("ProfileChanged", "Options", function()
    if Options.IsShown() then RefreshEverything() end
end)
ns.RegisterCallback("Laid", "Options", function()
    if Options.IsShown() then ns.Fire("OptionsLaid") end
end)
