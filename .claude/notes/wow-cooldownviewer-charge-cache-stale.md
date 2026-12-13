---
name: wow-cooldownviewer-charge-cache-stale
description: 暴雪冷卻管理器的充能資訊只在 RefreshData 重讀、GCD 輕量路徑用舊快取、檢視器不聽 SPELL_UPDATE_CHARGES ⇒ 最後一層用掉時「有時候」整段冷卻不去飽和；插件修法是去飽和自己照引擎的 duration 物件算、0 充能看 GetSpellCooldown 的明文旗標不讀 currentCharges；資料的 charges 旗標只是「可以有充能」
metadata:
  node_type: memory
  type: reference
  originSessionId: e4f09a1a-9a34-4061-947b-cc8667108538
  modified: 2026-10-12T03:59:02.669Z
---

Blizzard_CooldownViewer（12.1.0 live，`CooldownViewerCooldownItemMixin`）的充能狀態是**快取**：
`CacheChargeValues` 把 `C_Spell.GetSpellCharges` 存進 `cachedSpellChargeInfo`，只有 `RefreshData`（這一格自己的
`SPELL_UPDATE_COOLDOWN`：spellID 相符或 nil）才重讀。別的技能的 GCD 走輕量路徑 `RefreshCooldownOnly`
（`ClearVisualDataSource` → `RefreshSpellCooldownInfo` → `RefreshIconDesaturation`），`CheckCacheCooldownValuesFromCharges`
拿的是舊快取；而且 `CooldownViewerCooldownMixin` 註冊的事件裡**沒有 `SPELL_UPDATE_CHARGES`**（只有 COOLDOWN／USES／USABLE／
RANGE／OVERLAY_GLOW）。

後果：最後一層用掉時，若 `SPELL_UPDATE_COOLDOWN(spellID)` 早於充能數更新，快取卡在「還有 1 層、在回充」⇒ 每次 GCD 都走回充那條
（`cooldownDesaturated = false`、只畫邊緣、充能數字舊值），整段冷卻圖示都是彩色的，下一次 RefreshData 才醒。症狀「有時候」＝看事件順序
（2026-10-12 懲戒騎兩層充能的審判／憤怒之鎚回報）。只有充能技能會這樣——非充能的 `GetSpellCooldownInfo` 每次刷新現讀。

**How to apply：** 快取在暴雪的欄位上不能寫、也不能替它叫 `RefreshData`（污染）。去飽和自己算：`GetSpellCooldownDuration(id, true)`
（不含 GCD）有充能時引擎給零、0 充能才有長度，`EvaluateRemainingDuration(階梯曲線)` → `SetDesaturation`，正好等於暴雪對沒在倒光環時間的格
的規則 `cooldownDesaturated = isOnActualCooldown`。時機：`SetDesaturated` 後掛勾（傳進來的值不看——戰鬥中那是秘密布林，拿來比較每次刷新都拋錯）
＋ `SPELL_UPDATE_CHARGES` 延一幀。倒**自身**增益時暴雪規定不去飽和（`GetAuraDataUnit() == "player"` 才清；目標減益不清），單位插件判不出來 ⇒ 倒光環時間的格不碰。

同一個症狀的**第二條路**（同一次修掉）：「還有充能／0 充能」別讀 `currentCharges`（戰鬥中秘密值 ⇒ 0 充能也被當回充、去飽和物件 nil），
看 `GetSpellCooldown` 的 `isActive` 且不是 `isOnGCD`（明文）＝ 0 充能；滿不滿看 `GetSpellCharges().isActive`。
另外暴雪資料的 `charges` 旗標只是「**可以**有充能」（天賦給第二層的技能沒點也是 true）：凡照它去問 `GetSpellChargeDuration` 的地方要先過
`maxCharges > 1`，否則單次技能的回充永遠是零（隱藏 GCD 轉圈把冷卻框一直藏著，2026-10-04）。

MCDM 的實作在 `Core/Decorate.lua` 的 `ChargeDesatTarget`／`ChargeDesat`／`ChargeState`／`IsChargeSpell`，說明在 README《增益持續中不顯示持續時間（開關）》
的「充能技能的去飽和」段；**修法本身未實機驗證**（《待實機驗證》的「充能技能的去飽和與分段資源條的分隔（2026-10-12）」）。
見 [[project-miliui-cooldownmanager]]；同類「暴雪快取過期插件標不了髒」見 [[wow-cdm-equipslot-stale-cache]]。

**2026-12-13 補：充能技能自帶的短冷卻。** 不佔 GCD 的充能技能兩次施放之間有自己的短冷卻（閃光術 212653 是 0.5 秒，
wago `SpellCooldowns.RecoveryTime`；`GetSpellBaseCooldown(id)` 回這個毫秒數，靜態資料）。所以「有充能時 `GetSpellCooldownDuration(id, true)` 是零」
**不成立**：那半秒有長度、`GetSpellCooldown` 也是 `isActive` 且不是 `isOnGCD`，轉完沒有事件 ⇒ 一次性求值的去飽和停在灰色，放別的技能才回來
（NGA 奧法回報）。
修法（MCDM `ns.ShortCD`，Core/SpellIndex.lua；**未實機**）：旗標成立時分辨間隔與 0 充能——脫戰看明文充能數；戰鬥中看「施放前回充有沒有在跑」
（`GetSpellCharges.isActive` 明文，只認上一幀以前的取樣）：滿的 ⇒ 間隔；回充中且上限 2 ⇒ 0 充能；上限 ≥3 判不出來；旗標成立超過
短冷卻＋0.1 秒 ⇒ 0 充能；到期用計時器重判並通知消費者重畫（間隔轉完沒有事件）。> 3 秒的 base cooldown 不當間隔。
凡是拿「`isActive` 且不是 `isOnGCD`」當「真的在冷卻／0 充能」的地方都要過它（去飽和、ChargeState、冷卻狀態）。
使用者要求：CDM 的判斷越準越好，不接受「提早半秒變色」這種代價（2026-12-13）。

**2026-12-13 重讀暴雪原始碼（live 12.1.7.71423）：本篇開頭「檢視器不聽 SPELL_UPDATE_CHARGES」已過時。** `CooldownViewerCooldownMixin` 現在註冊
`SPELL_UPDATE_CHARGES`，每一格 `OnSpellUpdateChargesEvent` → `RefreshSpellChargeInfo()`（重讀快取），有變就 `RefreshCooldownOnly()`。
⇒ 暴雪格的 `wasSetFromCharges`／`HasVisualDataSource_Charges()`（明文布林；secure 端算的「回充中且 currentCharges > 0」，`CacheCooldownValues`
第一個判、不管有沒有在倒光環）現在是可靠的「還有充能在手」訊號，3 層以上也準。EUI 的去飽和就是靠它（它沒有另外處理短冷卻，因為這個旗標本來就涵蓋）。

**MCDM 現況（2026-12-13 第三版，未實機）：** 十月的「SetDesaturated 後掛勾重算充能技能去飽和」（`ChargeDesatTarget`／`ChargeDesat`）已拿掉，
一般暴雪格照暴雪的。蓋掉增益的格與冷卻狀態用 `Decorate.ChargesInHand(item)`（暴雪旗標）判，讀不到才退回 `ns.ShortCD`；自訂法術沒有暴雪格，
只能用 `ns.ShortCD`（殘留：上限 ≥3 的 0.6 秒、跨幀假設）。量測指令 `/mcdm shortcd`（開始錄／再打一次停，輸出在除錯分頁）。
若懲戒「用完還是彩色」的回報回來 ⇒ 暴雪的修正不完整，再考慮加回保險。

**2026-12-13 實機（`/mcdm shortcd`，奧法閃光術，脫戰）：施放那一刻的事件順序。** 同一幀內依序
`UNIT_SPELLCAST_SUCCEEDED`（這時冷卻旗標與充能資料都**還是施放前的**）→ `SPELL_UPDATE_CHARGES`（冷卻旗標、回充旗標、層數**一起**換新，
暴雪格的 `wasSetFromCharges` 也已經是新的）→ `SPELL_UPDATE_COOLDOWN(spellID)`。⇒ 充能資料與冷卻旗標不會跨幀；要「施放前的狀態」
在 `UNIT_SPELLCAST_SUCCEEDED` 當下讀就是。另：短冷卻那半秒 `isOnGCD` 是 nil、0 充能時是 false（只看過這一招，別當判準——惡魔暴君真冷卻中也是 nil）。
戰鬥中（層數秘密）還沒錄。

**2026-12-13 實機第二份（武僧翻滾 109132、3 層、戰鬥中，層數秘密）：** 事件順序與脫戰相同（同一幀 SUCCEEDED 舊值 → CHARGES 新值 → COOLDOWN）。
暴雪格的 `wasSetFromCharges` 戰鬥中讀得到、3 層也準（前兩次「在手」、第三次用完「沒有」）。`GetSpellCooldown().isOnGCD`：還有充能、在短冷卻裡
⇒ **欄位不在（nil）**；0 充能 ⇒ **明文 false**（閃光術、翻滾兩招一致）。推定：冷卻來自充能類別（回充）時引擎才填這個欄位。
MCDM 的 `ns.ShortCD` 把它當「其他判法都答不出來」時的最後一招（`SCFieldGuess`），不當主判準。

**2026-12-13 實機第三份（自訂的翻滾、3 層、戰鬥中）：** `ns.ShortCD` 的推斷三次施放全對、每筆都跟暴雪格旗標一致（滿的施放 ⇒ 間隔；
回充中再施放 ⇒ 間隔，靠 isOnGCD 欄位不在；用完 ⇒ 0 充能，欄位 false）；到期計時器有清狀態。isOnGCD 欄位的規律第三次成立。
