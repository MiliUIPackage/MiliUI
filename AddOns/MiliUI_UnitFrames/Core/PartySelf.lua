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
-- 依職責排格（frame.roleSlots，只有隊伍框有這個鍵）
--
-- 上面那套（包含自己／誰排第一）算出來的是「基本順序」；開了 roleSlots 再照職責重排一次：
--   直線排法（沒開自由排列）  緊密排：坦克 → 補師 → 輸出，同職責照基本順序；不存在的隊友排最後（藏著的框不占前面的格）
--   自由排列（frame.freeLayout） 固定格：第 1 格＝坦克、第 2 格＝補師、第 3～5 格＝輸出。沒有坦克時第 1 格就空著——
--                              玩家是照「坦克在這裡、補師在那裡」擺的，補師不能因為少一個坦克就跑去坦克的位置。
--                              同職責超過格數的（兩個補師、四個輸出）與不存在的隊友，照順序塞進剩下最小的空格
-- 職責讀不到、沒指派（NONE）一律當輸出。
--
-- ⚠ 純函式：members ＝ 照基本順序排好的 { key, role, exists }，回 [key] = 第幾格（1～5，不重複）
------------------------------------------------------------
local ROLE_RANK = { TANK = 1, HEALER = 2 }
local ROLE_SLOT_MAX = 5

function PS.RoleSlots(members, fixed)
    local out = {}
    if not fixed then
        local list = {}
        for i, m in ipairs(members) do
            list[i] = { key = m.key, i = i, rank = m.exists and (ROLE_RANK[m.role] or 3) or 4 }
        end
        table.sort(list, function(x, y)
            if x.rank ~= y.rank then return x.rank < y.rank end
            return x.i < y.i
        end)
        for idx, e in ipairs(list) do out[e.key] = idx end
        return out
    end
    local taken, rest = {}, {}
    for _, m in ipairs(members) do
        local slot
        if m.exists then
            if m.role == "TANK" then
                if not taken[1] then slot = 1 end
            elseif m.role == "HEALER" then
                if not taken[2] then slot = 2 end
            else
                for sidx = 3, ROLE_SLOT_MAX do
                    if not taken[sidx] then slot = sidx break end
                end
            end
        end
        if slot then
            taken[slot] = true
            out[m.key] = slot
        else
            rest[#rest + 1] = m
        end
    end
    -- 沒搶到自己那種格的：存在的先挑、不存在的後挑，各拿剩下最小的空格
    for pass = 1, 2 do
        for _, m in ipairs(rest) do
            if (m.exists and true or false) == (pass == 1) then
                for sidx = 1, ROLE_SLOT_MAX do
                    if not taken[sidx] then
                        taken[sidx] = true
                        out[m.key] = sidx
                        break
                    end
                end
            end
        end
    end
    return out
end

-- 純函式：照設定與名單算出每個宿主框（party1-4、partyplayer）排第幾格。
-- roleOf(key)／existsOf(key)：呼叫端給（真實框問暴雪、預覽給假資料）。回 [key] = 第幾格
local HOST_KEYS = { "party1", "party2", "party3", "party4", "partyplayer" }
function PS.RoleMap(includeSelf, selfFirst, memberCount, roleOf, existsOf, fixed)
    local members = {}
    for ord, key in ipairs(HOST_KEYS) do
        local base = PS.StackIndex(key, includeSelf, selfFirst, memberCount)
        if base then
            members[#members + 1] = { key = key, base = base, ord = ord, role = roleOf(key),
                                      exists = existsOf(key) and true or false }
        end
    end
    -- 基本順序會撞格（自己接在最後＝人數＋1，跟那一格不存在的隊友同號）：存在的排前面
    table.sort(members, function(x, y)
        if x.base ~= y.base then return x.base < y.base end
        if x.exists ~= y.exists then return x.exists end
        return x.ord < y.ord
    end)
    return PS.RoleSlots(members, fixed)
end

-- 框鍵 → 它跟著哪個宿主框排（目標條跟宿主同一格）
function PS.HostKey(frameKey)
    if frameKey == "partyplayertarget" then return "partyplayer" end
    return type(frameKey) == "string" and (frameKey:match("^(party%d)target$") or frameKey) or frameKey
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

-- 依職責排格開著嗎（隊伍框啟用與否不看：關著的隊伍框沒有框可排）
function PS.RoleOn()
    local _, fdb = PartyFrameDB()
    return (fdb and fdb.roleSlots == true) and true or false
end

-- 宿主框現在的職責。隊友依定義不是身分受限的單位，正常是明文；讀不到（秘密字串不能拿來比）就當沒有。
-- 自己沒被指派職責時（單人、手組隊伍沒設）照目前專精
local HOST_UNIT = { party1 = "party1", party2 = "party2", party3 = "party3", party4 = "party4", partyplayer = "player" }
local function RoleOfHost(key)
    local unit = HOST_UNIT[key]
    if not unit then return nil end
    local r = UnitGroupRolesAssigned and ns.Desecret(UnitGroupRolesAssigned(unit), nil) or nil
    if (r == nil or r == "NONE") and unit == "player" then
        local spec = GetSpecialization and GetSpecialization()
        local sr = spec and GetSpecializationRole and GetSpecializationRole(spec) or nil
        sr = ns.Desecret(sr, nil)
        if type(sr) == "string" then r = sr end
    end
    return r
end
local function HostExists(key)
    if key == "partyplayer" then return true end
    local unit = HOST_UNIT[key]
    return (unit and UnitExists(unit)) and true or false
end

-- 現在的職責排格表（沒開回 nil）。PS.Restack 一輪算一次傳給 IndexFor，不必每個框重問一遍
function PS.CurrentRoleMap()
    local _, fdb = PartyFrameDB()
    if not (fdb and fdb.roleSlots == true) then return nil end
    local inc = fdb.includeSelf == true
    local first = fdb.selfFirst ~= false
    return PS.RoleMap(inc, first, PS.MemberCount(), RoleOfHost, HostExists, fdb.freeLayout == true)
end

-- 真實框這一格排第幾（預覽孿生不走這裡，人數固定是四個假隊友，見 Options/Preview.lua）。
-- roleMap（可省）：PS.CurrentRoleMap 的結果，呼叫端已經算好就傳進來
function PS.IndexFor(frameKey, roleMap)
    local _, fdb = PartyFrameDB()
    local inc = fdb and fdb.includeSelf == true
    local first = not (fdb and fdb.selfFirst == false)
    local idx
    if fdb and fdb.roleSlots == true then
        roleMap = roleMap or PS.CurrentRoleMap()
        idx = roleMap and roleMap[PS.HostKey(frameKey)] or nil
    else
        idx = PS.StackIndex(frameKey, inc, first, PS.MemberCount())
    end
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
--   「自己接在最後」時戰鬥中真的把框搬過去的是下面的安全狀態框（PS.SyncSlotDriver）；兩邊用同一支
--   ns.FramePlacement 算位置，脫戰重套時位置相同、不會跳。其餘情況照舊脫戰才歸位。
--   stackIndex 在戰鬥中先變：期間讀 stackIndex 的只有預覽／編輯模式（戰鬥中不會開著動）
--   與 ns.ApplyFramePosition 本身，不會有東西照新值又照舊位置算出矛盾。
function PS.Restack(force)
    local moved = false
    local roleMap = PS.CurrentRoleMap()
    for _, key in ipairs(LAYOUT_KEYS) do
        local uf = ns.frames[key]
        if uf then
            local idx = PS.IndexFor(key, roleMap)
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
-- 戰鬥中真正把框搬過去的是下面的安全狀態框（這裡在戰鬥中只改 stackIndex 欄位）
-- 依職責排格：換人、換職責都發 GROUP_ROSTER_UPDATE（同 Elements/Icons.lua 的職責圖示）；自己單人時職責照專精 ⇒ 另聽換專精。
-- 戰鬥中一樣只改欄位、脫戰才歸位（職責在戰鬥中不會變，會碰到的只有戰鬥中有人進出隊伍）
ns.Events.Register("GROUP_ROSTER_UPDATE", "party_self_restack", function()
    if ns.frames.partyplayer or PS.RoleOn() then PS.Restack(false) end
end)
ns.Events.Register("PLAYER_SPECIALIZATION_CHANGED", "party_role_restack", function()
    if PS.RoleOn() then PS.Restack(false) end
end)

------------------------------------------------------------
-- 「自己接在最後」戰鬥中即時歸位（安全狀態框）
--
-- 戰鬥中一般 Lua 不能 SetPoint 保護框（PS.Restack 只能改欄位、等脫戰），所以交給暴雪的安全端：
--   * 一顆我們自己建的 SecureHandlerStateTemplate，RegisterStateDriver 掛「現有隊友人數」
--     （SLOT_DRIVER；跟 PS.MemberCount 同一個意思：團隊裡 partyN 是自己那個小隊的人，隊伍框在團隊裡本來就整組藏著）。
--   * 人數 0～4 各自的位置由一般 Lua 在**戰鬥外**預先算好、SetAttribute 存在它身上（PS.SlotTable，
--     用的是 ns.ApplyFramePosition 同一支 ns.FramePlacement ⇒ 兩條路算出來的位置逐位元相同，脫戰不會跳）。
--   * 人數一變暴雪就叫 _onstate-partycount（SLOT_SNIPPET），snippet 只讀屬性、照表 SetPoint。
-- 搬的是自己那格；自己的目標條錨在自己那格上時跟著走、不另外搬，不錨定（或錨在別處、位置隨格數變）時一起搬。
-- 隊友四格與它們的目標條格數不隨人數變，不處理。預覽孿生與編輯模式不走這條路。
--
-- restricted 環境的依據（Gethe/wow-ui-source，Blizzard_RestrictedAddOnEnvironment）：
--   * RestrictedFrames.lua 的 HANDLE:SetPoint：relativeTo 收 frame handle（**必須是保護框**，我們的單位框都是
--     SecureUnitButton）、nil／"$screen"、"$cursor"、"$parent"（＝框現在的父層）；ClearAllPoints／SetPoint 對保護框戰鬥中可用。
--     不錨定時貼 "$parent"：單位框的父層是顯示閘（Core/Visibility.lua，SetAllPoints 鋪滿 UIParent、縮放 1），
--     它的 BOTTOMLEFT 就是 ns.ApplyFramePosition 貼的 UIParent BOTTOMLEFT；UIParent 不是保護框，戰鬥中不能當 handle。
--   * SecureStateDriver.lua：值跟屬性現值**不同**才 SetAttribute（同值重推是空操作）、數字字串會 tonumber
--     （newstate 是數字 0～4）；每 0.2 秒解析一次，GROUP_ROSTER_UPDATE 等事件會把計時歸零。
--   * SecureHandlers.lua：state- 屬性變了就跑 "_onstate-" .. stateid，參數 self, stateid, newstate。
--
-- 只在需要時才掛 state driver（隊伍框啟用、包含自己、自己排最後、自己那格生出來了）；用不到就解除。
-- 對安全框與 state driver 的每一個呼叫都在 PS.SyncSlotDriver 裡、戰鬥中只記帳（脫戰補做）。
------------------------------------------------------------
local SLOT_STATE = "partycount"
local SLOT_DRIVER = "[@party4,exists] 4; [@party3,exists] 3; [@party2,exists] 2; [@party1,exists] 1; 0"
-- 屬性：frameref-slot1／slot2 ＝ 要搬的框（自己那格／自己的目標條）
--       m<k>-<n> ＝ "s"（BOTTOMLEFT 貼父層 BOTTOMLEFT）或 "h"（貼宿主）；沒有＝這個人數不搬（脫戰才歸位）
--       x<k>-<n>／y<k>-<n> 位移；"h" 另有 p<k>-<n>／r<k>-<n>（自己的點／宿主的點）與 frameref-h<k>-<n>（宿主）
-- ⚠ 先確認宿主拿得到才 ClearAllPoints：handle 給 nil 會被當成 "$screen"，框就飛到螢幕角落
local SLOT_SNIPPET = [=[
    if newstate == nil then return end
    for k = 1, 2 do
        local f = self:GetFrameRef("slot" .. k)
        local key = k .. "-" .. newstate
        local m = self:GetAttribute("m" .. key)
        if f and m then
            local x, y = self:GetAttribute("x" .. key), self:GetAttribute("y" .. key)
            if m == "h" then
                local h = self:GetFrameRef("h" .. key)
                if h then
                    f:ClearAllPoints()
                    f:SetPoint(self:GetAttribute("p" .. key), h, self:GetAttribute("r" .. key), x, y)
                end
            elseif m == "s" then
                f:ClearAllPoints()
                f:SetPoint("BOTTOMLEFT", "$parent", "BOTTOMLEFT", x, y)
            end
        end
    end
]=]
PS.SLOT_DRIVER, PS.SLOT_SNIPPET = SLOT_DRIVER, SLOT_SNIPPET      -- 離線測試看得到

-- 純計算（魔獸 API 只經過 ns.FramePlacement 與 uf 本身）：「自己接在最後」時，現有隊友 0～4 人
-- 這個框（frameKey ＝ partyplayer 或 partyplayertarget）各要貼在哪。
-- 回 { [0..4] = { mode = "s", x, y } 或 { mode = "h", point, host, relPoint, x, y } }。
-- isLoop(uf, host)：錨成一圈時回 true（一般 Lua 那條路的 pcall 會失敗退回畫面座標，順序相依、snippet 表達不了）⇒ 整張回 nil。
-- ⚠ 錨定的位移照 uf 現在的 GetScale（同 ns.FramePlacement）⇒ 要在 ns.ApplyFramePosition 套過這個框之後算
function PS.SlotTable(uf, frameKey, isLoop)
    local t = {}
    for c = 0, 4 do
        local pl = ns.FramePlacement(uf, PS.StackIndex(frameKey, true, false, c))
        if pl.host then
            if isLoop and isLoop(uf, pl.host) then return nil end
            t[c] = { mode = "h", point = pl.point, host = pl.host, relPoint = pl.relPoint, x = pl.hx, y = pl.hy }
        else
            t[c] = { mode = "s", x = pl.sx, y = pl.sy }
        end
    end
    return t
end

local slotDriver            -- 安全狀態框（第一次需要時才建，frame 刪不掉）
local slotDriverOn = false  -- state driver 掛著沒有
local slotSyncQueued, slotSyncPending = false, false

-- 需要嗎：隊伍框啟用、包含自己、自己排最後（selfFirst 明寫 false；nil 照 PS.IndexFor 算「排第一」）、自己那格生出來了
local function SlotDriverWanted()
    if not ns.frames.partyplayer then return false end
    local udb, fdb = PartyFrameDB()
    -- 依職責排格時自己那格排第幾不再只看人數（座標表是照人數預先算的）⇒ 不掛，退回脫戰才歸位
    if fdb and fdb.roleSlots == true then return false end
    return (udb and udb.enabled and fdb and fdb.includeSelf == true and fdb.selfFirst == false) and true or false
end

-- 宿主沿錨定鏈往上走會不會繞回 uf（照設定走 ns.AnchorHost，不讀框的即時錨點）；走不完也當成會
local function Loops(uf, host)
    local h = host
    for _ = 1, 12 do
        if h == nil then return false end
        if h == uf then return true end
        local a = h.db and h.db.frame and h.db.frame.anchor
        h = ns.AnchorHost(h, a)
    end
    return true
end

-- 一個框的座標表，表達不了（錨成一圈、宿主不是保護框、父層不是顯示閘）回 nil
local function BuildSlot(uf, frameKey)
    local t = PS.SlotTable(uf, frameKey, Loops)
    if not t then return nil end
    for c = 0, 4 do
        local e = t[c]
        if e.mode == "h" then
            if not (e.host.IsProtected and e.host:IsProtected()) then return nil end
        elseif not (uf.visGate and uf:GetParent() == uf.visGate) then
            return nil
        end
    end
    return t
end

-- 錨在自己那格上（五種人數都是）＝ 跟著自己那格走，不必另外搬
local function FollowsSelf(t, me)
    for c = 0, 4 do
        if t[c].mode ~= "h" or t[c].host ~= me then return false end
    end
    return true
end

-- 純函式：第 k 個要搬的框（uf，座標表 t）要寫進狀態框的屬性（SLOT_SNIPPET 讀的那幾個名字）。
-- 回 attrs[名字] ＝ 值、refs[標籤] ＝ 框；值是 false ＝ 清掉（Lua 表存不了 nil）。uf 或 t 是 nil ＝ 這一格整個清掉
function PS.SlotAttributes(k, uf, t)
    local attrs, refs = {}, {}
    refs["slot" .. k] = (uf and t) and uf or false
    for c = 0, 4 do
        local key = k .. "-" .. c
        local e = t and t[c]
        local hostMode = (e and e.mode == "h") and true or false
        attrs["m" .. key] = e and e.mode or false
        attrs["x" .. key] = e and e.x or false
        attrs["y" .. key] = e and e.y or false
        attrs["p" .. key] = hostMode and e.point or false
        attrs["r" .. key] = hostMode and e.relPoint or false
        refs["h" .. key] = hostMode and e.host or false
    end
    return attrs, refs
end

local function WriteSlot(k, uf, t)
    local d = slotDriver
    local attrs, refs = PS.SlotAttributes(k, uf, t)
    for name, v in pairs(attrs) do
        if v == false then d:SetAttribute(name, nil) else d:SetAttribute(name, v) end
    end
    for label, f in pairs(refs) do
        if f then d:SetFrameRef(label, f) else d:SetAttribute("frameref-" .. label, nil) end
    end
end

-- 重寫座標表、決定掛不掛 state driver。只在戰鬥外動手；戰鬥中記帳，脫戰補做
function PS.SyncSlotDriver()
    if InCombatLockdown() then
        slotSyncPending = true
        return
    end
    slotSyncPending = false
    local me = ns.frames.partyplayer
    local t1 = SlotDriverWanted() and BuildSlot(me, "partyplayer") or nil
    if not t1 then
        if slotDriverOn then
            slotDriverOn = false
            UnregisterStateDriver(slotDriver, SLOT_STATE)
            -- 清掉現值：下次註冊一定是 nil → 人數，snippet 才會跑（同值重推是空操作）。snippet 對 nil 不動作
            slotDriver:SetAttribute("state-" .. SLOT_STATE, nil)
        end
        return
    end
    if not slotDriver then
        slotDriver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        slotDriver:SetAttribute("_onstate-" .. SLOT_STATE, SLOT_SNIPPET)
    end
    local tgt = ns.frames.partyplayertarget
    local t2 = tgt and BuildSlot(tgt, "partyplayertarget") or nil
    if t2 and FollowsSelf(t2, me) then t2 = nil end
    WriteSlot(1, me, t1)
    WriteSlot(2, t2 and tgt or nil, t2)
    if not slotDriverOn then
        slotDriverOn = true
        -- 註冊當下暴雪就解析一次 ⇒ snippet 照表貼一次，跟 ns.ApplyFramePosition 剛貼的是同一個位置
        RegisterStateDriver(slotDriver, SLOT_STATE, SLOT_DRIVER)
    end
end

-- ns.ApplyFramePosition 套過自己那格（或它的目標條）之後呼叫：同一幀可能連套好幾個框（Restack、RepositionAll），
-- 併成下一幀一次，那時候兩個框的縮放都已經是新的（座標表照 GetScale 算）
function PS.QueueSlotSync()
    if slotSyncQueued then return end
    slotSyncQueued = true
    C_Timer.After(0, function()
        slotSyncQueued = false
        PS.SyncSlotDriver()
    end)
end

-- /muf debug 用：state driver 掛著沒有、現在的人數狀態
function PS.SlotDriverState()
    return slotDriverOn, slotDriver and slotDriver:GetAttribute("state-" .. SLOT_STATE) or nil, slotSyncPending
end

ns.Events.Register("PLAYER_REGEN_ENABLED", "party_self_slots", function()
    if slotSyncPending then PS.SyncSlotDriver() end
end)
