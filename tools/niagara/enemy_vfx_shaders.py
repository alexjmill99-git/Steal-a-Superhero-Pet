"""HLSL sprite looks for the World 1 enemy cast families (Roster `fx` keys).

Each family has two Niagara Systems under /Game/EnemyVFX/<family>/:
  NS_<Family>       ground print, viewed top-down. UV (0.5, 0.5) is the footprint centre (disc/ring)
                    or the lane section centre. Disc/ring radius 1 = footprint radius minus the
                    0.55-stud inset; lanes span x -1..1 across the inset width and s 0..1 along the
                    section (s = 1 at the top edge = far end). Nothing is drawn outside that frame,
                    so the server warning border stays visible.
  NS_<Family>Crest  upright billboard: cells 0-7 anticipation (gathering lines, compression ring,
                    pulled motes), cells 8-15 release flash and crest (shock ring, streak sparks,
                    accent), played at CastSocket and at contact.
Ground stages over particle age t: release flash 0-0.12, travel 0.05-0.4, peak 0.3-0.5,
decay 0.45-1 (after-ridges, floor print, motes). Every look composites a dark under-layer
beneath its bright layers so it reads on grass, sand and snow.
"""

PRE = """
float2 p = (UV - 0.5) * 2.0;
float t = saturate(Age);
float r = length(p);
float a = atan2(p.y, p.x);
float s = saturate(0.5 - 0.5 * p.y);
float x = p.x;
float3 C = float3(0, 0, 0);
float A = 0;
"""
POST = "return float4(C / max(A, 0.0001), saturate(A));\n"


def lin(r, g, b):
    def channel(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return "float3(%.4f, %.4f, %.4f)" % (channel(r), channel(g), channel(b))


DARK = lin(18, 14, 22)
WHITE = lin(255, 253, 246)


def E(a, b, c, d, v="t"):
    """Envelope: rises over a..b, falls over c..d."""
    return f"(smoothstep({a}, {b}, {v}) * (1.0 - smoothstep({c}, {d}, {v})))"


def layer(color, alpha, body=""):
    return f"{{\n{body}\nfloat k_ = saturate({alpha});\nC = {color} * k_ + C * (1.0 - k_);\nA = k_ + A * (1.0 - k_);\n}}\n"


def noise(name, q):
    h = "frac(sin(dot({i}, float2(127.1, 311.7))) * 43758.5453)"
    i = name + "i"
    return (
        f"float2 {i} = floor({q}); float2 {name}f = frac({q}); {name}f = {name}f * {name}f * (3.0 - 2.0 * {name}f);\n"
        f"float {name} = lerp(lerp({h.format(i=i)}, {h.format(i=i + '+float2(1,0)')}, {name}f.x), "
        f"lerp({h.format(i=i + '+float2(0,1)')}, {h.format(i=i + '+float2(1,1)')}, {name}f.x), {name}f.y);\n"
    )


# ── Disc / ring primitives (r = 1 at the inset rim) ───────────────────────────────────────────

def under_disc(radius, alpha):
    return layer(DARK, f"(1.0 - smoothstep(({radius}) * 0.7, ({radius}) + 0.08, r)) * ({alpha})")


def ring(radius, width, color, alpha, teeth=0, phase="0.0"):
    body = f"float d = abs(r - ({radius})); float m = 1.0 - smoothstep(({width}) * 0.3, ({width}), d);"
    if teeth:
        body += f"\nm *= lerp(1.0, smoothstep(-0.55, 0.25, cos(a * {teeth}.0 + {phase})), 0.75);"
    return layer(color, f"m * ({alpha}) * step(r, 1.0)", body)


def ridges(radius, spacing, count, color, alpha):
    body = (
        f"float q = (({radius}) - r) / {spacing};"
        f"\nfloat m = step(0.0, q) * step(q, {count}.0) * (1.0 - smoothstep(0.12, 0.32, abs(frac(q + 0.5) - 0.5)));"
        f"\nm *= exp(-q * 0.6) * step(r, 1.0);"
    )
    return layer(color, f"m * ({alpha})", body)


def fill(radius, color, alpha, soft=0.55, inner="0.0"):
    body = f"float m = (1.0 - smoothstep(({radius}) * {soft}, ({radius}), r)) * smoothstep(({inner}), ({inner}) + 0.04, r);"
    return layer(color, f"m * ({alpha})", body)


def core(sigma, color, alpha, center="float2(0.0, 0.0)"):
    return layer(color, f"exp(-dot(p - {center}, p - {center}) / {sigma}) * ({alpha})")


def spokes(n, r0, r1, width, color, alpha, seed=1.3, rmin="0.0"):
    body = f"""
float m = 0.0;
for (int i = 0; i < {n}; ++i)
{{
    float ai = i * 6.283185 / {n}.0 + {seed} * sin(i * 2.3 + {seed});
    float2 dir = float2(cos(ai), sin(ai));
    float dx = dot(p, dir);
    float dy = abs(dot(p, float2(-dir.y, dir.x)));
    float r0 = ({r0}) * (0.85 + 0.15 * sin(i * 1.7));
    float r1 = ({r1}) * (0.85 + 0.15 * sin(i * 1.7));
    float along = saturate((dx - r0) / max(r1 - r0, 0.001));
    float inside = smoothstep(r0, r0 + 0.03, dx) * (1.0 - smoothstep(r1 - 0.03, r1, dx));
    float w = ({width}) * (1.0 - along * 0.8);
    m = max(m, inside * (1.0 - smoothstep(w * 0.25, w, dy)));
}}
m *= step(r, 1.0) * step({rmin}, r);
"""
    return layer(color, f"m * ({alpha})", body)


def blotch(scale, threshold, color, alpha, mask="step(r, 1.0)", drift="float2(0.0, 0.0)", soft="0.3"):
    body = noise("nz", f"p * {scale} + {drift}") + f"float m = smoothstep({threshold}, {threshold} + {soft}, nz) * ({mask});"
    return layer(color, f"m * ({alpha})", body)


def star(n, radius, color, alpha, sharp=24):
    body = (
        f"float spike = pow(abs(cos(a * {n}.0 * 0.5)), {sharp}.0);"
        f"\nfloat m = spike * (1.0 - smoothstep(0.0, ({radius}), r)) + exp(-r * r / (0.02 + 0.05 * ({radius})));"
        f"\nm *= step(r, 1.0);"
    )
    return layer(color, f"saturate(m) * ({alpha})", body)


def sweep_arc(head, span, radius, width, color, alpha):
    """Arc whose head angle (radians, 0 = forward/up) sweeps; tail fades over `span`."""
    body = (
        "float ang = atan2(p.x, -p.y);"
        f"\nfloat behind = ({head}) - ang;"
        f"\nfloat m = step(0.0, behind) * (1.0 - smoothstep(0.0, ({span}), behind));"
        f"\nm *= 1.0 - smoothstep(({width}) * 0.3, ({width}), abs(r - ({radius})));"
    )
    return layer(color, f"m * ({alpha})", body)


def band_mask(inner):
    return f"(smoothstep({inner}, {inner} + 0.03, r) * step(r, 1.0))"


# ── Lane primitives (s along 0..1 near→far, x across -1..1) ───────────────────────────────────

ACROSS = "(1.0 - smoothstep(0.84, 1.0, abs(x)))"


def under_lane(width, alpha, s0="0.0", s1="1.0"):
    return layer(DARK, f"(1.0 - smoothstep(({width}) * 0.6, ({width}), abs(x))) * step({s0}, s) * step(s, {s1}) * ({alpha})")


def front(pos, width, color, alpha, wobble="0.03"):
    body = f"float d = abs(s - ({pos}) - {wobble} * sin(x * 5.0 + t * 9.0)); float m = (1.0 - smoothstep(({width}) * 0.3, ({width}), d)) * {ACROSS};"
    return layer(color, f"m * ({alpha})", body)


def wake(pos, length, color, alpha, span="0.75"):
    body = f"float b = ({pos}) - s; float m = step(0.0, b) * exp(-b / {length}) * (1.0 - smoothstep(({span}) * 0.7, ({span}), abs(x)));"
    return layer(color, f"m * ({alpha})", body)


def centerline(width, color, alpha, s0="0.0", s1="1.0", wob="0.0"):
    body = f"float m = (1.0 - smoothstep(({width}) * 0.3, ({width}), abs(x - ({wob})))) * smoothstep({s0}, ({s0}) + 0.02, s) * (1.0 - smoothstep(({s1}) - 0.02, {s1}, s));"
    return layer(color, f"m * ({alpha})", body)


def zig(width, color, alpha, seed, s0="0.0", s1="1.0", amp="0.4"):
    # Triangle-wave kinks re-seeded 20x per second read as a forked discharge, not a smooth wave.
    wob = f"({amp}) * (abs(frac(s * 6.5 + {seed} + floor(t * 20.0) * 0.37) - 0.5) * 4.0 - 1.0) * (0.6 + 0.4 * sin(s * 17.0 + {seed} * 3.0))"
    return centerline(width, color, alpha, s0, s1, wob)


def lane_ridges(pos, spacing, count, color, alpha):
    body = (
        f"float q = (({pos}) - s) / {spacing};"
        f"\nfloat m = step(0.0, q) * step(q, {count}.0) * (1.0 - smoothstep(0.1, 0.3, abs(frac(q + 0.5) - 0.5)));"
        f"\nm *= exp(-q * 0.5) * {ACROSS};"
    )
    return layer(color, f"m * ({alpha})", body)


def lane_sparks(pos, n, color, alpha, spread="0.9"):
    body = f"""
float m = 0.0;
for (int i = 0; i < {n}; ++i)
{{
    float side = (i % 2 == 0) ? 1.0 : -1.0;
    float sy = ({pos}) + 0.08 * sin(i * 3.1);
    float ax = side * (0.15 + ({spread}) * frac(0.37 * i + 0.21) * smoothstep(0.0, 0.4, t));
    float2 head = float2(ax, sy);
    float2 dir = normalize(float2(side, 0.35 * sin(i * 1.9)));
    float2 local = float2(x - head.x, s - head.y);
    float dx = dot(local, dir);
    float dy = abs(dot(local, float2(-dir.y, dir.x)));
    m = max(m, smoothstep(-0.18, 0.0, dx) * (1.0 - smoothstep(0.0, 0.03, dx)) * (1.0 - smoothstep(0.004, 0.018, dy)));
}}
m *= {ACROSS};
"""
    return layer(color, f"m * ({alpha})", body)


def lane_blotch(scale, threshold, color, alpha, mask, drift="float2(0.0, 0.0)", soft="0.3", stretch="float2(1.0, 3.0)"):
    body = noise("nz", f"float2(x, s) * {stretch} * {scale} + {drift}") + f"float m = smoothstep({threshold}, {threshold} + {soft}, nz) * ({mask}) * {ACROSS};"
    return layer(color, f"m * ({alpha})", body)


def plate(center_s, half_s, half_x, color, alpha, glow=0.0):
    body = (
        f"float2 q = float2(abs(x) / {half_x}, abs(s - ({center_s})) / {half_s});"
        f"\nfloat box = max(q.x, q.y);"
        f"\nfloat m = (1.0 - smoothstep(0.92, 1.0, box)) * (0.45 + 0.55 * smoothstep(0.7, 0.95, box)) + {glow} * exp(-box * 3.0);"
    )
    return layer(color, f"saturate(m) * ({alpha})", body)


# ── Crest (upright billboard; y negative = up in the texture) ─────────────────────────────────

CREST_ARGS = {}


def crest(hot, glow, accent, spokes_n=10, accent_color=None):
    code = _crest(hot, glow, accent, spokes_n, accent_color)
    CREST_ARGS[code] = (hot, glow, accent, accent_color or glow)
    return code


def _crest(hot, glow, accent, spokes_n=10, accent_color=None):
    accent_color = accent_color or glow
    pre = PRE
    out = []
    # Anticipation (t < 0.5): lines rush inward, a compression ring tightens, motes pulled in.
    out.append(layer(DARK, f"(1.0 - smoothstep(0.25, 0.75, r)) * {E(0.0, 0.2, 0.62, 0.8)} * 0.55"))
    gather = "saturate(t / 0.5)"
    out.append(spokes(spokes_n, f"lerp(0.62, 0.12, {gather})", f"lerp(0.98, 0.32, {gather})", "0.05", glow, f"{E(0.0, 0.08, 0.44, 0.52)} * 0.85", seed=0.7))
    out.append(ring(f"lerp(0.9, 0.16, pow({gather}, 0.8))", "0.06", glow, f"{E(0.02, 0.12, 0.44, 0.52)} * 0.9", teeth=6, phase="t * 8.0"))
    out.append(core(f"lerp(0.004, 0.03, {gather})", hot, f"{E(0.0, 0.45, 0.5, 0.62)}"))
    # The socket compresses into one lip. Fine edges separate as its body thins.
    k = "saturate((t - 0.5) / 0.5)"
    flutes = {"dust": 3, "ember": 5, "shards": 4, "bolt": 7, "smoke": 2, "rings": 1, "sparks": 6}
    pre += f"""
float flight = {k};
float lip = 0.13 + 0.76*(1.0-pow(1.0-flight,2.0)) + 0.044*flight*cos(a*{flutes[accent]}.0);
float peel = smoothstep(0.14,0.77,flight);
float breadth = lerp(0.15,0.022,peel);
float facing = smoothstep(-0.79,0.35,cos(a+0.9));
"""
    live = E(0.496, 0.55, 0.77, 1.0)
    out.append(layer(DARK, f"facing * exp(-abs(r-lip+breadth*0.5)/(breadth*1.25)) * {live}"))
    out.append(layer(glow, f"facing * exp(-abs(r-lip+breadth*0.46)/breadth) * {live}"))
    out.append(layer(hot, f"facing * exp(-68.0*abs(r-lip)) * {live}"))
    for offset, delay, weight in [(0.19, 0.13, 0.68), (0.32, 0.31, 0.45)]:
        sep = f"smoothstep({delay},0.90,flight)"
        out.append(layer(glow, f"{sep} * exp(-86.0*abs(r-lip+{offset}*{sep})) * {weight} * {live}"))
    out.append(spokes(max(3, spokes_n // 2), "lip*0.92", "min(0.98,lip+0.14*flight)",
                      "0.021", hot, f"{E(0.54, 0.61, 0.73, 0.91)} * 0.56", seed=2.1))
    if accent == "dust":
        out.append(blotch("4.0", "0.55", accent_color, f"{E(0.55, 0.65, 0.85, 1.0)} * 0.38", mask="exp(-8*abs(r-lip+0.12))*facing", drift="float2(0.0, t * 2.0)"))
    elif accent == "ember":
        out.append(blotch("9.0", "0.78", accent_color, f"{E(0.55, 0.62, 0.85, 1.0)}", mask="step(r, 0.95)", drift="float2(0.0, t * 6.0)"))
    elif accent == "shards":
        out.append(spokes(6, f"lerp(0.25, 0.8, {k})", f"lerp(0.4, 0.95, {k})", "0.09", accent_color, f"{E(0.52, 0.58, 0.8, 0.95)}", seed=0.4))
    elif accent == "bolt":
        out.append(layer(accent_color, f"(1.0 - smoothstep(0.01, 0.045, abs(p.x - 0.18 * sin(p.y * 9.0 + floor(t * 24.0) * 2.1) * sin(p.y * 3.1)))) * step(p.y, 0.1) * {E(0.5, 0.52, 0.66, 0.8)}"))
    elif accent == "smoke":
        out.append(blotch("3.0", "0.45", accent_color, f"{E(0.55, 0.7, 0.85, 1.0)} * 0.38", mask="exp(-7*abs(r-lip+0.14))*facing", drift="float2(0.0, t * 1.5)"))
    elif accent == "rings":
        out.append(ring(f"lerp(0.3, 0.98, {k})", "0.03", accent_color, f"{E(0.6, 0.66, 0.85, 1.0)}", teeth=12, phase="2.0"))
    return pre + "".join(out) + POST


# ── Impact (upright contact burst at the planted hit; owner rule: intense, staged, lingering) ──
# Stage times on the 16-cell sheet (t = normalised age):
#   flash    0.00-0.14  hot core and star spikes, dark under-layer pops in
#   shock    0.04-0.50  toothed shock ring races out, streak sparks fly past it
#   ridges   0.18-0.75  two after-ridges separate behind the front, accent smoke/dust/embers rise
#   decay    0.45-1.00  motes drift and fade, a faint contour outlives the core

def impact(hot, glow, accent, accent_color=None):
    accent_color = accent_color or glow
    out = []
    pre = PRE + """
float go = 1.0 - pow(1.0 - saturate(t / 0.5), 2.2);
float front = lerp(0.08, 0.9, go);
"""
    # Dark under-layer only behind the flash and the moving shock band, so the centre stays
    # see-through (the avatar and caster remain visible through the burst).
    out.append(layer(DARK, f"(1.0 - smoothstep(0.08, 0.4, r)) * {E(0.0, 0.02, 0.08, 0.2)} * 0.45"))
    out.append(ring("front - 0.07", "0.22", DARK, f"{E(0.03, 0.08, 0.35, 0.6)} * 0.4"))
    # Flash: a blinding core with star spikes.
    out.append(core("0.06", glow, f"{E(0.0, 0.03, 0.12, 0.3)}"))
    out.append(star(8, "lerp(0.35, 0.95, saturate(t / 0.12))", hot, f"{E(0.0, 0.02, 0.1, 0.2)}", sharp=40))
    out.append(core("0.015", WHITE, f"{E(0.0, 0.02, 0.1, 0.18)}"))
    # Shock: broad glow band behind a hot lip, with teeth, plus streak sparks outrunning it.
    out.append(ring("front - 0.05", "0.16", glow, f"{E(0.03, 0.08, 0.35, 0.55)} * 0.8"))
    out.append(ring("front", "0.05", hot, f"{E(0.03, 0.07, 0.3, 0.48)}", teeth=9, phase="1.3"))
    out.append(spokes(14, "front * 0.85", "min(0.99, front * 0.85 + 0.25)", "0.03", hot, f"{E(0.05, 0.1, 0.32, 0.5)}", seed=2.7))
    # Ridges: two separated after-rings following the front at a distance.
    for lag, weight in [(0.2, 0.75), (0.38, 0.5)]:
        out.append(ring(f"max(0.0, front - {lag})", "0.035", glow, f"{E(0.18, 0.26, 0.6, 0.8)} * {weight}"))
    if accent in ("dust", "smoke"):
        out.append(blotch("3.5", "0.5", accent_color, f"{E(0.15, 0.3, 0.7, 1.0)} * 0.5", mask="smoothstep(0.25, 0.55, r) * step(r, 0.97)", drift="float2(0.0, t * 1.8)"))
    elif accent in ("ember", "sparks"):
        out.append(blotch("10.0", "0.8", accent_color, f"{E(0.12, 0.2, 0.75, 1.0)}", mask="step(r, front)", drift="float2(0.0, t * 5.0)"))
    elif accent == "shards":
        out.append(spokes(7, "front * 0.4", "front * 0.75", "0.08", accent_color, f"{E(0.1, 0.18, 0.6, 0.85)}", seed=0.9))
    elif accent == "bolt":
        out.append(layer(accent_color, f"(1.0 - smoothstep(0.01, 0.04, abs(p.x - 0.2 * sin(p.y * 8.0 + floor(t * 20.0) * 1.7) * sin(p.y * 2.7)))) * step(r, front) * {E(0.04, 0.06, 0.3, 0.5)}"))
    elif accent == "rings":
        out.append(ring("front * 0.6", "0.025", accent_color, f"{E(0.12, 0.2, 0.55, 0.8)}", teeth=16, phase="0.4"))
    # Decay: drifting motes and a faint outer contour.
    out.append(blotch("14.0", "0.86", hot, f"{E(0.4, 0.5, 0.85, 1.0)} * 0.9", mask="step(r, 0.95)", drift="float2(0.0, t * 3.0)", soft="0.08"))
    out.append(ring("0.9", "0.02", glow, f"{E(0.42, 0.5, 0.8, 1.0)} * 0.45"))
    return pre + "".join(out) + POST


# ── Families ──────────────────────────────────────────────────────────────────────────────────
# Each entry: kind (lane / disc / ring), ground HLSL, crest HLSL, optional variants {suffix: hlsl}.

def disc_family(layers):
    return PRE + "".join(layers) + POST


def lane_family(layers):
    return PRE + "".join(layers) + POST


T_K = "(1.0 - pow(1.0 - saturate((t - 0.05) / 0.35), 2.0))"  # travel 0.05→0.4, eased


def build():
    F = {}

    def add(name, kind, ground, crest_look, variants=None):
        hot, glow, accent, accent_color = CREST_ARGS[crest_look]
        F[name] = {"kind": kind, "ground": ground, "crest": crest_look, "variants": variants or {},
                   "impact": impact(hot, glow, accent, accent_color)}

    cream, tan = lin(245, 236, 214), lin(196, 165, 118)
    add("ceramicKnock", "lane", lane_family([
        under_lane("0.7", f"{E(0.0, 0.08, 0.5, 0.9)} * 0.45", "0.25", "1.0"),
        wake(f"lerp(0.1, 0.78, {T_K})", "0.18", tan, f"{E(0.02, 0.1, 0.35, 0.7)} * 0.55", span="0.5"),
        front(f"lerp(0.1, 0.78, {T_K})", "0.06", cream, f"{E(0.0, 0.05, 0.3, 0.45)}"),
        core("0.02", WHITE, f"{E(0.25, 0.32, 0.38, 0.55)}", center="float2(0.0, -0.56)"),
        ring_lane("0.72", f"lerp(0.05, 0.5, saturate((t - 0.3) / 0.45))", "0.05", cream, f"{E(0.3, 0.36, 0.6, 0.85)}"),
        lane_sparks("0.74", 10, WHITE, f"{E(0.3, 0.34, 0.55, 0.75)}"),
        lane_blotch("6.0", "0.7", tan, f"{E(0.4, 0.55, 0.8, 1.0)} * 0.6", "smoothstep(0.45, 0.6, s)"),
    ]), crest(WHITE, cream, "dust", accent_color=tan))

    pale = lin(226, 229, 238)
    add("lowArc", "disc", disc_family([
        under_disc("0.95", f"{E(0.0, 0.12, 0.6, 1.0)} * 0.35"),
        sweep_arc("lerp(-2.6, 2.6, saturate(t / 0.35))", "1.6", "0.78", "0.14", pale, f"{E(0.0, 0.04, 0.38, 0.55)}"),
        sweep_arc("lerp(-2.6, 2.6, saturate(t / 0.35))", "0.5", "0.78", "0.05", WHITE, f"{E(0.0, 0.04, 0.32, 0.45)}"),
        sweep_arc("lerp(-2.6, 2.6, saturate((t - 0.04) / 0.35))", "1.2", "0.55", "0.06", pale, f"{E(0.04, 0.1, 0.35, 0.5)} * 0.6"),
        ridges("lerp(0.5, 0.95, saturate((t - 0.3) / 0.5))", "0.08", 3, pale, f"{E(0.35, 0.45, 0.75, 1.0)} * 0.55"),
        blotch("5.0", "0.62", tan, f"{E(0.3, 0.45, 0.8, 1.0)} * 0.55", mask="smoothstep(0.5, 0.75, r) * step(r, 1.0)"),
    ]), crest(WHITE, pale, "dust", accent_color=tan))

    dust, dustd = lin(168, 146, 114), lin(120, 100, 76)
    add("dustTrail", "lane", lane_family([
        under_lane("0.8", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.4"),
        lane_blotch("2.5", "0.35", dustd, f"{E(0.05, 0.2, 0.6, 1.0)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.05, {T_K} + 0.04, s)) * (1.0 - smoothstep(0.35, 0.8, abs(x)))", drift="float2(0.0, -t * 3.0)", soft="0.45"),
        lane_blotch("4.0", "0.5", dust, f"{E(0.05, 0.2, 0.55, 0.95)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.08, {T_K}, s)) * (1.0 - smoothstep(0.25, 0.65, abs(x)))", drift="float2(1.3, -t * 4.0)", soft="0.4"),
        front(T_K, "0.08", lin(232, 214, 180), f"{E(0.02, 0.08, 0.35, 0.5)}"),
        lane_ridges(T_K, "0.09", 4, dust, f"{E(0.2, 0.3, 0.7, 1.0)} * 0.55"),
        lane_sparks(T_K, 8, lin(250, 236, 200), f"{E(0.1, 0.15, 0.4, 0.55)}"),
    ]), crest(lin(250, 236, 200), dust, "dust", accent_color=dustd))

    teal = lin(96, 222, 178)
    add("toolArc", "lane", lane_family([
        under_lane("0.9", f"{E(0.0, 0.08, 0.45, 0.85)} * 0.4", "0.3", "1.0"),
        layer(teal, f"(1.0 - smoothstep(0.03, 0.1, abs(length(float2(x, s + 0.15)) - 0.95))) * step(atan2(x, s + 0.15), lerp(-0.9, 0.9, saturate(t / 0.25))) * step(-0.9, atan2(x, s + 0.15)) * {E(0.0, 0.03, 0.35, 0.55)}"),
        layer(WHITE, f"(1.0 - smoothstep(0.01, 0.035, abs(length(float2(x, s + 0.15)) - 0.95))) * step(atan2(x, s + 0.15), lerp(-0.9, 0.9, saturate(t / 0.25))) * step(lerp(-0.9, 0.9, saturate(t / 0.25)) - 0.5, atan2(x, s + 0.15)) * {E(0.0, 0.03, 0.28, 0.4)}"),
        layer(teal, f"(1.0 - smoothstep(0.02, 0.06, abs(length(float2(x, s + 0.15)) - 0.8))) * step(-0.9, atan2(x, s + 0.15)) * step(atan2(x, s + 0.15), 0.9) * {E(0.25, 0.35, 0.6, 0.9)} * 0.5"),
        lane_sparks("0.78", 8, WHITE, f"{E(0.2, 0.25, 0.45, 0.6)}"),
        core("0.03", WHITE, f"{E(0.18, 0.24, 0.3, 0.45)}", center="float2(0.0, -0.6)"),
    ]), crest(WHITE, teal, "shards"))

    green = lin(126, 236, 120)
    add("greenRipple", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.35"),
        core("0.03", WHITE, f"{E(0.0, 0.03, 0.08, 0.2)}"),
        ring(f"lerp(0.05, 0.98, {T_K})", "lerp(0.16, 0.05, t)", green, f"{E(0.0, 0.05, 0.45, 0.7)}", teeth=10, phase="t * 4.0"),
        ring(f"lerp(0.05, 0.98, saturate((t - 0.08) / 0.4))", "0.03", WHITE, f"{E(0.08, 0.12, 0.4, 0.6)} * 0.8"),
        ring(f"lerp(0.05, 0.8, saturate((t - 0.16) / 0.45))", "0.05", green, f"{E(0.16, 0.22, 0.55, 0.8)} * 0.7"),
        ridges(f"lerp(0.2, 0.98, {T_K})", "0.1", 4, green, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.45"),
        spokes(12, f"lerp(0.1, 0.7, {T_K})", f"lerp(0.25, 0.95, {T_K})", "0.03", WHITE, f"{E(0.25, 0.3, 0.5, 0.7)}"),
    ]), crest(WHITE, green, "rings"))

    sand, sandd = lin(222, 192, 134), lin(150, 118, 76)
    add("sandWake", "lane", lane_family([
        under_lane("0.85", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.4"),
        lane_blotch("3.0", "0.45", sandd, f"{E(0.05, 0.15, 0.6, 1.0)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.06, {T_K}, s)) * exp(-({T_K} - s) * 2.5) * (1.0 - smoothstep(0.3, 0.75, abs(x)))", soft="0.4"),
        front(T_K, "0.12", sand, f"{E(0.02, 0.08, 0.4, 0.55)}", wobble="0.06"),
        front(f"{T_K} - 0.02", "0.03", lin(255, 240, 200), f"{E(0.02, 0.08, 0.35, 0.5)}"),
        lane_ridges(T_K, "0.11", 4, sand, f"{E(0.15, 0.3, 0.75, 1.0)} * 0.6"),
        lane_sparks(T_K, 8, lin(255, 236, 190), f"{E(0.1, 0.15, 0.4, 0.6)}"),
    ]), crest(lin(255, 240, 200), sand, "dust", accent_color=sandd))

    add("dustRing", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.4"),
        core("0.05", lin(250, 236, 200), f"{E(0.0, 0.03, 0.1, 0.25)}"),
        blotch("4.5", "0.42", dustd, f"{E(0.05, 0.15, 0.7, 1.0)} * 0.42", mask=f"smoothstep({T_K} - 0.4, {T_K} - 0.1, r) * step(r, {T_K} + 0.03) * step(r, 1.0)", drift="float2(t, t)"),
        ring(T_K, "lerp(0.2, 0.05, t)", dust, f"{E(0.0, 0.05, 0.5, 0.75)}", teeth=14, phase="0.7"),
        ring(T_K, "0.03", lin(250, 236, 200), f"{E(0.02, 0.06, 0.4, 0.6)}"),
        ridges(T_K, "0.09", 3, dust, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.5"),
        spokes(14, f"lerp(0.1, 0.7, {T_K})", f"lerp(0.25, 0.97, {T_K})", "0.035", lin(255, 240, 210), f"{E(0.25, 0.3, 0.5, 0.65)}"),
    ]), crest(lin(250, 236, 200), dust, "dust", accent_color=dustd))

    frost, ice = lin(150, 212, 255), lin(226, 248, 255)
    add("frostLine", "lane", lane_family([
        under_lane("0.5", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.4"),
        layer(frost, f"(1.0 - smoothstep(0.08, 0.3, abs(x))) * step(s, {T_K}) * {E(0.02, 0.08, 0.6, 0.95)} * 0.6"),
        centerline("0.05", ice, f"{E(0.02, 0.06, 0.55, 0.85)}", "0.0", T_K),
        front(T_K, "0.05", WHITE, f"{E(0.02, 0.06, 0.35, 0.45)}"),
        spokes_lane_shards(frost, ice),
        lane_blotch("8.0", "0.72", ice, f"{E(0.3, 0.4, 0.85, 1.0)}", "(1.0 - smoothstep(0.2, 0.6, abs(x)))"),
    ]), crest(WHITE, frost, "shards", accent_color=ice))

    add("iceTick", "disc", disc_family([
        under_disc("0.75", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.4"),
        layer(frost, f"(1.0 - smoothstep(0.92, 1.0, (abs(p.x) + abs(p.y)) / lerp(0.05, 0.42, saturate(t / 0.2)))) * {E(0.0, 0.05, 0.55, 0.85)} * 0.75"),
        layer(WHITE, f"(1.0 - smoothstep(0.02, 0.05, abs((abs(p.x) + abs(p.y)) - lerp(0.05, 0.42, saturate(t / 0.2))))) * {E(0.0, 0.05, 0.45, 0.7)}"),
        layer(ice, f"(1.0 - smoothstep(0.01, 0.03, min(abs(p.x), abs(p.y)))) * step(abs(p.x) + abs(p.y), lerp(0.05, 0.42, saturate(t / 0.2))) * {E(0.0, 0.05, 0.5, 0.8)}"),
        ring(f"lerp(0.2, 0.75, {T_K})", "0.05", ice, f"{E(0.15, 0.25, 0.55, 0.8)}", teeth=8),
        spokes(8, f"lerp(0.3, 0.65, {T_K})", f"lerp(0.45, 0.95, {T_K})", "0.06", frost, f"{E(0.2, 0.28, 0.6, 0.85)}", seed=0.0),
        blotch("7.0", "0.74", ice, f"{E(0.4, 0.5, 0.85, 1.0)}", mask="step(r, 0.9)"),
    ]), crest(WHITE, frost, "shards", accent_color=ice))

    ember, flame, flamel, ash = lin(255, 140, 58), lin(255, 104, 38), lin(255, 204, 120), lin(70, 62, 58)
    add("emberPuff", "lane", lane_family([
        under_lane("0.75", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.45"),
        lane_blotch("3.0", "0.45", flame, f"{E(0.02, 0.1, 0.4, 0.7)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.06, {T_K}, s)) * (1.0 - smoothstep(0.25, 0.65, abs(x)))", drift="float2(0.0, -t * 6.0)", stretch="float2(2.2, 0.9)", soft="0.35"),
        lane_blotch("4.5", "0.55", flamel, f"{E(0.02, 0.08, 0.3, 0.5)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.06, {T_K}, s)) * (1.0 - smoothstep(0.1, 0.4, abs(x)))", drift="float2(2.0, -t * 8.0)", stretch="float2(2.2, 0.9)", soft="0.35"),
        front(T_K, "0.07", flamel, f"{E(0.02, 0.06, 0.3, 0.45)}"),
        lane_blotch("10.0", "0.8", ember, f"{E(0.3, 0.4, 0.85, 1.0)}", "1.0", drift="float2(0.0, -t * 2.0)"),
        lane_blotch("2.5", "0.55", ash, f"{E(0.4, 0.6, 0.85, 1.0)} * 0.35", "(1.0 - smoothstep(0.3, 0.7, abs(x)))"),
    ]), crest(flamel, ember, "ember", accent_color=ember))

    emberd = lin(214, 108, 60)
    add("emberRing", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.1, 0.65, 1.0)} * 0.45"),
        core("0.05", flamel, f"{E(0.0, 0.03, 0.1, 0.25)}"),
        ring(T_K, "lerp(0.18, 0.05, t)", emberd, f"{E(0.0, 0.05, 0.5, 0.75)}", teeth=12, phase="t * 3.0"),
        ring(T_K, "0.03", flamel, f"{E(0.02, 0.06, 0.4, 0.55)}"),
        blotch("9.0", "0.76", ember, f"{E(0.25, 0.35, 0.8, 1.0)}", mask=f"step(r, {T_K}) * step(r, 1.0)", drift="float2(t * 0.5, -t)"),
        blotch("3.5", "0.5", ash, f"{E(0.45, 0.6, 0.85, 1.0)} * 0.42", mask="step(r, 0.95)"),
        ridges(T_K, "0.1", 3, emberd, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.5"),
    ]), crest(flamel, emberd, "ember", accent_color=ember))

    toxic, toxicd, lightc = lin(150, 232, 86), lin(92, 128, 70), lin(222, 246, 255)
    add("greenJet", "lane", lane_family([
        under_lane("0.5", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.45"),
        lane_blotch("3.5", "0.4", toxicd, f"{E(0.05, 0.15, 0.6, 1.0)} * 0.42", f"step(s, {T_K}) * (1.0 - smoothstep(0.25, 0.6, abs(x)))", drift="float2(0.0, -t * 5.0)"),
        centerline("0.28", toxic, f"{E(0.02, 0.06, 0.4, 0.6)} * 0.8", "0.0", T_K, wob="0.04 * sin(s * 20.0 - t * 30.0)"),
        centerline("0.08", lightc, f"{E(0.02, 0.06, 0.35, 0.5)}", "0.0", T_K),
        front(T_K, "0.06", WHITE, f"{E(0.02, 0.06, 0.35, 0.45)}"),
        lane_blotch("7.0", "0.66", toxic, f"{E(0.3, 0.45, 0.85, 1.0)} * 0.7", "(1.0 - smoothstep(0.3, 0.7, abs(x)))", drift="float2(0.0, t * 1.5)"),
    ]), crest(lightc, toxic, "smoke", accent_color=toxicd))

    vapor = lin(176, 196, 156)
    add("vaporBurst", "disc", disc_family([
        under_disc("0.95", f"{E(0.0, 0.1, 0.7, 1.0)} * 0.4"),
        core("0.04", WHITE, f"{E(0.0, 0.02, 0.08, 0.2)}"),
        blotch("3.0", "0.38", toxicd, f"{E(0.02, 0.12, 0.7, 1.0)} * 0.42", mask=f"step(r, lerp(0.3, 0.95, {T_K}))", drift="float2(t * 0.8, t * 0.5)"),
        blotch("4.5", "0.52", vapor, f"{E(0.02, 0.1, 0.6, 1.0)} * 0.42", mask=f"step(r, lerp(0.25, 0.9, {T_K}))", drift="float2(-t, t * 0.7)"),
        ring(f"lerp(0.1, 0.95, {T_K})", "0.06", lin(220, 240, 200), f"{E(0.0, 0.05, 0.35, 0.55)}", teeth=9),
        ridges(f"lerp(0.2, 0.95, {T_K})", "0.12", 3, vapor, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.4"),
    ]), crest(lin(230, 250, 220), vapor, "smoke", accent_color=toxicd))

    cyan, volt = lin(120, 232, 255), lin(255, 242, 150)
    add("sparkTrail", "lane", lane_family([
        under_lane("0.6", f"{E(0.0, 0.1, 0.55, 0.9)} * 0.45"),
        zig("0.06", cyan, f"{E(0.02, 0.05, 0.45, 0.7)}", "1.0", "0.0", T_K),
        zig("0.025", WHITE, f"{E(0.02, 0.05, 0.4, 0.6)}", "1.0", "0.0", T_K),
        zig("0.03", volt, f"{E(0.02, 0.05, 0.4, 0.6)} * 0.9", "4.7", "0.0", T_K, amp="0.55"),
        lane_sparks(T_K, 12, volt, f"{E(0.05, 0.1, 0.45, 0.6)}"),
        lane_ridges(T_K, "0.12", 3, cyan, f"{E(0.25, 0.35, 0.7, 0.95)} * 0.5"),
        lane_blotch("9.0", "0.8", cyan, f"{E(0.35, 0.45, 0.85, 1.0)}", "1.0"),
    ]), crest(WHITE, cyan, "bolt", accent_color=volt))

    add("boltDown", "disc", disc_family([
        under_disc("0.8", f"{E(0.0, 0.05, 0.5, 0.9)} * 0.5"),
        core("0.06", WHITE, f"{E(0.0, 0.02, 0.12, 0.3)}"),
        star(10, "lerp(0.5, 0.95, saturate(t / 0.3))", volt, f"{E(0.0, 0.03, 0.25, 0.45)}"),
        spokes(9, "0.08", f"lerp(0.4, 0.95, saturate(t / 0.15))", "0.04", WHITE, f"{E(0.0, 0.03, 0.2, 0.35)}", seed=0.9),
        ring(f"lerp(0.1, 0.75, {T_K})", "0.05", volt, f"{E(0.05, 0.1, 0.45, 0.7)}", teeth=11),
        ring(f"lerp(0.1, 0.55, {T_K})", "0.03", cyan, f"{E(0.1, 0.15, 0.5, 0.75)} * 0.8"),
        layer(lin(90, 70, 40), f"(1.0 - smoothstep(0.1, 0.35, r)) * {E(0.2, 0.35, 0.8, 1.0)} * 0.55"),
        blotch("10.0", "0.78", volt, f"{E(0.35, 0.45, 0.85, 1.0)}", mask="step(r, 0.8)"),
    ]), crest(WHITE, volt, "bolt", accent_color=cyan))

    add("lightTrace", "lane", lane_family([
        under_lane("0.35", f"{E(0.0, 0.1, 0.5, 0.9)} * 0.4"),
        centerline("0.05", lightc, f"{E(0.02, 0.05, 0.35, 0.6)} * 0.55", "0.0", T_K),
        layer(WHITE, f"(1.0 - smoothstep(0.02, 0.09, abs(x))) * smoothstep({T_K} - 0.25, {T_K}, s) * step(s, {T_K}) * {E(0.0, 0.04, 0.35, 0.45)}"),
        core("0.015", WHITE, f"{E(0.02, 0.05, 0.38, 0.45)}", center=f"float2(0.0, 1.0 - 2.0 * {T_K})"),
        lane_ridges(T_K, "0.15", 3, lightc, f"{E(0.3, 0.4, 0.7, 0.95)} * 0.4"),
        lane_sparks(T_K, 6, lightc, f"{E(0.1, 0.15, 0.4, 0.5)}", spread="0.4"),
    ]), crest(WHITE, lightc, "shards"))

    violet, violetl = lin(192, 152, 255), lin(232, 216, 255)

    def band(inner):
        return disc_family([
            layer(DARK, f"{band_mask(inner)} * {E(0.0, 0.1, 0.65, 1.0)} * 0.4"),
            fill("1.0", violet, f"{E(0.0, 0.05, 0.12, 0.3)} * 0.45", soft="0.98", inner=inner),
            ring(f"lerp({inner} + 0.03, 0.97, {T_K})", f"lerp(0.16, 0.06, t)", violet, f"{E(0.0, 0.05, 0.5, 0.75)} * {band_mask(inner)}", teeth=16, phase="t * 5.0"),
            ring(f"lerp({inner} + 0.03, 0.97, {T_K})", "0.025", WHITE, f"{E(0.02, 0.06, 0.4, 0.6)} * {band_mask(inner)}"),
            ring(f"{inner} + 0.03", "0.025", violetl, f"{E(0.0, 0.05, 0.6, 0.9)}"),
            ring("0.97", "0.025", violetl, f"{E(0.0, 0.05, 0.6, 0.9)}"),
            ridges(f"lerp({inner}, 0.97, {T_K})", "0.07", 3, violet, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.5 * {band_mask(inner)}"),
            blotch("10.0", "0.78", violetl, f"{E(0.3, 0.4, 0.85, 1.0)}", mask=band_mask(inner)),
        ])

    add("bandPulse", "ring", band("0.40"), crest(WHITE, violet, "rings", accent_color=violetl),
        variants={"R38": band("0.375"), "R46": band("0.46")})

    gold = lin(255, 214, 118)
    add("sealSurge", "lane", lane_family([
        under_lane("0.75", f"{E(0.0, 0.1, 0.6, 1.0)} * 0.45"),
        wake(f"lerp(0.12, 0.85, {T_K})", "0.25", gold, f"{E(0.02, 0.1, 0.45, 0.75)} * 0.5", span="0.65"),
        plate(f"lerp(0.12, 0.85, {T_K})", "0.11", "0.62", gold, f"{E(0.0, 0.05, 0.45, 0.65)}", glow=0.4),
        plate(f"lerp(0.12, 0.85, {T_K})", "0.06", "0.35", WHITE, f"{E(0.0, 0.05, 0.3, 0.45)} * 0.8"),
        lane_ridges(f"lerp(0.12, 0.85, {T_K})", "0.1", 4, gold, f"{E(0.15, 0.25, 0.7, 0.95)} * 0.55"),
        lane_sparks("0.86", 10, WHITE, f"{E(0.35, 0.4, 0.6, 0.75)}"),
        lane_blotch("5.0", "0.62", lin(196, 165, 118), f"{E(0.4, 0.55, 0.85, 1.0)} * 0.55", "smoothstep(0.7, 0.8, s)"),
    ]), crest(WHITE, gold, "rings"))

    add("sealStamp", "disc", disc_family([
        under_disc("0.95", f"{E(0.0, 0.08, 0.65, 1.0)} * 0.5"),
        layer(gold, f"(1.0 - smoothstep(0.62, 0.68, max(abs(p.x), abs(p.y)))) * (0.4 + 0.6 * smoothstep(0.5, 0.65, max(abs(p.x), abs(p.y)))) * {E(0.0, 0.03, 0.4, 0.7)}"),
        layer(WHITE, f"(1.0 - smoothstep(0.01, 0.03, abs(max(abs(p.x), abs(p.y)) - 0.4))) * {E(0.0, 0.03, 0.3, 0.5)}"),
        core("0.04", WHITE, f"{E(0.0, 0.02, 0.08, 0.2)}"),
        ring(f"lerp(0.4, 0.98, {T_K})", "0.06", gold, f"{E(0.05, 0.1, 0.45, 0.7)}", teeth=8),
        spokes(8, f"lerp(0.5, 0.75, {T_K})", f"lerp(0.65, 0.98, {T_K})", "0.05", WHITE, f"{E(0.05, 0.1, 0.4, 0.6)}", seed=0.0),
        blotch("5.0", "0.62", lin(196, 165, 118), f"{E(0.3, 0.45, 0.85, 1.0)} * 0.55", mask="smoothstep(0.55, 0.75, r) * step(r, 1.0)"),
    ]), crest(WHITE, gold, "dust", accent_color=lin(196, 165, 118)))

    amber = lin(255, 178, 66)
    add("gaugeBeam", "lane", lane_family([
        under_lane("0.6", f"{E(0.0, 0.08, 0.5, 0.9)} * 0.45"),
        centerline("0.3", amber, f"{E(0.0, 0.04, 0.35, 0.55)} * 0.75", "0.0", f"lerp(0.05, 0.9, saturate(t / 0.15))"),
        centerline("0.08", WHITE, f"{E(0.0, 0.04, 0.3, 0.45)}", "0.0", f"lerp(0.05, 0.9, saturate(t / 0.15))"),
        layer(amber, f"(1.0 - smoothstep(0.02, 0.06, abs(abs(x) - 0.42))) * step(s, lerp(0.05, 0.9, saturate(t / 0.15))) * {E(0.05, 0.1, 0.4, 0.6)} * 0.7"),
        ring_lane("0.88", f"lerp(0.05, 0.55, saturate((t - 0.12) / 0.4))", "0.05", amber, f"{E(0.12, 0.18, 0.5, 0.75)}"),
        core("0.025", WHITE, f"{E(0.1, 0.15, 0.22, 0.4)}", center="float2(0.0, -0.76)"),
        lane_sparks("0.88", 12, lin(255, 230, 170), f"{E(0.12, 0.16, 0.4, 0.55)}"),
        lane_ridges(f"lerp(0.05, 0.9, saturate(t / 0.15))", "0.12", 4, amber, f"{E(0.3, 0.4, 0.75, 1.0)} * 0.5"),
    ]), crest(WHITE, amber, "sparks"))

    add("shockRing", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.08, 0.55, 0.95)} * 0.45"),
        core("0.06", WHITE, f"{E(0.0, 0.02, 0.1, 0.25)}"),
        star(8, "lerp(0.3, 0.8, saturate(t / 0.25))", WHITE, f"{E(0.0, 0.03, 0.2, 0.35)} * 0.9"),
        ring(T_K, "lerp(0.2, 0.05, t)", lin(226, 229, 238), f"{E(0.0, 0.04, 0.45, 0.7)}", teeth=12, phase="0.4"),
        ring(T_K, "0.03", WHITE, f"{E(0.02, 0.05, 0.4, 0.55)}"),
        ring(f"lerp(0.05, 0.98, saturate((t - 0.1) / 0.4))", "0.05", lin(206, 214, 232), f"{E(0.1, 0.15, 0.5, 0.75)} * 0.7"),
        spokes(16, f"lerp(0.1, 0.7, {T_K})", f"lerp(0.3, 0.98, {T_K})", "0.03", WHITE, f"{E(0.05, 0.1, 0.4, 0.6)}"),
        ridges(T_K, "0.09", 3, lin(226, 229, 238), f"{E(0.3, 0.4, 0.8, 1.0)} * 0.5"),
        blotch("5.0", "0.62", lin(196, 165, 118), f"{E(0.35, 0.5, 0.85, 1.0)} * 0.5", mask="smoothstep(0.6, 0.85, r) * step(r, 1.0)"),
    ]), crest(WHITE, lin(226, 229, 238), "rings"))

    signal = lin(255, 226, 120)
    add("signalBeam", "lane", lane_family([
        under_lane("0.5", f"{E(0.0, 0.08, 0.55, 0.9)} * 0.45"),
        centerline("0.22", signal, f"{E(0.0, 0.04, 0.45, 0.65)} * 0.7", "0.0", "1.0"),
        layer(WHITE, f"(1.0 - smoothstep(0.03, 0.1, abs(x))) * (1.0 - smoothstep(0.08, 0.2, abs(frac(s * 3.0 - t * 6.0) - 0.5))) * {E(0.0, 0.04, 0.45, 0.6)}"),
        layer(signal, f"(1.0 - smoothstep(0.015, 0.04, abs(abs(x) - 0.35))) * {E(0.04, 0.08, 0.45, 0.65)} * 0.7"),
        lane_ridges("0.98", "0.14", 6, signal, f"{E(0.35, 0.45, 0.75, 1.0)} * 0.45"),
        lane_sparks("0.95", 8, WHITE, f"{E(0.3, 0.35, 0.5, 0.65)}", spread="0.5"),
    ]), crest(WHITE, signal, "rings"))

    warm = lin(255, 244, 214)
    add("lampFlash", "lane", lane_family([
        under_lane("0.95", f"{E(0.0, 0.05, 0.4, 0.8)} * 0.35"),
        layer(warm, f"(1.0 - smoothstep(lerp(0.45, 0.9, s) * 0.8, lerp(0.45, 0.9, s), abs(x))) * {E(0.0, 0.02, 0.12, 0.35)} * 0.75"),
        layer(WHITE, f"(1.0 - smoothstep(0.05, 0.25, abs(x))) * {E(0.0, 0.02, 0.08, 0.2)}"),
        layer(warm, f"(1.0 - smoothstep(0.01, 0.03, abs(abs(x) - lerp(0.45, 0.9, s) * 0.95))) * {E(0.02, 0.05, 0.35, 0.6)}"),
        lane_ridges(f"lerp(0.2, 1.0, saturate(t / 0.3))", "0.15", 4, warm, f"{E(0.15, 0.25, 0.6, 0.9)} * 0.45"),
        lane_blotch("8.0", "0.76", warm, f"{E(0.2, 0.3, 0.75, 1.0)}", "1.0"),
    ]), crest(WHITE, warm, "rings"))

    brass = lin(230, 188, 98)
    add("brassRipple", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.08, 0.6, 1.0)} * 0.4"),
        core("0.05", WHITE, f"{E(0.0, 0.02, 0.1, 0.25)}"),
        ring(T_K, "lerp(0.16, 0.05, t)", brass, f"{E(0.0, 0.04, 0.45, 0.7)}", teeth=10),
        ring(T_K, "0.025", WHITE, f"{E(0.02, 0.05, 0.4, 0.55)}"),
        ring(f"lerp(0.05, 0.98, saturate((t - 0.12) / 0.4))", "0.1", brass, f"{E(0.12, 0.18, 0.55, 0.8)} * 0.7"),
        ring(f"lerp(0.05, 0.98, saturate((t - 0.12) / 0.4))", "0.02", WHITE, f"{E(0.12, 0.18, 0.5, 0.7)} * 0.7"),
        ridges(T_K, "0.08", 4, brass, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.45"),
        spokes(10, f"lerp(0.1, 0.6, {T_K})", f"lerp(0.3, 0.95, {T_K})", "0.03", lin(255, 236, 190), f"{E(0.05, 0.1, 0.4, 0.55)}"),
    ]), crest(WHITE, brass, "rings"))

    add("amberCore", "lane", lane_family([
        under_lane("0.45", f"{E(0.0, 0.08, 0.5, 0.9)} * 0.45"),
        centerline("0.16", amber, f"{E(0.0, 0.04, 0.45, 0.65)} * 0.8", "0.0", T_K),
        centerline("0.05", WHITE, f"{E(0.0, 0.04, 0.4, 0.55)}", "0.0", T_K),
        core("0.02", WHITE, f"{E(0.02, 0.05, 0.36, 0.45)}", center=f"float2(0.0, 1.0 - 2.0 * {T_K})"),
        layer(amber, f"(1.0 - smoothstep(0.015, 0.05, abs(abs(x) - 0.5 - 0.05 * sin(s * 30.0 - t * 20.0)))) * step(s, {T_K}) * {E(0.05, 0.1, 0.45, 0.7)} * 0.6"),
        lane_ridges(T_K, "0.1", 4, amber, f"{E(0.3, 0.4, 0.75, 1.0)} * 0.45"),
        lane_sparks(T_K, 8, lin(255, 230, 170), f"{E(0.1, 0.15, 0.4, 0.5)}", spread="0.5"),
    ]), crest(WHITE, amber, "sparks"))

    add("sandEruption", "lane", lane_family([
        under_lane("0.85", f"{E(0.0, 0.05, 0.6, 1.0)} * 0.45"),
        core("0.08", lin(255, 240, 200), f"{E(0.0, 0.02, 0.08, 0.2)}"),
        lane_blotch("2.5", "0.45", sandd, f"{E(0.0, 0.08, 0.65, 1.0)} * 0.4", "(1.0 - smoothstep(0.3, 0.75, abs(x)))", drift="float2(t * 0.5, -t * 2.0)", soft="0.4"),
        lane_blotch("4.0", "0.55", sand, f"{E(0.0, 0.06, 0.55, 0.9)} * 0.42", "(1.0 - smoothstep(0.25, 0.65, abs(x)))", drift="float2(1.7, -t * 3.0)", soft="0.35"),
        layer(lin(255, 236, 190), f"(1.0 - smoothstep(0.02, 0.06, abs(r - lerp(0.1, 0.9, saturate(t / 0.35))))) * {E(0.0, 0.03, 0.3, 0.5)} * {ACROSS}"),
        lane_sparks("0.5", 12, lin(255, 236, 190), f"{E(0.02, 0.06, 0.35, 0.5)}"),
        lane_blotch("9.0", "0.78", sandd, f"{E(0.4, 0.5, 0.85, 1.0)}", "1.0"),
    ]), crest(lin(255, 240, 200), sand, "dust", accent_color=sandd))

    add("whitePulse", "lane", lane_family([
        under_lane("0.75", f"{E(0.0, 0.08, 0.45, 0.85)} * 0.4"),
        layer(lin(226, 236, 255), f"(1.0 - smoothstep(0.55, 0.75, abs(x))) * smoothstep({T_K} - 0.3, {T_K}, s) * step(s, {T_K}) * {E(0.0, 0.03, 0.3, 0.45)} * 0.8"),
        front(T_K, "0.05", WHITE, f"{E(0.0, 0.03, 0.3, 0.42)}"),
        layer(lin(30, 40, 70), f"(1.0 - smoothstep(0.015, 0.04, abs(abs(x) - 0.8))) * {E(0.0, 0.05, 0.6, 0.9)} * 0.5"),
        lane_ridges(T_K, "0.12", 4, lin(226, 236, 255), f"{E(0.2, 0.3, 0.65, 0.95)} * 0.5"),
        lane_blotch("8.0", "0.78", WHITE, f"{E(0.3, 0.4, 0.8, 1.0)}", "1.0"),
    ]), crest(WHITE, lin(226, 236, 255), "rings"))

    paleb = lin(190, 220, 255)
    add("orbitStrike", "lane", lane_family([
        under_lane("0.85", f"{E(0.0, 0.08, 0.5, 0.9)} * 0.45"),
        layer(paleb, f"(1.0 - smoothstep(0.03, 0.08, abs(abs(x) - 0.45))) * step(s, {T_K}) * {E(0.0, 0.04, 0.4, 0.6)}"),
        layer(WHITE, f"(1.0 - smoothstep(0.01, 0.03, abs(abs(x) - 0.45))) * step(s, {T_K}) * {E(0.0, 0.04, 0.35, 0.5)}"),
        layer(paleb, f"(1.0 - smoothstep(0.02, 0.06, abs(length(float2(x * 0.5, (s - {T_K}) * 3.0)) - 0.25))) * {E(0.0, 0.04, 0.38, 0.5)}"),
        layer(paleb, f"(1.0 - smoothstep(0.5, 0.8, abs(x))) * smoothstep({T_K} - 0.2, {T_K}, s) * step(s, {T_K}) * {E(0.0, 0.04, 0.3, 0.45)} * 0.5"),
        lane_ridges(T_K, "0.13", 4, paleb, f"{E(0.25, 0.35, 0.7, 1.0)} * 0.5"),
        lane_sparks(T_K, 10, WHITE, f"{E(0.1, 0.15, 0.4, 0.5)}"),
    ]), crest(WHITE, paleb, "rings"))

    add("orbitCollapse", "disc", disc_family([
        under_disc("0.9", f"{E(0.0, 0.05, 0.55, 0.95)} * 0.45"),
        ring("lerp(0.95, 0.12, saturate(t / 0.18))", "0.05", paleb, f"{E(0.0, 0.03, 0.15, 0.22)}"),
        ring("lerp(0.8, 0.1, saturate(t / 0.18))", "0.04", WHITE, f"{E(0.0, 0.03, 0.15, 0.22)}"),
        core("0.05", WHITE, f"{E(0.15, 0.2, 0.28, 0.45)}"),
        star(12, "lerp(0.3, 0.75, saturate((t - 0.18) / 0.25))", paleb, f"{E(0.18, 0.22, 0.35, 0.55)}"),
        ring("lerp(0.1, 0.7, saturate((t - 0.2) / 0.35))", "0.05", paleb, f"{E(0.2, 0.25, 0.55, 0.8)}", teeth=10),
        ridges("lerp(0.2, 0.7, saturate((t - 0.2) / 0.35))", "0.08", 3, paleb, f"{E(0.35, 0.45, 0.8, 1.0)} * 0.5"),
        blotch("8.0", "0.76", WHITE, f"{E(0.4, 0.5, 0.85, 1.0)}", mask="step(r, 0.75)"),
    ]), crest(WHITE, paleb, "rings"))

    add("flameSeam", "lane", lane_family([
        under_lane("0.7", f"{E(0.0, 0.08, 0.65, 1.0)} * 0.5"),
        lane_blotch("3.0", "0.45", flame, f"{E(0.02, 0.1, 0.6, 0.9)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.06, {T_K}, s)) * (1.0 - smoothstep(0.2, 0.5, abs(x)))", drift="float2(0.0, -t * 7.0)", stretch="float2(2.2, 0.9)", soft="0.35"),
        lane_blotch("4.5", "0.55", flamel, f"{E(0.02, 0.08, 0.5, 0.75)} * 0.42", f"(1.0 - smoothstep({T_K} - 0.06, {T_K}, s)) * (1.0 - smoothstep(0.08, 0.28, abs(x)))", drift="float2(3.0, -t * 9.0)", stretch="float2(2.2, 0.9)", soft="0.35"),
        centerline("0.05", lin(255, 240, 200), f"{E(0.02, 0.05, 0.45, 0.6)}", "0.0", T_K),
        front(T_K, "0.06", flamel, f"{E(0.02, 0.05, 0.35, 0.45)}"),
        lane_blotch("10.0", "0.8", ember, f"{E(0.3, 0.4, 0.85, 1.0)}", "1.0", drift="float2(0.0, -t * 2.0)"),
        lane_blotch("3.0", "0.55", ash, f"{E(0.5, 0.65, 0.9, 1.0)} * 0.42", "(1.0 - smoothstep(0.3, 0.6, abs(x)))"),
    ]), crest(flamel, flame, "ember", accent_color=ember))

    orange = lin(255, 152, 72)
    add("pressureFront", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.08, 0.6, 1.0)} * 0.45"),
        core("0.08", flamel, f"{E(0.0, 0.02, 0.12, 0.3)}"),
        fill(T_K, orange, f"{E(0.0, 0.05, 0.3, 0.55)} * 0.35", soft="0.6"),
        ring(T_K, "lerp(0.3, 0.08, t)", orange, f"{E(0.0, 0.04, 0.5, 0.75)}", teeth=14, phase="t * 2.0"),
        ring(T_K, "0.03", flamel, f"{E(0.02, 0.05, 0.4, 0.55)}"),
        ridges(T_K, "0.1", 4, orange, f"{E(0.25, 0.35, 0.75, 1.0)} * 0.5"),
        blotch("3.5", "0.5", ash, f"{E(0.4, 0.6, 0.85, 1.0)} * 0.42", mask=f"step(r, {T_K})"),
        blotch("9.0", "0.8", ember, f"{E(0.3, 0.4, 0.85, 1.0)}", mask="step(r, 1.0)"),
    ]), crest(flamel, orange, "ember", accent_color=ember))

    slag = lin(255, 118, 46)
    add("slagDrop", "disc", disc_family([
        under_disc("0.85", f"{E(0.0, 0.05, 0.7, 1.0)} * 0.5"),
        core("0.06", lin(255, 230, 170), f"{E(0.0, 0.02, 0.12, 0.35)}"),
        layer(slag, f"(1.0 - smoothstep(0.12, 0.2, r)) * {E(0.0, 0.03, 0.5, 0.9)}"),
        layer(ash, f"(1.0 - smoothstep(0.1, 0.22, r)) * {E(0.4, 0.7, 0.9, 1.0)} * 0.8"),
        star(9, "lerp(0.3, 0.8, saturate(t / 0.3))", slag, f"{E(0.0, 0.03, 0.25, 0.45)}"),
        ring(f"lerp(0.1, 0.75, {T_K})", "0.06", slag, f"{E(0.02, 0.06, 0.45, 0.7)}", teeth=9),
        blotch("9.0", "0.76", ember, f"{E(0.2, 0.3, 0.85, 1.0)}", mask="step(r, 0.8)", drift="float2(t, 0.0)"),
        blotch("4.0", "0.55", lin(120, 100, 76), f"{E(0.3, 0.45, 0.85, 1.0)} * 0.55", mask="smoothstep(0.3, 0.55, r) * step(r, 0.9)"),
    ]), crest(lin(255, 230, 170), slag, "ember", accent_color=ember))

    dark = lin(42, 38, 50)
    add("spikeCrown", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.08, 0.6, 1.0)} * 0.45"),
        fill(f"lerp(0.2, 0.75, {T_K})", toxic, f"{E(0.0, 0.05, 0.4, 0.65)} * 0.4", soft="0.5"),
        ring(f"lerp(0.2, 0.78, {T_K})", "0.06", toxic, f"{E(0.0, 0.05, 0.45, 0.7)}", teeth=12),
        spokes(12, "0.62", f"lerp(0.64, 0.92, saturate((t - 0.05) / 0.12))", "0.09", dark, f"{E(0.04, 0.08, 0.45, 0.7)}", seed=0.0),
        spokes(12, "0.62", f"lerp(0.64, 0.86, saturate((t - 0.05) / 0.12))", "0.025", lin(170, 255, 120), f"{E(0.05, 0.09, 0.35, 0.55)}", seed=0.0),
        blotch("3.5", "0.48", toxicd, f"{E(0.25, 0.4, 0.85, 1.0)} * 0.42", mask="step(r, 0.9)", drift="float2(t, t)"),
        ridges(f"lerp(0.2, 0.78, {T_K})", "0.09", 3, toxic, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.45"),
    ]), crest(lin(200, 255, 160), toxic, "shards", accent_color=dark))

    add("cloudSettle", "disc", disc_family([
        under_disc("1.0", f"{E(0.0, 0.1, 0.7, 1.0)} * 0.45"),
        blotch("2.5", "0.32", toxicd, f"{E(0.0, 0.12, 0.7, 1.0)} * 0.42", mask=f"step(r, lerp(0.4, 1.0, {T_K}))", drift="float2(t * 0.6, -t * 0.4)"),
        blotch("4.0", "0.5", toxic, f"{E(0.0, 0.1, 0.55, 0.9)} * 0.42", mask=f"step(r, lerp(0.3, 0.95, {T_K}))", drift="float2(-t * 0.8, t * 0.5)"),
        ring(f"lerp(0.3, 0.97, {T_K})", "0.08", lin(190, 250, 140), f"{E(0.0, 0.05, 0.4, 0.65)}", teeth=10),
        ridges(f"lerp(0.3, 0.97, {T_K})", "0.1", 3, toxic, f"{E(0.3, 0.4, 0.85, 1.0)} * 0.45"),
        blotch("8.0", "0.74", lin(190, 250, 140), f"{E(0.3, 0.45, 0.9, 1.0)}", mask="step(r, 1.0)", drift="float2(0.0, -t)"),
    ]), crest(lin(200, 255, 160), toxic, "smoke", accent_color=toxicd))

    redgold = lin(255, 124, 84)
    add("sparkBeam", "lane", lane_family([
        under_lane("0.5", f"{E(0.0, 0.08, 0.5, 0.9)} * 0.45"),
        zig("0.07", gold, f"{E(0.0, 0.04, 0.4, 0.6)}", "2.0", f"{T_K} - 0.3", T_K, amp="0.3"),
        zig("0.025", WHITE, f"{E(0.0, 0.04, 0.35, 0.5)}", "2.0", f"{T_K} - 0.3", T_K, amp="0.3"),
        centerline("0.04", redgold, f"{E(0.0, 0.04, 0.4, 0.6)} * 0.6", "0.0", T_K),
        core("0.02", WHITE, f"{E(0.02, 0.05, 0.36, 0.45)}", center=f"float2(0.0, 1.0 - 2.0 * {T_K})"),
        lane_sparks(T_K, 12, gold, f"{E(0.1, 0.15, 0.45, 0.6)}"),
        lane_ridges(T_K, "0.12", 3, redgold, f"{E(0.3, 0.4, 0.75, 1.0)} * 0.45"),
    ]), crest(WHITE, gold, "bolt", accent_color=redgold))

    add("crownDischarge", "disc", disc_family([
        layer(DARK, f"smoothstep(0.26, 0.32, r) * step(r, 1.0) * {E(0.0, 0.08, 0.55, 0.95)} * 0.45"),
        spokes(10, "0.3", f"lerp(0.35, 0.97, saturate(t / 0.18))", "0.05", volt, f"{E(0.0, 0.03, 0.3, 0.5)}", seed=0.0, rmin="0.3"),
        spokes(10, "0.3", f"lerp(0.35, 0.97, saturate(t / 0.18))", "0.018", WHITE, f"{E(0.0, 0.03, 0.25, 0.4)}", seed=0.0, rmin="0.3"),
        ring(f"lerp(0.3, 0.97, {T_K})", "lerp(0.14, 0.04, t)", volt, f"{E(0.0, 0.04, 0.45, 0.7)}", teeth=10),
        ring(f"lerp(0.3, 0.97, {T_K})", "0.025", WHITE, f"{E(0.02, 0.05, 0.4, 0.55)}"),
        ring("0.3", "0.025", volt, f"{E(0.0, 0.04, 0.3, 0.5)} * 0.8"),
        ridges(f"lerp(0.3, 0.97, {T_K})", "0.09", 3, volt, f"{E(0.3, 0.4, 0.8, 1.0)} * 0.45 * step(0.3, r)"),
        blotch("10.0", "0.78", cyan, f"{E(0.3, 0.4, 0.85, 1.0)}", mask="smoothstep(0.3, 0.35, r) * step(r, 1.0)"),
    ]), crest(WHITE, volt, "bolt", accent_color=cyan))

    steel = lin(204, 208, 218)
    add("pressSlam", "lane", lane_family([
        under_lane("0.95", f"{E(0.0, 0.03, 0.5, 0.9)} * 0.5"),
        layer(steel, f"(1.0 - smoothstep(0.85, 0.95, abs(x))) * {E(0.0, 0.02, 0.1, 0.3)} * 0.65"),
        layer(WHITE, f"(1.0 - smoothstep(0.015, 0.04, abs(abs(x) - 0.9))) * {E(0.0, 0.02, 0.2, 0.45)}"),
        lane_ridges("1.0", "0.1", 10, steel, f"{E(0.05, 0.12, 0.45, 0.8)} * 0.5"),
        lane_blotch("4.0", "0.5", lin(168, 146, 114), f"{E(0.05, 0.2, 0.75, 1.0)} * 0.75", "1.0", drift="float2(t, 0.0)"),
        lane_sparks("0.5", 14, WHITE, f"{E(0.02, 0.05, 0.3, 0.45)}"),
    ]), crest(WHITE, steel, "dust", accent_color=lin(168, 146, 114)))

    mark = lin(236, 236, 255)
    add("markerFall", "disc", disc_family([
        under_disc("0.9", f"{E(0.0, 0.05, 0.75, 1.0)} * 0.5"),
        core("0.05", WHITE, f"{E(0.0, 0.02, 0.1, 0.25)}"),
        layer(mark, f"(1.0 - smoothstep(0.92, 1.0, max(abs(p.x), abs(p.y)) / 0.18)) * {E(0.0, 0.02, 0.2, 0.4)}"),
        star(8, "lerp(0.3, 0.75, saturate(t / 0.25))", mark, f"{E(0.0, 0.03, 0.2, 0.4)}"),
        ring(f"lerp(0.1, 0.95, {T_K})", "0.05", WHITE, f"{E(0.0, 0.04, 0.35, 0.55)}", teeth=8),
        ring("0.55", "0.08", f"lerp({slag}, {ash}, saturate((t - 0.1) / 0.9))", f"{E(0.05, 0.12, 0.6, 1.0)} * 0.85"),
        blotch("5.0", "0.6", lin(168, 146, 114), f"{E(0.2, 0.35, 0.85, 1.0)} * 0.55", mask="smoothstep(0.3, 0.6, r) * step(r, 0.95)"),
    ]), crest(WHITE, mark, "dust", accent_color=lin(168, 146, 114)))

    return F


def ring_lane(center_s, radius, width, color, alpha):
    """A contact ring centred on the lane axis at section position center_s (lane coordinates)."""
    body = f"float d = abs(length(float2(x, (s - {center_s}) * 2.0)) - ({radius})); float m = (1.0 - smoothstep(({width}) * 0.3, ({width}), d)) * {ACROSS} * step(s, 1.0);"
    return layer(color, f"m * ({alpha})", body)


def spokes_lane_shards(frost, ice):
    body = f"""
float m = 0.0;
for (int i = 0; i < 6; ++i)
{{
    float cs = (i + 0.7) / 6.5;
    float born = cs * 0.35 + 0.05;
    float grow = saturate((t - born) / 0.08);
    float side = (i % 2 == 0) ? 1.0 : -1.0;
    float2 c = float2(side * 0.18, cs);
    float2 local = float2(x - c.x, (s - c.y) * 3.0);
    float diamond = (abs(local.x) + abs(local.y)) / (0.16 * grow + 0.001);
    m = max(m, (1.0 - smoothstep(0.85, 1.0, diamond)) * grow);
}}
"""
    return layer(ice, f"m * {E(0.05, 0.1, 0.6, 0.9)}", body)


FAMILIES = build()

# Priority order: Yard, Grove/Basin/Array, zones 5–7, zones 8–10 fixtures.
ORDER = [
    "ceramicKnock", "lowArc", "dustTrail", "gaugeBeam", "shockRing",
    "toolArc", "greenRipple", "signalBeam", "lampFlash", "brassRipple",
    "sandWake", "dustRing", "amberCore", "sandEruption",
    "frostLine", "iceTick", "whitePulse", "orbitStrike", "orbitCollapse",
    "emberPuff", "emberRing", "flameSeam", "pressureFront", "slagDrop",
    "greenJet", "vaporBurst", "spikeCrown", "cloudSettle",
    "sparkTrail", "boltDown", "sparkBeam", "crownDischarge",
    "pressSlam", "lightTrace", "bandPulse", "sealSurge", "sealStamp", "markerFall",
]
assert sorted(ORDER) == sorted(FAMILIES), set(ORDER) ^ set(FAMILIES)
