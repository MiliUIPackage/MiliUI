---
name: miliui-chatbar-icons
description: 重新產生 MiliUI_ChatBar 功能按鈕的卡通圖示（Media/fn-roll／fn-pull／fn-reset 各兩張：-tint 染色層與 -ink 固定層，骰子／開怪倒數的碼錶／重置副本的迴轉箭頭）。當使用者說「骰子圖示重畫」「碼錶太小／看不清楚」「聊天列的圖示外框太粗」「功能按鈕再加一顆圖示」「圖示染色不對」，或要動 ChatBar.lua 的 FUNCTION_ICONS／ICON_SCALE 時使用。圖是 Pillow 腳本畫出來的，不要用繪圖軟體手改 PNG——那樣下次要調就沒有來源了。
---

# 快捷聊天列的功能按鈕圖示

`AddOns/MiliUI_ChatBar/Media/fn-*.png` 六張圖是 `scripts/chatbar-icons.py` 畫出來的。
骰／開／重三顆功能按鈕在色條上方不畫字，畫這個圖示。

## 跑法

```bash
cd AddOns/MiliUI_ChatBar/Media && python3 ../../../.claude/skills/miliui-chatbar-icons/scripts/chatbar-icons.py
```

一定要 `cd` 到 `Media/`（腳本用相對檔名輸出）。需要 Pillow。產出後不要再壓檔，
維持「重跑一次、git 就乾淨」。

## 兩層是怎麼分的（2026-12-10 使用者定案）

使用者看過三種做法的對照（全彩不染／整張染／部分染）選了**部分染、不要亮部**：

- `-tint`：主體白、右下暗面 `SHADE`（＝按鈕色 × 0.72）。遊戲裡 `SetVertexColor(按鈕色)`，
  所以圖示主體永遠跟底下色條同色，玩家自訂顏色也跟著走。染色層鋪滿整個剪影（外框底下也有），
  固定層蓋上去才不會有接縫。
- `-ink`：墨色外框＋細節，不染。

規矩：

- **固定層的細節一律深色**（點數、指針）。頻道色大多偏淺，白色細節在淺色按鈕上會消失。
  唯一的淺色是碼錶的象牙錶面，它四周有墨框包著。
- **不畫高光。**
- 畫面上只有十幾到三十 px：粗外框（`OUTLINE`）、一階暗面、骰子最多五點、碼錶兩根指針。
  再細的縮下去會糊。
- 外框是主體遮罩膨脹出來的（`build()`），三顆粗細一致；加新圖示只要畫主體遮罩與細節。

## 接進插件的地方（ChatBar.lua）

- `FUNCTION_ICONS`：configKey → 檔名前綴。加一顆就加一列＋在腳本的 `__main__` 加一個函式。
- `ICON_SCALE`：圖示邊長 ÷「字體大小」設定。玩家調字級，圖示跟著放大縮小（`SizeLabelIcon`）。
- `SetLabelColor`：字與染色層共用的上色入口。
- 初始顏色是「物件本色」：骰＝象牙、開＝金、重＝銀藍（使用者從六組裡選的），寫在三個
  `AddRGBButton` 呼叫上；玩家自訂色存 `CustomColors`，改初始值不需要遷移。

新增圖檔要**重開遊戲**才載得到，`/reload` 不夠。

## 樣式用的形狀貼圖（2026-12-13）

`Media/shape-*.png` 七張（斜切塊的左／中／右、斜切光暈的端片與中段、六角、六角光暈）是另一支腳本
`scripts/chatbar-shapes.py` 產生的，跑法相同（先 `cd` 到 `Media/`）。全部是白圖，遊戲裡用頂點色上色；
斜切塊三張帶同一條直向亮度（頂端高光往下壓暗）。

- 腳本開頭的 `SLANT`／`GLOW_PAD`／`GLOW_IN`／`HEX_PAD` 要跟 `Styles.lua` 的同名常數一致，改一邊就要改另一邊。
- 一律存 8-bit RGBA（灰階 PNG 遊戲載不載得動沒驗過）。
- 右端的光暈是左端片上下左右都翻；右端蓋因為帶直向亮度不能翻，所以另存一張。
