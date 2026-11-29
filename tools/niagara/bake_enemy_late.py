"""Author and capture the zone 8-10 enemy cast Niagara Systems in Unreal Editor 5.8 (EnemyLate project).

Run UnrealEditor on the dedicated project D:\\Roblox\\SuperheroPets\\vfx\\unreal\\EnemyLate (never the shared
tools/niagara/SuperheroPetVFX.uproject while another editor holds it) with -ExecutePythonScript=<this file> and:
  ENEMY_LATE_TAKE      fresh D-drive take directory (frames land in <take>/<family>/<look>/frame_NN.png)
  ENEMY_LATE_FAMILIES  optional comma list of families (default: all 15, enemy_late_vfx.ORDER)
  ENEMY_LATE_LOOKS     optional comma list of looks (source, crest, ground, groundLane, impact)
  ENEMY_LATE_PROBE     1 also dumps the first emitter's stack topology to <take>/probe.json
  ENEMY_LATE_QUIT      1 closes the editor when the take finishes
Git Bash example:
  python -B tools/niagara/bake_enemy_late.py --clean all      # editor closed: drop the previous packages
  ENEMY_LATE_TAKE=D:/Roblox/SuperheroPets/vfx/enemy-late/take-01 ENEMY_LATE_QUIT=1 \\
    "D:/EpicGames/UE_5.8/Engine/Binaries/Win64/UnrealEditor.exe" D:/Roblox/SuperheroPets/vfx/unreal/EnemyLate/EnemyLate.uproject \\
    -ExecutePythonScript=<repo>/tools/niagara/bake_enemy_late.py -log -abslog=<take>/unreal.log -nosplash -unattended -nop4

Each look is /Game/EnemyVFX/Late/<Family>/NS_<Family><Look>: one SimpleSpriteBurst emitter per stage of
enemy_late_vfx (Spawn Count = particles, Spawn Time = stage start, Lifetime = stage length, 100 uu sprite),
each with its own material M_<Family><Look>_<Stage> (inputs UV, particle age, particle random). Capture:
orthographic width 100 uu, 256 px straight alpha, 32 frames at the cell centres, 1/240 s steps.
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
import enemy_late_vfx as vfx  # noqa: E402

PROJECT_CONTENT = Path(r"D:\Roblox\SuperheroPets\vfx\unreal\EnemyLate\Content\EnemyVFX\Late")
ROOT = "/Game/EnemyVFX/Late"
TEMPLATE = "/Niagara/DefaultAssets/Templates/Emitters/SimpleSpriteBurst"
TOOLSET = "NiagaraToolsets.NiagaraToolset_System"
CELL = 256


def cap(name):
    return name[0].upper() + name[1:]


def system_name(family, look):
    return f"NS_{cap(family)}{cap(look)}"


def selected():
    fams = [f for f in os.environ.get("ENEMY_LATE_FAMILIES", "").split(",") if f] or list(vfx.ORDER)
    looks = [x for x in os.environ.get("ENEMY_LATE_LOOKS", "").split(",") if x]
    out = []
    for family in fams:
        for look in vfx.FAMILIES[family]["looks"]:
            if not looks or look in looks:
                out.append((family, look))
    return out


def clean(names):
    """Outside Unreal, before a re-bake: delete the selected families' packages so they are created fresh."""
    fams = list(vfx.ORDER) if names in ("", "all") else names.split(",")
    removed = 0
    for family in fams:
        base = PROJECT_CONTENT / cap(family)
        if base.exists():
            for path in base.glob("*.uasset"):
                path.unlink()
                removed += 1
    print(f"removed {removed} packages for {len(fams)} families")


if __name__ == "__main__" and "--clean" in sys.argv:
    index = sys.argv.index("--clean")
    clean(sys.argv[index + 1] if len(sys.argv) > index + 1 else "all")
    sys.exit(0)

import unreal  # noqa: E402


def call(name, **arguments):
    result = unreal.ToolsetRegistry.execute_tool(TOOLSET, name, json.dumps(arguments))
    error = str(result.get_editor_property("error"))
    if error:
        raise RuntimeError(f"{name}: {error}")
    value = str(result.get_editor_property("value"))
    return json.loads(value).get("returnValue") if value else None


def asset_ref(path):
    return {"refPath": path + "." + path.rsplit("/", 1)[-1]}


def material(folder, name, description, code):
    path = f"{folder}/{name}"
    asset = unreal.EditorAssetLibrary.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if not asset:
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, folder, unreal.Material, unreal.MaterialFactoryNew())
    lib = unreal.MaterialEditingLibrary
    lib.delete_all_material_expressions(asset)
    asset.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    asset.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    asset.set_editor_property("used_with_niagara_sprites", True)
    asset.set_editor_property("two_sided", True)
    uv = lib.create_material_expression(asset, unreal.MaterialExpressionTextureCoordinate, -900, 0)
    age = lib.create_material_expression(asset, unreal.MaterialExpressionParticleRelativeTime, -900, 140)
    rnd = lib.create_material_expression(asset, unreal.MaterialExpressionParticleRandom, -900, 280)
    node = lib.create_material_expression(asset, unreal.MaterialExpressionCustom, -560, 0)
    node.set_editor_property("description", description)
    node.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT4)
    pins = []
    for pin_name in ("UV", "Age", "Rnd"):
        pin = unreal.CustomInput()
        pin.set_editor_property("input_name", pin_name)
        pins.append(pin)
    node.set_editor_property("inputs", pins)
    node.set_editor_property("code", code)
    for source, pin_name in ((uv, "UV"), (age, "Age"), (rnd, "Rnd")):
        if not lib.connect_material_expressions(source, "", node, pin_name):
            raise RuntimeError(f"{name}: could not connect {pin_name}")
    for y, channels, prop in [(0, "rgb", unreal.MaterialProperty.MP_EMISSIVE_COLOR), (140, "a", unreal.MaterialProperty.MP_OPACITY)]:
        mask = lib.create_material_expression(asset, unreal.MaterialExpressionComponentMask, -240, y)
        for c in "rgba":
            mask.set_editor_property(c, c in channels)
        if not lib.connect_material_expressions(node, "", mask, "") or not lib.connect_material_property(mask, "", prop):
            raise RuntimeError(f"{name}: could not connect {channels}")
    lib.recompile_material(asset)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset


def set_number(emitter, script, module, parameter, value):
    stack_input = dict(emitter, scriptName=script, moduleName=module, inputNameStack=[parameter])
    data = call("GetStackInputData", stackInputRef=stack_input)
    data["value"]["value"] = value
    call("SetStackInputData", stackInputRef=stack_input, inputData=data)
    readback = call("GetStackInputData", stackInputRef=stack_input)
    if abs(readback["value"]["value"] - value) > 0.00001:
        raise RuntimeError(f"Niagara did not retain {module}.{parameter} = {value}")


def author_look(family, look, probe=None):
    """Create the look's Niagara System with one emitter per stage. Returns the system path."""
    folder = f"{ROOT}/{cap(family)}"
    name = system_name(family, look)
    path = f"{folder}/{name}"
    unreal.EditorAssetLibrary.make_directory(folder)
    stages = vfx.FAMILIES[family]["looks"][look]
    dur = vfx.duration(look)
    materials = [material(folder, f"M_{cap(family)}{cap(look)}_{s['name']}", f"{family} {look} {s['name']}", s["code"]) for s in stages]
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        if not unreal.EditorAssetLibrary.delete_asset(path):
            raise RuntimeError(f"{path} exists and could not be deleted; run --clean with the editor closed")
    unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, folder, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew())
    system = asset_ref(path)
    for index, (stage, mat) in enumerate(zip(stages, materials)):
        emitter = {"system": system, "emitterName": stage["name"]}
        call("AddEmitter", **emitter, templateEmitter=asset_ref(TEMPLATE))
        if probe is not None and index == 0:
            for tool in ("GetEmitterTopology", "GetEmitterSummary"):
                try:
                    probe[tool] = call(tool, emitterRef=emitter)
                except Exception as error:  # the probe is diagnostic only
                    probe[tool] = f"error: {error}"
        try:
            set_number(emitter, "EmitterUpdateScript", "EmitterState", "Loop Duration", round(dur + 5.0, 3))
        except Exception as error:
            unreal.log_warning(f"ENEMY_LATE_LOOP {name}/{stage['name']}: {error}")
        set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Count", stage["count"])
        set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Time", stage["t0"])
        set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Lifetime", round(stage["t1"] - stage["t0"], 4))
        set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Uniform Sprite Size", 100.0)
        renderer = dict(emitter, rendererIndex=0)
        call("SetRendererData", renderer=renderer, rendererData={"propertyValues": json.dumps({"Material": {"refPath": mat.get_path_name()}})})
        assigned = json.loads(call("GetRendererData", rendererRef=renderer)["propertyValues"])
        if mat.get_name() not in str(assigned["Material"]):
            raise RuntimeError(f"{name}/{stage['name']} renderer did not keep its material")
    state = call("GetSystemCompileState", system=system) or {}
    if isinstance(state, dict) and state.get("bHasErrors"):
        raise RuntimeError(f"{name} failed to compile: {json.dumps(state)[:600]}")
    instance = unreal.EditorAssetLibrary.load_asset(path)
    instance.set_editor_property("determinism", True)
    instance.set_editor_property("random_seed", 23 + vfx.ORDER.index(family) * 7)
    unreal.EditorAssetLibrary.save_loaded_asset(instance, False)
    return path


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


def ages(look):
    dur = vfx.duration(look)
    return [(i + 0.5) / vfx.FRAMES * dur for i in range(vfx.FRAMES)]


def capture(world, actors, look, path, dest):
    system = unreal.EditorAssetLibrary.load_asset(path)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, unreal.Vector(0, 0, 20000), transient=True)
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
        for index, age in enumerate(ages(look)):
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
            raise RuntimeError(f"{path} has no visible output: {counts}")
        if min(counts) >= CELL * CELL:
            raise RuntimeError(f"{path} rendered an opaque default material; check the shader compile log")
        return counts
    finally:
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def bake(take):
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "frames": vfx.FRAMES, "durations": vfx.DURATION, "items": {}}

    def save():
        (take / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")

    probe = {} if os.environ.get("ENEMY_LATE_PROBE") == "1" else None
    jobs = []
    for family, look in selected():
        key = f"{family}/{look}"
        stages = vfx.FAMILIES[family]["looks"][look]
        item = {"system": None, "status": "pending", "stages": [[s["name"], s["t0"], s["t1"], s["count"]] for s in stages],
                "duration": vfx.duration(look)}
        results["items"][key] = item
        try:
            item["system"] = author_look(family, look, probe if probe is not None and not probe else None)
            item["status"] = "authored"
            jobs.append((family, look, item))
            unreal.log(f"ENEMY_LATE_AUTHORED {key}")
        except Exception:
            item["status"] = "failed"
            item["error"] = traceback.format_exc()
            unreal.log_error(f"ENEMY_LATE_FAILED {key}: {item['error']}")
        if probe:
            (take / "probe.json").write_text(json.dumps(probe, indent=1), encoding="utf-8")
        save()
        yield
    # Let every material compile before the first capture.
    unreal.AutomationLibrary.finish_loading_before_screenshot()
    for _ in range(90):
        yield
    unreal.AutomationLibrary.finish_loading_before_screenshot()
    for family, look, item in jobs:
        key = f"{family}/{look}"
        try:
            dest = take / family / look
            item["visible"] = yield from capture(world, actors, look, item["system"], dest)
            item["frames_dir"] = str(dest)
            item["status"] = "captured"
            unreal.log(f"ENEMY_LATE_CAPTURED {key}")
        except Exception:
            item["status"] = "failed"
            item["error"] = traceback.format_exc()
            unreal.log_error(f"ENEMY_LATE_FAILED {key}: {item['error']}")
        save()
    (take / "complete.json").write_text(json.dumps({k: v["status"] for k, v in results["items"].items()}, indent=2), encoding="utf-8")


def start():
    take = Path(os.environ["ENEMY_LATE_TAKE"])
    take.mkdir(parents=True, exist_ok=True)
    if (take / "results.json").exists():
        raise RuntimeError(f"Choose a fresh take directory: {take}")
    sequence = bake(take)
    quit_when_complete = os.environ.get("ENEMY_LATE_QUIT") == "1"

    def tick(_delta):
        if sequence.gi_running:
            return
        try:
            next(sequence)
            return
        except StopIteration:
            pass
        except Exception:
            (take / "error.txt").write_text(traceback.format_exc(), encoding="utf-8")
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
        if quit_when_complete:
            unreal.SystemLibrary.quit_editor()

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


if __name__ == "__main__":
    start()
