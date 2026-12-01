#!/usr/bin/env python3
"""層數列透明格距的 REPEAT 遮罩（512×8，純白、只有透明度有內容）：

  segmask-<den>.png    左邊不透明、右端 1/den 透明（從左往右填）
  segmask-<den>-r.png  左右鏡像：左端 1/den 透明（從右往左填）

鏡像那張不能用 SetTexCoord(1, 0, 0, 1) 翻同一張圖代替——MaskTexture 的 SetTexCoord 翻轉在遊戲裡完全沒有作用
（2026-12-01 MiliUI_UnitFrames 端蓋遮罩實機確認），所以每個方向各存一張。

在 AddOns/MiliUI_CooldownManager/Media/ 底下跑。den 清單跟 Modules/AuraBar.lua 的 MASK_DENS 一致。
"""
from PIL import Image, ImageOps

W, H = 512, 8
DENS = [2, 4, 8, 16, 32, 64, 128]

for den in DENS:
    clear = W // den
    im = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    px = im.load()
    for x in range(W - clear, W):
        for y in range(H):
            px[x, y] = (255, 255, 255, 0)
    name = f"segmask-{den}.png"
    im.save(name, optimize=True)
    print(f"{name}: 不透明 {W - clear} 欄、右端透明 {clear} 欄")
    name = f"segmask-{den}-r.png"
    ImageOps.mirror(im).save(name, optimize=True)
    print(f"{name}: 左端透明 {clear} 欄、不透明 {W - clear} 欄")
