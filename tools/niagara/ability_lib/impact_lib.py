"""Impact and debris library: twelve multi-emitter Niagara recipes (ability_niagara.py builds them).

Frame: every view spans +-100 uu (orthographic width 200). Side views put Y across and Z up, the camera on -X;
ground-anchored effects stand on z = -80 (pivot v = 0.9). Top views lie in XY. Emissive layers are white or grey
so Roblox tints them (palette saturated, or warm white for physical impacts). Dark layers are lit grey smoke and
lit grey studded brick, tinted in Roblox by the sampled floor colour or the palette's dark value.

Recipe keys: seed, duration (s), layout (hero: 4x4 cells of 256 px, chained when frames = 32; volume: 8x8 of 128
px), frames, view (side|top), pivot (u, v of the effect's origin in the cell), passes, emitters, use.
"""

from ability_niagara import (R, H, rng, num, ramp, smooth, envelope, colour, grey, size2, sphere_dir, hemi_dir,
                             ring_dir, cone_dir)

G = -80.0          # ground line of side views
WHITE = (1.0, 1.0, 1.0)
WARM = (1.0, 0.95, 0.86)


def ease_out(t, power=2.5):
    return f"(1.0 - pow(1.0 - saturate({t}), {num(power)}))"


RECIPES = {}

# 1. ImpactFlash: the contact accent. A star flash and glow peak in 2 frames, a shock ring opens, streak sparks
# fly and fall, grey chips tumble, and a lit soot puff holds behind the flash.
RECIPES["ImpactFlash"] = {
    "seed": 1101, "view_width": 240.0, "duration": 0.55, "layout": "hero", "frames": 32, "view": "side", "pivot": (0.5, 0.5),
    "passes": ["emissive", "dark"],
    "use": "Contact and release accent; plant at each confirmed hit. Bake once, tint warm white or palette.",
    "emitters": [
        {"name": "Flash", "pass": "emissive", "shape": "star", "bursts": [(0.0, 1)], "life": (0.2, 0.2),
         "size": size2([(0, 0.35), (0.12, 1.0), (1.0, 0.45)], 150, 150),
         "color": colour([(0, WHITE)], envelope(0.04, 0.35))},
        {"name": "Glow", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.34, 0.34),
         "size": size2([(0, 0.6), (0.3, 1.0), (1, 1.15)], 170, 170),
         "color": colour([(0, WHITE)], envelope(0.05, 0.2, 0.75))},
        {"name": "ShockRing", "pass": "emissive", "shape": "ringthin", "bursts": [(0.02, 1)], "life": (0.36, 0.36),
         "size": f"float2(1, 1) * (30.0 + 165.0 * {ease_out('Particles.NormalizedAge', 2.2)})",
         "color": colour([(0, WHITE)], envelope(0.05, 0.35, 0.95))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 70)],
         "life": (0.22, 0.46), "align": "velocity",
         "pos": f"{sphere_dir(4)} * 6.0",
         "vel": f"({sphere_dir(4)} * float3(0.35, 1.0, 1.0)) * {rng(7, 220, 480)}",
         "gravity": -420, "drag": 3.0,
         "size": size2([(0, 1.0), (1, 0.25)], 3.5, 5.5, stretch=(20, 40)),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.02, 0.6))},
        {"name": "Chips", "pass": "dark", "shape": "shard", "gpu": True, "bursts": [(0.01, 22)], "life": (0.4, 0.55),
         "pos": f"{sphere_dir(4)} * 8.0",
         "vel": f"({sphere_dir(4)} * float3(0.4, 1.0, 0.8) + float3(0, 0, 0.35)) * {rng(7, 150, 330)}",
         "gravity": -700, "drag": 0.8, "spin": 520,
         "size": size2([(0, 1.0), (1, 0.7)], 5.0, 9.0),
         "color": colour([(0, grey(0.22))], envelope(0.02, 0.75))},
        {"name": "Soot", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.03, 14)], "life": (0.4, 0.55),
         "pos": f"{sphere_dir(4)} * 10.0 + float3(12.0, 0.0, 0.0)",
         "vel": f"({sphere_dir(4)} * float3(0.2, 1.0, 0.8)) * {rng(7, 60, 150)}",
         "drag": 4.0, "spin": 40,
         "size": size2([(0, 0.55), (1, 1.0)], 58, 96),
         "color": colour([(0, grey(0.4))], envelope(0.08, 0.45, 0.9))},
    ],
}

# 2. ShockRingGround: a top-view floor ring. A hot band expands with radial sparks, a thinner after-ring
# follows 60 ms later, and lit dust rolls up just inside the band.
_ring_r = f"(84.0 * {ease_out('saturate(Emitter.Age / 0.55)', 2.5)} + 8.0)"
RECIPES["ShockRingGround"] = {
    "seed": 1203, "view_width": 230.0, "duration": 0.85, "layout": "volume", "frames": 64, "view": "top", "pivot": (0.5, 0.5),
    "passes": ["emissive", "dark"],
    "use": "Lay flat on the floor at a slam or landing. Shockwave ring and dust skirt layer of the spectacle stack.",
    "emitters": [
        {"name": "Band", "pass": "emissive", "shape": "ring", "bursts": [(0.0, 1)], "life": (0.6, 0.6),
         "size": f"float2(1, 1) * (20.0 + 178.0 * {ease_out('Particles.NormalizedAge', 2.5)})",
         "color": colour([(0, WHITE)], envelope(0.04, 0.4))},
        {"name": "AfterRing", "pass": "emissive", "shape": "ringthin", "bursts": [(0.07, 1)], "life": (0.62, 0.62),
         "size": f"float2(1, 1) * (12.0 + 140.0 * {ease_out('Particles.NormalizedAge', 2.2)})",
         "color": colour([(0, WHITE)], envelope(0.06, 0.35, 0.7))},
        {"name": "Sparks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 90)],
         "life": (0.22, 0.44), "align": "velocity",
         "pos": f"{ring_dir(4)} * 10.0",
         "vel": f"{ring_dir(4)} * {rng(7, 300, 540)}", "drag": 2.4,
         "size": size2([(0, 1.0), (1, 0.3)], 2.5, 4.5, stretch=(18, 46)),
         "color": colour([(0, WHITE)], envelope(0.02, 0.55))},
        {"name": "Dust", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 540, "window": (0.02, 0.42),
         "life": (0.36, 0.6),
         "pos": f"{ring_dir(4)} * {_ring_r} * 0.93",
         "vel": f"{ring_dir(4)} * {rng(7, 25, 60)}", "drag": 3.0, "spin": 30,
         "size": size2([(0, 0.5), (1, 1.0)], 22, 40),
         "color": colour([(0, grey(0.64))], envelope(0.15, 0.5, 0.78))},
    ],
}

# 3. ShockDome: a hemispherical shock shell bursts from the floor. 600 GPU sprites ride the shell, bright at the
# silhouette (fresnel) so it reads as a 3D bubble; an after-shell separates 120 ms later; lit dust rolls at the base.
def _shell(name, delay, life, r1, count, bright, k):
    d = "Particles.ShellDir"
    r = f"({num(r1)} * {ease_out('Particles.NormalizedAge', 2.6)} + 4.0)"
    rim = f"(0.18 + 0.82 * pow(1.0 - abs({d}.x), 3.0))"
    return {"name": name, "pass": "emissive", "shape": "soft", "gpu": True, "bursts": [(delay, count)],
            "life": (life, life),
            "spawn": [("Particles.ShellDir", "vec3", hemi_dir(k, 0.02))],
            "pos": f"float3(0, 0, {num(G)})",
            "update": [("Particles.Position", "position", f"float3(0, 0, {num(G)}) + {d} * {r}")],
            "size": size2([(0, 1.0), (1, 0.6)], 9.0, 15.0, k=k + 5),
            "color": colour([(0, WHITE)], f"{rim} * {envelope(0.04, 0.45, bright)}")}


RECIPES["ShockDome"] = {
    "seed": 1307, "view_width": 340.0, "duration": 0.75, "layout": "hero", "frames": 32, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Burst dome for NOVA, CHARGE release and STAMP impacts; also a sonic shell (Echowing E) when tinted.",
    "emitters": [
        _shell("Shell", 0.0, 0.5, 150.0, 640, 1.0, 11),
        _shell("AfterShell", 0.12, 0.55, 118.0, 360, 0.55, 23),
        {"name": "BaseFlash", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.22, 0.22),
         "pos": f"float3(0, 0, {num(G + 6)})",
         "size": size2([(0, 0.6), (0.25, 1.0), (1, 1.1)], 120, 120),
         "color": colour([(0, WHITE)], envelope(0.05, 0.25, 0.9))},
        {"name": "Skirt", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.02, 40)],
         "life": (0.5, 0.72),
         "pos": f"{ring_dir(4, 0.0)} * {rng(5, 6, 20)} + float3(0, 0, {num(G + 4)})",
         "vel": f"{ring_dir(4, 0.08)} * {rng(7, 220, 360)}", "drag": 3.4,
         "size": size2([(0, 0.45), (1, 1.0)], 30, 56),
         "color": colour([(0, grey(0.48))], envelope(0.08, 0.5, 0.85))},
    ],
}

# 4. DustSkirt: the ground-level dust skirt. Lit puffs roll out along the floor and lift, a slower billow rises
# behind them, and bright grit streaks lead the front.
RECIPES["DustSkirt"] = {
    "seed": 1409, "duration": 1.4, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Dust skirt under any landing, slam or heavy step; the dark layer on bright floors.",
    "emitters": [
        {"name": "Roll", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 700, "window": (0.0, 0.13),
         "life": (0.8, 1.3),
         "pos": f"{ring_dir(4)} * {rng(5, 8, 22)} + float3(0, 0, {num(G + 3)})",
         "vel": f"{ring_dir(4, 0.0)} * {rng(7, 120, 220)} + float3(0, 0, {rng(8, 15, 60)})",
         "drag": 3.2, "curl": (60.0, 0.02), "spin": 35,
         "size": size2([(0, 0.4), (0.5, 0.85), (1, 1.0)], 24, 44),
         "color": colour([(0, grey(0.66))], envelope(0.1, 0.45, 0.88))},
        {"name": "Billow", "pass": "dark", "shape": "smoke", "lit": True, "bursts": [(0.05, 12)], "life": (1.1, 1.35),
         "pos": f"{ring_dir(4)} * {rng(5, 10, 40)} + float3(18, 0, {num(G + 8)})",
         "vel": f"{ring_dir(4, 0.0)} * {rng(7, 40, 90)} + float3(0, 0, {rng(8, 30, 70)})",
         "drag": 1.6, "spin": 20,
         "size": size2([(0, 0.5), (1, 1.0)], 55, 90),
         "color": colour([(0, grey(0.6))], envelope(0.15, 0.4, 0.78))},
        {"name": "Grit", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 36)], "life": (0.25, 0.5),
         "align": "velocity",
         "pos": f"{ring_dir(4)} * 10.0 + float3(0, 0, {num(G + 3)})",
         "vel": f"{ring_dir(4, 0.05)} * {rng(7, 280, 460)}", "drag": 2.2, "gravity": -300,
         "size": size2([(0, 1), (1, 0.3)], 2.0, 3.5, stretch=(14, 30)),
         "color": colour([(0, WHITE)], envelope(0.03, 0.5, 0.7))},
    ],
}

# 5. BrickBurst: studded bricks, plates and rubble thrown up from the floor, tumbling and landing, with hot chips
# and a dust kick. Mesh particles carry the brick world into the debris (law 9).
def _land(z):
    return ("Particles.Position", "position",
            f"float3(Particles.Position.x, Particles.Position.y, max(Particles.Position.z, {num(z)}))")


def _mesh_scale(lo, hi, k):
    shrink = f"(1.0 - {smooth(0.82, 1.0, 'Particles.NormalizedAge')})"
    return f"float3(1, 1, 1) * {rng(k, lo, hi)} * {shrink}"


RECIPES["BrickBurst"] = {
    "seed": 1511, "view_width": 280.0, "duration": 1.2, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Brick debris burst at E, R and Q impacts (6/14/30 pieces); tint the dark pass with the floor colour.",
    "emitters": [
        {"name": "Bricks", "pass": "dark", "render": "mesh", "mesh": "SM_StudBrick", "gpu": True,
         "bursts": [(0.0, 14)], "life": (1.15, 1.2),
         "pos": f"{ring_dir(4)} * {rng(5, 2, 14)} + float3(0, 0, {num(G + 6)})",
         "vel": f"{cone_dir(7, 'z', 30)} * {rng(9, 400, 620)}", "gravity": -980, "drag": 1.6,
         "update": [_land(G + 6)], "tumble": (240, 640),
         "scale": _mesh_scale(0.5, 0.85, 12),
         "color": colour([(0, grey(0.88))], "1.0")},
        {"name": "Plates", "pass": "dark", "render": "mesh", "mesh": "SM_StudSlab", "gpu": True,
         "bursts": [(0.0, 3)], "life": (1.15, 1.2),
         "pos": f"{ring_dir(4)} * 6.0 + float3(0, 0, {num(G + 4)})",
         "vel": f"{cone_dir(7, 'z', 24)} * {rng(9, 280, 400)}", "gravity": -980, "drag": 1.6,
         "update": [_land(G + 4)], "tumble": (120, 300),
         "scale": _mesh_scale(0.32, 0.45, 12),
         "color": colour([(0, grey(0.82))], "1.0")},
        {"name": "Rubble", "pass": "dark", "render": "mesh", "mesh": "SM_Rubble", "gpu": True,
         "bursts": [(0.0, 22)], "life": (0.9, 1.2),
         "pos": f"{ring_dir(4)} * {rng(5, 2, 16)} + float3(0, 0, {num(G + 4)})",
         "vel": f"{cone_dir(7, 'z', 40)} * {rng(9, 260, 520)}", "gravity": -980, "drag": 1.6,
         "update": [_land(G + 3)], "tumble": (300, 900),
         "scale": _mesh_scale(0.35, 0.75, 12),
         "color": colour([(0, grey(0.74))], "1.0")},
        {"name": "Kick", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.02, 26)],
         "life": (0.6, 0.95),
         "pos": f"{ring_dir(4)} * {rng(5, 4, 20)} + float3(0, 0, {num(G + 6)})",
         "vel": f"{ring_dir(4, 0.4)} * {rng(7, 90, 220)}", "drag": 2.8, "spin": 30,
         "size": size2([(0, 0.45), (1, 1.0)], 40, 70),
         "color": colour([(0, grey(0.64))], envelope(0.08, 0.45, 0.85))},
        {"name": "HotChips", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 40)],
         "life": (0.25, 0.55), "align": "velocity",
         "pos": f"float3(0, 0, {num(G + 8)})",
         "vel": f"{cone_dir(7, 'z', 65)} * {rng(9, 300, 640)}", "gravity": -900, "drag": 1.2,
         "size": size2([(0, 1), (1, 0.3)], 3.5, 5.5, stretch=(16, 36)),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.02, 0.6))},
    ],
}

# 6. RubbleSpray: a directional spray of rubble and bricks to the right (+Y) with a lit dust trail; the side
# splash of a fissure, a push skid or a lane impact.
_spray = f"normalize(float3({rng(6, -0.35, 0.35)}, 1.0, {rng(8, 0.55, 1.3)}))"
RECIPES["RubbleSpray"] = {
    "seed": 1613, "view_width": 260.0, "duration": 1.0, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.18, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Directional debris along FISSURE ridges, RUSH cut lines and Push; orient the particle with the lane.",
    "emitters": [
        {"name": "Rubble", "pass": "dark", "render": "mesh", "mesh": "SM_Rubble", "gpu": True,
         "bursts": [(0.0, 18), (0.08, 10)], "life": (0.85, 1.0),
         "pos": f"float3({rng(5, -10, 10)}, -64.0, {num(G + 4)})",
         "vel": f"{_spray} * {rng(9, 200, 330)}", "gravity": -980, "drag": 1.6,
         "update": [_land(G + 3)], "tumble": (300, 800), "scale": _mesh_scale(0.35, 0.7, 12),
         "color": colour([(0, grey(0.74))], "1.0")},
        {"name": "Bricks", "pass": "dark", "render": "mesh", "mesh": "SM_StudBrick", "gpu": True,
         "bursts": [(0.02, 7)], "life": (0.9, 1.0),
         "pos": f"float3(0.0, -62.0, {num(G + 6)})",
         "vel": f"{_spray} * {rng(9, 190, 300)}", "gravity": -980, "drag": 1.6,
         "update": [_land(G + 6)], "tumble": (200, 500), "scale": _mesh_scale(0.4, 0.65, 12),
         "color": colour([(0, grey(0.88))], "1.0")},
        {"name": "Trail", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 160, "window": (0.0, 0.3),
         "life": (0.55, 0.85),
         "pos": f"float3(0, -64.0 + {rng(5, 0, 1)} * 110.0 * saturate(Emitter.Age / 0.3), {num(G + 6)} + {rng(6, 0, 14)})",
         "vel": f"float3(0, {rng(7, 30, 90)}, {rng(8, 20, 60)})", "drag": 2.2, "spin": 30,
         "size": size2([(0, 0.45), (1, 1.0)], 26, 48),
         "color": colour([(0, grey(0.64))], envelope(0.1, 0.45, 0.84))},
        {"name": "Grit", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 30)], "life": (0.25, 0.45),
         "align": "velocity", "pos": f"float3(0, -62.0, {num(G + 6)})",
         "vel": f"{_spray} * {rng(9, 300, 460)}", "gravity": -700, "drag": 1.8,
         "size": size2([(0, 1), (1, 0.3)], 2.2, 3.6, stretch=(14, 32)),
         "color": colour([(0, WHITE)], envelope(0.02, 0.55, 0.85))},
    ],
}

# 7. FissureLine: top view of a crack running up the frame (+X is image up in top views): hot crack streaks and dust bursts pop in
# sequence along the line, fastest at the front.
_front = "(-88.0 + 176.0 * saturate(Emitter.Age / 0.45))"
RECIPES["FissureLine"] = {
    "seed": 1717, "duration": 1.25, "layout": "volume", "frames": 64, "view": "top", "pivot": (0.5, 0.94),
    "passes": ["emissive", "dark"],
    "use": "Lay flat along a FISSURE or crack lane (Haildrum M1 and E); the line runs from the pivot toward +V up the cell.",
    "emitters": [
        {"name": "Crack", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 260, "window": (0.0, 0.45),
         "life": (0.35, 0.6), "align": "velocity",
         "pos": f"float3({_front}, {rng(5, -6, 6)} + 10.0 * sin({_front} * 0.11), 0)",
         "vel": f"float3(1.0, {rng(6, -40, 40)}, 0) * 8.0",
         "size": size2([(0, 1.0), (1, 0.7)], 3.0, 5.0, stretch=(14, 26)),
         "color": colour([(0, WHITE)], envelope(0.05, 0.45, 0.9))},
        {"name": "Pops", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 140, "window": (0.0, 0.47),
         "life": (0.5, 0.85),
         "pos": f"float3({_front}, {rng(5, -10, 10)} + 10.0 * sin({_front} * 0.11), 0)",
         "vel": f"float3({rng(7, -20, 30)}, {rng(6, -1, 1)} * 70.0, 0)", "drag": 3.0, "spin": 30,
         "size": size2([(0, 0.4), (1, 1.0)], 22, 40),
         "color": colour([(0, grey(0.64))], envelope(0.1, 0.45, 0.84))},
        {"name": "Chips", "pass": "dark", "shape": "shard", "gpu": True, "rate": 90, "window": (0.0, 0.47),
         "life": (0.3, 0.5),
         "pos": f"float3({_front}, 10.0 * sin({_front} * 0.11), 0)",
         "vel": f"float3({rng(7, -0.4, 0.4)}, {rng(6, -1, 1)}, 0) * 160.0", "drag": 2.0, "spin": 400,
         "size": size2([(0, 1), (1, 0.7)], 3.0, 6.0),
         "color": colour([(0, grey(0.25))], envelope(0.02, 0.7))},
    ],
}

# 8. CraterRim: top view of a crater forming. Rubble pops up around the rim and settles, lit dust rolls outward,
# hot radial cracks glow and cool.
RECIPES["CraterRim"] = {
    "seed": 1819, "view_width": 260.0, "duration": 2.0, "layout": "volume", "frames": 64, "view": "top", "pivot": (0.5, 0.5),
    "passes": ["emissive", "dark"],
    "use": "METEOR, LEAP and Q crater rim; lies flat, the print outlives the burst.",
    "emitters": [
        {"name": "Rim", "pass": "dark", "render": "mesh", "mesh": "SM_Rubble", "gpu": True, "bursts": [(0.0, 34)],
         "life": (1.95, 2.0),
         "pos": f"{ring_dir(4)} * {rng(5, 52, 68)}",
         "vel": f"{ring_dir(4)} * {rng(7, 20, 60)}", "drag": 4.0,
         "update": [("Particles.Position", "position",
                     f"float3(Particles.Position.x, Particles.Position.y, 30.0 * sin(saturate(Particles.Age / 0.5) * 3.1416) * {R(9)})")],
         "tumble": (60, 240), "scale": f"float3(1, 1, 1) * {rng(12, 0.7, 1.3)} * {ramp([(0, 0.2), (0.08, 1.0), (0.85, 1.0), (1, 0.0)])}",
         "color": colour([(0, grey(0.74))], "1.0")},
        {"name": "Bricks", "pass": "dark", "render": "mesh", "mesh": "SM_StudBrick", "gpu": True, "bursts": [(0.0, 10)],
         "life": (1.95, 2.0),
         "pos": f"{ring_dir(4)} * {rng(5, 46, 62)}",
         "vel": f"{ring_dir(4)} * {rng(7, 10, 40)}", "drag": 4.0, "tumble": (40, 160),
         "scale": f"float3(1, 1, 1) * {rng(12, 0.55, 0.8)} * {ramp([(0, 0.2), (0.08, 1.0), (0.85, 1.0), (1, 0.0)])}",
         "color": colour([(0, grey(0.88))], "1.0")},
        {"name": "Dust", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.0, 70)],
         "life": (0.9, 1.5),
         "pos": f"{ring_dir(4)} * {rng(5, 30, 60)}",
         "vel": f"{ring_dir(4)} * {rng(7, 80, 200)}", "drag": 2.6, "spin": 25,
         "size": size2([(0, 0.4), (1, 1.0)], 30, 58),
         "color": colour([(0, grey(0.62))], envelope(0.08, 0.4, 0.8))},
        {"name": "Floor", "pass": "dark", "shape": "glow", "bursts": [(0.0, 1)], "life": (2.0, 2.0),
         "size": size2([(0, 0.7), (0.1, 1.0), (1, 1.0)], 120, 120),
         "color": colour([(0, grey(0.12))], envelope(0.05, 0.6, 0.75))},
        {"name": "HotCracks", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.0, 16)],
         "life": (0.7, 1.1), "align": "velocity",
         "pos": f"{ring_dir(4)} * {rng(5, 8, 30)}",
         "vel": f"{ring_dir(4)} * 2.0",
         "size": size2([(0, 1), (1, 0.8)], 4.0, 6.0, stretch=(40, 70)),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.03, 0.3, 0.9))},
    ],
}

# 9. DustColumn: a column of lit dust and rubble erupts 160 uu up the frame (a launch column, a geyser of dirt).
RECIPES["DustColumn"] = {
    "seed": 1921, "duration": 1.6, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "PILLAR or launch column of rubble (Haildrum F); scale to 20 studs tall.",
    "emitters": [
        {"name": "Column", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 240, "window": (0.0, 0.5),
         "life": (0.8, 1.1),
         "pos": f"{ring_dir(4)} * {rng(5, 0, 16)} + float3(0, 0, {num(G + 4)})",
         "vel": f"float3({rng(6, -30, 30)}, {rng(7, -30, 30)}, {rng(8, 210, 330)})", "drag": 1.8,
         "curl": (80.0, 0.03), "spin": 30,
         "size": size2([(0, 0.45), (1, 1.0)], 26, 54),
         "color": colour([(0, grey(0.64))], envelope(0.08, 0.45, 0.88))},
        {"name": "Rubble", "pass": "dark", "render": "mesh", "mesh": "SM_Rubble", "gpu": True,
         "bursts": [(0.0, 10), (0.15, 8)], "life": (1.1, 1.5),
         "pos": f"{ring_dir(4)} * {rng(5, 0, 12)} + float3(0, 0, {num(G + 4)})",
         "vel": f"float3({rng(6, -60, 60)}, {rng(7, -60, 60)}, {rng(8, 320, 460)})", "gravity": -800,
         "update": [_land(G + 3)], "tumble": (200, 700), "scale": _mesh_scale(0.3, 0.6, 12),
         "color": colour([(0, grey(0.74))], "1.0")},
        {"name": "Streaks", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 80, "window": (0.0, 0.35),
         "life": (0.3, 0.5), "align": "velocity",
         "pos": f"{ring_dir(4)} * {rng(5, 0, 12)} + float3(0, 0, {num(G + 4)})",
         "vel": f"float3({rng(6, -20, 20)}, {rng(7, -20, 20)}, {rng(8, 380, 520)})", "drag": 1.2,
         "size": size2([(0, 1), (1, 0.3)], 3.5, 5.0, stretch=(24, 46)),
         "color": colour([(0, WHITE)], envelope(0.03, 0.5, 0.95))},
    ],
}

# 10. SpeedCone: ribbons of speed lines streak out in a 26 degree cone to the right (+Y), white with dark
# counter-lines for contrast on bright floors. One ribbon per line via link order; zero-width bridges.
def _lines(name, pass_name, k_lines, width, length_s, speed, spread, delay_max, alpha, k):
    line = f"floor({R(k)} * {num(k_lines)})"
    dir_ = (f"normalize(float3({H(line, 1)} * 0.6 - 0.3, 1.0, ({H(line, 2)} * 2.0 - 1.0) * {num(spread)}))")
    start = f"({H(line, 3)} * {num(delay_max)})"
    head = f"max(Emitter.Age - {start}, 0.0)"
    return {"name": name, "pass": pass_name, "render": "ribbon", "shape": "ribbon" if pass_name != "dark" else "ribbonhard",
            "rate": k_lines * 200, "window": (0.0, 0.32), "life": (length_s, length_s),
            "spawn": [("Particles.Line", "float", line), ("Particles.Born", "float", "Emitter.Age"),
                      ("Particles.Start", "float", start)],
            "pos": f"float3(0, -90.0, 0) + {dir_} * ({num(speed)} * {head} + 6.0)",
            # Zero width for the newest and oldest particle of each line and before the line starts, so the bridges
            # between lines in link order have no area.
            "width": (f"{num(width)} * saturate(sin(saturate(Particles.NormalizedAge) * 3.1416) * 1.35 - 0.35)"
                      f" * ({H(line, 4)} * 0.6 + 0.4) * (Particles.Born >= Particles.Start ? 1.0 : 0.0)"),
            "link": "Particles.Line * 1000.0 + Particles.Born",
            "color": colour([(0, WHITE if pass_name != "dark" else grey(0.08))], num(alpha))}


RECIPES["SpeedCone"] = {
    "seed": 2023, "duration": 0.55, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.05, 0.5),
    "passes": ["emissive", "dark"],
    "use": "Speed lines behind a dash, a thrown object or a lane release; orient along the motion.",
    "emitters": [
        _lines("Lines", "emissive", 14, 7.0, 0.12, 860.0, 0.42, 0.2, 0.95, 31),
        _lines("DarkLines", "dark", 8, 4.0, 0.1, 800.0, 0.46, 0.22, 0.85, 37),
        {"name": "Puff", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.18, 0.18),
         "pos": "float3(0, -86.0, 0)", "size": size2([(0, 0.6), (0.3, 1.0), (1, 1.1)], 70, 70),
         "color": colour([(0, WHITE)], envelope(0.08, 0.2, 0.8))},
    ],
}

# 11. SkidDust: a low skid of dust and pebbles dragged to the right along the floor (Push, a landing slide).
_skid = "(-80.0 + 165.0 * saturate(Emitter.Age / 0.42))"
RECIPES["SkidDust"] = {
    "seed": 2129, "view_width": 240.0, "duration": 0.95, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.1, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Push skid under each displaced mob and under a dashing caster; orient with the motion.",
    "emitters": [
        {"name": "Skid", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 300, "window": (0.0, 0.42),
         "life": (0.45, 0.7),
         "pos": f"float3({rng(5, -8, 8)}, {_skid}, {num(G + 4)} + {rng(6, 0, 8)})",
         "vel": f"float3({rng(7, -30, 30)}, {rng(8, -60, -10)}, {rng(9, 15, 55)})", "drag": 2.8, "spin": 30,
         "size": size2([(0, 0.4), (1, 1.0)], 18, 38),
         "color": colour([(0, grey(0.64))], envelope(0.1, 0.4, 0.85))},
        {"name": "Pebbles", "pass": "dark", "shape": "shard", "gpu": True, "rate": 70, "window": (0.0, 0.42),
         "life": (0.3, 0.5),
         "pos": f"float3(0, {_skid}, {num(G + 4)})",
         "vel": f"float3({rng(7, -40, 40)}, {rng(8, 40, 160)}, {rng(9, 80, 200)})", "gravity": -900, "spin": 500,
         "update": [_land(G + 2)],
         "size": size2([(0, 1), (1, 0.8)], 3.0, 5.5),
         "color": colour([(0, grey(0.3))], envelope(0.02, 0.8))},
        {"name": "Streak", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 60, "window": (0.0, 0.42),
         "life": (0.18, 0.3), "align": "velocity",
         "pos": f"float3(0, {_skid} - 6.0, {num(G + 3)} + {rng(6, 0, 6)})",
         "vel": "float3(0, -40.0, 0)",
         "size": size2([(0, 1), (1, 0.5)], 3.5, 5.0, stretch=(30, 52)),
         "color": colour([(0, WHITE)], envelope(0.05, 0.4, 0.95))},
    ],
}

# 12. SmokeLinger: the tail. Big lit dark smoke drifts up and spreads while embers rise through it.
RECIPES["SmokeLinger"] = {
    "seed": 2231, "duration": 2.0, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Lingering tail over a crater, scorch or burn field; fades in 2 s.",
    "emitters": [
        {"name": "Smoke", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 70, "window": (0.0, 0.8),
         "life": (1.15, 1.45),
         "pos": f"{ring_dir(4)} * {rng(5, 0, 40)} + float3(0, 0, {num(G + 10)})",
         "vel": f"float3({rng(6, -20, 20)}, {rng(7, -35, 35)}, {rng(8, 80, 140)})", "drag": 0.7,
         "curl": (50.0, 0.015), "spin": 18,
         "size": size2([(0, 0.4), (1, 1.0)], 64, 110),
         "color": colour([(0, grey(0.3)), (1, grey(0.42))], envelope(0.15, 0.4, 0.8))},
        {"name": "Embers", "pass": "emissive", "shape": "soft", "gpu": True, "rate": 45, "window": (0.0, 1.0),
         "life": (0.7, 1.0),
         "pos": f"{ring_dir(4)} * {rng(5, 0, 46)} + float3(-10, 0, {num(G + 8)})",
         "vel": f"float3(0, {rng(7, -30, 30)}, {rng(8, 70, 150)})", "curl": (120.0, 0.04),
         "size": size2([(0, 1), (1, 0.4)], 5.0, 9.0),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.1, 0.5, 1.0))},
    ],
}

ORDER = ["ImpactFlash", "ShockRingGround", "ShockDome", "DustSkirt", "BrickBurst", "RubbleSpray", "FissureLine",
         "CraterRim", "DustColumn", "SpeedCone", "SkidDust", "SmokeLinger"]
