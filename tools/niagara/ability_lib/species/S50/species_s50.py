"""S50 Sevenbell species hero systems (pet ability overhaul, Phase 2 pilot): /Game/AbilityLib/Species/S50/NS_<Effect>.

Built with tools/niagara/ability_lib/ability_niagara.py (same frame, passes and materials as energy_lib.py):
side view +-100 uu, Y across, Z up, X depth (negative toward the camera). Passes: core (white-hot, untinted),
emissive (tintable body, tinted storm blue in Roblox), dark (alpha-blended thunderhead navy / soot, law 5).

HammerHelix (E, loop 0.5 s): the thrown hammer's spinning disc of light inside a two-strand lightning helix, with
crackling arcs re-forming every 0.05 s, sparks shed from the rim and a soot wake. Plays attached to the flying
hammer for the whole out-and-back.
Thunderhead (Q, loop 2.0 s): a boiling storm-cloud mass of lit dark smoke, lit from inside by lightning that
flickers through it on a periodic schedule, with forked bolts crawling under its belly. Emitted as a ring of
large particles that piles in from the horizon during the Q wind-up and holds over the field.
"""

from ability_niagara import R, H, rng, num, ramp, smooth, envelope, colour, grey, size2, sphere_dir, ring_dir

WHITE = (1.0, 1.0, 1.0)
BODY = (0.82, 0.82, 0.82)
INK = grey(0.035)
TAU = 6.283185

RECIPES = {}

# ---- HammerHelix ----------------------------------------------------------------------------------------
_HP = 0.5  # loop period


def _strand(name, pass_name, shape, width, alpha, tint, line):
    """One helix strand as a ribbon of 64 persistent points; the phase advances one full turn per loop."""
    u = "Particles.U"
    y = f"(({u}) * 190.0 - 95.0)"
    phase = f"(Emitter.Age * {num(TAU / _HP)} + {num(line * 3.14159)})"
    ang = f"({y} * {num(TAU / 95.0)} + {phase})"
    radius = f"(38.0 * (0.55 + 0.45 * sin({u} * 3.1416)))"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape, "bursts": [(0.0, 64)],
            "life": (99, 99),
            "spawn": [("Particles.U", "float", "(floor(Particles.MaterialRandom * 64.0) + 0.5) / 64.0")],
            "pos": "float3(0, 0, 0)",
            "update": [("Particles.Position", "position", f"float3({radius} * cos({ang}), {y}, {radius} * sin({ang}))")],
            # The near strand (x < 0, toward the camera) is brighter, as in the HelixStrip bake.
            "width": f"{num(width)} * pow(saturate(sin({u} * 3.1416)), 0.5)",
            "link": "Particles.U * 100.0",
            "color": colour([(0, tint)], f"{num(alpha)} * (0.55 + 0.45 * saturate(-cos({ang}) * 0.8 + 0.5))")}


def _crackle(name, pass_name, shape, width, alpha, tint, starts):
    """Short jagged arcs around the disc, re-formed every 0.05 s on a 10-shape cycle (seamless at 0.5 s)."""
    seed = "(fmod(floor(Emitter.Age * 20.0 + 0.01), 10.0) * 4.7 + Particles.Line * 2.3)"
    u = "Particles.U"
    a0 = f"({H(seed, 1)} * 6.2832)"
    span = f"lerp(0.9, 2.0, {H(seed, 2)})"
    ang = f"({a0} + {u} * {span})"
    rad = f"(lerp(20.0, 46.0, {H(seed, 3)}) + 6.0 * sin({u} * 21.0 + {H(seed, 4)} * 6.28) + 3.0 * sin({u} * 47.0))"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape,
            "bursts": [(t, 3 * 24) for t in starts], "life": (0.05, 0.05),
            "spawn": [("Particles.Line", "float", f"floor({R(21)} * 3.0)"), ("Particles.U", "float", R(22)),
                      ("Particles.Slot", "float", "floor(Emitter.Age * 20.0 + 0.01)")],
            "pos": f"float3(-4.0, {rad} * cos({ang}), {rad} * sin({ang}))",
            "width": f"{num(width)} * pow(saturate(sin({u} * 3.1416)), 0.4) * step(0.02, {u}) * step({u}, 0.98)",
            "link": "Particles.Slot * 10000.0 + Particles.Line * 1000.0 + Particles.U * 100.0",
            "color": colour([(0, tint)], num(alpha))}


_crackle_starts = [round(i * 0.05, 3) for i in range(60)]
RECIPES["HammerHelix"] = {
    "seed": 5011, "duration": _HP, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"], "loop": _HP, "loop_start": 2.0 + 0.0005,
    "use": "S50 E Hammer throw: spinning disc of light inside a two-strand lightning helix; loops on the flying hammer.",
    "emitters": [
        # Disc of light: the hammer spun into a blur (two counter-turning rings and a soft white face).
        {"name": "DiscFace", "pass": "core", "shape": "soft", "bursts": [(0.0, 1)], "life": (99, 99),
         "size": f"float2(1, 1) * (62.0 + 6.0 * sin(Emitter.Age * {num(TAU / _HP * 2)}))",
         "color": colour([(0, WHITE)], "0.85")},
        {"name": "DiscRim", "pass": "core", "shape": "ringthin", "bursts": [(0.0, 2)], "life": (99, 99), "spin": 0,
         "update": [("Particles.SpriteRotation", "float", f"Emitter.Age * {num(720 / _HP)} * ({R(3)} > 0.5 ? 1.0 : -1.0)")],
         "size": f"float2(1, 1) * lerp(70.0, 84.0, {R(3)})",
         "color": colour([(0, WHITE)], "0.9")},
        {"name": "DiscGlow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (99, 99),
         "size": f"float2(1, 1) * (120.0 + 10.0 * sin(Emitter.Age * {num(TAU / _HP * 2)} + 0.7))",
         "color": colour([(0, BODY)], "0.8")},
        _strand("StrandCoreA", "core", "ribbonhard", 3.0, 1.0, WHITE, 0),
        _strand("StrandCoreB", "core", "ribbonhard", 3.0, 1.0, WHITE, 1),
        _strand("StrandGlowA", "emissive", "ribbon", 14.0, 0.8, BODY, 0),
        _strand("StrandGlowB", "emissive", "ribbon", 14.0, 0.8, BODY, 1),
        _strand("StrandInkA", "dark", "ribbonhard", 6.5, 0.8, INK, 0),
        _strand("StrandInkB", "dark", "ribbonhard", 6.5, 0.8, INK, 1),
        _crackle("Crackle", "core", "ribbonhard", 2.4, 1.0, WHITE, _crackle_starts),
        _crackle("CrackleGlow", "emissive", "ribbon", 9.0, 0.7, BODY, _crackle_starts),
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 260, "window": (0.0, 60.0),
         "life": (0.12, 0.24), "align": "velocity", "pos": f"{ring_dir(4)}.zxy * 40.0",
         "vel": f"{ring_dir(4)}.zxy * {rng(7, 160, 320)} + float3(0, {rng(8, -40, 40)}, 0)", "drag": 2.5,
         "size": size2([(0, 1), (1, 0.3)], 2.0, 3.2, stretch=(10, 24)),
         "color": colour([(0, WHITE), (1, BODY)], envelope(0.05, 0.5))},
        {"name": "Soot", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 40, "window": (0.0, 60.0),
         "life": (0.35, 0.5), "pos": f"{sphere_dir(4)} * 24.0", "vel": f"{sphere_dir(5)} * 40.0", "drag": 2.0, "spin": 40,
         "size": size2([(0, 0.5), (1, 1.0)], 22, 36),
         "color": colour([(0, grey(0.12))], envelope(0.15, 0.5, 0.45))},
    ],
}

# ---- Thunderhead ----------------------------------------------------------------------------------------
_TP = 2.0  # loop period
_boil = f"(Emitter.Age * {num(TAU / _TP)})"


def _puff_pos(spread_y, spread_z, lift, k):
    """A persistent cloud puff on a slow periodic boil about its own home position."""
    home = f"float3({rng(k, -30, 30)}, {rng(k + 1, -spread_y, spread_y)}, {rng(k + 2, -spread_z, spread_z)} + {num(lift)})"
    wobble = (f"float3(6.0 * sin({_boil} + {R(k + 3)} * 6.28), 7.0 * sin({_boil} + {R(k + 4)} * 6.28),"
              f" 8.0 * sin({_boil} * 2.0 + {R(k + 5)} * 6.28))")
    return f"({home} + {wobble})"


def _flash(k):
    """Periodic lightning illumination: each particle lights up twice per loop at its own phase."""
    ph = f"frac(Emitter.Age / {num(_TP)} + {R(k)})"
    return f"(pow(saturate(1.0 - abs({ph} - 0.5) * 12.0), 2.0) + 0.6 * pow(saturate(1.0 - abs(frac({ph} + 0.37) - 0.5) * 16.0), 2.0))"


def _belly_bolt(name, pass_name, shape, width, alpha, tint, starts):
    """Forked bolts crawling along the cloud's belly, re-formed every 0.1 s on a 20-shape cycle."""
    seed = "(fmod(floor(Emitter.Age * 10.0 + 0.01), 20.0) * 6.1 + Particles.Line * 3.3)"
    u = "Particles.U"
    # v2 (t02): every point stays inside the +-100 cell (t01 clipped a drop and a long run at the edge).
    y0 = f"(({H(seed, 1)} - 0.5) * 80.0)"
    run = f"(lerp(30.0, 50.0, {H(seed, 2)}) * ({H(seed, 6)} > 0.5 ? 1.0 : -1.0))"
    drop = f"(Particles.Line > 0.5 ? {u} * lerp(-28.0, -44.0, {H(seed, 5)}) : 0.0)"
    jag = f"(7.0 * sin({u} * 15.0 + {H(seed, 3)} * 6.28) + 4.0 * sin({u} * 33.0 + {H(seed, 4)} * 6.28))"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": shape,
            "bursts": [(t, 2 * 30) for t in starts], "life": (0.07, 0.07),
            "spawn": [("Particles.Line", "float", f"floor({R(21)} * 2.0)"), ("Particles.U", "float", R(22)),
                      ("Particles.Slot", "float", "floor(Emitter.Age * 10.0 + 0.01)")],
            "pos": f"float3(-40.0, {y0} + {u} * {run}, -18.0 + {jag} + {drop})",
            "width": f"{num(width)} * pow(saturate(sin({u} * 3.1416)), 0.35) * step(0.02, {u}) * step({u}, 0.98)"
                     f" * (fmod(floor(Emitter.Age * 10.0 + 0.01), 3.0) < 1.5 ? 1.0 : 0.0)",
            "link": "Particles.Slot * 10000.0 + Particles.Line * 1000.0 + Particles.U * 100.0",
            "color": colour([(0, tint)], num(alpha))}


_belly_starts = [round(i * 0.1, 3) for i in range(80)]
RECIPES["Thunderhead"] = {
    "seed": 5127, "view_width": 260.0, "duration": _TP, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["core", "emissive", "dark"], "loop": _TP, "loop_start": 4.0 + 0.0005, "light": 2.6,
    "use": "S50 Q God of thunder: boiling storm cloud lit from inside by lightning; loops. Ring of large particles at cloud height.",
    "emitters": [
        # Dark billows: the cloud body. Big lit smoke puffs boiling in place (dark pass, alpha blended).
        {"name": "Billows", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.0, 34)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(72.0, 22.0, 8.0, 31))],
         "size": f"float2(1, 1) * {rng(36, 52, 84)} * (1.0 + 0.08 * sin({_boil} + {R(37)} * 6.28))",
         "color": colour([(0, grey(0.10))], "0.92")},
        {"name": "Belly", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.0, 14)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(85.0, 8.0, -22.0, 41))],
         "size": f"float2(1, 1) * {rng(46, 40, 64)}",
         "color": colour([(0, grey(0.06))], "0.95")},
        # Inner lightning: glows that light the cloud from inside on a periodic schedule.
        {"name": "InnerFlash", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 9)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(70.0, 16.0, 6.0, 51) + " + float3(-35.0, 0, 0)")],
         "size": f"float2(1, 1) * {rng(56, 70, 120)}",
         "color": colour([(0, BODY)], f"0.95 * {_flash(57)}")},
        {"name": "FlashCore", "pass": "core", "shape": "soft", "bursts": [(0.0, 9)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(70.0, 16.0, 6.0, 51) + " + float3(-40.0, 0, 0)")],
         "size": f"float2(1, 1) * {rng(56, 24, 40)}",
         "color": colour([(0, WHITE)], f"{_flash(57)}")},
        _belly_bolt("BellyBolt", "core", "ribbonhard", 2.6, 1.0, WHITE, _belly_starts),
        _belly_bolt("BellyBoltGlow", "emissive", "ribbon", 11.0, 0.75, BODY, _belly_starts),
        # Rim light: a faint storm-blue rim along the cloud top so the dark mass reads against a dark sky.
        {"name": "RimGlow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 9)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(75.0, 4.0, 34.0, 61) + " + float3(-45.0, 0, 0)")],
         "size": f"float2(1, 1) * {rng(66, 50, 80)}",
         "color": colour([(0, BODY)], f"0.5 + 0.35 * {_flash(67)}")},
        # Lit rim edge: thin bright highlights riding the top of the cloud (the second of the storm's three values).
        {"name": "RimEdge", "pass": "core", "shape": "soft", "bursts": [(0.0, 10)], "life": (99, 99),
         "pos": "float3(0, 0, 0)", "update": [("Particles.Position", "position", _puff_pos(70.0, 3.0, 40.0, 71) + " + float3(-50.0, 0, 0)")],
         "size": f"float2(1, 0.35) * {rng(76, 30, 52)}",
         "color": colour([(0, WHITE)], f"0.22 + 0.5 * {_flash(77)}")},
    ],
}

ORDER = ["HammerHelix", "Thunderhead"]
