---
name: project-miliui-flyouts
description: 米利的彈出快捷列 MiliUI_Flyouts —— 自製的 secure flyout 插件（2026-12-08 一夜做完、三輪審查，**全部未實機**、只合進本機 master 沒 push）；文件在哪、怎麼驗、三個最可能壞的引擎假設、push 前要處理的事
metadata:
  node_type: memory
  type: project
  originSessionId: 03c08048-8271-4d3d-b296-e7df9ba62341
  modified: 2026-12-08T00:24:02.305Z
---

**2026-12-08 建立**，`AddOns/MiliUI_Flyouts/`，指令 `/mfly`（`/miliuiflyouts`），SavedVariables `MiliUI_Flyouts_DB`，`Env.NAMESPACE = "MiliUIFly"`。
把技能／物品／巨集疊在一顆快捷列按鈕上，點按鈕或按它的鍵展開，再按 1／2／3 挑選；戰鬥中照常開合、施法、加入、換位。
構想受 Fallen's Flyouts（justawower）啟發，**不含它的程式碼**（那支保留所有權利）；聲明在 TOC Notes、README、關於頁。
架構藍圖見 [[wow-secure-flyout-pattern]]。

**狀態：約 1.36 萬行程式＋6600 行測試（19 支、1.1 萬項斷言），check-all 全過，但一次都沒進過遊戲。**
做法照 [[feedback-plan-opus-verify-workflow]]：主工作階段寫計畫與驗收，Opus 分四階段實作（A1 骨架與純邏輯／A2 secure 引擎／A3 編輯體驗／A4 設定與自動），
再跑三輪「獨立審查 → 修正」（第一輪四個面向、第二輪兩個、第三輪收尾）。最後一輪審查的結論：「到此為止，再做是空轉」，剩下的不確定性都要實機。

## 文件（都在插件資料夾）

- `DESIGN.md`：自足的設計文件（架構、資料模型、root 屬性表、片段清單、各模組對外簽章、行為、效能預算與對帳、用語表、§5.5 引擎假設與退路）。改程式前先讀它。
- `TESTING.md`：給使用者照著做的實機測試清單（P0／P1／P2、效能、永恆版、12.2 PTR）。
- `DECISIONS.md`：143 筆決策（U＝使用者拍板、D／R＝主工作階段、A／F＝實作與修正代理）。
  ⚠ **push 前要處理**：DECISIONS.md 是工作過程記錄（含暫存路徑），不該跟著套組發給玩家——搬走或刪掉；DESIGN／TESTING 可留（比照 `MiliUI_Skin/STYLE.md`）。

## 使用者拍板的（2026-12-08）

名稱 `MiliUI_Flyouts`；「+」放置格要跟快捷鍵一樣大、緊鄰；手把這版不做只留擴充點；正式服＋永恆版、只支援暴雪內建列；
外觀三種可切（1px 黑框預設／職業色邊／暴雪原生）；九語系（英、繁、簡、韓、日、德、法、西、俄）；新手引導＝設定視窗內的說明頁、不彈視窗；
**只合進本機 master、不 push**（等實機驗過）。

## 第一次實機最可能壞的三件事（審查的坦白估計：核心流程全部能動約五到六成把握）

1. **按鍵放開送到哪**：宿主的鍵用優先覆蓋綁定導到 grip，「按住、挑選、放開就關」依賴放開的派送。不對時選單不自動關，但 Esc／再按一次一定關得掉。
2. **無子類型巨集在受限環境的編號**：影響巨集當宿主（含所有自動彈出列）能不能一直掛著。退路是片段只比種類不比編號。
3. **「點一下放下」時 OnReceiveDrag 與 OnClick 的先後**、蓄力法術的放開。
出問題先請使用者開 `/mfly trace` 重現、貼 `/mfly trace show`（會記插件側與片段側各自看到的值），再配 `/mfly debug` 與 `/console taintLog 2`。

## 架構重點（細節在 DESIGN.md）

- secure 幾何、挑選鍵、綁定在執行期**只有片段那一份**；插件脫戰也呼叫同一批子程序（`Root.Sub`）。Lua 的 `Shape`／`Keys` 給設定頁與測試對照（測試逐格比對兩邊一致）。
- 片段不用環境全域，跨呼叫狀態全在 root 的 `st-*` 屬性。片段回呼（`Root.On`）裡不可同步 `Root.Run`／`Root.Sub`，要 `Layout.Later` 延一幀。
- 插件側與受限側的「動作格身分」規則要一致（`Layout.LeadOf` ↔ 片段 `ident`）：受限版 `GetActionInfo` 對坐騎／戰寵／套裝只回種類。第一輪審查的唯一阻斷就是這個。
- 效能：閒置零 OnUpdate、零 ticker；**沒建任何彈出列的玩家不包按鈕、不掛換頁驅動器**；高頻事件只在選單開著時註冊。
- 對暴雪動作按鈕只 `WrapScript`，目前**一個 HookScript 都沒掛**；戰鬥中插件 Lua 不讀宿主（12.2）。
- 不用 StaticPopup、不用暴雪圖示選擇範本與 `IconDataProviderMixin`（會從插件執行流改暴雪檔案層 local）；挑選鍵不寫遊戲綁定、沒有 Bindings.xml。
- 丟掉按鈕上的技能不直接刪：進每設定檔的「最近移除」（5 筆），`/mfly undo`、10 分鐘內放回自動接回一次。
- 測試底座：`Tests/restricted.lua`（受限環境，比遊戲嚴格：白名單、5.1 語法掃描、狀態清單）＋`Tests/game.lua`（真的模組跑在上面，計時器可推進、重入偵測）。

## 2026-12-09 實機第一輪之後

使用者已開始實機測並回報過：提示框被快捷列蓋住（顯示時一律拉回 TOOLTIP 層；真正原因沒查到）、展開時箭頭被選單框線蓋住（開著時收進按鈕內）、
新建的選單沒套外觀（建零件與上色原本擠在同一個廣播、順序不保證 ⇒ 拆成 `FramesCreated`／`FramesBuilt`）、
選單大小改成預設跟快捷列按鈕一樣大（存檔 1.5＝設定頁 100%，滑桿 50–150%；沒寫遷移）。
對照同類插件 1.3.0 的更新說明修了三個同樣的 bug（登入後才把自動彈出列的巨集拖上列沒人認領、登入時背包／物品資料沒到齊導致內容空或錯並進了快取、
「顯示上次用的」充能冷卻回層時閃 bling），並加了**逾時自動收起**（設定檔 `autoClose`，預設 5 秒，戰鬥中靠 secure 心跳，見 [[wow-secure-flyout-pattern]]）。
「點別處關閉」仍只在脫戰有效（戰鬥版要把滑鼠左右鍵暫時綁走，點擊不會傳到遊戲世界，沒做）。

## 開著的事

- 使用者照 `TESTING.md` 實機測；整支是新檔，**要整個重開遊戲**（[[wow-new-file-needs-client-restart]]）；本體還裝著 FallensFlyouts 的話要先停用（兩支同時載入我們會休眠）。
- F3-7a（留給使用者決定）：自動彈出列的巨集還留在藏起來的列上時，從看得到的列丟掉會被認回去。
- 六國語系（韓日德法西俄）沒經母語校對；設定視窗的版面只有冒煙測試、沒看過畫面。
- 網站 FAQ 要加 `/mfly`（[[project-miliui-site-faq]]，agent 不自己改網站）。
- 驗過要 push 時：先處理 DECISIONS.md；考慮第一版要不要 `DefaultState: disabled`。
