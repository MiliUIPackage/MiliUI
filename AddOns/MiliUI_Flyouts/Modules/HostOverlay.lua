------------------------------------------------------------
-- 宿主上的東西：grip 的箭頭（開／關／滑過／按下）、宿主外圈的開啟提示
--
-- A2 只做箭頭與外圈；名稱、自訂圖、「上次用的」是 A3（結構留在 HostOverlay.Parts：每個 flyout 一張表，
-- 之後的疊圖照同一個掛法加欄位：都畫在 grip 的美術層上、錨到宿主，**不寫暴雪按鈕的任何欄位**）。
--
-- 掛法：grip 是宿主的子框（片段 home 時 SetParent），宿主藏起來 grip 跟著藏、縮放跟著宿主。
-- 箭頭與外圈畫在 grip 的美術層（Frames.Art，普通子框）——戰鬥中換宿主、換方向時改位置不會被擋；
-- 外圈的貼圖錨到宿主本身（錨點是單向的：我們的框錨到暴雪的框，不會讓暴雪的框多受限制）。
-- 戰鬥中插件 Lua 不讀宿主：宿主是誰、在哪一邊，全部來自片段的回呼（OnHome／OnPlaced）。
--
-- 箭頭：兩條 CreateLine 的 V，指向選單開出去的方向；開著時反過來指。線粗是圖記（P.Scale，跟著按鈕縮放）。
-- 外圈：宿主四周 1px（P.Pixel，照 grip 自己的有效縮放），滑過 grip 或選單開著時亮。
--
-- 公開函式
--   HostOverlay.Parts[f]          { art, arrow = { l1, l2 }, ring = { 4 條 }, side, host, open, hover, down }
--   HostOverlay.Refresh(f)        依狀態重畫
------------------------------------------------------------
local _, ns = ...

local HostOverlay = {}
ns.HostOverlay = HostOverlay

local P, Frames, Root = ns.P, ns.Frames, ns.Root
local WHITE = ns.Media.WHITE8X8

local Parts = {}
HostOverlay.Parts = Parts

-- 方向 → 箭頭尖端的單位向量
local DIR = { TOP = { 0, 1 }, BOTTOM = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

local function Build(f, set)
    local grip = set.grip
    local art = Frames.Art(grip)
    local l1 = art:CreateLine(nil, "OVERLAY")
    local l2 = art:CreateLine(nil, "OVERLAY")
    local ring = {}
    for i = 1, 4 do
        local t = P.NoSnap(art:CreateTexture(nil, "OVERLAY"))
        t:SetTexture(WHITE)
        t:Hide()
        ring[i] = t
    end
    local part = { art = art, arrow = { l1, l2 }, ring = ring, side = "TOP" }
    Parts[f] = part
    -- 按下的樣子不掛 OnMouseDown／OnMouseUp：排在 secure 點擊前面的插件 Lua 會把那次點擊染髒
    -- （.claude/notes/wow-121-addon-code-in-secure-stack.md 入口 7）。改聽全域滑鼠事件，只在滑過箭頭時聽；
    -- 在別處放開也收得到（地雷 40：箭頭卡在按下的樣子）
    local watch = CreateFrame("Frame")
    watch:SetScript("OnEvent", function(w, event)
        if event == "GLOBAL_MOUSE_DOWN" then
            if part.hover then part.down = true; HostOverlay.Refresh(f) end
        else
            part.down = false
            if not part.hover then w:UnregisterAllEvents() end
            HostOverlay.Refresh(f)
        end
    end)
    grip:HookScript("OnEnter", function()
        part.hover = true
        watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
        watch:RegisterEvent("GLOBAL_MOUSE_UP")
        HostOverlay.Refresh(f)
    end)
    grip:HookScript("OnLeave", function()
        part.hover = false
        watch:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        if not part.down then watch:UnregisterAllEvents() end
        HostOverlay.Refresh(f)
    end)
end

local function LayoutRing(part)
    local host = part.host and _G[part.host]
    if not host then return end
    local px = P.Pixel(1, part.art)
    local t, b, l, r = part.ring[1], part.ring[2], part.ring[3], part.ring[4]
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", host, "TOPLEFT", -px, 0); t:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", px, 0); t:SetHeight(px)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", host, "BOTTOMLEFT", -px, 0); b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", px, 0); b:SetHeight(px)
    l:ClearAllPoints(); l:SetPoint("TOPRIGHT", host, "TOPLEFT", 0, 0); l:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", 0, 0); l:SetWidth(px)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0); r:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0); r:SetWidth(px)
end

function HostOverlay.Refresh(f)
    local part = Parts[f]
    if not part then return end
    local d = DIR[part.side] or DIR.TOP
    local dx, dy = d[1], d[2]
    if part.open then dx, dy = -dx, -dy end
    local grip = Frames.Get(f).grip
    local w, h = grip:GetWidth(), grip:GetHeight()
    -- V 的半寬沿邊、深度朝外；尺寸跟 grip（宿主寬的六成）走
    local span = (dx == 0) and w * 0.28 or h * 0.28
    local depth = span * 0.55
    local push = part.down and 1 or 0
    local tipx, tipy = dx * depth / 2, dy * depth / 2
    local bx, by = -dx * depth / 2, -dy * depth / 2
    local px, py = -dy * span, dx * span
    local l1, l2 = part.arrow[1], part.arrow[2]
    local art = part.art
    l1:SetStartPoint("CENTER", art, bx + px, by + py - push)
    l1:SetEndPoint("CENTER", art, tipx, tipy - push)
    l2:SetStartPoint("CENTER", art, bx - px, by - py - push)
    l2:SetEndPoint("CENTER", art, tipx, tipy - push)
    local th = P.Scale(2)
    local a = (part.hover or part.open) and 1 or 0.75
    if part.down then a = 0.6 end
    for _, l in ipairs(part.arrow) do
        l:SetThickness(th)
        l:SetColorTexture(1, 1, 1, a)
    end
    local lit = part.hover or part.open
    local cr, cg, cb = 1, 0.82, 0
    if ns.profile and ns.profile.skin == "class" then
        local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.playerClass]
        if cc then cr, cg, cb = cc.r, cc.g, cc.b end
    end
    for _, t in ipairs(part.ring) do
        t:SetVertexColor(cr, cg, cb, 0.9)
        t:SetShown(lit and part.host ~= nil)
    end
end

ns.RegisterCallback("FramesCreated", "HostOverlay", function(f, set) Build(f, set) end)

ns.OnStart("secure", function()
    Root.On("OnHome", function(f, name)
        local part = Parts[f]
        if not part then return end
        part.host = name
        LayoutRing(part)
        HostOverlay.Refresh(f)
    end)
    Root.On("OnUnhome", function(f)
        local part = Parts[f]
        if not part then return end
        part.host, part.open = nil, false
        HostOverlay.Refresh(f)
    end)
    Root.On("OnPlaced", function(f, side)
        local part = Parts[f]
        if not part then return end
        part.side = side
        LayoutRing(part)
        HostOverlay.Refresh(f)
    end)
    Root.On("OnOpen", function(f)
        local part = Parts[f]
        if part then part.open = true; HostOverlay.Refresh(f) end
    end)
    Root.On("OnShut", function(f)
        local part = Parts[f]
        if part then part.open = false; HostOverlay.Refresh(f) end
    end)
end)
