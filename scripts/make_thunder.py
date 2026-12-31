#!/usr/bin/env python3
# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
"""Makes godot/sounds/thunder.wav: a sharp crack close by, then a long rumble. Needs numpy."""
import wave
from pathlib import Path

import numpy as np

RATE = 22050
SECONDS = 7.0
OUT = Path(__file__).resolve().parent.parent / "godot" / "sounds" / "thunder.wav"


def band(noise: np.ndarray, low: float, high: float) -> np.ndarray:
    """Keeps only the tones between low and high, with soft edges."""
    tones = np.fft.rfftfreq(len(noise), 1.0 / RATE)
    keep = 1.0 / (1.0 + (tones / high) ** 4) * (1.0 - 1.0 / (1.0 + (tones / low) ** 4))
    out = np.fft.irfft(np.fft.rfft(noise) * keep, len(noise))
    return out / np.abs(out).max()


def main() -> None:
    dice = np.random.default_rng(11)
    count = int(RATE * SECONDS)
    t = np.arange(count) / RATE

    # the crack is a lot of small bangs, from all the corners in the bolt
    tear = np.zeros(count)
    for start in np.sort(dice.exponential(0.09, 60)):
        tear += np.where(t >= start, np.exp(-(t - start).clip(0) / 0.012), 0.0) * dice.uniform(0.2, 1.0) * np.exp(-start * 4.0)
    crack = band(dice.standard_normal(count), 300.0, 5200.0) * tear / tear.max()

    # the rumble rolls: every echo comes back a bit later and lower
    roll = np.zeros(count)
    for start in [0.05, 0.4, 0.85, 1.3, 1.9, 2.6, 3.4]:
        late = (t - start).clip(0)
        roll += (late / 0.10).clip(0, 1) * np.exp(-late / 0.75) * dice.uniform(0.5, 1.0) * np.exp(-start * 0.35)
    deep = band(dice.standard_normal(count), 32.0, 130.0) * roll / roll.max()
    middle = band(dice.standard_normal(count), 110.0, 520.0) * roll / roll.max() * np.exp(-t / 1.6)

    sound = np.tanh(1.5 * (crack * 0.8 + deep * 1.0 + middle * 0.55))
    sound *= ((SECONDS - t) / 1.5).clip(0, 1) * (t / 0.002).clip(0, 1)
    sound = sound / np.abs(sound).max() * 0.9

    OUT.parent.mkdir(exist_ok=True)
    with wave.open(str(OUT), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((sound * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
