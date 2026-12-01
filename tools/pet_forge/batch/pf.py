"""Shared plumbing for the batch stage tools (stage.py, receipt.py): paths, settings, Blender runs.

Not run directly. Paths resolve from PET_FORGE_REPO (default: the checkout this file is in), so a
worker in a worktree can drive the main checkout's settings and tools with one variable.
"""
import json, os, shutil, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = Path(os.environ.get("PET_FORGE_REPO") or HERE.parents[2]).resolve()
BATCH = REPO / "tools/pet_forge/batch"
SPECIES = REPO / "tools/pet_forge/species"
WORK = Path(os.environ.get("PET_FORGE_WORK", "D:/Roblox/SuperheroPets/pet-forge"))
ORDER = ["id", "name", "extends", "batch", "topology", "tripo_topology", "bodyplan", "work", "game", "studs", "rig",
         "motion", "casts", "casts_source", "kit", "placement", "gate"]


def blender():
    if os.environ.get("BLENDER"):
        return os.environ["BLENDER"]
    p = Path(os.environ.get("LOCALAPPDATA", "")) / "Programs/Blender Foundation/Blender 5.2/blender.exe"
    return str(p) if p.exists() else (shutil.which("blender") or "blender")


def settings_path(pid, given=None):
    return Path(given) if given else BATCH / "settings" / f"{pid}.json"


def load_settings(pid, given=None):
    return json.loads(settings_path(pid, given).read_text(encoding="utf-8"))


def save_settings(pid, s, given=None):
    s = {k: s[k] for k in ORDER if k in s} | {k: v for k, v in s.items() if k not in ORDER}
    settings_path(pid, given).write_text(json.dumps(s, indent=1, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return s


def bodyplan(s):
    return json.loads((BATCH / (s.get("bodyplan") or f"bodyplans/{s['topology']}.json")).read_text(encoding="utf-8"))


def rig_dir(s, out=None):
    return Path(out) if out else Path(s["work"]) / "tripo-rig"


def game_rig(s, out=None):
    return rig_dir(s, out) / f"{s['name']}-game-rig.glb"


def run_blender(script, args, tag=None, quiet=True):
    """Run a Blender script headless; return the JSON object printed after `tag` (or the full stdout)."""
    cmd = [blender(), "-b", "--factory-startup", "--python-exit-code", "2", "-P", str(script), "--", *map(str, args)]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode:
        tail = "\n".join((r.stdout + r.stderr).strip().splitlines()[-25:])
        sys.exit(f"FAIL blender {Path(script).name} {args[:1]}\n{tail}")
    if not tag:
        return r.stdout
    for line in reversed(r.stdout.splitlines()):
        if line.startswith(tag + " "):
            return json.loads(line[len(tag) + 1:])
    sys.exit(f"FAIL {Path(script).name}: no {tag} line\n" + "\n".join(r.stdout.splitlines()[-15:]))


def ops(op, *args, tag="RESULT"):
    """Run one blender_ops.py subcommand."""
    return run_blender(HERE / "blender_ops.py", [op, *args], tag)


def expand_sides(pose):
    """{"Front{S}": v} -> {"FrontL": v, "FrontR": v}; other keys unchanged."""
    out = {}
    for k, v in pose.items():
        for n in ([k.replace("{S}", s) for s in "LR"] if "{S}" in k else [k]):
            out[n] = v
    return out


def known(pose, bones):
    """Keep only pose keys whose expanded bones all exist on the rig (as the deform runs did)."""
    out = {}
    for k, v in pose.items():
        names = [k.replace("{S}", s) for s in "LR"] if "{S}" in k else [k]
        if all(n in bones for n in names):
            out[k] = v
    return out


def short(d, n=160):
    t = json.dumps(d, ensure_ascii=False)
    return t if len(t) <= n else t[:n - 3] + "..."
