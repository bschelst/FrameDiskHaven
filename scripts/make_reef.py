#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Draws the pictures for the bottom of the sea, in godot/reef.

caustics.png      light that comes through waves, traced ray by ray, fits on all sides
leaves.png        four kinds of leaf next to each other: giant kelp, sugar kelp, sea grass, and a plain one
leaves_bumps.png  the relief of those leaves
coins.png         a pile of coins, fits on all sides. Red and green: slope, blue: how much light gets there
coin.png          one coin from above, same channels
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "godot" / "reef"
DICE = np.random.default_rng(7)


def noise(high: int, wide: int, down: float, across: float) -> np.ndarray:
    """Soft noise around 0 that fits on all sides. down and across: about how many waves in the picture."""
    fy, fx = np.fft.fftfreq(high) * high, np.fft.fftfreq(wide) * wide
    far = np.hypot(fy[:, None] / down, fx[None, :] / across)
    power = np.exp(-far**2) * (far > 0)
    made = np.fft.ifft2(power * np.fft.fft2(DICE.normal(size=(high, wide)))).real
    return made / made.std()


def step(low: float, top: float, value: np.ndarray) -> np.ndarray:
    part = np.clip((value - low) / (top - low), 0.0, 1.0)
    return part * part * (3.0 - 2.0 * part)


def mix(a, b, part: np.ndarray) -> np.ndarray:
    return np.asarray(a) * (1.0 - part[..., None]) + np.asarray(b) * part[..., None]


def save(name: str, picture: np.ndarray) -> None:
    Image.fromarray((np.clip(picture, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(OUT / name, optimize=True)


def caustics(size: int = 512, rays: int = 3072) -> None:
    fy = np.fft.fftfreq(size) * size
    ky, kx = np.meshgrid(fy, fy, indexing="ij")
    k = np.hypot(kx, ky)
    power = np.exp(-(((k - 7.0) / 4.5) ** 2)) * (k > 0) / np.maximum(k, 1.0) ** 0.8
    wave = np.fft.fft2(DICE.normal(size=(size, size))) * power
    push = [np.fft.ifft2(2j * np.pi * way * wave).real for way in (kx, ky)]
    scale = 0.021 / np.sqrt(push[0].std() * push[1].std())
    at = (np.arange(rays) + 0.5) / rays
    light = np.zeros((size, size))
    # bend every ray a bit, and count where it lands
    bent = [np.asarray(Image.fromarray((p * scale).astype(np.float32)).resize((rays, rays), Image.BICUBIC)) for p in push]
    x = ((at[None, :] + bent[0]) % 1.0 * size).astype(int) % size
    y = ((at[:, None] + bent[1]) % 1.0 * size).astype(int) % size
    np.add.at(light, (y.ravel(), x.ravel()), 1.0)
    light *= size * size / rays**2
    soft = np.fft.fft2(light) * np.exp(-((k / (size * 0.13)) ** 2))
    save("caustics.png", np.sqrt(np.clip(np.fft.ifft2(soft).real, 0.0, 6.0) / 6.0))


def slope(high: np.ndarray, strong: float) -> tuple[np.ndarray, np.ndarray]:
    return -np.gradient(high, axis=1) * strong, np.gradient(high, axis=0) * strong


def leaves(size: int = 1024) -> None:
    wide = size // 4
    u, v = np.meshgrid((np.arange(wide) + 0.5) / wide * 2.0 - 1.0, 1.0 - (np.arange(size) + 0.5) / size)
    paints, highs = [], []

    # giant kelp: long crooked folds over the whole blade
    bend = noise(size, wide, 5, 1.5) * 0.10
    folds = np.zeros_like(u)
    for waves, loud in ((9.0, 1.0), (17.0, 0.5)):
        folds += loud * np.sin((u + bend) * waves + noise(size, wide, 9, 3) * 1.5)
    folds += 0.35 * noise(size, wide, 26, 16)
    spots = step(1.5, 2.3, noise(size, wide, 60, 15))
    paint = mix((0.39, 0.32, 0.09), (0.55, 0.46, 0.15), step(-2.2, 2.2, folds))
    paint = mix(paint, (0.64, 0.58, 0.22), 0.55 * step(0.72, 1.0, np.abs(u)))
    paint = mix(paint, (0.30, 0.17, 0.05), 0.7 * step(0.6, 1.9, noise(size, wide, 7, 3) + v * 0.5))
    paints.append(mix(paint, (0.72, 0.70, 0.58), 0.55 * spots))
    highs.append(folds * 1.6)

    # sugar kelp: two rows of dents next to a flat middle, and thin edges
    along = v * 46.0 + noise(size, wide, 6, 1.5) * 0.9
    dents = np.sin(along + np.sign(u) * 0.9) * np.exp(-(((np.abs(u) - 0.30) / 0.17) ** 2))
    waves = np.sin(v * 80.0 + noise(size, wide, 9, 2)) * step(0.55, 1.0, np.abs(u))
    relief = dents * 2.2 + waves * 1.1 + 0.25 * noise(size, wide, 40, 12)
    paint = mix((0.42, 0.28, 0.07), (0.55, 0.39, 0.11), step(-2.4, 2.4, relief))
    paint = mix(paint, (0.66, 0.52, 0.20), 0.6 * step(0.50, 0.95, np.abs(u)))
    paint = mix(paint, (0.30, 0.19, 0.06), 0.4 * step(0.4, 2.2, noise(size, wide, 5, 2)))
    paints.append(mix(paint, (0.74, 0.70, 0.55), 0.5 * step(1.9, 2.6, noise(size, wide, 70, 18))))
    highs.append(relief * 1.5)

    # sea grass: straight veins, old brown tips, and small white things that grow on it
    veins = np.sin(u * 26.0) + 0.3 * noise(size, wide, 4, 30)
    paint = mix((0.13, 0.25, 0.05), (0.31, 0.45, 0.12), step(-1.2, 1.4, veins + noise(size, wide, 5, 2) * 0.6))
    paint = mix(paint, (0.40, 0.29, 0.13), 0.85 * step(0.62, 1.05, v + noise(size, wide, 9, 3) * 0.07))
    paints.append(mix(paint, (0.68, 0.69, 0.58), 0.7 * step(1.1, 2.1, noise(size, wide, 55, 9) + v * 0.8)))
    highs.append(veins * 0.9)

    # the plain one gets its colour from the plant
    skin = noise(size, wide, 18, 6) * 0.6 + noise(size, wide, 60, 20) * 0.4
    paints.append(mix((0.72, 0.72, 0.72), (0.95, 0.95, 0.95), step(-2.0, 2.0, skin)))
    highs.append(skin * 1.1)

    save("leaves.png", np.concatenate(paints, axis=1))
    relief = []
    for high in highs:
        x, y = slope(high, 0.9)
        relief.append(np.stack([x * 0.5 + 0.5, y * 0.5 + 0.5, step(-2.5, 2.0, high)], axis=-1))
    save("leaves_bumps.png", np.concatenate(relief, axis=1))


def coin_relief(size: int) -> np.ndarray:
    """The height of a coin that somebody hit with a hammer long ago: beads on the edge, a cross, two lions or so."""
    big = size * 4
    sheet = Image.new("L", (big, big), 90)
    pen = ImageDraw.Draw(sheet)
    half = big / 2

    def ring(out: float, thick: float, shade: int) -> None:
        pen.ellipse([half - out * half, half - out * half, half + out * half, half + out * half], outline=shade, width=int(thick * half))

    ring(0.99, 0.07, 190)
    for n in range(44):
        x, y = half + np.cos(n * 2 * np.pi / 44) * half * 0.84, half + np.sin(n * 2 * np.pi / 44) * half * 0.84
        pen.ellipse([x - half * 0.035, y - half * 0.035, x + half * 0.035, y + half * 0.035], fill=180)
    ring(0.76, 0.03, 165)
    for turn in range(4):
        way, side = np.array([np.cos(turn * np.pi / 2), np.sin(turn * np.pi / 2)]), np.array([-np.sin(turn * np.pi / 2), np.cos(turn * np.pi / 2)])
        shape = [way * 0.06 + side * 0.05, way * 0.56 + side * 0.13, way * 0.62, way * 0.56 - side * 0.13, way * 0.06 - side * 0.05]
        pen.polygon([tuple(half + p * half) for p in shape], fill=200)
        spot = half + (way + side) * half * 0.27
        pen.ellipse([*(spot - half * 0.11), *(spot + half * 0.11)], fill=185)
        pen.ellipse([*(spot - half * 0.05), *(spot + half * 0.05)], fill=110)
    sheet = sheet.filter(ImageFilter.GaussianBlur(big * 0.006)).resize((size, size), Image.LANCZOS)
    return np.asarray(sheet, dtype=float) / 255.0


def coin(size: int = 256) -> None:
    high = coin_relief(size) + noise(size, size, 8, 8) * 0.018
    x, y = slope(high, 9.0)
    save("coin.png", np.stack([x * 0.5 + 0.5, y * 0.5 + 0.5, 0.45 + 0.75 * high], axis=-1))


def coins(size: int = 1024, count: int = 2600) -> None:
    level, slopes, light = np.zeros((size, size)), np.zeros((size, size, 2)), np.zeros((size, size))
    for n in range(count):
        wide = int(DICE.uniform(52, 64))
        face = np.rot90(coin_relief(wide), DICE.integers(4))
        lean = DICE.normal(size=2) * 0.30
        y, x = np.meshgrid(*[(np.arange(wide) + 0.5) / wide * 2.0 - 1.0] * 2, indexing="ij")
        gx, gy = slope(face, 2.6)
        rows, columns = (np.arange(wide) + DICE.integers(size)) % size, (np.arange(wide) + DICE.integers(size)) % size
        place = np.ix_(rows, columns)
        inside = x * x + y * y < 0.97
        level[place] = np.where(inside, n, level[place])
        slopes[place] = np.where(inside[..., None], np.stack([gx + lean[0], gy + lean[1]], axis=-1), slopes[place])
        light[place] = np.where(inside, 0.50 + 0.6 * face + 0.16 * (x * lean[0] + y * lean[1]), light[place])
    # a coin that lies lower than the ones around it gets less light
    around = np.zeros_like(level)
    for shift in range(3, 15, 3):
        for way in ((shift, 0), (-shift, 0), (0, shift), (0, -shift)):
            around += np.roll(level, way, (0, 1)) > level + 30
    light *= 1.0 - 0.045 * around
    made = np.concatenate([slopes * 0.5 + 0.5, light[..., None]], axis=-1)
    save("coins.png", made.reshape(size // 2, 2, size // 2, 2, 3).mean(axis=(1, 3)))


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    caustics()
    leaves()
    coin()
    coins()
