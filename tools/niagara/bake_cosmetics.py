"""Author the cosmetic Niagara systems and capture their frames in Unreal Editor 5.8.

Run UnrealEditor on a dedicated project (D:\\Roblox\\SuperheroPets\\vfx\\unreal\\Cosmetics) with
-ExecutePythonScript and COSMETIC_TAKE set to a fresh D-drive directory. COSMETIC_ONLY optionally limits the
take to comma-separated spec names (for example "aura:A01,trail:T03"). COSMETIC_QUIT=1 closes the editor when
the take finishes. tools/niagara/pack_cosmetics.py turns the frames into Roblox sheets and card art.

Auras, rings, shared elements and trail strips are multi-emitter particle simulations built by
tools/niagara/cosmetic_niagara.py under /Game/CosmeticVFX/<Aura|Trail|Shared>/NS_<Name>; each OneShot element is
captured as 64 frames over its life (8x8 flipbook) and each strip as one steady-state frame. Tonic bottles stay
one-particle sprites drawn by tools/niagara/cosmetic_shaders.py.
"""

import json
import os
from pathlib import Path
import struct
import sys
import traceback
import zlib

import unreal


sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parent
REPO = TOOLS.parents[1]
sys.path.insert(0, str(TOOLS))
import author_echowing_hit as author
import cosmetic_niagara as layers
import cosmetic_shaders as looks


def read_catalog():
    """Item ids and colours from src/shared/Progression.luau (the single source of truth)."""
    import re

    text = (REPO / "src" / "shared" / "Progression.luau").read_text(encoding="utf-8")
    rows = {}
    for match in re.finditer(r'\{ id = "([A-Z]\d\d|luck|power|health)", name = "([^"]+)".*?colors = \{ hex\("([0-9A-F]{6})"\), hex\("([0-9A-F]{6})"\) \}', text):
        rows[match.group(1)] = {"name": match.group(2), "light": match.group(3), "deep": match.group(4)}
    return rows


def specs():
    catalog = read_catalog()
    out = layers.elements(catalog)
    for item_id, row in catalog.items():
        if item_id[0] not in "AT":
            out.append({"name": f"potion:{item_id}", "group": "Potion", "system": f"Tonic_{item_id}", "lifetime": 1.0,
                        "cell": 512, "ages": [0.35], "shader": looks.potion(row["light"], row["deep"]), "out": f"potion/{item_id}"})
    only = os.environ.get("COSMETIC_ONLY", "")
    if only:
        chosen = set(only.split(","))
        out = [spec for spec in out if spec["name"] in chosen]
    return out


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


def author_system(spec):
    author.FOLDER = "/Game/CosmeticVFX/" + spec["group"]
    author.SYSTEM_NAME = "NS_" + spec["system"]
    author.MATERIAL_NAME = "M_" + spec["system"]
    author.EMITTER = spec["system"]
    author.MATERIAL_DESCRIPTION = spec["name"]
    author.CONTACT_SHADER = spec["shader"]
    unreal.EditorAssetLibrary.make_directory(author.FOLDER)
    look = author.material()
    path = f"{author.FOLDER}/{author.SYSTEM_NAME}"
    system = author.asset_ref(path)
    emitter = {"system": system, "emitterName": author.EMITTER}
    if not unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.AssetToolsHelpers.get_asset_tools().create_asset(
            author.SYSTEM_NAME, author.FOLDER, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew()
        )
        author.call("AddEmitter", **emitter, templateEmitter=author.asset_ref("/Niagara/DefaultAssets/Templates/Emitters/SimpleSpriteBurst"))
    author.set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Count", 1)
    author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Lifetime", spec["lifetime"])
    author.set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Uniform Sprite Size", 100.0)
    renderer = dict(emitter, rendererIndex=0)
    author.call("SetRendererData", renderer=renderer, rendererData={"propertyValues": json.dumps({"Material": {"refPath": look.get_path_name()}})})
    instance = unreal.EditorAssetLibrary.load_asset(path)
    instance.set_editor_property("determinism", True)
    instance.set_editor_property("random_seed", 7)
    unreal.EditorAssetLibrary.save_loaded_asset(instance, False)
    return path


def capture(world, actors, spec, path, root):
    system = unreal.EditorAssetLibrary.load_asset(path)
    center = unreal.Vector(0, 0, 20000)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, center, transient=True)
    camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-160, 0, 20000), transient=True)
    output = root / spec["out"]
    output.mkdir(parents=True, exist_ok=True)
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
        size = spec["cell"]
        target = unreal.RenderingLibrary.create_render_target2d(world, size, size, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
        view.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(6):
            yield
        prior = 0.0
        tick = 1 / 240
        for index, fraction in enumerate(spec["ages"]):
            age = max(0.002, fraction * spec["lifetime"])
            steps = max(1, round((age - prior) / tick))
            component.set_paused(False)
            component.advance_simulation(steps, (age - prior) / steps)
            component.set_paused(True)
            prior = age
            for _ in range(4):
                yield
            view.capture_scene()
            yield
            counts.append(write_capture(world, target, size, output / f"frame_{index:02}.png"))
        if max(counts) < 64:
            raise RuntimeError(f"{spec['name']} has no visible output: {counts}")
        if min(counts) >= size * size:
            # A fully opaque frame is the engine's default material: the cosmetic shader failed to compile.
            raise RuntimeError(f"{spec['name']} rendered the default material; check the shader compile log")
        return counts
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def capture_element(world, actors, element, path, root):
    """Capture a multi-emitter element at each absolute age from the view in element["view"]."""
    system = unreal.EditorAssetLibrary.load_asset(path)
    view_spec = element["view"]
    width, height = view_spec["size"]
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, unreal.Vector(0, 0, 20000), transient=True)
    if view_spec["mode"] == "top":
        camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(0, 0, 21000),
                                               unreal.Rotator(roll=0.0, pitch=-90.0, yaw=0.0), transient=True)
    else:
        camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-1000, 0, 20000), transient=True)
    output = root / element["out"]
    output.mkdir(parents=True, exist_ok=True)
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
        view.set_editor_property("ortho_width", view_spec["width"])
        view.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_SCENE_COLOR_HDR)
        view.set_editor_property("primitive_render_mode", unreal.SceneCapturePrimitiveRenderMode.PRM_USE_SHOW_ONLY_LIST)
        view.show_only_actor_components(actor)
        target = unreal.RenderingLibrary.create_render_target2d(world, width, height, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
        view.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(6):
            yield
        prior = 0.0
        tick = 1 / 240
        for index, age in enumerate(element["ages"]):
            age = max(0.002, age)
            steps = max(1, round((age - prior) / tick))
            component.set_paused(False)
            component.advance_simulation(steps, (age - prior) / steps)
            component.set_paused(True)
            prior = age
            for _ in range(3):
                yield
            view.capture_scene()
            yield
            counts.append(write_capture_rect(world, target, width, height, output / f"frame_{index:02}.png"))
        if max(counts) < 64:
            raise RuntimeError(f"{element['name']} has no visible output: {counts[:8]}")
        if min(counts) >= width * height:
            raise RuntimeError(f"{element['name']} rendered the default material; check the shader compile log")
        return counts
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def write_capture_rect(world, target, width, height, path):
    samples = unreal.RenderingLibrary.read_render_target_raw(world, target, False)
    if samples is None or len(samples) != width * height:
        raise RuntimeError("GPU readback did not return the complete frame")
    rows = bytearray()
    visible = 0
    for index, pixel in enumerate(samples):
        if index % width == 0:
            rows.append(0)
        alpha = max(0.0, min(1.0, 1.0 - pixel.a))
        if alpha < 0.5 / 255.0:
            rows.extend((0, 0, 0, 0))
        else:
            visible += 1
            rows.extend((to_srgb(pixel.r / alpha), to_srgb(pixel.g / alpha), to_srgb(pixel.b / alpha), round(255 * alpha)))
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(PNG_MAGIC + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))
    return visible


PNG_MAGIC = bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])


def bake(root):
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "items": {}}
    for spec in specs():
        row = {"system": None, "status": "pending"}
        try:
            particle = "emitters" in spec
            row["system"] = layers.build_system(spec) if particle else author_system(spec)
            unreal.AutomationLibrary.finish_loading_before_screenshot()
            for _ in range(20):
                yield
            if particle:
                row["visible"] = yield from capture_element(world, actors, spec, row["system"], root)
                row["size"] = list(spec["view"]["size"])
                row["emitters"] = [e["name"] for e in spec["emitters"]]
                row["ages"] = spec["ages"]
            else:
                row["visible"] = yield from capture(world, actors, spec, row["system"], root)
                row["cell"] = spec["cell"]
                row["lifetime"] = spec["lifetime"]
            row["status"] = "captured"
            row["frames"] = len(spec["ages"])
            unreal.log(f"COSMETIC_CAPTURED {spec['name']}")
        except Exception:
            row["status"] = "failed"
            row["error"] = traceback.format_exc()
            unreal.log_error(f"COSMETIC_FAILED {spec['name']}: {row['error']}")
        results["items"][spec["name"]] = row
        (root / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    (root / "complete.json").write_text(json.dumps({k: v["status"] for k, v in results["items"].items()}, indent=2), encoding="utf-8")


def start():
    root = Path(os.environ["COSMETIC_TAKE"])
    root.mkdir(parents=True, exist_ok=True)
    if (root / "results.json").exists():
        raise RuntimeError(f"Choose a fresh take directory: {root}")
    sequence = bake(root)
    quit_when_complete = os.environ.get("COSMETIC_QUIT") == "1"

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


if __name__ == "__main__":
    start()
