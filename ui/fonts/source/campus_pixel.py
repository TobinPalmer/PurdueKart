#!/usr/bin/env python3
"""Build ui/fonts/CampusPixel.ttf: Pixelify Sans with a closed, square-stemmed B.

Pixelify's B leaves its middle bar short of the stem and notches the stem's corners, so at the
game's sizes "Bell", "Back" and "Battle" read as "Gell", "Gack" and "Gattle". The new B is the
font's own 8 with a straight, square-cornered stem: an outer contour and two closed counters,
at both ends of the wght axis (400 default, 700 through the one gvar tuple).

usage: python3 ui/fonts/source/campus_pixel.py "PixelifySans[wght].ttf" ui/fonts/CampusPixel.ttf
"""
import sys

from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables.TupleVariation import TupleVariation

src, dst = sys.argv[1], sys.argv[2]
font = TTFont(src)
glyph_name = font.getBestCmap()[ord("B")]
assert glyph_name == "B", glyph_name

# Contours at wght 400 and wght 700, point for point. The outer runs clockwise and the two
# counters anticlockwise, as the font's other glyphs do. The right side and the counters match
# the 8 exactly; only the stem differs.
REGULAR = [
    [(60, -12), (60, 631), (433, 631), (433, 540), (525, 540), (525, 350), (433, 350), (433, 270),
        (525, 270), (525, 78), (433, 78), (433, -12)],
    [(161, 88), (423, 88), (423, 260), (161, 260)],
    [(161, 359), (423, 359), (423, 530), (161, 530)],
]
BOLD = [
    [(61, -11), (61, 638), (453, 638), (453, 552), (542, 552), (542, 331), (453, 331), (453, 297),
        (542, 297), (542, 74), (453, 74), (453, -11)],
    [(188, 125), (414, 125), (414, 246), (188, 246)],
    [(188, 381), (414, 381), (414, 501), (188, 501)],
]

glyf = font["glyf"]
old = glyf[glyph_name]
assert not old.isComposite()
program = getattr(old, "program", None)
assert program is None or not program.getBytecode(), "B carries hinting instructions that index its points"
old_variations = font["gvar"].variations[glyph_name]
assert len(old_variations) == 1 and old_variations[0].axes == {"wght": (0.0, 1.0, 1.0)}
old_phantoms = old_variations[0].coordinates[-4:]

pen = TTGlyphPen(None)
for contour in REGULAR:
    pen.moveTo(contour[0])
    for point in contour[1:]:
        pen.lineTo(point)
    pen.closePath()
glyph = pen.glyph()
glyph.recalcBounds(glyf)
glyf[glyph_name] = glyph

coordinates = list(glyph.coordinates)
expected = [point for contour in REGULAR for point in contour]
assert coordinates == expected, (coordinates, expected)

deltas = []
for regular, bold in zip(REGULAR, BOLD):
    assert len(regular) == len(bold)
    for (x0, y0), (x1, y1) in zip(regular, bold):
        deltas.append((x1 - x0, y1 - y0))
# Phantom points: keep the original's advance growth (586 -> 603) and fixed origin.
deltas += [delta if delta is not None else (0, 0) for delta in old_phantoms]
font["gvar"].variations[glyph_name] = [TupleVariation({"wght": (0.0, 1.0, 1.0)}, deltas)]

# The left side bearing and advance are unchanged, so hmtx and HVAR stay as they are.
assert font["hmtx"][glyph_name] == (586, glyph.xMin), (font["hmtx"][glyph_name], glyph.xMin)

# A modified version takes its own name. Pixelify Sans reserves no font name, but the edit should
# not pass for the original. Copyright (0) and licence (13, 14) stay; the trademark notice (7)
# names the original and goes.
NAMES = {
    1: "Campus Pixel",
    3: "1.000;NONE;CampusPixel-Regular",
    4: "Campus Pixel Regular",
    5: "Version 1.000; Pixelify Sans 1.000 with a closed B",
    6: "CampusPixel-Regular",
    25: "CampusPixel",
}
name_table = font["name"]
for record in list(name_table.names):
    if record.nameID == 7:
        name_table.removeNames(nameID=7)
    elif record.nameID in NAMES:
        record.string = NAMES[record.nameID]
for record in name_table.names:
    text = record.toUnicode()
    if record.nameID not in (0, 9, 13, 14):
        assert "Pixelify" not in text or record.nameID == 5, (record.nameID, text)

font.save(dst)
print("wrote", dst)
