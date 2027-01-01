#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Makes godot/sounds/rain.wav: rain on water with some wind, that goes round without a seam. Needs numpy."""
import wave
from pathlib import Path

import numpy as np

RATE = 22050
SECONDS = 9
OUT = Path(__file__).resolve().parent.parent / "godot" / "sounds" / "rain.wav"


def band(noise: np.ndarray, low: float, high: float) -> np.ndarray:
    """Keeps only the tones between low and high. By FFT, so the end fits on the begin by itself."""
    tones = np.fft.rfftfreq(len(noise), 1.0 / RATE)
    keep = 1.0 / (1.0 + (tones / high) ** 4) * (1.0 - 1.0 / (1.0 + (tones / low) ** 4))
    out = np.fft.irfft(np.fft.rfft(noise) * keep, len(noise))
    return out / np.abs(out).std()


def main() -> None:
    dice = np.random.default_rng(23)
    count = RATE * SECONDS
    turn = 2.0 * np.pi * np.arange(count) / count

    hiss = band(dice.standard_normal(count), 900.0, 6000.0)
    # single drops close by
    drops = np.zeros(count)
    drops[dice.integers(0, count, 2600)] = dice.exponential(1.0, 2600)
    drops = band(drops, 1400.0, 5000.0)
    # the gusts go a whole number of times in the loop
    gust = 0.62 + 0.24 * np.sin(2.0 * turn + 0.4) + 0.14 * np.sin(5.0 * turn + 2.1)
    wind = band(dice.standard_normal(count), 70.0, 330.0) * gust

    sound = hiss * 0.30 + drops * 0.16 + wind * 0.55
    sound = sound / np.abs(sound).max() * 0.85

    OUT.parent.mkdir(exist_ok=True)
    with wave.open(str(OUT), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
