"""Run in Unreal Editor with -ExecutePythonScript. PET_PASSIVE_TAKE points to scratch."""
import json
import os
from pathlib import Path
import sys

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent)]
import unreal
import author_echowing_hit as author
import bake_cosmetics as camera
from bake_pet_casts import run_editor_take, write_json
from motifs import shader, RECIPES


def bake(root, selection):
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "layers": {}}
    for species in selection:
        for index, name in enumerate(("Aura", "Trail")):
            recipe = RECIPES[species][index]
            key = f"{species}/{name}"
            author.FOLDER = f"/Game/PetPassives/{species}"
            author.SYSTEM_NAME = "NS_" + species + name
            author.MATERIAL_NAME = "M_" + species + name
            author.EMITTER = "".join(c for c in recipe[0].title() if c.isalnum())
            author.MATERIAL_DESCRIPTION = key + " " + recipe[0]
            author.CONTACT_SHADER = shader(*recipe)
            author.author()
            path = author.FOLDER + "/" + author.SYSTEM_NAME
            # 16 cell cycle, played over four seconds attached or once over the tail's lifetime.
            spec = {"name": key, "cell": 128, "ages": [(n + 0.25) / 16 for n in range(16)],
                    "lifetime": 0.16, "out": key}
            unreal.AutomationLibrary.finish_loading_before_screenshot()
            for _ in range(10):
                yield
            pixels = yield from camera.capture(world, actors, spec, path, root)
            if min(pixels) < 12:
                raise RuntimeError(f"Empty contour in {key}: {pixels}")
            results["layers"][key] = {"system": path, "visiblePixels": pixels, "relativeAges": spec["ages"]}
            write_json(root / "results.json", results)
    write_json(root / "complete.json", results)


if __name__ == "__main__":
    root = Path(os.environ["PET_PASSIVE_TAKE"])
    subset = os.environ.get("PET_PASSIVE_SPECIES")
    run_editor_take(root, bake(root, subset.split(",") if subset else RECIPES), True)

