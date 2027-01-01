#!/usr/bin/env python3
"""Draws fonts/QuotaLevel.ttf and lib/src/quota_glyphs.dart.

Quick settings draws a tile's icon from a font, so each level of the bar is a
glyph of its own: "AI" over a bar, empty to full in steps of 5 %. The letters
are drawn here; no other font's outlines are in it. Needs fonttools:

    nix shell --impure --expr 'with import <nixpkgs> {}; \
      python3.withPackages (p: [ p.fonttools ])' -c tool/quota_level_font.py
"""

import math
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

ROOT = Path(__file__).resolve().parent.parent
STEPS = 20
FIRST = 0xE000
BOX = 37.5  # the drawing's box
SCALE = 40
EM = int(BOX * SCALE)

# The letter A: its outline and the hole in it. Then I.
LETTERS = [
    [(6.75, 20.5), (13.05, 2.3), (17.95, 2.3), (24.25, 20.5), (19.75, 20.5),
     (18.4, 16.6), (12.6, 16.6), (11.25, 20.5)],
    [(15.5, 8.2), (13.78, 13.2), (17.22, 13.2)],
    [(26.55, 20.5), (26.55, 2.3), (30.75, 2.3), (30.75, 20.5)],
]
BAR = (1, 27.5, 36.5, 36.5)
WALL = 2


def pill(left, top, right, bottom):
    """The outline of a bar with round ends, clockwise from the top left."""
    radius = (bottom - top) / 2
    middle = top + radius
    turn = [math.pi * step / 24 for step in range(25)]
    return [(right - radius + radius * math.sin(a), middle - radius * math.cos(a)) for a in turn] + [
        (left + radius - radius * math.sin(a), middle + radius * math.cos(a)) for a in turn
    ]


def right_of(points, x):
    """The part of a convex outline at the right of `x`."""
    kept = []
    for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]):
        if x0 >= x:
            kept.append((x0, y0))
        if (x0 >= x) != (x1 >= x):
            kept.append((x, y0 + (y1 - y0) * (x - x0) / (x1 - x0)))
    return kept


def glyph(level):
    left, top, right, bottom = BAR
    inner = (left + WALL, top + WALL, right - WALL, bottom - WALL)
    empty = right_of(pill(*inner), inner[0] + (inner[2] - inner[0]) * level / STEPS)
    contours = [*LETTERS, pill(*BAR)]
    if level < STEPS:
        contours.append(empty[::-1])
    pen = TTGlyphPen(None)
    for contour in contours:
        points = [(round(x * SCALE), round(EM - y * SCALE)) for x, y in contour]
        points = [p for i, p in enumerate(points) if p != points[i - 1]]
        pen.moveTo(points[0])
        for point in points[1:]:
            pen.lineTo(point)
        pen.closePath()
    return pen.glyph()


def main():
    names = [f"level{level * 100 // STEPS}" for level in range(STEPS + 1)]
    font = FontBuilder(EM, isTTF=True)
    font.setupGlyphOrder([".notdef", *names])
    font.setupCharacterMap({FIRST + i: name for i, name in enumerate(names)})
    font.setupGlyf({".notdef": TTGlyphPen(None).glyph(), **{n: glyph(i) for i, n in enumerate(names)}})
    glyf = font.font["glyf"]
    font.setupHorizontalMetrics({n: (EM, getattr(glyf[n], "xMin", 0)) for n in font.font.getGlyphOrder()})
    font.setupHorizontalHeader(ascent=EM, descent=0)
    font.setupNameTable({"familyName": "QuotaLevel", "styleName": "Regular"})
    font.setupOS2(sTypoAscender=EM, sTypoDescender=0, usWinAscent=EM, usWinDescent=0)
    font.setupPost()
    # The same file from the same drawing.
    font.font["head"].created = font.font["head"].modified = 0
    font.font.recalcTimestamp = False
    font.save(ROOT / "fonts/QuotaLevel.ttf")

    glyphs = "\n".join(
        f"  IconData(0x{FIRST + i:x}, fontFamily: 'QuotaLevel', fontPackage: 'denial_quota'),"
        for i in range(STEPS + 1)
    )
    (ROOT / "lib/src/quota_glyphs.dart").write_text(f"""// Written by tool/quota_level_font.py.
import 'package:flutter/widgets.dart' show IconData;

// Constants, so that a release build keeps these glyphs of the font.
const _levels = [
{glyphs}
];

/// "AI" over a bar with [remaining], 0 to 100, in it. The bar is empty only
/// at 0 and full only at 100.
IconData quotaLevelGlyph(double remaining) {{
  if (remaining <= 0) return _levels.first;
  if (remaining >= 100) return _levels.last;
  return _levels[(remaining / {100 // STEPS}).round().clamp(1, _levels.length - 2)];
}}
""")


if __name__ == "__main__":
    main()
