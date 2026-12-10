---
name: wow-custom-font-text-invisible-cold-login
description: 玩家回報「登入後文字不見、重載才出現」而 debug 顯示文字 shown／有字型／有內容／層級都正常時，先看 font 路徑是不是玩家自己掛的字型（改過的 LibSharedMedia、Fonts\ 下的非官方檔），不要先猜 3D 模型蓋住
metadata:
  node_type: memory
  type: reference
  originSessionId: 214a769a-4b1f-4126-b3af-06081b4c4d95
  modified: 2026-12-10T06:36:43.501Z
---

2026-12-10，MiliUI_UnitFrames，永恆版 zhCN 玩家：每次冷登入玩家框的名字／等級／血量文字不見，`/reload` 後正常。

`/muf debug` 全部正常：文字 shown、visible、有效 alpha 1、矩形正確、level 31 高於頭像模型的 3、隔離器沒錯誤。
唯一的異狀是 `font=Fonts\toux.ttf`——不是官方字型檔名，也不是套組帶的字型。

**真正原因**（玩家自己查出來）：他裝了獨立的 `LibSharedMedia-3.0` 並在裡面加了自己的字型登記行；拿掉那幾行、
把系統戰鬥字型檔換成他要的字型、頭像字型改選「傷害數字」之後就好了。不是套組的 bug。

我當時的誤判：照「不見的字都落在 3D 頭像範圍內」推成模型蓋住，請玩家打 `model:SetAlpha(0)` 與重設層級兩行，都無效。

**How to apply:** 同類回報先問／先看三件事——debug 的 font 路徑是不是套組或官方的、玩家有沒有自己改過 LibSharedMedia 或字型檔、
只開頭像插件還會不會發生（這條當初有寫進回覆，是對的）。`GetFont()` 回得出路徑不代表那個字型檔在冷登入當下畫得出字。
`/muf debug` 的「玩家框疊層」那段（2026-12-09 加的）可以用來排除層級／透明／位置。相關：[[project-miliui-uf-refresh-journal]]、[[wow-fontstring-font-before-settext]]
