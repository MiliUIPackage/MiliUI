---
name: wow-1217-api-changes
description: "12.1.7（120107，2026-12-01 上線）對插件有影響的 API 變動與套組受影響清單：Forever 程式碼合回 Mainline、單位提示行開始標 UnitLevel／UnitType（玩家專精行＝UnitType）、GUID spawnID 混淆、TOC [Game] 整行跳過（Plumber 中招）、74 個 FrameXML 全域改 mixin（Mail/ProfessionsBook/GameTime/ComboFrame 等，MiliUI_Skin 與 Postal 斷）、GetFrameStrata 新秘密 aspect、LossOfControl 秘密、DamageMeter specIconID 變秘密、Edit Mode 新系統與 enum 位移；暴雪 bug：聊天封鎖中戰網密語 BNIsSelf 收到秘密值（MiliUI/Fix 迴避，12.2 已修）、拾取記錄重開報 GetSortedInfoForDrop Usage（OnHide 重複定義，無害、不修）；2026-11-08 掃完"
metadata:
  node_type: memory
  type: project
  originSessionId: 2d80987c-c4e3-424a-89fb-cfa83a4ad3f9
  modified: 2026-12-18T00:00:00.000Z
---

12.1.7「世界之核的回響」2026-11-08 時仍在 PTR（最新 PTR build 70668 於 10-29；Gethe／Ketho 的 `12.1.7` tag 是 build 70740），
TOC `120107`，上線日只寫 Autumn 2026。套組 76 支 TOC 只有 Plumber 已列 120107，**上線時要跑 `wow-toc-interface-bump`**。

**本質**：12.1.7 是把 WoW Forever（Camelot／1.60.1）程式碼合回 Mainline 的那一版 —— 1903 檔變動，暴雪 TOC 全部
`Blizzard_X_Mainline.toc`→`Blizzard_X.toc`＋`AllowLoadGameType`，多出 `Camelot/`、`WoWHack/` 資料夾、手把 UI（Gamepad／
SmartNavigation／SoftCursor）。API 文件新增 219 函式／37 事件，但大半是 Forever 專屬（寵物快樂度、技能線、武器技能、
防禦、`SecretWhenUnitStatsRestricted` 那 65 處）在正式服沒意義。wiki 只列兩條是因為真正影響插件的就那兩條＋1.60.1 繼承的安全變動。

**官方硬規則**
- **GUID 混淆**：cast／creature／vehicle／pet／gameobject 的 serverID 與 spawnID 改混淆值，同一 session 穩定唯一，不能跨客戶端比對、
  不能存檔；字串格式不變，npcID 照拆。「未來 build 才開放測試」。套組只有 MRT BossWatcher 用 spawnID 算出生時間／順序會變亂數（不崩）；
  自製插件沒有存 creature GUID 的（MDM 存的是玩家 GUID，不在混淆範圍）。
- **TOC `[Game]`／`[Family]` 不再展開、整行跳過**（`[AllowLoadGameType …]` 條件式照常）。`Plumber.toc:74`
  `Modules\GameTooltipExtension_[Game].xml [AllowLoadGameType standard, camelot]` 整行消失 ⇒ 該模組在 12.1.7 靜默不載入；
  上游 1.9.6d 還沒修。修法：拆成 `_Standard.xml [AllowLoadGameType standard]`＋`_Camelot.xml [AllowLoadGameType camelot]` 兩行。
- 繼承 1.60.1 的安全變動（12.1.7 文件已確認）：
  - `GetFrameStrata` 加 `SecretReturnsForAspect = { Enum.SecretAspect.FrameStrata }`（新 aspect，值 16777216）：帶此 aspect 的框回秘密字串。
    `X:SetFrameStrata(Y:GetFrameStrata())` 直接傳遞大概沒事；**查表比較會炸**：`MiliUI_Minimap/Map/Buttons.lua:679-680`
    `STRATA_RANK[frame:GetFrameStrata()]`、`MiliUI_UnitFrames/Elements/Portrait.lua:214/218` `STRATA_ORDER[...]`。哪些框帶這個 aspect
    文件沒寫，要實機驗（推測跟秘密錨點一樣沿錨定鏈傳染）。
  - `C_LossOfControl.GetActiveLossOfControlData(ByUnit)` 加 `SecretWhenLossOfControlRestricted`（新秘密類別）。
  - `C_DamageMeter` 的 `specIconID` 從 `NeverSecret` 改 **`SecretValue`**（`DamageMeterCombatSource` 與 `DamageMeterCombatSpellUnitDetails` 兩處；2026-12-08 拿 12.1.5 與 live 的文件 diff 確認，整份只差這兩行）。守衛本來就有、不會報錯，但**上線後的實際症狀是 MDM 一開打整排專精圖退成職業圖、脫戰變回來**（戰鬥中 GUID 也是秘密值，兩條路一起斷）；2026-12-08 改成戰鬥中照職業推專精，見 [[project-mdm-spec-icons]]。
  - 副本外 `SendChatMessage("EMOTE")` 要硬體事件；試玩帳號不能送 addon message；首戰中小地圖旋轉值秘密（套組沒讀）。
  - 放寬：`C_UnitAuras.GetUnitAuras`／`GetPlayerAuraBySpellID` 的 unit 參數拿掉 `NeverSecret`（可餵秘密 unit token）；
    `HIDDEN_GROUP_BUFF_LIST_SIZE`／`GROUP_BUFF_VISUAL_ALERT_LIST_SIZE` 32→128；PvP `honorLevel` 變 NeverSecret；
    新事件 `PLAYER_PVP_FLAG_CHANGED(isPvpFlagged)`。

**單位提示的行開始標型別（2026-12-06 上線後補；修正後實機確認提示看得到種族／專精／職業，型別值本身沒 dump 過）**：`TooltipDataLineType.UnitLevel／UnitType／UnitThreat` 12.1.0 就定義了、
12.1.5 實機全標 None；12.1.7 暴雪自己的 `Blizzard_GameTooltip/WoWHack/GameTooltipWoWHackAuras.lua` 照這三型別 `AddLinePreCall` 藏行 ⇒ C 端開始標了。
玩家的「專精 職業」行（`TOOLTIP_UNIT_SPEC_CLASS`）落在 **UnitType**（跟 NPC 的類型行同一格）。**照「UnitType＝生物類型行、整行丟」寫的程式會把專精吃掉**：
MiliUI_Tooltip 重繪面板 `ReadUnitRows` 中招（玩家回報「看不到天賦」），已改成玩家的 UnitType 行含職業名就當專精候選。
GlobalStrings 的單位格式字串 12.1.5→12.1.7 沒變；專精 API（`GetInspectSpecialization` 等）簽章也沒變。

**全域改 mixin（掛勾會斷）**：74 個 FrameXML 全域刪除、25 個 mixin 改名。對照：`InboxFrame_Update`→`InboxMixin:Update`、
`OpenMail_Update`→`OpenMailMixin:Update`、`OpenMail_Delete/Reply/ReportSpam`→`OpenMailDelete/Reply/ReportSpamMixin`、
`FormatProfession`／`ProfessionsBookFrame_Update`→`ProfessionsBookFrameMixin:FormatProfession/:Update`、`GameTimeFrame_*`→`GameTimeFrameMixin`、
`ComboFrame_*`→`ComboFrameMixin`、`InspectPaperDollFrame_*`→`InspectPaperDollFrameMixin`、`FCFDock_OnLoad`→`GeneralDockManagerMixin`／
`FloatingChatFrameDockMixin`、`FCFClickAnywhereButton_*`→`FloatingChatFrameClickAnywhereButtonMixin`、`EyeTemplateMixin`→`LFGEyeTemplateMixin`、
`RaidFrameMixin`／`RaidInfoFrameMixin` 刪、`ActionButtonUtil.GetActionBarsForSpell` 等 5 個刪、`AccountStoreUtil.*` 刪。
套組 457 個 `hooksecurefunc` 目標全掃，**只斷兩個**：`MiliUI_Skin/Skins/Mail.lua:760-761`（`Hook()` 找不到就 `E.Missing` 靜默，信箱皮不再重套）、
`MiliUI_Skin/Skins/ProfessionsBook.lua:507`（同樣靜默）。**Postal 硬斷**：Select／DoNotWant／CarbonCopy 用 AceHook `RawHook("InboxFrame_Update")`
→「Attempting to hook a non existing target」，`OpenAll.lua:401` 直呼也 nil。
**2026-11-22 已修**（未實機）：`MiliUI/Fix/Postal_MailMixinGlobals.lua` 把全域接回來，且把 `InboxFrame.Update`／`OpenMailFrame.Update` 換成「經過該全域再進原實作」的轉呼叫——只補全域不夠，暴雪呼叫的是框架方法，勾子永遠不會被叫到；只在 Postal 載入時才接。`MiliUI_Skin/Skins/Mail.lua` 的 Hook 改成先認框架方法。同類全域改 mixin 的第三方硬斷照這個橋接法修。
全域 API 改名 8 個：`AbandonSkill`→`C_SkillInfo.AbandonSkill`、`BNSetBlocked`→`C_BattleNet.SetBlocked`、`GetPetFoodTypes`→`C_PetInfo`、
`SetBarSlotFromIntro`→`C_SpellBook`、`C_PaperDollInfo.CanCursorCanGoInSlot`→`CursorCanGoInSlot`（Plumber `LegionRemix_Core.lua:1324` 裸呼叫）、
`C_TransmogOutfitInfo.GetWeaponOptionsForSlot/SetViewedWeaponOptionForSlot`→`GetOptionsForSlot/SetViewedOptionForSlot`（Plumber 有退路）、
`C_CatalogShop.ConfirmHousingPurchase`→`ConfirmVCProductPurchase`。事件改名：`PET_SPELL_POWER_UPDATE`→`PET_STATS_UPDATE`、
`VIEWED_TRANSMOG_OUTFIT_SLOT_WEAPON_OPTION_CHANGED`→`…_SLOT_OPTION_CHANGED`、`EXTERNAL_EVENT_LAUNCH_URL_FAILED`→`…_RESULT`。
結構欄位：LootHistory `lootListID`→`lootListKey`（`MRT/LootHistory.lua:162` 會讀到 nil）；Cooldown `SetSwipeTexture` 的 texture 可 nil；
`PlayerLocation GetName` 改 MayReturnNothing。

**框架重排**
- 小地圖：`MinimapCluster.InstanceDifficulty` 從 XML 改在 `MinimapClusterMixin:OnLoad` 用 Lua 建（鍵名不變）；ZoneTextButton／GameTimeFrame／
  MailFrame／Indicator 抽成模板；新 `ExternalEventURLButton`、`GamepadButtons`。MiliUI_Minimap 用到的鍵全在。
- 排隊眼睛 `QueueStatusButton` 脫離 MicroMenu，變 Edit Mode 系統 **GroupFinder**（parent UIParent，`EditModeGroupFinderSystemTemplate`）；
  `MicroMenuMixin:SetQueueStatusScale/UpdateQueueStatusAnchors` 刪。
- Edit Mode：新系統 `MainActionBarEndCap`(26)／`GroupFinder`(27)／`SwingTimer`(29)／`GamepadMainActionBar`(30)，**`LossOfControl` 26→28**；
  `EditModeAccountSetting` 新 `ShowGroupFinder`=35、`ShowLossOfControl` 35→36、`ShowSwingTimer`=37；UnitFrame 新設定 `UseHorizontalLayout`／
  `GrowDirection`（首領框，`Enum.BossFrameGrowDirection`）；PRD 新 `AllowMouseoverThrough`。`layoutInfo.interfaceStyle`
  （`Enum.InputDeviceInterfaceType.Mkb/Gamepad`）新欄位，預設版面依裝置分開；`EditModePresetLayouts.lua` 改 969 行。套組四處都走 Enum 名字，安全。
- 單位框：PlayerFrame／TargetFrame 新 `LevelBackgroundCircle`、`PvpBackgroundIcon`；`BossTargetFrameContainerMixin` 可橫排；
  CompactUnitFrame 新 `PlayerLevelDiffFrame`（`NameplateLevelFrame`）、名字一律走 `GetUnitName`。
- `StatusTrackingBar` 整組搬出 `Blizzard_ActionBar` 成獨立 addon（函式名不變）。`ChatFrameTemplate` 的 `ScrollToBottomButton` 無條件讀取
  還在（`ChatFrameOverrides.lua:47`），12.1.5 的 XML 修補繼續需要。ObjectiveTracker +299 行全是 gamepad SmartNavigation。

**可用的新東西**：`C_CVar.SetTempCVar/RemoveTempCVar`；`C_Spell.GetItemCooldown(itemID)`→SpellCooldownInfo（12.1.5 拔掉的回來了，
AllowedWhenTainted）；`C_Build.GetGameFamily()/GetGameType()`；`GLOBAL_REGION_MOUSE_DOWN/UP(region, button)` 事件與 ScriptRegion
`FocusEnter/FocusExit/MouseDown/MouseUp`；`UnitHasEffectivelyTankAura`、`UnitIsInInteractRange`、`UnitHasMouseoverHighlight`、
`GetNextAvailableRaidTargetMarkerIndex`、`C_PartyInfo.CanPromoteToLeader`、`C_EditMode.GetEditModeDefaultLayout`、`UIReload()`、
`C_Item.DeleteItem`、`C_DateAndTime.IsDayTime`＋`DIEL_CYCLE_CHANGED`、`C_QuestLog.GetQuestTimers`、ModelScene actor
`SetModelByUnitCreatureDisplayID`、全域 `import`（取代 `require`）。CooldownViewer info 多 `displaySpellID`（最高階 rank；正式服等於 spellID）。
CVar 新：`showSwingTimer`、`spellBookHideFlyouts`、`ShowAllSpellRanks`、`displayFreeBagSlots`、`showKeyring`、`categorizeTrainerUI`；
刪：`SSAOType`、`useShadowMapping`、`volumeFog*`（套組沒引用）。`nameplateMaxVerticalDistance` 不在這版 cvar 清單。

**2026-12-02 上線前一天重掃**（Gethe `live` 分支已指向 `12.1.7` tag，build 71240）：全套組 TOC 用 `bump_toc.py --target 120107` 加上 120107。
用腳本把兩版的「頂層全域函式／全域表／XML `name=`／parentKey／API 文件函式與事件」差集掃過全套組（旗艦版資料夾 Classic／Cata／Mists／Camelot 要排除，不然滿地假陽性），
**比 11-08 多抓到「具名框改 parentKey」這一類**——只掃 `hooksecurefunc` 目標抓不到：
- 專業書：`PrimaryProfession1/2`、`SecondaryProfession1-3`、`ProfessionsContentFrame` 全域名沒了，改 `ProfessionsBookFrame.ProfessionsContentFrame.<同名 key>`；
  parentKey 改大小寫 `professionName`→`ProfessionName`、`statusBar`→`StatusBar`、`rank`→`Rank`；等級條裝飾 `$parentBGLeft` 等改成條上的 key（`BGLeft`／`BGMiddle`／`BGRight`／`capLeft`／`capRight`）；
  `$parentIconBorder`→key `IconBorder`；`CircleMask` 與技能鈕的 `$parentNameFrame` 整個拿掉；`SpellButton1/2`、`IconTexture` 兩版都有。`MiliUI_Skin/Skins/ProfessionsBook.lua` 已改成先 parentKey 後全域（未實機）。
- 信箱：`InboxPrevPageButton`／`InboxNextPageButton`→`InboxFrame.PrevPageButton`／`.NextPageButton`（Mail.lua 已兩邊都認）。
- 已修：Plumber TOC `[Game]` 拆兩行、MRT `lootListKey`（各有 `.claude/patches/` 重套腳本＋check_forks 守門）、兩處 strata 查表加 `issecretvalue` 守衛。
- 沒修（影響小）：Plumber `LegionRemix_Core.lua:1324` 的 `C_PaperDollInfo.CanCursorCanGoInSlot`（軍臨天下 Remix 專用）；MRT BossWatcher 的 spawnID。
其餘命中都是註解或經典版分支（`ToggleTalentFrame`、`OpacitySliderFrame`、`WOW_PROJECT_*_CLASSIC` 在正式服本來就沒有）。

**暴雪自己的 bug：聊天封鎖中收到戰網密語報 `AccountUtil.lua:81: Usage: BNIsSelf(presenceID)`（2026-12-15）**：
12.1.7 新的「名稱遮蔽」讓聊天框算寄件人名字時走 `GetWhisperDisplayName → BNet_GetAccountNameForDisplay → BNIsSelf(bnSenderID)`；
`CHAT_MSG_BN_WHISPER(_INFORM)` 是 `SecretInChatMessagingLockdown`、bnSenderID 沒標 NeverSecret ⇒ 首領戰／整趟鑰石／PvP 對戰中是秘密值，
而 `BNIsSelf` 是沒進 API 文件的舊式全域、**未污染的暴雪程式也傳不進去**。辨認法：`Usage:` 格式＝函式本身不收秘密值；
污染造成的是 "Secret values are only allowed during untainted execution"。處理器中斷在名字那行 ⇒ 回覆對象與密語音效那一則本來就沒了。
12.2 PTR（71371）改用新的 `C_BattleNet.IsSelf`（AllowedWhenUntainted）。套組的迴避在 `MiliUI/Fix/Blizzard_BNWhisperLockdown.lua`：
封鎖期間把 CHAT_FRAMES 上這兩個事件退訂、解除後只訂回自己退掉的；有 `C_BattleNet.IsSelf` 就整支不做事（未實機）。
同一路徑上右鍵／左鍵點戰網名字的連結會先在 `ItemRefHandlersShared.lua` 自己的 `BNIsSelf`／`BNIsFriend` 炸，行號不是 81。

**暴雪自己的 bug：拾取記錄重新彈出時報 `LUA_WARNING: bad argument #1 … Usage: C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)`（2026-12-18 讀原始碼查出，沒有實機重現）**：
堆疊是 `LOOT_HISTORY_GO_TO_ENCOUNTER → Show → OnShow → OpenToEncounterInternal → ScrollToBegin → InvokeInitializers`，整條沒有插件。
12.1.7 的手把支援在 `Blizzard_FrameXML/Mainline/LootHistory.lua:624` **又定義一次 `LootHistoryFrameMixin:OnHide`**，蓋掉 :351 原本那份
（清 ScrollBox 資料、清 `selectedEncounterID`、停百點動畫、退訂只在顯示時要聽的事件）；12.1.5 只有一份，12.2 PTR（71509）還是兩份。
⇒ 關窗後舊清單與捲動位置都留著；之後 `LOOT_HISTORY_CLEAR_HISTORY` 只把 `selectedEncounterID` 清成 nil、不清清單；下一次掉落重開時
`ScrollToBegin()` 排在 `self.selectedEncounterID = encounterID` 之前，捲動位置不是 0 就會拿 nil 首領編號重畫舊列。
**無害**：錯誤被 `secureexecuterange` 逐列隔開，緊接著的 `DoFullRefresh` 會用對的編號整份重建。
**不修**：要補就得從插件清 ScrollBox／寫 `selectedEncounterID` 或換 OnHide，整趟刷新會變髒，列上 shift 點物品貼連結會染到聊天框
（理由同 `MiliUI_QoL/Modules/GroupLootHistory_AutoClose.lua` 檔頭；那個檔頭寫的「OnHide 會清資料」在 12.1.7 因此暫時不成立，做法不用改）。

**比對法**照 [[wow-1215-api-changes]]，但 partial clone 別用 `git cat-file --batch` 逐 blob 抓（600 秒跑不完），
`git worktree add --detach ../wus-old 12.1.5` 一次 checkout 再 grep；hook 核對要把 `function Obj:method` 正規化後用 comm，
macOS sed 不吃 `\s`，用 perl。

相關：[[wow-1215-api-changes]]、[[wow-121-secret-values]]、[[wow-forever-vs-retail-api]]、[[project-local-addon-forks]]、
[[project-miliui-skin]]、[[project-miliui-minimap]]、[[project-miliui-damagemeters]]
