---
name: miliui-ink-textures
description: 重新產生 MiliUI_UnitFrames 水墨樣式（潑墨／水墨／朱墨／一筆）的貼圖——框後面的墨跡（Media/ink-splash.png、ink-wash.png、ink-wash-core.png、ink-stroke.png）與頭像外圈的圓相（ink-enso.png），並印出 Core/Media.lua 的 M.INK／M.INK_ENSO 錨點表。當使用者說「墨跡太大／太小」「筆尾拖不夠長」「墨團換一張」「圓相太粗」「頭像跟圓相之間有縫」「再加一款墨跡」「朱色那層太多／太少」，或要動 Core/Ink.lua 的墨跡幾何、Media.lua 的 M.INK 時使用。原圖是 Gemini 生的（source/），後製一律走腳本，不要用繪圖軟體手改 PNG，也不要回頭用程序算筆觸——使用者看過程序版，嫌收尾突兀。
---

# 水墨樣式的貼圖

MUF 的四款水墨樣式（2026-12-01）共用五張貼圖，**都是 `source/` 裡的 Gemini 原圖經 `scripts/build.py` 後製出來的**：

| 貼圖 | 原圖 | 用在 |
|---|---|---|
| `ink-splash.png` | `source/splash.jpg` | 潑墨：起筆炸開的墨團＋拖尾 |
| `ink-wash.png` | `source/wash.jpg` | 水墨：濃墨主幹＋外圈淡墨暈；朱墨的底層（上朱色） |
| `ink-wash-core.png` | 同上，只留濃墨 | 朱墨的上層（上墨色） |
| `ink-stroke.png` | `source/strokes.jpg` 第 5 筆 | 一筆：單筆、長長的飛白收尾 |
| `ink-enso.png` | `source/enso.jpg` | 四款共用的圓相頭像框 |

## 跑法

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-ink-textures/scripts/build.py
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/ink-enso.png AddOns/MiliUI_UnitFrames/Media/ink-splash.png AddOns/MiliUI_UnitFrames/Media/ink-stroke.png AddOns/MiliUI_UnitFrames/Media/ink-wash.png AddOns/MiliUI_UnitFrames/Media/ink-wash-core.png --apply
```

第一行印出一段 `M.INK = { … }`／`M.INK_ENSO = …`，**整段照貼回** `AddOns/MiliUI_UnitFrames/Core/Media.lua`
（裁切框跟著原圖的墨跡範圍走，換圖之後錨點的 0..1 數字一定會變）。第二行是無損壓縮。
新的 PNG 要**重開遊戲**才載得到（/reload 不會讀新檔）。

## 後製做了什麼

- **亮度轉 alpha**：紙白（≥248）全透明、墨黑（≤12）全不透明、中間線性。RGB 全白，遊戲裡 `SetVertexColor` 上色，
  所以墨色、朱色都是設定值，不在圖裡。淡墨暈保留成半透明。
- **裁到墨跡範圍、四周留 16 原圖像素**：貼圖邊緣一定要透明，否則雙線性取樣會在邊上拉出一條直線
  （腳本有斷言，碰到邊就停）。
- **朱墨拆兩層**：`ink-wash-core` ＝ alpha × smoothstep(0.45, 0.8, alpha)，只剩濃墨。底層整張上朱色、上層上墨色，
  淡墨暈就變成朱色、主幹仍是黑的。
- **圓相**：以內緣擬合的圓心為中心切正方形。`inner` ＝ 內緣半徑的 90 百分位 ÷ 半邊——圓形頭像的半徑要蓋到這裡，
  內緣毛邊才不會露出底下的空隙；`outer` ＝ 筆觸最外緣（99 百分位）÷ 半邊，排版時拿來算圓相凸出頭像多少。

## 錨點（`ANCHORS`／`STROKE`）

墨跡怎麼貼到框上由三個錨點決定（原圖像素座標，腳本換算成裁切後的 0..1）：

- `head`：頭像中心落在這個 x（墨團／起筆的位置）
- `end`：血條遠端落在這個 x（之後那段是拖出血條外的筆尾）
- `mid`：「名字那一行頂 ～ 能量條底」那一帶的中線落在這個 y（一筆是腳本自己量的主幹重心）
- `k`：垂直拉伸。原比例畫上去主幹太細，蓋不住名字＋兩條（GW2UI 的墨跡也是壓扁畫的）

數字是 2026-12-01 用三種框大小（大 300×64、中 220×50、小 160×36）並排畫草稿對出來的：主幹要蓋住名字＋兩條、
筆尾要拖出血條右端一截。遊戲裡怎麼用這些數字見 `Core/Ink.lua`。

## 再做一款／換一張原圖

1. 給使用者 prompt 去 Gemini 生（英文；**純白底、純黑墨、四邊留白、不要紅印章／紙紋／文字**、標比例；
   收尾要寫明「brush lifts, tapers into dry-brush streaks, no blunt ends」）。
2. 原圖放進 `source/`，在 `ANCHORS` 加一列（先估 head／end／mid，畫草稿對）。
3. 跑上面兩行，把印出的表貼回 Media.lua；新的一款要在 `Core/Ink.lua`／`Core/Styles.lua` 接線、語系九份補名字。

背景：參考的是 GW2UI 的「框後面墊一大團墨」（`targetshadowoverlay.png`）。GW2UI 沒有授權檔、材質是手繪的，
**只參考做法、不拿檔案**。程序算的筆觸（刷毛模擬＋紙紋飛白）做過一版，使用者嫌收尾突兀，才改成 AI 生圖＋後製。
