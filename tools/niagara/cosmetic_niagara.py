"""Multi-emitter Niagara systems for the cosmetic auras, aura rings and trails (Unreal Editor 5.8).

Every element is a real particle simulation: several Fountain-derived sprite emitters per system, each with its
own spawn window, per-particle random start (from Particles.MaterialRandom), forces (gravity, drag, curl noise,
vortex, point attraction) and colour and size over life. bake_cosmetics.py captures each element over its life
into 64 frames (8x8 flipbook, OneShot in Roblox) or, for trail strips, one steady-state frame.

Layer plan (reference-analysis/build/phases/16-economy-and-vendors.md, "Cosmetic visual stack"):
  body_<aura>   side view, 1.0 s: the aura's motif lick (flame tongues, glitter fountain, spiral strands, frost
                shards, branching bolts or void smoke) emitted many times around the avatar's torso and limbs.
  ring_<aura>   top view, 1.6 s: orbiting motes, comet streaks, an expanding pulse ring, the sigil ring and the
                motif accent, laid flat under the feet.
  fx_<name>     shared white elements tinted in game: glow, sparkle, smoke, wisp, bolt, shard, bubble.
  trail_<trail> 1024x256 strip, U along the trail: strands, a hot core, haze and the trail's accent.
  strip_<name>  shared white strips: trail core, trail glow, orbit comet.
"""

import json
import math

import unreal


TOOLSET = "NiagaraToolsets.NiagaraToolset_System"
FOUNTAIN = "/Niagara/DefaultAssets/Templates/Emitters/Fountain"
MODULES = "/Niagara/Modules/"
ROOT = "/Game/CosmeticVFX"


# ── Toolset access ──────────────────────────────────────────────────────────────────────────────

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


def V3(x, y, z):
    return {"struct": {"refPath": "/Script/CoreUObject.Vector3f"}, "value": {"x": float(x), "y": float(y), "z": float(z)}}


def LC(r, g, b, a):
    return {"struct": {"refPath": "/Script/CoreUObject.LinearColor"}, "value": {"r": r, "g": g, "b": b, "a": a}}


def B(flag):
    return {"struct": {"refPath": "/Script/Niagara.NiagaraBool"}, "value": {"value": -1 if flag else 0}}


def X(expression):
    return {"struct": {"refPath": "/Script/NiagaraEditor.NiagaraExt_StackInputData_HlslExpression"},
            "value": {"hlslExpression": expression}}


TYPES = {
    "float": "/Script/Niagara.NiagaraFloat",
    "vec2": "/Script/CoreUObject.Vector2f",
    "vec3": "/Script/CoreUObject.Vector3f",
    "position": "/Script/Niagara.NiagaraPosition",
    "color": "/Script/CoreUObject.LinearColor",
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


# ── HLSL helpers (strings evaluated per particle) ───────────────────────────────────────────────

def R(k):
    """A stable per-particle random in [0, 1) derived from Particles.MaterialRandom."""
    # abs: the CPU VM's frac keeps the sign of a negative input, which would give randoms in (-1, 1).
    return f"frac(abs(sin(Particles.MaterialRandom * {91.7 + k * 17.3:.3f} + {k * 3.1:.2f})) * 43758.5453)"


def rng(k, lo, hi):
    return f"lerp({lo:.4f}, {hi:.4f}, {R(k)})"


def num(x):
    return f"{float(x):.4f}"


def ramp(points, x="Particles.NormalizedAge"):
    """Piecewise-linear curve through (t, value-expression) points as one rvalue."""
    expr = points[0][1]
    for (t0, _), (t1, v1) in zip(points, points[1:]):
        expr = f"lerp({expr}, {v1}, saturate(({x} - {num(t0)}) / {num(max(t1 - t0, 1e-4))}))"
    return expr


def linear(hex_color, gain=1.0):
    rgb = []
    for i in (0, 2, 4):
        c = int(hex_color[i:i + 2], 16) / 255
        c = c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        rgb.append(c * gain)
    return rgb


def f3(rgb):
    return f"float3({rgb[0]:.4f}, {rgb[1]:.4f}, {rgb[2]:.4f})"


WHITE = [1.0, 1.0, 1.0]


def scale(rgb, gain):
    return [c * gain for c in rgb]


def colour(stops, alpha):
    """stops: [(t, rgb list)]; alpha: an rvalue of NormalizedAge."""
    rgb = ramp([(t, f3(c)) for t, c in stops])
    return f"float4({rgb}, {alpha})"


def smooth(edge0, edge1, x):
    """smoothstep for the CPU VM, which has no smoothstep operation."""
    t = f"saturate(({x} - {num(edge0)}) / {num(max(edge1 - edge0, 1e-4))})"
    return f"({t} * {t} * (3.0 - 2.0 * {t}))"


def envelope(fade_in, fade_out, peak=1.0, flicker=0.0):
    x = "Particles.NormalizedAge"
    a = f"saturate({x} / {num(fade_in)}) * (1.0 - {smooth(fade_out, 1.0, x)}) * {num(peak)}"
    if flicker:
        a = f"{a} * (1.0 - {num(flicker)} + {num(flicker)} * sin({x} * 46.0 + {R(9)} * 6.283))"
    return a


def size_curve(points, lo, hi, k=3, stretch=None):
    """Uniform sprite size: base random size times a curve over life. stretch=(lo, hi) makes a float2
    (width, length) for velocity-aligned sprites."""
    curve = ramp([(t, num(v)) for t, v in points])
    width = f"{rng(k, lo, hi)} * {curve}"
    if stretch:
        length = f"{rng(k + 1, stretch[0], stretch[1])} * {curve}"
        return f"float2({width}, {length})"
    return f"float2({width}, {width})"


def disc(radius, z, depth=0.0, k=4):
    r = f"({num(radius)} * sqrt({R(k)}))"
    a = f"({R(k + 1)} * 6.2832)"
    dz = f" + ({R(k + 2)} - 0.5) * {num(depth)}" if depth else ""
    return f"float3({r} * cos({a}), {r} * sin({a}), {num(z)}{dz})"


def column(radius, z0, z1, k=4):
    r = f"({num(radius)} * sqrt({R(k)}))"
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3({r} * cos({a}), {r} * sin({a}), {rng(k + 2, z0, z1)})"


def cone(speed_lo, speed_hi, degrees, k=11, axis=(0, 0, 1)):
    s = rng(k, speed_lo, speed_hi)
    theta = f"({R(k + 1)} * {math.radians(degrees):.4f})"
    phi = f"({R(k + 2)} * 6.2832)"
    local = f"float3(sin({theta}) * cos({phi}), sin({theta}) * sin({phi}), cos({theta}))"
    if axis == (0, 0, 1):
        return f"{local} * {s}"
    if axis == (0, 1, 0):  # trail strips flow along +Y
        return f"float3(sin({theta}) * cos({phi}), cos({theta}), sin({theta}) * sin({phi})) * {s}"
    raise ValueError(axis)


# ── Materials: one translucent unlit sprite material per particle shape ─────────────────────────

SHAPES = {
    # Soft dot with a hot centre.
    "soft": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float a = saturate((exp(-r2 * 4.2) - 0.015) / 0.985);
float core = exp(-r2 * 22.0);
return float4(Rgb * (1.0 + core * 1.4), a * Alpha);
""",
    # Very soft wide glow (no core).
    "glow": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float a = saturate((exp(-r2 * 3.0) - 0.05) / 0.95);
return float4(Rgb, a * a * Alpha);
""",
    # Four-point twinkle star with a round glow.
    "star": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float rays = exp(-abs(p.x) * 26.0) * exp(-abs(p.y) * 2.6) + exp(-abs(p.y) * 26.0) * exp(-abs(p.x) * 2.6);
float diag = 0.35 * (exp(-abs(p.x - p.y) * 30.0) + exp(-abs(p.x + p.y) * 30.0)) * exp(-r2 * 7.0);
float halo = exp(-r2 * 9.0);
float a = saturate(rays + diag + halo * 0.8) * saturate(1.0 - r2);
return float4(Rgb * (1.0 + (rays + halo) * 1.2), a * Alpha);
""",
    # Faceted crystal shard, long axis on V (velocity aligned).
    "shard": """
float2 p = (UV - 0.5) * 2.0;
float d = abs(p.x) / 0.42 + abs(p.y + 0.12 * sign(p.y)) / 0.98;
float a = 1.0 - smoothstep(0.86, 1.0, d);
float facet = p.x > 0.0 ? 1.25 : 0.72;
float edge = smoothstep(0.62, 0.95, d) * a;
float spine = exp(-abs(p.x) * 30.0) * a;
return float4(Rgb * facet + float3(1.0, 1.0, 1.0) * (edge * 0.9 + spine * 0.7), a * Alpha);
""",
    # Shard with a per-particle rainbow hue.
    "prism": """
float2 p = (UV - 0.5) * 2.0;
float d = abs(p.x) / 0.42 + abs(p.y + 0.12 * sign(p.y)) / 0.98;
float a = 1.0 - smoothstep(0.86, 1.0, d);
float h = frac(Rnd * 1.618 + p.y * 0.25);
float3 hue = saturate(abs(frac(h + float3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0);
float facet = p.x > 0.0 ? 1.25 : 0.75;
float edge = smoothstep(0.6, 0.95, d) * a;
return float4(lerp(Rgb, hue * 1.6, 0.7) * facet + edge, a * Alpha);
""",
    # Soft capsule streak, long axis on V.
    "streak": """
float2 p = (UV - 0.5) * 2.0;
float w = exp(-p.x * p.x * 18.0);
float l = 1.0 - smoothstep(0.35, 1.0, abs(p.y));
float core = exp(-p.x * p.x * 90.0) * l;
return float4(Rgb * (1.0 + core * 1.5), saturate(w * l) * Alpha);
""",
    # Billowy smoke puff: value-noise fbm, varied per particle.
    "smoke": """
float2 p = (UV - 0.5) * 2.0; float r2 = dot(p, p);
float2 q = UV * 3.0 + Rnd * 17.0;
float n = 0.0; float amp = 0.55;
for (int i = 0; i < 4; ++i) {
  float2 c = floor(q); float2 f = frac(q); f = f * f * (3.0 - 2.0 * f);
  float a00 = frac(sin(dot(c, float2(127.1, 311.7))) * 43758.5453);
  float a10 = frac(sin(dot(c + float2(1, 0), float2(127.1, 311.7))) * 43758.5453);
  float a01 = frac(sin(dot(c + float2(0, 1), float2(127.1, 311.7))) * 43758.5453);
  float a11 = frac(sin(dot(c + float2(1, 1), float2(127.1, 311.7))) * 43758.5453);
  n += amp * lerp(lerp(a00, a10, f.x), lerp(a01, a11, f.x), f.y);
  q *= 2.03; amp *= 0.5;
}
float body = saturate((exp(-r2 * 3.2) - 0.04) / 0.96);
float a = saturate(body * (n * 1.6 - 0.35));
return float4(Rgb * (0.65 + n * 0.6), a * Alpha);
""",
    # Thin ring (pulse and sigil rings, seen from above).
    "ring": """
float2 p = (UV - 0.5) * 2.0; float r = length(p);
float band = exp(-pow((r - 0.86) / 0.045, 2.0));
float inner = 0.35 * exp(-pow((r - 0.70) / 0.018, 2.0));
float ticks = 0.55 * exp(-pow((r - 0.78) / 0.03, 2.0)) * step(0.82, frac(atan2(p.y, p.x) * 3.8197));
float a = saturate(band + inner + ticks) * step(r, 1.0);
return float4(Rgb * (1.0 + band * 0.8), a * Alpha);
""",
    # Bubble: rim with a highlight.
    "bubble": """
float2 p = (UV - 0.5) * 2.0; float r = length(p);
float rim = exp(-pow((r - 0.8) / 0.12, 2.0));
float fill = 0.12 * step(r, 0.8);
float spot = exp(-dot(p - float2(-0.32, 0.34), p - float2(-0.32, 0.34)) * 40.0);
float a = saturate(rim + fill + spot) * step(r, 1.0);
return float4(Rgb * (0.9 + rim * 0.5) + spot, a * Alpha);
""",
}


def material(shape):
    folder = ROOT + "/Materials"
    name = "M_Cos_" + shape
    path = f"{folder}/{name}"
    unreal.EditorAssetLibrary.make_directory(folder)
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
    tint = lib.create_material_expression(asset, unreal.MaterialExpressionParticleColor, -900, 140)
    rand = lib.create_material_expression(asset, unreal.MaterialExpressionParticleRandom, -900, 300)
    node = lib.create_material_expression(asset, unreal.MaterialExpressionCustom, -560, 0)
    node.set_editor_property("description", name)
    node.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT4)
    pins = []
    for pin_name in ("UV", "Rgb", "Alpha", "Rnd"):
        pin = unreal.CustomInput()
        pin.set_editor_property("input_name", pin_name)
        pins.append(pin)
    node.set_editor_property("inputs", pins)
    node.set_editor_property("code", SHAPES[shape])
    links = [(uv, "", "UV"), (tint, "", "Rgb"), (tint, "A", "Alpha"), (rand, "", "Rnd")]
    for source, output, pin_name in links:
        if not lib.connect_material_expressions(source, output, node, pin_name):
            raise RuntimeError(f"{name}: could not connect {pin_name}")
    for y, channels, prop in [(0, "rgb", unreal.MaterialProperty.MP_EMISSIVE_COLOR), (140, "a", unreal.MaterialProperty.MP_OPACITY)]:
        mask = lib.create_material_expression(asset, unreal.MaterialExpressionComponentMask, -240, y)
        for c in "rgba":
            mask.set_editor_property(c, c in channels)
        if not lib.connect_material_expressions(node, "", mask, "") or not lib.connect_material_property(mask, "", prop):
            raise RuntimeError(f"{name}: could not connect {channels}")
    lib.recompile_material(asset)
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return asset.get_path_name()


_MATERIALS = {}


def material_path(shape):
    if shape not in _MATERIALS:
        _MATERIALS[shape] = material(shape)
    return _MATERIALS[shape]


# ── Emitter and system authoring ────────────────────────────────────────────────────────────────

PS, PU, EU = "ParticleSpawnScript", "ParticleUpdateScript", "EmitterUpdateScript"


def build_emitter(system, spec, seed):
    """spec keys: name, shape, rate, window (t0, t1), bursts [(t, n)], life (lo, hi), pos (hlsl float3),
    vel (hlsl float3), gravity, drag, curl (strength, frequency), vortex (amount, pull), attract (strength,
    radius), spin (deg/s), size (hlsl float2), color (hlsl float4), align ('velocity'), orbit (update
    position/velocity expressions), sort."""
    name = spec["name"]
    call("AddEmitter", system=system, templateEmitter=ref(FOUNTAIN), emitterName=name)
    e = Emitter(system, name)
    data = json.loads(call("GetEmitterData", emitterRef=e.ref)["propertyValues"])
    data.update({"bLocalSpace": True, "bDeterminism": True, "RandomSeed": seed})
    call("SetEmitterData", emitter=e.ref, emitterData={"propertyValues": json.dumps(data)})

    e.set(EU, "EmitterState", "Loop Duration", F(60))
    t0, t1 = spec.get("window", (0.0, 0.0))
    rate = spec.get("rate", 0.0)
    e.set(EU, "SpawnRate", "SpawnRate", X(f"(Emitter.Age >= {num(t0)} && Emitter.Age < {num(t1)}) ? {num(rate)} : 0.0"))
    previous = "SpawnRate"
    for t, count in spec.get("bursts", []):
        module = e.add(EU, previous, "Emitter/SpawnBurst_Instantaneous")
        e.set(EU, module, "Spawn Count", {"struct": {"refPath": "/Script/Niagara.NiagaraInt32"}, "value": {"value": int(count)}})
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
    e.parameters(PS, "AddVelocity", [
        ("Particles.Position", "position", spec.get("pos", "float3(0, 0, 0)")),
        ("Particles.Velocity", "vec3", spec.get("vel", "float3(0, 0, 0)")),
    ])

    g = spec.get("gravity", 0.0)
    e.set(PU, "GravityForce", "Gravity", V3(0, 0, g))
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
    entries = [("Particles.Color", "color", spec["color"]), ("Particles.SpriteSize", "vec2", spec["size"])]
    if "orbit" in spec:
        entries += [("Particles.Position", "position", spec["orbit"][0]), ("Particles.Velocity", "vec3", spec["orbit"][1])]
    e.parameters(PU, "SolveForcesAndVelocity", entries)
    if spec.get("spin"):
        module = e.add(PU, "SolveForcesAndVelocity", "Update/Orientation/SpriteRotationRate")
        e.set(PU, module, "Rotation Rate", F(spec["spin"]))

    props = {"Material": {"refPath": material_path(spec["shape"])}}
    if spec.get("align") == "velocity":
        props["Alignment"] = "VelocityAligned"
    call("SetRendererData", renderer=dict(e.ref, rendererIndex=0), rendererData={"propertyValues": json.dumps(props)})
    return e


def build_system(element):
    folder = f"{ROOT}/{element['group']}"
    name = "NS_" + element["system"]
    path = f"{folder}/{name}"
    unreal.EditorAssetLibrary.make_directory(folder)
    if unreal.EditorAssetLibrary.does_asset_exist(path):
        unreal.EditorAssetLibrary.delete_asset(path)
    created = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, folder, unreal.NiagaraSystem, unreal.NiagaraSystemFactoryNew())
    if created is None:
        # Unattended editors refuse to replace an existing package: clear Content/CosmeticVFX/<group> on disk
        # before launching (the bake launcher does this) rather than editing a stale system in place.
        raise RuntimeError(f"{path} already exists and could not be replaced; delete it on disk and re-run")
    system = ref(path)
    for index, spec in enumerate(element["emitters"]):
        build_emitter(system, spec, element["seed"] + index * 101)
    state = call("GetSystemCompileState", system=system)
    text = json.dumps(state)
    unreal.log(f"COSMETIC_COMPILE {name} {text[:600]}")
    if '"bHasErrors": true' in text or "Error" in str((state or {}).get("aggregateStatus", "") if isinstance(state, dict) else ""):
        raise RuntimeError(f"{name} failed to compile: {text[:1500]}")
    asset = unreal.EditorAssetLibrary.load_asset(path)
    asset.set_editor_property("determinism", True)
    asset.set_editor_property("random_seed", element["seed"])
    unreal.EditorAssetLibrary.save_loaded_asset(asset, False)
    return path


# ── Element recipes ─────────────────────────────────────────────────────────────────────────────
# Side views: the frame spans +-50 units, horizontal = Y, vertical = Z, the source sits near Z = -36 so the lick
# rises through the cell. Top views: the ring lies in XY with radius ~34. Strips: 400 x 100 units, flow along +Y.

def yz_disc(radius, cz, k=4):
    r = f"({num(radius)} * sqrt({R(k)}))"
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3(0.0, {r} * cos({a}), {num(cz)} + {r} * sin({a}))"


def yz_radial(lo, hi, k=11):
    s = rng(k, lo, hi)
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3(0.0, cos({a}), sin({a})) * {s}"


def ring_spawn(r_lo, r_hi, z0, z1, k=4):
    r = rng(k, r_lo, r_hi)
    a = f"({R(k + 1)} * 6.2832)"
    return f"float3({r} * cos({a}), {r} * sin({a}), {rng(k + 2, z0, z1)})", r, a


def spiral_velocity(a, tangential, up, k=11):
    vt = rng(k, *tangential)
    vz = rng(k + 1, *up)
    return f"float3(-sin({a}) * {vt}, cos({a}) * {vt}, {vz})"


def orbit(r_lo, r_hi, w_lo, w_hi, wobble=2.0, k=30):
    """Analytic orbit in the XY plane: (spawn position, update position, update velocity)."""
    a0 = f"({R(k)} * 6.2832)"
    w = rng(k + 1, w_lo, w_hi)
    base = rng(k + 2, r_lo, r_hi)
    rr = f"({base} + {num(wobble)} * sin(Particles.Age * 9.0 + {R(k + 3)} * 6.283))"
    a = f"({a0} + {w} * Particles.Age)"
    spawn = f"float3({base} * cos({a0}), {base} * sin({a0}), 0.0)"
    position = f"float3({rr} * cos({a}), {rr} * sin({a}), 0.0)"
    velocity = f"float3(-sin({a}), cos({a}), 0.0) * {rr} * {w}"
    return spawn, position, velocity


def bolt_path(z0, z1, rate_hz, spread, salt=0.0, u_range=(0.0, 1.0)):
    """A point on a jagged bolt whose shape changes rate_hz times per second (side view), and the path's
    tangent so velocity-aligned streaks join into one continuous bolt."""
    seed = f"(floor(Emitter.Age * {num(rate_hz)}) + {num(salt)})"
    u = rng(1, *u_range)
    base = f"((frac(abs(sin({seed} * 12.9898)) * 43758.5453) - 0.5) * {num(spread)})"
    a1, a2, a3 = f"({u} * 11.0 + {seed} * 5.1)", f"({u} * 27.0 + {seed} * 2.3)", f"({u} * 61.0 + {seed} * 7.7)"
    jag = f"(7.0 * sin({a1}) + 4.0 * sin({a2}) + 2.0 * sin({a3}))"
    djag = f"(77.0 * cos({a1}) + 108.0 * cos({a2}) + 122.0 * cos({a3}))"
    fan = f"(0.35 + {u} * 0.9)"
    position = f"float3(0.0, {base} + {jag} * {fan}, {num(z0)} + {u} * {num(z1 - z0)})"
    tangent = f"float3(0.0, {djag} * {fan} + {jag} * 0.9, {num(z1 - z0)}) * 0.004"
    return position, tangent


def helix(r_lo, r_hi, z0, z1, w_lo, w_hi, life, grow=0.6, k=60):
    """Analytic rising spiral (spawn position, update position, update velocity): each particle climbs from
    z0 to z1 over its life while circling the column, so streaks read as spiral strands from the side."""
    a0 = f"({R(k)} * 6.2832)"
    w = rng(k + 1, w_lo, w_hi)
    r0 = rng(k + 2, r_lo, r_hi)
    t = "Particles.NormalizedAge"
    r = f"({r0} * (1.0 + {num(grow)} * {t}))"
    z = f"({num(z0)} + {num(z1 - z0)} * {t} * (1.5 - 0.5 * {t}))"
    a = f"({a0} + {w} * Particles.Age)"
    spawn = f"float3({r0} * cos({a0}), {r0} * sin({a0}), {num(z0)})"
    position = f"float3({r} * cos({a}), {r} * sin({a}), {z})"
    climb = (z1 - z0) / life
    velocity = f"float3(-sin({a}) * {r} * {w}, cos({a}) * {r} * {w}, {num(climb)} * (1.5 - {t}))"
    return spawn, position, velocity


def hot(rgb, gain):
    return scale(rgb, gain)


MOTIF = {
    "A01": "fizz", "A02": "swirl", "A03": "frost", "A04": "flame", "A05": "volt", "A06": "fizz", "A07": "flame",
    "A08": "swirl", "A09": "void", "A10": "frost", "A11": "flame", "A12": "void", "A13": "flame", "A14": "swirl",
}


def body_emitters(item_id, light, deep):
    """The aura's motif lick: a tall element rising from z = -42 to the top of the cell within ~0.95 s."""
    L, D, W = linear(light), linear(deep), WHITE
    motif = MOTIF[item_id]
    if motif == "flame":
        dark = item_id == "A13"  # Eclipse: a dark corona under gold tongues
        tongue = L if dark else D
        return [
            {"name": "Body", "shape": "smoke" if dark else "soft", "align": "velocity", "rate": 110, "window": (0, 0.3),
             "life": (0.55, 0.66), "pos": disc(8, -40, 3), "vel": cone(110, 150, 10), "gravity": 70, "drag": 1.6,
             "curl": (360, 30), "size": size_curve([(0, 0.5), (0.25, 1.0), (1, 0.45)], 22, 30, stretch=(30, 42)),
             "color": colour([(0, hot(D, 1.15)), (1, hot(D, 0.5))], envelope(0.1, 0.4, 0.8 if dark else 0.55))},
            {"name": "Tongues", "shape": "soft", "align": "velocity", "rate": 380, "window": (0, 0.32), "life": (0.45, 0.6),
             "pos": disc(6, -42, 2), "vel": cone(170, 230, 7), "gravity": 110, "drag": 2.0, "curl": (600, 30),
             "size": size_curve([(0, 0.7), (0.15, 1.0), (0.6, 0.55), (1, 0.12)], 13, 19, stretch=(24, 34)),
             "color": colour([(0, hot(W, 2.0)), (0.2, hot(L, 1.5)), (0.6, hot(tongue, 1.1)), (1, hot(tongue, 0.6))],
                             envelope(0.05, 0.55, 0.95))},
            {"name": "Core", "shape": "soft", "align": "velocity", "rate": 200, "window": (0, 0.3), "life": (0.25, 0.36),
             "pos": disc(4, -42, 2), "vel": cone(140, 180, 5), "gravity": 80, "drag": 1.4, "curl": (300, 30),
             "size": size_curve([(0, 1.0), (1, 0.35)], 10, 14, stretch=(18, 26)),
             "color": colour([(0, hot(W, 2.6)), (1, hot(L, 1.7))], envelope(0.04, 0.45, 1.0))},
            {"name": "Embers", "shape": "soft", "rate": 40, "window": (0, 0.15), "bursts": [(0.04, 10)], "life": (0.6, 0.8),
             "pos": disc(9, -36, 5), "vel": cone(130, 190, 24), "gravity": 30, "drag": 1.4, "curl": (260, 22),
             "size": size_curve([(0, 1.0), (1, 0.35)], 1.8, 3.0),
             "color": colour([(0, hot(W, 2.3)), (0.4, hot(L, 1.6)), (1, hot(tongue, 1.1))], envelope(0.04, 0.6, 1.0, flicker=0.35))},
        ]
    if motif == "fizz":
        return [
            {"name": "Puffs", "shape": "soft", "rate": 60, "window": (0, 0.35), "life": (0.5, 0.62),
             "pos": disc(8, -38, 3), "vel": cone(80, 120, 14), "drag": 1.6, "curl": (300, 34),
             "size": size_curve([(0, 0.4), (0.3, 1.0), (1, 0.6)], 18, 26),
             "color": colour([(0, hot(L, 1.0)), (1, hot(D, 0.6))], envelope(0.1, 0.4, 0.45))},
            {"name": "Stars", "shape": "star", "rate": 130, "window": (0, 0.38), "life": (0.45, 0.6),
             "pos": disc(8, -40, 3), "vel": cone(190, 260, 18), "gravity": -120, "drag": 1.3, "spin": 220,
             "size": size_curve([(0, 0.0), (0.12, 1.0), (0.6, 0.85), (1, 0.0)], 8, 13),
             "color": colour([(0, hot(W, 2.1)), (0.4, hot(L, 1.5)), (1, hot(D, 1.1))], envelope(0.03, 0.7, 1.0, flicker=0.25))},
            {"name": "Flecks", "shape": "soft", "rate": 200, "window": (0, 0.38), "life": (0.35, 0.55),
             "pos": disc(7, -40, 3), "vel": cone(200, 300, 26), "gravity": -200, "drag": 1.5,
             "size": size_curve([(0, 1.0), (1, 0.2)], 2.0, 3.2),
             "color": colour([(0, hot(W, 2.4)), (1, hot(L, 1.6))], envelope(0.03, 0.6, 1.0))},
        ]
    if motif == "swirl":
        out = []
        mist_spawn, mist_pos, mist_vel = helix(6, 10, -40, 20, 3.0, 4.0, 0.6, grow=0.8, k=70)
        out.append({"name": "Mist", "shape": "soft", "rate": 60, "window": (0, 0.36), "life": (0.55, 0.65),
                    "pos": mist_spawn, "orbit": (mist_pos, mist_vel),
                    "size": size_curve([(0, 0.4), (0.3, 1.0), (1, 0.8)], 18, 26),
                    "color": colour([(0, hot(D, 0.9)), (1, hot(D, 0.5))], envelope(0.1, 0.4, 0.42))})
        tones = [("StrandsA", L, 150, 60), ("StrandsB", D, 150, 80)] if item_id == "A14" else [("Strands", L, 280, 60)]
        for name, tone, rate, k in tones:
            spawn, pos, vel = helix(12, 17, -42, 40, 10.0, 13.0, 0.55, grow=0.5, k=k)
            out.append({"name": name, "shape": "streak", "align": "velocity", "rate": rate, "window": (0, 0.4),
                        "life": (0.48, 0.58), "pos": spawn, "orbit": (pos, vel),
                        "size": size_curve([(0, 0.4), (0.15, 1.0), (1, 0.35)], 2.6, 3.8, stretch=(12, 20)),
                        "color": colour([(0, hot(W, 1.9)), (0.3, hot(tone, 1.4)), (1, hot(tone, 0.9))],
                                        envelope(0.05, 0.55, 0.95))})
        if item_id == "A08":
            out.append({"name": "Bubbles", "shape": "bubble", "rate": 34, "window": (0, 0.4), "life": (0.5, 0.58),
                        "pos": disc(12, -36, 6), "vel": cone(80, 120, 14), "drag": 1.2, "curl": (300, 30),
                        "size": size_curve([(0, 0.0), (0.2, 1.0), (0.85, 1.1), (1, 1.4)], 4, 7),
                        "color": colour([(0, hot(W, 1.2)), (1, hot(L, 1.0))], envelope(0.1, 0.85, 0.9))})
        if item_id == "A14":
            out.append({"name": "Stars", "shape": "star", "rate": 50, "window": (0, 0.42), "life": (0.35, 0.5),
                        "pos": column(18, -34, 30), "vel": cone(20, 40, 40), "spin": 160,
                        "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 4.5, 7),
                        "color": colour([(0, hot(W, 2.0)), (1, hot(L, 1.5))], envelope(0.05, 0.6, 1.0))})
        return out
    if motif == "frost":
        return [
            {"name": "Mist", "shape": "soft", "rate": 55, "window": (0, 0.36), "life": (0.5, 0.62),
             "pos": disc(12, -38, 4), "vel": cone(70, 110, 22), "drag": 1.4, "curl": (240, 34),
             "size": size_curve([(0, 0.4), (0.35, 1.0), (1, 0.8)], 20, 28),
             "color": colour([(0, hot(L, 0.95)), (1, hot(D, 0.55))], envelope(0.12, 0.4, 0.38))},
            {"name": "Shards", "shape": "prism" if item_id == "A10" else "shard", "align": "velocity",
             "rate": 85, "window": (0, 0.38), "life": (0.5, 0.6),
             "pos": disc(12, -40, 3), "vel": cone(150, 225, 24), "gravity": 30, "drag": 1.8,
             "size": size_curve([(0, 0.0), (0.12, 1.0), (0.75, 0.9), (1, 0.0)], 4.5, 6.5, stretch=(12, 19)),
             "color": colour([(0, hot(W, 1.6)), (0.3, hot(L, 1.3)), (1, hot(D, 1.05))], envelope(0.04, 0.7, 1.0))},
            {"name": "Glints", "shape": "star", "rate": 55, "window": (0, 0.42), "life": (0.25, 0.4),
             "pos": column(14, -34, 34), "vel": cone(15, 30, 40), "spin": 140,
             "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 4.5, 7.5),
             "color": colour([(0, hot(W, 2.2)), (1, hot(L, 1.6))], envelope(0.05, 0.6, 1.0))},
        ]
    if motif == "volt":
        trunk_pos, trunk_dir = bolt_path(-44, 44, 14, 22)
        branch_pos, branch_dir = bolt_path(-8, 40, 14, 44, salt=37.0)
        return [
            {"name": "Glow", "shape": "glow", "rate": 40, "window": (0, 0.5), "life": (0.3, 0.42),
             "pos": column(5, -30, 20), "size": size_curve([(0, 0.6), (0.4, 1.0), (1, 0.7)], 34, 46),
             "color": colour([(0, hot(L, 1.0)), (1, hot(D, 0.6))], envelope(0.15, 0.3, 0.42))},
            {"name": "Halo", "shape": "soft", "rate": 900, "window": (0, 0.5), "life": (0.05, 0.08),
             "pos": trunk_pos, "size": size_curve([(0, 1.0), (1, 0.7)], 7, 10),
             "color": colour([(0, hot(L, 1.2)), (1, hot(D, 0.9))], envelope(0.01, 0.4, 0.35))},
            {"name": "Bolt", "shape": "streak", "align": "velocity", "rate": 1700, "window": (0, 0.5), "life": (0.05, 0.08),
             "pos": trunk_pos, "vel": trunk_dir, "size": size_curve([(0, 1.0), (1, 0.7)], 2.6, 3.4, stretch=(7, 10)),
             "color": colour([(0, hot(W, 2.8)), (1, hot(L, 1.9))], envelope(0.01, 0.4, 1.0))},
            {"name": "Branch", "shape": "streak", "align": "velocity", "rate": 700, "window": (0, 0.5), "life": (0.05, 0.07),
             "pos": branch_pos, "vel": branch_dir, "size": size_curve([(0, 1.0), (1, 0.6)], 1.8, 2.4, stretch=(5, 8)),
             "color": colour([(0, hot(W, 2.3)), (1, hot(L, 1.6))], envelope(0.01, 0.4, 0.9))},
            {"name": "Sparks", "shape": "soft", "rate": 90, "window": (0, 0.5), "life": (0.2, 0.34),
             "pos": column(10, -34, 30), "vel": cone(150, 240, 75), "gravity": -260, "drag": 1.2,
             "size": size_curve([(0, 1.0), (1, 0.2)], 2.0, 3.0),
             "color": colour([(0, hot(W, 2.4)), (1, hot(L, 1.6))], envelope(0.03, 0.6, 1.0))},
        ]
    # void
    nebula = item_id == "A12"
    smoke_from = hot(L, 0.75) if nebula else hot(D, 1.0)
    smoke_to = hot(D, 0.9) if nebula else hot(D, 0.45)
    wisp_spawn, wisp_pos, wisp_vel = helix(10, 15, -40, 36, 5.0, 7.0, 0.55, grow=-0.35, k=80)
    return [
        {"name": "Smoke", "shape": "smoke", "rate": 70, "window": (0, 0.36), "life": (0.55, 0.64),
         "pos": column(16, -40, 10), "vel": cone(40, 70, 30), "drag": 1.2, "vortex": (300, 0), "attract": (90, 80),
         "size": size_curve([(0, 0.4), (0.3, 1.0), (1, 1.15)], 20, 30),
         "color": colour([(0, smoke_from), (1, smoke_to)], envelope(0.12, 0.45, 0.6 if nebula else 0.82))},
        {"name": "Wisps", "shape": "streak", "align": "velocity", "rate": 150, "window": (0, 0.4), "life": (0.48, 0.58),
         "pos": wisp_spawn, "orbit": (wisp_pos, wisp_vel),
         "size": size_curve([(0, 0.3), (0.2, 1.0), (1, 0.4)], 2.4, 3.4, stretch=(11, 18)),
         "color": colour([(0, hot(L, 1.6)), (1, hot(D, 1.1))], envelope(0.05, 0.55, 0.92))},
        {"name": "Motes", "shape": "star", "rate": 60, "window": (0, 0.42), "life": (0.35, 0.5),
         "pos": column(18, -34, 34), "vel": cone(12, 28, 60), "spin": 150,
         "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 4, 7),
         "color": colour([(0, hot(W, 2.0)), (1, hot(L, 1.5))], envelope(0.05, 0.6, 1.0))},
    ]


def ring_emitters(item_id, light, deep):
    L, D, W = linear(light), linear(deep), WHITE
    motif = MOTIF[item_id]
    mote_spawn, mote_pos, mote_vel = orbit(31, 37, 2.4, 3.4, k=30)
    comet_spawn, comet_pos, comet_vel = orbit(28, 36, 3.6, 4.4, wobble=1.0, k=40)
    out = [
        {"name": "Floor", "shape": "glow", "bursts": [(0.0, 1)], "life": (1.58, 1.58),
         "size": size_curve([(0, 0.9), (0.5, 1.0), (1, 0.95)], 66, 66),
         "color": colour([(0, hot(D, 0.8)), (1, hot(L, 0.6))], envelope(0.2, 0.6, 0.38))},
        {"name": "Sigil", "shape": "ring", "bursts": [(0.0, 1)], "life": (1.58, 1.58), "spin": 25,
         "size": size_curve([(0, 0.92), (0.5, 1.0), (1, 0.96)], 74, 74),
         "color": colour([(0, hot(D, 1.15)), (1, hot(L, 1.0))], envelope(0.12, 0.75, 0.78))},
        {"name": "Pulse", "shape": "ring", "bursts": [(0.0, 1), (0.8, 1)], "life": (0.75, 0.75),
         "size": size_curve([(0, 0.45), (1, 1.25)], 70, 70),
         "color": colour([(0, hot(L, 1.5)), (1, hot(D, 1.0))], envelope(0.05, 0.3, 0.85))},
        {"name": "Motes", "shape": "soft", "rate": 240, "window": (0, 1.0), "life": (0.35, 0.55),
         "pos": mote_spawn, "orbit": (mote_pos, mote_vel),
         "size": size_curve([(0, 0.5), (0.2, 1.0), (1, 0.2)], 2.5, 4.5),
         "color": colour([(0, hot(W, 2.0)), (0.4, hot(L, 1.5)), (1, hot(D, 1.0))], envelope(0.05, 0.5, 1.0))},
        {"name": "Comets", "shape": "streak", "align": "velocity", "rate": 28, "window": (0, 1.0), "life": (0.5, 0.6),
         "pos": comet_spawn, "orbit": (comet_pos, comet_vel),
         "size": size_curve([(0, 0.4), (0.2, 1.0), (1, 0.6)], 2.4, 3.4, stretch=(12, 20)),
         "color": colour([(0, hot(W, 2.0)), (1, hot(L, 1.4))], envelope(0.08, 0.5, 1.0))},
    ]
    annulus = f"float3({rng(50, 22, 42)} * cos({R(51)} * 6.2832), {rng(50, 22, 42)} * sin({R(51)} * 6.2832), 0.0)"
    if motif == "flame":
        pos, _, a = ring_spawn(32, 36, 0, 0, k=52)
        out.append({"name": "Licks", "shape": "soft", "rate": 140, "window": (0, 1.1), "life": (0.3, 0.45),
                    "pos": pos, "vel": f"float3(cos({a}), sin({a}), 0.0) * {rng(56, 14, 30)}", "curl": (200, 30),
                    "size": size_curve([(0, 0.6), (0.2, 1.0), (1, 0.2)], 6, 10),
                    "color": colour([(0, hot(W, 1.9)), (0.3, hot(L, 1.4)), (1, hot(D, 0.9))], envelope(0.05, 0.5, 0.9))})
    elif motif == "frost":
        pos, _, a = ring_spawn(26, 38, 0, 0, k=52)
        out.append({"name": "Shards", "shape": "prism" if item_id == "A10" else "shard", "align": "velocity", "rate": 40,
                    "window": (0, 1.1), "life": (0.4, 0.5), "pos": pos,
                    "vel": f"float3(cos({a}), sin({a}), 0.0) * {rng(56, 8, 16)}",
                    "size": size_curve([(0, 0.0), (0.2, 1.0), (0.8, 0.9), (1, 0.0)], 3, 4.5, stretch=(8, 12)),
                    "color": colour([(0, hot(W, 1.5)), (1, hot(L, 1.2))], envelope(0.05, 0.7, 1.0))})
    elif motif == "volt":
        seed = "floor(Emitter.Age * 12.0)"
        u = R(1)
        ang = f"(({u} * 1.6) + frac(abs(sin({seed} * 7.13)) * 43758.5453) * 6.2832)"
        rad = f"(34.0 + 3.0 * sin({u} * 23.0 + {seed} * 3.7) + 1.6 * sin({u} * 57.0 + {seed}))"
        out.append({"name": "Arc", "shape": "soft", "rate": 2400, "window": (0, 1.1), "life": (0.04, 0.07),
                    "pos": f"float3({rad} * cos({ang}), {rad} * sin({ang}), 0.0)",
                    "size": size_curve([(0, 1.0), (1, 0.6)], 2.6, 3.6),
                    "color": colour([(0, hot(W, 2.6)), (1, hot(L, 1.8))], envelope(0.01, 0.4, 1.0))})
    elif item_id == "A08":
        out.append({"name": "Bubbles", "shape": "bubble", "rate": 22, "window": (0, 1.1), "life": (0.4, 0.5),
                    "pos": annulus, "size": size_curve([(0, 0.0), (0.25, 1.0), (0.85, 1.05), (1, 1.3)], 3, 5),
                    "color": colour([(0, hot(W, 1.2)), (1, hot(L, 1.0))], envelope(0.1, 0.85, 0.85))})
    else:
        out.append({"name": "Stars", "shape": "star", "rate": 34, "window": (0, 1.1), "life": (0.3, 0.45),
                    "pos": annulus, "spin": 160, "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 3.5, 6),
                    "color": colour([(0, hot(W, 2.0)), (1, hot(L, 1.5))], envelope(0.05, 0.6, 1.0))})
    return out


def shared_elements():
    W = WHITE
    trace = "float3(0.0, 9.0 * sin(Emitter.Age * 14.0), -42.0 + Emitter.Age * 240.0)"
    return {
        "glow": (1.2, [
            {"name": "Wide", "shape": "glow", "bursts": [(0.0, 1)], "life": (1.18, 1.18),
             "size": size_curve([(0, 0.75), (0.5, 1.0), (1, 0.85)], 92, 92),
             "color": colour([(0, W), (1, W)], envelope(0.25, 0.55, 0.9))},
            {"name": "Heart", "shape": "soft", "bursts": [(0.0, 1)], "life": (1.18, 1.18),
             "size": size_curve([(0, 0.8), (0.5, 1.0), (1, 0.9)], 40, 40),
             "color": colour([(0, hot(W, 1.2)), (1, W)], envelope(0.25, 0.55, 0.5))},
        ]),
        "sparkle": (0.6, [
            {"name": "Star", "shape": "star", "bursts": [(0.0, 1)], "life": (0.58, 0.58), "spin": 140,
             "size": size_curve([(0, 0.0), (0.22, 1.0), (1, 0.0)], 78, 78),
             "color": colour([(0, hot(W, 1.6)), (1, W)], envelope(0.02, 0.5, 1.0))},
            {"name": "Glints", "shape": "star", "bursts": [(0.08, 4)], "life": (0.25, 0.35),
             "pos": yz_disc(30, 0), "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 12, 18),
             "color": colour([(0, hot(W, 1.8)), (1, W)], envelope(0.05, 0.5, 1.0))},
        ]),
        "smoke": (1.4, [
            {"name": "Puffs", "shape": "smoke", "bursts": [(0.0, 10)], "rate": 30, "window": (0, 0.25),
             "life": (0.85, 1.1), "pos": yz_disc(10, 0), "vel": yz_radial(8, 20), "curl": (120, 30),
             "size": size_curve([(0, 0.5), (1, 1.3)], 34, 46),
             "color": colour([(0, hot(W, 0.95)), (1, hot(W, 0.85))], envelope(0.1, 0.35, 0.65))},
        ]),
        "wisp": (0.7, [
            {"name": "Trace", "shape": "soft", "rate": 700, "window": (0, 0.32), "life": (0.14, 0.3),
             "pos": trace, "vel": "float3(0.0, 0.0, 10.0)", "size": size_curve([(0, 1.0), (1, 0.0)], 3.0, 4.5),
             "color": colour([(0, hot(W, 1.6)), (1, W)], envelope(0.02, 0.3, 0.95))},
            {"name": "Head", "shape": "soft", "rate": 90, "window": (0, 0.32), "life": (0.1, 0.16),
             "pos": trace, "size": size_curve([(0, 1.0), (1, 0.6)], 9, 12),
             "color": colour([(0, hot(W, 2.0)), (1, W)], envelope(0.05, 0.4, 0.8))},
        ]),
        "bolt": (0.35, [
            {"name": "Glow", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.3, 0.3),
             "size": size_curve([(0, 0.8), (0.3, 1.0), (1, 0.9)], 70, 70),
             "color": colour([(0, W), (1, W)], envelope(0.05, 0.3, 0.4))},
            {"name": "Halo", "shape": "soft", "rate": 1200, "window": (0, 0.2), "life": (0.05, 0.08),
             "pos": bolt_path(-45, 45, 16, 18)[0], "size": size_curve([(0, 1.0), (1, 0.7)], 9, 12),
             "color": colour([(0, W), (1, W)], envelope(0.01, 0.4, 0.3))},
            {"name": "Bolt", "shape": "streak", "align": "velocity", "rate": 2200, "window": (0, 0.2), "life": (0.05, 0.09),
             "pos": bolt_path(-45, 45, 16, 18)[0], "vel": bolt_path(-45, 45, 16, 18)[1],
             "size": size_curve([(0, 1.0), (1, 0.7)], 3.4, 4.4, stretch=(8, 11)),
             "color": colour([(0, hot(W, 2.4)), (1, hot(W, 1.6))], envelope(0.01, 0.4, 1.0))},
            {"name": "Branch", "shape": "streak", "align": "velocity", "rate": 900, "window": (0, 0.2), "life": (0.05, 0.08),
             "pos": bolt_path(-5, 40, 16, 44, salt=19.0)[0], "vel": bolt_path(-5, 40, 16, 44, salt=19.0)[1],
             "size": size_curve([(0, 1.0), (1, 0.5)], 2.2, 3.0, stretch=(6, 9)),
             "color": colour([(0, hot(W, 2.0)), (1, W)], envelope(0.01, 0.4, 0.9))},
        ]),
        "shard": (0.8, [
            {"name": "Shards", "shape": "shard", "align": "velocity", "bursts": [(0.0, 5)], "life": (0.7, 0.78),
             "pos": yz_disc(6, 0), "vel": yz_radial(20, 35), "drag": 2.0,
             "size": size_curve([(0, 0.0), (0.15, 1.0), (0.8, 0.95), (1, 0.0)], 9, 13, stretch=(24, 34)),
             "color": colour([(0, hot(W, 1.3)), (1, W)], envelope(0.03, 0.75, 1.0))},
            {"name": "Glints", "shape": "star", "bursts": [(0.15, 3)], "life": (0.28, 0.32),
             "pos": yz_disc(22, 0), "size": size_curve([(0, 0.0), (0.3, 1.0), (1, 0.0)], 12, 16),
             "color": colour([(0, hot(W, 1.8)), (1, W)], envelope(0.05, 0.5, 1.0))},
        ]),
        "bubble": (1.0, [
            {"name": "Bubbles", "shape": "bubble", "bursts": [(0.0, 4), (0.15, 3)], "life": (0.75, 0.85),
             "pos": yz_disc(18, -25), "vel": cone(30, 55, 25), "curl": (250, 30),
             "size": size_curve([(0, 0.0), (0.2, 1.0), (0.85, 1.05), (1, 1.35)], 7, 13),
             "color": colour([(0, W), (1, W)], envelope(0.1, 0.88, 0.9))},
        ]),
    }


TRAIL_ACCENT = {
    "T01": "soft", "T02": "shard", "T03": "bubble", "T04": "star", "T05": "shard", "T06": "bubble", "T07": "star",
    "T08": "ember", "T09": "star", "T10": "streak", "T11": "ember", "T12": "star", "T13": "shard", "T14": "star",
}


def lane(k, lanes, spacing, jitter):
    middle = (lanes - 1) / 2
    return f"((floor({R(k)} * {num(lanes)}) - {num(middle)}) * {num(spacing)} + ({R(k + 1)} - 0.5) * {num(jitter)})"


def braid(lanes=6, spacing=6.0, amp=5.0, period=150.0, k=5):
    """Strip strands: each particle rides its lane's sine path (z depends only on y), so particles of a lane
    draw one continuous wavy strand and neighbouring lanes in antiphase braid around the core."""
    index = f"floor({R(k)} * {num(lanes)})"
    z0 = f"(({index} - {num((lanes - 1) / 2)}) * {num(spacing)})"
    phase = f"({index} * 1.9 + floor({R(k + 2)} * 2.0) * 3.1416)"
    vy = rng(8, 430, 520)
    y = f"(-205.0 + {vy} * Particles.Age)"
    f = 6.2832 / period
    swell = f"(0.6 + 0.4 * sin({y} * 0.013 + {index}))"
    z = f"({z0} * (1.0 - 0.3 * Particles.NormalizedAge) + {num(amp)} * sin({y} * {f:.5f} + {phase}) * {swell})"
    position = f"float3(0.0, {y}, {z})"
    velocity = f"float3(0.0, {vy}, {num(amp * f)} * {vy} * cos({y} * {f:.5f} + {phase}) * {swell})"
    spawn = position.replace("Particles.Age", "0.0").replace("Particles.NormalizedAge", "0.0")
    return spawn, position, velocity


def braid_strands(L, D, W):
    spawn, position, velocity = braid()
    return {"name": "Strands", "shape": "streak", "align": "velocity", "rate": 1100, "window": (0, 10), "life": (0.75, 0.9),
            "pos": spawn, "orbit": (position, velocity),
            "size": size_curve([(0, 1.0), (1, 0.3)], 2.8, 4.4, stretch=(16, 26)),
            "color": colour([(0, hot(W, 1.7)), (0.25, hot(L, 1.35)), (1, hot(D, 1.0))], envelope(0.02, 0.5, 0.9))}


def flow(speed, lift="0.0"):
    return f"float3(0.0, {speed}, {lift})"


def strip_emitters(light, deep, accent, white=False, kind="trail"):
    L, D, W = (WHITE, WHITE, WHITE) if white else (linear(light), linear(deep), WHITE)
    if kind == "core":
        return [
            {"name": "Core", "shape": "soft", "rate": 1400, "window": (0, 10), "life": (0.75, 0.85),
             "pos": f"float3(0.0, -205.0, ({R(5)} + {R(6)} - 1.0) * 2.4)", "vel": flow(rng(8, 470, 500)),
             "size": size_curve([(0, 1.0), (1, 0.35)], 7, 9),
             "color": colour([(0, hot(W, 1.8)), (1, hot(W, 1.2))], envelope(0.01, 0.6, 1.0))},
        ]
    if kind == "glow":
        return [
            {"name": "Glow", "shape": "glow", "rate": 260, "window": (0, 10), "life": (0.78, 0.86),
             "pos": f"float3(0.0, -205.0, ({R(5)} - 0.5) * 10.0)", "vel": flow(rng(8, 450, 500)),
             "size": size_curve([(0, 1.0), (1, 0.7)], 50, 64),
             "color": colour([(0, W), (1, W)], envelope(0.01, 0.45, 0.45))},
        ]
    out = [
        {"name": "Haze", "shape": "glow", "rate": 170, "window": (0, 10), "life": (0.75, 0.9),
         "pos": f"float3(0.0, -205.0, ({R(5)} - 0.5) * 22.0)", "vel": flow(rng(8, 440, 500)),
         "size": size_curve([(0, 1.0), (1, 0.6)], 46, 60),
         "color": colour([(0, hot(L, 0.9)), (1, hot(D, 0.7))], envelope(0.02, 0.4, 0.3 if kind == "comet" else 0.36))},
        braid_strands(L, D, W),
        {"name": "Core", "shape": "soft", "rate": 900, "window": (0, 10), "life": (0.75, 0.85),
         "pos": f"float3(0.0, -205.0, ({R(5)} + {R(6)} - 1.0) * 6.0)", "vel": flow(rng(8, 470, 500)),
         "curl": (200, 60), "size": size_curve([(0, 1.0), (1, 0.2)], 9, 13),
         "color": colour([(0, hot(W, 2.2)), (0.3, hot(L, 1.5)), (1, hot(D, 1.0))], envelope(0.01, 0.35, 0.95))},
    ]
    shape = {"ember": "soft"}.get(accent, accent)
    spec = {"name": "Accent", "shape": shape, "rate": 60, "window": (0, 10), "life": (0.6, 0.85),
            "pos": f"float3(0.0, -205.0 + {R(4)} * 30.0, ({R(5)} - 0.5) * 60.0)",
            "vel": flow(rng(8, 300, 480), f"({R(9)} - 0.5) * 30.0"),
            "size": size_curve([(0, 0.0), (0.15, 1.0), (1, 0.3)], 5, 9),
            "color": colour([(0, hot(W, 2.0)), (1, hot(L, 1.4))], envelope(0.03, 0.6, 1.0, flicker=0.3 if accent == "ember" else 0.0))}
    if shape in ("shard", "streak"):
        spec["align"] = "velocity"
        spec["size"] = size_curve([(0, 0.0), (0.15, 1.0), (1, 0.3)], 3, 5, stretch=(9, 15))
    if shape == "star":
        spec["spin"] = 200
    out.append(spec)
    return out


def card_emitters(light, deep, accent):
    """The trail's strip emitters re-routed along an S-curve for the shop card: each particle rides the path
    from the runner's hips (right) to the tail (left) over its life, offset across the path by its lane."""
    u = "Particles.NormalizedAge"
    y = f"(16.0 - 98.0 * {u})"
    z = f"(2.0 + 22.0 * sin({u} * 4.2) * (0.3 + 0.7 * {u}) - 12.0 * {u})"
    dy = "(-98.0)"
    dz = f"(22.0 * (4.2 * cos({u} * 4.2) * (0.3 + 0.7 * {u}) + 0.7 * sin({u} * 4.2)) - 12.0)"
    length = f"sqrt({dy} * {dy} + {dz} * {dz})"
    lanes = {
        "Haze": f"(({R(5)} - 0.5) * 22.0)",
        "Strands": lane(5, 7, 3.6, 0.8),
        "Core": f"(({R(5)} + {R(6)} - 1.0) * 3.6)",
        "Accent": f"(({R(5)} - 0.5) * 26.0)",
    }
    out = []
    for spec in strip_emitters(light, deep, accent):
        spec = dict(spec)
        offset = f"({lanes[spec['name']]} * (1.0 - 0.5 * {u}) + 1.2 * sin(Particles.Age * 18.0 + {R(7)} * 6.283))"
        position = f"float3(0.0, {y} + (-{dz} / {length}) * {offset}, {z} + ({dy} / {length}) * {offset})"
        velocity = f"float3(0.0, {dy}, {dz})"
        start = position.replace(u, "0.0").replace("Particles.Age", "0.0")
        spec.update({"pos": start, "vel": "float3(0.0, 0.0, 0.0)", "orbit": (position, velocity)})
        spec.pop("curl", None)
        spec["size"] = f"({spec['size']}) * 0.55"
        spec["rate"] = spec["rate"] * 0.6
        out.append(spec)
    return out


SIDE = {"mode": "side", "width": 100.0, "size": (256, 256)}
CARD = {"mode": "side", "width": 100.0, "size": (512, 512)}
TOP = {"mode": "top", "width": 100.0, "size": (256, 256)}
STRIP = {"mode": "side", "width": 400.0, "size": (1024, 256)}
THIN = {"mode": "side", "width": 400.0, "size": (1024, 128)}


def frames(duration, count=64):
    return [(i + 0.5) / count * duration for i in range(count)]


def elements(catalog):
    out = []
    seed = 4100
    for item_id, row in sorted(catalog.items()):
        if item_id.startswith("A"):
            out.append({"name": f"body:{item_id}", "group": "Aura", "system": f"AuraBody_{item_id}", "seed": seed,
                        "emitters": body_emitters(item_id, row["light"], row["deep"]), "view": SIDE,
                        "ages": frames(1.0), "out": f"body/{item_id}"})
            out.append({"name": f"ring:{item_id}", "group": "Aura", "system": f"AuraRing_{item_id}", "seed": seed + 1,
                        "emitters": ring_emitters(item_id, row["light"], row["deep"]), "view": TOP,
                        "ages": frames(1.6), "out": f"ring/{item_id}"})
        elif item_id.startswith("T"):
            out.append({"name": f"trail:{item_id}", "group": "Trail", "system": f"TrailStrip_{item_id}", "seed": seed,
                        "emitters": strip_emitters(row["light"], row["deep"], TRAIL_ACCENT[item_id]), "view": STRIP,
                        "ages": [1.4], "out": f"trail/{item_id}"})
            out.append({"name": f"trailcard:{item_id}", "group": "Trail", "system": f"TrailCard_{item_id}", "seed": seed + 1,
                        "emitters": card_emitters(row["light"], row["deep"], TRAIL_ACCENT[item_id]), "view": CARD,
                        "ages": [1.4], "out": f"trailcard/{item_id}"})
        seed += 10
    for name, (duration, emitters) in shared_elements().items():
        out.append({"name": f"fx:{name}", "group": "Shared", "system": f"Fx_{name}", "seed": seed, "emitters": emitters,
                    "view": SIDE, "ages": frames(duration), "out": f"fx/{name}"})
        seed += 10
    for name, kind, view in [("core", "core", THIN), ("glow", "glow", STRIP), ("comet", "comet", THIN)]:
        out.append({"name": f"strip:{name}", "group": "Shared", "system": f"Strip_{name}", "seed": seed,
                    "emitters": strip_emitters("FFFFFF", "FFFFFF", "star", white=True, kind=kind), "view": view,
                    "ages": [1.4], "out": f"strip/{name}"})
        seed += 10
    return out
