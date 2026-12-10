---
name: wow-reload-blocked-after-hide
description: 同一次點擊裡先把游標底下的框收掉再 ReloadUI 會被擋（「介面功能因插件而失效」、不重載）；彈窗按鈕一律先跑動作再收
metadata:
  type: reference
---

**症狀**：按確認彈窗的「確定」→ 聊天跳「介面功能因插件而失效」、介面沒重載。若動作是「清存檔＋重載」，存檔清了卻沒重來，畫面停在舊樣子，動任一設定才看到預設值。

**成因（推測，機制沒查到）**：同一次點擊裡先 `Hide` 游標底下的框（彈窗自己、或 `HideUIPanel(GameMenuFrame)`）再呼叫 `ReloadUI()`，`C_UI.Reload()` 被擋。2026-11-14 先在永恆版遊戲選單踩到，永恆 12.1.7 合回正式服後，2026-12-11 正式服的快捷聊天列「重置所有設定」也中；API 文件沒有標任何限制。

**解法（使用者實機確認有效）**：先跑動作、再收框——暴雪的 StaticPopup 本來就是先 OnAccept 才收。共用層 `W.CreateConfirmPopup`／`W.CreateChoicePopup` 已改成這個順序（`AcceptThenHide`；動作裡又把同一個彈窗 Show 出來就不收，靠 `TrackReshow` 包一層 Show 記）。`W.Menu` 的列本來就是先 onClick 再關。

**How to apply**：自己寫按鈕處理器時，`ReloadUI()` 前面不要有任何 Hide；看到「重載被擋」先查點擊路徑上誰先收了框。相關：[[wow-forever-vs-retail-api]]、[[project-miliui-widgets-vendor]]
