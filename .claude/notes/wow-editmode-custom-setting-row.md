---
name: wow-editmode-custom-setting-row
description: 暴雪編輯模式的設定視窗要多幾個自己的設定：做成接在視窗外緣的獨立面板（parent UIParent），不能掛進 Settings／視窗底下——那樣會染髒選取流程→快捷列戰鬥中 ClearAttribute 被擋
metadata:
  node_type: memory
  type: reference
  originSessionId: a6a14bba-8d86-451d-93bf-d4ec3610379c
  modified: 2026-12-01T13:05:55.282Z
---

暴雪的系統設定是 C 端列舉（`Enum.EditMode<系統>Setting`），版面又是它自己存的
（`C_EditMode.SaveLayouts`）—— **塞一個它不認得的 setting id 進去只會被丟掉或弄壞整份
版面**。所以是「介面借它的外觀、值自己存」。

## ⚠ 不要掛進 `EditModeSystemSettingsDialog.Settings`（2026-11-30 第一版的錯）

那樣做會 taint。2026-12-01 永恆戰鬥中 `MultiBarRightButtonN:ClearAttribute()` 被擋、點名
MiliUI_QoL，從 forever 原始碼追到的鏈：

1. 列是 `.Settings`（VerticalLayoutFrame）的子框、`layoutIndex` 是插件寫的 ⇒ 暴雪
   `UpdateSettings` 中段自己的 `self.Settings:Layout()` → `BaseLayoutMixin:AddLayoutChildren`
   讀到它 ⇒ 那條執行流程染成插件的。對話框本身也是 `ResizeLayoutFrame`，掛在 dialog 底下一樣會被走訪。
2. 從後置勾補叫 `dialog.Settings:Layout()`／`dialog:UpdateSizeAndAnchors()` 是在汙染下寫
   暴雪欄位（`resetDialogAnchors`），暴雪下一次讀回去也髒。
3. 被染髒的是 `AttachToSystemFrame` → `EditModeSystemMixin:SelectSystem` 後半 ⇒
   **`<快捷列>.isSelected = true` 是髒的** ⇒ 離開編輯模式 `ClearHighlight` 讀它 →
   `UpdateVisibility` … 按鈕欄位全髒（同 [[wow-121-addon-code-in-secure-stack]] 入口 8 的後半段）⇒
   戰鬥中 `ActionBarActionButtonMixin:UpdateAction` → `UpdatePingAttributes`（空格子
   `ClearAttribute("ping-receiver")`，有技能的格子 `SetAttribute`）被擋。
   列沒藏時切去選別的系統（例如玩家框），那個系統的 `isSelected` 也跟著髒。

驗證：編輯模式點那條列再離開，`/dump issecurevariable(MultiBarRight, "isSelected")` 應為 true。

## 正確做法：視窗外緣的獨立面板（2026-12-01 改好，未實機）

範例：`MiliUI_QoL/Modules/BarFade.lua`（下拉＋滑桿）、`MiliUI_Skin/Bars/BagsBar.lua`（勾選框，永恆專用）。
同類成熟做法：Plumber `Modules/Shared/BlizzardEditMode.lua`（同樣 UIParent 子框＋輪詢定位）。

1. `CreateFrame("Frame", nil, UIParent)`，`SetFrameStrata("DIALOG")`＋`SetFrameLevel(200)`
   （視窗 XML 寫死的值，寫常數別讀 —— GetFrameStrata 在 12.1.7 有秘密 aspect）。
   外框 `CreateFrame("Frame", nil, panel, "DialogBorderTranslucentTemplate")`（NineSlice 自己 setAllPoints）。
2. **顯示**：`hooksecurefunc(EditModeSystemSettingsDialog, "UpdateSettings", ...)`，先擋
   `systemFrame ~= dialog.attachedToSystem`，再決定 Show/Hide 自己的面板 —— 只動自己的框。
3. **收起**：面板自己的 OnUpdate 只讀 `dialog:IsShown()`、`dialog.attachedToSystem`，對不上就 Hide。
   **不 HookScript 對話框的 OnShow/OnHide**（`AttachToSystemFrame` 裡的 `self:Show()` 同步跑 OnShow，
   ＝入口 1 那型）。視窗 OnHide 會把 `attachedToSystem` 清成 nil。
4. **定位**：兩點錨在視窗 `BOTTOMLEFT`／`BOTTOMRIGHT`（寬度跟著視窗），列在面板裡自己 SetPoint。
   兩支插件的面板共用全域 `MiliUI_EditDialogDock`（版本號先到先贏，兩份程式碼要一字不差）：照 order
   接成一串，視窗下面放不下就改往上接（預設錨點是 UIParent BOTTOMRIGHT -250,200，下方只有 200）。
   視窗被拖動不用管，相對錨點自己跟著走。
5. 暴雪的 `Layout`／`UpdateSizeAndAnchors`／任何暴雪 Lua 一支都不叫；對暴雪框只讀。

## 列的拼法（兩版通用）

- 整列 343×32、列距 2，跟暴雪那幾條等寬等高。
- **不要重用 `EditModeSettingSliderTemplate`／`DropdownTemplate`／`CheckboxTemplate`**：那些 mixin
  在 OnLoad 就把值變更接到 `EditModeSystemSettingsDialog:OnSettingValueChanged`（→ 存一個不存在的
  setting），回呼是 OnLoad 當下綁死的，事後覆寫方法攔不掉。自己拼一份同外觀的：
  `GameFontHighlightMedium` 標籤（100x32）＋ `MinimalSliderWithSteppersTemplate`（200 寬）／
  `WowStyle1DropdownTemplate`（225 寬）／32×32 `UI-CheckBox-*` 勾選框往左凸 5px。
- `slider:Init(value, min, max, steps, formatters)`，`steps = (max-min)/級距`；
  `formatters = { [MinimalSliderWithSteppersMixin.Label.Right] = fn }`。
  CallbackRegistry 的 function 型回呼叫成 `func(owner, value)`。
  ⚠ `Init` 裡的 `SetValue` 跑在舊的 OnValueChanged 腳本還掛著的時候，要學暴雪
  用 `initInProgress` 擋一下，不然會把上一次的值寫回 DB。
- 「還原變更」只還原暴雪自己的設定：`EnterEditMode` 後置勾記一份、`RevertSystemChanges` 後置勾還原自己的。

## 用透明度藏東西的兩個要點

- `SetAlpha` 不是保護函式，戰鬥中對保護框照樣能改，而且 alpha 0 的框仍然吃滑鼠
  （看不見但按得到）—— 這是 `Hide()` 做不到的（保護框戰鬥中 Hide 會被擋）。
- ⚠ **選取框要 `Selection:SetIgnoreParentAlpha(true)`**。`EditModeSystemMixin` 的
  `self.Selection` 是子框，會跟著父層一起透明；alpha 調到 0 之後下次進編輯模式
  就看不到那條列，點不到＝再也叫不出設定，等於把設定鎖死。

## 反過來：從插件改暴雪**自己**的設定值（例如替玩家勾「隱藏快捷列美術」）

不寫任何暴雪框欄位（`hideBarArt` 這類是 secure 流程算的，寫了整條快捷列就髒），只走 C API：
`C_EditMode.GetLayouts()` → 預設版面（`EditModePresetLayoutManager:GetCopyOfPresetLayouts()`）接在前面，
`activeLayout` 照這個順序算 → 改那一筆 setting 的 value → `SaveLayouts(info)` → `SetActiveLayout(同 index)` 請暴雪自己重讀。
目前用預設版面（現代／經典）、戰鬥中、編輯模式開著時都跳過。範本與完整理由：`MiliUI/Enhance/MasqueBlizzBars_HideBarArt.lua` 開頭註解
（每個版面只做一次、玩家取消就不再勾回去）。

相關：[[wow-editmode-blizzard-grid]]、[[project-miliui-perf-tab]]、[[wow-121-addon-code-in-secure-stack]]
