------------------------------------------------------------
-- 錨定視窗（Options/AnchorWindow.lua）＋ 共用層的錨點選擇器（Libs/MiliUIWidgets/AnchorPicker.lua）（不進 TOC）
--
--   lua  AddOns/MiliUI_CooldownManager/Tests/AnchorWindow_test.lua
--
-- 載入的是**真的**檔案：共用層（Env／Widgets／ContextMenu／Controls／Window／AnchorPicker）、Core/DB.lua、
-- Core/Anchor.lua、EditMode/Geometry.lua、Options/Specs.lua、Options/SettingsWindow.lua、Options/AnchorWindow.lua。
-- 只有框是假的（方法不存在就當空操作；尺寸／文字寬高回像樣的數字）。ns 是普通表（不自動補欄位）：
-- 少了哪個欄位會照實炸出來，不會被假環境吞掉。
--
-- 覆蓋：
--   1. 有錨定的條：錨定視窗整張表單建得完（不拋錯）、有選擇器、列高是正數、選擇器讀到的兩個點跟存檔一樣、
--      「跟著哪條走」顯示存檔的目標；面板（resources）、獨立擺放的資源列（res:<key>）同樣
--   2. 沒錨定的條：照樣有選擇器（目標＝畫面）與偏移列；左格＝版面算出來的點（鎖住）、右格＝pos.point
--   3. 模擬「新檔還沒載入」（W.CreateAnchorPicker ＝ nil）：表單照樣建完、那一列換成黃字、其他列照常
--   4. 選「無」時點右格（畫面的點）：pos 換算、容器在畫面上的位置不變（六種版面錨點 × 九個畫面點）；
--      點鎖住的左格不寫入；寫進對的表（條 bars[key]、面板 profile[key]、獨立擺放 resources.detached[k]）
--   5. 摘要列：沒錨定時帶出畫面的點
--   6. 共用層 selfLocked：鎖住的格子不吃點擊、滑過不變亮、選中的那格比一般選中暗一階；沒給 selfLocked 時照舊
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = here .. "/.."

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end
local function near(name, got, want, eps)
    check(name, type(got) == "number" and math.abs(got - want) <= (eps or 1e-6), "got " .. tostring(got) .. ", want " .. tostring(want))
end

------------------------------------------------------------
-- 假框
------------------------------------------------------------
local Methods = {}
local allFrames = {}
local function Frame(kind, parent)
    local f = { kind = kind or "Frame", shown = true, scripts = {}, level = 1, w = 0, h = 0, alpha = 1,
                text = "", parent = parent, points = {}, children = {} }
    if parent and parent.children then parent.children[#parent.children + 1] = f end
    allFrames[#allFrames + 1] = f
    return setmetatable(f, { __index = function(_, k)
        local m = Methods[k]
        if m then return m end
        if type(k) == "string" and k:match("^%u") then return function() end end
        return nil
    end })
end
function Methods.Show(f) f.shown = true end
function Methods.Hide(f) f.shown = false end
function Methods.SetShown(f, on) f.shown = on and true or false end
function Methods.IsShown(f) return f.shown end
function Methods.IsVisible(f) return f.shown end
function Methods.SetScript(f, n, fn) f.scripts[n] = fn end
function Methods.GetScript(f, n) return f.scripts[n] end
function Methods.HookScript(f, n, fn)
    local old = f.scripts[n]
    f.scripts[n] = old and function(...) old(...); fn(...) end or fn
end
function Methods.GetFrameLevel(f) return f.level end
function Methods.SetFrameLevel(f, l) f.level = l end
function Methods.SetSize(f, w, h) f.w, f.h = w, h end
function Methods.SetWidth(f, w) f.w = w end
function Methods.SetHeight(f, h) f.h = h end
function Methods.GetWidth(f) return f.w end
function Methods.GetHeight(f) return f.h end
function Methods.GetSize(f) return f.w, f.h end
function Methods.SetAlpha(f, a) f.alpha = a end
function Methods.GetAlpha(f) return f.alpha end
function Methods.GetParent(f) return f.parent end
function Methods.GetEffectiveScale() return 1 end
function Methods.GetScale() return 1 end
function Methods.GetCenter() return 500, 400 end
function Methods.GetLeft() return 100 end
function Methods.GetRight() return 600 end
function Methods.GetTop() return 700 end
function Methods.GetBottom() return 100 end
function Methods.SetPoint(f, ...) f.points[#f.points + 1] = { ... } end
function Methods.ClearAllPoints(f) f.points = {} end
function Methods.GetNumPoints(f) return #f.points end
function Methods.CreateTexture(f) return Frame("Texture", f) end
function Methods.CreateFontString(f) return Frame("FontString", f) end
function Methods.CreateLine(f) return Frame("Line", f) end
function Methods.CreateMaskTexture(f) return Frame("MaskTexture", f) end
function Methods.CreateAnimationGroup(f) return Frame("AnimationGroup", f) end
function Methods.CreateAnimation(f) return Frame("Animation", f) end
function Methods.SetText(f, t) f.text = t == nil and "" or tostring(t) end
function Methods.GetText(f) return f.text end
function Methods.SetFormattedText(f, fmt, ...) f.text = fmt:format(...) end
function Methods.GetStringWidth(f) return #(f.text or "") * 6 end
function Methods.GetUnboundedStringWidth(f) return #(f.text or "") * 6 end
function Methods.GetStringHeight(f)
    local w = (f.w and f.w > 0) and f.w or 1e9
    local lines = math.max(1, math.ceil(#(f.text or "") * 6 / w))
    return 12 * lines
end
function Methods.GetLineHeight() return 12 end
function Methods.GetFont() return "font", 11, "" end
function Methods.GetFontObject(f) return f.fontObject end
function Methods.SetFontObject(f, o) f.fontObject = o end
function Methods.SetBackdropColor(f, r, g, b, a) f.bg = { r, g, b, a } end
function Methods.GetBackdropColor(f) local c = f.bg or { 0, 0, 0, 0 } return c[1], c[2], c[3], c[4] end
function Methods.SetBackdropBorderColor(f, r, g, b, a) f.edge = { r, g, b, a } end
function Methods.GetBackdropBorderColor(f) local c = f.edge or { 0, 0, 0, 0 } return c[1], c[2], c[3], c[4] end
function Methods.SetTextColor(f, r, g, b, a) f.color = { r, g, b, a } end
function Methods.GetTextColor(f) local c = f.color or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function Methods.GetObjectType(f) return f.kind end
function Methods.IsObjectType(f, t) return f.kind == t end
function Methods.GetChildren(f) return table.unpack(f.children) end
function Methods.GetRegions() return end
function Methods.IsMouseOver() return false end
function Methods.IsEnabled(f) return f.enabled ~= false end
function Methods.SetEnabled(f, on) f.enabled = on and true or false end
function Methods.Enable(f) f.enabled = true end
function Methods.Disable(f) f.enabled = false end
function Methods.GetVerticalScroll(f) return f.vscroll or 0 end
function Methods.SetVerticalScroll(f, v) f.vscroll = v end
function Methods.GetName() return nil end
function Methods.HasFocus() return false end
function Methods.GetNumLetters(f) return #(f.text or "") end
function Methods.IsForbidden() return false end
function Methods.GetPoint(f, i) local p = f.points[i or 1] if p then return table.unpack(p) end end
function Methods.SetNormalTexture() end

------------------------------------------------------------
-- 環境
------------------------------------------------------------
local env = setmetatable({}, { __index = _G })
env.CreateFrame = function(kind, _, parent) return Frame(kind, parent) end
env.CreateFont = function(name) local o = Frame("Font"); o.name = name; return o end
env.UIParent = Frame("Frame")
env.UIParent.w, env.UIParent.h = 1920, 1080
env.UIParent.GetLeft = function() return 0 end
env.UIParent.GetRight = function() return 1920 end
env.UIParent.GetTop = function() return 1080 end
env.UIParent.GetBottom = function() return 0 end
env.GameTooltip = Frame("GameTooltip")
env.GetLocale = function() return "zhTW" end
env.GetTime = function() return 1000 end
env.GetCursorPosition = function() return 0, 0 end
env.InCombatLockdown = function() return false end
env.IsShiftKeyDown = function() return false end
env.IsControlKeyDown = function() return false end
env.IsAltKeyDown = function() return false end
env.UnitName = function() return "米利" end
env.GetRealmName = function() return "世界之樹" end
env.UnitClass = function() return "聖騎士", "PALADIN" end
env.GetSpecialization = function() return 1 end
env.GetSpecializationInfo = function(i) return 60 + i end
env.GetPhysicalScreenSize = function() return 1920, 1080 end
env.C_Timer = { After = function() end, NewTimer = function() return { Cancel = function() end } end,
                NewTicker = function() return { Cancel = function() end } end }
env.Enum = { CompressionMethod = { Deflate = 1 } }
env.UISpecialFrames = {}
env.unpack = table.unpack
env.tinsert, env.tremove, env.wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
env.issecretvalue = function() return false end
env.hooksecurefunc = function() end
env.PlaySound = function() end
env.SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })

local deferred = {}
local fired = {}
local callbacks, dispatch = {}, { PageChanged = true }
local applied = {}
local ns = {
    playerClass = "PALADIN",
    Events = { Register = function() end },
    ReportError = function(err) print("ReportError: " .. tostring(err)) end,
    -- 登記照收，但只有測試明講要派送的事件才真的叫回呼（其餘只記帳：別的回呼會重讀表單，干擾前面的斷言）
    RegisterCallback = function(ev, id, fn)
        callbacks[ev] = callbacks[ev] or {}
        callbacks[ev][id] = fn
    end,
    Fire = function(ev, ...)
        fired[#fired + 1] = { ev, ... }
        if dispatch[ev] then
            for _, fn in pairs(callbacks[ev] or {}) do fn(...) end
        end
    end,
    Defer = function(fn) deferred[#deferred + 1] = fn end,
    IsSecret = function() return false end,
    Media = { Font = function() return "Fonts\\font.ttf" end },
    Style = { Accent = function() return 0.96, 0.55, 0.73 end },
}
function ns.RefreshSpec() ns.specIndex = 1; ns.specID = 61 end
local function Flush()
    for _ = 1, 10 do
        if #deferred == 0 then return end
        local list = deferred
        deferred = {}
        for _, fn in ipairs(list) do fn() end
    end
end
-- 像素對齊：一律 1:1（數值測試不看像素）
ns.P = setmetatable({
    Scale = function(v) return v end, Pixel = function(n) return n or 1 end,
    Size = function(f, w, h) f:SetSize(w, h) end, Width = function(f, w) f:SetWidth(w) end,
    Height = function(f, h) f:SetHeight(h) end, Point = function(f, ...) f:SetPoint(...) end,
    NoSnap = function() end,
}, { __index = function() return function(a) return a end end })

local function Load(p)
    local chunk, err
    if setfenv then
        chunk, err = loadfile(ROOT .. p)
        if chunk then setfenv(chunk, env) end
    else
        chunk, err = loadfile(ROOT .. p, "t", env)
    end
    assert(chunk, err)
    chunk("MiliUI_CooldownManager", ns)
end

Load("/Locales/Locale.lua")
Load("/Locales/zhTW.lua")
Load("/Libs/MiliUIDB.lua")
Load("/Core/DB.lua")
Load("/Core/DB_Custom.lua")
ns.RefreshSpec()
ns.DB.Init()
Load("/Core/Anchor.lua")
Load("/Libs/MiliUIWidgets/Env.lua")
Load("/Libs/MiliUIWidgets/Widgets.lua")
Load("/Libs/MiliUIWidgets/ContextMenu.lua")
Load("/Libs/MiliUIWidgets/Controls.lua")
Load("/Libs/MiliUIWidgets/Window.lua")
Load("/Libs/MiliUIWidgets/AnchorPicker.lua")
local W = ns.W
local RealCreateAnchorPicker = W.CreateAnchorPicker

-- 引擎那邊：容器與版面錨點（Core/Bars.lua 的 B.Get／B.AnchorPoint），這裡 stub
local anchorPoints = {}
ns.Bars = {
    Get = function() return nil end,
    AnchorPoint = function(key) return anchorPoints[key] or "CENTER" end,
    Dormant = function() return false end,
    SkyRelayTo = function() return nil end,
    AnchorFailed = function() return nil end,
}
ns.Options = {
    panel = Frame("Frame"),
    PageTitle = function(k) return ({ essential = "關鍵冷卻技能", utility = "輔助冷卻技能", resources = "資源條" })[k] end,
    BarTitle = function(k) return k end,
    ApplyEngine = function(level) applied[#applied + 1] = level end,
}
ns.Secret = { PlainNumber = function(v) return v end }
Load("/EditMode/Geometry.lua")
Load("/Options/Specs.lua")
Load("/Options/SettingsWindow.lua")
Load("/Options/AnchorWindow.lua")
local Specs, AW, DB, EM = ns.Specs, ns.AnchorWindow, ns.DB, ns.EditMode
local p = ns.profile

------------------------------------------------------------
-- 表單工具
------------------------------------------------------------
-- 照殼的做法建錨定視窗那一張表單（SettingsWindow:ShowForm 的同一串：MakeCtx → controls → BuildForm），
-- 回 ok, form 或 false, 錯誤
local function BuildFor(key)
    local ctx = Specs.MakeCtx({ mode = "panel", key = key }, function() end)
    local specs = AW._Controls(key)
    local ok, form = pcall(Specs.BuildForm, Frame("Frame"), specs, ctx, 460 - 24 - 24)
    return ok, form, specs, ctx
end

local function RowOf(form, pred)
    for _, row in ipairs(form.rows) do
        if pred(row.spec) then return row end
    end
end

-- 表單底下所有 FontString 的文字
local function Texts(frame, out)
    out = out or {}
    for _, c in ipairs(frame.children or {}) do
        if c.kind == "FontString" and c.text ~= "" then out[#out + 1] = c.text end
        Texts(c, out)
    end
    return out
end
local function HasText(frame, want)
    for _, t in ipairs(Texts(frame)) do if t == want then return true end end
    return false
end

-- 找建出來的選擇器（AnchorPicker 的框有 .height 與 :Refresh）
local function FindPicker(frame)
    for _, c in ipairs(frame.children or {}) do
        if c.height and c.Refresh and c.selfGrid then return c end
        local r = FindPicker(c)
        if r then return r end
    end
end


-- 只走顯示中的子樹（殼把別張表單 SetShown(false)）
local function VisibleTexts(frame, out)
    out = out or {}
    for _, c in ipairs(frame.children or {}) do
        if c.shown then
            if c.kind == "FontString" and c.text ~= "" then out[#out + 1] = c.text end
            VisibleTexts(c, out)
        end
    end
    return out
end
local function Visible(frame, want)
    for _, t in ipairs(VisibleTexts(frame)) do if t == want then return true end end
    return false
end
local function VisiblePicker(frame)
    for _, c in ipairs(frame.children or {}) do
        if c.shown then
            if c.height and c.Refresh and c.selfGrid then return c end
            local r = VisiblePicker(c)
            if r then return r end
        end
    end
end

local ACCENT = { 0.96, 0.55, 0.73 }
local function Same(c, want) return c and math.abs(c[1] - want[1]) < 1e-6 and math.abs(c[2] - want[2]) < 1e-6 and math.abs(c[3] - want[3]) < 1e-6 end
-- 九宮格現在選中哪一格：自己那格塗職業色、目標那格塗中性灰（AnchorPicker 的 REL_ON）
local function Selected(grid, color)
    local hit
    for _, b in ipairs(grid.cells) do
        if Same(b.bg, color) then
            if hit then return "多格" end
            hit = b.point
        end
    end
    return hit
end
local function SelfSel(pk) return Selected(pk.selfGrid, ACCENT) end
local function RelSel(pk) return Selected(pk.relGrid, { 0.78, 0.78, 0.78 }) end
local function Cell(grid, point)
    for _, b in ipairs(grid.cells) do if b.point == point then return b end end
end
local function Click(b) b.scripts.OnClick(b) end

local L = ns.L

------------------------------------------------------------
-- 1. 有錨定的條（輔助 → 關鍵，上緣中點 → 下緣中點）
------------------------------------------------------------
do
    local u = p.bars.utility
    u.anchor = { to = "essential", point = "TOP", relPoint = "BOTTOM", x = 0, y = -1 }
    local ok, form, specs = BuildFor("utility")
    check("有錨定：表單建得完", ok, form)
    if ok then
        form:Refresh()
        local pk = FindPicker(form.content)
        check("有錨定：有選擇器", pk ~= nil)
        local row = RowOf(form, function(sp) return sp.label == L["Anchor"] end)
        check("有錨定：錨點列高是正數", row and (row.top - row.bottom) > 0, row and (row.top - row.bottom))
        check("有錨定：選擇器的高度是正數", pk and pk.height > 0)
        eq("有錨定：左格＝anchor.point", pk and SelfSel(pk), "TOP")
        eq("有錨定：右格＝anchor.relPoint", pk and RelSel(pk), "BOTTOM")
        eq("有錨定：左格沒鎖", pk and pk.selfGrid.alpha, 1)
        check("有錨定：偏移綁 anchor", RowOf(form, function(sp) return sp.type == "numbers" and sp.sub == "anchor" end) ~= nil)
        check("有錨定：沒有「點由排列方向決定」", not HasText(form.content, L["This bar's own point follows its growth direction and can't be changed here."]))
        check("有錨定：下拉顯示存檔的目標（不是「無」）", HasText(form.content, "關鍵冷卻技能") and not HasText(form.content, L["None (own position)"]))
    end
    -- 走殼（SettingsWindow:Open → ShowForm）的整條路
    check("有錨定：AW.Open 不拋錯", pcall(AW.Open, "utility"))
    local pk = VisiblePicker(ns.Options.panel)
    check("有錨定：開窗後看得到選擇器", pk ~= nil)
    -- 點左格（這條的點）：寫 anchor.point、不動 pos
    if pk then
        Click(Cell(pk.selfGrid, "BOTTOM"))
        eq("有錨定：點左格寫 anchor.point", u.anchor.point, "BOTTOM")
        Click(Cell(pk.relGrid, "TOP"))
        eq("有錨定：點右格寫 anchor.relPoint", u.anchor.relPoint, "TOP")
        u.anchor.point, u.anchor.relPoint = "TOP", "BOTTOM"
    end
end

------------------------------------------------------------
-- 2／4. 沒錨定的條：目標＝畫面、左格鎖住＝版面的點、右格＝pos.point；點右格換算 pos、畫面位置不變
------------------------------------------------------------
-- 照 Core/Bars.lua 的 PlaceContainer：容器的 ap 那一點＝parent 的 pos.point ＋ (x, y) ⇒ 容器的矩形
local function RectAt(ap, pos, w, h, parent)
    local px, py = EM.PointXY(pos.point or "CENTER", parent[1], parent[2], parent[3], parent[4])
    local ax, ay = px + pos.x, py + pos.y
    local f = EM.POINT_FRAC[ap]
    local l, b = ax - w * f[1], ay - h * f[2]
    return { l, l + w, b + h, b }
end
local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }

do
    -- 純函式：版面錨點（九種）× 起點（三種）× 新的畫面點（九種）× 兩種畫面（整數、非整數寬高）
    local parents = { { 0, 1920, 1080, 0 }, { 0, 1365.3333, 768, 0 } }
    local starts = { { point = "CENTER", x = 0, y = -150 }, { point = "BOTTOMLEFT", x = 37, y = 412 },
                     { point = "TOPRIGHT", x = -263.5, y = -18.25 } }
    local worst, n = 0, 0
    for _, parent in ipairs(parents) do
        for _, ap in ipairs(POINTS) do
            for _, st in ipairs(starts) do
                for _, np in ipairs(POINTS) do
                    local new = EM.RepointPos(st, np, parent)
                    local a, b = RectAt(ap, st, 230, 46, parent), RectAt(ap, new, 230, 46, parent)
                    for k = 1, 4 do worst = math.max(worst, math.abs(a[k] - b[k])) end
                    n = n + 1
                    if new.point ~= np then worst = math.huge end
                end
            end
        end
    end
    eq("換畫面點：組數", n, 2 * 9 * 3 * 9)
    check("換畫面點：容器矩形不變（≤ 0.005，兩位小數的捨入）", worst <= 0.005 + 1e-9, worst)
    eq("換畫面點：不認得的點回 nil", EM.RepointPos({ point = "CENTER", x = 0, y = 0 }, "NOPE", parents[1]), nil)
    local r = EM.RepointPos(nil, "TOPLEFT", parents[1])
    check("換畫面點：沒有 pos＝CENTER 0,0", r and r.x == 960 and r.y == -540, r and (r.x .. "," .. r.y))
    r = EM.RepointPos({ point = "BOGUS", x = 10, y = 0 }, "RIGHT", parents[1])
    check("換畫面點：亂填的 point 當 CENTER", r and r.x == -950 and r.y == 0, r and (r.x .. "," .. r.y))
    -- 省略 parent ＝ UIParent（假環境 0～1920 × 0～1080）
    r = EM.RepointPos({ point = "CENTER", x = 0, y = 0 }, "BOTTOMRIGHT")
    check("換畫面點：省略 parent 量 UIParent", r and r.x == -960 and r.y == 540, r and (r.x .. "," .. r.y))
end

-- 經過視窗：每一種 key 寫進對的表
local function ScreenCase(label, key, cfg, ap)
    anchorPoints[key] = ap
    cfg.anchor = false
    cfg.pos = { point = "CENTER", x = 12, y = -150 }
    local ok, form = BuildFor(key)
    check(label .. "：表單建得完", ok, form)
    if ok then
        form:Refresh()
        local pk = FindPicker(form.content)
        check(label .. "：有選擇器", pk ~= nil)
        local row = RowOf(form, function(sp) return sp.label == L["Anchor"] end)
        check(label .. "：錨點列高是正數", row and (row.top - row.bottom) > 0)
        check(label .. "：偏移綁 pos", RowOf(form, function(sp) return sp.type == "numbers" and sp.sub == "pos" end) ~= nil)
        check(label .. "：有「點由排列方向決定」灰字", HasText(form.content, L["This bar's own point follows its growth direction and can't be changed here."]))
        check(label .. "：目標名是畫面", HasText(form.content, L["%s's"]:format(L["Screen"])))
        if pk then
            eq(label .. "：左格＝版面的點", SelfSel(pk), ap)
            eq(label .. "：右格＝pos.point", RelSel(pk), "CENTER")
            eq(label .. "：左格整格暗一階", pk.selfGrid.alpha, 0.55)
        end
    end
    -- 走殼：點格子
    check(label .. "：AW.Open 不拋錯", pcall(AW.Open, key))
    local pk = VisiblePicker(ns.Options.panel)
    check(label .. "：開窗後看得到選擇器", pk ~= nil)
    if not pk then return end
    eq(label .. "：（殼）左格＝版面的點", SelfSel(pk), ap)
    -- 鎖住的左格：滑過不變亮、點了不寫入
    local other = ap == "TOPLEFT" and "BOTTOMRIGHT" or "TOPLEFT"
    local c = Cell(pk.selfGrid, other)
    c.scripts.OnEnter(c)
    check(label .. "：鎖住的格子滑過不變亮", Same(c.bg, { 0.28, 0.28, 0.28 }))
    c.scripts.OnLeave(c)
    local before = { point = cfg.pos.point, x = cfg.pos.x, y = cfg.pos.y }
    local nApplied = #applied
    Click(c)
    check(label .. "：點鎖住的格子不寫入", cfg.pos.point == before.point and cfg.pos.x == before.x and cfg.pos.y == before.y
        and cfg.anchor == false and #applied == nApplied)
    eq(label .. "：點鎖住的格子選中不變", SelfSel(pk), ap)
    -- 右格：換畫面的點，畫面位置不變
    local parent = { 0, 1920, 1080, 0 }
    local rect0 = RectAt(ap, cfg.pos, 200, 40, parent)
    Click(Cell(pk.relGrid, "BOTTOMRIGHT"))
    eq(label .. "：點右格寫 pos.point", cfg.pos.point, "BOTTOMRIGHT")
    local rect1 = RectAt(ap, cfg.pos, 200, 40, parent)
    local d = 0
    for k = 1, 4 do d = math.max(d, math.abs(rect0[k] - rect1[k])) end
    check(label .. "：畫面位置不變", d < 1e-6, d)
    eq(label .. "：x 換算", cfg.pos.x, 12 - 960)
    eq(label .. "：y 換算", cfg.pos.y, -150 + 540)
    eq(label .. "：沒有變成錨定", cfg.anchor, false)
    eq(label .. "：重排等級 structure", applied[#applied], "structure")
    Flush()
    local fire
    for _, f in ipairs(fired) do if f[1] == "AnchorChanged" and f[2] == key then fire = true end end
    check(label .. "：發 AnchorChanged", fire)
    eq(label .. "：右格跟著選中", RelSel(pk), "BOTTOMRIGHT")
    eq(label .. "：摘要帶出畫面的點", Specs.AnchorSummary(key), "自己的位置，畫面右下角")
    -- 同一格再點一次：什麼都不寫
    nApplied = #applied
    Click(Cell(pk.relGrid, "BOTTOMRIGHT"))
    eq(label .. "：點同一格不寫入", #applied, nApplied)
end

do
    local others = {}
    for k, b in pairs(p.bars) do others[k] = b.pos and { b.pos.point, b.pos.x, b.pos.y } end
    ScreenCase("條（essential）", "essential", p.bars.essential, "TOP")
    for k, b in pairs(p.bars) do
        if k ~= "essential" and others[k] then
            check("條：別條的 pos 沒被動（" .. k .. "）", b.pos.point == others[k][1] and b.pos.x == others[k][2] and b.pos.y == others[k][3])
        end
    end
    ScreenCase("面板（resources）", "resources", p.resources, "BOTTOMLEFT")
    check("面板：寫在 profile.resources.pos", p.resources.pos.point == "BOTTOMRIGHT" and p.bars.resources == nil)
    p.resources.detached = p.resources.detached or {}
    p.resources.detached.Mana = DB.NewDetached(1)
    p.resources.detached.Mana.on = true
    ScreenCase("獨立擺放（res:Mana）", "res:Mana", p.resources.detached.Mana, "RIGHT")
    check("獨立擺放：寫在 resources.detached.Mana.pos", p.resources.detached.Mana.pos.point == "BOTTOMRIGHT")
end

------------------------------------------------------------
-- 5. 摘要列
------------------------------------------------------------
do
    p.bars.essential.anchor = false
    p.bars.essential.pos = nil
    eq("摘要：沒有 pos＝畫面中心", Specs.AnchorSummary("essential"), "自己的位置，畫面中心")
    p.bars.essential.pos = { point = "TOP", x = 0, y = 0 }
    eq("摘要：畫面上緣中點", Specs.AnchorSummary("essential"), "自己的位置，畫面上緣中點")
    eq("摘要：有錨定照舊", Specs.AnchorSummary("utility"), "關鍵冷卻技能，上緣中點 → 下緣中點")
end

------------------------------------------------------------
-- 3. 新檔還沒載入（W.CreateAnchorPicker ＝ nil）：壞得明白
------------------------------------------------------------
do
    local NOTE = L["The anchor picker is a new file: restart the game to load it (/reload isn't enough)."]
    W.CreateAnchorPicker = nil
    for _, key in ipairs({ "utility", "essential" }) do
        local ok, form = BuildFor(key)
        check("沒載入（" .. key .. "）：表單建得完", ok, form)
        if ok then
            form:Refresh()
            check("沒載入（" .. key .. "）：黃字", HasText(form.content, NOTE))
            check("沒載入（" .. key .. "）：錨點標籤還在", HasText(form.content, L["Anchor"]))
            check("沒載入（" .. key .. "）：偏移列照常", RowOf(form, function(sp) return sp.type == "numbers" end) ~= nil)
            check("沒載入（" .. key .. "）：說明照常", HasText(form.content, L["Only edge-to-opposite-edge pairs (top/bottom, left/right) stack; other pairs are placed exactly as chosen."]))
        end
    end
    -- 實機回報的形狀：先開一條沒錨定的，再開有錨定的 —— 舊表單要收掉、新表單完整
    check("沒載入：先開沒錨定的", pcall(AW.Open, "essential"))
    check("沒載入：再開有錨定的", pcall(AW.Open, "utility"))
    check("沒載入：看得到黃字", Visible(ns.Options.panel, NOTE))
    check("沒載入：看不到上一張表單的「無」", not Visible(ns.Options.panel, L["None (own position)"]))
    W.CreateAnchorPicker = RealCreateAnchorPicker
    check("載入後：開回來有選擇器", pcall(AW.Open, "utility") and VisiblePicker(ns.Options.panel) ~= nil)
    check("載入後：黃字收掉", not Visible(ns.Options.panel, NOTE))
end

------------------------------------------------------------
-- 6. 共用層：沒給 selfLocked（MiliUI_UnitFrames 的用法）時行為照舊
------------------------------------------------------------
do
    local got
    local pk = W.CreateAnchorPicker(Frame("Frame"), {
        width = 300, selfName = "A", targetName = "B", joinText = "→", pointNames = {},
        sentence = function() return "" end,
        get = function() return "TOP", "BOTTOM" end,
        set = function(pp, r) got = { pp, r } end,
    })
    eq("沒鎖：左格不暗", pk.selfGrid.alpha, 1)
    local c = Cell(pk.selfGrid, "LEFT")
    c.scripts.OnEnter(c)
    check("沒鎖：滑過變亮", Same(c.bg, { 0.45, 0.45, 0.45 }))
    c.scripts.OnLeave(c)
    Click(c)
    check("沒鎖：點左格寫入", got and got[1] == "LEFT" and got[2] == "BOTTOM")
    -- 函式值：Refresh 時重讀
    local locked = false
    got = nil
    local pk2 = W.CreateAnchorPicker(Frame("Frame"), {
        width = 300, selfName = "A", targetName = "B", pointNames = {}, selfLocked = function() return locked end,
        get = function() return "TOP", "BOTTOM" end, set = function(pp, r) got = { pp, r } end,
    })
    eq("函式值（false）：不暗", pk2.selfGrid.alpha, 1)
    locked = true
    pk2:Refresh()
    eq("函式值（true）：Refresh 後變暗", pk2.selfGrid.alpha, 0.55)
    Click(Cell(pk2.selfGrid, "LEFT"))
    eq("函式值（true）：點左格不寫入", got, nil)
    Click(Cell(pk2.relGrid, "LEFT"))
    check("鎖住時點右格：point 是 get 給的", got and got[1] == "TOP" and got[2] == "LEFT")
end

-- 設定視窗換頁（Options.ShowPage 發 PageChanged）：錨定視窗跟著收
do
    check("換頁：先開著", pcall(AW.Open, "utility") and AW.IsOpen())
    if type(ns.Fire) == "function" then
        ns.Fire("PageChanged", "essential", "utility")
        check("換頁：PageChanged 之後收掉", not AW.IsOpen())
    else
        check("換頁：測試環境有 ns.Fire", false)
    end
end

print(("AnchorWindow_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
