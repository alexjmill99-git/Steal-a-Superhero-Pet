"""Render original pack cues into this machine's Roblox Studio content directory.

Run python tools/install_pack_sounds.py again after Studio updates. Use --out DIR
to audition the WAVs in a separate folder. No network or uploads are involved.
"""

import argparse
from array import array
import math
from pathlib import Path
import random
import sys
import wave


RATE = 44100
TAU = math.tau


def pluck(t, hz, decay):
    if t < 0:
        return 0
    phase = TAU * hz * t
    return (1 - math.exp(-t * 360)) * math.exp(-t * decay) * (
        math.sin(phase) + 0.28 * math.sin(2.01 * phase) + 0.16 * math.sin(3.98 * phase)
    )


def render(name, duration, folder):
    samples = array("h")
    noise = random.Random(593)
    previous = 0
    for i in range(round(duration * RATE)):
        t = i / RATE
        raw = noise.uniform(-1, 1)
        hiss = (raw - previous) * 0.5
        previous = raw
        if name == "Foil":
            # Uneven little teeth catch along the seam, followed by its low snap.
            teeth = (0.5 + 0.5 * math.sin(TAU * (32*t + 72*t*t))) ** 3
            signal = hiss * (0.2 + teeth) * math.sin(math.pi * t/duration) ** 1.6
            signal += 0.47 * pluck(t - 0.18, 142, 39)
        elif name == "Deal":
            signal = 0.48 * hiss * math.sin(math.pi*t/duration) ** 3
            signal += 0.30 * pluck(t - 0.043, 290, 34)
        elif name == "Turn":
            signal = 0.52 * math.sin(TAU*(76*t + 2.1*(1-math.exp(-40*t)))) * math.exp(-18*t)
            signal += 0.38 * pluck(t, 659.25, 10) + 0.25 * pluck(t - 0.038, 987.77, 12)
            signal += 0.26 * hiss * math.exp(-70*t)
        else:
            signal = sum(gain * pluck(t - start, hz, 8) for start, hz, gain in (
                (0, 523.25, 0.42), (0.055, 659.25, 0.37), (0.11, 783.99, 0.30), (0.16, 1046.5, 0.31)
            ))
        envelope = min(1, t * 520, (duration - t) * 65)
        samples.append(round(27000 * math.tanh(signal) * envelope))
    if sys.byteorder != "little":
        samples.byteswap()
    with wave.open(str(folder / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(samples.tobytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path)
    folder = parser.parse_args().out
    if folder is None:
        root = Path.home() / "AppData/Local/Roblox/Versions"
        studios = list(root.glob("version-*/RobloxStudioBeta.exe"))
        if not studios:
            parser.error("Studio installation not found. Use --out to render the WAV files.")
        folder = max(studios, key=lambda path: path.stat().st_mtime).parent / "content/sounds/SuperheroPetPacks"
    folder.mkdir(parents=True, exist_ok=True)
    for cue, length in (("Foil", 0.27), ("Deal", 0.14), ("Turn", 0.46), ("Collect", 0.75)):
        render(cue, length, folder)
    print(folder)
