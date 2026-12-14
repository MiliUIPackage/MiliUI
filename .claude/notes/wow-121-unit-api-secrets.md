---
name: wow-121-unit-api-secrets
description: Exact list of Unit APIs that started returning secret values in WoW 12.1.0 PTR 7 (build 68914)
metadata: 
  node_type: memory
  type: reference
  originSessionId: f1b7b639-5461-453c-bd27-5aa2c80bde5f
  modified: 2026-12-01T13:07:35.190Z
---

12.1.0 PTR 7（2026-07-23, build 68914）起，**unit identity 為 secret 時**這些 API 全部回傳 secret：

`UnitClass`、`UnitClassBase`、`UnitRace`、`UnitSex`、`UnitSexBase`、`UnitPhaseReason`、`UnitGroupRolesAssigned`、`UnitGroupRolesAssignedEnum`、`UnitGetAvailableRoles`、`UnitIsRaidOfficer`、`UnitInRaid`、`UnitIsPVP`、`UnitIsGroupLeader`、`UnitIsGroupAssistant`、`UnitLeadsAnyGroup`、`UnitIsOwnerOrControllerOfUnit`、`GetInspectSpecialization`（已改為 `C_SpecializationInfo.GetInspectSpecialization`）。

理由：防止把多個 API 組合起來在戰鬥中比對兩個 secret unit 是不是同一個。

**受限時哪些還是明文（2026-10-21：live API 文件逐支查 ＋ 探針 `_MiliProbe_SecretUnit` 在兇殺路（M）與 M+ 納羅拉克之穴（脫戰、戰鬥、首領戰，224 筆）實測）**：
- **什麼時候受限**：進副本就是（`Map` 限制、還沒開怪）；開放世界脫戰不受限。M+ 裡的限制組合：`ChallengeMode,Chat,Map`＋戰鬥加 `Combat`、首領戰加 `Encounter`——受限的欄位在這些組合下都一樣。
- 轉秘密（實測）：`UnitName`、`UnitGUID`、`UnitCreatureType`（兩個回傳都是）、`UnitIsPVP`、目標的名字、`UnitIsUnit(x.."target","player")`。
  另外 **`UnitInRange`（與 `UNIT_IN_RANGE_UPDATE` 的參數）受限時是秘密布林**（不在上面那次探針裡，是 Cell 踩到的：9.8.2 距離淡出、
  2026-11-30 快速施法在登入流程丟錯）——`if` 它就炸，改交 `SetAlphaFromBoolean(v, 1, 淡出值)` 讓引擎決定，見 [[project-cell-auracontainer-rewrite]]。
  文件另標 `UnitCreatureFamily`、`UnitFullName`、`UnitNameUnmodified`、`UnitPVPName`、`UnitTokenFromGUID`；`UnitName` 標的是 `SecretWhenUnitNameIdentityRestricted`（PvP 對戰中的玩家例外）。
- **明文（實測）**：`UnitLevel`、`UnitEffectiveLevel`、`UnitClassification`、`UnitReaction`、`UnitSelectionType`、`UnitIsTapDenied`、`UnitIsDeadOrGhost`、
  `UnitPlayerControlled`、`UnitIsPlayer`、`UnitIsBossMob`、`UnitExists`（含 `mouseovertarget`）、`C_Secrets.ShouldUnitIdentityBeSecret`、`ShouldUnitComparisonBeSecret(u,"player")`＝false。
  文件也沒標：`UnitSelectionColor`、`UnitIsQuestBoss`、`UnitFactionGroup`、`UnitCanAttack`。
- **`C_TooltipInfo.GetUnit` 的行**：文字、顏色（leftColor 是秘密 table）是秘密；**`type`／`lineIndex` 是明文**。但 NPC 的等級行（「等級90（精英）」）、
  類型行（「小動物」）、PvP 行**都是 type 0（None）**——12.x 新增的 `UnitLevel`(47)／`UnitType`(48) 型別在單位提示上沒用到 ⇒ 靠型別認不出頭銜／等級行。
  12.x 暴雪自己把等級與生物類型拆成兩行（「等級??（首領）」＋「變異怪」），不是插件改的；人形生物不出類型行。順序固定：名字後第一個 None 行是等級行。
  M+ 小怪的形狀是 `2 0 0 0 0 50 7`：名字、四個 None、**`UnitCriteriaProgress`(50)＝敵軍部隊進度**、`UnitThreat`(7)；首領戰 `2 0` 或 `2 0 0 0 7`；
  任務怪 `2 0 0 17 18 8`（QuestTitle／QuestPlayer／QuestObjective）；寵物 `2 16 0`（UnitOwner）。
- **原生 GameTooltip 的幾何**（GetPoint／GetWidth／GetHeight／GetLeft／GetPadding）顯示受限單位時是**明文**，anchoring 也不秘密；錨在它上面的自己的框量得到。
  （post-call 當下 `IsRectValid()` 常是 false，下一幀才結算。）**M+ 戰鬥中、首領戰也一直是明文**（162 筆戰鬥中零秘密）；之後滑物品也是明文，沒有黏著。
- `SetPortraitTexture(tex, "mouseover")` 對受限單位不報錯（畫面待確認）。

**「哪隻怪在打哪個隊員」在副本裡只能問仇恨**（2026-12-14 實機，副本內戰鬥中，兩人隊伍）：
`UnitGUID("nameplateNtarget")` 是秘密（怪沒有目標時是明文 nil），但 `UnitThreatSituation(隊員, "nameplateN")`
回**明文** 0／3／nil，不帶怪的 `UnitThreatSituation(隊員)` 也是明文，`UnitAffectingCombat("nameplateN")` 明文。
怪正在打的那位隊員＝他對那隻怪的狀態是 2 或 3（同一隻怪最多一人）。Cell 目標數量 `Indicators/TargetCounter.lua` 就是這樣接回來的
（GUID 秘密才改問仇恨；先用不帶怪的狀態篩出有被打的人、沒進戰鬥的怪直接跳過）。
附帶：**12.x 名條框上沒有 `namePlateUnitToken` 了**（暴雪重寫名條，代號在內部欄位），`C_NamePlate.GetNamePlates()` 的框讀到 nil；
列舉現有名條走 `nameplate1`～`nameplate40`＋`UnitExists`（MRT、Platynator 也是這樣）。

其他相關變更：
- **`UnitIsUnit` 回 secret boolean**（2026-08-20 實測：`UnitIsUnit("boss1", "party4")`）：只要有一邊是
  identity restricted 的單位就整個回 secret —— 這正是上面那條「理由」要擋的動作。而 secret **boolean**
  連 `== true` 都不能比（`attempt to compare local 'same' (a secret boolean value)`），
  `pcall` 也救不到值本身。寫法：`issecretvalue` 先擋，把「不給知道」當成第三種答案 `nil`，讓呼叫端
  自己決定疑慮時 fail-open 還是 fail-closed，不要一律 `ok and x == true` 把它吃成 false。
  範本：Cell `RaidFrames/AuraDisplay.lua` 的 `SameUnit()`。
- `UnitIsCharmed` / `UnitIsPossessed`：auras 為 secret 時回 secret，但 unit token 是 `player` / `pet` / `vehicle` 時不會（PTR 8 修正）。
- `GetGuildInfo` 不再接受 compound unit token（如 `boss1target`）。
- `UnitName` 在 active PvP match 中**不再**回 secret（放寬）。
- **`UnitName` 對隊伍外的玩家回秘密的 name＋server**（2026-09-15 實測，Cell 目標按鈕選了跨服玩家，
  `relationship=2`）。地雷不在 `UnitName` 本身，在**暴雪的包裝函式 `GetUnitName(unit, true)`**：
  它內部 `server ~= ""` 是比較，跑在插件的 tainted 堆疊上就算插件的帳
  （`UnitFrame.lua:1088: attempt to compare local 'server'`）。凡是暴雪 helper 內部會比較／查表的，
  秘密輸入時都等於插件自己在比，**要嘛自己讀 `UnitName` 先擋，要嘛別叫它**。
  「名字-伺服器」全名只拿來當查表 key（暱稱、黑名單），秘密值當不了 key，所以讀不到就回 nil，
  顯示端把秘密名字直接餵 `SetText`、跳過暱稱與音譯。範本：Cell `Utils.lua` 的 `F.UnitFullName`。

## 怎麼確定一支 Unit API 到底是不是秘密值（別憑印象）

去抓 `Blizzard_APIDocumentationGenerated/UnitDocumentation.lua`（本機沒有，走 Gethe 鏡像）
看那支函式有沒有 **`SecretWhen*` 標記**：

```
curl -sL https://raw.githubusercontent.com/Gethe/wow-ui-source/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua
```

那份檔案裡有**兩組意義完全不同**的標記，看錯一個就會做出錯誤的結論：

| 標記 | 講的是 | 值 |
|---|---|---|
| `SecretWhenUnitIdentityRestricted`（及 `…Comparison…`／`…Possession…`） | **回傳**會不會是秘密值 | 有／沒有 |
| `SecretReturns = true` | **回傳無條件是秘密值**（不看單位受不受限） | 有／沒有 |
| `SecretArguments` | **我能不能把秘密值當參數傳進去** | `AllowedWhenTainted`／`AllowedWhenUntainted` |

⚠ `SecretArguments = "AllowedWhenUntainted"` 幾乎每支都有，那**不是**「回傳是秘密值」的意思；
它是說「只有未污染的程式可以傳秘密值進來」——**對插件等於不行**。
反過來 `AllowedWhenTainted` 才是插件可以當傳遞者的那些函式（見 [[wow-121-secret-values]] 的「當傳遞者，不當讀取者」）。

2026-09-08 為了 Cell 的隊伍目標上色查過，**沒有**任何 `SecretWhen*` 標記（回傳是明文，分支可以照寫）：
`UnitSelectionType`、`UnitSelectionColor`、`UnitIsTapDenied`、`UnitPlayerControlled`、
`UnitIsPlayer`、`UnitIsFriend`、`UnitReaction`、`UnitCanAttack`、`UnitIsTrivial`。

**無條件秘密**（`SecretReturns = true`，連在開放世界對普通怪都讀不到）已知的一支：
`GetRaidTargetIndex`（RaidMarkersDocumentation.lua）。團隊標記編號插件永遠讀不出來。

**查不到文件就只能實測**：`GetRaidRosterInfo` 是舊全域函式，612 份 API 文件裡**沒有條目**，
沒有標記可看。2026-09-14 實測（MiliUI_UnitFrames 評估玩家框加小隊編號）：
**副本內首領戰中**，`UnitInRaid("player")` 回明文索引、`select(3, GetRaidRosterInfo(i))`
小隊號是**明文數字**（`issecretvalue` = false）。不在團隊時 `UnitInRaid` 回明文 nil、
`IsInRaid()` 明文 false —— 那不是秘密值擋住。取自己小隊號走 `UnitInRaid("player")`，
**不要照抄暴雪 PlayerFrame 的「逐一比名字」迴圈**（untainted 才比得了別人的秘密名字）。
戰場（PvP 限制）與查別的團員尚未測。

⚠ 這修正了一個舊印象：[[project-121-addon-migration]] 把 TinyTooltip 的
`GameTooltip_UnitColor()` 崩潰同時歸給 `UnitIsPVP` 與 `UnitCanAttack`。有標記的只有
**`UnitIsPVP`**，`UnitCanAttack` 是清白的。所以「照姓名板那樣依敵我上色」在 12.1 是
一般的 Lua 分支，不必動用曲線 —— 拿 `UnitSelectionType` 分類就好（Platynator
`Display/Utilities.lua` 就是這樣寫的，經典版沒有這支時退回 `UnitReaction`：3 敵對陣營、4 中立）。

`SecretWhenUnitIdentityRestricted` 的定義：unit 不是 player-controlled、也不在隊伍/團隊裡時就是 restricted。compound token 只要鏈上任一 unit 不符就整串 secret。

實務衝擊：所有靠 `UnitClass()` 取 class token 去查 `RAID_CLASS_COLORS` / `CLASS_ICON_TCOORDS` / `CLASS_BUTTONS` 的職業染色與職業圖示，在戰鬥中都會炸。見 [[wow-secret-key-table-lookup]]。

**unit token 本身也可能是秘密字串**（2026-08-22 實測，MiliUI_Tooltip 滑世界單位 1208 連發）：
`GameTooltip:GetUnit()` 的第二回傳在 **SetWorldCursor**（12.x 世界游標的單位提示）路徑上
是秘密字串。字串串接（`unit.."target"`）合法，跟明文字面值比較（`unit ~= "mouseover"`——同型別字串比較）會直接炸。
⚠ **2026-10-21 探針推翻「傳給任何 Unit API 都合法」**：副本裡（身分受限）把秘密 token 餵 `UnitLevel`／`UnitClassification`／`UnitReaction`／
`C_Secrets.ShouldUnitIdentityBeSecret` 全部報 `bad argument #1 ... (Usage: ... Secret ...)`（文件標 `SecretArguments = "AllowedWhenUntainted"` 的都這樣）；
只有標 `AllowedWhenTainted` 的 `UnitName` 吃得下。所以 `pcall` 包著的呼叫會**靜默拿不到值**（舊樣式在副本裡完全改寫不到行，畫面是暴雪原樣＋皮）。
規則：拿到秘密 token 先換明文——世界游標的提示就是 mouseover，`UnitExists("mouseover")` 為真就用 `"mouseover"`（受限時 GUID、`UnitIsUnit` 都比不了，
沒有別的辦法確認同一隻）；跟字面值比對前先 `SafeValue` 洗，洗不出明文就走否定分支。
⚠ **明文的 token 也不代表「游標下」**（2026-12-07 實機記錄）：世界游標的提示，游標下那隻身上有別的 token 就給別的——
滑世界上的玩家拿到 `"nameplate2"`、滑選為目標的 NPC 拿到 `"target"`，都沒有才是 `"mouseover"`。要問「是不是游標下那一隻」
就跟 `UnitGUID("mouseover")` 比 GUID，別比字面值（MiliUI_Tooltip 的 3D 模型因此有名條／選為目標的單位全部不畫）。
但**指在頭像框上時 mouseover 跟提示的單位不一定對得起來**（目標框的提示 "target"，實機比 GUID 比不到）——要的是「畫這個單位」就直接用提示的明文 token，別繞 mouseover。
**受限單位＋頭像框**（副本首領指目標框）：`GetUnit` 的 token 是秘密字串、mouseover 又對不起來 ⇒ 兩條路都斷，畫面是暴雪原樣。解法：秘密 token 時讀提示的 owner 框（`tip:GetOwner()` 的 `.unit`／`GetAttribute("unit")`，明文且 `UnitExists`）當 token——MiliUI_Tooltip 的 `Core/Hooks.lua` `OwnerUnit`，2026-12-13 實機驗過（副本首領、MUF 目標框拿到 "target"，面板照受限畫法接手）。

**事件參數的 unit 也是秘密字串來源**（2026-09-08 實測，Cell 團隊框架 `READY_CHECK` 12 連發）：
不只 API 回傳值，**事件派送給處理函式的 arg1 一樣可能是秘密的**。已證實的是
`READY_CHECK`（arg1＝發起準備確認的人）；同一次識別限制下 `READY_CHECK_CONFIRM` 沒有理由例外。
症狀是 `attempt to compare local 'unit' (a secret string value, while execution tainted by '<插件>')`，
怪罪對象是註冊那個事件的插件，跟真正的功能無關。

地雷的形狀是**「拿事件的 unit 參數跟自己的 token 比對來路由」**：

```lua
if unit and (self.states.displayedUnit == unit or self.states.unit == unit) then
```

大量插件的單一事件派送入口都長這樣，一個廣播事件夾帶秘密 unit 就整支炸。

治法**不是**在比較前加 `issecretvalue` 閘，是先問「這個處理函式真的需要 arg1 嗎」。
ready check 那三個事件的處理函式全都只讀自己那格的 `GetReadyCheckStatus(self.states.unit)`，
arg1 從頭到尾沒被用過 —— 路由只是為了少畫幾格。把三個事件移到 unit 過濾器**之前**處理，
比較式就不存在了（Cell `RaidFrames/UnitButton.lua` 的 `UnitButton_OnEvent`，2026-09-08）。
順帶修掉一個舊漏洞：`READY_CHECK` 原本落在「不匹配」分支，發起者自己那格永遠收不到開始事件。

⚠ 同型但**尚未實測炸過**的還有 `PLAYER_FLAGS_CHANGED`、`INCOMING_SUMMON_CHANGED`、
`UNIT_THREAT_LIST_UPDATE` —— 廣播、帶 unit、靠 Lua 比對路由。這幾支的路由是真的有用
（不然有人 AFK 就要重畫全團），**沒有實測崩潰之前不要憑猜測改**，但看到同款錯誤訊息時
它們是第一批要查的。判準：處理函式有沒有真的用到 arg1；沒用到就收掉路由，有用到才另想辦法。
見 [[feedback-fix-root-cause-not-symptom]]。

**`UnitIsAFK`／`UnitIsDND` 的秘密條件是聊天封鎖，不是戰鬥**（2026-10-15 查 `UnitDocumentation.lua`）：
兩支都標 `SecretInChatMessagingLockdown = true`（`UnitAffectingCombat` 沒有），所以**首領戰進行中、
整趟未完成的鑰石、PvP 對戰**期間對 `"player"` 也回秘密布林，脫戰照樣炸；判準直接問
`C_ChatInfo.InChatMessagingLockdown()`，不要用 InCombatLockdown 當代理（M+ 脫戰就漏）。
實測：MiliUI `Options/LeakTrack.lua` 的 AFK 快照在首領戰中 `if UnitIsAFK("player")` 炸
「attempt to perform boolean test on a secret boolean value」。那一處的正解是先問情境再讀旗標 ——
遭遇中本來就沒有「人不在電腦前」的安靜時機。Cell 的 `SafeIsAFK` 是 pcall 治標版。

**最大生命值損失：`GetUnitTotalModifiedMaxHealthPercent(unit)`**（2026-09-22 查 12.1.0 (69875)
的 `UnitDocumentation.lua`）：文件**沒有任何秘密標記**（沒有 SecretReturns、
也沒有 SecretWhen…Restricted），回 0～1 的損失比例 —— 少數插件可以拿來算版面的血量值。
**2026-09-22 實機驗證：地城首領戰中（party／戰鬥中／IsEncounterInProgress）對 target、boss1target
回明文 `0.24999928474426`**（25% 的 debuff，約 2 秒）。**M+ 鑰石與團隊副本還沒驗**。
附帶觀察：同一次變化 boss1target 的 tracker 收到 4 次事件、target 只收到 1 次 —— 複合 token
（xxxtarget）的 RegisterUnitEvent 過濾比較鬆，不讀 arg1 的處理器不受影響。
對應事件 `UNIT_MAX_HEALTH_MODIFIERS_CHANGED` 則標了 `SecretPayloads`（payload 是 unitTarget ＋
同一個比例），所以事件只當訊號：**不讀 arg1 路由、不讀比例**，當下重問函式。
MiliUI_UnitFrames 用它畫血條的損失段（`Elements/Health.lua`、`Core/Events.lua` 的
`NO_ROUTE_EVENT`）。實機記錄寫在帳號層 SV `MiliUI_UnitFrames_DB.maxHPLog`（每行帶副本類型／戰鬥／
首領戰／M+ 情境），使用者 `/reload` 後直接讀 `WTF/Account/LAXGENIUS/SavedVariables/MiliUI_UnitFrames.lua`，
不用截圖；`/muf maxhp` 在遊戲裡印。暴雪自己的畫法在
`Blizzard_UnitFrame/Shared/UnitFrame.lua` 的 `TempMaxHealthLossMixin`（CVar `showTempMaxHealthLoss`）。

**UnitHealth／UnitHealthMax 脫戰也拿到秘密值（2026-09-30 推定）**：MiliUI_UnitFrames「血量不滿時不淡出」第一版在脫戰用 `UnitHealth < UnitHealthMax` 判斷、秘密值保底當不滿，結果滿血也永遠不淡出。改成 Step 曲線（(0,1)、(1−ε, 淡出值)）餵 `UnitHealthPercent`、結果直接 `SetAlpha`（秘密 alpha，SetAlpha 吃得下）。要「血量滿沒滿」一律走曲線，不要在 Lua 比大小，也不要以為脫戰就是明文。

**`C_Spell.GetSpellCooldown` 的 `isOnGCD`／`isActive` 戰鬥中是明文布林（2026-10-01 實機確認）**，
`startTime`／`duration` 才是秘密值。要分辨「只是 GCD」「沒在冷卻」「進了真的冷卻」就問這兩個旗標
（仍過一次 `issecretvalue` 保底）；別靠 `duration <= 1.5` —— 戰鬥中讀不到，閘形同虛設。
實例：MiliUI_CooldownManager 就緒發光「GCD 結束整排亮」的修法（[[project-miliui-cooldownmanager]]）。

**`C_TooltipInfo.GetUnit` 對身分受限的單位整組是秘密值（2026-10-15 實機）**：`info.guid`、每一列的
`leftText`／`guid`／`leftColor` 全是秘密，比較或 `strmatch` 都是硬錯（Cell 隊伍目標的「任務」上色
在 `ScanQuestUnit` 炸過）。掃提示前先問 `C_Secrets.ShouldUnitIdentityBeSecret(unit)`（Platynator 姓名板
同一條閘），逐列再過一次 `issecretvalue`。附帶陷阱：**「上次讀到的明文 GUID」不代表現在這個單位可讀**
—— Cell 的 `__displayedGuid` 只在 `UnitGUID` 明文時更新，換到秘密單位後停在上一隻怪，拿它當閘等於沒閘，
要現場重讀。
