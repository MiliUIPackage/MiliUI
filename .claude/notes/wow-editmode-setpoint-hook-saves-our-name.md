---
name: wow-editmode-setpoint-hook-saves-our-name
description: "後掛勾編輯模式系統框的 SetPoint 同步把它錨回自己的框 ⇒ 暴雪把我們的框名存進編輯模式版面，登入報 Couldn't find region named"
metadata:
  node_type: memory
  type: reference
  originSessionId: 243a8264-9ee6-4f35-bb1d-b8a78b9846b5
  modified: 2026-10-02T17:47:17.246Z
---

症狀：`LUA_WARNING: BuffIconCooldownViewer:SetPoint(): Couldn't find region named 'MiliUICDM_Bar_buffs'`，
堆疊是 EDIT_MODE_LAYOUTS_UPDATED → UpdateLayoutInfo → UpdateSystems（2026-10-03 MiliUI_CooldownManager）。

成因：暴雪 `EditModeSystemMixin:BreakFrameSnap` 是「SetPoint 到 UIParent → OnSystemPositionChange →
UpdateSystemAnchorInfo 讀 GetPoint(1)、`relativeTo:GetName()` 存進版面」。觸發點：編輯模式**選中系統框後按方向鍵**
（暴雪內建的 1／Shift 10 微調，ProcessMovementKey）、別的框脫離吸附、存檔前的 PrepareForSave。
我們 `hooksecurefunc(viewer, "SetPoint")` 裡**同步**把檢視器釘回自己的容器 ⇒ 暴雪下一行讀到的是我們的框名。
存進去之後每次登入套版面時，我們的框還沒建（或插件停用）就報警告、系統框沒有錨點。

**How to apply：** 掛暴雪系統框（任何 EditModeSystemMixin 的框）的 SetPoint 後掛勾，重錨一律**延一幀**
（ns.Defer），不在暴雪那次執行裡做（也順便離開 secureexecuterange，見 [[wow-121-addon-code-in-secure-stack]]）。
已經存進去的名字不會自己消失，兩件事都要做：那個名字的框在**開檔就建**（插件開著時解得到），
**而且要把存檔清掉**（見下一節）——只做前者，玩家把插件關掉後開編輯模式就報錯。
OnSystemPositionChange 的呼叫點只有 OnDragStop、BreakFrameSnap、施法條鎖定、聊天框，查別的系統框問題從這裡開始。

## 已經污染的版面要清掉（2026-12-21，MCDM 1.11.11，離線測試過、未實機）

玩家回報：只開 MCDM 時 taint 記錄每次登入／離開編輯模式都記
`Execution tainted by MiliUI_CooldownManager while reading global MiliUICDM_Bar_essential … EditModeSystemTemplates.lua:721 SetSnappedToFrame`，
**插件全關後開編輯模式報錯**。10-03 那次只堵了寫入，存檔裡的舊名字還在。

**怎麼從記錄認出來：** `SetSnappedToFrame` 裡的 `_G[frame]` 只在 relativeTo 是**字串**時才跑，而字串只會來自
`ApplySystemAnchor` 讀版面的 `anchorInfo.relativeTo` ⇒ 讀到我們的全域名＝版面裡存著我們的名字（堆疊 :375 是第一個點、:378 是第二個點）。
同一份記錄裡的 `SLASH_XXX`（ChatFrameUtil ImportListToHash）、`<視窗名>`（UIParentPanelManager CloseWindows 掃 UISpecialFrames）
是暴雪掃清單讀到插件登記的名字，任何插件都有、無害，別跟著追。

**清理做法**（`MiliUI_CooldownManager/Core/LayoutScrub.lua`，純函式 `Scrub` 有離線測試）：
`C_EditMode.GetLayouts()`（全新的一份，不是暴雪記憶體那張表）→ 預設版面接在前面 → relativeTo 是我們前綴的
`anchorInfo` 改成 UIParent 錨點（目前版面用容器現在的位置，其他版面擺中央）、`anchorInfo2` 設 nil、`isInDefaultPosition = false`
→ `SaveLayouts` → `SetActiveLayout(同一個 index)` 請暴雪重讀。跟 [[wow-editmode-custom-setting-row]] 講的改暴雪設定值是同一條路。
「不能寫」的是 `EditModeManagerFrame.layoutInfo` 那張表，不是 C API。

- 時機：登入後延 2 秒、**每次離開編輯模式後**。暴雪存檔寫的是它記憶體那份，同 index 的 SetActiveLayout 客戶端不一定理；
  沒重讀的話玩家按儲存會把舊名字寫回去，所以離開時再清一次。
- 戰鬥中等脫戰、編輯模式開著不做、沒有髒資料什麼都不寫。
- 別的插件掛系統框出同樣的事，照抄這支換前綴就好。
