"""Regional square-stud finish on a Tripo base texture (batch pipeline F3, stage S4).
Generalised from pet-forge/shared/stud-finish-k7/bake.py: the per-species colour rule,
stud region and size now come from the settings file.

uv run --with numpy --with pillow python -I tools/pet_forge/batch/bake_studs.py <settings.json> [out_dir]

settings["studs"]: basecolor, surface (read_surface.py npz), out, fit_axis_blender (0 X, 1 Y,
2 Z), fit_studs, front ("low_y" or "tail_high"), colour (list of [ch, op, value] or
[ch, op, other_ch, factor] tests, all must pass), and either "studded" (boxes that get
studs) or "smooth" (boxes that stay smooth). Box keys: front (0 at the muzzle end),
up (0 floor), absx (distance from the centre line), each a [lo, hi] fraction of the
bounds. Geometry and UVs are never touched; outside the mask the colour is byte-identical.
"""
import sys, json
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

PITCH = 0.183  # game studs per stud repeat, as Prismhorn
S = json.loads(Path(sys.argv[1]).read_text())
C = S["studs"]
name = S["name"]
out = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(C["out"])
out.mkdir(parents=True, exist_ok=True)
CH = {"r": 0, "g": 1, "b": 2}


def colour(r, g, b):
    c = (r, g, b)
    ok = np.ones_like(r, bool)
    for t in C["colour"]:
        a = c[CH[t[0]]]
        v = t[2] if len(t) == 3 else c[CH[t[2]]] * t[3]
        ok &= (a > v) if t[1] == ">" else (a < v)
    return ok


def inbox(box, X, Y, Z, F):
    vals = {"front": F, "up": Z, "absx": np.abs(X - 0.5)}
    ok = np.ones_like(X, bool)
    for k, (lo, hi) in box.items():
        ok &= (vals[k] > lo) & (vals[k] < hi)
    return ok


def region(X, Y, Z, front_is_low_y):
    F = Y if front_is_low_y else 1 - Y
    if "studded" in C:
        sel = np.zeros_like(X, bool)
        for box in C["studded"]: sel |= inbox(box, X, Y, Z, F)
        return sel
    sel = np.ones_like(X, bool)
    for box in C.get("smooth", []): sel &= ~inbox(box, X, Y, Z, F)
    return sel


rgb = np.asarray(Image.open(C["basecolor"]).convert("RGB"))
H, W = rgb.shape[:2]
geo = np.load(C["surface"])
uv = geo["uv"] * np.array([W, -H]) + np.array([0, H])
pos = geo["xyz"]
pts = pos.reshape(-1, 3)
low, high = pts.min(0), pts.max(0)
top = pts[pts[:, 2] > high[2] - 0.08 * (high[2] - low[2])]
front_is_low_y = (top[:, 1].mean() > (low[1] + high[1]) / 2) if C.get("front") == "tail_high" else True
scale = C["fit_studs"] / (high[C["fit_axis_blender"]] - low[C["fit_axis_blender"]]) / PITCH

field = np.zeros((H, W), np.float32)
active = np.zeros((H, W), bool)
for tri, world in zip(uv, pos):
    x0, y0 = np.maximum(np.floor(tri.min(0)).astype(int), 0)
    x1, y1 = np.minimum(np.ceil(tri.max(0)).astype(int), [W - 1, H - 1])
    if x0 > x1 or y0 > y1:
        continue
    e1, e2 = tri[1] - tri[0], tri[2] - tri[0]
    det = e1[0] * e2[1] - e1[1] * e2[0]
    if abs(det) < 1e-8:
        continue
    y, x = np.mgrid[y0:y1 + 1, x0:x1 + 1]
    dx, dy = x + .5 - tri[0, 0], y + .5 - tri[0, 1]
    a = (dx * e2[1] - dy * e2[0]) / det
    b = (dy * e1[0] - dx * e1[1]) / det
    inside = (a >= 0) & (b >= 0) & (a + b <= 1)
    if not inside.any():
        continue
    v = world[0] + a[..., None] * (world[1] - world[0]) + b[..., None] * (world[2] - world[0])
    X, Y, Z = np.moveaxis((v - low) / (high - low), -1, 0)
    sel = inside & region(X, Y, Z, front_is_low_y)
    if not sel.any():
        continue
    n = np.cross(world[1] - world[0], world[2] - world[0])
    n /= max(1e-10, np.linalg.norm(n))
    p = v * scale  # uniform square pitch in 3D, triplanar blend near transitions
    weights = np.abs(n) ** 10
    weights /= weights.sum()
    relief = np.zeros_like(a)
    for weight, (i, j) in zip(weights, [(1, 2), (0, 2), (0, 1)]):
        u, w = (p[..., i] + .5) % 1 - .5, (p[..., j] + .5) % 1 - .5
        r = (u ** 4 + w ** 4) ** .25
        f = np.clip((.385 - r) / .105, 0, 1)
        relief += weight * f * f * (3 - 2 * f)
    area = np.s_[y0:y1 + 1, x0:x1 + 1]
    field[area][sel] = relief[sel]
    active[area][sel] = True

r, g, b = np.moveaxis(rgb.astype("float32"), -1, 0)
# Erode so trim and palette boundaries stay smooth.
mask = Image.fromarray((active & colour(r, g, b)).astype("uint8") * 255)
mask = mask.filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(1.0))
alpha = np.asarray(mask, "float32") / 255
base = np.rint(rgb * (1 - alpha * (1 - field) * .085)[..., None]).astype("uint8")
Image.fromarray(base).save(out / f"{name}-BaseColor.png")
hmap = field * alpha
gy, gx = np.gradient(hmap)
normal = np.stack([-gx * 1.05, gy * 1.05, np.ones_like(gx)], -1)
normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
Image.fromarray(np.rint((normal * .5 + .5) * 255).astype("uint8")).save(out / f"{name}-Normal.png")
rough = np.rint(255 * (.67 + alpha * (.04 - .08 * field))).astype("uint8")
Image.fromarray(rough).convert("RGB").save(out / f"{name}-Roughness.png")
Image.fromarray((alpha * 255).astype("uint8")).save(out / f"{name}-stud-mask.png")
assert np.all(base[alpha == 0] == rgb[alpha == 0])
used = rgb.sum(-1) > 15
print(name, "front_is_low_y", front_is_low_y, "pitch scale", round(scale, 2),
      "stud coverage of painted texels", round(float((alpha > .5).sum() / used.sum()) * 100, 1), "%",
      "unchanged outside mask", True)
