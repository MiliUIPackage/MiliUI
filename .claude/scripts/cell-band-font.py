#!/usr/bin/env python3
"""產生 AddOns/Cell/Media/Fonts/band.ttf：Cell 矩形／色塊／進度條「剩餘時間色帶」用的實心方塊字型。

色帶是一個 FontString，文字固定、顏色交給引擎的顏色曲線（SetDurationText 的 textColor）
照秘密的剩餘時間挑。要它看起來是一塊填色，字就得是實心方塊——所以這個字型裡 0-9 每個字
都是剛好填滿「字寬 × 行高」、四邊各多出一點點的實心矩形。

色帶不是靠「一個大字蓋住整格」，而是靠「很多小字鋪滿一片」（Lua 那邊的 BlockText：
列數、欄數都照框的三倍開，由 holder 裁掉多的）。原因是實機（2026-12-11）量不準單一字形
落在哪、畫多大——遊戲裡這批按鈕上的字比要求的字級小（跟舊的內嵌貼圖只有 0.5 倍是同一件事），
字形溢出字框的部分畫不畫也不一定。鋪成一片之後，只要「相鄰的字互相接得上」就會滿：
前進寬度比字形窄（940 對 1000）、字形上下各比行高多 60，接縫一律重疊。

用法：python3 .claude/scripts/cell-band-font.py      （需要 fontTools）
改了字型要重開遊戲（/reload 不會重載字型檔）。
"""
import os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UPM = 1000
ASC, DESC = 800, -200          # 行高剛好 1 em
ADVANCE = 940                  # 比字形窄，相鄰的字重疊
OVER_Y = 60                    # 上下各比行高多一點，相鄰的行重疊

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "AddOns", "Cell", "Media", "Fonts", "band.ttf")


def box(x0, y0, x1, y1):
    pen = TTGlyphPen(None)
    pen.moveTo((x0, y0)); pen.lineTo((x0, y1)); pen.lineTo((x1, y1)); pen.lineTo((x1, y0)); pen.closePath()
    return pen.glyph()


def main():
    names = [".notdef", "space"] + ["d%d" % i for i in range(10)]
    cmap = {0x20: "space"}
    cmap.update({0x30 + i: "d%d" % i for i in range(10)})

    solid = lambda: box(0, DESC - OVER_Y, UPM, ASC + OVER_Y)
    empty = TTGlyphPen(None).glyph()
    glyphs = {".notdef": empty, "space": TTGlyphPen(None).glyph()}
    glyphs.update({"d%d" % i: solid() for i in range(10)})

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (ADVANCE, 0) for n in names})
    fb.setupHorizontalHeader(ascent=ASC, descent=DESC, lineGap=0)
    fb.setupNameTable({"familyName": "Cell Band", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ASC, sTypoDescender=DESC, sTypoLineGap=0, usWinAscent=ASC, usWinDescent=-DESC)
    fb.setupPost()
    fb.save(os.path.normpath(OUT))
    print("wrote", os.path.normpath(OUT), os.path.getsize(OUT), "bytes")


if __name__ == "__main__":
    main()
