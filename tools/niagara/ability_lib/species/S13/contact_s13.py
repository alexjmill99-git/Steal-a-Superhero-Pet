"""Contact sheet of every 4th beauty frame (raw supersampled capture) over the dark floor, plus the union bounding
box of visible pixels per pass. Review aid for the S13 bake (not part of package 4's pipeline).

    uv run --with numpy --with pillow python -B contact_s13.py <take dir> <out dir>
"""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

take, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
results = json.loads((take / "results.json").read_text(encoding="utf-8"))
BG = np.array([0.165, 0.176, 0.2])
TINT = {"emissive": np.array([1.0, 0.62, 0.5]), "dark": np.array([0.42, 0.4, 0.38])}
for key, row in results["systems"].items():
    lib, effect = key.split("/")
    src = take / lib / effect
    files = {p: sorted((src / p).glob("frame_*.png")) for p in row["passes"]}
    n = len(files["dark"])
    bbox = {}
    for p in row["passes"]:
        acc = None
        for f in files[p]:
            a = np.asarray(Image.open(f))[..., 3] > 25
            acc = a if acc is None else (acc | a)
        ys, xs = np.nonzero(acc)
        size = acc.shape[0]
        bbox[p] = [round(xs.min() / size, 3), round(ys.min() / size, 3), round((xs.max() + 1) / size, 3), round((ys.max() + 1) / size, 3)] if len(xs) else None
    print(key, "union bbox (u0, v0, u1, v1):", bbox)
    picks = list(range(0, n, 4))
    tile = 256
    sheet = Image.new("RGB", (tile * 8, tile * ((len(picks) + 7) // 8) + 20), (20, 20, 24))
    draw = ImageDraw.Draw(sheet)
    for j, i in enumerate(picks):
        img = np.ones((tile, tile, 3)) * BG
        for p in ("dark", "emissive"):
            if p not in files:
                continue
            rgba = np.asarray(Image.open(files[p][i]).convert("RGBA").resize((tile, tile)), dtype=np.float64) / 255
            rgb, a = rgba[..., :3] * TINT[p], rgba[..., 3:4]
            img = img * (1 - a) + rgb * a if p == "dark" else np.clip(img + rgb * a, 0, 1)
        im = Image.fromarray((img * 255).astype(np.uint8))
        x, y = (j % 8) * tile, (j // 8) * tile + 20
        sheet.paste(im, (x, y))
        draw.rectangle([x, y, x + tile - 1, y + tile - 1], outline=(70, 70, 80))
        pv = row.get("pivot") or [0.5, 0.5]
        draw.line([x, y + int(pv[1] * tile), x + tile, y + int(pv[1] * tile)], fill=(60, 90, 60))
        draw.text((x + 4, y + 4), f"#{i}", fill=(255, 255, 255))
    draw.text((4, 4), f"{key} every 4th frame, dark floor, sample tint; green line = pivot v (ground)", fill=(230, 230, 230))
    sheet.save(out / f"contact_{lib}_{effect}.png")
