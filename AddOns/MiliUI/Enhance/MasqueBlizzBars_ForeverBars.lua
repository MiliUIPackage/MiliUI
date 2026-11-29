------------------------------------------------------------
-- 永恆版：背包列與微型選單也吃 Masque 樣式（掛在 MasqueBlizzBars 的群組底下）
--
-- 永恆版（Camelot）的背包列跟微型選單長得跟正式服不一樣：背包鈕是方形的快捷鍵
-- 樣式（`SquareBagSlotButtonTemplate`，45×45），兩條列外面各包一圈快捷列的邊框
-- （`BagsBar.BorderArt`、`MicroMenu.BorderArt`／`BackgroundArt`，atlas
-- `UI-HUD-ActionBar-Frame`），背包鈕之間還有分隔線。快捷列交給 Masque 換了樣式
-- 之後，這兩條還是暴雪原樣，擺在旁邊對不上。MasqueBlizzBars 上游沒有管它們，
-- 這裡補兩個群組，掛在同一個「Blizzard Action Bars」底下，Masque 設定裡跟快捷列
-- 排在一起、各自可以選樣式或停用。
--
-- 背包列：Masque 本來就認得背包鈕（Backpack／BagSlot／ReagentBag／KeyRing 四種
--   子類型，還會自己掛 `UpdateTextures` 的反制勾），直接 AddButton 就好。
--
-- 微型選單：按鈕沒有「圖示」這個區域 —— 那張圖是按鈕的 Normal／Pushed／Disabled
--   狀態貼圖，暴雪照按鈕狀態切換。Masque 的 Normal 區域是「外框」，把按鈕本體交
--   出去它會把那張圖清掉換成外框。所以交出去的是**我們自己蓋在按鈕上的一個空框**
--   （Masque 接受一般 Frame）：外框／底板／光澤／陰影畫在那個框上，暴雪的圖案
--   原封不動留在按鈕上。`MicroMenu` 是 flattenRenderLayers，子框的貼圖跟按鈕的
--   貼圖照繪製層一起排，底板在圖案下面、外框在上面。
--
-- 群組啟用時順手把暴雪那圈邊框、分隔線、微型按鈕的底板收掉（SetAlpha(0)），
-- 在 Masque 裡停用群組就還原。只動透明度：這些都是貼圖，暴雪自己不寫它們的 alpha。
--
-- 不寫暴雪框的任何欄位（狀態全記在這支的 local 表）；Masque 自己會在背包鈕上寫
-- `_MSQ_*`，那是它對所有按鈕的一貫做法，快捷列也一樣。
--
-- 資訊列開著微型選單方塊時暴雪那排是藏著的，這裡照掛不衝突（藏的是整個
-- `MicroMenu`）；玩家關掉資訊列／不藏原廠那排時就看得到換好樣式的按鈕。
--
-- ⚠ 2026-11-30 寫的時候沒有實機看過。微型按鈕外框的尺寸（MICRO_INSET_*）是照
--   XML 的數字推的，對不上就調那兩個常數。
------------------------------------------------------------
local AddonName, ns = ...
if AddonName ~= "MiliUI" then return end
if not ns.IS_FOREVER then return end

local TARGET_ADDON = "MasqueBlizzBars"
-- 跟 MasqueBlizzBars 的 Metadata.MasqueFriendlyName 同一個字串，群組才會排在一起
local MASQUE_ADDON = "Blizzard Action Bars"

local locale = GetLocale()
local NAMES = {
    bags  = (locale == "zhTW" and "背包列") or (locale == "zhCN" and "背包栏") or "Bags Bar",
    micro = (locale == "zhTW" and "微型選單") or (locale == "zhCN" and "微型菜单") or "Micro Menu",
}

-- 背包列的按鈕與它們在 Masque 裡的子類型
local BAG_BUTTONS = {
    { "MainMenuBarBackpackButton", "Backpack" },
    { "CharacterBag0Slot",         "BagSlot" },
    { "CharacterBag1Slot",         "BagSlot" },
    { "CharacterBag2Slot",         "BagSlot" },
    { "CharacterBag3Slot",         "BagSlot" },
    { "CharacterReagentBag0Slot",  "ReagentBag" },
    { "KeyRingButton",             "KeyRing" },
}

-- 微型按鈕：共用的 XML 一律把全域建出來，只有收進 MicroMenu 那排的才算
-- （Blizzard_MicroMenu/Camelot/MicroMenuContainerOverrides.lua 的 GenerateButtonInfos）
local MICRO_BUTTONS = {
    "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "LegacyMicroButton", "QuestLogMicroButton",
    "HousingMicroButton", "GuildMicroButton", "LFDMicroButton",
    "CollectionsMicroButton", "EJMicroButton", "HelpMicroButton",
    "StoreMicroButton", "MainMenuMicroButton",
}

-- 微型按鈕是 32×40、排的時候互相疊 5px（MicroMenuTemplate 的 childXPadding = -5），
-- 外框往內縮這麼多才不會跟隔壁疊在一起
local MICRO_INSET_X, MICRO_INSET_Y = 2.5, 2.5

local bagsGroup, microGroup
local bagButtons = {}       -- 已交給 Masque 的背包鈕 → 方形遮罩目前是不是被我們拿掉了
local microButtons = {}     -- 微型按鈕 → 我們蓋上去的框

local function GroupEnabled(group)
    return group and group.db and not group.db.Disabled
end

------------------------------------------------------------
-- 暴雪美術的顯示／還原
------------------------------------------------------------
local function SetArtAlpha(region, alpha)
    if region and region.SetAlpha then region:SetAlpha(alpha) end
end

local function UpdateDividers()
    local bar = _G.BagsBar
    if not bar then return end
    local alpha = GroupEnabled(bagsGroup) and 0 or 1
    for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
        local pool = bar[key]
        if pool and pool.EnumerateActive then
            for divider in pool:EnumerateActive() do
                divider:SetAlpha(alpha)
            end
        end
    end
end

local function UpdateBagsArt()
    local bar = _G.BagsBar
    if not bar then return end
    local enabled = GroupEnabled(bagsGroup)
    SetArtAlpha(bar.BorderArt, enabled and 0 or 1)
    UpdateDividers()
    -- 永恆的方形遮罩是照暴雪外框的圓角切的，換了樣式之後交給 Masque 的遮罩
    for button in pairs(bagButtons) do
        local icon, mask = button.icon, button.SquareMask
        if icon and mask and icon.RemoveMaskTexture then
            local removed = bagButtons[button] == "removed"
            if enabled and not removed then
                icon:RemoveMaskTexture(mask)
                bagButtons[button] = "removed"
            elseif not enabled and removed then
                icon:AddMaskTexture(mask)
                bagButtons[button] = true
            end
        end
    end
end

local function UpdateMicroArt()
    local enabled = GroupEnabled(microGroup)
    local alpha = enabled and 0 or 1
    local menu = _G.MicroMenu
    if menu then
        SetArtAlpha(menu.BorderArt, alpha)
        SetArtAlpha(menu.BackgroundArt, alpha)
    end
    for button, overlay in pairs(microButtons) do
        SetArtAlpha(button.Background, alpha)
        SetArtAlpha(button.PushedBackground, alpha)
        overlay:SetShown(enabled)
    end
end

------------------------------------------------------------
-- 建群組、交按鈕
------------------------------------------------------------
local function SetupBags(Masque)
    if not _G.BagsBar then return end
    bagsGroup = Masque:Group(MASQUE_ADDON, "Bags Bar", "BagsBar")
    if not bagsGroup then return end
    bagsGroup:SetName(NAMES.bags)

    for _, info in ipairs(BAG_BUTTONS) do
        local button = _G[info[1]]
        if button then
            bagsGroup:AddButton(button, nil, info[2])
            bagButtons[button] = true
        end
    end

    -- 排版後分隔線是從池子重新拿的，每次都要再收一次
    if _G.BagsBar.UpdateDividers then
        hooksecurefunc(_G.BagsBar, "UpdateDividers", UpdateDividers)
    end
    bagsGroup:RegisterCallback(UpdateBagsArt, "Disabled")
    UpdateBagsArt()
end

local function SetupMicro(Masque)
    local menu = _G.MicroMenu
    if not menu then return end
    microGroup = Masque:Group(MASQUE_ADDON, "Micro Menu", "MicroMenu")
    if not microGroup then return end
    microGroup:SetName(NAMES.micro)

    for _, name in ipairs(MICRO_BUTTONS) do
        local button = _G[name]
        if button and button:GetParent() == menu then
            local overlay = CreateFrame("Frame", nil, button)
            local w, h = button:GetSize()
            overlay:SetSize(math.max(1, w - MICRO_INSET_X * 2), math.max(1, h - MICRO_INSET_Y * 2))
            overlay:SetPoint("CENTER")
            overlay:SetFrameLevel(button:GetFrameLevel())
            microButtons[button] = overlay
            -- Normal 給一張自己的貼圖：樣式不管有沒有開「狀態」都有地方畫外框
            microGroup:AddButton(overlay, { Normal = overlay:CreateTexture() })
        end
    end

    microGroup:RegisterCallback(UpdateMicroArt, "Disabled")
    UpdateMicroArt()
end

-- 回傳 true ＝不用再試了（做完了，或這個環境根本沒有 MasqueBlizzBars／Masque）
local function Setup()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(TARGET_ADDON)) then return true end
    local Masque = LibStub and LibStub("Masque", true)
    if not (Masque and Masque.Group) then return true end
    -- 建框、換按鈕貼圖都留到脫戰（重載時人在戰鬥中）
    if InCombatLockdown() then return false end

    -- 兩邊各自包起來：一邊出錯不要拖垮另一邊
    xpcall(SetupBags, geterrorhandler(), Masque)
    xpcall(SetupMicro, geterrorhandler(), Masque)
    return true
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", function(self)
    if Setup() then self:UnregisterAllEvents() end
end)
