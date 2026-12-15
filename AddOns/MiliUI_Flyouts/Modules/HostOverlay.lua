------------------------------------------------------------
-- 宿主上的東西：grip 的箭頭（開／關／滑過／按下）、宿主外圈的開啟提示（A2），
-- 以及 A3 的自訂名稱、宿主圖示（上次用的／自訂圖／換成選單裡某一顆）、自動 flyout 空了的灰圖示、戰鬥中的落點提示
--
-- 掛法：grip 是宿主的子框（片段 home 時 SetParent），宿主藏起來 grip 跟著藏、縮放跟著宿主。
-- 全部畫在我們自己的框上、錨到宿主（錨點是單向的：我們的框錨到暴雪的框，不會讓暴雪的框多受限制）：
--   grip 的美術層（Frames.Art，level ≥ 513）  箭頭、外圈、名稱、數量、戰鬥中的「+」
--   part.under（grip 的子框，固定 level＝宿主＋2） 宿主圖示的疊圖與它的冷卻——要在宿主的圖示之上、
--                                               快捷鍵文字層（level 500）之下，不然會把宿主的鍵位文字蓋掉
-- ⚠⚠ 不寫暴雪按鈕的任何欄位。要讓宿主原本的名稱／冷卻／數量消失只用 SetAlpha(0)（C 端狀態，可還原），
--   而且那幾個 region 是**脫戰時先記下來的**（Regions）：戰鬥中插件 Lua 不讀宿主（12.2 的 DenyTaintedAccessInCombatLockdown）。
-- 戰鬥中宿主是誰、在哪一邊，全部來自片段的回呼（OnHome／OnPlaced）。
--
-- 宿主顯示哪一張（HostOverlay.Pick，★純函式）
--   empty   自動 flyout 背包裡一個都沒有：灰掉的種類圖示（A4 的 Auto 呼叫 SetEmpty）
--   entry   戰鬥中選了「換成選單裡某一顆」：脫戰補做真的換格之前先只換圖
--   last    「顯示上次用的」（每個 flyout 的覆寫 fly.showLast，沒有就跟設定檔；hostIcon="last" 也算）而且那顆還在選單裡
--   custom  自訂圖（fly.icon）
--   nil     原本的（宿主自己的動作；hostIcon="entry" 是真的換了格子，也走這裡）
-- 疊圖時宿主原生的冷卻、充能冷卻、失控冷卻、數量設透明，改畫我們的（顯示的那一顆；自訂圖＝main 的）；
-- 三個冷卻框的 bling 同時關掉（引擎畫的結束閃光不聽 alpha，會從疊圖四周冒出藍色星星；決策 G-3）。
-- 疊圖層蓋在宿主之上（level 宿主＋2）：宿主自己的新技能高亮、法術高亮（按鈕上的貼圖）、自動施放光圈（宿主＋1 的子框）
-- 在按鈕範圍內被蓋住——它們講的是宿主原本那個動作，不是疊著的那一顆。技能觸發光圈（ActionButtonSpellAlerts：宿主＋1 的子框、
-- 比按鈕大一圈）只剩外圍那圈露出來；一鍵輔助的高亮框層級更高，照常疊在上面。這些都是暴雪的框，不藏、不改（DECISIONS G-3）。
-- 疊圖層在宿主之上，會蓋掉宿主自己的滑過亮、按下暗（審查 外觀 2）：疊圖上自己畫一層（數值同 Skin 的黑框外觀）——
--   按下：GLOBAL_MOUSE_DOWN/UP＋疊圖層（我們自己的框）IsMouseOver，戰鬥中也行、不讀宿主；只在有疊圖時聽
--   滑過：暴雪的按鈕滑過時會叫 GameTooltip:SetAction（Tooltip 的後掛勾已經在聽）→ 亮；提示框藏起來 → 熄。
--         快捷列提示在戰鬥中被玩家關掉時滑過不會亮（DESIGN §11）
--   姿態／自動攻擊的勾選框、技能提醒的閃光不補（那些要讀宿主狀態）
--
-- 地雷 17：宿主顯示的是「上次用的」那顆時拿起宿主，游標換成畫面上那顆、並讓它成為新的 main（脫戰）。
--
-- 公開函式
--   HostOverlay.Parts[f]          { art, arrow, ring, side, host, open, hover, down, under, icon, cd, count, name, plus, … }
--   HostOverlay.Refresh(f)        箭頭與外圈
--   HostOverlay.Paint(f)          名稱與疊圖（設定變了、上次用的變了）
--   HostOverlay.PaintAll()
--   HostOverlay.Pick(o) → kind    ★純函式；o = { empty, pending, showLast, mode, last, lastIn, icon }
--   HostOverlay.Shown(f) → kind, entry|icon   目前這顆宿主顯示什麼（Tooltip 用）
--   HostOverlay.Want(fly, p?, use?) → kind, entry|icon（use＝這個角色的使用記錄，上次用的在 use.last）   不靠框（拿在手上的期間也算得出來）
--   HostOverlay.Texture(kind, what) → 貼圖|nil  Want 的結果要疊什麼圖（「你的彈出列」頁的列圖示也用這支，決策 M-6）
--   HostOverlay.DropHint(on)      戰鬥中游標上有東西：grip 畫成「+」（選單關著時的備用落點）
--   HostOverlay.SetEmpty(f, icon|nil)   A4：自動 flyout 空了的灰圖示
--   HostOverlay.UseEntry(f, i) → bool   把宿主換成選單裡第 i 顆（真的換格；戰鬥中先換圖、脫戰補做）
--   HostOverlay.RestoreFirst(f) → bool  還原：把原本的 main 放回格子、清自訂圖與覆寫
------------------------------------------------------------
local _, ns = ...

local HostOverlay = {}
ns.HostOverlay = HostOverlay

local P, Frames, Root, A, Model = ns.P, ns.Frames, ns.Root, ns.Actions, ns.Model
local Secret = ns.Secret
local WHITE = ns.Media.WHITE8X8

local Parts = {}
HostOverlay.Parts = Parts

-- 方向 → 箭頭尖端的單位向量
local DIR = { TOP = { 0, 1 }, BOTTOM = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local MASK_ATLAS, FRAME_ATLAS = ns.Skin.ATLAS.mask, ns.Skin.ATLAS.frame
-- 原生外觀的箭頭：暴雪彈出箭頭那三張（照 Blizzard_Flyout 的 FlyoutButtonTemplate：往上時 15×6、宿主 45 的比例；
-- 往右轉 90°、開著反指）。三張都在才用，否則退回自畫的白線 V
local ARROW_ATLAS = { normal = "UI-HUD-ActionBar-Flyout", over = "UI-HUD-ActionBar-Flyout-Mouseover", down = "UI-HUD-ActionBar-Flyout-Down" }
local ARROW_ROT = { TOP = 0, RIGHT = 90, BOTTOM = 180, LEFT = 270 }
local arrowOK
local function ArrowAtlas()
    if arrowOK == nil then
        arrowOK = C_Texture and C_Texture.GetAtlasInfo and true or false
        if arrowOK then
            for _, a in pairs(ARROW_ATLAS) do if not C_Texture.GetAtlasInfo(a) then arrowOK = false end end
        end
    end
    return arrowOK
end

------------------------------------------------------------
-- ★純函式
------------------------------------------------------------
function HostOverlay.Pick(o)
    if o.empty then return "empty" end
    if o.pending then return "entry" end
    local showLast = o.showLast
    if o.mode == "last" then showLast = true end
    if showLast and o.last and o.lastIn then return "last" end
    if o.icon then return "custom" end
    return nil
end

------------------------------------------------------------
-- 宿主的 region（脫戰記下來；戰鬥中只用記下來的）
------------------------------------------------------------
local seenAll = false
local regions = {}     -- [按鈕名] = { name, count, cd, charge, icon, level, nameFont = {…}, countFont = {…} }
local hidden = {}      -- [按鈕名] = { name = true, icon = true }：我們設了透明的

-- 只收 region／框（table）：別的插件把同名欄位換成別的東西時不要跟著炸
local function obj(v) return type(v) == "table" and v or nil end

-- 冷卻框 → 暴雪模板的 drawBling（讀不到時的還原值）
local BLING_DEFAULT = { cd = false, charge = true, loc = false }

local function Regions(name)
    local r = regions[name]
    if InCombatLockdown() then return r end
    local b = name and _G[name]
    if not b then return r end
    r = r or {}
    regions[name] = r
    r.name, r.count, r.cd, r.icon = obj(b.Name), obj(b.Count), obj(b.cooldown), obj(b.icon)
    r.charge = obj(b.chargeCooldown)
    r.loc = obj(b.lossOfControlCooldown)
    -- 三個冷卻框原本畫不畫 bling（結束時那顆星）：脫戰讀一次記著，還原時照原值。讀不到明文（秘密、被改成別的）就照
    -- 暴雪模板的值：冷卻、失控 drawBling="false"，充能沒寫＝引擎預設開（ActionButtonTemplate.xml，12.1.7／12.2.0 相同）
    if not r.bling then
        r.bling = {}
        for key, def in pairs(BLING_DEFAULT) do
            local cd = r[key]
            local v = cd and cd.GetDrawBling and Secret.SafeCall(cd.GetDrawBling, cd)
            if type(v) == "boolean" and not Secret.IsSecret(v) then r.bling[key] = v else r.bling[key] = def end
        end
    end
    r.normal = obj(b.NormalTexture) or (type(b.GetNormalTexture) == "function" and obj((b:GetNormalTexture()))) or nil
    r.level = Secret.PlainNumber(b:GetFrameLevel()) or r.level or 1
    if r.name and r.name.GetFont and not r.nameFont then r.nameFont = { r.name:GetFont() } end
    if r.count and r.count.GetFont and not r.countFont then r.countFont = { r.count:GetFont() } end
    return r
end

local function SetNative(name, what, visible)
    local h = hidden[name]
    if visible then
        if not (h and h[what]) then return end
        h[what] = nil
    else
        if h and h[what] then return end
        h = h or {}
        hidden[name] = h
        h[what] = true
    end
    local r = regions[name]
    if not r then return end
    local a = visible and 1 or 0
    local list = (what == "name") and { r.name } or { r.count, r.cd, r.charge, r.loc }
    for _, region in pairs(list) do
        -- 12.2 的戰鬥中存取限制若擋到暴雪按鈕上的 region：不影響功能（只是原生的字沒藏），記進診斷
        if region and region.SetAlpha and not pcall(region.SetAlpha, region, a) and ns.Diag then
            ns.Diag.Note("native", what .. " alpha on " .. name)
        end
    end
    -- 藍色星星（1.3.0 對照 G-3）：充能冷卻框的 bling 是引擎畫的「結束閃光」，不聽框的 alpha，而且比圖示大一圈，
    -- 會從疊圖四周冒出來（暴雪舊版快捷列自己也是用 SetDrawBling(有效 alpha > 0.5) 擋這件事）。
    -- 疊圖期間三個冷卻框都關 bling，拿掉疊圖時照記下的原值還原（方法呼叫、可還原，不寫欄位；12.x 暴雪的 Lua 不會再改它）
    if what == "icon" and r.bling then
        for key, orig in pairs(r.bling) do
            local cd = r[key]
            local want = visible and orig or false
            if cd and cd.SetDrawBling and not pcall(cd.SetDrawBling, cd, want) and ns.Diag then
                ns.Diag.Note("native", "bling " .. key .. " on " .. name)
            end
        end
    end
end

local function ReleaseNative(name)
    if not name then return end
    SetNative(name, "name", true)
    SetNative(name, "icon", true)
end

------------------------------------------------------------
-- 建
------------------------------------------------------------
-- grip「按下」的樣子：所有 flyout 共用一張事件框（效能審查 L8），只在滑過某個箭頭時聽
local gripHover          -- 目前滑過的那個 part
local gripWatch = CreateFrame("Frame")
gripWatch:SetScript("OnEvent", function(w, event)
    local part = gripHover
    if event == "GLOBAL_MOUSE_DOWN" then
        if part and part.hover then part.down = true; HostOverlay.Refresh(part.f) end
    else
        for f, pt in pairs(Parts) do
            if pt.down then pt.down = false; HostOverlay.Refresh(f) end
        end
        if not (part and part.hover) then w:UnregisterAllEvents() end
    end
end)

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
    -- 疊圖層：grip 的子框，固定 level（宿主＋2）；grip 換 level 不會把它帶上去蓋住鍵位文字
    local under = CreateFrame("Frame", nil, grip)
    if under.SetFixedFrameLevel then pcall(under.SetFixedFrameLevel, under, true) end
    under:EnableMouse(false)
    under:Hide()
    local icon = P.NoSnap(under:CreateTexture(nil, "ARTWORK"))
    local frameArt = P.NoSnap(under:CreateTexture(nil, "OVERLAY"))
    frameArt:Hide()
    local cd = CreateFrame("Cooldown", nil, under, "CooldownFrameTemplate")
    cd:SetDrawBling(false)
    cd:SetDrawEdge(false)
    cd:SetSwipeColor(0, 0, 0, 0.64)
    -- 宿主被蓋住的滑過／按下：畫在疊圖層的冷卻之上（冷卻是子框，所以放一張更高一層的普通框上）
    local fx = CreateFrame("Frame", nil, under)
    fx:SetAllPoints(under)
    fx:EnableMouse(false)
    local hl = P.NoSnap(fx:CreateTexture(nil, "OVERLAY"))
    hl:SetAllPoints(icon)
    hl:SetTexture(WHITE)
    hl:SetBlendMode("ADD")
    hl:SetVertexColor(1, 1, 1, ns.Skin.PALETTE.hover)
    hl:Hide()
    local push = P.NoSnap(fx:CreateTexture(nil, "OVERLAY", nil, 1))
    push:SetAllPoints(icon)
    push:SetTexture(WHITE)
    push:SetVertexColor(0, 0, 0, ns.Skin.PALETTE.push)
    push:Hide()
    local count = art:CreateFontString(nil, "OVERLAY", ns.Media.COUNT_FONT)
    count:SetJustifyH("RIGHT")
    count:Hide()
    local nameFS = art:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    nameFS:SetJustifyH("CENTER")
    nameFS:SetWordWrap(false)
    nameFS:Hide()
    local plus = { art:CreateLine(nil, "OVERLAY", nil, 7), art:CreateLine(nil, "OVERLAY", nil, 7) }
    for _, l in ipairs(plus) do l:Hide() end
    local atlasArrow = P.NoSnap(art:CreateTexture(nil, "OVERLAY", nil, 6))
    atlasArrow:Hide()
    local part = { f = f, art = art, arrow = { l1, l2 }, ring = ring, side = "TOP", tuck = 0,
        under = under, icon = icon, frameArt = frameArt, cd = cd, count = count, name = nameFS, plus = plus,
        fx = fx, hl = hl, push = push, atlasArrow = atlasArrow }
    Parts[f] = part
    -- 按下的樣子不掛 OnMouseDown／OnMouseUp：排在 secure 點擊前面的插件 Lua 會把那次點擊染髒
    -- （.claude/notes/wow-121-addon-code-in-secure-stack.md 入口 7）。改聽全域滑鼠事件，只在滑過箭頭時聽；
    -- 在別處放開也收得到（地雷 40：箭頭卡在按下的樣子）
    grip:HookScript("OnEnter", function()
        part.hover = true
        gripHover = part
        gripWatch:RegisterEvent("GLOBAL_MOUSE_DOWN")
        gripWatch:RegisterEvent("GLOBAL_MOUSE_UP")
        HostOverlay.Refresh(f)
    end)
    grip:HookScript("OnLeave", function()
        part.hover = false
        if gripHover == part then gripHover = nil end
        gripWatch:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        if not part.down then gripWatch:UnregisterAllEvents() end
        HostOverlay.Refresh(f)
    end)
end

------------------------------------------------------------
-- 疊圖上的「按下」與「滑過」（宿主自己的被疊圖蓋住了）
------------------------------------------------------------
local fxEv = CreateFrame("Frame")
fxEv:SetScript("OnEvent", function(_, event)
    local down = event == "GLOBAL_MOUSE_DOWN"
    for _, part in pairs(Parts) do
        if part.under:IsShown() then
            part.push:SetShown(down and part.under:IsMouseOver())
        else
            part.push:Hide()
        end
    end
end)

local function SyncFx()
    local any = false
    for _, part in pairs(Parts) do
        if part.under:IsShown() then any = true; break end
    end
    if any then
        fxEv:RegisterEvent("GLOBAL_MOUSE_DOWN")
        fxEv:RegisterEvent("GLOBAL_MOUSE_UP")
    else
        fxEv:UnregisterAllEvents()
    end
end

-- Tooltip 的 SetAction 後掛勾叫：f＝滑到的那顆宿主的 flyout（nil＝提示框藏了／換人了）
function HostOverlay.SetHover(f)
    for g, part in pairs(Parts) do
        part.hl:SetShown(g == f and part.under:IsShown())
    end
end

local function LayoutRing(part, host)
    host = host or (part.host and _G[part.host])
    if not host then return end
    local px = P.Pixel(1, part.art)
    part.ringPx = px
    local t, b, l, r = part.ring[1], part.ring[2], part.ring[3], part.ring[4]
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", host, "TOPLEFT", -px, 0); t:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", px, 0); t:SetHeight(px)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", host, "BOTTOMLEFT", -px, 0); b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", px, 0); b:SetHeight(px)
    l:ClearAllPoints(); l:SetPoint("TOPRIGHT", host, "TOPLEFT", 0, 0); l:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", 0, 0); l:SetWidth(px)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0); r:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0); r:SetWidth(px)
end

local dropHint = false

-- 原生外觀的箭頭：atlas 換狀態、照方向轉（texcoord 照暴雪 SetClampedTextureRotation 的對應，四個直角）
local function AtlasArrow(part, w, h, ox, oy, push)
    local t = part.atlasArrow
    local deg = ARROW_ROT[part.side] or 0
    if part.open then deg = (deg + 180) % 360 end
    t:SetAtlas(part.down and ARROW_ATLAS.down or (part.hover and ARROW_ATLAS.over or ARROW_ATLAS.normal))
    local hostW = ((DIR[part.side] or DIR.TOP)[1] == 0) and w / ns.Snippets.GRIPG.LONG or h / ns.Snippets.GRIPG.LONG
    local main, cross = hostW / 3, hostW * 2 / 15
    if deg == 90 or deg == 270 then t:SetSize(cross, main) else t:SetSize(main, cross) end
    local c = { t:GetTexCoord() }
    if c[8] then
        if deg == 90 then t:SetTexCoord(c[3], c[4], c[7], c[8], c[1], c[2], c[5], c[6])
        elseif deg == 180 then t:SetTexCoord(c[7], c[8], c[5], c[6], c[3], c[4], c[1], c[2])
        elseif deg == 270 then t:SetTexCoord(c[5], c[6], c[1], c[2], c[7], c[8], c[3], c[4]) end
    end
    t:ClearAllPoints()
    t:SetPoint("CENTER", part.art, "CENTER", ox, oy - push)
end

-- 箭頭與外圈（實際的 grip 與設定頁的示意共用這一支；w／h＝grip 的尺寸）
--   part.tuck：grip 縮進宿主裡多少（片段 place 回報；那一邊緊貼別的按鈕時）——箭頭照樣畫在宿主邊上
local function DrawArrow(part, w, h)
    local d = DIR[part.side] or DIR.TOP
    local ox, oy = d[1] * (part.tuck or 0), d[2] * (part.tuck or 0)
    local dx, dy = d[1], d[2]
    if part.open then dx, dy = -dx, -dy end
    -- V 的半寬沿邊、深度朝外；尺寸跟 grip（宿主寬的六成）走
    local span = (dx == 0) and w * 0.28 or h * 0.28
    local depth = span * 0.55
    -- 開著時箭頭整個收進宿主邊緣以內：選單的層級比 grip 高（要蓋過相鄰按鈕的鍵位文字），
    -- 箭頭留在邊線上會被選單的底與框線蓋掉一半（實機 2026-12-09，說明頁的示意也一樣）
    if part.open then
        local inset = depth / 2 + P.Scale(3)
        ox, oy = ox - d[1] * inset, oy - d[2] * inset
    end
    local push = part.down and 1 or 0
    local tipx, tipy = ox + dx * depth / 2, oy + dy * depth / 2
    local bx, by = ox - dx * depth / 2, oy - dy * depth / 2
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
    -- 戰鬥中游標上有東西、選單關著：grip 是備用落點，箭頭換成「+」（DESIGN §6.3）
    local hint = dropHint and part.host ~= nil and not part.open and not part.full
    local skin = ns.Skin.Current()
    local useAtlas = skin == "blizzard" and part.atlasArrow ~= nil and ArrowAtlas()
    for _, l in ipairs(part.arrow) do
        l:SetThickness(th)
        l:SetColorTexture(1, 1, 1, a)
        l:SetShown(not hint and not useAtlas)
    end
    if part.atlasArrow then
        if useAtlas and not hint then AtlasArrow(part, w, h, ox, oy, push) end
        part.atlasArrow:SetShown(useAtlas and not hint)
    end
    local arm = span * 0.8
    part.plus[1]:SetStartPoint("CENTER", art, ox - arm, oy); part.plus[1]:SetEndPoint("CENTER", art, ox + arm, oy)
    part.plus[2]:SetStartPoint("CENTER", art, ox, oy - arm); part.plus[2]:SetEndPoint("CENTER", art, ox, oy + arm)
    for _, l in ipairs(part.plus) do
        l:SetThickness(th)
        l:SetColorTexture(1, 1, 1, 1)
        l:SetShown(hint)
    end
    -- 外圈（滑過箭頭、開著、戰鬥中可放）：顏色照外觀（Skin.RingColor：黑框白、職業色邊職業色、原生金），
    -- 狀態只換明暗——開著最亮、可放其次、滑過最淡（審查 3-1：黑框外觀裡不出現彩色）
    local ra = part.open and 1 or (hint and 0.85 or 0.6)
    local cr, cg, cb = ns.Skin.RingColor()
    for _, t in ipairs(part.ring) do
        t:SetVertexColor(cr, cg, cb, ra)
        t:SetShown((part.hover or part.open or hint) and part.host ~= nil)
    end
end

function HostOverlay.Refresh(f)
    local part = Parts[f]
    if not part then return end
    local grip = Frames.Get(f).grip
    DrawArrow(part, grip:GetWidth(), grip:GetHeight())
end

-- 設定頁的示意（說明頁）：普通框上建一組同樣的箭頭與外圈，畫法走 DrawArrow／LayoutRing（預覽跟實際同一支）
--   sample = HostOverlay.Sample(parent, host)；HostOverlay.PaintSample(sample, side, open, w, h)
function HostOverlay.Sample(parent, host)
    local art = CreateFrame("Frame", nil, parent)
    art:EnableMouse(false)
    local part = { art = art, arrow = { art:CreateLine(nil, "OVERLAY"), art:CreateLine(nil, "OVERLAY") },
        plus = { art:CreateLine(nil, "OVERLAY", nil, 7), art:CreateLine(nil, "OVERLAY", nil, 7) }, ring = {},
        side = "TOP", host = "sample", hostFrame = host }
    for i = 1, 4 do
        local t = P.NoSnap(art:CreateTexture(nil, "OVERLAY"))
        t:SetTexture(WHITE)
        part.ring[i] = t
    end
    return part
end

function HostOverlay.PaintSample(part, side, open, w, h)
    part.side, part.open = side, open and true or false
    local host = part.hostFrame
    local d = DIR[side] or DIR.TOP
    part.art:ClearAllPoints()
    part.art:SetSize(w, h)
    -- grip 的位置：宿主那一邊的邊緣上（同片段 place 的擺法：中心落在邊上）
    part.art:SetPoint("CENTER", host, "CENTER", d[1] * host:GetWidth() / 2, d[2] * host:GetHeight() / 2)
    LayoutRing(part, host)
    DrawArrow(part, w, h)
end

------------------------------------------------------------
-- 名稱與疊圖
------------------------------------------------------------
local pending = {}     -- [fly] = entry：戰鬥中選的「換成選單裡某一顆」
local pickArgs = {}
local function LastOf(fly, use)
    local last = use and use.last
    if type(last) ~= "table" or not Model.Valid(last) then return nil, false end
    return last, Model.Find(fly.entries, last, A.BaseSpell) ~= nil
end

function HostOverlay.Want(fly, p, use, empty)
    p = p or ns.profile or {}
    local last, lastIn = LastOf(fly, use or ns.Layout.UseOf(fly))
    local showLast = fly.showLast
    if showLast == nil then showLast = p.showLast end
    local icon = fly.icon
    if (type(icon) ~= "number" and type(icon) ~= "string") or icon == "" then icon = nil end
    -- Pick 的參數表重用（每次施放、每次重畫都會走到，效能審查 L1）
    local o = pickArgs
    o.empty, o.pending, o.showLast, o.mode, o.last, o.lastIn, o.icon = empty, pending[fly], showLast, fly.hostIcon, last, lastIn, icon
    local kind = HostOverlay.Pick(o)
    if kind == "last" then return kind, last end
    if kind == "entry" then return kind, pending[fly] end
    if kind == "custom" then return kind, icon end
    if kind == "empty" then return kind, empty end
    return nil
end

-- Want 的結果 → 疊圖的貼圖；nil＝不疊、宿主畫自己的。快捷列上的疊圖與「你的彈出列」頁的列圖示共用這一支（決策 M-6）
function HostOverlay.Texture(kind, what)
    if kind == "last" or kind == "entry" then return A.Icon(what) end
    if kind then return what end
    return nil
end

function HostOverlay.Shown(f)
    local part = Parts[f]
    if not part then return nil end
    return part.kind, part.what
end

local function FontOf(fs, saved)
    if saved and saved[1] then pcall(fs.SetFont, fs, saved[1], saved[2], saved[3]) end
end

-- 冷卻與數量的畫法跟選單裡的圖示同一支（Display.PaintCooldown／PaintCount）
local function PaintCooldown(part, entry)
    if not entry then part.cd:Clear(); part.count:SetText(""); return end
    ns.Display.PaintCooldown(part.cd, A.Cooldown(entry))
    ns.Display.PaintCount(part.count, A.Count(entry))
end

local function Unpaint(part, name)
    part.under:Hide()
    part.hl:Hide()
    part.push:Hide()
    part.count:Hide()
    part.name:Hide()
    part.kind, part.what, part.entry = nil, nil, nil
    ReleaseNative(name)
end

function HostOverlay.Paint(f)
    local part = Parts[f]
    if not part then return end
    local fly = ns.Layout.rt.fly[f]
    local name = part.host
    if not (fly and name) then Unpaint(part, part.painted); part.painted = nil; return end
    if part.painted and part.painted ~= name then ReleaseNative(part.painted) end
    part.painted = name
    local r = Regions(name)
    local host = _G[name]
    -- 名稱
    local label = type(fly.name) == "string" and fly.name ~= "" and fly.name or nil
    if label then
        FontOf(part.name, r and r.nameFont)
        part.name:ClearAllPoints()
        part.name:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 2)
        part.name:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 2)
        part.name:SetText(label)
        part.name:Show()
        SetNative(name, "name", false)
    else
        part.name:Hide()
        SetNative(name, "name", true)
    end
    -- 疊圖
    local kind, what = HostOverlay.Want(fly, nil, nil, part.empty)
    part.kind, part.what = kind, what
    if not kind then
        part.under:Hide()
        part.count:Hide()
        part.entry = nil
        SetNative(name, "icon", true)
        SyncFx()
        return
    end
    local under = part.under
    under:SetFrameLevel((r and r.level or 1) + 2)
    under:ClearAllPoints()
    under:SetAllPoints(host)
    local icon = part.icon
    icon:ClearAllPoints()
    if r and r.icon then icon:SetAllPoints(r.icon) else icon:SetAllPoints(host) end
    local tex, entry = HostOverlay.Texture(kind, what), nil
    if kind == "last" or kind == "entry" then entry = what
    elseif kind == "custom" then entry = fly.main end
    icon:SetTexture(tex)
    icon:SetDesaturated(kind == "empty")
    icon:SetVertexColor(kind == "empty" and 0.6 or 1, kind == "empty" and 0.6 or 1, kind == "empty" and 0.6 or 1)
    -- 預設快捷列的圓角：同一張遮罩與框（atlas 先問存在；換過皮的列可能對不齊，DESIGN §11）
    local atlasOK = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(MASK_ATLAS) and C_Texture.GetAtlasInfo(FRAME_ATLAS)
    if atlasOK then
        if not part.mask then
            part.mask = under:CreateMaskTexture()
            part.mask:SetAllPoints(icon)
            part.mask:SetAtlas(MASK_ATLAS, false)
            icon:AddMaskTexture(part.mask)
        end
        -- 滑過／按下的薄膜跟疊圖同一個圓角（審查 3-2：方的會在四角露出白角／黑角）
        --（薄膜在疊圖層的子框 fx 上：遮罩建在同一個框，跟疊圖那張同一個 atlas、同一個範圍）
        if not part.fxMask then
            part.fxMask = part.fx:CreateMaskTexture()
            part.fxMask:SetAllPoints(icon)
            part.fxMask:SetAtlas(MASK_ATLAS, false)
            part.hl:AddMaskTexture(part.fxMask)
            part.push:AddMaskTexture(part.fxMask)
        end
        icon:SetTexCoord(0, 1, 0, 1)
        part.frameArt:ClearAllPoints()
        -- 照抄宿主自己那張框的位置與大小（暴雪的是 46×45、錨在左上，不是鋪滿；脫戰記在 Regions）——
        -- 鋪滿的話兩張框差一格，右邊會出現兩條框線（審查 外觀 8）
        if r and r.normal then part.frameArt:SetAllPoints(r.normal) else part.frameArt:SetAllPoints(host) end
        part.frameArt:SetAtlas(FRAME_ATLAS)
        part.frameArt:Show()
    else
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    local cd = part.cd
    cd:ClearAllPoints()
    if atlasOK then
        -- 照暴雪自己的冷卻範圍（圖示內縮 3，45 的按鈕），方角才不會露在圓角外
        cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 3, -3)
        cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -3, 3)
    else
        cd:SetAllPoints(icon)
    end
    cd:SetFrameLevel(under:GetFrameLevel() + 1)
    part.count:ClearAllPoints()
    part.count:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -2, 2)
    FontOf(part.count, r and r.countFont)
    part.entry = entry
    PaintCooldown(part, entry)
    part.count:Show()
    under:Show()
    part.fx:SetFrameLevel(cd:GetFrameLevel() + 1)
    SetNative(name, "icon", false)
    HostOverlay.Watch()
    SyncFx()
end

function HostOverlay.PaintAll()
    for f in pairs(Parts) do HostOverlay.Paint(f) end
end

-- 冷卻類事件：只在有宿主正在疊圖時才要聽（Display 的高頻事件閘擴大，DESIGN §3.8）
function HostOverlay.Watch()
    local any = false
    for _, part in pairs(Parts) do
        if part.entry and part.host and part.under:IsShown() then any = true; break end
    end
    if ns.Display and ns.Display.SetWatch then ns.Display.SetWatch("host", any) end
end

function HostOverlay.UpdateCooldowns()
    for _, part in pairs(Parts) do
        if part.entry and part.host then
            -- 疊著「上次用的」：圖示也跟著目前的覆蓋（SPELL_UPDATE_ICON 也走這裡，決策 H-2）
            if part.kind == "last" or part.kind == "entry" then part.icon:SetTexture(A.Icon(part.entry)) end
            PaintCooldown(part, part.entry)
        end
    end
end

function HostOverlay.SetEmpty(f, icon)
    local part = Parts[f]
    if not part or part.empty == icon then return end
    part.empty = icon
    HostOverlay.Paint(f)
end

function HostOverlay.DropHint(on)
    on = on and true or false
    if dropHint == on then return end
    dropHint = on
    for f, part in pairs(Parts) do
        part.full = (ns.Drop and ns.Drop.IsFull(f)) or Root.Get("auto" .. f) and true or false
        HostOverlay.Refresh(f)
    end
end

------------------------------------------------------------
-- 宿主換成選單裡某一顆／還原
------------------------------------------------------------
local function Place(fly, e)
    local rt = ns.Layout.rt
    local name = rt.hostOf[fly]
    local b = name and _G[name]
    local slot = b and ns.Bars.Slot(b)
    if not slot or not PlaceAction then return false end
    if A.CursorKind() then return false end
    if not A.Pickup(e) then return false end
    PlaceAction(slot)        -- 交換：原本的動作回到游標上
    ClearCursor()
    return true
end

local function SwapIn(fly, e)
    if not Place(fly, e) then return false end
    fly.first = fly.first or Model.Copy(fly.main)
    fly.main = Model.Copy(e)
    fly.hostIcon = "entry"
    pending[fly] = nil
    ns.Layout.All("hostentry")
    return true
end

function HostOverlay.UseEntry(f, i)
    local rt = ns.Layout.rt
    local fly = rt.fly[f]
    local orig = fly and (rt.vis[f] or {})[i]
    local e = orig and fly.entries[orig]
    if not e or fly.auto then return false end
    if Model.Same(e, fly.main) then return true end
    if InCombatLockdown() then
        pending[fly] = Model.Copy(e)
        HostOverlay.Paint(f)
        Root.Guard("hostentry", function()
            for fl, en in pairs(pending) do
                pending[fl] = nil
                if rt.hostOf[fl] then SwapIn(fl, en) end
            end
            HostOverlay.PaintAll()
        end)
        return true
    end
    return SwapIn(fly, e)
end

function HostOverlay.RestoreFirst(f)
    local rt = ns.Layout.rt
    local fly = rt.fly[f]
    if not fly or InCombatLockdown() then return false end
    pending[fly] = nil
    fly.icon, fly.showLast = nil, nil
    if fly.first then
        local first = fly.first
        if Place(fly, first) then
            fly.main = Model.Copy(first)
            Model.EnsureMain(fly, A.BaseSpell)
        end
        fly.first = nil
    end
    fly.hostIcon = nil
    ns.Layout.All("hostentry")
    return true
end

------------------------------------------------------------
-- 地雷 17：拿起「顯示上次用的」宿主 → 游標換成畫面上那顆、它變成新的 main（脫戰；Laid 之後看 Follow.carry）
------------------------------------------------------------
local function SwapCarried()
    if InCombatLockdown() then return end
    for fly, carry in pairs(ns.Follow.carry) do
        if not carry.swapped and not carry.combat then
            carry.swapped = true
            local kind, e = HostOverlay.Want(fly)
            local cur = A.FromCursor()
            if kind == "last" and cur and Model.Same(cur, fly.main, A.BaseSpell) and not Model.Same(e, fly.main, A.BaseSpell) then
                ClearCursor()
                if A.Pickup(e) then
                    fly.main = Model.Copy(e)
                else
                    A.Pickup(cur)
                end
            end
        end
    end
end

------------------------------------------------------------
-- 掛
------------------------------------------------------------
ns.RegisterCallback("FramesCreated", "HostOverlay", function(f, set) Build(f, set) end)

-- 佈置完：整套就全部重畫（記 region 只記掛著的宿主）；單一 flyout（"one"）只畫它自己（效能審查 M4）。
-- 設定檔切換走整套佈置的這一條，不另外訂 ProfileChanged（效能審查 L4）
ns.RegisterCallback("Laid", "HostOverlay", function(reason, f)
    if reason == "one" and f then
        local part = Parts[f]
        if part and part.host and not InCombatLockdown() then Regions(part.host) end
        HostOverlay.Paint(f)
        HostOverlay.Watch()
        return
    end
    if not InCombatLockdown() then
        -- 名單上每顆的 region 第一次（與編輯模式結束後）全記：戰鬥中換頁掛到從沒掛過的按鈕也要能藏它的原生字；
        -- 之後只記掛著的宿主（level 可能變）
        if not seenAll or reason == "editmode" then
            seenAll = true
            ns.Bars.Each(function(_, name) Regions(name) end)
        else
            for _, part in pairs(Parts) do if part.host then Regions(part.host) end end
        end
        SwapCarried()
    end
    HostOverlay.PaintAll()
    HostOverlay.Watch()
end)

-- UI 縮放變了：外圈的 1px 照新的縮放重算（常駐的東西要自己聽，.claude/notes/wow-1px-border-rules.md 成因 ③）
local scaleEv = CreateFrame("Frame")
scaleEv:RegisterEvent("UI_SCALE_CHANGED")
scaleEv:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaleEv:SetScript("OnEvent", function()
    for _, part in pairs(Parts) do
        if part.host then LayoutRing(part) end
    end
end)

ns.OnStart("secure", function()
    Root.On("OnHome", function(f, name)
        local part = Parts[f]
        if not part then return end
        part.host = name
        LayoutRing(part)
        HostOverlay.Refresh(f)
        HostOverlay.Paint(f)
    end)
    Root.On("OnUnhome", function(f)
        local part = Parts[f]
        if not part then return end
        part.host, part.open = nil, false
        HostOverlay.Refresh(f)
        HostOverlay.Paint(f)
    end)
    Root.On("OnPlaced", function(f, side, _, _, tuck)
        local part = Parts[f]
        if not part then return end
        part.side = side
        part.tuck = tuck or 0
        LayoutRing(part)
        HostOverlay.Refresh(f)
        -- 片段 place 剛改過 grip 的 level：疊圖層照樣釘在宿主＋2（SetFixedFrameLevel 之外再保險一次）
        local r = part.host and regions[part.host]
        if part.under:IsShown() then part.under:SetFrameLevel((r and r.level or 1) + 2) end
    end)
    Root.On("OnOpen", function(f)
        local part = Parts[f]
        if part then part.open = true; HostOverlay.Refresh(f) end
    end)
    Root.On("OnShut", function(f)
        local part = Parts[f]
        if part then part.open = false; HostOverlay.Refresh(f) end
    end)
    -- 上次用的換了：只畫圖（戰鬥中也可以）；這個 flyout 根本不顯示上次用的就不必畫（效能審查 L1）
    Root.On("OnPicked", function(f)
        local fly = ns.Layout.rt.fly[f]
        if not fly then return end
        local showLast = fly.showLast
        if showLast == nil then showLast = ns.profile and ns.profile.showLast end
        if showLast or fly.hostIcon == "last" then HostOverlay.Paint(f) end
    end)
    Root.On("OnChanged", function(f)
        local part = Parts[f]
        if part then part.full = ns.Drop and ns.Drop.IsFull(f) or false end
        HostOverlay.Paint(f)
        HostOverlay.Refresh(f)
    end)
end)
