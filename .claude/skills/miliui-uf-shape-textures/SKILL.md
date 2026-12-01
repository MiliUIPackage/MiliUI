---
name: miliui-uf-shape-textures
description: 重新產生 MiliUI_UnitFrames 形狀樣式用的遮罩與小圖（Media/shape-slant-end.png 斜切端蓋、shape-pill-end.png 膠囊端蓋、shape-segmask-8.png 分格 REPEAT 遮罩、shape-heart.png 像素愛心、shape-shadow-soft.png 柔和陰影、shape-pips-*.png 鬥陣特攻的斜格整張遮罩、shape-hex.png／portrait-hexring.png／portrait-hexglow.png 鬥陣特攻的六角頭像遮罩、六角框與框外柔光）。當使用者說「斜角太斜／不夠斜」「膠囊圓頭有鋸齒」「分格的縫太寬」「愛心換個樣子」「陰影太重／太淡」「斜格的縫太寬／斜格的斜率不對」「六角框太粗／太細」「六角的光太大／太淡」「再加一種條的形狀」，或要動 Core/Shapes.lua 的端蓋／陰影常數時使用。圖是 Pillow 腳本算的（幾何、沒有亂數），不要用繪圖軟體手改 PNG。
---

# 形狀樣式的遮罩與小圖

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/shape-*.png --apply
```

只重產斜格那一組（既有的圖被 shrink 過，全部重產會整批變動，不改的別碰）：

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py pips
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/shape-pips-*.png --apply
```

只重產六角那三張（同上）：

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-uf-shape-textures/scripts/shapes.py hex
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/shape-hex.png AddOns/MiliUI_UnitFrames/Media/portrait-hexring.png AddOns/MiliUI_UnitFrames/Media/portrait-hexglow.png --apply
```

| 檔 | 是什麼 | 怎麼用（Core/Shapes.lua） |
|---|---|---|
| `shape-slant-end.png`／`-r`／`-ml`／`-mr` | 「/」的左端（左上三角透明）／右端（轉 180°）；「\」的左端（上下翻）／右端（左右翻） | 端蓋寬＝k·h |
| `shape-pill-end.png`／`-r` | 膠囊的左端（半圓）／右端（左右翻） | 端蓋寬＝h/2 |
| `shape-segmask-8.png` | 分格：左 7/8 不透明、右 1/8 透明 | `SetTexture(檔, "REPEAT", "CLAMPTOWHITE")`，遮罩寬＝節距；做法同冷卻管理器的 segmask |
| `shape-heart.png` | 像素愛心（白色剪影） | `SetVertexColor` 上色 |
| `shape-shadow-soft.png` | 模糊的正圓，四邊各留 PAD＝0.5 | 三段拼：左半／中段拉伸／右半，每段高＝元件高 ×(1＋2·PAD) |
| `shape-pips-<寬高比×100>.png`（0500 … 1427，12 張） | 斜格（鬥陣特攻的血條）：10 格「/」平行四邊形＋兩端斜切，寬 512、高 round(512 ÷ 寬高比)；格距 0.14 × 高、斜率 K | 整張遮罩拉到條的矩形（`PlaceWhole`），檔案照條的 w ÷ h 挑最接近的（`Shapes.PipsFile`） |
| `shape-hex.png` | 六角頭像（尖頂、左右兩邊垂直）白色剪影 128 × 148，頂點與左右邊貼圖邊 | 整張遮罩拉到頭像矩形（`WHOLE_FILE.hex`）；樣式給的矩形 寬 ÷ 高 ＝ cos30° |
| `portrait-hexring.png` | 六角環 256 × 296：灰階＋alpha，外六角貼圖邊、內六角 ＝ `HEX_RING_INNER` 倍；外圈細線（亮）→ 暗縫 → 粗環（上亮下 0.7） | 頭像的 ring "hex"：頂點色 ＝ 職業色；尺寸照 `Shapes.HexRingSize`（頭像矩形每邊少 `HEX_OVERLAP` 再 ÷ 內外比） |
| `portrait-hexglow.png` | 六角柔光 128 × 144：白、外框以內 alpha 1，往外照到六角的歐氏距離淡到 0（`HEX_GLOW_PAD` × 外框高歸零 ⇒ 角是圓的） | 頂點色 ＝ 職業色、alpha 0.55，畫在頭像的層級 1 子框 |

**⚠ 遮罩不能用 SetTexCoord 翻**（2026-12-01 實機：翻過座標的端蓋——右端、鏡像——全部沒切到；換成預先翻好的圖、座標不翻之後兩端都正常。
一張貼圖掛兩張遮罩沒問題）⇒ 每個方向各存一張
預先翻好的圖（`flipped_variants()`），`Core/Shapes.lua` 的 `CAP_FILE[形狀][鏡像] = { 左, 右 }`，遮罩 texcoord 一律 (0, 1, 0, 1)。

**端蓋的道理**：一整張形狀遮罩拉到條的大小，條一長斜角就變斜、圓頭就變扁。改成兩端各掛一張「端蓋」遮罩、
`SetTexture(檔, "CLAMPTOWHITE", "CLAMPTOWHITE")`（遮罩範圍外一律保留），兩張取交集就是整條的形狀，長度怎麼變都不變形
（2026-12-01 用 Python 模擬 120／260／400 寬驗過）。陰影同一個道理用三段拼。

遮罩一律建在**貼圖所在的那個框**上（`CreateMaskTexture` 跟被遮的貼圖同框），錨點可以貼別的框；跨框遮罩沒有文件依據，不用
（同 MiliUI_CooldownManager 的 Core/Shape.lua）。形狀的邊框用「襯底」：同形狀、每邊大一圈的邊框色貼圖墊在底下。

**斜格為什麼是一組整張遮罩、不是 REPEAT 分格＋端蓋**：分格的斜縫要跟兩端的斜邊平行，REPEAT 分格（一張）＋左右端蓋（兩張）
＝ 一張貼圖掛三張遮罩，實機只驗過兩張；填充還要再掛一張前緣切斜的端蓋（`edgeCut`）。整張遮罩一張就有十格＋兩端，
代價是圖會跟著條拉伸 ⇒ **條的寬高比要跟圖一樣斜率才是 K**。所以預先產一組寬高比（5.00 起每次 ×1.1 到 14.27），
執行時照條的寬高比挑最接近的那張（比 log 差）：差 ±5% 以內、斜率誤差 ≤ 0.02，看不出來。
寬高比清單 `PIPS_ASPECTS` 跟 `Core/Shapes.lua` 的 `Shapes.PIPS` 是**同一組數字**（檔名就是它 × 100），改一邊另一邊要跟著改；
條的寬高比超出 5～14.3 的範圍就是拉最邊上那張（斜率跟著偏），真的需要就往兩端多產幾張、兩邊清單一起加。

**六角的三個比例跟 Lua 綁在一起**：`HEX_RING`（環的垂直粗細 ÷ 外框高 0.07）、`HEX_RING_INNER`（＝ 1 − 2 × 0.07 ÷ cos30°，兩邊用同一條式子算）、
`HEX_GLOW_PAD`（0.1）在 `shapes.py` 與 `Core/Shapes.lua` 各一份，改一邊另一邊要跟著改。環與柔光的圖都是「貼滿圖」的幾何（六角的頂點與邊貼圖邊），
圖的像素比例差一點點沒關係（拉到矩形時只影響取樣密度）。環的顏色照覆蓋率加權縮圖（`_save_gray_alpha`），邊緣才不會被外面的 0 拉暗。
