"""Author and render the 320 remaining pet cast effects in Unreal 5.8.

Set ROSTER_CAST_TAKE to a fresh D-drive take directory. ROSTER_CAST_SPECIES
and ROSTER_CAST_ACTIONS accept comma-separated IDs. ROSTER_CAST_QUIT=1
closes the editor after processing the take.
"""

import json
import os
from pathlib import Path
import sys
import traceback

import unreal


sys.dont_write_bytecode = True
BASE = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE))

import author_echowing_hit as author
from bake_pet_casts import ATLAS, run_editor_take, select, write_json
import capture_echowing_hit as camera
from roster_cast_shaders import SCORES, recipe, slug


TEMPLATE = "/Game/PetVFX/S04/NS_WindKick"
TEMPLATE_EMITTER = "WindKick"


def look(species_id, action, shader, title):
    author.FOLDER = f"/Game/PetVFX/{species_id}"
    author.SYSTEM_NAME = f"NS_{action}"
    author.MATERIAL_NAME = f"M_{action}"
    author.MATERIAL_DESCRIPTION = f"{title} source, release, travel, contact and tail"
    author.CONTACT_SHADER = shader
    unreal.EditorAssetLibrary.make_directory(author.FOLDER)
    surface = author.material()

    path = f"{author.FOLDER}/{author.SYSTEM_NAME}"
    if not unreal.EditorAssetLibrary.does_asset_exist(path):
        if not unreal.EditorAssetLibrary.duplicate_asset(TEMPLATE, path):
            raise RuntimeError(f"Failed to create Niagara System {path} from {TEMPLATE}")
    renderer = {"system": author.asset_ref(path), "emitterName": TEMPLATE_EMITTER, "rendererIndex": 0}
    properties = {"Material": {"refPath": surface.get_path_name()}}
    author.call("SetRendererData", renderer=renderer, rendererData={"propertyValues": json.dumps(properties)})
    assigned = json.loads(author.call("GetRendererData", rendererRef=renderer)["propertyValues"])
    if surface.get_path_name() not in str(assigned["Material"]):
        raise RuntimeError(f"{path} did not retain {surface.get_path_name()}")

    system = unreal.EditorAssetLibrary.load_asset(path)
    if not system.get_editor_property("determinism"):
        raise RuntimeError(f"Non-deterministic capture source: {path}")
    unreal.EditorAssetLibrary.save_loaded_asset(system, False)


def bake(root):
    atlas = json.loads(ATLAS.read_text(encoding="utf-8"))["pets"]
    chosen = select("ROSTER_CAST_SPECIES", SCORES)
    if missing := chosen.difference(SCORES):
        raise ValueError("Missing cast scores: " + ", ".join(sorted(missing)))
    moves = {
        identifier + slug(move["name"]): (identifier, atlas[identifier], move, index)
        for identifier in sorted(chosen, key=lambda key: (key[0] != "S", key[0] != "L", key))
        for index, move in enumerate(atlas[identifier]["moves"])
    }
    actions = select("ROSTER_CAST_ACTIONS", moves)
    if missing := actions.difference(moves):
        raise ValueError("Unknown cast actions: " + ", ".join(sorted(missing)))
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "moves": {}}
    for action, (species_id, pet, move, index) in moves.items():
        if action not in actions:
            continue
        system = f"/Game/PetVFX/{species_id}/NS_{action}"
        material = f"/Game/PetVFX/{species_id}/M_{action}"
        cell = 256 if move["input"] == "Q" else 128
        key = f"{species_id}/{action}"
        row = {
            "speciesId": species_id, "input": move["input"], "action": action,
            "system": system, "material": material, "cellPixels": cell,
        }
        try:
            code, score = recipe(species_id, pet, move, index)
            row["score"] = score
            destination = root / species_id / action
            destination.mkdir(parents=True, exist_ok=True)
            look(species_id, action, code, move["name"])
            for _ in range(12):
                yield
            camera.SYSTEM = system
            camera.CELL = cell
            yield from camera.capture_frames(destination, manual_step=True, render_wait=2)
            row["status"] = "captured"
            unreal.log(f"ROSTER_CAST_CAPTURED {key}")
        except Exception:
            row["status"] = "failed"
            row["error"] = traceback.format_exc()
            unreal.log_error(f"ROSTER_CAST_FAILED {key}: {row['error']}")
        results["moves"][key] = row
        write_json(root / "results.json", results)
    write_json(root / "complete.json", {key: row["status"] for key, row in results["moves"].items()})


def start():
    root = Path(os.environ["ROSTER_CAST_TAKE"])
    run_editor_take(root, bake(root), os.environ.get("ROSTER_CAST_QUIT") == "1")


if __name__ == "__main__":
    start()
