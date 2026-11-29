"""Review grids for owner gates (batch pipeline S1, S3, S7). One image per gate.

Generic grid of labelled images:
  uv run --with pillow python -I tools/pet_forge/batch/grid.py images <out.jpg> <cols> "<label>=<path>" ...
Outline-score grid from silhouette_qa.py output dirs (one row per pet, clay views + IoU):
  uv run --with pillow python -I tools/pet_forge/batch/grid.py qa <out.jpg> <ID>=<qa dir> ...
  A view below 0.85 IoU is marked HOLD (one free Chrome Retry Selection, or the pet is held).
Contact sheet from an MP4 at chosen times (seconds) or evenly:
  uv run --with pillow --with opencv-python-headless python -I tools/pet_forge/batch/grid.py video <out.jpg> <mp4> <cols> [t1,t2,...|n=12] [labels.json]
"""
import sys, json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

CELL = 320
VIEWS = ["front", "left", "back", "right"]
GATE = 0.85


def font(size):
    try: return ImageFont.truetype("arial.ttf", size)
    except OSError: return ImageFont.load_default()


def sheet(cells, cols, out, cell=CELL, cell_h=None):
    rows = (len(cells) + cols - 1) // cols
    ch = cell_h or cell
    img = Image.new("RGB", (cols * cell, rows * (ch + 28)), "white")
    d = ImageDraw.Draw(img)
    for i, (label, im, colour) in enumerate(cells):
        x, y = (i % cols) * cell, (i // cols) * (ch + 28)
        if im is not None:
            im = im.convert("RGB"); im.thumbnail((cell, ch))
            img.paste(im, (x + (cell - im.width) // 2, y + 28 + (ch - im.height) // 2))
        d.text((x + 6, y + 5), label, fill=colour or "black", font=font(16))
    img.save(out, quality=88)
    print("GRID", out, len(cells), "cells")


mode, out = sys.argv[1], sys.argv[2]
if mode == "images":
    cols = int(sys.argv[3])
    cells = []
    for spec in sys.argv[4:]:
        label, path = spec.split("=", 1)
        cells.append((label, Image.open(path), None))
    sheet(cells, cols, out)
elif mode == "qa":
    cells, summary = [], {}
    for spec in sys.argv[3:]:
        pid, d = spec.split("=", 1)
        d = Path(d)
        qa = json.loads((d / "silhouette-qa.json").read_text())
        scores = qa.get("views", qa)
        summary[pid] = {}
        for v in VIEWS:
            s = scores.get(v, {})
            iou = s.get("iou") if isinstance(s, dict) else s
            ok = iou is not None and iou >= GATE
            summary[pid][v] = iou
            p = d / f"clay-{v}.png"
            cells.append((f"{pid} {v} IoU {iou:.3f}{'' if ok else '  HOLD'}" if iou is not None else f"{pid} {v} ?",
                          Image.open(p) if p.exists() else None, None if ok else "red"))
    sheet(cells, 4, out)
    Path(out).with_suffix(".json").write_text(json.dumps(summary, indent=1))
elif mode == "video":
    import cv2
    mp4, cols = sys.argv[3], int(sys.argv[4])
    cap = cv2.VideoCapture(mp4)
    fps = cap.get(cv2.CAP_PROP_FPS) or 30
    dur = cap.get(cv2.CAP_PROP_FRAME_COUNT) / fps
    pick = sys.argv[5] if len(sys.argv) > 5 else "n=12"
    times = [dur * (i + .5) / int(pick[2:]) for i in range(int(pick[2:]))] if pick.startswith("n=") else [float(t) for t in pick.split(",")]
    labels = json.loads(Path(sys.argv[6]).read_text()) if len(sys.argv) > 6 else {}
    cells = []
    for t in times:
        cap.set(cv2.CAP_PROP_POS_MSEC, t * 1000)
        ok, fr = cap.read()
        im = Image.fromarray(cv2.cvtColor(fr, cv2.COLOR_BGR2RGB)) if ok else None
        cells.append((labels.get(f"{t:g}", f"{t:.1f}s"), im, None))
    sheet(cells, cols, out, cell=400, cell_h=252)
    print("VIDEO", mp4, f"{dur:.1f}s", fps, "fps")
