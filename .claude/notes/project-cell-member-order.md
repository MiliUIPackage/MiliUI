---
name: project-cell-member-order
description: Cell 版面的「隊內順序」從錨點獨立出來（layout.main.memberOrder）＋主要頁的排列示範圖（點角落選起點、方向與隊內順序用切換鈕）；單欄標頭與合併標頭兩種做法及原因；2026-12-19 完成，未實機
metadata:
  node_type: memory
  type: project
  originSessionId: 60935fd0-0deb-427a-9491-f70372c44e79
  modified: 2026-12-18T17:44:36.060Z
---

玩家（簡中）要「縱向、隊伍列數 4 時，1234 隊在下面、5678 在上面」。Cell 原本用**錨點一個設定同時決定三件事**：隊內成員往哪排、隊伍往哪排、滿列後往哪換行。錨點設左下就能讓 5678 疊在上面，但隊內也跟著倒過來（坦克在最下面）。2026-12-19 把「隊內順序」拆出來，設定頁照使用者選的方案 B 重做。

- **資料**：`layout.main.memberOrder`——`nil` 跟著錨點（舊存檔一格都不動，**沒有寫遷移**）、`"normal"` 由上往下／由左往右、`"reverse"` 反過來。唯一解讀處是 `F.GetMemberOrder(main)`（`RaidFrames/Groups/RaidFrame.lua`），回 `forward, flipped`。手排格子的人（版面預覽）用 `F.GetMemberCorner(main)` 拿「第一人所在的角」，再餵給 `F.GetRaidFramePoints`。
- **兩種標頭兩種做法**：
  - 單欄標頭（隊伍框、團隊的八個分組）：`sortDir = "DESC"`，框完全不動，只是單位倒著發。**理由是 child 1 要留在錨點那一邊**——NPC 框、隊伍寵物、點擊提示都掛在 `CellPartyFrameHeaderUnitButton1` 上，改 `point` 會讓它們跟著第一人飄到遠端。
  - 合併隊伍的標頭有欄：`DESC` 會連欄的順序一起倒，所以改它的 `point`／位移（成員軸），標頭自己的錨角不動。暴雪的標頭會照實際人數縮放，所以人少時仍貼齊錨點。
  - 結果一致：**沒滿的隊一律貼齊起點**（跟 Cell 原本的規則互為鏡像）。「固定五格、坦克永遠對齊遠端」評估過不做：小隊會浮在選單按鈕上方，還得改 NPC 框與寵物小格。
- **設定頁（主要頁）**：右上角 180×88 的示範圖（純色貼圖，照 `groupFilter`／`maxColumns`／`combineGroups` 畫，每隊第一人用強調色），四個角各一顆 10px 把手＝錨點；「方向」「隊內順序」改用 `Cell.CreateSwitch`（補了 `SetTexts`），疊在被藏起來的兩個下拉原位；三列滑桿下移 25。寵物／NPC／特別關注頁照舊用下拉。`CreateArrangementPicker`（`Modules/Layouts/Layouts.lua`）；`UpdateLayoutPreview` 開頭會順手重畫示範圖。
  - **點角落不會翻隊內順序**：`memberOrder` 還是 `nil` 的版面，在錨點移動**之前**先把當下的方向寫成明確值。切方向時不寫（沒選過的繼續跟錨點）。
- **語系**：新標籤只在有翻譯的語系才換，用 `rawget(L, key)`，其他語系保留原本翻好的字——`Groups Per Line`（zhTW／zhCN「每排隊伍數」，因為行／列在繁簡意思相反）、`LAYOUT_ANCHOR_POINT`（zhTW「起點」：`Anchor Point` 在 zhTW 是指示器設定那句「自己的…對齊到單位按鈕的…」的前半，放在版面頁變成一個孤零零的「自己的」）。

**Why:** 使用者要的是玩家一眼看得懂（「示範做進去讓玩家看也挺好的」），所以起點用點的、不用名詞；引擎選「框不動」的做法是因為沒辦法實機，動到的幾何越少越好。

**How to apply:**
- 之後任何「依錨點推成員方向」的新程式都要問 `F.GetMemberOrder`，不要再自己看 `anchor` 的 TOP／LEFT。
- 驗證做到哪：離線用**暴雪原始的 SecureGroupHeaders.lua 跑真的 RaidFrame.lua**，864 種設定、19,536 個位置對獨立模型零誤差；`memberOrder = nil` 與改動前逐格相同；示範圖 1,632 種組合不報錯、不出框、不重疊。**遊戲裡沒看過**：右上角空位夠不夠（「依職責排序」右邊還有職責順序小圖示）、滑桿下移後的版面、隊伍框的 `sortDir`、戰鬥中換人。
- 模擬的坑：mock 的 `SetPoint` 要照遊戲「同名錨點覆蓋」，不然每次更新都多疊一筆、解矩形時指數爆炸（第一次跑直接卡死）。
- 相關：[[project-cell-compact-pets]]、[[project-cell-party-targets]]、[[wow-securegroupheader-refresh-snippet]]、[[feedback-preview-shares-real-paint-code]]
