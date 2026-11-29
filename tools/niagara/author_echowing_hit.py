"""Author Echowing's contact sprite in Unreal Editor 5.8 with Niagara Toolsets."""

import json
import unreal


FOLDER = "/Game/PetVFX/Echowing"
SYSTEM_NAME = "NS_EchowingHitBurst"
MATERIAL_NAME = "M_EchowingSonarContact"
EMITTER = "SonarContact"
TOOLSET = "NiagaraToolsets.NiagaraToolset_System"
MATERIAL_DESCRIPTION = "Echowing sonar contact"

# The renderer uses the particle's simulated age. The glint leads the open
# wavefront, then the two arcs separate and the pointed fragments travel out.
CONTACT_SHADER = """
float2 p = (UV - 0.5) * 2.0;
float t = saturate(Age);
float radius = length(p);
float angle = atan2(p.y, p.x);
float spread = 1.0 - pow(1.0 - t, 2.0);
float rimRadius = 0.09 + 0.62 * spread;
float rimWidth = lerp(0.060, 0.016, t);
float rim = 1.0 - smoothstep(rimWidth * 0.45, rimWidth, abs(radius - rimRadius));
float openings = smoothstep(-0.72, -0.48, cos(3.0 * angle + 0.8 + t * 0.35));
rim *= openings * (1.0 - smoothstep(0.46, 1.0, t));
float inner = 1.0 - smoothstep(0.007, 0.023, abs(radius - rimRadius * 0.73));
inner *= smoothstep(0.18, 0.70, cos(2.0 * angle - 0.4)) * smoothstep(0.04, 0.22, t);
inner *= 1.0 - smoothstep(0.35, 0.82, t);
float glint = abs(p.x) / (0.30 - 0.20*t) + abs(p.y) / (0.45 - 0.25*t);
float core = (1.0 - smoothstep(0.66, 1.0, glint)) * (1.0 - smoothstep(0.10, 0.49, t));
float fragments = 0.0;
for (int i = 0; i < 7; ++i)
{
    float a = 0.23 + i * 0.897598 + 0.15 * sin(i * 2.6);
    float2 direction = float2(cos(a), sin(a));
    float head = 0.12 + spread * (0.64 + 0.08 * sin(i * 1.9));
    float dx = dot(p, direction) - head;
    float dy = dot(p, float2(-direction.y, direction.x));
    float shard = abs(dx) / (0.105 - 0.055*t) + abs(dy) / (0.031 - 0.016*t);
    fragments = max(fragments, 1.0 - smoothstep(0.54, 1.0, shard));
}
fragments *= (1.0 - smoothstep(0.49, 1.0, t));
float alpha = max(max(rim, inner * 0.74), max(core, fragments));
float3 aqua = float3(0.19, 0.86, 0.79);
float3 ice = float3(0.92, 1.0, 0.97);
return float4(lerp(aqua, ice, saturate(core + fragments * 0.78 + rim * 0.2)), alpha);
"""


def asset_ref(path):
    return {"refPath": path + "." + path.rsplit("/", 1)[-1]}


def call(name, **arguments):
    result = unreal.ToolsetRegistry.execute_tool(TOOLSET, name, json.dumps(arguments))
    error = str(result.get_editor_property("error"))
    if error:
        raise RuntimeError(f"{name}: {error}")
    value = str(result.get_editor_property("value"))
    return json.loads(value).get("returnValue") if value else None


def material():
    path = f"{FOLDER}/{MATERIAL_NAME}"
    asset = unreal.EditorAssetLibrary.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if not asset:
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(
            MATERIAL_NAME, FOLDER, unreal.Material, unreal.MaterialFactoryNew()
        )
    editor = unreal.MaterialEditingLibrary
    editor.delete_all_material_expressions(asset)
    asset.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    asset.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    asset.set_editor_property("used_with_niagara_sprites", True)
    asset.set_editor_property("two_sided", True)
    uv = editor.create_material_expression(asset, unreal.MaterialExpressionTextureCoordinate, -760, 0)
    age = editor.create_material_expression(asset, unreal.MaterialExpressionParticleRelativeTime, -760, 130)
    shape = editor.create_material_expression(asset, unreal.MaterialExpressionCustom, -480, 0)
    shape.set_editor_property("description", MATERIAL_DESCRIPTION)
    shape.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT4)
    inputs = []
    for name in ("UV", "Age"):
        pin = unreal.CustomInput()
        pin.set_editor_property("input_name", name)
        inputs.append(pin)
    shape.set_editor_property("inputs", inputs)
    shape.set_editor_property("code", CONTACT_SHADER)
    if not editor.connect_material_expressions(uv, "", shape, "UV") or not editor.connect_material_expressions(age, "", shape, "Age"):
        raise RuntimeError("Could not connect the sprite UV and particle age")
    for y, channels, output in [
        (0, "rgb", unreal.MaterialProperty.MP_EMISSIVE_COLOR),
        (130, "a", unreal.MaterialProperty.MP_OPACITY),
    ]:
        mask = editor.create_material_expression(asset, unreal.MaterialExpressionComponentMask, -180, y)
        for channel in "rgba":
            mask.set_editor_property(channel, channel in channels)
        if not editor.connect_material_expressions(shape, "", mask, "") or not editor.connect_material_property(mask, "", output):
            raise RuntimeError(f"Could not connect material {channels}")
    editor.recompile_material(asset)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset


def set_number(emitter, script, module, parameter, value):
    stack_input = dict(emitter, scriptName=script, moduleName=module, inputNameStack=[parameter])
    data = call("GetStackInputData", stackInputRef=stack_input)
    data["value"]["value"] = value
    call("SetStackInputData", stackInputRef=stack_input, inputData=data)
    readback = call("GetStackInputData", stackInputRef=stack_input)
    if abs(readback["value"]["value"] - value) > 0.00001:
        raise RuntimeError(f"Niagara did not retain {parameter} = {value}")


def author():
    unreal.EditorAssetLibrary.make_directory(FOLDER)
    look = material()
    path = f"{FOLDER}/{SYSTEM_NAME}"
    system = asset_ref(path)
    emitter = {"system": system, "emitterName": EMITTER}
    if not unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.AssetToolsHelpers.get_asset_tools().create_asset(
            SYSTEM_NAME, FOLDER, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew()
        )
        call("AddEmitter", **emitter, templateEmitter=asset_ref("/Niagara/DefaultAssets/Templates/Emitters/SimpleSpriteBurst"))
    set_number(emitter, "EmitterUpdateScript", "SpawnBurst_Instantaneous", "Spawn Count", 1)
    set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Lifetime", 0.16)
    set_number(emitter, "ParticleSpawnScript", "InitializeParticle", "Uniform Sprite Size", 100.0)
    renderer = dict(emitter, rendererIndex=0)
    props = {"Material": {"refPath": look.get_path_name()}}
    call("SetRendererData", renderer=renderer, rendererData={"propertyValues": json.dumps(props)})
    assigned = json.loads(call("GetRendererData", rendererRef=renderer)["propertyValues"])
    if MATERIAL_NAME not in str(assigned["Material"]):
        raise RuntimeError("Niagara sprite renderer did not retain the contact material")
    instance = unreal.EditorAssetLibrary.load_asset(path)
    instance.set_editor_property("determinism", True)
    instance.set_editor_property("random_seed", 19)
    unreal.EditorAssetLibrary.save_loaded_asset(instance, False)
    unreal.log(f"ECHOWING_AUTHORED {path} with {look.get_path_name()}")


if __name__ == "__main__":
    author()
