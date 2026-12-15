---
name: project-cell-compact-pets
description: Cell 寵物的兩種樣式「一排小格／大框」（layout.pet.compact，預設一排小格、含舊玩家）：切齊規則、上下自動選邊、共用 PetFrame 的安全表頭、提示列避讓、以及哪些地方要問「寵物在不在隊友旁邊」；2026-12-15 完成，未實機
metadata:
  type: project
---

使用者嫌寵物出現後的排版不好看（大小跟隊友一樣、隔著目標框、單人在下面組隊卻在右邊）。2026-12-15 經過幾輪設計稿定案，名字也是使用者挑的。

**切齊規則（使用者定的）**：五人直排且開著隊伍目標 ⇒ 每排兩格，左右貼齊「隊友＋目標」；沒開目標 ⇒ 一隻一列、跟隊友同寬（**不要**把隊友寬度再切兩半）。
寬度照**設定**算，不看當下誰有目標。團隊每個小隊欄下一格；隊伍橫排一個隊友一格。`F.GetPetChipMetrics`（PetFrame.lua）是唯一算的地方。

- `layout.pet.compact` 用「不是 false」讀：nil（舊存檔）也是一排小格。nil 與 true 只差一處——以前拖過團隊寵物位置的人留在原地，直到自己點過樣式。
- 全部走 `PetFrame.lua` 那一個 `SecureGroupPetHeader`（單人 showSolo、隊伍、競技場、團隊），戰鬥中叫寵物會自己補位。隊友旁邊的 `petButton` 只有大框才用。
  **要替寵物欄留位子的地方一律問 `F.ArePetsBesideMembers(layout)`**，不要自己組 `partyEnabled and not partyDetached`；單位找按鈕走 Utils 的 `GetNormalButton`（先問 `F.ArePetsInPetFrame`）。
- 預設貼在隊伍尾端，放不下才換到選單那一頭（`ChooseEnd`，用滿編五人量，免得有人進隊就換邊）。使用者的「團隊」版面離畫面底邊只剩 12，就是會放上方的例子。
  放上方時戰復計時器改站在寵物表頭上面（`F.GetPetDockBesideMenu`）。
- 點擊提示列：寵物不算進隊伍範圍，真的碰到才往外讓（`GetPetRect`）。放左右兩側的不會因為有人叫寵物而跳動。
- 小格是「修剪過」的單位按鈕：UnitButton.lua 的 `TrimmedTo(b)`／`b.isTrimmed`，隊伍目標框也是同一套；`isPartyTarget` 只剩反應色、距離、載具、目標高亮四處在用。
- 「顯示團隊寵物」維持預設關閉。

驗證到哪：離線載入**暴雪原始的 SecureGroupHeaders.lua** 跑真的 PetFrame.lua（6000 多項座標）、提示列 13440 種不重疊；**遊戲裡沒看過**。
相關：[[project-cell-party-targets]]、[[wow-securegroupheader-refresh-snippet]]。
