-- 1.4／1.5 對照的行為批：測試（不進 TOC）
--   lua AddOns/MiliUI_Flyouts/Tests/Review6_test.lua
-- 每一段對應 DECISIONS 的 I-<n>。I-1（設定頁的分節順序、永恆版插入位置）與 I-2 的設定頁控件在 OptionsSmoke_test（那支才有設定介面的底座）。
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local G = dofile(here .. "/game.lua")
local T = Env.Suite("Review6_test")
local check, eq, near = T.check, T.eq, T.near

local HOST = "MultiBarBottomLeftButton1"

-- 一個彈出列：main 100、內容 100,200,300（選單裡畫 3 顆）
local cur        -- 最近建的世界（Ids 讀它的彈出列）
local function World(setup)
    local g = G.New()
    cur = g
    g.bar[61] = { "spell", 100 }
    if setup then setup(g) end
    local ns = g.Boot()
    g.RunTimers()
    local p = ns.profile
    g.F[1] = { main = { kind = "spell", id = 100 },
        entries = { { kind = "spell", id = 100 }, { kind = "spell", id = 200 }, { kind = "spell", id = 300 } } }
    ns.Layout.All("t"); g.RunTimers()
    return g, ns, g.W, g.root, p
end

local function Ids(p)
    local out = {}
    for _, e in ipairs(cur.F[1].entries) do out[#out + 1] = tostring(e.id) end
    return table.concat(out, ",")
end

------------------------------------------------------------
-- I-2：自動收起＝開關＋秒數；不寫遷移，舊存檔的 0 照「關」解讀
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    local DB = ns.DB
    eq("I-2：預設開著", p.autoCloseOn, true)
    eq("I-2：預設 5 秒", p.autoClose, 5)
    eq("I-2：實際 5 秒", DB.AutoCloseSecs(p), 5)
    eq("I-2：發佈 25 拍", root.attrs.acticks, 25)
    eq("I-2：開關關掉＝0", DB.AutoCloseSecs({ autoCloseOn = false, autoClose = 7 }), 0)
    eq("I-2：舊存檔的 0（當時的「關」）＝0", DB.AutoCloseSecs({ autoClose = 0 }), 0)
    eq("I-2：舊存檔的 0 加上預設補的開關也是 0", DB.AutoCloseSecs({ autoCloseOn = true, autoClose = 0 }), 0)
    eq("I-2：沒有設定檔＝0", DB.AutoCloseSecs(nil), 0)
    eq("I-2：缺開關欄（nil）照開著算", DB.AutoCloseSecs({ autoClose = 3 }), 3)
    -- 清洗：0 不被夾成 1（夾了就變成「開、1 秒」）；開關缺欄補 true、型別壞掉也補 true；秒數留著
    local q = { autoClose = 0 }
    DB.NormalizeProfile(q)
    eq("I-2：清洗不把舊的 0 夾掉", q.autoClose, 0)
    eq("I-2：清洗補開關", q.autoCloseOn, true)
    eq("I-2：清洗後舊的 0 仍是關", DB.AutoCloseSecs(q), 0)
    local r = { autoClose = 8, autoCloseOn = "yes" }
    DB.NormalizeProfile(r)
    eq("I-2：開關型別壞掉補預設", r.autoCloseOn, true)
    local s = { autoClose = 8, autoCloseOn = false }
    DB.NormalizeProfile(s)
    check("I-2：關掉時秒數留著", s.autoCloseOn == false and s.autoClose == 8)
    -- 發佈：只看實際生效的秒數
    p.autoCloseOn = false
    ns.Layout.PublishGlobals(p)
    eq("I-2：關掉＝不發佈拍數", root.attrs.acticks, nil)
    eq("I-2：關掉時秒數沒被動", p.autoClose, 5)
    p.autoCloseOn = true; p.autoClose = 0
    ns.Layout.PublishGlobals(p)
    eq("I-2：秒數 0＝不發佈", root.attrs.acticks, nil)
    p.autoClose = 2
    ns.Layout.PublishGlobals(p)
    eq("I-2：2 秒＝10 拍", root.attrs.acticks, 10)
    -- 關掉時選單開著不登記心跳（片段看的是 acticks）
    p.autoCloseOn = false
    ns.Layout.PublishGlobals(p)
    W:Click(g.buttons[HOST], "LeftButton", false)
    eq("I-2：開了", root.attrs.open, 1)
    eq("I-2：關掉時不登記心跳", W.watchRegs, 0)
    -- 設定檔的新欄位：新建的設定檔有它（建檔走 ProfileDefaults）
    eq("I-2：全新設定檔的開關", DB.ProfileDefaults().autoCloseOn, true)
    eq("I-2：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

------------------------------------------------------------
-- I-3：放到圖示上立刻取代；畫面上亮的是什麼，放開就是什麼
------------------------------------------------------------
local function Preview(setup)
    local g, ns, W, root, p = World(setup)
    W:Click(g.buttons[HOST], "LeftButton", false)
    local set = ns.Frames.Get(1)
    g.cursor = { "spell", 1, "spell", 7000, 7000 }
    g.Fire("CURSOR_CHANGED"); g.RunTimers()
    set.menu.mouseOver = true
    g.RunTickers()
    set.menu.mouseOver = false
    return g, ns, p, ns.Gap.sess
end

-- 游標放在畫面第 k 格、沿排列方向偏 off 單位（選單座標）
local function At(Gap, s, k, off)
    local x, y = Gap.Cell(s.g, k)
    off = off or 0
    Gap.Mouse = function() return x + s.g.rx * off, y + s.g.ry * off end
end

do  -- 直接移到某顆正中：一幀就亮、放開＝取代
    local g, ns, p, s = Preview()
    local Gap, Drop = ns.Gap, ns.Drop
    local orig = Gap.Mouse
    check("I-3：開始讓位", s ~= nil)
    At(Gap, s, 2)
    g.now = 1; Gap.Step(0.016)
    eq("I-3：取代立刻亮（不等 0.15 秒）", s.hi, 2)
    eq("I-3：沒有空位", s.gap, nil)
    Drop.CommitMenu(1); g.RunTimers()
    Gap.Mouse = orig
    eq("I-3：放開＝取代第 2 顆", Ids(p), "100,7000,300")
    check("I-3：被取代的回到游標", g.cursor and g.cursor[4] == 200)
    eq("I-3：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

do  -- H-9 留下的落差：空位開著時移到右邊那顆正中 → 立刻亮、空位留著不移位、放開＝取代（跟畫面一致）
    local g, ns, p, s = Preview()
    local Gap, Drop = ns.Gap, ns.Drop
    local orig = Gap.Mouse
    At(Gap, s, 2, -14)                               -- 第 2 顆靠前那一端：第一次進來的落點立刻生效
    g.now = 1; Gap.Step(0.016)
    eq("I-3：第一次的落點立刻生效（空位一幀就開）", s.gap, 2)
    check("I-3：空位上畫預覽圖", s.icon ~= nil)
    At(Gap, s, 4)                                    -- 畫面第 4 格＝第 3 顆（空位佔了一格）
    g.now = 1.016; Gap.Step(0.016)
    eq("I-3：亮的是游標底下那顆（第 3 顆）", s.hi, 3)
    eq("I-3：空位留著（圖示不移位，游標底下還是它）", s.gap, 2)
    eq("I-3：取代時空位不畫預覽圖", s.icon, nil)
    -- 再走幾幀：不會因為版面變了換成別顆（以前收空位會讓右邊的圖示滑回來、亮的那顆跟游標對不上）
    for k = 1, 10 do g.now = 1.016 + k * 0.016; Gap.Step(0.016) end
    check("I-3：停著不動，亮的那顆不變", s.hi == 3 and s.gap == 2)
    Drop.CommitMenu(1); g.RunTimers()
    Gap.Mouse = orig
    eq("I-3：放開＝取代亮著的第 3 顆", Ids(p), "100,200,7000")
    eq("I-3：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

do  -- 讓位那一側的短停留：停留還沒到就放開＝照畫面上的舊狀態（取代），停滿了＝插入
    local g, ns, p, s = Preview()
    local Gap, Drop = ns.Gap, ns.Drop
    local orig = Gap.Mouse
    At(Gap, s, 2)
    g.now = 1; Gap.Step(0.016)
    eq("I-3：先亮第 2 顆", s.hi, 2)
    At(Gap, s, 2, -14)                               -- 滑到第 2 顆靠前的 10% 內：候選是「插在第 2 格」
    g.now = 1.02; Gap.Step(0.016)
    check("I-3：停留未滿：畫面還是取代第 2 顆", s.hi == 2 and s.gap == nil)
    Drop.CommitMenu(1); g.RunTimers()
    Gap.Mouse = orig
    eq("I-3：停留未滿就放開＝畫面上亮的（取代）", Ids(p), "100,7000,300")
    g.cursor = nil
end
do
    local g, ns, p, s = Preview()
    local Gap, Drop = ns.Gap, ns.Drop
    local orig = Gap.Mouse
    At(Gap, s, 2)
    g.now = 1; Gap.Step(0.016)
    At(Gap, s, 2, -14)
    g.now = 1.02; Gap.Step(0.016)
    g.now = 1.12; Gap.Step(0.016)
    check("I-3：停滿了：空位在第 2 格、不亮取代", s.gap == 2 and s.hi == nil)
    Drop.CommitMenu(1); g.RunTimers()
    Gap.Mouse = orig
    eq("I-3：放開＝插在空位", Ids(p), "100,7000,200,300")
end

do  -- 亂數：任意路徑、任意時間點放開，結果一律等於放開前畫面上顯示的
    math.randomseed(1215)
    local bad, tried = 0, 0
    for trial = 1, 60 do
        local g, ns, p, s = Preview()
        local Gap, Drop = ns.Gap, ns.Drop
        local orig = Gap.Mouse
        g.now = 1
        for _ = 1, math.random(1, 6) do
            At(Gap, s, math.random(1, 4), math.random(-170, 170) / 10)
            for _ = 1, math.random(1, 8) do
                g.now = g.now + math.random(5, 40) / 1000
                if Gap.sess == s then Gap.Step(0.016) end
            end
        end
        if Gap.sess == s then
            tried = tried + 1
            -- 畫面：亮著某顆＝取代它；空位上有預覽圖＝插在空位；其餘（尾端亮、什麼都沒有）＝加在最後
            local want
            local list = { "100", "200", "300" }
            if s.hi then
                list[s.hi] = "7000"
            elseif s.gap and s.icon then
                table.insert(list, s.gap, "7000")
            else
                list[#list + 1] = "7000"
            end
            want = table.concat(list, ",")
            Drop.CommitMenu(1); g.RunTimers()
            local got = Ids(p)
            if got ~= want then
                bad = bad + 1
                if bad <= 3 then print("  trial " .. trial .. ": got " .. got .. ", want " .. want) end
            end
        end
        Gap.Mouse = orig
        g.cursor = nil
    end
    check("I-3：亂數路徑有跑到放開", tried > 40, tried)
    eq("I-3：亂數路徑：放開的結果＝畫面顯示的", bad, 0)
end

------------------------------------------------------------
-- I-4：只有兩顆之間才讓位（兩端各 10%＋縫）；戰鬥中片段同一個比例；空位開了不抖
------------------------------------------------------------
do
    local g, ns = World()
    local S, Shape = ns.Snippets, ns.Shape
    eq("I-4：常數 10%", Shape.EDGE, 0.1)
    check("I-4：片段用同一個常數（前端）", S.ENTRY_DROP_PRE:find("t < " .. tostring(Shape.EDGE) .. " then", 1, true) ~= nil)
    check("I-4：片段用同一個常數（後端）", S.ENTRY_DROP_PRE:find("t > " .. tostring(1 - Shape.EDGE) .. " then", 1, true) ~= nil)
    check("I-4：片段裡沒有舊的四分之一", not S.ENTRY_DROP_PRE:find("0.25", 1, true) and not S.ENTRY_DROP_PRE:find("0.75", 1, true))
end

-- 戰鬥中放到第 2 格上的 t（沿排列方向 0..1）→ 片段的結果
local function CombatDrop(t)
    local g, ns, W, root, p = World()
    g.SetCombat(true); g.Fire("PLAYER_REGEN_DISABLED")
    W:Click(g.buttons[HOST], "LeftButton", false)
    local set = ns.Frames.Get(1)
    local run = root.attrs.run1
    local pos
    if run == "RIGHT" then pos = { t, 0.5 } elseif run == "LEFT" then pos = { 1 - t, 0.5 }
    elseif run == "TOP" then pos = { 0.5, t } else pos = { 0.5, 1 - t } end
    W.mouse[set.entries[2]] = pos
    g.cursor = { "item", 5512 }
    W:Drag(set.entries[2], "OnReceiveDrag")
    local out = {}
    for i = 1, root.attrs.count1 or 0 do out[#out + 1] = tostring(set.entries[i].attrs.ident) end
    return table.concat(out, ","), ns
end
do
    local got = CombatDrop(0.2)
    eq("I-4：戰鬥中 20% 處＝取代（以前是插入）", got, "spell:100,item:5512,spell:300")
    got = CombatDrop(0.8)
    eq("I-4：戰鬥中 80% 處＝取代", got, "spell:100,item:5512,spell:300")
    got = CombatDrop(0.05)
    eq("I-4：戰鬥中前端 10% 內＝插在前面", got, "spell:100,item:5512,spell:200,spell:300")
    local ns
    got, ns = CombatDrop(0.95)
    eq("I-4：戰鬥中後端 10% 內＝插在後面", got, "spell:100,spell:200,item:5512,spell:300")
    eq("I-4：戰鬥中沒有錯誤", #ns.errors, 0, ns.errors[1])
end

do  -- 片段與 Shape.HitTest 在同一顆圖示上逐點一致（戰鬥中與脫戰的落點規則是同一份）
    local _, nsx = World()
    local Shape = nsx.Shape
    local lay = { rect = { l = -100, b = -100, r = 100, t = 100 }, run = { x = 1, y = 0 }, cells = { { x = 0, y = 0 } },
        icon = 30, step = 34, n = 3, tail = false }
    local diff = 0
    for k = 0, 100 do
        local t = k / 100
        local w = Shape.HitTest(lay, -15 + 30 * t, 0)
        local snip = (t < Shape.EDGE) and "between" or (t > 1 - Shape.EDGE) and "between" or "center"
        if w ~= snip then diff = diff + 1 end
    end
    eq("I-4：同一顆圖示上 0..100% 兩邊的判斷一致", diff, 0)
end

do  -- 空位打開後「留在原地」：游標不動就一直是同一個空位（不會開了又關）
    local g, ns, p, s = Preview()
    local Gap = ns.Gap
    local orig = Gap.Mouse
    At(Gap, s, 2, -13.5)                             -- 第 2 顆靠前 5%
    g.now = 1; Gap.Step(0.016)
    eq("I-4：前端：空位在第 2 格", s.gap, 2)
    local flips = 0
    for k = 1, 30 do
        g.now = 1 + k * 0.016; Gap.Step(0.016)
        if s.gap ~= 2 or s.hi then flips = flips + 1 end
    end
    eq("I-4：前端：游標不動，空位不動", flips, 0)
    Gap.Mouse = orig
end
do
    local g, ns, p, s = Preview()
    local Gap = ns.Gap
    local orig = Gap.Mouse
    At(Gap, s, 2, 13.5)                              -- 第 2 顆靠後 5%
    g.now = 1; Gap.Step(0.016)
    eq("I-4：後端：空位在第 3 格", s.gap, 3)
    local flips = 0
    for k = 1, 30 do
        g.now = 1 + k * 0.016; Gap.Step(0.016)
        if s.gap ~= 3 or s.hi then flips = flips + 1 end
    end
    eq("I-4：後端：游標不動，空位不動", flips, 0)
    -- 縫裡
    At(Gap, s, 2, 17)
    for k = 1, 10 do g.now = 2 + k * 0.016; Gap.Step(0.016) end
    eq("I-4：縫裡也留在原地", s.gap, 3)
    Gap.Mouse = orig
end

------------------------------------------------------------
-- I-5：鍵位字與數量字＝快捷列的字型物件、字級 × 30／45；快捷列字型被換掉時跟上
------------------------------------------------------------
do
    local g, ns, W, root, p = World()
    local D = ns.Display
    near("I-5：比例＝ICON／BASE", D.TEXT_SCALE, 30 / 45)
    -- 選單 100%（存檔 1.5）＝縮放 1.5：字的實際大小＝快捷列
    local MATCH = ns.Shape.M.BASE / ns.Shape.M.ICON
    near("I-5：100% 時字的實際大小＝快捷列（比例 × 縮放＝1）", D.TEXT_SCALE * MATCH, 1)
    local hk, ct = g.fonts.MiliUIFlyouts_hotkeyFont, g.fonts.MiliUIFlyouts_countFont
    check("I-5：建了自己的兩個字型物件", hk ~= nil and ct ~= nil)
    eq("I-5：鍵位字抄快捷列的鍵位字型", hk.from, "NumberFontNormalSmallGray")
    eq("I-5：數量字抄快捷列的數量字型", ct.from, "NumberFontNormal")
    near("I-5：鍵位字 12 × 2/3", hk.size, 8)
    near("I-5：數量字 14 × 2/3", ct.size, 14 * 2 / 3)
    eq("I-5：旗標照抄", hk.flags, "OUTLINE")
    -- 沒變：打開選單（Refresh）不重抄
    local copies = hk.copies
    W:Click(g.buttons[HOST], "LeftButton", false)
    eq("I-5：來源沒變不重抄", hk.copies, copies)
    -- 別的插件全域換了快捷列的字型：下一次打開／佈置就跟上
    g.env.NumberFontNormal:SetFont("Fonts\\other.ttf", 18, "THICKOUTLINE")
    ns.Layout.All("t"); g.RunTimers()
    eq("I-5：換字型後跟上（路徑）", ct.path, "Fonts\\other.ttf")
    near("I-5：換字型後跟上（字級 × 2/3）", ct.size, 12)
    eq("I-5：換字型後跟上（旗標）", ct.flags, "THICKOUTLINE")
    g.env.NumberFontNormalSmallGray:SetFont("Fonts\\other.ttf", 15, "OUTLINE")
    D.Refresh(1)
    near("I-5：打開時也跟上", hk.size, 10)
    -- 來源字型物件不見了：後備（套組字型、描邊、暴雪的字級），不會沒有字型
    g.env.NumberFontNormal = nil
    D.SyncFonts()
    check("I-5：後備有字型路徑", type(ct.path) == "string" and ct.path ~= "")
    near("I-5：後備字級 14 × 2/3", ct.size, 14 * 2 / 3)
    eq("I-5：沒有錯誤", #ns.errors, 0, ns.errors[1])
end

T.done()
