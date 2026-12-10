#!/usr/bin/env python3
"""產生 AddOns/Cell/Media/Fonts/band.ttf：Cell 矩形／色塊／進度條「剩餘時間色帶」用的實心方塊字型。

色帶是一個 FontString，文字固定、顏色交給引擎的顏色曲線（SetDurationText 的 textColor）
照秘密的剩餘時間挑。要它看起來是一塊填色，字就得是實心方塊——所以這個字型裡 0-9 每個字
都是一塊遠大於字框的實心矩形（左右各多 0.5 em、上下各到 ±2 em）。

⚠ 為什麼要大這麼多（2026-12-11 實機量出來的）：FontString 錨 CENTER 時，這個字型的基線
並不在「框中心往下 0.3 em」，而是在框中心「往上」約 0.4 em——整塊字比預期高了大半個字。
第一版（上下各溢出 0.3 em）下緣因此露出底色；第二版把字形縮回字框內，結果整塊跑到框外、
完全看不到。所以不要去算位置：字形上下各蓋 2 em，位置差一個字高也照樣蓋滿，多的由
holder 裁掉。字級在 Lua 那邊取框高的 0.6 倍（BlockText）。

用法：python3 .claude/scripts/cell-band-font.py      （需要 fontTools）
改了字型要重開遊戲（/reload 不會重載字型檔）。
"""
import os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UPM = 1000
ASC, DESC = 800, -200          # 行高剛好 1 em
OVER_X = 500                   # 左右各溢出的量
Y_MIN, Y_MAX = -2000, 2000     # 上下蓋到哪（相對基線）

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "AddOns", "Cell", "Media", "Fonts", "band.ttf")


def box(x0, y0, x1, y1):
    pen = TTGlyphPen(None)
    pen.moveTo((x0, y0)); pen.lineTo((x0, y1)); pen.lineTo((x1, y1)); pen.lineTo((x1, y0)); pen.closePath()
    return pen.glyph()


def main():
    names = [".notdef", "space"] + ["d%d" % i for i in range(10)]
    cmap = {0x20: "space"}
    cmap.update({0x30 + i: "d%d" % i for i in range(10)})

    solid = lambda: box(-OVER_X, Y_MIN, UPM + OVER_X, Y_MAX)
    empty = TTGlyphPen(None).glyph()
    glyphs = {".notdef": empty, "space": TTGlyphPen(None).glyph()}
    glyphs.update({"d%d" % i: solid() for i in range(10)})

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (UPM, 0 if n in (".notdef", "space") else -OVER_X) for n in names})
    fb.setupHorizontalHeader(ascent=ASC, descent=DESC, lineGap=0)
    fb.setupNameTable({"familyName": "Cell Band", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ASC, sTypoDescender=DESC, sTypoLineGap=0, usWinAscent=ASC, usWinDescent=-DESC)
    fb.setupPost()
    fb.save(os.path.normpath(OUT))
    print("wrote", os.path.normpath(OUT), os.path.getsize(OUT), "bytes")


if __name__ == "__main__":
    main()
