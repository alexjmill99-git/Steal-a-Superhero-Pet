"""Write the shared tileable stud maps for the pet stud MaterialVariant.

uv run --with numpy --with pillow python tools/pet_forge/make_stud_maps.py [out_dir]

One tile holds N x N rounded-square raised studs. The colour map is near-white so each
MeshPart's Color tints it. The variant's StudsPerTile sets the world pitch:
pitch = StudsPerTile / N.
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

out = Path(sys.argv[1] if len(sys.argv) > 1 else "D:/Roblox/SuperheroPets/pet-forge/shared")
out.mkdir(parents=True, exist_ok=True)
SIZE, N = 512, 4
# Matched to PetReference2 0:39 (reference-analysis/evidence/pet-reference2-stud-closeup.jpg):
# rounded-square studs filling most of the cell, low relief, a thin soft groove between them,
# and almost no colour contrast. The read comes from the bevel catching light.
HALF, CORNER, BEVEL = 0.385, 4.0, 0.075    # stud half-width, superellipse power, bevel width (cell units)
STRENGTH = 2.6                             # normal intensity; raise for deeper studs

y, x = np.mgrid[0:SIZE, 0:SIZE] + 0.5
cell = SIZE / N
u, v = (x % cell) / cell - 0.5, (y % cell) / cell - 0.5
r = (np.abs(u) ** CORNER + np.abs(v) ** CORNER) ** (1 / CORNER)   # rounded-square distance
h = np.clip((HALF - r) / BEVEL, 0, 1)
h = h * h * (3 - 2 * h)

dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * STRENGTH * cell / 16
dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * STRENGTH * cell / 16
n = np.dstack([-dx, dy, np.ones_like(h)])            # OpenGL-style, +Y up
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(out / "PetStudNormal.png")

shade = 0.90 + 0.10 * h                              # groove 10% darker than the stud top
Image.fromarray((np.dstack([shade] * 3).clip(0, 1) * 255).round().astype(np.uint8)).save(out / "PetStudColor.png")
rough = 0.70 - 0.08 * h
Image.fromarray((rough.clip(0, 1) * 255).round().astype(np.uint8)).convert("RGB").save(out / "PetStudRoughness.png")
print("wrote", out, "tile", SIZE, "studs per tile edge", N)
