#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Draws godot/textures/sea.png: small waves of a real wind sea that fit on all sides.

Red and green are the slope, blue is the height, alpha says where a top breaks into foam.
The recipe is the spectrum of Phillips, from Tessendorf's "Simulating Ocean Water".
"""
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024
METRES = 32.0
WIND = 5.5
WIND_WAY = np.array([0.34, 0.94])
SLOPE_RANGE = 1.0


def main() -> None:
    dice = np.random.default_rng(12)
    steps = 2 * np.pi * np.fft.fftfreq(SIZE, METRES / SIZE)
    kx, kz = np.meshgrid(steps, steps)
    k = np.hypot(kx, kz)
    k[0, 0] = 1.0
    longest = WIND**2 / 9.81
    along = (kx * WIND_WAY[0] + kz * WIND_WAY[1]) / k
    power = np.exp(-1.0 / (k * longest) ** 2) / k**4 * (0.12 + 0.88 * along**2)
    # the big waves are in the mesh already, and smaller than a few pixels is only noise
    power *= 1.0 - np.exp(-((k / (2 * np.pi / 7.0)) ** 4))
    power *= np.exp(-((k * METRES / SIZE * 0.9) ** 2))
    power[0, 0] = 0.0
    waves = np.sqrt(power) * (dice.normal(size=k.shape) + 1j * dice.normal(size=k.shape))

    def picture(part: np.ndarray) -> np.ndarray:
        return np.fft.ifft2(part).real

    height = picture(waves)
    slope_x, slope_z = picture(1j * kx * waves), picture(1j * kz * waves)
    scale = 0.20 / np.sqrt((slope_x**2 + slope_z**2).mean())
    # where the water gets pushed together the most, there it breaks
    push = 1.6 * scale
    xx = 1 + push * picture(-kx * kx / k * waves * -1)
    zz = 1 + push * picture(-kz * kz / k * waves * -1)
    xz = push * picture(kx * kz / k * waves)
    fold = xx * zz - xz**2
    low, high = np.percentile(fold, [0.5, 14.0])
    foam = np.clip((high - fold) / (high - low), 0.0, 1.0)

    def pack(values: np.ndarray, reach: float) -> np.ndarray:
        return np.clip(values / reach * 0.5 + 0.5, 0.0, 1.0)

    layers = [pack(slope_x * scale, SLOPE_RANGE), pack(slope_z * scale, SLOPE_RANGE), pack(height, 3.2 * height.std()), foam]
    out = Path(__file__).resolve().parent.parent / "godot/textures/sea.png"
    Image.fromarray((np.stack(layers, -1) * 255 + 0.5).astype(np.uint8), "RGBA").save(out, optimize=True)
    print(out, out.stat().st_size // 1024, "KiB")


if __name__ == "__main__":
    main()
