------------------------------------------------------------
-- 樣式快速選擇（設定頁那一節 ＋ 彈出的樣式庫）
--
-- 「單位 → 框架」表單最上面一節（Options/Tab_Unit.lua 的 FrameSpecs 插進來），只有
-- Core/Styles.lua 支援的單位有。2026-11-30 起這一節在表單裡**只佔兩小列**（十張卡攤在表單裡
-- 要捲兩頁才看得到下面的設定）：
--   表單那兩列：目前樣式的小示意圖＋名字（沒套過＝「自訂」），下一列靠左「更換樣式」「復原上一次」
--   樣式庫（「更換樣式」開的獨立視窗，貼在設定視窗旁邊）：
--     樣式卡每列三張、多的往下換列 → 點一下＝試穿（只有畫面上的預覽孿生換樣子，見 Options/Preview.lua 的
--     SetOverride），再點同一張＝脫掉
--     下一列：套用範圍下拉 ＋「套用樣式」（primary）＋「關閉」（normal）
--     再下一列：灰字說明
--     視窗跟設定視窗等高（上下緣錨在設定面板的上下緣）：動作列與灰字釘在底部，卡片區在中間捲動
--     （共用層 W.CreateScrollFrame，跟設定表單同一款捲動條）。2026-12-01 起；之前視窗照卡片撐高，
--     十八款排到六列以上就比畫面高、被 SetClampedToScreen 往上推
--     （使用者指定）
--   樣式庫一關＝脫掉試穿（看不到卡片卻還穿著，看起來像設定被改了）。表單那一列被藏起來
--   （換單位／換 chip／換分頁／關設定視窗／套用後表單重建）樣式庫就跟著關，不另外訂事件。
--
-- ⚠ 樣式庫掛 UIParent、strata FULLSCREEN、不開 toplevel：設定視窗是 toplevel（子孫的 strata 在繪製上
--   失效、點一下會 Raise），同 strata 的兩扇視窗前後會亂，要疊在它上面就得跨 strata
--   （.claude/notes/wow-toplevel-flattens-child-strata.md）。套用選項的彈窗（BuildOptionsPopup）掛在樣式庫底下
--   （FULLSCREEN_DIALOG），才不會被樣式庫蓋住。
--
-- 卡片上半是**示意圖**，不是實際繪製：用 Styles.Build 算出來的頭像／血條／能量條矩形，
-- 等比例縮小後拿幾塊純色貼圖拼骨架（所以目標側會自己鏡像、經典的能量條會錯開那一截）。
-- 水墨樣式多畫一層灰色的墨跡（墊在骨架底下）與圓形頭像＋圓相，見 Skeleton／DrawSkeleton。
-- 形狀樣式（斜切／膠囊）的條與頭像用畫面上同一組端蓋遮罩切（Core/Shapes.lua，遮罩建在示意圖區那個框上），
-- 框的裝飾（frame.decor，斜切的速度線）畫成中灰（像素的愛心照它自己的色）；白圈、柔和陰影省略。
-- 第二批：分格條掛同一張 REPEAT 遮罩；像素面板（frame.panelStyle "pixel"）與頭像的像素框用同一支 Shapes.PixelFrame 拼；
-- 粗外框（outline）與硬陰影照比例畫黑框與往右下偏的黑塊、頭像的圖內縮露出底色 —— 不畫的話像素／新粗獷跟別款分不出來。
-- 第三批：霓虹面板（frame.panelStyle "neon"）畫成兩個角切角的深色塊＋中灰外框（同一組切角遮罩圖）；盾形頭像掛同一張盾形遮罩；
-- 外框色（outlineColor）照它的色畫（"unit" 畫成職業色，同示意圖的血條）；菱形裝飾（decor 的 tex "diamond"）照它自己的色。
-- 第四批：毛筆條掛同一張毛筆遮罩（鏡像那張也是）、沒有襯底；印章頭像框照畫面上的算法畫成朱色（DB.INK_ACCENT）；
-- 宣紙名條（文字底板 boxStyle "paper"）照它的矩形鋪同一張宣紙（不上色，算進骨架範圍：名條是框的一大塊，不畫的話朱印少一半）；
-- 水彩暈染（墨跡的 color "unit"）畫成職業色（同示意圖的血條），不透明度照預設 0.92 × alphaScale。
-- 真正的預覽是畫面上的孿生。
--
-- 三態（.claude/skills/miliui-color-states）：卡片沒有身分色，走 Widgets 的中性那套 ——
--   閒置 0.115 底、滑過 0.23 底（只換明暗）；試穿中＝職業色 1px 邊框；
--   存檔的 udb.style 對得上的那張在名字下面多一行小字「目前」（跟試穿的邊框是兩個訊號，不混用）。
------------------------------------------------------------
local _, ns = ...

local L = ns.L
local W = ns.W
local P = ns.P
local Styles = ns.Styles

local Picker = {}
ns.Options.StylePicker = Picker

-- 套用範圍（只活在這次登入：每次開設定頁預設「只套用這個單位」比較不會手滑）
local scope = "unit"

-- 套用時的選項（Core/Styles/Assemble.lua 的 Styles.OPTIONS）：[樣式 id] = 這次登入在彈窗裡挑過的（只活在記憶體）。
-- 試穿與彈窗的預選依序看：這次挑過的 → 這個單位存檔裡套用中的（udb.styleOpts，樣式要對得上）→ 預設。
-- 施法條的「不顯示」不記（Styles.StoredChoices 的 noStore）：事實是開關本身，預選另外看開關（Styles.CastbarPreselect）
local lastChoices = {}
local function InitialChoices(unitKey, id)
    if lastChoices[id] then return lastChoices[id] end
    local udb = ns.GetUnitDB(unitKey)
    if udb and udb.style == id then return udb.styleOpts end
    -- 沒挑過、也不是套用中的那一款 ⇒ 施法條從不重疊開始（Styles.CASTBAR_DEFAULT）；不能用的單位照原本的排法
    return Styles.DefaultChoices()
end

local LABELS            -- [樣式 id] = 顯示名
local function StyleLabel(id)
    if not LABELS then
        LABELS = {}
        for _, def in ipairs(Styles.LIST) do LABELS[def.id] = def.label end
    end
    return id and LABELS[id] or nil
end

-- 會改長相的選項（沒有 apply 的）選了哪一個，接成一串顯示名（表單那一列的灰字）；沒有要列的 ⇒ nil
-- 施法條（Styles.CASTBAR_OPTION）：這個單位的施法條關著 ⇒ 列「不顯示」（看開關，不看存檔：不顯示不存進 styleOpts）；
-- 開著 ⇒ 實際的排法（存的不重疊／重疊；沒存、這個單位不能用 ⇒ 這款原本的樣子）不是沒挑過時的那個（不重疊）才列，
-- 不然每款後面都掛著「不重疊」；沒有施法條 ⇒ 不列
local function ChoiceSummary(id, raw, unitKey)
    local ch, parts = Styles.ResolveChoices(id, raw), {}
    for _, opt in ipairs(Styles.OptionList(id)) do
        local v = ch[opt.key]
        local show = not opt.apply and v ~= nil
        if opt == Styles.CASTBAR_OPTION then
            local udb = Styles.CASTBAR_OPTION.units[unitKey] and ns.GetUnitDB(unitKey)
            local cb = udb and udb.elements and udb.elements.castbar
            if type(cb) == "table" and cb.enabled == false then
                -- 預設就關著的（隊伍）不列：不然每款後面都掛著「不顯示」，看起來像樣式造成的
                local def = ns.DB.BuildDefaults().units[unitKey]
                local dcb = def and def.elements and def.elements.castbar
                v, show = "hidden", not (type(dcb) == "table" and dcb.enabled == false)
            else
                v = Styles.CastbarChoice(id, unitKey, v) or Styles.CastbarNaturalFor(id, unitKey)
                show = (v == "separate" or v == "overlap") and v ~= Styles.CASTBAR_DEFAULT
            end
        end
        if show then
            for _, c in ipairs(opt.choices or {}) do
                if c.value == v then parts[#parts + 1] = c.label end
            end
        end
    end
    return #parts > 0 and table.concat(parts, " · ") or nil
end

-- 目前在畫的列（弱鍵：面板丟掉之後 frame 刪不掉、但參照可以放掉）
-- [列的 frame] = refresh。試穿被設定頁以外的地方脫掉（進編輯模式、換設定檔、關面板）時靠它更新
local live = setmetatable({}, { __mode = "k" })

ns.RegisterCallback("PreviewOverrideChanged", "stylePicker", function()
    for frame, fn in pairs(live) do
        if frame:IsVisible() then fn() end
    end
end)

local function Say(msg)
    print("|cff4DD2FF" .. L["[MiliUI UF]"] .. "|r " .. msg)
end

------------------------------------------------------------
-- 示意圖
------------------------------------------------------------
local CARD_GAP  = 6        -- 卡與卡之間
local CARD_PAD  = 5        -- 卡片內距
local SCH_H     = 40       -- 樣式庫卡片的示意圖高度
local COLS      = 3        -- 樣式庫每列幾張
local CARD_W    = 124      -- 樣式庫卡片寬
local MINI_W, MINI_H = 54, 20   -- 表單那一列的小示意圖
local NAME_GAP  = 4        -- 示意圖與名字之間
local TAG_GAP   = 1        -- 名字與「目前」之間
local FILL_IDLE  = { 0.115, 0.115, 0.115, 1 }   -- 同 Widgets 的 WIDGET_FILL
local FILL_HOVER = { 0.23, 0.23, 0.23, 1 }      -- 同 normal 按鈕的滑過

-- 一個樣式的骨架：頭像／血條／能量條的矩形（元件座標，相對框 TOPLEFT、往下為負），
-- 照元件層級由下往上排（跟畫面上的疊法一樣：經典的頭像夾在能量條與血條之間）。
-- 水墨樣式另外帶墨跡的矩形（ink，Core/Ink.lua 的 Geometry，跟畫面上貼的同一支）與頭像的圓形／圓相：
-- 四款的條排法一樣，不畫墨跡的話四張卡長得一模一樣。墨跡與圓相**不算進** l/t/r/b
-- （縮放照舊只看條與頭像，墨跡伸出去的部分裁掉，見 DrawSkeleton）
-- styleId 在 Styles.CARD_AURAS 裡（團隊風格）：收在框裡的光環列也畫成小方塊（auras；不算進 l/t/r/b，都在框裡）——
-- 那款的長相就是格子裡的三排光環，只畫兩條的話跟精簡條分不出來
local function Skeleton(u, styleId)
    local els = u and u.elements or {}
    local items = {}
    local function add(kind, e, level)
        if type(e) == "table" and e.enabled ~= false and (e.w or 0) > 0 and (e.h or 0) > 0 then
            items[#items + 1] = { kind = kind, x = e.x or 0, y = e.y or 0, w = e.w, h = e.h,
                                  level = e.level or level, order = #items,
                                  circle = e.shape == "circle", ring = e.ring == "enso", ringFlip = e.ringFlip and true or false,
                                  seal = e.ring == "seal",
                                  -- 六角框（鬥陣特攻）：環照畫面上同一張圖、同一套尺寸（Shapes.HexRingSize），畫成職業色；柔光省略
                                  hexRing = e.ring == "hex",
                                  -- 斜切／膠囊／分格（條的 shape、頭像的 shape "slant"）；其餘 nil ＝ 照舊畫矩形
                                  shape = ns.Shapes.IsShaped(e.shape) and e.shape or nil, flip = ns.Shapes.BarFlip(e),
                                  segments = tonumber(e.segments),
                                  -- 粗外框、硬陰影、圖內縮（新粗獷）、像素框（像素）
                                  outline = math.max(0, tonumber(e.outline) or 0),
                                  hard = e.shadow == "hard" and (tonumber(e.shadowOffset) or ns.Shapes.HARD_OFFSET) or nil,
                                  hardA = tonumber(e.shadowAlpha) or 1,       -- 硬陰影的不透明度（鬥陣特攻 0.45）
                                  -- 不畫 1px 邊（同畫面上：頭像要明寫 border ＝ true 才補襯底，條是 border ＝ false 才不補）
                                  noBorder = (kind == "portrait" and e.border ~= true) or (kind ~= "portrait" and e.border == false),
                                  inset = math.max(0, tonumber(e.inset) or 0), bg = type(e.bg) == "table" and e.bg or nil,
                                  pixel = e.ring == "pixel" and (tonumber(e.ringWidth) or 2) or nil,
                                  -- 外框色（紋章的金框、霓虹頭像的單位色框）：表 ＝ 那個色、"unit" ＝ 職業色、nil ＝ 黑
                                  ocolor = (type(e.outlineColor) == "table" or e.outlineColor == "unit") and e.outlineColor or nil }
        end
    end
    add("mp", els.mpbar, 0)
    add("portrait", els.portrait, 3)
    add("hp", els.hpbar, 4)
    table.sort(items, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.order < b.order
    end)
    -- 宣紙名條（框層文字的 boxStyle "paper"，朱印）：一起算進 l/t/r/b（同下面的面板）
    local papers = {}
    for _, tx in ipairs(type(els.texts) == "table" and els.texts or {}) do
        if type(tx) == "table" and tx.enabled ~= false and tx.box and tx.boxStyle == "paper"
                and (tonumber(tx.w) or 0) > 0 and (tonumber(tx.h) or 0) > 0 then
            papers[#papers + 1] = { x = tonumber(tx.x) or 0, y = tonumber(tx.y) or 0, w = tx.w, h = tx.h }
        end
    end
    local l, t, r, b
    for _, list in ipairs({ items, papers }) do
        for _, it in ipairs(list) do
            local x2, y2 = it.x + it.w, it.y - it.h
            l = l and math.min(l, it.x) or it.x
            t = t and math.max(t, it.y) or it.y
            r = r and math.max(r, x2) or x2
            b = b and math.min(b, y2) or y2
        end
    end
    -- 像素面板（frame.panelStyle "pixel"）、霓虹面板（"neon"）：面板就是整個框，算進 l/t/r/b（不然面板的邊被裁掉）。
    -- 一般的 HUD 底板照舊不畫（第一批的卡長怎樣維持怎樣）
    local fdb = u and u.frame
    local panel
    if type(fdb) == "table" and fdb.panel and (fdb.panelStyle == "pixel" or fdb.panelStyle == "neon") then
        panel = { w = tonumber(fdb.w) or 0, h = tonumber(fdb.h) or 0, p = tonumber(fdb.panelPixel) or 2,
                  neon = fdb.panelStyle == "neon", c = tonumber(fdb.panelChamfer) or 6, flip = fdb.panelFlip == true }
        if l then
            l, t = math.min(l, 0), math.max(t, 0)
            r, b = math.max(r, panel.w), math.min(b, -panel.h)
        end
    end
    -- 經典版面的「三明治」：血條背景在頭像底下 ⇒ 示意圖不畫血條底，缺血那段露出頭像
    local hp, pt = els.hpbar, els.portrait
    local sandwich = type(hp) == "table" and type(pt) == "table" and pt.enabled ~= false
        and (hp.bgLevel or hp.level or 4) < (pt.level or 3)
    local ink = ns.Ink and ns.Ink.Geometry(u) or nil
    -- 框的裝飾（frame.decor）：跟墨跡一樣不算進 l/t/r/b（伸出骨架的部分裁掉）
    local decor
    if type(fdb) == "table" and type(fdb.decor) == "table" then
        decor = {}
        for _, d in ipairs(fdb.decor) do
            if type(d) == "table" and (tonumber(d.w) or 0) > 0 and (tonumber(d.h) or 0) > 0 then
                decor[#decor + 1] = { x = tonumber(d.x) or 0, y = tonumber(d.y) or 0, w = d.w, h = d.h,
                                      shape = d.shape, flip = d.flip and true or false,
                                      heart = d.tex == "heart", diamond = d.tex == "diamond",
                                      color = type(d.color) == "table" and d.color or nil }
            end
        end
    end
    -- 光環列的小方塊：照實際的錨點語意（growth 前兩字 ＝ 水平方向、x 是起點那一側；BT ＝ y 是底）與 centerOn 擺，
    -- 一排最多三顆（重要減益 num、增益 min(每排, 上限)）。開關不看：卡片畫的是這款的長相（減傷預設關也畫）
    local auras
    local spec = Styles.CARD_AURAS and Styles.CARD_AURAS[styleId]
    if spec then
        auras = {}
        for _, a in ipairs(spec) do
            local e = els[a.name]
            if type(e) == "table" then
                local w, h, sp = tonumber(e.w) or 0, tonumber(e.h) or 0, tonumber(e.spacing) or 0
                local n = math.min(3, tonumber(e.num) or math.min(tonumber(e.perRow) or 3, tonumber(e.maxCount) or 3))
                local g = e.growth or "LRTB"
                local x0 = (tonumber(e.x) or 0) - (ns.AuraRecords and ns.AuraRecords.CenterShift(e) or 0)
                local top = (tonumber(e.y) or 0) + (g:find("BT", 1, true) and h or 0)
                for i = 0, n - 1 do
                    local x = g:sub(1, 2) == "RL" and ((tonumber(e.x) or 0) - (i + 1) * w - i * sp) or (x0 + i * (w + sp))
                    auras[#auras + 1] = { x = x, y = top, w = w, h = h, c = a.color }
                end
            end
        end
    end
    return { items = items, l = l or 0, t = t or 0, r = r or 1, b = b or -1, sandwich = sandwich, ink = ink,
             decor = decor, panel = panel, papers = papers, auras = auras }
end

local function Rect(parent, sub, x, y, w, h, r, g, b)
    local tex = ns.Media.NoSnap(parent:CreateTexture(nil, "ARTWORK", nil, sub))
    tex:SetColorTexture(r, g, b, 1)
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    tex:SetSize(math.max(w, 0.01), math.max(h, 0.01))
    return tex
end

-- 一張貼圖畫在 (X, Y, w, h)（parent 座標，y 往下為負），伸出 parent（schW × schH）的部分用貼圖座標裁掉：
-- 墨跡與圓相會伸出骨架範圍，不能畫到隔壁卡。parent 也開了 SetClipsChildren，這裡是雙保險
-- （不賭引擎對 frame 自己的貼圖裁不裁）。flip＝水平翻轉（目標側）
local function CroppedTex(parent, layer, sub, file, X, Y, w, h, flip, schW, schH, r, g, b)
    if w <= 0 or h <= 0 then return nil end
    local x1, x2 = math.max(X, 0), math.min(X + w, schW)
    local y1, y2 = math.min(Y, 0), math.max(Y - h, -schH)          -- 上緣、下緣（往下為負）
    if x2 <= x1 or y1 <= y2 then return nil end
    local u1, u2 = (x1 - X) / w, (x2 - X) / w
    local v1, v2 = (Y - y1) / h, (Y - y2) / h
    if flip then u1, u2 = 1 - u1, 1 - u2 end
    local tex = ns.Media.NoSnap(parent:CreateTexture(nil, layer, nil, sub))
    tex:SetTexture(file)
    tex:SetTexCoord(u1, u2, v1, v2)
    tex:SetVertexColor(r, g, b, 1)
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x1, y1)
    tex:SetSize(x2 - x1, y1 - y2)
    return tex
end

-- 示意圖的墨與圓相：卡片底是深色（0.115），真的墨色（近黑）看不見 ⇒ 墨一律畫中灰、圓相淺灰；
-- 朱墨的底層照預設的朱色（Core/DB.lua 的 DB.INK_ACCENT）。框的裝飾（速度線）也畫中灰
local INK_GRAY, RING_GRAY = 0.42, 0.75

-- 一張貼圖套形狀（斜切／膠囊／分格）：遮罩建在示意圖區 sch 上，錨在 anchor（那一塊的矩形），端蓋寬照那一塊的高 h；
-- 分格的節距照 anchor 的寬 w 與格數 n（Core/Shapes.lua 的 SegPitch）。示意圖建一次就留著，art 用完即丟（不會再改形狀）
local function ShapeTex(sch, anchor, shape, flip, texs, h, w, n)
    ns.Shapes.Mask({}, anchor, shape, flip, texs, h, w, n)
end

-- 霓虹面板的兩個切角：corners 那兩個角各掛一張切角遮罩（Core/Shapes.lua 的 CHAMFER_FILE，該角的三角透明、c × c、
-- 錨在 anchor 的那個角；範圍外 CLAMPTOWHITE）。同畫面上那支 NeonPanel 的做法（遮罩不翻、預翻的圖）
local CORNER_POINT = { tl = "TOPLEFT", tr = "TOPRIGHT", bl = "BOTTOMLEFT", br = "BOTTOMRIGHT" }
local function ChamferTex(host, tex, anchor, c, corners)
    for _, k in ipairs(corners) do
        local m = host:CreateMaskTexture()
        m:SetTexture(ns.Shapes.CHAMFER_FILE[k], "CLAMPTOWHITE", "CLAMPTOWHITE")
        m:SetPoint(CORNER_POINT[k], anchor, CORNER_POINT[k], 0, 0)
        m:SetSize(math.max(c, 0.01), math.max(c, 0.01))
        tex:AddMaskTexture(m)
    end
end

-- 看不見的矩形，給像素框（Shapes.PixelFrame）當錨點：host 上的 (X, Y, w, h)
local function AnchorRect(host, X, Y, w, h)
    local a = host:CreateTexture(nil, "BACKGROUND")
    a:SetColorTexture(0, 0, 0, 0)
    a:SetPoint("TOPLEFT", host, "TOPLEFT", X, Y)
    a:SetSize(math.max(w, 0.01), math.max(h, 0.01))
    return a
end

-- 畫進 sch（schW × schH）。s ＝ 整組卡共用的縮放（各樣式的相對大小才看得出來）。
-- 血條 72%、能量條 60% 的填充：看起來是「條」而不是一塊色塊。
-- 顏色全部從職業色推（血條＝職業色、能量條＝壓暗一半），頭像是中性灰。
-- 卡片（樣式庫）與表單那一列的小示意圖都是建一次就留著，這支對同一個 sch 只會叫一次（貼圖不重建）
local function DrawSkeleton(sch, sk, s, schW, schH)
    local px = P.Pixel(1)
    local ar, ag, ab = W.Accent()
    local ox = (schW - (sk.r - sk.l) * s) / 2
    local oy = -(schH - (sk.t - sk.b) * s) / 2
    local overflow = sk.ink ~= nil
    for _, it in ipairs(sk.items) do
        if it.kind == "portrait" and (it.ring or it.pixel or it.seal or it.hexRing) then overflow = true end
        if it.hard or it.outline > 0 then overflow = true end
    end
    if sk.decor and #sk.decor > 0 then overflow = true end
    -- 墨跡、圓相、裝飾、粗外框與硬陰影會伸出骨架範圍：示意圖區裁掉超出的部分（見 CroppedTex）
    if overflow then sch:SetClipsChildren(true) end
    -- 像素面板：整個框，畫在骨架底下（內填 BACKGROUND 0、黑框與斜面 BORDER；同畫面上那支 PixelFrame）
    local pn = sk.panel
    if pn and pn.neon then
        -- 霓虹面板：中灰外框（每邊外擴 1px、切角 c ＋ (2 − √2)·px，同畫面上的算法）墊在深色內填（切角 c）底下。
        -- 內填畫成不透明（卡片底色上看不出半透明），掃描線與光暈省略
        local X, Y = ox + (0 - sk.l) * s, oy - (sk.t - 0) * s
        local w, h, c = pn.w * s, pn.h * s, pn.c * s
        local corners = pn.flip and { "tr", "bl" } or { "tl", "br" }
        local outer = Rect(sch, -8, X - px, Y + px, w + 2 * px, h + 2 * px, INK_GRAY, INK_GRAY, INK_GRAY)
        outer:SetDrawLayer("BACKGROUND", -8)
        ChamferTex(sch, outer, outer, c + (2 - math.sqrt(2)) * px, corners)
        local f = ns.Shapes.NEON_FILL
        local fill = Rect(sch, -7, X, Y, w, h, f.r + 0.03, f.g + 0.03, f.b + 0.03)
        fill:SetDrawLayer("BACKGROUND", -7)
        ChamferTex(sch, fill, fill, c, corners)
    elseif pn then
        local c = ns.Shapes.PIXEL_FILL
        local a = AnchorRect(sch, ox + (0 - sk.l) * s, oy - (sk.t - 0) * s, pn.w * s, pn.h * s)
        ns.Shapes.PixelFrame({}, sch, a, { p = pn.p * s, out = 0, fill = { r = c.r, g = c.g, b = c.b, a = 0.92 } })
    end
    -- 墨跡畫在骨架**底下**（BACKGROUND；朱墨兩層 sublevel 0／1，朱色在下）。
    -- 水彩（color "unit"）：職業色（同示意圖的血條），不透明度照預設 0.92 × alphaScale（不然一整塊職業色把條吃掉）
    local g = sk.ink
    if g then
        local X = ox + (g.left - sk.l) * s
        local Y = oy - (sk.t - g.top) * s
        for i, layer in ipairs(g.layers) do
            local c = layer.color == "accent" and ns.DB.INK_ACCENT or nil
            local r, gg, b = c and c.r or INK_GRAY, c and c.g or INK_GRAY, c and c.b or INK_GRAY
            if layer.color == "unit" then r, gg, b = ar, ag, ab end
            local tex = CroppedTex(sch, "BACKGROUND", i - 1, layer.file, X, Y, g.w * s, g.h * s, g.flip, schW, schH, r, gg, b)
            if tex and layer.color == "unit" then tex:SetVertexColor(r, gg, b, 0.92 * (tonumber(g.alphaScale) or 1)) end
        end
    end
    -- 宣紙名條：同一張宣紙、不上色，墊在骨架底下（BACKGROUND，墨跡與裝飾之上；朱印沒有墨跡）
    for _, pp in ipairs(sk.papers or {}) do
        CroppedTex(sch, "BACKGROUND", 3, ns.Media.CRAFT_PAPER.file, ox + (pp.x - sk.l) * s, oy - (sk.t - pp.y) * s,
                   pp.w * s, pp.h * s, false, schW, schH, 1, 1, 1)
    end
    -- 框的裝飾（斜切的速度線）：中灰，畫在骨架底下（BACKGROUND，墨跡之上）；形狀照畫面上同一組端蓋。
    -- 像素的愛心：同一張 shape-heart.png、照它自己的色（灰的愛心認不出來）
    for _, d in ipairs(sk.decor or {}) do
        local X = ox + (d.x - sk.l) * s
        local Y = oy - (sk.t - d.y) * s
        local tex = ns.Media.NoSnap(sch:CreateTexture(nil, "BACKGROUND", nil, 2))
        if d.heart or d.diamond then
            -- 像素的愛心、紋章的菱形：照它自己的色（灰的認不出來）
            local c = d.color
            tex:SetTexture(d.heart and ns.Shapes.HEART_FILE or ns.Shapes.DIAMOND_FILE)
            tex:SetVertexColor(c and c.r or INK_GRAY, c and c.g or INK_GRAY, c and c.b or INK_GRAY, 1)
        else
            tex:SetColorTexture(INK_GRAY, INK_GRAY, INK_GRAY, 1)
        end
        tex:SetPoint("TOPLEFT", sch, "TOPLEFT", X, Y)
        tex:SetSize(math.max(d.w * s, 0.01), math.max(d.h * s, 0.01))
        if ns.Shapes.IsShaped(d.shape) then ShapeTex(sch, tex, d.shape, d.flip, { tex }, d.h * s) end
    end
    for i, it in ipairs(sk.items) do
        -- 每塊用四個子層（硬陰影／襯底或底／底或填充／填充或邊框），整張最多三塊 ⇒ -8 … 3，落在 -8 … 7 之內
        local sub = -8 + (i - 1) * 4
        local X = ox + (it.x - sk.l) * s
        local Y = oy - (sk.t - it.y) * s
        local w, h = it.w * s, it.h * s
        local iw, ih = w - 2 * px, h - 2 * px
        local capped = it.shape and ns.Shapes.IsCapped(it.shape)
        local whole = it.shape and ns.Shapes.IsWhole(it.shape)              -- 盾形：一張遮罩拉到那一塊的矩形
        local seg = it.shape == "segments"
        local ot = it.outline * s                                 -- 粗外框（示意圖的比例）
        -- 硬陰影：外輪廓（外擴粗外框）往右下偏；沒有粗外框的分格條照分格切（同 Core/Shapes.lua 的 Backing）
        -- 斜格（pips）：沒有粗外框時影子照斜格切（每一格自己的影子）；有粗外框時外輪廓是「/」平行四邊形（同 Backing）
        local pips = it.shape == "pips"
        if it.hard then
            local d = it.hard * s
            local hd = Rect(sch, sub, X - ot + d, Y + ot - d, w + 2 * ot, h + 2 * ot, 0, 0, 0)
            if it.hardA < 1 then hd:SetColorTexture(0, 0, 0, math.max(0, it.hardA)) end
            if capped then
                ShapeTex(sch, hd, it.shape, it.flip, { hd }, h + 2 * ot)
            elseif (seg or pips) and ot <= 0 then
                ShapeTex(sch, hd, it.shape, nil, { hd }, h, w, it.segments)
            elseif pips then
                ShapeTex(sch, hd, "slant", it.flip, { hd }, h + 2 * ot)
            end
        end
        if it.shape or ot > 0 then
            -- 斜切／膠囊／分格／粗外框：子層改成 襯底（黑、端蓋形狀每邊大 1px，粗外框每邊大外框粗細）／底／填充，不畫四條邊。
            -- 分格沒有襯底（格距透出底下）。底與填充鋪滿那一塊的矩形、掛同一組遮罩（錨在底那張上）⇒ 填充的右端是垂直切口，
            -- 同畫面上的條
            -- 沒有粗外框時，端蓋形狀與整張遮罩補 1px 襯底（毛筆不補，同畫面上的 Shapes.AutoBacking）
            local t = (ot > 0) and ot or ((ns.Shapes.AutoBacking(it.shape) and not it.noBorder) and px or 0)
            if t > 0 then
                -- 外框色（outlineColor）：表 ＝ 那個色（紋章的金）、"unit" ＝ 職業色（同示意圖的血條）、沒有 ＝ 黑
                local oc = it.ocolor
                local r0, g0, b0 = 0, 0, 0
                if oc == "unit" then
                    r0, g0, b0 = ar, ag, ab
                elseif type(oc) == "table" then
                    r0, g0, b0 = oc.r or 0, oc.g or 0, oc.b or 0
                end
                local under = Rect(sch, sub + 1, X - t, Y + t, w + 2 * t, h + 2 * t, r0, g0, b0)
                if capped or whole then ShapeTex(sch, under, it.shape, it.flip, { under }, h + 2 * t)
                elseif pips then ShapeTex(sch, under, "slant", it.flip, { under }, h + 2 * t) end
            end
            local base
            if it.kind == "portrait" then
                -- 圖內縮（新粗獷）：底色鋪滿、灰色的圖往內縮 ⇒ 露出一圈底色
                local ins = it.inset * s
                if ins > 0 and it.bg then
                    base = Rect(sch, sub + 2, X, Y, w, h, it.bg.r or 0, it.bg.g or 0, it.bg.b or 0)
                    Rect(sch, sub + 3, X + ins, Y - ins, w - 2 * ins, h - 2 * ins, 0.30, 0.30, 0.30)
                else
                    base = Rect(sch, sub + 2, X, Y, w, h, 0.30, 0.30, 0.30)
                end
                if it.shape then ShapeTex(sch, base, it.shape, it.flip, { base }, h, w, it.segments) end
            else
                base = Rect(sch, sub + 2, X, Y, w, h, 0.12, 0.12, 0.12)
                local k = (it.kind == "hp") and 0.85 or 0.45
                local frac = (it.kind == "hp") and 0.72 or 0.6
                local fill = Rect(sch, sub + 3, X, Y, w * frac, h, ar * k, ag * k, ab * k)
                if it.shape then ShapeTex(sch, base, it.shape, it.flip, { base, fill }, h, w, it.segments) end
            end
        elseif it.kind == "portrait" and it.circle then
            -- 圓形頭像：整塊套同一張圓形遮罩（Elements/Portrait.lua 用的那張），不畫方框
            local disc = Rect(sch, sub + 1, X, Y, w, h, 0.30, 0.30, 0.30)
            local mask = sch:CreateMaskTexture()
            mask:SetTexture(ns.Media.CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetPoint("TOPLEFT", sch, "TOPLEFT", X, Y)
            mask:SetSize(math.max(w, 0.01), math.max(h, 0.01))
            disc:AddMaskTexture(mask)
            -- 圓相：同畫面上的算法（2R ÷ inner 見方、中心對齊頭像中心），用掉邊框那一個子層
            if it.ring then
                local enso = ns.Media.INK_ENSO
                local side = math.min(w, h) / enso.inner
                CroppedTex(sch, "ARTWORK", sub + 3, enso.file, X + w / 2 - side / 2, Y - h / 2 + side / 2,
                           side, side, it.ringFlip, schW, schH, RING_GRAY, RING_GRAY, RING_GRAY)
            end
        elseif it.kind == "portrait" then
            Rect(sch, sub + 1, X + px, Y - px, iw, ih, 0.30, 0.30, 0.30)
            -- 印章（朱印）：同畫面上的算法（頭像短邊 ÷ (inner ＋ SEAL_OVERLAP) 見方、中心對齊頭像），朱色、用掉邊框那一個子層
            if it.seal then
                local side = math.min(w, h) / (ns.Media.CRAFT_SEAL.inner + ns.Shapes.SEAL_OVERLAP)
                local c = ns.DB.INK_ACCENT
                CroppedTex(sch, "ARTWORK", sub + 3, ns.Media.CRAFT_SEAL.file, X + w / 2 - side / 2, Y - h / 2 + side / 2,
                           side, side, false, schW, schH, c.r, c.g, c.b)
            end
        else
            -- 經典的三明治：血條沒有自己的底（頭像從缺血那段透出來）
            if not (it.kind == "hp" and sk.sandwich) then
                Rect(sch, sub + 1, X + px, Y - px, iw, ih, 0.12, 0.12, 0.12)
            end
            local k = (it.kind == "hp") and 0.85 or 0.45
            local frac = (it.kind == "hp") and 0.72 or 0.6
            Rect(sch, sub + 2, X + px, Y - px, iw * frac, ih, ar * k, ag * k, ab * k)
        end
        -- 1px 黑邊畫成四條（不是整塊鋪黑再內縮：三明治的血條那樣會把底下的頭像整塊蓋黑）。圓形頭像、形狀塊、粗外框不畫
        if not (it.kind == "portrait" and (it.circle or it.seal)) and not it.shape and ot <= 0 then
            Rect(sch, sub + 3, X, Y, w, px, 0, 0, 0)
            Rect(sch, sub + 3, X, Y - h + px, w, px, 0, 0, 0)
            Rect(sch, sub + 3, X, Y, px, h, 0, 0, 0)
            Rect(sch, sub + 3, X + w - px, Y, px, h, 0, 0, 0)
        end
        -- 頭像的像素框（像素）：同畫面上那支 PixelFrame（外擴 p、內填透明），畫在比示意圖區高一層的子框上 ⇒ 壓在頭像上
        if it.kind == "portrait" and it.pixel then
            local rf = CreateFrame("Frame", nil, sch)
            rf:SetAllPoints(sch)
            rf:SetFrameLevel(sch:GetFrameLevel() + 1)
            local p = it.pixel * s
            ns.Shapes.PixelFrame({}, rf, AnchorRect(rf, X, Y, w, h), { p = p, out = p })
        end
        -- 頭像的六角框（鬥陣特攻）：同畫面上的算法（環 ＝ 頭像每邊少 HEX_OVERLAP 再 ÷ HEX_RING_INNER，中心對齊），職業色，
        -- 用掉邊框那一個子層（六角頭像沒有 1px 邊）
        if it.kind == "portrait" and it.hexRing then
            local rw, rh = ns.Shapes.HexRingSize(it.w, it.h)        -- 版面單位算（重疊量是版面單位），再照示意圖的比例縮
            rw, rh = rw * s, rh * s
            CroppedTex(sch, "ARTWORK", sub + 3, ns.Shapes.HEXRING_FILE, X + w / 2 - rw / 2, Y - h / 2 + rh / 2,
                       rw, rh, false, schW, schH, ar, ag, ab)
        end
    end
    -- 收在框裡的光環列（Skeleton 的 auras）：畫在比示意圖區高一層的子框上 ⇒ 壓在兩條上（同畫面上光環蓋過血條）
    if sk.auras and #sk.auras > 0 then
        local af = CreateFrame("Frame", nil, sch)
        af:SetAllPoints(sch)
        af:SetFrameLevel(sch:GetFrameLevel() + 2)
        for _, a in ipairs(sk.auras) do
            local X, Y = ox + (a.x - sk.l) * s, oy - (sk.t - a.y) * s
            Rect(af, 0, X, Y, a.w * s, a.h * s, 0, 0, 0)
            Rect(af, 1, X + px, Y - px, a.w * s - 2 * px, a.h * s - 2 * px, a.c[1], a.c[2], a.c[3])
        end
    end
end

------------------------------------------------------------
-- 卡片列
------------------------------------------------------------
local function PaintCard(card, hover)
    card:SetBackdropColor(unpack(hover and FILL_HOVER or FILL_IDLE))
    if card.trying then
        card:SetBackdropBorderColor(W.Accent(1))
    else
        card:SetBackdropBorderColor(0, 0, 0, 1)
    end
end

local function MeasureLine(fs)
    fs:SetText("A")
    local h = fs:GetStringHeight()
    return (h and h > 0) and h or 14
end

-- 一個單位的整組卡：建在 parent 裡、從 parent 的 TOPLEFT 排起。回傳 總高, refresh
local function BuildCards(parent, unitKey)
    local cardW = CARD_W
    local schW = cardW - 2 * CARD_PAD

    -- 各樣式的骨架與共用縮放
    local skels, maxW, maxH = {}, 1, 1
    for i, def in ipairs(Styles.LIST) do
        local sk = Skeleton(Styles.Build(Styles.CardUnit(unitKey, def.id), def.id), def.id)
        skels[i] = sk
        maxW = math.max(maxW, sk.r - sk.l)
        maxH = math.max(maxH, sk.t - sk.b)
    end
    local s = math.min(schW / maxW, SCH_H / maxH)

    local cards = {}
    local nameH, tagH = 0, 0
    for i, def in ipairs(Styles.LIST) do
        local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
        card.styleId = def.id
        W.Stylize(card, FILL_IDLE, { 0, 0, 0, 1 })

        local sch = CreateFrame("Frame", nil, card)
        sch:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PAD, -CARD_PAD)
        sch:SetSize(schW, SCH_H)
        DrawSkeleton(sch, skels[i], s, schW, SCH_H)

        -- 名字：放不下就換行（歐語的「Klassisches Porträt」要兩行），
        -- 整組卡用同一個高度，列才會齊
        local name = card:CreateFontString(nil, "OVERLAY")
        name:SetFontObject(W.fontNormal)
        name:SetWidth(cardW - 8)
        name:SetJustifyH("CENTER")
        name:SetJustifyV("TOP")
        name:SetWordWrap(true)
        name:SetNonSpaceWrap(true)
        local lineH = MeasureLine(name)
        name:SetText(def.label)
        local h = name:GetStringHeight()
        if not h or h <= 0 then h = lineH * 2 end   -- 量不到就留兩行，寧可鬆也不要截
        nameH = math.max(nameH, h)
        card.nameFS = name

        local tag = card:CreateFontString(nil, "OVERLAY")
        tag:SetFontObject(W.fontSmall)
        tag:SetJustifyH("CENTER")
        tagH = math.max(tagH, MeasureLine(tag))
        tag:SetText(L["Current"])
        tag:Hide()
        card.tag = tag

        card:SetScript("OnEnter", function(self) PaintCard(self, true) end)
        card:SetScript("OnLeave", function(self) PaintCard(self, false) end)
        card:SetScript("OnClick", function(self)
            if InCombatLockdown() then
                Say(L["Can't change settings during combat"])
                return
            end
            -- 再點一次試穿中的那張＝脫掉
            if ns.Preview.OverrideTag(unitKey) == self.styleId then
                ns.Preview.ClearOverride(unitKey)
            else
                local tbl = Styles.Compose(unitKey, self.styleId, InitialChoices(unitKey, self.styleId))
                if tbl then ns.Preview.SetOverride(unitKey, tbl, self.styleId) end
            end
        end)
        cards[i] = card
    end

    nameH = math.ceil(nameH)
    tagH = math.ceil(tagH)
    local cardH = CARD_PAD + SCH_H + NAME_GAP + nameH + TAG_GAP + tagH + CARD_PAD
    -- 每列 COLS 張，多的往下換列（列距同卡距）
    local rows = math.ceil(#cards / COLS)
    for i, card in ipairs(cards) do
        P.Size(card, cardW, cardH)
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        card:SetPoint("TOPLEFT", parent, "TOPLEFT", col * (cardW + CARD_GAP), -row * (cardH + CARD_GAP))
        card.nameFS:SetHeight(nameH)
        card.nameFS:SetPoint("TOP", card, "TOP", 0, -(CARD_PAD + SCH_H + NAME_GAP))
        card.tag:SetPoint("TOP", card.nameFS, "BOTTOM", 0, -TAG_GAP)
    end

    local function Refresh()
        local trying = ns.Preview.OverrideTag(unitKey)
        local udb = ns.GetUnitDB(unitKey)
        local cur = udb and udb.style
        for _, card in ipairs(cards) do
            card.trying = (trying == card.styleId)
            card.tag:SetShown(cur == card.styleId)
            PaintCard(card, card:IsVisible() and card:IsMouseOver())
        end
    end
    return rows * cardH + (rows - 1) * CARD_GAP, Refresh
end

------------------------------------------------------------
-- 樣式庫（獨立視窗）
------------------------------------------------------------
local BTN_H    = 22
local GAL_PAD  = 12
local GAL_GAP  = 6         -- 與設定視窗之間
local GAL_TOP  = 38        -- 標題列佔掉的高度（卡片區從這裡往下）
local SCROLL_W = 20        -- 共用層 W.CreateScrollFrame 給捲動條留的右側寬度
local CARDS_W  = COLS * CARD_W + (COLS - 1) * CARD_GAP
local GAL_W    = GAL_PAD * 2 + CARDS_W + SCROLL_W
local ACT_ONE, ACT_TWO = 30, 58     -- 動作列：一列放得下／按鈕換到第二列

local gallery               -- 建一次重用；.unit ＝ 現在開給哪個單位
local optPopup              -- 套用選項的彈窗（OpenOptions），建一次重用

-- unitKey 有給＝表單那一列被藏起來時叫的（換單位／換分頁／關設定視窗／表單重建）。
-- 套用樣式之後表單會在下一幀重建、舊的那一列被藏起來，那不是玩家要走：套用後的一小段時間內不收
-- （使用者指定：按「套用樣式」不要關視窗——可能接著想再套到全部單位、或換一款試）
-- ⚠ 豁免只給「設定視窗還開著」的情況（表單重建）。設定視窗本身被關掉（套用後馬上按 Esc）時那一列
-- 一樣會被藏起來、而且落在豁免時間內 ⇒ 以前會略過、樣式庫孤零零留在畫面上（實機回報兩次，
-- 只有 0.5 秒內按 Esc 才重現）。設定視窗不在了就一律收。
local KEEP_OPEN = 0.5
local function CloseGallery(unitKey)
    if not (gallery and gallery:IsShown()) then return end
    if unitKey then
        if gallery.unit ~= unitKey then return end
        -- IsVisible 不是 IsShown：Options.panel 是骨架視窗裡的面板，Esc 藏的是外層視窗，
        -- 面板自己的顯示旗標還是 true
        local panel = ns.Options and ns.Options.panel
        local panelOpen = panel and panel:IsVisible()
        if panelOpen and gallery.keepUntil and GetTime() < gallery.keepUntil then return end
    end
    gallery:Hide()
end

-- 套用，視窗留著
local function ApplyKeep(keys, id, opts)
    if gallery then gallery.keepUntil = GetTime() + KEEP_OPEN end
    Styles.ApplyMany(keys, id, opts)
    if gallery and gallery:IsShown() then gallery.Refresh() end
end

-- 「套用樣式」要套哪一款：試穿中的那張；沒在試穿但範圍選了「全部單位」＝把這個單位目前的樣式
-- 套到全部（使用者指定：先套這個單位、再想套到全部時按鈕要亮得起來）。都不是就回 nil（按鈕暗著）
local function ApplyTarget(unitKey)
    if not unitKey then return nil end
    local trying = ns.Preview.OverrideTag(unitKey)
    if trying then return trying end
    if scope == "all" then
        local udb = ns.GetUnitDB(unitKey)
        local cur = udb and udb.style
        for _, def in ipairs(Styles.LIST) do
            if def.id == cur then return cur end
        end
    end
    return nil
end

------------------------------------------------------------
-- 套用選項的彈窗（2026-12-01 使用者要求；取代對戰原本「搬過去／留在原位」那個兩鈕彈窗）
--
-- 樣式有要玩家挑的東西（Core/Styles/Assemble.lua 的 Styles.OptionList：對戰搬不搬位置、一個入口底下的幾種變體、每款共用的施法條…）
-- 時，樣式庫的「套用樣式」先跳這個，挑完按彈窗裡的「套用樣式」才真的套；沒有選項的樣式照舊直接套。
--   版面由上往下：標題＝樣式名（區段標題）→ 每個選項一節：白字小標、一排選項按鈕（選中的 primary、其餘 normal——
--   開關型的「開」＝ primary，.claude/notes/project-miliui-button-variants.md；放不下換排）、底下灰字（選項的說明，
--   下一行接選中那一個的說明）→ 最底下靠右「套用樣式」（primary）「取消」（normal）。Esc ＝ 取消，背後一層遮罩擋住樣式庫。
--   會改長相的選項（沒有 apply 的）一按，預覽孿生就換成那個選擇（試穿跟著走）；搬位置這種套用當下才做的動作看不到。
--   挑過的（會改長相的那幾個）記在 lastChoices：取消也留著（預覽上已經是那個樣子了，下次開彈窗、點卡片試穿都從它開始）；
--   搬位置這種動作不記，每次都從預設（不搬）開始。
--   有 allow 的選項（每款共用的施法條，Styles.CASTBAR_OPTION）：這次套用範圍裡沒有一個單位能用的選擇反灰、點不了
--   （例：膠囊的「重疊」、只套首領時的「重疊」）；預選走選項自己的 preselect，不預選反灰的。
--   施法條那一題被親手點過（p.castbarTouched）⇒ 試穿與套用才動施法條的開關；接受預選、點卡片試穿 ⇒ 開關照存檔。
-- 每款樣式的那幾節各建一次（frame 刪不掉，建了就留著），開的時候只亮這次要問的（Styles.OptionsFor 照套用範圍過濾）。
-- 掛在樣式庫底下、FULLSCREEN_DIALOG（樣式庫是 FULLSCREEN），同共用層的確認彈窗。
------------------------------------------------------------
local POP_W, POP_PAD, POP_BTN_H = 360, 14, 22
local POP_TITLE = 10 + 22 + 10        -- 標題列：上緣 10＋區段標題 22＋到第一節 10
local function BuildOptionsPopup(g)
    local mask = CreateFrame("Frame", nil, g, "BackdropTemplate")
    mask:SetAllPoints(g)
    mask:SetFrameStrata("FULLSCREEN_DIALOG")
    mask:SetFrameLevel(400)
    mask:EnableMouse(true)
    mask:SetBackdrop({ bgFile = "Interface\\BUTTONS\\WHITE8X8" })
    mask:SetBackdropColor(0.15, 0.15, 0.15, 0.7)
    mask:Hide()

    local p = W.CreateFrame(nil, g, POP_W, 120)
    W.CloseOnEscape(p)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel(410)
    p:SetBackdropBorderColor(W.Accent(1))
    p:SetPoint("CENTER", g, "CENTER")
    p.sets = {}             -- [樣式 id] = { [選項 key] = 那一節 }
    p.shown = {}
    local inner = POP_W - 2 * POP_PAD

    p.title = W.CreateSectionTitle(p, "", inner)
    p.title:SetPoint("TOPLEFT", POP_PAD, -10)

    local cancel = W.CreateButton(p, CANCEL, "normal", 60, POP_BTN_H)
    W.FitButton(cancel, 60, POP_BTN_H)
    cancel:SetPoint("BOTTOMRIGHT", -POP_PAD, POP_PAD)
    local ok = W.CreateButton(p, L["Apply style"], "primary", 60, POP_BTN_H)
    W.FitButton(ok, 60, POP_BTN_H)
    ok:SetPoint("RIGHT", cancel, "LEFT", -6, 0)

    -- 一節：小標＋一排選項按鈕＋灰字
    local function Section(opt)
        local s = { opt = opt, buttons = {} }
        s.label = p:CreateFontString(nil, "OVERLAY")
        s.label:SetFontObject(W.fontNormal)
        s.label:SetJustifyH("LEFT")
        s.label:SetText(opt.label)
        s.row = CreateFrame("Frame", nil, p)
        s.row:SetWidth(inner)
        for i, c in ipairs(opt.choices or {}) do
            local b = W.CreateButton(s.row, c.label, "normal", 60, POP_BTN_H)
            W.FitButton(b, 60, POP_BTN_H)
            b.value = c.value
            b:SetScript("OnClick", function() p.Pick(opt, c.value) end)
            s.buttons[i] = b
        end
        s.desc = p:CreateFontString(nil, "OVERLAY")
        s.desc:SetFontObject(W.fontSmall)
        s.desc:SetJustifyH("LEFT")
        s.desc:SetWordWrap(true)
        s.desc:SetWidth(inner)
        return s
    end

    -- 選中的按鈕換 primary、灰字換成這個選擇的說明。
    -- 有 allow 的選項（施法條）：這次套用範圍裡用得到這題的單位全部都不能用的選擇 ⇒ 按鈕反灰、點不了（共用層按鈕的
    -- SetEnabled：字變灰、不吃點擊）；只有部分單位不能用的照樣能選（那些單位照原本的排法），灰字多一行說明
    function p.Paint()
        for _, s in ipairs(p.shown) do
            local v = p.choices[s.opt.key]
            local lines = { s.opt.desc }
            local partial = false
            for i, c in ipairs(s.opt.choices or {}) do
                local any, all = Styles.ChoiceAllowed(p.id, s.opt, c.value, p.keys)
                s.buttons[i]:SetEnabled(any)
                if not all then partial = true end
                W.SetButtonVariant(s.buttons[i], c.value == v and "primary" or "normal")
                if c.value == v and c.desc then lines[#lines + 1] = c.desc end
            end
            if partial then
                lines[#lines + 1] = L["Greyed out: none of the units being styled can use it. Units that can't use the chosen one keep this style's own layout."]
            end
            s.desc:SetText(table.concat(lines, "\n"))
        end
    end

    -- 由上往下排、照內容定高（灰字的行數跟著選擇變）
    function p.Layout()
        local y = -POP_TITLE
        for _, s in ipairs(p.shown) do
            s.label:ClearAllPoints()
            s.label:SetPoint("TOPLEFT", POP_PAD, y)
            y = y - 18
            local _, h = W.FlowLayout(s.row, s.buttons, inner, 6, 6, POP_BTN_H)
            s.row:ClearAllPoints()
            s.row:SetPoint("TOPLEFT", POP_PAD, y)
            s.row:SetHeight(h)
            y = y - h
            local text = s.desc:GetText()
            if text and text ~= "" then
                s.desc:ClearAllPoints()
                s.desc:SetPoint("TOPLEFT", POP_PAD, y - 6)
                local dh = s.desc:GetStringHeight() or 0
                if dh <= 0 then dh = 14 end
                y = y - 6 - dh
            end
            y = y - 14
        end
        P.Height(p, -y + POP_BTN_H + POP_PAD)
    end

    function p.Pick(opt, value)
        p.choices[opt.key] = value
        -- 施法條那一題被親手點過 ⇒ 試穿與套用才動施法條的開關（不顯示＝關、重疊／不重疊＝開；Styles.Compose 的第四個參數）。
        -- 沒點過（接受預選）就只照選擇改排法、開關照存檔
        if opt == Styles.CASTBAR_OPTION then p.castbarTouched = true end
        -- 只記會改長相的選擇；搬位置這種動作每次都從預設（不搬）開始，免得下次一按就又搬一次；施法條的「不顯示」也不記
        lastChoices[p.id] = Styles.StoredChoices(p.id, p.choices) or {}
        p.Paint()
        p.Layout()
        -- 會改長相的選項：預覽孿生換成這個選擇（施法條點過的話開關也照選擇，孿生重建讀得到 Compose 掛的旗標）
        if not opt.apply and g.unit then
            local tbl = Styles.Compose(g.unit, p.id, p.choices, p.castbarTouched)
            if tbl then ns.Preview.SetOverride(g.unit, tbl, p.id) end
        end
    end

    function p.Open(id, keys)
        p.id, p.keys = id, keys
        p.castbarTouched = false
        p.choices = Styles.ResolveChoices(id, InitialChoices(g.unit, id))
        -- 有 preselect 的選項（施法條）：交給它定（Styles.CastbarPreselect：開彈窗的單位施法條關著 ⇒ 不顯示；
        -- 否則存過的不重疊／重疊（這次範圍能用才算）；再不然這款原本的樣子），不預選反灰的
        for _, opt in ipairs(Styles.OptionsFor(id, keys)) do
            if opt.preselect then p.choices[opt.key] = opt.preselect(id, g.unit, keys, p.choices[opt.key]) end
        end
        for _, set in pairs(p.sets) do
            for _, s in pairs(set) do s.label:Hide(); s.row:Hide(); s.desc:Hide() end
        end
        local set = p.sets[id] or {}
        p.sets[id] = set
        p.shown = {}
        for _, opt in ipairs(Styles.OptionsFor(id, keys)) do
            local s = set[opt.key] or Section(opt)
            set[opt.key] = s
            s.label:Show(); s.row:Show(); s.desc:Show()
            p.shown[#p.shown + 1] = s
        end
        p.title.text:SetText(StyleLabel(id) or id)
        p.Paint()
        p:Show()
        p.Layout()
    end

    ok:SetScript("OnClick", function()
        if InCombatLockdown() then
            Say(L["Can't change settings during combat"])
            return
        end
        local id, keys, ch, touched = p.id, p.keys, p.choices, p.castbarTouched
        p:Hide()
        if id and keys then ApplyKeep(keys, id, { choices = ch, castbarTouched = touched }) end
    end)
    cancel:SetScript("OnClick", function() p:Hide() end)
    -- HookScript 不是 SetScript：W.CreateFrame 掛的 1px 外框對帳在 OnShow 上，蓋掉會少一條邊
    p:HookScript("OnShow", function() mask:Show() end)
    p:HookScript("OnHide", function() mask:Hide() end)
    -- 建完先關掉：建出來預設是顯示的，對已經顯示的框 Show() 不會觸發 OnShow（遮罩出不來），同共用層的彈窗
    p:Hide()
    return p
end

local function BuildGallery()
    local g = W.CreateFrame("MiliUIUF_StyleGallery", UIParent, GAL_W, 200)
    g:SetFrameStrata("FULLSCREEN")
    g:SetClampedToScreen(true)
    g:SetBackdropBorderColor(W.Accent(1))
    g:Hide()
    g.sets = {}             -- [unitKey] = { frame, height, refresh }

    local inner = GAL_W - 2 * GAL_PAD
    g.title = W.CreateSectionTitle(g, L["Choose a style"], inner)
    g.title:SetPoint("TOPLEFT", GAL_PAD, -8)

    local dd = W.CreateDropdown(g, 140, {
        { text = L["This unit only"], value = "unit" },
        { text = L["All units"], value = "all" },
    }, function(v)
        scope = v
        if g.Refresh then g.Refresh() end      -- 範圍會影響「套用樣式」亮不亮（見 ApplyTarget）
    end)
    dd:SetMaxWidth(inner)
    dd:SetSelectedValue(scope)

    local apply = W.CreateButton(g, L["Apply style"], "primary", 60, BTN_H)
    local aw = W.FitButton(apply, 60, BTN_H)
    local close = W.CreateButton(g, CLOSE, "normal", 60, BTN_H)
    local cw = W.FitButton(close, 60, BTN_H)
    -- 一列放得下就「下拉在左、兩顆按鈕靠右」；放不下（歐語下拉撐寬之後）按鈕換到下一列
    g.oneLine = (dd.width or 140) + 12 + aw + 6 + cw <= inner
    g.dd, g.apply, g.close = dd, apply, close

    local note = g:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetWidth(inner)
    note:SetJustifyH("LEFT")
    note:SetText(L["Click a style to try it on the preview frames; nothing is saved until you press Apply. A style sets sizes, element positions, texts and icons. It keeps your frame position, scale, visibility rules, colours and aura filters."])
    g.note = note

    -- 由下往上：灰字貼底、動作列（一列 30／兩列 58）在灰字上面隔 4、卡片區在動作列上面隔 8、頂到標題列底下。
    -- 灰字沒給高度＝照字自己長，動作列與卡片區都錨在它的上緣，不用量字高
    note:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", GAL_PAD, GAL_PAD)
    local actH = g.oneLine and ACT_ONE or ACT_TWO
    close:SetPoint("RIGHT", note, "TOPRIGHT", 0, 4 + 15)
    apply:SetPoint("RIGHT", close, "LEFT", -6, 0)
    dd:SetPoint("LEFT", note, "TOPLEFT", 0, 4 + actH - 15)

    -- 卡片區：捲動。右邊 SCROLL_W 是捲動條，卡片只排在左邊 CARDS_W 裡。
    -- 各單位的整組卡建在 scroll.child 底下（ToggleGallery），同一時間只亮一組
    local area = CreateFrame("Frame", nil, g)
    area:SetPoint("TOPLEFT", g, "TOPLEFT", GAL_PAD, -GAL_TOP)
    area:SetPoint("BOTTOMRIGHT", note, "TOPRIGHT", 0, 4 + actH + 8)
    g.scroll = W.CreateScrollFrame(area)

    apply:SetScript("OnClick", function()
        local unitKey = g.unit
        local id = ApplyTarget(unitKey)
        if not id then return end
        if InCombatLockdown() then
            Say(L["Can't change settings during combat"])
            return
        end
        local keys = (scope == "all") and Styles.UNITS or { unitKey }
        -- 這款樣式套用時有要挑的（對戰搬不搬位置、幾種變體…）：先跳選項彈窗，挑完才套；Esc／取消＝什麼都不做
        if #Styles.OptionsFor(id, keys) > 0 then
            optPopup = optPopup or BuildOptionsPopup(g)
            optPopup.Open(id, keys)
            return
        end
        ApplyKeep(keys, id, { choices = InitialChoices(unitKey, id) })
    end)
    close:SetScript("OnClick", function() g:Hide() end)

    function g.Refresh()
        local set = g.unit and g.sets[g.unit]
        if set then set.refresh() end
        dd:SetSelectedValue(scope)
        apply:SetEnabled(ApplyTarget(g.unit) ~= nil)
    end
    live[g] = g.Refresh

    -- 關掉＝脫掉試穿（套用之後 Styles 已經先脫了，這裡是空轉）
    g:SetScript("OnHide", function(self)
        if optPopup then optPopup:Hide() end
        if self.unit then ns.Preview.ClearOverride(self.unit) end
    end)

    -- 蓋住預覽孿生時 3D 頭像會穿透過來，跟設定視窗一樣登記成遮擋來源
    if ns.WatchOccluder then ns.WatchOccluder(g) end
    return g
end

-- 貼在設定視窗旁邊：哪一邊空位多放哪一邊；兩邊都放不下時夾在螢幕內（會疊到設定視窗上，
-- 樣式庫的 strata 比較高所以看得到）。
-- 上下兩個角都錨在設定面板上 ⇒ 跟設定視窗等高（面板的縮放跟樣式庫不同也照樣對齊）
local function PlaceGallery(g)
    local panel = ns.Options.panel
    g:ClearAllPoints()
    if not panel then
        g:SetPoint("CENTER")
        P.Height(g, ns.Options.PANEL_H)
        return
    end
    local l, r = panel:GetLeft(), panel:GetRight()
    local sw = UIParent:GetWidth()
    if l and r and sw and (sw - r) < l then
        g:SetPoint("TOPRIGHT", panel, "TOPLEFT", -GAL_GAP, 0)
        g:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", -GAL_GAP, 0)
    else
        g:SetPoint("TOPLEFT", panel, "TOPRIGHT", GAL_GAP, 0)
        g:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", GAL_GAP, 0)
    end
end

-- 開給這個單位（已經開給它＝關掉）
local function ToggleGallery(unitKey)
    gallery = gallery or BuildGallery()
    local g = gallery
    if g:IsShown() and g.unit == unitKey then
        g:Hide()
        return
    end
    g:Hide()                 -- 換單位：先照舊單位收尾（脫掉它的試穿）
    for _, set in pairs(g.sets) do set.frame:Hide() end
    local set = g.sets[unitKey]
    if not set then
        local child = g.scroll.child
        local holder = CreateFrame("Frame", nil, child)
        holder:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
        local h, refresh = BuildCards(holder, unitKey)
        holder:SetSize(CARDS_W, h)
        set = { frame = holder, height = h, refresh = refresh }
        g.sets[unitKey] = set
    end
    set.frame:Show()
    g.unit = unitKey

    -- 先定位再設內容高：SetContentHeight 會讀捲動框的寬，沒錨好之前量到的是 0。
    -- 每次打開（含換單位）都從最上面一列看起
    PlaceGallery(g)
    g.scroll:SetContentHeight(set.height)
    g.scroll:SetVerticalScroll(0)
    g:Show()
    g.Refresh()
end

------------------------------------------------------------
-- 表單那一列：目前樣式＋更換／復原
------------------------------------------------------------
local function CurrentRow(unitKey)
    return function(parent, x, y, width)
        local ROW_H, BTN_ROW_H = 30, 28
        -- 小示意圖：每個樣式（＋套用時選的變體）一張，用到才建（frame 刪不掉，換樣式時藏舊的、亮新的）
        local minis = {}
        local function Mini(id, opts, sig)
            local k = id .. "|" .. (sig or "")
            if minis[k] == nil then
                local sk = Skeleton(Styles.Build(Styles.CardUnit(unitKey, id), id, opts), id)
                local sw, sh = sk.r - sk.l, sk.t - sk.b
                if sw <= 0 or sh <= 0 then
                    minis[k] = false
                else
                    local f = CreateFrame("Frame", nil, parent)
                    f:SetSize(MINI_W, MINI_H)
                    f:SetPoint("LEFT", parent, "TOPLEFT", x, y - ROW_H / 2)
                    DrawSkeleton(f, sk, math.min(MINI_W / sw, MINI_H / sh), MINI_W, MINI_H)
                    minis[k] = f
                end
            end
            return minis[k] or nil
        end

        local undoBtn = W.CreateButton(parent, L["Undo last"], "normal", 60, BTN_H)
        W.FitButton(undoBtn, 60, BTN_H)
        local change = W.CreateButton(parent, L["Change style"], "normal", 60, BTN_H)
        W.FitButton(change, 60, BTN_H)
        -- 兩顆按鈕在名字的**下一列**、靠左（使用者指定；同一列靠右的話名字欄被擠得很短）
        change:SetPoint("LEFT", parent, "TOPLEFT", x, y - ROW_H - BTN_ROW_H / 2)
        undoBtn:SetPoint("LEFT", change, "RIGHT", 6, 0)

        local name = parent:CreateFontString(nil, "OVERLAY")
        name:SetFontObject(W.fontNormal)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        -- 套用時選的變體／施法條（灰字）：名字底下自己一行。接在名字後面的話，德文、法文長一點就被截掉
        -- （例：「Overwatch (sechseckiges Porträt)  Hintergrundtafel · Getrennt」≈ 360 寬，這一欄只有 280 左右）
        local sub = parent:CreateFontString(nil, "OVERLAY")
        sub:SetFontObject(W.fontSmall)
        sub:SetJustifyH("LEFT")
        sub:SetWordWrap(false)
        sub:SetTextColor(0.6, 0.6, 0.6)

        change:SetScript("OnClick", function()
            if InCombatLockdown() then
                Say(L["Can't change settings during combat"])
                return
            end
            ToggleGallery(unitKey)
        end)
        -- 這一列被藏起來（換單位／換 chip／換分頁／關設定視窗／表單重建）＝樣式庫跟著收
        change:HookScript("OnHide", function() CloseGallery(unitKey) end)
        undoBtn:SetScript("OnClick", function()
            if InCombatLockdown() then
                Say(L["Can't change settings during combat"])
                return
            end
            Styles.Undo()
        end)

        local function Refresh()
            local udb = ns.GetUnitDB(unitKey)
            local cur = udb and udb.style
            local label = StyleLabel(cur)
            if not label then cur = nil end
            -- 套用時選的變體（Styles.OptionList；施法條只列跟原本不一樣的）：灰字在名字底下一行，小示意圖也照它畫
            local summary = cur and ChoiceSummary(cur, udb.styleOpts, unitKey)
            local shown = cur and Mini(cur, udb.styleOpts, summary)
            for _, f in pairs(minis) do
                if f then f:SetShown(f == shown) end
            end
            -- 有灰字：兩行以列的中線上下各讓 7（名字 13 號、灰字 11 號，30 高的列放得下）；沒有：名字垂直置中
            local left = x + (shown and (MINI_W + 8) or 0)
            local w = math.max(20, x + width - left)
            name:ClearAllPoints()
            name:SetPoint("LEFT", parent, "TOPLEFT", left, y - ROW_H / 2 + (summary and 7 or 0))
            name:SetWidth(w)
            name:SetText(label or L["Custom"])
            sub:ClearAllPoints()
            sub:SetPoint("LEFT", parent, "TOPLEFT", left, y - ROW_H / 2 - 7)
            sub:SetWidth(w)
            sub:SetText(summary or "")
            sub:SetShown(summary ~= nil)
            undoBtn:SetEnabled(Styles.CanUndo())
        end
        Refresh()
        live[change] = Refresh
        return ROW_H + BTN_ROW_H, Refresh
    end
end

------------------------------------------------------------
-- 給 Tab_Unit 的 FrameSpecs：這一節的 spec 清單
------------------------------------------------------------
function Picker.Specs(unitKey)
    local list = {
        { type = "header", label = L["Style"] },
        { type = "custom", label = "", build = CurrentRow(unitKey) },
    }
    -- 停用中的單位沒有預覽孿生（Options/Preview.lua 的 OpenTwinsFor）：試穿沒有畫面，要講一聲。
    -- 啟用開關一動，Tab_Unit 的 SettingsApplied 會重建這份表單（enabledAtBuild）
    local udb = ns.GetUnitDB(unitKey)
    if not (udb and udb.enabled) then
        tinsert(list, { type = "text", label = L["This unit frame is turned off, so the preview has nothing to show. You can still pick a style and apply it."] })
    end
    return list
end
