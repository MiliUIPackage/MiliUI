#!/usr/bin/env python3
"""畫 Cell「隊伍目標」箭頭：隊友框與目標框中間那顆實心三角形。

    python3 .claude/scripts/cell-target-arrow.py

輸出 AddOns/Cell/Media/Icons/target-arrow.png（64×64，朝右）。要改形狀改這裡再跑，不要手改 PNG。

- 只畫一個方向，其他三向由 PartyFrame.lua 的 SetRotation 轉（貼圖必須是正方形、圖形置中）。
- 遊戲裡只有 14px 左右，疊在會動的場景上：白色實心＋黑邊，不留任何細節。
- 圖形（含黑邊）在指向那一軸佔 42/64，PartyFrame.lua 的 ARROW_GLYPH 靠這個數字把箭頭塞進間距，
  改了寬度兩邊要一起改。
"""

import os

from PIL import Image, ImageDraw, ImageFilter

OUT, S = 64, 8
W = OUT * S
EDGE = 5      # 黑邊粗細（成品像素）
# 三角形本體（成品像素）：左緣 16、尖端 48，高 44；加黑邊後橫向約 11～53
TRI = [(16, 10), (48, 32), (16, 54)]

HERE = os.path.dirname(os.path.abspath(__file__))
DEST = os.path.join(HERE, "..", "..", "AddOns", "Cell", "Media", "Icons", "target-arrow.png")


def main():
    body = Image.new("L", (W, W), 0)
    ImageDraw.Draw(body).polygon([(x * S, y * S) for x, y in TRI], fill=255)
    edge = body.copy()
    d = ImageDraw.Draw(edge)
    pts = [(x * S, y * S) for x, y in TRI]
    d.line(pts + pts[:2], fill=255, width=EDGE * 2 * S, joint="curve")

    body = body.resize((OUT, OUT), Image.LANCZOS)
    edge = edge.resize((OUT, OUT), Image.LANCZOS)
    # 顏色＝本體的白壓在黑邊上，透明度＝黑邊的外緣
    im = Image.merge("RGBA", (body, body, body, edge))
    im.save(DEST, optimize=True)
    box = im.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
    print(os.path.relpath(DEST), im.size, "外框", box, "橫向", box[2] - box[0], os.path.getsize(DEST), "bytes")


if __name__ == "__main__":
    main()
