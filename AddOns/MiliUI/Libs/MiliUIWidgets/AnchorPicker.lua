------------------------------------------------------------
-- 錨點選擇器（雙九宮格 ＋ 結果示意圖 ＋ 一句話）
--
--   W.CreateAnchorPicker(parent, opts) → picker（Frame；picker.height 固定）
--
-- 回答的是 SetPoint(point, 目標, relPoint) 的那兩個點：「這個框的哪一點，貼在目標的哪一點」。
-- 版面由上到下（使用者定案的 B2）：
--   1. 左九宮格（自己的點，標題＝自己的名字、職業色）　灰字「貼在 →」　右九宮格（目標的點，標題灰字）
--      兩個九宮格一樣大。自己那格選中塗職業色、目標那格選中塗中性灰；滑過只換明暗。
--   2. 示意圖：深底一塊，目標畫成灰邊矩形、自己畫成職業色邊矩形（名字寫在裡面），照兩個點貼合的
--      位置擺、貼合點一個小方點。長寬比照 opts 給的實際尺寸等比縮小；目標四周留夠自己一整個框的
--      邊距，所以不管選哪一組點，自己都不會跑出示意區。目標是畫面時：目標幾乎填滿、自己在裡面。
--      示意圖**不畫位移**（位移會把自己推出示意區，而且這張圖要講的只是「哪個點貼哪個點」）。
--   3. 一句話：「寵物框架的右緣中點，貼在玩家框架的左緣中點。」
--
-- ⚠ 零語系 key：共用層的語系契約只有四個 key（README「L 只需要四個 key」）、不准擴充。
--   這裡用到的**所有**文字（名字、「貼在 →」、九個點的名字、那句話）都由呼叫端經 opts 傳進來。
--
-- opts（值都可以是函式，Refresh 時重讀——名字、尺寸、目標是不是畫面都可能變）：
--   width          number   可用寬度
--   selfName       string   自己的名字（寫在示意圖的自己矩形裡）
--   targetName     string   目標的名字（寫在示意圖的目標矩形裡）
--   selfTitle      string   左九宮格上方的標題（選用，預設 selfName）
--   targetTitle    string   右九宮格上方的標題（選用，預設 targetName）
--   selfSize       { w, h } 自己的實際尺寸（只取長寬比與相對大小）
--   targetSize     { w, h } 目標的實際尺寸（畫面就給 UIParent 的寬高）
--   targetIsScreen boolean  目標是整個畫面
--   joinText       string   兩個九宮格中間的灰字（「貼在 →」）
--   pointNames     table    九個點 → 名字
--   sentence       function(point, relPoint) → string（或直接給字串）
--   get            function() → point, relPoint
--   set            function(point, relPoint)
--   previewH       number   示意圖高度（選用，預設 110）
--   selfLocked     boolean  左九宮格（自己的點）鎖住、只顯示：不吃點擊、滑過不變亮，整格暗一階（選中的那格照樣
--                           塗色），看得出不能按。點右格時 set 收到的 point 就是 get 給的那一個。
--                           用在「自己的點由別的設定決定」的情況（例：冷卻管理器的條貼畫面時，點由排列方向決定）
--
-- picker:Refresh()          重讀值、名字、尺寸並重畫
-- picker:SetEnabled(on)     停用＝變暗、不吃點擊（不碰任何戰鬥中受限的滑鼠 API，只看旗標）
--
-- 1px 邊一律走 W.Stylize（P.Pixel ＋ NoSnapBackdrop，見 .claude/notes/wow-1px-border-rules.md），
-- 自己建的貼圖（貼合點）過 P.NoSnap。
------------------------------------------------------------
local _, ns = ...

local Env = ns.WidgetsEnv
local P = Env.P
local W = ns.W

local POINTS = {
    "TOPLEFT",    "TOP",    "TOPRIGHT",
    "LEFT",       "CENTER", "RIGHT",
    "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT",
}

local CELL, GAP = 20, 2
local SIDE = CELL * 3 + GAP * 2             -- 64：兩個九宮格一樣大
local TITLE_H, TITLE_GAP = 14, 4
local JOIN_PAD = 14                         -- 「貼在 →」左右各留
local ROW_GAP = 8                           -- 九宮格列 → 示意圖
local SENT_GAP = 6                          -- 示意圖 → 那句話
local PREVIEW_H = 110
local PREVIEW_MAX_W = 320
local PREVIEW_PAD = 6
local DOT = 5                               -- 貼合點邊長（標記，不是髮絲線）

-- 格子三態：只換明暗（.claude/skills/miliui-color-states）
local CELL_IDLE   = { 0.28, 0.28, 0.28, 1 }
local CELL_HOVER  = { 0.45, 0.45, 0.45, 1 }
local REL_ON      = { 0.78, 0.78, 0.78, 1 }  -- 目標那格選中：中性灰、明顯比閒置亮
local BLACK       = { 0, 0, 0, 1 }
local AREA_BG     = { 0.06, 0.06, 0.06, 1 }
local AREA_EDGE   = { 0.20, 0.20, 0.20, 1 }
local TARGET_BG   = { 0.17, 0.17, 0.17, 1 }
local TARGET_EDGE = { 0.60, 0.60, 0.60, 1 }
local SELF_BG     = { 0.10, 0.10, 0.10, 1 }  -- 不透明：疊在目標上時蓋住目標的名字，自己的名字才讀得到
local LOCKED_ALPHA = 0.55                    -- 鎖住的九宮格整格暗一階（只換明暗，不換色）
local GRAY = 0.65

local function V(x)
    if type(x) == "function" then return x() end
    return x
end

-- 點在矩形裡的位置（0＝左／下、1＝右／上）
local function FX(p)
    if p:find("LEFT") then return 0 end
    if p:find("RIGHT") then return 1 end
    return 0.5
end
local function FY(p)
    if p:find("TOP") then return 1 end
    if p:find("BOTTOM") then return 0 end
    return 0.5
end

local function Size(t, dw, dh)
    local w = type(t) == "table" and tonumber(t[1] or t.w) or nil
    local h = type(t) == "table" and tonumber(t[2] or t.h) or nil
    if not w or w <= 0 then w = dw end
    if not h or h <= 0 then h = dh end
    return w, h
end

local function SmallText(parent, gray)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.fontSmall)
    if gray then fs:SetTextColor(GRAY, GRAY, GRAY) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Grid(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(SIDE, SIDE)
    local cells = {}
    for i, p in ipairs(POINTS) do
        local b = CreateFrame("Button", nil, holder, "BackdropTemplate")
        b:SetSize(CELL, CELL)
        b:SetPoint("TOPLEFT", ((i - 1) % 3) * (CELL + GAP), -math.floor((i - 1) / 3) * (CELL + GAP))
        W.Stylize(b, CELL_IDLE, BLACK)
        b.point = p
        cells[i] = b
    end
    holder.cells = cells
    return holder
end

-- 示意圖裡的一個矩形（1px 邊＋名字）
local function Box(parent, bg, edge)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    W.Stylize(f, bg, edge)
    f.label = SmallText(f, false)
    f.label:SetJustifyH("CENTER")
    f.label:SetPoint("LEFT", 2, 0)
    f.label:SetPoint("RIGHT", -2, 0)
    return f
end

function W.CreateAnchorPicker(parent, opts)
    opts = opts or {}
    local width = tonumber(V(opts.width)) or 300
    local previewH = tonumber(opts.previewH) or PREVIEW_H

    local f = CreateFrame("Frame", nil, parent)
    local point, rel = "CENTER", "CENTER"
    local enabled = true
    local selfLocked = false

    ------------------------------------------------------------
    -- 1. 兩個九宮格
    ------------------------------------------------------------
    local join = SmallText(f, true)
    join:SetText(V(opts.joinText) or "")
    local joinW = math.ceil(join:GetStringWidth() or 0)
    local relX = SIDE + JOIN_PAD + joinW + JOIN_PAD

    local selfTitle = SmallText(f, false)
    selfTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    selfTitle:SetWidth(math.max(SIDE, relX - 8))
    local relTitle = SmallText(f, true)
    relTitle:SetPoint("TOPLEFT", f, "TOPLEFT", relX, 0)
    relTitle:SetWidth(math.max(SIDE, width - relX))

    local gridTop = -(TITLE_H + TITLE_GAP)
    local selfGrid = Grid(f)
    selfGrid:SetPoint("TOPLEFT", f, "TOPLEFT", 0, gridTop)
    local relGrid = Grid(f)
    relGrid:SetPoint("TOPLEFT", f, "TOPLEFT", relX, gridTop)
    f.selfGrid, f.relGrid = selfGrid, relGrid
    join:SetPoint("LEFT", selfGrid, "RIGHT", JOIN_PAD, 0)

    ------------------------------------------------------------
    -- 2. 示意圖
    ------------------------------------------------------------
    local areaW = math.min(width, PREVIEW_MAX_W)
    local area = CreateFrame("Frame", nil, f, "BackdropTemplate")
    area:SetSize(areaW, previewH)
    area:SetPoint("TOPLEFT", f, "TOPLEFT", 0, gridTop - SIDE - ROW_GAP)
    W.Stylize(area, AREA_BG, AREA_EDGE)
    local targetBox = Box(area, TARGET_BG, TARGET_EDGE)
    targetBox.label:SetTextColor(GRAY, GRAY, GRAY)
    targetBox:SetFrameLevel(area:GetFrameLevel() + 1)
    local selfBox = Box(area, SELF_BG, TARGET_EDGE)
    selfBox:SetFrameLevel(area:GetFrameLevel() + 3)
    local dotFrame = CreateFrame("Frame", nil, area)
    dotFrame:SetAllPoints()
    dotFrame:SetFrameLevel(area:GetFrameLevel() + 5)
    local dot = dotFrame:CreateTexture(nil, "OVERLAY")
    if P.NoSnap then P.NoSnap(dot) end      -- 宿主自帶的 P 可能沒有這支（README 的 Env 契約）
    dot:SetColorTexture(1, 1, 1, 1)
    dot:SetSize(DOT, DOT)

    ------------------------------------------------------------
    -- 3. 一句話（列高固定：拿最長的點名量最壞的情況）
    ------------------------------------------------------------
    local sentence = SmallText(f, false)
    sentence:SetWordWrap(true)
    sentence:SetWidth(width)
    sentence:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 0, -SENT_GAP)

    local function Sentence(p, r)
        local s = opts.sentence
        if type(s) == "function" then return s(p, r) or "" end
        return s or ""
    end
    local sentH
    do
        local names = V(opts.pointNames) or {}
        local longest, lw = "CENTER", -1
        for _, p in ipairs(POINTS) do
            sentence:SetText(names[p] or p)
            local w = sentence:GetStringWidth() or 0
            if w > lw then longest, lw = p, w end
        end
        sentence:SetText(Sentence(longest, longest))
        sentH = math.max(14, math.ceil(sentence:GetStringHeight() or 14))
    end

    f.height = TITLE_H + TITLE_GAP + SIDE + ROW_GAP + previewH + SENT_GAP + sentH
    f:SetSize(width, f.height)

    ------------------------------------------------------------
    -- 畫
    ------------------------------------------------------------
    local function PaintCells()
        local ar, ag, ab = W.Accent(1)
        for _, b in ipairs(selfGrid.cells) do
            if b.point == point then b:SetBackdropColor(ar, ag, ab, 1)
            else b:SetBackdropColor(unpack(b.hover and enabled and not selfLocked and CELL_HOVER or CELL_IDLE)) end
        end
        selfGrid:SetAlpha(selfLocked and LOCKED_ALPHA or 1)
        for _, b in ipairs(relGrid.cells) do
            if b.point == rel then b:SetBackdropColor(unpack(REL_ON))
            else b:SetBackdropColor(unpack(b.hover and enabled and CELL_HOVER or CELL_IDLE)) end
        end
    end

    -- 示意圖的版面：目標置中，四周留自己一整個框的邊距 ⇒ 九種貼法都不出界
    local function Layout()
        local sw, sh = Size(V(opts.selfSize), 100, 30)
        local tw, th = Size(V(opts.targetSize), 100, 30)
        local screen = V(opts.targetIsScreen) and true or false
        local aw, ah = areaW - PREVIEW_PAD * 2, previewH - PREVIEW_PAD * 2
        local dw, dh, TW, TH
        if screen then
            -- 目標是畫面：自己在畫面**裡面**，不必替它在外面留邊距 ⇒ 畫面填滿示意區。
            -- （2026-11-30 實機：照「四周留自己一整個框」算，畫面只剩示意區的一半、名字跟自己的框疊在一起）
            local kt = math.min(aw / tw, ah / th)
            TW, TH = math.max(4, tw * kt), math.max(4, th * kt)
            -- 畫面比框大太多，照比例畫的話自己只剩幾個像素：放大到看得見（不再照比例），
            -- 但各邊最多佔畫面的三分之一
            dw, dh = sw * kt, sh * kt
            local m = math.max(1, 30 / math.max(dw, 0.01), 12 / math.max(dh, 0.01))
            dw, dh = dw * m, dh * m
            local c = math.min(1, (TW / 3) / dw, (TH / 3) / dh)
            dw, dh = dw * c, dh * c
        else
            -- 目標四周留自己一整個框的邊距 ⇒ 九種貼法都不出界
            local k = math.min(aw / (tw + 2 * sw), ah / (th + 2 * sh))
            dw, dh = sw * k, sh * k
            local kt = math.min((aw - 2 * dw) / tw, (ah - 2 * dh) / th)
            TW, TH = math.max(4, tw * kt), math.max(4, th * kt)
        end
        dw, dh = math.max(4, dw), math.max(4, dh)
        -- 目標置中（area 座標：左上原點、y 往下為負）
        local tl, tt = (areaW - TW) / 2, -(previewH - TH) / 2
        targetBox:ClearAllPoints()
        targetBox:SetPoint("TOPLEFT", area, "TOPLEFT", tl, tt)
        targetBox:SetSize(TW, TH)
        -- 貼合點：目標的 rel
        local jx = tl + TW * FX(rel)
        local jy = tt - TH * (1 - FY(rel))
        -- 自己的 point 落在貼合點
        local sl = jx - dw * FX(point)
        local st = jy + dh * (1 - FY(point))
        if screen then
            -- 貼到畫面外面的組合（例：自己的上緣貼畫面的下緣）：框夾回示意區裡，不畫到外面去
            sl = math.max(0, math.min(areaW - dw, sl))
            st = math.min(0, math.max(-(previewH - dh), st))
        end
        -- 畫面的名字放左上角：置中的話會被裡面那個框蓋住
        local tl2 = targetBox.label
        tl2:ClearAllPoints()
        if screen then
            tl2:SetPoint("TOPLEFT", 4, -3)
            tl2:SetJustifyH("LEFT")
        else
            tl2:SetPoint("LEFT", 2, 0)
            tl2:SetPoint("RIGHT", -2, 0)
            tl2:SetJustifyH("CENTER")
        end
        selfBox:ClearAllPoints()
        selfBox:SetPoint("TOPLEFT", area, "TOPLEFT", sl, st)
        selfBox:SetSize(dw, dh)
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", area, "TOPLEFT", jx, jy)
    end

    local function Paint()
        PaintCells()
        Layout()
        sentence:SetText(Sentence(point, rel))
    end

    function f:Refresh()
        local p, r
        if opts.get then p, r = opts.get() end
        point, rel = p or "CENTER", r or "CENTER"
        selfLocked = V(opts.selfLocked) and true or false
        local selfName, targetName = V(opts.selfName) or "", V(opts.targetName) or ""
        selfTitle:SetText(V(opts.selfTitle) or selfName)
        relTitle:SetText(V(opts.targetTitle) or targetName)
        selfBox.label:SetText(selfName)
        targetBox.label:SetText(targetName)
        join:SetText(V(opts.joinText) or "")
        local ar, ag, ab = W.Accent(1)
        selfTitle:SetTextColor(ar, ag, ab)
        selfBox:SetBackdropBorderColor(ar, ag, ab, 1)
        selfBox.label:SetTextColor(ar, ag, ab)
        Paint()
    end

    function f:SetEnabled(on)
        enabled = on and true or false
        f:SetAlpha(enabled and 1 or 0.4)
        PaintCells()
    end

    local function Hook(grid, isSelf)
        for _, b in ipairs(grid.cells) do
            b:SetScript("OnEnter", function() b.hover = true; PaintCells() end)
            b:SetScript("OnLeave", function() b.hover = false; PaintCells() end)
            b:SetScript("OnClick", function()
                if not enabled then return end
                if isSelf then
                    if selfLocked then return end
                    if point == b.point then return end
                    point = b.point
                else
                    if rel == b.point then return end
                    rel = b.point
                end
                if opts.set then opts.set(point, rel) end
                Paint()
            end)
        end
    end
    Hook(selfGrid, true)
    Hook(relGrid, false)

    f:Refresh()
    return f
end
