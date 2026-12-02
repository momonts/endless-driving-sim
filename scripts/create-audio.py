#!/usr/bin/env python3
"""Generate the simulator's original mono loop assets."""
from math import pi, sin
from pathlib import Path
from random import Random
from struct import pack
from wave import open as wave_open

RATE = 22_050
ROOT = Path(__file__).resolve().parents[1] / "game/assets/audio"


def write(name, samples):
    with wave_open(str(ROOT / (name + ".wav")), "wb") as stream:
        stream.setnchannels(1)
        stream.setsampwidth(2)
        stream.setframerate(RATE)
        stream.writeframes(b"".join(pack("<h", round(max(-1, min(1, s)) * 32760)) for s in samples))


def motor():
    for index in range(RATE):
        t = index / RATE
        pulse = 2 * pi * 72 * t
        churn = 0.45 * sin(pulse) + 0.22 * sin(pulse * 2 + 0.8) + 0.10 * sin(pulse * 3 + 0.3)
        bearings = 0.055 * sin(2 * pi * 223 * t) + 0.12 * sin(2 * pi * 36 * t)
        yield churn * (0.8 + 0.2 * sin(2 * pi * 9 * t)) + bearings


def textured_noise(seed, smoothing, sparkle):
    generator = Random(seed)
    smooth = 0.0
    samples = []
    length = RATE * 2
    for _index in range(length + 1200):
        impulse = generator.uniform(-1.0, 1.0)
        smooth += (impulse - smooth) * smoothing
        samples.append(smooth * 0.71 + sparkle * impulse)
    for index in range(length):
        sample = samples[index]
        if index < 1200:
            mix = index / 1200
            sample = sample * mix + samples[index + length] * (1 - mix)
        yield sample


def horn():
    for index in range(RATE):
        t = index / RATE
        tone = 0.34 * sin(2 * pi * 392 * t) + 0.26 * sin(2 * pi * 466 * t)
        yield tone + 0.13 * sin(2 * pi * 784 * t)


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    write("engine", motor())
    write("tires", textured_noise(77, 0.21, 0.12))
    write("rain", textured_noise(21, 0.42, 0.28))
    write("wind", textured_noise(917, 0.035, 0.015))
    write("horn", horn())
