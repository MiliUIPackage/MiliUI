------------------------------------------------------------
-- 受限片段（一）：狀態、共用子程序
--
-- 戰鬥中的開合、綁鍵、換掛、換頁全部由這裡的字串在暴雪的受限環境裡跑
-- （.claude/notes/wow-secure-flyout-pattern.md）。插件 Lua 脫戰時也**呼叫同一批子程序**
-- （Root.Run → root:Execute），所以幾何、挑選鍵、綁定在執行期只有一份實作；
-- Core/Shape.lua、Core/Keys.lua 的純函式留給設定頁與離線測試對照（Snippets_test 逐格比對兩邊）。
--
-- ⚠⚠ 片段規矩（暴雪照原字串比對，連註解、字串字面都算）：
--   * 不能出現「func」+「tion」這個字、也不能有大括號 —— 建表用 newtable(…)
--   * Lua 5.1 語法：沒有 goto、//、位元運算、<const>
--   * 只用白名單 API（Tests/restricted.lua 照暴雪原始碼抄的那份）；字串函式用全域版（strmatch、gmatch），
--     不用冒號方法
--   * 環境全域一律不用：跨呼叫、跨片段的狀態全部存 root 的屬性（下面的 ST 清單），
--     所以 STATE（允許的環境全域）是空的 —— harness 會把任何漏寫 local 的名字當錯誤
--
-- 子程序放在 root 的屬性 "sub-<名>"，片段裡 owner:RunAttribute("sub-<名>", …) 呼叫；
-- RunAttribute 裡 self ＝ owner ＝ root，參數從 ... 拿，回傳值會被 scrub（只剩純量與 handle）。
--
-- 屬性命名（root 上；完整表在 DESIGN.md §5.2）
--   全域    open size twice mousecast mousemod barslocked carrying binding plugindrag nfly
--           defkeys（";1;2;…"）ckeys（";ESCAPE;"）spot<i> mlevel page petbattle nobars
--           trace（追蹤模式：開著時各殼與子程序 CallMethod("OnTrace", …) 回報；關著時只多讀這一個屬性就早退）
--           rs-call rs-a1..rs-a4（Root.Sub 的固定呼叫口：同一條 Execute 字串，參數走屬性）
--           acticks（自動收起：心跳幾拍沒人碰就關；nil＝關掉這個功能）acpause（插件脫戰設的「先別關」：拖曳、改方向、
--           設定視窗／圖示視窗開著；進戰鬥當下清掉）
--   flyout  host<f> count<f> cap<f>（戰鬥中最多能有幾顆看得到：12 減掉藏著的） shape<f> lead<f> auto<f>
--           leads<f>（main 是法術時的另外幾個身分：";spell:<基礎>;spell:<目前的覆蓋>;"，match 也認）
--           anyspell<f>（主列的法術 main：脫戰確認過那一格放的就是它；換頁時兩邊都是法術就認，見 match）
--           slot<f> gone<f> holds<f> lastid<f> side<f> run<f> ek<f>_<i>（第 i 顆的鍵）
--           pk<f>_<j>／pe<f>_<j>／pkn<f>（挑選鍵計畫）pkb<f>（計畫裡前幾條是本來的鍵，之後是補的修飾鍵版本）
--   按鈕    host-<名> slot-<名> paged-<名> bkeys-<名> bw-<名> bh-<名> way-<名>
--           gw-<名> gh-<名>（宿主自己單位的寬高）bs-<名> bl-<名>（strata／level）   frameref b-<名>
--           gt-<名>（";TOP;LEFT;"：那幾邊緊貼著別的快捷列按鈕，grip 縮進宿主裡、不伸出去吃隔壁的點擊）
--           ⚠ 片段不讀宿主 handle 的任何「讀取」方法（寬高、strata、level）：12.2 的存取限制一旦反映在
--             handle 上，讀取會把這次執行碰過的框全部設成 forbidden。脫戰由插件發佈成屬性，宿主 handle
--             只拿來當 SetPoint／SetParent 的相對框（那兩個不經存取檢查）
--   格號    page-<絕對格號>（主快捷列的 flyout 認格號）
--   框參照  menu<f> grip<f> tail<f> e<f>_<i> beat（自動收起的心跳框，也是「滑鼠在按鈕上」的偵測範圍）
-- entry 自己身上：fly idx ident alias ekey help harm ＋ 施放屬性（type spell item toy macro …）
--
-- 跨呼叫狀態（ST）：
--   st-held   正被「按住宿主鍵」的 flyout     st-hkey   按住的是哪個鍵（綁定的按鍵名就是鍵名本身）
--   st-picked 按住期間挑過沒                   st-armed  滑鼠按下時記的 entry 名（放開對得上才施放）
--   st-carry  宿主的動作被拿起、還沒放回的 flyout（戰鬥中）
--   st-setdown 剛在哪顆框上放下東西（放開滑鼠那一下的點擊要吃掉，地雷 54）
--   st-ate    拿在手上的期間，這顆有 flyout 的宿主的「按下」被吃掉了（點一下放下可能因此沒放上去）
--   st-sus    拿在手上的記號「可疑」：上一次沒變動的放開已經饒過一次，下一次沒變動的放開才清掉
--   st-acn    自動收起：連續幾拍沒人碰了（有人碰、暫停就歸零）
--   st-cid    戰鬥中拖走宿主當下那一格的身分（會變身的法術拿走的是覆蓋，放到別顆要認得它；決策 H-2）
--   st-outf／st-outi／st-outid／st-outkey  戰鬥中剛拖出去的那顆與它自己的鍵（放回同一個選單：正中＝互換、
--             之間＝放回；鍵跟著圖示走）
------------------------------------------------------------
local _, ns = ...

local S = {}
ns.Snippets = S

-- 片段允許讀寫的環境全域：刻意是空的（見檔頭）
S.STATE = {}

-- 跨呼叫狀態屬性：reset 清掉的就是這張
S.ST = { "st-held", "st-hkey", "st-picked", "st-armed", "st-carry", "st-setdown", "st-outf", "st-outi", "st-outid", "st-outkey",
    "st-ate", "st-sus", "st-acn", "st-cid" }

-- 框名（片段裡用字串常數拼，插件 Lua 也從這裡拿，兩邊不會對不上）
S.MENU, S.GRIP, S.TAIL, S.ENTRY, S.ROOT, S.PAGER =
    "MiliUIFlyoutsMenu", "MiliUIFlyoutsGrip", "MiliUIFlyoutsTail", "MiliUIFlyoutsEntry", "MiliUIFlyoutsRoot", "MiliUIFlyoutsPager"

-- 幾何常數（選單座標的單位；跟 Core/Shape.lua 的 Shape.M 同一組，測試會比對）
S.GEOM = { ICON = 30, GAP = 4, LEAD = 5, PAD = 3, OVERLAP = 2, BASE = 45 }
-- 片段與插件共用的另幾個數（片段字串拼接、Drop／HostOverlay 讀同一張，不各寫各的）：
--   grip 長邊＝宿主寬 × GRIP_LONG、短邊＝× GRIP_SHORT（中心在宿主邊上，一半伸出去）；
--   那一邊緊貼別的按鈕時短邊改成 × GRIP_TUCK、整條縮進宿主裡（只畫的箭頭還在邊上）；
--   選單層級預設 MLEVEL（佈置前的保底；實際值是 Layout.MenuLevel）、grip 至少 GRIP_MIN_LEVEL（墊過快捷鍵文字層 500）
S.GRIPG = { LONG = 0.6, SHORT = 0.3, TUCK = 0.15, MIN_LEVEL = 510, MLEVEL = 520 }
-- 自動收起的心跳：暴雪單位監看管理器每 0.2 秒檢查一次（SecureStateDriver.lua 的 STATE_DRIVER_UPDATE_THROTTLE），
-- 一秒五拍。插件把「幾秒」換成「幾拍」發佈成 acticks
S.BEAT = "MiliUIFlyoutsBeat"
S.BEATS_PER_SEC = 5

-- 子程序（名字 → 字串）；Snippets_Edit.lua 再補編輯類與各 handler 的殼
S.SUBS = {}
local SUB = S.SUBS

------------------------------------------------------------
-- reset：清跨呼叫狀態（插件在佈置、脫戰結算時叫）
------------------------------------------------------------
SUB.reset = [[
    for a in gmatch("]] .. table.concat(S.ST, ";") .. [[", "[^;]+") do
        owner:SetAttribute(a, nil)
    end
]]

------------------------------------------------------------
-- ident(slot) → 動作格的身分字串（受限版 GetActionInfo）
--   ⚠ 這套規則跟插件側的 Layout.LeadOf 是**同一套**（測試逐案比對）；插件發佈的 lead<f> 照它算，兩邊才對得上：
--   * 受限環境只對 spell／companion／item／macro／flyout／outfit 給編號，其他（坐騎、寵物、套裝…）只給種類（地雷 12）
--   * 一鍵輔助（spell＋子類型 assistedcombat）的編號是「目前建議的法術」，一直在變 ⇒ 只認 "assistedcombat"
--   * 巨集：沒有子類型時編號是巨集編號（穩定）⇒ "macro:<編號>"；帶子類型（spell／item）時編號會隨條件變 ⇒ 只認 "macro"
--   空格回 nil。
------------------------------------------------------------
SUB.ident = [[
    local slot = ...
    if not slot then return end
    local k, id, sub = GetActionInfo(slot)
    if not k then return end
    if sub == "assistedcombat" then return "assistedcombat" end
    if k == "macro" then
        if id ~= nil and (sub == nil or sub == "") then return "macro:" .. tostring(id) end
        return "macro"
    end
    if id == nil then return k end
    return k .. ":" .. tostring(id)
]]

-- match(f, id, loose) → 這個身分是不是 f 的 main
--   巨集：兩邊都是巨集就當成同一支，不比編號。受限版對沒有子類型的巨集給的「編號」是不是巨集編號，
--   原始碼看不出來（未實機）；萬一不是，比編號會把巨集／自動彈出列當成被換掉、一掛上就卸下。
--   分不出來時寧可不卸：代價只是戰鬥中兩支巨集 flyout 互換位置會認錯，脫戰由插件側照實際格子校正
--   會變身的法術（決策 H-2）：動作格回報的是目前的覆蓋，受限環境沒有換回基礎的 API ⇒ 插件脫戰把「基礎＋當下的覆蓋」
--   發佈成 leads<f>（";spell:A;spell:B;"），兩個都認。loose（只有 page 用）：插件脫戰確認過主列那一格放的就是 main
--   （anyspell<f>）時，兩邊都是法術就認——變身可能在戰鬥中才第一次發生（發佈時還不知道會變成哪個），而別頁的格子
--   戰鬥中只可能被變身改掉（玩家看得到那一頁時改它會先經過 settle，對不上就已經把 page-<格號> 清掉）
SUB.match = [[
    local f, id, loose = ...
    local lead = owner:GetAttribute("lead" .. f)
    if not lead or not id then return false end
    if lead == id then return true end
    if strmatch(lead, "^macro") and strmatch(id, "^macro") then return true end
    local alt = owner:GetAttribute("leads" .. f)
    if alt and strfind(alt, ";" .. id .. ";", 1, true) then return true end
    if loose and owner:GetAttribute("anyspell" .. f) and strmatch(lead, "^spell:") and strmatch(id, "^spell:") then return true end
    return false
]]

-- find(f, ident) → 選單裡哪一格是這個身分（1..count）
SUB.find = [[
    local f, id = ...
    if not id then return end
    local n = owner:GetAttribute("count" .. f) or 0
    for i = 1, n do
        local e = owner:GetFrameRef("e" .. f .. "_" .. i)
        if e and e:GetAttribute("ident") == id then return i end
    end
]]

------------------------------------------------------------
-- 開合
------------------------------------------------------------
-- shut(f?, nobind)：nobind＝呼叫端接著自己會重綁（show 換開另一個時），省一次整份重綁
SUB.shut = [[
    local f, nobind = ...
    f = f or owner:GetAttribute("open")
    if not f then return end
    local m = owner:GetFrameRef("menu" .. f)
    if m then m:Hide() end
    if owner:GetAttribute("open") == f then owner:SetAttribute("open", nil) end
    if not owner:GetAttribute("open") then
        local bt = owner:GetFrameRef("beat")
        if bt then UnregisterUnitWatch(bt) end
        owner:SetAttribute("st-acn", nil)
    end
    if owner:GetAttribute("st-held") == f then
        owner:SetAttribute("st-held", nil)
        owner:SetAttribute("st-hkey", nil)
    end
    owner:SetAttribute("st-picked", nil)
    owner:SetAttribute("st-armed", nil)
    if not nobind then owner:RunAttribute("sub-bind") end
    owner:CallMethod("OnShut", f)
]]

-- show(f)：寵物對戰中不開（那時宿主的鍵要讓給寵物技能，決策 R1-5）；
--   一顆都沒有（自動彈出列吃完了，或一般的全用完又開著「隱藏用完的物品」）不開空框：通知插件說明「背包裡沒有」
SUB.show = [[
    local f = ...
    if not f or not owner:GetAttribute("host" .. f) then return end
    if owner:GetAttribute("petbattle") then return end
    local cur = owner:GetAttribute("open")
    if cur == f then return end
    if (owner:GetAttribute("count" .. f) or 0) < 1 then
        owner:CallMethod("OnRefused", f, "empty")
        return
    end
    if cur then owner:RunAttribute("sub-shut", cur, true) end
    owner:SetAttribute("open", f)
    local m = owner:GetFrameRef("menu" .. f)
    m:Show()
    m:Raise()
    owner:RunAttribute("sub-bind")
    owner:CallMethod("OnOpen", f)
    owner:RunAttribute("sub-arm", f)
]]

------------------------------------------------------------
-- 自動收起（決策 G-4～G-7）：選單開著、滑鼠不在它身上 N 秒就關。戰鬥中插件 Lua 關不了保護框，
-- 所以計時也在受限環境裡做——受限環境沒有計時器也沒有 GetTime，借暴雪的「單位監看」當心跳：
--   心跳框（beat，SecureHandlerStateTemplate，unit=player）用 RegisterUnitWatch(框, true) 登記，
--   管理器每 0.2 秒（另外遇到換目標、修飾鍵等事件會提早一拍）比 state-unitexists：值不同才寫。
--   心跳框的 _onstate 每次收到 true 就自己寫回 false，下一拍又不同 ⇒ 每拍都叫一次 beat 子程序。
-- 沒有選單開著就不登記（shut 取消登記）；功能關著（acticks 沒值）連登記都不做。
------------------------------------------------------------
-- zone(f)：心跳框疊到 f 的按鈕上（「滑鼠在按鈕上」用它判斷：片段不讀宿主 handle 的任何讀取方法，DESIGN §5.2）
SUB.zone = [[
    local f = ...
    local bt = owner:GetFrameRef("beat")
    local name = f and owner:GetAttribute("host" .. f)
    local host = name and owner:GetFrameRef("b-" .. name)
    if not (bt and host) then return end
    bt:ClearAllPoints()
    bt:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    bt:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
]]

-- arm(f)：開了 f 之後開始計（show 叫）。RegisterUnitWatch 當場就會跑第一拍（管理器登記時同步檢查一次）
SUB.arm = [[
    local f = ...
    local bt = owner:GetFrameRef("beat")
    if not bt or owner:GetAttribute("open") ~= f then return end
    owner:RunAttribute("sub-zone", f)
    owner:SetAttribute("st-acn", 0)
    if (owner:GetAttribute("acticks") or 0) > 0 then
        RegisterUnitWatch(bt, true)
    else
        UnregisterUnitWatch(bt)
    end
]]

-- beat：一拍。這段跑在暴雪單位監看管理器的迴圈裡（別的插件的框也在同一個迴圈）：只讀屬性、不能出錯、盡早回
--   滑鼠在選單、尾端「+」、箭頭（grip）、按鈕上，或暫停中 → 歸零；連續 acticks 拍 → 走跟 Esc 同一條 shut
SUB.beat = [[
    local f = owner:GetAttribute("open")
    local lim = owner:GetAttribute("acticks") or 0
    local bt = owner:GetFrameRef("beat")
    if not f or lim < 1 then
        if bt then UnregisterUnitWatch(bt) end
        owner:SetAttribute("st-acn", nil)
        return
    end
    local n = (owner:GetAttribute("st-acn") or 0) + 1
    if owner:GetAttribute("st-held") or owner:GetAttribute("acpause") or owner:GetAttribute("carrying")
        or owner:GetAttribute("binding") or owner:GetAttribute("st-carry") then
        n = 0
    else
        local m = owner:GetFrameRef("menu" .. f)
        local t = owner:GetFrameRef("tail" .. f)
        local g = owner:GetFrameRef("grip" .. f)
        if (m and m:IsUnderMouse()) or (t and t:IsUnderMouse()) or (g and g:IsUnderMouse()) or (bt and bt:IsUnderMouse()) then
            n = 0
        end
    end
    if n >= lim then
        if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "autoclose", f, lim) end
        owner:RunAttribute("sub-shut", f)
        return
    end
    owner:SetAttribute("st-acn", n)
]]

------------------------------------------------------------
-- bind：整份重綁（root 是綁定的擁有者，ClearBindings 一次清乾淨）
--   1. 每個掛著的 flyout：宿主的鍵 → 它的 grip（按鍵名＝鍵名本身，grip 才分得出是哪個鍵被按住）
--   2. 開著的那個：
--      a. 連按兩次（twice）：沒在按住時，宿主的鍵改綁到「上次用的那顆」
--      b. 挑選鍵（含修飾鍵版本）→ 各顆 entry（按鍵名 "Key"）；按住中的那個鍵先不綁（地雷 24）
--      c. 關閉鍵 → grip（按鍵名＝鍵名）
--   後綁的同一個鍵蓋掉先綁的，所以順序就是優先序：挑選鍵 > 連按兩次 > 開關
--   修飾鍵版本（為了「按住 ALT-Q 時 ALT-1 也能挑」自動補的）按鍵名是 "KeyMod"：殼看到它就不做自我／專注施法的
--   修飾鍵判斷（玩家按著 ALT 是因為宿主的鍵帶 ALT，不是要對自己放）
--   寵物對戰（petbattle）：一個都不綁 —— 主快捷列的 1–6 要讓給寵物技能（決策 R1-5）
--   載具／覆蓋列／附身（nobars）：不分頁的列上、grip 看不到（列被藏了）的宿主不綁，免得按鍵開出一個錨在藏起來的按鈕上的選單
------------------------------------------------------------
SUB.bind = [[
    owner:ClearBindings()
    local tr = owner:GetAttribute("trace")
    if owner:GetAttribute("petbattle") then
        if tr then owner:CallMethod("OnTrace", "bind", "petbattle") end
        return
    end
    local nh, np = 0, 0
    local n = owner:GetAttribute("nfly") or 0
    local open = owner:GetAttribute("open")
    local held = owner:GetAttribute("st-held")
    local hkey = owner:GetAttribute("st-hkey")
    local nb = owner:GetAttribute("nobars")
    for g = 1, n do
        local host = owner:GetAttribute("host" .. g)
        local keys = host and owner:GetAttribute("bkeys-" .. host)
        if keys and nb and not owner:GetAttribute("paged-" .. host) then
            local gh = owner:GetFrameRef("grip" .. g)
            if not (gh and gh:IsVisible()) then keys = nil end
        end
        if keys then
            local grip = "]] .. S.GRIP .. [[" .. g
            for k in gmatch(keys, "[^;]+") do
                owner:SetBindingClick(true, k, grip, k)
                nh = nh + 1
            end
        end
    end
    if not open then
        if tr then owner:CallMethod("OnTrace", "bind", nh, 0) end
        return
    end
    local host = owner:GetAttribute("host" .. open)
    local keys = host and owner:GetAttribute("bkeys-" .. host)
    local prefix = "]] .. S.ENTRY .. [[" .. open .. "_"
    if keys and held ~= open and owner:GetAttribute("twice") then
        local j = owner:RunAttribute("sub-find", open, owner:GetAttribute("lastid" .. open))
        if j then
            for k in gmatch(keys, "[^;]+") do
                owner:SetBindingClick(true, k, prefix .. j, "Key")
            end
        end
    end
    local pn = owner:GetAttribute("pkn" .. open) or 0
    local pb = owner:GetAttribute("pkb" .. open) or pn
    for j = 1, pn do
        local k = owner:GetAttribute("pk" .. open .. "_" .. j)
        local i = owner:GetAttribute("pe" .. open .. "_" .. j)
        if k and i and not (held == open and k == hkey) then
            local btn = "Key"
            if j > pb then btn = "KeyMod" end
            owner:SetBindingClick(true, k, prefix .. i, btn)
            np = np + 1
        end
    end
    local ck = owner:GetAttribute("ckeys")
    if ck then
        for k in gmatch(ck, "[^;]+") do
            if not (held == open and k == hkey) then
                owner:SetBindingClick(true, k, "]] .. S.GRIP .. [[" .. open, k)
            end
        end
    end
    if tr then owner:CallMethod("OnTrace", "bind", nh, np, open, held, hkey) end
]]

------------------------------------------------------------
-- keys(f)：挑選鍵分配＋計畫（Keys.Assign＋Keys.Plan 的受限版，測試逐案比對）
--   分配：每顆自己的鍵（entry 的 ekey）→ 格位鍵 spot<i> → 預設同號 → 預設裡第一個沒人用的
--   計畫：先每格的鍵，再依宿主鍵的每一種修飾鍵前綴各補一輪（本身已帶修飾鍵的不補、已用過的組合不補）
------------------------------------------------------------
SUB.keys = [[
    local f = ...
    local n = owner:GetAttribute("count" .. f) or 0
    local defstr = owner:GetAttribute("defkeys") or ""
    local defs = newtable(strsplit(";", defstr))
    local nd = select("#", strsplit(";", defstr))
    local asg = newtable()
    local taken = newtable()
    for i = 1, n do
        local e = owner:GetFrameRef("e" .. f .. "_" .. i)
        local k = e and e:GetAttribute("ekey")
        if k and k ~= "" and not taken[k] then asg[i] = k; taken[k] = true end
    end
    for i = 1, n do
        if not asg[i] then
            local k = owner:GetAttribute("spot" .. i)
            if k and k ~= "" and not taken[k] then asg[i] = k; taken[k] = true end
        end
    end
    for i = 1, n do
        if not asg[i] then
            local k = defs[i + 1]
            if k and k ~= "" and not taken[k] then asg[i] = k; taken[k] = true end
        end
    end
    for i = 1, n do
        if not asg[i] then
            for d = 2, nd do
                local k = defs[d]
                if k and k ~= "" and not taken[k] then asg[i] = k; taken[k] = true; break end
            end
        end
    end
    for i = 1, 12 do owner:SetAttribute("ek" .. f .. "_" .. i, asg[i]) end
    local j = 0
    local used = newtable()
    for i = 1, n do
        local k = asg[i]
        if k then
            j = j + 1
            owner:SetAttribute("pk" .. f .. "_" .. j, k)
            owner:SetAttribute("pe" .. f .. "_" .. j, i)
            used[k] = true
        end
    end
    owner:SetAttribute("pkb" .. f, j)
    local host = owner:GetAttribute("host" .. f)
    local hk = host and owner:GetAttribute("bkeys-" .. host)
    if hk then
        local seen = newtable()
        for key in gmatch(hk, "[^;]+") do
            local p, rest = "", key
            while true do
                local m, r = strmatch(rest, "^(%u+)%-(.+)$")
                if m == "ALT" or m == "CTRL" or m == "SHIFT" or m == "META" then
                    p = p .. m .. "-"
                    rest = r
                else
                    break
                end
            end
            if p ~= "" and not seen[p] then
                seen[p] = true
                for i = 1, n do
                    local k = asg[i]
                    local km = k and strmatch(k, "^(%u+)%-.")
                    local hasmod = km == "ALT" or km == "CTRL" or km == "SHIFT" or km == "META"
                    if k and not hasmod and not used[p .. k] then
                        j = j + 1
                        owner:SetAttribute("pk" .. f .. "_" .. j, p .. k)
                        owner:SetAttribute("pe" .. f .. "_" .. j, i)
                        used[p .. k] = true
                    end
                end
            end
        end
    end
    owner:SetAttribute("pkn" .. f, j)
]]

------------------------------------------------------------
-- place(f)：選單、各格、「+」格、grip 的位置與大小（Shape.Layout 的受限版，測試逐格比對）
--   選單的縮放 S ＝ 宿主在 UIParent 單位的寬 ÷ 45 × 大小，所以選單座標裡圖示永遠是 30。
--   座標以宿主中心為原點；選單框錨在宿主 CENTER（位移以選單自己的單位計，會跟著 SetScale 縮放）。
--   形狀：shape<f>（玩家指定）沒有就用 way-<宿主>（脫戰算好的自動方向）。
--   置中形狀以 n 顆置中，「+」格在第 n+1 格的位置（選單外側），不參與置中。
------------------------------------------------------------
SUB.place = [[
    local f = ...
    local name = owner:GetAttribute("host" .. f)
    if not name then return end
    local host = owner:GetFrameRef("b-" .. name)
    local menu = owner:GetFrameRef("menu" .. f)
    if not host or not menu then return end
    local sid = owner:GetAttribute("shape" .. f) or owner:GetAttribute("way-" .. name) or "TOP"
    local side, run, mid = strmatch(sid, "^(%u+)>(%u+)$")
    if side then
        mid = false
    else
        side = strmatch(sid, "^(%u+)=MID$")
        if side then
            mid = true
            if side == "TOP" or side == "BOTTOM" then run = "RIGHT" else run = "BOTTOM" end
        else
            side = sid
            run = sid
            mid = false
        end
    end
    local dx, dy, rx, ry = 0, 0, 0, 0
    if side == "TOP" then dy = 1 elseif side == "BOTTOM" then dy = -1 elseif side == "LEFT" then dx = -1 else dx = 1 end
    if run == "TOP" then ry = 1 elseif run == "BOTTOM" then ry = -1 elseif run == "LEFT" then rx = -1 else rx = 1 end
    local size = owner:GetAttribute("size") or 1
    local bw = owner:GetAttribute("bw-" .. name) or 45
    local bh = owner:GetAttribute("bh-" .. name) or bw
    local scale = bw / ]] .. S.GEOM.BASE .. [[ * size
    if scale <= 0 then scale = 1 end
    local hw, hh = bw / scale, bh / scale
    local icon, gap, lead, pad, overlap = ]] .. S.GEOM.ICON .. ", " .. S.GEOM.GAP .. ", " .. S.GEOM.LEAD .. ", "
        .. S.GEOM.PAD .. ", " .. S.GEOM.OVERLAP .. [[

    local step = icon + gap
    local n = owner:GetAttribute("count" .. f) or 0
    local cn = n
    if cn < 1 then cn = 1 end
    local hd = hh / 2
    if dx ~= 0 then hd = hw / 2 end
    local hr = hh / 2
    if rx ~= 0 then hr = hw / 2 end
    local straight = (side == run)
    local first, normal
    if straight then
        first = hd + lead + icon / 2
        normal = 0
    else
        if mid then first = -(cn * icon + (cn - 1) * gap) / 2 + icon / 2 else first = -hr + icon / 2 end
        normal = hd + lead + icon / 2
    end
    local hi = icon / 2 + pad
    local l, b, r, t
    for k = 1, cn do
        local a = first + (k - 1) * step
        local x, y = dx * normal + rx * a, dy * normal + ry * a
        if not l or x - hi < l then l = x - hi end
        if not r or x + hi > r then r = x + hi end
        if not b or y - hi < b then b = y - hi end
        if not t or y + hi > t then t = y + hi end
    end
    if straight then
        local edge = hd - overlap
        if dx > 0 then l = min(l, edge) elseif dx < 0 then r = max(r, -edge)
        elseif dy > 0 then b = min(b, edge) else t = max(t, -edge) end
    end
    menu:SetScale(scale)
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOMLEFT", host, "CENTER", l, b)
    menu:SetWidth(r - l)
    menu:SetHeight(t - b)
    local mlevel = owner:GetAttribute("mlevel") or ]] .. S.GRIPG.MLEVEL .. [[
    menu:SetFrameStrata(owner:GetAttribute("bs-" .. name) or "MEDIUM")
    menu:SetFrameLevel(mlevel)
    for k = 1, 13 do
        local e
        if k <= 12 then e = owner:GetFrameRef("e" .. f .. "_" .. k) else e = owner:GetFrameRef("tail" .. f) end
        if e then
            local kk = k
            if k == 13 then kk = n + 1 end
            local a = first + (kk - 1) * step
            local x, y = dx * normal + rx * a, dy * normal + ry * a
            e:ClearAllPoints()
            e:SetPoint("CENTER", menu, "BOTTOMLEFT", x - l, y - b)
            e:SetFrameLevel(mlevel + 2)
            if k <= 12 then
                if k <= n then e:Show() else e:Hide() end
            end
        end
    end
    -- grip：中心在宿主那一邊的邊上、一半伸出去；那一邊緊貼別的按鈕（gt-<名>）時短邊變窄、整條縮進宿主裡，
    -- 不吃隔壁按鈕的點擊（箭頭是美術層畫的，插件照 tuck 把它畫回邊上）
    local grip = owner:GetFrameRef("grip" .. f)
    local tuck = 0
    if grip then
        local w = owner:GetAttribute("gw-" .. name) or 36
        local h = owner:GetAttribute("gh-" .. name) or w
        local sk = ]] .. S.GRIPG.SHORT .. [[

        if strfind(owner:GetAttribute("gt-" .. name) or "", ";" .. side .. ";", 1, true) then sk = ]] .. S.GRIPG.TUCK .. [[ end
        grip:ClearAllPoints()
        local short
        if dx == 0 then
            short = w * sk
            grip:SetWidth(w * ]] .. S.GRIPG.LONG .. [[)
            grip:SetHeight(short)
        else
            short = h * sk
            grip:SetWidth(short)
            grip:SetHeight(h * ]] .. S.GRIPG.LONG .. [[)
        end
        if sk ~= ]] .. S.GRIPG.SHORT .. [[ then tuck = short / 2 end
        grip:SetPoint("CENTER", host, side, -dx * tuck, -dy * tuck)
        grip:SetFrameLevel(max((owner:GetAttribute("bl-" .. name) or 0) + 10, ]] .. S.GRIPG.MIN_LEVEL .. [[))
    end
    owner:SetAttribute("side" .. f, side)
    owner:SetAttribute("run" .. f, run)
    if owner:GetAttribute("open") == f then owner:RunAttribute("sub-zone", f) end
    owner:CallMethod("OnPlaced", f, side, run, scale, tuck)
]]

------------------------------------------------------------
-- 掛上／卸下
------------------------------------------------------------
-- home(f, 按鈕名)：grip 掛到宿主、重算挑選鍵（修飾鍵版本看宿主的鍵）與位置。綁定由呼叫端最後做一次
SUB.home = [[
    local f, name = ...
    local host = owner:GetFrameRef("b-" .. name)
    if not host then return end
    local prev = owner:GetAttribute("host" .. f)
    if prev and prev ~= name then owner:SetAttribute("host-" .. prev, nil) end
    local other = owner:GetAttribute("host-" .. name)
    if other and other ~= f then owner:RunAttribute("sub-unhome", other, "bumped") end
    owner:SetAttribute("host" .. f, name)
    owner:SetAttribute("host-" .. name, f)
    local grip = owner:GetFrameRef("grip" .. f)
    grip:SetParent(host)
    owner:RunAttribute("sub-keys", f)
    owner:RunAttribute("sub-place", f)
    grip:Show()
    owner:CallMethod("OnHome", f, name)
]]

-- unhome(f, 原因)：原因 "carried"（拿在手上）| "asleep"（別頁）| "bumped" | "dissolved" | "lost" | "reset"
SUB.unhome = [[
    local f, why = ...
    local name = owner:GetAttribute("host" .. f)
    if owner:GetAttribute("open") == f then owner:RunAttribute("sub-shut", f) end
    if name and owner:GetAttribute("host-" .. name) == f then owner:SetAttribute("host-" .. name, nil) end
    owner:SetAttribute("host" .. f, nil)
    local grip = owner:GetFrameRef("grip" .. f)
    if grip then grip:Hide() end
    local m = owner:GetFrameRef("menu" .. f)
    if m then m:Hide() end
    owner:CallMethod("OnUnhome", f, name, why)
]]

------------------------------------------------------------
-- page：主快捷列換頁（pager 的 _onstate 叫；脫戰佈置的最後也叫一次）
--   頁碼判定順序跟 Bars.PageFor 一樣：載具 → 覆蓋 → 暫時變形 → 額外列（只在第 1 頁）→ 一般頁碼。
--   每一頁是獨立的列（地雷 18）：ActionButton1..12 的 slot-<名> 改成這一頁的絕對格號，
--   page-<格號> 有 flyout、而且那格現在的動作還是它的 main 才掛；原本掛著的不屬於這頁就讓它睡著。
--   另外記兩個旗標（變了就重綁）：petbattle（寵物對戰：bind 一個都不綁、show 不開，開著的關掉）、
--   nobars（載具／覆蓋列／附身：不分頁的列若被藏起來，它們的宿主鍵不綁）。
------------------------------------------------------------
SUB.page = [[
    local pb = SecureCmdOptionParse("[petbattle] 1") and true or nil
    local nb = (HasVehicleActionBar() or HasOverrideActionBar() or SecureCmdOptionParse("[possessbar] 1")) and true or nil
    local rebind = (pb ~= owner:GetAttribute("petbattle")) or (nb ~= owner:GetAttribute("nobars"))
    owner:SetAttribute("petbattle", pb)
    owner:SetAttribute("nobars", nb)
    if pb and owner:GetAttribute("open") then owner:RunAttribute("sub-shut", nil, true) end
    local p
    if HasVehicleActionBar() then p = GetVehicleBarIndex()
    elseif HasOverrideActionBar() then p = GetOverrideBarIndex()
    elseif HasTempShapeshiftActionBar() then p = GetTempShapeshiftBarIndex()
    else
        p = GetActionBarPage() or 1
        if p == 1 and HasBonusActionBar() and (GetBonusBarOffset() or 0) > 0 then p = GetBonusBarIndex() or p end
    end
    p = tonumber(p) or 1
    owner:SetAttribute("page", p)
    local changed = false
    for i = 1, 12 do
        local name = "ActionButton" .. i
        if owner:GetFrameRef("b-" .. name) then
            local slot = (p - 1) * 12 + i
            owner:SetAttribute("slot-" .. name, slot)
            local want = owner:GetAttribute("page-" .. slot)
            if want and (owner:GetAttribute("gone" .. want) or owner:GetAttribute("slot" .. want) ~= slot) then want = nil end
            if want and not owner:RunAttribute("sub-match", want, owner:RunAttribute("sub-ident", slot), true) then want = nil end
            local cur = owner:GetAttribute("host-" .. name)
            if cur ~= want then
                if cur then owner:RunAttribute("sub-unhome", cur, "asleep"); changed = true end
                if want then owner:RunAttribute("sub-home", want, name); changed = true end
            end
        end
    end
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "page", p, pb, nb, changed) end
    if changed or rebind then owner:RunAttribute("sub-bind") end
]]

------------------------------------------------------------
-- settle(按鈕名)：戰鬥中某顆按鈕被拖走／放下／點一下放下之後，對照那一格現在的動作重新判斷（地雷 16、19、20）
--   * 這顆原本掛著 g、格子已經不是 g 的 main → g 被擠出來（跟著被拿在手上的 main 走）
--   * 有 flyout 正被拿在手上（st-carry）、格子現在是它的 main → 掛到這顆
--   回傳有沒有變動（點一下放下的路徑靠它自我修復：沒變動＝游標上其實沒東西）
--   有變動或沒在拿了：st-ate／st-sus 清掉——它們屬於「這一次拿在手上」，換成拿另一個時不能沿用（審查 F3-2）
------------------------------------------------------------
SUB.settle = [[
    local name = ...
    local slot = owner:GetAttribute("slot-" .. name)
    if not slot then return false end
    local id = owner:RunAttribute("sub-ident", slot)
    local g = owner:GetAttribute("host-" .. name)
    local c = owner:GetAttribute("st-carry")
    local carry = c
    local moved = false
    if g and not owner:RunAttribute("sub-match", g, id) then
        owner:RunAttribute("sub-unhome", g, "carried")
        local gs = owner:GetAttribute("slot" .. g)
        if gs then
            if owner:GetAttribute("page-" .. gs) == g then owner:SetAttribute("page-" .. gs, nil) end
            owner:SetAttribute("slot" .. g, nil)
        end
        if c == g then c = nil end
        carry = g
        moved = true
    end
    local cid = owner:GetAttribute("st-cid")
    if c and not owner:GetAttribute("host-" .. name) and (owner:RunAttribute("sub-match", c, id) or (id and id == cid)) then
        if owner:GetAttribute("paged-" .. name) then
            owner:SetAttribute("slot" .. c, slot)
            owner:SetAttribute("page-" .. slot, c)
        end
        owner:RunAttribute("sub-home", c, name)
        owner:SetAttribute("st-setdown", name)
        owner:SetAttribute("st-cid", nil)
        if carry == c then carry = nil end
        moved = true
    end
    owner:SetAttribute("st-carry", carry)
    if moved or not carry then
        owner:SetAttribute("st-ate", nil)
        owner:SetAttribute("st-sus", nil)
    end
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "settle", name, id, g, c, moved) end
    if moved then owner:RunAttribute("sub-bind") end
    return moved
]]
