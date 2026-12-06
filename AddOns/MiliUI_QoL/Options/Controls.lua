------------------------------------------------------------
-- 「便利功能」的設定內容 —— **唯一的來源**
--
-- 本體設定視窗的「便利功能」分頁與 QoL 自己的獨立視窗，呼叫的都是這裡的 ns.BuildBody。
-- 不准在本體或別處另寫一份 spec。
--
-- 每一條 spec 自帶 get/set，直接接各模組的 API（ctx 只是轉接）。
-- 灰字規則：控件說明一律下一列 type="text"，不用 toggle 的 hint。
------------------------------------------------------------
local _, ns = ...

local W = ns.W
local L = ns.L

local function LootCfg()
    return ns.db and ns.db.lootToast
end

local function ApplyLoot()
    if ns.LootToast then ns.LootToast.Apply() end
end

local function HideToggle(cat, label, desc)
    return {
        { type = "toggle", label = label,
          requires = { get = function() local c = LootCfg(); return c and c.enabled end },
          get = function() local c = LootCfg(); return c and c.hide[cat] end,
          set = function(v)
              local c = LootCfg()
              if not c then return end
              c.hide[cat] = v and true or false
              ApplyLoot()
          end },
        { type = "text", label = desc },
    }
end

-- 「被其他插件接管」的動態灰字：哪幾類的事件已經不在暴雪手上、也不在我們手上
local function ForeignText()
    local LT = ns.LootToast
    if not LT then return "" end
    local names = {}
    for _, ev in ipairs(LT.EVENTS) do
        if LT.IsForeign(ev) then
            for _, cat in ipairs(LT.EVENT_CATS[ev]) do
                names[#names + 1] = LT.CATEGORY_NAMES[cat]
            end
        end
    end
    if #names == 0 then return "" end
    return L["%s notifications are handled by another addon; the settings here have no effect."]:format(table.concat(names, L[", "]))
end

------------------------------------------------------------
-- 子分頁：小節太多，一頁捲不完。每個小節屬於哪個子分頁，看它 Append 之前最後一次
-- Page(id) 設的是哪個；順序就是子分頁鈕的左右順序。
------------------------------------------------------------
local PAGES = {
    { id = "loot", label = L["Loot"] },
    { id = "auto", label = L["Automation"] },
    { id = "ui",   label = L["UI Tools"] },
    { id = "charsheet", label = L["Character Sheet"] },
    { id = "misc", label = L["Other"] },
}
local PAGE_CONTROLS = {}
for _, pg in ipairs(PAGES) do PAGE_CONTROLS[pg.id] = {} end
local curPage = "loot"
local function Page(id) curPage = id end

local CONTROLS = {
    { type = "header", label = L["Loot Toasts"] },
    { type = "toggle", label = L["Filter loot toasts"],
      get = function() local c = LootCfg(); return c and c.enabled end,
      set = function(v)
          local c = LootCfg()
          if not c then return end
          c.enabled = v and true or false
          ApplyLoot()
      end },
    { type = "text", label = L["The 'You received' popups shown when looting can be hidden by type; check the loot messages in chat when you need them."] },
}

for _, spec in ipairs(CONTROLS) do tinsert(PAGE_CONTROLS.loot, spec) end

-- 永恆版：header 標了 retailOnly 的小節（從那個 header 到下一個 header 之前）整節不列 ——
-- 對應的模組在永恆整支不載入或不建（各模組檔頭的 ns.IS_FOREVER 閘），留著只是一排沒作用的開關
local function Append(list)
    local dst = PAGE_CONTROLS[curPage]
    local skip = false
    for _, spec in ipairs(list) do
        if spec.type == "header" then skip = ns.IS_FOREVER and spec.retailOnly or false end
        if not skip then dst[#dst + 1] = spec end
    end
end

Append(HideToggle("rollWon",  L["Hide group roll wins"], L["Popup shown when you win an item from a group roll (Need/Greed)."]))
Append(HideToggle("item",     L["Hide looted items"],     L["Popup shown when you loot an item yourself."]))
Append(HideToggle("currency", L["Hide currency"],         L["Popup shown when you loot currency; garrison cache and Trading Post rewards count too."]))
Append(HideToggle("money",    L["Hide money"],         L["Popup shown when you loot money."]))
Append(HideToggle("upgrade",  L["Hide item upgrades"],     L["Popup shown when a looted item is upgraded to a higher quality."]))

Append({
    { type = "dropdown", label = L["Always show this quality+"],
      items = {
          { text = L["No exception"], value = 0 },
          { text = L["Rare"],   value = 3 },
          { text = L["Epic"],   value = 4 },
          { text = L["Legendary"],   value = 5 },
      },
      get = function() local c = LootCfg(); return c and c.keepQuality end,
      set = function(v)
          local c = LootCfg()
          if c then c.keepQuality = tonumber(v) or 0 end
      end },
    { type = "text", label = L["Among the hidden types above, items and currency of this quality or higher are still shown. Money has no quality, so this doesn't apply to it. Items whose data hasn't loaded yet (quality unknown) are also shown."] },
    -- 被其他插件接管的提醒：只在真的被接管時才有字（例如 Plumber 的戰利品介面接手了
    -- 「拾取物品」那一路）。每次開分頁重新判斷 —— 別的插件的開關可能剛改過。
    { type = "custom", h = 0, build = function(parent, x, y, width)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(W.fontSmall)
        fs:SetTextColor(0.6, 0.6, 0.6)
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
        fs:SetWidth(width)
        fs:SetJustifyH("LEFT")
        -- 先用最長的情況量高度（三路全被接管），列高固定，之後只換字
        local worst = {}
        for _, n in pairs(ns.LootToast and ns.LootToast.CATEGORY_NAMES or {}) do worst[#worst + 1] = n end
        fs:SetText(L["%s notifications are handled by another addon; the settings here have no effect."]:format(table.concat(worst, L[", "])))
        local h = math.ceil(fs:GetStringHeight()) + 8
        fs:SetText("")
        return h, function() fs:SetText(ForeignText()) end
    end },

    { type = "toggle", label = L["Custom toast position"],
      get = function() local c = LootCfg(); return c and c.moveEnabled end,
      set = function(v)
          local c = LootCfg()
          if not c then return end
          c.moveEnabled = v and true or false
          if ns.LootToastAnchor then ns.LootToastAnchor.Apply() end
      end },
    { type = "text", label = L["When checked, enter Edit Mode and drag the 'Loot Toasts' frame to change where toasts appear. While a roll frame or NPC dialog is open, toasts stack above it (Blizzard's layout). Uncheck to return to the default position."] },
    { type = "button", label = "", text = L["Reset position"], width = 120,
      onClick = function()
          if ns.LootToastAnchor then ns.LootToastAnchor.ResetPosition() end
      end },
})

-- 星雲之核骰裝（Modules/BonusRoll_Filter.lua、BonusRoll_Confirm.lua）、骰裝彈窗加強資訊
-- （Modules/GroupLoot_RollInfo.lua）與戰利品擲骰視窗（Modules/GroupLootHistory_AutoClose.lua）。
-- 模組全域在舊本體偵測命中時不會由 QoL 建（那時是舊本體的），所以 get/set 一律先判斷在不在。
Append({
    { type = "header", label = L["Bonus Rolls"], retailOnly = true },
    { type = "toggle", label = L["Hide bonus roll by content"],
      get = function() return MiliUI_BonusRollFilter and MiliUI_BonusRollFilter.IsEnabled() end,
      set = function(v) if MiliUI_BonusRollFilter then MiliUI_BonusRollFilter.SetEnabled(v) end end },
    { type = "text", label = L["The Nebulous Voidcore bonus roll prompt shown at the end of an encounter is shown or hidden based on the conditions below, so it only appears where it can roll high-quality gear. It only hides the prompt: it never decides for you and never spends a core. Turn off the main toggle to always show it."] },
    { type = "toggle", label = L["Hide in delves and rituals"],
      get = function() return MiliUI_BonusRollFilter and MiliUI_BonusRollFilter.GetOption("hideWorld") end,
      set = function(v) if MiliUI_BonusRollFilter then MiliUI_BonusRollFilter.SetOption("hideWorld", v) end end },
    { type = "text", label = L["Not shown when completing delves or ritual sites; also covers world bosses and other open-world content."] },
    { type = "dropdown", label = L["Mythic Keystone (M+)"],
      items = {
          { text = L["Show all"],                       value = "show" },
          { text = L["Hide +7 and below"],              value = "low" },
          { text = L["Hide all"],                       value = "all" },
      },
      get = function() return MiliUI_BonusRollFilter and MiliUI_BonusRollFilter.GetOption("mplusMode") end,
      set = function(v) if MiliUI_BonusRollFilter then MiliUI_BonusRollFilter.SetOption("mplusMode", v) end end },
    { type = "text", label = L["Hides +7 and below by default: from +8 the end-of-run rewards are already on the Myth track, so only then can a bonus roll give Myth-quality gear. Prompts for lower keys don't need to appear."] },
    { type = "toggle", label = L["Hide raid Normal and below"],
      get = function() return MiliUI_BonusRollFilter and MiliUI_BonusRollFilter.GetOption("hideRaidNormal") end,
      set = function(v) if MiliUI_BonusRollFilter then MiliUI_BonusRollFilter.SetOption("hideRaidNormal", v) end end },
    { type = "text", label = L["Boss kills on LFR, Story and Normal are not shown; Heroic and Mythic are shown as usual."] },
    { type = "toggle", label = L["Roll confirmation"],
      get = function() return MiliUI_BonusRollConfirm and MiliUI_BonusRollConfirm.IsEnabled() end,
      set = function(v) if MiliUI_BonusRollConfirm then MiliUI_BonusRollConfirm.SetEnabled(v) end end },
    { type = "text", label = L["Shows a confirmation before rolling, along with your current loot specialization, so a misclick or forgetting to switch spec doesn't waste a core. The Pass button is unaffected. The confirmation can be dragged and its position is remembered; use 'Preview confirmation' below to place it, and press any button on the preview to close it."] },
    -- 預覽／重設兩顆並排，共用層的 button 型別一列只放一顆，所以自畫
    { type = "custom", label = "", build = function(parent, x, y)
        local demo = W.CreateButton(parent, L["Preview confirmation"], "normal", 120, 22)
        W.FitButton(demo, 120, 22)
        demo:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
        demo:SetScript("OnClick", function()
            if MiliUI_BonusRollConfirm then MiliUI_BonusRollConfirm.ShowDemo() end
        end)
        local reset = W.CreateButton(parent, L["Reset position"], "normal", 120, 22)
        W.FitButton(reset, 120, 22)
        reset:SetPoint("LEFT", demo, "RIGHT", 8, 0)
        reset:SetScript("OnClick", function()
            if MiliUI_BonusRollConfirm then MiliUI_BonusRollConfirm.ResetPosition() end
        end)
        return 30
    end },

    -- 骰裝彈窗加強資訊（Modules/GroupLoot_RollInfo.lua）。四個開關各自獨立、沒有總開關；
    -- 永恆版不標 retailOnly（模組自己做 feature detect）。get/set 一律先判斷 API 在不在。
    { type = "header", label = L["Loot Roll Popups"] },
    { type = "toggle", label = L["Show counts on buttons"],
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("counts") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("counts", v) end end },
    { type = "text", label = L["The bottom-right corner of the Need, Greed, Transmog and Pass buttons shows how many players have picked that option; nothing is shown when nobody has. Need includes main spec and off spec."] },
    { type = "toggle", label = L["List voters on hover"],
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("voters") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("voters", v) end end },
    { type = "text", label = L["When you hover a button, the tooltip lists the group members who picked that option (in class colors) and their rolls. Players without a roll yet show '—', and off-spec Need is marked separately."] },
    { type = "toggle", label = L["Show seconds on the timer bar"],
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("seconds") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("seconds", v) end end },
    { type = "text", label = L["The middle of the timer bar shows the seconds left; past one minute it reads like 1:05."] },
    { type = "toggle", label = L["Group roll animation"],
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("throws") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("throws", v) end end },
    { type = "text", label = L["When a group member rolls, their roll and name fly out from the right side of the popup. Only the option that currently decides the winner is shown (no Greed once someone has chosen Need), matching Blizzard's loot history. Nothing more is shown once the popup closes."] },
    -- 字型清單要等 LibSharedMedia 與其他插件註冊完 ⇒ 函式，開分頁那一刻才求值
    { type = "dropdown", label = L["Font"],
      items = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.FontItems() or {} end,
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("font") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("font", v) end end },
    { type = "dropdown", label = L["Outline"],
      items = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.OutlineItems() or {} end,
      get = function() return ns.GroupLootRollInfo and ns.GroupLootRollInfo.Get("outline") end,
      set = function(v) if ns.GroupLootRollInfo then ns.GroupLootRollInfo.Set("outline", v) end end },
    { type = "text", label = L["The counts on the buttons, the timer seconds, and the rolls and names in the animation all use this font and outline. Monochrome outlines are meant for pixel fonts; regular fonts get jagged edges with them."] },

    -- ns.LootHistoryAutoClose 由 Modules\GroupLootHistory_AutoClose.lua 建（舊本體在時那支
    -- 整檔 return、不會建 ⇒ 一律執行期才問）
    { type = "header", label = L["Loot Roll Window"] },
    { type = "toggle", label = L["Stop the loot roll window popping up"],
      get = function() return ns.LootHistoryAutoClose and ns.LootHistoryAutoClose.IsEnabled() end,
      set = function(v) if ns.LootHistoryAutoClose then ns.LootHistoryAutoClose.SetEnabled(v) end end },
    { type = "text", label = L["Every time gear drops in a group, the game opens the 'Loot Roll' list (who rolled what, who won). With this option on, it's handled by the mode below. It only affects this list window, |cffffd200not the Need/Greed roll popups themselves|r; you can still open it with /loot or the link in chat."] },
    { type = "dropdown", label = L["Mode"],
      items = {
          { text = L["Never pop up"],       value = "hide" },
          { text = L["Auto-close after a few seconds"],   value = "autoclose" },
      },
      get = function() return ns.LootHistoryAutoClose and ns.LootHistoryAutoClose.GetMode() end,
      set = function(v) if ns.LootHistoryAutoClose then ns.LootHistoryAutoClose.SetMode(v) end end },
    { type = "slider", label = L["Auto-close delay (sec)"], min = 1, max = 30, step = 1,
      get = function() return ns.LootHistoryAutoClose and ns.LootHistoryAutoClose.GetDelay() end,
      set = function(v) if ns.LootHistoryAutoClose then ns.LootHistoryAutoClose.SetDelay(v) end end },
    { type = "text", label = L["Only used by 'Auto-close after a few seconds'. If more loot drops or new roll results arrive while the window is open, the timer restarts; in combat it waits until combat ends. Windows you open yourself with /loot are never auto-closed."] },
})

-- 商人自動化（Modules/Merchant_Automation.lua）。撞車警告只在真的會撞的時候長出來
-- （Leatrix 沒裝／沒開就不佔位置），而且它是登入當下讀到的狀態，文案要講清楚。
-- 自動修裝跟資訊列耐久面板上的那兩列是同一份設定（Modules/Merchant_Automation.lua
-- 檔頭），在哪一邊改都一樣。
Page("auto")
Append({
    { type = "header", label = L["Merchant"] },
    { type = "toggle", label = L["Auto repair at merchants"],
      get = function() return MiliUI_MerchantAutomation and MiliUI_MerchantAutomation.IsAutoRepair() end,
      set = function(v) if MiliUI_MerchantAutomation then MiliUI_MerchantAutomation.SetAutoRepair(v) end end },
    { type = "text", label = L["Repairs all gear when you open a merchant. Hold Shift at the merchant to skip once (spending money gets a gate you can cancel on the spot). If MiliUI InfoBar is installed, the toggle on its durability panel is this same setting."] },
    { type = "toggle", label = L["Use guild bank first"],
      get = function() return MiliUI_MerchantAutomation and MiliUI_MerchantAutomation.IsGuildRepair() end,
      set = function(v) if MiliUI_MerchantAutomation then MiliUI_MerchantAutomation.SetGuildRepair(v) end end },
    { type = "text", label = L["With guild repair permission, the guild bank is charged first and your own gold covers the rest once the limit is used up. Off by default: it's the guild's money, so it's your call."] },
    { type = "toggle", label = L["Auto sell junk at merchants"],
      get = function() return MiliUI_MerchantAutomation and MiliUI_MerchantAutomation.IsSellJunk() end,
      set = function(v) if MiliUI_MerchantAutomation then MiliUI_MerchantAutomation.SetSellJunk(v) end end },
    { type = "text", label = L["Sells every gray item in your bags when you open a merchant. It's the same action as the merchant's 'Sell All Junk' button, just without clicking or being asked again. Hold Shift to skip once here too."] },
    -- ⚠ 撞車警告走 custom spec：build 在「第一次打開分頁」時才跑，那時 Leatrix 的
    -- SavedVariables 一定載了（本檔載入當下不一定）
    { type = "custom", h = 0, build = function(parent, x, y, width)
        local api = MiliUI_MerchantAutomation
        if not api then return 0 end
        local repairClash = api.LeatrixConflict()
        local junkClash = api.LeatrixJunkConflict()
        if not (repairClash or junkClash) then return 0 end
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(W.fontNormal)
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        fs:SetWidth(width)
        fs:SetJustifyH("LEFT")
        fs:SetSpacing(3)
        local what = repairClash and junkClash and L["auto repair and auto sell junk"]
            or (repairClash and L["auto repair"] or L["auto sell junk"])
        local msg = repairClash
            and L["Leatrix Plus also had %s on at login, so each would run once and 'Use guild bank first' may not be the one that wins. Turn off one of them. This warning is re-checked on the next UI reload."]
            or L["Leatrix Plus also had %s on at login, so each would run once. Turn off one of them. This warning is re-checked on the next UI reload."]
        fs:SetText("|cffff9900" .. msg:format(what) .. "|r")
        return math.ceil(fs:GetStringHeight()) + 8
    end },
})

-- 自動交接任務（Modules/Quest_Automation.lua）。有米利的任務追蹤器時這兩個開關就是它的開關
-- （Modules/Quest_Automation.lua 檔頭），QoL 這份不作用。
Append({
    { type = "header", label = L["Quests"] },
    { type = "toggle", label = L["Auto turn in quests"],
      get = function() return MiliUI_QuestBasic and MiliUI_QuestBasic.IsAutoTurnIn() end,
      set = function(v) if MiliUI_QuestBasic then MiliUI_QuestBasic.SetAutoTurnIn(v) end end },
    { type = "text", label = L["When talking to an NPC, completed quests are selected, continued and turned in automatically. Quests with a choice of rewards, or that cost gold to turn in, are left to you."] },
    { type = "toggle", label = L["Auto accept quests"],
      get = function() return MiliUI_QuestBasic and MiliUI_QuestBasic.IsAutoAccept() end,
      set = function(v) if MiliUI_QuestBasic then MiliUI_QuestBasic.SetAutoAccept(v) end end },
    { type = "text", label = L["Accepts quests automatically when the quest window opens. If an NPC offers several quests at once, it won't pick for you. Hold Shift while talking to an NPC to skip auto accept/turn-in once."] },
    { type = "toggle", label = L["Mark the best-selling reward"],
      get = function() return ns.QuestRewardValue and ns.QuestRewardValue.IsEnabled() end,
      set = function(v) if ns.QuestRewardValue then ns.QuestRewardValue.SetEnabled(v) end end },
    { type = "text", label = L["When you can choose one quest reward, the one worth the most at a vendor (unit price × count) gets a gold ring. It only marks it, never picks for you. Ties are all marked; if none can be sold, nothing is marked."] },
    -- 進階設定鈕只在任務追蹤器有載入時長出來（MiliUI_QuestAutomation 在它自己的檔案層才建，
    -- 要等打開分頁才問得到）
    { type = "custom", label = "", h = 0, build = function(parent, x, y)
        local api = MiliUI_QuestBasic
        local adv = api and api.Advanced()
        if not adv then return 0 end
        local b = W.CreateButton(parent, L["Quest delay and advanced settings"], "normal", 180, 22)
        W.FitButton(b, 180, 22)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
        b:SetScript("OnClick", function()
            -- 任務追蹤器的設定視窗 strata 比較低，先讓路
            ns.Host.Close()
            adv.OpenSettings()
        end)
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(W.fontSmall)
        fs:SetTextColor(0.6, 0.6, 0.6)
        fs:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -6)
        fs:SetText(L["MiliUI Quest Tracker is enabled: the two toggles above are the same as the ones on its title bar and are handled by the quest tracker."])
        return 26 + 6 + math.ceil(fs:GetStringHeight()) + 8
    end },
})

-- 交易完成後密語（Modules/Trade_Whisper.lua）
Append({
    { type = "header", label = L["Trade"] },
    { type = "toggle", label = L["Whisper trade summary"],
      get = function() return ns.TradeWhisper and ns.TradeWhisper.IsEnabled() end,
      set = function(v) if ns.TradeWhisper then ns.TradeWhisper.SetEnabled(v) end end },
    { type = "text", label = L["When a trade completes, what each side gave and received (including gold) is whispered to the other player so both have a record; items are clickable links. Off by default. During boss encounters, Mythic+ and PvP the game blocks addon chat, so the summary is only printed in your own chat frame."] },
})

-- 烏拉特克戰鬥結束後自動釋放靈魂（Modules/Encounter_AutoRelease.lua）
Append({
    { type = "header", label = L["Boss Encounters"], retailOnly = true },
    { type = "toggle", label = L["Auto release after Ula'tek"],
      get = function() return ns.UlatekAutoRelease and ns.UlatekAutoRelease.IsEnabled() end,
      set = function(v) if ns.UlatekAutoRelease then ns.UlatekAutoRelease.SetEnabled(v) end end },
    { type = "text", label = L["After a Heroic/Mythic Ula'tek encounter ends (wipe or kill), releases your spirit at the first moment the game allows. Releasing right as the fight ends keeps you on the boss platform; releasing late drops you at the graveyard and you have to run back. Won't auto-release while a self-resurrection such as a Soulstone or Reincarnation is available. On by default."] },
})

-- 探究「標記敦敦」按鈕（Modules/Delves_MarkButton.lua）。
-- ⚠ 這一段是條件加進去的：名字目前只有繁中的「敦敦」，其他語系的叫法還沒查，
-- 硬留一個按了只會 /target 失敗的選項更糟。直接看語系（跟模組的 SUPPORTED 同一道閘）；
-- 舊本體偵測命中時模組不由 QoL 建，所以 get/set 一律先判斷全域在不在。
Page("misc")
if GetLocale() == "zhTW" then
    Append({
        { type = "header", label = L["Delves"], retailOnly = true },
        { type = "toggle", label = L["Show the delve mark button"],
          get = function() return MiliUI_DelveMarkButton and MiliUI_DelveMarkButton.IsEnabled() end,
          set = function(v) if MiliUI_DelveMarkButton then MiliUI_DelveMarkButton.SetEnabled(v) end end },
        { type = "text", label = L["In a Bountiful Delve, once your delve level reaches 3 (Treasure Hunter), an extra button appears on screen: click it to /target the NPC and mark it with a circle (/tm 2). The button can be dragged, but not in combat.|nIf it doesn't appear, type /run MiliUI_DelveMarkButton.Debug() inside the delve to see which check fails."] },
        { type = "button", label = "", text = L["Reset button position"], width = 120,
          onClick = function()
              if MiliUI_DelveMarkButton then MiliUI_DelveMarkButton.ResetPosition() end
          end },
    })
end

-- 遊戲行為 CVar（Modules/GameplayCVars.lua）
Append({
    { type = "header", label = L["Game Behavior (forces CVars, applied on every load)"] },
    { type = "dropdown", label = L["Click ground to clear target"],
      items = {
          { text = L["Don't force (use game setting)"],         value = "ignore" },
          { text = L["Force on (clicking ground clears target)"],   value = "on" },
          { text = L["Force off (clicking ground keeps target)"], value = "off" },
      },
      get = function() return MiliUI_CVarEnforce and MiliUI_CVarEnforce.GetMode("deselectOnClick") end,
      set = function(v)
          if not MiliUI_CVarEnforce then return end
          local old = MiliUI_CVarEnforce.GetMode("deselectOnClick")
          MiliUI_CVarEnforce.SetMode("deselectOnClick", v)
          if old ~= v then ns.AskReload() end
      end },
    { type = "text", label = L["When forced, it's applied on every login/UI reload (deselectOnClick), overriding the game option and values written by other addons."] },
})

-- 介面工具：世界地圖座標、調色盤、巨集視窗、好友名單、拍賣行（Modules/WorldMapCoords.lua、
-- ColorPicker_Tools.lua、MacroFrame_Tools.lua、FriendsList_ClassColor.lua、AuctionHouseFilter.lua）。
-- 舊本體偵測命中時這些全域是舊本體建的（拍賣行那張表沒有 IsEnabled／SetEnabled），
-- 所以 get/set 一律先判斷在不在。
Page("ui")
Append({
    { type = "header", label = L["World Map"] },
    { type = "toggle", label = L["Hide built-in map coordinates"],
      get = function() return MiliUI_WorldMapCoords and MiliUI_WorldMapCoords.IsEnabled() end,
      set = function(v) if MiliUI_WorldMapCoords then MiliUI_WorldMapCoords.SetEnabled(v) end end },
    { type = "text", label = L["Turns off the built-in 'Player Map Coordinates' and 'Cursor Map Coordinates' panels at the bottom left of the world map (worldMapShowPlayerCoords, worldMapShowCursorCoords), both at once. Uncheck to show both. Takes effect immediately, no reload needed."] },
})

-- 小地圖的外部活動連結按鈕（Modules/Minimap_HideExternalEventButton.lua）：只有國服客戶端有
-- 這個框，沒有的客戶端整節不列。暴雪的框在插件載入前就建好了，檔案層判斷得到。
if ns.HideExternalEventButton and ns.HideExternalEventButton.Exists() then
    Append({
        { type = "header", label = L["Minimap"] },
        { type = "toggle", label = L["Hide event link button"],
          get = function() return ns.HideExternalEventButton.IsEnabled() end,
          set = function(v) ns.HideExternalEventButton.SetEnabled(v) end },
        { type = "text", label = L["Hides the button on the edge of the minimap that opens an external event web page. Uncheck to show it again. Takes effect immediately, no reload needed."] },
    })
end

Append({
    { type = "header", label = L["Color Picker"] },
    { type = "toggle", label = L["Color picker toolbar"],
      get = function() return ns.ColorPickerTools and ns.ColorPickerTools.IsEnabled() end,
      set = function(v) if ns.ColorPickerTools then ns.ColorPickerTools.SetEnabled(v) end end },
    { type = "text", label = L["Adds a panel to the right of the game's color picker: type red/green/blue (0-255) and opacity values directly, copy and paste colors (kept after reloads), apply a class color with one click, and it remembers the last 7 colors confirmed with 'Okay'. Works everywhere the game's color picker is used."] },

    { type = "header", label = L["Macro Window"] },
    { type = "toggle", label = L["Taller macro text area"],
      get = function() return ns.MacroFrameTools and ns.MacroFrameTools.IsTall() end,
      set = function(v)
          if not ns.MacroFrameTools then return end
          if ns.MacroFrameTools.SetTall(v) then ns.AskReload() end
      end },
    { type = "text", label = L["Extends the macro window downward so the whole macro is visible at once. The icon grid above is unchanged."] },
    { type = "toggle", label = L["Macro search"],
      get = function() return ns.MacroFrameTools and ns.MacroFrameTools.IsSearch() end,
      set = function(v) if ns.MacroFrameTools then ns.MacroFrameTools.SetSearch(v) end end },
    { type = "text", label = L["Adds a search panel to the right of the macro window that searches the names and text of both general and character macros. Hover a result to see the full text, left-click to pick it up and drop it straight onto an action bar; matching slots on the current tab are highlighted, click one to edit it.|n|cffffd200Search never selects the slot for you: an addon selecting a macro makes the game block macro casting from action bars.|r"] },

    { type = "header", label = L["Friends List"] },
    { type = "toggle", label = L["Class-colored names"],
      get = function() return ns.FriendsClassColor and ns.FriendsClassColor.IsEnabled() end,
      set = function(v) if ns.FriendsClassColor then ns.FriendsClassColor.SetEnabled(v) end end },
    { type = "text", label = L["In the friends list, friends playing World of Warcraft get class-colored names: the name itself for in-game friends, the character name in brackets for Battle.net friends (only those on retail who can be invited to a group). Offline friends are unchanged."] },
    { type = "toggle", label = L["Hide level at max level"],
      get = function() return ns.FriendsClassColor and ns.FriendsClassColor.IsHideMaxLevel() end,
      set = function(v) if ns.FriendsClassColor then ns.FriendsClassColor.SetHideMaxLevel(v) end end },
    { type = "text", label = L["For in-game friends at max level, 'Level N Class' is no longer shown after the name; the name color already tells the class. Requires the class colors above; Battle.net friends never show a level in the list."] },

    { type = "header", label = L["Auction House"], retailOnly = true },
    { type = "toggle", label = L["Current expansion filter"],
      get = function() return MiliUI_AHFilter and MiliUI_AHFilter.IsEnabled and MiliUI_AHFilter.IsEnabled() end,
      set = function(v)
          if MiliUI_AHFilter and MiliUI_AHFilter.SetEnabled then MiliUI_AHFilter.SetEnabled(v) end
      end },
    { type = "text", label = L["Shows a filter option at the top right of the Auction House and applies 'Current Expansion Only' automatically when browsing."] },
})

-- 角色面板的自建功能（Modules/CharacterSheetCommon.lua、CharacterStats.lua、CharacterTitles.lua、
-- StatsHud.lua；2026-10-15 從 MiliUI_Skin 的 Extras 搬來）。
--   * 建不建（自建清單、稱號搜尋）要 /reload：沒有「拆掉」那條路（檔頭）。
--   * 清單的配色／顯示哪些列是「就地編輯」——在角色面板右上角的齒輪裡改，當場看得到；這裡只放
--     總表性的（顯示數值、預設配色、重設）。
--   * 畫面顯示屬性（HUD）全部設定這裡一份、齒輪面板一份，改的是同一張表、全部即時。
Page("charsheet")
local function CS() return ns.CharSheet end
local function CSDB() return ns.db and ns.db.charSheet end
local function HDB() local d = CSDB(); return d and d.hud end
local function ApplyHud() local X = CS(); if X and X.Hud then X.Hud.Apply() end end

local function HudToggle(key, label, desc)
    local out = {
        { type = "toggle", label = label,
          requires = { get = function() local h = HDB(); return h and h.enabled end },
          get = function() local h = HDB(); return h and h[key] end,
          set = function(v) local h = HDB(); if h then h[key] = v and true or false; ApplyHud() end end },
    }
    if desc then out[2] = { type = "text", label = desc } end
    return out
end

local function HudPick(t, key, label, extra)
    local spec = {
        type = t, label = label,
        get = function() local h = HDB(); return h and h[key] end,
        set = function(v) local h = HDB(); if h then h[key] = v; ApplyHud() end end,
    }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

Append({
    -- 永恆只留下面的「畫面上顯示屬性」：清單、齒輪、稱號搜尋在永恆不建（CharacterStats.lua 等的閘）
    { type = "header", label = L["Character Sheet"], retailOnly = true },
    { type = "toggle", label = L["Custom stat list"],
      get = function() local d = CSDB(); return d and d.statsPanel ~= false end,
      set = function(v)
          local d = CSDB()
          if not d then return end
          local old = d.statsPanel ~= false
          d.statsPanel = v and true or false
          if old ~= d.statsPanel then ns.AskReload() end
      end },
    { type = "text", label = L["Split the EllesmereUI way: Item Level / Attributes / Secondary / Tertiary / Attack / Defense, each section collapsible and sortable, values to two decimals, updating in combat. Other settings (colors, which rows to show, on-screen display) are in the gear at the top right of the character sheet. Requires a UI reload."] },
    { type = "dropdown", label = L["Value format"],
      items = function() local X = CS(); return X and X.ValueFormatItems() or {} end,
      get = function() local d = CSDB(); return d and d.statsValueFormat end,
      set = function(v)
          local d = CSDB()
          if not d then return end
          d.statsValueFormat = v
          local X = CS()
          if X then X.NotifyStatsChanged("rating") end
      end },
    { type = "dropdown", label = L["Default colors"],
      items = function() local X = CS(); return X and X.PALETTE_ITEMS or {} end,
      get = function() local d = CSDB(); return d and (d.statsPalette or "miliui") end,
      set = function(v) local X = CS(); if X then X.ApplyPalette(v) end end },
    { type = "text", label = L["'MiliUI' is the pack's own five colors (attributes sand gold, secondary ice blue, tertiary lavender, attack coral, defense celadon); 'Class color' uses the class color for all five sections. Per-section colors are set in the gear panel's edit mode, with the swatch at the right end of each section title."] },
    { type = "custom", label = "", build = function(parent, x, y)
        local reset = W.CreateButton(parent, L["Reset colors"], "normal", 120, 22)
        W.FitButton(reset, 120, 22)
        reset:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 2)
        reset:SetScript("OnClick", function() local X = CS(); if X then X.ApplyPalette("miliui") end end)
        local order = W.CreateButton(parent, L["Reset order and visibility"], "normal", 120, 22)
        W.FitButton(order, 120, 22)
        order:SetPoint("LEFT", reset, "RIGHT", 8, 0)
        order:SetScript("OnClick", function() local X = CS(); if X then X.ResetOrder() end end)
        return 30
    end },
    { type = "toggle", label = L["Title search box"],
      get = function() local d = CSDB(); return d and d.titlesSearch ~= false end,
      set = function(v)
          local d = CSDB()
          if not d then return end
          local old = d.titlesSearch ~= false
          d.titlesSearch = v and true or false
          if old ~= d.titlesSearch then ns.AskReload() end
      end },
    { type = "text", label = L["Adds a search box at the top of the Titles page; the list is sorted by name and filters as you type. Requires a UI reload."] },

    { type = "header", label = L["Stats on Screen"] },
    { type = "toggle", label = L["Show stats on screen"],
      get = function() local h = HDB(); return h and h.enabled end,
      set = function(v) local h = HDB(); if h then h.enabled = v and true or false; ApplyHud() end end },
    { type = "text", label = L["A block of 'Label: value' text on screen that updates in combat. Can be dragged while the character sheet gear panel or Blizzard Edit Mode is open; on release it snaps to other pack frames within 2 pixels."] },
    -- 顯示哪些屬性：一列一個勾選框，右端色票（只在「自訂」標籤顏色時出現）
    { type = "custom", label = L["Stats shown"], build = function(parent, x, y, width)
        local X = CS()
        local Stats = ns.Stats
        if not (X and X.Hud and Stats) then return 0 end
        local ROW = 22
        local ctx = Stats.BuildContext()
        local items = {}
        for i, st in ipairs(X.Hud.STATS) do
            local def = Stats.DefByKey[st.def]
            local name = def and def.label(ctx) or st.key
            local rowY = y - (i - 1) * ROW
            local cb = W.CreateCheckButton(parent, name, function(checked)
                local h = HDB()
                if not h then return end
                h.stats[st.key] = checked
                ApplyHud()
            end)
            cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, rowY - 2)
            cb:SetLabelMaxWidth(width - 24 - 24)
            local sw = W.CreateColorPicker(parent, nil, false, function(r, g, b)
                local h = HDB()
                if not h then return end
                if type(h.colors) ~= "table" then h.colors = {} end
                h.colors[st.key] = { r, g, b }
                ApplyHud()
            end)
            sw:SetPoint("LEFT", parent, "TOPLEFT", x + math.min(width, 230) - 14, rowY - 11)
            items[i] = { st = st, cb = cb, sw = sw }
        end
        local function refresh()
            local h = HDB()
            if not h then return end
            for _, it in ipairs(items) do
                it.cb:SetChecked(h.stats[it.st.key] and true or false)
                it.sw:SetShown(h.colorMode == "custom")
                local c = X.Hud.StatColor(it.st)
                it.sw:SetColor({ r = c[1], g = c[2], b = c[3], a = 1 })
            end
        end
        return #X.Hud.STATS * ROW + 4, refresh
    end },
    HudPick("dropdown", "labelStyle", L["Label"], { items = function() local X = CS(); return X and X.HUD_LABEL_ITEMS or {} end }),
    HudPick("dropdown", "valueFormat", L["Value format"], { items = function() local X = CS(); return X and X.ValueFormatItems() or {} end }),
    { type = "text", label = L["Primary stat, Stamina, Attack/Spell Power and Armor have no percentage and are always shown as whole numbers."] },
    HudToggle("percentSign", L["Show percent sign"])[1],
    HudToggle("hideZero", L["Hide stats at 0"])[1],
    { type = "text", label = L["Secondary and tertiary stats only. In combat, when values can't be read, the last out-of-combat result is kept."] },
    HudPick("dropdown", "colorMode", L["Label color"], { items = function() local X = CS(); return X and X.HUD_COLOR_ITEMS or {} end }),
    { type = "text", label = L["'Section color' follows that section's color in the stat list (including colors you changed there); 'Custom' gives each stat its own swatch, at the right end of the rows above."] },
    HudToggle("valueColored", L["Value uses label color"])[1],
    HudPick("slider", "fontSize", L["Font size"], { min = 8, max = 24, step = 1 }),
    HudPick("dropdown", "outline", L["Outline"], { items = function() local X = CS(); return X and X.HUD_OUTLINE_ITEMS or {} end }),
    HudToggle("shadow", L["Text shadow"])[1],
    HudPick("slider", "scale", L["Scale"], { min = 0.6, max = 2, step = 0.05 }),
    HudToggle("backdrop", L["Background"])[1],
    { type = "text", label = L["HUD skin: 0.102 gray background, 1px class-colored border."] },
    HudPick("dropdown", "when", L["Show when"], { items = function() local X = CS(); return X and X.HUD_WHEN_ITEMS or {} end }),
    { type = "button", label = "", text = L["Reset position"], width = 120,
      onClick = function() local X = CS(); if X and X.Hud then X.Hud.ResetPosition() end end },
})

ns.QoLPages = PAGES
ns.QoLControls = PAGE_CONTROLS   -- [頁 id] = spec 清單

-- spec 自帶 get/set，ctx 只是轉接
local ctx = {
    get = function(spec) if spec.get then return spec.get() end end,
    set = function(spec, v) if spec.set then spec.set(v) end end,
    apply = function() end,
}

------------------------------------------------------------
-- 內容建構：標題＋子分頁鈕列＋各子頁（各自捲動）。兩個宿主都叫這一支。
--   container  宿主給的框（本體分頁框，或自己的視窗）
--   width      視窗寬（本體與獨立視窗都是 780）
-- 回傳 refresh（每次切進來重讀目前子頁的值）
--
-- 子分頁鈕跟本體「效能監控」頁的 CPU／記憶體同一套（accent-hover ＋ ButtonGroup 高亮）。
-- 子頁第一次切進去才建；上次看的子頁記在 db.optionsPage，下次打開直接回到那頁。
------------------------------------------------------------
local SIDE     = 16
local SUB_Y    = -44          -- 子分頁鈕列
local SUB_H    = 22
local SUB_MINW = 76
local SUB_PAD  = 20
local PAGE_TOP = -74          -- 子頁內容起點

function ns.BuildBody(container, width)
    width = width or 780
    local formW = width - 80          -- 捲動內容寬度（扣掉左右留白與捲軸），同本體的 FORM_W

    local title = W.CreateSectionTitle(container, L["Quality of Life"], width - 32)
    title:SetPoint("TOPLEFT", SIDE, -14)

    local pages = {}                  -- [id] = { frame, refreshers }
    local current

    local function BuildPage(id)
        local holder = CreateFrame("Frame", nil, container)
        holder:SetPoint("TOPLEFT", 12, PAGE_TOP)
        holder:SetPoint("BOTTOMRIGHT", -8, 10)
        local scroll = W.CreateScrollFrame(holder)
        local content = CreateFrame("Frame", nil, scroll.child)
        content:SetPoint("TOPLEFT")
        content:SetSize(formW, 1)
        local height, refreshers = ns.Controls.Build(content, PAGE_CONTROLS[id], ctx, 4, -4, formW)
        content:SetHeight(height + 20)
        scroll:SetContentHeight(height + 20)
        local pg = { frame = holder, refreshers = refreshers }
        pages[id] = pg
        return pg
    end

    local function RefreshCurrent()
        local pg = current and pages[current]
        if not pg then return end
        for _, fn in ipairs(pg.refreshers) do fn() end
    end

    local function ShowPage(id)
        W.CloseDropdowns()
        for pid, pg in pairs(pages) do
            if pid ~= id then pg.frame:Hide() end
        end
        local pg = pages[id] or BuildPage(id)
        current = id
        if ns.db then ns.db.optionsPage = id end
        pg.frame:Show()
        RefreshCurrent()
    end

    local prev, buttons, byId = nil, {}, {}
    for _, d in ipairs(PAGES) do
        local b = W.CreateButton(container, d.label, "accent-hover", SUB_MINW, SUB_H)
        b.id = d.id
        local fs = b:GetFontString()
        if fs then ns.P.Size(b, math.max(SUB_MINW, math.ceil(fs:GetStringWidth()) + SUB_PAD), SUB_H) end
        if prev then
            b:SetPoint("TOPLEFT", prev, "TOPRIGHT", 4, 0)
        else
            b:SetPoint("TOPLEFT", SIDE, SUB_Y)
        end
        buttons[#buttons + 1] = b
        byId[d.id] = b
        prev = b
    end
    local highlight = W.CreateButtonGroup(buttons, ShowPage)

    local first = ns.db and ns.db.optionsPage
    if not (first and PAGE_CONTROLS[first]) then first = PAGES[1].id end
    highlight(byId[first])
    ShowPage(first)

    return RefreshCurrent
end

------------------------------------------------------------
-- 「需要重載」的設定改動後問一聲。父層是目前的宿主視窗（ns.Host.Frame），
-- 宿主一場只會是一種，但還是照父層各建一顆，免得掛到錯的視窗上。
------------------------------------------------------------
local reloadPopups = {}
function ns.AskReload()
    local parent = ns.WidgetsEnv.PopupParent()
    if not parent then return end
    local popup = reloadPopups[parent]
    if not popup then
        popup = W.CreateConfirmPopup(parent, 300,
            L["This setting needs a UI reload to take full effect. Reload now?"],
            function() ReloadUI() end)
        reloadPopups[parent] = popup
    end
    popup:Show()
end
