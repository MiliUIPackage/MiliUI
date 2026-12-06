------------------------------------------------------------
-- 隊伍包含自己：每一格排第幾（Core/PartySelf.lua 的 PS.StackIndex）的離線測試（不進 TOC，遊戲不會載入）
--
--   lua AddOns/MiliUI_UnitFrames/Tests/PartySelf_test.lua
--   （.claude/scripts/run_tests.sh 會一起跑）
--
-- 守的是：
--   1. 包含自己（開／關）× 自己排第一（開／關）× 現有隊友 0～4 人：隊友四格與自己那格各排第幾
--   2. 隊伍的目標條跟它的宿主同一格（partyNtarget 照 partyN、自己的目標條照自己）——不錨定時的位移靠它
--   3. 畫面上的第一格恰好只有一個「會顯示」的框（只有它能拖，編輯模式／預覽的規則）
--   4. 會顯示的框之間不撞格（自己接在最後一位現有隊友後面，不會跟某個現有隊友疊在同一格）
--   5. 怪輸入（人數超出範圍、不是隊伍的框鍵）不出錯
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

check("載得到 PartySelf", type(PS) == "table" and type(PS.StackIndex) == "function")
if type(PS) ~= "table" or type(PS.StackIndex) ~= "function" then
    print(("PartySelf_test: %d passed, %d failed"):format(passed, failed))
    os.exit(1)
end

local SI = PS.StackIndex

-- 期望值：照規格直接寫，不從實作推
local function Expect(isSelf, n, inc, first, count)
    if not inc then
        if isSelf then return nil end
        return n
    end
    if first then
        if isSelf then return 1 end
        return n + 1
    end
    if isSelf then return count + 1 end
    return n
end

------------------------------------------------------------
-- 1＋2. 全組合：宿主與目標條
------------------------------------------------------------
for _, inc in ipairs({ false, true }) do
    for _, first in ipairs({ false, true }) do
        for count = 0, 4 do
            local tag = ("inc=%s first=%s 隊友=%d"):format(tostring(inc), tostring(first), count)
            for n = 1, 4 do
                local want = Expect(false, n, inc, first, count)
                local got = SI("party" .. n, inc, first, count)
                check(tag .. " party" .. n, got == want, ("got %s want %s"):format(tostring(got), tostring(want)))
                local gotT = SI("party" .. n .. "target", inc, first, count)
                check(tag .. " party" .. n .. "target 跟宿主同一格", gotT == got,
                      ("got %s host %s"):format(tostring(gotT), tostring(got)))
            end
            local wantMe = Expect(true, nil, inc, first, count)
            local me = SI("partyplayer", inc, first, count)
            check(tag .. " 自己", me == wantMe, ("got %s want %s"):format(tostring(me), tostring(wantMe)))
            local meT = SI("partyplayertarget", inc, first, count)
            check(tag .. " 自己的目標條跟自己同一格", meT == me, ("got %s self %s"):format(tostring(meT), tostring(me)))

            ------------------------------------------------------------
            -- 3＋4. 會顯示的框：現有隊友 party1..count，加上自己（包含自己時）
            ------------------------------------------------------------
            local used, ones = {}, 0
            local clash = false
            local function take(idx)
                if idx == nil then return end
                if used[idx] then clash = true end
                used[idx] = true
                if idx == 1 then ones = ones + 1 end
            end
            for n = 1, count do take(SI("party" .. n, inc, first, count)) end
            if inc then take(me) end
            local shown = count + (inc and 1 or 0)
            check(tag .. " 顯示中的框不撞格", not clash)
            if shown > 0 then
                check(tag .. " 第一格恰好一個", ones == 1, ones)
                -- 顯示中的框剛好佔滿 1..shown（中間不留空格）
                local full = true
                for i = 1, shown do if not used[i] then full = false end end
                check(tag .. " 格子連續 1.." .. shown, full)
            end
        end
    end
end

------------------------------------------------------------
-- 具體幾個看得懂的例子（跟設定頁說明對得上）
------------------------------------------------------------
check("自己排第一：party1 在第 2 格", SI("party1", true, true, 4) == 2)
check("自己排第一：自己在第 1 格", SI("partyplayer", true, true, 4) == 1)
check("自己接在後面、兩名隊友：自己在第 3 格", SI("partyplayer", true, false, 2) == 3)
check("自己接在後面、單人：自己在第 1 格", SI("partyplayer", true, false, 0) == 1)
check("沒勾包含自己：自己不顯示", SI("partyplayer", false, true, 4) == nil)
check("沒勾包含自己：party3 在第 3 格（跟以前一樣）", SI("party3", false, false, 4) == 3)

------------------------------------------------------------
-- 5. 怪輸入
------------------------------------------------------------
check("人數超過 4 夾成 4", SI("partyplayer", true, false, 9) == 5)
check("人數負數夾成 0", SI("partyplayer", true, false, -3) == 1)
check("人數不是數字當 0", SI("partyplayer", true, false, nil) == 1)
check("不是隊伍的框鍵回 nil", SI("boss1", true, true, 4) == nil and SI("player", true, true, 4) == nil)
check("框鍵 nil 不出錯", SI(nil, true, true, 4) == nil)

print(("PartySelf_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
