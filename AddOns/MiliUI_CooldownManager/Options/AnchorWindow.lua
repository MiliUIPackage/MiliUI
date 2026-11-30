------------------------------------------------------------
-- 錨定視窗：每條／每個面板「錨定」那一列的「設定」鈕開的小視窗（2026-10-12）
--
--   ns.AnchorWindow.Open(key)     開（已經開著就換成這一條）
--   ns.AnchorWindow.Close() ／ Refresh() ／ IsOpen() ／ Current()
--
-- 所有會錨定的東西都走這一支：四條內建檢視器、自訂圖示／長條群組、資源條、自訂格子（pips）、施法條、
-- 下一招圖示、天空騎術獨立擺放——表單上的入口都是 Specs.Anchor 的摘要列。
-- 資源列獨立擺放（"res:<key>"）的入口是資源條頁「這個專精要顯示哪些」每一列的「錨定」鈕：最上面多一列
-- 「獨立擺放」開關（寫 resources.detached[key].on），關著時下面每一列都蓋停用遮罩（Specs 的 disabled 機制：
-- 遮罩吃滑鼠，雙九宮格的格子點不到、整列變暗）。
--
-- 內容（由上到下，全部 spec，Specs.BuildForm 建）：
--   跟著哪條走     Specs.AnchorTargetSpec（候選＋寫入規則只有那一份）
--   框架名稱       選了「指定框架名稱」才有（Specs.FrameNameRow）
--   目前接到       單位框解析得到時一行灰字「目前接到：家名（框名）」（Anchor.Provider）；解析不到時黃字
--   錨點           共用層的錨點選擇器（Libs/MiliUIWidgets/AnchorPicker.lua，跟 MiliUI_UnitFrames 同一顆）：
--                  左九宮格＝這條的點、右九宮格＝目標的點，兩格一樣大、各掛真名；下面是結果示意圖（兩個框照實際
--                  長寬比）與一句話。列高固定。
--                  · 有錨定：左＝anchor.point、右＝anchor.relPoint
--                  · 「無」（自己的位置）：目標＝畫面。右＝pos.point（畫面的哪一點），改它時 x／y 換算、條在畫面上
--                    不動（EditMode/Geometry.lua 的 EM.RepointPos，跟 MiliUI_UnitFrames 同一條規則）；左＝版面算出來的
--                    錨點（ns.Bars.AnchorPoint，排列方向決定、圖示增減時那一邊不動），**鎖住只顯示**，底下一行灰字說明
--                  控件檔是新檔：只 /reload 不會載入（W.CreateAnchorPicker 是 nil）⇒ 這一列改成一句黃字叫玩家重開遊戲，
--                  其他列照常（不然 build 拋錯、整張表單建到一半，舊表單也收不掉，兩張疊在一起）
--   偏移           有錨定：anchor.x／y；「無」：pos.x／y（相對畫面的 pos.point）
--   兩行灰字       同邊排開；只有上下、左右相對的組合排開（Core/Layout.lua 的 AnchorSide 判法，不改）
--
-- 讀寫一律 spec root "bar@<key>"（Specs.MakeCtx 的 TargetOf → DB.ConfigTable：條 bars[key]、面板 profile[key]、
-- 獨立擺放的資源列 resources.detached[k]）；殼（Options/SettingsWindow.lua）的 configKey 省略＝每一列自己的 key。
-- 表單照形狀快取：key、有沒有錨定（兩種都有選擇器與偏移，但綁的表不同：anchor 還是 pos）、目標種類、
-- 解析得到不得到、整張錨定圖（候選清單過期就重建）、選擇器載入了沒有。
-- 值一改：Options.ApplyEngine("structure")＋ns.Fire("AnchorChanged", key)（各頁的摘要列重讀）。
-- 編輯模式拖了脫離錨定（BarMoved）、外部目標的解析結果變了、條被刪了：開著就重讀（形狀變了殼自己換表單）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L

local W = ns.W

local Options = ns.Options

ns.AnchorWindow = {}
local AW = ns.AnchorWindow

local WIDTH = 460         -- 控件欄要放得下 230 寬的下拉（歐語標籤欄 148）：4 + 148 + 12 + 230 + 10 ＋ 殼的內距與捲軸 48
local MAX_H = 600

local NOTE_GRAY = 0.65

local function Cfg(key) return ns.DB.ConfigTable(key) end
local function AnchorOf(key)
    local b = Cfg(key)
    return b and type(b.anchor) == "table" and b.anchor or nil
end

------------------------------------------------------------
-- 「目前接到：家名（框名）」（單位框解析得到時）
------------------------------------------------------------
local function ProviderText(key)
    local A = ns.Anchor
    local a = AnchorOf(key)
    if not (A and a) then return "" end
    local _, name = A.Resolve(a.to)
    if not name then return "" end
    local prov = A.Provider(a.to)
    if prov == "Blizzard" then prov = L["Blizzard"] end
    return L["Connected to: %s (%s)"]:format(prov or "?", name)
end

local function ProviderRow(key)
    return { type = "custom", noReset = true, h = 22, build = function(parent, x, y, width)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(W.fontSmall)
        fs:SetTextColor(NOTE_GRAY, NOTE_GRAY, NOTE_GRAY)
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
        fs:SetWidth(width)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetText(ProviderText(key))
        return math.max(22, (fs:GetStringHeight() or 14) + 10), function() fs:SetText(ProviderText(key)) end
    end }
end

------------------------------------------------------------
-- 錨點選擇器（共用層 W.CreateAnchorPicker）
------------------------------------------------------------
-- 示意圖要的長寬比：讀容器／目標框現在的尺寸。讀不到（還沒生出來、秘密值）給一個像樣的預設
local function SizeOfFrame(f, dw, dh)
    local S = ns.Secret
    local w, h
    if f and f.GetSize then
        local ok, fw, fh = pcall(f.GetSize, f)
        if ok and S and S.PlainNumber then w, h = S.PlainNumber(fw), S.PlainNumber(fh) end
    end
    if not (w and h and w > 1 and h > 1) then w, h = dw, dh end
    return { w, h }
end

local function TargetFrame(to)
    if type(to) ~= "string" then return nil end
    local A = ns.Anchor
    if A and A.IsExternal(to) then return (A.Resolve(to)) end
    return ns.Bars and ns.Bars.Get and ns.Bars.Get(to) or nil
end

-- 有錨定：這條的點 → 目標的點（anchor.point／relPoint）
local function AnchoredPicker(parent, width, ctx, key, pointSpec, relSpec)
    local Sp = ns.Specs
    local DP, DR = Sp.ANCHOR_DEFAULT_POINT, Sp.ANCHOR_DEFAULT_REL
    local names = Sp.ANCHOR_POINT_TEXT
    local function SelfName() return Sp.AnchorTargetLabel(key) end
    local function TargetName()
        local a = AnchorOf(key)
        return Sp.AnchorTargetLabel(a and a.to)
    end
    return W.CreateAnchorPicker(parent, {
        width = width,
        selfName = SelfName,
        targetName = TargetName,
        selfTitle = function() return L["%s's"]:format(SelfName()) end,
        targetTitle = function() return L["%s's"]:format(TargetName()) end,
        selfSize = function() return SizeOfFrame(ns.Bars and ns.Bars.Get and ns.Bars.Get(key), 160, 36) end,
        targetSize = function()
            local a = AnchorOf(key)
            return SizeOfFrame(TargetFrame(a and a.to), 200, 44)
        end,
        targetIsScreen = false,
        joinText = L["sits on →"],
        pointNames = names,
        sentence = function(p, r)
            return L["%s sits on %s."]:format(
                L["%s's %s"]:format(SelfName(), names[p] or p),
                L["%s's %s"]:format(TargetName(), names[r] or r))
        end,
        get = function()
            local a = AnchorOf(key)
            return a and a.point or DP, a and a.relPoint or DR
        end,
        set = function(p, r)
            local a = AnchorOf(key)
            if not a then return end
            if p ~= (a.point or DP) then ctx.set(pointSpec, p) end
            if r ~= (a.relPoint or DR) then ctx.set(relSpec, r) end
            ctx.apply()
        end,
    })
end

-- 版面算出來的錨點（Core/Bars.lua 的 B.AnchorPoint：排列方向決定，容器還沒生出來時 CENTER）
local function LayoutPoint(key)
    local B = ns.Bars
    return B and B.AnchorPoint and B.AnchorPoint(key) or "CENTER"
end

local function PosOf(key)
    local b = Cfg(key)
    return b and type(b.pos) == "table" and b.pos or nil
end

-- 「無」：這條（版面的點，鎖住）→ 畫面的 pos.point。改右格＝pos 整張換掉（點＋換算過的 x／y，畫面位置不變）
local function ScreenPicker(parent, width, ctx, key, posSpec)
    local Sp = ns.Specs
    local names = Sp.ANCHOR_POINT_TEXT
    local function SelfName() return Sp.AnchorTargetLabel(key) end
    local screen = L["Screen"]
    return W.CreateAnchorPicker(parent, {
        width = width,
        selfName = SelfName,
        targetName = screen,
        selfTitle = function() return L["%s's"]:format(SelfName()) end,
        targetTitle = L["%s's"]:format(screen),
        selfSize = function() return SizeOfFrame(ns.Bars and ns.Bars.Get and ns.Bars.Get(key), 160, 36) end,
        targetSize = function() return SizeOfFrame(UIParent, 1920, 1080) end,
        targetIsScreen = true,
        selfLocked = true,
        joinText = L["sits on →"],
        pointNames = names,
        sentence = function(p, r)
            return L["%s sits on %s."]:format(
                L["%s's %s"]:format(SelfName(), names[p] or p),
                L["%s's %s"]:format(screen, names[r] or r))
        end,
        get = function()
            local pos = PosOf(key)
            return LayoutPoint(key), pos and pos.point or "CENTER"
        end,
        set = function(_, r)
            if not Cfg(key) then return end
            local pos = PosOf(key)
            if r == (pos and pos.point or "CENTER") then return end
            local EM = ns.EditMode
            local new = EM and EM.RepointPos and EM.RepointPos(pos, r)
            if not new then return end
            -- refreshPage：殼延一幀重讀表單（形狀沒變＝原地 Refresh），偏移那兩格跟著換算後的值
            ctx.set(posSpec, new)
            ctx.apply()
        end,
    })
end

local function GridRow(key, root, gate)
    local Sp = ns.Specs
    local screen = AnchorOf(key) == nil
    local spec = { type = "custom", label = L["Anchor"], root = root, disabled = gate }
    if screen then
        -- 重設交給偏移那一列（整張 pos 回預設）：單獨重設 pos.point 不換算 x／y 會跳位置
        spec.noReset = true
    else
        local DP, DR = Sp.ANCHOR_DEFAULT_POINT, Sp.ANCHOR_DEFAULT_REL
        spec.path, spec.key, spec.level = "anchor.point", "anchor.point", "structure"
        spec.resettable, spec.resetPaths = true, { "anchor.point", "anchor.relPoint" }
        -- 預設表沒有錨定的（自訂群組…）重設成新錨定的預設：這條的上緣貼目標的下緣
        spec.fallbacks = { ["anchor.point"] = DP, ["anchor.relPoint"] = DR }
    end
    -- 點格子時寫的欄位（ctx.set 照 root／path 寫進 "bar@<key>"）
    local pointSpec = { root = root, path = "anchor.point", key = "anchor.point", level = "structure" }
    local relSpec   = { root = root, path = "anchor.relPoint", key = "anchor.relPoint", level = "structure" }
    local posSpec   = { root = root, path = "pos", key = "pos", level = "structure", refreshPage = true }
    spec.build = function(parent, x, y, width, ctx)
        local picker
        if screen then
            picker = ScreenPicker(parent, width, ctx, key, posSpec)
        else
            picker = AnchoredPicker(parent, width, ctx, key, pointSpec, relSpec)
        end
        picker:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
        return picker.height + 12, function() picker:Refresh() end
    end
    return spec
end

-- 選擇器的檔案（共用層的新檔）還沒載入：只 /reload 不會讀新加進 TOC 的檔
local function PickerLoaded()
    return type(W.CreateAnchorPicker) == "function"
end

------------------------------------------------------------
-- 表單
------------------------------------------------------------
local function Note(label) return { type = "text", label = label } end

-- 獨立擺放的資源列（"res:<key>"）：開關開著沒有
local function DetachedOn(key)
    local t = Cfg(key)
    return type(t) == "table" and t.on == true
end

local function Controls(key)
    local Sp = ns.Specs
    local root = "bar@" .. key
    local gate = Sp.AnchorCursorGate(key)
    local a = AnchorOf(key)
    local kind = a and ns.Anchor and ns.Anchor.Parse(a.to) or nil
    local list = {}
    if ns.DB.DetachedResource(key) then
        -- 最上面一列「獨立擺放」開關（寫 on）；關著時下面全部停用（看得到、不能改），值留著，打開回到上次的位置
        list[1] = { type = "toggle", root = root, path = "on", key = "on", label = L["Standalone"], level = "structure" }
        list[2] = Note(L["When on, this row leaves the resource bar and is placed by the anchoring below. It still shows and hides with the resource bar."])
        local cursorGate = gate
        gate = function(info)
            if cursorGate and cursorGate(info) then return true end
            return not DetachedOn(key)
        end
    end
    list[#list + 1] = Sp.AnchorTargetSpec(key, root, gate)
    if kind == "frame" then list[#list + 1] = Sp.FrameNameRow(key, gate) end
    if Sp.ExternalUnresolved(key) then
        list[#list + 1] = Sp.EmphasisNote(L["Not found, using its own position for now."])
    elseif kind == "unit" then
        list[#list + 1] = ProviderRow(key)
    end
    if not PickerLoaded() then
        -- 壞得明白：這一列換成黃字，其他列照常
        local note = Sp.EmphasisNote(L["The anchor picker is a new file: restart the game to load it (/reload isn't enough)."])
        note.label = L["Anchor"]
        list[#list + 1] = note
    else
        list[#list + 1] = GridRow(key, root, gate)
        if not a then
            list[#list + 1] = Note(L["This bar's own point follows its growth direction and can't be changed here."])
        end
    end
    if a then
        list[#list + 1] = { type = "numbers", root = root, label = L["Offset"], sub = "anchor", path = false,
            level = "structure", resetPaths = { "anchor.x", "anchor.y" }, fallback = 0, disabled = gate,
            fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } }
    else
        -- 自己的位置：相對畫面上 pos.point 那一點（設定頁「位置」那一列、拖曳、方向鍵改的同一組）
        list[#list + 1] = { type = "numbers", root = root, label = L["Offset"], sub = "pos", path = false,
            level = "structure", resetPaths = { "pos" }, disabled = gate,
            fields = { { key = "x", label = "X" }, { key = "y", label = "Y" } } }
    end
    list[#list + 1] = Note(L["Elements that follow the same side of the same bar stack outward instead of overlapping."])
    list[#list + 1] = Note(L["Only edge-to-opposite-edge pairs (top/bottom, left/right) stack; other pairs are placed exactly as chosen."])
    return list
end

-- 表單的形狀：有列會出現或消失的東西
local function Signature(key)
    local a = AnchorOf(key)
    local kind = a and ns.Anchor and ns.Anchor.Parse(a.to) or nil
    return table.concat({
        tostring(key),
        -- 獨立擺放的開關：一切換就重建表單（停用遮罩跟著換）
        ns.DB.DetachedResource(key) and (DetachedOn(key) and "on" or "off") or "-",
        -- 有沒有錨定：兩種都有選擇器與偏移，但綁的表不同（anchor／pos）、選擇器的目標不同（條／畫面）
        a and "a" or "-",
        PickerLoaded() and "p" or "-",
        kind or "-",
        ns.Specs.ExternalUnresolved(key) and "!" or "-",
        ns.Specs.AnchorGraphSig(),
    }, "|")
end

local function Title(key)
    return L["Anchoring: %s"]:format(ns.Specs.AnchorTargetLabel(key))
end

local win
win = ns.SettingsWindow.New({
    id        = "anchorwindow",
    width     = WIDTH,
    maxH      = MAX_H,
    controls  = Controls,
    signature = Signature,
    onApply   = function()
        Options.ApplyEngine("structure")
        -- 各頁的摘要列重讀；延一幀，不在按鈕的處理器裡換表單
        local key = win:Current()
        ns.Defer(function() if ns.Fire then ns.Fire("AnchorChanged", key) end end)
    end,
    -- PageChanged：設定視窗換到別頁（左欄、上方分頁、點畫面上的另一條）就收——留著的話標題還是上一條，
    -- 很容易以為在改現在這一頁（Options/Panel.lua 的 Options.ShowPage 發）
    hideOn    = { "OptionsHidden", "SpecChanged", "ProfileChanged", "PageChanged" },
})

function AW.Open(key)
    if type(key) ~= "string" or not Cfg(key) then return end
    win:Open(key, Title(key))
end

function AW.Close()
    win:Close()
end

function AW.IsOpen()
    return win:IsOpen()
end

function AW.Current()
    return win:IsOpen() and win:Current() or nil
end

function AW.Refresh()
    if not win:IsOpen() then return end
    local key = win:Current()
    if not Cfg(key) then win:Close() return end      -- 群組被刪了
    win:SetHeader(Title(key))                        -- 群組改名
    win:Refresh()
end

-- 編輯模式拖了就脫離錨定、外部目標的解析結果變了、條增刪改名：開著就重讀（延一幀，不在別人的處理器裡換表單）
local function Later() ns.Defer(AW.Refresh) end
ns.RegisterCallback("BarMoved", "anchorwindow", Later)
ns.RegisterCallback("AnchorTargetsChanged", "anchorwindow", Later)
ns.RegisterCallback("BarsListChanged", "anchorwindow", Later)

AW._Controls = Controls      -- 測試用（Tests/AnchorWindow_test.lua）
