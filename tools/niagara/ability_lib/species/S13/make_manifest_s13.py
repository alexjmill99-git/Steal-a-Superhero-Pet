"""S13 COPY of tools/niagara/ability_lib/make_manifest_luau.py (package 4). Changes: writes a flat table
{ RidgeHeave = {...}, SurfBreak = {...} } (same entry shape as AbilityLibrary[library][effect]); studs = baked view
width in uu / 10 (package 4 uses a per-effect base per 200 uu instead); SurfBreak is marked directional. Run:
    python -B make_manifest_s13.py --sheets sheets --receipts sheets-receipts.json --out HaildrumLibrary.generated.luau

Original notes follow.
Write src/shared/Vfx/AbilityLibrary.luau from the packed sheet manifest and the upload receipts.

    python -B tools/niagara/ability_lib/make_manifest_luau.py --sheets <sheets dir> \\
        --receipts world/art/AbilityLib/sheets-receipts.json --out <path to AbilityLibrary.luau>

--local <folder name> instead of --receipts writes rbxasset://textures/<folder>/<file> ids for a Studio-only smoke
test (copy the PNGs into Studio's content/textures/<folder>); never ship that output.

Shape (foundation-interfaces.md, package 4): AbilityLibrary[library][effect] =
  { emissive = { textureId, grid, frames, lifetime, cellSize }, dark = { ... }, core = { ... },
    chain = { emissive = { ... }, dark = { ... }, core = { ... } } }
plus metadata (Niagara system path, seed, duration, view, pivot, studs, loop, directional, use). Strips (Beam
textures) carry strip = true and per pass { textureId, textureIds, size }.
"""

import argparse
import json
from pathlib import Path

# Default display size: studs across 200 uu of the baked view (a recipe with a wider view_width gets
# proportionally more studs, so the content keeps its world size), chosen against the 5-stud avatar and the
# design's scale table. Callers scale per move.
STUDS = {
    "Impact/ImpactFlash": 16, "Impact/ShockRingGround": 30, "Impact/ShockDome": 28, "Impact/DustSkirt": 26,
    "Impact/BrickBurst": 24, "Impact/RubbleSpray": 26, "Impact/FissureLine": 40, "Impact/CraterRim": 34,
    "Impact/DustColumn": 28, "Impact/SpeedCone": 26, "Impact/SkidDust": 22, "Impact/SmokeLinger": 28,
    "Energy/Starburst": 20, "Energy/ChargeOrb": 9, "Energy/PlasmaShell": 30, "Energy/RingPulse": 22,
    "Energy/EnergyImpact": 16, "Energy/BoltStrike": 46, "Energy/SparkShower": 14, "Energy/MuzzleFlare": 10,
    "Energy/ArcCrawl": 14, "Energy/EnergyMotes": 16, "Energy/BeamStrip": 6, "Energy/BoltStrip": 6,
    "Energy/RingTunnelStrip": 10, "Energy/HelixStrip": 12,
}
DIRECTIONAL = {"S13/SurfBreak"}


def lua(value, indent=0):
    pad = "\t" * indent
    if isinstance(value, bool):
        return "true" if value else "false"
    if value is None:
        return "nil"
    if isinstance(value, (int, float)):
        return repr(round(value, 5)) if isinstance(value, float) else str(value)
    if isinstance(value, str):
        return json.dumps(value)
    if isinstance(value, list):
        return "{ " + ", ".join(lua(v, indent + 1) for v in value) + " }"
    if isinstance(value, dict):
        lines = ["{"]
        for k, v in value.items():
            key = k if k.isidentifier() else f"[{json.dumps(k)}]"
            lines.append(f"{pad}\t{key} = {lua(v, indent + 1)},")
        lines.append(pad + "}")
        return "\n".join(lines)
    raise TypeError(type(value))


LOCAL = None


def asset(receipts, filename):
    if LOCAL:
        return f"rbxasset://textures/{LOCAL}/{filename}"
    row = receipts.get(filename)
    if not row or not row.get("assetId"):
        raise RuntimeError(f"No uploaded asset id for {filename}")
    return "rbxassetid://" + row["assetId"]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sheets", required=True)
    parser.add_argument("--receipts")
    parser.add_argument("--local")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    manifest = json.loads((Path(args.sheets) / "manifest.json").read_text(encoding="utf-8"))
    global LOCAL
    LOCAL = args.local
    if not LOCAL and not args.receipts:
        parser.error("--receipts or --local is required")
    receipts = json.loads(Path(args.receipts).read_text(encoding="utf-8")) if args.receipts else {}
    out = {}
    engine = None
    for key, entry in sorted(manifest["systems"].items()):
        library, effect = key.split("/")
        engine = engine or entry["engine"]
        row = {"system": entry["system"], "seed": entry["seed"], "version": entry["version"],
               "duration": entry["duration"], "view": entry["view"], "pivot": entry["pivot"],
               "studs": round((entry.get("view_width") or 200.0) / 10.0, 2),
               "use": entry.get("use") or ""}
        if entry.get("loop"):
            row["loop"] = entry["loop"]
        if key in DIRECTIONAL:
            row["directional"] = True
        fpl = entry["checks"]["first_peak_last"]
        row["stages"] = {"first": fpl[0], "peak": fpl[1], "last": fpl[2]}
        if entry["layout"] == "strip":
            row["strip"] = True
            for p, info in entry["passes"].items():
                ids = [asset(receipts, f) for f in info["files"]]
                row[p] = {"textureId": ids[0], "textureIds": ids, "size": info["size"]}
        else:
            chain = {}
            for p, info in entry["passes"].items():
                per = info["framesPerSheet"]
                sheets = len(info["files"])
                frames = min(per, info["frames"])
                life = entry["duration"] / sheets
                row[p] = {"textureId": asset(receipts, info["files"][0]), "grid": info["grid"], "frames": frames,
                          "lifetime": round(life, 4), "cellSize": info["cellSize"]}
                if sheets > 1:
                    chain[p] = {"textureId": asset(receipts, info["files"][1]), "grid": info["grid"],
                                "frames": info["frames"] - per, "lifetime": round(life, 4), "cellSize": info["cellSize"]}
            if chain:
                row["chain"] = chain
            if entry.get("streak"):
                row["streak"] = {p: {"textureId": asset(receipts, info["files"][0]), "grid": info["grid"],
                                     "frames": info["frames"], "lifetime": entry["duration"],
                                     "cellSize": info["cellSize"]} for p, info in entry["streak"].items()}
        out[effect] = row
    header = (
        "--!strict\n"
        "-- GENERATED by D:/Roblox/SuperheroPets/ability/S13/niagara/make_manifest_s13.py from the packed Niagara bake and\n"
        "-- upload receipts (S13/niagara/sheets-receipts.json). Do not edit by hand.\n"
        "-- Haildrum (S13) species hero effects: [effect] = { emissive, dark = { textureId, grid, frames, lifetime, cellSize },\n"
        "--   chain = { <pass> = second sheet }, system, seed, duration, view, pivot, studs, loop?, directional?, stages }\n"
        "-- Strips (Beam textures, stored 256 px across x 1024 px along the beam): strip = true,\n"
        "--   <pass> = { textureId, textureIds, size }. (streak = travel-up sheets, only if packed.)\n"
        f"-- Niagara sources: /Game/AbilityLib/Species/S13/NS_<Effect>, baked in D:/Roblox/SuperheroPets/vfx/unreal/Ability-S13, engine {engine}.\n\n"
    )
    body = "local HaildrumLibrary = " + lua(out) + "\n\nreturn HaildrumLibrary\n"
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(header + body, encoding="utf-8")
    print("wrote", args.out, {k: len(v) for k, v in out.items()})


if __name__ == "__main__":
    main()
