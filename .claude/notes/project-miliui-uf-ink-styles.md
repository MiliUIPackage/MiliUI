---
name: project-miliui-uf-ink-styles
description: MUF 水墨四款樣式（潑墨 splash／水墨 wash／朱墨 zhu／一筆 stroke，2026-12-01）——框後面墊 Gemini 墨跡、圓形 2D 頭像＋圓相；墨跡幾何、光暈範圍、錨定推開、未實機的地方
metadata:
  node_type: memory
  type: project
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-11-30T19:32:38.272Z
---

2026-12-01 參考 GW2UI 的「框後面墊一大團墨」做的四款 MUF 樣式，使用者四款都要（共二十二款）。**同日使用者實機看了潑墨（玩家＋目標＋目標的目標），回「效果非常好」**；其餘三款與隊伍／首領框未實機。這次的流程整理成技能 `miliui-uf-style-workflow`（見 [[feedback-uf-offline-preview]]）。

- **貼圖**：Gemini 生的原圖＋腳本後製，技能 `miliui-ink-textures`（`source/` 原圖、`scripts/build.py` 產 `Media/ink-*.png` 並印出 `Core/Media.lua` 的 `M.INK`／`M.INK_ENSO`）。程序算的筆觸被嫌收尾突兀，見 [[feedback-organic-strokes-ai-not-procedural]]。GW2UI 沒授權檔，只參考做法。
- **墨跡**（`frame.ink` ＝ 樣式 id，"none" 不畫；`Core/Ink.lua`）：`Ink.Geometry(udb)` 純函式只看設定表，起筆對頭像中心、ex 對血條遠端、my 對「名字行頂～能量條底」中線，k 垂直拉伸；頭像在右就翻轉。沒有圓形頭像（「某某的目標」或玩家自己在別的樣式開）⇒ 貼圖左緣對齊條左緣 −4。示意圖（StylePicker）用同一支。層級 0（同底板），在驅散光暈（2）底下。顏色 `inkColor`／`inkAccent`／`inkAlpha` 在 PRESERVE，`ink` 本身不保留。
- **光暈範圍（使用者指定）**：驅散光暈、滑鼠框、選取框只框血條＋能量條＋顯示中的魔力小條／資源條（元素薩這種能量條＋魔力的情況靠既有的 BELOW_ELEMENTS）。`BodyBounds` 加了「圓形頭像一律不收」。
- **頭像**：`portrait.shape = "circle"` 一律走 2D（PlayerModel 不能加遮罩），底色與 2D 圖套 `TempPortraitAlphaMask`；`ring = "enso"` 畫成 2R ÷ inner 見方，凸出頭像約 0.386R。
- **排法**：大框 220×46（頭像 46、條欄 162 從 58／0 起）、窄框（專注／寵物）150×32、隊伍 160×30。頭像在右的是目標／專注／首領／**寵物**（寵物貼在玩家左邊，頭像在右筆尾才往外拖）。減益列、首領格距、目標增益列都讓開圓相。
- **錨定推開**（`InkAnchor`／`OwnAnchor`，`StyleAnchor` 是唯一來源）：寵物 x −20；宿主頭像在右、貼在宿主右側的「某某的目標」x 加 12（目標的目標 22、首領的目標 14、專注的目標 17）。
- 離線驗過：原有 18 款 × 12 單位的 `Styles.Build` 輸出跟改之前逐筆相同。驗收工具（本機 Lua 5.5 跑真的 DB／Styles／UnitFrame／Ink 再交 Python 畫）已收進技能 `miliui-uf-style-workflow` 的 scripts/。

**待實機確認**（潑墨的整體觀感使用者已經看過、說好）：潑墨的墨團上下伸到框高兩三倍、兩條筆尾在畫面正中交會，隊伍／首領直排時墨團會疊到相鄰的框（只有潑墨）；專注施法條唱法時蓋掉圓相頂端約 4px；隊伍增益列（預設關）開了會壓到圓相下緣 2px；玩家框的狀態／隊長圖示仍在框頂左端（壓在圓相上）。相關：[[project-miliui-uf-party-styles]]、[[project-miliui-uf-visual-bounds]]。
