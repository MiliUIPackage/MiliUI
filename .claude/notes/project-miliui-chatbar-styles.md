---
name: project-miliui-chatbar-styles
description: MiliUI_ChatBar 的按鈕樣式（2026-12-13）：六款、Styles.lua 的三個入口、存檔代號與顯示名分開、樣式只在脫戰排版時切換、滑過用輪詢不聽離開事件；全部未實機
metadata:
  type: project
---

快捷聊天列 2026-12-13 加了「按鈕樣式」下拉（設定頁一般分頁，`cb.Style`，預設 `classic`＝原本那款，沒做遷移）。
使用者先看草稿圖（要 OW2 質感、沿用現有骰／碼錶／重置圖示不重畫），再說「樣式都要做」。

- **六款代號**（存檔值，`Styles.lua` 的 `S.ORDER`）：`classic`／`chip`（彩色斜切塊）／`plate`（深牌＋底部色線）／`tag`（白牌＋左側色塊）／`pips`（斜格、字仍在上方）／`hex`（六角）。
  顯示名只在語系檔（`STYLE_<代號>`），改名不必遷移。顯示名「經典／彩旗／夜幕／名牌／充能／蜂巢」是使用者 2026-12-13 定案的（我提案、使用者說「整組採用」；使用者要求命名先討論再定，下次加樣式也先提候選）。
- **分工**：版面仍是 `ChatBar.lua` 的 `UpdateLayout`；`Styles.lua` 只回答 `S.Def()`（inside／gap／bg／aspect／minH）、`S.Layout(bu,w,h)`（擺貼圖，只在脫戰）、`S.Paint(bu)`（上色，戰鬥中也安全）。
  按鈕色仍存在 `bu.Icon` 的頂點色上，非經典款只是把它 alpha 0。
- **樣式只在 `UpdateLayout` 裡 `S.Sync()`**：換樣式會動 secure 鈕（骰／開怪／重置）的大小位置，戰鬥中改設定要等脫戰那次排版，`S.active` 跟畫面一起換。
- **形狀全部是按鈕自己的貼圖、不建子框**（secure 鈕的貼圖不受保護）。斜切＝左端蓋＋中段＋右端蓋三張拼，光暈同理；貼圖由技能 miliui-chatbar-icons 的 `chatbar-shapes.py` 產生，幾何常數兩邊要一致。
- **滑過**：進入走按鈕 OnEnter 與 Sink 的 OnHyperlinkEnter 兩條路（[[wow-hyperlink-region-steals-hover]]），離開順序會交錯 ⇒ 不聽離開事件，有按鈕亮著時每幀 `IsMouseOver(hoverTop)` 輪詢。
- 字在按鈕裡的樣式：按鈕高度下限＝字級 × minH、不描邊、不畫底條、點擊矩形不往上撐；六角固定長寬比、不吃自適應寬度。

**全部未實機**（只做了 Styles.lua 的離線煙霧測試與貼圖拼裝合成圖）。新增了 Styles.lua 與七張貼圖 ⇒ 要重開遊戲（[[wow-new-file-needs-client-restart]]）。
