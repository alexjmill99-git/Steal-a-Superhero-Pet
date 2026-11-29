"""Author actual Niagara systems and capture per-move RGBA takes in Unreal Editor 5.8.

Set PET_CAST_TAKE to a fresh D-drive directory. PET_CAST_SPECIES or
PET_CAST_ACTIONS optionally select comma-separated IDs. Set PET_CAST_QUIT=1
to close the editor when the take finishes.
"""

import json
import os
from pathlib import Path
import re
import sys
import traceback

import unreal


sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import author_echowing_hit as author
import capture_echowing_hit as camera
import pet_cast_shaders as looks


ATLAS = TOOLS.parents[1] / "reference-analysis" / "build" / "pet-atlas" / "designs.json"


def action_id(name):
    return "".join(word[0].upper() + word[1:] for word in re.findall(r"[A-Za-z0-9]+", name))


def select(env_name, defaults):
    configured = os.environ.get(env_name, "")
    return set(configured.split(",")) if configured else set(defaults)


def write_json(path, document):
    pending = path.with_suffix(".new")
    pending.write_text(json.dumps(document, indent=2), encoding="utf-8")
    pending.replace(path)


def bake(root):
    atlas = json.loads(ATLAS.read_text(encoding="utf-8"))["pets"]
    chosen_species = select("PET_CAST_SPECIES", looks.LOOKS)
    if missing := chosen_species.difference(looks.LOOKS):
        raise ValueError("Missing Niagara species recipes: " + ", ".join(sorted(missing)))
    available_actions = {action for species_id in chosen_species for action in looks.LOOKS[species_id]}
    chosen_actions = select("PET_CAST_ACTIONS", available_actions)
    if missing := chosen_actions.difference(available_actions):
        raise ValueError("Missing Niagara action recipes: " + ", ".join(sorted(missing)))

    statuses = {"engine": unreal.SystemLibrary.get_engine_version(), "moves": {}}
    for species_id in sorted(chosen_species):
        for move in atlas[species_id]["moves"]:
            # Recast moves carry their permanent id, so a renamed move keeps its system and sheet names.
            action = move.get("id") or action_id(move["name"])
            if action not in chosen_actions:
                continue
            author.FOLDER = "/Game/PetVFX/" + species_id
            author.SYSTEM_NAME = "NS_" + action
            author.MATERIAL_NAME = "M_" + action
            author.EMITTER = action
            author.MATERIAL_DESCRIPTION = move["name"] + " · source, release and contact"
            camera.SYSTEM = author.FOLDER + "/" + author.SYSTEM_NAME
            output = root / species_id / action
            output.mkdir(parents=True, exist_ok=True)
            row = {
                "speciesId": species_id,
                "input": move["input"],
                "action": action,
                "system": camera.SYSTEM,
                "material": author.FOLDER + "/" + author.MATERIAL_NAME,
            }
            try:
                author.CONTACT_SHADER = looks.shader(species_id, action)
                author.author()
                # Shader compilation receives several hardware ticks up front.
                for _ in range(25):
                    yield
                yield from camera.capture_frames(output, manual_step=True)
                row["status"] = "captured"
                unreal.log(f"PET_CAST_CAPTURED {species_id}/{action}")
            except Exception:
                row["status"] = "failed"
                row["error"] = traceback.format_exc()
                unreal.log_error(f"PET_CAST_FAILED {species_id}/{action}: {row['error']}")
            statuses["moves"][f"{species_id}/{action}"] = row
            write_json(root / "results.json", statuses)
    write_json(root / "complete.json", {key: row["status"] for key, row in statuses["moves"].items()})


def run_editor_take(root, sequence, quit_when_complete):
    root.mkdir(parents=True, exist_ok=True)
    if (root / "results.json").exists():
        raise RuntimeError(f"Choose a fresh take directory: {root}")
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    def tick(_delta):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            (root / "error.txt").write_text(traceback.format_exc(), encoding="utf-8")
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
        if quit_when_complete:
            unreal.SystemLibrary.quit_editor()

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


def start():
    root = Path(os.environ["PET_CAST_TAKE"])
    run_editor_take(root, bake(root), os.environ.get("PET_CAST_QUIT") == "1")


if __name__ == "__main__":
    start()
