"""Check atlas, gameplay, geometry and pose coverage for the last 64 pets."""

import json
import re
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PET_SOURCES = ROOT / "src/shared/Pets"


def duplicates(items):
    return sorted(key for key, count in Counter(items).items() if count > 1)


def require_keys(label, expected, actual):
    actual = set(actual)
    missing = sorted(expected - actual)
    unexpected = sorted(actual - expected)
    if missing or unexpected:
        raise ValueError(f"{label} missing {missing}, unexpected {unexpected}")


def move_key(species, name):
    words = re.findall(r"[A-Za-z0-9]+", name)
    return species + "".join(word[0].upper() + word[1:] for word in words)


def atlas_key(species, move):
    # Recast moves (28 November) carry their permanent id; others still derive it from the name.
    return move.get("id") or move_key(species, move["name"])


def main():
    atlas = json.loads((ROOT / "reference-analysis/build/pet-atlas/designs.json").read_text(encoding="utf-8"))["pets"]
    intended = {f"S{i:02}" for i in range(14, 59)} | {f"L{i:02}" for i in range(1, 19)} | {"F01"}
    atlas_ids = {atlas_key(species, move) for species in intended for move in atlas[species]["moves"]}
    expected_order = {
        species: [atlas_key(species, move) for move in atlas[species]["moves"]] for species in intended
    }
    gameplay = (PET_SOURCES / "ExtendedRosterCombatMoves.luau").read_text(encoding="utf-8")
    cast_ids = re.findall(r'id = "([A-Za-z0-9]+)"', gameplay)
    if duplicates(cast_ids):
        raise ValueError(f"Duplicate gameplay IDs {duplicates(cast_ids)}")
    require_keys("Gameplay", atlas_ids, cast_ids)

    profile_text = (PET_SOURCES / "RosterCastProfiles.luau").read_text(encoding="utf-8")
    kits = re.findall(r'kit\("([SLF]\d+)",[^\n]+\{(.*?)\n\}\)', profile_text, re.S)
    require_keys("Species", intended, [name for name, _ in kits])
    scored, descriptions = [], []
    for species, body in kits:
        entries = re.findall(
            r'{\s*"([A-Za-z0-9]+)",\s*"([A-Za-z]+)",\s*"([A-Za-z]+)",\s*(\d+),\s*([\d.]+),\s*([\d.]+)\s*}',
            body,
        )
        if [species + entry[0] for entry in entries] != expected_order[species]:
            raise ValueError(f"Slot mismatch on {species}")
        for name, *description in entries:
            scored.append(species + name)
            descriptions.append(tuple(description))
    require_keys("Cast scores", atlas_ids, scored)
    if duplicates(scored) or duplicates(descriptions):
        raise ValueError(f"Duplicate move keys or physical scores: {duplicates(scored)}, {duplicates(descriptions)}")

    geometry = (ROOT / "src/client/controllers/RosterProfileGeometry.luau").read_text(encoding="utf-8")
    silhouettes = {description[0] for description in descriptions}
    choreography = {description[1] for description in descriptions}
    require_keys("Geometry silhouette functions", silhouettes, re.findall(r"function shapes\.([A-Za-z]+)", geometry))
    require_keys("Geometry choreography functions", choreography, re.findall(r"function motion\.([A-Za-z]+)", geometry))
    poses = (PET_SOURCES / "RosterCastPoses.luau").read_text(encoding="utf-8")
    gesture_section = poses.split("local gestures = {", 1)[1].split("\n}", 1)[0]
    require_keys("Avatar and pet pose families", choreography, re.findall(r"^\s+([A-Za-z]+) = {", gesture_section, re.M))
    print(f"{len(kits)} species and {len(scored)} unique cast scores")
    print(f"{len(silhouettes)} native silhouettes and {len(choreography)} motion families")


if __name__ == "__main__":
    main()
