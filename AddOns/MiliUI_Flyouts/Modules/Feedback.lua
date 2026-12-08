------------------------------------------------------------
-- 成功回饋（決策 R2-2）：建立、加入成功時在落點閃一下，第一次建立另在聊天教下一步
--
-- 「+」放下之後格子消失、宿主邊多一個小箭頭——第一次用的人分不出成功了沒有；戰鬥中丟到關著的 grip 上更明顯。
--   新建／還原／加到關著的選單  宿主四周一圈（Skin.RingColor：黑框白、職業色邊職業色、原生金）＋圖示上一層白色薄膜，0.45 秒淡掉
--   加到開著的選單              剛放進去的那一顆上一層白色薄膜，0.35 秒淡掉
-- 全部畫在我們自己的普通框上（grip 與圖示的美術層底下），用 AnimationGroup 淡出：播完就停，不掛 OnUpdate、
-- 不留任何東西在跑；戰鬥中也能播（不碰保護框）。顏色只換明暗、照目前外觀。
--
-- 觸發
--   插件側：Layout.Edit 的 opts.feedback（Drop 的「+」格、選單預覽、還原）→ Feedback.Done
--   片段側：OnChanged(f, "add"|"replace"|"swap", 第幾格)（戰鬥中的拖放）
--
-- 公開函式
--   Feedback.Done(fly, kind, at)      kind："new"|"add"；at＝放進 entries 的第幾筆（沒有就閃宿主）
--   Feedback.Host(f)／Feedback.Entry(f, i)   直接閃（i＝選單上的第幾顆）
--   Feedback.played                   播過幾次 { host, entry }（測試用）
------------------------------------------------------------
local _, ns = ...

local Feedback = {}
ns.Feedback = Feedback

local P, Frames, Root = ns.P, ns.Frames, ns.Root
local WHITE = ns.Media.WHITE8X8

Feedback.played = { host = 0, entry = 0 }

local HOST_TIME, ENTRY_TIME = 0.45, 0.35

-- 淡出動畫：播完就藏（AnimationGroup 由遊戲驅動，不是我們的 OnUpdate）。
-- 播到一半被停（遊戲在框變不可見時會停掉動畫：選單剛閃完就關、宿主換頁、grip 卸下）也要藏起來——
-- 只認 OnFinished 的話，框會以 alpha 1 留著，下次選單打開、grip 再出現時那層白膜／外圈就卡在上面（審查 F3-3）
local function Fader(frame, duration)
    local ag = frame.CreateAnimationGroup and frame:CreateAnimationGroup()
    if not ag then return nil end
    local a = ag:CreateAnimation("Alpha")
    if a then
        a:SetFromAlpha(1)
        a:SetToAlpha(0)
        a:SetDuration(duration)
        if a.SetSmoothing then a:SetSmoothing("OUT") end
    end
    local function Done() frame:Hide() end
    ag:SetScript("OnFinished", Done)
    ag:SetScript("OnStop", Done)
    frame:SetScript("OnHide", function() if ag:IsPlaying() then ag:Stop() end end)
    return ag
end

-- 先停舊的（OnStop 會藏框）再顯示、再播；沒有動畫可用就不顯示（不留一層不會消失的膜）
local function Play(frame)
    local ag = frame.mfFade
    if not ag then return end
    ag:Stop()
    frame:SetAlpha(1)
    frame:Show()
    ag:Play()
end

------------------------------------------------------------
-- 宿主
------------------------------------------------------------
local hostFx = {}      -- [f] = { frame, ring = {4}, wash }

local function HostFx(f)
    local fx = hostFx[f]
    if fx then return fx end
    local set = Frames.Get(f)
    if not set then return nil end
    local frame = CreateFrame("Frame", nil, Frames.Art(set.grip))
    frame:EnableMouse(false)
    frame:Hide()
    fx = { frame = frame, ring = {} }
    for i = 1, 4 do
        local t = P.NoSnap(frame:CreateTexture(nil, "OVERLAY", nil, 7))
        t:SetTexture(WHITE)
        fx.ring[i] = t
    end
    local wash = P.NoSnap(frame:CreateTexture(nil, "OVERLAY", nil, 6))
    wash:SetTexture(WHITE)
    wash:SetBlendMode("ADD")
    fx.wash = wash
    frame.mfFade = Fader(frame, HOST_TIME)
    hostFx[f] = fx
    return fx
end

function Feedback.Host(f)
    local name = Root.Get("host" .. f)
    local host = name and _G[name]
    local fx = host and HostFx(f)
    if not fx then return end
    -- 外圈 2px（照框自己的有效縮放換算，.claude/notes/wow-1px-border-rules.md）貼著宿主外緣
    local px = P.Pixel(2, fx.frame)
    local t, b, l, r = fx.ring[1], fx.ring[2], fx.ring[3], fx.ring[4]
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", host, "TOPLEFT", -px, 0); t:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", px, 0); t:SetHeight(px)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", host, "BOTTOMLEFT", -px, 0); b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", px, 0); b:SetHeight(px)
    l:ClearAllPoints(); l:SetPoint("TOPRIGHT", host, "TOPLEFT", 0, 0); l:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", 0, 0); l:SetWidth(px)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0); r:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0); r:SetWidth(px)
    local cr, cg, cb = ns.Skin.RingColor()
    for _, tex in ipairs(fx.ring) do tex:SetVertexColor(cr, cg, cb, 1) end
    fx.wash:ClearAllPoints()
    fx.wash:SetAllPoints(host)
    fx.wash:SetVertexColor(1, 1, 1, 0.35)
    Feedback.played.host = Feedback.played.host + 1
    Play(fx.frame)
end

------------------------------------------------------------
-- 選單裡的一顆
------------------------------------------------------------
function Feedback.Entry(f, i)
    local e = Frames.Entry(f, i)
    if not e then return end
    local frame = e.mfFlash
    if not frame then
        frame = CreateFrame("Frame", nil, Frames.Art(e))
        frame:SetAllPoints(e)
        frame:EnableMouse(false)
        frame:Hide()
        local wash = P.NoSnap(frame:CreateTexture(nil, "OVERLAY", nil, 7))
        wash:SetAllPoints(e)
        wash:SetTexture(WHITE)
        wash:SetBlendMode("ADD")
        wash:SetVertexColor(1, 1, 1, 0.5)
        frame.mfFade = Fader(frame, ENTRY_TIME)
        e.mfFlash = frame
    end
    Feedback.played.entry = Feedback.played.entry + 1
    Play(frame)
end

------------------------------------------------------------
-- 觸發
------------------------------------------------------------
local function Flash(f, i)
    if i and Root.Get("open") == f and i <= (Root.Get("count" .. f) or 0) then
        Feedback.Entry(f, i)
    else
        Feedback.Host(f)
    end
end

-- 第一次建好：教下一步（只一次，帳號層）
local function Teach()
    local db = ns.db
    if not db or db.taught then return end
    db.taught = true
    ns.Print(ns.L["Done! Click the button (or press its key) to open the menu, then press 1, 2, 3 to use an icon."])
end

function Feedback.Done(fly, kind, at)
    local f = fly and ns.Layout.IndexOf(fly)
    if not f then return end
    local i
    if at then
        for k, orig in ipairs(ns.Layout.rt.vis[f] or {}) do
            if orig == at then i = k; break end
        end
    end
    Flash(f, i)
    if kind == "new" then Teach() end
end

ns.OnStart("ui", function()
    Root.On("OnChanged", function(f, why, i)
        if why == "add" or why == "replace" or why == "swap" then Flash(f, i) end
    end)
end)
