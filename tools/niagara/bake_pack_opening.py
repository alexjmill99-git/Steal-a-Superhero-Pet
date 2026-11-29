"""Render the approved pack-opening Niagara layers to straight-alpha PNG frames.

Run in Unreal Editor 5.8 with -ExecutePythonScript and PACK_OPENING_TAKE pointing
to a take directory. The project must contain /Game/PackOpeningPreview. Bake
proxies isolate the approved renderers so Roblox can sandwich cards between them.
"""

import json
import os
from pathlib import Path
import sys
import traceback

import unreal

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import author_echowing_hit as author
from capture_echowing_hit import CELL, write_capture


SOURCE = "/Game/PackOpeningPreview"
PROXIES = "/Game/PackOpeningBake"
FRAMES = 16
PADDING = 6
SEED = 124
TICK_RATE = 240
LAYERS = (
    ("FoilTension", "FoilTension", "SeamTension", 0.90, 201, 1.0),
    ("FoilFlash", "FoilRelease", "MouthFan", 0.94, 450, 1.65),
    ("FoilFlecks", "FoilRelease", "FoilFlecks", 0.94, 450, 1.65),
    ("CommonLight", "CommonImpact", "BacklightAndRings", 0.64, 435, 1.65),
    ("CommonSparks", "CommonImpact", "EdgeSparks", 0.64, 435, 1.65),
    ("RareLight", "RareImpact", "BacklightAndRings", 0.86, 435, 1.65),
    ("RareSparks", "RareImpact", "EdgeSparks", 0.86, 435, 1.65),
    ("LegendaryLight", "LegendaryImpact", "BacklightAndRings", 1.12, 435, 1.65),
    ("LegendarySparks", "LegendaryImpact", "EdgeSparks", 1.12, 435, 1.65),
)


def isolate(name, source_name, layer, duration, size):
    path = f"{PROXIES}/NS_{name}"
    material = unreal.EditorAssetLibrary.load_asset(f"{SOURCE}/M_{source_name}_{layer}")
    if not material or not unreal.EditorAssetLibrary.does_asset_exist(f"{SOURCE}/NS_{source_name}"):
        raise RuntimeError(f"Missing approved Niagara source or material for {name}")
    if not unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.AssetToolsHelpers.get_asset_tools().create_asset(
            "NS_" + name, PROXIES, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew()
        )
        author.call("AddEmitter", system=author.asset_ref(path), emitterName=layer,
                    templateEmitter=author.asset_ref("/Niagara/DefaultAssets/Templates/Emitters/SimpleSpriteBurst"))
    emitter = {"system": author.asset_ref(path), "emitterName": layer}
    author.set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Count", 1)
    author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Lifetime", duration)
    author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Uniform Sprite Size", size)
    props = json.dumps({"Material": {"refPath": material.get_path_name()}})
    author.call("SetRendererData", renderer=dict(emitter, rendererIndex=0), rendererData={"propertyValues": props})
    system = unreal.EditorAssetLibrary.load_asset(path)
    system.set_editor_property("determinism", True)
    system.set_editor_property("random_seed", SEED)
    unreal.EditorAssetLibrary.save_loaded_asset(system, False)
    return system


def capture(world, actors, output, name, source, layer, duration, size, curve):
    system = isolate(name, source, layer, duration, size)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, unreal.Vector(0, 0, 20000), transient=True)
    camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-750, 0, 20000), transient=True)
    try:
        comp = actor.get_component_by_class(unreal.NiagaraComponent)
        comp.set_force_solo(True)
        comp.set_asset(system)
        comp.set_age_update_mode(unreal.NiagaraAgeUpdateMode.TICK_DELTA_TIME)
        comp.activate(True)
        comp.set_paused(True)
        view = camera.get_component_by_class(unreal.SceneCaptureComponent2D)
        for flag in ("capture_every_frame", "capture_on_movement"):
            view.set_editor_property(flag, False)
        view.set_editor_property("projection_type", unreal.CameraProjectionMode.ORTHOGRAPHIC)
        view.set_editor_property("ortho_width", float(size * CELL / (CELL - PADDING)))
        view.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_SCENE_COLOR_HDR)
        view.set_editor_property("primitive_render_mode", unreal.SceneCapturePrimitiveRenderMode.PRM_USE_SHOW_ONLY_LIST)
        view.show_only_actor_components(actor)
        target = unreal.RenderingLibrary.create_render_target2d(
            world, CELL, CELL, unreal.TextureRenderTargetFormat.RTF_RGBA16F
        )
        view.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(10):
            yield
        directory = output / name
        directory.mkdir(exist_ok=True)
        counts = []
        prior = 0.0
        for index in range(FRAMES):
            age = max(0.004, duration * (index / FRAMES) ** curve)
            delta = age - prior
            steps = max(1, round(delta * TICK_RATE))
            comp.set_paused(False)
            comp.advance_simulation(steps, delta / steps)
            comp.set_paused(True)
            for _ in range(3):
                yield
            view.capture_scene()
            yield
            counts.append(write_capture(world, target, directory / f"frame_{index:02}.png"))
            prior = age
        if max(counts) < 32:
            raise RuntimeError(f"{name} has no visible Niagara output: {counts}")
        return {"source": f"{SOURCE}/NS_{source}", "emitter": layer, "duration": duration, "curve": curve,
                "cell": CELL, "grid": 4, "seed": SEED, "size": size, "padding": PADDING, "visiblePixels": counts}
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def bake(output):
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    unreal.EditorAssetLibrary.make_directory(PROXIES)
    results = {}
    for spec in LAYERS:
        name = spec[0]
        results[name] = yield from capture(world, actors, output, *spec)
        (output / "capture.json").write_text(json.dumps(results, indent=2) + "\n")
        unreal.log(f"PACK_BAKE_READY {name}")
    (output / "complete.txt").write_text(f"{len(results)} approved Niagara layers\n")


def start():
    output = Path(os.environ["PACK_OPENING_TAKE"])
    output.mkdir(parents=True, exist_ok=True)
    sequence = bake(output)

    def tick(_delta):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            error = traceback.format_exc()
            (output / "error.txt").write_text(error)
            unreal.log_error(error)
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


if __name__ == "__main__":
    start()
