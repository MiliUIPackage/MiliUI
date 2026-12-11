---
name: wow-animgroup-many-steps-play-cost
description: 動畫組段數多（六十段 Translation）時 Play() 一次就是 17～22 毫秒；同一幀 Stop→Play 連著來會越播越貴（八次＝一秒多）。長時間的反覆動畫用少數幾段＋SetLooping REPEAT＋計時器喊停
metadata:
  type: reference
---

2026-12-11 首領戰記錄器（函式級）在 MiliUI_CooldownManager 專注目標施法條的「開唱震動」上量到的：

- 動畫組裡建了 60 段 Translation（每段 0.05 秒、SetOrder 1～60，照秒數配前 N 段），`group:Stop(); group:Play()` 那一支函式
  **每次 17～22 毫秒**（三場首領戰、每一次都是；每次專注目標開唱就頓一下）。
- **同一幀對同一組連續 Stop → Play 八次＝合計 1.0～1.1 秒**（平均一次 125 毫秒，不是 8×20）。畫面整個凍住，
  還會跳 `insecure scripts exceeded execution limit`（被點名的是 !BugGrabber，不是真正在跑的插件）。
- **成本跟段數走，實機證實**：改成六段循環之後同一支 `PlayShake` 單次 0.35～0.62 毫秒（2026-12-11 23:29 克希斯，28 次），是原本的四十分之一。

**How to apply:**
- 「反覆 N 秒」的動畫不要照秒數把段數建滿：建一輪的幾段（位移加總歸零）＋ `SetLooping("REPEAT")`，到秒數用 `C_Timer.After` 喊停
  （序號作廢舊計時器；循環的動畫組不會派 OnFinished，收尾改掛自己的 callback）。
- 同一幀對同一組再 Play 一次要當空操作（記 `playedAt = GetTime()`，Stop 時清掉）。
- 會在同一幀來好幾則的事件（見 [[wow-unit-spellcast-burst-same-frame]]）不要逐則重畫。

相關：[[project-miliui-perf-tab]]、[[project-miliui-cooldownmanager]]
