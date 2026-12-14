---
name: feedback-reload-setting-popup
description: 要重載才生效的設定，改了就直接彈窗問要不要重載；設定頁說明只講玩家要知道的，不寫實作理由
metadata:
  node_type: memory
  type: feedback
  originSessionId: 76780e88-6784-4cbe-b484-bfdb6b18b4ea
  modified: 2026-12-14T14:48:53.750Z
---

設定改了要重載才生效 ⇒ **改的當下直接跳確認重載的彈窗**（確定＝ReloadUI，取消＝留著設定、下次重載生效），
不要只在說明文字裡寫「要 /reload 才會生效」讓玩家自己去打指令。
值改回跟這一場實際跑的一樣時不必問（記住登入時的值來比）。

說明文字只寫玩家要知道的（關掉會怎樣、要重載），**為什麼這樣設計的理由寫在程式註解，不寫進介面**。

**Why:** 2026-12-14 使用者看 MiliUI_Minimap「美化小地圖」的說明：劃掉「把接管過的東西一項一項還原……所以乾脆只走重載這條路」整段，
說「刪除不必要的說明，且需要 reload 應該直接彈窗確認 reload」。那段字串還把 `**` 原樣顯示出來（遊戲不吃 markdown）。

**How to apply:** 全套組的「需要重載」設定都照這個做；各插件多半已有 `AskReload`（QoL `ns.AskReload`、QuestTracker／Minimap `Options.AskReload`），
彈窗用共用層 `W.CreateConfirmPopup`（先跑動作再收彈窗，ReloadUI 才不會被擋）。介面字串不要寫 `**`。
相關：[[feedback-options-toggle-description]]
