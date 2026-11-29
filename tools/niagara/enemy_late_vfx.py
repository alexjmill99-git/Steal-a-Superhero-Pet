"""Layered Niagara recipes for the World 1 zone 8-10 enemy casts (authored 2026-11-28).

Importable without Unreal. tools/niagara/bake_enemy_late.py authors and captures them in the dedicated
UE 5.8 project D:\\Roblox\\SuperheroPets\\vfx\\unreal\\EnemyLate; pack_enemy_late.py packs the frames.

One Roblox `fx` family per move (Roster zone 8-10 rows). Each family has four Niagara Systems under
/Game/EnemyVFX/Late/<Family>/, one per job, each with several emitters:

  NS_<Family>Source  wind-up at the caster's CastSocket (upright billboard), 1.0 s
                     Under, Gather, Compress, Motes (multi-particle), Core
  NS_<Family>Crest   the travelling head after release (upright billboard), 0.6 s
                     Under, Flash, Lip, Streaks (multi-particle), Ridges, Motes (multi-particle)
  NS_<Family>Ground  the floor print along the locked footprint (camera-facing sprite captured flat), 1.2 s
                     Under, Wake/Body, Front, Sparks (multi-particle), Ridges, Decay
  NS_<Family>Impact  the contact burst planted on each impact point (upright billboard), 1.0 s
                     Under, Flash, Shock, Streaks (multi-particle), Accent, Ridges, Decay

Every emitter is a SimpleSpriteBurst whose Spawn Time / Lifetime are its stage window (Niagara owns the
timing) and whose material draws that layer from the particle's age (Age, 0..1 over the stage) and its
per-particle random (Rnd). Emitters draw in list order: dark under-layer first, hot core last. Frames:
32 per system at the cell centres, 1/240 s simulation steps, 256 px straight alpha.

Coordinates in a stage shader: p = (UV - 0.5) * 2 (x right, y down). Upright looks: y negative is up.
Ground disc/ring: r = 1 at the footprint radius minus the 0.55-stud inset; rings draw only between the
baked inner ratio and 1 so the safe hole stays clear. Ground lane: x -1..1 across the inset width,
s = 0 at the near edge (bottom of the cell) to 1 at the far edge (top).
"""

FRAMES = 32
DURATION = {"source": 1.0, "crest": 0.6, "ground": 1.2, "impact": 1.0}

PRE = """
float2 p = (UV - 0.5) * 2.0;
float t = saturate(Age);
float T = T0_ + t * TD_;
float r = length(p);
float a = atan2(p.y, p.x);
float s = saturate(0.5 - 0.5 * p.y);
float x = p.x;
float3 C = float3(0, 0, 0);
float A = 0;
"""
POST = "return float4(C / max(A, 0.0001), saturate(A));\n"


def lin(r, g, b, gain=1.0):
    def channel(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return "float3(%.4f, %.4f, %.4f)" % (channel(r) * gain, channel(g) * gain, channel(b) * gain)


def hexc(code, gain=1.0):
    return lin(int(code[0:2], 16), int(code[2:4], 16), int(code[4:6], 16), gain)


DARK = lin(16, 13, 22)
WHITE = "float3(1.0, 1.0, 1.0)"


def E(a, b, c, d, v="t"):
    """Envelope: rises over a..b, falls over c..d."""
    return f"(smoothstep({a}, {b}, {v}) * (1.0 - smoothstep({c}, {d}, {v})))"


def H(k):
    """Stable per-particle random in [0, 1) from the particle's material random."""
    return f"frac(sin(Rnd * {91.7 + k * 17.3:.3f} + {k * 3.1:.2f}) * 43758.5453)"


def layer(color, alpha, body=""):
    return f"{{\n{body}\nfloat k_ = saturate({alpha});\nC = {color} * k_ + C * (1.0 - k_);\nA = k_ + A * (1.0 - k_);\n}}\n"


def shader(*layers):
    return PRE + "".join(layers) + POST


def noise(name, q):
    h = "frac(sin(dot({i}, float2(127.1, 311.7))) * 43758.5453)"
    i = name + "i"
    return (
        f"float2 {i} = floor({q}); float2 {name}f = frac({q}); {name}f = {name}f * {name}f * (3.0 - 2.0 * {name}f);\n"
        f"float {name} = lerp(lerp({h.format(i=i)}, {h.format(i=i + '+float2(1,0)')}, {name}f.x), "
        f"lerp({h.format(i=i + '+float2(0,1)')}, {h.format(i=i + '+float2(1,1)')}, {name}f.x), {name}f.y);\n"
    )


# ── Generic primitives (radial) ───────────────────────────────────────────────────────────────────

def glow(sigma, color, alpha, center="float2(0.0, 0.0)"):
    return layer(color, f"exp(-dot(p - {center}, p - {center}) / {sigma}) * ({alpha})")


def halo(radius, color, alpha):
    return layer(color, f"(1.0 - smoothstep(({radius}) * 0.55, ({radius}), r)) * ({alpha})")


def ring(radius, width, color, alpha, teeth=0, phase="0.0", mask="step(r, 1.0)"):
    body = f"float d = abs(r - ({radius})); float m = 1.0 - smoothstep(({width}) * 0.3, ({width}), d);"
    if teeth:
        body += f"\nm *= lerp(1.0, smoothstep(-0.55, 0.25, cos(a * {teeth}.0 + {phase})), 0.75);"
    return layer(color, f"m * ({alpha}) * ({mask})", body)


def ridges(radius, spacing, count, color, alpha, mask="step(r, 1.0)"):
    body = (
        f"float q = (({radius}) - r) / {spacing};"
        f"\nfloat m = step(0.0, q) * step(q, {count}.0) * (1.0 - smoothstep(0.12, 0.32, abs(frac(q + 0.5) - 0.5)));"
        f"\nm *= exp(-q * 0.6) * ({mask});"
    )
    return layer(color, f"m * ({alpha})", body)


def outward_ridges(radius, spacing, count, color, alpha, mask="step(r, 1.0)"):
    """Ridges that trail an inward-moving front (they sit outside it)."""
    body = (
        f"float q = (r - ({radius})) / {spacing};"
        f"\nfloat m = step(0.0, q) * step(q, {count}.0) * (1.0 - smoothstep(0.12, 0.32, abs(frac(q + 0.5) - 0.5)));"
        f"\nm *= exp(-q * 0.6) * ({mask});"
    )
    return layer(color, f"m * ({alpha})", body)


def spokes(n, r0, r1, width, color, alpha, seed=1.3, mask="step(r, 1.0)"):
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
m *= {mask};
"""
    return layer(color, f"m * ({alpha})", body)


def blotch(scale, threshold, color, alpha, mask="step(r, 1.0)", drift="float2(0.0, 0.0)", soft="0.3"):
    body = noise("nz", f"p * {scale} + {drift}") + f"float m = smoothstep({threshold}, {threshold} + {soft}, nz) * ({mask});"
    return layer(color, f"m * ({alpha})", body)


def star(n, radius, color, alpha, sharp=24, rot="0.0", center="float2(0.0, 0.0)"):
    body = (
        f"float2 q_ = p - {center}; float rq = length(q_); float aq = atan2(q_.y, q_.x) + {rot};"
        f"\nfloat spike = pow(abs(cos(aq * {n}.0 * 0.5)), {sharp}.0);"
        f"\nfloat m = spike * (1.0 - smoothstep(0.0, ({radius}), rq)) + exp(-rq * rq / (0.02 + 0.05 * ({radius})));"
    )
    return layer(color, f"saturate(m) * ({alpha})", body)


def box(half, width, color, alpha, rot="0.0", center="float2(0.0, 0.0)", filled=False):
    """Square outline (or soft fill) of half-size `half`, rotated by `rot` radians."""
    body = (
        f"float2 q_ = p - {center}; float cr = cos({rot}); float sr = sin({rot});"
        f"\nq_ = float2(cr * q_.x - sr * q_.y, sr * q_.x + cr * q_.y);"
        f"\nfloat bx = max(abs(q_.x), abs(q_.y));"
    )
    if filled:
        body += f"\nfloat m = 1.0 - smoothstep(({half}) * 0.92, ({half}), bx);"
    else:
        body += f"\nfloat m = 1.0 - smoothstep(({width}) * 0.3, ({width}), abs(bx - ({half})));"
    return layer(color, f"m * ({alpha})", body)


def diamond(cx, cy, hx, hy, color, alpha, rot="0.0"):
    body = (
        f"float2 q_ = p - float2({cx}, {cy}); float cr = cos({rot}); float sr = sin({rot});"
        f"\nq_ = float2(cr * q_.x - sr * q_.y, sr * q_.x + cr * q_.y);"
        f"\nfloat dd = abs(q_.x) / max({hx}, 0.001) + abs(q_.y) / max({hy}, 0.001);"
        f"\nfloat m = (1.0 - smoothstep(0.82, 1.0, dd)) * (0.55 + 0.45 * step(0.0, q_.x));"
    )
    return layer(color, f"m * ({alpha})", body)


# ── Multi-particle elements (one element per particle, varied by Rnd) ──────────────────────────────

def p_streak(r0, r1, width, color, alpha, angle=None, k=1):
    """A radial streak per particle: angle from Rnd unless given, r0..r1 along it."""
    ang = angle or f"({H(k)} * 6.283185)"
    body = (
        f"float ai = {ang}; float2 dir = float2(cos(ai), sin(ai));"
        f"\nfloat dx = dot(p, dir); float dy = abs(dot(p, float2(-dir.y, dir.x)));"
        f"\nfloat r0 = {r0}; float r1 = {r1};"
        f"\nfloat along = saturate((dx - r0) / max(r1 - r0, 0.001));"
        f"\nfloat m = smoothstep(r0, r0 + 0.02, dx) * (1.0 - smoothstep(r1 - 0.02, r1, dx));"
        f"\nm *= 1.0 - smoothstep(({width}) * (0.2 + along * 0.8) * 0.3, ({width}) * (0.2 + along * 0.8), dy);"
        f"\nm *= 0.35 + 0.65 * along;"
    )
    return layer(color, f"m * ({alpha})", body)


def p_dot(cx, cy, radius, color, alpha):
    body = f"float2 q_ = p - float2({cx}, {cy}); float m = exp(-dot(q_, q_) / max(({radius}) * ({radius}), 0.00001));"
    return layer(color, f"m * ({alpha})", body)


def p_glint(cx, cy, size, color, alpha, rot="0.0"):
    """A four-point star glint per particle."""
    body = (
        f"float2 q_ = p - float2({cx}, {cy}); float cr = cos({rot}); float sr = sin({rot});"
        f"\nq_ = float2(cr * q_.x - sr * q_.y, sr * q_.x + cr * q_.y) / max({size}, 0.001);"
        f"\nfloat rays = exp(-abs(q_.x) * 9.0) * exp(-abs(q_.y) * 1.2) + exp(-abs(q_.y) * 9.0) * exp(-abs(q_.x) * 1.2);"
        f"\nfloat m = saturate(rays + exp(-dot(q_, q_) * 6.0)) * step(dot(q_, q_), 1.0);"
    )
    return layer(color, f"m * ({alpha})", body)


def p_chip(cx, cy, half, rot, color, alpha):
    """A square stone or seal chip per particle."""
    body = (
        f"float2 q_ = p - float2({cx}, {cy}); float cr = cos({rot}); float sr = sin({rot});"
        f"\nq_ = float2(cr * q_.x - sr * q_.y, sr * q_.x + cr * q_.y);"
        f"\nfloat bx = max(abs(q_.x), abs(q_.y)) / max({half}, 0.001);"
        f"\nfloat m = (1.0 - smoothstep(0.86, 1.0, bx)) * (0.6 + 0.4 * step(0.0, q_.x + q_.y));"
    )
    return layer(color, f"m * ({alpha})", body)


def p_shard(cx, cy, length, width, ang, color, alpha):
    """A long faceted shard per particle, its long axis along angle `ang`."""
    body = (
        f"float2 q_ = p - float2({cx}, {cy}); float2 dv = float2(cos({ang}), sin({ang}));"
        f"\nfloat u = dot(q_, dv) / max({length}, 0.001); float v = dot(q_, float2(-dv.y, dv.x)) / max({width}, 0.001);"
        f"\nfloat dd = abs(u) + abs(v);"
        f"\nfloat m = (1.0 - smoothstep(0.8, 1.0, dd)) * (0.6 + 0.4 * step(0.0, v));"
    )
    return layer(color, f"m * ({alpha})", body)


# ── Lane primitives (x across, s near→far) ─────────────────────────────────────────────────────────

ACROSS = "(1.0 - smoothstep(0.86, 1.0, abs(x)))"


def lane_under(width, alpha, s0="0.0", s1="1.0"):
    return layer(DARK, f"(1.0 - smoothstep(({width}) * 0.6, ({width}), abs(x))) * smoothstep({s0} - 0.04, {s0}, s) * (1.0 - smoothstep({s1}, {s1} + 0.04, s)) * ({alpha})")


def lane_front(pos, width, color, alpha, span="1.0", wobble="0.025", bow="0.0"):
    body = (f"float d = abs(s - ({pos}) + ({bow}) * x * x - {wobble} * sin(x * 7.0 + t * 11.0));"
            f"\nfloat m = (1.0 - smoothstep(({width}) * 0.3, ({width}), d)) * (1.0 - smoothstep(({span}) * 0.86, ({span}), abs(x)));")
    return layer(color, f"m * ({alpha})", body)


def lane_wake(pos, length, color, alpha, span="0.8"):
    body = f"float b = ({pos}) - s; float m = step(0.0, b) * exp(-b / {length}) * (1.0 - smoothstep(({span}) * 0.7, ({span}), abs(x)));"
    return layer(color, f"m * ({alpha})", body)


def lane_line(xpos, width, color, alpha, s0="0.0", s1="1.0"):
    body = (f"float m = (1.0 - smoothstep(({width}) * 0.3, ({width}), abs(x - ({xpos}))))"
            f" * smoothstep({s0}, ({s0}) + 0.02, s) * (1.0 - smoothstep(({s1}) - 0.02, {s1}, s));")
    return layer(color, f"m * ({alpha})", body)


def lane_ridges(pos, spacing, count, color, alpha, span="1.0"):
    body = (
        f"float q = (({pos}) - s) / {spacing};"
        f"\nfloat m = step(0.0, q) * step(q, {count}.0) * (1.0 - smoothstep(0.1, 0.3, abs(frac(q + 0.5) - 0.5)));"
        f"\nm *= exp(-q * 0.5) * (1.0 - smoothstep(({span}) * 0.86, ({span}), abs(x)));"
    )
    return layer(color, f"m * ({alpha})", body)


def lane_blotch(scale, threshold, color, alpha, mask, drift="float2(0.0, 0.0)", soft="0.3", stretch="float2(1.0, 3.0)"):
    body = noise("nz", f"float2(x, s) * {stretch} * {scale} + {drift}") + f"float m = smoothstep({threshold}, {threshold} + {soft}, nz) * ({mask}) * {ACROSS};"
    return layer(color, f"m * ({alpha})", body)


def lane_bands(spacing, width, color, alpha, upto="1.0", phase="0.0"):
    """Bands across the lane every `spacing` (meridian rings, panel seams)."""
    body = (f"float q = frac((s + {phase}) / {spacing}); float m = (1.0 - smoothstep({width} * 0.3, {width}, abs(q - 0.5) * {spacing}))"
            f" * step(s, {upto}) * {ACROSS};")
    return layer(color, f"m * ({alpha})", body)


def lane_tiles(spacing, half, color, alpha, upto="1.0", rot="0.785"):
    """Square seal tiles centred on the lane axis every `spacing`."""
    body = (f"float cs = (floor(s / {spacing}) + 0.5) * {spacing};"
            f"\nfloat2 q_ = float2(x * 0.5, (s - cs)); float cr = cos({rot}); float sr = sin({rot});"
            f"\nq_ = float2(cr * q_.x - sr * q_.y, sr * q_.x + cr * q_.y);"
            f"\nfloat bx = max(abs(q_.x), abs(q_.y));"
            f"\nfloat m = (1.0 - smoothstep(0.004, 0.012, abs(bx - {half}))) * step(cs, {upto});")
    return layer(color, f"m * ({alpha})", body)


def lp_spark(front, color, alpha, k=1):
    """Per particle: a spark thrown sideways off the lane front."""
    side = f"(({H(k)} < 0.5) ? -1.0 : 1.0)"
    body = (
        f"float sd = {side}; float sy = ({front}) - 0.04 + 0.1 * {H(k + 1)};"
        f"\nfloat travel = (0.12 + 0.75 * {H(k + 2)}) * (1.0 - pow(1.0 - t, 2.0));"
        f"\nfloat2 head = float2(sd * (0.1 + travel), sy - 0.15 * t * {H(k + 3)});"
        f"\nfloat2 dir = normalize(float2(sd, -0.25 - 0.4 * {H(k + 4)}));"
        f"\nfloat2 lq = float2(x - head.x, s - head.y);"
        f"\nfloat dx = dot(lq, dir); float dy = abs(dot(lq, float2(-dir.y, dir.x)));"
        f"\nfloat m = smoothstep(-0.22, 0.0, dx) * (1.0 - smoothstep(0.0, 0.03, dx)) * (1.0 - smoothstep(0.01, 0.034, dy));"
        f"\nm *= {ACROSS};"
    )
    return layer(color, f"m * ({alpha})", body)


def lp_mote(color, alpha, k=1, span="0.8", rise="0.12"):
    """Per particle: a drifting decay mote somewhere along the lane."""
    body = (
        f"float2 c = float2(({H(k)} * 2.0 - 1.0) * {span}, {H(k + 1)} + {rise} * t);"
        f"\nfloat2 lq = float2(x - c.x, (s - c.y) * 2.6);"
        f"\nfloat m = exp(-dot(lq, lq) / 0.0035) * (0.6 + 0.4 * sin(t * 18.0 + {H(k + 2)} * 6.28));"
    )
    return layer(color, f"m * ({alpha})", body)


# ── Palettes (design brief zones 8-10) ─────────────────────────────────────────────────────────────

PALETTES = {
    # Bulwark Span: amber F5C04F, iron 3E3B3A, slate 756F67, mortar 58534D, banner navy 2E4A7A.
    "bulwark": {"hot": lin(255, 240, 200), "glow": hexc("F5C04F"), "deep": lin(196, 118, 36), "iron": hexc("3E3B3A"),
                "dust": lin(150, 142, 130), "dustd": lin(96, 90, 82), "accent": lin(255, 214, 140), "cool": hexc("2E4A7A")},
    # Meridian Reach: crystal glow B9A6FF, brass C9A35A, lavender C8C5DA, starlight.
    "meridian": {"hot": lin(248, 246, 255), "glow": hexc("B9A6FF"), "deep": lin(112, 86, 214), "iron": lin(60, 52, 92),
                 "dust": hexc("C8C5DA"), "dustd": lin(120, 112, 150), "accent": hexc("C9A35A"), "cool": lin(150, 200, 255)},
    # Seal Spire: gold D8B65C, marble E9E4EC, seal glow F6E7A8, sky haze CFE3F5.
    "seal": {"hot": lin(255, 253, 244), "glow": hexc("F6E7A8"), "deep": hexc("D8B65C"), "iron": lin(120, 96, 52),
             "dust": hexc("E9E4EC"), "dustd": lin(170, 160, 150), "accent": hexc("CFE3F5"), "cool": lin(255, 236, 170)},
}


# ── Look builders ──────────────────────────────────────────────────────────────────────────────────
# A stage: {"name", "t0", "t1" (seconds inside the look), "count" (particles), "code" (HLSL)}.

def st(name, t0, t1, code, count=1):
    """One emitter. `t` in its code is the stage-local age; `T` is seconds since the look began."""
    code = code.replace("T0_", f"{t0:.4f}").replace("TD_", f"{t1 - t0:.4f}")
    return {"name": name, "t0": round(t0, 4), "t1": round(t1, 4), "count": count, "code": code}


def gather_layers(P, motif):
    """Converging lines for the wind-up, one shape per motif."""
    g = "saturate(T / 0.9)"
    if motif in ("shield", "weight", "press"):
        # Iron sparks and amber lines rake inward from the rim of a raised guard.
        return shader(
            spokes(8, f"lerp(0.62, 0.14, {g})", f"lerp(0.98, 0.34, {g})", "0.07", P["glow"], f"{E(0.0, 0.1, 0.8, 0.95)} * 0.85", seed=0.6),
            spokes(5, f"lerp(0.7, 0.2, {g})", f"lerp(0.95, 0.42, {g})", "0.03", P["hot"], f"{E(0.05, 0.15, 0.75, 0.92)} * 0.9", seed=2.4),
        )
    if motif in ("star", "orbit"):
        # Four-point glints slide in along the diagonals while an arc closes around the lens.
        arc = ("float ang = atan2(p.x, -p.y); float sweep = lerp(0.6, 6.2, t);"
               f"\nfloat m = (1.0 - smoothstep(0.012, 0.035, abs(r - lerp(0.85, 0.3, {g})))) * step(abs(ang), sweep * 0.5);")
        return shader(
            layer(P["glow"], f"m * {E(0.0, 0.12, 0.8, 0.95)} * 0.85", arc),
            spokes(4, f"lerp(0.6, 0.1, {g})", f"lerp(0.96, 0.3, {g})", "0.05", P["hot"], f"{E(0.0, 0.1, 0.78, 0.92)}", seed=0.0),
            spokes(4, f"lerp(0.75, 0.2, {g})", f"lerp(0.9, 0.36, {g})", "0.035", P["glow"], f"{E(0.05, 0.15, 0.78, 0.92)} * 0.8", seed=0.785),
        )
    # seal / crown: gold rays and a turning square close in.
    return shader(
        spokes(12, f"lerp(0.6, 0.16, {g})", f"lerp(0.98, 0.36, {g})", "0.05", P["deep"], f"{E(0.0, 0.1, 0.8, 0.95)} * 0.85", seed=0.0),
        box(f"lerp(0.82, 0.24, {g})", "0.035", P["glow"], f"{E(0.0, 0.12, 0.8, 0.95)}", rot=f"0.785 + t * 1.6"),
    )


def compress_layers(P, motif):
    g = "pow(saturate(T / 0.95), 0.8)"
    if motif in ("seal", "crown"):
        return shader(
            box(f"lerp(0.9, 0.18, {g})", "0.05", P["hot"], f"{E(0.0, 0.1, 0.85, 1.0)}", rot="t * -2.2"),
            ring(f"lerp(0.95, 0.22, {g})", "0.03", P["glow"], f"{E(0.05, 0.15, 0.85, 1.0)} * 0.8", teeth=8, phase="t * 6.0"),
        )
    if motif in ("star", "orbit"):
        ell = (f"float2 q_ = float2(p.x, p.y * 2.6); float rr = length(q_);"
               f"\nfloat m = 1.0 - smoothstep(0.012, 0.04, abs(rr - lerp(0.92, 0.26, {g})));")
        ell2 = (f"float2 q_ = float2(p.x * 2.6, p.y); float rr = length(q_);"
                f"\nfloat m = 1.0 - smoothstep(0.012, 0.04, abs(rr - lerp(0.92, 0.26, {g})));")
        return shader(
            layer(P["accent"], f"m * {E(0.0, 0.1, 0.85, 1.0)} * 0.9", ell),
            layer(P["glow"], f"m * {E(0.05, 0.15, 0.85, 1.0)} * 0.9", ell2),
            ring(f"lerp(0.9, 0.2, {g})", "0.025", P["hot"], f"{E(0.1, 0.2, 0.85, 1.0)} * 0.8", teeth=8, phase="t * 7.0"),
        )
    return shader(
        ring(f"lerp(0.94, 0.18, {g})", "0.07", P["glow"], f"{E(0.0, 0.1, 0.85, 1.0)}", teeth=6, phase="t * 5.0"),
        ring(f"lerp(0.94, 0.18, {g}) - 0.06", "0.02", P["hot"], f"{E(0.1, 0.2, 0.85, 1.0)} * 0.9"),
    )


def source_core(P, motif):
    if motif in ("shield", "weight", "press"):
        mark = diamond("0.0", "0.0", "lerp(0.05, 0.22, t)", "lerp(0.07, 0.3, t)", P["accent"], f"{E(0.1, 0.4, 0.9, 1.0)}")
    elif motif in ("star", "orbit"):
        mark = star(4, "lerp(0.2, 0.75, t)", P["hot"], f"{E(0.1, 0.4, 0.92, 1.0)}", sharp=40, rot="t * 0.6")
    elif motif == "crown":
        mark = spokes(9, "0.12", "lerp(0.2, 0.55, t)", "0.05", P["deep"], f"{E(0.1, 0.4, 0.92, 1.0)}", seed=0.0,
                      mask="step(p.y, 0.05)")
    else:
        mark = box("lerp(0.04, 0.2, t)", "0.04", P["hot"], f"{E(0.1, 0.4, 0.92, 1.0)}", rot="0.785")
    return shader(
        glow("lerp(0.004, 0.05, t)", P["glow"], f"{E(0.0, 0.5, 0.92, 1.0)}"),
        mark,
        glow("lerp(0.002, 0.012, t)", WHITE, f"{E(0.3, 0.7, 0.95, 1.0)}"),
        # Pre-release flare: a hot cross for the last tenth of the wind-up.
        star(4, "0.95", P["hot"], f"{E(0.82, 0.92, 0.97, 1.0)}", sharp=60),
    )


def source_look(P, motif):
    return [
        st("Under", 0.0, 1.0, shader(layer(DARK, f"(1.0 - smoothstep(0.2, lerp(0.5, 0.8, t), r)) * {E(0.0, 0.25, 0.9, 1.0)} * 0.5"))),
        st("Gather", 0.0, 0.86, gather_layers(P, motif)),
        st("Compress", 0.14, 1.0, compress_layers(P, motif)),
        st("Motes", 0.0, 0.92, shader(
            p_dot(f"cos({H(1)} * 6.2832 + t * 3.0) * lerp(0.95, 0.08, pow(saturate(t * (0.8 + 0.4 * {H(2)})), 1.3))",
                  f"sin({H(1)} * 6.2832 + t * 3.0) * lerp(0.95, 0.08, pow(saturate(t * (0.8 + 0.4 * {H(2)})), 1.3))",
                  "0.035", P["hot"], f"{E(0.0, 0.12, 0.8, 1.0)}")), count=12),
        st("Core", 0.3, 1.0, source_core(P, motif)),
    ]


def crest_lip(P, motif):
    k = "(1.0 - pow(1.0 - saturate(T / 0.3), 2.2))"
    if motif in ("shield", "weight", "press"):
        # A broad flat bow: an ellipse twice as wide as tall, rising as it opens.
        bow = f"abs(length(float2(p.x * 0.6, p.y + 0.3 * {k})) - lerp(0.14, 0.52, {k}))"
        top = "(1.0 - smoothstep(-0.05, 0.12, p.y))"
        return shader(
            layer(P["glow"], f"(1.0 - smoothstep(0.03, 0.13, {bow})) * {top} * {E(0.0, 0.06, 0.45, 0.85)}"),
            layer(P["hot"], f"(1.0 - smoothstep(0.008, 0.03, {bow})) * {top} * {E(0.0, 0.06, 0.35, 0.65)}"),
            spokes(6, f"lerp(0.12, 0.4, {k})", f"lerp(0.3, 0.8, {k})", "0.04", P["accent"], f"{E(0.02, 0.1, 0.4, 0.7)}", seed=0.3,
                   mask="step(p.y, 0.05)"),
        )
    if motif in ("star", "orbit"):
        return shader(
            star(4, f"lerp(0.4, 0.98, {k})", P["glow"], f"{E(0.0, 0.05, 0.55, 1.0)}", sharp=30),
            star(4, f"lerp(0.3, 0.7, {k})", P["hot"], f"{E(0.0, 0.05, 0.45, 0.8)}", sharp=50, rot="0.785"),
            ring(f"lerp(0.1, 0.62, {k})", "0.03", P["accent"], f"{E(0.02, 0.1, 0.55, 0.9)}", teeth=8),
        )
    if motif == "crown":
        return shader(
            spokes(11, f"lerp(0.1, 0.3, {k})", f"lerp(0.3, 0.95, {k})", "0.06", P["deep"], f"{E(0.0, 0.06, 0.6, 1.0)}", seed=0.0,
                   mask="step(p.y, 0.1)"),
            ring(f"lerp(0.1, 0.4, {k})", "0.035", P["hot"], f"{E(0.0, 0.06, 0.5, 0.85)}"),
        )
    return shader(
        box(f"lerp(0.1, 0.62, {k})", "0.06", P["deep"], f"{E(0.0, 0.06, 0.6, 1.0)}", rot="0.785 + t * 0.8"),
        box(f"lerp(0.08, 0.5, {k})", "0.02", P["hot"], f"{E(0.0, 0.06, 0.45, 0.85)}", rot="t * 0.8"),
    )


def crest_look(P, motif):
    k = "(1.0 - pow(1.0 - saturate(T / 0.3), 2.2))"
    return [
        st("Under", 0.0, 0.6, shader(layer(DARK, f"(1.0 - smoothstep(0.15, 0.55, r)) * {E(0.0, 0.05, 0.4, 1.0)} * 0.42"))),
        st("Flash", 0.0, 0.11, shader(glow("0.05", P["glow"], f"{E(0.0, 0.1, 0.4, 1.0)}"),
                                      glow("0.012", WHITE, f"{E(0.0, 0.1, 0.35, 0.9)}"),
                                      star(6, "0.9", P["hot"], f"{E(0.0, 0.1, 0.3, 0.8)}", sharp=48))),
        st("Lip", 0.02, 0.44, crest_lip(P, motif)),
        st("Streaks", 0.03, 0.38, shader(p_streak(f"lerp(0.12, 0.55, {k}) * (0.8 + 0.3 * {H(2)})", f"lerp(0.3, 0.98, {k}) * (0.8 + 0.2 * {H(3)})",
                                                  "0.05", P["hot"], f"{E(0.0, 0.08, 0.5, 1.0)}",
                                                  angle=f"(-1.5708 + ({H(1)} - 0.5) * 2.6)")), count=9),
        st("Ridges", 0.12, 0.6, shader(ridges(f"lerp(0.3, 0.9, {k})", "0.12", 2, P["glow"], f"{E(0.0, 0.15, 0.5, 0.9)} * 0.4"))),
        st("Motes", 0.26, 0.6, shader(p_dot(f"({H(1)} - 0.5) * 1.4", f"0.3 - {H(2)} * 0.9 - t * 0.25", "0.03", P["glow"],
                                            f"{E(0.0, 0.2, 0.6, 1.0)} * (0.6 + 0.4 * sin(t * 20.0 + {H(3)} * 6.28))")), count=10),
    ]


def impact_flash(P, motif):
    if motif in ("star", "orbit"):
        spikes = star(8, "lerp(0.4, 1.0, saturate(t / 0.6))", P["hot"], f"{E(0.0, 0.1, 0.5, 1.0)}", sharp=46)
    elif motif in ("seal",):
        spikes = box("lerp(0.12, 0.7, saturate(t / 0.7))", "0.06", P["hot"], f"{E(0.0, 0.08, 0.5, 1.0)}", rot="0.785")
    elif motif == "crown":
        spikes = spokes(12, "0.08", "lerp(0.4, 0.98, saturate(t / 0.5))", "0.05", P["hot"], f"{E(0.0, 0.08, 0.5, 1.0)}", seed=0.0)
    else:
        spikes = star(4, "lerp(0.5, 1.0, saturate(t / 0.5))", P["hot"], f"{E(0.0, 0.08, 0.5, 1.0)}", sharp=36, rot="0.0")
    return shader(
        layer(DARK, f"(1.0 - smoothstep(0.08, 0.42, r)) * {E(0.0, 0.1, 0.4, 1.0)} * 0.45"),
        glow("0.07", P["glow"], f"{E(0.0, 0.1, 0.5, 1.0)}"),
        spikes,
        glow("0.016", WHITE, f"{E(0.0, 0.1, 0.45, 0.9)}"),
    )


def impact_accent(P, motif):
    """The move-family accent of the contact burst."""
    go = "(1.0 - pow(1.0 - saturate(T / 0.5), 2.0))"
    if motif == "weight":
        # Dust column rising out of the crater, stone chunks falling back.
        return shader(
            blotch("3.2", "0.42", P["dust"], f"{E(0.0, 0.15, 0.6, 1.0)} * 0.55",
                   mask=f"(1.0 - smoothstep(0.25, 0.5, abs(p.x))) * step(p.y, 0.25) * step(-0.25 - 0.7 * {go}, p.y)", drift="float2(0.0, t * 2.4)"),
            blotch("6.0", "0.6", P["dustd"], f"{E(0.0, 0.15, 0.7, 1.0)} * 0.5",
                   mask="(1.0 - smoothstep(0.6, 0.95, r))", drift="float2(t, t * 1.2)"),
        )
    if motif in ("shield", "press"):
        # Horizontal shield-bash flare and dust skirt.
        return shader(
            layer(P["glow"], f"exp(-p.y * p.y / 0.004) * (1.0 - smoothstep(0.2, lerp(0.4, 1.0, {go}), abs(p.x))) * {E(0.0, 0.08, 0.35, 0.8)}"),
            blotch("4.0", "0.5", P["dust"], f"{E(0.05, 0.2, 0.6, 1.0)} * 0.5",
                   mask=f"step(0.05, p.y) * (1.0 - smoothstep(lerp(0.3, 0.95, {go}) - 0.2, lerp(0.3, 0.95, {go}), abs(p.x)))", drift="float2(t * 1.5, 0.0)"),
        )
    if motif in ("star", "orbit"):
        return shader(
            spokes(6, f"lerp(0.1, 0.45, {go})", f"lerp(0.3, 0.9, {go})", "0.09", P["glow"], f"{E(0.0, 0.1, 0.5, 1.0)}", seed=0.4),
            spokes(6, f"lerp(0.15, 0.5, {go})", f"lerp(0.3, 0.8, {go})", "0.035", P["hot"], f"{E(0.0, 0.1, 0.45, 0.9)}", seed=0.4),
        )
    if motif == "crown":
        return shader(
            spokes(12, f"lerp(0.2, 0.55, {go})", f"lerp(0.35, 0.95, {go})", "0.07", P["deep"], f"{E(0.0, 0.1, 0.55, 1.0)}", seed=0.26,
                   mask="step(p.y, 0.15)"),
            ring(f"lerp(0.2, 0.6, {go})", "0.025", P["glow"], f"{E(0.05, 0.12, 0.6, 1.0)}"),
        )
    return shader(  # seal: a rotating square seal outline expanding past the flash
        box(f"lerp(0.18, 0.86, {go})", "0.045", P["deep"], f"{E(0.0, 0.08, 0.55, 1.0)}", rot="0.785 + t * 0.5"),
        box(f"lerp(0.14, 0.62, {go})", "0.02", P["glow"], f"{E(0.05, 0.12, 0.6, 1.0)}", rot="t * 0.5"),
    )


def impact_particles(P, motif):
    go = "(1.0 - pow(1.0 - saturate(T / 0.6), 2.0))"
    if motif in ("shield", "weight", "press"):
        # Stone chips: thrown out radially, falling under gravity.
        cx = f"cos({H(1)} * 6.2832) * (0.1 + 0.8 * {go} * (0.6 + 0.4 * {H(2)}))"
        cy = f"(sin({H(1)} * 6.2832) * 0.5 - 0.35) * {go} * (0.6 + 0.4 * {H(2)}) + 0.9 * t * t"
        return shader(p_chip(cx, cy, f"lerp(0.06, 0.035, t) * (0.7 + 0.6 * {H(3)})", f"t * 9.0 * ({H(4)} - 0.5)",
                             P["dustd"], f"{E(0.0, 0.05, 0.7, 1.0)}"))
    if motif in ("star", "orbit"):
        cx = f"cos({H(1)} * 6.2832) * (0.08 + 0.85 * {go})"
        cy = f"sin({H(1)} * 6.2832) * (0.08 + 0.85 * {go})"
        return shader(p_shard(cx, cy, "0.12", "0.035", f"{H(1)} * 6.2832", P["glow"], f"{E(0.0, 0.05, 0.6, 1.0)}"))
    cx = f"cos({H(1)} * 6.2832) * (0.1 + 0.8 * {go})"
    cy = f"sin({H(1)} * 6.2832) * (0.1 + 0.8 * {go}) - 0.2 * t"
    return shader(p_chip(cx, cy, f"lerp(0.05, 0.03, t)", "0.785 + t * 4.0", P["deep"], f"{E(0.0, 0.05, 0.65, 1.0)}"))


def impact_look(P, motif):
    go = "(1.0 - pow(1.0 - saturate(T / 0.36), 2.2))"
    front = f"lerp(0.08, 0.92, {go})"
    return [
        st("Under", 0.0, 0.6, shader(ring(f"{front} - 0.07", "0.15", DARK, f"{E(0.0, 0.06, 0.55, 1.0)} * 0.28"))),
        st("Flash", 0.0, 0.2, impact_flash(P, motif)),
        st("Shock", 0.03, 0.62, shader(
            ring(f"{front} - 0.05", "0.17", P["glow"], f"{E(0.0, 0.08, 0.55, 0.9)} * 0.8"),
            ring(front, "0.05", P["hot"], f"{E(0.0, 0.07, 0.5, 0.82)}", teeth=9, phase="1.3"),
        )),
        st("Streaks", 0.04, 0.52, shader(p_streak(f"{go} * (0.55 + 0.3 * {H(2)})", f"min(0.99, {go} * (0.85 + 0.3 * {H(2)}) + 0.12)",
                                                  "0.045", P["hot"], f"{E(0.0, 0.1, 0.55, 1.0)}")), count=14),
        st("Accent", 0.08, 0.88, impact_accent(P, motif)),
        st("Chips", 0.05, 0.85, impact_particles(P, motif), count=8),
        st("Ridges", 0.16, 0.82, shader(
            ring(f"max(0.0, {front} - 0.2)", "0.035", P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.75"),
            ring(f"max(0.0, {front} - 0.38)", "0.03", P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.5"),
        )),
        st("Decay", 0.4, 1.0, shader(
            blotch("14.0", "0.86", P["hot"], f"{E(0.0, 0.15, 0.7, 1.0)} * 0.9", mask="step(r, 0.95)", drift="float2(0.0, t * 2.0)", soft="0.08"),
            ring("0.9", "0.02", P["glow"], f"{E(0.0, 0.15, 0.6, 1.0)} * 0.45"),
        )),
    ]


# ── Ground looks per footprint kind ────────────────────────────────────────────────────────────────

T_K = "(1.0 - pow(1.0 - saturate(T / 0.38), 2.0))"  # front travel over the first 0.38 s of the 1.2 s look


def lane_ground(P, motif, variant):
    k = f"(0.03 + 0.9 * {T_K})"
    if motif in ("shield", "press"):
        wake = shader(
            lane_line("-0.42", "0.07", P["iron"], f"{E(0.0, 0.05, 0.75, 1.0)} * 0.8 * step(s, {k})"),
            lane_line("0.42", "0.07", P["iron"], f"{E(0.0, 0.05, 0.75, 1.0)} * 0.8 * step(s, {k})"),
            lane_blotch("3.0", "0.36", P["dust"], f"{E(0.0, 0.1, 0.6, 1.0)} * 0.5",
                        f"step(s, {k}) * exp(-({k} - s) * 2.0) * (1.0 - smoothstep(0.35, 0.8, abs(x)))", soft="0.4"),
        )
        if variant == "wall":  # Buttress Drive: five panel scrape furrows across the wide lane
            wake = shader(*(lane_line(f"{xv}", "0.045", P["iron"], f"{E(0.0, 0.05, 0.75, 1.0)} * 0.75 * step(s, {k})")
                            for xv in ("-0.72", "-0.36", "0.0", "0.36", "0.72")),
                          lane_blotch("2.6", "0.4", P["dustd"], f"{E(0.0, 0.1, 0.6, 1.0)} * 0.45",
                                      f"step(s, {k}) * exp(-({k} - s) * 1.6)", soft="0.4"))
        front_layer = lane_front(k, "0.1", P["glow"], f"{E(0.0, 0.04, 0.32, 0.5)}", bow="0.08")
        hot_front = lane_front(f"{k} + 0.015", "0.025", P["hot"], f"{E(0.0, 0.04, 0.28, 0.42)}", bow="0.08")
    elif motif in ("star", "orbit"):
        width = "0.14" if variant == "beam" else "0.08"
        wake = shader(
            lane_line("0.0", width, P["glow"], f"{E(0.0, 0.04, 0.55, 0.9)} * 0.75", "0.0", k),
            lane_line("0.0", "0.025", P["hot"], f"{E(0.0, 0.04, 0.4, 0.7)}", "0.0", k),
            lane_bands("0.2", "0.012", P["accent"], f"{E(0.05, 0.12, 0.6, 0.9)} * 0.8", upto=k) if variant == "beam" else "",
        )
        front_layer = shader(star(4, "0.3", P["hot"], f"{E(0.0, 0.04, 0.32, 0.45)}", sharp=40, center=f"float2(0.0, 1.0 - 2.0 * {k})"))
        front_layer = front_layer[len(PRE):-len(POST)]
        hot_front = glow("0.006", WHITE, f"{E(0.0, 0.04, 0.3, 0.42)}", center=f"float2(0.0, 1.0 - 2.0 * {k})")
    else:  # seal: a gold track of turned seal tiles, a crack seam for the cleave, chevrons for the rolling seal
        if variant == "cleave":
            wake = shader(
                lane_line("0.0", "0.09", P["deep"], f"{E(0.0, 0.04, 0.7, 1.0)} * 0.85", "0.0", k),
                lane_line("0.0", "0.022", P["hot"], f"{E(0.0, 0.04, 0.45, 0.75)}", "0.0", k),
                lane_tiles("0.16", "0.05", P["glow"], f"{E(0.08, 0.15, 0.7, 1.0)} * 0.9", upto=k),
            )
        elif variant == "wheel":
            chev = (f"float q = frac((s + abs(x) * 0.35) / 0.12); float m = (1.0 - smoothstep(0.08, 0.2, abs(q - 0.5)))"
                    f" * step(s, {k}) * (1.0 - smoothstep(0.45, 0.6, abs(x)));")
            wake = shader(layer(P["deep"], f"m * {E(0.0, 0.05, 0.7, 1.0)} * 0.8", chev),
                          lane_line("-0.55", "0.03", P["glow"], f"{E(0.0, 0.05, 0.6, 0.9)}", "0.0", k),
                          lane_line("0.55", "0.03", P["glow"], f"{E(0.0, 0.05, 0.6, 0.9)}", "0.0", k))
        else:
            wake = shader(
                lane_wake(k, "0.22", P["deep"], f"{E(0.0, 0.08, 0.5, 0.85)} * 0.55", span="0.55"),
                lane_tiles("0.2", "0.07", P["glow"], f"{E(0.05, 0.12, 0.65, 1.0)} * 0.9", upto=k),
            )
        front_layer = lane_front(k, "0.08", P["deep"], f"{E(0.0, 0.04, 0.32, 0.5)}", span="0.85")
        hot_front = lane_front(f"{k} + 0.012", "0.022", P["hot"], f"{E(0.0, 0.04, 0.3, 0.45)}", span="0.75")
    return [
        st("Under", 0.0, 1.2, shader(lane_under("0.7", f"{E(0.0, 0.05, 0.6, 1.0)} * 0.2 * step(s, {k} + 0.03)"))),
        st("Wake", 0.0, 1.15, wake),
        st("Front", 0.0, 0.62, shader(front_layer, hot_front)),
        st("Sparks", 0.03, 0.62, shader(lp_spark(k, P["hot"], f"{E(0.0, 0.08, 0.6, 1.0)}")), count=12),
        st("Ridges", 0.2, 1.1, shader(lane_ridges(k, "0.1", 3, P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.55", span="0.9"))),
        st("Decay", 0.45, 1.2, shader(lp_mote(P["glow"], f"{E(0.0, 0.15, 0.6, 1.0)}")), count=12),
    ]


def disc_ground(P, motif, variant):
    k = T_K
    if variant == "crater":  # Counterweight: deep radial cracks with embers, a dark crater bowl
        body = shader(
            layer(P["iron"], f"(1.0 - smoothstep(0.22, 0.38, r)) * {E(0.0, 0.03, 0.75, 1.0)} * 0.7"),
            spokes(9, "0.2", f"lerp(0.3, 0.95, {k})", "0.05", P["iron"], f"{E(0.0, 0.03, 0.8, 1.0)} * 0.85", seed=1.1),
            spokes(9, "0.22", f"lerp(0.3, 0.8, {k})", "0.016", P["glow"], f"{E(0.02, 0.06, 0.55, 0.9)}", seed=1.1),
        )
    elif variant == "slabs":  # Plate Rebound: square flagstone seams heave outward
        seams = (f"float2 q_ = p * 4.0; float2 f_ = abs(frac(q_) - 0.5);"
                 f"\nfloat m = (1.0 - smoothstep(0.02, 0.06, 0.5 - max(f_.x, f_.y))) * step(r, {k}) * step(r, 1.0);")
        body = shader(layer(P["iron"], f"m * {E(0.0, 0.05, 0.7, 1.0)} * 0.75", seams),
                      spokes(8, "0.1", f"lerp(0.2, 0.9, {k})", "0.03", P["glow"], f"{E(0.02, 0.06, 0.45, 0.8)}", seed=0.4))
    elif variant == "facets":  # Falling Markers: crystal crack facets around the shard, a cooling scar
        body = shader(
            spokes(6, "0.12", f"lerp(0.25, 0.9, {k})", "0.06", P["deep"], f"{E(0.0, 0.03, 0.8, 1.0)} * 0.8", seed=0.5),
            diamond("0.0", "0.0", "0.22", "0.32", P["glow"], f"{E(0.0, 0.03, 0.4, 1.0)} * 0.85"),
            ring("0.42", "0.07", f"lerp({P['glow']}, {P['iron']}, saturate(t * 1.2))", f"{E(0.02, 0.1, 0.7, 1.0)} * 0.8"),
        )
    elif variant == "glyph":  # Seal stamps: a sun-disc seal imprint with eight rays
        body = shader(
            ring("0.62", "0.05", P["deep"], f"{E(0.0, 0.03, 0.7, 1.0)} * 0.9"),
            ring("0.36", "0.035", P["glow"], f"{E(0.0, 0.03, 0.6, 0.95)}"),
            spokes(8, "0.4", "0.6", "0.06", P["deep"], f"{E(0.0, 0.03, 0.7, 1.0)} * 0.9", seed=0.0),
            box("0.24", "0.03", P["hot"], f"{E(0.0, 0.03, 0.45, 0.8)}", rot="0.785"),
        )
    else:  # broad seal disc (Closing Seal): concentric seal rings, square, rays
        body = shader(
            ring("0.78", "0.05", P["deep"], f"{E(0.0, 0.03, 0.7, 1.0)} * 0.9"),
            ring("0.55", "0.035", P["glow"], f"{E(0.0, 0.03, 0.6, 0.95)}"),
            box("0.38", "0.035", P["deep"], f"{E(0.0, 0.03, 0.7, 1.0)} * 0.9", rot="0.785"),
            box("0.38", "0.02", P["hot"], f"{E(0.0, 0.03, 0.45, 0.8)}"),
            spokes(12, "0.58", "0.76", "0.05", P["glow"], f"{E(0.0, 0.03, 0.6, 1.0)}", seed=0.0),
        )
    return [
        st("Under", 0.0, 1.2, shader(layer(DARK, f"(1.0 - smoothstep(0.85, 1.0, r)) * step(r, {k} + 0.05) * {E(0.0, 0.05, 0.6, 1.0)} * 0.26"))),
        st("Body", 0.0, 1.2, body),
        st("Front", 0.0, 0.6, shader(
            glow("0.04", WHITE, f"{E(0.0, 0.05, 0.12, 0.3)}"),
            ring(k, "lerp(0.2, 0.05, t)", P["glow"], f"{E(0.0, 0.05, 0.5, 0.8)}", teeth=12, phase="0.7"),
            ring(k, "0.03", P["hot"], f"{E(0.0, 0.05, 0.4, 0.62)}"),
        )),
        st("Sparks", 0.02, 0.6, shader(p_streak(f"{k} * 0.6", f"min(0.98, {k} * 0.95 + 0.06)", "0.05", P["hot"], f"{E(0.0, 0.1, 0.5, 1.0)}")), count=12),
        st("Ridges", 0.18, 1.1, shader(ridges(k, "0.1", 3, P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.55"))),
        st("Decay", 0.45, 1.2, shader(p_dot(f"cos({H(1)} * 6.28) * sqrt({H(2)}) * 0.9", f"sin({H(1)} * 6.28) * sqrt({H(2)}) * 0.9",
                                            "0.035", P["glow"], f"{E(0.0, 0.15, 0.6, 1.0)} * (0.6 + 0.4 * sin(t * 16.0 + {H(3)} * 6.28))")), count=12),
    ]


def ring_ground(P, motif, variant, inner):
    band = f"(smoothstep({inner}, {inner} + 0.03, r) * step(r, 1.0))"
    if variant == "inward":  # Receding Crown: the pulse runs from the outer rim in toward the safe edge
        pos = f"lerp(0.97, {inner} + 0.04, {T_K})"
        trail = outward_ridges(pos, "0.07", 3, P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.55 * {band}")
        tines = spokes(18, f"{pos} - 0.06", f"{pos} + 0.08", "0.04", P["deep"], f"{E(0.0, 0.06, 0.5, 0.85)}", seed=0.0, mask=band)
    else:
        pos = f"lerp({inner} + 0.04, 0.97, {T_K})"
        trail = ridges(pos, "0.07", 3, P["glow"], f"{E(0.0, 0.12, 0.6, 1.0)} * 0.55 * {band}")
        if variant == "ticks":  # Survey Ring: survey gradations across the band
            tines = spokes(24, f"{inner} + 0.04", "0.96", "0.012", P["accent"], f"{E(0.02, 0.08, 0.6, 0.95)} * step(r, {pos})", seed=0.0, mask=band)
        else:  # Stepped Orbit: three discrete rings jump out across the band
            steps = (f"float q = floor(saturate(t / 0.4) * 3.0 + 1.0) / 3.0;"
                     f"\nfloat m = 0.0; for (int i = 1; i <= 3; ++i) {{ float rr = lerp({inner} + 0.06, 0.95, i / 3.0);"
                     f" m = max(m, (1.0 - smoothstep(0.01, 0.03, abs(r - rr))) * step(i / 3.0, q + 0.01)); }}")
            tines = layer(P["accent"], f"m * {E(0.0, 0.05, 0.6, 1.0)} * {band}", steps)
    return [
        st("Under", 0.0, 1.2, shader(layer(DARK, f"{band} * {E(0.0, 0.05, 0.6, 1.0)} * 0.28"))),
        st("Band", 0.0, 0.5, shader(layer(P["glow"], f"{band} * {E(0.0, 0.03, 0.08, 0.3)} * 0.45"),
                                    ring(f"{inner} + 0.03", "0.025", P["hot"], f"{E(0.0, 0.05, 0.4, 0.9)}"),
                                    ring("0.97", "0.025", P["hot"], f"{E(0.0, 0.05, 0.4, 0.9)}"))),
        st("Front", 0.0, 0.62, shader(
            ring(pos, "lerp(0.14, 0.05, t)", P["glow"], f"{E(0.0, 0.05, 0.55, 0.85)} * {band}", teeth=16, phase="t * 5.0"),
            ring(pos, "0.025", P["hot"], f"{E(0.0, 0.05, 0.45, 0.7)} * {band}"),
            tines,
        )),
        st("Sparks", 0.03, 0.62, shader(p_streak(f"{pos} - 0.05", f"{pos} + 0.07", "0.05", P["hot"], f"{E(0.0, 0.1, 0.5, 1.0)} * {band}")), count=14),
        st("Ridges", 0.18, 1.1, shader(trail)),
        st("Decay", 0.45, 1.2, shader(p_dot(f"cos({H(1)} * 6.28) * lerp({inner} + 0.06, 0.95, {H(2)})",
                                            f"sin({H(1)} * 6.28) * lerp({inner} + 0.06, 0.95, {H(2)})",
                                            "0.03", P["glow"], f"{E(0.0, 0.15, 0.6, 1.0)} * (0.6 + 0.4 * sin(t * 16.0 + {H(3)} * 6.28))")), count=14),
    ]


# ── The 15 moves ───────────────────────────────────────────────────────────────────────────────────
# (family, zone palette, motif, ground kind, ground variant, ring inner ratio, extra looks)
# Ring inner ratio = (inner + 0.55) / (outer - 0.55) on the scaled Roster footprint.

MOVES = [
    ("braceRam", "bulwark", "shield", "lane", "furrows", None),
    ("plateRebound", "bulwark", "shield", "disc", "slabs", None),
    ("buttressDrive", "bulwark", "shield", "lane", "wall", None),
    ("counterweight", "bulwark", "weight", "disc", "crater", None),
    ("twinPress", "bulwark", "press", "lane", "furrows", None),
    ("pointerCast", "meridian", "star", "lane", "line", None),
    ("surveyRing", "meridian", "orbit", "ring", "ticks", 0.386),
    ("meridianSight", "meridian", "star", "lane", "beam", None),
    ("steppedOrbit", "meridian", "orbit", "ring", "steps", 0.448),
    ("fallingMarkers", "meridian", "star", "disc", "facets", None),
    ("sealThrust", "seal", "seal", "lane", "track", None),
    ("twinStamps", "seal", "seal", "disc", "glyph", None),
    ("sealCleave", "seal", "seal", "lane", "cleave", None),
    ("recedingCrown", "seal", "crown", "ring", "inward", 0.365),
    ("closingSeal", "seal", "seal", "disc", "broad", None),
]


def build():
    out = {}
    for family, palette, motif, kind, variant, inner in MOVES:
        P = PALETTES[palette]
        if kind == "lane":
            ground = lane_ground(P, motif, variant)
        elif kind == "ring":
            ground = ring_ground(P, motif, variant, f"{inner:.3f}")
        else:
            ground = disc_ground(P, motif, variant)
        looks = {
            "source": source_look(P, motif),
            "crest": crest_look(P, motif),
            "ground": ground,
            "impact": impact_look(P, motif),
        }
        if family == "closingSeal":
            looks["groundLane"] = lane_ground(P, motif, "wheel")
        out[family] = {"palette": palette, "motif": motif, "kind": kind, "variant": variant, "inner": inner, "looks": looks}
    return out


FAMILIES = build()
ORDER = [m[0] for m in MOVES]


def duration(look):
    return DURATION["ground" if look.startswith("ground") else look]


def stage_count():
    return sum(len(stages) for fam in FAMILIES.values() for stages in fam["looks"].values())


if __name__ == "__main__":
    systems = sum(len(f["looks"]) for f in FAMILIES.values())
    print(f"{len(FAMILIES)} families, {systems} systems, {stage_count()} emitters")
    for name, fam in FAMILIES.items():
        print(name, {look: [s['name'] + (f"x{s['count']}" if s['count'] > 1 else "") for s in stages] for look, stages in fam["looks"].items()})
