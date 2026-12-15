---
name: project-cell-party-targets
description: Cell「隊伍目標」框的尺寸／位移／箭頭與設定頁（樣式卡＋可拖預覽＋滑桿，使用者選 B 加 C 的拖曳）：哪支函式管什麼、寵物與 NPC 框為什麼錨在 slot、矮框的單行文字；2026-12-15 完成，未實機
metadata:
  type: project
---

玩家回報「同樣大小的框會認錯誰是隊友誰是目標」。2026-12-15 給使用者三個可操作的設計稿（A 滑桿、B 樣式卡＋微調、C 預覽裡拖），
選定 **B 加上 C 的拖曳**。設定頁順序：啟用／位置／箭頭 → 預覽 → 四張樣式卡 → 四條滑桿 → 顏色。

- **數字只有一處解讀**：`F.GetPartyTargetGeometry(layout, db)`（`RaidFrames/Groups/PartyFrame.lua`，純函式）。`width`／`height` 存 0＝跟著隊伍框，
  設定頁把「剛好等於隊伍框」存回 0；`offset` 0＝對齊隊友中線；橫排時同一組設定轉九十度（左＝上、右＝下）。
- **預設是「箭頭」樣式**（2026-12-15 使用者拍板，含遷移）：`style` 存**名字**（`Cell.partyTargetStyles`），大小每次照隊伍框比例算，換版面會跟著縮放；
  動過任何一個數字就把五個數字全寫出來、`style` 變 `"custom"`，數字剛好等於某個樣式又會變回那個樣式。遷移在 `F.MigratePartyTargets`（Core 補預設值之前叫），
  以「沒有 style 這個鍵」當標記：沒調過的換成箭頭，調過間距或大小的留著自己的數字；左右、開關、顏色一律不動。
- **擺放只有一處**：`F.PlacePartyTarget(b, playerButton, layout, slot)` 管大小、位置、箭頭、文字。設定頁的預覽也叫它（[[feedback-preview-shares-real-paint-code]]）。
- **寵物框與 NPC 框錨在 `playerButton.targetSlot`，不是目標框**：slot 是跟隊友等高、外緣到目標框外緣的隱形框，目標框上下移動或變矮都不會拖著它們跑。
- **文字**：`B.LayoutPartyTargetText`（UnitButton.lua）。放不下兩行就改成名字靠左、血量靠右。框有自己的尺寸時名字用**固定寬度的 FontString 讓引擎截斷**，
  因為副本裡怪的名字是秘密值，`F.UpdateTextWidth` 那套一個字一個字量的截法讀不到。尺寸沒改過的維持舊截法，畫面不變。
- 預覽按鈕的名字要含 `PreviewButton`，不然指示器會去建光環容器；單人時預覽用「隊伍」情境會切到的版面，不是目前的。
- 只在五人隊伍出現（掛在隊伍框旁邊，單人與團隊都沒有）。使用者自己單人打開時以為壞了 ⇒ 預覽框多一行黃字說明，入隊後自動消失。
- 四條滑桿一排時每條只有 88 寬，`CreateSlider` 預設 48 寬的輸入框會蓋到兩端的數字，要縮成 34。
- 箭頭貼圖 `Media/Icons/target-arrow.png` 由 `.claude/scripts/cell-target-arrow.py` 畫（新媒體檔，要重開遊戲）；間距小於 5 不畫，設定頁用黃字說明。
- 行為差異：隊伍框**橫排**而且以前自訂過寬度的人，目標框從靠左對齊變成置中。

驗證到哪：離線模擬跑真的 Widgets.lua／設定頁／幾何函式（47 項拖曳與樣式、704 組舊設定位置比對）；設定頁 2026-12-15 使用者實機看過正常；**隊伍裡的實際框還沒看過**，戰鬥中改設定、寵物與 NPC 框的錨定、秘密名字截斷要實機確認。
