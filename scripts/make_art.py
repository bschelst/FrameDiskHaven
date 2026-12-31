#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Draws the logo, the icon and the Steam library pictures into assets/.

The icon goes to godot/icon.svg too, so change it here and not there.

usage: scripts/make_art.py      (needs fontTools and rsvg-convert)
"""
import math
import random
import subprocess
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets"
FONT = TTFont(ROOT / "godot/fonts/SairaSemiCondensed-Bold.ttf")

VOID, TEXT, AMBER, ICE = "#050b0c", "#eef3ee", "#ffb02e", "#8feeff"
# top, light side, dark side
AMBER_FACES = ("#ffc766", "#f09c1c", "#a5610c")
ICE_FACES = ("#dff9ff", "#8feeff", "#3f9fb2")
SLATE_FACES = ("#47636a", "#2b4147", "#182a2f")
TILT = math.radians(27)


def text(words, x, y, size, anchor="start"):
    """Words as outlines, so nobody needs the font. words = [(string, colour)]"""
    glyphs, cmap, metrics = FONT.getGlyphSet(), FONT.getBestCmap(), FONT["hmtx"]
    scale = size / FONT["head"].unitsPerEm
    parts, pen_x = [], 0
    for string, colour in words:
        for letter in string:
            name = cmap[ord(letter)]
            pen = SVGPathPen(glyphs)
            glyphs[name].draw(pen)
            parts.append(f'<path transform="translate({pen_x} 0)" fill="{colour}" d="{pen.getCommands()}"/>')
            pen_x += metrics[name][0]
    width = pen_x * scale
    left = x - (width if anchor == "end" else width / 2 if anchor == "middle" else 0)
    body = "".join(parts)
    return f'<g transform="translate({left:.2f} {y:.2f}) scale({scale:.5f} {-scale:.5f})">{body}</g>', width


class Scene:
    """Small flat 3D: x to the right, y to the viewer, z up."""

    def __init__(self, cx, cy, radius):
        self.cx, self.cy, self.r = cx, cy, radius

    def at(self, x, y, z=0.0):
        return (self.cx + x * self.r, self.cy + (y * math.sin(TILT) - z * math.cos(TILT)) * self.r)

    def shape(self, points, fill):
        d = " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
        return f'<polygon points="{d}" fill="{fill}" stroke="{fill}" stroke-width="0.6" stroke-linejoin="round"/>'

    def ring(self, radius, colour, width, start=0, end=360, z=0.0, opacity=1.0):
        steps = max(8, int(abs(end - start) / 2))
        points = []
        for n in range(steps + 1):
            a = math.radians(start + (end - start) * n / steps)
            points.append(self.at(radius * math.cos(a), radius * math.sin(a), z))
        d = " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
        return (f'<polyline points="{d}" fill="none" stroke="{colour}" stroke-width="{width * self.r:.2f}" '
                f'stroke-opacity="{opacity}"/>')

    def disc(self, radius, fill, z=0.0):
        x, y = self.at(0, 0, z)
        return f'<ellipse cx="{x:.2f}" cy="{y:.2f}" rx="{radius * self.r:.2f}" ry="{radius * self.r * math.sin(TILT):.2f}" fill="{fill}"/>'

    def tower(self, x, y, side, height, faces, floors=0):
        turn = math.atan2(y, x)
        ways = [turn + math.pi / 2 * n for n in range(4)]
        corners = [(x + side * 0.7071 * math.cos(w + math.pi / 4), y + side * 0.7071 * math.sin(w + math.pi / 4)) for w in ways]
        out = []
        for n, way in enumerate(ways):
            if math.sin(way) <= 0.001:
                continue
            a, b = corners[n - 1], corners[n]
            colour = faces[1] if math.cos(way) < 0.05 else faces[2]
            out.append(self.shape([self.at(*a), self.at(*b), self.at(*b, height), self.at(*a, height)], colour))
            for floor in range(1, floors):
                z = height * floor / floors
                (x1, y1), (x2, y2) = self.at(*a, z), self.at(*b, z)
                out.append(f'<path d="M{x1:.2f} {y1:.2f}L{x2:.2f} {y2:.2f}" stroke="{VOID}" stroke-opacity=".38" stroke-width="{self.r * 0.005:.2f}"/>')
        out.append(self.shape([self.at(*c, height) for c in corners], faces[0]))
        return "".join(out)

    def platter(self, rim=0.026, tracks=True):
        thick = 0.055
        out = [self.disc(1.0, "#6d430b", -thick), self.disc(1.0, "#0d1b1e")]
        if tracks:
            out += [self.ring(r, "#2b4147", 0.004) for r in (0.42, 0.6, 0.78)]
        # the rim is open at the front, that is the way into the harbour
        out.append(self.ring(0.985, AMBER, rim, 112, 428))
        return "".join(out)


def city(scene, seed=11, peak=1.0):
    dice = random.Random(seed)
    towers = []
    for radius, count, side, top in ((0.17, 5, 0.105, 0.86), (0.42, 13, 0.105, 0.56), (0.64, 20, 0.1, 0.32), (0.84, 27, 0.09, 0.13)):
        for n in range(count):
            a = 2 * math.pi * (n + 0.5) / count
            # keep the way in free
            if radius > 0.3 and abs(math.degrees(a) - 90) < 22:
                continue
            height = top * peak * dice.uniform(0.35, 1.0)
            faces = AMBER_FACES if dice.random() < 0.36 else SLATE_FACES
            towers.append([radius * math.cos(a), radius * math.sin(a), side, height, faces])
    towers.append([0.0, 0.0, 0.12, 1.12 * peak, ICE_FACES])
    towers.sort(key=lambda t: t[1])
    return scene.platter() + "".join(scene.tower(*t, floors=max(2, round(t[3] / 0.06))) for t in towers)


def small_disk(big, x, y, radius, seed):
    """A folder further away, with its line to the big one."""
    cx, cy = big.at(x, y)
    far = Scene(cx, cy, big.r * radius)
    dice = random.Random(seed)
    x0, y0 = big.at(0, 0, -0.03)
    out = f'<path d="M{x0:.1f} {y0:.1f}L{cx:.1f} {cy:.1f}" stroke="{AMBER}" stroke-opacity=".55" stroke-width="{big.r * 0.006:.2f}"/>'
    towers = []
    for n in range(9):
        a, r = 2 * math.pi * n / 9, 0.55
        towers.append((r * math.cos(a), r * math.sin(a), 0.24, dice.uniform(0.12, 0.7), SLATE_FACES if n % 3 else AMBER_FACES))
    towers.sort(key=lambda t: t[1])
    return out + far.platter(0.04, False) + "".join(far.tower(*t) for t in towers)


def mark(scene):
    """The city with only three towers, still clear at 16 pixels."""
    towers = ((-0.44, 0.02, 0.34, 0.66, AMBER_FACES), (0.0, -0.12, 0.34, 1.5, ICE_FACES), (0.44, 0.02, 0.34, 0.98, AMBER_FACES))
    return scene.platter(0.075, False) + "".join(scene.tower(*t) for t in sorted(towers, key=lambda t: t[1]))


def ground(scene):
    return "".join(scene.ring(r, "#24383b", 0.004, opacity=o) for r, o in ((1.5, 0.8), (2.1, 0.6), (2.9, 0.45), (3.9, 0.3)))


def save(name, width, height, body, background=True, sizes=None):
    back = f'<rect width="{width}" height="{height}" fill="{VOID}"/>' if background else ""
    svg = OUT / f"{name}.svg"
    svg.write_text(f'<!-- Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}">{back}{body}</svg>\n')
    for w in sizes or [width]:
        png = OUT / (f"{name}-{w}.png" if sizes else f"{name}.png")
        subprocess.run(["rsvg-convert", "-w", str(w), str(svg), "-o", str(png)], check=True)


def name_lines(x, y, size, leading):
    lines = (("Frame", TEXT), ("Disk", AMBER), ("Haven", TEXT))
    return "".join(text([line], x, y + n * leading, size)[0] for n, line in enumerate(lines))


def main():
    OUT.mkdir(exist_ok=True)
    save("icon", 256, 256, mark(Scene(128, 182, 108)), sizes=[16, 32, 48, 64, 128, 256, 512])
    (ROOT / "godot/icon.svg").write_text((OUT / "icon.svg").read_text())

    word, width = text([("Frame", TEXT), ("Disk", AMBER), ("Haven", TEXT)], 300, 192, 190)
    save("logo", round(300 + width + 12), 260, mark(Scene(132, 186, 116)) + word, background=False)

    big = Scene(330, 706, 318)
    save("library-capsule", 600, 900, ground(big) + small_disk(big, -0.86, -1.55, 0.2, 3) + city(big, peak=0.86) + name_lines(40, 128, 132, 106))

    big = Scene(650, 300, 235)
    save("library-header", 920, 430, ground(big) + small_disk(big, 0.88, -1.2, 0.15, 5) + city(big) + name_lines(40, 158, 122, 100))

    big = Scene(2720, 850, 760)
    save("library-hero", 3840, 1240, ground(big) + small_disk(big, -1.75, -0.75, 0.2, 5) + small_disk(big, 1.2, -0.95, 0.17, 8) + small_disk(big, -1.0, -1.5, 0.12, 4) + city(big))


if __name__ == "__main__":
    main()
