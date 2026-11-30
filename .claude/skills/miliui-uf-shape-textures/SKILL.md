---
name: miliui-uf-shape-textures
description: 重新產生 MiliUI_UnitFrames 形狀樣式用的遮罩與小圖（Media/shape-slant-end.png 斜切端蓋、shape-pill-end.png 膠囊端蓋、shape-segmask-8.png 分格 REPEAT 遮罩、shape-heart.png 像素愛心、shape-shadow-soft.png 柔和陰影）。當使用者說「斜角太斜／不夠斜」「膠囊圓頭有鋸齒」「分格的縫太寬」「愛心換個樣子」「陰影太重／太淡」「再加一種條的形狀」，或要動 Core/Shapes.lua 的端蓋／陰影常數時使用。圖是 Pillow 腳本算的（幾何、沒有亂數），不要用繪圖軟體手改 PNG。
---

# 形狀樣式的遮罩與小圖

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/shape-*.png --apply
```

| 檔 | 是什麼 | 怎麼用（Core/Shapes.lua） |
|---|---|---|
| `shape-slant-end.png`／`-r`／`-ml`／`-mr` | 「/」的左端（左上三角透明）／右端（轉 180°）；「\」的左端（上下翻）／右端（左右翻） | 端蓋寬＝k·h |
| `shape-pill-end.png`／`-r` | 膠囊的左端（半圓）／右端（左右翻） | 端蓋寬＝h/2 |
| `shape-segmask-8.png` | 分格：左 7/8 不透明、右 1/8 透明 | `SetTexture(檔, "REPEAT", "CLAMPTOWHITE")`，遮罩寬＝節距；做法同冷卻管理器的 segmask |
| `shape-heart.png` | 像素愛心（白色剪影） | `SetVertexColor` 上色 |
| `shape-shadow-soft.png` | 模糊的正圓，四邊各留 PAD＝0.5 | 三段拼：左半／中段拉伸／右半，每段高＝元件高 ×(1＋2·PAD) |

**⚠ 遮罩不要用 SetTexCoord 翻**（2026-12-01 實機：斜切／膠囊只有不翻的左端蓋生效，右端與鏡像——都是翻過的——全部沒切到；
另一個可能是「一張貼圖只吃第一張遮罩」，探針 `_MiliMaskProbe` 確認中）⇒ 每個方向各存一張
預先翻好的圖（`flipped_variants()`），`Core/Shapes.lua` 的 `CAP_FILE[形狀][鏡像] = { 左, 右 }`，遮罩 texcoord 一律 (0, 1, 0, 1)。

**端蓋的道理**：一整張形狀遮罩拉到條的大小，條一長斜角就變斜、圓頭就變扁。改成兩端各掛一張「端蓋」遮罩、
`SetTexture(檔, "CLAMPTOWHITE", "CLAMPTOWHITE")`（遮罩範圍外一律保留），兩張取交集就是整條的形狀，長度怎麼變都不變形
（2026-12-01 用 Python 模擬 120／260／400 寬驗過）。陰影同一個道理用三段拼。

遮罩一律建在**貼圖所在的那個框**上（`CreateMaskTexture` 跟被遮的貼圖同框），錨點可以貼別的框；跨框遮罩沒有文件依據，不用
（同 MiliUI_CooldownManager 的 Core/Shape.lua）。形狀的邊框用「襯底」：同形狀、每邊大一圈的邊框色貼圖墊在底下。
