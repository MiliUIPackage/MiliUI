------------------------------------------------------------
-- 「一般」分頁：大小、背景、外觀、行為選項（對照表 §9.1 主頁；設定檔與按鍵另有分頁）
--
-- 戰鬥中：只動貼圖的（外觀、背景、顯示上次用的、射程染色、提示行、點外面關閉）照樣能改；
-- 會動 secure 狀態的（大小＝片段 place、隱藏沒有的／等級排序＝選單內容、連按兩次＝屬性）反灰（requires＝Options.PEACE）。
-- 「再按一次用上次的」開啟前先用自己的確認框講清楚副作用（地雷 35：開了之後宿主的鍵不再能關選單）。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options

local tab, scroll, refreshers
local lastKey

local COSMETIC = { skin = true, background = true, backAlpha = true, showLast = true, rangeTint = true,
                   hints = true, closeOutside = true }

local function RefreshAll()
    if refreshers then for _, fn in ipairs(refreshers) do fn() end end
end

local function Cosmetic()
    if ns.Skin then ns.Skin.ApplyAll() end
    if ns.HostOverlay then ns.HostOverlay.PaintAll() end
    local rt = ns.Layout.rt
    for f = 1, rt.nfly do
        if ns.HostOverlay then ns.HostOverlay.Refresh(f) end
        ns.Display.Update(f)
    end
    ns.Fire("SkinChanged")
end

local function Apply()
    local key = lastKey
    lastKey = nil
    if key and COSMETIC[key] then
        Cosmetic()
    else
        -- 整套佈置的 Laid 已經重畫外觀、疊圖、開著的選單：只差通知預覽（效能審查 L4）
        ns.Layout.All("options")
        ns.Fire("SkinChanged")
    end
    RefreshAll()
end

-- 外觀下拉
local function SkinItems()
    return {
        { text = L["Thin black border (default)"], value = "black" },
        { text = L["Class-colored border"], value = "class" },
        { text = L["Blizzard action button"], value = "blizzard" },
    }
end

------------------------------------------------------------
-- 自畫的列
------------------------------------------------------------
-- 「跟快捷鍵一樣大」：圖示 30 → 宿主 45（150%）
local function BuildMatch(parent, x, y)
    local b = W.CreateButton(parent, L["Match the action button"], "normal", 150, 22)
    W.FitButton(b, 150, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 3)
    b:SetScript("OnClick", function()
        if InCombatLockdown() or not ns.profile then return end
        ns.profile.size = ns.Shape.M.BASE / ns.Shape.M.ICON
        lastKey = "size"
        Apply()
    end)
    return 28, function() b:SetEnabled(not InCombatLockdown()) end
end

-- 外觀的小預覽：一組示意選單（三顆＋宿主），畫法走 Skin 的實際那一套，切外觀立刻跟著變。
-- 高度照最大的 200% 留（宿主 36 → 選單縮放 1.6，圖示＋上下邊約 58），大小拉到底也不會壓到下一列（審查 外觀 14）
local SAMPLE_ICONS = { 135808, 135812, 136075 }
local function BuildPreview(parent, x, y)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
    box:SetSize(260, 62)
    local host = ns.Skin.Cell(box)
    host:SetSize(36, 36)
    host:SetPoint("LEFT", box, "LEFT", 4, 0)
    local set = ns.Skin.Sample(box)
    local function Paint()
        ns.Skin.PaintCell(host, host, "icon", 136243, 1)
        ns.Skin.PaintSample(set)
        local shape = { side = "RIGHT", run = "RIGHT", mid = false }
        ns.Skin.LayoutSample(set, host, 3, shape, { size = ns.profile and ns.profile.size or 1 })
        for i = 1, 3 do ns.Display.SampleEntry(set.entries[i], SAMPLE_ICONS[i], tostring(i)) end
    end
    ns.RegisterCallback("SkinChanged", "generalPreview", function() if box:IsVisible() then Paint() end end)
    return 70, Paint
end

local CONTROLS = {
    { type = "header", label = L["Size and look"] },
    { type = "slider", key = "size", label = L["Menu size"], min = 0.5, max = 2, step = 0.05, scale = 100, requires = Options.PEACE },
    { type = "text",   label = L["100% matches Blizzard's own flyouts. The menu also follows the size of the button it opens from."] },
    { type = "custom", label = "", build = BuildMatch },
    { type = "dropdown", key = "skin", label = L["Style"], items = SkinItems },
    { type = "custom", label = L["Preview"], build = BuildPreview },
    { type = "toggle", key = "background", label = L["Show the menu background"] },
    { type = "slider", key = "backAlpha", label = L["Background opacity"], min = 0, max = 1, step = 0.05, scale = 100, requires = Options.BACK },

    { type = "header", label = L["Behavior"] },
    { type = "toggle", key = "twice", label = L["Press the key again to use the last one"], requires = Options.PEACE },
    { type = "text",   label = L["While a menu is open, pressing its button's key again uses the one you picked last time."] },
    { type = "toggle", key = "showLast", label = L["Show the last one used on the button"] },
    { type = "text",   label = L["The action button shows the icon, cooldown and count of the one you used last. Clicking it still opens the menu."] },
    { type = "toggle", key = "hideLacking", label = L["Hide items you're out of"], requires = Options.PEACE },
    { type = "text",   label = L["Off: items you're out of stay in place, greyed out. On: they leave the menu and come back to the same spot when you get more."] },
    { type = "toggle", key = "closeOutside", label = L["Click outside to close"] },
    { type = "text",   label = L["Clicking anywhere else closes an open menu. Out of combat only: in combat the game doesn't let add-ons close it, so use its key, Esc, or the button."] },
    { type = "toggle", key = "rangeTint", label = L["Tint icons out of range"] },
    { type = "text",   label = L["Off: only the key text turns red, like Blizzard's action bars. On: the whole icon turns red."] },
    { type = "toggle", key = "hints", account = true, label = L["Show hints in tooltips"] },
    { type = "text",   label = L["The grey lines at the bottom of tooltips that explain dragging and right-clicking. This one is shared by all characters."] },
}

-- 等級排序只在永恆版有意義（正式服沒有法術等級，決策 A3-11）
if ns.IS_FOREVER then
    table.insert(CONTROLS, 16, { type = "toggle", key = "keepRanks", label = L["Keep spell ranks in order"], requires = Options.PEACE })
    table.insert(CONTROLS, 17, { type = "text", label = L["Different ranks of the same spell stay in rank order, moving only among the spots they already take."] })
end

local function Init()
    if tab then return end
    tab, scroll = Options.MakeFormTab(L["General"])
    local ctx = Options.MakeCtx(Apply)
    local rawSet = ctx.set
    ctx.set = function(spec, value)
        -- 「再按一次用上次的」：開之前先確認（副作用講清楚），取消就維持關
        if spec.key == "twice" and value and not (ns.profile and ns.profile.twice) then
            ns.Confirm.Show({
                text = L["Turn on \"Press the key again to use the last one\"?"],
                note = L["Use Esc or click the button to close a menu instead."],
                warn = L["Once this is on, a button's key no longer closes its menu: pressing it again uses the last one instead."],
                accept = L["Turn on"],
                onAccept = function()
                    if InCombatLockdown() then return end
                    ns.profile.twice = true
                    lastKey = "twice"
                    Apply()
                end,
                onCancel = RefreshAll,
            })
            return
        end
        lastKey = spec.key
        rawSet(spec, value)
    end
    local _
    _, refreshers = Options.BuildScrollBody(scroll, CONTROLS, ctx)
    Options.Refreshers(refreshers)
end

ns.RegisterCallback("ShowOptionsTab", "generalTab", function(id)
    if id ~= "general" then if tab then tab:Hide() end return end
    Init()
    RefreshAll()
    tab:Show()
end)
