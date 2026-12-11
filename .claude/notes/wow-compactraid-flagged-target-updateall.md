---
name: wow-compactraid-flagged-target-updateall
description: 暴雪團隊框替每位主坦克／主助攻多建「目標」「目標的目標」兩顆框並每幀整個重畫（SetUpdateAllOnUpdate，框藏著也照跑）；藏暴雪團隊框的插件要把那顆計時框藏起來才停得掉
metadata:
  type: reference
---

`CompactRaidFrameContainerMixin:AddFlaggedUnits`（Blizzard_CompactRaidFrames）：每位 `GetRaidRosterInfo` 的 role 是
MAINTANK／MAINASSIST 的團員，除了他自己那格，還多建 `raidNtarget`、`raidNtargettarget` 兩顆框，並呼叫
`CompactUnitFrame_SetUpdateAllOnUpdate(frame, true)`——因為那兩個 token 沒有事件可聽。那支函式建一顆**沒有 parent 的計時框**
（`frame.onUpdateFrame = CreateFrame("Frame")`），OnUpdate 每幀叫 `CompactUnitFrame_UpdateAll(frame)`；暴雪自己的註解：
「so UpdateAll is called even when the frame is hidden」。

⇒ 把 `CompactRaidFrameContainer` reparent 到隱藏框、解掉它的事件，**都停不掉這個**。兩位主坦＝4 顆、三位＝6 顆，每顆每幀一次完整的
UpdateAll。2026-12-11 首領戰記錄器（函式級、28～29 人）量到每幀 1.8～2.6 毫秒、佔戰鬥時間 5.6～9.3%（含 scriptProfile 的膨脹）。
暴雪的開關是選項「顯示主坦克和主助攻」（CVar `raidOptionDisplayMainTankAndAssist`，經 `CompactRaidFrameManager_SetSetting("DisplayMainTankAndAssist")`）。

**套組的做法（`Cell/HideBlizzard.lua`，2026-12-11；同一晚克希斯實機驗過：`CompactUnitFrame_UpdateAll` 從 39,475 次／17.9 秒掉到 918 次／0.1 秒，沒有被擋的動作）**：`F.HideBlizzardRaid` 藏容器時順手
`hooksecurefunc("CompactUnitFrame_SetUpdateAllOnUpdate", …)`，勾子裡只排程，下一幀把「parent 是那個容器」的框的 `onUpdateFrame` **Hide()**。
- 藏起來的框不派 OnUpdate；Hide 是 widget 狀態，不寫暴雪框的欄位、不換 script（那兩樣會染髒，見 [[wow-121-addon-code-in-secure-stack]] 第 5 條）
- 暴雪之後只會對那顆計時框 `SetScript`、不會 `Show` ⇒ 框被重用給別的單位時維持停用
- 同一支函式別處的精簡框也可能用（可見的不能停）、名條的框可能是禁止存取物件 ⇒ 先 `IsForbidden()`、比 parent，整段 pcall
- 掛勾前就開著的（團本裡 /reload）另外掃一次 `container.flowFrames`（裡面混著 `"linebreak"` 字串）
- 驗證：下一場函式級記錄裡 `<Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:292>:OnUpdate` 那幾顆應該消失、
  `CompactUnitFrame_UpdateAll` 的次數從每幀 4～6 次掉到零星

單位框架那份 `MiliUI_UnitFrames/Core/HideBlizzard.lua` 不碰團隊容器，所以只有 Cell 需要做。

相關：[[project-miliui-hide-blizzard-taint]]、[[project-miliui-perf-tab]]、[[wow-ping-unit-detection]]
