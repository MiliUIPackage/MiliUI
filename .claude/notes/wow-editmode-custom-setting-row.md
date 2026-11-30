---
name: wow-editmode-custom-setting-row
description: 在暴雪編輯模式的設定視窗裡多掛一條自己的設定列；⚠ 2026-12-01 發現下面這套「掛進 Settings」做法本身會染髒編輯模式→快捷列，待改成外掛面板
metadata:
  node_type: memory
  type: reference
  originSessionId: a6a14bba-8d86-451d-93bf-d4ec3610379c
  modified: 2026-11-30T21:53:55.082Z
---

## ⚠ 2026-12-01：下面的做法會 taint，不要再照抄（靜態推導，待實機驗證）

永恆戰鬥中 `MultiBarRightButtonN:ClearAttribute()` 被擋、點名 MiliUI_QoL（BarFade 11-30 剛上）。
從 forever 分支原始碼追到的鏈：

1. 我們的列是 `EditModeSystemSettingsDialog.Settings`（VerticalLayoutFrame）的子框，`layoutIndex`
   是我們寫的 ⇒ 暴雪 `UpdateSettings` 中段自己的 `self.Settings:Layout()` →
   `BaseLayoutMixin:AddLayoutChildren` 讀到它（列顯示中就讀）⇒ 那條執行流程染成我們的。
   對話框本身也是 `ResizeLayoutFrame`，掛在 dialog 底下一樣會被走訪。
2. 從後置勾呼叫 `dialog:UpdateSizeAndAnchors()` 會在汙染下寫 `resetDialogAnchors = false`，
   暴雪自己那次 `UpdateSizeAndAnchors` 讀回去 ⇒ 同樣染髒。補叫 `dialog.Settings:Layout()` 也在寫暴雪欄位。
3. 被染髒的是 `AttachToSystemFrame` → `EditModeSystemMixin:SelectSystem` 後半 ⇒
   **`<快捷列>.isSelected = true` 是髒的** ⇒ 離開編輯模式 `ClearHighlight` 讀它 →
   `UpdateVisibility` … 按鈕欄位全髒（同 [[wow-121-addon-code-in-secure-stack]] 入口 8 的後半段）⇒
   戰鬥中 `ActionBarActionButtonMixin:UpdateAction` → `UpdatePingAttributes`（空格子才
   `ClearAttribute("ping-receiver")`，有技能的格子是 `SetAttribute`）被擋。
   列沒藏起來時切去選別的系統（例如玩家框），那個系統的 `isSelected` 也跟著髒。

方向：自己的設定放在**不掛在任何 LayoutFrame 底下**的外掛面板（parent UIParent、錨在對話框下緣），
不呼叫暴雪的 `Layout`／`UpdateSizeAndAnchors`，也不 HookScript 對話框的 OnShow（`AttachToSystemFrame`
裡的 `self:Show()` 同步跑 OnShow ＝入口 1 那型）。驗證：編輯模式點那條列再離開，
`/dump issecurevariable(MultiBarRight, "isSelected")` 應為 true。MiliUI_Skin `Bars/BagsBar.lua`（永恆專用）同一套做法、同樣要改。

暴雪的系統設定是 C 端列舉（`Enum.EditMode<系統>Setting`），版面又是它自己存的
（`C_EditMode.SaveLayouts`）—— **塞一個它不認得的 setting id 進去只會被丟掉或弄壞整份
版面**。要加設定就是「介面借它的、值自己存」：把一個自己的框掛進
`EditModeSystemSettingsDialog.Settings`。

**How to apply（`MiliUI_QoL/Modules/BarFade.lua`（下拉＋滑桿）與 `MiliUI_Skin/Bars/BagsBar.lua`（勾選框）是現成範例；兩支都掛同一個視窗，layoutIndex 分別用 100、101 與 120）：**

1. `Settings` 是 `VerticalLayoutFrame`：自己的列給 `layoutIndex`（暴雪那幾條是 1..N，
   取 100 就排在後面），Show/Hide 決定參不參與排版，**不用自己 SetPoint**
   （`VerticalLayoutMixin:LayoutChildren` 會 `ClearAllPoints` 再錨）。
   ⚠ layoutIndex 撞號會被 `LayoutIndexComparator` 拋 GMError。
2. `hooksecurefunc(EditModeSystemSettingsDialog, "UpdateSettings", ...)`，先擋
   `systemFrame ~= dialog.attachedToSystem`，再依 `systemFrame == 目標系統` 決定
   Show/Hide，**最後補一次 `dialog.Settings:Layout()`** —— 暴雪在 UpdateSettings
   中段就 Layout 過了，那時我們的列還沒 Show、它自己那幾條的高度也還沒定
   （高度在後面的 `SetupSetting` 才設），不補這一下視窗會少一列的高度。
3. **不要重用 `EditModeSettingSliderTemplate`**：那個 mixin 在 OnLoad 就把值變更
   接到 `EditModeSystemSettingsDialog:OnSettingValueChanged`（→ 存一個不存在的
   setting），而回呼是 OnLoad 當下綁死的，事後覆寫方法攔不掉。自己拼一份同外觀的：
   `GameFontHighlightMedium` 標籤（100x32）＋ `MinimalSliderWithSteppersTemplate`
   （200 寬），整列 343x32，寬度就跟暴雪那幾條一致。
   `slider:Init(value, min, max, steps, formatters)`，`steps = (max-min)/級距`；
   `formatters = { [MinimalSliderWithSteppersMixin.Label.Right] = fn }`。
   CallbackRegistry 的 function 型回呼叫成 `func(owner, value)`。
   ⚠ `Init` 裡的 `SetValue` 跑在舊的 OnValueChanged 腳本還掛著的時候，要學暴雪
   用 `initInProgress` 擋一下，不然會把上一次的值寫回 DB。

**用透明度藏東西的兩個要點：**

- `SetAlpha` 不是保護函式，戰鬥中對保護框照樣能改，而且 alpha 0 的框仍然吃滑鼠
  （看不見但按得到）—— 這是 `Hide()` 做不到的（保護框戰鬥中 Hide 會被擋）。
- ⚠ **選取框要 `Selection:SetIgnoreParentAlpha(true)`**。`EditModeSystemMixin` 的
  `self.Selection` 是子框，會跟著父層一起透明；alpha 調到 0 之後下次進編輯模式
  就看不到那條列，點不到＝再也叫不出設定，等於把設定鎖死。

相關：[[wow-editmode-blizzard-grid]]、[[project-miliui-perf-tab]]
