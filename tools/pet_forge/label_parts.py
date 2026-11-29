"""Write part indices onto inspect_tripo.py's renders.

uv run --with pillow python tools/pet_forge/label_parts.py <inspect out_dir>
Reads inspect.json and parts-front.png / parts-back.png, writes parts-front-labelled.png and
parts-back-labelled.png. The number on each part is N in tripo_part_N.
"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw
out = Path(sys.argv[1]); rep = json.loads((out / "inspect.json").read_text())
lo, hi = rep["bbox"]; c = [(a + b) / 2 for a, b in zip(lo, hi)]; span = max(b - a for a, b in zip(lo, hi)) * 1.1
for name, sign in (("front", 1), ("back", -1)):
    im = Image.open(out / f"parts-{name}.png").convert("RGBA"); W, H = im.size; ppu = W / span
    bg = Image.new("RGBA", im.size, (235, 235, 235, 255)); bg.alpha_composite(im); dr = ImageDraw.Draw(bg)
    for p in rep["parts"]:
        cy = lo[1] + p["centre"][1] * (hi[1] - lo[1]); cz = lo[2] + p["centre"][2] * (hi[2] - lo[2])
        x = W / 2 + sign * (cy - c[1]) * ppu; y = H / 2 - (cz - c[2]) * ppu
        label = p["name"].replace("tripo_part_", "")
        dr.rectangle([x - 12, y - 9, x + 12, y + 9], fill=(255, 255, 255, 235), outline=(0, 0, 0, 255)); dr.text((x - 8, y - 6), label, fill=(0, 0, 0, 255))
    for b in rep["bones"]:
        by = lo[1] + b["head"][1] * (hi[1] - lo[1]); bz = lo[2] + b["head"][2] * (hi[2] - lo[2])
        x = W / 2 + sign * (by - c[1]) * ppu; y = H / 2 - (bz - c[2]) * ppu
        dr.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(255, 60, 60, 255)); dr.text((x + 6, y - 6), b["name"].replace("tripo::", ""), fill=(0, 0, 0, 255))
    bg.convert("RGB").save(out / f"parts-{name}-labelled.png")
print("labelled", out)
