---------------------------------------------------------------
-- MiliUI Fix: 首領戰／鑰石／PvP 對戰中收到戰網密語就報 BNIsSelf 錯誤
-- Author: Mili
--
-- 症狀：`Blizzard_SharedXML/AccountUtil.lua:81: Usage: BNIsSelf(presenceID)`，
--   堆疊與 locals 都是秘密值。聊天封鎖期間每收到一則戰網密語報一次。
--
-- 成因（暴雪 bug，12.1.7 起）：12.1.7 加了「名稱遮蔽」，聊天框顯示戰網密語的寄件人時走
--   ChatFrameUtil.GetDecoratedSenderNameForFrame → GetWhisperDisplayName →
--   BNet_GetAccountNameForDisplay → `BNIsSelf(bnSenderID)`。
--   聊天封鎖期間（C_ChatInfo.InChatMessagingLockdown()）CHAT_MSG_BN_WHISPER(_INFORM)
--   的 bnSenderID 是秘密值，而 BNIsSelf 是舊式全域函式、沒有 SecretArguments 標記，
--   **暴雪自己未污染的程式也傳不進去**。同一個處理器用到的其他 API（Ambiguate、
--   GetPlayerInfoByGUID、C_BattleNet.GetAccountInfoByID）都有標記，只漏了這支。
--   不是插件污染：污染造成的錯誤是 "Secret values are only allowed during untainted
--   execution"，這裡是 "Usage:"。
--   12.2 PTR（build 71371）暴雪已改成新的 C_BattleNet.IsSelf（AllowedWhenUntainted）。
--
--   處理器在算寄件人名字那一行就中斷，後面的「設成回覆對象」與密語音效本來就不會發生；
--   換掉聊天視窗的插件自己收事件，訊息照樣看得到。
--
-- 修法：聊天封鎖期間，把聊天框（CHAT_FRAMES）身上這兩個事件暫時退訂，解除後只把
--   我們退掉的訂回去。少掉的只有那條注定中斷的路，行為跟現在一樣、只是不報錯。
--   不寫暴雪的任何變數或框欄位：事件註冊是 C 端狀態，taint 不追蹤。
--   看到 C_BattleNet.IsSelf（暴雪修好的版本）整支不做事。
--
-- ⚠ Chattynator 在 PLAYER_LOGIN 才建它的 PLAYER_ENTERING_WORLD 處理，排在我們後面，
--   下一幀把 ChatFrame1 的事件全部退掉、再訂回白名單（含 CHAT_MSG_BN_WHISPER）。
--   載入畫面後的同步要排在它之後，所以延 1 秒。
---------------------------------------------------------------
local AddonName = ...
if AddonName ~= "MiliUI" then return end

if type(BNIsSelf) ~= "function" then return end
if C_BattleNet and C_BattleNet.IsSelf then return end
local InChatMessagingLockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
if not InChatMessagingLockdown then return end

local RESTRICTION_CHAT = Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Chat
local STATE_INACTIVE = Enum.AddOnRestrictionState and Enum.AddOnRestrictionState.Inactive or 0

local EVENTS = { "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM" }

-- [框] = { [事件] = true }：只記我們退掉的，訂回去時不多不少
local parked = {}

local function Park()
    if not CHAT_FRAMES then return end
    for _, name in ipairs(CHAT_FRAMES) do
        local f = _G[name]
        if f then
            for _, ev in ipairs(EVENTS) do
                if f:IsEventRegistered(ev) then
                    f:UnregisterEvent(ev)
                    local evs = parked[f]
                    if not evs then
                        evs = {}
                        parked[f] = evs
                    end
                    evs[ev] = true
                end
            end
        end
    end
end

local function Unpark()
    for f, evs in pairs(parked) do
        -- 封鎖期間被關掉的臨時密語視窗不要再訂回去
        if not (f.isTemporary and not f.inUse) then
            for ev in pairs(evs) do
                f:RegisterEvent(ev)
            end
        end
    end
    wipe(parked)
end

local function Sync()
    if InChatMessagingLockdown() then
        Park()
    else
        Unpark()
    end
end

-- 同一幀可能連來好幾個型別的狀態變化，併成一次
local syncQueued = false
local function QueueSync()
    if syncQueued then return end
    syncQueued = true
    C_Timer.After(0, function()
        syncQueued = false
        Sync()
    end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
frame:SetScript("OnEvent", function(_, event, rType, state)
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- 派送當下 InChatMessagingLockdown 還是舊值；聊天型別的 Activating 先退訂，
        -- 生效前的那一刻就收到的密語才不會漏掉。準確狀態交給下一幀的 Sync。
        if RESTRICTION_CHAT and rType == RESTRICTION_CHAT and state ~= STATE_INACTIVE then
            Park()
        end
        QueueSync()
    else
        C_Timer.After(1, Sync)
    end
end)
