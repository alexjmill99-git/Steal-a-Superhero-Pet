"""Render original Echowing cues to Studio content, or use --out for upload-ready WAVs."""

import argparse
from array import array
import math
from pathlib import Path
import random
import sys
import wave


RATE = 44100
TAU = math.tau
CUES = {
    "Sweep": 0.12,
    "Charge": 0.54,
    "BurstLaunch": 0.15,
    "BurstContact": 0.22,
    "Needle": 0.08,
    "NeedleContact": 0.08,
    "Fan": 0.27,
    "FanEcho": 0.22,
    "ChorusCharge": 0.48,
    "ChorusLaunch": 0.18,
    "ChorusContact": 0.36,
}


def chirp(t, start, end, span):
    if t < 0:
        return 0.0
    sweep = min(t, span)
    cycles = start * sweep + (end - start) * sweep**2 / (2 * span)
    return math.sin(TAU * (cycles + (t - sweep) * end))


def pulse(t, frequency, decay):
    if t < 0:
        return 0.0
    return math.sin(TAU * frequency * t) * math.exp(-decay * t) * min(1, t * 340)


def score(name, t, duration, air, chest):
    if name == "Sweep":
        return 0.62 * chirp(t, 640, 310, 0.10) * math.exp(-21 * t) + 0.54 * air * math.exp(-28 * t)
    if name in ("Charge", "ChorusCharge"):
        swell = min(1, (t / 0.18) ** 1.4)
        pairs = chirp(t, 300, 520, duration) * 0.37 + chirp(t, 450, 780, duration) * 0.21
        under = 0.25 * chirp(t, 150, 260, duration) if name == "ChorusCharge" else 0
        return (pairs + under + air * 0.21) * swell * (0.78 + 0.22 * math.sin(TAU * 10 * t))
    if name in ("BurstLaunch", "ChorusLaunch"):
        top = chirp(t, 930, 370, 0.083) * math.exp(-31 * t)
        low = chirp(t, 280, 124, 0.12) * math.exp(-24 * t)
        offset = 0.23 * pulse(t - 0.023, 106, 17) if name == "ChorusLaunch" else 0.0
        return 0.39 * top + 0.47 * low + 0.32 * air * math.exp(-33 * t) + offset
    if name in ("BurstContact", "ChorusContact"):
        pop = chirp(t, 120, 64, 0.14) * math.exp(-14 * t)
        tick = (air * 0.6 + chirp(t, 3900, 2080, 0.036) * 0.4) * math.exp(-95 * t)
        tail = chest * math.exp(-10 * t) * 0.44
        lower = chirp(t, 60, 32, 0.23) * math.exp(-9.5 * t) if name == "ChorusContact" else 0.0
        return 0.82 * pop + 0.34 * tick + tail + 0.38 * lower
    if name == "Needle":
        return 0.67 * chirp(t, 1270, 760, 0.075) * math.exp(-36 * t) + 0.17 * air * math.exp(-85 * t)
    if name == "NeedleContact":
        return pulse(t, 2641, 74) * 0.42 + pulse(t - 0.012, 1710, 72) * 0.34 + air * math.exp(-61 * t) * 0.20
    if name == "Fan":
        pair = chirp(t, 218, 138, 0.16) * math.exp(-16 * t) - pulse(t - 0.014, 275, 16) * 0.60
        return 0.66 * pair + 0.19 * chest * math.exp(-11 * t) + 0.24 * air * math.exp(-24 * t)
    return 0.54 * chirp(t, 345, 218, 0.16) * math.exp(-18 * t) + 0.31 * pulse(t - 0.022, 480, 18)


def render(name, duration, folder):
    samples = array("h")
    rng = random.Random(419 + sum(map(ord, name)))
    last = 0
    chest = 0
    for index in range(round(RATE * duration)):
        t = index / RATE
        noise = rng.uniform(-1, 1)
        air = (noise - last) * 0.50
        last = noise
        chest += (noise - chest) * 0.026
        envelope = min(1, t * 330, (duration - t) * 56)
        signal = score(name, t, duration, air, chest)
        samples.append(round(28000 * math.tanh(signal) * envelope))
    if sys.byteorder != "little":
        samples.byteswap()
    with wave.open(str(folder / f"{name}.wav"), "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(samples.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path)
    output = parser.parse_args().out
    if output is None:
        root = Path.home() / "AppData/Local/Roblox/Versions"
        studios = list(root.glob("version-*/RobloxStudioBeta.exe"))
        if not studios:
            parser.error("Studio installation not found. Use --out to supply the output directory.")
        studio = max(studios, key=lambda path: path.stat().st_mtime)
        output = studio.parent / "content/sounds/SuperheroPetEchowing"
    output.mkdir(parents=True, exist_ok=True)
    for name, duration in CUES.items():
        render(name, duration, output)
    print(output)
    print('Set the Studio workspace attribute EchowingLocalCues = true to audition the original cues.')


if __name__ == "__main__":
    main()
