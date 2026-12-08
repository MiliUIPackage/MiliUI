------------------------------------------------------------
-- 隊伍框依職責排格（frame.roleSlots，Core/PartySelf.lua 的 PS.RoleSlots／PS.RoleMap／PS.HostKey）離線測試
-- （不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/RoleSlots_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. 緊密排（直線排法）：坦克 → 補師 → 輸出，同職責照基本順序，不存在的隊友排最後，格號 1～n 連續
--   2. 固定格（自由排列）：坦克 1、補師 2、輸出 3～5；沒有坦克時第 1 格空著；超額與不存在的塞剩下最小的空格
--   3. 任何組合下格號都不重複、都在 1～5
--   4. 包含自己／誰排第一只影響同職責之間的先後；目標條跟宿主同一格
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local Env = dofile(here .. "/env.lua")
local ns = Env.Load(here .. "/..", { want = { "PartySelf" } })
local PS = ns.PartySelf

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end

local ready = type(PS) == "table" and type(PS.RoleSlots) == "function" and type(PS.RoleMap) == "function"
check("載得到 RoleSlots／RoleMap", ready)
if not ready then
    print(("RoleSlots_test: %d passed, %d failed"):format(passed, failed))
    os.exit(1)
end

-- roles：{ party1 = "TANK", … }；沒列的隊友＝不存在。自己永遠在
local function Map(inc, first, roles, fixed)
    local count = 0
    for n = 1, 4 do if roles["party" .. n] then count = count + 1 end end
    return PS.RoleMap(inc, first, count,
        function(k) return roles[k] end,
        function(k) return k == "partyplayer" or roles[k] ~= nil end, fixed)
end
local function Str(m)
    local t = {}
    for _, k in ipairs({ "party1", "party2", "party3", "party4", "partyplayer" }) do
        t[#t + 1] = k .. "=" .. tostring(m[k])
    end
    return table.concat(t, " ")
end
local function Is(m, want)
    for k, v in pairs(want) do if m[k] ~= v then return false end end
    return true
end

-- 1. 緊密排
do
    local m = Map(false, true, { party1 = "DAMAGER", party2 = "HEALER", party3 = "TANK", party4 = "DAMAGER" }, false)
    check("緊密：坦補輸出輸出", Is(m, { party3 = 1, party2 = 2, party1 = 3, party4 = 4 }) and m.partyplayer == nil, Str(m))
    m = Map(true, true, { party1 = "DAMAGER", party2 = "HEALER", party3 = "TANK", party4 = "DAMAGER", partyplayer = "DAMAGER" }, false)
    check("緊密：自己排第一 ⇒ 輸出裡自己最前", Is(m, { party3 = 1, party2 = 2, partyplayer = 3, party1 = 4, party4 = 5 }), Str(m))
    m = Map(true, false, { party1 = "DAMAGER", party2 = "HEALER", party3 = "TANK", party4 = "DAMAGER", partyplayer = "DAMAGER" }, false)
    check("緊密：自己接最後 ⇒ 輸出裡自己最後", Is(m, { party3 = 1, party2 = 2, party1 = 3, party4 = 4, partyplayer = 5 }), Str(m))
    m = Map(true, false, { party1 = "DAMAGER", party2 = "HEALER", partyplayer = "TANK" }, false)
    check("緊密：三人，不存在的排最後", Is(m, { partyplayer = 1, party2 = 2, party1 = 3, party3 = 4, party4 = 5 }), Str(m))
    m = Map(false, true, { party1 = "NONE", party2 = "HEALER" }, false)
    check("緊密：沒指派當輸出", Is(m, { party2 = 1, party1 = 2, party3 = 3, party4 = 4 }), Str(m))
    m = Map(true, true, {}, false)
    check("緊密：單人，自己第 1 格", m.partyplayer == 1, Str(m))
end

-- 2. 固定格
do
    local m = Map(true, true, { party1 = "DAMAGER", party2 = "HEALER", party3 = "TANK", party4 = "DAMAGER", partyplayer = "DAMAGER" }, true)
    check("固定：標準五人", Is(m, { party3 = 1, party2 = 2, partyplayer = 3, party1 = 4, party4 = 5 }), Str(m))
    m = Map(true, true, { party1 = "DAMAGER", party2 = "HEALER", party3 = "DAMAGER", party4 = "DAMAGER", partyplayer = "DAMAGER" }, true)
    check("固定：沒有坦克 ⇒ 補師還是第 2 格、第四個輸出塞第 1 格",
          Is(m, { party2 = 2, partyplayer = 3, party1 = 4, party3 = 5, party4 = 1 }), Str(m))
    m = Map(true, true, { party1 = "HEALER", partyplayer = "DAMAGER" }, true)
    check("固定：兩人，坦克格空著（給不存在的框）", m.party1 == 2 and m.partyplayer == 3, Str(m))
    m = Map(true, true, { party1 = "HEALER", party2 = "HEALER", partyplayer = "TANK" }, true)
    check("固定：兩個補師，第二個塞輸出的空格", Is(m, { partyplayer = 1, party1 = 2, party2 = 3 }), Str(m))
    m = Map(false, true, { party1 = "TANK", party2 = "HEALER", party3 = "DAMAGER", party4 = "DAMAGER" }, true)
    check("固定：不含自己，四個框占四格", Is(m, { party1 = 1, party2 = 2, party3 = 3, party4 = 4 }), Str(m))
    m = Map(true, true, {}, true)
    check("固定：單人輸出在第 3 格", Map(true, true, { partyplayer = "DAMAGER" }, true).partyplayer == 3 and m.partyplayer == 3, Str(m))
end

-- 3. 窮舉：格號不重複、範圍內；緊密排的存在者占 1～k
do
    local R = { "TANK", "HEALER", "DAMAGER", "NONE", false }
    local bad, badCompact, n = 0, 0, 0
    for a = 1, 5 do for b = 1, 5 do for c = 1, 5 do for d = 1, 5 do for e = 1, 4 do
        local roles = { party1 = R[a] or nil, party2 = R[b] or nil, party3 = R[c] or nil, party4 = R[d] or nil, partyplayer = R[e] }
        for _, inc in ipairs({ true, false }) do for _, first in ipairs({ true, false }) do for _, fixed in ipairs({ true, false }) do
            n = n + 1
            local m = Map(inc, first, roles, fixed)
            local seen, cnt, exist, maxExist = {}, 0, 0, 0
            for k, v in pairs(m) do
                cnt = cnt + 1
                if type(v) ~= "number" or v < 1 or v > 5 or seen[v] then bad = bad + 1 end
                seen[v] = true
                if k == "partyplayer" or roles[k] then
                    exist = exist + 1
                    if v > maxExist then maxExist = v end
                end
            end
            if cnt ~= (inc and 5 or 4) then bad = bad + 1 end
            if not fixed and maxExist ~= exist then badCompact = badCompact + 1 end
        end end end
    end end end end end
    check(("窮舉 %d 組：格號不重複、在 1～5、每個框都有格"):format(n), bad == 0, bad)
    check("窮舉：緊密排時在場的人占前面連續的格", badCompact == 0, badCompact)
end

-- 4. 目標條跟宿主
check("HostKey：party3target → party3", PS.HostKey("party3target") == "party3")
check("HostKey：partyplayertarget → partyplayer", PS.HostKey("partyplayertarget") == "partyplayer")
check("HostKey：party2 → party2", PS.HostKey("party2") == "party2")

print(("RoleSlots_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
