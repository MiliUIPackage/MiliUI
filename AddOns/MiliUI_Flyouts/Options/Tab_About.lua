------------------------------------------------------------
-- 「關於」分頁：聲明、版本、指令、/mfly debug 的全文（可全選複製，回報問題用）
--
-- 聲明照 DESIGN 開頭：受 Fallen's Flyouts（作者 justawower）啟發，本插件不含它的程式碼、文字或美術。
-- （TOC Notes、README、這一頁是套組慣例裡唯一可以寫出第三方名字的地方。）
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options

local tab, box

local function Init()
    if tab then return end
    tab = Options.NewTabFrame()
    local title = W.CreateSectionTitle(tab, L["About"], 700 - 32)
    title:SetPoint("TOPLEFT", 16, -14)
    local text = tab:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(W.fontNormal)
    text:SetPoint("TOPLEFT", 24, -48)
    text:SetWidth(700 - 48)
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
    local label = W.CreateGroupLabel(tab, L["Report for bug reports"])
    label:SetPoint("TOPLEFT", 16, y)
    local note = tab:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetPoint("TOPLEFT", 24, y - 18)
    note:SetWidth(700 - 48)
    note:SetJustifyH("LEFT")
    note:SetText(L["Select all and copy it when reporting a problem. It has no character or realm names."])
    box = W.CreateCopyBox(tab, 700 - 48, 150, function()
        return ns.Diag and table.concat(ns.Diag.Lines(), "\n") or ""
    end, L["Select all"])
    box:SetPoint("TOPLEFT", 24, y - 40)
end

ns.RegisterCallback("ShowOptionsTab", "aboutTab", function(id)
    if id ~= "about" then if tab then tab:Hide() end return end
    Init()
    box:Refresh()
    tab:Show()
end)
