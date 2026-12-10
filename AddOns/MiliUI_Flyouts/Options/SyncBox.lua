------------------------------------------------------------
-- 右鍵視窗（Options/IconWindow.lua）底部的「同步／獨立」那一列（決策 J-14）
--
-- 跟「你的彈出列」頁同一個狀態與切換（Modules/Library.lua）：同步中＝鏈結記號＋「與 X、Y 同步」＋「改成獨立」；
-- 獨立而且有來源＝「獨立」＋「跟 X 同步」；獨立沒有來源＝只寫「獨立」。切換是當下生效（不等「確定」），
-- 切完彈出列換了一份，所以圖示視窗照新的那一份重開（草稿還指著舊的那份，按確定會改錯對象）。
-- IconWindow 只有兩行掛接：Build 時 SyncBox.Build(f, 左邊的錨點)、Repaint 時 SyncBox.Paint(f, fly, draft)。
-- 草稿改過（名稱、提示、圖示、方向、鍵）還沒按確定：切換前先確認「會放棄還沒按確定的更動」（決策 K-9）
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local Library = ns.Library

local SyncBox = {}
ns.SyncBox = SyncBox

local LINK = "|TInterface\\Buttons\\UI-RefreshButton:12:12|t "

-- 切完照新的那一份重開（同一個編號：使用記錄的順序沒變）
local function Reopen(f)
    if not (f and ns.IconWindow) then return end
    ns.IconWindow.Close()
    ns.IconWindow.Open(f)
end

-- 草稿跟「現在存檔的樣子」比：一樣＝沒改過（shapeWarn 只是畫面上的紅字，不算）
local function Same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if k ~= "shapeWarn" and not Same(v, b[k]) then return false end end
    for k, v in pairs(b) do if k ~= "shapeWarn" and a[k] == nil and v ~= nil then return false end end
    return true
end

function SyncBox.Dirty(fly, draft)
    if not (draft and ns.IconWindow and ns.IconWindow.Draft) then return false end
    local f = ns.Layout.IndexOf(fly)
    return not Same(draft, ns.IconWindow.Draft(fly, f and ns.Layout.rt.vis[f]))
end

-- 草稿改過就先問；沒改過直接做
local function Guard(fly, draft, go)
    if not SyncBox.Dirty(fly, draft) or not ns.Confirm then return go() end
    ns.Confirm.Show({
        text = L["Switch now and drop the changes you haven't saved in this window?"],
        note = L["Switching takes effect right away and reopens this window on the new version."],
        accept = L["Switch"],
        onAccept = go,
    })
end

function SyncBox.Build(win, anchor)
    local W = ns.W
    local box = CreateFrame("Frame", nil, win)
    box:SetSize(280, 24)
    box:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
    box.text = box:CreateFontString(nil, "OVERLAY")
    box.text:SetFontObject(W.fontSmall)
    box.text:SetJustifyH("LEFT")
    box.text:SetWordWrap(false)
    box.text:SetPoint("LEFT", 0, 0)
    box.btn = W.CreateButton(box, L["Make separate"], "normal", 100, 22)
    box.btn:SetPoint("RIGHT", 0, 0)
    box.text:SetPoint("RIGHT", box.btn, "LEFT", -6, 0)
    -- 字被截掉時完整名單在提示
    local hit = CreateFrame("Frame", nil, box)
    hit:SetPoint("TOPLEFT", box.text, "TOPLEFT")
    hit:SetPoint("BOTTOMRIGHT", box.text, "BOTTOMRIGHT")
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if not box.full then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        ns.TipText(GameTooltip, box.full, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    win.syncBox = box
    return box
end

-- fly＝nil（自訂組合的視窗）：整列藏起來
function SyncBox.Paint(win, fly, draft)
    local box = win and win.syncBox
    if not box then return end
    if not (fly and ns.store and fly.id) then box:Hide(); return end
    local info = Library.SyncInfo(fly)
    local f = ns.Layout.IndexOf(fly)
    box.full = nil
    if info.synced then
        local names, cut = Library.NameList(info.others, 2)
        box.text:SetText(LINK .. L["Synced with %s"]:format(names))
        if cut then box.full = L["Synced with %s"]:format((Library.NameList(info.others, 99))) end
    elseif info.canSync then
        -- 按鈕只寫「同步」，跟誰同步寫在左邊的字與提示（決策 K-6）
        local names, cut = Library.NameList(info.srcUsers or {}, 2)
        box.text:SetText("|cff999999" .. L["Separate (copied from %s)"]:format(names) .. "|r")
        if cut then box.full = L["Separate (copied from %s)"]:format((Library.NameList(info.srcUsers or {}, 99))) end
    else
        box.text:SetText("|cff999999" .. L["Separate"] .. "|r")
    end
    if info.canDetach then
        box.btn:SetText(L["Make separate"])
        box.btn:SetScript("OnClick", function()
            Guard(fly, draft, function() if Library.Detach(fly) then Reopen(f) end end)
        end)
        box.btn:Show()
    elseif info.canSync then
        box.btn:SetText(L["Sync"])
        box.btn:SetScript("OnClick", function()
            Guard(fly, draft, function() Library.AskSync(fly, nil, function() Reopen(f) end) end)
        end)
        box.btn:Show()
    else
        box.btn:Hide()
    end
    box.btn:SetWidth(100)
    ns.W.FitButton(box.btn, 100, 22)
    box.btn:SetEnabled(not InCombatLockdown())
    box:Show()
end
