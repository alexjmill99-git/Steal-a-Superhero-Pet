"""Author and capture the World 1 enemy cast Niagara Systems in UE 5.8.

Run through UnrealEditor -ExecutePythonScript with:
  ENEMY_TAKE      D-drive take directory (frames land in <take>/<family>/<look>/contact_NN.png)
  ENEMY_FAMILIES  optional comma list of Roster fx families (default: priority order)
  ENEMY_LOOK      optional look to revise across all selected families (e.g. crest)
Systems: /Game/EnemyVFX/<family>/NS_<Family> (ground print), NS_<Family>Crest (upright
anticipation + crest), NS_<Family>Impact (upright contact burst: flash, shock, ridges, decay)
and NS_<Family><Variant> for footprint variants. Each look is one sprite
emitter (SimpleSpriteBurst, Lifetime 0.16 s, deterministic seed 19) whose material carries the
staged HLSL from enemy_vfx_shaders.py. Capture: 16 RGBA frames, 256 px, orthographic width 107,
0.01 s simulation steps (normalised age 0.03 → 0.97).
"""
import json
import os
import sys
import traceback
from pathlib import Path

import unreal

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import author_echowing_hit as author  # noqa: E402
import capture_echowing_hit as camera  # noqa: E402
import enemy_vfx_shaders as looks  # noqa: E402


def cap(name):
    return name[0].upper() + name[1:]


def looks_for(family):
    entry = looks.FAMILIES[family]
    yield "", "ground", entry["ground"]
    yield "Crest", "crest", entry["crest"]
    if "impact" in entry:
        yield "Impact", "impact", entry["impact"]
    for suffix, code in entry["variants"].items():
        yield suffix, "ground" + suffix, code


def bake(root, families):
    results = {}
    for family in families:
        for suffix, look, code in looks_for(family):
            if os.environ.get("ENEMY_LOOK") and look != os.environ["ENEMY_LOOK"]:
                continue
            key = f"{family}/{look}"
            author.FOLDER = "/Game/EnemyVFX/" + family
            author.SYSTEM_NAME = "NS_" + cap(family) + suffix
            author.MATERIAL_NAME = "M_" + cap(family) + suffix
            author.EMITTER = cap(family) + suffix
            author.CONTACT_SHADER = code
            dest = root / family / look
            dest.mkdir(parents=True, exist_ok=True)
            try:
                author.author()
                # Let the new material's shaders finish before the first capture.
                for _ in range(30):
                    yield
                camera.SYSTEM = author.FOLDER + "/" + author.SYSTEM_NAME
                yield from camera.capture_frames(dest, manual_step=True)
                results[key] = {"system": camera.SYSTEM, "status": "captured"}
                unreal.log(f"ENEMY_LOOK_DONE {key}")
            except Exception:
                results[key] = {"system": author.FOLDER + "/" + author.SYSTEM_NAME, "status": "failed",
                                "error": traceback.format_exc()}
                unreal.log_error(f"ENEMY_LOOK_FAIL {key}\n{traceback.format_exc()}")
            (root / "results.json").write_text(json.dumps(results, indent=1))
    (root / "complete.txt").write_text(f"{len(results)} looks")


def start():
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    root = Path(os.environ["ENEMY_TAKE"])
    root.mkdir(parents=True, exist_ok=True)
    chosen = os.environ.get("ENEMY_FAMILIES", "").strip()
    families = [f for f in chosen.split(",") if f] if chosen else list(looks.ORDER)
    unknown = [f for f in families if f not in looks.FAMILIES]
    if unknown:
        (root / "error.txt").write_text("unknown families: " + ", ".join(unknown))
        return
    sequence = bake(root, families)

    def tick(_dt):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            (root / "error.txt").write_text(traceback.format_exc())
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
        if os.environ.get("ENEMY_QUIT") == "1":
            unreal.SystemLibrary.quit_editor()

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


if __name__ == "__main__":
    start()
