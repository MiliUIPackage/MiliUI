------------------------------------------------------------
-- 樣式「團隊風格」（Core/Styles/Raid.lua）與頭像方塊的重要減益／減傷擺法的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/RaidStyle_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. 團隊風格的隊伍格：框內每一塊（職責、名字、三顆增益、三顆重要減益、兩顆減傷）都在 92 × 48 裡、兩兩不重疊
--   2. 其他單位跟精簡條逐欄一樣（隊伍的目標除外：貼每一格正下方、寬 92）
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
    check("隊伍格 92 × 48", W == 92 and H == 48, W .. "x" .. H)
    local blocks = {}
    local function add(name, r) blocks[#blocks + 1] = { name = name, r = r } end
    add("職責", Rect(els.icons.role))
    add("名字", Rect(els.texts[1]))
    for i, c in ipairs(Cells(els.buffs, els.buffs.maxCount)) do add("增益" .. i, c) end
    for i, c in ipairs(Cells(els.important, els.important.num)) do add("重要減益" .. i, c) end
    for i, c in ipairs(Cells(els.defensives, els.defensives.num)) do add("減傷" .. i, c) end
    for _, b in ipairs(blocks) do
        check("框內：" .. b.name, Inside(b.r, W, H), table.concat(b.r, ","))
    end
    for i = 1, #blocks do
        for j = i + 1, #blocks do
            check("不重疊：" .. blocks[i].name .. "／" .. blocks[j].name, not Overlap(blocks[i].r, blocks[j].r))
        end
    end
    -- 重要減益：兩顆時中點在框寬一半（centerOn 2）
    local c = Cells(els.important, 2)
    check("重要減益兩顆置中", (c[1][1] + c[2][3]) / 2 == W / 2, (c[1][1] + c[2][3]) / 2)
    -- 名字讓出三顆增益、增益不收滑鼠
    check("名字右緣 ≤ 增益左緣", els.texts[1].x + els.texts[1].w <= Cells(els.buffs, 3)[3][1])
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
    check("隊伍的目標寬 92", pt.frame.w == 92)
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

print(("RaidStyle_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
