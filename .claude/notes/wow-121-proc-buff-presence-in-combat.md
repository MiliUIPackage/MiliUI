---
name: wow-121-proc-buff-presence-in-combat
description: 戰鬥中判斷玩家身上「觸發型增益在不在」（龍能爆發這類）：光環 API 照舊讀不到，明文拿得到的是技能發光與暴雪冷卻管理器那一格的生效狀態
metadata:
  type: reference
---

**結論：12.1.7 戰鬥中還是不能用法術 ID 直接問到這類增益；但「在不在」有兩個明文訊號可以用。**

實機（2026-12-13，湮滅喚能師、團隊副本裡、戰鬥中，`/mcdm debug`；是不是首領戰當下沒記）：

| 訊號 | 戰鬥中 | 備註 |
|---|---|---|
| `C_UnitAuras.GetPlayerAuraBySpellID(359618)`（龍能爆發） | **問不到**（三個專精的 ID 都沒回東西） | 跟 EUI 原始碼註解講的一樣：這類輪替觸發「ID 查、名字查都看不到」 |
| `C_SpellActivationOverlay.IsSpellOverlayed(技能)` | **明文 true** | 龍能爆發讓裂解／葬火在快捷列發光；不需要玩家追蹤任何東西。事件 `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW／HIDE` |
| 暴雪冷卻管理器增益格的 `IsActive()`／`isActive`、`IsShown()` | **明文**（生效＝true） | 前提：玩家在暴雪冷卻管理器追蹤了那個增益。EUI 資源條的「增益上色」走這條 |
| 同一格的光環法術 ID（`auraSpellID` 那類欄位） | **秘密**（龍能爆發、燃盡） | 光環單位是明文 `player`。被暴雪標成可讀的（盤旋 358267）才是明文 |

**怎麼用**

- 只要知道「在不在」（換色、發光）：先試光環（戰鬥外拿得到），讀不到退到技能發光；兩條都只認明文 true，都說不出來當作不在。
  MCDM 龍能列就是這樣（`Modules/Resources_Rows.lua` 的 `R.BurstActive`，走哪條印在 `/mcdm debug` 的「龍能爆發」那一行；設定在龍能的設定視窗「龍能爆發」區塊：`cfg.burst[key]`，沒有總開關、預設條色白，可選保底三格與條色／背景／透明度／數值文字顏色）。
- 技能發光這條要先確定「這個增益會讓哪些技能發光」。湮滅的裂解 356995／葬火 357211 實機確認；
  恩護（翡翠花 355913、回音 364343）、增輝（精華迸發 395160）是照印象列的，**未實機**。同一個技能若會因為別的觸發而發光會誤判。
- 要層數、剩餘時間：Lua 拿不到，交給引擎（AuraContainer 的 `SetApplicationBar`／`SetDurationBar`，見 [[wow-121-aura-containers]]、
  [[project-miliui-cooldownmanager]] 的 AuraBar）。
- 判暴雪增益格在不在看 `IsActive` 不看 `IsShown`（「未作用時隱藏」沒勾時暗格照樣顯示）——MCDM `Core/Bars.lua` 的 `AuraPresent`。

相關：[[wow-121-secret-values]]、[[wow-121-aura-filter-vocabulary]]（旗標是暴雪手標的、會漏）。
