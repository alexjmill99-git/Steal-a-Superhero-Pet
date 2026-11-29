"""Feedback catalog Niagara systems: staged HLSL layers and the system table.

Importable without Unreal (the installer reads SYSTEMS for sizes, fps and loop flags).
tools/niagara/bake_feedback_vfx.py authors and captures them in Unreal Editor 5.8.

Each catalog system has one or two layers, each its own Niagara System:
  /Game/FeedbackVFX/<Family>/NS_<System>        Body layer: upright, camera-facing in Roblox
  /Game/FeedbackVFX/<Family>/NS_<System>Ground  Ground layer: top-down print, flat on the floor
Every stage of a layer is its own emitter (SimpleSpriteBurst, one sprite) whose Spawn Time and
Lifetime are the stage window from the stage plan, so Niagara owns the timing. The emitter's
material draws that stage from its particle age. Emitters draw in list order, so the dark
under-layer goes first and the hot core last.

Coordinates inside a stage shader (studs):
  Body:   w = (x across, h above the ground). Ground layer: w = (x, depth) seen from above.
  a = stage-local age 0..1, t = stage-local seconds, T = system seconds.
Stage plans: D:\\Roblox\\SuperheroPets\\feedback\\stage-plans\\{loot,combat,collection,progress-travel}.md
"""

import math
import random

TAU_PY = math.tau


def linear(hex_color):
    hex_color = hex_color.lstrip("#")
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]


def f3(rgb, gain=1.0):
    return "float3(%.4f,%.4f,%.4f)" % tuple(c * gain for c in rgb)


def n(x):
    return "%.4f" % x


# Art tokens (FeedbackContract.Colors), linear.
BRASS = linear("DDA944")
CASH = linear("F5C451")
POWER = linear("A57AEB")
PARCH = linear("F3E5C9")
ICE = linear("B6E7E4")
SEA = linear("1E756D")
SEALIGHT = linear("4FC2A8")
MILE = linear("55D578")
RUST = linear("A34236")
NAVY = linear("15283B")
INK = linear("172738")
DEEPBLUE = linear("1D3E66")
WHITE = [1.0, 1.0, 1.0]


def mix(a, b, t):
    return [a[i] + (b[i] - a[i]) * t for i in range(3)]


def hot(c, gain=1.6, white=0.4):
    return f3(mix(c, WHITE, white), gain)


def head(dur, t0, half, center):
    return f"""
float2 p = (UV - 0.5) * 2.0;
const float TAU = 6.2831853;
float a = saturate(Age);
float t = a * {n(dur)};
float T = t + {n(t0)};
float2 w = float2(p.x, -p.y) * {n(half)} + float2(0.0, {n(center)});
float r = length(w);
float ang = atan2(w.y, w.x);
float3 acc = float3(0,0,0);
float aa = 0;
float ink = 0;
"""


def foot(under=0.4):
    return f"""
float u = saturate(ink) * {n(under)} * (1.0 - aa);
float A = (aa + u) * (1.0 - smoothstep(0.88, 1.0, max(abs(p.x), abs(p.y))));
float3 C = (acc + {f3(INK)} * u) / max(A, 1e-4);
return float4(C, saturate(A));
"""


def put(alpha, color, outline=None):
    code = "{ float la = saturate(%s); acc = (%s) * la + acc * (1.0 - la); aa = la + aa * (1.0 - la); }\n" % (alpha, color)
    if outline:
        code += "ink = max(ink, saturate(%s));\n" % outline
    return code


def env(fi=0.1, fo=0.4):
    """Stage envelope: fade in over fi and out over fo (fractions of the stage); 0 skips that side."""
    terms = []
    if fi > 0:
        terms.append("saturate(a / %s)" % n(fi))
    if fo > 0:
        terms.append("saturate((1.0 - a) / %s)" % n(fo))
    return "(" + " * ".join(terms) + ")" if terms else "1.0"


def ease(expr, power=2.5):
    return f"(1.0 - pow(saturate(1.0 - ({expr})), {n(power)}))"


# ── Ground (top-down) primitives ──────────────────────────────────────────────────────────────────

def ring(r0, r1, w0, w1, color, alpha=1.0, power=2.5, fi=0.06, fo=0.5, gaps=0, gapw=0.08, spin=0.0,
         notches=0, beads=0, bead=0.0, lobes=0, lobe=0.0, glow=0.5, core=True, inkw=0.18, leaves=0):
    """Expanding band with optional gaps, inner notches, beads (coins, rune segments), lobes, laurel leaves."""
    code = f"""
{{
    float k = {ease('a', power)};
    float R = lerp({n(r0)}, {n(r1)}, k);
    float W = lerp({n(w0)}, {n(w1)}, a);
"""
    if lobes:
        code += f"    R *= 1.0 + {n(lobe)} * cos(ang * {lobes}.0);\n"
    code += """    float d = abs(r - R);
    float band = 1.0 - smoothstep(W * 0.30, W * 0.5, d);
"""
    code += f"    float halo = exp(-pow(d / (W * 1.6 + 0.05), 2.0)) * {n(glow)};\n"
    code += f"    float edge = 1.0 - smoothstep(W * 0.5, W * 0.5 + {n(inkw)}, d);\n"
    code += "    float gate = 1.0;\n"
    if gaps:
        code += f"""    float g = frac(ang / TAU * {gaps}.0 + {n(spin)} * a + 0.125);
    gate = smoothstep(0.0, {n(gapw)}, g) * smoothstep(0.0, {n(gapw)}, 1.0 - g);
"""
    if notches:
        code += f"""    float nq = abs(frac(ang / TAU * {notches}.0) - 0.5);
    band *= 1.0 - (1.0 - smoothstep(0.06, 0.12, nq)) * step(r, R) * 0.9;
"""
    if beads:
        code += f"""    float arc = (frac(ang / TAU * {beads}.0 + {n(spin)} * a) - 0.5) * (TAU * R / {beads}.0);
    float bd = length(float2(arc, r - R));
    float beadm = 1.0 - smoothstep({n(bead * 0.7)}, {n(bead)}, bd);
    band = max(band * 0.55, beadm);
    edge = max(edge, 1.0 - smoothstep({n(bead)}, {n(bead + inkw)}, bd));
"""
    if leaves:
        code += f"""    float ls = frac(ang / TAU * {leaves}.0);
    float side = step(0.5, ls) * 2.0 - 1.0;
    float lm = frac(ls * 2.0);
    float th = W * 0.75 * sin(3.14159 * lm);
    float leaf = 1.0 - smoothstep(th * 0.6, th + 0.01, abs(r - (R + side * W * 0.7)));
    band = max(band * 0.7, leaf);
    edge = max(edge, 1.0 - smoothstep(th, th + {n(inkw)}, abs(r - (R + side * W * 0.7))));
"""
    code += f"    float e = {env(fi, fo)} * {n(alpha)} * gate;\n"
    code += put("halo * e", f3(color))
    code += put("band * e", f3(mix(color, WHITE, 0.12), 1.1), "edge * e")
    if core:
        code += put("(1.0 - smoothstep(0.0, W * 0.14 + 0.02, d)) * gate * e * 0.85", hot(color, 1.5, 0.5))
    code += "}\n"
    return code


def disc(rad0, rad1, color, alpha=0.5, soft=0.35, fi=0.1, fo=0.5, power=2.0, c=(0.0, 0.0), outline=False):
    code = f"""
{{
    float R = lerp({n(rad0)}, {n(rad1)}, {ease('a', power)});
    float dd = length(w - float2({n(c[0])}, {n(c[1])}));
    float m = 1.0 - smoothstep(R * {n(1 - soft)}, R, dd);
    float e = {env(fi, fo)} * {n(alpha)};
"""
    code += put("m * e", f3(color), "m * e" if outline else None)
    code += "}\n"
    return code


def under(rad0, rad1, alpha=0.4, fi=0.08, fo=0.4, width=None, c=(0.0, 0.0)):
    """Navy under-disc (or under-ring when width is set): keeps additive layers legible on sand and snow."""
    alpha *= 0.65  # a support layer under bright strokes, never a standalone grey blob
    if width is None:
        return disc(rad0, rad1, NAVY, alpha, 0.6, fi, fo, c=c)
    return f"""
{{
    float R = lerp({n(rad0)}, {n(rad1)}, {ease('a', 2.0)});
    float m = 1.0 - smoothstep({n(width * 0.3)}, {n(width * 0.5)}, abs(r - R));
    float e = {env(fi, fo)} * {n(alpha)};
""" + put("m * e", f3(NAVY)) + "}\n"


def star(cx, cy, size, gain, color, outline=0.6, rays=True):
    """Four-point glint at (cx, cy) with a soft halo; size/gain may be HLSL expressions."""
    body = f"""
    {{
        float2 sd = abs(w - float2({cx}, {cy}));
        float ss = max({size}, 0.001);
        float st = max(exp(-sd.x / (ss * 0.10)) * exp(-sd.y / ss), exp(-sd.y / (ss * 0.10)) * exp(-sd.x / ss));
        float sg = exp(-dot(sd, sd) / (ss * ss * 0.12));
"""
    if not rays:
        body = body.replace("float st = max(", "float st = 0.0 * max(")
    return body + put(f"sg * ({gain}) * 0.7", f3(color), f"sg * ({gain}) * {n(outline)}") + put(f"st * ({gain})", hot(color, 1.4)) + "    }\n"


def sparkles(rng, count, rin, rout, size, color, fi=0.15, fo=0.5, cycles=2.0, c=(0.0, 0.0), squash=1.0, loop=False):
    code = f"{{\n    float se = {env(fi, fo)};\n"
    for _ in range(count):
        ang = rng.uniform(0, TAU_PY)
        rad = math.sqrt(rng.uniform((rin / max(rout, 1e-3)) ** 2, 1.0)) * rout
        cx, cy = c[0] + math.cos(ang) * rad, c[1] + math.sin(ang) * rad * squash
        o = rng.random()
        s = size * rng.uniform(0.7, 1.3)
        tw = f"saturate(sin(TAU * (a * {n(round(cycles) if loop else cycles)} + {n(o)})))"
        code += star(n(cx), n(cy), f"{n(s)} * (0.4 + 0.6 * {tw})", f"se * {tw}", color)
    return code + "}\n"


def streaks(rng, count, c, r0, r1, length, width, color, drag=4.0, fi=0.02, fo=0.5, upbias=0.0, squash=1.0,
            spread=(0.0, TAU_PY), jitter=0.25, inward=False, depth=False):
    """Radial streaks whose heads travel r0 -> r1 with drag (or pull inward when inward=True)."""
    norm = 1 - math.exp(-drag)
    code = f"{{\n    float sk = (1.0 - exp(-{n(drag)} * a)) / {n(norm)};\n    float se = {env(fi, fo)};\n"
    if inward:
        code = f"{{\n    float sk = 1.0 - pow(saturate(a), 2.0);\n    float se = {env(fi, fo)};\n"
    for i in range(count):
        ang = spread[0] + (spread[1] - spread[0]) * ((i + 0.5) / count) + rng.uniform(-jitter, jitter)
        dx, dy = math.cos(ang), math.sin(ang) * squash + upbias
        mag = math.hypot(dx, dy)
        dx, dy = dx / mag, dy / mag
        reach = rng.uniform(0.75, 1.0)
        near = rng.uniform(0.75, 1.15) if depth else 1.0
        code += f"""    {{
        float2 dir = float2({n(dx)}, {n(dy)});
        float2 q = w - float2({n(c[0])}, {n(c[1])});
        float hu = lerp({n(r0)}, {n(r1 * reach)}, sk);
        float L = {n(length * near)} * (0.35 + 0.65 * {'(1.0 - a)' if not inward else '1.0'});
        float uu = dot(q, dir);
        float vv = abs(dot(q, float2(-dir.y, dir.x)));
        float along = saturate(({'uu - (hu - L)' if not inward else '(hu + L) - uu'}) / max(L, 1e-3));
        float inside = step({'hu - L' if not inward else 'hu'}, uu) * step(uu, {'hu' if not inward else 'hu + L'});
        float th = {n(width * near)} * (0.25 + 0.75 * along);
        float ln = (1.0 - smoothstep(th * 0.45, th, vv)) * inside;
        float lk = (1.0 - smoothstep(th, th + 0.08, vv)) * inside;
""" + put(f"ln * se * (0.45 + 0.55 * along)", f"lerp({f3(color)}, {hot(color, 1.5)}, along)", "lk * se") + "    }\n"
    return code + "}\n"


def spiral(c, rin, rout, arms, twist, cycles, color, alpha=0.9, width=0.12, fi=0.0, fo=0.0, color_in=None,
           squash=1.0):
    color_in = color_in or color
    e = env(fi, fo) if (fi or fo) else "1.0"
    return f"""
{{
    float2 q = (w - float2({n(c[0])}, {n(c[1])})) * float2(1.0, 1.0 / {n(squash)});
    float rr = length(q);
    float rn = saturate((rr - {n(rin)}) / {n(rout - rin)});
    float th = atan2(q.y, q.x) / TAU;
    float s = frac(th * {arms}.0 + rn * {n(twist)} - a * {n(cycles)});
    float arm = (1.0 - smoothstep(0.0, {n(width)}, s)) * smoothstep(0.0, 0.15, rn) * (1.0 - smoothstep(0.85, 1.0, rn));
    float tail = (1.0 - smoothstep(0.0, {n(width * 3.5)}, s)) * smoothstep(0.0, 0.15, rn) * (1.0 - smoothstep(0.85, 1.0, rn));
    float e = {e} * {n(alpha)};
""" + put("tail * e * 0.45", f"lerp({f3(color_in)}, {f3(color)}, rn)", "tail * e * 0.6") + put("arm * e", f"lerp({f3(color_in)}, {hot(color, 1.3)}, rn)") + "}\n"


# ── Body (upright) primitives ─────────────────────────────────────────────────────────────────────

def flash(c, rad0, rad1, color, peak=0.25, rays=4, ray=1.8, gain=1.0, halo=0.6, rot=0.0, cutoff=False):
    """Abrupt flash: hot core, colour halo and a ray star. peak = fraction of the stage at full."""
    k = f"(smoothstep(0.0, {n(max(peak, 0.02))}, a) * (1.0 - smoothstep({n(peak)}, 1.0, a)))"
    code = f"""
{{
    float R = lerp({n(rad0)}, {n(rad1)}, {ease('a', 2.0)});
    float2 q = w - float2({n(c[0])}, {n(c[1])});
    float dd = length(q);
    float k = {k} * {n(gain)};
    float coreM = exp(-pow(dd / (R * 0.38), 2.0));
    float haloM = exp(-pow(dd / R, 2.0)) * {n(halo)};
"""
    if cutoff:
        code += "    haloM = (1.0 - smoothstep(R * 0.92, R, dd)) * 0.75;\n"
    code += f"    float th = atan2(q.y, q.x) + {n(rot)};\n"
    code += f"    float rayM = pow(abs(cos(th * {rays / 2:.1f})), 24.0) * exp(-dd / (R * {n(ray * 0.3)})) * step(0.001, dd);\n"
    code += put("haloM * k", f3(color), "haloM * k")
    code += put("rayM * k", hot(color, 1.5))
    code += put("coreM * k", hot(color, 2.0))
    return code + "}\n"


def column(width0, width1, top, edge_color, core_color, rise=0.15, thin_from=0.45, bands=1.2, band_speed=6.0,
           fi=0.0, fo=0.25, taper=0.35, shell=0.15, cx=0.0):
    return f"""
{{
    float k = saturate(a / {n(max(rise, 0.01))});
    float tn = saturate((a - {n(thin_from)}) / {n(max(1 - thin_from, 0.01))});
    float H = {n(top)} * (1.0 - pow(1.0 - k, 3.0));
    float hy = w.y;
    float W = lerp({n(width0)}, {n(width1)}, tn * tn * (3.0 - 2.0 * tn)) * (1.0 - {n(taper)} * saturate(hy / {n(top)}));
    float ax = abs(w.x - {n(cx)});
    float inH = smoothstep(-0.25, 0.1, hy) * (1.0 - smoothstep(H * 0.82, H, hy));
    float bodyM = (1.0 - smoothstep(W * 0.36, W * 0.5, ax)) * inH;
    float coreM = (1.0 - smoothstep(0.0, W * 0.16, ax)) * inH;
    float edgeM = exp(-pow((ax - W * 0.43) / (W * 0.06 + 0.02), 2.0)) * inH;
    float shellM = (1.0 - smoothstep(W * 0.5, W * 0.85, ax)) * inH;
    float stepB = 0.86 + 0.14 * step(0.5, frac(hy / {n(bands)} - a * {n(band_speed)}));
    float e = {env(fi, fo)};
""" + put(f"shellM * e * {n(shell)}", f3(NAVY), "shellM * e") + put("bodyM * stepB * e * 0.85", f"lerp({f3(edge_color)}, {f3(core_color)}, saturate(1.0 - ax / max(W * 0.5, 1e-3)))", "bodyM * e") + put("edgeM * e", hot(edge_color, 1.3)) + put("coreM * e", hot(core_color, 1.8)) + "}\n"


def ellipse_ring(c, r0, r1, squash, w0, w1, color, alpha=1.0, fi=0.05, fo=0.5, power=2.5, tilt=0.0, gaps=0,
                 gapw=0.08, beads=0, bead=0.0, far=0.55):
    """A horizontal ring at height c[1] seen from the 3/4 camera; the far half is dimmer."""
    code = f"""
{{
    float R = lerp({n(r0)}, {n(r1)}, {ease('a', power)});
    float W = lerp({n(w0)}, {n(w1)}, a);
    float2 q = w - float2({n(c[0])}, {n(c[1])});
    q.y -= q.x * {n(tilt)};
    float2 e2 = float2(q.x, q.y / {n(squash)});
    float rr = length(e2);
    float d = abs(rr - R) * lerp(1.0, {n(squash)}, abs(e2.y) / max(rr, 1e-3));
    float band = 1.0 - smoothstep(W * 0.3, W * 0.5, d);
    float halo = exp(-pow(d / (W * 1.5 + 0.04), 2.0)) * 0.45;
    float edge = 1.0 - smoothstep(W * 0.5, W * 0.5 + 0.15, d);
    float far = lerp(1.0, {n(far)}, step(0.0, q.y));
    float gate = 1.0;
"""
    if gaps:
        code += f"""    float g = frac(atan2(e2.y, e2.x) / TAU * {gaps}.0 + 0.125);
    gate = smoothstep(0.0, {n(gapw)}, g) * smoothstep(0.0, {n(gapw)}, 1.0 - g);
"""
    if beads:
        code += f"""    float arc = (frac(atan2(e2.y, e2.x) / TAU * {beads}.0) - 0.5) * (TAU * R / {beads}.0);
    float bd = length(float2(arc, (rr - R)));
    band = max(band * 0.5, 1.0 - smoothstep({n(bead * 0.7)}, {n(bead)}, bd));
"""
    code += f"    float e = {env(fi, fo)} * {n(alpha)} * far * gate;\n"
    return code + put("halo * e", f3(color)) + put("band * e", f3(mix(color, WHITE, 0.12), 1.1), "edge * e") + put("(1.0 - smoothstep(0.0, W * 0.14 + 0.02, d)) * e * 0.85", hot(color, 1.5, 0.5)) + "}\n"


def motes_burst(rng, count, c, reach, size0, size1, color0, color1, drag=3.0, grav=0.0, fi=0.0, fo=0.3,
                upbias=0.35, floor=None, streak=0.0, cone=None, stagger=0.0, depth_tilt=0.35):
    """3D burst projected for the 3/4 view: nearer motes are larger; gravity and a floor make them land."""
    norm = 1 - math.exp(-drag)
    code = f"{{\n    float se = {env(fi, fo)};\n"
    for i in range(count):
        if cone:
            # upward cone: elevation in [cone[0], cone[1]] degrees
            el = math.radians(rng.uniform(*cone))
            az = rng.uniform(0, TAU_PY)
            dx, dy, dz = math.cos(el) * math.cos(az), math.sin(el), math.cos(el) * math.sin(az)
        else:
            while True:
                dx, dy, dz = rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)
                m = math.sqrt(dx * dx + dy * dy + dz * dz)
                if 0.2 < m <= 1:
                    break
            dx, dy, dz = dx / m, dy / m + upbias, dz / m
        sp = rng.uniform(0.55, 1.0)
        sx, sy = dx * sp * reach, (dy + dz * depth_tilt) * sp * reach
        near = 1.0 - 0.3 * dz
        delay = rng.uniform(0, stagger)
        mix_t = rng.random()
        col = mix(color0, color1, mix_t)
        o = rng.random()
        code += f"""    {{
        float q = saturate((a - {n(delay)}) / {n(1 - delay)});
        float kk = (1.0 - exp(-{n(drag)} * q)) / {n(norm)};
        float2 pos = float2({n(c[0])}, {n(c[1])}) + float2({n(sx)}, {n(sy)}) * kk;
        pos.y -= {n(grav)} * q * q;
"""
        if floor is not None:
            code += f"        pos.y = max(pos.y, {n(floor)} + {n(0.15 * (1 - dz))});\n"
        code += f"""        float sz = lerp({n(size0 * near)}, {n(size1 * near)}, q) * step(0.0001, q);
        float tw = 0.65 + 0.35 * sin(TAU * (q * 3.0 + {n(o)}));
        float2 vel = float2({n(sx)}, {n(sy)}) * exp(-{n(drag)} * q) - float2(0.0, {n(2 * grav)} * q);
        float2 dq = w - pos;
        float vl = length(vel) + 1e-4;
        float2 vd = vel / vl;
        float st = {n(streak)} * saturate(vl / {n(max(reach, 0.1))});
        float uu = dot(dq, vd);
        float vv = dot(dq, float2(-vd.y, vd.x));
        float cap = length(float2(max(0.0, abs(uu + st * 0.5) - st * 0.5), vv));
        float m = 1.0 - smoothstep(sz * 0.35, sz, cap);
        float gl = exp(-cap * cap / (sz * sz * 1.4)) * 0.45;
""" + put("gl * se * tw", f3(col), "m * se") + put("m * se * tw", hot(col, 1.35)) + "    }\n"
    return code + "}\n"


def motes_rise(rng, count, xspread, h0, h1, size, color, fi=0.0, fo=0.25, stagger=0.4, sway=0.2, c=(0.0, 0.0),
               loop=False, star_glint=False):
    code = f"{{\n    float se = {env(fi, fo) if not loop else '1.0'};\n"
    for i in range(count):
        x0 = c[0] + rng.uniform(-xspread, xspread)
        d = rng.uniform(0, stagger) if not loop else (i + rng.uniform(-0.3, 0.3)) / count
        s = size * rng.uniform(0.7, 1.3)
        o = rng.random()
        top = h0 + (h1 - h0) * rng.uniform(0.5, 1.0)
        base = h0 + (h1 - h0) * rng.uniform(0.0, 0.25)
        if loop:
            q = f"frac(a - {n(d)})"
        else:
            q = f"saturate((a - {n(d)}) / {n(max(1 - d, 0.05))})"
        code += f"""    {{
        float q = {q};
        float2 pos = float2({n(x0)} + {n(sway)} * sin(TAU * (q + {n(o)})), {n(c[1] + base)} + {n(top - base)} * {ease('q', 1.6)});
        float fade = sin(3.14159 * saturate(q)) * step(0.0001, q);
        float dd = length(w - pos);
        float m = 1.0 - smoothstep({n(s * 0.35)}, {n(s)}, dd);
        float gl = exp(-dd * dd / {n(s * s * 1.6)}) * 0.5;
""" + put("gl * fade * se", f3(color), "m * fade * se") + put("m * fade * se", hot(color, 1.4))
        if star_glint:
            code += star("pos.x", "pos.y", n(s * 2.2), "fade * se * 0.8", color)
        code += "    }\n"
    return code + "}\n"


def gather(rng, count, c, r0, size, color, spiral_turns=0.25, fi=0.1, fo=0.0, squash=1.0, streak=0.6):
    """Motes and short streaks pulling into c."""
    code = f"{{\n    float se = {env(fi, fo) if fo else 'saturate(a / ' + n(max(fi, 0.01)) + ')'};\n"
    for i in range(count):
        ang0 = TAU_PY * (i + rng.uniform(-0.3, 0.3)) / count
        rad = r0 * rng.uniform(0.75, 1.1)
        o = rng.uniform(0, 0.15)
        code += f"""    {{
        float q = saturate((a - {n(o)}) / {n(1 - o)});
        float rr = {n(rad)} * (1.0 - q * q);
        float an = {n(ang0)} + {n(spiral_turns * TAU_PY)} * q;
        float2 dir = float2(cos(an), sin(an) * {n(squash)});
        float2 pos = float2({n(c[0])}, {n(c[1])}) + dir * rr;
        float2 dq = w - pos;
        float2 dn = normalize(dir + 1e-4);
        float uu = dot(dq, dn);
        float vv = dot(dq, float2(-dn.y, dn.x));
        float L = {n(streak)} * (0.3 + q);
        float cap = length(float2(max(0.0, abs(uu - L * 0.5) - L * 0.5), vv));
        float m = (1.0 - smoothstep({n(size * 0.3)}, {n(size)}, cap)) * step(0.0001, rr);
""" + put("m * se", hot(color, 1.3), "m * se") + "    }\n"
    return code + "}\n"


def sphere(c, rad0, rad1, rim_color, core_color, pulse_hz=0.0, pulse_t0=0.0, fi=0.1, fo=0.1, facets=6, gain=1.0):
    pulse = f"(0.82 + 0.18 * cos(TAU * {n(pulse_hz)} * (T - {n(pulse_t0)})))" if pulse_hz else "1.0"
    return f"""
{{
    float R = lerp({n(rad0)}, {n(rad1)}, a) * {pulse};
    float2 q = w - float2({n(c[0])}, {n(c[1])});
    float dd = length(q);
    float th = atan2(q.y, q.x);
    float fr = R * (0.92 + 0.08 * cos(th * {facets}.0));
    float fill = 1.0 - smoothstep(fr * 0.88, fr, dd);
    float rim = exp(-pow((dd - fr * 0.94) / (R * 0.10 + 0.02), 2.0));
    float coreM = exp(-pow(dd / (R * 0.42), 2.0));
    float glow = exp(-pow(dd / (R * 1.9), 2.0)) * 0.45;
    float starM = pow(abs(cos(th * 2.0)), 30.0) * exp(-dd / (R * 0.9));
    float e = {env(fi, fo)} * {n(gain)} * {pulse};
""" + put("glow * e", f3(rim_color)) + put("fill * e * 0.8", f3(mix(rim_color, core_color, 0.35)), "fill * e") + put("rim * e", hot(rim_color, 1.3)) + put("starM * e", hot(core_color, 1.5)) + put("coreM * e", hot(core_color, 1.9)) + "}\n"


def spokes(count, c, len0, len1, width, rot0, rot1, color, alpha=1.0, fi=0.1, fo=0.4, root=0.15, wedge=True,
           power=2.0, phase=0.0, fan=False):
    code = f"""
{{
    float L = lerp({n(len0)}, {n(len1)}, {ease('a', power)});
    float rt = lerp({n(rot0)}, {n(rot1)}, a);
    float2 q = w - float2({n(c[0])}, {n(c[1])});
    float dd = length(q);
    float th = atan2(q.y, q.x) - rt + {n(phase)};
    float seg = TAU / {count}.0;
    float lc = (frac(th / seg + 0.5) - 0.5) * seg;
    float vv = abs(lc) * dd;
    float along = saturate(dd / max(L, 1e-3));
    float hw = {n(width)} * {'(1.0 - along)' if wedge else '1.0'} + 0.01;
    float inside = step(dd, L) * smoothstep({n(root * 0.6)}, {n(root)}, along + 0.02);
    float m = (1.0 - smoothstep(hw * 0.5, hw, vv)) * inside;
    float glow = exp(-pow(vv / (hw * 2.5), 2.0)) * inside * 0.35;
    float e = {env(fi, fo)} * {n(alpha)}{' * smoothstep(-0.15, 0.45, q.y / max(dd, 1e-3))' if fan else ''};
"""
    return code + put("glow * e", f3(color)) + put("m * e", f"lerp({hot(color, 1.6)}, {f3(color)}, along)", "m * e") + "}\n"


def puffs(rng, count, c, xspread, h0, h1, rad0, rad1, color, alpha=0.5, fi=0.1, fo=0.6, angular=False):
    code = f"{{\n    float se = {env(fi, fo)};\n"
    for i in range(count):
        x = c[0] + rng.uniform(-xspread, xspread)
        hh = rng.uniform(0.7, 1.15)
        o = rng.random() * 6
        code += f"""    {{
        float k = {ease('a', 2.0)};
        float2 pos = float2({n(x)} * (1.0 + 0.4 * k), {n(c[1] + h0)} + {n((h1 - h0) * hh)} * k);
        float R = lerp({n(rad0)}, {n(rad1)}, k);
        float2 q = w - pos;
        float th = atan2(q.y, q.x);
        float dd = length(q) / R;
"""
        if angular:
            code += f"        dd = (abs(q.x) + abs(q.y) * 0.8) / R * (1.0 + 0.12 * cos(th * 3.0 + {n(o)}));\n"
        else:
            code += f"        dd *= 1.0 + 0.10 * sin(th * 5.0 + {n(o)}) + 0.06 * sin(th * 9.0 - {n(o)});\n"
        code += "        float m = 1.0 - smoothstep(0.55, 1.0, dd);\n"
        code += put(f"m * se * {n(alpha)}", f"lerp({f3(color)}, {f3(mix(color, WHITE, 0.4))}, saturate(1.0 - dd))", f"m * se * {n(alpha)}") + "    }\n"
    return code + "}\n"


def coin(c, rad, color, spin=3.0, fi=0.2, fo=0.4, rise=0.0):
    return f"""
{{
    float2 pos = float2({n(c[0])}, {n(c[1])} + {n(rise)} * a);
    float sx = 0.25 + 0.75 * abs(cos(TAU * {n(spin)} * a));
    float2 q = (w - pos) / float2({n(rad)} * sx, {n(rad)});
    float dd = length(q);
    float face = 1.0 - smoothstep(0.85, 1.0, dd);
    float rim = (1.0 - smoothstep(0.0, 0.12, abs(dd - 0.78))) * face;
    float e = {env(fi, fo)};
""" + put("face * e", f3(color), "(1.0 - smoothstep(1.0, 1.4, dd)) * e") + put("rim * e", hot(color, 1.4)) + star("pos.x", "pos.y", n(rad * 1.6), f"e * saturate(sin(3.14159 * a))", color) + "}\n"


def chevrons(c, count, r0, r1, size, color, fi=0.1, fo=0.2):
    code = f"{{\n    float rr = lerp({n(r0)}, {n(r1)}, a * a);\n    float e = {env(fi, fo)};\n"
    for i in range(count):
        th = TAU_PY * i / count + math.pi / 4
        dx, dy = math.cos(th), math.sin(th)
        code += f"""    {{
        float2 dir = float2({n(dx)}, {n(dy)});
        float2 q = w - float2({n(c[0])}, {n(c[1])}) - dir * rr;
        float uu = dot(q, dir);
        float vv = abs(dot(q, float2(-dir.y, dir.x)));
        float v = abs(uu - vv * 0.9) ;
        float m = (1.0 - smoothstep({n(size * 0.12)}, {n(size * 0.22)}, v)) * step(vv, {n(size)});
""" + put("m * e", hot(color, 1.3), "m * e") + "    }\n"
    return code + "}\n"


def star_glyph(c, rad0, rad1, color, rise=0.0, fi=0.15, fo=0.4, points=5):
    return f"""
{{
    float2 q = w - float2({n(c[0])}, {n(c[1])} + {n(rise)} * a);
    float R = lerp({n(rad0)}, {n(rad1)}, {ease('a', 3.0)});
    float th = atan2(q.y, q.x) - 1.5708;
    float seg = TAU / {points}.0;
    float lt = abs((frac(th / seg + 0.5) - 0.5) * seg);
    float sr = R * (0.45 + 0.55 * pow(saturate(1.0 - lt / (seg * 0.5)), 2.2));
    float dd = length(q);
    float m = 1.0 - smoothstep(sr * 0.88, sr, dd);
    float coreM = exp(-pow(dd / (R * 0.35), 2.0));
    float e = {env(fi, fo)};
""" + put("m * e", f3(color), "(1.0 - smoothstep(sr, sr + 0.18, dd)) * e") + put("coreM * e", hot(color, 1.6)) + "}\n"


def diamond(c, s0, s1, color, fi=0.1, fo=0.4):
    return f"""
{{
    float s = lerp({n(s0)}, {n(s1)}, {ease('a', 2.0)});
    float2 q = abs(w - float2({n(c[0])}, {n(c[1])}));
    float dd = q.x + q.y * 0.75;
    float m = 1.0 - smoothstep(s * 0.85, s, dd);
    float facet = (1.0 - smoothstep(0.0, s * 0.18, q.x)) * m;
    float e = {env(fi, fo)};
""" + put("m * e", f3(color), "(1.0 - smoothstep(s, s + 0.18, dd)) * e") + put("facet * e", hot(color, 1.6)) + "}\n"


# ── System table ──────────────────────────────────────────────────────────────────────────────────
# stage(name, t0, t1, code): Spawn Time t0, Lifetime t1 - t0.
# layer(key, size, center, stages, orient, under): size = sprite edge in studs; center = sprite centre
#   height above the ground for Body (0 for Ground); orient: "up" FacingCameraWorldUp, "face"
#   FacingCamera, "flat" lying on the floor.
# system(...): ground = the floor's height relative to the Roblox template pivot (call site offset).

def stage(name, t0, t1, code):
    return {"name": name, "t0": t0, "t1": t1, "code": code}


def layer(key, size, center, stages, orient=None, under=0.4, size_override=None):
    return {"key": key, "size": size_override or size, "center": center, "stages": stages,
            "orient": orient or ("flat" if key == "Ground" else "up"), "under": under}


# Roblox flipbooks top out at Grid4x4 for 256 px cells in a 1024 px upload, so a long system chains
# several 16-frame sheets (<file>.png, <file>_2.png, ...) to play at 24 fps or better. Sheet counts
# are ceil(dur * 24 / 16), capped at 4 (GateRunes is a slow ambient loop: 4 sheets give 21 fps).
TARGET_FPS = 24
MAX_SHEETS = 4


def sheet_count(dur):
    return max(1, min(MAX_SHEETS, math.ceil(dur * TARGET_FPS / 16 - 1e-6)))


def system(name, family, dur, seed, layers, loop=False, ground=0.0, priority=1, plan=""):
    sheets = sheet_count(dur)
    return {"system": name, "family": family, "dur": dur, "seed": seed, "layers": layers, "loop": loop,
            "ground": ground, "priority": priority, "plan": plan, "sheets": sheets, "frames": 16 * sheets,
            "fps": round(16 * sheets / dur, 4)}


def build():
    S = []

    # Loot/LootSpark (L1): ignition, release, rest, decay at the corpse; 0.9 s.
    R = random.Random(1701)
    S.append(system("LootSpark", "Loot", 0.9, 1701, [
        layer("Ground", 10, 0, [
            stage("Under", 0.0, 0.6, under(1.2, 3.4, 0.35, fi=0.06, fo=0.4)),
            stage("CoinRing", 0.04, 0.6, ring(0.5, 3.6, 0.5, 0.12, CASH, power=3.0, beads=12, bead=0.22, fo=0.45)),
            stage("RestGlints", 0.3, 0.9, sparkles(R, 10, 0.6, 3.4, 0.35, BRASS, fi=0.2, fo=0.35)),
        ]),
        layer("Body", 10, 3.0, [
            stage("Flash", 0.0, 0.14, flash((0, 1.2), 0.9, 1.3, ICE, peak=0.25, ray=2.4)),
            stage("Streaks", 0.05, 0.32, streaks(R, 12, (0, 1.2), 0.3, 4.2, 0.9, 0.12, CASH, drag=4, upbias=0.25, squash=0.8)),
            stage("Motes", 0.05, 0.9, motes_burst(R, 30, (0, 1.2), 4.4, 0.32, 0.08, CASH, POWER, drag=4.0, grav=1.0,
                                                    fo=0.25, floor=0.0, streak=0.5)),
            stage("Star", 0.02, 0.4, star("0.0", "1.2", "0.9 * (1.0 - a)", "saturate(1.0 - a)", CASH)),
        ]),
    ], priority=1, plan="loot.md L1"))

    R = random.Random(1702)
    S.append(system("PickupPop", "Loot", 0.35, 1702, [
        layer("Ground", 4, 0, [
            stage("UnderRing", 0.04, 0.35, under(0.25, 1.4, 0.45, width=0.5, fo=0.5)),
            stage("Ring", 0.04, 0.35, ring(0.25, 1.4, 0.32, 0.08, CASH, power=2.2, beads=8, bead=0.12, fo=0.55)),
        ]),
        layer("Body", 4, 1.0, [
            stage("Flash", 0.0, 0.1, flash((0, 1.0), 0.55, 0.75, mix(CASH, WHITE, 0.5), peak=0.3, ray=2.0)),
            stage("Streaks", 0.04, 0.22, streaks(R, 4, (0, 1.0), 0.2, 1.6, 0.5, 0.08, CASH, drag=5, jitter=0.2,
                                                   spread=(math.pi / 4, math.pi / 4 + TAU_PY))),
            stage("PowerSparks", 0.04, 0.3, motes_burst(R, 6, (0, 1.0), 1.5, 0.12, 0.05, POWER, POWER, drag=5, fo=0.4)
                  + "".join(star(f"{n(math.cos(i * 1.047) * 1.1)} * " + ease('a', 3.0), f"1.0 + {n(math.sin(i * 1.047) * 0.8)} * " + ease('a', 3.0),
                                 "0.28 * (1.0 - a)", "saturate(1.0 - a)", POWER) for i in range(0, 6, 2))),
        ]),
    ], priority=1, plan="loot.md L1"))

    R = random.Random(1702)
    S.append(system("ChestBeam", "Loot", 0.8, 1702, [
        layer("Ground", 6, 0, [
            stage("Under", 0.0, 0.5, under(1.0, 2.2, 0.4, fo=0.4)),
            stage("IgnitionRing", 0.0, 0.42, ring(0.5, 2.1, 0.45, 0.1, BRASS, power=2.5, notches=6, fo=0.5)),
            stage("FloorSparkle", 0.5, 0.8, sparkles(R, 9, 0.3, 1.3, 0.3, CASH, fi=0.2, fo=0.45)),
        ]),
        layer("Body", 16, 7.0, [
            stage("Column", 0.06, 0.74, column(3.0, 0.8, 14.0, BRASS, ICE, rise=0.12, thin_from=0.42, bands=1.4,
                                               band_speed=4.0, fo=0.22, taper=0.3)),
            stage("BaseFlash", 0.0, 0.16, flash((0, 0.6), 1.2, 1.8, mix(ICE, WHITE, 0.4), peak=0.3, ray=2.2)),
            stage("Lift", 0.12, 0.8, motes_rise(R, 8, 1.2, 0.5, 9.0, 0.22, CASH, stagger=0.35, sway=0.25)),
        ]),
    ], priority=1, plan="loot.md L2"))

    R = random.Random(1702)
    S.append(system("ChestBurst", "Loot", 1.5, 1702, [
        layer("Ground", 8, 0, [
            stage("Under", 0.0, 0.9, under(1.2, 2.4, 0.4, fo=0.4)),
            stage("FloorRing", 0.4, 1.5, ring(1.0, 1.75, 0.3, 0.1, CASH, power=2.0, fi=0.12, fo=0.35, beads=10, bead=0.16)),
            stage("RestGlints", 0.45, 1.5, sparkles(R, 12, 0.5, 2.8, 0.32, CASH, fi=0.15, fo=0.3, cycles=3)),
        ]),
        layer("Body", 8, 2.5, [
            stage("CrackFlash", 0.0, 0.12, flash((0, 0.8), 1.2, 1.6, mix(CASH, WHITE, 0.4), peak=0.3, ray=2.0)),
            stage("Fountain", 0.04, 1.3, motes_burst(R, 14, (0, 0.8), 4.0, 0.3, 0.2, mix(CASH, WHITE, 0.2), MILE,
                                                      drag=1.2, grav=3.2, cone=(55, 85), floor=0.0, fo=0.25, streak=0.3)),
        ]),
    ], priority=2, plan="loot.md L2"))

    R = random.Random(1703)
    S.append(system("ChestOpen", "Loot", 2.0, 1703, [
        layer("Ground", 8, 0, [
            stage("Under", 0.0, 1.0, under(1.6, 3.0, 0.4, fo=0.4)),
            stage("Ring", 0.03, 0.6, ring(0.5, 3.0, 0.5, 0.1, BRASS, power=3.0, notches=6, fo=0.5)),
            stage("FloorSparkle", 0.3, 2.0, sparkles(R, 10, 0.6, 3.0, 0.32, CASH, fi=0.1, fo=0.25, cycles=4)),
        ]),
        layer("Body", 8, 2.5, [
            stage("LidFlash", 0.0, 0.16, flash((0, 1.0), 1.1, 1.5, mix(CASH, WHITE, 0.4), peak=0.3, ray=2.0)),
            stage("LanternFan", 0.04, 0.4, spokes(8, (0, 0.9), 0.8, 3.4, 0.5, 0.0, 0.0, BRASS, fi=0.1, fo=0.5, root=0.18, fan=True)),
            stage("Spill", 0.2, 1.85, motes_burst(R, 18, (0, 1.0), 4.8, 0.26, 0.18, CASH, ICE, drag=1.4, grav=2.0,
                                                   cone=(30, 75), floor=0.0, fo=0.2, streak=0.25, stagger=0.25)),
        ]),
    ], priority=1, plan="loot.md L3"))

    R = random.Random(1703)
    S.append(system("PackShimmer", "Loot", 2.0, 1703, [
        layer("Body", 4, 0.0, [
            stage("Halo", 0.0, 2.0, ellipse_ring((0, 0), 1.55, 1.55, 1.0, 0.16, 0.16, ICE, alpha=0.55, fi=0.0, fo=0.0, far=1.0)
                  .replace("float R = lerp(1.5500, 1.5500,", "float R = 1.55 + 0.15 * sin(TAU * a) + 0.0 * (")),
            stage("Glints", 0.0, 2.0, "".join(
                star(n(math.cos(g) * rr), n(math.sin(g) * rr * 1.1),
                     f"0.32 * sin(3.14159 * saturate(frac(a - {n(k / 16)}) / 0.3))",
                     f"step(frac(a - {n(k / 16)}), 0.3) * sin(3.14159 * saturate(frac(a - {n(k / 16)}) / 0.3))",
                     ICE if k % 3 else CASH)
                for k, (g, rr) in enumerate((R.uniform(0, TAU_PY), R.uniform(0.5, 1.5)) for _ in range(16)))),
        ], orient="face", size_override=4.6),
    ], loop=True, priority=1, plan="loot.md L3"))

    R = random.Random(1704)
    S.append(system("PenTick", "Loot", 0.6, 1704, [
        layer("Ground", 2.5, 0, [
            stage("Print", 0.2, 0.6, under(0.4, 0.75, 0.3, fi=0.2, fo=0.5) + ring(0.3, 0.75, 0.12, 0.05, PARCH, alpha=0.6, fi=0.2, fo=0.5)),
        ]),
        layer("Body", 3, 1.2, [
            stage("Flash", 0.0, 0.08, flash((0, 0.3), 0.25, 0.32, PARCH, peak=0.3, ray=1.5)),
            stage("Puff", 0.05, 0.6, puffs(R, 6, (0, 0.2), 0.45, 0.0, 1.6, 0.25, 0.7, PARCH, alpha=0.5, fi=0.1, fo=0.7)),
            stage("CoinGlint", 0.15, 0.4, coin((0, 1.2), 0.25, CASH, spin=1.5, rise=0.3)),
        ]),
    ], priority=2, plan="loot.md L7"))

    # Progress/LevelUpRing (F5), 0.6 s.
    R = random.Random(1101)
    S.append(system("LevelUpRing", "Progress", 0.6, 1101, [
        layer("Ground", 10, 0, [
            stage("GatherDisc", 0.0, 0.2, disc(3.0, 2.6, BRASS, 0.5, 0.5, fi=0.4, fo=0.5)),
            stage("UnderRing", 0.1, 0.6, under(1.5, 4.0, 0.45, width=0.8, fo=0.4)),
            stage("Wreath", 0.1, 0.6, ring(1.5, 4.0, 0.55, 0.22, BRASS, power=2.6, leaves=14, fo=0.45)),
            stage("IceLinger", 0.35, 0.6, ring(3.2, 4.2, 0.25, 0.1, ICE, alpha=0.4, fi=0.2, fo=0.6)),
        ]),
        layer("Body", 9, 3.0, [
            stage("Gather", 0.0, 0.14, gather(R, 10, (0, 1.0), 3.0, 0.14, CASH, squash=0.5)),
            stage("Release", 0.1, 0.24, flash((0, 0.7), 1.2, 1.8, PARCH, peak=0.25, ray=2.4)),
            stage("Column", 0.14, 0.6, column(3.0, 1.0, 6.0, BRASS, PARCH, rise=0.15, thin_from=0.45, bands=1.0, fo=0.3)),
            stage("WaistRing", 0.16, 0.45, ellipse_ring((0, 2.5), 1.6, 2.4, 0.3, 0.3, 0.1, PARCH, tilt=0.12, fo=0.4)),
            stage("Motes", 0.3, 0.6, motes_rise(R, 12, 1.6, 0.5, 5.0, 0.16, CASH, stagger=0.3)),
        ]),
    ], priority=1, plan="progress-travel.md F5"))

    # Combat/HitSpark (C1): 0.3 s, contact point, faces the camera.
    R = random.Random(2207)
    S.append(system("HitSpark", "Combat", 0.3, 2207, [
        layer("Body", 3, 0.0, [
            stage("Ground", 0.04, 0.24, under(0.45, 0.7, 0.3, fo=0.6) + ring(0.3, 0.8, 0.12, 0.04, BRASS, alpha=0.5, fo=0.7)),
            stage("Flash", 0.0, 0.09, flash((0, 0), 0.5, 0.6, mix(PARCH, BRASS, 0.3), peak=0.2, ray=2.6, rot=0.4)),
            stage("Streaks", 0.0, 0.25, streaks(R, 7, (0, 0), 0.15, 1.35, 0.55, 0.11, BRASS, drag=4.5, jitter=0.3)
                  + motes_burst(R, 3, (0, 0), 1.1, 0.12, 0.06, RUST, RUST, drag=4, fo=0.4, upbias=0.0)),
            stage("Chips", 0.04, 0.3, puffs(R, 4, (0, -0.1), 0.55, 0.0, 0.7, 0.08, 0.18, mix(RUST, BRASS, 0.5), alpha=0.8,
                                            fi=0.1, fo=0.6, angular=True)),
        ], orient="face"),
    ], priority=1, plan="combat.md C1"))

    # Combat/BossKOFlash (L3), baked at guardian R = 6; VfxPlayer scale adjusts.
    R = random.Random(4101)
    RK = 6.0
    S.append(system("BossKOFlash", "Combat", 0.56, 4101, [
        layer("Ground", 20, 0, [
            stage("UnderDisc", 0.0, 0.3, under(2.0, 3.0, 0.5, fo=0.6)),
            stage("UnderRing", 0.05, 0.45, under(RK * 0.95, RK, 0.5, width=0.5, fo=0.4)),
            stage("FloorDisc", 0.1, 0.56, disc(RK * 0.6, RK * 0.95, PARCH, 0.25, 0.4, fi=0.15, fo=0.5)),
            stage("GroundRing", 0.05, 0.45, ring(RK * 0.92, RK, 0.4, 0.3, BRASS, power=3.0, gaps=2, gapw=0.05, lobes=5,
                                                  lobe=0.035, fo=0.4)),
            stage("ShockRing", 0.15, 0.56, ring(RK * 0.9, RK * 1.5, 0.6, 0.08, PARCH, power=2.0, gaps=2, gapw=0.04,
                                                spin=0.05, fo=0.6)),
            stage("Flecks", 0.05, 0.4, streaks(R, 15, (0, 0), RK * 0.4, RK * 1.35, 1.2, 0.18, BRASS, drag=3.5)),
        ]),
        layer("Body", 12, 4.0, [
            stage("Flash", 0.0, 0.14, flash((0, 2.5), 2.6, 3.5, mix(PARCH, ICE, 0.3), peak=0.3, ray=2.0)),
            stage("RisingMotes", 0.05, 0.42, motes_rise(R, 8, 3.5, 0.3, 4.5, 0.2, ICE, stagger=0.25, fo=0.3)),
        ]),
    ], priority=1, plan="combat.md BossKOFlash"))

    # Combat/DeathBurst (C6): template pivot is 1 stud above the floor.
    R = random.Random(9013)
    S.append(system("DeathBurst", "Combat", 0.8, 9013, [
        layer("Ground", 14, 0, [
            stage("Under", 0.0, 0.8, under(1.5, 3.5, 0.3, fo=0.3)),
            stage("RingGlow", 0.05, 0.75, ring(1.2, 6.0, 0.6, 0.12, PARCH, power=2.4, fo=0.5)),
            stage("IceRing", 0.17, 0.75, ring(1.2, 4.5, 0.4, 0.1, ICE, power=2.4, notches=10, fo=0.5)),
        ]),
        layer("Body", 7, 2.5, [
            stage("Lines", 0.0, 0.16, streaks(R, 10, (0, 1.5), 0.6, 3.2, 2.4, 0.13, PARCH, drag=3.0, squash=0.85)),
            stage("Motes", 0.1, 0.7, motes_rise(R, 14, 1.6, 0.4, 4.0, 0.16, ICE, stagger=0.35)),
        ]),
    ], ground=-1.0, priority=1, plan="combat.md C6"))

    # Travel/TeleportCore (W1), 2.35 s; pivot at the root part (floor 2.6 below).
    # The hold pulse runs at half the sheet frame rate so alternate cells read bright and dim.
    R = random.Random(1302)
    fps = 16 / 2.35
    S.append(system("TeleportCore", "Travel", 2.35, 1302, [
        layer("Body", 10, 2.6, [
            stage("Gather", 0.0, 0.32, gather(R, 12, (0, 2.6), 2.8, 0.12, ICE, spiral_turns=0.3, streak=0.8)),
            stage("Core", 0.28, 1.72, sphere((0, 2.6), 0.8, 0.8, ICE, PARCH, pulse_hz=fps / 2, pulse_t0=0.5 / fps, fi=0.03, fo=0.02)),
            stage("Compression", 1.7, 1.97, sphere((0, 2.6), 0.8, 0.4, ICE, WHITE, fi=0.0, fo=0.05, gain=1.4)),
            stage("BurstUnder", 1.95, 2.35, under(1.0, 2.0, 0.4, fo=0.6, c=(0, 2.6))),
            stage("Burst", 1.95, 2.35, flash((0, 2.6), 1.6, 2.2, mix(ICE, WHITE, 0.4), peak=0.2, ray=2.2)
                  + ellipse_ring((0, 2.6), 0.8, 4.2, 0.35, 0.5, 0.1, ICE, fo=0.5)
                  + ellipse_ring((0, 0.0), 0.8, 4.4, 0.35, 0.4, 0.1, PARCH, fo=0.6, alpha=0.7)
                  + motes_burst(R, 10, (0, 2.6), 3.6, 0.18, 0.06, ICE, PARCH, drag=3.5, fo=0.4, streak=0.4)),
        ]),
    ], ground=-2.6, priority=1, plan="progress-travel.md W1"))

    # Travel/PortalSwirl (W1), 2 s loop at 8 fps; pivot on the pad top.
    R = random.Random(1301)
    S.append(system("PortalSwirl", "Travel", 2.0, 1301, [
        layer("Ground", 5, 0, [
            stage("Under", 0.0, 2.0, under(1.7, 1.7, 0.3, fi=0.0, fo=0.0).replace("float e = (saturate(a / 0.0010) * saturate((1.0 - a) / 0.0010))", "float e = 1.0")),
            stage("BasePrint", 0.0, 2.0, ring(2.0, 2.0, 0.3, 0.3, SEALIGHT, alpha=0.4, fi=0.0, fo=0.0, beads=12, bead=0.12,
                                              spin=1.0).replace("float e = (saturate(a / 0.0010) * saturate((1.0 - a) / 0.0010))", "float e = 1.0")),
        ]),
        layer("Body", 6, 2.6, [
            stage("Swirl", 0.0, 2.0, spiral((0, 2.2), 0.15, 1.15, 2, 0.9, 1.0, ICE, color_in=DEEPBLUE, width=0.18, alpha=0.95)),
            stage("Rim", 0.0, 2.0, ellipse_ring((0, 2.2), 1.5, 1.5, 1.0, 0.22, 0.22, ICE, alpha=0.9, fi=0.0, fo=0.0, beads=3, bead=0.2, far=1.0)
                  .replace("float e = (saturate(a / 0.0010) * saturate((1.0 - a) / 0.0010))", "float e = 1.0")),
            stage("Motes", 0.0, 2.0, motes_rise(R, 8, 1.2, 0.3, 4.0, 0.14, ICE, loop=True, sway=0.15)),
        ]),
    ], loop=True, priority=1, plan="progress-travel.md W1"))

    # Collection/PlacementLand (P8), 0.9 s at the pad.
    R = random.Random(124)
    S.append(system("PlacementLand", "Collection", 0.9, 124, [
        layer("Ground", 5, 0, [
            stage("UnderRing", 0.1, 0.5, under(1.6, 1.75, 0.45, width=0.5, fo=0.5)),
            stage("LandFlash", 0.1, 0.24, disc(0.8, 1.5, mix(BRASS, WHITE, 0.3), 0.95, 0.4, fi=0.1, fo=0.6)
                  + ring(0.5, 1.5, 0.3, 0.1, CASH, fi=0.05, fo=0.5, notches=6)),
            stage("FloorRing", 0.18, 0.9, ring(0.75, 2.0, 0.3, 0.08, SEALIGHT, power=2.5, notches=6, fo=0.5)),
        ]),
        layer("Body", 5, 1.5, [
            stage("Gather", 0.0, 0.12, gather(R, 6, (0, 0.6), 1.2, 0.1, ICE, squash=0.5, streak=0.3)),
            stage("RiseMotes", 0.18, 0.9, motes_rise(R, 10, 1.4, 0.1, 2.2, 0.12, ICE, stagger=0.3)),
        ]),
    ], priority=1, plan="collection.md PlacementLand"))

    # Second-trip systems.
    R = random.Random(1303)
    S.append(system("GateRunes", "Travel", 3.0, 1303, [
        layer("Ground", 5, 0, [
            stage("BasePrint", 0.0, 3.0, ring(1.5, 1.5, 0.35, 0.35, SEALIGHT, alpha=0.3, fi=0.0, fo=0.0, beads=8, bead=0.14,
                                              spin=1.0).replace("float e = (saturate(a / 0.0010) * saturate((1.0 - a) / 0.0010))",
                                                                "float e = 0.85 + 0.15 * sin(TAU * a)")),
        ]),
        layer("Body", 12, 5.0, [
            stage("ArchUnder", 0.0, 3.0, under(3.2, 3.2, 0.3, c=(0, 6.5)).replace("float e = (saturate(a / 0.0800) * saturate((1.0 - a) / 0.4000))", "float e = 1.0")),
            stage("ArchSwirl", 0.0, 3.0, spiral((0, 6.5), 0.6, 3.4, 3, 0.7, 1.0, ICE, color_in=SEA, width=0.12, alpha=0.75)
                  .replace("float e = 1.0", "float e = 0.85 + 0.25 * sin(TAU * a)")),
            stage("Motes", 0.0, 3.0, motes_rise(R, 18, 3.5, 0.3, 9.0, 0.15, mix(SEALIGHT, ICE, 0.5), loop=True, sway=0.2)),
        ]),
    ], loop=True, priority=2, plan="progress-travel.md W2"))

    R = random.Random(1304)
    S.append(system("GateOpenPulse", "Travel", 1.9, 1304, [
        layer("Ground", 16, 0, [
            stage("Under", 0.0, 1.9, under(1.5, 4.0, 0.35, fo=0.3)),
            stage("Ring", 0.0, 0.9, ring(1.5, 7.0, 0.6, 0.15, BRASS, power=2.0, leaves=18, fo=0.4)),
            stage("Print", 1.2, 1.9, ring(1.6, 2.2, 0.5, 0.3, PARCH, alpha=0.2, fi=0.2, fo=0.5)),
        ]),
        layer("Body", 16, 6.0, [
            stage("PulseBands", 0.7, 1.2, "".join(
                ellipse_ring((0, 0), 1.4, 1.4, 0.3, 0.25, 0.25, ICE, fi=0.05, fo=0.3)
                .replace("float2 q = w - float2(0.0000, 0.0000);", f"float2 q = w - float2(0.0, {n(off)} + 8.0 * a);")
                for off in (0.0, -1.5, -3.0))),
            stage("Column", 1.0, 1.9, column(2.0, 0.5, 12.0, BRASS, PARCH, rise=0.2, thin_from=0.25, bands=1.2, fo=0.4)
                  + ellipse_ring((0, 0.1), 1.0, 1.8, 0.3, 0.3, 0.1, BRASS, fo=0.5)),
            stage("Motes", 1.2, 1.9, motes_rise(R, 10, 1.4, 0.5, 9.0, 0.18, CASH, stagger=0.3)),
        ]),
    ], priority=2, plan="progress-travel.md T3"))

    R = random.Random(1201)
    S.append(system("RepPuff", "Station", 0.5, 1201, [
        layer("Ground", 4, 0, [
            stage("IceRing", 0.15, 0.4, under(0.8, 1.25, 0.35, width=0.4) + ring(0.8, 1.25, 0.25, 0.08, ICE, fo=0.5)),
        ]),
        layer("Body", 4, 1.5, [
            stage("Charge", 0.0, 0.1, gather(R, 4, (0, 1.2), 1.4, 0.1, PARCH, streak=0.5)),
            stage("Release", 0.08, 0.2, flash((0, 1.2), 0.6, 0.75, PARCH, peak=0.25, ray=2.0)),
            stage("Glints", 0.3, 0.5, motes_rise(R, 6, 0.9, 0.6, 3.0, 0.12, CASH, stagger=0.3, star_glint=True)),
        ]),
    ], ground=-0.5, priority=2, plan="progress-travel.md W3"))

    R = random.Random(1202)
    S.append(system("DismountShock", "Station", 0.6, 1202, [
        layer("Ground", 16, 0, [
            stage("UnderRing", 0.08, 0.3, under(2.8, 3.2, 0.5, width=0.9, fo=0.5)),
            stage("ShockRing", 0.12, 0.45, ring(3.0, 7.0, 0.6, 0.15, mix(ICE, WHITE, 0.4), power=2.2, beads=8, bead=0.3, fo=0.5)),
            stage("Print", 0.28, 0.6, disc(5.0, 6.0, ICE, 0.2, 0.5, fi=0.1, fo=0.6)),
            stage("Streaks", 0.12, 0.6, streaks(R, 24, (0, 0), 1.5, 7.4, 1.6, 0.16, mix(ICE, WHITE, 0.5), drag=3.5, fo=0.6)),
        ]),
        layer("Body", 10, 3.0, [
            stage("Compress", 0.0, 0.12, sphere((0, 2.0), 1.0, 0.6, WHITE, WHITE, fi=0.2, fo=0.2)
                  + gather(R, 16, (0, 2.0), 3.6, 0.09, ICE, streak=1.0)),
            stage("Release", 0.08, 0.2, flash((0, 2.0), 1.4, 1.5, mix(ICE, WHITE, 0.5), peak=0.2, ray=2.0, cutoff=True)),
            stage("UpperRing", 0.12, 0.32, ellipse_ring((0, 2.0), 1.5, 4.6, 0.32, 0.35, 0.1, ICE, fo=0.5, beads=8, bead=0.2)),
        ]),
    ], ground=-1.0, priority=2, plan="progress-travel.md W3"))

    R = random.Random(124)
    S.append(system("LegendaryRays", "Collection", 1.1, 124, [
        layer("Body", 9, 0.0, [
            stage("Under", 0.45, 0.7, under(2.0, 2.6, 0.4, fi=0.2, fo=0.5)),
            stage("Lead", 0.0, 0.32, spokes(8, (0, 0), 1.6, 1.9, 0.18, 0.0, 0.05, BRASS, alpha=0.3, fi=0.3, fo=0.2)),
            stage("Burst", 0.3, 0.7, spokes(16, (0, 0), 1.5, 4.2, 0.42, 0.0, 0.105, BRASS, fi=0.08, fo=0.55, root=0.12)
                  + flash((0, 0), 0.8, 1.1, mix(BRASS, WHITE, 0.5), peak=0.2, ray=1.6)),
            stage("Hold", 0.45, 0.68, spokes(16, (0, 0), 3.0, 2.2, 0.55, 0.1, 0.14, CASH, alpha=0.6, fi=0.1, fo=0.6)),
            stage("Motes", 0.62, 1.1, motes_burst(R, 20, (0, 0), 3.4, 0.14, 0.06, CASH, BRASS, drag=2.0, fo=0.5, upbias=0.0)),
        ], orient="face"),
    ], priority=2, plan="collection.md LegendaryRays"))

    # EvolveBurst and RebirthBurst share the chevron / star material family.
    R = random.Random(124)
    S.append(system("EvolveBurst", "Collection", 1.6, 124, [
        layer("Body", 8, 0.0, [
            stage("UnderRing", 0.0, 0.42, under(2.6, 0.6, 0.35, width=0.5, fi=0.1, fo=0.1)),
            stage("Gather", 0.0, 0.42, gather(R, 12, (0, 0), 3.0, 0.12, ICE, spiral_turns=0.5, streak=0.5)
                  + chevrons((0, 0), 4, 2.6, 0.5, 0.6, ICE)),
            stage("Flash", 0.38, 0.58, flash((0, 0), 2.4, 3.0, PARCH, peak=0.3, ray=1.8) + diamond((0, 0), 0.8, 0.4, PARCH)),
            stage("RevealRings", 0.55, 0.98, ellipse_ring((0, 0), 0.9, 3.6, 1.0, 0.35, 0.08, SEALIGHT, fo=0.5, far=1.0)
                  + ellipse_ring((0, 0), 0.6, 2.8, 1.0, 0.25, 0.06, SEALIGHT, fo=0.5, alpha=0.7, far=1.0)
                  + motes_burst(R, 12, (0, 0), 3.4, 0.16, 0.06, BRASS, CASH, drag=3.0, fo=0.4, upbias=0.0, streak=0.4)),
            stage("Settle", 0.95, 1.6, ellipse_ring((0, 0), 2.6, 2.8, 1.0, 0.1, 0.06, BRASS, alpha=0.6, fi=0.1, fo=0.6, far=1.0)
                  + motes_rise(R, 16, 2.8, 2.5, -1.8, 0.11, PARCH, stagger=0.4)
                  + star_glyph((0, 0.6), 0.2, 0.7, CASH, rise=1.2, fi=0.15, fo=0.4)),
        ], orient="face"),
    ], priority=2, plan="collection.md EvolveBurst"))

    # Progress/RebirthBurst (W6, owner flag): no stage plan file; timing follows the VfxTemplates
    # placeholder (compression 0-0.3, white flash 0.28, rising rings 0.3-0.9, glyph 0.5-1.5, sparks).
    R = random.Random(1102)
    S.append(system("RebirthBurst", "Progress", 1.8, 1102, [
        layer("Ground", 12, 0, [
            stage("Under", 0.0, 1.0, under(1.5, 3.5, 0.4, fo=0.4)),
            stage("Ring", 0.28, 1.0, ring(1.0, 5.4, 0.6, 0.12, ICE, power=2.4, leaves=16, fo=0.5)),
        ]),
        layer("Body", 12, 4.5, [
            stage("Compression", 0.0, 0.32, gather(R, 14, (0, 2.5), 4.0, 0.14, ICE, spiral_turns=0.5, streak=0.6)
                  + chevrons((0, 2.5), 4, 3.0, 0.6, 0.7, ICE)),
            stage("WhiteFlash", 0.28, 0.5, flash((0, 2.5), 3.0, 3.6, mix(ICE, WHITE, 0.6), peak=0.25, ray=2.0)
                  + diamond((0, 2.5), 1.0, 0.5, WHITE)),
            stage("RisingRings", 0.3, 0.95, "".join(
                ellipse_ring((0, 0), 1.2, 3.0, 0.32, 0.35, 0.1, mix(ICE, BRASS, k / 2), fo=0.5)
                .replace("float2 q = w - float2(0.0000, 0.0000);", f"float2 q = w - float2(0.0, {n(0.4 + k * 0.4)} + {n(5.0 - k)} * a);")
                for k in range(3))),
            stage("Sparks", 0.3, 0.8, motes_burst(R, 10, (0, 2.5), 4.4, 0.18, 0.06, WHITE, ICE, drag=3.0, fo=0.4, streak=0.5)),
            stage("Glyph", 0.5, 1.5, star_glyph((0, 3.0), 0.4, 1.3, BRASS, rise=1.0, fi=0.15, fo=0.4)
                  + motes_rise(R, 12, 2.4, 0.5, 7.0, 0.14, BRASS, stagger=0.4)),
        ]),
    ], priority=2, plan="VfxTemplates RebirthBurst placeholder timing (no stage plan)"))

    return S


SYSTEMS = build()
BY_NAME = {s["system"]: s for s in SYSTEMS}


def layer_file(system_name, layer_key):
    """Sheet basename: the Body layer keeps the documented <System>.png path."""
    return system_name if layer_key == "Body" else f"{system_name}_{layer_key}"


def asset_name(system_name, layer_key):
    return "NS_" + system_name + ("" if layer_key == "Body" else layer_key)


def roblox_lift(sys_row, lay):
    """Attachment height relative to the template pivot."""
    if lay["key"] == "Ground":
        return round(sys_row["ground"] + 0.06, 3)
    return round(sys_row["ground"] + lay["center"], 3)


def shader(sys_row, lay, st):
    dur = st["t1"] - st["t0"]
    center = 0.0 if lay["key"] == "Ground" else lay["center"]
    return head(dur, st["t0"], lay["size"] / 2, center) + st["code"] + foot(lay["under"])
