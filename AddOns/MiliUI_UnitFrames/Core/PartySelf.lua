------------------------------------------------------------
-- 隊伍框包含自己（frame.includeSelf／selfFirst／selfWhenSolo，只有隊伍框有這三個鍵）
--
-- 開了 includeSelf，隊伍多一格畫玩家自己（框鍵 partyplayer，見 Core/Init.lua 的 ns.SELF_TOKEN）；
-- 隊伍的目標啟用時，自己那格也有一條目標條（partyplayertarget，畫 target，設定共用 partytarget 那一份）。
--
-- 排第幾格（uf.stackIndex，版面用）由下面的純函式決定：
--   includeSelf 關      partyN → N，自己不顯示
--   selfFirst 開        自己 → 1，partyN → N＋1
--   selfFirst 關        partyN → N，自己 → 現有隊友人數＋1（接在最後一位**現有**隊友後面）
-- 隊伍的目標條跟它的宿主同一格（partyNtarget 照 partyN、自己的目標條照自己）：不錨定時才用得到，
-- 錨定時是「貼在宿主身上」，配對走 uf.tokenIndex（token 裡的數字），跟 stackIndex 無關。
--
-- ⚠ 純函式（PS.StackIndex）不碰魔獸 API：離線測試 Tests/PartySelf_test.lua 直接跑這支。
-- 執行期那半（數人頭、重排）只在事件與設定套用時跑，見檔案下半。
------------------------------------------------------------
local _, ns = ...

local PS = {}
ns.PartySelf = PS

-- 框鍵 → （是不是自己那格, token 裡的數字）；認不得的回 nil
local function Parse(frameKey)
    if frameKey == "partyplayer" or frameKey == "partyplayertarget" then return true, nil end
    local n = type(frameKey) == "string" and tonumber(frameKey:match("^party(%d)")) or nil
    if n then return false, n end
    return nil
end

-- 純函式：這一格排第幾。memberCount ＝ 現有隊友人數（不含自己，0～4，超出範圍會夾住）。
-- 回 nil ＝ 這一格不顯示（includeSelf 關時的自己那格）或框鍵不屬於隊伍
function PS.StackIndex(frameKey, includeSelf, selfFirst, memberCount)
    local isSelf, n = Parse(frameKey)
    if isSelf == nil then return nil end
    local count = math.max(0, math.min(4, math.floor(tonumber(memberCount) or 0)))
    if not includeSelf then
        if isSelf then return nil end
        return n
    end
    if selfFirst then
        if isSelf then return 1 end
        return n + 1
    end
    if isSelf then return count + 1 end
    return n
end

------------------------------------------------------------
-- 執行期
------------------------------------------------------------
-- 隊伍框的 frame 設定（自己那格的三個開關都放在這份，目標條也看它）
local function PartyFrameDB()
    local udb = ns.GetUnitDB and ns.GetUnitDB("party")
    return udb, type(udb) == "table" and udb.frame or nil
end

-- 自己那格現在該不該存在：隊伍框啟用、勾了「包含自己」；目標條另外要隊伍的目標啟用
-- （那一半由呼叫端 ns.FrameWanted 先看 partytarget 自己的 enabled）
function PS.On()
    local udb, fdb = PartyFrameDB()
    return (udb and udb.enabled and fdb and fdb.includeSelf == true) and true or false
end

-- 單人時也顯示自己那格（Core/Visibility.lua 的 DriverSpec 看這個）
function PS.WhenSolo()
    local _, fdb = PartyFrameDB()
    return (fdb and fdb.selfWhenSolo == true) and true or false
end

-- 現有隊友人數（不含自己）。單人 0；團隊裡是自己那個小隊的人數（隊伍框在團隊裡本來就藏著）
function PS.MemberCount()
    local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if ns.IsSecret and ns.IsSecret(n) then n = 0 end
    return math.max(0, math.min(4, tonumber(n) or 0))
end

-- 真實框這一格排第幾（預覽孿生不走這裡，人數固定是四個假隊友，見 Options/Preview.lua）
function PS.IndexFor(frameKey)
    local _, fdb = PartyFrameDB()
    local inc = fdb and fdb.includeSelf == true
    local first = not (fdb and fdb.selfFirst == false)
    local idx = PS.StackIndex(frameKey, inc, first, PS.MemberCount())
    if idx == nil and (frameKey == "partyplayer" or frameKey == "partyplayertarget") then
        idx = 1        -- 關著的自己那格不會顯示，排在哪都一樣；給個數字免得版面算式吃到 nil
    end
    return idx
end

-- 會受排列影響的框鍵（隊伍四格＋自己、隊伍的目標四格＋自己的目標條）
local LAYOUT_KEYS = {
    "party1", "party2", "party3", "party4", "partyplayer",
    "party1target", "party2target", "party3target", "party4target", "partyplayertarget",
}

-- 重算每一格排第幾；變了的重新定位。force ＝ 沒變也重新定位（設定套用後一律重排）。
-- ⚠ 單位框是保護框，戰鬥中 SetPoint 被擋（ns.ApplyFramePosition 自己會早退）⇒ 戰鬥中只改欄位、
--   掛 ns.needReposition，脫戰由 Units.lua 的 RepositionAll 整組重套（它讀的就是新的 stackIndex）。
--   stackIndex 在戰鬥中先變、位置脫戰才跟上：期間讀 stackIndex 的只有預覽／編輯模式（戰鬥中不會開著動）
--   與 ns.ApplyFramePosition 本身，不會有東西照新值又照舊位置算出矛盾。
function PS.Restack(force)
    local moved = false
    for _, key in ipairs(LAYOUT_KEYS) do
        local uf = ns.frames[key]
        if uf then
            local idx = PS.IndexFor(key)
            if idx and idx ~= uf.stackIndex then
                uf.stackIndex = idx
                moved = true
                if not InCombatLockdown() then ns.ApplyFramePosition(uf) end
            elseif force and not InCombatLockdown() then
                ns.ApplyFramePosition(uf)
            end
        end
    end
    if moved and InCombatLockdown() then ns.needReposition = true end
end

-- 名單人數變了：只有「自己接在最後一位後面」會跟著人數動，其他排法 Restack 算完沒有變化、不碰任何框。
-- 自己那格沒生出來（沒勾包含自己、隊伍框沒啟用）就整段跳過，不讀任何 API。
ns.Events.Register("GROUP_ROSTER_UPDATE", "party_self_restack", function()
    if ns.frames.partyplayer then PS.Restack(false) end
end)
