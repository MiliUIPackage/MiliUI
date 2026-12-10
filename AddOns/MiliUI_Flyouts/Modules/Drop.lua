------------------------------------------------------------
-- 游標上有東西的時候：「+」放置格、開著的選單裡的插入／取代預覽、戰鬥中的落點提示（DESIGN §6.3、決策 D7）
--
-- 三種情境
--   脫戰、選單關著   滑到名單上的按鈕（格子裡有可當宿主的動作）→ 旁邊出現一顆跟快捷鍵一樣大的「+」格（普通框）。
--                    放上去＝新建〔原動作, 新的〕或加在最後；放在按鈕本身仍是遊戲原生的替換。同時間只有一顆，
--                    從按鈕移到「+」的路上不消失（按鈕∪格的範圍＋0.25 秒寬限）。滿了／重複／自動的變紅並說明。
--                    兩道防誤放（決策 R1-2）：游標在按鈕上停 0.15 秒才出現（拖著東西掃過一排按鈕時沿路不閃）；
--                    預設那一側會蓋住另一顆看得到的動作按鈕時換到對側（兩側都會蓋住才留在預設側）。
--   選單開著（脫戰） 滑進選單：空位跟著游標在圖示之間移動（Gap，讓位動畫），放下＝插在那裡；移到某顆正中＝取代
--                    （立刻亮，舊的回到游標）；尾端「+」＝加在最後。
--                    ⚠ 規則：**畫面上亮的是什麼，放開就是什麼**（決策 I-3）。放開時照畫面上顯示的狀態做，不另算落點：
--                      * 取代、尾端「+」立刻亮（不等停留）；第一次進選單的落點也立刻生效（沒有「什麼都沒亮」的空窗）
--                      * 讓位（空位移動）保留 GAP_DWELL 的短停留，掃過時圖示不一直滑來滑去；停留期間畫面維持舊狀態，放開也照舊狀態
--                      * 空位打開之後移到某顆正中：空位**留著**（空的、不畫預覽圖）、那顆亮起取代。不收空位是為了不讓圖示
--                        移位——收掉的話右邊的圖示往回滑，游標底下換成另一顆，亮的那顆跟游標對不上（拖曳重排本來就是這個樣子）
--   戰鬥中           片段做拖放（grip／tail／entry 的殼）；這裡只畫提示：選單關著時 grip 變成「+」（HostOverlay.DropHint）
--
-- ⚠ 偵測「滑到哪顆按鈕」不掛暴雪按鈕的任何腳本：游標上有東西的期間才有一個 0.05 秒的 Metro，問「游標下是哪個框」
--   （GetMouseFoci，一次查表），不走訪按鈕；游標空了就連事件以外的東西都不存在（DESIGN §7）。
-- ⚠ CURSOR_CHANGED 可能在暴雪的拿起／放下流程裡同步派送：處理器只排下一幀。
-- ⚠ 脫戰的拖放全部由這裡接手（root 的 plugindrag 屬性打開；片段改成 CallMethod 通知）。
--
-- 公開函式
--   ★純函式（Tests/Edit_test.lua）：
--   Drop.Verdict(fly, e, main, base?) → "new"|"add"|"full"|"dupe"|"auto"|"same"|"autohost"|"invalid"
--        autohost＝游標上是自動彈出列的宿主巨集（#mfly:代號）：它本身不施放任何東西，不收進別的彈出列（審查 1-11）
--   Drop.PlateAt(x, y, w, h, side, hosted, sw, sh) → cx, cy, side   「+」格的中心（UIParent 座標）；出界就換到對面
--   Drop.PlateAvoid(x, y, w, h, side, hosted, sw, sh, rects) → cx, cy, side   同上，再避開別的按鈕（rects＝{ {x,y,w,h}… } 中心＋尺寸）
--   Drop.Overlaps(cx, cy, w, h, rects) → bool
--   Drop.InUnion(ax, ay, aw, ah, bx, by, bw, bh, x, y, pad) → bool   兩個中心＋尺寸的矩形的外接框（寬限用）
--   Drop.FromSnippet(where, i) → where, i                            片段的落點（before／after／center／tail）換成 Gap 的說法
--   遊戲端：
--   Drop.cur                      游標上那顆（entry；nil＝沒有或收不了）
--   Drop.plate                    「+」放置格（第一次用到才建）
--   Drop.Active() → bool          有沒有在預覽（Tooltip 用：預覽中不出圖示提示）
--   Drop.CommitPlate()            放到「+」格上
--   Drop.CommitMenu(f, where, i)  放到開著的選單上（where／i 是片段算的；有預覽時以預覽為準）
--   Drop.GRACE／GAP_DWELL／PLATE_DWELL
------------------------------------------------------------
local _, ns = ...

local Drop = {}
ns.Drop = Drop

local A, Model, Bars, Shape = ns.Actions, ns.Model, ns.Bars, ns.Shape
local Root, Frames, Layout, Skin, Gap = ns.Root, ns.Frames, ns.Layout, ns.Skin, ns.Gap
local L = ns.L
local max = math.max

Drop.GRACE = 0.25          -- 離開按鈕∪「+」之後多留多久
Drop.GAP_DWELL = 0.08      -- 空位跟著游標移動前要停多久（太短會沿路抖）；取代與尾端「+」不等（決策 I-3）
Drop.PLATE_DWELL = 0.15    -- 游標在按鈕上停多久「+」格才出現（決策 R1-2）

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function Drop.Verdict(fly, e, main, base)
    if not Model.Valid(e) then return "invalid" end
    if e.kind == "macro" and ns.AutoRules.Parse(e.text) then return "autohost" end
    if fly then
        if fly.auto then return "auto" end
        if Model.Find(fly.entries, e, base) then return "dupe" end
        -- main 不在清單裡時 Add 會先補回 main（地雷 9），所以它也佔一格
        local n = #fly.entries
        if fly.main and not Model.Find(fly.entries, fly.main, base) then n = n + 1 end
        if n >= Model.MAX then return "full" end
        return "add"
    end
    if not Model.Valid(main) then return "invalid" end
    if Model.Same(main, e, base) then return "same" end
    return "new"
end

local DIRS = { TOP = { 0, 1 }, BOTTOM = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local OPPOSITE = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }

-- 「+」貼在宿主那一側；已經有 flyout 的，讓開 grip 露在外面的那一截（grip 短邊的一半，跟片段 place 同一個常數）
local GRIP_OUT = ns.Snippets.GRIPG.SHORT / 2
local function PlateCenter(x, y, w, h, side, hosted)
    local d = DIRS[side] or DIRS.TOP
    local along = (d[1] ~= 0) and w or h
    local gap = 2 + (hosted and along * GRIP_OUT or 0)
    local off = along / 2 + gap + along / 2
    return x + d[1] * off, y + d[2] * off
end

function Drop.PlateAt(x, y, w, h, side, hosted, sw, sh)
    side = DIRS[side] and side or "TOP"
    local cx, cy = PlateCenter(x, y, w, h, side, hosted)
    local inside = cx - w / 2 >= 0 and cy - h / 2 >= 0 and cx + w / 2 <= sw and cy + h / 2 <= sh
    if not inside then
        local o = OPPOSITE[side]
        local ox, oy = PlateCenter(x, y, w, h, o, false)
        if ox - w / 2 >= 0 and oy - h / 2 >= 0 and ox + w / 2 <= sw and oy + h / 2 <= sh then
            return ox, oy, o
        end
    end
    return cx, cy, side
end

-- 兩個中心＋尺寸的矩形重不重疊（各縮 2 單位：剛好貼齊的鄰居不算）
function Drop.Overlaps(cx, cy, w, h, rects)
    for _, r in ipairs(rects or {}) do
        if math.abs(cx - r[1]) < (w + r[3]) / 2 - 2 and math.abs(cy - r[2]) < (h + r[4]) / 2 - 2 then return true end
    end
    return false
end

function Drop.PlateAvoid(x, y, w, h, side, hosted, sw, sh, rects)
    local cx, cy, s = Drop.PlateAt(x, y, w, h, side, hosted, sw, sh)
    if not Drop.Overlaps(cx, cy, w, h, rects) then return cx, cy, s end
    local o = OPPOSITE[s] or "BOTTOM"
    local ox, oy = PlateCenter(x, y, w, h, o, false)
    local inside = ox - w / 2 >= 0 and oy - h / 2 >= 0 and ox + w / 2 <= sw and oy + h / 2 <= sh
    if inside and not Drop.Overlaps(ox, oy, w, h, rects) then return ox, oy, o end
    return cx, cy, s
end

function Drop.InUnion(ax, ay, aw, ah, bx, by, bw, bh, x, y, pad)
    pad = pad or 0
    local l = math.min(ax - aw / 2, bx - bw / 2) - pad
    local r = max(ax + aw / 2, bx + bw / 2) + pad
    local b = math.min(ay - ah / 2, by - bh / 2) - pad
    local t = max(ay + ah / 2, by + bh / 2) + pad
    return x >= l and x <= r and y >= b and y <= t
end

function Drop.FromSnippet(where, i)
    if where == "before" then return "between", i end
    if where == "after" then return "between", (i or 0) + 1 end
    if where == "center" then return "center", i end
    return "tail", nil
end

------------------------------------------------------------
-- 遊戲端：狀態
------------------------------------------------------------
Drop.cur = nil
local poll = ns.Metro.New(0.05, ns.ReportError)
local plate                 -- 「+」放置格
local target = {}           -- { name, f, slot, main, verdict, x, y, w, h, grace }
local ms                    -- 選單預覽 { f, sess, dw, gap, hi, where, i, grace }
local btnName, gripOf = {}, {}
local slotCache = {}        -- 這一次拿起期間：按鈕名 → main（false＝不能當宿主）
local rectCache             -- 這一次拿起期間：看得到的動作按鈕 { [名] = {x,y,w,h} }（「+」格避開別的按鈕用）
local pend = {}             -- 「+」格的停留：{ name, since }

local function Now() return GetTime() end

local CursorXY = ns.CursorXY

local function BuildMaps()
    if next(btnName) then return end
    Bars.Each(function(b, name) btnName[b] = name end)
end

local function MouseFocus()
    local list = ns.MouseFoci()
    return list and list[1]
end

local function UnderMouse()
    local focus = MouseFocus()
    if not focus then return nil end
    local name = btnName[focus]
    if name then return name end
    local f = gripOf[focus]
    return f and Root.Get("host" .. f) or nil
end

local function Verdicts(fly, e, main)
    return Drop.Verdict(fly, e, main, A.BaseSpell)
end

local BAD_TEXT = {
    full = function() return L["This flyout is full."] end,
    dupe = function() return L["That's already in this flyout."] end,
    auto = function() return L["This flyout fills itself."] end,
    same = function() return L["That's already on this button."] end,
    autohost = function() return L["An automatic flyout's button can't go inside another flyout."] end,
}

------------------------------------------------------------
-- 「+」放置格
------------------------------------------------------------
local function PaintPlate(hot)
    if not plate then return end
    local v = target.verdict
    local bad = BAD_TEXT[v] ~= nil
    if bad then
        Skin.PaintCell(plate, plate, "bad")
    elseif hot then
        Skin.PaintCell(plate, plate, "hot", Drop.cur and A.Icon(Drop.cur), 0.9)
    else
        Skin.PaintCell(plate, plate, "plus")
    end
end

local function PlateTip()
    if not (plate and plate:IsShown()) then return end
    local v = target.verdict
    GameTooltip:SetOwner(plate, "ANCHOR_RIGHT")
    local bad = BAD_TEXT[v]
    if bad then
        ns.TipText(GameTooltip, bad(), 1, 0.3, 0.3, true)
    elseif v == "new" then
        ns.TipText(GameTooltip, L["Drop here to start a flyout on this button."], 1, 1, 1, true)
    else
        ns.TipText(GameTooltip, L["Drop here to add it to the end."], 1, 1, 1, true)
    end
    ns.TipShow(GameTooltip)
end

local function HidePlate()
    if plate and plate:IsShown() then
        plate:Hide()
        if GameTooltip:IsOwned(plate) then GameTooltip:Hide() end
    end
    target.name = nil
end

local function EnsurePlate()
    if plate then return plate end
    plate = Skin.Cell(UIParent)
    Drop.plate = plate
    plate:EnableMouse(true)
    plate:Hide()
    plate:SetScript("OnEnter", function() PaintPlate(true); PlateTip() end)
    plate:SetScript("OnLeave", function()
        PaintPlate(false)
        if GameTooltip:IsOwned(plate) then GameTooltip:Hide() end
    end)
    plate:SetScript("OnReceiveDrag", function() Drop.CommitPlate() end)
    plate:SetScript("OnMouseUp", function() if A.CursorKind() then Drop.CommitPlate() end end)
    local ag = plate.CreateAnimationGroup and plate:CreateAnimationGroup()
    local a = ag and ag:CreateAnimation("Alpha")
    if a then
        a:SetFromAlpha(0)
        a:SetToAlpha(1)
        a:SetDuration(0.1)
        plate.mfFadeIn = ag
    end
    return plate
end

local function MainOf(name, b)
    local m = slotCache[name]
    if m == nil then
        local slot = Bars.Slot(b)
        m = slot and A.FromAction(slot) or false
        slotCache[name] = m
    end
    return m or nil
end

-- 別的看得到的動作按鈕（不含這一顆）：一次拿起只量一次
local function OtherRects(name)
    if not rectCache then
        rectCache = {}
        Bars.Each(function(b, n)
            if b:IsVisible() then
                local x, y, w, h = Bars.Center(b)
                if x then rectCache[n] = { x, y, w, h } end
            end
        end)
    end
    local out = {}
    for n, r in pairs(rectCache) do if n ~= name then out[#out + 1] = r end end
    return out
end

local function ShowPlate(name)
    local b = _G[name]
    if not (b and b:IsVisible()) then return false end
    local f = Root.Get("host-" .. name)
    local fly = f and Layout.rt.fly[f]
    local main = MainOf(name, b)
    if not (fly or main) then return false end
    local v = Verdicts(fly, Drop.cur, main)
    -- 自動彈出列的巨集：玩家多半是要把它放到列上（原生），不出「+」格擋路；放進開著的選單才紅字說明
    if v == "invalid" or v == "autohost" then return false end
    local x, y, w, h = Bars.Center(b)
    if not x then return false end
    local side = f and Root.Get("side" .. f)
    if not side then
        local s = Shape.FromId(Root.Get("way-" .. name))
        side = s and s.side or "TOP"
    end
    local cx, cy = Drop.PlateAvoid(x, y, w, h, side, f ~= nil, UIParent:GetWidth(), UIParent:GetHeight(), OtherRects(name))
    local p = EnsurePlate()
    -- 跟宿主同 strata、level 跟選單一樣（蓋過相鄰按鈕的鍵位文字層，又會被蓋在列上的視窗遮住；地雷 37）
    p:SetFrameStrata(b:GetFrameStrata() or "MEDIUM")
    p:SetFrameLevel(Root.Get("mlevel") or ns.Snippets.GRIPG.MLEVEL)
    p:ClearAllPoints()
    p:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    p:SetSize(w, h)
    target.name, target.f, target.fly, target.main, target.verdict = name, f, fly, main, v
    target.x, target.y, target.w, target.h, target.cx, target.cy = x, y, w, h, cx, cy
    local was = p:IsShown()
    p:Show()
    p.mfPx = nil
    PaintPlate(p:IsMouseOver())
    -- 淡入 0.1 秒（停留之後才出現，硬切會像閃一下；審查 3-5）。AnimationGroup 播完就停
    if not was and p.mfFadeIn then p.mfFadeIn:Stop(); p.mfFadeIn:Play() end
    return true
end

------------------------------------------------------------
-- 開著的選單：插入／取代預覽
------------------------------------------------------------
local function EndMenu(restore, deferred)
    if not ms then return end
    if ms.sess then Gap.End(restore, deferred) end
    Skin.TailState(ms.f, "plus")
    ms = nil
end

local function MenuUpdate(s, now)
    local st = ms
    if not st or st.sess ~= s then return end
    local x, y = Gap.Mouse(s)
    local where, i
    if x then where, i = Gap.Hit(s.g, s.n, st.gap, x, y) end
    if where then
        st.grace = now + Drop.GRACE
        -- 停留只用在「空位要移動」；取代、尾端、第一次進選單都立刻（決策 I-3）
        local delay = (where == "between" and st.dw.w ~= nil) and Drop.GAP_DWELL or 0
        local w, wi = Gap.Dwell(st.dw, where, i, now, delay)
        local gap, hi
        if st.auto then
            w = "tail"                      -- 自動 flyout：不讓位、尾端紅
        elseif w == "between" then
            if not st.full then gap = wi end
        else
            -- 取代／尾端：已經開著的空位留著（空的），圖示不移位，游標底下還是亮的那一顆
            gap = st.gap
            if w == "center" then hi = wi end
        end
        st.where, st.i, st.gap, st.hi = w, wi, gap, hi
        -- 預覽圖只在「放下＝插在空位」時畫在空位上；取代或加在最後時空位是空的
        Gap.Target(s, gap, hi, (gap and w == "between") and Drop.cur and A.Icon(Drop.cur) or nil, 0.6)
        local tail = "plus"
        if st.auto or (st.full and w ~= "center") then tail = "bad" elseif w == "tail" then tail = "hot" end
        Skin.TailState(st.f, tail)
    elseif now > (st.grace or 0) then
        EndMenu(true)
    end
end

local function TrackMenu(f, now)
    local set = Frames.Get(f)
    if not set then return end
    if ms and ms.f ~= f then EndMenu(true) end
    if not ms then
        ms = { f = f, dw = {}, grace = 0, full = Drop.IsFull(f), auto = Root.Get("auto" .. f) and true or false }
        Skin.TailState(f, (ms.auto or ms.full) and "bad" or "plus")
    end
    if ms.sess and Gap.sess == ms.sess then return end   -- 進行中：每幀的 MenuUpdate 在跑
    ms.sess, ms.gap, ms.hi, ms.where = nil, nil, nil, nil   -- 被別人收掉了（佈置、拖曳）：重新來
    if set.menu:IsMouseOver() or set.tail:IsMouseOver() then
        ms.grace = now + Drop.GRACE
        ms.sess = Gap.Begin(f, { update = MenuUpdate, onDrop = function(ff) Drop.CommitMenu(ff) end })
    end
end

function Drop.Active()
    if ms and ms.sess and Gap.sess == ms.sess then return true end
    return plate ~= nil and plate:IsShown() or false
end

------------------------------------------------------------
-- 輪詢（只在游標上有可收的東西、而且脫戰時存在）
------------------------------------------------------------
-- 選單上看得到的已經到上限（cap＝12 減掉「隱藏沒有的物品」藏著的）
function Drop.IsFull(f)
    return (Root.Get("count" .. f) or 0) >= (Root.Get("cap" .. f) or Model.MAX)
end

local function Deactivate()
    Drop.cur = nil
    poll.Remove("hover")
    HidePlate()
    EndMenu(true)
    wipe(slotCache)
    rectCache = nil
    pend.name = nil
end

local function Tick()
    if InCombatLockdown() or not Drop.cur then Deactivate(); return end
    local now = Now()
    local open = Root.Get("open")
    local openHost
    if open then
        TrackMenu(open, now)
        -- 游標在開著的選單上（預覽中）：只做選單；離開選單（含寬限）就照常給別顆按鈕出「+」（審查 1-18）
        if ms and ms.sess and Gap.sess == ms.sess then HidePlate(); return end
        openHost = Root.Get("host" .. open)
    else
        EndMenu(true)
    end
    if plate and plate:IsShown() and plate:IsMouseOver() then
        target.grace = now + Drop.GRACE
        return
    end
    local name = UnderMouse()
    if name and name == openHost then name = nil end      -- 開著的那一顆：要加進去用選單尾端的「+」
    if name and name ~= target.name then
        -- 停一下才出現：拖著東西掃過一排按鈕時沿路不閃、不攔走要放到隔壁列的（決策 R1-2）
        if pend.name ~= name then
            pend.name, pend.since = name, now
        elseif now - pend.since >= Drop.PLATE_DWELL and ShowPlate(name) then
            pend.name = nil
            target.grace = now + Drop.GRACE
            return
        end
    elseif not name then
        pend.name = nil
    end
    if target.name then
        if name == target.name then target.grace = now + Drop.GRACE; return end
        local x, y = CursorXY()
        if x and Drop.InUnion(target.x, target.y, target.w, target.h, target.cx, target.cy, target.w, target.h, x, y, 2) then
            target.grace = now + Drop.GRACE
            return
        end
        if now > (target.grace or 0) then HidePlate() end
    end
end

local function Activate(e)
    Drop.cur = e
    wipe(slotCache)
    rectCache = nil
    pend.name = nil
    HidePlate()                           -- 換了一樣東西：收不收要重新判斷
    BuildMaps()
    poll.Add("hover", 0.05, Tick)
end

------------------------------------------------------------
-- 放下
------------------------------------------------------------
local OPTS = { base = A.BaseSpell }

function Drop.CommitPlate()
    if InCombatLockdown() or not target.name then return end
    local e, why = A.FromCursor()
    if not e then
        if why ~= "empty" then ns.Warn(A.RejectText(why)) end
        return
    end
    local name, f = target.name, target.f
    local fly = f and Layout.rt.fly[f]
    local b = _G[name]
    local main = b and MainOf(name, b)
    local v = Verdicts(fly, e, main)
    -- 放到它自己（宿主本來就是這一個）＝什麼都不做、只清游標（對照表 §2.3，同選單裡的「放自己」）
    if v == "same" then ClearCursor(); HidePlate(); return end
    if BAD_TEXT[v] then ns.Warn(BAD_TEXT[v]()); return end
    if v == "new" then
        local new = Model.New(main, e, A.BaseSpell)
        if not new then return end
        local slot = Bars.IsPaged(name) and Bars.Slot(b) or nil
        ClearCursor()
        HidePlate()
        -- 進帳號層清單、這個角色開始用（決策 J-1）；主列格號與宿主框名記在使用記錄。
        -- 掛在玩家放的那一顆（opts.host）：同一個技能放在兩顆按鈕時，不能讓 Follow 挑列順序第一顆（審查 邏輯 高-2）
        Layout.Edit(new, function()
            ns.store:Create(new, { host = name, slot = slot })
        end, { all = true, reason = "new", host = name, feedback = "new" })
    elseif v == "add" then
        -- 加到關著的選單：回饋閃宿主（Feedback 看選單沒開就閃宿主）
        local opts = { reason = "add", feedback = "add" }
        Layout.Edit(fly, function()
            local ok, err, pos = Model.Add(fly, e, nil, OPTS)
            if not ok then ns.Warn(A.RejectText(err)); return false end
            opts.at = pos
            ClearCursor()
            HidePlate()
        end, opts)
    end
end

-- 放到開著的選單上。有預覽時**照畫面上亮的做**（ms.where／ms.i 就是畫出來的狀態；決策 I-3），
-- 沒有預覽（剛進來還沒輪到、或預覽被收掉了）才用片段算的落點
function Drop.CommitMenu(f, where, i)
    if InCombatLockdown() then return end
    local fly = Layout.rt.fly[f]
    local e, why = A.FromCursor()
    if not (fly and e) then
        if not e and why ~= "empty" then ns.Warn(A.RejectText(why)) end
        EndMenu(true)
        return
    end
    local w, wi
    if ms and ms.f == f and ms.sess and Gap.sess == ms.sess and ms.where then
        w, wi = ms.where, ms.i
        if w == "between" and not ms.gap then w = "tail" end   -- 滿了：沒有空位可插（Model.Add 會說「滿了」）
    else
        w, wi = Drop.FromSnippet(where, i)
    end
    EndMenu(true)
    if e.kind == "macro" and ns.AutoRules.Parse(e.text) then ns.Warn(BAD_TEXT.autohost()); return end
    local vis = Layout.rt.vis[f] or {}
    local opts = { reason = "add", feedback = "add" }
    Layout.Edit(fly, function()
        local ok, err, old, at
        if w == "center" and vis[wi] then
            ok, err, old = Model.Replace(fly, vis[wi], e, OPTS)
            if err == "self" then ClearCursor(); return false end
            at = vis[wi]
        elseif w == "between" then
            ok, err, at = Model.Add(fly, e, vis[wi] or (#fly.entries + 1), OPTS)
        else
            ok, err, at = Model.Add(fly, e, nil, OPTS)
        end
        if not ok then ns.Warn(A.RejectText(err)); return false end
        opts.at = at
        ClearCursor()
        if old then A.Pickup(old) end
    end, opts)
end

------------------------------------------------------------
-- 事件
------------------------------------------------------------
local queued = false
local function OnCursor()
    queued = false
    if ns.dormant or not ns.started then return end
    local e = A.FromCursor()
    if InCombatLockdown() then
        if ns.HostOverlay and ns.HostOverlay.DropHint then
            ns.HostOverlay.DropHint(e ~= nil and A.Accepts(e.kind, true))
        end
        return
    end
    if e and A.Accepts(e.kind, false) then
        if not Drop.cur or not Model.Same(Drop.cur, e) then Activate(e) end
    else
        Deactivate()
    end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function()
    if not queued then
        queued = true
        C_Timer.After(0, OnCursor)
    end
end)

-- 鎖定前最後窗口：預覽同步收掉（Gap 自己也會排回原位）；戰鬥中改由 grip 的提示說明怎麼放
ns.RegisterCallback("CombatStarting", "Drop", function()
    local had = Drop.cur ~= nil
    Deactivate()
    if had and ns.HostOverlay and ns.HostOverlay.DropHint then ns.HostOverlay.DropHint(true) end
end)
ns.RegisterCallback("CombatEnded", "Drop", function()
    if ns.HostOverlay and ns.HostOverlay.DropHint then ns.HostOverlay.DropHint(false) end
    OnCursor()
end)
ns.RegisterCallback("FramesCreated", "Drop", function(f, set)
    gripOf[set.grip] = f
    -- 尾端「+」：滑入提亮（我們自己的框，OnEnter／OnLeave 不在 secure 點擊的路上）
    set.tail:HookScript("OnEnter", function()
        if ms and ms.f == f then return end   -- 預覽中由 MenuUpdate 決定
        local full = Drop.IsFull(f) or Root.Get("auto" .. f)
        Skin.TailState(f, full and "bad" or "hot")
    end)
    set.tail:HookScript("OnLeave", function()
        if ms and ms.f == f then return end
        Skin.TailState(f, "plus")
    end)
    -- 戰鬥中游標上有東西、選單關著：grip 是備用落點（HostOverlay 把箭頭換成「+」），滑上去說清楚會放哪
    set.grip:HookScript("OnEnter", function(self)
        if not (InCombatLockdown() and A.CursorKind()) or Root.Get("open") == f then return end
        -- ⚠ 只在戰鬥中跑：用 ClearLines＋AddLine，不用 SetText（12.2 把 GameTooltip:SetText 標成保護函式，審查 secure M7）
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        local bad = Drop.IsFull(f) and BAD_TEXT.full or (Root.Get("auto" .. f) and BAD_TEXT.auto)
        if bad then
            GameTooltip:AddLine(bad(), 1, 0.3, 0.3, true)
        else
            GameTooltip:AddLine(L["Drop here to add it to the end."], 1, 1, 1, true)
            GameTooltip:AddLine(L["Open the menu first to put it somewhere else."], 0.6, 0.6, 0.6, true)
        end
        ns.TipShow(GameTooltip)
    end)
    set.grip:HookScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    -- 選單底（圖示之間的縫、空位）也接得住放下：選單是我們自己的框，這裡沒有 secure 點擊
    set.menu:SetScript("OnReceiveDrag", function()
        if not InCombatLockdown() and A.CursorKind() then Drop.CommitMenu(f) end
    end)
end)

ns.OnStart("ui", function()
    -- 脫戰的拖放由 Drop／Move 接手：片段的脫戰路徑改成只通知（Snippets_Edit 的 plugindrag）
    Root.Set("plugindrag", true)
    ev:RegisterEvent("CURSOR_CHANGED")
    Root.On("OnDropRequest", function(f, where, i)
        Layout.Later(function() Drop.CommitMenu(f, where, i) end)
    end)
    Root.On("OnEntryPlace", function(f, i)
        Layout.Later(function() Drop.CommitMenu(f, "center", i) end)
    end)
    Root.On("OnTailClick", function(f)
        if A.CursorKind() then Layout.Later(function() Drop.CommitMenu(f, "tail", 0) end) end
    end)
    -- 選單在預覽中被關掉（點了宿主、按了 ESC）：收掉預覽。片段回呼裡不能同步叫 Root.Sub ⇒ 延一幀
    Root.On("OnShut", function(f)
        if ms and ms.f == f then EndMenu(true, true) end
    end)
    OnCursor()
end)
