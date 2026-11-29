"""HLSL for the cosmetic Niagara systems: aura wisps, trail ribbons, the orbit dial, sparks and tonics.

Each function returns the body of a Custom material node with inputs UV (sprite UV) and Age
(particle relative time, 0..1). The node returns float4(linear rgb, alpha). Every loop is unrolled
here in Python so each item compiles to straight-line code with its own constants.

Auras loop seamlessly: every time term uses an integer number of cycles per particle lifetime.
Colours come from src/shared/Progression.luau so the in-game tint, card and shop row agree.
"""

import math
import random


def linear(hex_color):
    hex_color = hex_color.lstrip("#")
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]


def f3(rgb):
    return "float3(%.4f,%.4f,%.4f)" % tuple(rgb)


def mix(a, b, t):
    return [a[i] + (b[i] - a[i]) * t for i in range(3)]


HEADER = """
float2 p = (UV - 0.5) * 2.0;
float y = -p.y;
float t = frac(Age);
const float TAU = 6.2831853;
const float RX = 0.30;
const float RY = 0.60;
const float CY = 0.0;
float3 acc = float3(0,0,0);
float aa = 0;
float ink = 0;
"""

# Composite one layer: premultiplied colour accumulation and an alpha union.
def put(alpha, color, outline=None):
    code = "{ float la = saturate(%s); acc += (%s) * la; aa = 1 - (1 - aa) * (1 - la); }\n" % (alpha, color)
    if outline:
        code += "ink = max(ink, saturate(%s));\n" % outline
    return code


FOOTER = """
// A thin dark under-stroke keeps bright layers legible over sand and snow.
float under = saturate(ink - aa) * 0.55;
float alpha = 1 - (1 - aa) * (1 - under);
float3 rgb = acc / max(aa, 1e-4);
rgb = lerp(DEEP * 0.18, rgb, saturate(aa / max(alpha, 1e-4)));
return float4(rgb, saturate(alpha));
"""


# ── Aura layers ───────────────────────────────────────────────────────────────────────────────────
# The figure stands in the centre of the sprite; its envelope is an ellipse 0.36 wide, 0.78 tall.

def halo(strength, color="LIGHT"):
    return f"""
{{
    float2 q = float2(p.x / RX, (y - CY) / RY);
    float d = length(q);
    float h = exp(-pow((d - 1.05) / 0.28, 2.0)) * ({strength * 0.7:.3f} + 0.10 * sin(TAU * t));
""" + put("h * 0.7", f"lerp(DEEP, {color}, saturate(d - 0.7))", "h * 0.5") + "}\n"


def tongues(count, height, width, sharp, rng, color_a="LIGHT", color_b="DEEP", speed=2):
    code = ""
    for i in range(count):
        x0 = -0.82 + 1.64 * (i / max(1, count - 1)) + rng.uniform(-0.05, 0.05)
        o = rng.random()
        k = speed + (i % 2)
        base = -0.86 + 0.28 * (abs(x0) ** 1.4)
        h = height * (0.65 + 0.35 * (1 - abs(x0)))
        code += f"""
{{
    float ry = y - ({base:.3f});
    float hh = {h:.3f} * (0.72 + 0.28 * sin(TAU * (t * {k} + {o:.3f})));
    float sway = 0.06 * sin(TAU * (t * {k} + {o:.3f}) + ry * 5.0) * saturate(ry);
    float w = {width:.3f} * saturate(1.0 - ry / max(hh, 0.05)) * saturate(ry * 6.0 + 0.4);
    float dx = abs(p.x - ({x0:.3f}) - sway);
    float body = (1.0 - smoothstep(w * {sharp:.2f}, w, dx)) * step(0.0, ry) * step(ry, hh);
    float core = (1.0 - smoothstep(0.0, w * 0.45, dx)) * step(0.0, ry) * saturate(1.0 - ry / max(hh * 0.8, 0.05));
    float edge = (1.0 - smoothstep(w, w * 1.35, dx)) * step(0.0, ry) * step(ry, hh * 1.05);
""" + put("body * 0.85", f"lerp({color_b}, {color_a}, saturate(1.0 - ry / max(hh, 0.05)))", "edge") + put("core * 0.9", "lerp(LIGHT, float3(1,1,1), 0.55)") + "}\n"
    return code


def fire(tongues_count, reach, speed, rng, glow=0.35):
    o = rng.random()
    # reach is in sprite units (the envelope is 0.30 wide and 0.60 tall from the centre).
    return f"""
{{
    // Distance outside the figure's envelope in sprite units. Beside the body the field is sampled lower
    // the farther out it is, so side flames lean upward like rising fire instead of pointing sideways.
    float2 q0 = float2(p.x / RX, (y - CY) / RY);
    float r0 = length(q0);
    float side = saturate(abs(q0.x) / max(r0, 0.001));
    float d0 = (r0 - 1.0) * lerp(RY, RX, side);
    float lean = max(d0, 0.0) * 0.85 * side;
    float2 q = float2(p.x / RX, (y - lean - CY) / RY);
    float r = length(q);
    float d = (r - 1.0) * lerp(RY, RX, saturate(abs(q.x) / max(r, 0.001)));
    float ang = atan2(q.y, q.x);
    float up = saturate(0.5 + 0.5 * q.y / max(r, 0.001));
    float n = 0.5 + 0.25 * sin(TAU * (2.0 * p.x + 1.3 * y - {speed} * t) + {o * 6:.3f})
                + 0.25 * sin(TAU * (3.7 * p.x - 2.1 * y - {speed + 1} * t) + {o * 11:.3f});
    float tongue = pow(0.5 + 0.5 * sin(ang * {tongues_count} + TAU * {speed} * t + n * 2.4 + {o * 4:.3f}), 1.6);
    float rch = {reach:.3f} * (0.25 + 0.75 * tongue) * (0.20 + 0.95 * up) * (0.75 + 0.25 * n);
    float mass = (1.0 - smoothstep(rch * 0.45, rch, d)) * smoothstep(-0.05, 0.005, d);
    float core = (1.0 - smoothstep(rch * 0.05, rch * 0.35, d)) * smoothstep(-0.03, 0.02, d) * tongue;
    float edge = (1.0 - smoothstep(rch, rch * 1.2 + 0.012, d)) * smoothstep(-0.07, 0.0, d);
    float inner = (1.0 - smoothstep(0.0, 0.25, -d)) * step(d, 0.0) * {glow:.3f};
""" + put("inner", "DEEP") + put("mass * 0.92", "lerp(DEEP, LIGHT, saturate(1.0 - d / max(rch, 0.01)))", "edge") + put("core * 0.8", "lerp(LIGHT, float3(1,1,1), 0.5)") + "}\n"


def sparkles(count, rng, size=0.07, radius=(1.05, 1.45), color="LIGHT", cycles=1):
    code = ""
    for i in range(count):
        a = TAU_PY * (i / count) + rng.uniform(-0.25, 0.25)
        r = rng.uniform(*radius)
        cx, cy = math.cos(a) * r * 0.30, math.sin(a) * r * 0.60
        o = rng.random()
        s = size * rng.uniform(0.7, 1.3)
        code += f"""
{{
    float tw = saturate(sin(TAU * (t * {cycles} + {o:.3f})));
    float2 d = abs(p - float2({cx:.3f}, {-cy:.3f}));
    float r = {s:.3f} * (0.35 + 0.65 * tw);
    float star = max(exp(-d.x / (r * 0.10)) * exp(-d.y / r), exp(-d.y / (r * 0.10)) * exp(-d.x / r));
    float glow = exp(-dot(d, d) / (r * r * 0.18));
""" + put("star * tw", "lerp(LIGHT, float3(1,1,1), 0.6)", "glow * tw * 0.6") + put("glow * tw * 0.35", color) + "}\n"
    return code


def swirl(arms, strength, rng, color="LIGHT"):
    o = rng.random()
    return f"""
{{
    float2 q = float2(p.x / (RX * 1.9), (y - CY) / (RY * 1.45));
    float r = length(q);
    float a = atan2(q.y, q.x) / TAU;
    float band = frac(a * {arms} + r * 1.4 - t + {o:.3f});
    float arc = (1.0 - smoothstep(0.0, 0.10, band)) * smoothstep(0.55, 0.75, r) * (1.0 - smoothstep(0.95, 1.18, r));
    float tail = (1.0 - smoothstep(0.0, 0.32, band)) * smoothstep(0.55, 0.75, r) * (1.0 - smoothstep(0.95, 1.18, r));
""" + put(f"arc * {strength:.3f}", "lerp(LIGHT, float3(1,1,1), 0.4)", "arc") + put(f"tail * {strength * 0.45:.3f}", color) + "}\n"


def shards(count, rng, rainbow=False):
    code = ""
    for i in range(count):
        a = TAU_PY * (i / count) + rng.uniform(-0.2, 0.2)
        r0 = rng.uniform(1.05, 1.35)
        o = rng.random()
        l, w = rng.uniform(0.13, 0.20), rng.uniform(0.035, 0.06)
        dx, dy = math.cos(a) * 0.30, -math.sin(a) * 0.60
        norm = math.hypot(dx, dy)
        dx, dy = dx / norm, dy / norm
        color = (f"float3({0.5 + 0.5 * math.cos(a):.3f},{0.5 + 0.5 * math.cos(a + 2.1):.3f},{0.5 + 0.5 * math.cos(a + 4.2):.3f})"
                 if rainbow else "lerp(DEEP, LIGHT, 0.75)")
        code += f"""
{{
    float pulse = 0.5 + 0.5 * sin(TAU * (t + {o:.3f}));
    float rr = {r0:.3f} + 0.06 * pulse;
    float2 c = float2(({math.cos(a):.4f}) * rr * 0.30, -(({math.sin(a):.4f}) * rr * 0.60));
    float2 dir = float2({dx:.4f}, {dy:.4f});
    float2 d = p - c;
    float u = dot(d, dir);
    float v = dot(d, float2(-dir.y, dir.x));
    float diamond = abs(u) / {l:.3f} + abs(v) / {w:.3f};
    float body = 1.0 - smoothstep(0.85, 1.0, diamond);
    float facet = (1.0 - smoothstep(0.0, 0.35, abs(v) / {w:.3f})) * body;
    float edge = 1.0 - smoothstep(1.0, 1.25, diamond);
""" + put("body * (0.55 + 0.45 * pulse)", color, "edge") + put("facet * 0.6", "float3(1,1,1)") + "}\n"
    return code


def bolts(count, rng):
    code = ""
    for i in range(count):
        a = TAU_PY * (i / count) + rng.uniform(-0.25, 0.25)
        o = rng.random()
        length = rng.uniform(0.32, 0.48)
        sx, sy = math.cos(a) * 0.30, -math.sin(a) * 0.60
        dx, dy = math.cos(a) * 0.30, -math.sin(a) * 0.60
        norm = math.hypot(dx, dy)
        dx, dy = dx / norm, dy / norm
        code += f"""
{{
    float beat = frac(t * 4.0 + {o:.3f});
    float flash = step(beat, 0.62) * (1.0 - beat / 0.62 * 0.5);
    float seed = floor(t * 4.0 + {o:.3f});
    float2 dir = float2({dx:.4f}, {dy:.4f});
    float2 d = p - float2({sx:.4f}, {sy:.4f});
    float u = dot(d, dir);
    float v = dot(d, float2(-dir.y, dir.x));
    float k = u / {length:.3f};
    float zig = (abs(frac(k * 3.5 + seed * 0.37) - 0.5) * 2.0 - 0.5) * 0.10 * (0.4 + k);
    float fork = (abs(frac(k * 6.0 + seed * 0.71) - 0.5) * 2.0 - 0.5) * 0.06 * step(0.45, k);
    float span = step(0.0, k) * step(k, 1.0);
    float dist = min(abs(v - zig), abs(v - zig - fork - 0.05 * step(0.45, k) * (k - 0.45)));
    float bolt = (1.0 - smoothstep(0.010, 0.026, dist)) * span * flash;
    float glow = exp(-dist / 0.06) * span * flash * (1.0 - k * 0.5);
""" + put("bolt", "float3(1,1,1)", "glow") + put("glow * 0.6", "LIGHT") + "}\n"
    return code


def rays(count, strength, rng, rainbow=False):
    o = rng.random()
    color = "float3(0.5+0.5*cos(TAU*a),0.5+0.5*cos(TAU*a+2.1),0.5+0.5*cos(TAU*a+4.2))" if rainbow else "LIGHT"
    return f"""
{{
    float2 q = float2(p.x, y - 0.15);
    float r = length(q);
    float a = atan2(q.y, q.x) / TAU;
    float beam = pow(saturate(cos(TAU * (a * {count} + t + {o:.3f}))), 7.0);
    float reach = smoothstep(0.35, 0.60, r) * (1.0 - smoothstep(0.80, 1.05, r));
""" + put(f"beam * reach * {strength:.3f}", color) + "}\n"


def embers(count, rng, color="LIGHT", size=0.022):
    code = ""
    for i in range(count):
        x0 = rng.uniform(-0.62, 0.62)
        o = rng.random()
        s = size * rng.uniform(0.7, 1.4)
        code += f"""
{{
    float ph = frac(t + {o:.3f});
    float2 c = float2({x0:.3f} + 0.06 * sin(TAU * (t + {o:.3f}) * 2.0), -(-0.92 + 1.85 * ph));
    float d = length(p - c);
    float dot1 = (1.0 - smoothstep({s * 0.4:.3f}, {s:.3f}, d)) * sin(3.14159 * ph);
    float glow = exp(-d / {s * 1.8:.3f}) * sin(3.14159 * ph);
""" + put("dot1", "lerp(LIGHT, float3(1,1,1), 0.5)", "glow * 0.5") + put("glow * 0.4", color) + "}\n"
    return code


def bubbles(count, rng):
    code = ""
    for i in range(count):
        x0 = rng.uniform(-0.62, 0.62)
        o = rng.random()
        s = rng.uniform(0.035, 0.07)
        code += f"""
{{
    float ph = frac(t + {o:.3f});
    float2 c = float2({x0:.3f} + 0.05 * sin(TAU * (t + {o:.3f})), -(-0.9 + 1.8 * ph));
    float d = length(p - c);
    float ring = (1.0 - smoothstep(0.006, 0.018, abs(d - {s:.3f}))) * sin(3.14159 * ph);
    float shine = (1.0 - smoothstep(0.0, {s * 0.35:.3f}, length(p - c - float2(-{s * 0.4:.3f}, -{s * 0.4:.3f})))) * sin(3.14159 * ph);
""" + put("ring", "lerp(LIGHT, float3(1,1,1), 0.5)", "ring") + put("shine * 0.8", "float3(1,1,1)") + "}\n"
    return code


def vortex(rng):
    o = rng.random()
    return f"""
{{
    float2 q = float2(p.x / (RX * 1.7), (y - CY) / (RY * 1.45));
    float r = length(q);
    float a = atan2(q.y, q.x) / TAU;
    float spiral = frac(a * 3.0 - log(max(r, 0.05)) * 1.2 + t + {o:.3f});
    float arm = (1.0 - smoothstep(0.0, 0.28, spiral)) * smoothstep(0.35, 0.7, r) * (1.0 - smoothstep(1.0, 1.25, r));
    float rim = exp(-pow((r - 1.02) / 0.06, 2.0));
""" + put("arm * 0.8", "DEEP", "arm") + put("rim * 0.9", "LIGHT") + "}\n"


def corona(rng):
    o = rng.random()
    return f"""
{{
    float2 q = float2(p.x / (RX * 1.6), (y - CY) / (RY * 1.45));
    float r = length(q);
    float a = atan2(q.y, q.x);
    float flare = 0.5 + 0.25 * sin(a * 7.0 + TAU * t) + 0.25 * sin(a * 11.0 - TAU * 2.0 * t + {o * 6:.3f});
    float shell = exp(-pow((r - (1.0 + 0.18 * flare)) / 0.10, 2.0));
    float fill = smoothstep(1.35, 0.9, r) * smoothstep(0.65, 0.95, r);
""" + put("shell * 0.7", "lerp(LIGHT, float3(1,1,1), 0.2)", "shell") + put("fill * 0.25", "DEEP") + "}\n"


def dust(rng):
    o = rng.random()
    return f"""
{{
    float2 q = p * 2.2;
    float n = sin(q.x * 3.1 + TAU * t + {o * 6:.3f}) * sin(q.y * 2.3 - TAU * t) + 0.5 * sin(q.x * 5.7 - q.y * 4.1 + TAU * 2.0 * t);
    float2 e = float2(p.x / (RX * 1.9), (y - CY) / (RY * 1.5));
    float r = length(e);
    float cloud = saturate(n * 0.6 + 0.4) * smoothstep(0.55, 0.8, r) * (1.0 - smoothstep(1.0, 1.3, r));
""" + put("cloud * 0.7", "lerp(DEEP, LIGHT, saturate(n))", "cloud * 0.5") + "}\n"


def eclipse():
    return """
{
    float2 c = float2(0.0, -0.45);
    float d = length(p - c);
    float disc = 1.0 - smoothstep(0.24, 0.26, d);
    float ring = exp(-pow((d - 0.275) / 0.03, 2.0)) * (0.8 + 0.2 * sin(TAU * t));
    float crown = exp(-pow((d - 0.35) / 0.09, 2.0)) * (0.5 + 0.5 * sin(atan2(p.y - c.y, p.x - c.x) * 9.0 + TAU * t));
""" + put("disc * 0.85", "DEEP * 0.4", "disc") + put("ring", "lerp(LIGHT, float3(1,1,1), 0.4)") + put("crown * 0.6", "LIGHT") + "}\n"


TAU_PY = math.tau

# Motif per aura id: (layers, intensity). Intensity rises with tier.
AURA_MOTIFS = {
    "A01": lambda r: fire(9, 0.26, 2, r) + halo(0.30) + sparkles(10, r),
    "A02": lambda r: halo(0.35) + swirl(3, 0.9, r) + embers(10, r, size=0.018),
    "A03": lambda r: halo(0.45) + shards(10, r) + sparkles(6, r, size=0.06),
    "A04": lambda r: fire(11, 0.28, 2, r) + halo(0.35) + sparkles(12, r),
    "A05": lambda r: halo(0.5) + bolts(9, r) + sparkles(6, r, size=0.08, cycles=2),
    "A06": lambda r: halo(0.55) + rays(10, 0.7, r) + sparkles(12, r, size=0.06),
    "A07": lambda r: fire(13, 0.31, 3, r, glow=0.45) + halo(0.35) + embers(16, r),
    "A08": lambda r: halo(0.5) + swirl(2, 0.8, r) + bubbles(10, r),
    "A09": lambda r: vortex(r) + halo(0.45) + embers(12, r),
    "A10": lambda r: halo(0.55) + shards(12, r, rainbow=True) + rays(12, 0.55, r, rainbow=True),
    "A11": lambda r: corona(r) + fire(12, 0.27, 3, r, glow=0.25) + rays(14, 0.45, r),
    "A12": lambda r: dust(r) + halo(0.5) + sparkles(16, r, size=0.05, radius=(0.95, 1.55)),
    "A13": lambda r: eclipse() + halo(0.5) + rays(12, 0.65, r) + embers(12, r),
    "A14": lambda r: halo(0.65) + swirl(3, 0.85, r) + rays(16, 0.6, r, rainbow=True) + sparkles(16, r, size=0.06),
}


def aura(item_id, light_hex, deep_hex):
    rng = random.Random(item_id)
    light, deep = linear(light_hex), linear(deep_hex)
    body = AURA_MOTIFS[item_id](rng)
    return (HEADER + f"float3 LIGHT = {f3(light)};\nfloat3 DEEP = {f3(deep)};\n" + body + FOOTER)


# ── Trail ribbon ──────────────────────────────────────────────────────────────────────────────────
# Strip: U (0 = newest, at the avatar) to 1 (oldest) across x; the ribbon occupies |y| < 0.25.
# Card: the same streaks swept along an S-curve that trails off behind a running figure.

def ribbon_streaks(rng, strokes, ink_strength=0.9):
    o = rng.random()
    code = f"""
{{
    float v = vv - 0.10 * sin(uu * TAU * 1.2 + {o * 6:.3f});
    float taper = saturate(1.0 - uu);
    float w = 0.66 * (0.30 + 0.70 * pow(taper, 0.7)) * (1.0 + 0.10 * sin(uu * 37.0 + {o * 9:.3f}));
    float bodyMask = (1.0 - smoothstep(w * 0.78, w, abs(v)));
    float bristle = 0.82 + 0.18 * sin(v * 48.0 + uu * 9.0 + {o * 20:.3f});
    float sheen = (1.0 - smoothstep(0.0, w * 0.42, abs(v - w * 0.18))) * pow(taper, 0.6);
    float edge = (1.0 - smoothstep(w, w * 1.16, abs(v)));
""" + put("bodyMask * bristle * (0.45 + 0.55 * taper)", "lerp(DEEP, LIGHT, saturate(taper * 1.1 - abs(v) * 0.4))", f"edge * {ink_strength:.2f}") + put("sheen * 0.85", "lerp(LIGHT, float3(1,1,1), 0.6)") + "}\n"
    for i in range(strokes):
        v0 = rng.uniform(-0.85, 0.85)
        width = rng.uniform(0.06, 0.13)
        reach = rng.uniform(0.35, 0.95)
        wave = rng.uniform(0.04, 0.12)
        freq = rng.uniform(1.0, 2.6)
        o = rng.random()
        code += f"""
{{
    float v = vv - ({v0:.3f}) - {wave:.3f} * sin(uu * {freq:.3f} * TAU + {o * 6:.3f});
    float taper = saturate(1.0 - uu / {reach:.3f});
    float w = {width:.3f} * (0.25 + 0.75 * taper);
    float stroke = (1.0 - smoothstep(w * 0.55, w, abs(v))) * step(uu, {reach:.3f});
    float bristle = 0.75 + 0.25 * sin(v * 90.0 + {o * 20:.3f}) * saturate(uu * 2.0);
    float core = (1.0 - smoothstep(0.0, w * 0.35, abs(v))) * taper;
""" + put("stroke * bristle * (0.55 + 0.45 * taper)", "lerp(DEEP, LIGHT, taper)", f"(1.0 - smoothstep(w, w * 1.3, abs(v))) * step(uu, {reach:.3f}) * {ink_strength:.2f}") + put("core * 0.8", "lerp(LIGHT, float3(1,1,1), 0.5)") + "}\n"
    return code


def trail_strip(item_id, light_hex, deep_hex, strokes):
    rng = random.Random(item_id + "strip")
    light, deep = linear(light_hex), linear(deep_hex)
    body = """
float uu = saturate(UV.x);
float vv = p.y / 0.25;
float inside = step(abs(p.y), 0.25);
""" + ribbon_streaks(rng, strokes)
    return HEADER + f"float3 LIGHT = {f3(light)};\nfloat3 DEEP = {f3(deep)};\n" + body + FOOTER.replace(
        "return float4(rgb, saturate(alpha));", "return float4(rgb, saturate(alpha) * inside);")


def trail_card(item_id, light_hex, deep_hex, strokes):
    rng = random.Random(item_id + "card")
    light, deep = linear(light_hex), linear(deep_hex)
    body = """
// Centre line of the sweep: from the figure's back (right) curling away to the lower left.
float sx = p.x;
float cy = -0.2 + 0.35 * sin((0.45 - sx) * 2.6);
float uu = saturate((0.42 - sx) / 1.32);
float vv = (p.y - cy) / (0.20 + 0.16 * uu);
float inside = step(-0.95, sx) * step(sx, 0.45);
""" + ribbon_streaks(rng, strokes, 0.8) + sparkle_trail(rng)
    return HEADER + f"float3 LIGHT = {f3(light)};\nfloat3 DEEP = {f3(deep)};\n" + body + FOOTER.replace(
        "return float4(rgb, saturate(alpha));", "return float4(rgb, saturate(alpha) * inside);")


def sparkle_trail(rng):
    code = ""
    for i in range(6):
        sx = rng.uniform(-0.9, 0.2)
        sy = -0.2 + 0.35 * math.sin((0.45 - sx) * 2.6) + rng.uniform(-0.22, 0.22)
        s = rng.uniform(0.04, 0.07)
        code += f"""
{{
    float2 d = abs(p - float2({sx:.3f}, {sy:.3f}));
    float star = max(exp(-d.x / ({s:.3f} * 0.12)) * exp(-d.y / {s:.3f}), exp(-d.y / ({s:.3f} * 0.12)) * exp(-d.x / {s:.3f}));
""" + put("star", "lerp(LIGHT, float3(1,1,1), 0.7)") + "}\n"
    return code


# ── Shared strips and sprites ─────────────────────────────────────────────────────────────────────

def dial_strip():
    # White, tinted per aura in Roblox. 24 ticks and 6 runes per tile; U wraps.
    return HEADER + "float3 LIGHT = float3(1,1,1);\nfloat3 DEEP = float3(0.55,0.6,0.7);\n" + """
float u = UV.x;
float v = p.y / 0.125;
float inside = step(abs(p.y), 0.125);
// A bold core band reads at a half-stud beam width from the follow camera (Play check 2026-11-28).
float ln = exp(-pow(v / 0.32, 2.0));
float glow = exp(-pow(v / 0.95, 2.0)) * 0.55;
float tk = step(abs(frac(u * 24.0) - 0.5), 0.10) * step(abs(v), 0.85);
float2 rq = float2((frac(u * 6.0) - 0.5) * 6.0, v);
float rune = 1.0 - smoothstep(0.75, 0.9, abs(rq.x) / 0.30 + abs(rq.y) / 1.0);
""" + put("glow", "LIGHT") + put("ln", "LIGHT", "ln") + put("tk * 0.85", "LIGHT", "tk") + put("rune", "LIGHT", "rune") + FOOTER.replace(
        "return float4(rgb, saturate(alpha));", "return float4(rgb, saturate(alpha) * inside);")


def spark_burst():
    return HEADER + "float3 LIGHT = float3(1,1,1);\nfloat3 DEEP = float3(0.7,0.75,0.85);\n" + """
float k = sin(3.14159 * t);
float2 d = abs(p);
float r = 0.55 * (0.3 + 0.7 * k);
float star = max(exp(-d.x / (r * 0.10)) * exp(-d.y / r), exp(-d.y / (r * 0.10)) * exp(-d.x / r));
float diag = max(exp(-abs(d.x - d.y) / (r * 0.08)) * exp(-(d.x + d.y) / (r * 0.7)), 0.0) * 0.5;
float glow = exp(-dot(p, p) / (r * r * 0.12));
""" + put("star * k", "LIGHT") + put("diag * k", "LIGHT") + put("glow * k * 0.6", "LIGHT") + FOOTER


def potion(light_hex, deep_hex):
    light, deep = linear(light_hex), linear(deep_hex)
    return HEADER + f"float3 LIGHT = {f3(light)};\nfloat3 DEEP = {f3(deep)};\n" + """
float2 c = float2(0.0, 0.18);
float d = length(p - c);
float bodyMask = 1.0 - smoothstep(0.50, 0.52, d);
float neck = step(abs(p.x), 0.15) * step(-0.62, p.y) * step(p.y, -0.28);
float lip = step(abs(p.x), 0.21) * step(-0.68, p.y) * step(p.y, -0.58);
float cork = step(abs(p.x), 0.13) * step(-0.84, p.y) * step(p.y, -0.66);
float glass = max(bodyMask, max(neck, lip));
float level = 0.02 + 0.03 * sin(p.x * 9.0 + TAU * t);
float liquid = bodyMask * step(level, p.y - 0.0);
float shade = saturate((p.y - c.y + 0.5) / 1.0);
float outline = (1.0 - smoothstep(0.50, 0.56, d)) - bodyMask + max(max(neck, lip), cork) * 0.0;
float rim = (1.0 - smoothstep(0.0, 0.03, abs(d - 0.51))) + (1.0 - smoothstep(0.0, 0.025, abs(abs(p.x) - 0.15))) * neck;
float hl = (1.0 - smoothstep(0.05, 0.08, length((p - float2(-0.22, 0.02)) * float2(1.0, 0.55)))) * bodyMask;
float b1 = 1.0 - smoothstep(0.03, 0.045, length(p - float2(0.12, 0.42 - 0.3 * frac(t))));
float b2 = 1.0 - smoothstep(0.02, 0.035, length(p - float2(-0.08, 0.5 - 0.3 * frac(t + 0.5))));
float glow = exp(-pow((d - 0.5) / 0.18, 2.0)) * 0.35;
""" + put("glow", "LIGHT") + put("glass * 0.30", "lerp(float3(0.85,0.92,1.0), LIGHT, 0.3)", "glass") + put("liquid", "lerp(LIGHT, DEEP, shade)") + put("(b1 + b2) * liquid", "float3(1,1,1)") + put("cork", "float3(0.42,0.24,0.12)", "cork") + put("rim * 0.9", "float3(0.95,0.98,1.0)") + put("hl * 0.9", "float3(1,1,1)") + FOOTER
