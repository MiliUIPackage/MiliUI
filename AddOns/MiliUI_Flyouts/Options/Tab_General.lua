------------------------------------------------------------
-- 「一般」分頁：大小、背景、外觀、行為選項（對照表 §9.1 主頁；設定檔與按鍵另有分頁）
--
-- 小節：大小與外觀／行為／關閉選單（自動收起、點外面關閉；決策 I-1）／最近移除。
-- 戰鬥中：只動貼圖的（外觀、背景、顯示上次用的、射程染色、提示行、點外面關閉）照樣能改；
-- 會動 secure 狀態的（大小＝片段 place、隱藏用完的／等級排序＝選單內容、連按兩次＝屬性）反灰（requires＝Options.PEACE）；
-- 自動收起的開關與秒數也是屬性（片段的拍數）：開關反灰（PEACE），秒數滑桿另外要開關開著（Options.AUTOCLOSE；決策 I-2）。
-- 最下面是「最近移除」（決策 R2-1）：清單、還原鈕、自動接回的開關。
-- 「再按一次用上次的」開啟前先用自己的確認框講清楚副作用（地雷 35：開了之後宿主的鍵不再能關選單）。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options

local tab, scroll, refreshers
local lastKey

local COSMETIC = { skin = true, background = true, backAlpha = true, showLast = true, rangeTint = true,
                   hints = true, closeOutside = true }
local TRASH_ROW = 24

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
    elseif key == "autoClose" or key == "autoCloseOn" then
        -- 只有一個屬性（片段的拍數）：不整套佈置（滑桿每動一格都會走到；開關同一個屬性）
        if ns.profile then ns.Root.Guard("globals", function() ns.Layout.PublishGlobals(ns.profile) end) end
    elseif key == "autoBack" then
        if ns.Trash then ns.Trash.Invalidate() end
    elseif key == "size" then
        -- 只有大小：發佈一個值、重排掛著的，不整套佈置（滑桿每動一格都會走到，審查 2-2）
        ns.Layout.Resize()
        ns.Fire("SkinChanged")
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
-- 大小的兩個基準：跟快捷列按鈕一樣大（存檔值 1.5＝設定頁的 100%，預設）、跟遊戲內建的彈出列一樣大（存檔值 1）。
-- 按鈕是兩者之間的切換：現在已經跟快捷列一樣大，就提供「改成內建那麼大」，否則提供「改回跟快捷列一樣大」
local MATCH = ns.Shape.M.BASE / ns.Shape.M.ICON
local function IsMatched()
    local size = ns.profile and ns.profile.size or MATCH
    return math.abs(size - MATCH) < 0.01
end

local function BuildMatch(parent, x, y)
    local b = W.CreateButton(parent, L["Same size as the action bar"], "normal", 220, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 3)
    local shown
    local function Relabel()
        local matched = IsMatched()
        if matched == shown then return end
        shown = matched
        b:SetText(matched and L["Same size as Blizzard's flyouts"] or L["Same size as the action bar"])
        W.FitButton(b, 150, 22)
    end
    b:SetScript("OnClick", function()
        if InCombatLockdown() or not ns.profile then return end
        ns.profile.size = IsMatched() and 1 or MATCH
        lastKey = "size"
        Apply()
    end)
    Relabel()
    return 28, function() Relabel(); b:SetEnabled(not InCombatLockdown()) end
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
        ns.Skin.LayoutSample(set, host, 3, shape, { size = ns.profile and ns.profile.size or MATCH })
        for i = 1, 3 do ns.Display.SampleEntry(set.entries[i], SAMPLE_ICONS[i], tostring(i)) end
    end
    ns.RegisterCallback("SkinChanged", "generalPreview", function() if box:IsVisible() then Paint() end end)
    return 70, Paint
end

-- 最近移除：最多 DB.TRASH_MAX 列（圖示、名稱與顆數、還原鈕）；高度固定，空的時候一行灰字
local function BuildTrash(parent, x, y, width)
    local max = ns.DB.TRASH_MAX
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
    box:SetSize(width, TRASH_ROW * max)
    local empty = box:CreateFontString(nil, "OVERLAY")
    empty:SetFontObject(W.fontSmall)
    empty:SetTextColor(0.6, 0.6, 0.6)
    empty:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -4)
    empty:SetText(L["Nothing removed lately."])
    local rows = {}
    for i = 1, max do
        local r = CreateFrame("Frame", nil, box)
        r:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -(i - 1) * TRASH_ROW)
        r:SetSize(width, TRASH_ROW - 2)
        r.icon = ns.P.NoSnap(r:CreateTexture(nil, "ARTWORK"))
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.btn = W.CreateButton(r, L["Restore"], "normal", 84, 20)
        W.FitButton(r.btn, 84, 20)
        r.btn:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.btn:SetScript("OnClick", function() if r.index then ns.Trash.Restore(r.index) end end)
        r.text = r:CreateFontString(nil, "OVERLAY")
        r.text:SetFontObject(W.fontNormal)
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(false)
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.text:SetPoint("RIGHT", r.btn, "LEFT", -8, 0)
        rows[i] = r
    end
    local function Refresh()
        local list = ns.Trash and ns.Trash.List() or {}
        for i, r in ipairs(rows) do
            local item = list[i]
            r.index = item and i or nil
            if item then
                r.icon:SetTexture(ns.Actions.Icon(item.fly.main))
                r.text:SetText(L["%s (%d icons)"]:format(ns.Trash.Label(item.fly), #item.fly.entries))
                r.btn:SetEnabled(not InCombatLockdown())
            end
            r:SetShown(item ~= nil)
        end
        empty:SetShown(#list == 0)
    end
    ns.RegisterCallback("TrashChanged", "generalTrash", function() if box:IsVisible() then Refresh() end end)
    return TRASH_ROW * max, Refresh
end

local CONTROLS = {
    { type = "header", label = L["Size and look"] },
    -- 滑桿的 min／max／step 用「顯示單位」寫（共用層的規矩）：顯示值＝存檔值 × scale，100＝跟快捷列按鈕一樣大
    { type = "slider", key = "size", label = L["Menu size (%)"], min = 50, max = 150, step = 5, scale = 100 / MATCH, requires = Options.PEACE },
    { type = "text",   label = L["At 100% the menu is the same size as your action bar buttons. It also scales with the button it opens from."] },
    { type = "custom", label = "", build = BuildMatch },
    { type = "dropdown", key = "skin", label = L["Style"], items = SkinItems },
    { type = "custom", label = L["Preview"], build = BuildPreview },
    { type = "toggle", key = "background", label = L["Show the menu background"] },
    { type = "slider", key = "backAlpha", label = L["Background opacity"], min = 0, max = 1, step = 0.05, scale = 100, requires = Options.BACK },

    { type = "header", label = L["Behavior"] },
    { type = "toggle", key = "twice", label = L["Press the button's key again to reuse the last pick"], requires = Options.PEACE },
    { type = "text",   label = L["While a menu is open, pressing its button's key again uses the one you picked last time."] },
    { type = "toggle", key = "showLast", label = L["Show the last one used on the button"] },
    { type = "text",   label = L["The action button shows the icon, cooldown and count of the one you used last. Clicking it still opens the menu."] },
    { type = "toggle", key = "hideLacking", label = L["Hide items you're out of"], requires = Options.PEACE },
    { type = "text",   label = L["Off: items you're out of stay in place, greyed out. On: they leave the menu and come back to the same spot when you get more."] },
    { type = "toggle", key = "rangeTint", label = L["Tint icons out of range"] },
    { type = "text",   label = L["Off: only the key text turns red, like Blizzard's action bars. On: the whole icon turns red."] },
    { type = "toggle", key = "hints", account = true, label = L["Show hints in tooltips"] },
    { type = "text",   label = L["The grey lines at the bottom of tooltips that explain dragging and right-clicking. This one is shared by all characters."] },

    -- 關閉選單的兩種方式集中在一節（決策 I-1）。自動收起＝開關＋秒數（決策 I-2）：
    -- 勾選框顯示「實際有沒有效」（舊存檔的秒數 0 也算關）；打開時秒數是 0 就寫成預設；關掉時秒數留著
    { type = "header", label = L["Closing the menu"] },
    { type = "toggle", key = "autoCloseOn", label = L["Close by itself"], requires = Options.PEACE,
      get = function(p) return ns.DB.AutoCloseSecs(p) > 0 end,
      set = function(p, on)
          p.autoCloseOn = on and true or false
          if on and (tonumber(p.autoClose) or 0) <= 0 then p.autoClose = ns.DB.AUTOCLOSE_DEFAULT end
      end },
    { type = "text",   label = L["An open menu closes by itself when the mouse has been off it for a while. It waits while the mouse is on the menu or its button, or while you hold the button's key. Works in combat too."] },
    -- 下限 1（0 不再代表「關」，關是上面的勾選）；存檔是 0 的舊值顯示成打開時會用的預設
    { type = "slider", key = "autoClose", label = L["Seconds before it closes"], min = 1, max = 10, step = 1, requires = Options.AUTOCLOSE,
      get = function(p)
          local v = tonumber(p.autoClose) or 0
          return v > 0 and v or ns.DB.AUTOCLOSE_DEFAULT
      end },
    { type = "toggle", key = "closeOutside", label = L["Click outside to close"] },
    { type = "text",   label = L["Clicking anywhere else closes an open menu. Out of combat only: in combat the game doesn't let add-ons close it, so use its key, Esc, or the button."] },

    { type = "header", label = L["Recently removed"] },
    { type = "text",   label = L["A flyout that disappears (its button's spell was taken off the bar, or it went down to one icon) waits here. Restore puts it back. If its spell isn't on your bars, it goes on your cursor."] },
    { type = "custom", label = "", build = BuildTrash },
    { type = "toggle", key = "autoBack", label = L["Bring it back when its spell returns"] },
    { type = "text",   label = L["Put the spell back on a bar within 10 minutes and its flyout comes back by itself, once."] },
}

-- 等級排序只在永恆版有意義（正式服沒有法術等級，決策 A3-11）：插在「隱藏用完的物品」那一列的說明之後。
-- 照 key 找位置，不寫死索引（前面的列增減時不會插錯地方；決策 I-1）
if ns.IS_FOREVER then
    local at
    for i, spec in ipairs(CONTROLS) do
        if spec.key == "hideLacking" then at = i + 2 break end   -- 那一列＋它底下的說明
    end
    at = at or (#CONTROLS + 1)
    table.insert(CONTROLS, at, { type = "toggle", key = "keepRanks", label = L["Keep spell ranks in order"], requires = Options.PEACE })
    table.insert(CONTROLS, at + 1, { type = "text", label = L["Different ranks of the same spell stay in rank order, moving only among the spots they already take."] })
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
                text = L["Turn on \"Press the button's key again to reuse the last pick\"?"],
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
