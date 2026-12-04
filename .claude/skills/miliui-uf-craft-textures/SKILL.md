---
name: miliui-uf-craft-textures
description: 重新產生 MiliUI_UnitFrames 朱印、水彩兩款樣式的手作感貼圖（Media/craft-seal.png 印章框、craft-paper.png 宣紙名條、craft-watercolor.png／craft-watercolor-small.png 水彩暈染、craft-brush.png／craft-brush-r.png 毛筆條遮罩），並印出 Core/Media.lua 的 M.CRAFT_*／M.INK.watercolor 數字。當使用者說「印章太細／斑駁看不出來」「宣紙換一張」「水彩暈染太淡／太大」「換一張水彩」「毛筆條太細／飛白太長」「條的起筆不夠圓」，或要動朱印、水彩樣式的貼圖、Core/Shapes.lua 的 WHOLE_FILE.brush 時使用。原圖是 Gemini 生的（source/），後製一律走腳本，不要手改 PNG。
---

# 朱印、水彩的貼圖

```bash
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/miliui-uf-craft-textures/scripts/build.py
cd "/Applications/World of Warcraft/_retail_/Interface" && python3 .claude/skills/wow-png-shrink/scripts/shrink_png.py AddOns/MiliUI_UnitFrames/Media/craft-*.png --apply
```

第一行印出一段 `M.CRAFT_SEAL`／`M.CRAFT_PAPER`／`M.CRAFT_BRUSH`／`M.INK.watercolor`，**整段貼回**
`AddOns/MiliUI_UnitFrames/Core/Media.lua` 的「朱印、水彩樣式的貼圖」那一節（在 `M.INK_ENSO` 後面）。
⚠ `M.INK.watercolor` 不要寫進上面 `M.INK = { … }` 那段：那段是 `miliui-ink-textures` 的 build.py 整段照貼的，下次重產會洗掉。
新貼圖要重開遊戲（/reload 不讀新檔）。

| 原圖 | 貼圖 | 後製 |
|---|---|---|
| `source/seal-frame.jpg`（白底朱印） | `craft-seal.png` 256 見方 | 綠色通道轉 alpha（白 → 透明、印泥 → 不透明）再乘 `SEAL_GAIN`（淡印泥補不透明度，理由見下），白色剪影，遊戲裡上朱色；`inner`＝開口寬 ÷ 整張寬，頭像要比開口大一點才不露縫（`Core/Shapes.lua` 的 `SEAL_OVERLAP`） |
| `source/xuan-paper.jpg`（**黑底**宣紙） | `craft-paper.png` 256 寬 | 亮度轉 alpha，RGB 除以 alpha 去掉黑底預乘（不然撕邊纖維帶黑邊）；**保留紙色**，不上色 |
| `source/watercolor.jpg`、`watercolor-small.jpg`（白底黑水彩） | `craft-watercolor*.png` | 亮度轉 alpha，白色剪影，遊戲裡上血條的填充色（單位色登記）|
| **`Media/ink-stroke.png`**（技能 `miliui-ink-textures` 的「一筆」） | `craft-brush.png` 256 × 32＋`craft-brush-r.png`（左右鏡像） | alpha 拉對比（v > 90 → 255、其餘 × 2.8）→ 扶正（主幹中線的斜率擬合後整欄平移）→ 裁到筆畫上下緣、左端從起筆起、右端截在飛白前段（`BRUSH_CUT`，濃墨主幹 ≥ 85% 寬，腳本有斷言）＋最後一小段水平淡出 → 四邊留 2px 透明 |

- 毛筆條是**從 `ink-stroke.png` 衍生的**：`miliui-ink-textures` 重產過那張，這支要再跑一次。
- 鏡像那張是**預先翻好**的：MaskTexture 的 SetTexCoord 翻轉實機無效（`.claude/notes/wow-masktexture-texcoord-flip.md`）。
  用哪張看**填充方向**、不看頭像側：從右往左填的條用 `-r`，起筆永遠在填充的起點（`Core/Shapes.lua` 的 `BarFlip`；
  飛白那端先長的話殘血只剩幾絲有色）。
- **印章換圖之後 `inner` 會變，`SEAL_OVERLAP` 要跟著調**：印章邊長 ＝ 頭像 ÷ (inner ＋ SEAL_OVERLAP)，兩者的和要維持 ≈ 0.848，
  朱印大框「頭像 39、印章 46 貼滿框高」才不變（框粗的部分往內吃頭像，不往外凸出框體）。改完同步 `Core/Styles/Craft.lua` 那段版面註解、
  `miliui-uf-style-workflow/scripts/muf_render.py` 的 `sealinner`／`sealover` 預設值，跑 `preview.sh seal` 看印章上下緣貼著虛線框。
- **印泥薄的地方在遊戲裡只會變透明、不會變淡**（白色剪影乘朱色）：紙上淡粉紅那幾塊疊在深色底上是暗紅近黑、像燒焦。
  `SEAL_GAIN` 就是在補這個；換圖時三款並排（1.0／1.4／2.0，深底＋灰底各一）看過再定。
- 水彩的錨點（`WATER`／`WATER_SMALL`）是設計值、不是量的，理由寫在腳本裡；小張整張翻過來貼（原圖淡尾在左）。
  改了就跑一次 `miliui-uf-style-workflow` 的 `preview.sh watercolor` 看「某某的目標」那幾列。

生圖的 prompt 與檢查方法同 `miliui-ink-textures`（純白底、四邊留白、無印章／紙紋／文字）。宣紙刻意用黑底生，邊緣纖維才分得出來。
2026-12-01 使用者第一次生的四張就能用。同一天印章重生一次（要更斑駁、更像印泥），prompt 重點：
「vermilion cinnabar seal paste … uneven ink density, granular paste texture, white pinholes, bold blank patches and chipped sections,
rough crumbling edges」＋「**border thickness about 10% of the seal's width**」＋「the chips bite into the border but **never cut all the way through**」
＋「keep the wear bold and chunky so it stays visible when shrunk to 48 pixels」＋「inside and outside completely empty, no stray dots」。
- 框別要更粗：印章大小是用開口反推的，框越粗整顆越大（18% 會從 46 長到 56，凸出框體）。Gemini 照 10% 畫出來實際約 12%，已經是上限。
- 斑駁要粗：256 寬顯示約 46px（縮五倍半），細顆粒縮完只剩「淡一點的紅」。
- 缺口不能切穿：`inner` 是從正中間那一列／欄往外找第一個 alpha > 0.5 量的，那裡斷掉就量錯。腳本印出來的 inner 跟上一次差太多（> 0.05）先懷疑這個。
- 印章四周不能有雜點：裁切靠 alpha > 0.02 的外框，外面一顆點就讓印章偏心、inner 變小。
