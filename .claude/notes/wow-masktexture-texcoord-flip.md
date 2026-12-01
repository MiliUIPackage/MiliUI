---
name: wow-masktexture-texcoord-flip
description: MaskTexture 用 SetTexCoord 翻轉（左右或上下）完全沒有作用——要翻就預先存一張翻好的圖；一張貼圖掛兩張遮罩是可以的
metadata:
  node_type: memory
  type: reference
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-12-01T03:14:34.975Z
---

**MaskTexture 的 SetTexCoord 翻轉無效**：`mask:SetTexCoord(1, 0, 0, 1)`（左右翻）、`(0, 1, 1, 0)`（上下翻）、`(1, 0, 1, 0)`（轉 180°）掛上去之後，
那張遮罩等於沒有（不切任何東西）。不翻的 `(0, 1, 0, 1)` 正常。要用翻過的形狀 ⇒ **每個方向各存一張預先翻好的圖**，遮罩座標一律不翻。

**一張貼圖掛兩張以上的遮罩可以**：效果是交集（兩張都不透明的地方才留下來）。條的兩端各掛一張「端蓋」遮罩（範圍外 CLAMPTOWHITE）就能切出斜角或圓頭，
條多長都不變形（MiliUI_UnitFrames 的 `Core/Shapes.lua`）。

**怎麼確認的**（2026-12-01）：MUF 斜切／膠囊樣式實機只有不翻的左端蓋生效、右端與鏡像全滅 → 換成預翻的圖之後兩端都正常
（中間一度以為沒修好，是永恆版那份還沒拉到最新檔——比對實機截圖前先確認使用者跑的是哪一份）。

**已修**：MiliUI_CooldownManager `Modules/AuraBar.lua` 反向填充（`st.reversed`）的格距遮罩，2026-12-01 改用預翻的
`Media/segmask-<den>-r.png`＋錨右緣往左（`AB.MaskFile(den, true)`／`AB.MaskAnchor`），舊寫法除了翻轉無效、錨點位移的正負號也反了
（不是正向的鏡像）。遊戲內待實機。掃全套組沒有其他 MaskTexture 在翻座標。
相關：[[project-miliui-uf-shape-styles]]、[[project-miliui-ombre-texture]]。
