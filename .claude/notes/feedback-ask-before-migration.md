---
name: feedback-ask-before-migration
description: 要不要開 DB 版本遷移（PROFILE_MIGRATIONS、bump DB_VERSION）先問使用者——推上 master 不等於「已發佈」，由使用者判斷
metadata:
  node_type: memory
  type: feedback
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-12-01T04:12:39.661Z
---

改了樣式或預設值、想補一步存檔遷移之前，**先問使用者要不要遷移**，不要自己決定就寫。

**Why:** 2026-12-01 MUF 像素樣式的頭像往內挪，我直接寫了 v34 遷移，使用者回「不用遷移，這個沒發佈，以後要不要遷移先問過我」。
像素樣式已經推上 master，但使用者不把它當成已發佈（玩家還沒拿到／還在調），舊存檔重新套用一次樣式就好；
遷移一旦發出去就收不回（版本號只會往上、值閘要永遠維護）。

**How to apply:** 計畫裡標出「這次動到哪些已套用過的存檔值」，交件前用一句話問「要補遷移嗎？」；
沒問到就不寫 PROFILE_MIGRATIONS、不 bump `ns.DB_VERSION`，回報時告訴使用者「舊存檔要重新套用一次樣式」。
相關：[[project-miliui-uf-shape-styles]]、[[feedback-let-user-pick]]。
