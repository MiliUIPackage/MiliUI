------------------------------------------------------------
-- 「關於」分頁：聲明、版本、指令、/mfly debug 的全文（可全選複製，回報問題用）
--
-- 聲明的原文在 DESIGN.md 開頭（啟發來源、不含它的程式碼／文字／美術）；顯示的句子在語系檔。
-- 程式註解不點名第三方插件（套組慣例），聲明只出現在給玩家看的字串、TOC Notes 與 README。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options

local tab, box

local function Init()
    if tab then return end
    tab = Options.NewTabFrame()
    local title = W.CreateSectionTitle(tab, L["About"], Options.PANEL_W - 32)
    title:SetPoint("TOPLEFT", 16, -14)
    local text = tab:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(W.fontNormal)
    text:SetPoint("TOPLEFT", 24, -48)
    text:SetWidth(Options.PANEL_W - 48)
    text:SetJustifyH("LEFT")
    text:SetSpacing(5)
    text:SetText(table.concat({
        ns.PREFIX_COLOR .. L["MiliUI Flyouts"] .. "|r  v" .. ns.VERSION,
        L["Stack spells, items, toys, mounts and macros on one action button and pick them from a small menu, in combat too."],
        "",
        L["Inspired by Fallen's Flyouts by justawower. Written from scratch: it contains none of that add-on's code, text or art."],
        "",
        L["Commands: |cffffd200/mfly|r opens this window, |cffffd200/mfly help|r lists the rest, |cffffd200/mfly debug|r shows the report below in chat."],
        L["Author: Mili (MiliUI package)"],
    }, "\n"))
    local y = -48 - text:GetStringHeight() - 18
    local label = W.CreateGroupLabel(tab, L["Bug report details"])
    label:SetPoint("TOPLEFT", 16, y)
    local note = tab:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetPoint("TOPLEFT", 24, y - 18)
    note:SetWidth(Options.PANEL_W - 48)
    note:SetJustifyH("LEFT")
    note:SetText(L["Select all and copy it when reporting a problem. It has no character or realm names."])
    box = W.CreateCopyBox(tab, Options.PANEL_W - 48, 150, function()
        -- 追蹤模式有記錄時接在後面（/mfly trace show 開的就是這頁）
        local lines = ns.Diag and ns.Diag.Lines() or {}
        if ns.Trace and ns.Trace.HasLines() then
            lines[#lines + 1] = ""
            for _, l in ipairs(ns.Trace.Lines()) do lines[#lines + 1] = l end
        end
        return table.concat(lines, "\n")
    end, L["Select all"])
    box:SetPoint("TOPLEFT", 24, y - 40)
end

ns.RegisterCallback("ShowOptionsTab", "aboutTab", function(id)
    if id ~= "about" then if tab then tab:Hide() end return end
    Init()
    box:Refresh()
    tab:Show()
end)
