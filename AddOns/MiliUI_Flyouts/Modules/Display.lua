------------------------------------------------------------
-- 圖示上顯示什麼：圖示、冷卻（含充能）、明暗、數量、射程、鍵位文字（對照表 §5）
--
-- 12.x 秘密值（技能 wow-121-migration）：當傳遞者不當讀取者。冷卻走 duration 物件
-- （SetCooldownFromDurationObject 吃秘密），起始／長度的舊路徑包 pcall、失敗就清掉；數量原樣交給 SetText
-- （包 pcall）；可用性與射程是秘密 → Actions 已經換成 nil（當可用／不知道）。
-- 12.2：SetDesaturated 不收秘密布林 —— 這裡只傳明文（A.Have 的結果）。
--
-- 成本（DESIGN §7）：
--   * 冷卻類高頻事件**只在有選單開著時註冊**，關了就取消；事件不直接畫，標記後下一幀合併畫一次
--     （按鍵的施法會同步派送事件，直接在 OnEvent 裡畫等於跑在暴雪的 secure 堆疊裡，入口 2）
--   * 射程 0.2 秒一次，掛在 ns.Metro 上、跟選單可見度綁在一起（沒開就沒有 ticker）
--   * 熱路徑（Update／Range）不配置 table、不做字串格式化
--
-- 戰鬥中不讀宿主：這裡只碰自己的框與動作的資料（Actions），選單上有什麼看 entry 的屬性（Layout.EntryAt）。
--
-- 公開函式
--   Display.Refresh(f)         重畫第 f 個的圖示與鍵位文字（內容或鍵變了）
--   Display.Update(f)          冷卻／明暗／數量（狀態變了）
--   Display.Range(f)           射程
--   Display.KeyText(key) → s   鍵的短名（遊戲的 GetBindingText 短版）
------------------------------------------------------------
local _, ns = ...

local Display = {}
ns.Display = Display

local A, Root, Frames, Layout = ns.Actions, ns.Root, ns.Frames, ns.Layout
local P = ns.P
local pcall, type = pcall, type
local MAX = ns.Model.MAX

local USABLE   = { 1, 1, 1 }
local NO_MANA  = { 0.5, 0.5, 1 }
local UNUSABLE = { 0.4, 0.4, 0.4 }
local RANGE_DOT = RANGE_INDICATOR or "●"

------------------------------------------------------------
-- 建框上的東西（每顆 entry 一次）
------------------------------------------------------------
local function Build(e)
    local icon = P.NoSnap(e:CreateTexture(nil, "ARTWORK"))
    icon:SetAllPoints(e)
    e.mfIcon = icon

    local cd = CreateFrame("Cooldown", nil, e, "CooldownFrameTemplate")
    cd:SetAllPoints(e)
    cd:SetDrawBling(false)
    cd:SetDrawEdge(false)
    cd:SetSwipeColor(0, 0, 0, 0.64)
    e.mfCooldown = cd

    -- 充能回復：只畫邊緣那條線（跟暴雪快捷列一樣），不蓋住圖示
    local ch = CreateFrame("Cooldown", nil, e, "CooldownFrameTemplate")
    ch:SetAllPoints(e)
    ch:SetDrawSwipe(false)
    ch:SetDrawBling(false)
    ch:SetDrawEdge(true)
    ch:SetHideCountdownNumbers(true)
    e.mfCharge = ch

    -- 文字在美術層（冷卻轉圈之上）
    local art = Frames.Art(e)
    art:SetFrameLevel(e:GetFrameLevel() + 3)
    local hk = art:CreateFontString(nil, "OVERLAY", ns.Media.HOTKEY_FONT)
    hk:SetPoint("TOPRIGHT", art, "TOPRIGHT", -1, -2)
    hk:SetPoint("TOPLEFT", art, "TOPLEFT", 1, -2)
    hk:SetJustifyH("RIGHT")
    hk:SetWordWrap(false)
    if hk.SetMaxLines then hk:SetMaxLines(1) end
    e.mfHotkey = hk

    local count = art:CreateFontString(nil, "OVERLAY", ns.Media.COUNT_FONT)
    count:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", -1, 2)
    count:SetJustifyH("RIGHT")
    e.mfCount = count
end

------------------------------------------------------------
-- 鍵位文字
------------------------------------------------------------
function Display.KeyText(key)
    if not key then return "" end
    if GetBindingText then
        local ok, text = pcall(GetBindingText, key, true)
        if ok and type(text) == "string" then return text end
    end
    return key
end

function Display.Refresh(f)
    local set = Frames.Get(f)
    if not set then return end
    local n = Root.Get("count" .. f) or 0
    for i = 1, MAX do
        local e = set.entries[i]
        if i <= n then
            local entry = Layout.EntryAt(f, i)
            e.mfEntry = entry
            if entry then e.mfIcon:SetTexture(A.Icon(entry)) else e.mfIcon:SetTexture(ns.Media.QUESTION) end
            local key = Root.Get("ek" .. f .. "_" .. i)
            e.mfKey = key
            e.mfHotkey:SetText(Display.KeyText(key))
            e.mfHotkey:SetTextColor(0.75, 0.75, 0.75)
        else
            e.mfEntry = nil
        end
    end
    Display.Update(f)
end

------------------------------------------------------------
-- 狀態
------------------------------------------------------------
local function SetCooldown(cd, how, a, b, c)
    if how == "duration" and a and cd.SetCooldownFromDurationObject then
        if pcall(cd.SetCooldownFromDurationObject, cd, a) then return end
    elseif how == "time" then
        if pcall(cd.SetCooldown, cd, a, b, c) then return end
    end
    cd:Clear()
end

local function Paint(e, hideLacking)
    local entry = e.mfEntry
    if not entry then return end
    SetCooldown(e.mfCooldown, A.Cooldown(entry))
    local ch = A.Charges(entry)
    if ch then SetCooldown(e.mfCharge, "duration", ch) else e.mfCharge:Clear() end
    local text = A.Count(entry)
    if text == nil or not pcall(e.mfCount.SetText, e.mfCount, text) then e.mfCount:SetText("") end
    local usable, noMana = A.Usable(entry)
    local have = A.Have(entry)
    local col = USABLE
    if have == false then col = UNUSABLE
    elseif noMana then col = NO_MANA
    elseif usable == false then col = UNUSABLE end
    e.mfIcon:SetVertexColor(col[1], col[2], col[3])
    e.mfIcon:SetDesaturated(have == false)
end

function Display.Update(f)
    local set = Frames.Get(f)
    if not set then return end
    local n = Root.Get("count" .. f) or 0
    for i = 1, n do Paint(set.entries[i]) end
end

function Display.Range(f)
    local set = Frames.Get(f)
    if not set then return end
    local n = Root.Get("count" .. f) or 0
    for i = 1, n do
        local e = set.entries[i]
        local entry = e.mfEntry
        if entry then
            local inRange = A.InRange(entry, "target")
            local hk = e.mfHotkey
            if inRange == false then
                if not e.mfKey then hk:SetText(RANGE_DOT) end
                hk:SetTextColor(1, 0.1, 0.1)
            else
                if not e.mfKey then hk:SetText("") end
                hk:SetTextColor(0.75, 0.75, 0.75)
            end
        end
    end
end

------------------------------------------------------------
-- 只在選單開著時：事件、射程
------------------------------------------------------------
local HOT_EVENTS = {
    "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_USES",
    "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "ACTIONBAR_UPDATE_COOLDOWN", "PLAYER_TARGET_CHANGED",
}

local open
local dirty, rangeDirty, scheduled = false, false, false
local poll = ns.Metro.New(0.1, ns.ReportError)

local function Flush()
    scheduled = false
    if not open then return end
    if dirty then dirty = false; Display.Update(open) end
    if rangeDirty then rangeDirty = false; Display.Range(open) end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" then rangeDirty = true else dirty = true end
    if not scheduled then
        scheduled = true
        C_Timer.After(0, Flush)
    end
end)

local function Listen(on)
    for _, e in ipairs(HOT_EVENTS) do
        if on then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
end

local function OnOpen(f)
    open = f
    Display.Refresh(f)
    Display.Range(f)
    Listen(true)
    poll.Add("range", 0.2, function() if open then Display.Range(open) end end)
end

local function OnShut(f)
    if open ~= f then return end
    open = nil
    Listen(false)
    poll.Remove("range")
end

ns.RegisterCallback("FramesCreated", "Display", function(_, set)
    for i = 1, MAX do Build(set.entries[i]) end
end)

ns.OnStart("secure", function()
    Root.On("OnOpen", OnOpen)
    Root.On("OnShut", OnShut)
    -- 內容或鍵變了：重畫（片段回呼在戰鬥中也會來，這裡只畫自己的框）
    Root.On("OnChanged", function(f) Display.Refresh(f) end)
    Root.On("OnHome", function(f) Display.Refresh(f) end)
    -- 片段 place 把 entry 墊到 520 以上；冷卻是普通子框，跟著對齊（不然會掉到圖示底下看不到）
    Root.On("OnPlaced", function(f)
        local set = Frames.Get(f)
        if not set then return end
        for i = 1, MAX do
            local e = set.entries[i]
            local lv = e:GetFrameLevel()
            e.mfCooldown:SetFrameLevel(lv + 1)
            e.mfCharge:SetFrameLevel(lv + 2)
        end
    end)
end)

ns.RegisterCallback("Laid", "Display", function()
    local rt = Layout.rt
    for f = 1, rt.nfly do Display.Refresh(f) end
end)
