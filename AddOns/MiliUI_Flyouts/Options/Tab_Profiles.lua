------------------------------------------------------------
-- 「設定檔」分頁：切換、誰在用、新建／複製成新的／從別的複製／改名／刪除／清空（對照表 §1.3、§9.1）
--
-- 邏輯全在 Core/Profiles.lua（mgr，離線測過）；這裡只負責問與顯示。輸入與確認一律走自己的 Confirm（不用 StaticPopup）。
-- 所有操作戰鬥中拒絕（切設定檔要整套重新佈置）：按鈕與下拉反灰，mgr 也會再擋一次。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options
local Profiles = ns.Profiles

local tab, content
local useDD, users, copyDD, deleteDD, buttons = nil, nil, nil, nil, {}

local function Display(name) return Profiles.DisplayName(name) end

local function Items(op)
    local out = {}
    for _, n in ipairs(Profiles.mgr:Choices(op)) do out[#out + 1] = { text = Display(n), value = n } end
    return out
end

local function NameInput(title, initial, run)
    ns.Confirm.Show({
        text = title,
        input = {
            text = initial or "", max = Profiles.MAX_NAME,
            validate = function(v)
                local _, err = Profiles.mgr:CheckName(v, initial)
                if err then return Profiles.ErrorText(err) end
            end,
        },
        onAccept = function(v) Profiles.Do(run, v) end,
    })
end

local function Refresh()
    if not (tab and tab:IsShown()) then return end
    local mgr = Profiles.mgr
    local cur = mgr:ActiveName()
    local peace = not InCombatLockdown()
    useDD:SetItems(Items("use"))
    useDD:SetSelectedValue(cur)
    useDD:SetEnabled(peace)
    local list = mgr:Users(cur)
    users:SetText(#list > 0 and L["Also used by: %s"]:format(table.concat(list, ", ")) or L["No other character uses this profile."])
    copyDD:SetItems(Items("copyfrom"))
    copyDD:SetSelectedValue(nil)
    copyDD.text:SetText(L["Choose a profile"])
    copyDD:SetEnabled(peace)
    deleteDD:SetItems(Items("delete"))
    deleteDD:SetSelectedValue(nil)
    deleteDD.text:SetText(L["Choose a profile"])
    deleteDD:SetEnabled(peace)
    for _, b in ipairs(buttons) do
        b:SetEnabled(peace and (not b.needRename or mgr:CanRename()))
    end
end

local function Row(y, label, h)
    local fs = content:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontNormal)
    fs:SetJustifyH("RIGHT")
    fs:SetWidth(ns.WidgetsEnv.LABEL_W or 148)
    fs:SetPoint("TOPRIGHT", content, "TOPLEFT", ns.WidgetsEnv.LABEL_W or 148, y - 4)
    fs:SetText(label)
    return (ns.WidgetsEnv.LABEL_W or 148) + 12, y - (h or 30)
end

local function Note(y, text)
    local fs = content:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontSmall)
    fs:SetJustifyH("LEFT")
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", (ns.WidgetsEnv.LABEL_W or 148) + 12, y)
    fs:SetWidth(Options.FORM_W - (ns.WidgetsEnv.LABEL_W or 148) - 40)
    fs:SetText(text)
    return fs, y - fs:GetStringHeight() - 12
end

local function Button(x, y, text, color, onClick, needRename)
    local b = W.CreateButton(content, text, color, 120, 22)
    W.FitButton(b, 120, 22)
    b:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
    b:SetScript("OnClick", onClick)
    b.needRename = needRename
    buttons[#buttons + 1] = b
    return b
end

local function Init()
    if tab then return end
    local scroll
    tab, scroll = Options.MakeFormTab(L["Profiles"])
    content = CreateFrame("Frame", nil, scroll.child)
    content:SetPoint("TOPLEFT")
    content:SetSize(Options.FORM_W, 1)
    local y = -6

    local title = W.CreateGroupLabel(content, L["Current profile"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 26
    local x
    x, y = Row(y, L["Profile"])
    useDD = W.CreateDropdown(content, 240, {}, function(value)
        if value then Profiles.Do("Use", value) end
        Refresh()
    end)
    useDD:SetPoint("TOPLEFT", content, "TOPLEFT", x, y + 30)
    users, y = Note(y, "")
    users:SetWordWrap(true)
    local _
    _, y = Note(y, L["Each character starts on its own profile. Pick your class or Default to share the same settings between characters. Profiles hold settings only: your flyouts are on the Your flyouts tab."])

    local mgr = Profiles.mgr
    local bx = x
    local b = Button(bx, y, L["New"], "normal", function()
        NameInput(L["Name for the new, empty profile:"], nil, "Create")
    end)
    bx = bx + b:GetWidth() + 6
    b = Button(bx, y, L["Copy to new"], "normal", function()
        NameInput(L["Name for the copy of this profile:"], nil, "Copy")
    end)
    bx = bx + b:GetWidth() + 6
    Button(bx, y, L["Rename"], "normal", function()
        local cur = mgr:ActiveName()
        ns.Confirm.Show({
            text = L["New name for this profile:"],
            input = { text = cur, max = Profiles.MAX_NAME,
                validate = function(v)
                    local _, err = mgr:CheckName(v, cur)
                    if err then return Profiles.ErrorText(err) end
                end },
            onAccept = function(v) Profiles.Do("Rename", v) end,
        })
    end, true)
    y = y - 30
    _, y = Note(y, L["Built-in profiles (your character, your class, Default) can't be renamed."])

    y = y - 6
    title = W.CreateGroupLabel(content, L["Other profiles"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 26
    x, y = Row(y, L["Copy from"])
    copyDD = W.CreateDropdown(content, 240, {}, function(value)
        if not value then return end
        ns.Confirm.Show({
            text = L["Replace everything in this profile with a copy of \"%s\"?"]:format(Display(value)),
            note = L["Its settings and pick keys overwrite this profile's. Your flyouts aren't affected."],
            accept = L["Copy"], danger = true,
            onAccept = function() Profiles.Do("CopyFrom", value) end,
            onCancel = Refresh,
        })
    end)
    copyDD:SetPoint("TOPLEFT", content, "TOPLEFT", x, y + 30)
    x, y = Row(y, L["Delete"])
    deleteDD = W.CreateDropdown(content, 240, {}, function(value)
        if not value then return end
        ns.Confirm.Show({
            text = L["Delete the profile \"%s\"?"]:format(Display(value)),
            warn = L["This can't be undone."],
            note = L["Characters using it go back to their own profile."],
            accept = L["Delete"], danger = true,
            onAccept = function() Profiles.Do("Delete", value); Refresh() end,
            onCancel = Refresh,
        })
    end)
    deleteDD:SetPoint("TOPLEFT", content, "TOPLEFT", x, y + 30)
    _, y = Note(y, L["Your character's own profile can't be deleted, only reset."])

    y = y - 6
    title = W.CreateGroupLabel(content, L["Reset"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 26
    Button((ns.WidgetsEnv.LABEL_W or 148) + 12, y, L["Reset this profile"], "red", function()
        ns.Confirm.Show({
            text = L["Reset this profile?"],
            warn = L["Every setting goes back to default. This can't be undone."],
            note = L["Your flyouts aren't affected."],
            accept = L["Reset"], danger = true,
            onAccept = function() Profiles.Do("Reset") end,
        })
    end)
    y = y - 34
    content:SetHeight(-y + 10)
    scroll:SetContentHeight(-y + 10)
    Options.Refreshers({ Refresh })
end

ns.RegisterCallback("ShowOptionsTab", "profilesTab", function(id)
    if id ~= "profiles" then if tab then tab:Hide() end return end
    Init()
    tab:Show()
    Refresh()
end)
