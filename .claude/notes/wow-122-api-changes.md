---
name: wow-122-api-changes
description: 12.2.0「Eclipse」（TOC 120200，2026-12-07 仍在 PTR）對插件有影響的 API 變動與套組受影響清單：秘密值新增 Quantity 標記（StatusBar／TexCoord／曲線／FormatNumber 只收血量能量吸收類秘密值，層數／充能／冷卻／傷害統計金額被擋）、SetDesaturated 不收秘密布林、冷卻管理器的框戰鬥中拒絕插件存取、LUA_WARNING 移除改 SCRIPT_ERROR、提示框五支方法標保護、編輯模式首領框索引 6→9、法術資料永遠已載入。PTR 快照，上線前要重比一次
metadata:
  node_type: memory
  type: project
  originSessionId: f23139bf-1f4f-41ac-a33c-d54eb19fa8b4
  modified: 2026-12-07T01:00:47.954Z
---

12.2.0「Eclipse」TOC `120200`，wiki 寫 Winter 2026/2027 上線。**這份是 2026-12-07 的 PTR 快照**：依據 Gethe/wow-ui-source 的
`12.1.7..12.2.0` 兩個 tag 比對 `Blizzard_APIDocumentationGenerated`（71 檔，+2381／−1057），第一個 PTR build 是 71269。
warcraft.wiki.gg 的 `Patch_12.2.0/API_changes` 當時還是空殼（Summary 只有「...」），暴雪也還沒貼官方 API 說明。
**以下凡是「文件這樣寫」的都還沒實機驗證；套組還沒改任何一行。**

**上線前重比的做法**（[[wow-1217-api-changes]] 同一套）：
`git fetch --depth 1 --filter=blob:none origin tag 12.1.7 tag 12.2.0` 之後
`git diff 12.1.7 12.2.0 -- Interface/AddOns/Blizzard_APIDocumentationGenerated`，拿結果對這份筆記逐條看有沒有變。
⚠ blobless clone 不要跑 `git grep <tag>`（逐檔懶抓，會卡好幾分鐘）；要 grep 就先 `git checkout <tag> -- <資料夾>` 一次抓齊。
也回頭看 wiki 那頁與 Resources 的官方貼文有沒有補上。

## 一、秘密值新增「標記」：Quantity（最大的一條）

新列舉 `Enum.SecretTag`（目前只有 `Quantity = 0`）、新全域 `hassecrettag(value, tag)`、`secretwrapwithtag(tag, ...)`（後者插件端不能拿來洗標記：已是秘密的值原樣回傳）。
新的參數規則 `SecretArguments = "AllowedWhenTaintedIfTagged"`＋`SecretArgumentsRequiredTags = { Quantity }` ——
**插件端只能傳「帶 Quantity 標記」的秘密值**，沒標記的秘密值被擋。

改成要標記的函式（12.1.7 是 AllowedWhenTainted 或 AllowedWhenUntainted）：
- `StatusBar:SetValue`、`:SetMinMaxValues`、`:SetStatusBarDesaturation`
- `Texture:SetTexCoord`、`:SetRotation`、`:SetDesaturation`、`:SetRadialProgressBarPercent`、`:SetSpriteSheetCell`
- `Curve:Evaluate`、`ColorCurve:Evaluate`／`:EvaluateUnpacked`、`NumericFormatter:FormatNumber`
  （這三類原本是 AllowedWhenUntainted，**對插件是放寬**：帶標記的秘密 x 現在可以直接餵曲線，[[wow-121-secret-values]] 的
  「Curve:Evaluate 不收秘密 x」要跟著改寫）

**反向收緊**：`Texture:SetDesaturated`、`StatusBar:SetStatusBarDesaturated`（布林版）從 AllowedWhenTainted 變 AllowedWhenUntainted ——
插件不能再傳秘密布林。

帶 Quantity 標記的回傳值，**全名單只有兩個檔**：
- `UnitDocumentation`（18 處）：`UnitHealth`／`HealthMax`／`HealthMissing`／`HealthPercent`／`UnitPercentHealthFromGUID`、
  `UnitPower`／`PowerMax`／`PowerMissing`／`PowerPercent`／`UnitPartialPower`、`UnitGetIncomingHeals`／`TotalAbsorbs`／`TotalHealAbsorbs`、
  `UnitStagger`、`UnitThreatPercentageOfLead`、`UnitDetailedThreatSituation` 的 scaledPercentage／rawPercentage／rawThreat。
- `UnitHealPredictionCalculator`（22 處）：幾乎全部 getter。

**沒有標記的**（＝12.2 餵不進上面那些函式）：光環層數（applications）、法術充能數、冷卻／倒數物件的
`EvaluateRemainingPercent` 等、`C_DamageMeter` 的金額（`SecretWhenInCombat`，無標記）、新的 `UnitPredictedPowerCost`／`UnitPowerAfterPredictedCost`。
Twintop 的 12.2-ptr 議題（TwintopInsanityBar#1067）實測同一結論：「層數、充能數、施法次數、冷卻時間戰鬥中不能再填長條」。
`StatusBar:SetTimerDuration`、`Cooldown:SetCooldownFromDurationObject`、`FontString:SetText`、`SetAlpha` 類**不在差異裡**，照舊。

## 二、其他安全面變動

- `Enum.ScriptObjectAccessRestriction` 從 1 個變 3 個：新增 `DenyTaintedAccessWhenCooldownsAreSecret`（2）、
  `DenyTaintedAccessInCombatLockdown`（4）。哪些框被掛上文件沒寫；Twintop 實測「冷卻管理器的 item 框戰鬥中讀不到」。
- `SPELL_ACTIVATION_OVERLAY_SHOW`／`_HIDE` 加 `SecretWhenAurasRestricted`：戰鬥中 spellID 是秘密。套組沒人用。
- `GameTooltip` 五支方法新標 `IsProtectedFunction`：`SetPadding`、`ClearPadding`、`SetMinimumWidth`、`SetText`、`AddFontStrings`。
  實際效果（只在戰鬥中？只對保護框？）文件看不出來，**要 PTR 實測**。
- `LUA_WARNING` 事件與 `C_ScriptWarnings` 整個移除，換成 `C_ScriptErrors.Add(errorType, msg, stack, locals)`＋`SCRIPT_ERROR` 事件
  （`Enum.ScriptErrorType`：Xml／Lua／Toc／Runtime）。註冊不存在的事件會報錯。
- 新的秘密判定 `SecretWhenUnitPredictedPowerCostRestricted`；`UnitFullName`／`UnitNameUnmodified` 的判定從
  `UnitIdentityRestricted` 換成 `UnitNameIdentityRestricted`（名字身分獨立一條）。
- `Region:Signal(argument)`＋`SetOverrideBindingSignal(owner, isPriority, key, frameName, argument)`：按鍵綁定直接對框發訊號（新機制，用途待看）。
- `Enum.UnitTokenType` 從文件移除（372 行）。

## 三、移除／改名／位移

- 移除：`C_BattleNet.SetCustomMessage`、`BN_CUSTOM_MESSAGE_CHANGED`／`_LOADED`、`SETTINGS_HEADER_TEXT_UPDATE`、`LUA_WARNING`。
- **法術資料永遠已載入**：`SPELL_TEXT_UPDATE`、`TRAINER_SERVICE_INFO_NAME_UPDATE` 不再觸發（保留可註冊）；`C_Spell.RequestLoadSpellData`
  會在回傳前同步發 `SPELL_DATA_LOAD_RESULT`；`IsSpellDataCached` 等於「法術存在」。
- 聊天：`SendAddonMessage`／`SendAddonMessageLogged` 的 chatType 型別改 `ChatType`、文件標非 nilable（預設 PARTY）；
  新增 `C_ChatInfo.IsSendableAddonMessageType`；兩個頻道事件 payload 尾端多 `senderGUID`。
- 編輯模式列舉：`EditModeUnitFrameSystemIndices.Boss` 6→**9**（6 改名 `LegacyBoss`）；單位框設定加 `Visibility`（25）、`Orientation`（26）；
  快捷列設定加彈出列五項（10–14）；個人資源條 `AllowMouseoverThrough`→`DeprecatedAllowMouseoverThrough`＋新 `AllowTargeting`（16）；
  `BossFrameGrowDirection` 加 Up／Down；`EditModeSettingDisplayType` 加 Divider。
- `Enum.Cursormode` 44 之後全部位移（插入 HoldingHandAdd／Remove 等，93→103 個）——用名字的沒事，寫死數字的會錯。

## 四、新 API（可以拿來用的）

- `UnitPredictedPowerCost(unit, powerType, unmodified)`、`UnitPowerAfterPredictedCost(...)`：只認 player／pet／vehicle。
- `C_Spell.GetSpellDispelType`／`GetSpellDispelTypeInfo`／`GetSpellMechanic`／`GetSpellMaxApplications`（靜態最大層數）。
- 治療預測：`GetEffectiveHealth`／`GetEffectiveHealthPercent`／`EvaluateEffectiveHealthPercent`、`GetTotalModifiedMaxHealthPercent`；
  `GetDamageAbsorbs`／`GetHealAbsorbs`／`GetIncomingHeals` 尾端多回 `overflow`（超出夾限的量）。
- `GetNumBossTokens()`、`Region:GetWindow()`、`EditBox:SetReadOnly`／`IsReadOnly`、
  `Texture:SetTextureSliceShrinkMode`（Scale／Slice，九宮格小於原圖時角落要不要保持原尺寸；AuraContainer 的 slice 也收 `shrinkMode`）。
- `C_Item.GetItemSetFlags`、`C_SeasonInfo.SeasonUsesPrimaryAffixScoring`；M+ 記錄多 `specID`／`specializationID`；
  拍賣場／提示的物品鍵多 `craftedSecondaryStat1/2`（可依副屬性搜拍賣）。
- 新系統：`C_TrainingRoom`、`C_MultiSelectUI`、房屋的 Guestbook／Showcase／DecorMode（跟套組無關）。

## 五、套組受影響清單（2026-12-07 掃的，全部未修、未實機）

確定會壞：
- `!BugGrabber/BugGrabber.lua:441` 與 `MiliUI/Options/BossTrace.lua:655/665/720` 註冊 `LUA_WARNING`。BossTrace 是自己的，要改成
  `SCRIPT_ERROR`（或用版本／pcall 閘）；BugGrabber 等上游，沒跟上再補 Fix。

照文件會被擋、要上 PTR 確認：
- **MiliUI_CooldownManager**（最重）：`Core/StackGate.lua`（層數閘條 669／803／826）、`Modules/Pips.lua:704-706`、`Modules/Custom.lua:567`
  （層數段條）與 `:971`（秘密值 SetDesaturation，有 pcall 所以不崩但會失效）、整個「讀暴雪冷卻管理器 item 框」的引擎契約
  （`DenyTaintedAccessWhenCooldownsAreSecret`）。資源條（UnitPower）、施法條（SetTimerDuration／明文比例）照理沒事。
- **MiliUI_DamageMeters**：`Meter/Rows.lua:75-76`、`Breakdown.lua`、`Tooltip.lua` 把 `C_DamageMeter` 的秘密金額餵 `SetMinMaxValues`／`SetValue`。
  文件上金額沒有 Quantity 標記 ⇒ 戰鬥中長條會被擋。暴雪自己的傷害統計也這樣畫，很可能之後補標記，**先驗再動**。
- **MiliUI_Tooltip**：`Panel/Native.lua:149/213/266` 的 `tip:SetPadding`（重繪面板的撐尺寸手段）被標 IsProtectedFunction。
- **Cell**（本地分支）與其他第三方（Platynator、BigWigs 類）凡是把層數／冷卻秘密值餵長條的，等上游。

沒事：`MiliUI_UnitFrames` 的血量／能量／吸收／治療預測條（來源全帶標記）；套組沒人用 `SPELL_ACTIVATION_OVERLAY_*`、
`SetCustomMessage`、`SPELL_TEXT_UPDATE`、`EditModeUnitFrameSystemIndices.Boss`；`Enum.Cursormode` 只有 KeystoneLoot 用名字取。

上線時還要：跑 `wow-toc-interface-bump` 加 120200。
