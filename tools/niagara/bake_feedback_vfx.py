"""Author the feedback catalog Niagara systems and capture their frames in Unreal Editor 5.8.

Run UnrealEditor on the dedicated project D:\\Roblox\\SuperheroPets\\vfx\\unreal\\FeedbackVFX with
-ExecutePythonScript=<this file> and:
  FEEDBACK_TAKE   take name (frames land in D:\\Roblox\\SuperheroPets\\vfx\\feedback\\<System>\\<take>\\<Layer>\\)
  FEEDBACK_ONLY   optional comma list of systems (default: every system in author_feedback_vfx.SYSTEMS)
  FEEDBACK_QUIT   1 closes the editor when the take finishes
Example (Git Bash), cleaning the previous packages first:
  python tools/niagara/bake_feedback_vfx.py --clean all
  FEEDBACK_TAKE=take-01 FEEDBACK_QUIT=1 "D:/EpicGames/UE_5.8/Engine/Binaries/Win64/UnrealEditor.exe" \\
    D:/Roblox/SuperheroPets/vfx/unreal/FeedbackVFX/FeedbackVFX.uproject \\
    -ExecutePythonScript=<repo>/tools/niagara/bake_feedback_vfx.py -log -abslog=<take log> -nosplash -unattended -nop4

Each layer is /Game/FeedbackVFX/<Family>/NS_<System>[Ground]: one SimpleSpriteBurst emitter per stage
(Spawn Time = stage start, Lifetime = stage length, one 100 uu sprite, deterministic seed from the
stage plan) whose material draws that stage. Capture: orthographic, width 100 uu, 256 px straight
alpha (scene alpha output), 16 frames at the cell centres of a OneShot sheet ((i + 0.5) / 16 of the
duration) or at i / 16 of a loop period, 1/240 s simulation steps.
tools/niagara/install_feedback_sheets.py packs and installs the sheets.
"""

import json
import os
from pathlib import Path
import struct
import sys
import traceback
import zlib

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import author_feedback_vfx as fx  # noqa: E402

OUT = Path(r"D:\Roblox\SuperheroPets\vfx\feedback")
PROJECT_CONTENT = Path(r"D:\Roblox\SuperheroPets\vfx\unreal\FeedbackVFX\Content\FeedbackVFX")


def clean(names):
    """Outside Unreal, before a re-bake: remove the systems' NS_/M_ packages so the editor creates
    them fresh (an unattended editor cannot replace a loaded asset in place).
      python tools/niagara/bake_feedback_vfx.py --clean [System,System|all]"""
    rows = list(fx.SYSTEMS) if names in ("", "all") else [fx.BY_NAME[n] for n in names.split(",")]
    removed = 0
    for row in rows:
        base = PROJECT_CONTENT / row["family"]
        for pattern in (f"NS_{row['system']}.uasset", f"NS_{row['system']}Ground.uasset",
                        f"M_{row['system']}_*.uasset", f"M_{row['system']}Ground_*.uasset"):
            for path in base.glob(pattern):
                path.unlink()
                removed += 1
    print(f"removed {removed} packages for {len(rows)} systems")


if __name__ == "__main__" and "--clean" in sys.argv:
    clean(sys.argv[sys.argv.index("--clean") + 1] if len(sys.argv) > sys.argv.index("--clean") + 1 else "all")
    sys.exit(0)

import unreal  # noqa: E402
import author_echowing_hit as author  # noqa: E402
CELL = 256
TEMPLATE = "/Niagara/DefaultAssets/Templates/Emitters/SimpleSpriteBurst"


def chunk(name, content):
    return struct.pack(">I", len(content)) + name + content + struct.pack(">I", zlib.crc32(name + content))


def to_srgb(value):
    value = max(0, min(value, 1))
    return round(255 * (12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055))


def write_capture(world, target, size, path):
    samples = unreal.RenderingLibrary.read_render_target_raw(world, target, False)
    if samples is None or len(samples) != size * size:
        raise RuntimeError("GPU readback did not return the complete frame")
    rows = bytearray()
    visible = 0
    for index, pixel in enumerate(samples):
        if index % size == 0:
            rows.append(0)
        alpha = max(0.0, min(1.0, 1.0 - pixel.a))
        if alpha < 0.5 / 255.0:
            rows.extend((0, 0, 0, 0))
        else:
            visible += 1
            rows.extend((to_srgb(pixel.r / alpha), to_srgb(pixel.g / alpha), to_srgb(pixel.b / alpha), round(255 * alpha)))
    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
    return visible


def folder(row):
    return "/Game/FeedbackVFX/" + row["family"]


def author_layer(row, lay):
    """Create (or recreate) the layer's Niagara System with one emitter per stage."""
    base = folder(row)
    name = fx.asset_name(row["system"], lay["key"])
    path = f"{base}/{name}"
    unreal.EditorAssetLibrary.make_directory(base)
    materials = []
    for st in lay["stages"]:
        author.FOLDER = base
        author.MATERIAL_NAME = f"M_{row['system']}{'' if lay['key'] == 'Body' else lay['key']}_{st['name']}"
        author.MATERIAL_DESCRIPTION = f"{row['system']} {lay['key']} {st['name']}"
        author.CONTACT_SHADER = fx.shader(row, lay, st)
        materials.append(author.material())
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        raise RuntimeError(f"{path} exists; run bake_feedback_vfx.py --clean {row['system']} before the take")
    unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, base, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew())
    system = author.asset_ref(path)
    for st, look in zip(lay["stages"], materials):
        emitter = {"system": system, "emitterName": st["name"]}
        author.call("AddEmitter", **emitter, templateEmitter=author.asset_ref(TEMPLATE))
        try:
            # The template loops every 2 s; push the loop past the take so no stage bursts twice.
            author.set_number(emitter, "EmitterUpdateScript", "EmitterState", "Loop Duration", round(row["dur"] + 5.0, 3))
        except Exception as error:
            unreal.log_warning(f"FEEDBACK_LOOP_DURATION {name}/{st['name']}: {error}")
        author.set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Count", 1)
        author.set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Time", round(st["t0"], 4))
        author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Lifetime", round(st["t1"] - st["t0"], 4))
        author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Uniform Sprite Size", 100.0)
        renderer = dict(emitter, rendererIndex=0)
        author.call("SetRendererData", renderer=renderer, rendererData={"propertyValues": json.dumps({"Material": {"refPath": look.get_path_name()}})})
        assigned = json.loads(author.call("GetRendererData", rendererRef=renderer)["propertyValues"])
        if look.get_name() not in str(assigned["Material"]):
            raise RuntimeError(f"{name}/{st['name']} renderer did not keep its material")
    instance = unreal.EditorAssetLibrary.load_asset(path)
    instance.set_editor_property("determinism", True)
    instance.set_editor_property("random_seed", row["seed"])
    unreal.EditorAssetLibrary.save_loaded_asset(instance, False)
    return path


def ages(row):
    count, dur = row["frames"], row["dur"]
    if row["loop"]:
        return [max(0.002, i / count * dur) for i in range(count)]
    return [(i + 0.5) / count * dur for i in range(count)]


def capture(world, actors, row, lay, path, dest):
    system = unreal.EditorAssetLibrary.load_asset(path)
    center = unreal.Vector(0, 0, 20000)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, center, transient=True)
    camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-160, 0, 20000), transient=True)
    dest.mkdir(parents=True, exist_ok=True)
    counts = []
    try:
        component = actor.get_component_by_class(unreal.NiagaraComponent)
        component.set_force_solo(True)
        component.set_asset(system)
        component.set_age_update_mode(unreal.NiagaraAgeUpdateMode.TICK_DELTA_TIME)
        component.activate(True)
        component.set_paused(True)
        view = camera.get_component_by_class(unreal.SceneCaptureComponent2D)
        view.set_editor_property("capture_every_frame", False)
        view.set_editor_property("capture_on_movement", False)
        view.set_editor_property("projection_type", unreal.CameraProjectionMode.ORTHOGRAPHIC)
        view.set_editor_property("ortho_width", 100.0)
        view.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_SCENE_COLOR_HDR)
        view.set_editor_property("primitive_render_mode", unreal.SceneCapturePrimitiveRenderMode.PRM_USE_SHOW_ONLY_LIST)
        view.show_only_actor_components(actor)
        target = unreal.RenderingLibrary.create_render_target2d(world, CELL, CELL, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
        view.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(6):
            yield
        prior = 0.0
        tick = 1 / 240
        for index, age in enumerate(ages(row)):
            steps = max(1, round((age - prior) / tick))
            component.set_paused(False)
            component.advance_simulation(steps, (age - prior) / steps)
            component.set_paused(True)
            prior = age
            for _ in range(4):
                yield
            view.capture_scene()
            yield
            counts.append(write_capture(world, target, CELL, dest / f"frame_{index:02}.png"))
        if max(counts) < 64:
            raise RuntimeError(f"{row['system']}/{lay['key']} has no visible output: {counts}")
        return counts
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def selected():
    only = [s for s in os.environ.get("FEEDBACK_ONLY", "").split(",") if s]
    rows = [fx.BY_NAME[s] for s in only] if only else list(fx.SYSTEMS)
    return rows


def bake(take):
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    log_dir = OUT / "_takes" / take
    log_dir.mkdir(parents=True, exist_ok=True)
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "take": take, "items": {}}

    def save():
        (log_dir / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")

    jobs = []
    # Author every layer first so their shaders compile in parallel, then capture.
    for row in selected():
        for lay in row["layers"]:
            key = f"{row['system']}/{lay['key']}"
            item = {"system": None, "status": "pending", "stages": [s["name"] for s in lay["stages"]]}
            results["items"][key] = item
            try:
                item["system"] = author_layer(row, lay)
                item["status"] = "authored"
                jobs.append((row, lay, item))
                unreal.log(f"FEEDBACK_AUTHORED {key} {item['system']}")
            except Exception:
                item["status"] = "failed"
                item["error"] = traceback.format_exc()
                unreal.log_error(f"FEEDBACK_FAILED {key}: {item['error']}")
            save()
            yield
    unreal.AutomationLibrary.finish_loading_before_screenshot()
    for _ in range(60):
        yield
    unreal.AutomationLibrary.finish_loading_before_screenshot()
    for row, lay, item in jobs:
        key = f"{row['system']}/{lay['key']}"
        try:
            dest = OUT / row["system"] / take / lay["key"]
            item["visible"] = yield from capture(world, actors, row, lay, item["system"], dest)
            item["frames_dir"] = str(dest)
            item["status"] = "captured"
            unreal.log(f"FEEDBACK_CAPTURED {key}")
        except Exception:
            item["status"] = "failed"
            item["error"] = traceback.format_exc()
            unreal.log_error(f"FEEDBACK_FAILED {key}: {item['error']}")
        save()
    (log_dir / "complete.json").write_text(json.dumps({k: v["status"] for k, v in results["items"].items()}, indent=2), encoding="utf-8")


def start():
    take = os.environ["FEEDBACK_TAKE"]
    log_dir = OUT / "_takes" / take
    if (log_dir / "results.json").exists():
        raise RuntimeError(f"Choose a fresh take name: {take}")
    sequence = bake(take)
    quit_when_complete = os.environ.get("FEEDBACK_QUIT") == "1"

    def tick(_delta):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            log_dir.mkdir(parents=True, exist_ok=True)
            (log_dir / "error.txt").write_text(traceback.format_exc(), encoding="utf-8")
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
        if quit_when_complete:
            unreal.SystemLibrary.quit_editor()

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


if __name__ == "__main__":
    start()
