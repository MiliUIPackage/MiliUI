------------------------------------------------------------
-- 樣式「團隊風格」（Core/Styles/Raid.lua）與頭像方塊的重要減益／減傷擺法的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/RaidStyle_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. 團隊風格的隊伍格：框內每一塊（職責、名字、三顆增益、三顆重要減益、兩顆減傷）都在 W × 48 裡、兩兩不重疊；
--      W 照檔頭算式（名字寬 68 ＝ 六個 11 號全形字 ＋ 2）＝ 124；名字過長直接裁掉（clip）
--   2. 其他單位跟精簡條逐欄一樣（隊伍的目標除外：貼每一格正下方、寬 ＝ 格寬、名字 clip）
--   3. 頭像方塊的隊伍格：重要減益三顆放得進 56 寬、減傷不壓頭像
--   4. STYLE_FORCE（growth／hSpacing／includeSelf／selfFirst）換樣式時的行為：
--      套團隊風格一律帶上；從團隊風格換到別款，玩家沒改過的回到那款的值、改過的留著
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns = Env.Load(here .. "/..", { want = { "AuraRecords" } })
local Styles = ns.Styles
local DeepCopy, Diff = Env.DeepCopy, Env.Diff

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end

check("團隊風格在樣式清單裡", (function()
    for _, d in ipairs(Styles.LIST) do if d.id == "raid" then return true end end
    return false
end)())

------------------------------------------------------------
-- 小工具：一排光環第一排每一顆的矩形 { l, t, r, b }（框座標、往上為正），同 Elements/Auras.lua 的 AnchorContainer
------------------------------------------------------------
local function Cells(e, n)
    local g = e.growth or "LRTB"
    local w, h, sp = e.w, e.h, e.spacing or 0
    local x0 = e.x - ((not g:find("^RL")) and ns.AuraRecords.CenterShift(e) or 0)
    local top = g:find("BT", 1, true) and (e.y + h) or e.y
    local out = {}
    for i = 0, n - 1 do
        local l = g:find("^RL") and (e.x - (i + 1) * w - i * sp) or (x0 + i * (w + sp))
        out[#out + 1] = { l, top, l + w, top - h }
    end
    return out
end
local function Rect(e) return { e.x, e.y, e.x + e.w, e.y - e.h } end
local function Overlap(a, b) return a[1] < b[3] and b[1] < a[3] and a[4] < b[2] and b[4] < a[2] end
local function Inside(a, W, H) return a[1] >= 0 and a[3] <= W and a[2] <= 0 and a[4] >= -H end

------------------------------------------------------------
-- 1. 團隊風格的隊伍格
------------------------------------------------------------
do
    local u = Styles.Build("party", "raid")
    local els, W, H = u.elements, u.frame.w, u.frame.h
    check("隊伍格 124 × 48", W == 124 and H == 48, W .. "x" .. H)
    check("Styles.RAID.W ＝ 格寬", Styles.RAID.W == W)
    -- 名字：整條血條當文字框、上下左右置中；放得下六個 11 號全形字（6 × 11 ＋ 2）、過長直接裁掉不縮字
    local nm = els.texts[1]
    check("名字欄 ≥ 68", nm.w >= 6 * nm.size + 2 and nm.size == 11, nm.w)
    check("名字 [name]（永恆版照設定接上姓氏）", nm.pattern == "[name]")
    check("名字 clip", nm.clip == true)
    check("名字置中、文字框 ＝ 血條", nm.justifyH == "CENTER" and nm.justifyV == "MIDDLE"
        and nm.x + nm.w / 2 == W / 2 and nm.y == 0 and nm.h == els.hpbar.h)
    -- 只有重要減益蓋在名字上：它的層級在文字層（31／32）之上、小圖示（42）之下；增益與減傷沒有指定層級（照舊 13，在名字底下）
    check("重要減益層級蓋過名字", (els.important.level or 0) > 32 and els.important.level + 4 < 42, tostring(els.important.level))
    check("增益／減傷不指定層級", els.buffs.level == nil and els.defensives.level == nil)
    -- 重要減益置中點 W/2、三顆的右緣在框裡
    check("重要減益置中點 62", els.important.x == 62)
    -- 減益列每排顆數：一排放得進格寬
    local db = els.debuffs
    check("減益列一排 6 顆 ≤ 格寬", db.perRow == 6 and db.maxCount == 6 and 6 * db.w + 5 * db.spacing <= W,
        db.perRow .. "／" .. (6 * db.w + 5 * db.spacing))
    -- 增益右緣 W − 2、狀態文字與施法條寬 W、團標置中
    -- 增益：17 見方、貼右上角、頂緣凸出框頂 3（照成熟團隊框補師增益那一排的大小與位置）
    check("增益 17 見方、右緣貼格、頂 ＋3", els.buffs.w == 17 and els.buffs.h == 17 and els.buffs.x == W and els.buffs.y == 3)
    check("狀態文字寬 W", els.texts[2] and els.texts[2].w == W)
    if els.castbar then check("施法條寬 W", els.castbar.w == W) end
    check("團標置中", els.icons.raidtarget.x == (W - els.icons.raidtarget.w) / 2)
    local blocks = {}
    local function add(name, r) blocks[#blocks + 1] = { name = name, r = r } end
    add("職責", Rect(els.icons.role))
    -- 名字不列入兩兩不重疊的檢查：它在格子正中間、不替光環讓位（使用者定案）
    check("增益最多六顆、一排", els.buffs.maxCount == 6 and els.buffs.perRow == 6)
    for i, c in ipairs(Cells(els.buffs, els.buffs.maxCount)) do add("增益" .. i, c) end
    for i, c in ipairs(Cells(els.important, els.important.num)) do add("重要減益" .. i, c) end
    for i, c in ipairs(Cells(els.defensives, els.defensives.num)) do add("減傷" .. i, c) end
    for _, b in ipairs(blocks) do
        if b.name:find("^增益") then
            -- 增益那一排刻意凸出框頂 3；左右與底要在框裡
            check("框內（頂緣凸出 3）：" .. b.name, b.r[1] >= 0 and b.r[3] <= W and b.r[2] == 3 and b.r[4] >= -H, table.concat(b.r, ","))
        else
            check("框內：" .. b.name, Inside(b.r, W, H), table.concat(b.r, ","))
        end
    end
    for i = 1, #blocks do
        for j = i + 1, #blocks do
            check("不重疊：" .. blocks[i].name .. "／" .. blocks[j].name, not Overlap(blocks[i].r, blocks[j].r))
        end
    end
    -- 重要減益：兩顆時中點在框寬一半（centerOn 2）
    local c = Cells(els.important, 2)
    check("重要減益兩顆置中", (c[1][1] + c[2][3]) / 2 == W / 2, (c[1][1] + c[2][3]) / 2)
    -- 增益在名字那一行的上方（名字的字高約 13、中線在血條中線）、不收滑鼠
    check("增益底緣在名字字面之上", els.buffs.y - els.buffs.h >= -(els.hpbar.h / 2 - 13 / 2) - 2,
        tostring(els.buffs.y - els.buffs.h))
    check("增益 noMouse", els.buffs.noMouse == true)
    -- 能量條貼框底、光暈框體 ＝ 整格
    check("能量條底 ＝ 框底", els.mpbar.y - els.mpbar.h == -H)
    if ns.BodyBounds then
        local l, t, r, b = ns.BodyBounds({ db = u, elements = {} })
        check("光暈框體 ＝ 整格", l == 0 and t == 0 and r == W and b == -H, table.concat({ l, t, r, b }, ","))
    end
    -- 隊長、團標在框頂外面（名字在框頂那一行，跨在框頂上會壓到名字）
    check("隊長在框頂外", els.icons.leader.y - els.icons.leader.h >= 0)
    check("團標在框頂外", els.icons.raidtarget.y - els.icons.raidtarget.h >= 0)
    -- 施法條不提供重疊／不重疊（CASTBAR_FIXED）
    check("施法條固定（只有隊伍格）", not Styles.CastbarModes("raid", "party").overlap and Styles.CastbarModes("raid", "player").overlap and Styles.CastbarModes("raid", "focus").overlap)
    -- 自己擺重要減益／減傷（PlaceAuraRows 不蓋）
    check("OWN_AURA_ROWS.raid", Styles.OWN_AURA_ROWS.raid == true)
end

------------------------------------------------------------
-- 2. 其他單位 ＝ 精簡條；隊伍的目標貼每一格正下方
------------------------------------------------------------
do
    for _, key in ipairs(Styles.UNITS) do
        if key ~= "party" and key ~= "partytarget" then
            for _, opts in ipairs({ false, { castbar = "separate" }, { castbar = "overlap" } }) do
                local d = Diff(Styles.Build(key, "slim", opts or nil), Styles.Build(key, "raid", opts or nil))
                check("同精簡條：" .. key .. (opts and ("/" .. opts.castbar) or ""), #d == 0, d[1])
            end
        end
    end
    local pt = Styles.Build("partytarget", "raid")
    local a = pt.frame.anchor
    check("隊伍的目標寬 ＝ 格寬", pt.frame.w == Styles.RAID.W, pt.frame.w)
    local ptName
    for _, t in ipairs(pt.elements.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then ptName = t end
    end
    check("隊伍的目標的名字 clip", ptName and ptName.clip == true)
    -- 其他款的隊伍的目標不帶 clip（只有團隊風格開）
    for _, sid in ipairs({ "classic", "slim", "token" }) do
        local other = Styles.Build("partytarget", sid)
        local any = false
        for _, t in ipairs(other and other.elements.texts or {}) do if t.clip then any = true end end
        check("沒有 clip：" .. sid .. " 的隊伍的目標", not any)
    end
    check("隊伍的目標貼格子正下方", a and a.on and a.to == "party" and a.point == "TOP" and a.relPoint == "BOTTOM"
        and a.x == 0 and a.y == -2)
    local rt = pt.elements.icons.raidtarget
    check("隊伍的目標的團標收在框裡", rt.x >= 0 and rt.x + rt.w <= pt.frame.w and rt.y <= 0 and rt.y - rt.h >= -pt.frame.h)
end

------------------------------------------------------------
-- 3. 頭像方塊的隊伍格
------------------------------------------------------------
do
    local u = Styles.Build("party", "token")
    local els, W = u.elements, u.frame.w
    local imp = Cells(els.important, els.important.num)
    check("頭像方塊：重要減益三顆 ≤ 56", imp[1][1] >= 0 and imp[#imp][3] <= W, imp[#imp][3])
    local p = els.portrait
    local pr = { p.x, p.y, p.x + p.w, p.y - p.h }
    for i, c in ipairs(Cells(els.defensives, els.defensives.num)) do
        check("頭像方塊：減傷 " .. i .. " 不壓頭像", not Overlap(c, pr))
        check("頭像方塊：減傷 " .. i .. " 不壓重要減益", not Overlap(c, imp[1]) and not Overlap(c, imp[#imp]))
        check("頭像方塊：減傷 " .. i .. " 在牌寬裡", c[1] >= 0 and c[3] <= W)
    end
    check("OWN_AURA_ROWS.token", Styles.OWN_AURA_ROWS.token == true)
end

------------------------------------------------------------
-- 4. 換樣式時 STYLE_FORCE 的四個鍵（照 ApplyMany／Compose：Build 新樣式 → CopyPreserved(存檔)）
------------------------------------------------------------
local KEYS = { "growth", "hSpacing", "includeSelf", "selfFirst" }
-- 一個剛套用完 style 的存檔；edit ＝ 套完之後玩家又改了哪些 frame 欄位
local function Saved(style, edit)
    local u = Styles.Build("party", style)
    u.style = style
    for k, v in pairs(edit or {}) do u.frame[k] = v end
    return u
end
local function Switch(saved, dst)
    return Styles.CopyPreserved(Styles.Build("party", dst), DeepCopy(saved), "party", dst).frame
end
local function Expect(name, f, want)
    for _, k in ipairs(KEYS) do
        check(name .. "：" .. k, f[k] == want[k], tostring(f[k]) .. " ≠ " .. tostring(want[k]))
    end
end
do
    local classic = Styles.Build("party", "classic").frame        -- 經典的原樣：DOWN、10、關、開
    local token = Styles.Build("party", "token").frame
    local RAID = { growth = "RIGHT", hSpacing = 4, includeSelf = true, selfFirst = true }
    local CLASSIC = { growth = classic.growth, hSpacing = classic.hSpacing,
                      includeSelf = classic.includeSelf, selfFirst = classic.selfFirst }
    check("經典的原樣是 DOWN／10／不含自己／自己排第一",
        CLASSIC.growth == "DOWN" and CLASSIC.hSpacing == 10 and CLASSIC.includeSelf == false and CLASSIC.selfFirst == true)

    -- 經典 → 團隊風格：四個鍵一律帶上
    Expect("經典 → 團隊風格", Switch(Saved("classic"), "raid"), RAID)
    -- 玩家在經典時自己關了「自己排第一」、改了間距 ⇒ 套團隊風格照樣強制
    Expect("經典（改過）→ 團隊風格", Switch(Saved("classic", { selfFirst = false, hSpacing = 20 }), "raid"), RAID)
    -- 頭像方塊 → 團隊風格：頭像方塊帶的 8 換成 4
    Expect("頭像方塊 → 團隊風格", Switch(Saved("token"), "raid"), RAID)

    -- 團隊風格（沒改過）→ 經典：全部回到經典的原樣（包含自己 ＝ 關）
    Expect("團隊風格 → 經典", Switch(Saved("raid"), "classic"), CLASSIC)
    -- 團隊風格 → 頭像方塊：橫排與 8 是頭像方塊自己帶的；包含自己回到關
    Expect("團隊風格 → 頭像方塊", Switch(Saved("raid"), "token"),
        { growth = "RIGHT", hSpacing = 8, includeSelf = token.includeSelf, selfFirst = token.selfFirst })

    -- 團隊風格裡玩家自己改過的 ⇒ 換到經典時留著（存檔不等於團隊風格帶的值 ＝ 玩家的選擇）
    Expect("團隊風格（改過）→ 經典",
        Switch(Saved("raid", { includeSelf = false, selfFirst = false, hSpacing = 12, growth = "LEFT" }), "classic"),
        { growth = "LEFT", hSpacing = 12, includeSelf = false, selfFirst = false })
    -- 只改了其中一個：其餘照「沒改過」回到經典
    Expect("團隊風格（只關了自己排第一）→ 經典",
        Switch(Saved("raid", { selfFirst = false }), "classic"),
        { growth = CLASSIC.growth, hSpacing = CLASSIC.hSpacing, includeSelf = CLASSIC.includeSelf, selfFirst = false })

    -- 再換回團隊風格：一律帶回（重新套用同一款也是）
    local back = Saved("classic")
    for k, v in pairs(Switch(Saved("raid"), "classic")) do back.frame[k] = v end
    Expect("團隊風格 → 經典 → 團隊風格", Switch(back, "raid"), RAID)
    Expect("團隊風格（改過）→ 團隊風格", Switch(Saved("raid", { includeSelf = false, hSpacing = 30 }), "raid"), RAID)

    -- 單人時也顯示：團隊風格不帶，玩家的照留
    local f = Switch(Saved("classic", { selfWhenSolo = true }), "raid")
    check("單人時也顯示照留（開）", f.selfWhenSolo == true)
    f = Switch(Saved("classic"), "raid")
    check("單人時也顯示不強制（預設關）", f.selfWhenSolo == false)
end

------------------------------------------------------------
-- 5. 直排的自動步距算進貼在每一格上下的隊伍的目標（ns.AutoStackStep 的第二個參數）
--    團隊風格的格子 48 高、隊伍的目標 24 高、間距 2；stackGap 預設 4
------------------------------------------------------------
do
    local u = Styles.Build("party", "raid")
    u.frame.growth, u.frame.autoSpacing = "DOWN", true
    local gap = tonumber(u.frame.stackGap) or 4
    local base = ns.AutoStackStep(u)
    local function With(anchor, enabled)
        local pt = Styles.Build("partytarget", "raid")
        pt.enabled = enabled ~= false
        if anchor then for k, v in pairs(anchor) do pt.frame.anchor[k] = v end end
        return ns.AutoStackStep(u, pt), pt
    end
    -- 減益列（預設關）、增益收在框裡 ⇒ 沒有目標條時就是 48 ＋ 4
    -- 增益那一排凸出框頂 3（Styles.RAID.BUFF_Y），算進每一格的上界
    local over = Styles.RAID.BUFF_Y
    check("直排：沒有目標條 ＝ 增益凸出 3 ＋ 48 ＋ 4", base == over + 48 + gap, base)
    local below = With(nil)
    check("直排：目標條貼下方（TOP→BOTTOM、−2）＝ 48 ＋ 2 ＋ 24 ＋ 4", below == over + 48 + 2 + 24 + gap, below)
    local above = With({ point = "BOTTOM", relPoint = "TOP", x = 0, y = 2 })
    check("直排：目標條貼上方（BOTTOM→TOP、＋2）＝ 2 ＋ 24 ＋ 48 ＋ 4", above == 2 + 24 + 48 + gap, above)
    local right = With({ point = "LEFT", relPoint = "RIGHT", x = 2, y = 0 })
    check("直排：目標條貼右側 ⇒ 不影響", right == base, right)
    local off = With(nil, false)
    check("直排：目標條停用 ⇒ 不影響", off == base, off)
    -- 斜角（貼在右下角外面）跟格子左右錯開 ⇒ 不影響
    local diag = With({ point = "TOPLEFT", relPoint = "BOTTOMRIGHT", x = 0, y = 0 })
    check("直排：目標條貼右下角外 ⇒ 不影響", diag == base, diag)
    -- 錨在別的單位上 ⇒ 不影響
    local other = With({ to = "player" })
    check("直排：目標條錨在別的框 ⇒ 不影響", other == base, other)
    -- 不錨定 ⇒ 不影響
    local free = With({ on = false })
    check("直排：目標條不錨定 ⇒ 不影響", free == base, free)
    -- TOPLEFT→BOTTOMLEFT（左緣對齊貼下方，寬比格子小也算同一欄）
    local bl = With({ point = "TOPLEFT", relPoint = "BOTTOMLEFT", x = 0, y = -2 })
    check("直排：目標條左緣對齊貼下方 ＝ 貼下方", bl == below, bl)
    -- 目標條自己開了往下長的光環列：一起算
    local pt = Styles.Build("partytarget", "raid")
    pt.enabled = true
    pt.elements.debuffs = { enabled = true, x = 0, y = -26, w = 10, h = 10, maxCount = 4, perRow = 4, growth = "LRTB", spacing = 1 }
    local withAura = ns.AutoStackStep(u, pt)
    -- 目標條頂 −50（相對格子）、它的減益列頂 −26 往下 10 ⇒ 底 −50 − 36 ＝ −86
    check("直排：目標條自己的光環列一起算", withAura == over + 86 + gap, withAura)
    -- 縮放：目標條 50%（它的單位 ×0.5）、位移是畫面單位
    pt = Styles.Build("partytarget", "raid")
    pt.enabled = true
    pt.frame.scale = 50
    local half = ns.AutoStackStep(u, pt)
    check("直排：目標條縮放 50% ⇒ 48 ＋ 2 ＋ 12 ＋ 4", half == over + 48 + 2 + 12 + gap, half)
end

------------------------------------------------------------
-- 6. 原有樣式在預設（隊伍的目標停用）下的步距不變：給不給第二個參數一樣
------------------------------------------------------------
do
    for _, d in ipairs(Styles.LIST) do
        local u = Styles.Build("party", d.id)
        local pt = Styles.Build("partytarget", d.id)
        if u and pt then
            check("預設步距不變：" .. d.id, ns.AutoStackStep(u, pt) == ns.AutoStackStep(u), d.id)
        end
    end
end

------------------------------------------------------------
-- 7. 減傷：團隊風格套用時一律打開（STYLE_FORCE），別款照預設關
------------------------------------------------------------
do
    check("團隊風格的隊伍框：減傷開", Styles.Build("party", "raid").elements.defensives.enabled == true)
    check("精簡條的隊伍框：減傷關", Styles.Build("party", "slim").elements.defensives.enabled == false)
    -- 存檔減傷關著（預設）→ 套團隊風格：開
    local function Apply(saved, dst)
        return Styles.CopyPreserved(Styles.Build("party", dst), DeepCopy(saved), "party", dst)
    end
    local classic = Styles.Build("party", "classic"); classic.style = "classic"
    local onRaid = Apply(classic, "raid"); onRaid.style = "raid"
    check("經典存檔套團隊風格：減傷開", onRaid.elements.defensives.enabled == true)
    -- 沒動過 ⇒ 換回別款時回到關；玩家在團隊風格裡自己關掉的，重套團隊風格會再打開
    check("團隊風格（沒動過）→ 經典：減傷回到關", Apply(onRaid, "classic").elements.defensives.enabled == false)
    -- 玩家在別款自己打開的：換到別款時留著
    local mine = Styles.Build("party", "slim"); mine.style = "slim"; mine.elements.defensives.enabled = true
    check("精簡條自己打開 → 經典：留著開", Apply(mine, "classic").elements.defensives.enabled == true)
end

print(("RaidStyle_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
