---
name: project-miliui-uf-shape-styles
description: MUF 形狀樣式（2026-12-01 使用者從八款草稿裡全選）：分三批做；1a 共用地基 Core/Shapes.lua（端蓋遮罩、襯底、三段陰影、frame.decor、斜切底板）＋斜切 slant、膠囊 pill；後續批次與未實機的地方
metadata:
  node_type: memory
  type: project
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-11-30T21:40:22.296Z
---

2026-12-01 使用者看了八款新樣式草稿（斜切、膠囊、霓虹、朱印、紋章、水彩、像素、新粗獷），回「八款都做」。分三批：
1a 地基＋斜切／膠囊（已合 master）→ 1b 像素／新粗獷 → 2 霓虹／紋章 → 3 朱印／水彩（素材已後製，技能 `miliui-uf-craft-textures`，貼圖 256 寬，見 [[feedback-texture-size-256]]）。

**1a 的地基（`Core/Shapes.lua`）**：
- **端蓋遮罩**：條／頭像／文字底板的兩端各掛一張（`shape-slant-end.png`、`shape-pill-end.png`，CLAMPTOWHITE），取交集＝形狀，長度怎麼變都不變形。
  遮罩建在每張貼圖自己的框上（`tex:GetParent()`），錨在元件矩形。斜切 K＝0.36、端蓋寬 K·h；膠囊端蓋寬 h/2。圖由技能 `miliui-uf-shape-textures` 產生。
- 血條要掛遮罩的貼圖：兩種底色、填充（含漸染四層，第一次上色後 Extend 補掛）、缺血暗化、吸收盾兩條、治療吸收、治療預估、溢盾光暈兩張、最大生命值損失段、刻度線。超出距離的暗色遮罩（Core/Visibility.lua）也裁。
- **襯底**（形狀的邊框）：邊框色純色貼圖、同形狀、外擴 `Media.BorderInset()`；**斜切左右外擴 t(√(1＋K²)＋K)≈1.42t**，斜邊才跟上下一樣粗。
- **柔和陰影**：`shape-shadow-soft.png`（正圓）三段拼，PAD 0.5、往下 2、alpha 0.5。
- **frame.decor**：樣式的幾何小塊（斜切的速度線），color "unit" 跟著血條填充色（Health 的 ApplyColors 呼叫 `Shapes.TintUnitDecor`，秘密值只傳不讀）。速度線層級 3（在驅散光暈 2 之上）。
- **文字底板 boxStyle "slant"**：斜切底板＋強調色斜條、不畫邊框。頭像 shape "slant"（強制 2D）、ring "white"、shadow "soft"。
- 非方形頭像一律走 2D、不進 BodyBounds。MiniBuild 照抄主框條的形狀與名字底板樣式，斜切時兩條左斜邊接成同一條線。

**數字**：斜切大框 220×46（頭像矩形 58、名牌 110、百分比 17 號）、窄框 150×32、隊伍 160×30（隊長 x12、團標 x8 收進斜切頭像）。膠囊大框 220×46（頭像 46 層級 5 壓在膠囊左端、血條 x 28）。

**未實機**：CLAMPTOWHITE 端蓋實際效果（同寫法 MCDM AuraBar 已上線）、漸染補掛、0 層條的襯底前後、秘密值下的單位色。相關：[[project-miliui-uf-ink-styles]]、[[feedback-uf-offline-preview]]。
