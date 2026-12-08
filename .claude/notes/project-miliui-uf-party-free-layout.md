---
name: project-miliui-uf-party-free-layout
description: MiliUI_UnitFrames 隊伍框「自由排列」（每格各自擺）與「依職責排列」（坦／補／輸出固定格）的架構要點與未實機項目（2026-12-09）
metadata:
  node_type: memory
  type: project
  originSessionId: b88baf38-4519-4374-b12f-9c749c98e7f7
  modified: 2026-12-08T16:37:15.095Z
---

2026-12-09 做的，起因是 CurseForge 玩家 Oddi_0987 希望隊伍由 5 個獨立的框組成、各自擺位置。使用者指定分兩階段：
先自由排列，再綁職責。**兩階段都未實機**（只有離線測試）。相關：[[project-miliui-uf-party-styles]]、[[project-miliui-uf-raid-style]]。

**自由排列 `frame.freeLayout`**（只有隊伍框的預設值有；預設關、PRESERVE、沒遷移）
- `frame.slots[n] = { x, y }` ＝ **第 n＋1 格**的畫面座標（語意同 frame.x/y）；第 1 格就是 frame.x/y。
  索引差 1 是故意的（表從 1 連續，存檔與 CBOR 匯出都當一般陣列）。讀寫一律走 `ns.FreeSlot(fdb, idx)`。
- 「第幾格」是 `uf.stackIndex`。`ns.FramePlacement` 先算直線位置（`LineXY`）、該格有座標就換掉 ⇒
  戰鬥中歸位的座標表（`PS.SlotTable`）不用改就讀到同一份。
- 各格獨立：拖之前 `ns.SeedFreeSlots` 把四格寫成直線位置（不取整數，縮放 50% 時步距是半格）。
  哪一格能拖、寫回哪張表在 `ns.StackDragDB`（編輯模式與設定頁預覽共用）；那格的表沒有 point／relPoint，
  `ns.SlotOwner`（弱表）記它屬於哪份 frame，`ns.AttachDrag` 貼畫面時查。
- 整組錨定在別的多格單位上時錨定優先、自由排列不作用。隊伍的目標是「第 n 格貼第 n 格」，自動跟著走。
- 設定頁：開關打開時補座標、關掉不丟；「排回一直線」鈕重來；方向與間距三列 `requires … invert` 反灰。

**依職責排列 `frame.roleSlots`**（同上：預設關、PRESERVE、沒遷移）
- 純函式 `PS.RoleSlots(members, fixed)`／`PS.RoleMap`（`Core/PartySelf.lua`），在「包含自己／誰排第一」的基本順序上再排一次：
  直線排法＝緊密排（坦 → 補 → 輸出，不存在的隊友排最後）；**自由排列＝固定格**（1 坦、2 補、3～5 輸出，
  沒有坦克時第 1 格空著；超額與不存在的塞剩下最小的空格）——這個分法是我的決定。
- 職責：`UnitGroupRolesAssigned` 先 Desecret，讀不到／NONE 當輸出；自己沒指派時照目前專精。
- 重排聽 `GROUP_ROSTER_UPDATE`＋`PLAYER_SPECIALIZATION_CHANGED`，戰鬥中只改欄位、脫戰歸位。
  開著時「自己接在最後」的 secure 歸位不掛（`SlotDriverWanted` 回 false）。
- 編輯模式的選取框名稱在自由排列＋職責時寫職責（暴雪全域 `TANK`／`HEALER`／`DAMAGER`）。

**已知未解**
- 單格單位貼「隊伍框」貼的仍是 party1（或排第一的自己），依職責排列後它不一定在第 1 格。
- 選取框名稱只建一次，設定改了之後名稱不跟（只是標示）。
- 離線測試：`Tests/FreeLayout_test.lua`、`Tests/RoleSlots_test.lua`。
