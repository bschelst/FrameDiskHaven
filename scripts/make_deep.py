#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Makes godot/sounds/deep.wav: how it sounds under the sea, with some bubbles. Goes round without a seam. Needs numpy."""
import wave
from pathlib import Path

import numpy as np

RATE = 11025
SECONDS = 14
OUT = Path(__file__).resolve().parent.parent / "godot" / "sounds" / "deep.wav"


def band(noise: np.ndarray, low: float, high: float) -> np.ndarray:
    """Keeps only the tones between low and high. By FFT, so the end fits on the begin by itself."""
    tones = np.fft.rfftfreq(len(noise), 1.0 / RATE)
    keep = 1.0 / (1.0 + (tones / high) ** 4) * (1.0 - 1.0 / (1.0 + (tones / low) ** 4))
    out = np.fft.irfft(np.fft.rfft(noise) * keep, len(noise))
    return out / np.abs(out).std()


def main() -> None:
    dice = np.random.default_rng(5)
    count = RATE * SECONDS
    turn = 2.0 * np.pi * np.arange(count) / count

    deep = band(dice.standard_normal(count), 35.0, 150.0) * (0.75 + 0.25 * np.sin(3.0 * turn))
    far = band(dice.standard_normal(count), 150.0, 420.0) * (0.55 + 0.45 * np.sin(2.0 * turn + 1.0))

    # a bubble is a short tone that goes up. They come in small groups
    bubbles = np.zeros(count)
    for group in dice.uniform(0.5, SECONDS - 1.5, 6):
        for late in np.sort(dice.exponential(0.16, int(dice.integers(4, 11)))):
            start = int((group + late) * RATE)
            long = int(dice.uniform(0.03, 0.09) * RATE)
            t = np.arange(long) / RATE
            low = dice.uniform(260.0, 760.0)
            tone = np.sin(2.0 * np.pi * (low * t + low * 4.5 * t * t)) * np.exp(-t * 45.0) * np.minimum(t * 900.0, 1.0)
            bubbles[start : start + long] += (tone * dice.uniform(0.3, 1.0))[: max(0, count - start)]

    sound = deep * 0.16 + far * 0.05 + bubbles * 0.42
    sound = sound / np.abs(sound).max() * 0.85

    OUT.parent.mkdir(exist_ok=True)
    with wave.open(str(OUT), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
