------------------------------------------------------------
-- 公會／好友的線上名單
--
-- **零背景工作。** 這裡沒有任何常駐的名單快取，兩支 Gather 只在「玩家把滑鼠移到
-- 社交列上」的那一刻才跑一次。理由是成本結構：
--   * 數字（人數）本來就有現成的 API，不必掃名單 —— `GetNumGuildMembers()` 的
--     第二／第三個回傳就是線上人數，好友那邊有 `C_FriendList.GetNumOnlineFriends()`。
--   * 名單只有提示打開的那幾秒需要，而那幾秒玩家不在打副本。
-- 反過來做（登入就建表、每個事件維護增量）在 500 人公會是每次
-- GUILD_ROSTER_UPDATE 掃一遍五百筆，換來的只是提示早 3ms 出現。
--
-- ⚠ 12.1 秘密值：名字／區域／備註在受限內容中可能是秘密字串，而秘密字串
--   **不能串接、不能比較、不能當 table key**。所以每一個欄位進來就先過
--   `ns.Secret.PlainText`；洗不出明文的就當作沒有那個欄位，不要讓它流到
--   後面的 format 去（見 .claude/notes/wow-secret-key-table-lookup.md）。
------------------------------------------------------------
local _, ns = ...

ns.Data = {}
local D = ns.Data
local Sec = ns.Secret

local PlainText = Sec.PlainText
local PlainNumber = Sec.PlainNumber

------------------------------------------------------------
-- 人數：只給數字，不掃名單
------------------------------------------------------------
function D.GuildOnline()
    ns.Count("Data.GuildOnline")
    if not IsInGuild() then return nil end
    -- GetNumGuildMembers() → total, online, onlineAndMobile
    -- 10.2 之後中間那個參數的語意變過，兩個都取、擇一有值的用。
    local total, online, onlineMobile = GetNumGuildMembers()
    online = PlainNumber(online) or PlainNumber(onlineMobile) or 0
    return online, PlainNumber(total) or 0
end

------------------------------------------------------------
-- ⚠⚠ **這支很貴，一定要走快取。**
--
--   `C_BattleNet.GetFriendAccountInfo(i)` **每次呼叫都配一張新表**，而且裡面
--   還巢著一張 `gameAccountInfo`。掃一輪 40 個戰網好友 ＝ 80 張表的垃圾。
--
--   2026-08-30 實測：這支被掛在一條會**每幀**觸發的鏈上（見下），26 分鐘就替
--   這個插件累積了 96 MB、佔全部插件記憶體的 31%。
--
--   觸發鏈是：任何被收納的插件呼叫 `btn:Show()` → 我們的 Show 掛勾
--   → `Buttons.QueueLayout` → `Buttons.Layout` → `Fire("BagCountChanged")`
--   → `Bar.Update` → 三格 `UpdateSlot` → **這支**。
--   不少 LibDBIcon 系的插件每個事件（甚至每幀）都會 Show 自己的圖示一次。
--
--   三道防線各修各的（鏈上每一環都補了守衛），這裡是最後一道：
--   同一秒內只真的算一次。人數是**讀數**不是狀態機，差一秒沒有任何影響。
------------------------------------------------------------
--   ⚠ TTL 是**地板**，不是節流。第一版只有這道 1 秒 TTL，結果是「只要事件不停
--     就永遠每秒掃一次」—— 一小時還是好幾 MB。真正的節流在 Panel/Bar.lua 的
--     事件合流（慢事件 5 秒），這裡只負責擋掉同一波事件裡的重複呼叫。
------------------------------------------------------------
-- 好友在線人數：**零配置**
--
-- ⚠⚠ 這裡有一個看起來很合理、實際上非常貴的設計，2026-08-30 整個拆掉，
--    過程值得留著：
--
--    原本的語意是「只算**正在玩 WoW** 的好友」—— 理由是「算上掛在戰網上的人
--    會讓數字跟『能不能找他一起打』脫鉤」。那個理由本身沒錯，但它的代價是
--    **每次都得逐一問過每個在線好友在玩什麼**，而 `C_BattleNet.GetFriendAccountInfo(i)`
--    每個好友回一張約 18 KB 的巢狀表 ⇒ 一次 244 KB，而且沒有更便宜的問法。
--    後面為了壓它加了快取、TTL、dirty 旗標、事件分級…… 全部都只是在調頻率，
--    地板永遠是那 244 KB。尖峰時段人來人往、事件狂發的時候最糟。
--
--    ElvUI 與 EllesmereUI 都是同一個答案，而且不是靠什麼技巧：
--      ElvUI（DataTexts/Friends.lua）數字直接用
--        `C_FriendList.GetNumOnlineFriends() + select(2, BNGetNumFriends())`，
--        建表那段的註解寫著 "only retrieve information for all on-line members
--        when we actually view the tooltip"。
--      Ellesmere（GatherOnlineFriends）："Zero background work -- all data is
--        read live when the tooltip opens."
--
--    也就是說：**常駐的數字一律用免費的 API，昂貴的逐人查詢只在提示打開時做。**
--    代價是數字的語意變成「在線好友」而不是「在玩 WoW 的好友」。
--
-- 結論：**語意的代價要在選語意的時候就算清楚。** 一個「更精確」的定義如果需要
-- 常駐輪詢才維持得住，那它就不是更好的定義，只是更貴的定義 —— 而且貴在最不該
-- 貴的時候（人多、事件多）。提示裡照樣分得出誰在 WoW、誰在別的遊戲，資訊沒有少。
------------------------------------------------------------
function D.FriendsOnline()
    ns.Count("Data.FriendsOnline")
    -- 兩支都是純計數，不配置任何東西
    local char = PlainNumber(C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends()) or 0
    local _, bnetOnline = BNGetNumFriends()
    return char + (PlainNumber(bnetOnline) or 0)
end

------------------------------------------------------------
-- 公會名單
--
-- 回傳一個陣列，每筆 { name, full, level, class, zone, rank, status, mobile, note, officerNote }。
-- note／officerNote 給名單選單的「詳情」：本來就在同一次 GetGuildRosterInfo 的回傳裡，不多問一次。
-- 排序：先依區域分組（同一張地圖的人排在一起 —— 玩家看這張表多半是在找
-- 「誰在附近／誰在打同一個東西」），區域內依名字。沒有區域的排最後。
------------------------------------------------------------
local STATUS_AFK = 1
local STATUS_DND = 2

function D.GuildRoster()
    ns.Count("Data.GuildRoster")
    local out = {}
    if not IsInGuild() then return out end

    local total = PlainNumber(GetNumGuildMembers()) or 0
    for i = 1, total do
        local name, rank, _, level, _, zone, note, officerNote, online, status, classFile,
              _, _, isMobile = GetGuildRosterInfo(i)
        name = PlainText(name)
        if name == "" then name = nil end
        if name and (online or isMobile) then
            -- 名字是 "角色-伺服器"，同伺服器的把後綴拿掉。跨伺服器公會才留。
            local short = name:match("^([^%-]+)") or name
            if short ~= ns.playerName then
                out[#out + 1] = {
                    name   = short,
                    full   = name,
                    level  = (PlainNumber(level) or 0) > 0 and PlainNumber(level) or nil,
                    class  = PlainText(classFile),
                    -- 只掛在手機 App 上的人邀不進隊伍
                    canInvite = online and true or false,
                    zone   = (isMobile and not online) and REMOTE_CHAT or (PlainText(zone) or ""),
                    rank   = PlainText(rank),
                    status = PlainNumber(status) or 0,
                    mobile = isMobile and true or false,
                    note   = PlainText(note),
                    -- 沒有權限看幹部註記的人拿到的是空字串，詳情那邊空的就不列
                    officerNote = PlainText(officerNote),
                }
            end
        end
    end

    table.sort(out, function(a, b)
        local az, bz = a.zone, b.zone
        if (az == "") ~= (bz == "") then return az ~= "" end
        if az ~= bz then return az < bz end
        return a.name < b.name
    end)
    return out
end

------------------------------------------------------------
-- 好友名單
--
-- 兩個來源合成一張表：戰網好友（只列在玩 WoW 的）＋ 角色好友。
-- 同一個人可能兩邊都在（加了戰網又加了角色好友），以角色名去重。
--
-- 分兩段回傳：favorites（星號好友）與其餘。星號是玩家自己標的「這幾個人比較重要」，
-- 把它平鋪進同一張 A-Z 清單等於把那個資訊丟掉。
------------------------------------------------------------
function D.FriendsRoster()
    ns.Count("Data.FriendsRoster")
    local favorites, others = {}, {}
    local seen = {}

    -- 同上：只走在線的那一段（`numOnline`），不要走 `numTotal`。
    -- 理由與實測數字見 D.FriendsOnline 上面那一大段。
    local _, numOnline = BNGetNumFriends()
    for i = 1, (PlainNumber(numOnline) or 0) do
        local acct = C_BattleNet.GetFriendAccountInfo(i)
        local game = acct and acct.gameAccountInfo
        -- ⚠ **不再只收 WoW。** 社交列的數字現在是「在線好友」（免費 API 給的），
        --   清單只收 WoW 的話兩者就對不上 —— 而「數字跟底下列數不一樣」是使用者
        --   最容易當成 bug 的一種畫面。非 WoW 的照樣列，右欄改顯示他在玩什麼。
        if game and game.isOnline then
            local inWoW = (game.clientProgram == BNET_CLIENT_WOW)
            ------------------------------------------------------------
            -- ⚠ 「在玩 WoW」不等於「有角色名可用」。
            --
            --   剛登入還停在選角畫面、或正在讀取的人，`clientProgram` 已經是 WoW
            --   了但 `characterName` 是**空字串**、`characterLevel` 是 **0**。
            --   照單全收的後果就是名單與右鍵選單裡出現一排「0 」開頭的空白列
            --   —— 那幾筆既點不了密語也邀不到人。
            --
            --   空字串不是 nil：`charName or tag` 這種寫法擋不住它（空字串是真值），
            --   要明確判掉。等級同理，0 在 Lua 也是真值。
            ------------------------------------------------------------
            local charName = PlainText(game.characterName)
            if charName == "" then charName = nil end
            local level = PlainNumber(game.characterLevel)
            if not level or level <= 0 then level = nil end
            -- 跨版本的好友（經典服／PTR）在 clientProgram 上一樣是 "WoW"，
            -- 但邀不進隊伍。標出來、而且不進邀請清單。
            local sameProject = (game.wowProjectID == nil)
                or (game.wowProjectID == WOW_PROJECT_ID)
            -- classFile 優先走 classID 查官方表：className 是**在地化顯示名**
            -- （中文客戶端會拿到「聖騎士」），拿它去查 RAID_CLASS_COLORS 永遠是 nil。
            local classFile
            if game.classID and C_CreatureInfo and C_CreatureInfo.GetClassInfo then
                local ci = C_CreatureInfo.GetClassInfo(game.classID)
                classFile = ci and PlainText(ci.classFile)
            end
            local rawTag = PlainText(acct.battleTag) or PlainText(acct.accountName)
            local tag = rawTag and (rawTag:match("^([^#]+)") or rawTag)
            -- ⚠ 密語與邀請的目標要帶伺服器。跨服好友只給角色名的話，密語會發給
            --   「本服同名的那個人」（沒有的話就靜默失敗），邀請則直接落空。
            local realm = PlainText(game.realmName)
            local full = charName
            if charName and realm and realm ~= "" then
                full = charName .. "-" .. realm
            end
            -- 名字撲空就退戰網暱稱；連暱稱都沒有的那一筆**整個丟掉** ——
            -- 一列沒有名字的東西對玩家毫無用處，寧可少一列。
            local display = charName or tag
            local entry = display and {
                name  = display,
                inWoW = inWoW,
                full  = full,
                tag   = tag,
                -- 沒有角色名／跨版本 ⇒ 邀請無效，右鍵選單的邀請清單會跳過
                canInvite = (charName ~= nil) and sameProject,
                otherProject = not sameProject,
                -- accountName 是**戰網密語**的目標（BNSendWhisper 走它，不是角色名）。
                -- 對方在別的角色上、或人不在 WoW 裡時，這是唯一還打得到的路。
                bnetName = PlainText(acct.accountName),
                bnetID   = acct.bnetAccountID,
                note  = PlainText(acct.note),
                level = level,
                class = classFile,
                -- WoW 的人顯示所在區域；其他遊戲的顯示「他在玩什麼」
                -- （richPresence 是暴雪給的在地化字串，例如「在《暗黑破壞神 IV》中」）
                zone  = inWoW and (PlainText(game.areaName) or "")
                        or (PlainText(game.richPresence) or PlainText(game.clientProgram) or ""),
                bnet  = true,
            }
            if entry then
                if charName then seen[charName] = true end
                if acct.isFavorite then
                    favorites[#favorites + 1] = entry
                else
                    others[#others + 1] = entry
                end
            end
        end
    end

    local numChar = PlainNumber(C_FriendList.GetNumFriends and C_FriendList.GetNumFriends()) or 0
    for i = 1, numChar do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info and info.connected then
            local charName = PlainText(info.name)
            if charName == "" then charName = nil end
            local lvl = PlainNumber(info.level)
            if not lvl or lvl <= 0 then lvl = nil end
            if charName and not seen[charName] then
                others[#others + 1] = {
                    name  = charName:match("^([^%-]+)") or charName,
                    full  = charName,
                    level = lvl,
                    inWoW = true,
                    canInvite = true,
                    -- ⚠ C_FriendList 只給在地化的職業名，沒有 classFile。
                    --   拿不到就不上色（Style.ClassColor 會回 nil），
                    --   **不要**猜一個 token 去查表 —— 猜錯是靜默的錯色。
                    class = nil,
                    zone  = PlainText(info.area) or "",
                    note  = PlainText(info.notes),
                }
            end
        end
    end

    -- WoW 的排前面 —— 這張清單的用途是「找誰一起玩」，其他遊戲的是附帶資訊。
    -- 同一組裡再依名字排。
    local byName = function(a, b)
        if (a.inWoW and 1 or 0) ~= (b.inWoW and 1 or 0) then return a.inWoW end
        return (a.tag or a.name):lower() < (b.tag or b.name):lower()
    end
    table.sort(favorites, byName)
    table.sort(others, byName)
    return favorites, others
end

------------------------------------------------------------
-- 狀態標記（AFK／忙碌／手機版）
------------------------------------------------------------
function D.StatusTag(entry)
    -- 經典服／PTR 的好友：邀請對他們無效，先講清楚免得玩家一直點
    if entry.otherProject then return "|cff888888" .. (ns.L["Other version"]) .. "|r" end
    if entry.mobile then return "|cff77bb77" .. (ns.L["Mobile"]) .. "|r" end
    if entry.status == STATUS_AFK then return "|cffff9900" .. CHAT_FLAG_AFK:gsub("[<>]", "") .. "|r" end
    if entry.status == STATUS_DND then return "|cffff3333" .. CHAT_FLAG_DND:gsub("[<>]", "") .. "|r" end
    return nil
end

------------------------------------------------------------
-- 目前所在區域：提示裡「跟我同一區」的人要標出來
--
-- 直接比字串就好 —— GetRealZoneText 與名冊的 zone 欄位是同一組字串。
------------------------------------------------------------
function D.CurrentZone()
    return PlainText(GetRealZoneText()) or ""
end
