"""Pack captured pet Niagara takes into Roblox-compatible 4×4 RGBA PNGs.

Run with Pillow installed. --take accepts multiple disjoint or successive takes.
Both --out and temporary renders belong under the game's D-drive scratch folder.
"""

import argparse
import hashlib
import json
from pathlib import Path
import sys

sys.dont_write_bytecode = True

from PIL import Image, ImageDraw
from pet_cast_shaders import STAGES


CELL = 256
GRID = 4
SAMPLE_STEP_SECONDS = 0.01
SIMULATION_SECONDS = 0.16
CAPTURE_WIDTH = 107.0
SPRITE_WIDTH = 100.0


def build_sheet(folder, cell):
    sheet = Image.new("RGBA", (cell * GRID, cell * GRID))
    cells = []
    frame_statistics = []
    paths = sorted(folder.glob("contact_*.png"))
    if len(paths) != GRID * GRID:
        raise ValueError(f"{folder}: expected 16 Niagara frames, found {len(paths)}")
    for index, path in enumerate(paths):
        with Image.open(path) as original:
            if original.size != (cell, cell) or original.mode != "RGBA":
                raise ValueError(f"{path}: expected {cell} × {cell} straight-alpha RGBA")
            frame = original.copy()
        alpha = frame.getchannel("A")
        histogram = alpha.histogram()
        count = sum(histogram[6:])
        energy = sum(level * total for level, total in enumerate(histogram))
        bounds = alpha.getbbox()
        if bounds and (bounds[0] == 0 or bounds[1] == 0 or bounds[2] == cell or bounds[3] == cell):
            raise ValueError(f"{path}: Niagara art touches the capture boundary")
        if count >= 12 and max(frame.getchannel(c).getextrema()[1] for c in "RGB") < 32:
            raise ValueError(f"{path}: opaque black capture may indicate an Unreal fallback material")
        if bounds and count > cell * cell * 0.67 and count >= (bounds[2] - bounds[0]) * (bounds[3] - bounds[1]) * 0.98:
            raise ValueError(f"{path}: the sprite is an opaque rectangle")
        frame_statistics.append({"index": index, "visiblePixels": count, "opacitySum": energy, "bounds": bounds})
        row, column = divmod(index, GRID)
        sheet.paste(frame, (column * cell, row * cell))
        cells.append(frame)
    for stage, (first, last) in STAGES.items():
        if max(row["visiblePixels"] for row in frame_statistics[first:last + 1]) < 12:
            raise ValueError(f"{folder}: {stage} stage has no usable visible pixels")
    if len({hashlib.sha256(frame.tobytes()).digest() for frame in cells}) < 8:
        raise ValueError(f"{folder}: too few distinct rendered animation frames")
    return sheet, cells, frame_statistics


def pack(folder, target):
    sheet, cells, frame_statistics = build_sheet(folder, CELL)
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(target)
    return cells, frame_statistics


def preview(frames, output):
    cell = 128
    picks = (2, 4, 8, 11, 15)
    backgrounds = ((45, 46, 55, 255), (94, 160, 83, 255), (225, 230, 238, 255))
    review = Image.new("RGB", (cell * len(picks), cell * len(backgrounds) * len(frames)), (45, 46, 55))
    ink = ImageDraw.Draw(review)
    for action_number, (action, cells) in enumerate(frames.items()):
        for ground_number, ground in enumerate(backgrounds):
            y = cell * (action_number * len(backgrounds) + ground_number)
            for column, index in enumerate(picks):
                layer = cells[index].resize((cell, cell), Image.Resampling.LANCZOS)
                tile = Image.alpha_composite(Image.new("RGBA", (cell, cell), ground), layer).convert("RGB")
                x = column * cell
                review.paste(tile, (x, y))
                if ground_number == 0:
                    ink.text((x + 3, y + 3), f"{action} c{index}", fill="white")
    review.save(output, quality=90)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--take", action="append", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--preview", action="store_true")
    options = parser.parse_args()
    rows = {}
    frames_by_species = {}
    hashes = {}
    captures = {}
    for take in options.take:
        result = json.loads((take / "results.json").read_text(encoding="utf-8"))
        log = take / "unreal.log"
        log_text = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
        for key, captured in result["moves"].items():
            captures[key] = (take, captured, result["engine"], log_text)
    for key, (take, captured, engine, log_text) in captures.items():
        if captured["status"] != "captured":
            raise ValueError(f"{take}: {key}: {captured['status']} {captured.get('error', '')}")
        if f"Failed to compile Material {captured['material']}." in log_text:
            raise ValueError(f"{take}: {key}: Unreal reported a material compiler error")
        species = captured["speciesId"]
        action = captured["action"]
        relative = Path(species) / f"{action}.png"
        output = options.out / relative
        frames, stats = pack(take / species / action, output)
        digest = hashlib.sha256(output.read_bytes()).hexdigest()
        if digest in hashes and hashes[digest] != key:
            raise ValueError(f"{key} unexpectedly has the same imagery as {hashes[digest]}")
        hashes[digest] = key
        visible = [row["index"] for row in stats if row["visiblePixels"] >= 12]
        rows[key] = {
            **captured,
            "status": "baked",
            "engine": engine,
            "file": relative.as_posix(),
            "sha256": digest,
            "grid": [GRID, GRID],
            "cellPixels": CELL,
            "duration": SIMULATION_SECONDS,
            "stepSeconds": SAMPLE_STEP_SECONDS,
            "framing": {
                "orthoWidth": CAPTURE_WIDTH,
                "spriteSize": SPRITE_WIDTH,
                "pivot": [0.5, 0.5],
                "transparentPaddingPixels": (CAPTURE_WIDTH - SPRITE_WIDTH) * CELL * 0.5 / CAPTURE_WIDTH,
                "color": "straight-alpha RGBA sRGB",
            },
            "stages": STAGES,
            "firstVisibleCell": visible[0],
            "peakCoverageCell": max(stats, key=lambda row: row["opacitySum"])["index"],
            "lastVisibleCell": visible[-1],
            "frames": stats,
        }
        if options.preview:
            frames_by_species.setdefault(species, {})[action] = frames
    output = options.out / "manifest.json"
    output.write_text(json.dumps({"moves": rows}, indent=2), encoding="utf-8")
    for species, frames in frames_by_species.items():
        preview(frames, options.out / species / "preview.jpg")
    print(f"Packed and validated {len(rows)} Niagara sheets at {output}")


if __name__ == "__main__":
    main()
