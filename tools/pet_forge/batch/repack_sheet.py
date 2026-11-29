"""Repack a generated four-view sheet before the view gate (batch pipeline S0).

uv run -q --with numpy --with pillow python -I tools/pet_forge/batch/repack_sheet.py <attempt dir>

The image generator gets identity and anatomy right but places the four views loosely: tight
cell margins, a drifting baseline, horns crowding a cell edge. Those are layout faults, not
design faults, so this fixes them locally instead of spending another generation.

1. Finds the four subjects by their column runs of non-white pixels (white gaps between views).
2. Crops each subject to its bounding box.
3. Scales all four by ONE common factor so the tallest fits 76% of the cell height and the widest
   fits 76% of the cell width (12% clearance each side). Relative sizes between views are kept, so
   height, width and length spreads are still measured honestly by check_views.py.
4. Places each subject centred in an equal cell of a 3072 x 1024 white canvas, feet on one line
   at 88% of the height.
Keeps the untouched generator output as sheet-generated.png and writes sheet-raw.png. Records the
operation in the manifest under "repack". Exits 2 if four separate views cannot be found (the
views touch or one is missing): that is a content failure and needs a new generation.
"""
import json, sys
from pathlib import Path

import numpy as np
from PIL import Image

W, H = 3072, 1024
CELL = W // 4
CLEAR = 0.12
GROUND = 0.88
WHITE = 245


def runs(occupied, min_gap):
    """Column runs of occupied pixels, merging gaps narrower than min_gap."""
    out, start, gap = [], None, 0
    for x, v in enumerate(occupied):
        if v:
            if start is None:
                start = x
            gap = 0
        elif start is not None:
            gap += 1
            if gap >= min_gap:
                out.append([start, x - gap])
                start, gap = None, 0
    if start is not None:
        out.append([start, len(occupied) - 1 - gap])
    return out


def find_views(rgb):
    fg = np.any(rgb < WHITE, axis=2)
    cols = fg.sum(0) > max(2, fg.shape[0] * 0.002)  # ignore single stray pixels
    groups = runs(cols, max(4, fg.shape[1] // 200))
    # Fold small specks into their nearest neighbour until four remain.
    while len(groups) > 4:
        widths = [b - a for a, b in groups]
        i = int(np.argmin(widths))
        j = i - 1 if i == len(groups) - 1 or (i > 0 and groups[i][0] - groups[i - 1][1] < groups[i + 1][0] - groups[i][1]) else i + 1
        lo, hi = sorted((i, j))
        groups[lo] = [groups[lo][0], groups[hi][1]]
        del groups[hi]
    if len(groups) != 4:
        return None, fg
    return groups, fg


def repack(folder):
    folder = Path(folder)
    src = folder / "sheet-generated.png"
    if not src.exists():
        (folder / "sheet-raw.png").replace(src)
    rgb = np.asarray(Image.open(src).convert("RGB"))
    groups, fg = find_views(rgb)
    if groups is None:
        return None
    crops = []
    for a, b in groups:
        rows = np.nonzero(fg[:, a:b + 1].any(1))[0]
        crops.append((a, int(rows.min()), b, int(rows.max())))
    tallest = max(y1 - y0 + 1 for _, y0, _, y1 in crops)
    widest = max(x1 - x0 + 1 for x0, _, x1, _ in crops)
    scale = min(H * (1 - 2 * CLEAR) / tallest, CELL * (1 - 2 * CLEAR) / widest)
    canvas = Image.new("RGB", (W, H), "white")
    source = Image.fromarray(rgb)
    placed = []
    for i, (x0, y0, x1, y1) in enumerate(crops):
        piece = source.crop((x0, y0, x1 + 1, y1 + 1))
        w, h = max(1, round(piece.width * scale)), max(1, round(piece.height * scale))
        piece = piece.resize((w, h), Image.LANCZOS)
        left = i * CELL + (CELL - w) // 2
        top = round(H * GROUND) - h
        # Paste only the subject's own pixels so white margins stay pure white.
        mask = Image.fromarray((np.any(np.asarray(piece) < WHITE, axis=2) * 255).astype("uint8"))
        canvas.paste(piece, (left, top), mask)
        placed.append([left, top, w, h])
    canvas.save(folder / "sheet-raw.png")
    info = {"source": "sheet-generated.png", "source_px": [int(rgb.shape[1]), int(rgb.shape[0])],
            "subjects_px": [list(map(int, c)) for c in crops], "common_scale": round(float(scale), 4),
            "canvas_px": [W, H], "placed_px": placed, "clearance": CLEAR, "ground": GROUND}
    mp = folder / "manifest.json"
    if mp.exists():
        m = json.loads(mp.read_text(encoding="utf-8-sig"))
        m["repack"] = info
        mp.write_text(json.dumps(m, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return info


if __name__ == "__main__":
    result = repack(sys.argv[1])
    if result is None:
        print("REPACK FAILED: could not find four separate views")
        raise SystemExit(2)
    print("REPACKED", sys.argv[1], "scale", result["common_scale"])
