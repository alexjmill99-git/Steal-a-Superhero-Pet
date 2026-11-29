"""Render original feedback cues (FeedbackContract.Cues) into Studio's local content folder.

Run: uv run --with numpy python tools/install_feedback_sounds.py
Use --out DIR to render the WAVs somewhere else for auditioning. Everything is synthesized
from fixed seeds (no samples, no network). SignatureCast (move audio) and ZoneStinger (music)
are skipped. Sound.luau resolves rbxasset://sounds/SuperheroPetFeedback/<Cue>.wav in Studio.
"""

import argparse
import math
from pathlib import Path
import wave

import numpy as np

RATE = 44100
SKIPPED = ("SignatureCast", "ZoneStinger")


# ---------------------------------------------------------------- primitives
def tt(n):
    return np.arange(n) / RATE


def env(n, attack=0.002, decay=12.0, t0=0.0):
    t = tt(n) - t0
    e = np.where(t >= 0, (1 - np.exp(-np.maximum(t, 0) / max(attack, 1e-4) * 3)) * np.exp(-np.maximum(t, 0) * decay), 0.0)
    return e


def put(buf, sig, start):
    i = round(start * RATE)
    if i >= len(buf):
        return
    sig = sig[: len(buf) - i]
    buf[i:i + len(sig)] += sig


def tone(dur, hz, decay=10.0, attack=0.002, harm=((1, 1.0), (2.01, 0.3), (3.98, 0.12)), sweep=0.0):
    n = round(dur * RATE)
    t = tt(n)
    f = hz * (1 + sweep * (1 - np.exp(-t * 20)))
    phase = np.cumsum(f) / RATE * math.tau
    s = sum(g * np.sin(h * phase) for h, g in harm)
    return s * env(n, attack, decay)


def noise(rng, dur, lo=None, hi=None):
    n = round(dur * RATE)
    x = rng.uniform(-1, 1, n)
    if lo is None and hi is None:
        return x
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / RATE)
    mask = np.ones_like(f)
    if lo:
        mask *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        mask *= 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(spec * mask, n)


def swell(n, peak=0.6, power=2.0):
    t = np.linspace(0, 1, n)
    return np.where(t < peak, (t / peak) ** power, ((1 - t) / (1 - peak)) ** 1.5)


def sweep_noise(rng, dur, f0, f1, width=0.5, peak=0.6, power=2.0):
    """Band noise whose centre glides f0->f1 (octave-ish band built by FFT blocks)."""
    n = round(dur * RATE)
    x = rng.uniform(-1, 1, n)
    out = np.zeros(n)
    steps = 24
    seg = n // steps + 1
    for k in range(steps):
        a, b = k * seg, min(n, (k + 1) * seg)
        c = f0 * (f1 / f0) ** (k / max(steps - 1, 1))
        chunk = x[a:b]
        if len(chunk) < 8:
            continue
        spec = np.fft.rfft(chunk)
        f = np.fft.rfftfreq(len(chunk), 1 / RATE)
        m = np.exp(-0.5 * (np.log2(np.maximum(f, 1) / c) / width) ** 2)
        out[a:b] = np.fft.irfft(spec * m, len(chunk))
    out /= max(np.abs(out).max(), 1e-9)
    return out * swell(n, peak, power)


def thump(dur, hz, drop=0.5, decay=18.0):
    n = round(dur * RATE)
    t = tt(n)
    f = hz * (1 - drop * (1 - np.exp(-t * 25)))
    return np.sin(np.cumsum(f) / RATE * math.tau) * env(n, 0.002, decay)


def click(rng, dur=0.012, hi=6000, lo=900):
    n = round(dur * RATE)
    return noise(rng, dur, lo, hi) * np.exp(-tt(n) * (4.0 / dur))


def chime(hz, dur=0.5, decay=7.0):
    return tone(dur, hz, decay, 0.003, ((1, 1.0), (2.76, 0.25), (5.4, 0.1)))


# ---------------------------------------------------------------- cues
def mk(dur):
    return np.zeros(round(dur * RATE))


def c_portal(r):
    b = mk(0.95)
    put(b, 0.7 * sweep_noise(r, 0.34, 250, 2600, 0.7, 0.9, 2.2), 0.0)          # swell in
    put(b, 0.9 * thump(0.38, 70, 0.4, 7), 0.27)                                  # impact on wash
    put(b, 0.5 * sweep_noise(r, 0.35, 2200, 400, 0.8, 0.3, 1.2), 0.27)           # wash
    put(b, 0.55 * sweep_noise(r, 0.3, 500, 1800, 0.6, 0.5, 1.5), 0.62)           # arrival tail
    put(b, 0.35 * chime(880, 0.3, 9), 0.64)
    return b


def c_packrip(r):
    b = mk(0.5)
    n = round(0.26 * RATE)
    t = tt(n)
    teeth = (0.45 + 0.55 * np.sin(math.tau * (30 * t + 70 * t * t)) ** 2) ** 2
    put(b, 0.6 * noise(r, 0.26, 2500, 9000) * teeth * swell(n, 0.8, 1.2), 0.0)    # paper zip
    put(b, 0.95 * thump(0.22, 140, 0.45, 20), 0.25)                               # snap
    put(b, 0.6 * click(r, 0.03, 8000, 1500), 0.25)
    return b


def c_thunk(r):
    b = mk(0.6)
    put(b, 1.0 * thump(0.3, 95, 0.55, 13), 0.0)
    put(b, 0.5 * noise(r, 0.08, 120, 900) * np.exp(-tt(round(0.08 * RATE)) * 40), 0.0)
    put(b, 0.3 * chime(1568, 0.3, 11), 0.25)                                      # sparkle
    put(b, 0.2 * chime(2093, 0.25, 12), 0.285)
    return b


def c_chest_reveal(r):
    b = mk(0.95)
    put(b, 0.95 * thump(0.35, 80, 0.5, 9), 0.0)
    put(b, 0.4 * noise(r, 0.1, 200, 2500) * np.exp(-tt(round(0.1 * RATE)) * 30), 0.0)
    for k, hz in enumerate((1318.5, 1760, 2349, 3136)):
        put(b, 0.28 * chime(hz, 0.5, 6), 0.35 + k * 0.045)                        # shimmer
    put(b, 0.25 * sweep_noise(r, 0.45, 3000, 9000, 0.5, 0.3, 1.3), 0.35)
    return b


def c_legendary(r):
    b = mk(0.9)
    put(b, 0.7 * sweep_noise(r, 0.22, 600, 3500, 0.6, 0.9, 1.8), 0.0)
    put(b, 0.8 * thump(0.25, 110, 0.4, 14), 0.2)
    for k, hz in enumerate((784, 1046.5, 1318.5, 1568, 2093)):
        put(b, 0.4 * chime(hz, 0.55, 5.5), 0.22 + k * 0.05)
    put(b, 0.3 * sweep_noise(r, 0.5, 4000, 10000, 0.5, 0.3, 1.3), 0.25)
    return b


def c_free(r):
    b = mk(0.45)
    put(b, 0.7 * chime(659.25, 0.35, 9), 0.0)
    put(b, 0.6 * chime(987.77, 0.4, 8), 0.07)
    put(b, 0.25 * sweep_noise(r, 0.2, 1500, 5000, 0.6, 0.6), 0.1)
    return b


def c_pack_arrival(r):
    b = mk(0.55)
    put(b, 0.6 * sweep_noise(r, 0.25, 400, 3000, 0.7, 0.85, 2.0), 0.0)
    put(b, 0.7 * thump(0.25, 120, 0.4, 16), 0.22)
    put(b, 0.25 * chime(1174.7, 0.25, 12), 0.24)
    return b


def c_daily(r):
    b = mk(0.7)
    put(b, 0.7 * chime(784, 0.35, 8), 0.0)
    put(b, 0.5 * chime(1175, 0.3, 9), 0.04)
    put(b, 0.6 * sweep_noise(r, 0.3, 700, 4500, 0.6, 0.4, 1.4), 0.25)             # fly sweep
    put(b, 0.3 * chime(1568, 0.25, 11), 0.3)
    return b


def c_first_level(r):
    b = mk(0.8)
    for k, hz in enumerate((523.25, 659.25, 783.99, 1046.5)):
        put(b, 0.5 * chime(hz, 0.5, 6), k * 0.07)
    put(b, 0.3 * chime(2093, 0.4, 7), 0.21)
    return b


def c_level_chime(r):
    b = mk(0.4)
    put(b, 0.5 * chime(880, 0.35, 8), 0.0)
    put(b, 0.3 * chime(1318.5, 0.3, 9), 0.05)
    return b


def c_bank(r):
    b = mk(0.09)
    put(b, 0.8 * tone(0.08, 1320, 40, 0.001, ((1, 1), (2, 0.2))), 0.0)
    put(b, 0.3 * click(r, 0.01, 7000, 1500), 0.0)
    return b


def c_aura(r):
    b = mk(0.9)
    for k, hz in enumerate((1046.5, 1318.5, 1568, 2093, 2637)):
        put(b, 0.35 * chime(hz, 0.6, 5), k * 0.06)
    put(b, 0.4 * sweep_noise(r, 0.6, 3000, 9500, 0.45, 0.35, 1.2), 0.0)
    return b


def c_chest_ignite(r):
    b = mk(0.45)
    n = round(0.12 * RATE)
    put(b, 0.9 * noise(r, 0.12, 1500, 9000) * np.exp(-tt(n) * 30), 0.0)           # beam crack
    put(b, 0.6 * tone(0.35, 440, 8, 0.001, ((1, 1), (1.5, 0.4), (2.5, 0.2)), 1.0), 0.02)
    put(b, 0.4 * thump(0.2, 90, 0.4, 16), 0.0)
    return b


def c_boss(r):
    b = mk(1.0)
    brass = ((1, 1), (2, 0.6), (3, 0.5), (4, 0.3), (5, 0.2))
    put(b, 0.6 * tone(0.7, 98, 3.5, 0.04, brass), 0.0)
    put(b, 0.5 * tone(0.65, 146.8, 3.5, 0.04, brass), 0.0)
    put(b, 0.5 * tone(0.55, 138.6, 4.0, 0.03, brass), 0.28)
    put(b, 0.9 * thump(0.5, 55, 0.3, 6), 0.0)
    put(b, 0.5 * noise(r, 0.2, 100, 800) * np.exp(-tt(round(0.2 * RATE)) * 12), 0.0)
    return b


def c_trail(r):
    b = mk(0.5)
    put(b, 0.8 * sweep_noise(r, 0.4, 500, 5000, 0.7, 0.4, 1.4), 0.0)
    put(b, 0.3 * chime(1318.5, 0.25, 11), 0.18)
    return b


def c_gate(r):
    b = mk(1.0)
    n = round(0.7 * RATE)
    put(b, 0.7 * noise(r, 0.7, 40, 240) * swell(n, 0.35, 1.5), 0.0)               # rumble
    put(b, 0.7 * thump(0.5, 52, 0.2, 5), 0.0)
    put(b, 0.5 * chime(659.25, 0.5, 5), 0.5)
    put(b, 0.4 * chime(987.77, 0.45, 5.5), 0.56)
    return b


def c_fusion(r):
    b = mk(0.5)
    for k, hz in enumerate((659.25, 830.6, 1046.5)):
        put(b, 0.55 * tone(0.28, hz, 12, 0.002), k * 0.07)
    put(b, 0.2 * click(r, 0.01, 7000, 2000), 0.0)
    return b


def c_rebirth(r):
    b = mk(1.5)
    put(b, 0.8 * sweep_noise(r, 0.55, 150, 3500, 0.8, 0.95, 2.5), 0.0)             # compression
    put(b, 0.9 * thump(0.7, 60, 0.4, 5), 0.52)
    for k, hz in enumerate((523.25, 659.25, 783.99, 1046.5, 1318.5)):
        put(b, 0.4 * chime(hz, 0.9, 3.5), 0.55 + k * 0.08)
    put(b, 0.3 * sweep_noise(r, 0.8, 3000, 9000, 0.5, 0.2, 1.1), 0.55)
    return b


def c_card(r):
    b = mk(0.08)
    put(b, 0.7 * click(r, 0.02, 7500, 1800), 0.0)
    put(b, 0.3 * tone(0.05, 290, 50, 0.001, ((1, 1), (2, 0.3))), 0.0)
    return b


def c_pickup(r):
    b = mk(0.1)
    put(b, 0.7 * tone(0.09, 1568, 45, 0.001, ((1, 1), (2, 0.15))), 0.0)
    put(b, 0.2 * click(r, 0.008, 8000, 2500), 0.0)
    return b


def c_rep(r):
    b = mk(0.1)
    put(b, 0.6 * thump(0.09, 150, 0.4, 40), 0.0)
    put(b, 0.4 * tone(0.06, 520, 55, 0.001, ((1, 1), (2, 0.2))), 0.0)
    return b


def c_error(r):
    b = mk(0.3)
    put(b, 0.6 * tone(0.12, 220, 14, 0.003, ((1, 1), (2, 0.5), (3, 0.3))), 0.0)
    put(b, 0.6 * tone(0.14, 164.8, 12, 0.003, ((1, 1), (2, 0.5), (3, 0.3))), 0.1)
    return b


def c_click(r):
    b = mk(0.06)
    put(b, 0.6 * tone(0.05, 900, 70, 0.001, ((1, 1), (2, 0.3))), 0.0)
    put(b, 0.4 * click(r, 0.008, 6000, 1500), 0.0)
    return b


# cue -> (builder, seed, target peak dBFS, character)
CUES = {
    "PortalWhoosh": (c_portal, 11, -1.0, "swell in, low impact on the wash, bright arrival tail (three peaks)"),
    "PackRip": (c_packrip, 12, -1.0, "toothy paper zip ending in a low snap"),
    "PlacementThunk": (c_thunk, 13, -1.0, "weighty landing thump, light sparkle 0.25 s later"),
    "ChestReveal": (c_chest_reveal, 14, -1.0, "low drop then glassy shimmer 0.35 s later"),
    "LegendaryFlip": (c_legendary, 15, -1.0, "rising whoosh, impact, bright ascending chime flare"),
    "FreeClaim": (c_free, 16, -3.0, "two-note bell pair with a light sparkle"),
    "PackArrival": (c_pack_arrival, 17, -2.0, "short whoosh into a soft impact"),
    "DailyClaim": (c_daily, 18, -3.0, "chime, then fly sweep 0.25 s later"),
    "FirstLevelUp": (c_first_level, 19, -3.0, "four-note rising bell arpeggio"),
    "LevelChime": (c_level_chime, 20, -6.0, "soft two-note chime, unobtrusive"),
    "BankArrival": (c_bank, 21, -8.0, "single short high tick (runtime raises pitch)"),
    "AuraUnlock": (c_aura, 22, -3.0, "bright cascading shimmer"),
    "ChestIgnition": (c_chest_ignite, 23, -3.0, "sharp beam crack with rising zap"),
    "BossIntro": (c_boss, 24, -2.0, "low brass-like sting with sub impact"),
    "TrailUnlock": (c_trail, 25, -3.0, "airy whoosh with a small chime"),
    "GateOpen": (c_gate, 26, -3.0, "low rumble, then two-note chime"),
    "FusionConfirm": (c_fusion, 27, -4.0, "triple ascending confirm pings"),
    "Rebirth": (c_rebirth, 28, -2.0, "compressing swell, boom, rising bell wash"),
    "CardDeal": (c_card, 29, -10.0, "light paper card tick"),
    "Pickup": (c_pickup, 30, -10.0, "tiny bright blip"),
    "TrainingRep": (c_rep, 31, -12.0, "quiet mallet-like charge tick"),
    "ErrorBlip": (c_error, 32, -5.0, "soft descending two-note refusal"),
    "UIClick": (c_click, 33, -9.0, "short dry click"),
}


def finish(sig, target_db):
    peak = np.abs(sig).max()
    sig = sig / max(peak, 1e-9) * 10 ** (min(target_db, -1.0) / 20)
    n = len(sig)
    fi, fo = min(n, round(0.002 * RATE)), min(n, round(0.012 * RATE))
    sig[:fi] *= np.linspace(0, 1, fi)
    sig[n - fo:] *= np.linspace(1, 0, fo)
    return sig


def write_wav(path, sig):
    pcm = np.clip(np.round(sig * 32767), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        w.writeframes(pcm.tobytes())
    return pcm


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path)
    folder = parser.parse_args().out
    if folder is None:
        root = Path.home() / "AppData/Local/Roblox/Versions"
        studios = list(root.glob("version-*/RobloxStudioBeta.exe"))
        if not studios:
            parser.error("Studio installation not found. Use --out DIR to render the WAV files.")
        studio = max(studios, key=lambda p: p.stat().st_mtime)
        folder = studio.parent / "content/sounds/SuperheroPetFeedback"
    folder.mkdir(parents=True, exist_ok=True)
    print(f"{'cue':<16}{'ms':>6}{'peak dBFS':>11}  path")
    for name, (fn, seed, db, _) in CUES.items():
        sig = finish(fn(np.random.default_rng(seed)), db)
        path = folder / f"{name}.wav"
        pcm = write_wav(path, sig)
        peak = 20 * math.log10(max(np.abs(pcm).max(), 1) / 32768)
        print(f"{name:<16}{len(pcm) / RATE * 1000:>6.0f}{peak:>11.1f}  {path}")
    print("skipped: " + ", ".join(SKIPPED))
    print(folder)


if __name__ == "__main__":
    main()
