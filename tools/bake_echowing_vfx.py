"""Bake Echowing's original effect textures (white masks, tinted in-engine).

    uv run --with pillow --with numpy python tools/bake_echowing_vfx.py

Writes PNGs to world/art/Echowing/vfx/. Every image is drawn here from formulas; nothing is
sampled from Creator Store packs or the reference footage. Flipbooks are 4x4 grids at 1024 px
with transparent padding inside every cell, as the ParticleEmitter flipbook docs require.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "world" / "art" / "Echowing" / "vfx"


def save(name: str, alpha: np.ndarray, core: np.ndarray | None = None) -> None:
    """Store a white RGBA image. `core` optionally tints the dim areas toward pale aqua-white so
    additive layers keep a hot centre but the falloff is not flat grey."""
    alpha = np.clip(alpha, 0.0, 1.0)
    h, w = alpha.shape
    rgb = np.ones((h, w, 3))
    if core is not None:
        core = np.clip(core, 0.0, 1.0)
        rgb[..., 0] = 0.80 + 0.20 * core
    image = np.dstack([rgb, alpha])
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((image * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / f"{name}.png")
    print(OUT / f"{name}.png")


def grid(size: int):
    y, x = np.mgrid[0:size, 0:size].astype(float)
    c = (size - 1) / 2
    return (x - c) / c, (y - c) / c  # -1..1


def glow(size=256):
    x, y = grid(size)
    r = np.hypot(x, y) / 0.86
    alpha = np.exp(-(r**2) * 4.2) * (r < 1)
    alpha *= np.clip((1 - r) / 0.08, 0, 1)
    save("EchoGlow", alpha, np.exp(-(r**2) * 14))


def kite(size=128):
    # Narrow kite with a soft outer edge and >=12 px transparent padding (effects.md fleck spec).
    x, y = grid(size)
    pad = 12 / (size / 2)
    reach = 1 - pad
    v = y / reach  # -1 tip .. +1 tail
    halfwidth = np.where(v < -0.25, (v + 1) / 0.75 * 0.26, (1 - v) / 1.25 * 0.26) * reach
    halfwidth = np.clip(halfwidth, 1e-4, None)
    edge = np.abs(x) / halfwidth
    alpha = np.clip(1.15 - edge, 0, 1) ** 1.4 * (np.abs(v) <= 1)
    centre = np.clip(1 - np.abs(x) / (halfwidth * 0.32), 0, 1)
    save("EchoKite", np.maximum(alpha * 0.85, centre), centre)


def streak(width=512, height=64):
    # Beam strip: U runs tail (0) to head (1). Thin hot core, soft sheath, a few breakups toward
    # the tail so TextureSpeed scrolling reads as rushing air rather than a static bar.
    u = np.linspace(0, 1, width)[None, :]
    v = np.linspace(-1, 1, height)[:, None]
    along = u**1.6
    sheath = np.exp(-(v**2) * 5.0) * (0.25 + 0.75 * along)
    core = np.exp(-(v**2) * 90.0) * (0.35 + 0.65 * along)
    rng = np.random.default_rng(7)
    breaks = np.ones_like(u)
    for _ in range(9):
        c = rng.uniform(0.05, 0.75)
        breaks *= 1 - 0.55 * np.exp(-(((u - c) / rng.uniform(0.01, 0.03)) ** 2)) * (1 - u)
    alpha = np.clip(np.maximum(sheath * 0.55, core) * breaks, 0, 1)
    edge = np.clip(np.minimum(u, 1 - u) / 0.03, 0, 1)
    save("EchoStreak", alpha * edge, core)


def ring(size=512):
    x, y = grid(size)
    r = np.hypot(x, y)
    radius, thick = 0.86, 0.022
    line = np.exp(-(((r - radius) / thick) ** 2))
    halo = np.exp(-(((r - radius) / (thick * 4.5)) ** 2)) * 0.35
    save("EchoRing", np.maximum(line, halo), line)


def cell_grid(size=1024, cells=4):
    step = size // cells
    y, x = np.mgrid[0:step, 0:step].astype(float)
    c = (step - 1) / 2
    pad = 10
    usable = c - pad
    return (x - c) / usable, (y - c) / usable, step


def flipbook(name, frame_fn, size=1024, cells=4):
    x, y, step = cell_grid(size, cells)
    alpha = np.zeros((size, size))
    core = np.zeros((size, size))
    inside = (np.abs(x) <= 1) & (np.abs(y) <= 1)
    for index in range(cells * cells):
        t = index / (cells * cells - 1)
        a, k = frame_fn(x, y, t)
        row, col = divmod(index, cells)
        alpha[row * step:(row + 1) * step, col * step:(col + 1) * step] = a * inside
        core[row * step:(row + 1) * step, col * step:(col + 1) * step] = k * inside
    save(name, alpha, core)


def slash_frame(x, y, t):
    # A crescent centred in the cell: arc centre below the middle so the leading arc sits inside the
    # padded cell. It sweeps open left to right, holds a solid body with a bright outer lip, then
    # thins and breaks into segments. Every frame keeps >= 10 px of transparent padding.
    cy = 0.38
    r = np.hypot(x, y - cy)
    theta = np.arctan2(x, -(y - cy))  # 0 = up from the arc centre
    half = np.radians(68)
    open_t = min(1.0, t / 0.3)
    front = -half + 2 * half * open_t
    angular = np.clip((front - theta) / 0.18 + 1, 0, 1) * np.clip((theta + half) / 0.22, 0, 1)
    angular *= np.clip((half - theta) / 0.22, 0, 1)
    radius = 0.70 + 0.06 * t
    width = 0.15 * (1 - 0.6 * max(0.0, t - 0.35) / 0.65)
    body = np.clip(1 - ((r - radius) / width) ** 2, 0, 1)
    lip = np.exp(-(((r - (radius + width * 0.7)) / (width * 0.28)) ** 2))
    fade = 1 - max(0.0, (t - 0.45) / 0.55) ** 1.2
    breakup = np.where(t > 0.5, 0.65 + 0.35 * np.sign(np.sin(theta * 9 + t * 6)), 1)
    a = np.clip((body * 0.95 + lip) * angular * fade * breakup, 0, 1)
    return a, np.clip(lip * angular * fade, 0, 1)


def burst_frame(x, y, t):
    # Contact burst: a hot core that pops and shrinks, eight spikes that shoot out and thin, and a
    # thin ring that expands and fades. Readable in silhouette when tinted aqua.
    r = np.hypot(x, y)
    theta = np.arctan2(y, x)
    core = np.exp(-((r / (0.30 * (1 - t) + 0.02)) ** 2)) * (1 - t) ** 0.7
    reach = 0.25 + 0.75 * (1 - (1 - t) ** 2)
    spike_shape = np.abs(np.cos(theta * 4)) ** 28
    spikes = spike_shape * np.clip(1 - r / reach, 0, 1) * (r > 0.12 * reach) * (1 - t) ** 1.2
    ring_r = 0.2 + 0.75 * t
    ring = np.exp(-(((r - ring_r) / (0.035 + 0.02 * t)) ** 2)) * (1 - t) ** 1.5
    a = np.clip(core + spikes * 0.9 + ring * 0.8, 0, 1)
    return a, core


if __name__ == "__main__":
    glow()
    kite()
    streak()
    ring()
    flipbook("EchoSlashSheet", slash_frame)
    flipbook("EchoBurstSheet", burst_frame)
