"""Pack the zone 8-10 enemy cast captures into Roblox sheets, previews and an upload manifest.

uv run --with numpy --with pillow python -B tools/niagara/pack_enemy_late.py \\
    --take D:\\Roblox\\SuperheroPets\\vfx\\enemy-late\\take-01 --out D:\\Roblox\\SuperheroPets\\vfx\\enemy-late\\sheets

Repeat --take in chronological order; a later take replaces a look it re-captured. Per family:
  <Family>Source.png       8x8 grid of 128 px cells: cells 0-31 the wind-up (NS_<Family>Source), 32-63 the
                           travelling crest (NS_<Family>Crest)
  <Family>Ground1/2.png    4x4 grids of 256 px cells: the 32-frame floor print in two pages
  <Family>GroundLane1/2    (closingSeal only) the lane print of its second beat
  <Family>Impact1/2.png    the 32-frame contact burst in two pages
  <Family>-review.jpg      first / brightest / last cells of every look over the zone floor, slate, grass, snow
<out>/manifest.json keys "<family>/<sheet look>" (source, ground1, ground2, impact1, impact2, ...) with
status "baked", the sheet path and sha256, so tools/upload_enemy_sheets.js can upload it unchanged.
"""
import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

FRAMES = 32
FLOORS = {"bulwark": (117, 111, 103), "meridian": (105, 108, 123), "seal": (106, 100, 112)}
BACKS = {"grass": (92, 168, 70), "snow": (236, 242, 248), "dark": (38, 40, 48)}
SETTINGS = {
    "engine": "Unreal Engine 5.8.4",
    "systems": "/Game/EnemyVFX/Late/<Family>/NS_<Family>{Source,Crest,Ground,Impact}; one SimpleSpriteBurst emitter per "
               "stage (Spawn Time / Lifetime = stage window, Spawn Count = particles), material per stage",
    "capture": "SceneCapture2D orthographic width 100 uu, SCS_SceneColorHDR, RTF_RGBA16F 256x256, straight alpha",
    "frames": "32 frames per system at the cell centres (i + 0.5) / 32 of the look duration, 1/240 s steps",
    "durations": {"source": 1.0, "crest": 0.6, "ground": 1.2, "impact": 1.0},
    "sheets": "source+crest 8x8 of 128 px (cells 0-31 source, 32-63 crest); ground/impact two 4x4 pages of 256 px",
}


def cap(name):
    return name[0].upper() + name[1:]


def load_frames(directory):
    paths = sorted(directory.glob("frame_*.png"))
    if len(paths) != FRAMES:
        raise ValueError(f"{directory}: expected {FRAMES} frames, found {len(paths)}")
    return [Image.open(path).convert("RGBA") for path in paths]


def downscale(cell, size):
    """Premultiplied resize so translucent edges keep their colour."""
    array = np.asarray(cell, dtype=np.float32) / 255
    rgb, alpha = array[:, :, :3] * array[:, :, 3:4], array[:, :, 3:4]
    pre = Image.fromarray((np.concatenate([rgb, alpha], axis=2) * 255).round().astype(np.uint8), "RGBA")
    small = np.asarray(pre.resize((size, size), Image.LANCZOS), dtype=np.float32) / 255
    a = small[:, :, 3:4]
    out = np.where(a > 1e-4, small[:, :, :3] / np.maximum(a, 1e-4), 0)
    return Image.fromarray((np.concatenate([np.clip(out, 0, 1), a], axis=2) * 255).round().astype(np.uint8), "RGBA")


def stats_for(cells):
    stats = []
    for index, cell in enumerate(cells):
        array = np.asarray(cell, dtype=np.float32) / 255
        alpha = array[:, :, 3]
        luminance = (array[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722])) * alpha
        stats.append({"cell": index, "visiblePixels": int((alpha > 0.02).sum()), "opaquePixels": int((alpha > 0.5).sum()),
                      "energy": round(float(luminance.sum()), 1),
                      "digest": hashlib.sha1(np.asarray(cell).tobytes()).hexdigest()[:12]})
    return stats


def summary(stats):
    visible = [s["cell"] for s in stats if s["visiblePixels"] > 0]
    return {"firstVisibleCell": visible[0] if visible else None, "lastVisibleCell": visible[-1] if visible else None,
            "brightestCell": max(stats, key=lambda s: s["energy"])["cell"],
            "distinctCells": len({s["digest"] for s in stats})}


def save_sheet(image, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, format="PNG", optimize=True)
    return hashlib.sha256(path.read_bytes()).hexdigest()


def grid_sheet(cells, grid, size):
    sheet = Image.new("RGBA", (grid * size, grid * size))
    for index, cell in enumerate(cells):
        row, col = divmod(index, grid)
        sheet.paste(cell if cell.width == size else downscale(cell, size), (col * size, row * size))
    return sheet


def composite(cell, color):
    ground = Image.new("RGBA", cell.size, color + (255,))
    return Image.alpha_composite(ground, cell).convert("RGB")


def review(family, palette, looks, out_path):
    """Rows: each look's first, brightest and last visible cells; columns: zone floor, grass, snow, dark."""
    backs = [("floor", FLOORS[palette])] + list(BACKS.items())
    rows = []
    for look, cells in looks.items():
        st = stats_for(cells)
        sm = summary(st)
        picks = [sm["firstVisibleCell"] or 0, sm["brightestCell"], sm["lastVisibleCell"] or FRAMES - 1]
        rows.append((look, [cells[i] for i in picks], picks))
    size = 128
    sheet = Image.new("RGB", (size * 3 * len(backs), size * len(rows)), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)
    for r, (look, cells, picks) in enumerate(rows):
        for b, (label, color) in enumerate(backs):
            for c, cell in enumerate(cells):
                x = (b * 3 + c) * size
                sheet.paste(composite(cell.resize((size, size), Image.LANCZOS), color), (x, r * size))
                draw.text((x + 3, r * size + 2), f"{look[:6]} c{picks[c]} {label}", fill=(255, 255, 0))
    sheet.save(out_path, quality=88)


def main():
    import sys
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import enemy_late_vfx as vfx

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--take", type=Path, action="append", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    captured = {}  # (family, look) -> (take, result)
    for take in args.take:
        results = json.loads((take / "results.json").read_text(encoding="utf-8"))
        for key, item in results["items"].items():
            family, look = key.split("/")
            if item["status"] == "captured":
                captured[(family, look)] = (take, item)
            elif (family, look) not in captured:
                print(f"{key:28} {item['status']}: {(item.get('error') or '')[-300:]}")
    manifest_path = args.out / "manifest.json"
    manifest = json.loads(manifest_path.read_text()) if manifest_path.exists() else {"settings": SETTINGS, "looks": {}}
    manifest["settings"] = SETTINGS
    stamp = datetime.now(timezone.utc).isoformat(timespec="seconds")
    for family in vfx.ORDER:
        fam = vfx.FAMILIES[family]
        frames = {}
        for look in fam["looks"]:
            if (family, look) in captured:
                take, item = captured[(family, look)]
                frames[look] = load_frames(take / family / look)
        if not frames:
            continue
        out_dir = args.out / family

        def record(sheet_look, image, systems, cells, extra=None):
            path = out_dir / f"{cap(family)}{cap(sheet_look)}.png"
            digest = save_sheet(image, path)
            entry = {"status": "baked", "sheet": str(path.relative_to(args.out)).replace("\\", "/"), "sha256": digest,
                     "systems": systems, "packedAt": stamp, **summary(stats_for(cells))}
            if extra:
                entry.update(extra)
            manifest["looks"][f"{family}/{sheet_look}"] = entry
            print(f"{family + '/' + sheet_look:28} baked  distinct={entry['distinctCells']:2} bright={entry['brightestCell']:2} {path.name}")

        root = f"/Game/EnemyVFX/Late/{cap(family)}/"
        if "source" in frames and "crest" in frames:
            cells = frames["source"] + frames["crest"]
            record("source", grid_sheet(cells, 8, 128), [root + f"NS_{cap(family)}Source", root + f"NS_{cap(family)}Crest"],
                   cells, {"grid": 8, "cells": {"source": [0, 31], "crest": [32, 63]}})
        for look in ("ground", "groundLane", "impact"):
            if look in frames:
                cells = frames[look]
                for page in (1, 2):
                    part = cells[(page - 1) * 16:page * 16]
                    record(f"{look}{page}", grid_sheet(part, 4, 256), [root + f"NS_{cap(family)}{cap(look)}"], part,
                           {"grid": 4, "page": page, "frames": [(page - 1) * 16, page * 16 - 1]})
        review(family, fam["palette"], frames, out_dir / f"{cap(family)}-review.jpg")
    args.out.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=1))
    print(f"wrote {manifest_path} ({len(manifest['looks'])} sheets)")


if __name__ == "__main__":
    main()
