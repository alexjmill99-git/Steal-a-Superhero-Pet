"""Pack captured enemy cast frames into 4x4 sheets and write review previews and a manifest.

uv run --with numpy --with pillow python tools/niagara/pack_enemy_sheets.py \
    --take D:\\Roblox\\SuperheroPets\\vfx\\enemy\\take-01 --out D:\\Roblox\\SuperheroPets\\vfx\\enemy\\sheets

Per look: <out>/<family>/<Family><Look>.png (1024 px, 16 cells left-to-right, top-to-bottom) and
<out>/<family>/<Family><Look>-check.jpg (first, brightest and last cells over grass, sand, snow and
dark floor). <out>/manifest.json merges every take, keeping the newest capture per look.
"""
import argparse
import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

GRID = 4
BACKGROUNDS = {"grass": (92, 168, 70), "sand": (214, 190, 140), "snow": (236, 242, 248), "dark": (38, 40, 48)}
SETTINGS = {
    "engine": "Unreal Engine 5.8.4",
    "emitter": "SimpleSpriteBurst, 1 sprite, Lifetime 0.16 s, deterministic seed 19",
    "capture": "SceneCapture2D orthographic width 107, SCS_SceneColorHDR, RTF_RGBA16F 256x256",
    "frames": "16 frames, 0.01 s steps (advance_simulation 4 x 0.0025 s), normalised age 0.03-0.97",
    "sheet": "4x4 grid, 1024x1024 straight-alpha PNG, cells left-to-right top-to-bottom",
}


def cap(name):
    return name[0].upper() + name[1:]


def frames(directory):
    paths = sorted(directory.glob("contact_*.png"))
    if len(paths) != GRID * GRID:
        raise ValueError(f"{directory}: expected 16 frames, found {len(paths)}")
    return [Image.open(path).convert("RGBA") for path in paths]


def composite(cell, color):
    ground = Image.new("RGBA", cell.size, color + (255,))
    return Image.alpha_composite(ground, cell).convert("RGB")


def pack(look_dir, out_dir, family, look):
    cells = frames(look_dir)
    size = cells[0].width
    sheet = Image.new("RGBA", (size * GRID, size * GRID))
    stats = []
    for index, cell in enumerate(cells):
        row, col = divmod(index, GRID)
        sheet.paste(cell, (col * size, row * size))
        array = np.asarray(cell, dtype=np.float32) / 255
        alpha = array[:, :, 3]
        luminance = (array[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722])) * alpha
        stats.append({"cell": index, "opaquePixels": int((alpha > 0.5).sum()), "visiblePixels": int((alpha > 0.02).sum()),
                      "energy": round(float(luminance.sum()), 1)})
    name = cap(family) + ("" if look == "ground" else cap(look))
    out_dir.mkdir(parents=True, exist_ok=True)
    sheet_path = out_dir / f"{name}.png"
    sheet.save(sheet_path, format="PNG")
    brightest = max(stats, key=lambda s: s["energy"])["cell"]
    picks = [0, brightest, GRID * GRID - 1]
    check = Image.new("RGB", (size * len(picks), size * len(BACKGROUNDS)), (0, 0, 0))
    draw = ImageDraw.Draw(check)
    for row, (label, color) in enumerate(BACKGROUNDS.items()):
        for col, index in enumerate(picks):
            check.paste(composite(cells[index], color), (col * size, row * size))
            draw.text((col * size + 4, row * size + 4), f"{label} c{index}", fill=(255, 255, 0))
    check.save(out_dir / f"{name}-check.jpg", quality=88)
    return {
        "sheet": str(sheet_path),
        "sha256": hashlib.sha256(sheet_path.read_bytes()).hexdigest(),
        "brightestCell": brightest,
        "firstVisibleCell": next((s["cell"] for s in stats if s["visiblePixels"] > 0), None),
        "lastVisibleCell": max((s["cell"] for s in stats if s["visiblePixels"] > 0), default=None),
        "cells": stats,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--take", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--base-manifest", type=Path, help="Keep the unchanged looks from this earlier bake.")
    args = parser.parse_args()
    results_path = args.take / "results.json"
    results = json.loads(results_path.read_text()) if results_path.exists() else {}
    manifest_path = args.out / "manifest.json"
    base = args.base_manifest or manifest_path
    manifest = json.loads(base.read_text()) if base.exists() else {"settings": SETTINGS, "looks": {}}
    for entry in manifest["looks"].values():
        if entry.get("sheet"):
            entry["sheet"] = str((base.parent / entry["sheet"]).resolve())
    manifest["settings"] = SETTINGS
    for key, result in sorted(results.items()):
        family, look = key.split("/")
        entry = {"system": result["system"], "status": result["status"], "take": str(args.take),
                 "packedAt": datetime.now(timezone.utc).isoformat(timespec="seconds")}
        if result["status"] == "captured":
            try:
                entry.update(pack(args.take / family / look, args.out / family, family, look))
                entry["status"] = "baked"
            except ValueError as error:
                entry["status"] = "pack-failed"
                entry["error"] = str(error)
        else:
            entry["error"] = result.get("error", "")[-600:]
        manifest["looks"][key] = entry
        print(f"{key:28} {entry['status']:12} {entry.get('sheet', entry.get('error', ''))[-90:]}")
    args.out.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, indent=1))


if __name__ == "__main__":
    main()
