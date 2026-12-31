#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Draws godot/textures/icons.png (8 x 4 little pictures, white on black) and the flag of the ship.

The order is the same as in crates/framediskhaven-core/src/icon.rs. Needs fonttools, Pillow and rsvg-convert.
"""
import io
import subprocess
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FONT = TTFont(ROOT / "godot/fonts/SairaSemiCondensed-Bold.ttf")
GLYPHS, CMAP = FONT.getGlyphSet(), FONT.getBestCmap()
OUT = ROOT / "godot/textures"
CELL = 128


def words(text, x, y, size, fill="#fff"):
    scale, pen_x, parts = size / FONT["head"].unitsPerEm, 0, []
    for letter in text:
        glyph = GLYPHS[CMAP[ord(letter)]]
        pen = SVGPathPen(GLYPHS)
        glyph.draw(pen)
        parts.append(f'<path transform="translate({pen_x} 0)" d="{pen.getCommands()}"/>')
        pen_x += glyph.width
    return f'<g fill="{fill}" stroke="none" transform="translate({x - pen_x * scale / 2} {y}) scale({scale} {-scale})">{"".join(parts)}</g>'


SHEET = '<path d="M28 12h48l24 24v80H28z"/><path d="M76 12v24h24"/>'


def page(inside):
    return SHEET + inside


ICONS = [
    "",
    '<rect x="14" y="24" width="100" height="80"/><circle cx="42" cy="50" r="9"/><path d="M16 94l30-28 20 18 18-22 28 30"/>',
    '<rect x="14" y="24" width="100" height="80"/><path d="M34 24v80M94 24v80M14 50h20M14 78h20M94 50h20M94 78h20"/><path fill="#fff" d="M54 48v32l26-16z"/>',
    '<path d="M46 92V30l54-12v62"/><path d="M46 48l54-12"/><ellipse fill="#fff" cx="33" cy="94" rx="14" ry="11"/><ellipse fill="#fff" cx="87" cy="82" rx="14" ry="11"/>',
    '<rect x="18" y="20" width="92" height="88"/><path d="M64 20v44" stroke-dasharray="8 7" stroke-width="14"/><rect fill="#fff" x="53" y="68" width="22" height="24"/>',
    '<path d="M42 32L12 64l30 32M86 32l30 32-30 32M74 22L54 106"/>',
    page('<path d="M42 56h44M42 74h44M42 92h28"/>'),
    page(words("PDF", 64, 88, 40)),
    '<rect x="14" y="22" width="100" height="84"/><path d="M14 48h100M14 77h100M46 22v84M80 22v84"/>',
    '<rect x="12" y="20" width="104" height="66"/><path d="M64 86v14M40 112l24-14 24 14"/><path stroke-width="11" d="M38 72V56M60 72V40M82 72V50"/>',
    '<path d="M64 34C50 22 32 20 12 22v76c20-2 38 0 52 12 14-12 32-14 52-12V22c-20-2-38 0-52 12zM64 34v74"/>',
    '<circle cx="64" cy="64" r="49"/><ellipse cx="64" cy="64" rx="21" ry="49"/><path d="M15 64h98M23 38h82M23 90h82"/>',
    '<path d="M48 16c-22 0-10 40-30 48 20 8 8 48 30 48M80 16c22 0 10 40 30 48-20 8-8 48-30 48"/><path stroke-width="12" stroke-linecap="round" d="M50 64h.1M64 64h.1M78 64h.1"/>',
    '<ellipse cx="64" cy="28" rx="44" ry="15"/><path d="M20 28v72c0 20 88 20 88 0V28M20 52c0 20 88 20 88 0M20 76c0 20 88 20 88 0"/>',
    '<rect x="12" y="20" width="104" height="88"/><path d="M30 46l20 18-20 18M62 86h32"/>',
    '<circle cx="64" cy="64" r="16"/><circle cx="64" cy="64" r="35"/><path stroke-width="15" d="M64 28V10M64 100v18M28 64H10M100 64h18M38.500 38.500L26 26M89.500 89.500L102 102M38.500 89.500L26 102M89.500 38.500L102 26"/>',
    '<rect x="12" y="20" width="104" height="88"/><path d="M12 42h104"/><path fill="#fff" d="M52 56v36l30-18z"/>',
    '<circle cx="64" cy="64" r="50"/><circle cx="64" cy="64" r="14"/><path d="M64 30a34 34 0 0 1 34 34"/>',
    words("Aa", 64, 92, 92),
    '<path d="M64 12l46 26v52l-46 26-46-26V38zM18 38l46 26 46-26M64 64v52"/>',
    '<circle cx="40" cy="44" r="25"/><path d="M58 62l50 50M88 92l15-15M74 78l12-12"/>',
    page(words("PY", 64, 90, 48)),
    page(words("JS", 64, 90, 48)),
    '<path d="M38 36h52c18 0 26 26 26 48 0 16-14 18-24 2l-6-8H42l-6 8C26 102 12 100 12 84c0-22 8-48 26-48z"/><path d="M42 46v22M31 57h22"/><circle fill="#fff" cx="86" cy="57" r="5"/>',
]

# a skull with two sabres, drawn for this ship
FLAG = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 768 512" width="768" height="512">
<rect width="768" height="512" fill="#0b0b0c"/><g stroke="#d9d4c4" fill="none" stroke-width="20" stroke-linecap="round">
<path d="M210 440C330 400 480 300 566 140M558 440C438 400 288 300 202 140"/>
<path stroke-width="13" d="M236 396c22 8 34 24 38 48M532 396c-22 8-34 24-38 48"/></g>
<path fill="#e6e1d2" d="M384 64c-86 0-136 56-136 128 0 44 18 70 44 88l6 48c30 14 58 18 86 18s56-4 86-18l6-48c26-18 44-44 44-88 0-72-50-128-136-128z"/>
<g fill="#0b0b0c"><ellipse cx="330" cy="204" rx="36" ry="40" transform="rotate(-12 330 204)"/>
<ellipse cx="438" cy="204" rx="36" ry="40" transform="rotate(12 438 204)"/><path d="M384 236l-20 42h40z"/>
<path d="M336 304h8v36h-8zM362 306h8v40h-8zM398 306h8v40h-8zM424 304h8v36h-8z"/></g></svg>"""


def draw(svg):
    made = subprocess.run(["rsvg-convert"], input=svg.encode(), stdout=subprocess.PIPE, check=True)
    return Image.open(io.BytesIO(made.stdout))


def main():
    assert len(ICONS) == 24
    cells = "".join(f'<g transform="translate({n % 8 * CELL} {n // 8 * CELL})">{body}</g>' for n, body in enumerate(ICONS))
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{CELL * 8}" height="{CELL * 4}"><rect width="100%" height="100%"/>'
           f'<g fill="none" stroke="#fff" stroke-width="8" stroke-linejoin="round" stroke-linecap="round">{cells}</g></svg>')
    draw(svg).convert("L").save(OUT / "icons.png", optimize=True)
    draw(FLAG).convert("RGB").save(ROOT / "godot/ship/flag.png", optimize=True)


if __name__ == "__main__":
    main()
