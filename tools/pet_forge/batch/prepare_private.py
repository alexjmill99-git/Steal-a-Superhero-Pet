"""Build the private-duplicate source root for one batch (batch pipeline S6).

uv run --with pillow python -I tools/pet_forge/batch/prepare_private.py <dest> <rig_dir_S01> ... -- settings/S01.json ...

Simpler form used by the runner: one rig dir per settings file, in the same order:
  prepare_private.py D:/Roblox/SuperheroPets/<agent>-<task>/src-root \
      --settings settings/S01.json settings/S02.json \
      --rigs <S01 convert out> <S02 convert out>

Copies every path the Rojo project maps (default.project.json and the project files it
nests), then overrides, in the copy only:
  - each species' rig .rbxmx with the converted review rig (mapped by its rig_name)
  - PetController.luau with the BodyPlanPose hook (apply_hook.py)
  - src/shared/Pets/BodyPlanProfiles.luau from the settings (make_profiles.py)
  - src/shared/BatchReview/PlayRecord.luau and PlayProbe.luau, the S6/S7 review modules
and stages each .mesh and its maps (downsized to --map-size, default 1024) in Studio's
local content folder under models|textures/<local_content>/. Pass the result to
AgentBridge open_private_test(source_root=<dest>). The checkout is never modified.
"""
import argparse, json, shutil, subprocess, sys, os, glob
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
ap = argparse.ArgumentParser()
ap.add_argument("dest")
ap.add_argument("--settings", nargs="+", required=True)
ap.add_argument("--rigs", nargs="+", required=True)
ap.add_argument("--map-size", type=int, default=1024)
a = ap.parse_args()
assert len(a.settings) == len(a.rigs)
dest = Path(a.dest)
assert REPO not in dest.resolve().parents and dest.resolve() != REPO, "dest must be outside the checkout"


def mapped(project, seen):
    p = REPO / project
    if p in seen: return
    seen.add(p)
    yield project

    def walk(node):
        if isinstance(node, dict):
            for k, v in node.items():
                if k == "$path":
                    yield v
                else:
                    yield from walk(v)
    for path in walk(json.loads(p.read_text())):
        if path.endswith(".project.json"):
            yield from mapped(path, seen)
        else:
            yield path


if dest.exists(): shutil.rmtree(dest)
for rel in mapped("default.project.json", set()):
    s, d = REPO / rel, dest / rel
    d.parent.mkdir(parents=True, exist_ok=True)
    (shutil.copytree if s.is_dir() else shutil.copy2)(s, d)

code = json.loads((REPO / "code.project.json").read_text())


def rig_path(name):
    def find(node):
        if isinstance(node, dict):
            if name in node and isinstance(node[name], dict) and "$path" in node[name]: return node[name]["$path"]
            for v in node.values():
                r = find(v)
                if r: return r
    return find(code)


versions = sorted(glob.glob(os.path.expandvars(r"%LOCALAPPDATA%\Roblox\Versions\*\RobloxStudioBeta.exe")), key=os.path.getmtime)
content = Path(versions[-1]).parent / "content"
for sf, rd in zip(a.settings, a.rigs):
    S = json.loads((HERE / sf if not Path(sf).is_absolute() else Path(sf)).read_text())
    R = S["rig"]
    if rd == "-":  # keep the current game rig (pose-controller check only)
        print("KEEP RIG", S["id"]); continue
    rel = rig_path(R["rig_name"])
    if not rel:  # a new pilot rig: map it in the COPY's code.project.json only, never the checkout
        rel = f"world/art/Pilots/{R['rig_name']}.rbxmx"
        (dest / rel).parent.mkdir(parents=True, exist_ok=True)
        cp = dest / "code.project.json"
        cj = json.loads(cp.read_text())
        cj["tree"]["ReplicatedStorage"][R["rig_name"]] = {"$path": rel}
        cp.write_text(json.dumps(cj, indent=2))
        print("MAPPED (private copy only)", R["rig_name"], "->", rel)
    if not rel.endswith(".rbxmx"):  # an integrated pilot rig mapped as a binary .rbxm: keep the cloud rig (S27)
        print("KEEP MAPPED RIG", S["id"], rel)
    else:
        shutil.copy2(Path(rd) / f"{R['rig_name']}.rbxmx", dest / rel)
    (content / "models" / R["local_content"]).mkdir(parents=True, exist_ok=True)
    (content / "textures" / R["local_content"]).mkdir(parents=True, exist_ok=True)
    shutil.copy2(Path(rd) / f"{S['name']}.mesh", content / "models" / R["local_content"] / f"{S['name']}.mesh")
    for k, src in R.get("maps", {}).items():
        im = Image.open(src)
        if max(im.size) > a.map_size: im = im.resize((a.map_size, a.map_size), Image.LANCZOS)
        im.save(content / "textures" / R["local_content"] / f"{S['name']}-{k}.png")
    print("STAGED", S["id"], rel, "->", R["local_content"])

subprocess.run([sys.executable, str(HERE / "apply_hook.py"), str(REPO / "src/client/controllers/PetController.luau"),
                str(dest / "src/client/controllers/PetController.luau")], check=True)
subprocess.run([sys.executable, str(HERE / "make_profiles.py"), str(dest / "src/shared/Pets/BodyPlanProfiles.luau"),
                *[str(HERE / s) for s in a.settings]], check=True)
review = dest / "src/shared/BatchReview"
review.mkdir(parents=True, exist_ok=True)
shutil.copy2(HERE / "play_record.luau", review / "PlayRecord.luau")
shutil.copy2(HERE / "play_probe.luau", review / "PlayProbe.luau")
print("SOURCE ROOT", dest)
