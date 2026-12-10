------------------------------------------------------------
-- 放下後的小框（決策 J-12）：從別的角色的清單拉出來、放到按鈕接上之後，在那顆按鈕旁邊問一次「獨立／同步」
--
-- 狀態與逾時在 Modules/Library.lua（Library.prompt、PROMPT_SECS、進戰鬥收掉）；這裡只畫，收 PromptChanged。
-- 普通框：不是 secure、不用 StaticPopup、不搶鍵盤（不 EnableKeyboard）、只吃自己範圍的滑鼠。
-- 位置：照按鈕在 UIParent 的座標放在它旁邊（**不錨在暴雪按鈕上**——錨到保護框會被隱式保護，戰鬥中收不掉）；
-- 上、下、右、左依序找不蓋到別顆看得到的動作按鈕的那一側（Library.PromptSpot，決策 K-10），框盡量小（小字、窄）；
-- 層級 HIGH（快捷列是 MEDIUM）。HUD 皮：深底、1px 職業色邊（W.Stylize 走 P.Pixel）、直角、白字。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local Library = ns.Library

local SyncPrompt = {}
ns.SyncPrompt = SyncPrompt

local ui
local WIDTH = 200

local function Build()
    local W = ns.W
    local f = CreateFrame("Frame", "MiliUIFlyouts_SyncPrompt", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(50)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.playerClass]
    W.Stylize(f, { 0.1, 0.1, 0.1, 0.95 }, c and { c.r, c.g, c.b, 1 } or { 0, 0, 0, 1 })
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetFontObject(W.fontSmall)
    f.text:SetTextColor(1, 1, 1)
    f.text:SetJustifyH("LEFT")
    f.text:SetPoint("TOPLEFT", 8, -7)
    f.text:SetWidth(WIDTH - 16)
    f.separate = W.CreateButton(f, L["Separate"], "primary", 88, 20)
    W.FitButton(f.separate, 88, 20)
    f.separate:SetScript("OnClick", function() Library.Choose("separate") end)
    f.sync = W.CreateButton(f, L["Sync"], "normal", 88, 20)
    W.FitButton(f.sync, 88, 20)
    f.sync:SetScript("OnClick", function() Library.Choose("sync") end)
    f.sync:SetPoint("BOTTOMRIGHT", -8, 7)
    f.separate:SetPoint("RIGHT", f.sync, "LEFT", -6, 0)
    return f
end

local function Place(f, host)
    f:ClearAllPoints()
    local b = host and _G[host]
    local x, y, w, h
    if b then x, y, w, h = ns.Bars.Center(b) end
    if not (x and y) then
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        return
    end
    -- 看得到的動作按鈕（不含它自己）：小框不要蓋到它們
    local rects = {}
    ns.Bars.Each(function(other, name)
        if name ~= host and other:IsVisible() then
            local ox, oy, ow, oh = ns.Bars.Center(other)
            if ox then rects[#rects + 1] = { ox, oy, ow, oh } end
        end
    end)
    local cx, cy = Library.PromptSpot(x, y, w or 40, h or 40, f:GetWidth(), f:GetHeight(),
        UIParent:GetWidth(), UIParent:GetHeight(), rects)
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
end

function SyncPrompt.Paint()
    local p = Library.prompt
    if not p then
        if ui then ui:Hide() end
        return
    end
    if not ui then ui = Build() end
    local src = ns.store and ns.store:Get(p.src)
    local users = src and ns.store:Users(src.id) or {}
    if #users == 0 and src and src.owner then users = { src.owner } end
    ui.text:SetText(L["Sync this flyout with %s, or keep a separate copy on this character?"]:format((Library.NameList(users, 2))))
    ui:SetSize(WIDTH, ui.text:GetStringHeight() + 40)
    Place(ui, p.host)
    ui:Show()
end

function SyncPrompt.Frame() return ui end      -- 測試用

ns.RegisterCallback("PromptChanged", "SyncPrompt", function() SyncPrompt.Paint() end)
