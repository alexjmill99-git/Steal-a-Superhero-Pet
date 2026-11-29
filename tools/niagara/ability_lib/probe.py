"""One-off probe of the Niagara Toolset surface in Unreal 5.8 for the ability libraries.

Run: UnrealEditor.exe <SuperheroPetVFX.uproject> -ExecutePythonScript=<this file> with ABILITY_PROBE=<dir>.
Writes <dir>/probe.json and quits. Creates only /Game/AbilityLib/_Probe/.
"""

import json
import os
import time
import traceback
from pathlib import Path

import unreal

OUT = Path(os.environ["ABILITY_PROBE"])
TOOLSET = "NiagaraToolsets.NiagaraToolset_System"
FOLDER = "/Game/AbilityLib/_Probe"
report = {}


def call(name, **arguments):
    result = unreal.ToolsetRegistry.execute_tool(TOOLSET, name, json.dumps(arguments))
    error = str(result.get_editor_property("error"))
    if error:
        raise RuntimeError(f"{name}: {error}")
    value = str(result.get_editor_property("value"))
    return json.loads(value).get("returnValue") if value else None


def ref(path):
    return {"refPath": path + "." + path.rsplit("/", 1)[-1]}


def attempt(key, fn):
    try:
        report[key] = fn()
    except Exception:
        report[key] = {"error": traceback.format_exc()[-1500:]}


def save():
    (OUT / "probe.json").write_text(json.dumps(report, indent=1, default=str), encoding="utf-8")


def steps():
    unreal.EditorAssetLibrary.make_directory(FOLDER)
    name = "NS_Probe"
    path = f"{FOLDER}/{name}"
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)
    unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, FOLDER, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew())
    system = ref(path)
    attempt("add_fountain", lambda: call("AddEmitter", system=system, templateEmitter=ref("/Niagara/DefaultAssets/Templates/Emitters/Fountain"), emitterName="A"))
    e = {"system": system, "emitterName": "A"}
    attempt("emitter_summary", lambda: call("GetEmitterSummary", emitterRef=e))
    attempt("emitter_data", lambda: json.loads(call("GetEmitterData", emitterRef=e)["propertyValues"]))
    data = report["emitter_data"] if isinstance(report.get("emitter_data"), dict) and "error" not in report["emitter_data"] else {}
    def gpu():
        d = dict(data)
        d["SimTarget"] = "GPUComputeSim"
        d["CalculateBoundsMode"] = "Fixed"
        call("SetEmitterData", emitter=e, emitterData={"propertyValues": json.dumps(d)})
        return call("GetEmitterSummary", emitterRef=e)
    attempt("set_gpu", gpu)
    attempt("emitter_data_after", lambda: {k: v for k, v in json.loads(call("GetEmitterData", emitterRef=e)["propertyValues"]).items() if k in ("SimTarget", "CalculateBoundsMode", "FixedBounds", "bDeterminism", "RandomSeed", "bLocalSpace")})
    attempt("topology", lambda: call("GetEmitterTopology", emitterRef=e))
    for cls in ("NiagaraRibbonRendererProperties", "NiagaraMeshRendererProperties", "NiagaraSpriteRendererProperties"):
        attempt("schema_" + cls, lambda cls=cls: call("GetRendererSchema", rendererClass="/Script/Niagara." + cls))
    for variant in ("/Script/Niagara.NiagaraRibbonRendererProperties", {"refPath": "/Script/Niagara.NiagaraRibbonRendererProperties"}):
        key = "add_ribbon_" + ("str" if isinstance(variant, str) else "ref")
        attempt(key, lambda variant=variant: call("AddRenderer", newRendererLocation=e, rendererClass=variant))
    attempt("add_mesh", lambda: call("AddRenderer", newRendererLocation=e, rendererClass="/Script/Niagara.NiagaraMeshRendererProperties"))
    attempt("renderer1", lambda: call("GetRendererData", rendererRef=dict(e, rendererIndex=1)))
    attempt("renderer2", lambda: call("GetRendererData", rendererRef=dict(e, rendererIndex=2)))
    attempt("compile", lambda: call("GetSystemCompileState", system=system))
    yield
    # Material parameter collection
    def mpc():
        name = "MPC_AbilityPass"
        p = f"{FOLDER}/{name}"
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, FOLDER, unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
        s = unreal.CollectionScalarParameter()
        s.set_editor_property("parameter_name", "Pass")
        s.set_editor_property("default_value", 3.0)
        asset.set_editor_property("scalar_parameters", [s])
        unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
        return asset.get_path_name()
    attempt("mpc", mpc)
    # OBJ import
    def import_obj():
        obj = OUT / "SM_StudBrick.obj"
        if not obj.exists():
            return "no obj"
        task = unreal.AssetImportTask()
        task.set_editor_property("filename", str(obj))
        task.set_editor_property("destination_path", FOLDER)
        task.set_editor_property("automated", True)
        task.set_editor_property("save", True)
        task.set_editor_property("replace_existing", True)
        unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
        return [str(x) for x in task.get_editor_property("imported_object_paths")]
    attempt("import_obj", import_obj)
    # Readback timing
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    target = unreal.RenderingLibrary.create_render_target2d(world, 256, 256, unreal.TextureRenderTargetFormat.RTF_RGBA16F)
    t0 = time.time()
    samples = unreal.RenderingLibrary.read_render_target_raw(world, target, False)
    t1 = time.time()
    acc = 0.0
    for p in samples:
        acc += p.a
    t2 = time.time()
    report["readback_256"] = {"read_s": t1 - t0, "loop_s": t2 - t1, "n": len(samples)}
    attempt("export_rt", lambda: unreal.RenderingLibrary.export_render_target(world, target, str(OUT), "rt_export"))
    report["export_files"] = [p.name for p in OUT.iterdir()]
    report["engine"] = unreal.SystemLibrary.get_engine_version()
    report["rhi"] = unreal.SystemLibrary.get_rendering_detail_mode() if hasattr(unreal.SystemLibrary, "get_rendering_detail_mode") else None
    attempt("modules_forces", lambda: [a for a in unreal.EditorAssetLibrary.list_assets("/Niagara/Modules/Update/Forces", True, False)][:60])
    attempt("modules_mesh", lambda: [a for a in unreal.EditorAssetLibrary.list_assets("/Niagara/Modules/Update/Orientation", True, False)][:40])
    attempt("modules_spawn", lambda: [a for a in unreal.EditorAssetLibrary.list_assets("/Niagara/Modules/Spawn", True, False)][:80])
    attempt("templates", lambda: [a for a in unreal.EditorAssetLibrary.list_assets("/Niagara/DefaultAssets/Templates/Emitters", True, False)])
    save()


def start():
    OUT.mkdir(parents=True, exist_ok=True)
    seq = steps()

    def tick(_d):
        try:
            next(seq)
            return
        except StopIteration:
            pass
        except Exception:
            report["fatal"] = traceback.format_exc()
        save()
        unreal.unregister_slate_post_tick_callback(handle)
        unreal.EditorPythonScripting.set_keep_python_script_alive(False)
        unreal.SystemLibrary.quit_editor()

    unreal.EditorPythonScripting.set_keep_python_script_alive(True)
    handle = unreal.register_slate_post_tick_callback(tick)


start()
