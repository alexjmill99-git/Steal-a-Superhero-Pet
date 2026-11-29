"""Energy library: multi-emitter Niagara recipes for beams, bolts, charge orbs, plasma shells and starbursts.

Three passes per system (ability_niagara.PASSES): core is the white-hot centre and stays untinted; emissive is
the tintable body (white and grey values, tinted with the species palette's saturated colour in Roblox);
dark is the near-black outline or soot accent, alpha blended (law 5). Frame conventions match impact_lib.py:
+-100 uu side views (Y across, Z up). Strips are 400 x 100 uu (1024 x 256 px) and tile along U: every
ribbon path is periodic in Y with period 400 so the cropped strip wraps seamlessly on a Roblox Beam.
"""

from ability_niagara import (R, H, rng, num, ramp, smooth, envelope, colour, grey, size2, sphere_dir, hemi_dir,
                             ring_dir, cone_dir)

WHITE = (1.0, 1.0, 1.0)
BODY = (0.82, 0.82, 0.82)
INK = grey(0.035)
TAU = 6.283185


def ease_out(t, power=2.5):
    return f"(1.0 - pow(1.0 - saturate({t}), {num(power)}))"


RECIPES = {}

# 1. Starburst: release or contact peak. White star flash and hot dot (core), tintable rays, glow and sparks
# (body), a near-black outline ring just outside the glow (dark).
RECIPES["Starburst"] = {
    "seed": 3101, "view_width": 250.0, "duration": 0.6, "layout": "hero", "frames": 32, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"],
    "use": "Release flash and contact peak for E, R and Q; both ends of a beam (Fresh 38:30).",
    "emitters": [
        {"name": "Flash", "pass": "core", "shape": "star", "bursts": [(0.0, 1)], "life": (0.22, 0.22),
         "size": size2([(0, 0.3), (0.12, 1.0), (1, 0.5)], 165, 165),
         "color": colour([(0, WHITE)], envelope(0.04, 0.3))},
        {"name": "HotDot", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (0.36, 0.36),
         "size": size2([(0, 0.8), (0.2, 1.0), (1, 0.4)], 54, 54),
         "color": colour([(0, WHITE)], envelope(0.03, 0.4))},
        {"name": "Glow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.45, 0.45),
         "size": size2([(0, 0.55), (0.25, 1.0), (1, 1.1)], 180, 180),
         "color": colour([(0, BODY)], envelope(0.05, 0.3, 0.9))},
        {"name": "Rays", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 18)], "life": (0.26, 0.36),
         "align": "velocity", "pos": f"{ring_dir(4)}.zxy * 10.0",
         "vel": f"{ring_dir(4)}.zxy * {rng(7, 160, 260)}", "drag": 3.0,
         "size": size2([(0, 0.6), (0.2, 1.0), (1, 0.2)], 7.0, 11.0, stretch=(70, 120)),
         "color": colour([(0, WHITE), (1, BODY)], envelope(0.03, 0.4))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.01, 70)], "life": (0.28, 0.55),
         "align": "velocity", "pos": f"{sphere_dir(4)} * 8.0",
         "vel": f"({sphere_dir(4)} * float3(0.35, 1, 1)) * {rng(7, 280, 560)}", "drag": 2.2, "gravity": -160,
         "size": size2([(0, 1), (1, 0.25)], 2.5, 4.0, stretch=(16, 36)),
         "color": colour([(0, WHITE)], envelope(0.02, 0.55))},
        {"name": "Outline", "pass": "dark", "shape": "ringthin", "bursts": [(0.03, 1)], "life": (0.42, 0.42),
         "size": f"float2(1, 1) * (90.0 + 105.0 * {ease_out('Particles.NormalizedAge', 2.0)})",
         "color": colour([(0, INK)], envelope(0.06, 0.35, 0.8))},
    ],
}

# 2. ChargeOrb (loop, 1.0 s): motes spiral inward on analytic periodic paths, a swirl ring turns, the white core
# pulses and a dark rim shell breathes against it. Seamless at the loop seam.
_P = 1.0
_ph = f"frac(Emitter.Age / {num(_P)} + {R(5)})"
_rr = f"(78.0 * (1.0 - {_ph}) + 8.0)"
_ang = f"({R(6)} * {TAU} + {_ph} * 4.2)"
_mdir = f"float3(0.25 * sin({_ang} + {R(9)} * 3.0), cos({_ang}), sin({_ang}))"
RECIPES["ChargeOrb"] = {
    "seed": 3203, "duration": 1.0, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"], "loop": _P, "loop_start": 2.0,
    "use": "CHARGE wind-up held on the socket; loops (FlipbookMode Loop, 64 frames per second).",
    "emitters": [
        {"name": "Core", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (99, 99),
         "size": f"float2(1, 1) * (46.0 + 9.0 * sin(Emitter.Age * {num(TAU / _P * 2)}))",
         "color": colour([(0, WHITE)], "1.0")},
        {"name": "Shell", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (99, 99),
         "size": f"float2(1, 1) * (120.0 + 14.0 * sin(Emitter.Age * {num(TAU / _P * 2)} + 0.6))",
         "color": colour([(0, BODY)], "0.75")},
        {"name": "Motes", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 56)], "life": (99, 99),
         "align": "velocity", "pos": "float3(0, 0, 0)",
         "update": [("Particles.Position", "position", f"{_mdir} * {_rr}"),
                    ("Particles.Velocity", "vec3", f"-{_mdir} * 100.0")],
         "size": f"float2({rng(3, 2.5, 4.5)}, {rng(4, 10, 22)}) * saturate((1.0 - {_ph}) * 6.0) * saturate({_ph} * 8.0)",
         "color": colour([(0, WHITE)], "0.95")},
        {"name": "Swirl", "pass": "emissive", "shape": "ringthin", "bursts": [(0.0, 2)], "life": (99, 99),
         "spin": 0, "update": [("Particles.SpriteRotation", "float", f"Emitter.Age * {num(360 / _P)} * ({R(3)} > 0.5 ? 1.0 : -1.0)")],
         "size": f"float2(1, 1) * lerp(70.0, 96.0, {R(3)})",
         "color": colour([(0, WHITE)], "0.7")},
        {"name": "Rim", "pass": "dark", "shape": "ringthin", "bursts": [(0.0, 1)], "life": (99, 99),
         "size": f"float2(1, 1) * (138.0 + 10.0 * sin(Emitter.Age * {num(TAU / _P * 2)} + 0.6))",
         "color": colour([(0, INK)], "0.75")},
    ],
}

# 3. PlasmaShell: a full sphere of plasma bursts outward, broken up by noise, bright at the silhouette; an inner
# white flash; a dark smoke shell inside and a dark outline outside give it value contrast.
def _sphere_shell(name, pass_name, delay, life, r1, count, alpha, k, tint, size=(13.0, 22.0), rim_pow=2.5):
    d = "Particles.ShellDir"
    r = f"({num(r1)} * {ease_out('Particles.NormalizedAge', 2.4)} + 6.0)"
    rim = f"(0.12 + 0.88 * pow(1.0 - abs({d}.x), {num(rim_pow)}))"
    breakup = f"saturate(0.35 + 0.9 * sin(dot({d}, float3(7.1, 5.3, 6.7)) + Particles.NormalizedAge * 5.0 + {R(k + 9)} * 2.0))"
    return {"name": name, "pass": pass_name, "shape": "soft", "gpu": True, "bursts": [(delay, count)],
            "life": (life, life), "spawn": [("Particles.ShellDir", "vec3", sphere_dir(k))],
            "update": [("Particles.Position", "position", f"{d} * {r}")],
            "size": size2([(0, 1.0), (1, 0.55)], size[0], size[1], k=k + 5),
            "color": colour([(0, tint)], f"{rim} * {breakup} * {envelope(0.04, 0.45, alpha)}")}


RECIPES["PlasmaShell"] = {
    "seed": 3307, "duration": 0.8, "layout": "hero", "frames": 32, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"],
    "use": "NOVA and resonant burst body (Echowing E: nested shells; tint violet). Sphere of nested shells.",
    "emitters": [
        _sphere_shell("Shell", "emissive", 0.0, 0.55, 88.0, 700, 1.0, 11, BODY),
        _sphere_shell("InnerShell", "emissive", 0.07, 0.55, 66.0, 420, 0.7, 23, BODY),
        _sphere_shell("WhiteRim", "core", 0.0, 0.42, 90.0, 360, 1.0, 11, WHITE, size=(9.0, 15.0), rim_pow=5.0),
        {"name": "Flash", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (0.25, 0.25),
         "size": size2([(0, 0.6), (0.2, 1.0), (1, 0.8)], 110, 110),
         "color": colour([(0, WHITE)], envelope(0.04, 0.3))},
        {"name": "InnerSmoke", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.02, 30)],
         "life": (0.5, 0.7), "pos": f"{sphere_dir(4)} * 10.0",
         "vel": f"{sphere_dir(4)} * {rng(7, 90, 140)}", "drag": 2.5, "spin": 30,
         "size": size2([(0, 0.5), (1, 1.0)], 30, 50),
         "color": colour([(0, grey(0.14))], envelope(0.1, 0.5, 0.32))},
        {"name": "Outline", "pass": "dark", "shape": "ringthin", "bursts": [(0.02, 1)], "life": (0.55, 0.55),
         "size": f"float2(1, 1) * (30.0 + 165.0 * {ease_out('Particles.NormalizedAge', 2.4)})",
         "color": colour([(0, INK)], envelope(0.05, 0.4, 0.85))},
    ],
}

# 4. RingPulse: four sonic rings expand in sequence (camera facing), white lips on the first two, dark rings
# trailing each one; motes ride the rings. Sonic scream, resonance, a bell toll.
def _ring(name, pass_name, shape, delay, life, s0, s1, alpha, tint):
    return {"name": name, "pass": pass_name, "shape": shape, "bursts": [(delay, 1)], "life": (life, life),
            "size": f"float2(1, 1) * ({num(s0)} + {num(s1 - s0)} * {ease_out('Particles.NormalizedAge', 2.2)})",
            "color": colour([(0, tint)], envelope(0.05, 0.4, alpha))}


RECIPES["RingPulse"] = {
    "seed": 3409, "view_width": 230.0, "duration": 0.85, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"],
    "use": "Sonic rings (Echowing M1 clap, E inhale and Q scream) and bell tolls (Sevenbell); face the camera or lay flat.",
    "emitters": [
        _ring("Ring1", "emissive", "ring", 0.0, 0.5, 20, 192, 1.0, BODY),
        _ring("Ring2", "emissive", "ring", 0.09, 0.5, 16, 170, 0.85, BODY),
        _ring("Ring3", "emissive", "ringthin", 0.18, 0.5, 14, 150, 0.75, BODY),
        _ring("Ring4", "emissive", "ringthin", 0.27, 0.5, 12, 130, 0.6, BODY),
        _ring("Lip1", "core", "ringthin", 0.0, 0.42, 22, 190, 1.0, WHITE),
        _ring("Lip2", "core", "ringthin", 0.09, 0.42, 18, 168, 0.85, WHITE),
        _ring("Shadow1", "dark", "ringthin", 0.03, 0.5, 18, 178, 0.8, INK),
        _ring("Shadow2", "dark", "ringthin", 0.12, 0.5, 14, 156, 0.65, INK),
        {"name": "Motes", "pass": "emissive", "shape": "soft", "gpu": True, "bursts": [(0.0, 60)], "life": (0.4, 0.6),
         "pos": f"{ring_dir(4)}.zxy * 10.0",
         "vel": f"{ring_dir(4)}.zxy * {rng(7, 300, 380)}", "drag": 2.6,
         "size": size2([(0, 1), (1, 0.4)], 3.0, 5.5),
         "color": colour([(0, WHITE)], envelope(0.05, 0.5, 0.9))},
        {"name": "Burst", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (0.2, 0.2),
         "size": size2([(0, 0.6), (0.3, 1.0), (1, 0.8)], 60, 60),
         "color": colour([(0, WHITE)], envelope(0.05, 0.3))},
    ],
}

# 5. EnergyImpact: contact burst with a hot core, sparks, glow, a shock ring, dark soot and a dark outline.
RECIPES["EnergyImpact"] = {
    "seed": 3511, "view_width": 240.0, "duration": 0.65, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"],
    "use": "Contact burst for energy hits (beam ends, bolt strikes, blasts); plant at each confirmed hit.",
    "emitters": [
        {"name": "Core", "pass": "core", "shape": "star", "bursts": [(0.0, 1)], "life": (0.2, 0.2),
         "size": size2([(0, 0.4), (0.15, 1.0), (1, 0.5)], 120, 120),
         "color": colour([(0, WHITE)], envelope(0.04, 0.3))},
        {"name": "Glow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.4, 0.4),
         "size": size2([(0, 0.6), (0.3, 1.0), (1, 1.15)], 150, 150),
         "color": colour([(0, BODY)], envelope(0.05, 0.25, 0.85))},
        {"name": "Ring", "pass": "emissive", "shape": "ring", "bursts": [(0.02, 1)], "life": (0.4, 0.4),
         "size": f"float2(1, 1) * (24.0 + 160.0 * {ease_out('Particles.NormalizedAge', 2.4)})",
         "color": colour([(0, BODY)], envelope(0.05, 0.35, 0.9))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 90)], "life": (0.25, 0.55),
         "align": "velocity", "pos": f"{sphere_dir(4)} * 6.0",
         "vel": f"({sphere_dir(4)} * float3(0.35, 1, 1)) * {rng(7, 240, 600)}", "drag": 2.4, "gravity": -260,
         "size": size2([(0, 1), (1, 0.25)], 2.5, 4.5, stretch=(16, 40)),
         "color": colour([(0, WHITE), (1, BODY)], envelope(0.02, 0.55))},
        {"name": "Soot", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.03, 14)],
         "life": (0.4, 0.6), "pos": f"{sphere_dir(4)} * 10.0 + float3(10, 0, 0)",
         "vel": f"({sphere_dir(4)} * float3(0.2, 1, 0.8)) * {rng(7, 60, 140)}", "drag": 3.6, "spin": 30,
         "size": size2([(0, 0.5), (1, 1.0)], 40, 66),
         "color": colour([(0, grey(0.14))], envelope(0.1, 0.45, 0.8))},
        {"name": "Outline", "pass": "dark", "shape": "ringthin", "bursts": [(0.04, 1)], "life": (0.42, 0.42),
         "size": f"float2(1, 1) * (30.0 + 168.0 * {ease_out('Particles.NormalizedAge', 2.4)})",
         "color": colour([(0, INK)], envelope(0.05, 0.35, 0.8))},
    ],
}


# 6. BoltStrike: a branching bolt strikes the floor three times (restrikes reshape it). One ribbon set per
# restrike; branches split from the trunk; zero-width ends bridge the lines invisibly.
def _bolt_points(z_top, z_bot, k_salt):
    """Jagged path for a ribbon particle: u in [0,1] down the bolt, restrike index s, line index b."""
    u = "Particles.U"
    s = "Particles.Strike"
    b = "Particles.Line"
    seed = f"({s} * 3.7 + {b} * 11.3 + {num(k_salt)})"
    # trunk: x=0, y jagged; branches: leave the trunk at u0 and veer sideways
    jag = (f"(9.0 * sin({u} * 13.0 + {H(seed, 1)} * 6.28) + 5.0 * sin({u} * 29.0 + {H(seed, 2)} * 6.28)"
           f" + 2.5 * sin({u} * 61.0 + {H(seed, 3)} * 6.28))")
    side = f"(({H(seed, 4)} - 0.5) * 2.0)"
    branch_off = f"({b} > 0.5 ? (({u}) * {side} * 70.0) : 0.0)"
    u0 = f"({b} > 0.5 ? lerp(0.25, 0.6, {H(seed, 5)}) : 0.0)"
    ulen = f"({b} > 0.5 ? lerp(0.25, 0.4, {H(seed, 6)}) : 1.0)"
    z = f"({num(z_top)} + ({num(z_bot)} - {num(z_top)}) * ({u0} + {u} * {ulen}))"
    return f"float3(0.0, {jag} * ({b} > 0.5 ? 0.6 : 1.0) + {branch_off}, {z})"


def _bolt(name, pass_name, shape, width, alpha, tint, strikes, per_line=40, lines=4):
    bursts = [(t, per_line * lines) for t in strikes]
    strike_idx = " + ".join(f"(Emitter.Age >= {num(t - 0.001)} ? 1.0 : 0.0)" for t in strikes[1:]) or "0.0"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape, "bursts": bursts,
            "life": (0.09, 0.11),
            "spawn": [("Particles.Strike", "float", f"({strike_idx})"),
                      ("Particles.Line", "float", f"floor({R(21)} * {num(lines)})"),
                      ("Particles.U", "float", R(22))],
            "pos": _bolt_points(96.0, -80.0, 0.0),
            "width": f"{num(width)} * pow(saturate(sin(Particles.U * 3.1416)), 0.35) * (Particles.Line > 0.5 ? 0.55 : 1.0) * step(0.02, Particles.U) * step(Particles.U, 0.98)",
            "link": "Particles.Strike * 10000.0 + Particles.Line * 1000.0 + Particles.U * 100.0",
            "color": colour([(0, tint)], f"{num(alpha)} * (1.0 - {smooth(0.6, 1.0, 'Particles.NormalizedAge')})")}


_strikes = [0.0, 0.12, 0.24]
RECIPES["BoltStrike"] = {
    "seed": 3613, "duration": 0.55, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["core", "emissive", "dark"],
    "use": "PILLAR bolt from the sky (Sevenbell F, Q ring of bolts); scale to 40 studs tall, plant on the floor.",
    "emitters": [
        _bolt("Trunk", "core", "ribbonhard", 3.2, 1.0, WHITE, _strikes),
        _bolt("Glow", "emissive", "ribbon", 13.0, 0.75, BODY, _strikes),
        _bolt("Ink", "dark", "ribbonhard", 6.0, 0.85, INK, _strikes),
        {"name": "GroundFlash", "pass": "core", "shape": "soft", "bursts": [(t, 1) for t in _strikes], "life": (0.1, 0.12),
         "pos": "float3(0, 0, -76.0)", "size": size2([(0, 1), (1, 0.7)], 60, 70),
         "color": colour([(0, WHITE)], envelope(0.1, 0.4))},
        {"name": "GroundGlow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.5, 0.5),
         "pos": "float3(0, 0, -74.0)", "size": size2([(0, 0.7), (0.2, 1.0), (1, 1.1)], 130, 130),
         "color": colour([(0, BODY)], envelope(0.04, 0.3, 0.8))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(t, 30) for t in _strikes],
         "life": (0.2, 0.4), "align": "velocity", "pos": "float3(0, 0, -76.0)",
         "vel": f"{cone_dir(7, 'z', 70)} * {rng(9, 220, 460)}", "gravity": -700, "drag": 1.5,
         "size": size2([(0, 1), (1, 0.3)], 2.5, 4.0, stretch=(14, 30)),
         "color": colour([(0, WHITE)], envelope(0.02, 0.5))},
        {"name": "Scorch", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.02, 16)],
         "life": (0.4, 0.55), "pos": f"{ring_dir(4)} * {rng(5, 2, 14)} + float3(0, 0, -74.0)",
         "vel": f"{ring_dir(4, 0.5)} * {rng(7, 50, 120)}", "drag": 3.0, "spin": 30,
         "size": size2([(0, 0.4), (1, 1.0)], 26, 46),
         "color": colour([(0, grey(0.12))], envelope(0.1, 0.45, 0.75))},
    ],
}

# 7. SparkShower: a fountain of velocity-aligned GPU sparks thrown up and falling, hot heads (core), with a dark
# puff at the source.
RECIPES["SparkShower"] = {
    "seed": 3717, "view_width": 250.0, "duration": 0.9, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.75),
    "passes": ["core", "emissive", "dark"],
    "use": "Spark fountain at a struck weapon, an arc landing or a crit; scatter several per hit.",
    "emitters": [
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 600, "window": (0.0, 0.22),
         "life": (0.35, 0.65), "align": "velocity", "pos": "float3(0, 0, -50.0)",
         "vel": f"{cone_dir(7, 'z', 55)} * {rng(9, 260, 520)}", "gravity": -900, "drag": 0.8,
         "size": size2([(0, 1), (1, 0.3)], 2.0, 3.6, stretch=(12, 30)),
         "color": colour([(0, WHITE), (1, BODY)], envelope(0.02, 0.6))},
        {"name": "Heads", "pass": "core", "shape": "soft", "gpu": True, "bursts": [(0.0, 24)], "life": (0.3, 0.5),
         "pos": "float3(0, 0, -50.0)", "vel": f"{cone_dir(7, 'z', 50)} * {rng(9, 300, 480)}", "gravity": -900,
         "size": size2([(0, 1), (1, 0.4)], 5.0, 8.0), "color": colour([(0, WHITE)], envelope(0.02, 0.5))},
        {"name": "Pop", "pass": "core", "shape": "star", "bursts": [(0.0, 1)], "life": (0.14, 0.14),
         "pos": "float3(0, 0, -50.0)", "size": size2([(0, 0.5), (0.2, 1.0), (1, 0.6)], 70, 70),
         "color": colour([(0, WHITE)], envelope(0.05, 0.3))},
        {"name": "Puff", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.01, 8)], "life": (0.4, 0.6),
         "pos": f"{sphere_dir(4)} * 6.0 + float3(10, 0, -50.0)", "vel": f"{sphere_dir(4)} * {rng(7, 40, 90)} + float3(0, 0, 40)",
         "drag": 3.0, "spin": 30, "size": size2([(0, 0.5), (1, 1.0)], 26, 44),
         "color": colour([(0, grey(0.16))], envelope(0.1, 0.45, 0.7))},
    ],
}

# 8. MuzzleFlare: the beam source and end flare: white star and an anamorphic streak (core), glow, a ring and
# short sparks (body), a dark ring (dark).
RECIPES["MuzzleFlare"] = {
    "seed": 3819, "duration": 0.4, "layout": "hero", "frames": 16, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"],
    "use": "Flash at both ends of a BEAM and at a projectile launch; 0.4 s.",
    "emitters": [
        {"name": "Star", "pass": "core", "shape": "star", "bursts": [(0.0, 1)], "life": (0.2, 0.2),
         "size": size2([(0, 0.4), (0.15, 1.0), (1, 0.6)], 120, 120), "color": colour([(0, WHITE)], envelope(0.05, 0.3))},
        {"name": "Streak", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (0.24, 0.24),
         "size": f"float2(190.0, 12.0) * {ramp([(0, 0.4), (0.15, 1.0), (1, 0.7)])}", "rot": 0.0,
         "color": colour([(0, WHITE)], envelope(0.05, 0.3, 0.9))},
        {"name": "Glow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.32, 0.32),
         "size": size2([(0, 0.6), (0.25, 1.0), (1, 1.1)], 130, 130), "color": colour([(0, BODY)], envelope(0.05, 0.3, 0.9))},
        {"name": "Ring", "pass": "emissive", "shape": "ringthin", "bursts": [(0.02, 1)], "life": (0.3, 0.3),
         "size": f"float2(1, 1) * (20.0 + 120.0 * {ease_out('Particles.NormalizedAge', 2.4)})",
         "color": colour([(0, BODY)], envelope(0.05, 0.35, 0.9))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 40)], "life": (0.15, 0.3),
         "align": "velocity", "pos": f"{sphere_dir(4)} * 4.0",
         "vel": f"({sphere_dir(4)} * float3(0.3, 1, 1)) * {rng(7, 300, 520)}", "drag": 3.0,
         "size": size2([(0, 1), (1, 0.3)], 2.0, 3.5, stretch=(14, 30)), "color": colour([(0, WHITE)], envelope(0.02, 0.5))},
        {"name": "Shadow", "pass": "dark", "shape": "ringthin", "bursts": [(0.03, 1)], "life": (0.3, 0.3),
         "size": f"float2(1, 1) * (26.0 + 128.0 * {ease_out('Particles.NormalizedAge', 2.4)})",
         "color": colour([(0, INK)], envelope(0.05, 0.35, 0.75))},
    ],
}


# 9. ArcCrawl (loop, 0.8 s): short arcs crawl along a horizontal band, re-forming every 0.1 s on a periodic
# schedule (eight shapes per loop) with a dark ink line under each.
def _arc(name, pass_name, shape, width, alpha, tint, starts):
    seed = "(fmod(floor(Emitter.Age * 10.0 + 0.01), 8.0) * 5.3 + Particles.Line * 1.9)"
    u = "Particles.U"
    length = f"lerp(26.0, 54.0, {H(seed, 2)})"
    y0 = f"(({H(seed, 1)} - 0.5) * 100.0 - 0.5 * {length})"
    jag = f"(5.0 * sin({u} * 17.0 + {H(seed, 3)} * 6.28) + 3.0 * sin({u} * 37.0 + {H(seed, 4)} * 6.28))"
    arch = f"(sin({u} * 3.1416) * lerp(8.0, 22.0, {H(seed, 5)}))"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape,
            "bursts": [(t, 5 * 30) for t in starts], "life": (0.1, 0.1),
            "spawn": [("Particles.Line", "float", f"floor({R(21)} * 5.0)"), ("Particles.U", "float", R(22)),
                      ("Particles.Slot", "float", "floor(Emitter.Age * 10.0 + 0.01)")],
            "pos": f"float3(0.0, {y0} + {u} * {length}, {jag} + {arch} - 8.0)",
            "width": f"{num(width)} * pow(saturate(sin({u} * 3.1416)), 0.4) * step(0.02, Particles.U) * step(Particles.U, 0.98)",
            "link": "Particles.Slot * 10000.0 + Particles.Line * 1000.0 + Particles.U * 100.0",
            "color": colour([(0, tint)], num(alpha))}


_arc_starts = [round(i * 0.1, 3) for i in range(30)]
RECIPES["ArcCrawl"] = {
    "seed": 3921, "duration": 0.8, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"], "loop": 0.8, "loop_start": 1.6 + 0.0005,
    "use": "Lightning crawling on a weapon, a ring or a wall; loops (FlipbookMode Loop, 80 frames per second).",
    "emitters": [
        _arc("Arcs", "core", "ribbonhard", 2.2, 1.0, WHITE, _arc_starts),
        _arc("ArcGlow", "emissive", "ribbon", 9.0, 0.7, BODY, _arc_starts),
        _arc("ArcInk", "dark", "ribbonhard", 4.5, 0.8, INK, _arc_starts),
        {"name": "Band", "pass": "emissive", "shape": "soft", "bursts": [(0.0, 1)], "life": (99, 99),
         "pos": "float3(0, 0, -6.0)", "size": "float2(190.0, 34.0)", "rot": 0.0,
         "color": colour([(0, BODY)], f"0.22 + 0.08 * sin(Emitter.Age * {num(TAU / 0.8 * 2)})")},
    ],
}

# 10. EnergyMotes: the lingering tail of an energy move, motes drifting up and out and twinkling.
RECIPES["EnergyMotes"] = {
    "seed": 4023, "duration": 1.6, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.7),
    "passes": ["core", "emissive", "dark"],
    "use": "Tail motes after any energy move; outlives the release (law 6).",
    "emitters": [
        {"name": "Motes", "pass": "emissive", "shape": "soft", "gpu": True, "bursts": [(0.0, 60)], "life": (1.0, 1.55),
         "pos": f"{sphere_dir(4)} * {rng(5, 4, 40)} + float3(0, 0, -30.0)",
         "vel": f"{sphere_dir(4)} * {rng(7, 30, 90)} + float3(0, 0, {rng(8, 40, 90)})", "drag": 1.2,
         "curl": (90.0, 0.03),
         "size": size2([(0, 1), (1, 0.3)], 3.0, 6.0),
         "color": colour([(0, WHITE), (1, BODY)], f"{envelope(0.06, 0.5)} * (0.6 + 0.4 * sin(Particles.Age * 30.0 + {R(9)} * 6.28))")},
        {"name": "Glints", "pass": "core", "shape": "star", "gpu": True, "bursts": [(0.05, 10)], "life": (0.5, 1.0),
         "pos": f"{sphere_dir(4)} * {rng(5, 10, 50)} + float3(0, 0, -20.0)", "vel": "float3(0, 0, 40.0)",
         "size": size2([(0, 0.2), (0.3, 1.0), (1, 0.1)], 10, 18),
         "color": colour([(0, WHITE)], envelope(0.2, 0.4))},
        {"name": "Haze", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.0, 6)], "life": (1.2, 1.5),
         "pos": f"{sphere_dir(4)} * 18.0 + float3(14, 0, -30.0)", "vel": "float3(0, 0, 30.0)", "spin": 12,
         "size": size2([(0, 0.6), (1, 1.0)], 60, 90), "color": colour([(0, grey(0.14))], envelope(0.2, 0.4, 0.45))},
    ],
}


# -- Strips for Roblox Beams (1024 x 256, tile along U) ----------------------------------------------------------
# A strip view is 400 uu across (ortho width 400) and 100 uu tall. Ribbons span y in [-280, 280]; every path is
# periodic in y with period 400, so the crop wraps. Particles: one burst, positions from Particles.U in [0, 1].
def _strip_line(name, pass_name, shape, width, alpha, tint, z_expr, x_expr="0.0", lines=1, extra_link=""):
    y = "(-280.0 + 560.0 * Particles.U)"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape, "bursts": [(0.0, 260 * lines)],
            "life": (99, 99),
            "spawn": [("Particles.U", "float", R(22)), ("Particles.Line", "float", f"floor({R(21)} * {num(lines)})")],
            "pos": f"float3({x_expr}, {y}, {z_expr})",
            "width": f"{num(width)} * saturate((1.0 - abs(Particles.U * 2.0 - 1.0)) * 12.0) * step(0.02, Particles.U) * step(Particles.U, 0.98)",
            "link": "Particles.Line * 1000.0 + Particles.U * 100.0",
            "color": colour([(0, tint)], num(alpha)), "facing": "Screen"}


def _wave(amp, cycles, phase, line=None):
    y = "(-280.0 + 560.0 * Particles.U)"
    ph = f"({num(phase)} + {line} * 2.1)" if line else num(phase)
    return f"({num(amp)} * sin({y} * {TAU * cycles / 400.0:.6f} + {ph}))"


RECIPES["BeamStrip"] = {
    "seed": 4125, "duration": 0.05, "layout": "strip", "strip": (1024, 256), "view_width": 400.0, "frames": 1,
    "ages": [0.05], "view": "side", "pivot": (0.0, 0.5), "passes": ["core", "emissive", "dark"],
    "use": "Beam body texture: Roblox Beam, TextureMode Wrap, TextureSpeed 1-3, core narrower, dark wider.",
    "emitters": [
        _strip_line("Core", "core", "ribbon", 16.0, 1.0, WHITE, _wave(1.5, 3, 0.0)),
        _strip_line("Strands", "emissive", "ribbon", 12.0, 0.75, BODY,
                    f"({_wave(12.0, 2, 0.3, 'Particles.Line')} + {_wave(5.0, 5, 1.1, 'Particles.Line')})", lines=3),
        _strip_line("Body", "emissive", "ribbon", 58.0, 0.55, BODY, _wave(3.0, 1, 0.7)),
        _strip_line("EdgeInk", "dark", "ribbonhard", 3.0, 0.8, INK,
                    f"(Particles.Line > 0.5 ? 1.0 : -1.0) * (30.0 + {_wave(3.0, 4, 0.4, 'Particles.Line')})", lines=2),
    ],
}


def _bolt_strip(name, pass_name, shape, width, alpha, tint, salt):
    y = "(-280.0 + 560.0 * Particles.U)"
    v = "floor(Emitter.Age * 20.0 + 0.05)"   # variant: changes every 0.05 s
    terms = []
    for i, (cyc, amp) in enumerate([(2, 14.0), (5, 7.0), (11, 4.0), (23, 2.0)]):
        terms.append(f"{num(amp)} * sin({y} * {TAU * cyc / 400.0:.6f} + {H(f'{v} * 3.3 + Particles.Line * 7.7 + {i}.0 + {salt}', i)} * 6.2832)")
    z = f"(({' + '.join(terms)}) * (Particles.Line > 0.5 ? 0.6 : 1.0) + (Particles.Line > 0.5 ? (Particles.Line > 1.5 ? 22.0 : -22.0) : 0.0))"
    line = _strip_line(name, pass_name, shape, width, alpha, tint, z, lines=3)
    line["bursts"] = [(round(t * 0.05, 3), 260 * 3) for t in range(4)]
    line["life"] = (0.049, 0.049)
    line["spawn"] = line["spawn"] + [("Particles.Variant", "float", v)]
    line["link"] = "Particles.Variant * 10000.0 + Particles.Line * 1000.0 + Particles.U * 100.0"
    line["width"] = f"{num(width)} * (Particles.Line > 0.5 ? 0.5 : 1.0) * saturate((1.0 - abs(Particles.U * 2.0 - 1.0)) * 12.0) * step(0.02, Particles.U) * step(Particles.U, 0.98)"
    return line


RECIPES["BoltStrip"] = {
    "seed": 4227, "duration": 0.2, "layout": "strip", "strip": (1024, 256), "view_width": 400.0, "frames": 4,
    "ages": [0.025, 0.075, 0.125, 0.175], "view": "side", "pivot": (0.0, 0.5), "passes": ["core", "emissive", "dark"],
    "use": "Lightning beam (CHAIN arcs, Sevenbell M1 crawl, cages): swap the four variants at 20 Hz on a Beam.",
    "emitters": [
        _bolt_strip("Bolt", "core", "ribbonhard", 4.0, 1.0, WHITE, 0),
        _bolt_strip("BoltGlow", "emissive", "ribbon", 16.0, 0.7, BODY, 0),
        _bolt_strip("BoltInk", "dark", "ribbonhard", 8.0, 0.85, INK, 0),
    ],
}


def _tunnel_ring(name, pass_name, shape, s, alpha, tint):
    # Eight ellipses (rings seen at an angle) every 50 uu; one burst per 1/240 s capture tick, offset half a tick so
    # each lands in its own tick whichever end of the tick Emitter.Age reports. Sprite rotation pinned to 0 (the
    # Fountain template randomises it).
    idx = "floor(Emitter.Age * 240.0 + 0.5)"
    return {"name": name, "pass": pass_name, "shape": shape,
            "bursts": [(round((i + 0.5) / 240.0, 6), 1) for i in range(8)],
            "life": (99, 99), "spawn": [("Particles.Idx", "float", idx), ("Particles.SpriteRotation", "float", "0.0")],
            "pos": "float3(0, fmod(Particles.Idx * 50.0, 400.0) - 175.0, 0)",
            "size": f"float2({num(s[0])}, {num(s[1])})", "color": colour([(0, tint)], num(alpha))}


RECIPES["RingTunnelStrip"] = {
    "seed": 4329, "duration": 0.0625, "layout": "strip", "strip": (1024, 256), "view_width": 400.0, "frames": 1,
    "ages": [0.0625], "view": "side", "pivot": (0.0, 0.5), "passes": ["core", "emissive", "dark"],
    "use": "Tunnel of rings along a beam (Echowing F Needle note); scroll with TextureSpeed.",
    "emitters": [
        _tunnel_ring("Rings", "emissive", "ring", (30, 92), 0.95, BODY),
        _tunnel_ring("Lips", "core", "ringthin", (26, 86), 1.0, WHITE),
        _tunnel_ring("Shadow", "dark", "ringthin", (34, 98), 0.8, INK),
        _strip_line("Needle", "core", "ribbon", 5.0, 1.0, WHITE, "0.0"),
        _strip_line("Haze", "emissive", "ribbon", 44.0, 0.35, BODY, "0.0"),
    ],
}


def _helix(name, pass_name, shape, width, alpha, tint, strands=2):
    y = "(-280.0 + 560.0 * Particles.U)"
    ang = f"({y} * {TAU * 4 / 400.0:.6f} + Particles.Line * 3.1416)"
    depth = f"(0.45 + 0.55 * (0.5 + 0.5 * cos({ang})))"
    line = _strip_line(name, pass_name, shape, width, alpha, tint, f"(32.0 * sin({ang}))", x_expr=f"(-32.0 * cos({ang}))", lines=strands)
    line["color"] = colour([(0, tint)], f"{num(alpha)} * {depth}")
    return line


RECIPES["HelixStrip"] = {
    "seed": 4431, "duration": 0.05, "layout": "strip", "strip": (1024, 256), "view_width": 400.0, "frames": 1,
    "ages": [0.05], "view": "side", "pivot": (0.0, 0.5), "passes": ["core", "emissive", "dark"],
    "use": "Helix trail (Sevenbell E hammer throw, spiral beams); the near strand is brighter.",
    "emitters": [
        _helix("Strand", "core", "ribbonhard", 3.5, 1.0, WHITE),
        _helix("StrandGlow", "emissive", "ribbon", 15.0, 0.75, BODY),
        _helix("StrandInk", "dark", "ribbonhard", 6.5, 0.7, INK),
    ],
}

ORDER = ["Starburst", "ChargeOrb", "PlasmaShell", "RingPulse", "EnergyImpact", "BoltStrike", "SparkShower",
         "MuzzleFlare", "ArcCrawl", "EnergyMotes", "BeamStrip", "BoltStrip", "RingTunnelStrip", "HelixStrip"]
