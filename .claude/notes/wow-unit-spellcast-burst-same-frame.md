---
name: wow-unit-spellcast-burst-same-frame
description: 首領會在同一幀對同一個單位連發好幾組 UNIT_SPELLCAST_CHANNEL_START／STOP（伐許尼克一招八組）；施法條逐則處理＝整條重畫八次。同一幀併成一批、只從最後一則開唱處理起
metadata:
  type: reference
---

2026-12-11 「惡性之毒」伐許尼克（團本第 4 王，encounter 3455）：一招（整場 8 次，開戰後 14／55／88／139／172／223／256／307 秒）
在**同一幀**對同一個單位送出 8 組 `UNIT_SPELLCAST_CHANNEL_START`＋`CHANNEL_STOP`（記錄器看到 32／28 則＝8 組 × 4 個 unit token）。
盤蛇祭壇（2026-12-04）固定時間點的 72～89 毫秒應該是同一類（一幀三四次）。

施法條的開唱處理讀的是「處理當下」的 `UnitCastingInfo`／`UnitChannelInfo`，不是事件當下的 ⇒ 延後到下一幀處理時，
同一幀排的幾次開唱讀到的全是同一份（最後那次）狀態，前面幾次只是白畫；夾在中間的收條／打斷也馬上被蓋掉。

**How to apply:** 施法事件同一幀併成一批（一幀只排一件延後工作），**從最後一則 START／CHANNEL_START／EMPOWER_START 處理起**，
之前的全部作廢；沒有開唱就整批照順序處理。換單位（PLAYER_FOCUS_CHANGED）時作廢還沒處理的。音效要即時就事件當下響、同一幀只響一次。
做法在 `MiliUI_CooldownManager/Modules/FocusCastbar.lua` 的 `FlushCastEvents`／`FC.BatchStart`（有離線測試）與
`MiliUI_Focus/Modules/CastBar.lua`（同一套，沒有測試）。兩支都 2026-12-11 改；MCDM 那支同一晚克希斯實機正常（沒遇到連發的招，併批路徑照常顯示施法條），MiliUI_Focus 那支未實機。

相關：[[wow-animgroup-many-steps-play-cost]]、[[project-miliui-perf-tab]]
