"""S13 COPY of tools/niagara/ability_lib/bake_ability_lib.py (package 4) for the Haildrum species hero systems.

Changes from the original: PROJECT_CONTENT points at the Ability-S13 project copy and --clean may only touch
Content/AbilityLib/Species/S13; the only library is haildrum_lib (results key "S13/<Effect>", frames in
<take>/S13/<Effect>/<pass>/); systems are built under /Game/AbilityLib/Species/S13/NS_<Effect>; the run aborts unless
the open project is the Ability-S13 copy; the brick meshes are not re-imported (ability_niagara.py S13 copy).
Launch (Git Bash):
  ABILITY_TAKE=D:/Roblox/SuperheroPets/ability/S13/niagara/takes/t01 ABILITY_QUIT=1 \\
    "D:/EpicGames/UE_5.8/Engine/Binaries/Win64/UnrealEditor.exe" \\
    D:/Roblox/SuperheroPets/vfx/unreal/Ability-S13/SuperheroPetVFX.uproject \\
    -ExecutePythonScript=D:/Roblox/SuperheroPets/ability/S13/niagara/bake_s13.py \\
    -log -abslog=<take>/unreal.log -nosplash -unattended -nop4 -RenderOffscreen
Clean (editor closed): python -B bake_s13.py --clean S13

Original notes follow.
Author the ability effect library Niagara Systems and capture split emissive / dark / core passes (UE 5.8).

Run on D:\\Roblox\\SuperheroPets\\vfx\\unreal\\SuperheroPetVFX (one editor at a time) with:
  ABILITY_TAKE   fresh D-drive take directory; frames land in <take>/<Library>/<Effect>/<pass>/frame_NNN.png
  ABILITY_ONLY   optional comma list such as "Impact/ImpactFlash,Energy" (library or library/effect)
  ABILITY_SS     supersampling factor for the capture (default 2; the packer downsamples to the cell size)
  ABILITY_QUIT   1 closes the editor when the take finishes
Before a launch that re-authors systems, run (editor closed):
  python -B tools/niagara/ability_lib/bake_ability_lib.py --clean Impact,Energy
Git Bash example:
  ABILITY_TAKE=D:/Roblox/SuperheroPets/ability/p4-niagara/takes/t01 ABILITY_QUIT=1 \\
    "D:/EpicGames/UE_5.8/Engine/Binaries/Win64/UnrealEditor.exe" \\
    D:/Roblox/SuperheroPets/vfx/unreal/SuperheroPetVFX/SuperheroPetVFX.uproject \\
    -ExecutePythonScript=<repo>/tools/niagara/ability_lib/bake_ability_lib.py \\
    -log -abslog=<take>/unreal.log -nosplash -unattended -nop4 -RenderOffscreen

Capture: orthographic, width 200 uu, a transient directional light (pitch -50, yaw 30, 3.14 lux) for the lit
smoke and brick meshes, SCS_SceneColorHDR premultiplied readback converted to straight-alpha sRGB PNG, frames
sampled at cell centres ((i + 0.5) / N of the duration) with 1/240 s simulation steps. Each frame is drawn once
per pass by switching MPC_AbilityPass.Pass on the paused simulation, so the passes register exactly.
"""

import json
import os
import shutil
import struct
import sys
import traceback
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT_DIR = Path(r"D:/Roblox/SuperheroPets/vfx/unreal/Ability-S13")
PROJECT_CONTENT = PROJECT_DIR / "Content" / "AbilityLib"
SPECIES_CONTENT = PROJECT_CONTENT / "Species" / "S13"
LIBRARIES = {"S13": "haildrum_lib"}
FOLDERS = {"S13": "Species/S13"}  # /Game/AbilityLib/<folder>/NS_<Effect>
CELLS = {"hero": 256, "volume": 128}
VIEW_WIDTH = 200.0
TICK = 1.0 / 240.0


def clean(names):
    for name in names:
        if name != "S13":
            raise SystemExit("S13 bake: --clean may only touch Content/AbilityLib/Species/S13")
        folder = SPECIES_CONTENT
        if folder.exists():
            # Keep the imported brick meshes; systems are re-authored from the recipes every take.
            for item in folder.iterdir():
                if item.name == "Meshes":
                    continue
                if item.is_dir():
                    shutil.rmtree(item)
                else:
                    item.unlink()
            print("cleaned", folder)


if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[1] == "--clean":
    clean(sys.argv[2].split(","))
    sys.exit(0)

import unreal  # noqa: E402

sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
import ability_niagara as an  # noqa: E402
import brick_meshes  # noqa: E402


def recipes():
    import importlib
    only = [x for x in os.environ.get("ABILITY_ONLY", "").split(",") if x]
    out = []
    for library, module_name in LIBRARIES.items():
        try:
            module = importlib.import_module(module_name)
        except ImportError:
            continue
        for effect in getattr(module, "ORDER", list(module.RECIPES)):
            key = f"{library}/{effect}"
            if only and library not in only and key not in only:
                continue
            out.append((library, effect, module.RECIPES[effect]))
    return out


def chunk(name, content):
    return struct.pack(">I", len(content)) + name + content + struct.pack(">I", zlib.crc32(name + content))


def to_srgb(value):
    value = max(0.0, min(value, 1.0))
    return round(255 * (12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055))


SRGB = [to_srgb(i / 4095.0) for i in range(4096)]


def write_png(world, target, width, height, path):
    samples = unreal.RenderingLibrary.read_render_target_raw(world, target, False)
    if samples is None or len(samples) != width * height:
        raise RuntimeError("GPU readback did not return the complete frame")
    rows = bytearray()
    visible = 0
    peak = 0.0
    lut = SRGB
    for index, pixel in enumerate(samples):
        if index % width == 0:
            rows.append(0)
        alpha = 1.0 - pixel.a
        if alpha < 0.5 / 255.0:
            rows.extend(b"\0\0\0\0")
            continue
        if alpha > 1.0:
            alpha = 1.0
        visible += 1
        inv = 4095.0 / alpha
        r, g, b = pixel.r * inv, pixel.g * inv, pixel.b * inv
        lum = (pixel.r + pixel.g + pixel.b) / 3.0
        if lum > peak:
            peak = lum
        rows.extend((lut[min(int(r), 4095)] if r > 0 else 0, lut[min(int(g), 4095)] if g > 0 else 0,
                     lut[min(int(b), 4095)] if b > 0 else 0, round(255 * alpha)))
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(rows), 6)) + chunk(b"IEND", b""))
    return visible, peak


def frame_ages(recipe):
    n, d = recipe["frames"], recipe["duration"]
    if recipe.get("loop"):
        start = recipe.get("loop_start", 0.0)
        return [start + i / n * recipe["loop"] for i in range(n)]
    if recipe.get("ages"):
        return list(recipe["ages"])
    return [(i + 0.5) / n * d for i in range(n)]


def capture(world, actors, mpc, recipe, path, out_dir, ss):
    system = unreal.EditorAssetLibrary.load_asset(path)
    view = recipe["view"]
    if recipe["layout"] == "strip":
        width, height = recipe["strip"][0] * ss, recipe["strip"][1] * ss
        ortho = recipe.get("view_width", 400.0)
    else:
        width = height = CELLS[recipe["layout"]] * ss
        ortho = recipe.get("view_width", VIEW_WIDTH)
    center = unreal.Vector(0, 0, 20000)
    actor = actors.spawn_actor_from_class(unreal.NiagaraActor, center, transient=True)
    if view == "top":
        camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(0, 0, 21000),
                                               unreal.Rotator(roll=0.0, pitch=-90.0, yaw=0.0), transient=True)
    else:
        # S13: optional recipe "frame_offset" (dy, dz) in uu moves the side camera (framing only; the system is unchanged).
        dy, dz = recipe.get("frame_offset", (0.0, 0.0))
        camera = actors.spawn_actor_from_class(unreal.SceneCapture2D, unreal.Vector(-1000, dy, 20000 + dz), transient=True)
    light = actors.spawn_actor_from_class(unreal.DirectionalLight, unreal.Vector(0, 0, 20400),
                                          unreal.Rotator(roll=0.0, pitch=-50.0, yaw=30.0), transient=True)
    counts = {p: [] for p in recipe["passes"] + ["beauty"]}
    peaks = {p: [] for p in counts}
    try:
        lc = light.get_component_by_class(unreal.DirectionalLightComponent)
        lc.set_editor_property("intensity", recipe.get("light", 3.14))
        lc.set_editor_property("cast_shadows", False)
        component = actor.get_component_by_class(unreal.NiagaraComponent)
        component.set_force_solo(True)
        component.set_asset(system)
        component.set_age_update_mode(unreal.NiagaraAgeUpdateMode.TICK_DELTA_TIME)
        component.activate(True)
        component.set_paused(True)
        cap = camera.get_component_by_class(unreal.SceneCaptureComponent2D)
        cap.set_editor_property("capture_every_frame", False)
        cap.set_editor_property("capture_on_movement", False)
        cap.set_editor_property("projection_type", unreal.CameraProjectionMode.ORTHOGRAPHIC)
        cap.set_editor_property("ortho_width", ortho)
        cap.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_SCENE_COLOR_HDR)
        cap.set_editor_property("primitive_render_mode", unreal.SceneCapturePrimitiveRenderMode.PRM_USE_SHOW_ONLY_LIST)
        cap.show_only_actor_components(actor)
        target = unreal.RenderingLibrary.create_render_target2d(world, width, height, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
        cap.set_editor_property("texture_target", target)
        unreal.AutomationLibrary.finish_loading_before_screenshot()
        for _ in range(8):
            yield
        for p in counts:
            (out_dir / p).mkdir(parents=True, exist_ok=True)
        prior = 0.0
        for index, age in enumerate(frame_ages(recipe)):
            age = max(0.002, age)
            steps = max(1, round((age - prior) / TICK))
            component.set_paused(False)
            component.advance_simulation(steps, (age - prior) / steps)
            component.set_paused(True)
            prior = age
            for _ in range(3):
                yield
            for p in counts:
                unreal.MaterialLibrary.set_scalar_parameter_value(world, mpc, "Pass", float(an.PASSES[p]))
                yield
                cap.capture_scene()
                yield
                visible, peak = write_png(world, target, width, height, out_dir / p / f"frame_{index:03}.png")
                counts[p].append(visible)
                peaks[p].append(round(peak, 4))
        unreal.MaterialLibrary.set_scalar_parameter_value(world, mpc, "Pass", 3.0)
        if max(counts["beauty"]) < 64:
            raise RuntimeError(f"no visible output: {counts['beauty'][:8]}")
        if min(counts["beauty"]) >= width * height:
            raise RuntimeError("a fully opaque frame: a material failed to compile (default material)")
        return {"visible": counts, "peak": peaks, "size": [width, height], "ortho": ortho}
    finally:
        actors.destroy_actor(light)
        actors.destroy_actor(camera)
        actors.destroy_actor(actor)


def emitter_rows(recipe):
    rows = []
    for spec in recipe["emitters"]:
        rows.append({"name": spec["name"], "pass": spec["pass"], "render": spec.get("render", "sprite"),
                     "sim": "GPU" if spec.get("gpu") and spec.get("render", "sprite") != "ribbon" else "CPU",
                     "material": spec.get("shape") if spec.get("render") != "mesh" else "brick",
                     "lit": bool(spec.get("lit")) or spec.get("render") == "mesh", "mesh": spec.get("mesh")})
    return rows


def bake(root):
    project = Path(unreal.Paths.convert_relative_path_to_full(unreal.Paths.get_project_file_path())).resolve()
    if project.parent != PROJECT_DIR.resolve():
        raise RuntimeError(f"S13 bake must run on the Ability-S13 copy, not {project}")
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    unreal.SystemLibrary.execute_console_command(world, "t.IdleWhenNotForeground 0")
    ss = int(os.environ.get("ABILITY_SS", "2"))
    mpc = an.mpc()
    obj_dir = root / "_meshes"
    brick_meshes.main(obj_dir)
    meshes = an.import_meshes(obj_dir)
    for _ in range(30):
        yield
    results = {"engine": unreal.SystemLibrary.get_engine_version(), "version": an.VERSION, "ss": ss,
               "tick": TICK, "systems": {}}
    for library, effect, recipe in recipes():
        key = f"{library}/{effect}"
        # Recipes author pivots in the +-100 uu frame; a wider view_width (to keep fast debris inside the cell)
        # shrinks the content toward the centre, so the pivot moves with it. The manifest scales studs to match.
        width = recipe.get("view_width", VIEW_WIDTH) if recipe["layout"] != "strip" else VIEW_WIDTH
        pivot = recipe.get("pivot")
        if pivot and recipe["layout"] != "strip":
            # S13: pivot authored in the +-100 uu frame -> uu -> UV of the (possibly offset) camera frame.
            dy, dz = recipe.get("frame_offset", (0.0, 0.0)) if recipe["view"] != "top" else (0.0, 0.0)
            y_uu, z_uu = (pivot[0] - 0.5) * VIEW_WIDTH, (0.5 - pivot[1]) * VIEW_WIDTH
            pivot = (round(0.5 + (y_uu - dy) / width, 4), round(0.5 - (z_uu - dz) / width, 4))
        row = {"status": "pending", "seed": recipe["seed"], "duration": recipe["duration"], "layout": recipe["layout"],
               "frames": recipe["frames"], "view": recipe["view"], "pivot": pivot, "view_width": width,
               "passes": recipe["passes"], "loop": recipe.get("loop"), "use": recipe.get("use"),
               "frame_offset": recipe.get("frame_offset"),
               "emitters": emitter_rows(recipe)}
        try:
            row["system"], row["compile"] = an.build_system(FOLDERS.get(library, library), effect, recipe, meshes)
            unreal.AutomationLibrary.finish_loading_before_screenshot()
            for _ in range(40):
                yield
            row["capture"] = yield from capture(world, actors, mpc, recipe, row["system"], root / library / effect, ss)
            row["ages"] = [round(a, 5) for a in frame_ages(recipe)]
            row["status"] = "captured"
            unreal.log(f"ABILITY_CAPTURED {key}")
        except Exception:
            row["status"] = "failed"
            row["error"] = traceback.format_exc()
            unreal.log_error(f"ABILITY_FAILED {key}: {row['error']}")
        results["systems"][key] = row
        (root / "results.json").write_text(json.dumps(results, indent=1), encoding="utf-8")
    results["new_materials"] = list(an.NEW_MATERIALS)
    (root / "results.json").write_text(json.dumps(results, indent=1), encoding="utf-8")
    (root / "complete.json").write_text(json.dumps({k: v["status"] for k, v in results["systems"].items()}, indent=1),
                                        encoding="utf-8")


def start():
    root = Path(os.environ["ABILITY_TAKE"])
    root.mkdir(parents=True, exist_ok=True)
    if (root / "results.json").exists():
        raise RuntimeError(f"Choose a fresh take directory: {root}")
    sequence = bake(root)
    quit_when_complete = os.environ.get("ABILITY_QUIT") == "1"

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
