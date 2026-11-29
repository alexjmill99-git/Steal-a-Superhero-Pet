"""Bind approved Roblox images to the matching Niagara captures in the cast catalog."""

import argparse
import hashlib
import json
import re
import struct
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RECEIPTS = ROOT / "world/art/PetVFX/roster-sheets-receipts.json"
BINDINGS = ROOT / "src/shared/Pets/RosterNiagaraSheets.luau"
PHASES = {"source", "release", "travel", "contact", "decay"}


def checked_sheet(manifest_dir, row, receipt):
    if row["status"] != "baked" or not row["system"].startswith("/Game/PetVFX/"):
        raise ValueError(f"Missing authored Niagara system for {row['action']}")
    if receipt["sha256"] != row["sha256"] or receipt["moderation"] != "Approved":
        raise ValueError(f"Approved image does not match the bake for {row['action']}")
    if not re.fullmatch(r"[0-9]+", receipt["assetId"]):
        raise ValueError(f"Invalid Roblox image receipt for {row['action']}")
    path = (manifest_dir / row["file"]).resolve()
    if not path.is_relative_to(manifest_dir):
        raise ValueError(f"Sheet path escapes the bake directory for {row['action']}")
    content = path.read_bytes()
    if hashlib.sha256(content).hexdigest() != row["sha256"]:
        raise ValueError(f"Local Niagara export differs from the manifest for {row['action']}")
    columns, lines = row["grid"]
    cell = row["cellPixels"]
    width, height = struct.unpack_from(">II", content, 16)
    if content[:8] != b"\x89PNG\r\n\x1a\n" or (width, height) != (columns * cell, lines * cell):
        raise ValueError(f"Invalid atlas dimensions for {row['action']}")
    move_columns, move_lines = row.get("moveGrid", row["grid"])
    offset_x, offset_y = row.get("offsetX", 0), row.get("offsetY", 0)
    if not (0 <= offset_x <= width - move_columns * cell and 0 <= offset_y <= height - move_lines * cell):
        raise ValueError(f"Move cells escape the packed atlas for {row['action']}")
    phases = row["stages"]
    if set(phases) != PHASES or any(not 0 <= a <= b < move_columns * move_lines for a, b in phases.values()):
        raise ValueError(f"Invalid authored stage ranges for {row['action']}")
    return move_columns, cell, offset_x, offset_y, phases


def bind(manifest_files, receipt_file, output, allow_missing):
    moves = {}
    for manifest_file in manifest_files:
        folder = manifest_file.resolve().parent
        for key, row in json.loads(manifest_file.read_text(encoding="utf-8"))["moves"].items():
            moves[key] = (folder, row)
    receipts = json.loads(receipt_file.read_text(encoding="utf-8"))
    lines = ["-- Bound from approved group image receipts and Unreal Niagara capture manifests.", "return {"]
    actions = set()
    for key, (folder, row) in sorted(moves.items()):
        receipt = receipts.get(key)
        if not receipt and allow_missing:
            continue
        if not receipt:
            raise ValueError(f"No approved texture receipt for {key}")
        columns, cell, x, y, phases = checked_sheet(folder, row, receipt)
        action = row["action"]
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]+", action) or action in actions:
            raise ValueError(f"Action must be unique in the cast catalog: {key}")
        actions.add(action)
        lines.extend((
            f"\t{action} = {{",
            f"\t\tspecies = {json.dumps(row['speciesId'])},",
            f"\t\ttexture = \"rbxassetid://{receipt['assetId']}\",",
            f"\t\tsystem = {json.dumps(row['system'])},",
            f"\t\tcolumns = {columns}, cellWidth = {cell}, cellHeight = {cell},",
            f"\t\toffsetX = {x}, offsetY = {y},",
            "\t\tphases = { " + ", ".join(
                f"{phase} = {{ {bounds[0]}, {bounds[1]} }}" for phase, bounds in phases.items()
            ) + " },",
            "\t},",
        ))
    if not actions:
        raise ValueError("No approved Niagara sheets were available to bind")
    lines.extend(("}", ""))
    output.write_text("\n".join(lines), encoding="utf-8")
    print(f"Bound {len(actions)} Niagara sheets")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", nargs="+", type=Path)
    parser.add_argument("--receipts", type=Path, default=RECEIPTS)
    parser.add_argument("--output", type=Path, default=BINDINGS)
    parser.add_argument("--allow-missing", action="store_true", help="Bind a reviewed partial bake")
    args = parser.parse_args()
    bind(args.manifest, args.receipts, args.output, args.allow_missing)
