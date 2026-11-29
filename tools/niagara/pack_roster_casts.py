"""Check remaining-roster captures and pack each pet into two approved-size images."""

import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import shutil
import sys

sys.dont_write_bytecode = True
from PIL import Image
from pack_pet_casts import CAPTURE_WIDTH, SAMPLE_STEP_SECONDS, SIMULATION_SECONDS, SPRITE_WIDTH, STAGES, build_sheet, preview
from roster_cast_shaders import SCORES


INPUTS = ("M1", "E", "F", "R", "Q")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def png(image):
    buffer = BytesIO()
    image.save(buffer, "PNG")
    return buffer.getvalue()


def collect(takes):
    captures = {}
    for take in takes:
        manifest = json.loads((take / "results.json").read_text(encoding="utf-8"))
        log = (take / "unreal.log").read_text(encoding="utf-8", errors="replace")
        for row in manifest["moves"].values():
            captures.setdefault(row["speciesId"], {})[row["input"]] = take, manifest["engine"], log, row
    return captures


def member(take, engine, log, row):
    action = row["action"]
    if row["status"] != "captured":
        raise ValueError(f"{action}: {row['status']} {row.get('error', '')}")
    if f"Failed to compile Material {row['material']}." in log:
        raise ValueError(f"{action}: Unreal reported a material compiler error")
    cell = row["cellPixels"]
    sheet, frames, statistics = build_sheet(take / row["speciesId"] / action, cell)
    visible = [row["index"] for row in statistics if row["visiblePixels"] >= 12]
    entry = {
        **row,
        "status": "baked",
        "engine": engine,
        "captureSha256": digest(png(sheet)),
        "captureRgbaSha256": digest(sheet.tobytes()),
        "moveGrid": [4, 4],
        "duration": SIMULATION_SECONDS,
        "stepSeconds": SAMPLE_STEP_SECONDS,
        "framing": {
            "orthoWidth": CAPTURE_WIDTH,
            "spriteSize": SPRITE_WIDTH,
            "pivot": [0.5, 0.5],
            "transparentPaddingPixels": (CAPTURE_WIDTH - SPRITE_WIDTH) * cell * .5 / CAPTURE_WIDTH,
            "color": "straight-alpha RGBA sRGB",
        },
        "stages": STAGES,
        "firstVisibleCell": visible[0],
        "peakCoverageCell": max(statistics, key=lambda row: row["opacitySum"])["index"],
        "lastVisibleCell": visible[-1],
        "frames": statistics,
    }
    return sheet, frames, entry


def pack_pet(species_id, captures, out, should_preview):
    if missing := set(INPUTS).difference(captures):
        raise ValueError(f"{species_id} capture missing: {', '.join(sorted(missing))}")
    out_folder = out / species_id
    out_folder.mkdir(parents=True, exist_ok=True)
    matrix = Image.new("RGBA", (1024, 1024))
    grouped_path = Path(species_id) / "CoreAtlas.png"
    signature_path = Path(species_id) / "Signature.png"
    entries = {}
    preview_frames = {}
    for index, input_name in enumerate(INPUTS):
        sheet, frames, row = member(*captures[input_name])
        if input_name == "Q":
            assert sheet.size == (1024, 1024)
            content = png(sheet)
            (out / signature_path).write_bytes(content)
            row.update(grid=[4, 4], offsetX=0, offsetY=0, file=signature_path.as_posix(), sha256=digest(content))
        else:
            assert sheet.size == (512, 512)
            offset_x = (index % 2) * 512
            offset_y = (index // 2) * 512
            matrix.paste(sheet, (offset_x, offset_y))
            row.update(grid=[8, 8], offsetX=offset_x, offsetY=offset_y, file=grouped_path.as_posix())
        action = row["action"]
        entries[f"{species_id}/{action}"] = row
        if should_preview:
            preview_frames[action] = frames

    content = png(matrix)
    hash_value = digest(content)
    with Image.open(BytesIO(content)) as decoded:
        for row in entries.values():
            if row["input"] == "Q":
                continue
            x, y = row["offsetX"], row["offsetY"]
            extracted = decoded.crop((x, y, x + 512, y + 512))
            if digest(extracted.tobytes()) != row["captureRgbaSha256"]:
                raise ValueError(f"{row['action']}: atlas quadrant differs from hardware capture")
            row["sha256"] = hash_value
    (out / grouped_path).write_bytes(content)
    if should_preview:
        preview(preview_frames, out_folder / "preview.jpg")
    return entries


def copy_base(path, out):
    rows = json.loads(path.read_text(encoding="utf-8"))["moves"]
    for move in rows.values():
        relative = Path(move["file"])
        source = path.parent / relative
        if digest(source.read_bytes()) != move["sha256"]:
            raise ValueError(f"Wrong source digest for {relative}")
        dest = out / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        if source.resolve() != dest.resolve():
            shutil.copyfile(source, dest)
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--take", type=Path, action="append", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--species", help="Pack selected complete species, separated by commas")
    parser.add_argument("--base", type=Path, help="Copy an earlier manifest and its hardware sheet exports")
    parser.add_argument("--preview", action="store_true")
    options = parser.parse_args()
    captures = collect(options.take)
    species = options.species.split(",") if options.species else SCORES
    options.out.mkdir(parents=True, exist_ok=True)
    rows = copy_base(options.base, options.out) if options.base else {}
    for pet in species:
        if pet not in captures:
            raise ValueError(f"No hardware frames for {pet} in the requested takes")
        rows.update(pack_pet(pet, captures[pet], options.out, options.preview))
    hashes = {}
    for key, row in rows.items():
        hash_value = row.get("captureSha256", row["sha256"])
        if hash_value in hashes:
            raise ValueError(f"Duplicate move images: {key}, {hashes[hash_value]}")
        hashes[hash_value] = key
    pending = options.out / "manifest.new"
    pending.write_text(json.dumps({"moves": rows}, indent=2), encoding="utf-8")
    pending.replace(options.out / "manifest.json")
    print(f"Packed {len(rows)} verified Niagara move captures in {len(set(row['file'] for row in rows.values()))} images")


if __name__ == "__main__":
    main()
