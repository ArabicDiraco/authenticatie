"""Builds the AUTHENTIC wordmark as SVG outlines from Inter Display (SIL OFL 1.1).

Usage: python3 make_wordmark.py <font.ttf> <out_dir>
"""
import sys
from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont

TEXT = "AUTHENTIC"
ACCENT_INDEX = 7          # the "I"
TRACKING = 0.06           # extra letter spacing, as a fraction of the em
INDIGO = "#271F70"
WHITE = "#FFFFFF"
GREEN = "#00F28A"

font_path, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
out_dir.mkdir(parents=True, exist_ok=True)

font = TTFont(font_path)
glyph_set = font.getGlyphSet()
cmap = font.getBestCmap()
upm = font["head"].unitsPerEm
hmtx = font["hmtx"]
kern_pairs = {}
# GPOS kerning is not applied: with all-caps and wide tracking it is negligible,
# and the spacing below is tuned by eye instead.

glyphs = []  # (path_d, x_offset)
x = 0.0
for i, ch in enumerate(TEXT):
    name = cmap[ord(ch)]
    pen = SVGPathPen(glyph_set)
    glyph_set[name].draw(pen)
    glyphs.append((pen.getCommands(), x, i == ACCENT_INDEX))
    advance = hmtx[name][0]
    x += advance + (TRACKING * upm if i < len(TEXT) - 1 else 0)

# Tight vertical bounds from cap height (all letters are capitals).
bounds_pen = BoundsPen(glyph_set)
for ch in TEXT:
    glyph_set[cmap[ord(ch)]].draw(bounds_pen)
x_min, y_min, x_max, y_max = bounds_pen.bounds
# Left side bearing of the first glyph and right side bearing of the last:
first_pen = BoundsPen(glyph_set); glyph_set[cmap[ord(TEXT[0])]].draw(first_pen)
last_pen = BoundsPen(glyph_set); glyph_set[cmap[ord(TEXT[-1])]].draw(last_pen)
left = first_pen.bounds[0]
last_x_offset = glyphs[-1][1]
right = last_x_offset + last_pen.bounds[2]
width = right - left
height = y_max - y_min


def svg(text_color: str) -> str:
    parts = []
    for d, xo, accent in glyphs:
        color = GREEN if accent else text_color
        # Font units are y-up; flip into SVG's y-down space.
        parts.append(
            f'<path fill="{color}" transform="translate({xo - left:.1f},{y_max:.1f}) scale(1,-1)" d="{d}"/>'
        )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width:.1f} {height:.1f}" '
        f'width="{width / upm * 100:.2f}" height="{height / upm * 100:.2f}">'
        "<title>AUTHENTIC</title>" + "".join(parts) + "</svg>\n"
    )


(out_dir / "Wordmark-Indigo.svg").write_text(svg(INDIGO))
(out_dir / "Wordmark-White.svg").write_text(svg(WHITE))
print(f"width/height ratio: {width / height:.3f}")
