"""S7 contact sheet from the saved Play phases (stage.py contact runs this).

python contact_sheet.py <ID> <play dir> '<picks json or {}>'

Reads <play>/<phase>/manifest.json + *.mp4 (manifest creation_timestamp_ms is the video's zero) and
<play>/<phase>-rec.json markers. Default picks: move = idle, travel, both turns, stop; recovery = recovery,
healed. Settings gate.contact may replace them: {"move": [["idle", 0.6], ...], "recovery": [...]}.
Cast phases (folders casts, casts-2, ... with casts-rec.json, casts2-rec.json, ...) add a wind-up and a
release frame for every released slot. <play>/<ID>-still-beside-avatar.jpg, when present, heads the sheet.
Writes <play>/<ID>-contact-sheet.jpg and a 1536 px copy, <ID>-contact-small.jpg.
"""
import json, sys
from pathlib import Path
import cv2
from PIL import Image, ImageDraw, ImageFont

sid, P = sys.argv[1], Path(sys.argv[2])
custom = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
PICKS = {"move": [("idle", 0.6), ("idle", 3.0), ("travel", 0.3), ("travel", 0.45), ("turn_left", 0.4), ("turn_left", 1.0),
                  ("turn_right", 0.35), ("turn_right", 1.0), ("stop", 1.2)],
         "recovery": [("recovery", 1.5), ("recovery", 4.0), ("healed", 0.5), ("healed", 2.0)]}
PICKS.update({k: [tuple(x) for x in v] for k, v in custom.items()})


def clip(folder):
    d = P / folder
    m = json.loads((d / "manifest.json").read_text())
    return sorted(d.glob("*.mp4"))[-1], m["creation_timestamp_ms"] / 1000, m["video"]["duration_seconds"]


def grab(mp4, t):
    c = cv2.VideoCapture(str(mp4)); c.set(cv2.CAP_PROP_POS_MSEC, t * 1000); ok, f = c.read(); c.release()
    return Image.fromarray(cv2.cvtColor(f, cv2.COLOR_BGR2RGB)) if ok else None


cells, notes = [], []
for phase, picks in PICKS.items():
    if not (P / phase / "manifest.json").exists() or not (P / f"{phase}-rec.json").exists():
        notes.append(f"{phase}: no saved clip/record"); continue
    mp4, t0, dur = clip(phase)
    marks = {m["name"]: m["t"] for m in json.loads((P / f"{phase}-rec.json").read_text())["markers"]}
    for n, o in picks:
        if n not in marks: notes.append(f"{phase}: no marker {n}"); continue
        t = round(min(dur - 0.1, max(0, marks[n] + o - t0)), 2)
        cells.append((f"{phase}: {n} {o:+.2f}s ({t}s)", grab(mp4, t)))
casts = {}
for folder in sorted(p.name for p in P.iterdir() if p.is_dir() and p.name.startswith("casts")):
    rec = P / (folder.replace("-", "") + "-rec.json")
    if not rec.exists() or not (P / folder / "manifest.json").exists(): continue
    for c in json.loads(rec.read_text()).get("casts", []):
        if c.get("released") and c["slot"] not in casts: casts[c["slot"]] = (folder, c)
for slot in sorted(casts):
    folder, c = casts[slot]; mp4, t0, dur = clip(folder)
    acc = c.get("accepted") or c["released"] - 0.4
    for tag, when in (("windup", acc + 0.6 * (c["released"] - acc)), ("release", c["released"] + 0.15)):
        t = round(min(dur - 0.1, max(0, when - t0)), 2)
        cells.append((f"cast {slot} {tag} ({folder} {t}s)", grab(mp4, t)))
if casts and len(casts) < 5:
    notes.append(f"casts released on camera: {sorted(casts)}")
cells = [(l, im) for l, im in cells if im is not None]
assert cells, f"no frames found under {P}"
W, CW, CH, COLS = 1600, 320, 202, 5
try:
    F, B = ImageFont.truetype("arial.ttf", 15), ImageFont.truetype("arial.ttf", 24)
except OSError:
    F = B = ImageFont.load_default()
still_p = P / f"{sid}-still-beside-avatar.jpg"
still = Image.open(still_p).convert("RGB") if still_p.exists() else Image.new("RGB", (1, 1), "white")
still.thumbnail((800, 520))
rows = (len(cells) + COLS - 1) // COLS
img = Image.new("RGB", (W, still.height + 30 + rows * (CH + 22)), "white"); d = ImageDraw.Draw(img)
img.paste(still, (0, 30)); d.text((6, 3), f"{sid} S7 contact sheet", fill="black", font=B)
for i, line in enumerate(notes): d.text((820, 50 + 22 * i), line, fill="black", font=F)
for i, (label, im) in enumerate(cells):
    x, y = (i % COLS) * CW, 30 + still.height + (i // COLS) * (CH + 22)
    im.thumbnail((CW, CH)); img.paste(im, (x, y + 20)); d.text((x + 4, y + 2), label, fill="black", font=F)
out = P / f"{sid}-contact-sheet.jpg"; img.save(out, quality=88)
small = img.copy(); small.thumbnail((1536, 1536)); small.save(P / f"{sid}-contact-small.jpg", quality=88)
print(f"CONTACT {len(cells)} frames, casts {sorted(casts)}, notes {notes} -> {out}")
