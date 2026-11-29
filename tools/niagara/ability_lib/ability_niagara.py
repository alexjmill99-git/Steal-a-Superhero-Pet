"""Multi-emitter Niagara authoring for the pet ability effect libraries (Unreal Editor 5.8, Niagara Toolsets).

Each library system is a real simulation: several emitters per system, each GPU or CPU, drawing GPU sprites,
ribbons or mesh particles, with lit translucent smoke and lit studded-brick meshes for the dark values.
Every material belongs to one bake pass:

    emissive  0  the tintable body (white or grey, tinted by the species palette in Roblox, LightEmission 1)
    dark      1  lit smoke, soot and brick debris (alpha blended in Roblox, LightEmission 0)
    core      2  the white-hot core of Energy systems (untinted, LightEmission 1)
    beauty    3  all passes together (review composites only)

The capture switches MPC_AbilityPass.Pass between draws of the same paused simulation, so the passes register
exactly. Systems live under /Game/AbilityLib/<Library>/NS_<Effect>; materials under /Game/AbilityLib/Shared.

Versioned settings: VERSION below, plus each recipe's seed. Bumping a recipe means bumping its seed or VERSION
so the manifest records a new take.
"""

import json
import math
import re

import unreal


VERSION = 2  # 2: spawn attributes inlined into Position/Velocity (ribbons and strips placed correctly)
TOOLSET = "NiagaraToolsets.NiagaraToolset_System"
FOUNTAIN = "/Niagara/DefaultAssets/Templates/Emitters/Fountain"
MODULES = "/Niagara/Modules/"
ROOT = "/Game/AbilityLib"
SHARED = ROOT + "/Shared"
MPC_PATH = SHARED + "/MPC_AbilityPass"
PASSES = {"emissive": 0, "dark": 1, "core": 2, "beauty": 3}
PS, PU, EU = "ParticleSpawnScript", "ParticleUpdateScript", "EmitterUpdateScript"


# -- Toolset access -----------------------------------------------------------------------------------

def call(name, **arguments):
    result = unreal.ToolsetRegistry.execute_tool(TOOLSET, name, json.dumps(arguments))
    error = str(result.get_editor_property("error"))
    if error:
        raise RuntimeError(f"{name}: {error}")
    value = str(result.get_editor_property("value"))
    return json.loads(value).get("returnValue") if value else None


def ref(path):
    return {"refPath": path + "." + path.rsplit("/", 1)[-1]}


def F(x):
    return {"struct": {"refPath": "/Script/Niagara.NiagaraFloat"}, "value": {"value": float(x)}}


def I(x):
    return {"struct": {"refPath": "/Script/Niagara.NiagaraInt32"}, "value": {"value": int(x)}}


def V3(x, y, z):
    return {"struct": {"refPath": "/Script/CoreUObject.Vector3f"}, "value": {"x": float(x), "y": float(y), "z": float(z)}}


def LC(r, g, b, a):
    return {"struct": {"refPath": "/Script/CoreUObject.LinearColor"}, "value": {"r": r, "g": g, "b": b, "a": a}}


def X(expression):
    return {"struct": {"refPath": "/Script/NiagaraEditor.NiagaraExt_StackInputData_HlslExpression"},
            "value": {"hlslExpression": expression}}


TYPES = {
    "float": "/Script/Niagara.NiagaraFloat",
    "vec2": "/Script/CoreUObject.Vector2f",
    "vec3": "/Script/CoreUObject.Vector3f",
    "position": "/Script/Niagara.NiagaraPosition",
    "color": "/Script/CoreUObject.LinearColor",
    "quat": "/Script/CoreUObject.Quat4f",
}


class Emitter:
    def __init__(self, system, name):
        self.system = system
        self.name = name
        self.ref = {"system": system, "emitterName": name}

    def at(self, script, module=None, *inputs):
        out = dict(self.ref, scriptName=script)
        if module:
            out["moduleName"] = module
        if inputs:
            out["inputNameStack"] = list(inputs)
        return out

    def set(self, script, module, name, value):
        stored = call("SetStackInputData", stackInputRef=self.at(script, module, name), inputData=value)
        want = value["struct"]["refPath"]
        got = (stored or {}).get("struct", {}).get("refPath") if isinstance(stored, dict) else None
        if got and got != want:
            raise RuntimeError(f"{self.name}.{module}.{name} stored {got}, wanted {want}")

    def enable(self, script, module, flag):
        call("SetModuleEnabled", moduleRef=self.at(script, module), bEnabled=flag)

    def add(self, script, after, asset):
        topology = call("AddModule", moduleLocationRef=self.at(script, after), moduleAsset=ref(MODULES + asset))
        return topology["moduleName"]

    def parameters(self, script, after, entries):
        """A SetParameters module writing each (name, type, hlsl) entry."""
        params = [{"variable": {"name": n, "type": {"classStructOrEnum": {"refPath": TYPES[t]}}}} for n, t, _ in entries]
        topology = call("AddSetParametersModule", moduleLocationRef=self.at(script, after), parameters=params)
        module = topology["moduleName"]
        names = [i["name"] for i in topology["inputs"]]
        for (name, kind, expression) in entries:
            match = next((n for n in names if n == name or n.endswith(name.split(".")[-1])), None)
            if match is None:
                raise RuntimeError(f"SetParameters input for {name} not found in {names}")
            self.set(script, module, match, X(expression))
        return module


# -- HLSL helpers (rvalues evaluated per particle; CPU VM and GPU safe) ---------------------------------

def R(k):
    """A stable per-particle random in [0, 1) from Particles.MaterialRandom."""
    return f"frac(abs(sin(Particles.MaterialRandom * {91.7 + k * 17.3:.3f} + {k * 3.1:.2f})) * 43758.5453)"


def H(expr, k=0):
    """Hash of a float expression to [0, 1)."""
    return f"frac(abs(sin(({expr}) * {12.9898 + k * 7.13:.4f} + {k * 1.7:.2f})) * 43758.5453)"


def num(x):
    return f"{float(x):.4f}"


def rng(k, lo, hi):
    return f"lerp({num(lo)}, {num(hi)}, {R(k)})"


def ramp(points, x="Particles.NormalizedAge"):
    expr = points[0][1] if isinstance(points[0][1], str) else num(points[0][1])
    for (t0, _), (t1, v1) in zip(points, points[1:]):
        v = v1 if isinstance(v1, str) else num(v1)
        expr = f"lerp({expr}, {v}, saturate(({x} - {num(t0)}) / {num(max(t1 - t0, 1e-4))}))"
    return expr


def smooth(edge0, edge1, x):
    t = f"saturate(({x} - {num(edge0)}) / {num(max(edge1 - edge0, 1e-4))})"
    return f"({t} * {t} * (3.0 - 2.0 * {t}))"


def envelope(fade_in, fade_out, peak=1.0, x="Particles.NormalizedAge"):
    return f"(saturate({x} / {num(fade_in)}) * (1.0 - {smooth(fade_out, 1.0, x)}) * {num(peak)})"


def f3(rgb):
    return f"float3({rgb[0]:.4f}, {rgb[1]:.4f}, {rgb[2]:.4f})"


def colour(stops, alpha):
    """stops: [(t, (r, g, b))] over NormalizedAge; alpha: rvalue."""
    rgb = ramp([(t, f3(c)) for t, c in stops])
    return f"float4({rgb}, {alpha})"


def grey(v):
    return (v, v, v)


def size2(points, lo, hi, k=3, stretch=None):
    """float2 sprite size: per-particle base size times a curve over life; stretch=(lo, hi) for velocity-aligned
    streaks gives (width, length)."""
    curve = ramp(points)
    width = f"({rng(k, lo, hi)} * {curve})"
    if stretch:
        return f"float2({width}, {rng(k + 1, stretch[0], stretch[1])} * {curve})"
    return f"float2({width}, {width})"


def sphere_dir(k):
    """Uniform random unit vector."""
    z = f"({R(k)} * 2.0 - 1.0)"
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3(sqrt(1.0 - {z} * {z}) * cos({a}), sqrt(1.0 - {z} * {z}) * sin({a}), {z})"


def hemi_dir(k, min_z=0.0):
    z = f"lerp({num(min_z)}, 1.0, {R(k)})"
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3(sqrt(1.0 - {z} * {z}) * cos({a}), sqrt(1.0 - {z} * {z}) * sin({a}), {z})"


def ring_dir(k, tilt=0.0):
    """Unit vector in the XY plane, lifted by tilt (z component)."""
    a = f"({R(k)} * 6.2832)"
    return f"normalize(float3(cos({a}), sin({a}), {num(tilt)}))"


def cone_dir(k, axis, degrees):
    """Random unit vector within `degrees` of a principal axis ('z', 'y' or '-y')."""
    theta = f"({R(k)} * {math.radians(degrees):.4f})"
    phi = f"({R(k + 1)} * 6.2832)"
    s, c = f"sin({theta})", f"cos({theta})"
    if axis == "z":
        return f"float3({s} * cos({phi}), {s} * sin({phi}), {c})"
    if axis == "y":
        return f"float3({s} * cos({phi}), {c}, {s} * sin({phi}))"
    if axis == "-y":
        return f"float3({s} * cos({phi}), -{c}, {s} * sin({phi}))"
    raise ValueError(axis)


def quat_tumble(rate_lo, rate_hi, k=40):
    """Particles.MeshOrientation for a mesh tumbling about a random axis at a random rate (deg/s)."""
    axis = sphere_dir(k)
    ang = f"(({rng(k + 2, rate_lo, rate_hi)}) * 0.017453 * Particles.Age + {R(k + 3)} * 6.2832)"
    return f"float4({axis} * sin({ang} * 0.5), cos({ang} * 0.5))"


# -- Materials ------------------------------------------------------------------------------------------
# Shapes return float4(rgb, alpha) from UV, Rgb, Alpha, Rnd, Age; the pass mask multiplies alpha.

SHAPES = {
    "soft": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float a = saturate((exp(-r2 * 4.0) - 0.02) / 0.98);
float core = exp(-r2 * 20.0);
return float4(Rgb * (0.85 + core * 0.9), a * Alpha);
""",
    "glow": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float a = saturate((exp(-r2 * 2.6) - 0.07) / 0.93);
return float4(Rgb, a * a * Alpha);
""",
    "streak": """
float2 p = (UV - 0.5) * 2.0;
float w = exp(-p.x * p.x * 16.0);
float l = 1.0 - smoothstep(0.25, 1.0, abs(p.y));
float head = 1.0 - smoothstep(-0.2, 0.9, -p.y);
float core = exp(-p.x * p.x * 80.0) * l;
return float4(Rgb * (0.9 + core * 0.8), saturate(w * l * (0.55 + 0.45 * head)) * Alpha);
""",
    "star": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float rays = exp(-abs(p.x) * 22.0) * exp(-abs(p.y) * 2.2) + exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 2.2);
float diag = 0.45 * (exp(-abs(p.x - p.y) * 26.0) + exp(-abs(p.x + p.y) * 26.0)) * exp(-r2 * 5.0);
float halo = exp(-r2 * 7.0);
float a = saturate(rays + diag + halo) * saturate(1.0 - r2);
return float4(Rgb * (1.0 + rays + halo), a * Alpha);
""",
    "ring": """
float2 p = (UV - 0.5) * 2.0; float r = length(p);
float band = exp(-pow((r - 0.84) / 0.07, 2.0));
float lip = 0.6 * exp(-pow((r - 0.92) / 0.025, 2.0));
float a = saturate(band + lip) * step(r, 1.0);
return float4(Rgb * (0.9 + lip), a * Alpha);
""",
    "ringthin": """
float2 p = (UV - 0.5) * 2.0; float r = length(p);
float band = exp(-pow((r - 0.9) / 0.03, 2.0));
float ang = atan2(p.y, p.x);
float breakup = 0.65 + 0.35 * sin(ang * 7.0 + Rnd * 40.0);
float a = saturate(band * breakup) * step(r, 1.0);
return float4(Rgb, a * Alpha);
""",
    "shard": """
float2 p = (UV - 0.5) * 2.0;
float d = abs(p.x) / 0.40 + abs(p.y) / 0.98;
float a = 1.0 - smoothstep(0.82, 1.0, d);
float facet = p.x > 0.0 ? 1.15 : 0.7;
return float4(Rgb * facet, a * Alpha);
""",
    "ribbon": """
float v = abs(UV.y - 0.5) * 2.0;
float body = exp(-v * v * 5.0);
float core = exp(-v * v * 60.0);
return float4(Rgb * (0.8 + core * 0.9), saturate(body * 0.8 + core) * Alpha);
""",
    "ribbonhard": """
float v = abs(UV.y - 0.5) * 2.0;
float body = 1.0 - smoothstep(0.55, 0.95, v);
return float4(Rgb, body * Alpha);
""",
    "smoke": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float2 q = UV * 2.6 + Rnd * 23.0 + float2(0.0, Age * 0.35);
float n = 0.0; float amp = 0.55;
for (int i = 0; i < 4; ++i) {
  float2 c = floor(q); float2 f = frac(q); f = f * f * (3.0 - 2.0 * f);
  float a00 = frac(sin(dot(c, float2(127.1, 311.7))) * 43758.5453);
  float a10 = frac(sin(dot(c + float2(1, 0), float2(127.1, 311.7))) * 43758.5453);
  float a01 = frac(sin(dot(c + float2(0, 1), float2(127.1, 311.7))) * 43758.5453);
  float a11 = frac(sin(dot(c + float2(1, 1), float2(127.1, 311.7))) * 43758.5453);
  n += amp * lerp(lerp(a00, a10, f.x), lerp(a01, a11, f.x), f.y);
  q *= 2.07; amp *= 0.5;
}
float body = saturate((exp(-r2 * 2.8) - 0.05) / 0.95);
float erode = lerp(0.30, 0.62, saturate(Age));
float a = saturate((body * (0.55 + n) - erode) * 2.4);
return float4(Rgb * (0.7 + n * 0.5), a * Alpha);
""",
    "grit": """
float2 p = (UV - 0.5) * 2.0;
float2 cell = floor(UV * 5.0 + Rnd * 9.0);
float h = frac(sin(dot(cell, float2(41.3, 289.1))) * 43758.5453);
float2 f = frac(UV * 5.0 + Rnd * 9.0) - 0.5;
float dotm = 1.0 - smoothstep(0.12, 0.32, length(f));
float a = dotm * step(0.55, h) * saturate(1.0 - dot(p, p));
return float4(Rgb, a * Alpha);
""",
}

# Normal for lit sprites (tangent space): a lumpy sphere so the directional light shades each puff.
SMOKE_NORMAL = """
float2 p = (UV - 0.5) * 2.0;
float2 q = UV * 3.1 + Rnd * 17.0;
float n1 = sin(q.x * 3.1 + q.y * 1.7) * 0.5 + sin(q.y * 4.3 - q.x * 2.2) * 0.35;
float2 g = p * 0.85 + float2(n1, -n1) * 0.18;
float z = sqrt(saturate(1.0 - dot(g, g)));
return normalize(float3(g.x, -g.y, z + 0.15));
"""

PASS_MASK = "float vis = PassId > 2.5 ? 1.0 : (abs(PassId - MYPASS) < 0.5 ? 1.0 : 0.0);\n"


def mpc():
    if unreal.EditorAssetLibrary.does_asset_exist(MPC_PATH):
        return unreal.EditorAssetLibrary.load_asset(MPC_PATH)
    unreal.EditorAssetLibrary.make_directory(SHARED)
    asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(
        "MPC_AbilityPass", SHARED, unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
    scalar = unreal.CollectionScalarParameter()
    scalar.set_editor_property("parameter_name", "Pass")
    scalar.set_editor_property("default_value", 3.0)
    asset.set_editor_property("scalar_parameters", [scalar])
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset


def _custom(lib, asset, x, y, name, code, pins, output_type):
    node = lib.create_material_expression(asset, unreal.MaterialExpressionCustom, x, y)
    node.set_editor_property("description", name)
    node.set_editor_property("output_type", output_type)
    inputs = []
    for pin_name in pins:
        pin = unreal.CustomInput()
        pin.set_editor_property("input_name", pin_name)
        inputs.append(pin)
    node.set_editor_property("inputs", inputs)
    node.set_editor_property("code", code)
    return node


def _mask(lib, asset, source, channels, x, y):
    mask = lib.create_material_expression(asset, unreal.MaterialExpressionComponentMask, x, y)
    for c in "rgba":
        mask.set_editor_property(c, c in channels)
    if not lib.connect_material_expressions(source, "", mask, ""):
        raise RuntimeError("mask connect failed")
    return mask


def material(shape, pass_name, lit=False):
    """Sprite and ribbon material for one shape and one pass. lit=True: DefaultLit translucent with per-pixel
    surface lighting and a lumpy sphere normal (dark smoke)."""
    name = f"M_AL_{shape}_{pass_name}" + ("_lit" if lit else "")
    path = f"{SHARED}/{name}"
    unreal.EditorAssetLibrary.make_directory(SHARED)
    asset = unreal.EditorAssetLibrary.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if not asset:
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, SHARED, unreal.Material, unreal.MaterialFactoryNew())
    lib = unreal.MaterialEditingLibrary
    lib.delete_all_material_expressions(asset)
    asset.set_editor_property("blend_mode", unreal.BlendMode.BLEND_TRANSLUCENT)
    asset.set_editor_property("two_sided", True)
    for flag in ("used_with_niagara_sprites", "used_with_niagara_ribbons", "used_with_niagara_mesh_particles"):
        asset.set_editor_property(flag, True)
    if lit:
        asset.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_DEFAULT_LIT)
        asset.set_editor_property("translucency_lighting_mode", unreal.TranslucencyLightingMode.TLM_SURFACE_PER_PIXEL_LIGHTING)
    else:
        asset.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    uv = lib.create_material_expression(asset, unreal.MaterialExpressionTextureCoordinate, -1100, 0)
    tint = lib.create_material_expression(asset, unreal.MaterialExpressionParticleColor, -1100, 140)
    rand = lib.create_material_expression(asset, unreal.MaterialExpressionParticleRandom, -1100, 300)
    age = lib.create_material_expression(asset, unreal.MaterialExpressionParticleRelativeTime, -1100, 400)
    pas = lib.create_material_expression(asset, unreal.MaterialExpressionCollectionParameter, -1100, 520)
    pas.set_editor_property("collection", mpc())
    pas.set_editor_property("parameter_name", "Pass")
    code = PASS_MASK.replace("MYPASS", f"{PASSES[pass_name]:.1f}") + SHAPES[shape].replace("return float4(", "float4 o = float4(", 1)
    # The shape's single return becomes o; apply the pass mask to its alpha.
    code = code.rstrip() + "\no.a *= vis;\nreturn o;\n"
    node = _custom(lib, asset, -700, 0, name, code, ("UV", "Rgb", "Alpha", "Rnd", "Age", "PassId"),
                   unreal.CustomMaterialOutputType.CMOT_FLOAT4)
    links = [(uv, "", "UV"), (tint, "", "Rgb"), (tint, "A", "Alpha"), (rand, "", "Rnd"), (age, "", "Age"), (pas, "", "PassId")]
    for source, output, pin_name in links:
        if not lib.connect_material_expressions(source, output, node, pin_name):
            raise RuntimeError(f"{name}: could not connect {pin_name}")
    rgb = _mask(lib, asset, node, "rgb", -380, 0)
    alpha = _mask(lib, asset, node, "a", -380, 160)
    if lit:
        lib.connect_material_property(rgb, "", unreal.MaterialProperty.MP_BASE_COLOR)
        fill = lib.create_material_expression(asset, unreal.MaterialExpressionMultiply, -200, 260)
        fill.set_editor_property("const_b", 0.32)
        lib.connect_material_expressions(rgb, "", fill, "A")
        lib.connect_material_property(fill, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
        normal = _custom(lib, asset, -700, 420, name + " normal", SMOKE_NORMAL, ("UV", "Rnd"),
                         unreal.CustomMaterialOutputType.CMOT_FLOAT3)
        lib.connect_material_expressions(uv, "", normal, "UV")
        lib.connect_material_expressions(rand, "", normal, "Rnd")
        lib.connect_material_property(normal, "", unreal.MaterialProperty.MP_NORMAL)
        rough = lib.create_material_expression(asset, unreal.MaterialExpressionConstant, -200, 380)
        rough.set_editor_property("r", 1.0)
        lib.connect_material_property(rough, "", unreal.MaterialProperty.MP_ROUGHNESS)
        spec = lib.create_material_expression(asset, unreal.MaterialExpressionConstant, -200, 440)
        spec.set_editor_property("r", 0.1)
        lib.connect_material_property(spec, "", unreal.MaterialProperty.MP_SPECULAR)
    else:
        lib.connect_material_property(rgb, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
    lib.connect_material_property(alpha, "", unreal.MaterialProperty.MP_OPACITY)
    lib.recompile_material(asset)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset.get_path_name()


BRICK_CODE = """
float vis = PassId > 2.5 ? 1.0 : (abs(PassId - MYPASS) < 0.5 ? 1.0 : 0.0);
return float4(Rgb, (Alpha > 0.5 ? 1.0 : 0.0) * vis);
"""


def mesh_material(pass_name="dark"):
    """Masked DefaultLit material for studded brick, slab and rubble mesh particles (colour from the particle,
    the stud and bevel shading from the mesh normals and the directional light)."""
    name = f"M_AL_Brick_{pass_name}"
    path = f"{SHARED}/{name}"
    asset = unreal.EditorAssetLibrary.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else None
    if not asset:
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, SHARED, unreal.Material, unreal.MaterialFactoryNew())
    lib = unreal.MaterialEditingLibrary
    lib.delete_all_material_expressions(asset)
    asset.set_editor_property("blend_mode", unreal.BlendMode.BLEND_MASKED)
    asset.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_DEFAULT_LIT)
    asset.set_editor_property("two_sided", True)
    asset.set_editor_property("used_with_niagara_mesh_particles", True)
    asset.set_editor_property("used_with_niagara_sprites", True)
    tint = lib.create_material_expression(asset, unreal.MaterialExpressionParticleColor, -900, 0)
    pas = lib.create_material_expression(asset, unreal.MaterialExpressionCollectionParameter, -900, 200)
    pas.set_editor_property("collection", mpc())
    pas.set_editor_property("parameter_name", "Pass")
    code = BRICK_CODE.replace("MYPASS", f"{PASSES[pass_name]:.1f}")
    node = _custom(lib, asset, -600, 0, name, code, ("Rgb", "Alpha", "PassId"), unreal.CustomMaterialOutputType.CMOT_FLOAT4)
    lib.connect_material_expressions(tint, "", node, "Rgb")
    lib.connect_material_expressions(tint, "A", node, "Alpha")
    lib.connect_material_expressions(pas, "", node, "PassId")
    rgb = _mask(lib, asset, node, "rgb", -300, 0)
    alpha = _mask(lib, asset, node, "a", -300, 160)
    lib.connect_material_property(rgb, "", unreal.MaterialProperty.MP_BASE_COLOR)
    fill = lib.create_material_expression(asset, unreal.MaterialExpressionMultiply, -150, 260)
    fill.set_editor_property("const_b", 0.22)
    lib.connect_material_expressions(rgb, "", fill, "A")
    lib.connect_material_property(fill, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR)
    lib.connect_material_property(alpha, "", unreal.MaterialProperty.MP_OPACITY_MASK)
    rough = lib.create_material_expression(asset, unreal.MaterialExpressionConstant, -150, 360)
    rough.set_editor_property("r", 0.55)
    lib.connect_material_property(rough, "", unreal.MaterialProperty.MP_ROUGHNESS)
    lib.recompile_material(asset)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset.get_path_name()


_MATERIALS = {}


def material_path(shape, pass_name, lit=False):
    key = (shape, pass_name, lit)
    if key not in _MATERIALS:
        _MATERIALS[key] = mesh_material(pass_name) if shape == "brick" else material(shape, pass_name, lit)
    return _MATERIALS[key]


# -- Meshes ---------------------------------------------------------------------------------------------

MESH_FOLDER = ROOT + "/Impact/Meshes"


def import_meshes(obj_dir):
    """Import the studded brick, slab and rubble OBJs (tools/niagara/ability_lib/brick_meshes.py)."""
    paths = {}
    tasks = []
    unreal.EditorAssetLibrary.make_directory(MESH_FOLDER)
    for name in ("SM_StudBrick", "SM_StudSlab", "SM_Rubble"):
        target = f"{MESH_FOLDER}/{name}"
        paths[name] = target
        if unreal.EditorAssetLibrary.does_asset_exist(target):
            continue
        task = unreal.AssetImportTask()
        task.set_editor_property("filename", str(obj_dir / f"{name}.obj"))
        task.set_editor_property("destination_path", MESH_FOLDER)
        task.set_editor_property("automated", True)
        task.set_editor_property("save", True)
        task.set_editor_property("replace_existing", True)
        tasks.append(task)
    if tasks:
        unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks(tasks)
    brick = unreal.EditorAssetLibrary.load_asset(material_path("brick", "dark"))
    for name, target in paths.items():
        if not unreal.EditorAssetLibrary.does_asset_exist(target):
            raise RuntimeError(f"Mesh import failed: {target}")
        mesh = unreal.EditorAssetLibrary.load_asset(target)
        mesh.set_material(0, brick)
        unreal.EditorAssetLibrary.save_loaded_asset(mesh, False)
    return paths


# -- Emitters and systems ---------------------------------------------------------------------------------

def _set_emitter_data(e, seed, gpu, bounds):
    data = json.loads(call("GetEmitterData", emitterRef=e.ref)["propertyValues"])
    data.update({"bLocalSpace": True, "bDeterminism": True, "RandomSeed": seed})
    if gpu:
        data["SimTarget"] = "GPUComputeSim"
    data["CalculateBoundsMode"] = "Fixed"
    data["FixedBounds"] = {"min": {"x": -bounds, "y": -bounds, "z": -bounds},
                           "max": {"x": bounds, "y": bounds, "z": bounds}, "isValid": True}
    call("SetEmitterData", emitter=e.ref, emitterData={"propertyValues": json.dumps(data)})


def build_emitter(system, spec, seed, meshes):
    """spec: name, pass, render ('sprite', 'ribbon' or 'mesh'), shape, lit, gpu, rate, window, bursts, life,
    pos, vel, gravity, drag, curl, vortex, attract, spin, size (sprite float2), scale (mesh float3),
    width (ribbon float), link (ribbon float), color (float4), align, update (extra update entries),
    spawn (extra spawn entries), mesh (name), tumble (deg/s lo, hi)."""
    name = spec["name"]
    call("AddEmitter", system=system, templateEmitter=ref(FOUNTAIN), emitterName=name)
    e = Emitter(system, name)
    render = spec.get("render", "sprite")
    gpu = spec.get("gpu", False) and render != "ribbon"
    _set_emitter_data(e, seed, gpu, spec.get("bounds", 600))

    e.set(EU, "EmitterState", "Loop Duration", F(60))
    t0, t1 = spec.get("window", (0.0, 0.0))
    rate = spec.get("rate", 0.0)
    e.set(EU, "SpawnRate", "SpawnRate", X(f"(Emitter.Age >= {num(t0)} && Emitter.Age < {num(t1)}) ? {num(rate)} : 0.0"))
    previous = "SpawnRate"
    for t, count in spec.get("bursts", []):
        module = e.add(EU, previous, "Emitter/SpawnBurst_Instantaneous")
        e.set(EU, module, "Spawn Count", I(count))
        e.set(EU, module, "Spawn Time", F(t))
        previous = module

    lo, hi = spec["life"]
    e.set(PS, "InitializeParticle", "Lifetime Min", F(lo))
    e.set(PS, "InitializeParticle", "Lifetime Max", F(hi))
    e.set(PS, "InitializeParticle", "Uniform Sprite Size Min", F(0.01))
    e.set(PS, "InitializeParticle", "Uniform Sprite Size Max", F(0.01))
    e.set(PS, "InitializeParticle", "Color", LC(1, 1, 1, 0))
    e.enable(PS, "ShapeLocation", False)
    e.enable(PS, "AddVelocity", False)
    # A SetParameters module reads every input from the incoming map, so Position and Velocity cannot see custom
    # spawn attributes written in the same module (take t03: every ribbon that placed itself from Particles.U
    # collapsed to one point). Inline each spawn attribute's own expression instead; the expressions are
    # deterministic per particle (MaterialRandom hashes and Emitter.Age), so the value is identical.
    spawn = list(spec.get("spawn", []))
    if "rot" in spec and not any(a == "Particles.SpriteRotation" for a, _, _ in spawn):
        # The Fountain template randomises sprite rotation; pin it for elongated, unaligned sprites.
        spawn.append(("Particles.SpriteRotation", "float", num(spec["rot"])))
    pos, vel = spec.get("pos", "float3(0, 0, 0)"), spec.get("vel", "float3(0, 0, 0)")
    for attr, _, expression in reversed(spawn):
        pattern = re.compile(re.escape(attr) + r"\b")
        pos = pattern.sub(lambda _m: f"({expression})", pos)
        vel = pattern.sub(lambda _m: f"({expression})", vel)
    spawn_entries = [("Particles.Position", "position", pos), ("Particles.Velocity", "vec3", vel)] + spawn
    e.parameters(PS, "AddVelocity", spawn_entries)

    e.set(PU, "GravityForce", "Gravity", V3(0, 0, spec.get("gravity", 0.0)))
    e.set(PU, "Drag", "Drag", F(spec.get("drag", 0.0)))
    e.enable(PU, "ScaleColor", False)
    if "curl" in spec:
        module = e.add(PU, "Drag", "Update/Forces/V2/CurlNoiseForce")
        e.set(PU, module, "Noise Strength", F(spec["curl"][0]))
        e.set(PU, module, "Noise Frequency", F(spec["curl"][1]))
    if "vortex" in spec:
        module = e.add(PU, "Drag", "Update/Forces/VortexForce")
        e.set(PU, module, "Vortex Force Amount", F(spec["vortex"][0]))
        e.set(PU, module, "Origin Pull Amount", F(spec["vortex"][1]))
    if "attract" in spec:
        module = e.add(PU, "Drag", "Update/Forces/PointAttractionForce")
        e.set(PU, module, "AttractionStrength", F(spec["attract"][0]))
        e.set(PU, module, "Attraction Radius", F(spec["attract"][1]))
    entries = [("Particles.Color", "color", spec["color"])]
    if render == "sprite":
        entries.append(("Particles.SpriteSize", "vec2", spec["size"]))
    elif render == "mesh":
        entries.append(("Particles.Scale", "vec3", spec["scale"]))
        if "tumble" in spec:
            entries.append(("Particles.MeshOrientation", "quat", quat_tumble(*spec["tumble"])))
    elif render == "ribbon":
        entries.append(("Particles.RibbonWidth", "float", spec["width"]))
        entries.append(("Particles.RibbonLinkOrder", "float", spec["link"]))
    entries += list(spec.get("update", []))
    e.parameters(PU, "SolveForcesAndVelocity", entries)
    if spec.get("spin") and render == "sprite":
        module = e.add(PU, "SolveForcesAndVelocity", "Update/Orientation/SpriteRotationRate")
        e.set(PU, module, "Rotation Rate", F(spec["spin"]))

    pass_name = spec["pass"]
    if render == "sprite":
        props = {"Material": {"refPath": material_path(spec["shape"], pass_name, spec.get("lit", False))}}
        if spec.get("align") == "velocity":
            props["Alignment"] = "VelocityAligned"
        call("SetRendererData", renderer=dict(e.ref, rendererIndex=0), rendererData={"propertyValues": json.dumps(props)})
    else:
        call("RemoveRenderer", rendererToRemove=dict(e.ref, rendererIndex=0))
        cls = "/Script/Niagara.NiagaraRibbonRendererProperties" if render == "ribbon" else "/Script/Niagara.NiagaraMeshRendererProperties"
        added = call("AddRenderer", newRendererLocation=e.ref, rendererClass=cls)
        index = added["rendererIndex"]
        rref = dict(e.ref, rendererIndex=index)
        current = json.loads(call("GetRendererData", rendererRef=rref)["propertyValues"])
        if render == "ribbon":
            props = {"Material": {"refPath": material_path(spec["shape"], pass_name, spec.get("lit", False))},
                     "TessellationMode": "Disabled", "FacingMode": spec.get("facing", "Screen")}
        else:
            mesh_path = meshes[spec["mesh"]]
            slots = current.get("Meshes") or [{}]
            slot = dict(slots[0])
            slot["Mesh"] = {"refPath": mesh_path + "." + mesh_path.rsplit("/", 1)[-1]}
            props = {"Meshes": [slot]}
        call("SetRendererData", renderer=rref, rendererData={"propertyValues": json.dumps(props)})
        readback = json.loads(call("GetRendererData", rendererRef=rref)["propertyValues"])
        if render == "mesh" and spec["mesh"] not in json.dumps(readback.get("Meshes")):
            raise RuntimeError(f"{name}: mesh renderer did not keep {spec['mesh']}: {json.dumps(readback.get('Meshes'))[:400]}")
        if render == "ribbon" and "M_AL_" not in json.dumps(readback):
            raise RuntimeError(f"{name}: renderer kept no ability material: {json.dumps(readback)[:600]}")
    return e


def build_system(library, effect, recipe, meshes):
    folder = f"{ROOT}/{library}"
    name = "NS_" + effect
    path = f"{folder}/{name}"
    unreal.EditorAssetLibrary.make_directory(folder)
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)
    created = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, folder, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew())
    if created is None:
        raise RuntimeError(f"{path} already exists and could not be replaced; run bake_ability_lib.py --clean first")
    system = ref(path)
    for index, spec in enumerate(recipe["emitters"]):
        build_emitter(system, spec, recipe["seed"] + index * 101, meshes)
    state = call("GetSystemCompileState", system=system)
    text = json.dumps(state)
    if '"bHasErrors": true' in text:
        raise RuntimeError(f"{name} failed to compile: {text[:1500]}")
    asset = unreal.EditorAssetLibrary.load_asset(path)
    asset.set_editor_property("determinism", True)
    asset.set_editor_property("random_seed", recipe["seed"])
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return path, text[:400]
