#!/usr/bin/env python3
"""產生 AddOns/Cell/Media/Fonts/band.ttf：Cell 矩形／色塊／進度條「剩餘時間色帶」用的實心方塊字型。

色帶是一個 FontString，文字固定、顏色交給引擎的顏色曲線（SetDurationText 的 textColor）
照秘密的剩餘時間挑。要它看起來是一塊填色，字就得是實心方塊——所以這個字型裡 0-9 每個字
都是剛好填滿「字寬 × 行高」的實心矩形。

⚠ 不要讓字形溢出字框（2026-12-11 實機）：第一版上下各多畫 0.3 em、左邊負的起點，遊戲把
字形裁在自己的格子裡，結果下緣整段沒畫，色帶蓋不住底色。現在字形嚴格落在
0..1000 × descent..ascent 裡；不留縫靠的是「前進寬度比字形窄」（940），字與字重疊。
蓋不滿的保險在 Lua 那邊：字級開到框高的兩倍，由 holder 裁切。

用法：python3 .claude/scripts/cell-band-font.py      （需要 fontTools）
改了字型要重開遊戲（/reload 不會重載字型檔）。
"""
import os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UPM = 1000
ASC, DESC = 800, -200          # 行高剛好 1 em
ADVANCE = 940                  # 比字形窄，相鄰的字重疊 60

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "AddOns", "Cell", "Media", "Fonts", "band.ttf")


def box(x0, y0, x1, y1):
    pen = TTGlyphPen(None)
    pen.moveTo((x0, y0)); pen.lineTo((x0, y1)); pen.lineTo((x1, y1)); pen.lineTo((x1, y0)); pen.closePath()
    return pen.glyph()


def main():
    names = [".notdef", "space"] + ["d%d" % i for i in range(10)]
    cmap = {0x20: "space"}
    cmap.update({0x30 + i: "d%d" % i for i in range(10)})

    solid = lambda: box(0, DESC, UPM, ASC)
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
