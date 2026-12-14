---
name: wow-mouse-release-bound-to-pressed-frame
description: 按下之後的放開綁在按下的那個框上（上面蓋吃滑鼠的框也接不住）；停用的 Button 不送 OnClick 但照樣收 OnMouseUp；輪詢看到放開時事件可能還沒派送
metadata:
  node_type: memory
  type: reference
  originSessionId: 76780e88-6784-4cbe-b484-bfdb6b18b4ea
  modified: 2026-12-14T14:28:06.944Z
---

三個實機事實（2026-12-14，MiliUI_Minimap 收納袋拖曳排序三個版本一路踩出來的，見 [[project-miliui-minimap]]）：

1. **一次按住的放開，送回按下的那個框**。拖曳途中在整個畫面 Show 一張 TOOLTIP 層、EnableMouse(true) 的遮罩，
   放開照樣送到底下按下的那顆 —— 那顆若剛好在游標底下（例如拖曳預覽把它排到游標那格），就是一次 OnClick。
   想讓「拖完的放開」不變成點擊，只能從那顆本身擋：`Disable()`（Button）＋`SetMouseClickEnabled(false)`。
2. **停用的 Button 不送 OnClick，但 OnEnter 以外的 OnMouseDown／OnMouseUp 照樣收得到**。
   自己在 OnMouseUp 判點擊的控件，停用擋不住 ⇒ 點擊一律走 OnClick（RegisterForClicks("AnyUp")），
   「停用不算／別處按下不算／移出去才放開不算」暴雪都判好了。
3. **OnUpdate 輪詢 `IsMouseButtonDown` 看到已放開時，放開事件可能還沒派送**（同一幀稍後或下一幀）。
   在那一刻就重排／還原按鈕狀態，那一下放開會用「新的狀態」派送。要在放開派送完之後才做的事，**下一幀**再做。

**How to apply:** 拖曳別人的框（不碰它的腳本、自己輪詢）時：開始拖就停用那顆、關點擊，看到放開的下一幀才收尾還原；
別指望蓋一張框把放開接走。遮罩只能擋「拖的路上別的框對滑過起反應」。
