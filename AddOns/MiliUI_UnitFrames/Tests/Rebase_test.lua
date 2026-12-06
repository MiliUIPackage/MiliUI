------------------------------------------------------------
-- 樣式基準與三方合併（Core/Styles/Rebase.lua）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/Rebase_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 「樣式改了數字」離線演不出來（程式只有現在這一版），所以反過來：拿現在的樣式當新版，
-- 把存檔與舊基準的某一格一起改成別的值＝「舊版樣式給的是那個值、玩家沒動過」，再看合併結果。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns, G = Env.Load(here .. "/..")
local Styles, DB = ns.Styles, ns.DB
local DeepCopy, Diff = Env.DeepCopy, Env.Diff

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function head(list)
    local out = {}
    for i = 1, math.min(#list, 5) do out[#out + 1] = list[i] end
    return table.concat(out, "；") .. (#list > 5 and ("…共 " .. #list .. " 筆") or "")
end

-- 一個剛套用完樣式的單位（照 ApplyMany 寫進存檔的樣子，保留欄位用預設值）
local function Applied(key, style, opts)
    local u = Styles.Build(key, style, opts)
    u.style, u.styleOpts = style, opts and DeepCopy(opts) or nil
    u.styleBase = Styles.Base(key, style, opts)
    return u
end

check("Rebase／Base 存在", type(Styles.Rebase) == "function" and type(Styles.Base) == "function")

------------------------------------------------------------
-- 1. 樣式沒改：每款樣式 × 每個單位 × 施法條選擇，對基準都不動任何值
------------------------------------------------------------
do
    local bad, n = {}, 0
    for _, s in ipairs(Styles.LIST) do
        for _, key in ipairs(Styles.UNITS) do
            for _, opts in ipairs({ false, { castbar = "separate" }, { castbar = "overlap" } }) do
                opts = opts or nil
                local u = Styles.Build(key, s.id, opts)
                if u then
                    n = n + 1
                    u.style, u.styleOpts = s.id, opts and DeepCopy(opts) or nil
                    -- 第一次：沒有基準 ⇒ 只建基準
                    local before = DeepCopy(u)
                    local rep = Styles.Rebase({ [key] = u })
                    local base = u.styleBase
                    u.styleBase = nil
                    if #Diff(before, u) > 0 or rep[key] or type(base) ~= "table" then bad[#bad + 1] = s.id .. "/" .. key .. " 首次" end
                    -- 第二次：有基準、樣式沒改 ⇒ 什麼都不動
                    u.styleBase = base
                    before = DeepCopy(u)
                    rep = Styles.Rebase({ [key] = u })
                    if #Diff(before, u) > 0 or rep[key] then bad[#bad + 1] = s.id .. "/" .. key .. " 再次" end
                end
            end
        end
    end
    check("樣式沒改時對基準是空操作（" .. n .. " 組）", #bad == 0 and n > 300, head(bad))
end

------------------------------------------------------------
-- 2. 樣式改了某一格
------------------------------------------------------------
do
    -- 沒動過 ⇒ 跟上
    local u = Applied("player", "slim")
    local newH = u.elements.hpbar.h
    u.elements.hpbar.h, u.styleBase.elements.hpbar.h = newH + 7, newH + 7
    local rep = Styles.Rebase({ player = u })
    check("沒動過的格子跟上新值", u.elements.hpbar.h == newH, u.elements.hpbar.h)
    check("回報改了 1 格", rep.player == 1, rep.player)
    check("基準換成新的", u.styleBase.elements.hpbar.h == newH)

    -- 玩家調過 ⇒ 不動，基準照樣換新
    u = Applied("player", "slim")
    u.styleBase.elements.hpbar.h = newH + 7
    u.elements.hpbar.h = newH + 3
    rep = Styles.Rebase({ player = u })
    check("玩家調過的格子不動", u.elements.hpbar.h == newH + 3, u.elements.hpbar.h)
    check("沒改就不回報", rep.player == nil)
    check("基準還是換成新的", u.styleBase.elements.hpbar.h == newH)

    -- 玩家剛好調成新值、樣式沒改的格子被玩家調過 ⇒ 都不動
    u = Applied("player", "slim")
    u.elements.hpbar.h = newH + 5
    local before = DeepCopy(u)
    Styles.Rebase({ player = u })
    check("樣式沒改、玩家調過：不動", #Diff(before, u) == 0)

    -- 保留清單的路徑：就算存檔等於「舊樣式的值」也不動（不在基準裡）
    u = Applied("player", "slim")
    check("基準不含保留清單的路徑", u.styleBase.frame.x == nil and u.styleBase.enabled == nil
        and u.styleBase.elements.hpbar.colorMethod == nil and u.styleBase.elements.classpower == nil)
    u.frame.x = 12345
    u.elements.hpbar.h, u.styleBase.elements.hpbar.h = newH + 7, newH + 7
    Styles.Rebase({ player = u })
    check("位置不被合併動到", u.frame.x == 12345)

    -- 樣式新給的鍵（舊基準與存檔都沒有）⇒ 補上；樣式拿掉的鍵 ⇒ 存檔還是原值才拿掉
    u = Applied("player", "slim")
    local hadBorder = u.elements.hpbar.border
    u.elements.hpbar.border, u.styleBase.elements.hpbar.border = nil, nil
    u.elements.hpbar.zzGone, u.styleBase.elements.hpbar.zzGone = 4, 4
    u.elements.mpbar.zzKept, u.styleBase.elements.mpbar.zzKept = 9, 4
    Styles.Rebase({ player = u })
    check("樣式新給的鍵補上", Styles.SameValue(u.elements.hpbar.border, hadBorder) and hadBorder ~= nil)
    check("樣式拿掉的鍵跟著拿掉", u.elements.hpbar.zzGone == nil)
    check("樣式拿掉、但玩家改過的鍵留著", u.elements.mpbar.zzKept == 9)

    -- 整張子表原封不動 ⇒ 整張換新（不是同一張表）
    u = Applied("player", "slim")
    local newPortrait = DeepCopy(u.elements.portrait)
    if type(newPortrait) == "table" then
        u.elements.portrait, u.styleBase.elements.portrait = false, false
        Styles.Rebase({ player = u })
        check("false → 表：沒動過就換成新表", type(u.elements.portrait) == "table" and #Diff(newPortrait, u.elements.portrait) == 0)
        check("換進來的表不跟基準共用", u.elements.portrait ~= u.styleBase.elements.portrait)
    end
end

------------------------------------------------------------
-- 3. 文字清單
------------------------------------------------------------
do
    local function Texts(u) return u.elements.hpbar.texts end
    local u = Applied("player", "slim")
    check("樣本的血條有文字", type(Texts(u)) == "table" and #Texts(u) >= 1)
    local newSize = Texts(u)[1].size

    -- 整串是樣式的原樣 ⇒ 整串換新
    Texts(u)[1].size, Texts(u.styleBase)[1].size = newSize + 4, newSize + 4
    Styles.Rebase({ player = u })
    check("文字整串沒動過：跟上", Texts(u)[1].size == newSize)

    -- 條數一樣、玩家改了別的欄位 ⇒ 逐欄合併：樣式改的那格跟上、玩家改的那格留著
    u = Applied("player", "slim")
    Texts(u)[1].size, Texts(u.styleBase)[1].size = newSize + 4, newSize + 4
    Texts(u)[1].pattern = "玩家自己打的"
    Styles.Rebase({ player = u })
    check("文字逐欄合併：樣式改的跟上", Texts(u)[1].size == newSize)
    check("文字逐欄合併：玩家改的留著", Texts(u)[1].pattern == "玩家自己打的")

    -- 玩家增刪過（條數不同）⇒ 整串不動
    u = Applied("player", "slim")
    Texts(u)[1].size, Texts(u.styleBase)[1].size = newSize + 4, newSize + 4
    Texts(u)[#Texts(u) + 1] = { pattern = "[name]", x = 0, y = 0 }
    local before = DeepCopy(Texts(u))
    Styles.Rebase({ player = u })
    check("文字條數被玩家改過：整串不動", #Diff(before, Texts(u)) == 0)
end

------------------------------------------------------------
-- 4. 邊界
------------------------------------------------------------
do
    -- 沒套過樣式的單位：不建基準、不動；殘留的基準清掉
    local d = DB.BuildDefaults().units
    local before = DeepCopy(d.player)
    d.target.styleBase = { junk = true }
    Styles.Rebase(d)
    check("沒有樣式：不動、不建基準", #Diff(before, d.player) == 0 and d.player.styleBase == nil)
    check("沒有樣式：殘留的基準清掉", d.target.styleBase == nil)

    -- 認不得的樣式 id、不是表的單位、不是表的 units：不拋錯
    local n = #ns.errors
    check("怪輸入不拋錯", pcall(Styles.Rebase, nil) and pcall(Styles.Rebase, { player = 5, target = { style = "nope" }, zz = {} }))
    check("怪輸入不記錯誤", #ns.errors == n)

    -- 基準壞掉（不是表）：當成沒有基準
    local u = Applied("player", "card")
    u.styleBase = "x"
    before = DeepCopy(u)
    Styles.Rebase({ player = u })
    local rebuilt = type(u.styleBase) == "table"
    before.styleBase, u.styleBase = nil, nil
    check("基準不是表：只重建基準", rebuilt and #Diff(before, u) == 0)

    -- 數字過存檔來回的尾數誤差不算改動
    u = Applied("player", "card")
    u.styleBase.elements.hpbar.h = u.styleBase.elements.hpbar.h + 1e-9
    before = DeepCopy(u.elements)
    local rep = Styles.Rebase({ player = u })
    check("尾數誤差不當成樣式改了", rep.player == nil and #Diff(before, u.elements) == 0)

    -- 全新安裝：BuildFresh 的單位帶著 style，第一次啟用建基準、值不動；補完預設值再對一次仍然不動
    local f = DB.BuildFresh().units
    check("全新安裝的單位自帶基準", type(f.player.styleBase) == "table")
    before = DeepCopy(f)
    rep = Styles.Rebase(f)
    check("全新安裝第一次：值不動", next(rep) == nil and #Diff(before, f) == 0, head(Diff(before, f)))
    DB.MergeDefaults(f, DB.BuildDefaults().units)
    before = DeepCopy(f)
    rep = Styles.Rebase(f)
    check("全新安裝第二次登入：值不動", next(rep) == nil and #Diff(before, f) == 0, head(Diff(before, f)))
end

------------------------------------------------------------
-- 5. 登入這條路（DB.Init → DB.Activate）：基準在補預設值之前建好，再啟用一次什麼都不動
------------------------------------------------------------
do
    G.MiliUI_UnitFrames_DB = {}
    local n = #ns.errors
    local ok, err = pcall(DB.Init)
    check("全新存檔登入不拋錯", ok and #ns.errors == n, err)
    local units = ok and ns.db and ns.db.units or {}
    local missing = {}
    for _, key in ipairs(Styles.UNITS) do
        if type(units[key]) == "table" and type(units[key].styleBase) ~= "table" then missing[#missing + 1] = key end
    end
    check("每個樣式管的單位都有基準", #missing == 0 and type(units.player) == "table", head(missing))
    local before = DeepCopy(units)
    DB.Activate(ns.profileName)
    check("再啟用一次：值不動", #Diff(before, ns.db.units) == 0, head(Diff(before, ns.db.units)))
    check("再啟用一次：沒有單位被合併", next(Styles.lastRebase) == nil)
end

------------------------------------------------------------
-- 6. 版本簽章（Styles.RebaseProfile）：版本沒變就跳過
------------------------------------------------------------
do
    local function Profile()
        local u = Applied("player", "slim")
        local h = u.elements.hpbar.h
        u.elements.hpbar.h, u.styleBase.elements.hpbar.h = h + 7, h + 7     -- 「樣式改過這格、玩家沒動」
        return { global = {}, units = { player = u } }, h
    end
    ns.VERSION = "1.0"
    local p, h = Profile()
    check("沒有簽章：會對", Styles.RebaseProfile(p) ~= nil and p.units.player.elements.hpbar.h == h)
    check("對完記下簽章", type(p.styleSig) == "string" and Styles.lastRebaseSkipped == false)

    p = Profile()
    p.styleSig = select(2, pcall(function() local q = Profile() Styles.RebaseProfile(q) return q.styleSig end))
    check("簽章沒變：跳過、不動值", Styles.RebaseProfile(p) == nil and p.units.player.elements.hpbar.h == h + 7
        and Styles.lastRebaseSkipped == true)
    check("強制：照對", Styles.RebaseProfile(p, true) ~= nil and p.units.player.elements.hpbar.h == h)

    p = Profile()
    Styles.RebaseProfile(p)
    p.units.player.elements.hpbar.h, p.units.player.styleBase.elements.hpbar.h = h + 7, h + 7
    ns.VERSION = "1.1"
    check("版本號變了：會對", Styles.RebaseProfile(p) ~= nil and p.units.player.elements.hpbar.h == h)

    -- 簽章沒變但有單位少了基準 ⇒ 照對（補基準）
    p.units.target = Styles.Build("target", "card")
    p.units.target.style = "card"
    check("少了基準的單位：不管簽章照對", Styles.RebaseProfile(p) ~= nil and type(p.units.target.styleBase) == "table")
    check("怪輸入不拋錯", pcall(Styles.RebaseProfile, nil) and pcall(Styles.RebaseProfile, { units = 3 }))
end

------------------------------------------------------------
-- v42：已套樣式的舊存檔（基準裡還沒有重要減益／減傷）第一次啟用時，新元件照那款樣式擺好
-- （DB.Activate 的順序：遷移 → Rebase → MergeDefaults；這裡照同一個順序演）
------------------------------------------------------------
do
    local bad = {}
    for _, s in ipairs(Styles.LIST) do
        for _, opts in ipairs({ false, { castbar = "separate" } }) do
            opts = opts or nil
            local u = Applied("party", s.id, opts)
            -- 演成「v41 的存檔」：單位表與基準都沒有這兩個元件
            u.elements.important, u.elements.defensives = nil, nil
            u.styleBase.elements.important, u.styleBase.elements.defensives = nil, nil
            local p = { global = {}, units = { party = u } }
            Styles.Rebase(p.units)
            local d = DB.BuildDefaults()
            DB.MergeDefaults(p, { global = d.global, units = d.units })
            local want = Styles.Build("party", s.id, opts).elements
            local got = p.units.party.elements
            for _, name in ipairs({ "important", "defensives" }) do
                -- 開關是保留欄位：樣式強制帶的值（團隊風格的減傷 ＝ 開）只在「套用樣式」時寫，Rebase 不跟（使用者指定不遷移）
                want[name].enabled = got[name] and got[name].enabled
                local diff = Diff(want[name], got[name])
                if #diff > 0 then bad[#bad + 1] = s.id .. "/" .. name .. " " .. head(diff) end
            end
            if not (got.important and got.important.enabled == true) then bad[#bad + 1] = s.id .. " 重要減益沒開" end
            if not (u.styleBase.elements.important and u.styleBase.elements.important.enabled == nil) then
                bad[#bad + 1] = s.id .. " 基準沒補上（或把保留欄位收進基準）"
            end
        end
    end
    check("v42 套過樣式的舊存檔：重要減益／減傷照樣式就位", #bad == 0, head(bad))

    -- 遷移先寫了 important.enabled = false（減益列動過的存檔）：其餘的格子仍要照樣式擺，開關留著關
    do
        local u = Applied("party", "slim")
        u.elements.important = { enabled = false }
        u.elements.defensives = nil
        u.styleBase.elements.important, u.styleBase.elements.defensives = nil, nil
        local p = { global = {}, units = { party = u } }
        Styles.Rebase(p.units)
        local d = DB.BuildDefaults()
        DB.MergeDefaults(p, { global = d.global, units = d.units })
        local want = Styles.Build("party", "slim").elements.important
        local got = p.units.party.elements.important
        check("v42 只寫了開關的重要減益：位置照樣式、開關留著關",
            got.enabled == false and got.x == want.x and got.y == want.y and got.w == want.w and got.growth == want.growth)
    end

    -- 玩家在 v42 之後挪過重要減益：下一次樣式改數字時照樣不動他挪過的
    local u = Applied("party", "slim")
    u.elements.important.x = 37
    u.styleBase.elements.important.y = u.styleBase.elements.important.y + 5     -- 「舊版樣式的 y 不一樣、玩家沒動 y」
    u.elements.important.y = u.styleBase.elements.important.y
    Styles.Rebase({ party = u })
    local now = Styles.Build("party", "slim").elements.important
    check("重要減益：玩家挪過的 x 不動、沒動的 y 跟上樣式", u.elements.important.x == 37 and u.elements.important.y == now.y)
end

print(("Rebase_test: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
